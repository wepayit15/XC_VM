package agent

import (
	"os"
	"testing"
	"time"
)

// open-0.2.6: an HLS viewer whose playlist requests stopped is ended after
// hlsStale; one still requesting is kept; TS viewers are not touched.
func TestReapHLSEndsSilentViewers(t *testing.T) {
	home := t.TempDir() + "/"
	a := &Agent{Home: home, Dir: home + "config/cluster/"}
	_ = os.MkdirAll(a.Dir, 0o700)
	r := &Registry{a: a, recs: map[string]rec{}, touched: map[string]time.Time{}, seen: map[string]time.Time{}, fseen: map[string]bool{}, misses: map[string]int{}, ended: map[string]time.Time{}}
	r.recs["silent"] = rec{"uuid": "silent", "container": "hls", "hls_end": 0, "hls_last_read": 100, "stream_id": 24}
	r.recs["watching"] = rec{"uuid": "watching", "container": "hls", "hls_end": 0, "hls_last_read": 100, "stream_id": 24}
	r.recs["ts"] = rec{"uuid": "ts", "container": "ts", "hls_end": 0, "pid": 0, "stream_id": 24}
	t0 := time.Now()
	r.reapHLS(t0) // first sight: both marked
	r.recs["watching"]["hls_last_read"] = 125
	r.reapHLS(t0.Add(25 * time.Second))
	if !open(r.recs["silent"]) || !open(r.recs["watching"]) {
		t.Fatal("ended inside hlsStale")
	}
	r.reapHLS(t0.Add(hlsStale + time.Second))
	if open(r.recs["silent"]) {
		t.Fatal("a silent HLS viewer was kept past hlsStale")
	}
	if _, ok := r.ended["silent"]; !ok {
		t.Fatal("an ended viewer has no end time (prune would keep it for ever)")
	}
	if !open(r.recs["watching"]) {
		t.Fatal("a viewer still requesting playlists was ended")
	}
	if !open(r.recs["ts"]) {
		t.Fatal("a TS viewer was touched by the HLS reaper")
	}
	b, _ := os.ReadFile(a.Dir + "outbox")
	if len(b) == 0 {
		// spool writes under Dir; any file there means the event was queued
		ents, _ := os.ReadDir(a.Dir)
		if len(ents) == 0 {
			t.Fatal("no conn.upsert was spooled for MAIN")
		}
	}
}
