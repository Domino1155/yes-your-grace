"""Realmbreakers — Civilian (captured villager) sprite generator.

Four villagers captured in Mission 1: Woodcutter, Cook, Scout, Merchant.
96 x 96 px cells, anchor (48, 88), authored facing right (left = mirrored copy).
Coordinates: (forward, height) relative to the feet anchor; forward = +x, height = up.
"""
from __future__ import annotations

import math

import numpy as np

import pixelkit as pk
from pixelkit import Canvas, capsule, ellipse, hexc, poly, ramp, round_poly

OX, OY = 48, 88
AH = 5.4           # ankle height of a standing villager (sole bottom lands on the anchor row)
OUTLINE = hexc('#1a1218')

# ---------------------------------------------------------------------------
# Ramps: [deep, shadow, base, light, specular]
# ---------------------------------------------------------------------------
R_ROPE = ramp('#5c4324', '#8a6738', '#b88c4e', '#dcb672', '#f4dca6')       # warm hemp
R_ROPE_D = ramp('#3e2c16', '#5a4224', '#765830', '#947444', '#b0905a')     # hemp in shadow / cut ends
R_WOOD = ramp('#33200f', '#523520', '#73502e', '#967044', '#b8905c')
R_IRON = ramp('#2e343c', '#48525e', '#687584', '#93a0ac', '#c6d0da')
R_GOLD = ramp('#6e4a12', '#9e721c', '#cc9c2e', '#ecc658', '#fff0a2')
R_LEATHER = ramp('#2a1e18', '#40301f', '#5c4530', '#7a6244', '#9c825e')
R_LEATHER_DK = ramp('#1a1416', '#2a201c', '#3c2e24', '#54402f', '#6a5640')
R_BOOT = ramp('#1c1412', '#30221c', '#463224', '#604634', '#7e6046')

R_SKIN_A = ramp('#6e3c2c', '#9c5c44', '#c68462', '#e6aa86', '#f8cdae')     # woodcutter, ruddy fair
R_SKIN_B = ramp('#7a3e3a', '#a85c52', '#d48274', '#eeae9e', '#fbd2c4')     # cook, rosy fair
R_SKIN_C = ramp('#5c3826', '#8a5a3a', '#b4805a', '#d6a882', '#eccaa6')     # scout, tanned
R_SKIN_D = ramp('#5e3e2e', '#8c6048', '#b58466', '#d8ac8c', '#efcfb2')     # merchant, olive tan

R_HAIR_BR = ramp('#1c1310', '#33211a', '#4b3022', '#65422d', '#7f573a')    # dark brown
R_HAIR_DK = ramp('#121014', '#221c22', '#362c30', '#4e4042', '#665658')    # near black
R_HAIR_CG = ramp('#2c2620', '#463c32', '#625446', '#80705c', '#9c8c76')    # grey-brown

# woodcutter
R_SHIRT_W = ramp('#16241c', '#28402f', '#42644c', '#5c805e', '#82a27e')    # moss flannel
R_TROUSER_W = ramp('#1a161a', '#2a2422', '#3c3128', '#53443a', '#6e5c4a')
# cook
R_DRESS_C = ramp('#3a1c2c', '#5e2e44', '#86465c', '#a86276', '#c88694')    # rose-plum dress
R_APRON_C = ramp('#8a7f68', '#b5a88c', '#d9cfb4', '#efe7cf', '#fbf6e6')    # cream apron / kerchief
R_STOCK_C = ramp('#4e4440', '#6e625c', '#8e8278', '#b0a498', '#d0c6b8')    # grey stockings
# scout
R_CLOAK_S = ramp('#18222e', '#263a50', '#38546e', '#507490', '#7498b4')    # slate-blue cape
R_TUNIC_S = ramp('#3a2c20', '#604a34', '#8c6c44', '#b0925e', '#d0b884')    # tan tunic
R_SCARF_S = ramp('#7a6c58', '#a89880', '#d2c4a8', '#e9dfc8', '#f8f2e2')    # cream scarf / feather
R_CAP_S = ramp('#33261a', '#523c26', '#745636', '#96764c', '#b8966a')      # brown cap
R_TROUSER_S = ramp('#181c26', '#283040', '#3a4658', '#505f72', '#6a7a8e')
# merchant
R_COAT_M = ramp('#4a3210', '#70501c', '#9e7028', '#c29242', '#deb662')    # ochre coat
R_VEST_M = ramp('#2e1220', '#4a1c32', '#6c2c48', '#8e4460', '#b0607c')     # burgundy waistcoat
R_SHIRT_M = ramp('#8a7f68', '#b5a88c', '#d9cfb4', '#efe7cf', '#fbf6e6')    # cream shirt
R_HAT_M = ramp('#1e161c', '#32262e', '#483844', '#62505c', '#7e6c78')      # dark plum-brown hat
R_TROUSER_M = ramp('#1a181c', '#2a262c', '#3e3840', '#565058', '#706a72')

M_DARK = hexc('#2a1014')
M_LINE = hexc('#3a1318')
M_TEETH = hexc('#f4ead2')
EYE_WHITE = hexc('#f2e7d0')
EYE_PUPIL = hexc('#1c1216')


# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------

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
    r = math.radians(angle_deg)
    return (math.cos(r), math.sin(r))


def ik2(root, target, l1, l2):
    d = sub(target, root)
    dl = vlen(d) or 1.0
    dist = max(abs(l1 - l2) + 0.05, min(dl, l1 + l2 - 0.05))
    ux, uy = d[0] / dl, d[1] / dl
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
    hgt = math.sqrt(max(l1 * l1 - a * a, 0.0))
    px, py = -uy, ux
    return [
        (root[0] + ux * a + px * hgt, root[1] + uy * a + py * hgt),
        (root[0] + ux * a - px * hgt, root[1] + uy * a - py * hgt),
    ]


def ik_pick(root, target, l1, l2, key):
    c = ik2(root, target, l1, l2)
    if key == 'fwd':
        return c[0] if c[0][0] >= c[1][0] else c[1]
    if key == 'back':
        return c[0] if c[0][0] <= c[1][0] else c[1]
    if key == 'up':
        return c[0] if c[0][1] >= c[1][1] else c[1]
    return c[0] if c[0][1] <= c[1][1] else c[1]


# ---------------------------------------------------------------------------
# Shared body parts
# ---------------------------------------------------------------------------

def draw_boot(c, ankle, pitch, ramp_, far=False):
    """Lace-up village boot around the ankle. pitch + = toe up."""
    p = math.radians(pitch)

    def fpt(df, dh):
        return (ankle[0] + df * math.cos(p) - dh * math.sin(p), ankle[1] + df * math.sin(p) + dh * math.cos(p))

    lb = 1 if far else 2
    top = lb + 1 <= 4
    # short boot shaft with a folded cuff
    c.part(capsule(G(*fpt(-0.3, 3.0)), G(*fpt(0.4, -0.8)), 2.75, 2.7), ramp_, base=lb, hi=1, sh=1)
    c.part(capsule(G(*fpt(-0.4, 2.6)), G(*fpt(0.5, 1.4)), 2.95, 2.9), ramp_, base=lb + (1 if top else 0), hi=1, sh=1)
    # foot
    foot = capsule(G(*fpt(-2.6, -2.0)), G(*fpt(5.0, -2.1)), 2.15, 1.8)
    c.part(foot, ramp_, base=lb, hi=1, sh=1)
    # toe cap highlight
    c.put(ellipse(*G(*fpt(4.5, -1.3)), 1.3, 0.75) & foot, ramp_['cols'][3 if not far else 2])
    # dark sole
    c.fill(capsule(G(*fpt(-2.9, -3.3)), G(*fpt(5.3, -3.4)), 0.95, 0.85), hexc('#150d0c'))
    # lace strap and iron eyelet
    c.put(capsule(G(*fpt(0.6, -0.8)), G(*fpt(2.5, -1.9)), 0.48, 0.46) & foot, ramp_['cols'][0])
    c.put(ellipse(*G(*fpt(2.1, -0.9)), 0.65, 0.65) & foot, R_IRON['cols'][3 if not far else 2])


def draw_leg(c, hip, ankle, pitch, far, R, hip_dx=0.0, knee=None):
    """Trouser / stocking leg with a knee and a village boot. pitch + = toe up."""
    hj = (hip[0] + hip_dx, hip[1])
    if knee is None:
        knee = ik_pick(hj, ankle, R['thigh'], R['shin'], 'fwd')
    lb = 1 if far else 2
    leg = R['leg']
    lower = R.get('stock') or leg
    thigh = capsule(G(*hj), G(*knee), R['thigh_r'][0], R['thigh_r'][1])
    c.part(thigh, leg, base=lb, hi=1, sh=1)
    c.part(ellipse(*G(*knee), R['knee_r'], R['knee_r'] - 0.2), leg, base=lb, hi=1, sh=1)
    top = lerp(knee, ankle, 0.80)
    shin = capsule(G(*knee), G(*top), R['shin_r'][0], R['shin_r'][1])
    c.part(shin, lower, base=lb, hi=1, sh=1)
    # trouser crease along the thigh and a knee fold
    mid = lerp(hj, knee, 0.55)
    c.put(ellipse(*G(mid[0] + 0.8, mid[1]), 0.7, 1.9) & thigh, leg['cols'][max(0, lb - 1)])
    # stocking / wrap band at the boot top
    c.put(ellipse(*G(*top), R['shin_r'][1] + 0.1, 0.75) & shin, lower['cols'][max(0, lb - 1)])
    draw_boot(c, ankle, pitch, R['boot'], far)
    return knee


def draw_arm(c, shoulder, target, far, R, elbow_pref='down', hand=True, hand_pose='open'):
    """Village sleeve (rolled or cuffed), slim bare forearm and hand. Returns the elbow."""
    elbow = ik_pick(shoulder, target, R['arm_u'], R['arm_f'], elbow_pref)
    lb = 1 if far else 2
    sleeve = R['top']
    skin = R['skin']
    ar, fr_ = R['arm_r'], R['fore_r']
    hi_lb = min(4, lb + 1)
    fr_b = fr_ - 0.45      # bare forearm at the cuff
    wr = fr_ - 0.8         # wrist
    if R.get('roll_sleeve'):
        # rolled sleeve to just above the elbow with a fat folded cuff, bare arm below
        ce = lerp(shoulder, elbow, 0.66)
        c.part(capsule(G(*shoulder), G(*ce), ar, fr_ + 0.25), sleeve, base=lb, hi=1, sh=1)
        c.part(capsule(G(*lerp(shoulder, elbow, 0.56)), G(*lerp(shoulder, elbow, 0.76)), fr_ + 0.5, fr_ + 0.38), sleeve, base=hi_lb, hi=1, sh=1)
        c.part(capsule(G(*lerp(shoulder, elbow, 0.76)), G(*elbow), fr_b, fr_ - 0.3), skin, base=lb, hi=1, sh=0)
        c.part(capsule(G(*elbow), G(*lerp(elbow, target, 0.9)), fr_ - 0.25, wr), skin, base=lb, hi=1, sh=1)
    else:
        # sleeve to the mid forearm with a cuff ring, slim bare wrist
        cm = lerp(elbow, target, 0.52)
        c.part(capsule(G(*shoulder), G(*elbow), ar, fr_ + 0.15), sleeve, base=lb, hi=1, sh=1)
        c.part(capsule(G(*elbow), G(*cm), fr_ + 0.15, fr_ + 0.05), sleeve, base=lb, hi=1, sh=1)
        c.part(capsule(G(*lerp(elbow, target, 0.40)), G(*lerp(elbow, target, 0.58)), fr_ + 0.42, fr_ + 0.26), sleeve, base=hi_lb, hi=1, sh=1)
        c.part(capsule(G(*cm), G(*lerp(elbow, target, 0.93)), fr_b - 0.1, wr), skin, base=lb, hi=1, sh=1)
    # sleeve fold stroke
    sf = lerp(shoulder, elbow, 0.34)
    c.put(capsule(G(sf[0] - 0.8, sf[1] - 1.0), G(sf[0] + 1.0, sf[1] + 0.8), 0.45, 0.4), sleeve['cols'][max(0, lb - 1)])
    if hand:
        hr = R['hand_r']
        if hand_pose == 'fist':
            c.part(ellipse(*G(*target), hr - 0.45, hr - 0.6), skin, base=lb, hi=1, sh=1)
            c.put(ellipse(*G(target[0] + 0.6, target[1] + 0.6), 0.8, 0.6), skin['cols'][3])
        elif hand_pose == 'up':
            # open hand held up: palm plus three short fingers
            for dx, dy, ln in ((-1.1, 1.2, 1.1), (0.0, 1.4, 1.4), (1.1, 1.1, 1.1)):
                c.part(capsule(G(target[0] + dx, target[1] + dy), G(target[0] + dx * 1.15 + 0.2, target[1] + dy + ln), 0.6, 0.46), skin, base=lb, hi=1, sh=1)
            c.part(ellipse(*G(*target), hr - 0.3, hr - 0.5), skin, base=lb, hi=1, sh=1)
            c.put(ellipse(*G(target[0] + 0.4, target[1] + 0.8), 1.0, 0.75), skin['cols'][3])
        elif hand_pose == 'side':
            # open hand stretched forward, fingers together
            c.part(capsule(G(target[0] - 0.8, target[1]), G(target[0] + hr - 0.2, target[1]), hr - 0.5, hr - 0.95), skin, base=lb, hi=1, sh=1)
            c.part(ellipse(*G(*target), hr - 0.35, hr - 0.55), skin, base=lb, hi=1, sh=1)
            c.put(capsule(G(target[0] + 0.4, target[1] + hr * 0.45), G(target[0] + hr + 0.2, target[1] + 0.2), 0.36, 0.32), skin['cols'][1])
        else:
            # relaxed open hand
            c.part(ellipse(*G(*target), hr - 0.35, hr - 0.55), skin, base=lb, hi=1, sh=1)
            c.put(ellipse(*G(target[0] + hr * 0.42, target[1] + hr * 0.5), 0.85, 0.72), skin['cols'][3])
            c.fill(capsule(G(target[0] + 0.4, target[1] - hr * 0.6), G(target[0] + hr * 0.75, target[1] - hr * 0.4), 0.4, 0.36), skin['cols'][1])
            c.fill(capsule(G(target[0] - 0.5, target[1] - hr * 0.7), G(target[0] + hr * 0.3, target[1] - hr * 0.62), 0.38, 0.36), skin['cols'][1])
    return elbow


def _perp(p0, p1):
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    ln = math.hypot(dx, dy) or 1.0
    return (-dy / ln, dx / ln)


def rope_mask(c, mask, ramp_=None, rim=True):
    ramp_ = ramp_ or R_ROPE
    if rim:
        c.fill(pk.dilate(mask) & ~mask & c.a, R_ROPE_D['cols'][0])
    c.part(mask, ramp_, base=2, hi=1, sh=1)


def rope_seg(c, p0, p1, r=1.3, ramp_=None, ticks=True, rim=True):
    """One braided hemp rope segment between two (f, h) points."""
    ramp_ = ramp_ or R_ROPE
    m = capsule(G(*p0), G(*p1), r, r)
    rope_mask(c, m, ramp_, rim)
    if ticks:
        n = max(1, int(vlen(sub(p1, p0)) / 2.7))
        nx, ny = _perp(p0, p1)
        for i in range(n):
            pc = lerp(p0, p1, (i + 0.5) / n)
            k = r * 0.66
            c.put(capsule(G(pc[0] - nx * k, pc[1] - ny * k), G(pc[0] + nx * k, pc[1] + ny * k), 0.4, 0.4) & m, ramp_['cols'][1])
    return m


def rope_path(c, pts, r=1.3, ramp_=None, ticks=True):
    for a, b in zip(pts[:-1], pts[1:]):
        rope_seg(c, a, b, r, ramp_, ticks)


def rope_knot(c, p, r, ramp_=None):
    ramp_ = ramp_ or R_ROPE
    m = ellipse(*G(*p), r, r * 0.92)
    rope_mask(c, m, ramp_)
    c.put(ellipse(*G(p[0] + r * 0.25, p[1] + r * 0.25), r * 0.45, r * 0.4) & m, ramp_['cols'][4])
    return m


# ---------------------------------------------------------------------------
# Face (shared by the four heads)
# ---------------------------------------------------------------------------

def draw_face_base(c, H, s, R, rosy=False):
    """Ear and face shape in the head frame H (local units scaled by s)."""
    def HP(points):
        return [G(*H(fx * s, fy * s)) for fx, fy in points]
    skin = R['skin']
    # ear behind the cheek
    c.part(ellipse(*G(*H(-1.9 * s, -0.8 * s)), 1.35 * s, 1.8 * s), skin, base=1, hi=1, sh=1)
    c.fill(ellipse(*G(*H(-1.6 * s, -0.8 * s)), 0.6 * s, 0.95 * s), skin['cols'][0])
    face = round_poly(HP([(0.0, 3.2), (4.4, 3.0), (5.8, 0.8), (6.2, -1.8), (5.0, -4.6), (2.4, -6.0),
                          (-0.8, -5.8), (-3.0, -3.2), (-2.8, 0.8)]), 0.15 * s)
    c.part(face, skin, base=2, hi=1, sh=1, deep=1)
    # cheek: rosy blush for the cook, soft highlight for the others
    if rosy:
        c.put(ellipse(*G(*H(2.4 * s, -0.9 * s)), 1.35 * s, 0.9 * s) & face, hexc('#e0977f'))
        c.put(ellipse(*G(*H(2.1 * s, -0.5 * s)), 0.75 * s, 0.5 * s) & face, hexc('#f4c0ac'))
    else:
        c.put(ellipse(*G(*H(2.0 * s, -0.7 * s)), 1.05 * s, 0.72 * s) & face, skin['cols'][3])
    return face


def draw_face_front(c, H, s, R, look=0.0, eyes='open', mouth=0, brow=0.0):
    """Mouth, nose, eye and brow, painted over the face (and any beard already drawn)."""
    def HP(points):
        return [G(*H(fx * s, fy * s)) for fx, fy in points]
    skin = R['skin']
    hair = R['hair']
    A = c.a
    # --- mouth ---
    if mouth == 1:      # open shout / cheer
        mo = round_poly(HP([(2.2, -2.1), (5.0, -2.3), (4.7, -3.9), (2.5, -3.7)]), 0.0) & A
        c.fill(mo, M_DARK)
        c.fill(poly(HP([(2.8, -2.15), (4.6, -2.25), (4.5, -2.85), (2.9, -2.75)])) & A, M_TEETH)
    elif mouth == 2:    # small round mouth (call / surprise)
        c.fill(ellipse(*G(*H(3.7 * s, -2.95 * s)), 1.05 * s, 1.25 * s) & A, M_DARK)
        c.fill(ellipse(*G(*H(3.6 * s, -3.55 * s)), 0.55 * s, 0.32 * s) & A, M_TEETH)
    elif mouth == 3:    # broad open smile
        mo = round_poly(HP([(1.9, -2.2), (5.3, -2.5), (4.6, -4.1), (2.4, -3.9)]), 0.0) & A
        c.fill(mo, M_DARK)
        c.fill(poly(HP([(2.4, -2.35), (4.9, -2.55), (4.7, -3.1), (2.5, -2.9)])) & A, M_TEETH)
        c.fill(ellipse(*G(*H(3.6 * s, -3.7 * s)), 1.0 * s, 0.45 * s) & A, hexc('#c05a52'))
    elif mouth == 4:    # gritted teeth (strain)
        mo = round_poly(HP([(2.3, -2.3), (5.0, -2.4), (4.7, -3.7), (2.5, -3.6)]), 0.0) & A
        c.fill(mo, M_DARK)
        c.fill(poly(HP([(2.5, -2.4), (4.8, -2.5), (4.6, -3.5), (2.6, -3.4)])) & A, M_TEETH)
        for gx in (3.15, 3.8, 4.45):
            c.fill(capsule(G(*H(gx * s, -2.5 * s)), G(*H(gx * s, -3.45 * s)), 0.3, 0.3) & A, hexc('#3a2026'))
    elif mouth == 5:    # closed content smile
        c.fill(capsule(G(*H(2.4 * s, -3.0 * s)), G(*H(4.7 * s, -3.2 * s)), 0.52 * s, 0.46 * s) & A, M_LINE)
        c.fill(capsule(G(*H(4.7 * s, -3.2 * s)), G(*H(5.4 * s, -2.6 * s)), 0.5 * s, 0.4 * s) & A, M_LINE)
    else:               # 0: neutral / worried line
        c.fill(capsule(G(*H(2.3 * s, -3.1 * s)), G(*H(4.9 * s, -3.0 * s)), 0.52 * s, 0.46 * s) & A, M_LINE)
        c.fill(ellipse(*G(*H(5.0 * s, -3.4 * s)), 0.55 * s, 0.55 * s) & A, M_LINE)
    # --- nose ---
    nose = round_poly(HP([(4.8, 0.6), (6.4, -0.6), (7.0, -1.8), (6.2, -2.5), (5.0, -2.0), (4.6, -1.0)]), 0.0) & A
    c.part(nose, skin, base=2, hi=1, sh=1)
    c.put(ellipse(*G(*H(6.0 * s, -1.0 * s)), 0.7 * s, 0.8 * s) & nose, skin['cols'][3])
    c.fill(ellipse(*G(*H(6.1 * s, -2.2 * s)), 0.55 * s, 0.45 * s) & A, skin['cols'][1])
    # --- eye ---
    ey = 0.2 - look * 0.6
    if eyes == 'wide':
        ew = poly(HP([(3.0, ey + 1.5), (5.15, ey + 1.6), (5.15, ey - 0.35), (3.2, ey - 0.35)])) & A
        c.fill(ew, EYE_WHITE)
        c.fill(poly(HP([(3.9, ey + 1.5), (4.6, ey + 1.5), (4.6, ey - 0.25), (4.0, ey - 0.25)])) & A, EYE_PUPIL)
        c.fill(ellipse(*G(*H(4.4 * s, (ey + 0.95) * s)), 0.26 * s, 0.26 * s) & A, hexc('#f8f4ea'))
    elif eyes == 'closed':
        c.fill(capsule(G(*H(3.2 * s, ey * s)), G(*H(4.9 * s, (ey - 0.1) * s)), 0.5 * s, 0.48 * s) & A, hexc('#2a1a18'))
    elif eyes == 'shut':
        c.fill(capsule(G(*H(3.2 * s, (ey + 0.55) * s)), G(*H(4.9 * s, (ey - 0.25) * s)), 0.5 * s, 0.46 * s) & A, hexc('#2a1a18'))
    elif eyes == 'happy':
        c.fill(capsule(G(*H(3.1 * s, (ey - 0.1) * s)), G(*H(4.0 * s, (ey + 0.75) * s)), 0.5 * s, 0.5 * s) & A, hexc('#2a1a18'))
        c.fill(capsule(G(*H(4.0 * s, (ey + 0.75) * s)), G(*H(5.0 * s, (ey - 0.1) * s)), 0.5 * s, 0.5 * s) & A, hexc('#2a1a18'))
    else:
        eye = poly(HP([(3.0, ey + 1.15), (5.05, ey + 1.2), (5.05, ey - 0.25), (3.2, ey - 0.25)])) & A
        c.fill(eye, EYE_WHITE)
        c.fill(poly(HP([(3.85 + look * 0.3, ey + 1.1), (4.75 + look * 0.3, ey + 1.1), (4.75 + look * 0.3, ey - 0.15), (3.95 + look * 0.3, ey - 0.15)])) & A, EYE_PUPIL)
    # --- brow ---
    brow_m = capsule(G(*H(1.8 * s, (2.35 + brow) * s)), G(*H(5.0 * s, (1.75 + brow) * s)), 0.95 * s, 0.82 * s) & A
    c.part(brow_m, hair, base=0, hi=1, sh=0)


# ---------------------------------------------------------------------------
# Heads
# ---------------------------------------------------------------------------

def _head_frame(B, R, bob):
    centre = B(R['head_f'] + bob[0], R['head_up'] + bob[1])

    def H(fx, fy):
        r = rot((fx, fy), -R['_tilt'])
        return (centre[0] + r[0], centre[1] + r[1])
    return centre, H


def head_woodcutter(c, B, R, tilt, look, eyes, mouth, bob=(0.0, 0.0)):
    """Broad bearded woodcutter: thick brown beard, bushy brows, short messy hair."""
    R['_tilt'] = tilt
    centre, H = _head_frame(B, R, bob)
    s = R['head_s']

    def HP(points):
        return [G(*H(fx * s, fy * s)) for fx, fy in points]

    draw_face_base(c, H, s, R)
    A = c.a
    # thick beard over the jaw and chin
    beard = round_poly(HP([(-3.2, -1.8), (-1.2, -3.6), (1.6, -3.6), (3.0, -3.3), (4.6, -3.9), (5.7, -5.2),
                           (4.9, -6.8), (3.0, -7.9), (0.6, -8.1), (-1.8, -7.2), (-3.5, -5.0), (-3.6, -2.8)]), 0.0)
    c.part(beard, R['hair'], base=1, hi=1, sh=1)
    for x0, y0, x1, y1 in ((1.0, -4.4, 0.6, -7.6), (3.0, -4.6, 2.8, -7.8), (-1.4, -4.8, -1.8, -6.8)):
        c.put(capsule(G(*H(x0 * s, y0 * s)), G(*H(x1 * s, y1 * s)), 0.42 * s, 0.38 * s) & beard, R['hair']['cols'][0])
    c.put(ellipse(*G(*H(2.2 * s, -5.6 * s)), 1.3 * s, 1.0 * s) & beard, R['hair']['cols'][3])
    draw_face_front(c, H, s, R, look, eyes, mouth, brow=-0.15)
    # moustache over the upper lip
    c.part(capsule(G(*H(2.5 * s, -2.6 * s)), G(*H(5.9 * s, -2.4 * s)), 0.82 * s, 0.68 * s), R['hair'], base=1, hi=1, sh=1)
    # short messy hair with tufts
    for pts in ([(2.6, 7.2), (3.8, 9.2), (1.2, 8.2)], [(-2.2, 7.6), (-3.4, 9.6), (-4.6, 6.9)], [(-6.2, 3.0), (-8.0, 2.0), (-6.6, 0.4)]):
        c.part(round_poly(HP(pts), 0.0), R['hair'], base=1, hi=1, sh=1)
    hair_cap = round_poly(HP([(5.4, 3.2), (4.8, 6.2), (2.0, 8.0), (-1.8, 8.2), (-5.2, 6.6), (-6.8, 3.2), (-6.6, -0.8),
                              (-5.0, -3.4), (-3.4, -1.6), (-2.6, 1.0), (-0.8, 2.9), (2.2, 3.5), (4.4, 3.7)]), 0.2)
    c.part(hair_cap, R['hair'], base=1, hi=1, sh=1, deep=1)
    c.put(capsule(G(*H(3.4 * s, 6.0 * s)), G(*H(-2.6 * s, 6.4 * s)), 0.55 * s, 0.5 * s) & hair_cap, R['hair']['cols'][3])
    c.put(capsule(G(*H(4.2 * s, 4.2 * s)), G(*H(0.2 * s, 3.6 * s)), 0.5 * s, 0.45 * s) & hair_cap, R['hair']['cols'][1])


def head_cook(c, B, R, tilt, look, eyes, mouth, bob=(0.0, 0.0)):
    """Round rosy cook: cream kerchief tied over the crown, grey-brown bun, cream collar."""
    R['_tilt'] = tilt
    centre, H = _head_frame(B, R, bob)
    s = R['head_s']

    def HP(points):
        return [G(*H(fx * s, fy * s)) for fx, fy in points]

    scarf = R['apron']
    # cream collar flaps around the neck
    for pts in ([(0.6, 14.6), (4.0, 13.4), (5.2, 14.8), (2.2, 16.0)], [(-3.6, 14.6), (-0.6, 13.6), (0.4, 15.4), (-2.6, 16.2)]):
        c.part(round_poly(GS([B(fx, fy) for fx, fy in pts]), 0.0), scarf, base=2, hi=1, sh=1)
    draw_face_base(c, H, s, R, rosy=True)
    # grey-brown bun under the kerchief at the back
    bun = ellipse(*G(*H(-6.2 * s, -3.8 * s)), 2.3 * s, 2.2 * s)
    c.part(bun, R['hair'], base=1, hi=1, sh=1)
    c.put(ellipse(*G(*H(-6.5 * s, -3.4 * s)), 1.2 * s, 0.75 * s) & bun, R['hair']['cols'][3])
    c.put(capsule(G(*H(-4.8 * s, -4.8 * s)), G(*H(-7.2 * s, -3.0 * s)), 0.4 * s, 0.36 * s) & bun, R['hair']['cols'][0])
    # fringe at the temple
    c.part(round_poly(HP([(-3.0, 1.8), (-0.4, 3.2), (2.0, 2.9), (1.4, 1.4), (-1.2, 0.6)]), 0.0), R['hair'], base=1, hi=1, sh=1)
    draw_face_front(c, H, s, R, look, eyes, mouth, brow=0.1)
    # kerchief tie ends at the back
    for k in (((-7.0, -2.4), (-10.6, -4.2)), ((-7.2, -2.0), (-10.4, -0.2))):
        c.part(capsule(G(*H(k[0][0] * s, k[0][1] * s)), G(*H(k[1][0] * s, k[1][1] * s)), 1.25 * s, 0.7 * s), scarf, base=1, hi=1, sh=1)
    # cream kerchief over the crown with folds
    kerchief = round_poly(HP([(5.6, 2.8), (5.2, 5.8), (2.6, 8.0), (-1.4, 8.6), (-5.6, 7.0), (-7.6, 3.4), (-7.4, -1.4),
                              (-5.8, -3.6), (-3.9, -1.8), (-3.2, 0.8), (-1.0, 3.0), (2.2, 3.6), (4.4, 3.8)]), 0.2)
    c.part(kerchief, scarf, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*H(3.6 * s, 6.0 * s)), G(*H(-3.2 * s, 6.6 * s)), 0.55 * s, 0.55 * s) & kerchief, scarf['cols'][4])
    c.put(capsule(G(*H(4.4 * s, 4.4 * s)), G(*H(0.4 * s, 7.2 * s)), 0.5 * s, 0.5 * s) & kerchief, scarf['cols'][1])
    c.put(capsule(G(*H(-3.4 * s, 1.0 * s)), G(*H(4.6 * s, 3.4 * s)), 0.5 * s, 0.5 * s) & kerchief, scarf['cols'][3])
    c.put(capsule(G(*H(-2.4 * s, 5.4 * s)), G(*H(-5.6 * s, 2.4 * s)), 0.5 * s, 0.5 * s) & kerchief, scarf['cols'][1])
    knot = ellipse(*G(*H(-7.4 * s, -2.0 * s)), 2.0 * s, 1.9 * s)
    c.part(knot, scarf, base=2, hi=1, sh=1)
    c.put(ellipse(*G(*H(-7.7 * s, -1.5 * s)), 0.8 * s, 0.7 * s) & knot, scarf['cols'][4])


def head_scout(c, B, R, tilt, look, eyes, mouth, bob=(0.0, 0.0)):
    """Lean young scout: soft brown cap with a cream feather, cream scarf, short dark hair."""
    R['_tilt'] = tilt
    centre, H = _head_frame(B, R, bob)
    s = R['head_s']

    def HP(points):
        return [G(*H(fx * s, fy * s)) for fx, fy in points]

    scarf = R['scarf']
    # scarf wrapped around the neck with a tail hanging behind
    c.part(capsule(G(*B(-3.0, 14.6)), G(*B(-5.8, 9.0)), 1.35, 0.75), scarf, base=1, hi=1, sh=1)
    c.part(capsule(G(*B(0.2, 13.2)), G(*B(0.6, 16.4)), 3.35, 3.25), scarf, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(-2.2, 14.8)), G(*B(2.6, 14.2)), 0.6, 0.5), scarf['cols'][4])
    c.put(capsule(G(*B(-1.6, 12.8)), G(*B(2.8, 12.4)), 0.55, 0.45), scarf['cols'][1])
    c.put(capsule(G(*B(-1.0, 15.8)), G(*B(0.6, 13.2)), 0.45, 0.4), scarf['cols'][1])
    draw_face_base(c, H, s, R)
    # short dark hair tufts under the cap
    for pts in ([(-2.4, 1.6), (-5.8, 1.0), (-6.4, -2.2), (-4.0, -1.2), (-2.6, -3.0)], [(-6.0, 3.0), (-8.6, 1.8), (-6.8, -0.4)]):
        c.part(round_poly(HP(pts), 0.0), R['hair'], base=1, hi=1, sh=1)
    draw_face_front(c, H, s, R, look, eyes, mouth)
    # long cream feather tucked into the cap at the back
    feather = [(-4.6, 6.2), (-7.6, 9.2), (-10.6, 9.8), (-12.8, 8.2)]
    for (a, b, ra, rb) in zip(feather[:-1], feather[1:], (1.3, 1.2, 0.85), (1.2, 0.85, 0.45)):
        c.part(capsule(G(*H(a[0] * s, a[1] * s)), G(*H(b[0] * s, b[1] * s)), ra * s, rb * s), scarf, base=2, hi=1, sh=1)
    for (a, b) in zip(feather[:-1], feather[1:]):
        c.put(capsule(G(*H(a[0] * s, a[1] * s)), G(*H(b[0] * s, b[1] * s)), 0.35 * s, 0.3 * s), scarf['cols'][1])
    # soft cap: short peak and drooping crown
    peak = round_poly(HP([(4.8, 3.9), (7.8, 3.1), (8.8, 2.0), (5.6, 2.5)]), 0.0)
    c.part(peak, R['cap'], base=1, hi=1, sh=1)
    cap = round_poly(HP([(5.8, 3.4), (5.4, 6.2), (2.8, 8.2), (-1.6, 8.8), (-5.6, 7.0), (-7.2, 3.6), (-6.6, 0.6),
                         (-4.4, 1.8), (-2.0, 3.4), (1.4, 4.0), (4.2, 4.0)]), 0.2)
    c.part(cap, R['cap'], base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*H(3.6 * s, 6.2 * s)), G(*H(-2.6 * s, 6.8 * s)), 0.55 * s, 0.5 * s) & cap, R['cap']['cols'][4])
    c.put(capsule(G(*H(4.4 * s, 4.4 * s)), G(*H(0.4 * s, 7.0 * s)), 0.5 * s, 0.5 * s) & cap, R['cap']['cols'][1])
    c.put(ellipse(*G(*H(-0.2 * s, 8.0 * s)), 0.85 * s, 0.7 * s) & cap, R['cap']['cols'][0])


def head_merchant(c, B, R, tilt, look, eyes, mouth, bob=(0.0, 0.0)):
    """Plump merchant: wide-brim dark hat with a burgundy band and gold buckle, waxed moustache, cravat."""
    R['_tilt'] = tilt
    centre, H = _head_frame(B, R, bob)
    s = R['head_s']

    def HP(points):
        return [G(*H(fx * s, fy * s)) for fx, fy in points]

    vest = R['vest']
    # burgundy cravat around the neck with a hanging tail
    c.part(capsule(G(*B(-2.4, 14.6)), G(*B(2.6, 13.8)), 1.6, 1.1), vest, base=1, hi=1, sh=1)
    c.part(capsule(G(*B(0.2, 13.4)), G(*B(0.6, 16.4)), 2.9, 2.8), vest, base=2, hi=1, sh=1)
    c.part(capsule(G(*B(1.4, 14.0)), G(*B(3.6, 9.8)), 1.25, 0.7), vest, base=2, hi=1, sh=1)
    c.part(ellipse(*G(*B(1.4, 14.4)), 1.9, 1.7), vest, base=2, hi=1, sh=1)
    c.put(ellipse(*G(*B(1.8, 14.9)), 0.75, 0.65), vest['cols'][4])
    draw_face_base(c, H, s, R)
    # side hair and a small pointed goatee
    c.part(round_poly(HP([(-2.6, 2.2), (-4.2, 0.2), (-5.6, -1.6), (-6.0, -3.6), (-4.0, -2.0), (-3.0, -0.8)]), 0.0), R['hair'], base=1, hi=1, sh=1)
    c.part(round_poly(HP([(1.8, -4.2), (4.4, -4.4), (4.2, -6.8), (3.0, -5.6), (2.2, -6.2)]), 0.0), R['hair'], base=1, hi=1, sh=1)
    draw_face_front(c, H, s, R, look, eyes, mouth, brow=0.1)
    # waxed moustache with curled tips
    for (x0, y0, x1, y1, r0, r1) in ((2.9, -2.35, 5.4, -2.35, 0.95, 0.85), (5.4, -2.35, 7.0, -1.45, 0.8, 0.5)):
        c.part(capsule(G(*H(x0 * s, y0 * s)), G(*H(x1 * s, y1 * s)), r0 * s, r1 * s), R['hair'], base=1, hi=1, sh=1)
    # wide-brim hat: brim edge-on, crown with burgundy band and gold buckle
    brim = round_poly(HP([(-8.4, 2.6), (-4.0, 3.7), (2.0, 3.7), (8.6, 2.4), (8.8, 1.2), (4.0, 1.8), (-3.8, 1.8), (-8.6, 1.4)]), 0.15)
    c.part(brim, R['hat'], base=1, hi=1, sh=1)
    crown = round_poly(HP([(-4.8, 3.2), (-4.4, 7.2), (-1.6, 8.8), (2.0, 8.6), (4.4, 6.8), (5.0, 3.2)]), 0.2)
    c.part(crown, R['hat'], base=2, hi=1, sh=1, deep=1)
    band = capsule(G(*H(-4.4 * s, 4.4 * s)), G(*H(4.8 * s, 4.4 * s)), 1.15 * s, 1.15 * s)
    c.part(band, vest, base=2, hi=1, sh=1)
    c.part(round_poly(HP([(3.3, 5.4), (5.0, 5.4), (5.0, 3.4), (3.3, 3.4)]), 0.0), R['gold'], base=2, hi=1, sh=1)
    c.fill(round_poly(HP([(3.9, 4.8), (4.5, 4.8), (4.5, 4.0), (3.9, 4.0)]), 0.0), R['gold']['cols'][0])
    c.put(capsule(G(*H(3.6 * s, 7.3 * s)), G(*H(-2.6 * s, 7.5 * s)), 0.55 * s, 0.5 * s) & crown, R['hat']['cols'][4])


# ---------------------------------------------------------------------------
# Torsos (clothes)
# ---------------------------------------------------------------------------

def torso_woodcutter(c, B, R, pose):
    """Moss-green flannel shirt with a plaid check, open collar, leather braces, heavy belt."""
    shirt = R['top']
    skin = R['skin']
    body = poly(GS([B(-7.6, -4.0), B(-8.4, 1.6), B(-8.8, 8.2), B(-8.0, 12.8), B(-5.0, 15.6), B(-0.4, 16.4),
                    B(4.2, 15.6), B(7.2, 13.0), B(8.4, 8.4), B(8.2, 3.0), B(7.4, -4.0)]))
    c.part(body, shirt, base=2, hi=1, sh=1, deep=1)
    # flannel plaid: dark and light check lines
    for fx in (-6.0, -2.6, 0.8, 4.2, 7.0):
        c.put(capsule(G(*B(fx, -3.8)), G(*B(fx + 0.3, 15.6)), 0.55, 0.5) & body, shirt['cols'][1])
    for fy in (-2.2, 1.4, 5.0, 8.6, 12.2):
        c.put(capsule(G(*B(-8.6, fy)), G(*B(8.4, fy + 0.3)), 0.55, 0.5) & body, shirt['cols'][1])
    for fx in (-4.4, -1.0, 2.6, 5.6):
        c.put(capsule(G(*B(fx, -2.4)), G(*B(fx + 0.2, 14.2)), 0.42, 0.4) & body, shirt['cols'][3])
    for fy in (0.0, 3.8, 7.4, 11.0):
        c.put(capsule(G(*B(-7.6, fy)), G(*B(8.0, fy + 0.2)), 0.42, 0.4) & body, shirt['cols'][3])
    # open collar: a wedge of chest with two collar flaps
    chest = poly(GS([B(-0.6, 13.4), B(2.6, 13.0), B(2.2, 16.2), B(0.2, 16.0)])) & body
    c.part(chest, skin, base=2, hi=1, sh=1)
    c.part(poly(GS([B(-3.4, 16.6), B(-1.0, 13.2), B(0.2, 14.2), B(-0.6, 16.4)])), shirt, base=3, hi=1, sh=1)
    c.part(poly(GS([B(0.8, 16.4), B(1.8, 14.0), B(4.4, 15.8), B(3.0, 16.6)])), shirt, base=3, hi=1, sh=1)
    c.put(capsule(G(*B(1.4, 13.6)), G(*B(1.2, 15.8)), 0.4, 0.4), skin['cols'][1])
    # leather braces over the shoulder down to the belt
    c.part(capsule(G(*B(-4.4, 15.0)), G(*B(-5.0, 0.2)), 1.5, 1.4), R_LEATHER, base=1, hi=1, sh=1)
    c.part(capsule(G(*B(3.6, 15.2)), G(*B(3.0, 0.0)), 1.6, 1.5), R_LEATHER, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(-4.6, 14.2)), G(*B(-5.0, 0.6)), 0.4, 0.38), R_LEATHER['cols'][4])
    c.put(capsule(G(*B(3.4, 14.4)), G(*B(3.0, 0.6)), 0.4, 0.38), R_LEATHER['cols'][4])
    # brass brace buttons and belt
    belt = poly(GS([B(-7.8, -3.0), B(7.9, -2.6), B(7.8, 0.4), B(-7.6, 0.0)]))
    c.part(belt, R_LEATHER_DK, base=2, hi=1, sh=1)
    for bx in (-3.6, 3.4):
        c.part(ellipse(*G(*B(bx, -0.4)), 0.95, 0.95), R_GOLD, base=2, hi=1, sh=1)
    buckle = poly(GS([B(2.4, -2.9), B(5.8, -2.7), B(5.7, 0.2), B(2.3, 0.0)]))
    c.part(buckle, R_IRON, base=2, hi=1, sh=1)
    c.fill(poly(GS([B(3.2, -2.0), B(4.6, -1.9), B(4.5, -0.6), B(3.1, -0.7)])), R_IRON['cols'][0])
    c.put(ellipse(*G(*B(6.6, 0.9)), 0.55, 0.55) & body, R_LEATHER_DK['cols'][0])
    # shirt fold strokes
    c.put(capsule(G(*B(-6.6, 8.2)), G(*B(-6.0, 4.0)), 0.5, 0.45) & body, shirt['cols'][0])
    c.put(capsule(G(*B(6.8, 7.8)), G(*B(6.4, 4.6)), 0.5, 0.45) & body, shirt['cols'][0])


def torso_cook(c, B, R, pose):
    """Rose-plum dress with a round belly, cream bib apron and skirt, pocket with a wooden spoon, waist bow."""
    dress = R['dress']
    apron = R['apron']
    hip = pose['hip']

    def W(fx, fy):
        return (hip[0] + fx, hip[1] + fy)

    # 1. dress skirt to below the knees
    skirt = poly(GS([W(-6.8, 2.2), W(8.0, 1.8), W(9.8, -3.8), W(9.6, -9.4), W(6.6, -13.2), W(-4.4, -13.6),
                     W(-8.2, -10.8), W(-8.8, -4.4)]))
    c.part(skirt, dress, base=2, hi=1, sh=1, deep=1)
    for x0, x1, yb in ((-5.2, -6.0, -12.0), (-1.2, -1.8, -12.8), (3.2, 3.6, -12.6), (7.0, 7.8, -9.6)):
        c.put(capsule(G(*W(x0, 0.6)), G(*W(x1, yb)), 0.55, 0.5) & skirt, dress['cols'][1])
    c.put(capsule(G(*W(-7.6, -10.4)), G(*W(8.8, -9.2)), 0.6, 0.55) & skirt, dress['cols'][3])
    c.put(capsule(G(*W(-4.6, -13.0)), G(*W(6.4, -12.6)), 0.55, 0.5) & skirt, dress['cols'][3])
    # 2. bodice
    body = poly(GS([B(-6.0, -0.4), B(-6.8, 4.0), B(-6.8, 8.8), B(-5.0, 12.2), B(-1.4, 13.8), B(2.6, 13.4),
                    B(5.6, 11.6), B(7.0, 8.2), B(7.2, 3.6), B(6.0, -0.6)]))
    c.part(body, dress, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-5.4, 9.0)), G(*B(-4.8, 3.2)), 0.5, 0.45) & body, dress['cols'][0])
    c.put(capsule(G(*B(-5.0, 11.4)), G(*B(-3.6, 8.0)), 0.45, 0.4) & body, dress['cols'][3])
    # puff sleeve shoulder seam
    c.put(ellipse(*G(*B(-1.0, 11.8)), 1.3, 0.8) & body, dress['cols'][3])
    # 3. wooden spoon tucked in the pocket
    c.part(capsule(G(*W(5.2, -3.2)), G(*W(6.6, 2.2)), 0.8, 0.75), R_WOOD, base=2, hi=1, sh=1)
    c.part(ellipse(*G(*W(6.8, 2.9)), 1.25, 1.5), R_WOOD, base=3, hi=1, sh=1)
    c.put(ellipse(*G(*W(6.5, 3.0)), 0.55, 0.7), R_WOOD['cols'][4])
    # 4. apron skirt with a big pocket
    ask = poly(GS([W(-0.4, 2.0), W(8.2, 1.6), W(9.8, -4.0), W(9.4, -10.0), W(6.2, -14.0), W(2.6, -14.6),
                   W(-0.8, -13.8), W(-1.8, -10.0), W(-1.4, -4.0)]))
    c.part(ask, apron, base=2, hi=1, sh=1, deep=1)
    for x0, x1, yb in ((1.8, 1.2, -12.6), (5.0, 4.8, -13.0), (8.2, 8.0, -8.0)):
        c.put(capsule(G(*W(x0, -0.6)), G(*W(x1, yb)), 0.55, 0.5) & ask, apron['cols'][1])
    c.put(capsule(G(*W(0.6, -12.6)), G(*W(5.8, -12.4)), 0.55, 0.5) & ask, apron['cols'][3])
    c.put(capsule(G(*W(2.2, -2.6)), G(*W(7.4, -2.4)), 0.6, 0.55) & ask, apron['cols'][4])
    pocket = round_poly(GS([W(2.0, -3.4), W(7.8, -3.0), W(7.6, -7.8), W(2.4, -8.2)]), 0.0)
    c.part(pocket, apron, base=1, hi=1, sh=1)
    c.put(capsule(G(*W(2.2, -3.4)), G(*W(7.8, -3.0)), 0.5, 0.45) & pocket, apron['cols'][4])
    for sx, sy in ((2.8, -5.4), (7.0, -5.2)):
        c.fill(ellipse(*G(*W(sx, sy)), 0.42, 0.42), apron['cols'][0])
    # 5. apron bib over the belly with a neck strap
    bib = poly(GS([B(0.0, 12.0), B(3.2, 12.9), B(6.4, 10.6), B(7.7, 6.4), B(7.8, 1.2), B(0.2, 0.8), B(-1.2, 3.0)]))
    c.part(bib, apron, base=2, hi=1, sh=1, deep=1)
    c.part(capsule(G(*B(3.4, 12.2)), G(*B(0.8, 15.0)), 0.95, 0.85), apron, base=3, hi=1, sh=1)
    c.put(capsule(G(*B(1.6, 10.0)), G(*B(1.4, 4.0)), 0.5, 0.45) & bib, apron['cols'][1])
    c.put(capsule(G(*B(4.4, 11.6)), G(*B(6.6, 8.0)), 0.55, 0.5) & bib, apron['cols'][4])
    c.put(capsule(G(*B(6.4, 6.0)), G(*B(6.2, 2.2)), 0.45, 0.4) & bib, apron['cols'][1])
    # 6. apron waist tie with a bow at the back
    c.part(capsule(G(*B(-7.4, 0.8)), G(*B(8.4, 0.8)), 1.2, 1.2), apron, base=3, hi=1, sh=1)
    for ex, ey, rx, ry in ((-8.6, 1.4, 2.2, 1.4), (-9.0, -0.6, 2.0, 1.5)):
        c.part(ellipse(*G(*B(ex, ey)), rx, ry), apron, base=2, hi=1, sh=1)
    c.part(ellipse(*G(*B(-7.6, 0.6)), 1.1, 1.1), apron, base=3, hi=1, sh=1)


def torso_scout(c, B, R, pose):
    """Tan tunic with a ragged zigzag hem, thin belt, satchel on a strap, short slate-blue cape."""
    tunic = R['tunic']
    cloak = R['cloak']
    hip = pose['hip']

    def W(fx, fy):
        return (hip[0] + fx, hip[1] + fy)

    # 1. tunic body with a ragged hem
    body = poly(GS([B(-5.4, -3.0), B(-4.6, -5.6), B(-3.6, -3.0), B(-2.0, -5.8), B(-0.6, -3.0), B(1.0, -6.0),
                    B(2.4, -3.0), B(3.8, -5.4), B(5.6, -3.0), B(6.2, 3.0), B(6.2, 8.4), B(4.8, 12.2), B(2.0, 14.0),
                    B(-1.8, 14.2), B(-4.6, 12.2), B(-5.8, 8.4), B(-5.8, 2.6)]))
    c.part(body, tunic, base=2, hi=1, sh=1, deep=1)
    # tunic placket, stitches and folds
    c.put(capsule(G(*B(1.4, 13.4)), G(*B(1.6, -2.8)), 0.55, 0.5) & body, tunic['cols'][1])
    for fy in (11.4, 9.0, 6.6, 4.2):
        c.put(ellipse(*G(*B(1.7, fy)), 0.55, 0.55) & body, tunic['cols'][4])
    c.put(capsule(G(*B(-4.4, 9.0)), G(*B(-4.0, 3.0)), 0.5, 0.45) & body, tunic['cols'][0])
    c.put(capsule(G(*B(4.2, 10.4)), G(*B(4.8, 6.0)), 0.5, 0.45) & body, tunic['cols'][3])
    c.put(ellipse(*G(*B(-1.4, 5.6)), 1.3, 0.9) & body, tunic['cols'][1])   # worn patch
    # 2. thin belt, iron buckle, back pouch
    belt = poly(GS([B(-5.8, -2.0), B(6.2, -1.6), B(6.1, 0.2), B(-5.7, -0.2)]))
    c.part(belt, R_LEATHER_DK, base=2, hi=1, sh=1)
    buckle = poly(GS([B(2.6, -1.9), B(4.8, -1.7), B(4.7, 0.1), B(2.5, -0.1)]))
    c.part(buckle, R_IRON, base=2, hi=1, sh=1)
    c.fill(poly(GS([B(3.3, -1.2), B(4.2, -1.1), B(4.1, -0.3), B(3.2, -0.4)])), R_IRON['cols'][0])
    c.part(ellipse(*G(*W(-5.6, -2.0)), 2.2, 2.0), R_LEATHER, base=1, hi=1, sh=1)
    c.fill(ellipse(*G(*W(-5.4, -1.8)), 0.7, 0.7), R_IRON['cols'][3])
    # 3. satchel bag at the near hip on a diagonal strap
    c.part(capsule(G(*B(-3.2, 13.8)), G(*B(4.8, -1.0)), 1.35, 1.35), R_LEATHER_DK, base=2, hi=1, sh=1)
    c.put(capsule(G(*B(-3.0, 13.6)), G(*B(4.4, -0.8)), 0.38, 0.36), R_LEATHER_DK['cols'][4])
    bag = poly(GS([W(-7.6, 1.6), W(-2.4, 1.4), W(-1.8, -3.2), W(-7.8, -3.6)]))
    c.part(bag, R_LEATHER, base=2, hi=1, sh=1)
    c.put(capsule(G(*W(-7.4, -2.6)), G(*W(-2.2, -2.4)), 0.5, 0.45) & bag, R_LEATHER['cols'][0])
    c.part(poly(GS([W(-7.8, 1.4), W(-2.2, 1.2), W(-2.5, -0.8), W(-7.6, -0.6)])), R_LEATHER, base=3, hi=1, sh=1)
    c.part(ellipse(*G(*W(-5.0, -0.6)), 0.9, 0.9), R_GOLD, base=2, hi=1, sh=1)
    # 4. short slate-blue cape hanging behind the back
    cape = poly(GS([B(-4.4, 13.6), B(-8.0, 11.4), B(-9.8, 6.6), B(-9.4, 1.2), B(-7.0, 0.0), B(-6.0, 2.8), B(-5.4, 8.0)]))
    c.part(cape, cloak, base=1, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-6.0, 12.4)), G(*B(-8.2, 3.4)), 0.55, 0.5) & cape, cloak['cols'][0])
    c.put(capsule(G(*B(-7.4, 10.6)), G(*B(-8.6, 5.6)), 0.42, 0.4) & cape, cloak['cols'][3])
    c.put(capsule(G(*B(-6.2, 2.0)), G(*B(-9.0, 2.2)), 0.5, 0.45) & cape, cloak['cols'][3])
    # capelet over the near shoulder with a trim and a brass clasp
    capp = poly(GS([B(-3.6, 14.4), B(2.6, 14.8), B(4.6, 12.2), B(2.0, 11.4), B(-2.8, 11.8), B(-4.8, 12.8)]))
    c.part(capp, cloak, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-4.2, 12.9)), G(*B(4.2, 12.4)), 0.55, 0.5) & capp, cloak['cols'][3])
    c.put(capsule(G(*B(-2.6, 14.0)), G(*B(-3.0, 12.6)), 0.45, 0.4) & capp, cloak['cols'][0])
    c.put(capsule(G(*B(0.8, 14.2)), G(*B(1.0, 12.4)), 0.45, 0.4) & capp, cloak['cols'][0])
    c.part(ellipse(*G(*B(3.4, 13.0)), 1.0, 1.0), R_GOLD, base=2, hi=1, sh=1)


def torso_merchant(c, B, R, pose):
    """Long ochre coat open over a burgundy waistcoat and cream shirt, heavy belt with a gold buckle, coin purse."""
    coat = R['coat']
    vest = R['vest']
    hip = pose['hip']

    def W(fx, fy):
        return (hip[0] + fx, hip[1] + fy)

    # 1. open coat skirts hanging to the knees (back panel and front panel with a gap between)
    back_panel = poly(GS([W(-7.8, 2.4), W(0.8, 2.2), W(0.5, -4.0), W(1.0, -11.4), W(-2.4, -12.8), W(-6.6, -12.4),
                          W(-8.8, -8.4), W(-8.8, -3.4)]))
    c.part(back_panel, coat, base=1, hi=1, sh=1, deep=1)
    c.put(capsule(G(*W(-5.6, 1.0)), G(*W(-6.4, -11.4)), 0.55, 0.5) & back_panel, coat['cols'][0])
    c.put(capsule(G(*W(-2.0, 0.6)), G(*W(-2.2, -11.6)), 0.45, 0.4) & back_panel, coat['cols'][3])
    front_panel = poly(GS([W(1.6, 2.2), W(7.4, 1.8), W(9.2, -2.4), W(9.0, -8.0), W(7.4, -11.8), W(4.4, -12.6),
                           W(2.8, -11.4), W(2.0, -6.0)]))
    c.part(front_panel, coat, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*W(6.4, 1.0)), G(*W(7.4, -11.0)), 0.5, 0.45) & front_panel, coat['cols'][1])
    c.put(capsule(G(*W(3.2, 0.6)), G(*W(3.2, -9.6)), 0.45, 0.4) & front_panel, coat['cols'][4])
    c.put(capsule(G(*W(4.2, -12.0)), G(*W(7.2, -11.2)), 0.5, 0.45) & front_panel, coat['cols'][3])
    # 2. coat body over the torso
    body = poly(GS([B(-6.6, -3.4), B(-7.6, 1.8), B(-7.6, 8.6), B(-6.4, 12.8), B(-3.2, 15.2), B(0.6, 15.4),
                    B(4.2, 14.4), B(6.8, 11.8), B(7.8, 7.4), B(7.4, 1.8), B(6.6, -3.0)]))
    c.part(body, coat, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(-6.0, 9.6)), G(*B(-5.4, 2.4)), 0.55, 0.5) & body, coat['cols'][1])
    c.put(capsule(G(*B(-5.6, 11.8)), G(*B(-4.0, 8.2)), 0.45, 0.4) & body, coat['cols'][4])
    # 3. waistcoat showing in the open front
    vopen = poly(GS([B(-0.6, 14.4), B(3.2, 14.8), B(6.0, 11.0), B(6.8, 5.6), B(6.4, 0.8), B(2.0, 0.4),
                     B(1.4, 6.0), B(0.6, 11.0)])) & body
    c.part(vopen, vest, base=2, hi=1, sh=1, deep=1)
    c.put(capsule(G(*B(2.2, 13.0)), G(*B(1.6, 1.4)), 0.5, 0.45) & vopen, vest['cols'][1])
    c.put(capsule(G(*B(4.4, 12.4)), G(*B(5.6, 8.0)), 0.45, 0.4) & vopen, vest['cols'][3])
    for bx, by in ((5.2, 10.2), (5.4, 8.0), (5.2, 5.8), (4.8, 3.6)):
        c.part(ellipse(*G(*B(bx, by)), 0.8, 0.8) & vopen, R_GOLD, base=2, hi=1, sh=1)
    # gold watch chain looping from a button into the vest pocket
    c.put(capsule(G(*B(4.6, 5.2)), G(*B(3.0, 3.8)), 0.42, 0.4) & vopen, R_GOLD['cols'][3])
    c.put(capsule(G(*B(3.0, 3.8)), G(*B(2.2, 2.0)), 0.42, 0.4) & vopen, R_GOLD['cols'][2])
    # 4. lapel and front edge of the coat
    lapel = poly(GS([B(-0.8, 14.4), B(1.0, 15.8), B(2.0, 11.8), B(0.4, 11.0)]))
    c.part(lapel, coat, base=3, hi=1, sh=1)
    c.put(capsule(G(*B(3.2, 14.8)), G(*B(6.4, 0.8)), 0.55, 0.5) & vopen, coat['cols'][3])
    # 5. heavy belt over the coat, gold buckle, coin purse at the near hip
    belt = poly(GS([B(-7.6, -3.0), B(7.6, -2.6), B(7.5, 0.4), B(-7.4, 0.0)]))
    c.part(belt, R_LEATHER_DK, base=2, hi=1, sh=1)
    buckle = poly(GS([B(2.2, -2.9), B(5.6, -2.7), B(5.5, 0.2), B(2.1, 0.0)]))
    c.part(buckle, R_GOLD, base=2, hi=1, sh=1)
    c.fill(poly(GS([B(3.0, -2.0), B(4.5, -1.9), B(4.4, -0.6), B(2.9, -0.7)])), R_GOLD['cols'][0])
    purse = ellipse(*G(*W(5.8, -3.6)), 2.8, 3.1)
    c.part(purse, R_LEATHER, base=2, hi=1, sh=1)
    c.put(capsule(G(*W(3.6, -1.8)), G(*W(8.0, -1.6)), 0.6, 0.5) & purse, R_LEATHER_DK['cols'][1])
    c.fill(capsule(G(*W(4.4, -1.2)), G(*W(4.8, -2.4)), 0.42, 0.4) & purse, R_GOLD['cols'][3])
    c.fill(ellipse(*G(*W(5.4, -4.4)), 0.6, 0.6) & purse, R_GOLD['cols'][4])


# ---------------------------------------------------------------------------
# Roles
# ---------------------------------------------------------------------------
ROLES = {
    'woodcutter': dict(
        label='Woodcutter', hip_h=28.2, torso_up=14.6, sh=3.4, head_up=21.4, head_f=1.3, head_s=1.04,
        arm_u=8.6, arm_f=8.2, arm_r=3.6, fore_r=3.0, hand_r=2.8, roll_sleeve=True,
        thigh=11.8, shin=11.4, thigh_r=(4.2, 3.7), knee_r=3.7, shin_r=(3.6, 3.0), leg_dx=2.0,
        foot_f=5.4, foot_b=-5.8, leg=R_TROUSER_W, stock=None, boot=R_BOOT,
        bw=7.2, ww=6.4, kneel_hip=10.8,
        skin=R_SKIN_A, hair=R_HAIR_BR, top=R_SHIRT_W, torso=torso_woodcutter, head=head_woodcutter,
    ),
    'cook': dict(
        label='Cook', hip_h=25.8, torso_up=13.0, sh=3.0, head_up=19.6, head_f=1.2, head_s=1.03,
        arm_u=7.4, arm_f=7.0, arm_r=3.5, fore_r=3.0, hand_r=2.7, roll_sleeve=False,
        thigh=10.8, shin=10.4, thigh_r=(4.1, 3.7), knee_r=3.6, shin_r=(3.4, 2.8), leg_dx=1.9,
        foot_f=4.8, foot_b=-5.4, leg=R_STOCK_C, stock=None, boot=R_LEATHER,
        bw=6.8, ww=6.6, kneel_hip=10.0,
        skin=R_SKIN_B, hair=R_HAIR_CG, top=R_DRESS_C, torso=torso_cook, head=head_cook, apron=R_APRON_C, dress=R_DRESS_C,
    ),
    'scout': dict(
        label='Scout', hip_h=27.4, torso_up=13.4, sh=3.0, head_up=20.2, head_f=1.2, head_s=0.95,
        arm_u=8.0, arm_f=7.6, arm_r=3.2, fore_r=2.65, hand_r=2.5, roll_sleeve=False,
        thigh=11.4, shin=11.0, thigh_r=(3.7, 3.2), knee_r=3.2, shin_r=(3.1, 2.6), leg_dx=1.8,
        foot_f=4.8, foot_b=-5.2, leg=R_TROUSER_S, stock=None, boot=R_BOOT,
        bw=6.0, ww=5.4, kneel_hip=10.2,
        skin=R_SKIN_C, hair=R_HAIR_DK, top=R_TUNIC_S, torso=torso_scout, head=head_scout,
        cloak=R_CLOAK_S, scarf=R_SCARF_S, cap=R_CAP_S, tunic=R_TUNIC_S,
    ),
    'merchant': dict(
        label='Merchant', hip_h=27.6, torso_up=14.0, sh=3.2, head_up=21.0, head_f=1.3, head_s=1.0,
        arm_u=8.4, arm_f=8.0, arm_r=3.5, fore_r=2.9, hand_r=2.7, roll_sleeve=False,
        thigh=11.6, shin=11.2, thigh_r=(4.0, 3.6), knee_r=3.5, shin_r=(3.4, 2.8), leg_dx=1.9,
        foot_f=5.0, foot_b=-5.4, leg=R_TROUSER_M, stock=None, boot=R_BOOT,
        bw=6.8, ww=6.6, kneel_hip=10.4,
        skin=R_SKIN_D, hair=R_HAIR_BR, top=R_COAT_M, torso=torso_merchant, head=head_merchant,
        coat=R_COAT_M, vest=R_VEST_M, shirt=R_SHIRT_M, hat=R_HAT_M, gold=R_GOLD,
    ),
}

ROLE_IDS = ('woodcutter', 'cook', 'scout', 'merchant')


# ---------------------------------------------------------------------------
# Rope binding (captured state)
# ---------------------------------------------------------------------------
def draw_rope_bound(c, B, R, pose):
    """Warm hemp rope pinning the captive's arms: two wraps across the chest and arms, a back knot with loose ends."""
    up = R['torso_up']
    bw, ww = R['bw'], R['ww']
    fray = pose.get('rope_fray', 0)
    a1, b1 = B(-bw - 0.2, up - 2.2), B(ww + 0.2, 8.2)
    a2, b2 = B(-bw - 0.6, up - 5.8), B(ww - 0.2, 4.8)
    rope_seg(c, a1, b1, 1.22)
    rope_seg(c, a2, b2, 1.22)
    # back knot with two loose hemp ends
    kp = B(-bw - 1.0, up - 7.0)
    rope_seg(c, kp, B(-bw - 2.6, up - 11.2), 1.05)
    rope_seg(c, kp, B(-bw - 0.2, up - 11.6), 1.0)
    rope_knot(c, kp, 1.8)
    # frayed fibers sticking out of the wraps (rope takes damage)
    if fray >= 1:
        for (pa, pb), fr_list in (((a1, b1), (0.2, 0.58, 0.82)), ((a2, b2), (0.3, 0.7, 0.9))):
            nx, ny = _perp(pa, pb)
            if ny < 0:
                nx, ny = -nx, -ny
            for i, t in enumerate(fr_list[:fray]):
                pc = lerp(pa, pb, t)
                sgn = 1 if i % 2 == 0 else -1
                d = (nx * 0.9 + 0.35 * sgn + 0.5, ny * 0.9 + 0.5)
                dl = vlen(d) or 1.0
                a = (pc[0] + d[0] / dl * 1.1, pc[1] + d[1] / dl * 1.1)
                b = (pc[0] + d[0] / dl * (2.6 + 0.3 * (i % 2)), pc[1] + d[1] / dl * (2.6 + 0.3 * (i % 2)))
                c.part(capsule(G(*a), G(*b), 0.62, 0.4), R_ROPE, base=3, hi=1, sh=0)
    # rope tying the folded legs (segments in world coordinates)
    for seg in pose.get('rope_legs', []):
        rope_seg(c, seg[0], seg[1], seg[2] if len(seg) > 2 else 1.35)
    if pose.get('rope_leg_knot') is not None:
        rope_knot(c, pose['rope_leg_knot'], 1.6)


# ---------------------------------------------------------------------------
# Frame assembly
# ---------------------------------------------------------------------------
def _boot_low(pitch):
    """Lowest point of the boot sole below the ankle for a boot pitched by `pitch` degrees."""
    q = math.radians(pitch)
    return min(-2.9 * math.sin(q) - 3.3 * math.cos(q) - 0.95, 5.3 * math.sin(q) - 3.4 * math.cos(q) - 0.85)


_BOOT_FLAT = _boot_low(0.0)


def _plant(ankle, pitch):
    """Lift an ankle so a planted pitched boot keeps its sole on the same ground line as a flat boot."""
    if abs(pitch) > 50.0:
        return ankle
    return (ankle[0], ankle[1] + _BOOT_FLAT - _boot_low(pitch))


def build_figure(role, pose: dict) -> Canvas:
    c = Canvas()
    R = ROLES[role]
    hip = pose.get('hip', (0.0, R['hip_h']))
    lean = pose.get('lean', 0.0)

    def B(fx, fy):
        return add(hip, rot((fx, fy), lean))

    arms = pose.get('arms', 'normal')
    up = R['torso_up']
    sh = R['sh']

    # 1. far upper arm tucked behind the back when the arms are bound
    if arms == 'behind':
        c.part(capsule(G(*B(-2.6, up - 2.0)), G(*B(-R['bw'] - 1.2, 7.8)), R['arm_r'] - 0.2, R['fore_r']), R['top'], base=1, hi=1, sh=1)

    # 2. legs (far first); planted pitched boots are lifted so their sole stays on the ground line
    FL = pose.get('far_leg', {})
    NL = pose.get('near_leg', {})
    draw_leg(c, hip, _plant(FL.get('ankle', (R['foot_b'], AH)), FL.get('pitch', 0.0)), FL.get('pitch', 0.0), True, R, hip_dx=-R['leg_dx'], knee=FL.get('knee'))
    draw_leg(c, hip, _plant(NL.get('ankle', (R['foot_f'], AH)), NL.get('pitch', 0.0)), NL.get('pitch', 0.0), False, R, hip_dx=R['leg_dx'], knee=NL.get('knee'))

    # 3. torso and clothes
    R['torso'](c, B, R, pose)

    # 4. neck
    c.part(capsule(G(*B(0.3, up - 0.8)), G(*B(0.8, up + 3.0)), 2.45, 2.4), R['skin'], base=2, hi=1, sh=1)

    # 5. far arm
    if arms == 'normal':
        far_hand = pose.get('far_hand', (R['bw'] + 0.2, R['hip_h'] + 2.4))
        draw_arm(c, B(-2.4, up - 1.0), far_hand, far=True, R=R, elbow_pref=pose.get('far_elbow', 'down'),
                 hand=pose.get('far_hand_show', True), hand_pose=pose.get('far_pose', 'open'))

    # 6. head
    R['head'](c, B, R, pose.get('head_tilt', 0.0), pose.get('look', 0.0), pose.get('eyes', 'open'),
              pose.get('mouth', 0), pose.get('bob', (0.0, 0.0)))

    # 7. near arm
    if arms == 'normal':
        near_hand = pose.get('near_hand', (R['bw'] - 2.0, R['hip_h'] + 2.8))
        draw_arm(c, B(sh, up - 1.0), near_hand, far=False, R=R, elbow_pref=pose.get('near_elbow', 'down'),
                 hand=pose.get('near_hand_show', True), hand_pose=pose.get('near_pose', 'open'))
    else:
        # bound: the near upper arm is pulled back behind the body
        c.part(capsule(G(*B(sh - 0.4, up - 1.8)), G(*B(-R['bw'] - 0.4, 8.4)), R['arm_r'], R['fore_r'] + 0.3), R['top'], base=2, hi=1, sh=1)
        c.put(capsule(G(*B(sh - 1.2, up - 3.2)), G(*B(-R['bw'] + 0.8, 10.8)), 0.5, 0.45), R['top']['cols'][1])

    # 8. rope binding, dropped rope pieces and flying hemp bits
    if pose.get('rope', False):
        draw_rope_bound(c, B, R, pose)
    for item in pose.get('ropes', []):
        if item[0] == 'path':
            rope_path(c, item[1], item[2] if len(item) > 2 else 1.3, R_ROPE_D)
        elif item[0] == 'knot':
            rope_knot(c, item[1], item[2], R_ROPE_D)
    for (bf, bh, ang, ln) in pose.get('bits', []):
        u = pdir(ang)
        c.part(capsule(G(bf, bh), G(bf + u[0] * ln, bh + u[1] * ln), 0.62, 0.42), R_ROPE, base=3, hi=1, sh=0)
    if pose.get('floor_clip', False):
        # kneeling / rising poses: cloth that reaches the floor is kept on the floor line
        keep = np.ones((pk.H, pk.W), dtype=bool)
        keep[87:, :] = False
        c.a &= keep

    c.outline(OUTLINE)
    return c


