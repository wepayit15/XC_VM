package agent

import (
	"encoding/json"
	"net"
	"net/http"
	"os"
	"sync"
	"testing"
	"time"
)

// A fanout control socket that reports the viewers in *have.
func fakeFanout(t *testing.T, home string, mu *sync.Mutex, have *[]string) {
	t.Helper()
	dir := home + "bin/xc_fanout/sockets/"
	_ = os.MkdirAll(dir, 0o755)
	l, err := net.Listen("unix", dir+"control.sock")
	if err != nil {
		t.Fatal(err)
	}
	srv := &http.Server{Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		_ = json.NewEncoder(w).Encode(*have)
	})}
	go srv.Serve(l)
	t.Cleanup(func() { srv.Close() })
}

func TestReconcileClosesALeftViewerAtOnce(t *testing.T) {
	home := t.TempDir() + "/"
	a := &Agent{Home: home, Dir: home + "config/cluster/"}
	_ = os.MkdirAll(a.Dir, 0o700)
	var mu sync.Mutex
	have := []string{"watching", "leaving"}
	fakeFanout(t, home, &mu, &have)
	r := &Registry{a: a, recs: map[string]rec{}, touched: map[string]time.Time{}, seen: map[string]time.Time{}, fseen: map[string]bool{}, misses: map[string]int{}, ended: map[string]time.Time{}}
	for _, u := range []string{"watching", "leaving", "fresh", "stale"} {
		r.recs[u] = rec{"uuid": u, "pid": 0, "hls_end": 0, "container": "ts"}
		r.seen[u] = time.Now()
	}
	r.seen["stale"] = time.Now().Add(-fanoutGrace - time.Second) // never reported, past the grace

	r.reconcile() // both reported; "stale" closes (never reported, past the grace)
	if _, ok := r.recs["stale"]; ok {
		t.Fatal("a never-reported viewer past the grace was kept")
	}
	if _, ok := r.recs["fresh"]; !ok {
		t.Fatal("a just-registered viewer was closed inside the grace")
	}
	mu.Lock()
	have = []string{"watching"}
	mu.Unlock()
	r.reconcile() // first miss
	if _, ok := r.recs["leaving"]; !ok {
		t.Fatal("closed on a single miss")
	}
	r.reconcile() // second miss: closed
	if _, ok := r.recs["leaving"]; ok {
		t.Fatal("a viewer the fanout no longer serves was kept")
	}
	if _, ok := r.recs["watching"]; !ok {
		t.Fatal("a watching viewer was closed")
	}
	if fanoutMisses*reconcileEvery > 3*time.Second {
		t.Fatalf("a left viewer would take %s to close", fanoutMisses*reconcileEvery)
	}
}

func TestReconcileForgivesOneMiss(t *testing.T) {
	home := t.TempDir() + "/"
	a := &Agent{Home: home, Dir: home + "config/cluster/"}
	_ = os.MkdirAll(a.Dir, 0o700)
	var mu sync.Mutex
	have := []string{"v"}
	fakeFanout(t, home, &mu, &have)
	r := &Registry{a: a, recs: map[string]rec{"v": {"uuid": "v", "pid": 0, "hls_end": 0, "container": "ts"}}, touched: map[string]time.Time{}, seen: map[string]time.Time{"v": time.Now()}, fseen: map[string]bool{}, misses: map[string]int{}, ended: map[string]time.Time{}}
	r.reconcile()
	mu.Lock()
	have = []string{}
	mu.Unlock()
	r.reconcile()
	mu.Lock()
	have = []string{"v"}
	mu.Unlock()
	r.reconcile()
	mu.Lock()
	have = []string{}
	mu.Unlock()
	r.reconcile()
	if _, ok := r.recs["v"]; !ok {
		t.Fatal("two separate misses closed the viewer")
	}
}
