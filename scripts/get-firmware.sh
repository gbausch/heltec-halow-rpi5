#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 Gerold Bausch
# Install the Morse Micro MM6108 firmware and your board's BCF into /lib/firmware/morse.
# Usage: ./scripts/get-firmware.sh /path/to/bcf_HC01P-V2.bin
#
# mm6108.bin is fetched from Morse Micro's firmware repository at the tag that matches
# the driver (mm6108-2.3.0). The BCF is board specific and comes from Heltec; it is NOT
# redistributed in this repository.
set -euo pipefail

TAG="${TAG:-mm6108-2.3.0}"
FW_SHA256="bc327a29093c5a9cedad0ac82687792254c57e3e0edc755c0d786438e183c100" # mm6108-2.3.0
BCF_FILE="${1:-}"

[ -n "$BCF_FILE" ] && [ -f "$BCF_FILE" ] || { echo "Usage: $0 /path/to/bcf_xxx.bin" >&2; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
git -c advice.detachedHead=false clone -q --depth 1 --branch "$TAG" https://github.com/MorseMicro/morse-firmware "$TMP/fw"

got="$(sha256sum "$TMP/fw/firmware/mm6108.bin" | cut -d' ' -f1)"
if [ "$TAG" = "mm6108-2.3.0" ] && [ "$got" != "$FW_SHA256" ]; then
  echo "mm6108.bin checksum mismatch: $got" >&2; exit 1
fi

sudo install -d -m 755 /lib/firmware/morse
sudo install -m 644 "$TMP/fw/firmware/mm6108.bin" /lib/firmware/morse/mm6108.bin
sudo install -m 644 "$BCF_FILE" "/lib/firmware/morse/$(basename "$BCF_FILE")"
ls -l /lib/firmware/morse/
