#!/usr/bin/env python3
"""Phase 9 audio generator for "Yes, Your Grace!".

Synthesises every music loop, ambience loop, jingle and sound effect with
numpy only (no samples, no external assets) and writes 16-bit mono WAV files
at 22050 Hz into client/assets/audio/{music,ambience,sfx}/.

Usage (from the repository root):
    /tmp/artenv/bin/python art_src/audio/audio_sheet.py

Design notes
- Music: 8-bar loops with a seamless boundary (notes end before the loop
  point, the noise bed is periodic). Four tracks: menu, exploration, combat,
  boss. The game maps missions.json music cues onto them in
  client/src/audio/audio_director.gd.
- Everything is generated deterministically: the same seed and the same code
  always produce byte-identical files.
"""
from __future__ import annotations

import os
import wave

import numpy as np

SR = 22050
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "client", "assets", "audio")
RNG = np.random.default_rng(20261222)


# ---------------------------------------------------------------------------
# Basics
# ---------------------------------------------------------------------------

def midi_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def write_wav(rel_path: str, samples: np.ndarray, peak: float = 0.86) -> dict:
    path = os.path.join(OUT, rel_path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.asarray(samples, dtype=np.float64)
    # Remove DC and normalise to the requested peak.
    x = x - float(np.mean(x)) if x.size else x
    top = float(np.max(np.abs(x))) if x.size else 0.0
    if top > 1e-9:
        x = x * (peak / top)
    # 2 ms edge fade to avoid clicks at start / end of short clips.
    edge = min(len(x) // 2, int(SR * 0.002))
    if edge > 1:
        ramp = np.linspace(0.0, 1.0, edge)
        x[:edge] *= ramp
        x[-edge:] *= ramp[::-1]
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    rms = float(np.sqrt(np.mean(x * x))) if x.size else 0.0
    return {"path": rel_path, "seconds": round(len(x) / SR, 3), "peak": round(float(np.max(np.abs(x))), 3), "rms": round(rms, 3)}


def moving_avg(x: np.ndarray, k: int) -> np.ndarray:
    if k <= 1:
        return x
    c = np.cumsum(np.concatenate(([0.0], x)))
    out = (c[k:] - c[:-k]) / float(k)
    pad_l = (k - 1) // 2
    pad_r = k - 1 - pad_l
    return np.concatenate((np.full(pad_l, out[0] if out.size else 0.0), out, np.full(pad_r, out[-1] if out.size else 0.0)))


def lowpass(x: np.ndarray, k: int) -> np.ndarray:
    return moving_avg(x, max(1, int(k)))


def highpass(x: np.ndarray, k: int) -> np.ndarray:
    return x - moving_avg(x, max(1, int(k)))


def bandnoise(n: int, lo_k: int, hi_k: int) -> np.ndarray:
    """Mid-band noise: moving average difference (approximate band pass)."""
    nz = RNG.uniform(-1.0, 1.0, n)
    a = moving_avg(nz, max(2, lo_k))
    b = moving_avg(nz, max(3, hi_k))
    out = a - b
    top = float(np.max(np.abs(out)))
    return out / top if top > 1e-9 else out


def adsr(n: int, a: float, d: float, s: float, r: float) -> np.ndarray:
    a_n = max(1, int(a * SR))
    d_n = max(1, int(d * SR))
    r_n = max(1, int(r * SR))
    s_n = max(0, n - a_n - d_n - r_n)
    env = np.concatenate((
        np.linspace(0.0, 1.0, a_n, endpoint=False),
        np.linspace(1.0, s, d_n, endpoint=False),
        np.full(s_n, s),
        np.linspace(s, 0.0, r_n),
    ))
    if env.size < n:
        env = np.concatenate((env, np.zeros(n - env.size)))
    return env[:n]


def pulse(freq: float, dur: float, duty: float = 0.5, vol: float = 0.25, a: float = 0.004, d: float = 0.06,
          s: float = 0.65, r: float = 0.03, vib_rate: float = 5.5, vib_depth: float = 0.0,
          sweep: float = 0.0, smooth: int = 0) -> np.ndarray:
    n = max(1, int(SR * dur))
    t = np.arange(n) / SR
    f = freq * (1.0 + sweep * t)
    if vib_depth > 0.0:
        f = f * (1.0 + vib_depth * np.sin(2 * np.pi * vib_rate * t))
    ph = np.cumsum(f) / SR
    w = np.where((ph % 1.0) < duty, 1.0, -1.0)
    if smooth > 0:
        w = lowpass(w, smooth)
    return w * adsr(n, a, d, s, r) * vol


def tri(freq: float, dur: float, vol: float = 0.3, a: float = 0.004, d: float = 0.08, s: float = 0.75, r: float = 0.03,
        vib_depth: float = 0.0) -> np.ndarray:
    n = max(1, int(SR * dur))
    t = np.arange(n) / SR
    f = freq * (1.0 + vib_depth * np.sin(2 * np.pi * 5.0 * t))
    ph = (np.cumsum(f) / SR) % 1.0
    w = 4.0 * np.abs(ph - 0.5) - 1.0
    return w * adsr(n, a, d, s, r) * vol


def sine(freq: float, dur: float, vol: float = 0.3, a: float = 0.004, r: float = 0.05, sweep: float = 0.0,
         vibrato: float = 0.0) -> np.ndarray:
    n = max(1, int(SR * dur))
    t = np.arange(n) / SR
    f = freq * (1.0 + sweep * t)
    if vibrato > 0.0:
        f = f * (1.0 + vibrato * np.sin(2 * np.pi * 6.0 * t))
    ph = np.cumsum(f) / SR
    env = adsr(n, a, min(0.05, dur * 0.3), 0.8, r)
    return np.sin(2 * np.pi * ph) * env * vol


def noise_burst(dur: float, vol: float = 0.3, decay: float = 30.0, lo_k: int = 1, hi_k: int = 6, hp: int = 0) -> np.ndarray:
    n = max(1, int(SR * dur))
    t = np.arange(n) / SR
    nz = RNG.uniform(-1.0, 1.0, n)
    if hp > 0:
        nz = highpass(nz, hp)
    if lo_k > 1 or hi_k > lo_k:
        nz = bandnoise(n, max(2, lo_k), max(3, hi_k))
    env = np.exp(-t * decay)
    return nz * env * vol


def kick(vol: float = 0.5, f0: float = 135.0, f1: float = 44.0, dur: float = 0.13, decay: float = 20.0) -> np.ndarray:
    n = max(1, int(SR * dur))
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t * 30.0)
    ph = np.cumsum(f) / SR
    return np.sin(2 * np.pi * ph) * np.exp(-t * decay) * vol


def snare(vol: float = 0.3, dur: float = 0.11, body: float = 180.0) -> np.ndarray:
    n = max(1, int(SR * dur))
    t = np.arange(n) / SR
    nz = highpass(RNG.uniform(-1.0, 1.0, n), 8)
    return (nz * np.exp(-t * 34.0) * 0.9 + np.sin(2 * np.pi * body * t) * np.exp(-t * 42.0) * 0.55) * vol


def hat(vol: float = 0.16, dur: float = 0.045, decay: float = 85.0) -> np.ndarray:
    n = max(1, int(SR * dur))
    t = np.arange(n) / SR
    nz = highpass(RNG.uniform(-1.0, 1.0, n), 3)
    return nz * np.exp(-t * decay) * vol


class Buf:
    def __init__(self, seconds: float):
        self.n = int(round(seconds * SR))
        self.x = np.zeros(self.n, dtype=np.float64)

    def add(self, sig: np.ndarray, at: float) -> None:
        i0 = int(round(at * SR))
        if i0 >= self.n or sig.size == 0:
            return
        i1 = min(self.n, i0 + sig.size)
        self.x[i0:i1] += sig[: i1 - i0]

    def add_loop(self, sig: np.ndarray, at: float) -> None:
        """Adds a signal that may wrap past the loop point (seamless loops)."""
        i0 = int(round(at * SR)) % self.n
        room = self.n - i0
        if sig.size <= room:
            self.x[i0:i0 + sig.size] += sig
        else:
            self.x[i0:] += sig[:room]
            rest = sig[room:]
            self.x[: rest.size] += rest[: self.n]


# ---------------------------------------------------------------------------
# Music sequencer
# ---------------------------------------------------------------------------

NOTE_OFFSETS = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6,
                "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def note_midi(name: str) -> int:
    """Note name ('D4', 'Bb3', 'C#5') to MIDI number."""
    if len(name) == 2:
        pitch, octave = name[0], int(name[1])
    else:
        pitch, octave = name[:2], int(name[2])
    return 12 * (octave + 1) + NOTE_OFFSETS[pitch]


CHORDS = {
    "Dm": ["D", "F", "A"], "Bb": ["Bb", "D", "F"], "F": ["F", "A", "C"], "C": ["C", "E", "G"],
    "A": ["A", "C#", "E"], "Am": ["A", "C", "E"], "G": ["G", "B", "D"], "Em": ["E", "G", "B"],
    "E": ["E", "G#", "B"], "Cm": ["C", "Eb", "G"], "Ab": ["Ab", "C", "Eb"], "Fm": ["F", "Ab", "C"],
    "Gm": ["G", "Bb", "D"], "D": ["D", "F#", "A"], "B": ["B", "D#", "F#"],
}


def chord_notes(name: str, octave: int) -> list[int]:
    root = CHORDS[name]
    return [note_midi(p + str(octave)) for p in root]


def play_melody(buf: Buf, melody: list[tuple], bpm: float, instrument: str = "lead", vol: float = 0.2, octave_shift: int = 0) -> None:
    beat = 60.0 / bpm
    for start, pitch, length in melody:
        f = midi_hz(note_midi(pitch) + octave_shift)
        dur = length * beat
        if instrument == "lead":
            sig = pulse(f, dur * 0.94, 0.5, vol, 0.008, 0.07, 0.62, 0.05, 5.6, 0.006, smooth=2)
        elif instrument == "lead_soft":
            sig = pulse(f, dur * 0.94, 0.25, vol, 0.012, 0.09, 0.55, 0.06, 5.2, 0.005, smooth=4)
        elif instrument == "bell":
            sig = sine(f, dur * 0.96, vol, 0.003, 0.12, 0.0, 0.0) + 0.35 * sine(f * 2.0, dur * 0.96, vol, 0.003, 0.08)
        else:
            sig = pulse(f, dur * 0.94, 0.5, vol, 0.006, 0.06, 0.6, 0.04, smooth=2)
        buf.add(sig, start * beat)


def play_arp(buf: Buf, bars_chords: list[str], bpm: float, octave: int = 4, pattern: str = "updown16",
             vol: float = 0.11, duty: float = 0.25, smooth: int = 3, instrument: str = "pulse") -> None:
    beat = 60.0 / bpm
    steps = 16
    step_beat = 4.0 / steps
    for bar, chord in enumerate(bars_chords):
        notes = chord_notes(chord, octave)
        if pattern == "updown16":
            order = [0, 1, 2, 1, 0, 1, 2, 1, 0, 1, 2, 1, 0, 1, 2, 1]
            indices = [order[i % len(order)] for i in range(steps)]
        elif pattern == "up16":
            indices = [i % 3 for i in range(steps)]
        elif pattern == "alarm":
            indices = [0, 1, 2, 1] * 4
        else:
            indices = [i % 3 for i in range(steps)]
        for i in range(steps):
            if pattern == "alarm" and i % 2 == 1:
                continue
            midi = notes[indices[i] % len(notes)]
            at = (bar * 4 + i * step_beat) * beat
            dur = step_beat * beat * 0.82
            if instrument == "bell":
                sig = sine(midi_hz(midi), dur, vol, 0.002, 0.05)
            else:
                sig = pulse(midi_hz(midi), dur, duty, vol, 0.003, 0.05, 0.5, 0.02, smooth=smooth)
            buf.add(sig, at)


def play_bass(buf: Buf, bars_chords: list[str], bpm: float, octave: int = 2, pattern: str = "eighths",
              vol: float = 0.3, rootless: bool = False) -> None:
    beat = 60.0 / bpm
    for bar, chord in enumerate(bars_chords):
        root_name = CHORDS[chord][0]
        root = note_midi(root_name + str(octave))
        fifth = root + 7 if root + 7 <= root + 12 else root - 5
        if pattern == "eighths":
            seq = [root, root, fifth, root, root, root, fifth, root - (0 if root > 40 else -12) if False else root]
            seq = [root, root, fifth, root, root, root, fifth - 5, root]
            for i in range(8):
                at = (bar * 4 + i * 0.5) * beat
                sig = tri(midi_hz(seq[i % len(seq)] if seq[i] else root), 0.5 * beat * 0.86, vol, 0.004, 0.05, 0.72, 0.02)
                buf.add(sig, at)
        elif pattern == "pulse8":
            seq = [root, fifth, root + 12, fifth, root, fifth, root + 12, fifth]
            for i in range(8):
                at = (bar * 4 + i * 0.5) * beat
                sig = pulse(midi_hz(seq[i % len(seq)]), 0.5 * beat * 0.82, 0.5, vol, 0.004, 0.05, 0.6, 0.02, smooth=5)
                buf.add(sig, at)
        elif pattern == "drive16":
            for i in range(16):
                if i % 4 == 2:
                    continue
                at = (bar * 4 + i * 0.25) * beat
                note = root if i % 8 != 6 else fifth
                sig = pulse(midi_hz(note), 0.25 * beat * 0.82, 0.5, vol, 0.003, 0.04, 0.55, 0.015, smooth=6)
                buf.add(sig, at)
        elif pattern == "heavy":
            seq = [(0.0, root, 1.2), (1.5, root, 0.45), (2.0, root, 1.0), (3.0, fifth, 0.5), (3.5, root, 0.45)]
            for bpos, note, length in seq:
                at = (bar * 4 + bpos) * beat
                dur = length * beat * 0.92
                sig = pulse(midi_hz(note), dur, 0.5, vol, 0.004, 0.06, 0.7, 0.03, smooth=7) + 0.8 * tri(midi_hz(note), dur, vol * 0.8, 0.004, 0.07, 0.75, 0.03)
                buf.add(sig, at)
        elif pattern == "half":
            for bpos in (0.0, 2.0):
                at = (bar * 4 + bpos) * beat
                sig = tri(midi_hz(root), 2.0 * beat * 0.9, vol, 0.01, 0.12, 0.7, 0.05)
                buf.add(sig, at)


def play_drums(buf: Buf, bpm: float, bars: int, style: str, vol: float = 1.0) -> None:
    beat = 60.0 / bpm
    for bar in range(bars):
        base = bar * 4 * beat
        if style == "soft":
            buf.add(kick(0.34 * vol, 110, 46, 0.12, 22), base)
            buf.add(snare(0.10 * vol, 0.09, 190), base + 2 * beat)
            for i in range(8):
                if i % 2 == 1:
                    buf.add(hat(0.07 * vol), base + i * 0.5 * beat)
        elif style == "light":
            buf.add(kick(0.40 * vol, 120, 45, 0.12, 22), base)
            if bar % 2 == 1:
                buf.add(kick(0.26 * vol, 110, 45, 0.1, 24), base + 2.5 * beat)
            buf.add(snare(0.18 * vol, 0.10, 185), base + 1 * beat)
            buf.add(snare(0.18 * vol, 0.10, 185), base + 3 * beat)
            for i in range(8):
                buf.add(hat(0.09 * vol if i % 2 == 0 else 0.06 * vol), base + i * 0.5 * beat)
        elif style == "drive":
            for b in (0.0, 1.0, 2.0, 2.5, 3.0):
                buf.add(kick(0.46 * vol, 135, 44, 0.11, 22), base + b * beat)
            buf.add(snare(0.28 * vol, 0.1, 180), base + 1 * beat)
            buf.add(snare(0.28 * vol, 0.1, 180), base + 3 * beat)
            for i in range(8):
                buf.add(hat(0.11 * vol), base + i * 0.5 * beat)
                if i % 2 == 1:
                    buf.add(hat(0.05 * vol, 0.03, 120), base + (i + 0.5) * 0.5 * beat)
        elif style == "heavy":
            for b in (0.0, 1.5, 2.0, 3.0):
                buf.add(kick(0.52 * vol, 140, 42, 0.14, 18), base + b * beat)
            buf.add(snare(0.34 * vol, 0.12, 170), base + 1 * beat)
            buf.add(snare(0.34 * vol, 0.12, 170), base + 3 * beat)
            for i in range(16):
                buf.add(hat(0.08 * vol if i % 2 == 0 else 0.04 * vol), base + i * 0.25 * beat)
            if bar % 4 == 3:
                for k in range(1, 5):
                    buf.add(snare(0.2 * vol + 0.03 * k, 0.09, 150 + 12 * k), base + (3.0 + k * 0.2) * beat)


def finish_music(buf: Buf, rel: str, peak: float = 0.84) -> dict:
    # Periodic noise bed for seamless looping: use a circular moving average of one period length.
    info = write_wav(rel, buf.x, peak)
    return info


def make_music_menu() -> dict:
    bpm = 100.0
    bars_n = 8
    beat = 60.0 / bpm
    buf = Buf(bars_n * 4 * beat)
    chords = ["Dm", "Bb", "F", "C", "Dm", "Bb", "F", "A"]
    play_bass(buf, chords, bpm, 2, "half", 0.24)
    play_bass(buf, chords, bpm, 2, "eighths", 0.16)
    play_arp(buf, chords, bpm, 4, "updown16", 0.075, 0.25, 4, "bell")
    melody = [
        (0, "A4", 1.5), (1.5, "D5", 0.5), (2, "F5", 1.0), (3, "E5", 1.0),
        (4, "D5", 1.5), (5.5, "Bb4", 0.5), (6, "D5", 1.0), (7, "F5", 1.0),
        (8, "A5", 1.5), (9.5, "G5", 0.5), (10, "F5", 1.0), (11, "C5", 1.0),
        (12, "E5", 1.5), (13.5, "G5", 0.5), (14, "E5", 2.0),
        (16, "F5", 1.0), (17, "E5", 0.5), (17.5, "D5", 0.5), (18, "A4", 1.0), (19, "D5", 1.0),
        (20, "Bb4", 1.0), (21, "D5", 0.5), (21.5, "F5", 0.5), (22, "G5", 1.5), (23.5, "F5", 0.5),
        (24, "A5", 1.0), (25, "C6", 1.0), (26, "A5", 1.0), (27, "F5", 1.0),
        (28, "E5", 1.5), (29.5, "C#5", 0.5), (30, "E5", 2.0),
    ]
    play_melody(buf, melody, bpm, "lead", 0.155)
    # Counter melody (soft) in bars 5-8.
    counter = [
        (16, "D4", 2.0), (18, "F4", 2.0), (20, "D4", 2.0), (22, "F4", 2.0),
        (24, "F4", 2.0), (26, "A4", 2.0), (28, "A4", 2.0), (30, "E4", 2.0),
    ]
    play_melody(buf, counter, bpm, "lead_soft", 0.075)
    play_drums(buf, bpm, bars_n, "soft", 0.8)
    return finish_music(buf, "music/music_menu.wav", 0.84)


def make_music_explore() -> dict:
    bpm = 112.0
    bars_n = 8
    beat = 60.0 / bpm
    buf = Buf(bars_n * 4 * beat)
    chords = ["Am", "F", "C", "G", "Am", "F", "G", "E"]
    play_bass(buf, chords, bpm, 2, "eighths", 0.26)
    play_arp(buf, chords, bpm, 4, "up16", 0.085, 0.25, 3, "pulse")
    melody = [
        (0, "E5", 1.0), (1, "A5", 0.5), (1.5, "G5", 0.5), (2, "E5", 1.0), (3, "D5", 1.0),
        (4, "C5", 1.0), (5, "F5", 0.5), (5.5, "E5", 0.5), (6, "F5", 1.5), (7.5, "A5", 0.5),
        (8, "G5", 1.0), (9, "E5", 0.5), (9.5, "C5", 0.5), (10, "E5", 1.0), (11, "G5", 1.0),
        (12, "D5", 1.5), (13.5, "B4", 0.5), (14, "D5", 1.0), (15, "G5", 1.0),
        (16, "A5", 1.0), (17, "E5", 0.5), (17.5, "C5", 0.5), (18, "E5", 1.0), (19, "A5", 1.0),
        (20, "F5", 1.0), (21, "C5", 0.5), (21.5, "F5", 0.5), (22, "A5", 1.0), (23, "C6", 1.0),
        (24, "B5", 1.0), (25, "G5", 0.5), (25.5, "D5", 0.5), (26, "G5", 1.0), (27, "B5", 1.0),
        (28, "G#5", 1.0), (29, "E5", 0.5), (29.5, "B4", 0.5), (30, "E5", 2.0),
    ]
    play_melody(buf, melody, bpm, "lead", 0.16)
    play_drums(buf, bpm, bars_n, "light", 0.85)
    return finish_music(buf, "music/music_explore.wav", 0.84)


def make_music_combat() -> dict:
    bpm = 144.0
    bars_n = 8
    beat = 60.0 / bpm
    buf = Buf(bars_n * 4 * beat)
    chords = ["Em", "C", "G", "D", "Em", "C", "B", "B"]
    play_bass(buf, chords, bpm, 2, "pulse8", 0.26)
    play_bass(buf, chords, bpm, 2, "drive16", 0.14)
    play_arp(buf, chords, bpm, 5, "up16", 0.075, 0.5, 4, "pulse")
    melody = [
        (0, "B4", 0.5), (0.5, "E5", 0.5), (1, "B4", 0.5), (1.5, "E5", 0.5), (2, "G5", 1.0), (3, "F#5", 0.5), (3.5, "E5", 0.5),
        (4, "C5", 0.5), (4.5, "E5", 0.5), (5, "G5", 0.5), (5.5, "E5", 0.5), (6, "C5", 1.0), (7, "D5", 0.5), (7.5, "E5", 0.5),
        (8, "D5", 0.5), (8.5, "G5", 0.5), (9, "B5", 1.0), (10, "A5", 0.5), (10.5, "G5", 0.5), (11, "D5", 1.0),
        (12, "F#5", 0.5), (12.5, "A5", 0.5), (13, "D6", 1.0), (14, "A5", 0.5), (14.5, "F#5", 0.5), (15, "D5", 1.0),
        (16, "E5", 0.5), (16.5, "B5", 0.5), (17, "G5", 0.5), (17.5, "B5", 0.5), (18, "E6", 1.0), (19, "D6", 0.5), (19.5, "B5", 0.5),
        (20, "C6", 0.5), (20.5, "G5", 0.5), (21, "E5", 0.5), (21.5, "G5", 0.5), (22, "C5", 1.0), (23, "E5", 0.5), (23.5, "G5", 0.5),
        (24, "F#5", 0.5), (24.5, "B5", 0.5), (25, "D#6", 0.5), (25.5, "B5", 0.5), (26, "F#5", 1.0), (27, "A5", 0.5), (27.5, "B5", 0.5),
        (28, "D#6", 1.0), (29, "B5", 0.5), (29.5, "F#5", 0.5), (30, "B4", 2.0),
    ]
    play_melody(buf, melody, bpm, "lead", 0.17)
    play_drums(buf, bpm, bars_n, "drive", 0.9)
    return finish_music(buf, "music/music_combat.wav", 0.85)


def make_music_boss() -> dict:
    bpm = 156.0
    bars_n = 8
    beat = 60.0 / bpm
    buf = Buf(bars_n * 4 * beat)
    chords = ["Cm", "Cm", "Ab", "G", "Cm", "Cm", "Fm", "G"]
    play_bass(buf, chords, bpm, 1, "heavy", 0.28)
    play_arp(buf, chords, bpm, 4, "alarm", 0.085, 0.5, 3, "pulse")
    # Alarm brass stabs on chord roots, octave 4, syncopated.
    for bar, chord in enumerate(chords):
        root = note_midi(CHORDS[chord][0] + "4")
        for bpos in (0.0, 1.5, 2.5):
            at = (bar * 4 + bpos) * beat
            sig = pulse(midi_hz(root), 0.42 * beat, 0.5, 0.085, 0.004, 0.06, 0.6, 0.03, smooth=5)
            buf.add(sig, at)
            buf.add(pulse(midi_hz(root + 7), 0.42 * beat, 0.5, 0.06, 0.004, 0.06, 0.6, 0.03, smooth=5), at)
    melody = [
        (0, "G5", 1.0), (1, "F#5", 0.5), (1.5, "G5", 0.5), (2, "Eb5", 1.0), (3, "D5", 1.0),
        (4, "C5", 0.5), (4.5, "Eb5", 0.5), (5, "G5", 1.0), (6, "F#5", 1.0), (7, "G5", 1.0),
        (8, "Ab5", 1.5), (9.5, "G5", 0.5), (10, "Eb5", 1.0), (11, "C5", 1.0),
        (12, "D5", 1.0), (13, "G5", 1.0), (14, "B4", 1.0), (15, "D5", 1.0),
        (16, "C6", 1.0), (17, "Bb5", 0.5), (17.5, "C6", 0.5), (18, "G5", 1.0), (19, "Eb5", 1.0),
        (20, "Ab5", 1.0), (21, "G5", 0.5), (21.5, "Ab5", 0.5), (22, "G5", 1.0), (23, "Eb5", 1.0),
        (24, "F5", 1.5), (25.5, "Ab5", 0.5), (26, "C6", 1.0), (27, "Ab5", 1.0),
        (28, "B5", 1.0), (29, "D6", 1.0), (30, "G5", 1.5), (31.5, "D5", 0.5),
    ]
    play_melody(buf, melody, bpm, "lead", 0.16)
    play_drums(buf, bpm, bars_n, "heavy", 0.95)
    # Timpani-like low hits at phrase starts.
    for bar in (0, 4):
        buf.add(kick(0.5, 85, 38, 0.35, 9), bar * 4 * beat)
    return finish_music(buf, "music/music_boss.wav", 0.86)


# ---------------------------------------------------------------------------
# Jingles
# ---------------------------------------------------------------------------

def make_jingle_victory() -> dict:
    buf = Buf(3.4)
    seq = [(0.00, "C5", 0.16), (0.14, "E5", 0.16), (0.28, "G5", 0.16), (0.42, "C6", 0.5),
           (0.95, "G5", 0.18), (1.13, "C6", 0.18), (1.31, "E6", 0.9)]
    for at, note, dur in seq:
        f = midi_hz(note_midi(note))
        buf.add(pulse(f, dur, 0.5, 0.26, 0.005, 0.05, 0.75, 0.06, 5.5, 0.008, smooth=2), at)
        buf.add(tri(f / 2.0, dur, 0.2, 0.005, 0.07, 0.8, 0.06), at)
    for at, note in [(1.31, "C4"), (1.31, "E4"), (1.31, "G4"), (1.31, "C5")]:
        buf.add(tri(midi_hz(note_midi(note)), 1.8, 0.12, 0.01, 0.3, 0.6, 0.6), at)
    buf.add(snare(0.2, 0.12, 190), 0.42)
    buf.add(snare(0.24, 0.12, 190), 1.31)
    buf.add(kick(0.4, 130, 50, 0.2, 12), 1.31)
    return write_wav("music/jingle_victory.wav", buf.x, 0.86)


def make_jingle_defeat() -> dict:
    buf = Buf(3.0)
    seq = [(0.00, "E5", 0.3), (0.30, "D5", 0.3), (0.60, "C5", 0.3), (0.90, "B4", 0.35),
           (1.30, "A4", 0.5), (1.85, "A3", 1.0)]
    for at, note, dur in seq:
        f = midi_hz(note_midi(note))
        buf.add(pulse(f, dur, 0.5, 0.22, 0.008, 0.08, 0.6, 0.07, 5.5, 0.012, smooth=3), at)
        buf.add(tri(f / 2.0, dur, 0.2, 0.006, 0.09, 0.75, 0.07), at)
    for at, note in [(1.85, "A2"), (1.85, "C3"), (1.85, "E3")]:
        buf.add(tri(midi_hz(note_midi(note)), 1.0, 0.1, 0.01, 0.3, 0.5, 0.5), at)
    buf.add(kick(0.4, 95, 40, 0.22, 12), 1.85)
    return write_wav("music/jingle_defeat.wav", buf.x, 0.84)


# ---------------------------------------------------------------------------
# Ambience loops (seamless: circular noise beds + periodic LFOs)
# ---------------------------------------------------------------------------

def circular_lowpass(x: np.ndarray, k: int) -> np.ndarray:
    n = x.size
    rep = np.concatenate((x, x, x))
    f = moving_avg(rep, max(1, int(k)))
    return f[n: 2 * n]


def make_ambience_forest() -> dict:
    dur_s = 12.0
    n_s = int(SR * dur_s)
    t = np.arange(n_s) / SR
    nz = RNG.uniform(-1.0, 1.0, n_s)
    # Wind: low-passed periodic noise with a slow breathing LFO (integer cycles per loop).
    wind = circular_lowpass(nz, 60) * (0.55 + 0.25 * np.sin(2 * np.pi * t / dur_s * 2.0) + 0.12 * np.sin(2 * np.pi * t / dur_s * 5.0))
    leaves = circular_lowpass(nz, 7) * (0.22 + 0.1 * np.sin(2 * np.pi * t / dur_s * 3.0 + 1.0))
    x = wind * 0.85 + leaves * 0.42
    # Birds: short FM chirps at deterministic positions, wrapped around the loop.
    buf = Buf(dur_s)
    buf.x += x * 0.5
    chirps = [(0.8, 2600, 0.14), (1.1, 2950, 0.11), (2.9, 2300, 0.16), (3.15, 2500, 0.12), (5.2, 3100, 0.13),
              (5.5, 2800, 0.1), (7.4, 2400, 0.15), (8.6, 3000, 0.12), (8.85, 2700, 0.1), (10.6, 2550, 0.14), (11.0, 2900, 0.1)]
    for at, f0, length in chirps:
        cn = int(SR * length)
        ct = np.arange(cn) / SR
        sweep = 1.0 + 0.35 * np.sin(2 * np.pi * 9.0 * ct) + 6.0 * ct * 0.1
        ph = np.cumsum(f0 * sweep) / SR
        sig = np.sin(2 * np.pi * ph) * np.sin(np.pi * ct / length) ** 1.5 * 0.055
        buf.add_loop(sig, at)
    # Crickets: gentle high pulses, periodic.
    crick_f = 4100.0
    crick = np.sin(2 * np.pi * crick_f * t) * (np.clip(np.sin(2 * np.pi * t * 2.0), 0.0, 1.0) ** 6) * 0.022
    crick2 = np.sin(2 * np.pi * 4650.0 * t + 0.4) * (np.clip(np.sin(2 * np.pi * t * 2.0 + 2.2), 0.0, 1.0) ** 6) * 0.016
    buf.x += crick + crick2
    return write_wav("ambience/ambience_forest.wav", buf.x, 0.5)


def make_ambience_hall() -> dict:
    dur_s = 12.0
    n_s = int(SR * dur_s)
    t = np.arange(n_s) / SR
    nz = RNG.uniform(-1.0, 1.0, n_s)
    rumble = circular_lowpass(nz, 140) * (0.7 + 0.2 * np.sin(2 * np.pi * t / dur_s * 1.0))
    wind = circular_lowpass(nz, 22) * (0.35 + 0.15 * np.sin(2 * np.pi * t / dur_s * 3.0 + 0.7))
    buf = Buf(dur_s)
    buf.x += rumble * 0.7 + wind * 0.42
    # Torch crackle: short high-passed clicks scattered across the loop.
    crackle_rng = np.random.default_rng(4127)
    for _ in range(130):
        at = float(crackle_rng.uniform(0.0, dur_s))
        dur = float(crackle_rng.uniform(0.004, 0.014))
        cn = max(8, int(SR * dur))
        click = crackle_rng.uniform(-1.0, 1.0, cn) * np.exp(-np.linspace(0, 6, cn))
        sig = highpass(click, 3) * float(crackle_rng.uniform(0.02, 0.09))
        buf.add_loop(sig, at)
    # Low drone (fifth) to suggest a stone hall.
    drone = (np.sin(2 * np.pi * 55.0 * t) * 0.035 + np.sin(2 * np.pi * 82.5 * t) * 0.022) * (0.7 + 0.3 * np.sin(2 * np.pi * t / dur_s * 2.0))
    buf.x += drone
    return write_wav("ambience/ambience_hall.wav", buf.x, 0.5)


# ---------------------------------------------------------------------------
# Sound effects
# ---------------------------------------------------------------------------

def whoosh(dur: float, vol: float, f_start: float = 900.0, f_end: float = 300.0, tonal: float = 0.35, peak_at: float = 0.35) -> np.ndarray:
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Envelope: fast rise, slower fall.
    p = peak_at
    env = np.where(t < dur * p, (t / (dur * p)) ** 1.4, np.exp(-(t - dur * p) * (5.0 / max(0.02, dur * (1.0 - p)))))
    nz = RNG.uniform(-1.0, 1.0, n)
    # Sweeping band: crossfade between two fixed bands following a linear sweep.
    lo_a, lo_b = bandnoise(n, 2, 9), bandnoise(n, 5, 20)
    lo_c = bandnoise(n, 10, 34)
    mix_hi = np.clip(1.0 - t / dur, 0.0, 1.0)
    band = lo_a * mix_hi + lo_b * (1.0 - np.abs(0.5 - t / dur) * 2.0) * 0.9 + lo_c * (1.0 - mix_hi) * 0.65
    f = f_start + (f_end - f_start) * (t / dur)
    ph = np.cumsum(f) / SR
    tone = np.sin(2 * np.pi * ph) * 0.6
    return (band * (1.0 - tonal * 0.5) + tone * tonal) * env * vol


def sfx_ui_move() -> np.ndarray:
    return pulse(1320.0, 0.035, 0.5, 0.24, 0.001, 0.012, 0.3, 0.008, smooth=1)


def sfx_ui_confirm() -> np.ndarray:
    buf = Buf(0.22)
    buf.add(pulse(880.0, 0.07, 0.5, 0.26, 0.002, 0.02, 0.6, 0.02, smooth=1), 0.0)
    buf.add(pulse(1320.0, 0.11, 0.5, 0.26, 0.002, 0.03, 0.55, 0.04, smooth=1), 0.065)
    return buf.x


def sfx_ui_back() -> np.ndarray:
    buf = Buf(0.2)
    buf.add(pulse(740.0, 0.07, 0.5, 0.24, 0.002, 0.02, 0.6, 0.02, smooth=1), 0.0)
    buf.add(pulse(494.0, 0.1, 0.5, 0.24, 0.002, 0.03, 0.55, 0.04, smooth=1), 0.06)
    return buf.x


def sfx_ui_deny() -> np.ndarray:
    buf = Buf(0.2)
    buf.add(pulse(196.0, 0.08, 0.5, 0.24, 0.002, 0.02, 0.7, 0.02, smooth=3), 0.0)
    buf.add(pulse(170.0, 0.09, 0.5, 0.24, 0.002, 0.02, 0.7, 0.03, smooth=3), 0.09)
    return buf.x


def sfx_swing_sword() -> np.ndarray:
    buf = Buf(0.24)
    buf.add(whoosh(0.2, 0.5, 1400.0, 420.0, 0.3), 0.0)
    buf.add(pulse(2100.0, 0.05, 0.5, 0.08, 0.001, 0.02, 0.4, 0.01, smooth=1), 0.02)
    return buf.x


def sfx_swing_axe() -> np.ndarray:
    buf = Buf(0.3)
    buf.add(whoosh(0.26, 0.56, 760.0, 240.0, 0.45), 0.0)
    buf.add(pulse(520.0, 0.08, 0.5, 0.1, 0.002, 0.03, 0.5, 0.02, sweep=-0.4, smooth=2), 0.01)
    return buf.x


def sfx_bow_shot() -> np.ndarray:
    buf = Buf(0.3)
    n = int(SR * 0.16)
    t = np.arange(n) / SR
    twang = (np.sin(2 * np.pi * (150.0 + 160.0 * np.exp(-t * 30.0)) * t) * 0.7 + bandnoise(n, 2, 14) * 0.35) * np.exp(-t * 26.0) * 0.62
    buf.add(twang, 0.0)
    buf.add(whoosh(0.16, 0.22, 2800.0, 1700.0, 0.1), 0.03)
    return buf.x


def sfx_fireball_cast() -> np.ndarray:
    buf = Buf(0.45)
    buf.add(whoosh(0.36, 0.5, 320.0, 1250.0, 0.5, 0.55), 0.0)
    buf.add(noise_burst(0.22, 0.2, 14, 2, 10), 0.08)
    return buf.x


def sfx_radiant_cast() -> np.ndarray:
    buf = Buf(0.45)
    for i, note in enumerate(["E5", "G#5", "B5", "E6"]):
        buf.add(sine(midi_hz(note_midi(note)), 0.28, 0.26, 0.004, 0.16), i * 0.045)
        buf.add(pulse(midi_hz(note_midi(note)), 0.12, 0.25, 0.1, 0.003, 0.04, 0.5, 0.03, smooth=2), i * 0.045)
    return buf.x


def sfx_enrage() -> np.ndarray:
    buf = Buf(0.95)
    n = int(SR * 0.7)
    t = np.arange(n) / SR
    f = 70.0 + 60.0 * (t / 0.7) ** 1.4
    ph = np.cumsum(f) / SR
    growl = (np.sign(np.sin(2 * np.pi * ph)) * 0.5 + np.sin(2 * np.pi * ph * 0.5) * 0.5) * adsr(n, 0.05, 0.1, 0.85, 0.15) * 0.5
    buf.add(lowpass(growl, 4), 0.0)
    buf.add(whoosh(0.6, 0.35, 240.0, 900.0, 0.4, 0.6), 0.05)
    buf.add(pulse(midi_hz(note_midi("A4")), 0.35, 0.5, 0.12, 0.02, 0.08, 0.7, 0.06, smooth=4), 0.42)
    return buf.x


def sfx_rally() -> np.ndarray:
    buf = Buf(0.65)
    for at, dur, note in [(0.0, 0.22, "D4"), (0.22, 0.4, "A4")]:
        f = midi_hz(note_midi(note))
        sig = pulse(f, dur, 0.5, 0.22, 0.02, 0.06, 0.8, 0.06, smooth=5) + tri(f, dur, 0.18, 0.02, 0.06, 0.85, 0.06)
        buf.add(sig, at)
    return buf.x


def sfx_summon_horn() -> np.ndarray:
    buf = Buf(0.95)
    for at, dur, note in [(0.0, 0.28, "D3"), (0.26, 0.62, "A3")]:
        f = midi_hz(note_midi(note))
        sig = pulse(f, dur, 0.5, 0.24, 0.04, 0.1, 0.85, 0.1, smooth=7) + tri(f, dur, 0.22, 0.04, 0.1, 0.85, 0.1)
        buf.add(sig, at)
    return buf.x


def sfx_ice_blast() -> np.ndarray:
    buf = Buf(0.95)
    buf.add(whoosh(0.3, 0.4, 2400.0, 600.0, 0.2, 0.5), 0.0)
    for i, note in enumerate(["C6", "E6", "G6", "B6", "D7"]):
        buf.add(sine(midi_hz(note_midi(note)) + float(RNG.uniform(-40, 40)), 0.35, 0.16, 0.002, 0.22), 0.06 + i * 0.035)
    for i in range(9):
        buf.add(noise_burst(0.05, 0.11, 60, 3, 12), 0.1 + i * 0.045 + float(RNG.uniform(0.0, 0.02)))
    buf.add(kick(0.3, 90, 42, 0.18, 14), 0.05)
    return buf.x


def sfx_shield_up() -> np.ndarray:
    buf = Buf(0.55)
    n = int(SR * 0.42)
    t = np.arange(n) / SR
    f = 520.0 + 520.0 * (t / 0.42)
    ph = np.cumsum(f) / SR
    buf.add((np.sin(2 * np.pi * ph) * 0.6 + np.sin(2 * np.pi * ph * 1.5) * 0.25) * adsr(n, 0.02, 0.08, 0.6, 0.2) * 0.36, 0.0)
    buf.add(sine(midi_hz(note_midi("E6")), 0.3, 0.16, 0.002, 0.2), 0.12)
    buf.add(sine(midi_hz(note_midi("B6")), 0.28, 0.12, 0.002, 0.2), 0.2)
    return buf.x


def sfx_shield_break() -> np.ndarray:
    buf = Buf(0.5)
    buf.add(noise_burst(0.3, 0.42, 16, 2, 10), 0.0)
    for i, f in enumerate([1900.0, 2600.0, 3300.0, 4100.0, 5200.0]):
        buf.add(sine(f, 0.16, 0.14, 0.001, 0.12), 0.01 + i * 0.028)
    buf.add(kick(0.3, 120, 50, 0.12, 22), 0.0)
    return buf.x


def sfx_heal() -> np.ndarray:
    buf = Buf(0.75)
    for i, note in enumerate(["C5", "E5", "G5", "C6", "E6"]):
        buf.add(sine(midi_hz(note_midi(note)), 0.42, 0.2, 0.03, 0.3), i * 0.07)
        buf.add(tri(midi_hz(note_midi(note)), 0.2, 0.08, 0.02, 0.12, 0.7, 0.08), i * 0.07)
    buf.add(noise_burst(0.4, 0.05, 5, 4, 16), 0.05)
    return buf.x


def sfx_potion() -> np.ndarray:
    buf = Buf(0.6)
    for i in range(3):
        n_i = int(SR * 0.07)
        t_i = np.arange(n_i) / SR
        glug = np.sin(2 * np.pi * (240.0 + 40.0 * i + 180.0 * t_i) * t_i) * np.sin(np.pi * t_i / 0.07) * 0.3
        buf.add(glug, i * 0.085)
    buf.add(sfx_heal()[: int(SR * 0.4)] * 0.7, 0.24)
    return buf.x


def sfx_enemy_slash() -> np.ndarray:
    buf = Buf(0.24)
    buf.add(whoosh(0.2, 0.42, 900.0, 300.0, 0.35), 0.0)
    return buf.x


def sfx_knife_throw() -> np.ndarray:
    buf = Buf(0.24)
    buf.add(whoosh(0.18, 0.42, 3200.0, 1500.0, 0.12), 0.0)
    return buf.x


def sfx_boss_swing() -> np.ndarray:
    buf = Buf(0.42)
    buf.add(whoosh(0.36, 0.62, 520.0, 160.0, 0.55), 0.0)
    buf.add(kick(0.25, 95, 44, 0.16, 16), 0.02)
    return buf.x


def sfx_boss_whirl() -> np.ndarray:
    buf = Buf(0.8)
    buf.add(whoosh(0.35, 0.5, 640.0, 240.0, 0.45), 0.0)
    buf.add(whoosh(0.35, 0.5, 760.0, 300.0, 0.45), 0.26)
    buf.add(whoosh(0.3, 0.42, 560.0, 200.0, 0.45), 0.5)
    return buf.x


def sfx_boss_slam() -> np.ndarray:
    buf = Buf(1.0)
    buf.add(kick(0.8, 150, 34, 0.4, 8), 0.0)
    buf.add(lowpass(RNG.uniform(-1.0, 1.0, int(SR * 0.7)), 40) * np.exp(-np.arange(int(SR * 0.7)) / SR * 5.0) * 1.6, 0.02)
    buf.add(noise_burst(0.3, 0.36, 16, 2, 9), 0.0)
    return buf.x


def sfx_boss_roar() -> np.ndarray:
    buf = Buf(1.2)
    n = int(SR * 1.05)
    t = np.arange(n) / SR
    f = 88.0 - 26.0 * (t / 1.05) + 8.0 * np.sin(2 * np.pi * 22.0 * t)
    ph = np.cumsum(f) / SR
    growl = (np.sign(np.sin(2 * np.pi * ph)) * 0.55 + np.sin(2 * np.pi * ph * 0.5) * 0.5) * adsr(n, 0.06, 0.15, 0.85, 0.3) * 0.55
    buf.add(lowpass(growl, 5), 0.0)
    buf.add(whoosh(0.9, 0.35, 200.0, 520.0, 0.4, 0.3), 0.02)
    buf.add(noise_burst(0.8, 0.14, 3, 2, 7), 0.05)
    return buf.x


def sfx_boss_die() -> np.ndarray:
    buf = Buf(1.7)
    n = int(SR * 1.4)
    t = np.arange(n) / SR
    f = 170.0 * np.exp(-t * 1.6) + 45.0
    ph = np.cumsum(f) / SR
    sig = (np.sign(np.sin(2 * np.pi * ph)) * 0.5 + np.sin(2 * np.pi * ph * 0.5) * 0.5) * (1.0 - t / 1.4) * 0.55
    buf.add(lowpass(sig, 5), 0.0)
    buf.add(kick(0.6, 120, 36, 0.4, 8), 1.25)
    buf.add(noise_burst(0.5, 0.3, 8, 2, 8), 1.25)
    return buf.x


def sfx_hit() -> np.ndarray:
    buf = Buf(0.11)
    buf.add(noise_burst(0.07, 0.36, 55, 1, 6), 0.0)
    buf.add(kick(0.42, 170, 70, 0.08, 34), 0.0)
    return buf.x


def sfx_hit_crit() -> np.ndarray:
    buf = Buf(0.16)
    buf.add(noise_burst(0.09, 0.46, 46, 1, 5), 0.0)
    buf.add(kick(0.46, 190, 66, 0.1, 30), 0.0)
    buf.add(pulse(1420.0, 0.07, 0.5, 0.16, 0.001, 0.02, 0.4, 0.02, sweep=-0.5, smooth=1), 0.005)
    return buf.x


def sfx_arrow_hit() -> np.ndarray:
    buf = Buf(0.12)
    n = int(SR * 0.08)
    t = np.arange(n) / SR
    buf.add(np.sin(2 * np.pi * (210.0 - 60.0 * t / 0.08) * t) * np.exp(-t * 40.0) * 0.5, 0.0)
    buf.add(noise_burst(0.05, 0.26, 70, 1, 5), 0.0)
    return buf.x


def sfx_magic_hit() -> np.ndarray:
    buf = Buf(0.22)
    buf.add(noise_burst(0.16, 0.3, 26, 3, 12), 0.0)
    buf.add(pulse(980.0, 0.14, 0.25, 0.18, 0.001, 0.04, 0.4, 0.03, sweep=-0.55, smooth=2), 0.0)
    return buf.x


def sfx_player_hurt() -> np.ndarray:
    buf = Buf(0.26)
    buf.add(noise_burst(0.1, 0.36, 40, 1, 6), 0.0)
    buf.add(pulse(300.0, 0.14, 0.5, 0.22, 0.002, 0.03, 0.5, 0.04, sweep=-0.65, smooth=2), 0.01)
    return buf.x


def sfx_enemy_die() -> np.ndarray:
    buf = Buf(0.45)
    buf.add(pulse(420.0, 0.34, 0.5, 0.26, 0.004, 0.05, 0.5, 0.08, sweep=-0.72, smooth=3), 0.0)
    buf.add(noise_burst(0.2, 0.2, 18, 2, 8), 0.0)
    return buf.x


def sfx_pickup() -> np.ndarray:
    buf = Buf(0.28)
    buf.add(pulse(880.0, 0.06, 0.5, 0.22, 0.002, 0.02, 0.6, 0.02, smooth=1), 0.0)
    buf.add(pulse(1318.5, 0.14, 0.5, 0.22, 0.002, 0.03, 0.55, 0.05, smooth=1), 0.055)
    return buf.x


def sfx_buff() -> np.ndarray:
    buf = Buf(0.5)
    for i, note in enumerate(["G5", "B5", "D6", "G6"]):
        buf.add(sine(midi_hz(note_midi(note)), 0.26, 0.2, 0.005, 0.16), i * 0.05)
    buf.add(noise_burst(0.26, 0.06, 8, 5, 18), 0.03)
    return buf.x


def sfx_chest_open() -> np.ndarray:
    buf = Buf(0.6)
    buf.add(noise_burst(0.12, 0.24, 26, 1, 7), 0.0)
    buf.add(pulse(240.0, 0.1, 0.5, 0.18, 0.004, 0.03, 0.5, 0.03, sweep=0.35, smooth=3), 0.03)
    buf.add(pulse(480.0, 0.16, 0.5, 0.16, 0.004, 0.04, 0.5, 0.05, sweep=0.3, smooth=3), 0.14)
    buf.add(sfx_pickup() * 0.8, 0.32)
    return buf.x


def sfx_crate_break() -> np.ndarray:
    buf = Buf(0.34)
    buf.add(noise_burst(0.2, 0.46, 22, 1, 5), 0.0)
    buf.add(noise_burst(0.12, 0.3, 34, 2, 8), 0.03)
    buf.add(kick(0.32, 150, 60, 0.1, 26), 0.0)
    for i in range(3):
        buf.add(noise_burst(0.05, 0.14, 70, 2, 7), 0.08 + i * 0.045)
    return buf.x


def sfx_rope_hit() -> np.ndarray:
    buf = Buf(0.16)
    n = int(SR * 0.12)
    t = np.arange(n) / SR
    buf.add(np.sin(2 * np.pi * (260.0 + 90.0 * np.exp(-t * 50.0)) * t) * np.exp(-t * 32.0) * 0.42, 0.0)
    buf.add(noise_burst(0.05, 0.26, 80, 2, 8), 0.0)
    return buf.x


def sfx_rope_break() -> np.ndarray:
    buf = Buf(0.5)
    n = int(SR * 0.2)
    t = np.arange(n) / SR
    buf.add(np.sin(2 * np.pi * (300.0 + 260.0 * t) * t) * np.exp(-t * 18.0) * 0.42, 0.0)
    buf.add(noise_burst(0.1, 0.34, 40, 2, 9), 0.0)
    buf.add(sfx_heal()[: int(SR * 0.35)] * 0.6, 0.1)
    return buf.x


def sfx_rescue() -> np.ndarray:
    buf = Buf(0.8)
    for i, note in enumerate(["D5", "F#5", "A5", "D6"]):
        buf.add(pulse(midi_hz(note_midi(note)), 0.26, 0.5, 0.18, 0.004, 0.05, 0.6, 0.07, smooth=2), i * 0.085)
        buf.add(sine(midi_hz(note_midi(note)), 0.3, 0.12, 0.008, 0.2), i * 0.085)
    return buf.x


def sfx_reward() -> np.ndarray:
    buf = Buf(0.7)
    for i, note in enumerate(["B5", "D6", "F#6", "B6"]):
        buf.add(sine(midi_hz(note_midi(note)), 0.34, 0.2, 0.004, 0.22), i * 0.06)
    buf.add(noise_burst(0.4, 0.06, 6, 5, 18), 0.04)
    return buf.x


def sfx_hero_downed() -> np.ndarray:
    buf = Buf(0.8)
    buf.add(pulse(330.0, 0.45, 0.5, 0.26, 0.005, 0.06, 0.55, 0.1, sweep=-0.6, smooth=3), 0.0)
    buf.add(tri(165.0, 0.55, 0.22, 0.005, 0.08, 0.6, 0.12), 0.02)
    buf.add(kick(0.3, 100, 45, 0.2, 14), 0.4)
    return buf.x


def sfx_revive() -> np.ndarray:
    buf = Buf(0.75)
    for i, note in enumerate(["A4", "C#5", "E5", "A5", "C#6"]):
        buf.add(sine(midi_hz(note_midi(note)), 0.34, 0.18, 0.006, 0.22), i * 0.065)
        buf.add(pulse(midi_hz(note_midi(note)), 0.16, 0.25, 0.09, 0.004, 0.04, 0.5, 0.04, smooth=2), i * 0.065)
    return buf.x


def sfx_cast_fail() -> np.ndarray:
    buf = Buf(0.16)
    buf.add(pulse(180.0, 0.07, 0.5, 0.18, 0.002, 0.02, 0.6, 0.02, smooth=3), 0.0)
    buf.add(pulse(140.0, 0.08, 0.5, 0.18, 0.002, 0.02, 0.6, 0.03, smooth=3), 0.07)
    return buf.x


def sfx_step() -> np.ndarray:
    return noise_burst(0.06, 0.14, 70, 1, 5)


def sfx_armor_break() -> np.ndarray:
    buf = Buf(0.3)
    buf.add(noise_burst(0.18, 0.36, 30, 2, 9), 0.0)
    buf.add(pulse(600.0, 0.1, 0.5, 0.14, 0.002, 0.04, 0.4, 0.03, sweep=-0.5, smooth=2), 0.0)
    return buf.x


SFX = {
    "ui_move": sfx_ui_move, "ui_confirm": sfx_ui_confirm, "ui_back": sfx_ui_back, "ui_deny": sfx_ui_deny,
    "swing_sword": sfx_swing_sword, "swing_axe": sfx_swing_axe, "bow_shot": sfx_bow_shot,
    "fireball_cast": sfx_fireball_cast, "radiant_cast": sfx_radiant_cast, "enrage": sfx_enrage,
    "rally": sfx_rally, "summon_horn": sfx_summon_horn, "ice_blast": sfx_ice_blast,
    "shield_up": sfx_shield_up, "shield_break": sfx_shield_break, "heal": sfx_heal, "potion": sfx_potion,
    "enemy_slash": sfx_enemy_slash, "knife_throw": sfx_knife_throw, "boss_swing": sfx_boss_swing,
    "boss_whirl": sfx_boss_whirl, "boss_slam": sfx_boss_slam, "boss_roar": sfx_boss_roar, "boss_die": sfx_boss_die,
    "hit": sfx_hit, "hit_crit": sfx_hit_crit, "arrow_hit": sfx_arrow_hit, "magic_hit": sfx_magic_hit,
    "player_hurt": sfx_player_hurt, "enemy_die": sfx_enemy_die,
    "pickup": sfx_pickup, "buff": sfx_buff, "chest_open": sfx_chest_open, "crate_break": sfx_crate_break,
    "rope_hit": sfx_rope_hit, "rope_break": sfx_rope_break, "rescue": sfx_rescue, "reward": sfx_reward,
    "hero_downed": sfx_hero_downed, "revive": sfx_revive, "cast_fail": sfx_cast_fail,
    "step": sfx_step, "armor_break": sfx_armor_break,
}


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    report = []
    for name, fn in [("music_menu", make_music_menu), ("music_explore", make_music_explore),
                     ("music_combat", make_music_combat), ("music_boss", make_music_boss),
                     ("jingle_victory", make_jingle_victory), ("jingle_defeat", make_jingle_defeat),
                     ("ambience_forest", make_ambience_forest), ("ambience_hall", make_ambience_hall)]:
        info = fn()
        info["id"] = name
        report.append(info)
    for name, fn in SFX.items():
        sig = fn()
        info = write_wav("sfx/sfx_%s.wav" % name, sig, 0.82)
        info["id"] = name
        report.append(info)
    print("%-18s %8s %6s %6s" % ("id", "seconds", "peak", "rms"))
    for info in report:
        print("%-18s %8.3f %6.3f %6.3f  %s" % (info["id"], info["seconds"], info["peak"], info["rms"], info["path"]))
    total = sum(os.path.getsize(os.path.join(OUT, i["path"])) for i in report)
    print("files: %d, total bytes: %d" % (len(report), total))


if __name__ == "__main__":
    main()
