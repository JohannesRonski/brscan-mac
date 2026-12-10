#!/bin/bash
# Removes the brscan-mac installer package and restores Brother's original
# scanner driver if the installer had moved it aside.
#
#   sudo packaging/uninstall.sh
set -euo pipefail

if [[ "$(id -u)" -ne 0 ]]; then
  echo "usage: sudo $0" >&2
  exit 2
fi

DEVICES="/Library/Image Capture/Devices"
BACKUP="/Library/Application Support/brscan-mac/backup"

pkill -x "BrScan Mac ICA" 2>/dev/null || true
rm -rf "${DEVICES}/BrScan Mac ICA.app"
rm -f /usr/local/bin/brscan-cli

if [[ -d "${BACKUP}/Brother Scanner.app" ]]; then
  mv "${BACKUP}/Brother Scanner.app" "${DEVICES}/"
  echo "Restored ${DEVICES}/Brother Scanner.app"
fi
rmdir "${BACKUP}" "/Library/Application Support/brscan-mac" 2>/dev/null || true

pkgutil --forget io.github.johannesronski.brscan-mac >/dev/null 2>&1 || true
killall icdd 2>/dev/null || true
echo "brscan-mac removed."
