#!/bin/bash
# XC_DM weekly restart (installed by bin/install/host_maintenance.sh; run from /etc/cron.d/xc_dm-weekly-restart, Tuesday ~02:00 UTC,
# the quietest hour). Unattended upgrades no longer restart xc_vm.service
# (/etc/needrestart/conf.d/xc_dm.conf), so updated libraries are picked up here.
#
# Restarts xc_vm only when an XC_DM process still runs an old (deleted) library,
# unless XC_DM_RESTART_ALWAYS=1. Logs to /var/log/xc_dm-restart.log.
LOG=/var/log/xc_dm-restart.log
exec >>"$LOG" 2>&1
ts() { date -u '+%F %T UTC'; }

stale=""
for p in $(pgrep -u xc_vm) $(pgrep -x xc_agent) $(pgrep -x xc_fanout); do
  libs=$(grep -E '\.so[^ ]* \(deleted\)$' /proc/$p/maps 2>/dev/null | awk '{print $6}' | sort -u | tr '\n' ' ')
  [ -n "$libs" ] && stale="$stale $(cat /proc/$p/comm 2>/dev/null):[$libs]"
done
[ -f /var/run/reboot-required ] && echo "$(ts) note: a reboot is required (kernel/system update) — do it by hand in a quiet window"

if [ -z "$stale" ] && [ "${XC_DM_RESTART_ALWAYS:-0}" != 1 ]; then
  echo "$(ts) no updated libraries in use by XC_DM: restart skipped"
  exit 0
fi

echo "$(ts) restarting xc_vm (stale:${stale:- none, forced})"
systemctl restart xc_vm
for i in $(seq 1 30); do
  sleep 2
  if systemctl is-active -q xc_vm && pgrep -u xc_vm -x php-fpm >/dev/null; then
    break
  fi
done
echo "$(ts) xc_vm $(systemctl is-active xc_vm); agent=$(pgrep -x xc_agent >/dev/null && echo up || echo DOWN) fanout=$(pgrep -x xc_fanout >/dev/null && echo up || echo 'n/a/down')"
