"""Realmbreakers — Archer aim-direction sheet (all 360 degree aiming frames).

Reads the exported master frames in art_src/archer/frames/right and writes
docs/art/archer_aim_sheet.png: 13 right-facing aim directions (-90..+90 deg in
15 deg steps) across, one row per aim-capable animation pose.

Mirrored left-facing frames cover the other half circle (90..270 deg), so the
two strips together aim at all 360 deg in 24 world directions.
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from PIL import Image, ImageDraw, ImageFont

import pixelkit as pk
import archer_anims as AA

FONT_REG = ROOT / 'client' / 'assets' / 'fonts' / 'silkscreen' / 'Silkscreen-Regular.ttf'
FONT_BOLD = ROOT / 'client' / 'assets' / 'fonts' / 'silkscreen' / 'Silkscreen-Bold.ttf'
FRAMES_DIR = Path(__file__).resolve().parent / 'frames' / 'right'
OUT = ROOT / 'docs' / 'art' / 'archer_aim_sheet.png'

ZOOM = 2
CELL = pk.W * ZOOM          # 192
MARGIN = 24
LABEL_W = 330
HEADER_H = 132
FOOTER_H = 76
BG = (13, 21, 37, 255)
PANEL = (16, 27, 48, 255)
GRID = (34, 52, 84, 255)
GROUND = (62, 90, 128, 255)
CREAM = (248, 240, 218, 255)
GREEN = (168, 216, 115, 255)
GOLD = (255, 227, 143, 255)
GREY = (143, 163, 184, 255)

# (row label, base animation, loop frame index)
ROWS = [
    ('IDLE  (FRAME 1)', 'idle', 0),
    ('IDLE  (FRAME 3)', 'idle', 2),
    ('RUN  (FRAME 1)', 'run', 0),
    ('RUN  (FRAME 5)', 'run', 4),
    ('JUMP  (CROUCH)', 'jump', 0),
    ('JUMP  (LAUNCH - AIR)', 'jump', 1),
    ('JUMP  (APEX TUCK - AIR)', 'jump', 2),
    ('FALL  (FRAME 1 - AIR)', 'fall', 0),
    ('FALL  (FRAME 2 - AIR)', 'fall', 1),
    ('FALL  (FRAME 3 - AIR)', 'fall', 2),
    ('LAND  (FRAME 1)', 'land', 0),
    ('BLOCK  (FRAME 1)', 'block', 0),
    ('DASH  (FRAME 2)', 'dash', 1),
    ('ATTACK  (DRAW)', 'attack_primary', 1),
    ('ATTACK  (RELEASE)', 'attack_primary', 2),
    ('VOLLEY  (DRAW)', 'ability_volley', 1),
    ('VOLLEY  (RELEASE)', 'ability_volley', 2),
]


def main():
    angles = AA.AIM_ANGLES
    cols = len(angles)
    row_h = CELL
    W = MARGIN * 2 + LABEL_W + cols * CELL
    H = HEADER_H + len(ROWS) * row_h + FOOTER_H
    img = Image.new('RGBA', (W, H), BG)
    d = ImageDraw.Draw(img)

    f_small = ImageFont.truetype(str(FONT_BOLD), 16)
    f_title = ImageFont.truetype(str(FONT_BOLD), 32)
    f_sub = ImageFont.truetype(str(FONT_REG), 16)

    d.text((MARGIN, 16), 'REALMBREAKERS  /  ARCHER  /  CURSOR AIM', font=f_small, fill=GOLD)
    d.text((MARGIN, 40), 'ARCHER — 360° AIM FRAMES', font=f_title, fill=CREAM)
    d.text((MARGIN, 84), 'RIGHT-FACING STRIP: 13 AIM FRAMES FROM -90° (STRAIGHT DOWN) TO +90° (STRAIGHT UP) IN 15° STEPS  -  LEFT STRIP MIRRORS THEM (90°..270°)  -  24 WORLD DIRECTIONS  -  INCLUDES ALL 3 JUMP AND 3 FALL (AIR) FRAMES  -  DRAWN AT 2X',
           font=f_sub, fill=GREY)

    # Column headers: aim angle + direction index in the strip.
    for ci, ang in enumerate(angles):
        x0 = MARGIN + LABEL_W + ci * CELL
        if ang > 0:
            tag = '+%d°' % ang
        else:
            tag = '%d°' % ang
        if ang == 90:
            tag += ' UP'
        elif ang == -90:
            tag += ' DOWN'
        elif ang == 0:
            tag += ' FWD'
        tw = d.textlength(tag, font=f_small)
        d.text((x0 + (CELL - tw) * 0.5, HEADER_H - 26), tag, font=f_small, fill=GOLD if ang == 0 else GREEN)

    for ri, (label, base, loop_idx) in enumerate(ROWS):
        y0 = HEADER_H + ri * row_h
        d.text((MARGIN, y0 + 70), label, font=f_small, fill=GREEN)
        d.text((MARGIN, y0 + 94), 'aim_%s' % base, font=f_sub, fill=GREY)
        d.text((MARGIN, y0 + 116), 'FRAME %d OF %d' % (loop_idx + 1, len(AA.aim_poses(base, 0))), font=f_sub, fill=GREY)
        for ci in range(cols):
            x0 = MARGIN + LABEL_W + ci * CELL
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), fill=PANEL if (ri + ci) % 2 == 0 else BG)
            fidx = loop_idx * cols + ci
            path = FRAMES_DIR / ('aim_%s_%d.png' % (base, fidx))
            if path.exists():
                img.alpha_composite(pk.upscale(Image.open(path).convert('RGBA'), ZOOM), (x0, y0))
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), outline=GRID)
            gy = y0 + (AA.A.OY + 1) * ZOOM
            d.line((x0 + 6, gy, x0 + CELL - 7, gy), fill=GROUND)
        d.line((MARGIN, y0 + row_h - 1, W - MARGIN, y0 + row_h - 1), fill=GRID)

    fy = HEADER_H + len(ROWS) * row_h + 14
    d.text((MARGIN, fy), 'RUNTIME: CLIENT/ASSETS/SPRITES/HEROES/ARCHER/  -  ARCHER_AIM_<ANIM>_<RIGHT|LEFT>[_2].PNG  +  ARCHER_FRAMES.TRES', font=f_sub, fill=GREY)
    d.text((MARGIN, fy + 24), 'FRAME ORDER: FRAME = LOOP_FRAME * 13 + DIR  -  DIR 0 = -90°, DIR 6 = 0°, DIR 12 = +90°  -  REBUILD: PYTHON ART_SRC/ARCHER/EXPORT.PY', font=f_sub, fill=GREY)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT)
    print('saved', OUT, img.size)


if __name__ == '__main__':
    main()
