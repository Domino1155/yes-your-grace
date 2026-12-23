#!/usr/bin/env python3
"""Mission 2 enemy sprite sets: palette-variant copies of existing sets.

Creates three new SpriteFrames sets under client/assets/sprites/enemies/ by
copying an existing set's PNG strips + .tres + _meta.json and remapping the
palette (HSV rules per target), then renames every file to the new enemy id:

  kael_vorn         <- rusk              (Iron Warlord: violet cloak, pale skin)
  merc_halberdier   <- bandit_commander  (steel-blue tabard, silver trim)
  merc_crossbowman  <- bandit_archer     (dark navy hood / mercenary colours)

Run from the repo root:  python3 art_src/m2_export.py
Then let Godot import the new PNGs:
  godot --headless --path client --import
Also writes art_src/m2_preview.png (source vs variant idle frames).
"""
from __future__ import annotations

import json
import os
import re
import shutil
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENEMIES_DIR = os.path.join(ROOT, "client", "assets", "sprites", "enemies")

# Recolor rules: (hue_lo, hue_hi, sat_min, val_min, val_max, target_hue, sat_mul, val_mul)
# Hue is 0..1 and wraps (lo > hi means the range crosses 1.0). target_hue None
# keeps the original hue. Ranges are checked in order; first match wins.
VARIANTS = {
    "kael_vorn": {
        "source": "rusk",
        "rules": [
            # Deep red cloak -> royal violet.
            (0.93, 0.035, 0.45, 0.10, 1.0, 0.735, 0.90, 0.92),
            # Warm skin -> pale, cold warlord skin.
            (0.025, 0.085, 0.38, 0.55, 1.0, None, 0.34, 1.06),
            # Steel armour -> darker, bluer iron.
            (0.50, 0.72, 0.10, 0.20, 1.0, 0.615, 1.10, 0.86),
            # Crimson accents -> same violet family.
            (0.90, 0.99, 0.25, 0.05, 1.0, 0.75, 0.85, 0.85),
        ],
    },
    "merc_halberdier": {
        "source": "bandit_commander",
        "rules": [
            # Red tabard and plume -> mercenary steel blue.
            (0.93, 0.04, 0.30, 0.05, 1.0, 0.595, 0.72, 0.88),
            # Yellow gold trim -> cold silver.
            (0.09, 0.18, 0.35, 0.05, 1.0, 0.60, 0.30, 1.05),
            # Warm skin -> weathered tan.
            (0.03, 0.09, 0.30, 0.55, 1.0, None, 0.80, 0.95),
        ],
    },
    "merc_crossbowman": {
        "source": "bandit_archer",
        "rules": [
            # Dark olive hood pixels -> deep navy hood (low-saturation greens).
            (0.125, 0.20, 0.10, 0.10, 0.60, 0.625, 2.2, 1.15),
            # Brighter greens -> navy.
            (0.18, 0.46, 0.18, 0.05, 1.0, 0.625, 0.55, 0.72),
            # Red scarf -> dark charcoal.
            (0.93, 0.05, 0.35, 0.05, 1.0, None, 0.25, 0.62),
            # Yellow leather -> cold brown-grey.
            (0.09, 0.17, 0.35, 0.05, 1.0, None, 0.50, 0.92),
        ],
    },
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
                preview_rows.append((new_id, src_id, new_name, out))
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
    width = len(rows) * cell_w
    sheet = Image.new("RGBA", (width, cell_h * 2), (24, 28, 38, 255))
    for i, (new_id, src_id, new_name, variant) in enumerate(rows):
        src_img = Image.open(os.path.join(ENEMIES_DIR, src_id, src_id + "_idle_right.png")).convert("RGBA")
        sheet.alpha_composite(src_img.crop((0, 0, cell_w, cell_h)), (i * cell_w, 0))
        sheet.alpha_composite(variant.crop((0, 0, cell_w, cell_h)), (i * cell_w, cell_h))
    out_path = os.path.join(ROOT, "art_src", "m2_preview.png")
    # Scale down to a compact comparison sheet (one idle frame, source row on top).
    small = sheet.resize((width // 2, cell_h), Image.LANCZOS)
    small.save(out_path)
    print("preview:", out_path)


def main() -> int:
    rows: list = []
    for new_id, cfg in VARIANTS.items():
        export_variant(new_id, cfg, rows)
    write_preview(rows)
    return 0


if __name__ == "__main__":
    sys.exit(main())
