package agent

import (
	"bufio"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"
)

// The event lanes (EventSpool): PHP appends ndjson files under
// config/cluster/spool/<lane>/; the agent numbers them into its outbox
// (config/cluster/outbox/<lane>/<first>-<count>.ndjson, so a batch is sent
// again byte for byte until MAIN has it) and sends them with `events`.

const maxBatchEvents = 500
const maxBatchBytes = 2 << 20

type lane struct {
	wake     chan struct{}
	name     string
	pace     time.Duration
	mu       sync.Mutex
	next     int64 // the next useq to give
	cursor   int64 // MAIN's, as last heard (-1 unknown)
	inflight int
	sent     int64
}

type Outbox struct {
	a     *Agent
	dir   string
	spool string
	lanes map[string]*lane
	wake  chan struct{}
	busy  int64
	mu    sync.Mutex
}

type laneState struct {
	Next map[string]int64 `json:"next"`
}

func NewOutbox(a *Agent) *Outbox {
	o := &Outbox{a: a, dir: a.Dir + "outbox/", spool: a.Dir + "spool/", wake: make(chan struct{}, 1),
		lanes: map[string]*lane{"p0": {name: "p0", pace: 200 * time.Millisecond, cursor: -1, wake: make(chan struct{}, 1)}, "p1": {name: "p1", pace: 2 * time.Second, cursor: -1, wake: make(chan struct{}, 1)}}}
	var st laneState
	if b, err := os.ReadFile(o.dir + "lanes.json"); err == nil && json.Unmarshal(b, &st) == nil {
		for k, v := range st.Next {
			if l := o.lanes[k]; l != nil {
				l.next = v
			}
		}
	}
	for _, l := range o.lanes {
		if l.next < 1 {
			l.next = 1
		}
		_ = os.MkdirAll(o.dir+l.name, 0o750)
		_ = os.MkdirAll(o.spool+l.name, 0o750)
	}
	return o
}

func (o *Outbox) save() {
	st := laneState{Next: map[string]int64{}}
	for k, l := range o.lanes {
		l.mu.Lock()
		st.Next[k] = l.next
		l.mu.Unlock()
	}
	b, _ := json.Marshal(st)
	_ = WriteAtomic(o.dir+"lanes.json", b, 0o640)
}

// Cursors from hello: a lane never numbers at or below MAIN's cursor.
func (o *Outbox) Cursors(c map[string]any) {
	for k, l := range o.lanes {
		v, ok := num(c[k])
		if !ok {
			continue
		}
		l.mu.Lock()
		l.cursor = v
		if pending := o.pendingFiles(k); len(pending) == 0 && l.next <= v {
			l.next = v + 1
		}
		l.mu.Unlock()
	}
	o.save()
}

type batchFile struct {
	path  string
	first int64
	count int64
}

func (o *Outbox) pendingFiles(name string) []batchFile {
	ents, _ := os.ReadDir(o.dir + name)
	var out []batchFile
	for _, e := range ents {
		n := strings.TrimSuffix(e.Name(), ".ndjson")
		a, b, ok := strings.Cut(n, "-")
		if !ok || !strings.HasSuffix(e.Name(), ".ndjson") {
			continue
		}
		f, err1 := strconv.ParseInt(a, 10, 64)
		c, err2 := strconv.ParseInt(b, 10, 64)
		if err1 != nil || err2 != nil {
			continue
		}
		out = append(out, batchFile{o.dir + name + "/" + e.Name(), f, c})
	}
	sort.Slice(out, func(i, j int) bool { return out[i].first < out[j].first })
	return out
}

// number moves what PHP spooled into numbered batches in the outbox.
func (o *Outbox) number(l *lane) error {
	ents, err := os.ReadDir(o.spool + l.name)
	if err != nil {
		return nil
	}
	var names []string
	for _, e := range ents {
		if strings.HasSuffix(e.Name(), ".ndjson") && !strings.HasPrefix(e.Name(), ".") {
			names = append(names, e.Name())
		}
	}
	sort.Strings(names)
	var buf bytes.Buffer
	var count int64
	var taken []string
	flush := func() error {
		if count == 0 {
			return nil
		}
		l.mu.Lock()
		first := l.next
		l.mu.Unlock()
		p := fmt.Sprintf("%s%s/%020d-%d.ndjson", o.dir, l.name, first, count)
		if err := WriteAtomic(p, buf.Bytes(), 0o640); err != nil {
			return err
		}
		l.mu.Lock()
		l.next = first + count
		l.mu.Unlock()
		o.save()
		for _, t := range taken {
			_ = os.Remove(t)
		}
		buf.Reset()
		count, taken = 0, nil
		return nil
	}
	for _, n := range names {
		p := o.spool + l.name + "/" + n
		raw, err := os.ReadFile(p)
		if err != nil {
			continue
		}
		sc := bufio.NewScanner(bytes.NewReader(raw))
		sc.Buffer(make([]byte, 1<<20), 8<<20)
		var lines [][]byte
		for sc.Scan() {
			ln := bytes.TrimSpace(sc.Bytes())
			if len(ln) > 0 && json.Valid(ln) {
				lines = append(lines, append([]byte{}, ln...))
			}
		}
		if count > 0 && (count+int64(len(lines)) > maxBatchEvents || buf.Len()+len(raw) > maxBatchBytes) {
			if err := flush(); err != nil {
				return err
			}
		}
		for _, ln := range lines {
			buf.Write(ln)
			buf.WriteByte('\n')
			count++
		}
		taken = append(taken, p)
	}
	return flush()
}

func readBatch(p string) ([]json.RawMessage, error) {
	raw, err := os.ReadFile(p)
	if err != nil {
		return nil, err
	}
	var out []json.RawMessage
	for _, ln := range bytes.Split(raw, []byte("\n")) {
		ln = bytes.TrimSpace(ln)
		if len(ln) > 0 {
			out = append(out, json.RawMessage(ln))
		}
	}
	return out, nil
}

// send sends the lane's batches in order.
func (o *Outbox) send(l *lane) error {
	for _, b := range o.pendingFiles(l.name) {
		evs, err := readBatch(b.path)
		if err != nil {
			return err
		}
		l.mu.Lock()
		l.inflight = len(evs)
		l.mu.Unlock()
		doc, err := o.a.Call("events", map[string]any{"lane": l.name, "first_useq": b.first, "events": evs}, 30*time.Second)
		l.mu.Lock()
		l.inflight = 0
		l.mu.Unlock()
		if err != nil {
			var d *Denial
			if errors.As(err, &d) && d.Reason == "USEQ_GAP" {
				exp, _ := num(d.Doc["expected_useq"])
				if exp > b.first+b.count-1 {
					// MAIN has all of it already (an earlier copy).
					_ = os.Remove(b.path)
					continue
				}
				log.Printf("events %s: MAIN expects #%d, the outbox holds #%d", l.name, exp, b.first)
			}
			if errors.As(err, &d) && d.Reason == "RATE_LIMITED" {
				o.mu.Lock()
				o.busy++
				o.mu.Unlock()
			}
			return err
		}
		if u, ok := num(doc["useq"]); ok {
			l.mu.Lock()
			l.cursor = u
			l.sent += b.count
			l.mu.Unlock()
		}
		_ = os.Remove(b.path)
	}
	return nil
}

// Run drains the lanes while the agent lives.
func (o *Outbox) Run() {
	for _, l := range o.lanes {
		go func(l *lane) {
			back := l.pace
			for {
				if o.a.ready() {
					_ = o.number(l)
					if err := o.send(l); err != nil {
						if back < 30*time.Second {
							back *= 2
						}
					} else {
						back = l.pace
					}
				}
				select {
				case <-time.After(back):
				case <-l.wake:
				}
			}
		}(l)
	}
}

// Status is the lanes as /v1/status reports them.
func (o *Outbox) Status() []any {
	var out []any
	for _, name := range []string{"p0", "p1"} {
		l := o.lanes[name]
		files, bytes, oldest := 0, int64(0), int64(0)
		for _, dir := range []string{o.spool + name, o.dir + name} {
			ents, _ := os.ReadDir(dir)
			for _, e := range ents {
				if !strings.HasSuffix(e.Name(), ".ndjson") {
					continue
				}
				if fi, err := e.Info(); err == nil {
					files++
					bytes += fi.Size()
					if m := fi.ModTime().UnixMilli(); oldest == 0 || m < oldest {
						oldest = m
					}
				}
			}
		}
		l.mu.Lock()
		out = append(out, map[string]any{"name": name, "files": files, "bytes": bytes, "oldest_ms": oldest, "cursor": l.cursor, "inflight": l.inflight})
		l.mu.Unlock()
	}
	return out
}

var _ = filepath.Join

// Kick wakes the P0 lane (a registry event was spooled).
func (o *Outbox) Kick() {
	select {
	case o.lanes["p0"].wake <- struct{}{}:
	default:
	}
}
