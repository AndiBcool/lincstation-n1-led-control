# I²C safety and bus changes

**Language / Sprache:** [English](../README.md) | [Deutsch](de/SICHERHEIT-UND-BUS.md)

**Never write to unidentified I²C devices.** An incorrect bus, address, or register can disrupt or damage hardware.

On the tested LincStation N1 the LED controller answers at `0x26` on the Intel SMBus adapter (`SMBus I801`, PCI `0000:00:1f.4`). See [hardware verification](HARDWARE-VERIFICATION.md).

- `install.sh` performs **no I²C access at all**.
- `enable-leds.sh` queries **only address `0x26`**, read-only (`i2cdetect -y -r BUS 0x26 0x26`), on every bus except graphics/monitor buses. It continues only if exactly one bus answers, shows adapter and PCI device, and stores that adapter in `/etc/lincstation-led.conf` after explicit `JA` confirmation.
- The controller repeats this read-only query of `0x26` **only on the approved adapter** once per boot and remembers the result in `/run/lincstation-led/bus`. After a write error it searches again on the next run. If none or several buses answer, nothing is written.

The approval proves **where something answers at `0x26`**, not which chip it is. The operator must establish that the expected N1 hardware is present.

Before changing anything, stop the timer:

```bash
sudo systemctl disable --now lincstation-led-control.timer
i2cdetect -l
sudo cat /etc/lincstation-led.conf
cat /run/lincstation-led/bus
```

To approve again (for example after moving the disks to different hardware):

```bash
sudo rm /etc/lincstation-led.conf
sudo bash enable-leds.sh
```

Do not blindly copy configuration files or execute unrelated `i2cset` examples.
