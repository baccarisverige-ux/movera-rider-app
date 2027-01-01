"""Rider home with the sheet pulled UP (expanded), Today vs New.
Layout traced 1:1 from the real app's golden test/rider_look/goldens/home_full_sv.png
(402x874 pt): cards, picture, texts and rows at the golden's places, drawn
crisp at 3x with the app's own assets and Swedish words (app_sv.arb). The
golden hides texts with test boxes, so the two recent addresses are SAMPLE
addresses. The pieces the live screenshot has are taken from it: the menu
pill, the search box and the tab bar (Today: owner/live_home_2027-01-01.jpg;
New: the chosen box and icons from tool/live_edit.py). New = all chosen
changes: white box + very light 3D + Senare frame, reference size (the box is
20 px shorter, so what is under it moves up 20 px), same-size icons, bottom
fade. Straight sheet corners do not show here: the expanded sheet fills the
screen."""
import os, subprocess, sys, numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
sys.path.insert(0, os.path.dirname(__file__))
import live_edit as L
ROOT, D, OUT = L.ROOT, L.D, L.OUT
A = 'file://' + ROOT + '/assets'
R = A + '/images/rider_look/'


# Owner: "clean the colors also here when the sheet is up". Card looks:
CARDS = {
    'now': ('#F8F8FB', 'border:1px solid #EFF0F3;'),
    # A: white + the search box's very light 3D (hairline 4.5 %, shadow 2 px
    # down / blur 5 px at 3x = .67 pt / sigma 1.67 pt, 5 %)
    'A': ('#FFFFFF', 'border:0;box-shadow:0 0 0 .5px rgba(0,0,0,.045),0 .67px 3.3px rgba(0,0,0,.05);'),
    # B: flat white, only a thin fine line
    'B': ('#FFFFFF', 'border:.5px solid #E3E4E8;'),
    # C: today's greys made lighter, no shadow
    'C': ('#FBFBFD', 'border:1px solid #F4F5F7;'),
}


def content(shift, look='now'):
    fill, edge = CARDS[look]
    def y(v):
        return v + shift
    row = lambda top, title, sub, last: f'''
<img src="{R}clock_line.svg" style="position:absolute;left:37px;top:{top + 4}px;width:23px;height:23px">
<div class="rt" style="top:{top - 1}px">{title}</div><div class="rs" style="top:{top + 17}px">{sub}</div>
<svg style="position:absolute;left:353px;top:{top + 10}px" width="9" height="12" viewBox="0 0 9 12"><path d="M2 1.5l4.5 4.5L2 10.5" fill="none" stroke="#1B1C20" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/></svg>'''
    return f'''<!doctype html><html><head><meta charset="utf-8"><style>
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-Regular.ttf); font-weight: 400; }}
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-SemiBold.ttf); font-weight: 600; }}
@font-face {{ font-family: Inter; src: url({A}/fonts/inter/Inter-Bold.ttf); font-weight: 700; }}
* {{ margin:0; box-sizing:border-box; }}
body {{ width:402px; height:874px; position:relative; background:#fff; font-family:Inter; color:#1B1C20; -webkit-font-smoothing:antialiased; }}
.card {{ position:absolute; left:20px; width:362px; background:{fill}; {edge} border-radius:10px; }}
.pt {{ position:absolute; font-weight:600; font-size:11.5px; }} .ps {{ position:absolute; font-size:8.25px; color:#878B94; }}
.rt {{ position:absolute; left:80px; font-weight:600; font-size:13.5px; letter-spacing:-.1px; }}
.rs {{ position:absolute; left:80px; font-size:11px; color:#676C77; }}
.status {{ position:absolute; top:22px; font-weight:600; font-size:17px; letter-spacing:-.3px; }}
</style></head><body>
<div class="status" style="left:43px">21:16</div>
<div class="status" style="left:308px;font-size:15px;top:24px">5G</div>
<svg style="position:absolute;left:280px;top:26px" width="22" height="13"><rect x="0" y="8" width="3.5" height="5" rx="1" fill="#1B1C20"/><rect x="5.5" y="5.5" width="3.5" height="7.5" rx="1" fill="#1B1C20"/><rect x="11" y="3" width="3.5" height="10" rx="1" fill="#C7C7CC"/><rect x="16.5" y="0" width="3.5" height="13" rx="1" fill="#C7C7CC"/></svg>
<svg style="position:absolute;left:337px;top:25px" width="30" height="14"><rect x=".6" y=".6" width="25" height="12.8" rx="4" fill="none" stroke="#1B1C20" stroke-opacity=".4" stroke-width="1.2"/><rect x="2.5" y="2.5" width="15" height="9" rx="2.2" fill="#1B1C20"/><rect x="27" y="4.5" width="1.8" height="5" rx=".9" fill="#1B1C20" fill-opacity=".4"/></svg>
<div class="card" style="top:{y(191)}px;height:48px"></div>
<img src="{R}tab_home_outline.svg" style="position:absolute;left:26.4px;top:{y(204.9)}px;width:19.2px;height:19.2px;filter:brightness(0)">
<div class="pt" style="left:53px;top:{y(199)}px">Hem</div><div class="ps" style="left:53px;top:{y(218)}px">Lägg till</div>
<img src="{R}work_line.svg" style="position:absolute;left:150.8px;top:{y(205.3)}px;width:18.4px;height:18.4px">
<div class="pt" style="left:177px;top:{y(199)}px">Jobb</div><div class="ps" style="left:177px;top:{y(218)}px">Lägg till</div>
<svg style="position:absolute;left:276px;top:{y(205)}px" width="18" height="18" viewBox="0 0 24 24"><g fill="none" stroke="#15161A" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="10"/><path d="M12 7.5v9M7.5 12h9"/></g></svg>
<div class="pt" style="left:301px;top:{y(199)}px">Lägg till</div><div class="ps" style="left:301px;top:{y(218)}px">Ny plats</div>
<div class="card" style="top:{y(249)}px;height:219px"></div>
<div style="position:absolute;left:27px;top:{y(263)}px;width:348px;height:70px;border-radius:10px;overflow:hidden;background:{fill}">
<div style="width:100%;height:100%;background:url({A}/images/advance_booking_driver.webp) center 40%/cover;mix-blend-mode:multiply"></div></div>
<div style="position:absolute;left:20px;width:362px;top:{y(343)}px;text-align:center;font-weight:700;font-size:15.5px;letter-spacing:-.2px">Planera i förväg. Res i tid.</div>
<div style="position:absolute;left:56px;width:290px;top:{y(368)}px;text-align:center;font-size:11px;line-height:16.5px;color:#676C77">Boka din resa i förväg så hjälper vi dig att ordna en förare till den tid du väljer.</div>
<div style="position:absolute;left:33px;top:{y(413)}px;width:336px;height:41px;border-radius:20.5px;background:#324758;color:#fff;font-weight:700;font-size:12.5px;display:flex;align-items:center;justify-content:center">Boka en resa i förväg</div>
<div style="position:absolute;left:20px;top:{y(477)}px;font-weight:700;font-size:16px;letter-spacing:-.2px">Senaste adresser</div>
<div class="card" style="top:{y(503)}px;height:116px"></div>
<div style="position:absolute;left:79px;right:21px;top:{y(560.5)}px;height:1px;background:#E8EAEF"></div>
{row(y(516), 'Centralstationen', 'Centralplan 15, 111 20 Stockholm', False)}
{row(y(574), 'Arlanda flygplats', 'Stockholm', True)}
</body></html>'''


def render(shift, path, look='now'):
    h = os.path.join(OUT, '_up.html'); open(h, 'w').write(content(shift, look))
    js = ("const {chromium}=require('playwright');(async()=>{const b=await chromium.launch();"
          "const p=await b.newPage({viewport:{width:402,height:874},deviceScaleFactor:3});"
          "await p.goto('file://%s');await p.waitForTimeout(300);await p.screenshot({path:'%s'});await b.close();})();") % (h, path)
    subprocess.run(['node', '-e', js], check=True); os.remove(h)
    return Image.open(path).convert('RGB')


def paste_pill(im, src):
    x0, y0, x1, y1 = 874, 161, 1155, 300
    pill = src.crop((x0, y0, x1, y1))
    m = Image.new('L', pill.size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, pill.width - 1, pill.height - 1], pill.height / 2, fill=255)
    sh = Image.new('L', im.size, 0)
    ImageDraw.Draw(sh).rounded_rectangle([x0, y0 + 6, x1, y1 + 6], (y1 - y0) / 2, fill=255)
    sh = np.asarray(sh.filter(ImageFilter.GaussianBlur(12))).astype(float)[..., None] / 255
    a = np.asarray(im).astype(float) * (1 - sh * .14)
    im = Image.fromarray(a.round().astype(np.uint8))
    im.paste(pill, (x0, y0), m)
    return im


def compose(base, box_src, cap_src, box_rows):
    im = base.copy()
    y0, y1 = box_rows  # rows of the box (+ its shadow) in the source
    top_live = 2060
    band = box_src.crop((0, y0, 1206, y1))
    im.paste(band, (0, 354 - (top_live - y0)))
    im.paste(cap_src.crop((0, 2272, 1206, 2622)), (0, 2272))
    return im


if __name__ == '__main__':
    live = Image.open(L.SRC).convert('RGB')
    L.render_icons()
    b = L.base()
    new_src = L.resized(L.senare_frame(L.recolour(b, (255, 255, 255), '3dlight')))
    for f in os.listdir(L.TMP):
        os.remove(os.path.join(L.TMP, f))
    os.rmdir(L.TMP)
    today = render(0, os.path.join(OUT, '_t.png'))
    new = render(-20 / 3, os.path.join(OUT, '_n.png'))
    os.remove(os.path.join(OUT, '_t.png')); os.remove(os.path.join(OUT, '_n.png'))
    today = paste_pill(compose(today, live, live, (2045, 2272)), live)
    new = paste_pill(compose(new, new_src, new_src, (2045, 2252)), live)
    new = L.bottom_fade(new)
    shots = [('I dag (uppdraget)', today), ('Nytt (uppdraget)', new)]
    if 'clean' in sys.argv:
        # the search box as wide as the cards (20-382 pt = 60-1146 px)
        L.NEW_BOX = (60, 2060, 1146, 2228)
        os.makedirs(L.TMP, exist_ok=True)
        L.render_icons()
        narrow = L.resized(L.senare_frame(L.recolour(L.base(), (255, 255, 255), '3dlight')))
        for f in os.listdir(L.TMP):
            os.remove(os.path.join(L.TMP, f))
        os.rmdir(L.TMP)
        names = {'A': '1  Vita kort, lätt 3D', 'B': '2  Vita kort, tunn linje', 'C': '3  Ljusare grå kort'}
        shots = [('I dag', today), ('Nytt nu', new)]
        for look in 'ABC':
            im = render(-20 / 3, os.path.join(OUT, '_l.png'), look); os.remove(os.path.join(OUT, '_l.png'))
            im = L.bottom_fade(paste_pill(compose(im, narrow, narrow, (2045, 2252)), live))
            shots.append((names[look], im))
    for i, (lab, im) in enumerate(shots):
        im.save(os.path.join(OUT, f'live_up{"_clean" if "clean" in sys.argv else ""}_{i}_1206x2622.png'))
    font = ImageFont.truetype(os.path.join(ROOT, 'assets/fonts/inter/Inter-SemiBold.ttf'), 40)
    w, h, pad, head = 804, 1748, 60, 110
    n = len(shots)
    c = Image.new('RGB', (w * n + pad * (n + 1), h + head + pad), '#EEF0F4')
    dr = ImageDraw.Draw(c)
    for i, (lab, im) in enumerate(shots):
        x = pad + i * (w + pad)
        dr.text((x, 40), lab, fill='#1B1C20', font=font)
        mask = Image.new('L', (w, h), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], 90, fill=255)
        c.paste(im.resize((w, h), Image.LANCZOS), (x, head), mask)
    c.save(os.path.join(OUT, 'live_sheet_up_clean_cards.png' if 'clean' in sys.argv else 'live_sheet_up_today_vs_new.png'))
    print('ok')
