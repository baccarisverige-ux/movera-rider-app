"""Mockups made by EDITING the owner's live screenshot
(owner/live_home_2027-01-01.jpg, 1206x2622 = 402x874 pt at 3x), so only the
asked change differs. Base edits (all panels):
  - sheet top corners made straight (corner squares painted sheet white);
  - Betalning, Aktivitet, Konto icons swapped for the same-size q icons of
    a7af6ef9 (icons/eq/*.svg), larger side = 57 px = Hem's height today
    (Hem is picked and stays exactly as in the screenshot).
Search box variants recolour only the box: each pixel is read as a mix of
the box grey, the dark ink (text, icons) and white (Senare, the sheet), and
only the grey part is changed, so text, "Senare" and edges stay as in the
screenshot."""
import os, subprocess, numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '../../..'))
D = os.path.join(ROOT, 'design/rider-home-tabbar')
SRC = os.path.join(D, 'owner/live_home_2027-01-01.jpg')
OUT = os.path.join(D, 'mockup')
TMP = os.path.join(OUT, '_tmp'); os.makedirs(TMP, exist_ok=True)

SHEET_TOP, CORNER = 1992, 72
BOX = (57, 2060, 1148, 2248)          # x0, y0, x1, y1 (exclusive)
BOX_R = 27                            # 9 pt
GREY = np.array([238, 238, 240.])
CAP = np.array([253, 253, 253.])
ICONS = {  # old bbox (for erasing) and centre for the new icon
    'card': ((461, 2329, 533, 2384), (496.5, 2356)),
    'time': ((677, 2320, 750, 2391), (709.0, 2356)),
    'person': ((889, 2320, 957, 2393), (922.5, 2356)),
}
SIZE = 57  # px, larger side of every icon (= Hem today)


def render_icons():
    box = SIZE * 24 / 19
    html = '<html><body style="margin:0;background:transparent">'
    for n in ICONS:
        s = open(os.path.join(D, f'icons/eq/eq_{n}.svg')).read().replace('currentColor', '#1B1C20')
        s = s.replace('<svg ', f'<svg width="{box}" height="{box}" style="display:block" ', 1)
        html += f'<div id="{n}" style="width:{box}px;height:{box}px">{s}</div>'
    h = os.path.join(TMP, 'icons.html'); open(h, 'w').write(html + '</body></html>')
    js = ("const {chromium}=require('playwright');(async()=>{const b=await chromium.launch();"
          "const p=await b.newPage({deviceScaleFactor:1});await p.goto('file://%s');"
          "for(const n of %r){await p.locator('#'+n).screenshot({path:'%s/'+n+'.png',omitBackground:true});}"
          "await b.close();})();") % (h, list(ICONS), TMP)
    subprocess.run(['node', '-e', js], check=True)


def base():
    im = Image.open(SRC).convert('RGB')
    d = ImageDraw.Draw(im)
    # straight sheet corners
    d.rectangle([0, SHEET_TOP, CORNER, SHEET_TOP + CORNER], fill=(255, 255, 255))
    d.rectangle([im.width - 1 - CORNER, SHEET_TOP, im.width - 1, SHEET_TOP + CORNER], fill=(255, 255, 255))
    # same-size icons
    for n, (bb, (cx, cy)) in ICONS.items():
        d.rectangle(bb, fill=tuple(int(v) for v in CAP))
        ic = Image.open(os.path.join(TMP, f'{n}.png')).convert('RGBA')
        im.paste(ic, (round(cx - ic.width / 2), round(cy - ic.height / 2)), ic)
    return im


def box_mask(size, grow=0):
    k = 4
    x0, y0, x1, y1 = BOX
    m = Image.new('L', (size[0] * k, size[1] * k), 0)
    ImageDraw.Draw(m).rounded_rectangle([(x0 - grow) * k, (y0 - grow) * k, (x1 + grow) * k - 1, (y1 + grow) * k - 1],
                                        (BOX_R + grow) * k, fill=255)
    return m.resize(size, Image.LANCZOS)


def recolour(im, new, edge=None):
    a = np.asarray(im).astype(float)
    x0, y0, x1, y1 = BOX
    sub = a[y0:y1, x0:x1]
    L = sub.mean(axis=2); Lg = GREY.mean(); Li = 30.0
    ink = np.clip((Lg - L) / (Lg - Li), 0, 1)
    white = np.clip((L - Lg) / (255 - Lg), 0, 1)
    f = ((1 - ink) * (1 - white))[..., None]
    a[y0:y1, x0:x1] = sub + f * (np.array(new, float) - GREY)
    if edge:
        # replace today's soft shadow around the box with the variant's edge
        m = np.asarray(box_mask(im.size)).astype(float)[..., None] / 255
        # fade today's box shadow out: full clean up to 12 px from the box,
        # none beyond ~24 px (so the handle and the tab bar stay untouched)
        w = box_mask(im.size, 12).filter(ImageFilter.GaussianBlur(5))
        w = np.asarray(w).astype(float)[..., None] / 255
        around = a * (1 - w) + 255 * w
        if edge in ('3d', '3dlight'):
            # owner picked 1, "make the 3D very light": smaller, fainter raise
            dy, blur, so, ho = (4, 9, .13, .09) if edge == '3d' else (2, 5, .05, .045)
            sh = Image.new('L', im.size, 0)
            ImageDraw.Draw(sh).rounded_rectangle([x0, y0 + dy, x1 - 1, y1 + dy - 1], BOX_R, fill=255)
            sh = np.asarray(sh.filter(ImageFilter.GaussianBlur(blur))).astype(float)[..., None] / 255
            hair = np.asarray(box_mask(im.size, 1.5)).astype(float)[..., None] / 255
            around = around * (1 - sh * so) * (1 - hair * ho)
        a = a * m + around * (1 - m)
        if edge == 'line':
            ring = (np.asarray(box_mask(im.size)).astype(float) - np.asarray(box_mask(im.size, -3)).astype(float)) / 255
            ring = np.clip(ring, 0, 1)[..., None]
            a = a * (1 - ring) + np.array([222, 224, 230.]) * ring
    return Image.fromarray(np.clip(a, 0, 255).round().astype(np.uint8))


SENARE = (868, 2099, 1108, 2210)       # the white "Senare" chip, measured
SENARE_R = 20


def rr_mask(size, rect, r, grow=0):
    k = 4
    x0, y0, x1, y1 = rect
    m = Image.new('L', (size[0] * k, size[1] * k), 0)
    ImageDraw.Draw(m).rounded_rectangle([(x0 - grow) * k, (y0 - grow) * k, (x1 + grow) * k - 1, (y1 + grow) * k - 1],
                                        (r + grow) * k, fill=255)
    return np.asarray(m.resize(size, Image.LANCZOS)).astype(float)[..., None] / 255


def senare_frame(im):
    # owner: "a cadre for Senare, exact like the whole cadre": the same very
    # light edge as the box (hairline 4.5 %, shadow 2 px down, blur 5, 5 %)
    a = np.asarray(im).astype(float)
    x0, y0, x1, y1 = SENARE
    m = rr_mask(im.size, SENARE, SENARE_R)
    sh = Image.new('L', im.size, 0)
    ImageDraw.Draw(sh).rounded_rectangle([x0, y0 + 2, x1 - 1, y1 + 1], SENARE_R, fill=255)
    sh = np.asarray(sh.filter(ImageFilter.GaussianBlur(5))).astype(float)[..., None] / 255
    hair = rr_mask(im.size, SENARE, SENARE_R, 1.5)
    around = a * (1 - sh * .05) * (1 - hair * .045)
    a = a * m + around * (1 - m)
    return Image.fromarray(np.clip(a, 0, 255).round().astype(np.uint8))


VARIANTS = [
    ('I dag', None, None),
    ('1  Vit, 3D-kant', (255, 255, 255), '3d'),
    ('2  Vit, tunn kant', (255, 255, 255), 'line'),
    ('3  Ljusgrön', (221, 243, 226), None),
    ('4  Ljusare grå', (246, 246, 248), None),
]

FRAME = [VARIANTS[0], ('1  Vit, 3D mycket lätt', (255, 255, 255), '3dlight'),
         ('1  + ram runt Senare', (255, 255, 255), '3dlight+senare')]
LIGHT = [VARIANTS[0], VARIANTS[1], ('1  Vit, 3D mycket lätt', (255, 255, 255), '3dlight')]

if __name__ == '__main__':
    import sys
    light = 'light' in sys.argv
    frame = 'frame' in sys.argv
    if light:
        VARIANTS = LIGHT
    if frame:
        VARIANTS = FRAME
    tag = 'search_frame' if frame else 'search_light' if light else 'search'
    render_icons()
    b = base()
    shots = []
    for i, (lab, col, edge) in enumerate(VARIANTS):
        im = b if col is None else recolour(b, col, edge.replace('+senare', '') if edge else edge)
        if edge and edge.endswith('+senare'):
            im = senare_frame(im)
        im.save(os.path.join(OUT, f'live_{tag}_{i}_1206x2622.png'))
        shots.append((lab, im))
    font = ImageFont.truetype(os.path.join(ROOT, 'assets/fonts/inter/Inter-SemiBold.ttf'), 40)
    w, h = 804, 1748
    pad, head = 60, 110
    n = len(shots)
    c = Image.new('RGB', (w * n + pad * (n + 1), h + head + pad), '#EEF0F4')
    dr = ImageDraw.Draw(c)
    for i, (lab, im) in enumerate(shots):
        x = pad + i * (w + pad)
        dr.text((x, 40), lab, fill='#1B1C20', font=font)
        mask = Image.new('L', (w, h), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], 90, fill=255)
        c.paste(im.resize((w, h), Image.LANCZOS), (x, head), mask)
    c.save(os.path.join(OUT, 'live_search_box_1_senare_frame.png' if frame else 'live_search_box_1_very_light.png' if light else 'live_search_box_colours.png'))
    for f in os.listdir(TMP):
        os.remove(os.path.join(TMP, f))
    os.rmdir(TMP)
    print('ok')
