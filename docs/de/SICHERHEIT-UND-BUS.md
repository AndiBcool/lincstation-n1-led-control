# I²C-Sicherheit und Buswechsel

**Sprache / Language:** [English](../I2C-SAFETY-AND-BUS.md) | **Deutsch**

**Niemals auf nicht identifizierte I²C-Geräte schreiben.** Ein falscher Bus, eine falsche Adresse oder ein falsches Register kann Hardware stören oder beschädigen.

Auf der untersuchten LincStation N1 antwortet der LED-Controller unter `0x26` am Intel-SMBus-Adapter (`SMBus I801`, PCI `0000:00:1f.4`). Siehe [Hardware-Verifikation](HARDWARE-VERIFIKATION.md).

- `install.sh` greift **gar nicht** auf I²C zu.
- `enable-leds.sh` fragt **nur die Adresse `0x26`** lesend ab (`i2cdetect -y -r BUS 0x26 0x26`), auf allen Bussen außer Grafik-/Monitorbussen. Es macht nur weiter, wenn genau ein Bus antwortet, zeigt Adapter und PCI-Gerät und speichert diesen Adapter nach ausdrücklicher Bestätigung (`JA`) in `/etc/lincstation-led.conf`.
- Der Controller wiederholt diese lesende Abfrage von `0x26` **nur am freigegebenen Adapter** einmal pro Boot und merkt sich das Ergebnis in `/run/lincstation-led/bus`. Nach einem Schreibfehler sucht er beim nächsten Lauf neu. Antwortet keiner oder mehr als ein Bus, wird nichts geschrieben.

Die Freigabe belegt, **wo unter `0x26` etwas antwortet**, nicht welcher Chip das ist. Dass die erwartete N1-Hardware vorliegt, muss der Betreiber selbst sicherstellen.

Vor jeder Änderung den Timer stoppen:

```bash
sudo systemctl disable --now lincstation-led-control.timer
i2cdetect -l
sudo cat /etc/lincstation-led.conf
cat /run/lincstation-led/bus
```

Neu freigeben (zum Beispiel nach einem Umzug auf andere Hardware):

```bash
sudo rm /etc/lincstation-led.conf
sudo bash enable-leds.sh
```

Keine Konfigurationsdateien blind kopieren und keine fremden `i2cset`-Beispiele ausführen.
