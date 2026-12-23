"""Realmbreakers — Bandit Commander export: frames, mirrored strips, Godot SpriteFrames, preview data.

Outputs
-------
art_src/bandit_commander/frames/{right,left}/{anim}_{i}.png   master frames (96x96)
client/assets/sprites/enemies/bandit_commander/bandit_commander_{anim}_{right,left}.png   runtime strips
client/assets/sprites/enemies/bandit_commander/bandit_commander_meta.json                 animation metadata
client/assets/sprites/enemies/bandit_commander/bandit_commander_frames.tres               Godot SpriteFrames
art_src/bandit_commander/preview/                                                          static preview page
client/build/web/preview/bandit_commander/                                                 copy for the live preview URL
"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from PIL import Image

import pixelkit as pk
import bandit_commander_anims as AA

SRC_DIR = Path(__file__).resolve().parent
FRAMES_DIR = SRC_DIR / 'frames'
RUNTIME_DIR = ROOT / 'client' / 'assets' / 'sprites' / 'enemies' / 'bandit_commander'
PREVIEW_DIR = SRC_DIR / 'preview'
WEB_PREVIEW_DIR = ROOT / 'client' / 'build' / 'web' / 'preview' / 'bandit_commander'

# Godot animation names per base animation (suffix _right / _left is added).
TRES_NAMES = {
    'idle': 'idle',
    'walk': 'walk',
    'alert': 'alert',
    'attack_slash': 'attack_slash',
    'attack_throw': 'attack_throw',
    'behavior_rally': 'behavior_rally',
    'hurt': 'hurt',
    'die': 'die',
}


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
            frames.append(f'{{\n"duration": 1.0,\n"texture": SubResource("{sub_id}")\n}}')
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
    table = AA.anim_table()
    FRAMES_DIR.mkdir(parents=True, exist_ok=True)
    RUNTIME_DIR.mkdir(parents=True, exist_ok=True)
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    (PREVIEW_DIR / 'strips').mkdir(exist_ok=True)

    meta = {'enemy': 'bandit_commander', 'cell': pk.W, 'cellW': pk.W, 'cellH': pk.H, 'fps_default': 10, 'animations': []}
    tres_info = []
    total = 0
    for base, spec in table.items():
        frames_r = spec['build']()
        frames_l = [im.transpose(Image.FLIP_LEFT_RIGHT) for im in frames_r]
        name = TRES_NAMES.get(base, base)
        for dr, frames in (('right', frames_r), ('left', frames_l)):
            d = FRAMES_DIR / dr
            d.mkdir(exist_ok=True)
            for i, im in enumerate(frames):
                im.save(d / f'{name}_{i}.png')
            strip = make_strip(frames)
            strip_rel = f'assets/sprites/enemies/bandit_commander/bandit_commander_{name}_{dr}.png'
            strip.save(ROOT / 'client' / strip_rel)
            strip.save(PREVIEW_DIR / 'strips' / f'{name}_{dr}.png')
        total += len(frames_r)
        meta['animations'].append({
            'name': name, 'fps': spec['fps'], 'loop': spec['loop'], 'frames': len(frames_r),
            'strip_right': f'strips/{name}_right.png', 'strip_left': f'strips/{name}_left.png',
        })
        tres_info.append((f'{name}_right', 'right', spec['fps'], spec['loop'], len(frames_r),
                          f'assets/sprites/enemies/bandit_commander/bandit_commander_{name}_right.png'))
        tres_info.append((f'{name}_left', 'left', spec['fps'], spec['loop'], len(frames_r),
                          f'assets/sprites/enemies/bandit_commander/bandit_commander_{name}_left.png'))

    (RUNTIME_DIR / 'bandit_commander_meta.json').write_text(json.dumps(meta, indent=2) + '\n')
    (PREVIEW_DIR / 'bandit_commander_meta.json').write_text(json.dumps(meta, indent=2) + '\n')
    (RUNTIME_DIR / 'bandit_commander_frames.tres').write_text(build_tres(tres_info))

    tpl = SRC_DIR / 'preview_template.html'
    if tpl.exists():
        (PREVIEW_DIR / 'index.html').write_text(tpl.read_text())

    # copy the preview next to the exported web build (if it exists)
    web_dir = ROOT / 'client' / 'build' / 'web'
    if web_dir.is_dir():
        if WEB_PREVIEW_DIR.exists():
            shutil.rmtree(WEB_PREVIEW_DIR)
        shutil.copytree(PREVIEW_DIR, WEB_PREVIEW_DIR)
        print('preview copied to', WEB_PREVIEW_DIR)

    print(f'frames: {total} right-facing (+{total} mirrored left)')
    print(f'animations: {len(table)} x2 directions = {len(tres_info)} SpriteFrames animations')
    print('runtime dir:', RUNTIME_DIR)
    print('preview dir:', PREVIEW_DIR)


if __name__ == '__main__':
    main()
