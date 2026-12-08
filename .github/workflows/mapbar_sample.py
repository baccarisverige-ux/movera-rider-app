"""MAPBAR: sample the keyboard join in each simulator shot (runner only)."""
import glob, os, sys
from PIL import Image

def rle(px):
    out, last, n = [], None, 0
    for i, p in enumerate(px):
        if p == last: n += 1
        else:
            if last is not None: out.append(f"{start}+{n}:{'%02X%02X%02X' % last}")
            last, n, start = p, 1, i
    out.append(f"{start}+{n}:{'%02X%02X%02X' % last}")
    return " ".join(out)

print("MAPBAR samples: simulator, not the phone (layout only; colours come from the owner iPhone IMG_9646)")
for f in sorted(glob.glob(os.path.join(sys.argv[1], "*.png"))):
    im = Image.open(f).convert("RGB"); w, h = im.size
    print(f"== {os.path.basename(f)} {w}x{h} (simulator, not the phone)")
    for x in (w // 2, 3, w // 8):
        col = [im.getpixel((x, y)) for y in range(h // 2, h)]
        print(f" col x={x} from y={h//2}: {rle(col)}")
    # the bar (a bit above the sheet) and the sheet band (just under it)
    cx = w // 2
    ys = [y for y in range(h // 2, h) if sum(im.getpixel((cx, y))) > sum(im.getpixel((cx, y - 1))) + 30]
    if ys:
        rim = ys[0]
        bar = im.getpixel((cx, rim - 12)); band = im.getpixel((cx, rim + 15))
        d = max(abs(a - b) for a, b in zip(bar, band))
        print(f" rim y={rim} bar={bar} sheetBand={band} maxDiff={d}")
        for dy in range(0, 140, 3):
            y = rim + dy
            row = [im.getpixel((x, y)) for x in range(0, w // 3)]
            print(f"  row y={y} (+{dy}): {rle(row)[:400]}")
