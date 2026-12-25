"""Yes, Your Grace! - Mission 4 boss arrival cutscene (Ogg Theora, 640 x 360).

Thyria, the Gorgon Queen, arrives. The script follows
docs/NARRATIVE_BIBLE.md (Mission 4 -> Boss: Thyria, the Gorgon Queen ->
Boss introduction):

  The heroes enter. Hundreds of statues surround the room. A woman's voice
  echoes through the chamber.

  Thyria: "Another group of mortals seeking what they cannot understand."
  She emerges from behind a giant statue.
  Thyria: "Look upon me, and become part of my collection."

  Her eyes glow gold. Her serpents hiss and rise.

The game shows this video in the boss arrival overlay (encounters.json ->
m4_temple_of_mirrors.boss.cutscene) when the boss wave spawns, replacing the
5.4 s in-engine thyria_intro timeline (the thyria_intro data stays as a
fallback). The frames are rendered by cutscene_kit.py from the panels in
art_src/cutscenes/panels/ (thyria_chamber.jpg, thyria_emerge.jpg,
thyria_gaze.jpg).

Outputs:
  client/assets/video/mission_4_boss_thyria.ogv   Ogg Theora video (about 31 s)
  docs/art/cutscene_mission_4_boss_review.png     contact sheet of 8 key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_4_boss_cutscene.py
  python art_src/cutscenes/make_mission_4_boss_cutscene.py --review-only
  python art_src/cutscenes/make_mission_4_boss_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_4_boss_thyria.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_4_boss_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    # 1. The heroes enter the central chamber; a woman's voice echoes.
    dict(kind='panel', start=0.0, end=8.0, panel='thyria_chamber.jpg', label='THE CENTRAL CHAMBER',
         z=(1.00, 1.10), c=(0.50, 0.48, 0.50, 0.44),
         captions=[(0.5, 4.0, 'THE HEROES ENTER THE CENTRAL CHAMBER. HUNDREDS OF STATUES SURROUND THE ROOM.'),
                   (4.1, 7.8, "A WOMAN'S VOICE ECHOES THROUGH THE CHAMBER. A SHAPE MOVES BEHIND THE STATUE.")]),
    # 2. Thyria emerges from behind the giant statue and speaks her two lines.
    dict(kind='panel', start=8.0, end=18.0, panel='thyria_emerge.jpg', label='THYRIA, THE GORGON QUEEN',
         z=(1.12, 1.00), c=(0.50, 0.42, 0.50, 0.46),
         captions=[(8.5, 13.1, 'THYRIA: "ANOTHER GROUP OF MORTALS SEEKING WHAT THEY CANNOT UNDERSTAND."'),
                   (13.3, 17.6, 'THYRIA: "LOOK UPON ME, AND BECOME PART OF MY COLLECTION."')]),
    # 3. Her eyes glow gold; her serpents hiss and rise.
    dict(kind='panel', start=18.0, end=25.5, panel='thyria_gaze.jpg', label="THYRIA'S GAZE",
         z=(1.00, 1.16), c=(0.50, 0.44, 0.50, 0.42),
         captions=[(18.5, 21.6, 'HER EYES GLOW GOLD. HER SERPENTS HISS AND RISE.'),
                   (21.8, 25.1, 'THE STATUES AROUND HER ARE THE ONES WHO LOOKED.')]),
    # 4. Boss title card.
    dict(kind='title', start=25.5, end=31.0, panel='thyria_emerge.jpg',
         z=(1.02, 1.10), c=(0.50, 0.42, 0.50, 0.38), captions=[],
         title=dict(logo=False, small='THE GORGON QUEEN', big='THYRIA',
                    y_small=258, y_line=276, y_big=284, veil=208)),
]

REVIEW_TIMES = [2.6, 6.4, 10.2, 15.6, 20.4, 24.0, 27.4, 30.4]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
