package agent

import (
	"bufio"
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"syscall"
	"time"
)

// Sampler reads what the legacy watchdog's SystemInfo::getStats() reads,
// from /proc and /sys, in the shape HeartbeatService::toWatchdogData() takes.
type Sampler struct {
	Home      string // /home/xc_vm/
	LocalJSON string // config/cluster/local.json
	prevCPU   [2]uint64
	prevNet   map[string][2]uint64
	prevAt    time.Time
	cpuName   string
}

func readCPU() (idle, total uint64) {
	b, _ := os.ReadFile("/proc/stat")
	line, _, _ := strings.Cut(string(b), "\n")
	f := strings.Fields(line)
	for i, x := range f[1:] {
		v, _ := strconv.ParseUint(x, 10, 64)
		total += v
		if i == 3 || i == 4 {
			idle += v
		}
	}
	return
}

func cpuName() string {
	f, err := os.Open("/proc/cpuinfo")
	if err != nil {
		return ""
	}
	defer f.Close()
	s := bufio.NewScanner(f)
	for s.Scan() {
		if k, v, ok := strings.Cut(s.Text(), ":"); ok && strings.TrimSpace(k) == "model name" {
			return strings.TrimSpace(v)
		}
	}
	return ""
}

func meminfo() (total, avail int64) {
	b, _ := os.ReadFile("/proc/meminfo")
	for _, l := range strings.Split(string(b), "\n") {
		f := strings.Fields(l)
		if len(f) < 2 {
			continue
		}
		v, _ := strconv.ParseInt(f[1], 10, 64)
		switch f[0] {
		case "MemTotal:":
			total = v
		case "MemAvailable:":
			avail = v
		}
	}
	return
}

func netdev() map[string][2]uint64 {
	out := map[string][2]uint64{}
	b, _ := os.ReadFile("/proc/net/dev")
	for _, l := range strings.Split(string(b), "\n")[2:] {
		name, rest, ok := strings.Cut(l, ":")
		if !ok {
			continue
		}
		f := strings.Fields(rest)
		if len(f) < 16 {
			continue
		}
		rx, _ := strconv.ParseUint(f[0], 10, 64)
		tx, _ := strconv.ParseUint(f[8], 10, 64)
		out[strings.TrimSpace(name)] = [2]uint64{rx, tx}
	}
	return out
}

func netStats(name string) (inPk, inErr, outPk, outErr uint64) {
	b, _ := os.ReadFile("/proc/net/dev")
	for _, l := range strings.Split(string(b), "\n")[2:] {
		n, rest, ok := strings.Cut(l, ":")
		if !ok || strings.TrimSpace(n) != name {
			continue
		}
		f := strings.Fields(rest)
		p := func(i int) uint64 { v, _ := strconv.ParseUint(f[i], 10, 64); return v }
		return p(1), p(2), p(9), p(10)
	}
	return
}

func streamProducers() (int, []int, bool) {
	n := 0
	php := []int{}
	master := false
	ents, _ := os.ReadDir("/proc")
	for _, e := range ents {
		pid, err := strconv.Atoi(e.Name())
		if err != nil {
			continue
		}
		raw, err := os.ReadFile("/proc/" + e.Name() + "/cmdline")
		if err != nil || len(raw) == 0 {
			continue
		}
		argv := bytes.Split(raw, []byte{0})
		prog := filepath.Base(string(argv[0]))
		if prog == "ffmpeg" || (prog == "xc_fanout" && len(argv) > 1 && string(argv[1]) == "remux") {
			n++
		}
		if bytes.HasPrefix(raw, []byte("php-fpm: pool xc_vm")) {
			php = append(php, pid)
		}
		if bytes.HasPrefix(raw, []byte("php-fpm: master process")) {
			master = true
		}
	}
	sort.Ints(php)
	return n, php, master || len(php) > 0
}

// Sample builds the heartbeat's telemetry.
func (s *Sampler) Sample() map[string]any {
	now := time.Now()
	idle, total := readCPU()
	cpu := 0.0
	if s.prevCPU[1] > 0 && total > s.prevCPU[1] {
		dt := float64(total - s.prevCPU[1])
		di := float64(idle - s.prevCPU[0])
		cpu = (1 - di/dt) * 100
	}
	s.prevCPU = [2]uint64{idle, total}
	if s.cpuName == "" {
		s.cpuName = cpuName()
	}
	mt, ma := meminfo()
	var st syscall.Statfs_t
	var dtot, dfree float64
	if syscall.Statfs(s.Home, &st) == nil {
		dtot = float64(st.Blocks) * float64(st.Bsize)
		dfree = float64(st.Bavail) * float64(st.Bsize)
	}
	var load []float64
	if b, err := os.ReadFile("/proc/loadavg"); err == nil {
		for _, x := range strings.Fields(string(b))[:3] {
			v, _ := strconv.ParseFloat(x, 64)
			load = append(load, v)
		}
	}
	var uts syscall.Utsname
	kernel := ""
	if syscall.Uname(&uts) == nil {
		var b []byte
		for _, c := range uts.Release {
			if c == 0 {
				break
			}
			b = append(b, byte(c))
		}
		kernel = string(b)
	}
	up := 0.0
	if b, err := os.ReadFile("/proc/uptime"); err == nil {
		up, _ = strconv.ParseFloat(strings.Fields(string(b))[0], 64)
	}
	nd := netdev()
	dt := now.Sub(s.prevAt).Seconds()
	net := map[string]any{}
	ifaces := []string{}
	for name, v := range nd {
		if name == "lo" {
			continue
		}
		ifaces = append(ifaces, name)
		var in, out uint64
		if p, ok := s.prevNet[name]; ok && dt > 0.2 {
			if v[0] >= p[0] {
				in = uint64(float64(v[0]-p[0]) / dt)
			}
			if v[1] >= p[1] {
				out = uint64(float64(v[1]-p[1]) / dt)
			}
		}
		ip, ie, op, oe := netStats(name)
		speed := 0
		if b, err := os.ReadFile("/sys/class/net/" + name + "/speed"); err == nil {
			speed, _ = strconv.Atoi(strings.TrimSpace(string(b)))
		}
		net[name] = map[string]any{"in_bytes": in, "out_bytes": out, "in_packets": ip, "in_errors": ie, "out_packets": op, "out_errors": oe,
			"rx_total": v[0], "tx_total": v[1], "speed": speed}
	}
	sort.Strings(ifaces)
	s.prevNet, s.prevAt = nd, now
	prod, php, fpm := streamProducers()
	tel := map[string]any{
		"cpu": cpu, "cpu_cores": runtime.NumCPU(), "cpu_name": s.cpuName, "load": load,
		"mem_total_kb": mt, "mem_avail_kb": ma, "disk_total": dtot, "disk_free": dfree,
		"kernel": kernel, "uptime_s": int64(up), "stream_producers": prod, "interfaces": ifaces, "net": net,
	}
	if fpm {
		tel["php_pids"] = php
	}
	if b, err := os.ReadFile(s.LocalJSON); err == nil && len(b) <= 64*1024 {
		var local map[string]any
		if json.Unmarshal(b, &local) == nil {
			tel["local"] = local
		}
	}
	return tel
}
