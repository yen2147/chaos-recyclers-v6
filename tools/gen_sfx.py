#!/usr/bin/env python3
"""Procedurally synthesises every sound effect used by the prototype.
No third-party audio: all files are generated here (public-domain-equivalent, project-owned).
Usage: python3 tools/gen_sfx.py  -> writes assets/audio/sfx/*.wav (16-bit mono 22050 Hz)
"""
import math, os, random, struct, wave

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "sfx")
random.seed(6)


def env(i, n, a=0.005, r=None):
    t = i / SR
    dur = n / SR
    r = dur - a if r is None else r
    if t < a:
        return t / a
    return max(0.0, 1.0 - (t - a) / max(r, 1e-4))


def noise():
    return random.uniform(-1, 1)


def sq(ph):
    return 1.0 if (ph % 1.0) < 0.5 else -1.0


class LP:
    def __init__(self, k):
        self.k, self.y = k, 0.0

    def __call__(self, x):
        self.y += self.k * (x - self.y)
        return self.y


def write(name, samples, gain=0.9):
    peak = max(1e-6, max(abs(s) for s in samples))
    scale = gain / peak
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * scale)) * 32767)) for s in samples))


def gen(dur, fn):
    n = int(SR * dur)
    return [fn(i, n) for i in range(n)]


def thump(f0, f1, dur, noise_amt=0.3, lp=0.2):
    f = LP(lp)
    ph = [0.0]

    def fn(i, n):
        k = i / n
        fr = f0 + (f1 - f0) * k
        ph[0] += fr / SR
        return (math.sin(2 * math.pi * ph[0]) + noise_amt * f(noise())) * env(i, n, 0.002) ** 1.5
    return gen(dur, fn)


def whoosh(dur, rise=False, k0=0.05, k1=0.4):
    f = LP(k0)

    def fn(i, n):
        k = i / n
        f.k = (k0 + (k1 - k0) * (k if rise else 1 - k))
        e = math.sin(math.pi * k)
        return f(noise()) * e
    return gen(dur, fn)


def tone(freqs, dur, wav=math.sin, decay=1.0, step=None):
    ph = [0.0]

    def fn(i, n):
        k = i / n
        if step:
            idx = min(int(k * len(freqs)), len(freqs) - 1)
            fr = freqs[idx]
        else:
            fr = freqs[0] + (freqs[-1] - freqs[0]) * k
        ph[0] += fr / SR
        v = wav(2 * math.pi * ph[0]) if wav is math.sin else wav(ph[0])
        return v * env(i, n, 0.003) ** decay
    return gen(dur, fn)


def mix(*tracks):
    n = max(len(t) for t in tracks)
    return [sum(t[i] if i < len(t) else 0 for t in tracks) for i in range(n)]


write("hit", mix(thump(220, 80, 0.09, 0.8, 0.5), [0.5 * noise() * env(i, 800, 0.001) ** 3 for i in range(800)]))
write("hit_heavy", mix(thump(160, 45, 0.18, 0.7, 0.3), [0.6 * noise() * env(i, 1500, 0.001) ** 2 for i in range(1500)]))
write("swing", whoosh(0.12, False, 0.08, 0.5), 0.6)
write("dash", whoosh(0.16, True, 0.05, 0.45), 0.7)
write("throw", whoosh(0.2, False, 0.04, 0.35), 0.75)
lp = LP(0.06)
write("explosion", mix(thump(90, 30, 0.7, 1.4, 0.08), gen(0.7, lambda i, n: lp(noise()) * env(i, n, 0.003) ** 2 * 1.2)))
write("slam", mix(thump(120, 35, 0.35, 1.0, 0.12), gen(0.35, lambda i, n: noise() * 0.3 * env(i, n, 0.002) ** 4)))
write("grab", mix(tone([300, 1300], 0.16, sq, 1.2), tone([600, 2600], 0.16, math.sin, 1.0)), 0.55)
write("grab_fail", tone([320, 260, 180], 0.2, sq, 1.0, step=True), 0.5)
write("bomb_place", mix(thump(260, 120, 0.08, 0.4, 0.4), tone([1500], 0.04, math.sin)))
write("bomb_beep", tone([1800], 0.07, math.sin, 0.4), 0.5)
write("detonate", tone([1400, 0, 1900, 0], 0.16, sq, 0.3, step=True), 0.45)
write("perfect", mix(tone([660, 880, 1320, 1760], 0.36, math.sin, 0.8, step=True), tone([1320, 1760, 2640, 3520], 0.36, math.sin, 0.8, step=True)), 0.6)
write("enemy_die", mix(tone([520, 90], 0.22, sq, 1.4), [0.4 * noise() * env(i, 3000, 0.001) ** 2 for i in range(3000)]), 0.65)
write("player_hurt", mix(tone([180, 110], 0.22, sq, 1.0), thump(140, 60, 0.15, 0.6, 0.3)), 0.7)
write("ui", tone([1200, 900], 0.035, math.sin, 1.0), 0.4)
write("telegraph", tone([300, 700], 0.3, sq, 0.6), 0.35)
write("shoot", tone([1400, 300], 0.15, sq, 1.2), 0.45)
write("wave", mix(tone([392, 392, 523], 0.5, sq, 0.6, step=True), tone([196, 196, 262], 0.5, math.sin, 0.6, step=True)), 0.5)
write("win", tone([523, 659, 784, 1047], 0.6, sq, 0.5, step=True), 0.45)
write("lose", tone([392, 330, 262, 196], 0.7, sq, 0.5, step=True), 0.45)
write("zap", gen(0.3, lambda i, n: (sq(i * 0.02 + random.random() * 0.6) * 0.6 + noise() * 0.4) * env(i, n, 0.002)), 0.5)
write("sticky", mix(tone([200, 90], 0.14, math.sin, 1.0), whoosh(0.1, False, 0.2, 0.6)), 0.6)
write("mark", tone([2000, 2600], 0.12, math.sin, 1.5), 0.5)
write("dodge", whoosh(0.14, True, 0.2, 0.7), 0.5)
write("spawn", tone([200, 900], 0.25, math.sin, 1.0), 0.35)
print("ok", len(os.listdir(OUT)), "files")
