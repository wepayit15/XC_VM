# XC_DM — self-hosted panel based on XC_VM 2.7.4 — v014

A one-file installer for XC_VM 2.7.4 (Vateron Media, AGPL-3.0) on **Ubuntu 24.04**.
Nothing is downloaded except Ubuntu packages from Ubuntu's own repositories.
There is no closed `xcvm_core.so`, no licence key and no phone-home.

Files:

| File | What it is |
|---|---|
| `xc_vm-selfhosted-v014.run` | The installer (one file, about 221 MB) |
| `xc_vm-selfhosted-v014.run.sha256` | Its checksum |
| `xc_vm-selfhosted-v014.zip` | This kit: patches, build scripts, tests (not needed on the server) |

## Install the main server

Upload the `.run` and `.sha256` files to a fresh Ubuntu 24.04 VPS. Any folder works except `/home/xc_vm`.

```bash
cd /root                                   # wherever you uploaded the files
sha256sum -c xc_vm-selfhosted-v014.run.sha256
sudo bash xc_vm-selfhosted-v014.run --yes --http-port 80 --https-port 443 --sysctl yes
```

When it finishes, it prints the admin URL (`http://<ip>/<access code>`).
Credentials are saved in `/root/credentials.txt` (mode 600).

Other options:

- `--root-password PW` sets the MariaDB root password.
- `--sysctl no` leaves `/etc/sysctl.conf` alone.
- `--extract DIR` only unpacks the installer.

## Add a load balancer

1. Prepare a second, fresh Ubuntu 24.04 VPS with root SSH (password login).
2. In the admin panel, go to Servers → Install Load Balancer, the same as upstream.
3. MAIN sends the node its own files over SSH:
   - `bin/install/loadbalancer.tar.gz`
   - the bundled PHP 8.3 and nginx
4. MAIN writes `config/config.ini` (0600) on the node and grants the node's IP on its MariaDB.
5. The install finishes only after the node reads back as this LB and can reach MAIN's database and Redis.

Firewall on MAIN: the LB must reach MAIN on **3306** (MariaDB) and **6379** (Redis). MAIN must reach the LB on its HTTP port, where it uses `/api` with `live_streaming_pass`. If you use ufw on MAIN:

```bash
ufw allow from <LB_IP> to any port 3306 proto tcp
ufw allow from <LB_IP> to any port 6379 proto tcp
```

This is the 2.1.1 (legacy) load-balancer model. Proxy nodes (type 1) are not supported in this build.

## What differs from upstream 2.7.4

- **`xcvm_core` replacement.** An open PHP class, `XC_VM` (`Core/Compat/xc_vm_core.php`, loaded via `auto_prepend_file`), provides:
  - config, DB and Redis connections;
  - dump, restore, grant, revoke and password functions.

  The config is a plain `config/config.ini` (0600, owned by xc_vm).
- **Licence.** `license_valid()` and `license_check()` honestly return false; nothing fakes a licence. Unavailable as a result: the cluster API and agent, and the module store.
- **Live delivery (fanout) — v006.** Our own open `xc_fanout` daemon (`xc_fanout_open/`, Go, AGPL-3.0) is bundled at `bin/xc_fanout/xc_fanout`. It implements the interface 2.7.4's PHP uses (`FanoutClient.php`, the nginx `/xc_fanout*` locations, `run.sh`); it is not Vateron's binary. In the self-hosted build the fanout gate (`LicenseGate::fanoutAllowed`) allows this open daemon instead of the licensed closed one. It does:
  - one feed per channel in: pushed by the channel's ffmpeg (tee into a unix socket) or pulled from the source for proxy channels (MPEG-TS over HTTP directly, anything else remuxed by ffmpeg);
  - live MPEG-TS to any number of viewers, each joining at a keyframe (with the panel's client/restreamer prebuffer); slow viewers are dropped, never the others;
  - in-RAM HLS, AES-128 when Encrypt HLS is on;
  - viewer list, kick and rates for the panel (connection limits, disconnects free the line's slot).

  Measured with 30 TS viewers on one channel: legacy path 30 PHP-FPM workers / 694 MB; fanout 1 worker + the daemon at 19 MB.
  Not implemented (the panel falls back by itself): encoder supervision (PHP monitors keep running channels, as before), VOD/timeshift file serving through the daemon, native remux, the "send message" overlay on daemon viewers, serve-only LBs. Settings → `fanout_enabled` off returns to legacy delivery.
- **No outbound calls.**
  - The GitHub updaters, the binaries/ffmpeg/GeoLite/proxy/yt-dlp downloaders and the module update checks are switched off (`XC_VM_OFFLINE`).
  - The hidden panel-error upload to www.xcvm.tech (`DiagnosticsService::submitPanelLogs`) is off.
  - Fonts and Tabler icons are served locally.
- **Bundled.**
  - PHP 8.3.37 (igbinary, redis, ssh2) and nginx 1.24.0 with rtmp.
  - ffmpeg 4.0, 7.1 and 8.0.
  - GeoLite2 City, Country and ISP databases.
- **Per install.** The TLS certificate, the Redis password and the DB credentials are unique to each install.
- **Fixes.**
  - The watchdog was killed and restarted every minute by `cron:servers`. It is now restarted only when its heartbeat is stale.
  - `db_grant` no longer needs the RELOAD privilege.
  - Config files written by root crons are owned by xc_vm.
  - The LB package keeps its empty directories (`content/streams`, `tmp/*`).
  - The MariaDB restart works without systemd.
  - **v003:** admin forms (add stream, line, bouquet…) failed with "An error occured while processing your request." `post.php` mistook the prepended core class for the entry script. It now ignores it.
  - **v004:** the dashboard showed "Live delivery (xc_fanout) down" on every server. It now shows it as *off* when no daemon is installed; from v006 it shows the open daemon's real state.
  - **v005:** nginx and nginx_rtmp kept their pid file in a directory 2.7.4 gives to root, so after a restart nginx could fail to start ("nginx.pid … Permission denied"). The pid files now live in `bin/nginx/logs/` and `bin/nginx_rtmp/logs/`.
  - **v006:** the installer creates the stream-link secret (`live_streaming_pass`); before, playback 404ed until the first admin setup or root cron. PHP sessions are kept 60 minutes (was 24), matching the panel's own timeout.
  - **v007 (daemon open-1.0.1):** the first viewer of an on-demand channel got the "not on air" clip: the panel asked the daemon before the channel's ffmpeg had sent its first bytes. The daemon now waits for them (≤1.5 s) on a just-registered channel, and cuts the first HLS segment after a start at 2 s (fast start).
  - **v008 (daemon open-1.0.2):** with fanout on, an on-demand channel whose source starts mid-GOP logged START FAILED again and again. The tee output 2.7.4 uses to feed the daemon refuses video whose picture size the input probe did not find ("[tee] dimensions not set"); the plain HLS output of fanout off accepts it. On the tee path only, the input probe now has a floor of 10 MB / 10 s (ffmpeg stops probing as soon as it has the stream, so normal sources start no later). Patch: `build/patch_tee_probe.py`. Daemon 1.0.2: a channel restarted from the panel is reported as fed for up to 20 s while its new ffmpeg starts, and its buffer is reset, instead of showing the "not on air" clip.
  - **v009 (XC_DM):** the panel is shown as XC_DM. The changes are display only:
    - the logo, the default Server Name for new installs, and the fallback name when Server Name is empty;
    - footers and login pages read "XC_DM · based on XC_VM by Vateron Media · AGPL-3.0";
    - Settings → Info no longer lists Licence / HWID / Activation key.
    The Vateron attribution and its guard are unchanged (AGPL-3.0 §7(b)). Paths, the `xc_vm` user, the PHP namespace, config keys and the database are unchanged. On an existing panel the name in the header comes from Settings → General → Server Name. Patches: `build/patch_brand.py`, `build/make_logo.py`.
  - **v010:** the Watch Folder module (Vateron-Media/Module_Watchfolder, AGPL-3.0; 1.2.0 in v010–v013, 1.1.5 from v014) is bundled in `bin/install/modules/` and installed by the installer through the panel's own module job, so nothing is downloaded. The installer also creates `/home/xc_vm/modules_archives` (owner xc_vm). 2.7.4 never creates it, and `/home/xc_vm` is root's, so every module upload failed at its last step with "Unable to create modules archive directory".
    Watch Folder needs a TMDb API key in Settings before it scans; each folder can still switch TMDb matching off. Files are imported once they have not changed for 30 s.
  - **v011:** Blocked ASN's was empty. Stock 2.7.4 downloads `blocked_asns.json.gz`, an open-data ASN catalog (RIR delegations, RIPE asnames, PeeringDB, GeoLite2-ASN) built by Vateron-Media/XC_VM_GeoLite, and loads it into `blocked_asns`. The offline build skipped both steps. The catalog (release 13.12.26, 83,980 ASNs, md5 4b1d4ed06dea01a92a11cb1596e72987) is now bundled in `bin/maxmind/`. Offline, `AsnCatalogSync::run()` loads it with the stock `sync()`, which keeps every "blocked" tick. The installer runs it once, and the GeoIP cron reloads it every Tuesday. Patch: `build/patch_asn_offline.py`.
  - **v012:** per-line **Allowed Countries**, with several countries per line, in the line, MAG and Enigma2 forms (Advanced tab, under Forced Country). A line with a list plays only from those countries and skips the global Settings → Streaming → Allowed Countries, the way Forced Country does. Forced Country still works; if both are set, both must pass.
    It is enforced everywhere 2.7.4 checks countries: stream auth, RTMP, the player API, and web player v1/v2 login. Refusals are logged as COUNTRY_DISALLOW / FORCED_COUNTRY_INVALID.
    New column `lines.allowed_countries` (JSON list): it is in `database.sql` for new installs, and migration 106 adds it on existing installs. Mass edit does not set it.
    Tested with forwarded IPs from IT, MT, US and DE: no list, a line list, a line list against a global list, the global list alone, and Forced Country with a line list. Also tested by saving the line and MAG forms in a browser. Patch: `build/patch_line_countries.py`.
  - **v013:** the expiry reminder message (Settings → General → Expiry Reminders) supports `{days}` (days left, rounded up), as well as the stock `{date}` and `{line}`. Example: "Please note that your subscription will expire in {days} days." It was tested with a MAG device 3 days before expiry. Patch: `build/patch_reminder_days.py`.
  - **v014:** Watch Folder is the tagged release **1.1.5** instead of the untagged 1.2.0. Core 2.7.4 reports every import's result to the `watch_logs` table, which 1.1.5 owns and 1.2.0 dropped; 1.2.0 expects a VOD Import Logs page that only a newer core has. With 1.2.0, imports that stopped (no category, duplicate, no match) left no trace. With 1.1.5 they show under Logs → System → Watch Folder Logs. Switching from 1.2.0 keeps `watch_folders`, which is identical in both. Tested: switching on a 1.2.0 panel, then a logged ADDED and a logged NO CATEGORY import.
    Hotfixes are now built by `build/make_hotfix.sh`, which writes a `-main` and an `-lb` archive. The `-lb` one holds only files in the load-balancer package list that the build regenerates. In v012 a single hotfix put main-only files (such as `CacheEngineCronJob.php`) on an LB. The LB then started the cache engine every 5 minutes, and it failed at once with `Class XcVm\Domain\User\UserRepository not found`, which the LB build does not ship. It failed before writing anything.

Still online by your choice (only when you use them): reCAPTCHA, TMDB, YouTube embeds, Dropbox/S3 backups, Telegram, a MaxMind key, and the "test proxy" tool (api.ipify.org, runs only on click).

## Tests run (Ubuntu 24.04 workspace)

- **Clean main install:** `tests/regress_v002.sh` passes 36/36. It checks:
  - services, 85+ tables and the per-install Redis password and certificate;
  - local fonts;
  - an ffmpeg channel, player_api, get.php, live TS and HLS;
  - one stable copy of each daemon;
  - no outbound connections from any updater, downloader or root cron;
  - the open core class, licence false and no `xcvm_core.so`;
  - the open fanout daemon: running, the channel fed into it, a TS viewer held by the daemon, playback;
  - an admin form save through `post.php`.
- **Load balancer:** installed with the real `server:install` into a separate Ubuntu 24.04 node over SSH. Results:
  - the node's heartbeat reaches MAIN;
  - MAIN → LB `/api` works and rejects a wrong password;
  - a stream started on the LB by MAIN plays through MAIN's URL (302 to the LB) as TS and HLS;
  - no outbound connections from the LB's crons;
  - v006: the LB's own fanout daemon serves its channels (TS and HLS through main → LB).

## Rebuild from source

```bash
git clone https://github.com/Vateron-Media/XC_VM.git && cd XC_VM && git checkout 2.7.4
git checkout -b selfhosted
git am --keep-cr /path/to/kit/patches/*.patch
# PHP 8.3 into /home/xc_vm/bin/php, nginx into ./out:
bash build/build_php83.sh && bash build/build_nginx.sh
# Edit the paths at the top of build/package_v002.sh, then:
bash build/package_v002.sh v014
```

## Licence

AGPL-3.0, like XC_VM. Based on XC_VM by Vateron Media (attribution kept). If you offer this panel to users over a network, publish your modified source, for example these patches.
