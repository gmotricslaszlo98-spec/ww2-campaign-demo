"""Synthesises the game's weapon and impact sounds (original work, no samples).

    python3 tools/make_sounds.py

Writes 16-bit mono WAV files to assets/audio/. Replace any of them with a real
recording of the same name to upgrade it; the game only looks at file names.
"""
import os
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
rng = np.random.default_rng(1944)


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(seconds, lo, hi):
    """White noise band-limited to lo..hi Hz with soft edges, peak 1."""
    n = int(seconds * RATE)
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / RATE)
    gain = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    x = np.fft.irfft(spec * gain, n)
    return x / np.abs(x).max()


def decay(x, tau, attack=0.0005):
    s = np.arange(len(x)) / RATE
    return x * np.exp(-s / tau) * np.minimum(1, s / attack)


def mix(length, *parts):
    """parts: (start seconds, gain, samples)"""
    out = np.zeros(int(length * RATE))
    for start, gain, x in parts:
        i = int(start * RATE)
        x = x[: len(out) - i]
        out[i:i + len(x)] += gain * x
    return out


def ring(freqs, taus, seconds):
    s = t(seconds)
    return sum(np.sin(2 * np.pi * f * s + i) * np.exp(-s / tau)
               for i, (f, tau) in enumerate(zip(freqs, taus))) / len(freqs)


def save(name, x, peak=0.9, drive=1.0):
    x = np.tanh(x / np.abs(x).max() * drive)
    x = x / np.abs(x).max() * peak
    fade = min(len(x), int(0.01 * RATE))
    x[-fade:] *= np.linspace(1, 0, fade)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def gunshot(name, crack, body_tau, boom_hz, boom_tau, tail, length, drive):
    s = t(0.4)
    sweep = boom_hz * (0.45 + 0.9 * np.exp(-s / 0.03))
    boom = decay(np.sin(2 * np.pi * np.cumsum(sweep) / RATE), boom_tau, 0.001)
    parts = [
        (0.0, crack, decay(noise(0.05, 1800, 14000), 0.004, 0.0001)),
        (0.0005, 1.0, decay(noise(0.4, 150, 5000), body_tau)),
        (0.001, 1.1, boom),
        (0.012, 0.35, decay(noise(length - 0.05, 90, 1600), tail, 0.02)),
    ]
    # Slap-back from the houses along the street, duller with each bounce.
    for delay, gain, top in [(0.085, 0.22, 2600), (0.16, 0.15, 1800), (0.29, 0.10, 1100), (0.47, 0.05, 700)]:
        parts.append((delay, gain, decay(noise(0.3, 120, top), 0.05, 0.006)))
    save(name, mix(length, *parts), 0.95, drive)


def clack(name, hits, length):
    """Metal-on-metal mechanism noise: (start, gain, pitch, decay) per contact."""
    parts = []
    for start, gain, pitch, tau in hits:
        parts.append((start, gain, decay(noise(0.12, pitch, pitch * 4), tau, 0.0003)))
        parts.append((start, gain * 0.35, ring([pitch * 1.3, pitch * 2.17, pitch * 3.4], [tau, tau * 0.8, tau * 0.6], 0.15)))
    save(name, mix(length, *parts), 0.6)


def scrape(seconds, lo, hi):
    x = noise(seconds, lo, hi)
    return x * np.sin(np.linspace(0, np.pi, len(x))) ** 0.7


def main():
    gunshot("shot_kar98k", 1.3, 0.050, 95, 0.110, 0.42, 1.9, 2.6)
    gunshot("shot_m1_garand", 1.2, 0.042, 105, 0.090, 0.36, 1.7, 2.6)
    gunshot("shot_thompson_m1a1", 0.7, 0.026, 120, 0.060, 0.20, 1.0, 2.2)
    gunshot("shot_mp40", 0.9, 0.021, 150, 0.045, 0.18, 0.9, 2.0)

    clack("bolt_open", [(0.0, 0.7, 1500, 0.012), (0.09, 1.0, 1100, 0.02)], 0.3)
    clack("bolt_close", [(0.0, 1.0, 1000, 0.018), (0.08, 0.8, 1700, 0.012)], 0.3)
    clack("mag_out", [(0.0, 0.8, 1900, 0.008), (0.05, 0.6, 700, 0.03)], 0.3)
    clack("mag_in", [(0.0, 0.5, 800, 0.02), (0.07, 1.0, 1300, 0.02)], 0.3)
    clack("round_in", [(0.0, 0.6, 2100, 0.007), (0.03, 0.8, 1500, 0.01)], 0.15)
    clack("dry_fire", [(0.0, 1.0, 2400, 0.006)], 0.12)
    save("garand_ping", mix(0.9,
        (0.0, 0.5, decay(noise(0.05, 3000, 9000), 0.004)),
        (0.0, 1.0, ring([3150, 4720, 6910, 8800], [0.22, 0.16, 0.09, 0.05], 0.9))), 0.55)
    save("equip", mix(0.4, (0.0, 0.6, scrape(0.25, 300, 2500)), (0.2, 0.7, decay(noise(0.1, 700, 3000), 0.015))), 0.35)
    save("aim", scrape(0.16, 400, 2200), 0.18)
    save("casing", mix(0.6, *[(d, g, ring([4300 * p, 6900 * p, 9400 * p], [0.05, 0.035, 0.02], 0.2))
        for d, g, p in [(0, 1, 1), (0.11, 0.55, 1.05), (0.19, 0.3, 0.97), (0.24, 0.15, 1.02)]]), 0.35)

    save("hit_stone", mix(0.5, (0, 1.0, decay(noise(0.2, 900, 9000), 0.012)), (0.01, 0.4, decay(noise(0.45, 1500, 6000), 0.09, 0.01))), 0.7)
    save("hit_wood", mix(0.35, (0, 1.0, decay(noise(0.2, 250, 2500), 0.018)), (0, 0.8, ring([210, 480, 830], [0.05, 0.03, 0.02], 0.3))), 0.7)
    save("hit_dirt", mix(0.35, (0, 1.0, decay(noise(0.3, 90, 900), 0.04, 0.002)), (0.02, 0.3, decay(noise(0.3, 1200, 5000), 0.06, 0.01))), 0.6)
    save("hit_metal", mix(0.9, (0, 0.8, decay(noise(0.1, 2000, 10000), 0.005)), (0, 1.0, ring([1240, 2210, 3480, 5130], [0.2, 0.15, 0.1, 0.05], 0.9))), 0.65)
    save("hit_flesh", mix(0.3, (0, 1.0, decay(noise(0.25, 70, 700), 0.035, 0.002)), (0, 0.3, decay(noise(0.1, 1000, 4000), 0.01))), 0.6)
    save("body_fall", mix(0.6, (0, 1.0, decay(noise(0.5, 50, 420), 0.07, 0.004)), (0.12, 0.5, decay(noise(0.4, 80, 900), 0.05, 0.004))), 0.6)


if __name__ == "__main__":
    main()
