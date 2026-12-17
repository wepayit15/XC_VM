package agent

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log"
	"os"
	"os/exec"
	"strings"
	"time"

	"xcdm/xc_agent/internal/cc"
)

const FlowTelemetry, FlowCommands, FlowLogs, FlowStreams, FlowContent, FlowConfig, FlowConnections, FlowDataplane = 1, 2, 4, 8, 16, 32, 64, 128

const cmdSkew = 300

// execTypes run through `console.php cluster:exec` (ClusterExecCommand::TYPES).
var execTypes = map[string]bool{
	"node.rpc": true, "node.root": true, "node.cache": true, "conn.kill_worker": true, "conn.drop": true,
	"artefact.fetch": true, "stream.stop": true, "vod.stop": true, "stream.start": true,
	"vod.start": true, "stream.assign": true, "queue.poke": true, "node.purge": true,
}

type command struct {
	V        int            `json:"v"`
	Type     string         `json:"type"`
	Exp      int64          `json:"exp"`
	Iat      int64          `json:"iat"`
	CmdID    string         `json:"cmd_id"`
	Seq      int64          `json:"seq"`
	NodeUUID string         `json:"node_uuid"`
	Gen      int64          `json:"gen"`
	Action   string         `json:"action"`
	Args     map[string]any `json:"args"`
}

func (a *Agent) flowOn(f int64) bool {
	a.S.mu.Lock()
	defer a.S.mu.Unlock()
	return a.S.Flows&f == f && (a.S.NodeState == "active" || a.S.NodeState == "quarantined")
}

// runCommands long-polls MAIN's commands while COMMANDS is on.
func (a *Agent) runCommands() {
	back := time.Second
	for {
		if !a.ready() || !a.flowOn(FlowCommands) {
			time.Sleep(2 * time.Second)
			continue
		}
		a.S.mu.Lock()
		after := a.S.CmdSeq
		a.S.mu.Unlock()
		doc, err := a.Call("commands", map[string]any{"after_seq": after, "wait_ms": 20000}, 35*time.Second)
		if err != nil {
			if stopping(err) {
				a.stop <- ExitStopped
				return
			}
			time.Sleep(back)
			if back < 30*time.Second {
				back *= 2
			}
			continue
		}
		back = time.Second
		list, _ := doc["commands"].([]any)
		for _, x := range list {
			m, _ := x.(map[string]any)
			d, _ := m["doc"].(string)
			s, _ := m["sig"].(string)
			a.handle(d, s)
		}
	}
}

func (a *Agent) handle(docTxt, sigTxt string) {
	panel, _ := a.S.PanelSign()
	sig, ok := cc.B64URLDecode(sigTxt)
	if !ok || !cc.PanelVerify(panel, "cmd", []byte(docTxt), sig) {
		log.Printf("command: bad signature, ignored")
		return
	}
	var c command
	if json.Unmarshal([]byte(docTxt), &c) != nil || c.NodeUUID != a.S.NodeUUID || len(c.CmdID) != 32 {
		log.Printf("command: not for this node, ignored")
		return
	}
	a.S.mu.Lock()
	seen := c.Seq <= a.S.CmdSeq
	quarantined := a.S.NodeState == "quarantined"
	a.S.mu.Unlock()
	if seen {
		return
	}
	var okRun bool
	var result string
	switch {
	case c.Exp+cmdSkew < a.C.NowMs()/1000:
		okRun, result = false, "expired"
	case quarantined && !restrictive(c.Type):
		okRun, result = false, "quarantined: granting command not run"
	default:
		okRun, result = a.run(c, docTxt, sigTxt)
	}
	a.S.mu.Lock()
	if c.Seq > a.S.CmdSeq {
		a.S.CmdSeq = c.Seq
	}
	a.S.mu.Unlock()
	_ = a.S.Save()
	if len(result) > 60000 {
		result = result[:60000]
	}
	log.Printf("command %s %s seq %d: ok=%v %s", c.Type, c.Action, c.Seq, okRun, oneLine(result))
	for i := 0; i < 5; i++ {
		if _, err := a.Call("ack", map[string]any{"cmd_id": c.CmdID, "ok": okRun, "result": result}, 15*time.Second); err == nil || stopping(err) {
			break
		}
		time.Sleep(time.Duration(i+1) * time.Second)
	}
}

func oneLine(s string) string {
	s = strings.ReplaceAll(strings.TrimSpace(s), "\n", " ")
	if len(s) > 200 {
		s = s[:200] + "…"
	}
	return s
}

func restrictive(t string) bool {
	switch t {
	case "conn.drop", "conn.drop_line", "conn.kill_worker", "conn.close", "stream.stop", "vod.stop", "token.rotate_now", "node.quarantine", "node.fence", "resync", "config.changed", "node.purge":
		return true
	}
	return false
}

func (a *Agent) run(c command, docTxt, sigTxt string) (bool, string) {
	switch c.Type {
	case "conn.close":
		u, _ := c.Args["uuid"].(string)
		if !validConnUUID(u) {
			return false, "bad uuid"
		}
		a.Reg.Close(u, c.Args["remove"] == true)
		return true, `{"result":true}`
	case "conn.drop":
		u, _ := c.Args["uuid"].(string)
		if validConnUUID(u) && a.Reg != nil {
			ok, err := a.Reg.DropFanout(u)
			if err == nil {
				if ok {
					return true, `{"result":true}`
				}
				return true, `{"result":false,"why":"not connected here"}`
			}
		}
	case "conn.drop_line":
		return a.Reg.DropLine(intv(c.Args["line_id"]))
	}
	if execTypes[c.Type] {
		return a.exec(docTxt, sigTxt, c.Type == "node.root")
	}
	switch c.Type {
	case "token.rotate_now":
		if err := a.refresh(); err != nil {
			return false, err.Error()
		}
		return true, `{"rotated":true}`
	case "policy.update":
		if err := a.hello(); err != nil {
			return false, err.Error()
		}
		return true, `{"hello":true}`
	case "node.quarantine":
		a.S.mu.Lock()
		a.S.NodeState = "quarantined"
		a.S.mu.Unlock()
		a.writeFlows()
		return true, `{"quarantined":true}`
	case "node.fence", "node.unfence":
		return a.fence(c)
	case "resync":
		return a.resync(c)
	case "config.changed":
		if a.Rep != nil {
			a.Rep.Wake()
		}
		return true, `{"sync":true}`
	}
	return false, "not supported by this agent (" + c.Type + ")"
}

// exec hands a command to the node's PHP: console.php cluster:exec.
func (a *Agent) exec(docTxt, sigTxt string, root bool) (bool, string) {
	in, _ := json.Marshal(map[string]string{"doc": docTxt, "sig": sigTxt})
	t := 120 * time.Second
	ctx, cancel := context.WithTimeout(context.Background(), t)
	defer cancel()
	cmd := exec.CommandContext(ctx, a.phpBin(), a.Home+"console.php", "cluster:exec")
	cmd.Dir = a.Home
	cmd.Stdin = bytes.NewReader(in)
	var out, errb bytes.Buffer
	cmd.Stdout, cmd.Stderr = &out, &errb
	err := cmd.Run()
	res := strings.TrimSpace(out.String())
	if err != nil {
		msg := strings.TrimSpace(errb.String())
		if msg == "" {
			msg = err.Error()
		}
		if res != "" {
			msg = res + " " + msg
		}
		return false, msg
	}
	return true, res
}

func (a *Agent) phpBin() string {
	p := a.Home + "bin/php/bin/php"
	if _, err := os.Stat(p); err == nil {
		return p
	}
	return "php"
}

// apply runs console.php cluster:apply (the replica's caches).
func (a *Agent) apply(args ...string) error {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Minute)
	defer cancel()
	cmd := exec.CommandContext(ctx, a.phpBin(), append([]string{a.Home + "console.php", "cluster:apply"}, args...)...)
	cmd.Dir = a.Home
	out, err := cmd.CombinedOutput()
	if err != nil {
		return errors.New(oneLine(string(out)) + " " + err.Error())
	}
	return nil
}
