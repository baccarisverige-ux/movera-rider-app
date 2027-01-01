"""The owner's CHOSEN set (README), two screens: DOWN (live screenshot, sheet
low) and UP (sheet pulled up, cards option 1). In both the search box is as
wide as the cards (20-382 pt = 60-1146 px)."""
import os, sys
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, os.path.dirname(__file__))
import live_edit as L
OUT = L.OUT
L.NEW_BOX = (60, 2060, 1146, 2228)
L.render_icons()
down = L.bottom_fade(L.resized(L.senare_frame(L.recolour(L.base(), (255, 255, 255), '3dlight'))))
for f in os.listdir(L.TMP):
    os.remove(os.path.join(L.TMP, f))
os.rmdir(L.TMP)
up = Image.open(os.path.join(OUT, 'live_up_clean_2_1206x2622.png')).convert('RGB')  # made by live_up.py clean
shots = [('Nere (valt)', down), ('Uppe (valt)', up)]
for n, (lab, im) in zip(('down', 'up'), shots):
    im.save(os.path.join(OUT, f'chosen_{n}_1206x2622.png'))
font = ImageFont.truetype(os.path.join(L.ROOT, 'assets/fonts/inter/Inter-SemiBold.ttf'), 40)
w, h, pad, head = 804, 1748, 60, 110
c = Image.new('RGB', (w * 2 + pad * 3, h + head + pad), '#EEF0F4')
dr = ImageDraw.Draw(c)
for i, (lab, im) in enumerate(shots):
    x = pad + i * (w + pad)
    dr.text((x, 40), lab, fill='#1B1C20', font=font)
    mask = Image.new('L', (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], 90, fill=255)
    c.paste(im.resize((w, h), Image.LANCZOS), (x, head), mask)
c.save(os.path.join(OUT, 'chosen_down_up.png'))
print('ok')
