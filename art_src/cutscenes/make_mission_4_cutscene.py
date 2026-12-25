"""Yes, Your Grace! - Mission 4 intro cutscene (Ogg Theora, 640 x 360).

The story follows docs/NARRATIVE_BIBLE.md (Mission 4 - The Temple of Mirrors):
Vespera's last words lead the heroes to an ancient temple of forgotten gods,
carved into the mountain. Statues of warriors, creatures and travellers line
the road; they are the remains of those who met the gorgons. The
temple is guarded by gorgons and petrified guardians, and mirrors fill its
halls, with beams of golden light sweeping the floors. Captured travellers are
held in the temple halls. At the heart of the temple sits Thyria, the Gorgon
Queen, who guards the Eye of Truth, one of the five relics.

The frames are rendered by cutscene_kit.py from the panels in
art_src/cutscenes/panels/ (temple_gate.jpg, petrified_gallery.jpg,
mirror_hall.jpg, gorgon_travellers.jpg, thyria_throne.jpg, eye_of_truth.jpg).

Outputs:
  client/assets/video/mission_4_intro.ogv   Ogg Theora video (about 53 s)
  docs/art/cutscene_mission_4_review.png    contact sheet of 12 key frames

Run (needs Pillow, numpy and ffmpeg with libtheora; set FFMPEG or install
the imageio-ffmpeg package):
  python art_src/cutscenes/make_mission_4_cutscene.py
  python art_src/cutscenes/make_mission_4_cutscene.py --review-only
  python art_src/cutscenes/make_mission_4_cutscene.py --q=6
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cutscene_kit import Cutscene, ROOT  # noqa: E402

OUT_VIDEO = ROOT / 'client' / 'assets' / 'video' / 'mission_4_intro.ogv'
REVIEW = ROOT / 'docs' / 'art' / 'cutscene_mission_4_review.png'

# Shot list. Times are absolute seconds. "z" is the zoom at the start and end
# of the shot, "c" the look-at point (start x, y, end x, y) in 0..1 of the panel.
SHOTS = [
    dict(kind='panel', start=0.0, end=9.0, panel='temple_gate.jpg', label='THE TEMPLE OF MIRRORS',
         z=(1.00, 1.12), c=(0.50, 0.48, 0.50, 0.40),
         captions=[(0.6, 4.4, "VESPERA'S LAST WORDS LEAD THE HEROES TO AN ANCIENT TEMPLE OF FORGOTTEN GODS."),
                   (4.6, 8.7, 'THE ROAD IS LINED WITH STATUES OF WARRIORS, CREATURES AND TRAVELLERS.')]),
    dict(kind='panel', start=9.0, end=18.5, panel='petrified_gallery.jpg', label='THE PETRIFIED GALLERY',
         z=(1.12, 1.02), c=(0.50, 0.44, 0.50, 0.48),
         captions=[(9.6, 13.6, 'THE TEMPLE IS HOME TO THE GORGONS. PETRIFIED GUARDIANS AND GORGON STALKERS HOLD ITS HALLS.'),
                   (13.8, 18.2, 'THEY ARE NOT ORDINARY STATUES. THEY ARE THE REMAINS OF THOSE WHO MET THE GORGONS.')]),
    dict(kind='panel', start=18.5, end=27.0, panel='mirror_hall.jpg', label='THE HALL OF MIRRORS',
         z=(1.00, 1.12), c=(0.50, 0.50, 0.50, 0.46),
         captions=[(19.1, 23.0, 'MIRRORS COVER THE WALLS. BEAMS OF GOLDEN LIGHT SWEEP THE FLOOR IN RHYTHM.'),
                   (23.2, 26.8, 'WAIT FOR THE FLASH. THEN CROSS THE BEAM AND PUSH DEEPER INTO THE TEMPLE.')]),
    dict(kind='panel', start=27.0, end=35.5, panel='gorgon_travellers.jpg', label='THE CAPTIVE HALLS',
         z=(1.10, 1.00), c=(0.50, 0.48, 0.50, 0.46),
         captions=[(27.6, 31.4, 'THE GORGONS HOLD CAPTURED TRAVELLERS IN THE TEMPLE HALLS.'),
                   (31.6, 35.2, 'FREE THEM ALL. THEY KNOW THE WAYS OF THE TEMPLE AND ITS SECRETS.')]),
    dict(kind='panel', start=35.5, end=43.5, panel='thyria_throne.jpg', label='THE GORGON THRONE',
         z=(1.02, 1.16), c=(0.50, 0.50, 0.50, 0.48),
         captions=[(36.1, 39.9, 'AT THE HEART OF THE TEMPLE SITS THYRIA, THE GORGON QUEEN.'),
                   (40.1, 43.2, 'SHE GUARDS ONE OF THE FIVE RELICS: THE EYE OF TRUTH.')]),
    dict(kind='panel', start=43.5, end=48.5, panel='eye_of_truth.jpg', label='THE EYE OF TRUTH',
         z=(1.12, 1.00), c=(0.50, 0.46, 0.50, 0.50),
         captions=[(44.0, 48.2, 'IT REVEALS HIDDEN MEMORIES AND EXPOSES MAGICAL DECEPTION. TAKE IT FROM THE QUEEN.')]),
    dict(kind='title', start=48.5, end=53.0, panel='temple_gate.jpg',
         z=(1.02, 1.10), c=(0.50, 0.34, 0.50, 0.30), captions=[],
         title=dict(logo=True, small='MISSION 4', big='THE TEMPLE OF MIRRORS', y_small=268, y_line=286, y_big=290, veil=192)),
]

REVIEW_TIMES = [2.8, 6.8, 11.5, 16.0, 21.0, 25.5, 29.6, 33.5, 38.0, 42.0, 46.5, 50.8]


def main() -> None:
    Cutscene(SHOTS, REVIEW_TIMES, OUT_VIDEO, REVIEW).build()


if __name__ == '__main__':
    main()
