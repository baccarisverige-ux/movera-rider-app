"""Draws the small black ride signs (NEW-CATEGORIES ASSETS-1, mockup v36).

  assets/images/rides/v39/sign_seat.png  booster seat (child_seat extra)
  assets/images/rides/v39/sign_paw.png   pet
  assets/images/rides/v39/sign_bolt.png  premium electric
  assets/images/rides/v39/sign_wheelchair.png  wheelchair (COMBINED-TEST)
  assets/images/rides/v39/sign_box.png   courier (COMBINED-TEST)
  assets/images/rides/v39/sign_van.png   transport (COMBINED-TEST)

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


def wheelchair():
    """Wheelchair user, side view: head, back, seat, big wheel."""
    im, d = canvas()
    d.ellipse(s(22, 2, 34, 14), fill=INK)  # head
    d.rounded_rectangle(s(22, 16, 32, 40), radius=4 * K, fill=INK)  # back
    d.rounded_rectangle(s(22, 32, 50, 41), radius=4 * K, fill=INK)  # thigh
    d.rounded_rectangle(s(44, 34, 53, 58), radius=4 * K, fill=INK)  # shin
    d.rounded_rectangle(s(44, 54, 62, 62), radius=3 * K, fill=INK)  # foot
    # big wheel: a thick ring
    d.ellipse(s(6, 30, 44, 68), fill=INK)
    d.ellipse(s(13, 37, 37, 61), fill=(0, 0, 0, 0))
    save(im, 'sign_wheelchair')


def box():
    """A parcel: box with a tape line and lid edge."""
    im, d = canvas()
    d.rounded_rectangle(s(8, 18, 64, 64), radius=4 * K, fill=INK)
    d.polygon(s(8, 22, 20, 8, 52, 8, 64, 22), fill=INK)
    clear = (0, 0, 0, 0)
    d.rectangle(s(10, 22, 62, 25), fill=clear)  # lid line
    d.rectangle(s(32, 9, 40, 40), fill=clear)  # tape
    d.rectangle(s(33, 9, 39, 38), fill=INK)
    d.rectangle(s(30, 26, 42, 40), fill=clear)
    save(im, 'sign_box')


def van():
    """A small van, side view: body, cab window, two wheels."""
    im, d = canvas()
    d.rounded_rectangle(s(4, 14, 50, 52), radius=5 * K, fill=INK)  # box
    d.polygon(s(48, 24, 60, 24, 68, 38, 68, 52, 48, 52), fill=INK)  # cab
    clear = (0, 0, 0, 0)
    d.polygon(s(52, 28, 58, 28, 63, 38, 52, 38), fill=clear)  # window
    for cx in (18, 56):
        d.ellipse(s(cx - 9, 46, cx + 9, 64), fill=clear)
        d.ellipse(s(cx - 7, 48, cx + 7, 62), fill=INK)
    save(im, 'sign_van')


if __name__ == '__main__':
    seat()
    paw()
    bolt()
    wheelchair()
    box()
    van()
