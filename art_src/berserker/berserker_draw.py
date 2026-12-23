"""Realmbreakers — Berserker hero pixel-art frame builder (dual-axe brawler, Hero 3).

Style: modern detailed pixel art (Metal Slug energy), 1x logical pixel grid,
96x96 frame cell, 64 px visible height, feet anchor (48, 88).
Authored facing right; left-facing frames are mirrored copies.

Look (docs/ART_DIRECTION.md): wide bare arms, twin axes, fur/hide wraps,
horned iron helm with hot-orange beard, war-paint red-orange stripes, bronze
bracers, dark leather kilt and fur boots. Accent `#e2663a` hot orange.

All geometry is authored in (forward, height) coordinates relative to the feet
anchor and converted to frame pixels through G(f, h).
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import numpy as np
from PIL import Image

import pixelkit as pk
from pixelkit import Canvas, capsule, ellipse, hexc, poly, ramp, round_poly

# ---------------------------------------------------------------------------
# Palette ramps [deep, shadow, base, light, specular]
# ---------------------------------------------------------------------------

OUTLINE = hexc('#171522')

R_SKIN = ramp('#7e4331', '#ad6a49', '#dd956a', '#f4ba8e', '#ffd8b2')
R_HAIR = ramp('#5a2113', '#97381d', '#e2663a', '#f5935a', '#ffc08c')      # beard, hair, war paint
R_IRON = ramp('#1d2530', '#36434f', '#5c6b79', '#93a3b0', '#d6e0e6')      # helm, iron fittings
R_AXE = ramp('#2a3742', '#4c606f', '#7e96a5', '#b8cbda', '#f2f9ff')       # axe blades
R_BONE = ramp('#7a6a52', '#a8946f', '#d9c79f', '#f3e6c4', '#fff8e4')      # horns
R_WOOD = ramp('#2e1c11', '#52301a', '#845026', '#b3743a', '#d99a58')
R_LEATHER = ramp('#2c1a13', '#59351f', '#86532c', '#b98048', '#dfae6e')
R_LEATHER_DK = ramp('#1d1411', '#392520', '#58392a', '#7c543b', '#9f714e')
R_FUR = ramp('#231a14', '#3e3025', '#5e4a38', '#86705a', '#b3987a')       # grey-brown wolf pelt / boot cuffs
R_KILT = ramp('#33251a', '#55402c', '#7e6042', '#a5825a', '#c9a678')      # tan hide kilt
R_TROUSER = ramp('#141822', '#232a39', '#354153', '#4b5a71', '#64758f')   # slate trousers
R_BRONZE = ramp('#5a3718', '#8c5a26', '#c08038', '#e8ae62', '#ffd9a0')
R_FLASK = ramp('#5f1c22', '#a83038', '#e2575a', '#ff8f7f', '#ffd2c2')

# ---------------------------------------------------------------------------
# Geometry helpers: (forward, height) -> frame pixel coordinates
# ---------------------------------------------------------------------------

OX, OY = 48, 88
HIP_H = 29.5
ANKLE_H = 5.8


def G(f: float, h: float) -> tuple[float, float]:
    return (OX + f, OY - h)


def GS(points):
    return [G(f, h) for f, h in points]


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def add(a, b):
    return (a[0] + b[0], a[1] + b[1])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def vlen(a):
    return math.hypot(a[0], a[1])


def rot(v, deg):
    """Rotate a (forward, up) vector. Positive = forward lean (top goes to +f)."""
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    return (v[0] * c + v[1] * s, -v[0] * s + v[1] * c)


def pdir(angle_deg):
    """Unit (forward, up) vector: 0 = forward, 90 = up, -90 = down."""
    r = math.radians(angle_deg)
    return (math.cos(r), math.sin(r))


def ik2(root, target, l1, l2):
    d = sub(target, root)
    dist = vlen(d)
    dist = max(abs(l1 - l2) + 0.05, min(dist, l1 + l2 - 0.05))
    ux, uy = d[0] / (vlen(d) or 1.0), d[1] / (vlen(d) or 1.0)
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
    hgt = math.sqrt(max(l1 * l1 - a * a, 0.0))
    px, py = -uy, ux
    return [
        (root[0] + ux * a + px * hgt, root[1] + uy * a + py * hgt),
        (root[0] + ux * a - px * hgt, root[1] + uy * a - py * hgt),
    ]


def ik_pick(root, target, l1, l2, key):
    """key: 'fwd' (knee forward), 'back' / 'up' / 'down' for arm elbows."""
    c = ik2(root, target, l1, l2)
    if key == 'fwd':
        return c[0] if c[0][0] >= c[1][0] else c[1]
    if key == 'back':
        return c[0] if c[0][0] <= c[1][0] else c[1]
    if key == 'up':
        return c[0] if c[0][1] >= c[1][1] else c[1]
    return c[0] if c[0][1] <= c[1][1] else c[1]


# ---------------------------------------------------------------------------
# Body parts
# ---------------------------------------------------------------------------

def draw_leg(c: Canvas, hip, ankle, foot_pitch, far=False, hip_dx=0.0, knee=None):
    """Hide trouser leg, fur boot cuff, heavy leather boot. pitch + = toe up."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, 12.8, 12.2, 'fwd')
    lb = 1 if far else 2
    # thigh + knee
    c.part(capsule(G(*hj), G(*knee), 4.7, 4.1), R_TROUSER, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*knee), 4.0, 3.8), R_TROUSER, base=lb, hi=1, sh=1)
    # trousers down to the boot top
    boot_top = lerp(knee, ankle, 0.36)
    c.part(capsule(G(*knee), G(*boot_top), 4.1, 3.7), R_TROUSER, base=lb, hi=1, sh=1)
    # boot shaft
    c.part(capsule(G(*boot_top), G(*ankle), 3.8, 3.3), R_LEATHER, base=lb, hi=1, sh=1)
    # fur cuff across the boot top
    cuff = ellipse(*G(*boot_top), 4.9, 2.5)
    c.part(cuff, R_FUR, base=lb, hi=1, sh=1)
    for dx in (-2.8, 0.2, 2.8):
        c.fill(ellipse(*G(boot_top[0] + dx, boot_top[1] + 2.2), 1.0, 0.9), R_FUR['cols'][2])
    # foot pitched around the ankle
    pitch = math.radians(foot_pitch)

    def fpt(df, dh):
        x = df * math.cos(pitch) - dh * math.sin(pitch)
        y = df * math.sin(pitch) + dh * math.cos(pitch)
        return (ankle[0] + x, ankle[1] + y)

    heel = fpt(-2.8, -2.1)
    toe = fpt(5.9, -2.2)
    foot = capsule(G(*heel), G(*toe), 2.8, 2.4)
    c.part(foot, R_LEATHER, base=lb, hi=1, sh=1)
    sole = capsule(G(*fpt(-3.3, -3.6)), G(*fpt(6.4, -3.7)), 1.1, 1.0)
    c.fill(sole, R_LEATHER_DK['cols'][0])
    c.put(ellipse(*G(*fpt(4.8, -1.1)), 1.35, 1.0), R_LEATHER['cols'][4 if not far else 3])
    # bronze ankle stud
    c.fill(ellipse(*G(ankle[0] + 0.4, ankle[1] + 0.2), 1.05, 0.9), R_BRONZE['cols'][2 if not far else 1])


def draw_kilt_back(c: Canvas, sway=(0.0, 0.0), lift=0.0, wind=0.0):
    """Rear hide flap behind the legs. Absolute (f, h) coordinates."""
    pts = [(-1.6, 31.6), (-7.0, 31.2), (-8.4, 23.0), (-7.4, 14.6), (-4.2, 17.4), (-1.8, 15.4), (-0.8, 23.0)]
    out = []
    for f, h in pts:
        t = max(0.0, min(1.0, (31.6 - h) / 17.0))
        out.append((f + sway[0] * t - wind * t * 3.0, h + sway[1] * t + lift * t + wind * t * 1.6))
    m = pk.poly(GS(out))
    c.part(m, R_KILT, base=1, hi=0, sh=1)
    hem = pk.poly(GS(sorted(out, key=lambda p: p[1])[:3])) & m
    c.put(hem, R_BRONZE['cols'][1])


def draw_kilt_front(c: Canvas, sway=(0.0, 0.0), lift=0.0, wind=0.0):
    """Front studded hide flap hanging from the belt. Absolute (f, h) coordinates."""
    pts = [(-0.6, 32.6), (6.4, 31.8), (7.4, 23.5), (6.4, 15.6), (4.4, 18.4), (2.4, 14.4), (0.6, 17.6), (-0.8, 23.0)]
    out = []
    for f, h in pts:
        t = max(0.0, min(1.0, (32.6 - h) / 18.0))
        out.append((f + sway[0] * t - wind * t * 3.5, h + sway[1] * t + lift * t + wind * t * 1.8))
    m = pk.poly(GS(out))
    c.part(m, R_KILT, base=2, hi=1, sh=1, deep=1)
    # bronze hem + studs
    hem = pk.poly(GS(sorted(out, key=lambda p: p[1])[:5])) & m
    c.part(hem, R_BRONZE, base=2, hi=1, sh=1)
    for f, h in ((5.6, 24.0), (2.2, 24.4), (5.2, 19.4)):
        tt = (32.6 - h) / 18.0
        c.fill(ellipse(*G(f + sway[0] * tt, h + sway[1] * tt), 0.95, 0.95), R_BRONZE['cols'][3])
    # fold line
    fold = pk._raster_line(G(2.6, 30.6), G(2.0 + sway[0] * 0.8, 18.6 + sway[1] * 0.8), 1.0) & m & ~hem
    c.rgb[fold] = R_KILT['cols'][1]


def draw_torso(c: Canvas, hip, lean, tone=0):
    """Bare muscular torso, harness straps, war paint, belt. Returns body transform B."""
    def B(fx, fy):
        r = rot((fx, fy), lean)
        return (hip[0] + r[0], hip[1] + r[1])

    body = pk.poly(GS([
        B(-6.0, -1.6), B(-7.8, 4.8), B(-8.2, 11.4), B(-6.8, 16.8), B(-3.2, 19.6),
        B(3.2, 19.6), B(6.4, 17.0), B(8.2, 11.4), B(7.6, 4.8), B(6.0, -1.6),
    ]))
    c.part(body, R_SKIN, base=2 - tone, hi=1, sh=1, deep=1)
    # pectoral and abdominal shading
    pec = capsule(G(*B(-0.6, 14.6)), G(*B(6.6, 14.2)), 0.7, 0.7) & body
    c.put(pec, R_SKIN['cols'][1 - tone])
    for fy in (10.4, 6.2, 2.6):
        ab = capsule(G(*B(0.6, fy)), G(*B(5.8, fy - 0.2)), 0.6, 0.6) & body
        c.put(ab, R_SKIN['cols'][1 - tone])
    abv = capsule(G(*B(2.4, 13.6)), G(*B(2.2, 1.4)), 0.6, 0.6) & body
    c.put(abv, R_SKIN['cols'][1 - tone])
    # war-paint stripes (hot orange) across the near pec
    for (a, b, wdt) in (((3.2, 17.6), (4.8, 12.2), 1.45), ((5.4, 16.8), (6.9, 11.8), 1.25)):
        st = capsule(G(*B(*a)), G(*B(*b)), wdt, wdt) & body
        c.part(st, R_HAIR, base=2 - tone, hi=1, sh=0)
    # harness: diagonal strap + horizontal chest strap + iron ring
    strap = capsule(G(*B(5.6, 18.0)), G(*B(-5.4, 2.0)), 1.5, 1.5) & body
    c.part(strap, R_LEATHER_DK, base=2 - tone, hi=1, sh=1)
    chest = capsule(G(*B(-7.6, 9.8)), G(*B(8.0, 9.2)), 1.35, 1.35) & body
    c.part(chest, R_LEATHER_DK, base=2 - tone, hi=1, sh=1)
    ring = ellipse(*G(*B(1.8, 9.6)), 1.9, 1.9) & body
    c.part(ring, R_BRONZE, base=2 - tone, hi=1, sh=1)
    c.fill(ellipse(*G(*B(1.8, 9.6)), 0.9, 0.9), R_IRON['cols'][0])
    # wide belt + bronze buckle plate
    belt = pk.poly(GS([B(-6.6, -2.8), B(6.6, -1.4), B(6.4, 2.0), B(-6.4, 0.8)]))
    c.part(belt, R_LEATHER_DK, base=2 - tone, hi=1, sh=1)
    buckle = pk.poly(GS([B(0.6, -2.0), B(4.4, -1.5), B(4.2, 2.2), B(0.4, 1.6)]))
    c.part(buckle, R_BRONZE, base=2, hi=1, sh=1)
    c.fill(pk.poly(GS([B(1.7, -0.4), B(3.2, -0.2), B(3.1, 0.8), B(1.6, 0.6)])), R_BRONZE['cols'][0])
    return B


def draw_fur_tuft(c: Canvas, pos, far=False, r=5.6):
    """Fur pelt pad over a shoulder with ragged lower notches."""
    fx, fy = pos
    pts = [(fx - r, fy - 0.6), (fx - r * 0.8, fy + r * 0.62), (fx - r * 0.2, fy + r * 0.9),
           (fx + r * 0.55, fy + r * 0.72), (fx + r, fy + 0.2), (fx + r * 0.86, fy - r * 0.5),
           (fx + r * 0.7, fy - r * 0.22), (fx + r * 0.34, fy - r * 0.62), (fx + r * 0.05, fy - r * 0.30),
           (fx - r * 0.36, fy - r * 0.68), (fx - r * 0.64, fy - r * 0.24)]
    m = round_poly(GS(pts), 0.15)
    c.part(m, R_FUR, base=1 if far else 2, hi=1, sh=1, deep=1)
    # fur strokes
    for df in (-r * 0.35, 0.2, r * 0.45):
        st = pk._raster_line(G(fx + df, fy + r * 0.5), G(fx + df + 0.8, fy - r * 0.2), 1.0) & m
        c.rgb[st] = R_FUR['cols'][1 if not far else 0]


def draw_head(c: Canvas, B, head_tilt=0.0, look=0.0, bob=(0.0, 0.0), mouth_open=0.0):
    """Horned iron helm, fierce face, huge orange beard."""
    centre = B(1.2 + bob[0], 24.4 + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    # far horn (peeks above the helm)
    far_h = round_poly(HP([(1.8, 6.6), (3.2, 9.2), (5.0, 10.2), (6.2, 9.6), (5.0, 8.8), (3.8, 7.4), (3.0, 6.0)]), 0.0)
    c.part(far_h, R_BONE, base=1, hi=1, sh=1)

    # face
    face = ellipse(*G(*H(2.0, 0.2)), 4.3, 4.7)
    c.part(face, R_SKIN, base=2, hi=1, sh=1)
    # cheek shadow
    c.put(ellipse(*G(*H(1.4, -1.6)), 2.6, 1.8) & face, R_SKIN['cols'][1])

    # eye (angry: white + pupil under a heavy brow) + nose
    ey = 0.7 - look
    white = ellipse(*G(*H(4.2, ey)), 1.3, 1.05) & face
    c.fill(white, hexc('#fff6e6'))
    c.fill(pk.poly(HP([(4.3, ey + 0.7), (5.1, ey + 0.7), (5.1, ey - 0.5), (4.3, ey - 0.5)])) & face, hexc('#201a26'))
    brow = capsule(G(*H(2.2, ey + 2.1)), G(*H(5.8, ey + 1.3)), 0.75, 0.75) & face
    c.fill(brow, R_HAIR['cols'][0])
    nose = pk.poly(HP([(5.4, ey - 0.2), (6.4, ey - 0.4), (6.4, ey - 1.8), (5.4, ey - 1.6)])) & face
    c.part(nose, R_SKIN, base=2, hi=0, sh=1, flip_light=True)

    # beard: big hot-orange jaw mane with ragged bottom
    beard = round_poly(HP([
        (-2.4, 0.4), (-3.2, -2.2), (-2.6, -5.2), (-1.2, -4.4), (-0.4, -7.0), (0.8, -5.4),
        (2.0, -7.6), (3.0, -5.6), (4.4, -7.2), (4.9, -5.2), (6.0, -5.6), (5.9, -3.0),
        (5.2, -1.2), (3.6, -0.6), (1.6, -1.4), (-0.6, -0.4),
    ]), 0.1)
    c.part(beard, R_HAIR, base=2, hi=1, sh=1, deep=1)
    # beard strokes + moustache
    for (a, b) in (((1.2, -2.4), (0.6, -5.8)), ((2.8, -2.6), (2.6, -6.2)), ((4.4, -2.6), (4.8, -5.6))):
        st = pk._raster_line(G(*H(*a)), G(*H(*b)), 1.0) & beard
        c.rgb[st] = R_HAIR['cols'][1]
    mst = capsule(G(*H(2.4, -1.6)), G(*H(6.2, -1.8)), 0.85, 0.7) & beard
    c.put(mst, R_HAIR['cols'][3])
    if mouth_open > 0.2:
        mo = ellipse(*G(*H(4.2, -2.6 - mouth_open * 0.9)), 1.5, 0.7 + mouth_open * 0.7) & beard
        c.fill(mo, hexc('#2a1114'))

    # helm dome (iron) with bronze brow band and nose guard
    helm = round_poly(HP([
        (-5.4, 2.6), (-5.2, 6.2), (-3.0, 8.4), (0.8, 9.0), (4.2, 7.8), (6.2, 4.8),
        (6.4, 2.4), (3.0, 3.2), (-1.2, 3.2),
    ]), 0.15)
    c.part(helm, R_IRON, base=2, hi=1, sh=1, deep=1)
    # dome highlight
    hl = capsule(G(*H(-2.6, 7.6)), G(*H(2.4, 7.8)), 0.6, 0.6) & helm
    c.put(hl, R_IRON['cols'][4])
    band = capsule(G(*H(-5.2, 3.2)), G(*H(6.2, 3.0)), 0.95, 0.95) & helm
    c.part(band, R_BRONZE, base=2, hi=1, sh=1)
    # rivets on the band
    for fx in (-3.6, 0.2, 3.8):
        c.fill(ellipse(*G(*H(fx, 3.1)), 0.8, 0.8) & band, R_BRONZE['cols'][4])
    # nose guard
    ng = capsule(G(*H(5.8, 3.2)), G(*H(6.2, 0.6)), 0.8, 0.65) & (helm | face)
    c.part(ng, R_BRONZE, base=2, hi=1, sh=1)

    # near horn: sweeps out to the back and curls up
    horn = round_poly(HP([
        (-1.6, 5.6), (-3.4, 7.4), (-5.8, 8.2), (-7.8, 8.6), (-8.8, 9.2), (-9.0, 8.0),
        (-7.4, 6.6), (-5.2, 6.2), (-3.4, 5.6), (-2.6, 4.2),
    ]), 0.1)
    c.part(horn, R_BONE, base=2, hi=1, sh=1, deep=1)
    hridge = capsule(G(*H(-3.2, 7.0)), G(*H(-7.6, 8.2)), 0.55, 0.55) & horn
    c.put(hridge, R_BONE['cols'][4])
    ring = capsule(G(*H(-2.8, 4.8)), G(*H(-3.6, 6.2)), 1.4, 1.4)
    c.part(ring, R_BRONZE, base=2, hi=1, sh=1)


def draw_arm(c: Canvas, shoulder, target, far=False, hand=True, elbow_pref='down', fist=True):
    """Thick bare arm with bronze bracer and bare fist."""
    elbow = ik_pick(shoulder, target, 9.6, 9.2, elbow_pref)
    lb = 1 if far else 2
    # upper arm + elbow
    c.part(capsule(G(*shoulder), G(*elbow), 4.3, 3.8), R_SKIN, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*elbow), 3.6, 3.6), R_SKIN, base=lb, hi=1, sh=1)
    # forearm
    wrist = lerp(elbow, target, 0.86)
    c.part(capsule(G(*elbow), G(*wrist), 3.8, 3.3), R_SKIN, base=lb, hi=1, sh=1)
    # bronze bracer over the lower forearm
    br0 = lerp(elbow, wrist, 0.34)
    br1 = lerp(elbow, wrist, 0.92)
    c.part(capsule(G(*br0), G(*br1), 4.0, 3.8), R_BRONZE, base=lb, hi=1, sh=1)
    # bracer edges + rivet
    for t in (0.36, 0.90):
        e = lerp(elbow, wrist, t)
        c.put(ellipse(*G(*e), 3.9, 1.0), R_BRONZE['cols'][0] if t < 0.5 else R_BRONZE['cols'][1])
    rv = lerp(elbow, wrist, 0.62)
    c.put(ellipse(*G(rv[0] + 1.2, rv[1] + 0.4), 0.95, 0.95), R_BRONZE['cols'][4])
    # war-paint band on the upper arm
    wp = lerp(shoulder, elbow, 0.62)
    w = capsule(G(*lerp(shoulder, elbow, 0.52)), G(*lerp(shoulder, elbow, 0.72)), 3.9, 3.8)
    c.part(w & ~ellipse(*G(*elbow), 3.7, 3.7), R_HAIR, base=1 if far else 2, hi=1, sh=0)
    if hand:
        c.part(ellipse(*G(*target), 3.2, 3.1), R_SKIN, base=lb, hi=1, sh=1)
        c.put(ellipse(*G(target[0] + 1.1, target[1] + 1.0), 1.15, 0.95), R_SKIN['cols'][4 if not far else 3])
        # leather knuckle wrap
        kw = capsule(G(target[0] - 2.2, target[1] - 1.6), G(target[0] - 0.4, target[1] - 2.4), 0.9, 0.9)
        c.put(kw & ellipse(*G(*target), 3.2, 3.1), R_LEATHER_DK['cols'][2])
    return target


# ---------------------------------------------------------------------------
# Axes
# ---------------------------------------------------------------------------

AXE_BLADE = [(9.6, 0.6), (8.8, 4.4), (9.2, 6.6), (11.2, 7.5), (13.8, 7.5), (16.2, 6.6), (15.6, 4.0), (15.0, 0.8)]
AXE_SPIKE = [(11.6, -0.8), (12.6, -3.4), (13.8, -0.8)]


def draw_axe(c: Canvas, grip, angle_deg, far=False, length=14.5, flip=False):
    """Bearded war axe. grip in (f, h); angle = haft direction from grip to head (0 = forward, 90 = up).
    The cutting edge sits on the +v side (90 deg counter-clockwise from the haft direction);
    flip=True puts it on the -v side (used when the axe is raised so the edge faces forward)."""
    u = pdir(angle_deg)
    v = (-u[1], u[0])
    if flip:
        v = (-v[0], -v[1])

    def P(a, b):
        return (grip[0] + u[0] * a + v[0] * b, grip[1] + u[1] * a + v[1] * b)

    # pommel + haft + grip wrap
    c.part(ellipse(*G(*P(-5.6, 0.0)), 1.9, 1.9), R_BRONZE, base=1 if far else 2, hi=1, sh=1)
    c.part(capsule(G(*P(-5.4, 0.0)), G(*P(length, 0.0)), 1.45, 1.6), R_WOOD, base=2 if far else 3, hi=0, sh=1)
    c.part(capsule(G(*P(-1.8, 0.0)), G(*P(2.2, 0.0)), 1.95, 1.95), R_LEATHER_DK, base=2, hi=1, sh=1)
    # back spike + blade
    c.part(round_poly(GS([P(*q) for q in AXE_SPIKE]), 0.1), R_AXE, base=1 if far else 2, hi=1, sh=1)
    blade = round_poly(GS([P(*q) for q in AXE_BLADE]), 0.15)
    c.part(blade, R_AXE, base=1 if far else 2, hi=1, sh=1, deep=1)
    # bright cutting edge along the outer arc
    edge = capsule(G(*P(9.4, 6.4)), G(*P(16.0, 6.3)), 0.75, 0.75) & blade
    c.put(edge, R_AXE['cols'][4 if not far else 3])
    # bronze socket collar
    c.part(capsule(G(*P(10.6, 0.0)), G(*P(length - 0.2, 0.0)), 2.3, 2.3), R_BRONZE, base=1 if far else 2, hi=1, sh=1)
    c.fill(ellipse(*G(*P(12.4, 0.0)), 0.95, 0.95), R_BRONZE['cols'][4 if not far else 3])


def draw_slash(c: Canvas, pivot, r_out, a0, a1, band=7.0, tones=2, step=8.0, cols=None):
    """Crescent weapon smear between angles a0 and a1 (degrees, 0 = forward)."""
    cols = cols or (R_AXE['cols'][2], R_AXE['cols'][4])
    n = max(3, int(abs(a1 - a0) / step) + 2)

    def edge(t):
        return r_out * (0.97 - 0.12 * (1.0 - math.sin(math.pi * t)))

    def inner(t, frac):
        taper = math.sin(math.pi * t) ** 0.8
        return edge(t) - band * frac * taper

    layers = [(1.0, cols[0]), (0.42, cols[1])] if tones >= 2 else [(0.42, cols[1])]
    for frac, col in layers:
        for i in range(n - 1):
            t0, t1 = i / (n - 1), (i + 1) / (n - 1)
            aa0 = a0 + (a1 - a0) * t0
            aa1 = a0 + (a1 - a0) * t1
            d0, d1 = pdir(aa0), pdir(aa1)
            pts = [
                (pivot[0] + d0[0] * inner(t0, frac), pivot[1] + d0[1] * inner(t0, frac)),
                (pivot[0] + d0[0] * edge(t0), pivot[1] + d0[1] * edge(t0)),
                (pivot[0] + d1[0] * edge(t1), pivot[1] + d1[1] * edge(t1)),
                (pivot[0] + d1[0] * inner(t1, frac), pivot[1] + d1[1] * inner(t1, frac)),
            ]
            c.fill(pk.poly(GS(pts)), col)


def draw_flask(c: Canvas, pos, tilt=0.0):
    """Small red healing flask. pos = centre of the bottle in (f, h); tilt in degrees."""
    def P(df, dh):
        r = rot((df, dh), -tilt)
        return (pos[0] + r[0], pos[1] + r[1])

    body = round_poly(GS([P(-2.7, -3.2), P(2.7, -3.2), P(3.2, -0.7), P(2.5, 2.5), P(-2.5, 2.5), P(-3.2, -0.7)]), 0.3)
    c.part(body, R_FLASK, base=2, hi=1, sh=1, deep=1)
    neck = pk.poly(GS([P(-1.2, 2.3), P(1.2, 2.3), P(1.1, 4.0), P(-1.1, 4.0)]))
    c.part(neck, R_FLASK, base=2, hi=1, sh=1)
    cork = pk.poly(GS([P(-1.4, 3.8), P(1.4, 3.8), P(1.2, 5.3), P(-1.2, 5.3)]))
    c.part(cork, R_LEATHER, base=3, hi=1, sh=1)
    band = pk.poly(GS([P(-2.6, 0.0), P(2.6, 0.0), P(2.6, 1.1), P(-2.6, 1.1)])) & body
    c.part(band, R_BONE, base=2, hi=1, sh=1)
    glint = pk.poly(GS([P(-1.9, -2.3), P(-0.9, -2.3), P(-0.9, -0.9), P(-1.9, -0.9)])) & body
    c.fill(glint, R_FLASK['cols'][4])


# ---------------------------------------------------------------------------
# Frame assembly for upright poses
# ---------------------------------------------------------------------------

def build_upright(pose: dict) -> Canvas:
    c = Canvas()
    hip = pose.get('hip', (0.0, HIP_H))
    lean = pose.get('lean', 0.0)
    B = lambda fx, fy: add(hip, rot((fx, fy), lean))
    sway = pose.get('kilt_sway', (0.0, 0.0))
    lift = pose.get('kilt_lift', 0.0)
    wind = pose.get('kilt_wind', 0.0)

    # 1. back kilt flap (follows the hip anchor)
    an = B(0.0, 1.0)
    dk = (max(-6.0, min(4.0, an[0] - 0.0)), max(-3.0, min(3.0, an[1] - 30.5)))
    kb = draw_kilt_back.__defaults__
    bt = [(-1.6, 31.6), (-7.0, 31.2), (-8.4, 23.0), (-7.4, 14.6), (-4.2, 17.4), (-1.8, 15.4), (-0.8, 23.0)]
    out = []
    for f, h in bt:
        t = max(0.0, min(1.0, (31.6 - h) / 17.0))
        out.append((f + dk[0] + sway[0] * t - wind * t * 3.0, max(1.5, h + dk[1] + sway[1] * t + lift * t + wind * t * 1.6)))
    if pose.get('kilt', True):
        m = pk.poly(GS(out))
        c.part(m, R_KILT, base=1, hi=0, sh=1)
        hem = pk.poly(GS(sorted(out, key=lambda p: p[1])[:3])) & m
        c.put(hem, R_BRONZE['cols'][1])

    # 2. legs (back leg first)
    draw_leg(c, hip, pose.get('back_ankle', (-6.4, ANKLE_H)), pose.get('back_pitch', 0.0), far=True, hip_dx=-2.1)
    draw_leg(c, hip, pose.get('front_ankle', (6.2, ANKLE_H)), pose.get('front_pitch', 0.0), far=False, hip_dx=2.0)

    # 3. front kilt flap
    if pose.get('kilt', True):
        ft = [(-0.6, 32.6), (6.4, 31.8), (7.4, 23.5), (6.4, 15.6), (4.4, 18.4), (2.4, 14.4), (0.6, 17.6), (-0.8, 23.0)]
        out = []
        for f, h in ft:
            t = max(0.0, min(1.0, (32.6 - h) / 18.0))
            out.append((f + dk[0] + sway[0] * t - wind * t * 3.5, max(1.5, h + dk[1] + sway[1] * t + lift * t + wind * t * 1.8)))
        m = pk.poly(GS(out))
        c.part(m, R_KILT, base=2, hi=1, sh=1, deep=1)
        hem = pk.poly(GS(sorted(out, key=lambda p: p[1])[:5])) & m
        c.part(hem, R_BRONZE, base=2, hi=1, sh=1)
        for f, h in ((5.6, 24.0), (2.2, 24.4), (5.2, 19.4)):
            tt = (32.6 - h) / 18.0
            c.fill(ellipse(*G(f + dk[0] + sway[0] * tt, h + dk[1] + sway[1] * tt), 0.95, 0.95), R_BRONZE['cols'][3])
        fold = pk._raster_line(G(2.6 + dk[0], 30.6 + dk[1]), G(2.0 + dk[0] + sway[0] * 0.8, 18.6 + dk[1] + sway[1] * 0.8), 1.0) & m & ~hem
        c.rgb[fold] = R_KILT['cols'][1]

    # 4. torso
    Bt = draw_torso(c, hip, lean)

    # 5. far arm + far fur tuft + far axe (behind the torso)
    far_sh = B(-2.4, 17.2)
    far_axe = pose.get('far_axe', (-6.4, 43.0, 118.0))
    far_hand = pose.get('far_hand')
    if far_hand is None:
        far_hand = (far_axe[0], far_axe[1]) if far_axe is not None else B(-3.0, 6.0)
    far_elbow = pose.get('far_elbow', 'down')
    far_swing = pose.get('far_swing')
    draw_arm(c, far_sh, far_hand, far=True, hand=far_axe is not None, elbow_pref=far_elbow)
    if far_axe is not None:
        if far_swing is not None:
            draw_slash(c, (far_swing['pivot'][0], far_swing['pivot'][1]), far_swing['r_out'], far_swing['a0'], far_swing['a1'],
                       far_swing.get('band', 7.0), far_swing.get('tones', 2))
        draw_axe(c, (far_axe[0], far_axe[1]), far_axe[2], far=True, flip=bool(far_axe[3]) if len(far_axe) > 3 else False)
    far_tuft = pose.get('far_tuft', (-4.6, 18.6))
    draw_fur_tuft(c, B(*far_tuft), far=True)

    # 6. head
    draw_head(c, Bt, pose.get('head_tilt', 0.0), pose.get('look', 0.0), pose.get('head_bob', (0.0, 0.0)),
              pose.get('mouth_open', 0.0))

    # 7. near arm + near fur tuft + near axe + fist
    near_sh = B(4.8, 17.0)
    near_axe = pose.get('near_axe', (10.6, 33.0, -48.0))
    near_hand = pose.get('near_hand')
    if near_hand is None:
        near_hand = (near_axe[0], near_axe[1]) if near_axe is not None else pose.get('near_hand_fist', B(3.0, 6.0))
    near_elbow = pose.get('near_elbow', 'down')
    near_swing = pose.get('near_swing')
    draw_arm(c, near_sh, near_hand, far=False, hand=near_axe is None, elbow_pref=near_elbow)
    draw_fur_tuft(c, B(*pose.get('near_tuft', (5.4, 18.4))), far=False)
    if near_axe is not None:
        if near_swing is not None:
            draw_slash(c, (near_swing['pivot'][0], near_swing['pivot'][1]), near_swing['r_out'], near_swing['a0'], near_swing['a1'],
                       near_swing.get('band', 8.0), near_swing.get('tones', 2))
        draw_axe(c, (near_axe[0], near_axe[1]), near_axe[2], far=False, flip=bool(near_axe[3]) if len(near_axe) > 3 else False)
        c.part(ellipse(*G(near_hand[0] + 0.2, near_hand[1] + 0.2), 3.1, 3.0), R_SKIN, base=2, hi=1, sh=1)
        c.put(ellipse(*G(near_hand[0] + 1.1, near_hand[1] + 1.0), 1.1, 0.95), R_SKIN['cols'][4])

    if pose.get('flask') is not None:
        fl = pose['flask']
        draw_flask(c, (fl[0], fl[1]), fl[2])
        c.part(ellipse(*G(fl[0] + 0.5, fl[1] - 0.6), 2.8, 2.7), R_SKIN, base=2, hi=1, sh=1)
        c.put(ellipse(*G(fl[0] + 1.4, fl[1] - 1.2), 0.95, 0.85), R_SKIN['cols'][4])

    c.outline(OUTLINE)
    return c


# ---------------------------------------------------------------------------
# Lying pose (downed) — head to the right, face up
# ---------------------------------------------------------------------------

def draw_head_lying(c: Canvas, B, breath=0.0, eye_open=False):
    centre = B(1.2, 24.4 + breath * 0.4)
    head_tilt = -72.0

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    far_h = round_poly(HP([(1.8, 6.6), (3.2, 9.2), (5.0, 10.2), (6.2, 9.6), (5.0, 8.8), (3.8, 7.4), (3.0, 6.0)]), 0.0)
    c.part(far_h, R_BONE, base=1, hi=1, sh=1)
    face = ellipse(*G(*H(2.0, 0.2)), 4.3, 4.7)
    c.part(face, R_SKIN, base=2, hi=1, sh=1)
    c.put(ellipse(*G(*H(1.4, -1.6)), 2.6, 1.8) & face, R_SKIN['cols'][1])
    if eye_open:
        white = ellipse(*G(*H(4.2, 0.7)), 1.3, 1.05) & face
        c.fill(white, hexc('#fff6e6'))
        c.fill(pk.poly(HP([(4.3, 1.4), (5.1, 1.4), (5.1, 0.2), (4.3, 0.2)])) & face, hexc('#201a26'))
    else:
        lid = capsule(G(*H(3.2, 0.7)), G(*H(5.4, 0.7)), 0.5, 0.5) & face
        c.fill(lid, hexc('#2a181a'))
    brow = capsule(G(*H(2.2, 2.8)), G(*H(5.8, 2.0)), 0.75, 0.75) & face
    c.fill(brow, R_HAIR['cols'][0])
    beard = round_poly(HP([
        (-2.4, 0.4), (-3.2, -2.2), (-2.6, -5.2), (-1.2, -4.4), (-0.4, -7.0), (0.8, -5.4),
        (2.0, -7.6), (3.0, -5.6), (4.4, -7.2), (4.9, -5.2), (6.0, -5.6), (5.9, -3.0),
        (5.2, -1.2), (3.6, -0.6), (1.6, -1.4), (-0.6, -0.4),
    ]), 0.1)
    c.part(beard, R_HAIR, base=2, hi=1, sh=1, deep=1)
    helm = round_poly(HP([
        (-5.4, 2.6), (-5.2, 6.2), (-3.0, 8.4), (0.8, 9.0), (4.2, 7.8), (6.2, 4.8),
        (6.4, 2.4), (3.0, 3.2), (-1.2, 3.2),
    ]), 0.15)
    c.part(helm, R_IRON, base=2, hi=1, sh=1, deep=1)
    band = capsule(G(*H(-5.2, 3.2)), G(*H(6.2, 3.0)), 0.95, 0.95) & helm
    c.part(band, R_BRONZE, base=2, hi=1, sh=1)
    horn = round_poly(HP([
        (-1.6, 5.6), (-3.4, 7.4), (-5.8, 8.2), (-7.8, 8.6), (-8.8, 9.2), (-9.0, 8.0),
        (-7.4, 6.6), (-5.2, 6.2), (-3.4, 5.6), (-2.6, 4.2),
    ]), 0.1)
    c.part(horn, R_BONE, base=2, hi=1, sh=1, deep=1)


def build_lying(breath=0.0, sway=0.0, eye_open=False) -> Canvas:
    """Berserker lying on the floor (downed state). Head to the right, face up."""
    c = Canvas()

    # 1. fur pelt spread on the ground (backdrop)
    fur = [(-33.0, 4.4 + sway * 0.3), (-30.0, 8.2 + sway), (-25.0, 6.2), (-21.0, 8.4), (-16.0, 6.0), (-11.0, 8.0),
           (-5.0, 6.2), (2.0, 8.2), (9.0, 6.4), (14.0, 4.4), (12.0, 1.4), (-33.0, 1.4)]
    fm = pk.poly(GS(fur))
    c.part(fm, R_FUR, base=2, hi=1, sh=1, deep=1)
    for a, b in (((-25, 7.0), (-15, 3.6)), ((-12, 7.2), (-1, 3.6)), ((0, 7.0), (10, 4.2))):
        m2 = pk._raster_line(G(*a), G(*b), 1.0) & fm
        c.rgb[m2] = R_FUR['cols'][1]

    # 2. legs (far leg straight, near leg bent over it)
    draw_leg(c, (-4.5, 9.0), (-26.5, 6.8), 96.0, far=True, knee=(-15.0, 10.2))
    draw_leg(c, (-4.0, 7.8), (-21.5, 6.0), 102.0, far=False, knee=(-12.8, 11.0))

    # 3. torso lying on the back
    hip = (-4.5, 7.9 + breath * 0.3)
    lean = 84.0
    Bt = draw_torso(c, hip, lean)

    # 4. far arm: fist shows beyond the head
    far_sh = Bt(-2.4, 17.2)
    wrist = (27.0, 5.6 + breath * 0.3)
    c.part(capsule(G(*far_sh), G(*wrist), 3.7, 3.3), R_SKIN, base=1, hi=1, sh=1)
    c.part(ellipse(*G(wrist[0] + 2.2, wrist[1]), 3.0, 2.9), R_SKIN, base=1, hi=1, sh=1)

    # 5. head resting on the ground
    draw_head_lying(c, Bt, breath, eye_open)

    # 6. near arm resting across the chest
    near_sh = Bt(4.8, 17.0)
    draw_arm(c, near_sh, (3.6, 11.6 + breath * 0.8), far=False, hand=True, elbow_pref='up')
    draw_fur_tuft(c, Bt(5.2, 20.6), far=False)

    c.outline(OUTLINE)
    return c


# ---------------------------------------------------------------------------
# Preview sheet helper
# ---------------------------------------------------------------------------

def sheet(images: list[Image.Image], cols: int, zoom: int, bg=(14, 22, 38, 255)) -> Image.Image:
    rows = (len(images) + cols - 1) // cols
    cw, ch = pk.W * zoom, pk.H * zoom
    out = Image.new('RGBA', (cols * cw, rows * ch), bg)
    for i, im in enumerate(images):
        big = pk.upscale(im, zoom)
        x = (i % cols) * cw
        y = (i // cols) * ch
        out.alpha_composite(big, (x, y))
        out.paste((40, 60, 92, 255), (x, y, x + cw, y + 1))
        out.paste((40, 60, 92, 255), (x, y + ch - 1, x + cw, y + ch))
        out.paste((40, 60, 92, 255), (x, y, x + 1, y + ch))
        out.paste((40, 60, 92, 255), (x + cw - 1, y, x + cw, y + ch))
        gy = y + (OY + 1) * zoom
        out.paste((60, 86, 120, 255), (x + 4, gy, x + cw - 4, gy + 1))
    return out


if __name__ == '__main__':
    out_dir = Path(__file__).resolve().parent / '_preview'
    out_dir.mkdir(exist_ok=True)
    poses = {
        'idle0': {},
        'swing_mid': dict(lean=12.0, hip=(1.2, HIP_H - 1.5), front_ankle=(7.6, ANKLE_H), back_ankle=(-6.4, ANKLE_H),
                          near_axe=(12.4, 42.0, 4.0), near_swing=dict(pivot=(4.5, 45.0), r_out=30.0, a0=48.0, a1=-6.0, band=8.0, tones=2),
                          far_axe=(-5.0, 44.0, 130.0)),
        'roar': dict(lean=-6.0, hip=(0.0, HIP_H + 0.6), head_tilt=-10.0, mouth_open=1.0,
                     near_axe=(-2.0, 50.0, 96.0), far_axe=(-8.0, 49.0, 100.0), kilt_lift=0.8),
    }
    imgs = []
    for name, p in poses.items():
        c = build_upright(p)
        ys, xs = np.where(c.a)
        print(name, 'bbox x', xs.min(), xs.max(), 'y', ys.min(), ys.max(), 'h', ys.max() - ys.min() + 1)
        im = c.image()
        im.save(out_dir / f'{name}.png')
        imgs.append(im)
    sh = sheet(imgs, cols=3, zoom=5)
    sh.save(out_dir / 'sheet1.png')
    print('saved', out_dir / 'sheet1.png', sh.size)
