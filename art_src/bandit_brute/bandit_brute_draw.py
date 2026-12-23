"""Realmbreakers — Bandit Brute enemy pixel-art frame builder (regular bandit heavy melee).

Style: modern detailed pixel art (Metal Slug energy), 1x logical pixel grid,
128x112 frame cell, 84 px visible height, feet anchor (64, 104).
Authored facing right; left-facing frames are mirrored copies.

Look (docs/ART_DIRECTION.md - Bandit design language, 3 Sprite table, 4.2 Bandit ramp):
a hulking bare-bellied bruiser - massive shoulders and arms, a huge bare belly
with a navel and scars, dark leather harness straps crossing on the chest with
an iron ring and rivets, a broken round wooden shield (iron rim, boss and
rivets, a big bite torn out of it) strapped on the far shoulder, a ragged dark
leather kilt under a heavy belt with a riveted iron buckle plate and a hanging
iron ring, a torn crimson cloth banner hanging in front, a torn crimson
armband on the near bicep, a rusted iron wrist manacle with a broken chain
link on the near wrist, ochre wrist wraps on the far arm, leather knee wraps,
ochre shin wraps, heavy boots with iron toe caps, a big shaved head with a
scalp scar, heavy brow, broken nose, gap-toothed jaw, cauliflower ear and a
crimson headband with knot tails, and a huge iron-bound wooden maul with iron
bands, studs and an end spike. No heavy plate armour.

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
FAR_IDLE = (-4.6, 38.0)
HIP_H = 38.5
ANKLE_H = 7.5

R_LEATHER = ramp('#241a15', '#46322a', '#6b4d38', '#94704c', '#b8926a')      # belt, boot leather
R_LEATHER_DK = ramp('#1a1210', '#30221c', '#4a362b', '#68503d', '#86694f')   # harness, kilt, straps
R_TROUSER = ramp('#231a16', '#3d2f27', '#5b4738', '#7b614b', '#9a7c5f')      # ragged trousers
R_CRIMSON = ramp('#34151c', '#66202c', '#8f2f3c', '#cf4a4a', '#ee7d6a')      # headband, cloth banner, armband
R_OCHRE = ramp('#5a4020', '#8f6a32', '#c09447', '#e3bd6c', '#f7dfa1')        # shin and wrist wraps
R_IRON = ramp('#1d2229', '#343c47', '#4c5561', '#8893a1', '#c3cedb')         # maul bands, buckle, manacle, shield rim
R_RUST = ramp('#3b1f14', '#6b361d', '#9c4f26', '#c9733a', '#e59a55')         # rust blooms
R_SKIN = ramp('#683523', '#9a5a3c', '#c07c56', '#dda07a', '#f2c29c')         # ruddy weathered tan
R_HAIR = ramp('#1c1310', '#33211a', '#4b3022', '#65422d', '#7f573a')         # stubble, scalp, brows
R_WOOD = ramp('#2c2018', '#4c3826', '#705338', '#96744f', '#b8976e')         # maul haft, head, shield planks
R_DUST = ramp('#4e4438', '#7a6c5a', '#a3947c', '#c9bca2', '#e9dfc8')         # slam dust
R_SMEAR = ramp('#6e4a2e', '#9b6e42', '#cfa56c', '#f0dcb4', '#fff6e0')        # dusty maul smear


# ---------------------------------------------------------------------------
# Geometry helpers: (forward, height) -> frame pixel coordinates
# ---------------------------------------------------------------------------

OX, OY = 64, 104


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
    """Thick ragged trouser leg, leather knee wrap, ochre shin wraps, heavy boot with an iron toe cap."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, 19.0, 18.5, 'fwd')
    lb = 1 if far else 2
    # thigh
    thigh = capsule(G(*hj), G(*knee), 8.6, 7.0)
    c.part(thigh, R_TROUSER, base=lb, hi=1, sh=1)
    mid = lerp(hj, knee, 0.55)
    c.put(ellipse(*G(mid[0] + 1.4, mid[1]), 1.1, 3.2) & thigh, R_TROUSER['cols'][1])
    # knee
    c.part(ellipse(*G(*knee), 6.9, 6.5), R_TROUSER, base=lb, hi=1, sh=1)
    if not far:
        # dark leather knee wrap with one iron stud
        wrap = round_poly(GS([(knee[0] - 4.6, knee[1] + 4.2), (knee[0] + 3.4, knee[1] + 4.8), (knee[0] + 6.8, knee[1] + 0.6),
                              (knee[0] + 5.2, knee[1] - 4.8), (knee[0] - 2.8, knee[1] - 4.4), (knee[0] - 6.2, knee[1] - 0.4)]), 0.2)
        c.part(wrap, R_LEATHER_DK, base=2, hi=1, sh=1, deep=1)
        c.put(capsule(G(knee[0] - 4.4, knee[1] + 2.0), G(knee[0] + 4.2, knee[1] + 2.8), 0.65, 0.6) & wrap, R_LEATHER_DK['cols'][4])
        c.put(capsule(G(knee[0] - 3.8, knee[1] - 1.6), G(knee[0] + 4.0, knee[1] - 1.0), 0.55, 0.5) & wrap, R_LEATHER_DK['cols'][0])
        c.fill(ellipse(*G(knee[0] + 2.0, knee[1] - 0.6), 1.2, 1.0) & wrap, R_IRON['cols'][3])
        c.fill(ellipse(*G(knee[0] + 2.0, knee[1] - 0.6), 0.55, 0.5) & wrap, R_IRON['cols'][0])
    # shin
    shin = capsule(G(*knee), G(*ankle), 6.8, 5.7)
    c.part(shin, R_TROUSER, base=lb, hi=1, sh=1)
    # ochre shin wraps: three bands with dark gaps
    for t, r in ((0.36, 6.3), (0.55, 6.05), (0.74, 5.8)):
        a = lerp(knee, ankle, t)
        b = lerp(knee, ankle, t + 0.12)
        c.part(capsule(G(*a), G(*b), r, r - 0.15), R_OCHRE, base=lb, hi=1, sh=1)
    # loose wrap end flapping at the back of the calf
    wend = lerp(knee, ankle, 0.55)
    c.part(capsule(G(wend[0] - 4.6, wend[1] - 0.8), G(wend[0] - 8.4, wend[1] - 3.4), 1.6, 0.8), R_OCHRE, base=1, hi=1, sh=1)

    # heavy boot: heel -> toe, pitched around the ankle
    pitch = math.radians(foot_pitch)

    def fpt(df, dh):
        x = df * math.cos(pitch) - dh * math.sin(pitch)
        y = df * math.sin(pitch) + dh * math.cos(pitch)
        return (ankle[0] + x, ankle[1] + y)

    boot = R_LEATHER_DK if far else R_LEATHER
    foot = capsule(G(*fpt(-5.0, -3.3)), G(*fpt(10.0, -3.6)), 4.5, 3.7)
    c.part(foot, boot, base=lb, hi=1, sh=1)
    cuff = capsule(G(*fpt(-3.8, 0.6)), G(*fpt(5.4, 0.3)), 4.8, 4.5)
    c.part(cuff, boot, base=lb, hi=1, sh=1)
    c.put(capsule(G(*fpt(-3.4, -1.4)), G(*fpt(5.0, -1.6)), 0.7, 0.7) & (cuff | foot), boot['cols'][max(0, lb - 1)])
    # iron toe cap with a highlight and a rust spot
    cap = ellipse(*G(*fpt(9.0, -3.2)), 3.9, 3.6) & foot
    c.part(cap, R_IRON, base=2, hi=1, sh=1)
    c.put(ellipse(*G(*fpt(9.8, -2.2)), 1.5, 1.0) & cap, R_IRON['cols'][4])
    c.put(ellipse(*G(*fpt(8.6, -4.2)), 1.2, 0.8) & cap, R_RUST['cols'][2])
    # thick sole
    sole = capsule(G(*fpt(-5.8, -5.9)), G(*fpt(10.6, -6.0)), 1.8, 1.6)
    c.fill(sole, hexc('#150d0c'))
    # iron heel plate + ankle stud
    c.put(ellipse(*G(*fpt(-3.0, -4.4)), 2.2, 1.5) & foot, R_IRON['cols'][2 if far else 3])
    c.put(ellipse(*G(*fpt(1.0, 0.8)), 1.1, 1.1), R_IRON['cols'][2 if far else 3])


def draw_broken_shield(c: Canvas, pos, r=10.0):
    """Broken round wooden shield strapped on the far shoulder: planks, iron rim, boss, rivets, a big chunk missing."""
    full = ellipse(*G(*pos), r, r)
    bite = ellipse(*G(pos[0] - r * 0.84, pos[1] + r * 0.50), r * 0.74, r * 0.72)
    bite2 = ellipse(*G(pos[0] - r * 0.30, pos[1] + r * 1.00), r * 0.44, r * 0.44)
    gap = bite | bite2
    shield = full & ~gap
    c.part(shield, R_WOOD, base=2, hi=1, sh=1, deep=1)
    # plank seams
    for fx in (-0.42, 0.12, 0.58):
        seam = capsule(G(pos[0] + fx * r - 2.4, pos[1] + r), G(pos[0] + fx * r + 2.4, pos[1] - r), 0.75, 0.75) & shield
        c.put(seam, R_WOOD['cols'][0])
    # wood grain highlight and an old dark stain
    c.put(capsule(G(pos[0] - r * 0.28, pos[1] + r * 0.72), G(pos[0] + r * 0.12, pos[1] + r * 0.50), 0.65, 0.6) & shield, R_WOOD['cols'][4])
    c.put(ellipse(*G(pos[0] + r * 0.44, pos[1] - r * 0.46), r * 0.30, r * 0.34) & shield, R_RUST['cols'][1])
    # iron rim ring (only where the shield still exists)
    ring = ellipse(*G(*pos), r + 0.7, r + 0.7) & ~ellipse(*G(*pos), r - 1.7, r - 1.7)
    rim = ring & shield
    c.part(rim, R_IRON, base=2, hi=1, sh=1)
    c.put(capsule(G(pos[0] + 1.0, pos[1] - r * 0.96), G(pos[0] + r * 0.62, pos[1] - r * 0.80), 0.85, 0.75) & rim, R_IRON['cols'][4])
    c.put(ellipse(*G(pos[0] - r * 0.40, pos[1] - r * 0.90), 1.8, 1.3) & rim, R_RUST['cols'][2])
    c.put(ellipse(*G(pos[0] + r * 0.30, pos[1] - r * 0.92), 1.4, 1.0) & rim, R_RUST['cols'][1])
    # rivets around the rim
    for ang in range(0, 360, 30):
        rr = math.radians(ang)
        pt = (pos[0] + math.cos(rr) * (r - 0.5), pos[1] + math.sin(rr) * (r - 0.5))
        c.fill(ellipse(*G(*pt), 0.95, 0.95) & rim, R_IRON['cols'][4])
    # iron boss dome in the centre + rivets
    c.part(ellipse(*G(*pos), 4.1, 4.1), R_IRON, base=2, hi=1, sh=1, deep=1)
    c.put(ellipse(*G(pos[0] + 1.3, pos[1] + 1.3), 1.9, 1.7), R_IRON['cols'][4])
    c.put(ellipse(*G(pos[0] - 1.3, pos[1] - 1.2), 1.7, 1.4), R_RUST['cols'][2])
    for ang in (45, 135, 225, 315):
        rr = math.radians(ang)
        c.fill(ellipse(*G(pos[0] + math.cos(rr) * 3.0, pos[1] + math.sin(rr) * 3.0), 0.6, 0.6), R_IRON['cols'][0])
    # pale splintered wood along the broken edge
    edge = (pk.dilate(gap) & full) & ~shield
    c.fill(edge, R_WOOD['cols'][4])
    c.fill((pk.dilate(gap) & full) & ~shield & ~edge, R_WOOD['cols'][3])


def draw_arm(c: Canvas, shoulder, target, far=False, hand=True, elbow_pref='down', armband=False, manacle=False):
    """Massive bare arm. Near arm: torn crimson armband + rusted iron manacle with a broken chain link.
    Far arm: ochre wrist wrap. Returns the hand point."""
    elbow = ik_pick(shoulder, target, 13.5, 12.5, elbow_pref)
    lb = 1 if far else 2
    # deltoid, upper arm
    c.part(capsule(G(*shoulder), G(*elbow), 6.6, 5.3), R_SKIN, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*shoulder), 6.9, 6.6), R_SKIN, base=lb, hi=1, sh=1)
    mid = lerp(shoulder, elbow, 0.55)
    c.put(capsule(G(shoulder[0] + 1.8, shoulder[1] - 1.2), G(mid[0] + 1.3, mid[1]), 1.1, 0.9), R_SKIN['cols'][3 if not far else 2])
    # elbow
    c.part(ellipse(*G(*elbow), 5.2, 4.9), R_SKIN, base=lb, hi=1, sh=1)
    # forearm
    wrist = lerp(elbow, target, 0.88)
    c.part(capsule(G(*elbow), G(*wrist), 5.3, 4.1), R_SKIN, base=lb, hi=1, sh=1)
    a0, a1 = lerp(elbow, wrist, 0.15), lerp(elbow, wrist, 0.5)
    c.put(capsule(G(a0[0] + 1.5, a0[1]), G(a1[0] + 1.3, a1[1]), 0.9, 0.8), R_SKIN['cols'][3 if not far else 2])
    if armband:
        # torn crimson armband on the bicep with a ragged end
        b0, b1 = lerp(shoulder, elbow, 0.42), lerp(shoulder, elbow, 0.66)
        band = capsule(G(*b0), G(*b1), 6.3, 5.9)
        c.part(band, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
        c.put(capsule(G(b0[0] + 1.2, b0[1]), G(b1[0] + 1.0, b1[1]), 0.6, 0.55) & band, R_CRIMSON['cols'][4])
        c.put(capsule(G(b0[0] - 1.4, b0[1]), G(b1[0] - 1.6, b1[1]), 0.6, 0.55) & band, R_CRIMSON['cols'][1])
        c.part(capsule(G(b1[0] - 3.4, b1[1] - 2.2), G(b1[0] - 7.6, b1[1] - 4.8), 1.5, 0.6), R_CRIMSON, base=1, hi=1, sh=1)
    if manacle:
        # rusted iron wrist manacle with rivets and a broken chain-link stub
        m0, m1 = lerp(elbow, wrist, 0.60), lerp(elbow, wrist, 0.86)
        mc = capsule(G(*m0), G(*m1), 4.8, 4.5)
        c.part(mc, R_IRON, base=2, hi=1, sh=1, deep=1)
        c.put(capsule(G(m0[0] + 1.6, m0[1]), G(m1[0] + 1.4, m1[1]), 0.6, 0.55) & mc, R_IRON['cols'][4])
        c.put(ellipse(*G(m0[0] - 1.0, m0[1] - 1.0), 1.3, 1.3) & mc, R_RUST['cols'][2])
        c.put(ellipse(*G(m1[0] - 2.4, m1[1] - 1.2), 1.1, 1.0) & mc, R_RUST['cols'][1])
        c.put(ellipse(*G(m0[0] + 0.6, m0[1] + 2.2), 0.8, 0.8) & mc, R_IRON['cols'][0])
        dl = (m1[0] - 3.0, m1[1] - 4.6)
        c.part(ellipse(*G(*dl), 2.2, 2.2), R_IRON, base=1, hi=1, sh=1)
        c.fill(ellipse(*G(*dl), 0.95, 0.95), hexc('#22161a'))
    else:
        # ochre wrist wrap on the far arm
        for t, r in ((0.66, 4.6), (0.82, 4.3)):
            a = lerp(elbow, wrist, t)
            b = lerp(elbow, wrist, t + 0.13)
            c.part(capsule(G(*a), G(*b), r, r - 0.15), R_OCHRE, base=1, hi=1, sh=1)
    if hand:
        c.part(ellipse(*G(*target), 5.6, 5.2), R_SKIN, base=lb, hi=1, sh=1)
        c.put(ellipse(*G(target[0] + 1.6, target[1] + 1.4), 2.0, 1.6), R_SKIN['cols'][3 if not far else 2])
        for dx in (1.2, 3.0):
            c.put(capsule(G(target[0] + dx, target[1] + 3.0), G(target[0] + dx + 0.3, target[1] + 1.0), 0.45, 0.45), R_SKIN['cols'][1])
    return target


def draw_torso(c: Canvas, hip, lean):
    """Bare massive torso, crossing leather harness, ragged kilt, heavy belt with an iron buckle plate. Returns B."""
    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))

    # 1. massive bare torso: thick lats, chest, big belly
    torso = round_poly(GS([B(-11.6, -4.4), B(-13.0, 2.0), B(-13.6, 9.0), B(-14.8, 16.5), B(-12.4, 22.6),
                           B(-6.0, 25.8), B(3.0, 26.2), B(10.8, 23.6), B(13.4, 18.0), B(14.2, 12.0),
                           B(15.8, 7.6), B(17.2, 2.6), B(15.4, -1.8), B(9.6, -4.8), B(0.0, -5.2), B(-8.4, -4.8)]), 0.3)
    c.part(torso, R_SKIN, base=2, hi=1, sh=1, deep=1)
    # shading: deep under-belly, back shadow, under-pec arc
    c.put(capsule(G(*B(-9.0, -3.2)), G(*B(11.6, -3.4)), 1.6, 1.5) & torso, R_SKIN['cols'][0])
    c.put(capsule(G(*B(-12.8, 12.4)), G(*B(-10.6, 21.0)), 1.2, 1.0) & torso, R_SKIN['cols'][1])
    c.put(capsule(G(*B(1.4, 13.0)), G(*B(13.0, 12.4)), 1.3, 1.1) & torso, R_SKIN['cols'][1])
    c.put(capsule(G(*B(-8.0, 20.6)), G(*B(-2.0, 23.6)), 1.0, 0.9) & torso, R_SKIN['cols'][3])   # trap highlight
    # lit chest and belly front rim
    c.put(ellipse(*G(*B(12.6, 4.8)), 2.6, 3.6) & torso, R_SKIN['cols'][3])
    c.put(capsule(G(*B(16.0, 7.0)), G(*B(16.2, 2.8)), 0.8, 0.7) & torso, R_SKIN['cols'][4])
    c.put(capsule(G(*B(6.6, 21.0)), G(*B(11.8, 19.4)), 0.9, 0.8) & torso, R_SKIN['cols'][3])     # pec highlight
    # chest hair
    for fx, fy in ((4.6, 17.4), (6.4, 16.4), (8.2, 17.8), (5.6, 19.2), (9.8, 16.2)):
        c.put(ellipse(*G(*B(fx, fy)), 0.95, 0.6) & torso, R_HAIR['cols'][2])
    # old scar across the belly, stretch marks, navel
    c.put(capsule(G(*B(1.8, 7.6)), G(*B(7.6, 5.2)), 0.7, 0.6) & torso, hexc('#9a4b38'))
    c.put(capsule(G(*B(9.4, 7.4)), G(*B(10.4, 5.6)), 0.55, 0.5) & torso, R_SKIN['cols'][1])
    c.put(capsule(G(*B(12.6, 8.6)), G(*B(13.4, 6.8)), 0.55, 0.5) & torso, R_SKIN['cols'][3])
    c.fill(ellipse(*G(*B(13.4, 2.4)), 0.85, 0.95) & torso, R_SKIN['cols'][0])

    # 2. dark leather harness: two straps crossing on the chest, rivets, iron ring
    sa = capsule(G(*B(-10.6, 23.4)), G(*B(11.8, 1.6)), 2.0, 2.0) & torso
    c.part(sa, R_LEATHER_DK, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(-9.8, 22.8)), G(*B(10.4, 2.8)), 0.5, 0.5) & sa, R_LEATHER_DK['cols'][4])
    sb = capsule(G(*B(9.8, 23.2)), G(*B(-3.4, 1.4)), 1.9, 1.9) & torso
    c.part(sb, R_LEATHER_DK, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(9.2, 22.6)), G(*B(-2.4, 2.2)), 0.5, 0.5) & sb, R_LEATHER_DK['cols'][4])
    straps = sa | sb
    # iron rivets along the first strap
    for t in (0.16, 0.40, 0.66, 0.86):
        p = lerp(B(-10.6, 23.4), B(11.8, 1.6), t)
        c.put(ellipse(*G(*p), 0.9, 0.9) & straps, R_IRON['cols'][4])
        c.fill(ellipse(*G(p[0], p[1] + 0.35), 0.4, 0.4) & straps, R_IRON['cols'][0])
    # iron ring where the straps cross
    cx = B(2.6, 11.0)
    ring_m = ellipse(*G(*cx), 3.3, 3.3)
    c.part(ring_m, R_IRON, base=2, hi=1, sh=1)
    hole = ellipse(*G(*cx), 1.7, 1.7)
    c.fill(hole, hexc('#2a1a18'))
    band_m = ring_m & ~hole
    c.fill(capsule(G(cx[0] - 2.2, cx[1] - 2.2), G(cx[0] - 0.6, cx[1] - 0.8), 0.55, 0.5) & band_m, R_IRON['cols'][4])
    c.fill(capsule(G(cx[0] + 0.4, cx[1] + 2.6), G(cx[0] + 2.4, cx[1] + 0.8), 0.6, 0.5) & band_m, R_RUST['cols'][2])

    # 3. ragged dark leather kilt hanging from the belt over the hips and thighs
    kilt = poly(GS([B(-13.4, 0.8), B(13.8, 1.2), B(14.4, -3.2), B(12.4, -8.6), B(10.0, -6.2), B(7.6, -10.6),
                    B(4.6, -7.0), B(1.6, -11.2), B(-1.8, -7.4), B(-5.0, -11.0), B(-8.0, -6.8), B(-11.0, -10.0),
                    B(-13.8, -5.4)]))
    c.part(kilt, R_LEATHER_DK, base=2, hi=1, sh=1, deep=1)
    for fx in (-9.0, -4.4, 0.4, 5.2, 9.6):
        c.put(capsule(G(*B(fx, 0.0)), G(*B(fx + 0.4, -7.6)), 0.65, 0.55) & kilt, R_LEATHER_DK['cols'][0])
    for fx in (-6.6, 2.6, 8.0):
        c.put(capsule(G(*B(fx, -0.8)), G(*B(fx + 0.2, -6.2)), 0.55, 0.5) & kilt, R_LEATHER_DK['cols'][4])

    # 4. heavy belt with studs, a big riveted iron buckle plate and a hanging iron ring
    belt = poly(GS([B(-13.2, -2.0), B(14.6, -1.6), B(14.8, 2.6), B(-13.0, 2.4)]))
    c.part(belt, R_LEATHER, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-12.4, 1.8)), G(*B(13.8, 2.2)), 0.65, 0.65) & belt, R_LEATHER['cols'][4])
    c.put(capsule(G(*B(-12.6, -1.2)), G(*B(14.0, -0.8)), 0.75, 0.75) & belt, R_LEATHER['cols'][0])
    for fx in (-10.6, -7.6, -4.4, -1.2):
        c.put(ellipse(*G(*B(fx, 0.4)), 0.95, 0.95) & belt, R_IRON['cols'][4])
    plate = round_poly(GS([B(4.2, -2.4), B(12.6, -2.2), B(13.0, 2.8), B(4.6, 3.0)]), 0.2)
    c.part(plate, R_IRON, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(4.8, 2.4)), G(*B(12.2, 2.2)), 0.65, 0.65) & plate, R_IRON['cols'][4])
    c.put(capsule(G(*B(4.8, -1.8)), G(*B(12.2, -1.6)), 0.65, 0.65) & plate, R_IRON['cols'][0])
    c.put(ellipse(*G(*B(9.8, -0.4)), 2.2, 1.5) & plate, R_RUST['cols'][2])
    c.put(ellipse(*G(*B(10.0, -0.1)), 1.0, 0.7) & plate, R_RUST['cols'][3])
    for rx, ry in ((5.6, 1.8), (11.6, 1.7), (5.8, -1.4), (11.4, -1.4)):
        c.fill(ellipse(*G(*B(rx, ry)), 0.65, 0.65) & plate, R_IRON['cols'][0])
    # hanging iron ring at the near hip
    ring = B(13.6, -3.6)
    c.part(ellipse(*G(*ring), 2.7, 2.7), R_IRON, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(*ring), 1.25, 1.25), hexc('#2a1a18'))
    c.put(ellipse(*G(ring[0] - 1.2, ring[1] + 1.4), 0.9, 0.8), R_IRON['cols'][4])
    return B


def draw_front_cloth(c: Canvas, hip, lean, sway=(0.0, 0.0)):
    """Torn crimson cloth banner hanging from the belt in front, with ragged tips."""
    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))
    an = B(6.8, 0.4)

    def T(f, h):
        d = min(1.0, max(0.0, -h / 15.0))
        return (an[0] + f + sway[0] * d, an[1] + h + sway[1] * d * 0.5)

    pts = [(-2.6, 0.8), (2.8, 1.0), (3.2, -4.6), (3.8, -9.6), (2.9, -13.2), (1.6, -11.0), (0.6, -15.6),
           (-0.6, -11.4), (-1.9, -13.8), (-2.6, -8.0), (-3.2, -3.6)]
    m = poly(GS([T(f, h) for f, h in pts]))
    c.part(m, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*T(-1.7, -1.0)), G(*T(-0.8, -11.0)), 0.65, 0.55) & m, R_CRIMSON['cols'][1])
    c.put(capsule(G(*T(1.4, -1.4)), G(*T(1.9, -9.4)), 0.6, 0.5) & m, R_CRIMSON['cols'][3])
    c.put(capsule(G(*T(-2.2, -1.2)), G(*T(-2.0, -7.0)), 0.5, 0.45) & m, R_CRIMSON['cols'][4])
    # cloth tab looped over the belt
    tab = capsule(G(*B(4.6, 0.6)), G(*B(9.0, 0.6)), 1.6, 1.6)
    c.part(tab, R_CRIMSON, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(5.0, 1.2)), G(*B(8.6, 1.2)), 0.45, 0.45) & tab, R_CRIMSON['cols'][4])


# ---------------------------------------------------------------------------
# Iron-bound wooden maul
# ---------------------------------------------------------------------------

def draw_maul(c: Canvas, grip, angle_deg):
    """Huge iron-bound wooden maul. grip in (f, h); angle 0 = head forward, 90 = up."""
    u = pdir(angle_deg)
    v = (-u[1], u[0])

    def P(a, b):
        return (grip[0] + u[0] * a + v[0] * b, grip[1] + u[1] * a + v[1] * b)

    # pommel: iron cap ring with rust and a highlight
    c.part(ellipse(*G(*P(-10.4, 0.0)), 2.9, 2.9), R_IRON, base=2, hi=1, sh=1, deep=1)
    c.put(ellipse(*G(*P(-10.8, 0.8)), 1.4, 1.2), R_IRON['cols'][4])
    c.put(ellipse(*G(*P(-10.0, -1.0)), 1.3, 1.1), R_RUST['cols'][2])
    # wooden haft
    haft = capsule(G(*P(-9.0, 0.0)), G(*P(20.0, 0.0)), 2.3, 2.9)
    c.part(haft, R_WOOD, base=2, hi=1, sh=1)
    c.put(capsule(G(*P(-6.0, 1.0)), G(*P(15.0, 1.2)), 0.6, 0.55) & haft, R_WOOD['cols'][4])
    c.put(capsule(G(*P(-5.0, -1.2)), G(*P(14.0, -1.3)), 0.6, 0.55) & haft, R_WOOD['cols'][1])
    # leather grip wrap with crimson cord
    gripm = capsule(G(*P(-7.6, 0.0)), G(*P(-1.2, 0.0)), 3.1, 3.2)
    c.part(gripm, R_LEATHER_DK, base=2, hi=1, sh=1)
    for a in (-6.4, -5.2, -4.0, -2.8, -1.8):
        c.put(capsule(G(*P(a - 0.25, -2.6)), G(*P(a + 0.25, 2.6)), 0.5, 0.5) & gripm, R_CRIMSON['cols'][2])
    c.put(capsule(G(*P(-6.8, 1.4)), G(*P(-1.8, 1.4)), 0.45, 0.45) & gripm, R_LEATHER['cols'][4])
    # iron bands along the haft
    for a in (6.5, 14.5):
        bd = capsule(G(*P(a - 0.9, 0.0)), G(*P(a + 0.9, 0.0)), 3.4, 3.6)
        c.part(bd, R_IRON, base=2, hi=1, sh=1, deep=1)
        c.put(ellipse(*G(*P(a, 1.6)), 0.7, 0.7) & bd, R_IRON['cols'][4])
        c.put(ellipse(*G(*P(a, -1.6)), 0.7, 0.7) & bd, R_RUST['cols'][2])
    # massive club head: fat wooden barrel with a rounded end
    head = capsule(G(*P(19.0, 0.0)), G(*P(27.0, 0.0)), 5.6, 6.7) | ellipse(*G(*P(26.6, 0.0)), 6.9, 7.0)
    c.part(head, R_WOOD, base=2, hi=1, sh=1, deep=1)
    # wood grain, split and knots
    c.put(capsule(G(*P(19.6, 2.2)), G(*P(30.0, 2.6)), 0.65, 0.6) & head, R_WOOD['cols'][4])
    c.put(capsule(G(*P(19.4, -2.4)), G(*P(29.6, -2.8)), 0.65, 0.6) & head, R_WOOD['cols'][1])
    c.put(capsule(G(*P(23.0, -0.6)), G(*P(26.2, 0.8)), 0.55, 0.5) & head, R_WOOD['cols'][0])
    c.put(ellipse(*G(*P(22.2, 4.4)), 2.2, 1.0) & head, R_WOOD['cols'][0])
    c.put(ellipse(*G(*P(19.4, 3.6)), 1.6, 1.0) & head, R_WOOD['cols'][3])
    # two iron bands wrapping the club head, with rivets and rust
    for a in (20.8, 25.6):
        bd = capsule(G(*P(a, -7.4)), G(*P(a, 7.4)), 1.5, 1.5) & head
        c.part(bd, R_IRON, base=2, hi=1, sh=1)
        c.put(capsule(G(*P(a + 0.5, -6.4)), G(*P(a + 0.5, 6.0)), 0.5, 0.5) & bd, R_IRON['cols'][4])
        c.put(ellipse(*G(*P(a, -4.6)), 1.1, 1.0) & bd, R_RUST['cols'][2])
        c.put(ellipse(*G(*P(a, 3.8)), 0.9, 0.9) & bd, R_RUST['cols'][1])
        for b_ in (-5.4, -1.8, 1.8, 5.4):
            c.fill(ellipse(*G(*P(a, b_)), 0.8, 0.8) & bd, R_IRON['cols'][0])
    # iron studs / short spikes on both sides of the head
    for a, b_, ln in ((21.6, 6.4, 3.0), (24.8, 6.6, 2.8), (21.6, -6.4, 3.0), (24.8, -6.6, 2.8)):
        sgn = 1 if b_ > 0 else -1
        c.part(capsule(G(*P(a, b_ - 0.9 * sgn)), G(*P(a, b_ + ln * sgn)), 1.8, 0.6), R_IRON, base=2, hi=1, sh=1)
    # iron end cap + spike at the very end of the club
    cap = capsule(G(*P(30.2, -5.2)), G(*P(30.2, 5.2)), 2.1, 2.1) & head
    c.part(cap, R_IRON, base=2, hi=1, sh=1, deep=1)
    c.put(ellipse(*G(*P(30.2, 2.0)), 1.0, 1.6) & cap, R_RUST['cols'][2])
    c.put(capsule(G(*P(30.2, -4.2)), G(*P(30.2, -1.2)), 0.55, 0.55) & cap, R_IRON['cols'][4])
    c.part(capsule(G(*P(31.2, 0.0)), G(*P(35.4, 0.0)), 2.1, 0.5), R_IRON, base=3, hi=1, sh=1)
    c.put(ellipse(*G(*P(32.6, 0.6)), 0.75, 0.6), R_IRON['cols'][4])
    c.put(ellipse(*G(*P(32.2, -0.7)), 0.8, 0.55), R_RUST['cols'][2])


def draw_slash(c: Canvas, pivot, r_out, a0, a1, band=15.0, tones=2, step=8.0):
    """Dusty crescent maul smear between angles a0 and a1 (degrees, 0 = forward, 90 = up)."""
    n = max(3, int(abs(a1 - a0) / step) + 2)

    def edge(t):
        return r_out * (0.97 - 0.10 * (1.0 - math.sin(math.pi * t)))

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


def draw_dust(c: Canvas, blobs, base=2):
    """Dust cloud: union of (f, h, r) puffs, shaded once with highlights and ground shadow."""
    if not blobs:
        return
    mask = None
    for f, h, r in blobs:
        e = ellipse(*G(f, h), r, r * 0.86)
        mask = e if mask is None else (mask | e)
    c.part(mask, R_DUST, base=base, hi=1, sh=1, deep=1)
    for f, h, r in blobs:
        if r >= 2.6:
            c.put(ellipse(*G(f + r * 0.15, h + r * 0.40), r * 0.45, r * 0.32) & mask, R_DUST['cols'][4 if base >= 2 else 3])
            c.put(ellipse(*G(f - r * 0.2, h - r * 0.46), r * 0.6, r * 0.3) & mask, R_DUST['cols'][0])


def draw_cracks(c: Canvas, lines):
    """Ground crack strokes: list of ((f0, h0), (f1, h1), width)."""
    for (f0, h0), (f1, h1), w in lines:
        c.fill(capsule(G(f0, h0), G(f1, h1), w, w * 0.75), hexc('#1d1416'))


# ---------------------------------------------------------------------------
# Head
# ---------------------------------------------------------------------------

def draw_head(c: Canvas, B, head_tilt=0.0, mouth=0, look=0.0, bob=(0.0, 0.0), tails=(0.0, 0.0)):
    """Huge brutal head: thick neck, shaved scalp with a scar, heavy brow, broken nose, gap-toothed jaw, big ear, crimson headband."""
    centre = B(2.4 + bob[0], 34.6 + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -head_tilt)
        return (centre[0] + r[0], centre[1] + r[1])

    def HP(points):
        return [G(*H(fx, fy)) for fx, fy in points]

    # 1. headband knot tails behind the head (behind everything)
    tail_shapes = [
        ([(-7.6, 5.4), (-11.4, 7.0), (-15.2, 5.2), (-14.2, 4.0), (-11.2, 5.6), (-7.8, 4.2)], 2, 1),
        ([(-8.0, 4.0), (-11.8, 2.8), (-15.0, -0.8), (-13.8, -1.2), (-11.2, 1.6), (-7.8, 2.6)], 1, 0),
    ]
    for pts, base, hi in tail_shapes:
        warped = []
        for f, y in pts:
            d = min(1.0, max(0.0, (-7.8 - f) / 7.2))
            warped.append((f + tails[0] * d, y + tails[1] * d))
        c.part(round_poly(HP(warped), 0.0), R_CRIMSON, base=base, hi=hi, sh=1)

    # 2. thick neck with a tendon highlight
    n0, n1 = B(0.6, 25.0), H(0.2, -7.4)
    c.part(capsule(G(*n0), G(*n1), 7.2, 6.8), R_SKIN, base=1, hi=1, sh=1)
    c.put(capsule(G(n0[0] + 2.6, n0[1]), G(n1[0] + 2.4, n1[1] + 2.0), 0.9, 0.8), R_SKIN['cols'][3])
    c.put(capsule(G(n0[0] - 2.6, n0[1]), G(n1[0] - 2.2, n1[1] + 2.0), 0.9, 0.8), R_SKIN['cols'][0])

    # 3. massive skull and jutting jaw
    skull = ellipse(*G(*H(0.8, 1.0)), 8.4, 8.8)
    jaw = round_poly(HP([(-3.4, -3.6), (0.6, -6.6), (5.6, -7.4), (8.8, -5.8), (9.4, -3.0), (8.0, -0.4), (3.0, 1.0), (-2.6, 0.2)]), 0.25)
    head = skull | jaw
    c.part(head, R_SKIN, base=2, hi=1, sh=1, deep=1)
    # back-of-the-head shadow
    c.put(capsule(G(*H(-4.0, 1.4)), G(*H(-3.2, -4.2)), 1.6, 1.5) & head, R_SKIN['cols'][1])

    # 4. shaved scalp above the headband: dark stubble, speckles and a pale scar
    scalp = round_poly(HP([(-7.4, 4.2), (-6.2, 7.6), (-2.2, 10.0), (2.6, 9.6), (6.6, 6.6), (7.4, 4.6)]), 0.2) & head
    c.part(scalp, R_HAIR, base=1, hi=1, sh=1)
    c.put(capsule(G(*H(-4.8, 6.6)), G(*H(-1.2, 9.0)), 0.7, 0.6) & scalp, R_HAIR['cols'][3])
    for fx, fy in ((-4.6, 6.6), (-2.6, 8.0), (-0.2, 7.4), (1.8, 8.4), (3.8, 7.2), (-5.2, 5.2)):
        c.put(ellipse(*G(*H(fx, fy)), 0.55, 0.45) & scalp, R_HAIR['cols'][2])
    c.put(capsule(G(*H(0.2, 9.0)), G(*H(3.4, 6.6)), 0.6, 0.5) & head, hexc('#e9b999'))

    # 5. ear (big and lumpy)
    ear = ellipse(*G(*H(-3.6, -1.0)), 2.9, 3.4)
    c.part(ear, R_SKIN, base=1, hi=1, sh=1)
    c.fill(ellipse(*G(*H(-3.2, -0.8)), 1.3, 1.9), R_SKIN['cols'][0])
    c.put(ellipse(*G(*H(-4.2, 0.2)), 1.2, 1.2) & ear, R_SKIN['cols'][2])
    c.put(ellipse(*G(*H(-4.0, -2.4)), 1.2, 0.9) & ear, R_SKIN['cols'][2])

    # 6. heavy brow ridge with a deep eye socket shadow, small angry eye
    c.put(ellipse(*G(*H(5.6, 1.9)), 3.6, 1.9) & head, R_SKIN['cols'][1])
    brow_m = capsule(G(*H(1.8, 3.5)), G(*H(8.8, 2.5)), 1.75, 1.4)
    c.part(brow_m, R_SKIN, base=3, hi=1, sh=1)
    c.put(capsule(G(*H(2.2, 3.0)), G(*H(8.6, 2.1)), 0.6, 0.5) & brow_m, R_SKIN['cols'][1])
    c.part(capsule(G(*H(2.8, 3.4)), G(*H(8.6, 2.4)), 0.85, 0.7) & brow_m, R_HAIR, base=0, hi=1, sh=0)
    ey = 1.35 - look
    c.fill(poly(HP([(4.4, ey + 0.55), (6.7, ey + 0.68), (6.6, ey - 0.15), (4.6, ey - 0.2)])) & head, hexc('#f2e7d0'))
    c.fill(poly(HP([(5.5, ey + 0.62), (6.6, ey + 0.66), (6.5, ey - 0.15), (5.6, ey - 0.15)])) & head, hexc('#1c1216'))
    c.put(capsule(G(*H(4.2, ey + 0.85)), G(*H(6.9, ey + 0.95)), 0.45, 0.45) & head, R_SKIN['cols'][0])
    # frown crease between the brows
    c.put(capsule(G(*H(4.8, 3.6)), G(*H(5.4, 2.9)), 0.5, 0.45) & head, R_SKIN['cols'][1])

    # 7. big broken nose, cheek highlight and scar
    nose = round_poly(HP([(6.8, 2.2), (8.7, 1.4), (10.0, -0.2), (9.8, -1.6), (8.4, -1.9), (7.0, -1.0), (6.2, 0.4)]), 0.2) & head
    c.part(nose, R_SKIN, base=3, hi=1, sh=1)
    c.fill(ellipse(*G(*H(8.9, -1.5)), 0.8, 0.55) & head, R_SKIN['cols'][0])
    c.put(capsule(G(*H(7.4, 2.0)), G(*H(9.2, 0.2)), 0.5, 0.45) & nose, R_SKIN['cols'][1])
    c.put(capsule(G(*H(8.4, 1.2)), G(*H(9.2, -0.4)), 0.55, 0.5) & nose, hexc('#c96a58'))
    c.put(ellipse(*G(*H(7.6, 2.0)), 0.7, 0.6) & nose, R_SKIN['cols'][4])
    c.put(ellipse(*G(*H(4.4, 0.0)), 2.4, 1.4) & head, R_SKIN['cols'][3])
    c.put(capsule(G(*H(2.4, 1.0)), G(*H(4.6, -2.8)), 0.6, 0.5) & head, hexc('#8f4736'))

    # 8. mouth: grim gap-toothed line, or wide open roar
    if mouth:
        mo = round_poly(HP([(4.6, -2.1), (9.6, -2.4), (9.2, -5.2), (5.0, -5.0)]), 0.2) & head
        c.fill(mo, hexc('#2a1014'))
        for fx0, fx1 in ((5.2, 6.2), (7.4, 8.4)):
            c.fill(poly(HP([(fx0, -2.25), (fx1, -2.3), (fx1 - 0.1, -3.0), (fx0 + 0.1, -2.95)])) & mo, hexc('#f4ead2'))
        c.fill(poly(HP([(8.2, -4.2), (9.0, -4.1), (8.9, -4.85), (8.2, -4.75)])) & mo, hexc('#f4ead2'))
        c.fill(ellipse(*G(*H(6.9, -4.5)), 1.7, 0.85) & mo, hexc('#8f2f3c'))
        c.put(capsule(G(*H(5.0, -1.9)), G(*H(9.4, -2.2)), 0.6, 0.55) & head, R_SKIN['cols'][1])
    else:
        c.fill(capsule(G(*H(4.8, -3.2)), G(*H(9.6, -3.7)), 0.78, 0.68) & head, hexc('#3a1318'))
        c.put(ellipse(*G(*H(9.6, -3.9)), 0.85, 0.75) & head, hexc('#3a1318'))
        # chipped teeth poking over the lower lip
        c.fill(poly(HP([(5.6, -2.9), (6.5, -3.0), (6.4, -4.2), (5.8, -3.9)])) & head, hexc('#f4ead2'))
        c.fill(poly(HP([(7.6, -3.1), (8.3, -3.15), (8.2, -3.8), (7.65, -3.7)])) & head, hexc('#f4ead2'))
        # jutting lower lip
        c.put(capsule(G(*H(6.2, -5.0)), G(*H(9.2, -5.2)), 0.8, 0.7) & head, R_SKIN['cols'][3])
        c.put(ellipse(*G(*H(2.4, -4.6)), 1.6, 1.3) & head, R_SKIN['cols'][1])   # jaw shadow
    # stubble across the jaw and chin
    stub = round_poly(HP([(-3.0, -2.2), (-1.0, -5.4), (2.6, -7.4), (6.6, -7.8), (9.2, -5.6), (8.2, -5.0),
                          (4.6, -5.8), (1.0, -4.2), (-1.6, -1.2)]), 0.1) & head
    c.put(stub, R_HAIR['cols'][1])
    for fx, fy in ((0.2, -4.8), (1.8, -6.0), (3.4, -6.8), (5.6, -7.1), (-1.2, -3.6)):
        c.put(ellipse(*G(*H(fx, fy)), 0.5, 0.45) & head, R_HAIR['cols'][2])

    # 9. crimson headband across the forehead, knot at the back
    band = round_poly(HP([(-8.2, 5.6), (-2.0, 6.0), (4.6, 5.6), (8.6, 4.4), (8.8, 2.8), (4.4, 3.8), (-2.0, 4.2), (-8.4, 3.8)]), 0.2)
    c.part(band, R_CRIMSON, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*H(-6.6, 5.2)), G(*H(5.0, 4.8)), 0.6, 0.55) & band, R_CRIMSON['cols'][4])
    c.put(capsule(G(*H(-7.4, 4.2)), G(*H(6.6, 3.6)), 0.6, 0.55) & band, R_CRIMSON['cols'][1])
    c.put(capsule(G(*H(1.4, 5.6)), G(*H(2.0, 3.2)), 0.55, 0.5) & band, R_CRIMSON['cols'][1])
    c.put(capsule(G(*H(5.2, 5.2)), G(*H(5.6, 3.6)), 0.55, 0.5) & band, R_CRIMSON['cols'][1])
    knot = ellipse(*G(*H(-8.2, 4.6)), 2.5, 2.4)
    c.part(knot, R_CRIMSON, base=2, hi=1, sh=1)
    c.put(ellipse(*G(*H(-8.6, 5.2)), 1.1, 0.9) & knot, R_CRIMSON['cols'][4])
    c.put(ellipse(*G(*H(-7.8, 3.8)), 1.0, 0.8) & knot, R_CRIMSON['cols'][1])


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

    # 1. broken shield strapped on the far shoulder (behind everything)
    if pose.get('shield', True):
        draw_broken_shield(c, B(-12.0, 22.6 + pose.get('far_shoulder_dy', 0.0)))

    # 2. far arm behind the body, unless it reaches the haft in front (two-handed attacks)
    far_sh = B(-9.6, 21.6)
    far_hand = pose.get('far_hand', FAR_IDLE)
    far_front = pose.get('far_front', False)
    if not far_front:
        draw_arm(c, far_sh, far_hand, far=True, hand=True, elbow_pref=pose.get('far_elbow', 'down'))

    # 3. legs (far leg first)
    draw_leg(c, hip, pose.get('back_ankle', (-11.5, ANKLE_H)), pose.get('back_pitch', 0.0), far=True, hip_dx=-5.6,
             knee=pose.get('back_knee'))
    draw_leg(c, hip, pose.get('front_ankle', (11.0, ANKLE_H)), pose.get('front_pitch', 0.0), far=False, hip_dx=5.2,
             knee=pose.get('front_knee'))

    # 4. torso: bare body, harness, kilt, belt, buckle plate
    Bt = draw_torso(c, hip, lean)

    # 5. torn crimson cloth banner hanging from the belt
    draw_front_cloth(c, hip, lean, sway)

    # 6. near arm (no hand yet) with the torn armband and the iron wrist manacle
    near_sh = B(11.6, 21.4)
    maul = pose.get('maul', (15.0, 35.0, -67.0))
    near_hand = pose.get('near_hand')
    if near_hand is None and maul is not None:
        near_hand = (maul[0], maul[1])
    if near_hand is None:
        near_hand = (15.0, 36.0)
    near_elbow_key = pose.get('near_elbow', 'down')
    draw_arm(c, near_sh, near_hand, far=False, hand=False, elbow_pref=near_elbow_key, armband=True, manacle=True)

    # 7. smear, maul, the far hand on the haft (two-handed), and the near fist wrapped round the grip
    swell = pose.get('swing')
    if swell is not None:
        draw_slash(c, (swell['pivot'][0], swell['pivot'][1]), swell['r_out'], swell['a0'], swell['a1'],
                   swell.get('band', 15.0), swell.get('tones', 2))
    if maul is not None:
        draw_maul(c, (maul[0], maul[1]), maul[2])
    if far_front:
        draw_arm(c, far_sh, far_hand, far=True, hand=True, elbow_pref=pose.get('far_elbow', 'down'))
    hx, hy = near_hand
    c.part(ellipse(*G(hx + 0.2, hy + 0.2), 5.5, 5.2), R_SKIN, base=2, hi=1, sh=1)
    c.put(ellipse(*G(hx + 1.6, hy + 1.6), 2.0, 1.5), R_SKIN['cols'][3])
    for dx in (-2.0, 0.0, 2.0):
        c.put(capsule(G(hx + dx, hy + 3.6), G(hx + dx + 0.4, hy + 0.6), 0.45, 0.45), R_SKIN['cols'][1])

    # 8. head
    draw_head(c, Bt, pose.get('head_tilt', 0.0), pose.get('mouth', 0), pose.get('look', 0.0),
              pose.get('head_bob', (0.0, 0.0)), pose.get('tails', (0.0, 0.0)))

    # 9. ground slam effects: cracks and dust in front of the body
    if pose.get('cracks'):
        draw_cracks(c, pose['cracks'])
    if pose.get('dust'):
        draw_dust(c, pose['dust'])

    c.outline(OUTLINE)
    return c


# ---------------------------------------------------------------------------
# Lying pose (dead): fallen face-down, the belly resting on the ground
# ---------------------------------------------------------------------------

def build_lying(lift=0.0, breath=0.0, arm='fwd', mouth=0, maul=None, dust=None, cracks=None, tails=(0.0, 0.0)) -> Canvas:
    """Bandit Brute fallen face-down on the ground. Head to the right (forward), feet to the left."""
    c = Canvas()
    y = lift

    # 1. ground cracks and the dust cloud kicked up under the falling body (behind it)
    if cracks:
        draw_cracks(c, cracks)
    if dust:
        draw_dust(c, dust)
    if maul is not None:
        draw_maul(c, (maul[0], maul[1]), maul[2])

    # 2. legs stretched out back to the left (far first)
    draw_leg(c, (-8.0, 16.0 + y * 0.5), (-41.0, 8.2 + y * 0.3), 155.0, far=True, knee=(-26.0, 12.6 + y * 0.6))
    draw_leg(c, (-7.2, 14.6 + y * 0.5), (-37.5, 7.6 + y * 0.3), 165.0, far=False, knee=(-23.0, 14.4 + y * 0.7))

    # 3. torso prone: belly on the ground, back up
    hip = (-7.2, 17.4 + breath * 0.25 + y)
    lean = 92.0
    Bt = draw_torso(c, hip, lean)

    # 4. far arm thrown out forward beside the head
    far_sh = Bt(-9.6, 21.6)
    draw_arm(c, far_sh, (37.0, 7.0 + y * 0.5), far=True, hand=True, elbow_pref='down')

    # 5. head resting on the cheek: face down, crown forward, headband up
    draw_head(c, Bt, -90.0, mouth, 0.0, (0.0, 0.0), tails)

    # 6. near arm: stretched forward on the ground, or folded back along the body
    near_sh = Bt(11.6, 21.4)
    if arm == 'fwd':
        # arm stretched out flat on the ground ahead of him (elbow slightly up so it does not sink through the floor)
        target = (38.2, 6.9 + y * 0.5)
        draw_arm(c, near_sh, target, far=False, hand=True, elbow_pref='up', armband=True, manacle=True)
    else:
        target = (10.0, 5.0)
        draw_arm(c, near_sh, target, far=False, hand=True, elbow_pref='up', armband=True, manacle=True)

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
