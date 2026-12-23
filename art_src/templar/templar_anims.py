"""Realmbreakers — Templar animation definitions, frame export helpers and contact sheets."""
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
import templar_draw as T

AH = T.ANKLE_H
HIP = T.HIP_H

# default weapon carries
SWORD_IDLE = (12.0, 28.6, -50.0)
SHIELD_IDLE = (10.6, 38.5, 4.0)


def idle_poses():
    return [
        dict(sword=SWORD_IDLE, shield=SHIELD_IDLE),
        dict(sword=(12.0, 29.1, -49.0), shield=(10.6, 39.0, 5.0), hip=(0.0, HIP + 0.4), head_bob=(0.0, 0.4),
             tabard_sway=(0.4, 0.0)),
        dict(sword=(12.0, 29.5, -48.0), shield=(10.6, 39.4, 6.0), hip=(0.0, HIP + 0.8), head_bob=(0.0, 0.7),
             tabard_sway=(0.8, -0.3), lean=-1.0),
        dict(sword=(12.0, 29.1, -49.0), shield=(10.6, 39.0, 5.0), hip=(0.0, HIP + 0.4), head_bob=(0.0, 0.3),
             tabard_sway=(0.4, 0.0)),
    ]


def foot_cycle(p, stride=7.4, lift=5.6):
    """Heavy run cycle foot path. Returns ((f, h), pitch)."""
    p = p % 1.0
    if p < 0.5:
        t = p / 0.5
        f = stride - 2.0 * stride * t
        h = AH
        pitch = 14.0 * max(0.0, 1.0 - t / 0.3) - 28.0 * max(0.0, (t - 0.74) / 0.26)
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
        hip_y = 28.3 - 1.5 * bob
        lean = 12.5 + 1.5 * math.sin(4.0 * math.pi * p)
        cyc = math.cos(2.0 * math.pi * p)
        syc = math.sin(2.0 * math.pi * p)
        out.append(dict(
            hip=(0.0, hip_y),
            lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            shield=(13.2 + 0.9 * syc, 36.6 + 0.8 * math.sin(4.0 * math.pi * p), 8.0 + 2.0 * syc),
            sword=(-1.2 - 1.4 * cyc, 35.8 + 0.9 * math.sin(4.0 * math.pi * p), 166.0 + 8.0 * syc),
            near_elbow='down',
            tabard_sway=(-1.2 - 0.5 * math.sin(4.0 * math.pi * p), 0.3),
            tabard_lift=1.4, tabard_wind=0.42,
            head_bob=(0.0, 0.35 * math.sin(4.0 * math.pi * p)),
            head_tilt=6.0,
        ))
    return out


def jump_poses():
    return [
        # 0: crouch
        dict(hip=(0.4, 24.0), lean=16.0, front_ankle=(6.2, AH), back_ankle=(-6.2, AH),
             shield=(12.5, 31.5, 10.0), sword=(10.5, 29.0, -80.0), tabard_lift=-1.0, tabard_wind=0.12,
             head_tilt=2.0),
        # 1: launch
        dict(hip=(0.4, 33.5), lean=5.0, front_ankle=(5.8, 11.5), front_pitch=18.0,
             back_ankle=(-5.2, 7.8), back_pitch=-34.0,
             shield=(13.0, 41.0, 6.0), sword=(6.5, 36.0, -118.0), tabard_lift=-2.2, tabard_wind=0.18,
             head_tilt=8.0),
        # 2: apex tuck
        dict(hip=(0.4, 36.0), lean=2.0, front_ankle=(6.2, 15.5), front_pitch=14.0,
             back_ankle=(-4.0, 12.4), back_pitch=22.0,
             shield=(13.5, 43.5, 2.0), sword=(7.0, 38.5, -110.0), tabard_lift=1.8, tabard_wind=0.08,
             head_tilt=5.0),
    ]


def fall_poses():
    return [
        dict(hip=(0.4, 35.0), lean=2.0, front_ankle=(6.0, 9.6), front_pitch=20.0,
             back_ankle=(-6.0, 11.2), back_pitch=26.0, shield=(14.5, 44.5, -2.0), sword=(8.0, 40.0, -100.0),
             tabard_lift=4.6, tabard_sway=(0.8, 0.0), head_tilt=3.0),
        dict(hip=(0.4, 34.5), lean=3.0, front_ankle=(5.8, 10.6), front_pitch=24.0,
             back_ankle=(-6.2, 10.4), back_pitch=22.0, shield=(14.8, 44.0, -4.0), sword=(8.4, 39.6, -104.0),
             tabard_lift=5.6, tabard_sway=(1.8, 0.0), head_tilt=4.0),
        dict(hip=(0.4, 35.1), lean=2.0, front_ankle=(6.1, 9.2), front_pitch=18.0,
             back_ankle=(-5.9, 11.6), back_pitch=28.0, shield=(14.4, 44.7, -1.0), sword=(7.8, 40.2, -98.0),
             tabard_lift=4.2, tabard_sway=(0.2, 0.0), head_tilt=3.0),
    ]


def land_poses():
    return [
        dict(hip=(0.4, 23.2), lean=20.0, front_ankle=(6.2, AH), back_ankle=(-6.2, AH),
             shield=(12.5, 29.5, 10.0), sword=(10.5, 27.5, -80.0), tabard_lift=-1.2, tabard_wind=0.14,
             head_tilt=0.0),
        dict(hip=(0.4, 27.8), lean=8.0, front_ankle=(6.0, AH), back_ankle=(-6.2, AH),
             shield=(11.0, 35.5, 6.0), sword=(12.0, 28.8, -52.0), tabard_wind=0.05, head_tilt=1.0),
    ]


def aim_up_poses():
    base = dict(hip=(0.0, HIP - 0.4), lean=-3.0, head_tilt=12.0, shield=(11.5, 45.5, -6.0),
                far_hand=(9.9, 44.5), sword=(10.2, 43.6, 50.0), tabard_sway=(-0.3, 0.0))
    return [
        dict(base),
        dict(base, shield=(11.6, 46.0, -7.0), far_hand=(10.0, 45.0), sword=(10.3, 44.2, 52.0), hip=(0.0, HIP - 0.2),
             head_tilt=13.0, tabard_sway=(-0.6, 0.1)),
        dict(base, shield=(11.5, 45.7, -6.4), far_hand=(9.9, 44.7), sword=(10.3, 43.8, 51.0), head_tilt=12.4,
             tabard_sway=(-0.4, 0.0)),
        dict(base, shield=(11.7, 46.1, -7.4), far_hand=(10.1, 45.1), sword=(10.2, 44.3, 52.5), hip=(0.0, HIP - 0.2),
             head_tilt=13.2, tabard_sway=(-0.7, 0.1)),
    ]


def attack_poses():
    return [
        # 0: ready
        dict(lean=4.0, hip=(0.8, 29.0), shield=(9.0, 40.0, 8.0), far_hand=(7.6, 39.6), sword=(8.0, 43.0, 66.0),
             head_tilt=4.0, front_ankle=(6.4, AH), back_ankle=(-6.0, AH)),
        # 1: wind-up (coil back, blade up and behind)
        dict(lean=-6.0, hip=(-0.8, 29.2), shield=(8.0, 40.5, 10.0), far_hand=(6.6, 40.0), sword=(0.4, 45.0, 118.0),
             head_tilt=6.0, front_ankle=(6.4, AH), back_ankle=(-6.0, AH), tabard_sway=(-0.6, 0.0)),
        # 2: swing start
        dict(lean=2.0, hip=(0.6, 29.0), shield=(7.6, 40.0, 10.0), far_hand=(6.2, 39.6), sword=(6.0, 47.0, 70.0),
             swing=dict(pivot=(4.5, 46.0), r_out=28.0, a0=108.0, a1=66.0, band=7.0, tones=2),
             head_tilt=6.0, front_ankle=(6.8, AH), back_ankle=(-6.0, AH), tabard_sway=(-0.6, 0.0)),
        # 3: swing mid (horizontal cut, lunge)
        dict(lean=12.0, hip=(2.0, 28.0), shield=(6.4, 39.5, 10.0), far_hand=(5.0, 39.0), sword=(13.0, 43.0, 5.0),
             swing=dict(pivot=(4.5, 45.5), r_out=31.0, a0=58.0, a1=-2.0, band=8.0, tones=2),
             head_tilt=8.0, front_ankle=(8.6, AH), back_ankle=(-6.2, AH),
             tabard_sway=(-1.2, 0.2), tabard_lift=1.0),
        # 4: swing end (low)
        dict(lean=16.0, hip=(2.4, 27.2), shield=(6.0, 38.5, 10.0), far_hand=(4.6, 38.0), sword=(15.0, 36.0, -45.0),
             swing=dict(pivot=(4.5, 45.0), r_out=30.0, a0=2.0, a1=-48.0, band=8.0, tones=2),
             head_tilt=6.0, front_ankle=(8.6, AH), back_ankle=(-6.2, AH),
             tabard_sway=(-0.8, 0.3), tabard_lift=0.8),
        # 5: follow-through hold
        dict(lean=14.0, hip=(2.0, 27.8), shield=(6.6, 38.0, 8.0), far_hand=(5.2, 37.6), sword=(13.0, 31.5, -70.0),
             swing=dict(pivot=(4.5, 44.0), r_out=27.0, a0=-46.0, a1=-66.0, band=8.0, tones=1),
             head_tilt=4.0, front_ankle=(8.2, AH), back_ankle=(-6.2, AH), tabard_sway=(-0.4, 0.2)),
        # 6: recover
        dict(lean=6.0, hip=(0.8, 29.0), shield=(10.0, 37.5, 5.0), far_hand=(8.4, 37.1), sword=(11.5, 31.0, -58.0),
             head_tilt=2.0, front_ankle=(6.4, AH), back_ankle=(-6.2, AH), tabard_sway=(-0.2, 0.0)),
    ]


def attack_up_poses():
    return [
        # 0: ready low
        dict(lean=4.0, hip=(0.8, 29.2), shield=(9.5, 39.5, 6.0), far_hand=(8.1, 39.1), sword=(9.0, 33.5, -35.0),
             head_tilt=6.0, front_ankle=(6.4, AH), back_ankle=(-6.0, AH)),
        # 1: wind-up low
        dict(lean=8.0, hip=(1.0, 27.8), shield=(8.0, 40.0, 8.0), far_hand=(6.6, 39.6), sword=(11.5, 29.0, -75.0),
             head_tilt=4.0, front_ankle=(6.6, AH), back_ankle=(-6.0, AH), tabard_sway=(-0.6, 0.0)),
        # 2: rising cut start
        dict(lean=2.0, hip=(1.0, 28.2), shield=(8.0, 40.2, 8.0), far_hand=(6.6, 39.8), sword=(12.5, 37.0, -20.0),
             swing=dict(pivot=(4.5, 44.0), r_out=27.0, a0=-68.0, a1=-14.0, band=7.0, tones=2),
             head_tilt=8.0, front_ankle=(6.8, AH), back_ankle=(-6.0, AH), tabard_sway=(-0.6, 0.1)),
        # 3: rising cut mid
        dict(lean=-6.0, hip=(1.0, 29.8), shield=(8.0, 40.5, 8.0), far_hand=(6.6, 40.0), sword=(11.0, 45.0, 45.0),
             swing=dict(pivot=(4.5, 45.5), r_out=30.0, a0=-10.0, a1=52.0, band=8.0, tones=2),
             head_tilt=12.0, front_ankle=(6.6, AH), back_ankle=(-6.0, AH),
             tabard_sway=(-0.8, 0.3), tabard_lift=0.8),
        # 4: overhead finish
        dict(lean=-8.0, hip=(0.8, 30.2), shield=(8.5, 40.0, 6.0), far_hand=(7.1, 39.6), sword=(7.5, 48.0, 92.0),
             swing=dict(pivot=(4.5, 45.5), r_out=29.0, a0=52.0, a1=90.0, band=8.0, tones=2),
             head_tilt=14.0, front_ankle=(6.4, AH), back_ankle=(-6.0, AH),
             tabard_sway=(-0.4, 0.4), tabard_lift=1.2),
        # 5: recover
        dict(lean=2.0, hip=(0.6, 29.2), shield=(10.4, 38.0, 4.0), far_hand=(8.8, 37.6), sword=(11.0, 32.5, -40.0),
             head_tilt=4.0, front_ankle=(6.2, AH), back_ankle=(-6.2, AH), tabard_sway=(-0.2, 0.0)),
    ]


def ability_poses():
    return [
        # 0: raise begins
        dict(lean=-2.0, hip=(0.0, 30.0), shield=(11.5, 41.5, 0.0), far_hand=(9.9, 41.0), sword=(7.5, 41.0, 75.0),
             head_tilt=6.0, tabard_sway=(-0.2, 0.2)),
        # 1: rising
        dict(lean=-5.0, hip=(0.0, 30.4), shield=(13.0, 44.5, -4.0), far_hand=(11.4, 43.8), sword=(6.4, 45.0, 80.0),
             head_tilt=10.0, tabard_lift=0.6, tabard_sway=(-0.3, 0.4)),
        # 2: present (peak)
        dict(lean=-7.0, hip=(0.0, 30.8), shield=(15.0, 46.0, -8.0), far_hand=(13.4, 45.0), sword=(5.6, 48.0, 84.0),
             head_tilt=12.0, tabard_lift=1.2, tabard_sway=(0.2, 0.5)),
        # 3: hold glow
        dict(lean=-8.0, hip=(0.0, 31.0), shield=(15.3, 46.7, -9.0), far_hand=(13.7, 45.7), sword=(5.7, 48.7, 85.0),
             head_tilt=13.0, tabard_lift=1.4, tabard_sway=(0.3, 0.5)),
        # 4: settle
        dict(lean=-4.0, hip=(0.0, 30.2), shield=(13.0, 43.0, -2.0), far_hand=(11.4, 42.4), sword=(6.8, 45.0, 80.0),
             head_tilt=8.0, tabard_lift=0.5, tabard_sway=(0.1, 0.2)),
        # 5: return
        dict(lean=0.0, hip=(0.0, 30.0), shield=(11.0, 38.5, 4.0), far_hand=(9.4, 38.1), sword=(11.5, 31.0, -56.0),
             head_tilt=2.0),
    ]


def hurt_poses():
    return [
        dict(hip=(-1.8, 28.0), lean=-12.0, head_tilt=-14.0, front_ankle=(6.4, AH), back_ankle=(-6.6, AH),
             shield=(9.0, 37.5, 14.0), far_hand=(7.4, 37.0), sword=(10.0, 35.0, -70.0),
             tabard_sway=(-1.6, 0.8)),
        dict(hip=(-2.8, 27.0), lean=-18.0, head_tilt=-18.0, front_ankle=(6.4, AH), back_ankle=(-6.8, AH),
             shield=(8.2, 36.5, 18.0), far_hand=(6.6, 36.0), sword=(9.0, 34.5, -78.0),
             tabard_sway=(-1.2, 1.4)),
        dict(hip=(-1.0, 28.4), lean=-5.0, head_tilt=-5.0, front_ankle=(6.2, AH), back_ankle=(-6.4, AH),
             shield=(10.0, 37.0, 8.0), far_hand=(8.4, 36.6), sword=(10.5, 34.8, -62.0),
             tabard_sway=(-0.5, 0.3)),
    ]


def knockdown_poses():
    return [
        dict(hip=(-3.0, 26.5), lean=-28.0, head_tilt=-16.0, front_ankle=(5.4, 7.0), front_pitch=18.0,
             back_ankle=(-5.4, AH), shield=(7.0, 39.0, 25.0), far_hand=(5.6, 38.2), sword=(9.0, 38.0, -100.0),
             tabard_sway=(-1.8, 0.8)),
        dict(hip=(-6.0, 20.5), lean=-58.0, head_tilt=-8.0, front_ankle=(5.4, 12.0), front_pitch=30.0,
             back_ankle=(-2.0, 10.4), back_pitch=20.0, shield=(4.0, 26.0, 50.0), far_hand=(3.2, 25.0),
             sword=(7.0, 34.0, -130.0), tabard_lift=3.0, tabard_sway=(-1.6, 1.6)),
        dict(hip=(-7.5, 11.5), lean=-78.0, head_tilt=0.0, front_ankle=(7.0, 9.0), front_pitch=40.0,
             back_ankle=(2.0, 10.0), back_pitch=30.0, shield=None, far_hand=(4.0, 10.0), far_elbow='down',
             sword=(8.0, 21.0, -30.0), tabard_lift=4.0, tabard_sway=(-1.0, 1.2)),
    ]


def revive_poses():
    return [
        # 1: pushing up from the floor
        dict(hip=(-5.5, 14.0), lean=-50.0, head_tilt=12.0, front_ankle=(8.6, AH + 1.3), front_pitch=40.0,
             back_ankle=(1.4, AH + 1.0), back_pitch=30.0, shield=(4.0, 12.0, 70.0), far_hand=(5.2, 9.0),
             sword=(11.0, 20.0, -35.0), tabard_sway=(-1.2, 0.6)),
        # 2: on one knee
        dict(hip=(-3.5, 18.5), lean=-20.0, head_tilt=16.0, front_ankle=(6.8, AH), back_ankle=(-2.6, 7.4),
             back_pitch=-25.0, shield=(9.5, 20.0, 40.0), far_hand=(8.3, 19.2), sword=(11.0, 21.0, -50.0),
             tabard_sway=(-0.6, 0.4)),
        # 3: crouch
        dict(hip=(-1.5, 23.2), lean=13.0, head_tilt=10.0, front_ankle=(6.2, AH), back_ankle=(-5.6, AH),
             back_pitch=-10.0, shield=(11.0, 28.5, 12.0), far_hand=(9.4, 28.0), sword=(11.5, 26.0, -60.0),
             tabard_sway=(-0.2, 0.2)),
        # 4: standing up
        dict(hip=(0.0, 28.0), lean=7.0, head_tilt=4.0, front_ankle=(6.0, AH), back_ankle=(-6.2, AH),
             shield=(11.5, 33.5, 6.0), far_hand=(9.9, 33.1), sword=(11.5, 31.0, -55.0)),
    ]


def heal_poses():
    g = dict(sword=(12.0, 28.6, -50.0))
    return [
        dict(g, shield=(7.4, 30.5, 12.0), far_hand=(2.0, 34.0), flask=(2.2, 37.0, 0.0)),
        dict(g, shield=(6.8, 30.0, 12.0), far_hand=(6.5, 41.0), flask=(7.2, 44.2, 16.0), head_tilt=3.0),
        dict(g, shield=(6.6, 29.8, 12.0), far_hand=(8.0, 47.6), flask=(8.6, 50.6, 40.0), head_tilt=8.0),
        dict(g, hip=(0.0, HIP + 0.8), shield=(6.6, 30.2, 12.0), far_hand=(8.4, 49.6), flask=(9.0, 52.4, 72.0),
             head_tilt=17.0, lean=-2.0, tabard_sway=(0.0, 0.3)),
        dict(g, shield=(7.0, 30.5, 12.0), far_hand=(6.6, 42.0), flask=(7.2, 45.0, 26.0), head_tilt=6.0),
        dict(g, shield=(8.0, 33.5, 10.0), far_hand=(2.0, 34.4), flask=(2.2, 37.2, -6.0), head_tilt=1.0),
    ]


def victory_poses():
    return [
        dict(hip=(0.0, HIP + 0.3), lean=-4.0, head_tilt=10.0, shield=(11.5, 47.0, -6.0), far_hand=(10.0, 46.2),
             sword=(5.8, 47.5, 84.0), tabard_sway=(0.0, 0.4)),
        dict(hip=(0.0, HIP + 1.6), lean=-5.0, head_tilt=12.0, shield=(11.8, 48.6, -7.0), far_hand=(10.3, 47.7),
             sword=(5.6, 49.0, 85.0), tabard_lift=1.2, tabard_sway=(0.2, -0.6),
             front_ankle=(5.4, 6.8), back_ankle=(-5.6, 6.6), front_pitch=14.0, back_pitch=14.0),
        dict(hip=(0.0, HIP + 0.8), lean=-4.0, head_tilt=11.0, shield=(11.6, 47.8, -6.0), far_hand=(10.1, 47.0),
             sword=(5.8, 48.2, 84.0), tabard_sway=(0.0, 0.4)),
        dict(hip=(0.0, HIP + 0.2), lean=-3.0, head_tilt=10.0, shield=(11.5, 46.8, -5.0), far_hand=(10.0, 46.0),
             sword=(5.9, 47.2, 83.0), tabard_sway=(0.0, 0.2)),
    ]



def showcase_poses():
    """Signature loop: raise shield and sword in a glowing guard, victory hop, settle."""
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
    """Block (hold): kite shield raised in front, braced behind it, sword low at the back."""
    return [
        dict(hip=(0.0, HIP - 1.4), lean=6.0, front_ankle=(7.4, AH), back_ankle=(-7.6, AH),
             shield=(15.4, 38.6, -2.0), far_hand=(13.8, 38.0), sword=(9.0, 30.0, -78.0),
             head_tilt=6.0, tabard_sway=(-0.6, 0.4), tabard_lift=-0.4, tabard_wind=0.06),
        dict(hip=(0.0, HIP - 1.0), lean=5.2, front_ankle=(7.4, AH), back_ankle=(-7.6, AH),
             shield=(15.5, 39.3, -3.0), far_hand=(13.9, 38.7), sword=(9.2, 30.4, -76.0),
             head_tilt=7.0, tabard_sway=(-0.3, 0.2), tabard_lift=-0.2, tabard_wind=0.08),
    ]


def dash_poses():
    """Dash (Shift): a shield-first charge toward the cursor, sword trailing behind."""
    return [
        # 0: coil
        dict(hip=(-0.6, 26.8), lean=10.0, front_ankle=(6.8, AH), back_ankle=(-7.4, AH),
             shield=(13.0, 37.0, 6.0), far_hand=(11.4, 36.6), sword=(2.4, 33.0, -108.0),
             head_tilt=4.0, tabard_sway=(-0.8, 0.2), tabard_lift=-0.4),
        # 1: push off
        dict(hip=(1.6, 28.6), lean=16.0, front_ankle=(9.8, AH), front_pitch=14.0,
             back_ankle=(-9.4, 7.6), back_pitch=-30.0,
             shield=(16.6, 38.6, -6.0), far_hand=(15.0, 38.2), sword=(1.0, 34.6, -112.0),
             head_tilt=4.0, tabard_sway=(-1.4, 0.6), tabard_lift=1.2, tabard_wind=0.22),
        # 2: full charge (both feet off the floor)
        dict(hip=(2.0, 29.0), lean=18.0, front_ankle=(10.8, 9.0), front_pitch=10.0,
             back_ankle=(-10.6, 9.6), back_pitch=-28.0,
             shield=(17.2, 39.0, -8.0), far_hand=(15.6, 38.6), sword=(-0.2, 35.4, -116.0),
             head_tilt=5.0, tabard_sway=(-1.8, 0.8), tabard_lift=1.8, tabard_wind=0.30),
        # 3: brake
        dict(hip=(0.8, 27.2), lean=10.0, front_ankle=(8.2, AH), back_ankle=(-7.8, AH),
             shield=(15.4, 38.0, -2.0), far_hand=(13.8, 37.6), sword=(6.0, 32.0, -84.0),
             head_tilt=3.0, tabard_sway=(-0.6, 0.3), tabard_lift=0.4, tabard_wind=0.14),
    ]


def anim_table():
    """OrderedDict name -> dict(fps, loop, build). build() -> list[Image]."""
    t = OrderedDict()

    def upright(poses):
        return lambda: [T.build_upright(p).image() for p in poses]

    t['idle'] = dict(fps=6, loop=True, build=upright(idle_poses()))
    t['run'] = dict(fps=12, loop=True, build=upright(run_poses(8)))
    t['jump'] = dict(fps=12, loop=False, build=upright(jump_poses()))
    t['fall'] = dict(fps=10, loop=True, build=upright(fall_poses()))
    t['land'] = dict(fps=14, loop=False, build=upright(land_poses()))
    t['aim_up'] = dict(fps=6, loop=True, build=upright(aim_up_poses()))
    t['attack_primary'] = dict(fps=14, loop=False, build=upright(attack_poses()))
    t['attack_primary_up'] = dict(fps=14, loop=False, build=upright(attack_up_poses()))
    t['ability_shield'] = dict(fps=16, loop=False, build=upright(ability_poses()))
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
        + [T.build_upright(dict(sword=SWORD_IDLE, shield=SHIELD_IDLE)).image()]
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
