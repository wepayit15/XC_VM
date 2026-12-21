# v042 — the fast-zapping, on-demand-safe baseline

**v042 is XC_DM's reference version for stream starts.** The operator confirmed its
zapping and on-demand behaviour on the live cluster, and marked it stable on 2026-12-20.
Every later version is judged against it. A change that would make zapping or
on-demand starts slower is not taken without the operator's OK.

## Measured on the live cluster

MAIN plus load balancers DE, DE 2 and Poland; cluster mode 2; fanout ON.

| What | v042 result |
|---|---|
| Zapping (channel already running) | 0.27–0.45 s to the first 188 KB; DE 0.7–0.9 s, DE 2 1.0–1.65 s first picture in hourly checks |
| Cold on-demand start (channel stopped) | median 0.79 s, 90th percentile 2.0 s (about 190 starts on working sources) |
| Slow starts | occasional 5–13 s, always the provider's own channel start, not the panel |
| Load | evening peak 207 viewers (188 on DE 2), load ~3 on 6 cores |
| Known, accepted | ~4% of starts give sound without picture, on channels whose encoder sends recovery-point I-frames without SPS/PPS. The fix (v043/v044) was withdrawn because it would slow zapping. |

## What makes it fast (the changes that got there)

- **Open fanout daemon 1.1.x** (open source, `xc_fanout_open`): a viewer joins with `max(prebuffer, join_min_sec)` seconds of video sent at once; idle channels keep their newest keyframe group, so tuning in stays instant.
- **v036–v038:**
  - the 2 s client prebuffer counts as reached at 90%;
  - the first segment is polled every 25 ms and the prebuffer every 50 ms;
  - "instant off" really stops a stream when its last viewer leaves;
  - risky short waits from v036 were taken back.
- **v039–v040:** a hung source connection no longer stalls a start (Source Read Timeout); an HLS viewer who left no longer keeps an on-demand stream running.
- **v041:** on-demand TS starts no longer wait for the first HLS segment; the viewer is handed to the fanout as soon as it has data.
- **v042:** on-demand starts reuse the source's ffprobe result for 24 h instead of probing each time (0.06–6.2 s saved per start). It also fixes the bug where a first probe was never cached.

## Settings that belong to this baseline (MAIN)

| Setting | Value |
|---|---|
| `fanout_enabled` | 1 |
| `client_prebuffer` | 2 |
| `seg_time` | 10 |
| `probesize_ondemand` | 512000 |
| `on_demand_instant_off` | 1 |
| `on_demand_instant_off_grace` | 10 |
| `source_read_timeout` | 15 |
| `on_demand_failure_exit` | 0 |
| `request_prebuffer` / `use_buffer` | 0 / 0 |

The hourly checks warn if any of these change.

## What came after v042, and whether it touches stream starts

| Version | What | Touches zapping / on-demand? |
|---|---|---|
| v043, v044 | sound-no-picture fix | withdrawn, never installed (would have changed zapping) |
| v045 | host maintenance: needrestart override, weekly restart only when needed | no |
| v046 | open adopt-only watchdog in the fanout (switch file per node) | **start path unchanged**: it only adopts encoders already running and restarts them after a crash (viewer outage 12–30 s → 3–4 s). Zapping measured unchanged. |
| v047 | 2.8.0 panel ports (emoji names, clear errors, module backups, VOD import history) | no |
| v048 | 2.8.0 reseller ports (bouquets on renewal, forced country, category templates) | no |
| v049 | MAIN status cron fix (HY093) | no |
| v050 | 2.8.0 IMDb/OMDb matching and subtitles, off by default | no |

## Checked against v050 (2026-12-20, evening peak)

- **Same 24 channels, cold, v042 history vs v050 now:**
  - DE median 0.71 s vs 0.78 s; DE 2 median 1.04 s vs 1.19 s.
  - DE 2 was at a record 235–251 viewers during the test, against quiet hours in part of the v042 sample.
  - The slow channels are the same ones as under v042 (MT: UTV, IT: RSI LA1 HD, MT: XEJK LOCAL, UK: REPLAY): provider start times.
- **Direct test of the only code that runs during an on-demand start since v042** (the v046 watchdog). On DE, 12 channels × 2 cold starts each with the switch file removed and present, in the order off/on/on/off:
  - off: median 0.79 s, 71% within 1.5 s;
  - on: median 0.74 s, 79% within 1.5 s;
  - per channel, on was 0.05 s faster on the median; no failed starts either way.
- **Conclusion:** v050 keeps v042's zapping and on-demand speed.

## Going back to v042 behaviour

- **Watchdog only (v046):** on a node, `sudo -u xc_vm rm -f /home/xc_vm/bin/xc_fanout/supervise`. From then on every new stream start goes the v042 way (PHP monitor `XC_VM[<id>]`), and nothing is restarted. Streams the daemon already looks after stay with it until they stop or restart (on-demand streams stop 10 s after their last viewer), then come back under PHP monitors.
- **Full code:** the v042 hotfix files are kept (`xc_vm-selfhosted-v042-hotfix-main.tar.gz` / `-lb.tar.gz`, with checksums). Extract with `tar xzf FILE -C / --no-overwrite-dir`, then rebuild MAIN's LB package.
  - Migrations 108–113 (from v047–v050) only add columns and tables. v042's code ignores them, so the database does not need to be rolled back.
  - Back up first: `/root/backup-v047` on MAIN, `/root/backup-v046` on the load balancers.
- **The rule:** any future change that alters the start path (`Public/stream/live.php`, `Domain/Stream/StreamProcess.php`, the fanout join/prebuffer code, on-demand settings) is tested against the numbers above before install. The operator is asked first.
