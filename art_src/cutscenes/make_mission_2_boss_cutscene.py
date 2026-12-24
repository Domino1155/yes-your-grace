"""Yes, Your Grace! - Mission 2 boss arrival cutscene (Ogg Theora, 640 x 360).

General Kael Vorn, the Iron Warlord, arrives. The script follows
docs/NARRATIVE_BIBLE.md (Mission 2 -> Boss: General Kael Vorn -> Boss
introduction):

  The heroes enter the fortress courtyard. Kael stands overlooking his army.

  Kael: "I have fought kings, monsters and men who believed themselves gods."
        "And now they send me four adventurers?"
        "Come then. Let us see what you're worth."

  He draws his sword.

The game shows this video in the boss arrival overlay (encounters.json ->
m2_blackthorn_fortress.boss.cutscene) when the boss wave spawns, in solo and in
online co-op (when an encounter with this boss is played online). The frames
are rendered by cutscene_kit.py from the panels in art_src/cutscenes/panels/
(kael_courtyard.jpg, kael_army.jpg, kael_sword.jpg).

Outputs:
  client/assets/video/mission_2_boss_kael.ogv   Ogg Theora video (about 31 s)
  docs/art/cutscene_mission_2_boss_review.png   contact sheet of 8 key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_2_boss_cutscene.py
  python art_src/cutscenes/make_mission_2_boss_cutscene.py --review-only
  python art_src/cutscenes/make_mission_2_boss_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_2_boss_kael.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_2_boss_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    # 1. The heroes enter the courtyard; Kael overlooks his army.
    dict(kind='panel', start=0.0, end=8.0, panel='kael_courtyard.jpg', label="KAEL'S COURTYARD",
         z=(1.00, 1.12), c=(0.50, 0.48, 0.50, 0.40),
         captions=[(0.6, 4.0, 'THE HEROES ENTER THE FORTRESS COURTYARD.'),
                   (4.2, 7.6, 'GENERAL KAEL VORN STANDS ON THE STEPS, OVERLOOKING HIS ARMY.')]),
    # 2. Kael faces the heroes across the courtyard and gives his first two lines.
    dict(kind='panel', start=8.0, end=18.0, panel='kael_army.jpg', label='GENERAL KAEL VORN',
         z=(1.10, 1.00), c=(0.48, 0.44, 0.50, 0.46),
         captions=[(8.5, 13.1, 'KAEL: "I HAVE FOUGHT KINGS, MONSTERS AND MEN WHO BELIEVED THEMSELVES GODS."'),
                   (13.3, 17.6, 'KAEL: "AND NOW THEY SEND ME FOUR ADVENTURERS?"')]),
    # 3. He gives his last line and draws his enormous executioner's sword.
    dict(kind='panel', start=18.0, end=25.5, panel='kael_sword.jpg', label="KAEL'S COURTYARD",
         z=(1.06, 1.18), c=(0.50, 0.46, 0.50, 0.40),
         captions=[(18.5, 22.4, 'KAEL: "COME THEN. LET US SEE WHAT YOU\'RE WORTH."'),
                   (22.6, 25.1, "HE DRAWS HIS ENORMOUS EXECUTIONER'S SWORD.")]),
    # 4. Boss title card.
    dict(kind='title', start=25.5, end=31.0, panel='kael_courtyard.jpg',
         z=(1.02, 1.10), c=(0.50, 0.42, 0.50, 0.38), captions=[],
         title=dict(logo=False, small='MASTER OF BLACKTHORN FORTRESS', big='GENERAL KAEL VORN',
                    y_small=258, y_line=276, y_big=284, veil=208)),
]

REVIEW_TIMES = [2.6, 6.4, 10.2, 15.6, 20.4, 24.0, 27.4, 30.4]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
