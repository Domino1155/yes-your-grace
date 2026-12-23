"""Rusk, the Bandit Captain - animation pose tables (14 animations)."""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import rusk_draw as D


def _p(**kw):
    return kw


# ---------------------------------------------------------------------------
# idle: heavy breathing, cleaver resting up-forward in both hands.
# ---------------------------------------------------------------------------

def idle_poses():
    out = []
    for i, (bob, lean, ang, mouth) in enumerate(((0.0, 6.0, 40.0, 0), (1.6, 4.5, 43.0, 0), (2.4, 5.0, 41.0, 0), (1.0, 7.0, 38.0, 0))):
        out.append(_p(hip=(0.0, 46.0 + bob * 0.3), lean=lean, head=6.0 - bob, mouth=mouth,
                      grip=(25.0 + bob * 0.4, 61.0 + bob), angle=ang, flaps=0.15 * math.sin(i * 1.5)))
    return out


# ---------------------------------------------------------------------------
# walk: heavy stomping stride, cleaver carried low-forward.
# ---------------------------------------------------------------------------

def _foot_cycle(t, stride=13.0, lift=7.0):
    """Returns (near_f, near_h, near_pitch, far_f, far_h, far_pitch) for phase t in 0..1."""
    def one(ph):
        a = 2 * math.pi * ph
        f = stride * math.cos(a)
        h = 6.0 + max(0.0, lift * math.sin(a))
        pitch = -14.0 * max(0.0, math.sin(a)) + 8.0 * max(0.0, -math.sin(a))
        return f, h, pitch
    nf, nh, np_ = one(t)
    ff, fh, fp = one(t + 0.5)
    return nf, nh, np_, ff, fh, fp


def walk_poses(n=6):
    out = []
    for i in range(n):
        t = i / float(n)
        nf, nh, np_, ff, fh, fp = _foot_cycle(t)
        bob = 1.8 * abs(math.sin(2 * math.pi * t))
        out.append(_p(hip=(2.0, 45.0 - bob), lean=9.0 + 1.5 * math.sin(2 * math.pi * t), head=7.0, mouth=0,
                      foot_near=(6.0 + nf, nh, np_), foot_far=(-2.0 + ff, fh, fp),
                      grip=(27.0, 55.0 + bob * 0.6), angle=22.0 + 5.0 * math.sin(2 * math.pi * t),
                      flaps=0.55 * math.sin(2 * math.pi * t + 0.6)))
    return out


# ---------------------------------------------------------------------------
# attack_cleave: the heavy melee swing (Cleaver Smash).
# ---------------------------------------------------------------------------

def attack_cleave_poses():
    base = dict(foot_near=(13.0, 6.0, 0.0), foot_far=(-12.0, 6.0, 0.0))
    return [
        _p(**base, hip=(-2.0, 46.0), lean=-6.0, head=-4.0, mouth=0, grip=(6.0, 86.0), angle=142.0, flaps=-0.3),
        _p(**base, hip=(-4.0, 45.0), lean=-13.0, head=-8.0, mouth=1, grip=(-4.0, 94.0), angle=166.0, flaps=-0.6),
        _p(**base, hip=(0.0, 46.0), lean=6.0, head=2.0, mouth=2, grip=(16.0, 88.0), angle=112.0,
           slash=((112.0, 20.0, 72.0, 118.0, 0.6),), flaps=0.2),
        _p(**base, hip=(5.0, 44.0), lean=21.0, head=8.0, mouth=2, grip=(33.0, 58.0), angle=18.0,
           slash=((104.0, -44.0, 66.0, 122.0, 1.0),), crim=0.5, flaps=0.9,
           dust=((44.0, 8.0, 4.0),)),
        _p(**base, hip=(6.0, 43.0), lean=27.0, head=12.0, mouth=1, grip=(35.0, 38.0), angle=-32.0,
           slash=((40.0, -66.0, 70.0, 120.0, 0.55),), crim=0.8, flaps=1.0,
           dust=((48.0, 10.0, 5.0), (36.0, 6.0, 3.0))),
        _p(**base, hip=(3.0, 45.0), lean=13.0, head=8.0, mouth=0, grip=(29.0, 52.0), angle=8.0, crim=0.3, flaps=0.3),
    ]


# ---------------------------------------------------------------------------
# attack_slam: Ground Slam (two-handed overhead smash into the ground).
# ---------------------------------------------------------------------------

def _slam_cracks():
    return [
        [(8.0, 2.0), (18.0, 0.6), (28.0, 1.6), (40.0, 0.4)],
        [(10.0, 2.0), (2.0, 0.6), (-10.0, 1.4), (-24.0, 0.4)],
        [(14.0, 1.4), (22.0, 0.2), (34.0, 0.8)],
    ]


def attack_slam_poses():
    base = dict(foot_near=(12.0, 6.0, 0.0), foot_far=(-12.0, 6.0, 0.0))
    return [
        _p(**base, hip=(-1.0, 46.0), lean=-5.0, head=-4.0, mouth=0, grip=(10.0, 88.0), angle=120.0, flaps=-0.2),
        _p(**base, hip=(-1.0, 46.0), lean=-9.0, head=-6.0, mouth=1, grip=(5.0, 104.0), angle=96.0, flaps=-0.4),
        _p(**base, hip=(0.0, 47.0), lean=-12.0, head=-8.0, mouth=2, grip=(8.0, 108.0), angle=88.0, flaps=-0.7),
        _p(**base, hip=(3.0, 45.0), lean=14.0, head=4.0, mouth=2, grip=(27.0, 80.0), angle=42.0,
           slash=((96.0, 30.0, 64.0, 118.0, 0.7),), flaps=0.4),
        _p(**base, hip=(4.0, 38.0), lean=31.0, head=14.0, mouth=2, grip=(32.0, 20.0), angle=-44.0,
           cracks=_slam_cracks(), dust=((44.0, 15.0, 6.0), (10.0, 12.0, 5.0), (62.0, 9.0, 3.0)), flaps=1.0),
        _p(**base, hip=(4.0, 38.0), lean=30.0, head=12.0, mouth=1, grip=(32.0, 20.0), angle=-44.0,
           cracks=_slam_cracks(), dust=((48.0, 18.0, 9.0), (6.0, 15.0, 8.0), (66.0, 12.0, 5.0), (-6.0, 8.0, 4.0)), flaps=0.8),
        _p(**base, hip=(3.0, 43.0), lean=15.0, head=8.0, mouth=0, grip=(29.0, 44.0), angle=0.0,
           cracks=_slam_cracks(), dust=((50.0, 9.0, 10.0), (2.0, 8.0, 9.0)), flaps=0.4),
    ]


# ---------------------------------------------------------------------------
# attack_charge: shoulder-first charging run (loops while the charge lasts).
# ---------------------------------------------------------------------------

def attack_charge_poses():
    out = []
    strides = ((20.0, 8.0, 6.0, 6.0), (8.0, 6.0, 22.0, 10.0), (20.0, 8.0, 6.0, 6.0), (8.0, 6.0, 22.0, 10.0))
    leans = (30.0, 28.0, 31.0, 28.0)
    for i in range(4):
        nf, nh, ff, fh = strides[i]
        out.append(_p(hip=(3.0, 43.0 - (1.5 if i % 2 else 0.0)), lean=leans[i], head=2.0,
                      mouth=1 if i % 2 == 0 else 2, eye=1.0,
                      foot_near=(nf - 4.0, nh, -10.0 if i % 2 else 12.0), foot_far=(ff - 6.0, fh, 12.0 if i % 2 else -10.0),
                      grip=(30.0, 46.0 + (2.0 if i % 2 else 0.0)), angle=-14.0 + (8.0 if i % 2 else 0.0),
                      flaps=-0.9 - 0.1 * (i % 2), crim=0.4,
                      dust=((-16.0, 9.0, 4.0), (-26.0, 6.0, 2.0)) if i % 2 == 0 else ((-18.0, 7.0, 3.0),)))
    return out


# ---------------------------------------------------------------------------
# attack_throw: Blazing Flask - grab the flask, wind up, throw.
# ---------------------------------------------------------------------------

def attack_throw_poses():
    base = dict(foot_near=(12.0, 6.0, 0.0), foot_far=(-11.0, 6.0, 0.0))
    return [
        _p(**base, hip=(0.0, 45.0), lean=12.0, head=10.0, mouth=0, flask=True, flask_hand=(20.0, 50.0),
           hand_far=(20.0, 50.0), grip=(24.0, 40.0), angle=-26.0, flaps=0.1),
        _p(**base, hip=(-2.0, 46.0), lean=-8.0, head=-4.0, mouth=1, flask=True, flask_hand=(-16.0, 86.0),
           hand_far=(-16.0, 86.0), grip=(20.0, 44.0), angle=-40.0, flaps=-0.5),
        _p(**base, hip=(3.0, 45.0), lean=16.0, head=6.0, mouth=2, flask=False, hand_far=(30.0, 90.0),
           grip=(22.0, 42.0), angle=-36.0, flaps=0.7, eye=1.0),
        _p(**base, hip=(4.0, 44.0), lean=20.0, head=10.0, mouth=1, flask=False, hand_far=(26.0, 62.0),
           grip=(24.0, 42.0), angle=-30.0, flaps=0.9),
        _p(**base, hip=(2.0, 45.0), lean=10.0, head=8.0, mouth=0, flask=False, grip=(25.0, 54.0), angle=8.0, flaps=0.3),
    ]


# ---------------------------------------------------------------------------
# attack_rage: Berserker Rage - crouch, roar, fiery aura.
# ---------------------------------------------------------------------------

def attack_rage_poses():
    base = dict(foot_near=(14.0, 6.0, 0.0), foot_far=(-13.0, 6.0, 0.0))
    return [
        _p(**base, hip=(0.0, 41.0), lean=19.0, head=14.0, mouth=1, aura=0.15, grip=(24.0, 40.0), angle=-48.0,
           hand_far=(-16.0, 42.0), flaps=0.2),
        _p(**base, hip=(0.0, 44.0), lean=6.0, head=-6.0, mouth=2, aura=0.45, grip=(24.0, 42.0), angle=-20.0,
           hand_far=(-22.0, 70.0), flaps=-0.3, eye=1.0),
        _p(**base, hip=(0.0, 47.0), lean=-8.0, head=-16.0, mouth=2, aura=0.85, grip=(24.0, 46.0), angle=16.0,
           hand_far=(-25.0, 86.0), flaps=-0.7, eye=1.0, glow=True, glow_blade=0.5),
        _p(**base, hip=(0.0, 48.0), lean=-10.0, head=-18.0, mouth=2, aura=1.0, grip=(24.0, 48.0), angle=24.0,
           hand_far=(-26.0, 90.0), flaps=-0.85, eye=1.0, glow=True, glow_blade=1.0),
        _p(**base, hip=(0.0, 46.0), lean=-6.0, head=-12.0, mouth=2, aura=0.8, grip=(24.0, 46.0), angle=20.0,
           hand_far=(-24.0, 82.0), flaps=0.5, eye=1.0, glow=True, glow_blade=0.8),
        _p(**base, hip=(0.0, 45.0), lean=8.0, head=6.0, mouth=1, aura=0.3, grip=(25.0, 56.0), angle=30.0,
           hand_far=(-12.0, 56.0), flaps=0.3, eye=0.5),
    ]


# ---------------------------------------------------------------------------
# attack_whirl: Whirlwind Cleave - a spinning sweep around Rusk.
# ---------------------------------------------------------------------------

def attack_whirl_poses():
    base = dict(foot_near=(13.0, 6.0, 0.0), foot_far=(-12.0, 6.0, 0.0))
    return [
        _p(**base, hip=(-2.0, 46.0), lean=-10.0, head=-4.0, mouth=1, grip=(-6.0, 72.0), angle=172.0, flaps=0.6),
        _p(**base, hip=(2.0, 46.0), lean=14.0, head=4.0, mouth=2, grip=(26.0, 72.0), angle=10.0,
           slash=((126.0, -28.0, 60.0, 124.0, 1.0),), crim=0.6, flaps=1.0),
        _p(**base, hip=(4.0, 42.0), lean=20.0, head=10.0, mouth=2, grip=(30.0, 46.0), angle=-36.0,
           slash=((36.0, -98.0, 58.0, 120.0, 0.85),), crim=0.8, flaps=0.6),
        _p(**base, hip=(0.0, 44.0), lean=-4.0, head=-2.0, mouth=2, grip=(6.0, 88.0), angle=128.0,
           slash=((176.0, 56.0, 62.0, 126.0, 0.85),), crim=0.9, flaps=-0.8),
        _p(**base, hip=(-3.0, 46.0), lean=-12.0, head=-6.0, mouth=1, grip=(-12.0, 62.0), angle=204.0,
           slash=((-176.0, -72.0, 66.0, 130.0, 0.8),), flaps=-1.0),
        _p(**base, hip=(1.0, 45.0), lean=10.0, head=6.0, mouth=1, grip=(26.0, 60.0), angle=30.0, crim=0.4, flaps=0.3),
    ]


# ---------------------------------------------------------------------------
# attack_summon: Reinforcements - raises the cleaver and signals the bandits.
# ---------------------------------------------------------------------------

def attack_summon_poses():
    base = dict(foot_near=(12.0, 6.0, 0.0), foot_far=(-12.0, 6.0, 0.0))
    return [
        _p(**base, hip=(0.0, 45.0), lean=8.0, head=6.0, mouth=1, grip=(18.0, 72.0), angle=60.0),
        _p(**base, hip=(0.0, 46.0), lean=-6.0, head=-6.0, mouth=2, grip=(4.0, 100.0), angle=96.0, flaps=-0.4),
        _p(**base, hip=(0.0, 47.0), lean=-8.0, head=-8.0, mouth=2, grip=(2.0, 106.0), angle=100.0, flaps=-0.7),
        _p(**base, hip=(3.0, 45.0), lean=10.0, head=2.0, mouth=2, grip=(28.0, 86.0), angle=22.0, eye=1.0, flaps=0.6),
        _p(**base, hip=(1.0, 45.0), lean=8.0, head=6.0, mouth=1, grip=(26.0, 68.0), angle=32.0, flaps=0.2),
    ]


# ---------------------------------------------------------------------------
# hurt: brief damage reaction (heavy hits).
# ---------------------------------------------------------------------------

def hurt_poses():
    base = dict(foot_near=(10.0, 6.0, 0.0), foot_far=(-12.0, 6.0, 0.0))
    return [
        _p(**base, hip=(-4.0, 46.0), lean=-13.0, head=-14.0, mouth=1, eye=0.8, grip=(21.0, 60.0), angle=28.0, flaps=-0.5),
        _p(**base, hip=(-2.0, 45.0), lean=-6.0, head=-6.0, mouth=0, grip=(24.0, 58.0), angle=34.0, flaps=-0.2),
    ]


# ---------------------------------------------------------------------------
# stagger: poise break - drops to one knee, then pushes back up.
# ---------------------------------------------------------------------------

def stagger_poses():
    out = [
        _p(hip=(-1.0, 34.0), lean=24.0, head=24.0, mouth=1, eye=-0.5,
           foot_near=(13.0, 6.0, 0.0), foot_far=(-14.0, 6.0, 38.0),
           grip=(27.0, 30.0), angle=-66.0, hand_far=(12.0, 26.0), flaps=0.4),
        _p(hip=(-1.0, 30.0), lean=31.0, head=31.0, mouth=1, eye=-0.6,
           foot_near=(13.0, 6.0, 0.0), foot_far=(-15.0, 6.0, 44.0),
           grip=(28.0, 24.0), angle=-72.0, hand_far=(10.0, 20.0), flaps=0.2),
        _p(hip=(0.0, 37.0), lean=19.0, head=17.0, mouth=0, eye=-0.2,
           foot_near=(13.0, 6.0, 0.0), foot_far=(-14.0, 6.0, 24.0),
           grip=(28.0, 36.0), angle=-40.0, flaps=0.2),
        _p(hip=(0.0, 44.0), lean=11.0, head=8.0, mouth=0, grip=(26.0, 56.0), angle=16.0, flaps=0.2),
    ]
    return out


# ---------------------------------------------------------------------------
# die: memorable death - reels, drops the cleaver, falls to his knees, topples.
# ---------------------------------------------------------------------------

def die_poses():
    dropped = ((40.0, 4.0), -6.0)
    big = ((12.0, 3.0), (22.0, 0.6), (34.0, 1.6), (46.0, 0.6))

    def cracks(extra=False):
        return [big, [(10.0, 3.0), (0.0, 0.8), (-12.0, 1.4), (-26.0, 0.4)]] if extra else [big]

    return [
        _p(hip=(-4.0, 46.0), lean=-16.0, head=-18.0, mouth=2, eye=1.0,
           foot_near=(11.0, 6.0, 0.0), foot_far=(-13.0, 6.0, 0.0),
           grip=(16.0, 70.0), angle=60.0, hand_far=(-12.0, 64.0), flaps=-0.7),
        _p(hip=(-6.0, 45.0), lean=-21.0, head=-20.0, mouth=2, eye=1.0,
           foot_near=(10.0, 6.0, 0.0), foot_far=(-15.0, 6.0, 0.0),
           grip=(4.0, 62.0), angle=110.0, hand_far=(-18.0, 56.0), flaps=-1.0),
        _p(hip=(-5.0, 44.0), lean=-14.0, head=-12.0, mouth=2, eye=0.8, cleaver=False, dropped=dropped,
           foot_near=(10.0, 6.0, 0.0), foot_far=(-14.0, 6.0, 0.0),
           hand_near=(12.0, 54.0), hand_far=(-18.0, 62.0), flaps=-0.6),
        _p(hip=(-2.0, 31.0), lean=20.0, head=26.0, mouth=1, eye=0.2, cleaver=False, dropped=dropped,
           foot_near=(12.0, 6.0, 0.0), foot_far=(-14.0, 6.0, 52.0),
           hand_near=(16.0, 14.0), hand_far=(-14.0, 22.0), flaps=0.4, cracks=cracks(), dust=((26.0, 8.0, 3.0),)),
        _p(hip=(-2.0, 29.0), lean=35.0, head=34.0, mouth=1, eye=0.0, cleaver=False, dropped=dropped,
           foot_near=(12.0, 6.0, 0.0), foot_far=(-15.0, 6.0, 56.0),
           hand_near=(18.0, 8.0), hand_far=(-12.0, 12.0), flaps=0.6, cracks=cracks(True),
           dust=((28.0, 11.0, 4.0), (14.0, 7.0, 2.0))),
        _p(hip=(-8.0, 30.0), lean=-28.0, head=-24.0, mouth=2, eye=0.5, cleaver=False, dropped=dropped,
           foot_near=(12.0, 8.0, -16.0), foot_far=(-12.0, 6.0, 24.0),
           hand_near=(-2.0, 32.0), hand_far=(-22.0, 40.0), flaps=-0.5, cracks=cracks(True),
           dust=((30.0, 10.0, 4.0), (-18.0, 8.0, 3.0))),
        _p(hip=(-8.0, 21.0), lean=-82.0, head=-4.0, mouth=2, eye=0.3, cleaver=False, dropped=dropped,
           foot_near=(12.0, 8.0, -52.0), foot_far=(2.0, 6.0, -40.0),
           hand_near=(-14.0, 30.0), hand_far=(-34.0, 22.0), flaps=0.3, cracks=cracks(True),
           dust=((40.0, 15.0, 5.0), (6.0, 13.0, 4.0), (-34.0, 11.0, 4.0), (-52.0, 8.0, 3.0))),
        _p(hip=(-8.0, 20.0), lean=-85.0, head=-2.0, mouth=1, eye=0.0, cleaver=False, dropped=dropped,
           foot_near=(12.0, 8.0, -56.0), foot_far=(3.0, 6.0, -44.0),
           hand_near=(-16.0, 26.0), hand_far=(-36.0, 18.0), flaps=0.1, cracks=cracks(True),
           dust=((44.0, 11.0, 7.0), (10.0, 10.0, 5.0), (-30.0, 9.0, 5.0), (-52.0, 7.0, 4.0))),
    ]


# ---------------------------------------------------------------------------
# intro_emerge: seated on the throne, leans forward, stands up.
# ---------------------------------------------------------------------------

def intro_emerge_poses():
    return [
        _p(hip=(4.0, 30.0), lean=8.0, head=8.0, mouth=0, foot_near=(19.0, 6.0, 0.0), foot_far=(9.0, 6.0, 0.0),
           grip=(31.0, 58.0), angle=82.0, flaps=0.1),
        _p(hip=(4.0, 31.0), lean=6.0, head=4.0, mouth=0, foot_near=(19.0, 6.0, 0.0), foot_far=(9.0, 6.0, 0.0),
           grip=(31.0, 60.0), angle=84.0, flaps=0.0),
        _p(hip=(2.0, 34.0), lean=25.0, head=18.0, mouth=0, foot_near=(19.0, 6.0, 0.0), foot_far=(4.0, 6.0, 0.0),
           grip=(31.0, 58.0), angle=80.0, flaps=0.2),
        _p(hip=(0.0, 41.0), lean=27.0, head=14.0, mouth=0, foot_near=(17.0, 6.0, 0.0), foot_far=(-7.0, 6.0, 0.0),
           grip=(29.0, 60.0), angle=70.0, flaps=0.3),
        _p(hip=(0.0, 46.0), lean=11.0, head=8.0, mouth=0, foot_near=(13.0, 6.0, 0.0), foot_far=(-11.0, 6.0, 0.0),
           grip=(27.0, 62.0), angle=52.0, flaps=0.2),
        _p(hip=(0.0, 47.0), lean=4.0, head=4.0, mouth=0, foot_near=(12.0, 6.0, 0.0), foot_far=(-12.0, 6.0, 0.0),
           grip=(26.0, 64.0), angle=46.0, flaps=0.0),
    ]


# ---------------------------------------------------------------------------
# intro_taunt: laughs, raises the cleaver, points it at the heroes, battle stance.
# ---------------------------------------------------------------------------

def intro_taunt_poses():
    base = dict(foot_near=(13.0, 6.0, 0.0), foot_far=(-12.0, 6.0, 0.0))
    return [
        _p(**base, hip=(0.0, 46.0), lean=-9.0, head=-18.0, mouth=2, grip=(24.0, 60.0), angle=30.0, flaps=-0.3),
        _p(**base, hip=(0.0, 44.0), lean=-5.0, head=-10.0, mouth=1, grip=(24.0, 58.0), angle=34.0, flaps=0.2),
        _p(**base, hip=(0.0, 47.0), lean=-12.0, head=-20.0, mouth=2, grip=(24.0, 60.0), angle=28.0, flaps=-0.4),
        _p(**base, hip=(0.0, 47.0), lean=-4.0, head=-6.0, mouth=2, grip=(10.0, 98.0), angle=100.0, flaps=-0.6, eye=1.0),
        _p(**base, hip=(2.0, 46.0), lean=14.0, head=2.0, mouth=2, grip=(28.0, 84.0), angle=24.0, flaps=0.6, eye=1.0),
        _p(hip=(1.0, 45.0), lean=8.0, head=6.0, mouth=0, foot_near=(14.0, 6.0, 0.0), foot_far=(-13.0, 6.0, 0.0),
           grip=(26.0, 62.0), angle=38.0, flaps=0.2),
    ]


ANIMS = [
    ('idle', 5.0, True, idle_poses),
    ('walk', 9.0, True, walk_poses),
    ('attack_cleave', 12.0, False, attack_cleave_poses),
    ('attack_slam', 11.0, False, attack_slam_poses),
    ('attack_charge', 10.0, True, attack_charge_poses),
    ('attack_throw', 12.0, False, attack_throw_poses),
    ('attack_rage', 10.0, False, attack_rage_poses),
    ('attack_whirl', 12.0, False, attack_whirl_poses),
    ('attack_summon', 10.0, False, attack_summon_poses),
    ('hurt', 12.0, False, hurt_poses),
    ('stagger', 7.0, False, stagger_poses),
    ('die', 8.0, False, die_poses),
    ('intro_emerge', 7.0, False, intro_emerge_poses),
    ('intro_taunt', 8.0, False, intro_taunt_poses),
]


def anim_table():
    table = {}
    for name, fps, loop, fn in ANIMS:
        table[name] = {'fps': fps, 'loop': loop, 'build': lambda fn=fn: [D.build_pose(p).image() for p in fn()]}
    return table
