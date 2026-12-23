"""Realmbreakers — Bandit Commander enemy pixel-art frame builder (elite bandit officer).

Style: modern detailed pixel art (Metal Slug energy), 1x logical pixel grid,
96x96 frame cell, 72 px visible height, feet anchor (48, 88).
Authored facing right; left-facing frames are mirrored copies.

Look (docs/ART_DIRECTION.md - Bandit design language, 3 Sprite table, 4.2 Bandit ramp):
a tall, sharp veteran officer - crimson officer coat with a fitted waist, dark
lapel opening, two rows of brass buttons, brass-edged lapels, flared cuffs with
brass trim and pointed coat tails with brass hem trim; a darker crimson
half-cape streaming behind with a brass-trimmed ragged hem; a dark cavalier hat
with a curled wide brim, a brass band and round badge and a long crimson plume
with a cream tip; a brass gorget at the throat; brass-rimmed crimson epaulettes
with hanging brass fringe; a dark leather bandolier across the chest holding
three throwing knives and a dagger at the belt; a dark belt with a rectangular
brass buckle; dark trousers with a crimson side stripe and tall dark leather
boots with folded cuffs, brass buckle straps and pointed toes; dark leather
gloves. Face: sharp weathered old-raider face with a hat shadow over the brow,
angry brow, long thin nose, swept moustache with curled tips, pointed goatee,
jaw stubble, a duelling scar and a brass earring. Weapons: an officer's steel
cutlass with a curved blade, brass crossguard, knuckle bow and brass-wired dark
grip, and small throwing knives with leaf blades and brass guards.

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

OUTLINE = hexc('#1a1218')
FAR_IDLE = (-2.0, 31.4)
HIP_H = 33.2
ANKLE_H = 5.9

R_LEATHER = ramp('#241a15', '#46322a', '#6b4d38', '#94704c', '#b8926a')
R_LEATHER_DK = ramp('#1a1210', '#30221c', '#4a362b', '#68503d', '#86694f')
R_TROUSER = ramp('#181418', '#282228', '#3a3238', '#4e444c', '#645860')      # dark officer trousers
R_BOOT = ramp('#160f10', '#2a1c18', '#42302a', '#5c443a', '#7a5f50')         # tall dark boots
R_CRIMSON = ramp('#34151c', '#66202c', '#8f2f3c', '#cf4a4a', '#ee7d6a')      # coat, cape, plume
R_BRASS = ramp('#4a3210', '#7a5518', '#ad7c24', '#d7a53c', '#f3cf72')        # buttons, gorget, guard, buckles
R_STEEL = ramp('#2a2c33', '#555a61', '#868d92', '#b8c0c3', '#e9eeee')        # cutlass, knives
R_HAT = ramp('#1a1418', '#2c2228', '#43343c', '#5a4750', '#745e66')          # hat, belts, gloves, sheaths
R_CREAM = ramp('#8f7f60', '#b8a580', '#d9c8a0', '#efe2c0', '#fff6e0')        # plume tip
R_SKIN = ramp('#70402c', '#a3684a', '#c98c63', '#e6b088', '#f8d2ad')         # weathered tan
R_HAIR = ramp('#1c1310', '#33211a', '#4b3022', '#65422d', '#7f573a')         # moustache, goatee, brows
R_SMEAR = ramp('#6e7a8a', '#9fb0bc', '#cfdde4', '#eef6f8', '#ffffff')        # steel-white cutlass smear
R_SHOUT = ramp('#8a6a2a', '#b88f3c', '#dfb85a', '#f6dc96', '#fff6d8')        # rallying cry arcs


# ---------------------------------------------------------------------------
# Geometry helpers: (forward, height) -> frame pixel coordinates
# ---------------------------------------------------------------------------

OX, OY = 48, 88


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
    """Dark trouser leg with a crimson side stripe, tall dark leather boot, folded cuff, brass buckle, pointed toe."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, 13.9, 13.6, 'fwd')
    lb = 1 if far else 2
    thigh = capsule(G(*hj), G(*knee), 3.75, 3.2)
    c.part(thigh, R_TROUSER, base=lb, hi=1, sh=1)
    if not far:
        c.put(capsule(G(hj[0] + 0.8, hj[1] - 0.6), G(knee[0] + 0.6, knee[1] + 0.8), 0.75, 0.7) & thigh, R_CRIMSON['cols'][2])
    c.part(ellipse(*G(*knee), 3.15, 3.0), R_TROUSER, base=lb, hi=1, sh=1)
    shin = capsule(G(*knee), G(*ankle), 3.25, 2.85)
    c.part(shin, R_TROUSER, base=lb, hi=1, sh=1)
    # tall leather boot shaft from below the knee down
    b0, b1 = lerp(knee, ankle, 0.30), ankle
    shaft = capsule(G(*b0), G(*b1), 3.4, 2.75)
    c.part(shaft, R_BOOT, base=lb, hi=1, sh=1)
    c.put(capsule(G(b0[0] + 1.0, b0[1] - 1.0), G(b1[0] + 0.8, b1[1] + 2.0), 0.55, 0.5) & shaft, R_BOOT['cols'][4 if not far else 3])
    # folded boot cuff at the top
    c0, c1 = lerp(knee, ankle, 0.24), lerp(knee, ankle, 0.40)
    cuff = capsule(G(*c0), G(*c1), 3.65, 3.45)
    c.part(cuff, R_BOOT, base=lb, hi=1, sh=1, deep=1)
    c.put(capsule(G(c0[0] - 2.8, c0[1]), G(c1[0] - 2.6, c1[1]), 0.55, 0.5) & cuff, R_BOOT['cols'][0])
    c.put(capsule(G(c0[0] + 1.0, c0[1] - 0.6), G(c1[0] + 0.9, c1[1] - 0.4), 0.5, 0.45) & cuff, R_BOOT['cols'][4 if not far else 3])
    # dark strap with a small brass buckle at mid-shin
    s0, s1 = lerp(knee, ankle, 0.60), lerp(knee, ankle, 0.69)
    st = capsule(G(*s0), G(*s1), 3.2, 3.1)
    c.part(st, R_HAT, base=2, hi=1, sh=1)
    bp = lerp(knee, ankle, 0.645)
    c.fill(ellipse(*G(bp[0] + 2.1, bp[1]), 1.05, 1.05), R_BRASS['cols'][3 if not far else 2])
    c.put(ellipse(*G(bp[0] + 1.9, bp[1] + 0.35), 0.45, 0.45), R_BRASS['cols'][4 if not far else 3])
    # slim boot foot with a pointed toe
    pitch = math.radians(foot_pitch)

    def fpt(df, dh):
        x = df * math.cos(pitch) - dh * math.sin(pitch)
        y = df * math.sin(pitch) + dh * math.cos(pitch)
        return (ankle[0] + x, ankle[1] + y)

    foot = capsule(G(*fpt(-2.8, -1.9)), G(*fpt(6.4, -2.2)), 2.45, 1.65)
    c.part(foot, R_BOOT, base=lb, hi=1, sh=1)
    c.put(ellipse(*G(*fpt(5.4, -1.6)), 1.35, 0.8) & foot, R_BOOT['cols'][4 if not far else 3])
    # heel block + sole
    c.fill(capsule(G(*fpt(-3.1, -3.6)), G(*fpt(-1.3, -3.7)), 1.15, 1.1), hexc('#150d0c'))
    c.fill(capsule(G(*fpt(-0.6, -3.3)), G(*fpt(6.8, -3.4)), 0.85, 0.75), hexc('#150d0c'))
    c.put(ellipse(*G(*fpt(0.6, -0.2)), 0.75, 0.75), R_BRASS['cols'][3 if not far else 2])


def foot_low(pitch):
    """Lowest point of the boot, relative to the ankle height, at a given foot pitch (degrees)."""
    r = math.radians(pitch)
    lo = 0.0
    for df, dh, rad in ((-3.1, -3.6, 1.15), (-1.3, -3.7, 1.1), (-0.6, -3.3, 0.85), (6.8, -3.4, 0.75), (6.4, -2.2, 1.65)):
        y = df * math.sin(r) + dh * math.cos(r)
        lo = min(lo, y - rad)
    return lo


def draw_cape(c: Canvas, hip, lean, sway=(0.0, 0.0), wind=0.0):
    """Crimson officer half-cape (darker than the coat) with folds and a brass-trimmed ragged hem, streaming behind."""
    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))
    an = B(-3.2, 15.4)

    def T(f, h):
        d = min(1.0, max(0.0, (-2.6 - f) / 11.0))
        return (an[0] + f + sway[0] * d - wind * d * 5.0, an[1] + h + sway[1] * d + wind * d * 2.2)

    cape = poly(GS([T(-1.2, 1.8), T(-4.4, 3.0), T(-8.6, 1.4), T(-12.6, -3.6), T(-16.0, -10.4), T(-14.2, -9.6),
                    T(-13.6, -13.6), T(-11.2, -10.6), T(-9.4, -14.0), T(-7.6, -10.2), T(-5.6, -12.4), T(-4.8, -8.6),
                    T(-2.8, -9.4), T(-1.0, -5.0), T(0.8, 0.0)]))
    c.part(cape, R_CRIMSON, base=1, hi=1, sh=1)
    # folds
    for f0, h0, f1, h1 in ((-2.4, -1.0, -9.6, -10.6), (-4.2, 0.2, -12.6, -9.4), (-1.2, 0.6, -4.6, -7.6)):
        c.put(capsule(G(*T(f0, h0)), G(*T(f1, h1)), 0.6, 0.5) & cape, R_CRIMSON['cols'][0])
    c.put(capsule(G(*T(-4.6, 2.2)), G(*T(-10.6, -5.6)), 0.6, 0.5) & cape, R_CRIMSON['cols'][3])
    c.put(capsule(G(*T(-2.2, 1.6)), G(*T(-7.6, -4.8)), 0.5, 0.45) & cape, R_CRIMSON['cols'][3])
    c.put(capsule(G(*T(-6.0, 1.2)), G(*T(-12.2, -6.6)), 0.7, 0.6) & cape, R_CRIMSON['cols'][4])
    # brass trim along the trailing hem
    c.put(capsule(G(*T(-14.2, -11.8)), G(*T(-10.0, -13.6)), 0.6, 0.5) & cape, R_BRASS['cols'][2])
    c.put(capsule(G(*T(-15.6, -10.2)), G(*T(-14.6, -12.8)), 0.6, 0.5) & cape, R_BRASS['cols'][3])
    c.put(capsule(G(*T(-8.2, -10.4)), G(*T(-7.4, -12.2)), 0.55, 0.5) & cape, R_BRASS['cols'][2])


def draw_coat_skirt(c: Canvas, hip, lean, sway=(0.0, 0.0)):
    """Coat tails below the belt: flaring back tail and a pointed front panel, crimson with brass hem trim."""
    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))

    def P(points):
        out = []
        for fx, fy in points:
            d = min(1.0, max(0.0, (-fy) / 11.0))
            q = (fx + sway[0] * d, fy + sway[1] * d * 0.4)
            out.append(G(*B(q[0], q[1])))
        return out

    # back tail behind the legs
    back = poly(P([(-4.6, -1.0), (-6.8, -4.6), (-10.2, -10.8), (-8.6, -10.4), (-7.8, -12.4), (-6.4, -9.4), (-4.4, -10.6),
                   (-2.6, -7.0), (-1.6, -2.4)]))
    c.part(back, R_CRIMSON, base=1, hi=1, sh=1)
    c.put(capsule(G(*B(-7.4, -10.6)), G(*B(-9.8, -10.4)), 0.55, 0.5) & back, R_BRASS['cols'][2])
    c.put(capsule(G(*B(-2.6, -3.0)), G(*B(-6.6, -9.0)), 0.55, 0.5) & back, R_CRIMSON['cols'][0])
    # pointed front panel with brass hem trim
    front = poly(P([(0.4, -0.8), (5.2, -0.8), (6.4, -4.2), (7.6, -8.4), (8.2, -11.8), (6.8, -9.6), (5.4, -11.6),
                    (4.0, -8.0), (2.2, -9.4), (1.2, -5.0)]))
    c.part(front, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(4.4, -1.4)), G(*B(5.6, -9.8)), 0.6, 0.5) & front, R_CRIMSON['cols'][1])
    c.put(capsule(G(*B(1.8, -2.2)), G(*B(3.2, -7.6)), 0.55, 0.5) & front, R_CRIMSON['cols'][3])
    c.put(capsule(G(*B(6.6, -8.8)), G(*B(8.0, -11.4)), 0.55, 0.5) & front, R_BRASS['cols'][3])
    c.put(capsule(G(*B(2.4, -8.2)), G(*B(4.0, -9.4)), 0.5, 0.45) & front, R_BRASS['cols'][2])
    c.put(capsule(G(*B(4.2, -8.4)), G(*B(5.6, -11.0)), 0.5, 0.45) & front, R_BRASS['cols'][2])


def draw_torso(c: Canvas, hip, lean):
    """Crimson officer coat, lapels, brass buttons, knife bandolier, brass gorget, belt with brass buckle. Returns B."""
    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))

    # 1. coat body
    coat = round_poly(GS([B(-4.8, -1.6), B(-6.0, 3.6), B(-6.6, 9.0), B(-5.8, 14.0), B(-3.2, 17.4), B(0.6, 17.8),
                          B(4.6, 15.6), B(6.2, 11.0), B(6.0, 5.4), B(5.0, -1.6)]), 0.25)
    c.part(coat, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-5.6, 12.0)), G(*B(-4.8, 1.2)), 0.9, 0.8) & coat, R_CRIMSON['cols'][1])
    c.put(capsule(G(*B(5.4, 12.4)), G(*B(5.0, 3.2)), 0.75, 0.7) & coat, R_CRIMSON['cols'][3])
    c.put(capsule(G(*B(1.8, 15.8)), G(*B(4.2, 15.0)), 0.6, 0.55) & coat, R_CRIMSON['cols'][4])
    c.put(capsule(G(*B(-2.6, 8.0)), G(*B(-3.0, 2.6)), 0.55, 0.5) & coat, R_CRIMSON['cols'][0])
    # 2. dark lapel opening with brass-edged lapels
    shirt = poly(GS([B(0.8, 17.6), B(4.4, 16.0), B(3.2, 10.4), B(1.4, 11.2)])) & coat
    c.part(shirt, R_HAT, base=1, hi=1, sh=1)
    c.put(capsule(G(*B(0.8, 17.2)), G(*B(1.4, 11.2)), 0.6, 0.55) & coat, R_BRASS['cols'][2])
    c.put(capsule(G(*B(4.6, 15.8)), G(*B(3.2, 10.4)), 0.55, 0.5) & coat, R_BRASS['cols'][3])
    # 3. two rows of brass buttons
    for fx, fy in ((2.2, 14.2), (2.4, 12.2), (2.6, 10.2), (2.8, 8.2), (4.8, 13.4), (5.0, 11.4), (5.2, 9.4)):
        c.fill(ellipse(*G(*B(fx, fy)), 0.85, 0.85) & coat, R_BRASS['cols'][3])
        c.put(ellipse(*G(*B(fx - 0.2, fy + 0.3)), 0.42, 0.42) & coat, R_BRASS['cols'][4])
        c.put(ellipse(*G(*B(fx + 0.2, fy - 0.35)), 0.35, 0.35) & coat, R_BRASS['cols'][0])
    # 4. dark bandolier across the chest holding three throwing knives
    strap = capsule(G(*B(-4.8, 15.8)), G(*B(4.8, 2.2)), 1.3, 1.3) & coat
    c.part(strap, R_HAT, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(-4.2, 15.2)), G(*B(4.0, 3.4)), 0.45, 0.45) & strap, R_HAT['cols'][4])
    for t in (0.18, 0.36, 0.54):
        p = lerp(B(-4.8, 15.8), B(4.8, 2.2), t)
        h = (p[0] - 1.2, p[1] + 2.2)
        c.part(capsule(G(p[0] + 0.4, p[1] - 0.8), G(*h), 0.95, 0.85), R_HAT, base=3, hi=1, sh=1)
        c.fill(ellipse(*G(h[0] - 0.15, h[1] + 0.65), 0.95, 0.95), R_BRASS['cols'][3])
        c.put(ellipse(*G(h[0] - 0.35, h[1] + 0.85), 0.42, 0.42), R_BRASS['cols'][4])
    # 5. brass gorget at the throat
    g0 = capsule(G(*B(-2.4, 16.6)), G(*B(3.6, 17.0)), 1.8, 1.65)
    c.part(g0, R_BRASS, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(-1.8, 17.6)), G(*B(2.8, 17.9)), 0.55, 0.5) & g0, R_BRASS['cols'][4])
    c.put(capsule(G(*B(-2.0, 15.8)), G(*B(3.2, 16.1)), 0.55, 0.5) & g0, R_BRASS['cols'][0])
    # 6. dark belt, rectangular brass buckle, short dagger at the back hip
    belt = poly(GS([B(-5.4, 0.8), B(5.8, 1.0), B(5.6, 3.6), B(-5.2, 3.2)]))
    c.part(belt, R_HAT, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(-4.6, 3.2)), G(*B(5.0, 3.4)), 0.5, 0.45) & belt, R_HAT['cols'][4])
    buckle = round_poly(GS([B(2.2, 0.6), B(5.2, 0.8), B(5.0, 3.8), B(2.0, 3.6)]), 0.1)
    c.part(buckle, R_BRASS, base=3, hi=1, sh=1)
    c.fill(round_poly(GS([B(2.9, 1.4), B(4.3, 1.5), B(4.2, 3.0), B(2.8, 2.9)]), 0.0), R_BRASS['cols'][1])
    c.fill(ellipse(*G(*B(3.6, 2.2)), 0.6, 0.6), R_BRASS['cols'][4])
    c.put(ellipse(*G(*B(4.4, 3.4)), 0.55, 0.45) & buckle, R_BRASS['cols'][4])
    # short dagger at the back hip
    c.part(capsule(G(*B(-4.6, 0.2)), G(*B(-5.4, 3.6)), 0.95, 0.85), R_HAT, base=3, hi=1, sh=1)
    c.fill(ellipse(*G(*B(-5.5, 4.1)), 1.15, 1.15), R_BRASS['cols'][3])
    c.put(ellipse(*G(*B(-5.7, 4.3)), 0.5, 0.5), R_BRASS['cols'][4])
    return B


def draw_arm(c: Canvas, shoulder, target, far=False, hand=True, elbow_pref='down', cuff=True):
    """Crimson coat sleeve with a flared brass-trimmed cuff and a dark leather glove."""
    elbow = ik_pick(shoulder, target, 8.6, 8.2, elbow_pref)
    lb = 2
    ua = capsule(G(*shoulder), G(*elbow), 3.35, 2.95)
    c.part(ua, R_CRIMSON, base=lb, hi=1, sh=1)
    if far:
        c.put(capsule(G(shoulder[0] - 1.6, shoulder[1] - 1.0), G(elbow[0] - 1.4, elbow[1]), 0.6, 0.5) & ua, R_CRIMSON['cols'][0])
    c.part(ellipse(*G(*elbow), 2.95, 2.8), R_CRIMSON, base=lb, hi=1, sh=1)
    wrist = lerp(elbow, target, 0.86)
    fa = capsule(G(*elbow), G(*wrist), 2.95, 2.35)
    c.part(fa, R_CRIMSON, base=lb, hi=1, sh=1)
    a0, a1 = lerp(elbow, wrist, 0.18), lerp(elbow, wrist, 0.48)
    c.put(capsule(G(a0[0] + 0.9, a0[1]), G(a1[0] + 0.9, a1[1]), 0.55, 0.5) & fa, R_CRIMSON['cols'][4 if not far else 3])
    if far:
        c.put(capsule(G(elbow[0] - 1.5, elbow[1]), G(wrist[0] - 1.3, wrist[1]), 0.55, 0.5) & fa, R_CRIMSON['cols'][0])
    if cuff:
        k0, k1 = lerp(elbow, wrist, 0.54), lerp(elbow, wrist, 0.82)
        cf = capsule(G(*k0), G(*k1), 3.25, 3.1)
        c.part(cf, R_CRIMSON, base=lb, hi=1, sh=1, deep=1)
        tp0, tp1 = lerp(elbow, wrist, 0.79), lerp(elbow, wrist, 0.90)
        trim = capsule(G(*tp0), G(*tp1), 3.2, 3.05)
        c.part(trim, R_BRASS, base=2, hi=1, sh=1)
        c.put(capsule(G(tp0[0] + 1.0, tp0[1] - 0.4), G(tp1[0] + 1.0, tp1[1] - 0.4), 0.5, 0.45) & trim, R_BRASS['cols'][4])
    if hand:
        c.part(ellipse(*G(*target), 2.6, 2.5), R_HAT, base=3, hi=1, sh=1)
        c.put(ellipse(*G(target[0] + 0.8, target[1] + 0.8), 0.95, 0.8), R_HAT['cols'][4])
        for dx in (0.6, 1.7):
            c.put(capsule(G(target[0] + dx, target[1] + 2.6), G(target[0] + dx + 0.2, target[1] + 1.0), 0.4, 0.4), R_HAT['cols'][0])
    return target


def draw_epaulette(c: Canvas, pos, far=False):
    """Crimson shoulder board with a brass rim and button and hanging brass bullion fringe."""
    for k, df in enumerate((-2.6, -1.0, 0.6, 2.2)):
        x0, y0 = pos[0] + df, pos[1] - 1.1
        c.part(capsule(G(x0, y0), G(x0 + df * 0.12, y0 - 2.9 + 0.3 * (k % 2)), 0.85, 0.65), R_BRASS, base=1 if far else 2, hi=1, sh=1)
    pad = ellipse(*G(pos[0], pos[1] + 0.4), 4.1, 2.5)
    c.part(pad, R_CRIMSON, base=1 if far else 2, hi=1, sh=1, deep=0 if far else 1)
    c.put(capsule(G(pos[0] - 3.2, pos[1] + 1.8), G(pos[0] + 3.0, pos[1] + 1.7), 0.6, 0.55) & pad, R_BRASS['cols'][3 if not far else 2])
    c.fill(ellipse(*G(pos[0] + 0.4, pos[1] + 0.6), 0.85, 0.85) & pad, R_BRASS['cols'][3])
    c.put(ellipse(*G(pos[0] + 0.3, pos[1] + 0.85), 0.38, 0.38) & pad, R_BRASS['cols'][4])


# ---------------------------------------------------------------------------
# Weapons: officer's cutlass, throwing knife, smear, rallying-cry arcs
# ---------------------------------------------------------------------------

def draw_sabre(c: Canvas, grip, angle_deg):
    """Officer's cutlass: curved steel blade, brass crossguard, knuckle bow and brass-wired dark grip.
    grip in (f, h); angle 0 = blade points forward, 90 = up."""
    u = pdir(angle_deg)
    v = (-u[1], u[0])

    def P(a, b):
        return (grip[0] + u[0] * a + v[0] * b, grip[1] + u[1] * a + v[1] * b)

    # pommel + wrapped grip
    c.part(ellipse(*G(*P(-3.9, 0.0)), 1.55, 1.55), R_BRASS, base=3, hi=1, sh=1)
    c.put(ellipse(*G(*P(-4.1, 0.4)), 0.7, 0.65), R_BRASS['cols'][4])
    grip_m = capsule(G(*P(-3.2, 0.0)), G(*P(0.2, 0.0)), 1.3, 1.4)
    c.part(grip_m, R_HAT, base=2, hi=1, sh=1)
    for a in (-2.5, -1.7, -0.9):
        c.put(capsule(G(*P(a - 0.15, -1.2)), G(*P(a + 0.15, 1.2)), 0.42, 0.42) & grip_m, R_BRASS['cols'][3])
    # brass knuckle bow from the pommel to the crossguard
    for q0, q1 in (((-3.6, -0.8), (-2.6, -2.8)), ((-2.6, -2.8), (-0.2, -3.0)), ((-0.2, -3.0), (0.9, -2.0))):
        c.part(capsule(G(*P(*q0)), G(*P(*q1)), 0.85, 0.85), R_BRASS, base=2, hi=1, sh=1)
    c.put(ellipse(*G(*P(-0.6, -3.0)), 0.55, 0.55), R_BRASS['cols'][4])
    # curved blade (curves toward +v, cutting edge on the outer -v side)
    blade_pts = [(1.8, 0.1, 1.4), (5.6, 0.8, 1.7), (9.6, 1.3, 1.9), (13.6, 1.2, 1.85), (17.0, 0.3, 1.5), (19.8, -1.4, 0.5)]
    blade = None
    for i in range(len(blade_pts) - 1):
        a, b = blade_pts[i], blade_pts[i + 1]
        seg = capsule(G(*P(a[0], a[1])), G(*P(b[0], b[1])), a[2], b[2])
        c.part(seg, R_STEEL, base=2, hi=1, sh=1)
        blade = seg if blade is None else (blade | seg)
    # bright cutting edge on the outer side, spine shadow on the inner side
    c.put(capsule(G(*P(2.6, -0.7)), G(*P(15.4, -0.1)), 0.6, 0.5) & blade, R_STEEL['cols'][4])
    c.put(capsule(G(*P(5.0, 2.4)), G(*P(14.6, 2.5)), 0.55, 0.5) & blade, R_STEEL['cols'][1])
    c.put(ellipse(*G(*P(17.6, -0.5)), 1.1, 0.6) & blade, R_STEEL['cols'][4])
    c.put(ellipse(*G(*P(11.0, 2.2)), 2.2, 0.6) & blade, R_STEEL['cols'][3])
    # brass crossguard
    c.part(capsule(G(*P(0.6, -2.5)), G(*P(0.9, 2.6)), 1.05, 0.95), R_BRASS, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(*P(0.9, 2.7)), 1.0, 1.0), R_BRASS['cols'][3])
    c.fill(ellipse(*G(*P(0.6, -2.4)), 0.95, 0.95), R_BRASS['cols'][1])
    c.put(ellipse(*G(*P(0.8, 1.4)), 0.5, 0.6), R_BRASS['cols'][4])


def draw_knife(c: Canvas, hand, angle_deg, length=8.2, blur=False):
    """Throwing knife: dark grip, brass pommel and guard, leaf steel blade. hand = centre of the grip."""
    u = pdir(angle_deg)
    v = (-u[1], u[0])

    def P(a, b):
        return (hand[0] + u[0] * a + v[0] * b, hand[1] + u[1] * a + v[1] * b)

    c.part(capsule(G(*P(-2.2, 0.0)), G(*P(0.6, 0.0)), 1.05, 1.1), R_HAT, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(*P(-2.4, 0.0)), 0.95, 0.95), R_BRASS['cols'][3])
    c.part(capsule(G(*P(0.9, -1.5)), G(*P(0.9, 1.5)), 0.65, 0.65), R_BRASS, base=2, hi=1, sh=1)
    c.part(capsule(G(*P(1.4, 0.0)), G(*P(length - 2.2, 0.0)), 1.25, 1.05), R_STEEL, base=2, hi=1, sh=1)
    c.part(capsule(G(*P(length - 2.4, 0.0)), G(*P(length, 0.0)), 1.05, 0.3), R_STEEL, base=3, hi=1, sh=0)
    c.put(capsule(G(*P(2.2, -0.75)), G(*P(length - 2.6, -0.6)), 0.42, 0.38), R_STEEL['cols'][4])
    if blur:
        for off, ln in ((-1.8, 5.0), (0.0, 6.4), (1.8, 4.6)):
            c.part(capsule(G(*P(-2.6, off)), G(*P(-2.6 - ln, off * 0.9)), 0.42, 0.3), R_STEEL, base=3, hi=1, sh=0)


def draw_slash(c: Canvas, pivot, r_out, a0, a1, band=11.0, tones=2, step=8.0):
    """Steel-white cutlass smear between angles a0 and a1 (degrees, 0 = forward, 90 = up)."""
    n = max(3, int(abs(a1 - a0) / step) + 2)

    def edge(t):
        return r_out * (0.97 - 0.12 * (1.0 - math.sin(math.pi * t)))

    def inner(t, frac):
        taper = math.sin(math.pi * t) ** 0.8
        return edge(t) - band * frac * taper

    layers = [(1.0, R_SMEAR['cols'][3]), (0.42, R_SMEAR['cols'][4])] if tones >= 2 else [(0.42, R_SMEAR['cols'][4])]
    if tones >= 3:
        layers = [(1.0, R_SMEAR['cols'][2]), (0.66, R_SMEAR['cols'][3]), (0.36, R_SMEAR['cols'][4])]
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
            c.fill(poly(GS(pts)), col)


def draw_shout(c: Canvas, spec):
    """Sound-wave arcs for the Rallying Cry: arcs round `centre`, one per radius in spec['radii'], spanning a0..a1."""
    centre = spec['centre']
    a0, a1 = spec['a0'], spec['a1']
    band = spec.get('band', 2.0)
    for r in spec['radii']:
        n = max(3, int(abs(a1 - a0) / 10.0) + 2)
        for frac, col in ((1.0, R_SHOUT['cols'][3]), (0.42, R_SHOUT['cols'][4])):
            for i in range(n - 1):
                t0, t1 = i / (n - 1), (i + 1) / (n - 1)
                aa0 = a0 + (a1 - a0) * t0
                aa1 = a0 + (a1 - a0) * t1
                tp0 = math.sin(math.pi * t0) ** 0.7
                tp1 = math.sin(math.pi * t1) ** 0.7
                d0, d1 = pdir(aa0), pdir(aa1)
                r_in0, r_in1 = r - band * frac * tp0, r - band * frac * tp1
                pts = [(centre[0] + d0[0] * r_in0, centre[1] + d0[1] * r_in0), (centre[0] + d0[0] * r, centre[1] + d0[1] * r),
                       (centre[0] + d1[0] * r, centre[1] + d1[1] * r), (centre[0] + d1[0] * r_in1, centre[1] + d1[1] * r_in1)]
                c.fill(poly(GS(pts)), col)


# ---------------------------------------------------------------------------
# Hat with plume and head
# ---------------------------------------------------------------------------

def draw_hat(c: Canvas, origin, tilt=0.0, plume=(0.0, 0.0), show_plume=True):
    """Dark cavalier hat: curled wide brim, crown, brass band and badge, long crimson plume with a cream tip.
    origin = brim centre in world (f, h); tilt uses the head_tilt convention."""
    def Q(fx, fy):
        r = rot((fx, fy), -tilt)
        return (origin[0] + r[0], origin[1] + r[1])

    def QP(points):
        return [G(*Q(fx, fy)) for fx, fy in points]

    sx, sy = plume
    if show_plume:
        # plume: sweeps back from the crown and tumbles down, crimson with a cream tip
        seg = [(-4.0, 3.8, 1.9), (-7.2 + sx * 0.25, 4.8 + sy * 0.25, 2.0), (-10.6 + sx * 0.55, 4.2 + sy * 0.5, 1.8),
               (-13.4 + sx * 0.85, 1.8 + sy * 0.8, 1.45), (-15.0 + sx * 1.1, -1.4 + sy * 1.0, 1.1)]
        for i in range(len(seg) - 1):
            a, b = seg[i], seg[i + 1]
            c.part(capsule(G(*Q(a[0], a[1])), G(*Q(b[0], b[1])), a[2], b[2]), R_CRIMSON, base=2, hi=1, sh=1)
        tip_a = seg[-1]
        tip_b = (-15.8 + sx * 1.3, -3.8 + sy * 1.1, 0.55)
        c.part(capsule(G(*Q(tip_a[0], tip_a[1])), G(*Q(tip_b[0], tip_b[1])), 1.2, 0.55), R_CREAM, base=2, hi=1, sh=1)
        c.part(capsule(G(*Q(-12.2 + sx * 0.72, 3.0 + sy * 0.68)), G(*Q(-14.0 + sx * 0.95, 0.6 + sy * 0.9)), 1.0, 0.6), R_CREAM, base=1, hi=1, sh=0)
        # shaft highlight, shadow line and barb strokes
        c.put(capsule(G(*Q(-5.6 + sx * 0.1, 5.4 + sy * 0.1)), G(*Q(-12.8 + sx * 0.78, 2.8 + sy * 0.72)), 0.55, 0.5), R_CRIMSON['cols'][4])
        c.put(capsule(G(*Q(-6.8 + sx * 0.2, 3.6 + sy * 0.2)), G(*Q(-11.8 + sx * 0.62, 2.6 + sy * 0.56)), 0.55, 0.5), R_CRIMSON['cols'][1])
        for fx, fy in ((-5.6, 6.4), (-8.6, 6.2), (-11.2, 5.0), (-4.6, 3.4), (-7.4, 3.2)):
            d = ((-fx) / 8.0)
            c.put(ellipse(*G(*Q(fx + sx * 0.4 * d, fy + sy * 0.4 * d)), 0.8, 0.45), R_CRIMSON['cols'][1 if fy < 5 else 3])

    # wide brim, back edge curled up
    brim = round_poly(QP([(-9.8, -0.6), (-8.8, 0.6), (-5.2, 0.2), (-1.0, -0.2), (3.6, -0.3), (7.8, 0.2), (11.2, 1.0),
                          (11.8, 0.0), (8.2, -0.9), (3.8, -1.3), (-1.0, -1.3), (-5.8, -0.9), (-9.2, -1.6)]), 0.2)
    c.part(brim, R_HAT, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*Q(1.0, 0.3)), G(*Q(9.8, 0.7)), 0.55, 0.45) & brim, R_HAT['cols'][4])
    c.put(capsule(G(*Q(-8.6, 0.2)), G(*Q(-1.4, -0.4)), 0.5, 0.5) & brim, R_HAT['cols'][3])
    c.put(capsule(G(*Q(0.4, -0.9)), G(*Q(8.6, -0.6)), 0.65, 0.5) & brim, R_HAT['cols'][0])
    c.put(capsule(G(*Q(-7.6, -1.0)), G(*Q(-3.0, -0.8)), 0.5, 0.45) & brim, R_HAT['cols'][0])

    # tall crown, slightly wider at the top
    crown = round_poly(QP([(-4.6, 0.2), (-4.4, 3.4), (-3.2, 5.8), (-1.2, 6.9), (1.6, 7.0), (3.8, 5.9), (4.9, 3.4), (5.0, 0.2)]), 0.2)
    c.part(crown, R_HAT, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*Q(-2.4, 5.8)), G(*Q(2.2, 6.0)), 0.55, 0.5) & crown, R_HAT['cols'][3])
    c.put(capsule(G(*Q(-3.8, 3.8)), G(*Q(-3.0, 5.8)), 0.55, 0.5) & crown, R_HAT['cols'][3])
    c.put(capsule(G(*Q(-3.6, 1.2)), G(*Q(-3.2, 3.6)), 0.6, 0.5) & crown, R_HAT['cols'][1])
    c.put(capsule(G(*Q(4.0, 3.0)), G(*Q(4.2, 4.8)), 0.5, 0.45) & crown, R_HAT['cols'][1])
    # brass hat band and round badge at the front
    band = capsule(G(*Q(-4.8, 2.2)), G(*Q(5.0, 2.2)), 0.8, 0.8) & crown
    c.part(band, R_BRASS, base=2, hi=1, sh=1)
    c.put(capsule(G(*Q(-3.8, 2.7)), G(*Q(1.4, 2.7)), 0.4, 0.4) & band, R_BRASS['cols'][4])
    c.put(capsule(G(*Q(-3.4, 1.8)), G(*Q(2.6, 1.8)), 0.4, 0.4) & band, R_BRASS['cols'][0])
    badge = ellipse(*G(*Q(3.1, 3.3)), 1.25, 1.5)
    c.part(badge, R_BRASS, base=3, hi=1, sh=1)
    c.put(ellipse(*G(*Q(3.3, 3.7)), 0.55, 0.55), R_BRASS['cols'][4])
    c.fill(ellipse(*G(*Q(3.1, 2.9)), 0.4, 0.45), R_BRASS['cols'][0])
    c.put(ellipse(*G(*Q(3.6, 2.1)), 0.45, 0.4) & badge, R_BRASS['cols'][2])
    # brass plume socket at the back of the crown
    c.fill(ellipse(*G(*Q(-4.2, 3.7)), 1.15, 1.05), R_BRASS['cols'][2])
    c.put(ellipse(*G(*Q(-4.4, 4.2)), 0.55, 0.45), R_BRASS['cols'][4])
    c.fill(ellipse(*G(*Q(-4.2, 3.8)), 0.5, 0.45), R_BRASS['cols'][0])


def draw_head(c: Canvas, B, head_tilt=0.0, mouth=0, look=0.0, bob=(0.0, 0.0), plume=(0.0, 0.0), hat=True):
    """Sharp veteran face: hat shadow, angry brow, long nose, swept moustache, pointed goatee, scar, brass earring."""
    centre = B(1.6 + bob[0], 27.0 + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    # 1. neck
    n0, n1 = B(0.4, 17.0), H(0.6, -5.6)
    c.part(capsule(G(*n0), G(*n1), 2.9, 2.7), R_SKIN, base=1, hi=1, sh=1)
    c.put(capsule(G(n0[0] + 1.2, n0[1]), G(n1[0] + 1.0, n1[1] + 2.0), 0.55, 0.5), R_SKIN['cols'][3])

    # 2. face: lean, sharp jaw
    face = round_poly(HP([(-2.8, 3.0), (0.0, 5.2), (2.6, 5.0), (4.4, 2.8), (5.2, 0.0), (5.0, -2.6), (4.0, -5.0),
                          (2.2, -6.4), (-0.6, -5.6), (-2.8, -2.6)]), 0.2)
    c.part(face, R_SKIN, base=2, hi=1, sh=1, deep=1)
    # ear with a small brass earring
    c.part(ellipse(*G(*H(-2.3, -0.8)), 1.4, 1.9), R_SKIN, base=1, hi=1, sh=1)
    c.fill(ellipse(*G(*H(-2.0, -0.8)), 0.6, 0.95), R_SKIN['cols'][0])
    c.part(ellipse(*G(*H(-2.5, -2.5)), 0.9, 0.9), R_BRASS, base=3, hi=1, sh=1)
    c.put(ellipse(*G(*H(-2.7, -2.7)), 0.4, 0.4), R_BRASS['cols'][4])
    # thin shadow under the hat brim across the brow
    c.put(capsule(G(*H(-2.4, 4.2)), G(*H(4.8, 3.7)), 0.65, 0.6) & face, R_SKIN['cols'][1])
    # cheek and jaw highlights
    c.put(ellipse(*G(*H(2.3, -0.7)), 1.8, 1.35) & face, R_SKIN['cols'][3])
    c.put(capsule(G(*H(0.8, -1.6)), G(*H(3.8, -1.0)), 0.5, 0.45) & face, R_SKIN['cols'][4])
    # duelling scar across the cheek
    c.put(capsule(G(*H(0.6, 1.2)), G(*H(2.2, -3.0)), 0.55, 0.5) & face, hexc('#8f4736'))
    # eye and sharp angry brow
    ey = 1.3 - look
    c.fill(poly(HP([(2.2, ey + 0.8), (4.9, ey + 0.9), (4.8, ey + 0.05), (2.4, ey + 0.0)])) & face, hexc('#f6ecd6'))
    c.fill(poly(HP([(3.8, ey + 0.85), (4.8, ey + 0.88), (4.7, ey + 0.05), (3.9, ey + 0.05)])) & face, hexc('#1c1216'))
    brow = capsule(G(*H(0.4, 3.5)), G(*H(5.2, 2.95)), 0.72, 0.58) & face
    c.part(brow, R_HAIR, base=0, hi=1, sh=0)
    # long thin nose
    nose = round_poly(HP([(4.4, 1.5), (6.3, 0.6), (7.5, -0.8), (6.6, -1.6), (5.1, -1.3), (4.2, -0.3)]), 0.0) & face
    c.part(nose, R_SKIN, base=3, hi=1, sh=1)
    c.fill(ellipse(*G(*H(6.4, -1.4)), 0.6, 0.45), R_SKIN['cols'][0])
    c.put(capsule(G(*H(4.8, 1.2)), G(*H(6.8, -0.4)), 0.45, 0.4) & nose, R_SKIN['cols'][4])
    # mouth: closed sneer or open shout
    if mouth:
        mo = round_poly(HP([(4.4, -2.3), (6.8, -2.5), (6.4, -4.4), (4.6, -4.2)]), 0.0) & face
        c.fill(mo, hexc('#2a1014'))
        c.fill(poly(HP([(4.9, -2.4), (6.1, -2.5), (6.0, -3.0), (5.0, -2.95)])) & mo, hexc('#f4ead2'))
        c.fill(poly(HP([(5.0, -4.3), (6.2, -4.4), (6.1, -3.8), (5.1, -3.75)])) & mo, hexc('#f4ead2'))
    else:
        c.fill(capsule(G(*H(4.0, -3.1)), G(*H(6.8, -3.5)), 0.6, 0.55) & face, hexc('#3a1318'))
        c.fill(ellipse(*G(*H(6.8, -3.7)), 0.7, 0.6) & face, hexc('#3a1318'))
        c.put(capsule(G(*H(4.4, -4.0)), G(*H(6.0, -4.1)), 0.45, 0.4) & face, R_SKIN['cols'][3])
    # swept moustache with curled tips
    for q0, q1, r0, r1 in (((4.2, -1.9), (6.6, -1.7), 0.9, 0.75), ((6.6, -1.7), (8.4, -0.5), 0.75, 0.35),
                           ((4.2, -1.9), (2.0, -2.6), 0.85, 0.4)):
        c.part(capsule(G(*H(*q0)), G(*H(*q1)), r0, r1) & face, R_HAIR, base=1, hi=1, sh=0)
    c.fill(ellipse(*G(*H(8.7, -0.3)), 0.65, 0.65), R_HAIR['cols'][1])
    c.put(capsule(G(*H(4.8, -1.6)), G(*H(6.4, -1.4)), 0.4, 0.35) & face, R_HAIR['cols'][4])
    # pointed goatee and jaw stubble
    goatee = round_poly(HP([(4.6, -4.4), (6.8, -4.5), (6.6, -6.8), (5.4, -8.6), (4.4, -6.4)]), 0.0)
    c.part(goatee, R_HAIR, base=1, hi=1, sh=1)
    c.put(capsule(G(*H(5.6, -5.0)), G(*H(5.4, -7.4)), 0.45, 0.4) & goatee, R_HAIR['cols'][3])
    c.put(capsule(G(*H(4.6, -5.2)), G(*H(5.2, -7.6)), 0.4, 0.35) & goatee, R_HAIR['cols'][0])
    stub = round_poly(HP([(-2.6, -2.2), (-0.8, -5.0), (1.4, -6.4), (4.2, -6.4), (4.2, -5.0), (1.4, -4.8), (-0.6, -3.2)]), 0.0) & face
    c.put(stub, R_HAIR['cols'][2])
    # hair at the temple / sideburn
    c.put(ellipse(*G(*H(-1.6, 2.6)), 1.05, 1.7) & face, R_HAIR['cols'][1])

    # 3. hat and plume, or hat hair when the hat is gone
    if hat:
        draw_hat(c, H(0.6, 4.9), head_tilt, plume, True)
    else:
        hair = round_poly(HP([(-3.4, 3.4), (-2.6, 5.4), (0.0, 6.4), (2.8, 5.8), (4.6, 3.8), (2.2, 4.6), (-0.4, 4.6), (-2.2, 3.0)]), 0.1)
        c.part(hair, R_HAIR, base=1, hi=1, sh=1)
        c.put(capsule(G(*H(-1.6, 5.0)), G(*H(1.8, 5.6)), 0.5, 0.45) & hair, R_HAIR['cols'][3])
        c.put(capsule(G(*H(-2.0, 3.4)), G(*H(2.6, 4.0)), 0.5, 0.45) & hair, R_HAIR['cols'][0])


def draw_gorget_front(c: Canvas, B):
    """Brass gorget crescent at the throat, drawn after the neck so it sits in front of it."""
    g = capsule(G(*B(-1.4, 16.4)), G(*B(4.2, 15.6)), 1.6, 1.35)
    c.part(g, R_BRASS, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(-0.8, 17.2)), G(*B(3.6, 16.5)), 0.5, 0.45) & g, R_BRASS['cols'][4])
    c.put(capsule(G(*B(-1.0, 15.6)), G(*B(4.0, 14.9)), 0.5, 0.45) & g, R_BRASS['cols'][0])
    c.fill(ellipse(*G(*B(3.4, 15.6)), 0.6, 0.6) & g, R_BRASS['cols'][3])


# ---------------------------------------------------------------------------
# Frame assembly for upright poses
# ---------------------------------------------------------------------------

def build_upright(pose: dict) -> Canvas:
    c = Canvas()
    hip = pose.get('hip', (0.0, HIP_H))
    lean = pose.get('lean', 0.0)
    sway = pose.get('sash_sway', (0.0, 0.0))

    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))

    # 1. half-cape streaming behind
    draw_cape(c, hip, lean, sway, pose.get('sash_wind', 0.0))

    # 2. legs (far leg first)
    draw_leg(c, hip, pose.get('back_ankle', (-4.8, ANKLE_H)), pose.get('back_pitch', 0.0), far=True, hip_dx=-1.9,
             knee=pose.get('back_knee'))
    draw_leg(c, hip, pose.get('front_ankle', (5.2, ANKLE_H)), pose.get('front_pitch', 0.0), far=False, hip_dx=1.7,
             knee=pose.get('front_knee'))

    # 3. coat tails below the belt
    draw_coat_skirt(c, hip, lean, sway)

    # 4. torso: coat, lapels, buttons, bandolier, gorget, belt, buckle
    Bt = draw_torso(c, hip, lean)

    # 5. near arm (no hand yet) + epaulette
    near_sh = B(4.8, 14.8)
    sabre = pose.get('sabre', (10.0, 32.5, -38.0))
    near_hand = pose.get('near_hand')
    if near_hand is None and sabre is not None:
        near_hand = (sabre[0], sabre[1])
    if near_hand is None:
        near_hand = (9.6, 33.0)
    near_elbow_key = pose.get('near_elbow', 'down')
    draw_arm(c, near_sh, near_hand, far=False, hand=False, elbow_pref=near_elbow_key, cuff=True)
    draw_epaulette(c, B(4.6, 15.9 + pose.get('near_shoulder_dy', 0.0)), far=False)

    # 6. smear (steel-white), cutlass, gloved fist on the grip
    swell = pose.get('swing')
    if swell is not None:
        draw_slash(c, (swell['pivot'][0], swell['pivot'][1]), swell['r_out'], swell['a0'], swell['a1'],
                   swell.get('band', 11.0), swell.get('tones', 2))
    def draw_weapon():
        if sabre is not None:
            draw_sabre(c, (sabre[0], sabre[1]), sabre[2])
        hx, hy = near_hand
        c.part(ellipse(*G(hx + 0.2, hy + 0.2), 2.6, 2.5), R_HAT, base=3, hi=1, sh=1)
        c.put(ellipse(*G(hx + 0.9, hy + 0.9), 0.95, 0.8), R_HAT['cols'][4])
        for dx in (-0.6, 0.6, 1.8):
            c.put(capsule(G(hx + dx, hy + 2.6), G(hx + dx + 0.2, hy + 1.0), 0.4, 0.4), R_HAT['cols'][0])

    if not pose.get('sabre_front'):
        draw_weapon()

    # 7. far arm + epaulette: behind the body, or in front when it throws, tips the hat or raises a fist
    far_sh = B(-3.4, 15.0)
    far_hand = pose.get('far_hand', FAR_IDLE)
    far_front = pose.get('far_front', False)
    if not far_front:
        draw_arm(c, far_sh, far_hand, far=True, hand=True, elbow_pref=pose.get('far_elbow', 'down'), cuff=True)
    draw_epaulette(c, B(-4.0, 16.0 + pose.get('far_shoulder_dy', 0.0)), far=True)
    if far_front:
        draw_arm(c, far_sh, far_hand, far=True, hand=True, elbow_pref=pose.get('far_elbow', 'down'), cuff=True)

    # 8. throwing knife in the far hand (held, or just released with a blur)
    knife = pose.get('knife')
    if knife is not None:
        draw_knife(c, (knife[0], knife[1]), knife[2], blur=pose.get('knife_blur', False))

    # 9. head with hat and plume
    draw_head(c, Bt, pose.get('head_tilt', 0.0), pose.get('mouth', 0), pose.get('look', 0.0),
              pose.get('head_bob', (0.0, 0.0)), pose.get('plume', (0.0, 0.0)), pose.get('hat', True))

    # 10. gorget crescent in front of the neck, weapon in front of the head (raised guards), detached flying hat
    draw_gorget_front(c, Bt)
    if pose.get('sabre_front'):
        draw_weapon()
    fly = pose.get('hat_fly')
    if fly is not None:
        draw_hat(c, (fly[0], fly[1]), fly[2], fly[3] if len(fly) > 3 else (0.2, 0.2), True)
    if pose.get('shout'):
        draw_shout(c, pose['shout'])

    c.outline(OUTLINE)
    return c


# ---------------------------------------------------------------------------
# Lying pose (dead): on his back, hat off, cutlass and knife on the ground
# ---------------------------------------------------------------------------

def build_lying(lift=0.0, breath=0.0, arm='chest', mouth=0, eye_open=False, sabre=None,
                hat=None, plume=(-0.2, 1.4)) -> Canvas:
    """Bandit Commander flat on his back on the floor after falling backward. Head to the LEFT (backward),
    boots to the right. The cutlass, knife and hat lie on the floor in front of him, on the near side."""
    c = Canvas()
    y = lift
    HX = -7.0  # hip position along the floor

    # 1. half-cape spread flat on the ground under him, toward the feet
    sa = poly(GS([(HX - 3.0, 4.2 + y * 0.3), (HX + 3.0, 5.8), (HX + 10.0, 4.8), (HX + 16.0, 5.4),
                  (HX + 15.0, 3.6), (HX + 17.6, 2.6), (HX + 13.6, 1.9), (HX + 10.0, 2.7), (HX + 4.0, 2.1), (HX - 1.0, 1.8)]))
    c.part(sa, R_CRIMSON, base=1, hi=1, sh=1)
    c.put(capsule(G(HX + 1.0, 4.0), G(HX + 15.0, 4.0), 0.5, 0.45) & sa, R_CRIMSON['cols'][3])
    c.put(capsule(G(HX + 4.0, 2.7), G(HX + 13.0, 2.6), 0.5, 0.45) & sa, R_CRIMSON['cols'][0])
    c.put(capsule(G(HX + 14.6, 5.0), G(HX + 16.8, 3.6), 0.5, 0.45) & sa, R_BRASS['cols'][2])

    # 2. legs: far leg almost straight, near leg bent over it
    draw_leg(c, (HX + 1.0, 9.0 + y), (HX + 22.0, 6.8 + y * 0.6), 96.0, far=True, knee=(HX + 10.5, 10.4 + y))
    draw_leg(c, (HX + 1.0, 7.8 + y), (HX + 17.0, 5.9 + y * 0.7), 102.0, far=False, knee=(HX + 8.3, 11.0 + y))

    # 3. coat skirt and torso lying on the back, torso pointing left
    hip = (HX, 8.0 + breath * 0.3 + y)
    lean = -84.0
    draw_coat_skirt(c, hip, lean, (0.0, 0.0))
    # keep the coat tails on the floor line (their lower edge would reach below the ground row)
    keep = np.ones((pk.H, pk.W), dtype=bool)
    keep[87:, :] = False
    c.a &= keep
    Bt = draw_torso(c, hip, lean)

    # 4. far arm flung out on the floor beyond the head
    far_sh = Bt(-3.4, 15.0)
    wrist = (HX - 27.2, 4.9 + breath * 0.3 + y * 0.6)
    c.part(capsule(G(*far_sh), G(*lerp(far_sh, wrist, 0.46)), 3.25, 2.9), R_CRIMSON, base=2, hi=1, sh=1)
    c.part(capsule(G(*lerp(far_sh, wrist, 0.40)), G(*lerp(far_sh, wrist, 0.80)), 2.8, 2.35), R_CRIMSON, base=2, hi=1, sh=1)
    c.part(capsule(G(*lerp(far_sh, wrist, 0.78)), G(*lerp(far_sh, wrist, 0.90)), 2.9, 2.75), R_BRASS, base=2, hi=1, sh=1)
    c.part(ellipse(*G(wrist[0] - 1.6, wrist[1]), 2.5, 2.4), R_HAT, base=3, hi=1, sh=1)
    c.put(ellipse(*G(wrist[0] - 2.4, wrist[1] + 0.6), 0.9, 0.75), R_HAT['cols'][4])

    # 5. head on the ground, face up, hat gone
    hd_tilt = 82.0 if not eye_open else 76.0
    draw_head(c, Bt, hd_tilt, mouth, 0.0, (0.0, 0.0), plume, False)

    # 6. near arm and shoulder board
    near_sh = Bt(4.8, 14.8)
    if arm == 'chest':
        target = (HX - 8.0, 11.6 + breath * 0.8 + y)
        draw_arm(c, near_sh, target, far=False, hand=True, elbow_pref='up', cuff=True)
    elif arm == 'up':
        target = (HX - 9.0, 22.0 + y)
        draw_arm(c, near_sh, target, far=False, hand=True, elbow_pref='up', cuff=True)
    else:  # 'ground': flopped across the body onto the floor
        target = (HX - 2.0, 4.6)
        draw_arm(c, near_sh, target, far=False, hand=True, elbow_pref='up', cuff=True)
    draw_epaulette(c, Bt(4.6, 20.6), far=False)

    # 7. dropped cutlass and hat on the floor in front of him, plume trailing flat
    if sabre is not None:
        draw_sabre(c, (sabre[0], sabre[1]), sabre[2])
    if hat is not None:
        draw_hat(c, (hat[0], hat[1]), hat[2], plume, True)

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
        out.alpha_composite(pk.upscale(im, zoom), ((i % cols) * cw, (i // cols) * ch))
    return out
