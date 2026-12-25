#!/usr/bin/env python3
"""Mission 4 enemy sprite sets: palette-variant copies of existing sets.

Creates four new SpriteFrames sets under client/assets/sprites/enemies/ by
copying an existing set's PNG strips + .tres + _meta.json and remapping the
palette (HSV rules per target), then renames every file to the new enemy id:

  petrified_guardian <- bandit_brute      (pale marble, gold trim, dark emerald cloth)
  gorgon_stalker     <- merc_crossbowman  (jade green scales, gold trim, dark emerald cloth)
  petrified_sentinel <- merc_halberdier   (pale marble, gold trim, dark emerald cloth)
  thyria             <- rusk              (pale stone skin, emerald tail and cloth, bright gold armour)

Run from the repo root:  python3 art_src/m4_export.py
Then let Godot import the new PNGs:
  godot --headless --path client --import
Also writes art_src/m4_preview.png (source vs variant idle frames).
"""
from __future__ import annotations

import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENEMIES_DIR = os.path.join(ROOT, "client", "assets", "sprites", "enemies")

# Recolor rules: (hue_lo, hue_hi, sat_min, val_min, val_max, target_hue, sat_mul, val_mul)
# Hue is 0..1 and wraps (lo > hi means the range crosses 1.0). target_hue None
# keeps the original hue. Ranges are checked in order; first match wins.
STONE_RULES = [
    # Bright gold buckles / trim -> brighter gold.
    (0.095, 0.14, 0.52, 0.62, 1.0, None, 1.25, 1.08),
    # Warm skin and leather (browns) -> pale marble.
    (0.0, 0.095, 0.24, 0.15, 0.60, 0.58, 0.12, 1.70),
    # Olive cloth -> dark emerald.
    (0.095, 0.22, 0.15, 0.10, 0.60, 0.44, 0.50, 0.52),
    # Dark red cloth -> deep emerald (wraps around hue 1.0).
    (0.90, 0.02, 0.40, 0.25, 0.95, 0.44, 0.62, 0.52),
    (0.90, 1.0, 0.40, 0.05, 1.0, 0.44, 0.55, 0.55),
    (0.0, 0.05, 0.40, 0.05, 0.25, 0.44, 0.55, 0.70),
    # Cold steel -> pale marble.
    (0.50, 0.72, 0.15, 0.10, 1.0, 0.58, 0.14, 1.15),
]

GORGON_RULES = [
    # Gold trim -> brighter gold.
    (0.095, 0.14, 0.50, 0.55, 1.0, None, 1.20, 1.05),
    # Warm skin and leather -> jade green scales.
    (0.0, 0.095, 0.22, 0.12, 0.62, 0.40, 0.62, 0.88),
    # Olive cloth -> dark emerald.
    (0.095, 0.22, 0.14, 0.08, 0.62, 0.46, 0.50, 0.48),
    # Dark red cloth -> deep emerald.
    (0.90, 0.02, 0.38, 0.20, 0.98, 0.46, 0.60, 0.50),
    # Steel -> dark bronze-green.
    (0.48, 0.72, 0.10, 0.06, 1.0, 0.42, 0.35, 0.62),
]

THYRIA_RULES = [
    # Gold armour trim and glow -> bright gold.
    (0.08, 0.14, 0.42, 0.50, 1.0, 0.125, 1.30, 1.15),
    # Pale warlord skin -> pale stone.
    (0.02, 0.085, 0.22, 0.18, 0.58, 0.56, 0.14, 1.80),
    # Royal violet cloak -> emerald green.
    (0.68, 0.82, 0.30, 0.05, 1.0, 0.44, 0.75, 0.55),
    # Steel armour -> dark emerald.
    (0.48, 0.68, 0.10, 0.05, 1.0, 0.45, 0.55, 0.52),
    # Red cloth -> emerald.
    (0.90, 0.02, 0.40, 0.15, 1.0, 0.44, 0.65, 0.50),
]

VARIANTS = {
    "petrified_guardian": {"source": "bandit_brute", "rules": STONE_RULES},
    "gorgon_stalker": {"source": "merc_crossbowman", "rules": GORGON_RULES},
    "petrified_sentinel": {"source": "merc_halberdier", "rules": STONE_RULES},
    "thyria": {"source": "rusk", "rules": THYRIA_RULES},
}


def rgb_to_hsv(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = rgb.max(axis=-1)
    mn = rgb.min(axis=-1)
    d = mx - mn
    v = mx
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0.0)
    mask = d > 1e-6
    dd = np.maximum(d, 1e-6)
    rc = np.where(mask, (mx - r) / dd, 0.0)
    gc = np.where(mask, (mx - g) / dd, 0.0)
    bc = np.where(mask, (mx - b) / dd, 0.0)
    h = np.where(mx == r, bc - gc, np.where(mx == g, 2.0 + rc - bc, 4.0 + gc - rc))
    h = np.where(mask, (h / 6.0) % 1.0, 0.0)
    return h, s, v


def hsv_to_rgb(h: np.ndarray, s: np.ndarray, v: np.ndarray) -> np.ndarray:
    h6 = (h % 1.0) * 6.0
    i = np.floor(h6).astype(np.int32) % 6
    f = h6 - np.floor(h6)
    p = v * (1.0 - s)
    q = v * (1.0 - f * s)
    t = v * (1.0 - (1.0 - f) * s)
    out = np.zeros(h.shape + (3,), dtype=np.float32)
    choices = [(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]
    for k, (rr, gg, bb) in enumerate(choices):
        m = i == k
        out[..., 0] = np.where(m, rr, out[..., 0])
        out[..., 1] = np.where(m, gg, out[..., 1])
        out[..., 2] = np.where(m, bb, out[..., 2])
    return out


def apply_rules(img: Image.Image, rules: list[tuple]) -> Image.Image:
    arr = np.asarray(img.convert("RGBA")).astype(np.float32) / 255.0
    rgb = arr[..., :3]
    alpha = arr[..., 3]
    h, s, v = rgb_to_hsv(rgb)
    nh, ns, nv = h.copy(), s.copy(), v.copy()
    unassigned = alpha > 0.0
    for lo, hi, sat_min, val_min, val_max, target_hue, sat_mul, val_mul in rules:
        if lo <= hi:
            in_hue = (h >= lo) & (h <= hi)
        else:
            in_hue = (h >= lo) | (h <= hi)
        hit = unassigned & in_hue & (s >= sat_min) & (v >= val_min) & (v <= val_max)
        if not hit.any():
            continue
        if target_hue is not None:
            nh = np.where(hit, target_hue, nh)
        ns = np.where(hit, np.clip(s * sat_mul, 0.0, 1.0), ns)
        nv = np.where(hit, np.clip(v * val_mul, 0.0, 1.0), nv)
        unassigned &= ~hit
    out_rgb = hsv_to_rgb(nh, ns, nv)
    res = np.concatenate([np.clip(out_rgb, 0.0, 1.0), alpha[..., None]], axis=-1)
    return Image.fromarray((res * 255.0 + 0.5).astype(np.uint8), "RGBA")


def export_variant(new_id: str, cfg: dict, preview_rows: list) -> None:
    src_id = cfg["source"]
    src_dir = os.path.join(ENEMIES_DIR, src_id)
    dst_dir = os.path.join(ENEMIES_DIR, new_id)
    os.makedirs(dst_dir, exist_ok=True)
    # Remove old imported leftovers so a re-run starts clean.
    for old in os.listdir(dst_dir):
        os.remove(os.path.join(dst_dir, old))
    made = 0
    for fname in sorted(os.listdir(src_dir)):
        if fname.endswith(".import"):
            continue
        src_path = os.path.join(src_dir, fname)
        if fname.endswith(".png"):
            new_name = fname.replace(src_id + "_", new_id + "_", 1)
            with Image.open(src_path) as im:
                out = apply_rules(im, cfg["rules"])
            out.save(os.path.join(dst_dir, new_name))
            if fname == src_id + "_idle_right.png":
                with Image.open(src_path) as im:
                    src_img = im.convert("RGBA")
                preview_rows.append((new_id, src_id, src_img, out))
            made += 1
        elif fname.endswith(".tres") or fname.endswith(".json"):
            new_name = fname.replace(src_id, new_id)
            text = open(src_path, "r", encoding="utf-8").read()
            text = text.replace("enemies/%s/%s_" % (src_id, src_id), "enemies/%s/%s_" % (new_id, new_id))
            if fname.endswith(".json"):
                meta = json.loads(text)
                meta["enemy"] = new_id
                text = json.dumps(meta, indent=2) + "\n"
            open(os.path.join(dst_dir, new_name), "w", encoding="utf-8").write(text)
            made += 1
    print("exported %s <- %s (%d files)" % (new_id, src_id, made))


def write_preview(rows: list) -> None:
    if not rows:
        return
    cell_w, cell_h = 224, 192
    width = cell_w * 2
    sheet = Image.new("RGBA", (width, cell_h * len(rows)), (24, 28, 38, 255))
    for i, (_new_id, _src_id, src_img, variant) in enumerate(rows):
        for col, img in enumerate((src_img, variant)):
            frame = img.crop((0, 0, min(cell_w, img.width), min(cell_h, img.height)))
            if frame.width < 200:
                frame = frame.resize((frame.width * 2, frame.height * 2), Image.NEAREST)
            sheet.alpha_composite(frame, (col * cell_w + 8, i * cell_h + 8))
    out_path = os.path.join(ROOT, "art_src", "m4_preview.png")
    sheet.save(out_path)
    print("preview:", out_path)


def main() -> int:
    rows: list = []
    for new_id, cfg in VARIANTS.items():
        export_variant(new_id, cfg, rows)
    write_preview(rows)
    return 0


if __name__ == "__main__":
    sys.exit(main())
