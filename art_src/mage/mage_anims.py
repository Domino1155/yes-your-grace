"""Realmbreakers — Mage animation definitions, frame export helpers and contact sheets."""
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
import mage_draw as T

AH = T.ANKLE_H
HIP = T.HIP_H

STAFF_IDLE = (9.0, 25.6, 88.0)


def idle_poses():
    base = dict(staff=STAFF_IDLE, head='flame', head_size=1.0, flicker=0.0, far_hand=(-6.4, 21.0))
    return [
        dict(base),
        dict(base, staff=(9.0, 25.9, 88.0), flicker=0.6, head_size=1.04, hip=(0.0, HIP + 0.4), head_bob=(0.0, 0.4),
             robe_sway=(0.3, 0.0), far_hand=(-6.4, 21.4)),
        dict(base, staff=(9.1, 26.2, 88.4), flicker=-0.4, head_size=1.08, hip=(0.0, HIP + 0.8), head_bob=(0.0, 0.7),
             robe_sway=(0.6, -0.2), robe_flare=0.3, lean=-0.8, far_hand=(-6.5, 21.8)),
        dict(base, staff=(9.0, 25.9, 88.0), flicker=0.5, head_size=1.03, hip=(0.0, HIP + 0.4), head_bob=(0.0, 0.3),
             robe_sway=(0.3, 0.0), far_hand=(-6.4, 21.3)),
    ]


def foot_cycle(p, stride=6.4, lift=4.4):
    """Light gliding run foot path. Returns ((f, h), pitch)."""
    p = p % 1.0
    if p < 0.5:
        t = p / 0.5
        f = stride - 2.0 * stride * t
        pitch = 14.0 * max(0.0, 1.0 - t / 0.3) - 26.0 * max(0.0, (t - 0.74) / 0.26)
        h = AH + 0.05 * max(0.0, -pitch)
    else:
        t = (p - 0.5) / 0.5
        f = -stride + 2.0 * stride * (0.5 - 0.5 * math.cos(math.pi * t))
        h = AH + lift * math.sin(math.pi * t)
        pitch = 20.0 * math.sin(math.pi * t)
    return (f, h), pitch


def run_poses(n=8):
    out = []
    for i in range(n):
        p = i / n
        (nf, nh), npitch = foot_cycle(p)
        (bf, bh), bpitch = foot_cycle(p + 0.5)
        bob = math.cos(4.0 * math.pi * (p - 0.08))
        hip_y = 25.2 - 1.3 * bob
        lean = 11.0 + 1.5 * math.sin(4.0 * math.pi * p)
        cyc = math.cos(2.0 * math.pi * p)
        syc = math.sin(2.0 * math.pi * p)
        out.append(dict(
            hip=(0.0, hip_y),
            lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            staff=(10.5 + 0.6 * syc, 28.4 + 0.8 * math.sin(4.0 * math.pi * p), 66.0 + 5.0 * syc),
            head='flame', head_size=1.0, flicker=-0.6 - 0.7 * syc,
            near_elbow='down',
            far_hand=(-7.2 + 2.2 * cyc, 21.8 + 1.2 * syc), far_elbow='back',
            robe_sway=(-0.8 - 0.4 * syc, 0.3), robe_lift=6.2 + 0.5 * math.sin(4.0 * math.pi * p),
            robe_wind=0.42, robe_flare=0.4,
            head_bob=(0.0, 0.3 * math.sin(4.0 * math.pi * p)), head_tilt=6.0, hat_tilt=3.0, look=0.1,
        ))
    return out


def jump_poses():
    return [
        # 0: crouch
        dict(hip=(0.2, 20.6), lean=13.0, front_ankle=(5.8, AH), back_ankle=(-5.8, AH),
             staff=(9.6, 24.0, 84.0), head='flame', head_size=0.95, far_hand=(-5.8, 16.0), far_elbow='back',
             robe_sway=(-0.3, 0.2), head_tilt=3.0, head_bob=(0.0, -0.3)),
        # 1: launch
        dict(hip=(0.4, 31.6), lean=4.0, front_ankle=(4.8, 12.0), front_pitch=18.0,
             back_ankle=(-5.2, 8.2), back_pitch=-30.0,
             staff=(10.0, 31.0, 82.0), flicker=0.5, far_hand=(-7.2, 26.0), far_elbow='back',
             robe_lift=1.6, robe_wind=0.16, robe_sway=(0.0, 0.4), head_tilt=7.0, hat_tilt=2.0),
        # 2: apex tuck
        dict(hip=(0.4, 34.0), lean=2.0, front_ankle=(5.2, 15.4), front_pitch=14.0,
             back_ankle=(-4.2, 12.4), back_pitch=20.0,
             staff=(10.4, 33.0, 78.0), flicker=-0.4, far_hand=(-6.6, 29.0), far_elbow='back',
             robe_lift=-1.0, robe_wind=0.06, robe_sway=(0.2, 0.0), head_tilt=4.0, hat_tilt=1.0),
    ]


def fall_poses():
    return [
        dict(hip=(0.4, 32.6), lean=3.0, front_ankle=(5.0, 12.6), front_pitch=18.0,
             back_ankle=(-5.4, 10.0), back_pitch=26.0, staff=(10.8, 34.4, 72.0), flicker=-0.5,
             far_hand=(-7.8, 28.4), far_elbow='back', robe_lift=3.0, robe_wind=0.12, robe_sway=(0.8, 0.0),
             robe_flare=0.8, head_tilt=4.0, hat_tilt=-3.0),
        dict(hip=(0.4, 32.2), lean=4.0, front_ankle=(4.8, 13.6), front_pitch=22.0,
             back_ankle=(-5.6, 9.2), back_pitch=22.0, staff=(11.0, 34.2, 76.0), flicker=-0.8,
             far_hand=(-8.2, 27.8), far_elbow='back', robe_lift=2.2, robe_wind=0.2, robe_sway=(1.6, 0.2),
             robe_flare=1.0, head_tilt=5.0, hat_tilt=-5.0),
        dict(hip=(0.4, 32.8), lean=2.5, front_ankle=(5.1, 12.2), front_pitch=16.0,
             back_ankle=(-5.2, 10.4), back_pitch=28.0, staff=(10.6, 34.8, 70.0), flicker=-0.3,
             far_hand=(-7.4, 28.8), far_elbow='back', robe_lift=3.4, robe_wind=0.1, robe_sway=(0.2, 0.0),
             robe_flare=0.7, head_tilt=3.0, hat_tilt=-2.0),
    ]


def land_poses():
    return [
        dict(hip=(0.4, 20.8), lean=13.0, front_ankle=(5.8, AH), back_ankle=(-6.0, AH),
             staff=(9.8, 24.4, 84.0), head_size=0.95, far_hand=(-6.2, 16.2), far_elbow='back',
             robe_sway=(-0.2, 0.0), robe_wind=0.1, head_tilt=0.0),
        dict(hip=(0.4, 24.8), lean=5.0, front_ankle=(5.6, AH), back_ankle=(-5.8, AH),
             staff=(9.2, 25.0, 87.0), far_hand=(-6.4, 19.4), far_elbow='back',
             robe_sway=(0.2, 0.0), robe_wind=0.04, head_tilt=1.0),
    ]


def aim_up_poses():
    base = dict(hip=(0.0, HIP - 0.3), lean=-3.0, head_tilt=12.0, staff=(9.8, 35.0, 78.0), head='flame',
                head_size=1.08, flicker=0.0, far_hand=(10.6, 38.6), far_elbow='down', robe_sway=(-0.3, 0.0))
    return [
        dict(base),
        dict(base, staff=(9.9, 35.4, 79.0), flicker=0.7, head_size=1.12, far_hand=(10.8, 39.0), head_tilt=13.0,
             hip=(0.0, HIP - 0.1), robe_sway=(-0.5, 0.1), head_bob=(0.0, 0.2)),
        dict(base, staff=(9.8, 35.2, 78.4), flicker=-0.5, head_size=1.16, far_hand=(10.7, 38.7), head_tilt=12.5,
             hip=(0.0, HIP - 0.2), robe_sway=(-0.4, 0.0)),
        dict(base, staff=(9.9, 35.6, 79.4), flicker=0.6, head_size=1.10, far_hand=(10.9, 39.2), head_tilt=13.4,
             hip=(0.0, HIP - 0.1), robe_sway=(-0.6, 0.1), head_bob=(0.0, 0.2)),
    ]


def attack_poses():
    return [
        # 0: ready
        dict(lean=2.0, hip=(0.4, HIP), staff=(9.4, 26.6, 84.0), head_size=1.02, far_hand=(8.2, 31.6),
             far_elbow='down', head_tilt=3.0, front_ankle=(5.6, AH), back_ankle=(-5.4, AH)),
        # 1: gather flame (staff lifts slightly forward, flame swells clear of the face)
        dict(lean=-4.0, hip=(-0.6, 26.2), staff=(8.4, 29.2, 74.0), head_size=1.2, flicker=0.8, far_hand=(9.0, 33.0),
             far_elbow='down', head_tilt=5.0, front_ankle=(5.6, AH), back_ankle=(-5.6, AH), robe_sway=(-0.6, 0.0)),
        # 2: release (thrust the staff forward, flame bursts)
        dict(lean=9.0, hip=(1.6, 25.8), staff=(11.6, 29.8, 44.0), head_size=1.25, flicker=-0.3, burst=1.0,
             burst_dir=44.0, far_hand=(11.8, 29.6), far_elbow='down', head_tilt=4.0, front_ankle=(7.4, AH),
             back_ankle=(-5.6, AH), robe_sway=(-1.2, 0.2), robe_lift=0.6, robe_wind=0.1),
        # 3: hold after release
        dict(lean=8.0, hip=(1.4, 26.0), staff=(11.8, 30.2, 42.0), head_size=1.2, flicker=-0.2, burst=0.55,
             burst_dir=42.0, far_hand=(12.0, 30.2), far_elbow='down', head_tilt=4.0, front_ankle=(7.2, AH),
             back_ankle=(-5.6, AH), robe_sway=(-1.0, 0.2), robe_lift=0.4),
        # 4: settle
        dict(lean=4.0, hip=(0.8, 26.2), staff=(10.2, 28.4, 64.0), head_size=1.1, flicker=0.4, burst=0.22,
             burst_dir=64.0, far_hand=(7.6, 30.8), far_elbow='down', head_tilt=3.0, front_ankle=(6.2, AH),
             back_ankle=(-5.6, AH), robe_sway=(-0.4, 0.1)),
        # 5: near ready
        dict(lean=2.0, hip=(0.4, 26.4), staff=(9.4, 27.2, 80.0), head_size=1.04, flicker=0.2, far_hand=(2.0, 27.2),
             far_elbow='down', head_tilt=1.0, front_ankle=(5.6, AH), back_ankle=(-5.4, AH), robe_sway=(-0.1, 0.0)),
        # 6: ready stance
        dict(staff=STAFF_IDLE, far_hand=(-6.0, 21.6), far_elbow='back', head_tilt=0.5),
    ]


def attack_up_poses():
    return [
        # 0: ready
        dict(lean=2.0, hip=(0.6, HIP - 0.4), staff=(9.4, 26.0, 86.0), head_size=1.0, far_hand=(-5.4, 22.4),
             far_elbow='back', head_tilt=5.0, front_ankle=(5.6, AH), back_ankle=(-5.4, AH)),
        # 1: gather low (staff points forward-low, body coils)
        dict(lean=8.0, hip=(0.8, 24.4), staff=(10.8, 24.2, 16.0), head_size=1.05, flicker=0.5, far_hand=(8.0, 26.4),
             far_elbow='down', head_tilt=6.0, front_ankle=(6.0, AH), back_ankle=(-5.6, AH),
             robe_sway=(-0.5, 0.0), robe_wind=0.06),
        # 2: rising
        dict(lean=0.0, hip=(1.0, 26.2), staff=(10.8, 32.4, 58.0), head_size=1.12, flicker=0.6, burst=0.35,
             burst_dir=58.0, far_hand=(9.4, 34.8), far_elbow='down', head_tilt=9.0, front_ankle=(6.6, AH),
             back_ankle=(-5.6, AH), robe_sway=(-0.7, 0.1), robe_lift=0.4),
        # 3: peak (staff up, flame bursts)
        dict(lean=-6.0, hip=(0.8, 27.4), staff=(9.4, 36.0, 86.0), head_size=1.25, flicker=0.2, burst=1.0,
             burst_dir=86.0, far_hand=(9.4, 40.2), far_elbow='down', head_tilt=14.0, front_ankle=(5.6, AH),
             back_ankle=(-5.6, AH), robe_sway=(-0.5, 0.3), robe_lift=0.8, robe_wind=0.1, mouth_open=True),
        # 4: fade
        dict(lean=-3.0, hip=(0.6, 26.8), staff=(9.4, 35.0, 86.0), head_size=1.15, flicker=0.4, burst=0.4,
             burst_dir=86.0, far_hand=(9.0, 38.6), far_elbow='down', head_tilt=10.0, front_ankle=(5.6, AH),
             back_ankle=(-5.6, AH), robe_sway=(-0.3, 0.2), robe_lift=0.5),
        # 5: recover
        dict(lean=1.0, hip=(0.4, 26.4), staff=(9.2, 28.2, 86.0), flicker=0.3, far_hand=(-5.0, 23.4), far_elbow='back',
             head_tilt=3.0, front_ankle=(5.6, AH), back_ankle=(-5.4, AH), robe_sway=(-0.1, 0.0)),
    ]


def ability_poses():
    return [
        # 0: tome opens, flame dims
        dict(lean=0.0, hip=(0.2, 26.4), staff=(10.0, 26.4, 70.0), head='flame', head_size=0.85, flicker=0.3,
             far_hand=(8.6, 29.6), far_elbow='down', tome=(9.4, 32.6, -10.0, 0.3), head_tilt=4.0,
             robe_sway=(-0.2, 0.1)),
        # 1: crystal forms, staff swings forward
        dict(lean=3.0, hip=(0.6, 26.2), staff=(10.6, 26.6, 44.0), head='crystal', head_size=0.8,
             far_hand=(11.0, 32.6), far_elbow='down', tome=(11.8, 35.4, -14.0, 0.6), head_tilt=5.0,
             robe_sway=(-0.4, 0.1), front_ankle=(6.0, AH)),
        # 2: peak (crystal blasts forward, tome glowing, frost burst)
        dict(lean=6.0, hip=(1.0, 25.8), staff=(11.2, 26.6, 16.0), head='crystal', head_size=1.2, burst=1.0,
             burst_dir=16.0, far_hand=(12.4, 34.4), far_elbow='down', tome=(13.2, 37.0, -16.0, 1.0), head_tilt=5.0,
             robe_sway=(-0.6, 0.2), robe_lift=0.4, mouth_open=True, front_ankle=(6.6, AH)),
        # 3: hold
        dict(lean=6.0, hip=(1.0, 25.8), staff=(11.3, 26.9, 13.0), head='crystal', head_size=1.1, burst=0.5,
             burst_dir=13.0, far_hand=(12.6, 34.9), far_elbow='down', tome=(13.4, 37.6, -15.0, 0.9), head_tilt=5.0,
             robe_sway=(-0.5, 0.2), robe_lift=0.3, mouth_open=True, front_ankle=(6.6, AH)),
        # 4: settle (crystal shrinks, tome lowers)
        dict(lean=3.0, hip=(0.6, 26.2), staff=(10.4, 26.8, 44.0), head='crystal', head_size=0.8,
             far_hand=(10.8, 32.2), far_elbow='down', tome=(11.6, 35.0, -12.0, 0.5), head_tilt=4.0,
             robe_sway=(-0.3, 0.1), front_ankle=(6.0, AH)),
        # 5: return
        dict(lean=0.0, hip=(0.2, 26.4), staff=(9.4, 26.2, 80.0), head='flame', head_size=0.9, flicker=0.3,
             far_hand=(-5.0, 22.6), far_elbow='back', head_tilt=2.0),
    ]


def hurt_poses():
    return [
        dict(hip=(-1.6, 24.8), lean=-10.0, head_tilt=-12.0, hat_tilt=-8.0, front_ankle=(5.6, AH),
             back_ankle=(-6.2, AH), staff=(8.2, 26.0, 70.0), head_size=0.9, flicker=-0.6, far_hand=(6.2, 31.6),
             far_elbow='down', robe_sway=(-1.4, 0.6), robe_wind=-0.15, mouth_open=True),
        dict(hip=(-2.6, 23.8), lean=-16.0, head_tilt=-16.0, hat_tilt=-12.0, front_ankle=(5.6, AH),
             back_ankle=(-6.4, AH), staff=(7.6, 25.6, 62.0), head_size=0.85, flicker=-0.9, far_hand=(7.8, 33.0),
             far_elbow='down', robe_sway=(-1.0, 1.2), robe_wind=-0.22, mouth_open=True),
        dict(hip=(-1.0, 25.2), lean=-5.0, head_tilt=-4.0, hat_tilt=-4.0, front_ankle=(5.4, AH),
             back_ankle=(-6.0, AH), staff=(8.6, 25.8, 80.0), far_hand=(-5.0, 22.2), far_elbow='back',
             robe_sway=(-0.4, 0.3), robe_wind=-0.08),
    ]


def knockdown_poses():
    return [
        dict(hip=(-2.8, 23.4), lean=-26.0, head_tilt=-14.0, hat_tilt=-12.0, front_ankle=(5.0, 7.4),
             front_pitch=16.0, back_ankle=(-5.4, AH), staff=(7.2, 27.4, 68.0), head_size=0.85, flicker=-0.8,
             far_hand=(6.8, 34.0), far_elbow='down', robe_sway=(-1.6, 0.6), robe_wind=-0.2, mouth_open=True),
        dict(hip=(-5.6, 18.6), lean=-56.0, head_tilt=-8.0, hat_tilt=-18.0, front_ankle=(5.2, 11.6),
             front_pitch=30.0, back_ankle=(-2.2, 10.0), back_pitch=20.0, staff=(5.2, 24.4, 56.0), head_size=0.8,
             flicker=-1.0, far_hand=(5.8, 26.6), far_elbow='down', robe_lift=3.0, robe_sway=(-1.6, 1.6),
             robe_wind=-0.3, mouth_open=True),
        dict(hip=(-7.6, 10.4), lean=-82.0, head_tilt=0.0, hat_tilt=-24.0, front_ankle=(6.8, 8.6), front_pitch=40.0,
             back_ankle=(2.0, 9.6), back_pitch=30.0, staff=(2.6, 17.4, 14.0), head='ember', head_size=0.9,
             far_hand=(4.0, 10.0), far_elbow='down', robe_lift=5.0, robe_sway=(-1.0, 1.2), robe_wind=-0.2),
    ]


def revive_poses():
    return [
        # 1: pushing up from the floor
        dict(hip=(-5.2, 12.8), lean=-50.0, head_tilt=12.0, front_ankle=(8.2, AH + 1.4), front_pitch=40.0,
             back_ankle=(1.4, AH + 1.0), back_pitch=30.0, staff=(5.4, 15.0, 84.0), head_size=0.9,
             far_hand=(5.6, 8.4), far_elbow='down', robe_sway=(-1.2, 0.6), robe_flare=1.0),
        # 2: on one knee (staff planted)
        dict(hip=(-3.2, 16.6), lean=-18.0, head_tilt=16.0, front_ankle=(6.4, AH), back_ankle=(-2.4, 7.6),
             back_pitch=-25.0, staff=(9.0, 18.6, 88.0), far_hand=(7.4, 21.2), far_elbow='down',
             robe_sway=(-0.6, 0.4)),
        # 3: crouch
        dict(hip=(-1.4, 20.4), lean=12.0, head_tilt=10.0, front_ankle=(6.0, AH), back_ankle=(-5.4, AH),
             back_pitch=-10.0, staff=(9.8, 22.6, 86.0), far_hand=(-5.8, 16.6), far_elbow='back',
             robe_sway=(-0.2, 0.2)),
        # 4: standing up
        dict(hip=(0.0, 24.8), lean=5.0, head_tilt=4.0, front_ankle=(5.6, AH), back_ankle=(-5.6, AH),
             staff=(9.2, 24.8, 87.0), far_hand=(-6.2, 19.6), far_elbow='back', robe_sway=(0.1, 0.0)),
    ]


def heal_poses():
    g = dict(staff=(9.2, 25.6, 87.0), head='flame', head_size=1.0, near_elbow='down')
    return [
        dict(g, far_hand=(2.4, 30.2), flask=(2.2, 33.0, 0.0), far_elbow='up'),
        dict(g, far_hand=(6.0, 36.6), flask=(6.6, 39.6, 16.0), far_elbow='down', head_tilt=3.0),
        dict(g, far_hand=(7.2, 41.6), flask=(7.8, 44.4, 40.0), far_elbow='down', head_tilt=8.0),
        dict(g, far_hand=(7.8, 43.2), flask=(8.2, 45.4, 72.0), far_elbow='down', head_tilt=17.0, lean=-2.0,
             hip=(0.0, HIP + 0.8), robe_sway=(0.0, 0.3), hat_tilt=-4.0),
        dict(g, far_hand=(6.2, 37.4), flask=(6.8, 40.4, 26.0), far_elbow='down', head_tilt=6.0),
        dict(g, far_hand=(2.4, 30.6), flask=(2.2, 33.4, -6.0), far_elbow='up', head_tilt=1.0),
    ]


def victory_poses():
    return [
        dict(hip=(0.0, HIP + 0.3), lean=-4.0, head_tilt=8.0, staff=(9.8, 36.6, 84.0), head='flame', head_size=1.2,
             flicker=0.0, far_hand=(12.4, 36.2), far_elbow='up', tome=(13.0, 39.4, -16.0, 0.9), robe_sway=(0.0, 0.4)),
        dict(hip=(0.0, HIP + 1.8), lean=-5.0, head_tilt=10.0, staff=(9.9, 38.2, 85.0), head_size=1.35, flicker=0.7,
             far_hand=(12.8, 37.8), far_elbow='up', tome=(13.4, 41.0, -17.0, 1.0), robe_lift=1.2,
             robe_sway=(0.2, -0.6), front_ankle=(4.8, 6.8), back_ankle=(-5.0, 6.6), front_pitch=14.0,
             back_pitch=14.0, mouth_open=True),
        dict(hip=(0.0, HIP + 0.9), lean=-4.0, head_tilt=9.0, staff=(9.8, 37.4, 84.0), head_size=1.28, flicker=-0.4,
             far_hand=(12.6, 36.8), far_elbow='up', tome=(13.2, 40.0, -16.0, 1.0), robe_sway=(0.0, 0.4),
             mouth_open=True),
        dict(hip=(0.0, HIP + 0.2), lean=-3.0, head_tilt=8.0, staff=(9.7, 36.4, 84.0), head_size=1.22, flicker=0.3,
             far_hand=(12.4, 36.0), far_elbow='up', tome=(13.0, 39.2, -16.0, 0.9), robe_sway=(0.0, 0.2)),
    ]



def showcase_poses():
    """Signature loop: gather and release flame, open the tome, conjure an ice crystal, settle."""
    idle = idle_poses()
    at = attack_poses()
    ab = ability_poses()
    return [
        idle[0], idle[1], idle[2], idle[3],
        at[0], at[1], at[2], at[2], at[3], at[4], at[5],
        ab[0], ab[1], ab[2], ab[2], ab[3], ab[4], ab[5],
    ]


# ---------------------------------------------------------------------------
# Animation table
# ---------------------------------------------------------------------------

def block_poses():
    """Block (hold): staff raised overhead, an icy ward arcs up in front."""
    w = dict(centre=(8.5, 33.0), r=17.0, span=52.0, phase=0.0, ramp=T.R_ICE)
    return [
        dict(hip=(0.0, HIP - 0.6), lean=-3.0, front_ankle=(6.2, AH), back_ankle=(-6.4, AH),
             staff=(12.4, 39.4, 82.0), head='flame', head_size=1.22, flicker=0.4,
             far_hand=(8.8, 35.4), far_elbow='up', tome=(11.0, 38.0, -18.0, 0.9),
             head_tilt=6.0, hat_tilt=-2.0, robe_sway=(-0.6, 0.3), robe_lift=-0.4,
             ward=dict(w, sweep=-16.0)),
        dict(hip=(0.0, HIP - 0.2), lean=-3.6, front_ankle=(6.2, AH), back_ankle=(-6.4, AH),
             staff=(12.5, 40.1, 83.0), head='flame', head_size=1.34, flicker=-0.4,
             far_hand=(8.9, 36.0), far_elbow='up', tome=(11.1, 38.6, -19.0, 1.0),
             head_tilt=7.0, hat_tilt=-3.0, robe_sway=(-0.2, 0.1), robe_lift=-0.2,
             ward=dict(w, sweep=16.0, r=17.4)),
    ]


def dash_poses():
    """Dash (Shift): an arcane blink-step toward the cursor, robes streaming into streaks."""
    return [
        # 0: coil
        dict(hip=(-1.0, 23.8), lean=12.0, front_ankle=(5.6, AH), back_ankle=(-6.6, AH),
             staff=(8.8, 27.2, 62.0), head='flame', head_size=1.0, flicker=-0.8,
             far_hand=(-6.2, 22.6), far_elbow='back',
             robe_sway=(-0.8, 0.2), robe_lift=0.8, robe_wind=0.30, robe_flare=0.3,
             head_tilt=6.0, hat_tilt=5.0),
        # 1: push off (streaks begin)
        dict(hip=(1.0, 26.8), lean=17.0, front_ankle=(10.2, 7.4), front_pitch=18.0,
             back_ankle=(-9.4, 7.0), back_pitch=-30.0,
             staff=(7.2, 29.4, 40.0), head='flame', head_size=1.05, flicker=-1.0,
             far_hand=(-8.2, 25.4), far_elbow='back',
             robe_sway=(-1.6, 0.5), robe_lift=4.4, robe_wind=0.62, robe_flare=0.5,
             head_tilt=8.0, hat_tilt=7.0, mouth_open=True,
             trail=dict(amount=0.55, ramp=T.R_ARCANE, centre=(0.0, 27.0))),
        # 2: blink (full streak, both feet off the floor)
        dict(hip=(1.4, 27.8), lean=20.0, front_ankle=(11.0, 11.6), front_pitch=10.0,
             back_ankle=(-9.8, 9.6), back_pitch=-32.0,
             staff=(5.8, 30.6, 28.0), head='flame', head_size=1.1, flicker=-0.6,
             far_hand=(-9.0, 27.0), far_elbow='back',
             robe_sway=(-2.0, 0.8), robe_lift=6.2, robe_wind=0.80, robe_flare=0.6,
             head_tilt=10.0, hat_tilt=9.0, mouth_open=True,
             trail=dict(amount=1.0, ramp=T.R_ARCANE, centre=(0.0, 27.0))),
        # 3: re-form (streaks fade)
        dict(hip=(0.6, 25.8), lean=10.0, front_ankle=(7.4, AH), back_ankle=(-7.0, AH),
             staff=(9.6, 29.2, 74.0), head='flame', head_size=1.0, flicker=0.6,
             far_hand=(-4.2, 23.4), far_elbow='back',
             robe_sway=(-0.8, 0.4), robe_lift=1.8, robe_wind=0.36, robe_flare=0.3,
             head_tilt=5.0, hat_tilt=3.0,
             trail=dict(amount=0.4, ramp=T.R_ARCANE, centre=(0.0, 27.0))),
    ]


def anim_table():
    """OrderedDict name -> dict(fps, loop, build). build() -> list[Image]."""
    t = OrderedDict()

    def upright(poses):
        return lambda: [T.build_upright(p).image() for p in poses]

    t['idle'] = dict(fps=6, loop=True, build=upright(idle_poses()))
    t['run'] = dict(fps=13, loop=True, build=upright(run_poses(8)))
    t['jump'] = dict(fps=12, loop=False, build=upright(jump_poses()))
    t['fall'] = dict(fps=10, loop=True, build=upright(fall_poses()))
    t['land'] = dict(fps=14, loop=False, build=upright(land_poses()))
    t['aim_up'] = dict(fps=6, loop=True, build=upright(aim_up_poses()))
    t['attack_primary'] = dict(fps=14, loop=False, build=upright(attack_poses()))
    t['attack_primary_up'] = dict(fps=14, loop=False, build=upright(attack_up_poses()))
    t['ability_ice_blast'] = dict(fps=16, loop=False, build=upright(ability_poses()))
    t['hurt'] = dict(fps=12, loop=False, build=upright(hurt_poses()))
    t['knockdown'] = dict(fps=12, loop=False, build=upright(knockdown_poses()))
    t['downed'] = dict(fps=4, loop=True, build=lambda: [
        T.build_lying(0.0, 0.0, False).image(),
        T.build_lying(0.5, 0.6, False).image(),
        T.build_lying(1.0, 1.0, False).image(),
        T.build_lying(0.5, 0.4, False).image(),
    ])
    t['revive'] = dict(fps=10, loop=False, build=lambda: (
        [T.build_lying(0.0, 0.0, True).image()] + [T.build_upright(p).image() for p in revive_poses()]
        + [T.build_upright(dict(staff=STAFF_IDLE, head='flame', head_size=1.0, far_hand=(-6.4, 21.0))).image()]
    ))
    t['heal'] = dict(fps=8, loop=False, build=upright(heal_poses()))
    t['victory'] = dict(fps=8, loop=True, build=upright(victory_poses()))
    t['showcase'] = dict(fps=10, loop=True, build=upright(showcase_poses()))
    t['block'] = dict(fps=4, loop=True, build=upright(block_poses()))
    t['dash'] = dict(fps=20, loop=False, build=upright(dash_poses()))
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
        out.paste((40, 60, 92, 255), (x, y, x + cw, y + 1))
        out.paste((40, 60, 92, 255), (x, y + ch - 1, x + cw, y + ch))
        out.paste((40, 60, 92, 255), (x, y, x + 1, y + ch))
        out.paste((40, 60, 92, 255), (x + cw - 1, y, x + cw, y + ch))
        gy = y + (T.OY + 1) * zoom
        out.paste((60, 86, 120, 255), (x + 4, gy, x + cw - 4, gy + 1))
    out.save(path)
    return out.size


if __name__ == '__main__':
    out_dir = Path(__file__).resolve().parent / '_preview'
    out_dir.mkdir(exist_ok=True)
    table = anim_table()
    sel = sys.argv[1:] or list(table.keys())
    for name in sel:
        frames = table[name]['build']()
        size = save_sheet(frames, out_dir / f'sheet_{name}.png', cols=min(4, len(frames)), zoom=4)
        info = []
        for i, im in enumerate(frames):
            a = np.array(im)[:, :, 3]
            ys, xs = np.where(a > 0)
            info.append((i, int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())))
        print(name, len(frames), 'frames', size, 'bbox(x0,x1,y0,y1):', info)
