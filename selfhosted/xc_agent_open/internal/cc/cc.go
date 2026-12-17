// Package cc is the agent's half of the cluster wire: XCVM-SEAL-v1,
// XCVM-BOX-v1, the canonical request/response form and its MAC, node
// signatures, panel signatures, session keys, tickets and relay auth.
// Written from the open panel sources (src/Core/Cluster/Crypto) and checked
// byte for byte against the panel's shared vectors (tests/Support).
package cc

import (
	"bytes"
	"crypto/aes"
	"crypto/cipher"
	"crypto/ecdh"
	"crypto/ed25519"
	"crypto/hkdf"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

func LP(b []byte) []byte {
	out := make([]byte, 4+len(b))
	binary.BigEndian.PutUint32(out, uint32(len(b)))
	copy(out[4:], b)
	return out
}

func LPs(s string) []byte { return LP([]byte(s)) }

func U64(v uint64) []byte {
	out := make([]byte, 8)
	binary.BigEndian.PutUint64(out, v)
	return out
}

func U32(v uint32) []byte {
	out := make([]byte, 4)
	binary.BigEndian.PutUint32(out, v)
	return out
}

func Sha(b []byte) []byte { s := sha256.Sum256(b); return s[:] }

func B64URL(b []byte) string { return base64.RawURLEncoding.EncodeToString(b) }

var b64urlRe = regexp.MustCompile(`^[A-Za-z0-9_-]+$`)

func B64URLDecode(s string) ([]byte, bool) {
	if s == "" || !b64urlRe.MatchString(s) {
		return nil, false
	}
	b, err := base64.RawURLEncoding.DecodeString(s)
	if err != nil {
		return nil, false
	}
	return b, true
}

func Rand(n int) []byte {
	b := make([]byte, n)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return b
}

// ── X25519 ──────────────────────────────────────────────────────────────

func X25519Pub(sk []byte) ([]byte, error) {
	k, err := ecdh.X25519().NewPrivateKey(sk)
	if err != nil {
		return nil, err
	}
	return k.PublicKey().Bytes(), nil
}

func X25519(sk, pub []byte) ([]byte, error) {
	k, err := ecdh.X25519().NewPrivateKey(sk)
	if err != nil {
		return nil, err
	}
	p, err := ecdh.X25519().NewPublicKey(pub)
	if err != nil {
		return nil, err
	}
	s, err := k.ECDH(p)
	if err != nil {
		return nil, err
	}
	if bytes.Equal(s, make([]byte, 32)) {
		return nil, errors.New("low-order point")
	}
	return s, nil
}

// ── AES-256-GCM ─────────────────────────────────────────────────────────

func gcm(key []byte) cipher.AEAD {
	b, err := aes.NewCipher(key)
	if err != nil {
		panic(err)
	}
	g, err := cipher.NewGCM(b)
	if err != nil {
		panic(err)
	}
	return g
}

// ── BOX ─────────────────────────────────────────────────────────────────

const boxMagic = "xb1"

func boxAAD(ctx []byte) []byte { return append([]byte(boxMagic), LP(ctx)...) }

func BoxWith(key, nonce, ctx, plain []byte) []byte {
	if len(key) != 32 || len(nonce) != 12 {
		panic("box key/nonce")
	}
	ct := gcm(key).Seal(nil, nonce, plain, boxAAD(ctx))
	out := append([]byte(boxMagic), nonce...)
	return append(out, ct...)
}

func Box(key, ctx, plain []byte) []byte { return BoxWith(key, Rand(12), ctx, plain) }

func BoxOpen(key, ctx, boxed []byte) ([]byte, bool) {
	if len(key) != 32 || len(boxed) < 3+12+16 || string(boxed[:3]) != boxMagic {
		return nil, false
	}
	p, err := gcm(key).Open(nil, boxed[3:15], boxed[15:], boxAAD(ctx))
	if err != nil {
		return nil, false
	}
	if p == nil {
		p = []byte{}
	}
	return p, true
}

// ── SEAL ────────────────────────────────────────────────────────────────

const sealMagic = "xs1"

func sealKey(shared, ephPub, recipPub []byte, purpose string) []byte {
	k, err := hkdf.Key(sha256.New, shared, append(append([]byte{}, ephPub...), recipPub...), "xcvm/seal/v1/"+purpose, 32)
	if err != nil {
		panic(err)
	}
	return k
}

func sealAAD(purpose string, ctx []byte) []byte {
	return append(append([]byte(sealMagic), LPs(purpose)...), LP(ctx)...)
}

func SealWith(ephSk, nonce, recipPub []byte, purpose string, ctx, plain []byte) ([]byte, error) {
	ephPub, err := X25519Pub(ephSk)
	if err != nil {
		return nil, err
	}
	shared, err := X25519(ephSk, recipPub)
	if err != nil {
		return nil, err
	}
	key := sealKey(shared, ephPub, recipPub, purpose)
	ct := gcm(key).Seal(nil, nonce, plain, sealAAD(purpose, ctx))
	out := append([]byte(sealMagic), ephPub...)
	out = append(out, nonce...)
	return append(out, ct...), nil
}

func Seal(recipPub []byte, purpose string, ctx, plain []byte) ([]byte, error) {
	return SealWith(Rand(32), Rand(12), recipPub, purpose, ctx, plain)
}

func SealOpen(recipSk []byte, purpose string, ctx, sealed []byte) ([]byte, bool) {
	if len(recipSk) != 32 || len(sealed) < 3+32+12+16 || string(sealed[:3]) != sealMagic {
		return nil, false
	}
	ephPub := sealed[3:35]
	shared, err := X25519(recipSk, ephPub)
	if err != nil {
		return nil, false
	}
	myPub, err := X25519Pub(recipSk)
	if err != nil {
		return nil, false
	}
	key := sealKey(shared, ephPub, myPub, purpose)
	p, err := gcm(key).Open(nil, sealed[35:47], sealed[47:], sealAAD(purpose, ctx))
	if err != nil {
		return nil, false
	}
	if p == nil {
		p = []byte{}
	}
	return p, true
}

// ── Canonical ───────────────────────────────────────────────────────────

const PathPrefix = "/cluster/v1/"
const WindowMs = 90000

type Req struct {
	Proto           uint32
	Agent           string
	Method          string
	Path            string
	Query           string
	ContentType     string
	ContentEncoding string
	Node            string
	Epoch           uint64
	TsMs            uint64
	Nonce           []byte
}

func lowerTrim(s string) string { return strings.ToLower(strings.TrimSpace(s)) }

func RequestCtx(r Req) []byte {
	if !strings.HasPrefix(r.Path, PathPrefix) || strings.Contains(r.Path, "?") || len(r.Nonce) != 16 {
		panic("canonical request")
	}
	var b bytes.Buffer
	b.WriteString("xcvm-req-v1")
	b.Write(U32(r.Proto))
	b.Write(LPs(r.Agent))
	b.Write(LPs(strings.ToUpper(r.Method)))
	b.Write(LPs(r.Path))
	b.Write(LPs(CanonicalQuery(r.Query)))
	b.Write(LPs(lowerTrim(r.ContentType)))
	b.Write(LPs(lowerTrim(r.ContentEncoding)))
	b.Write(LPs(r.Node))
	b.Write(U64(r.Epoch))
	b.Write(U64(r.TsMs))
	b.Write(r.Nonce)
	return b.Bytes()
}

func ResponseCtx(reqCtx []byte, status uint32, contentType string, tsMs uint64, nonce []byte) []byte {
	var b bytes.Buffer
	b.WriteString("xcvm-res-v1")
	b.Write(Sha(reqCtx))
	b.Write(U32(status))
	b.Write(LPs(lowerTrim(contentType)))
	b.Write(U64(tsMs))
	b.Write(nonce)
	return b.Bytes()
}

func MAC(key, ctx, body []byte) []byte {
	m := hmac.New(sha256.New, key)
	m.Write([]byte("xcvm-mac-v1"))
	m.Write(LP(ctx))
	m.Write(Sha(body))
	return m.Sum(nil)
}

func VerifyMAC(key, ctx, body, mac []byte) bool {
	return len(mac) == 32 && hmac.Equal(MAC(key, ctx, body), mac)
}

func rawurldecode(s string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		if s[i] == '%' && i+2 < len(s) && isHex(s[i+1]) && isHex(s[i+2]) {
			v, _ := strconv.ParseUint(s[i+1:i+3], 16, 8)
			b.WriteByte(byte(v))
			i += 2
			continue
		}
		b.WriteByte(s[i])
	}
	return b.String()
}

func isHex(c byte) bool {
	return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
}

// RawURLEncode is PHP's rawurlencode: RFC 3986 unreserved kept, the rest %XX.
func RawURLEncode(s string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		c := s[i]
		if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~' {
			b.WriteByte(c)
		} else {
			fmt.Fprintf(&b, "%%%02X", c)
		}
	}
	return b.String()
}

func CanonicalQuery(raw string) string {
	if raw == "" {
		return ""
	}
	type kv struct{ k, v string }
	var pairs []kv
	for _, part := range strings.Split(raw, "&") {
		if part == "" {
			continue
		}
		k, v, _ := strings.Cut(part, "=")
		pairs = append(pairs, kv{
			RawURLEncode(rawurldecode(strings.ReplaceAll(k, "+", " "))),
			RawURLEncode(rawurldecode(strings.ReplaceAll(v, "+", " "))),
		})
	}
	sort.SliceStable(pairs, func(i, j int) bool {
		if pairs[i].k != pairs[j].k {
			return pairs[i].k < pairs[j].k
		}
		return pairs[i].v < pairs[j].v
	})
	out := make([]string, len(pairs))
	for i, p := range pairs {
		out[i] = p.k + "=" + p.v
	}
	return strings.Join(out, "&")
}

// ── Signatures ──────────────────────────────────────────────────────────

var panelTags = map[string]bool{"cmd": true, "blk": true, "den": true, "hlt": true, "dig": true, "pol": true, "rep": true, "bnd": true, "rly": true, "fil": true, "nod": true, "cfg": true, "pre": true, "tok": true, "lea": true}
var nodePurposes = map[string]bool{"request": true, "enrol": true, "relay": true, "digest": true}

func PanelSigInput(tag string, payload []byte) []byte {
	if !panelTags[tag] {
		panic("panel tag " + tag)
	}
	return append(append([]byte("xcvm-sig-v1"), LPs(tag)...), payload...)
}

func PanelVerify(pub []byte, tag string, payload, sig []byte) bool {
	if len(pub) != 32 || len(sig) != 64 || !panelTags[tag] {
		return false
	}
	return ed25519.Verify(ed25519.PublicKey(pub), PanelSigInput(tag, payload), sig)
}

// PanelSign is used only by tests (the panel signs in xcvm_core).
func PanelSign(seed []byte, tag string, payload []byte) []byte {
	return ed25519.Sign(ed25519.NewKeyFromSeed(seed), PanelSigInput(tag, payload))
}

func NodeSigInput(purpose string, payload []byte) []byte {
	if !nodePurposes[purpose] {
		panic("node purpose " + purpose)
	}
	return append(append([]byte("xcvm-node-sig-v1"), LPs(purpose)...), payload...)
}

func NodeSign(sk ed25519.PrivateKey, purpose string, payload []byte) []byte {
	return ed25519.Sign(sk, NodeSigInput(purpose, payload))
}

func NodeVerify(pub []byte, purpose string, payload, sig []byte) bool {
	if len(pub) != 32 || len(sig) != 64 || !nodePurposes[purpose] {
		return false
	}
	return ed25519.Verify(ed25519.PublicKey(pub), NodeSigInput(purpose, payload), sig)
}

// ── Session keys and the token ──────────────────────────────────────────

type Keys struct{ MacUp, MacDown, EncUp, EncDown []byte }

func hm(key []byte, msg string) []byte {
	m := hmac.New(sha256.New, key)
	m.Write([]byte(msg))
	return m.Sum(nil)
}

func SessionKeys(t []byte) Keys {
	return Keys{hm(t, "xcvm/mac/up"), hm(t, "xcvm/mac/down"), hm(t, "xcvm/enc/up"), hm(t, "xcvm/enc/down")}
}

type TokenDoc struct {
	V           int    `json:"v"`
	Typ         string `json:"typ"`
	NodeUUID    string `json:"node_uuid"`
	ServerID    int64  `json:"server_id"`
	Gen         int64  `json:"gen"`
	Epoch       int64  `json:"epoch"`
	Iat         int64  `json:"iat"`
	Nbf         int64  `json:"nbf"`
	Exp         int64  `json:"exp"`
	Kid         string `json:"kid"`
	RotationMin int64  `json:"rotation_min"`
	GraceMin    int64  `json:"grace_min"`
	RefreshAt   int64  `json:"refresh_at"`
	Token       string `json:"token"`
}

// OpenToken opens a sealed token with the per-epoch key and checks the
// panel's `tok` signature: the document and the token's 32 bytes.
func OpenToken(sealed, ephSk, panelPub []byte, nodeUUID string) (*TokenDoc, []byte, error) {
	body, ok := SealOpen(ephSk, "token", []byte(nodeUUID), sealed)
	if !ok || len(body) < 4 {
		return nil, nil, errors.New("token does not open")
	}
	n := int(binary.BigEndian.Uint32(body))
	if 4+n+64 != len(body) {
		return nil, nil, errors.New("token body length")
	}
	doc, sig := body[4:4+n], body[4+n:]
	if !PanelVerify(panelPub, "tok", doc, sig) {
		return nil, nil, errors.New("token signature")
	}
	var d TokenDoc
	if err := json.Unmarshal(doc, &d); err != nil || d.V != 1 || d.Typ != "xcvm-token" || d.NodeUUID != nodeUUID {
		return nil, nil, errors.New("token document")
	}
	t, err := hex.DecodeString(d.Token)
	if err != nil || len(t) != 32 {
		return nil, nil, errors.New("token value")
	}
	return &d, t, nil
}

// ── Tickets, relay auth, file digests ───────────────────────────────────

var ticketKinds = map[string]struct {
	typ string
	max int64
}{"rly": {"xcvm-relay", 86400}, "fil": {"xcvm-file", 21600}}

const TicketSkew = 120

func SplitSigned(wire string, max int) ([]byte, []byte, bool) {
	if len(wire) > max || strings.Count(wire, ".") != 1 {
		return nil, nil, false
	}
	a, b, _ := strings.Cut(wire, ".")
	doc, ok1 := B64URLDecode(a)
	sig, ok2 := B64URLDecode(b)
	return doc, sig, ok1 && ok2
}

func TicketVerify(panelPub []byte, tag, wire string, now int64) (map[string]any, bool) {
	k, ok := ticketKinds[tag]
	if !ok {
		return nil, false
	}
	doc, sig, ok := SplitSigned(wire, 4096)
	if !ok || !PanelVerify(panelPub, tag, doc, sig) {
		return nil, false
	}
	var d map[string]any
	dec := json.NewDecoder(bytes.NewReader(doc))
	dec.UseNumber()
	if dec.Decode(&d) != nil {
		return nil, false
	}
	v, okv := intOf(d["v"])
	iat, oki := intOf(d["iat"])
	exp, oke := intOf(d["exp"])
	_, okt := d["tid"].(string)
	if !okv || v != 1 || d["typ"] != k.typ || !oki || !oke || !okt {
		return nil, false
	}
	if exp-iat > k.max || iat-TicketSkew > now || now >= exp {
		return nil, false
	}
	return d, true
}

func intOf(x any) (int64, bool) {
	n, ok := x.(json.Number)
	if !ok || strings.ContainsAny(string(n), ".eE") {
		return 0, false
	}
	v, err := n.Int64()
	return v, err == nil
}

func RelayAuthMessage(ticket, method, target string, tsMs uint64, nonce []byte) []byte {
	var b bytes.Buffer
	b.WriteString("xcvm-relay-auth-v1")
	b.Write(LPs(ticket))
	b.Write(LPs(strings.ToUpper(method)))
	b.Write(LPs(target))
	b.Write(U64(tsMs))
	b.Write(nonce)
	return b.Bytes()
}

func RelayAuthHeader(sk ed25519.PrivateKey, ticket, method, target string, tsMs uint64, nonce []byte) string {
	if nonce == nil {
		nonce = Rand(16)
	}
	sig := NodeSign(sk, "relay", RelayAuthMessage(ticket, method, target, tsMs, nonce))
	return strconv.FormatUint(tsMs, 10) + "." + hex.EncodeToString(nonce) + "." + B64URL(sig)
}

var relayAuthRe = regexp.MustCompile(`^([1-9][0-9]{12,15})\.([0-9a-f]{32})\.([A-Za-z0-9_-]{86})$`)

func RelayAuthVerify(childPub []byte, header, ticket, method, target string, nowMs int64) bool {
	m := relayAuthRe.FindStringSubmatch(header)
	if m == nil {
		return false
	}
	ts, _ := strconv.ParseInt(m[1], 10, 64)
	nonce, _ := hex.DecodeString(m[2])
	sig, ok := B64URLDecode(m[3])
	d := ts - nowMs
	if d < 0 {
		d = -d
	}
	return ok && d <= WindowMs && NodeVerify(childPub, "relay", RelayAuthMessage(ticket, method, target, uint64(ts), nonce), sig)
}

// FileDigestDoc builds the digest document as PHP's ksort + json_encode does.
func FileDigestDoc(tid string, ownerSid, size int64, shaHex string, iat int64, offset, total *int64, nonceHex string) []byte {
	m := map[string]any{"v": 1, "typ": "xcvm-file-digest", "tid": tid, "owner_sid": ownerSid, "size": size, "sha256": shaHex, "iat": iat}
	if offset != nil {
		m["offset"] = *offset
		m["total"] = *total
	}
	if nonceHex != "" {
		m["nonce"] = nonceHex
	}
	return PHPJSON(m)
}

// PHPJSON encodes like PHP json_encode(…, JSON_UNESCAPED_SLASHES) with
// sorted keys (Go's map encoding sorts keys): no HTML escaping.
func PHPJSON(v any) []byte {
	var b bytes.Buffer
	e := json.NewEncoder(&b)
	e.SetEscapeHTML(false)
	_ = e.Encode(v)
	return bytes.TrimRight(b.Bytes(), "\n")
}
