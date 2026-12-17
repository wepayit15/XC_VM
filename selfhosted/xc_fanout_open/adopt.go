package main

// Surviving a daemon restart (open-1.1.0).
//
// A stream's ffmpeg feeds the daemon through a tee slave with onfail=ignore:
// when the daemon dies that slave fails for good, ffmpeg goes on writing only
// its on-disk HLS (<id>_.m3u8 + <id>_<n>.ts), and nothing reconnects it. Before
// 1.1.0 every channel therefore fell back to the legacy path until it was next
// restarted, and proxy streams were unknown to the new daemon.
//
// Now the daemon keeps its registrations in state.json. A new daemon reloads
// them, re-opens each ingest socket at the same path (a restarted ffmpeg
// connects as usual), and — while no ffmpeg is connected — adopts the running
// encoder by reading its on-disk HLS, paced at real time, into the same ring
// and HLS segmenter. The encoder is never restarted; viewers that reconnect
// are served by the daemon within a second, one segment behind live. The
// adoption ends when an ffmpeg connects to the ingest socket, when the stream
// is re-registered or removed, or when the playlist stops changing (the
// encoder is gone; the panel's monitor restarts the stream as before).

import (
	"bufio"
	"encoding/json"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

type savedStream struct {
	Ingest bool        `json:"ingest,omitempty"`
	Key    string      `json:"key,omitempty"`
	IV     string      `json:"iv,omitempty"`
	Src    *pullSource `json:"src,omitempty"`
}

// saveState writes every registration to state.json (atomic rename).
func (d *Daemon) saveState() {
	if d.statePath == "" {
		return
	}
	out := map[string]savedStream{}
	for _, s := range d.all() {
		s.mu.Lock()
		e := savedStream{Ingest: s.ingest, Key: s.keyHex, IV: s.ivHex}
		if !s.ingest && s.src != nil {
			src := *s.src
			e.Src = &src
		}
		s.mu.Unlock()
		if e.Ingest || e.Src != nil {
			out[itoa(s.id)] = e
		}
	}
	b, _ := json.Marshal(out)
	d.stateMu.Lock()
	defer d.stateMu.Unlock()
	tmp := d.statePath + ".tmp"
	if err := os.WriteFile(tmp, b, 0600); err == nil {
		os.Rename(tmp, d.statePath)
	}
}

// restoreState re-creates the registrations a previous daemon held.
func (d *Daemon) restoreState() {
	b, err := os.ReadFile(d.statePath)
	if err != nil {
		return
	}
	var in map[string]savedStream
	if json.Unmarshal(b, &in) != nil {
		return
	}
	nIngest, nPull, nAdopt := 0, 0, 0
	for k, e := range in {
		id, err := strconv.Atoi(k)
		if err != nil || id <= 0 {
			continue
		}
		s := d.get(id, true)
		if err := s.setKeyLocked(e.Key, e.IV); err != nil {
			logf("boot", "stream %d: saved key unusable: %v", id, err)
		}
		if e.Ingest {
			if _, err := s.startIngest(d.sockDir); err != nil {
				logf("boot", "stream %d: ingest not restored: %v", id, err)
				continue
			}
			nIngest++
			if s.startAdopt() {
				nAdopt++
			}
		} else if e.Src != nil && len(e.Src.URLs) > 0 {
			s.mu.Lock()
			s.src = e.Src
			s.mu.Unlock()
			nPull++
		}
	}
	logf("boot", "restored %d ingest stream(s) (%d encoder(s) adopted from disk) and %d proxy stream(s)", nIngest, nAdopt, nPull)
}

// diskSeg is one entry of an on-disk HLS playlist.
type diskSeg struct {
	name string
	dur  float64
	num  int64 // the number in <id>_<n>.ts
}

// readPlaylist parses <id>_.m3u8: the segment files and their durations.
func readPlaylist(path string) ([]diskSeg, time.Time, bool) {
	f, err := os.Open(path)
	if err != nil {
		return nil, time.Time{}, false
	}
	defer f.Close()
	st, _ := f.Stat()
	var out []diskSeg
	dur := 0.0
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		l := strings.TrimSpace(sc.Text())
		switch {
		case strings.HasPrefix(l, "#EXTINF:"):
			v := strings.TrimPrefix(l, "#EXTINF:")
			if i := strings.IndexByte(v, ','); i >= 0 {
				v = v[:i]
			}
			dur, _ = strconv.ParseFloat(v, 64)
		case l == "" || l[0] == '#':
		default:
			name := filepath.Base(l)
			num := int64(-1)
			if i, j := strings.LastIndexByte(name, '_'), strings.LastIndexByte(name, '.'); i >= 0 && j > i {
				num, _ = strconv.ParseInt(name[i+1:j], 10, 64)
			}
			out = append(out, diskSeg{name: name, dur: dur, num: num})
			dur = 0
		}
	}
	return out, st.ModTime(), true
}

// startAdopt begins reading the running encoder's on-disk HLS, when there is
// a live one. Returns whether an adoption started.
func (s *Stream) startAdopt() bool {
	dir := s.d.streamsDir
	if dir == "" {
		return false
	}
	pl := filepath.Join(dir, itoa(s.id)+"_.m3u8")
	segs, mod, ok := readPlaylist(pl)
	if !ok || len(segs) == 0 || time.Since(mod) > adoptStale(s.d.cfg()) {
		return false
	}
	s.mu.Lock()
	if s.adoptStop != nil {
		close(s.adoptStop)
	}
	stop := make(chan struct{})
	s.adoptStop = stop
	s.regAt = time.Now()
	s.mu.Unlock()
	go s.adopt(pl, stop)
	return true
}

// stopAdopt ends an adoption (s.mu held).
func (s *Stream) stopAdoptLocked() {
	if s.adoptStop != nil {
		close(s.adoptStop)
		s.adoptStop = nil
	}
}

// adoptStale: a playlist unchanged for this long has no encoder behind it.
func adoptStale(c Config) time.Duration {
	return time.Duration(maxInt(20, 3*c.HlsTargetSec)) * time.Second
}

// adopt feeds the on-disk segments into the stream at real-time pace.
func (s *Stream) adopt(pl string, stop chan struct{}) {
	logf("stream", "stream %d: adopting the running encoder from %s", s.id, pl)
	defer func() {
		s.mu.Lock()
		if s.adoptStop == stop {
			s.adoptStop = nil
		}
		s.mu.Unlock()
	}()
	dir := filepath.Dir(pl)
	last := int64(-1)
	var queue []diskSeg
	first := true
	lastChange := time.Now()
	stopped := func() bool {
		select {
		case <-stop:
			return true
		default:
		}
		s.mu.Lock()
		connected := s.ingConn != nil
		s.mu.Unlock()
		return connected
	}
	for {
		if stopped() {
			logf("stream", "stream %d: adoption ended (encoder reconnected or stream re-registered)", s.id)
			return
		}
		segs, mod, ok := readPlaylist(pl)
		if ok && len(segs) > 0 {
			if first {
				// Start one segment behind live: the newest complete segment goes in
				// at once, so a viewer has a keyframe to join at straight away.
				s.discontinuity()
				queue = append(queue, segs[len(segs)-1])
				last = segs[len(segs)-1].num
				first = false
			} else {
				newest := segs[len(segs)-1].num
				if newest < last {
					// The encoder restarted its numbering (stream restarted by the
					// panel): follow the new list from its newest segment.
					s.discontinuity()
					queue = append(queue[:0], segs[len(segs)-1])
					last = newest
				}
				for _, g := range segs {
					if g.num > last {
						queue = append(queue, g)
						last = g.num
					}
				}
			}
			if len(queue) > 0 {
				lastChange = time.Now()
			}
		}
		if (!ok || len(queue) == 0) && time.Since(lastChange) > adoptStale(s.d.cfg()) && time.Since(mod) > adoptStale(s.d.cfg()) {
			logf("stream", "stream %d: adoption ended (the on-disk playlist stopped changing)", s.id)
			return
		}
		if len(queue) == 0 {
			select {
			case <-stop:
			case <-time.After(250 * time.Millisecond):
			}
			continue
		}
		g := queue[0]
		queue = queue[1:]
		data, err := os.ReadFile(filepath.Join(dir, g.name))
		if err != nil || len(data) == 0 {
			continue // deleted before we got to it: the next one follows
		}
		burst := len(queue) == 0 && g.num == last && s.firstAdoptFeed()
		if burst {
			s.feed(data)
			continue
		}
		// Real-time pace over the segment's duration; faster when behind.
		dur := g.dur
		if dur <= 0 {
			dur = float64(s.d.cfg().HlsTargetSec)
		}
		if len(queue) > 0 {
			dur /= 1.5
		}
		const tick = 100 * time.Millisecond
		steps := int(dur/tick.Seconds() + 0.5)
		if steps < 1 {
			steps = 1
		}
		per := (len(data)/steps/tsPacket + 1) * tsPacket
		start := time.Now()
		for off, i := 0, 0; off < len(data); i++ {
			end := off + per
			if end > len(data) {
				end = len(data)
			}
			if stopped() {
				logf("stream", "stream %d: adoption ended (encoder reconnected or stream re-registered)", s.id)
				return
			}
			s.feed(data[off:end])
			off = end
			if wait := time.Until(start.Add(time.Duration(i+1) * tick)); wait > 0 {
				select {
				case <-stop:
					logf("stream", "stream %d: adoption ended (stream re-registered or removed)", s.id)
					return
				case <-time.After(wait):
				}
			}
		}
	}
}

// firstAdoptFeed reports (once) that the stream has had nothing fed yet.
func (s *Stream) firstAdoptFeed() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.lastData.IsZero()
}
