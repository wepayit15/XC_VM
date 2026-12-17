package main

import (
	"context"
	"crypto/tls"
	"io"
	"log"
	"net"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"strings"
	"sync"
	"time"
)

// pullSource is a proxy stream's source config (PUT /streams/<id>).
type pullSource struct {
	URLs   []string `json:"urls"`
	UA     string   `json:"ua"`
	Proxy  string   `json:"proxy"`
	Cookie string   `json:"cookie"`
	FFmpeg string   `json:"ffmpeg"`
	Key    string   `json:"key"`
	IV     string   `json:"iv"`
}

// ensureRunning starts the puller of a pull stream if it is not running.
func (s *Stream) ensureRunning() {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.lastActive = time.Now()
	if s.ingest || s.running || s.src == nil {
		return
	}
	s.running = true
	s.stop = make(chan struct{})
	go s.pull(s.src, s.stop)
}

// stopPuller ends a pull stream's puller.
func (s *Stream) stopPuller() {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.running && s.stop != nil {
		close(s.stop)
	}
	s.running = false
}

// pull tries the sources in turn until stopped.
func (s *Stream) pull(src *pullSource, stop chan struct{}) {
	logf("stream", "stream %d: puller started", s.id)
	defer logf("stream", "stream %d: puller stopped", s.id)
	idx := 0
	fails := 0
	for {
		select {
		case <-stop:
			return
		default:
		}
		if len(src.URLs) == 0 {
			return
		}
		u := src.URLs[idx%len(src.URLs)]
		s.discontinuity()
		got := s.pullOne(src, u, stop)
		idx++
		if got {
			fails = 0
		} else {
			fails++
		}
		wait := time.Second
		if fails >= len(src.URLs) {
			wait = 3 * time.Second
		}
		select {
		case <-stop:
			return
		case <-time.After(wait):
		}
	}
}

type countingWriter struct {
	s   *Stream
	got bool
}

func (w *countingWriter) Write(b []byte) (int, error) {
	if len(b) > 0 {
		w.got = true
		w.s.feed(b)
	}
	return len(b), nil
}

// pullOne reads one source until it ends or the puller stops. Direct MPEG-TS
// over HTTP is read as it is; anything else is remuxed by ffmpeg (-c copy).
func (s *Stream) pullOne(src *pullSource, u string, stop chan struct{}) bool {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() {
		select {
		case <-stop:
			cancel()
		case <-ctx.Done():
		}
	}()
	w := &countingWriter{s: s}

	if strings.HasPrefix(u, "http://") || strings.HasPrefix(u, "https://") {
		if ok, direct := s.pullHTTP(ctx, src, u, w); direct {
			return ok
		}
	}
	ff := src.FFmpeg
	if ff == "" {
		ff = s.d.ffmpeg
	}
	args := []string{"-hide_banner", "-loglevel", "error", "-nostdin", "-fflags", "+genpts"}
	if strings.HasPrefix(u, "http") {
		if src.UA != "" {
			args = append(args, "-user_agent", src.UA)
		}
		if src.Proxy != "" {
			args = append(args, "-http_proxy", "http://"+src.Proxy)
		}
		if src.Cookie != "" {
			args = append(args, "-headers", "Cookie: "+src.Cookie+"\r\n")
		}
		args = append(args, "-reconnect", "1", "-reconnect_streamed", "1", "-reconnect_delay_max", "4", "-rw_timeout", "15000000")
	}
	args = append(args, "-i", u, "-map", "0:v?", "-map", "0:a?", "-c", "copy", "-f", "mpegts", "-mpegts_flags", "+initial_discontinuity", "pipe:1")
	cmd := exec.CommandContext(ctx, ff, args...)
	cmd.Stdout = w
	cmd.Stderr = io.Discard
	if err := cmd.Run(); err != nil && ctx.Err() == nil {
		logf("puller", "stream %d: ffmpeg ended: %v", s.id, err)
	}
	return w.got
}

// pullHTTP reads a source that answers video/mp2t directly. direct=false when
// the answer is something else (a playlist…), for ffmpeg to take.
func (s *Stream) pullHTTP(ctx context.Context, src *pullSource, u string, w io.Writer) (ok bool, direct bool) {
	if strings.Contains(strings.ToLower(u), ".m3u8") {
		return false, false
	}
	tr := &http.Transport{
		TLSClientConfig:       &tls.Config{InsecureSkipVerify: s.d.cfg().SourceInsecure},
		ResponseHeaderTimeout: 15 * time.Second,
		DialContext:           (&net.Dialer{Timeout: 10 * time.Second}).DialContext,
	}
	if src.Proxy != "" {
		if pu, err := url.Parse("http://" + src.Proxy); err == nil {
			tr.Proxy = http.ProxyURL(pu)
		}
	}
	defer tr.CloseIdleConnections()
	req, err := http.NewRequestWithContext(ctx, "GET", u, nil)
	if err != nil {
		return false, true
	}
	ua := src.UA
	if ua == "" {
		ua = "Mozilla/5.0"
	}
	req.Header.Set("User-Agent", ua)
	if src.Cookie != "" {
		req.Header.Set("Cookie", src.Cookie)
	}
	resp, err := (&http.Client{Transport: tr}).Do(req)
	if err != nil {
		logf("puller", "stream %d: %v", s.id, err)
		return false, true
	}
	defer resp.Body.Close()
	ct := strings.ToLower(resp.Header.Get("Content-Type"))
	if resp.StatusCode != 200 {
		logf("puller", "stream %d: source answered %d", s.id, resp.StatusCode)
		return false, true
	}
	if !strings.Contains(ct, "mp2t") && !strings.Contains(ct, "octet-stream") && !strings.HasSuffix(strings.ToLower(req.URL.Path), ".ts") {
		return false, false
	}
	// A read that stalls 15 s ends the source.
	buf := make([]byte, 64*1024)
	got := false
	for {
		t := time.AfterFunc(15*time.Second, func() { resp.Body.Close() })
		n, err := resp.Body.Read(buf)
		t.Stop()
		if n > 0 {
			got = true
			w.Write(buf[:n])
		}
		if err != nil {
			return got, true
		}
	}
}

// ── push (ingest) ────────────────────────────────────────────────────────

type ingestListener struct {
	ln   net.Listener
	once sync.Once
}

// startIngest makes the stream push-fed: a unix socket a producer connects to.
func (s *Stream) startIngest(dir string) (string, error) {
	s.mu.Lock()
	if s.ingest && s.sockPath != "" {
		if _, err := os.Stat(s.sockPath); err == nil {
			p := s.sockPath
			s.stopAdoptLocked()
			s.regAt, s.lastData = time.Now(), time.Time{}
			s.chunks, s.cur, s.segs, s.segBuf = nil, nil, nil, s.segBuf[:0]
			s.mu.Unlock()
			return p, nil
		}
	}
	s.mu.Unlock()
	path := dir + "ingest_" + itoa(s.id) + ".sock"
	os.Remove(path)
	ln, err := net.Listen("unix", path)
	if err != nil {
		return "", err
	}
	os.Chmod(path, 0660)
	s.mu.Lock()
	if s.src != nil {
		if s.running && s.stop != nil {
			close(s.stop)
		}
		s.running = false
		s.src = nil
	}
	s.ingest = true
	s.sockPath = path
	s.regAt, s.lastData = time.Now(), time.Time{}
	s.chunks, s.cur, s.segs, s.segBuf = nil, nil, nil, s.segBuf[:0]
	s.mu.Unlock()
	il := &ingestListener{ln: ln}
	s.d.setIngest(s.id, il)
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go s.readIngest(c)
		}
	}()
	logf("ingest", "stream %d: ingest on %s", s.id, path)
	return path, nil
}

func (s *Stream) readIngest(c net.Conn) {
	defer c.Close()
	// One producer at a time: a new connection (a restarted ffmpeg) replaces the old.
	s.mu.Lock()
	if s.ingConn != nil {
		s.ingConn.Close()
	}
	s.ingConn = c
	s.stopAdoptLocked() // the encoder is back on the socket: no more reading from disk
	s.mu.Unlock()
	defer func() {
		s.mu.Lock()
		if s.ingConn == c {
			s.ingConn = nil
		}
		s.mu.Unlock()
	}()
	s.discontinuity()
	buf := make([]byte, 128*1024)
	for {
		n, err := c.Read(buf)
		if n > 0 {
			s.feed(buf[:n])
		}
		if err != nil {
			return
		}
	}
}

func (il *ingestListener) close() {
	il.once.Do(func() {
		addr := il.ln.Addr().String()
		il.ln.Close()
		os.Remove(addr)
	})
}

func logf(cat, f string, a ...any) {
	if debugOn(cat) {
		log.Printf("["+cat+"] "+f, a...)
	}
}
