"""Masters (512 px, banner 1206 x 720) -> app sizes at 3x, PNG + WebP."""
import os
from PIL import Image
D = os.path.join(os.path.dirname(__file__), '..')
from clay import _resize_premul
# name, master, size in points
ICONS = [
    ('menu_wallet_3d', 'wallet', 56), ('menu_support_robot_3d', 'robot', 56),
    ('menu_history_3d', 'clock', 38), ('menu_bell_3d', 'bell', 38), ('menu_saved_pin_3d', 'pin', 38),
    ('menu_safety_shield_3d', 'shield', 50), ('menu_greener_leaf_3d', 'leaf', 50),
]
os.makedirs(f'{D}/assets', exist_ok=True)
for name, m, pt in ICONS:
    im = Image.open(f'{D}/masters/{m}_master.png')
    # Tight square around the picture and its shadow, 2 % room.
    box = im.getchannel('A').point(lambda a: 255 if a > 8 else 0).getbbox()
    im = im.crop(box)
    s = int(max(im.size) * 1.04)
    sq = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    sq.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
    im = sq
    for k in (2, 3):
        out = _resize_premul(im, (pt * k, pt * k))
        out.save(f'{D}/assets/{name}@{k}x.png', optimize=True)
        out.save(f'{D}/assets/{name}@{k}x.webp', quality=92, method=6)
b = Image.open(f'{D}/masters/banner_master.png').convert('RGB')
b.save(f'{D}/assets/menu_banner_calm.jpg', quality=92)
b.save(f'{D}/assets/menu_banner_calm.webp', quality=92, method=6)
print('ok')
