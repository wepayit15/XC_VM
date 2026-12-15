# XC_DM

XC_DM is a self-hosted IPTV panel based on **[XC_VM](https://github.com/Vateron-Media/XC_VM) 2.7.4 by Vateron Media**, licensed under the **[GNU AGPL-3.0](LICENSE)**.

It installs from one file on Ubuntu 24.04. It has no private, closed or external dependency:

- **No closed components.** The closed `xcvm_core` extension and the closed `xc_fanout` / `xc_agent` binaries are not used. An open PHP core class replaces `xcvm_core`, and `selfhosted/xc_fanout_open` is an open fanout daemon written in Go.
- **Everything bundled.** PHP 8.3, nginx (with the RTMP module), ffmpeg, Redis/KeyDB and the GeoLite databases ship inside the installer. Only Ubuntu's own apt repositories are used.
- **No phoning home.** Updaters, downloaders and the hidden log upload are switched off. Load balancers use the legacy model: the node connects to MAIN's MariaDB and Redis, restricted to the panel's own servers.
- **No licence.** XC_DM uses no licence key.

The original XC_VM README is kept as [README.xc_vm.md](README.xc_vm.md). The full XC_VM history is kept in this repository, and the XC_DM changes are the commits after tag `2.7.4`.

## Install (main server)

1. Download `xc_vm-selfhosted-vNNN.run` and its `.sha256` from the Releases page.
2. Run:

```bash
sha256sum -c xc_vm-selfhosted-vNNN.run.sha256
sudo bash xc_vm-selfhosted-vNNN.run --yes --http-port 80 --https-port 443 --sysctl yes
```

3. The admin access code and passwords are written to `/root/credentials.txt`. Open `http://SERVER/<access code>/setup` to create the first admin.

To add load balancers, use Servers → Install Load Balancer in the panel. See [selfhosted/README.md](selfhosted/README.md) for the full guide, the per-version changes, the hotfix procedure and the test results.

## Layout

| Path | What it is |
|---|---|
| `src/` | The panel (XC_VM 2.7.4 plus the XC_DM commits) |
| `selfhosted/build/` | Installer, packaging script, PHP/nginx build scripts, patch scripts, the open core class |
| `selfhosted/xc_fanout_open/` | The open fanout daemon (Go) |
| `selfhosted/tests/` | Regression test run on a clean install |

## Build

```bash
bash selfhosted/build/build_php83.sh && bash selfhosted/build/build_nginx.sh
# edit the paths at the top of selfhosted/build/package_v002.sh, then:
bash selfhosted/build/package_v002.sh v009
```

## Credit and licence

XC_DM is derived from XC_VM, © 2025–2026 Vateron Media (https://github.com/Vateron-Media/XC_VM), and is distributed under the same AGPL-3.0 licence.

The panel shows the attribution "based on XC_VM by Vateron Media · AGPL-3.0" in its footer and on its login pages, as AGPL-3.0 §7(b) and the upstream attribution notice require. Do not remove it.

If you run a modified XC_DM for others over a network, AGPL-3.0 §13 requires you to offer them its source.
