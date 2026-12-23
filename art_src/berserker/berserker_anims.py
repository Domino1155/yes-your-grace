"""Realmbreakers — Berserker animation definitions, frame export helpers and contact sheets."""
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
import berserker_draw as B

AH = B.ANKLE_H
HIP = B.HIP_H

NEAR_IDLE = (10.6, 33.0, -48.0)
FAR_IDLE = (-6.4, 43.0, 118.0)


def idle_poses():
    return [
        dict(near_axe=NEAR_IDLE, far_axe=FAR_IDLE),
        dict(near_axe=(10.6, 33.5, -47.0), far_axe=(-6.4, 43.5, 117.0), hip=(0.0, HIP + 0.4),
             head_bob=(0.0, 0.4), kilt_sway=(0.4, 0.0)),
        dict(near_axe=(10.6, 33.9, -46.0), far_axe=(-6.4, 43.9, 116.0), hip=(0.0, HIP + 0.8),
             head_bob=(0.0, 0.7), kilt_sway=(0.8, -0.3), lean=-1.0),
        dict(near_axe=(10.6, 33.5, -47.0), far_axe=(-6.4, 43.5, 117.0), hip=(0.0, HIP + 0.4),
             head_bob=(0.0, 0.3), kilt_sway=(0.4, 0.0)),
    ]


def foot_cycle(p, stride=8.0, lift=6.0):
    """Run cycle foot path. Returns ((f, h), pitch)."""
    p = p % 1.0
    if p < 0.5:
        t = p / 0.5
        f = stride - 2.0 * stride * t
        h = AH
        pitch = 16.0 * max(0.0, 1.0 - t / 0.3) - 30.0 * max(0.0, (t - 0.73) / 0.27)
        h = AH + 0.05 * max(0.0, -pitch)
    else:
        t = (p - 0.5) / 0.5
        f = -stride + 2.0 * stride * (0.5 - 0.5 * math.cos(math.pi * t))
        h = AH + lift * math.sin(math.pi * t)
        pitch = 22.0 * math.sin(math.pi * t)
    return (f, h), pitch


def run_poses(n=8):
    out = []
    for i in range(n):
        p = i / n
        (nf, nh), npitch = foot_cycle(p)
        (bf, bh), bpitch = foot_cycle(p + 0.5)
        bob = math.cos(4.0 * math.pi * (p - 0.08))
        hip_y = 28.2 - 1.6 * bob
        lean = 14.0 + 1.8 * math.sin(4.0 * math.pi * p)
        cyc = math.cos(2.0 * math.pi * p)
        syc = math.sin(2.0 * math.pi * p)
        out.append(dict(
            hip=(0.0, hip_y),
            lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            near_axe=(11.6 + 1.4 * syc, 33.6 + 1.0 * math.sin(4.0 * math.pi * p), -40.0 + 14.0 * syc),
            far_axe=(-6.6 - 1.0 * cyc, 43.2 + 1.2 * math.sin(4.0 * math.pi * p + 1.0), 112.0 + 10.0 * syc, True),
            kilt_sway=(-1.0 - 0.4 * math.sin(4.0 * math.pi * p), 0.3),
            kilt_lift=1.5, kilt_wind=0.45,
            head_bob=(0.0, 0.35 * math.sin(4.0 * math.pi * p)),
            head_tilt=6.0,
        ))
    return out


def jump_poses():
    return [
        # 0: crouch
        dict(hip=(0.4, 23.8), lean=18.0, front_ankle=(6.6, AH), back_ankle=(-6.6, AH),
             near_axe=(10.8, 28.5, -70.0), far_axe=(-6.5, 38.5, 112.0, True),
             kilt_lift=-1.0, kilt_wind=0.12, head_tilt=2.0),
        # 1: launch
        dict(hip=(0.4, 33.5), lean=5.0, front_ankle=(6.2, 11.5), front_pitch=18.0,
             back_ankle=(-5.6, 7.8), back_pitch=-34.0,
             near_axe=(11.5, 37.5, -55.0), far_axe=(-7.0, 47.0, 108.0, True),
             kilt_lift=-2.2, kilt_wind=0.18, head_tilt=8.0),
        # 2: apex tuck
        dict(hip=(0.4, 36.0), lean=2.0, front_ankle=(6.6, 15.5), front_pitch=14.0,
             back_ankle=(-4.4, 12.4), back_pitch=22.0,
             near_axe=(12.0, 40.5, -45.0), far_axe=(-6.8, 49.5, 104.0, True),
             kilt_lift=2.0, kilt_wind=0.08, head_tilt=5.0),
    ]


def fall_poses():
    return [
        dict(hip=(0.4, 35.0), lean=2.0, front_ankle=(6.4, 9.6), front_pitch=20.0,
             back_ankle=(-6.4, 11.2), back_pitch=26.0,
             near_axe=(12.4, 41.5, -35.0), far_axe=(-7.4, 50.0, 100.0, True),
             kilt_lift=5.0, kilt_sway=(0.8, 0.0), head_tilt=3.0),
        dict(hip=(0.4, 34.5), lean=3.0, front_ankle=(6.2, 10.6), front_pitch=24.0,
             back_ankle=(-6.6, 10.4), back_pitch=22.0,
             near_axe=(12.8, 41.0, -30.0), far_axe=(-7.8, 49.6, 98.0, True),
             kilt_lift=6.0, kilt_sway=(1.8, 0.0), head_tilt=4.0),
        dict(hip=(0.4, 35.1), lean=2.0, front_ankle=(6.5, 9.2), front_pitch=18.0,
             back_ankle=(-6.3, 11.6), back_pitch=28.0,
             near_axe=(12.2, 41.8, -36.0), far_axe=(-7.2, 50.2, 101.0, True),
             kilt_lift=4.6, kilt_sway=(0.2, 0.0), head_tilt=3.0),
    ]


def land_poses():
    return [
        dict(hip=(0.4, 22.8), lean=22.0, front_ankle=(6.6, AH), back_ankle=(-6.6, AH),
             near_axe=(10.8, 27.0, -74.0), far_axe=(-6.5, 37.0, 110.0, True),
             kilt_lift=-1.4, kilt_wind=0.15, head_tilt=0.0),
        dict(hip=(0.4, 27.6), lean=8.0, front_ankle=(6.4, AH), back_ankle=(-6.6, AH),
             near_axe=(10.8, 31.5, -56.0), far_axe=(-6.6, 41.5, 114.0, True),
             kilt_wind=0.05, head_tilt=1.0),
    ]


def aim_up_poses():
    base = dict(hip=(0.0, HIP - 0.4), lean=-3.0, head_tilt=12.0,
                near_axe=(8.5, 45.5, 72.0, True), far_axe=(-3.0, 49.5, 96.0, True), kilt_sway=(-0.3, 0.0))
    return [
        dict(base),
        dict(base, near_axe=(8.6, 46.1, 73.5, True), far_axe=(-3.0, 50.1, 97.0, True), hip=(0.0, HIP - 0.2),
             head_tilt=13.0, kilt_sway=(-0.6, 0.1)),
        dict(base, near_axe=(8.5, 45.8, 72.6, True), far_axe=(-3.0, 49.8, 96.4, True), head_tilt=12.4,
             kilt_sway=(-0.4, 0.0)),
        dict(base, near_axe=(8.4, 46.2, 74.0, True), far_axe=(-3.1, 50.2, 97.4, True), hip=(0.0, HIP - 0.2),
             head_tilt=13.2, kilt_sway=(-0.7, 0.1)),
    ]


def attack_poses():
    """Dual Axe Swing: near axe cleaves forward (hit on frame 3), far axe follows (hit on frame 5)."""
    return [
        # 0: ready
        dict(lean=4.0, hip=(0.6, 29.2), near_axe=(10.0, 37.0, 30.0, True), far_axe=(-6.4, 43.0, 118.0, True),
             head_tilt=4.0, front_ankle=(6.6, AH), back_ankle=(-6.4, AH)),
        # 1: wind-up (both axes pulled high behind)
        dict(lean=-6.0, hip=(-0.8, 29.4), near_axe=(-3.0, 48.0, 105.0, True), far_axe=(-7.4, 45.0, 124.0, True),
             head_tilt=6.0, front_ankle=(6.6, AH), back_ankle=(-6.4, AH), kilt_sway=(-0.6, 0.0)),
        # 2: near axe strike start
        dict(lean=4.0, hip=(0.8, 29.0), near_axe=(6.0, 49.0, 62.0, True), far_axe=(-6.4, 44.0, 116.0, True),
             near_swing=dict(pivot=(4.8, 45.0), r_out=29.0, a0=106.0, a1=62.0, band=7.0, tones=2),
             head_tilt=6.0, front_ankle=(7.0, AH), back_ankle=(-6.4, AH), kilt_sway=(-0.5, 0.0)),
        # 3: near axe mid (horizontal cleave, lunge)
        dict(lean=12.0, hip=(2.0, 28.2), near_axe=(13.0, 42.5, 2.0), far_axe=(-6.0, 46.0, 120.0, True),
             near_swing=dict(pivot=(4.8, 45.0), r_out=31.0, a0=56.0, a1=-4.0, band=8.0, tones=2),
             head_tilt=8.0, front_ankle=(8.8, AH), back_ankle=(-6.6, AH),
             kilt_sway=(-1.0, 0.2), kilt_lift=1.0),
        # 4: near axe low finish, far axe raised forward
        dict(lean=14.0, hip=(2.2, 27.4), near_axe=(14.5, 35.5, -42.0),
             far_axe=(3.0, 50.0, 64.0, True),
             near_swing=dict(pivot=(4.8, 44.0), r_out=29.0, a0=0.0, a1=-44.0, band=8.0, tones=2),
             far_swing=dict(pivot=(0.0, 45.5), r_out=27.0, a0=100.0, a1=62.0, band=6.0, tones=2),
             head_tilt=6.0, front_ankle=(8.8, AH), back_ankle=(-6.6, AH),
             kilt_sway=(-0.8, 0.3), kilt_lift=0.8),
        # 5: far axe mid
        dict(lean=10.0, hip=(1.8, 28.0), near_axe=(9.0, 36.0, -20.0), far_axe=(10.0, 45.0, 10.0),
             far_swing=dict(pivot=(1.0, 45.0), r_out=28.0, a0=56.0, a1=4.0, band=7.0, tones=2),
             head_tilt=5.0, front_ankle=(8.2, AH), back_ankle=(-6.6, AH), kilt_sway=(-0.6, 0.2)),
        # 6: far axe low finish, recover
        dict(lean=6.0, hip=(0.8, 28.8), near_axe=(10.2, 34.5, -40.0), far_axe=(11.0, 36.5, -42.0),
             far_swing=dict(pivot=(1.0, 44.0), r_out=26.0, a0=-2.0, a1=-40.0, band=6.0, tones=1),
             head_tilt=3.0, front_ankle=(7.2, AH), back_ankle=(-6.4, AH), kilt_sway=(-0.3, 0.1)),
    ]


def attack_up_poses():
    """Rising double chop from a low crouch to axes overhead."""
    return [
        # 0: ready low
        dict(lean=6.0, hip=(0.8, 28.8), near_axe=(10.5, 31.0, -60.0), far_axe=(-5.6, 37.0, 110.0, True),
             head_tilt=6.0, front_ankle=(6.6, AH), back_ankle=(-6.4, AH)),
        # 1: wind-up low
        dict(lean=10.0, hip=(1.0, 27.4), near_axe=(12.0, 27.5, -78.0), far_axe=(-4.6, 33.0, 104.0, True),
             head_tilt=4.0, front_ankle=(6.8, AH), back_ankle=(-6.4, AH), kilt_sway=(-0.6, 0.0)),
        # 2: rise start
        dict(lean=2.0, hip=(1.0, 28.2), near_axe=(13.0, 36.5, -18.0), far_axe=(-5.0, 40.0, 112.0, True),
             near_swing=dict(pivot=(4.8, 44.0), r_out=28.0, a0=-72.0, a1=-12.0, band=7.0, tones=2),
             head_tilt=8.0, front_ankle=(7.0, AH), back_ankle=(-6.4, AH), kilt_sway=(-0.5, 0.1)),
        # 3: rise mid
        dict(lean=-6.0, hip=(1.0, 29.8), near_axe=(11.0, 45.0, 48.0), far_axe=(-5.6, 46.0, 114.0, True),
             near_swing=dict(pivot=(4.8, 45.0), r_out=30.0, a0=-8.0, a1=50.0, band=8.0, tones=2),
             head_tilt=12.0, front_ankle=(6.8, AH), back_ankle=(-6.4, AH),
             kilt_sway=(-0.8, 0.3), kilt_lift=0.8),
        # 4: overhead finish
        dict(lean=-8.0, hip=(0.8, 30.2), near_axe=(8.0, 48.0, 84.0, True), far_axe=(-3.2, 49.5, 96.0, True),
             near_swing=dict(pivot=(4.8, 45.0), r_out=29.0, a0=50.0, a1=86.0, band=8.0, tones=2),
             far_swing=dict(pivot=(0.0, 46.0), r_out=27.0, a0=70.0, a1=96.0, band=6.0, tones=2),
             head_tilt=14.0, front_ankle=(6.6, AH), back_ankle=(-6.4, AH),
             kilt_sway=(-0.4, 0.4), kilt_lift=1.2),
        # 5: recover
        dict(lean=2.0, hip=(0.6, 29.2), near_axe=(10.2, 36.0, 8.0), far_axe=(-6.0, 43.5, 116.0, True),
             head_tilt=4.0, front_ankle=(6.4, AH), back_ankle=(-6.4, AH), kilt_sway=(-0.2, 0.0)),
    ]


def enrage_poses():
    """Enrage: coil low, then throw both axes skyward and roar (no VFX; aura is separate)."""
    return [
        # 0: coil
        dict(hip=(0.0, 27.5), lean=10.0, head_tilt=4.0, near_axe=(9.0, 31.0, -50.0), far_axe=(-7.0, 40.0, 116.0, True),
             kilt_lift=-0.6, front_ankle=(6.6, AH), back_ankle=(-6.6, AH)),
        # 1: rise
        dict(hip=(0.0, 30.6), lean=0.0, head_tilt=-6.0, mouth_open=0.5,
             near_axe=(6.4, 43.4, 74.0, True), far_axe=(-7.6, 46.0, 108.0, True),
             kilt_lift=0.6, front_ankle=(6.8, AH), back_ankle=(-6.8, AH)),
        # 2: roar peak
        dict(hip=(0.0, 31.6), lean=-8.0, head_tilt=-14.0, mouth_open=1.0,
             near_axe=(6.6, 50.0, 82.0, True), far_axe=(-8.6, 49.6, 100.0, True),
             near_elbow='down', far_elbow='down',
             kilt_lift=1.4, kilt_sway=(0.2, 0.4), front_ankle=(6.8, AH), back_ankle=(-6.8, AH)),
        # 3: roar hold
        dict(hip=(0.0, 31.2), lean=-9.0, head_tilt=-15.0, mouth_open=1.0,
             near_axe=(6.8, 50.6, 84.0, True), far_axe=(-9.0, 50.0, 102.0, True),
             near_elbow='down', far_elbow='down',
             kilt_lift=1.0, kilt_sway=(-0.2, 0.3), front_ankle=(6.8, AH), back_ankle=(-6.8, AH)),
        # 4: settle
        dict(hip=(0.0, 30.4), lean=-3.0, head_tilt=-4.0, mouth_open=0.4,
             near_axe=(6.6, 45.0, 70.0, True), far_axe=(-8.2, 46.5, 108.0, True),
             kilt_lift=0.4, front_ankle=(6.6, AH), back_ankle=(-6.6, AH)),
        # 5: return
        dict(hip=(0.0, 29.6), lean=0.0, head_tilt=0.0, near_axe=(10.2, 35.0, -30.0), far_axe=(-6.4, 43.5, 118.0, True),
             front_ankle=(6.4, AH), back_ankle=(-6.4, AH)),
    ]


def hurt_poses():
    return [
        dict(hip=(-1.8, 28.0), lean=-12.0, head_tilt=-14.0, mouth_open=0.5,
             front_ankle=(6.6, AH), back_ankle=(-6.8, AH),
             near_axe=(8.5, 35.0, -70.0), far_axe=(-8.0, 42.0, 122.0, True), kilt_sway=(-1.6, 0.8)),
        dict(hip=(-2.8, 27.0), lean=-18.0, head_tilt=-18.0, mouth_open=0.6,
             front_ankle=(6.6, AH), back_ankle=(-7.0, AH),
             near_axe=(7.5, 34.0, -78.0), far_axe=(-8.8, 41.0, 126.0, True), kilt_sway=(-1.2, 1.4)),
        dict(hip=(-1.0, 28.4), lean=-5.0, head_tilt=-5.0,
             front_ankle=(6.4, AH), back_ankle=(-6.6, AH),
             near_axe=(9.5, 34.2, -58.0), far_axe=(-7.0, 42.6, 120.0, True), kilt_sway=(-0.5, 0.3)),
    ]


def knockdown_poses():
    return [
        dict(hip=(-3.0, 26.5), lean=-30.0, head_tilt=-16.0, mouth_open=0.5,
             front_ankle=(5.8, 7.0), front_pitch=18.0, back_ankle=(-5.8, AH),
             near_axe=(8.6, 37.0, -86.0), far_axe=(-7.0, 40.0, 128.0, True), kilt_sway=(-1.8, 0.8)),
        dict(hip=(-6.0, 20.5), lean=-60.0, head_tilt=-8.0,
             front_ankle=(5.8, 12.0), front_pitch=30.0, back_ankle=(-2.4, 10.4), back_pitch=20.0,
             near_axe=(8.0, 35.0, -96.0), far_axe=(2.0, 30.0, 104.0, True), kilt_lift=3.0, kilt_sway=(-1.6, 1.6)),
        dict(hip=(-7.5, 11.5), lean=-78.0, head_tilt=0.0,
             front_ankle=(7.0, 9.0), front_pitch=40.0, back_ankle=(2.0, 10.0), back_pitch=30.0,
             near_axe=(8.0, 24.0, -40.0), far_axe=None, far_hand=(4.0, 10.0), far_elbow='down',
             kilt_lift=4.0, kilt_sway=(-1.0, 1.2)),
    ]


def revive_poses():
    return [
        # 1: pushing up from the floor (far hand props behind, axes: near in hand, far on the ground)
        dict(hip=(-5.5, 14.0), lean=-50.0, head_tilt=12.0, front_ankle=(8.6, AH + 1.3), front_pitch=40.0,
             back_ankle=(1.4, AH + 1.0), back_pitch=30.0,
             near_axe=(11.0, 21.0, -30.0), far_axe=None, far_hand=(9.0, 8.0), far_elbow='down',
             kilt_sway=(-1.2, 0.6)),
        # 2: on one knee
        dict(hip=(-3.5, 18.5), lean=-20.0, head_tilt=16.0, front_ankle=(6.8, AH), back_ankle=(-2.6, 7.4),
             back_pitch=-25.0, near_axe=(11.0, 21.0, -55.0), far_axe=(3.0, 23.5, 60.0, True),
             kilt_sway=(-0.6, 0.4)),
        # 3: crouch
        dict(hip=(-1.5, 23.2), lean=13.0, head_tilt=10.0, front_ankle=(6.4, AH), back_ankle=(-6.0, AH),
             back_pitch=-10.0, near_axe=(11.0, 25.5, -58.0), far_axe=(-2.0, 34.0, 108.0, True),
             kilt_sway=(-0.2, 0.2)),
        # 4: standing up
        dict(hip=(0.0, 28.2), lean=7.0, head_tilt=4.0, front_ankle=(6.2, AH), back_ankle=(-6.4, AH),
             near_axe=(11.0, 30.5, -52.0), far_axe=(-5.0, 42.0, 114.0, True)),
    ]


def heal_poses():
    g = dict(near_axe=(10.6, 31.5, -50.0), far_axe=None, far_elbow='down')
    return [
        dict(g, far_hand=(2.0, 34.0), flask=(2.2, 37.0, 0.0)),
        dict(g, far_hand=(6.5, 41.0), flask=(7.2, 44.2, 16.0), head_tilt=3.0),
        dict(g, far_hand=(8.2, 47.2), flask=(8.8, 50.2, 40.0), head_tilt=8.0),
        dict(g, hip=(0.0, HIP + 0.8), far_hand=(8.6, 49.2), flask=(9.2, 52.0, 72.0), head_tilt=17.0, lean=-2.0,
             mouth_open=0.6, kilt_sway=(0.0, 0.3)),
        dict(g, far_hand=(6.8, 42.0), flask=(7.4, 45.0, 26.0), head_tilt=6.0),
        dict(g, far_hand=(2.4, 34.6), flask=(2.6, 37.4, -6.0), head_tilt=1.0),
    ]


def victory_poses():
    return [
        dict(hip=(0.0, HIP + 0.3), lean=-4.0, head_tilt=8.0, mouth_open=0.6,
             near_axe=(6.6, 47.6, 80.0, True), far_axe=(-8.4, 46.4, 102.0, True), kilt_sway=(0.0, 0.4)),
        dict(hip=(0.0, HIP + 1.6), lean=-5.0, head_tilt=10.0, mouth_open=0.8,
             near_axe=(6.6, 48.6, 82.0, True), far_axe=(-8.6, 47.4, 104.0, True),
             kilt_lift=1.2, kilt_sway=(0.2, -0.6),
             front_ankle=(5.6, 6.8), back_ankle=(-5.8, 6.6), front_pitch=14.0, back_pitch=14.0),
        dict(hip=(0.0, HIP + 0.8), lean=-4.0, head_tilt=9.0, mouth_open=0.6,
             near_axe=(6.6, 48.1, 81.0, True), far_axe=(-8.5, 46.9, 103.0, True),
             kilt_lift=0.4, kilt_sway=(0.0, 0.4)),
        dict(hip=(0.0, HIP + 0.2), lean=-3.0, head_tilt=8.0, mouth_open=0.5,
             near_axe=(6.7, 47.3, 80.0, True), far_axe=(-8.4, 46.1, 102.0, True), kilt_sway=(0.0, 0.2)),
    ]



def showcase_poses():
    """Signature loop: twin-axe cleave, then coil and roar with both axes raised."""
    idle = idle_poses()
    at = attack_poses()
    en = enrage_poses()
    return [
        idle[0], idle[1], idle[2], idle[3],
        at[0], at[1], at[2], at[3], at[4], at[5], at[6],
        en[0], en[1], en[2], en[3], en[3], en[4], en[5],
    ]


# ---------------------------------------------------------------------------
# Animation table
# ---------------------------------------------------------------------------

def block_poses():
    """Block (hold): low crouch with both axes raised and crossed in front of the face."""
    return [
        dict(hip=(0.0, HIP - 1.8), lean=10.0, front_ankle=(8.2, AH), back_ankle=(-8.4, AH),
             near_axe=(13.6, 28.6, 144.0, True), far_axe=(-2.2, 28.6, 36.0, True),
             head_tilt=9.0, kilt_lift=-0.6, kilt_wind=0.12, kilt_sway=(-0.4, 0.2)),
        dict(hip=(0.0, HIP - 1.4), lean=9.2, front_ankle=(8.2, AH), back_ankle=(-8.4, AH),
             near_axe=(13.6, 29.2, 142.0, True), far_axe=(-2.2, 29.2, 38.0, True),
             head_tilt=10.0, kilt_lift=-0.4, kilt_wind=0.08, kilt_sway=(-0.2, 0.1)),
    ]


def dash_poses():
    """Dash (Shift): a bull-rush lunge toward the cursor with both axes swept back."""
    return [
        # 0: coil
        dict(hip=(-1.0, 23.6), lean=18.0, front_ankle=(6.6, AH), back_ankle=(-7.4, AH),
             near_axe=(4.2, 28.0, -128.0), far_axe=(-8.4, 37.0, 122.0, True),
             head_tilt=4.0, kilt_lift=-1.0, kilt_wind=0.2),
        # 1: push off
        dict(hip=(1.4, 29.6), lean=24.0, front_ankle=(10.6, AH + 0.8), front_pitch=20.0,
             back_ankle=(-10.0, 7.8), back_pitch=-32.0,
             near_axe=(1.4, 35.0, -118.0), far_axe=(-11.4, 46.0, 116.0, True),
             head_tilt=8.0, kilt_lift=1.4, kilt_wind=0.4, kilt_sway=(-1.2, 0.4)),
        # 2: leap (both feet off the floor)
        dict(hip=(1.6, 30.2), lean=26.0, front_ankle=(11.4, 12.0), front_pitch=10.0,
             back_ankle=(-10.4, 9.4), back_pitch=-30.0,
             near_axe=(0.2, 35.8, -122.0), far_axe=(-12.4, 47.0, 114.0, True),
             head_tilt=10.0, kilt_lift=2.6, kilt_wind=0.55, kilt_sway=(-1.8, 0.8)),
        # 3: brake
        dict(hip=(0.6, 25.4), lean=14.0, front_ankle=(8.2, AH), back_ankle=(-8.0, AH),
             near_axe=(9.6, 32.6, -44.0), far_axe=(-7.4, 41.6, 116.0, True),
             head_tilt=4.0, kilt_lift=0.4, kilt_wind=0.22, kilt_sway=(-0.6, 0.3)),
    ]


def anim_table():
    """OrderedDict name -> dict(fps, loop, build). build() -> list[Image]."""
    t = OrderedDict()

    def upright(poses):
        return lambda: [B.build_upright(p).image() for p in poses]

    t['idle'] = dict(fps=6, loop=True, build=upright(idle_poses()))
    t['run'] = dict(fps=13, loop=True, build=upright(run_poses(8)))
    t['jump'] = dict(fps=12, loop=False, build=upright(jump_poses()))
    t['fall'] = dict(fps=10, loop=True, build=upright(fall_poses()))
    t['land'] = dict(fps=14, loop=False, build=upright(land_poses()))
    t['aim_up'] = dict(fps=6, loop=True, build=upright(aim_up_poses()))
    t['attack_primary'] = dict(fps=14, loop=False, build=upright(attack_poses()))
    t['attack_primary_up'] = dict(fps=14, loop=False, build=upright(attack_up_poses()))
    t['ability_enrage'] = dict(fps=16, loop=False, build=upright(enrage_poses()))
    t['hurt'] = dict(fps=12, loop=False, build=upright(hurt_poses()))
    t['knockdown'] = dict(fps=12, loop=False, build=upright(knockdown_poses()))
    t['downed'] = dict(fps=4, loop=True, build=lambda: [
        B.build_lying(0.0, 0.0, False).image(),
        B.build_lying(0.5, 0.6, False).image(),
        B.build_lying(1.0, 1.0, False).image(),
        B.build_lying(0.5, 0.4, False).image(),
    ])
    t['revive'] = dict(fps=10, loop=False, build=lambda: (
        [B.build_lying(0.0, 0.0, True).image()] + [B.build_upright(p).image() for p in revive_poses()]
        + [B.build_upright(dict(near_axe=NEAR_IDLE, far_axe=FAR_IDLE)).image()]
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
        gy = y + (B.OY + 1) * zoom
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
