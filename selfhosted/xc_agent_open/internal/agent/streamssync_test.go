package agent

import (
	"testing"
)

// XC_DM open-0.2.7: the agent says it syncs streams on request
// (ReplicaStreamCache::FEATURE_SYNC), so a start that raced MAIN's
// assignment asks for the streams section instead of failing.
func TestFeaturesAdvertiseStreamsSyncWithAReplica(t *testing.T) {
	home := t.TempDir() + "/"
	a := &Agent{Home: home, Dir: home + "config/cluster/"}
	if has(a.featuresLocked(), "streams_sync") {
		t.Fatal("no replica: no streams_sync")
	}
	a.Rep = NewReplica(a)
	if !has(a.featuresLocked(), "streams_sync") {
		t.Fatal("with a replica the agent must advertise streams_sync")
	}
}

func TestSyncStreamsNowRefusesBeforeHello(t *testing.T) {
	home := t.TempDir() + "/"
	a := &Agent{Home: home, Dir: home + "config/cluster/"}
	a.Rep = NewReplica(a)
	if err := a.Rep.SyncStreamsNow(); err == nil {
		t.Fatal("an agent that has not said hello cannot sync")
	}
}

func has(list []string, v string) bool {
	for _, s := range list {
		if s == v {
			return true
		}
	}
	return false
}
