package agent

import "testing"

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
