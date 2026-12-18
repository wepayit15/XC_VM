package agent

import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func flowsDoc(t *testing.T, dir string) map[string]any {
	t.Helper()
	b, err := os.ReadFile(filepath.Join(dir, "flows.json"))
	if err != nil {
		t.Fatal(err)
	}
	var d map[string]any
	_ = json.Unmarshal(b, &d)
	return d
}

func TestStandDownWhenMainDisabled(t *testing.T) {
	home := t.TempDir() + "/"
	dir := home + "config/cluster/"
	_ = os.MkdirAll(dir, 0o700)
	_ = os.WriteFile(home+"config/config.ini", []byte("[Encrypted]\nusername    =   \"u\"\npassword    =   \"secret\"\n"), 0o600)
	s := NewState(dir + "agent.json")
	s.Mode, s.Flows, s.NodeState = 2, 255, "active"
	a := &Agent{S: s, Dir: dir, Home: home}
	old := StandDownAfter
	StandDownAfter = 50 * time.Millisecond
	defer func() { StandDownAfter = old }()

	a.writeFlows()
	if m := flowsDoc(t, dir)["mode"]; m != float64(2) {
		t.Fatalf("mode %v, want 2", m)
	}
	a.noteDisabled() // first DISABLED: not yet
	if a.standDown.Load() {
		t.Fatal("stood down at once")
	}
	time.Sleep(60 * time.Millisecond)
	a.noteDisabled()
	d := flowsDoc(t, dir)
	if !a.standDown.Load() || d["mode"] != float64(0) || d["flows"] != float64(0) || d["state"] != "standby" {
		t.Fatalf("not stood down: %v", d)
	}
	a.clearDisabled()
	d = flowsDoc(t, dir)
	if a.standDown.Load() || d["mode"] != float64(2) || d["flows"] != float64(255) || d["state"] != "active" {
		t.Fatalf("not back: %v", d)
	}
}

func TestNoStandDownWithoutCredentials(t *testing.T) {
	home := t.TempDir() + "/"
	dir := home + "config/cluster/"
	_ = os.MkdirAll(dir, 0o700)
	_ = os.WriteFile(home+"config/config.ini", []byte("[Encrypted]\nusername    =   \"\"\npassword    =   \"\"\n"), 0o600)
	s := NewState(dir + "agent.json")
	s.Mode, s.Flows, s.NodeState = 2, 255, "active"
	a := &Agent{S: s, Dir: dir, Home: home}
	old := StandDownAfter
	StandDownAfter = 0
	defer func() { StandDownAfter = old }()
	a.writeFlows()
	a.noteDisabled()
	if a.standDown.Load() || flowsDoc(t, dir)["mode"] != float64(2) {
		t.Fatal("a stripped node stood down")
	}
}

func TestIsDisabled(t *testing.T) {
	if !isDisabled(&Denial{Status: 503, Reason: "DISABLED"}) || isDisabled(&Denial{Status: 403, Reason: "UNKNOWN_NODE"}) {
		t.Fatal("isDisabled")
	}
}
