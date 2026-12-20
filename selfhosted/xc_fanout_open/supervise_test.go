package main

import (
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"
)

// testDaemon: a daemon with a temp socket dir, the switch on, and stream 7 fed
// through an ingest socket.
func testDaemon(t *testing.T, on bool) (*Daemon, string) {
	t.Helper()
	dir := t.TempDir()
	d := &Daemon{streams: map[int]*Stream{}, ingests: map[int]*ingestListener{}, monitors: map[int]*monitor{}, sockDir: dir + "/"}
	d.conf.Store(defaults().sane())
	d.superviseFlag = filepath.Join(dir, "supervise")
	d.monitorsPath = filepath.Join(dir, "monitors.json")
	if on {
		os.WriteFile(d.superviseFlag, nil, 0644)
	}
	s := d.get(7, true)
	if _, err := s.startIngest(d.sockDir); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		for _, m := range d.monitors {
			m.mu.Lock()
			m.killLocked()
			m.mu.Unlock()
		}
	})
	return d, dir
}

// encoder: a long-running process whose command line names the playlist.
func encoderCmd(match string) string {
	return "sh -c 'while :; do sleep 0.2; done' " + match
}

func startEncoder(t *testing.T, match string) int {
	t.Helper()
	c := exec.Command("sh", "-c", "while :; do sleep 0.2; done", match)
	c.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	if err := c.Start(); err != nil {
		t.Fatal(err)
	}
	go c.Wait()
	t.Cleanup(func() { syscall.Kill(-c.Process.Pid, syscall.SIGKILL) })
	return c.Process.Pid
}

func spec(dir, match string, sources ...string) supSpec {
	sp := supSpec{PidPath: filepath.Join(dir, "7_.pid"), ErrorsPath: filepath.Join(dir, "7.errors"), AdoptMatch: match,
		Policy: supPolicy{StreamFailSleep: 1, StartTimeoutSec: 2}}
	for i, c := range sources {
		sp.Sources = append(sp.Sources, supSource{Label: "src" + strconv.Itoa(i), Cmd: c})
	}
	return sp
}

func feed(d *Daemon) {
	s := d.get(7, false)
	s.mu.Lock()
	s.lastData = time.Now()
	s.mu.Unlock()
}

func waitFor(t *testing.T, what string, f func() bool) {
	t.Helper()
	for i := 0; i < 80; i++ {
		if f() {
			return
		}
		time.Sleep(100 * time.Millisecond)
	}
	t.Fatalf("timed out waiting for %s", what)
}

func TestOffNodeRefusesEveryHandOver(t *testing.T) {
	d, dir := testDaemon(t, false)
	match := filepath.Join(dir, "7_.m3u8")
	pid := startEncoder(t, match)
	os.WriteFile(filepath.Join(dir, "7_.pid"), []byte(strconv.Itoa(pid)), 0644)
	if code, _ := d.supervise(7, spec(dir, match, encoderCmd(match))); code != http.StatusNotImplemented {
		t.Fatalf("switch off: want 501, got %d", code)
	}
	st := d.monitorStates()
	if st["accepting"] != false || len(st["features"].([]string)) != 0 {
		t.Fatalf("switch off must not announce supervision: %v", st)
	}
}

func TestAFreshStartIsRefusedSoStartsStayWithThePanel(t *testing.T) {
	d, dir := testDaemon(t, true)
	match := filepath.Join(dir, "7_.m3u8")
	if code, _ := d.supervise(7, spec(dir, match, encoderCmd(match))); code != http.StatusConflict {
		t.Fatalf("no running encoder: want 409, got %d", code)
	}
	// A pid file naming some other process is not an encoder of this stream.
	other := startEncoder(t, "/elsewhere/9_.m3u8")
	os.WriteFile(filepath.Join(dir, "7_.pid"), []byte(strconv.Itoa(other)), 0644)
	if code, _ := d.supervise(7, spec(dir, match, encoderCmd(match))); code != http.StatusConflict {
		t.Fatalf("foreign pid: want 409, got %d", code)
	}
	if len(d.monitors) != 0 {
		t.Fatal("nothing may be supervised")
	}
}

func TestHealthChecksThePhpWatchdogKeepsAreRefused(t *testing.T) {
	d, dir := testDaemon(t, true)
	match := filepath.Join(dir, "7_.m3u8")
	pid := startEncoder(t, match)
	os.WriteFile(filepath.Join(dir, "7_.pid"), []byte(strconv.Itoa(pid)), 0644)
	for _, mod := range []func(*supSpec){
		func(s *supSpec) { s.Health.FpsThreshold = 0.9 },
		func(s *supSpec) { s.Health.AudioLossSec = 30 },
		func(s *supSpec) { s.Health.AutoRestart = []byte(`{"days":["Mon"],"at":"04:00"}`) },
	} {
		sp := spec(dir, match, encoderCmd(match))
		mod(&sp)
		if code, _ := d.supervise(7, sp); code != http.StatusUnprocessableEntity {
			t.Fatalf("want 422, got %d", code)
		}
	}
}

func TestAdoptedEncoderThatDiesIsRestartedAtOnce(t *testing.T) {
	d, dir := testDaemon(t, true)
	match := filepath.Join(dir, "7_.m3u8")
	pid := startEncoder(t, match)
	os.WriteFile(filepath.Join(dir, "7_.pid"), []byte(strconv.Itoa(pid)), 0644)
	feed(d)
	if code, why := d.supervise(7, spec(dir, match, encoderCmd(match))); code != http.StatusNoContent {
		t.Fatalf("adopt: want 204, got %d %s", code, why)
	}
	m := d.monitorGet(7)
	st := m.state(1)
	if st["running"] != true || st["confirmed"] != true || st["adopted"] != true || st["pid"] != pid {
		t.Fatalf("adopted state wrong: %v", st)
	}
	killed := time.Now()
	syscall.Kill(-pid, syscall.SIGKILL)
	var newPid int
	waitFor(t, "a new encoder", func() bool {
		m.mu.Lock()
		defer m.mu.Unlock()
		newPid = m.pid
		return m.pid != pid && m.running && m.child != nil
	})
	if took := time.Since(killed); took > 2*time.Second {
		t.Fatalf("restart took %s", took)
	}
	if got := readPid(filepath.Join(dir, "7_.pid")); got != newPid {
		t.Fatalf("pid file not updated: %d != %d", got, newPid)
	}
	feed(d)
	waitFor(t, "confirmation", func() bool { return m.state(1)["confirmed"] == true })
	if st := m.state(1); st["restarts"] != 1 || st["failures"] != 0 {
		t.Fatalf("counters wrong: %v", st)
	}
}

func TestAStartWithoutDataFailsOverToTheNextSource(t *testing.T) {
	d, dir := testDaemon(t, true)
	match := filepath.Join(dir, "7_.m3u8")
	pid := startEncoder(t, match)
	os.WriteFile(filepath.Join(dir, "7_.pid"), []byte(strconv.Itoa(pid)), 0644)
	feed(d)
	if code, _ := d.supervise(7, spec(dir, match, encoderCmd(match), encoderCmd(match+" backup"))); code != http.StatusNoContent {
		t.Fatal("adopt failed")
	}
	m := d.monitorGet(7)
	syscall.Kill(-pid, syscall.SIGKILL)
	// No data is fed: the restart on source #0 times out (2 s), then source #1.
	waitFor(t, "failover to source #1", func() bool {
		st := m.state(1)
		return st["source_idx"] == 1 && st["failures"].(int) >= 1
	})
	if !strings.Contains(procCmdline(m.pid), "backup") {
		t.Fatal("source #1's command is not the one running")
	}
}

func TestOnDemandFailureExitGivesUp(t *testing.T) {
	d, dir := testDaemon(t, true)
	match := filepath.Join(dir, "7_.m3u8")
	pid := startEncoder(t, match)
	os.WriteFile(filepath.Join(dir, "7_.pid"), []byte(strconv.Itoa(pid)), 0644)
	feed(d)
	sp := spec(dir, match, "exit 1")
	sp.Policy.OnDemand, sp.Policy.OnDemandFailureExit = true, true
	if code, _ := d.supervise(7, sp); code != http.StatusNoContent {
		t.Fatal("adopt failed")
	}
	m := d.monitorGet(7)
	syscall.Kill(-pid, syscall.SIGKILL)
	waitFor(t, "gave up", func() bool { return m.state(1)["gave_up"] == true })
	if st := m.state(1); st["running"] != false {
		t.Fatalf("a stream given up is not running: %v", st)
	}
}

func TestReleaseKillsTheEncoderAndForgetsTheStream(t *testing.T) {
	d, dir := testDaemon(t, true)
	match := filepath.Join(dir, "7_.m3u8")
	pid := startEncoder(t, match)
	os.WriteFile(filepath.Join(dir, "7_.pid"), []byte(strconv.Itoa(pid)), 0644)
	feed(d)
	d.supervise(7, spec(dir, match, encoderCmd(match)))
	d.release(7)
	waitFor(t, "encoder gone", func() bool { return !procAlive(pid) })
	if d.monitorGet(7) != nil {
		t.Fatal("still supervised")
	}
	if b, _ := os.ReadFile(d.monitorsPath); strings.Contains(string(b), "7_.m3u8") {
		t.Fatal("monitors.json still holds it")
	}
}

func TestARestartedDaemonReadoptsWhatStillRuns(t *testing.T) {
	d, dir := testDaemon(t, true)
	match := filepath.Join(dir, "7_.m3u8")
	pid := startEncoder(t, match)
	os.WriteFile(filepath.Join(dir, "7_.pid"), []byte(strconv.Itoa(pid)), 0644)
	feed(d)
	d.supervise(7, spec(dir, match, encoderCmd(match)))
	// A new daemon on the same files.
	d2 := &Daemon{streams: map[int]*Stream{}, ingests: map[int]*ingestListener{}, monitors: map[int]*monitor{}, sockDir: t.TempDir() + "/"}
	d2.conf.Store(defaults().sane())
	d2.monitorsPath, d2.superviseFlag = d.monitorsPath, d.superviseFlag
	s := d2.get(7, true)
	s.startIngest(d2.sockDir)
	d2.restoreMonitors()
	m := d2.monitorGet(7)
	if m == nil || m.pid != pid {
		t.Fatal("not re-adopted")
	}
	d2.monMu.Lock()
	delete(d2.monitors, 7) // leave the encoder to the first daemon's cleanup
	d2.monMu.Unlock()
	close(m.stop)
}
