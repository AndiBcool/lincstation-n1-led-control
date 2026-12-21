#!/usr/bin/env bash
set -uo pipefail

# LincStation N1 - automatische LED-Steuerung
# Standard: Dry-Run (keine I2C-Schreibzugriffe)
# Echtbetrieb: bash /root/lincstation-led-control.sh --apply

BUS='?'   # wird im Echtbetrieb gesucht (siehe find_led_bus)
ADDR=0x26
CONFIG=/etc/lincstation-led.conf
MODE="${1:---dry-run}"

if [[ "$MODE" != "--dry-run" && "$MODE" != "--apply" ]]; then
    echo "Verwendung: $0 [--dry-run|--apply]" >&2
    exit 2
fi

for tool in smartctl jq lsblk readlink; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "FEHLER: $tool fehlt" >&2
        exit 1
    fi
done

if [[ "$MODE" == "--apply" ]]; then
    if [[ "$EUID" -ne 0 ]]; then
        echo "FEHLER: Echtbetrieb benötigt root" >&2
        exit 1
    fi
    for tool in i2cset i2cdetect; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            echo "FEHLER: $tool fehlt (Paket i2c-tools)" >&2
            exit 1
        fi
    done
fi

declare -A STATE REASON
SLOTS=(SATA0 SATA1 NVMe0 NVMe1 NVMe2 NVMe3 NETZWERK)

# Format:
# Weiss-EIN Register/Bit, Weiss-AUS Register/Bit,
# Rot-EIN Register/Bit, Rot-AUS Register/Bit,
# Weiss-Blinkregister, Rot-Blinkregister
declare -A MAP=(
    [SATA0]="A0:04:B0:04:A0:08:B0:08:52:53"
    [SATA1]="A0:10:B0:10:A0:20:B0:20:54:55"
    [NVMe0]="A1:01:B1:01:A1:02:B1:02:58:59"
    [NVMe1]="A1:04:B1:04:A1:08:B1:08:5A:5B"
    [NVMe2]="A1:10:B1:10:A1:20:B1:20:5C:5D"
    [NVMe3]="A1:40:B1:40:A1:80:B1:80:5E:5F"
    [NETZWERK]="A0:40:B0:40:A0:80:B0:80:56:57"
)

set_state() {
    STATE["$1"]="$2"
    REASON["$1"]="$3"
}

# I2C nur bei ausdruecklichem --apply ausfuehren.
write_i2c() {
    local reg="$1"
    local value="$2"

    if [[ "$MODE" == "--dry-run" ]]; then
        printf '  [TEST] i2cset -y %s %s 0x%s 0x%s\n' \
            "$BUS" "$ADDR" "$reg" "$value"
    else
        i2cset -y "$BUS" "$ADDR" "0x$reg" "0x$value" || return 1
    fi
}

# NVMe-SMART pruefen.
check_nvme() {
    local slot="$1"
    local path="$2"
    local dev json warning spare threshold used errors temp
    local smart_exit

    if [[ ! -b "$path" ]]; then
        set_state "$slot" AUS "Kein Laufwerk am PCIe-Pfad"
        return
    fi

    dev=$(readlink -f "$path")

    json=$(smartctl -j -A "$dev" 2>/dev/null)
    smart_exit=$?

    # Alle Werte mit einem einzigen jq-Aufruf lesen (läuft alle 30 s).
    local fields
    if ! fields=$(jq -er '.nvme_smart_health_information_log as $h
        | select($h != null)
        | [$h.critical_warning, $h.available_spare, $h.available_spare_threshold,
           $h.percentage_used, $h.media_errors, .temperature.current]
        | map(if . == null then "" else tostring end) | join("|")' \
        2>/dev/null <<< "$json"); then
        set_state "$slot" UNBEKANNT "SMART nicht lesbar: $dev"
        return
    fi
    IFS='|' read -r warning spare threshold used errors temp <<< "$fields"

    local value
    for value in "$warning" "$spare" "$threshold" "$used" "$errors" "$temp"; do
        if [[ ! "$value" =~ ^[0-9]+$ ]]; then
            set_state "$slot" UNBEKANNT "SMART-Daten unvollstaendig: $dev"
            return
        fi
    done

    local info="$dev: ${temp}C, Reserve ${spare}%, Verschleiss ${used}%, Fehler ${errors}, Warnung ${warning}"

    if (( warning != 0 || errors > 0 )); then
        set_state "$slot" ROT "$info"
    elif (( spare <= threshold || used >= 90 || temp >= 70 )); then
        set_state "$slot" ROT_BLINKEND "$info"
    elif (( smart_exit & 0x03 )); then
        set_state "$slot" UNBEKANNT "SMART-Befehlsfehler: $dev"
    else
        set_state "$slot" WEISS "$info"
    fi
}

# SATA- und NVMe-Bestand pruefen.
# Unbestaetigte Slot-Zuordnungen werden nicht geraten.
check_other_slots() {
    local nvme_count sata_count
    nvme_count=$(lsblk -dn -o NAME,TYPE |
        awk '$2=="disk" && $1 ~ /^nvme[0-9]+n[0-9]+$/ {n++} END {print n+0}')

    sata_count=$(lsblk -dn -o NAME,TRAN,TYPE |
        awk '$3=="disk" && $2=="sata" {n++} END {print n+0}')

    if (( nvme_count == 2 )) &&
       [[ -b /dev/disk/by-path/pci-0000:05:00.0-nvme-1 ]] &&
       [[ -b /dev/disk/by-path/pci-0000:04:00.0-nvme-1 ]]; then
        set_state NVMe2 AUS "Keine weiteren NVMe-Laufwerke erkannt"
        set_state NVMe3 AUS "Keine weiteren NVMe-Laufwerke erkannt"
    else
        set_state NVMe2 UNBEKANNT "Weitere NVMe oder unklare Zuordnung"
        set_state NVMe3 UNBEKANNT "Weitere NVMe oder unklare Zuordnung"
    fi

    if (( sata_count == 0 )); then
        set_state SATA0 AUS "Kein SATA-Laufwerk erkannt"
        set_state SATA1 AUS "Kein SATA-Laufwerk erkannt"
    else
        set_state SATA0 UNBEKANNT "SATA-Slot-Zuordnung noch offen"
        set_state SATA1 UNBEKANNT "SATA-Slot-Zuordnung noch offen"
    fi
}

# Physische Netzwerkkarte anhand der PCI-Adresse suchen.
check_network() {
    local iface device carrier net_if=""
    for iface in /sys/class/net/*; do
        device=$(readlink -f "$iface/device" 2>/dev/null || true)
        if [[ "$device" == */0000:01:00.0 ]]; then
            net_if=$(basename "$iface")
            break
        fi
    done

    if [[ -z "$net_if" || ! -r "/sys/class/net/$net_if/carrier" ]]; then
        set_state NETZWERK UNBEKANNT "Netzwerkstatus nicht lesbar"
        return
    fi

    carrier=$(cat "/sys/class/net/$net_if/carrier")

    case "$carrier" in
        1) set_state NETZWERK WEISS "$net_if verbunden" ;;
        0) set_state NETZWERK ROT "$net_if getrennt" ;;
        *) set_state NETZWERK UNBEKANNT "Unbekannter Carrier-Status" ;;
    esac
}

# LED-Zustand in I2C-Befehle umsetzen.
control_led_raw() {
    local slot="$1"
    local state="${STATE[$slot]:-UNBEKANNT}"
    local won_reg won_bit woff_reg woff_bit
    local ron_reg ron_bit roff_reg roff_bit
    local wb rb

    IFS=: read -r \
        won_reg won_bit woff_reg woff_bit \
        ron_reg ron_bit roff_reg roff_bit \
        wb rb <<< "${MAP[$slot]}"

    echo
    echo "[$slot] $state"
    echo "  ${REASON[$slot]:-Keine Information}"

    case "$state" in
        WEISS)
            write_i2c "$rb" 00 || return 1
            write_i2c "$wb" 00 || return 1
            write_i2c "$roff_reg" "$roff_bit" || return 1
            write_i2c "$won_reg" "$won_bit" || return 1
            ;;
        ROT)
            write_i2c "$wb" 00 || return 1
            write_i2c "$rb" 00 || return 1
            write_i2c "$woff_reg" "$woff_bit" || return 1
            write_i2c "$ron_reg" "$ron_bit" || return 1
            ;;
        ROT_BLINKEND)
            write_i2c "$wb" 00 || return 1
            write_i2c "$woff_reg" "$woff_bit" || return 1
            write_i2c "$ron_reg" "$ron_bit" || return 1
            write_i2c "$rb" 01 || return 1
            ;;
        AUS)
            write_i2c "$wb" 00 || return 1
            write_i2c "$rb" 00 || return 1
            write_i2c "$woff_reg" "$woff_bit" || return 1
            write_i2c "$roff_reg" "$roff_bit" || return 1
            ;;
        UNBEKANNT)
            echo "  Keine Schaltung bei unklarer Zuordnung"
            ;;
    esac
}


# LINCSTATION_RGB_EXTENSION_V1
RUNDIR=/run/lincstation-led
if [[ "$MODE" == "--dry-run" ]]; then
    RUNDIR=$(mktemp -d)
    trap 'rm -rf "$RUNDIR"' EXIT
else
    mkdir -p "$RUNDIR"
    chmod 755 "$RUNDIR"
    exec 9>"$RUNDIR/lock"
    flock -n 9 || exit 0
fi

# Die Busnummer ist nicht fest: Sie kann sich nach einem Neustart oder Kernel-Update
# ändern (z. B. wenn der Treiber i2c_i801 dazukommt). Freigegeben wird deshalb der
# I2C-Adapter (PCI-Gerät), an dem 0x26 bei enable-leds.sh geantwortet hat. Bei jedem
# Start wird darauf der Bus gesucht, auf dem 0x26 antwortet (nur lesende Abfrage).
# Es muss genau einer sein. Das Ergebnis gilt bis zum Neustart oder Schreibfehler.
I2C_PROBE_RE='^20:.*[[:space:]](26|UU)([[:space:]]|$)'

buses_on_adapter() {
    local dev b
    for dev in /sys/class/i2c-dev/i2c-*; do
        b=${dev##*/i2c-}
        [[ "$b" =~ ^[0-9]+$ && -c "/dev/i2c-$b" ]] || continue
        [[ "$(readlink -f "$dev")" == *"/$1/"* ]] && echo "$b"
    done
}

find_led_bus() {
    local pci addr b found=()
    [[ -r "$CONFIG" ]] || {
        echo "FEHLER: Busfreigabe fehlt: $CONFIG – zuerst enable-leds.sh ausführen" >&2; return 1; }
    pci=$(sed -n 's/^LED_ADAPTER_PCI=//p' "$CONFIG" | tail -1)
    addr=$(sed -n 's/^LED_ADDR=//p' "$CONFIG" | tail -1)
    [[ "$pci" =~ ^[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.[0-7]$ && "$addr" == "$ADDR" ]] || {
        echo "FEHLER: Freigabe in altem oder unbekanntem Format – $CONFIG löschen und enable-leds.sh erneut ausführen" >&2
        return 1
    }
    if [[ -s "$RUNDIR/bus" ]]; then
        b=$(cat "$RUNDIR/bus")
        if [[ "$b" =~ ^[0-9]+$ && "$(readlink -f "/sys/class/i2c-dev/i2c-$b" 2>/dev/null)" == *"/$pci/"* ]]; then
            BUS="$b"; return 0
        fi
        rm -f "$RUNDIR/bus"
    fi
    for b in $(buses_on_adapter "$pci"); do
        if grep -Eq "$I2C_PROBE_RE" <<< "$(i2cdetect -y -r "$b" 0x26 0x26 2>/dev/null)"; then
            found+=("$b")
        fi
    done
    if (( ${#found[@]} != 1 )); then
        echo "FEHLER: LED-Controller $ADDR am freigegebenen Adapter $pci nicht eindeutig gefunden (Busse: ${found[*]:-keine})" >&2
        return 1
    fi
    BUS="${found[0]}"
    printf '%s\n' "$BUS" > "$RUNDIR/bus"
}

if [[ "$MODE" == "--apply" ]]; then
    find_led_bus || exit 1
elif [[ -r /run/lincstation-led/bus ]]; then
    # Probelauf: zuletzt gefundenen Bus nur anzeigen (keine Suche, kein Schreiben).
    dry_bus=$(cat /run/lincstation-led/bus)
    [[ "$dry_bus" =~ ^[0-9]+$ ]] && BUS="$dry_bus"
fi

control_led() {
    local slot="$1" state="${STATE[$1]:-UNBEKANNT}" key
    # Kleine LEDs bei jeder SMART-Störung dauerhaft rot, niemals blinkend.
    [[ "$state" == ROT_BLINKEND ]] && state=ROT
    [[ "$state" == UNBEKANNT ]] && { control_led_raw "$slot"; return; }
    key="$RUNDIR/led-$slot"
    if [[ "$MODE" == "--apply" && -r "$key" && "$(cat "$key")" == "$state" ]]; then
        echo "[$slot] $state – unverändert, kein I2C-Schreiben"
        return 0
    fi
    local old="${STATE[$slot]}"
    STATE[$slot]="$state"
    if ! control_led_raw "$slot"; then
        rm -f "$key"
        echo "FEHLER: I2C-Schreiben bei $slot" >&2
        STATE[$slot]="$old"
        return 1
    fi
    STATE[$slot]="$old"
    # Als if-Block, damit der Probelauf nicht mit Rückgabewert 1 endet.
    if [[ "$MODE" == "--apply" ]]; then
        printf '%s\n' "$state" > "$key"
    fi
    return 0
}

rgb_control() {
    local cfg=/opt/lincstation-led-web/data/rgb.json
    local mode brightness color0 color1 severity=ok desired hash old
    local reg hex rgb i
    # Warnstufe nur aus den beiden bekannten NVMe-SMART-Ergebnissen ableiten.
    for i in NVMe0 NVMe1; do
        case "${STATE[$i]:-UNBEKANNT}" in
            ROT) severity=critical ;;
            ROT_BLINKEND|UNBEKANNT) [[ "$severity" != critical ]] && severity=warning ;;
        esac
    done
    RGB_SEVERITY="$severity"
    [[ -r "$cfg" ]] || { echo 'RGB-Konfiguration fehlt' >&2; return 1; }
    mode=$(jq -r '.mode' "$cfg")
    brightness=$(jq -r '.brightness' "$cfg")
    color0=$(jq -r '.color0' "$cfg")
    color1=$(jq -r '.color1' "$cfg")
    [[ "$mode" =~ ^(off|normal|breath|loop)$ && "$brightness" =~ ^[0-9]+$ ]] || return 1
    (( brightness <= 255 )) || return 1
    [[ "$color0" =~ ^#[0-9a-fA-F]{6}$ && "$color1" =~ ^#[0-9a-fA-F]{6}$ ]] || return 1
    if [[ "$severity" == critical ]]; then
        mode=breath; brightness=255; color0='#ff0000'; color1='#ff0000'
    elif [[ "$severity" == warning ]]; then
        mode=breath; brightness=255; color0='#ffff00'; color1='#ffff00'
    fi
    desired="$mode:$brightness:$color0:$color1"
    hash=$(printf '%s' "$desired" | sha256sum | cut -d' ' -f1)
    if [[ "$MODE" == "--apply" && -r "$RUNDIR/rgb-state" && "$(cat "$RUNDIR/rgb-state")" == "$hash" ]]; then
        echo "[RGB] $severity – unverändert, kein I2C-Schreiben"
        return 0
    fi
    echo "[RGB] $severity – Modus $mode"
    [[ "$MODE" == "--dry-run" ]] && return 0
    # Bei Aus: Helligkeit 0 und schwarze Farbe (kein unbekannter Moduswert).
    [[ "$mode" == off ]] && { mode=normal; brightness=0; color0='#000000'; color1='#000000'; }
    local modebyte=00
    [[ "$mode" == breath ]] && modebyte=01
    [[ "$mode" == loop ]] && modebyte=02
    write_i2c 91 "$(printf '%02X' "$brightness")" || { rm -f "$RUNDIR/rgb-state"; return 1; }
    for i in 0 1; do
        if (( i == 0 )); then rgb=${color0#\#}; reg=0x95; else rgb=${color1#\#}; reg=0x98; fi
        for hex in "${rgb:0:2}" "${rgb:2:2}" "${rgb:4:2}"; do
            write_i2c "$(printf '%02X' "$reg")" "${hex^^}" || { rm -f "$RUNDIR/rgb-state"; return 1; }
            ((reg++))
        done
    done
    # Hersteller: normal/breath lesen die Register 92-94, loop die 95-9A.
    rgb=${color0#\#}; reg=0x92
    for hex in "${rgb:0:2}" "${rgb:2:2}" "${rgb:4:2}"; do
        write_i2c "$(printf '%02X' "$reg")" "${hex^^}" || { rm -f "$RUNDIR/rgb-state"; return 1; }
        ((reg++))
    done
    write_i2c 90 "$modebyte" || { rm -f "$RUNDIR/rgb-state"; return 1; }
    printf '%s\n' "$hash" > "$RUNDIR/rgb-state"
}

publish_status() {
    local tmp="$RUNDIR/status.tmp.$$" slot reason
    # Eine Zeile pro Slot (Name, Zustand, Grund), ein einziger jq-Aufruf.
    for slot in "${SLOTS[@]}"; do
        reason="${REASON[$slot]:-}"
        printf '%s\t%s\t%s\n' "$slot" "${STATE[$slot]:-UNBEKANNT}" "${reason//$'\t'/ }"
    done | jq -Rn --arg severity "${RGB_SEVERITY:-unknown}" \
        '{severity:$severity, devices:([inputs | split("\t") | {(.[0]):{state:.[1],reason:.[2]}}] | add // {})}' > "$tmp" || {
        rm -f "$tmp"; return 1; }
    chmod 644 "$tmp"
    mv "$tmp" "$RUNDIR/status.json"
}

echo "=============================================="
echo " LincStation N1 - automatische LED-Steuerung"
echo " Modus: $MODE"
echo "=============================================="

check_nvme NVMe0 "/dev/disk/by-path/pci-0000:05:00.0-nvme-1"
check_nvme NVMe1 "/dev/disk/by-path/pci-0000:04:00.0-nvme-1"
check_other_slots
check_network

for slot in "${SLOTS[@]}"; do
    # Bei Schreibfehler im nächsten Lauf den Bus neu suchen.
    control_led "$slot" || { rm -f "$RUNDIR/bus"; exit 1; }
done
rgb_rc=0
rgb_control || { rgb_rc=1; rm -f "$RUNDIR/bus"; }
# Status für die Weboberfläche auch dann aktualisieren, wenn RGB scheitert.
[[ "$MODE" == "--apply" ]] && publish_status
(( rgb_rc == 0 )) || exit 1

echo
echo "=============================================="
echo " Fertig - Modus: $MODE"
echo "=============================================="
