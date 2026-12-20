#!/usr/bin/env bash
# xcvm-snapshot.sh — read-only behaviour snapshot of an XC_VM server.
#
# Records what an XC_VM install looks like and how it behaves, so a later
# release can be diffed against it. Observation only: it changes nothing on the
# server, never reads inside the closed binaries (only name, size, sha256), and
# redacts secrets (passwords, keys, tokens, licence data, line credentials).
#
# Usage:
#   xcvm-snapshot.sh <server-ip> <ssh-key> <out-dir> [line.json]
#     line.json: {"u":"...","p":"..."} of a test line on that server (optional;
#                enables the HTTP behaviour checks). Never printed.
#   Rerun on a new release into a new out-dir, then: diff -ru old/ new/
set -euo pipefail

HOST=${1:?server ip}; KEY=${2:?ssh key}; OUT=${3:?out dir}; LINE=${4:-}
SSH=(ssh -i "$KEY" -o BatchMode=yes -o ConnectTimeout=10 "root@$HOST")
mkdir -p "$OUT"/{meta,db,code,runtime,http}

remote() { "${SSH[@]}" "bash -s" ; }

echo "[1/5] meta"
remote > "$OUT/meta/server.txt" <<'EOF'
echo "release_id: $(cat /home/xc_vm/RELEASE_ID 2>/dev/null)"
echo "os: $(. /etc/os-release; echo "$PRETTY_NAME")"
echo "kernel: $(uname -r)"
echo "cpus: $(nproc)  mem_mb: $(free -m | awk '/Mem/{print $2}')"
echo "--- bin_version.json"; cat /home/xc_vm/bin/bin_version.json 2>/dev/null
echo "--- php"; /home/xc_vm/bin/php/bin/php -v 2>/dev/null | head -1
echo "--- php modules"; /home/xc_vm/bin/php/bin/php -m 2>/dev/null | tr '\n' ' '; echo
echo "--- nginx"; /home/xc_vm/bin/nginx/sbin/nginx -v 2>&1
echo "--- ffmpeg"; ls /home/xc_vm/bin/ffmpeg_bin 2>/dev/null
for f in /home/xc_vm/bin/ffmpeg_bin/*/ffmpeg; do [ -x "$f" ] && echo "$f: $("$f" -version 2>/dev/null | head -1)"; done
echo "--- redis"; for r in /home/xc_vm/bin/redis/redis-server /usr/bin/redis-server; do [ -x "$r" ] && { echo "$r: $("$r" --version 2>/dev/null)"; break; }; done
echo "--- mariadb"; mariadb --version
EOF

echo "[2/5] database"
remote > "$OUT/db/schema.sql" <<'EOF'
PW=$(awk -F': ' '/^MariaDB Root Password:/{print $2; exit}' /root/credentials.txt)
mariadb-dump -uroot -p"$PW" --no-data --skip-comments --skip-dump-date xc_vm 2>/dev/null \
  | sed -E 's/ AUTO_INCREMENT=[0-9]+//'
EOF
remote > "$OUT/db/settings.tsv" <<'EOF'
PW=$(awk -F': ' '/^MariaDB Root Password:/{print $2; exit}' /root/credentials.txt)
M() { mariadb -uroot -p"$PW" xc_vm -N "$@" 2>/dev/null; }
# settings is one wide row: print column<TAB>value, secrets redacted
COLS=$(M -e "select group_concat(column_name order by ordinal_position) from information_schema.columns where table_schema='xc_vm' and table_name='settings'")
M --batch -e "select * from settings limit 1" | tr '\t' '\n' > /tmp/.xs_v
echo "$COLS" | tr ',' '\n' > /tmp/.xs_c
paste /tmp/.xs_c /tmp/.xs_v | awk -F'\t' 'BEGIN{IGNORECASE=1}
  $1 ~ /(pass|secret|key|token|licen|salt|hash|smtp_user|email|cert|private|webhook|cloudflare|tmdb|domain|ip$)/ {print $1"\t<redacted>"; next} {print}'
rm -f /tmp/.xs_v /tmp/.xs_c
EOF
remote > "$OUT/db/tables.tsv" <<'EOF'
PW=$(awk -F': ' '/^MariaDB Root Password:/{print $2; exit}' /root/credentials.txt)
mariadb -uroot -p"$PW" -N -e "select table_name, engine, table_rows from information_schema.tables where table_schema='xc_vm' order by table_name" 2>/dev/null
EOF

echo "[3/5] code"
remote > "$OUT/code/php-files.sha256" <<'EOF'
cd /home/xc_vm && find Cli Core Domain Infrastructure Modules Public Streaming Ministra console.php bootstrap.php \
  -type f \( -name '*.php' -o -name '*.json' -o -name '*.ini' -o -name '*.sql' \) 2>/dev/null \
  | LC_ALL=C sort | xargs -d '\n' sha256sum
EOF
remote > "$OUT/code/console-commands.txt" <<'EOF'
sudo -u xc_vm /home/xc_vm/bin/php/bin/php /home/xc_vm/console.php --list 2>&1 | sed -E 's/[[:space:]]+$//'
EOF
remote > "$OUT/code/binaries.txt" <<'EOF'
# closed or bundled binaries: name, size, sha256 only (never opened or run)
cd /home/xc_vm/bin && find . -maxdepth 3 -type f -perm -u+x ! -path './php/*' ! -path './nginx*' ! -path './python/*' ! -path './certbot/*' 2>/dev/null \
  | LC_ALL=C sort | while read -r f; do printf '%s\t%s\t%s\n' "$f" "$(stat -c %s "$f")" "$(sha256sum "$f" | cut -d' ' -f1)"; done
EOF
remote > "$OUT/code/nginx.conf.txt" <<'EOF'
for f in $(find /home/xc_vm/bin/nginx/conf /home/xc_vm/bin/nginx_rtmp/conf -maxdepth 2 -name '*.conf' 2>/dev/null | sort); do
  echo "===== $f"; sed -E 's/(ssl_certificate(_key)?|server_name|allow|deny|secure_link_md5)[[:space:]].*/\1 <redacted>;/' "$f"
done
EOF

echo "[4/5] runtime"
remote > "$OUT/runtime/runtime.txt" <<'EOF'
echo "--- listening (process, address)"
ss -ltnpH | awk '{split($6,a,"\""); print a[2]"\t"$4}' | sort -u
echo "--- unix sockets of xc_*"
ss -xlpH | grep -o '/[^ ]*' | grep -E 'xc_vm|xc_' | sort -u
echo "--- process groups (count, total rss MB)"
ps -eo user,rss,comm --no-headers | awk '$1=="xc_vm"||$3~/^xc_/{c[$3]++; r[$3]+=$2} END{for(k in c) printf "%s\t%d\t%d\n",k,c[k],r[k]/1024}' | sort
for p in xc_agent xc_fanout; do
  pid=$(pgrep -x "$p" | head -1) || true
  [ -n "$pid" ] || { echo "--- $p: not running"; continue; }
  echo "--- $p: fds=$(ls /proc/$pid/fd | wc -l) rss_mb=$(( $(awk '/VmRSS/{print $2}' /proc/$pid/status)/1024 )) threads=$(awk '/Threads/{print $2}' /proc/$pid/status) uptime_s=$(( $(date +%s) - $(stat -c %Y /proc/$pid) ))"
  echo "    args: $(tr '\0' ' ' < /proc/$pid/cmdline | sed -E 's/(key|token|secret|pass)[^ ]*/\1=<redacted>/Ig')"
  echo "    tcp peers (port, count):"; ss -tnpH | grep "pid=$pid," | awk '{n=split($5,a,":"); print "      "a[n]}' | sort | uniq -c
done
echo "--- crontab xc_vm"; crontab -l -u xc_vm 2>/dev/null | grep -v '^#'
echo "--- systemd"; systemctl cat xc_vm.service 2>/dev/null | grep -v '^#'
echo "--- daemons.sh"; grep -vE '^\s*#|^\s*$' /home/xc_vm/bin/daemons.sh 2>/dev/null | head -80
EOF

echo "[5/5] http"
if [ -n "$LINE" ] && [ -f "$LINE" ]; then
  U=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["u"])' "$LINE")
  P=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["p"])' "$LINE")
  red() { sed -e "s#$U#<user>#g" -e "s#$P#<pass>#g" -E -e 's/(token|hmac|key|exp|signature)=[^&[:space:]]*/\1=<x>/Ig' -e 's/[a-f0-9]{24,}/<hex>/g' -e 's#/(play|auth)/[A-Za-z0-9_-]{20,}#/\1/<token>#g'; }
  B="http://$HOST"
  # first channel the test line can play (from its own playlist)
  SID=$(curl -s -m 8 "$B/get.php?username=$U&password=$P&type=m3u_plus&output=ts" | grep -o 'xc_vm-id="[0-9]*"' | head -1 | grep -o '[0-9]*' || true)
  {
    for path in "player_api.php?username=$U&password=$P" \
                "player_api.php?username=$U&password=$P&action=get_live_categories" \
                "player_api.php?username=$U&password=bad" \
                "get.php?username=$U&password=$P&type=m3u_plus&output=ts" \
                "live/$U/$P/${SID:-1}.ts" "live/$U/$P/${SID:-1}.m3u8" "$U/$P/${SID:-1}" \
                "live/$U/bad/${SID:-1}.ts" "movie/$U/$P/999999.mp4" "nonexistent.php"; do
      echo "===== GET /$path"
      # every hop of the redirect chain (headers), body discarded, 8 s cap
      curl -s -L -o /dev/null -D - -m 8 "$B/$path" | tr -d '\r' | grep -iE '^(HTTP/|location|content-type|server|x-|cache-control|access-control|set-cookie)' || echo "(no response)"
      curl -s -o /tmp/.xb -m 6 -w 'time_total=%{time_total} first_byte=%{time_starttransfer} size=%{size_download} code=%{http_code}\n' -L "$B/$path" || true
      head -c 600 /tmp/.xb 2>/dev/null | tr -cd '[:print:]\n' | sed -E 's/"[0-9]{9,}"/"<ts>"/g'; echo
    done
  } 2>&1 | red > "$OUT/http/flows.txt"
  rm -f /tmp/.xb
  # API response shapes (keys only, no values)
  for a in "" "&action=get_live_categories" "&action=get_live_streams" "&action=get_vod_categories" "&action=get_series_categories" "&action=get_short_epg&stream_id=${SID:-1}"; do
    echo "===== player_api$a" | red
    curl -s -m 8 "$B/player_api.php?username=$U&password=$P$a" | python3 -c '
import json,sys
def shape(o,d=0):
    if isinstance(o,dict): return {k:shape(v,d+1) for k,v in sorted(o.items())}
    if isinstance(o,list): return [shape(o[0],d+1)] if o else []
    return type(o).__name__
try: print(json.dumps(shape(json.load(sys.stdin)),indent=1))
except Exception as e: print("not json:",e)'
  done > "$OUT/http/api-shapes.txt"
else
  echo "no line file: http checks skipped" > "$OUT/http/flows.txt"
fi

# Final scrub: any value from the server's /root/credentials.txt (DB users and
# passwords, the admin access code that nginx uses as the admin URL path) is
# replaced in every file. Values pass through memory only.
"${SSH[@]}" "awk -F': ' 'NF>1{print \$1\"\t\"\$2}' /root/credentials.txt" | python3 -c '
import sys, os, pathlib
pairs = [l.rstrip("\n").split("\t", 1) for l in sys.stdin if "\t" in l]
pairs = [(k, v) for k, v in pairs if len(v.strip()) >= 6]
n = 0
for p in pathlib.Path(sys.argv[1]).rglob("*"):
    if not p.is_file(): continue
    t = p.read_text(errors="replace"); o = t
    for k, v in pairs:
        t = t.replace(v.strip(), "<" + k.strip().lower().replace(" ", "_") + ">")
    if t != o: p.write_text(t); n += 1
print("scrubbed files:", n)' "$OUT"

{ echo "host: $HOST"; echo "taken_utc: $(date -u +%FT%TZ)"; echo "tool: xcvm-snapshot.sh"; } > "$OUT/SNAPSHOT.txt"
echo "done: $OUT"
