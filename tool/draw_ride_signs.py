"""Draws the small black ride signs (NEW-CATEGORIES ASSETS-1, mockup v36).

  assets/images/rides/v39/sign_seat.png  booster seat (child_seat extra)
  assets/images/rides/v39/sign_paw.png   pet
  assets/images/rides/v39/sign_bolt.png  premium electric

72 x 72 px (24 logical px at 3x), transparent, solid black, drawn top-right of
the v38 car photo. Drawn at 8x and scaled down for smooth edges.
Run: python3 tool/draw_ride_signs.py   (needs Pillow)
"""
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / 'assets/images/rides/v39'
SIZE = 72
K = 8  # supersampling
INK = (17, 17, 17, 255)


def canvas():
    im = Image.new('RGBA', (SIZE * K, SIZE * K), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def s(*v):
    return [round(x * K) for x in v]


def save(im, name):
    OUT.mkdir(parents=True, exist_ok=True)
    im.resize((SIZE, SIZE), Image.LANCZOS).save(OUT / f'{name}.png', optimize=True)


def seat():
    """Side view of a booster seat: back, seat cushion, base (v36 row 2)."""
    im, d = canvas()
    r = 4
    # backrest (left upright)
    d.rounded_rectangle(s(14, 8, 26, 50), radius=r * K, fill=INK)
    # second, lower rail (armrest) as in the mockup's double back
    d.rounded_rectangle(s(30, 18, 40, 50), radius=r * K, fill=INK)
    # seat cushion
    d.rounded_rectangle(s(14, 42, 60, 54), radius=r * K, fill=INK)
    # base
    d.rounded_rectangle(s(10, 56, 62, 64), radius=3 * K, fill=INK)
    save(im, 'sign_seat')


def paw():
    """Paw print: one pad and four toes (v36 row 3)."""
    im, d = canvas()
    d.ellipse(s(20, 34, 52, 62), fill=INK)  # main pad
    for cx, cy, rx, ry in [(13, 30, 6, 8), (26, 17, 6.5, 8.5),
                           (46, 17, 6.5, 8.5), (59, 30, 6, 8)]:
        d.ellipse(s(cx - rx, cy - ry, cx + rx, cy + ry), fill=INK)
    save(im, 'sign_paw')


def bolt():
    """Lightning bolt (v36 row 5)."""
    im, d = canvas()
    d.polygon(s(42, 4, 16, 40, 33, 40, 26, 68, 56, 28, 39, 28, 48, 4), fill=INK)
    save(im, 'sign_bolt')


if __name__ == '__main__':
    seat()
    paw()
    bolt()
