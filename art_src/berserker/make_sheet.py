"""Realmbreakers — Berserker hero sprite sheet (all animations, right-facing, 2x).

Output: docs/art/berserker_sprite_sheet.png  (hero name: BERSERKER, Hero 3)
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from PIL import Image, ImageDraw, ImageFont

import pixelkit as pk
import berserker_anims as AA

HERO_NAME = 'BERSERKER'
HERO_TITLE = 'HERO 3 - BERSERKER'
FONT_REG = ROOT / 'client' / 'assets' / 'fonts' / 'silkscreen' / 'Silkscreen-Regular.ttf'
FONT_BOLD = ROOT / 'client' / 'assets' / 'fonts' / 'silkscreen' / 'Silkscreen-Bold.ttf'
OUT = ROOT / 'docs' / 'art' / 'berserker_sprite_sheet.png'

ZOOM = 2
CELL = pk.W * ZOOM          # 192
MARGIN = 24
LABEL_W = 252
BG = (13, 21, 37, 255)
PANEL = (16, 27, 48, 255)
GRID = (34, 52, 84, 255)
GROUND = (62, 90, 128, 255)
CREAM = (248, 240, 218, 255)
GREEN = (168, 216, 115, 255)
GOLD = (255, 227, 143, 255)
GREY = (143, 163, 184, 255)


def main():
    table = AA.anim_table()
    rows = []
    for name, spec in table.items():
        rows.append((name, spec['fps'], spec['loop'], spec['build']()))
    cols = max(len(r[3]) for r in rows)

    header_h = 128
    row_h = CELL
    footer_h = 64
    W = MARGIN * 2 + LABEL_W + cols * CELL
    H = header_h + len(rows) * row_h + footer_h
    img = Image.new('RGBA', (W, H), BG)
    d = ImageDraw.Draw(img)

    f_small = ImageFont.truetype(str(FONT_BOLD), 16)
    f_title = ImageFont.truetype(str(FONT_BOLD), 32)
    f_sub = ImageFont.truetype(str(FONT_REG), 16)

    # header
    d.text((MARGIN, 16), 'REALMBREAKERS  /  HERO SPRITE SHEET', font=f_small, fill=GOLD)
    d.text((MARGIN, 40), HERO_TITLE, font=f_title, fill=CREAM)
    d.text((MARGIN, 84), 'FRENZIED AXE BRAWLER  -  96x96 PX CELLS  -  64 PX HERO HEIGHT  -  ANCHOR (48, 88)  -  FACING RIGHT (MIRROR FOR LEFT)  -  DRAWN AT 2X',
           font=f_sub, fill=GREY)

    for ri, (name, fps, loop, frames) in enumerate(rows):
        y0 = header_h + ri * row_h
        # label block
        d.text((MARGIN, y0 + 44), name.upper(), font=f_small, fill=GREEN)
        d.text((MARGIN, y0 + 68), f'{len(frames)} FRAMES', font=f_sub, fill=CREAM)
        d.text((MARGIN, y0 + 88), f'{fps} FPS', font=f_sub, fill=GREY)
        d.text((MARGIN, y0 + 108), 'LOOP' if loop else 'ONE-SHOT', font=f_sub, fill=GOLD if loop else GREY)
        # cells
        for ci in range(cols):
            x0 = MARGIN + LABEL_W + ci * CELL
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), fill=PANEL if (ri + ci) % 2 == 0 else BG)
            if ci < len(frames):
                big = pk.upscale(frames[ci], ZOOM)
                img.alpha_composite(big, (x0, y0))
            # cell border + ground line + frame index
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), outline=GRID)
            gy = y0 + (AA.B.OY + 1) * ZOOM
            d.line((x0 + 6, gy, x0 + CELL - 7, gy), fill=GROUND)
            if ci < len(frames):
                d.text((x0 + 6, y0 + 6), str(ci + 1), font=f_sub, fill=GREY)
        # row separator
        d.line((MARGIN, y0 + row_h - 1, W - MARGIN, y0 + row_h - 1), fill=GRID)

    fy = header_h + len(rows) * row_h + 12
    d.text((MARGIN, fy), 'RUNTIME: CLIENT/ASSETS/SPRITES/HEROES/BERSERKER/  -  BERSERKER_<ANIM>_<RIGHT|LEFT>.PNG  +  BERSERKER_FRAMES.TRES  +  BERSERKER_META.JSON',
           font=f_sub, fill=GREY)
    d.text((MARGIN, fy + 22), 'MASTER: ART_SRC/BERSERKER/  -  REBUILD: PYTHON ART_SRC/BERSERKER/EXPORT.PY  -  SHEET: PYTHON ART_SRC/BERSERKER/MAKE_SHEET.PY',
           font=f_sub, fill=GREY)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT)
    print('saved', OUT, img.size)


if __name__ == '__main__':
    main()
