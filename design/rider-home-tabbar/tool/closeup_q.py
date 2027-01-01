"""Best-quality close-up: the 4 tab icons on white, 96 pt each, drawn by
Chromium at deviceScaleFactor 3. Top row not picked (#1B1C20), bottom row
picked (blue #0A84FF outline; Hem keeps today's blue house)."""
import os, subprocess, sys
sys.path.insert(0, os.path.dirname(__file__))
from mockup_tabbar import ROOT, OUT, icon, Q_CARD, Q_TIME, Q_PERSON
R = 'assets/images/rider_look/'
FILLED = 'filled' in sys.argv
ICONS = [(R + 'tab_home_outline.svg', 'Hem'), (Q_CARD, 'Betalning'), (Q_TIME, 'Aktivitet'), (Q_PERSON, 'Konto')]
def row(on):
    ink = '#0A84FF' if on else '#1B1C20'
    out = ''
    for p, n in ICONS:
        if on and 'tab_home' in p:
            p = R + 'tab_home_filled.svg'
        elif on and FILLED:
            p = p.replace('.svg', '_filled.svg')  # picked = filled blue, like Hem
        out += f'<div class="c"><div class="i">{icon(p, 96, ink)}</div><div class="l" style="color:{ink}">{n}</div></div>'
    return f'<div class="r">{out}</div>'
html = f'''<!doctype html><html><head><meta charset="utf-8"><style>
@font-face {{ font-family: Inter; src: url(file://{ROOT}/assets/fonts/inter/Inter-SemiBold.ttf); }}
body {{ margin:0; width:720px; background:#fff; font-family:Inter; padding:24px 0; }}
.r {{ display:flex; justify-content:space-around; padding:28px 20px; }}
.c {{ width:160px; text-align:center; }} .i {{ height:104px; display:flex; align-items:center; justify-content:center; }}
.l {{ font-size:18px; margin-top:10px; }} .sep {{ height:1px; background:#EEF0F4; margin:0 40px; }}
</style></head><body>{row(False)}<div class="sep"></div>{row(True)}</body></html>'''
h = os.path.join(OUT, 'closeup_q.html'); open(h, 'w').write(html)
js = f"""const {{chromium}}=require('playwright');(async()=>{{const b=await chromium.launch();const p=await b.newPage({{viewport:{{width:720,height:100}},deviceScaleFactor:3}});await p.goto('file://{h}');await p.screenshot({{path:'{OUT}/home_tab_icons_{"picked_filled" if FILLED else "best_quality"}_closeup@3x.png',fullPage:true}});await b.close();}})();"""
subprocess.run(['node', '-e', js], check=True); os.remove(h); print('ok')
