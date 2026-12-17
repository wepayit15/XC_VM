package agent

import (
	"testing"
	"time"
)

// The vector the panel's ConnectionSnapshotTest pins (ConnectionDigest::of).
func TestDigestMatchesThePanels(t *testing.T) {
	d := Digest([]rec{
		{"uuid": "a", "user_id": 7, "hls_end": 0},
		{"uuid": "b", "user_id": "7"},
		{"uuid": "c", "user_id": nil, "hmac_id": 3, "hmac_identifier": "dev1"},
		{"uuid": "d", "user_id": 9, "hls_end": 1},
	})
	if d["count"] != 3 || d["users"] != 2 || d["xor64"] != "07b06e765aad73d6" {
		t.Fatalf("digest %v", d)
	}
	if e := Digest(nil); e["xor64"] != "0000000000000000" || e["count"] != 0 {
		t.Fatalf("empty %v", e)
	}
	for _, u := range []string{"LIVE", "ENDED", "CONNECTIONS", "", "a/b"} {
		if validConnUUID(u) {
			t.Errorf("%q accepted", u)
		}
	}
	if !validConnUUID("LIVEx") || !validConnUUID("abc_-1") {
		t.Error("valid uuid refused")
	}
}

func TestPruneDropsEndedAfterKeep(t *testing.T) {
	r := &Registry{recs: map[string]rec{}, touched: map[string]time.Time{}, seen: map[string]time.Time{}, ended: map[string]time.Time{}}
	now := time.Now()
	r.recs["open1"] = rec{"uuid": "open1", "hls_end": 0}
	r.recs["old"] = rec{"uuid": "old", "hls_end": 1}
	r.recs["new"] = rec{"uuid": "new", "hls_end": "1"}
	r.ended["old"] = now.Add(-endedKeep - time.Second)
	r.ended["new"] = now.Add(-10 * time.Second)
	if n := r.prune(now); n != 1 {
		t.Fatalf("pruned %d", n)
	}
	if _, ok := r.recs["old"]; ok {
		t.Error("old ended record kept")
	}
	if _, ok := r.recs["new"]; !ok {
		t.Error("recent ended record dropped")
	}
	if _, ok := r.recs["open1"]; !ok {
		t.Error("open record dropped")
	}
	// A record re-opened since it ended is not dropped.
	r.recs["new"]["hls_end"] = 0
	if n := r.prune(now.Add(time.Hour)); n != 0 {
		t.Fatalf("re-opened record pruned")
	}
}
