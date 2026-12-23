"""Realmbreakers — Archer export: frames, mirrored strips, Godot SpriteFrames, preview data.

Outputs
-------
art_src/archer/frames/{right,left}/{anim}_{i}.png    master frames (96x96)
client/assets/sprites/heroes/archer/archer_{anim}_{right,left}.png   runtime strips
    (aim strips with more than MAX_CHUNK_FRAMES frames are split into
    _2, _3, ... chunk textures, each referenced by the same animation)
client/assets/sprites/heroes/archer/archer_meta.json                 animation metadata
client/assets/sprites/heroes/archer/archer_frames.tres               Godot SpriteFrames
art_src/archer/preview/                                              static preview page
client/build/web/preview/archer/                                     copy for the live preview URL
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
import archer_anims as AA

SRC_DIR = Path(__file__).resolve().parent
FRAMES_DIR = SRC_DIR / 'frames'
RUNTIME_DIR = ROOT / 'client' / 'assets' / 'sprites' / 'heroes' / 'archer'
PREVIEW_DIR = SRC_DIR / 'preview'
WEB_PREVIEW_DIR = ROOT / 'client' / 'build' / 'web' / 'preview' / 'archer'

# Godot animation names per base animation (suffix _right / _left is added).
TRES_NAMES = {
    'idle': 'idle',
    'run': 'run',
    'jump': 'jump',
    'fall': 'fall',
    'land': 'land',
    'aim_up': 'aim_up',
    'attack_primary': 'attack_primary',
    'attack_primary_up': 'attack_primary_up',
    'ability_volley': 'ability_volley',
    'hurt': 'hurt',
    'knockdown': 'knockdown',
    'downed': 'downed',
    'revive': 'revive',
    'heal': 'heal',
    'victory': 'victory',
    'block': 'block',
    'dash': 'dash',
    'aim_idle': 'aim_idle',
    'aim_run': 'aim_run',
    'aim_jump': 'aim_jump',
    'aim_fall': 'aim_fall',
    'aim_land': 'aim_land',
    'aim_block': 'aim_block',
    'aim_dash': 'aim_dash',
    'aim_attack_primary': 'aim_attack_primary',
    'aim_ability_volley': 'aim_ability_volley',
}

# Max frames per runtime strip texture: 52 * 96 = 4992 px wide.
MAX_CHUNK_FRAMES = 52


def make_strip(frames):
    strip = Image.new('RGBA', (pk.W * len(frames), pk.H), (0, 0, 0, 0))
    for i, im in enumerate(frames):
        strip.paste(im, (i * pk.W, 0))
    return strip


def build_tres(anim_info):
    """anim_info: list of dicts {name, fps, loop, chunks: [(rel, start, count)]}.
    Each chunk is one strip texture holding `count` consecutive frames starting
    at frame index `start`."""
    ext_lines = []
    sub_lines = []
    anim_lines = []
    ext_ids = {}
    for info in anim_info:
        name = info['name']
        frames = []
        frame_index = 0
        for rel, _start, count in info['chunks']:
            if rel not in ext_ids:
                ext_ids[rel] = f'ext_{len(ext_ids) + 1}'
                ext_lines.append(f'[ext_resource type="Texture2D" path="res://{rel}" id="{ext_ids[rel]}"]')
            for j in range(count):
                sub_id = f'AtlasTexture_{name}_{frame_index}'
                sub_lines.append(
                    f'[sub_resource type="AtlasTexture" id="{sub_id}"]\n'
                    f'atlas = ExtResource("{ext_ids[rel]}")\n'
                    f'region = Rect2({j * pk.W}, 0, {pk.W}, {pk.H})\n'
                )
                frames.append(f'{{\n"duration": 1.0,\n"texture": SubResource("{sub_id}")\n}}')
                frame_index += 1
        anim_lines.append(
            '{\n"frames": [' + ', '.join(frames) + '],\n'
            f'"loop": {"true" if info["loop"] else "false"},\n'
            f'"name": &"{name}",\n'
            f'"speed": {float(info["fps"])}\n}}'
        )
    steps = len(ext_lines) + len(sub_lines) + 1
    out = [f'[gd_resource type="SpriteFrames" load_steps={steps} format=3]\n']
    out.append('\n'.join(ext_lines))
    out.append('\n'.join(sub_lines))
    out.append('[resource]\nanimations = [' + ', '.join(anim_lines) + ']\n')
    return '\n'.join(out)


def main():
    table = AA.anim_table()
    table.update(AA.aim_table())
    FRAMES_DIR.mkdir(parents=True, exist_ok=True)
    RUNTIME_DIR.mkdir(parents=True, exist_ok=True)
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    (PREVIEW_DIR / 'strips').mkdir(exist_ok=True)

    meta = {'hero': 'archer', 'cell': pk.W, 'fps_default': 10, 'animations': []}
    tres_info = []
    total = 0
    for base, spec in table.items():
        frames_r = spec['build']()
        frames_l = [im.transpose(Image.FLIP_LEFT_RIGHT) for im in frames_r]
        name = TRES_NAMES.get(base, base)
        dirs = int(spec.get('dirs', 1))
        sides_chunks = {}
        for dr, frames in (('right', frames_r), ('left', frames_l)):
            d = FRAMES_DIR / dr
            d.mkdir(exist_ok=True)
            for i, im in enumerate(frames):
                im.save(d / f'{name}_{i}.png')
            make_strip(frames).save(PREVIEW_DIR / 'strips' / f'{name}_{dr}.png')
            chunks = []
            for c0 in range(0, len(frames), MAX_CHUNK_FRAMES):
                part = frames[c0:c0 + MAX_CHUNK_FRAMES]
                suffix = '' if c0 == 0 else f'_{c0 // MAX_CHUNK_FRAMES + 1}'
                rel = f'assets/sprites/heroes/archer/archer_{name}_{dr}{suffix}.png'
                make_strip(part).save(ROOT / 'client' / rel)
                chunks.append((rel, c0, len(part)))
            sides_chunks[dr] = chunks
        total += len(frames_r)
        anim_meta = {
            'name': name, 'fps': spec['fps'], 'loop': spec['loop'], 'frames': len(frames_r),
            'strip_right': f'strips/{name}_right.png', 'strip_left': f'strips/{name}_left.png',
        }
        if dirs > 1:
            anim_meta['dirs'] = dirs
            anim_meta['angles'] = list(spec.get('angles', ()))
            anim_meta['frameOrder'] = 'loop_frame_major'
        meta['animations'].append(anim_meta)
        for dr in ('right', 'left'):
            tres_info.append({'name': f'{name}_{dr}', 'fps': spec['fps'], 'loop': spec['loop'],
                              'chunks': sides_chunks[dr]})

    (RUNTIME_DIR / 'archer_meta.json').write_text(json.dumps(meta, indent=2) + '\n')
    (PREVIEW_DIR / 'archer_meta.json').write_text(json.dumps(meta, indent=2) + '\n')
    (RUNTIME_DIR / 'archer_frames.tres').write_text(build_tres(tres_info))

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
