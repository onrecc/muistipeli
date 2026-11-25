#!/usr/bin/env python3
"""Generates the game's sound effects into lib/sounds/.

Pure Python (no dependencies). Run from the repo root:

    python3 tool/generate_sfx.py

Every sound is built from the same soft bell tone, so they belong together:
short, gentle and wordless. Each is mixed to about -24 dB mean loudness;
per-sound playback volumes are set in lib/sound.dart. Tweak the notes or
`peak` levels below and re-run to change them.
"""

import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "lib" / "sounds"

# Note frequencies (Hz)
C4, F4, G4, A4 = 261.63, 349.23, 392.00, 440.00
C5, E5, G5 = 523.25, 659.25, 783.99
C6, E6, G6 = 1046.50, 1318.51, 1567.98
C7 = 2093.00


def chime(freq, length, decay=6.0, volume=1.0, overtones=1.0, warmth=0.0):
    """A soft bell / mallet tone: a sine plus two overtones that fade fast.

    `overtones` scales the bright overtones: lower is rounder and mellower.
    `warmth` adds a gentle second harmonic for a fuller, woodier body.
    """
    partials = [(1, 1.0, 1), (2, 0.35 * warmth, 2), (3, 0.3 * overtones, 4),
                # Slightly inharmonic partial for a little shimmer
                (5.4, 0.12 * overtones, 6)]
    # Leave out anything too high for the sample rate (it would fold back
    # as an off-pitch tone).
    partials = [p for p in partials if freq * p[0] < RATE * 0.45]
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        s = sum(gain * math.sin(2 * math.pi * freq * ratio * t)
                * math.exp(-decay * speed * t)
                for ratio, gain, speed in partials)
        attack = min(1.0, t / 0.003)
        release = min(1.0, (length - t) / 0.03)
        out.append(s * volume * attack * release)
    return out


def arpeggio(freqs, step, length, **chime_args):
    """Chimes starting `step` seconds apart, each ringing over the last."""
    return mix(*[silence(i * step) + chime(f, length, **chime_args)
                 for i, f in enumerate(freqs)])


def puff(length, decay=25.0, volume=1.0, smooth=40, seed=7):
    """A soft, smooth burst of air (low-passed noise)."""
    rng = random.Random(seed)
    white = [rng.uniform(-1, 1) for _ in range(int(length * RATE) + smooth)]
    out, acc = [], sum(white[:smooth])
    for i in range(int(length * RATE)):
        acc += white[i + smooth] - white[i]
        t = i / RATE
        # Averaging shrinks the noise by about sqrt(smooth); scale it back.
        level = acc / math.sqrt(smooth) * volume
        out.append(level * min(1.0, t / 0.002) * math.exp(-decay * t))
    return out


def delayed(samples, seconds, gain):
    return silence(seconds) + [s * gain for s in samples]


def with_echo(samples, seconds=0.1, gain=0.22):
    return mix(samples, delayed(samples, seconds, gain))


def silence(length):
    return [0.0] * int(length * RATE)


def mix(*tracks):
    n = max(len(t) for t in tracks)
    return [sum(t[i] for t in tracks if i < len(t)) for i in range(n)]


def save(name, samples, peak=0.5):
    top = max(1e-9, max(abs(s) for s in samples))
    scale = peak / top
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1, min(1, s * scale)) * 32767))
            for s in samples
        ))
    print(f"{name}: {len(samples) / RATE:.2f}s")


def main():
    # Match: two warm, mellow notes, the second ringing over the first. An
    # octave lower than the stars with softened overtones, so it isn't tinny
    # even though it plays on every pair.
    bells = mix(chime(C5, 0.7, decay=5, overtones=0.4, warmth=1.0),
                silence(0.1) + chime(G5, 0.8, decay=4.5, overtones=0.4,
                                     warmth=1.0))
    save("match.wav", with_echo(bells, 0.11, 0.22), peak=0.3)

    # Mismatch: two low, mellow bells stepping down, gentle rather than sad.
    save("mismatch.wav",
         with_echo(arpeggio([A4, F4], 0.12, 0.45, decay=9, overtones=0.3)),
         peak=0.25)

    # The success sounds below share the match sound's warm, mellow tone.
    warm = dict(overtones=0.4, warmth=1.0)

    # Stars: one note per star, rising in pitch, with a quiet octave on top
    # for a little sparkle.
    for i, f in enumerate([C5, E5, G5], start=1):
        ding = mix(chime(f, 0.65, decay=5, **warm),
                   chime(f * 2, 0.35, decay=10, volume=0.25, overtones=0.3))
        save(f"star_{i}.wav", with_echo(ding, 0.09, 0.2), peak=0.25)

    # Confetti: a soft puff of air with a quick run of bells up.
    save("confetti_pop.wav",
         mix(puff(0.12, volume=0.35),
             delayed(arpeggio([C5, E5, G5, C6], 0.035, 0.4, decay=8, **warm),
                     0.01, 0.8)),
         peak=0.29)

    # Three-star fanfare: bells climbing to a ringing chord, with a low bell
    # underneath.
    climb = arpeggio([G4, C5, E5], 0.08, 0.35, decay=7, **warm)
    chord = delayed(mix(chime(C5, 1.0, decay=3, **warm),
                        chime(E5, 1.0, decay=3, volume=0.7, **warm),
                        chime(G5, 1.0, decay=3, volume=0.6, **warm),
                        chime(C6, 1.0, decay=4, volume=0.3, overtones=0.3)),
                    0.24, 1.0)
    bass = delayed(chime(C4, 0.9, decay=3, overtones=0.3), 0.24, 0.8)
    save("fanfare.wav", with_echo(mix(climb, chord, bass), 0.12, 0.2),
         peak=0.37)

    # New best time: a light, glittering run of small bells (still the
    # highest sound, but an octave lower and softer than it was).
    save("sparkle.wav",
         with_echo(arpeggio([C6, E6, G6, C7], 0.045, 0.45, decay=8,
                            overtones=0.3, warmth=0.6), 0.12, 0.3),
         peak=0.22)


if __name__ == "__main__":
    main()
