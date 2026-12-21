# Troubleshooting

Symptoms in the order you are likely to meet them.

| Symptom | Cause | Fix |
|---|---|---|
| `/sys/bus/spi/devices/` is empty, no SPI lines in `dmesg` | SPI not enabled / overlay not loaded | Install the overlay, add `dtoverlay=spi0-0cs` and `dtoverlay=morse-hc01p-nodma` to `config.txt`, reboot |
| `spi0.0: chipselect 0 already in use`, `Failed to create SPI device for ...spidev@0` | the stock `spidev@0` node claims CE0 | `fragment@1` of the overlay disables `spidev0`; remove `dtparam=spi=on` |
| `there is not valid maps for state default` | `spi0-0cs` emptied `spi0_cs_pins`, so the default pinctrl state is empty | the overlay sets `pinctrl-0 = <&spi0_pins>` explicitly (already included) |
| `fatal error: mmrc-submodule/src/core/mmrc.h: No such file or directory` | driver cloned without its git submodule | clone with `--recurse-submodules` (done by the script); delete the old `~/morse_driver` first |
| `modpost: "morse_vendor_*" undefined` | build config incomplete | build with `CONFIG_MORSE_VENDOR_COMMAND=y` (and `CONFIG_MORSE_SPI=y`) |
| `error: #warning "SPI_CONTROLLER_ENABLE_CS_GPIOD macro not defined" [-Werror=cpp]` | `-Werror` in the driver's Makefile | `sed -i 's/ -Werror//' Makefile` (done by the script) |
| `insmod: ... dot11ah/dot11ah.ko: No such file` | current driver versions build only `morse.ko` | load only `morse.ko` |
| `insmod morse.ko`: `Unknown symbol ieee80211_*` or `crc7_be` | dependencies not loaded (insmod does not resolve them) | `sudo modprobe mac80211; sudo modprobe crc7`, or use `modprobe morse` after installing the module |
| `failed to init SPI with CMD63 (ret:-71)` | CS not high during the training burst | apply `patches/0001-*.patch` |
| `morse_spi_find_data_ack failed`, `cmd53_write ... (ret:-71)` during firmware load, then `morse_firmware_prepare failed: -5` | inter-block delay too short | `spi_inter_block_delay_bytes=64` |
| Kernel trace in `morse_firmware_load` | delay value too small (seen with 32) | use 64 |
| `dma...: requested source burst length 4 exceeds supported burst length 3 - data may be lost` | RP1 DMA with the DesignWare SPI controller | use the `nodma` overlay; whether this is harmful with `delay=64` was not tested |
| `wlan1` exists but nothing works | no AP/STA configured yet | the driver only provides the interface; see "Next steps" in the README |
| No interface after a kernel update | `morse.ko` is built for one kernel | re-run `scripts/install-driver.sh` |

## Useful checks

```bash
# the SPI device and its driver binding
ls -l /sys/bus/spi/devices/ ; cat /sys/bus/spi/devices/spi0.0/modalias   # spi:mm610x-spi

# pin mux (GPIO 9-11 should be SPI0 MISO/MOSI/SCLK, a0)
pinctrl get 8-11

# loaded module parameters
grep -r . /sys/module/morse/parameters/ 2>/dev/null | head -40

# power/thermal flags (bit 0 / bit 16 = under-voltage now / has occurred)
vcgencmd get_throttled
```

## Debugging the SPI bring-up yourself

To see the raw bytes of every SPI command, temporarily add this after
`ret = morse_spi_xfer(mspi, buffer_size);` in `morse_spi_cmd()` (`spi.c`):

```c
pr_info("MORSE-DBG cmd=%u xfer=%d rx=%*ph\n", cmd, ret, (int)min(buffer_size, 64u), mspi->data);
```

A healthy CMD63 response contains `1f 00 ff`. A response such as `c0 3f` or `c0 7f`
(the right bits, shifted by two) is the chip-select problem described in the README. The driver
also polls the chip periodically, so remove the line again - it floods the kernel log.
