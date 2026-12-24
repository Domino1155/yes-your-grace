"""Yes, Your Grace! - Mission 3 boss arrival cutscene (Ogg Theora, 640 x 360).

Vespera, the Necromancer Queen, arrives. The script follows
docs/NARRATIVE_BIBLE.md (Mission 3 -> Boss: Vespera, the Necromancer Queen ->
Boss introduction):

  The heroes enter a massive underground crypt. A green flame ignites.
  Vespera slowly descends from the ceiling.

  Vespera: "The living... always so desperate to preserve their fragile
            existence."
           "Do not worry. Soon, you shall all serve a greater purpose."

  She smiles.

The game shows this video in the boss arrival overlay (encounters.json ->
m3_forgotten_graveyard.boss.cutscene) when the boss wave spawns, replacing the
5.4 s in-engine vespera_intro timeline (the vespera_intro data stays as a
fallback). The frames are rendered by cutscene_kit.py from the panels in
art_src/cutscenes/panels/ (vespera_crypt_entry.jpg, vespera_queen.jpg).

Outputs:
  client/assets/video/mission_3_boss_vespera.ogv   Ogg Theora video (about 31 s)
  docs/art/cutscene_mission_3_boss_review.png      contact sheet of 8 key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_3_boss_cutscene.py
  python art_src/cutscenes/make_mission_3_boss_cutscene.py --review-only
  python art_src/cutscenes/make_mission_3_boss_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_3_boss_vespera.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_3_boss_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    # 1. The heroes enter the massive underground crypt; a green flame ignites.
    dict(kind='panel', start=0.0, end=8.0, panel='vespera_crypt_entry.jpg', label="VESPERA'S CRYPT",
         z=(1.00, 1.10), c=(0.50, 0.48, 0.50, 0.44),
         captions=[(0.6, 4.0, 'THE HEROES ENTER THE MASSIVE UNDERGROUND CRYPT.'),
                   (4.2, 7.6, 'A GREEN FLAME IGNITES. VESPERA DESCENDS FROM THE CEILING.')]),
    # 2. Vespera faces the heroes and speaks her two lines from the Narrative Bible.
    dict(kind='panel', start=8.0, end=18.0, panel='vespera_queen.jpg', label='VESPERA, THE NECROMANCER QUEEN',
         z=(1.12, 1.00), c=(0.52, 0.40, 0.50, 0.44),
         captions=[(8.5, 13.1, 'VESPERA: "THE LIVING... ALWAYS SO DESPERATE TO PRESERVE THEIR FRAGILE EXISTENCE."'),
                   (13.3, 17.6, 'VESPERA: "DO NOT WORRY. SOON, YOU SHALL ALL SERVE A GREATER PURPOSE."')]),
    # 3. She smiles and raises her skull staff; the dead answer her call.
    dict(kind='panel', start=18.0, end=25.5, panel='vespera_queen.jpg', label="VESPERA'S CRYPT",
         z=(1.16, 1.34), c=(0.52, 0.40, 0.52, 0.34),
         captions=[(18.5, 21.6, 'SHE SMILES.'),
                   (21.8, 25.1, 'SHE RAISES HER SKULL STAFF. THE DEAD ANSWER HER CALL.')]),
    # 4. Boss title card.
    dict(kind='title', start=25.5, end=31.0, panel='vespera_queen.jpg',
         z=(1.02, 1.10), c=(0.50, 0.42, 0.50, 0.38), captions=[],
         title=dict(logo=False, small='THE NECROMANCER QUEEN', big='VESPERA',
                    y_small=258, y_line=276, y_big=284, veil=208)),
]

REVIEW_TIMES = [2.6, 6.4, 10.2, 15.6, 20.4, 24.0, 27.4, 30.4]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
