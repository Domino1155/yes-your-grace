"""Realmbreakers — Bandit Brute enemy sprite sheet (all animations, right-facing, 2x).

Output: docs/art/bandit_brute_sprite_sheet.png  (enemy: BANDIT BRUTE, Bandit faction)
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from PIL import Image, ImageDraw, ImageFont

import pixelkit as pk
import bandit_brute_anims as AA

ENEMY_NAME = 'BANDIT BRUTE'
ENEMY_TITLE = 'ENEMY - BANDIT BRUTE'
FONT_REG = ROOT / 'client' / 'assets' / 'fonts' / 'silkscreen' / 'Silkscreen-Regular.ttf'
FONT_BOLD = ROOT / 'client' / 'assets' / 'fonts' / 'silkscreen' / 'Silkscreen-Bold.ttf'
OUT = ROOT / 'docs' / 'art' / 'bandit_brute_sprite_sheet.png'

ZOOM = 2
CELL = pk.W * ZOOM          # 192
MARGIN = 24
LABEL_W = 252
BG = (15, 18, 31, 255)
PANEL = (20, 25, 44, 255)
GRID = (42, 52, 82, 255)
GROUND = (84, 72, 92, 255)
CREAM = (248, 240, 218, 255)
RED = (226, 106, 96, 255)
CRIMSON = (207, 74, 74, 255)
GOLD = (255, 227, 143, 255)
GREY = (143, 163, 184, 255)

# Short notes shown under the frame / fps / loop block for each animation.
NOTES = {
    'idle': 'HEAVY BREATH, MAUL HEAD RESTING ON THE GROUND',
    'walk': 'SLOW TRUDGE, BODY ROCKS, MAUL DRAGGED LOW',
    'alert': 'HUNCHES, STRAIGHTENS, HOISTS THE MAUL AND ROARS',
    'attack_cleave': 'CRUSHING CLEAVE: FR 1-6 COIL BACK, FR 7-8 CUT, FR 9-12 RECOVER',
    'attack_slam': 'GROUND SLAM: FR 1-6 HOIST AND BELLOW, FR 7-8 SLAM, FR 9-13 RECOVER',
    'hurt': 'HEAVY FLINCH, ROCKS BACK, MAUL WOBBLES',
    'die': 'STAGGER, KNEES CRASH DOWN, PITCHES FORWARD, DUST',
}


def main():
    table = AA.anim_table()
    rows = []
    for name, spec in table.items():
        rows.append((name, spec['fps'], spec['loop'], spec['build']()))
    cols = max(len(r[3]) for r in rows)

    header_h = 128
    row_h = CELL + 30
    footer_h = 86
    W = MARGIN * 2 + LABEL_W + cols * CELL
    H = header_h + len(rows) * row_h + footer_h
    img = Image.new('RGBA', (W, H), BG)
    d = ImageDraw.Draw(img)

    f_small = ImageFont.truetype(str(FONT_BOLD), 16)
    f_title = ImageFont.truetype(str(FONT_BOLD), 32)
    f_sub = ImageFont.truetype(str(FONT_REG), 16)

    # header
    d.text((MARGIN, 16), 'REALMBREAKERS  /  ENEMY SPRITE SHEET', font=f_small, fill=GOLD)
    d.text((MARGIN, 40), ENEMY_TITLE, font=f_title, fill=CREAM)
    d.text((MARGIN, 84), 'REGULAR BANDIT  -  HEAVY MELEE  -  128x112 PX CELLS  -  84 PX ENEMY HEIGHT  -  ANCHOR (64, 104)  -  FACING RIGHT (MIRROR FOR LEFT)  -  DRAWN AT 2X',
           font=f_sub, fill=GREY)

    for ri, (name, fps, loop, frames) in enumerate(rows):
        y0 = header_h + ri * row_h
        # label block
        d.text((MARGIN, y0 + 40), name.upper(), font=f_small, fill=RED)
        d.text((MARGIN, y0 + 64), f'{len(frames)} FRAMES', font=f_sub, fill=CREAM)
        d.text((MARGIN, y0 + 84), f'{fps} FPS', font=f_sub, fill=GREY)
        d.text((MARGIN, y0 + 104), 'LOOP' if loop else 'ONE-SHOT', font=f_sub, fill=GOLD if loop else GREY)
        # cells
        for ci in range(cols):
            x0 = MARGIN + LABEL_W + ci * CELL
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), fill=PANEL if (ri + ci) % 2 == 0 else BG)
            if ci < len(frames):
                big = pk.upscale(frames[ci], ZOOM)
                img.alpha_composite(big, (x0, y0))
            # cell border + ground line + frame index
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), outline=GRID)
            gy = y0 + (AA.T.OY + 1) * ZOOM
            d.line((x0 + 6, gy, x0 + CELL - 7, gy), fill=GROUND)
            if ci < len(frames):
                d.text((x0 + 6, y0 + 6), str(ci + 1), font=f_sub, fill=GREY)
        # note under the row
        d.text((MARGIN, y0 + CELL + 7), NOTES.get(name, ''), font=f_sub, fill=CRIMSON)
        # row separator
        d.line((MARGIN, y0 + row_h - 1, W - MARGIN, y0 + row_h - 1), fill=GRID)

    fy = header_h + len(rows) * row_h + 14
    d.text((MARGIN, fy), 'RUNTIME: CLIENT/ASSETS/SPRITES/ENEMIES/BANDIT_BRUTE/  -  BANDIT_BRUTE_<ANIM>_<RIGHT|LEFT>.PNG  +  BANDIT_BRUTE_FRAMES.TRES  +  BANDIT_BRUTE_META.JSON',
           font=f_sub, fill=GREY)
    d.text((MARGIN, fy + 22), 'MASTER: ART_SRC/BANDIT_BRUTE/  -  REBUILD: PYTHON ART_SRC/BANDIT_BRUTE/EXPORT.PY  -  SHEET: PYTHON ART_SRC/BANDIT_BRUTE/MAKE_SHEET.PY',
           font=f_sub, fill=GREY)
    d.text((MARGIN, fy + 44), 'PALETTE: BANDIT CRIMSON #8F2F3C / #CF4A4A  -  RUDDY SKIN #C07C56  -  LEATHER #2D2420 / #5E4532 / #94704C  -  OCHRE WRAPS  -  MAUL WOOD #705338  -  RUSTED IRON  -  OUTLINE #1A1218',
           font=f_sub, fill=GREY)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT)
    print('saved', OUT, img.size)


if __name__ == '__main__':
    main()
