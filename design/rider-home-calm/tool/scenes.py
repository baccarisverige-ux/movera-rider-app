"""Movera's own clay pictures for the rider menu (see clay.py)."""
import numpy as np
from clay import *

# Movera palette, softened (brand indigo #5056E8 and sky #5AB2FF).
PERI = '#9CA3F3'      # soft brand indigo
PERI_D = '#8189EC'    # a step deeper, for small parts
PERI_L = '#D5D9FC'    # very light indigo
SKY = '#B4DAFF'       # soft brand sky
SKY_L = '#DCEEFF'
WHITE = '#F8F9FD'
NAVY = '#535A7A'      # soft ink for wheels and screens
CREAM = '#F5D896'     # warm coin gold, soft
MINT = '#A3DEC0'
LEAF = '#94D3AA'
LEAF_L = '#D4F0DE'
GLOW = '#9CF2D6'


def bez(p0, p1, p2, n=16):
    n = max(n * 3, 24)
    t = np.linspace(0, 1, n)[:, None]
    return (1 - t) ** 2 * np.array(p0) + 2 * (1 - t) * t * np.array(p1) + t * t * np.array(p2)


def mirror(right):
    """Right half outline (top centre -> bottom centre) -> closed polygon."""
    right = np.asarray(right)
    left = right[::-1].copy()
    left[:, 0] *= -1
    return np.concatenate([right, left[1:-1]])

# ------------------------------------------------------------------ shield

_sh_right = np.concatenate([
    bez((0, 0.60), (0.25, 0.63), (0.5, 0.62), 10),
    bez((0.5, 0.62), (0.52, 0.30), (0.5, 0.12), 8)[1:],
    bez((0.5, 0.12), (0.46, -0.42), (0, -0.66), 16)[1:],
])
SHIELD = mirror(_sh_right)
SH_R = rot(-6, -18, 0)
SH_C = (0, 0.86, 0)


def shield_scene(p):
    q = loc(p, SH_C, SH_R)
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    d2 = poly2d(x, y, SHIELD) - 0.04
    body = extrude(d2, z, 0.15, 0.11)
    inner2 = d2 + 0.13
    plate = extrude(inner2, z - 0.07, 0.10, 0.08)
    check = np.minimum(
        capsule(q, (-0.20, 0.02, 0.17), (-0.04, -0.15, 0.17), 0.065),
        capsule(q, (-0.04, -0.15, 0.17), (0.24, 0.20, 0.17), 0.065))
    return [body, plate, check]


SHIELD_MATS = [Mat(PERI), Mat(PERI_L), Mat(WHITE, spec=0.1)]


def revolve(p, c, profile, round_=0.03, r=None):
    """A shape turned around local y from its right-half outline."""
    q = loc(p, c, r)
    return poly2d(L2(q[:, 0], q[:, 2]), q[:, 1], mirror(profile)) - round_

# ------------------------------------------------------------------ wallet

W_R = rot(0, -24, 0)
COIN_R = rot(90, 0, 0) @ rot(0, 0, 0)


def wallet_scene(p):
    q = loc(p, (0.1, 0.62, 0), W_R)
    body = rbox(q, (0, 0, 0), (0.66, 0.44, 0.2), 0.16)
    card = rbox(q, (-0.06, 0.36, -0.03), (0.5, 0.3, 0.035), 0.035, rot(0, 0, 7))
    card2 = rbox(q, (0.08, 0.30, -0.1), (0.5, 0.3, 0.035), 0.035, rot(0, 0, -5))
    flap = rbox(q, (0.5, 0.02, 0.17), (0.26, 0.17, 0.06), 0.06)
    snap = sphere(q, (0.62, 0.02, 0.24), 0.055)
    cq = loc(p, (-0.5, 0.36, 0.42), rot(78, 0, 0) @ rot(0, 0, -18))
    coin = cyl(cq, (0, 0, 0), 0.3, 0.07, 0.05)
    ring = np.minimum(torus(cq, (0, -0.075, 0), 0.18, 0.028), torus(cq, (0, 0.075, 0), 0.18, 0.028))
    return [body, smin(card, card2, 0.001), flap, np.minimum(snap, np.minimum(coin, ring))]


WALLET_MATS = [Mat(PERI), Mat(SKY), Mat(PERI_D), Mat(CREAM, spec=0.12, gloss=30)]

# ------------------------------------------------------------------ clock

CL_C = (0, 0.82, 0)
CL_R = rot(-4, -20, 0)


def _arrow_head(q, R, ang, size=0.17, h=0.06):
    a = np.radians(ang)
    px, py = R * np.cos(a), R * np.sin(a)
    tx, ty = -np.sin(a), np.cos(a)       # way round (anticlockwise)
    nx, ny = np.cos(a), np.sin(a)
    x, y = q[:, 0] - px, q[:, 1] - py
    u, v = x * tx + y * ty, x * nx + y * ny
    tri = poly2d(u, v, [(size, 0), (-0.06, size * 0.85), (-0.06, -size * 0.85)]) - 0.025
    return extrude(tri, q[:, 2], h, 0.04)


def clock_scene(p):
    q = loc(p, CL_C, CL_R)
    rq = q @ rot(90, 0, 0)               # disc faces +z
    rim = cyl(rq, (0, 0, 0), 0.56, 0.13, 0.11)
    face = cyl(rq, (0, 0.06, 0), 0.43, 0.1, 0.06)
    hands = np.minimum(capsule(q, (0, 0, 0.16), (0, 0.27, 0.16), 0.042),
                       capsule(q, (0, 0, 0.16), (0.19, -0.1, 0.16), 0.042))
    dot = sphere(q, (0, 0, 0.17), 0.07)
    ticks = np.min(np.stack([sphere(q, (0.33 * np.cos(a), 0.33 * np.sin(a), 0.14), 0.035)
                             for a in np.radians([0, 90, 180, 270])]), 0)
    arc = arc_torus(q, (0, 0, -0.02), 0.74, 0.055, 160, 395)
    head = _arrow_head(loc(q, (0, 0, -0.02)), 0.74, 33)
    return [rim, face, np.minimum(hands, ticks), dot, np.minimum(arc, head)]


CLOCK_MATS = [Mat(PERI), Mat(WHITE), Mat(PERI_D), Mat(CREAM), Mat(SKY)]

# ------------------------------------------------------------------ bell

_bell = np.concatenate([
    bez((0, 1.24), (0.30, 1.24), (0.34, 1.0), 10),
    bez((0.34, 1.0), (0.36, 0.62), (0.47, 0.5), 10)[1:],
    bez((0.47, 0.5), (0.6, 0.44), (0.6, 0.38), 6)[1:],
    np.array([(0.0, 0.38)]),
])
BELL_R = rot(0, 0, 12)


def bell_scene(p):
    q = loc(p, (0, 0.12, 0), BELL_R)
    body = revolve(q, (0, 0, 0), _bell, 0.05)
    rim = torus(q, (0, 0.36, 0), 0.56, 0.075)
    knob = torus(q, (0, 1.3, 0), 0.08, 0.035, rot(90, 0, 0))
    clap = sphere(q, (0, 0.22, 0.04), 0.12)
    badge = sphere(p, (0.48, 1.32, 0.18), 0.13)
    return [smin(body, rim, 0.05), np.minimum(knob, clap), badge]


BELL_MATS = [Mat(CREAM, spec=0.1, gloss=26), Mat(PERI_D), Mat(PERI)]

# ------------------------------------------------------------------ pin

_pin = np.concatenate([
    bez((0, 1.46), (0.44, 1.46), (0.44, 1.02), 12),
    bez((0.44, 1.02), (0.42, 0.62), (0, 0.28), 14)[1:],
])
PIN_R = rot(0, 0, -6)


def pin_scene(p):
    q = loc(p, (0, 0.0, 0), PIN_R)
    pin = revolve(q, (0, 0, 0), _pin, 0.04)
    dot = ellipsoid(q, (0, 1.03, 0.45), (0.17, 0.17, 0.07))
    base = cyl(p, (0, 0.05, 0), 0.46, 0.05, 0.045)
    ring = torus(p, (0, 0.1, 0), 0.3, 0.03)
    return [pin, dot, base, ring]


PIN_MATS = [Mat(PERI), Mat(WHITE), Mat(PERI_L), Mat(SKY)]

# ------------------------------------------------------------------ robot

RB_R = rot(0, 14, 0)


def robot_scene(p):
    q = loc(p, (0, 0, 0), RB_R)
    head = rbox(q, (0, 1.02, 0), (0.56, 0.44, 0.44), 0.3)
    body = rbox(q, (0, 0.3, 0), (0.42, 0.3, 0.32), 0.24)
    neck = cyl(q, (0, 0.6, 0), 0.16, 0.08, 0.03)
    visor = rbox(q, (0, 1.0, 0.33), (0.44, 0.28, 0.14), 0.2)
    eyes = np.minimum(ellipsoid(q, (-0.17, 1.02, 0.47), (0.075, 0.1, 0.04)),
                      ellipsoid(q, (0.17, 1.02, 0.47), (0.075, 0.1, 0.04)))
    smile = arc_torus(q, (0, 0.95, 0.465), 0.075, 0.02, 215, 325)
    tip = sphere(q, (0, 1.68, 0), 0.07)
    phones = np.minimum(cyl(q, (-0.6, 0.98, 0), 0.2, 0.08, 0.06, rot(0, 0, 90)),
                        cyl(q, (0.6, 0.98, 0), 0.2, 0.08, 0.06, rot(0, 0, 90)))
    band = arc_torus(q, (0, 0.98, 0), 0.66, 0.05, 12, 168)
    mic = np.minimum(capsule(q, (-0.62, 0.86, 0.12), (-0.3, 0.74, 0.44), 0.03),
                     sphere(q, (-0.28, 0.74, 0.45), 0.055))
    stem = capsule(q, (0, 1.42, 0), (0, 1.62, 0), 0.03)
    chest = torus(q, (0, 0.34, 0.33), 0.1, 0.03, rot(90, 0, 0))
    return [smin(head, stem, 0.04), smin(body, neck, 0.06), visor, np.minimum(np.minimum(eyes, smile), tip),
            np.minimum(phones, chest), np.minimum(band, mic)]


ROBOT_MATS = [Mat(WHITE), Mat(WHITE), Mat(NAVY, spec=0.3, gloss=50, rim=0.4),
              Mat(GLOW, emit=0.8, rim=0), Mat(PERI), Mat(PERI_D)]

# ------------------------------------------------------------------ leaf

LF_C = (0, 0.82, 0)


def _leaf(p, c, r, length, width, bend):
    q = loc(p, c, r)
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    z = z + bend * (y / length) ** 2 - bend * 0.3 * (x / width) ** 2
    R = (length ** 2 + width ** 2) / (2 * width)
    d2 = np.maximum(L2(x - (R - width), y) - R, L2(x + (R - width), y) - R)
    leaf = extrude(d2, z, 0.05, 0.05) * 0.8
    rib = capsule(np.stack([x, y, z - 0.05], 1), (0, -length * 0.95, 0), (0, length * 0.8, 0), 0.025)
    veins = []
    for k in (-0.45, -0.1, 0.25):
        for s in (-1, 1):
            veins.append(capsule(np.stack([x, y, z - 0.045], 1), (0, k * length, 0),
                                 (s * width * 0.62, (k + 0.28) * length, 0), 0.016))
    return leaf, np.minimum(rib, np.min(np.stack(veins), 0))


def leaf_scene(p):
    big, big_v = _leaf(p, (0.08, 0.92, 0), rot(-14, -24, -32), 0.72, 0.36, 0.22)
    small, small_v = _leaf(p, (-0.42, 0.52, -0.2), rot(-10, 20, 40), 0.42, 0.21, 0.1)
    stem = capsule(p, (-0.18, 0.12, 0.05), (-0.25, 0.4, 0.02), 0.045)
    stem2 = capsule(p, (-0.25, 0.4, 0.02), (-0.2, 0.55, 0.0), 0.04)
    return [np.minimum(big, small), np.minimum(big_v, small_v), np.minimum(stem, stem2)]


LEAF_MATS = [Mat(LEAF), Mat(LEAF_L), Mat('#7CC497')]

# ------------------------------------------------------------------ car

CAR_R = rot(0, -36, 0)


def car_parts(p):
    q = loc(p, (0, 0, 0), CAR_R)
    low = rbox(q, (0, 0.5, 0), (1.08, 0.27, 0.52), 0.25)
    cab = rbox(q, (-0.12, 0.88, 0), (0.64, 0.3, 0.45), 0.28)
    body = smin(low, cab, 0.18)
    arches = np.minimum(cyl(q @ rot(90, 0, 0), (0.64, 0, -0.26), 0.31, 0.7, 0.02),
                        cyl(q @ rot(90, 0, 0), (-0.64, 0, -0.26), 0.31, 0.7, 0.02))
    body = smax(body, -arches, 0.05)
    glass = rbox(q, (-0.1, 0.92, 0), (0.67, 0.18, 0.452), 0.16)
    glass = np.maximum(glass, 0.72 - q[:, 1])
    pillar = rbox(q, (-0.08, 0.93, 0), (0.05, 0.22, 0.475), 0.03)
    wheels, hubs = [], []
    for x in (-0.64, 0.64):
        for zz in (-0.44, 0.44):
            wq = loc(q, (x, 0.27, zz)) @ rot(90, 0, 0)
            wheels.append(cyl(wq, (0, 0, 0), 0.245, 0.11, 0.08))
            hubs.append(cyl(wq, (0, -np.sign(zz) * 0.05, 0), 0.12, 0.07, 0.04))
    lights = np.minimum(ellipsoid(q, (1.03, 0.58, 0.3), (0.06, 0.07, 0.12)),
                        ellipsoid(q, (1.03, 0.58, -0.3), (0.06, 0.07, 0.12)))
    tail = np.minimum(ellipsoid(q, (-1.05, 0.6, 0.32), (0.05, 0.06, 0.1)),
                      ellipsoid(q, (-1.05, 0.6, -0.32), (0.05, 0.06, 0.1)))
    handle = np.minimum(capsule(q, (0.12, 0.72, 0.53), (0.26, 0.72, 0.53), 0.025),
                        capsule(q, (-0.42, 0.72, 0.53), (-0.28, 0.72, 0.53), 0.025))
    return [body, np.maximum(glass, -pillar + 0.0), np.min(np.stack(wheels), 0),
            np.min(np.stack(hubs), 0), lights, tail, handle]


CAR_MATS = [Mat(PERI, spec=0.08, gloss=24), Mat('#B9D3F5', spec=0.35, gloss=60, rim=0.6),
            Mat(NAVY, spec=0.04), Mat(PERI_L), Mat('#FFF3D2', emit=0.75, rim=0),
            Mat('#F6B8C6', emit=0.35), Mat(PERI_D)]


def _star4(p, c, s):
    q = loc(p, c)
    a = np.abs(q)
    return (np.sqrt(np.sqrt(a[:, 0]) + np.sqrt(a[:, 1])) ** 4 - s) * 0.5 if False else \
        smin(ellipsoid(p, c, (s, s * 0.32, s * 0.32)), ellipsoid(p, c, (s * 0.32, s, s * 0.32)), 0.03)


def banner_scene(p):
    car = car_parts(p)
    plate = cyl(p, (0, 0.035, 0), 1.7, 0.035, 0.03)
    trees = []
    for (x, z, s) in ((-1.45, -0.8, 1.0), (-1.05, -1.25, 0.75), (1.35, -0.95, 0.85)):
        trees.append(smin(ellipsoid(p, (x, 0.62 * s + 0.1, z), (0.26 * s, 0.36 * s, 0.26 * s)),
                          sphere(p, (x, 0.42 * s + 0.1, z), 0.24 * s), 0.08))
    trunks = np.min(np.stack([capsule(p, (x, 0.05, z), (x, 0.4 * s, z), 0.05 * s)
                              for (x, z, s) in ((-1.45, -0.8, 1.0), (-1.05, -1.25, 0.75), (1.35, -0.95, 0.85))]), 0)
    moon_c = (1.05, 1.78, -0.9)
    mq = loc(p, moon_c, rot(-10, 0, -15))
    md = np.maximum(L2(mq[:, 0], mq[:, 1]) - 0.36, -(L2(mq[:, 0] - 0.17, mq[:, 1] - 0.13) - 0.31))
    moon = extrude(md, mq[:, 2], 0.11, 0.1)
    stars = np.min(np.stack([_star4(p, c, s) for c, s in (((0.35, 2.0, -0.9), 0.1),
                                                           ((1.75, 1.42, -0.9), 0.075),
                                                           ((-0.05, 1.7, -0.9), 0.065))]), 0)
    return car + [plate, np.min(np.stack(trees), 0), trunks, np.minimum(moon, stars)]


BANNER_MATS = CAR_MATS + [Mat('#FDFDFF', spec=0.02), Mat(MINT), Mat('#C9B6A4'), Mat(CREAM, emit=0.25)]
