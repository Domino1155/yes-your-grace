"""Realmbreakers — Mage hero pixel-art frame builder (arcane spellcaster, Hero 5).

Style: modern detailed pixel art (Metal Slug energy), 1x logical pixel grid,
96x96 frame cell, 64 px visible height, feet anchor (48, 88).
Authored facing right; left-facing frames are mirrored copies.

Look (docs/ART_DIRECTION.md): pointed royal-blue wizard hat with a violet band,
gold stars and a gold bobble, wide brim shading the face, violet hair fringe,
long royal-blue robe with a violet centre panel, gold hem trim and gold stars,
high violet collar, gold sash with a hanging cyan crystal, wide sleeves with
arcane-blue cuffs, violet boots, and a dark wood staff with gold cup holding a
flickering flame (or a cyan ice crystal for Ice Blast) plus a small open tome.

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

R_ROBE = ramp('#141a44', '#232e6e', '#34459a', '#4a5ec2', '#6c8ef5')
R_ROBE_DK = ramp('#10153a', '#1c2658', '#2b3a80', '#3d50a8', '#5a78dc')
R_VIOLET = ramp('#241441', '#3f2570', '#5f3aa6', '#8258d0', '#ab8cf0')
R_VIOLET_DK = ramp('#1b0f33', '#301c58', '#4a2d86', '#6544ad', '#8a6cd6')
R_ARCANE = ramp('#1d3f8a', '#2f5fc4', '#4c80ee', '#6c8ef5', '#c8daff')
R_GOLD = ramp('#6b4d1b', '#a17a32', '#d7b56d', '#f7e0a2', '#fff6da')
R_SKIN = ramp('#8f5238', '#bd7a5a', '#e3a583', '#f8cba6', '#ffe6cc')
R_HAIR = ramp('#2a2440', '#463f66', '#6a6290', '#938bbd', '#bfb8e6')
R_WOOD = ramp('#2b1c16', '#4a2f22', '#6e4630', '#96684a', '#c08f6c')
R_FIRE = ramp('#c2451f', '#f07a26', '#ffb347', '#ffe27a', '#fffbe0')
R_ICE = ramp('#2f6fa8', '#4fa3d8', '#7fd0f5', '#b9ecff', '#f0feff')
R_LEG = ramp('#161c24', '#232d38', '#32414f', '#465a6b', '#5f7586')
R_BOOT = ramp('#1d1a2e', '#322d4f', '#4a4473', '#665f96', '#867fb5')
R_PAGE = ramp('#8f8168', '#bfb193', '#eadfc4', '#f8f2e0', '#ffffff')
R_FLASK = ramp('#5f1c22', '#a83038', '#e2575a', '#ff8f7f', '#ffd2c2')

# ---------------------------------------------------------------------------
# Geometry helpers: (forward, height) -> frame pixel coordinates
# ---------------------------------------------------------------------------

OX, OY = 48, 88
HIP_H = 26.5
ANKLE_H = 5.4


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


def rel_ellipse(centre, rx, ry, rot_deg, n=24):
    """Rotated ellipse in (f, h) space."""
    r = math.radians(rot_deg)
    cr, sr = math.cos(r), math.sin(r)
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        x = rx * math.cos(a)
        y = ry * math.sin(a)
        pts.append((centre[0] + x * cr - y * sr, centre[1] + x * sr + y * cr))
    return pk.poly(GS(pts))


def star(c: Canvas, f, h, s=1.0, col=None, mask=None):
    """Small 4-point gold star centred at (f, h)."""
    col = R_GOLD['cols'][3] if col is None else col
    pts = [(f, h + s * 1.75), (f + s * 0.6, h + s * 0.6), (f + s * 1.75, h), (f + s * 0.6, h - s * 0.6),
           (f, h - s * 1.75), (f - s * 0.6, h - s * 0.6), (f - s * 1.75, h), (f - s * 0.6, h + s * 0.6)]
    m = pk.poly(GS(pts))
    if mask is not None:
        m &= mask
    c.fill(m, col)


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
    """Legging leg + violet boot. pitch + = toe up."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, 11.6, 11.0, 'fwd')
    leg = R_LEG
    lb = 1 if far else 2
    c.part(capsule(G(*hj), G(*knee), 3.3, 2.9), leg, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*knee), 2.8, 2.6), leg, base=lb, hi=1, sh=1)
    c.part(capsule(G(*knee), G(*ankle), 2.9, 2.3), leg, base=lb, hi=1, sh=1)
    pitch = math.radians(foot_pitch)

    def fpt(df, dh):
        x = df * math.cos(pitch) - dh * math.sin(pitch)
        y = df * math.sin(pitch) + dh * math.cos(pitch)
        return (ankle[0] + x, ankle[1] + y)

    heel = fpt(-2.6, -1.8)
    toe = fpt(5.4, -1.9)
    c.part(capsule(G(*heel), G(*toe), 2.4, 2.1), R_BOOT, base=lb, hi=1, sh=1)
    sole = capsule(G(*fpt(-2.9, -3.1)), G(*fpt(5.7, -3.2)), 0.9, 0.85)
    c.fill(sole, R_BOOT['cols'][0])
    # folded boot cuff + gold trim + toe highlight
    c.put(capsule(G(*fpt(-1.6, 0.4)), G(*fpt(2.2, 0.3)), 1.15, 1.15), R_BOOT['cols'][3 if not far else 2])
    c.put(capsule(G(*fpt(-1.4, 1.1)), G(*fpt(2.0, 1.0)), 0.55, 0.55), R_GOLD['cols'][2 if not far else 1])
    c.put(ellipse(*G(*fpt(4.6, -0.9)), 1.15, 0.8), R_BOOT['cols'][4 if not far else 2])


ROBE_BASE = [(6.2, 1.0), (6.6, -4.4), (7.9, -10.4), (9.3, -17.4), (10.8, -23.6),
             (7.2, -25.2), (3.4, -24.2), (-0.6, -25.6), (-4.6, -24.2), (-8.6, -25.2), (-11.4, -23.8),
             (-10.4, -18.6), (-8.8, -11.4), (-7.3, -5.2), (-6.2, 0.8)]
HEM_IDX = (4, 5, 6, 7, 8, 9, 10)


def draw_robe(c: Canvas, hip, sway=(0.0, 0.0), lift=0.0, wind=0.0, flare=0.0, tone=0):
    """Royal-blue skirt: folds, violet centre panel with gold borders and stars, violet + gold hem bands."""
    eff_lift = max(lift, 27.0 - hip[1] - sway[1])  # ground clamp: hem valleys stay at h >= 1.4

    def T(f, dh):
        t = max(0.0, min(1.0, -dh / 25.2))
        return (hip[0] + f + sway[0] * t - wind * t * 3.8 + math.copysign(flare * t, f), hip[1] + dh + sway[1] * t + eff_lift * t)

    pts = [T(f, dh) for f, dh in ROBE_BASE]
    m = pk.poly(GS(pts))
    c.part(m, R_ROBE, base=2 - tone, hi=1, sh=1, deep=1)
    # fold lines (shadow + light)
    for a, b, col in (((1.0, -2.0), (3.4, -24.4), 1), ((-3.4, -1.4), (-4.6, -24.4), 1),
                      ((4.2, -1.6), (7.2, -24.8), 3), ((-2.8, -2.0), (-8.5, -25.0), 3)):
        ln = pk._raster_line(G(*T(*a)), G(*T(*b)), 1.0) & m
        c.rgb[ln] = R_ROBE['cols'][col]
    # violet centre panel continuing the chest panel down to the hem
    panel = pk.poly(GS([T(-0.4, -0.8), T(2.8, -0.8), T(4.6, -24.0), T(0.4, -24.6)])) & m
    c.part(panel, R_VIOLET, base=2 - tone, hi=1, sh=1)
    c.put(pk._raster_line(G(*T(-0.3, -1.4)), G(*T(0.4, -24.0)), 0.55) & panel, R_GOLD['cols'][2])
    c.put(pk._raster_line(G(*T(2.8, -1.4)), G(*T(4.55, -23.6)), 0.55) & panel, R_GOLD['cols'][2])
    for dh in (-8.0, -15.0):
        p = T(2.2 + 0.02 * dh, dh)
        star(c, p[0], p[1], 1.05, R_GOLD['cols'][3], panel)
    # gold stars scattered on the skirt
    for f, dh, s in ((-5.2, -7.6, 0.85), (6.2, -12.6, 0.9), (-6.2, -16.6, 0.85), (6.8, -20.6, 0.8), (-3.2, -20.8, 0.75)):
        p = T(f, dh)
        star(c, p[0], p[1], s, R_GOLD['cols'][3], m & ~panel)
    # violet band + gold hem trim along the bottom edge
    hem = [pts[i] for i in HEM_IDX]
    band = pk.poly(GS(hem + [(f, h + 3.3) for f, h in reversed(hem)])) & m
    c.part(band, R_VIOLET, base=2 - tone, hi=1, sh=1)
    trim = pk.poly(GS(hem + [(f, h + 1.5) for f, h in reversed(hem)])) & m
    c.part(trim, R_GOLD, base=2 - tone, hi=1, sh=1)
    return m


def draw_torso(c: Canvas, hip, lean, tone=0):
    """Royal-blue bodice, violet chest panel with gold borders and star, gold sash, crystal pendant."""
    def B(fx, fy):
        r = rot((fx, fy), lean)
        return (hip[0] + r[0], hip[1] + r[1])

    body = pk.poly(GS([
        B(-6.0, -1.0), B(-6.8, 4.6), B(-6.8, 10.4), B(-4.8, 15.2), B(-0.2, 17.8),
        B(4.2, 16.6), B(6.6, 12.2), B(7.2, 6.2), B(6.5, 0.8), B(5.0, -1.0),
    ]))
    c.part(body, R_ROBE, base=2 - tone, hi=1, sh=1, deep=1)
    backm = pk.poly(GS([B(-7.2, -1.0), B(-3.4, -1.0), B(-3.0, 17.8), B(-6.4, 15.6)])) & body
    c.put(backm, R_ROBE['cols'][1 - tone])
    # violet chest panel
    panel = pk.poly(GS([B(-0.4, 17.6), B(3.4, 16.6), B(4.2, 6.0), B(4.0, -1.0), B(0.8, -1.0), B(0.0, 7.0)])) & body
    c.part(panel, R_VIOLET, base=2 - tone, hi=1, sh=1)
    c.put(capsule(G(*B(-0.3, 17.2)), G(*B(0.9, -0.6)), 0.5, 0.5) & panel, R_GOLD['cols'][2])
    c.put(capsule(G(*B(3.3, 16.4)), G(*B(4.1, -0.6)), 0.5, 0.5) & panel, R_GOLD['cols'][2])
    pc = B(2.4, 10.6)
    star(c, pc[0], pc[1], 1.25, R_GOLD['cols'][3], panel)
    # gold sash
    belt = pk.poly(GS([B(-6.6, -1.8), B(6.6, -0.6), B(6.6, 2.2), B(-6.6, 1.2)]))
    c.part(belt, R_GOLD, base=2 - tone, hi=1, sh=1)
    # violet sash tail with gold tip
    tail = pk.poly(GS([B(-1.4, 0.6), B(0.6, 0.8), B(0.4, -7.0), B(-0.6, -8.6), B(-1.8, -7.2), B(-2.4, -5.6)]))
    c.part(tail, R_VIOLET, base=2, hi=1, sh=1)
    tipm = pk.poly(GS([B(-1.4, -6.2), B(0.3, -6.0), B(0.4, -7.0), B(-0.6, -8.6), B(-1.8, -7.2), B(-2.3, -6.4)])) & tail
    c.part(tipm, R_GOLD, base=2, hi=1, sh=1)
    # hanging cyan crystal pendant on the belt
    cc = B(5.2, 1.2)
    cr = pk.poly(GS([B(5.2, 1.6), B(6.5, 0.4), B(6.6, -2.2), B(5.3, -4.2), B(4.0, -2.2), B(4.0, 0.4)]))
    c.part(cr, R_ICE, base=2, hi=1, sh=1)
    lf = pk.poly(GS([B(5.2, 1.4), B(5.2, 0.4), B(5.1, -3.6), B(4.2, -2.1), B(4.2, 0.3)])) & cr
    c.put(lf, R_ICE['cols'][3])
    c.fill(ellipse(*G(cc[0] - 0.9, cc[1] - 0.6), 0.55, 0.7) & cr, R_ICE['cols'][4])
    c.part(ellipse(*G(cc[0] + 0.1, cc[1] + 1.3), 1.2, 1.2), R_GOLD, base=2, hi=1, sh=1)
    return B


def draw_collar(c: Canvas, B, tone=0):
    """High violet collar standing around the neck with gold trim."""
    col = round_poly(GS([
        B(-5.8, 13.4), B(-6.8, 17.4), B(-4.8, 20.2), B(-2.0, 18.0), B(0.6, 16.8), B(2.8, 18.2),
        B(5.4, 19.4), B(6.6, 16.4), B(5.8, 13.2), B(0.4, 14.6),
    ]), 0.15)
    c.part(col, R_VIOLET, base=2 - tone, hi=1, sh=1)
    # inner shade near the neck
    inner = pk.poly(GS([B(-2.6, 15.2), B(0.6, 15.8), B(2.6, 19.0), B(-1.8, 19.4)])) & col
    c.put(inner, R_VIOLET['cols'][1 - tone])
    # gold edges along the collar points
    c.put(capsule(G(*B(-6.6, 17.2)), G(*B(-4.8, 20.0)), 0.6, 0.6) & col, R_GOLD['cols'][3])
    c.put(capsule(G(*B(-4.8, 20.0)), G(*B(-2.4, 18.2)), 0.55, 0.55) & col, R_GOLD['cols'][3])
    c.put(capsule(G(*B(5.4, 19.2)), G(*B(6.5, 16.4)), 0.6, 0.6) & col, R_GOLD['cols'][3])
    c.put(capsule(G(*B(2.8, 18.2)), G(*B(5.2, 19.3)), 0.55, 0.55) & col, R_GOLD['cols'][3])
    return col


def draw_head(c: Canvas, B, head_tilt=0.0, look=0.0, bob=(0.0, 0.0), eye_open=True, mouth_open=False,
              tone=0, hat_tilt=0.0, hat_drop=0.0):
    """Face with violet fringe under a wide-brimmed pointed hat (brim, band, stars, gold bobble)."""
    centre = B(0.8 + bob[0], 19.6 + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    def HE(cx, cy, rx, ry, n=22):
        return pk.poly(GS([H(cx + math.cos(2 * math.pi * i / n) * rx, cy + math.sin(2 * math.pi * i / n) * ry)
                           for i in range(n)]))

    # hat frame (the hat can tilt separately on the head)
    hc = H(0.0, 5.6 - hat_drop)

    def HH(fx, fy):
        r = rot((fx, fy), -hat_tilt)
        return (hc[0] + r[0], hc[1] + r[1])

    def HHP(points):
        return [G(*HH(fx, fy)) for fx, fy in points]

    # back hair mass
    hair_b = round_poly(HP([(-4.8, 1.6), (-5.2, -2.6), (-4.0, -5.0), (-1.6, -5.8), (0.6, -5.2), (0.8, 1.6)]), 0.1)
    c.part(hair_b, R_HAIR, base=2 - tone, hi=1, sh=1)
    # neck
    c.part(pk.poly(HP([(0.0, -6.4), (3.0, -6.4), (3.2, -4.4), (-0.2, -4.2)])), R_SKIN, base=1, hi=0, sh=1)
    # face
    face = HE(1.2, -0.6, 3.4, 3.9) & ~pk.poly(HP([(-5.0, 1.2), (-4.4, -2.2), (-2.6, -2.6), (-2.6, 1.4)]))
    c.part(face, R_SKIN, base=2 - tone, hi=1, sh=1)
    # ear
    c.part(ellipse(*G(*H(-2.2, -0.9)), 1.05, 1.35), R_SKIN, base=1 + (1 - tone), hi=1, sh=1)
    # fringe sweeping across the brow
    fringe = round_poly(HP([
        (-4.2, 4.4), (-4.4, 2.0), (-3.0, 1.0), (-1.8, 2.3), (0.4, 1.0), (2.0, 2.2), (3.8, 1.2), (4.7, 2.8), (4.4, 4.5),
    ]), 0.0) & face
    c.part(fringe, R_HAIR, base=2 - tone, hi=1, sh=1)
    c.put(capsule(G(*H(-3.2, 3.6)), G(*H(-2.4, 1.8)), 0.5, 0.5) & fringe, R_HAIR['cols'][3])
    # shadow under the brim
    c.put(capsule(G(*H(-2.6, 1.9)), G(*H(4.0, 2.0)), 0.9, 0.9) & face & ~fringe, R_SKIN['cols'][1])
    # eyes
    if eye_open:
        for ex, erx, ery in ((3.3, 0.95, 1.35), (0.5, 0.8, 1.2)):
            ey = HE(ex + look * 0.35, -0.45, erx, ery) & face
            c.fill(ey, hexc('#1c1830'))
            c.put(HE(ex + look * 0.35 + 0.25, -0.05, 0.42, 0.45) & ey, hexc('#cfe6ff'))
        # brow lines
        c.put(capsule(G(*H(2.1, 1.15)), G(*H(4.4, 1.3)), 0.6, 0.6) & face & ~fringe, R_HAIR['cols'][0])
        c.put(capsule(G(*H(-0.2, 1.2)), G(*H(1.3, 1.3)), 0.55, 0.55) & face & ~fringe, R_HAIR['cols'][0])
    else:
        c.put(capsule(G(*H(2.4, -0.4)), G(*H(4.2, -0.3)), 0.55, 0.55) & face, hexc('#5a3a34'))
        c.put(capsule(G(*H(-0.3, -0.4)), G(*H(1.2, -0.4)), 0.5, 0.5) & face, hexc('#5a3a34'))
    # cheek blush + nose
    c.put(HE(1.0, -2.1, 1.15, 0.8) & face, R_SKIN['cols'][3])
    c.put(capsule(G(*H(4.0, -0.7)), G(*H(4.7, -2.0)), 0.85, 0.85) & face, R_SKIN['cols'][2])
    c.put(HE(4.6, -2.0, 0.55, 0.45) & face, R_SKIN['cols'][3])
    # mouth
    if mouth_open:
        c.fill(HE(2.6, -3.5, 1.1, 0.95) & face, hexc('#4a2230'))
        c.put(HE(2.6, -3.1, 0.65, 0.3) & face, hexc('#ffe6cc'))
    else:
        c.put(capsule(G(*H(1.8, -3.4)), G(*H(3.4, -3.25)), 0.5, 0.5) & face, hexc('#7c3d3c'))

    # ---- hat ----
    # wide brim (dark underside with a lit top edge and a violet rim band)
    brim = round_poly(HHP([(-9.0, 0.0), (-5.2, 1.3), (0.8, 1.7), (7.0, 1.3), (10.8, 0.1), (9.0, -1.1), (3.0, -1.0), (-3.6, -1.3), (-8.2, -1.2)]), 0.1)
    c.part(brim, R_ROBE_DK, base=2 - tone, hi=0, sh=1)
    edge = round_poly(HHP([(-9.0, 0.2), (-5.2, 1.5), (0.8, 1.9), (7.0, 1.5), (10.8, 0.3), (9.0, -0.5), (3.0, -0.4), (-3.6, -0.7), (-8.2, -0.6)]), 0.0) & brim
    c.part(edge, R_ROBE, base=2 - tone, hi=1, sh=1)
    c.put(capsule(G(*HH(10.4, 0.2)), G(*HH(8.6, 0.5)), 0.75, 0.75) & brim, R_GOLD['cols'][2])
    # crown cone leaning back to the tip
    crown = round_poly(HHP([
        (-6.0, -0.2), (-5.0, 3.4), (-3.9, 6.2), (-3.7, 8.8), (-4.8, 11.2), (-1.7, 10.6), (0.6, 9.0),
        (2.7, 6.7), (4.5, 3.6), (6.1, 0.4),
    ]), 0.15)
    c.part(crown, R_ROBE, base=2 - tone, hi=1, sh=1, deep=1)
    # cone folds
    c.put(capsule(G(*HH(-4.0, 3.0)), G(*HH(-3.8, 8.4)), 0.55, 0.55) & crown, R_ROBE['cols'][1 - tone])
    c.put(capsule(G(*HH(3.6, 3.2)), G(*HH(1.2, 7.4)), 0.6, 0.6) & crown, R_ROBE['cols'][3])
    # violet hat band
    band = round_poly(HHP([(-6.1, 0.6), (-5.6, 3.6), (6.0, 4.0), (6.4, 1.0)]), 0.0) & crown
    c.part(band, R_VIOLET, base=2 - tone, hi=1, sh=1)
    # gold trim edges of the band + gold star buckle
    c.put(capsule(G(*HH(-5.9, 3.4)), G(*HH(6.0, 3.8)), 0.5, 0.5) & band, R_GOLD['cols'][2])
    bc = HH(3.4, 2.3)
    star(c, bc[0], bc[1], 1.15, R_GOLD['cols'][3], band)
    # gold stars on the cone
    sc = HH(-1.5, 6.2)
    star(c, sc[0], sc[1], 0.95, R_GOLD['cols'][3], crown & ~band)
    sc2 = HH(1.6, 5.0)
    star(c, sc2[0], sc2[1], 0.8, R_GOLD['cols'][3], crown & ~band)
    # gold bobble at the bent tip
    tip = HH(-5.1, 11.5)
    c.part(ellipse(*G(*tip), 1.35, 1.35), R_GOLD, base=2 - tone, hi=1, sh=1)
    c.fill(ellipse(*G(tip[0] - 0.4, tip[1] + 0.45), 0.45, 0.45), R_GOLD['cols'][4])


def draw_sleeve(c: Canvas, shoulder, target, far=False, hand=True, elbow_pref='down'):
    """Wide bell sleeve: upper sleeve, flared forearm sleeve, arcane cuff, bare wrist, hand."""
    elbow = ik_pick(shoulder, target, 8.2, 7.8, elbow_pref)
    robe = R_ROBE_DK if far else R_ROBE
    lb = 1 if far else 2
    d = sub(target, elbow)
    ln = vlen(d) or 1.0
    ux, uy = d[0] / ln, d[1] / ln
    wrist = (elbow[0] + ux * ln * 0.74, elbow[1] + uy * ln * 0.74)
    # shadow rim so the near sleeve separates from the robe
    if not far:
        shade = R_ROBE['cols'][1]
        c.fill(capsule(G(shoulder[0] + 1.0, shoulder[1] - 0.8), G(elbow[0] + 1.0, elbow[1] - 0.8), 3.3, 3.2), shade)
        c.fill(capsule(G(elbow[0] + 1.0, elbow[1] - 0.8), G(wrist[0] + 1.0, wrist[1] - 0.8), 3.2, 4.2), shade)
    c.part(capsule(G(*shoulder), G(*elbow), 2.9, 2.7), robe, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*elbow), 2.7, 2.5), robe, base=lb, hi=1, sh=1)
    # bell sleeve, wider at the cuff
    c.part(capsule(G(*elbow), G(*wrist), 2.7, 3.7), robe, base=lb, hi=1, sh=1, deep=1)
    c.put(capsule(G(*lerp(elbow, wrist, 0.1)), G(*lerp(elbow, wrist, 0.85)), 0.5, 0.5) & capsule(G(*elbow), G(*wrist), 2.7, 3.7),
          robe['cols'][lb - 1])
    # arcane cuff ring across the sleeve end with a thin gold edge
    vx, vy = -uy * 3.3, ux * 3.3
    cuff = capsule(G(wrist[0] - vx * 0.86 + ux * 0.4, wrist[1] - vy * 0.86 + uy * 0.4),
                   G(wrist[0] + vx * 0.86 + ux * 0.4, wrist[1] + vy * 0.86 + uy * 0.4), 1.2, 1.2)
    c.part(cuff, R_ARCANE, base=2 if not far else 1, hi=1, sh=1)
    c.put(capsule(G(wrist[0] - vx * 0.8 + ux * 1.35, wrist[1] - vy * 0.8 + uy * 1.35),
                  G(wrist[0] + vx * 0.8 + ux * 1.35, wrist[1] + vy * 0.8 + uy * 1.35), 0.5, 0.5), R_GOLD['cols'][2 if not far else 1])
    # bare wrist / forearm
    if not far:
        c.fill(capsule(G(wrist[0] + ux * 1.2 + 0.9, wrist[1] + uy * 1.2 - 0.7), G(target[0] + 0.9, target[1] - 0.7), 2.4, 2.5),
               R_ROBE['cols'][1])
    c.part(capsule(G(wrist[0] + ux * 1.2, wrist[1] + uy * 1.2), G(*target), 1.6, 1.75), R_SKIN, base=2 - (1 if far else 0),
           hi=1, sh=1)
    if hand:
        hc = (target[0] + ux * 0.5, target[1] + uy * 0.5)
        hm = ellipse(*G(*hc), 2.35, 2.2)
        c.part(hm, R_SKIN, base=2 - (1 if far else 0), hi=1, sh=1)
        c.put(ellipse(*G(hc[0] + 0.8, hc[1] + 0.8), 0.85, 0.75) & hm, R_SKIN['cols'][4 if not far else 3])
    return elbow


# ---------------------------------------------------------------------------
# Staff head: flame / ice crystal tuned by head_size and flicker
# ---------------------------------------------------------------------------

def _head_local(a, b, s, ts=0.0):
    """Scale a staff-local (along, across) point about the head base; ts = lateral tip shift."""
    return (a * s, b * s + ts * (a * s / 8.5) ** 2)


def draw_staff(c: Canvas, grip, angle_deg, head='flame', head_size=1.0, flicker=0.0, burst=0.0, burst_dir=None,
               butt=23.0, length=11.5, tone=0, spark=True):
    """Dark wood staff: gold ferrule and bands, open gold cup, flame or ice crystal, optional burst."""
    u = pdir(angle_deg)
    v = (-u[1], u[0])

    def P(a, b):
        return (grip[0] + u[0] * a + v[0] * b, grip[1] + u[1] * a + v[1] * b)

    def HL(a, b, ts=0.0):
        q = _head_local(a, b, head_size, ts)
        return P(length + 0.8 + q[0], q[1])

    # ground clamp: never let the ferrule sink below the floor line
    if u[1] > 0.2:
        butt = min(butt, max(6.0, (grip[1] - 2.75) / u[1]))
    # shaft
    c.part(capsule(G(*P(-butt, 0)), G(*P(length * 0.3, 0)), 1.55, 1.45), R_WOOD, base=2, hi=1, sh=1)
    c.part(capsule(G(*P(length * 0.3, 0)), G(*P(length, 0)), 1.45, 1.35), R_WOOD, base=2, hi=1, sh=1)
    c.put(capsule(G(*P(-butt + 2.0, 0.5)), G(*P(length - 1.4, 0.5)), 0.5, 0.5), R_WOOD['cols'][3])
    # gold ferrule + bands
    c.part(capsule(G(*P(-butt, 0)), G(*P(-butt + 1.7, 0)), 1.65, 1.65), R_GOLD, base=2 - tone, hi=1, sh=1)
    for a in (length - 2.8, 4.2):
        c.part(capsule(G(*P(a - 0.85, -1.7)), G(*P(a + 0.85, 1.7)), 0.9, 0.9), R_GOLD, base=2 - tone, hi=1, sh=1)

    # ---- head ----
    bs = head_size
    if head == 'flame':
        ts = flicker * 1.7
        outer = [HL(0.0, -2.5, ts), HL(1.4, -3.1, ts), HL(3.0, -2.6, ts), HL(4.6, -1.9, ts), HL(6.2, -1.5, ts),
                 HL(7.9, -0.9, ts), HL(9.0, -0.2, ts), HL(7.2, 1.0, ts), HL(6.0, 1.1, ts), HL(4.6, 1.7, ts),
                 HL(3.0, 2.5, ts), HL(1.4, 3.0, ts), HL(0.0, 2.4, ts)]
        fm = pk.poly(GS(outer))
        c.part(fm, R_FIRE, base=2 - tone, hi=1, sh=1)
        core = [HL(0.6, -1.7, ts), HL(2.2, -2.0, ts), HL(4.0, -1.4, ts), HL(5.6, -0.5, ts), HL(4.2, 1.0, ts),
                HL(2.4, 1.7, ts), HL(0.6, 1.6, ts)]
        c.put(pk.poly(GS(core)) & fm, R_FIRE['cols'][3])
        c.put(pk.poly(GS([HL(0.8, -1.0, ts), HL(2.4, -1.2, ts), HL(3.8, -0.4, ts), HL(2.4, 0.9, ts), HL(0.8, 0.9, ts)])) & fm,
              R_FIRE['cols'][4])
        if spark:
            for da, db, r in ((10.4, -1.6 + ts, 0.85), (11.8, 1.4 + ts, 0.65), (9.9, 3.0, 0.55)):
                c.fill(ellipse(*G(*P(length + 0.8 + da * bs, db * bs)), r * 0.95, r * 0.95), R_FIRE['cols'][3 if r > 0.6 else 2])
    elif head == 'crystal':
        ts = 0.0
        cr = [HL(0.0, -1.5, ts), HL(2.0, -3.1, ts), HL(5.6, -2.7, ts), HL(8.9, 0.0, ts), HL(5.6, 2.7, ts),
              HL(2.0, 3.1, ts), HL(0.0, 1.5, ts)]
        cm = pk.poly(GS(cr))
        c.part(cm, R_ICE, base=2 - tone, hi=1, sh=1, deep=1)
        # upper-left lit facet
        c.put(pk.poly(GS([HL(0.4, -1.2, ts), HL(2.2, -2.4, ts), HL(5.4, -2.1, ts), HL(8.2, 0.0, ts), HL(5.4, -0.2, ts), HL(2.2, -0.3, ts)])) & cm,
              R_ICE['cols'][3])
        c.put(pk.poly(GS([HL(0.8, -1.0, ts), HL(2.2, -1.8, ts), HL(3.4, -1.6, ts), HL(2.2, -0.7, ts)])) & cm, R_ICE['cols'][4])
        # lower-right shaded facet
        c.put(pk.poly(GS([HL(2.0, 1.2, ts), HL(5.4, 1.0, ts), HL(8.0, 0.3, ts), HL(5.4, 2.2, ts), HL(2.0, 2.6, ts)])) & cm,
              R_ICE['cols'][1])
        if spark:
            for da, db, s in ((5.2, -4.6, 0.85), (8.2, 3.8, 0.7), (11.4, -1.2, 0.6)):
                sp = P(length + 0.8 + da * bs, db * bs)
                star(c, sp[0], sp[1], s, R_ICE['cols'][4 if s > 0.7 else 3])
    elif head == 'ember':
        # dying ember in the cup
        c.fill(ellipse(*G(*P(length + 1.6, 0.0)), 1.5, 1.5), R_FIRE['cols'][1])
        c.fill(ellipse(*G(*P(length + 2.0, 0.2)), 0.8, 0.8), R_FIRE['cols'][2])
        if spark:
            c.fill(ellipse(*G(*P(length + 5.4, 1.4)), 0.6, 0.6), R_FIRE['cols'][1])
            c.fill(ellipse(*G(*P(length + 7.4, 0.2)), 0.5, 0.5), R_FIRE['cols'][0])

    # open gold cup with two prongs cradling the head
    cup = capsule(G(*P(length + 0.1, -2.6)), G(*P(length + 0.1, 2.6)), 1.15, 1.15)
    c.part(cup, R_GOLD, base=2 - tone, hi=1, sh=1)
    for sgn in (-1.0, 1.0):
        pr = capsule(G(*P(length + 0.4, sgn * 2.5)), G(*P(length + 2.3 * max(0.55, bs * 0.8), sgn * 3.3)), 0.95, 0.8)
        c.part(pr, R_GOLD, base=2 - tone, hi=1, sh=1)
        c.fill(ellipse(*G(*P(length + 2.5 * max(0.55, bs * 0.8), sgn * 3.4)), 0.95, 0.95), R_GOLD['cols'][3])

    # radial burst when a spell releases
    if burst > 0.0:
        if burst_dir is None:
            burst_dir = angle_deg
        ramp_b = R_ICE if head == 'crystal' else R_FIRE
        oc = P(length + 4.2, 0.0)
        n = 7
        for k in range(n):
            ang = burst_dir + (k - (n - 1) / 2.0) * 21.0
            d = pdir(ang)
            ln = (2.0 + 5.4 * burst) * (1.0 - 0.16 * abs(k - (n - 1) / 2.0))
            r0, r1 = 3.6, 3.9 + ln
            w = 1.05
            tip = (oc[0] + d[0] * r1, oc[1] + d[1] * r1)
            b0 = (oc[0] + d[0] * r0 - d[1] * w, oc[1] + d[1] * r0 + d[0] * w)
            b1 = (oc[0] + d[0] * r0 + d[1] * w, oc[1] + d[1] * r0 - d[0] * w)
            c.fill(pk.poly(GS([b0, tip, b1])), ramp_b['cols'][4 if k % 2 == 0 else 3])
    return P(length + 3.5, 0.0)


def draw_tome(c: Canvas, pos, tilt=-14.0, glow=0.0):
    """Small open tome: royal-blue cover, gold corners, cream pages, glowing arcane rune."""
    def P(df, dh):
        r = rot((df, dh), -tilt)
        return (pos[0] + r[0], pos[1] + r[1])

    cover = round_poly(GS([P(-5.4, -1.8), P(-0.2, -2.8), P(5.4, -1.7), P(4.9, 2.6), P(-0.2, 3.4), P(-4.8, 2.7)]), 0.2)
    c.part(cover, R_ROBE, base=2, hi=1, sh=1)
    # page block
    pages = pk.poly(GS([P(-4.6, -1.4), P(-0.4, -2.4), P(-0.4, 2.6), P(-4.2, 2.1)]))
    c.part(pages, R_PAGE, base=2, hi=1, sh=1)
    pages_r = pk.poly(GS([P(0.4, -2.4), P(4.6, -1.3), P(4.2, 2.1), P(0.4, 2.6)]))
    c.part(pages_r, R_PAGE, base=2, hi=1, sh=1)
    # spine shadow
    c.put(pk.poly(GS([P(-0.5, -2.4), P(0.5, -2.4), P(0.5, 2.7), P(-0.5, 2.7)])), R_ROBE['cols'][0])
    # page text strokes
    for k in range(3):
        hh = 1.2 - k * 1.1
        c.put(pk._raster_line(G(*P(-3.6, hh)), G(*P(-1.1, hh - 0.2)), 0.5) & pages, R_PAGE['cols'][1])
    # glowing rune on the right page
    rc = P(2.4, 0.2)
    col = R_ARCANE['cols'][4 if glow > 0.45 else 3]
    star(c, rc[0], rc[1], 1.15, col, pages_r)
    if glow > 0.6:
        star(c, P(-2.4, 0.6)[0], P(-2.4, 0.6)[1], 0.8, R_ARCANE['cols'][3], pages)
    # gold corner caps
    for df, dh in ((-4.9, 2.3), (4.9, 2.2)):
        c.part(ellipse(*G(*P(df, dh)), 1.0, 1.0), R_GOLD, base=2, hi=1, sh=1)


def draw_flask(c: Canvas, pos, tilt=0.0):
    """Small red healing flask. pos = centre of the bottle in (f, h); tilt in degrees."""
    def P(df, dh):
        r = rot((df, dh), -tilt)
        return (pos[0] + r[0], pos[1] + r[1])

    body = round_poly(GS([P(-2.5, -3.0), P(2.5, -3.0), P(3.0, -0.7), P(2.3, 2.3), P(-2.3, 2.3), P(-3.0, -0.7)]), 0.3)
    c.part(body, R_FLASK, base=2, hi=1, sh=1, deep=1)
    neck = pk.poly(GS([P(-1.15, 2.1), P(1.15, 2.1), P(1.05, 3.8), P(-1.05, 3.8)]))
    c.part(neck, R_FLASK, base=2, hi=1, sh=1)
    cork = pk.poly(GS([P(-1.35, 3.6), P(1.35, 3.6), P(1.15, 5.0), P(-1.15, 5.0)]))
    c.part(cork, R_WOOD, base=3, hi=1, sh=1)
    band = pk.poly(GS([P(-2.4, 0.0), P(2.4, 0.0), P(2.4, 1.05), P(-2.4, 1.05)])) & body
    c.part(band, R_PAGE, base=2, hi=1, sh=1)
    glint = pk.poly(GS([P(-1.8, -2.2), P(-0.9, -2.2), P(-0.9, -0.9), P(-1.8, -0.9)])) & body
    c.fill(glint, R_FLASK['cols'][4])


# ---------------------------------------------------------------------------
# Frame assembly for upright poses
# ---------------------------------------------------------------------------

def draw_ward(c: Canvas, centre=(8.5, 33.0), r=17.0, span=52.0, phase=0.0, sweep=0.0, ramp=None):
    """Ward: a curved, see-through barrier of magic in front of the hero.
    (centre) = centre of the arc circle in (f, h); r = radius; span = half angle in degrees;
    phase tilts the arc; sweep slides the rune glint along the barrier."""
    ramp = R_ICE if ramp is None else ramp
    cols = ramp['cols']
    cx, cy = centre
    xx, yy = np.meshgrid(np.arange(pk.W), np.arange(pk.H))
    dx = xx - (OX + cx)
    dy = (OY - cy) - yy
    rr = np.hypot(dx, dy)
    ang = np.degrees(np.arctan2(dy, dx)) - phase
    inarc = np.abs(ang) <= span
    chk = ((xx + yy) % 2 == 0)
    chk2 = ((xx * 3 + yy) % 4 == 0)
    # see-through body: dithered bands (denser near the rim, sparse inside)
    c.fill(inarc & (rr <= r - 1.0) & (rr >= r - 3.0) & chk, cols[3])
    c.fill(inarc & (rr <= r - 2.6) & (rr >= r - 4.8) & chk2, cols[2])
    c.fill(inarc & (rr <= r - 4.4) & (rr >= r - 5.6) & (((xx + yy) % 3) == 0), cols[1])
    # bright rim + hot core of the arc
    rim = inarc & (rr <= r) & (rr >= r - 1.0)
    c.fill(rim, cols[3])
    c.fill(rim & (np.abs(ang) <= span * 0.45), cols[4])
    # sparkles at both tips of the arc
    for s in (-1.0, 1.0):
        t = math.radians(phase + s * (span - 1.0))
        p = G(cx + (r - 0.2) * math.cos(t), cy + (r - 0.2) * math.sin(t))
        c.fill(ellipse(p[0], p[1], 1.15, 1.15), cols[4])
    # rune glint riding the barrier
    tx = cx + (r - 2.4) * math.cos(math.radians(phase + sweep))
    ty = cy + (r - 2.4) * math.sin(math.radians(phase + sweep))
    s = 1.35
    pts = [(tx, ty + s * 1.75), (tx + s * 0.6, ty + s * 0.6), (tx + s * 1.75, ty), (tx + s * 0.6, ty - s * 0.6),
           (tx, ty - s * 1.75), (tx - s * 0.6, ty - s * 0.6), (tx - s * 1.75, ty), (tx - s * 0.6, ty + s * 0.6)]
    c.fill(pk.poly(GS(pts)), cols[4])


def draw_trail(c: Canvas, amount=1.0, ramp=None, centre=(0.0, 0.0)):
    """Dash after-image: tapered streaks of magic trailing behind the hero."""
    ramp = R_ICE if ramp is None else ramp
    cols = ramp['cols']
    cx, cy = centre
    xx, yy = np.meshgrid(np.arange(pk.W), np.arange(pk.H))
    f = (xx - OX).astype(float)
    h = (OY - yy).astype(float)
    for dh, thick, ln, base in ((13.5, 0.9, 15.0, 3), (6.5, 1.5, 24.0, 3), (-1.5, 1.2, 18.0, 2), (-8.5, 0.8, 11.0, 1)):
        L = ln * amount
        if L < 2.0:
            continue
        x0 = cx - 3.0
        along = (x0 - f) / L
        inside = (f <= x0) & (f >= x0 - L) & (np.abs(h - (cy + dh)) <= thick)
        lead = inside & (along <= 0.18)
        body = inside & (along > 0.18) & (along <= 0.62)
        tail = inside & (along > 0.62)
        c.fill(lead, cols[4 if base >= 3 else 3])
        c.fill(body, cols[base])
        c.fill(tail & (((xx + yy) % 2) == 0), cols[max(0, base - 1)])
        c.fill(inside & (np.abs(np.abs(h - (cy + dh)) - thick) < 0.6) & (((xx * 2 + yy) % 3) == 0), cols[min(4, base + 1)])


def build_upright(pose: dict) -> Canvas:
    c = Canvas()
    hip = pose.get('hip', (0.0, HIP_H))
    lean = pose.get('lean', 0.0)
    B = lambda fx, fy: add(hip, rot((fx, fy), lean))

    # 1. far arm (free hand)
    far_sh = B(-2.2, 14.6)
    far_hand = pose.get('far_hand', (-6.4, 21.0))
    draw_sleeve(c, far_sh, far_hand, far=True, hand=pose.get('flask') is None,
                elbow_pref=pose.get('far_elbow', 'back'))

    # 2. legs (back leg first), covered by the robe unless the hem lifts
    draw_leg(c, hip, pose.get('back_ankle', (-5.2, ANKLE_H)), pose.get('back_pitch', 0.0), far=True, hip_dx=-1.8)
    draw_leg(c, hip, pose.get('front_ankle', (5.2, ANKLE_H)), pose.get('front_pitch', 0.0), far=False, hip_dx=1.7)

    # 3. robe skirt
    draw_robe(c, hip, pose.get('robe_sway', (0.0, 0.0)), pose.get('robe_lift', 0.0), pose.get('robe_wind', 0.0),
              pose.get('robe_flare', 0.0))

    # 4. bodice + 5. collar
    Bt = draw_torso(c, hip, lean)
    draw_collar(c, Bt)

    # 6. head and hat
    draw_head(c, Bt, pose.get('head_tilt', 0.0), pose.get('look', 0.0), pose.get('head_bob', (0.0, 0.0)),
              eye_open=pose.get('eye_open', True), mouth_open=pose.get('mouth_open', False),
              hat_tilt=pose.get('hat_tilt', 0.0), hat_drop=pose.get('hat_drop', 0.0))

    # 7. near arm + staff
    near_sh = B(3.4, 14.4)
    staff = pose.get('staff', (9.0, 25.6, 88.0))
    near_hand = pose.get('near_hand')
    if near_hand is None:
        near_hand = (staff[0], staff[1]) if staff is not None else (5.8, 26.4)
    draw_sleeve(c, near_sh, near_hand, far=False, hand=staff is None, elbow_pref=pose.get('near_elbow', 'down'))
    if staff is not None:
        draw_staff(c, (staff[0], staff[1]), staff[2], head=pose.get('head', 'flame'),
                   head_size=pose.get('head_size', 1.0), flicker=pose.get('flicker', 0.0),
                   burst=pose.get('burst', 0.0), burst_dir=pose.get('burst_dir'),
                   butt=pose.get('butt', 23.0), spark=pose.get('spark', True))
        hc = (near_hand[0] + 0.3, near_hand[1] + 0.1)
        hm = ellipse(*G(*hc), 2.45, 2.3)
        c.part(hm, R_SKIN, base=2, hi=1, sh=1)
        c.put(ellipse(*G(hc[0] + 0.9, hc[1] + 0.8), 0.9, 0.75) & hm, R_SKIN['cols'][4])
        c.put(capsule(G(hc[0] - 0.4, hc[1] - 1.3), G(hc[0] + 0.9, hc[1] - 1.5), 0.45, 0.45) & hm, R_SKIN['cols'][1])

    # 8. tome in the far hand
    if pose.get('tome') is not None:
        tm = pose['tome']
        draw_tome(c, (tm[0], tm[1]), tm[2] if len(tm) > 2 else -14.0, tm[3] if len(tm) > 3 else 0.0)

    # 9. flask in the far hand
    if pose.get('flask') is not None:
        fl = pose['flask']
        draw_flask(c, (fl[0], fl[1]), fl[2])
        hc = (fl[0] + 0.3, fl[1] - 0.4)
        hm = ellipse(*G(*hc), 2.35, 2.25)
        c.part(hm, R_SKIN, base=2, hi=1, sh=1)
        c.put(ellipse(*G(hc[0] + 0.8, hc[1] + 0.8), 0.85, 0.75) & hm, R_SKIN['cols'][4])

    c.outline(OUTLINE)
    if pose.get('ward') is not None:
        draw_ward(c, **pose['ward'])
    if pose.get('trail') is not None:
        draw_trail(c, **pose['trail'])
    return c


# ---------------------------------------------------------------------------
# Lying pose (downed) — hat knocked back, robe spread, fallen staff with an ember
# ---------------------------------------------------------------------------

def build_lying(breath=0.0, sway=0.0, eye_open=False) -> Canvas:
    """Mage lying on the back (downed state). Head to the right, face up, fallen staff in front."""
    c = Canvas()

    # 1. legs under the robe: booted lower legs + boots stick out at the left hem
    draw_leg(c, (-8.0, 6.0), (-25.6, 7.0), 96.0, far=True, knee=(-17.0, 9.0))
    draw_leg(c, (-8.0, 5.0), (-23.4, 5.6), 104.0, far=False, knee=(-15.4, 8.2))

    # 2. spread robe skirt on the floor (fan from the waist toward the left)
    rb = [(-4.0, 9.2), (-10.0, 10.2), (-15.0, 10.0), (-19.4, 8.8 + sway * 0.3), (-22.6, 6.6 + sway * 0.5),
          (-20.2, 4.4 + sway * 0.2), (-22.4, 2.0), (-17.6, 2.8), (-12.8, 1.4), (-8.0, 2.6), (-3.0, 1.3),
          (3.0, 2.4), (10.0, 1.4), (15.0, 2.6), (12.0, 5.4)]
    rm = pk.poly(GS(rb))
    c.part(rm, R_ROBE, base=2, hi=1, sh=1, deep=1)
    for a, b, col in (((-7.5, 6.8), (-19.0, 3.2), 1), ((-7.0, 5.0), (-12.4, 1.8), 1), ((-6.0, 8.0), (-15.0, 6.4), 3),
                      ((-3.0, 4.0), (-19.4, 4.8), 1)):
        ln = pk._raster_line(G(*a), G(*b), 1.0) & rm
        c.rgb[ln] = R_ROBE['cols'][col]
    # violet band + gold trim along the lower edge of the spread robe
    hem = [(-22.4, 2.0), (-17.6, 2.8), (-12.8, 1.4), (-8.0, 2.6), (-3.0, 1.3), (3.0, 2.4), (10.0, 1.4), (15.0, 2.6)]
    band = pk.poly(GS(hem + [(f, h + 3.0) for f, h in reversed(hem)])) & rm
    c.part(band, R_VIOLET, base=2, hi=1, sh=1)
    trim = pk.poly(GS(hem + [(f, h + 1.2) for f, h in reversed(hem)])) & rm
    c.part(trim, R_GOLD, base=2, hi=1, sh=1)
    # violet centre panel peeking under the waist
    sp = pk.poly(GS([(-14.0, 4.6), (-20.4, 5.0), (-21.8, 3.2), (-15.0, 3.0)])) & rm & ~band
    c.put(sp, R_VIOLET['cols'][2])
    for f, h, s in ((-11.4, 5.8, 0.85), (-16.4, 6.6, 0.8)):
        star(c, f, h, s, R_GOLD['cols'][3], rm & ~band & ~sp)

    # 3. torso lying on the back + collar
    hip = (-4.5, 7.4 + breath * 0.3)
    lean = 84.0
    Bt = draw_torso(c, hip, lean)
    # far arm stretched above the head, resting on the ground
    far_sh = Bt(-2.2, 14.6)
    draw_sleeve(c, far_sh, (27.0, 5.4 + breath * 0.3), far=True, hand=True, elbow_pref='up')
    draw_collar(c, Bt)

    # 4. head resting on the ground, hat tipped back
    draw_head(c, Bt, head_tilt=-72.0, eye_open=eye_open, bob=(0.0, breath * 0.4), hat_tilt=-26.0, hat_drop=-0.4)

    # 5. near arm resting across the bodice
    near_sh = Bt(3.4, 14.4)
    draw_sleeve(c, near_sh, (0.4, 12.6 + breath * 0.8), far=False, hand=True, elbow_pref='up')

    # 6. fallen staff lying across the front of the robe, ember in the cup near the head
    draw_staff(c, (-7.4, 5.9), 0.0, head='ember', head_size=0.9, butt=22.0, length=11.5, spark=True)
    hc = (-0.2, 6.6)
    hm = ellipse(*G(*hc), 2.35, 2.25)
    c.part(hm, R_SKIN, base=2, hi=1, sh=1)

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
        'fire': dict(lean=8.0, hip=(1.2, 25.6), front_ankle=(7.0, ANKLE_H), staff=(11.6, 33.0, 44.0), head='flame',
                     head_size=1.25, burst=1.0, burst_dir=44.0, far_hand=(11.6, 31.6), far_elbow='down', head_tilt=4.0),
        'ice': dict(lean=6.0, hip=(1.0, 25.8), front_ankle=(6.8, ANKLE_H), staff=(11.2, 29.0, 16.0), head='crystal',
                    head_size=1.2, burst=1.0, burst_dir=16.0, far_hand=(12.4, 34.6), far_elbow='down', head_tilt=5.0,
                    tome=(13.4, 37.0, -16.0, 1.0), mouth_open=True),
        'lying': None,
    }
    imgs = []
    for name, p in poses.items():
        if p is None:
            c = build_lying(0.0, 0.0, True)
        else:
            c = build_upright(p)
        ys, xs = np.where(c.a)
        print(name, 'bbox x', xs.min(), xs.max(), 'y', ys.min(), ys.max(), 'h', ys.max() - ys.min() + 1)
        im = c.image()
        im.save(out_dir / f'{name}.png')
        imgs.append(im)
    sh = sheet(imgs, cols=2, zoom=6)
    sh.save(out_dir / 'sheet1.png')
    print('saved', out_dir / 'sheet1.png', sh.size)
