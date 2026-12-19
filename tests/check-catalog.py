"""Prüft, ob docs/de/VOLLSTAENDIGER-QUELLCODE.md die aktuellen Quelldateien enthält."""
import re, sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
doc = (root / 'docs/de/VOLLSTAENDIGER-QUELLCODE.md').read_text(encoding='utf-8').replace('\r\n', '\n')
blocks = {b.strip() for b in re.findall(r'```\w+\n(.*?)\n```', doc, re.S)}
files = ['web/app.py', 'web/templates/index.html', 'controller/lincstation-led-control.sh',
         'install.sh', 'enable-leds.sh', 'reset-web-password.sh', 'uninstall.sh']
stale = [f for f in files if (root / f).read_text(encoding='utf-8').replace('\r\n', '\n').strip() not in blocks]
for f in stale:
    print(f'Katalog veraltet: {f}')
sys.exit(1 if stale else 0)
