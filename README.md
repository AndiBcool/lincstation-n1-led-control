# LincStation N1 LED & RGB Control for Debian and OpenMediaVault (OMV)

[![Checks](https://github.com/AndiBcool/lincstation-n1-led-control/actions/workflows/check.yml/badge.svg)](https://github.com/AndiBcool/lincstation-n1-led-control/actions/workflows/check.yml) [![Release](https://img.shields.io/github/v/release/AndiBcool/lincstation-n1-led-control?include_prereleases&label=release)](https://github.com/AndiBcool/lincstation-n1-led-control/releases) [![License: GPL-3.0](https://img.shields.io/github/license/AndiBcool/lincstation-n1-led-control)](LICENSE) ![Tested on](https://img.shields.io/badge/tested%20on-Debian%20%2F%20OpenMediaVault-a80030)

**Switched your LincStation N1 from Unraid to Debian or OpenMediaVault and now the status LEDs blink or stay dark?** This project brings back the **drive LEDs, network LED and RGB light strip** – with NVMe SMART warnings and a small web interface.

**English** · [Deutsch](docs/de/README.de.md) · [Install](#installation--new-systems) · [Hardware safety](#read-before-installing--hardware-safety) · [Releases](https://github.com/AndiBcool/lincstation-n1-led-control/releases)

<p align="center">
  <img src="docs/images/webui.png" alt="LincStation N1 LED and RGB control web interface on Debian Linux with OpenMediaVault" width="720">
</p>

| | |
|---|---|
| 💡 **Status LEDs** | white = OK, red = fault, off = empty bay, for drives and network |
| 🌈 **RGB strip** | solid, breathing or two-colour chase, brightness, saved settings |
| 🩺 **NVMe SMART** | yellow breathing on warnings, red breathing on critical errors |
| 🖥️ **Web UI** | port 8088, password protection, live status of every bay |
| 🛡️ **Safe by default** | no I²C writes until you approve the verified bus |

> **Unofficial community project, not affiliated with LincPlus.** Developed and tested on one LincStation N1 with OpenMediaVault on Debian.

## Why this is needed

On the unit investigated for this project, drive and network LEDs were controlled through software communicating with an I²C controller, rather than automatically by BIOS. When running an operating system other than the supplied Unraid installation, the N1 may show blinking status LEDs. Behavior may vary by firmware and OS.

This project controls **seven drive/network LEDs and the RGB strip** under Linux. Ubuntu and other distributions have not been tested; the installer supports Debian/Ubuntu systems with `apt` only.

## Features

- Status LEDs: **white** = detected/OK; **red** = fault; **off** = absent; **unknown** = no state change.
- SMART monitoring for **two explicitly mapped NVMe drives**, at PCI paths `0000:05:00.0` and `0000:04:00.0` (verify on your device).
- Other NVMe/SATA bays are **not guessed**: without a verified mapping, their status stays `UNKNOWN`.
- Network carrier detection at PCI path `0000:01:00.0`.
- RGB effects: off, solid, breathing, two-color chasing; brightness and persistent settings.
- SMART warning: yellow breathing; critical NVMe condition: red breathing. Unreadable SMART data is treated as a warning.
- Web UI on port **8088**; optional password protection and password changes through the UI.
- systemd timer approximately every **30 seconds**; `/run/lincstation-led/` caches previous state to avoid redundant I²C writes.

## Read before installing — hardware safety

**I²C access is hardware-specific. Incorrect bus, address or register writes may disrupt or damage hardware. This is not a universal plug-and-play utility.** Use it only on an identified LincStation N1 with a verified controller mapping.

Read [hardware verification](docs/HARDWARE-VERIFICATION.md), [bus safety](docs/I2C-SAFETY-AND-BUS.md), [register map](docs/I2C-REGISTERS.md), and [Python/web architecture](docs/PYTHON-WEB-AND-ARCHITECTURE.md).

The tested machine's LED controller answers at device address **`0x26`** on the **Intel SMBus adapter** (`SMBus I801`, PCI `0000:00:1f.4`). The bus *number* is not fixed – it changed from `i2c-0` to another number and back after kernel updates – so the controller searches for it on every boot. Addresses `0x08` and `0x44` were also visible. The presence of `0x26` alone does **not** identify an LED controller.

## Installation — new systems

1. Download this repository as a ZIP and extract it, or clone it using Git.
2. Open a terminal in the repository directory and run:

   ```bash
   sudo bash install.sh
   ```

   The script runs `apt-get update` and installs `i2c-tools`, `smartmontools`, `jq`, `python3`, `python3-flask`, `python3-werkzeug`, `util-linux` and `pciutils`. It installs `/opt/lincstation-led-web/`, `/usr/local/sbin/lincstation-led-control.sh`, systemd units, and a restricted web account. **Only the web UI is enabled initially; no I²C writes are performed.**

3. Open `http://Lincstation:8088` (or use the device IP address). Initial credentials are stored in `/root/lincstation-led-web-password.txt` (root-only). Change the password in the UI.
4. **Only after independently verifying the I²C bus and controller**, run:

   ```bash
   sudo bash enable-leds.sh
   ```

   This script queries only address `0x26` on each I²C bus (read-only, display buses skipped), requires that exactly one bus answers, shows its adapter and PCI device, and asks for explicit confirmation (`JA`). It saves the **adapter's PCI device** to `/etc/lincstation-led.conf` and enables the LED timer. The bus number itself is looked up again on every boot.

5. Check status:

   ```bash
   systemctl status lincstation-led-web.service
   systemctl status lincstation-led-control.timer
   journalctl -u lincstation-led-control.service -n 50 --no-pager   # errors only
   sudo bash /usr/local/sbin/lincstation-led-control.sh --dry-run    # full report, no I²C writes
   ```

   The timer runs every 30 seconds, so the controller's normal report is not written to the journal; errors still are.

**Existing installations:** `install.sh` intentionally aborts when it detects an existing web or controller installation. There is no automatic migration or overwrite. Back up and migrate configuration deliberately.

To update only the controller of a running installation (settings, password and I²C approval stay as they are):

```bash
sudo install -m 755 controller/lincstation-led-control.sh /usr/local/sbin/lincstation-led-control.sh
sudo install -m 644 systemd/lincstation-led-control.service /etc/systemd/system/
sudo systemctl daemon-reload
```

The timer picks up the new version on its next run.

**Coming from v0.3.0-beta or earlier?** The approval format has changed (adapter instead of a fixed bus number). The new controller refuses the old file, so approve once more:

```bash
sudo rm /etc/lincstation-led.conf
sudo bash enable-leds.sh
```

## Persistent and temporary data

| Location | Contents |
|---|---|
| `/opt/lincstation-led-web/data/rgb.json` | Persistent RGB mode, colors, brightness |
| `/opt/lincstation-led-web/data/security.json` | Persistent authentication setting and password hash, not plaintext |
| `/etc/lincstation-led.conf` | Approved I²C adapter (PCI device) and address |
| `/run/lincstation-led/` | Temporary LED/RGB comparison cache, cleared on reboot |

The LED hardware may retain its previous state. After reboot, the first successful timer run reapplies the saved settings.

## Limitations and portability

- **Debian/OMV:** developed and tested; version differences may matter.
- **Ubuntu:** tools are generally available, but an Ubuntu N1 has not been tested.
- **Other Linux distributions:** manual installation; controller needs Bash, `smartctl`, `jq`, `i2c-tools`, `lsblk`, `flock` and systemd.
- **NVMe slot mapping:** only two PCI paths are explicitly implemented. Verify and adjust other layouts.
- **SATA LEDs:** no automatic SATA slot mapping unless hardware association is verified.
- **Web security:** Flask development server intended for a trusted LAN, **not direct internet exposure**. Without password protection, reachable clients can modify RGB settings. Restrict network access using a firewall.
- **I²C safety:** PCI path and PCI ID help identify the host adapter but do **not** prove the identity of the slave at `0x26`.

## Forgotten web password

```bash
sudo bash reset-web-password.sh
```

Asks for a new password (10–128 characters) twice and stores only its hash. Password protection is switched on, the user name stays `admin`, and the previous `security.json` is backed up first. No restart is needed.

## Uninstall

```bash
sudo bash uninstall.sh
```

Stops and disables the services installed by this project and removes their unit files. Personal settings and application files are deliberately retained.

## Repository structure

```text
controller/lincstation-led-control.sh
web/app.py
web/templates/index.html
systemd/lincstation-led-control.service
systemd/lincstation-led-control.timer
systemd/lincstation-led-web.service
docs/HARDWARE-VERIFICATION.md
docs/I2C-REGISTERS.md
docs/I2C-SAFETY-AND-BUS.md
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
LICENSE
```

## Technical identification of the I²C host

On the investigated N1 (Debian 12 / OMV, kernel 6.12) `0x26` answers on the Intel SMBus adapter `SMBus I801` at PCI `0000:00:1f.4` – **not** on the Synopsys DesignWare adapter at `0000:00:15.0` that earlier versions of this project assumed. Linux cannot read out which chip sits at `0x26`; the mapping to LED functions relies on vendor software and practical tests. See [hardware verification](docs/HARDWARE-VERIFICATION.md).

## Python, HTML and automatic installation

The complete Python application is in [`web/app.py`](web/app.py), and the HTML/CSS/JavaScript interface is in [`web/templates/index.html`](web/templates/index.html). The installer `install.sh` copies both into `/opt/lincstation-led-web/`. Python dependencies are installed through `apt`; no separate `pip` installation is needed. For details, see [Python/web architecture](docs/PYTHON-WEB-AND-ARCHITECTURE.md).

## Complete source code

The executable source files are available directly in the repository: [`web/app.py`](web/app.py), [`web/templates/index.html`](web/templates/index.html), [`controller/lincstation-led-control.sh`](controller/lincstation-led-control.sh), and the root-level installation and management scripts.

For an English overview with direct links to the source files, see the [source code reference](docs/SOURCE-CODE-REFERENCE.md). The [complete annotated source code catalog](docs/de/VOLLSTAENDIGER-QUELLCODE.md) reproduces the source files in full, but its commentary is currently in German. This catalog is documentation; edit the actual source files, not the reproduced listings.

## Related project

[LincStation S1 LCD & LED Control](https://github.com/AndiBcool/lincstation-s1-lcd-led-control) — a separate project for the **S1**. Do not interchange S1 and N1 programs or hardware instructions.

## License

This project is licensed under the **GNU General Public License v3.0 (GPL-3.0)**. See the [LICENSE](LICENSE) file for the full license text.

## Documentation in German

The German guide is available at [docs/de/README.de.md](docs/de/README.de.md); additional German technical documents are in [docs/de/](docs/de/).
