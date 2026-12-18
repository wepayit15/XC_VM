// xc_agent (XC_DM open build): the load balancer's end of the cluster API.
// Written from the open panel sources and the shared vectors; AGPL-3.0.
package main

import (
	"flag"
	"fmt"
	"log"
	"os"
	"time"

	"xcdm/xc_agent/internal/agent"
)

type multi []string

func (m *multi) String() string     { return fmt.Sprint(*m) }
func (m *multi) Set(v string) error { *m = append(*m, v); return nil }

func main() {
	log.SetFlags(log.LstdFlags | log.LUTC)
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "usage: xc_agent keygen|probe|install|run|status|version")
		os.Exit(2)
	}
	cmd, args := os.Args[1], os.Args[2:]
	fs := flag.NewFlagSet(cmd, flag.ExitOnError)
	state := fs.String("state", "/home/xc_vm/config/cluster/agent.json", "the agent's state file")
	uuid := fs.String("uuid", "", "the node's uuid (keygen)")
	panel := fs.String("panel-pub", "", "MAIN's panel key, hex (probe)")
	var urls multi
	fs.Var(&urls, "url", "a MAIN cluster URL (probe; repeatable)")
	role := fs.String("role", "node", "node (main: not supported by this build)")
	_ = fs.Parse(args)
	var err error
	switch cmd {
	case "version", "-v", "--version":
		fmt.Println(agent.Version)
		return
	case "keygen":
		err = agent.Keygen(*state, *uuid, os.Stdout)
	case "probe":
		err = agent.Probe(*panel, urls, os.Stdout)
	case "install":
		err = agent.Install(*state, os.Stdin, os.Stdout)
	case "status":
		s, e := agent.LoadState(*state)
		if e != nil {
			err = e
			break
		}
		fmt.Printf("node %s server %d epoch %d state %q mode %d flows %d enrolled %v\n", s.NodeUUID, s.ServerID, s.Current, s.NodeState, s.Mode, s.Flows, s.Enrolled)
	case "run":
		if *role != "node" {
			fmt.Fprintln(os.Stderr, "role main is not supported by this build")
			os.Exit(2)
		}
		a, e := agent.NewAgent(*state)
		if e != nil {
			// Not installed yet (keys made, no token): not MAIN's stop.
			fmt.Fprintln(os.Stderr, "xc_agent:", e)
			time.Sleep(10 * time.Second)
			os.Exit(1)
		}
		log.Printf("xc_agent %s starting: node %s server %d", agent.Version, a.S.NodeUUID, a.S.ServerID)
		os.Exit(a.Run())
	default:
		fmt.Fprintln(os.Stderr, "unknown command", cmd)
		os.Exit(2)
	}
	if err != nil {
		fmt.Println("ERROR", err)
		os.Exit(1)
	}
}
