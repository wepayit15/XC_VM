#!/usr/bin/env python3
"""Self-hosted v002: cron:servers killed every healthy watchdog older than 90 s.

2.7.4's watchdog runs one long loop (its per-pass `break` was removed), but
ServersCronJob still assumes "a generation lives only a few seconds" and kills
any XC_VM[Watchdog] older than 90 s, so the daemon was restarted every minute.
Kill it only when it is old AND the heartbeat it writes (servers.last_check_ago)
is stale, i.e. when it is really wedged. Nodes whose heartbeat is not written by
this watchdog (cluster telemetry / mode 2) keep the upstream rule."""
import sys
p = sys.argv[1].rstrip('/') + '/src/Cli/CronJobs/ServersCronJob.php'
s = open(p, encoding='utf-8').read()
T = '\t'
old = (T*2 + "$rWatchdogAlive = false;\n"
       + T*2 + "foreach (ProcessManager::findProcessPIDs(['XC_VM[Watchdog]', 'console.php watchdog']) as $rWatchdogPID) {\n"
       + T*3 + "if (ProcessManager::getProcessAge($rWatchdogPID) > 90) {\n")
new = (T*2 + "$rWatchdogAlive = false;\n"
       + T*2 + "$rHeartbeatOwn = !NodeRole::refusesConnects() && !NodeFlows::on(NodeFlows::TELEMETRY);\n"
       + T*2 + "$rHeartbeat = intval($rServers[SERVER_ID]['last_check_ago'] ?? 0);\n"
       + T*2 + "$rHeartbeatFresh = $rHeartbeatOwn && $rHeartbeat > 0 && time() - $rHeartbeat < 90;\n"
       + T*2 + "foreach (ProcessManager::findProcessPIDs(['XC_VM[Watchdog]', 'console.php watchdog']) as $rWatchdogPID) {\n"
       + T*3 + "if (!$rHeartbeatFresh && ProcessManager::getProcessAge($rWatchdogPID) > 90) {\n")
if s.count(old) != 1:
    sys.exit("MISMATCH ServersCronJob watchdog block")
open(p, 'w', encoding='utf-8').write(s.replace(old, new))
print("ALL OK")
