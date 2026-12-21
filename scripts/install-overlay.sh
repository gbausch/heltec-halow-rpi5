#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 Gerold Bausch
# Compile and install the device-tree overlay for the HT-HC01P HAT on a Raspberry Pi 5.
# Usage: VARIANT=nodma|dma ./scripts/install-overlay.sh     (default: nodma)
# Does NOT edit config.txt; it prints the lines you have to add.
set -euo pipefail

VARIANT="${VARIANT:-nodma}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
OVL_DIR=/boot/firmware/overlays

case "$VARIANT" in
  nodma) SRC="$HERE/overlays/morse-hc01p-nodma.dts"; NAME=morse-hc01p-nodma ;;
  dma)   SRC="$HERE/overlays/morse-hc01p.dts";       NAME=morse-hc01p ;;
  *) echo "VARIANT must be nodma or dma" >&2; exit 1 ;;
esac

command -v dtc >/dev/null || { echo "dtc missing: sudo apt install device-tree-compiler" >&2; exit 1; }
[ -d "$OVL_DIR" ] || { echo "$OVL_DIR not found - Raspberry Pi OS (Bookworm/Trixie) expected" >&2; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
dtc -@ -I dts -O dtb -o "$TMP/$NAME.dtbo" "$SRC"
sudo install -m 644 "$TMP/$NAME.dtbo" "$OVL_DIR/$NAME.dtbo"
echo "Installed $OVL_DIR/$NAME.dtbo"
echo
echo "Now edit /boot/firmware/config.txt:"
echo "  - remove or comment out:  dtparam=spi=on"
echo "  - add (in this order):"
echo "      [pi5]"
echo "      dtoverlay=spi0-0cs"
echo "      dtoverlay=$NAME"
echo "Then reboot."
