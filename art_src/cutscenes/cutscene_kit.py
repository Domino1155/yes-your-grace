"""Shared renderer for the Yes, Your Grace! story cutscenes (Ogg Theora, 640 x 360).

A cutscene is a list of shots. Each shot shows a pixel-art panel from
art_src/cutscenes/panels/*.jpg (or the main-menu castle art) and animates it at
the game's logical resolution (640 x 360, 15 fps): slow push-in / pan motion, a
location label, story captions in a band at the bottom, crossfades between
shots, an optional title card and a short fade in / out. Frames are piped to
ffmpeg (libtheora) to make a silent video; the game plays game music over it.

Shot dictionary keys:
  kind      'panel' (default) or 'title' (panel darkened behind a title card)
  start/end absolute seconds
  panel     file name in art_src/cutscenes/panels
  z         (zoom at shot start, zoom at shot end); 1.0 = panel fills the frame
  c         (cx, cy, cx, cy) look-at point at start / end, 0..1 of the panel
  label     optional gold location label in the top-left corner
  captions  [(from, to, text), ...] absolute seconds; text is wrapped to 1-2
            lines (16 px, or 12 px when longer)
  title     for kind 'title': dict(small, big, logo, y_small, y_big, y_line, veil)

Usage (from a make_*.py script):
  Cutscene(SHOTS, review_times, out_video, review_path).build()
"""
from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
PANEL_DIR = Path(__file__).resolve().parent / 'panels'
UI_DIR = ROOT / 'client' / 'assets' / 'sprites' / 'ui'
FONT_DIR = ROOT / 'client' / 'assets' / 'fonts' / 'silkscreen'

W, H, FPS = 640, 360, 15

# Game UI palette (client/src/core/ui_kit.gd).
COL_BG = (7, 13, 24)
COL_GOLD = (226, 184, 91)
COL_GOLD_LIGHT = (255, 230, 168)
COL_GOLD_DEEP = (155, 106, 46)
COL_BORDER = (43, 66, 100)
COL_CREAM = (244, 232, 207)
COL_SHADOW = (3, 6, 12)

XFADE = 0.5       # crossfade seconds between shots
FADE_IN = 0.6
FADE_OUT = 0.8

FONT_CAP = ImageFont.truetype(str(FONT_DIR / 'Silkscreen-Bold.ttf'), 16)
FONT_CAP_SMALL = ImageFont.truetype(str(FONT_DIR / 'Silkscreen-Bold.ttf'), 12)
FONT_LABEL = ImageFont.truetype(str(FONT_DIR / 'Silkscreen-Bold.ttf'), 12)
FONT_TITLE_SMALL = ImageFont.truetype(str(FONT_DIR / 'Silkscreen-Bold.ttf'), 16)
FONT_TITLE_BIG = ImageFont.truetype(str(FONT_DIR / 'Silkscreen-Bold.ttf'), 32)

CLOUD_W, CLOUD_H = 960, 236


# --- text helpers --------------------------------------------------------------

def _text_pos(fnt: ImageFont.FreeTypeFont, text: str, top: float, center: bool = True, x: float = 0.0):
    """Top-left draw position so that the visible pixel box starts at `top`."""
    bb = fnt.getbbox(text)
    w, h = bb[2] - bb[0], bb[3] - bb[1]
    left = (W / 2.0 - w / 2.0) if center else x
    return left - bb[0], top - bb[1], w, h


def _wrap(text: str, fnt: ImageFont.FreeTypeFont, max_w: float) -> list[str]:
    words = text.split()
    lines: list[str] = []
    cur = ''
    for word in words:
        cand = word if not cur else cur + ' ' + word
        if fnt.getlength(cand) <= max_w or not cur:
            cur = cand
        else:
            lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    return lines


def _draw_text(draw: ImageDraw.ImageDraw, pos, text: str, fnt, color, alpha: float, shadow: int = 2) -> None:
    x, y = pos
    a = int(round(255 * max(0.0, min(1.0, alpha))))
    if shadow > 0:
        draw.text((x + shadow, y + shadow), text, font=fnt, fill=COL_SHADOW + (a,))
    draw.text((x, y), text, font=fnt, fill=color + (a,))


def _with_alpha(img: Image.Image, alpha: float) -> Image.Image:
    import numpy as np
    arr = np.asarray(img).astype(np.float32)
    arr[:, :, 3] *= alpha
    return Image.fromarray(arr.clip(0, 255).astype(np.uint8), 'RGBA')


# --- frame pieces ---------------------------------------------------------------

def _panel_frame(src: Image.Image, z: float, cx: float, cy: float) -> Image.Image:
    sw, sh = src.size
    ch = sh / z
    cw = ch * W / H
    if cw > sw:
        cw = sw
        ch = cw * H / W
    x0 = min(max(0.0, cx * sw - cw / 2.0), sw - cw)
    y0 = min(max(0.0, cy * sh - ch / 2.0), sh - ch)
    return src.resize((W, H), Image.LANCZOS, box=(x0, y0, x0 + cw, y0 + ch))


def _motion(shot: dict, local: float):
    dur = shot['end'] - shot['start']
    k = min(1.0, max(0.0, local / dur))
    z = shot['z'][0] + (shot['z'][1] - shot['z'][0]) * k
    c = shot['c']
    cx = c[0] + (c[2] - c[0]) * k
    cy = c[1] + (c[3] - c[1]) * k
    return z, cx, cy


def _caption_layer(shot: dict, t: float) -> Image.Image | None:
    layer = None
    for a, b, text in shot['captions']:
        if t <= a - 0.01 or t >= b + 0.01:
            continue
        al = max(0.0, min(1.0, (t - a) / 0.25)) * max(0.0, min(1.0, (b - t) / 0.25))
        if al <= 0.01:
            continue
        fnt, lh, text_h = FONT_CAP, 21, 16
        lines = _wrap(text, fnt, 556.0)
        if len(lines) > 2:
            fnt, lh, text_h = FONT_CAP_SMALL, 15, 12
            lines = _wrap(text, fnt, 556.0)
        if layer is None:
            layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        band_top = 282
        d.rectangle((0, band_top, W, H), fill=COL_BG + (int(196 * al),))
        d.line((0, band_top, W, band_top), fill=COL_GOLD_DEEP + (int(255 * al),))
        d.line((0, band_top + 1, W, band_top + 1), fill=COL_BORDER + (int(170 * al),))
        total_h = (len(lines) - 1) * lh + text_h
        top = band_top + (H - band_top - total_h) // 2
        for i, line in enumerate(lines):
            px, py, _w, _h = _text_pos(fnt, line, top + i * lh, center=True)
            _draw_text(d, (px, py), line, fnt, COL_CREAM, al, 2)
    return layer


def _label_layer(shot: dict, local: float) -> Image.Image | None:
    label = str(shot.get('label', ''))
    if label == '':
        return None
    dur = shot['end'] - shot['start']
    al = max(0.0, min(1.0, local / 0.4)) * max(0.0, min(1.0, (dur - local) / 0.3))
    if al <= 0.01:
        return None
    layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    px, py, w, h = _text_pos(FONT_LABEL, label, 24, center=False, x=24)
    d.rectangle((10, 16, px + w + 8, py + h + 8), fill=COL_BG + (int(170 * al),))
    d.line((10, 16, px + w + 8, 16), fill=COL_GOLD_DEEP + (int(200 * al),))
    d.polygon([(15, 24 + h // 2), (18, 21 + h // 2), (21, 24 + h // 2), (18, 27 + h // 2)], fill=COL_GOLD + (int(255 * al),))
    _draw_text(d, (px + 2, py), label, FONT_LABEL, COL_GOLD, al, 1)
    return layer


# --- renderer -------------------------------------------------------------------

class Cutscene:
    def __init__(self, shots: list[dict], review_times: list[float], out_video: str | Path, review_path: str | Path):
        self.shots = shots
        self.total = shots[-1]['end']
        self.review_times = review_times
        self.out_video = Path(out_video)
        self.review_path = Path(review_path)
        self.panels: dict[str, Image.Image] = {}
        for shot in shots:
            name = shot.get('panel')
            if name and name not in self.panels:
                self.panels[name] = Image.open(PANEL_DIR / name).convert('RGB')
        self.logo = None
        if any(shot.get('title', {}).get('logo') for shot in shots):
            logo = Image.open(UI_DIR / 'menu_logo.png').convert('RGBA')
            self.logo = logo.resize((logo.width * 2, logo.height * 2), Image.NEAREST)
        self.sky = self.backdrop = self.cloud_far = self.cloud_near = None
        if any(shot['kind'] == 'castle' for shot in shots):
            self.sky = Image.open(UI_DIR / 'menu_sky.png').convert('RGB')
            self.backdrop = Image.open(UI_DIR / 'menu_backdrop.png').convert('RGBA')
            clouds = Image.open(UI_DIR / 'menu_clouds.png').convert('RGBA')
            self.cloud_far = _with_alpha(clouds, 0.55)
            self.cloud_near = _with_alpha(clouds, 0.88)

    def _castle_frame(self, t: float) -> Image.Image:
        """The main-menu castle art with the two drifting cloud layers."""
        base = self.sky.convert('RGBA')
        for layer, offset, y in ((self.cloud_far, t * 5.0 + 120.0, -26), (self.cloud_near, t * 9.0 + 380.0, 0)):
            strip = Image.new('RGBA', (W, H), (0, 0, 0, 0))
            x = -int(offset % CLOUD_W)
            while x < W:
                strip.alpha_composite(layer, (x, y))
                x += CLOUD_W
            base = Image.alpha_composite(base, strip)
        base = Image.alpha_composite(base, self.backdrop)
        return base.convert('RGB')

    def _title_layer(self, shot: dict, local: float) -> Image.Image:
        """Darken the panel and draw the title card (optional logo, small line, big line)."""
        spec = shot['title']
        layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        # dim veil (also fades in after the crossfade)
        al = max(0.0, min(1.0, local / 0.4))
        d.rectangle((0, 0, W, H), fill=COL_BG + (int(spec.get('veil', 192) * al),))
        if spec.get('logo') and self.logo is not None:
            layer.alpha_composite(self.logo, (68, 18))
        small = str(spec.get('small', ''))
        if small:
            px, py, _w, _h = _text_pos(FONT_TITLE_SMALL, small, spec.get('y_small', 268), center=True)
            _draw_text(d, (px, py), small, FONT_TITLE_SMALL, COL_GOLD, al, 2)
        big = str(spec.get('big', ''))
        if big:
            y_big = spec.get('y_big', 290)
            y_line = spec.get('y_line', y_big - 4)
            if y_line:
                d.line((150, y_line, 490, y_line), fill=COL_GOLD_DEEP + (int(220 * al),))
            px, py, _w, _h = _text_pos(FONT_TITLE_BIG, big, y_big, center=True)
            _draw_text(d, (px, py), big, FONT_TITLE_BIG, COL_GOLD_LIGHT, al, 3)
        return layer

    def _render_shot(self, shot: dict, t_abs: float) -> Image.Image:
        local = t_abs - shot['start']
        if shot['kind'] == 'castle':
            base = self._castle_frame(max(0.0, local)).convert('RGBA')
        elif shot['kind'] == 'title':
            z, cx, cy = _motion(shot, local)
            base = _panel_frame(self.panels[shot['panel']], z, cx, cy).convert('RGBA')
            base = Image.alpha_composite(base, self._title_layer(shot, max(0.0, local)))
        else:
            z, cx, cy = _motion(shot, local)
            base = _panel_frame(self.panels[shot['panel']], z, cx, cy).convert('RGBA')
        cap = _caption_layer(shot, t_abs)
        if cap is not None:
            base = Image.alpha_composite(base, cap)
        lab = _label_layer(shot, max(0.0, local))
        if lab is not None:
            base = Image.alpha_composite(base, lab)
        return base

    def frame_at(self, t: float) -> Image.Image:
        """Final RGB frame for time t (seconds)."""
        idx = 0
        for i, shot in enumerate(self.shots):
            if t >= shot['start'] - XFADE / 2.0:
                idx = i
        shot = self.shots[idx]
        frame = self._render_shot(shot, t)
        if idx > 0 and t < shot['start'] + XFADE / 2.0:
            prev = self._render_shot(self.shots[idx - 1], t)
            w = (t - (shot['start'] - XFADE / 2.0)) / XFADE
            frame = Image.blend(prev, frame, max(0.0, min(1.0, w)))
        rgb = frame.convert('RGB')
        bg = Image.new('RGB', (W, H), COL_BG)
        if t < FADE_IN:
            rgb = Image.blend(bg, rgb, max(0.0, t / FADE_IN))
        if t > self.total - FADE_OUT:
            rgb = Image.blend(bg, rgb, max(0.0, (self.total - t) / FADE_OUT))
        return rgb

    # --- outputs ---------------------------------------------------------------

    def write_review(self) -> None:
        tile_w, tile_h = 320, 180
        cols = 4
        rows = (len(self.review_times) + cols - 1) // cols
        sheet = Image.new('RGB', (cols * tile_w, rows * tile_h), COL_BG)
        for i, t in enumerate(self.review_times):
            thumb = self.frame_at(t).resize((tile_w, tile_h), Image.LANCZOS)
            sheet.paste(thumb, ((i % cols) * tile_w, (i // cols) * tile_h))
        self.review_path.parent.mkdir(parents=True, exist_ok=True)
        sheet.save(self.review_path)
        print('review sheet:', self.review_path, sheet.size)

    def write_video(self) -> None:
        total_frames = int(round(self.total * FPS))
        self.out_video.parent.mkdir(parents=True, exist_ok=True)
        cmd = [
            _ffmpeg_exe(), '-y', '-loglevel', 'error',
            '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-',
            '-c:v', 'libtheora', '-q:v', str(video_quality()), '-g:v', '64', '-pix_fmt', 'yuv420p',
            str(self.out_video),
        ]
        proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)
        assert proc.stdin is not None
        for n in range(total_frames):
            frame = self.frame_at(n / float(FPS))
            proc.stdin.write(frame.tobytes())
            if n % 75 == 0:
                print(f'frame {n}/{total_frames}', flush=True)
        proc.stdin.close()
        code = proc.wait()
        if code != 0:
            raise SystemExit(f'ffmpeg failed with exit code {code}')
        size_kb = self.out_video.stat().st_size / 1024.0
        print(f'video: {self.out_video}  {total_frames} frames  {self.total:.1f} s  {size_kb:.0f} KB')

    def build(self) -> None:
        if '--review-only' not in sys.argv:
            self.write_video()
        self.write_review()


def _ffmpeg_exe() -> str:
    exe = os.environ.get('FFMPEG', '')
    if exe and Path(exe).exists():
        return exe
    try:
        import imageio_ffmpeg  # type: ignore
        return imageio_ffmpeg.get_ffmpeg_exe()
    except Exception:
        return 'ffmpeg'


def video_quality() -> int:
    """Theora quality 1..10 (docs: 6 is a good compromise)."""
    for arg in sys.argv[1:]:
        if arg.startswith('--q='):
            return max(1, min(10, int(arg[4:])))
    return 6
