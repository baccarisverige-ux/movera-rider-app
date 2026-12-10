#!/usr/bin/env python3
"""Owner 2026-12-10: the Select button when Choose a ride OPENS, 4 ways.

One video (402 x 874, 60 fps): the screen opens four times, one after the
other, each with a small caption, then the ride changes once with the
CURRENT name roll (unchanged in all four):

  0. Current Unfold (reference): the real app's frames as they are.
  1. Calm: the button fades in over 0.2 s.
  2. Rise: the button rises 8 pt with a soft spring while fading in 0.25 s.
  3. None: the button is there at once.

Frames come from the real app
(test/screenshots/button_mockups/button_mockups_open_record_test.dart, the
current Unfold and name roll). For 1-3, only the first second differs: the
footer (pay row, schedule square) is shown still and the button gets the
variant's opening; from then on the frames are the real app's, so the name
roll is the app's own.

Usage: python3 -I tool/button_mockups_open.py RECORD_DIR OUT_MP4
"""
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FPS = 60
K = 2
RADIUS = 12
VARIANT_WINDOW = 1.0  # seconds of the opening that differ
TAP_AT = 2.0


def clamp(x, lo=0.0, hi=1.0):
    return max(lo, min(hi, x))


def ease_in_out(x):
    return 3 * x * x - 2 * x * x * x


def ease_out_cubic(x):
    return 1 - (1 - x) ** 3


def soft_spring(x):
    """0 -> 1, at most about 1.5 % overshoot, settled at 1."""
    if x >= 1:
        return 1.0
    w = 9.0
    return 1 - math.exp(-w * x) * math.cos(w * 0.42 * x) * (1 - x)


def main(rec_dir, out_mp4):
    rec = Path(rec_dir)
    rects = json.loads((rec / "rects.json").read_text())
    frames = sorted(rec.glob("f*.png"))
    x, y, w, h = [v * K for v in rects["book"]]
    box = (round(x), round(y), round(x + w), round(y + h))
    footer_top = round((rects["payTop"] - 10) * K)
    settled = Image.open(frames[90]).convert("RGBA")  # t = 1.5 s, Movera
    footer = settled.crop((0, footer_top, settled.width, settled.height))
    still_footer = footer.copy()
    ImageDraw.Draw(still_footer).rectangle(
        (box[0] - 6, box[1] - 6 - footer_top, box[2] + 6, box[3] + 6 - footer_top),
        fill="white",
    )
    bw, bh = box[2] - box[0], box[3] - box[1]
    button = settled.crop(box)
    mask = Image.new("L", (bw, bh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, bw - 1, bh - 1), radius=RADIUS * K, fill=255)
    button_img = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
    button_img.paste(button, (0, 0), mask)
    font = ImageFont.truetype("assets/google_fonts/Roboto-SemiBold.ttf", 15 * K)
    font2 = ImageFont.truetype("assets/google_fonts/Roboto-Regular.ttf", 12 * K)

    variants = [
        ("0 · Current Unfold (reference)", "Rise 40 pt, widen, corners pill to 12, pay row slides in"),
        ("1 · Calm", "The button fades in over 0.2 s"),
        ("2 · Rise", "Rises 8 pt with a soft spring, fades in over 0.25 s"),
        ("3 · None", "The button is there at once"),
    ]
    with tempfile.TemporaryDirectory() as tmp:
        n = 0
        for k, (title, sub) in enumerate(variants):
            for i, path in enumerate(frames):
                t = i / FPS
                frame = Image.open(path).convert("RGBA")
                if k > 0 and t < VARIANT_WINDOW:
                    frame.paste(still_footer, (0, footer_top))
                    alpha, dy = 1.0, 0.0
                    if k == 1:
                        alpha = ease_in_out(clamp(t / 0.2))
                    elif k == 2:
                        alpha = ease_out_cubic(clamp(t / 0.25))
                        dy = 8 * K * (1 - soft_spring(clamp(t / 0.45)))
                    b = button_img.copy()
                    if alpha < 1:
                        b.putalpha(b.split()[3].point(lambda v, a=alpha: int(v * a)))
                    frame.alpha_composite(b, (box[0], int(round(box[1] + dy))))
                d = ImageDraw.Draw(frame)
                d.rounded_rectangle((12 * K, 150 * K, 390 * K, 206 * K),
                                    radius=14 * K, fill=(255, 255, 255, 240))
                d.text((26 * K, 158 * K), title, font=font, fill=(17, 17, 17))
                d.text((26 * K, 182 * K), sub, font=font2, fill=(60, 60, 60))
                if TAP_AT - 0.05 <= t <= TAP_AT + 0.35:
                    px, py = rects["comfort"]
                    r = 13 * K
                    d.ellipse((px * K - r, py * K - r, px * K + r, py * K + r),
                              outline=(240, 90, 40, 255), width=3 * K)
                frame.convert("RGB").save(Path(tmp) / f"f{n:05d}.png")
                n += 1
        subprocess.run(
            ["ffmpeg", "-loglevel", "error", "-y", "-framerate", str(FPS), "-i",
             str(Path(tmp) / "f%05d.png"), "-c:v", "libx264", "-pix_fmt", "yuv420p",
             "-crf", "18", "-movflags", "+faststart", out_mp4],
            check=True,
        )
    print(out_mp4, n, "frames")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
