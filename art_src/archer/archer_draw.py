"""Realmbreakers — Archer hero pixel-art frame builder (hooded forest ranger).

Style: modern detailed pixel art (Metal Slug energy), 1x logical pixel grid,
96x96 frame cell, 64 px visible height, feet anchor (48, 88).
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
# Palette (sRGB anchors from docs/ART_DIRECTION.md, expanded into ramps)
# ---------------------------------------------------------------------------

OUTLINE = hexc('#161826')

R_CLOAK = ramp('#153327', '#255539', '#3f8448', '#6fae4b', '#a8d873')    # hood, sleeves, mantle cloth
R_CLOAK2 = ramp('#122b23', '#1f4a35', '#34743f', '#5aa14b', '#8cc663')   # cloak behind the body (slightly darker)
R_CLOAK_FAR = ramp('#102620', '#1b4231', '#2e693c', '#4d9048', '#77b65c')  # far-side arm
R_HOOD_IN = ramp('#0a1a15', '#0f241c', '#153024', '#1c3d2d', '#264f3a')
R_LEATHER = ramp('#2c1a13', '#59351f', '#86532c', '#b98048', '#dfae6e')
R_LEATHER_DK = ramp('#1d1411', '#392520', '#58392a', '#7c543b', '#9f714e')
R_CLOTH = ramp('#918771', '#c4b89d', '#ece1c5', '#fbf3df', '#fffbf2')
R_FUR = ramp('#9d9075', '#cfc1a1', '#f1e5c9', '#fef8e7', '#ffffff')
R_TROUSER = ramp('#141822', '#232a39', '#354153', '#4b5a71', '#64758f')
R_SKIN = ramp('#96573f', '#c68465', '#eab08a', '#fbd5ae', '#ffe9d0')
R_HAIR = ramp('#3b1e18', '#653220', '#8d472c', '#b0623d', '#d28457')
R_WOOD = ramp('#2e1c11', '#52301a', '#845026', '#b3743a', '#d99a58')
R_GOLD = ramp('#77551e', '#b0842d', '#e5bd60', '#ffe592', '#fff8d8')
R_STEEL = ramp('#333e52', '#647386', '#a3b0bf', '#e7eff7', '#ffffff')
R_FEATHER = ramp('#521820', '#8b2a2e', '#c4433f', '#ea6f5f', '#ff9c85')
R_STRING = ramp('#8d8672', '#bcb59e', '#ece4cd', '#fdf8ea', '#ffffff')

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


def mul(a, s):
    return (a[0] * s, a[1] * s)


def vlen(a):
    return math.hypot(a[0], a[1])


def rot(v, deg):
    """Rotate a (forward, up) vector. Positive = forward lean (top goes to +f)."""
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    return (v[0] * c + v[1] * s, -v[0] * s + v[1] * c)


def pdir(angle_deg):
    """Unit (forward, up) vector: 0 = forward, 90 = straight up, -90 = down."""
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
    """key: 'fwd' (knee forward), 'back' (elbow furthest back), 'down' (elbow lowest)."""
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

HIP_H = 29.5
ANKLE_H = 5.5


def idle_cloak(sway=(0.0, 0.0), lift=0.0, wind=0.0):
    """Cloak polygon for a calm hanging cloak. wind > 0 lifts the hem backward."""
    pts = [
        (-2.0, 47.0), (-7.2, 45.6), (-11.6, 39.6), (-14.2, 31.0), (-15.2, 22.0),
        (-15.2, 13.6), (-12.6, 16.8), (-10.6, 12.8), (-8.2, 16.2), (-5.8, 13.4),
        (-4.0, 17.6), (-4.4, 24.0), (-5.0, 31.0), (-4.6, 38.0), (-3.6, 43.0),
    ]
    out = []
    for f, h in pts:
        t = max(0.0, min(1.0, (47.0 - h) / 33.0))
        out.append((f + sway[0] * t - wind * t * 6.0, h + sway[1] * t + lift * t + wind * t * 4.0))
    return out


def draw_cloak(c: Canvas, pts):
    m = pk.poly(GS(pts))
    c.part(m, R_CLOAK2, base=2, hi=1, sh=1, deep=1)
    # fold strokes following the drape
    f1 = (lerp(pts[1], pts[8], 0.20), lerp(pts[2], pts[7], 0.86))
    f2 = (lerp(pts[1], pts[8], 0.62), lerp(pts[3], pts[9], 0.90))
    for a, b in (f1, f2):
        m2 = pk._raster_line(G(*a), G(*b), 1.0) & m
        c.rgb[m2] = R_CLOAK2['cols'][1]


def draw_quiver(c: Canvas, B, arrow_lag=0.0, lean=0.0):
    """Quiver on the back with three arrows. B(fx, fy) maps body coords to (f, h)."""
    bot = B(-7.2, 3.4)
    top = B(-9.6, 17.6)
    # arrows: shafts + fletching behind the quiver body
    ends = []
    for dx, dy in ((-5.2, 7.4), (-2.8, 8.8), (-0.4, 8.0)):
        tip = add(top, rot((dx + arrow_lag, dy), lean))
        ends.append(add(tip, rot((0.0, 0.0), lean)))
    for tip in ends:
        base = add(tip, rot((1.9, -6.4), lean))
        shaft = capsule(G(*base), G(*tip), 0.7, 0.7)
        c.part(shaft, R_WOOD, base=4, hi=0, sh=0, flip_light=True)
        for side in (-1, 1):
            dx = 1.45 * side
            fpoly = round_poly(GS([
                (tip[0] + dx * 0.25, tip[1] - 0.6),
                (tip[0] + dx * 1.2 - 0.4, tip[1] - 3.0),
                (tip[0] + dx * 1.55 - 0.7, tip[1] - 5.2),
                (tip[0] + dx * 0.6 - 0.9, tip[1] - 3.6),
            ]), 0.0)
            c.part(fpoly & ~shaft, R_FEATHER, base=2, hi=1, sh=1)
        nock = capsule(G(*tip), G(tip[0] - 0.3, tip[1] + 1.1), 0.85, 0.65)
        c.part(nock, R_CLOTH, base=2, hi=1, sh=1)
    body = capsule(G(*bot), G(*top), 2.7, 3.1)
    c.part(body, R_LEATHER_DK, base=2, hi=1, sh=1, deep=1)
    band_c = lerp(top, bot, 0.15)
    band = capsule(G(*lerp(band_c, bot, -0.06)), G(*lerp(band_c, bot, 0.06)), 2.9, 2.9) & body
    c.part(band, R_GOLD, base=1, hi=1, sh=1)
    band2 = capsule(G(*lerp(top, bot, 0.60)), G(*lerp(top, bot, 0.68)), 3.0, 3.0) & body
    c.rgb[band2] = R_LEATHER_DK['cols'][1]


def draw_leg(c: Canvas, hip, ankle, foot_pitch, far=False, hip_dx=0.0, knee=None):
    """hip / ankle in absolute (f, h). foot_pitch in degrees, + = toe up."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, 12.9, 12.3, 'fwd')
    tr = R_TROUSER
    lb = 1 if far else 2
    # thigh + knee
    c.part(capsule(G(*hj), G(*knee), 4.2, 3.6), tr, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*knee), 3.5, 3.5), tr, base=lb, hi=1, sh=1)
    # trouser shin down to the boot top
    boot_top = lerp(knee, ankle, 0.34)
    c.part(capsule(G(*knee), G(*boot_top), 3.6, 3.4), tr, base=lb, hi=1, sh=1)
    # boot shaft
    c.part(capsule(G(*boot_top), G(*ankle), 3.4, 3.0), R_LEATHER, base=lb, hi=1, sh=1)
    # fur cuff across the boot top
    cuff = ellipse(*G(*boot_top), 4.3, 2.3)
    c.part(cuff, R_FUR, base=lb, hi=1, sh=1)
    for dx in (-2.4, 0.4, 2.6):
        c.fill(ellipse(*G(boot_top[0] + dx, boot_top[1] + 2.0), 0.95, 0.85), R_FUR['cols'][2])
    # foot pitched around the ankle
    pitch = math.radians(foot_pitch)

    def fpt(df, dh):
        # positive pitch = toe up
        x = df * math.cos(pitch) - dh * math.sin(pitch)
        y = df * math.sin(pitch) + dh * math.cos(pitch)
        return (ankle[0] + x, ankle[1] + y)

    heel = fpt(-2.3, -1.75)
    toe = fpt(5.0, -1.85)
    foot = capsule(G(*heel), G(*toe), 2.4, 2.1)
    c.part(foot, R_LEATHER, base=lb, hi=1, sh=1)
    sole = capsule(G(*fpt(-2.8, -3.1)), G(*fpt(5.6, -3.2)), 1.05, 0.95)
    c.fill(sole, R_LEATHER_DK['cols'][0])
    cap = ellipse(*G(*fpt(4.3, -0.8)), 1.25, 0.95)
    c.put(cap, R_LEATHER['cols'][4] if not far else R_LEATHER['cols'][3])
    # ankle strap glint
    c.put(ellipse(*G(ankle[0] + 0.3, ankle[1] - 0.2), 1.0, 0.8), R_GOLD['cols'][1])


def draw_torso(c: Canvas, hip, lean, tone=0):
    """Torso, vest, cream tunic front, strap, belt. Returns body transform B."""
    def B(fx, fy):
        r = rot((fx, fy), lean)
        return (hip[0] + r[0], hip[1] + r[1])

    body = pk.poly(GS([
        B(-4.8, -1.5), B(-6.2, 5.5), B(-6.2, 12.0), B(-4.6, 17.0), B(-2.2, 19.0),
        B(2.2, 19.0), B(5.0, 17.0), B(6.4, 12.0), B(6.0, 5.0), B(4.6, -1.5),
    ]))
    c.part(body, R_LEATHER, base=2 - tone, hi=1, sh=1, deep=1)
    # cream tunic panel on the front of the chest
    tunic = pk.poly(GS([
        B(1.0, 18.6), B(4.2, 16.6), B(5.5, 12.6), B(4.8, 8.6), B(1.3, 8.8), B(0.3, 13.0),
    ]))
    c.part(tunic, R_CLOTH, base=2 - tone, hi=1, sh=1)
    fold = pk._raster_line(G(*B(2.6, 15.4)), G(*B(3.3, 9.6)), 1.0) & tunic
    c.rgb[fold] = R_CLOTH['cols'][1]
    col = pk.poly(GS([B(1.4, 18.8), B(3.9, 17.4), B(3.3, 15.6), B(1.1, 16.8)]))
    c.rgb[col & tunic] = R_CLOTH['cols'][0]
    # quiver strap across the chest
    strap = capsule(G(*B(4.0, 17.4)), G(*B(-4.6, 3.2)), 1.15, 1.15)
    c.part(strap & body, R_LEATHER_DK, base=2 - tone, hi=1, sh=1)
    # belt + brass buckle + hip pouch
    belt = pk.poly(GS([B(-5.4, -2.8), B(5.4, -1.0), B(5.2, 1.8), B(-5.2, 0.4)]))
    c.part(belt, R_LEATHER_DK, base=2 - tone, hi=1, sh=1)
    buckle = pk.poly(GS([B(0.9, -1.8), B(3.5, -1.4), B(3.3, 1.0), B(0.7, 0.6)]))
    c.part(buckle, R_GOLD, base=2, hi=1, sh=1)
    c.fill(pk.poly(GS([B(1.7, -0.4), B(2.6, -0.3), B(2.5, 0.5), B(1.6, 0.4)])), R_GOLD['cols'][0])
    pouch = pk.poly(GS([B(-5.2, 2.0), B(-2.2, 2.2), B(-2.4, -1.8), B(-5.0, -2.0)]))
    c.part(pouch, R_LEATHER, base=1 + (1 - tone), hi=1, sh=1)
    return B


def draw_mantle(c: Canvas, B):
    """Cream cloth mantle/scarf over the shoulders."""
    m = pk.poly(GS([
        B(-6.2, 18.4), B(-3.0, 20.4), B(0.8, 19.4), B(4.4, 18.0), B(6.0, 16.0),
        B(4.8, 14.4), B(1.2, 15.8), B(-2.4, 16.6), B(-5.8, 15.2),
    ]))
    c.part(m, R_CLOTH, base=2, hi=1, sh=1)
    fold = pk._raster_line(G(*B(1.8, 17.4)), G(*B(2.6, 14.8)), 1.0) & m
    c.rgb[fold] = R_CLOTH['cols'][1]
    fold2 = pk._raster_line(G(*B(-3.4, 18.8)), G(*B(-3.0, 15.9)), 1.0) & m
    c.rgb[fold2] = R_CLOTH['cols'][1]


def draw_head(c: Canvas, B, head_tilt=0.0, look=0.0, bob=(0.0, 0.0)):
    """Hooded head. head_tilt: + = look up. look: vertical eye shift. B = body transform."""
    centre = B(1.0 + bob[0], 24.0 + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    # cowl / neck under the hood
    c.part(capsule(G(*B(0.8, 17.0)), G(*H(0.8, -4.0)), 3.0, 3.1), R_CLOAK_DK_NECK, base=2, hi=1, sh=1)

    # 1. face (drawn first; the hood shell overlaps its brow and near side)
    face = ellipse(*G(*H(2.6, -0.4)), 4.0, 4.9)
    c.part(face, R_SKIN, base=2, hi=1, sh=1)
    jaw = ellipse(*G(*H(3.6, -3.9)), 2.2, 1.1) & face
    c.put(jaw, R_SKIN['cols'][1])

    # 2. eye + brow + mouth hints
    ey = -0.4 + look
    eye = ellipse(*G(*H(4.55, ey)), 1.0, 1.5) & face
    c.fill(eye, hexc('#1b1622'))
    c.fill(pk.poly(HP([(4.2, ey + 0.35), (4.75, ey + 0.35), (4.75, ey + 0.9), (4.2, ey + 0.9)])) & face, hexc('#fff4e4'))
    brow = capsule(G(*H(3.2, ey + 2.0)), G(*H(5.8, ey + 2.2)), 0.5, 0.5) & face
    c.fill(brow, R_HAIR['cols'][0])
    c.put(capsule(G(*H(4.6, ey - 2.9)), G(*H(5.8, ey - 2.8)), 0.45, 0.45) & face, R_SKIN['cols'][0])
    c.put(pk.poly(HP([(6.2, ey - 1.0), (6.9, ey - 1.0), (6.9, ey - 2.2), (6.2, ey - 2.2)])) & face, R_SKIN['cols'][1])

    # 3. hair lock framing the face under the hood rim
    lock = round_poly(HP([
        (1.3, -3.6), (2.4, -3.7), (2.9, -1.6), (2.3, 0.7), (1.5, 1.9), (1.0, 0.4), (0.9, -1.6),
    ]), 0.0) & face
    c.part(lock, R_HAIR, base=2, hi=1, sh=1)

    # 4. hood shell: back mass, peak, brow, rim curving down the near cheek
    hood = round_poly(HP([
        (-8.2, -8.8), (-10.0, -3.4), (-10.0, 1.8), (-8.6, 5.6), (-6.0, 8.4),
        (-4.6, 9.6), (-3.6, 8.8), (-1.4, 8.4), (1.6, 7.6), (4.4, 6.2),
        (6.6, 4.2), (7.2, 2.6), (6.2, 2.1), (3.6, 2.8), (0.6, 2.6),
        (-1.5, 1.4), (-3.2, -0.8), (-4.6, -3.4), (-5.8, -6.2), (-6.8, -8.8),
    ]), 0.22)
    c.part(hood, R_CLOAK, base=2, hi=1, sh=1, deep=1)
    hf = pk._raster_line(G(*H(-3.8, 8.6)), G(*H(-6.4, 0.0)), 1.0) & hood
    c.rgb[hf] = R_CLOAK['cols'][1]
    hf2 = pk._raster_line(G(*H(-1.0, 8.0)), G(*H(-3.4, 1.0)), 1.0) & hood
    c.rgb[hf2] = R_CLOAK['cols'][1]
    # rim edge light along the brow
    rimhl = capsule(G(*H(6.2, 3.9)), G(*H(3.0, 5.4)), 0.5, 0.5) & hood
    c.fill(rimhl, R_CLOAK['cols'][3])
    # peak highlight
    c.fill(ellipse(*G(*H(-4.4, 8.9)), 0.9, 0.8) & hood, R_CLOAK['cols'][3])


R_CLOAK_DK_NECK = ramp('#102620', '#1c4433', '#2f6b3f', '#4c9249', '#79b95e')


def draw_arm(c: Canvas, shoulder, target, far=False, hand=True, elbow_pref='down'):
    """Shoulder and target (hand) in absolute (f, h). Returns the hand point."""
    elbow = ik_pick(shoulder, target, 9.4, 8.9, elbow_pref)
    sleeve = R_CLOAK_FAR if far else R_CLOAK
    c.part(ellipse(*G(*shoulder), 3.1, 3.1), sleeve, base=2, hi=1, sh=1, deep=1)
    c.part(capsule(G(*shoulder), G(*elbow), 3.0, 2.7), sleeve, base=2, hi=1, sh=1)
    c.part(ellipse(*G(*elbow), 2.6, 2.6), sleeve, base=2, hi=1, sh=1)
    wrist = lerp(elbow, target, 0.86)
    c.part(capsule(G(*elbow), G(*wrist), 2.8, 2.5), R_LEATHER, base=1 if far else 2, hi=1, sh=1)
    for t in (0.42, 0.72):
        s = lerp(elbow, wrist, t)
        c.fill(ellipse(*G(*s), 0.9, 0.9), R_GOLD['cols'][2])
    if hand:
        c.part(ellipse(*G(*target), 2.6, 2.5), R_LEATHER_DK, base=2 if not far else 1, hi=1, sh=1)
        c.put(ellipse(*G(target[0] + 0.9, target[1] + 0.9), 0.9, 0.8), R_LEATHER['cols'][2])
    return target


# ---------------------------------------------------------------------------
# Bow: (u, frac, radius) control points along one limb, u in px forward
# ---------------------------------------------------------------------------

BOW_HALF = 18.5
BOW_CTRL = [(0.0, 0.0, 2.35), (1.7, 0.26, 2.15), (3.0, 0.50, 1.9), (2.4, 0.74, 1.55),
            (0.6, 0.92, 1.3), (-1.8, 1.0, 1.1)]


def bow_frame(grip, aim_deg):
    """u = arrow direction, v = bow 'up' limb direction (perpendicular).
    In (f, h) space: aim 0 deg = forward, 90 = up."""
    u = pdir(aim_deg)
    v = (-u[1], u[0])
    return u, v


def draw_bow(c: Canvas, grip, aim_deg, pull, show_arrow=True, arrow_len=27.0, slack=4.0, string=True, string_col=None):
    u, v = bow_frame(grip, aim_deg)

    def P(uu, vv):
        return (grip[0] + u[0] * uu + v[0] * vv, grip[1] + u[1] * uu + v[1] * vv)

    limbs = []
    for sgn in (1, -1):
        limbs.append([(uu, sgn * frac * BOW_HALF, rr) for uu, frac, rr in BOW_CTRL])

    tip_a = P(*limbs[0][-1][:2])
    tip_b = P(*limbs[1][-1][:2])
    nock_pull = max(pull, slack)
    nock = P(-nock_pull, 0.0)
    s1 = pk._raster_line(G(*tip_a), G(*nock), 1.0)
    s2 = pk._raster_line(G(*tip_b), G(*nock), 1.0)
    string_m = s1 | s2
    scol = string_col if string_col is not None else R_STRING['cols'][1]
    if string:
        c.fill(string_m, scol)

    if show_arrow:
        tail = nock
        head = P(-nock_pull + arrow_len, 0.0)
        shaft = capsule(G(*tail), G(*head), 0.85, 0.85)
        c.part(shaft, R_WOOD, base=4, hi=0, sh=0)
        ah = P(-nock_pull + arrow_len - 1.0, 0.0)
        tip2 = P(-nock_pull + arrow_len + 3.4, 0.0)
        c.part(capsule(G(*ah), G(*tip2), 1.55, 0.65), R_STEEL, base=2, hi=1, sh=1)
        for sgn in (1, -1):
            f = round_poly(GS([
                P(-nock_pull + 1.3, sgn * 0.5),
                P(-nock_pull + 4.2, sgn * 2.5),
                P(-nock_pull + 7.4, sgn * 2.3),
                P(-nock_pull + 5.2, sgn * 0.7),
            ]), 0.0)
            c.part(f, R_FEATHER, base=2, hi=1, sh=1)
        band = capsule(G(*P(-nock_pull + 3.4, 0.0)), G(*P(-nock_pull + 5.2, 0.0)), 1.4, 1.4)
        c.part(band, R_CLOTH, base=2, hi=1, sh=1)

    for pts in limbs:
        for i in range(len(pts) - 1):
            a = P(pts[i][0], pts[i][1])
            b = P(pts[i + 1][0], pts[i + 1][1])
            r0, r1 = pts[i][2], pts[i + 1][2]
            if i >= len(pts) - 2:
                c.part(capsule(G(*a), G(*b), r0 + 0.1, r1 + 0.1), R_GOLD, base=2, hi=1, sh=1)
            else:
                c.part(capsule(G(*a), G(*b), r0, r1), R_WOOD, base=2, hi=1, sh=1, deep=1)
    grip_m = capsule(G(*P(-1.1, 0.0)), G(*P(1.4, 0.0)), 2.35, 2.35)
    c.part(grip_m, R_LEATHER_DK, base=2, hi=1, sh=1)
    if string:
        c.put(string_m, scol)
    return nock


def draw_near_hand(c: Canvas, grip):
    c.part(ellipse(*G(grip[0] + 0.4, grip[1] - 0.4), 2.8, 2.7), R_LEATHER_DK, base=2, hi=1, sh=1)
    c.put(ellipse(*G(grip[0] + 1.4, grip[1] + 0.6), 1.0, 0.9), R_LEATHER['cols'][2])


# ---------------------------------------------------------------------------
# Frame assembly for upright poses
# ---------------------------------------------------------------------------

def build_upright(pose: dict) -> Canvas:
    c = Canvas()
    hip = pose.get('hip', (0.0, HIP_H))
    lean = pose.get('lean', 0.0)
    B = lambda fx, fy: add(hip, rot((fx, fy), lean))

    # 1. cloak (follows the shoulder anchor; pools on the ground when the body drops low)
    cloak_pts = pose.get('cloak')
    if cloak_pts is None:
        cloak_pts = idle_cloak(pose.get('cloak_sway', (0.0, 0.0)), pose.get('cloak_lift', 0.0), pose.get('cloak_wind', 0.0))
        an = B(-2.4, 17.4)
        d = (max(-10.0, min(6.0, an[0] - (-2.0))), an[1] - 47.0)
        cloak_pts = [(f + d[0], max(1.5, h + d[1])) for f, h in cloak_pts]
    if cloak_pts:
        draw_cloak(c, cloak_pts)

    # 2. quiver
    if pose.get('quiver', True):
        draw_quiver(c, B, pose.get('quiver_lag', 0.0), lean)

    # 3. legs (back leg first)
    draw_leg(c, hip, pose.get('back_ankle', (-5.6, ANKLE_H)), pose.get('back_pitch', 0.0), far=True, hip_dx=-1.7)
    draw_leg(c, hip, pose.get('front_ankle', (5.4, ANKLE_H)), pose.get('front_pitch', 0.0), far=False, hip_dx=1.5)

    # 4. torso + mantle
    Bt = draw_torso(c, hip, lean)
    draw_mantle(c, Bt)

    # 5. far (draw) arm
    far_sh = B(-1.2, 17.0)
    dh_mode = pose.get('draw_hand', 'rest')
    grip = pose.get('grip', (13.6, 32.0))
    aim = pose.get('aim', 8.0)
    pull = pose.get('pull', 4.0)
    u, v = bow_frame(grip, aim)
    nock = (grip[0] - u[0] * max(pull, 4.0), grip[1] - u[1] * max(pull, 4.0))
    if dh_mode == 'string':
        draw_target = nock
    elif isinstance(dh_mode, tuple):
        draw_target = dh_mode
    else:
        draw_target = B(1.8, 7.5)
    far_elbow = pose.get('far_elbow', 'back' if dh_mode == 'string' else 'down')
    if not pose.get('draw_hand_back', False):
        draw_arm(c, far_sh, draw_target, far=True, elbow_pref=far_elbow)

    # 6. head
    draw_head(c, Bt, pose.get('head_tilt', 0.0), pose.get('look', 0.0), pose.get('head_bob', (0.0, 0.0)))

    # 7. near (bow) arm
    near_sh = B(3.2, 16.6)
    if pose.get('bow_arm', True) and pose.get('bow', True):
        draw_arm(c, near_sh, grip, far=False, hand=False)
    # 8. bow + near hand
    if pose.get('bow', True):
        draw_bow(c, grip, aim, pull, pose.get('show_arrow', False), pose.get('arrow_len', 27.0))
        draw_near_hand(c, grip)
    else:
        draw_arm(c, near_sh, pose.get('near_hand', grip), far=False, hand=True)

    if pose.get('redraw_far_hand', False):
        draw_arm(c, far_sh, draw_target, far=True, elbow_pref=far_elbow)

    if pose.get('flask') is not None:
        fl = pose['flask']
        draw_flask(c, (fl[0], fl[1]), fl[2])
        c.part(ellipse(*G(fl[0] + 0.5, fl[1] - 0.6), 2.5, 2.4), R_LEATHER_DK, base=2, hi=1, sh=1)
        c.put(ellipse(*G(fl[0] + 1.4, fl[1] - 1.2), 0.9, 0.8), R_LEATHER['cols'][2])

    c.outline(OUTLINE)
    return c


def draw_flask(c: Canvas, pos, tilt=0.0, glove=True):
    """Small red healing flask. pos = centre of the bottle in (f, h); tilt in degrees (0 upright)."""
    def P(df, dh):
        r = rot((df, dh), -tilt)
        return (pos[0] + r[0], pos[1] + r[1])

    body = round_poly(GS([P(-2.7, -3.2), P(2.7, -3.2), P(3.2, -0.7), P(2.5, 2.5), P(-2.5, 2.5), P(-3.2, -0.7)]), 0.3)
    c.part(body, R_FLASK, base=2, hi=1, sh=1, deep=1)
    neck = pk.poly(GS([P(-1.2, 2.3), P(1.2, 2.3), P(1.1, 4.0), P(-1.1, 4.0)]))
    c.part(neck, R_FLASK, base=2, hi=1, sh=1)
    cork = pk.poly(GS([P(-1.4, 3.8), P(1.4, 3.8), P(1.2, 5.3), P(-1.2, 5.3)]))
    c.part(cork, R_WOOD, base=3, hi=1, sh=1)
    band = pk.poly(GS([P(-2.6, 0.0), P(2.6, 0.0), P(2.6, 1.1), P(-2.6, 1.1)])) & body
    c.part(band, R_CLOTH, base=2, hi=1, sh=1)
    glint = pk.poly(GS([P(-1.9, -2.3), P(-0.9, -2.3), P(-0.9, -0.9), P(-1.9, -0.9)])) & body
    c.fill(glint, R_FLASK['cols'][4])


R_FLASK = ramp('#5f1c22', '#a83038', '#e2575a', '#ff8f7f', '#ffd2c2')


def build_lying(breath=0.0, flutter=0.0, eye_open=False) -> Canvas:
    """Archer lying on the floor (downed state). Head to the right, face up."""
    c = Canvas()

    # 1. cloak spread on the ground (visible as a green backdrop above the body)
    cl = [
        (-35.0, 4.2 + flutter * 0.3), (-31.0, 8.6 + flutter), (-25.0, 6.0), (-18.0, 9.2 + flutter * 0.6),
        (-11.0, 6.6), (-4.0, 9.2), (3.0, 7.6), (9.5, 9.8 + flutter * 0.3), (17.0, 8.6), (25.0, 4.6),
        (23.0, 1.4), (-35.0, 1.4),
    ]
    cm = pk.poly(GS(cl))
    c.part(cm, R_CLOAK2, base=2, hi=1, sh=1, deep=1)
    for a, b in (((-27, 7.2), (-14, 3.4)), ((-15, 7.6), (-1, 3.6)), ((-2, 7.4), (8, 3.8))):
        m2 = pk._raster_line(G(*a), G(*b), 1.0) & cm
        c.rgb[m2] = R_CLOAK2['cols'][1]

    # 2. quiver arrows poking out behind the shoulder
    for tip in ((1.0, 13.4), (-0.8, 14.8), (-3.2, 14.0)):
        base_p = (tip[0] + 5.2, tip[1] - 2.2)
        shaft = capsule(G(*base_p), G(*tip), 0.7, 0.7)
        c.part(shaft, R_WOOD, base=4, hi=0, sh=0)
        for side in (-1, 1):
            fpoly = round_poly(GS([
                (tip[0] + 0.5, tip[1] + 0.3 * side),
                (tip[0] + 3.1, tip[1] + 1.7 * side - 0.4),
                (tip[0] + 5.4, tip[1] + 2.3 * side - 0.9),
                (tip[0] + 3.6, tip[1] + 0.8 * side - 0.6),
            ]), 0.0)
            c.part(fpoly & ~shaft, R_FEATHER, base=2, hi=1, sh=1)

    # 3. legs (far leg straight, near leg bent over it)
    draw_leg(c, (-4.5, 9.2), (-26.0, 6.4), 96.0, far=True, knee=(-15.0, 10.2))
    draw_leg(c, (-4.0, 7.8), (-21.5, 5.6), 102.0, far=False, knee=(-13.0, 11.0))

    # 4. torso lying on the back (face up)
    hip = (-4.5, 7.8 + breath * 0.3)
    lean = 84.0
    Bt = draw_torso(c, hip, lean)

    # 5. far arm: only the glove and bracer tip show beyond the head
    far_sh = Bt(-1.2, 17.0)
    wrist = (26.5, 5.2 + breath * 0.3)
    c.part(capsule(G(*far_sh), G(*wrist), 2.7, 2.4), R_LEATHER, base=1, hi=1, sh=1)
    c.part(ellipse(*G(wrist[0] + 2.2, wrist[1]), 2.5, 2.4), R_LEATHER_DK, base=1, hi=1, sh=1)

    # 6. head resting on the ground
    draw_head_lying(c, Bt, breath, eye_open)

    # 7. near arm resting across the belly
    near_sh = Bt(3.0, 16.4)
    draw_arm(c, near_sh, (3.0, 11.2 + breath * 0.8), far=False, hand=True, elbow_pref='up')

    c.outline(OUTLINE)
    return c


def draw_head_lying(c: Canvas, B, breath=0.0, eye_open=False):
    """Head lying face-up: uses the standing head geometry rotated so the face points up."""
    centre = B(1.0, 24.0 + breath * 0.4)
    head_tilt = -72.0

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    face = ellipse(*G(*H(2.6, -0.4)), 4.0, 4.9)
    c.part(face, R_SKIN, base=2, hi=1, sh=1)
    lock = round_poly(HP([
        (1.3, -3.6), (2.4, -3.7), (2.9, -1.6), (2.3, 0.7), (1.5, 1.9), (1.0, 0.4), (0.9, -1.6),
    ]), 0.0) & face
    c.part(lock, R_HAIR, base=2, hi=1, sh=1)
    ey = -0.4
    if eye_open:
        eye = ellipse(*G(*H(4.55, ey)), 1.0, 1.4) & face
        c.fill(eye, hexc('#1b1622'))
    else:
        lid = capsule(G(*H(3.7, ey - 0.2)), G(*H(5.5, ey - 0.2)), 0.4, 0.4) & face
        c.fill(lid, hexc('#2a1a1e'))
    c.put(capsule(G(*H(4.6, ey - 2.9)), G(*H(5.8, ey - 2.8)), 0.45, 0.45) & face, R_SKIN['cols'][0])
    hood = round_poly(HP([
        (-8.2, -8.8), (-10.0, -3.4), (-10.0, 1.8), (-8.6, 5.6), (-6.0, 8.4),
        (-4.6, 9.6), (-3.6, 8.8), (-1.4, 8.4), (1.6, 7.6), (4.4, 6.2),
        (6.6, 4.2), (7.2, 2.6), (6.2, 2.1), (3.6, 2.8), (0.6, 2.6),
        (-1.5, 1.4), (-3.2, -0.8), (-4.6, -3.4), (-5.8, -6.2), (-6.8, -8.8),
    ]), 0.22)
    c.part(hood, R_CLOAK, base=2, hi=1, sh=1, deep=1)
    hf = pk._raster_line(G(*H(-3.8, 8.6)), G(*H(-6.4, 0.0)), 1.0) & hood
    c.rgb[hf] = R_CLOAK['cols'][1]
    hf2 = pk._raster_line(G(*H(-1.0, 8.0)), G(*H(-3.4, 1.0)), 1.0) & hood
    c.rgb[hf2] = R_CLOAK['cols'][1]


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
        # ground line
        gy = y + (OY + 1) * zoom
        out.paste((60, 86, 120, 255), (x + 4, gy, x + cw - 4, gy + 1))
    return out


if __name__ == '__main__':
    out_dir = Path(__file__).resolve().parent / '_preview'
    out_dir.mkdir(exist_ok=True)
    poses = {
        'idle0': {},
        'aim_level': dict(grip=(16.0, 46.5), aim=0.0, pull=11.0, draw_hand='string', lean=4.0, show_arrow=True,
                          front_ankle=(6.2, ANKLE_H), back_ankle=(-5.4, ANKLE_H), head_tilt=4.0),
        'aim_up': dict(grip=(15.5, 51.5), aim=58.0, pull=10.0, draw_hand='string', lean=-5.0, head_tilt=18.0,
                       show_arrow=True, arrow_len=24.0, front_ankle=(5.0, ANKLE_H), back_ankle=(-5.8, ANKLE_H)),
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
