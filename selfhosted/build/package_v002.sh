#!/bin/bash
# Builds xc_vm-selfhosted-<version>.run (XC_VM 2.7.4 self-hosted, Ubuntu 24.04).
# Usage: bash package_v002.sh v002
set -euo pipefail
V="${1:?version, e.g. v002}"
B=/home/claude/build/v002
R=/home/claude/upstream/xc_vm_2.7.4
OLD=/home/claude/wepayit15/xc_vm/src/bin          # 2.1.1 tree: ffmpeg + GeoLite databases

# 1. Installer: upstream 2.7.4 helper blocks (verbatim) + self-hosted main flow
python3 - "$V" "$R/install" "$B" <<'EOF'
import re, sys
V, INSTALL, B = sys.argv[1], sys.argv[2], sys.argv[3]
src = open(INSTALL).read()
def block(start, end):
    a = src.index(start); b = src.index(end, a); return src[a:b]
m = re.search(r'    "ubuntu24": \[(.*?)\]', src, re.S)
pk = 'UBUNTU24_PACKAGES = [' + m.group(1) + ']'
secure = block('def secure_mariadb_installation', 'def get_system_ram_mb')
secure = (secure.replace('run_command("systemctl is-active mariadb", capture_output=True)', 'svc("is-active", "mariadb")')
                .replace('run_command("systemctl start mariadb")', 'svc("start", "mariadb")')
                .replace('run_command("systemctl restart mariadb")', 'svc("restart", "mariadb")'))
assert 'systemctl' not in secure
hdr = f'''#!/usr/bin/python3
# XC_VM 2.7.4 self-hosted installer for Ubuntu 24.04.
# Derived from the XC_VM installer (Vateron Media, AGPL-3.0); modified to install
# entirely from the bundled payload. Only Ubuntu's own apt repositories are used.
import argparse
import io
import os
import random
import shutil
import subprocess
import sys
import tarfile
import time

if sys.version_info.major != 3:
    print("Please run with python3.")
    sys.exit(1)

BUILD_LABEL = "selfhosted-{V}"
'''
run_cmd = '''

def run_command(cmd, shell=True, capture_output=False):
    """Run shell command with error handling"""
    try:
        if capture_output:
            result = subprocess.run(cmd, shell=shell, capture_output=True, text=True)
            return result.returncode, result.stdout, result.stderr
        else:
            result = subprocess.run(cmd, shell=shell)
            return result.returncode, None, None
    except Exception as e:
        return 1, None, str(e)


def check_root():
    if os.geteuid() != 0:
        printc("This installer must be run as root.", col.FAIL)
        sys.exit(1)


'''
body = (hdr + pk + "\n\n" + block('rMySQLCnfTemplate = """', 'rConfig = """') + block('rConfig = """', 'rSysCtl = """')
        + block('rSysCtl = """', 'rSystemd = """') + block('rSystemd = """', 'rChoice = ') + 'rConfigPath = "/home/xc_vm/config/config.ini"\n\n'
        + block('class col:', '# Check if running as root') + run_cmd + block('def printc', 'def extract_archive')
        + block('def _safe_tar_members', 'def is_valid_zip') + secure + block('def get_system_ram_mb', 'def sanitize_password_for_sql')
        + block('def fix_ssh2_library_issue', '# Mapping: (dist_id') + open(B + '/installer_main.py').read())
open(B + '/install_selfhosted.py', 'w').write(body)
EOF
python3 -m py_compile "$B/install_selfhosted.py"
grep -qE "https?://|urlopen|r\.mariadb|ppa:" "$B/install_selfhosted.py" && { grep -nE "https?://|urlopen|r\.mariadb|ppa:" "$B/install_selfhosted.py" | grep -v "127.0.0.1\|http://{server_ip}" || true; }

# 2. Archives from the committed branch (upstream Makefile)
cd "$R"
make new >/dev/null 2>&1 || true
make lb >/tmp/v002_lb.log 2>&1
tar tzf dist/loadbalancer.tar.gz | sed 's#^\./##' | grep -v "^$" | sort > "$B/lb_manifest.txt"   # dirs (ending /) kept: empty ones must exist on the node
make main >/tmp/v002_main.log 2>&1
S="$B/stage_main"; rm -rf "$S"; mkdir -p "$S"; tar xzf dist/xc_vm.tar.gz -C "$S"

# 3. Bundled content not tracked upstream (2.7.4 downloads these)
mkdir -p "$S/bin/ffmpeg_bin" "$S/bin/install/lb"
for v in 4.0 7.1 8.0; do cp -r "$OLD/ffmpeg_bin/$v" "$S/bin/ffmpeg_bin/"; done
chmod 0755 "$S"/bin/ffmpeg_bin/*/ff*
# The open xc_fanout live-delivery daemon (built from build/xc_fanout_open, AGPL-3.0)
FO=/home/claude/build/xc_fanout_open
(cd "$FO" && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o xc_fanout .)
install -m 0755 "$FO/xc_fanout" "$S/bin/xc_fanout/xc_fanout"
"$S/bin/xc_fanout/xc_fanout" -version | awk '{print $2}' > "$S/bin/xc_fanout/OPEN"
for f in GeoLite2-City.mmdb GeoLite2-Country.mmdb GeoIP2-ISP.mmdb; do cp "$OLD/maxmind/$f" "$S/bin/maxmind/"; done
# LB needs them too: append to the manifest the installer builds loadbalancer.tar.gz from
(cd "$S" && echo bin/xc_fanout/xc_fanout && echo bin/xc_fanout/OPEN && find bin/ffmpeg_bin -type f; for f in GeoLite2-City.mmdb GeoLite2-Country.mmdb GeoIP2-ISP.mmdb; do echo "bin/maxmind/$f"; done) >> "$B/lb_manifest.txt"
cp "$B/binaries_ubuntu_24.tar.gz" "$B/runtime_packages.txt" "$S/bin/install/"
cp "$B/lb_manifest.txt" "$S/bin/install/lb/manifest.txt"
mkdir -p "$S/bin/install/modules" && cp "$B/modules/"*.tar.gz "$S/bin/install/modules/"   # bundled modules (AGPL), installed by the installer
cp lb_configs/nginx.conf lb_configs/live.conf "$S/bin/install/lb/" 2>/dev/null || cp lb_configs/nginx.conf "$S/bin/install/lb/"
# Download helpers the offline build never runs
rm -f "$S/bin/install/install_xcvm_core.sh" "$S/bin/install/update_binaries.sh"

# 4. Payload + self-extracting file
rm -rf "$B/payload"; mkdir -p "$B/payload" "$B/dist"
(cd "$S" && tar -czf "$B/payload/xc_vm.tar.gz" --owner=0 --group=0 .)
cp "$B/install_selfhosted.py" "$B/payload/install"; chmod 755 "$B/payload/install"
cp "$B/runtime_packages.txt" "$B/payload/"
cp "$R/LICENSE" "$B/payload/LICENSE"
(cd "$B/payload" && sha256sum install xc_vm.tar.gz runtime_packages.txt > SHA256SUMS)
sed "s/vXXX/$V/g; s/XC_VM self-hosted installer (Ubuntu 24.04)/XC_VM 2.7.4 self-hosted installer (Ubuntu 24.04)/" /home/claude/build/stub.sh > "$B/stub_$V.sh"
OUT="$B/dist/xc_vm-selfhosted-$V.run"
cat "$B/stub_$V.sh" > "$OUT"; (cd "$B/payload" && tar -c --owner=0 --group=0 .) >> "$OUT"; chmod 755 "$OUT"
(cd "$B/dist" && sha256sum "xc_vm-selfhosted-$V.run" > "xc_vm-selfhosted-$V.run.sha256")
ls -la "$OUT"; cat "$OUT.sha256"
