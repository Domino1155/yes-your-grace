"""Yes, Your Grace! - Mission 2 intro cutscene (Ogg Theora, 640 x 360).

The story follows docs/NARRATIVE_BIBLE.md (Mission 2 - Blackthorn Fortress):
Rusk's map leads the heroes to Blackthorn Fortress, a mercenary stronghold
commanded by General Kael Vorn. His soldiers block the mountain roads, attack
royal patrols, capture travellers and move cargo of ancient artefacts stolen
from royal ruins. The payments carry the mark of the Ashen Crown. The heroes
must break the fortress, free the prisoners and defeat the Iron Warlord.

The frames are rendered by cutscene_kit.py from the panels in
art_src/cutscenes/panels/ (blackthorn_gate.jpg, mercenary_road.jpg,
blackthorn_yard.jpg, blackthorn_prison.jpg, blackthorn_cargo.jpg,
kael_courtyard.jpg).

Outputs:
  client/assets/video/mission_2_intro.ogv   Ogg Theora video (about 53 s)
  docs/art/cutscene_mission_2_review.png    contact sheet of 12 key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_2_cutscene.py
  python art_src/cutscenes/make_mission_2_cutscene.py --review-only
  python art_src/cutscenes/make_mission_2_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_2_intro.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_2_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    dict(kind='panel', start=0.0, end=9.0, panel='blackthorn_gate.jpg', label='THE MOUNTAIN ROAD',
         z=(1.00, 1.12), c=(0.50, 0.48, 0.50, 0.42),
         captions=[(0.6, 4.4, "RUSK'S MAP LEADS THE HEROES TO BLACKTHORN FORTRESS, A STRONGHOLD OF MERCENARIES IN THE MOUNTAINS."),
                   (4.6, 8.7, 'THE GATES STAND OPEN FOR A SUPPLY COLUMN. GENERAL KAEL VORN HOLDS THE ROAD BEYOND.')]),
    dict(kind='panel', start=9.0, end=18.5, panel='mercenary_road.jpg', label='THE MERCENARY ROAD',
         z=(1.12, 1.02), c=(0.50, 0.44, 0.50, 0.48),
         captions=[(9.6, 13.6, 'HIS SOLDIERS ARE PAID TO BLOCK THE ROADS TOWARDS THE MOUNTAINS.'),
                   (13.8, 18.2, 'THEY ATTACK ROYAL PATROLS AND CAPTURE TRAVELLERS ON THE ROAD.')]),
    dict(kind='panel', start=18.5, end=27.0, panel='blackthorn_yard.jpg', label='THE TRAINING YARD',
         z=(1.00, 1.12), c=(0.50, 0.50, 0.50, 0.46),
         captions=[(19.1, 23.0, 'THE HEROES ENTER THE FORTRESS THROUGH THE OPEN GATEHOUSE.'),
                   (23.2, 26.8, 'PAST THE ARROW RUN AND THE YARD, THE MERCENARIES DRILL FOR WAR.')]),
    dict(kind='panel', start=27.0, end=35.5, panel='blackthorn_prison.jpg', label='THE PRISON CELLS',
         z=(1.10, 1.00), c=(0.46, 0.48, 0.50, 0.48),
         captions=[(27.6, 31.4, 'DEEP BELOW THE STONE WALLS, THE PRISON CELLS HOLD THE CAPTURED TRAVELLERS.'),
                   (31.6, 35.2, "FREE THEM. EVERY PRISONER STILL BREATHING IS A WITNESS TO KAEL'S WAR.")]),
    dict(kind='panel', start=35.5, end=43.5, panel='blackthorn_cargo.jpg', label='THE ASHEN CROWN',
         z=(1.02, 1.16), c=(0.50, 0.50, 0.50, 0.48),
         captions=[(36.1, 39.9, 'CRATES OF ANCIENT ARTEFACTS, STOLEN FROM ROYAL RUINS, TRAVEL WITH THE CARGO.'),
                   (40.1, 43.2, 'THE PAYMENTS CARRY THE BLACK CROWN: THE ASHEN CROWN PAID FOR THIS WAR.')]),
    dict(kind='panel', start=43.5, end=48.5, panel='kael_courtyard.jpg', label="KAEL'S COURTYARD",
         z=(1.12, 1.00), c=(0.50, 0.40, 0.50, 0.44),
         captions=[(44.0, 48.2, 'ABOVE THE ARMY STANDS GENERAL KAEL VORN, THE IRON WARLORD. DEFEAT HIM AND TAKE HIS SEALED LETTER.')]),
    dict(kind='title', start=48.5, end=53.0, panel='kael_courtyard.jpg',
         z=(1.02, 1.10), c=(0.50, 0.42, 0.50, 0.38), captions=[],
         title=dict(logo=True, small='MISSION 2', big='BLACKTHORN FORTRESS', y_small=268, y_line=286, y_big=290, veil=192)),
]

REVIEW_TIMES = [2.8, 6.8, 11.5, 16.0, 21.0, 25.5, 29.6, 33.5, 38.0, 42.0, 46.5, 50.8]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
