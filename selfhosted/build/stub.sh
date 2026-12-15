#!/bin/bash
# XC_VM self-hosted installer (Ubuntu 24.04) — single file, no third-party downloads.
# Usage: sudo bash xc_vm-selfhosted-vXXX.run [--yes] [--root-password PW] [--http-port 80] [--https-port 443] [--sysctl yes|no]
#        sudo bash xc_vm-selfhosted-vXXX.run --extract DIR   (unpack only)
# License: AGPL-3.0 (see LICENSE inside the payload). Based on XC_VM by Vateron Media.
set -u
if [ "$(id -u)" != "0" ]; then echo "Please run as root (sudo)."; exit 1; fi
SELF="$(readlink -f "$0")"
LINE=$(awk '/^__XC_VM_PAYLOAD__$/{print NR+1; exit}' "$SELF")
if [ "${1:-}" = "--extract" ]; then
  DEST="${2:-./xc_vm_installer}"; mkdir -p "$DEST"
  tail -n +"$LINE" "$SELF" | tar -x -C "$DEST" && echo "Extracted to $DEST"; exit $?
fi
FREE_KB=$(df -Pk /tmp | awk 'NR==2{print $4}')
if [ "${FREE_KB:-0}" -lt 1500000 ]; then echo "Need at least 1.5 GB free in /tmp."; exit 1; fi
if ! command -v python3 >/dev/null 2>&1; then
  apt-get update -y && DEBIAN_FRONTEND=noninteractive apt-get install -y python3 || exit 1
fi
TMP=$(mktemp -d /tmp/xc_vm_installer.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
echo "Unpacking installer..."
tail -n +"$LINE" "$SELF" | tar -x -C "$TMP" || { echo "Payload extraction failed"; exit 1; }
( cd "$TMP" && sha256sum -c --quiet SHA256SUMS ) || { echo "Payload checksum mismatch — file is corrupt."; exit 1; }
python3 "$TMP/install" "$@"
exit $?
__XC_VM_PAYLOAD__
