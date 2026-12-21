#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329  # Variablen/Funktionen werden von den geladenen Funktionen benutzt
# Prüft die Bussuche (find_led_bus) mit nachgebildetem sysfs und i2cdetect.
# Nachgestellt ist die getestete N1: 0x26 antwortet am Intel-SMBus (PCI 0000:00:1f.4),
# nicht am DesignWare-Adapter (0000:00:15.0); die Busnummer wechselt nach einem Neustart.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
SCRIPT=controller/lincstation-led-control.sh
fail=0
check() { if [[ "$2" == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: erwartet '$3', erhalten '$2'"; fail=1; fi; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
ADDR=0x26; CONFIG="$T/led.conf"; RUNDIR="$T/run"; I2C_PROBE_RE='^20:.*[[:space:]](26|UU)([[:space:]]|$)'
# shellcheck source=/dev/null
source <(sed -n '/^buses_on_adapter() {/,/^}/p; /^find_led_bus() {/,/^}/p' "$SCRIPT")
# Pfade für den Test umbiegen
eval "$(declare -f buses_on_adapter | sed "s#/sys/class/i2c-dev#$T/sys#g; s#-c \"/dev/i2c-\$b\"#-e \"$T/sys/i2c-\$b\"#")"
eval "$(declare -f find_led_bus | sed "s#/sys/class/i2c-dev#$T/sys#g")"

# sysfs nachbilden: $T/sys/i2c-N als Datei, readlink -f liefert den PCI-Pfad
declare -A LINK
make_sysfs() { # Paare "bus:pci"
    rm -rf "${T:?}/sys"; mkdir -p "$T/sys"; LINK=()
    local p
    for p in "$@"; do
        : > "$T/sys/i2c-${p%%:*}"
        LINK["$T/sys/i2c-${p%%:*}"]="/sys/devices/pci0000:00/${p#*:}/i2c-${p%%:*}/i2c-dev/i2c-${p%%:*}"
    done
}
readlink() { [[ -n "${LINK[$2]:-}" ]] && echo "${LINK[$2]}"; }
ANSWER=""   # Busse, auf denen 0x26 antwortet
i2cdetect() {
    local b=$3
    printf '     0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f\n00:\n10:\n'
    if [[ " $ANSWER " == *" $b "* ]]; then printf '20:                   26\n'; else printf '20:                   --\n'; fi
}
run() { BUS='?'; mkdir -p "$RUNDIR"; find_led_bus 2>"$T/err"; echo "$?:$BUS"; }

printf 'LED_ADDR=0x26\nLED_ADAPTER_PCI=0000:00:1f.4\n' > "$CONFIG"

# Boot vor dem Update: SMBus ist i2c-0
make_sysfs 0:0000:00:1f.4 1:0000:00:15.0 2:0000:00:15.2; ANSWER="0"
check "SMBus i2c-0 gefunden" "$(run)" "0:0"
check "Ergebnis zwischengespeichert" "$(cat "$RUNDIR/bus")" 0

# Neustart, Busse neu nummeriert: SMBus wird i2c-3; alter Zwischenspeicher passt nicht mehr
make_sysfs 0:0000:00:15.0 1:0000:00:15.2 3:0000:00:1f.4; ANSWER="3"
check "neue Nummer i2c-3 gefunden" "$(run)" "0:3"

# 0x26 antwortet nur auf einem anderen Adapter -> nicht schreiben
rm -f "$RUNDIR/bus"; make_sysfs 0:0000:00:15.0 1:0000:00:1f.4; ANSWER="0"
check "anderer Adapter -> Abbruch" "$(run)" "1:?"

# Controller antwortet nicht
rm -f "$RUNDIR/bus"; ANSWER=""
check "keine Antwort -> Abbruch" "$(run)" "1:?"

# Alte Freigabe (feste Busnummer, DesignWare) wird abgelehnt
printf 'LED_BUS=1\nLED_PCI=0000:00:15.0\nLED_PCI_ID=8086:4de8\n' > "$CONFIG"
check "alte Freigabe -> Abbruch" "$(run)" "1:?"
if grep -q 'enable-leds.sh erneut' "$T/err"; then echo "ok   Hinweis auf enable-leds.sh"; else echo "FAIL Hinweis fehlt"; fail=1; fi

# Keine Freigabe
rm -f "$CONFIG"
check "ohne Freigabe -> Abbruch" "$(run)" "1:?"

exit $fail
