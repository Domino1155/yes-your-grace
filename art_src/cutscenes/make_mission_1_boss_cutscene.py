"""Yes, Your Grace! - Mission 1 boss arrival cutscene (Ogg Theora, 640 x 360).

Rusk, the Bandit Captain, arrives. The script follows docs/NARRATIVE_BIBLE.md
(Mission 1 -> Boss: Rusk, the Bandit Captain -> Boss introduction):

  The heroes enter a large bandit fortress. Rusk sits on a throne made from
  stolen weapons and treasure. He stands up, laughs and raises his cleaver.

  Rusk: "So the King sends his little heroes to clean up his mess?"
        "You're a long way from home. Perhaps I'll send your heads back as a
        gift!"

The game shows this video in the boss arrival overlay (encounters.json ->
m1_bandit_territory.boss.cutscene) when the boss wave spawns, in solo and in
online co-op. The frames are rendered by cutscene_kit.py from the panels in
art_src/cutscenes/panels/ (rusk_throne.jpg, rusk_stand.jpg, rusk_heroes.jpg).

Outputs:
  client/assets/video/mission_1_boss_rusk.ogv   Ogg Theora video (about 30 s)
  docs/art/cutscene_mission_1_boss_review.png   contact sheet of 8 key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_1_boss_cutscene.py
  python art_src/cutscenes/make_mission_1_boss_cutscene.py --review-only
  python art_src/cutscenes/make_mission_1_boss_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_1_boss_rusk.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_1_boss_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    # 1. The heroes enter the great bandit fortress; Rusk sits on his throne of
    #    stolen weapons and treasure. Slow push-in toward Rusk.
    dict(kind='panel', start=0.0, end=7.5, panel='rusk_throne.jpg', label="RUSK'S HALL",
         z=(1.00, 1.12), c=(0.50, 0.48, 0.50, 0.42),
         captions=[(0.6, 3.8, 'THE HEROES ENTER THE GREAT BANDIT FORTRESS.'),
                   (4.0, 7.2, 'RUSK SITS ON A THRONE OF STOLEN WEAPONS AND TREASURE.')]),
    # 2. He stands up, laughs and raises his cleaver; then his first line.
    dict(kind='panel', start=7.5, end=16.5, panel='rusk_stand.jpg', label='RUSK, THE BANDIT CAPTAIN',
         z=(1.00, 1.14), c=(0.50, 0.46, 0.50, 0.40),
         captions=[(8.0, 11.2, 'HE STANDS UP, LAUGHS AND RAISES HIS CLEAVER.'),
                   (11.4, 16.1, 'RUSK: "SO THE KING SENDS HIS LITTLE HEROES TO CLEAN UP HIS MESS?"')]),
    # 3. The heroes draw their weapons; Rusk towers over them and gives his threat.
    dict(kind='panel', start=16.5, end=25.5, panel='rusk_heroes.jpg', label="RUSK'S HALL",
         z=(1.12, 1.00), c=(0.50, 0.36, 0.50, 0.40),
         captions=[(17.0, 25.0, 'RUSK: "YOU\'RE A LONG WAY FROM HOME. PERHAPS I\'LL SEND YOUR HEADS BACK AS A GIFT!"')]),
    # 4. Boss title card.
    dict(kind='title', start=25.5, end=30.5, panel='rusk_throne.jpg',
         z=(1.02, 1.10), c=(0.50, 0.42, 0.50, 0.38), captions=[],
         title=dict(logo=False, small='WARLORD OF THE DREADMAW ROAD', big='RUSK, THE BANDIT CAPTAIN',
                    y_small=258, y_line=276, y_big=284, veil=208)),
]

REVIEW_TIMES = [2.6, 6.2, 9.6, 14.6, 19.4, 24.0, 27.4, 29.8]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
