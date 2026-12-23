package main

import (
	"testing"
	"time"
)

// v059: an encoder-fed stream whose encoder stopped frees its buffers after
// deadFeedAfter with nobody watching; a live one, a watched one and a pulled
// one are untouched by this rule.
func fedStream(d *Daemon, id int, lastData time.Time) *Stream {
	s := newStream(d, id)
	s.ingest = true
	s.lastData = lastData
	s.chunks = []*chunk{{seq: 1, data: make([]byte, 1<<20), key: true, at: lastData}}
	s.segs = []*segment{{}}
	s.segBuf = make([]byte, 1024)
	d.streams[id] = s
	return s
}

func TestDeadFeedIsFreed(t *testing.T) {
	d := &Daemon{streams: map[int]*Stream{}, ingests: map[int]*ingestListener{}, monitors: map[int]*monitor{}}
	d.conf.Store(defaults().sane())
	now := time.Now()
	dead := fedStream(d, 1, now.Add(-2*deadFeedAfter))
	live := fedStream(d, 2, now.Add(-time.Second))
	watched := fedStream(d, 3, now.Add(-2*deadFeedAfter))
	watched.viewers["v"] = &viewer{}
	justBeyond := fedStream(d, 4, now.Add(-deadFeedAfter+time.Second))
	pulled := fedStream(d, 5, now.Add(-2*deadFeedAfter))
	pulled.ingest = false

	d.reapOnce(now, d.cfg())

	if len(dead.chunks) != 0 || len(dead.segs) != 0 || dead.segBuf != nil || dead.cur != nil {
		t.Fatalf("dead feed kept buffers: chunks=%d segs=%d", len(dead.chunks), len(dead.segs))
	}
	if !dead.ingest || d.streams[1] == nil {
		t.Fatal("the registration must stay (the encoder can come back)")
	}
	if len(live.chunks) == 0 {
		t.Fatal("a live feed lost its buffer")
	}
	if len(watched.chunks) == 0 {
		t.Fatal("a watched stream lost its buffer")
	}
	if len(justBeyond.chunks) == 0 {
		t.Fatal("freed before deadFeedAfter")
	}
	if dead.hasDataLocked() {
		t.Fatal("a freed dead feed must not report data")
	}
	_ = pulled
}

func TestFreeDeadFeedIsIdempotent(t *testing.T) {
	d := &Daemon{streams: map[int]*Stream{}, ingests: map[int]*ingestListener{}, monitors: map[int]*monitor{}}
	d.conf.Store(defaults().sane())
	now := time.Now()
	s := fedStream(d, 1, now.Add(-2*deadFeedAfter))
	s.mu.Lock()
	first := s.freeDeadFeedLocked(now)
	second := s.freeDeadFeedLocked(now)
	s.mu.Unlock()
	if !first || second {
		t.Fatalf("first=%v second=%v, want true false", first, second)
	}
}
