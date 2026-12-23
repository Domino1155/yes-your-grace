"""Realmbreakers — Bandit Commander animation definitions, frame export helpers and contact sheets.

Animation list (docs/ART_DIRECTION.md - regular enemies 5.2 + elite commander AI in shared/data/enemies.json):
idle, walk, alert, attack_slash (data attack "Officer's Cut"), attack_throw (data attack "Throwing Knife"),
behavior_rally (data behaviour "Rallying Cry"), hurt, die.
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
import bandit_commander_draw as T

AH = T.ANKLE_H
HIP = T.HIP_H

def ank(f, pitch=0.0):
    """Ankle position that keeps the boot sole on the ground line at a given foot pitch."""
    return (f, AH + (T.foot_low(0.0) - T.foot_low(pitch)))


# default weapon carries
SABRE_GUARD = (10.6, 33.4, -14.0)          # poised guard, blade low-forward
FAR_IDLE = (-2.0, 31.6)                    # off-hand resting behind the hip


def idle_poses():
    """Poised officer stance: standing tall, cutlass low in front, off-hand behind the hip, cape and plume swaying."""
    base = dict(hip=(0.0, 32.6), lean=2.0, head_tilt=0.0, look=0.0, mouth=0,
                front_ankle=(4.4, AH), back_ankle=(-5.0, AH),
                sabre=SABRE_GUARD, far_hand=FAR_IDLE, far_elbow='back')
    return [
        dict(base),
        dict(base, hip=(0.0, 32.9), sabre=(10.8, 32.8, -37.0), far_hand=(-1.8, 32.0), head_bob=(0.0, 0.3),
             head_tilt=-1.0, sash_sway=(0.5, 0.1), plume=(0.25, 0.15)),
        dict(base, hip=(0.0, 33.1), sabre=(11.0, 33.1, -35.0), far_hand=(-1.6, 32.4), head_bob=(0.0, 0.65),
             head_tilt=-2.0, sash_sway=(1.0, 0.2), plume=(0.5, 0.3), mouth=0),
        dict(base, hip=(0.0, 32.9), sabre=(10.8, 32.8, -37.0), far_hand=(-1.8, 32.0), head_bob=(0.0, 0.3),
             head_tilt=-1.0, sash_sway=(0.5, 0.1), plume=(0.25, 0.15)),
    ]


def foot_cycle(p, stride=6.2, lift=4.4):
    """Strutting walk foot path. Returns ((f, h), pitch)."""
    p = p % 1.0
    if p < 0.5:
        t = p / 0.5
        f = stride - 2.0 * stride * t
        pitch = 14.0 * max(0.0, 1.0 - t / 0.28) - 24.0 * max(0.0, (t - 0.76) / 0.24)
        h = AH + (T.foot_low(0.0) - T.foot_low(pitch))
    else:
        t = (p - 0.5) / 0.5
        f = -stride + 2.0 * stride * (0.5 - 0.5 * math.cos(math.pi * t))
        pitch = 20.0 * math.sin(math.pi * t)
        h = AH + lift * math.sin(math.pi * t) + (T.foot_low(0.0) - T.foot_low(pitch))
    return (f, h), pitch


def walk_poses(n=8):
    """Confident strut: chest out, cutlass carried upright at the near hand, free hand swinging, coat and cape streaming."""
    out = []
    for i in range(n):
        p = i / n
        (nf, nh), npitch = foot_cycle(p)
        (bf, bh), bpitch = foot_cycle(p + 0.5)
        bob = math.cos(4.0 * math.pi * (p - 0.08))
        hip_y = 31.8 - 1.0 * bob
        lean = 4.5 + 1.6 * math.sin(4.0 * math.pi * p)
        cyc = math.cos(2.0 * math.pi * p)
        syc = math.sin(2.0 * math.pi * p)
        out.append(dict(
            hip=(0.4, hip_y), lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            # cutlass carried upright, bobbing with the stride
            sabre=(8.2 + 1.2 * cyc, 31.8 + 0.9 * math.cos(4.0 * math.pi * p), 64.0 + 6.0 * syc),
            near_elbow='down',
            # free (far) hand swings in front of the coat
            far_hand=(0.8 + 3.2 * cyc, 31.6 + 0.6 * math.sin(4.0 * math.pi * p)),
            far_front=True, far_elbow='down',
            head_tilt=1.5 + 1.0 * syc, head_bob=(0.0, 0.35 * math.cos(4.0 * math.pi * (p - 0.05))),
            sash_sway=(1.0 + 0.5 * syc, 0.15 + 0.25 * cyc), sash_wind=0.10,
            plume=(0.45 + 0.3 * syc, 0.15 + 0.25 * cyc),
            mouth=0,
        ))
    return out


def alert_poses():
    """Startled hunch, then snaps upright, sweeps the cutlass up to a high guard, barks, settles into a duelling guard."""
    front, back = (4.6, AH), (-5.2, AH)
    return [
        # 0: caught off guard, hunched back
        dict(hip=(-0.6, 31.6), lean=-4.0, head_tilt=-6.0, mouth=0, look=0.0,
             front_ankle=front, back_ankle=back,
             sabre=(8.8, 31.0, -34.0), far_hand=(-2.6, 31.0), far_elbow='back',
             sash_sway=(-0.7, 0.4), plume=(-0.45, 0.35)),
        # 1: snaps upright, cutlass swept up high in front, off-hand jumps to the knife bandolier
        dict(hip=(0.0, 33.0), lean=2.0, head_tilt=2.0, mouth=0, look=0.0,
             front_ankle=(4.6, AH), back_ankle=(-5.0, AH),
             sabre=(12.2, 38.4, 40.0), near_elbow='down',
             far_hand=(2.6, 44.6), far_front=True, far_elbow='back',
             sash_sway=(-0.8, 0.5), plume=(-0.5, 0.55)),
        # 2: level the cutlass at the target and bark
        dict(hip=(0.2, 32.9), lean=4.0, head_tilt=3.0, mouth=1, look=0.0,
             front_ankle=(4.8, AH), back_ankle=(-5.2, AH),
             sabre=(12.0, 36.0, 8.0), near_elbow='down',
             far_hand=(1.6, 44.4), far_front=True, far_elbow='back',
             sash_sway=(-0.3, 0.3), plume=(-0.2, 0.3)),
        # 3: settles into the duelling guard, off-hand back behind the hip
        dict(hip=(0.0, 32.7), lean=3.0, head_tilt=2.0, mouth=0,
             front_ankle=(4.4, AH), back_ankle=(-5.0, AH),
             sabre=(11.0, 33.6, -8.0), far_hand=(-2.0, 31.8), far_elbow='back',
             sash_sway=(0.2, 0.1), plume=(0.05, 0.1)),
    ]


def attack_slash_poses():
    """Officer's Cut: draws the cutlass up in front of the shoulder, raises it overhead on a step-in, brings it down in a
    diagonal cut with a steel-white smear, low follow-through, then recovers to the guard."""
    front0, back0 = (4.6, AH), (-5.2, AH)
    return [
        # 0: guard (telegraph starts)
        dict(hip=(0.0, 32.5), lean=3.0, head_tilt=2.0, mouth=0,
             front_ankle=front0, back_ankle=back0,
             sabre=(10.8, 33.8, 2.0), far_hand=(-1.4, 34.6), far_front=True, far_elbow='back',
             sash_sway=(0.2, 0.1), plume=(0.1, 0.1)),
        # 1: wind-up - weight shifts back, cutlass drawn up across the chest, blade rising in front of the face
        dict(hip=(0.6, 31.9), lean=-5.0, head_tilt=0.0, mouth=0,
             front_ankle=(4.8, AH), back_ankle=(-5.4, AH),
             sabre=(10.2, 42.2, 98.0), sabre_front=True, near_elbow='down',
             far_hand=(8.2, 40.2), far_front=True, far_elbow='down',
             sash_sway=(0.8, -0.2), plume=(0.5, -0.1)),
        # 2: full coil (telegraph ends) - cutlass cocked high, blade tilted back over the shoulder
        dict(hip=(0.8, 31.6), lean=-8.0, head_tilt=0.0, mouth=0,
             front_ankle=(5.0, AH), back_ankle=(-5.6, AH),
             sabre=(11.4, 43.2, 116.0), sabre_front=True, near_elbow='down',
             far_hand=(9.6, 39.2), far_front=True, far_elbow='down',
             sash_sway=(1.1, -0.3), plume=(0.65, -0.15)),
        # 3: cut starts - step in, cutlass sweeps overhead, the leading edge of the smear appears
        dict(hip=(2.2, 31.6), lean=9.0, head_tilt=3.0, mouth=1,
             front_ankle=(8.2, AH), back_ankle=ank(-6.4, -22.0), back_pitch=-22.0,
             sabre=(9.4, 49.0, 96.0), sabre_front=True, near_elbow='up',
             far_hand=(-2.2, 36.0), far_front=False, far_elbow='back',
             swing=dict(pivot=(6.6, 45.0), r_out=28.0, a0=70.0, a1=40.0, band=6.0, tones=1),
             sash_sway=(0.2, 0.6), plume=(-0.5, 0.5), sash_wind=0.12),
        # 4: the cut - blade sweeping forward-down with the full steel-white smear
        dict(hip=(3.0, 31.2), lean=12.0, head_tilt=4.0, mouth=1,
             front_ankle=(8.6, AH), back_ankle=ank(-6.6, -26.0), back_pitch=-26.0,
             sabre=(13.8, 38.4, 8.0), near_elbow='down',
             far_hand=(-4.4, 35.0), far_front=False, far_elbow='back',
             swing=dict(pivot=(6.8, 44.4), r_out=30.0, a0=84.0, a1=-2.0, band=6.5, tones=3),
             sash_sway=(-0.6, 0.8), plume=(-0.9, 0.7), sash_wind=0.16),
        # 5: low follow-through, smear fading
        dict(hip=(3.0, 30.6), lean=14.0, head_tilt=5.0, mouth=1,
             front_ankle=(8.6, AH), back_ankle=ank(-6.6, -28.0), back_pitch=-28.0,
             sabre=(13.4, 30.4, -42.0), near_elbow='down',
             far_hand=(-5.4, 36.0), far_front=False, far_elbow='back',
             swing=dict(pivot=(6.8, 43.8), r_out=29.0, a0=26.0, a1=-56.0, band=6.0, tones=2),
             sash_sway=(-0.8, 0.5), plume=(-0.7, 0.5), sash_wind=0.10),
        # 6: follow-through settles, smear gone
        dict(hip=(2.4, 31.0), lean=12.0, head_tilt=4.0, mouth=0,
             front_ankle=(8.0, AH), back_ankle=ank(-6.2, -20.0), back_pitch=-20.0,
             sabre=(12.6, 28.6, -56.0), near_elbow='down',
             far_hand=(-5.0, 34.8), far_front=False, far_elbow='back',
             sash_sway=(-0.3, 0.3), plume=(-0.3, 0.3)),
        # 7: pushes back up out of the lunge
        dict(hip=(1.4, 32.0), lean=8.0, head_tilt=3.0, mouth=0,
             front_ankle=(6.2, AH), back_ankle=(-5.8, AH),
             sabre=(11.6, 31.8, -42.0), far_hand=(-3.2, 33.6), far_front=False, far_elbow='back',
             sash_sway=(0.2, 0.1), plume=(0.1, 0.15)),
        # 8: back to the guard
        dict(hip=(0.6, 32.5), lean=5.0, head_tilt=2.0, mouth=0,
             front_ankle=(5.2, AH), back_ankle=(-5.4, AH),
             sabre=(10.8, 33.4, -16.0), far_hand=(-2.2, 31.8), far_elbow='back',
             sash_sway=(0.2, 0.0), plume=(0.0, 0.1)),
    ]


def attack_throw_poses():
    """Throwing Knife: off-hand draws a knife from the chest bandolier, raises and cocks it high beside the head while the
    cutlass aims, whips the knife forward with a blur, follows through across the body, then recovers to the guard."""
    front, back = (4.6, AH), (-5.2, AH)
    return [
        # 0: guard, off-hand at the bandolier
        dict(hip=(0.0, 32.6), lean=3.0, head_tilt=1.0, mouth=0,
             front_ankle=front, back_ankle=back,
             sabre=(10.6, 33.6, -6.0), near_elbow='down',
             far_hand=(2.2, 44.2), far_front=True, far_elbow='back',
             sash_sway=(0.2, 0.1), plume=(0.1, 0.1)),
        # 1: off-hand pulls a knife up from the bandolier
        dict(hip=(0.0, 32.5), lean=1.0, head_tilt=0.0, mouth=0,
             front_ankle=front, back_ankle=back,
             sabre=(10.8, 34.0, 6.0), near_elbow='down',
             far_hand=(2.0, 45.2), far_front=True, far_elbow='back',
             knife=(2.4, 45.8, 72.0),
             sash_sway=(0.0, 0.2), plume=(-0.1, 0.2)),
        # 2: raises the knife beside the head, weight shifts back, cutlass starts to aim
        dict(hip=(-0.2, 32.2), lean=-4.0, head_tilt=1.0, mouth=0,
             front_ankle=(5.0, AH), back_ankle=(-5.4, AH),
             sabre=(12.2, 35.8, 16.0), near_elbow='down',
             far_hand=(5.6, 50.4), far_front=True, far_elbow='down',
             knife=(5.8, 51.2, 92.0),
             sash_sway=(0.6, 0.3), plume=(0.4, 0.3)),
        # 3: full coil (telegraph ends) - knife cocked high, tilted back, cutlass levelled at the target
        dict(hip=(-0.4, 31.9), lean=-8.0, head_tilt=1.0, mouth=1,
             front_ankle=(5.4, AH), back_ankle=(-5.8, AH),
             sabre=(12.8, 36.4, 22.0), near_elbow='down',
             far_hand=(7.6, 52.6), far_front=True, far_elbow='down',
             knife=(7.8, 53.4, 100.0),
             sash_sway=(1.0, 0.4), plume=(0.6, 0.35)),
        # 4: the throw - knife leaves the hand with a blur, body whips forward
        dict(hip=(2.0, 31.6), lean=8.0, head_tilt=3.0, mouth=1,
             front_ankle=(8.0, AH), back_ankle=ank(-6.2, -22.0), back_pitch=-22.0,
             sabre=(8.6, 34.0, -24.0), near_elbow='down',
             far_hand=(12.4, 53.2), far_front=True, far_elbow='down',
             knife=(15.8, 53.0, -3.0), knife_blur=True,
             sash_sway=(-0.5, 0.7), plume=(-0.8, 0.6), sash_wind=0.14),
        # 5: follow-through, arm whips down across the body
        dict(hip=(2.6, 31.2), lean=12.0, head_tilt=4.0, mouth=1,
             front_ankle=(8.2, AH), back_ankle=ank(-6.4, -26.0), back_pitch=-26.0,
             sabre=(8.0, 32.4, -34.0), near_elbow='down',
             far_hand=(14.4, 45.2), far_front=True, far_elbow='down',
             sash_sway=(-0.7, 0.6), plume=(-0.9, 0.6), sash_wind=0.12),
        # 6: recoil
        dict(hip=(2.2, 31.8), lean=9.0, head_tilt=3.0, mouth=0,
             front_ankle=(7.6, AH), back_ankle=ank(-6.0, -16.0), back_pitch=-16.0,
             sabre=(9.0, 33.0, -28.0), near_elbow='down',
             far_hand=(10.6, 39.8), far_front=True, far_elbow='down',
             sash_sway=(-0.2, 0.3), plume=(-0.3, 0.3)),
        # 7: settles, off-hand swings down
        dict(hip=(1.2, 32.4), lean=5.0, head_tilt=2.0, mouth=0,
             front_ankle=(6.0, AH), back_ankle=(-5.6, AH),
             sabre=(10.0, 33.4, -18.0), far_hand=(2.0, 34.2), far_front=True, far_elbow='down',
             sash_sway=(0.2, 0.1), plume=(0.05, 0.15)),
        # 8: back to the guard
        dict(hip=(0.4, 32.6), lean=4.0, head_tilt=2.0, mouth=0,
             front_ankle=(5.2, AH), back_ankle=(-5.4, AH),
             sabre=(10.6, 33.4, -12.0), far_hand=(-1.6, 32.0), far_elbow='back',
             sash_sway=(0.0, 0.0), plume=(0.0, 0.1)),
    ]


def rally_poses():
    """Rallying Cry (telegraph 0.6 s, buff 6 s): braces, hoists the cutlass high and bellows with sound arcs, then points the blade forward."""
    front, back = (4.8, AH), (-5.4, AH)
    arcs = lambda r0, r1: dict(centre=(7.6, 57.4), radii=[r0, r1], a0=-34.0, a1=44.0, band=2.1)
    return [
        # 0: braces, chin down, draws breath
        dict(hip=(0.0, 31.8), lean=4.0, head_tilt=5.0, mouth=0, look=0.0,
             front_ankle=front, back_ankle=back,
             sabre=(8.8, 33.0, -22.0), far_hand=(-2.8, 31.4), far_elbow='back',
             sash_sway=(0.2, 0.1), plume=(0.1, -0.05)),
        # 1: cutlass starts to rise, off-hand swings back
        dict(hip=(0.0, 32.2), lean=1.0, head_tilt=0.0, mouth=0, look=0.0,
             front_ankle=front, back_ankle=back,
             sabre=(9.8, 38.0, 36.0), near_elbow='down',
             far_hand=(-4.8, 33.6), far_elbow='back',
             sash_sway=(-0.3, 0.3), plume=(-0.3, 0.3)),
        # 2: cutlass hoisted high, head back, the bellow begins
        dict(hip=(0.0, 33.0), lean=-2.0, head_tilt=-10.0, mouth=1, look=0.0,
             front_ankle=front, back_ankle=(-5.6, AH),
             sabre=(11.0, 57.0, 80.0), near_elbow='down',
             far_hand=(-6.0, 36.6), far_elbow='back',
             sash_sway=(-1.0, 0.8), plume=(-0.5, 0.8),
             shout=arcs(15.0, 20.5)),
        # 3: peak of the cry - cutlass straight up, chest out
        dict(hip=(0.0, 33.2), lean=-5.0, head_tilt=-14.0, mouth=1, look=0.0,
             front_ankle=front, back_ankle=(-5.8, AH),
             sabre=(11.6, 58.2, 87.0), near_elbow='down',
             far_hand=(-6.8, 35.0), far_elbow='back',
             sash_sway=(-1.3, 1.0), plume=(-0.65, 1.05),
             shout=arcs(15.5, 22.5)),
        # 4: holds the bellow
        dict(hip=(0.0, 33.0), lean=-4.0, head_tilt=-12.0, mouth=1, look=0.0,
             front_ankle=front, back_ankle=(-5.8, AH),
             sabre=(11.4, 57.8, 84.0), near_elbow='down',
             far_hand=(-6.4, 35.8), far_elbow='back',
             sash_sway=(-1.0, 0.8), plume=(-0.45, 0.8),
             shout=arcs(21.5, 28.0)),
        # 5: sweeps the cutlass down-forward
        dict(hip=(0.6, 32.4), lean=3.0, head_tilt=-2.0, mouth=1, look=0.0,
             front_ankle=front, back_ankle=(-5.6, AH),
             sabre=(13.6, 45.6, 24.0), near_elbow='down',
             far_hand=(-5.0, 33.6), far_elbow='back',
             sash_sway=(0.4, 0.3), plume=(0.3, 0.2)),
        # 6: the command point - blade thrust at the enemy
        dict(hip=(1.2, 32.0), lean=8.0, head_tilt=4.0, mouth=1, look=0.0,
             front_ankle=(5.6, AH), back_ankle=(-5.8, AH),
             sabre=(14.4, 37.8, 8.0), near_elbow='down',
             far_hand=(-5.4, 35.6), far_elbow='back',
             sash_sway=(-0.4, 0.5), plume=(-0.35, 0.3)),
        # 7: holds the point
        dict(hip=(1.2, 32.2), lean=7.0, head_tilt=3.0, mouth=0, look=0.0,
             front_ankle=(5.6, AH), back_ankle=(-5.8, AH),
             sabre=(14.2, 38.2, 12.0), near_elbow='down',
             far_hand=(-5.2, 35.4), far_elbow='back',
             sash_sway=(-0.2, 0.25), plume=(-0.15, 0.15)),
    ]


def hurt_poses():
    """Sharp flinch: head and hat snapped back, cutlass knocked up and aside, off-hand flung out, hat tilts, plume whips forward."""
    return [
        # 0: impact
        dict(hip=(-1.4, 32.2), lean=-9.0, head_tilt=-10.0, mouth=1, look=0.0,
             front_ankle=(5.0, AH), back_ankle=(-4.6, AH),
             sabre=(8.8, 36.0, 52.0), near_elbow='down',
             far_hand=(-5.2, 36.0), far_elbow='back',
             sash_sway=(1.0, 0.4), plume=(0.85, 0.45)),
        # 1: deepest recoil, back foot gives way
        dict(hip=(-2.6, 31.4), lean=-14.0, head_tilt=-16.0, mouth=1, look=0.0,
             front_ankle=(5.2, AH), back_ankle=(-6.4, AH),
             sabre=(7.4, 38.0, 78.0), near_elbow='back',
             far_hand=(-6.0, 38.4), far_elbow='back',
             sash_sway=(1.5, 0.7), plume=(1.25, 0.75)),
        # 2: recovers, cutlass swings back down in front
        dict(hip=(-1.0, 32.2), lean=-4.0, head_tilt=-4.0, mouth=0, look=0.0,
             front_ankle=(4.8, AH), back_ankle=(-5.4, AH),
             sabre=(9.6, 34.4, 6.0), near_elbow='down',
             far_hand=(-3.6, 33.0), far_elbow='back',
             sash_sway=(0.5, 0.2), plume=(0.4, 0.2)),
    ]


def die_poses():
    """Struck, staggers back, the hat flies off, drops to one knee, pitches backward; landing frame and two lying frames
    (flat on his back, hat, cutlass and knife settling on the floor)."""
    up = [
        # 0: struck
        dict(hip=(-1.2, 32.0), lean=-9.0, head_tilt=-11.0, mouth=1, look=0.0,
             front_ankle=(4.8, AH), back_ankle=(-4.6, AH),
             sabre=(8.8, 35.6, 50.0), near_elbow='down',
             far_hand=(-5.2, 35.2), far_elbow='back',
             sash_sway=(1.0, 0.4), plume=(0.85, 0.45)),
        # 1: staggers back, blade thrown up, off-hand flails
        dict(hip=(-3.0, 31.4), lean=-14.0, head_tilt=-17.0, mouth=1, look=0.0,
             front_ankle=(4.0, AH), back_ankle=(-7.0, AH),
             sabre=(7.0, 38.4, 84.0), near_elbow='back',
             far_hand=(-6.8, 38.6), far_elbow='back',
             sash_sway=(1.5, 0.8), plume=(1.2, 0.8)),
        # 2: knees give way, the hat lifts off his head
        dict(hip=(-2.6, 26.0), lean=-15.0, head_tilt=-9.0, mouth=1, look=0.0,
             front_ankle=(4.8, AH), back_ankle=(-5.8, AH),
             sabre=(6.2, 34.4, 98.0), near_elbow='back',
             far_hand=(-6.8, 30.4), far_elbow='back',
             hat=False, hat_fly=(-2.0, 77.0, 32.0),
             sash_sway=(1.0, 0.8), plume=(0.6, 0.6)),
        # 3: down on one knee, the hat tumbling up and back
        dict(hip=(-3.2, 19.4), lean=-5.0, head_tilt=5.0, mouth=1, look=0.0,
             front_ankle=(5.6, AH), back_ankle=ank(-10.2, -32.0), back_knee=(-4.2, 5.8), back_pitch=-32.0,
             sabre=(4.6, 28.6, 62.0), near_elbow='down',
             far_hand=(-4.8, 23.0), far_elbow='back',
             hat=False, hat_fly=(1.0, 70.0, 58.0),
             sash_sway=(0.4, 1.0), plume=(0.3, 0.3)),
    ]
    lie = [
        # 4: falling flat on his back, still in the air, cutlass and hat tumbling above him
        T.build_lying(lift=7.5, breath=0.0, arm='up', mouth=1, eye_open=False,
                      sabre=(22.0, 16.0, 58.0), hat=(3.0, 26.0, 96.0), plume=(0.3, 0.9)),
        # 5: lands flat, one arm still up, hat and cutlass hitting the floor
        T.build_lying(lift=2.8, breath=0.0, arm='up', mouth=1, eye_open=False,
                      sabre=(18.0, 8.8, 22.0), hat=(4.5, 6.8, 8.0), plume=(0.2, 0.8)),
        # 6: settles, arm dropping
        T.build_lying(lift=0.6, breath=0.0, arm='up', mouth=0, eye_open=False,
                      sabre=(15.2, 6.2, -2.0), hat=(1.0, 4.9, 2.0), plume=(0.0, 1.3)),
        # 7: final rest
        T.build_lying(lift=0.0, breath=0.0, arm='ground', mouth=0, eye_open=False,
                      sabre=(14.0, 5.2, -7.0), hat=(0.0, 3.0, -6.0), plume=(-0.2, 1.4)),
    ]
    return [T.build_upright(p).image() for p in up] + [im.image() for im in lie]


def anim_table():
    """OrderedDict name -> dict(fps, loop, build). build() -> list[Image]."""
    t = OrderedDict()

    def upright(poses):
        return lambda: [T.build_upright(p).image() for p in poses]

    t['idle'] = dict(fps=6, loop=True, build=upright(idle_poses()))
    t['walk'] = dict(fps=11, loop=True, build=upright(walk_poses(8)))
    t['alert'] = dict(fps=12, loop=False, build=upright(alert_poses()))
    t['attack_slash'] = dict(fps=11, loop=False, build=upright(attack_slash_poses()))
    t['attack_throw'] = dict(fps=12, loop=False, build=upright(attack_throw_poses()))
    t['behavior_rally'] = dict(fps=8, loop=False, build=upright(rally_poses()))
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


def main():
    out_dir = Path(__file__).resolve().parent / '_preview'
    out_dir.mkdir(exist_ok=True)
    table = anim_table()
    for name, spec in table.items():
        frames = spec['build']()
        cols = 5 if len(frames) > 4 else len(frames)
        save_sheet(frames, out_dir / f'{name}.png', cols=cols, zoom=4)
        boxes = [f.getbbox() for f in frames]
        print(name, len(frames), 'frames', 'top', min(b[1] for b in boxes), 'left', min(b[0] for b in boxes),
              'right', max(b[2] for b in boxes), 'bottom', max(b[3] for b in boxes))


if __name__ == '__main__':
    main()
