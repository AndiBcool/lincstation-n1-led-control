# LincStation N1 LED- und RGB-Steuerung für Debian und OpenMediaVault (OMV)

[![Checks](https://github.com/AndiBcool/lincstation-n1-led-control/actions/workflows/check.yml/badge.svg)](https://github.com/AndiBcool/lincstation-n1-led-control/actions/workflows/check.yml) [![Release](https://img.shields.io/github/v/release/AndiBcool/lincstation-n1-led-control?include_prereleases&label=release)](https://github.com/AndiBcool/lincstation-n1-led-control/releases) [![License: GPL-3.0](https://img.shields.io/github/license/AndiBcool/lincstation-n1-led-control)](../../LICENSE) ![Tested on](https://img.shields.io/badge/tested%20on-Debian%20%2F%20OpenMediaVault-a80030)

**Die LincStation N1 von Unraid auf Debian oder OpenMediaVault umgestellt, und jetzt blinken die Status-LEDs oder bleiben dunkel?** Dieses Projekt holt **Laufwerks-LEDs, Netzwerk-LED und RGB-Leiste** zurück – mit SMART-Warnungen für NVMe und einer kleinen Weboberfläche.

[English](../../README.md) · **Deutsch** · [Installation](#installation--neue-installation) · [Hardware-Sicherheit](#vor-der-installation--unbedingt-lesen) · [Releases](https://github.com/AndiBcool/lincstation-n1-led-control/releases)

<p align="center">
  <img src="../images/webui.png" alt="LincStation N1 Weboberfläche zur LED- und RGB-Steuerung unter Debian Linux und OpenMediaVault" width="720">
</p>

| | |
|---|---|
| 💡 **Status-LEDs** | Weiß = OK, Rot = Störung, Aus = leerer Schacht, für Laufwerke und Netzwerk |
| 🌈 **RGB-Leiste** | Dauerlicht, Atmen oder zweifarbiges Lauflicht, Helligkeit, gespeicherte Einstellungen |
| 🩺 **NVMe-SMART** | gelbes Atmen bei Warnungen, rotes Atmen bei kritischen Fehlern |
| 🖥️ **Weboberfläche** | Port 8088, Passwortschutz, Live-Status aller Schächte |
| 🛡️ **Sicher voreingestellt** | keine I²C-Schreibzugriffe, bevor du den geprüften Bus freigibst |

> **Inoffizielles Community-Projekt, keine Verbindung zu LincPlus.** Entwickelt und getestet an einer LincStation N1 mit OpenMediaVault auf Debian.

## Warum das nötig ist

Beim Wechsel vom mitgelieferten Unraid auf ein anderes Betriebssystem können an der **LincStation N1 von LincPlus** blinkende Status-LEDs auffallen. Bei der untersuchten N1 wurden die LEDs **nicht automatisch durch das BIOS** entsprechend Laufwerks- und Netzwerkzustand verwaltet, sondern durch eine Softwareansteuerung eines I²C-Controllers. Das Verhalten kann je nach Firmware und Betriebssystem variieren.

Das Projekt steuert **sieben Laufwerks-/Netzwerk-LEDs und den RGB-Streifen**. **Ubuntu und andere Linux-Distributionen sind nicht getestet**; das Installationsskript unterstützt ausschließlich Debian-/Ubuntu-Systeme mit `apt`. Die Hardwarezuordnung muss vor der Aktivierung der LED-Steuerung überprüft werden.

## Funktionen

- Status-LEDs: Weiß = erkannt/OK, Rot = Störung, Aus = nicht vorhanden, Unbekannt = keine Umschaltung.
- SMART-Auswertung für **zwei fest zugeordnete NVMe-Laufwerke**, PCI-Pfade `0000:05:00.0` und `0000:04:00.0` (vor Ort verifizieren).
- Andere NVMe-/SATA-Steckplätze werden **nicht geraten**: Wenn ihre Zuordnung nicht eindeutig ist, bleibt ihr Status `UNBEKANNT`.
- Netzwerk-Carrier-Prüfung für PCI `0000:01:00.0`.
- RGB: Aus, Dauerlicht, Atmen, zwei Farben im Lauflicht, Helligkeit, gespeicherte Einstellungen.
- SMART-Warnung: gelbes Atmen; kritische NVMe-Meldung: rotes Atmen. Unlesbare SMART-Werte werden als Warnung behandelt.
- Weboberfläche auf Port **8088**, Passwortschutz optional, Passwort über UI änderbar.
- systemd-Timer alle ca. **30 Sekunden**; RAM-Zwischenspeicher unter `/run/lincstation-led/` vermeidet wiederholte identische I²C-Schreibzugriffe.

## Vor der Installation – unbedingt lesen

**I²C-Zugriffe sind hardwareabhängig und können bei falschem Bus, falscher Adresse oder falschem Register Schäden oder Fehlfunktionen auslösen.** Kein allgemeines Plug-and-Play-Tool. Lies [Hardware-Nachweis](HARDWARE-VERIFIKATION.md), [Bus-Sicherheit](SICHERHEIT-UND-BUS.md), [Register](I2C-REGISTER.md) und [Python/Web-Architektur](PYTHON-WEB-UND-ARCHITEKTUR.md). Das Programm darf nur auf einer identifizierten LincStation N1 mit überprüfter Controllerzuordnung verwendet werden.

Der LED-Controller der untersuchten Maschine antwortet unter **Adresse `0x26` am Intel-SMBus-Adapter** (`SMBus I801`, PCI `0000:00:1f.4`). Die Bus*nummer* ist nicht fest – sie hat sich nach Kernel-Updates geändert –, deshalb sucht der Controller sie bei jedem Start neu. Weitere Geräte `0x08` und `0x44` waren sichtbar. `0x26` allein beweist nicht, dass das gefundene Gerät der LED-Controller ist.

## Installation – neue Installation

1. Repository als ZIP herunterladen und entpacken oder mit `git clone` beziehen.
2. Ins Repository wechseln und als root installieren:

   ```bash
   sudo bash install.sh
   ```

   Das Skript führt `apt-get update` aus und installiert `i2c-tools`, `smartmontools`, `jq`, `python3`, `python3-flask`, `python3-werkzeug`, `util-linux` und `pciutils`. Es richtet `/opt/lincstation-led-web/`, `/usr/local/sbin/lincstation-led-control.sh`, die systemd-Units und einen eingeschränkten Web-Benutzer ein. Es aktiviert **nur die Weboberfläche**. Es schreibt **noch nichts** an I²C.

3. Weboberfläche: `http://Lincstation:8088` (ggf. IP-Adresse statt Hostname). Einmalige Zugangsdaten stehen in `/root/lincstation-led-web-password.txt` (nur root). Passwort im Web ändern.
4. **Nur nach unabhängiger Überprüfung des I²C-Busses und des Controllers**:

   ```bash
   sudo bash enable-leds.sh
   ```

   Das Skript fragt auf jedem I²C-Bus nur die Adresse `0x26` ab (nur lesend, Grafik-/Monitorbusse ausgenommen), verlangt, dass genau ein Bus antwortet, zeigt dessen Adapter und PCI-Gerät und fragt nach ausdrücklicher Bestätigung (`JA`). Es speichert das **PCI-Gerät des Adapters** in `/etc/lincstation-led.conf` und aktiviert den LED-Timer. Die Busnummer selbst wird bei jedem Start neu ermittelt.

5. Status prüfen:

   ```bash
   systemctl status lincstation-led-web.service
   systemctl status lincstation-led-control.timer
   journalctl -u lincstation-led-control.service -n 50 --no-pager   # nur Fehler
   sudo bash /usr/local/sbin/lincstation-led-control.sh --dry-run    # vollständiger Bericht, ohne I²C-Schreiben
   ```

   Der Timer läuft alle 30 Sekunden. Der normale Bericht des Controllers landet deshalb nicht im Journal, Fehler weiterhin schon.

**Bestehende Installationen:** `install.sh` bricht absichtlich ab, wenn eine bestehende Web- oder Controller-Installation erkannt wird. Keine automatische Migration oder Überschreibung deiner funktionierenden LincStation. Erst Backup und bewusste Übernahme der Konfiguration.

Nur den Controller einer laufenden Installation aktualisieren (Einstellungen, Passwort und I²C-Freigabe bleiben erhalten):

```bash
sudo install -m 755 controller/lincstation-led-control.sh /usr/local/sbin/lincstation-led-control.sh
sudo install -m 644 systemd/lincstation-led-control.service /etc/systemd/system/
sudo systemctl daemon-reload
```

Der Timer verwendet die neue Fassung beim nächsten Lauf.

**Update von v0.3.0-beta oder älter?** Das Format der Freigabe hat sich geändert (Adapter statt fester Busnummer). Der neue Controller lehnt die alte Datei ab, daher einmal neu freigeben:

```bash
sudo rm /etc/lincstation-led.conf
sudo bash enable-leds.sh
```

## Was bleibt gespeichert?

| Ort | Inhalt |
|---|---|
| `/opt/lincstation-led-web/data/rgb.json` | Gewählter RGB-Modus, Farben und Helligkeit (dauerhaft) |
| `/opt/lincstation-led-web/data/security.json` | Passwortschutz und Passwort-Hash (dauerhaft, kein Klartext) |
| `/etc/lincstation-led.conf` | Freigegebener I²C-Adapter (PCI-Gerät) und Adresse (dauerhaft) |
| `/run/lincstation-led/` | Temporärer LED-/RGB-Zustandsvergleich (nach Neustart weg) |

Die LED-Hardware kann ihren letzten Zustand behalten. Nach Neustart setzt der erste erfolgreiche Timerlauf die gespeicherten Einstellungen erneut.

## Grenzen und Portabilität

- **Debian/OMV:** Entwickelt und getestet; versionsabhängige Abweichungen möglich.
- **Ubuntu:** Linux-Tools sind grundsätzlich verfügbar, aber noch nicht auf einem Ubuntu-N1 getestet.
- **Andere Linux-Systeme:** Controller-Skript benötigt Bash, `smartctl`, `jq`, `i2c-tools`, `lsblk`, `flock`, `systemd`; Installation dort manuell.
- **NVMe-Slotzuordnung:** Aktuell nur zwei PCI-Pfade explizit implementiert. Andere Belegungen müssen geprüft und angepasst werden.
- **SATA-LEDs:** Bei vorhandenen SATA-Datenträgern keine automatische Slotzuordnung, solange nicht verifiziert.
- **Web:** Flask-Entwicklungsserver für ein vertrauenswürdiges Heimnetz, nicht für eine direkte Internetfreigabe. Bei deaktiviertem Passwortschutz können Geräte im erreichbaren Netz RGB-Einstellungen ändern. Zugriff über Firewall einschränken.
- **Bus-Schutz:** PCI-Pfad und PCI-ID bieten eine stärkere Host-Adapter-Prüfung, beweisen aber nicht die Identität des Slave-Geräts `0x26`. Siehe Sicherheitsdokument.

## Web-Passwort vergessen

```bash
sudo bash reset-web-password.sh
```

Fragt zweimal nach einem neuen Passwort (10–128 Zeichen) und speichert nur dessen Hash. Der Passwortschutz wird dabei eingeschaltet, der Benutzername bleibt `admin`, und die bisherige `security.json` wird vorher gesichert. Ein Neustart ist nicht nötig.

## Deinstallation

```bash
sudo bash uninstall.sh
```

Stoppt/deaktiviert die von diesem Paket eingerichteten Dienste und entfernt deren Unit-Dateien. Persönliche Einstellungen und Programmdateien werden absichtlich nicht gelöscht.

## Aufbau

```text
controller/lincstation-led-control.sh
web/app.py
web/templates/index.html
systemd/lincstation-led-control.service
systemd/lincstation-led-control.timer
systemd/lincstation-led-web.service
docs/I2C-REGISTERS.md
docs/I2C-SAFETY-AND-BUS.md
docs/HARDWARE-VERIFICATION.md
docs/PYTHON-WEB-AND-ARCHITECTURE.md
docs/SOURCE-CODE-REFERENCE.md
docs/de/README.de.md
docs/de/I2C-REGISTER.md
docs/de/SICHERHEIT-UND-BUS.md
docs/de/HARDWARE-VERIFIKATION.md
docs/de/PYTHON-WEB-UND-ARCHITEKTUR.md
docs/de/VOLLSTAENDIGER-QUELLCODE.md
docs/images/webui.png
install.sh
enable-leds.sh
reset-web-password.sh
uninstall.sh
```

## Lizenz

Das Projekt steht unter der **GNU General Public License Version 3 (GPL-3.0)**. Der vollständige Lizenztext befindet sich in der [`LICENSE`](../../LICENSE)-Datei des Repositories. Die Rechte an allen eingebundenen Bestandteilen müssen bei einer Veröffentlichung beachtet werden.

## Technischer Nachweis des I²C-Adapters

Auf der untersuchten N1 (Debian 12 / OMV, Kernel 6.12) antwortet `0x26` am Intel-SMBus-Adapter `SMBus I801` an PCI `0000:00:1f.4` – **nicht** am Synopsys-DesignWare-Adapter an `0000:00:15.0`, den frühere Versionen dieses Projekts angenommen haben. Welcher Chip unter `0x26` sitzt, kann Linux nicht auslesen; die Zuordnung zu den LED-Funktionen beruht auf Herstellersoftware und Funktionstests. Siehe [Hardware-Verifikation](HARDWARE-VERIFIKATION.md).

## Python, HTML und automatische Installation

Die komplette Python-Anwendung liegt in `web/app.py`, die HTML/CSS/JavaScript-Oberfläche in `web/templates/index.html`. Beide werden von `install.sh` automatisch nach `/opt/lincstation-led-web/` kopiert. Python-Abhängigkeiten werden über `apt` installiert; es ist keine separate `pip`-Installation nötig. Weitere Einzelheiten: [Python/Web/Architektur](PYTHON-WEB-UND-ARCHITEKTUR.md).

## Vollständiger Quellcode zum Nachlesen

Alle Python-, HTML-/CSS-/JavaScript- und Bash-Quelldateien sind im [vollständigen Quellcode-Katalog](VOLLSTAENDIGER-QUELLCODE.md) abgedruckt. Die ausführbaren Originaldateien liegen in `web/`, `controller/` und im Projektverzeichnis. Die Architektur wird in [`docs/PYTHON-WEB-UND-ARCHITEKTUR.md`](PYTHON-WEB-UND-ARCHITEKTUR.md) erläutert.

## Weiteres Projekt

[LincStation S1 LCD & LED Control](https://github.com/AndiBcool/lincstation-s1-lcd-led-control) – separates Projekt für die **S1**. Programme und Hardwareanleitungen der N1 und S1 nicht austauschen.
