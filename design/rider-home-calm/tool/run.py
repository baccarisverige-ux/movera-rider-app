import sys, time
import numpy as np
sys.path.insert(0, __file__.rsplit('/', 1)[0])
from clay import render, save, srgb
import scenes as S

OUT = sys.argv[1]
SIZE = int(__import__('os').environ.get('SIZE', 384))
LIGHT = (-0.5, 1.0, 0.38)
E = dict(light=(-0.38, 1.0, 0.3), ground_fade=1.25)
JOBS = {
    'shield': dict(scene=S.shield_scene, mats=S.SHIELD_MATS, eye=(1.2, 2.3, 6.2), at=(0, 0.75, 0)),
    'wallet': dict(scene=S.wallet_scene, mats=S.WALLET_MATS, eye=(0.8, 2.6, 6.2), at=(0, 0.6, 0)),
    'clock': dict(scene=S.clock_scene, mats=S.CLOCK_MATS, eye=(0.8, 2.0, 6.2), at=(0, 0.8, 0)),
    'bell': dict(scene=S.bell_scene, mats=S.BELL_MATS, eye=(0.8, 2.2, 6.2), at=(0, 0.75, 0)),
    'pin': dict(scene=S.pin_scene, mats=S.PIN_MATS, eye=(0.8, 2.4, 6.2), at=(0, 0.75, 0)),
    'robot': dict(scene=S.robot_scene, mats=S.ROBOT_MATS, eye=(0.6, 1.9, 6.2), at=(0, 0.85, 0)),
    'leaf': dict(scene=S.leaf_scene, mats=S.LEAF_MATS, eye=(0.8, 2.2, 6.2), at=(0, 0.7, 0)),
}
for name in sys.argv[2:]:
    t = time.time()
    if name == 'banner':
        top, bot = srgb('#EDEFFC'), srgb('#FAFBFF')
        glow = srgb('#FFFFFF')
        def bg(u, v):
            base = top[None, None] * (1 - v[..., None]) + bot[None, None] * v[..., None]
            r = np.sqrt(((u - 0.7) * 1.6) ** 2 + (v - 0.55) ** 2)
            g = np.clip(1 - r / 0.55, 0, 1) ** 2 * 0.6
            return base * (1 - g[..., None]) + glow * g[..., None]
        W = int(__import__('os').environ.get('BW', 603))
        img = render(S.banner_scene, S.BANNER_MATS, size=(W, W * 720 // 1206), ss=2,
                     eye=(0.0, 2.8, 9.9), at=(0.0, 0.85, 0), fov=24, shift=(-0.27, -0.02), light=LIGHT,
                     ground_fade=2.6, shadow_strength=0.4, bg=bg)
        save(img, f'{OUT}/{name}_master.png', size=(1206, 720))
    else:
        j = dict(E); j.update(JOBS[name])
        img = render(j.pop('scene'), j.pop('mats'), size=(SIZE, SIZE), **j)
        save(img, f'{OUT}/{name}_master.png', size=(512, 512), fit=True)
    print(name, round(time.time() - t, 1), 's', flush=True)
