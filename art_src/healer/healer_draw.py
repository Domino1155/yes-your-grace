"""Realmbreakers — Healer hero pixel-art frame builder (hooded light caster, Hero 4).

Style: modern detailed pixel art (Metal Slug energy), 1x logical pixel grid,
96x96 frame cell, 64 px visible height, feet anchor (48, 88).
Authored facing right; left-facing frames are mirrored copies.

Look (docs/ART_DIRECTION.md): open ivory hood with teal lining, flowing ivory
robe with a mint-teal stole and teal / gold hem bands, teal mantle collar,
gold circlet with a teal gem, tall wooden staff with a gold cradle, a glowing
mint orb and a tilted halo ring. Accent `#7fe0c4`.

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

R_ROBE = ramp('#8f8168', '#bfb193', '#eadfc4', '#f8f2e0', '#ffffff')
R_ROBE_DK = ramp('#6f6552', '#9c9078', '#c2b699', '#dbd0b4', '#efe6cc')
R_TEAL = ramp('#1d4f4a', '#33907f', '#54bda5', '#7fe0c4', '#d4fbf1')
R_TEAL_DK = ramp('#173c3a', '#25655a', '#3f9a86', '#62c7b0', '#a2ebdc')
R_GOLD = ramp('#6b4d1b', '#a17a32', '#d7b56d', '#f7e0a2', '#fff6da')
R_SKIN = ramp('#96573f', '#c68465', '#eab08a', '#fbd5ae', '#ffe9d0')
R_HAIR = ramp('#3a1f1a', '#5e3325', '#8a5236', '#b47a52', '#d6a377')
R_ORB = ramp('#2a8f84', '#4fc4af', '#7fe0c4', '#c9faee', '#ffffff')
R_WOOD = ramp('#3a2416', '#5e3d22', '#8a5f36', '#b4854f', '#d9ad72')
R_LEG = ramp('#161c24', '#232d38', '#32414f', '#465a6b', '#5f7586')
R_SANDAL = ramp('#2c1a13', '#59351f', '#86532c', '#b98048', '#dfae6e')
R_FLASK = ramp('#5f1c22', '#a83038', '#e2575a', '#ff8f7f', '#ffd2c2')

# ---------------------------------------------------------------------------
# Geometry helpers: (forward, height) -> frame pixel coordinates
# ---------------------------------------------------------------------------

OX, OY = 48, 88
HIP_H = 30.0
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
    """Legging leg + leather sandal. pitch + = toe up."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, 13.0, 12.5, 'fwd')
    leg = R_LEG
    lb = 1 if far else 2
    c.part(capsule(G(*hj), G(*knee), 3.5, 3.0), leg, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*knee), 3.0, 2.8), leg, base=lb, hi=1, sh=1)
    c.part(capsule(G(*knee), G(*ankle), 3.0, 2.4), leg, base=lb, hi=1, sh=1)
    pitch = math.radians(foot_pitch)

    def fpt(df, dh):
        x = df * math.cos(pitch) - dh * math.sin(pitch)
        y = df * math.sin(pitch) + dh * math.cos(pitch)
        return (ankle[0] + x, ankle[1] + y)

    heel = fpt(-2.5, -1.6)
    toe = fpt(5.2, -1.7)
    c.part(capsule(G(*heel), G(*toe), 2.2, 1.9), R_SANDAL, base=lb, hi=1, sh=1)
    sole = capsule(G(*fpt(-2.8, -2.8)), G(*fpt(5.4, -2.9)), 0.9, 0.8)
    c.fill(sole, R_SANDAL['cols'][0])
    # sandal strap + toe highlight
    c.put(ellipse(*G(ankle[0] + 0.2, ankle[1] + 0.2), 1.3, 0.8), R_SANDAL['cols'][3 if not far else 2])
    c.put(ellipse(*G(*fpt(4.4, -0.8)), 1.1, 0.8), R_SANDAL['cols'][4 if not far else 2])


ROBE_BASE = [(6.2, 1.0), (6.6, -5.0), (7.9, -12.0), (9.2, -20.0), (10.7, -26.2),
             (7.0, -27.8), (3.2, -26.8), (-0.6, -28.4), (-4.4, -26.8), (-8.4, -28.0), (-11.3, -26.4),
             (-10.3, -21.0), (-8.6, -13.0), (-7.2, -6.0), (-6.2, 0.8)]
HEM_IDX = (4, 5, 6, 7, 8, 9, 10)


def draw_robe(c: Canvas, hip, sway=(0.0, 0.0), lift=0.0, wind=0.0, flare=0.0, tone=0):
    """Flowing ivory skirt with fold lines, teal stole, teal hem band and gold trim."""

    eff_lift = max(lift, 29.8 - hip[1] - sway[1])  # ground clamp: hem valleys stay at h >= 1.4

    def T(f, dh):
        t = max(0.0, min(1.0, -dh / 28.0))
        return (hip[0] + f + sway[0] * t - wind * t * 3.8 + math.copysign(flare * t, f), hip[1] + dh + sway[1] * t + eff_lift * t)

    pts = [T(f, dh) for f, dh in ROBE_BASE]
    m = pk.poly(GS(pts))
    c.part(m, R_ROBE, base=2 - tone, hi=1, sh=1, deep=1)
    # fold lines (shadow + light)
    for a, b, col in (((1.2, -2.0), (3.0, -26.6), 1), ((-3.2, -1.2), (-4.2, -26.6), 1),
                      ((4.0, -1.6), (6.6, -27.4), 3), ((-2.4, -2.0), (-7.9, -27.8), 3)):
        ln = pk._raster_line(G(*T(*a)), G(*T(*b)), 1.0) & m
        c.rgb[ln] = R_ROBE['cols'][col]
    # front teal stole continuing the chest stole down to the hem
    stole = pk.poly(GS([T(1.6, -0.8), T(4.2, -0.8), T(4.9, -27.2), T(2.0, -26.6)])) & m
    c.part(stole, R_TEAL, base=2 - tone, hi=1, sh=1)
    c.put(pk._raster_line(G(*T(1.75, -1.4)), G(*T(2.25, -26.2)), 0.55) & stole, R_GOLD['cols'][2])
    c.put(pk._raster_line(G(*T(4.05, -1.4)), G(*T(4.78, -26.8)), 0.55) & stole, R_GOLD['cols'][2])
    for dh in (-8.0, -15.0, -22.0):
        cx, cy = G(*T(3.35, dh))
        c.fill(pk.poly([(cx, cy + 1.35), (cx + 1.35, cy), (cx, cy - 1.35), (cx - 1.35, cy)]) & stole, R_GOLD['cols'][3])
    # teal band + gold hem trim along the bottom edge
    hem = [pts[i] for i in HEM_IDX]
    band = pk.poly(GS(hem + [(f, h + 2.0) for f, h in reversed(hem)])) & m
    c.part(band, R_TEAL, base=2 - tone, hi=1, sh=1)
    trim = pk.poly(GS(hem + [(f, h + 0.85) for f, h in reversed(hem)])) & m
    c.part(trim, R_GOLD, base=2 - tone, hi=1, sh=1)
    return m


def draw_torso(c: Canvas, hip, lean, tone=0):
    """Ivory bodice, teal stole with gold edges and a rune, gold sash with gem and sash tail. Returns B."""
    def B(fx, fy):
        r = rot((fx, fy), lean)
        return (hip[0] + r[0], hip[1] + r[1])

    body = pk.poly(GS([
        B(-6.0, -1.0), B(-6.9, 5.0), B(-6.9, 12.0), B(-5.0, 17.6), B(-0.4, 20.4),
        B(4.4, 19.0), B(6.8, 14.0), B(7.3, 7.0), B(6.6, 1.0), B(5.0, -1.0),
    ]))
    c.part(body, R_ROBE, base=2 - tone, hi=1, sh=1, deep=1)
    # back third in shade
    backm = pk.poly(GS([B(-7.2, -1.0), B(-3.4, -1.0), B(-3.0, 20.4), B(-6.4, 18.0)])) & body
    c.put(backm, R_ROBE['cols'][1 - tone])
    # stole
    stole = pk.poly(GS([B(0.8, 20.6), B(3.8, 19.4), B(4.4, 8.0), B(4.2, -1.0), B(1.6, -1.0), B(1.4, 8.0)])) & body
    c.part(stole, R_TEAL, base=2 - tone, hi=1, sh=1)
    c.put(capsule(G(*B(0.9, 20.2)), G(*B(1.7, -0.6)), 0.5, 0.5) & stole, R_GOLD['cols'][2])
    c.put(capsule(G(*B(3.7, 19.2)), G(*B(4.3, -0.6)), 0.5, 0.5) & stole, R_GOLD['cols'][2])
    # diamond rune on the stole
    dc = B(2.9, 11.0)
    c.fill(pk.poly(GS([(dc[0], dc[1] + 2.0), (dc[0] + 1.55, dc[1]), (dc[0], dc[1] - 2.0), (dc[0] - 1.55, dc[1])])) & stole,
           R_GOLD['cols'][3])
    # gold sash at the waist
    belt = pk.poly(GS([B(-6.6, -1.8), B(6.6, -0.6), B(6.6, 2.4), B(-6.6, 1.4)]))
    c.part(belt, R_GOLD, base=2 - tone, hi=1, sh=1)
    # sash tail hanging at the front hip (teal with gold tip)
    tail = pk.poly(GS([B(1.6, 0.6), B(3.8, 0.8), B(4.2, -7.5), B(3.2, -9.2), B(2.0, -7.8), B(1.2, -6.0)]))
    c.part(tail, R_TEAL, base=2, hi=1, sh=1)
    tipm = pk.poly(GS([B(2.0, -6.6), B(4.0, -6.4), B(4.2, -7.5), B(3.2, -9.2), B(2.0, -7.8), B(1.2, -6.9)])) & tail
    c.part(tipm, R_GOLD, base=2, hi=1, sh=1)
    # teal gem buckle
    gc = B(4.0, 0.9)
    gem = ellipse(*G(*gc), 1.75, 1.75)
    c.part(gem, R_ORB, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(gc[0] - 0.5, gc[1] + 0.6), 0.6, 0.6) & gem, R_ORB['cols'][4])
    return B


def draw_mantle_back(c: Canvas, B, sway=(0.0, 0.0), lift=0.0):
    """Short cape drape behind the back, hanging from the shoulders."""
    pts_l = [(-4.2, 18.2), (-7.2, 17.0), (-8.8, 10.0), (-8.8, 3.0), (-7.8, -3.0), (-5.6, -0.6), (-3.2, 6.0)]
    out = []
    for fx, fy in pts_l:
        t = max(0.0, min(1.0, (17.0 - fy) / 20.0))
        p = B(fx, fy)
        out.append((p[0] + sway[0] * t - lift * t * 2.2, p[1] + sway[1] * t + lift * t * 1.6))
    m = pk.poly(GS(out))
    c.part(m, R_ROBE_DK, base=2, hi=0, sh=1)
    hem = [out[3], out[4], out[5]]
    band = pk.poly(GS(hem + [(f + 0.5, h + 2.0) for f, h in reversed(hem)])) & m
    c.part(band, R_TEAL_DK, base=2, hi=0, sh=1)
    trim = pk.poly(GS(hem + [(f + 0.5, h + 0.85) for f, h in reversed(hem)])) & m
    c.part(trim, R_GOLD, base=1, hi=1, sh=1)
    return out


def draw_mantle(c: Canvas, B, tone=0):
    """Ivory mantle yoke over the shoulders with teal band, gold hem trim and brooch."""
    yoke = round_poly(GS([
        B(-6.8, 17.2), B(-5.8, 20.8), B(-1.6, 22.8), B(3.2, 22.2), B(6.4, 19.4), B(7.8, 15.6),
        B(5.4, 13.0), B(1.0, 13.8), B(-3.8, 12.6),
    ]), 0.15)
    c.part(yoke, R_ROBE, base=3 - tone, hi=1, sh=1)
    # teal band along the lower part of the mantle
    top = round_poly(GS([B(-6.6, 15.4), B(7.2, 13.6), B(6.0, 16.0), B(2.4, 17.0), B(-1.8, 17.6), B(-6.0, 18.0)]), 0.0) & yoke
    c.part(top, R_TEAL, base=2 - tone, hi=1, sh=1)
    # gold hem trim along the lower edge
    hem = pk._raster_line(G(*B(7.7, 15.5)), G(*B(5.4, 13.1)), 1.05)
    hem |= pk._raster_line(G(*B(5.4, 13.1)), G(*B(1.0, 13.9)), 1.05)
    hem |= pk._raster_line(G(*B(1.0, 13.9)), G(*B(-3.8, 12.7)), 1.05)
    c.part(hem & yoke, R_GOLD, base=2 - tone, hi=1, sh=1)
    # shoulder fold highlight
    c.put(capsule(G(*B(-5.4, 19.4)), G(*B(-1.4, 21.6)), 0.55, 0.55) & yoke, R_ROBE['cols'][4])
    # brooch
    cc = B(4.9, 15.4)
    c.part(ellipse(*G(*cc), 1.9, 1.9), R_GOLD, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(cc[0] + 0.1, cc[1] + 0.1), 1.0, 1.0), R_TEAL['cols'][3])
    c.fill(ellipse(*G(cc[0] - 0.2, cc[1] + 0.4), 0.4, 0.4), R_TEAL['cols'][4])
    return yoke


def draw_head(c: Canvas, B, head_tilt=0.0, look=0.0, bob=(0.0, 0.0), eye_open=True, mouth_open=False,
              tone=0, glow=0.0):
    """Ivory hood with teal lining, warm face, auburn fringe, gold circlet with a teal gem."""
    centre = B(0.9 + bob[0], 24.0 + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    def HE(cx, cy, rx, ry, n=22):
        return pk.poly(GS([H(cx + math.cos(2 * math.pi * i / n) * rx, cy + math.sin(2 * math.pi * i / n) * ry)
                           for i in range(n)]))

    # hood shell (soft point leaning back)
    hood = round_poly(HP([
        (-6.2, -4.4), (-7.6, -0.8), (-7.0, 3.6), (-4.8, 6.9), (-1.4, 8.7), (2.2, 9.0),
        (5.2, 7.2), (6.7, 3.9), (6.5, -0.6), (4.9, -4.2), (1.0, -5.5),
    ]), 0.18)
    c.part(hood, R_ROBE, base=2 - tone, hi=1, sh=1, deep=1)
    # hood fold lines
    c.put(capsule(G(*H(-4.6, 7.4)), G(*H(-6.6, 1.0)), 0.55, 0.55) & hood, R_ROBE['cols'][3])
    c.put(capsule(G(*H(-5.4, 5.0)), G(*H(-7.1, 0.0)), 0.5, 0.5) & hood, R_ROBE['cols'][1])
    # teal lining rim visible around the back/top of the face opening
    opening = HE(3.3, -0.1, 4.3, 4.9)
    c.fill(opening & hood, R_TEAL['cols'][1])
    c.put(capsule(G(*H(-1.0, 4.6)), G(*H(-1.0, -4.4)), 0.7, 0.7) & opening & hood, R_TEAL['cols'][2])
    c.put(HE(3.3, 4.3, 2.6, 0.5) & opening & hood, R_TEAL['cols'][2])
    # face
    face = HE(4.0, -0.3, 3.25, 4.15) & hood
    c.part(face, R_SKIN, base=2 - tone, hi=1, sh=1)
    # auburn fringe
    fringe = round_poly(HP([(1.0, 3.4), (3.2, 4.0), (6.0, 3.0), (6.5, 1.3), (4.8, 2.4), (2.8, 1.8), (1.6, 0.7), (0.9, 1.9)]),
                        0.0) & face
    c.part(fringe, R_HAIR, base=2, hi=1, sh=1)
    # brow + eye
    c.put(capsule(G(*H(3.7, 1.25)), G(*H(5.8, 1.4)), 0.62, 0.62) & face & ~fringe, R_HAIR['cols'][1])
    if eye_open:
        ey = HE(5.0 + look * 0.3, -0.25, 1.15, 1.5) & face
        c.fill(ey, hexc('#2a2030'))
        c.put(HE(5.3 + look * 0.3, 0.2, 0.45, 0.5) & ey, hexc('#fff6e8'))
    else:
        c.put(capsule(G(*H(4.0, -0.3)), G(*H(5.9, -0.2)), 0.55, 0.55) & face, hexc('#5a3626'))
    # cheek blush + nose
    c.put(HE(3.2, -1.8, 1.25, 0.85) & face, R_SKIN['cols'][3])
    c.put(capsule(G(*H(6.5, 0.6)), G(*H(7.1, -1.0)), 0.9, 0.9) & face, R_SKIN['cols'][2])
    c.put(HE(7.0, -1.1, 0.6, 0.5) & face, R_SKIN['cols'][3])
    # mouth
    if mouth_open:
        c.fill(HE(5.0, -2.6, 1.2, 1.05) & face, hexc('#5a2c26'))
        c.put(HE(5.0, -2.2, 0.7, 0.35) & face, hexc('#ffe9d0'))
    else:
        c.put(capsule(G(*H(4.3, -2.6)), G(*H(5.8, -2.5)), 0.5, 0.5) & face, hexc('#7c3d2c'))
    # gold circlet with a teal gem across the hood brow
    circ = round_poly(HP([(-6.6, 3.0), (-4.2, 4.4), (0.0, 5.0), (4.2, 4.6), (6.8, 2.8),
                          (6.4, 1.6), (4.0, 3.2), (0.0, 3.7), (-4.0, 3.1), (-6.2, 1.8)]), 0.0) & hood
    c.part(circ, R_GOLD, base=2 - tone, hi=1, sh=1)
    gem = HE(5.5, 3.1, 1.2, 1.2) & hood
    c.fill(gem, R_TEAL['cols'][2])
    c.put(HE(5.2, 3.4, 0.5, 0.5) & hood, R_TEAL['cols'][4])


def draw_sleeve(c: Canvas, shoulder, target, far=False, hand=True, elbow_pref='down', palm_up=False):
    """Wide bell sleeve: upper sleeve, flared forearm sleeve, teal cuff, bare wrist, hand."""
    elbow = ik_pick(shoulder, target, 9.0, 8.6, elbow_pref)
    robe = R_ROBE_DK if far else R_ROBE
    lb = 1 if far else 2
    d = sub(target, elbow)
    ln = vlen(d) or 1.0
    ux, uy = d[0] / ln, d[1] / ln
    wrist = (elbow[0] + ux * ln * 0.74, elbow[1] + uy * ln * 0.74)
    # shadow rim so the near (ivory) sleeve separates from the ivory robe
    if not far:
        shade = R_ROBE['cols'][1]
        c.fill(capsule(G(shoulder[0] + 1.0, shoulder[1] - 0.8), G(elbow[0] + 1.0, elbow[1] - 0.8), 3.5, 3.4), shade)
        c.fill(capsule(G(elbow[0] + 1.0, elbow[1] - 0.8), G(wrist[0] + 1.0, wrist[1] - 0.8), 3.4, 4.4), shade)
    c.part(capsule(G(*shoulder), G(*elbow), 3.1, 2.9), robe, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*elbow), 2.9, 2.7), robe, base=lb, hi=1, sh=1)
    # bell sleeve, wider at the cuff
    c.part(capsule(G(*elbow), G(*wrist), 2.9, 3.9), robe, base=lb, hi=1, sh=1, deep=1)
    # sleeve fold line
    c.put(capsule(G(*lerp(elbow, wrist, 0.1)), G(*lerp(elbow, wrist, 0.85)), 0.5, 0.5) & capsule(G(*elbow), G(*wrist), 2.9, 3.9),
          robe['cols'][lb - 1])
    # teal cuff ring across the sleeve end
    vx, vy = -uy * 3.5, ux * 3.5
    cuff = capsule(G(wrist[0] - vx * 0.86 + ux * 0.5, wrist[1] - vy * 0.86 + uy * 0.5),
                   G(wrist[0] + vx * 0.86 + ux * 0.5, wrist[1] + vy * 0.86 + uy * 0.5), 1.25, 1.25)
    c.part(cuff, R_TEAL_DK if far else R_TEAL, base=2 if not far else 1, hi=1, sh=1)
    # bare wrist / forearm
    if not far:
        c.fill(capsule(G(wrist[0] + ux * 1.2 + 0.9, wrist[1] + uy * 1.2 - 0.7), G(target[0] + 0.9, target[1] - 0.7), 2.5, 2.6),
               R_ROBE['cols'][1])
    c.part(capsule(G(wrist[0] + ux * 1.2, wrist[1] + uy * 1.2), G(*target), 1.65, 1.8), R_SKIN, base=2 - (1 if far else 0),
           hi=1, sh=1)
    if hand:
        hc = (target[0] + ux * 0.5, target[1] + uy * 0.5)
        hm = ellipse(*G(*hc), 2.45, 2.3)
        c.part(hm, R_SKIN, base=2 - (1 if far else 0), hi=1, sh=1)
        c.put(ellipse(*G(hc[0] + 0.8, hc[1] + 0.8), 0.85, 0.75) & hm, R_SKIN['cols'][4 if not far else 3])
    return elbow


# ---------------------------------------------------------------------------
# Staff with glowing orb
# ---------------------------------------------------------------------------

def draw_staff(c: Canvas, grip, angle_deg, length=13.2, orb_r=3.3, glow=0.3, ring_r=5.8, ring_phase=0.0,
               burst=0.0, burst_dir=None, butt=12.4, ring=True, tone=0):
    """Wooden staff: gold ferrule and bands, gold cradle, mint orb, tilted halo ring, optional burst."""
    u = pdir(angle_deg)
    v = (-u[1], u[0])

    def P(a, b):
        return (grip[0] + u[0] * a + v[0] * b, grip[1] + u[1] * a + v[1] * b)

    oc = P(length + orb_r - 0.4, 0.0)

    # halo ring behind the orb
    if ring:
        rr = ring_r * (0.6 + 0.4 * glow)
        rx, ry = rr, rr * 0.46
        outer = rel_ellipse(oc, rx, ry, angle_deg - 24.0)
        inner = rel_ellipse(oc, max(0.2, rx - 0.95), max(0.1, ry - 0.42), angle_deg - 24.0)
        ringm = outer & ~inner
        c.fill(ringm, R_TEAL['cols'][4 if glow > 0.3 else 3 - tone])

    # shaft
    c.part(capsule(G(*P(-butt, 0)), G(*P(length * 0.5, 0)), 1.6, 1.5), R_WOOD, base=2, hi=1, sh=1)
    c.part(capsule(G(*P(length * 0.5, 0)), G(*P(length, 0)), 1.5, 1.35), R_WOOD, base=2, hi=1, sh=1)
    c.put(capsule(G(*P(-butt + 2.0, 0.55)), G(*P(length - 1.6, 0.55)), 0.5, 0.5), R_WOOD['cols'][3])
    # gold ferrule + bands
    c.part(capsule(G(*P(-butt, 0)), G(*P(-butt + 1.7, 0)), 1.7, 1.7), R_GOLD, base=2 - tone, hi=1, sh=1)
    for a in (length - 2.9, 2.8):
        c.part(capsule(G(*P(a - 0.85, -1.75)), G(*P(a + 0.85, 1.75)), 0.9, 0.9), R_GOLD, base=2 - tone, hi=1, sh=1)
    # gold cradle: upturned crescent under the orb with two claw tips
    outer_o, outer_i = [], []
    for i in range(17):
        ang = math.radians(188.0 + (352.0 - 188.0) * i / 16.0)
        ca, sa = math.cos(ang), math.sin(ang)
        outer_o.append(P(length + orb_r - 0.4 + ca * (orb_r + 1.55), sa * (orb_r + 1.55)))
        outer_i.append(P(length + orb_r - 0.4 + ca * (orb_r + 0.2), sa * (orb_r + 0.2)))
    cradle = pk.poly(GS(outer_o + outer_i[::-1]))
    c.part(cradle, R_GOLD, base=2 - tone, hi=1, sh=1)
    for ang in (188.0, 352.0):
        ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        tip = P(length + orb_r - 0.4 + ca * (orb_r + 2.4), sa * (orb_r + 2.4))
        c.fill(ellipse(*G(*tip), 1.05, 1.05), R_GOLD['cols'][3])
    # glowing orb
    orb = ellipse(*G(*oc), orb_r, orb_r)
    c.part(orb, R_ORB, base=2 - tone, hi=1, sh=1, deep=1)
    c.part(ellipse(*G(oc[0] - 0.7, oc[1] + 0.8), 1.7, 1.6) & orb, R_ORB, base=3, hi=1, sh=0)
    c.fill(ellipse(*G(oc[0] - 1.3, oc[1] + 1.5), 0.85, 0.75) & orb, R_ORB['cols'][4])

    # sparkles orbiting the orb
    if ring and glow > 0.42:
        for k, (rad, rr) in enumerate(((ring_r + 2.6, 0.62), (ring_r + 1.3, 0.45), (ring_r + 2.2, 0.45))):
            ang = math.radians(ring_phase + k * 120.0)
            sx, sy = oc[0] + math.cos(ang) * rad, oc[1] + math.sin(ang) * rad * 0.72
            col = R_TEAL['cols'][4 if k == 0 else 3]
            c.fill(pk.poly(GS([(sx, sy + rr), (sx + rr * 0.35, sy + rr * 0.35), (sx + rr, sy), (sx + rr * 0.35, sy - rr * 0.35),
                               (sx, sy - rr), (sx - rr * 0.35, sy - rr * 0.35), (sx - rr, sy), (sx - rr * 0.35, sy + rr * 0.35)])), col)

    # radial burst when a bolt is released
    if burst > 0.0:
        if burst_dir is None:
            burst_dir = angle_deg
        n = 7
        for k in range(n):
            ang = burst_dir + (k - (n - 1) / 2.0) * 21.0
            d = pdir(ang)
            ln = (1.8 + 5.2 * burst) * (1.0 - 0.16 * abs(k - (n - 1) / 2.0))
            r0, r1 = orb_r + 0.6, orb_r + 0.8 + ln
            w = 1.05
            tip = (oc[0] + d[0] * r1, oc[1] + d[1] * r1)
            b0 = (oc[0] + d[0] * r0 - d[1] * w, oc[1] + d[1] * r0 + d[0] * w)
            b1 = (oc[0] + d[0] * r0 + d[1] * w, oc[1] + d[1] * r0 - d[0] * w)
            c.fill(pk.poly(GS([b0, tip, b1])), R_ORB['cols'][4 if k % 2 == 0 else 3])
    return oc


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
    c.part(cork, R_SANDAL, base=3, hi=1, sh=1)
    band = pk.poly(GS([P(-2.6, 0.0), P(2.6, 0.0), P(2.6, 1.1), P(-2.6, 1.1)])) & body
    c.part(band, R_ROBE, base=2, hi=1, sh=1)
    glint = pk.poly(GS([P(-1.9, -2.3), P(-0.9, -2.3), P(-0.9, -0.9), P(-1.9, -0.9)])) & body
    c.fill(glint, R_FLASK['cols'][4])


# ---------------------------------------------------------------------------
# Frame assembly for upright poses
# ---------------------------------------------------------------------------

def draw_ward(c: Canvas, centre=(8.5, 33.0), r=17.0, span=52.0, phase=0.0, sweep=0.0, ramp=None):
    """Ward: a curved, see-through barrier of magic in front of the hero.
    (centre) = centre of the arc circle in (f, h); r = radius; span = half angle in degrees;
    phase tilts the arc; sweep slides the rune glint along the barrier."""
    ramp = R_ORB if ramp is None else ramp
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
    ramp = R_ORB if ramp is None else ramp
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

    # 1. mantle drape behind the back
    draw_mantle_back(c, B, pose.get('mantle_sway', (0.0, 0.0)), pose.get('mantle_lift', 0.0))

    # 2. far arm (free hand)
    far_sh = B(-2.2, 17.6)
    far_hand = pose.get('far_hand', (-6.8, 24.2))
    draw_sleeve(c, far_sh, far_hand, far=True, hand=pose.get('flask') is None,
                elbow_pref=pose.get('far_elbow', 'back'))

    # 3. legs (back leg first), mostly covered by the robe unless the hem lifts
    draw_leg(c, hip, pose.get('back_ankle', (-5.4, ANKLE_H)), pose.get('back_pitch', 0.0), far=True, hip_dx=-1.8)
    draw_leg(c, hip, pose.get('front_ankle', (5.4, ANKLE_H)), pose.get('front_pitch', 0.0), far=False, hip_dx=1.7)

    # 4. robe skirt
    draw_robe(c, hip, pose.get('robe_sway', (0.0, 0.0)), pose.get('robe_lift', 0.0), pose.get('robe_wind', 0.0),
              pose.get('robe_flare', 0.0))

    # 5. bodice + 6. mantle yoke
    Bt = draw_torso(c, hip, lean)
    draw_mantle(c, Bt)

    # 7. hood and face
    draw_head(c, Bt, pose.get('head_tilt', 0.0), pose.get('look', 0.0), pose.get('head_bob', (0.0, 0.0)),
              eye_open=pose.get('eye_open', True), mouth_open=pose.get('mouth_open', False))

    # 8. near arm + staff
    near_sh = B(3.6, 17.0)
    staff = pose.get('staff', (9.4, 29.0, 88.0))
    near_hand = pose.get('near_hand')
    if near_hand is None:
        near_hand = (staff[0], staff[1]) if staff is not None else (6.0, 30.4)
    draw_sleeve(c, near_sh, near_hand, far=False, hand=staff is None, elbow_pref=pose.get('near_elbow', 'down'))
    if staff is not None:
        draw_staff(c, (staff[0], staff[1]), staff[2], length=pose.get('staff_len', 13.2),
                   glow=pose.get('glow', 0.36), ring_r=pose.get('ring_r', 5.8), ring_phase=pose.get('ring_phase', 0.0),
                   burst=pose.get('burst', 0.0), burst_dir=pose.get('burst_dir'), ring=pose.get('ring', True))
        hc = (near_hand[0] + 0.3, near_hand[1] + 0.1)
        hm = ellipse(*G(*hc), 2.55, 2.4)
        c.part(hm, R_SKIN, base=2, hi=1, sh=1)
        c.put(ellipse(*G(hc[0] + 0.9, hc[1] + 0.8), 0.9, 0.75) & hm, R_SKIN['cols'][4])
        c.put(capsule(G(hc[0] - 0.4, hc[1] - 1.3), G(hc[0] + 0.9, hc[1] - 1.5), 0.45, 0.45) & hm, R_SKIN['cols'][1])

    # 9. flask in the far hand
    if pose.get('flask') is not None:
        fl = pose['flask']
        draw_flask(c, (fl[0], fl[1]), fl[2])
        hc = (fl[0] + 0.3, fl[1] - 0.4)
        hm = ellipse(*G(*hc), 2.45, 2.35)
        c.part(hm, R_SKIN, base=2, hi=1, sh=1)
        c.put(ellipse(*G(hc[0] + 0.8, hc[1] + 0.8), 0.85, 0.75) & hm, R_SKIN['cols'][4])

    c.outline(OUTLINE)
    if pose.get('ward') is not None:
        draw_ward(c, **pose['ward'])
    if pose.get('trail') is not None:
        draw_trail(c, **pose['trail'])
    return c


# ---------------------------------------------------------------------------
# Lying pose (downed) — hood to the right, face up, robe spread, staff fallen
# ---------------------------------------------------------------------------

def build_lying(breath=0.0, sway=0.0, eye_open=False) -> Canvas:
    """Healer lying on the back (downed state). Head to the right, face up, fallen staff in front."""
    c = Canvas()

    # 1. legs under the robe: lower legs + sandals stick out at the left hem
    draw_leg(c, (-8.0, 6.0), (-26.2, 7.0), 96.0, far=True, knee=(-17.6, 9.6))
    draw_leg(c, (-8.0, 5.0), (-24.0, 5.6), 104.0, far=False, knee=(-16.0, 8.6))

    # 2. spread robe skirt on the floor (fan from the waist toward the left)
    rb = [(-4.0, 9.8), (-10.0, 11.0), (-15.0, 10.8), (-19.6, 9.4 + sway * 0.3), (-23.2, 7.0 + sway * 0.5),
          (-20.6, 4.8 + sway * 0.2), (-23.0, 2.2), (-18.0, 3.0), (-13.0, 1.6), (-8.0, 2.8), (-3.0, 1.5),
          (3.0, 2.6), (10.0, 1.6), (15.0, 2.8), (12.0, 6.0)]
    rm = pk.poly(GS(rb))
    c.part(rm, R_ROBE, base=2, hi=1, sh=1, deep=1)
    # fold lines along the fan
    for a, b, col in (((-7.5, 7.4), (-19.0, 3.6), 1), ((-7.0, 5.6), (-12.4, 2.0), 1), ((-6.0, 8.8), (-15.0, 7.0), 3),
                      ((-3.0, 4.4), (-19.6, 5.4), 1)):
        ln = pk._raster_line(G(*a), G(*b), 1.0) & rm
        c.rgb[ln] = R_ROBE['cols'][col]
    # teal band + gold trim along the lower edge of the spread robe
    hem = [(-23.0, 2.2), (-18.0, 3.0), (-13.0, 1.6), (-8.0, 2.8), (-3.0, 1.5), (3.0, 2.6), (10.0, 1.6), (15.0, 2.8)]
    band = pk.poly(GS(hem + [(f, h + 2.0) for f, h in reversed(hem)])) & rm
    c.part(band, R_TEAL, base=2, hi=1, sh=1)
    trim = pk.poly(GS(hem + [(f, h + 0.85) for f, h in reversed(hem)])) & rm
    c.part(trim, R_GOLD, base=2, hi=1, sh=1)
    # teal panel of the skirt peeking under the waist
    sp = pk.poly(GS([(-12.0, 5.4), (-20.0, 5.8), (-21.4, 3.6), (-14.0, 3.4)])) & rm & ~band
    c.put(sp, R_TEAL['cols'][2])

    # 3. far arm stretched above the head, resting on the ground
    hip = (-4.5, 7.8 + breath * 0.3)
    lean = 84.0
    Bt = draw_torso(c, hip, lean)
    far_sh = Bt(-2.2, 17.6)
    draw_sleeve(c, far_sh, (27.5, 6.2 + breath * 0.3), far=True, hand=True, elbow_pref='up')
    draw_mantle(c, Bt)

    # 4. hood resting on the ground, face up
    draw_head(c, Bt, head_tilt=-72.0, eye_open=eye_open, bob=(0.0, breath * 0.4), mouth_open=False)

    # 5. near arm resting across the bodice
    near_sh = Bt(3.6, 17.0)
    draw_sleeve(c, near_sh, (0.6, 14.4 + breath * 0.8), far=False, hand=True, elbow_pref='up')

    # 6. fallen staff lying across the front of the robe, dim orb near the head
    draw_staff(c, (-7.0, 6.6), 0.0, length=13.2, glow=0.0, ring=False, butt=11.0)
    hc = (0.4, 7.3)
    hm = ellipse(*G(*hc), 2.45, 2.35)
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
        'cast': dict(lean=8.0, hip=(1.2, 29.0), staff=(13.0, 38.0, 42.0), glow=0.95, ring_r=6.4, burst=1.0,
                     far_hand=(14.6, 34.6), far_elbow='up', head_tilt=4.0, front_ankle=(7.0, ANKLE_H)),
        'raise': dict(lean=-6.0, hip=(0.0, 30.6), staff=(8.6, 43.0, 91.0), glow=1.0, ring_r=7.0, ring_phase=40.0,
                      far_hand=(13.6, 47.0), far_elbow='up', head_tilt=12.0, robe_lift=1.2,
                      robe_sway=(0.2, 0.4), mouth_open=True),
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
