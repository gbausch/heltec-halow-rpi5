#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 Gerold Bausch
# Build, patch and install the Morse Micro out-of-tree driver (morse.ko) for the running kernel.
# Usage: [BCF=bcf_HC01P-V2.bin] [COUNTRY=DE] [DELAY=64] ./scripts/install-driver.sh
#
# Re-run this script after every kernel update: the module is only valid for the kernel
# it was built against.
set -euo pipefail

TAG="${TAG:-mm6108-2.3.0}"
BCF="${BCF:-bcf_HC01P-V2.bin}"
COUNTRY="${COUNTRY:-DE}"
DELAY="${DELAY:-64}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${SRC:-$HOME/morse_driver}"
KDIR="/lib/modules/$(uname -r)/build"

[ -d "$KDIR" ] || { echo "No kernel headers for $(uname -r) at $KDIR." >&2
                    echo "Stock Pi OS kernel: sudo apt install linux-headers-rpi-2712" >&2; exit 1; }
for t in git make gcc bc; do command -v "$t" >/dev/null || { echo "missing: $t (sudo apt install git build-essential bc)" >&2; exit 1; }; done
[ ! -e "$SRC" ] || { echo "$SRC already exists - move it away or set SRC=..." >&2; exit 1; }

# The rate control code (mmrc-submodule) is a git submodule and is needed for the build.
git -c advice.detachedHead=false clone -q --depth 1 --branch "$TAG" \
  --recurse-submodules --shallow-submodules https://github.com/MorseMicro/morse_driver "$SRC"
cd "$SRC"
git apply "$HERE"/patches/0001-*.patch
# -Werror turns a harmless "#warning SPI_CONTROLLER_ENABLE_CS_GPIOD" into a build error.
sed -i 's/ -Werror//' Makefile

make KERNEL_SRC="$KDIR" \
  CONFIG_WLAN_VENDOR_MORSE=m CONFIG_MORSE_SPI=y \
  CONFIG_MORSE_USER_ACCESS=y CONFIG_MORSE_VENDOR_COMMAND=y -j"$(nproc)"

sudo install -D -m 644 morse.ko "/lib/modules/$(uname -r)/updates/morse.ko"
sudo depmod -a

echo "options morse bcf=$BCF country=$COUNTRY spi_inter_block_delay_bytes=$DELAY" \
  | sudo tee /etc/modprobe.d/morse.conf
echo morse | sudo tee /etc/modules-load.d/morse.conf

echo
echo "Done. Reboot, then check:  ip -br link   (a second wlanN appears)  and  sudo dmesg | grep -i morse"
