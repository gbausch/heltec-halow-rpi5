#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 Gerold Bausch
# Build Morse Micro's hostapd_s1g and morse_cli and run the HaLow interface as an access point.
# Usage: [SSID=halow] [CHANNEL=5] [ADDR=192.168.50.1/24] [IFACE=wlanN] ./scripts/install-ap.sh
# The WPA3 passphrase is asked for interactively (or taken from HALOW_PSK).
#
# Run install-driver.sh first. Channels for the EU are 1, 3, 5, 7, 9 (1 MHz wide, 863.5-867.5 MHz).
set -euo pipefail

TAG="${TAG:-mm6108-2.3.0}"
SSID="${SSID:-halow}"
CHANNEL="${CHANNEL:-5}"
ADDR="${ADDR:-192.168.50.1/24}"
SRC="${SRC:-$HOME/halow-src}"
CONF=/etc/hostapd_s1g/halow.conf

die() { echo "$*" >&2; exit 1; }
is_halow() { [[ "$(readlink -f "/sys/class/net/$1/device/driver")" == *morse* ]]; }

case "$CHANNEL" in 1|3|5|7|9) ;; *) die "CHANNEL must be 1, 3, 5, 7 or 9" ;; esac

if [ -z "${IFACE:-}" ]; then
  for path in /sys/class/net/*; do
    if is_halow "${path##*/}"; then IFACE="${path##*/}"; break; fi
  done
fi
[ -n "${IFACE:-}" ] && is_halow "$IFACE" || die "No HaLow interface found. Is morse.ko loaded (install-driver.sh, reboot)?"

# hostapd validates the channel against this country, the driver uses its module parameter: they must match.
LOADED="$(cat /sys/module/morse/parameters/country)"
COUNTRY="${COUNTRY:-$LOADED}"
[ "$COUNTRY" = "$LOADED" ] || die "morse.ko runs with country=$LOADED. Change /etc/modprobe.d/morse.conf and reboot first."

if [ -z "${HALOW_PSK:-}" ]; then
  read -rsp "WPA3 passphrase for '$SSID' (min. 8 characters): " HALOW_PSK; echo
fi
[ "${#HALOW_PSK}" -ge 8 ] || die "Passphrase too short."

sudo apt-get install -y git build-essential pkg-config libnl-3-dev libnl-genl-3-dev \
  libnl-route-3-dev libssl-dev libusb-1.0-0-dev

mkdir -p "$SRC"
for repo in hostap morse_cli; do
  [ -d "$SRC/$repo" ] || git -c advice.detachedHead=false clone -q --depth 1 --branch "$TAG" \
    "https://github.com/MorseMicro/$repo" "$SRC/$repo"
done

cd "$SRC/hostap/hostapd"
cp defconfig .config
# -Werror fails on an unused variable with Trixie's gcc 14.
sed -i 's/ -Werror//' Makefile
make -j"$(nproc)"
sudo install -m 755 hostapd_s1g hostapd_cli_s1g /usr/local/sbin/

make -C "$SRC/morse_cli" -j"$(nproc)"
sudo install -m 755 "$SRC/morse_cli/morse_cli" /usr/local/bin/

sudo install -d -m 755 /etc/hostapd_s1g
sudo install -m 600 /dev/null "$CONF"
sudo tee "$CONF" >/dev/null <<EOF
interface=$IFACE
driver=nl80211
ctrl_interface=/var/run/hostapd_s1g
ssid=$SSID
country_code=$COUNTRY
hw_mode=a
ieee80211ah=1
op_class=66
channel=$CHANNEL
s1g_prim_chwidth=0
s1g_prim_1mhz_chan_index=0
s1g_capab=[SHORT-GI-ALL]
beacon_int=100
dtim_period=1
wmm_enabled=1
wpa=2
wpa_key_mgmt=SAE
rsn_pairwise=CCMP
ieee80211w=2
sae_password=$HALOW_PSK
EOF

# Keep NetworkManager away from the HaLow interface.
if [ -d /etc/NetworkManager ]; then
  sudo install -d /etc/NetworkManager/conf.d
  printf '[keyfile]\nunmanaged-devices=interface-name:%s\n' "$IFACE" \
    | sudo tee /etc/NetworkManager/conf.d/90-halow.conf >/dev/null
  if systemctl is-active --quiet NetworkManager; then
    sudo systemctl reload NetworkManager
    sudo nmcli device set "$IFACE" managed no
  fi
fi

# The driver check stops the AP from starting on the onboard Wi-Fi if the wlanN names swap.
sudo tee /etc/systemd/system/halow-ap.service >/dev/null <<EOF
[Unit]
Description=Wi-Fi HaLow access point
BindsTo=sys-subsystem-net-devices-$IFACE.device
After=sys-subsystem-net-devices-$IFACE.device NetworkManager.service

[Service]
ExecStartPre=/bin/sh -c 'readlink -f /sys/class/net/$IFACE/device/driver | grep -q morse'
# Pi OS can leave Wi-Fi soft blocked; unblock the HaLow radio only.
ExecStartPre=/bin/sh -c 'echo 0 | tee /sys/class/net/$IFACE/phy80211/rfkill*/soft'
ExecStartPre=ip addr replace $ADDR dev $IFACE
ExecStart=/usr/local/sbin/hostapd_s1g $CONF
Restart=on-failure
RestartSec=5

[Install]
# Start when the interface appears: the firmware upload can make that late.
WantedBy=sys-subsystem-net-devices-$IFACE.device
EOF
sudo systemctl daemon-reload
sudo systemctl reenable halow-ap
sudo systemctl restart halow-ap

echo
echo "Done. Check:  sudo journalctl -u halow-ap -b  (look for AP-ENABLED)  and  iw dev $IFACE info"
