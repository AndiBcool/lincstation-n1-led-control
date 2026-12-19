#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329  # Variablen/Funktionen werden von den geladenen Funktionen benutzt
# Prüft SMART-Auswertung und Statusdatei des Controllers ohne Hardware.
# Die Funktionen werden direkt aus controller/lincstation-led-control.sh geladen.
set -uo pipefail  # wie im Controller
cd "$(dirname "$0")/.." || exit 1
SCRIPT=controller/lincstation-led-control.sh
fail=0
check() { if [[ "$2" == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: erwartet '$3', erhalten '$2'"; fail=1; fi; }

declare -A STATE REASON
SLOTS=(SATA0 SATA1 NVMe0 NVMe1 NVMe2 NVMe3 NETZWERK)
# shellcheck source=/dev/null
source <(sed -n '/^set_state() {/,/^}/p; /^check_nvme() {/,/^}/p; /^publish_status() {/,/^}/p' "$SCRIPT")

DISK=$(find /dev -maxdepth 1 -type b \( -name 'loop*' -o -name 'sd*' -o -name 'nvme*' -o -name 'vd*' \) -print -quit)
[[ -n "$DISK" ]] || { echo "kein Blockgerät für den Test"; exit 1; }

SMART_JSON=""; SMART_RC=0
smartctl() { printf '%s' "$SMART_JSON"; return "$SMART_RC"; }

healthy='{"nvme_smart_health_information_log":{"critical_warning":0,"available_spare":100,"available_spare_threshold":10,"percentage_used":0,"media_errors":0},"temperature":{"current":35}}'
SMART_JSON=$healthy; check_nvme NVMe0 "$DISK"
check "gesund -> WEISS" "${STATE[NVMe0]}" WEISS
check "Grundtext" "${REASON[NVMe0]#*: }" "35C, Reserve 100%, Verschleiss 0%, Fehler 0, Warnung 0"

SMART_JSON=${healthy/\"media_errors\":0/\"media_errors\":3}; check_nvme NVMe0 "$DISK"
check "Medienfehler -> ROT" "${STATE[NVMe0]}" ROT

SMART_JSON=${healthy/\"percentage_used\":0/\"percentage_used\":95}; check_nvme NVMe0 "$DISK"
check "Verschleiss -> ROT_BLINKEND" "${STATE[NVMe0]}" ROT_BLINKEND

SMART_JSON=${healthy/\"current\":35/\"current\":null}; check_nvme NVMe0 "$DISK"
check "fehlender Wert -> UNBEKANNT" "${STATE[NVMe0]}" UNBEKANNT

SMART_JSON='{"device":{}}'; check_nvme NVMe0 "$DISK"
check "kein SMART-Log -> UNBEKANNT" "${STATE[NVMe0]}" UNBEKANNT

SMART_JSON='kein json'; check_nvme NVMe0 "$DISK"
check "ungueltiges JSON -> UNBEKANNT" "${STATE[NVMe0]}" UNBEKANNT

SMART_JSON=$healthy; SMART_RC=2; check_nvme NVMe0 "$DISK"; SMART_RC=0
check "smartctl-Geraetefehler -> UNBEKANNT" "${STATE[NVMe0]}" UNBEKANNT

check_nvme NVMe1 /dev/gibt-es-nicht
check "kein Laufwerk -> AUS" "${STATE[NVMe1]}" AUS

RUNDIR=$(mktemp -d); RGB_SEVERITY=warning
STATE=(); REASON=()
STATE[NETZWERK]=WEISS; REASON[NETZWERK]=$'enp1s0\tverbunden'
publish_status
check "Status: Warnstufe" "$(jq -r .severity "$RUNDIR/status.json")" warning
check "Status: 7 Slots" "$(jq '.devices|length' "$RUNDIR/status.json")" 7
check "Status: Zustand" "$(jq -r .devices.NETZWERK.state "$RUNDIR/status.json")" WEISS
check "Status: Tab im Grund" "$(jq -r .devices.NETZWERK.reason "$RUNDIR/status.json")" "enp1s0 verbunden"
check "Status: Standardwert" "$(jq -r .devices.SATA0.state "$RUNDIR/status.json")" UNBEKANNT
rm -rf "$RUNDIR"
exit $fail
