#!/usr/bin/env bash
# Gibt die LED-Steuerung frei: sucht den LED-Controller 0x26 (nur lesend) und
# speichert den I2C-Adapter, an dem er antwortet, in /etc/lincstation-led.conf.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo 'Bitte mit sudo/root ausführen'; exit 1; }
[[ -x /usr/local/sbin/lincstation-led-control.sh ]] || { echo 'Zuerst install.sh ausführen'; exit 1; }
command -v i2cdetect >/dev/null || { echo 'i2cdetect fehlt (Paket i2c-tools)'; exit 1; }
conf=/etc/lincstation-led.conf
if [[ -e "$conf" ]] && grep -q '^LED_ADAPTER_PCI=' "$conf"; then
    echo "Bereits freigegeben ($conf). Keine automatische Überschreibung."; exit 1
fi
[[ -e "$conf" ]] && echo "Alte Freigabe in $conf gefunden; sie wird nach Bestätigung ersetzt."
modprobe i2c-dev 2>/dev/null || true

echo 'Suche den LED-Controller 0x26 (nur lesende Abfrage dieser einen Adresse,'
echo 'Grafik-/Monitorbusse werden übersprungen):'
found=()
for dev in /sys/class/i2c-dev/i2c-*; do
    b=${dev##*/i2c-}
    [[ "$b" =~ ^[0-9]+$ && -c "/dev/i2c-$b" ]] || continue
    name=$(cat "$dev/name")
    case "$name" in i915*|AUX*|nvidia*|amdgpu*|radeon*|Radeon*) continue ;; esac
    if grep -Eq '^20:.*[[:space:]](26|UU)([[:space:]]|$)' <<< "$(i2cdetect -y -r "$b" 0x26 0x26 2>/dev/null)"; then
        echo "  i2c-$b  $name  -> antwortet"; found+=("$b")
    else
        echo "  i2c-$b  $name"
    fi
done
(( ${#found[@]} == 1 )) || { echo "ABBRUCH: 0x26 antwortet auf ${#found[@]} Bussen statt auf genau einem."; exit 1; }
bus=${found[0]}
name=$(cat "/sys/class/i2c-dev/i2c-$bus/name")
path=$(readlink -f "/sys/class/i2c-dev/i2c-$bus")
pci=$(grep -oE '[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.[0-7]' <<< "$path" | tail -1)
[[ -n "$pci" ]] || { echo "ABBRUCH: Adapter hängt an keinem PCI-Gerät: $path"; exit 1; }
id="$(cat "/sys/bus/pci/devices/$pci/vendor"):$(cat "/sys/bus/pci/devices/$pci/device")"
printf '\nGefunden (nur lesend geprüft):\n  Bus: i2c-%s\n  Adapter: %s\n  PCI: %s (%s)\n  sysfs: %s\n' "$bus" "$name" "$pci" "$id" "$path"
echo 'WARNUNG: Linux kann nicht anzeigen, welches Gerät unter 0x26 sitzt – nur, dass dort etwas antwortet.'
echo 'Nur freigeben, wenn das eine LincStation N1 ist. Falsche I2C-Schreibzugriffe können andere Geräte stören.'
read -r -p 'LincStation N1 bestätigt? Tippe JA: ' answer
[[ "$answer" == JA ]] || { echo 'Ohne Freigabe beendet'; exit 1; }
tmp=$(mktemp /etc/lincstation-led.conf.XXXXXX)
printf '# Freigabe durch enable-leds.sh. Die Busnummer wird bei jedem Start neu gesucht.\nLED_ADDR=0x26\nLED_ADAPTER_PCI=%s\nLED_ADAPTER_NAME=%s\nLED_PCI_ID=%s\n# Bus bei der Freigabe: i2c-%s\n' \
    "$pci" "$name" "$id" "$bus" > "$tmp"
chmod 600 "$tmp"
mv "$tmp" "$conf"
rm -f /run/lincstation-led/bus
systemctl enable --now lincstation-led-control.timer
echo 'LED-Timer aktiviert; erste Ausführung nach ca. 30 Sekunden.'
