"""Realmbreakers — Bandit Archer enemy pixel-art frame builder (regular bandit skirmisher).

Style: modern detailed pixel art (Metal Slug energy), 1x logical pixel grid,
96x96 frame cell, 64 px visible height, feet anchor (48, 88).
Authored facing right; left-facing frames are mirrored copies.

Look (docs/ART_DIRECTION.md - Bandit design language and 4.2 Bandit ramp):
a lean, wiry skirmisher - mud-olive ragged hood with a floppy frayed peak and
a cowl over the shoulders, a deep red scarf wrapped over the nose, mouth and
neck with knot tails, a torn dirty ochre tunic under a short ragged leather
vest, a leather quiver with three fletched arrows on the back, a narrow
crimson waist sash, a belt with a skinning knife, bare wiry arms with ochre
wrist wraps, a leather bracer and one fingerless glove, ochre shin wraps and
slim worn boots, and a short recurve hunting bow of dark wood with a crimson
wrapped grip. No heavy plate.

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
FAR_IDLE = (4.2, 26.8)
HIP_H = 30.4
ANKLE_H = 5.6

R_LEATHER = ramp('#241a15', '#46322a', '#6b4d38', '#94704c', '#b8926a')      # vest, quiver, boots
R_LEATHER_DK = ramp('#1a1210', '#30221c', '#4a362b', '#68503d', '#86694f')   # straps, belt, bow grip
R_TROUSER = ramp('#231a16', '#3d2f27', '#5b4738', '#7b614b', '#9a7c5f')      # ragged trousers
R_CRIMSON = ramp('#34151c', '#66202c', '#8f2f3c', '#cf4a4a', '#ee7d6a')      # scarf, sash, bindings
R_OCHRE = ramp('#5a4020', '#8f6a32', '#c09447', '#e3bd6c', '#f7dfa1')        # tunic trim, wraps, fletching
R_SHIRT = ramp('#3a2a15', '#5c4420', '#82612f', '#a17c45', '#bb985a')        # torn ochre tunic
R_IRON = ramp('#1d2229', '#343c47', '#4c5561', '#8893a1', '#c3cedb')         # buckles, ring, studs
R_RUST = ramp('#3b1f14', '#6b361d', '#9c4f26', '#c9733a', '#e59a55')         # rust on the buckles
R_BLADE = ramp('#2a2c33', '#555a61', '#868d92', '#b8c0c3', '#e9eeee')        # iron arrowheads
R_SKIN = ramp('#70402c', '#a3684a', '#c98c63', '#e6b088', '#f8d2ad')         # weathered tan
R_HAIR = ramp('#1c1310', '#33211a', '#4b3022', '#65422d', '#7f573a')         # brows
R_HOOD = ramp('#1d1c18', '#33322a', '#4d4b3c', '#6b6852', '#8b876c')         # mud-olive ragged hood cloth
R_BOW = ramp('#2a1a12', '#4a2f1e', '#6e482b', '#94663e', '#b98a5c')          # dark hunting-bow wood
R_STRING = ramp('#8f8874', '#b8b09a', '#d9d1b8', '#efe8d2', '#fffaf0')       # bowstring, horn nocks
R_ARROW = ramp('#5a3c20', '#87602f', '#b88a4c', '#d9b174', '#f0d29a')        # arrow shafts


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
    """Slim ragged trouser leg, knee patch, ochre shin wraps, slim worn boot. pitch + = toe up."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, 12.8, 12.4, 'fwd')
    lb = 1 if far else 2
    trouser = R_TROUSER
    # thigh
    thigh = capsule(G(*hj), G(*knee), 4.0, 3.4)
    c.part(thigh, trouser, base=lb, hi=1, sh=1)
    mid = lerp(hj, knee, 0.55)
    c.put(ellipse(*G(mid[0] + 0.8, mid[1]), 0.7, 1.9) & thigh, trouser['cols'][1])
    # knee
    c.part(ellipse(*G(*knee), 3.3, 3.15), trouser, base=lb, hi=1, sh=1)
    if not far:
        # ochre cloth patch sewn over the knee, with two stitches
        patch = round_poly(GS([(knee[0] - 0.3, knee[1] + 1.9), (knee[0] + 2.4, knee[1] + 1.7),
                               (knee[0] + 2.7, knee[1] - 1.3), (knee[0] + 0.2, knee[1] - 2.0),
                               (knee[0] - 1.3, knee[1] + 0.1)]), 0.0)
        c.part(patch, R_OCHRE, base=1, hi=1, sh=1)
        c.fill(ellipse(*G(knee[0] + 1.3, knee[1] + 1.1), 0.45, 0.45), R_OCHRE['cols'][0])
        c.fill(ellipse(*G(knee[0] + 1.5, knee[1] - 0.9), 0.45, 0.45), R_OCHRE['cols'][0])
    # shin
    shin = capsule(G(*knee), G(*ankle), 3.35, 2.75)
    c.part(shin, trouser, base=lb, hi=1, sh=1)
    hem_pt = lerp(knee, ankle, 0.34)
    c.put(ellipse(*G(hem_pt[0] - 0.8, hem_pt[1] + 0.6), 0.9, 0.9) & shin, trouser['cols'][max(0, lb - 1)])
    # ochre shin wraps: three bands with dark gaps
    for t, b in ((0.46, 3.05), (0.64, 2.9), (0.81, 2.78)):
        a = lerp(knee, ankle, t)
        bpt = lerp(knee, ankle, t + 0.115)
        c.part(capsule(G(*a), G(*bpt), b, b - 0.1), R_OCHRE, base=lb, hi=1, sh=1)
    # loose wrap end flapping at the back of the calf
    wend = lerp(knee, ankle, 0.64)
    c.part(capsule(G(wend[0] - 2.2, wend[1] - 0.5), G(wend[0] - 4.4, wend[1] - 1.9), 0.9, 0.5), R_OCHRE, base=1, hi=1, sh=1)

    # slim worn boot: heel -> toe, pitched around the ankle
    pitch = math.radians(foot_pitch)

    def fpt(df, dh):
        x = df * math.cos(pitch) - dh * math.sin(pitch)
        y = df * math.sin(pitch) + dh * math.cos(pitch)
        return (ankle[0] + x, ankle[1] + y)

    boot = R_LEATHER_DK if far else R_LEATHER
    heel = fpt(-2.6, -1.8)
    toe = fpt(5.4, -1.9)
    foot = capsule(G(*heel), G(*toe), 2.35, 1.95)
    c.part(foot, boot, base=lb, hi=1, sh=1)
    # folded boot cuff
    cuff = capsule(G(*fpt(-2.0, 0.3)), G(*fpt(2.9, 0.2)), 2.4, 2.3)
    c.part(cuff, boot, base=lb, hi=1, sh=1)
    c.put(capsule(G(*fpt(-1.8, -0.9)), G(*fpt(2.7, -1.0)), 0.45, 0.45) & (cuff | foot), boot['cols'][max(0, lb - 1)])
    # sole
    sole = capsule(G(*fpt(-2.8, -2.95)), G(*fpt(5.6, -3.05)), 0.95, 0.85)
    c.fill(sole, hexc('#150d0c'))
    # toe scuff + ankle strap stud
    c.put(ellipse(*G(*fpt(4.4, -0.85)), 1.15, 0.75), boot['cols'][4 if not far else 3])
    c.put(ellipse(*G(*fpt(0.9, 0.4)), 0.65, 0.65), R_IRON['cols'][3 if not far else 2])


def draw_quiver(c: Canvas, hip, lean):
    """Leather quiver slung on the back, mouth behind the far shoulder, three fletched arrows poking out."""
    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))

    # arrows first: they fan up-back behind the far shoulder, between the hood cowl and the scarf tails
    base_pt = B(-7.0, 15.4)
    specs = [(-2.1, 6.1, R_OCHRE, 2), (-3.3, 5.6, R_STRING, 2), (-4.4, 4.5, R_OCHRE, 2), (-5.3, 3.2, R_CRIMSON, 2)]
    for dx, dy, ramp_, b_ in specs:
        tail = (base_pt[0] + dx, base_pt[1] + dy)
        c.part(capsule(G(*base_pt), G(*tail), 0.62, 0.62), R_ARROW, base=3, hi=1, sh=0)
        d = sub(tail, base_pt)
        L = vlen(d) or 1.0
        ux, uy = d[0] / L, d[1] / L
        nx, ny = -uy, ux
        for side in (1, -1):
            p1 = (tail[0] + nx * 1.35 * side - ux * 3.0, tail[1] + ny * 1.35 * side - uy * 3.0)
            p2 = (tail[0] + nx * 1.6 * side - ux * 0.2, tail[1] + ny * 1.6 * side - uy * 0.2)
            c.part(capsule(G(*p1), G(*p2), 0.85, 0.55), ramp_, base=b_, hi=1, sh=0)

    # quiver body slung on the back, mouth behind the far shoulder
    q = capsule(G(*B(-4.0, 0.5)), G(*B(-7.0, 15.4)), 2.4, 2.8)
    c.part(q, R_LEATHER, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-4.8, 1.5)), G(*B(-7.2, 12.6)), 0.5, 0.45) & q, R_LEATHER['cols'][1])
    c.put(capsule(G(*B(-3.3, 1.9)), G(*B(-6.1, 11.6)), 0.45, 0.45) & q, R_LEATHER['cols'][4])
    # crimson binding band at the mouth and one at the bottom
    rim = capsule(G(*B(-6.5, 13.8)), G(*B(-7.2, 16.2)), 3.05, 3.1)
    c.part(rim, R_CRIMSON, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(-8.4, 15.1)), G(*B(-5.9, 15.5)), 0.45, 0.45) & rim, R_CRIMSON['cols'][4])
    foot_band = capsule(G(*B(-3.7, 1.9)), G(*B(-4.2, 3.5)), 2.6, 2.7)
    c.part(foot_band, R_CRIMSON, base=1, hi=1, sh=1)
    # iron stud on the quiver body
    c.put(ellipse(*G(*B(-5.4, 9.0)), 0.7, 0.7) & q, R_IRON['cols'][4])


def draw_torso(c: Canvas, hip, lean):
    """Torn ochre tunic, short ragged leather vest, quiver strap, narrow crimson sash, belt and knife. Returns B."""
    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))

    # 1. torn ochre tunic (ragged hem below the belt)
    tunic = poly(GS([B(-4.6, -4.4), B(-3.4, -2.6), B(-2.4, -5.2), B(-0.8, -2.8), B(1.0, -5.4), B(2.4, -2.8),
                     B(4.2, -4.4), B(5.0, -1.0), B(5.9, 3.0), B(5.8, 9.0), B(4.8, 13.8), B(2.2, 16.6),
                     B(-2.4, 16.8), B(-5.0, 13.8), B(-5.9, 8.6), B(-5.6, 2.4)]))
    c.part(tunic, R_SHIRT, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-4.6, 9.0)), G(*B(-4.0, 3.4)), 0.5, 0.45) & tunic, R_SHIRT['cols'][0])
    c.put(capsule(G(*B(4.2, 12.0)), G(*B(4.4, 5.4)), 0.5, 0.45) & tunic, R_SHIRT['cols'][3])
    # torn hole at the side showing tanned skin
    c.part(ellipse(*G(*B(-3.9, 7.2)), 1.05, 1.35) & tunic, R_SKIN, base=1, hi=1, sh=1)

    # 2. short ragged leather vest, open at the chest, torn hem
    vest = poly(GS([B(-5.2, 2.4), B(-6.2, 8.0), B(-5.4, 13.2), B(-2.8, 16.4), B(0.2, 16.3), B(1.6, 13.0),
                    B(2.8, 9.6), B(2.2, 6.4), B(3.2, 3.6), B(1.8, 0.6), B(0.4, 2.6), B(-0.8, -0.6),
                    B(-2.2, 2.2), B(-3.8, 0.4), B(-4.6, 2.6)]))
    c.part(vest, R_LEATHER, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-2.6, 14.4)), G(*B(-3.4, 3.4)), 0.5, 0.5) & vest, R_LEATHER['cols'][1])
    c.put(ellipse(*G(*B(-1.2, 5.6)), 1.4, 1.1) & vest, R_LEATHER['cols'][3])
    c.put(ellipse(*G(*B(-1.0, 5.4)), 0.7, 0.55) & vest, R_LEATHER['cols'][4])
    c.put(capsule(G(*B(0.2, 16.2)), G(*B(2.4, 9.8)), 0.55, 0.55) & vest, R_LEATHER['cols'][4])
    c.put(capsule(G(*B(-4.6, 12.0)), G(*B(-5.0, 5.0)), 0.5, 0.5) & vest, R_LEATHER['cols'][4])
    # lacing at the vest's top corner
    for fy in (15.0, 13.6, 12.2):
        c.put(capsule(G(*B(0.4, fy)), G(*B(2.2, fy - 0.3)), 0.5, 0.5) & (vest | tunic), hexc('#3c281c'))

    # 3. quiver strap across the chest (far shoulder -> near hip) with a small iron ring
    strap = capsule(G(*B(-4.6, 15.6)), G(*B(4.6, 1.6)), 1.25, 1.25) & (vest | tunic)
    c.part(strap, R_LEATHER_DK, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(*B(1.4, 9.2)), 1.55, 1.55), R_IRON['cols'][2])
    c.fill(ellipse(*G(*B(1.4, 9.2)), 1.45, 1.45), R_IRON['cols'][3])
    c.fill(ellipse(*G(*B(1.4, 9.2)), 0.75, 0.75), hexc('#241a18'))

    # 4. narrow crimson waist sash (two wraps) and a short ragged tail at the near hip
    st = poly(GS([B(3.0, 2.2), B(5.2, 2.4), B(5.9, -1.2), B(5.0, -3.6), B(4.4, -1.2), B(3.6, -3.2), B(3.0, -0.4)]))
    c.part(st, R_CRIMSON, base=1, hi=1, sh=1)
    c.put(capsule(G(*B(4.0, 1.6)), G(*B(4.6, -2.4)), 0.45, 0.45) & st, R_CRIMSON['cols'][1])
    sash = poly(GS([B(-5.6, 1.0), B(5.9, 1.3), B(6.0, 4.0), B(-5.4, 3.8)]))
    c.part(sash, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-4.6, 2.4)), G(*B(5.4, 2.6)), 0.5, 0.5) & sash, R_CRIMSON['cols'][1])
    c.put(capsule(G(*B(-3.0, 3.2)), G(*B(3.0, 3.4)), 0.45, 0.45) & sash, R_CRIMSON['cols'][3])
    c.put(capsule(G(*B(4.8, 1.5)), G(*B(5.0, 3.8)), 0.55, 0.5) & sash, R_CRIMSON['cols'][4])

    # 5. belt with a plain iron buckle
    belt = poly(GS([B(-5.6, -2.2), B(5.4, -1.8), B(5.2, 1.0), B(-5.4, 0.6)]))
    c.part(belt, R_LEATHER_DK, base=2, hi=1, sh=1)
    buckle = poly(GS([B(1.4, -1.9), B(3.9, -1.7), B(3.7, 0.8), B(1.2, 0.6)]))
    c.part(buckle, R_IRON, base=2, hi=1, sh=1)
    c.fill(poly(GS([B(2.1, -1.1), B(3.2, -1.0), B(3.1, 0.0), B(2.0, -0.1)])), R_IRON['cols'][0])
    c.put(ellipse(*G(*B(3.2, 0.3)), 0.55, 0.45), R_RUST['cols'][2])

    # 6. skinning knife in a sheath on the back hip
    sheath = capsule(G(*B(-5.4, -0.6)), G(*B(-8.0, -5.8)), 1.15, 0.75)
    c.part(sheath, R_LEATHER_DK, base=1, hi=1, sh=1)
    c.put(capsule(G(*B(-5.8, -1.2)), G(*B(-7.6, -4.6)), 0.45, 0.4) & sheath, R_LEATHER_DK['cols'][3])
    hilt = capsule(G(*B(-5.2, 0.0)), G(*B(-4.2, 2.6)), 1.05, 0.95)
    c.part(hilt, R_OCHRE, base=1, hi=1, sh=1)
    c.put(ellipse(*G(*B(-4.5, 2.3)), 0.85, 0.7) & hilt, R_OCHRE['cols'][3])
    c.part(capsule(G(*B(-6.1, -0.2)), G(*B(-4.4, 0.3)), 0.75, 0.8), R_IRON, base=2, hi=1, sh=1)
    return B


def draw_scarf_tails(c: Canvas, hip, lean, sway=(0.0, 0.0), wind=0.0):
    """Crimson scarf knot at the back of the neck with two ragged tails streaming behind."""
    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))

    an = B(-2.4, 16.4)

    def T(f, h, d):
        return (an[0] + f + sway[0] * d - wind * d * 5.6, an[1] + h + sway[1] * d + wind * d * 2.2)

    # lower, shorter tail (darker, furthest back), streaming back and down
    tail_b = [(0.4, 0.0), (-1.8, -0.8), (-4.2, -2.8), (-6.2, -5.4), (-7.4, -4.6), (-6.6, -3.4), (-5.0, -1.6), (-2.4, -0.2), (0.4, 0.6)]
    mb = poly(GS([T(f, h, min(1.0, max(0.0, -f / 6.6))) for f, h in tail_b]))
    c.part(mb, R_CRIMSON, base=0, hi=0, sh=1)
    # upper, longer tail with a ragged tip, blowing back and dipping behind the shoulder blade
    tail_a = [(0.4, 1.2), (-2.4, 1.5), (-5.2, 0.6), (-8.2, -2.0), (-10.4, -5.6), (-9.2, -5.6), (-9.0, -7.2),
              (-7.8, -5.6), (-6.2, -5.8), (-5.2, -4.0), (-3.6, -2.4), (-1.4, -1.4), (0.4, -0.6)]
    ma = poly(GS([T(f, h, min(1.0, max(0.0, -f / 10.4))) for f, h in tail_a]))
    c.part(ma, R_CRIMSON, base=1, hi=1, sh=1)
    c.put(capsule(G(*T(-1.6, 1.1, 0.1)), G(*T(-8.2, -2.2, 0.8)), 0.45, 0.4) & ma, R_CRIMSON['cols'][3])
    # knot
    k = ellipse(*G(*an), 2.0, 1.9)
    c.part(k, R_CRIMSON, base=2, hi=1, sh=1)
    c.put(ellipse(*G(an[0] - 0.5, an[1] + 0.5), 0.9, 0.7) & k, R_CRIMSON['cols'][4])


def draw_arm(c: Canvas, shoulder, target, far=False, hand=True, sleeve=True, bracer=False, elbow_pref='down'):
    """Wiry bare arm with a short ragged shirt sleeve, ochre wrist wraps, optional leather bracer, fingerless glove."""
    elbow = ik_pick(shoulder, target, 9.6, 9.0, elbow_pref)
    lb = 1 if far else 2
    if sleeve:
        mid = lerp(shoulder, elbow, 0.50)
        slv = capsule(G(*shoulder), G(*mid), 3.3, 2.9)
        c.part(slv, R_SHIRT, base=lb, hi=1, sh=1)
        c.put(ellipse(*G(mid[0] - 1.4, mid[1] - 2.0), 0.8, 0.8) & slv, R_SHIRT['cols'][max(0, lb - 1)])
    else:
        mid = shoulder
    # upper arm
    c.part(capsule(G(*mid), G(*elbow), 2.55, 2.3), R_SKIN, base=lb, hi=1, sh=1)
    # elbow
    c.part(ellipse(*G(*elbow), 2.4, 2.25), R_SKIN, base=lb, hi=1, sh=1)
    # forearm
    wrist = lerp(elbow, target, 0.88)
    c.part(capsule(G(*elbow), G(*wrist), 2.4, 2.0), R_SKIN, base=lb, hi=1, sh=1)
    a0, a1 = lerp(elbow, wrist, 0.2), lerp(elbow, wrist, 0.48)
    c.put(capsule(G(a0[0] + 0.8, a0[1]), G(a1[0] + 0.8, a1[1]), 0.45, 0.4), R_SKIN['cols'][3 if not far else 2])
    if bracer:
        # stitched leather bracer on the upper forearm with two cord laces
        b0, b1 = lerp(elbow, wrist, 0.10), lerp(elbow, wrist, 0.62)
        br = capsule(G(*b0), G(*b1), 2.6, 2.35)
        c.part(br, R_LEATHER, base=lb, hi=1, sh=1)
        for t in (0.26, 0.48):
            q0, q1 = lerp(elbow, wrist, t), lerp(elbow, wrist, t + 0.05)
            c.put(capsule(G(q0[0] - 2.6, q0[1]), G(q1[0] + 2.6, q1[1]), 0.45, 0.45) & br, R_CRIMSON['cols'][2 if not far else 1])
        c.put(capsule(G(*lerp(b0, b1, 0.2)), G(*lerp(b0, b1, 0.8)), 0.42, 0.4) & br, R_LEATHER['cols'][4 if not far else 3])
    # ochre wrist wraps (two bands)
    for t, r in ((0.70, 2.45), (0.85, 2.3)):
        a = lerp(elbow, wrist, t)
        b = lerp(elbow, wrist, t + 0.12)
        c.part(capsule(G(*a), G(*b), r, r - 0.1), R_OCHRE, base=lb, hi=1, sh=1)
    if hand:
        # fingerless leather glove
        c.part(ellipse(*G(*target), 2.35, 2.25), R_LEATHER_DK, base=lb, hi=1, sh=1)
        c.put(ellipse(*G(target[0] + 0.8, target[1] + 0.7), 0.85, 0.7), R_LEATHER['cols'][3 if not far else 2])
        c.fill(ellipse(*G(target[0] + 1.9, target[1] - 0.4), 0.8, 0.75), R_SKIN['cols'][2 if not far else 1])
    return target


def draw_shoulder_rag(c: Canvas, pos, far=False):
    """Ragged hood-cloth drape over the shoulder with a jagged hem and one iron stud."""
    pts = [(pos[0] - 3.8, pos[1] + 1.6), (pos[0] - 2.8, pos[1] + 3.4), (pos[0] + 0.2, pos[1] + 3.8), (pos[0] + 3.6, pos[1] + 2.4),
           (pos[0] + 4.0, pos[1] - 0.4), (pos[0] + 2.6, pos[1] - 2.8), (pos[0] + 1.4, pos[1] - 1.2), (pos[0] + 0.2, pos[1] - 3.0),
           (pos[0] - 1.2, pos[1] - 1.4), (pos[0] - 2.6, pos[1] - 2.6)]
    m = poly(GS(pts))
    c.part(m, R_HOOD, base=1 if far else 2, hi=1, sh=1, deep=0 if far else 1)
    if not far:
        c.put(capsule(G(pos[0] - 2.4, pos[1] + 2.1), G(pos[0] + 2.6, pos[1] + 1.9), 0.55, 0.5) & m, R_HOOD['cols'][3])
        c.put(capsule(G(pos[0] + 0.2, pos[1] + 0.4), G(pos[0] + 0.4, pos[1] - 2.4), 0.5, 0.5) & m, R_HOOD['cols'][1])
        c.put(ellipse(*G(pos[0] + 2.0, pos[1] + 0.4), 0.7, 0.7) & m, R_IRON['cols'][4])


# ---------------------------------------------------------------------------
# Short recurve hunting bow and arrows
# ---------------------------------------------------------------------------

BOW_ARM_HALF = [(0.0, 2.4), (3.2, 2.15), (6.4, 1.25), (9.2, -0.7), (11.4, -2.2), (12.8, -2.9)]
BOW_NOCK_B = -2.9


def bow_nock(grip, angle_deg, pull=(0.0, 0.0)):
    """World point of the string nock for a bow at grip/angle with pull=(along limb, backward pull)."""
    u = pdir(angle_deg)
    s = (u[1], -u[0])
    a = pull[0]
    b = BOW_NOCK_B - pull[1]
    return (grip[0] + u[0] * a + s[0] * b, grip[1] + u[1] * a + s[1] * b)


def draw_arrow(c: Canvas, tail, angle_deg, length=16.0):
    """Single arrow: shaft from the tail along angle_deg, iron head at the tip, crimson and ochre vanes."""
    u = pdir(angle_deg)
    v = (-u[1], u[0])
    tip = (tail[0] + u[0] * length, tail[1] + u[1] * length)
    shaft_end = (tail[0] + u[0] * (length - 2.2), tail[1] + u[1] * (length - 2.2))
    c.part(capsule(G(*tail), G(*shaft_end), 0.68, 0.68), R_ARROW, base=3, hi=1, sh=0)
    c.part(capsule(G(*shaft_end), G(*tip), 1.2, 0.32), R_BLADE, base=3, hi=1, sh=0)
    for side, ramp_ in ((1, R_CRIMSON), (-1, R_OCHRE)):
        p1 = (tail[0] + u[0] * 0.9 + v[0] * 1.25 * side, tail[1] + u[1] * 0.9 + v[1] * 1.25 * side)
        p2 = (tail[0] + u[0] * 4.3 + v[0] * 1.35 * side, tail[1] + u[1] * 4.3 + v[1] * 1.35 * side)
        c.part(capsule(G(*p1), G(*p2), 1.0, 0.55), ramp_, base=2, hi=1, sh=0)


def draw_bow(c: Canvas, grip, angle_deg, pull=(0.0, 0.0), arrow=False, twang=False):
    """Short recurve hunting bow. grip in (f, h); angle 0 = upper limb forward, 90 = up.
    pull=(pa, pb): nock offset along the limbs and backward draw in px (0 = relaxed string).
    arrow=True draws a nocked arrow on the string; twang=True draws release vibration lines."""
    u = pdir(angle_deg)
    v = (u[1], -u[0])

    def P(a, b):
        return (grip[0] + u[0] * a + v[0] * b, grip[1] + u[1] * a + v[1] * b)

    upper = BOW_ARM_HALF
    lower = [(-a, b) for a, b in upper][::-1]
    pts = lower + upper[1:]
    radii = [0.72, 0.82, 0.95, 1.08, 1.2, 1.4, 1.2, 1.08, 0.95, 0.82, 0.72]
    stave = None
    for i in range(len(pts) - 1):
        seg = capsule(G(*P(*pts[i])), G(*P(*pts[i + 1])), radii[i], radii[i + 1])
        c.part(seg, R_BOW, base=2, hi=1, sh=1)
        stave = seg if stave is None else (stave | seg)
    # pale belly highlight along the front of both limbs
    c.put(capsule(G(*P(2.8, 2.55)), G(*P(8.6, 0.4)), 0.46, 0.4) & stave, R_BOW['cols'][4])
    c.put(capsule(G(*P(-2.8, 2.55)), G(*P(-8.6, 0.4)), 0.46, 0.4) & stave, R_BOW['cols'][4])
    # dark back shadow along the archer side
    c.put(capsule(G(*P(-6.0, -0.6)), G(*P(6.0, -0.6)), 0.42, 0.42) & stave, R_BOW['cols'][1])
    # horn nocks at the tips
    c.part(ellipse(*G(*P(*upper[-1])), 0.95, 0.95), R_STRING, base=2, hi=1, sh=1)
    c.part(ellipse(*G(*P(*lower[0])), 0.95, 0.95), R_STRING, base=2, hi=1, sh=1)

    # leather grip wrap with crimson cord
    grips = capsule(G(*P(-2.6, 2.4)), G(*P(2.6, 2.4)), 1.75, 1.75)
    c.part(grips, R_LEATHER_DK, base=2, hi=1, sh=1)
    for a in (-1.8, -0.6, 0.6, 1.8):
        c.put(capsule(G(*P(a - 0.2, 0.7)), G(*P(a + 0.2, 4.1)), 0.45, 0.45) & grips, R_CRIMSON['cols'][2])
    c.put(capsule(G(*P(-2.2, 3.3)), G(*P(2.2, 3.3)), 0.42, 0.42) & grips, R_LEATHER['cols'][4])

    # string
    nock = (pull[0], BOW_NOCK_B - pull[1])
    tip_u, tip_l = P(*pts[-1]), P(*pts[0])
    if not arrow:
        if twang:
            # vibration lines beside the released string (two chevrons behind the bow)
            for off, ln in ((1.6, 3.0), (3.0, 2.0)):
                c.part(capsule(G(*P(-ln, BOW_NOCK_B - off)), G(*P(0.0, BOW_NOCK_B - off - 0.5)), 0.36, 0.36), R_STRING, base=3, hi=1, sh=0)
                c.part(capsule(G(*P(0.0, BOW_NOCK_B - off - 0.5)), G(*P(ln, BOW_NOCK_B - off)), 0.36, 0.36), R_STRING, base=3, hi=1, sh=0)
        c.part(capsule(G(*tip_u), G(*P(*nock)), 0.42, 0.42), R_STRING, base=3, hi=1, sh=0)
        c.part(capsule(G(*P(*nock)), G(*tip_l), 0.42, 0.42), R_STRING, base=3, hi=1, sh=0)
    else:
        # drawn string: upper tip -> nock -> lower tip
        c.part(capsule(G(*tip_u), G(*P(*nock)), 0.45, 0.45), R_STRING, base=3, hi=1, sh=0)
        c.part(capsule(G(*P(*nock)), G(*tip_l), 0.45, 0.45), R_STRING, base=3, hi=1, sh=0)
        # nocked arrow: tail at the nock, shaft over the grip, iron head ahead of the bow
        na, nb = nock
        c.part(capsule(G(*P(na, nb)), G(*P(na, nb + 16.2)), 0.68, 0.68), R_ARROW, base=3, hi=1, sh=0)
        c.part(capsule(G(*P(na, nb + 16.0)), G(*P(na, nb + 18.4)), 1.25, 0.32), R_BLADE, base=3, hi=1, sh=0)
        # fletching vanes (crimson + ochre) near the tail
        c.part(capsule(G(*P(na + 1.2, nb + 1.0)), G(*P(na + 1.3, nb + 4.6)), 1.05, 0.55), R_CRIMSON, base=2, hi=1, sh=0)
        c.part(capsule(G(*P(na - 1.2, nb + 1.0)), G(*P(na - 1.3, nb + 4.6)), 1.05, 0.55), R_OCHRE, base=2, hi=1, sh=0)


# ---------------------------------------------------------------------------
# Head
# ---------------------------------------------------------------------------

def draw_head(c: Canvas, B, head_tilt=0.0, look=0.0, bob=(0.0, 0.0), peak=(0.0, 0.0), squint=1):
    """Mud-olive ragged hood with a floppy frayed peak and cowl; shadowed face with a scowling eye; crimson face scarf."""
    centre = B(1.2 + bob[0], 24.6 + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    px, py = peak
    # 1. hood cloth: covers the whole head, drooping frayed peak behind, cowl bottom on the shoulders
    hood = round_poly(HP([
        (5.6, 3.0), (5.4, 5.6), (3.4, 8.0), (-0.8, 8.9), (-4.8, 7.7), (-8.0, 4.8),
        (-10.4, 2.4), (-12.6 + px * 0.55, 1.8 + py * 0.5), (-14.8 + px, -0.4 + py),
        (-12.4 + px * 0.7, -1.0 + py * 0.6), (-11.6 + px * 0.45, -2.6 + py * 0.4),
        (-10.4 + px * 0.25, -1.6 + py * 0.2), (-8.6, -3.8), (-7.8, -6.4), (-4.2, -8.0),
        (0.0, -7.2), (3.6, -6.4), (5.4, -4.6), (5.9, -1.0)]), 0.25)
    c.part(hood, R_HOOD, base=2, hi=1, sh=1, deep=1)
    # cloth folds and highlights
    c.put(capsule(G(*H(3.8, 6.2)), G(*H(-3.0, 7.6)), 0.55, 0.5) & hood, R_HOOD['cols'][4])
    c.put(capsule(G(*H(4.4, 4.4)), G(*H(0.6, 7.2)), 0.5, 0.5) & hood, R_HOOD['cols'][1])
    c.put(capsule(G(*H(-3.6, 6.4)), G(*H(-9.6, 2.2 + py * 0.2)), 0.55, 0.5) & hood, R_HOOD['cols'][1])
    c.put(capsule(G(*H(-9.0, 3.4)), G(*H(-12.6 + px * 0.8, 0.6 + py * 0.7)), 0.45, 0.4) & hood, R_HOOD['cols'][3])
    c.put(capsule(G(*H(-2.6, -5.2)), G(*H(-5.4, -6.8)), 0.5, 0.5) & hood, R_HOOD['cols'][0])
    c.put(capsule(G(*H(1.8, 7.2)), G(*H(4.0, 5.4)), 0.45, 0.4) & hood, R_HOOD['cols'][4])
    c.put(capsule(G(*H(-1.0, -2.6)), G(*H(-1.6, -6.0)), 0.5, 0.45) & hood, R_HOOD['cols'][1])

    # 2. dark face opening
    opening = ellipse(*G(*H(2.4, -0.3)), 3.9, 5.1)
    c.fill(opening, hexc('#21131a'))

    # 3. face: upper face inside the opening, hood shadow across the brow and the back of the face
    face = round_poly(HP([(0.0, 3.6), (4.4, 3.5), (5.7, 1.6), (5.9, -0.6), (4.4, -2.2), (0.8, -2.4),
                          (-1.2, -0.8), (-1.2, 1.8)]), 0.15) & opening
    c.part(face, R_SKIN, base=2, hi=1, sh=1)
    # hood shadow across the brow and the back of the face
    c.put(capsule(G(*H(-0.4, 3.5)), G(*H(5.4, 3.2)), 1.0, 0.9) & face, R_SKIN['cols'][1])
    c.put(capsule(G(*H(-1.0, 1.0)), G(*H(-0.6, -1.6)), 1.05, 1.0) & face, R_SKIN['cols'][1])
    # lit cheek and nose bridge
    c.put(ellipse(*G(*H(3.4, 0.2)), 1.2, 0.6) & face, R_SKIN['cols'][3])
    c.put(capsule(G(*H(5.2, 1.5)), G(*H(5.6, -0.3)), 0.55, 0.55) & face, R_SKIN['cols'][4])

    # 4. eye and brow (squint=1: narrowed aiming eye, squint=0: wide alert eye)
    ey = 0.9 - look
    if squint:
        # narrowed aiming eye
        c.fill(poly(HP([(2.8, ey + 0.6), (5.0, ey + 0.7), (4.9, ey + 0.05), (3.0, ey - 0.05)])) & face, hexc('#f2e7d0'))
        c.fill(poly(HP([(3.9, ey + 0.75), (4.8, ey + 0.75), (4.7, ey + 0.1), (4.0, ey + 0.1)])) & face, hexc('#1c1216'))
        brow = capsule(G(*H(1.4, 2.45)), G(*H(5.6, 1.7)), 1.05, 0.9) & face
    else:
        # wide open alert eye
        c.fill(poly(HP([(2.7, ey + 1.1), (5.1, ey + 1.15), (5.1, ey - 0.15), (2.9, ey - 0.2)])) & face, hexc('#f2e7d0'))
        c.fill(poly(HP([(3.7, ey + 1.05), (4.7, ey + 1.05), (4.7, ey - 0.05), (3.8, ey - 0.05)])) & face, hexc('#1c1216'))
        c.fill(ellipse(*G(*H(4.3, ey + 0.72)), 0.32, 0.32) & face, hexc('#fffaf0'))
        brow = capsule(G(*H(1.4, 2.8)), G(*H(5.6, 2.45)), 1.0, 0.85) & face
    c.part(brow, R_HAIR, base=0, hi=1, sh=0)
    c.put(ellipse(*G(*H(2.0, 3.15)), 0.55, 0.3) & face, R_HAIR['cols'][2])  # brow nick (scar)

    # 5. crimson face scarf over nose, mouth, chin and neck, wrapped back around the skull
    scarf = round_poly(HP([(5.8, -0.9), (4.4, -0.5), (2.8, -0.8), (1.0, -1.2), (-1.2, -1.6), (-4.2, -2.4),
                           (-6.4, -4.6), (-4.6, -6.9), (-0.8, -7.7), (3.2, -6.7), (5.5, -4.8), (6.2, -2.6)]), 0.15)
    c.part(scarf, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    # folds: bright across the nose, dark under the cheek and along the neck
    c.put(capsule(G(*H(5.0, -1.4)), G(*H(0.6, -2.2)), 0.5, 0.45) & scarf, R_CRIMSON['cols'][4])
    c.put(capsule(G(*H(4.8, -3.0)), G(*H(1.4, -3.4)), 0.55, 0.5) & scarf, R_CRIMSON['cols'][1])
    c.put(capsule(G(*H(4.6, -4.2)), G(*H(-1.6, -4.6)), 0.55, 0.5) & scarf, R_CRIMSON['cols'][1])
    c.put(capsule(G(*H(-4.0, -6.4)), G(*H(3.6, -6.0)), 0.6, 0.55) & scarf, R_CRIMSON['cols'][0])
    c.put(ellipse(*G(*H(5.2, -2.2)), 0.75, 0.9) & scarf, R_CRIMSON['cols'][3])  # nose tip shape under the cloth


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

    # 1. scarf knot and tails behind the neck
    draw_scarf_tails(c, hip, lean, sway, pose.get('sash_wind', 0.0))

    # 2. quiver with arrows on the back
    if pose.get('quiver', True):
        draw_quiver(c, hip, lean)

    # 3. legs (far leg first)
    draw_leg(c, hip, pose.get('back_ankle', (-6.0, ANKLE_H)), pose.get('back_pitch', 0.0), far=True, hip_dx=-1.8)
    draw_leg(c, hip, pose.get('front_ankle', (5.4, ANKLE_H)), pose.get('front_pitch', 0.0), far=False, hip_dx=1.6)

    # 4. torso: tunic, ragged vest, quiver strap, sash, belt, knife
    Bt = draw_torso(c, hip, lean)

    # 5. near arm (sleeve, bracer, forearm; the hand is drawn over the bow grip)
    near_sh = B(3.2, 15.2)
    bow = pose.get('bow', (11.0, 28.0, 80.0))
    near_hand = pose.get('near_hand')
    if near_hand is None and bow is not None:
        near_hand = (bow[0], bow[1])
    if near_hand is None:
        near_hand = (10.6, 30.0)
    near_elbow_key = pose.get('near_elbow', 'down')
    draw_arm(c, near_sh, near_hand, far=False, hand=False, sleeve=True, bracer=True, elbow_pref=near_elbow_key)

    # 6. bow (stave, string, nocked arrow) and the gloved hand around the grip
    if bow is not None:
        draw_bow(c, (bow[0], bow[1]), bow[2], pull=pose.get('bow_pull', (0.0, 0.0)),
                 arrow=pose.get('bow_arrow', False), twang=pose.get('bow_twang', False))
        hx, hy = near_hand
        c.part(ellipse(*G(hx + 0.2, hy + 0.1), 2.45, 2.4), R_LEATHER_DK, base=2, hi=1, sh=1)
        c.put(ellipse(*G(hx + 1.0, hy + 0.8), 0.9, 0.75), R_LEATHER['cols'][4])
        c.fill(ellipse(*G(hx + 1.4, hy - 1.0), 1.0, 0.85), R_SKIN['cols'][2])
        c.fill(ellipse(*G(hx + 2.2, hy - 0.8), 0.55, 0.55), R_SKIN['cols'][3])

    # 7. far shoulder drape and far arm (behind the head unless it draws the string)
    far_sh = B(-2.0, 15.2)
    far_hand = pose.get('far_hand', FAR_IDLE)
    far_front = pose.get('far_front', False)
    if not far_front:
        draw_arm(c, far_sh, far_hand, far=True, hand=True, sleeve=True, bracer=False, elbow_pref=pose.get('far_elbow', 'down'))
    draw_shoulder_rag(c, B(-3.4, 16.0 + pose.get('far_shoulder_dy', 0.0)), far=True)

    # 8. near shoulder rag
    draw_shoulder_rag(c, B(3.4, 16.0 + pose.get('near_shoulder_dy', 0.0)), far=False)

    # 9. head: hood, shadowed face, scarf
    draw_head(c, Bt, pose.get('head_tilt', 0.0), pose.get('look', 0.0), pose.get('head_bob', (0.0, 0.0)),
              pose.get('peak', (0.0, 0.0)), pose.get('squint', 1))

    # 10. drawing hand in front of the face/scarf
    if far_front:
        draw_arm(c, far_sh, far_hand, far=True, hand=True, sleeve=True, bracer=False, elbow_pref=pose.get('far_elbow', 'down'))

    c.outline(OUTLINE)
    return c


# ---------------------------------------------------------------------------
# Lying poses (dying / dead)
# ---------------------------------------------------------------------------

def build_lying(lift=0.0, breath=0.0, arm='chest', bow=None, arrow=None, eye_open=False, tails=(0.0, 0.0),
                spread=1.0) -> Canvas:
    """Bandit Archer flat on his back on the floor after falling backward. Head to the LEFT (backward), feet to the right.
    The dropped bow and spent arrow lie on the floor in front of his legs, on the near side."""
    c = Canvas()
    y = lift
    HX = -5.5  # hip position along the floor
    HIP0 = -4.5  # hip of the old rig, kept so the cloth offsets mirror exactly

    def MX(f, sp=1.0):
        return HX - (f * sp - HIP0)

    # 1. crimson scarf tails spread flat on the ground beyond the head
    st = poly(GS([(MX(12.0), 4.0 + y * 0.3), (MX(17.0), 5.0), (MX(23.0, spread), 4.4), (MX(27.6, spread), 5.2),
                  (MX(26.6, spread), 3.6), (MX(28.4, spread), 2.6), (MX(24.6, spread), 2.2), (MX(20.0), 2.8),
                  (MX(15.0), 2.2), (MX(12.0), 2.6)]))
    c.part(st, R_CRIMSON, base=1, hi=1, sh=1)
    c.put(capsule(G(MX(15.0), 4.4), G(MX(24.0, spread), 4.0), 0.45, 0.4) & st, R_CRIMSON['cols'][3])

    # 2. legs (far leg almost straight, near leg bent over it)
    draw_leg(c, (HX, 9.2 + y), (HX + 22.0, 8.2 + y * 0.6), 96.0, far=True, knee=(HX + 10.5, 11.0 + y))
    draw_leg(c, (HX - 0.5, 8.0 + y), (HX + 16.5, 7.6 + y * 0.7), 102.0, far=False, knee=(HX + 8.3, 11.8 + y))

    # 3. torso lying on the back (quiver underneath, not visible)
    hip = (HX, 8.2 + breath * 0.3 + y)
    lean = -84.0
    Bt = draw_torso(c, hip, lean)

    # 4. far arm flung out beyond the head
    far_sh = Bt(-1.8, 15.8)
    wrist = (HX - 30.1, 5.4 + breath * 0.3 + y * 0.6)
    c.part(capsule(G(*far_sh), G(*lerp(far_sh, wrist, 0.46)), 3.2, 2.85), R_SHIRT, base=1, hi=1, sh=1)
    c.part(capsule(G(*lerp(far_sh, wrist, 0.40)), G(*wrist), 2.5, 2.05), R_SKIN, base=1, hi=1, sh=1)
    c.part(capsule(G(*lerp(far_sh, wrist, 0.72)), G(*lerp(far_sh, wrist, 0.88)), 2.3, 2.1), R_OCHRE, base=1, hi=1, sh=1)
    c.part(ellipse(*G(wrist[0] - 2.0, wrist[1]), 2.3, 2.2), R_LEATHER_DK, base=1, hi=1, sh=1)
    c.fill(ellipse(*G(wrist[0] - 3.4, wrist[1] - 0.2), 0.75, 0.7), R_SKIN['cols'][1])

    # 5. head resting on the ground, face up (hood peak squashed flat on the floor beyond the head)
    hd_tilt = 78.0 if not eye_open else 70.0
    peak = (3.6, 7.8) if not eye_open else (3.2, 7.2)
    draw_head(c, Bt, hd_tilt, 0.0, (0.0, 0.0), peak, 0 if eye_open else 1)

    # 6. near arm and shoulder drape
    near_sh = Bt(3.2, 15.8)
    if arm == 'chest':
        target = (HX - 8.4, 12.0 + breath * 0.8 + y)
        draw_arm(c, near_sh, target, far=False, hand=True, sleeve=True, bracer=True, elbow_pref='down')
    elif arm == 'up':
        target = (HX - 14.9, 23.6 + y)
        draw_arm(c, near_sh, target, far=False, hand=True, sleeve=True, bracer=True, elbow_pref='up')
    else:  # 'ground' - arm flops across the body and down onto the floor
        target = (HX - 2.8, 4.9)
        draw_arm(c, near_sh, target, far=False, hand=True, sleeve=True, bracer=True, elbow_pref='down')
    draw_shoulder_rag(c, Bt(3.4, 21.0), far=False)

    # 7. dropped bow and spent arrow on the floor in front of his legs
    if bow is not None:
        draw_bow(c, (bow[0], bow[1]), bow[2])
    if arrow is not None:
        draw_arrow(c, (arrow[0], arrow[1]), arrow[2], 15.0)

    # keep the whole body and the dropped bow on the floor line (their outline lands one row lower)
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
