"""Realmbreakers — Bandit Archer animation definitions, frame export helpers and contact sheets.

Animation list (docs/ART_DIRECTION.md - regular enemies 5.2 + ranged kiter AI):
idle, walk, retreat, alert, attack_bow (data attack "Bandit Arrow"), hurt, die.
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
import bandit_archer_draw as T

AH = T.ANKLE_H
HIP = T.HIP_H

# default weapon carries
BOW_IDLE = (13.2, 31.0, 68.0)
FAR_IDLE = (4.2, 26.8)


def idle_poses():
    """Wiry skirmisher stance: light crouch, bow carried low in front, off-hand loose at the belt, scarf fluttering."""
    base = dict(hip=(0.0, 29.6), lean=5.0, head_tilt=-4.0, squint=1,
                front_ankle=(5.4, AH), back_ankle=(-6.0, AH),
                bow=BOW_IDLE, far_hand=FAR_IDLE)
    return [
        dict(base),
        dict(base, hip=(0.0, 30.1), bow=(13.2, 31.5, 67.0), far_hand=(4.4, 27.4), head_bob=(0.0, 0.4),
             head_tilt=-5.0, sash_sway=(0.4, -0.1), tails=(0.3, 0.2), peak=(0.3, 0.2)),
        dict(base, hip=(0.0, 30.5), bow=(13.3, 31.9, 66.0), far_hand=(4.5, 27.8), head_bob=(0.0, 0.7),
             head_tilt=-6.0, sash_sway=(0.8, -0.2), tails=(0.6, 0.5), peak=(0.6, 0.4)),
        dict(base, hip=(0.0, 30.1), bow=(13.2, 31.5, 67.0), far_hand=(4.4, 27.4), head_bob=(0.0, 0.3),
             head_tilt=-5.0, sash_sway=(0.3, 0.0), tails=(0.3, 0.1), peak=(0.2, 0.1)),
    ]


def foot_cycle(p, stride=5.8, lift=4.2):
    """Wary walk foot path. Returns ((f, h), pitch)."""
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
    """Wary walk: small forward lean, bow carried low in front, eyes on the target, scarf streaming."""
    out = []
    for i in range(n):
        p = i / n
        (nf, nh), npitch = foot_cycle(p)
        (bf, bh), bpitch = foot_cycle(p + 0.5)
        bob = math.cos(4.0 * math.pi * (p - 0.08))
        hip_y = 29.0 - 1.1 * bob
        lean = 8.5 + 1.4 * math.sin(4.0 * math.pi * p)
        cyc = math.cos(2.0 * math.pi * p)
        syc = math.sin(2.0 * math.pi * p)
        out.append(dict(
            hip=(0.3, hip_y),
            lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            bow=(13.4 + 0.6 * cyc, 31.0 + 0.7 * math.sin(4.0 * math.pi * p), 67.0 + 5.0 * syc),
            far_hand=(4.6 + 1.4 * cyc, 27.2 + 0.6 * math.sin(4.0 * math.pi * p)),
            far_elbow='down', near_elbow='down',
            squint=1,
            sash_sway=(-1.0 - 0.4 * math.sin(4.0 * math.pi * p), 0.4),
            sash_wind=0.5,
            tails=(0.9 + 0.5 * syc, 0.8 - 0.4 * cyc),
            peak=(-(0.5 + 0.3 * syc), 0.4 + 0.25 * cyc),
            head_bob=(0.0, 0.3 * math.sin(4.0 * math.pi * p)),
            head_tilt=-4.0 + 2.0 * math.sin(4.0 * math.pi * p),
        ))
    return out


def retreat_poses(n=8):
    """Backpedal away from a close hero: leans back, bow held up to cover, off-hand braced forward, hurried steps."""
    out = []
    for i in range(n):
        p = i / n
        (nf, nh), npitch = foot_cycle(-p, stride=5.2, lift=3.8)      # reversed step cycle
        (bf, bh), bpitch = foot_cycle(0.5 - p, stride=5.2, lift=3.8)
        bob = math.cos(4.0 * math.pi * (p - 0.05))
        hip_y = 28.8 - 1.2 * bob
        lean = -5.0 + 2.0 * math.sin(4.0 * math.pi * p)
        cyc = math.cos(2.0 * math.pi * p)
        syc = math.sin(2.0 * math.pi * p)
        out.append(dict(
            hip=(-0.6, hip_y),
            lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            bow=(14.0 + 0.6 * cyc, 35.2 + 0.7 * math.sin(4.0 * math.pi * p), 83.0 + 4.0 * syc),
            far_hand=(14.6 + 0.5 * cyc, 31.6 + 0.6 * math.sin(4.0 * math.pi * p)),
            far_elbow='down', far_front=True, near_elbow='down',
            squint=0, look=0.1,
            sash_sway=(0.4 + 0.5 * syc, 0.9 - 0.4 * cyc),
            tails=(0.3 + 0.6 * syc, 0.9 - 0.5 * cyc),
            peak=(0.5 + 0.3 * syc, 0.5 + 0.2 * cyc),
            head_bob=(0.0, 0.3 * math.sin(4.0 * math.pi * p)),
            head_tilt=-8.0 + 2.0 * math.sin(4.0 * math.pi * p),
        ))
    return out


def alert_poses():
    """Spots a hero: snaps upright with wide eyes, whips the bow up, half draws an arrow."""
    bow3 = (13.4, 42.6, 86.0)
    pull3 = (3.2, 3.4)
    n3 = T.bow_nock(bow3, 86.0, pull3)
    return [
        # 0: half turned away, bow low, head coming round
        dict(hip=(0.8, 28.8), lean=8.0, head_tilt=-2.0, squint=1,
             front_ankle=(5.6, AH), back_ankle=(-6.2, AH),
             bow=(11.4, 29.4, 86.0), far_hand=(5.6, 27.2), sash_sway=(-0.4, 0.2), tails=(-0.4, 0.3), peak=(0.2, 0.3)),
        # 1: snaps upright, eyes wide, bow whips up
        dict(hip=(0.6, 30.4), lean=1.0, head_tilt=3.0, squint=0, look=0.15,
             front_ankle=(5.6, AH), back_ankle=(-6.0, AH),
             bow=(12.8, 38.6, 84.0), far_hand=(7.6, 36.0), sash_sway=(0.5, -0.4),
             tails=(1.0, 0.8), peak=(-0.6, 0.5)),
        # 2: bow up, arrow half drawn
        dict(hip=(0.6, 29.9), lean=2.0, head_tilt=1.0, squint=0,
             front_ankle=(5.6, AH), back_ankle=(-6.2, AH),
             bow=bow3, bow_pull=pull3, bow_arrow=True, far_hand=(n3[0] - 0.3, n3[1] - 0.2), far_front=True,
             far_elbow='out', sash_sway=(0.2, -0.2), tails=(0.8, 0.4), peak=(-0.4, 0.3)),
        # 3: settles into the aim, eyes narrow
        dict(hip=(0.3, 29.8), lean=-1.0, head_tilt=0.0, squint=1,
             front_ankle=(5.6, AH), back_ankle=(-6.4, AH),
             bow=(14.0, 43.2, 88.0), bow_pull=(5.0, 6.2), bow_arrow=True,
             far_hand=(T.bow_nock((14.0, 43.2, 88.0), 88.0, (5.0, 6.2))[0] - 0.3, T.bow_nock((14.0, 43.2, 88.0), 88.0, (5.0, 6.2))[1] - 0.2),
             far_front=True, far_elbow='out',
             sash_sway=(0.0, 0.0), tails=(0.6, 0.2), peak=(-0.2, 0.2)),
    ]


def attack_bow_poses():
    """Bandit Arrow: 9 frames at 10 fps (0.90 s total).
    Frames 1-4: raise the bow, nock and draw (0.40 s telegraph; data 0.45 s).
    Frame 5: release, string twang, drawing hand flies back (0.10 s; data 0.08 s active).
    Frames 6-9: recoil, lower the bow, recover to the carry (0.40 s; data 0.30 s recovery)."""
    a0 = (13.4, 39.4, 86.0)
    a1 = (14.4, 43.4, 88.0)
    p1 = (1.8, 2.2)
    p2 = (4.2, 5.2)
    p3 = (6.2, 8.6)
    n1 = T.bow_nock(a0, 86.0, p1)
    n2 = T.bow_nock((14.0, 43.2, 87.0), 87.0, p2)
    n3 = T.bow_nock(a1, 88.0, p3)
    return [
        # 0: ready, bow coming up, off-hand drops to the string
        dict(hip=(0.3, 29.7), lean=3.0, head_tilt=-1.0, squint=1,
             front_ankle=(5.6, AH), back_ankle=(-6.0, AH),
             bow=(12.4, 34.6, 82.0), far_hand=(6.6, 29.4), far_front=False,
             sash_sway=(0.0, 0.0), tails=(0.2, 0.1)),
        # 1: bow raised, arrow nocked, string barely drawn
        dict(hip=(0.3, 29.9), lean=1.0, head_tilt=0.0, squint=1,
             front_ankle=(5.6, AH), back_ankle=(-6.0, AH),
             bow=a0, bow_pull=p1, bow_arrow=True, far_hand=(n1[0] - 0.3, n1[1] - 0.2), far_front=True, far_elbow='out',
             sash_sway=(-0.2, 0.1), tails=(0.4, 0.3)),
        # 2: drawing
        dict(hip=(0.2, 29.8), lean=-1.0, head_tilt=0.0, squint=1,
             front_ankle=(5.6, AH), back_ankle=(-6.2, AH),
             bow=(14.0, 43.2, 87.0), bow_pull=p2, bow_arrow=True, far_hand=(n2[0] - 0.3, n2[1] - 0.2), far_front=True, far_elbow='out',
             sash_sway=(-0.3, 0.1), tails=(0.2, 0.2)),
        # 3: full draw (telegraph peak), weight on the back leg
        dict(hip=(-0.6, 29.6), lean=-4.0, head_tilt=1.0, squint=1,
             front_ankle=(5.8, AH), back_ankle=(-6.6, AH),
             bow=a1, bow_pull=p3, bow_arrow=True, far_hand=(n3[0] - 0.3, n3[1] - 0.2), far_front=True, far_elbow='out',
             sash_sway=(-0.4, 0.2), tails=(-0.2, 0.2), peak=(0.2, 0.2)),
        # 4: full draw held, tiny shake
        dict(hip=(-0.7, 29.5), lean=-4.6, head_tilt=1.0, squint=1,
             front_ankle=(5.8, AH), back_ankle=(-6.6, AH),
             bow=(14.5, 43.5, 88.0), bow_pull=(6.4, 8.9), bow_arrow=True, far_hand=(n3[0] - 0.2, n3[1] - 0.1), far_front=True, far_elbow='out',
             sash_sway=(-0.5, 0.2), tails=(-0.4, 0.3), peak=(0.3, 0.3)),
        # 5: RELEASE - string twangs, arrow gone, drawing hand flies back
        dict(hip=(-0.3, 29.7), lean=-2.0, head_tilt=0.0, squint=0, look=0.1,
             front_ankle=(5.8, AH), back_ankle=(-6.4, AH),
             bow=(14.4, 43.8, 89.0), bow_twang=True, far_hand=(4.6, 44.6), far_front=True, far_elbow='out',
             sash_sway=(-0.9, 0.4), tails=(-0.8, 0.5), peak=(-0.5, 0.5)),
        # 6: recoil, bow tips forward
        dict(hip=(0.0, 29.8), lean=0.5, head_tilt=-1.0, squint=1,
             front_ankle=(5.8, AH), back_ankle=(-6.2, AH),
             bow=(14.0, 42.6, 80.0), far_hand=(4.2, 37.0), far_front=True, far_elbow='down',
             sash_sway=(-0.3, 0.3), tails=(-0.4, 0.3)),
        # 7: lowering the bow, off-hand comes down
        dict(hip=(0.2, 29.8), lean=2.5, head_tilt=-2.0, squint=1,
             front_ankle=(5.6, AH), back_ankle=(-6.0, AH),
             bow=(12.6, 35.4, 80.0), far_hand=(4.8, 29.0), far_front=False,
             sash_sway=(0.0, 0.1), tails=(0.0, 0.1)),
        # 8: back to the carry
        dict(hip=(0.3, 29.7), lean=4.5, head_tilt=-3.5, squint=1,
             front_ankle=(5.4, AH), back_ankle=(-6.0, AH),
             bow=(11.8, 30.8, 80.0), far_hand=(4.4, 27.2),
             sash_sway=(0.1, 0.0), tails=(0.1, 0.0)),
    ]


def hurt_poses():
    """Knocked back: flinch, bow knocked aside, hood and scarf thrown forward."""
    return [
        dict(hip=(-1.6, 28.6), lean=-8.0, head_tilt=-12.0, squint=0,
             front_ankle=(5.8, AH), back_ankle=(-6.4, AH),
             bow=(12.4, 33.0, 64.0), far_hand=(8.8, 31.6), far_front=True, far_elbow='down',
             sash_sway=(-1.2, 0.6), tails=(-1.0, 0.6), peak=(0.4, 0.4)),
        dict(hip=(-3.0, 27.4), lean=-16.0, head_tilt=-20.0, squint=0,
             front_ankle=(6.2, AH), back_ankle=(-7.2, AH),
             bow=(10.8, 32.4, 48.0), far_hand=(10.2, 35.0), far_front=True, far_elbow='up',
             sash_sway=(-1.0, 1.2), tails=(-1.2, 0.9), peak=(0.7, 0.5)),
        dict(hip=(-1.2, 28.8), lean=-4.0, head_tilt=-6.0, squint=1,
             front_ankle=(5.8, AH), back_ankle=(-6.4, AH),
             bow=(11.2, 29.6, 72.0), far_hand=(5.4, 28.4), far_front=False,
             sash_sway=(-0.4, 0.4), tails=(-0.4, 0.3), peak=(0.3, 0.2)),
    ]


def die_poses():
    """Stagger, knees buckle, topple backwards, land on the back, the bow drops beside him. 8 frames at 10 fps."""
    upright = [
        # 0: hit hard, bow thrown up
        dict(hip=(-2.4, 28.2), lean=-14.0, head_tilt=-18.0, squint=0,
             front_ankle=(5.8, AH), back_ankle=(-6.8, AH),
             bow=(9.0, 30.6, 118.0), far_hand=(11.6, 32.6), far_front=True, far_elbow='up',
             sash_sway=(-1.0, 0.8), tails=(-1.0, 0.7), peak=(0.5, 0.5)),
        # 1: knees buckle
        dict(hip=(-3.8, 22.4), lean=-28.0, head_tilt=-22.0, squint=0,
             front_ankle=(4.8, AH), front_pitch=10.0, back_ankle=(-6.4, AH),
             bow=(4.4, 33.4, 132.0), far_hand=(11.6, 30.0), far_front=True, far_elbow='up',
             sash_sway=(-0.8, 1.0), tails=(-0.8, 0.9), peak=(0.6, 0.5)),
        # 2: falling backwards, bow slipping out of the hand
        dict(hip=(-6.8, 16.6), lean=-54.0, head_tilt=-26.0, squint=0,
             front_ankle=(1.8, 7.2), front_pitch=30.0, back_ankle=(-3.8, 6.4), back_pitch=14.0,
             bow=(-0.6, 30.0, 148.0), far_hand=(12.4, 24.0), far_front=True, far_elbow='up',
             sash_sway=(-0.6, 0.8), tails=(-0.4, 0.6), peak=(0.4, 0.4)),
        # 3: almost flat, arms fly up
        dict(hip=(-9.0, 11.0), lean=-76.0, head_tilt=-28.0, squint=0,
             front_ankle=(1.0, 6.4), front_pitch=46.0, back_ankle=(-4.0, 5.8), back_pitch=30.0,
             bow=(-4.6, 21.6, 162.0), far_hand=(12.6, 17.0), far_front=True, far_elbow='up',
             sash_sway=(-0.2, 0.4), tails=(-0.2, 0.4), peak=(0.2, 0.2)),
    ]
    lying = [
        # 4: impact - slight bounce, near arm still up, the bow bounces out of his hand
        T.build_lying(lift=0.9, arm='up', bow=(10.5, 6.6, 16.0), arrow=None, eye_open=True,
                      spread=0.72).image(),
        # 5: settles flat, arm drops to the chest, the bow falls flat on the ground
        T.build_lying(lift=0.0, arm='chest', bow=(12.0, 6.4, 8.0), arrow=None, eye_open=True,
                      spread=0.86).image(),
        # 6: bow slides along the ground, spent arrow spills out, arm falls to the side
        T.build_lying(lift=0.0, arm='ground', bow=(10.3, 5.9, 4.0), arrow=(-3.5, 3.8, 8.0), eye_open=False,
                      spread=0.95).image(),
        # 7: final rest
        T.build_lying(lift=0.0, arm='ground', bow=(11.1, 5.7, 2.0), arrow=(-4.1, 3.6, 7.0), eye_open=False,
                      spread=1.0, breath=-0.2).image(),
    ]
    return [T.build_upright(p).image() for p in plant(upright)] + lying


# ---------------------------------------------------------------------------
# Animation table
# ---------------------------------------------------------------------------

def _sole_low(pitch):
    """Lowest point of the boot sole below the ankle, for a boot pitched by `pitch` degrees."""
    p = math.radians(pitch)
    hf, hh, hr = (-2.8, -2.95, 0.95)
    tf, th, tr = (5.6, -3.05, 0.85)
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
    t['retreat'] = dict(fps=13, loop=True, build=upright(retreat_poses(8)))
    t['alert'] = dict(fps=12, loop=False, build=upright(alert_poses()))
    t['attack_bow'] = dict(fps=10, loop=False, build=upright(attack_bow_poses()))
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
