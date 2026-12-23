"""Rusk, the Bandit Captain - pixel-art frame builder (Mission 1 boss).

Style: modern detailed pixel art, 1x logical pixel grid, 224x192 frame cell,
128 px visible height (2x a regular bandit's 64 px), feet anchor (112, 184).
Authored facing right; left-facing frames are mirrored copies.

Look: a mountain of a man - battered iron breastplate over a crimson tabard,
a torn crimson war cape, a grey wolf-pelt mantle across the shoulders, one huge
spiked iron pauldron on the far shoulder, heavy iron greaves and knee guards,
a scarred bald head under a riveted iron half-helm with a nasal bar and two
short horns, a braided black beard with gold rings, crimson war paint, and a
two-handed bandit cleaver (broad notched blade, gold runes, red rag on the
haft). A lit flask hangs at the belt for the Blazing Flask attack.

Geometry is authored in (forward, height) coordinates relative to the feet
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

OX, OY = 112, 184

OUTLINE = hexc('#120d14')
R_IRON = ramp('#141920', '#2a323d', '#434e5c', '#7c8797', '#c2ccd8')
R_IRON_DK = ramp('#0e1217', '#1a212a', '#2a3340', '#435164', '#6a7d94')
R_BLADE = ramp('#1b212a', '#3a4552', '#5d6a79', '#9aa7b6', '#dde5ee')
R_LEATHER = ramp('#1d1410', '#38261c', '#573a28', '#7c5637', '#a37a52')
R_LEATHER_DK = ramp('#150f0d', '#2a1d18', '#40302a', '#5c463a', '#7a604e')
R_CRIMSON = ramp('#2a0f16', '#551824', '#82242f', '#b83a3c', '#e0604e')
R_FUR = ramp('#2a211b', '#49382b', '#6b5540', '#8f7658', '#b39a78')
R_SKIN = ramp('#5c2e20', '#8c4f36', '#b8724d', '#d6956c', '#efb992')
R_HAIR = ramp('#100b0a', '#221815', '#37261e', '#503828', '#6a4c36')
R_GOLD = ramp('#4a3312', '#7d5a1e', '#b0842f', '#dcb054', '#f6dc8c')
R_RUST = ramp('#3b1f14', '#6b361d', '#9c4f26', '#c9733a', '#e59a55')
R_FIRE = ramp('#5a1608', '#a82a0c', '#e2661c', '#ffa62e', '#ffe58a')
R_DUST = ramp('#4e4438', '#7a6c5a', '#a3947c', '#c9bca2', '#e9dfc8')
R_WOOD = ramp('#241812', '#412c1e', '#61432c', '#856240', '#a9845c')
R_STONE = ramp('#161b22', '#2a323c', '#414c59', '#67737f', '#93a0ab')
R_SLASH = ramp('#7a2a1c', '#c2582a', '#ff9b3d', '#ffd27a', '#fff6dc')


# ---------------------------------------------------------------------------
# (forward, height) helpers
# ---------------------------------------------------------------------------

def G(f: float, h: float) -> tuple[float, float]:
    return (OX + f, OY - h)


def GS(points):
    return [G(f, h) for f, h in points]


def add(a, b):
    return (a[0] + b[0], a[1] + b[1])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def mul(a, k):
    return (a[0] * k, a[1] * k)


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


def ik2(root, target, l1, l2, pick=1):
    d = sub(target, root)
    dist = vlen(d)
    dist = max(abs(l1 - l2) + 0.05, min(dist, l1 + l2 - 0.05))
    ux, uy = d[0] / (vlen(d) or 1.0), d[1] / (vlen(d) or 1.0)
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
    hgt = math.sqrt(max(l1 * l1 - a * a, 0.0))
    px, py = -uy, ux
    k1 = (root[0] + ux * a + px * hgt, root[1] + uy * a + py * hgt)
    k2 = (root[0] + ux * a - px * hgt, root[1] + uy * a - py * hgt)
    return k1 if pick else k2


def arc_band(a0, a1, r_in, r_out, steps=18):
    """(f, h) polygon of an arc band between angles a0..a1 (degrees, 0 = forward, 90 = up)."""
    pts = []
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        d = pdir(a)
        pts.append((d[0] * r_out, d[1] * r_out))
    for i in range(steps, -1, -1):
        a = a0 + (a1 - a0) * i / steps
        d = pdir(a)
        pts.append((d[0] * r_in, d[1] * r_in))
    return pts


# ---------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------

def draw_cleaver(c: Canvas, grip, angle_deg: float, glow: float = 0.0, crim: float = 0.0) -> None:
    """Two-handed bandit cleaver. grip/angle in (f, h) space."""
    u = pdir(angle_deg)
    n = (-u[1], u[0])  # +n = counter-clockwise side (up when pointing forward)

    def P(s, t):
        return G(grip[0] + u[0] * s + n[0] * t, grip[1] + u[1] * s + n[1] * t)

    # Haft.
    haft = capsule(P(-30, 0), P(58, 0), 3.0, 3.4)
    c.part(haft, R_WOOD, base=2, hi=1, sh=1)
    for s in range(-22, 54, 8):
        wrap = capsule(P(s, 0), P(s + 3, 0), 3.8, 3.8)
        c.part(wrap, R_LEATHER_DK, base=2, hi=1, sh=1)
    # Pommel.
    c.part(ellipse(*P(-31, 0), 4.6, 4.6), R_IRON, base=2, hi=1, sh=1)
    # Guard.
    guard = round_poly([P(54, -12), P(60, -12), P(60, 12), P(54, 12)], 0.6)
    c.part(guard, R_GOLD, base=2, hi=1, sh=1)
    # Blade (spine on +n, cutting edge on -n, hooked tip).
    blade_pts = [P(58, 12), P(104, 13), P(121, 15), P(131, 5), P(128, -9), P(115, -21),
                 P(98, -25), P(80, -25), P(66, -20), P(58, -11)]
    blade = poly(blade_pts)
    c.part(blade, R_BLADE, base=2, hi=1, sh=1)
    # Cutting edge highlight along -n side.
    edge = poly([P(58, -11), P(66, -20), P(80, -25), P(98, -25), P(115, -21), P(128, -9),
                 P(126, -6), P(112, -17), P(97, -21), P(81, -21), P(69, -16), P(61, -8)])
    c.fill(edge, R_BLADE['cols'][4])
    # Fullers / runes along the spine.
    for s in (72, 86, 100, 112):
        rune = capsule(P(s, 4), P(s + 4, 6), 1.5, 1.5)
        c.fill(rune, R_GOLD['cols'][3])
    notch = poly([P(84, 13), P(94, 13), P(90, 6)])
    c.fill(notch, R_IRON_DK['cols'][1])
    if crim > 0.0:
        stain = poly([P(96, -18), P(116, -16), P(126, -6), P(118, -2), P(102, -10)])
        c.fill(stain, R_CRIMSON['cols'][2] if crim < 0.6 else R_CRIMSON['cols'][3])
    if glow > 0.0:
        gm = poly([P(60, -11), P(131, 4), P(129, -8), P(116, -21), P(98, -25), P(80, -25), P(66, -20), P(58, -11)])
        c.fill(gm & ~blade, R_FIRE['cols'][3])


def draw_slash(c: Canvas, a0: float, a1: float, r_in: float, r_out: float, pivot=(6, 70), alpha: float = 1.0) -> None:
    # Keep the sweep inside the 224x192 cell (the pivot is near the body centre).
    k = min(1.0, 92.0 / max(r_out, 1.0))
    r_in *= k
    r_out *= k
    pts = [(pivot[0] + f, pivot[1] + h) for f, h in arc_band(a0, a1, r_in, r_out, 22)]
    band = poly(GS(pts))
    c.fill(band, R_SLASH['cols'][1] if alpha < 0.75 else R_SLASH['cols'][2])
    inner = poly(GS([(pivot[0] + f, pivot[1] + h) for f, h in arc_band(a0 + 4, a1 - 4, (r_in + r_out) * 0.5, r_out - 2, 20)]))
    c.fill(inner & band, R_SLASH['cols'][3] if alpha >= 0.75 else R_SLASH['cols'][2])
    rim = poly(GS([(pivot[0] + f, pivot[1] + h) for f, h in arc_band(a0 + 8, a1 - 8, r_out - 8, r_out, 18)]))
    c.fill(rim & band, R_SLASH['cols'][4])


def draw_dust(c: Canvas, blobs) -> None:
    for (f, r, up) in blobs:
        m = ellipse(*G(f, up), r, r * 0.62)
        c.part(m, R_DUST, base=2, hi=1, sh=1)


def draw_cracks(c: Canvas, lines) -> None:
    for ln in lines:
        for (f0, h0), (f1, h1) in zip(ln, ln[1:]):
            m = capsule(G(f0, h0), G(f1, h1), 1.4, 1.4)
            c.fill(m, hexc('#0b0f15'))


def draw_aura(c: Canvas, strength: float) -> None:
    cols = R_FIRE['cols']
    for i, (r, a) in enumerate(((44, 0.0), (34, 0.5), (24, 0.9))):
        ring = ellipse(*G(0, 64), r * 1.02, r * 1.22) & ~ellipse(*G(0, 64), r * 0.74, r * 0.94)
        c.fill(ring, cols[1])
    for ang in range(-70, 80, 14):
        d = pdir(ang)
        tip = (d[0] * (40 + 6 * math.sin(strength * 6 + ang)), 64 + d[1] * (40 + 6 * math.sin(strength * 6 + ang)))
        c.fill(capsule(G(d[0] * 22, 64 + d[1] * 24), G(*tip), 4.0, 0.6), cols[2] if ang % 28 else cols[3])


def draw_flask(c: Canvas, hand) -> None:
    m = ellipse(*G(hand[0], hand[1] - 1), 5.6, 6.2)
    c.part(m, R_IRON_DK, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(hand[0], hand[1] + 4), 2.4, 2.6), R_LEATHER_DK['cols'][2])
    c.fill(capsule(G(hand[0] - 1, hand[1] - 7), G(hand[0] + 2, hand[1] - 11), 1.8, 1.4), R_FIRE['cols'][3])
    c.fill(capsule(G(hand[0] + 2, hand[1] - 11), G(hand[0] + 4, hand[1] - 15), 2.4, 0.8), R_FIRE['cols'][4])


def draw_throne(c: Canvas, at_f: float) -> None:
    """Throne of stolen swords and gold (back view, behind Rusk)."""
    # Dais and tall back.
    back = round_poly(GS([(at_f - 30, 4), (at_f - 28, 104), (at_f - 18, 116), (at_f - 4, 108), (at_f + 10, 118),
                          (at_f + 26, 106), (at_f + 28, 4)]), 0.7)
    c.part(back, R_WOOD, base=2, hi=1, sh=1)
    # Iron frame and sword blades sticking out of the back.
    for i, (sf, sh, ang) in enumerate(((-26, 108, 100), (-12, 116, 96), (4, 112, 84), (20, 110, 80))):
        tip = (at_f + sf + pdir(ang)[0] * 26, sh + pdir(ang)[1] * 26)
        c.fill(capsule(G(at_f + sf, sh - 8), G(*tip), 3.0, 1.2), R_IRON['cols'][3])
        c.fill(capsule(G(*tip), G(tip[0] + pdir(ang)[0] * 9, tip[1] + pdir(ang)[1] * 9), 2.4, 0.5), R_IRON['cols'][4])
        c.fill(capsule(G(at_f + sf - 5, sh - 12), G(at_f + sf + 5, sh - 12), 2.0, 2.0), R_GOLD['cols'][3])
    # Crimson cushion and gold studs.
    c.fill(round_poly(GS([(at_f - 22, 60), (at_f + 22, 60), (at_f + 24, 104), (at_f + 12, 110), (at_f - 12, 110), (at_f - 24, 104)]), 0.5), R_CRIMSON['cols'][2])
    c.fill(round_poly(GS([(at_f - 16, 64), (at_f + 16, 64), (at_f + 17, 80), (at_f - 17, 80)]), 0.5), R_CRIMSON['cols'][3])
    for gf in (-14, -5, 5, 14):
        c.fill(ellipse(*G(at_f + gf, 72), 2.0, 2.0), R_GOLD['cols'][3])


def draw_leg(c: Canvas, hip, ankle, foot_pitch: float, far: bool, boot_col=None) -> None:
    hip = (hip[0] + (0 if not far else -6), hip[1])
    knee = ik2(hip, ankle, 22.0, 22.0, 1)
    # Thigh: dark trousers.
    c.part(capsule(G(*hip), G(*knee), 12.5, 10.0), R_LEATHER_DK, base=1, hi=1, sh=1)
    # Knee guard (iron).
    c.part(ellipse(*G(*knee), 8.2, 8.6), R_IRON, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(knee[0] + 1, knee[1] + 2), 2.2, 2.2), R_IRON_DK['cols'][1])
    # Shin: iron greave.
    c.part(capsule(G(*knee), G(*ankle), 9.2, 7.8), R_IRON_DK, base=2, hi=1, sh=1)
    c.fill(capsule(G(knee[0] + 4, knee[1] - 3), G(ankle[0] + 3, ankle[1] + 3), 2.0, 1.4), R_IRON_DK['cols'][3])
    # Boot.
    fp = math.radians(foot_pitch)
    toe = (ankle[0] + 15.0 * math.cos(fp), ankle[1] + 1.0 + 3.0 * math.sin(fp) + 4.0 * math.sin(fp))
    heel = (ankle[0] - 6.0, ankle[1] + 1.0)
    boot = round_poly(GS([heel, toe, (toe[0], ankle[1] + 5.2), (heel[0] - 1.5, ankle[1] + 5.2)]), 0.8)
    boot |= capsule(G(heel[0], ankle[1] + 1.2), G(toe[0] - 1.0, ankle[1] + 3.2), 5.6, 4.8)
    c.part(boot, R_LEATHER if boot_col is None else boot_col, base=2, hi=1, sh=1)
    c.fill(capsule(G(toe[0] - 5.0, ankle[1] + 2.6), G(toe[0], ankle[1] + 3.0), 5.2, 4.2) & boot, R_IRON['cols'][2])
    c.fill(capsule(G(toe[0] - 4.0, ankle[1] + 4.6), G(toe[0], ankle[1] + 5.0), 2.6, 2.2) & boot, R_IRON['cols'][3])


def draw_arm(c: Canvas, shoulder, hand, far: bool, plated: bool = False) -> None:
    elbow = ik2(shoulder, hand, 20.0, 20.0, 0)
    # Upper arm (bare scarred skin with leather strap).
    c.part(capsule(G(*shoulder), G(*elbow), 12.0, 10.0), R_SKIN, base=2, hi=1, sh=1)
    if far:
        c.part(capsule(G(shoulder[0], shoulder[1]), G(*elbow), 12.0, 10.0), R_IRON_DK, base=2, hi=1, sh=1)
    else:
        strap = capsule(G(shoulder[0] - 2, shoulder[1] - 4), G(elbow[0], elbow[1] + 3), 4.0, 3.4)
        c.fill(strap, R_LEATHER['cols'][2])
    # Forearm: iron bracer.
    c.part(capsule(G(*elbow), G(*hand), 10.2, 8.8), R_IRON if plated or far else R_LEATHER_DK, base=2, hi=1, sh=1)
    c.fill(capsule(G(elbow[0] + 3, elbow[1] - 2), G(hand[0] + 2, hand[1] + 2), 2.2, 1.6), R_IRON['cols'][3])
    # Gauntlet hand.
    c.part(ellipse(*G(*hand), 7.0, 6.6), R_IRON_DK, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(hand[0] + 2, hand[1] + 1), 3.0, 2.6), R_IRON_DK['cols'][3])


def draw_torso(c: Canvas, hip, S, lean: float) -> None:
    hg = G(*hip)
    sg = G(*S)
    # Barrel torso: leather under-armour.
    c.part(capsule(hg, sg, 18.5, 23.0), R_LEATHER_DK, base=2, hi=1, sh=1)
    # Iron breastplate over the front half.
    front = rot((11, 0), lean)
    chest_c = (S[0] + front[0] - 1, S[1] - 13)
    plate = ellipse(*G(*chest_c), 19.5, 19.0) | round_poly(GS([
        (chest_c[0] - 15, chest_c[1] - 14), (chest_c[0] + 13, chest_c[1] - 16),
        (chest_c[0] + 18, chest_c[1] + 2), (chest_c[0] + 11, chest_c[1] + 19), (chest_c[0] - 12, chest_c[1] + 17),
        (chest_c[0] - 18, chest_c[1] + 2)]), 0.7)
    c.part(plate, R_IRON, base=2, hi=1, sh=1)
    # Plate seams and rivets.
    midf = chest_c[0] + 2
    c.fill(capsule(G(midf, chest_c[1] - 15), G(midf + 1, chest_c[1] + 16), 1.4, 1.4), R_IRON_DK['cols'][1])
    for rf in (-10, 10):
        for rh in (-10, 8):
            c.fill(ellipse(*G(chest_c[0] + rf, chest_c[1] + rh), 2.0, 2.0), R_IRON['cols'][4])
    # Gold rune on the chest.
    c.fill(capsule(G(chest_c[0] + 2, chest_c[1] + 2), G(chest_c[0] + 2, chest_c[1] + 12), 1.8, 1.8), R_GOLD['cols'][3])
    c.fill(capsule(G(chest_c[0] - 3, chest_c[1] + 6), G(chest_c[0] + 7, chest_c[1] + 6), 1.8, 1.8), R_GOLD['cols'][3])
    # Wolf-pelt mantle across the shoulders.
    pelt = round_poly(GS([
        (S[0] - 22, S[1] + 6), (S[0] - 10, S[1] + 13), (S[0] + 6, S[1] + 11), (S[0] + 16, S[1] + 4),
        (S[0] + 10, S[1] - 6), (S[0] - 8, S[1] - 8), (S[0] - 22, S[1] - 4)]), 0.8)
    c.part(pelt, R_FUR, base=2, hi=1, sh=1)
    for i, pf in enumerate(range(-18, 14, 5)):
        c.fill(capsule(G(S[0] + pf, S[1] + 4), G(S[0] + pf + 1, S[1] - 2 - (i % 2)), 1.2, 0.8), R_FUR['cols'][4])
    # Heavy belt with a gold-rimmed iron buckle and a skull plate.
    belt = round_poly(GS([(hip[0] - 19, hip[1] + 8), (hip[0] + 20, hip[1] + 8), (hip[0] + 21, hip[1] - 2), (hip[0] - 19, hip[1] - 3)]), 0.6)
    c.part(belt, R_LEATHER, base=2, hi=1, sh=1)
    c.part(round_poly(GS([(hip[0] + 8, hip[1] + 8), (hip[0] + 21, hip[1] + 8), (hip[0] + 21, hip[1] - 2), (hip[0] + 8, hip[1] - 2)]), 0.6), R_GOLD, base=2, hi=1, sh=1)
    c.fill(ellipse(*G(hip[0] + 14, hip[1] + 3), 2.6, 2.6), R_IRON_DK['cols'][1])
    # Crimson tabard strip hanging in front and the torn war skirt at the back.
    tab = round_poly(GS([(hip[0] - 2, hip[1] + 2), (hip[0] + 17, hip[1] + 2), (hip[0] + 20, hip[1] - 18), (hip[0] + 12, hip[1] - 26), (hip[0] + 5, hip[1] - 17), (hip[0] - 2, hip[1] - 22)]), 0.7)
    c.part(tab, R_CRIMSON, base=2, hi=1, sh=1)
    c.fill(capsule(G(hip[0] + 8, hip[1] - 2), G(hip[0] + 10, hip[1] - 20), 1.6, 1.6), R_GOLD['cols'][3])
    skirt = round_poly(GS([(hip[0] - 20, hip[1] + 4), (hip[0] - 2, hip[1] + 4), (hip[0] - 4, hip[1] - 20), (hip[0] - 14, hip[1] - 15), (hip[0] - 20, hip[1] - 22)]), 0.7)
    c.part(skirt, R_CRIMSON, base=1, hi=1, sh=1)
    # Iron tasset plates on the hips.
    for tf in (-16, 12):
        t = round_poly(GS([(hip[0] + tf, hip[1] + 2), (hip[0] + tf + 9, hip[1] + 2), (hip[0] + tf + 8, hip[1] - 10), (hip[0] + tf + 1, hip[1] - 11)]), 0.6)
        c.part(t, R_IRON_DK, base=2, hi=1, sh=1)


def draw_pauldron(c: Canvas, S) -> None:
    """Huge spiked iron pauldron on the far shoulder."""
    pc = (S[0] - 10, S[1] + 8)
    dome = ellipse(*G(*pc), 18.0, 15.5) | round_poly(GS([(pc[0] - 16, pc[1]), (pc[0] + 14, pc[1] + 6), (pc[0] + 12, pc[1] - 8), (pc[0] - 10, pc[1] - 12)]), 0.6)
    c.part(dome, R_IRON, base=2, hi=1, sh=1)
    c.fill(capsule(G(pc[0] - 10, pc[1] + 8), G(pc[0] + 10, pc[1] + 10), 2.0, 2.0), R_IRON_DK['cols'][1])
    c.fill(ellipse(*G(pc[0] - 4, pc[1] - 4), 2.2, 2.2), R_IRON['cols'][4])
    c.fill(ellipse(*G(pc[0] + 6, pc[1] - 2), 2.2, 2.2), R_IRON['cols'][4])
    # Three spikes.
    for sf, sh, ang in ((-16, 12, 130), (-6, 17, 100), (5, 16, 74)):
        base = (pc[0] + sf, pc[1] + sh - 8)
        d = pdir(ang)
        tip = (base[0] + d[0] * 13, base[1] + d[1] * 13)
        c.part(round_poly(GS([(base[0] - 4, base[1] - 1), (base[0] + 4, base[1] - 1), tip]), 0.5), R_IRON_DK, base=2, hi=1, sh=1)
        c.fill(capsule(G(*tip), G(tip[0] + d[0] * 2.4, tip[1] + d[1] * 2.4), 1.4, 0.6), R_IRON['cols'][4])


def draw_head(c: Canvas, HC, tilt: float, mouth: int = 0, eye: float = 0.0, glow: bool = False) -> None:
    hf, hh = HC
    # Neck.
    c.part(capsule(G(hf - 1, hh - 9), G(hf, hh + 2), 8.0, 8.0), R_SKIN, base=1, hi=1, sh=1)
    # Skull (bald, scarred).
    hc = (hf + tilt * 0.22, hh + 1.0)
    skull = ellipse(*G(*hc), 12.5, 13.0)
    c.part(skull, R_SKIN, base=2, hi=1, sh=1)
    # Brow ridge, nose and jaw.
    c.fill(round_poly(GS([(hf + 2, hh + 7), (hf + 12, hh + 6), (hf + 13, hh + 3), (hf + 2, hh + 3)]), 0.5), R_SKIN['cols'][1])
    c.fill(round_poly(GS([(hf + 11, hh + 4), (hf + 16, hh - 2), (hf + 12, hh - 4)]), 0.5), R_SKIN['cols'][3])
    # Eye socket and glowing eye.
    c.fill(ellipse(*G(hf + 7.5, hh + 2.0), 3.2, 2.4), R_SKIN['cols'][0])
    c.fill(ellipse(*G(hf + 8.0 + eye, hh + 2.0), 1.7, 1.4), hexc('#ffcf4a') if glow else hexc('#f2e6c8'))
    c.fill(ellipse(*G(hf + 8.6 + eye, hh + 2.0), 0.8, 0.9), hexc('#1a0f0a'))
    # Crimson war paint stripe across the eye.
    c.fill(round_poly(GS([(hf + 3, hh + 5.5), (hf + 12, hh + 5.5), (hf + 12, hh + 3.6), (hf + 3, hh + 3.6)]), 0.4), R_CRIMSON['cols'][3])
    # Scar.
    c.fill(capsule(G(hf + 1, hh + 9), G(hf + 5, hh - 1), 1.2, 1.2), R_CRIMSON['cols'][1])
    # Ear.
    c.fill(ellipse(*G(hf - 4, hh + 1), 2.6, 3.4), R_SKIN['cols'][1])
    # Big braided beard with two gold rings.
    beard_pts = [(hf - 2, hh - 3), (hf + 14, hh - 3), (hf + 17, hh - 11), (hf + 14, hh - 23), (hf + 8, hh - 17),
                 (hf + 3, hh - 25), (hf - 3, hh - 15), (hf - 5, hh - 8)]
    beard = round_poly(GS(beard_pts), 0.7)
    c.part(beard, R_HAIR, base=2, hi=1, sh=1)
    c.fill(capsule(G(hf + 6, hh - 4), G(hf + 7, hh - 21), 1.6, 1.0), R_HAIR['cols'][4])
    c.fill(capsule(G(hf + 1, hh - 5), G(hf + 2, hh - 16), 1.4, 0.9), R_HAIR['cols'][3])
    for (bf, bh) in ((hf + 8, hh - 10), (hf + 2, hh - 12)):
        c.fill(ellipse(*G(bf, bh), 2.2, 1.8) & beard, R_GOLD['cols'][3])
    # Mouth (0 closed, 1 open, 2 roar).
    if mouth >= 1:
        mh = 2.6 if mouth == 1 else 4.6
        mw = 5.0 if mouth == 1 else 6.4
        c.fill(ellipse(*G(hf + 9, hh - 5), mw, mh), hexc('#2a0d12'))
        if mouth == 2:
            c.fill(round_poly(GS([(hf + 4, hh - 3), (hf + 14, hh - 3), (hf + 13, hh - 5.4), (hf + 5, hh - 5.4)]), 0.3), hexc('#f2e6c8'))
            c.fill(ellipse(*G(hf + 9, hh - 7.6), 3.4, 1.8), hexc('#a83a44'))
    # Iron half-helm with nasal bar and rivets.
    helm = ellipse(*G(hf + tilt * 0.2, hh + 6.5), 14.0, 10.5) & round_poly(GS([(hf - 16, hh + 24), (hf + 17, hh + 24), (hf + 16, hh + 2), (hf - 15, hh + 5)]), 0.6)
    c.part(helm, R_IRON, base=2, hi=1, sh=1)
    c.fill(round_poly(GS([(hf - 14, hh + 3.5), (hf + 16, hh + 2.5), (hf + 16, hh + 0.6), (hf - 14, hh + 1.6)]), 0.4), R_IRON_DK['cols'][1])
    for rf in (-10, -2, 6, 12):
        c.fill(ellipse(*G(hf + rf, hh + 8.5), 1.6, 1.6), R_IRON['cols'][4])
    # Nasal bar.
    nasal = round_poly(GS([(hf + 10, hh + 6), (hf + 15, hh + 6), (hf + 16, hh - 3), (hf + 13, hh - 4), (hf + 10, hh + 1)]), 0.5)
    c.part(nasal, R_GOLD, base=2, hi=1, sh=1)
    # Two short horns.
    for (bf, bh, ang) in ((hf - 9, hh + 13, 158), (hf + 7, hh + 14, 40)):
        d = pdir(ang)
        b2 = (bf + d[0] * 8.5, bh + d[1] * 8.5)
        tip = (b2[0] + pdir(ang - 30)[0] * 5.5, b2[1] + pdir(ang - 30)[1] * 5.5)
        c.part(capsule(G(bf, bh), G(*b2), 4.4, 2.8), R_FUR, base=2, hi=1, sh=1)
        c.part(capsule(G(*b2), G(*tip), 2.8, 0.8), R_IRON, base=3, hi=1, sh=0)


# ---------------------------------------------------------------------------
# Full pose
# ---------------------------------------------------------------------------

DEFAULT_POSE = {
    'hip': (0.0, 46.0), 'lean': 6.0, 'head': 6.0, 'mouth': 0, 'eye': 0.0, 'glow': False,
    'foot_near': (9.0, 6.0, 0.0), 'foot_far': (-9.0, 6.0, 0.0),
    'grip': (25.0, 62.0), 'angle': 40.0, 'hand_near': None, 'hand_far': None,
    'flaps': 0.0, 'flask': False, 'flask_hand': None, 'throne': False,
    'dust': (), 'cracks': (), 'slash': (), 'aura': 0.0, 'cleaver': True, 'dropped': None,
    'crim': 0.0, 'glow_blade': 0.0, 'crouch': 0.0,
}


def build_pose(pose: dict) -> Canvas:
    p = dict(DEFAULT_POSE)
    p.update(pose)
    c = Canvas()
    if p['throne']:
        draw_throne(c, -16.0)
    if p['aura'] > 0.0:
        draw_aura(c, p['aura'])
    hip = p['hip']
    lean = p['lean']
    S = add(hip, rot((0.0, 42.0), lean))          # shoulder centre
    HC = add(S, add(rot((0.0, 18.0), lean + p['head'] * 0.5), (2.0, 0.0)))
    foot_near = (p['foot_near'][0], p['foot_near'][1], p['foot_near'][2])
    foot_far = (p['foot_far'][0], p['foot_far'][1], p['foot_far'][2])
    ankle_near = (foot_near[0], foot_near[1] + 1.0)
    ankle_far = (foot_far[0], foot_far[1] + 1.0)
    # Cape (behind everything).
    fl = p['flaps']
    cape = round_poly(GS([
        (S[0] - 8, S[1] + 6), (S[0] - 22 - fl * 4, S[1] - 4), (hip[0] - 34 - fl * 14, hip[1] - 12 - abs(fl) * 3),
        (hip[0] - 26 - fl * 11, hip[1] - 26 + abs(fl) * 2), (hip[0] - 18 - fl * 8, hip[1] - 18),
        (hip[0] - 10 - fl * 5, hip[1] - 30), (hip[0] - 4, hip[1] - 6), (S[0] - 4, S[1] + 2)]), 0.8)
    c.part(cape, R_CRIMSON, base=1, hi=1, sh=1)
    c.fill(capsule(G(S[0] - 16, S[1] - 2), G(hip[0] - 27 - fl * 10, hip[1] - 20), 1.6, 1.4), R_CRIMSON['cols'][0])
    # Far leg and far arm.
    draw_leg(c, hip, ankle_far, foot_far[2], True)
    SN = add(S, (-1.0, -3.0))
    SF = add(S, (-7.0, 0.0))
    grip = p['grip']
    u = pdir(p['angle'])
    if p['hand_near'] is not None:
        hand_near = p['hand_near']
    else:
        hand_near = (grip[0] - u[0] * 4.0, grip[1] - u[1] * 4.0)
    if p['hand_far'] is not None:
        hand_far = p['hand_far']
    elif p['flask']:
        hand_far = (grip[0] - u[0] * 16.0, grip[1] - u[1] * 16.0)
    else:
        hand_far = (grip[0] + u[0] * 14.0, grip[1] + u[1] * 14.0)
    draw_arm(c, SF, hand_far, True, plated=True)
    # Torso, pauldron, near leg.
    draw_torso(c, hip, S, lean)
    draw_pauldron(c, S)
    draw_leg(c, hip, ankle_near, foot_near[2], False)
    # Head.
    draw_head(c, HC, p['head'], int(p['mouth']), float(p['eye']), bool(p['glow']))
    # Dropped cleaver on the ground.
    if p['dropped'] is not None:
        draw_cleaver(c, p['dropped'][0], p['dropped'][1])
    # Cleaver and near arm.
    if p['cleaver']:
        draw_cleaver(c, grip, p['angle'], float(p['glow_blade']), float(p['crim']))
    draw_arm(c, SN, hand_near, False)
    if p['flask']:
        draw_flask(c, p['flask_hand'] if p['flask_hand'] is not None else hand_far)
    # Effects.
    for (a0, a1, r_in, r_out, alpha) in p['slash']:
        draw_slash(c, a0, a1, r_in, r_out, (4.0, 62.0), alpha)
    if p['cracks']:
        draw_cracks(c, p['cracks'])
    if p['dust']:
        draw_dust(c, p['dust'])
    c.outline(OUTLINE)
    return c


def sheet(images, cols: int, zoom: int, bg=(14, 22, 38, 255)) -> Image.Image:
    w, h = pk.W, pk.H
    rows = (len(images) + cols - 1) // cols
    out = Image.new('RGBA', (cols * w, rows * h), bg)
    for i, im in enumerate(images):
        out.paste(im, ((i % cols) * w, (i // cols) * h), im)
    if zoom != 1:
        out = out.resize((out.width * zoom, out.height * zoom), Image.NEAREST)
    return out
