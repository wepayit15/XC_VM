# XC_VM behaviour reference

Recorded snapshots of how an original Vateron XC_VM install looks and behaves, so that when a new XC_VM release lands we can see exactly what changed and whether XC_DM must follow.

**Rules:**
- Observation only. Nothing on the XC_VM server is changed.
- The closed binaries (`xc_agent`, `xc_fanout`, `cluster_bus`, the `xcvm_core` extension) are never opened, run with test flags or decompiled. Only their name, size and sha256 are recorded, plus what can be seen from outside: ports, sockets, memory and connections.
- Secrets are redacted before anything is saved:
  - DB credentials and the admin access code;
  - line usernames and passwords;
  - stream tokens (`/auth/…`, `/play/…`);
  - settings whose names look like keys, passwords, licences or domains;
  - the server's IP.

## Taking a snapshot

```bash
# from a machine with SSH access to the XC_VM server (key auth, root)
tools/xcvm-reference/xcvm-snapshot.sh <server-ip> <ssh-key> docs/xcvm-reference/<version>-<date> [line.json]
#   line.json = {"u":"…","p":"…"} of a test line on that server (enables the HTTP checks; never printed)
sed -i 's/<server-ip>/<xcvm-host>/g' -r docs/xcvm-reference/<version>-<date>   # scrub the IP before committing
```

The script takes about a minute. It plays one channel for 8 s on the test line, and that is its only effect on the server.

## Comparing two releases

```bash
diff -ru docs/xcvm-reference/2.7.2-2026-12-20 docs/xcvm-reference/<new>
```

| Where to look | What a change there means |
|---|---|
| `db/schema.sql`, `db/tables.tsv` | New or changed tables. Our installer's `database.sql` and migrations must follow. |
| `db/settings.tsv` | New settings or changed defaults (secrets redacted). |
| `code/php-files.sha256` | Which open PHP files changed. Diff the files themselves from Vateron's GitHub tags. |
| `code/console-commands.txt` | New or removed CLI commands and crons. |
| `code/binaries.txt` | Closed binaries replaced (new hash). Watch their behaviour in `runtime/`. |
| `runtime/runtime.txt` | Ports, unix sockets, process groups, agent/fanout footprint, crontab, systemd unit. |
| `http/flows.txt` | The redirect chain, status codes and headers for live, HLS, VOD and errors. |
| `http/api-shapes.txt` | player_api JSON structure (keys and types only). Players depend on this. |
| `meta/server.txt` | Release id, binaries release, PHP, nginx, ffmpeg, KeyDB and MariaDB versions. |

## Snapshots

### 2.8.0-2026-12-20 (the same test server, updated from 2.7.2 through the panel)

Release `2.8.0+876afbd2fe.20261216T184802Z` (released 16 Dec 2026). Diff against 2.7.2 below.

**The updater failed halfway, which is worth knowing before updating any real install:**
- The 2.8.0 post-update first runs `apt-get update` and installs `redis-server` and `python3-guessit`. It aborts if `apt-get update` exits non-zero for any reason.
- On this server the MariaDB apt repository (`dlm.mariadb.com`) answered 403, so post-update stopped: no Redis at all, no migrations finished, no cron sync.
- The log still ends with "System update completed successfully".
- **Fixed by hand:** install both packages, then run `console.php update post-update` as root and restart `xc_vm`.
- Rule for us: on an XC_VM 2.8.0 update, check `update.log` for "Post-update aborted", not the last line.

**Runtime changes:**
- Bundled KeyDB 6.3.4 is replaced by Ubuntu's `redis-server` (6.0.16 on 22.04), started by the XC_VM service. The system `redis-server` unit is disabled. It still listens on `0.0.0.0:6379`.
- Bundled `guess` is replaced by `/usr/bin/guessit`.
- `xc_fanout` is a **new binary** (new hash) and its `run.sh` changed. `xc_agent` is unchanged (same hash).
- The ffmpeg builds and the binaries release are unchanged.

**Code** (open PHP): 272 files changed, 54 added, 33 removed.
- **Removed:** the web player (`Public/Controllers/Player`, its views and route, and 76 asset files deleted by post-update), and 8 old `Domain/Vod` files moved into `Domain/Vod/{Catalog,Cron,Files,Http,Import}`.
- **New** (several match XC_DM work):
  - `Domain/Cluster/ConnectionRetirement` (and the table `connection_retirements`);
  - the EPG matcher (`Domain/Epg/EpgMerge`, `EpgBindingSelection` …);
  - VOD download and quota;
  - a VOD import log (table `vod_import_logs`);
  - `Core/Http/RequestSecurity` (new `X-Content-Type-Options` and `X-Frame-Options` headers on stream responses);
  - `Domain/Line/ForcedCountryPolicy`;
  - module backup and cron sync.
- **New console commands:** `vod_download`, `module:cron-sync`, `module:sync-bundled`, `source:run`. Console commands listed as root show only the root set; the full list needs the `xc_vm` user.

**Database:**
- New settings: VOD metadata and subtitles (`vod_metadata_source`, IMDb/OMDb, OpenSubtitles, SubDL, Titlovi keys, languages, title overrides), `login_design`, `diagnostics_panel_logs`.
- New defaults:

  | Setting | 2.7.2 | 2.8.0 |
  |---|---|---|
  | `lock_device` (lines, mag) | 0 | 1 |
  | `api_legacy_keys` | 1 | 0 |
  | `fanout_source_insecure` | 1 | 0 |
  | `cluster_db_allowlist` | 0 | 1 |
  | `lb_scan_roots` | `/home/xc_vm/content`, `/mnt`, `/media` | `/home`, `/mnt`, `/media` |

- `streams.stream_display_name` and `stream_source` are now utf8mb4. A new index was added on EPG data.
- The update set the update channels to `unstable`/`beta`.

**API:**
- `player_api` `get_live_streams`: `added` is now a **string** (was an int). This matches classic Xtream Codes and matters for players that parse it strictly.
- All other shapes are unchanged.

**Streaming:**
- The flow is unchanged: 302 to `/auth/<token>`, and playlists keep using `/play/<token>`.
- Default settings are unchanged (fanout off, instant-off off, grace 30, probesize 256000, client prebuffer 10).
- Start time with those defaults (same 18 sources as on 19 Dec): median **10.89 s**, 90th percentile 12.76 s. 2.7.2 measured 10.94 s / 12.69 s, so there's no change out of the box. Fanout-on was not measured on 2.8.0.

### 2.7.2-2026-12-20

Test server, standalone MAIN, licensed. Release `2.7.2+3470255f95.20261025T071106Z`, binaries release `15122026-356cd4795d2c` (Ubuntu 22.04).

**Stack:**
- PHP 8.3.37 with the ionCube Loader and `xcvm_core`;
- nginx 1.31.11;
- ffmpeg 4.4.5, 7.1.5 and 8.1 (`-XCVM` builds);
- KeyDB 6.3.4 (as `redis-server`);
- MariaDB 11.4.13.

**Defaults that differ from XC_DM production:**

| Setting | XC_VM 2.7.2 | XC_DM production |
|---|---|---|
| `fanout_enabled` | 0 | 1 |
| `on_demand_instant_off` | 0 | on |
| `on_demand_instant_off_grace` | 30 | 10 |
| `probesize_ondemand` | 256000 | 512000 |
| `client_prebuffer` | 10 | 2 |

**Streaming flow:**
- `/live/U/P/ID.ts`, `/U/P/ID` and `.m3u8` all answer with a 302 to `/auth/<token>`, which then serves `video/mp2t` or `application/x-mpegurl`. This happens on the same host because the server is standalone.
- A bad password or an unknown stream gets a plain nginx 404. A bad player_api login returns 200 with `auth:0`.
- `get.php` (m3u_plus) gives tokenised `/play/<token>.ts` URLs, so no credentials appear in the playlist. It adds `#EXT-X-SESSION-DATA:DATA-ID="com.xc_vm.2_7_2"`.

**Closed agent (main role):**
- `xc_agent run -role main -state …/main_agent.json`;
- listens on `127.0.0.1:31290`;
- 7 fds, 9 MB RSS, 11 threads after 3.8 days: it does not leak.

The fanout isn't running because fanout is disabled. Unix sockets: `cluster_bus/cluster.sock`, `php/sockets/cluster_ctl.sock`, `cluster_ingest.sock`.

**Exposure on the test server:**
- MariaDB `0.0.0.0:3306` and KeyDB `0.0.0.0:6379` listen on all interfaces. That's how this server was installed; check its firewall.
- The RTMP server listens on 8880 and 31210.

**Code compared with XC_DM's tree (2.7.4 base):**
- Of their 1,101 open files, 901 are identical and 164 differ (version drift between 2.7.2 and 2.7.4, plus our changes).
- 36 files exist only on their server: the marketplace modules `plex` and `watchfolder`.
- 25 files exist only in XC_DM:
  - the open cluster core;
  - VOD download;
  - the EPG matcher;
  - connection retirement;
  - TS recovery.
- Tables only on their server: `category_templates`, `category_template_items`, `migrations`, `watch_folders`, `watch_logs` (the last two belong to the watchfolder module). Only in XC_DM: `connection_retirements`.

**Performance** (deep test 19 Dec, same Odin sources as XC_DM, our tool `deep.py`):
- fanout on: start median 1.25 s, 90th percentile 6.4 s;
- fanout off: median 10.9 s;
- XC_DM v042 on the same test: median 0.79 s, 90th percentile 2.0 s.
