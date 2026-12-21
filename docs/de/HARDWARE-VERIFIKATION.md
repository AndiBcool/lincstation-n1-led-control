# Hardware-Verifikation: LincStation N1 (untersuchtes Gerät)

**Sprache / Language:** [English](../HARDWARE-VERIFICATION.md) | **Deutsch**

## Wo sitzt der LED-Controller?

Auf der untersuchten N1 (Debian 12 / OpenMediaVault, Kernel 6.12) antwortet der LED-/RGB-Controller unter der I²C-Adresse `0x26` am **Intel-SMBus-Adapter**:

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

`0x26` ist eine **I²C-Geräteadresse**, keine PCI-ID. Welcher Chip dort sitzt, kann Linux nicht auslesen – es zeigt nur, *dass* dort etwas antwortet. Die Zuordnung zu den LED-Funktionen ist ein **Funktionsnachweis** aus Herstellersoftware und praktischen Tests an diesem Gerät.

## Korrektur: frühere Versionen nahmen den falschen Adapter an

Bis v0.3.0-beta ging dieses Projekt davon aus, dass der Controller am Synopsys-DesignWare-Adapter an PCI `0000:00:15.0` (`8086:4de8`) hängt, und speicherte eine feste Busnummer. Auf der untersuchten N1 war das falsch: Nach einem Kernel-Update änderten sich die Busnummern, der DesignWare-Adapter wurde zu `i2c-1`, und dort antwortete `0x26` nicht. Die LED-Steuerung blieb stehen – sicher, aber ohne sichtbaren Hinweis.

## Warum die Busnummer bei jedem Start gesucht wird

Busnummern hängen davon ab, in welcher Reihenfolge Treiber geladen werden (etwa wenn `i2c_i801` dazukommt). Seit v0.4.0 speichert die Freigabe das **PCI-Gerät des Adapters** statt einer Nummer. Bei jedem Start fragt der Controller auf den Bussen dieses Adapters nur die Adresse `0x26` ab (nur lesend) und macht nur weiter, wenn **genau einer** antwortet. Antwortet keiner oder mehrere, wird nichts geschrieben.

## Prüfungen ohne Schreiben

```bash
i2cdetect -l                                   # Adapter auflisten, keine Abfrage
for b in /sys/class/i2c-dev/i2c-*; do echo "$b -> $(readlink -f "$b")"; done
sudo i2cdetect -y -r 0 0x26 0x26               # nur 0x26 auf Bus 0 lesend abfragen
sudo cat /etc/lincstation-led.conf
cat /run/lincstation-led/bus                   # in diesem Boot gefundener Bus
```

`i2cdetect -y` ohne Adressbereich fragt alle Adressen ab und ist nicht in jedem Fall risikofrei. Niemals mit unbekannten Registern per `i2cset` experimentieren.

**Grenze:** Andere Hardware- oder Firmwarestände sind möglich. Die Freigabe hält nur fest, wo `0x26` auf deinem Gerät geantwortet hat; dass es eine LincStation N1 ist, musst du selbst bestätigen.
