"""Owner: "all the icons the same size". The 4 tab icons (not picked) side by
side, 96 pt each, at 3x on white. Thin grey box = the 24 box; thin blue
dashed box = 19 of 24, the size every icon's larger side now fills."""
import os, subprocess, sys
sys.path.insert(0, os.path.dirname(__file__))
from mockup_tabbar import ROOT, OUT, icon, EQ_ALL
NAMES = ['Hem', 'Betalning', 'Aktivitet', 'Konto']
Z = 120  # pt for the 24 box
g = Z * 19 / 24
cells = ''.join(
    f'<div class="c"><div class="b"><div class="g"></div>{icon(p, Z, "#1B1C20")}</div><div class="l">{n}</div></div>'
    for p, n in zip(EQ_ALL, NAMES))
html = f'''<!doctype html><html><head><meta charset="utf-8"><style>
@font-face {{ font-family: Inter; src: url(file://{ROOT}/assets/fonts/inter/Inter-SemiBold.ttf); }}
body {{ margin:0; width:780px; background:#fff; font-family:Inter; padding:36px 0 28px; }}
.r {{ display:flex; justify-content:space-around; }} .c {{ text-align:center; }}
.b {{ position:relative; width:{Z}px; height:{Z}px; outline:0.5px solid #C9CCD3; }}
.b svg {{ position:absolute; left:0; top:0; }}
.g {{ position:absolute; left:{(Z-g)/2}px; top:{(Z-g)/2}px; width:{g}px; height:{g}px; box-sizing:border-box; border:0.6px dashed #0A84FF; }}
.l {{ font-size:18px; color:#1B1C20; margin-top:14px; }}
.n {{ font-size:14px; color:#8E8E93; text-align:center; margin-top:26px; }}
</style></head><body><div class="r">{cells}</div>
<div class="n">Grå ruta = 24 x 24. Blå streckad = 19 x 19: varje ikons största sida fyller den. Samma linje 1.5.</div></body></html>'''
h = os.path.join(OUT, 'closeup_eq.html'); open(h, 'w').write(html)
js = f"""const {{chromium}}=require('playwright');(async()=>{{const b=await chromium.launch();const p=await b.newPage({{viewport:{{width:780,height:100}},deviceScaleFactor:3}});await p.goto('file://{h}');await p.screenshot({{path:'{OUT}/home_tab_icons_same_size_closeup@3x.png',fullPage:true}});await b.close();}})();"""
subprocess.run(['node', '-e', js], check=True); os.remove(h); print('ok')
