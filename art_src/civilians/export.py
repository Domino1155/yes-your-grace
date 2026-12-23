"""Realmbreakers — Civilian (captured villager) export: frames, mirrored strips, Godot SpriteFrames, preview data.

Four roles (woodcutter, cook, scout, merchant), seven animations each.

Outputs (per role <role>)
--------------------------
art_src/civilians/frames/<role>/{right,left}/{anim}_{i}.png                                master frames (96x96)
client/assets/sprites/civilians/civilian_<role>/civilian_<role>_{anim}_{right,left}.png     runtime strips
client/assets/sprites/civilians/civilian_<role>/civilian_<role>_meta.json                   animation metadata
client/assets/sprites/civilians/civilian_<role>/civilian_<role>_frames.tres                 Godot SpriteFrames
art_src/civilians/preview/<role>/                                                           static preview page
client/build/web/preview/civilians/<role>/                                                 copy for the live preview URL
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
import civilian_draw as T
import civilian_anims as AA

SRC_DIR = Path(__file__).resolve().parent
FRAMES_DIR = SRC_DIR / 'frames'
RUNTIME_BASE = ROOT / 'client' / 'assets' / 'sprites' / 'civilians'
PREVIEW_BASE = SRC_DIR / 'preview'
WEB_PREVIEW_BASE = ROOT / 'client' / 'build' / 'web' / 'preview' / 'civilians'

ROLE_NAMES = {
    'woodcutter': 'Woodcutter',
    'cook': 'Cook',
    'scout': 'Scout',
    'merchant': 'Merchant',
}

ROLE_SUB = {
    'woodcutter': 'green flannel shirt and leather brace, brown beard, dark trousers, work boots',
    'cook': 'cream kerchief, rose dress, white apron and wooden spoon, bun',
    'scout': 'brown cap with cream feather, tan tunic, blue travelling cloak and scarf',
    'merchant': 'dark hat with burgundy band, ochre coat and waistcoat, cravat, coin purse',
}

# Game state shown on the sheet and in the preview.
STATES = {
    'tied_idle': 'Captured',
    'rope_hit': 'Rope damaged',
    'rope_break': 'Freed',
    'rescue_stand': 'Freed',
    'freed_idle': 'Waiting for interaction',
    'thank_you': 'Rewarded',
    'rescued_idle': 'Rewarded',
}

# civilians.json animation references -> this sprite set's animation names.
GAME_REFS = {
    'ropeState.idleAnimation': 'tied_idle',
    'ropeState.hitAnimation': 'rope_hit',
    'ropeState.breakAnimation': 'rope_break',
    'freedState.animation': 'rescue_stand',
    'freedState.indicatorAnimation': 'freed_idle',
    'rewardState.animation': 'thank_you',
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


def export_role(role):
    name = f'civilian_{role}'
    runtime_dir = RUNTIME_BASE / name
    preview_dir = PREVIEW_BASE / role
    frames_dir = FRAMES_DIR / role
    runtime_dir.mkdir(parents=True, exist_ok=True)
    preview_dir.mkdir(parents=True, exist_ok=True)
    (preview_dir / 'strips').mkdir(exist_ok=True)
    frames_dir.mkdir(parents=True, exist_ok=True)

    table = AA.anim_table(role)
    meta = {
        'enemy': name, 'type': 'captured_villager', 'role': role, 'spriteSet': f'npcs/civilians/{role}',
        'cell': pk.W, 'cellW': pk.W, 'cellH': pk.H, 'fps_default': 8,
        'anchor': {'x': 48, 'y': 88}, 'ropeHurtbox': {'w': 30, 'h': 52},
        'gameRefs': GAME_REFS, 'animations': [],
    }
    tres_info = []
    total = 0
    bounds = []
    for base, spec in table.items():
        frames_r = spec['build']()
        frames_l = [im.transpose(Image.FLIP_LEFT_RIGHT) for im in frames_r]
        for i, im in enumerate(frames_r):
            bb = im.getbbox()
            bounds.append((base, i, bb))
            if bb[0] <= 0 or bb[1] <= 0 or bb[2] >= pk.W or bb[3] >= pk.H:
                raise SystemExit(f'border touch: {role} {base} frame {i}: {bb}')
        for dr, frames in (('right', frames_r), ('left', frames_l)):
            d = frames_dir / dr
            d.mkdir(exist_ok=True)
            for i, im in enumerate(frames):
                im.save(d / f'{base}_{i}.png')
            strip = make_strip(frames)
            strip_rel = f'assets/sprites/civilians/{name}/{name}_{base}_{dr}.png'
            strip.save(ROOT / 'client' / strip_rel)
            strip.save(preview_dir / 'strips' / f'{base}_{dr}.png')
        total += len(frames_r)
        meta['animations'].append({
            'name': base, 'state': STATES.get(base, ''), 'fps': spec['fps'], 'loop': spec['loop'],
            'frames': len(frames_r), 'strip_right': f'strips/{base}_right.png', 'strip_left': f'strips/{base}_left.png',
        })
        tres_info.append((f'{base}_right', 'right', spec['fps'], spec['loop'], len(frames_r),
                          f'assets/sprites/civilians/{name}/{name}_{base}_right.png'))
        tres_info.append((f'{base}_left', 'left', spec['fps'], spec['loop'], len(frames_r),
                          f'assets/sprites/civilians/{name}/{name}_{base}_left.png'))

    (runtime_dir / f'{name}_meta.json').write_text(json.dumps(meta, indent=2) + '\n')
    (preview_dir / f'{name}_meta.json').write_text(json.dumps(meta, indent=2) + '\n')
    (runtime_dir / f'{name}_frames.tres').write_text(build_tres(tres_info))

    tpl = (SRC_DIR / 'preview_template.html').read_text()
    html = (tpl.replace('%%ROLE_NAME%%', ROLE_NAMES[role])
               .replace('%%SUB%%', ROLE_SUB[role])
               .replace('%%META_JSON%%', f'{name}_meta.json'))
    (preview_dir / 'index.html').write_text(html)

    web_dir = ROOT / 'client' / 'build' / 'web'
    if web_dir.is_dir():
        target = WEB_PREVIEW_BASE / role
        if target.exists():
            shutil.rmtree(target)
        shutil.copytree(preview_dir, target)

    bots = sorted({b[2][3] for b in bounds})
    tops = sorted({b[2][1] for b in bounds})
    print(f'{role}: {len(table)} anims x2 = {len(tres_info)} SpriteFrames anims, {total} frames (+{total} mirrored), '
          f'bottoms={bots} top-min={tops[0]}')


def main():
    for role in T.ROLE_IDS:
        export_role(role)
    print('runtime dir:', RUNTIME_BASE)
    print('preview dir:', PREVIEW_BASE)
    web_dir = ROOT / 'client' / 'build' / 'web'
    if web_dir.is_dir():
        print('web preview copied to', WEB_PREVIEW_BASE)


if __name__ == '__main__':
    main()
