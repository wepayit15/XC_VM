package main

import (
	"testing"
	"time"
)

// pkt builds one TS packet: pid, pusi, optional random_access_indicator, payload.
func pkt(pid int, pusi, rai bool, payload []byte) []byte {
	p := make([]byte, tsPacket)
	p[0] = 0x47
	p[1] = byte(pid>>8) & 0x1f
	if pusi {
		p[1] |= 0x40
	}
	p[2] = byte(pid)
	off := 4
	if rai {
		p[3] = 0x30 // adaptation + payload
		p[4] = 1
		p[5] = 0x40
		off = 6
	} else {
		p[3] = 0x10
	}
	n := copy(p[off:], payload)
	for i := off + n; i < tsPacket; i++ {
		p[i] = 0xff
	}
	return p
}

func patPkt() []byte {
	// pointer, table 0, len 13, tsid 1, ver, sec 0/0, program 1 -> PMT PID 0x1000, crc
	return pkt(0, true, false, []byte{0, 0x00, 0xb0, 0x0d, 0, 1, 0xc1, 0, 0, 0, 1, 0xf0, 0x00, 0, 0, 0, 0})
}

func pmtPkt(st byte) []byte {
	// pointer, table 2, len 18, program 1, ver, sec, PCR PID 0x100, info 0, stream st on 0x100, crc
	return pkt(0x1000, true, false, []byte{0, 0x02, 0xb0, 0x12, 0, 1, 0xc1, 0, 0, 0xe1, 0x00, 0xf0, 0, st, 0xe1, 0x00, 0xf0, 0, 0, 0, 0, 0})
}

// videoPES: a PES header (PTS) followed by NAL units of the given types (H.264).
func videoPES(nals ...byte) []byte {
	b := []byte{0, 0, 1, 0xe0, 0, 0, 0x80, 0x80, 5, 0x21, 0, 1, 0, 1}
	for _, n := range nals {
		b = append(b, 0, 0, 0, 1, n, 0x42, 0x00)
	}
	return b
}

func TestCarriesParamSets(t *testing.T) {
	idr := pkt(0x100, true, true, videoPES(9, 7, 8, 6, 5))
	rec := pkt(0x100, true, true, videoPES(9, 6, 1))
	if !carriesParamSets(idr, 0x1b) {
		t.Fatal("IDR with SPS/PPS not seen as carrying parameter sets")
	}
	if carriesParamSets(rec, 0x1b) {
		t.Fatal("recovery-point I-frame seen as carrying parameter sets")
	}
}

// open-1.1.6: once a clean keyframe was seen, a recovery-point I-frame is no join point.
func TestRecoveryPointIsNoJoinPoint(t *testing.T) {
	d := &Daemon{streams: map[int]*Stream{}, ingests: map[int]*ingestListener{}}
	d.conf.Store(Config{PrebufferMaxSec: 12, HlsTargetSec: 6, HlsWindow: 6, ChunkBytes: 12032, MaxGopBytes: 10528000, JoinMinSec: 0})
	s := newStream(d, 1)
	s.mu.Lock()
	s.packet(patPkt())
	s.packet(pmtPkt(0x1b))
	if s.ts.videoPID != 0x100 {
		s.mu.Unlock()
		t.Fatalf("PMT not parsed: video PID %d", s.ts.videoPID)
	}
	s.packet(pkt(0x100, true, true, videoPES(9, 7, 8, 6, 5))) // clean keyframe
	s.packet(pkt(0x100, true, false, videoPES(9, 1)))
	time.Sleep(2 * time.Millisecond)
	s.packet(pkt(0x100, true, true, videoPES(9, 6, 1))) // recovery-point I-frame, RAI set
	s.packet(pkt(0x100, true, false, videoPES(9, 1)))
	var keys []bool
	cleanSeq, nkeys := int64(-1), 0
	for _, c := range s.chunks {
		keys = append(keys, c.key)
		if c.key {
			nkeys++
			if cleanSeq < 0 {
				cleanSeq = c.seq
			}
		}
	}
	seq, ok := s.joinPoint(0)
	s.mu.Unlock()
	if nkeys != 1 {
		t.Fatalf("%d join points, want only the clean keyframe; chunk keys %v", nkeys, keys)
	}
	if !ok || seq != cleanSeq {
		t.Fatalf("join point %d (ok %v), want the clean keyframe's chunk %d; chunk keys %v", seq, ok, cleanSeq, keys)
	}
}

// A feed that never carries parameter sets with its keyframes keeps them as join points.
func TestFeedWithoutParamSetsStillJoins(t *testing.T) {
	d := &Daemon{streams: map[int]*Stream{}, ingests: map[int]*ingestListener{}}
	d.conf.Store(Config{PrebufferMaxSec: 12, HlsTargetSec: 6, HlsWindow: 6, ChunkBytes: 12032, MaxGopBytes: 10528000})
	s := newStream(d, 1)
	s.mu.Lock()
	defer s.mu.Unlock()
	s.packet(patPkt())
	s.packet(pmtPkt(0x1b))
	s.packet(pkt(0x100, true, true, videoPES(9, 6, 1)))
	s.ts.firstKeyAt = time.Now().Add(-dirtyWait - time.Second)
	if _, ok := s.joinPoint(0); !ok {
		t.Fatal("a feed with no parameter sets at its keyframes has no join point")
	}
}

// Cold start whose first flagged keyframe is a recovery-point frame: no join
// point until a clean keyframe comes; then the clean one.
func TestColdStartWaitsForCleanKeyframe(t *testing.T) {
	d := &Daemon{streams: map[int]*Stream{}, ingests: map[int]*ingestListener{}}
	d.conf.Store(Config{PrebufferMaxSec: 12, HlsTargetSec: 6, HlsWindow: 6, ChunkBytes: 12032, MaxGopBytes: 10528000})
	s := newStream(d, 1)
	s.mu.Lock()
	defer s.mu.Unlock()
	s.packet(patPkt())
	s.packet(pmtPkt(0x1b))
	s.packet(pkt(0x100, true, true, videoPES(9, 6, 1))) // recovery-point first
	s.packet(pkt(0x100, true, false, videoPES(9, 1)))
	if seq, ok := s.joinPoint(0); ok {
		t.Fatalf("joined at %d, a keyframe without SPS/PPS", seq)
	}
	s.packet(pkt(0x100, true, true, videoPES(9, 7, 8, 6, 5))) // clean
	seq, ok := s.joinPoint(0)
	if !ok || !s.chunks[len(s.chunks)-1].key || seq != s.chunks[len(s.chunks)-1].seq {
		t.Fatalf("join %d ok %v, want the clean keyframe's chunk", seq, ok)
	}
}

// A feed with only parameter-less keyframes still starts after dirtyWait.
func TestDirtyOnlyFeedJoinsAfterWait(t *testing.T) {
	d := &Daemon{streams: map[int]*Stream{}, ingests: map[int]*ingestListener{}}
	d.conf.Store(Config{PrebufferMaxSec: 12, HlsTargetSec: 6, HlsWindow: 6, ChunkBytes: 12032, MaxGopBytes: 10528000})
	s := newStream(d, 1)
	s.mu.Lock()
	defer s.mu.Unlock()
	s.packet(patPkt())
	s.packet(pmtPkt(0x1b))
	s.packet(pkt(0x100, true, true, videoPES(9, 6, 1)))
	if _, ok := s.joinPoint(0); ok {
		t.Fatal("joined a dirty keyframe before dirtyWait")
	}
	s.ts.firstKeyAt = time.Now().Add(-dirtyWait - time.Second)
	if _, ok := s.joinPoint(0); !ok {
		t.Fatal("a feed with no parameter sets never starts")
	}
}

// The first HLS segment of a cold feed does not start on a parameter-less keyframe.
func TestFirstSegmentStartsClean(t *testing.T) {
	d := &Daemon{streams: map[int]*Stream{}, ingests: map[int]*ingestListener{}}
	d.conf.Store(Config{PrebufferMaxSec: 12, HlsTargetSec: 6, HlsWindow: 6, ChunkBytes: 12032, MaxGopBytes: 10528000})
	s := newStream(d, 1)
	s.mu.Lock()
	defer s.mu.Unlock()
	s.packet(patPkt())
	s.packet(pmtPkt(0x1b))
	s.packet(pkt(0x100, true, true, videoPES(9, 6, 1)))
	s.packet(pkt(0x100, true, false, videoPES(9, 1)))
	if len(s.segBuf) != 0 {
		t.Fatal("HLS segment started on a keyframe without SPS/PPS")
	}
	s.packet(pkt(0x100, true, true, videoPES(9, 7, 8, 6, 5)))
	if len(s.segBuf) == 0 {
		t.Fatal("HLS segment did not start on the clean keyframe")
	}
}
