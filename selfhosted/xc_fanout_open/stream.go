package main

import (
	"crypto/aes"
	"crypto/cipher"
	"encoding/hex"
	"fmt"
	"strings"
	"sync"
	"time"
)

// chunk is a run of TS packets in the live ring. A chunk that starts at a
// video keyframe is a join point for a new viewer.
type chunk struct {
	seq   int64
	data  []byte
	key   bool
	dirty bool // open-1.1.6: a flagged keyframe without parameter sets (see joinPoint)
	at    time.Time
}

// dirtyWait: how long a feed that has shown no keyframe with parameter sets
// may go before its other flagged keyframes are used as join points anyway.
const dirtyWait = 3 * time.Second

// segment is one in-RAM HLS segment (PAT+PMT first, keyframe-aligned).
type segment struct {
	seq  int64
	data []byte // as served (encrypted when the stream has a key)
	dur  float64
	disc bool
}

type viewer struct {
	uuid     string
	stream   *Stream
	start    time.Time
	bytes    int64
	drop     chan struct{}
	dropOnce sync.Once
}

func (v *viewer) kick() { v.dropOnce.Do(func() { close(v.drop) }) }

// Stream is one channel: one feed in, many viewers out.
type Stream struct {
	id   int
	d    *Daemon
	mu   sync.Mutex
	wake chan struct{} // closed and replaced on every append

	// source
	ingest   bool
	src      *pullSource
	sockPath string
	ingConn  interface{ Close() error }
	keyHex   string
	ivHex    string
	block    cipher.Block
	iv       []byte

	// demux state
	ts       tsInfo
	partial  []byte // bytes left over from an unaligned read
	lastData time.Time
	fedBytes int64

	// live ring
	chunks  []*chunk
	nextSeq int64
	cur     *chunk

	// HLS
	segs      []*segment
	segSeq    int64
	segBuf    []byte
	segStart  time.Time
	segPTS    int64
	segHasPTS bool
	segDisc   bool
	discNext  bool
	segFast   bool
	fastNext  bool      // next segment is the first after a (re)start: cut short
	cutNext   bool      // a new feed began: close the open segment at its first keyframe
	regAt     time.Time // when the stream was last registered

	// viewers and activity
	viewers    map[string]*viewer
	lastActive time.Time
	running    bool
	stop       chan struct{}
	idle       bool          // no viewer for idle_buffer_grace_sec: buffers kept small
	lastHLS    time.Time     // last HLS playlist or segment request (hlsKeep)
	adoptStop  chan struct{} // set while the running encoder is read from disk (adopt.go)
}

func newStream(d *Daemon, id int) *Stream {
	return &Stream{id: id, d: d, wake: make(chan struct{}), viewers: map[string]*viewer{}, ts: tsInfo{pmtPID: -1, videoPID: -1}, lastActive: time.Now()}
}

func (s *Stream) setKey(keyHex, ivHex string) error {
	// HLS segments already cut were made with the old key (or none): a player
	// told the new key could not read them, so they go.
	if keyHex != s.keyHex || ivHex != s.ivHex {
		s.segs, s.segBuf, s.discNext = nil, s.segBuf[:0], true
	}
	if keyHex == "" || ivHex == "" {
		s.keyHex, s.ivHex, s.block, s.iv = "", "", nil, nil
		return nil
	}
	k, err := hex.DecodeString(keyHex)
	if err != nil || len(k) != 16 {
		return fmt.Errorf("bad key")
	}
	iv, err := hex.DecodeString(ivHex)
	if err != nil || len(iv) != 16 {
		return fmt.Errorf("bad iv")
	}
	b, err := aes.NewCipher(k)
	if err != nil {
		return err
	}
	s.keyHex, s.ivHex, s.block, s.iv = keyHex, ivHex, b, iv
	return nil
}

// discontinuity marks a new feed (reconnect, source switch).
func (s *Stream) discontinuity() {
	s.mu.Lock()
	s.partial = nil
	s.discNext = true
	s.fastNext = true
	s.cutNext = true
	s.mu.Unlock()
}

// feed takes bytes from the source, keeps 188-byte alignment and processes packets.
func (s *Stream) feed(b []byte) {
	s.mu.Lock()
	defer s.mu.Unlock()
	data := b
	if len(s.partial) > 0 {
		data = append(s.partial, b...)
		s.partial = nil
	}
	// resync on the 0x47 sync byte
	i := 0
	for i < len(data) {
		if data[i] != 0x47 {
			i++
			continue
		}
		if i+tsPacket > len(data) {
			break
		}
		if i+tsPacket < len(data) && data[i+tsPacket] != 0x47 {
			i++
			continue
		}
		s.packet(data[i : i+tsPacket])
		i += tsPacket
	}
	if i < len(data) {
		s.partial = append([]byte(nil), data[i:]...)
	}
	s.lastData = time.Now()
	s.fedBytes += int64(len(b))
	close(s.wake)
	s.wake = make(chan struct{})
}

// packet handles one aligned TS packet (s.mu held).
func (s *Stream) packet(p []byte) {
	cfg := s.d.cfg()
	pp := pid(p)
	if pp == 0 && pusi(p) {
		if m := parsePAT(p); m >= 0 {
			s.ts.pmtPID = m
			s.ts.pat = append(s.ts.pat[:0], p...)
		}
	} else if pp == s.ts.pmtPID && pusi(p) {
		if v, st := parsePMT(p); v >= 0 {
			s.ts.videoPID, s.ts.vType = v, st
		}
		s.ts.pmt = append(s.ts.pmt[:0], p...)
	}

	key, dirty := false, false
	var pts int64
	hasPTS := false
	if s.ts.videoPID >= 0 && pp == s.ts.videoPID && pusi(p) {
		pts, hasPTS = pesPTS(p)
		key = randomAccess(p) || nalKeyframe(p, s.ts.vType)
		// open-1.1.6: once the feed has shown a keyframe with its parameter sets,
		// only those are join points (viewer start, HLS segment cut, ring trim).
		// A feed that never repeats them keeps every flagged keyframe, as before.
		if key {
			if carriesParamSets(p, s.ts.vType) {
				s.ts.sawClean = true
			} else if s.ts.sawClean {
				key = false
			} else {
				dirty = true // no clean keyframe seen yet: kept, but no join point for dirtyWait
			}
			if key && s.ts.firstKeyAt.IsZero() {
				s.ts.firstKeyAt = time.Now()
			}
		}
	}
	now := time.Now()
	audioOnly := s.ts.videoPID < 0 && s.ts.pmtPID >= 0 && pusi(p) && pp != 0 && pp != s.ts.pmtPID

	// ── live ring ──
	if s.cur == nil || key || len(s.cur.data)+tsPacket > cfg.ChunkBytes || (audioOnly && now.Sub(s.cur.at) > time.Second) {
		s.cur = &chunk{seq: s.nextSeq, key: key || audioOnly, dirty: dirty, at: now, data: make([]byte, 0, cfg.ChunkBytes)}
		s.nextSeq++
		s.chunks = append(s.chunks, s.cur)
		s.trimRing(now, cfg)
	}
	s.cur.data = append(s.cur.data, p...)

	// ── HLS segmenter ──
	// A segment is cut at a join point once it is long enough. Its length comes
	// from the PTS while the PTS runs forward sanely; a PTS that jumps (a source
	// restart or switch sends it backwards or far ahead) cuts at once and marks a
	// discontinuity, so an open segment can never grow without end. A size cap
	// cuts too, whatever the timestamps say.
	cut := false
	jump := false
	if key || audioOnly {
		if len(s.segBuf) > 0 {
			// The first segment after a (re)start is short, as ffmpeg's own HLS
			// fast start, so a player (and the panel's off-air check) gets one soon.
			target := float64(cfg.HlsTargetSec)
			if s.segFast && target > 2 {
				target = 2
			}
			switch {
			case s.cutNext:
				cut, jump = true, true
			case len(s.segBuf) >= cfg.MaxGopBytes:
				cut = true
			case s.segHasPTS && hasPTS && ptsJumped(s.segPTS, pts, 3*float64(cfg.HlsTargetSec)+5):
				cut, jump = true, true
			case s.segHasPTS && hasPTS:
				cut = ptsDiff(s.segPTS, pts) >= target
			default:
				cut = now.Sub(s.segStart).Seconds() >= target
			}
		}
		s.cutNext = false
	}
	if cut {
		dur := now.Sub(s.segStart).Seconds()
		if !jump && s.segHasPTS && hasPTS {
			if d := ptsDiff(s.segPTS, pts); d > 0 {
				dur = d
			}
		}
		if max := 3 * float64(cfg.HlsTargetSec); dur > max {
			dur = max
		}
		if dur < 0.1 {
			dur = 0.1
		}
		s.closeSegment(dur, cfg)
		if jump {
			s.discNext = true
		}
	}
	// A feed with no join points at all: never hold more than a few GOPs of it.
	if len(s.segBuf) > 4*cfg.MaxGopBytes {
		s.segBuf = nil
		return
	}
	if len(s.segBuf) == 0 {
		if !(key || audioOnly) {
			return // a segment starts at a keyframe
		}
		// open-1.1.6: nor on one without parameter sets while a clean one may still come
		if dirty && !(!s.ts.firstKeyAt.IsZero() && now.Sub(s.ts.firstKeyAt) >= dirtyWait) {
			return
		}
		s.segStart, s.segPTS, s.segHasPTS = now, pts, hasPTS
		s.segDisc, s.discNext = s.discNext, false
		s.segFast, s.fastNext = s.fastNext, false
		if len(s.ts.pat) == tsPacket && pp != 0 {
			s.segBuf = append(s.segBuf, s.ts.pat...)
		}
		if len(s.ts.pmt) == tsPacket && pp != s.ts.pmtPID {
			s.segBuf = append(s.segBuf, s.ts.pmt...)
		}
	}
	s.segBuf = append(s.segBuf, p...)
}

func (s *Stream) closeSegment(dur float64, cfg Config) {
	data := s.segBuf
	if s.block != nil {
		data = encryptCBC(s.block, s.iv, data)
	} else {
		data = append([]byte(nil), data...)
	}
	s.segs = append(s.segs, &segment{seq: s.segSeq, data: data, dur: dur, disc: s.segDisc})
	s.segSeq++
	s.segBuf = s.segBuf[:0]
	if cap(s.segBuf) > 2*cfg.MaxGopBytes {
		s.segBuf = nil // one huge segment must not pin its buffer for good
	}
	// keep the window plus a few behind it for players still fetching them
	if keep := s.hlsKeep(cfg); len(s.segs) > keep {
		s.segs = append([]*segment(nil), s.segs[len(s.segs)-keep:]...)
	}
}

// trimRing drops whole GOPs older than the prebuffer ceiling (s.mu held).
func (s *Stream) trimRing(now time.Time, cfg Config) {
	limit := time.Duration(cfg.PrebufferMaxSec) * time.Second
	if s.idle {
		// Nobody watching: keep only a share of the prebuffer. The newest GOP
		// always stays (only whole GOPs before the newest join point go), so a
		// viewer who tunes in still starts at once.
		limit = time.Duration(float64(limit) * cfg.IdleBufferRatio)
	}
	for {
		// index of the second join point
		next := -1
		for i := 1; i < len(s.chunks); i++ {
			if s.chunks[i].key {
				next = i
				break
			}
		}
		if next < 0 {
			// no second keyframe: bound memory by size (a feed without keyframes)
			if len(s.chunks) > 4096 {
				s.chunks = append([]*chunk(nil), s.chunks[len(s.chunks)-2048:]...)
			}
			return
		}
		if now.Sub(s.chunks[next].at) <= limit && s.ringBytes() <= cfg.MaxGopBytes*8 {
			return
		}
		s.chunks = append([]*chunk(nil), s.chunks[next:]...)
	}
}

// hlsKeep: HLS segments held: the window plus a few for players still fetching
// them; idle, a share of the window (at least 3, what a joining player asks for).
//
// open-1.1.4: a channel no HLS player has asked for in hls_idle_sec keeps only
// hls_idle_keep segments (default 3): enough to answer a new player's playlist
// at once, while TS viewers (most boxes) do not pay for a full HLS window that
// duplicates the live ring. Measured on STREAM VPS DE: one watched FHD channel
// held 167 MB, about 70 s of ring plus 10 HLS segments of 10 s.
func (s *Stream) hlsKeep(cfg Config) int {
	keep := cfg.HlsWindow + 4
	if s.idle {
		keep = maxInt(3, int(float64(cfg.HlsWindow)*cfg.IdleBufferRatio+0.5))
	}
	if cfg.HlsIdleSec > 0 && (s.lastHLS.IsZero() || time.Since(s.lastHLS) > time.Duration(cfg.HlsIdleSec)*time.Second) && keep > cfg.HlsIdleKeep {
		keep = cfg.HlsIdleKeep
	}
	return keep
}

func (s *Stream) ringBytes() int {
	n := 0
	for _, c := range s.chunks {
		n += len(c.data)
	}
	return n
}

func encryptCBC(b cipher.Block, iv, plain []byte) []byte {
	pad := aes.BlockSize - len(plain)%aes.BlockSize
	out := make([]byte, len(plain)+pad)
	copy(out, plain)
	for i := len(plain); i < len(out); i++ {
		out[i] = byte(pad)
	}
	cipher.NewCBCEncrypter(b, iv).CryptBlocks(out, out)
	return out
}

// hasData: bytes arrived recently enough to call the stream live.
func (s *Stream) hasData() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.hasDataLocked()
}

func (s *Stream) hasDataLocked() bool {
	if s.lastData.IsZero() {
		// (Re)registered moments ago and its producer still opening the
		// source: report it live, and a viewer waits for the first keyframe
		// (serveLive), as the legacy path waits for the first segment.
		return s.ingest && !s.regAt.IsZero() && time.Since(s.regAt) < startingWindow
	}
	lim := time.Duration(maxInt(10, 3*s.d.cfg().HlsTargetSec)) * time.Second
	return time.Since(s.lastData) < lim && len(s.chunks) > 0
}

// joinPoint picks where a new viewer starts (s.mu held). Returns the chunk sequence.
//
// A viewer starts with at least max(prebuffer, join_min_sec) seconds of video
// sent at once: at the newest keyframe at least that old, or the oldest
// keyframe held when none is. This is how the legacy path reads the panel's
// client_prebuffer / restreamer_prebuffer too (it sends whole segments
// covering at least that much).
//
// Before 1.1.2 a prebuffer meant "the oldest keyframe WITHIN prebuffer
// seconds", i.e. AT MOST that much, and with no keyframe that recent the very
// newest one. With client_prebuffer 2 and a 9 s GOP a viewer got a fraction
// of a second of video, then real time, and waited 2-6 s for a picture
// (measured on STREAM VPS 1: median 3-4 s with fanout on, 0.75 s off).
func (s *Stream) joinPoint(prebuffer int) (int64, bool) {
	want := s.d.cfg().JoinMinSec
	if float64(prebuffer) > want {
		want = float64(prebuffer)
	}
	min := time.Duration(want * float64(time.Second))
	now := time.Now()
	newest, oldest := int64(-1), int64(-1)
	// open-1.1.6: a keyframe without parameter sets is no start for a viewer
	// (sound, no picture), unless the feed has shown none with them for dirtyWait.
	dirtyOK := !s.ts.sawClean && !s.ts.firstKeyAt.IsZero() && now.Sub(s.ts.firstKeyAt) >= dirtyWait
	for i := len(s.chunks) - 1; i >= 0; i-- {
		c := s.chunks[i]
		if !c.key || (c.dirty && !dirtyOK) {
			continue
		}
		if newest < 0 {
			newest = c.seq
			if min <= 0 {
				return newest, true
			}
		}
		oldest = c.seq
		if now.Sub(c.at) >= min {
			return c.seq, true
		}
	}
	if oldest < 0 {
		return 0, false
	}
	return oldest, true
}

// chunksFrom returns the chunks from seq on, the oldest retained seq and the wake channel.
func (s *Stream) chunksFrom(seq int64) ([]*chunk, int64, chan struct{}) {
	s.mu.Lock()
	defer s.mu.Unlock()
	first := int64(-1)
	if len(s.chunks) > 0 {
		first = s.chunks[0].seq
	}
	var out []*chunk
	for _, c := range s.chunks {
		if c.seq >= seq && c != s.cur {
			out = append(out, c)
		}
	}
	return out, first, s.wake
}

func (s *Stream) playlist() (string, bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.lastActive = time.Now()
	s.lastHLS = s.lastActive
	s.idle = false
	n := len(s.segs)
	if n == 0 || !s.hasDataLocked() {
		return "", false
	}
	w := s.d.cfg().HlsWindow
	from := n - w
	if from < 0 {
		from = 0
	}
	list := s.segs[from:]
	target := 1
	for _, g := range list {
		if t := int(g.dur + 0.999); t > target {
			target = t
		}
	}
	var b strings.Builder
	b.WriteString("#EXTM3U\n#EXT-X-VERSION:3\n")
	fmt.Fprintf(&b, "#EXT-X-TARGETDURATION:%d\n#EXT-X-MEDIA-SEQUENCE:%d\n", target, list[0].seq)
	for _, g := range list {
		if g.disc {
			b.WriteString("#EXT-X-DISCONTINUITY\n")
		}
		fmt.Fprintf(&b, "#EXTINF:%.3f,\n%d.ts\n", g.dur, g.seq)
	}
	return b.String(), true
}

func (s *Stream) segment(seq int64) []byte {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.lastActive = time.Now()
	s.lastHLS = s.lastActive
	for _, g := range s.segs {
		if g.seq == seq {
			return g.data
		}
	}
	return nil
}

func (s *Stream) addViewer(v *viewer) {
	s.mu.Lock()
	s.viewers[v.uuid] = v
	s.lastActive = time.Now()
	s.idle = false
	s.mu.Unlock()
}

func (s *Stream) removeViewer(v *viewer) {
	s.mu.Lock()
	if s.viewers[v.uuid] == v {
		delete(s.viewers, v.uuid)
	}
	s.lastActive = time.Now()
	s.mu.Unlock()
}

func (s *Stream) viewerCount() int {
	s.mu.Lock()
	defer s.mu.Unlock()
	return len(s.viewers)
}

// startingWindow: how long a just-registered producer may take to send its first bytes.
const startingWindow = 20 * time.Second

func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}
