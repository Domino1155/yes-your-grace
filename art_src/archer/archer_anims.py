"""Realmbreakers — Archer animation definitions, frame export and contact sheets."""
from __future__ import annotations

import json
import math
import sys
from collections import OrderedDict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

import numpy as np
from PIL import Image

import pixelkit as pk
import archer_draw as A

AH = A.ANKLE_H
HIP = A.HIP_H


# ---------------------------------------------------------------------------
# Pose libraries
# ---------------------------------------------------------------------------

def idle_poses():
    return [
        dict(),
        dict(hip=(0.0, HIP + 0.4), head_bob=(0.0, 0.4), cloak_sway=(0.4, 0.0), grip=(13.6, 32.3)),
        dict(hip=(0.0, HIP + 0.8), head_bob=(0.0, 0.7), cloak_sway=(0.9, -0.4), grip=(13.6, 32.7), lean=-1.0),
        dict(hip=(0.0, HIP + 0.4), head_bob=(0.0, 0.3), cloak_sway=(0.4, 0.0), grip=(13.6, 32.2)),
    ]


def foot_cycle(p, stride=8.6, lift=6.4):
    """Run cycle foot path. Returns ((f, h), pitch)."""
    p = p % 1.0
    if p < 0.5:
        t = p / 0.5
        f = stride - 2.0 * stride * t
        h = AH
        pitch = 18.0 * max(0.0, 1.0 - t / 0.3) - 32.0 * max(0.0, (t - 0.72) / 0.28)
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
        hip_y = 27.9 - 1.4 * bob
        lean = 13.5 + 1.5 * math.sin(4.0 * math.pi * p)
        out.append(dict(
            hip=(0.0, hip_y),
            lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            cloak_wind=0.62 + 0.12 * math.sin(4.0 * math.pi * (p + 0.1)),
            cloak_lift=1.2 + 0.9 * math.sin(4.0 * math.pi * (p + 0.2)),
            cloak_sway=(-0.4, 0.0),
            grip=(14.0 + 1.4 * math.sin(2.0 * math.pi * (p + 0.1)), 32.2 + 0.8 * math.sin(4.0 * math.pi * p)),
            aim=10.0 + 5.0 * math.sin(2.0 * math.pi * p),
            pull=4.0, show_arrow=False,
            draw_hand=(2.6 - 4.8 * math.cos(2.0 * math.pi * p), 9.2 + 1.2 * math.sin(2.0 * math.pi * p)),
            far_elbow='down',
            head_bob=(0.0, 0.35 * math.sin(4.0 * math.pi * p)),
            head_tilt=6.0,
            back_pitch_override=None,
        ))
    return out


def jump_poses():
    return [
        # 0: crouch (anticipation)
        dict(hip=(0.4, 23.2), lean=18.0, front_ankle=(5.4, AH), back_ankle=(-5.6, AH),
             cloak_wind=0.15, cloak_lift=-1.2, grip=(13.2, 27.0), aim=20.0, head_tilt=2.0,
             draw_hand=(4.0, 9.0), far_elbow='down'),
        # 1: launch
        dict(hip=(0.4, 33.0), lean=6.0, front_ankle=(5.4, 11.5), front_pitch=18.0,
             back_ankle=(-4.6, 7.6), back_pitch=-34.0,
             cloak_wind=0.22, cloak_lift=-2.6, grip=(13.6, 37.0), aim=12.0, head_tilt=8.0,
             draw_hand=(-0.5, 12.5), far_elbow='down'),
        # 2: apex tuck
        dict(hip=(0.4, 35.6), lean=3.0, front_ankle=(5.8, 16.0), front_pitch=14.0,
             back_ankle=(-3.8, 12.6), back_pitch=22.0,
             cloak_wind=0.10, cloak_lift=2.2, grip=(14.0, 40.5), aim=10.0, head_tilt=5.0,
             draw_hand=(4.5, 16.5), far_elbow='down'),
    ]


def fall_poses():
    return [
        dict(hip=(0.4, 34.5), lean=2.0, front_ankle=(5.4, 9.4), front_pitch=20.0,
             back_ankle=(-5.4, 11.0), back_pitch=26.0, cloak_lift=5.2, cloak_sway=(0.8, 0.0),
             cloak_wind=0.0, grip=(14.6, 41.5), aim=18.0, head_tilt=3.0, draw_hand=(5.0, 21.0), far_elbow='down'),
        dict(hip=(0.4, 34.0), lean=3.0, front_ankle=(5.2, 10.4), front_pitch=24.0,
             back_ankle=(-5.6, 10.2), back_pitch=22.0, cloak_lift=6.2, cloak_sway=(1.8, 0.0),
             cloak_wind=0.0, grip=(14.4, 41.0), aim=16.0, head_tilt=4.0, draw_hand=(5.6, 20.0), far_elbow='down'),
        dict(hip=(0.4, 34.6), lean=2.0, front_ankle=(5.5, 9.0), front_pitch=18.0,
             back_ankle=(-5.3, 11.4), back_pitch=28.0, cloak_lift=4.6, cloak_sway=(0.2, 0.0),
             cloak_wind=0.0, grip=(14.6, 41.8), aim=19.0, head_tilt=3.0, draw_hand=(4.8, 21.5), far_elbow='down'),
    ]


def land_poses():
    return [
        dict(hip=(0.4, 22.4), lean=22.0, front_ankle=(5.6, AH), back_ankle=(-5.6, AH),
             cloak_wind=0.18, cloak_lift=-1.6, grip=(13.0, 26.0), aim=22.0, head_tilt=0.0,
             draw_hand=(4.5, 8.5), far_elbow='down'),
        dict(hip=(0.4, 27.2), lean=8.0, front_ankle=(5.4, AH), back_ankle=(-5.6, AH),
             cloak_wind=0.06, cloak_lift=-0.4, grip=(13.6, 31.0), aim=10.0, head_tilt=1.0,
             draw_hand=(2.2, 8.0), far_elbow='down'),
    ]


AIM_UP_BASE = dict(grip=(15.5, 51.5), aim=58.0, pull=9.5, draw_hand='string', lean=-5.0, head_tilt=18.0,
                   show_arrow=True, arrow_len=24.0, front_ankle=(5.0, AH), back_ankle=(-5.8, AH))


def aim_up_poses():
    b = dict(AIM_UP_BASE)
    return [
        dict(b),
        dict(b, pull=10.4, grip=(15.6, 52.0), aim=59.0, lean=-5.8, head_tilt=19.0, cloak_sway=(-0.7, 0.2)),
        dict(b, pull=9.8, grip=(15.5, 51.8), aim=58.4, lean=-5.2, head_tilt=18.4, cloak_sway=(-0.4, 0.0)),
        dict(b, pull=10.6, grip=(15.7, 52.1), aim=59.4, lean=-6.0, head_tilt=19.2, cloak_sway=(-0.8, 0.3)),
    ]


def attack_poses():
    common = dict(front_ankle=(6.2, AH), back_ankle=(-5.4, AH))
    return [
        dict(common, grip=(16.0, 46.5), aim=0.0, pull=10.4, draw_hand='string', lean=4.0, head_tilt=4.0, show_arrow=True),
        dict(common, grip=(16.4, 46.8), aim=-1.0, pull=11.8, draw_hand='string', lean=2.0, head_tilt=4.0, show_arrow=True,
             cloak_sway=(-0.6, 0.0)),
        dict(common, grip=(16.6, 47.6), aim=3.0, pull=4.0, draw_hand=(-3.2, 45.0), lean=-3.0, head_tilt=6.0, show_arrow=False,
             cloak_sway=(1.2, 0.4)),
        dict(common, grip=(15.2, 45.0), aim=-4.0, pull=4.0, draw_hand=(-1.5, 40.0), lean=0.0, head_tilt=3.0, show_arrow=False,
             cloak_sway=(0.6, -0.2), far_elbow='down'),
        dict(common, grip=(14.0, 38.5), aim=8.0, pull=4.0, draw_hand=(1.2, 20.0), lean=2.0, head_tilt=1.0, show_arrow=False,
             far_elbow='down'),
        dict(grip=(13.7, 33.5), aim=9.0, pull=4.0, show_arrow=False, lean=0.0),
    ]


def attack_up_poses():
    common = dict(draw_hand='string', show_arrow=True, arrow_len=24.0, front_ankle=(5.0, AH), back_ankle=(-5.8, AH))
    return [
        dict(common, grip=(15.5, 51.5), aim=58.0, pull=9.5, lean=-5.0, head_tilt=18.0),
        dict(common, grip=(15.8, 52.2), aim=59.5, pull=11.2, lean=-7.0, head_tilt=19.5, cloak_sway=(-0.8, 0.2)),
        dict(common, grip=(16.2, 53.5), aim=64.0, pull=4.0, draw_hand=(2.0, 44.0), show_arrow=False, lean=-2.0,
             head_tilt=16.0, cloak_sway=(0.8, -0.4)),
        dict(common, grip=(15.6, 51.5), aim=54.0, pull=4.0, draw_hand=(2.5, 37.0), show_arrow=False, lean=-4.0,
             head_tilt=12.0, far_elbow='down'),
        dict(common, grip=(14.6, 44.0), aim=32.0, pull=4.0, draw_hand=(2.0, 22.0), show_arrow=False, lean=-1.0,
             head_tilt=8.0, far_elbow='down'),
        dict(grip=(13.8, 34.5), aim=10.0, pull=4.0, show_arrow=False, head_tilt=2.0),
    ]


def ability_poses():
    common = dict(front_ankle=(5.4, AH), back_ankle=(-5.6, AH))
    return [
        dict(common, grip=(14.5, 50.0), aim=68.0, pull=6.0, draw_hand='string', lean=-4.0, head_tilt=18.0,
             show_arrow=True, arrow_len=24.0),
        dict(common, grip=(12.6, 57.5), aim=80.0, pull=11.0, draw_hand='string', lean=-8.0, head_tilt=24.0,
             show_arrow=True, arrow_len=24.0, cloak_sway=(-1.2, 0.6)),
        dict(common, hip=(0.0, HIP + 0.8), grip=(12.8, 59.0), aim=86.0, pull=4.0, draw_hand=(3.0, 50.0), lean=-10.0,
             head_tilt=25.0, show_arrow=False, cloak_sway=(1.0, -0.8)),
        dict(common, grip=(12.6, 58.2), aim=80.0, pull=5.0, draw_hand=(-2.0, 42.0), lean=-7.0, head_tilt=22.0,
             show_arrow=False, far_elbow='down'),
        dict(common, grip=(12.6, 58.0), aim=82.0, pull=10.5, draw_hand='string', lean=-8.0, head_tilt=24.0,
             show_arrow=True, arrow_len=24.0, cloak_sway=(-0.8, 0.3)),
        dict(common, hip=(0.0, HIP + 0.8), grip=(12.8, 59.0), aim=86.0, pull=4.0, draw_hand=(3.0, 50.0), lean=-10.0,
             head_tilt=25.0, show_arrow=False, cloak_sway=(1.0, -0.8)),
        dict(common, grip=(15.0, 47.0), aim=40.0, pull=4.0, draw_hand=(2.5, 22.0), lean=-3.0, head_tilt=10.0,
             show_arrow=False, far_elbow='down'),
        dict(grip=(13.9, 35.5), aim=14.0, pull=4.0, show_arrow=False, head_tilt=3.0),
    ]


def hurt_poses():
    return [
        dict(hip=(-1.5, 27.5), lean=-12.0, head_tilt=-16.0, front_ankle=(5.8, AH), back_ankle=(-6.2, AH),
             grip=(10.8, 38.0), aim=30.0, pull=4.0, show_arrow=False, draw_hand=(5.5, 22.0), far_elbow='down',
             cloak_sway=(-1.8, 1.0), cloak_wind=-0.08),
        dict(hip=(-2.5, 26.5), lean=-18.0, head_tilt=-21.0, front_ankle=(5.8, AH), back_ankle=(-6.4, AH),
             grip=(10.2, 36.5), aim=34.0, pull=4.0, show_arrow=False, draw_hand=(6.2, 26.0), far_elbow='down',
             cloak_sway=(-1.4, 1.8), cloak_wind=-0.05),
        dict(hip=(-1.0, 27.8), lean=-6.0, head_tilt=-6.0, front_ankle=(5.5, AH), back_ankle=(-5.8, AH),
             grip=(11.8, 35.0), aim=16.0, pull=4.0, show_arrow=False, draw_hand=(3.0, 12.0), far_elbow='down',
             cloak_sway=(-0.6, 0.4)),
    ]


def knockdown_poses():
    return [
        dict(hip=(-3.0, 26.0), lean=-30.0, head_tilt=-18.0, front_ankle=(5.0, 6.8), front_pitch=18.0,
             back_ankle=(-4.8, AH), grip=(9.0, 40.0), aim=50.0, pull=4.0, show_arrow=False,
             draw_hand=(7.0, 25.0), far_elbow='down', cloak_sway=(-2.0, 1.0)),
        dict(hip=(-6.0, 20.0), lean=-60.0, head_tilt=-8.0, front_ankle=(5.0, 12.0), front_pitch=30.0,
             back_ankle=(-2.0, 10.0), back_pitch=20.0, grip=(8.0, 37.0), aim=70.0, pull=4.0, show_arrow=False,
             draw_hand=(8.5, 24.0), far_elbow='down', cloak_lift=3.0, cloak_sway=(-2.0, 2.0)),
        dict(hip=(-7.5, 11.0), lean=-80.0, head_tilt=0.0, front_ankle=(7.0, 9.0), front_pitch=40.0,
             back_ankle=(2.0, 10.0), back_pitch=30.0, grip=(6.0, 24.0), aim=85.0, pull=4.0, show_arrow=False,
             draw_hand=(10.0, 14.0), far_elbow='down', cloak_lift=5.0, cloak_wind=0.35, quiver=False),
    ]


def revive_poses():
    return [
        # 1: pushing up from the floor (torso reclined, hand on the ground behind)
        dict(hip=(-5.5, 13.5), lean=-52.0, head_tilt=12.0, front_ankle=(8.0, AH), front_pitch=40.0,
             back_ankle=(1.0, AH), back_pitch=30.0, grip=(10.0, 12.0), aim=80.0, pull=4.0, show_arrow=False,
             draw_hand=(9.0, 3.6), far_elbow='down', cloak_sway=(-1.5, 1.0)),
        # 2: on one knee, rising
        dict(hip=(-3.5, 18.0), lean=-22.0, head_tilt=16.0, front_ankle=(6.5, AH), back_ankle=(-2.5, 7.1),
             back_pitch=-25.0, grip=(12.0, 16.0), aim=75.0, pull=4.0, show_arrow=False,
             draw_hand=(7.0, 9.0), far_elbow='down', cloak_sway=(-0.8, 0.6)),
        # 3: crouch
        dict(hip=(-1.5, 22.5), lean=14.0, head_tilt=10.0, front_ankle=(5.8, AH), back_ankle=(-5.2, AH),
             back_pitch=-10.0, grip=(12.5, 24.0), aim=40.0, pull=4.0, show_arrow=False,
             draw_hand=(4.0, 8.0), far_elbow='down', cloak_sway=(-0.3, 0.2)),
        # 4: standing up
        dict(hip=(0.0, 27.0), lean=8.0, head_tilt=4.0, front_ankle=(5.4, AH), back_ankle=(-5.6, AH),
             grip=(13.2, 29.5), aim=14.0, pull=4.0, show_arrow=False, draw_hand=(2.5, 8.0), far_elbow='down'),
    ]


def heal_poses():
    g = dict(grip=(13.6, 31.5), aim=10.0, pull=4.0, show_arrow=False)
    return [
        dict(g, draw_hand=(-0.6, 6.5), flask=(-0.6, 9.6, 0.0), far_elbow='down'),
        dict(g, draw_hand=(5.6, 38.0), flask=(6.4, 41.4, 16.0), far_elbow='down', head_tilt=3.0),
        dict(g, draw_hand=(7.9, 46.8), flask=(8.4, 49.6, 40.0), far_elbow='down', head_tilt=8.0),
        dict(g, hip=(0.0, HIP + 0.8), draw_hand=(8.2, 48.0), flask=(8.6, 50.6, 74.0), far_elbow='down',
             head_tilt=17.0, lean=-2.0, cloak_sway=(0.0, 0.4)),
        dict(g, draw_hand=(6.6, 41.5), flask=(7.2, 44.6, 28.0), far_elbow='down', head_tilt=6.0),
        dict(g, draw_hand=(1.2, 11.5), flask=(1.4, 14.4, -8.0), far_elbow='down', head_tilt=1.0),
    ]


def victory_poses():
    return [
        dict(hip=(0.0, HIP + 0.3), lean=-4.0, head_tilt=10.0, grip=(11.0, 56.0), aim=78.0, pull=4.0,
             show_arrow=False, draw_hand=(5.0, 54.0), far_elbow='down', cloak_sway=(0.0, 0.4)),
        dict(hip=(0.0, HIP + 1.6), lean=-5.0, head_tilt=12.0, grip=(11.0, 58.0), aim=80.0, pull=4.0,
             show_arrow=False, draw_hand=(5.4, 56.0), far_elbow='down', cloak_sway=(0.2, -0.9),
             front_ankle=(4.8, 6.6), back_ankle=(-5.0, 6.4), front_pitch=14.0, back_pitch=14.0),
        dict(hip=(0.0, HIP + 0.8), lean=-4.0, head_tilt=11.0, grip=(11.2, 57.0), aim=79.0, pull=4.0,
             show_arrow=False, draw_hand=(4.8, 55.0), far_elbow='down', cloak_sway=(0.0, 0.5)),
        dict(hip=(0.0, HIP + 0.2), lean=-3.0, head_tilt=10.0, grip=(11.0, 55.8), aim=78.0, pull=4.0,
             show_arrow=False, draw_hand=(5.0, 53.6), far_elbow='down', cloak_sway=(0.0, 0.2)),
    ]



def showcase_poses():
    """Signature selection-screen loop: settle, draw the bow high, loose two arrows, lower."""
    idle = idle_poses()
    ab = ability_poses()
    return [
        idle[0], idle[1], idle[2], idle[3],
        ab[0], ab[1], ab[1], ab[2], ab[3],
        ab[4], ab[4], ab[5], ab[6], ab[7],
    ]


# ---------------------------------------------------------------------------
# Animation table
# ---------------------------------------------------------------------------

def block_poses():
    """Block (hold): braced low behind the bow held upright in front of the chest."""
    return [
        dict(hip=(0.0, HIP - 1.4), lean=5.0, front_ankle=(7.6, AH), back_ankle=(-7.8, AH),
             grip=(15.0, 35.2), aim=4.0, pull=3.6, draw_hand=(10.8, 33.4), show_arrow=False,
             far_elbow='down', head_tilt=7.0, cloak_wind=0.10, cloak_lift=-0.4, cloak_sway=(-0.4, 0.4)),
        dict(hip=(0.0, HIP - 0.9), lean=4.2, front_ankle=(7.6, AH), back_ankle=(-7.8, AH),
             grip=(15.1, 36.0), aim=4.5, pull=3.6, draw_hand=(10.9, 34.1), show_arrow=False,
             far_elbow='down', head_tilt=8.0, cloak_wind=0.14, cloak_lift=-0.2, cloak_sway=(-0.2, 0.2)),
    ]


def dash_poses():
    """Dash (Shift): a low, fast leap toward the cursor with the cloak streaming back."""
    return [
        # 0: coil
        dict(hip=(-1.0, 23.0), lean=16.0, front_ankle=(5.6, AH), back_ankle=(-6.8, AH),
             grip=(12.6, 28.0), aim=12.0, pull=4.0, show_arrow=False, draw_hand=(3.4, 11.0), far_elbow='down',
             head_tilt=4.0, cloak_wind=0.50, cloak_lift=-1.0, cloak_sway=(-0.4, 0.4)),
        # 1: push off
        dict(hip=(1.0, 29.4), lean=20.0, front_ankle=(10.6, AH + 0.8), front_pitch=20.0,
             back_ankle=(-9.8, 7.4), back_pitch=-32.0,
             grip=(13.2, 32.4), aim=8.0, pull=4.0, show_arrow=False, draw_hand=(1.2, 13.4), far_elbow='back',
             head_tilt=7.0, cloak_wind=0.75, cloak_lift=1.6, cloak_sway=(-1.0, 0.4)),
        # 2: leap (both feet off the floor, cloak streaming)
        dict(hip=(1.2, 30.2), lean=21.0, front_ankle=(11.2, 12.4), front_pitch=10.0,
             back_ankle=(-9.4, 9.0), back_pitch=-30.0,
             grip=(13.6, 33.2), aim=6.0, pull=4.0, show_arrow=False, draw_hand=(-0.6, 15.4), far_elbow='back',
             head_tilt=9.0, cloak_wind=0.90, cloak_lift=3.2, cloak_sway=(-1.6, 0.8)),
        # 3: land (feet come under, cloak settles)
        dict(hip=(0.4, 24.2), lean=14.0, front_ankle=(7.6, AH), back_ankle=(-7.4, AH),
             grip=(13.8, 29.6), aim=10.0, pull=4.0, show_arrow=False, draw_hand=(2.6, 10.6), far_elbow='down',
             head_tilt=4.0, cloak_wind=0.60, cloak_lift=1.2, cloak_sway=(-0.6, 0.3)),
    ]


# ---------------------------------------------------------------------------
# Aim-at-cursor poses: both arms hold the bow toward the cursor direction
# ---------------------------------------------------------------------------

# Right-facing aim samples, -90 deg (straight down) to +90 deg (straight up)
# in 15 deg steps. The mirrored left strip covers the other half circle, so
# the two strips together aim at all 360 deg in 24 directions.
AIM_ANGLES = tuple(-90 + 15 * i for i in range(13))
AIM_WORLD_DIRECTIONS = 24


def _clamp(v, lo, hi):
    return max(lo, min(hi, v))


def aimed_pose(base, theta, hold=14.4, pull=None, draw='string', aim_jitter=0.0,
               head_k=0.20, lean_k=0.08):
    """Re-aim one pose so both arms hold the bow toward angle theta.

    theta is in right-facing degrees: 0 = forward, +90 = straight up,
    -90 = straight down. The near arm reaches the grip along the aim line;
    the far arm holds the string ('string'), releases ('back') or rests.
    """
    p = dict(base)
    theta = float(theta)
    lean = float(p.get('lean', 0.0)) - lean_k * theta
    p['lean'] = lean
    hip = p.get('hip', (0.0, HIP))

    def B(fx, fy):
        return A.add(hip, A.rot((fx, fy), lean))

    sh = B(3.2, 16.6)
    u = A.pdir(theta)
    p['grip'] = (sh[0] + u[0] * hold, sh[1] + u[1] * hold)
    p['aim'] = theta + aim_jitter
    if pull is None:
        pull = base.get('pull', 4.0)
    p['pull'] = max(pull, 3.6) if draw == 'string' else pull
    p['head_tilt'] = _clamp(float(base.get('head_tilt', 0.0)) * 0.4 + _clamp(theta * head_k, -12.0, 18.0), -16.0, 26.0)
    p['look'] = _clamp(theta * 0.035, -2.2, 2.2)
    if draw == 'string':
        p['draw_hand'] = 'string'
        p['far_elbow'] = 'back'
    elif draw == 'back':
        p['draw_hand'] = (sh[0] - u[0] * 5.2, sh[1] - u[1] * 5.2 - 1.0)
        p['far_elbow'] = 'back'
    else:
        p['draw_hand'] = 'rest'
        p['far_elbow'] = 'down'
    return p


def aim_poses(name, theta):
    """Poses of animation `name` re-aimed along theta (right-facing degrees)."""
    if name == 'idle':
        return [aimed_pose(p, theta, hold=14.4) for p in idle_poses()]
    if name == 'run':
        return [aimed_pose(p, theta, hold=14.2, head_k=0.16, lean_k=0.05) for p in run_poses(8)]
    if name == 'jump':
        return [aimed_pose(p, theta, hold=14.2) for p in jump_poses()]
    if name == 'fall':
        return [aimed_pose(p, theta, hold=14.2) for p in fall_poses()]
    if name == 'land':
        return [aimed_pose(p, theta, hold=14.2) for p in land_poses()]
    if name == 'block':
        return [aimed_pose(p, theta, hold=14.2, pull=3.8, lean_k=0.05) for p in block_poses()]
    if name == 'dash':
        return [aimed_pose(p, theta, hold=14.0, lean_k=0.05, draw='string') for p in dash_poses()]
    if name == 'attack_primary':
        out = []
        for i, b in enumerate(attack_poses()):
            if i in (0, 1):
                out.append(aimed_pose(b, theta, hold=15.2, pull=b.get('pull', 10.0), draw='string'))
            elif i in (2, 3):
                out.append(aimed_pose(b, theta, hold=15.2, pull=4.0, draw='back'))
            else:
                out.append(aimed_pose(b, theta, hold=15.2, pull=4.0, draw='rest'))
        return out
    if name == 'ability_volley':
        out = []
        for i, b in enumerate(ability_poses()):
            draw = 'string' if bool(b.get('show_arrow', False)) else ('back' if i in (2, 3, 5) else 'rest')
            out.append(aimed_pose(b, theta, hold=14.6, pull=b.get('pull', 4.0), draw=draw))
        return out
    raise KeyError(name)


AIM_BASES = ('idle', 'run', 'jump', 'fall', 'land', 'block', 'dash', 'attack_primary', 'ability_volley')


def aim_table():
    """OrderedDict 'aim_<base>' -> dict(fps, loop, build, dirs, angles, base).

    Frames are ordered [loop frame][direction]: index = loop_frame * 13 + dir,
    dir 0 = -90 deg (straight down), dir 12 = +90 deg (straight up) in
    right-facing space. Left-facing strips are mirrored.
    """
    base_table = anim_table()
    out = OrderedDict()
    for base in AIM_BASES:
        spec = base_table[base]

        def build(b=base):
            per_dir = [aim_poses(b, th) for th in AIM_ANGLES]
            frames = []
            for i in range(len(per_dir[0])):
                for d in range(len(AIM_ANGLES)):
                    frames.append(A.build_upright(per_dir[d][i]).image())
            return frames

        out['aim_' + base] = dict(fps=spec['fps'], loop=spec['loop'], build=build,
                                  dirs=len(AIM_ANGLES), angles=AIM_ANGLES, base=base)
    return out


def anim_table():
    """OrderedDict name -> dict(fps, loop, build). build() -> list[Image]."""
    t = OrderedDict()

    def upright(poses):
        return lambda: [A.build_upright(p).image() for p in poses]

    t['idle'] = dict(fps=6, loop=True, build=upright(idle_poses()))
    t['run'] = dict(fps=13, loop=True, build=upright(run_poses(8)))
    # Jump and air frames hold and aim the bow forward (0 deg): they are the
    # aim_jump / aim_fall poses at dir 6, so no jump or air frame is un-aimed
    # (used by the preview, the sprite sheet and remote players in multiplayer;
    # the local Archer aims at the cursor with aim_jump / aim_fall).
    t['jump'] = dict(fps=12, loop=False, build=upright(aim_poses('jump', 0.0)))
    t['fall'] = dict(fps=10, loop=True, build=upright(aim_poses('fall', 0.0)))
    t['land'] = dict(fps=14, loop=False, build=upright(land_poses()))
    t['aim_up'] = dict(fps=6, loop=True, build=upright(aim_up_poses()))
    t['attack_primary'] = dict(fps=16, loop=False, build=upright(attack_poses()))
    t['attack_primary_up'] = dict(fps=16, loop=False, build=upright(attack_up_poses()))
    t['ability_volley'] = dict(fps=14, loop=False, build=upright(ability_poses()))
    t['hurt'] = dict(fps=12, loop=False, build=upright(hurt_poses()))
    t['knockdown'] = dict(fps=12, loop=False, build=upright(knockdown_poses()))
    t['downed'] = dict(fps=4, loop=True, build=lambda: [
        A.build_lying(0.0, 0.0, False).image(),
        A.build_lying(0.5, 0.6, False).image(),
        A.build_lying(1.0, 1.0, False).image(),
        A.build_lying(0.5, 0.4, False).image(),
    ])
    t['revive'] = dict(fps=10, loop=False, build=lambda: (
        [A.build_lying(0.0, 0.0, True).image()] + [A.build_upright(p).image() for p in revive_poses()]
        + [A.build_upright({}).image()]
    ))
    t['heal'] = dict(fps=8, loop=False, build=upright(heal_poses()))
    t['victory'] = dict(fps=8, loop=True, build=upright(victory_poses()))
    t['showcase'] = dict(fps=8, loop=True, build=upright(showcase_poses()))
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
        gy = y + (A.OY + 1) * zoom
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
        # bounding boxes + overflow check
        info = []
        for i, im in enumerate(frames):
            a = np.array(im)[:, :, 3]
            ys, xs = np.where(a > 0)
            info.append((i, int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())))
        print(name, len(frames), 'frames', size, 'bbox(x0,x1,y0,y1):', info)
