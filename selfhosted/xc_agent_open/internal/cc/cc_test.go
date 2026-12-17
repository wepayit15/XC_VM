package cc

import (
	"crypto/ed25519"
	"encoding/hex"
	"encoding/json"
	"os"
	"testing"
)

func load(t *testing.T, f string) map[string]any {
	b, err := os.ReadFile("../../testdata/" + f)
	if err != nil {
		t.Fatal(err)
	}
	var m map[string]any
	if err := json.Unmarshal(b, &m); err != nil {
		t.Fatal(err)
	}
	return m
}

func hx(t *testing.T, v any) []byte {
	b, err := hex.DecodeString(v.(string))
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func eq(t *testing.T, name string, got []byte, want []byte) {
	if hex.EncodeToString(got) != hex.EncodeToString(want) {
		t.Errorf("%s:\n got %x\nwant %x", name, got, want)
	}
}

func TestSealBox(t *testing.T) {
	v := load(t, "cluster_vectors.json")
	s := v["seal_v1"].(map[string]any)
	pub, _ := X25519Pub(hx(t, s["recipient_sk"]))
	eq(t, "recipient_pub", pub, hx(t, s["recipient_pub"]))
	sealed, err := SealWith(hx(t, s["eph_sk"]), hx(t, s["nonce"]), pub, s["purpose"].(string), []byte(s["context"].(string)), []byte(s["plaintext"].(string)))
	if err != nil {
		t.Fatal(err)
	}
	eq(t, "sealed", sealed, hx(t, s["sealed"]))
	p, ok := SealOpen(hx(t, s["recipient_sk"]), s["purpose"].(string), []byte(s["context"].(string)), sealed)
	if !ok || string(p) != s["plaintext"] {
		t.Error("seal open")
	}
	if _, ok := SealOpen(hx(t, s["recipient_sk"]), "other", []byte(s["context"].(string)), sealed); ok {
		t.Error("seal opened under another purpose")
	}
	b := v["box_v1"].(map[string]any)
	boxed := BoxWith(hx(t, b["key"]), hx(t, b["nonce"]), []byte(b["context"].(string)), []byte(b["plaintext"].(string)))
	eq(t, "boxed", boxed, hx(t, b["boxed"]))
	p, ok = BoxOpen(hx(t, b["key"]), []byte(b["context"].(string)), boxed)
	if !ok || string(p) != b["plaintext"] {
		t.Error("box open")
	}
}

func TestTokenAndSign(t *testing.T) {
	v := load(t, "cluster_vectors.json")
	k := v["token"].(map[string]any)
	pub, _ := X25519Pub(hx(t, k["agent_eph_sk"]))
	eq(t, "agent_eph_pub", pub, hx(t, k["agent_eph_pub"]))
	doc, tok, err := OpenToken(hx(t, k["token_sealed"]), hx(t, k["agent_eph_sk"]), hx(t, k["panel_sign_pub"]), k["node_uuid"].(string))
	if err != nil {
		t.Fatal(err)
	}
	eq(t, "t", tok, hx(t, k["t"]))
	if doc.Epoch != 3 || doc.Exp != 1800004500 || doc.RefreshAt != 1800001800 {
		t.Errorf("doc %+v", doc)
	}
	keys := SessionKeys(tok)
	eq(t, "mac_up", keys.MacUp, hx(t, k["k_mac_up"]))
	eq(t, "mac_down", keys.MacDown, hx(t, k["k_mac_down"]))
	eq(t, "enc_up", keys.EncUp, hx(t, k["k_enc_up"]))
	eq(t, "enc_down", keys.EncDown, hx(t, k["k_enc_down"]))
	if _, _, err := OpenToken(hx(t, k["token_sealed"]), hx(t, k["agent_eph_sk"]), hx(t, k["panel_sign_pub"]), "00000000-0000-4000-a000-000000000000"); err == nil {
		t.Error("token opened for another node")
	}
	s := v["sign"].(map[string]any)
	for _, c := range s["cases"].([]any) {
		c := c.(map[string]any)
		sig := PanelSign(hx(t, s["seed"]), c["tag"].(string), []byte(c["payload"].(string)))
		eq(t, "sign "+c["tag"].(string), sig, hx(t, c["sig"]))
		if !PanelVerify(hx(t, s["public"]), c["tag"].(string), []byte(c["payload"].(string)), sig) {
			t.Error("verify")
		}
	}
}

func TestCanonical(t *testing.T) {
	v := load(t, "cluster_canonical_vectors.json")
	r := v["request"].(map[string]any)
	if got := CanonicalQuery(r["query"].(string)); got != r["canonical_query"] {
		t.Errorf("query %q", got)
	}
	ctx := RequestCtx(Req{Proto: 1, Agent: r["agent"].(string), Method: r["method"].(string), Path: r["path"].(string), Query: r["query"].(string),
		ContentType: r["content_type"].(string), ContentEncoding: r["content_encoding"].(string), Node: r["node"].(string),
		Epoch: 3, TsMs: 1800000000123, Nonce: hx(t, r["nonce"])})
	eq(t, "req ctx", ctx, hx(t, r["context"]))
	eq(t, "req mac", MAC(hx(t, r["mac_key"]), ctx, []byte(r["body"].(string))), hx(t, r["mac"]))
	s := v["response"].(map[string]any)
	rctx := ResponseCtx(ctx, 200, s["content_type"].(string), 1800000000456, hx(t, s["nonce"]))
	eq(t, "res ctx", rctx, hx(t, s["context"]))
	eq(t, "res mac", MAC(hx(t, s["mac_key"]), rctx, []byte(s["body"].(string))), hx(t, s["mac"]))
}

func TestDataplane(t *testing.T) {
	v := load(t, "cluster_dataplane_vectors.json")
	panelPub := hx(t, v["panel_pub"])
	node := ed25519.NewKeyFromSeed(hx(t, v["node_seed"]))
	eq(t, "node pub", node.Public().(ed25519.PublicKey), hx(t, v["node_pub"]))
	for _, tag := range []string{"rly", "fil"} {
		name := map[string]string{"rly": "relay_ticket", "fil": "file_ticket"}[tag]
		tk := v[name].(map[string]any)
		d, ok := TicketVerify(panelPub, tag, tk["wire"].(string), 1800000100)
		if !ok || d["tid"] != tk["tid"] {
			t.Errorf("%s verify", name)
		}
		doc, _, _ := SplitSigned(tk["wire"].(string), 4096)
		if string(doc) != tk["doc"] {
			t.Errorf("%s doc", name)
		}
		if _, ok := TicketVerify(panelPub, tag, tk["wire"].(string), 1800086400+100); ok {
			t.Errorf("%s expired accepted", name)
		}
	}
	ra := v["relay_auth"].(map[string]any)
	rt := v["relay_ticket"].(map[string]any)["wire"].(string)
	eq(t, "relay msg", RelayAuthMessage(rt, ra["method"].(string), ra["target"].(string), 1800000000123, hx(t, ra["nonce"])), hx(t, ra["message"]))
	h := RelayAuthHeader(node, rt, ra["method"].(string), ra["target"].(string), 1800000000123, hx(t, ra["nonce"]))
	if h != ra["header"] {
		t.Errorf("relay header %s", h)
	}
	if !RelayAuthVerify(node.Public().(ed25519.PublicKey), h, rt, "GET", ra["target"].(string), 1800000000123) {
		t.Error("relay verify")
	}
	fa := v["file_auth"].(map[string]any)
	ft := v["file_ticket"].(map[string]any)["wire"].(string)
	if h := RelayAuthHeader(node, ft, fa["method"].(string), fa["target"].(string), 1800000000123, hx(t, fa["nonce"])); h != fa["header"] {
		t.Errorf("file header %s", h)
	}
	fd := v["file_digest"].(map[string]any)
	off, tot := int64(4194304), int64(4195404)
	body := fd["body"].(string)
	doc := FileDigestDoc(fd["tid"].(string), 3, int64(len(body)), hex.EncodeToString(Sha([]byte(body))), 1800000001, &off, &tot, fd["nonce"].(string))
	if string(doc) != fd["doc"] {
		t.Errorf("digest doc\n got %s\nwant %s", doc, fd["doc"])
	}
	if hex.EncodeToString(Sha([]byte(body))) != fd["sha256"] {
		t.Error("digest sha")
	}
	if nh := B64URL(doc) + "." + B64URL(NodeSign(node, "digest", doc)); nh != fd["node_header"] {
		t.Errorf("node digest header")
	}
	if ph := B64URL(doc) + "." + B64URL(PanelSign(hx(t, v["panel_seed"]), "dig", doc)); ph != fd["panel_header"] {
		t.Errorf("panel digest header")
	}
}
