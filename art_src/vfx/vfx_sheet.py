"""Realmbreakers — Production VFX sprite set (Phase 8).

Generates the pixel-art combat effect strips in client/assets/sprites/vfx/ and
the manifest vfx.json that client/src/core/vfx_kit.gd reads at runtime.

Every effect is authored at 1 texture pixel = 1 logical pixel (no upscaling, no
anti-aliasing, opaque pixels only; fade is drawn as fewer/smaller pixels per
frame). Palette ramps follow docs/ART_DIRECTION.md section 4.3.

Run:  /tmp/artenv/bin/python art_src/vfx/vfx_sheet.py
"""
from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'client' / 'assets' / 'sprites' / 'vfx'
REVIEW = ROOT / 'docs' / 'art'

META: dict = {}


# ---------------------------------------------------------------------------
# Palette ramps (ART_DIRECTION 4.3)
# ---------------------------------------------------------------------------
def R(*hexes):
    out = []
    for h in hexes:
        h = h.lstrip('#')
        out.append((int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255))
    return out


FIRE = R('#fff6d0', '#ffe07a', '#ff9b3d', '#e2522e', '#6e1f24')
ICE = R('#ffffff', '#f4fbff', '#a7e4f4', '#5fa6d8', '#314f8a')
HEAL = R('#f5ffe3', '#a8f0b6', '#58c99a', '#2f8a6e')
SHIELD = R('#ffffff', '#d9fbff', '#7ad9e6', '#3e8fc4', '#1f4f78')
ENRAGE = R('#ffe07a', '#ff9b3d', '#ff6a35', '#b3262e', '#5a1420')
LOOT = R('#ffffff', '#fff4c2', '#e2b85b', '#9b6a2e', '#5e3d1c')
HEMP = R('#fff0c4', '#f6dc9a', '#c58d4f', '#7a5230')
RESCUE = R('#f6dc9a', '#c58d4f', '#7de08f', '#3f9a6a', '#fff4c2')
ARCANE = R('#ffffff', '#e6f2ff', '#7ab8ff', '#4f6fe0', '#2b3a8a')
STEEL = R('#ffffff', '#e6edf5', '#aebccb', '#6b7b90', '#3a4458')
BANDIT = R('#f4d2c0', '#c9836c', '#8f4a46', '#5a2a30', '#3a1c24')
BOSS = R('#fff1dc', '#ffd0a0', '#ff8a4a', '#e2522e', '#8f2a2e', '#4a1622')
WOOD = R('#d8a56c', '#9b6a3e', '#5e3d24', '#3a2416')
DUST = R('#e0c9a0', '#b89368', '#7c6248', '#4c3a2c')
THIRST = R('#cfe6ef', '#9fc4d4', '#5f8798', '#34505e')
GLASS_BLUE = R('#e6f2ff', '#7ab8ff', '#4f6fe0', '#2b3a8a')
CRYSTAL_PALE = R('#ffffff', '#eef2fa', '#c9d4e6', '#93a2bc', '#5a6880')
RELIC = R('#fff6d8', '#ffd76a', '#e2b85b', '#b07ae0', '#6b3fa8', '#3a2366')


# ---------------------------------------------------------------------------
# Pixel primitives (opaque pixels only)
# ---------------------------------------------------------------------------
def new(w: int, h: int) -> Image.Image:
    return Image.new('RGBA', (w, h), (0, 0, 0, 0))


def put(img: Image.Image, x, y, col) -> None:
    xi, yi = int(x), int(y)
    if 0 <= xi < img.width and 0 <= yi < img.height:
        img.putpixel((xi, yi), col)


def rnd(i, seed=0.0) -> float:
    v = math.sin(i * 12.9898 + seed * 78.233) * 43758.5453
    return v - math.floor(v)


def disc(img: Image.Image, cx: float, cy: float, r: float, col, jitter: float = 0.0, seed: float = 0.0) -> None:
    if r <= 0:
        return
    span = r * (1.0 + abs(jitter)) + 2.0
    for y in range(max(0, int(cy - span)), min(img.height, int(cy + span) + 1)):
        for x in range(max(0, int(cx - span)), min(img.width, int(cx + span) + 1)):
            dx = x + 0.5 - cx
            dy = y + 0.5 - cy
            d = math.hypot(dx, dy)
            rr = r
            if jitter > 0.0:
                ang = math.atan2(dy, dx)
                rr = r * (1.0 + jitter * (math.sin(ang * 3.0 + seed) * 0.55 + math.sin(ang * 5.0 + seed * 2.3) * 0.45))
            if d <= rr:
                put(img, x, y, col)


def ring(img: Image.Image, cx: float, cy: float, r_out: float, thick: float, col, jitter: float = 0.0, seed: float = 0.0) -> None:
    if r_out <= 0 or thick <= 0:
        return
    r_in = max(0.0, r_out - thick)
    span = r_out * (1.0 + abs(jitter)) + 2.0
    for y in range(max(0, int(cy - span)), min(img.height, int(cy + span) + 1)):
        for x in range(max(0, int(cx - span)), min(img.width, int(cx + span) + 1)):
            dx = x + 0.5 - cx
            dy = y + 0.5 - cy
            d = math.hypot(dx, dy)
            rr = r_out
            if jitter > 0.0:
                ang = math.atan2(dy, dx)
                rr = r_out * (1.0 + jitter * (math.sin(ang * 3.0 + seed) * 0.55 + math.sin(ang * 5.0 + seed * 2.3) * 0.45))
            if r_in < d <= rr:
                put(img, x, y, col)


def ell_ring(img: Image.Image, cx: float, cy: float, rx: float, ry: float, col, thick: float = 1.0, dashes: int = 0, phase: float = 0.0) -> None:
    if rx <= 0.5 or ry <= 0.5:
        return
    for y in range(max(0, int(cy - ry - thick - 1)), min(img.height, int(cy + ry + thick + 2))):
        for x in range(max(0, int(cx - rx - thick - 1)), min(img.width, int(cx + rx + thick + 2))):
            u = (x + 0.5 - cx) / max(0.01, rx - thick * 0.5)
            v = (y + 0.5 - cy) / max(0.01, ry - thick * 0.5 * 0.6)
            d = math.hypot(u, v)
            outer = 1.0 + thick / max(0.01, rx)
            if 1.0 - thick / max(0.01, rx) <= d <= outer:
                if dashes > 0:
                    ang = (math.atan2(v, u) + math.pi) / (2.0 * math.pi)
                    if int(ang * dashes + phase) % 2 == 1:
                        continue
                put(img, x, y, col)


def line(img: Image.Image, x0: float, y0: float, x1: float, y1: float, col) -> None:
    steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 1.6) + 1
    for i in range(steps + 1):
        t = i / float(steps)
        put(img, round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t), col)


def star4(img: Image.Image, cx: int, cy: int, long: int, diag: int, core, arm, diag_col=None) -> None:
    if long <= 0 and diag <= 0:
        return
    for i in range(-long, long + 1):
        put(img, cx + i, cy, core if abs(i) <= max(1, long // 3) else arm)
        put(img, cx, cy + i, core if abs(i) <= max(1, long // 3) else arm)
    if diag > 0:
        c = diag_col if diag_col is not None else arm
        for i in range(1, diag + 1):
            put(img, cx + i, cy + i, c)
            put(img, cx - i, cy + i, c)
            put(img, cx + i, cy - i, c)
            put(img, cx - i, cy - i, c)


def diamond(img: Image.Image, cx: int, cy: int, half_w: int, half_h: int, left, right, core=None, top_shift: int = 0) -> None:
    """Vertical crystal shard: two-tone diamond with an optional core column."""
    for dy in range(-half_h, half_h + 1):
        t = 1.0 - abs(dy) / float(max(1, half_h))
        w = max(0, int(round(half_w * t)))
        y = cy + dy
        for dx in range(-w, w + 1):
            if dx >= 0:
                put(img, cx + dx, y + top_shift * (1 if dy < 0 else 0), core if (core is not None and dx == 0) else right)
            else:
                put(img, cx + dx, y, left)


# ---------------------------------------------------------------------------
# Projectiles (8 directions: 0=E, 1=SE, 2=S, 3=SW, 4=W, 5=NW, 6=N, 7=NE)
# ---------------------------------------------------------------------------
DIRS = 8


def draw_arrow(img: Image.Image, cx: float, cy: float, ang: float, pal, frame: int, length: float = 24.0, thick: float = 1.0) -> None:
    vx, vy = math.cos(ang), math.sin(ang)
    nx, ny = -vy, vx
    tail_d, neck_d, tip_d = -length * 0.44, length * 0.30, length * 0.50
    steps = int(length * 1.6)
    for i in range(steps + 1):
        d = tail_d + (neck_d - tail_d) * i / steps
        x = cx + vx * d
        y = cy + vy * d
        put(img, round(x), round(y), pal['shaft'])
        if thick > 1.0:
            put(img, round(x + nx * 0.8), round(y + ny * 0.8), pal['shaft_dark'])
    # Arrow head: narrow steel triangle.
    for i in range(5):
        u = i / 4.0
        d = neck_d + (tip_d - neck_d) * u
        px = cx + vx * d
        py = cy + vy * d
        w = 1.45 * (1.0 - u * 0.8)
        put(img, round(px + nx * w), round(py + ny * w), pal['head'])
        put(img, round(px), round(py), pal['head_hi'])
        put(img, round(px - nx * w), round(py - ny * w), pal['head'])
    # Fletching: two pairs of feather pixels at the tail.
    for j in range(3):
        d = tail_d + j * 1.6
        bx = cx + vx * d
        by = cy + vy * d
        for s in (-2.3, 2.3):
            put(img, round(bx + nx * s), round(by + ny * s), pal['fletch'])
        put(img, round(bx + nx * 1.4), round(by + ny * 1.4), pal['fletch_dark'])
        put(img, round(bx - nx * 1.4), round(by - ny * 1.4), pal['fletch_dark'])
    # Motion streak on the second frame.
    if frame == 1:
        for d in (-length * 0.62, -length * 0.80, -length * 0.96):
            put(img, round(cx + vx * d), round(cy + vy * d), pal['streak'])
            if thick > 1.0:
                put(img, round(cx + vx * (d - 1.5)), round(cy + vy * (d - 1.5)), pal['streak'])


def fx_arrow_player() -> list:
    pal = dict(shaft=WOOD[0], shaft_dark=WOOD[2], head=STEEL[2], head_hi=STEEL[0], fletch=STEEL[1], fletch_dark=STEEL[3], streak=STEEL[2])
    out = []
    for d in range(DIRS):
        ang = d * math.pi / 4.0
        fr = []
        for f in range(2):
            im = new(32, 32)
            draw_arrow(im, 16.0, 16.0, ang, pal, f, 24.0, 1.0)
            fr.append(im)
        out.append(fr)
    return out


def fx_arrow_enemy() -> list:
    pal = dict(shaft=WOOD[2], shaft_dark=WOOD[3], head=FIRE[1], head_hi=FIRE[0], fletch=R('#c23a3a')[0], fletch_dark=R('#7c1f2b')[0], streak=R('#a85a4a')[0])
    out = []
    for d in range(DIRS):
        ang = d * math.pi / 4.0
        fr = []
        for f in range(2):
            im = new(32, 32)
            draw_arrow(im, 16.0, 16.0, ang, pal, f, 24.0, 2.0)
            fr.append(im)
        out.append(fr)
    return out


def fx_knife_enemy() -> list:
    out = []
    for d in range(DIRS):
        ang = d * math.pi / 4.0
        fr = []
        for f in range(4):
            im = new(24, 24)
            vx, vy = math.cos(ang), math.sin(ang)
            nx, ny = -vy, vx
            spin = (f % 2) * 1.0  # blade flips edge on alternating frames: spinning blade
            for i in range(-6, 7):
                px = 12 + vx * i
                py = 12 + vy * i
                if i < 0:
                    put(im, round(px), round(py), BANDIT[3])
                    if i > -4:
                        put(im, round(px + nx * spin), round(py + ny * spin), BANDIT[2])
                else:
                    put(im, round(px), round(py), STEEL[1] if spin > 0 else STEEL[2])
            put(im, round(12 + vx * 6), round(12 + vy * 6), STEEL[0])
            put(im, round(12 - vx * 2), round(12 - vy * 2), BANDIT[4])
            # Trailing glint pixels.
            if f in (1, 2):
                put(im, round(12 - vx * 9), round(12 - vy * 9), BANDIT[1])
            if f == 3:
                put(im, round(12 - vx * 10 + nx * 2), round(12 - vy * 10 + ny * 2), FIRE[2])
            fr.append(im)
        out.append(fr)
    return out


def fx_fireball() -> list:
    out = []
    for d in range(DIRS):
        ang = d * math.pi / 4.0
        vx, vy = math.cos(ang), math.sin(ang)
        nx, ny = -vy, vx
        fr = []
        for f in range(4):
            im = new(32, 32)
            # Tail embers behind the ball.
            for i in range(7):
                dist = 4.4 + i * 1.45
                off = math.sin(f * 1.3 + i * 1.7) * (0.9 + i * 0.2)
                x = 16 - vx * dist + nx * off
                y = 16 - vy * dist + ny * off
                col = FIRE[3] if i < 2 else (FIRE[2] if i < 4 else FIRE[4])
                put(im, round(x), round(y), col)
                if i < 3:
                    put(im, round(x + nx * 1.0), round(y + ny * 1.0), FIRE[2])
            # Flaming body: ragged outer, mid, core.
            disc(im, 16, 16, 6.2 + 0.5 * math.sin(f * 1.57), FIRE[3], 0.20, f * 1.1)
            disc(im, 16, 16, 4.9 + 0.4 * math.sin(f * 1.57 + 1.0), FIRE[2], 0.12, f * 1.7 + 0.6)
            disc(im, 16, 16, 3.0 + 0.3 * math.sin(f * 1.57 + 2.0), FIRE[1])
            disc(im, 16, 16, 1.6, FIRE[0])
            # Ember specks.
            for k in range(1):
                a2 = ang + 2.2 + f * 0.6
                put(im, round(16 + math.cos(a2) * 8.5), round(16 + math.sin(a2) * 8.5), FIRE[1])
            fr.append(im)
        out.append(fr)
    return out


def fx_radiant_bolt() -> list:
    out = []
    for d in range(DIRS):
        ang = d * math.pi / 4.0
        vx, vy = math.cos(ang), math.sin(ang)
        nx, ny = -vy, vx
        fr = []
        for f in range(4):
            im = new(32, 32)
            # Tail of light.
            for i in range(5):
                dist = 5.0 + i * 2.0
                x = 16 - vx * dist + nx * math.sin(f * 1.4 + i) * 0.9
                y = 16 - vy * dist + ny * math.sin(f * 1.4 + i) * 0.9
                put(im, round(x), round(y), LOOT[1] if i < 2 else (LOOT[2] if i < 4 else LOOT[3]))
                if i < 2:
                    put(im, round(x + nx * 1.1), round(y + ny * 1.1), LOOT[2])
            disc(im, 16, 16, 5.6, LOOT[3], 0.10, f * 0.9)
            disc(im, 16, 16, 4.4, LOOT[2])
            disc(im, 16, 16, 3.0, LOOT[1])
            disc(im, 16, 16, 1.6, LOOT[0])
            # Four-point halo that turns a quarter step each frame.
            rot = f * math.pi / 8.0
            for k in range(4):
                a2 = rot + k * math.pi / 2.0
                for rr in (6.5, 8.0):
                    put(im, round(16 + math.cos(a2) * rr), round(16 + math.sin(a2) * rr), LOOT[1])
            put(im, round(16 + math.cos(rot + 0.8) * 9.5), round(16 + math.sin(rot + 0.8) * 9.5), LOOT[0])
            fr.append(im)
        out.append(fr)
    return out


def fx_ice_shard() -> list:
    out = []
    for d in range(DIRS):
        ang = d * math.pi / 4.0
        vx, vy = math.cos(ang), math.sin(ang)
        nx, ny = -vy, vx
        fr = []
        for f in range(2):
            im = new(24, 24)
            for i in range(-3, 6):
                x = 12 + vx * i
                y = 12 + vy * i
                w = 1.8 * (1.0 - abs(i - 1.5) / 5.0)
                for s in (-w, 0.0, w):
                    col = ICE[0] if (s == 0.0 and i > 1) else (ICE[1] if s == 0.0 else (ICE[2] if s > 0 else ICE[3]))
                    put(im, round(x + nx * s), round(y + ny * s), col)
            if f == 1:
                put(im, round(12 - vx * 8), round(12 - vy * 8), ICE[2])
                put(im, round(12 - vx * 10 + nx), round(12 - vy * 10 + ny), ICE[3])
            put(im, round(12 - vx * 6 + nx * 2.2), round(12 - vy * 6 + ny * 2.2), ICE[1])
            fr.append(im)
        out.append(fr)
    return out


# ---------------------------------------------------------------------------
# Melee crescents (dirs=2: right, left)
# ---------------------------------------------------------------------------
def draw_crescent(img: Image.Image, cx: float, cy: float, R: float, a0: float, a1: float, thick: float, ramp, phase: float, trail: bool = True) -> None:
    """Crescent smear between a0 and a1 (radians, 0 = +x). ramp = [edge, mid, body, dark, tail]."""
    for y in range(img.height):
        for x in range(img.width):
            dx = x + 0.5 - cx
            dy = y + 0.5 - cy
            r = math.hypot(dx, dy)
            if r < R - thick - 2 or r > R + 2:
                continue
            ang = math.atan2(dy, dx)
            # Wrap into the arc range.
            while ang < a0:
                ang += 2.0 * math.pi
            while ang > a0 + 2.0 * math.pi:
                ang -= 2.0 * math.pi
            if ang < a0 or ang > a1:
                continue
            tt = (ang - a0) / max(0.0001, a1 - a0)
            taper = math.sin(math.pi * tt) ** 0.65
            inner = R - thick * taper
            if r < inner or r > R:
                continue
            q = (r - inner) / max(0.001, R - inner)
            q += 0.10 * math.sin(ang * 26.0 + phase * 5.0)
            if q > 0.70:
                col = ramp[0]
            elif q > 0.46:
                col = ramp[1]
            elif q > 0.24:
                col = ramp[2]
            elif q > 0.10:
                col = ramp[3]
            else:
                col = ramp[4]
            put(img, x, y, col)


def fx_slash(name: str, size: int, R: float, thick: float, ramp, mirror_dirs: bool = True) -> list:
    c = size / 2.0
    out = []
    for d in range(2):
        sgn = 1.0 if d == 0 else -1.0
        fr = []
        for f in range(4):
            im = new(size, size)
            if f == 0:
                draw_crescent(im, c, c, R * 0.90, math.radians(-62) * sgn if sgn > 0 else math.radians(118), math.radians(40), thick * 0.55, ramp, 0.0)
            elif f == 1:
                a0 = math.radians(-78) if sgn > 0 else math.radians(102)
                draw_crescent(im, c, c, R, a0, a0 + math.radians(150) * sgn, thick, ramp, 1.0)
                # Speed lines along the outer edge.
                for k in range(3):
                    a = a0 + math.radians(24 + k * 44) * sgn
                    put(im, round(c + math.cos(a) * (R + 1.5)), round(c + math.sin(a) * (R + 1.5)), ramp[0])
            elif f == 2:
                a0 = math.radians(-62) if sgn > 0 else math.radians(86)
                r2 = [ramp[1], ramp[2], ramp[3], ramp[4], ramp[4]]
                draw_crescent(im, c, c, R * 1.02, a0, a0 + math.radians(132) * sgn, thick * 0.72, r2, 2.0)
            else:
                a0 = math.radians(-20) if sgn > 0 else math.radians(40)
                r3 = [ramp[2], ramp[3], ramp[4], ramp[4], ramp[4]]
                draw_crescent(im, c, c, R * 1.04, a0, a0 + math.radians(84) * sgn, thick * 0.40, r3, 3.0)
                for k in range(2):
                    put(im, round(c + math.cos(math.radians(30 + k * 30)) * R), round(c + math.sin(math.radians(30 + k * 30)) * R * sgn), ramp[2])
            fr.append(im)
        out.append(fr)
    return out


def fx_slash_boss() -> list:
    ramp = [BOSS[0], BOSS[1], BOSS[2], BOSS[4], BOSS[5]]
    c = 64.0
    out = []
    for d in range(2):
        sgn = 1.0 if d == 0 else -1.0
        fr = []
        for f in range(5):
            im = new(128, 128)
            if f == 0:
                a0 = math.radians(-70) if sgn > 0 else math.radians(110)
                draw_crescent(im, c, c, 54.0, a0, a0 + math.radians(110) * sgn, 5.0, ramp, 0.0)
            elif f == 1:
                a0 = math.radians(-88) if sgn > 0 else math.radians(128)
                draw_crescent(im, c, c, 58.0, a0, a0 + math.radians(176) * sgn, 16.0, ramp, 1.0)
            elif f == 2:
                a0 = math.radians(-84) if sgn > 0 else math.radians(124)
                draw_crescent(im, c, c, 60.0, a0, a0 + math.radians(168) * sgn, 19.0, ramp, 2.0)
                for k in range(4):
                    a = (math.radians(-60 + k * 40) if sgn > 0 else math.radians(120 - k * 40))
                    put(im, round(c + math.cos(a) * 63.0), round(c + math.sin(a) * 63.0), BOSS[0])
            elif f == 3:
                a0 = math.radians(-62) if sgn > 0 else math.radians(96)
                r2 = [BOSS[1], BOSS[2], BOSS[3], BOSS[4], BOSS[5]]
                draw_crescent(im, c, c, 60.0, a0, a0 + math.radians(142) * sgn, 13.0, r2, 3.0)
            else:
                a0 = math.radians(-18) if sgn > 0 else math.radians(44)
                r3 = [BOSS[2], BOSS[3], BOSS[4], BOSS[5], BOSS[5]]
                draw_crescent(im, c, c, 59.0, a0, a0 + math.radians(80) * sgn, 7.0, r3, 4.0)
                for k in range(3):
                    a = (math.radians(0 + k * 26) if sgn > 0 else math.radians(180 - k * 26))
                    put(im, round(c + math.cos(a) * 56.0), round(c + math.sin(a) * 56.0), BOSS[3])
            fr.append(im)
        out.append(fr)
    return out


def fx_slash_whirl() -> list:
    ramp = [BOSS[0], BOSS[1], BOSS[2], BOSS[3], BOSS[4]]
    c = 68.0
    fr = []
    for f in range(4):
        im = new(144, 144)
        if f == 0:
            draw_crescent(im, c, c, 54.0, math.radians(-150), math.radians(-20), 6.0, ramp, 0.0)
            draw_crescent(im, c, c, 54.0, math.radians(30), math.radians(160), 6.0, ramp, 0.7)
        elif f == 1:
            draw_crescent(im, c, c, 60.0, math.radians(-200), math.radians(20), 15.0, ramp, 1.0)
            draw_crescent(im, c, c, 60.0, math.radians(-20), math.radians(200), 15.0, ramp, 1.6)
        elif f == 2:
            draw_crescent(im, c, c, 62.0, math.radians(-190), math.radians(170), 16.0, ramp, 2.2)
        else:
            r2 = [BOSS[1], BOSS[2], BOSS[3], BOSS[4], BOSS[5]]
            draw_crescent(im, c, c, 62.0, math.radians(-160), math.radians(-50), 8.0, r2, 3.0)
            draw_crescent(im, c, c, 62.0, math.radians(20), math.radians(130), 8.0, r2, 3.4)
        fr.append(im)
    return fr


# ---------------------------------------------------------------------------
# Impacts
# ---------------------------------------------------------------------------
def fx_impact_sword() -> list:
    frames = []
    for f in range(4):
        im = new(32, 32)
        if f == 0:
            star4(im, 16, 16, 5, 2, FIRE[0], LOOT[1])
        elif f == 1:
            star4(im, 16, 16, 11, 5, FIRE[0], LOOT[1], LOOT[2])
            for k, (dx, dy) in enumerate([(-10, -6), (10, 5), (-6, 10)]):
                put(im, 16 + dx, 16 + dy, STEEL[1])
                put(im, 16 + dx + 1, 16 + dy - 1, STEEL[2])
        elif f == 2:
            star4(im, 16, 16, 7, 2, FIRE[1], LOOT[2])
            for k, (dx, dy) in enumerate([(-13, -8), (13, 6), (-8, 13), (8, -13)]):
                put(im, 16 + dx, 16 + dy, STEEL[2])
        else:
            put(im, 16, 16, LOOT[2])
            put(im, 13, 11, LOOT[3])
            put(im, 21, 14, LOOT[3])
        frames.append(im)
    return frames


def fx_impact_block() -> list:
    frames = []
    for f in range(3):
        im = new(32, 32)
        if f == 0:
            star4(im, 16, 16, 7, 3, FIRE[0], LOOT[1])
        elif f == 1:
            star4(im, 16, 16, 12, 6, FIRE[0], LOOT[1], LOOT[2])
            ring(im, 16, 16, 11.0, 1.0, LOOT[1], 0.08, 1.0)
        else:
            ring(im, 16, 16, 14.0, 1.0, LOOT[2], 0.10, 2.0)
            put(im, 16, 16, LOOT[3])
            put(im, 8, 9, LOOT[1])
            put(im, 24, 22, LOOT[1])
        frames.append(im)
    return frames


def fx_impact_arrow() -> list:
    frames = []
    for f in range(3):
        im = new(24, 24)
        if f == 0:
            star4(im, 12, 12, 4, 2, FIRE[0], LOOT[1])
        elif f == 1:
            star4(im, 12, 12, 6, 2, FIRE[1], WOOD[0])
            for dx, dy in [(-7, -4), (6, 6), (-5, 6), (7, -5)]:
                put(im, 12 + dx, 12 + dy, WOOD[1])
        else:
            for dx, dy in [(-9, -6), (8, 7), (9, -6), (-7, 8)]:
                put(im, 12 + dx, 12 + dy, WOOD[2])
        frames.append(im)
    return frames


def fx_impact_arcane() -> list:
    frames = []
    for f in range(4):
        im = new(32, 32)
        if f == 0:
            star4(im, 16, 16, 5, 3, ARCANE[0], ARCANE[1], ARCANE[2])
        elif f == 1:
            star4(im, 16, 16, 10, 6, ARCANE[0], ARCANE[1], ARCANE[2])
            ring(im, 16, 16, 9.0, 1.0, ARCANE[2], 0.14, 0.5)
        elif f == 2:
            ring(im, 16, 16, 13.0, 1.5, ARCANE[2], 0.14, 1.4)
            star4(im, 16, 16, 5, 2, ARCANE[1], ARCANE[3])
        else:
            ring(im, 16, 16, 15.0, 1.0, ARCANE[3], 0.16, 2.2)
        frames.append(im)
    return frames


def fx_impact_ice() -> list:
    frames = []
    for f in range(3):
        im = new(24, 24)
        if f == 0:
            star4(im, 12, 12, 4, 2, ICE[0], ICE[2], ICE[1])
        elif f == 1:
            star4(im, 12, 12, 7, 3, ICE[0], ICE[2], ICE[3])
            for dx, dy in [(-8, -4), (7, 5), (-6, 7), (8, -5)]:
                put(im, 12 + dx, 12 + dy, ICE[1])
        else:
            for dx, dy in [(-9, -6), (8, 7), (9, -7), (-8, 8)]:
                put(im, 12 + dx, 12 + dy, ICE[3])
            put(im, 12, 12, ICE[2])
        frames.append(im)
    return frames


# ---------------------------------------------------------------------------
# Explosions
# ---------------------------------------------------------------------------
def fx_explosion(name: str, size: int, frames: int, fps: int) -> list:
    out = []
    c = size / 2.0
    S = float(size)
    for f in range(frames):
        k = f / float(max(1, frames - 1))
        im = new(size, size)
        # Smoke first (behind the fire): dark red lobes that rise and thin out.
        if k >= 0.32:
            sk = (k - 0.32) / 0.68
            for i in range(7):
                ang = i * 0.9 + 0.4
                rad = S * (0.15 + 0.20 * sk)
                sx = c + math.cos(ang) * rad * (0.6 + 0.4 * rnd(i, 3.0))
                sy = c - S * 0.06 * sk + math.sin(ang) * rad * 0.6 - sk * S * 0.10
                sr = S * (0.07 + 0.07 * (1.0 - sk)) * (0.7 + 0.5 * rnd(i, 7.0))
                if sr >= 1.0:
                    disc(im, sx, sy, sr, FIRE[4], 0.22, i * 1.7)
        # Fireball: white core, yellow ring, orange body, dark red ragged rim.
        rf = S * (0.15 + 0.185 * min(1.0, k * 1.9)) * (1.0 - 0.25 * max(0.0, k - 0.55))
        if k < 0.86:
            disc(im, c, c, rf * 1.16, FIRE[3], 0.20, f * 1.3)
            disc(im, c, c, rf, FIRE[2], 0.13, f * 2.1 + 0.4)
            if k < 0.70:
                disc(im, c, c, rf * 0.66, FIRE[1], 0.08, f * 1.9 + 1.0)
            if k < 0.55:
                disc(im, c, c, rf * 0.36 + 0.6, FIRE[0])
        # Debris squares thrown outward.
        for i in range(7):
            if k < 0.12:
                continue
            ang = i * 0.92 + 1.1
            dist = S * (0.08 + 0.26 * k) * (0.75 + 0.45 * rnd(i, 5.0))
            dx = c + math.cos(ang) * dist
            dy = c + math.sin(ang) * dist * 0.8 + S * 0.06 * k * k
            col = DUST[1] if i % 2 == 0 else FIRE[4]
            sz = 2 if (k < 0.6 and i % 3 == 0) else 1
            for ox in range(sz):
                for oy in range(sz):
                    put(im, round(dx) + ox, round(dy) + oy, col)
        out.append(im)
    return out


def fx_ice_burst() -> list:
    frames = []
    size = 112
    c = size / 2.0
    shards = []
    for i in range(9):
        ang = i * 0.7 + 0.3
        rr = 14.0 + 26.0 * rnd(i, 2.0)
        shards.append((math.cos(ang) * rr, math.sin(ang) * rr * 0.40, 8 + int(rnd(i, 9.0) * 9), 2 + int(rnd(i, 4.0) * 2)))
    for f in range(7):
        k = f / 6.0
        im = new(size, size)
        # Frost mist specks inside the ring.
        if k > 0.45:
            for i in range(12):
                ang = i * 0.55 + k * 2.0
                rr = (10 + 32 * rnd(i, 6.0)) * (0.8 + 0.3 * k)
                put(im, round(c + math.cos(ang) * rr), round(c + math.sin(ang) * rr * 0.42 - 2), ICE[2] if i % 2 == 0 else ICE[1])
        # Crystal shards erupt (grow fast, hold, thin out).
        grow = min(1.0, k * 2.6)
        for i, (ox, oy, h, w) in enumerate(shards):
            hh = max(1, int(h * grow * (1.0 - 0.35 * max(0.0, k - 0.6))))
            cx = int(round(c + ox))
            cy = int(round(c + oy - hh * 0.5))
            diamond(im, cx, cy, w, hh, ICE[2], ICE[3], ICE[1] if i % 2 == 0 else ICE[0])
            put(im, cx, cy - hh, ICE[0])
        # Ground ring: grows, then breaks into dashes.
        rx = 12.0 + 38.0 * k
        ry = rx * 0.42
        if f <= 5:
            ell_ring(im, c, c, rx, ry, ICE[2] if f < 4 else ICE[3], 2.0)
            ell_ring(im, c, c, rx * 0.72, ry * 0.72, ICE[1] if f < 3 else ICE[2], 1.0, dashes=12, phase=f * 0.5)
        else:
            ell_ring(im, c, c, rx, ry, ICE[3], 1.0, dashes=10, phase=0.5)
        if f == 0:
            disc(im, c, c, 6.0, ICE[1], 0.2, 0.4)
            disc(im, c, c, 3.0, ICE[0])
        frames.append(im)
    return frames


def fx_heal_ring() -> list:
    frames = []
    size = 112
    c = size / 2.0
    leaves = []
    for i in range(9):
        ang = i * 0.698 + 0.2
        rr = 16.0 + 26.0 * rnd(i, 1.5)
        leaves.append((math.cos(ang) * rr, math.sin(ang) * rr * 0.42, 3 + int(rnd(i, 8.0) * 4)))
    for f in range(7):
        k = f / 6.0
        im = new(size, size)
        rx = 14.0 + 34.0 * k
        ry = rx * 0.42
        ell_ring(im, c, c, rx, ry, HEAL[2] if k < 0.7 else HEAL[3], 2.0)
        ell_ring(im, c, c, rx * 0.74, ry * 0.74, HEAL[1], 1.0, dashes=14, phase=f * 0.4)
        # Rising leaf-shaped sparkles around the ring.
        for i, (ox, oy, rise) in enumerate(leaves):
            ph = (k * 1.25 + rnd(i, 4.0) * 0.4)
            if ph > 1.0:
                continue
            lx = c + ox * (0.85 + 0.3 * k)
            ly = c + oy - 6.0 - rise * 3.4 * ph
            x = int(round(lx))
            y = int(round(ly))
            if ph < 0.35:
                put(im, x, y, HEAL[0])
                put(im, x + 1, y, HEAL[1])
                put(im, x, y - 1, HEAL[1])
                put(im, x + 1, y - 1, HEAL[0])
            elif ph < 0.72:
                put(im, x, y, HEAL[1])
                put(im, x + 1, y - 1, HEAL[2])
                put(im, x, y - 1, HEAL[0])
            else:
                put(im, x, y, HEAL[2])
                put(im, x + 1, y - 1, HEAL[3])
        if f <= 1:
            disc(im, c, c, 12.0 - f * 4.0, HEAL[0], 0.14, 0.6)
            ring(im, c, c, 16.0 - f * 3.0, 2.0, HEAL[1], 0.10, 1.0)
        frames.append(im)
    return frames


def fx_shield_cast() -> list:
    frames = []
    size = 96
    c = size / 2.0
    for f in range(5):
        k = f / 4.0
        im = new(size, size)
        ring(im, c, c, 10.0 + 32.0 * k, 3.0 - 1.6 * k, LOOT[1] if f < 3 else LOOT[2], 0.06, 0.8)
        ring(im, c, c, 6.0 + 26.0 * k, 1.0, LOOT[0] if f < 2 else LOOT[2], 0.10, 2.0)
        for i in range(6):
            a = i * math.pi / 3.0 + 0.5 + k * 0.4
            rr = 14.0 + 30.0 * k
            put(im, round(c + math.cos(a) * rr), round(c + math.sin(a) * rr), LOOT[0])
        if f == 0:
            disc(im, c, c, 6.0, LOOT[0])
            disc(im, c, c, 3.0, SHIELD[0])
        frames.append(im)
    return frames


def fx_shield_pop() -> list:
    frames = []
    size = 88
    c = size / 2.0
    for f in range(5):
        k = f / 4.0
        im = new(size, size)
        ring(im, c, c, 12.0 + 28.0 * k, 2.5 - 1.5 * k, SHIELD[1] if f < 2 else SHIELD[2], 0.10, f * 0.7)
        if f == 0:
            ring(im, c, c, 28.0, 2.0, SHIELD[2], 0.02, 0.0)
            disc(im, c, c, 4.0, LOOT[1])
        for i in range(8):
            a = i * math.pi / 4.0 + 0.3
            d = 18.0 + 24.0 * k
            x = c + math.cos(a) * d
            y = c + math.sin(a) * d
            col = SHIELD[1] if i % 2 == 0 else LOOT[1]
            put(im, round(x), round(y), col)
            if f < 3:
                put(im, round(x - math.cos(a)), round(y - math.sin(a)), SHIELD[2])
                put(im, round(x - math.cos(a) * 2), round(y - math.sin(a) * 2), SHIELD[3])
        frames.append(im)
    return frames


def fx_rescue_burst() -> list:
    frames = []
    size = 88
    c = size / 2.0
    for f in range(6):
        k = f / 5.0
        im = new(size, size)
        # Gold-green friendly pulse ring.
        ell_ring(im, c, c + 6.0, 12.0 + 28.0 * k, (12.0 + 28.0 * k) * 0.40, RESCUE[2] if f < 4 else RESCUE[3], 2.0)
        ell_ring(im, c, c + 6.0, (12.0 + 28.0 * k) * 0.74, (12.0 + 28.0 * k) * 0.30, RESCUE[4] if f < 2 else RESCUE[0], 1.0, dashes=12, phase=f * 0.4)
        # Hemp fibers snapping outward.
        for i in range(11):
            a = i * 0.571 + 0.25
            d0 = 5.0 + 21.0 * k
            ln = 5.0 - 2.8 * k
            for j in range(int(ln) + 1):
                if (i + j + f) % 3 == 2 and f > 2:
                    continue
                d = d0 + j
                bend = (rnd(i, 3.0) - 0.5) * 5.0 * k
                x = c + math.cos(a) * d - math.sin(a) * bend
                y = c + math.sin(a) * d * 0.85 + math.cos(a) * bend - 4.0 * k
                put(im, round(x), round(y), HEMP[1] if j == 0 else (HEMP[2] if j > 1 else HEMP[0]))
        if f == 0:
            disc(im, c, c, 7.0, RESCUE[4], 0.15, 0.4)
        frames.append(im)
    return frames


# ---------------------------------------------------------------------------
# Boss attacks and auras
# ---------------------------------------------------------------------------
def fx_boss_slam() -> list:
    frames = []
    W, H = 192, 96
    c = W / 2.0
    gy = 62.0
    for f in range(7):
        k = f / 6.0
        im = new(W, H)
        # Ground shockwave ring.
        rx = 18.0 + 70.0 * k
        ry = rx * 0.26
        col = BOSS[1] if f < 2 else (BOSS[2] if f < 4 else BOSS[3])
        ell_ring(im, c, gy, rx, ry, col, 3.0 - 1.6 * k)
        ell_ring(im, c, gy, rx * 0.66, ry * 0.66, BOSS[3] if f < 3 else BOSS[4], 1.5, dashes=14, phase=f * 0.5)
        # Ground cracks along the floor line.
        for i in range(6):
            a = i * 1.05 + 0.4
            ln = 16.0 + 44.0 * k
            x0 = c + math.cos(a) * 8.0
            y0 = gy + math.sin(a) * 3.0
            x1 = c + math.cos(a) * ln
            y1 = gy + math.sin(a) * ln * 0.24
            line(im, x0, y0, x1, y1, BOSS[4] if i % 2 == 0 else BOSS[5])
            if f < 4:
                put(im, round((x0 + x1) * 0.5), round((y0 + y1) * 0.5) - 1, BOSS[2])
        # Thrown dust / stone chunks.
        for i in range(8):
            a = -0.25 - i * 0.36
            dist = 20.0 + 62.0 * k
            dx = c + math.cos(a) * dist
            dy = gy - 4.0 + math.sin(a) * dist * 0.55 + 30.0 * k * k
            sz = 2 if (i % 3 == 0 and f < 4) else 1
            for ox in range(sz):
                for oy in range(sz):
                    put(im, round(dx) + ox, round(dy) + oy, DUST[1] if i % 2 == 0 else DUST[2])
        # Impact flash at the centre.
        if f <= 1:
            disc(im, c, gy - 6.0, 14.0 - f * 5.0, BOSS[0], 0.20, 0.5 + f)
            disc(im, c, gy - 6.0, 8.0 - f * 3.0, FIRE[0], 0.14, 1.5 + f)
        frames.append(im)
    return frames


def fx_boss_charge_dust() -> list:
    frames = []
    W, H = 64, 40
    for f in range(4):
        k = f / 3.0
        im = new(W, H)
        for i in range(4):
            bx = 12.0 + i * 13.0 - 4.0 * k * i
            by = 30.0 - i * 2.5 + math.sin(i * 1.7) * 2.0
            r = (4.6 - i * 0.6) * (1.0 - 0.35 * k)
            if r > 0.8:
                disc(im, bx, by, r, DUST[1] if i % 2 == 0 else DUST[2], 0.25, i * 2.1 + f * 0.6)
                disc(im, bx - 1.0, by - 1.0, r * 0.5, DUST[0], 0.2, i * 1.3)
        for i in range(3):
            y = 12.0 + i * 6.0
            line(im, 4.0 + k * 6.0 + i * 3.0, y, 22.0 + k * 10.0 + i * 3.0, y, DUST[0] if i != 1 else DUST[1])
        frames.append(im)
    return frames


def fx_enrage_embers(name: str, size: int, basin: float, height: float, fps: int, ring_rx: float, flame_h: float) -> list:
    """Looping ember aura anchored at the feet (bottom-centre of the cell)."""
    W, H = size
    frames = []
    cx = W / 2.0
    base_y = H - 2.0
    for f in range(6):
        ph = f / 6.0
        im = new(W, H)
        # Ground danger ring (flattened ellipse) at the feet.
        ell_ring(im, cx, base_y - 1.0, ring_rx, ring_rx * 0.30, ENRAGE[2], 2.0)
        ell_ring(im, cx, base_y - 1.0, ring_rx * 0.72, ring_rx * 0.22, ENRAGE[3], 1.0, dashes=12, phase=ph * 2.0)
        # Rising embers around the body.
        for i in range(14):
            phase = (ph + i * 0.37 + rnd(i, 2.0) * 0.3) % 1.0
            span = ring_rx * (0.35 + 0.75 * rnd(i, 5.0))
            ex = cx + math.sin(i * 2.1 + phase * 4.0) * span
            ey = base_y - 6.0 - phase * height
            if i % 4 == 0:
                w, hh = 2, 3
            elif i % 3 == 0:
                w, hh = 2, 2
            else:
                w, hh = 1, 2
            if phase < 0.30:
                col = ENRAGE[0]
            elif phase < 0.58:
                col = ENRAGE[1]
            elif phase < 0.82:
                col = ENRAGE[2]
            else:
                col = ENRAGE[3]
            for ox in range(w):
                for oy in range(hh):
                    put(im, round(ex) + ox, round(ey) + oy, col)
        # Flame licks on both sides (heat rising from the ground ring).
        for s in (-1.0, 1.0):
            for j in range(6):
                lx = cx + s * (ring_rx * (0.62 + 0.06 * j))
                ph2 = (ph + j * 0.17 + (0.4 if s > 0 else 0.0)) % 1.0
                ly = base_y - 3.0 - ph2 * flame_h
                col = ENRAGE[2] if ph2 < 0.5 else (ENRAGE[1] if ph2 < 0.8 else ENRAGE[0])
                put(im, round(lx + math.sin(j * 1.3 + ph * 6.0) * 1.5), round(ly), col)
                put(im, round(lx + math.sin(j * 1.3 + ph * 6.0) * 1.5), round(ly) + 1, ENRAGE[2])
        frames.append(im)
    return frames


# ---------------------------------------------------------------------------
# Shield bubble (loop, anchored at the hero chest centre)
# ---------------------------------------------------------------------------
def fx_shield_bubble() -> list:
    frames = []
    size = 72
    c = size / 2.0
    R = 29.0
    dither = []
    for i in range(26):
        a = i * 0.785 + 0.2
        rr = R * (0.30 + 0.55 * rnd(i, 3.0))
        dither.append((math.cos(a) * rr, math.sin(a) * rr))
    for f in range(4):
        im = new(size, size)
        # Semi-transparent read: a dithered inner body plus a bright rim with a
        # darker lower-right side.
        for dx, dy in dither:
            put(im, round(c + dx), round(c + dy), SHIELD[2] if (int(dx) + int(dy) + f) % 3 else SHIELD[1])
        for y in range(size):
            for x in range(size):
                dx = x + 0.5 - c
                dy = y + 0.5 - c
                d = math.hypot(dx, dy)
                if R - 1.6 < d <= R:
                    lit = (-dx * 0.5 - dy * 0.8) / R  # upper-left is bright
                    col = SHIELD[0] if lit > 0.28 else (SHIELD[1] if lit > -0.05 else (SHIELD[2] if lit > -0.45 else SHIELD[3]))
                    put(im, x, y, col)
                elif R - 3.0 < d <= R - 1.6 and (-dx * 0.5 - dy * 0.8) / R > 0.40:
                    put(im, x, y, SHIELD[1])
        # Two rotating highlight glints along the rim.
        for k in range(2):
            a = f * (math.pi / 2.0) + k * math.pi + 0.6
            for j in range(5):
                aa = a + (j - 2) * 0.09
                put(im, round(c + math.cos(aa) * (R - 0.6)), round(c + math.sin(aa) * (R - 0.6)), SHIELD[0])
            put(im, round(c + math.cos(a) * (R - 3.2)), round(c + math.sin(a) * (R - 3.2)), SHIELD[0])
        # Gold-white cast sheen pixels inside.
        for k in range(3):
            a = -a if False else (f * 1.57 + k * 2.1 + 1.2)
            rr = R * 0.62
            put(im, round(c + math.cos(a) * rr), round(c + math.sin(a) * rr), LOOT[1])
        frames.append(im)
    return frames


# ---------------------------------------------------------------------------
# Loot glint and world pickups
# ---------------------------------------------------------------------------
def fx_loot_glint() -> list:
    frames = []
    for f in range(5):
        im = new(32, 32)
        if f == 0:
            star4(im, 16, 16, 4, 1, LOOT[0], LOOT[2])
        elif f == 1:
            star4(im, 16, 16, 9, 4, LOOT[0], LOOT[2], LOOT[1])
            put(im, 16, 16, (255, 255, 255, 255))
        elif f == 2:
            star4(im, 16, 16, 12, 5, LOOT[0], LOOT[1], LOOT[2])
            put(im, 8, 9, LOOT[1])
            put(im, 24, 22, LOOT[1])
            put(im, 23, 8, LOOT[2])
            put(im, 9, 23, LOOT[2])
        elif f == 3:
            star4(im, 16, 16, 7, 3, LOOT[1], LOOT[2], LOOT[3])
            put(im, 6, 7, LOOT[2])
            put(im, 26, 25, LOOT[2])
        else:
            put(im, 16, 16, LOOT[2])
            put(im, 5, 6, LOOT[3])
            put(im, 27, 26, LOOT[3])
        frames.append(im)
    return frames


def fx_pickup_potion() -> list:
    frames = []
    for f in range(2):
        im = new(24, 28)
        ox, oy = 12, 14
        # Cork and lip.
        for x in range(-2, 2):
            put(im, ox + x, oy - 10, WOOD[0])
            put(im, ox + x, oy - 9, WOOD[1])
            put(im, ox + x, oy - 8, WOOD[2])
        for x in range(-3, 3):
            put(im, ox + x, oy - 7, THIRST[0])
        for x in range(-2, 2):
            put(im, ox + x, oy - 6, THIRST[1])
            put(im, ox + x, oy - 5, THIRST[1])
        # Round flask body: glass rim, red liquid, highlights and shade.
        for y in range(-4, 9):
            half = 3 if y in (-4, 8) else (4 if y in (-3, 7) else 5)
            if y == 5:
                half = 6
            if y == 6:
                half = 6
            for x in range(-half, half + 1):
                edge = abs(x) == half or y in (-4, 8)
                if edge:
                    col = THIRST[2] if y > 2 else THIRST[1]
                elif y < -2:
                    col = THIRST[0]
                else:
                    col = R('#d94a4a')[0] if x > 1 else (R('#b02c38')[0] if x < -2 or y > 5 else R('#e2522e')[0])
                    if x <= -2 and y <= 2:
                        col = R('#ff9a8a')[0]
                put(im, ox + x, oy + y, col)
        # Highlight sparkle (moves on frame 1).
        hx = ox - 3 if f == 0 else ox - 2
        put(im, hx, oy - 1 + f, (255, 255, 255, 255))
        put(im, hx + 1, oy - 2 + f, (255, 255, 255, 255))
        # Gold tag.
        put(im, ox + 1, oy - 3, LOOT[2])
        put(im, ox + 2, oy - 3, LOOT[3])
        frames.append(im)
    return frames


def fx_crystal_pickup(ramp, name_tint=None) -> list:
    """Diamond crystal pickup (pale ramp so the engine can tint it per buff)."""
    frames = []
    for f in range(2):
        im = new(24, 28)
        cx, cy = 12, 14
        # Glow pixels.
        for dx, dy in [(-7, -2), (7, 2), (-6, 5), (6, -5)]:
            put(im, cx + dx, cy + dy, ramp[1])
        diamond(im, cx, cy, 6, 10, ramp[2], ramp[3], ramp[1])
        # Specular top-left facet.
        for k in range(4):
            put(im, cx - 3 + k // 2, cy - 6 + k, ramp[1] if k < 3 else ramp[0])
        put(im, cx - 2, cy - 5, ramp[0])
        put(im, cx, cy - 9, ramp[0])
        put(im, cx, cy + 9, ramp[4])
        put(im, cx + 4, cy + 2, ramp[4])
        put(im, cx - 5, cy + 2, ramp[4])
        # Twinkle.
        if f == 1:
            star4(im, cx - 2, cy - 5, 3, 1, (255, 255, 255, 255), ramp[0])
        else:
            put(im, cx - 3, cy - 6, (255, 255, 255, 255))
        frames.append(im)
    return frames


def fx_pickup_mana() -> list:
    frames = []
    for f in range(2):
        im = new(24, 28)
        ox, oy = 12, 14
        # Slim bottle with a round blue body.
        for x in range(-2, 2):
            put(im, ox + x, oy - 10, WOOD[0])
            put(im, ox + x, oy - 9, WOOD[1])
        for x in range(-2, 2):
            put(im, ox + x, oy - 8, GLASS_BLUE[1])
            put(im, ox + x, oy - 7, GLASS_BLUE[2])
            put(im, ox + x, oy - 6, THIRST[0])
        for y in range(-5, 9):
            half = 2 if y == -5 else (4 if y in (-4, 8) else (5 if y in (-3, 7, 6, 5) else 6))
            for x in range(-half, half + 1):
                edge = abs(x) == half or y in (-5, 8)
                if edge:
                    col = THIRST[2] if y > 2 else THIRST[1]
                elif y < -2:
                    col = THIRST[0]
                else:
                    col = GLASS_BLUE[1] if x > 1 else (GLASS_BLUE[3] if x < -2 or y > 5 else GLASS_BLUE[2])
                    if x <= -2 and y <= 2:
                        col = GLASS_BLUE[0]
                put(im, ox + x, oy + y, col)
        hx = ox - 3 if f == 0 else ox - 2
        put(im, hx, oy - 1 + f, (255, 255, 255, 255))
        put(im, ox + 2, oy - 4, GLASS_BLUE[0])
        frames.append(im)
    return frames


def fx_pickup_future() -> list:
    frames = []
    for f in range(2):
        im = new(24, 28)
        cx, cy = 12, 14
        # Relic shard: tall violet crystal with gold bindings.
        for dy in range(-10, 11):
            t = 1.0 - abs(dy) / 10.0
            w = max(0, int(round(5 * t)))
            for dx in range(-w, w + 1):
                if dx > 1:
                    col = RELIC[4] if dy > 3 else RELIC[3]
                elif dx >= 0:
                    col = RELIC[3]
                else:
                    col = RELIC[5] if dy > 4 else RELIC[4]
                put(im, cx + dx, cy + dy, col)
        put(im, cx - 1, cy - 5, RELIC[1])
        put(im, cx - 2, cy - 3, RELIC[0])
        put(im, cx, cy - 10, RELIC[1])
        # Gold band across the middle.
        for dx in range(-4, 5):
            put(im, cx + dx, cy + 2, LOOT[2])
        for dx in range(-3, 4):
            put(im, cx + dx, cy + 3, LOOT[3])
        put(im, cx - 1, cy + 2, LOOT[0])
        # Sparkles.
        if f == 0:
            put(im, cx + 6, cy - 6, LOOT[1])
            put(im, cx - 6, cy - 2, RELIC[1])
        else:
            star4(im, cx + 6, cy - 6, 2, 1, (255, 255, 255, 255), LOOT[1])
            put(im, cx - 6, cy - 2, RELIC[1])
        frames.append(im)
    return frames


# ---------------------------------------------------------------------------
# Environment flames (8-frame loops, anchored at the flame base)
# ---------------------------------------------------------------------------
def fx_flame(name: str, w: int, h: int, logs: bool, base_w: float, tall: float) -> list:
    frames = []
    cx = w / 2.0
    base_y = h - 1.0
    for f in range(8):
        ph = f / 8.0 * math.tau
        im = new(w, h)
        if logs:
            for i in range(-3, 4):
                put(im, cx + i, base_y, WOOD[2])
                put(im, cx + i, base_y - 1, WOOD[1] if i % 2 == 0 else WOOD[2])
                put(im, cx + i, base_y - 2, WOOD[1])
                put(im, cx + i, base_y - 3, WOOD[0] if abs(i) < 3 else WOOD[1])
        # Outer body, mid, core: nested teardrops whose heights sway per frame.
        layers = [
            (FIRE[3], base_w, tall, 0.0),
            (FIRE[2], base_w * 0.74, tall * 0.74, 0.5),
            (FIRE[1], base_w * 0.50, tall * 0.50, 1.0),
            (FIRE[0], base_w * 0.26, tall * 0.28, 1.5),
        ]
        for col, bw, th, off in layers:
            for y in range(int(th)):
                t = y / float(max(1.0, th))
                sway = math.sin(ph + t * 2.6 + off) * (0.6 + bw * 0.14) * t
                half = bw * (1.0 - t) ** 0.85
                if off > 0 and t > 0.86:
                    half = max(0.0, half)
                for x in range(int(-half - 1), int(half + 2)):
                    if abs(x + 0.5) > half:
                        continue
                    px = cx + x + sway + 0.5
                    py = base_y - (4 if logs else 0) - y
                    # Jagged top: single pixels pop in and out.
                    if t > 0.74 and rnd(x * 7.0 + f * 3.0 + off * 10.0, 1.0) > 0.62:
                        continue
                    put(im, round(px - 0.5), round(py), col)
        # Rising embers.
        for i in range(3):
            ep = (ph / math.tau + i * 0.33) % 1.0
            ex = cx + math.sin(i * 2.4 + ep * 5.0) * base_w * 0.45
            ey = base_y - (4 if logs else 0) - tall * (0.75 + ep * 0.55)
            if ep < 0.85:
                put(im, round(ex), round(ey), FIRE[1] if ep < 0.45 else FIRE[3])
        frames.append(im)
    return frames


# ---------------------------------------------------------------------------
# Export driver
# ---------------------------------------------------------------------------
def export(name: str, frames: list, cell, fps: int, loop: bool, dirs: int = 1, anchor: str = 'center', desc: str = '') -> None:
    """frames is list[Image] when dirs == 1, or list[list[Image]] per dir."""
    w, h = cell
    if dirs > 1:
        n = len(frames[0])
        strip_w = w * n * dirs
    else:
        n = len(frames)
        strip_w = w * n
    strip = Image.new('RGBA', (strip_w, h), (0, 0, 0, 0))
    if dirs > 1:
        for d, fr in enumerate(frames):
            for i, im in enumerate(fr):
                strip.paste(im, ((d * n + i) * w, 0))
    else:
        for i, im in enumerate(frames):
            strip.paste(im, (i * w, 0))
    strip.save(OUT / f'vfx_{name}.png')
    n_frames = n
    META[name] = dict(file=f'vfx_{name}.png', cell=[w, h], frames=n_frames, fps=fps, loop=loop,
                      dirs=dirs, anchor=anchor, desc=desc)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    # Projectiles (8 directions).
    export('arrow_player', fx_arrow_player(), (32, 32), 18, True, dirs=8, desc='Archer arrow, steel head, pale fletching')
    export('arrow_enemy', fx_arrow_enemy(), (32, 32), 14, True, dirs=8, desc='Bandit Archer arrow, warm head, crimson fletching')
    export('knife_enemy', fx_knife_enemy(), (24, 24), 18, True, dirs=8, desc='Bandit Commander throwing knife')
    export('fireball', fx_fireball(), (32, 32), 14, True, dirs=8, desc='Mage fireball with ember tail')
    export('radiant_bolt', fx_radiant_bolt(), (32, 32), 14, True, dirs=8, desc='Templar radiant bolt')
    export('ice_shard', fx_ice_shard(), (24, 24), 14, True, dirs=8, desc='Ice shard projectile')
    # Melee crescents (right / left).
    export('slash_sword', fx_slash('slash_sword', 64, 26.0, 6.0, [STEEL[0], STEEL[1], STEEL[2], STEEL[3], STEEL[4]]), (64, 64), 20, False, dirs=2, desc='Hero sword slash crescent')
    export('slash_axe', fx_slash('slash_axe', 64, 27.0, 7.0, [FIRE[0], FIRE[1], FIRE[2], FIRE[3], R('#8f2a2e')[0]]), (64, 64), 20, False, dirs=2, desc='Berserker axe slash crescent')
    export('slash_bandit', fx_slash('slash_bandit', 56, 23.0, 5.0, [BANDIT[0], BANDIT[1], BANDIT[2], BANDIT[3], BANDIT[4]]), (56, 56), 16, False, dirs=2, desc='Bandit dull red-grey slash')
    export('slash_boss', fx_slash_boss(), (128, 128), 12, False, dirs=2, desc='Rusk cleaver arc')
    export('slash_whirl', fx_slash_whirl(), (144, 144), 12, False, desc='Rusk whirlwind spin arc')
    # Impacts.
    export('impact_sword', fx_impact_sword(), (32, 32), 18, False, desc='Weapon impact star and metal flecks')
    export('impact_block', fx_impact_block(), (32, 32), 16, False, desc='Blocked hit white-gold star')
    export('impact_arrow', fx_impact_arrow(), (24, 24), 18, False, desc='Arrow hit splinters')
    export('impact_arcane', fx_impact_arcane(), (32, 32), 18, False, desc='Magic hit violet star')
    export('impact_ice', fx_impact_ice(), (24, 24), 18, False, desc='Frost hit shards')
    # Explosions and ground effects.
    export('explosion_small', fx_explosion('explosion_small', 48, 6, 16), (48, 48), 16, False, desc='Small fire burst (fireball splash, flask)')
    export('explosion', fx_explosion('explosion', 112, 7, 14), (112, 112), 14, False, desc='Large fire explosion (boss flask, area damage)')
    export('ice_burst', fx_ice_burst(), (112, 112), 12, False, desc='Ice Blast ring, crystal shards, frost mist')
    export('heal_ring', fx_heal_ring(), (112, 112), 12, False, desc='Healer AOE ring with rising leaves')
    export('shield_cast', fx_shield_cast(), (96, 96), 16, False, desc='Shield cast pulse')
    export('shield_pop', fx_shield_pop(), (88, 88), 18, False, desc='Shield break shatter')
    export('shield_bubble', fx_shield_bubble(), (72, 72), 8, True, desc='Shield bubble loop')
    export('rescue_burst', fx_rescue_burst(), (88, 88), 14, False, desc='Rope cut fibers and friendly pulse')
    export('boss_slam', fx_boss_slam(), (192, 96), 14, False, desc='Rusk Ground Slam shockwave')
    export('boss_charge_dust', fx_boss_charge_dust(), (64, 40), 12, False, desc='Rusk shoulder charge dust trail')
    export('enrage_embers', fx_enrage_embers('enrage_embers', (80, 104), 30.0, 62.0, 12, 26.0, 26.0), (80, 104), 12, True, anchor='feet', desc='Berserker enrage ember aura loop')
    export('boss_enrage', fx_enrage_embers('boss_enrage', (168, 172), 54.0, 118.0, 12, 58.0, 46.0), (168, 172), 10, True, anchor='feet', desc='Rusk enraged phase ember aura loop')
    # Loot and pickups.
    export('loot_glint', fx_loot_glint(), (32, 32), 16, False, desc='Loot / buff pickup gold glint')
    export('pickup_potion', fx_pickup_potion(), (24, 28), 3, True, desc='Health potion flask')
    export('pickup_buff', fx_crystal_pickup(CRYSTAL_PALE), (24, 28), 3, True, desc='Buff crystal (tinted per buff at runtime)')
    export('pickup_mana', fx_pickup_mana(), (24, 28), 3, True, desc='Mana draught')
    export('pickup_future', fx_pickup_future(), (24, 28), 3, True, desc='Future reward: Relic Shard')
    # Environment flames.
    export('flame_campfire', fx_flame('flame_campfire', 40, 48, True, 13.0, 30.0), (40, 48), 12, True, anchor='feet', desc='Campfire flame loop with logs')
    export('flame_brazier', fx_flame('flame_brazier', 28, 34, False, 9.0, 20.0), (28, 34), 12, True, anchor='feet', desc='Brazier flame loop')
    export('flame_torch', fx_flame('flame_torch', 20, 28, False, 5.4, 14.0), (20, 28), 12, True, anchor='feet', desc='Torch flame loop')
    export('flame_small', fx_flame('flame_small', 16, 20, False, 3.8, 8.5), (16, 20), 12, True, anchor='feet', desc='Lantern flame loop')

    manifest = {'version': 1, 'pixelUnit': 1, 'dirOrder': ['E', 'SE', 'S', 'SW', 'W', 'NW', 'N', 'NE'], 'effects': META}
    (OUT / 'vfx.json').write_text(json.dumps(manifest, indent=1) + '\n')
    print(f'effects: {len(META)}')

    # Review sheet: every effect on one labelled sheet at 2x.
    make_review()


def make_review() -> None:
    try:
        from PIL import ImageDraw
    except Exception:
        return
    zoom = 2
    pad = 14
    cols = 6
    cells = []
    for name, m in META.items():
        im = Image.open(OUT / m['file']).convert('RGBA')
        cells.append((name, im, m))
    roww = 380
    sheet_w = cols * roww
    # Height per row driven by the tallest cell in that row.
    rows = [cells[i:i + cols] for i in range(0, len(cells), cols)]
    heights = []
    for r in rows:
        hmax = 0
        for name, im, m in r:
            frames = m['frames'] * m['dirs']
            hmax = max(hmax, min(im.height, 172))
        heights.append(hmax * zoom + pad * 2)
    sheet_h = sum(heights) + pad
    sheet = Image.new('RGBA', (sheet_w, sheet_h), (22, 30, 48, 255))
    dr = ImageDraw.Draw(sheet)
    y = pad
    for r, rh in zip(rows, heights):
        x = pad
        for name, im, m in r:
            fw = m['cell'][0]
            n = min(im.width // fw, 8)
            crop = im.crop((0, 0, fw * n, im.height))
            crop = crop.resize((crop.width * zoom, crop.height * zoom), Image.NEAREST)
            sheet.alpha_composite(crop, (x, y + pad))
            dr.text((x, y - 4), f'{name} ({m["frames"]}x{m["dirs"]})', fill=(240, 225, 180, 255))
            x += roww
        y += rh
    REVIEW.mkdir(parents=True, exist_ok=True)
    sheet.save(REVIEW / 'phase8_vfx_overview.png')


if __name__ == '__main__':
    main()
