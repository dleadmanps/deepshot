# Synthesised sound effects for Deepshot: writes sounds/*.wav. Run: python3 tools/make_sounds.py
import wave
from pathlib import Path

import numpy as np
from scipy.signal import lfilter

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "sounds"
OUT.mkdir(exist_ok=True)
rng = np.random.default_rng(3)


def t(d):
    return np.arange(int(SR * d)) / SR


def lp(x, cut):
    a = np.exp(-2 * np.pi * cut / SR)
    return lfilter([1 - a], [1, -a], x)


def sweep(f0, f1, d, shape=np.sin):
    x = t(d)
    f = f0 * (f1 / f0) ** (x / d)
    return shape(2 * np.pi * np.cumsum(f) / SR)


def env(d, a, k):
    x = t(d)
    return np.minimum(1, x / max(a, 1e-4)) * np.exp(-x * k)


def save(name, x, gain=0.85):
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    print("wrote", name)


sq = lambda p: np.sign(np.sin(p))
save("blaster", sweep(1800, 300, 0.16) * env(0.16, 0.002, 22) + 0.3 * sweep(3600, 600, 0.16, sq) * env(0.16, 0.002, 35))
save("scatter", sum(sweep(f, f / 5, 0.22) for f in (1300, 1650, 2100)) * env(0.22, 0.002, 16)
     + 0.6 * lp(rng.standard_normal(int(SR * 0.22)), 3000) * env(0.22, 0.001, 30))
save("cutter", (sweep(220, 240, 0.2, sq) * 0.5 + sweep(880, 900, 0.2)) * env(0.2, 0.01, 4) + 0.4 * lp(rng.standard_normal(int(SR * 0.2)), 5000) * env(0.2, 0.01, 6))
save("plasma", sweep(160, 900, 0.35) * env(0.35, 0.01, 6) + 0.5 * sweep(80, 320, 0.35, sq) * env(0.35, 0.01, 8))
d = 1.2
save("boom", lp(rng.standard_normal(int(SR * d)), 500) * env(d, 0.002, 3.5) * 3 + np.sin(2 * np.pi * (60 * np.exp(-t(d) * 2) + 30) * t(d)) * env(d, 0.002, 4)
     + lp(rng.standard_normal(int(SR * d)), 4000) * env(d, 0.001, 25))
save("hit", lp(rng.standard_normal(int(SR * 0.12)), 2500) * env(0.12, 0.001, 40))
save("kill", sweep(500, 90, 0.35, sq) * env(0.35, 0.002, 8) * 0.5 + lp(rng.standard_normal(int(SR * 0.35)), 900) * env(0.35, 0.002, 9))
save("hurt", sweep(300, 120, 0.25, sq) * env(0.25, 0.002, 10))
save("jump", sweep(220, 520, 0.12) * env(0.12, 0.002, 18) * 0.6)
save("switch", sweep(900, 1400, 0.06, sq) * env(0.06, 0.001, 40) * 0.5)
save("enemy_shot", sweep(900, 200, 0.2, sq) * env(0.2, 0.002, 18) * 0.6)
save("portal", sum(sweep(f, f * 2, 0.9) * env(0.9, 0.05, 2.5) for f in (220, 330, 440)))
save("upgrade", np.concatenate([sweep(f, f, 0.09) * env(0.09, 0.002, 12) for f in (523, 659, 784, 1046)]))
save("overheat", lp(rng.standard_normal(int(SR * 0.5)), 6000) * env(0.5, 0.01, 5) + sweep(1200, 400, 0.5) * env(0.5, 0.01, 6) * 0.4)
