"""Cuts the gunshots in assets/audio/ from The Free Firearm Sound Library (CC0).

    python3 tools/cut_gun_sounds.py "<unpacked Prepared SFX Library>"

Library: https://opengameart.org/content/the-free-firearm-sound-library
No recordings of our exact guns exist there, so each uses the closest match:
the same cartridge for the Garand and Thompson, the same class for the others.
The recordings are close and dry, so each gets its quiet body lifted, a low
thump, and the echo of a village street.
Needs ffmpeg and numpy.
"""
import os
import subprocess
import sys
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")

# weapon: (seconds, thump Hz, thump level, echo level, echo decay s, [(file, rough time of the shot)])
SHOTS = {
    "kar98k": (1.9, 62, 0.75, 0.30, 0.38, [("Mosin Nagant/M_21P.wav", 1.03), ("Mosin Nagant/M_21P.wav", 5.01), ("Mosin Nagant/M_21P.wav", 9.15)]),
    "m1_garand": (1.7, 68, 0.60, 0.24, 0.34, [("1917/B_24P.wav", 1.30), ("1917/B_24P.wav", 6.73)]),
    "thompson_m1a1": (0.9, 82, 0.55, 0.17, 0.20, [("1911/A_42P.wav", 0.94), ("1911/A_42P.wav", 5.00)]),
    "mp40": (0.8, 98, 0.45, 0.15, 0.18, [("Carl Gustav M45/G_31P.wav", 0.31), ("Carl Gustav M45/G_31P.wav", 3.50), ("Carl Gustav M45/G_31P.wav", 6.72)]),
}


def lift_body(x):
    """Compressor: brings the quiet part after the crack up toward it."""
    size = int(0.012 * RATE)
    level = np.sqrt(np.convolve(x ** 2, np.ones(size) / size, "same")) + 1e-4
    y = x * (level / level.max()) ** -0.45
    return y / np.abs(y).max()


def street_echo(x, decay, seconds, rng):
    """The shot heard back from house fronts: smeared, dull, fading."""
    t = np.arange(int(seconds * RATE)) / RATE
    room = rng.standard_normal(len(t)) * np.exp(-t / decay) * np.clip((t - 0.018) / 0.03, 0, 1)
    for at, gain in [(0.08, 9.0), (0.15, 6.0), (0.27, 4.0)]:
        i = int(at * RATE)
        room[i:i + 220] += gain * np.hanning(220) * rng.standard_normal(220)
    n = 2 ** int(np.ceil(np.log2(len(x) + len(room))))
    f = np.fft.rfftfreq(n, 1 / RATE)
    dull = 1 / (1 + (f / 1500) ** 2) / (1 + (90 / np.maximum(f, 1)) ** 4)
    y = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(room, n) * dull, n)[:len(t)]
    return y / np.abs(y).max()


def read(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4")


def main(library):
    rng = np.random.default_rng(1944)
    for weapon, (seconds, hz, thump, echo, decay, takes) in SHOTS.items():
        for n, (name, at) in enumerate(takes, 1):
            x = read(os.path.join(library, name))
            near = np.abs(x[int((at - 0.06) * RATE):int((at + 0.06) * RATE)])
            start = int((at - 0.06) * RATE) + int(np.argmax(near > 0.12 * near.max())) - int(0.002 * RATE)
            dry = lift_body(x[start:start + int(seconds * RATE)])
            t = np.arange(len(dry)) / RATE
            # After this comes the shooter working the bolt; the echo takes over.
            dry *= np.clip((0.19 - t) / 0.08, 0, 1)
            # A thump that drops in pitch, as muzzle blast does.
            phase = 2 * np.pi * np.cumsum(hz * (1 + 1.2 * np.exp(-t / 0.02))) / RATE
            low = np.sin(phase) * np.exp(-t / (5.5 / hz)) * np.clip(t / 0.002, 0, 1)
            x = dry + thump * low + echo * street_echo(dry, decay, seconds, rng)
            x = np.tanh(x * 1.6)
            x *= 0.95 / np.abs(x).max()
            tail = int(0.35 * len(x))
            x[-tail:] *= np.cos(np.linspace(0, np.pi / 2, tail)) ** 2
            with wave.open(os.path.join(OUT, "shot_%s_%d.wav" % (weapon, n)), "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(RATE)
                w.writeframes((x * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main(sys.argv[1])
