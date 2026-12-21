# Hardware verification: LincStation N1 (tested unit)

**Language / Sprache:** [English](../README.md) | [Deutsch](de/HARDWARE-VERIFIKATION.md)

## Where is the LED controller?

On the tested N1 (Debian 12 / OpenMediaVault, kernel 6.12) the LED/RGB controller answers at I²C slave address `0x26` on the **Intel SMBus adapter**:

```text
i2cdetect -l
i2c-0   smbus   SMBus I801 adapter at efa0        SMBus adapter
i2c-1   i2c     Synopsys DesignWare I2C adapter   I2C adapter
...
readlink -f /sys/class/i2c-dev/i2c-0
/sys/devices/pci0000:00/0000:00:1f.4/i2c-0/i2c-dev/i2c-0
i2cdetect -y -r 0 0x26 0x26
20:                   26
i2cdetect -y -r 1 0x26 0x26
20:                   --
```

`0x26` is an **I²C slave address**, not a PCI ID. Linux cannot read out which chip sits there – it only shows that *something* answers. The mapping to LED functions is **functional evidence** from vendor software and practical tests on this unit.

## Correction: earlier versions assumed the wrong adapter

Up to v0.3.0-beta this project assumed the controller was on the Synopsys DesignWare adapter at PCI `0000:00:15.0` (`8086:4de8`) and stored a fixed bus number. On the tested N1 that was wrong: after a kernel update the bus numbers changed, the DesignWare adapter became `i2c-1`, and `0x26` did not answer there. The LED control stopped, safely but silently.

## Why the bus number is searched on every boot

Bus numbers depend on the order in which drivers load (for example when `i2c_i801` is added). Since v0.4.0 the approval stores the **adapter's PCI device** instead of a number. On every boot the controller queries only address `0x26` (read-only) on the buses of that adapter and continues only if **exactly one** answers. If none or several answer, nothing is written.

## Checks without writing

```bash
i2cdetect -l                                   # list adapters, no probing
for b in /sys/class/i2c-dev/i2c-*; do echo "$b -> $(readlink -f "$b")"; done
sudo i2cdetect -y -r 0 0x26 0x26               # read-only query of 0x26 on bus 0
sudo cat /etc/lincstation-led.conf
cat /run/lincstation-led/bus                   # bus found in this boot
```

`i2cdetect -y` without an address range probes every address and is not universally risk-free. Never experiment with unknown registers using `i2cset`.

**Limit:** Other hardware or firmware revisions are possible. The approval only records where `0x26` answered on your unit; you must confirm yourself that it is a LincStation N1.
