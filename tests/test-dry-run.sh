#!/usr/bin/env bash
# Führt den kompletten Controller im Probelauf aus (ohne LincStation-Hardware).
# Erwartet: alle sieben Schächte und die RGB-Zeile im Bericht, Rückgabewert 0.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
cfg=/opt/lincstation-led-web/data/rgb.json
if [[ ! -r "$cfg" ]]; then
    sudo mkdir -p "$(dirname "$cfg")"
    echo '{"mode":"loop","brightness":180,"color0":"#00ffff","color1":"#a000ff"}' | sudo tee "$cfg" >/dev/null
fi
out=$(bash controller/lincstation-led-control.sh --dry-run 2>&1); rc=$?
echo "$out"
fail=0
[[ $rc -eq 0 ]] || { echo "FAIL Rückgabewert $rc"; fail=1; }
for slot in SATA0 SATA1 NVMe0 NVMe1 NVMe2 NVMe3 NETZWERK; do
    if grep -q "^\\[$slot\\]" <<< "$out"; then echo "ok   $slot im Bericht"; else echo "FAIL $slot fehlt"; fail=1; fi
done
if grep -q '^\[RGB\]' <<< "$out"; then echo "ok   RGB im Bericht"; else echo "FAIL RGB fehlt"; fail=1; fi
if grep -q 'Fertig - Modus: --dry-run' <<< "$out"; then echo "ok   bis zum Ende gelaufen"; else echo "FAIL nicht bis zum Ende"; fail=1; fi
exit $fail
