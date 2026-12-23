"""Realmbreakers — Templar hero pixel-art frame builder (armoured knight, Hero 2).

Style: modern detailed pixel art (Metal Slug energy), 1x logical pixel grid,
96x96 frame cell, 64 px visible height, feet anchor (48, 88).
Authored facing right; left-facing frames are mirrored copies.

Look (docs/ART_DIRECTION.md): broad pauldrons, tower shield, straight sword,
antique gold `#d7b56d` over cool steel plate, crimson tabard, gold trim, cream cloth.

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

OUTLINE = hexc('#151726')

R_STEEL = ramp('#20293a', '#39485e', '#6a7a91', '#a6b6c8', '#eef5fc')
R_STEEL_DK = ramp('#19212e', '#2d394c', '#52617a', '#8293a9', '#b4c4d6')   # far-side plates, undersides
R_STEEL_IN = ramp('#10151f', '#1e2634', '#334154', '#4c5c72', '#66809c')   # inner/back faces
R_BLADE = ramp('#2f3a4c', '#5d6e85', '#9fb1c4', '#dbe8f4', '#ffffff')
R_GOLD = ramp('#6b4d1b', '#a17a32', '#d7b56d', '#f7e0a2', '#fff6da')
R_CRIMSON = ramp('#49131c', '#7a1e2b', '#a82b39', '#d4474f', '#f17a72')
R_CLOTH = ramp('#918771', '#c4b89d', '#ece1c5', '#fbf3df', '#fffbf2')
R_LEATHER = ramp('#2c1a13', '#59351f', '#86532c', '#b98048', '#dfae6e')
R_LEATHER_DK = ramp('#1d1411', '#392520', '#58392a', '#7c543b', '#9f714e')
R_SKIN = ramp('#96573f', '#c68465', '#eab08a', '#fbd5ae', '#ffe9d0')
R_FLASK = ramp('#5f1c22', '#a83038', '#e2575a', '#ff8f7f', '#ffd2c2')

# ---------------------------------------------------------------------------
# Geometry helpers: (forward, height) -> frame pixel coordinates
# ---------------------------------------------------------------------------

OX, OY = 48, 88
HIP_H = 30.0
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
    """Armoured leg: cuisse, knee cop, greave, sabaton. pitch + = toe up."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, 12.8, 12.2, 'fwd')
    steel = R_STEEL_DK if far else R_STEEL
    lb = 1 if far else 2
    # thigh plate
    c.part(capsule(G(*hj), G(*knee), 4.7, 4.1), steel, base=lb, hi=1, sh=1)
    # knee cop with gold rivet
    c.part(ellipse(*G(*knee), 4.2, 3.8), steel, base=lb, hi=1, sh=1)
    c.fill(ellipse(*G(knee[0] + 0.9, knee[1] + 0.9), 1.05, 1.05), R_GOLD['cols'][2 if not far else 1])
    # greave
    c.part(capsule(G(*knee), G(*ankle), 4.1, 3.4), steel, base=lb, hi=1, sh=1)
    # shin ridge highlight
    mid = lerp(knee, ankle, 0.55)
    c.put(ellipse(*G(mid[0] + 1.5, mid[1]), 1.0, 2.4), steel['cols'][lb + 1 if not far else 2])
    # sabaton (pitched around the ankle)
    pitch = math.radians(foot_pitch)

    def fpt(df, dh):
        x = df * math.cos(pitch) - dh * math.sin(pitch)
        y = df * math.sin(pitch) + dh * math.cos(pitch)
        return (ankle[0] + x, ankle[1] + y)

    heel = fpt(-2.8, -2.1)
    toe = fpt(5.8, -2.2)
    foot = capsule(G(*heel), G(*toe), 2.7, 2.3)
    c.part(foot, steel, base=lb, hi=1, sh=1)
    sole = capsule(G(*fpt(-3.1, -3.4)), G(*fpt(5.9, -3.5)), 1.05, 0.95)
    c.fill(sole, R_STEEL['cols'][0])
    # toe plate + ankle strap
    c.put(ellipse(*G(*fpt(4.6, -1.1)), 1.3, 0.95), steel['cols'][4 if not far else 3])
    c.put(ellipse(*G(ankle[0] + 0.2, ankle[1] + 0.1), 1.1, 0.8), R_GOLD['cols'][2 if not far else 1])


def draw_tabard(c: Canvas, pts, trim=True):
    """Crimson cloth panel hanging from the belt. pts: absolute (f, h) polygon."""
    m = pk.poly(GS(pts))
    c.part(m, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    if trim:
        # gold hem band along the lowest edge + 1 px fold
        low = sorted(pts, key=lambda p: p[1])[:4]
        hem = pk.poly(GS(low))
        c.part(hem & m, R_GOLD, base=2, hi=1, sh=1)
        # vertical fold line
        top = sorted(pts, key=lambda p: -p[1])[:2]
        fold = pk._raster_line(G(*lerp(top[0], low[1], 0.1)), G(*lerp(top[0], low[2], 0.86)), 1.0) & m
        c.rgb[fold & ~hem] = R_CRIMSON['cols'][1]


def idle_tabard(sway=(0.0, 0.0), lift=0.0, wind=0.0):
    """Tabard polygon (hangs in front of the thighs) relative to the ground."""
    pts = [
        (0.2, 33.0), (6.0, 32.4), (6.6, 25.0), (6.4, 17.0), (5.2, 10.5),
        (3.4, 12.6), (1.8, 9.6), (0.2, 12.2), (-1.0, 18.0), (-0.8, 26.0),
    ]
    out = []
    for f, h in pts:
        t = max(0.0, min(1.0, (33.0 - h) / 23.0))
        out.append((f + sway[0] * t - wind * t * 4.0, h + sway[1] * t + lift * t + wind * t * 2.5))
    return out


def draw_torso(c: Canvas, hip, lean, tone=0):
    """Cuirass, crimson chest panel, fauld plates, belt. Returns body transform B."""
    def B(fx, fy):
        r = rot((fx, fy), lean)
        return (hip[0] + r[0], hip[1] + r[1])

    body = pk.poly(GS([
        B(-5.6, -1.8), B(-7.0, 4.8), B(-7.2, 11.4), B(-5.8, 16.8), B(-2.8, 19.4),
        B(2.8, 19.4), B(5.8, 17.0), B(7.4, 11.4), B(7.0, 4.8), B(5.6, -1.8),
    ]))
    c.part(body, R_STEEL, base=2 - tone, hi=1, sh=1, deep=1)
    # crimson chest panel with gold trim
    panel = pk.poly(GS([B(0.6, 18.8), B(4.4, 17.2), B(5.6, 12.4), B(4.6, 7.4), B(0.8, 7.6), B(-0.2, 12.8)]))
    c.part(panel & body, R_CRIMSON, base=2 - tone, hi=1, sh=1)
    # gold cross emblem on the panel
    cross_v = pk.poly(GS([B(2.0, 15.8), B(3.4, 15.6), B(3.2, 9.6), B(1.8, 9.8)])) & panel
    c.part(cross_v, R_GOLD, base=2, hi=1, sh=1)
    cross_h = pk.poly(GS([B(0.6, 13.4), B(4.8, 13.0), B(4.8, 12.0), B(0.6, 12.4)])) & panel
    c.part(cross_h, R_GOLD, base=2, hi=1, sh=1)
    # gold edging of the panel (front edge)
    edge = capsule(G(*B(4.4, 17.2)), G(*B(5.7, 12.4)), 0.55, 0.55) & body
    c.put(edge, R_GOLD['cols'][2 - tone])
    # pectoral highlight
    pec = capsule(G(*B(-4.6, 15.6)), G(*B(-0.6, 17.4)), 0.7, 0.7) & body
    c.put(pec, R_STEEL['cols'][4 - tone])
    # fauld plates at the waist
    fauld = pk.poly(GS([B(-6.6, 2.6), B(6.8, 2.6), B(6.2, 6.6), B(-6.0, 6.6)])) & body
    c.part(fauld, R_STEEL_DK, base=2 - tone, hi=1, sh=1)
    for fx in (-3.6, 0.4, 4.2):
        c.fill(ellipse(*G(*B(fx, 4.6)), 0.85, 0.85), R_GOLD['cols'][1 + (1 - tone)])
    # belt + gold buckle
    belt = pk.poly(GS([B(-6.0, -2.4), B(5.8, -1.0), B(5.6, 2.2), B(-5.8, 1.0)]))
    c.part(belt, R_LEATHER_DK, base=2 - tone, hi=1, sh=1)
    buckle = pk.poly(GS([B(0.8, -1.6), B(3.8, -1.2), B(3.6, 1.8), B(0.6, 1.4)]))
    c.part(buckle, R_GOLD, base=2, hi=1, sh=1)
    c.fill(pk.poly(GS([B(1.7, -0.4), B(2.8, -0.3), B(2.7, 0.6), B(1.6, 0.5)])), R_GOLD['cols'][0])
    return B


def draw_gorget(c: Canvas, B, top_off=(0.0, 0.0)):
    """Steel neck guard between cuirass and helm."""
    c.part(capsule(G(*B(0.8, 17.6)), G(B(0.8, 20.6)[0] + top_off[0], B(0.8, 20.6)[1] + top_off[1]), 3.6, 3.9),
           R_STEEL_DK, base=2, hi=1, sh=1)


def draw_head(c: Canvas, B, head_tilt=0.0, look=0.0, bob=(0.0, 0.0)):
    """Great helm with gold crest, dark visor slit with glowing eyes, bevor."""
    centre = B(1.0 + bob[0], 24.0 + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    # crimson plume tuft behind the crest
    plume = round_poly(HP([
        (-5.4, 6.4), (-7.6, 8.0), (-9.4, 7.4), (-10.2, 5.0), (-8.8, 3.6), (-7.6, 5.0), (-6.2, 4.8),
    ]), 0.0)
    c.part(plume, R_CRIMSON, base=2, hi=1, sh=1)

    # helm shell
    helm = round_poly(HP([
        (-5.0, -5.0), (-5.7, -0.8), (-5.5, 3.8), (-4.2, 6.8), (-1.6, 8.2),
        (1.6, 8.4), (4.2, 7.4), (5.7, 4.6), (6.1, 0.8), (5.9, -2.6), (4.8, -5.2),
        (1.0, -5.9), (-2.6, -5.6),
    ]), 0.22)
    c.part(helm, R_STEEL, base=2, hi=1, sh=1, deep=1)
    # central ridge highlight
    ridge = capsule(G(*H(-4.0, 6.6)), G(*H(-3.2, -4.4)), 0.55, 0.55) & helm
    c.put(ridge, R_STEEL['cols'][4])

    # bevor / chin plate (darker, lower front)
    bevor = round_poly(HP([(0.0, -4.2), (4.6, -3.8), (6.0, -2.0), (5.6, -4.6), (1.0, -5.9), (-1.4, -5.4)]), 0.0) & helm
    c.part(bevor, R_STEEL_DK, base=2, hi=1, sh=1)

    # visor slit (dark) with a glowing eye
    visor = round_poly(HP([(0.6, 0.6), (1.0, 2.0), (5.9, 2.2), (6.5, 1.0), (6.0, -0.6), (1.4, -1.0)]), 0.0) & helm
    c.fill(visor, hexc('#0e1420'))
    ey = 0.25 - look
    c.fill(pk.poly(HP([(3.8, ey + 1.35), (5.2, ey + 1.35), (5.2, ey + 0.15), (3.8, ey + 0.15)])) & visor, hexc('#ffefb0'))
    # brow ridge above the visor
    brow = capsule(G(*H(0.8, 2.9)), G(*H(6.0, 3.1)), 0.7, 0.7) & helm
    c.put(brow, R_STEEL['cols'][4])
    # breath holes
    for fx, fy in ((4.6, -1.8), (5.2, -2.8), (3.8, -2.6)):
        c.put(ellipse(*G(*H(fx, fy)), 0.6, 0.6) & helm, hexc('#0e1420'))

    # gold crest fin along the top
    crest = round_poly(HP([
        (-6.0, 5.4), (-5.2, 8.4), (-2.6, 9.9), (1.2, 10.1), (4.4, 8.8), (5.6, 6.0),
        (4.0, 7.2), (1.2, 8.2), (-2.2, 8.0), (-4.4, 6.6),
    ]), 0.0)
    c.part(crest, R_GOLD, base=2, hi=1, sh=1)
    # crest ridge highlight
    c.put(capsule(G(*H(-4.0, 8.6)), G(*H(2.6, 9.4)), 0.6, 0.6) & crest, R_GOLD['cols'][4])


def draw_arm(c: Canvas, shoulder, target, far=False, hand=True, elbow_pref='down', gauntlet=True):
    """Steel arm. shoulder and target (hand) in absolute (f, h). Returns the hand point."""
    elbow = ik_pick(shoulder, target, 9.4, 8.9, elbow_pref)
    steel = R_STEEL_DK if far else R_STEEL
    lb = 1 if far else 2
    # upper arm plate + elbow cop
    c.part(capsule(G(*shoulder), G(*elbow), 3.5, 3.1), steel, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*elbow), 3.0, 2.9), steel, base=lb, hi=1, sh=1)
    c.fill(ellipse(*G(elbow[0] + 0.7, elbow[1] + 0.6), 0.9, 0.9), R_GOLD['cols'][2 if not far else 1])
    # vambrace with gold cuff
    wrist = lerp(elbow, target, 0.84)
    c.part(capsule(G(*elbow), G(*wrist), 3.2, 2.8), steel, base=lb, hi=1, sh=1)
    cuff = lerp(elbow, wrist, 0.84)
    c.part(ellipse(*G(*cuff), 3.1, 2.2), R_GOLD, base=2 if not far else 1, hi=1, sh=1)
    if hand:
        c.part(ellipse(*G(*target), 2.8, 2.7), R_STEEL_DK if not far else R_STEEL_IN, base=2, hi=1, sh=1)
        c.put(ellipse(*G(target[0] + 1.0, target[1] + 0.9), 0.95, 0.85), R_STEEL['cols'][3 if not far else 2])
    return target


def draw_pauldron(c: Canvas, pos, far=False):
    """Broad layered shoulder plate with gold rim."""
    steel = R_STEEL_DK if far else R_STEEL
    lb = 1 if far else 2
    # main dome
    m = ellipse(*G(*pos), 5.4, 4.4)
    c.part(m, steel, base=lb, hi=1, sh=1, deep=1)
    # lower lame plate
    lame = ellipse(*G(pos[0] - 0.2, pos[1] - 3.4), 4.8, 2.2)
    c.part(lame, steel, base=lb, hi=1, sh=1)
    # gold rim along the bottom edge of the dome
    rim = ellipse(*G(pos[0], pos[1] - 1.4), 5.6, 3.0) & ~ellipse(*G(pos[0], pos[1] + 0.6), 5.2, 2.8)
    c.part(rim & m, R_GOLD, base=2 if not far else 1, hi=1, sh=1)
    # top highlight
    c.put(ellipse(*G(pos[0] - 1.4, pos[1] + 2.0), 1.8, 1.0) & m, steel['cols'][lb + 2 if not far else 3])
    # rivet
    c.fill(ellipse(*G(pos[0] + 2.2, pos[1] + 1.2), 0.8, 0.8), R_GOLD['cols'][3 if not far else 2])


# ---------------------------------------------------------------------------
# Sword
# ---------------------------------------------------------------------------

def draw_sword(c: Canvas, grip, angle_deg, length=23.0, smear=None):
    """Straight arming sword. grip in (f, h); angle 0 = blade points forward, 90 = up."""
    u = pdir(angle_deg)
    v = (-u[1], u[0])

    def P(a, b):
        return (grip[0] + u[0] * a + v[0] * b, grip[1] + u[1] * a + v[1] * b)

    # pommel + grip (behind the hand)
    c.part(ellipse(*G(*P(-5.4, 0.0)), 1.75, 1.75), R_GOLD, base=2, hi=1, sh=1)
    c.part(capsule(G(*P(-5.0, 0.0)), G(*P(-0.6, 0.0)), 1.35, 1.4), R_LEATHER_DK, base=2, hi=1, sh=1)
    # blade: base -> taper -> tip
    c.part(capsule(G(*P(1.0, 0.0)), G(*P(length - 4.0, 0.0)), 1.85, 1.6), R_BLADE, base=2, hi=1, sh=1)
    c.part(capsule(G(*P(length - 4.2, 0.0)), G(*P(length, 0.0)), 1.6, 0.5), R_BLADE, base=3, hi=1, sh=0)
    # fuller line
    c.put(capsule(G(*P(1.8, 0.25)), G(*P(length - 4.6, 0.25)), 0.55, 0.5), R_BLADE['cols'][1])
    # edge glint
    c.put(capsule(G(*P(2.2, 1.1)), G(*P(length - 3.2, 1.0)), 0.55, 0.5), R_BLADE['cols'][4])
    # crossguard (gold) across the blade base
    c.part(capsule(G(*P(0.4, -4.0)), G(*P(0.4, 4.0)), 1.3, 1.3), R_GOLD, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(*P(0.4, 4.4)), 1.2, 1.2), R_GOLD['cols'][3])
    c.fill(ellipse(*G(*P(0.4, -4.4)), 1.2, 1.2), R_GOLD['cols'][1])


def draw_slash(c: Canvas, pivot, r_out, a0, a1, band=7.0, tones=2, step=8.0):
    """Crescent sword smear between angles a0 and a1 (degrees, 0 = forward).

    The crescent is widest mid-arc and tapers to points at both ends. tones=2 draws
    a mid-tone body with a bright outer rim; tones=1 draws the bright rim only.
    """
    n = max(3, int(abs(a1 - a0) / step) + 2)

    def edge(t):
        return r_out * (0.97 - 0.12 * (1.0 - math.sin(math.pi * t)))

    def inner(t, frac):
        taper = math.sin(math.pi * t) ** 0.8
        return edge(t) - band * frac * taper

    layers = [(1.0, R_BLADE['cols'][2]), (0.42, R_BLADE['cols'][4])] if tones >= 2 else [(0.42, R_BLADE['cols'][4])]
    if tones >= 3:
        layers = [(1.0, R_BLADE['cols'][1]), (0.66, R_BLADE['cols'][2]), (0.36, R_BLADE['cols'][4])]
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


# ---------------------------------------------------------------------------
# Tower shield
# ---------------------------------------------------------------------------

SHIELD_OUTER = [(-6.2, 7.4), (-6.6, 1.0), (-6.0, -5.0), (-3.6, -9.2), (0.0, -11.0), (3.6, -9.2),
                (6.0, -5.0), (6.6, 1.0), (6.2, 7.4), (3.6, 10.2), (0.0, 10.9), (-3.6, 10.2)]


def draw_shield(c: Canvas, centre, tilt=0.0, flip=False):
    """Tower shield: gold rim, crimson field, steel boss and gold cross. centre in (f, h)."""
    def T(fx, fy):
        r = rot((fx * (-1 if flip else 1), fy), -tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    outer = round_poly(GS([T(x, y) for x, y in SHIELD_OUTER]), 0.15)
    c.part(outer, R_GOLD, base=2, hi=1, sh=1, deep=1)
    inner = round_poly(GS([T(x * 0.80, y * 0.86) for x, y in SHIELD_OUTER]), 0.0)
    c.part(inner, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    # gold cross emblem
    bar_v = pk.poly(GS([T(-1.0, 6.2), T(1.0, 6.2), T(1.0, -6.4), T(-1.0, -6.4)])) & inner
    c.part(bar_v, R_GOLD, base=2, hi=1, sh=1)
    bar_h = pk.poly(GS([T(-4.2, 2.6), T(4.2, 2.6), T(4.2, 0.8), T(-4.2, 0.8)])) & inner
    c.part(bar_h, R_GOLD, base=2, hi=1, sh=1)
    # steel boss in the middle
    boss = ellipse(*G(*T(0.4, 1.8)), 2.6, 2.6) & inner
    c.part(boss, R_STEEL, base=3, hi=1, sh=1)
    c.fill(ellipse(*G(*T(-0.4, 2.5)), 0.9, 0.9) & boss, R_STEEL['cols'][4])
    # rim rivets
    for fx, fy in T(4.9, 8.2), T(-4.9, 8.2), T(5.2, -3.6), T(-5.2, -3.6):
        c.fill(ellipse(*G(fx, fy), 0.8, 0.8) & outer & ~inner, R_GOLD['cols'][4])
    return outer


# ---------------------------------------------------------------------------
# Frame assembly for upright poses
# ---------------------------------------------------------------------------

def build_upright(pose: dict) -> Canvas:
    c = Canvas()
    hip = pose.get('hip', (0.0, HIP_H))
    lean = pose.get('lean', 0.0)
    B = lambda fx, fy: add(hip, rot((fx, fy), lean))

    # 1. back tabard skirt (behind the legs, peeks between them)
    if pose.get('back_tabard', True):
        sw = pose.get('tabard_sway', (0.0, 0.0))
        an = B(1.0, 3.0)
        bt = [(2.0, 1.6), (-2.4, 1.6), (-3.0, -8.0), (-2.2, -16.0), (0.0, -13.6), (2.6, -14.6), (5.2, -13.0), (5.4, -6.0)]
        bt = [(f + an[0] + sw[0] * 0.4, max(1.5, h + an[1] - 3.0 + sw[1] * 0.4)) for f, h in bt]
        m = pk.poly(GS(bt))
        c.part(m, R_CRIMSON, base=1, hi=0, sh=1)
        c.part(pk.poly(GS(sorted(bt, key=lambda p: p[1])[:3])) & m, R_GOLD, base=1, hi=0, sh=1)

    # 2. legs (back leg first)
    draw_leg(c, hip, pose.get('back_ankle', (-6.2, ANKLE_H)), pose.get('back_pitch', 0.0), far=True, hip_dx=-1.9)
    draw_leg(c, hip, pose.get('front_ankle', (6.0, ANKLE_H)), pose.get('front_pitch', 0.0), far=False, hip_dx=1.7)

    # 3. front tabard panel (hangs from the belt over the thighs)
    if pose.get('tabard', True):
        sw = pose.get('tabard_sway', (0.0, 0.0))
        tb = idle_tabard(sw, pose.get('tabard_lift', 0.0), pose.get('tabard_wind', 0.0))
        an = B(3.5, 2.6)
        d = (max(-4.0, min(3.0, an[0] - 3.5)), max(-2.0, min(2.0, an[1] - 32.6)))
        tb = [(f + d[0], max(1.5, h + d[1])) for f, h in tb]
        draw_tabard(c, tb)

    # 4. torso
    Bt = draw_torso(c, hip, lean)
    draw_gorget(c, Bt)

    # 5. far (shield) arm + shield
    far_sh = B(-1.8, 17.4)
    shield = pose.get('shield', (12.0, 36.5, 4.0))
    far_hand = pose.get('far_hand')
    if far_hand is None:
        far_hand = (shield[0] - 1.6, shield[1] - 0.4)
    draw_arm(c, far_sh, far_hand, far=True, hand=True, elbow_pref=pose.get('far_elbow', 'down'))
    if shield is not None:
        draw_shield(c, (shield[0], shield[1]), shield[2])
    draw_pauldron(c, B(-4.0, 18.4 + pose.get('far_pauldron_dy', 0.0)), far=True)

    # 6. head
    draw_head(c, Bt, pose.get('head_tilt', 0.0), pose.get('look', 0.0), pose.get('head_bob', (0.0, 0.0)))

    # 7. near (sword) arm + pauldron + sword + gauntlet
    near_sh = B(3.4, 17.2)
    sword = pose.get('sword', (9.2, 35.0, -56.0))
    near_hand = pose.get('near_hand')
    swing = pose.get('swing')  # optional dict(pivot, r_out, a0, a1, band, tones)
    if near_hand is None:
        near_hand = (sword[0], sword[1])
    if pose.get('sword_back', False):
        pass
    draw_arm(c, near_sh, near_hand, far=False, hand=False, elbow_pref=pose.get('near_elbow', 'down'))
    draw_pauldron(c, B(4.6, 18.2 + pose.get('near_pauldron_dy', 0.0)), far=False)
    if swing is not None:
        draw_slash(c, (swing['pivot'][0], swing['pivot'][1]), swing['r_out'], swing['a0'], swing['a1'],
                   swing.get('band', 11.0), swing.get('tones', 2))
    if sword is not None:
        draw_sword(c, (sword[0], sword[1]), sword[2])
        c.part(ellipse(*G(near_hand[0] + 0.4, near_hand[1] + 0.2), 2.9, 2.8), R_STEEL_DK, base=2, hi=1, sh=1)
        c.put(ellipse(*G(near_hand[0] + 1.3, near_hand[1] + 1.0), 1.0, 0.9), R_STEEL['cols'][4])
    else:
        draw_arm(c, near_sh, pose.get('near_hand_fist', near_hand), far=False, hand=True,
                 elbow_pref=pose.get('near_elbow', 'down'))

    if pose.get('flask') is not None:
        fl = pose['flask']
        draw_flask(c, (fl[0], fl[1]), fl[2])
        c.part(ellipse(*G(fl[0] + 0.5, fl[1] - 0.6), 2.6, 2.5), R_STEEL_DK, base=2, hi=1, sh=1)
        c.put(ellipse(*G(fl[0] + 1.4, fl[1] - 1.2), 0.9, 0.8), R_STEEL['cols'][3])

    c.outline(OUTLINE)
    return c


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
    c.part(band, R_CLOTH, base=2, hi=1, sh=1)
    glint = pk.poly(GS([P(-1.9, -2.3), P(-0.9, -2.3), P(-0.9, -0.9), P(-1.9, -0.9)])) & body
    c.fill(glint, R_FLASK['cols'][4])


# ---------------------------------------------------------------------------
# Lying pose (downed) — helmet right, face up, fallen on the shield
# ---------------------------------------------------------------------------

def draw_head_lying(c: Canvas, B, breath=0.0, eye_open=False):
    centre = B(1.0, 24.0 + breath * 0.4)
    head_tilt = -72.0

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    helm = round_poly(HP([
        (-5.0, -5.0), (-5.7, -0.8), (-5.5, 3.8), (-4.2, 6.8), (-1.6, 8.2),
        (1.6, 8.4), (4.2, 7.4), (5.7, 4.6), (6.1, 0.8), (5.9, -2.6), (4.8, -5.2),
        (1.0, -5.9), (-2.6, -5.6),
    ]), 0.22)
    c.part(helm, R_STEEL, base=2, hi=1, sh=1, deep=1)
    ridge = capsule(G(*H(-4.0, 6.6)), G(*H(-3.2, -4.4)), 0.55, 0.55) & helm
    c.put(ridge, R_STEEL['cols'][4])
    bevor = round_poly(HP([(0.0, -4.2), (4.6, -3.8), (6.0, -2.0), (5.6, -4.6), (1.0, -5.9), (-1.4, -5.4)]), 0.0) & helm
    c.part(bevor, R_STEEL_DK, base=2, hi=1, sh=1)
    visor = round_poly(HP([(1.2, 1.7), (5.6, 1.9), (6.2, 0.9), (5.8, -0.5), (1.6, -0.9), (0.6, 0.4)]), 0.0) & helm
    c.fill(visor, hexc('#0e1420'))
    if eye_open:
        c.fill(pk.poly(HP([(3.9, 1.25), (5.1, 1.25), (5.1, 0.3), (3.9, 0.3)])) & visor, hexc('#ffefb0'))
    brow = capsule(G(*H(1.0, 2.4)), G(*H(5.8, 2.6)), 0.6, 0.6) & helm
    c.put(brow, R_STEEL['cols'][4])
    crest = round_poly(HP([
        (-5.2, 5.6), (-4.6, 8.4), (-2.2, 9.6), (1.2, 9.8), (4.2, 8.6), (5.2, 6.2),
        (3.8, 7.4), (1.2, 8.2), (-2.0, 8.0), (-4.0, 6.6),
    ]), 0.0)
    c.part(crest, R_GOLD, base=2, hi=1, sh=1)


def build_lying(breath=0.0, sway=0.0, eye_open=False) -> Canvas:
    """Templar lying on the floor (downed state). Head to the right, face up, on the shield."""
    c = Canvas()

    # 1. shield lying flat under the legs (background, tilted so the face shows above the legs)
    draw_shield(c, (-17.0, 7.8 + breath * 0.2), 70.0)

    # 2. crimson tabard spread on the ground
    tb = [(-34.0, 4.4 + sway * 0.3), (-30.0, 8.4 + sway), (-22.0, 6.0), (-13.0, 8.8), (-4.0, 6.6),
          (4.0, 8.0), (11.0, 6.2), (12.0, 1.4), (-34.0, 1.4)]
    tm = pk.poly(GS(tb))
    c.part(tm, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    hem = pk.poly(GS([(-34.0, 3.0), (-20.0, 3.4), (-4.0, 3.0), (11.0, 3.2), (12.0, 1.4), (-34.0, 1.4)])) & tm
    c.part(hem, R_GOLD, base=2, hi=1, sh=1)
    for a, b in (((-26, 7.0), (-14, 3.6)), ((-13, 7.6), (0, 3.6)), ((1, 7.0), (10, 4.0))):
        m2 = pk._raster_line(G(*a), G(*b), 1.0) & tm & ~hem
        c.rgb[m2] = R_CRIMSON['cols'][1]

    # 3. legs (far leg straight, near leg bent over it)
    draw_leg(c, (-4.5, 9.0), (-26.5, 6.6), 96.0, far=True, knee=(-15.0, 10.2))
    draw_leg(c, (-4.0, 7.8), (-21.5, 5.8), 102.0, far=False, knee=(-12.8, 11.0))

    # 4. torso lying on the back
    hip = (-4.5, 7.8 + breath * 0.3)
    lean = 84.0
    Bt = draw_torso(c, hip, lean)

    # 5. far arm: gauntlet shows beyond the head
    far_sh = Bt(-1.8, 17.4)
    wrist = (27.0, 5.4 + breath * 0.3)
    c.part(capsule(G(*far_sh), G(*wrist), 3.1, 2.7), R_STEEL_DK, base=1, hi=1, sh=1)
    c.part(ellipse(*G(wrist[0] + 2.2, wrist[1]), 2.7, 2.6), R_STEEL_IN, base=2, hi=1, sh=1)

    # 6. head resting on the ground
    draw_head_lying(c, Bt, breath, eye_open)

    # 7. near arm resting across the cuirass
    near_sh = Bt(3.4, 17.2)
    draw_arm(c, near_sh, (3.4, 11.4 + breath * 0.8), far=False, hand=True, elbow_pref='up')
    draw_pauldron(c, Bt(4.4, 21.2), far=False)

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
        'slash_mid': dict(lean=10.0, hip=(1.0, HIP_H - 1.5), front_ankle=(7.0, ANKLE_H), back_ankle=(-6.0, ANKLE_H),
                          sword=(15.0, 41.0, 8.0), shield=(7.0, 39.5, 8.0),
                          swing=dict(pivot=(4.5, 44.5), r_out=30.0, a0=48.0, a1=-22.0, band=11.0, tones=2)),
        'guard': dict(hip=(0.0, HIP_H), lean=-2.0, shield=(11.5, 41.0, 2.0), far_hand=(10.0, 40.6),
                      sword=(5.0, 41.0, 78.0), near_hand=(5.0, 41.0), near_elbow='down'),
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
