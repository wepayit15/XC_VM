package agent

import (
	"crypto/ed25519"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"

	"xcdm/xc_agent/internal/cc"
)

// The data plane (ADR 0004, Phase 8): the relay and file tickets, the
// relay-nonce window and file digests for the node's PHP, and the loopback
// proxy on 127.0.0.1:31290 the node's encoders read through.

const relayAddr = "127.0.0.1:31290"
const dpEpoch = 10800
const chunkSize = 4194304

type ticketStore struct {
	Epoch int64                        `json:"epoch"`
	From  int64                        `json:"from"`
	Relay map[string]string            `json:"relay"` // stream id -> rly wire
	Files map[string]map[string]string `json:"files"` // ref -> stream id -> fil wire
}

type DataPlane struct {
	a       *Agent
	mu      sync.Mutex
	t       ticketStore
	key     string
	bound   bool
	fails   int
	since   int64
	lastErr string
	nmu     sync.Mutex
	cur     map[string]bool
	prev    map[string]bool
	rotAt   time.Time
}

func NewDataPlane(a *Agent) *DataPlane {
	d := &DataPlane{a: a, cur: map[string]bool{}, prev: map[string]bool{}, rotAt: time.Now()}
	if b, err := os.ReadFile(a.Dir + "replica/tickets.json"); err == nil {
		_ = json.Unmarshal(b, &d.t)
	}
	if d.t.Relay == nil {
		d.t.Relay = map[string]string{}
	}
	if d.t.Files == nil {
		d.t.Files = map[string]map[string]string{}
	}
	k, err := os.ReadFile(a.Dir + ".relay.key")
	if err != nil || len(strings.TrimSpace(string(k))) < 40 {
		k = []byte(cc.B64URL(cc.Rand(32)))
		_ = WriteAtomic(a.Dir+".relay.key", k, 0o600)
	}
	d.key = strings.TrimSpace(string(k))
	return d
}

func (d *DataPlane) save() {
	b, _ := json.Marshal(d.t)
	_ = WriteAtomic(d.a.Dir+"replica/tickets.json", b, 0o600)
}

// ── /v1/nonce: a 180 s window of relay nonces, refusing when full ──────

func (d *DataPlane) Nonce(w http.ResponseWriter, r *http.Request) {
	x, _ := readRec(r)
	n, _ := x["nonce"].(string)
	if len(n) != 32 {
		writeJSON(w, 400, map[string]any{"error": "BAD_REQUEST"})
		return
	}
	d.nmu.Lock()
	defer d.nmu.Unlock()
	if time.Since(d.rotAt) > 90*time.Second {
		d.prev, d.cur, d.rotAt = d.cur, map[string]bool{}, time.Now()
	}
	if d.cur[n] || d.prev[n] {
		writeJSON(w, 200, map[string]any{"fresh": false})
		return
	}
	if len(d.cur)+len(d.prev) >= 100000 {
		writeJSON(w, 503, map[string]any{"error": "FULL"})
		return
	}
	d.cur[n] = true
	writeJSON(w, 200, map[string]any{"fresh": true})
}

// ── /v1/file_digest: the owner's word for a chunk, signed by the node key ──

var hex64 = regexp.MustCompile(`^[0-9a-f]{64}$`)
var hex32 = regexp.MustCompile(`^[0-9a-f]{32}$`)
var tidRe = regexp.MustCompile(`^[A-Za-z0-9_-]{8,64}$`)

func (d *DataPlane) FileDigest(w http.ResponseWriter, r *http.Request) {
	x, ok := readRec(r)
	tid, _ := x["tid"].(string)
	sha, _ := x["sha256"].(string)
	owner, size, iat := intv(x["owner_sid"]), intv(x["size"]), intv(x["iat"])
	_, hasOff := x["offset"]
	_, hasTot := x["total"]
	nonce, _ := x["nonce"].(string)
	if !ok || !tidRe.MatchString(tid) || !hex64.MatchString(sha) || owner <= 0 || size < 0 || hasOff != hasTot || (nonce != "" && (!hasOff || !hex32.MatchString(nonce))) {
		writeJSON(w, 400, map[string]any{"error": "BAD_REQUEST"})
		return
	}
	d.a.S.mu.Lock()
	own := d.a.S.ServerID
	d.a.S.mu.Unlock()
	if owner != own {
		writeJSON(w, 400, map[string]any{"error": "NOT_OWNER"})
		return
	}
	var off, tot *int64
	if hasOff {
		o, t := intv(x["offset"]), intv(x["total"])
		if o < 0 || t < o+size {
			writeJSON(w, 400, map[string]any{"error": "BAD_REQUEST"})
			return
		}
		off, tot = &o, &t
	}
	doc := cc.FileDigestDoc(tid, owner, size, sha, iat, off, tot, nonce)
	sk, err := d.a.S.SignKey()
	if err != nil {
		writeJSON(w, 503, map[string]any{"error": "KEY"})
		return
	}
	writeJSON(w, 200, map[string]any{"header": cc.B64URL(doc) + "." + cc.B64URL(cc.NodeSign(sk, "digest", doc))})
}

// ── tickets ────────────────────────────────────────────────────────────

func (d *DataPlane) panel() []byte { p, _ := d.a.S.PanelSign(); return p }

// keepRelay: the ticket verifies now and names this node, its generation
// and the stream.
func (d *DataPlane) checkTicket(tag, wire string, stream string, ref string) bool {
	m, ok := cc.TicketVerify(d.panel(), tag, wire, d.a.C.NowMs()/1000)
	if !ok {
		return false
	}
	d.a.S.mu.Lock()
	sid, gen := d.a.S.ServerID, d.a.S.Gen
	d.a.S.mu.Unlock()
	if tag == "rly" {
		return intv(m["child_sid"]) == sid && intv(m["child_gen"]) == gen && str(m["stream_id"]) == stream
	}
	return intv(m["fetcher_sid"]) == sid && intv(m["fetcher_gen"]) == gen && str(m["ref"]) == ref
}

// takeTickets stores one stream's {files, relay}.
func (d *DataPlane) takeTickets(stream string, t any) {
	d.mu.Lock()
	defer d.mu.Unlock()
	delete(d.t.Relay, stream)
	for ref, m := range d.t.Files {
		delete(m, stream)
		if len(m) == 0 {
			delete(d.t.Files, ref)
		}
	}
	tm, _ := t.(map[string]any)
	if tm == nil {
		return
	}
	if rw, ok := tm["relay"].(string); ok && d.checkTicket("rly", rw, stream, "") {
		d.t.Relay[stream] = rw
	}
	if files, ok := tm["files"].(map[string]any); ok {
		for ref, fw := range files {
			if s, ok := fw.(string); ok && d.checkTicket("fil", s, "", ref) {
				if d.t.Files[ref] == nil {
					d.t.Files[ref] = map[string]string{}
				}
				d.t.Files[ref][stream] = s
			}
		}
	}
}

// FromRecord takes the tickets in a stored record's data.
func (d *DataPlane) FromRecord(stream string, data json.RawMessage) {
	var x struct {
		Tickets any `json:"tickets"`
	}
	if json.Unmarshal(data, &x) == nil {
		d.takeTickets(stream, x.Tickets)
		d.mu.Lock()
		d.save()
		d.mu.Unlock()
	}
}

func (d *DataPlane) Removed(stream string) {
	d.takeTickets(stream, nil)
	d.mu.Lock()
	d.save()
	d.mu.Unlock()
}

// Ask is what a streams delta asks of tickets (nil: nothing).
func (d *DataPlane) Ask() map[string]any {
	if !d.a.flowOn(FlowDataplane) {
		d.mu.Lock()
		if d.t.Epoch != 0 {
			d.t.Epoch, d.t.From = 0, 0
			d.save()
		}
		d.mu.Unlock()
		return nil
	}
	cur := d.a.C.NowMs() / 1000 / dpEpoch
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.t.Epoch >= cur && d.t.From == 0 {
		return nil
	}
	return map[string]any{"epoch": d.t.Epoch, "from": d.t.From}
}

// Refresh takes a delta reply's `tickets`; true while more pages wait.
func (d *DataPlane) Refresh(t map[string]any) bool {
	streams, _ := t["streams"].(map[string]any)
	for id, tk := range streams {
		d.takeTickets(id, tk)
	}
	epoch, _ := num(t["epoch"])
	next, hasNext := num(t["next"])
	d.mu.Lock()
	defer d.mu.Unlock()
	if t["withheld"] == true {
		d.t.From = 0
	} else if hasNext {
		if d.t.From == 0 || epoch < d.t.Epoch {
			d.t.Epoch = epoch
		}
		d.t.From = next
	} else {
		d.t.Epoch, d.t.From = epoch, 0
	}
	d.save()
	return hasNext && t["withheld"] != true
}

// ── the servers section ────────────────────────────────────────────────

type serverRow struct {
	ID        int64  `json:"id"`
	IsMain    int64  `json:"is_main"`
	ServerIP  string `json:"server_ip"`
	PrivateIP string `json:"private_ip"`
	HTTPPort  int64  `json:"http_broadcast_port"`
}

type nodeRow struct {
	Sid   int64  `json:"sid"`
	Gen   int64  `json:"gen"`
	State string `json:"state"`
	EdPub string `json:"ed_pub"`
}

func (d *DataPlane) servers() (map[int64]serverRow, map[int64]nodeRow) {
	var doc struct {
		Data struct {
			Servers []serverRow `json:"servers"`
			Nodes   []nodeRow   `json:"nodes"`
		} `json:"data"`
	}
	b, _ := os.ReadFile(d.a.Dir + "replica/servers.json")
	_ = json.Unmarshal(b, &doc)
	s, n := map[int64]serverRow{}, map[int64]nodeRow{}
	for _, x := range doc.Data.Servers {
		s[x.ID] = x
	}
	for _, x := range doc.Data.Nodes {
		n[x.Sid] = x
	}
	return s, n
}

func (d *DataPlane) baseURL(to int64) (string, error) {
	s, _ := d.servers()
	t, ok := s[to]
	if !ok {
		return "", errors.New("unknown server")
	}
	d.a.S.mu.Lock()
	me := s[d.a.S.ServerID]
	d.a.S.mu.Unlock()
	host := t.ServerIP
	if t.PrivateIP != "" && me.PrivateIP != "" {
		host = t.PrivateIP
	}
	port := t.HTTPPort
	if port == 0 {
		port = 80
	}
	return "http://" + net.JoinHostPort(host, strconv.FormatInt(port, 10)), nil
}

// ── the loopback proxy ─────────────────────────────────────────────────

func (d *DataPlane) Serve() {
	back := time.Second
	for {
		l, err := net.Listen("tcp", relayAddr)
		if err != nil {
			d.mu.Lock()
			d.bound, d.fails, d.lastErr = false, d.fails+1, err.Error()
			if d.since == 0 {
				d.since = time.Now().UnixMilli()
			}
			d.mu.Unlock()
			log.Printf("relay proxy: cannot bind %s: %v (retry in %s)", relayAddr, err, back)
			time.Sleep(back)
			if back < 30*time.Second {
				back *= 2
			}
			continue
		}
		d.mu.Lock()
		d.bound, d.fails, d.lastErr, d.since = true, 0, "", time.Now().UnixMilli()
		d.mu.Unlock()
		_ = WriteAtomic(d.a.Dir+"relay.key", []byte(d.key), 0o600)
		srv := &http.Server{Handler: http.HandlerFunc(d.proxy), ReadHeaderTimeout: 10 * time.Second}
		err = srv.Serve(l)
		_ = os.Remove(d.a.Dir + "relay.key")
		log.Printf("relay proxy stopped: %v", err)
		time.Sleep(time.Second)
	}
}

func (d *DataPlane) Status() map[string]any {
	d.mu.Lock()
	defer d.mu.Unlock()
	return map[string]any{"bound": d.bound, "failures": d.fails, "error": d.lastErr, "since_ms": d.since}
}

var relayPath = regexp.MustCompile(`^/relay/([A-Za-z0-9_-]+)/([0-9]{1,10})\.ts$`)
var filePath = regexp.MustCompile(`^/xfile/([A-Za-z0-9_-]+)/([0-9a-f]{32})(\.[a-z0-9]{1,8})?$`)

func (d *DataPlane) proxy(w http.ResponseWriter, r *http.Request) {
	if !d.a.flowOn(FlowDataplane) {
		http.Error(w, "data plane off", 503)
		return
	}
	if m := relayPath.FindStringSubmatch(r.URL.Path); m != nil && m[1] == d.key {
		d.relay(w, r, m[2])
		return
	}
	if m := filePath.FindStringSubmatch(r.URL.Path); m != nil && m[1] == d.key {
		d.xfile(w, r, m[2])
		return
	}
	http.NotFound(w, r)
}

func (d *DataPlane) relay(w http.ResponseWriter, r *http.Request, stream string) {
	d.mu.Lock()
	wire := d.t.Relay[stream]
	d.mu.Unlock()
	if wire == "" || !d.checkTicket("rly", wire, stream, "") {
		http.Error(w, "no relay ticket", 403)
		return
	}
	m, _ := cc.TicketVerify(d.panel(), "rly", wire, d.a.C.NowMs()/1000)
	base, err := d.baseURL(intv(m["parent_sid"]))
	if err != nil {
		http.Error(w, err.Error(), 502)
		return
	}
	target := "/admin/live?stream=" + stream + "&extension=ts"
	if r.URL.Query().Get("prebuffer") == "1" {
		target += "&prebuffer=1"
	}
	sk, _ := d.a.S.SignKey()
	req, _ := http.NewRequestWithContext(r.Context(), "GET", base+target, nil)
	req.Header.Set("X-XCVM-Relay", wire)
	req.Header.Set("X-XCVM-Relay-Auth", cc.RelayAuthHeader(sk, wire, "GET", target, uint64(d.a.C.NowMs()), nil))
	res, err := relayClient.Do(req)
	if err != nil {
		http.Error(w, "parent: "+err.Error(), 502)
		return
	}
	defer res.Body.Close()
	for _, h := range []string{"Content-Type"} {
		if v := res.Header.Get(h); v != "" {
			w.Header().Set(h, v)
		}
	}
	w.WriteHeader(res.StatusCode)
	buf := make([]byte, 64<<10)
	fl, _ := w.(http.Flusher)
	for {
		n, err := res.Body.Read(buf)
		if n > 0 {
			if _, werr := w.Write(buf[:n]); werr != nil {
				return
			}
			if fl != nil {
				fl.Flush()
			}
		}
		if err != nil {
			return
		}
	}
}

// fileTicket picks the file ticket for ref that expires last.
func (d *DataPlane) fileTicket(ref string) (string, map[string]any) {
	d.mu.Lock()
	cands := []string{}
	for _, wv := range d.t.Files[ref] {
		cands = append(cands, wv)
	}
	d.mu.Unlock()
	var best string
	var bm map[string]any
	for _, c := range cands {
		m, ok := cc.TicketVerify(d.panel(), "fil", c, d.a.C.NowMs()/1000)
		if !ok || !d.checkTicket("fil", c, "", ref) {
			continue
		}
		if bm == nil || intv(m["exp"]) > intv(bm["exp"]) {
			best, bm = c, m
		}
	}
	return best, bm
}

func (d *DataPlane) ownerKey(owner int64) []byte {
	s, n := d.servers()
	if s[owner].IsMain == 1 {
		if x, ok := n[owner]; !ok || x.EdPub == "" {
			return nil // MAIN: the panel's `dig`
		}
	}
	x, ok := n[owner]
	if !ok || x.State != "active" {
		return []byte{}
	}
	k, _ := base64.StdEncoding.DecodeString(x.EdPub)
	return k
}

// xfile serves /xfile/<k>/<ref> by 4 MiB chunks from the owner, each
// checked against its digest before a byte of it is passed on.
func (d *DataPlane) xfile(w http.ResponseWriter, r *http.Request, ref string) {
	var start, end int64 = 0, -1
	if rg := r.Header.Get("Range"); rg != "" {
		spec := strings.TrimPrefix(rg, "bytes=")
		a, b, ok := strings.Cut(spec, "-")
		if !ok || strings.Contains(spec, ",") {
			http.Error(w, "bad range", 416)
			return
		}
		if a == "" {
			n, _ := strconv.ParseInt(b, 10, 64)
			start = -n
		} else {
			start, _ = strconv.ParseInt(a, 10, 64)
			if b != "" {
				end, _ = strconv.ParseInt(b, 10, 64)
			}
		}
	}
	headed := false
	var total int64 = -1
	off := start
	if off < 0 {
		off = 0
	}
	for {
		wire, m := d.fileTicket(ref)
		if wire == "" {
			if !headed {
				http.Error(w, "no file ticket", 403)
			}
			return
		}
		owner := intv(m["owner_sid"])
		base, err := d.baseURL(owner)
		if err != nil {
			if !headed {
				http.Error(w, err.Error(), 502)
			}
			return
		}
		chunkOff := off - off%chunkSize
		body, digest, err := d.chunk(r, base, wire, owner, chunkOff)
		if err != nil {
			if !headed {
				http.Error(w, err.Error(), 502)
			}
			log.Printf("xfile %s: %v", ref, err)
			return
		}
		if total < 0 {
			total = intv(digest["total"])
			if start < 0 {
				start = total + start
				if start < 0 {
					start = 0
				}
				off = start
				chunkOff = off - off%chunkSize
				if chunkOff != intv(digest["offset"]) {
					continue
				}
			}
			if end < 0 || end >= total {
				end = total - 1
			}
			if start >= total && total > 0 {
				http.Error(w, "range not satisfiable", 416)
				return
			}
			w.Header().Set("Accept-Ranges", "bytes")
			w.Header().Set("Content-Length", strconv.FormatInt(end-start+1, 10))
			if r.Header.Get("Range") != "" {
				w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", start, end, total))
				w.WriteHeader(206)
			} else {
				w.WriteHeader(200)
			}
			headed = true
		}
		from := off - chunkOff
		to := int64(len(body))
		if chunkOff+to-1 > end {
			to = end - chunkOff + 1
		}
		if from < to {
			if _, err := w.Write(body[from:to]); err != nil {
				return
			}
		}
		off = chunkOff + int64(len(body))
		if off > end || len(body) == 0 {
			return
		}
	}
}

func (d *DataPlane) chunk(r *http.Request, base, wire string, owner, off int64) ([]byte, map[string]any, error) {
	target := fmt.Sprintf("/xfile?o=%d&n=%d", off, chunkSize)
	wait := 250 * time.Millisecond
	sk, _ := d.a.S.SignKey()
	for attempt := 0; attempt < 5; attempt++ {
		nonce := cc.Rand(16)
		req, _ := http.NewRequestWithContext(r.Context(), "GET", base+target, nil)
		req.Header.Set("X-XCVM-File", wire)
		req.Header.Set("X-XCVM-File-Auth", cc.RelayAuthHeader(sk, wire, "GET", target, uint64(d.a.C.NowMs()), nonce))
		res, err := (&http.Client{Timeout: 60 * time.Second}).Do(req)
		if err != nil {
			return nil, nil, err
		}
		if res.StatusCode == 429 || res.StatusCode == 503 {
			res.Body.Close()
			time.Sleep(wait)
			if wait < 4*time.Second {
				wait *= 2
			}
			continue
		}
		body, err := io.ReadAll(io.LimitReader(res.Body, chunkSize+1))
		hdr := res.Header.Get("X-XCVM-File-Digest")
		res.Body.Close()
		if err != nil || res.StatusCode != 200 {
			return nil, nil, fmt.Errorf("owner answered %d", res.StatusCode)
		}
		doc, sig, ok := cc.SplitSigned(hdr, 2048)
		if !ok {
			return nil, nil, errors.New("no digest")
		}
		key := d.ownerKey(owner)
		var good bool
		if key == nil {
			good = cc.PanelVerify(d.panel(), "dig", doc, sig)
		} else {
			good = len(key) == 32 && cc.NodeVerify(key, "digest", doc, sig)
		}
		var dg map[string]any
		if !good || json.Unmarshal(doc, &dg) != nil {
			return nil, nil, errors.New("digest does not verify")
		}
		tm, _ := cc.TicketVerify(d.panel(), "fil", wire, d.a.C.NowMs()/1000)
		sum := cc.Sha(body)
		if str(dg["typ"]) != "xcvm-file-digest" || str(dg["tid"]) != str(tm["tid"]) || intv(dg["owner_sid"]) != owner || intv(dg["offset"]) != off ||
			intv(dg["size"]) != int64(len(body)) || str(dg["sha256"]) != hex.EncodeToString(sum) {
			return nil, nil, errors.New("chunk does not match its digest")
		}
		if n, ok := dg["nonce"].(string); ok && n != hex.EncodeToString(nonce) {
			return nil, nil, errors.New("digest names another request")
		}
		if intv(dg["total"]) > off+int64(len(body)) && len(body) != chunkSize {
			return nil, nil, errors.New("short chunk")
		}
		return body, dg, nil
	}
	return nil, nil, errors.New("owner busy")
}

var _ = ed25519.PublicKeySize

// relayClient is shared by every parent relay (open-0.2.5: was a new Transport
// per request, whose idle connection was never closed).
var relayClient = &http.Client{Timeout: 0, Transport: &http.Transport{
	ResponseHeaderTimeout: 20 * time.Second,
	MaxIdleConnsPerHost:   8,
	IdleConnTimeout:       60 * time.Second,
}}
