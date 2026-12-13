"""APPLE-LIKE-TAB-FALLBACK deep record: find the system tab bar in a
simulator screenshot (Home selected) and print the 4 tab centres in points
plus the bar's y, for idb taps. Usage: applebar_locate.py shot.png"""
import sys
from PIL import Image

im = Image.open(sys.argv[1]).convert("RGB")
w, h = im.size
scale = 3 if w > 1000 else 2
px = im.load()
def grey(c):  # the selected bubble (light grey, ~234)
    return all(220 <= v <= 242 for v in c) and max(c) - min(c) < 6
best = None
for y in range(int(h * 0.80), h - 4, 2):
    xs = [x for x in range(0, w, 2) if grey(px[x, y])]
    if len(xs) > w * 0.08:
        lo, hi = min(xs), max(xs)
        if w * 0.12 < hi - lo < w * 0.22 and lo < w * 0.4:
            if best is None or hi - lo > best[2] - best[1]:
                best = (y, lo, hi)
if best is None:
    sys.exit("no bubble found")
by, b0, b1 = best
bubble_w = b1 - b0
centres = [b0 + bubble_w / 2 + i * bubble_w * 0.98 for i in range(4)]
print(" ".join(f"{c / scale:.1f}" for c in centres), f"{by / scale:.1f}", scale)
