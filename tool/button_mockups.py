#!/usr/bin/env python3
"""Owner 2026-12-10: three Select button motion mockups (test only).

Composes 60 fps frames from the real Choose a ride captures made by
test/screenshots/button_mockups/button_mockups_capture_test.dart (MIDDLE,
real fonts, 402 x 874 at 2x): the same button (size, colour, text) in all
three; only the motion differs. No ripple, no light sweep, no shine.

  1. Calm: fades in over 0.2 s; the name crossfades over 0.15 s; press
     scales to 0.98.
  2. Apple-like: rises 8 pt with a soft spring (overshoot under 2 %) while
     fading in; the name slides 6 pt; press dims to 85 %.
  3. None: no animation; only the press dims to 85 %.

Usage: python3 -I tool/button_mockups.py CAPTURE_DIR OUT_DIR
"""
import json
import math
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FPS = 60
SECONDS = 6.0
K = 2  # pixels per pt
RADIUS = 12
OPEN_AT = 0.3
CHANGE_AT = (2.0, 3.6)
PRESS_DOWN, PRESS_UP = 4.8, 5.1


def clamp(x, lo=0.0, hi=1.0):
    return max(lo, min(hi, x))


def phase(t, start, length):
    return clamp((t - start) / length)


def ease_out_cubic(x):
    return 1 - (1 - x) ** 3


def ease_in_out(x):
    return 3 * x * x - 2 * x * x * x


def soft_spring(x):
    """0 -> 1 with at most about 1.5 % overshoot, settled at 1."""
    if x >= 1:
        return 1.0
    w = 9.0
    return 1 - math.exp(-w * x) * math.cos(w * 0.42 * x) * (1 - x)


def text_layer(img, box):
    """The white text of the button as an alpha mask on transparent."""
    crop = img.crop(box).convert("L")
    # Pixels brighter than the black button are the text (anti-aliased).
    alpha = crop.point(lambda v: min(255, int(v * 1.15)))
    layer = Image.new("RGBA", crop.size, (255, 255, 255, 0))
    layer.putalpha(alpha)
    return layer


def main(cap_dir, out_dir):
    cap = Path(cap_dir)
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    rects = json.loads((cap / "rects.json").read_text())
    x, y, w, h = [v * K for v in rects["book"]]
    box = (round(x), round(y), round(x + w), round(y + h))
    screens = {
        name: Image.open(cap / f"{name}.png").convert("RGBA")
        for name in ("movera", "comfort")
    }
    texts = {n: text_layer(img, box) for n, img in screens.items()}
    # The screens without their button (the footer is white there).
    bare = {}
    for n, img in screens.items():
        b = img.copy()
        ImageDraw.Draw(b).rectangle(
            (box[0] - 6, box[1] - 6, box[2] + 6, box[3] + 6), fill="white"
        )
        bare[n] = b
    font = ImageFont.truetype("assets/google_fonts/Roboto-SemiBold.ttf", 15 * K)
    font2 = ImageFont.truetype("assets/google_fonts/Roboto-Regular.ttf", 12 * K)

    def button(text_now, text_old, mix, slide_px, alpha, scale):
        """The button as an RGBA image the size of [box]."""
        bw, bh = box[2] - box[0], box[3] - box[1]
        layer = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
        mask = Image.new("L", (bw, bh), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            (0, 0, bw - 1, bh - 1), radius=RADIUS * K, fill=255
        )
        black = Image.new("RGBA", (bw, bh), (0, 0, 0, 255))
        layer.paste(black, (0, 0), mask)
        texts_here = []
        if text_old is not None and mix < 1:
            texts_here.append((texts[text_old], 1 - mix, -slide_px * mix))
        texts_here.append(
            (texts[text_now], mix if text_old is not None else 1.0,
             slide_px * (1 - mix) if text_old is not None else 0)
        )
        for t_img, a, dy in texts_here:
            if a <= 0:
                continue
            t = t_img.copy()
            t.putalpha(t.split()[3].point(lambda v, a=a: int(v * a)))
            moved = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
            moved.alpha_composite(t, (0, int(round(dy))))
            clipped = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
            clipped.paste(moved, (0, 0), mask)
            layer.alpha_composite(clipped)
        if alpha < 1:
            layer.putalpha(layer.split()[3].point(lambda v: int(v * alpha)))
        if abs(scale - 1) > 1e-4:
            sw, sh = round(bw * scale), round(bh * scale)
            small = layer.resize((sw, sh), Image.LANCZOS)
            layer = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
            layer.alpha_composite(small, ((bw - sw) // 2, (bh - sh) // 2))
        return layer

    variants = {
        "1_calm": ("1 · Calm", "Fade in 0.2 s · name crossfade 0.15 s · press 0.98"),
        "2_apple_like": ("2 · Apple-like", "Rise 8 pt, soft spring · name slides 6 pt · press dims 85 %"),
        "3_none": ("3 · No animation", "Appears at once · press dims 85 %"),
    }
    for key, (title, sub) in variants.items():
        frames = out / f"frames_{key}"
        frames.mkdir(exist_ok=True)
        for f in range(int(FPS * SECONDS)):
            t = f / FPS
            # Which ride is chosen, and the name change in progress.
            changes = [c for c in CHANGE_AT if t >= c]
            chosen = "comfort" if len(changes) % 2 == 1 else "movera"
            other = "movera" if chosen == "comfort" else "comfort"
            since = t - changes[-1] if changes else None
            frame = bare[chosen].copy()
            if t >= OPEN_AT:
                o = t - OPEN_AT
                alpha, dy, mix, slide, scale, old = 1.0, 0.0, 1.0, 0.0, 1.0, None
                if key == "1_calm":
                    alpha = ease_in_out(phase(o, 0, 0.2))
                    if since is not None and since < 0.15:
                        mix, old = ease_in_out(since / 0.15), other
                    if PRESS_DOWN <= t:
                        down = ease_out_cubic(phase(t, PRESS_DOWN, 0.1))
                        up = ease_out_cubic(phase(t, PRESS_UP, 0.15))
                        scale = 1 - 0.02 * down * (1 - up)
                elif key == "2_apple_like":
                    alpha = ease_out_cubic(phase(o, 0, 0.25))
                    dy = 8 * K * (1 - soft_spring(phase(o, 0, 0.45)))
                    if since is not None and since < 0.2:
                        mix, old, slide = ease_out_cubic(since / 0.2), other, 6 * K
                if key in ("2_apple_like", "3_none") and PRESS_DOWN <= t:
                    down = ease_out_cubic(phase(t, PRESS_DOWN, 0.08))
                    up = ease_out_cubic(phase(t, PRESS_UP, 0.15))
                    alpha *= 1 - 0.15 * down * (1 - up)
                b = button(chosen, old, mix, slide, alpha, scale)
                frame.alpha_composite(b, (box[0], int(round(box[1] + dy))))
            # The caption (mockup only), on the map area.
            d = ImageDraw.Draw(frame)
            d.rounded_rectangle((12 * K, 150 * K, 390 * K, 206 * K), radius=14 * K,
                                fill=(255, 255, 255, 240))
            d.text((26 * K, 158 * K), title, font=font, fill=(17, 17, 17))
            d.text((26 * K, 182 * K), sub, font=font2, fill=(60, 60, 60))
            # A finger dot where the rider taps (not part of the design).
            for at, (px, py) in (
                (CHANGE_AT[0], rects["comfort"]),
                (CHANGE_AT[1], rects["movera"]),
                (PRESS_DOWN, (rects["book"][0] + rects["book"][2] / 2,
                              rects["book"][1] + rects["book"][3] / 2)),
            ):
                held = 0.35 if at != PRESS_DOWN else PRESS_UP - PRESS_DOWN + 0.1
                if at - 0.05 <= t <= at + held:
                    r = 13 * K
                    d.ellipse((px * K - r, py * K - r, px * K + r, py * K + r),
                              outline=(240, 90, 40, 255), width=3 * K)
            frame.convert("RGB").save(frames / f"f{f:04d}.png")
        mp4 = out / f"select_button_{key}_402x874_60fps.mp4"
        subprocess.run(
            ["ffmpeg", "-loglevel", "error", "-y", "-framerate", str(FPS), "-i",
             str(frames / "f%04d.png"), "-c:v", "libx264", "-pix_fmt", "yuv420p",
             "-crf", "18", "-movflags", "+faststart", str(mp4)],
            check=True,
        )
        print(mp4)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
