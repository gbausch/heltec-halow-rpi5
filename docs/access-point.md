# Access point

**Not verified on hardware yet.** `hostapd_s1g` and `morse_cli` (tag `mm6108-2.3.0`) were built in a
Debian Trixie arm64 container, and `hostapd_s1g` accepted the generated EU settings. Starting the AP
on the module and connecting a station have not been tested.

This step transmits. Read the BCF question in the [README](../README.md#status---read-this-first) first:
a wrong BCF can mean wrong RF output power.

```bash
./scripts/install-ap.sh        # asks for the WPA3 passphrase
```

The script builds both tools, writes `/etc/hostapd_s1g/halow.conf` (WPA3-SAE), tells NetworkManager to
leave the HaLow interface alone, and enables `halow-ap.service`, which sets `192.168.50.1/24` on the
interface. There is no DHCP server, routing or bridge: give a station a static address in that subnet.

## Check

```bash
sudo journalctl -u halow-ap -b                      # AP-ENABLED
iw dev wlan1 info                                   # type AP
sudo hostapd_cli_s1g -p /var/run/hostapd_s1g -i wlan1 all_sta
sudo morse_cli -i wlan1 channel                     # S1G frequency in use
```

`iw` shows the mapped 5 GHz channel (S1G channel 5 appears as channel 36). That is how the driver works.

## If it does not start

If the `wlanN` names swapped, run the script again with `IFACE=wlanN`: config and service use a fixed name.

```bash
# 5180 MHz (S1G channel 5) must not be disabled or "no IR"
iw phy "$(cat /sys/class/net/wlan1/phy80211/name)" channels
rfkill list
iw reg get
sudo dmesg | grep -i morse | tail -30
sudo systemctl stop halow-ap
sudo hostapd_s1g -dd /etc/hostapd_s1g/halow.conf    # verbose, in the foreground
```
