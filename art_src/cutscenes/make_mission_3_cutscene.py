"""Yes, Your Grace! - Mission 3 intro cutscene (Ogg Theora, 640 x 360).

The story follows docs/NARRATIVE_BIBLE.md (Mission 3 - The Forgotten Graveyard):
Kael's sealed letter leads the heroes to a forgotten burial city. The dead rise
from their graves, skeletons walk the streets, green grave fire burns across
the roads, and necromancers hold captured scholars in the tombs. At the centre
stands the Black Spire, the tower of Vespera, the Necromancer Queen, who
gathers the souls of the dead to weaken the Eternal Seal.

The frames are rendered by cutscene_kit.py from the panels in
art_src/cutscenes/panels/ (graveyard_gate.jpg, undead_road.jpg,
hallowed_crypt.jpg, catacombs.jpg, green_flames.jpg, vespera_queen.jpg).

Outputs:
  client/assets/video/mission_3_intro.ogv   Ogg Theora video (about 53 s)
  docs/art/cutscene_mission_3_review.png    contact sheet of 12 key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_3_cutscene.py
  python art_src/cutscenes/make_mission_3_cutscene.py --review-only
  python art_src/cutscenes/  make_mission_3_cutscene.py --q=6

Panels reviewed and corrected 2026-12-24 (see docs/PHASE_17_REPORT.md section 11):
graveyard_gate, hallowed_crypt, green_flames, vespera_fall and ancient_tablet
were replaced or repaired; undead_road, catacombs and vespera_queen were kept.
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_3_intro.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_3_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    dict(kind='panel', start=0.0, end=9.0, panel='graveyard_gate.jpg', label='THE FORGOTTEN GRAVEYARD',
         z=(1.00, 1.12), c=(0.50, 0.48, 0.50, 0.42),
         captions=[(0.6, 4.4, "KAEL'S LETTER LEADS THE HEROES TO A FORGOTTEN BURIAL CITY, WHERE THE DEAD DO NOT REST."),
                   (4.6, 8.7, 'GREEN FLAMES BURN IN THE STREETS. SKELETONS WALK BETWEEN THE TOMBS.')]),
    dict(kind='panel', start=9.0, end=18.5, panel='undead_road.jpg', label='THE ASHEN ROAD',
         z=(1.12, 1.02), c=(0.50, 0.44, 0.50, 0.48),
         captions=[(9.6, 13.6, 'SKELETONS RISE FROM EVERY GRAVE. GREEN GRAVE FIRE BURNS ACROSS THE ROAD.'),
                   (13.8, 18.2, 'CROSS WHEN THE FLAMES DIE DOWN, AND PUSH DEEPER INTO THE BURIAL CITY.')]),
    dict(kind='panel', start=18.5, end=27.0, panel='hallowed_crypt.jpg', label='THE HALLOWED CRYPT',
         z=(1.00, 1.12), c=(0.50, 0.50, 0.50, 0.46),
         captions=[(19.1, 23.0, 'THE NECROMANCERS HAVE TAKEN THE SCHOLARS OF THE CITY AND BOUND THEM IN THE TOMBS.'),
                   (23.2, 26.8, 'FREE ALL FOUR. THEY KNOW THE SECRETS OF THE DEAD.')]),
    dict(kind='panel', start=27.0, end=35.5, panel='catacombs.jpg', label='THE CATACOMBS',
         z=(1.10, 1.00), c=(0.50, 0.48, 0.50, 0.46),
         captions=[(27.6, 31.4, 'BELOW THE STREETS LIE THE CATACOMBS, WHERE SKELETON GUARDS KEEP THE OLD TOMBS.'),
                   (31.6, 35.2, 'PAST THE BONE PILES AND THE DARK STAIRS, THE GREEN FLAMES BURN BRIGHTER.')]),
    dict(kind='panel', start=35.5, end=43.5, panel='green_flames.jpg', label='THE GREEN FLAMES',
         z=(1.02, 1.16), c=(0.50, 0.50, 0.50, 0.48),
         captions=[(36.1, 39.9, 'THE DEAD MARCH TOWARD THE BLACK SPIRE, THE TOWER OF THE NECROMANCER QUEEN.'),
                   (40.1, 43.2, 'SHE GATHERS THE SOULS OF THE DEAD TO WEAKEN THE ETERNAL SEAL.')]),
    dict(kind='panel', start=43.5, end=48.5, panel='vespera_queen.jpg', label='VESPERA, THE NECROMANCER QUEEN',
         z=(1.12, 1.00), c=(0.52, 0.40, 0.50, 0.44),
         captions=[(44.0, 48.2, 'ONCE A ROYAL SCHOLAR, SHE JOINED THE ASHEN CROWN FOR THE POWER TO CONQUER DEATH. DEFEAT HER.')]),
    dict(kind='title', start=48.5, end=53.0, panel='graveyard_gate.jpg',
         z=(1.02, 1.10), c=(0.50, 0.34, 0.50, 0.30), captions=[],
         title=dict(logo=True, small='MISSION 3', big='THE FORGOTTEN GRAVEYARD', y_small=268, y_line=286, y_big=290, veil=192)),
]

REVIEW_TIMES = [2.8, 6.8, 11.5, 16.0, 21.0, 25.5, 29.6, 33.5, 38.0, 42.0, 46.5, 50.8]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
