"""Yes, Your Grace! - main menu scene generator (pixel art, 640 x 360 logical).

Writes the static pixel-art pieces of the animated main menu backdrop:
  client/assets/sprites/ui/menu_sky.png        storm sky gradient (drawn first)
  client/assets/sprites/ui/menu_backdrop.png   mountains, village, castle, hill, lake, bank
                                               (transparent sky; drawn over the clouds)
  client/assets/sprites/ui/menu_clouds.png     tileable storm-cloud strip (scrolled in game)
  client/assets/sprites/ui/menu_logo.png       pixel title logo "Yes, Your Grace!"
  client/assets/sprites/ui/menu_scene.json     anchors for the runtime animation
                                               (flags, lit windows, hero line-up, water band)
  docs/art/menu_scene_review.png               2x review image of the composed scene

The runtime (client/src/ui/menu_castle_backdrop.gd) draws sky -> drifting clouds
-> scene -> rain, water shimmer, waving flags, flickering windows, lightning,
shade and then the hero sprites. Rebuild with:
  python art_src/ui/menu_scene.py
"""
from __future__ import annotations

import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / 'client' / 'assets' / 'sprites' / 'ui'
REVIEW = ROOT / 'docs' / 'art' / 'menu_scene_review.png'
FONT_ALICE = Path(__file__).resolve().parent / 'fonts' / 'Alice-Regular.ttf'

W, H = 640, 360
SHORE_Y = 250          # far shore / water line
BANK_Y = 314           # foreground bank top (right side)

# --------------------------------------------------------------------------
# Palette
# --------------------------------------------------------------------------
SKY = [(0, '#1b2540'), (34, '#233150'), (70, '#2d3f61'), (104, '#3a4f74'),
       (138, '#4b6187'), (166, '#607799'), (192, '#7a8da9'), (216, '#95a3b6'),
       (236, '#adb6c0'), (250, '#b8bcc0')]
CLOUD_DARK = (34, 46, 68)
CLOUD_MID = (52, 68, 96)
CLOUD_LIGHT = (78, 98, 130)
CLOUD_TOP = (104, 126, 156)
MTN_FAR = (86, 105, 140)
MTN_FAR_LIT = (104, 124, 158)
MTN_FAR_DARK = (68, 86, 120)
SNOW = (214, 224, 238)
SNOW_SHADE = (156, 172, 198)
HILL_FAR = (47, 64, 88)
HILL_FAR_LIT = (62, 82, 108)
BRICK = (137, 60, 55)
BRICK_LIT = (166, 78, 68)
BRICK_HI = (190, 100, 84)
BRICK_DARK = (107, 44, 44)
BRICK_DEEP = (78, 31, 34)
MORTAR = (92, 38, 38)
STONE = (214, 197, 164)
STONE_MID = (180, 160, 128)
STONE_DARK = (136, 116, 92)
ROOF = (168, 60, 53)
ROOF_LIT = (198, 82, 66)
ROOF_HI = (224, 112, 88)
ROOF_DARK = (126, 42, 42)
ROOF_DEEP = (92, 30, 34)
CREAM = (232, 222, 198)
CREAM_SHADE = (190, 176, 150)
CREST = (44, 74, 48)
WINDOW = (26, 18, 30)
WINDOW_LIT = (255, 208, 122)
WINDOW_WARM = (236, 158, 74)
GRASS = (44, 74, 56)
GRASS_LIT = (68, 102, 72)
GRASS_DARK = (30, 54, 44)
PINE_A = (24, 44, 46)
PINE_B = (34, 62, 58)
PINE_C = (52, 88, 76)
ROCK = (58, 70, 94)
ROCK_LIT = (84, 98, 124)
ROCK_DARK = (38, 47, 68)
WOOD = (86, 58, 42)
WOOD_DARK = (54, 36, 28)
WOOD_LIT = (122, 84, 58)
IRON = (34, 30, 36)


def rgba(c, a=255):
    if isinstance(c, str):
        c = c.lstrip('#')
        return (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16), a)
    if len(c) == 3:
        return (c[0], c[1], c[2], a)
    return c


class Scene:
    def __init__(self):
        self.img = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)
        self.rng = random.Random(20261222)
        self.flags = []
        self.windows = []
        self.oy = 0

    # ---- primitives -------------------------------------------------------
    def rect(self, x0, y0, x1, y1, col, a=255):
        x0, y0, x1, y1 = int(x0), int(y0) + self.oy, int(x1), int(y1) + self.oy
        x0, y0 = max(0, x0), max(0, y0)
        x1, y1 = min(W, x1), min(H, y1)
        if x1 <= x0 or y1 <= y0:
            return
        c = rgba(col)
        if a >= 255:
            self.d.rectangle((x0, y0, x1 - 1, y1 - 1), fill=(c[0], c[1], c[2], 255))
            return
        region = np.array(self.img.crop((x0, y0, x1, y1))).astype(np.float32)
        af = max(0.0, min(1.0, a / 255.0))
        for k in range(3):
            region[:, :, k] = region[:, :, k] * (1.0 - af) + c[k] * af
        region[:, :, 3] = 255.0
        self.img.paste(Image.fromarray(region.astype(np.uint8), 'RGBA'), (x0, y0))

    def px(self, x, y, col, a=255):
        y = int(y) + self.oy
        if 0 <= x < W and 0 <= y < H:
            self.img.putpixel((int(x), int(y)), rgba(col, a))

    def poly(self, pts, col, a=255):
        self.d.polygon([(int(x), int(y) + self.oy) for x, y in pts], fill=rgba(col, a))

    def line(self, x0, y0, x1, y1, col, a=255):
        self.d.line((int(x0), int(y0) + self.oy, int(x1), int(y1) + self.oy), fill=rgba(col, a))

    # ---- mountains --------------------------------------------------------
    def draw_mountains(self):
        # far range
        ridge = [(0, 206), (14, 190), (30, 172), (44, 152), (58, 168), (72, 146), (86, 128),
                 (100, 150), (114, 164), (130, 150), (150, 168), (168, 158), (186, 170),
                 (206, 156), (226, 172), (246, 166), (266, 180), (286, 176), (308, 190),
                 (330, 196), (352, 206), (372, 218), (372, SHORE_Y), (0, SHORE_Y)]
        self.poly(ridge, MTN_FAR)
        # lit faces (left-facing slopes) and shade (right-facing slopes)
        peaks = [(44, 152, 16), (86, 128, 22), (130, 150, 14), (206, 156, 16), (286, 176, 12)]
        for px_, py_, size in peaks:
            # snow cap
            self.poly([(px_, py_ - 2), (px_ - size * 0.62, py_ + size * 0.62), (px_ - size * 0.2, py_ + size * 0.42),
                       (px_ + size * 0.1, py_ + size * 0.66), (px_ + size * 0.62, py_ + size * 0.62)], SNOW)
            self.poly([(px_, py_ - 2), (px_ + size * 0.62, py_ + size * 0.62), (px_ + size * 0.2, py_ + size * 0.5),
                       (px_ + size * 0.08, py_ + size * 0.7)], SNOW_SHADE)
            # lit left slope
            self.poly([(px_, py_ + 2), (px_ - size * 0.9, py_ + size * 1.5), (px_ - size * 0.3, py_ + size * 1.15)], MTN_FAR_LIT)
            # dark right slope
            self.poly([(px_, py_ + 2), (px_ + size * 0.95, py_ + size * 1.7), (px_ + size * 0.25, py_ + size * 1.2)], MTN_FAR_DARK)
        # ridge pixel noise: small vertical rock ticks
        rng = random.Random(11)
        for _ in range(90):
            x = rng.randrange(0, 330)
            y = rng.randrange(170, 240)
            if self.img.getpixel((x, y))[:3] in (MTN_FAR, MTN_FAR_LIT, MTN_FAR_DARK):
                col = MTN_FAR_DARK if rng.random() < 0.5 else MTN_FAR_LIT
                self.px(x, y, col)
                if rng.random() < 0.4:
                    self.px(x, y + 1, col)
        # haze band at the foot of the mountains
        for y in range(210, 250):
            a = int(max(0, (y - 210)) * 1.5)
            self.rect(0, y, 340, y + 1, (150, 163, 184), min(a, 76))

    # ---- far hills, village, pines ---------------------------------------
    def pine(self, cx, base_y, height, col_a=PINE_A, col_b=PINE_B, col_c=PINE_C):
        # stacked triangular tiers
        tiers = max(3, height // 7)
        for i in range(tiers):
            t0 = i / tiers
            t1 = (i + 1) / tiers
            y_top = base_y - height + height * t0 * 0.86
            y_bot = base_y - height + height * t1 * 0.86 + 2
            half = max(1.5, (1.0 + i * 1.6) * height / 22.0)
            self.poly([(cx, y_top), (cx - half, y_bot), (cx + half, y_bot)], col_a)
            self.poly([(cx, y_top), (cx - half, y_bot), (cx - half * 0.15, y_bot)], col_b)
            if i % 2 == 1:
                self.poly([(cx - half * 0.8, y_bot - 2), (cx - half * 0.3, y_bot - 2), (cx - half * 0.55, y_bot)], col_c)
        self.rect(cx - 1, base_y - 3, cx + 2, base_y + 1, WOOD_DARK)

    def cottage(self, x, base_y, w, wall_h, roof_h, roofcol=ROOF, wallcol=WOOD, lit=True):
        self.rect(x, base_y - wall_h, x + w, base_y, wallcol)
        self.rect(x, base_y - wall_h, x + w, base_y - wall_h + 2, WOOD_LIT)
        # timber frame
        for tx in range(x + 2, x + w - 1, 7):
            self.rect(tx, base_y - wall_h + 2, tx + 1, base_y, WOOD_DARK)
        self.rect(x, base_y - 2, x + w, base_y, WOOD_DARK)
        # roof: trapezoid
        self.poly([(x - 3, base_y - wall_h), (x + 4, base_y - wall_h - roof_h), (x + w - 4, base_y - wall_h - roof_h),
                   (x + w + 3, base_y - wall_h)], roofcol)
        self.poly([(x - 3, base_y - wall_h), (x + 4, base_y - wall_h - roof_h), (x + w * 0.42, base_y - wall_h - roof_h),
                   (x + w * 0.2, base_y - wall_h)], ROOF_DARK)
        self.rect(x + 4, base_y - wall_h - roof_h, x + w - 4, base_y - wall_h - roof_h + 1, ROOF_HI)
        self.rect(x - 3, base_y - wall_h, x + w + 3, base_y - wall_h + 1, ROOF_DEEP)
        # chimney + smock
        cx = x + int(w * 0.68)
        self.rect(cx, base_y - wall_h - roof_h - 5, cx + 5, base_y - wall_h - roof_h + 2, BRICK_DARK)
        self.rect(cx - 1, base_y - wall_h - roof_h - 6, cx + 6, base_y - wall_h - roof_h - 5, ROCK)
        # window + door
        if lit:
            self.rect(x + 5, base_y - wall_h + 5, x + 9, base_y - wall_h + 9, WINDOW_WARM)
            self.rect(x + 6, base_y - wall_h + 6, x + 8, base_y - wall_h + 8, WINDOW_LIT)
        self.rect(x + w - 10, base_y - 7, x + w - 6, base_y, WOOD_DARK)

    def draw_village(self):
        # far hill behind the village
        pts = [(0, 224), (30, 214), (70, 220), (110, 212), (150, 220), (190, 214), (228, 222),
               (262, 230), (300, 238), (340, 244), (340, SHORE_Y), (0, SHORE_Y)]
        self.poly(pts, HILL_FAR)
        self.poly([(0, 224), (30, 214), (70, 220), (110, 212), (150, 220), (190, 214), (228, 222),
                   (262, 230), (300, 238), (340, 244), (340, 247), (262, 232), (228, 224), (190, 216),
                   (150, 222), (110, 214), (70, 222), (30, 216), (0, 226)], HILL_FAR_LIT)
        # tree line on the hill
        rng = random.Random(5)
        for x in range(4, 330, 9):
            if rng.random() < 0.72:
                h = rng.randrange(12, 24)
                self.pine(x + rng.randrange(-3, 4), 248 - int((330 - x) * 0.0), h - 8)
        # ground strip (far shore grass) from x 0..640 behind the water
        self.rect(0, 236, W, SHORE_Y, GRASS_DARK)
        self.rect(0, 236, W, 241, GRASS)
        # ragged top edge of the grass
        for x in range(W):
            dy = int(2 * math.sin(x * 0.11) + 1.5 * math.sin(x * 0.27 + 1.0))
            self.rect(x, 234 + dy, x + 1, 242, GRASS if dy < 1 else GRASS_LIT)
        # cottages
        self.cottage(22, 240, 30, 13, 9)
        self.cottage(66, 241, 24, 11, 8)
        self.cottage(104, 240, 28, 12, 9)
        self.cottage(146, 241, 20, 10, 7)
        # fences
        for fx in range(142, 168, 4):
            self.rect(fx, 233, fx + 1, 241, WOOD_LIT)
        self.rect(142, 235, 168, 236, WOOD)
        # pines around the village
        for (x, b, h) in [(10, 242, 26), (54, 242, 22), (94, 243, 24), (128, 242, 20), (172, 242, 30),
                          (186, 243, 24), (204, 244, 30), (220, 245, 26), (238, 247, 34), (252, 248, 28),
                          (270, 249, 32), (286, 250, 26), (300, 251, 22), (312, 252, 28)]:
            self.pine(x, b, h)
        # small dock reaching into the water (left shore)
        self.rect(210, 247, 236, 250, WOOD)
        self.rect(210, 247, 236, 248, WOOD_LIT)
        for px_ in range(212, 236, 6):
            self.rect(px_, 250, px_ + 1, 257, WOOD_DARK)
        self.rect(232, 248, 236, 250, WOOD_DARK)

    # ---- castle -----------------------------------------------------------
    def bricks(self, x0, y0, x1, y1, base=BRICK, lit=BRICK_LIT, dark=BRICK_DARK, mortar=MORTAR, bw=8, bh=4, seed=1):
        rng = random.Random(seed)
        self.rect(x0, y0, x1, y1, base)
        row = 0
        y = y0
        while y < y1:
            off = (bw // 2) if row % 2 else 0
            # mortar line at the bottom of the row
            if y + bh - 1 < y1:
                for x in range(x0, x1):
                    if (x - x0 + off) % bw == 0 or rng.random() < 0.0:
                        self.px(x, y + bh - 1, mortar)
                    if (x - x0 + off) % bw == 0:
                        for yy in range(y, min(y + bh - 1, y1)):
                            self.px(x, yy, mortar)
            # brick colour variety
            x = x0 - off
            while x < x1:
                bx0 = max(x0, x)
                bx1 = min(x1, x + bw - 1)
                roll = rng.random()
                if 0 < bx1 - bx0 and roll < 0.22:
                    self.rect(bx0, y, bx1, min(y + bh - 1, y1), lit)
                elif 0 < bx1 - bx0 and roll > 0.86:
                    self.rect(bx0, y, bx1, min(y + bh - 1, y1), dark)
                x += bw
            y += bh
            row += 1
        # top light band (rain-wet edge)
        self.rect(x0, y0, x1, y0 + 1, BRICK_HI, 140)

    def cone_roof(self, cx, base_y, half_w, height, seed=3, eave=True):
        rng = random.Random(seed)
        for r in range(height):
            t = (r + 1) / height
            hw = max(1.0, half_w * t)
            y = base_y - height + r
            x0 = int(round(cx - hw))
            x1 = int(round(cx + hw))
            col = ROOF
            if r % 3 == 0:
                col = ROOF_DARK
            self.rect(x0, y, x1, y + 1, col)
            # lit left flank
            lw = max(1, int((x1 - x0) * 0.26))
            self.rect(x0, y, x0 + lw, y + 1, ROOF_LIT if r % 3 != 0 else ROOF)
            # dark right flank
            rw = max(1, int((x1 - x0) * 0.22))
            self.rect(x1 - rw, y, x1, y + 1, ROOF_DARK if r % 3 != 0 else ROOF_DEEP)
            # tile seams every 4 px
            if r % 3 == 2:
                for x in range(x0 + 2, x1 - 1, 4):
                    self.px(x, y, ROOF_DEEP)
                    self.px(x, y - 1, ROOF_HI if (x + r) % 8 == 0 else ROOF)
        # finial
        self.rect(cx - 1, base_y - height - 2, cx + 2, base_y - height + 1, ROOF_DEEP)
        if eave:
            self.rect(cx - half_w - 2, base_y - 1, cx + half_w + 2, base_y + 1, ROOF_DEEP)
            self.rect(cx - half_w - 2, base_y - 1, cx + half_w + 2, base_y, BRICK_HI)

    def gable_roof(self, x0, x1, ridge_y, eave_y, seed=4, inset=4):
        rng = random.Random(seed)
        h = eave_y - ridge_y
        for y in range(ridge_y, eave_y):
            t = (y - ridge_y) / max(1, h)
            lx = int(x0 + inset - inset * t)
            rx = int(x1 - inset + inset * t)
            col = ROOF if (y - ridge_y) % 3 else ROOF_DARK
            self.rect(lx, y, rx, y + 1, col)
            lw = max(1, int((rx - lx) * 0.18))
            self.rect(lx, y, lx + lw, y + 1, ROOF_LIT if (y - ridge_y) % 3 else ROOF)
            if (y - ridge_y) % 3 == 2:
                for x in range(lx + 3, rx - 1, 5):
                    self.px(x, y, ROOF_DEEP)
                    self.px(x, y - 1, ROOF_HI if (x + y) % 9 == 0 else ROOF)
        self.rect(x0 + inset, ridge_y, x1 - inset, ridge_y + 1, ROOF_HI)
        self.rect(x0 - 2, eave_y - 1, x1 + 2, eave_y + 1, ROOF_DEEP)
        self.rect(x0 - 2, eave_y - 1, x1 + 2, eave_y, ROOF_LIT)

    def crenel_wall(self, x0, x1, top_y, base_y, seed=1, merlon=5, gap=4, mh=4, base=BRICK, lit=BRICK_LIT, dark=BRICK_DARK):
        self.bricks(x0, top_y, x1, base_y, base, lit, dark, seed=seed)
        x = x0
        while x < x1:
            mx1 = min(x + merlon, x1)
            self.bricks(x, top_y - mh, mx1, top_y, base, lit, dark, seed=seed + x)
            self.rect(x, top_y - mh, mx1, top_y - mh + 1, BRICK_HI)
            self.rect(mx1 - 1, top_y - mh, mx1, top_y, BRICK_DARK)
            x += merlon + gap
        # shadow line under the parapet
        self.rect(x0, top_y, x1, top_y + 1, BRICK_DEEP, 110)

    def window_arch(self, x, y, w, h, lit=False, frame=BRICK_HI, record=True, register=True):
        # dark arched window: 1 px narrower at the top
        self.rect(x - 1, y - 1, x + w + 1, y + h + 1, frame, 170)
        self.rect(x, y, x + w, y + h, WINDOW)
        self.rect(x + 1, y - 1, x + w - 1, y, WINDOW)
        self.rect(x, y + h, x + w + 1, y + h + 1, frame, 220)
        # The warm light (lit flag) is drawn and flickered at runtime from the
        # anchors in menu_scene.json; the baked socket stays dark.
        if register and record:
            self.windows.append([x, y + self.oy, w, h, 1 if lit else 0])

    def banner(self, x, y, w, h, rod=True):
        # cream hanging banner with a swallow-tail bottom and a green crest
        self.rect(x, y, x + w, y + h - 3, CREAM)
        self.rect(x, y, x + 2, y + h - 3, CREAM_SHADE)
        self.rect(x + w - 1, y, x + w, y + h - 3, CREAM_SHADE)
        mid = x + w // 2
        for i in range(4):
            for k in range(int(i) + 1):
                self.rect(mid - (int(i) + 1) + k, y + h - 3 + i, mid + 1 + (int(i) + 1) - k - 1, y + h - 2 + i, CREAM)
        # crest: small pixel dragon / knot
        cx = x + w // 2 - 2
        cy = y + int(h * 0.34)
        crest = ['.XX.X.', 'XXXXXX', 'XX.XXX', '.XXXXX', 'XX.XX.', 'X.XX.X']
        for r, row in enumerate(crest):
            for c, ch in enumerate(row):
                if ch == 'X' and cx + c < x + w - 1:
                    self.px(cx + c, cy + r, CREST)
        # fold shading
        for fx in range(x + 3, x + w - 1, 4):
            self.rect(fx, y + 1, fx + 1, y + h - 4, CREAM_SHADE, 120)
        if rod:
            self.rect(x - 2, y - 2, x + w + 2, y, WOOD_DARK)
            self.rect(x - 2, y - 2, x + w + 2, y - 1, WOOD_LIT)

    def tower(self, x0, x1, top_y, base_y, band_h=0, seed=1, merlons=False):
        if band_h > 0:
            self.bricks(x0, top_y, x1, top_y + band_h, STONE, CREAM, STONE_DARK, STONE_MID, bw=8, bh=4, seed=seed)
            self.rect(x0, top_y, x1, top_y + 1, CREAM)
            self.bricks(x0, top_y + band_h, x1, base_y, seed=seed + 7)
            # stone ledge between the cream band and the brick body
            self.rect(x0 - 1, top_y + band_h - 1, x1 + 1, top_y + band_h + 1, STONE_DARK)
            self.rect(x0 - 1, top_y + band_h - 1, x1 + 1, top_y + band_h, STONE)
        else:
            self.bricks(x0, top_y, x1, base_y, seed=seed)
        # shaded right edge and lit left edge
        self.rect(x1 - 3, top_y + 1, x1, base_y, BRICK_DEEP, 70)
        self.rect(x0, top_y + 1, x0 + 1, base_y, BRICK_HI, 70)
        if merlons:
            x = x0
            while x < x1:
                mx1 = min(x + 5, x1)
                self.bricks(x, top_y - 4, mx1, top_y, seed=seed + x)
                self.rect(x, top_y - 4, mx1, top_y - 3, BRICK_HI)
                x += 9

    def flag_anchor(self, x, y, w=15, h=8, style='crimson'):
        # pole + flag anchor (the flag cloth itself is drawn and waved at runtime)
        self.rect(x, y - 3, x + 1, y + h + 4, WOOD_DARK)
        self.px(x, y - 4, CREAM)
        self.flags.append({'x': x, 'y': y + self.oy, 'w': w, 'h': h, 'style': style})

    def draw_castle(self):
        self.oy = -22
        # --- shadowed back mass / distant roofline behind the keep ----------
        # 1. tall spire tower (left of the keep)
        self.tower(452, 482, 88, 196, band_h=24, seed=31)
        self.window_arch(464, 96, 5, 9, lit=True)
        self.cone_roof(467, 88, 20, 40, seed=32)
        self.flag_anchor(466, 44)
        # 2. small turret beside the spire
        self.tower(482, 500, 118, 190, band_h=16, seed=33)
        self.window_arch(489, 124, 4, 7, lit=False)
        self.cone_roof(491, 118, 13, 22, seed=34, eave=False)
        # 3. big keep hall (gable roof): the lit hall body ends at the gatehouse
        # top; below it a shaded back wall runs on to the right great tower,
        # behind the curtain wall, so no sky shows under or beside the hall
        self.bricks(500, 124, 592, 172, seed=35)
        self.rect(500, 124, 592, 125, BRICK_HI, 120)
        self.gable_roof(498, 594, 96, 124, seed=36, inset=10)
        self.rect(500, 124, 504, 172, STONE_MID)
        self.rect(588, 124, 592, 172, STONE_DARK)
        self.bricks(500, 172, 592, 190, seed=48)
        self.rect(500, 172, 592, 190, (24, 10, 16), 120)
        for wx in (514, 532, 550, 562):
            self.window_arch(wx, 138, 5, 10, lit=(wx in (532, 562)))
        self.flag_anchor(540, 88)
        # 4. right great tower
        self.tower(592, 634, 116, 214, band_h=30, seed=37)
        for wx in (600, 612, 622):
            self.window_arch(wx, 126, 4, 8, lit=(wx == 612))
        self.window_arch(606, 160, 5, 10, lit=True)
        self.window_arch(620, 160, 5, 10, lit=False)
        self.cone_roof(613, 116, 25, 44, seed=38)
        self.flag_anchor(613, 66)
        # 5. hall left of the spire with red roof
        self.bricks(400, 138, 452, 196, seed=41)
        self.gable_roof(396, 456, 116, 140, seed=42, inset=8)
        self.window_arch(410, 152, 5, 10, lit=True)
        self.window_arch(426, 152, 5, 10, lit=False)
        self.window_arch(438, 152, 5, 10, lit=True)

        # --- front layer: left tower, curtain walls, gatehouse ---------------
        # left round tower (short, cream band + conical roof)
        self.tower(336, 376, 152, 246, band_h=26, seed=51)
        self.window_arch(350, 160, 5, 9, lit=False)
        self.window_arch(362, 160, 5, 9, lit=True)
        self.window_arch(356, 196, 5, 10, lit=True)
        self.cone_roof(356, 152, 24, 42, seed=52)
        self.flag_anchor(356, 108)
        # curtain wall A (left of the gatehouse)
        self.crenel_wall(374, 456, 190, 248, seed=53)
        self.window_arch(388, 206, 4, 8, lit=False)
        self.window_arch(418, 206, 4, 8, lit=True)
        self.banner(398, 194, 11, 30)
        self.window_arch(438, 206, 4, 8, lit=False)
        # gatehouse block
        self.crenel_wall(456, 518, 172, 250, seed=54, merlon=6, gap=4)
        self.window_arch(466, 182, 5, 10, lit=True)
        self.window_arch(502, 182, 5, 10, lit=False)
        # gate arch with stone surround
        gx0, gx1 = 470, 504
        self.rect(gx0 - 4, 200, gx1 + 4, 244, BRICK_DARK)
        self.rect(gx0 - 3, 197, gx1 + 3, 244, BRICK_HI)
        self.rect(gx0 - 1, 194, gx1 + 1, 244, STONE_DARK)
        self.rect(gx0, 195, gx1, 244, STONE_MID)
        # opening
        self.rect(gx0 + 2, 202, gx1 - 2, 244, (20, 13, 18))
        self.rect(gx0 + 4, 199, gx1 - 4, 203, (20, 13, 18))
        self.rect(gx0 + 8, 197, gx1 - 8, 200, (20, 13, 18))
        # wooden door leaves
        self.rect(gx0 + 5, 201, gx1 - 5, 244, WOOD)
        self.rect(gx0 + 12, 198, gx1 - 12, 202, WOOD)
        for px_ in range(gx0 + 5, gx1 - 4, 4):
            self.rect(px_, 201, px_ + 1, 244, WOOD_DARK)
        for py_ in (208, 226):
            self.rect(gx0 + 5, py_, gx1 - 5, py_ + 1, IRON)
            for px_ in range(gx0 + 6, gx1 - 5, 6):
                self.px(px_, py_, ROCK_LIT)
        self.rect(gx0 + 5, 201, gx1 - 5, 202, WOOD_DARK)
        # portcullis bars in the top of the arch
        for px_ in range(gx0 + 8, gx1 - 7, 5):
            self.rect(px_, 196, px_ + 1, 206, IRON)
        self.rect(gx0 + 4, 205, gx1 - 4, 206, IRON)
        # banners flanking the gate
        self.banner(432, 196, 11, 30)
        self.banner(522, 186, 11, 30)
        # curtain wall B (right of the gatehouse)
        self.crenel_wall(518, 594, 184, 242, seed=55)
        self.window_arch(538, 200, 4, 8, lit=False)
        self.window_arch(556, 200, 4, 8, lit=True)
        self.window_arch(576, 200, 4, 8, lit=False)
        self.banner(548, 190, 10, 26)
        # far right wall piece
        self.crenel_wall(592, 640, 180, 232, seed=56)
        self.oy = 0

    def draw_hill(self):
        # foreground hill under the castle: grass top + rock face down to the shore
        top = [(296, 250), (320, 241), (346, 232), (386, 224), (440, 220), (480, 217), (520, 213), (560, 207), (594, 198), (640, 196)]
        poly = top + [(640, SHORE_Y), (296, SHORE_Y)]
        self.poly(poly, ROCK_DARK)
        # rock body: cooler rock with a lit band under the grass edge and dark strata
        def top_at(x):
            for (ax, ay), (bx, by) in zip(top, top[1:]):
                if ax <= x <= bx:
                    return ay + (by - ay) * (x - ax) / max(1, bx - ax)
            return 250
        quad_lit = [(x, top_at(x) + 3) for x in range(296, 641, 8)] + [(x, top_at(x) + 9) for x in range(640, 295, -8)]
        self.poly(quad_lit, ROCK)
        rng = random.Random(21)
        for _ in range(240):
            x = rng.randrange(306, 636)
            ty = int(top_at(x))
            if ty + 7 >= SHORE_Y - 1:
                continue
            y = rng.randrange(ty + 6, SHORE_Y - 1)
            if y <= ty + 2:
                continue
            w = rng.choice([3, 4, 5, 6, 8])
            roll = rng.random()
            if roll < 0.42:
                self.rect(x, y, x + w, y + 2, ROCK_DARK)
            elif roll < 0.72:
                self.rect(x, y, x + w, y + 1, ROCK_LIT)
            else:
                self.rect(x, y, x + w, y + 2, (48, 60, 84))
        # long horizontal strata cracks
        for k in range(18):
            x = rng.randrange(306, 610)
            ty = int(top_at(x))
            if ty + 9 >= SHORE_Y - 2:
                continue
            y = rng.randrange(ty + 8, SHORE_Y - 2)
            ln = rng.randrange(10, 34)
            if y > ty + 6:
                self.rect(x, y, min(640, x + ln), y + 1, (30, 40, 60), 170)
        # grass top over the hill edge
        for x in range(296, 640):
            ty = top_at(x)
            tuft = 1 + int(1.2 * math.sin(x * 0.41) + 1.0 * math.sin(x * 0.17 + 1.3))
            self.rect(x, ty - tuft, x + 1, ty + 4, GRASS_DARK)
            self.rect(x, ty - tuft, x + 1, ty - tuft + 2, GRASS if (x // 3) % 2 == 0 else GRASS_LIT)
            # shadow under the grass
            self.rect(x, ty + 4, x + 1, ty + 6, (16, 24, 38), 190)
        # bushes and tree clumps on the hill (in front of the walls' base)
        rng = random.Random(33)
        for _ in range(70):
            x = rng.randrange(300, 640)
            ty = top_at(x)
            r = rng.randrange(4, 10)
            base_y = ty + rng.randrange(-2, 5)
            self.poly([(x - r, base_y), (x - r * 0.6, base_y - r * 0.8), (x, base_y - r), (x + r * 0.6, base_y - r * 0.8),
                       (x + r, base_y)], PINE_A)
            self.poly([(x - r * 0.7, base_y - 1), (x - r * 0.3, base_y - r * 0.7), (x + r * 0.1, base_y - r * 0.9),
                       (x + r * 0.3, base_y - 1)], PINE_B)
            if rng.random() < 0.5:
                self.rect(x - r * 0.4, base_y - r * 0.7, x - r * 0.1, base_y - r * 0.5, PINE_C)
        # a few pines on the left slope
        for (x, b, h) in [(306, 252, 30), (318, 247, 26), (330, 243, 22), (286, 253, 24)]:
            self.pine(x, b, h)
        # rocks at the water line in front of the hill
        rng = random.Random(44)
        for _ in range(16):
            x = rng.randrange(370, 636)
            w = rng.randrange(6, 16)
            h = rng.randrange(3, 7)
            self.poly([(x, SHORE_Y + 2), (x + 2, SHORE_Y + 2 - h), (x + w - 2, SHORE_Y + 2 - h), (x + w, SHORE_Y + 2)], ROCK)
            self.rect(x + 2, SHORE_Y + 2 - h, x + w - 3, SHORE_Y + 3 - h, ROCK_LIT)
            self.rect(x, SHORE_Y + 1, x + w, SHORE_Y + 3, ROCK_DARK)
        # dark shoreline shadow under the hill
        self.rect(296, SHORE_Y - 2, W, SHORE_Y + 1, (18, 30, 44), 200)

    def draw_lake(self):
        # water gradient
        stops = [(SHORE_Y, (64, 108, 124)), (260, (48, 90, 108)), (276, (33, 70, 90)),
                 (298, (25, 56, 76)), (326, (18, 43, 60)), (360, (13, 32, 47))]
        for y in range(SHORE_Y, H):
            for i in range(len(stops) - 1):
                y0, c0 = stops[i]
                y1, c1 = stops[i + 1]
                if y0 <= y < y1:
                    t = (y - y0) / (y1 - y0)
                    col = tuple(round(c0[k] + (c1[k] - c0[k]) * t) for k in range(3))
                    self.d.line((0, y, W, y), fill=col + (255,))
                    break
        # shoreline highlight
        self.rect(0, SHORE_Y, W, SHORE_Y + 1, (124, 160, 170), 130)
        self.rect(0, SHORE_Y + 1, W, SHORE_Y + 2, (36, 72, 90), 160)
        # reflections (horizontal dashes; columns under the bright things)
        rng = random.Random(77)
        refs = []
        # castle roofs / walls (right side)
        for (cx, w, col, a, top, bottom) in [
            (356, 30, (120, 58, 60), 150, 252, 330), (467, 30, (112, 52, 58), 130, 252, 320),
            (492, 18, (100, 52, 62), 110, 252, 300), (540, 56, (116, 56, 56), 130, 252, 322),
            (613, 40, (122, 56, 58), 140, 252, 334), (430, 26, (86, 62, 64), 90, 252, 290),
            (590, 30, (80, 60, 66), 90, 252, 288),
            # warm window reflections
            (469, 6, (214, 160, 90), 120, 256, 300), (503, 5, (214, 160, 90), 90, 256, 280),
            (357, 6, (214, 160, 90), 100, 256, 310), (540, 6, (214, 160, 90), 110, 256, 300),
            (613, 6, (214, 160, 90), 110, 256, 316),
            # village / mountain reflections (left)
            (40, 26, (78, 96, 122), 70, 252, 280), (108, 22, (70, 90, 118), 70, 252, 286),
            (160, 40, (70, 92, 120), 60, 252, 276), (250, 50, (74, 100, 126), 60, 252, 284),
        ]:
            refs.append((cx, w, col, a, top, bottom))
        for cx, w, col, a, top, bottom in refs:
            y = top
            while y < bottom:
                seg = rng.randrange(2, 5)
                x0 = cx - w // 2 + rng.randrange(-3, 4)
                x1 = x0 + w + rng.randrange(-6, 7)
                fade = 1.0 - 0.55 * ((y - top) / max(1, bottom - top))
                if rng.random() < 0.86:
                    self.rect(x0, y, x1, y + seg - 1, col, int(a * fade))
                y += seg + rng.randrange(0, 3)
        # static ripple lines
        for _ in range(120):
            y = rng.randrange(SHORE_Y + 3, H - 2)
            x = rng.randrange(-20, W)
            length = rng.randrange(5, 28) + (y - SHORE_Y) // 12
            col = rng.choice([(58, 108, 126), (42, 86, 104), (24, 54, 72), (86, 138, 152)])
            a = rng.randrange(60, 150)
            self.rect(x, y, x + length, y + 1, col, a)
            if rng.random() < 0.3:
                self.rect(x + length + 2, y, x + length + rng.randrange(3, 8), y + 1, col, a // 2)
        # bright glints
        for _ in range(26):
            y = rng.randrange(SHORE_Y + 6, H - 6)
            x = rng.randrange(0, W)
            length = rng.randrange(3, 9)
            self.rect(x, y, x + length, y + 1, (154, 194, 202), rng.randrange(70, 150))
        # far shore rocks and reeds in the lake (left / centre)
        for (x, y, w, h) in [(86, 292, 46, 12), (250, 278, 30, 8), (196, 306, 26, 8), (560, 296, 40, 9)]:
            self.poly([(x, y + h), (x + 5, y + 2), (x + w * 0.4, y), (x + w - 8, y + 1), (x + w, y + h)], ROCK_DARK)
            self.poly([(x + 5, y + 2), (x + w * 0.4, y), (x + w - 8, y + 1), (x + w * 0.55, y + 4), (x + 12, y + 5)], ROCK)
            self.rect(x + 9, y, x + w * 0.4, y + 2, ROCK_LIT)
            self.rect(x - 2, y + h - 1, x + w + 3, y + h + 1, (14, 30, 42), 160)
            self.rect(x - 4, y + h + 1, x + w + 6, y + h + 2, (120, 164, 172), 120)
            # reeds on the rock (slim blades)
            for k in range(5):
                rx = x + 6 + k * (w - 14) // 4 + rng.randrange(-2, 3)
                rh = rng.randrange(8, 18)
                self.rect(rx, y - rh + 3, rx + 1, y + 3, PINE_B)
                if k % 2 == 0:
                    self.rect(rx - 1, y - rh + 1, rx + 1, y - rh + 5, WOOD_LIT)

    def draw_bank(self):
        # foreground bank on the lower right: grass, soil, stones
        top = [(326, 360), (352, 350), (382, 342), (420, 337), (470, 334), (530, 333), (590, 332), (640, 331)]
        self.poly(top + [(640, 360)], (26, 40, 54))
        self.poly([(352, 350), (382, 342), (420, 337), (470, 334), (530, 333), (590, 332), (640, 331),
                   (640, 344), (520, 345), (430, 350), (370, 356)], (37, 56, 66))
        # grass cap
        for x in range(326, 640):
            ty = None
            for (ax, ay), (bx, by) in zip(top, top[1:]):
                if ax <= x <= bx:
                    ty = ay + (by - ay) * (x - ax) / max(1, bx - ax)
                    break
            if ty is None:
                continue
            tuft = 1 + int(1.5 * math.sin(x * 0.37) + 1.2 * math.sin(x * 0.13 + 2.0))
            self.rect(x, ty - tuft, x + 1, ty + 4, GRASS_DARK)
            self.rect(x, ty - tuft, x + 1, ty - tuft + 2, GRASS if (x // 2) % 2 else GRASS_LIT)
            self.rect(x, ty + 4, x + 1, ty + 7, (18, 28, 40))
        # wet waterline highlight where the bank meets the lake
        for (ax, ay), (bx, by) in zip([(326, 360), (352, 350), (382, 342), (420, 337)], [(352, 350), (382, 342), (420, 337), (470, 334)]):
            self.line(ax - 3, ay, bx - 3, by, (110, 160, 172), 120)
            self.line(ax - 5, ay + 1, bx - 5, by + 1, (30, 60, 78), 150)
        # stones and grass details on the bank
        rng = random.Random(91)
        for (x, y, w, h) in [(394, 344, 12, 5), (440, 341, 9, 4), (552, 340, 10, 4), (612, 339, 12, 4)]:
            self.poly([(x, y), (x + 2, y - h), (x + w - 2, y - h), (x + w, y)], ROCK_DARK)
            self.rect(x + 2, y - h, x + w - 3, y - h + 2, ROCK)
            self.rect(x + 3, y - h, x + 6, y - h + 1, ROCK_LIT)
            self.rect(x + 1, y, x + w - 1, y + 1, (14, 22, 34))
        for _ in range(30):
            x = rng.randrange(380, 636)
            y = rng.randrange(326, 356)
            self.rect(x, y, x + rng.randrange(1, 3), y + 1, (30, 46, 60))
        # dark soil texture
        for _ in range(40):
            x = rng.randrange(390, 636)
            y = rng.randrange(340, 359)
            self.rect(x, y, x + rng.randrange(2, 6), y + 1, (18, 28, 40))

    def draw_foreground_reeds(self):
        # dense dark reed / cattail silhouettes in the bottom-left corner (like the reference)
        rng = random.Random(101)

        def blade(bx, base, h, lean, width, col):
            for i in range(int(h)):
                t = i / h
                x = bx + lean * h * t + 3.0 * math.sin(t * 2.6) * (1 if lean >= 0 else -1)
                for w in range(width):
                    if base - i < H:
                        self.px(round(x) + w, base - i, col)

        # back layer (slightly lighter, tall leaves)
        for _ in range(44):
            bx = rng.randrange(-16, 132)
            h = rng.randrange(34, 86)
            lean = rng.uniform(-0.5, 0.35)
            col = rng.choice([(22, 42, 36), (28, 52, 42), (34, 62, 48)])
            blade(bx, 364, h, lean, rng.choice([1, 2]), col)
        # stems with cattail heads
        for _ in range(20):
            bx = rng.randrange(-8, 128)
            h = rng.randrange(30, 78)
            lean = rng.uniform(-0.18, 0.22)
            topx = bx + lean * h + 3.0 * math.sin(2.6) * (1 if lean >= 0 else -1)
            col = rng.choice([(12, 26, 24), (16, 32, 28)])
            blade(bx, 364, h, lean, 1, col)
            if rng.random() < 0.7:
                hl = rng.randrange(7, 11)
                self.rect(topx - 1, 362 - h, topx + 2, 362 - h + hl, (66, 44, 30))
                self.rect(topx - 1, 362 - h, topx, 362 - h + hl - 1, (104, 72, 46))
                self.rect(topx, 362 - h - 3, topx + 1, 362 - h, (52, 36, 26))
        # dark front layer hugging the bottom edge
        for _ in range(30):
            bx = rng.randrange(-16, 140)
            h = rng.randrange(16, 46)
            blade(bx, 364, h, rng.uniform(-0.45, 0.4), rng.choice([2, 3]), rng.choice([(8, 18, 20), (12, 24, 24)]))
        # a few reeds at the right bank foot
        for _ in range(9):
            bx = rng.randrange(326, 364)
            h = rng.randrange(18, 42)
            blade(bx, 362, h, rng.uniform(-0.2, 0.2), 1, (16, 30, 30))
            if rng.random() < 0.5:
                self.rect(bx, 362 - h, bx + 2, 362 - h + 6, (70, 48, 32))

    def draw_vignette(self):
        for i in range(6):
            a = 26 - i * 4
            self.rect(i * 5, 0, i * 5 + 5, H, (6, 10, 20), a)
            self.rect(W - (i + 1) * 5, 0, W - i * 5, H, (6, 10, 20), a)

    def finish(self):
        self.draw_mountains()
        self.draw_village()
        self.draw_castle()
        self.draw_hill()
        self.draw_lake()
        self.draw_bank()
        self.draw_foreground_reeds()
        return self.img


def make_sky():
    """Storm sky gradient with faint 6 px banding (640 x 360, opaque)."""
    img = Image.new('RGBA', (W, H), (0, 0, 0, 255))
    d = ImageDraw.Draw(img)
    stops = [(y, rgba(c)[:3]) for y, c in SKY]
    for y in range(H):
        col = stops[-1][1]
        for i in range(len(stops) - 1):
            y0, c0 = stops[i]
            y1, c1 = stops[i + 1]
            if y0 <= y < y1:
                t = (y - y0) / (y1 - y0)
                col = tuple(round(c0[k] + (c1[k] - c0[k]) * t) for k in range(3))
                break
        d.line((0, y, W, y), fill=col + (255,))
    arr = np.array(img).astype(np.float32)
    for y in range(0, H, 6):
        arr[y, :, :3] = arr[y, :, :3] * 0.93 + np.array([210, 222, 240]) * 0.07
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA')


def make_clouds(w=960, h=236, seed=7):
    """Tileable storm-cloud strip: transparent except cloud pixels (wraps in x)."""
    rng = random.Random(seed)
    img = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def blob(cx, cy, cw, ch, dense):
        # a cluster of puffs with a flat bottom
        puffs = max(3, cw // 26)
        shapes = []
        for i in range(puffs):
            t = (i + 0.5) / puffs
            px_ = cx - cw / 2 + cw * t
            rr = ch * (0.55 + 0.45 * math.sin(math.pi * t)) * rng.uniform(0.8, 1.15)
            rw = cw / puffs * rng.uniform(0.9, 1.4)
            shapes.append((px_, cy, rw, rr))
        for (px_, py_, rw, rr) in shapes:
            for wrap in (-w, 0, w):
                d.ellipse((px_ + wrap - rw, py_ - rr, px_ + wrap + rw, py_ + rr * 0.75), fill=CLOUD_MID + (255,))
        for (px_, py_, rw, rr) in shapes:
            for wrap in (-w, 0, w):
                d.ellipse((px_ + wrap - rw * 0.85, py_ - rr * 0.62, px_ + wrap + rw * 0.85, py_ + rr * 0.5), fill=CLOUD_DARK + (255,))
        for (px_, py_, rw, rr) in shapes:
            for wrap in (-w, 0, w):
                d.ellipse((px_ + wrap - rw * 0.8, py_ - rr * 0.95, px_ + wrap + rw * 0.8, py_ - rr * 0.15), fill=CLOUD_MID + (255,))
        for (px_, py_, rw, rr) in shapes[:max(1, puffs // 2)]:
            for wrap in (-w, 0, w):
                d.ellipse((px_ + wrap - rw * 0.6, py_ - rr * 0.95, px_ + wrap + rw * 0.5, py_ - rr * 0.45), fill=CLOUD_LIGHT + (255,))
        # bright top rims
        for (px_, py_, rw, rr) in shapes[:max(1, puffs // 3)]:
            for wrap in (-w, 0, w):
                d.ellipse((px_ + wrap - rw * 0.45, py_ - rr * 1.0, px_ + wrap + rw * 0.25, py_ - rr * 0.72), fill=CLOUD_TOP + (255,))

    # large bank along the top
    for _ in range(26):
        cx = rng.randrange(0, w)
        cy = rng.randrange(6, 62)
        cw = rng.randrange(90, 220)
        ch = rng.randrange(22, 44)
        blob(cx, cy, cw, ch, True)
    # mid-level broken clouds
    for _ in range(18):
        cx = rng.randrange(0, w)
        cy = rng.randrange(56, 124)
        cw = rng.randrange(60, 150)
        ch = rng.randrange(12, 24)
        blob(cx, cy, cw, ch, False)
    # low wisps
    for _ in range(12):
        cx = rng.randrange(0, w)
        cy = rng.randrange(120, 178)
        cw = rng.randrange(50, 120)
        ch = rng.randrange(6, 12)
        blob(cx, cy, cw, ch, False)
    arr = np.array(img).astype(np.int16)
    # soft alpha: fade the strip out toward the bottom, semi-transparent overall
    fade = np.ones((h, 1), dtype=np.float32)
    for y in range(h):
        t = y / h
        fade[y, 0] = max(0.0, 1.0 - t ** 2.2) * 0.92
    arr[:, :, 3] = (arr[:, :, 3].astype(np.float32) * fade).astype(np.int16)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), 'RGBA')


def make_logo():
    """Pixel-art title logo (1-bit thresholded serif, drop caps, outline, shadow).

    The drop caps (Y, G) are larger than the lowercase letters. All pieces of a
    line share one baseline and are set by their ink edges, so the gap between
    a capital and the next lowercase letter is a small kern, not a hole."""
    if not FONT_ALICE.exists():
        raise SystemExit('Missing font: %s' % FONT_ALICE)

    def ink(text, size):
        """Tight ink mask of `text` at `size` and the distance from its top row
        to the text baseline (pixels)."""
        f = ImageFont.truetype(str(FONT_ALICE), size)
        bbox = f.getbbox(text)
        w, h = bbox[2] - bbox[0], bbox[3] - bbox[1]
        im = Image.new('L', (w, h), 0)
        ImageDraw.Draw(im).text((-bbox[0], -bbox[1]), text, font=f, fill=255)
        asc, _desc = f.getmetrics()
        return np.array(im) >= 128, asc - bbox[1]

    Wl, Hl = 348, 124
    mask = np.zeros((Hl, Wl), dtype=bool)

    def put(g, x, y):
        gh, gw = g.shape
        y0, x0 = max(0, y), max(0, x)
        gy0, gx0 = max(0, -y), max(0, -x)
        hh, ww = min(Hl - y0, gh - gy0), min(Wl - x0, gw - gx0)
        if hh > 0 and ww > 0:
            mask[y0:y0 + hh, x0:x0 + ww] |= g[gy0:gy0 + hh, gx0:gx0 + ww]

    def put_line(parts, x, y):
        """Draws [(text, size, gap_before), ...] on one shared baseline (the
        baseline of the first piece, the drop cap). `gap_before` is the space in
        pixels after the previous piece's ink; a negative value tucks the piece
        under the overhanging arm of the capital. Returns the x right of the
        last ink."""
        pieces = [(ink(t, sz), gap) for (t, sz, gap) in parts]
        base = pieces[0][0][1]
        cx = x
        for i, ((g, g_base), gap) in enumerate(pieces):
            if i > 0:
                cx += gap
            put(g, cx, y + (base - g_base))
            cx += g.shape[1]
        return cx

    # Line 1: "Yes," - drop cap Y with the lowercase run tucked close.
    put_line([('Y', 64, 0), ('es,', 36, -5)], 8, 4)
    # Line 2: "Your Grace!" - drop caps Y and G, one word space.
    after_your = put_line([('Y', 54, 0), ('our', 36, -3)], 8, 63)
    put_line([('G', 64, 0), ('race!', 38, -2)], after_your + 14, 63)

    def dilate(m, r):
        out = m.copy()
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r + 1:
                    out |= np.roll(np.roll(m, dy, 0), dx, 1)
        return out

    outline = dilate(mask, 2)
    shadow = np.zeros_like(outline)
    shadow[3:, 3:] = outline[:-3, :-3]
    arr = np.zeros((Hl, Wl, 4), dtype=np.uint8)
    body = (244, 236, 216)
    low = (200, 184, 154)
    low2 = (166, 148, 122)
    arr[shadow] = (4, 8, 16, 150)
    arr[outline] = (10, 18, 34, 255)
    arr[mask] = body + (255,)
    below1 = np.roll(mask, -1, 0)
    below3 = np.roll(mask, -3, 0)
    arr[mask & ~below1] = low + (255,)
    arr[mask & ~below3] = low2 + (255,)
    logo = Image.fromarray(arr, 'RGBA')
    # trim transparent margins (keep the shadow)
    bbox = logo.getbbox()
    return logo.crop(bbox)


def compose_review(sky, clouds, backdrop, logo, meta):
    """2x review image: the same layer order the game draws, with the rain and
    the lit windows / flags baked into the still for review."""
    rev = sky.copy()
    cloud_band = clouds.crop((0, 0, W, min(clouds.height, H)))
    rev.alpha_composite(cloud_band, (0, 0))
    rev.alpha_composite(backdrop, (0, 0))
    # lit windows (runtime layer)
    for (x, y, w, h, lit) in meta['windows']:
        if not lit:
            continue
        d = ImageDraw.Draw(rev)
        d.rectangle((x + 1, y + 1, x + w - 2, y + h - 2), fill=WINDOW_LIT + (255,))
        d.rectangle((x, y + h + 1, x + w - 1, y + h + 1), fill=WINDOW_WARM + (110,))
    # left shade for the title / menu column, bottom shade and vignette (runtime layers)
    shade = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    for x in range(0, 300):
        sd.line((x, 0, x, H), fill=(8, 14, 28, int(104 * (1.0 - x / 300.0) ** 1.4)))
    for y in range(328, H):
        sd.line((0, y, W, y), fill=(6, 12, 24, int((y - 328) * 1.8)))
    for i in range(6):
        a = 26 - i * 4
        sd.rectangle((i * 5, 0, i * 5 + 4, H), fill=(6, 10, 20, a))
        sd.rectangle((W - (i + 1) * 5, 0, W - i * 5 - 1, H), fill=(6, 10, 20, a))
        sd.rectangle((0, i * 4, W, i * 4 + 3), fill=(6, 10, 20, int(a * 0.8)))
        sd.rectangle((0, H - (i + 1) * 4, W, H - i * 4 - 1), fill=(6, 10, 20, a))
    rev.alpha_composite(shade, (0, 0))
    # rain
    rain_rng = random.Random(3)
    rd = ImageDraw.Draw(rev)
    for _ in range(150):
        x = rain_rng.randrange(-10, W + 40)
        y = rain_rng.randrange(0, H)
        length = rain_rng.randrange(8, 20)
        rd.line((x, y, x - length * 0.28, y + length), fill=(206, 222, 238, 96), width=1)
    # logo + heroes
    rev.alpha_composite(logo, (meta['logo']['x'], meta['logo']['y']))
    big = rev.resize((W * 2, H * 2), Image.NEAREST)
    for entry in meta['heroes']:
        hid = entry['id']
        strip_path = ROOT / 'client' / 'assets' / 'sprites' / 'heroes' / hid / ('%s_idle_left.png' % hid)
        if strip_path.exists():
            strip = Image.open(strip_path).convert('RGBA')
            cell = strip.crop((0, 0, 96, 96)).resize((192, 192), Image.NEAREST)
            fx, fy = entry['x'] * 2, entry['y'] * 2
            big.alpha_composite(cell, (max(0, fx - 96), max(0, fy - 176)))
    return big


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sky = make_sky()
    sky.save(OUT_DIR / 'menu_sky.png')
    scene = Scene()
    backdrop = scene.finish()
    backdrop.save(OUT_DIR / 'menu_backdrop.png')

    clouds = make_clouds()
    clouds.save(OUT_DIR / 'menu_clouds.png')

    logo = make_logo()
    logo.save(OUT_DIR / 'menu_logo.png')

    # hero line-up on the foreground bank (feet anchors, 2x sprites, facing left)
    bank_pts = [(326, 360), (352, 350), (382, 342), (420, 337), (470, 334), (530, 333), (590, 332), (640, 331)]

    def bank_top(x):
        for (ax, ay), (bx, by) in zip(bank_pts, bank_pts[1:]):
            if ax <= x <= bx:
                return ay + (by - ay) * (x - ax) / (bx - ax)
        return bank_pts[-1][1]

    hero_lineup = []
    for i, hid in enumerate(['archer', 'templar', 'berserker', 'healer', 'mage']):
        hx = 348 + i * 61
        hero_lineup.append({'id': hid, 'x': hx, 'y': int(bank_top(hx)) - 3, 'facing': -1})

    meta = {
        'size': [W, H],
        'shoreY': SHORE_Y,
        'water': {'top': SHORE_Y, 'bottom': H},
        'clouds': {'w': clouds.width, 'h': clouds.height, 'speed': 5.0, 'speed2': 9.0},
        'logo': {'x': 20, 'y': 18, 'w': logo.width, 'h': logo.height},
        'flags': scene.flags,
        'windows': scene.windows,
        'heroes': hero_lineup,
    }
    (OUT_DIR / 'menu_scene.json').write_text(json.dumps(meta, indent=1) + '\n')

    big = compose_review(sky, clouds, backdrop, logo, meta)
    REVIEW.parent.mkdir(parents=True, exist_ok=True)
    big.convert('RGB').save(REVIEW)
    print('sky', OUT_DIR / 'menu_sky.png', sky.size)
    print('backdrop', OUT_DIR / 'menu_backdrop.png', backdrop.size)
    print('clouds', OUT_DIR / 'menu_clouds.png', clouds.size)
    print('logo', OUT_DIR / 'menu_logo.png', logo.size)
    print('flags', len(scene.flags), 'windows', len(scene.windows), 'heroes', len(hero_lineup))
    print('review', REVIEW, big.size)


if __name__ == '__main__':
    main()
