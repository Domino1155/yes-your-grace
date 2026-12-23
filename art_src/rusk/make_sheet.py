"""Rusk, the Bandit Captain - review sheet (docs/art/rusk_sprite_sheet.png)."""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from PIL import Image, ImageDraw

import pixelkit as pk
import rusk_anims as RA
import rusk_draw as D

BG = (18, 26, 40, 255)
LABEL = (236, 222, 180, 255)


def main():
    table = RA.anim_table()
    rows = []
    for name, spec in table.items():
        frames = spec['build']()
        rows.append((name, spec['fps'], spec['loop'], frames))
    zoom = 1
    cell_w, cell_h = pk.W * zoom, pk.H * zoom
    label_w = 210
    cols = 8
    total_h = 0
    for name, fps, loop, frames in rows:
        n = len(frames)
        r = (n + cols - 1) // cols
        total_h += r * cell_h + 6
    sheet = Image.new('RGBA', (label_w + cols * cell_w, total_h + 6), BG)
    dr = ImageDraw.Draw(sheet)
    y = 6
    for name, fps, loop, frames in rows:
        n = len(frames)
        r = (n + cols - 1) // cols
        dr.text((8, y + 8), f'{name}\n{fps:g} fps  {"loop" if loop else "once"}\n{n} frames', fill=LABEL)
        for i, im in enumerate(frames):
            cx = label_w + (i % cols) * cell_w
            cy = y + (i // cols) * cell_h
            sheet.paste(im, (cx, cy), im)
            dr.rectangle([cx, cy, cx + cell_w - 1, cy + cell_h - 1], outline=(40, 54, 78, 255))
        y += r * cell_h + 6
    out = ROOT / 'docs' / 'art' / 'rusk_sprite_sheet.png'
    sheet.save(out)
    print('sheet:', out, sheet.size)

    # A 2x contact sheet of the key frames for quick review.
    picks = [('idle', 0), ('walk', 1), ('attack_cleave', 3), ('attack_slam', 4), ('attack_charge', 1),
             ('attack_throw', 2), ('attack_rage', 3), ('attack_whirl', 1), ('attack_summon', 2),
             ('hurt', 0), ('stagger', 1), ('die', 6), ('intro_emerge', 0), ('intro_emerge', 5),
             ('intro_taunt', 3), ('intro_taunt', 4)]
    zoom2 = 2
    cols2 = 4
    rows2 = (len(picks) + cols2 - 1) // cols2
    cs = Image.new('RGBA', (cols2 * pk.W * zoom2, rows2 * pk.H * zoom2), (26, 38, 56, 255))
    for i, (name, idx) in enumerate(picks):
        frames = table[name]['build']()
        im = frames[min(idx, len(frames) - 1)]
        im = im.resize((pk.W * zoom2, pk.H * zoom2), Image.NEAREST)
        cs.paste(im, ((i % cols2) * pk.W * zoom2, (i // cols2) * pk.H * zoom2), im)
    cs.save('/tmp/rusk_contact.png')
    print('contact: /tmp/rusk_contact.png', cs.size)


if __name__ == '__main__':
    main()
