package agent

import (
	"net"
	"net/http"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
)

// open-0.2.5: repeated fanout calls must reuse one connection, not open one each.
func TestFanoutClientReusesConnection(t *testing.T) {
	home := t.TempDir() + "/"
	dir := filepath.Join(home, "bin/xc_fanout/sockets")
	os.MkdirAll(dir, 0755)
	ln, err := net.Listen("unix", filepath.Join(dir, "control.sock"))
	if err != nil {
		t.Fatal(err)
	}
	var conns int64
	srv := &http.Server{Handler: http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.Write([]byte("[\"a\",\"b\"]\n"))
	}), ConnState: func(_ net.Conn, s http.ConnState) {
		if s == http.StateNew {
			atomic.AddInt64(&conns, 1)
		}
	}}
	go srv.Serve(ln)
	defer srv.Close()
	r := &Registry{a: &Agent{Home: home}}
	for i := 0; i < 200; i++ {
		m, err := r.fanoutViewers()
		if err != nil || len(m) != 2 {
			t.Fatalf("pass %d: %v %v", i, m, err)
		}
	}
	if n := atomic.LoadInt64(&conns); n > 2 {
		t.Fatalf("200 calls opened %d connections, want <= 2", n)
	}
}
