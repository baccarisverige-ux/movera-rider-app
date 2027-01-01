"""Close-up of the 4 tab icons (Hem, Betalning, Aktivitet, Konto), large,
unpicked (top row) and picked (bottom row). Before = today's files, after =
the new Betalning and Konto. Drawn by Chromium at 3x."""
import os, subprocess, sys
sys.path.insert(0, os.path.dirname(__file__))
from mockup_tabbar import ROOT, OUT, icon, V2_CARD, V2_PERSON, V3_CARD, V3_PERSON
V = sys.argv[1] if len(sys.argv) > 1 else 'v2'
R = 'assets/images/rider_look/'
SETS = {
    'Före': [R + 'tab_home_outline.svg', 'assets/icons/nav_card_outline.svg', R + 'tab_clock_line.svg', R + 'tab_person_line.svg'],
    'Efter': [R + 'tab_home_outline.svg', V3_CARD if V == 'v3' else V2_CARD, R + 'tab_clock_line.svg', V3_PERSON if V == 'v3' else V2_PERSON],
}
NAMES = ['Hem', 'Betalning', 'Aktivitet', 'Konto']
TODAY_ON = {R + 'tab_home_outline.svg': R + 'tab_home_filled.svg',
            'assets/icons/nav_card_outline.svg': 'assets/icons/nav_card_filled.svg',
            R + 'tab_person_line.svg': R + 'tab_person_filled.svg'}
def cell(p, on, before):
    ink = '#0A84FF' if on else '#1B1C20'
    # picked: Hem is always today's blue house; before = today's picked files
    if on and (before or 'tab_home' in p):
        p = TODAY_ON.get(p, p)
    s = icon(p, 96 * (0.95 if 'clock' in p else 1), ink)
    s = s.replace('#35383F', ink)
    if on:
        s = s.replace('#1B1C20', '#0A84FF').replace('#000000', '#0A84FF')
    return f'<div class="c"><div class="i">{s}</div><div class="l" style="color:{ink}">{{}}</div></div>'
rows = ''
for title, files in SETS.items():
    for on in (False, True):
        rows += f'<div class="r"><div class="t">{title}<br><span>{"vald" if on else "ej vald"}</span></div>'
        rows += ''.join(cell(p, on, title == 'Före').format(n) for p, n in zip(files, NAMES)) + '</div>'
html = f'''<!doctype html><html><head><meta charset="utf-8"><style>
@font-face {{ font-family: Inter; src: url(file://{ROOT}/assets/fonts/inter/Inter-SemiBold.ttf); }}
body {{ margin:0; width:860px; background:#EEF0F4; font-family:Inter; }}
.r {{ display:flex; align-items:center; background:#fff; margin:16px; border-radius:18px; padding:18px 10px; }}
.t {{ width:150px; font-size:22px; color:#1B1C20; padding-left:14px; }} .t span {{ font-size:15px; color:#777; }}
.c {{ width:160px; text-align:center; }} .i {{ height:110px; display:flex; align-items:center; justify-content:center; }}
.l {{ font-size:17px; margin-top:6px; }}
</style></head><body>{rows}</body></html>'''
h = os.path.join(OUT, 'closeup.html'); open(h, 'w').write(html)
js = f"""const {{chromium}}=require('playwright');(async()=>{{const b=await chromium.launch();const p=await b.newPage({{viewport:{{width:860,height:100}},deviceScaleFactor:2}});await p.goto('file://{h}');await p.screenshot({{path:'{OUT}/home_tab_icons_closeup{"_personal" if V == "v3" else ""}.png',fullPage:true}});await b.close();}})();"""
subprocess.run(['node', '-e', js], check=True); os.remove(h); print('ok')
