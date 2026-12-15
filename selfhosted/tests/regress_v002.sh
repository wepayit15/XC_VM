#!/bin/bash
# Post-install regression for xc_vm-selfhosted on Ubuntu 24.04 (run as root on the installed server).
# Creates a test line + channel fed by a local ffmpeg test pattern, checks playback and outbound traffic.
PASS=0; FAIL=0
ok()  { echo "PASS  $*"; PASS=$((PASS+1)); }
bad() { echo "FAIL  $*"; FAIL=$((FAIL+1)); }
X=/home/xc_vm; PHP=$X/bin/php/bin/php
PW=$(grep -A2 "MariaDB Root" /root/credentials.txt | grep Password | awk '{print $2}')
CODE=$(grep "Admin Access Code" /root/credentials.txt | awk '{print $4}')
IP=$(hostname -I | awk '{print $1}')
M="mariadb -u root -p$PW xc_vm"
cd $X

# 1. services
for p in "nginx: master process $X/bin/nginx/sbin/nginx" "nginx: master process $X/bin/nginx_rtmp" "php-fpm: master process" "redis-server"; do
  pgrep -u xc_vm -f "$p" >/dev/null && ok "running: $p" || bad "not running: $p"; done
T=$($M -N -e 'SELECT COUNT(*) FROM information_schema.tables WHERE table_schema="xc_vm"'); [ "${T:-0}" -ge 85 ] && ok "DB tables ($T)" || bad "DB tables ($T)"

# 2. redis password is per-install and synced
RP=$(grep "^requirepass " $X/bin/redis/redis.conf | awk '{print $2}')
[ "$RP" != "$(git -C /home/claude/wepayit15/xc_vm show 80e257c:src/bin/redis/redis.conf 2>/dev/null | grep '^requirepass ' | awk '{print $2}')" ] && ok "redis password differs from upstream default" || bad "redis password is upstream default"
sudo -u xc_vm $PHP console.php status >/dev/null 2>&1
[ "$($M -N -e 'SELECT redis_password FROM settings')" = "$RP" ] && ok "redis password synced to settings" || bad "redis password not synced"
sudo -u xc_vm $PHP -r '$r=new Redis(); $r->connect("127.0.0.1",6379); exit($r->auth($argv[1]) && $r->ping() ? 0 : 1);' "$RP" && ok "redis AUTH+PING" || bad "redis auth"

# 3. TLS cert unique
FP=$(openssl x509 -in $X/bin/nginx/conf/server.crt -noout -fingerprint -sha256 | cut -d= -f2)
[ "$FP" != "54:67:EF:FF:6D:FC:81:A4:30:58:69:99:D7:85:3D:B6:8D:B8:10:CD:10:EA:F7:96:41:F2:11:1B:DE:5B:B0:D2" ] && ok "per-install TLS certificate" || bad "shared upstream TLS certificate"

# 4. web
SC=$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' http://127.0.0.1/$CODE/setup)
case "$SC" in "200 "*) ok "admin setup page";; 302*login*) ok "admin setup page (admin exists -> login)";; *) bad "admin setup page ($SC)";; esac
[ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1/assets/fonts/fonts.css)" = 200 ] || [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1/$CODE/assets/fonts/fonts.css)" = 200 ] && ok "local fonts css" || bad "local fonts css"
curl -s http://127.0.0.1/$CODE/setup | grep -qiE "(src|href)=\"https?://(fonts\.googleapis|cdn\.jsdelivr|api\.qrserver|www\.xcvm)" && bad "external asset in page" || ok "no external assets in setup page"

# 5. test channel + line
mkdir -p /tmp/xcsrc; [ -f /tmp/xcsrc/test.ts ] || $X/bin/ffmpeg_bin/8.0/ffmpeg -hide_banner -loglevel error -y -f lavfi -i testsrc=size=640x360:rate=25 -f lavfi -i sine=frequency=440:sample_rate=48000 -t 600 -c:v libx264 -preset ultrafast -b:v 600k -g 50 -c:a aac -b:a 64k -f mpegts /tmp/xcsrc/test.ts
(cd /tmp/xcsrc && nohup python3 -m http.server 8099 --bind 127.0.0.1 >/dev/null 2>&1 &); sleep 1
$M -e "DELETE FROM bouquets WHERE id=1; DELETE FROM streams WHERE id=1; DELETE FROM streams_servers WHERE stream_id=1; DELETE FROM \`lines\` WHERE username='testuser';
INSERT INTO bouquets (id,bouquet_name,bouquet_channels,bouquet_movies,bouquet_radios,bouquet_series,bouquet_order) VALUES (1,'Test','[1]','[]','[]','[]',1);
INSERT INTO streams (id,type,category_id,stream_display_name,stream_source,transcode_attributes,read_native,auto_restart,added,direct_source,external_push,custom_map) VALUES (1,1,'[]','Test Channel','[\"http://127.0.0.1:8099/test.ts\"]','[]',1,'[]',UNIX_TIMESTAMP(),0,'[]','');
INSERT INTO streams_servers (stream_id,server_id,parent_id,on_demand,stream_status) VALUES (1,1,NULL,0,0);
INSERT INTO \`lines\` (member_id,username,password,exp_date,admin_enabled,enabled,bouquet,allowed_outputs,max_connections,allowed_ips,allowed_ua,created_at,is_restreamer,is_trial,is_mag,is_e2) VALUES (1,'testuser','testpass123',NULL,1,1,'[1]','[1,2]',2,'[]','[]',UNIX_TIMESTAMP(),0,0,0,0);"
cd $X; sudo -u xc_vm $PHP console.php cron:cache 1 >/dev/null 2>&1; sudo -u xc_vm $PHP console.php cron:cache_engine >/dev/null 2>&1
sudo -u xc_vm nohup $PHP console.php monitor 1 >/tmp/monitor1.log 2>&1 &
for i in $(seq 1 30); do sleep 2; [ "$(ls $X/content/streams | grep -c '^1_[0-9]*\.ts$')" -ge 3 ] && break; done
[ "$(ls $X/content/streams | grep -c '^1_[0-9]*\.ts$')" -ge 3 ] && ok "channel ffmpeg producing HLS segments" || bad "channel did not start"
H=http://$IP; U=testuser; P=testpass123
curl -s "$H/player_api.php?username=$U&password=$P" | grep -q '"status":"Active"' && ok "player_api login" || bad "player_api login"
curl -s "$H/player_api.php?username=$U&password=$P&action=get_live_streams" | grep -q "Test Channel" && ok "player_api live streams" || bad "player_api live streams"
curl -s "$H/get.php?username=$U&password=$P&type=m3u_plus&output=ts" | grep -q "^#EXTM3U" && ok "get.php playlist" || bad "get.php playlist"
curl -s -L -m 6 -o /tmp/r_live.ts "$H/live/$U/$P/1.ts"
$X/bin/ffmpeg_bin/8.0/ffprobe -v error -show_entries stream=codec_name -of csv=p=0 /tmp/r_live.ts 2>/dev/null | grep -q h264 || { sleep 5; curl -s -L -m 6 -o /tmp/r_live.ts "$H/live/$U/$P/1.ts"; }   # one retry: a channel the harness started by hand may not be registered yet
$X/bin/ffmpeg_bin/8.0/ffprobe -v error -show_entries stream=codec_name -of csv=p=0 /tmp/r_live.ts 2>/dev/null | grep -q h264 && ok "live TS playback ($(stat -c%s /tmp/r_live.ts) bytes in 6s)" || bad "live TS playback"
curl -s -L -m 8 -o /tmp/r_pl.m3u8 "$H/live/$U/$P/1.m3u8"; SEG=$(grep -v "^#" /tmp/r_pl.m3u8 | tail -1)
curl -s -m 15 -o /tmp/r_seg.ts "$H$SEG"
$X/bin/ffmpeg_bin/8.0/ffprobe -v error -show_entries stream=codec_name -of csv=p=0 /tmp/r_seg.ts 2>/dev/null | grep -q h264 && ok "HLS playlist + segment" || bad "HLS playback"

# 6. daemons: exactly one of each after cron cycles
sleep 130
for d in Signals Watchdog Queue CacheHandler; do n=$(ps -u xc_vm -o args | grep -cx "XC_VM\[$d\]"); [ "$n" = 1 ] && ok "one XC_VM[$d] after 2 cron cycles" || bad "XC_VM[$d] count=$n"; done
for d in Signals Watchdog Queue; do up=$(ps -u xc_vm -o etimes,args | awk -v t="XC_VM[$d]" '$2==t{print $1}' | head -1); [ "${up:-0}" -ge 60 ] && ok "XC_VM[$d] stable (up ${up}s)" || bad "XC_VM[$d] restarting (up ${up:-0}s)"; done

# 7. no outbound connections from the jobs that used to phone home
: > /tmp/r_conn.log
for c in cron:update cron:certbot cron:servers update binaries ffmpeg xcvm_core fanout_binary ytdlp cron:maxmind cron:proxy cron:module_updates cron:module_licenses cron:cluster; do timeout 120 strace -f -qq -e trace=connect -o /tmp/r_st sudo -u xc_vm $PHP console.php $c >/dev/null 2>&1; cat /tmp/r_st >> /tmp/r_conn.log; done
for c in cron:root_signals cron:root_mysql; do timeout 120 strace -f -qq -e trace=connect -o /tmp/r_st $PHP console.php $c >/dev/null 2>&1; cat /tmp/r_st >> /tmp/r_conn.log; done
EXT=$(grep -oE 'inet_addr\("[0-9.]+"\)' /tmp/r_conn.log | grep -vE "\"127\.|\"$IP\"|\"0\.0\.0\.0\"" | sort -u)
[ -z "$EXT" ] && ok "no outbound connections (updaters, downloaders, store, root crons)" || bad "outbound: $EXT"
[ "$($M -N -e 'SELECT IFNULL(update_data,"NULL") FROM settings')" = NULL ] && ok "update check reports nothing upstream" || bad "update_data set"

# 8. open core: no licence, no closed extension
sudo -u xc_vm $PHP -r 'exit(class_exists("XC_VM",false)?1:0);' && ok "php -r has no prepend (expected)" || true
echo '<?php exit(class_exists("XC_VM",false) && XC_VM::IMPLEMENTATION==="open-php" && !XC_VM::license_valid() && !method_exists("XC_VM","cluster_session") ? 0 : 1);' > /tmp/r_core.php
sudo -u xc_vm $PHP /tmp/r_core.php && ok "open XC_VM class loaded, licence=false" || bad "core class"
[ -z "$(find / -xdev -name 'xcvm_core*.so' 2>/dev/null)" ] && ok "no xcvm_core.so on disk" || bad "xcvm_core.so present"
[ "$(stat -c %U $X/config/config.ini)" = xc_vm ] && ok "config.ini owned by xc_vm" || bad "config.ini owner $(stat -c %U $X/config/config.ini)"


# 9. open fanout daemon: running, stream fed, TS viewer held by the daemon (no PHP worker)
CS=$X/bin/xc_fanout/sockets/control.sock
[ -S $CS ] && curl -s --unix-socket $CS http://x/version | grep -q '"open-' && ok "open xc_fanout daemon running" || bad "xc_fanout not running"
curl -s --unix-socket $CS http://x/streams/1 | grep -q '"has_data":true' && ok "stream fed into the daemon (ingest)" || bad "stream not fed into the daemon"
(curl -s -L -m 8 -o /tmp/r_fo.ts "$H/live/$U/$P/1.ts" &); sleep 4
curl -s --unix-socket $CS http://x/connections | grep -q '\["' && ok "TS viewer served by the daemon" || bad "TS viewer not on the daemon"
sleep 5; $X/bin/ffmpeg_bin/8.0/ffprobe -v error -show_entries stream=codec_name -of csv=p=0 /tmp/r_fo.ts 2>/dev/null | grep -q h264 && ok "daemon TS playback" || bad "daemon TS playback"

# 10. admin form save through post.php (needs the setup admin; created on a fresh install)
J=/tmp/r_cj; rm -f $J
if [ "$($M -N -e 'SELECT COUNT(*) FROM users')" = 0 ]; then
  curl -s -c $J -b $J -o /dev/null "http://127.0.0.1/$CODE/setup"
  curl -s -c $J -b $J -o /dev/null -X POST "http://127.0.0.1/$CODE/setup" --data "username=regressadmin&password=Regress-Admin-1&email=a%40b.c&server_name=Main&language=en&default_timezone=UTC&message_of_day=x&new_user=1"
fi
if [ "$($M -N -e "SELECT COUNT(*) FROM users WHERE username='regressadmin'")" = 0 ]; then echo "SKIP  admin form save (a fresh install only: this server already has its own admin)"; else
curl -s -c $J -b $J -o /dev/null -X POST "http://127.0.0.1/$CODE/login" --data "username=regressadmin&password=Regress-Admin-1&referrer=&login=1"
R=$(curl -s -c $J -b $J -X POST "http://127.0.0.1/$CODE/post.php?action=bouquet&referer=" -F "bouquet_name=Regress" -F "bouquet_data=")
echo "$R" | grep -q '"result":true' && ok "admin form save (post.php)" || bad "admin form save: ${R:0:80}"
$M -e "DELETE FROM bouquets WHERE bouquet_name='Regress'"; fi

# cleanup test data
pkill -u xc_vm -f "XC_VM\[1\]"; pkill -u xc_vm -f "ffmpeg.*1_\.m3u8"; pkill -f "http.server 8099"
$M -e "DELETE FROM bouquets WHERE id=1; DELETE FROM streams WHERE id=1; DELETE FROM streams_servers WHERE stream_id=1; DELETE FROM \`lines\` WHERE username='testuser';"
echo "RESULT: $PASS passed, $FAIL failed"
