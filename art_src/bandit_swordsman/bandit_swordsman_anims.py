"""Realmbreakers — Bandit Swordsman animation definitions, frame export helpers and contact sheets.

Animation list (docs/ART_DIRECTION.md - regular enemies and shared_idle/attack states):
idle, walk, alert, attack_slash (data attack "Rusty Slash"), hurt, die.
"""
from __future__ import annotations

import math
import sys
from collections import OrderedDict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

import numpy as np
from PIL import Image

import pixelkit as pk
import bandit_swordsman_draw as T

AH = T.ANKLE_H
HIP = T.HIP_H

# default weapon carries
SWORD_IDLE = (10.6, 27.9, -42.0)
FAR_IDLE = (13.4, 28.8)


def idle_poses():
    """Crouched cutthroat stance: hunched, sword low and forward, off-hand up, sash fluttering."""
    base = dict(hip=(0.0, 29.6), lean=8.0, head_tilt=-9.0, mouth=0,
                front_ankle=(5.8, AH), back_ankle=(-6.4, AH),
                sword=SWORD_IDLE, far_hand=FAR_IDLE)
    return [
        dict(base),
        dict(base, hip=(0.0, 30.2), sword=(10.6, 28.4, -40.0), far_hand=(13.5, 29.4), head_bob=(0.0, 0.4),
             head_tilt=-11.0, sash_sway=(0.5, -0.1), tails=(0.3, 0.3)),
        dict(base, hip=(0.0, 30.6), sword=(10.7, 28.8, -37.0), far_hand=(13.7, 29.9), head_bob=(0.0, 0.7),
             head_tilt=-12.0, sash_sway=(0.9, -0.3), tails=(0.6, 0.6)),
        dict(base, hip=(0.0, 30.2), sword=(10.6, 28.4, -39.0), far_hand=(13.5, 29.5), head_bob=(0.0, 0.3),
             head_tilt=-10.5, sash_sway=(0.4, 0.0), tails=(0.3, 0.2)),
    ]


def foot_cycle(p, stride=6.4, lift=4.6):
    """Stalking walk foot path. Returns ((f, h), pitch)."""
    p = p % 1.0
    if p < 0.5:
        t = p / 0.5
        f = stride - 2.0 * stride * t
        h = AH
        pitch = 12.0 * max(0.0, 1.0 - t / 0.3) - 26.0 * max(0.0, (t - 0.74) / 0.26)
        h = AH  # toe-down lift is compensated exactly in plant()
    else:
        t = (p - 0.5) / 0.5
        f = -stride + 2.0 * stride * (0.5 - 0.5 * math.cos(math.pi * t))
        h = AH + lift * math.sin(math.pi * t)
        pitch = 18.0 * math.sin(math.pi * t)
    return (f, h), pitch


def walk_poses(n=8):
    """Prowling stalk: forward lean, sword dragged back and low, off-hand reaching ahead."""
    out = []
    for i in range(n):
        p = i / n
        (nf, nh), npitch = foot_cycle(p)
        (bf, bh), bpitch = foot_cycle(p + 0.5)
        bob = math.cos(4.0 * math.pi * (p - 0.08))
        hip_y = 29.2 - 1.2 * bob
        lean = 14.0 + 1.6 * math.sin(4.0 * math.pi * p)
        cyc = math.cos(2.0 * math.pi * p)
        syc = math.sin(2.0 * math.pi * p)
        out.append(dict(
            hip=(0.4, hip_y),
            lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            sword=(-0.4 - 1.2 * cyc, 28.4 + 0.8 * math.sin(4.0 * math.pi * p), 160.0 + 10.0 * syc),
            far_hand=(13.2 + 1.6 * cyc, 30.6 + 0.8 * math.sin(4.0 * math.pi * p)),
            far_elbow='down', near_elbow='down',
            mouth=0,
            sash_sway=(-1.2 - 0.5 * math.sin(4.0 * math.pi * p), 0.4),
            sash_wind=0.55,
            tails=(1.0 + 0.5 * syc, 0.9 - 0.4 * cyc),
            head_bob=(0.0, 0.35 * math.sin(4.0 * math.pi * p)),
            head_tilt=-6.0 + 2.0 * math.sin(4.0 * math.pi * p),
        ))
    return out


def alert_poses():
    """Notices a hero: springs upright, blade snaps up, off-hand raised, mouth open in a shout."""
    return [
        # 0: ducks low, head thrust forward
        dict(hip=(1.0, 28.4), lean=15.0, head_tilt=-13.0, mouth=0,
             front_ankle=(6.2, AH), back_ankle=(-6.8, AH),
             sword=(4.8, 26.4, -78.0), far_hand=(13.2, 27.6), sash_sway=(-0.8, 0.2), tails=(-0.4, 0.4)),
        # 1: snaps up, sword rising, shout
        dict(hip=(0.6, 30.6), lean=4.0, head_tilt=3.0, mouth=1, look=0.1,
             front_ankle=(5.8, AH), back_ankle=(-6.4, AH),
             sword=(11.6, 36.6, 44.0), far_hand=(14.2, 32.6), sash_sway=(0.5, -0.4),
             tails=(1.1, 0.9), near_elbow='down'),
        # 2: level out in a ready guard, shout continues
        dict(hip=(0.6, 30.0), lean=9.0, head_tilt=2.0, mouth=1,
             front_ankle=(6.0, AH), back_ankle=(-6.4, AH),
             sword=(12.4, 34.6, 22.0), far_hand=(13.6, 31.8), sash_sway=(0.2, -0.2),
             tails=(0.8, 0.4)),
        # 3: drops into the combat stance, grins
        dict(hip=(0.4, 29.5), lean=12.0, head_tilt=-5.0, mouth=0,
             front_ankle=(6.0, AH), back_ankle=(-6.4, AH),
             sword=(11.4, 32.4, 8.0), far_hand=(13.0, 30.6), sash_sway=(0.0, 0.0),
             tails=(0.6, 0.2)),
    ]


def attack_slash_poses():
    """Rusty Slash: 9 frames at 11 fps (0.82 s total).

    Frames 0-2 wind-up / telegraph (0.18-0.27 s, data telegraph 0.32 s),
    frames 3-5 the cut with smear (data active 0.16 s), frames 6-8 recovery
    (data recovery 0.38 s). Frame 4 is the widest lunge.
    """
    return [
        # 0: ready
        dict(hip=(0.6, 29.6), lean=8.0, head_tilt=-4.0, mouth=0,
             front_ankle=(6.0, AH), back_ankle=(-6.2, AH),
             sword=(11.4, 34.6, 32.0), far_hand=(13.2, 30.6), sash_sway=(-0.2, 0.0), tails=(-0.2, 0.1)),
        # 1: wind-up starts - coils back, blade lifts behind
        dict(hip=(-1.0, 29.2), lean=-8.0, head_tilt=6.0, mouth=1,
             front_ankle=(5.4, AH), back_ankle=(-6.8, AH),
             sword=(1.0, 40.0, 132.0), far_hand=(12.4, 33.6), sash_sway=(-0.8, 0.0), tails=(-0.8, 0.3),
             near_elbow='up'),
        # 2: wind-up peak (telegraph): weight on the back leg, blade high behind, chest open
        dict(hip=(-1.8, 28.2), lean=-13.0, head_tilt=10.0, mouth=1,
             front_ankle=(5.2, AH + 0.6), front_pitch=12.0, back_ankle=(-7.2, AH),
             sword=(-3.2, 43.0, 152.0), far_hand=(13.4, 34.6), sash_sway=(-1.2, 0.0), tails=(-1.2, 0.4),
             near_elbow='up'),
        # 3: uncoils - blade comes over the top, first smear
        dict(hip=(0.2, 28.8), lean=4.0, head_tilt=8.0, mouth=1,
             front_ankle=(7.0, AH), back_ankle=(-6.4, AH),
             sword=(6.0, 45.0, 62.0), far_hand=(9.6, 33.0),
             swing=dict(pivot=(4.5, 45.0), r_out=(24.0, 18.4), a0=158.0, a1=56.0, band=5.5, tones=2),
             sash_sway=(-0.8, 0.1), tails=(-0.8, 0.5), near_elbow='up'),
        # 4: ACTIVE - horizontal cut with a lunge
        dict(hip=(2.6, 27.6), lean=14.0, head_tilt=6.0, mouth=1,
             front_ankle=(9.0, AH), back_ankle=(-6.8, AH),
             sword=(15.0, 40.0, 2.0), far_hand=(5.0, 31.6),
             swing=dict(pivot=(4.5, 44.5), r_out=(18.4, 28.4), a0=60.0, a1=-8.0, band=7.0, tones=2),
             sash_sway=(-1.6, 0.3), tails=(-1.4, 0.6)),
        # 5: ACTIVE follow-through - blade sweeps low
        dict(hip=(3.0, 27.0), lean=18.0, head_tilt=4.0, mouth=1,
             front_ankle=(9.0, AH), back_ankle=(-6.8, AH),
             sword=(15.6, 33.0, -48.0), far_hand=(4.4, 30.6),
             swing=dict(pivot=(4.5, 43.5), r_out=(28.4, 32.4), a0=-4.0, a1=-50.0, band=7.5, tones=2),
             sash_sway=(-1.0, 0.5), tails=(-1.0, 0.5)),
        # 6: follow-through hold
        dict(hip=(2.6, 27.6), lean=15.0, head_tilt=4.0, mouth=0,
             front_ankle=(8.4, AH), back_ankle=(-6.6, AH),
             sword=(13.4, 28.6, -72.0), far_hand=(5.6, 30.2),
             swing=dict(pivot=(4.5, 42.5), r_out=(31.8, 33.8), a0=-46.0, a1=-66.0, band=6.0, tones=1),
             sash_sway=(-0.6, 0.3), tails=(-0.6, 0.3)),
        # 7: recover
        dict(hip=(1.4, 28.8), lean=11.0, head_tilt=-2.0, mouth=0,
             front_ankle=(7.0, AH), back_ankle=(-6.4, AH),
             sword=(12.2, 29.6, -58.0), far_hand=(10.8, 29.8), sash_sway=(-0.4, 0.1), tails=(-0.3, 0.1)),
        # 8: back to the idle carry
        dict(hip=(0.4, 29.4), lean=12.5, head_tilt=-6.0, mouth=0,
             front_ankle=(6.0, AH), back_ankle=(-6.4, AH),
             sword=(11.0, 28.2, -44.0), far_hand=(12.8, 29.4), sash_sway=(-0.1, 0.0), tails=(-0.1, 0.0)),
    ]


def hurt_poses():
    return [
        dict(hip=(-1.8, 28.2), lean=-8.0, head_tilt=-16.0, mouth=1,
             front_ankle=(6.0, AH), back_ankle=(-6.8, AH),
             sword=(10.0, 31.0, -62.0), far_hand=(13.4, 32.6),
             sash_sway=(-1.4, 0.8), tails=(-1.0, 0.6)),
        dict(hip=(-3.0, 27.2), lean=-17.0, head_tilt=-22.0, mouth=1,
             front_ankle=(6.2, AH), back_ankle=(-7.2, AH),
             sword=(8.6, 30.0, -76.0), far_hand=(14.0, 34.0),
             sash_sway=(-1.0, 1.4), tails=(-1.2, 0.9)),
        dict(hip=(-1.2, 28.6), lean=-4.0, head_tilt=-6.0, mouth=0,
             front_ankle=(6.0, AH), back_ankle=(-6.6, AH),
             sword=(10.6, 28.8, -52.0), far_hand=(13.2, 30.0),
             sash_sway=(-0.4, 0.4), tails=(-0.4, 0.3)),
    ]


def die_poses():
    """Stagger, knees buckle, topple backwards, land on the back, sword slips away. 8 frames at 10 fps."""
    upright = [
        # 0: hit hard, sword thrown up
        dict(hip=(-2.6, 28.0), lean=-16.0, head_tilt=-20.0, mouth=1,
             front_ankle=(6.2, AH), back_ankle=(-7.0, AH),
             sword=(8.0, 34.0, 100.0), far_hand=(14.0, 33.6),
             sash_sway=(-1.2, 0.8), tails=(-1.0, 0.7)),
        # 1: knees buckle
        dict(hip=(-4.0, 22.0), lean=-30.0, head_tilt=-24.0, mouth=1,
             front_ankle=(5.0, AH), front_pitch=10.0, back_ankle=(-6.6, AH),
             sword=(4.0, 38.0, 130.0), far_hand=(13.6, 31.0),
             sash_sway=(-1.0, 1.0), tails=(-0.8, 0.9)),
        # 2: falling backwards
        dict(hip=(-7.0, 16.5), lean=-55.0, head_tilt=-28.0, mouth=1,
             front_ankle=(2.0, 7.4), front_pitch=30.0, back_ankle=(-4.0, 6.6), back_pitch=14.0,
             sword=(0.0, 32.0, 150.0), far_hand=(13.0, 26.0),
             sash_sway=(-0.6, 0.8), tails=(-0.4, 0.6)),
        # 3: almost flat, arms fly up
        dict(hip=(-9.0, 11.0), lean=-76.0, head_tilt=-30.0, mouth=1,
             front_ankle=(1.0, 6.6), front_pitch=46.0, back_ankle=(-4.0, 6.0), back_pitch=30.0,
             sword=(-4.0, 22.0, 168.0), far_hand=(13.0, 17.0),
             sash_sway=(-0.4, 2.6), tails=(-0.2, 0.4)),
    ]
    lying = [
        # 4: impact - slight bounce, near arm still up, the sword bounces out of his hand
        T.build_lying(lift=0.9, arm='up', sword=(18.0, 8.0, 24.0), mouth=1, eye_open=True,
                      spread=0.72, tails=(2.2, 10.0)).image(),
        # 5: settles flat, arm drops to the chest, the sword falls back
        T.build_lying(lift=0.0, arm='chest', sword=(19.4, 6.4, 10.0), mouth=1, eye_open=True,
                      spread=0.86, tails=(2.4, 11.2)).image(),
        # 6: arm falls to the side, the sword settles on the floor
        T.build_lying(lift=0.0, arm='ground', sword=(20.0, 5.8, 5.0), mouth=0, eye_open=False,
                      spread=0.95, tails=(2.5, 11.8)).image(),
        # 7: final rest
        T.build_lying(lift=0.0, arm='ground', sword=(20.4, 5.6, 3.0), mouth=0, eye_open=False,
                      spread=1.0, tails=(2.5, 12.0), breath=-0.2).image(),
    ]
    return [T.build_upright(p).image() for p in plant(upright)] + lying


# ---------------------------------------------------------------------------
# Animation table
# ---------------------------------------------------------------------------

def _sole_low(pitch):
    """Lowest point of the boot sole below the ankle, for a boot pitched by `pitch` degrees."""
    p = math.radians(pitch)
    hf, hh, hr = (-3.1, -3.3, 1.05)
    tf, th, tr = (6.2, -3.4, 0.95)
    return min(hf * math.sin(p) + hh * math.cos(p) - hr, tf * math.sin(p) + th * math.cos(p) - tr)


_SOLE_FLAT = _sole_low(0.0)


def plant(poses):
    """Lift each ankle so a pitched boot keeps its sole on the same ground line as a flat boot.
    A boot rotated around the ankle digs its heel or toe into the floor; this cancels that dip exactly."""
    out = []
    for p in poses:
        q = dict(p)
        for a_key, p_key in (('front_ankle', 'front_pitch'), ('back_ankle', 'back_pitch')):
            if a_key in q and abs(q.get(p_key, 0.0)) <= 50.0:  # planted or slightly tilted boots only
                f, h = q[a_key]
                q[a_key] = (f, h + _SOLE_FLAT - _sole_low(q.get(p_key, 0.0)))
        out.append(q)
    return out


def anim_table():
    """OrderedDict name -> dict(fps, loop, build). build() -> list[Image]."""
    t = OrderedDict()

    def upright(poses):
        poses = plant(poses)
        return lambda: [T.build_upright(p).image() for p in poses]

    t['idle'] = dict(fps=6, loop=True, build=upright(idle_poses()))
    t['walk'] = dict(fps=11, loop=True, build=upright(walk_poses(8)))
    t['alert'] = dict(fps=12, loop=False, build=upright(alert_poses()))
    t['attack_slash'] = dict(fps=11, loop=False, build=upright(attack_slash_poses()))
    t['hurt'] = dict(fps=12, loop=False, build=upright(hurt_poses()))
    t['die'] = dict(fps=10, loop=False, build=die_poses)
    return t


# ---------------------------------------------------------------------------
# Contact sheets (for review)
# ---------------------------------------------------------------------------

def save_sheet(images, path, cols=4, zoom=4):
    rows = (len(images) + cols - 1) // cols
    cw, ch = pk.W * zoom, pk.H * zoom
    out = Image.new('RGBA', (cols * cw, rows * ch), (14, 22, 38, 255))
    for i, im in enumerate(images):
        big = pk.upscale(im, zoom)
        x = (i % cols) * cw
        y = (i // cols) * ch
        out.alpha_composite(big, (x, y))
    out.save(path)
    return path
