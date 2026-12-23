"""Realmbreakers — Bandit Brute animation definitions, frame export helpers and contact sheets.

Animation list (docs/ART_DIRECTION.md - regular enemies 5.2 + heavy_melee AI):
idle, walk, alert, attack_cleave (data attack "Crushing Cleave"), attack_slam (data attack "Ground Slam"),
hurt, die.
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
import bandit_brute_draw as T

AH = T.ANKLE_H
HIP = T.HIP_H

# default weapon carries
MAUL_IDLE = (16.0, 33.2, -56.0)
FAR_IDLE = (-4.6, 38.0)


def haft(maul, a):
    """Point on the maul haft at distance a from the grip (a < 0 = toward the pommel)."""
    u = T.pdir(maul[2])
    return (maul[0] + u[0] * a, maul[1] + u[1] * a)


def idle_poses():
    """Heavy breathing brute: maul head resting on the ground in front, off-hand loose, headband tails fluttering."""
    base = dict(hip=(0.0, 38.2), lean=4.0, head_tilt=-3.0, mouth=0,
                front_ankle=(11.2, AH), back_ankle=(-11.8, AH),
                maul=MAUL_IDLE, far_hand=FAR_IDLE)
    return [
        dict(base),
        dict(base, hip=(0.0, 38.8), lean=3.0, maul=(16.0, 33.8, -55.0), far_hand=(-4.8, 38.6), head_bob=(0.0, 0.5),
             head_tilt=-4.5, sash_sway=(0.5, -0.1), tails=(0.4, 0.3), far_shoulder_dy=0.4),
        dict(base, hip=(0.0, 39.3), lean=2.0, maul=(16.1, 34.3, -54.0), far_hand=(-5.0, 39.2), head_bob=(0.0, 0.9),
             head_tilt=-5.5, sash_sway=(0.9, -0.2), tails=(0.8, 0.5), far_shoulder_dy=0.8),
        dict(base, hip=(0.0, 38.8), lean=3.0, maul=(16.0, 33.8, -55.0), far_hand=(-4.8, 38.6), head_bob=(0.0, 0.4),
             head_tilt=-4.5, sash_sway=(0.4, 0.0), tails=(0.4, 0.2), far_shoulder_dy=0.3),
    ]


def foot_cycle(p, stride=8.2, lift=4.8):
    """Heavy trudge foot path. Returns ((f, h), pitch)."""
    p = p % 1.0
    if p < 0.5:
        t = p / 0.5
        f = stride - 2.0 * stride * t
        h = AH
        pitch = 14.0 * max(0.0, 1.0 - t / 0.3) - 26.0 * max(0.0, (t - 0.74) / 0.26)
        h = AH  # toe-down lift is compensated exactly in plant()
    else:
        t = (p - 0.5) / 0.5
        f = -stride + 2.0 * stride * (0.5 - 0.5 * math.cos(math.pi * t))
        h = AH + lift * math.sin(math.pi * t)
        pitch = 16.0 * math.sin(math.pi * t)
    return (f, h), pitch


def walk_poses(n=8):
    """Slow heavy trudge: body rocks and bobs, maul head dragged low at the side, off-hand swinging."""
    out = []
    for i in range(n):
        p = i / n
        (nf, nh), npitch = foot_cycle(p)
        (bf, bh), bpitch = foot_cycle(p + 0.5)
        bob = math.cos(4.0 * math.pi * (p - 0.08))
        hip_y = 37.8 - 1.9 * bob
        lean = 7.0 + 2.5 * math.sin(4.0 * math.pi * p)
        cyc = math.cos(2.0 * math.pi * p)
        syc = math.sin(2.0 * math.pi * p)
        out.append(dict(
            hip=(0.4, hip_y),
            lean=lean,
            front_ankle=(nf, nh), front_pitch=npitch,
            back_ankle=(bf, bh), back_pitch=bpitch,
            maul=(16.0 + 1.0 * cyc, 33.4 + 0.8 * math.sin(4.0 * math.pi * p), -57.0 + 5.0 * syc),
            far_hand=(-4.2 + 3.4 * cyc, 38.6 + 1.2 * math.sin(4.0 * math.pi * p)),
            far_elbow='down', near_elbow='down',
            mouth=0,
            sash_sway=(-1.4 - 0.6 * math.sin(4.0 * math.pi * p), 0.4),
            tails=(1.0 + 0.5 * syc, 0.9 - 0.4 * cyc),
            head_bob=(0.0, 0.4 * math.sin(4.0 * math.pi * p)),
            head_tilt=-3.0 + 2.0 * math.sin(4.0 * math.pi * p),
        ))
    return out


def alert_poses():
    """Notices a hero: hunches, straightens up, hoists the maul and roars."""
    return [
        # 0: hunched, half turned, maul low
        dict(hip=(0.8, 37.0), lean=12.0, head_tilt=-8.0, mouth=0,
             front_ankle=(11.4, AH), back_ankle=(-12.0, AH),
             maul=(14.0, 34.2, -64.0), far_hand=(-3.0, 38.0),
             sash_sway=(-0.6, 0.2), tails=(-0.3, 0.3)),
        # 1: straightens, maul coming up
        dict(hip=(0.4, 39.0), lean=2.0, head_tilt=2.0, mouth=0,
             front_ankle=(11.2, AH), back_ankle=(-11.8, AH),
             maul=(14.6, 41.0, 10.0), far_hand=(-4.0, 41.0),
             sash_sway=(0.4, -0.3), tails=(0.8, 0.6)),
        # 2: maul hoisted, head back, roar
        dict(hip=(0.2, 39.4), lean=-5.0, head_tilt=6.0, mouth=1,
             front_ankle=(11.2, AH), back_ankle=(-11.8, AH),
             maul=(13.6, 46.0, 62.0), far_hand=(-7.6, 46.6),
             sash_sway=(0.6, -0.4), tails=(1.2, 0.9)),
        # 3: settles into the fight, growling, maul up at the ready
        dict(hip=(0.2, 38.6), lean=3.0, head_tilt=0.0, mouth=1,
             front_ankle=(11.4, AH), back_ankle=(-12.0, AH),
             maul=(14.6, 42.0, 26.0), far_hand=(-5.6, 41.4),
             sash_sway=(0.2, -0.2), tails=(0.6, 0.3)),
    ]


def attack_cleave_poses():
    """Crushing Cleave: 12 frames at 10 fps (1.20 s total).
    Frames 1-6: hoist the maul over the far shoulder and coil back (0.50 s telegraph; data 0.55 s).
    Frames 7-8: overhead cut across the front with a wide dusty smear (0.20 s; data 0.22 s active).
    Frames 9-12: follow-through low, haul the maul up, recover (0.40 s; data 0.50 s recovery)."""
    m = [
        (15.6, 41.2, 30.0),    # 0 ready, two-handed
        (14.6, 47.0, 68.0),    # 1 lifting
        (2.6, 58.0, 128.0),    # 2 over the far shoulder
        (2.4, 59.4, 136.0),    # 3 coiled
        (2.0, 60.2, 139.0),    # 4 coiled, held
        (1.6, 60.8, 142.0),    # 5 last coil
        (15.0, 56.0, 72.0),    # 6 cut begins
        (21.0, 38.0, -18.0),   # 7 cut through
        (19.6, 29.2, -42.0),   # 8 follow-through, maul hits the ground
        (19.0, 30.4, -40.0),   # 9 hold low
        (16.6, 35.4, -56.0),   # 10 hauling up
        (15.8, 33.8, -56.0),   # 11 recover
    ]
    sfx = {
        8: dict(dust=[(32.0, 2.6, 4.2), (38.0, 2.0, 2.8), (26.0, 1.8, 2.4)],
                cracks=[((31, 1.2), (38, 0.7), 0.6), ((29, 1.2), (23, 0.9), 0.5)]),
        9: dict(dust=[(34.0, 2.8, 3.2), (39.0, 2.2, 2.2)], cracks=[((31, 1.2), (38, 0.7), 0.6), ((29, 1.2), (23, 0.9), 0.5)]),
        10: dict(dust=[(35.0, 3.6, 2.2)]),
    }
    swing = {
        6: dict(pivot=(8.0, 50.0), r_out=48.0, a0=130.0, a1=64.0, band=15.0, tones=3),
        7: dict(pivot=(8.0, 50.0), r_out=50.0, a0=70.0, a1=-18.0, band=16.0, tones=3),
    }
    return [
        # 0: ready, both hands on the haft
        dict(hip=(0.0, 38.2), lean=3.0, head_tilt=1.0, mouth=0, front_ankle=(11.4, AH), back_ankle=(-11.8, AH),
             maul=m[0], far_front=True, far_hand=haft(m[0], -6.4), far_elbow='down'),
        # 1: lifting
        dict(hip=(-0.6, 38.4), lean=-2.0, head_tilt=2.0, mouth=0, front_ankle=(11.4, AH), back_ankle=(-11.8, AH),
             maul=m[1], far_front=True, far_hand=haft(m[1], -6.6), far_elbow='down', tails=(0.4, 0.3)),
        # 2: over the far shoulder
        dict(hip=(-1.8, 38.2), lean=-8.0, head_tilt=4.0, mouth=1, front_ankle=(11.2, AH), front_pitch=6.0, back_ankle=(-12.0, AH),
             maul=m[2], far_front=True, far_hand=haft(m[2], -6.8), far_elbow='up', sash_sway=(-0.8, 0.4), tails=(-0.4, 0.4)),
        # 3: coiled, weight on the back leg (telegraph)
        dict(hip=(-2.8, 37.8), lean=-13.0, head_tilt=6.0, mouth=1, front_ankle=(10.6, AH), front_pitch=10.0, back_ankle=(-12.4, AH),
             maul=m[3], far_front=True, far_hand=haft(m[3], -7.0), far_elbow='up', sash_sway=(-1.0, 0.5), tails=(-0.8, 0.5)),
        # 4: held, shaking with strain
        dict(hip=(-3.0, 38.0), lean=-14.0, head_tilt=6.0, mouth=1, front_ankle=(10.6, AH), front_pitch=10.0, back_ankle=(-12.4, AH),
             maul=m[4], far_front=True, far_hand=haft(m[4], -7.2), far_elbow='up', sash_sway=(-1.1, 0.5), tails=(-1.0, 0.6)),
        # 5: last coil
        dict(hip=(-3.2, 37.8), lean=-15.0, head_tilt=6.0, mouth=1, front_ankle=(10.6, AH), front_pitch=10.0, back_ankle=(-12.6, AH),
             maul=m[5], far_front=True, far_hand=haft(m[5], -7.2), far_elbow='up', sash_sway=(-1.0, 0.4), tails=(-0.9, 0.5)),
        # 6: THE CUT begins
        dict(hip=(0.8, 37.4), lean=6.0, head_tilt=0.0, mouth=1, front_ankle=(11.6, AH), back_ankle=(-11.6, AH),
             maul=m[6], far_front=True, far_hand=haft(m[6], -7.0), far_elbow='down', swing=swing[6],
             sash_sway=(0.4, -0.2), tails=(0.4, 0.3)),
        # 7: cut through
        dict(hip=(2.8, 35.8), lean=20.0, head_tilt=-4.0, mouth=1, front_ankle=(12.4, AH), front_pitch=6.0, back_ankle=(-11.0, AH), back_pitch=-10.0,
             maul=m[7], far_front=True, far_hand=haft(m[7], -7.0), far_elbow='down', swing=swing[7],
             sash_sway=(0.8, -0.3), tails=(0.6, 0.4)),
        # 8: follow-through low, maul strikes the ground
        dict(hip=(3.2, 34.6), lean=27.0, head_tilt=-6.0, mouth=1, front_ankle=(12.4, AH), back_ankle=(-10.6, AH),
             maul=m[8], far_front=True, far_hand=haft(m[8], -7.0), far_elbow='down',
             sash_sway=(0.9, -0.3), tails=(0.5, 0.4), **sfx[8]),
        # 9: hold low
        dict(hip=(2.8, 35.2), lean=23.0, head_tilt=-4.0, mouth=0, front_ankle=(12.4, AH), back_ankle=(-10.8, AH),
             maul=m[9], far_front=True, far_hand=haft(m[9], -7.0), far_elbow='down',
             sash_sway=(0.5, -0.2), tails=(0.3, 0.3), **sfx[9]),
        # 10: hauling the maul up
        dict(hip=(2.0, 36.6), lean=14.0, head_tilt=-2.0, mouth=0, front_ankle=(12.0, AH), back_ankle=(-11.2, AH),
             maul=m[10], far_front=True, far_hand=haft(m[10], -6.8), far_elbow='down',
             sash_sway=(0.2, -0.1), tails=(0.2, 0.2), **sfx[10]),
        # 11: back to the carry
        dict(hip=(0.6, 37.8), lean=6.0, head_tilt=-1.0, mouth=0, front_ankle=(11.4, AH), back_ankle=(-11.8, AH),
             maul=m[11], far_hand=FAR_IDLE, far_front=False,
             sash_sway=(0.0, 0.0), tails=(0.0, 0.0)),
    ]


def attack_slam_poses():
    """Ground Slam: 13 frames at 8 fps (1.625 s total).
    Frames 1-6: hoist the maul straight overhead with both hands, lean back and bellow (0.75 s telegraph; data 0.80 s).
    Frames 7-8: slam the maul head down onto the ground in front (0.25 s; data 0.20 s active).
    Frames 9-13: hold hunched over the impact, dust ring blows out, haul the maul up, recover (0.625 s; data 0.65 s)."""
    m = [
        (15.6, 41.2, 30.0),    # 0 ready, two-handed
        (14.4, 48.6, 64.0),    # 1 lifting
        (11.6, 56.6, 80.0),    # 2 rising overhead
        (10.6, 61.6, 86.0),    # 3 overhead
        (9.2, 63.4, 82.0),     # 4 leaning back, maul high (telegraph peak)
        (8.8, 64.0, 80.0),     # 5 held
        (8.4, 64.6, 79.0),     # 6 last coil
        (18.6, 46.0, 10.0),    # 7 slamming down
        (17.4, 32.4, -66.0),   # 8 IMPACT, maul head on the ground
        (17.4, 32.8, -66.0),   # 9 impact hold
        (17.0, 37.4, -70.0),   # 10 hauling the maul back
        (16.0, 36.8, -68.0),   # 11 straightening
        (16.0, 33.4, -56.0),   # 12 recover
    ]
    cracks = [((2, 1.4), (16, 0.8), 0.7), ((0, 1.4), (-18, 0.8), 0.7), ((30, 1.2), (40, 0.7), 0.6),
              ((-4, 1.4), (-30, 0.9), 0.6), ((24, 1.2), (35, 0.8), 0.5)]
    ring_wide = [(-2.0, 3.8, 5.0), (-4.5, 6.2, 2.4), (-19.0, 3.4, 4.2), (-21.5, 5.4, 2.0), (16.0, 3.6, 4.6),
                 (18.5, 6.0, 2.4), (-32.0, 2.9, 3.2), (31.0, 3.0, 3.6), (33.0, 5.2, 1.8), (43.0, 2.6, 2.4)]
    ring_mid = [(-22.0, 4.8, 3.0), (-36.0, 3.8, 2.2), (18.0, 5.0, 3.2), (20.5, 7.0, 1.8), (32.0, 4.4, 2.4), (44.0, 3.6, 1.8)]
    return [
        # 0: ready, both hands on the haft
        dict(hip=(0.0, 38.2), lean=3.0, head_tilt=1.0, mouth=0, front_ankle=(11.4, AH), back_ankle=(-11.8, AH),
             maul=m[0], far_front=True, far_hand=haft(m[0], -6.4), far_elbow='down'),
        # 1: lifting
        dict(hip=(-0.6, 38.6), lean=-2.0, head_tilt=2.0, mouth=0, front_ankle=(11.4, AH), back_ankle=(-11.8, AH),
             maul=m[1], far_front=True, far_hand=haft(m[1], -6.6), far_elbow='down', tails=(0.4, 0.3)),
        # 2: rising overhead
        dict(hip=(-1.4, 39.2), lean=-7.0, head_tilt=4.0, mouth=1, front_ankle=(11.2, AH), front_pitch=4.0, back_ankle=(-12.0, AH),
             maul=m[2], far_front=True, far_hand=haft(m[2], -6.8), far_elbow='down', sash_sway=(-0.6, 0.3), tails=(0.2, 0.3)),
        # 3: maul straight overhead
        dict(hip=(-2.0, 39.6), lean=-10.0, head_tilt=6.0, mouth=1, front_ankle=(11.0, AH), front_pitch=6.0, back_ankle=(-12.0, AH),
             maul=m[3], far_front=True, far_hand=haft(m[3], -6.8), far_elbow='down', sash_sway=(-0.7, 0.4), tails=(0.0, 0.3)),
        # 4: leans back, bellows (telegraph peak)
        dict(hip=(-3.0, 39.0), lean=-16.0, head_tilt=10.0, mouth=1, front_ankle=(10.8, AH), front_pitch=8.0, back_ankle=(-12.2, AH),
             maul=m[4], far_front=True, far_hand=haft(m[4], -6.8), far_elbow='down', sash_sway=(-0.8, 0.4), tails=(-0.8, 0.5)),
        # 5: held, shaking
        dict(hip=(-3.4, 38.8), lean=-18.0, head_tilt=10.0, mouth=1, front_ankle=(10.8, AH), front_pitch=8.0, back_ankle=(-12.4, AH),
             maul=m[5], far_front=True, far_hand=haft(m[5], -7.0), far_elbow='down', sash_sway=(-0.9, 0.4), tails=(-1.0, 0.6)),
        # 6: last coil
        dict(hip=(-3.6, 38.6), lean=-19.0, head_tilt=10.0, mouth=1, front_ankle=(10.8, AH), front_pitch=8.0, back_ankle=(-12.6, AH),
             maul=m[6], far_front=True, far_hand=haft(m[6], -7.0), far_elbow='down', sash_sway=(-0.9, 0.3), tails=(-0.9, 0.5)),
        # 7: slamming down
        dict(hip=(1.4, 36.4), lean=14.0, head_tilt=-4.0, mouth=1, front_ankle=(11.8, AH), back_ankle=(-11.4, AH),
             maul=m[7], far_front=True, far_hand=haft(m[7], -7.0), far_elbow='down',
             swing=dict(pivot=(8.0, 50.0), r_out=46.0, a0=84.0, a1=24.0, band=17.0, tones=3),
             sash_sway=(0.6, -0.3), tails=(0.6, 0.4)),
        # 8: IMPACT - maul head smashes the ground, dust ring and cracks
        dict(hip=(3.4, 33.6), lean=32.0, head_tilt=-8.0, mouth=1, front_ankle=(12.6, AH), back_ankle=(-10.8, AH),
             maul=m[8], far_front=True, far_hand=haft(m[8], -7.0), far_elbow='down',
             dust=[(2.0, 3.4, 5.8), (-1.5, 5.8, 2.8), (-15.0, 3.0, 5.0), (-17.5, 5.2, 2.4), (16.0, 3.2, 5.4),
                   (18.5, 5.6, 2.8), (-29.0, 2.6, 4.0), (-31.0, 4.4, 2.0), (30.0, 2.8, 4.4), (32.0, 4.8, 2.2),
                   (42.0, 2.2, 3.0), (-39.0, 2.2, 2.8), (49.0, 2.0, 2.2)],
             cracks=cracks, sash_sway=(1.0, -0.4), tails=(0.8, 0.5)),
        # 9: impact hold, dust ring blows outward
        dict(hip=(3.4, 33.8), lean=30.0, head_tilt=-6.0, mouth=0, front_ankle=(12.6, AH), back_ankle=(-10.8, AH),
             maul=m[9], far_front=True, far_hand=haft(m[9], -7.0), far_elbow='down',
             dust=ring_wide, cracks=cracks, sash_sway=(0.6, -0.2), tails=(0.4, 0.3)),
        # 10: hauling the maul back, dust rising
        dict(hip=(2.6, 35.6), lean=22.0, head_tilt=-4.0, mouth=0, front_ankle=(12.4, AH), back_ankle=(-11.0, AH),
             maul=m[10], far_front=True, far_hand=haft(m[10], -7.0), far_elbow='down',
             dust=ring_mid, cracks=cracks, sash_sway=(0.3, -0.1), tails=(0.2, 0.2)),
        # 11: straightening, last dust drifting up
        dict(hip=(1.4, 37.4), lean=12.0, head_tilt=-2.0, mouth=0, front_ankle=(12.0, AH), back_ankle=(-11.4, AH),
             maul=m[11], far_front=True, far_hand=haft(m[11], -6.8), far_elbow='down',
             dust=[(-24.0, 6.0, 2.0), (21.0, 6.2, 2.2)], cracks=cracks),
        # 12: back to the carry
        dict(hip=(0.4, 38.2), lean=5.0, head_tilt=-1.0, mouth=0, front_ankle=(11.4, AH), back_ankle=(-11.8, AH),
             maul=m[12], far_hand=FAR_IDLE, far_front=False,
             sash_sway=(0.0, 0.0), tails=(0.0, 0.0)),
    ]


def hurt_poses():
    """Heavy flinch: the brute barely rocks back, maul wobbles, grunt."""
    return [
        dict(hip=(-1.2, 37.8), lean=-4.0, head_tilt=-6.0, mouth=1,
             front_ankle=(11.6, AH), back_ankle=(-12.0, AH),
             maul=(14.4, 35.8, -62.0), far_hand=(-3.0, 40.0),
             sash_sway=(-0.8, 0.4), tails=(-0.6, 0.4)),
        dict(hip=(-2.2, 37.2), lean=-8.0, head_tilt=-10.0, mouth=1,
             front_ankle=(12.0, AH), back_ankle=(-12.4, AH),
             maul=(13.6, 36.6, -56.0), far_hand=(-2.0, 42.0),
             sash_sway=(-1.0, 0.7), tails=(-0.8, 0.6)),
        dict(hip=(-0.8, 38.0), lean=-2.0, head_tilt=-3.0, mouth=0,
             front_ankle=(11.6, AH), back_ankle=(-12.0, AH),
             maul=(14.6, 35.4, -64.0), far_hand=(-4.0, 38.6),
             sash_sway=(-0.3, 0.2), tails=(-0.2, 0.2)),
    ]


def die_poses():
    """Hit, stagger, knees crash to the ground, pitches forward flat, maul falls beside him, dust. 10 frames at 10 fps."""
    upright = [
        # 0: hit hard, rocks back
        dict(hip=(-2.0, 37.6), lean=-8.0, head_tilt=-8.0, mouth=1,
             front_ankle=(11.6, AH), back_ankle=(-12.2, AH),
             maul=(14.0, 36.2, -56.0), far_hand=(-3.0, 40.4),
             sash_sway=(-0.8, 0.5), tails=(-0.6, 0.5)),
        # 1: staggers
        dict(hip=(-3.0, 36.6), lean=-12.0, head_tilt=-12.0, mouth=1,
             front_ankle=(11.8, AH), back_ankle=(-12.8, AH),
             maul=(13.4, 37.4, -50.0), far_hand=(-2.2, 42.0),
             sash_sway=(-0.9, 0.7), tails=(-0.8, 0.6)),
        # 2: both knees crash onto the ground
        dict(hip=(-1.4, 26.2), lean=10.0, head_tilt=4.0, mouth=1,
             front_knee=(9.6, 9.0), front_ankle=(2.4, 7.6), front_pitch=170.0,
             back_knee=(-10.6, 9.0), back_ankle=(-18.4, 7.6), back_pitch=175.0,
             maul=(12.6, 27.4, -18.0), far_hand=(9.6, 28.0),
             sash_sway=(0.0, 0.3), tails=(0.2, 0.4),
             cracks=[((10, 1.2), (16, 0.7), 0.5), ((-12, 1.2), (-18, 0.8), 0.5)]),
        # 3: pitching forward, off-hand reaches out to break the fall
        dict(hip=(-1.0, 23.2), lean=30.0, head_tilt=16.0, mouth=1,
             front_knee=(9.0, 8.4), front_ankle=(1.8, 7.4), front_pitch=170.0,
             back_knee=(-10.6, 8.4), back_ankle=(-18.6, 7.4), back_pitch=175.0,
             maul=(12.2, 24.6, -26.0), far_hand=(16.0, 13.0), far_front=True, far_elbow='down',
             sash_sway=(0.4, 0.2), tails=(0.4, 0.4)),
        # 4: falling flat
        dict(hip=(-3.4, 19.4), lean=62.0, head_tilt=44.0, mouth=1,
             front_knee=(7.6, 8.2), front_ankle=(1.0, 7.2), front_pitch=160.0,
             back_knee=(-11.0, 8.2), back_ankle=(-19.2, 7.2), back_pitch=165.0,
             maul=(11.4, 19.6, -20.0), far_hand=(25.0, 8.0), far_front=True, far_elbow='down',
             sash_sway=(0.6, 0.2), tails=(0.6, 0.4)),
    ]
    cracks = [((4, 1.2), (20, 0.7), 0.6), ((-6, 1.2), (-24, 0.8), 0.6), ((24, 1.2), (36, 0.8), 0.5)]
    lying = [
        # 5: impact - belly slams the ground, slight bounce, dust bursts out
        T.build_lying(lift=1.2, arm='fwd', mouth=1, maul=(17.0, 11.2, 3.0), cracks=cracks,
                      dust=[(-46.0, 3.2, 4.6), (-49.5, 5.6, 2.2), (-6.0, 2.8, 6.4), (-8.0, 5.4, 3.0), (16.0, 2.8, 6.0), (18.5, 5.4, 3.0), (47.0, 2.6, 3.6), (49.5, 4.6, 2.0)]).image(),
        # 6: settles flat, dust spreads
        T.build_lying(lift=0.3, arm='fwd', mouth=1, maul=(16.0, 10.0, 2.0), cracks=cracks,
                      dust=[(-48.0, 3.8, 3.4), (-8.0, 4.4, 5.0), (20.0, 4.4, 4.8), (50.0, 3.6, 2.8)]).image(),
        # 7: dust thins, head turns down
        T.build_lying(lift=0.0, arm='fwd', mouth=0, maul=(15.4, 9.5, 1.5), cracks=cracks,
                      dust=[(-50.0, 4.8, 2.2), (51.0, 4.4, 1.8)]).image(),
        # 8: near arm slides back along the body, last dust
        T.build_lying(lift=0.0, arm='side', mouth=0, maul=(15.2, 9.3, 1.2), cracks=cracks,
                      dust=[(-51.0, 5.2, 1.6)]).image(),
        # 9: final rest
        T.build_lying(lift=0.0, arm='side', mouth=0, maul=(15.2, 9.3, 1.2), breath=-0.3).image(),
    ]
    return [T.build_upright(p).image() for p in plant(upright)] + lying


# ---------------------------------------------------------------------------
# Animation table
# ---------------------------------------------------------------------------

def _sole_low(pitch):
    """Lowest point of the boot sole below the ankle, for a boot pitched by `pitch` degrees."""
    p = math.radians(pitch)
    hf, hh, hr = (-5.8, -5.9, 1.8)
    tf, th, tr = (10.6, -6.0, 1.6)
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
    t['walk'] = dict(fps=8, loop=True, build=upright(walk_poses(8)))
    t['alert'] = dict(fps=10, loop=False, build=upright(alert_poses()))
    t['attack_cleave'] = dict(fps=10, loop=False, build=upright(attack_cleave_poses()))
    t['attack_slam'] = dict(fps=8, loop=False, build=upright(attack_slam_poses()))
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
