# Heltec HT-HC01P (Morse Micro MM6108) on a Raspberry Pi 5

Getting a Wi-Fi HaLow (802.11ah) module on the **Heltec HT-HC01P Raspberry Pi HAT** to come up on a
**Raspberry Pi 5** running Raspberry Pi OS **Debian 13 (Trixie)** with a **6.18** kernel, using
Morse Micro's out-of-tree `morse_driver` over SPI.

Heltec's quick start only lists Raspberry Pi 1-4 and ships images, not a recipe for current
kernels. On the Pi 5 the stock driver does not work out of the box. This repository contains
what it took: a device-tree overlay, a small driver patch, module parameters and a step-by-step
guide.

## Status - read this first

Verified on **one** setup:

| | |
|---|---|
| Board | Raspberry Pi 5 |
| OS | Raspberry Pi OS, Debian 13 (Trixie), 64-bit |
| Kernel | `6.18.68-v8-16k+` (installed with `rpi-update`) and the stock apt kernel `6.18.65+rpt-rpi-2712` (driver builds, `wlan1` appears after reboot) |
| Module | Heltec HT-HC01P **V2**, EU variant (863-870 MHz), on the HT-HC01P Raspberry Pi HAT |
| Driver / firmware | Morse `morse_driver` and `morse-firmware`, tag `mm6108-2.3.0` |

What works on that setup:

- SPI link to the MM6108 (chip ID `0x0406` is read), firmware and BCF are loaded and the chip boots
- a second Wi-Fi interface (`wlan1`) is registered by `morse.ko`
- the same after a reboot, with the module loaded automatically

What is **not** verified yet - please report your results:

- connecting a station to the access point, station mode (`wpa_supplicant_s1g`), radio range, throughput,
  TX power and regulatory behaviour
- other kernel versions, 4k-page kernels
- the HT-HC01P V1 (902-928 MHz) and other BCFs
- SPI clocks above 5 MHz, and values of `spi_inter_block_delay_bytes` between 33 and 63
- the DMA overlay variant `morse-hc01p` (only the PIO variant `morse-hc01p-nodma` was verified)
- a BCF question: Heltec's product page for the V2 recommends `bcf_mf08551.bin`, while the file that
  worked here (and the one third-party guides name for the V2) is `bcf_HC01P-V2.bin`. Wrong BCFs
  can mean wrong RF output power. Check with Heltec before transmitting at full power.

## Hardware and wiring

The HAT plugs onto the 40-pin header. Pin assignment, taken from Heltec's *HT-HC01P Raspberry Pi
reference design* schematic:

| Signal | Pi GPIO | Device-tree property |
|---|---|---|
| SPI CLK / MOSI / MISO | 11 / 10 / 9 (SPI0) | `spi0_pins` |
| SPI CS | 8 (CE0) | `cs-gpios` (GPIO chip select) |
| RESET_N | 5 | `reset-gpios` |
| SPI_INT | 25 | `spi-irq-gpios` |
| WAKE | 3 | `power-gpios`, entry 0 |
| BUSY | 7 | `power-gpios`, entry 1 |

Do not use the pin table of the *debug board* (INT=GPIO5, RST=GPIO17, BUSY=GPIO24, WAKE=GPIO23);
it does not apply to the HAT.

## Quick start

All commands run on the Pi. Read the scripts before you run them.

**0. Prerequisites**

```bash
sudo apt install git build-essential bc device-tree-compiler
# kernel headers matching `uname -r` must exist in /lib/modules/$(uname -r)/build
# stock Pi OS kernel:   sudo apt install linux-headers-rpi-2712
```

**1. Device-tree overlay**

```bash
./scripts/install-overlay.sh          # VARIANT=nodma (default, verified) or VARIANT=dma
```

Then edit `/boot/firmware/config.txt` as the script prints it
(see [`config/config.txt.snippet`](config/config.txt.snippet)):

- remove or comment out `dtparam=spi=on`
- add `dtoverlay=spi0-0cs` **before** `dtoverlay=morse-hc01p-nodma`

**2. Firmware and board configuration file (BCF)**

Two files go into `/lib/firmware/morse/`:

- `mm6108.bin` - the MM6108 firmware. `scripts/get-firmware.sh` fetches it from Morse Micro's
  repository (tag `mm6108-2.3.0`, checksum-verified). For offline use, an unmodified copy is also in
  [`bin/mm6108.bin`](bin) (SHA-256 `bc327a29093c5a9cedad0ac82687792254c57e3e0edc755c0d786438e183c100`),
  together with Morse Micro's licence ([`bin/LICENSE-Morse-Micro-SLA.txt`](bin/LICENSE-Morse-Micro-SLA.txt)):
  `sudo install -D -m 644 bin/mm6108.bin /lib/firmware/morse/mm6108.bin`.
  The firmware version must match the driver version (both `mm6108-2.3.0`).
- the board configuration file (BCF) for your module. It is board specific and comes from Heltec.
  For the HT-HC01P **V2** an unmodified copy is included as [`bin/bcf_HC01P-V2.bin`](bin)
  (SHA-256 `cfff9880cae774b60c18cea88ed9d763b6c9d1e06f4a81fa8d1c2936d0a1c161`). Alternatively download it from
  Heltec: <https://resource.heltec.cn/download/HT-HC01P_V2/BCF/driver_1_15_3/bcf_HC01P-V2.bin>
  or from Heltec's wiki page <https://wiki.heltec.org/docs/devices/wifi-halow/hc01p/>, which also lists a BCF
  for the V1 module. For a V1 module use the V1 file, not this one. Heltec's page does not offer `mm6108.bin`.

```bash
./scripts/get-firmware.sh bin/bcf_HC01P-V2.bin
```

**3. Driver**

```bash
BCF=bcf_HC01P-V2.bin COUNTRY=DE ./scripts/install-driver.sh
sudo reboot
```

The script clones `morse_driver` at the matching tag, applies
[`patches/0001-*.patch`](patches), builds `morse.ko` for the running kernel, installs it and writes
`/etc/modprobe.d/morse.conf` and `/etc/modules-load.d/morse.conf`.
**Re-run it after every kernel update.**

**4. Check**

```bash
lsmod | grep morse
ip -br link                 # a second wlanN (the HaLow interface) appears
iw dev                      # the HaLow phy has no channel yet; txpower 0 dBm is normal
sudo dmesg | grep -i morse | tail -30
```

The onboard Broadcom Wi-Fi is also `wlan0`/`wlanN`. The HaLow interface is the one that belongs to the
`morse_spi` device (for example `readlink -f /sys/class/net/wlan1/device`). phy numbers can change between
boots - use interface names.

## Why these changes are needed

Three independent problems on a Pi 5 with a 6.18 kernel:

1. **Device tree.** SPI0 on the RP1 uses a GPIO chip select here. The stock `spidev` node for
   CE0 must be disabled, and `spi0-0cs` empties the CS pin group, so the overlay muxes only
   CLK/MOSI/MISO explicitly. See [`overlays/`](overlays).

2. **Chip-select polarity during the SPI training burst** (`patches/`). To switch the MM6108 into SPI
   mode, the driver sends 18 bytes of `0xFF` **with CS high**. It does this by setting `SPI_CS_HIGH`.
   In the Raspberry Pi 6.18 kernel, `spi_toggle_csgpiod()` ignores `SPI_CS_HIGH` for chip selects that
   are GPIOs, but the controller is still enabled. The burst therefore runs with CS low, and the chip
   answers CMD63 with a 2-bit-shifted R1 byte. Symptom: `failed to init SPI with CMD63 (ret:-71)`.
   The result is identical at 500 kHz and at 10 MHz, which rules out clock timing. Morse's own kernel
   patch (macro `SPI_CONTROLLER_ENABLE_CS_GPIOD`) fixes this in the kernel, but it is not in the
   stock kernel. The patch flips the GPIO descriptor's polarity around the burst instead.

3. **Inter-block delay** (`spi_inter_block_delay_bytes=64`). During the firmware upload the driver
   looks for the data-acknowledge token of each 512-byte block at a fixed position, computed from the
   chip's timing and the SPI clock. At 5 MHz on the Pi 5 that gap is too short. Symptom:
   `morse_spi_find_data_ack failed` and `cmd53_write ... (ret:-71)` near the end of the upload,
   after which every register access fails. `64` works, `32` does not.
   This is a workaround found empirically, not a documented value.

More symptoms and fixes: [`docs/troubleshooting.md`](docs/troubleshooting.md).

## Access point

`./scripts/install-ap.sh` builds Morse's `hostapd_s1g` and `morse_cli` and sets up a WPA3 access point,
see [`docs/access-point.md`](docs/access-point.md). The AP starts; connecting a station is not verified yet.

## Next steps (not covered yet)

Station operation needs `wpa_supplicant_s1g` from `MorseMicro/hostap` (same tag). DHCP, routing and
bridging for the access point are not set up. Contributions welcome.
