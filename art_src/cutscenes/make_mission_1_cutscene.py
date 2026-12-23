"""Yes, Your Grace! - Mission 1 intro cutscene (Ogg Theora, 640 x 360).

The story follows docs/NARRATIVE_BIBLE.md (Mission 1): the kingdom of Eldoria,
Princess Elara's disappearance, King Aldric's request, Drakmor, the bandits on
the northern road and the first clue of the Ashen Crown. The frames are
rendered by cutscene_kit.py from the panels in art_src/cutscenes/panels/.

Outputs:
  client/assets/video/mission_1_intro.ogv   Ogg Theora video (about 51 s)
  docs/art/cutscene_mission_1_review.png    contact sheet of 12 key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_1_cutscene.py
  python art_src/cutscenes/make_mission_1_cutscene.py --review-only
  python art_src/cutscenes/make_mission_1_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_1_intro.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_1_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    dict(kind='castle', start=0.0, end=6.0, label='ELDORIA',
         captions=[(0.7, 5.4, 'THE KINGDOM OF ELDORIA LIVES IN PEACE UNDER KING ALDRIC III.')]),
    dict(kind='panel', start=6.0, end=15.0, panel='throne.jpg', label='THE THRONE HALL',
         z=(1.00, 1.14), c=(0.50, 0.46, 0.50, 0.40),
         captions=[(6.6, 10.4, 'THEN PRINCESS ELARA VANISHES FROM THE ROYAL COURT.'),
                   (10.6, 14.7, 'THE KING CALLS HIS GREATEST HEROES TO THE THRONE ROOM.')]),
    dict(kind='panel', start=15.0, end=24.5, panel='dragon.jpg', label='THE ROAD TO DREADMAW',
         z=(1.10, 1.10), c=(0.64, 0.44, 0.40, 0.44),
         captions=[(15.6, 19.5, 'WITNESSES SAW A HUGE DRAGON FLY TOWARD DREADMAW.'),
                   (19.7, 24.2, '"DRAGMOR TOOK MY DAUGHTER," THE KING SAYS. "BRING ELARA HOME."')]),
    dict(kind='panel', start=24.5, end=33.5, panel='bandits.jpg', label='BANDIT TERRITORY',
         z=(1.14, 1.02), c=(0.50, 0.50, 0.50, 0.50),
         captions=[(25.1, 28.8, 'BUT BANDITS BLOCK THE NORTHERN FOREST ROAD.'),
                   (29.0, 33.2, 'THEY CAPTURE VILLAGERS AND STOP ALL WHO PASS.')]),
    dict(kind='panel', start=33.5, end=41.5, panel='heroes.jpg', label='THE HEROES',
         z=(1.00, 1.10), c=(0.50, 0.50, 0.50, 0.50),
         captions=[(34.1, 37.4, 'BREAK THE BANDIT TERRITORY. FREE THE CAPTURED VILLAGERS.'),
                   (37.6, 41.2, 'DEFEAT RUSK, THE BANDIT CAPTAIN. FIND WHO PAID HIM.')]),
    dict(kind='panel', start=41.5, end=47.0, panel='insignia.jpg', label='THE ASHEN CROWN',
         z=(1.02, 1.16), c=(0.50, 0.50, 0.50, 0.50),
         captions=[(42.1, 46.6, 'A BLACK CROWN WITH FIVE BURNING POINTS. THE FIRST CLUE OF THE ASHEN CROWN.')]),
    dict(kind='title', start=47.0, end=51.5, panel='insignia.jpg',
         z=(1.16, 1.26), c=(0.50, 0.50, 0.50, 0.50), captions=[],
         title=dict(logo=True, small='MISSION 1', big='BANDIT TERRITORY', y_small=268, y_line=286, y_big=290, veil=192)),
]

REVIEW_TIMES = [2.8, 9.6, 13.0, 18.2, 22.0, 27.2, 31.5, 35.8, 39.8, 44.5, 49.2, 51.0]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
