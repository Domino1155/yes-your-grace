"""Mission 1 "Bandit Territory" - pixel-art environment generator (Phase 6).

Reads the full Mission 1 encounter layout from shared/data/encounters.json so
that every drawn obstacle sits at the same place as its collision (solids,
stairs, one-way decks) and writes:

  client/assets/sprites/world/m1/m1_sky.png            640x360 tileable sky (parallax 0.06)
  client/assets/sprites/world/m1/m1_far.png           1024x360 tileable far mountains (parallax 0.22)
  client/assets/sprites/world/m1/m1_mid.png           1024x360 tileable mid forest (parallax 0.45)
  client/assets/sprites/world/m1/m1_fg.png             640x360 tileable foreground ferns (parallax 1.25)
  client/assets/sprites/world/m1/m1_sec_{i}_{id}.png   one 360 px tall strip per section (world space)
  client/assets/sprites/world/m1/m1_scene.json         animated anchors (fires, torches, gate, throne, render order)
  docs/art/mission1_overview.png                       review sheet (sections at 1/3 scale)

Run:  /tmp/artenv/bin/python art_src/mission1/mission_scene.py
"""
from __future__ import annotations

import json
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
ENC_PATH = ROOT / 'shared' / 'data' / 'encounters.json'
OUT_DIR = ROOT / 'client' / 'assets' / 'sprites' / 'world' / 'm1'
REVIEW_DIR = ROOT / 'docs' / 'art'

H = 360
GY = 320  # ground line

# Palette (matches the game's night forest: deep blue-teal shadows, warm lights).
SKY_BANDS = ['#050d14', '#07131b', '#0a1b25', '#0e2530', '#122d36', '#163640']
C_GRASS_D = '#16302a'
C_GRASS = '#27523c'
C_GRASS_L = '#3f7a4f'
C_GRASS_H = '#6fae5e'
C_DIRT_D = '#1b1610'
C_DIRT = '#2e2519'
C_DIRT_L = '#443624'
C_DIRT_H = '#5c4a32'
C_SOIL_D = '#0e1a16'
C_SOIL = '#152620'
C_SOIL_L = '#21382c'
C_TRUNK_D = '#17120f'
C_TRUNK = '#2c2119'
C_TRUNK_L = '#4a3626'
C_PINE_D = '#081a1c'
C_PINE = '#0d2a28'
C_PINE_L = '#184438'
C_PINE_H = '#245c47'
C_LEAF_D = '#0c231f'
C_LEAF = '#163b30'
C_LEAF_L = '#235a41'
C_LEAF_H = '#3a7c52'
C_WOOD_D = '#231710'
C_WOOD = '#3e2a1c'
C_WOOD_L = '#6b472c'
C_WOOD_H = '#94683f'
C_CLOTH_D = '#1a1418'
C_CLOTH = '#3a2c33'
C_CLOTH_L = '#5c444d'
C_CLOTH_H = '#7a5c64'
C_RED_D = '#4a121c'
C_RED = '#7c1f2b'
C_RED_L = '#b03440'
C_RED_H = '#d8565c'
C_GOLD = '#e2b85b'
C_GOLD_D = '#8a6a2c'
C_STONE_D = '#1a212b'
C_STONE = '#2c3644'
C_STONE_L = '#465468'
C_STONE_H = '#6f8196'
C_STONE_LL = '#9fb0c2'
C_IRON_D = '#1d2229'
C_IRON = '#39414c'
C_IRON_L = '#6e7a88'
C_IRON_H = '#b4c0cd'
C_WATER_D = '#0c3340'
C_WATER = '#145264'
C_WATER_L = '#2a7c8c'
C_WATER_H = '#5fb4b8'
C_FIRE_D = '#a82a0c'
C_FIRE = '#e2661c'
C_FIRE_L = '#ffa62e'
C_FIRE_H = '#ffe58a'
C_MOSS = '#3c6a44'

OUTLINE = (9, 13, 20, 255)


def col(h: str, a: int = 255) -> tuple[int, int, int, int]:
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


class Strip:
    """One section strip in local coordinates (origin = section x0, 360 px tall)."""

    def __init__(self, x0: float, x1: float, seed: int):
        self.x0 = float(x0)
        self.x1 = float(x1)
        self.w = int(round(x1 - x0))
        self.img = Image.new('RGBA', (self.w, H), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)
        self.rng = random.Random(seed)
        self.fires: list[dict] = []

    # -- primitives (world x in, local x stored) -----------------------------
    def lx(self, x: float) -> float:
        return x - self.x0

    def rect(self, x0, y0, x1, y1, c):
        xa, xb = sorted((self.lx(x0), self.lx(x1)))
        ya, yb = sorted((y0, y1))
        xa, xb, ya, yb = int(round(xa)), int(round(xb)) - 1, int(round(ya)), int(round(yb)) - 1
        if xb < xa or yb < ya or xb < 0 or xa >= self.w:
            return
        self.d.rectangle([xa, ya, xb, yb], fill=c)

    def poly(self, pts, c):
        p = [(self.lx(x), y) for x, y in pts]
        self.d.polygon(p, fill=c)

    def ellipse(self, cx, cy, rx, ry, c):
        self.d.ellipse([self.lx(cx) - rx, cy - ry, self.lx(cx) + rx, cy + ry], fill=c)

    def line(self, x0, y0, x1, y1, c, w=1):
        self.d.line([self.lx(x0), y0, self.lx(x1), y1], fill=c, width=w)

    def px(self, x, y, c):
        lx = int(round(self.lx(x)))
        if 0 <= lx < self.w and 0 <= y < H:
            self.d.point((lx, y), fill=c)

    def fire(self, x, y, size=1.0, kind='campfire'):
        self.fires.append({'x': round(self.lx(x), 1), 'y': y, 'size': size, 'kind': kind})

    def save(self, path: Path, extra_meta: dict | None = None):
        path.parent.mkdir(parents=True, exist_ok=True)
        self.img.save(path)


# ---------------------------------------------------------------------------
# Grounds
# ---------------------------------------------------------------------------

def ground_forest(s: Strip, x0=None, x1=None, road=True):
    a = s.x0 if x0 is None else x0
    b = s.x1 if x1 is None else x1
    r = s.rng
    # Soil body.
    s.rect(a, GY, b, H, col(C_SOIL))
    s.rect(a, GY + 22, b, H, col(C_SOIL_D))
    # Grass cap.
    s.rect(a, GY, b, GY + 8, col(C_GRASS))
    s.rect(a, GY, b, GY + 2, col(C_GRASS_L))
    s.rect(a, GY + 8, b, GY + 11, col(C_GRASS_D))
    if road:
        # Dirt path band.
        s.rect(a, GY + 12, b, GY + 22, col(C_DIRT))
        s.rect(a, GY + 12, b, GY + 13, col(C_DIRT_L))
        s.rect(a, GY + 22, b, GY + 24, col(C_DIRT_D))
        x = a + 6
        while x < b:
            if r.random() < 0.55:
                py0 = GY + 14 + r.randrange(0, 7)
                s.rect(x, py0, x + r.randrange(3, 7), py0 + 1 + r.randrange(0, 2), col(C_DIRT_L if r.random() < 0.7 else C_DIRT_H))
            if r.random() < 0.35:
                py1 = GY + 27 + r.randrange(0, 26)
                s.rect(x + 9, py1, x + 9 + r.randrange(4, 14), py1 + 1 + r.randrange(0, 2), col(C_SOIL_L))
            x += r.randrange(14, 30)
    # Grass tufts above the line.
    x = a + r.randrange(4, 18)
    while x < b - 4:
        h = r.randrange(3, 8)
        c = col(C_GRASS_L if r.random() < 0.6 else C_GRASS_H)
        s.rect(x, GY - h, x + 2, GY, c)
        s.rect(x + 4, GY - h + 2, x + 5, GY, col(C_GRASS))
        if r.random() < 0.25:
            s.rect(x - 4, GY - h + 3, x - 3, GY, col(C_GRASS_L))
            s.px(x + 1, GY - h - 1, c)
        if r.random() < 0.08:
            s.rect(x + 2, GY - h - 2, x + 4, GY - h, col(C_GOLD))
            s.px(x + 3, GY - h - 3, col('#fff6dc'))
        x += r.randrange(16, 40)


def ground_stone(s: Strip, x0=None, x1=None):
    a = s.x0 if x0 is None else x0
    b = s.x1 if x1 is None else x1
    r = s.rng
    s.rect(a, GY, b, H, col(C_STONE))
    s.rect(a, GY, b, GY + 2, col(C_STONE_L))
    s.rect(a, GY + 2, b, GY + 4, col(C_STONE_H))
    s.rect(a, GY + 30, b, H, col(C_STONE_D))
    # Flagstone joints.
    y = GY + 5
    row = 0
    while y < H:
        s.rect(a, y, b, y + 1, col(C_STONE_D))
        x = a + (18 if row % 2 else 0)
        while x < b:
            s.rect(x, y, x + 1, min(H, y + 9), col(C_STONE_D))
            x += 34 + r.randrange(0, 6)
        y += 9 + (row % 2)
        row += 1
    # Cracks and moss.
    for _ in range(max(2, int((b - a) / 140))):
        x = a + r.randrange(10, max(11, int(b - a) - 30))
        yy = GY + 6 + r.randrange(0, 10)
        for _i in range(r.randrange(3, 7)):
            s.rect(x, yy, x + r.randrange(2, 6), yy + 1, col(C_STONE_D))
            x += r.randrange(3, 8)
            yy += r.randrange(-1, 2)


def ground_cave(s: Strip, x0=None, x1=None):
    r = s.rng
    a = s.x0 if x0 is None else x0
    b = s.x1 if x1 is None else x1
    s.rect(a, GY, b, H, col('#101821'))
    s.rect(a, GY, b, GY + 3, col('#2b3a48'))
    s.rect(a, GY + 3, b, GY + 6, col('#1b2833'))
    x = a
    while x < b:
        w = r.randrange(18, 46)
        s.rect(x, GY + 8, x + w, GY + 9, col('#0b131b'))
        if r.random() < 0.6:
            s.rect(x + 4, GY + 14 + r.randrange(0, 14), x + 4 + r.randrange(6, 20), GY + 15 + r.randrange(0, 8), col('#16232e'))
        x += w


# ---------------------------------------------------------------------------
# Nature props
# ---------------------------------------------------------------------------

def pine(s: Strip, x, base_y, h, tone=0, r=None):
    w = .22 * h
    trunk_h = .16 * h
    s.rect(x - max(2, w * 0.12), base_y - trunk_h, x + max(2, w * 0.12), base_y, col(C_TRUNK_D))
    s.rect(x - max(2, w * 0.12), base_y - trunk_h, x - 1, base_y, col(C_TRUNK))
    tiers = [(C_PINE_D, C_PINE), (C_PINE, C_PINE_L), (C_PINE_L, C_PINE_H)][tone % 3]
    dark, lit = col(tiers[0]), col(tiers[1])
    n = 4 if h < 150 else 5
    for i in range(n):
        t = i / n
        y0 = base_y - h + (h * 0.80) * t
        half = w * 0.35 + w * 0.75 * t
        y1 = y0 + h * 0.26 + 4
        s.poly([(x, y0), (x + half, y1), (x + half * 0.55, y1 + 2), (x, y1 - 2), (x - half * 0.55, y1 + 2), (x - half, y1)], dark)
        s.poly([(x, y0), (x + half, y1), (x + half * 0.55, y1 + 2), (x + 1, y1 - 2), (x, y1)], lit)
        s.rect(x + half * 0.2, y0 + (y1 - y0) * 0.45, x + half * 0.55, y0 + (y1 - y0) * 0.45 + 1, col(C_PINE_H if tone else C_PINE_L))


def oak(s: Strip, x, base_y, h, tone=0, r=None):
    r = r or s.rng
    tw = max(4, int(h * 0.075))
    th = h * 0.5
    s.rect(x - tw, base_y - th, x + tw, base_y, col(C_TRUNK_D))
    s.rect(x - tw, base_y - th, x - tw + max(2, tw // 2), base_y, col(C_TRUNK))
    s.rect(x - tw + 1, base_y - th * 0.5, x - tw + 3, base_y - th * 0.5 + 14, col(C_TRUNK_L))
    # root flare
    s.poly([(x - tw - 4, base_y), (x - tw, base_y - 8), (x + tw, base_y - 8), (x + tw + 4, base_y)], col(C_TRUNK_D))
    # canopy: 4 overlapping blobs
    cy = base_y - h + h * 0.32
    cols = [(C_LEAF_D, C_LEAF, C_LEAF_L), (C_LEAF, C_LEAF_L, C_LEAF_H), (C_PINE, C_LEAF, C_LEAF_H)][tone % 3]
    blobs = [(-0.26, 0.10, 0.34), (0.24, 0.06, 0.32), (0.0, -0.10, 0.38), (-0.05, 0.20, 0.30)]
    for (bx, by, br) in blobs:
        cx = x + bx * h
        yy = cy + by * h
        rr = br * h * 0.62
        s.ellipse(cx, yy, rr, rr * 0.78, col(cols[0]))
    for (bx, by, br) in blobs:
        cx = x + bx * h
        yy = cy + by * h - 2
        rr = br * h * 0.62 - 3
        s.ellipse(cx, yy, rr, rr * 0.74, col(cols[1]))
    # lit crowns (upper-left) + leaf clusters
    for _ in range(int(h * 0.22)):
        bx = r.uniform(-0.36, 0.30)
        by = r.uniform(-0.30, 0.02)
        lx = x + bx * h
        ly = cy + by * h
        rr = r.randrange(2, 5)
        s.ellipse(lx, ly, rr, rr - 1, col(cols[2] if r.random() < 0.7 else cols[1]))
    for _ in range(int(h * 0.10)):
        bx = r.uniform(-0.3, 0.34)
        by = r.uniform(0.05, 0.3)
        s.ellipse(x + bx * h, cy + by * h, r.randrange(2, 4), 2, col(cols[0]))


def dead_tree(s: Strip, x, base_y, h):
    s.rect(x - 4, base_y - h, x + 4, base_y, col(C_TRUNK_D))
    s.rect(x - 4, base_y - h, x - 1, base_y, col(C_TRUNK))
    s.poly([(x - 9, base_y), (x - 4, base_y - 9), (x + 4, base_y - 9), (x + 9, base_y)], col(C_TRUNK_D))
    for (dx, dy, ln) in ((-1, 0.55, 0.30), (1, 0.68, 0.34), (-1, 0.8, 0.22), (1, 0.86, 0.2)):
        bx, by = x, base_y - h * dy
        s.line(bx, by, bx + dx * h * ln, by - h * ln * 0.55, col(C_TRUNK_D), 3)
        s.line(bx + dx * 2, by, bx + dx * h * ln * 0.8, by - h * ln * 0.4, col(C_TRUNK), 1)
        s.line(bx + dx * h * ln * 0.55, by - h * ln * 0.3, bx + dx * h * ln * 0.8, by - h * ln * 0.75, col(C_TRUNK_D), 2)


def bush(s: Strip, x, base_y, w=26, h=14, flowers=False):
    r = s.rng
    s.ellipse(x, base_y - h * 0.4, w * 0.5, h * 0.6, col(C_LEAF_D))
    s.ellipse(x - 2, base_y - h * 0.55, w * 0.42, h * 0.45, col(C_LEAF))
    s.ellipse(x - w * 0.18, base_y - h * 0.72, w * 0.22, h * 0.3, col(C_LEAF_L))
    for _ in range(6):
        s.px(x + r.uniform(-w * 0.35, w * 0.3), base_y - r.uniform(h * 0.3, h * 0.95), col(C_LEAF_H if r.random() < 0.6 else C_LEAF_L))
    if flowers:
        for _ in range(4):
            s.px(x + r.uniform(-w * 0.4, w * 0.35), base_y - r.uniform(h * 0.45, h * 0.95), col(C_GOLD))


def fern_row(s: Strip, a, b, n=None, base_y=H):
    r = s.rng
    n = n or max(2, int((b - a) / 50))
    for _ in range(n):
        x = r.uniform(a, b)
        for side in (-1, 1):
            ln = r.randrange(7, 12)
            s.poly([(x, base_y), (x + side * ln, base_y - ln * 0.7), (x + side * (ln + 3), base_y - 2)], col(C_PINE_D))
        s.rect(x - 1, base_y - 10, x + 1, base_y, col(C_PINE_D))


def grass_clump(s: Strip, x, base_y, n=5, h=10, c=None):
    r = s.rng
    c = c or col(C_GRASS_D)
    for _ in range(n):
        dx = r.randrange(-6, 7)
        hh = r.randrange(h // 2, h)
        s.poly([(x + dx - 1.5, base_y), (x + dx + r.uniform(-2, 2), base_y - hh), (x + dx + 1.5, base_y)], c)


# ---------------------------------------------------------------------------
# Structures and camp props
# ---------------------------------------------------------------------------

def banner_pole(s: Strip, x, base_y, h=132, torn=False):
    s.rect(x - 2, base_y - h, x + 2, base_y, col(C_WOOD_D))
    s.rect(x - 2, base_y - h, x, base_y, col(C_WOOD_L))
    s.rect(x - 4, base_y - h - 4, x + 4, base_y - h, col(C_WOOD_L))
    s.rect(x - 2, base_y - h - 8, x + 2, base_y - h - 4, col(C_GOLD))
    bw, bh = 16, 50
    top = base_y - h + 6
    s.rect(x - bw, top, x + bw, top + bh, col(C_RED))
    s.rect(x - bw, top, x + bw, top + 2, col(C_GOLD))
    s.rect(x - bw, top, x - bw + 3, top + bh, col(C_RED_D))
    s.rect(x + bw - 3, top, x + bw, top + bh, col(C_RED_D))
    # diamond emblem
    cx, cy = x, top + 18
    s.poly([(cx, cy - 8), (cx + 7, cy), (cx, cy + 8), (cx - 7, cy)], col(C_GOLD))
    s.poly([(cx, cy - 3), (cx + 3, cy), (cx, cy + 3), (cx - 3, cy)], col(C_RED_D))
    # bottom tails
    if torn:
        s.poly([(x - bw, top + bh), (x - 6, top + bh), (x - 10, top + bh + 8)], col(C_RED))
        s.poly([(x + 2, top + bh), (x + bw, top + bh), (x + 8, top + bh + 10)], col(C_RED))
    else:
        s.poly([(x - bw + 1, top + bh), (x - 4, top + bh), (x - bw + 1, top + bh + 9)], col(C_RED_D))
        s.poly([(x + 4, top + bh), (x + bw - 1, top + bh), (x + bw - 1, top + bh + 9)], col(C_RED_D))


def tent(s: Strip, x, base_y, k=1.0, lit=False):
    half = 56 * k
    tall = 84 * k
    # shadow
    s.ellipse(x, base_y, half * 1.05, 5 * k, (6, 10, 14, 120))
    # canvas body
    s.poly([(x, base_y - tall), (x + half, base_y), (x - half, base_y)], col(C_CLOTH))
    # lit side (facing open door)
    s.poly([(x, base_y - tall), (x + half, base_y), (x + half * 0.18, base_y)], col(C_CLOTH_L))
    s.poly([(x, base_y - tall), (x + half * 0.18, base_y), (x - half * 0.10, base_y)], col(C_CLOTH_H if lit else C_CLOTH_L))
    s.line(x, base_y - tall, x - half, base_y, col(C_CLOTH_D), 2)
    # door
    s.poly([(x - 2, base_y - tall * 0.56), (x + half * 0.30, base_y), (x - half * 0.30, base_y)], col('#0f0b10'))
    # seam stripes
    for i in (0.35, 0.65):
        s.line(x + half * i, base_y - 2, x + half * (i * 0.55), base_y - tall * (1 - i * 0.62), col(C_CLOTH_D), 1)
    # bandit band
    s.rect(x - half * 0.62, base_y - tall * 0.36, x + half * 0.62, base_y - tall * 0.36 + 7, col(C_RED))
    s.rect(x - half * 0.62, base_y - tall * 0.36, x + half * 0.62, base_y - tall * 0.36 + 1, col(C_RED_L))
    cx, cy = x, base_y - tall * 0.36 + 4
    s.poly([(cx, cy - 4), (cx + 4, cy), (cx, cy + 4), (cx - 4, cy)], col(C_GOLD))
    # patch
    s.rect(x + half * 0.42, base_y - tall * 0.2, x + half * 0.42 + 9 * k, base_y - tall * 0.2 + 8 * k, col(C_WOOD))
    # pole tip
    s.rect(x - 1, base_y - tall - 10, x + 1, base_y - tall, col(C_WOOD_L))
    s.poly([(x, base_y - tall - 18), (x + 6, base_y - tall - 13), (x, base_y - tall - 10)], col(C_RED_L))


def palisade(s: Strip, a, b, base_y, height=64):
    r = s.rng
    x = a
    while x < b - 6:
        w = r.randrange(11, 15)
        hh = height + r.randrange(-6, 7)
        s.rect(x, base_y - hh, x + w, base_y, col(C_WOOD_D))
        s.rect(x, base_y - hh, x + 3, base_y, col(C_WOOD))
        s.poly([(x, base_y - hh), (x + w // 2, base_y - hh - 7), (x + w, base_y - hh)], col(C_WOOD))
        s.line(x + w // 2, base_y - hh - 7, x + w, base_y - hh, col(C_WOOD_L), 1)
        s.rect(x + w - 2, base_y - hh + 2, x + w, base_y, col(C_WOOD_D))
        if r.random() < 0.3:
            s.rect(x + 4, base_y - hh + 14 + r.randrange(0, 16), x + 7, base_y - hh + 16 + r.randrange(0, 16), col(C_WOOD))
        x += w + 1
    # rope bands
    s.rect(a, base_y - height * 0.62, b, base_y - height * 0.62 + 3, col(C_WOOD_L))
    s.rect(a, base_y - height * 0.62 + 3, b, base_y - height * 0.62 + 4, col(C_WOOD_D))


def watchtower(s: Strip, x, base_y, h=150, watch_fire=True):
    wood, lit, dark = col(C_WOOD), col(C_WOOD_L), col(C_WOOD_D)
    top = base_y - h
    # legs
    for side in (-1, 1):
        s.rect(x + side * 26 - 3, top + 26, x + side * 26 + 4, base_y, wood)
        s.rect(x + side * 26 - 3, top + 26, x + side * 26 - 1, base_y, lit)
    # cross braces
    s.line(x - 26, base_y - 16, x + 27, base_y - h * 0.5, dark, 4)
    s.line(x + 27, base_y - 16, x - 26, base_y - h * 0.5, dark, 4)
    s.line(x - 26, base_y - 16, x + 27, base_y - h * 0.5, wood, 1)
    # platform
    s.rect(x - 38, top + 18, x + 38, top + 28, wood)
    s.rect(x - 38, top + 18, x + 38, top + 20, lit)
    s.rect(x - 40, top + 4, x - 35, top + 18, wood)
    s.rect(x + 35, top + 4, x + 40, top + 18, wood)
    s.rect(x - 40, top + 2, x + 40, top + 6, lit)
    for px_ in range(-32, 34, 11):
        s.rect(x + px_, top + 6, x + px_ + 2, top + 18, wood)
    # roof
    s.poly([(x, top - 44), (x + 46, top), (x - 46, top)], col('#20232f'))
    s.poly([(x, top - 44), (x + 46, top), (x + 10, top)], col('#343a4e'))
    s.line(x, top - 44, x - 46, top, col('#15161f'), 2)
    s.line(x, top - 44, x + 46, top, col('#4a5270'), 1)
    s.rect(x - 1, top - 54, x + 1, top - 44, col(C_WOOD_L))
    # ladder
    for r_ in range(0, int(h) - 30, 14):
        s.rect(x + 6, base_y - 14 - r_, x + 24, base_y - 12 - r_, lit)
    # brazier
    s.rect(x - 8, top - 12, x + 8, top - 4, col(C_IRON_D))
    s.rect(x - 8, top - 12, x + 8, top - 10, col(C_IRON_L))
    if watch_fire:
        s.rect(x - 5, top - 20, x + 5, top - 12, col(C_FIRE))
        s.rect(x - 3, top - 26, x + 3, top - 16, col(C_FIRE_L))
        s.rect(x - 1, top - 22, x + 2, top - 14, col(C_FIRE_H))
        s.fire(x, top - 4, 0.7, 'brazier')


def campfire(s: Strip, x, base_y):
    for i in range(7):
        sx = x - 26 + i * 8
        s.ellipse(sx + 4, base_y - 3, 5, 4, col(C_STONE))
        s.ellipse(sx + 4, base_y - 4, 4, 2, col(C_STONE_L))
    s.line(x - 18, base_y - 4, x + 12, base_y - 12, col(C_WOOD_D), 5)
    s.line(x + 18, base_y - 4, x - 12, base_y - 12, col(C_WOOD), 5)
    s.rect(x - 9, base_y - 26, x + 9, base_y - 6, col(C_FIRE_D))
    s.rect(x - 6, base_y - 34, x + 6, base_y - 10, col(C_FIRE))
    s.rect(x - 3, base_y - 30, x + 3, base_y - 12, col(C_FIRE_H))
    s.fire(x, base_y - 6, 1.0, 'campfire')


def crate(s: Strip, x, base_y, size=24, tilt=0):
    s.rect(x - size / 2, base_y - size, x + size / 2, base_y, col(C_WOOD))
    s.rect(x - size / 2, base_y - size, x + size / 2, base_y - size + 3, col(C_WOOD_H))
    s.rect(x - size / 2, base_y - 3, x + size / 2, base_y, col(C_WOOD_D))
    s.line(x - size / 2, base_y - size, x + size / 2, base_y, col(C_WOOD_D), 2)
    s.line(x + size / 2, base_y - size, x - size / 2, base_y, col(C_WOOD_D), 2)
    s.rect(x - size / 2, base_y - size / 2 - 2, x + size / 2, base_y - size / 2 + 2, col(C_WOOD_L))


def sack(s: Strip, x, base_y, k=1.0):
    s.ellipse(x, base_y - 9 * k, 9 * k, 10 * k, col('#5a4a34'))
    s.ellipse(x - 2, base_y - 11 * k, 6 * k, 6 * k, col('#7a6647'))
    s.rect(x - 3 * k, base_y - 20 * k, x + 3 * k, base_y - 16 * k, col('#463726'))


def cart(s: Strip, x, base_y, k=1.0, broken=False):
    w = 44 * k
    wh = 26 * k
    # body
    s.rect(x - w, base_y - wh, x + w, base_y - 8, col(C_WOOD))
    s.rect(x - w, base_y - wh, x + w, base_y - 8 + 3, col(C_WOOD_L))
    for i in range(1, 5):
        s.rect(x - w + i * (2 * w / 5) - 1, base_y - wh, x - w + i * (2 * w / 5) + 1, base_y - 8, col(C_WOOD_D))
    s.rect(x - w, base_y - wh + 8, x + w, base_y - wh + 10, col(C_WOOD_D))
    # wheels
    for side in (-1, 1):
        wx = x + side * w * 0.55
        s.ellipse(wx, base_y - 6, 12 * k, 12 * k, col(C_WOOD_D))
        s.ellipse(wx, base_y - 6, 8 * k, 8 * k, col(C_WOOD))
        s.ellipse(wx, base_y - 6, 3 * k, 3 * k, col(C_IRON))
        for a in range(0, 360, 60):
            s.line(wx, base_y - 6, wx + math.cos(math.radians(a)) * 9 * k, base_y - 6 + math.sin(math.radians(a)) * 9 * k, col(C_WOOD_D), 1)
    if broken:
        s.poly([(x - w, base_y - wh), (x - w * 0.3, base_y - wh - 8), (x - w * 0.1, base_y - wh + 2)], col(C_WOOD_D))
        s.line(x + w * 0.2, base_y - wh, x + w * 1.15, base_y - wh - 16, col(C_WOOD), 4)
        s.line(x + w * 0.2, base_y - wh, x + w * 1.15, base_y - wh - 16, col(C_WOOD_L), 1)


def fence(s: Strip, a, b, base_y, height=26, gaps=True):
    x = a
    while x <= b:
        if not gaps or s.rng.random() < 0.8:
            hh = height + s.rng.randrange(-4, 5)
            s.rect(x - 2, base_y - hh, x + 2, base_y, col(C_WOOD_D))
            s.rect(x - 2, base_y - hh, x, base_y, col(C_WOOD_L))
        x += 22
    s.rect(a, base_y - height * 0.7, b, base_y - height * 0.7 + 3, col(C_WOOD))
    s.rect(a, base_y - height * 0.3, b, base_y - height * 0.3 + 2, col(C_WOOD_D))


def signpost(s: Strip, x, base_y):
    s.rect(x - 2, base_y - 56, x + 2, base_y, col(C_WOOD))
    s.rect(x - 2, base_y - 56, x, base_y, col(C_WOOD_L))
    s.poly([(x - 26, base_y - 62), (x + 22, base_y - 62), (x + 30, base_y - 54), (x + 22, base_y - 46), (x - 26, base_y - 46)], col(C_WOOD_L))
    s.poly([(x - 26, base_y - 46), (x + 22, base_y - 46), (x + 30, base_y - 54), (x, base_y - 54)], col(C_WOOD))
    s.rect(x - 20, base_y - 56, x + 12, base_y - 55, col(C_WOOD_D))
    s.rect(x - 20, base_y - 51, x + 6, base_y - 50, col(C_WOOD_D))


def chest_decor(s: Strip, x, base_y):  # scenery only (loot chests are drawn at runtime)
    pass


# ---------------------------------------------------------------------------
# Collision-matched obstacles (from encounter terrain)
# ---------------------------------------------------------------------------

def draw_solid(s: Strip, sd: dict):
    kind = sd.get('kind', 'rock')
    x0, x1, top = sd['x0'], sd['x1'], sd['top']
    base = GY
    cx = (x0 + x1) * 0.5
    w = x1 - x0
    h = base - top
    if kind == 'log':
        s.rect(x0, top + 2, x1, base, col(C_TRUNK))
        s.rect(x0, top + 2, x1, top + 7, col(C_TRUNK_L))
        s.rect(x0, base - 6, x1, base, col(C_TRUNK_D))
        # bark streaks
        r = s.rng
        for _ in range(5):
            xx = r.uniform(x0 + 4, x1 - 8)
            s.rect(xx, top + r.uniform(8, h - 10), xx + r.randrange(5, 12), top + r.uniform(9, h - 9), col(C_TRUNK_D))
        # cut ends
        s.ellipse(x0 + 2, (top + base) * 0.5 + 2, 4, h * 0.5 - 2, col(C_WOOD_L))
        s.ellipse(x0 + 2, (top + base) * 0.5 + 2, 2, h * 0.3, col(C_WOOD))
        # moss
        s.rect(x0 + 6, top + 2, x0 + 16, top + 4, col(C_MOSS))
        s.rect(x1 - 20, top + 2, x1 - 8, top + 4, col(C_MOSS))
    elif kind == 'rock':
        s.poly([(x0, base), (x0 + 2, top + h * 0.35), (x0 + w * 0.28, top + 2), (x0 + w * 0.62, top), (x1 - w * 0.18, top + h * 0.28), (x1, base)], col(C_STONE))
        s.poly([(x0 + w * 0.28, top + 2), (x0 + w * 0.62, top), (x1 - w * 0.18, top + h * 0.28), (x1 - 2, base), (x0 + w * 0.62, base), (x0 + w * 0.5, top + h * 0.4)], col(C_STONE_D))
        s.line(x0 + w * 0.28, top + 2, x0 + w * 0.5, top + h * 0.34, col(C_STONE_H), 2)
        s.line(x0 + w * 0.28, top + 2, x0 + w * 0.62, top, col(C_STONE_L), 2)
        s.rect(x0 + w * 0.34, top, x0 + w * 0.56, top + 3, col(C_MOSS))
        s.rect(x0 + 3, base - 6, x0 + w * 0.4, base - 3, col(C_STONE_L))
    elif kind == 'barricade':
        # sharpened logs crossed: a hedge of stakes on a base beam.
        s.rect(x0, top + 6, x1, base, col(C_WOOD_D))
        n = max(3, int(w / 7))
        for i in range(n):
            bx = x0 + (i + 0.5) * w / n
            tipx = bx + (6 if i % 2 else -6)
            s.poly([(bx - 3.5, top + 10), (tipx, top - 2), (bx + 3.5, top + 10)], col(C_WOOD_L if i % 2 else C_WOOD))
            s.line(tipx, top - 2, bx - 3, top + 10, col(C_WOOD_D), 1)
            s.rect(bx - 1, top + 10, bx + 1, base - 2, col(C_WOOD_D if i % 2 else C_WOOD))
        s.rect(x0 - 2, top + 14, x1 + 2, top + 19, col(C_WOOD_L))
        s.rect(x0 - 2, top + 19, x1 + 2, top + 21, col(C_WOOD_D))
        s.rect(x0, base - 5, x1, base, col(C_WOOD_D))
        # coral band
        s.rect(cx - 8, top + 22, cx + 8, top + 26, col(C_RED))
    elif kind == 'cart':
        cart(s, cx, base, k=min(1.0, w / 92.0 + 0.35), broken=True)
        s.rect(x0, top, x1, base, col(C_WOOD_D, 0))  # keep bounds explicit for reviewers
    elif kind == 'ruin':
        # broken stone wall block
        blocks = max(2, int(round(w / 16)))
        bw = w / blocks
        r = s.rng
        for i in range(blocks):
            bh = h - (r.randrange(0, 10) if i in (0, blocks - 1) else 0)
            bx0 = x0 + i * bw
            s.rect(bx0, base - bh, bx0 + bw - 1, base, col(C_STONE))
            s.rect(bx0, base - bh, bx0 + bw - 1, base - bh + 3, col(C_STONE_L))
            s.rect(bx0, base - bh, bx0 + 2, base, col(C_STONE_L))
            s.rect(bx0 + bw - 3, base - bh + 3, bx0 + bw - 1, base, col(C_STONE_D))
            for row in range(1, max(2, int(bh / 12))):
                yy = base - bh + row * 12
                s.rect(bx0, yy, bx0 + bw - 1, yy + 1, col(C_STONE_D))
                if (row + i) % 2:
                    s.rect(bx0 + bw * 0.5, yy, bx0 + bw * 0.5 + 1, yy + 12, col(C_STONE_D))
        s.rect(x0 + 4, top + 2, x0 + w * 0.45, top + 5, col(C_MOSS))
        s.rect(x1 - w * 0.3, top + 12, x1 - 4, top + 15, col(C_MOSS))
    elif kind == 'terrace':
        # grassy plateau with a rock face
        s.rect(x0, top, x1, base, col(C_STONE_D))
        # strata
        r = s.rng
        yy = top + 10
        while yy < base:
            s.rect(x0 + r.randrange(0, 8), yy, x1 - r.randrange(0, 8), yy + 1, col(C_STONE))
            s.rect(x0 + 20 + r.randrange(0, 30), yy, x0 + 40 + r.randrange(0, 30), yy + 4, col(C_STONE))
            yy += r.randrange(9, 16)
        s.rect(x0, top + 14, x1, base, col(C_SOIL_D, 0))
        # grass top cap
        s.rect(x0 - 2, top, x1 + 2, top + 8, col(C_GRASS))
        s.rect(x0 - 2, top, x1 + 2, top + 2, col(C_GRASS_L))
        s.rect(x0 - 1, top + 8, x1 + 1, top + 11, col(C_GRASS_D))
        for _ in range(int(w / 12)):
            gx = r.uniform(x0, x1)
            s.rect(gx, top - r.randrange(2, 6), gx + 2, top, col(C_GRASS_L))
    elif kind == 'post':
        # gate post with lantern
        s.rect(x0, top, x1, base, col(C_WOOD_D))
        s.rect(x0, top, x0 + 4, base, col(C_WOOD_L))
        s.rect(x0 - 3, top - 4, x1 + 3, top + 4, col(C_WOOD_L))
        s.rect(x0 - 2, top - 8, x1 + 2, top - 4, col(C_GOLD_D))
        # lantern bracket
        bx = x1 if x0 < cx else x0
        s.rect(x1, top + 16, x1 + 12, top + 19, col(C_IRON_D))
        s.rect(x1 + 6, top + 19, x1 + 14, top + 30, col(C_IRON_D))
        s.rect(x1 + 8, top + 21, x1 + 12, top + 28, col(C_FIRE_L))
        s.fire(x1 + 10, top + 30, 0.5, 'lantern')
    else:
        s.rect(x0, top, x1, base, col(C_STONE))


def draw_platform(s: Strip, p: dict):
    x0, x1, y = p['x0'], p['x1'], p['y']
    # planks
    s.rect(x0 - 4, y, x1 + 4, y + 6, col(C_WOOD))
    s.rect(x0 - 4, y, x1 + 4, y + 2, col(C_WOOD_H))
    s.rect(x0 - 4, y + 6, x1 + 4, y + 8, col(C_WOOD_D))
    x = x0
    while x < x1:
        s.rect(x, y + 2, x + 1, y + 6, col(C_WOOD_D))
        x += 9
    # support posts (to the ground for low decks)
    for px_ in (x0 + 4, x1 - 4):
        s.rect(px_ - 2, y + 8, px_ + 2, GY, col(C_WOOD_D))
        s.rect(px_ - 2, y + 8, px_, GY, col(C_WOOD))
    # rail posts on the far side
    for rx in range(int(x0) + 6, int(x1) - 2, 22):
        s.rect(rx - 1, y - 12, rx + 1, y, col(C_WOOD))
    s.rect(x0 + 4, y - 13, x1 - 4, y - 10, col(C_WOOD_L))
    # rope tassels
    for rx in range(int(x0) + 10, int(x1) - 4, 26):
        s.line(rx, y - 10, rx, y - 2, col(C_WOOD_L), 1)


def draw_stairs(s: Strip, r: dict, wooden=False):
    x0, y0, x1, y1 = r['x0'], r['y0'], r['x1'], r['y1']
    n = max(3, int(abs(x1 - x0) / 9))
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        xa = x0 + (x1 - x0) * t0
        xb = x0 + (x1 - x0) * t1
        ya = y0 + (y1 - y0) * t0
        yb = y0 + (y1 - y0) * t1
        top = min(ya, yb)
        bot = max(ya, yb)
        if wooden:
            s.rect(xa, top, xb + 1, bot + 4, col(C_WOOD))
            s.rect(xa, top, xb + 1, top + 2, col(C_WOOD_H))
            s.rect(xa, bot + 2, xb + 1, bot + 4, col(C_WOOD_D))
        else:
            s.rect(xa, top, xb + 1, bot + 2, col(C_STONE))
            s.rect(xa, top, xb + 1, top + 2, col(C_STONE_H))
            s.rect(xa, bot, xb + 1, bot + 2, col(C_STONE_D))
    # side underfill down to the ground
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        xa = x0 + (x1 - x0) * t0
        xb = x0 + (x1 - x0) * t1
        top = max(y0 + (y1 - y0) * t0, y0 + (y1 - y0) * t1)
        if GY - top > 2:
            s.rect(xa, top, xb + 1, GY, col(C_WOOD_D if wooden else C_STONE_D))
    # railing
    rail = col(C_WOOD_L if wooden else C_STONE_L)
    for i in range(0, n + 1, 2):
        t = i / n
        px_ = x0 + (x1 - x0) * t
        py_ = y0 + (y1 - y0) * t
        s.rect(px_ - 1, py_ - 14, px_ + 1, py_, col(C_WOOD if wooden else C_STONE))
    s.line(x0, y0 - 14, x1, y1 - 14, rail, 2)


# ---------------------------------------------------------------------------
# Section painters
# ---------------------------------------------------------------------------

def back_treeline(s: Strip, a=None, b=None, density=0.5, tones=(0, 1), base_y=GY + 2, min_h=120, max_h=230):
    """Big trees standing at the back of the play line (their trunks sit on the ground line)."""
    r = s.rng
    if isinstance(a, (tuple, list)):
        a, b = a
    a = s.x0 if a is None else a
    b = s.x1 if b is None else b
    x = a + r.uniform(0, 30)
    while x < b - 10:
        h = r.uniform(min_h, max_h)
        if r.random() < density:
            if r.random() < 0.55:
                pine(s, x, base_y, h, tone=r.choice(tones))
            else:
                oak(s, x, base_y, h * 0.82, tone=r.choice(tones))
        x += r.uniform(70, 150)


def finish(s: Strip, forests=True):
    # Soft ground contact shadow along the bottom edge + fern fringe.
    r = s.rng
    x = s.x0
    while x < s.x1:
        w = r.randrange(40, 110)
        s.ellipse(x + w * 0.5, H - 2, w * 0.5, 3, (4, 8, 10, 160))
        x += w * 0.8


def paint_mission_intro(s: Strip):
    ground_forest(s)
    back_treeline(s, density=0.7, tones=(0, 1, 2), max_h=220)
    # Distant village silhouette on the horizon gap.
    signpost(s, 212, GY)
    banner_pole(s, 300, GY, 120, torn=True)
    fence(s, 380, 560, GY, 24)
    bush(s, 640, GY, 34, 16, flowers=True)
    oak(s, 92, GY + 2, 190, tone=1)
    s.rect(40, GY - 1, 60, GY, col(C_STONE))  # milestone
    s.rect(42, GY - 20, 58, GY, col(C_STONE))
    s.rect(42, GY - 20, 58, GY - 17, col(C_STONE_L))
    s.rect(44, GY - 14, 56, GY - 13, col(C_STONE_D))
    s.rect(44, GY - 10, 52, GY - 9, col(C_STONE_D))


def paint_forest_trail(s: Strip):
    ground_forest(s)
    back_treeline(s, density=0.65, tones=(0, 1, 2), max_h=225)
    dead_tree(s, 1180, GY, 120)
    banner_pole(s, 1120, GY, 100, torn=True)
    bush(s, 1250, GY, 30, 14)
    bush(s, 1590, GY, 26, 12, flowers=False)
    bush(s, 2160, GY, 34, 16, flowers=True)
    fern_row(s, 760, 2500, 22, GY + 14)
    # Archer lookout rock at the east side (scenery behind the path)
    s.poly([(2190, GY - 10), (2230, GY - 56), (2300, GY - 64), (2360, GY - 30), (2390, GY - 10)], col(C_STONE))
    s.poly([(2230, GY - 56), (2300, GY - 64), (2360, GY - 30), (2320, GY - 24), (2270, GY - 44)], col(C_STONE_L))
    # Small wooden barricade markers at the trail end.
    s.rect(2420, GY - 42, 2424, GY, col(C_WOOD_D))
    s.rect(2436, GY - 42, 2440, GY, col(C_WOOD_D))
    s.rect(2416, GY - 40, 2444, GY - 34, col(C_WOOD))


def paint_forest_paths(s: Strip):
    ground_forest(s, road=False)
    back_treeline(s, (2500, 3040), density=0.5, tones=(0, 1, 2), max_h=215)
    back_treeline(s, (3400, 3800), density=0.6, tones=(0, 1, 2), max_h=225)
    # Vista gap above the terrace: no tall trees behind the plateau.
    dead_tree(s, 3760, GY, 96)
    bush(s, 2600, GY, 28, 13)
    bush(s, 2990, GY, 34, 16, flowers=True)
    bush(s, 3440, GY, 28, 14)
    fern_row(s, 2500, 3050, 10, GY + 14)
    fern_row(s, 3400, 3800, 8, GY + 14)
    # Trail lantern on the terrace
    s.rect(3310, 248 - 46, 3314, 248, col(C_WOOD_D))
    s.rect(3304, 248 - 46, 3326, 248 - 43, col(C_WOOD_L))
    s.rect(3320, 248 - 42, 3328, 248 - 32, col(C_IRON_D))
    s.rect(3322, 248 - 40, 3326, 248 - 34, col(C_FIRE_L))
    s.fire(3324, 248 - 32, 0.5, 'lantern')
    # Hidden gem: old shrine stone with moss behind the deck
    s.rect(3560, GY - 58, 3576, GY, col(C_STONE))
    s.rect(3560, GY - 58, 3576, GY - 54, col(C_STONE_L))
    s.rect(3590, GY - 38, 3602, GY, col(C_STONE))
    s.rect(3590, GY - 38, 3602, GY - 35, col(C_STONE_L))
    s.rect(3563, GY - 46, 3573, GY - 45, col(C_GOLD))
    s.rect(3563, GY - 40, 3570, GY - 39, col(C_GOLD))


def paint_first_captive(s: Strip):
    ground_forest(s)
    back_treeline(s, (3800, 4120), density=0.5, tones=(0, 1, 2))
    back_treeline(s, (4880, 5000), density=0.5, tones=(0, 1, 2))
    # Captive post at 4300 (civilian anchor) with ropes and a small rope coil.
    s.rect(4294, GY - 92, 4300, GY, col(C_WOOD_D))
    s.rect(4294, GY - 92, 4296, GY, col(C_WOOD_L))
    s.rect(4286, GY - 96, 4308, GY - 90, col(C_WOOD))
    s.line(4296, GY - 86, 4318, GY - 62, col('#b9965c'), 2)
    s.line(4296, GY - 80, 4312, GY - 60, col('#b9965c'), 1)
    # Wrecked wagon behind the cart solid.
    s.ellipse(4230, GY - 54, 26, 26, col(C_WOOD_D))
    s.ellipse(4230, GY - 54, 20, 20, col(C_WOOD))
    s.rect(4206, GY - 58, 4254, GY - 50, col(C_WOOD_L))
    tent(s, 4720, GY, 0.72)
    campfire(s, 4480, GY)
    banner_pole(s, 4900, GY, 110, torn=True)
    bush(s, 4140, GY, 30, 14)
    bush(s, 4860, GY, 26, 13, flowers=True)
    fern_row(s, 3800, 5000, 14, GY + 14)
    # Hanging cage (empty) at 4560
    s.rect(4556, GY - 104, 4562, GY, col(C_IRON_D))
    s.rect(4540, GY - 100, 4578, GY - 96, col(C_IRON_D))
    for i in range(5):
        s.rect(4544 + i * 7, GY - 96, 4546 + i * 7, GY - 62, col(C_IRON))
    s.rect(4540, GY - 64, 4578, GY - 60, col(C_IRON))


def paint_outer_camp(s: Strip):
    ground_forest(s)
    # Palisade walls behind the camp (left and right of the watch deck gap).
    palisade(s, 5100, 5560, GY, 62)
    palisade(s, 5840, 6180, GY, 62)
    palisade(s, 6330, 6900, GY, 66)
    back_treeline(s, (5000, 5100), density=0.8, tones=(0, 1))
    back_treeline(s, (6900, 7100), density=0.8, tones=(0, 1))
    watchtower(s, 6180, GY - 2, 150)
    tent(s, 5400, GY, 0.95)
    tent(s, 5960, GY, 0.9)
    tent(s, 6440, GY, 1.0)
    tent(s, 6640, GY, 0.8)
    campfire(s, 5600, GY)
    campfire(s, 6110, GY)
    banner_pole(s, 5350, GY, 125)
    banner_pole(s, 6320, GY, 130)
    banner_pole(s, 6830, GY, 116)
    crate(s, 5420, GY, 22)
    sack(s, 5460, GY, 0.9)
    sack(s, 5444, GY, 0.8)
    # Cook pot over the fire at 6110.
    s.line(6096, GY - 34, 6124, GY - 34, col(C_IRON_D), 2)
    s.ellipse(6110, GY - 28, 13, 10, col(C_IRON_D))
    s.ellipse(6110, GY - 31, 12, 5, col(C_IRON))
    s.ellipse(6110, GY - 33, 9, 3, col('#5a3a1e'))
    fern_row(s, 5000, 7100, 16, GY + 14)


def paint_mixed_groups(s: Strip):
    ground_forest(s)
    back_treeline(s, density=0.55, tones=(0, 1, 2), max_h=220)
    # Enemy palisade behind the barricade line.
    palisade(s, 7560, 7940, GY, 58)
    palisade(s, 7978, 8230, GY, 58)
    banner_pole(s, 7490, GY, 122)
    banner_pole(s, 8180, GY, 128)
    tent(s, 8360, GY, 0.72)
    # Arrows stuck in the ground.
    for ax in (7670, 7740, 7810, 8010, 8090):
        s.line(ax, GY - 2, ax + 5, GY - 22, col(C_WOOD_L), 1)
        s.line(ax + 5, GY - 22, ax + 8, GY - 19, col(C_RED_L), 1)
    bush(s, 7250, GY, 32, 15, flowers=True)
    bush(s, 8460, GY, 30, 14)
    fern_row(s, 7100, 8500, 14, GY + 14)


def paint_loot_cache(s: Strip):
    ground_forest(s)
    back_treeline(s, (8500, 8780), density=0.6, tones=(0, 1, 2))
    back_treeline(s, (9300, 9400), density=0.7, tones=(0, 1, 2))
    # Rocky alcove / ruined hut behind the cache (x 8980..9340).
    s.poly([(8960, GY), (8990, GY - 120), (9060, GY - 150), (9160, GY - 142), (9260, GY - 150), (9330, GY - 110), (9370, GY)], col(C_STONE_D))
    s.poly([(8990, GY - 120), (9060, GY - 150), (9160, GY - 142), (9260, GY - 150), (9330, GY - 110), (9270, GY - 92), (9160, GY - 110), (9060, GY - 96)], col(C_STONE))
    s.line(9060, GY - 150, 9160, GY - 142, col(C_STONE_H), 2)
    s.line(9160, GY - 142, 9260, GY - 150, col(C_STONE_L), 2)
    s.rect(9000, GY - 128, 9100, GY - 122, col(C_MOSS))
    # Hut arch opening (dark) and wooden roof posts.
    s.poly([(9080, GY), (9090, GY - 74), (9140, GY - 88), (9190, GY - 72), (9200, GY)], col('#0c1218'))
    s.rect(9084, GY - 90, 9094, GY, col(C_WOOD_D))
    s.rect(9186, GY - 88, 9196, GY, col(C_WOOD_D))
    s.line(9070, GY - 92, 9210, GY - 104, col(C_WOOD), 5)
    s.line(9070, GY - 98, 9210, GY - 110, col(C_WOOD_L), 1)
    # Hanging lantern inside the ruin
    s.rect(9138, GY - 88, 9140, GY - 78, col(C_IRON_D))
    s.rect(9134, GY - 78, 9146, GY - 66, col(C_IRON_D))
    s.rect(9137, GY - 76, 9143, GY - 69, col(C_FIRE_L))
    s.fire(9140, GY - 66, 0.6, 'lantern')
    sack(s, 9040, GY, 0.9)
    sack(s, 9058, GY, 0.8)
    sack(s, 9310, GY, 0.9)
    bush(s, 8620, GY, 32, 15)
    fern_row(s, 8500, 9400, 12, GY + 14)


def paint_cave_hidden_path(s: Strip):
    r = s.rng
    # Rock face across the whole section with a tunnel opening from 9560 to 10620.
    face_top = 30
    # back wall inside the cave
    s.rect(9400, 96, 10700, GY, col('#0e1620'))
    # Entering and leaving rock masses (with the archways kept open).
    rock = col(C_STONE_D)
    rock_l = col(C_STONE)
    rock_h = col(C_STONE_L)
    # Left rock face 9400..9560, opening arch between y 140..320
    s.rect(9400, face_top, 9560, GY, rock)
    s.poly([(9400, 24), (9420, 70), (9480, 96), (9540, 110), (9580, 150), (9620, 150), (9660, 60), (9560, 30), (9400, 40)], rock)
    # arch: cut the opening (transparent) on the left mass
    s.d.rectangle([0, 0, 0, 0], fill=(0, 0, 0, 0))
    mask = Image.new('L', (s.w, H), 0)
    md = ImageDraw.Draw(mask)
    def arch_pts(cx_l, w, top_y):
        pts = []
        for i in range(0, 13):
            a = math.pi * i / 12
            pts.append((cx_l + math.cos(a) * w * 0.5, top_y + 16 - math.sin(a) * 16, ))
        pts += [(cx_l + w * 0.5, GY), (cx_l - w * 0.5, GY)]
        return pts
    md.polygon(arch_pts(s.lx(9500), 92, 168), fill=255)
    md.polygon(arch_pts(s.lx(10670), 92, 168), fill=255)
    # carve the archways out of the strip
    arr = s.img.load()
    mk = mask.load()
    for yy in range(H):
        for xx in range(s.w):
            if mk[xx, yy] > 0:
                arr[xx, yy] = (0, 0, 0, 0)
    # re-open the cave interior (back wall) between the arches
    s.rect(9546, 150, 10624, GY, col('#0e1620'))
    # re-draw rock right of the exit arch
    s.rect(10716, 100, 10700 + 0, GY, col('#0e1620', 0))
    s.rect(10624, face_top, 10700, GY, rock)
    s.poly([(10600, 60), (10650, 30), (10700, 26), (10700, 150), (10640, 150)], rock)
    # ceiling above the interior: stalactites & dark rock band
    s.rect(9540, 64, 10630, 112, col('#0a1119'))
    x = 9560
    while x < 10610:
        w = r.randrange(10, 26)
        hh = r.randrange(18, 64)
        s.poly([(x, 110), (x + w * 0.5, 110 + hh), (x + w, 110)], col('#0a1119'))
        s.line(x + w * 0.5, 112 + hh, x + w * 0.5, 112 + hh * 0.7, col('#18222e'), 1)
        if r.random() < 0.7:
            hh2 = r.randrange(24, 70)
            xx = x + w * 0.4
            s.poly([(xx, 62), (xx + 7, 62 + hh2), (xx + 14, 62)], col('#0c141c'))
        x += w + r.randrange(4, 16)
    s.rect(9540, 60, 10630, 68, col('#080e15'))
    # rock texture on the wall & wall top edge
    for _ in range(70):
        xx = r.uniform(9560, 10610)
        yy = r.uniform(125, 310)
        ww = r.randrange(10, 44)
        s.rect(xx, yy, xx + ww, yy + 1, col('#131d28'))
        if r.random() < 0.5:
            s.rect(xx + 4, yy + 4, xx + ww * 0.7, yy + 5, col('#18242f'))
    for _ in range(40):
        xx = r.uniform(9546, 10620)
        yy = r.uniform(140, 300)
        ww = r.randrange(4, 16)
        hh = r.randrange(3, 10)
        s.ellipse(xx, yy, ww * 0.5, hh * 0.5, col('#0b131b'))
    # cave mouth / exit rim stones
    for cx_l in (s.lx(9500), s.lx(10670)):
        for a in range(180, 361, 18):
            px_ = cx_l + math.cos(math.radians(a)) * 48
            py_ = 166 - math.sin(math.radians(a)) * 18 + 6
            s.d.ellipse([px_ - 6, py_ - 5, px_ + 6, py_ + 5], fill=col(C_STONE_L))
    # wooden support frames inside the cave
    for fx in (9760, 10180, 10480):
        s.rect(fx, 104, fx + 10, GY, col(C_WOOD_D))
        s.rect(fx, 104, fx + 3, GY, col(C_WOOD))
        s.rect(fx + 96, 104, fx + 106, GY, col(C_WOOD_D))
        s.rect(fx + 96, 104, fx + 99, GY, col(C_WOOD))
        s.rect(fx - 6, 98, fx + 112, 112, col(C_WOOD))
        s.rect(fx - 6, 98, fx + 112, 101, col(C_WOOD_L))
        s.line(fx + 6, 112, fx + 40, 130, col(C_WOOD_D), 4)
        s.line(fx + 100, 112, fx + 66, 130, col(C_WOOD_D), 4)
        # torch
        s.rect(fx + 47, 140, fx + 53, 156, col(C_WOOD_D))
        s.rect(fx + 46, 132, fx + 54, 142, col(C_FIRE))
        s.rect(fx + 48, 126, fx + 52, 136, col(C_FIRE_H))
        s.fire(fx + 50, 142, 0.7, 'torch')
    # glowing crystals
    for (cx, cy) in ((9880, GY - 42), (10300, 150), (10540, 250)):
        s.poly([(cx, cy - 10), (cx + 6, cy), (cx, cy + 8), (cx - 6, cy)], col('#3a9fb8'))
        s.poly([(cx, cy - 10), (cx + 3, cy - 2), (cx, cy + 2)], col('#9fe6f2'))
    # underground pool band at the bottom
    s.rect(9700, GY + 12, 9950, GY + 26, col(C_WATER_D))
    s.rect(9700, GY + 12, 9950, GY + 14, col(C_WATER))
    s.rect(9712, GY + 16, 9760, GY + 17, col(C_WATER_L))
    s.rect(9850, GY + 20, 9906, GY + 21, col(C_WATER_L))
    ground_cave(s)
    # Re-floor the cave section ground only where the cave interior is; the entrance keeps forest ground.
    ground_forest(s, 9400, 9560)
    ground_forest(s, 10624, 10700)
    ground_cave(s, 9560, 10624)
    # Ensure ground band is drawn on top of pool
    s.rect(9700, GY + 30, 9950, GY + 36, col('#101821'))


def paint_wooden_bridge(s: Strip):
    # Ravine between 10950 and 11520; forests on both banks.
    ground_forest(s, 10700, 10956)
    ground_forest(s, 11516, 12000)
    # ravine walls
    r = s.rng
    a, b = 10950, 11522
    s.rect(a, GY + 2, b, H, col('#081019'))
    # depth bands
    s.rect(a, GY + 2, b, GY + 10, col('#0d1a26'))
    s.rect(a, GY + 34, b, H, col('#060b12'))
    # cliff faces on both sides
    s.poly([(a, GY + 2), (a, H), (a + 34, H), (a + 22, GY + 26)], col(C_STONE_D))
    s.poly([(b, GY + 2), (b, H), (b - 34, H), (b - 22, GY + 26)], col(C_STONE_D))
    s.line(a + 2, GY + 2, a + 22, GY + 26, col(C_STONE_L), 2)
    s.line(b - 2, GY + 2, b - 22, GY + 26, col(C_STONE_L), 2)
    # river far below
    s.rect(a + 30, 348, b - 30, H, col(C_WATER_D))
    s.rect(a + 30, 348, b - 30, 350, col(C_WATER))
    for _ in range(10):
        xx = r.uniform(a + 40, b - 70)
        s.rect(xx, 352 + r.randrange(0, 6), xx + r.randrange(8, 26), 353 + r.randrange(0, 6), col(C_WATER_L))
    # mist
    s.rect(a, GY + 16, b, GY + 24, (60, 96, 110, 40))
    # bridge deck (walkable surface at GY)
    s.rect(a - 6, GY, b + 6, GY + 7, col(C_WOOD))
    s.rect(a - 6, GY, b + 6, GY + 2, col(C_WOOD_H))
    s.rect(a - 6, GY + 7, b + 6, GY + 10, col(C_WOOD_D))
    x = a
    while x < b:
        s.rect(x, GY + 2, x + 1, GY + 7, col(C_WOOD_D))
        if r.random() < 0.12:
            s.rect(x + 2, GY + 1, x + 6, GY + 5, col('#120c09'))  # broken plank gap
        x += 10
    # cross beams under the deck
    for bx in range(int(a) + 20, int(b), 90):
        s.rect(bx - 3, GY + 10, bx + 3, GY + 22, col(C_WOOD_D))
    # support pillars into the ravine
    for px_ in (a + 60, a + 290, a + 500):
        s.rect(px_ - 5, GY + 10, px_ + 5, 352, col(C_WOOD_D))
        s.rect(px_ - 5, GY + 10, px_ - 1, 352, col(C_WOOD))
    # rope rails: posts every ~84 px, sagging rope
    posts = [a + 8 + i * 92 for i in range(6)] + [b - 8]
    for i, px_ in enumerate(posts):
        s.rect(px_ - 2, GY - 40, px_ + 2, GY + 2, col(C_WOOD_D))
        s.rect(px_ - 2, GY - 40, px_, GY + 2, col(C_WOOD_L))
        s.rect(px_ - 3, GY - 44, px_ + 3, GY - 39, col(C_WOOD))
        if i + 1 < len(posts):
            nx = posts[i + 1]
            for seg in range(8):
                t0, t1 = seg / 8, (seg + 1) / 8
                sag0 = math.sin(math.pi * t0) * 10
                sag1 = math.sin(math.pi * t1) * 10
                s.line(px_ + (nx - px_) * t0, GY - 34 + sag0, px_ + (nx - px_) * t1, GY - 34 + sag1, col('#a8895a'), 1)
                s.line(px_ + (nx - px_) * t0, GY - 22 + sag0 * 0.5, px_ + (nx - px_) * t1, GY - 22 + sag1 * 0.5, col('#8a6c44'), 1)
    # torn rope hanging mid-span
    s.line(11236, GY - 24, 11240, GY + 6, col('#a8895a'), 1)
    # banks trees
    back_treeline(s, (10700, 10940), density=0.8, tones=(0, 1, 2))
    back_treeline(s, (11540, 12000), density=0.55, tones=(0, 1, 2))
    fern_row(s, 10700, 10940, 5, GY + 14)
    fern_row(s, 11540, 12000, 8, GY + 14)


def paint_fortress_approach(s: Strip):
    ground_forest(s, road=True)
    r = s.rng
    # Cliffs rising toward the fortress (background wall on the right half).
    s.poly([(12800, GY), (12900, 230), (13080, 180), (13240, 150), (13300, 140), (13300, GY)], col(C_STONE_D))
    s.poly([(12900, 230), (13080, 180), (13240, 150), (13300, 140), (13300, 200), (13150, 210), (13000, 262)], col(C_STONE))
    s.line(12900, 230, 13080, 180, col(C_STONE_L), 2)
    s.line(13080, 180, 13240, 150, col(C_STONE_H), 2)
    # Fortress wall silhouette (background, top right).
    s.rect(13180, 96, 13300, 190, col(C_STONE))
    for i in range(5):
        s.rect(13184 + i * 24, 86, 13196 + i * 24, 98, col(C_STONE))
    s.rect(13180, 96, 13300, 100, col(C_STONE_L))
    s.rect(13240, 60, 13278, 112, col(C_STONE_D))
    s.poly([(13236, 60), (13259, 44), (13282, 60)], col(C_RED_D))
    s.poly([(13236, 60), (13259, 44), (13264, 60)], col(C_RED))
    s.rect(13259, 26, 13261, 46, col(C_WOOD_D))
    s.poly([(13261, 26), (13278, 31), (13261, 37)], col(C_RED_L))
    # Ruined keep arch in front (x 12400..13300), broken walls with window holes.
    # Wall blocks behind the path.
    s.rect(12500, GY - 150, 12540, GY, col(C_STONE_D))
    s.rect(12500, GY - 150, 12504, GY, col(C_STONE))
    s.poly([(12500, GY - 150), (12510, GY - 170), (12524, GY - 150)], col(C_STONE_D))
    # big broken arch
    for (ax0, ax1, ay) in ((12560, 12610, 160), (13140, 13190, 150)):
        s.rect(ax0, GY - ay, ax1, GY, col(C_STONE_D))
        s.rect(ax0, GY - ay, ax0 + 5, GY, col(C_STONE))
        s.rect(ax0, GY - ay, ax1, GY - ay + 6, col(C_STONE))
        s.rect(ax0 + 5, GY - ay + 6, ax0 + 9, GY, col(C_STONE_D))
    # arch span (broken)
    s.d.arc([s.lx(12580), GY - 210, s.lx(12680), GY - 110], 180, 300, fill=col(C_STONE_D), width=14)
    s.d.arc([s.lx(12580), GY - 214, s.lx(12680), GY - 114], 180, 290, fill=col(C_STONE), width=4)
    # stone rubble piles
    for rx in (12320, 12420, 12560, 13040, 13120, 13240):
        s.ellipse(rx, GY - 2, 20, 8, col(C_STONE_D))
        s.ellipse(rx - 4, GY - 5, 12, 6, col(C_STONE))
        s.rect(rx - 14, GY - 8, rx - 6, GY - 5, col(C_STONE_L))
        s.rect(rx + 4, GY - 4, rx + 14, GY - 2, col(C_STONE_L))
    # dead trees and dry bushes
    dead_tree(s, 12140, GY, 130)
    dead_tree(s, 12830, GY, 110)
    dead_tree(s, 13260, GY, 126)
    bush(s, 12260, GY, 26, 12)
    fern_row(s, 12000, 13300, 12, GY + 14)
    banner_pole(s, 12340, GY, 126, torn=True)
    banner_pole(s, 13020, GY, 120, torn=True)


def paint_bandit_captain(s: Strip):
    ground_stone(s)
    r = s.rng
    # Tall fortress wall across the section with the gate arch at 13660..13720.
    s.rect(13300, 40, 13680, GY, col(C_STONE_D))
    # stone blocks pattern
    y = 44
    row = 0
    while y < GY:
        s.rect(13300, y, 13680, y + 1, col('#11161d'))
        x = 13300 + (22 if row % 2 else 0)
        while x < 13680:
            s.rect(x, y, x + 1, y + 20, col('#11161d'))
            if r.random() < 0.25:
                s.rect(x + 3, y + 3, x + 21, y + 19, col('#232d3a'))
            x += 44
        y += 21
        row += 1
    # crenellations
    for i in range(10):
        cx = 13300 + i * 38
        if cx < 13670:
            s.rect(cx, 24, cx + 22, 42, col(C_STONE))
            s.rect(cx, 24, cx + 22, 28, col(C_STONE_L))
            s.rect(cx + 18, 28, cx + 22, 42, col(C_STONE_D))
    # wall torches
    for tx in (13420, 13560, 13630):
        s.rect(tx - 3, 170, tx + 3, 184, col(C_IRON_D))
        s.rect(tx - 5, 160, tx + 5, 172, col(C_FIRE))
        s.rect(tx - 3, 152, tx + 3, 164, col(C_FIRE_H))
        s.fire(tx, 174, 0.7, 'torch')
    # banners on the wall
    for bx in (13480, 13520):
        s.rect(bx - 16, 86, bx + 16, 154, col(C_RED))
        s.rect(bx - 16, 86, bx + 16, 89, col(C_GOLD))
        s.poly([(bx, 104), (bx + 8, 114), (bx, 124), (bx - 8, 114)], col(C_GOLD))
        s.poly([(bx, 109), (bx + 3, 114), (bx, 119), (bx - 3, 114)], col(C_RED_D))
        s.poly([(bx - 16, 154), (bx - 4, 154), (bx - 16, 164)], col(C_RED_D))
        s.poly([(bx + 4, 154), (bx + 16, 154), (bx + 16, 164)], col(C_RED_D))
    # the gate doors (wooden with iron bands) at 13650..13710 — the left half sits in this strip.
    gx0, gx1 = 13650, 13680
    s.rect(gx0, 96, gx1, GY, col(C_WOOD_D))
    for i in range(6):
        dx = gx0 + 4 + i * 6
        s.rect(dx, 98, dx + 4, GY, col(C_WOOD))
        s.rect(dx, 98, dx + 1, GY, col(C_WOOD_L))
    for by in (120, 190, 262):
        s.rect(gx0, by, gx1, by + 8, col(C_IRON_D))
        s.rect(gx0, by, gx1, by + 2, col(C_IRON_L))
        for rx in range(gx0 + 6, gx1, 10):
            s.rect(rx, by + 3, rx + 2, by + 5, col(C_IRON_H))
    # arch stones around the doors
    s.rect(13636, 84, 13682, 100, col(C_STONE_L))
    s.rect(13636, 84, 13682, 87, col(C_STONE_H))
    s.rect(13636, 100, 13648, GY, col(C_STONE_L))
    s.rect(13636, 100, 13640, GY, col(C_STONE_H))
    # steps up to the gate
    s.rect(13560, GY, 13680, GY + 4, col(C_STONE_L))
    s.rect(13560, GY, 13680, GY + 1, col(C_STONE_H))
    # braziers on the steps
    for bx in (13520, 13600):
        s.rect(bx - 8, GY - 44, bx + 8, GY - 36, col(C_IRON_D))
        s.rect(bx - 6, GY - 54, bx + 6, GY - 42, col(C_FIRE))
        s.rect(bx - 3, GY - 60, bx + 3, GY - 48, col(C_FIRE_H))
        s.rect(bx - 2, GY - 36, bx + 2, GY, col(C_IRON))
        s.fire(bx, GY - 42, 0.8, 'brazier')


def paint_rusk_hall(s: Strip):
    """Fortress hall: stone walls, pillars, banners, the treasure dais and the throne at 14260."""
    ground_stone(s)
    r = s.rng
    # Back wall.
    s.rect(13680, 20, 14720, GY, col('#141c26'))
    y = 24
    row = 0
    while y < GY:
        s.rect(13680, y, 14720, y + 1, col('#0d131a'))
        x = 13680 + (26 if row % 2 else 0)
        while x < 14720:
            s.rect(x, y, x + 1, y + 24, col('#0d131a'))
            if r.random() < 0.3:
                s.rect(x + 4, y + 4, x + 24, y + 22, col('#1c2632'))
            x += 52
        y += 25
        row += 1
    # Wall base band and top beam.
    s.rect(13680, GY - 26, 14720, GY, col('#1a2430'))
    s.rect(13680, GY - 26, 14720, GY - 23, col('#2a3846'))
    s.rect(13680, 20, 14720, 46, col('#0c1219'))
    s.rect(13680, 44, 14720, 50, col(C_WOOD_D))
    s.rect(13680, 44, 14720, 46, col(C_WOOD))
    # Pillars.
    pillars = [13760, 13960, 14480, 14640]
    for px_ in pillars:
        s.rect(px_ - 18, 50, px_ + 18, GY, col(C_STONE_D))
        s.rect(px_ - 18, 50, px_ - 10, GY, col(C_STONE))
        s.rect(px_ - 18, 50, px_ - 14, GY, col(C_STONE_L))
        s.rect(px_ + 10, 54, px_ + 18, GY, col('#11161d'))
        for fy in range(78, GY - 10, 22):
            s.rect(px_ - 21, fy, px_ + 21, fy + 5, col(C_STONE_L if (fy // 22) % 2 else C_STONE))
            s.rect(px_ - 21, fy, px_ - 14, fy + 2, col(C_STONE_H))
        s.rect(px_ - 23, GY - 14, px_ + 23, GY, col(C_STONE_L))
        s.rect(px_ - 23, GY - 14, px_ + 23, GY - 11, col(C_STONE_H))
    # Tall crimson banners with gold emblem between pillars.
    for bx in (13860, 14080, 14420, 14560):
        s.rect(bx - 22, 58, bx + 22, 182, col(C_RED))
        s.rect(bx - 22, 58, bx + 22, 61, col(C_GOLD))
        s.rect(bx - 22, 58, bx - 18, 182, col(C_RED_D))
        s.rect(bx + 18, 58, bx + 22, 182, col(C_RED_D))
        s.poly([(bx, 86), (bx + 14, 108), (bx, 130), (bx - 14, 108)], col(C_GOLD))
        s.poly([(bx, 96), (bx + 6, 108), (bx, 120), (bx - 6, 108)], col(C_RED_D))
        s.poly([(bx - 22, 182), (bx - 5, 182), (bx - 22, 198)], col(C_RED_D))
        s.poly([(bx + 5, 182), (bx + 22, 182), (bx + 22, 198)], col(C_RED_D))
    # Entrance arch at the left edge.
    s.rect(13680, 90, 13700, GY, col(C_STONE_L))
    s.rect(13680, 78, 13724, 96, col(C_STONE))
    s.rect(13680, 78, 13724, 82, col(C_STONE_H))
    # Iron bars of the closed gate (drawn at x 13680..13700).
    for by in range(100, GY, 16):
        s.rect(13684, by, 13686, by + 10, col(C_IRON_L))
    # Wall braziers.
    for bxx in (13730, 13940, 14420, 14630):
        s.rect(bxx - 10, 148, bxx + 10, 158, col(C_IRON_D))
        s.rect(bxx - 8, 136, bxx + 8, 150, col(C_FIRE))
        s.rect(bxx - 4, 128, bxx + 4, 142, col(C_FIRE_H))
        s.fire(bxx, 150, 0.9, 'brazier')
    # Treasure piles and weapon racks along the back.
    for tx in (13840, 13990, 14560, 14660):
        s.ellipse(tx, GY - 16, 26, 12, col('#2a2218'))
        s.ellipse(tx - 4, GY - 22, 18, 9, col(C_GOLD_D))
        for _ in range(14):
            gx = tx + r.uniform(-20, 20)
            gy = GY - 14 - r.uniform(0, 14)
            s.rect(gx, gy, gx + 3, gy + 2, col(C_GOLD if r.random() < 0.7 else C_GOLD_D))
        for _ in range(4):
            gx = tx + r.uniform(-18, 16)
            gy = GY - 20 - r.uniform(0, 8)
            s.rect(gx, gy, gx + 1, gy + 1, col('#fff2c0'))
        # sword sticking out
        s.line(tx + 8, GY - 22, tx + 20, GY - 54, col(C_IRON_H), 2)
        s.line(tx + 10, GY - 30, tx + 22, GY - 30, col(C_GOLD), 2)
    for wx in (14380, 14520):
        s.rect(wx - 26, GY - 70, wx + 26, GY - 64, col(C_WOOD_D))
        for i in range(4):
            sx = wx - 18 + i * 12
            s.line(sx, GY - 64, sx + 2, GY - 106, col(C_IRON_L), 2)
            s.line(sx - 3, GY - 68, sx + 6, GY - 68, col(C_GOLD_D), 2)
            s.line(sx + 2, GY - 106, sx + 4, GY - 116, col(C_IRON_H), 2)
    # The dais and the throne of stolen swords at 14260.
    dx = 14260
    s.rect(dx - 84, GY - 14, dx + 84, GY, col(C_STONE))
    s.rect(dx - 84, GY - 14, dx + 84, GY - 10, col(C_STONE_H))
    s.rect(dx - 70, GY - 24, dx + 70, GY - 14, col(C_STONE_L))
    s.rect(dx - 70, GY - 24, dx + 70, GY - 21, col(C_STONE_LL))
    s.rect(dx - 60, GY - 32, dx + 60, GY - 24, col(C_STONE))
    s.rect(dx - 60, GY - 32, dx + 60, GY - 29, col(C_STONE_H))
    # crimson carpet from the dais toward the left
    s.rect(13800, GY, dx - 60, GY + 12, col(C_RED_D))
    s.rect(13800, GY, dx - 60, GY + 2, col(C_RED))
    s.rect(13800, GY + 11, dx - 60, GY + 12, col(C_GOLD_D))
    # throne back (behind Rusk): tall backrest, swords, gold, cushion.
    top = GY - 32
    s.rect(dx - 34, top - 96, dx + 34, top, col(C_WOOD_D))
    s.rect(dx - 34, top - 96, dx - 26, top, col(C_WOOD))
    s.rect(dx + 26, top - 96, dx + 34, top, col(C_WOOD_D))
    for i in range(7):
        bx = dx - 30 + i * 10
        s.rect(bx, top - 92, bx + 4, top, col(C_WOOD if i % 2 else C_WOOD_L))
    # swords fanning out of the backrest
    for (ox, oy, tx, ty) in ((-34, -60, -58, -112), (-22, -86, -36, -134), (-6, -94, -8, -142), (12, -92, 18, -138), (26, -82, 46, -128), (36, -58, 62, -104)):
        s.line(dx + ox, top + oy, dx + tx, top + ty, col(C_IRON_D), 4)
        s.line(dx + ox, top + oy, dx + tx, top + ty, col(C_IRON_H), 2)
        s.line(dx + tx, top + ty, dx + tx + (tx - ox) * 0.25, top + ty + (ty - oy) * 0.25, col(C_IRON_H), 2)
        gx, gy = dx + ox + (tx - ox) * 0.22, top + oy + (ty - oy) * 0.22
        s.line(gx - 5, gy + 2, gx + 5, gy - 2, col(C_GOLD), 3)
    # cushion
    s.rect(dx - 42, top - 52, dx + 42, top, col(C_RED_D))
    s.rect(dx - 38, top - 56, dx + 38, top - 44, col(C_RED))
    s.rect(dx - 34, top - 56, dx + 34, top - 52, col(C_RED_L))
    for gf in (-30, -12, 6, 24):
        s.rect(dx + gf, top - 46, dx + gf + 5, top - 42, col(C_GOLD))
    # armrests
    for side in (-1, 1):
        ax0 = dx + side * 46
        s.rect(ax0 - 7, top - 40, ax0 + 7, top, col(C_WOOD_D))
        s.rect(ax0 - 7, top - 40, ax0 + 7, top - 34, col(C_GOLD))
        s.rect(ax0 - 9, top - 42, ax0 - 5, top, col(C_WOOD))
    # gold coins scattered on the dais
    for _ in range(18):
        gx = dx + r.uniform(-80, 80)
        gy = GY - r.uniform(2, 30)
        s.rect(gx, gy, gx + 3, gy + 2, col(C_GOLD if r.random() < 0.6 else C_GOLD_D))
    fern_row(s, 13680, 14720, 0, GY + 14)


PAINTERS = {
    'mission_intro': paint_mission_intro,
    'forest_trail': paint_forest_trail,
    'forest_paths': paint_forest_paths,
    'first_captive': paint_first_captive,
    'outer_camp': paint_outer_camp,
    'mixed_groups': paint_mixed_groups,
    'loot_cache': paint_loot_cache,
    'cave_hidden_path': paint_cave_hidden_path,
    'wooden_bridge': paint_wooden_bridge,
    'fortress_approach': paint_fortress_approach,
    'bandit_captain': paint_bandit_captain,
    'rusk_hall': paint_rusk_hall,
}


# ---------------------------------------------------------------------------
# Parallax tiles
# ---------------------------------------------------------------------------

def make_sky() -> Image.Image:
    r = random.Random(11)
    img = Image.new('RGBA', (640, 360))
    d = ImageDraw.Draw(img)
    bands = [(0, 70), (70, 120), (120, 180), (180, 240), (240, 300), (300, 360)]
    for i, (y0, y1) in enumerate(bands):
        base = col(SKY_BANDS[min(i, len(SKY_BANDS) - 1)])
        d.rectangle([0, y0, 640, y1], fill=base)
        # dissolve top 8 px of each band into the previous colour with a dither
        if i > 0:
            prev = col(SKY_BANDS[i - 1])
            for yy in range(y0, y0 + 8):
                for xx in range(640):
                    if (xx + yy) % 2 == 0 and ((xx * 7 + yy * 13) % 5) < (8 - (yy - y0)) * 0.5:
                        d.point((xx, yy), fill=prev)
    # Stars.
    for _ in range(150):
        x, y = r.randrange(0, 640), r.randrange(0, 190)
        b = r.random()
        c = (210, 226, 240, int(60 + 150 * b * (1 - y / 220)))
        d.point((x, y), fill=c)
        if b > 0.9:
            d.point((x + 1, y), fill=c)
            d.point((x, y + 1), fill=c)
    # Storm cloud banks (dithered, soft two-tone).
    for _ in range(34):
        cx = r.randrange(0, 640)
        cy = r.randrange(10, 150)
        w = r.randrange(50, 150)
        h = r.randrange(8, 22)
        for dx_ in range(-w // 2, w // 2):
            for dy_ in range(-h // 2, h // 2):
                t = 1 - ((dx_ / (w / 2)) ** 2 + (dy_ / (h / 2)) ** 2)
                if t > 0 and ((dx_ * 3 + dy_ * 5 + cx) % 7) < t * 6:
                    x = (cx + dx_) % 640
                    y = cy + dy_
                    if 0 <= y < 360:
                        base = img.getpixel((x, y))
                        d.point((x, y), fill=(min(255, base[0] + 14), min(255, base[1] + 18), min(255, base[2] + 24), 255))
        # lighter top rim
        for dx_ in range(-w // 2 + 6, w // 2 - 6, 3):
            x = (cx + dx_) % 640
            y = cy - h // 2
            if 0 <= y < 360:
                base = img.getpixel((x, y))
                d.point((x, y), fill=(min(255, base[0] + 28), min(255, base[1] + 34), min(255, base[2] + 42), 255))
    return img


def _wrap_paste(img, x, y, c):
    x %= img.width
    if 0 <= y < img.height:
        img.putpixel((x, y), c)


def make_far() -> Image.Image:
    """1024x360 tileable: far snowy mountain range + dark foothills."""
    W_ = 1024
    r = random.Random(23)
    img = Image.new('RGBA', (W_, 360), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Back peaks (light blue-grey with snow).
    peaks = [(60, 150, 1.0), (250, 205, 0.8), (430, 170, 0.95), (640, 120, 1.1), (820, 190, 0.85), (980, 160, 0.9)]
    for cx, ph, k in peaks:
        half = int(150 * k)
        base_y = 300
        for dx_ in range(-half, half + 1):
            t = 1 - abs(dx_) / half
            y = int(base_y - ph * k * t ** 1.15 - r.randrange(0, 3))
            for x in (cx + dx_,):
                for yy in range(y, base_y):
                    xx = x % W_
                    snow = yy < y + max(4, int(ph * 0.28 * t + 6))
                    # shade right slope darker
                    colr = (150, 170, 196, 255) if dx_ < 0 else (104, 126, 158, 255)
                    if snow:
                        colr = (226, 236, 246, 255) if dx_ < 0 else (176, 196, 222, 255)
                    # rock streaks on the shaded side
                    if not snow and dx_ > 0 and (abs(dx_) + yy) % 11 < 3:
                        colr = (78, 98, 130, 255)
                    d.point((xx, yy), fill=colr)
    # Foothills (dark blue-green).
    for layer, (colr, base_h, amp, seed) in enumerate((((16, 42, 50, 255), 44, 22, 5), ((11, 31, 38, 255), 26, 18, 9))):
        rr = random.Random(seed)
        y = 300
        for x in range(W_):
            h = base_h + amp * math.sin(x / 90.0 + layer * 2.0) + rr.randrange(-2, 3)
            for yy in range(int(300 - h), 360):
                d.point((x, yy), fill=colr)
    return img


def make_mid() -> Image.Image:
    """1024x360 tileable: mid-distance pine forest with a watchtower and ruins silhouette."""
    W_ = 1024
    r = random.Random(37)
    img = Image.new('RGBA', (W_, 360), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def pn(x, base_y, h, dark, lit):
        cx = x % W_
        half = h * 0.24
        for i in range(4):
            t = i / 4
            y0 = base_y - h + h * 0.8 * t
            hw = half * (0.35 + 0.95 * t)
            y1 = y0 + h * 0.25 + 3
            for dd in range(int(-hw), int(hw) + 1):
                top = y0 + (y1 - y0) * abs(dd) / max(1.0, hw)
                for yy in range(int(top), int(y1) + 1):
                    xx = (int(cx + dd)) % W_
                    d.point((xx, yy), fill=lit if dd < 0 else dark)
        for yy in range(int(base_y - h * 0.2), int(base_y)):
            for dd in (-2, -1, 0, 1, 2):
                if 0 <= yy < 360:
                    d.point(((cx + dd) % W_, yy), fill=(10, 16, 20, 255))

    x = 20
    while x < W_ + 60:
        h = r.randrange(96, 170)
        base_y = 318 + r.randrange(-6, 8)
        if r.random() < 0.5:
            pn(x, base_y, h, (13, 41, 40, 255), (22, 62, 54, 255))
        else:
            pn(x + 10, base_y, h * 1.15, (9, 32, 34, 255), (17, 52, 48, 255))
        x += r.randrange(26, 54)
    # distant watchtower silhouette (wraps via two copies)
    for ox in (180, 690):
        for (y0, y1, w) in ((190, 318, 4),):
            pass
        cx = ox
        for yy in range(210, 318):
            for dd in range(-10, 11):
                if abs(dd) > 8 or yy > 240:
                    d.point(((cx + dd) % W_, yy), fill=(10, 28, 32, 255))
        # roof
        for yy in range(188, 212):
            hw = (yy - 188) * 0.55 + 2
            for dd in range(-int(hw), int(hw) + 1):
                d.point(((cx + dd) % W_, yy), fill=(12, 34, 38, 255) if dd < 0 else (8, 22, 26, 255))
        # legs
        for side in (-1, 1):
            for yy in range(240, 320):
                for dd in (-2, -1, 0, 1, 2):
                    d.point(((cx + dd + side * (4 + (yy - 240) // 22)) % W_, yy), fill=(10, 24, 28, 255))
        # tiny red flag
        for yy in range(174, 186):
            for dd in range(0, 10):
                d.point(((cx + 1 + dd) % W_, yy), fill=(120, 30, 42, 255))
    # Ground mist strip at the base.
    for y in range(300, 322):
        for x_ in range(W_):
            if (x_ + y * 3) % 4 != 0 and r.random() < 0.5:
                base = img.getpixel((x_, y))
                if base[3] > 0:
                    d.point((x_, y), fill=(26, 50, 58, 255))
    return img


def make_fg() -> Image.Image:
    """640x360 tileable foreground: dark ferns and grass at the very bottom edge."""
    r = random.Random(51)
    img = Image.new('RGBA', (640, 360), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    dark = (4, 9, 12, 235)
    mid = (8, 16, 18, 235)
    x = -10
    while x < 660:
        # clump of blades
        n = r.randrange(3, 7)
        for _ in range(n):
            dx = r.randrange(-22, 23)
            bh = r.randrange(16, 52)
            lean = r.uniform(-14, 14)
            for yy in range(bh):
                t = yy / bh
                xx = int(x + dx + lean * t * t)
                w = 3 if t < 0.5 else 2
                for ww in range(w):
                    d.point(((xx + ww) % 640, 359 - yy), fill=dark)
                if yy % 5 == 0 and t > 0.3:
                    d.point(((xx + w) % 640, 359 - yy), fill=mid)
        if r.random() < 0.45:
            # fern frond
            fx = (x + r.randrange(-15, 15)) % 640
            for i in range(10):
                for side in (-1, 1):
                    lx_ = fx + side * i * 2
                    ly_ = 359 - 10 - i * 2
                    for k in range(4):
                        d.point(((lx_ + side * k) % 640, int(ly_ - k * 0.8)), fill=mid if k < 2 else dark)
        x += r.randrange(18, 44)
    for xx in range(640):
        for yy in range(352, 360):
            if (xx + yy) % 3 != 0:
                d.point((xx, yy), fill=dark)
    return img


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main():
    data = json.loads(ENC_PATH.read_text())
    enc = next(e for e in data['encounters'] if e.get('id') == 'm1_bandit_territory')
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    REVIEW_DIR.mkdir(parents=True, exist_ok=True)
    terrain = enc.get('terrain', {})
    solids = terrain.get('solids', [])
    platforms = terrain.get('platforms', [])
    stairs = terrain.get('stairs', [])

    # Remove old strips.
    for old in OUT_DIR.glob('m1_sec_*.png'):
        old.unlink()

    meta = {'layers': {'sky': 'm1_sky.png', 'far': 'm1_far.png', 'mid': 'm1_mid.png', 'fg': 'm1_fg.png'},
            'skyTile': 640, 'farTile': 1024, 'midTile': 1024, 'fgTile': 640,
            'parallax': {'sky': 0.06, 'far': 0.22, 'mid': 0.45, 'fg': 1.25},
            'sections': [], 'fires': [], 'gateX': enc['boss']['gateX'], 'throneX': enc['boss']['throneX'],
            'arenaX0': enc['boss']['arenaX0'], 'arenaX1': enc['boss']['arenaX1'],
            'carpetX0': 13800.0}

    strips = []
    for i, sec in enumerate(enc['sections']):
        sid = sec['id']
        s = Strip(sec['x0'], sec['x1'], 100 + i * 7)
        PAINTERS[sid](s)
        # Collision-matched objects (drawn after the section background).
        for st in stairs:
            if sec['x0'] - 1 <= st['x0'] and st['x1'] <= sec['x1'] + 1:
                draw_stairs(s, st, wooden=sid in ('outer_camp', 'cave_hidden_path'))
        for p in platforms:
            if sec['x0'] - 1 <= p['x0'] and p['x1'] <= sec['x1'] + 1:
                draw_platform(s, p)
        for sd in solids:
            if sec['x0'] - 1 <= sd['x0'] and sd['x1'] <= sec['x1'] + 1:
                draw_solid(s, sd)
        finish(s)
        fname = f'm1_sec_{i:02d}_{sid}.png'
        s.save(OUT_DIR / fname)
        strips.append((sid, s.img))
        for f in s.fires:
            meta['fires'].append({'x': round(sec['x0'] + f['x'], 1), 'y': f['y'], 'size': f['size'], 'kind': f['kind'], 'section': sid})
        meta['sections'].append({'id': sid, 'index': i, 'x0': sec['x0'], 'x1': sec['x1'], 'kind': sec['kind'], 'texture': 'res://assets/sprites/world/m1/' + fname})

    sky = make_sky()
    far = make_far()
    mid = make_mid()
    fg = make_fg()
    sky.save(OUT_DIR / 'm1_sky.png')
    far.save(OUT_DIR / 'm1_far.png')
    mid.save(OUT_DIR / 'm1_mid.png')
    fg.save(OUT_DIR / 'm1_fg.png')
    (OUT_DIR / 'm1_scene.json').write_text(json.dumps(meta, indent=2) + '\n')

    # Review sheet: all sections at 1/4 scale, stacked with labels; plus a 1x crop strip of interesting parts.
    scale = 4
    w_tot = max(640, max(im.width for _, im in strips) // scale)
    label_h = 12
    total_h = sum(int(H / scale) + label_h for _ in strips)
    rev = Image.new('RGBA', (w_tot, total_h), (18, 26, 40, 255))
    dr = ImageDraw.Draw(rev)
    y = 0
    for sid, im in strips:
        dr.text((4, y + 1), f'{sid}  ({im.width} px)', fill=(230, 216, 176, 255))
        y += label_h
        small = im.resize((max(1, im.width // scale), H // scale), Image.NEAREST)
        rev.paste(small, (0, y), small)
        y += H // scale
    rev.save(REVIEW_DIR / 'mission1_overview.png')
    print('strips:', [(sid, im.size) for sid, im in strips])
    print('fires:', len(meta['fires']))
    print('review:', REVIEW_DIR / 'mission1_overview.png', rev.size)


if __name__ == '__main__':
    main()
