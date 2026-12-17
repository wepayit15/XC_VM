package agent

import (
	"encoding/json"
	"time"
)

// The fence MAIN commands (node.fence / node.unfence): kept in the state,
// written to config/cluster/fence.json every second for NodeLease.

type Fence struct {
	Reason       string `json:"reason"`
	SinceMs      int64  `json:"since_ms"`
	DrainUntilMs int64  `json:"drain_until_ms"`
}

func (a *Agent) fence(c command) (bool, string) {
	if c.Type == "node.unfence" {
		a.S.mu.Lock()
		a.S.Fence = nil
		a.S.mu.Unlock()
		_ = a.S.Save()
		a.writeFence()
		return true, `{"fenced":false}`
	}
	reason, _ := c.Args["reason"].(string)
	drain, _ := num(c.Args["drain_min"])
	if drain < 0 {
		drain = 0
	}
	now := time.Now().UnixMilli()
	a.S.mu.Lock()
	if a.S.Fence == nil {
		a.S.Fence = &Fence{Reason: reason, SinceMs: now, DrainUntilMs: now + drain*60000}
	}
	a.S.mu.Unlock()
	_ = a.S.Save()
	a.writeFence()
	return true, `{"fenced":true}`
}

func (a *Agent) writeFence() {
	a.S.mu.Lock()
	f := a.S.Fence
	a.S.mu.Unlock()
	p := a.Dir + "fence.json"
	if f == nil {
		_ = removeIfExists(p)
		return
	}
	now := time.Now().UnixMilli()
	state := "draining"
	if now >= f.DrainUntilMs {
		state = "fenced"
	}
	b, _ := json.Marshal(map[string]any{"state": state, "reason": f.Reason, "since_ms": f.SinceMs, "drain_until_ms": f.DrainUntilMs, "wrote_at_ms": now})
	_ = WriteAtomic(p, b, 0o640)
}

func (a *Agent) fenceLoop() {
	for {
		a.S.mu.Lock()
		on := a.S.Fence != nil
		a.S.mu.Unlock()
		if on {
			a.writeFence()
		}
		time.Sleep(time.Second)
	}
}

// resync: the replica's sections are rebuilt (CONFIG/STREAMS) and the
// connection registry reloaded, as far as this agent keeps them.
func (a *Agent) resync(c command) (bool, string) {
	if a.Rep != nil {
		a.Rep.Resync()
	}
	return true, `{"resync":true}`
}
