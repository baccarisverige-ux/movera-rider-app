"""Movera clay renderer: a small signed-distance-field ray marcher (numpy).

Every picture in design/rider-home-calm/ is drawn by this file and the
scenes in scenes.py, from plain shapes (spheres, rounded boxes, tori,
extruded outlines). No outside picture, model, font or AI image tool is
used, so the pictures are Movera's own.

Look: matte clay, soft key light from the top left, a cool sky fill, a
warm bounce from below, ambient occlusion, soft shadows, a faint rim.
"""
import numpy as np

F = np.float32

# ---------------------------------------------------------------- colours

def srgb(hexstr):
    h = hexstr.lstrip('#')
    c = np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], F)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(F)


def to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)

# ---------------------------------------------------------------- maths

def norm(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True).clip(1e-9)


def rot(ax=0.0, ay=0.0, az=0.0):
    """Rotation matrix from degrees (applied x, then y, then z)."""
    a, b, c = np.radians([ax, ay, az])
    rx = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    ry = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    rz = np.array([[np.cos(c), -np.sin(c), 0], [np.sin(c), np.cos(c), 0], [0, 0, 1]])
    return (rz @ ry @ rx).astype(F)


def loc(p, c=(0, 0, 0), r=None):
    """World point -> local point of a shape at c turned by r."""
    q = p - np.asarray(c, F)
    if r is not None:
        q = q @ r  # q @ R == R^T q
    return q


def L2(x, y):
    return np.sqrt(x * x + y * y)


def L3(x, y, z):
    return np.sqrt(x * x + y * y + z * z)

# ---------------------------------------------------------------- shapes

def sphere(p, c, r):
    q = loc(p, c)
    return L3(q[:, 0], q[:, 1], q[:, 2]) - r


def ellipsoid(p, c, rad, r=None):
    q = loc(p, c, r) / np.asarray(rad, F)
    k0 = L3(q[:, 0], q[:, 1], q[:, 2])
    q1 = q / np.asarray(rad, F)
    k1 = L3(q1[:, 0], q1[:, 1], q1[:, 2])
    return k0 * (k0 - 1) / np.maximum(k1, 1e-6)


def rbox(p, c, half, rr, r=None):
    q = np.abs(loc(p, c, r)) - (np.asarray(half, F) - rr)
    o = np.maximum(q, 0)
    return L3(o[:, 0], o[:, 1], o[:, 2]) + np.minimum(q.max(axis=1), 0) - rr


def cyl(p, c, rad, h, rr=0.0, r=None):
    """Rounded cylinder along local y: radius rad, half height h."""
    q = loc(p, c, r)
    dx = L2(q[:, 0], q[:, 2]) - rad + rr
    dy = np.abs(q[:, 1]) - h + rr
    return L2(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0) - rr


def torus(p, c, R, rt, r=None):
    """Torus in local xz plane."""
    q = loc(p, c, r)
    return L2(L2(q[:, 0], q[:, 2]) - R, q[:, 1]) - rt


def arc_torus(p, c, R, rt, a0, a1, r=None):
    """Part of a torus in local xy plane, angles a0..a1 (degrees, from +x)."""
    q = loc(p, c, r)
    ang = np.degrees(np.arctan2(q[:, 1], q[:, 0]))
    mid, half = (a0 + a1) / 2, (a1 - a0) / 2
    d_ang = (ang - mid + 180) % 360 - 180
    inside = np.abs(d_ang) <= half
    ring = L2(L2(q[:, 0], q[:, 1]) - R, q[:, 2]) - rt
    out = []
    for a in (a0, a1):
        e = np.radians(a)
        out.append(L3(q[:, 0] - R * np.cos(e), q[:, 1] - R * np.sin(e), q[:, 2]) - rt)
    return np.where(inside, ring, np.minimum(*out))


def capsule(p, a, b, rad):
    a = np.asarray(a, F)
    b = np.asarray(b, F)
    pa, ba = p - a, b - a
    h = np.clip((pa @ ba) / (ba @ ba), 0, 1)
    d = pa - h[:, None] * ba
    return L3(d[:, 0], d[:, 1], d[:, 2]) - rad


def poly2d(x, y, pts):
    """Signed distance to a closed polygon (pts: N x 2)."""
    pts = np.asarray(pts, F)
    d = (x - pts[0, 0]) ** 2 + (y - pts[0, 1]) ** 2
    s = np.ones_like(x)
    n = len(pts)
    for i in range(n):
        a, b = pts[i], pts[i - 1]
        ex, ey = b[0] - a[0], b[1] - a[1]
        wx, wy = x - a[0], y - a[1]
        t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1)
        bx, by = wx - ex * t, wy - ey * t
        d = np.minimum(d, bx * bx + by * by)
        c1 = y >= a[1]
        c2 = y < b[1]
        c3 = ex * wy > ey * wx
        flip = (c1 & c2 & c3) | (~c1 & ~c2 & ~c3)
        s = np.where(flip, -s, s)
    return s * np.sqrt(d)


def extrude(d2, z, h, rr):
    """A flat 2D shape d2, h thick (half), with rounded edges rr."""
    qx = d2 + rr
    qy = np.abs(z) - h + rr
    return L2(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - rr


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)

# ---------------------------------------------------------------- render

class Mat:
    def __init__(self, hexstr, spec=0.05, gloss=18, emit=0.0, rim=1.0):
        self.c = srgb(hexstr)
        self.spec, self.gloss, self.emit, self.rim = spec, gloss, emit, rim


def render(scene, mats, size=(512, 512), ss=2, eye=(0, 2, 6), at=(0, 0.6, 0),
           fov=26, light=(-0.55, 0.85, 0.45), ground=0.0, shadow_strength=0.34,
           sky='#F2F5FF', bounce='#FFF3E6', key='#FFFDF8', steps=140, far=40,
           ground_fade=3.2, bg=None, shift=(0.0, 0.0)):
    """scene(p) -> list of distance arrays, in the order of mats.

    Returns RGBA float image (premultiplied over transparent ground with a
    soft contact shadow), or RGB over bg when bg is a callable(u, v)."""
    W, H = size[0] * ss, size[1] * ss
    eye = np.asarray(eye, F)
    fw = norm(np.asarray(at, F) - eye)
    rt = norm(np.cross(fw, np.array([0, 1, 0], F)))
    up = np.cross(rt, fw)
    t = np.tan(np.radians(fov) / 2)
    xs = (np.arange(W, dtype=F) + 0.5) / W * 2 - 1
    ys = 1 - (np.arange(H, dtype=F) + 0.5) / H * 2
    X, Y = np.meshgrid((xs + shift[0]) * t * W / H, (ys + shift[1]) * t)
    rd = norm(fw + X.reshape(-1, 1) * rt + Y.reshape(-1, 1) * up).astype(F)
    n = rd.shape[0]
    L = norm(np.asarray(light, F))

    def dist(p):
        return np.min(np.stack(scene(p)), axis=0)

    # march
    tt = np.zeros(n, F)
    hit = np.zeros(n, bool)
    alive = np.ones(n, bool)
    for _ in range(steps):
        idx = np.nonzero(alive)[0]
        if len(idx) == 0:
            break
        p = eye + rd[idx] * tt[idx, None]
        d = dist(p)
        tt[idx] += d * 0.9
        h = d < 1.2e-3 * (1 + tt[idx] * 0.1)
        hit[idx[h]] = True
        gone = h | (tt[idx] > far)
        alive[idx[gone]] = False
    # ground plane hit (shadow catcher)
    tg = np.where(rd[:, 1] < -1e-4, (ground - eye[1]) / np.minimum(rd[:, 1], -1e-4), np.inf)
    gnd = (~hit | (tg < tt)) & np.isfinite(tg)
    hit &= ~gnd

    rgb = np.zeros((n, 3), F)
    alpha = np.zeros(n, F)

    def softshadow(p, nrm, k=7.0):
        res = np.ones(len(p), F)
        s = np.full(len(p), 0.02, F)
        o = p + nrm * 0.004
        for _ in range(48):
            d = dist(o + L * s[:, None])
            res = np.minimum(res, np.clip(k * d / s, 0, 1))
            s += np.clip(d, 0.012, 0.25)
        res = np.clip(res, 0, 1)
        return res * res * (3 - 2 * res)

    def ao(p, nrm, scale=1.0):
        occ = np.zeros(len(p), F)
        w = 1.0
        for i in range(1, 6):
            h = 0.03 * i * scale
            occ += (h - dist(p + nrm * h)) * w
            w *= 0.7
        return np.clip(1 - 2.6 * occ / scale, 0, 1)

    if hit.any():
        idx = np.nonzero(hit)[0]
        p = eye + rd[idx] * tt[idx, None]
        e = 6e-4
        ks = np.array([[1, -1, -1], [-1, -1, 1], [-1, 1, -1], [1, 1, 1]], F)
        nrm = sum(k * dist(p + k * e)[:, None] for k in ks)
        nrm = norm(nrm)
        parts = np.stack(scene(p))
        mid = np.argmin(parts, axis=0)
        alb = np.stack([m.c for m in mats])[mid]
        spec = np.array([m.spec for m in mats], F)[mid]
        gloss = np.array([m.gloss for m in mats], F)[mid]
        emit = np.array([m.emit for m in mats], F)[mid]
        rimw = np.array([m.rim for m in mats], F)[mid]
        V = -rd[idx]
        ndl = (nrm @ L)
        wrap = np.clip((ndl + 0.35) / 1.35, 0, 1)
        sh = softshadow(p, nrm)
        sh = np.minimum(sh, np.clip(ndl * 4 + 0.6, 0, 1)) * 0.75 + 0.25 * np.clip(ndl * 4 + 0.6, 0, 1)
        occ = ao(p, nrm)
        up_ = nrm[:, 1] * 0.5 + 0.5
        amb = srgb(sky)[None] * up_[:, None] + srgb(bounce)[None] * (1 - up_[:, None]) * 0.8
        keyc = srgb(key)[None]
        direct = keyc * (wrap * sh)[:, None] * 1.05
        fill = amb * (occ ** 1.2)[:, None] * 0.62
        # soft terminator: a little warm light where the key fades
        sss = (np.clip(1 - np.abs(ndl), 0, 1) ** 3 * 0.10)[:, None] * alb
        hv = norm(L[None] + V)
        sp = (np.clip((nrm * hv).sum(1), 0, 1) ** gloss * spec * sh)[:, None]
        fres = (np.clip(1 - (nrm * V).sum(1), 0, 1) ** 3 * 0.22 * rimw * occ)[:, None]
        col = alb * (direct + fill) + sss + sp + fres * srgb('#F4F6FF')[None]
        col = col * (1 - emit[:, None]) + alb * emit[:, None] * 1.0
        rgb[idx] = col
        alpha[idx] = 1

    if gnd.any():
        idx = np.nonzero(gnd)[0]
        p = eye + rd[idx] * tg[idx, None]
        nrm = np.tile(np.array([[0, 1, 0]], F), (len(idx), 1))
        r = L2(p[:, 0] - at[0], p[:, 2] - at[2])
        near = np.clip(1 - r / ground_fade, 0, 1) ** 1.5
        sh = softshadow(p, nrm, k=4.0)
        occ = ao(p, nrm, scale=2.2)
        dark = (1 - sh) * 0.55 + (1 - occ) * 0.9
        a = np.clip(dark, 0, 1) * near * shadow_strength
        alpha[idx] = a
        rgb[idx] = srgb('#5A6190')[None] * a[:, None]  # premultiplied, cool grey

    # filmic-ish shoulder
    rgb = rgb / (1 + 0.12 * rgb)
    rgb = rgb * 1.08
    img = np.concatenate([rgb, alpha[:, None]], 1).reshape(H, W, 4)
    if bg is not None:
        u, v = np.meshgrid(np.linspace(0, 1, W, dtype=F), np.linspace(0, 1, H, dtype=F))
        back = bg(u, v)
        out = img[..., :3] + back * (1 - img[..., 3:4])
        img = np.concatenate([out, np.ones((H, W, 1), F)], 2)
    return img


def save(img, path, size=None, fit=False, pad=0.06, square=True):
    """img: premultiplied linear RGBA (from render, ss included)."""
    from PIL import Image
    a = img[..., 3:4]
    col = np.where(a > 1e-4, img[..., :3] / np.maximum(a, 1e-4), 0)
    rgba = np.concatenate([to_srgb(col), np.clip(a, 0, 1)], 2)
    im = Image.fromarray((rgba * 255 + 0.5).astype(np.uint8), 'RGBA')
    if fit:
        bbox = Image.fromarray((np.clip(a[..., 0], 0, 1) > 0.03).astype(np.uint8) * 255).getbbox()
        im = im.crop(bbox)
        w, h = im.size
        if square:
            s = int(max(w, h) * (1 + 2 * pad))
            cw, ch = s, s
        else:
            cw, ch = int(w * (1 + 2 * pad)), int(h * (1 + 2 * pad))
        canvas = Image.new('RGBA', (cw, ch), (0, 0, 0, 0))
        canvas.paste(im, ((cw - w) // 2, (ch - h) // 2))
        im = canvas
    if size:
        im = _resize_premul(im, size)
    im.save(path)
    return im


def _resize_premul(im, size):
    from PIL import Image
    arr = np.asarray(im).astype(F) / 255
    pm = arr.copy()
    pm[..., :3] *= pm[..., 3:4]
    chans = [Image.fromarray(pm[..., i]).resize(size, Image.LANCZOS) for i in range(4)]
    out = np.stack([np.asarray(c) for c in chans], 2).clip(0, 1)
    a = out[..., 3:4]
    out[..., :3] = np.where(a > 1e-4, out[..., :3] / np.maximum(a, 1e-4), 0)
    return Image.fromarray((out.clip(0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA')
