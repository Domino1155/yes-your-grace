"""Realmbreakers — Civilian (captured villager) sprite sheets (all animations, right-facing, 2x).

Outputs
-------
docs/art/civilian_<role>_sprite_sheet.png   one sheet per role (7 animations, every frame)
docs/art/civilians_overview.png             all four roles side by side in each of the five game states
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from PIL import Image, ImageDraw, ImageFont

import pixelkit as pk
import civilian_draw as T
import civilian_anims as AA
from export import ROLE_NAMES, ROLE_SUB, STATES

FONT_REG = ROOT / 'client' / 'assets' / 'fonts' / 'silkscreen' / 'Silkscreen-Regular.ttf'
FONT_BOLD = ROOT / 'client' / 'assets' / 'fonts' / 'silkscreen' / 'Silkscreen-Bold.ttf'
ART_DIR = ROOT / 'docs' / 'art'

ZOOM = 2
CELL = pk.W * ZOOM          # 192
MARGIN = 24
LABEL_W = 252
BG = (15, 18, 31, 255)
PANEL = (20, 25, 44, 255)
GRID = (42, 52, 82, 255)
GROUND = (84, 72, 92, 255)
CREAM = (248, 240, 218, 255)
HEMP = (232, 196, 116, 255)
GOLD = (255, 227, 143, 255)
GREY = (143, 163, 184, 255)
GREEN = (168, 216, 115, 255)

NOTES = {
    'tied_idle': 'KNEELING, HANDS TIED BEHIND, HEMP WRAPS ON CHEST + SHINS, HEAD HANGING; BREATH AND A SHORT TUG AT THE ROPE (CAPTURED LOOP)',
    'rope_hit': 'ROPE TAKES A HIT: JERKS BACK, EYES SHUT, TEETH GRITTED, HEMP FIBERS POP, SETTLES BACK WITH THE ROPE FRAYED',
    'rope_break': 'FR 1 STRAIN / FR 2 ROPE SNAPS, LOOPS FLY OFF, ARMS FREE / FR 3-5 LOOPS DROP, HANDS COME FORWARD, PUSHES UP',
    'rescue_stand': 'FREED: CROUCH, PUSHES UP OFF THE KNEES, STRAIGHTENS, EYES SHUT IN RELIEF, RUBS THE WRISTS, SHAKES THE HANDS FREE (0.9 S)',
    'freed_idle': 'WAITING FOR INTERACTION: HANDS CLASPED, LOOKS AROUND, CALLS OUT AND WAVES THE HAND, HAND HELD UP READY',
    'thank_you': 'REWARDED: HANDS CLASPED, BOWS, THROWS THE ARMS OPEN WITH A CHEER, LITTLE HOP, LANDS, NODS, LAST WAVE, SETTLES',
    'rescued_idle': 'REWARDED RESTING LOOP: RELAXED STANCE, HANDS AT THE SIDES, SLOW BREATH AND A CONTENT NOD',
}

STATES_LINE = {
    'woodcutter': 'GREEN FLANNEL - BEARD - BOOTS',
    'cook': 'KERCHIEF - ROSE DRESS - APRON',
    'scout': 'CAP + FEATHER - TUNIC - CLOAK',
    'merchant': 'HAT - OCHRE COAT - WAISTCOAT',
}

PALETTE = {
    'woodcutter': 'GREEN FLANNEL #42644C / #5C805E  -  BROWN BEARD AND HAIR #4A2E1A  -  DARK TROUSERS  -  BOOTS #3A2A20  -  HEMP ROPE #E8C474 / #B48A3C',
    'cook': 'CREAM KERCHIEF #E8DCC0  -  ROSE DRESS #86465C / #A86276  -  WHITE APRON  -  HEMP ROPE #E8C474 / #B48A3C',
    'scout': 'BROWN CAP + CREAM FEATHER  -  TAN TUNIC #8C6C44 / #B0925E  -  BLUE CLOAK AND SCARF #3E5A7A  -  HEMP ROPE #E8C474 / #B48A3C',
    'merchant': 'DARK HAT + BURGUNDY BAND  -  OCHRE COAT #9E7028 / #C29242  -  WAISTCOAT  -  CREAM CRAVAT  -  GOLD PURSE  -  HEMP ROPE #E8C474 / #B48A3C',
}


def _fonts():
    return (ImageFont.truetype(str(FONT_BOLD), 16), ImageFont.truetype(str(FONT_BOLD), 32),
            ImageFont.truetype(str(FONT_REG), 16), ImageFont.truetype(str(FONT_REG), 13))


def role_sheet(role):
    table = AA.anim_table(role)
    rows = [(name, spec['fps'], spec['loop'], spec['build']()) for name, spec in table.items()]
    cols = max(len(r[3]) for r in rows)

    header_h = 128
    row_h = CELL + 30
    footer_h = 96
    W = MARGIN * 2 + LABEL_W + cols * CELL
    H = header_h + len(rows) * row_h + footer_h
    img = Image.new('RGBA', (W, H), BG)
    d = ImageDraw.Draw(img)
    f_small, f_title, f_sub, f_note = _fonts()

    d.text((MARGIN, 16), 'REALMBREAKERS  /  CIVILIAN SPRITE SHEET', font=f_small, fill=GOLD)
    d.text((MARGIN, 40), f'CIVILIAN  -  {ROLE_NAMES[role].upper()}', font=f_title, fill=CREAM)
    f_sub14 = ImageFont.truetype(str(FONT_REG), 14)
    d.text((MARGIN, 82), 'CAPTURED VILLAGER  -  MISSION 1 NPC  -  96x96 PX CELLS  -  58 PX STANDING HEIGHT  -  ANCHOR (48, 88)  -  ROPE HURTBOX 30x52',
           font=f_sub14, fill=GREY)
    d.text((MARGIN, 102), 'FACING RIGHT (MIRROR FOR LEFT)  -  DRAWN AT 2X  -  HEMP ROPE: TWO CHEST WRAPS, SHIN WRAP, BACK KNOT',
           font=f_sub14, fill=GREY)

    for ri, (name, fps, loop, frames) in enumerate(rows):
        y0 = header_h + ri * row_h
        d.text((MARGIN, y0 + 30), name.upper(), font=f_small, fill=HEMP)
        d.text((MARGIN, y0 + 52), STATES.get(name, '').upper(), font=f_sub, fill=GREEN)
        d.text((MARGIN, y0 + 76), f'{len(frames)} FRAMES  -  {fps} FPS', font=f_sub, fill=CREAM)
        d.text((MARGIN, y0 + 98), 'LOOP' if loop else 'ONE-SHOT', font=f_sub, fill=GOLD if loop else GREY)
        for ci in range(cols):
            x0 = MARGIN + LABEL_W + ci * CELL
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), fill=PANEL if (ri + ci) % 2 == 0 else BG)
            if ci < len(frames):
                big = pk.upscale(frames[ci], ZOOM)
                img.alpha_composite(big, (x0, y0))
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), outline=GRID)
            gy = y0 + 88 * ZOOM
            d.line((x0 + 6, gy, x0 + CELL - 7, gy), fill=GROUND)
            if ci < len(frames):
                d.text((x0 + 6, y0 + 6), str(ci + 1), font=f_note, fill=GREY)
        d.text((MARGIN, y0 + CELL + 7), NOTES.get(name, ''), font=f_note, fill=HEMP)
        d.line((MARGIN, y0 + row_h - 1, W - MARGIN, y0 + row_h - 1), fill=GRID)

    fy = header_h + len(rows) * row_h + 12
    f_foot = ImageFont.truetype(str(FONT_REG), 13)
    lines = [
        f'RUNTIME: CLIENT/ASSETS/SPRITES/CIVILIANS/CIVILIAN_{role.upper()}/  -  <ANIM>_<RIGHT|LEFT>.PNG  +  _FRAMES.TRES  +  _META.JSON',
        'MASTER: ART_SRC/CIVILIANS/  -  REBUILD: PYTHON ART_SRC/CIVILIANS/EXPORT.PY  -  SHEET: PYTHON ART_SRC/CIVILIANS/MAKE_SHEET.PY',
        'LOOK: ' + ROLE_SUB[role].upper(),
        'PALETTE: ' + PALETTE[role] + '  -  OUTLINE #1A1218',
    ]
    for li, line in enumerate(lines):
        while d.textlength(line, font=f_foot) > W - 2 * MARGIN and len(line) > 8:
            line = line[:-2]
        d.text((MARGIN, fy + li * 19), line, font=f_foot, fill=GREY)

    out = ART_DIR / f'civilian_{role}_sprite_sheet.png'
    out.parent.mkdir(parents=True, exist_ok=True)
    img.save(out)
    print('saved', out, img.size)


def overview_sheet():
    """All four roles in the five game states: one column per state, one row per role."""
    cols = [
        ('CAPTURED', 'tied_idle', 0),
        ('ROPE DAMAGED', 'rope_hit', 1),
        ('FREED', 'rope_break', 1),
        ('FREED', 'rescue_stand', 5),
        ('WAITING FOR INTERACTION', 'freed_idle', 2),
        ('REWARDED', 'thank_you', 2),
        ('REWARDED', 'rescued_idle', 0),
    ]
    tables = {role: AA.anim_table(role) for role in T.ROLE_IDS}
    header_h = 128
    col_h = 74
    row_h = CELL + 14
    label_w = 300
    W = MARGIN * 2 + label_w + len(cols) * CELL
    H = header_h + col_h + len(T.ROLE_IDS) * row_h + 40
    img = Image.new('RGBA', (W, H), BG)
    d = ImageDraw.Draw(img)
    f_small, f_title, f_sub, f_note = _fonts()
    f_tiny = ImageFont.truetype(str(FONT_REG), 12)
    d.text((MARGIN, 16), 'REALMBREAKERS  /  CIVILIAN SPRITE SHEET', font=f_small, fill=GOLD)
    d.text((MARGIN, 40), 'CIVILIANS  -  MISSION 1 CAPTURED VILLAGERS', font=f_title, fill=CREAM)
    d.text((MARGIN, 84), 'FOUR ROLES (WOODCUTTER, COOK, SCOUT, MERCHANT)  -  FIVE STATES  -  96x96 PX CELLS  -  ANCHOR (48, 88)  -  FACING RIGHT (MIRROR FOR LEFT)  -  DRAWN AT 2X',
           font=f_sub, fill=GREY)
    for ci, (state, anim, fi) in enumerate(cols):
        x0 = MARGIN + label_w + ci * CELL
        if d.textlength(state, font=f_tiny) > CELL - 14 and ' ' in state:
            cut = state.rfind(' ', 0, len(state) - 4)
            if cut < 0:
                cut = state.find(' ')
            d.text((x0 + 8, header_h + 8), state[:cut], font=f_tiny, fill=GREEN)
            d.text((x0 + 8, header_h + 24), state[cut + 1:], font=f_tiny, fill=GREEN)
            d.text((x0 + 8, header_h + 46), f'{anim}  FR {fi + 1}', font=f_tiny, fill=HEMP)
        else:
            d.text((x0 + 8, header_h + 12), state, font=f_tiny, fill=GREEN)
            d.text((x0 + 8, header_h + 34), f'{anim}  FR {fi + 1}', font=f_tiny, fill=HEMP)
    for ri, role in enumerate(T.ROLE_IDS):
        y0 = header_h + col_h + ri * row_h
        d.text((MARGIN, y0 + 8), ROLE_NAMES[role].upper(), font=f_small, fill=HEMP)
        d.text((MARGIN, y0 + 34), f'civilian_{role}_sprite_sheet.png', font=f_tiny, fill=GREY)
        d.text((MARGIN, y0 + 52), STATES_LINE[role], font=f_tiny, fill=GREY)
        for ci, (state, anim, fi) in enumerate(cols):
            x0 = MARGIN + label_w + ci * CELL
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), fill=PANEL if (ri + ci) % 2 == 0 else BG)
            frames = tables[role][anim]['build']()
            img.alpha_composite(pk.upscale(frames[fi], ZOOM), (x0, y0))
            d.rectangle((x0, y0, x0 + CELL - 1, y0 + CELL - 1), outline=GRID)
            gy = y0 + 88 * ZOOM
            d.line((x0 + 6, gy, x0 + CELL - 7, gy), fill=GROUND)
    out = ART_DIR / 'civilians_overview.png'
    img.save(out)
    print('saved', out, img.size)


def main():
    for role in T.ROLE_IDS:
        role_sheet(role)
    overview_sheet()


if __name__ == '__main__':
    main()
