"""Yes, Your Grace! - Mission 2 boss defeat cutscene (Ogg Theora, 640 x 360).

General Kael Vorn, the Iron Warlord, is defeated. The script follows
docs/NARRATIVE_BIBLE.md (Mission 2 -> Boss: General Kael Vorn -> Boss defeat):

  Kael drops to one knee.

  Kael: "You know nothing of what you've stumbled into..."

  He removes a sealed letter from his armour.

  Kael: "The old man promised us a new world. A world where death would have
         no meaning."
        "Find the woman in the crypts... She commands the dead. She knows the
         way."

  Kael dies.

The sealed letter bears an unknown seal and names Vespera, a necromancer in
the burial city (the Mission 3 hook).

The game shows this video in the boss cutscene overlay right after the boss
dies, before the MISSION SUCCESS / MISSION COMPLETE screen (encounters.json ->
m2_blackthorn_fortress.boss.defeatCutscene), in solo and in online co-op. The
frames are rendered by cutscene_kit.py from the panels in
art_src/cutscenes/panels/ (kael_kneel.jpg, sealed_letter.jpg).

Outputs:
  client/assets/video/mission_2_boss_defeat.ogv   Ogg Theora video (about 35 s)
  docs/art/cutscene_mission_2_boss_defeat_review.png   contact sheet of key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_2_boss_defeat_cutscene.py
  python art_src/cutscenes/make_mission_2_boss_defeat_cutscene.py --review-only
  python art_src/cutscenes/make_mission_2_boss_defeat_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_2_boss_defeat.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_2_boss_defeat_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    # 1. Kael drops to one knee, speaks, then removes the sealed letter.
    dict(kind='panel', start=0.0, end=18.0, panel='kael_kneel.jpg', label="KAEL'S COURTYARD",
         z=(1.00, 1.22), c=(0.50, 0.50, 0.50, 0.36),
         captions=[(0.6, 3.6, 'KAEL DROPS TO ONE KNEE.'),
                   (3.8, 8.6, 'KAEL: "YOU KNOW NOTHING OF WHAT YOU\'VE STUMBLED INTO..."'),
                   (8.8, 12.0, 'HE REMOVES A SEALED LETTER FROM HIS ARMOUR.'),
                   (12.2, 17.6, 'KAEL: "THE OLD MAN PROMISED US A NEW WORLD. A WORLD WHERE DEATH WOULD HAVE NO MEANING."')]),
    # 2. The sealed letter and the map to the burial city; Kael's last line and death.
    dict(kind='panel', start=18.0, end=30.0, panel='sealed_letter.jpg', label='THE SEALED LETTER',
         z=(1.02, 1.18), c=(0.50, 0.50, 0.50, 0.48),
         captions=[(18.4, 23.6, 'KAEL: "FIND THE WOMAN IN THE CRYPTS... SHE COMMANDS THE DEAD. SHE KNOWS THE WAY."'),
                   (23.8, 26.4, 'KAEL DIES.'),
                   (26.6, 29.8, 'THE SEALED LETTER BEARS AN UNKNOWN SEAL. IT NAMES VESPERA AND THE BURIAL CITY.')]),
    # 3. Kael dies. End title card.
    dict(kind='title', start=30.0, end=35.0, panel='kael_kneel.jpg',
         z=(1.32, 1.44), c=(0.50, 0.34, 0.50, 0.32), captions=[],
         title=dict(logo=False, small='THE ROAD TO THE BURIAL CITY', big='KAEL VORN HAS FALLEN',
                    y_small=258, y_line=276, y_big=284, veil=204)),
]

REVIEW_TIMES = [2.4, 6.0, 10.4, 15.2, 20.6, 25.2, 28.8, 34.0]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
