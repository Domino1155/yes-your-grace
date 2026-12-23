"""Tiny pixel-art raster toolkit for the Realmbreakers hero sprite generator.

Everything is drawn directly on the 1x logical pixel grid (96x96 frame cells)
with crisp, thresholded shapes. No anti-aliasing, no blur, no scaling.

Coordinates used by the character code are (forward, height) in logical pixels
relative to the feet anchor: forward = +x (toward facing), height = up.
`grid()` converts them to frame pixel coordinates (x right, y down).
"""
from __future__ import annotations

import math

import numpy as np
from PIL import Image, ImageDraw

W = 224
H = 192
SS = 4  # supersample factor used only to threshold shape edges onto the pixel grid


def hexc(s: str) -> tuple[int, int, int]:
    s = s.lstrip('#')
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))


# ---------------------------------------------------------------------------
# Shape masks (boolean arrays of shape (H, W)); coordinates are frame pixels
# where integer (i, j) means the centre of pixel column i / row j.
# ---------------------------------------------------------------------------

def _raster_poly(points: list[tuple[float, float]]) -> np.ndarray:
    img = Image.new('L', (W * SS, H * SS), 0)
    dr = ImageDraw.Draw(img)
    pts = [((x + 0.5) * SS, (y + 0.5) * SS) for x, y in points]
    if len(pts) >= 3:
        dr.polygon(pts, fill=255)
    arr = np.asarray(img, dtype=np.uint8).reshape(H, SS, W, SS).mean(axis=(1, 3))
    return arr >= 128.0


def _raster_line(p0: tuple[float, float], p1: tuple[float, float], width: float) -> np.ndarray:
    """Crisp 1px+ line: pixels whose centre is within width/2 of the segment."""
    r = max(0.5, width * 0.5)
    x0, y0 = p0
    x1, y1 = p1
    xmin = max(0, int(math.floor(min(x0, x1) - r - 1)))
    xmax = min(W - 1, int(math.ceil(max(x0, x1) + r + 1)))
    ymin = max(0, int(math.floor(min(y0, y1) - r - 1)))
    ymax = min(H - 1, int(math.ceil(max(y0, y1) + r + 1)))
    out = np.zeros((H, W), dtype=bool)
    if xmin > xmax or ymin > ymax:
        return out
    ys, xs = np.mgrid[ymin:ymax + 1, xmin:xmax + 1]
    px = xs.astype(np.float32)
    py = ys.astype(np.float32)
    dx = x1 - x0
    dy = y1 - y0
    l2 = dx * dx + dy * dy
    if l2 < 1e-6:
        d2 = (px - x0) ** 2 + (py - y0) ** 2
    else:
        t = np.clip(((px - x0) * dx + (py - y0) * dy) / l2, 0.0, 1.0)
        cx = x0 + t * dx
        cy = y0 + t * dy
        d2 = (px - cx) ** 2 + (py - cy) ** 2
    out[ymin:ymax + 1, xmin:xmax + 1] = d2 <= r * r + 0.05
    return out


def poly(points: list[tuple[float, float]]) -> np.ndarray:
    return _raster_poly(points)


def ellipse(cx: float, cy: float, rx: float, ry: float, n: int = 20) -> np.ndarray:
    pts = [(cx + math.cos(2 * math.pi * i / n) * rx, cy + math.sin(2 * math.pi * i / n) * ry) for i in range(n)]
    return _raster_poly(pts)


def capsule(p0: tuple[float, float], p1: tuple[float, float], r0: float, r1: float) -> np.ndarray:
    x0, y0 = p0
    x1, y1 = p1
    dx, dy = x1 - x0, y1 - y0
    ln = math.hypot(dx, dy)
    if ln < 1e-5:
        return ellipse(x0, y0, max(r0, r1), max(r0, r1))
    ux, uy = dx / ln, dy / ln
    nx, ny = -uy, ux
    pts: list[tuple[float, float]] = []
    steps = 8
    # arc at p1 (from +n to -n through +u)
    for i in range(steps + 1):
        a = math.pi * i / steps - math.pi / 2
        pts.append((x1 + ux * math.cos(a) * r1 + nx * math.sin(a) * r1, y1 + uy * math.cos(a) * r1 + ny * math.sin(a) * r1))
    # arc at p0 (from -n to +n through -u)
    for i in range(steps + 1):
        a = math.pi * i / steps + math.pi / 2
        pts.append((x0 + ux * math.cos(a) * r0 + nx * math.sin(a) * r0, y0 + uy * math.cos(a) * r0 + ny * math.sin(a) * r0))
    return _raster_poly(pts)


def round_poly(points: list[tuple[float, float]], grow: float = 0.7) -> np.ndarray:
    """Polygon expanded by ~0.7 px so edges look hand-pixeled, not razor thin."""
    cx = sum(p[0] for p in points) / len(points)
    cy = sum(p[1] for p in points) / len(points)
    out = []
    for x, y in points:
        dx, dy = x - cx, y - cy
        ln = math.hypot(dx, dy) or 1.0
        out.append((x + dx / ln * grow, y + dy / ln * grow))
    return _raster_poly(out)


def shift(mask: np.ndarray, dx: int, dy: int) -> np.ndarray:
    out = np.zeros_like(mask)
    ys0, ys1 = max(0, dy), min(H, H + dy)
    xs0, xs1 = max(0, dx), min(W, W + dx)
    out[ys0:ys1, xs0:xs1] = mask[ys0 - dy:ys1 - dy, xs0 - dx:xs1 - dx]
    return out


def dilate(mask: np.ndarray) -> np.ndarray:
    return mask | shift(mask, 1, 0) | shift(mask, -1, 0) | shift(mask, 0, 1) | shift(mask, 0, -1)


# ---------------------------------------------------------------------------
# Canvas
# ---------------------------------------------------------------------------

class Canvas:
    def __init__(self) -> None:
        self.rgb = np.zeros((H, W, 3), dtype=np.uint8)
        self.a = np.zeros((H, W), dtype=bool)

    def fill(self, mask: np.ndarray, color: tuple[int, int, int]) -> None:
        self.rgb[mask] = color
        self.a |= mask

    def put(self, mask: np.ndarray, color: tuple[int, int, int]) -> None:
        """Overwrite only pixels that are already opaque."""
        m = mask & self.a
        self.rgb[m] = color

    def part(self, mask: np.ndarray, ramp: dict, base: int = 2, hi: int = 1, sh: int = 1, deep: int = 0,
             flip_light: bool = False) -> np.ndarray:
        """Fill `mask` with a shaded pixel-art material.

        ramp: list of colours [deep, shadow, base, light, specular] (index 0..4).
        Light comes from the upper-left: a 1 px light rim on the top-left edge,
        a 1 px shadow rim on the bottom-right edge, optional deeper core shadow.
        """
        cols = ramp['cols']
        self.fill(mask, cols[base])
        if flip_light:
            light = mask & ~shift(mask, -1, 1)
            shadow = mask & ~shift(mask, 1, -1)
            deepm = mask & ~shift(mask, 2, -2) & ~shadow
        else:
            light = mask & ~shift(mask, 1, 1)
            shadow = mask & ~shift(mask, -1, -1)
            deepm = mask & ~shift(mask, -2, -2) & ~shadow
        if hi and base + hi < len(cols):
            self.rgb[light] = cols[base + hi]
        if sh and base - sh >= 0:
            self.rgb[deepm] = cols[base - sh]
            self.rgb[shadow] = cols[base - sh]
        if deep and base - deep >= 0:
            dm = mask & ~shift(mask, -3, -3) & ~shadow & ~deepm
            self.rgb[dm] = cols[base - deep]
        return mask

    def outline(self, color: tuple[int, int, int]) -> None:
        edge = dilate(self.a) & ~self.a
        self.rgb[edge] = color
        self.a |= edge

    def image(self) -> Image.Image:
        arr = np.zeros((H, W, 4), dtype=np.uint8)
        arr[..., :3] = self.rgb
        arr[..., 3] = np.where(self.a, 255, 0)
        return Image.fromarray(arr, 'RGBA')


def ramp(*hex_colors: str) -> dict:
    """Build a material ramp from [deep, shadow, base, light, (spec)]. Pads to 5."""
    cols = [hexc(c) for c in hex_colors]
    while len(cols) < 5:
        cols.append(cols[-1])
    return {'cols': cols}


def upscale(img: Image.Image, factor: int) -> Image.Image:
    return img.resize((img.width * factor, img.height * factor), Image.NEAREST)
