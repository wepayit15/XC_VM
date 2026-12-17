# XC_DM release files

Build files for XC_DM (self-hosted XC_VM 2.7.4, Ubuntu 24.04). The code is on branch `xc_dm`.

## GitHub Releases
`versions.txt` lists each version with its commit on `main`. The workflow "XC_DM: publish releases" (Actions tab) turns every folder here into a GitHub Release (`xc_dm-vNNN`, notes from CHANGELOG.md, files attached). Attach the `.run` installer to the newest release by hand.

## How to use these files
- **New server:** download the installer `.run` of the newest version from its GitHub Release (it is too large for git), check it against `vNNN/xc_vm-selfhosted-vNNN.run.sha256`, then `sudo bash xc_vm-selfhosted-vNNN.run`.
- **Update a server:** apply each version's hotfix in order (for example v019, then v020, …): `tar xzf xc_vm-selfhosted-vNNN-hotfix-main.tar.gz -C / --no-overwrite-dir` on MAIN, the `-lb` file on each load balancer. A version with no `-lb` file changes nothing on load balancers. After a version that updates the fanout daemon (v021–v025): `pkill -u xc_vm -x xc_fanout` (it restarts in 2 s and keeps the channels running).
- `xc_vm-selfhosted-vNNN.zip`: the build kit (patches, build scripts, open fanout daemon source, CHANGELOG).
- Full details of every change: `CHANGELOG.md` on branch `main`.

## v028
Search dropdowns list names as soon as they open (a request with no search now counts as an empty one).

## v027
Fix: search dropdowns showed "No results found" (Reseller filter on MAG Devices and Lines, line/MAG/Enigma search, reseller-panel line and channel search, stream-tool searches).

## v026 (known-good baseline)
On-demand channels start fast with fanout on again: the long input probe is now used only by channels that actually need it (learned per channel). Confirmed by the operator: live, on-demand and movies all play best with this version, fanout on.

## v025
Fanout daemon open-1.1.4: about 40% less RAM per watched channel (full HLS window only for channels HLS players use).

## v024
Fanout indicators: FANOUT ON/OFF in the top bar, FANOUT · N / OFF / DOWN on each server card, fanout · N / legacy per channel in the streams list. Daemon open-1.1.3.

## v023
Fanout daemon open-1.1.2: zapping with fanout on as fast as with it off (prebuffer now means at least N seconds, as the legacy path).

## v022
Fanout daemon open-1.1.1: join a new viewer with at least 4 s of video (superseded by v023).

## v021
Fanout daemon open-1.1.0: survives its own restart or crash (keeps its channel list, takes over the running encoders without restarting them); smaller buffers for unwatched channels; tighter memory.

## v020
Saving a server no longer drops its viewers (full restart only when the PHP services count changes). NET bar on each server card.

## v019
Convert a line to a MAG device (reseller and admin). CHANGELOG added.

## v018
- `xc_vm-selfhosted-v018.run` (installer, 224 MB): too large for a git file; it is attached to the GitHub Release `xc_dm-v018`. Check it with `xc_vm-selfhosted-v018.run.sha256` (here).
- `xc_vm-selfhosted-v018-hotfix-main.tar.gz`: update a v017 MAIN: `tar xzf xc_vm-selfhosted-v018-hotfix-main.tar.gz -C / --no-overwrite-dir`
- `xc_vm-selfhosted-v018-hotfix-lb.tar.gz`: the same on each load balancer.
- `xc_vm-selfhosted-v018.zip`: build kit (patches, build scripts, open fanout daemon source).

Changes: v015 fanout daemon open-1.0.3 (memory leak fixed) · v016 dashboard bandwidth, bulk server delete fix · v017 two fewer database round trips per play request · v018 TCP initial window 32 (faster stream start).

AGPL-3.0; keeps the Vateron Media attribution (section 7b).
