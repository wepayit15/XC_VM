#!/bin/sh
# XC_DM host maintenance, run once as root at install: by the MAIN installer
# and, for each load balancer, by the panel's LB install (LbInstallFlow), which
# sends this script and the weekly restart script to a private directory.
#   sh host_maintenance.sh [source-dir] [server-id]
#
# 1. Ubuntu's unattended-upgrades runs needrestart, which restarted
#    xc_vm.service after library updates and dropped every viewer
#    (seen 19-20 Dec 2026). The override keeps updates but never restarts xc_vm.
# 2. Updated libraries are picked up by a weekly restart in the quietest hour,
#    only when an XC_DM process still runs a replaced (deleted) library.
#
# Idempotent: a file already present is left as it is (an admin may have tuned
# it). Never fails the install.
SCRIPT=/home/xc_vm
SRC="${1:-$SCRIPT/bin/install}"
SID="${2:-}"

if [ -d /etc/needrestart/conf.d ] && [ ! -f /etc/needrestart/conf.d/xc_dm.conf ]; then
  cat > /etc/needrestart/conf.d/xc_dm.conf <<'EOF'
# XC_DM: unattended upgrades must not restart the panel/streaming service
# (a restart drops every viewer). Restart xc_vm by hand in a quiet window.
$nrconf{override_rc}{qr(^xc_vm\.service$)} = 0;
EOF
  chmod 644 /etc/needrestart/conf.d/xc_dm.conf
fi

if [ -f "$SRC/xc_dm-weekly-restart.sh" ]; then
  if ! cmp -s "$SRC/xc_dm-weekly-restart.sh" /usr/local/sbin/xc_dm-weekly-restart.sh 2>/dev/null; then
    install -m 0755 -o root -g root "$SRC/xc_dm-weekly-restart.sh" /usr/local/sbin/xc_dm-weekly-restart.sh
  fi
  if [ -d /etc/cron.d ] && [ ! -f /etc/cron.d/xc_dm-weekly-restart ]; then
    # Tuesday 02:xx UTC. Load balancers first, a few minutes apart by server id
    # (never two at once for up to 9 LBs), MAIN last.
    [ -n "$SID" ] || SID=$(awk -F'=' '/^[[:space:]]*server_id/{gsub(/[[:space:]]/,"",$2); print $2; exit}' "$SCRIPT/config/config.ini" 2>/dev/null)
    case "$SID" in ''|*[!0-9]*) SID=1 ;; esac
    if [ "$SID" = 1 ]; then MIN=50; else MIN=$(( (SID * 5) % 45 )); fi
    printf '# XC_DM weekly restart, Tuesday quiet hour (UTC); only when updated libraries are in use\nSHELL=/bin/bash\nPATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin\n%s 2 * * 2 root /usr/local/sbin/xc_dm-weekly-restart.sh\n' "$MIN" > /etc/cron.d/xc_dm-weekly-restart
    chmod 644 /etc/cron.d/xc_dm-weekly-restart
  fi
fi
exit 0
