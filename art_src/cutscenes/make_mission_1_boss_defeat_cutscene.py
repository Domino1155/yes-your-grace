"""Yes, Your Grace! - Mission 1 boss defeat cutscene (Ogg Theora, 640 x 360).

Rusk, the Bandit Captain, is defeated. The script follows docs/NARRATIVE_BIBLE.md
(Mission 1 -> Boss: Rusk, the Bandit Captain -> Boss defeat):

  Rusk falls to his knees. Before dying, he laughs.

  Rusk: "You think this is about gold?"
        "Fools... We were paid to keep everyone away from the northern road."

  He reaches into his armour and throws a black metal insignia onto the ground.
  It bears the symbol of the Ashen Crown.

  Rusk: "The commander... he has the orders... Find him at Blackthorn Fortress..."

  Rusk dies.

The game shows this video in the boss cutscene overlay right after the boss
dies, before the MISSION SUCCESS / MISSION COMPLETE screen (encounters.json ->
m1_bandit_territory.boss.defeatCutscene), in solo and in online co-op. The
frames are rendered by cutscene_kit.py from the panels in
art_src/cutscenes/panels/ (rusk_kneel.jpg, insignia.jpg).

Outputs:
  client/assets/video/mission_1_boss_defeat.ogv   Ogg Theora video (about 32.5 s)
  docs/art/cutscene_mission_1_boss_defeat_review.png   contact sheet of key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_1_boss_defeat_cutscene.py
  python art_src/cutscenes/make_mission_1_boss_defeat_cutscene.py --review-only
  python art_src/cutscenes/make_mission_1_boss_defeat_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_1_boss_defeat.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_1_boss_defeat_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    # 1. Rusk falls to his knees and laughs; his first two lines. Slow push-in
    #    from the whole hall toward the kneeling Rusk.
    dict(kind='panel', start=0.0, end=15.5, panel='rusk_kneel.jpg', label="RUSK'S HALL",
         z=(1.00, 1.24), c=(0.50, 0.50, 0.50, 0.36),
         captions=[(0.6, 3.8, 'RUSK FALLS TO HIS KNEES. BEFORE DYING, HE LAUGHS.'),
                   (4.0, 8.4, 'RUSK: "YOU THINK THIS IS ABOUT GOLD?"'),
                   (8.6, 15.1, 'RUSK: "FOOLS... WE WERE PAID TO KEEP EVERYONE AWAY FROM THE NORTHERN ROAD."')]),
    # 2. The thrown insignia: the black crown with burning points, the symbol of
    #    the Ashen Crown; Rusk's last words.
    dict(kind='panel', start=15.5, end=27.5, panel='insignia.jpg', label='THE ASHEN CROWN',
         z=(1.02, 1.20), c=(0.50, 0.50, 0.50, 0.48),
         captions=[(15.9, 20.6, 'HE THROWS A BLACK METAL INSIGNIA ONTO THE GROUND. IT BEARS THE SYMBOL OF THE ASHEN CROWN.'),
                   (20.8, 27.1, 'RUSK: "THE COMMANDER... HE HAS THE ORDERS... FIND HIM AT BLACKTHORN FORTRESS..."')]),
    # 3. Rusk dies. End title card over the hall.
    dict(kind='title', start=27.5, end=32.5, panel='rusk_kneel.jpg',
         z=(1.32, 1.44), c=(0.50, 0.34, 0.50, 0.32), captions=[],
         title=dict(logo=False, small='THE ROAD TO BLACKTHORN FORTRESS', big='RUSK HAS FALLEN',
                    y_small=258, y_line=276, y_big=284, veil=204)),
]

REVIEW_TIMES = [2.4, 6.3, 12.4, 18.4, 24.8, 29.4, 31.8]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
