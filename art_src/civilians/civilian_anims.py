"""Realmbreakers — Civilian (captured villager) animations.

Four roles (woodcutter, cook, scout, merchant) x seven animations:
  tied_idle    Captured      loop   rope-bound, kneeling, head hanging
  rope_hit     Rope damaged  once   flinch when the rope takes a hit, hemp fibers pop
  rope_break   Freed         once   the rope snaps, loops fly off, arms come free
  rescue_stand Freed         once   pushes up from the knees and stands, rubs the wrists
  freed_idle   Waiting       loop   stands up, looks around, raises a hand to call the hero
  thank_you    Rewarded      once   grateful bow, cheer and a little hop
  rescued_idle Rewarded      loop   relaxed, content stance
"""
from __future__ import annotations

import math
import os
import sys
from collections import OrderedDict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import civilian_draw as T

AH = T.AH


# ---------------------------------------------------------------------------
# Pose helpers
# ---------------------------------------------------------------------------

def _kneel(role, **kw):
    """Kneeling captive bound with hemp rope. hx = hip x, dh = hip lift (rising frames)."""
    R = T.ROLES[role]
    hx = kw.pop('hx', -4.2)
    dh = kw.pop('dh', 0.0)
    hip = (hx, R['kneel_hip'] + dh)
    far_leg = kw.pop('far_leg', dict(knee=(hip[0] + 11.2, 4.7), ankle=(hip[0] + 0.4, 6.1), pitch=170.0))
    near_leg = kw.pop('near_leg', dict(knee=(hip[0] + 10.2, 4.9), ankle=(hip[0] - 1.8, 6.2), pitch=165.0))
    p = dict(hip=hip, lean=12.0, head_tilt=-20.0, look=0.0, eyes='shut', mouth=0, arms='behind', rope=True,
             floor_clip=True, rope_fray=0,
             rope_legs=[((hip[0] + 2.2, 3.6), (hip[0] + 3.2, 8.2), 1.25)],
             far_leg=far_leg, near_leg=near_leg)
    p.update(kw)
    return p


def _stand(role, **kw):
    """Standing villager with the standard stance."""
    R = T.ROLES[role]
    p = dict(hip=(0.0, R['hip_h']), lean=1.0, head_tilt=0.0, look=0.0, eyes='open', mouth=5,
             far_hand=(R['bw'] + 1.5, R['hip_h'] + 0.4), near_hand=(R['bw'] + 0.3, R['hip_h'] + 1.4),
             far_elbow='down', near_elbow='down')
    p.update(kw)
    return p


# ---------------------------------------------------------------------------
# tied_idle - Captured
# ---------------------------------------------------------------------------

def tied_idle_poses(role):
    """Kneeling, bound, head hanging. Slow breath, then a short tug at the rope and a slump back."""
    kid = T.ROLES[role]['kneel_hip']
    return [
        _kneel(role, lean=12.0, head_tilt=-21.0, eyes='shut', mouth=0),
        _kneel(role, lean=12.8, head_tilt=-20.0, eyes='shut', mouth=0, dh=0.2),
        _kneel(role, lean=12.2, head_tilt=-22.0, eyes='shut', mouth=0),
        # short tug: pulls against the rope, shoulders back, teeth gritted
        _kneel(role, lean=8.6, head_tilt=-12.0, eyes='shut', mouth=4, look=-0.2, brow=-0.3),
        _kneel(role, lean=9.4, head_tilt=-13.0, eyes='open', mouth=0, look=-0.4, brow=-0.2),
        _kneel(role, lean=11.4, head_tilt=-19.0, eyes='shut', mouth=0),
    ]


# ---------------------------------------------------------------------------
# rope_hit - Rope damaged
# ---------------------------------------------------------------------------

def rope_hit_poses(role):
    """The rope takes a hit: the captive jerks away, eyes shut, teeth gritted, hemp fibers pop out."""
    kid = T.ROLES[role]['kneel_hip']
    return [
        _kneel(role, hx=-4.8, lean=3.0, head_tilt=-4.0, eyes='shut', mouth=4, brow=-0.6, rope_fray=2,
               bits=[(-8.6, kid + 15.6, 148.0, 2.8), (3.6, kid + 15.0, 55.0, 2.6)]),
        _kneel(role, hx=-5.0, lean=6.0, head_tilt=-8.0, eyes='shut', mouth=4, brow=-0.7, rope_fray=3,
               bits=[(-10.4, kid + 16.6, 165.0, 2.4), (4.8, kid + 17.2, 48.0, 2.8), (-2.4, kid + 19.6, 95.0, 2.2),
                     (-9.6, kid + 11.6, 190.0, 2.0)]),
        _kneel(role, hx=-4.4, lean=11.0, head_tilt=-16.0, eyes='shut', mouth=0, rope_fray=1),
    ]


# ---------------------------------------------------------------------------
# rope_break - Freed
# ---------------------------------------------------------------------------

def rope_break_poses(role):
    """The rope snaps: strain, burst, loops fall away, arms come free, starts to push up."""
    R = T.ROLES[role]
    kid = R['kneel_hip']
    bw = R['bw']
    return [
        # 0: strain - arches against the rope, fibers snapping
        _kneel(role, hx=-4.4, lean=7.0, head_tilt=-4.0, eyes='shut', mouth=4, brow=-0.8, rope_fray=3,
               bits=[(-9.6, kid + 16.0, 150.0, 3.0), (4.6, kid + 15.6, 60.0, 2.8), (-3.0, kid + 20.4, 100.0, 2.4),
                     (0.4, kid + 20.0, 80.0, 2.6)]),
        # 1: SNAP - loops burst outward, arms fly open, eyes wide
        _kneel(role, hx=-4.0, lean=9.0, head_tilt=4.0, eyes='wide', mouth=1, brow=0.5, arms='normal', rope=False,
               far_hand=(bw + 5.6, kid + 13.0), near_hand=(bw + 6.0, kid + 15.6), near_pose='up',
               ropes=[('path', [(-bw - 4.0, kid + 15.6), (-bw - 8.0, kid + 19.0), (-bw - 12.0, kid + 18.0)], 1.25),
                      ('path', [(-bw - 5.0, kid + 10.6), (-bw - 9.6, kid + 12.6), (-bw - 13.0, kid + 11.0)], 1.25),
                      ('path', [(bw + 5.0, kid + 18.4), (bw + 9.6, kid + 21.4), (bw + 13.6, kid + 20.0)], 1.25),
                      ('path', [(bw + 4.6, kid + 8.6), (bw + 9.0, kid + 9.6)], 1.25),
                      ('knot', (bw + 12.6, kid + 22.6), 1.9)],
               bits=[(-bw - 6.0, kid + 17.0, 160.0, 2.6), (bw + 8.0, kid + 14.0, 40.0, 2.6), (2.0, kid + 22.6, 70.0, 2.4),
                     (-6.0, kid + 22.0, 118.0, 2.6)]),
        # 2: loops drop away, arms come forward, starts to rise
        _kneel(role, hx=-4.0, dh=1.4, lean=16.0, head_tilt=-4.0, eyes='wide', mouth=2, arms='normal', rope=False,
               far_hand=(bw + 2.6, kid + 6.4), near_hand=(bw + 3.4, kid + 7.8),
               ropes=[('path', [(-bw - 7.4, 2.6), (-bw - 3.6, 0.8), (0.4, 2.8)], 1.25),
                      ('path', [(bw + 4.4, 2.2), (bw + 8.2, 0.8), (bw + 10.6, 2.6)], 1.25),
                      ('knot', (-bw - 8.8, 3.4), 1.8)],
               bits=[(-bw - 4.0, kid + 12.0, 200.0, 2.2), (bw + 5.4, kid + 10.6, 20.0, 2.2)]),
        # 3: on the knees, hands coming down in front, rope on the floor behind
        _kneel(role, hx=-3.2, dh=3.6, lean=24.0, head_tilt=-8.0, eyes='open', mouth=0, arms='normal', rope=False,
               far_leg=dict(knee=(-3.2 + 10.4, 4.8), ankle=(-3.2 + 0.4, 6.1), pitch=168.0),
               near_leg=dict(knee=(-3.2 + 9.4, 5.0), ankle=(-3.2 - 1.8, 6.2), pitch=163.0),
               far_hand=(bw + 2.2, kid + 4.0), near_hand=(bw + 3.6, kid + 6.0)),
        # 4: half risen, hands on the knee
        _kneel(role, hx=-2.2, dh=7.4, lean=28.0, head_tilt=-8.0, eyes='open', mouth=0, arms='normal', rope=False,
               far_leg=dict(knee=(-2.2 + 9.0, 8.8), ankle=(-2.2 + 2.4, AH), pitch=0.0),
               near_leg=dict(knee=(-2.2 + 8.0, 9.6), ankle=(-2.2 + 1.4, AH), pitch=0.0),
               far_hand=(bw + 1.8, R['hip_h'] - 6.4), near_hand=(bw + 2.6, R['hip_h'] - 4.6)),
    ]


# ---------------------------------------------------------------------------
# rescue_stand - Freed (0.9 s: the freedState.durationSeconds in civilians.json)
# ---------------------------------------------------------------------------
def rescue_stand_poses(role):
    """From the crouch: pushes up, straightens, looks at the wrists, shakes the hands free."""
    R = T.ROLES[role]
    hh = R['hip_h']
    bw = R['bw']
    return [
        # 0: crouched, one hand on the knee
        _kneel(role, hx=-2.2, dh=7.4, lean=28.0, head_tilt=-8.0, eyes='open', mouth=0, arms='normal', rope=False,
               far_leg=dict(knee=(-2.2 + 9.0, 8.8), ankle=(-2.2 + 2.4, AH), pitch=0.0),
               near_leg=dict(knee=(-2.2 + 8.0, 9.6), ankle=(-2.2 + 1.4, AH), pitch=0.0),
               far_hand=(bw + 1.8, hh - 6.4), near_hand=(bw + 2.6, hh - 4.6)),
        # 1: pushes up, still bent forward
        _stand(role, hip=(-1.2, hh - 5.6), lean=22.0, head_tilt=-6.0, eyes='open', mouth=0,
               far_hand=(bw + 1.4, hh - 5.0), near_hand=(bw + 2.0, hh - 3.6)),
        # 2: rises, hands slide off the knees
        _stand(role, hip=(-0.6, hh - 2.8), lean=13.0, head_tilt=-4.0, eyes='open', mouth=0,
               far_hand=(bw + 1.6, hh + 0.6), near_hand=(bw + 1.4, hh + 1.6)),
        # 3: almost straight, arms swing down
        _stand(role, hip=(0.0, hh - 0.8), lean=5.0, head_tilt=-2.0, eyes='open', mouth=5,
               far_hand=(bw + 1.0, hh + 2.6), near_hand=(bw + 0.4, hh + 2.4)),
        # 4: stands tall, relief: eyes closed, hands come together
        _stand(role, hip=(0.0, hh), lean=1.0, head_tilt=3.0, eyes='closed', mouth=5,
               far_hand=(bw - 1.0, hh + 7.4), near_hand=(bw - 1.8, hh + 7.8)),
        # 5: rubs the sore wrists
        _stand(role, hip=(0.0, hh + 0.2), lean=2.0, head_tilt=-6.0, look=0.4, eyes='open', mouth=0,
               far_hand=(bw - 1.8, hh + 8.2), near_hand=(bw - 1.0, hh + 9.0)),
        # 6: shakes the hands free
        _stand(role, hip=(0.0, hh), lean=0.0, head_tilt=-2.0, look=0.3, eyes='open', mouth=5,
               far_hand=(bw + 1.0, hh + 9.2), near_hand=(bw + 3.2, hh + 11.0), near_pose='up'),
        # 7: settles, looks up at the hero
        _stand(role, hip=(0.0, hh), lean=1.0, head_tilt=0.0, look=0.4, eyes='open', mouth=5,
               far_hand=(bw + 0.2, hh + 6.8), near_hand=(bw - 1.4, hh + 7.2)),
    ]


# ---------------------------------------------------------------------------
# freed_idle - Waiting for interaction
# ---------------------------------------------------------------------------
def freed_idle_poses(role):
    """Stands with hands clasped, looks around, then lifts a hand to call the hero over (interaction-ready)."""
    R = T.ROLES[role]
    hh = R['hip_h']
    bw = R['bw']
    return [
        _stand(role, lean=1.0, head_tilt=0.0, look=0.3, eyes='open', mouth=5,
               far_hand=(bw - 0.4, hh + 6.8), near_hand=(bw - 1.4, hh + 7.4)),
        _stand(role, lean=0.4, head_tilt=1.0, look=-0.5, eyes='open', mouth=5, hip=(0.0, hh + 0.2),
               far_hand=(bw - 0.2, hh + 6.8), near_hand=(bw - 0.8, hh + 8.4)),
        # calls out and waves the near hand
        _stand(role, lean=2.6, head_tilt=1.0, look=0.5, eyes='open', mouth=2,
               far_hand=(bw - 0.4, hh + 6.6), near_hand=(bw + 4.8, hh + 11.8), near_pose='up'),
        _stand(role, lean=1.6, head_tilt=0.0, look=0.4, eyes='open', mouth=5,
               far_hand=(bw - 0.4, hh + 6.8), near_hand=(bw + 5.6, hh + 11.0), near_pose='up'),
    ]


# ---------------------------------------------------------------------------
# thank_you - Rewarded
# ---------------------------------------------------------------------------
def thank_you_poses(role):
    """Grateful thank-you: hands clasped with a small bow, arms thrown open in a cheer, a little hop, settle."""
    R = T.ROLES[role]
    hh = R['hip_h']
    bw = R['bw']
    return [
        # 0: hands clasp at the chest, beaming
        _stand(role, lean=2.0, head_tilt=2.0, eyes='happy', mouth=3,
               far_hand=(bw - 0.8, hh + 8.0), near_hand=(bw - 1.8, hh + 8.6)),
        # 1: bows the head
        _stand(role, lean=7.0, head_tilt=-8.0, eyes='happy', mouth=5,
               far_hand=(bw - 0.8, hh + 8.2), near_hand=(bw - 1.8, hh + 8.8)),
        # 2: throws the arms open with a cheer
        _stand(role, lean=-2.0, head_tilt=4.0, eyes='happy', mouth=1, hip=(0.0, hh + 0.4),
               far_hand=(bw + 8.0, hh + 13.4), near_hand=(bw + 7.4, hh + 14.6), near_pose='up', far_pose='up',
               far_elbow='down', near_elbow='down',
               far_leg=dict(ankle=(R['foot_b'], AH), pitch=-8.0), near_leg=dict(ankle=(R['foot_f'], AH), pitch=-8.0)),
        # 3: little hop, feet off the ground
        _stand(role, lean=-1.0, head_tilt=5.0, eyes='happy', mouth=1, hip=(0.0, hh + 2.6),
               far_hand=(bw + 7.8, hh + 15.2), near_hand=(bw + 7.2, hh + 16.4), near_pose='up', far_pose='up',
               far_elbow='down', near_elbow='down',
               far_leg=dict(ankle=(R['foot_b'], AH + 2.2), pitch=-16.0), near_leg=dict(ankle=(R['foot_f'], AH + 2.6), pitch=-14.0)),
        # 4: lands
        _stand(role, lean=2.0, head_tilt=2.0, eyes='happy', mouth=3, hip=(0.0, hh + 0.2),
               far_hand=(bw + 4.2, hh + 10.2), near_hand=(bw + 5.2, hh + 11.0), near_pose='up',
               far_leg=dict(ankle=(R['foot_b'], AH), pitch=0.0), near_leg=dict(ankle=(R['foot_f'], AH), pitch=0.0)),
        # 5: hands clasp again with a happy nod
        _stand(role, lean=3.0, head_tilt=3.0, eyes='happy', mouth=3,
               far_hand=(bw - 0.8, hh + 8.0), near_hand=(bw - 1.8, hh + 8.6)),
        # 6: last grateful wave
        _stand(role, lean=1.0, head_tilt=0.0, look=0.4, eyes='happy', mouth=5,
               far_hand=(bw - 0.4, hh + 6.8), near_hand=(bw + 2.6, hh + 13.0), near_pose='up'),
        # 7: settles
        _stand(role, lean=1.0, head_tilt=0.0, look=0.4, eyes='open', mouth=5,
               far_hand=(bw + 0.8, hh + 4.2), near_hand=(bw + 0.2, hh + 4.0)),
    ]


# ---------------------------------------------------------------------------
# rescued_idle - Rewarded (resting loop)
# ---------------------------------------------------------------------------
def rescued_idle_poses(role):
    """Relaxed content stance: hands loose at the sides, a slow breath and a nod."""
    R = T.ROLES[role]
    hh = R['hip_h']
    return [
        _stand(role, lean=1.0, head_tilt=0.0, look=0.3, eyes='open', mouth=5),
        _stand(role, lean=0.4, head_tilt=1.0, look=0.3, eyes='open', mouth=5, hip=(0.0, hh + 0.25)),
        _stand(role, lean=1.4, head_tilt=4.0, look=0.2, eyes='closed', mouth=5),
        _stand(role, lean=1.6, head_tilt=1.0, look=0.55, eyes='open', mouth=5, hip=(0.0, hh + 0.1)),
    ]


# ---------------------------------------------------------------------------
# Animation table
# ---------------------------------------------------------------------------
ANIMS = (
    ('tied_idle', 6, True, tied_idle_poses),
    ('rope_hit', 12, False, rope_hit_poses),
    ('rope_break', 10, False, rope_break_poses),
    ('rescue_stand', 9, False, rescue_stand_poses),
    ('freed_idle', 5, True, freed_idle_poses),
    ('thank_you', 8, False, thank_you_poses),
    ('rescued_idle', 5, True, rescued_idle_poses),
)


def anim_table(role):
    """OrderedDict name -> dict(fps, loop, build). build() -> list[Image]."""
    t = OrderedDict()
    for name, fps, loop, fn in ANIMS:
        t[name] = dict(fps=fps, loop=loop, build=(lambda fn=fn: [T.build_figure(role, p).image() for p in fn(role)]))
    return t


if __name__ == '__main__':
    root = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(root, '_preview')
    os.makedirs(out, exist_ok=True)
    for role in T.ROLE_IDS:
        for name, spec in anim_table(role).items():
            frames = spec['build']()
            strip = T.pk.Image.new('RGBA', (96 * len(frames), 96), (0, 0, 0, 0))
            for i, im in enumerate(frames):
                strip.paste(im, (i * 96, 0))
            strip.save(os.path.join(out, '%s_%s.png' % (role, name)))
    print('preview strips written to', out)

