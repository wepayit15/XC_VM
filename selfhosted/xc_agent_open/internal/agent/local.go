package agent

import (
	"encoding/json"
	"errors"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"regexp"
	"strings"
	"time"
)

var opRe = regexp.MustCompile(`^[a-z_]{1,32}$`)

// mainOps the node's PHP may send through the agent (AgentClient::main).
var mainOps = map[string]bool{
	"queue_claim": true, "queue_enqueue": true, "queue_update": true, "recording_complete": true,
	"rtmp_auth": true, "conn_admit": true, "vod_analysis": true, "artefact": true,
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

// serveLocal answers the node's PHP on config/cluster/agent.sock.
func (a *Agent) serveLocal() {
	sock := a.Dir + "agent.sock"
	_ = os.Remove(sock)
	l, err := net.Listen("unix", sock)
	if err != nil {
		log.Printf("local socket: %v", err)
		return
	}
	_ = os.Chmod(sock, 0o660)
	mux := http.NewServeMux()
	mux.HandleFunc("/v1/status", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, 200, a.Status())
	})
	mux.HandleFunc("/v1/conn/", func(w http.ResponseWriter, r *http.Request) {
		a.Reg.Handle(w, r)
	})
	mux.HandleFunc("/v1/streams_sync", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != "POST" {
			writeJSON(w, 405, map[string]any{"error": "METHOD"})
			return
		}
		if a.Rep == nil {
			writeJSON(w, 503, map[string]any{"error": "NO_REPLICA"})
			return
		}
		if err := a.Rep.SyncStreamsNow(); err != nil {
			writeJSON(w, 503, map[string]any{"error": "SYNC_FAILED"})
			return
		}
		writeJSON(w, 200, map[string]any{"synced": true})
	})
	mux.HandleFunc("/v1/nonce", func(w http.ResponseWriter, r *http.Request) { a.DP.Nonce(w, r) })
	mux.HandleFunc("/v1/file_digest", func(w http.ResponseWriter, r *http.Request) { a.DP.FileDigest(w, r) })
	mux.HandleFunc("/v1/main/", func(w http.ResponseWriter, r *http.Request) {
		op := strings.TrimPrefix(r.URL.Path, "/v1/main/")
		if r.Method != "POST" || !opRe.MatchString(op) || !mainOps[op] {
			writeJSON(w, 404, map[string]any{"error": "UNKNOWN_OP"})
			return
		}
		var p map[string]any
		body, _ := io.ReadAll(io.LimitReader(r.Body, 8<<20))
		if len(body) > 0 && json.Unmarshal(body, &p) != nil {
			writeJSON(w, 400, map[string]any{"error": "BAD_REQUEST"})
			return
		}
		if p == nil {
			p = map[string]any{}
		}
		doc, err := a.Call(op, p, 30*time.Second)
		if err != nil {
			var d *Denial
			if errors.As(err, &d) {
				writeJSON(w, d.Status, d.Doc)
				return
			}
			writeJSON(w, 502, map[string]any{"error": "MAIN_UNREACHABLE"})
			return
		}
		writeJSON(w, 200, doc)
	})
	srv := &http.Server{Handler: mux, ReadTimeout: 30 * time.Second, WriteTimeout: 60 * time.Second}
	if err := srv.Serve(l); err != nil {
		log.Printf("local socket: %v", err)
	}
}

// Status is GET /v1/status (ClusterDiagnosis::agent reads it).
func (a *Agent) Status() map[string]any {
	a.S.mu.Lock()
	defer a.S.mu.Unlock()
	out := map[string]any{"v": 1, "version": Version, "state": a.S.NodeState, "mode": a.S.Mode, "flows": a.S.Flows,
		"heartbeat_sec": int64(a.hb / time.Second), "node_uuid": a.S.NodeUUID, "server_id": a.S.ServerID,
		"main_skew_ms": a.C.OffsetMs(), "main_url": a.C.Good()}
	if a.Out != nil {
		out["lanes"] = a.Out.Status()
	}
	if a.DP != nil {
		out["relay"] = a.DP.Status()
	}
	if !a.lastOK.IsZero() {
		out["last_heartbeat_ms"] = a.lastOK.UnixMilli()
		out["main_time_seen_ms"] = a.lastOK.UnixMilli()
	}
	if e := a.S.epoch(a.S.Current); e != nil {
		out["token"] = map[string]any{"epoch": e.Epoch, "exp": e.Exp, "gen": a.S.Gen}
	}
	if a.S.Lease != nil {
		out["lease"] = map[string]any{"exp": a.S.Lease.Exp, "gen": a.S.Gen}
	}
	return out
}
