"""Yes, Your Grace! - Mission 4 boss defeat cutscene (Ogg Theora, 640 x 360).

Thyria, the Gorgon Queen, is defeated. The script follows
docs/NARRATIVE_BIBLE.md (Mission 4 -> Boss: Thyria, the Gorgon Queen ->
Boss defeat):

  Thyria returns to her human form. She speaks, at first weakly:

  Thyria: "You are not his servants..."
  She looks at the insignia of the heroes (the crest of Eldoria).
  Thyria: "The old advisor has deceived you all."

  She reveals the Eye of Truth.

  Thyria: "Look through the Eye. See what the King cannot."

  The heroes use the relic. Vision: Lord Malrec stands before an enormous
  black throne. Behind him looms the silhouette of a colossal dragon (Drakmor).
  A second silhouette, far larger, moves beneath the earth.

  Thyria: "Drakmor is not the master of this darkness."
         "He is its prisoner... or perhaps its guardian."

  She dies.

  Thyria: "Seek the Skyreach Peaks."

The game shows this video in the boss cutscene overlay right after the boss
dies, before the MISSION SUCCESS screen (encounters.json ->
m4_temple_of_mirrors.boss.defeatCutscene). The frames are rendered by
cutscene_kit.py from the panels in art_src/cutscenes/panels/
(thyria_fall.jpg, eye_of_truth.jpg, malrec_vision.jpg).

Outputs:
  client/assets/video/mission_4_boss_defeat.ogv       Ogg Theora video (about 42 s)
  docs/art/cutscene_mission_4_boss_defeat_review.png  contact sheet of key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_4_boss_defeat_cutscene.py
  python art_src/cutscenes/make_mission_4_boss_defeat_cutscene.py --review-only
  python art_src/cutscenes/make_mission_4_boss_defeat_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_4_boss_defeat.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_4_boss_defeat_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    # 1. Thyria is defeated, returns to her human form and speaks.
    dict(kind='panel', start=0.0, end=10.2, panel='thyria_fall.jpg', label="THYRIA'S THRONE",
         z=(1.00, 1.14), c=(0.50, 0.50, 0.48, 0.42),
         captions=[(0.5, 3.2, 'THYRIA IS DEFEATED. SHE RETURNS TO HER HUMAN FORM.'),
                   (3.4, 6.4, 'THYRIA: "YOU ARE NOT HIS SERVANTS..."'),
                   (6.6, 9.8, 'SHE LOOKS AT THE INSIGNIA OF THE HEROES: THE CREST OF ELDORIA.')]),
    # 2. She reveals the Eye of Truth.
    dict(kind='panel', start=10.2, end=16.6, panel='eye_of_truth.jpg', label='THE EYE OF TRUTH',
         z=(1.04, 1.16), c=(0.50, 0.48, 0.50, 0.46),
         captions=[(10.6, 13.3, 'THYRIA: "THE OLD ADVISOR HAS DECEIVED YOU ALL."'),
                   (13.5, 16.2, 'THYRIA: "LOOK THROUGH THE EYE. SEE WHAT THE KING CANNOT."')]),
    # 3a. The vision: Lord Malrec before the black throne, the colossal dragon behind him.
    dict(kind='panel', start=16.6, end=23.0, panel='malrec_vision.jpg', label='THE VISION',
         z=(1.02, 1.06), c=(0.50, 0.42, 0.50, 0.44),
         captions=[(16.8, 19.8, 'THROUGH THE EYE, THE HEROES SEE LORD MALREC BEFORE A BLACK THRONE.'),
                   (20.0, 22.8, 'BEHIND HIM LOOMS THE SILHOUETTE OF A COLOSSAL DRAGON.')]),
    # 3b. Close-up on the floor: the second silhouette, far larger, moves beneath the earth.
    #     (The giant shape sits low in the panel, so this shot pans down and zooms in
    #     to keep it above the caption band.)
    dict(kind='panel', start=23.0, end=26.4, panel='malrec_vision.jpg', label='THE VISION',
         z=(1.95, 2.10), c=(0.55, 0.80, 0.55, 0.82),
         captions=[(23.2, 26.1, 'A SECOND SILHOUETTE, FAR LARGER, MOVES BENEATH THE EARTH.')]),
    # 3c. Back on the throne: Thyria's lines and her death.
    dict(kind='panel', start=26.4, end=36.0, panel='malrec_vision.jpg', label='THE VISION',
         z=(1.06, 1.16), c=(0.50, 0.42, 0.48, 0.38),
         captions=[(26.6, 29.1, 'THYRIA: "DRAKMOR IS NOT THE MASTER OF THIS DARKNESS."'),
                   (29.3, 31.9, 'THYRIA: "HE IS ITS PRISONER... OR PERHAPS ITS GUARDIAN."'),
                   (32.1, 34.2, 'THYRIA: "SEEK THE SKYREACH PEAKS."'),
                   (34.4, 35.8, 'THYRIA DIES.')]),
    # 4. End title card.
    dict(kind='title', start=36.0, end=42.0, panel='malrec_vision.jpg',
         z=(1.06, 1.18), c=(0.50, 0.42, 0.50, 0.36), captions=[],
         title=dict(logo=False, small='THE ROAD TO THE SKYREACH PEAKS', big='THYRIA HAS FALLEN',
                    y_small=258, y_line=276, y_big=284, veil=204)),
]

REVIEW_TIMES = [2.2, 4.9, 8.2, 11.9, 14.8, 18.3, 21.4, 24.7, 27.8, 30.6, 33.1, 35.0, 38.9]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
