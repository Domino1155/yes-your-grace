"""Realmbreakers — Bandit Swordsman enemy pixel-art frame builder (regular bandit).

Style: modern detailed pixel art (Metal Slug energy), 1x logical pixel grid,
96x96 frame cell, 64 px visible height, feet anchor (48, 88).
Authored facing right; left-facing frames are mirrored copies.

Look (docs/ART_DIRECTION.md - Bandit design language and 4.2 Bandit ramp):
ragged leather jerkin over a dirty ochre shirt, deep red bandana with knot
tails and a torn crimson waist sash, ochre wrist and shin wraps, worn boots,
one battered scrap-iron shoulder plate, a sneering weathered face with a
goatee, and a short notched rusty sword. No heavy plate.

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
FAR_IDLE = (13.4, 28.8)

R_LEATHER = ramp('#241a15', '#46322a', '#6b4d38', '#94704c', '#b8926a')      # jerkin, boots
R_LEATHER_DK = ramp('#1a1210', '#30221c', '#4a362b', '#68503d', '#86694f')   # straps, belt, far side
R_TROUSER = ramp('#231a16', '#3d2f27', '#5b4738', '#7b614b', '#9a7c5f')      # ragged trousers
R_CRIMSON = ramp('#34151c', '#66202c', '#8f2f3c', '#cf4a4a', '#ee7d6a')      # bandana, sash
R_OCHRE = ramp('#5a4020', '#8f6a32', '#c09447', '#e3bd6c', '#f7dfa1')        # neckerchief, wrist and shin wraps
R_SHIRT = ramp('#3a2a15', '#5c4420', '#82612f', '#a17c45', '#bb985a')        # dirty ochre shirt
R_IRON = ramp('#1d2229', '#343c47', '#4c5561', '#8893a1', '#c3cedb')         # rusty scrap plate, buckles
R_RUST = ramp('#3b1f14', '#6b361d', '#9c4f26', '#c9733a', '#e59a55')         # rust, crossguard
R_BLADE = ramp('#2a2c33', '#555a61', '#868d92', '#b8c0c3', '#e9eeee')        # battered short sword
R_SKIN = ramp('#70402c', '#a3684a', '#c98c63', '#e6b088', '#f8d2ad')         # weathered tan
R_HAIR = ramp('#1c1310', '#33211a', '#4b3022', '#65422d', '#7f573a')         # brows, stubble, goatee
R_SMEAR = ramp('#6e4a2e', '#9b6e42', '#cfa56c', '#f0dcb4', '#fff6e0')        # dusty blade smear

# ---------------------------------------------------------------------------
# Geometry helpers: (forward, height) -> frame pixel coordinates
# ---------------------------------------------------------------------------

OX, OY = 48, 88
HIP_H = 30.8
ANKLE_H = 5.7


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
    """Ragged trouser leg, knee patch, ochre shin wraps, worn boot. pitch + = toe up."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, 12.9, 12.5, 'fwd')
    lb = 1 if far else 2
    trouser = R_TROUSER
    # thigh
    c.part(capsule(G(*hj), G(*knee), 4.4, 3.8), trouser, base=lb, hi=1, sh=1)
    # frayed thigh fold
    mid = lerp(hj, knee, 0.55)
    c.put(ellipse(*G(mid[0] + 0.9, mid[1]), 0.75, 2.0) & capsule(G(*hj), G(*knee), 4.4, 3.8), trouser['cols'][1])
    # knee
    c.part(ellipse(*G(*knee), 3.7, 3.5), trouser, base=lb, hi=1, sh=1)
    if not far:
        # ochre cloth patch sewn over the knee, with one stitch line
        patch = round_poly(GS([(knee[0] - 0.4, knee[1] + 2.0), (knee[0] + 2.6, knee[1] + 1.8),
                               (knee[0] + 2.9, knee[1] - 1.4), (knee[0] + 0.2, knee[1] - 2.2),
                               (knee[0] - 1.4, knee[1] + 0.2)]), 0.0)
        c.part(patch, R_OCHRE, base=1, hi=1, sh=1)
        c.fill(ellipse(*G(knee[0] + 1.4, knee[1] + 1.2), 0.5, 0.5), R_OCHRE['cols'][0])
        c.fill(ellipse(*G(knee[0] + 1.6, knee[1] - 1.0), 0.5, 0.5), R_OCHRE['cols'][0])
    # shin
    shin = capsule(G(*knee), G(*ankle), 3.8, 3.1)
    c.part(shin, trouser, base=lb, hi=1, sh=1)
    # torn trouser hem above the wraps
    hem_pt = lerp(knee, ankle, 0.36)
    c.put(ellipse(*G(hem_pt[0] - 0.8, hem_pt[1] + 0.6), 1.0, 1.0) & shin, trouser['cols'][max(0, lb - 1)])
    # ochre shin wraps: three bands with dark gaps
    for t, b in ((0.44, 3.45), (0.62, 3.3), (0.80, 3.15)):
        a = lerp(knee, ankle, t)
        bpt = lerp(knee, ankle, t + 0.12)
        c.part(capsule(G(*a), G(*bpt), b, b - 0.12), R_OCHRE, base=lb, hi=1, sh=1)
    # loose wrap end flapping at the back of the calf
    wend = lerp(knee, ankle, 0.62)
    c.part(capsule(G(wend[0] - 2.6, wend[1] - 0.5), G(wend[0] - 5.0, wend[1] - 2.0), 1.0, 0.55), R_OCHRE, base=1, hi=1, sh=1)

    # worn boot: heel -> toe, pitched around the ankle
    pitch = math.radians(foot_pitch)

    def fpt(df, dh):
        x = df * math.cos(pitch) - dh * math.sin(pitch)
        y = df * math.sin(pitch) + dh * math.cos(pitch)
        return (ankle[0] + x, ankle[1] + y)

    boot = R_LEATHER_DK if far else R_LEATHER
    heel = fpt(-2.9, -2.0)
    toe = fpt(6.0, -2.1)
    foot = capsule(G(*heel), G(*toe), 2.7, 2.3)
    c.part(foot, boot, base=lb, hi=1, sh=1)
    # folded boot cuff
    cuff = capsule(G(*fpt(-2.2, 0.3)), G(*fpt(3.2, 0.2)), 2.75, 2.65)
    c.part(cuff, boot, base=lb, hi=1, sh=1)
    # cuff fold shadow
    c.put(capsule(G(*fpt(-2.0, -1.0)), G(*fpt(3.0, -1.1)), 0.5, 0.5) & (cuff | foot), boot['cols'][max(0, lb - 1)])
    # sole
    sole = capsule(G(*fpt(-3.1, -3.3)), G(*fpt(6.2, -3.4)), 1.05, 0.95)
    c.fill(sole, hexc('#150d0c'))
    # toe scuff + ankle strap stud
    c.put(ellipse(*G(*fpt(4.9, -1.0)), 1.3, 0.85), boot['cols'][4 if not far else 3])
    c.put(ellipse(*G(*fpt(1.0, 0.4)), 0.75, 0.75), R_IRON['cols'][3 if not far else 2])


def draw_torso(c: Canvas, hip, lean):
    """Ochre shirt, ragged leather jerkin, baldric, crimson sash, belt and pouch. Returns body transform B."""
    def B(fx, fy):
        r = rot((fx, fy), lean)
        return (hip[0] + r[0], hip[1] + r[1])

    # 1. ochre shirt body (visible at the neck, chest opening and below the ragged jerkin)
    shirt = pk.poly(GS([B(-5.6, -3.6), B(-6.8, 2.6), B(-7.2, 9.0), B(-5.8, 14.8), B(-2.6, 17.6),
                        B(2.8, 17.4), B(5.8, 14.6), B(7.2, 9.2), B(6.8, 2.6), B(5.6, -3.6)]))
    c.part(shirt, R_SHIRT, base=2, hi=1, sh=1, deep=1)
    # shirt fold lines
    c.put(capsule(G(*B(-5.2, 9.0)), G(*B(-4.4, 3.6)), 0.5, 0.5) & shirt, R_SHIRT['cols'][0])

    # 2. leather jerkin with a ragged hem and a laced V opening
    vest_pts = [B(-6.0, 1.4), B(-7.0, 7.6), B(-5.9, 13.6), B(-2.8, 16.8), B(2.4, 16.6), B(5.6, 13.8),
                B(7.0, 8.6), B(6.6, 2.0), B(4.8, 2.2), B(3.6, -3.0), B(2.2, 1.4), B(0.4, 2.2),
                B(-1.4, -2.2), B(-2.8, 1.8), B(-4.6, 2.2)]
    vest = pk.poly(GS(vest_pts))
    c.part(vest, R_LEATHER, base=2, hi=1, sh=1, deep=1)
    # seam down the side and a scuffed patch
    c.put(capsule(G(*B(-2.6, 14.6)), G(*B(-3.4, 3.0)), 0.55, 0.55) & vest, R_LEATHER['cols'][1])
    c.put(ellipse(*G(*B(-1.4, 5.4)), 1.6, 1.2) & vest, R_LEATHER['cols'][3])
    c.put(ellipse(*G(*B(-1.2, 5.2)), 0.8, 0.6) & vest, R_LEATHER['cols'][4])
    # V opening showing the shirt + lacing
    vopen = pk.poly(GS([B(0.2, 16.6), B(3.6, 16.4), B(2.6, 10.4), B(1.0, 10.0)])) & vest
    c.part(vopen, R_SHIRT, base=1, hi=1, sh=1)
    for fy in (15.2, 13.6, 12.0):
        c.put(capsule(G(*B(0.6, fy)), G(*B(3.2, fy - 0.4)), 0.55, 0.55) & vest, hexc('#3c281c'))
    # front edge highlight of the jerkin
    c.put(capsule(G(*B(0.2, 16.6)), G(*B(1.0, 10.0)), 0.6, 0.6) & vest, R_LEATHER['cols'][4])
    # shoulder seam stitches
    for fx, fy in ((4.6, 14.6), (3.4, 15.6)):
        c.put(ellipse(*G(*B(fx, fy)), 0.55, 0.55) & vest, R_OCHRE['cols'][2])

    # 3. baldric strap across the chest (far shoulder -> near hip) with a rusty buckle
    strap = capsule(G(*B(-5.2, 16.0)), G(*B(5.0, 2.6)), 1.4, 1.4) & (vest | vopen)
    c.part(strap, R_LEATHER_DK, base=2, hi=1, sh=1)
    buck = pk.poly(GS([B(1.8, 9.8), B(4.0, 9.4), B(3.8, 7.4), B(1.6, 7.8)]))
    c.part(buck, R_IRON, base=2, hi=1, sh=1)
    c.fill(pk.poly(GS([B(2.3, 9.0), B(3.2, 8.9), B(3.1, 8.1), B(2.2, 8.2)])), R_IRON['cols'][0])

    # 4. crimson sash wrapped around the waist
    sash = pk.poly(GS([B(-6.3, 1.0), B(6.4, 1.2), B(6.6, 4.8), B(-6.0, 4.6)]))
    c.part(sash, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-5.0, 3.4)), G(*B(5.8, 3.6)), 0.55, 0.55) & sash, R_CRIMSON['cols'][1])
    c.put(capsule(G(*B(-3.4, 3.9)), G(*B(2.6, 4.1)), 0.5, 0.5) & sash, R_CRIMSON['cols'][3])
    c.put(capsule(G(*B(3.4, 1.6)), G(*B(3.6, 4.4)), 0.55, 0.55) & sash, R_CRIMSON['cols'][1])

    # 5. belt under the sash, battered iron buckle, coin pouch
    belt = pk.poly(GS([B(-6.2, -2.6), B(6.0, -2.0), B(5.8, 1.2), B(-6.0, 0.6)]))
    c.part(belt, R_LEATHER_DK, base=2, hi=1, sh=1)
    buckle = pk.poly(GS([B(1.2, -2.2), B(4.2, -1.9), B(4.0, 1.0), B(1.0, 0.8)]))
    c.part(buckle, R_IRON, base=2, hi=1, sh=1)
    c.fill(pk.poly(GS([B(2.0, -1.3), B(3.3, -1.2), B(3.2, 0.1), B(1.9, 0.0)])), R_IRON['cols'][0])
    # pouch on the back hip
    pouch = ellipse(*G(*B(-4.8, -2.8)), 2.5, 2.4)
    c.part(pouch, R_LEATHER, base=1, hi=1, sh=1)
    c.put(capsule(G(*B(-6.2, -1.8)), G(*B(-3.4, -2.0)), 0.5, 0.5) & pouch, R_LEATHER_DK['cols'][1])
    c.fill(ellipse(*G(*B(-4.6, -2.6)), 0.75, 0.75) & pouch, R_IRON['cols'][3])
    # a stolen silver coin peeking from the pouch
    c.fill(ellipse(*G(*B(-4.0, -0.8)), 0.75, 0.75), R_IRON['cols'][4])
    return B


def draw_neck(c: Canvas, B):
    """Ochre neckerchief wrapped around the neck."""
    a = B(0.2, 16.2)
    b = B(0.4, 19.4)
    c.part(capsule(G(*a), G(*b), 3.0, 2.9), R_OCHRE, base=2, hi=1, sh=1)
    # knot at the back-left of the neck with a short tail
    k = B(-2.6, 17.6)
    c.part(ellipse(*G(*k), 1.7, 1.6), R_OCHRE, base=1, hi=1, sh=1)
    c.part(capsule(G(*k), G(k[0] - 2.6, k[1] - 2.4), 1.0, 0.5), R_OCHRE, base=1, hi=1, sh=1)


def draw_back_tails(c: Canvas, hip, lean, sway=(0.0, 0.0), wind=0.0):
    """Two ragged crimson sash tails streaming from the back of the waist."""
    def B(fx, fy):
        r = rot((fx, fy), lean)
        return (hip[0] + r[0], hip[1] + r[1])

    an = B(-5.0, 3.2)

    def T(f, h, d):
        return (an[0] + f + sway[0] * d - wind * d * 5.2, an[1] + h + sway[1] * d + wind * d * 2.4)

    # lower tail (longer, darker, furthest back)
    tail_b = [(0.6, 0.4), (-1.8, 0.2), (-4.6, -1.8), (-7.2, -4.8), (-9.4, -7.6), (-10.6, -6.6),
              (-9.2, -5.6), (-8.2, -4.6), (-6.0, -2.2), (-3.2, -0.8), (0.4, -1.4)]
    mb = pk.poly(GS([T(f, h, min(1.0, max(0.0, -f / 9.6))) for f, h in tail_b]))
    c.part(mb, R_CRIMSON, base=0, hi=0, sh=1)
    # upper tail (longer, streaming back, ragged tip)
    tail_a = [(0.6, 1.8), (-2.6, 2.4), (-6.2, 2.2), (-9.6, 1.2), (-13.2, -0.6), (-12.4, -1.4),
              (-11.8, -3.4), (-10.4, -1.8), (-8.6, -2.6), (-7.4, -1.0), (-4.4, -0.6), (-1.6, -1.0), (0.6, -0.8)]
    ma = pk.poly(GS([T(f, h, min(1.0, max(0.0, -f / 13.2))) for f, h in tail_a]))
    c.part(ma, R_CRIMSON, base=1, hi=1, sh=1)
    # hem highlight along the top of the upper tail
    c.put(capsule(G(*T(-1.6, 1.9, 0.1)), G(*T(-10.6, 0.4, 0.8)), 0.5, 0.45) & ma, R_CRIMSON['cols'][3])


def draw_front_sash(c: Canvas, hip, lean, sway=(0.0, 0.0)):
    """Short ragged sash end hanging from the front hip knot over the thigh."""
    def B(fx, fy):
        r = rot((fx, fy), lean)
        return (hip[0] + r[0], hip[1] + r[1])
    an = B(1.6, 2.6)
    pts = [(-0.6, 1.0), (2.6, 1.2), (3.4, -2.6), (3.2, -7.6), (2.2, -5.8), (1.3, -9.4), (0.4, -6.0), (-0.8, -1.6)]

    def T(f, h):
        d = min(1.0, max(0.0, (1.0 - h) / 9.0))
        return (an[0] + f + sway[0] * d, an[1] + h + sway[1] * d * 0.6)
    m = pk.poly(GS([T(f, h) for f, h in pts]))
    c.part(m, R_CRIMSON, base=2, hi=1, sh=1)
    c.put(capsule(G(*T(0.4, -1.4)), G(*T(1.2, -6.4)), 0.45, 0.45) & m, R_CRIMSON['cols'][1])
    # knot
    c.part(ellipse(*G(*an), 2.0, 1.7), R_CRIMSON, base=2, hi=1, sh=1)
    c.put(ellipse(*G(an[0] - 0.5, an[1] + 0.5), 0.8, 0.6) & ellipse(*G(*an), 2.4, 2.1), R_CRIMSON['cols'][4])


def draw_arm(c: Canvas, shoulder, target, far=False, hand=True, glove=True, elbow_pref='down'):
    """Bare arm with a short ochre shirt sleeve and ochre wrist wraps. Returns the hand point."""
    elbow = ik_pick(shoulder, target, 9.4, 8.9, elbow_pref)
    lb = 1 if far else 2
    # short ragged shirt sleeve over the upper arm
    mid = lerp(shoulder, elbow, 0.46)
    slv = capsule(G(*shoulder), G(*mid), 3.7, 3.3)
    c.part(slv, R_SHIRT, base=lb, hi=1, sh=1)
    # ragged sleeve hem notch
    c.put(ellipse(*G(mid[0] - 1.6, mid[1] - 2.2), 0.9, 0.9) & slv, R_SHIRT['cols'][max(0, lb - 1)])
    # bare upper arm
    c.part(capsule(G(*mid), G(*elbow), 3.0, 2.7), R_SKIN, base=lb, hi=1, sh=1)
    # elbow
    c.part(ellipse(*G(*elbow), 2.75, 2.6), R_SKIN, base=lb, hi=1, sh=1)
    # forearm
    wrist = lerp(elbow, target, 0.86)
    c.part(capsule(G(*elbow), G(*wrist), 2.8, 2.35), R_SKIN, base=lb, hi=1, sh=1)
    # muscle highlight
    c.put(capsule(G(lerp(elbow, wrist, 0.15)[0] + 0.9, lerp(elbow, wrist, 0.15)[1]), G(lerp(elbow, wrist, 0.45)[0] + 0.9, lerp(elbow, wrist, 0.45)[1]), 0.55, 0.5), R_SKIN['cols'][lb + 1 if not far else 3])
    # ochre wrist wraps (two bands)
    for t, r in ((0.54, 2.85), (0.74, 2.65)):
        a = lerp(elbow, wrist, t)
        b = lerp(elbow, wrist, t + 0.14)
        c.part(capsule(G(*a), G(*b), r, r - 0.1), R_OCHRE, base=lb, hi=1, sh=1)
    if hand:
        if glove:
            # fingerless leather glove
            c.part(ellipse(*G(*target), 2.7, 2.6), R_LEATHER_DK, base=lb, hi=1, sh=1)
            c.put(ellipse(*G(target[0] + 0.9, target[1] + 0.8), 0.95, 0.8), R_LEATHER['cols'][3 if not far else 2])
            c.fill(ellipse(*G(target[0] + 2.2, target[1] - 0.4), 0.85, 0.8), R_SKIN['cols'][2 if not far else 1])
        else:
            c.part(ellipse(*G(*target), 2.6, 2.5), R_SKIN, base=lb, hi=1, sh=1)
    return target


def draw_shoulder_cap(c: Canvas, pos, far=False):
    """Leather shoulder cap with a stitched seam and one iron stud."""
    m = ellipse(*G(pos[0], pos[1]), 4.6, 3.6)
    c.part(m, R_LEATHER_DK if far else R_LEATHER, base=1 if far else 2, hi=1, sh=1, deep=0 if far else 1)
    # seam across the cap
    c.put(capsule(G(pos[0] - 2.8, pos[1] - 1.2), G(pos[0] + 1.8, pos[1] - 2.2), 0.5, 0.5) & m, R_LEATHER_DK['cols'][0])
    # iron stud
    c.fill(ellipse(*G(pos[0] + 1.6, pos[1] + 0.6), 0.9, 0.9) & m, R_IRON['cols'][4 if not far else 3])
    c.fill(ellipse(*G(pos[0] + 1.6, pos[1] + 0.6), 0.4, 0.4) & m, R_IRON['cols'][0])


def draw_back_plate(c: Canvas, pos):
    """Battered scrap-iron plate on the far shoulder, peeking behind the neck."""
    plate = round_poly(GS([(pos[0] - 4.2, pos[1] - 0.6), (pos[0] - 3.2, pos[1] + 2.6), (pos[0] + 0.6, pos[1] + 3.4),
                           (pos[0] + 3.9, pos[1] + 2.0), (pos[0] + 4.2, pos[1] - 1.2), (pos[0] + 2.6, pos[1] - 3.0),
                           (pos[0] - 2.2, pos[1] - 2.8)]), 0.1)
    c.part(plate, R_IRON, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(pos[0] - 3.0, pos[1] + 2.4), G(pos[0] + 1.0, pos[1] + 3.1), 0.6, 0.6) & plate, R_IRON['cols'][4])
    c.put(ellipse(*G(pos[0] + 1.6, pos[1] - 0.8), 1.6, 1.1) & plate, R_RUST['cols'][2])
    c.put(ellipse(*G(pos[0] + 1.8, pos[1] - 0.5), 0.8, 0.6) & plate, R_RUST['cols'][3])
    c.put(ellipse(*G(pos[0] - 1.8, pos[1] + 0.2), 0.75, 0.75) & plate, R_IRON['cols'][4])
    c.put(ellipse(*G(pos[0] + 0.4, pos[1] - 1.6), 0.7, 0.6) & plate, R_RUST['cols'][1])


def draw_arm_band(c: Canvas, shoulder, elbow, far=False):
    """Riveted scrap-iron band strapped around the upper arm with leather edges and a rust bloom."""
    p0 = lerp(shoulder, elbow, 0.30)
    p1 = lerp(shoulder, elbow, 0.74)
    band = capsule(G(*p0), G(*p1), 3.45, 3.2)
    c.part(band, R_IRON, base=2, hi=1, sh=1, deep=1)
    # leather strap edges on both sides of the plate
    for t, r in ((0.25, 3.4), (0.76, 3.2)):
        q0 = lerp(shoulder, elbow, t)
        q1 = lerp(shoulder, elbow, t + 0.055)
        c.part(capsule(G(*q0), G(*q1), r, r), R_LEATHER_DK, base=2, hi=1, sh=1)
    mid = lerp(p0, p1, 0.5)
    # rust bloom and rivets
    c.put(ellipse(*G(mid[0] + 0.8, mid[1] + 0.5), 1.2, 1.4) & band, R_RUST['cols'][2])
    c.put(ellipse(*G(mid[0] + 0.9, mid[1] + 0.7), 0.6, 0.7) & band, R_RUST['cols'][3])
    c.put(ellipse(*G(p0[0] + 0.5, p0[1] + 0.5), 0.7, 0.7) & band, R_IRON['cols'][4])
    c.put(ellipse(*G(p1[0] - 0.5, p1[1] - 0.8), 0.7, 0.7) & band, R_IRON['cols'][4])


# ---------------------------------------------------------------------------
# Short rusty sword
# ---------------------------------------------------------------------------

def draw_sword(c: Canvas, grip, angle_deg, length=17.5, rust=True):
    """Short notched rusty sword. grip in (f, h); angle 0 = blade points forward, 90 = up."""
    u = pdir(angle_deg)
    v = (-u[1], u[0])

    def P(a, b):
        return (grip[0] + u[0] * a + v[0] * b, grip[1] + u[1] * a + v[1] * b)

    # ring pommel
    c.part(ellipse(*G(*P(-4.6, 0.0)), 1.75, 1.75), R_IRON, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(*P(-4.6, 0.0)), 0.65, 0.65), hexc('#2a1a18'))
    # leather-wrapped grip with two wrap lines
    gripm = capsule(G(*P(-4.0, 0.0)), G(*P(-0.4, 0.0)), 1.35, 1.45)
    c.part(gripm, R_LEATHER_DK, base=2, hi=1, sh=1)
    for a in (-3.0, -2.0, -1.1):
        c.put(capsule(G(*P(a, -1.3)), G(*P(a + 0.3, 1.3)), 0.45, 0.45) & gripm, R_LEATHER_DK['cols'][0])
    # blade body and tip
    blade = capsule(G(*P(1.0, 0.0)), G(*P(length - 3.6, 0.0)), 1.8, 1.5)
    c.part(blade, R_BLADE, base=2, hi=1, sh=1)
    tip = capsule(G(*P(length - 3.8, 0.0)), G(*P(length, 0.0)), 1.5, 0.5)
    c.part(tip, R_BLADE, base=3, hi=1, sh=0)
    whole = blade | tip
    # bright edge glint along the lower edge
    c.put(capsule(G(*P(2.2, 1.0)), G(*P(length - 4.8, 0.9)), 0.55, 0.5) & whole, R_BLADE['cols'][4])
    # rust patches
    if rust:
        for a, b, rx, ry in ((2.2, -0.5, 1.6, 0.95), (6.4, 0.6, 2.0, 0.85), (11.0, -0.4, 1.3, 0.85), (13.8, 0.3, 0.9, 0.6)):
            c.put(ellipse(*G(*P(a, b)), rx, ry) & whole, R_RUST['cols'][2])
        c.put(ellipse(*G(*P(6.6, 0.8)), 1.0, 0.5) & whole, R_RUST['cols'][3])
        c.put(ellipse(*G(*P(2.2, -0.8)), 0.8, 0.45) & whole, R_RUST['cols'][1])
        c.put(ellipse(*G(*P(11.2, -0.6)), 0.6, 0.4) & whole, R_RUST['cols'][1])
    # notches and a bent spot on the upper edge
    for a in (4.6, 8.8, 12.4):
        c.put(ellipse(*G(*P(a, 1.5)), 0.95, 0.8) & whole, hexc('#1d181c'))
    # crooked crossguard
    c.part(capsule(G(*P(0.2, -3.2)), G(*P(0.5, -0.2)), 1.15, 1.2), R_RUST, base=2, hi=1, sh=1)
    c.part(capsule(G(*P(0.5, 0.2)), G(*P(-0.2, 3.0)), 1.2, 1.05), R_RUST, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(*P(-0.2, 3.2)), 1.0, 1.0), R_RUST['cols'][3])
    c.fill(ellipse(*G(*P(0.2, -3.4)), 1.0, 1.0), R_RUST['cols'][1])


def draw_slash(c: Canvas, pivot, r_out, a0, a1, band=10.0, tones=2, step=8.0):
    """Dusty crescent sword smear between angles a0 and a1 (degrees, 0 = forward).
    r_out is one radius or a (r_start, r_end) pair: the outer edge then spirals from r_start at a0 to r_end at a1."""
    n = max(3, int(abs(a1 - a0) / step) + 2)

    def edge(t):
        rr = r_out if isinstance(r_out, (int, float)) else r_out[0] + (r_out[1] - r_out[0]) * t
        return rr * (0.97 - 0.12 * (1.0 - math.sin(math.pi * t)))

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
            c.fill(pk.poly(GS(pts)), col)


# ---------------------------------------------------------------------------
# Head
# ---------------------------------------------------------------------------

def draw_head(c: Canvas, B, head_tilt=0.0, look=0.0, bob=(0.0, 0.0), mouth=0, tails=(0.0, 0.0)):
    """Weathered sneering bandit: crimson bandana with knot tails, scowling brow, goatee."""
    centre = B(1.4 + bob[0], 25.0 + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    # 1. bandana knot tails behind the head (behind everything)
    tail_shapes = [
        ([(-6.8, -1.0), (-10.2, 0.2), (-13.8, -1.4), (-12.8, -2.4), (-10.0, -1.2), (-7.0, -2.2)], 2, 1),
        ([(-7.2, -2.4), (-10.4, -3.6), (-13.2, -6.4), (-12.0, -6.8), (-9.6, -4.6), (-6.8, -3.6)], 1, 0),
    ]
    for pts, base, hi in tail_shapes:
        warped = []
        for f, y in pts:
            d = min(1.0, max(0.0, (-7.0 - f) / 6.4))
            warped.append((f + tails[0] * d, y + tails[1] * d))
        c.part(round_poly(HP(warped), 0.0), R_CRIMSON, base=base, hi=hi, sh=1)

    # 2. face
    face = round_poly(HP([(0.0, 3.2), (4.4, 3.0), (5.8, 0.8), (6.2, -1.8), (5.0, -4.6), (2.4, -6.0),
                          (-0.8, -5.8), (-3.0, -3.2), (-2.8, 0.8)]), 0.15)
    c.part(face, R_SKIN, base=2, hi=1, sh=1, deep=1)
    # ear
    c.part(ellipse(*G(*H(-1.9, -0.8)), 1.35, 1.8), R_SKIN, base=1, hi=1, sh=1)
    c.fill(ellipse(*G(*H(-1.6, -0.8)), 0.6, 0.95), R_SKIN['cols'][0])

    # 3. stubble beard along the jaw and a short goatee
    beard = round_poly(HP([(-2.8, -1.8), (-0.8, -3.4), (2.0, -3.6), (4.9, -3.9), (5.3, -5.0), (2.6, -6.2),
                           (-0.8, -6.0), (-3.1, -3.8)]), 0.0) & face
    c.part(beard, R_HAIR, base=1, hi=1, sh=1)
    # stubble speckle on the cheek
    for fx, fy in ((0.4, -2.4), (1.0, -3.0), (-0.4, -3.0)):
        c.put(ellipse(*G(*H(fx, fy)), 0.45, 0.45) & face, R_HAIR['cols'][2])
    tuft = round_poly(HP([(1.6, -4.6), (3.8, -4.8), (3.4, -7.0), (2.2, -6.2)]), 0.0)
    c.part(tuft, R_HAIR, base=1, hi=1, sh=1)

    # 4. mouth: sneer line or open shout
    if mouth:
        mo = round_poly(HP([(2.2, -2.2), (5.0, -2.4), (4.7, -3.9), (2.5, -3.7)]), 0.0) & face
        c.fill(mo, hexc('#2a1014'))
        c.fill(pk.poly(HP([(2.8, -2.2), (4.6, -2.3), (4.5, -2.8), (2.9, -2.7)])) & face, hexc('#f4ead2'))
    else:
        c.fill(capsule(G(*H(2.3, -2.9)), G(*H(4.9, -3.3)), 0.55, 0.5) & face, hexc('#3a1318'))
        c.fill(ellipse(*G(*H(5.0, -3.5)), 0.6, 0.6) & face, hexc('#3a1318'))

    # 5. nose (big and crooked)
    nose = round_poly(HP([(4.8, 0.6), (6.4, -0.6), (7.0, -1.8), (6.2, -2.5), (5.0, -2.0), (4.6, -1.0)]), 0.0)
    c.part(nose, R_SKIN, base=3, hi=1, sh=1)
    c.fill(ellipse(*G(*H(6.1, -2.2)), 0.55, 0.45), R_SKIN['cols'][0])

    # 6. eye and angry brow
    ey = 0.45 - look
    eye = pk.poly(HP([(3.2, ey + 0.95), (4.9, ey + 1.0), (4.9, ey - 0.2), (3.4, ey - 0.2)])) & face
    c.fill(eye, hexc('#f2e7d0'))
    c.fill(pk.poly(HP([(3.9, ey + 0.9), (4.7, ey + 0.9), (4.7, ey - 0.1), (4.0, ey - 0.1)])) & face, hexc('#1c1216'))
    brow = capsule(G(*H(1.8, 2.05)), G(*H(5.2, 1.15)), 1.1, 0.95) & face
    c.part(brow, R_HAIR, base=0, hi=1, sh=0)
    # cheek highlight and a scar
    c.put(ellipse(*G(*H(2.3, -0.6)), 1.4, 1.0) & face, R_SKIN['cols'][3])
    c.put(capsule(G(*H(1.0, 0.4)), G(*H(2.1, -2.0)), 0.5, 0.5) & face, hexc('#9c4f3a'))

    # 7. crimson bandana cap over the skull
    bandana = round_poly(HP([(5.5, 3.2), (5.2, 5.6), (2.8, 7.6), (-1.2, 8.1), (-4.8, 6.5), (-6.9, 2.9),
                             (-7.4, -1.2), (-5.8, -4.0), (-4.0, -3.0), (-3.4, 0.4), (-1.6, 2.8), (1.4, 3.7),
                             (4.2, 3.8)]), 0.2)
    c.part(bandana, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    # cloth folds and rim band
    c.put(capsule(G(*H(3.6, 6.0)), G(*H(-3.2, 6.4)), 0.55, 0.55) & bandana, R_CRIMSON['cols'][4])
    c.put(capsule(G(*H(4.4, 4.4)), G(*H(0.4, 7.0)), 0.5, 0.5) & bandana, R_CRIMSON['cols'][1])
    c.put(capsule(G(*H(-2.6, 5.4)), G(*H(-5.6, 1.8)), 0.55, 0.55) & bandana, R_CRIMSON['cols'][1])
    c.put(capsule(G(*H(-3.4, 0.6)), G(*H(4.6, 3.3)), 0.5, 0.5) & bandana, R_CRIMSON['cols'][3])
    # knot at the back of the head
    knot = ellipse(*G(*H(-7.4, -1.8)), 2.1, 2.0)
    c.part(knot, R_CRIMSON, base=2, hi=1, sh=1)
    c.put(ellipse(*G(*H(-7.8, -1.2)), 0.9, 0.8) & knot, R_CRIMSON['cols'][4])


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

    # 1. sash tails behind the body, streaming back
    draw_back_tails(c, hip, lean, sway, pose.get('sash_wind', 0.0))

    # 2. legs (far leg first)
    draw_leg(c, hip, pose.get('back_ankle', (-6.4, ANKLE_H)), pose.get('back_pitch', 0.0), far=True, hip_dx=-1.9)
    draw_leg(c, hip, pose.get('front_ankle', (5.8, ANKLE_H)), pose.get('front_pitch', 0.0), far=False, hip_dx=1.7)

    # 3. torso (jerkin, baldric, sash wrap, belt, pouch) and neckerchief
    Bt = draw_torso(c, hip, lean)
    draw_neck(c, Bt)

    # 4. short ragged sash end hanging from the front hip knot
    draw_front_sash(c, hip, lean, sway)

    # 5. far shoulder: scrap-iron back plate, far arm, leather cap
    if pose.get('back_plate', True):
        draw_back_plate(c, B(-4.0, 17.4))
    far_sh = B(-2.2, 15.4)
    far_hand = pose.get('far_hand', FAR_IDLE)
    draw_arm(c, far_sh, far_hand, far=True, hand=True, glove=False, elbow_pref=pose.get('far_elbow', 'down'))
    draw_shoulder_cap(c, B(-3.8, 16.2 + pose.get('far_shoulder_dy', 0.0)), far=True)

    # 6. head
    draw_head(c, Bt, pose.get('head_tilt', 0.0), pose.get('look', 0.0), pose.get('head_bob', (0.0, 0.0)),
              pose.get('mouth', 0), pose.get('tails', (0.0, 0.0)))

    # 7. near arm, scrap-iron shoulder plate, smear, sword, gloved hand
    near_sh = B(3.4, 15.4)
    sword = pose.get('sword', (10.6, 27.6, -42.0))
    near_hand = pose.get('near_hand')
    if near_hand is None and sword is not None:
        near_hand = (sword[0], sword[1])
    if near_hand is None:
        near_hand = (11.0, 30.0)
    swing = pose.get('swing')
    near_elbow_key = pose.get('near_elbow', 'down')
    elbow = ik_pick(near_sh, near_hand, 9.4, 8.9, near_elbow_key)
    draw_arm(c, near_sh, near_hand, far=False, hand=False, elbow_pref=near_elbow_key)
    if pose.get('arm_band', True) and vlen(sub(near_hand, near_sh)) > 11.0:
        draw_arm_band(c, near_sh, elbow)
    draw_shoulder_cap(c, B(3.6, 16.2 + pose.get('near_shoulder_dy', 0.0)), far=False)
    if swing is not None:
        draw_slash(c, (swing['pivot'][0], swing['pivot'][1]), swing['r_out'], swing['a0'], swing['a1'],
                   swing.get('band', 10.0), swing.get('tones', 2))
    if sword is not None:
        draw_sword(c, (sword[0], sword[1]), sword[2])
        # fingerless glove wrapped around the grip
        hx, hy = near_hand
        c.part(ellipse(*G(hx + 0.3, hy + 0.1), 2.75, 2.65), R_LEATHER_DK, base=2, hi=1, sh=1)
        c.put(ellipse(*G(hx + 1.2, hy + 0.9), 1.0, 0.85), R_LEATHER['cols'][4])
        c.fill(ellipse(*G(hx + 1.6, hy - 1.2), 1.15, 0.95), R_SKIN['cols'][2])
        c.fill(ellipse(*G(hx + 2.6, hy - 0.9), 0.6, 0.6), R_SKIN['cols'][3])
    else:
        draw_arm(c, near_sh, near_hand, far=False, hand=True, glove=True, elbow_pref=near_elbow_key)
        draw_shoulder_cap(c, B(3.6, 16.2 + pose.get('near_shoulder_dy', 0.0)), far=False)

    c.outline(OUTLINE)
    return c


# ---------------------------------------------------------------------------
# Lying poses (dying / dead)
# ---------------------------------------------------------------------------

def build_lying(lift=0.0, breath=0.0, arm='chest', sword=None, mouth=0, eye_open=False, tails=(0.0, 0.0),
                spread=1.0) -> Canvas:
    """Bandit flat on his back on the floor after falling backward. Head to the LEFT (backward), feet to the right.
    The dropped sword lies on the floor in front of his legs, on the near side."""
    c = Canvas()
    y = lift
    HX = -5.0  # hip position along the floor

    # 1. crimson sash tails spread flat on the ground under the legs
    sa = pk.poly(GS([(HX + 3.5, 3.6 + y * 0.3), (HX + 9.5, 5.0), (HX + 16.5, 3.8), (HX + 22.1 * spread, 4.6),
                     (HX + 20.7 * spread, 2.8), (HX + 22.7 * spread, 1.8), (HX + 19.5, 1.6), (HX + 15.5, 2.6),
                     (HX + 9.5, 2.2), (HX + 4.5, 1.6)]))
    c.part(sa, R_CRIMSON, base=1, hi=1, sh=1)
    sb = pk.poly(GS([(HX + 2.5, 2.4 + y * 0.3), (HX + 7.5, 2.2), (HX + 12.5, 1.7), (HX + 18.1 * spread, 1.6),
                     (HX + 16.5, 2.6), (HX + 13.5, 3.4), (HX + 7.5, 3.6), (HX + 3.5, 3.8)]))
    c.part(sb, R_CRIMSON, base=0, hi=0, sh=1)

    # 2. legs (far leg almost straight, near leg bent over it)
    draw_leg(c, (HX, 9.6 + y), (HX + 22.0, 8.4 + y * 0.6), 96.0, far=True, knee=(HX + 10.5, 11.4 + y))
    draw_leg(c, (HX - 0.5, 8.4 + y), (HX + 16.5, 7.8 + y * 0.7), 102.0, far=False, knee=(HX + 8.3, 12.0 + y))

    # 3. torso lying on the back, chest up
    hip = (HX, 8.4 + breath * 0.3 + y)
    lean = -84.0
    Bt = draw_torso(c, hip, lean)

    # 4. far arm flung out beyond the head
    far_sh = Bt(-1.8, 15.8)
    wrist = (HX - 30.6, 5.4 + breath * 0.3 + y * 0.6)
    # sleeve, bare arm, wrapped wrist and open hand
    c.part(capsule(G(*far_sh), G(*lerp(far_sh, wrist, 0.46)), 3.6, 3.2), R_OCHRE, base=1, hi=1, sh=1)
    c.part(capsule(G(*lerp(far_sh, wrist, 0.4)), G(*wrist), 2.8, 2.3), R_SKIN, base=1, hi=1, sh=1)
    c.part(capsule(G(*lerp(far_sh, wrist, 0.76)), G(*lerp(far_sh, wrist, 0.9)), 2.5, 2.3), R_OCHRE, base=1, hi=1, sh=1)
    c.part(ellipse(*G(wrist[0] - 2.2, wrist[1]), 2.6, 2.5), R_SKIN, base=1, hi=1, sh=1)

    # 5. head resting on the ground, face up, bandana tails spread along the floor
    hd_tilt = 78.0 if not eye_open else 70.0
    draw_head(c, Bt, hd_tilt, 0.0, (0.0, 0.0), mouth, tails)

    # 6. near arm
    near_sh = Bt(3.6, 15.8)
    if arm == 'chest':
        target = (HX - 8.0, 12.6 + breath * 0.8 + y)
        draw_arm(c, near_sh, target, far=False, hand=True, glove=True, elbow_pref='down')
    elif arm == 'up':
        target = (HX - 13.6, 23.8 + y)
        draw_arm(c, near_sh, target, far=False, hand=True, glove=True, elbow_pref='up')
    else:  # 'ground' - arm flops across the body and down onto the floor
        target = (HX - 2.6, 5.0)
        draw_arm(c, near_sh, target, far=False, hand=True, glove=True, elbow_pref='down')
    draw_shoulder_cap(c, Bt(3.6, 21.2), far=False)

    # 7. dropped sword on the floor in front of his legs
    if sword is not None:
        draw_sword(c, (sword[0], sword[1]), sword[2])

    # keep the whole body and the dropped sword on the floor line (their outline lands one row lower)
    keep = np.ones((pk.H, pk.W), dtype=bool)
    keep[87:, :] = False
    c.a &= keep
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
