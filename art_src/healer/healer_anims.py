"""Realmbreakers — Healer animation definitions, frame export helpers and contact sheets."""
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
import healer_draw as T

AH = T.ANKLE_H
HIP = T.HIP_H

STAFF_IDLE = (9.4, 29.0, 88.0)


def idle_poses():
    base = dict(staff=STAFF_IDLE, glow=0.30, ring_phase=0.0, far_hand=(-6.8, 24.2))
    return [
        dict(base),
        dict(base, staff=(9.4, 29.3, 88.0), glow=0.42, ring_phase=35.0, hip=(0.0, HIP + 0.4), head_bob=(0.0, 0.4),
             robe_sway=(0.35, 0.0), far_hand=(-6.8, 24.6)),
        dict(base, staff=(9.5, 29.6, 88.4), glow=0.52, ring_phase=70.0, hip=(0.0, HIP + 0.8), head_bob=(0.0, 0.7),
             robe_sway=(0.65, -0.2), robe_flare=0.35, lean=-0.8, far_hand=(-6.9, 25.0)),
        dict(base, staff=(9.4, 29.3, 88.0), glow=0.40, ring_phase=105.0, hip=(0.0, HIP + 0.4), head_bob=(0.0, 0.3),
             robe_sway=(0.35, 0.0), far_hand=(-6.8, 24.5)),
    ]


def foot_cycle(p, stride=6.6, lift=4.6):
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
        hip_y = 28.6 - 1.4 * bob
        lean = 12.0 + 1.5 * math.sin(4.0 * math.pi * p)
        cyc = math.cos(2.0 * math.pi * p)
        syc = math.sin(2.0 * math.pi * p)
        out.append(dict(
            hip=(0.0, hip_y),
            lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            staff=(11.0 + 0.7 * syc, 31.6 + 0.8 * math.sin(4.0 * math.pi * p), 64.0 + 5.0 * syc),
            glow=0.45, ring_r=6.0, ring_phase=p * 360.0,
            near_elbow='down',
            far_hand=(-7.6 + 2.4 * cyc, 25.0 + 1.2 * syc), far_elbow='back',
            robe_sway=(-0.8 - 0.4 * syc, 0.3), robe_lift=6.4 + 0.5 * math.sin(4.0 * math.pi * p),
            robe_wind=0.42, robe_flare=0.4,
            mantle_sway=(-1.2, 0.5), mantle_lift=1.2,
            head_bob=(0.0, 0.3 * math.sin(4.0 * math.pi * p)), head_tilt=6.0, look=0.1,
        ))
    return out


def jump_poses():
    return [
        # 0: crouch
        dict(hip=(0.2, 23.8), lean=14.0, front_ankle=(6.0, AH), back_ankle=(-6.0, AH),
             staff=(10.2, 27.4, 82.0), glow=0.35, far_hand=(-6.2, 19.4), far_elbow='back',
             robe_sway=(-0.3, 0.2), head_tilt=2.0, head_bob=(0.0, -0.3)),
        # 1: launch
        dict(hip=(0.4, 34.6), lean=4.0, front_ankle=(5.0, 12.5), front_pitch=18.0,
             back_ankle=(-5.4, 8.6), back_pitch=-30.0,
             staff=(10.4, 34.0, 80.0), glow=0.5, far_hand=(-7.6, 29.0), far_elbow='back',
             robe_lift=1.6, robe_wind=0.16, robe_sway=(0.0, 0.4), mantle_lift=1.0, mantle_sway=(0.6, 0.3),
             head_tilt=8.0),
        # 2: apex tuck
        dict(hip=(0.4, 37.0), lean=2.0, front_ankle=(5.4, 16.0), front_pitch=14.0,
             back_ankle=(-4.4, 13.0), back_pitch=20.0,
             staff=(10.8, 36.0, 76.0), glow=0.6, far_hand=(-7.0, 32.0), far_elbow='back',
             robe_lift=-1.2, robe_wind=0.06, robe_sway=(0.2, 0.0), mantle_lift=1.6, mantle_sway=(0.6, 0.5),
             head_tilt=5.0),
    ]


def fall_poses():
    return [
        dict(hip=(0.4, 35.5), lean=3.0, front_ankle=(5.2, 13.4), front_pitch=18.0,
             back_ankle=(-5.6, 10.6), back_pitch=26.0, staff=(11.2, 37.5, 70.0), glow=0.65, ring_r=6.2,
             far_hand=(-8.2, 32.6), far_elbow='back', robe_lift=3.0, robe_wind=0.12, robe_sway=(0.8, 0.0),
             robe_flare=0.8, mantle_lift=2.4, mantle_sway=(1.2, 0.6), head_tilt=4.0),
        dict(hip=(0.4, 35.0), lean=4.0, front_ankle=(5.0, 14.4), front_pitch=22.0,
             back_ankle=(-5.8, 9.8), back_pitch=22.0, staff=(11.4, 37.2, 74.0), glow=0.55, ring_r=6.2,
             far_hand=(-8.6, 32.0), far_elbow='back', robe_lift=2.2, robe_wind=0.2, robe_sway=(1.6, 0.2),
             robe_flare=1.0, mantle_lift=2.8, mantle_sway=(2.0, 0.9), head_tilt=5.0),
        dict(hip=(0.4, 35.6), lean=2.5, front_ankle=(5.3, 13.0), front_pitch=16.0,
             back_ankle=(-5.4, 11.0), back_pitch=28.0, staff=(11.0, 37.8, 68.0), glow=0.6, ring_r=6.2,
             far_hand=(-7.8, 32.8), far_elbow='back', robe_lift=3.4, robe_wind=0.1, robe_sway=(0.2, 0.0),
             robe_flare=0.7, mantle_lift=2.2, mantle_sway=(0.4, 0.4), head_tilt=3.0),
    ]


def land_poses():
    return [
        dict(hip=(0.4, 23.6), lean=13.0, front_ankle=(6.0, AH), back_ankle=(-6.2, AH),
             staff=(10.6, 27.0, 82.0), glow=0.3, far_hand=(-6.6, 19.0), far_elbow='back',
             robe_sway=(-0.2, 0.0), robe_wind=0.1, head_tilt=0.0),
        dict(hip=(0.4, 27.8), lean=5.0, front_ankle=(5.8, AH), back_ankle=(-6.0, AH),
             staff=(9.8, 28.8, 86.0), glow=0.32, far_hand=(-6.8, 22.6), far_elbow='back',
             robe_sway=(0.2, 0.0), robe_wind=0.04, head_tilt=1.0),
    ]


def aim_up_poses():
    base = dict(hip=(0.0, HIP - 0.3), lean=-3.0, head_tilt=12.0, staff=(10.4, 39.0, 78.0), glow=0.55, ring_r=6.2,
                far_hand=(11.6, 43.8), far_elbow='down', robe_sway=(-0.3, 0.0))
    return [
        dict(base),
        dict(base, staff=(10.5, 39.5, 79.0), glow=0.70, ring_phase=45.0, far_hand=(11.8, 44.3), head_tilt=13.0,
             hip=(0.0, HIP - 0.1), robe_sway=(-0.5, 0.1), head_bob=(0.0, 0.2)),
        dict(base, staff=(10.4, 39.3, 78.4), glow=0.85, ring_phase=90.0, far_hand=(11.7, 44.0), head_tilt=12.5,
             hip=(0.0, HIP - 0.2), robe_sway=(-0.4, 0.0)),
        dict(base, staff=(10.5, 39.8, 79.4), glow=0.70, ring_phase=135.0, far_hand=(11.9, 44.5), head_tilt=13.4,
             hip=(0.0, HIP - 0.1), robe_sway=(-0.6, 0.1), head_bob=(0.0, 0.2)),
    ]


def attack_poses():
    return [
        # 0: ready
        dict(lean=2.0, hip=(0.4, HIP), staff=(9.8, 30.6, 84.0), glow=0.4, ring_r=6.0, far_hand=(8.6, 36.0),
             far_elbow='down', head_tilt=3.0, front_ankle=(6.0, AH), back_ankle=(-5.6, AH)),
        # 1: gather light (pull back, orb brightens)
        dict(lean=-5.0, hip=(-0.8, 29.6), staff=(7.6, 35.0, 96.0), glow=0.85, ring_r=6.6, ring_phase=40.0,
             far_hand=(9.6, 44.5), far_elbow='down', head_tilt=6.0, front_ankle=(6.0, AH), back_ankle=(-5.8, AH),
             robe_sway=(-0.6, 0.0)),
        # 2: release (thrust the staff forward, orb bursts)
        dict(lean=9.0, hip=(1.6, 29.2), staff=(12.4, 37.5, 46.0), glow=1.0, ring_r=6.8, ring_phase=80.0, burst=1.0,
             burst_dir=46.0, far_hand=(12.4, 36.4), far_elbow='down', head_tilt=4.0, front_ankle=(7.6, AH),
             back_ankle=(-5.8, AH), robe_sway=(-1.2, 0.2), robe_lift=0.6, robe_wind=0.1),
        # 3: hold after release
        dict(lean=8.0, hip=(1.4, 29.4), staff=(12.6, 38.0, 44.0), glow=0.9, ring_r=6.6, ring_phase=110.0, burst=0.55,
             burst_dir=44.0, far_hand=(12.8, 37.0), far_elbow='down', head_tilt=4.0, front_ankle=(7.4, AH),
             back_ankle=(-5.8, AH), robe_sway=(-1.0, 0.2), robe_lift=0.4),
        # 4: settle
        dict(lean=4.0, hip=(0.8, 29.6), staff=(11.0, 34.4, 64.0), glow=0.6, ring_r=6.2, ring_phase=140.0, burst=0.22,
             burst_dir=64.0, far_hand=(8.0, 36.6), far_elbow='down', head_tilt=3.0, front_ankle=(6.4, AH),
             back_ankle=(-5.8, AH), robe_sway=(-0.4, 0.1)),
        # 5: near ready
        dict(lean=2.0, hip=(0.4, 29.8), staff=(10.0, 31.4, 80.0), glow=0.45, ring_r=6.0, ring_phase=160.0,
             far_hand=(2.0, 31.6), far_elbow='down', head_tilt=1.0, front_ankle=(5.8, AH), back_ankle=(-5.6, AH),
             robe_sway=(-0.1, 0.0)),
        # 6: ready stance
        dict(staff=STAFF_IDLE, glow=0.36, ring_phase=180.0, far_hand=(-6.4, 25.0), far_elbow='back', head_tilt=0.5),
    ]


def attack_up_poses():
    return [
        # 0: ready
        dict(lean=2.0, hip=(0.6, HIP - 0.4), staff=(9.8, 30.2, 86.0), glow=0.4, ring_r=6.0, far_hand=(-5.6, 25.6),
             far_elbow='back', head_tilt=5.0, front_ankle=(6.0, AH), back_ankle=(-5.6, AH)),
        # 1: gather low (staff points forward-low, body coils)
        dict(lean=8.0, hip=(0.8, 27.8), staff=(11.6, 27.6, 18.0), glow=0.5, ring_r=6.0, ring_phase=30.0,
             far_hand=(8.4, 30.2), far_elbow='down', head_tilt=6.0, front_ankle=(6.2, AH), back_ankle=(-5.8, AH),
             robe_sway=(-0.5, 0.0), robe_wind=0.06),
        # 2: rising
        dict(lean=0.0, hip=(1.0, 29.6), staff=(11.6, 36.5, 58.0), glow=0.7, ring_r=6.2, ring_phase=60.0, burst=0.35,
             burst_dir=58.0, far_hand=(10.0, 40.0), far_elbow='down', head_tilt=9.0, front_ankle=(6.8, AH),
             back_ankle=(-5.8, AH), robe_sway=(-0.7, 0.1), robe_lift=0.4),
        # 3: peak (staff up, burst)
        dict(lean=-6.0, hip=(0.8, 30.8), staff=(9.8, 41.0, 86.0), glow=1.0, ring_r=6.6, ring_phase=90.0, burst=1.0,
             burst_dir=86.0, far_hand=(9.4, 46.6), far_elbow='down', head_tilt=14.0, front_ankle=(5.8, AH),
             back_ankle=(-5.8, AH), robe_sway=(-0.5, 0.3), robe_lift=0.8, robe_wind=0.1, mouth_open=True),
        # 4: fade
        dict(lean=-3.0, hip=(0.6, 30.2), staff=(9.8, 40.0, 86.0), glow=0.75, ring_r=6.4, ring_phase=120.0, burst=0.4,
             burst_dir=86.0, far_hand=(9.2, 44.4), far_elbow='down', head_tilt=10.0, front_ankle=(5.8, AH),
             back_ankle=(-5.8, AH), robe_sway=(-0.3, 0.2), robe_lift=0.5),
        # 5: recover
        dict(lean=1.0, hip=(0.4, 29.8), staff=(9.6, 32.0, 86.0), glow=0.45, ring_r=6.0, ring_phase=150.0,
             far_hand=(-5.2, 27.4), far_elbow='back', head_tilt=3.0, front_ankle=(5.8, AH), back_ankle=(-5.6, AH),
             robe_sway=(-0.1, 0.0)),
    ]


def ability_poses():
    return [
        # 0: lift begins
        dict(lean=-2.0, hip=(0.0, 30.2), staff=(10.8, 36.0, 89.0), glow=0.55, ring_r=6.2, ring_phase=0.0,
             far_hand=(9.6, 39.4), far_elbow='up', head_tilt=4.0, robe_sway=(-0.2, 0.1)),
        # 1: rising
        dict(lean=-4.0, hip=(0.0, 30.6), staff=(11.0, 41.5, 92.0), glow=0.8, ring_r=6.8, ring_phase=35.0,
             far_hand=(13.4, 44.0), far_elbow='up', head_tilt=8.0, robe_sway=(-0.3, 0.3), robe_lift=0.6),
        # 2: peak (staff overhead, open palm raised, mint halo)
        dict(lean=-7.0, hip=(0.0, 31.0), staff=(11.0, 45.6, 95.0), glow=1.0, ring_r=7.6, ring_phase=70.0,
             far_hand=(13.4, 49.2), far_elbow='up', head_tilt=12.0, robe_lift=1.2, robe_sway=(0.2, 0.5),
             mouth_open=True),
        # 3: hold glow
        dict(lean=-8.0, hip=(0.0, 31.2), staff=(11.1, 46.4, 96.0), glow=0.95, ring_r=7.8, ring_phase=105.0,
             far_hand=(13.6, 50.0), far_elbow='up', head_tilt=13.0, robe_lift=1.4, robe_sway=(0.3, 0.5),
             mouth_open=True),
        # 4: settle
        dict(lean=-4.0, hip=(0.0, 30.4), staff=(10.8, 40.6, 91.0), glow=0.7, ring_r=6.6, ring_phase=140.0,
             far_hand=(11.0, 42.6), far_elbow='up', head_tilt=8.0, robe_lift=0.5, robe_sway=(0.1, 0.2)),
        # 5: return
        dict(lean=0.0, hip=(0.0, 30.0), staff=(9.8, 31.6, 88.0), glow=0.45, ring_r=5.8, ring_phase=175.0,
             far_hand=(-4.8, 27.6), far_elbow='back', head_tilt=2.0),
    ]


def hurt_poses():
    return [
        dict(hip=(-1.6, 28.2), lean=-10.0, head_tilt=-12.0, front_ankle=(5.8, AH), back_ankle=(-6.4, AH),
             staff=(8.6, 29.6, 70.0), glow=0.25, ring_r=5.8, far_hand=(6.4, 36.0), far_elbow='down',
             robe_sway=(-1.4, 0.6), robe_wind=-0.15, mouth_open=True),
        dict(hip=(-2.6, 27.2), lean=-16.0, head_tilt=-16.0, front_ankle=(5.8, AH), back_ankle=(-6.6, AH),
             staff=(8.0, 29.2, 62.0), glow=0.2, ring_r=5.8, far_hand=(8.0, 37.6), far_elbow='down',
             robe_sway=(-1.0, 1.2), robe_wind=-0.22, mouth_open=True),
        dict(hip=(-1.0, 28.8), lean=-5.0, head_tilt=-4.0, front_ankle=(5.6, AH), back_ankle=(-6.2, AH),
             staff=(9.0, 29.4, 80.0), glow=0.3, ring_r=5.8, far_hand=(-5.4, 25.8), far_elbow='back',
             robe_sway=(-0.4, 0.3), robe_wind=-0.08),
    ]


def knockdown_poses():
    return [
        dict(hip=(-2.8, 26.6), lean=-26.0, head_tilt=-14.0, front_ankle=(5.2, 7.4), front_pitch=16.0,
             back_ankle=(-5.6, AH), staff=(7.6, 31.0, 68.0), glow=0.2, ring_r=5.8, far_hand=(7.0, 38.4),
             far_elbow='down', robe_sway=(-1.6, 0.6), robe_wind=-0.2, mouth_open=True),
        dict(hip=(-6.0, 21.0), lean=-56.0, head_tilt=-8.0, front_ankle=(5.4, 12.2), front_pitch=30.0,
             back_ankle=(-2.2, 10.6), back_pitch=20.0, staff=(5.6, 28.0, 56.0), glow=0.15, ring_r=5.8,
             far_hand=(6.0, 30.0), far_elbow='down', robe_lift=3.0, robe_sway=(-1.6, 1.6), robe_wind=-0.3,
             mouth_open=True),
        dict(hip=(-8.0, 11.4), lean=-82.0, head_tilt=0.0, front_ankle=(7.0, 9.0), front_pitch=40.0,
             back_ankle=(2.0, 10.0), back_pitch=30.0, staff=(3.0, 21.0, 16.0), glow=0.0, ring=False,
             far_hand=(4.0, 11.0), far_elbow='down', robe_lift=5.0, robe_sway=(-1.0, 1.2), robe_wind=-0.2),
    ]


def revive_poses():
    return [
        # 1: pushing up from the floor
        dict(hip=(-5.5, 14.4), lean=-50.0, head_tilt=12.0, front_ankle=(8.6, AH + 1.4), front_pitch=40.0,
             back_ankle=(1.4, AH + 1.0), back_pitch=30.0, staff=(6.0, 17.0, 80.0), glow=0.2, ring_r=5.8,
             far_hand=(6.0, 9.0), far_elbow='down', robe_sway=(-1.2, 0.6), robe_flare=1.0),
        # 2: on one knee (staff planted)
        dict(hip=(-3.5, 18.8), lean=-18.0, head_tilt=16.0, front_ankle=(6.8, AH), back_ankle=(-2.6, 8.0),
             back_pitch=-25.0, staff=(9.6, 21.0, 86.0), glow=0.3, ring_r=5.8, far_hand=(7.8, 24.0),
             far_elbow='down', robe_sway=(-0.6, 0.4)),
        # 3: crouch
        dict(hip=(-1.5, 23.4), lean=12.0, head_tilt=10.0, front_ankle=(6.2, AH), back_ankle=(-5.6, AH),
             back_pitch=-10.0, staff=(10.4, 26.4, 84.0), glow=0.35, ring_r=5.8, far_hand=(-6.2, 19.2),
             far_elbow='back', robe_sway=(-0.2, 0.2)),
        # 4: standing up
        dict(hip=(0.0, 27.8), lean=5.0, head_tilt=4.0, front_ankle=(5.8, AH), back_ankle=(-5.8, AH),
             staff=(9.6, 28.6, 87.0), glow=0.36, ring_r=5.8, far_hand=(-6.6, 22.6), far_elbow='back',
             robe_sway=(0.1, 0.0)),
    ]


def heal_poses():
    g = dict(staff=(9.6, 29.2, 87.0), glow=0.36, ring_r=5.8, near_elbow='down')
    return [
        dict(g, far_hand=(2.6, 34.6), flask=(2.4, 37.4, 0.0), far_elbow='up'),
        dict(g, far_hand=(6.4, 42.4), flask=(7.0, 45.6, 16.0), far_elbow='down', head_tilt=3.0),
        dict(g, far_hand=(7.8, 49.0), flask=(8.4, 52.0, 40.0), far_elbow='down', head_tilt=8.0),
        dict(g, far_hand=(8.2, 51.0), flask=(8.8, 53.8, 72.0), far_elbow='down', head_tilt=17.0, lean=-2.0,
             hip=(0.0, HIP + 0.8), robe_sway=(0.0, 0.3)),
        dict(g, far_hand=(6.6, 43.4), flask=(7.2, 46.4, 26.0), far_elbow='down', head_tilt=6.0),
        dict(g, far_hand=(2.6, 35.0), flask=(2.4, 37.8, -6.0), far_elbow='up', head_tilt=1.0),
    ]


def victory_poses():
    return [
        dict(hip=(0.0, HIP + 0.3), lean=-4.0, head_tilt=8.0, staff=(10.8, 44.0, 86.0), glow=0.75, ring_r=6.4,
             ring_phase=0.0, far_hand=(13.0, 43.6), far_elbow='up', robe_sway=(0.0, 0.4)),
        dict(hip=(0.0, HIP + 1.8), lean=-5.0, head_tilt=10.0, staff=(10.9, 46.0, 87.0), glow=0.95, ring_r=6.8,
             ring_phase=40.0, far_hand=(13.4, 45.6), far_elbow='up', robe_lift=1.2, robe_sway=(0.2, -0.6),
             front_ankle=(5.0, 7.0), back_ankle=(-5.2, 6.8), front_pitch=14.0, back_pitch=14.0, mouth_open=True),
        dict(hip=(0.0, HIP + 0.9), lean=-4.0, head_tilt=9.0, staff=(10.8, 44.8, 86.0), glow=0.85, ring_r=6.6,
             ring_phase=80.0, far_hand=(13.2, 44.4), far_elbow='up', robe_sway=(0.0, 0.4), mouth_open=True),
        dict(hip=(0.0, HIP + 0.2), lean=-3.0, head_tilt=8.0, staff=(10.7, 43.8, 86.0), glow=0.75, ring_r=6.4,
             ring_phase=120.0, far_hand=(13.0, 43.4), far_elbow='up', robe_sway=(0.0, 0.2)),
    ]



def showcase_poses():
    """Signature loop: lift the staff with a mint halo, bless, victory hop, settle."""
    idle = idle_poses()
    ab = ability_poses()
    vic = victory_poses()
    return [
        idle[0], idle[1], idle[2], idle[3],
        ab[0], ab[1], ab[2], ab[3], ab[3], ab[3], ab[4], ab[5],
        vic[1], vic[0], vic[2], vic[2], vic[3], ab[4], ab[5],
    ]


# ---------------------------------------------------------------------------
# Animation table
# ---------------------------------------------------------------------------

def block_poses():
    """Block (hold): staff raised high, a radiant ward arcs up in front."""
    w = dict(centre=(8.5, 35.5), r=17.0, span=52.0, phase=0.0, ramp=T.R_ORB)
    return [
        dict(hip=(0.0, HIP - 0.6), lean=-3.0, front_ankle=(6.2, AH), back_ankle=(-6.4, AH),
             staff=(11.8, 42.6, 86.0), glow=0.8, ring_r=6.2, ring_phase=0.0,
             far_hand=(7.6, 43.2), flask=(8.2, 46.2, 24.0), far_elbow='down',
             head_tilt=8.0, robe_sway=(-0.6, 0.3), robe_lift=-0.4,
             mantle_sway=(-1.0, 0.4), mantle_lift=0.6,
             ward=dict(w, sweep=-16.0)),
        dict(hip=(0.0, HIP - 0.2), lean=-3.6, front_ankle=(6.2, AH), back_ankle=(-6.4, AH),
             staff=(11.9, 43.3, 87.0), glow=0.95, ring_r=6.5, ring_phase=90.0,
             far_hand=(7.7, 43.8), flask=(8.3, 46.8, 28.0), far_elbow='down',
             head_tilt=9.0, robe_sway=(-0.2, 0.1), robe_lift=-0.2,
             mantle_sway=(-0.5, 0.2), mantle_lift=0.9,
             ward=dict(w, sweep=16.0, r=17.4)),
    ]


def dash_poses():
    """Dash (Shift): a light, floating glide-step toward the cursor with a radiant trail."""
    return [
        # 0: dip
        dict(hip=(-0.8, 25.0), lean=12.0, front_ankle=(5.6, AH), back_ankle=(-6.4, AH),
             staff=(8.8, 28.6, 62.0), glow=0.3, ring_r=5.8, ring_phase=0.0,
             far_hand=(-6.0, 24.4), far_elbow='back',
             robe_sway=(-0.8, 0.2), robe_lift=1.0, robe_wind=0.28, robe_flare=0.3,
             mantle_sway=(-1.0, 0.3), mantle_lift=0.6, head_tilt=5.0),
        # 1: lift off (glide)
        dict(hip=(1.0, 29.2), lean=16.0, front_ankle=(9.6, 8.6), front_pitch=16.0,
             back_ankle=(-8.8, 7.4), back_pitch=-26.0,
             staff=(7.6, 31.6, 48.0), glow=0.55, ring_r=6.0, ring_phase=60.0,
             far_hand=(-7.8, 26.6), far_elbow='back',
             robe_sway=(-1.4, 0.6), robe_lift=5.4, robe_wind=0.56, robe_flare=0.5,
             mantle_sway=(-1.6, 0.6), mantle_lift=1.6, head_tilt=7.0,
             trail=dict(amount=0.55, ramp=T.R_ORB, centre=(0.0, 29.0))),
        # 2: glide peak (both feet off the floor, feather-light)
        dict(hip=(1.4, 30.4), lean=18.0, front_ankle=(10.6, 10.8), front_pitch=8.0,
             back_ankle=(-9.6, 9.4), back_pitch=-28.0,
             staff=(6.2, 32.8, 40.0), glow=0.7, ring_r=6.2, ring_phase=120.0,
             far_hand=(-8.6, 27.6), far_elbow='back',
             robe_sway=(-1.8, 0.9), robe_lift=8.2, robe_wind=0.74, robe_flare=0.6,
             mantle_sway=(-2.0, 0.8), mantle_lift=2.4, head_tilt=9.0,
             trail=dict(amount=1.0, ramp=T.R_ORB, centre=(0.0, 29.0))),
        # 3: touch down (trail fades)
        dict(hip=(0.6, 26.8), lean=10.0, front_ankle=(7.2, AH), back_ankle=(-6.8, AH),
             staff=(9.8, 30.6, 74.0), glow=0.5, ring_r=5.8, ring_phase=40.0,
             far_hand=(-4.0, 24.6), far_elbow='back',
             robe_sway=(-0.8, 0.4), robe_lift=2.2, robe_wind=0.32, robe_flare=0.3,
             mantle_sway=(-1.0, 0.4), mantle_lift=1.0, head_tilt=4.0,
             trail=dict(amount=0.4, ramp=T.R_ORB, centre=(0.0, 29.0))),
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
    t['ability_heal'] = dict(fps=16, loop=False, build=upright(ability_poses()))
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
        + [T.build_upright(dict(staff=STAFF_IDLE, glow=0.36, far_hand=(-6.8, 24.2))).image()]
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
