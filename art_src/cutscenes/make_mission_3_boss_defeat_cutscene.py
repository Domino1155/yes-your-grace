"""Yes, Your Grace! - Mission 3 boss defeat cutscene (Ogg Theora, 640 x 360).

Vespera, the Necromancer Queen, is defeated. The script follows
docs/NARRATIVE_BIBLE.md (Mission 3 -> Boss: Vespera, the Necromancer Queen ->
Boss defeat):

  Vespera collapses. Her staff breaks. The souls she imprisoned begin to
  escape.

  Vespera: "You cannot stop it..."
           "The five relics... the Seal is failing..."
           "The Serpent Queen guards the first truth. Seek the Temple of
            Mirrors..."

  She dies.

The heroes find an ancient tablet that describes the five relics and the
Eternal Seal and shows a serpent-like woman guarding an ancient temple (the
Mission 4 hook to the Temple of Mirrors).

The game shows this video in the boss cutscene overlay right after the boss
dies, before the MISSION SUCCESS screen (encounters.json ->
m3_forgotten_graveyard.boss.defeatCutscene). The frames are rendered by
cutscene_kit.py from the panels in art_src/cutscenes/panels/
(vespera_fall.jpg, ancient_tablet.jpg).

Outputs:
  client/assets/video/mission_3_boss_defeat.ogv      Ogg Theora video (about 35 s)
  docs/art/cutscene_mission_3_boss_defeat_review.png contact sheet of key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_3_boss_defeat_cutscene.py
  python art_src/cutscenes/make_mission_3_boss_defeat_cutscene.py --review-only
  python art_src/cutscenes/make_mission_3_boss_defeat_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_3_boss_defeat.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_3_boss_defeat_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    # 1. Vespera collapses, her staff breaks, the imprisoned souls escape.
    dict(kind='panel', start=0.0, end=18.0, panel='vespera_fall.jpg', label="VESPERA'S CRYPT",
         z=(1.00, 1.22), c=(0.50, 0.50, 0.50, 0.36),
         captions=[(0.6, 3.6, 'VESPERA COLLAPSES. HER STAFF BREAKS.'),
                   (3.8, 8.6, 'VESPERA: "YOU CANNOT STOP IT..."'),
                   (8.8, 12.0, 'THE SOULS SHE IMPRISONED BEGIN TO ESCAPE.'),
                   (12.2, 17.6, 'VESPERA: "THE FIVE RELICS... THE SEAL IS FAILING..."')]),
    # 2. Her last words and the ancient tablet; she dies.
    dict(kind='panel', start=18.0, end=30.0, panel='ancient_tablet.jpg', label='THE ANCIENT TABLET',
         z=(1.02, 1.18), c=(0.50, 0.50, 0.50, 0.48),
         captions=[(18.4, 23.6, 'VESPERA: "THE SERPENT QUEEN GUARDS THE FIRST TRUTH. SEEK THE TEMPLE OF MIRRORS..."'),
                   (23.8, 26.4, 'VESPERA DIES.'),
                   (26.6, 29.8, 'THE ANCIENT TABLET NAMES FIVE RELICS AND THE ETERNAL SEAL. IT SHOWS A SERPENT WOMAN GUARDING A TEMPLE.')]),
    # 3. End title card.
    dict(kind='title', start=30.0, end=35.0, panel='ancient_tablet.jpg',
         z=(1.18, 1.30), c=(0.50, 0.42, 0.50, 0.36), captions=[],
         title=dict(logo=False, small='THE ROAD TO THE TEMPLE OF MIRRORS', big='VESPERA HAS FALLEN',
                    y_small=258, y_line=276, y_big=284, veil=204)),
]

REVIEW_TIMES = [2.4, 6.0, 10.4, 15.2, 20.6, 25.2, 28.8, 34.0]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
