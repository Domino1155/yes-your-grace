"""Rusk, the Bandit Captain export: frames, mirrored strips, Godot SpriteFrames, metadata.

Outputs
-------
art_src/rusk/frames/{right,left}/rusk_{anim}_{i}.png                 master frames (224x192)
client/assets/sprites/enemies/rusk/rusk_{anim}_{right,left}.png      runtime strips
client/assets/sprites/enemies/rusk/rusk_meta.json                    animation metadata
client/assets/sprites/enemies/rusk/rusk_frames.tres                  Godot SpriteFrames
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from PIL import Image

import pixelkit as pk
import rusk_anims as RA

SRC_DIR = Path(__file__).resolve().parent
FRAMES_DIR = SRC_DIR / 'frames'
RUNTIME_DIR = ROOT / 'client' / 'assets' / 'sprites' / 'enemies' / 'rusk'


def make_strip(frames):
    strip = Image.new('RGBA', (pk.W * len(frames), pk.H), (0, 0, 0, 0))
    for i, im in enumerate(frames):
        strip.paste(im, (i * pk.W, 0))
    return strip


def build_tres(anim_info):
    """anim_info: list of (name, dir, fps, loop, nframes, strip_rel_path)."""
    ext_lines = []
    sub_lines = []
    anim_lines = []
    ext_ids = {}
    for name, dr, fps, loop, n, rel in anim_info:
        if rel not in ext_ids:
            ext_ids[rel] = f'ext_{len(ext_ids) + 1}'
            ext_lines.append(f'[ext_resource type="Texture2D" path="res://{rel}" id="{ext_ids[rel]}"]')
        frames = []
        for i in range(n):
            sub_id = f'AtlasTexture_{name}_{i}'
            sub_lines.append(
                f'[sub_resource type="AtlasTexture" id="{sub_id}"]\n'
                f'atlas = ExtResource("{ext_ids[rel]}")\n'
                f'region = Rect2({i * pk.W}, 0, {pk.W}, {pk.H})\n'
            )
            frames.append('{\n"duration": 1.0,\n"texture": SubResource("%s")\n}' % sub_id)
        anim_lines.append(
            '{\n"frames": [' + ', '.join(frames) + '],\n'
            f'"loop": {"true" if loop else "false"},\n'
            f'"name": &"{name}",\n'
            f'"speed": {float(fps)}\n}}'
        )
    steps = len(ext_lines) + len(sub_lines) + 1
    out = [f'[gd_resource type="SpriteFrames" load_steps={steps} format=3]\n']
    out.append('\n'.join(ext_lines))
    out.append('\n'.join(sub_lines))
    out.append('[resource]\nanimations = [' + ', '.join(anim_lines) + ']\n')
    return '\n'.join(out)


def main():
    table = RA.anim_table()
    FRAMES_DIR.mkdir(parents=True, exist_ok=True)
    RUNTIME_DIR.mkdir(parents=True, exist_ok=True)
    meta = {'enemy': 'rusk', 'cell': pk.W, 'cellW': pk.W, 'cellH': pk.H, 'fps_default': 10, 'animations': []}
    tres_info = []
    total = 0
    for base, spec in table.items():
        frames_r = spec['build']()
        frames_l = [im.transpose(Image.FLIP_LEFT_RIGHT) for im in frames_r]
        name = base
        for dr, frames in (('right', frames_r), ('left', frames_l)):
            d = FRAMES_DIR / dr
            d.mkdir(exist_ok=True)
            for i, im in enumerate(frames):
                im.save(d / f'{name}_{i}.png')
            strip = make_strip(frames)
            strip_rel = f'assets/sprites/enemies/rusk/rusk_{name}_{dr}.png'
            strip.save(ROOT / 'client' / strip_rel)
        total += len(frames_r)
        meta['animations'].append({
            'name': name, 'fps': spec['fps'], 'loop': spec['loop'], 'frames': len(frames_r),
        })
        tres_info.append((f'{name}_right', 'right', spec['fps'], spec['loop'], len(frames_r),
                          f'assets/sprites/enemies/rusk/rusk_{name}_right.png'))
        tres_info.append((f'{name}_left', 'left', spec['fps'], spec['loop'], len(frames_r),
                          f'assets/sprites/enemies/rusk/rusk_{name}_left.png'))
    (RUNTIME_DIR / 'rusk_meta.json').write_text(json.dumps(meta, indent=2) + '\n')
    (RUNTIME_DIR / 'rusk_frames.tres').write_text(build_tres(tres_info))
    print(f'rusk frames: {total} right-facing (+{total} mirrored left)')
    print(f'rusk animations: {len(table)} x2 directions = {len(tres_info)} SpriteFrames animations')
    print('runtime dir:', RUNTIME_DIR)


if __name__ == '__main__':
    main()
