#!/usr/bin/env python3
"""Generates every sound effect and music loop for Fam Fight from code (no samples).

    python3 tools/audio/gen_audio.py          # everything
    python3 tools/audio/gen_audio.py ult      # only the ultimate sounds
    python3 tools/audio/gen_audio.py stage    # only the Backyard BBQ sounds
    python3 tools/audio/gen_audio.py nerf     # only the nerf gun sounds
    python3 tools/audio/gen_audio.py soaker   # only the water gun sounds
    python3 tools/audio/gen_audio.py groin    # only the hit-in-the-groin sounds
    python3 tools/audio/gen_audio.py guitar   # only the guitar sounds
    python3 tools/audio/gen_audio.py towel    # only the towel-snap sounds
    python3 tools/audio/gen_audio.py jan      # only Grandpa Jan's voice and motorbike sounds
    python3 tools/audio/gen_audio.py janna    # only Janna's voice and her kitty's meows
    python3 tools/audio/gen_audio.py johan    # only Johan's voice and the piano crash
    python3 tools/audio/gen_audio.py ivar     # only Ivar's voice and football sounds
    python3 tools/audio/gen_audio.py playground  # only the playground's zipline and swing sounds
    python3 tools/audio/gen_audio.py home        # only Thuis's reversing beeper and duck quacks
    python3 tools/audio/gen_audio.py soup     # only the soup slurp
    python3 tools/audio/gen_audio.py win      # only the win fanfare

Writes 16-bit mono WAVs to assets/audio/sfx/ and assets/audio/music/. Re-run it after tweaking a
sound, then open the project (or run `godot --headless --import`) so Godot re-imports the files.
Sounds with variants are named <name>_1.wav, <name>_2.wav ...; the Audio autoload picks one at random.
Needs numpy + scipy.
"""
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SFX_DIR = os.path.join(ROOT, "assets", "audio", "sfx")
MUSIC_DIR = os.path.join(ROOT, "assets", "audio", "music")
rng = np.random.default_rng(7)


# --- Building blocks ----------------------------------------------------------

def secs(d):
    return np.arange(int(SR * d)) / SR


def noise(d):
    return rng.uniform(-1, 1, int(SR * d))


def env(d, attack=0.002, decay=0.1, curve=1.0):
    """Fast attack, exponential decay (decay = time to fall to ~5%)."""
    t = secs(d)
    a = np.clip(t / max(attack, 1e-5), 0, 1)
    return a * np.exp(-3.0 * np.maximum(t - attack, 0) / decay) ** curve


def fade_tail(x, d=0.01):
    n = min(len(x), int(SR * d))
    x[-n:] *= np.linspace(1, 0, n)
    return x


def _sos(kind, fc, order=2):
    if kind == "band":
        lo, hi = fc
        return signal.butter(order, [max(lo, 20), min(hi, SR / 2 - 100)], "bandpass", fs=SR, output="sos")
    return signal.butter(order, min(fc, SR / 2 - 100), kind, fs=SR, output="sos")


def lp(x, fc, order=2):
    return signal.sosfilt(_sos("low", fc, order), x)


def hp(x, fc, order=2):
    return signal.sosfilt(_sos("high", fc, order), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(_sos("band", (lo, hi), order), x)


def sweep_lp(x, f0, f1, steps=48):
    """A low-pass whose cutoff glides from f0 to f1 (block-wise, filter state carried over)."""
    out = np.zeros_like(x)
    edges = np.linspace(0, len(x), steps + 1).astype(int)
    zi = None
    for i in range(steps):
        fc = f0 * (f1 / f0) ** (i / max(steps - 1, 1))
        sos = _sos("low", fc, 2)
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        out[edges[i]:edges[i + 1]], zi = signal.sosfilt(sos, x[edges[i]:edges[i + 1]], zi=zi)
    return out


def sweep_bp(x, f0, f1, width=0.6, steps=48):
    out = np.zeros_like(x)
    edges = np.linspace(0, len(x), steps + 1).astype(int)
    zi = None
    for i in range(steps):
        fc = f0 * (f1 / f0) ** (i / max(steps - 1, 1))
        sos = _sos("band", (fc * (1 - width / 2), fc * (1 + width / 2)), 1)
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        out[edges[i]:edges[i + 1]], zi = signal.sosfilt(sos, x[edges[i]:edges[i + 1]], zi=zi)
    return out


def phase_of(freq):
    """freq: array of Hz per sample -> phase in cycles."""
    return np.cumsum(freq) / SR


def glide(f0, f1, d, curve="exp"):
    t = np.linspace(0, 1, int(SR * d))
    if curve == "exp":
        return f0 * (f1 / f0) ** t
    return f0 + (f1 - f0) * t


def sine(freq):
    return np.sin(2 * np.pi * phase_of(freq))


def square(freq, duty=0.5):
    return np.where((phase_of(freq) % 1.0) < duty, 1.0, -1.0)


def saw(freq):
    return 2.0 * (phase_of(freq) % 1.0) - 1.0


def tri(freq):
    p = phase_of(freq) % 1.0
    return 4.0 * np.abs(p - 0.5) - 1.0


def const(f, d):
    return np.full(int(SR * d), float(f))


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def place(out, x, at):
    i = int(at * SR)
    if i >= len(out):
        return
    n = min(len(x), len(out) - i)
    out[i:i + n] += x[:n]


def soft_clip(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def reverb(x, size=0.25, wet=0.25, tail=0.6):
    """A cheap room: a few feedback combs into all-passes."""
    out_len = len(x) + int(SR * tail)
    dry = np.zeros(out_len)
    dry[:len(x)] = x
    wet_sig = np.zeros(out_len)
    for delay_ms, gain in [(29.7, 0.77), (37.1, 0.75), (41.1, 0.73), (43.7, 0.71)]:
        d = int(SR * delay_ms / 1000 * (0.6 + size))
        b = np.zeros(d + 1)
        b[0] = 1
        a = np.zeros(d + 1)
        a[0] = 1
        a[d] = -gain * (0.7 + 0.3 * size)
        wet_sig += signal.lfilter(b, a, dry)
    for delay_ms in [5.0, 1.7]:
        d = int(SR * delay_ms / 1000)
        g = 0.7
        b = np.zeros(d + 1)
        b[0] = -g
        b[d] = 1
        a = np.zeros(d + 1)
        a[0] = 1
        a[d] = -g
        wet_sig = signal.lfilter(b, a, wet_sig)
    wet_sig = lp(wet_sig, 5000)
    return dry + wet_sig * wet / 4.0


def norm(x, peak=0.9):
    m = np.max(np.abs(x))
    return x * (peak / m) if m > 0 else x


def save(path, x, peak=0.9):
    x = norm(np.asarray(x, dtype=float), peak)
    fade_tail(x, 0.005)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def sfx(name, x, peak=0.9):
    save(os.path.join(SFX_DIR, name + ".wav"), x, peak)


def midi_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


# --- Impacts ------------------------------------------------------------------

def thump(f0, f1, d, decay):
    return sine(glide(f0, f1, d)) * env(d, 0.001, decay)


def punch(variant):
    d = 0.22
    body = thump(170 + variant * 15, 55, d, 0.09)
    smack = bp(noise(d), 900, 4200) * env(d, 0.0005, 0.025)
    crunch = lp(noise(d), 1800) * env(d, 0.001, 0.06)
    return soft_clip(mix(body * 1.0, smack * 0.9, crunch * 0.5), 2.0)


def punch_heavy(variant):
    d = 0.5
    body = thump(140 + variant * 10, 38, d, 0.22)
    sub = thump(70, 32, d, 0.3)
    smack = bp(noise(d), 700, 5000) * env(d, 0.0005, 0.04)
    crunch = lp(noise(d), 2500) * env(d, 0.001, 0.12)
    x = soft_clip(mix(body, sub * 0.7, smack, crunch * 0.6), 3.0)
    return reverb(x, 0.3, 0.25, 0.4)


def kick_hit(variant):
    d = 0.3
    body = thump(120 + variant * 12, 45, d, 0.13)
    slap = bp(noise(d), 1000, 3500) * env(d, 0.0005, 0.03)
    flesh = bp(noise(d), 300, 1400) * env(d, 0.001, 0.07)
    return lp(soft_clip(mix(body * 1.2, slap * 0.45, flesh * 0.6), 2.2), 6000)


def whoosh(d, f0, f1, variant=0):
    n = noise(d)
    x = sweep_bp(n, f0 * (1 + variant * 0.07), f1 * (1 + variant * 0.07), 0.9)
    t = np.linspace(0, 1, len(x))
    shape = np.sin(np.pi * np.clip(t * 1.1, 0, 1)) ** 1.5
    return x * shape


def bonk():
    """A frying pan to the face: a ringing metal plate with inharmonic partials over a thump."""
    d = 1.3
    t = secs(d)
    partials = [(310, 1.0, 0.6), (742, 0.6, 0.45), (1195, 0.45, 0.35), (1730, 0.35, 0.25),
                (2390, 0.25, 0.18), (3120, 0.15, 0.12)]
    ring = np.zeros(len(t))
    for f, amp, dec in partials:
        wob = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t)
        ring += amp * np.sin(2 * np.pi * f * wob * t) * env(d, 0.0008, dec * 2.2)
    hit = thump(220, 60, d, 0.08)
    clang = hp(noise(d), 2000) * env(d, 0.0003, 0.03)
    x = mix(ring * 0.9, hit * 0.8, clang * 0.5)
    return reverb(soft_clip(x, 1.5), 0.4, 0.3, 0.5)


def crack():
    """A towel whip-crack: a razor-short broadband snap and a slap on skin."""
    d = 0.35
    snap = hp(noise(d), 2500) * env(d, 0.0002, 0.012)
    pop = np.zeros(int(SR * d))
    pop[0:40] = np.linspace(1, -1, 40)
    slap = bp(noise(d), 600, 3500) * env(d, 0.0005, 0.05)
    body = thump(260, 120, d, 0.05)
    return reverb(soft_clip(mix(snap * 1.3, pop * 0.8, slap * 0.8, body * 0.5), 2.5), 0.15, 0.2, 0.3)


def slap(variant):
    d = 0.25
    s = bp(noise(d), 700 + variant * 120, 4500) * env(d, 0.0004, 0.04)
    body = thump(200 + variant * 20, 90, d, 0.05)
    return soft_clip(mix(s, body * 0.6), 2.0)


def ko_boom():
    """A fighter blasting off-screen: a deep boom, a crackling explosion and a shimmer of sparkles."""
    d = 2.0
    boom = thump(90, 28, d, 0.7)
    blast = sweep_lp(noise(d), 6000, 150) * env(d, 0.002, 0.6)
    crackle = np.zeros(int(SR * d))
    for _ in range(40):
        at = rng.uniform(0.02, 0.6)
        pop = hp(noise(0.01), 1500) * env(0.01, 0.0002, 0.004) * rng.uniform(0.2, 0.6)
        place(crackle, pop, at)
    sparkle = np.zeros(int(SR * d))
    for i in range(14):
        f = rng.uniform(2200, 4200)
        tone = sine(const(f, 0.25)) * env(0.25, 0.002, 0.12)
        place(sparkle, tone * 0.12, 0.08 + i * 0.045)
    x = mix(boom * 1.0, blast * 0.8, crackle * 0.6, sparkle)
    return reverb(soft_clip(x, 2.0), 0.6, 0.4, 0.8)


def thud(d, f0, decay, noise_amt=0.5, lpf=900):
    body = thump(f0, f0 * 0.45, d, decay)
    dirt = lp(noise(d), lpf) * env(d, 0.001, decay * 0.8)
    return mix(body, dirt * noise_amt)


def wood_clunk(variant):
    """A weapon hitting the ground: a hollow wooden knock."""
    d = 0.3
    t = secs(d)
    f = 380 + variant * 60
    knock = (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 2.76 * t)) * env(d, 0.0005, 0.06)
    click = bp(noise(d), 1500, 4000) * env(d, 0.0003, 0.008)
    return lp(mix(knock, click * 0.25, thud(d, 120, 0.05, 0.3) * 0.6), 5000)


def metal_clatter():
    d = 0.6
    x = np.zeros(int(SR * d))
    for i, at in enumerate([0.0, 0.11, 0.19, 0.24]):
        t = secs(0.4)
        amp = 1.0 / (1 + i * 0.8)
        ring = sum(np.sin(2 * np.pi * f * t) * a for f, a in [(520, 1), (1310, 0.5), (2210, 0.3)])
        place(x, ring * env(0.4, 0.0005, 0.12) * amp, at)
    return reverb(x, 0.2, 0.2, 0.3)


# --- Movement -----------------------------------------------------------------

def jump(variant):
    d = 0.2
    puff = whoosh(d, 500, 1600, variant) * 0.7
    tone = square(glide(260 + variant * 30, 520 + variant * 40, d), 0.25) * env(d, 0.003, 0.09)
    return mix(puff, lp(tone, 2500) * 0.25)


def double_jump():
    d = 0.25
    puff = whoosh(d, 900, 3200) * 0.6
    tone = square(glide(420, 980, d), 0.25) * env(d, 0.003, 0.1)
    return mix(puff, lp(tone, 3000) * 0.25)


def land(heavy):
    d = 0.35 if heavy else 0.18
    x = thud(d, 95 if heavy else 130, 0.14 if heavy else 0.05, 0.8, 700 if heavy else 1200)
    if heavy:
        x = mix(x, lp(noise(d), 500) * env(d, 0.005, 0.2) * 0.6)
    return x


def footstep(variant):
    d = 0.08
    return mix(thud(d, 150 + variant * 25, 0.02, 0.6, 1600))


def throw(variant):
    return whoosh(0.3, 700, 2600, variant)


# --- Pickups / weapons ----------------------------------------------------------

def blip_seq(notes, step, wave="square", duty=0.25, decay=0.08, tail=0.15):
    d = step * len(notes) + tail
    out = np.zeros(int(SR * d))
    for i, m in enumerate(notes):
        if m is None:
            continue
        nd = step + tail
        f = const(midi_hz(m), nd)
        osc = square(f, duty) if wave == "square" else (tri(f) if wave == "tri" else sine(f))
        place(out, osc * env(nd, 0.002, decay), i * step)
    return lp(out, 6000)


def pickup():
    return blip_seq([72, 79, 84], 0.05, decay=0.06)


def weapon_fall():
    """A whistle falling from the sky as a weapon drops in."""
    d = 0.9
    f = glide(2400, 700, d)
    vib = 1 + 0.01 * np.sin(2 * np.pi * 7 * secs(d))
    tone = sine(f * vib) * np.linspace(0.3, 1, int(SR * d)) * env(d, 0.05, 1.2)
    return mix(tone * 0.6, bp(noise(d), 1500, 3500) * 0.05)


def pan_swing():
    return whoosh(0.35, 250, 1100)


def towel_swing():
    return whoosh(0.28, 900, 3800)


# --- Voices (formant synthesis) ------------------------------------------------

VOWELS = {
    "a": (800, 1150, 2900),
    "e": (450, 2100, 2800),
    "i": (300, 2300, 3000),
    "o": (480, 850, 2600),
    "u": (330, 750, 2400),
    "uh": (600, 1200, 2500),
}


def voice(pitch, pitch_end, d, vowel_from, vowel_to, breath=0.15, rough=0.0, scale=1.0):
    """A cartoon grunt: a buzzy glottal pulse through three formant filters gliding between vowels."""
    n = int(SR * d)
    t = np.linspace(0, 1, n)
    f0 = pitch * (pitch_end / pitch) ** (t ** 0.7)
    f0 *= 1 + 0.02 * rng.standard_normal(n).cumsum() / np.sqrt(np.arange(1, n + 1)) * 0.3
    src = saw(f0) + 0.4 * square(f0, 0.3)
    if rough:
        src *= 1 + rough * np.sin(2 * np.pi * 70 * secs(d))
    src = mix(src, noise(d) * breath)
    va = np.array(VOWELS[vowel_from]) * scale
    vb = np.array(VOWELS[vowel_to]) * scale
    steps = 24
    out = np.zeros(n)
    edges = np.linspace(0, n, steps + 1).astype(int)
    zis = [None, None, None]
    for s in range(steps):
        k = s / (steps - 1)
        seg = src[edges[s]:edges[s + 1]]
        acc = np.zeros(len(seg))
        for j, (amp, bw) in enumerate([(1.0, 0.35), (0.55, 0.22), (0.3, 0.15)]):
            fc = va[j] + (vb[j] - va[j]) * k
            sos = _sos("band", (fc * (1 - bw / 2), fc * (1 + bw / 2)), 1)
            if zis[j] is None:
                zis[j] = np.zeros((sos.shape[0], 2))
            y, zis[j] = signal.sosfilt(sos, seg, zi=zis[j])
            acc += y * amp
        out[edges[s]:edges[s + 1]] = acc
    shape = np.clip(t / 0.06, 0, 1) * np.clip((1 - t) / 0.35, 0, 1) ** 1.3
    return out * shape


def hurt_voices():
    # Kai: teen yelps.
    sfx("voice_kai_1", voice(330, 420, 0.22, "a", "a", scale=1.1))
    sfx("voice_kai_2", voice(300, 250, 0.25, "o", "u", scale=1.1))
    sfx("voice_kai_3", voice(360, 470, 0.18, "e", "i", scale=1.1))
    # Chris: dad grunts.
    sfx("voice_chris_1", voice(120, 85, 0.28, "u", "u", breath=0.25, rough=0.3))
    sfx("voice_chris_2", voice(135, 95, 0.3, "o", "uh", breath=0.25, rough=0.3))
    sfx("voice_chris_3", voice(110, 80, 0.35, "uh", "u", breath=0.3, rough=0.4))
    # Philas: scolding shouts.
    sfx("voice_philas_1", voice(260, 300, 0.24, "e", "i", scale=1.15))
    sfx("voice_philas_2", voice(280, 230, 0.26, "a", "i", scale=1.15))
    sfx("voice_philas_3", voice(250, 320, 0.2, "o", "e", scale=1.15))
    # Snowball (for later): meow / hiss.
    sfx("voice_snowball_1", voice(650, 500, 0.35, "i", "u", breath=0.05, scale=1.5))
    sfx("voice_snowball_2", hp(noise(0.4), 2500) * env(0.4, 0.02, 0.3))
    # Big launches: a long falling "waaah".
    sfx("voice_kai_launch", voice(420, 230, 0.6, "a", "a", scale=1.1))
    sfx("voice_chris_launch", voice(160, 90, 0.65, "o", "a", breath=0.25, rough=0.3))
    sfx("voice_philas_launch", voice(340, 200, 0.6, "a", "e", scale=1.15))
    # The groin snap: a strangled squeak.
    sfx("oof", voice(500, 900, 0.3, "i", "i", breath=0.1, scale=1.2))


def taunt_sounds():
    global rng
    rng = np.random.default_rng(140)
    # Kai: one "na" (a G). The game plays it at different pitches for "na na na-na na".
    sfx("taunt_kai", voice(392, 385, 0.23, "e", "a", breath=0.08, scale=1.2))
    # Chris: a cloth squeaking over something shiny.
    d = 0.17
    f = 900 + 700 * np.sin(np.pi * np.linspace(0, 1, int(SR * d))) ** 2
    sfx("squeak", (sine(f) + 0.3 * square(f, 0.4)) * env(d, 0.02, 0.09), 0.5)
    # Chris's head gleaming: "ting!"
    ting = np.zeros(int(SR * 1.1))
    for k, a in [(1, 1.0), (2.76, 0.5), (5.4, 0.25)]:
        ting += a * sine(const(2093 * k, 1.1)) * env(1.1, 0.001, 0.35 / k ** 0.5)
    sfx("ting", ting, 0.6)
    # Janna: "mwah!": lips smacking, then a little "ah".
    kiss = np.zeros(int(SR * 0.42))
    suck = sine(glide(700, 2300, 0.12)) * env(0.12, 0.08, 0.05)
    kiss[:len(suck)] += 0.5 * suck
    pop = bp(noise(0.03), 900, 4000) * env(0.03, 0.001, 0.01)
    at = int(SR * 0.12)
    kiss[at:at + len(pop)] += pop
    ah = voice(400, 330, 0.26, "u", "a", breath=0.25, scale=1.2)
    at = int(SR * 0.14)
    kiss[at:at + len(ah)] += 0.8 * ah
    sfx("taunt_janna", kiss, 0.75)
    # Johan: a big yawn, up and then all the way down.
    up = voice(135, 210, 0.45, "uh", "a", breath=0.35)
    down = voice(205, 95, 1.0, "a", "u", breath=0.4)
    yawn = np.zeros(int(SR * 1.3))
    yawn[:len(up)] += up
    at = int(SR * 0.28)
    yawn[at:at + len(down)] += down[:len(yawn) - at]
    sfx("taunt_johan", yawn, 0.8)


# --- Snowball (the cat) ---------------------------------------------------------

def scratch():
    """Three quick claw rakes: raspy high noise strokes over a light skin slap."""
    d = 0.3
    out = np.zeros(int(SR * d))
    for i in range(3):
        n = 0.06
        stroke = sweep_bp(noise(n), 2500 + i * 300, 6500, 0.5) * env(n, 0.004, 0.05)
        place(out, stroke * (1.0 - i * 0.15), 0.045 * i)
    s = bp(noise(d), 900, 4000) * env(d, 0.0005, 0.03)
    return soft_clip(mix(out * 1.2, s * 0.35), 1.8)


def bite():
    """A chomp: two teeth clicks and a crunchy squish."""
    d = 0.3
    out = np.zeros(int(SR * d))
    for at, f in ((0.0, 3200), (0.05, 2600)):
        click = bp(noise(0.03), f * 0.7, f * 1.5) * env(0.03, 0.0003, 0.012)
        place(out, click, at)
    crunch = bp(noise(d), 400, 2200) * env(d, 0.002, 0.09)
    body = thump(220, 110, d, 0.05)
    return soft_clip(mix(out * 1.3, crunch * 0.6, body * 0.4), 2.0)


def swipe():
    """A small, fast paw swish."""
    return whoosh(0.1, 1600, 5000)


def hiss():
    """A short angry hiss before the bite."""
    d = 0.22
    return bp(noise(d), 3000, 9000) * env(d, 0.015, 0.16)


def cat_sounds():
    sfx("scratch", scratch())
    sfx("bite", bite())
    sfx("swipe", swipe(), 0.5)
    sfx("hiss", hiss(), 0.45)


# --- UI / announcer stingers ---------------------------------------------------

def bell():
    """A boxing ring bell: two dings."""
    d = 1.8
    t = secs(1.5)
    partials = [(1050, 1.0, 1.4), (2680, 0.5, 0.8), (4200, 0.25, 0.5), (5320, 0.15, 0.35)]
    ding = sum(a * np.sin(2 * np.pi * f * t) * env(1.5, 0.0005, dec) for f, a, dec in partials)
    ding = mix(ding, hp(noise(1.5), 4000) * env(1.5, 0.0002, 0.01) * 0.5)
    out = np.zeros(int(SR * d))
    place(out, ding, 0.0)
    place(out, ding * 0.9, 0.22)
    return reverb(out, 0.5, 0.25, 0.6)


def chord_stab(notes, d, cutoff=2500):
    out = np.zeros(int(SR * d))
    for m in notes:
        f = const(midi_hz(m), d)
        detune = const(midi_hz(m) * 1.006, d)
        out += saw(f) + saw(detune)
    out = sweep_lp(out, cutoff * 2, cutoff * 0.3) * env(d, 0.005, d * 0.6)
    return out


def fight_stinger():
    """'FIGHT!': a brass-ish stab with a crash."""
    d = 1.4
    stab = chord_stab([45, 57, 64, 69, 72, 76], d, 3000)
    crash = hp(noise(d), 3000) * env(d, 0.001, 0.8)
    hit = thump(150, 45, d, 0.2)
    return reverb(soft_clip(mix(stab * 0.35, crash * 0.4, hit * 0.8), 1.6), 0.5, 0.3, 0.6)


def round_whoosh():
    d = 0.7
    up = whoosh(d, 300, 4000) * 0.8
    tone = lp(saw(glide(110, 220, d)), 1200) * env(d, 0.25, 0.5) * 0.3
    return mix(up, tone)


def countdown_tick():
    return blip_seq([84], 0.08, "square", 0.5, 0.06, 0.1)


def supersaw(notes, d, voices=7, spread=0.012):
    """A wide, modern synth chord: several detuned saws per note."""
    n = int(SR * d)
    x = np.zeros(n)
    for m in notes:
        for v in range(voices):
            x += saw(np.full(n, midi_hz(m) * (1 + spread * (v / (voices - 1) - 0.5))))
    return x / (len(notes) * voices) * 3


def win_fanfare():
    """A chiptune "doo-doo-doo-DOO!" over a supersaw chord with a light kick and clap, ending on a cartoon
    boing. Kept light on the bass."""
    global rng
    saved, rng = rng, np.random.default_rng(99)   # own seed, so the other sounds' noise stays the same
    d = 2.8
    out = np.zeros(int(SR * d))
    step = 0.1
    for at, m, n in [(0, 72, 1), (1, 74, 1), (2, 76, 1), (3, 79, 1), (5, 76, 1), (6, 84, 6)]:
        dd = step * n
        place(out, square(const(midi_hz(m), dd), 0.25) * env(dd, 0.002, dd * 1.2) * 0.25, at * step)
        place(out, square(const(midi_hz(m + 12) * 1.003, dd), 0.125) * env(dd, 0.002, dd) * 0.08, at * step)
    fin = 6 * step
    place(out, lp(supersaw([60, 64, 67, 72], 1.2), 4000) * env(1.2, 0.003, 1.0) * 0.35, fin)
    # a short, tight kick (no boom) on three beats, a clap on the second
    kt = secs(0.25)
    kick = mix(sine(110 + 220 * np.exp(-kt / 0.015)) * np.exp(-kt / 0.05),
               hp(noise(0.01), 2500) * env(0.01, 0.0005, 0.008) * 0.5) * 0.6
    for k in range(3):
        place(out, kick * (0.8 if k else 1.0), fin + k * 0.25)
    clap = np.zeros(int(SR * 0.3))
    for i, a in enumerate([0.6, 0.8, 1.0]):
        place(clap, bp(noise(0.25), 900, 5000) * env(0.25, 0.001, 0.02 if i < 2 else 0.18) * a, i * 0.011)
    place(out, clap * 0.8, fin + 0.25)
    # the closing boing: a sine springing up with a wobble
    bd = 0.4
    bt = secs(bd)
    bf = 220 + 440 * (1 - np.exp(-bt / 0.06)) + 60 * np.sin(2 * np.pi * 14 * bt) * np.exp(-bt / 0.2)
    place(out, (sine(bf) * env(bd, 0.002, bd) + 0.3 * tri(bf * 2) * env(bd, 0.002, bd * 0.6)) * 0.35, fin + 0.75)
    rng = saved
    return hp(reverb(soft_clip(out, 1.2), 0.4, 0.25, 0.4), 200)


def draw_jingle():
    step = 0.16
    return reverb(blip_seq([67, 66, 65, 64], step, "square", 0.5, 0.25, 0.4), 0.4, 0.3, 0.5)


def ui_move():
    return blip_seq([79], 0.04, "square", 0.25, 0.03, 0.05)


def ui_confirm():
    return blip_seq([72, 76, 79, 84], 0.045, "square", 0.25, 0.08, 0.15)


def ui_back():
    return blip_seq([72, 65], 0.06, "square", 0.25, 0.06, 0.1)


def ui_join():
    return blip_seq([67, 72], 0.06, "square", 0.5, 0.08, 0.15)


def ui_start():
    return reverb(mix(blip_seq([60, 64, 67, 72, 76, 79, 84], 0.04, "square", 0.25, 0.1, 0.3),
                      chord_stab([48, 60, 64, 67], 1.0, 2500) * 0.15), 0.4, 0.3, 0.5)


def sparkle():
    d = 0.6
    out = np.zeros(int(SR * d))
    for i in range(6):
        f = midi_hz(88 + [0, 4, 7, 12, 7, 12][i])
        place(out, sine(const(f, 0.2)) * env(0.2, 0.001, 0.1) * 0.5, i * 0.04)
    return reverb(out, 0.3, 0.3, 0.4)


def dizzy():
    """Birdies tweeting round the head of a stunned fighter."""
    d = 0.8
    out = np.zeros(int(SR * d))
    for i in range(4):
        f = glide(2600, 3400, 0.08) if i % 2 == 0 else glide(3200, 2500, 0.08)
        place(out, sine(f) * env(0.08, 0.005, 0.06) * 0.6, i * 0.17)
    return out


# --- Ultimates -------------------------------------------------------------------

def ult_ready():
    """The meter is full: a rising shimmer of bells."""
    d = 0.9
    out = np.zeros(int(SR * d))
    for i, m in enumerate([76, 79, 83, 88, 91]):
        f = const(midi_hz(m), 0.5)
        place(out, (sine(f) + 0.3 * tri(f * 2)) * env(0.5, 0.002, 0.3) * 0.45, i * 0.055)
    return reverb(out, 0.4, 0.35, 0.6)


def ult_start():
    """The super-freeze: a reversed swell into a big orchestral-ish hit and a crash."""
    d = 1.6
    swell = sweep_lp(noise(0.4), 300, 9000) * np.linspace(0, 1, int(SR * 0.4)) ** 2
    out = np.zeros(int(SR * d))
    place(out, swell * 0.6, 0.0)
    stab = chord_stab([38, 50, 57, 62, 66, 69], 1.2, 3500)
    hit = thump(120, 35, 1.2, 0.35)
    crash = hp(noise(1.2), 3500) * env(1.2, 0.001, 0.7)
    place(out, mix(stab * 0.4, hit * 0.9, crash * 0.35), 0.4)
    return reverb(soft_clip(out, 1.8), 0.6, 0.35, 0.7)


def thunder():
    """A lightning strike: a razor crack straight into a rolling rumble."""
    d = 2.2
    crack_ = hp(noise(d), 2000) * env(d, 0.0002, 0.03)
    snap = bp(noise(d), 800, 6000) * env(d, 0.001, 0.12)
    rumble = sweep_lp(noise(d), 900, 80) * env(d, 0.02, 1.4)
    wobble = 1 + 0.5 * np.sin(2 * np.pi * 3.3 * secs(d)) * np.linspace(1, 0, int(SR * d))
    boom = thump(70, 30, d, 0.8)
    x = mix(crack_ * 1.2, snap * 0.8, rumble * wobble * 1.4, boom * 0.8)
    return reverb(soft_clip(x, 2.0), 0.7, 0.4, 0.8)


def zap():
    """An electric crackle: buzzing square bursts and sparks."""
    d = 0.5
    t = secs(d)
    buzz = square(const(120, d), 0.5) * (np.sin(2 * np.pi * 37 * t) > 0) * env(d, 0.002, 0.3)
    out = np.zeros(int(SR * d))
    for _ in range(24):
        at = rng.uniform(0.0, 0.4)
        pop = hp(noise(0.008), 3000) * env(0.008, 0.0002, 0.003) * rng.uniform(0.3, 0.9)
        place(out, pop, at)
    return soft_clip(mix(lp(buzz, 4000) * 0.4, out), 1.6)


def sneeze_build():
    """Chris winding up the dad sneeze: three wheezy "ah"s, each higher and louder, with a sharp breath in."""
    d = 1.1
    out = np.zeros(int(SR * d))
    for i, (p0, p1, dur, at, amp) in enumerate([(150, 175, 0.22, 0.0, 0.45), (175, 210, 0.22, 0.33, 0.6),
                                                (205, 290, 0.38, 0.66, 0.9)]):
        ah = voice(p0, p1, dur, "a", "a" if i < 2 else "uh", breath=0.5, rough=0.15)
        gasp = bp(noise(0.12), 1500, 5000) * env(0.12, 0.08, 0.03) * 0.35
        place(out, gasp, max(0.0, at - 0.1))
        place(out, ah * amp, at)
    return out


def sneeze():
    """CHOO! A huge nasal burst that cracks into a sonic boom, with a whistling wind tail."""
    d = 2.0
    choo = voice(260, 140, 0.32, "i", "u", breath=1.2, rough=0.4)
    spray = hp(noise(0.35), 2500) * env(0.35, 0.002, 0.18)
    crack_ = hp(noise(d), 1800) * env(d, 0.0003, 0.04)
    boom = thump(85, 24, d, 0.9)
    wind = sweep_bp(noise(d), 3500, 400, 0.8) * env(d, 0.05, 1.1)
    out = np.zeros(int(SR * d))
    place(out, choo * 1.1, 0.0)
    place(out, spray * 0.7, 0.0)
    place(out, mix(crack_ * 0.9, boom * 1.3, wind * 0.6)[: int(SR * (d - 0.06))], 0.06)
    return reverb(soft_clip(out, 2.4), 0.6, 0.35, 0.7)


def sniff():
    """Two little sniffs after the sneeze."""
    out = np.zeros(int(SR * 0.45))
    for at in (0.0, 0.2):
        place(out, bp(noise(0.12), 1200, 5000) * env(0.12, 0.04, 0.05) * 0.6, at)
    return out


def fuse():
    """Kai's BOOM: the fuse catching, a fizzing hiss that crackles."""
    d = 1.2
    fizz = bp(noise(d), 2500, 9000) * env(d, 0.03, 1.0)
    out = np.zeros(int(SR * d))
    for _ in range(30):
        pop = hp(noise(0.006), 4000) * env(0.006, 0.0002, 0.002) * rng.uniform(0.2, 0.7)
        place(out, pop, rng.uniform(0.0, 1.1))
    strike = bp(noise(0.08), 1500, 6000) * env(0.08, 0.001, 0.05)
    place(out, strike * 0.8, 0.0)
    return mix(fizz * 0.5, out)


def fuse_tick():
    """One tick of the countdown: a dry wooden tock."""
    return mix(blip_seq([86], 0.04, "square", 0.5, 0.02, 0.03) * 0.6,
               bp(noise(0.05), 1200, 3500) * env(0.05, 0.0005, 0.015) * 0.6)


def kaboom():
    """The crate going off: a crack, a huge low boom, debris raining down."""
    d = 2.4
    crack_ = hp(noise(d), 1500) * env(d, 0.0003, 0.05)
    boom = thump(90, 22, d, 1.0)
    roar = sweep_lp(noise(d), 2500, 120) * env(d, 0.005, 1.2)
    debris = np.zeros(int(SR * d))
    for i in range(14):
        f = rng.uniform(600, 1800)
        knock = bp(noise(0.04), f * 0.6, f * 1.4) * env(0.04, 0.0005, 0.02) * rng.uniform(0.15, 0.4)
        place(debris, knock, 0.3 + rng.uniform(0.0, 1.4))
    x = mix(crack_ * 1.0, boom * 1.3, roar * 1.1, debris)
    return reverb(soft_clip(x, 2.6), 0.7, 0.35, 0.8)


def roar():
    """The snow tiger: a big growl rising into a roar."""
    d = 1.1
    t = secs(d)
    growl = voice(85, 140, d, "uh", "a", breath=0.5, rough=0.8, scale=0.7)
    rumble = lp(noise(d), 400) * (1 + 0.6 * np.sin(2 * np.pi * 28 * t)) * env(d, 0.08, 0.8)
    return reverb(soft_clip(mix(growl * 1.2, rumble * 0.5), 2.0), 0.4, 0.25, 0.6)


def frost_poof():
    """A soft burst of snow with an icy shimmer."""
    d = 0.8
    puff = sweep_lp(noise(d), 4000, 500) * env(d, 0.01, 0.35)
    out = np.zeros(int(SR * d))
    for i, m in enumerate([93, 98, 100, 105]):
        f = const(midi_hz(m), 0.35)
        place(out, (sine(f) + 0.3 * tri(f * 2)) * env(0.35, 0.002, 0.2) * 0.2, 0.05 + i * 0.04)
    return reverb(mix(puff * 0.8, out), 0.4, 0.3, 0.5)


def ult_voices():
    # Battle cries for the super-freeze.
    sfx("ult_voice_kai", voice(360, 260, 0.5, "a", "u", scale=1.1))              # "BOOM!"
    sfx("ult_voice_chris", voice(130, 210, 0.6, "uh", "a", breath=0.6, rough=0.2))  # a big "aaah..." breath in
    sfx("ult_voice_philas", voice(280, 380, 0.55, "e", "a", scale=1.15))         # the mom shout
    sfx("ult_voice_snowball", mix(voice(700, 1100, 0.45, "i", "a", breath=0.05, scale=1.5),
                                  hp(noise(0.45), 3000) * env(0.45, 0.01, 0.3) * 0.3))   # a yowl calling for backup


def ult_sounds():
    global rng
    rng = np.random.default_rng(11)   # its own seed, so running just these gives the same sounds
    sfx("ult_ready", ult_ready(), 0.6)
    sfx("ult_start", ult_start(), 0.9)
    sfx("thunder", thunder(), 0.95)
    sfx("zap", zap(), 0.6)
    ult_voices()
    sfx("fuse", fuse(), 0.5)
    sfx("fuse_tick", fuse_tick(), 0.45)
    sfx("kaboom", kaboom(), 0.95)
    sfx("roar", roar(), 0.85)
    sfx("frost_poof", frost_poof(), 0.55)
    sfx("sneeze_build", sneeze_build(), 0.7)
    sfx("sneeze", sneeze(), 0.95)
    sfx("sniff", sniff(), 0.45)


# --- Stage sounds (Backyard BBQ) ------------------------------------------------

def boing():
    """A trampoline: a springy pitch bend over a soft canvas thump."""
    d = 0.55
    t = secs(d)
    f = 180 * (1 + 1.4 * np.exp(-t * 9)) * (1 + 0.08 * np.sin(2 * np.pi * 14 * t) * np.exp(-t * 4))
    spring = sine(f) * env(d, 0.003, 0.45) + square(f * 2, 0.3) * env(d, 0.002, 0.15) * 0.15
    thump_ = thump(120, 50, d, 0.12)
    return mix(spring * 0.8, thump_ * 0.7)


def splash():
    """A fighter dropping into the pool: a slap on the water, a hiss of spray and a few bloops."""
    d = 1.0
    slap_ = bp(noise(d), 400, 3500) * env(d, 0.001, 0.06)
    spray = sweep_bp(noise(d), 5000, 1200, 0.9) * env(d, 0.01, 0.55)
    bloops = np.zeros(int(SR * d))
    for i in range(6):
        f = rng.uniform(500, 1300)
        place(bloops, sine(glide(f, f * 2.2, 0.07)) * env(0.07, 0.002, 0.05) * 0.3, 0.08 + i * 0.07)
    return reverb(mix(slap_ * 0.9, spray * 0.7, bloops), 0.3, 0.2, 0.4)


def sizzle():
    """Touching the hot grill: a sharp sear and a crackling hiss."""
    d = 0.9
    sear = hp(noise(d), 2500) * env(d, 0.002, 0.7)
    out = np.zeros(int(SR * d))
    for _ in range(30):
        at = rng.uniform(0.0, 0.75)
        place(out, hp(noise(0.006), 4000) * env(0.006, 0.0002, 0.002) * rng.uniform(0.3, 1.0), at)
    tss = bp(noise(d), 300, 1200) * env(d, 0.001, 0.08)
    return mix(sear * 0.5, out * 0.8, tss * 0.6)


def stage_sounds():
    global rng
    rng = np.random.default_rng(23)
    sfx("boing", boing(), 0.7)
    sfx("splash", splash(), 0.8)
    sfx("sizzle", sizzle(), 0.6)


def zip_whirr():
    """A trolley running down a steel cable: the pulleys' rising whine over a rumbling hiss, swelling and fading."""
    d = 0.45
    t = secs(d)
    swell = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.5
    hiss = bp(noise(d), 1800, 6000) * 0.35
    rumble = lp(noise(d), 260) * 1.4
    whine = (sine(glide(900, 1250, d)) + 0.4 * sine(glide(1800, 2500, d))) * 0.22
    flutter = 1 + 0.35 * np.sin(2 * np.pi * 38 * t)
    return mix(hiss * flutter, rumble, whine) * swell


def chain_creak():
    """A swing's chains and hooks at the turn: a short squeaky metal creak."""
    d = 0.32
    t = secs(d)
    f = 520 * (1 + 0.25 * np.sin(2 * np.pi * 3 * t)) + 140 * np.sin(2 * np.pi * 23 * t)
    squeak = bp(saw(f) * env(d, 0.03, 0.18), 700, 3500)
    rattle = hp(noise(d), 4000) * env(d, 0.001, 0.05) * 0.25
    return reverb(mix(squeak * 0.6, rattle), 0.1, 0.12, 0.2)


def car_beep():
    """A small car's reversing beeper: three short square-ish beeps at about 1.1 kHz."""
    d = 0.9
    out = np.zeros(len(secs(d)))
    for k in range(3):
        b = 0.12
        tone = (sine(const(1100, b)) + 0.3 * square(const(1100, b))) * env(b, 0.004, 0.11, 0.6)
        place(out, tone * 0.6, k * 0.3)
    return out


def quack(variant):
    """A duck: a nasal, buzzy 'kwak' with a falling pitch."""
    d = 0.22 + 0.04 * variant
    f0 = [520, 470, 560][variant]
    tone = saw(glide(f0, f0 * 0.62, d)) * env(d, 0.01, d * 0.8, 0.7)
    nasal = bp(tone, 900, 2600) * 1.4 + bp(tone, 300, 700) * 0.6
    return soft_clip(nasal, 1.6)


def home_sounds():
    global rng
    rng = np.random.default_rng(91)
    sfx("car_beep", car_beep(), 0.55)
    for v in range(3):
        sfx("quack_%d" % (v + 1), quack(v), 0.6)


def playground_sounds():
    global rng
    rng = np.random.default_rng(83)
    sfx("zip_whirr", zip_whirr(), 0.6)
    sfx("chain_creak", chain_creak(), 0.5)


def nerf_shot(variant):
    """A foam blaster: a spring-loaded plunger 'fwump' (a short air puff and a hollow plastic knock)."""
    d = 0.22
    puff = bp(noise(d), 500 + variant * 80, 2600) * env(d, 0.001, 0.045)
    knock = thump(520 + variant * 40, 260, d, 0.035)
    spring = sine(glide(1400 + variant * 90, 2300, d)) * env(d, 0.001, 0.02) * 0.25
    return reverb(soft_clip(mix(puff * 1.1, knock * 0.9, spring), 1.6), 0.12, 0.15, 0.25)


def dart_hit(variant):
    """A foam dart landing: a soft 'pap' and the suction cup's little rubbery 'thwock'."""
    d = 0.18
    pap = bp(noise(d), 900, 3200) * env(d, 0.0005, 0.02)
    cup = sine(glide(900 + variant * 70, 420, d)) * env(d, 0.001, 0.04)
    return soft_clip(mix(pap * 0.7, cup), 1.4)


def nerf_sounds():
    global rng
    rng = np.random.default_rng(31)
    for i in range(1, 4):
        sfx(f"nerf_shot_{i}", nerf_shot(i), 0.7)
        sfx(f"dart_hit_{i}", dart_hit(i), 0.6)


def slurp():
    """Three wet gulps: a rising, fluttering slurp, each with a low swallow at the end."""
    global rng
    saved, rng = rng, np.random.default_rng(31)   # own seed, so the other sounds' noise stays the same
    out = np.zeros(int(SR * 0.8))
    for k in range(3):
        d = 0.2
        t = secs(d)
        suck = lp(noise(d), 1100) * (1 - t / d) + hp(lp(noise(d), 3200), 900) * (t / d)
        suck *= (0.6 + 0.4 * np.sin(2 * np.pi * (28 + 6 * k) * t)) * np.sin(np.pi * t / d) ** 0.7
        at = int(SR * k * 0.26)
        out[at:at + len(suck)] += suck
        g = secs(0.07)
        gulp = np.sin(2 * np.pi * (300 * g - 1300 * g ** 2)) * np.sin(np.pi * g / 0.07)
        at += int(SR * 0.17)
        out[at:at + len(gulp)] += 0.8 * gulp
    rng = saved
    return fade_tail(out)


def soaker_spray(variant):
    """A slice of a water gun's stream: a pressurised hiss that fades in and out, so slices overlap into one."""
    d = 0.36
    t = secs(d)
    swell = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 0.7
    hiss = bp(noise(d), 1800 + variant * 150, 7000)
    body = bp(noise(d), 500, 1500) * 0.5
    patter = hp(noise(d), 3000) * (0.5 + 0.5 * np.sin(2 * np.pi * (31 + variant * 3) * t)) * 0.4
    return mix(hiss, body, patter) * swell


def soaker_empty():
    """An empty water gun: a wet, sputtering wheeze and a last drip."""
    d = 0.55
    out = np.zeros(int(SR * d))
    for i, at in enumerate([0.0, 0.07, 0.13, 0.22]):
        b = 0.07
        place(out, bp(noise(b), 350, 1600 - i * 200) * env(b, 0.004, 0.05) * (1.0 - i * 0.18), at)
    place(out, sine(glide(700, 1500, 0.06)) * env(0.06, 0.002, 0.045) * 0.5, 0.42)
    return soft_clip(out, 1.5)


def soaker_fill(variant):
    """Water glugging into the tank: a few round bubbles."""
    d = 0.32
    out = bp(noise(d), 500, 1800) * env(d, 0.03, 0.25) * 0.12
    for i in range(3):
        f = 330 + 60 * i + 40 * variant
        place(out, sine(glide(f, f * 1.7, 0.08)) * env(0.08, 0.004, 0.07), i * 0.09)
    return out


def freeze():
    """Water freezing solid in an instant: a rush of crackles running up into a glassy ring."""
    d = 0.8
    out = np.zeros(int(SR * d))
    for i in range(26):
        at = 0.32 * (i / 26) ** 0.7
        c = 0.02
        place(out, hp(noise(c), 2500) * env(c, 0.0003, 0.008) * rng.uniform(0.3, 0.9), at)
    creak = sine(glide(500, 2400, 0.35)) * env(0.35, 0.1, 0.25) * 0.25
    place(out, creak, 0.0)
    for f, a in [(2093, 0.4), (3136, 0.28), (4699, 0.16)]:
        place(out, sine(const(f, 0.45)) * env(0.45, 0.002, 0.3) * a, 0.33)
    return reverb(out, 0.3, 0.25, 0.4)


def ice_break():
    """A block of ice bursting: a hard crack, then chunks tinkling on the floor."""
    d = 0.8
    snap = bp(noise(d), 1200, 7000) * env(d, 0.0004, 0.05) + thump(260, 90, d, 0.05) * 0.7
    out = np.zeros(int(SR * d))
    for _ in range(14):
        f = rng.uniform(1800, 5200)
        b = 0.12
        place(out, sine(const(f, b)) * env(b, 0.0005, 0.05) * rng.uniform(0.1, 0.35), rng.uniform(0.04, 0.5))
    return reverb(mix(snap, out), 0.25, 0.2, 0.3)


def soaker_sounds():
    global rng
    rng = np.random.default_rng(101)
    for i in range(1, 4):
        sfx(f"soaker_spray_{i}", soaker_spray(i), 0.5)
    sfx("soaker_empty", soaker_empty(), 0.6)
    for i in range(1, 3):
        sfx(f"soaker_fill_{i}", soaker_fill(i), 0.55)
    sfx("freeze", freeze(), 0.65)
    sfx("ice_break", ice_break(), 0.7)


# --- A hit in the groin ------------------------------------------------------------

def nut_ding():
    """The cartoon 'DING!' of a hit below the belt: a bright little triangle ping that rings on."""
    t = secs(1.2)
    partials = [(1870, 1.0, 1.0), (4710, 0.45, 0.6), (7360, 0.2, 0.35), (2810, 0.25, 0.7)]
    ding = sum(a * np.sin(2 * np.pi * f * t + 0.3 * np.sin(2 * np.pi * 5.5 * t)) * env(1.2, 0.0004, dec)
               for f, a, dec in partials)
    ding = mix(ding, hp(noise(1.2), 5000) * env(1.2, 0.0002, 0.008) * 0.6)
    return reverb(ding, 0.35, 0.2, 0.5)


def nut_squeal(pitch, d, vowel):
    """A strangled falsetto 'eeeeee!': a squeak that leaps up an octave and wavers there, shaking."""
    n = int(SR * d)
    t = np.linspace(0, 1, n)
    f0 = pitch * (1 + np.clip(t / 0.12, 0, 1)) * (1 + 0.035 * np.sin(2 * np.pi * 9 * t * d)) * (1 - 0.12 * t ** 3)
    src = saw(f0) * 0.6 + square(f0, 0.2) * 0.4
    src = mix(src, noise(d) * 0.12)
    f1, f2, f3 = VOWELS[vowel]
    out = bp(src, f1 * 1.4 * 0.8, f1 * 1.4 * 1.2) + 0.7 * bp(src, f2 * 1.2 * 0.85, f2 * 1.2 * 1.15) \
        + 0.3 * bp(src, f3 * 0.9, f3 * 1.1)
    shape = np.clip(t / 0.03, 0, 1) * np.clip((1 - t) / 0.25, 0, 1) ** 1.2 * (1 + 0.25 * np.sin(2 * np.pi * 6 * t * d))
    return out * shape


def slide_whistle_down():
    """A slide whistle sliding all the way down, as the hurt fighter keels over."""
    d = 0.9
    t = secs(d)
    f = 1500 * (260 / 1500) ** ((t / d) ** 1.4) * (1 + 0.025 * np.sin(2 * np.pi * 7 * t))
    tone = sine(f) + 0.15 * sine(f * 2) + lp(noise(d), 3000) * 0.04
    return tone * np.clip(t / 0.02, 0, 1) * np.clip((d - t) / 0.15, 0, 1)


def groin_sounds():
    global rng
    rng = np.random.default_rng(43)
    sfx("nut_ding", nut_ding(), 0.75)
    sfx("nut_squeal_1", nut_squeal(620, 0.75, "i"), 0.7)
    sfx("nut_squeal_2", nut_squeal(560, 0.85, "e"), 0.7)
    sfx("nut_squeal_3", nut_squeal(680, 0.65, "i"), 0.7)
    sfx("slide_down", slide_whistle_down(), 0.55)


# --- Grandma ----------------------------------------------------------------------

def grandma_voice(pitch, pitch_end, d, vowel_from, vowel_to, wobble=6.0):
    """An older voice: a little breathy, with a gentle vibrato wobble."""
    x = voice(pitch, pitch_end, d, vowel_from, vowel_to, breath=0.3, rough=0.12, scale=1.08)
    return x * (1 + 0.25 * np.sin(2 * np.pi * wobble * secs(d)))


def brush_swish():
    """The giant brush sweeping through the air: a soft, wet bristly whoosh with a flick at the end."""
    d = 0.45
    t = secs(d)
    body = sweep_bp(noise(d), 500, 2600, 0.9) * env(d, 0.12, 0.3)
    bristle = hp(noise(d), 4000) * (0.5 + 0.5 * np.sin(2 * np.pi * 38 * t)) * env(d, 0.1, 0.25) * 0.35
    flick = np.zeros(len(t))
    place(flick, lp(noise(0.05), 1800) * env(0.05, 0.001, 0.04), 0.3)
    return reverb(mix(body, bristle, flick * 0.8), 0.2, 0.15)


def paint_splat(variant):
    """A wet SPLAT: a thick, squelchy low burst with a few droplet blips flying off."""
    d = 0.4
    f0 = [180, 150, 210][variant - 1]
    squelch = sweep_lp(noise(d), 2800, 300) * env(d, 0.002, 0.12)
    thump_ = sine(glide(f0, f0 * 0.45, d)) * env(d, 0.002, 0.1) * 0.8
    drops = np.zeros(len(secs(d)))
    for i in range(3 + variant):
        at = 0.05 + rng.uniform(0, 0.22)
        f = rng.uniform(900, 1800)
        place(drops, sine(glide(f, f * 1.6, 0.04)) * env(0.04, 0.001, 0.03) * 0.25, at)
    return mix(squelch, thump_, drops)


def paint_dip():
    """Dipping the brush in the paint: a gloopy rising bloop or two."""
    d = 0.5
    out = np.zeros(len(secs(d)))
    for at, f in [(0.0, 220), (0.16, 300), (0.28, 410)]:
        place(out, sine(glide(f, f * 1.9, 0.12)) * env(0.12, 0.003, 0.1) * 0.6, at)
    return mix(out, lp(noise(d), 700) * env(d, 0.01, 0.35) * 0.3)


def grandma_sounds():
    global rng
    rng = np.random.default_rng(51)
    sfx("voice_grandma_1", grandma_voice(250, 210, 0.3, "o", "u"))
    sfx("voice_grandma_2", grandma_voice(270, 230, 0.28, "e", "i"))
    sfx("voice_grandma_3", grandma_voice(240, 290, 0.25, "a", "o"))
    sfx("voice_grandma_launch", grandma_voice(330, 190, 0.7, "o", "o", wobble=8.0))   # "oooh!"
    sfx("ult_voice_grandma", grandma_voice(230, 330, 0.6, "uh", "a"))                  # "voila!"
    sfx("brush_swish", brush_swish(), 0.7)
    sfx("paint_dip", paint_dip(), 0.55)
    for i in range(1, 4):
        sfx(f"paint_splat_{i}", paint_splat(i), 0.75)


# --- Grandpa Jan --------------------------------------------------------------------

def jan_voice(pitch, pitch_end, d, vowel_from, vowel_to, wobble=5.0):
    """A low old man's voice: gravelly and breathy, with a slow wobble."""
    x = voice(pitch, pitch_end, d, vowel_from, vowel_to, breath=0.3, rough=0.3, scale=0.95)
    return x * (1 + 0.2 * np.sin(2 * np.pi * wobble * secs(d)))


def engine(fire_hz, rough=0.15):
    """A boxer twin: one exhaust thump per firing (fire_hz is the firing rate per sample), each a short burst
    of low noise and a falling sine, the two cylinders not quite alike, over a buzzy body at the firing rate."""
    n = len(fire_hz)
    phase = np.cumsum(fire_hz) / SR
    fires = np.nonzero(np.diff(np.floor(phase)))[0]
    out = np.zeros(n)
    for k, i in enumerate(fires):
        f = fire_hz[i]
        d = float(np.clip(1.6 / f, 0.012, 0.06))
        thump_ = sine(glide(150, 55, d)) * env(d, 0.0005, d * 0.6)
        blat = lp(noise(d), 1100) * env(d, 0.0005, d * 0.4)
        amp = (1.0 if k % 2 == 0 else 0.82) * rng.uniform(1 - rough, 1 + rough * 0.5)
        place(out, (thump_ + blat * 0.7) * amp, i / SR)
    body = lp(saw(fire_hz) + 0.5 * square(fire_hz * 0.5, 0.3), 700) * 0.25
    return soft_clip(lp(mix(out, body), 2400), 1.4)


def curve(points, d):
    """A smooth curve through (time, value) points, one value per sample."""
    t = secs(d)
    xs, ys = zip(*points)
    return np.interp(t, xs, ys)


def moto_start():
    """The kick-start: the lever clunks down, the engine coughs, catches and settles into a lumpy idle."""
    d = 1.1
    out = np.zeros(int(SR * d))
    place(out, thud(0.12, 140, 0.06, 0.6, 1200) * 0.9, 0.0)
    place(out, bp(noise(0.05), 800, 2500) * env(0.05, 0.001, 0.03) * 0.4, 0.02)
    hz = curve([(0, 6), (0.15, 9), (0.3, 30), (0.45, 55), (0.65, 26), (1.1, 18)], d - 0.18)
    run = engine(hz) * np.clip(secs(d - 0.18) / 0.05, 0, 1)
    run[-int(SR * 0.08):] *= np.linspace(1, 0, int(SR * 0.08))
    place(out, run, 0.18)
    return out


def moto_engine():
    """The ride: pulls away hard (the wheelie), shifts up, cruises with a wobble, then throttles off."""
    d = 3.7
    hz = curve([(0, 28), (0.35, 72), (0.5, 76), (0.62, 50), (0.9, 66), (1.6, 70), (2.2, 66), (2.8, 72), (3.2, 60),
                (3.45, 30), (3.7, 18)], d)
    hz *= 1 + 0.025 * np.sin(2 * np.pi * 1.7 * secs(d))
    x = engine(hz)
    x *= np.clip((3.7 - secs(d)) / 0.3, 0, 1)
    whine = sine(hz * 9) * 0.04 * np.clip(hz / 70, 0, 1)
    return mix(x, whine)


def moto_rev():
    """A quick blip of the throttle."""
    d = 0.55
    hz = curve([(0, 35), (0.12, 85), (0.3, 55), (0.55, 40)], d)
    x = engine(hz)
    return x * np.clip((d - secs(d)) / 0.12, 0, 1)


def moto_horn():
    """An old bulb-ish two-tone horn: TOOT TOOT."""
    out = np.zeros(int(SR * 0.42))
    for at, dur in [(0.0, 0.13), (0.19, 0.2)]:
        t = secs(dur)
        tone = square(const(415, dur), 0.4) + 0.8 * square(const(523, dur), 0.4)
        tone = bp(tone, 300, 2600) * np.clip(t / 0.01, 0, 1) * np.clip((dur - t) / 0.03, 0, 1)
        place(out, tone, at)
    return soft_clip(out, 1.5)


def moto_skid():
    """Tyres screeching: a squealing band of noise with a wavering tone in it."""
    d = 0.5
    t = secs(d)
    hiss_ = bp(noise(d), 1400, 4200) * env(d, 0.02, 0.4)
    squeal = sine(1700 + 120 * np.sin(2 * np.pi * 11 * t)) * env(d, 0.02, 0.35) * 0.35
    return mix(hiss_ * 0.8, squeal)


def jan_sounds():
    global rng
    rng = np.random.default_rng(73)
    sfx("voice_jan_1", jan_voice(130, 105, 0.3, "o", "u"))
    sfx("voice_jan_2", jan_voice(140, 115, 0.28, "uh", "o"))
    sfx("voice_jan_3", jan_voice(125, 150, 0.25, "a", "o"))
    sfx("voice_jan_launch", jan_voice(175, 95, 0.75, "o", "a", wobble=7.0))   # "whoooa!"
    sfx("ult_voice_jan", jan_voice(135, 200, 0.6, "o", "i"))                   # "opzij!" (out of the way!)
    sfx("moto_start", moto_start(), 0.8)
    sfx("moto_engine", moto_engine(), 0.7)
    sfx("moto_rev", moto_rev(), 0.7)
    sfx("moto_horn", moto_horn(), 0.6)
    sfx("moto_skid", moto_skid(), 0.55)


# --- Ivar ---------------------------------------------------------------------------

def ball_kick():
    """A full-power volley: the hard leather smack of the boot, a deep thump and a short ring of the ball."""
    d = 0.45
    smack = bp(noise(d), 1200, 5200) * env(d, 0.0003, 0.018)
    body = thump(210, 60, d, 0.11)
    sub = thump(90, 40, d, 0.2)
    ring = sine(const(520, d)) * env(d, 0.001, 0.06) * 0.25
    x = soft_clip(mix(smack * 1.3, body * 1.1, sub * 0.6, ring), 2.4)
    return reverb(x, 0.25, 0.2, 0.35)


def crowd_cheer():
    """A stadium "YEAAAH!": a swell of many voices (bands of noise, wobbling at different rates), with a few
    whistles on top."""
    d = 1.6
    t = secs(d)
    swell = np.clip(t / 0.18, 0, 1) * np.clip((d - t) / 0.9, 0, 1)
    out = np.zeros(len(t))
    for k, (lo, hi) in enumerate([(300, 900), (500, 1500), (800, 2400), (1200, 3400)]):
        wob = 1 + 0.35 * np.sin(2 * np.pi * (3.1 + k * 1.7) * t + k)
        out = mix(out, bp(noise(d), lo, hi) * wob * (1.0 - k * 0.15))
    for at, f in [(0.15, 2300), (0.55, 2600), (0.9, 2100)]:
        dw = 0.35
        whistle = sine(f + 120 * np.sin(2 * np.pi * 7 * secs(dw))) * env(dw, 0.01, 0.25) * 0.12
        w = np.zeros(len(t))
        place(w, whistle, at)
        out = mix(out, w)
    return reverb(out * swell, 0.4, 0.3, 0.5)


def ivar_sounds():
    global rng
    rng = np.random.default_rng(91)
    # A boy a bit younger than Kai: higher, bright yelps.
    sfx("voice_ivar_1", voice(380, 470, 0.2, "a", "a", scale=1.15))
    sfx("voice_ivar_2", voice(350, 290, 0.24, "o", "u", scale=1.15))
    sfx("voice_ivar_3", voice(400, 520, 0.17, "e", "i", scale=1.15))
    sfx("voice_ivar_launch", voice(470, 250, 0.6, "a", "o", scale=1.15))
    sfx("ult_voice_ivar", voice(360, 520, 0.5, "a", "e", scale=1.15))   # "HIER!" (pass it here!)
    sfx("ball_kick", ball_kick())
    sfx("crowd_cheer", crowd_cheer(), 0.7)


# --- Guitar -----------------------------------------------------------------------

# --- Janna and her kitty -------------------------------------------------------

def meow(pitches, vowels, d, scale=1.7):
    """A cartoon "mi-AA-ow": the pitch and the vowel both follow a path of points (spread evenly over the
    sound), through the same buzzy source and formant filters as voice()."""
    n = int(SR * d)
    t = np.linspace(0, 1, n)
    f0 = np.interp(t, np.linspace(0, 1, len(pitches)), pitches)
    f0 = f0 * (1 + 0.015 * np.sin(2 * np.pi * 7 * secs(d)))            # a little vibrato
    src = mix(saw(f0) + 0.3 * square(f0, 0.3), noise(d) * 0.04)
    path = [np.array(VOWELS[v]) * scale for v in vowels]
    steps = 32
    out = np.zeros(n)
    edges = np.linspace(0, n, steps + 1).astype(int)
    zis = [None, None, None]
    for st in range(steps):
        k = st / (steps - 1) * (len(path) - 1)
        i = min(int(k), len(path) - 2)
        fr = path[i] + (path[i + 1] - path[i]) * (k - i)
        seg = src[edges[st]:edges[st + 1]]
        acc = np.zeros(len(seg))
        for j, (amp, bw) in enumerate([(1.0, 0.4), (0.6, 0.25), (0.3, 0.15)]):
            fc = fr[j]
            sos = _sos("band", (fc * (1 - bw / 2), fc * (1 + bw / 2)), 1)
            if zis[j] is None:
                zis[j] = np.zeros((sos.shape[0], 2))
            y, zis[j] = signal.sosfilt(sos, seg, zi=zis[j])
            acc += y * amp
        out[edges[st]:edges[st + 1]] = acc
    shape = np.clip(t / 0.08, 0, 1) * np.clip((1 - t) / 0.3, 0, 1) ** 1.2
    return reverb(out * shape, 0.15, 0.15, 0.3)


def janna_sounds():
    global rng
    rng = np.random.default_rng(57)
    # Janna: bright, sharp yelps, a little higher than Philas.
    sfx("voice_janna_1", voice(290, 340, 0.22, "e", "a", scale=1.18))
    sfx("voice_janna_2", voice(310, 250, 0.25, "o", "i", scale=1.18))
    sfx("voice_janna_3", voice(280, 360, 0.2, "a", "e", scale=1.18))
    sfx("voice_janna_launch", voice(380, 210, 0.6, "i", "a", scale=1.18))
    sfx("ult_voice_janna", voice(300, 470, 0.55, "i", "i", scale=1.18))   # "Kitty~!"
    # The kitty: cute meows (the ultimate pitches them up for "here I come" and down for the big bop).
    sfx("meow_1", meow([620, 820, 560], ["i", "a", "u"], 0.42), 0.7)
    sfx("meow_2", meow([700, 900, 640, 520], ["i", "e", "a", "u"], 0.5), 0.7)
    sfx("meow_3", meow([560, 760, 500], ["u", "a", "o"], 0.38), 0.7)


# --- Johan and his piano ----------------------------------------------------------

def piano_note(freq, d, hard=1.0):
    """A piano string struck by a hammer: slightly stretched harmonics that die away, the high ones faster,
    with a felt thump at the start."""
    t = secs(d)
    out = np.zeros(len(t))
    for h in range(1, 9):
        fh = freq * h * (1 + 0.0004 * h * h)
        out += np.sin(2 * np.pi * fh * t) * (0.9 ** h) * np.exp(-t * (1.2 + 1.1 * h * hard))
    out *= np.clip(t / 0.003, 0, 1)
    hammer = lp(noise(d), 1800) * env(d, 0.0005, 0.02) * 0.3 * hard
    return out + hammer


def piano_crash():
    """A grand piano dropped from the sky: every key hit at once in a horrible cluster, the wooden case
    splintering, strings snapping, then a long jangling ring dying away."""
    d = 2.6
    out = np.zeros(int(SR * d))
    place(out, thud(0.5, 90, 0.25, 0.9, 1400) * 1.4, 0.0)
    place(out, bp(noise(0.35), 250, 4000) * env(0.35, 0.0005, 0.1) * 0.9, 0.0)   # the case cracking
    for i, m in enumerate([33, 36, 40, 41, 47, 50, 53, 56, 59, 61, 66, 70, 73, 78]):
        f = midi_hz(m) * (1 + 0.012 * rng.uniform(-1, 1))
        place(out, piano_note(f, d - 0.004 * i, 1.4) * 0.35, 0.004 * i)
    for at, f0 in [(0.04, 900), (0.11, 1500), (0.2, 650), (0.33, 1200)]:   # snapping strings
        sp = sine(glide(f0, f0 * 2.4, 0.16)) * env(0.16, 0.001, 0.08) * 0.25
        place(out, sp, at)
    for i in range(5):   # bits of wood clattering down
        place(out, wood_clunk(i % 3) * 0.3, 0.18 + 0.09 * i + rng.uniform(0, 0.04))
    return reverb(soft_clip(out, 1.6), 0.55, 0.35, 0.8)


def abracadabra():
    """A showman's "a-bra-ca-DAB-ra!": five quick syllables rising to a big one."""
    d = 1.0
    out = np.zeros(int(SR * d))
    sylls = [(0.0, 190, 200, 0.1, "a", "a"), (0.12, 200, 215, 0.1, "a", "a"), (0.24, 210, 220, 0.1, "a", "a"),
             (0.37, 250, 300, 0.2, "a", "a"), (0.6, 280, 200, 0.32, "a", "a")]
    for at, p0, p1, sd, v0, v1 in sylls:
        place(out, voice(p0, p1, sd, v0, v1, scale=1.0), at)
    return out


def johan_sounds():
    global rng
    rng = np.random.default_rng(48)
    # Johan: a warm, mid-pitched man's voice, a little lighter than Chris.
    sfx("voice_johan_1", voice(165, 190, 0.22, "uh", "a", rough=0.08))
    sfx("voice_johan_2", voice(175, 140, 0.26, "o", "u", rough=0.08))
    sfx("voice_johan_3", voice(160, 200, 0.2, "a", "e", rough=0.08))
    sfx("voice_johan_launch", voice(230, 130, 0.6, "a", "o", rough=0.1))
    sfx("ult_voice_johan", abracadabra())
    sfx("piano_crash", piano_crash(), 0.95)


def pluck(freq, d, bright=0.6, decay=0.996):
    """A plucked steel string (Karplus-Strong): a burst of noise in a delay line that rings and mellows."""
    n = int(SR * d)
    period = max(2, int(round(SR / freq)))
    buf = lp(rng.uniform(-1, 1, period), 1500 + 6000 * bright)
    out = np.zeros(n)
    for i in range(n):
        j = i % period
        out[i] = buf[j]
        buf[j] = decay * 0.5 * (buf[j] + buf[(j + 1) % period])
    return out


def strum(notes, d=1.6, gap=0.016, down=True):
    """A strummed chord: the strings plucked one after another (low to high on a downstroke), through a
    little wooden body resonance."""
    out = np.zeros(int(SR * d))
    order = notes if down else list(reversed(notes))
    for i, m in enumerate(order):
        place(out, pluck(midi_hz(m), d - i * gap, 0.55 + 0.05 * i) * (0.9 + 0.1 * i), i * gap)
    body = bp(out, 90, 260) * 0.8 + bp(out, 380, 900) * 0.3
    pick = hp(noise(0.03), 3000) * env(0.03, 0.0005, 0.012) * 0.25
    return reverb(mix(out + body, pick), 0.3, 0.22, 0.6)


# Open-position chord shapes (MIDI notes, low E string first).
CHORDS = {
    "C": [48, 52, 55, 60, 64],
    "G": [43, 47, 50, 55, 59, 67],
    "Am": [45, 52, 57, 60, 64],
    "F": [41, 48, 53, 57, 60, 65],
}


def guitar_smash():
    """A guitar broken over someone's head: a wooden crunch, every string twanging out of tune at once,
    sproinging snapped strings, then a hollow ring dying away."""
    d = 2.0
    out = np.zeros(int(SR * d))
    crack = bp(noise(0.25), 300, 3500) * env(0.25, 0.0005, 0.08)
    crack = mix(crack, thump(160, 60, 0.3, 0.15) * 0.9)
    place(out, crack, 0.0)
    # A dissonant cluster of strings, each bent down as the neck gives way.
    for i, m in enumerate([40, 46, 51, 56, 61, 65]):
        f = midi_hz(m) * (1 + 0.04 * rng.uniform(-1, 1))
        ring = pluck(f, d - 0.01 * i, 0.9, 0.995)
        bend = np.interp(np.arange(len(ring)) * np.linspace(1.0, 0.94, len(ring)), np.arange(len(ring)), ring)
        place(out, bend * 0.7, 0.008 * i)
    # Snapped strings: quick sproings sweeping up.
    for at, f0 in [(0.05, 700), (0.14, 1100), (0.26, 850)]:
        sp = sine(glide(f0, f0 * 2.6, 0.18)) * env(0.18, 0.001, 0.1) * 0.35
        place(out, sp, at)
    body = bp(out, 90, 300) * 0.6
    return reverb(soft_clip(out + body, 1.3), 0.4, 0.3, 0.8)


def guitar_thud():
    """A guitar bumping into something: a hollow wooden knock and the strings buzzing, muted."""
    d = 0.5
    knock = thump(220, 110, d, 0.12) + bp(noise(d), 200, 1200) * env(d, 0.001, 0.04) * 0.6
    buzz = lp(pluck(midi_hz(40), d, 0.4, 0.98) + pluck(midi_hz(45), d, 0.4, 0.98), 1200) * 0.6
    return mix(knock, buzz)


def guitar_sounds():
    global rng
    rng = np.random.default_rng(44)
    for i, name in enumerate(["C", "G", "Am", "F"]):
        sfx(f"chord_{name.lower()}", strum(CHORDS[name], down=i % 2 == 0), 0.8)
    sfx("guitar_smash", guitar_smash(), 0.85)
    sfx("guitar_thud", guitar_thud(), 0.6)


# --- Music ----------------------------------------------------------------------

def render_song(bpm, bars, chords, lead, kit, bass_style, arp_vol, lead_vol, swing=0.0, lead_wave=0.25):
    """chords: list of (root midi, [intervals]) per bar. lead: list per bar of (step16, len16, midi)."""
    s16 = 60.0 / bpm / 4
    bar_len = s16 * 16
    total = bar_len * bars
    tail = 1.5
    out = np.zeros(int(SR * (total + tail)))

    def at(bar, step):
        sw = swing * s16 if step % 2 == 1 else 0.0
        return bar * bar_len + step * s16 + sw

    for bar in range(bars):
        root, ints = chords[bar % len(chords)]
        # Bass (triangle, octave bounce).
        for step in range(0, 16, 2):
            if bass_style == "bounce":
                m = root - 12 + (12 if step % 4 == 2 else 0)
                nd = s16 * 1.8
            else:  # "walk": quarter notes through the chord
                if step % 4:
                    continue
                m = root - 12 + [0, ints[1], ints[2], ints[1]][step // 4]
                nd = s16 * 3.5
            f = const(midi_hz(m), nd)
            place(out, (tri(f) * 0.8 + square(f, 0.5) * 0.08) * env(nd, 0.003, nd * 1.2) * 0.55, at(bar, step))
        # Arpeggio (thin square), sixteenths up the chord.
        if arp_vol > 0:
            pattern = [0, 1, 2, 3, 2, 1] * 3
            for step in range(16):
                idx = pattern[step] % len(ints)
                m = root + 12 + ints[idx] + (12 if pattern[step] == 3 else 0)
                nd = s16 * 0.9
                f = const(midi_hz(m), nd)
                place(out, square(f, 0.125) * env(nd, 0.002, nd * 0.7) * arp_vol, at(bar, step))
        # Drums.
        for step in range(16):
            if step in kit.get("kick", []):
                k = sine(glide(150, 45, 0.18)) * env(0.18, 0.001, 0.12)
                place(out, k * 0.9, at(bar, step))
            if step in kit.get("snare", []):
                d = 0.18
                sn = mix(bp(noise(d), 1200, 7000) * env(d, 0.001, 0.08), sine(glide(240, 160, d)) * env(d, 0.001, 0.05) * 0.6)
                place(out, sn * 0.45, at(bar, step))
            if step in kit.get("hat", []):
                h = hp(noise(0.05), 7000) * env(0.05, 0.0005, 0.02)
                place(out, h * (0.11 if step % 4 == 2 else 0.06), at(bar, step))
            if step in kit.get("open", []):
                h = hp(noise(0.2), 6000) * env(0.2, 0.001, 0.12)
                place(out, h * 0.08, at(bar, step))
        if bar % 8 == 0 and kit.get("crash", False):
            place(out, hp(noise(1.2), 4000) * env(1.2, 0.001, 0.9) * 0.18, at(bar, 0))
        # Lead.
        for step, length, m in lead[bar % len(lead)]:
            nd = s16 * length
            t = secs(nd + 0.05)
            vib = 1 + 0.006 * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.12) / 0.1, 0, 1)
            f = const(midi_hz(m), nd + 0.05) * vib
            osc = square(f, lead_wave) * 0.7 + square(f * 1.003, 0.5) * 0.3
            e = env(nd + 0.05, 0.004, max(nd * 1.5, 0.12))
            e[int(SR * nd):] *= np.linspace(1, 0, len(e) - int(SR * nd))
            place(out, lp(osc, 4500) * e * lead_vol, at(bar, step))
    out = lp(reverb(out, 0.5, 0.18, 0.0), 7500)
    # Fold the tail back onto the start so the loop is seamless.
    n = int(SR * total)
    looped = out[:n].copy()
    rest = out[n:]
    looped[:len(rest)] += rest
    return soft_clip(looped * 1.2, 1.2)


AM, F, C, G, E, EM, DM = (57, [0, 3, 7, 12]), (53, [0, 4, 7, 12]), (48, [0, 4, 7, 12]), (55, [0, 4, 7, 12]), \
    (52, [0, 4, 7, 12]), (52, [0, 3, 7, 12]), (50, [0, 3, 7, 12])

FIGHT_LEAD = [
    [(0, 2, 76), (2, 2, 72), (4, 2, 69), (6, 1, 72), (7, 1, 74), (8, 4, 76), (12, 2, 79), (14, 2, 76)],
    [(0, 3, 77), (3, 3, 76), (6, 2, 72), (8, 4, 69), (12, 4, 72)],
    [(0, 2, 79), (2, 2, 76), (4, 2, 72), (6, 2, 76), (8, 3, 79), (11, 3, 81), (14, 2, 79)],
    [(0, 6, 74), (6, 2, 71), (8, 4, 67), (12, 2, 71), (14, 2, 74)],
    [(0, 2, 76), (2, 2, 72), (4, 2, 69), (6, 1, 72), (7, 1, 74), (8, 4, 76), (12, 2, 79), (14, 2, 76)],
    [(0, 2, 77), (2, 2, 81), (4, 2, 84), (6, 2, 81), (8, 4, 77), (12, 4, 76)],
    [(0, 3, 74), (3, 3, 76), (6, 2, 79), (8, 4, 83), (12, 4, 79)],
    [(0, 4, 80), (4, 4, 76), (8, 4, 71), (12, 4, 68)],
    [(0, 2, 72), (2, 2, 77), (4, 2, 81), (6, 2, 77), (8, 2, 72), (10, 2, 77), (12, 4, 81)],
    [(0, 2, 74), (2, 2, 79), (4, 2, 83), (6, 2, 79), (8, 2, 74), (10, 2, 79), (12, 4, 83)],
    [(0, 2, 76), (2, 2, 79), (4, 2, 83), (6, 2, 79), (8, 4, 88), (12, 4, 86)],
    [(0, 6, 84), (6, 2, 83), (8, 4, 81), (12, 4, 76)],
    [(0, 2, 81), (2, 2, 79), (4, 2, 77), (6, 2, 76), (8, 4, 77), (12, 4, 72)],
    [(0, 2, 79), (2, 2, 77), (4, 2, 76), (6, 2, 74), (8, 4, 76), (12, 4, 71)],
    [(0, 4, 72), (4, 4, 76), (8, 4, 79), (12, 4, 84)],
    [(0, 2, 83), (2, 2, 80), (4, 2, 76), (6, 2, 71), (8, 8, 68)],
]
FIGHT_CHORDS = [AM, F, C, G, AM, F, G, E, F, G, EM, AM, F, G, C, (52, [0, 4, 7, 12])]

MENU_LEAD = [
    [(0, 6, 76), (6, 2, 74), (8, 8, 72)],
    [(0, 4, 72), (4, 4, 69), (8, 8, 76)],
    [(0, 6, 77), (6, 2, 76), (8, 4, 74), (12, 4, 72)],
    [(0, 12, 74), (12, 4, 71)],
    [(0, 4, 79), (4, 4, 76), (8, 8, 72)],
    [(0, 4, 72), (4, 4, 76), (8, 8, 81)],
    [(0, 6, 77), (6, 2, 76), (8, 4, 74), (12, 4, 77)],
    [(0, 16, 79)],
]
MENU_CHORDS = [C, AM, F, G, C, AM, DM, G]


def music():
    fight = render_song(
        150, 16, FIGHT_CHORDS, FIGHT_LEAD,
        {"kick": [0, 6, 8, 10], "snare": [4, 12], "hat": [0, 2, 4, 6, 8, 10, 12, 14], "open": [14], "crash": True},
        "bounce", 0.05, 0.28)
    save(os.path.join(MUSIC_DIR, "fight_theme.wav"), fight, 0.8)
    menu = render_song(
        104, 8, MENU_CHORDS, MENU_LEAD,
        {"kick": [0, 10], "snare": [4, 12], "hat": [0, 2, 4, 6, 8, 10, 12, 14]},
        "walk", 0.06, 0.2, swing=0.25, lead_wave=0.5)
    save(os.path.join(MUSIC_DIR, "menu_theme.wav"), menu, 0.7)


# --- Towel snap -------------------------------------------------------------------

def towel_snap():
    """The comic towel CRACK: a little 'fwip' zip, a whip-crack on bare skin, then a rubbery ruler
    'bwoiiing' wobbling away."""
    d = 0.8
    t = secs(d)
    out = np.zeros(len(t))
    zip_d = 0.05
    zip_ = sine(glide(500, 3200, zip_d)) * np.clip(secs(zip_d) / zip_d, 0, 1) ** 2 * 0.35
    place(out, mix(zip_, hp(noise(zip_d), 3000) * np.linspace(0, 1, len(zip_)) * 0.25), 0.0)
    at = zip_d
    cd = 0.3
    snap = hp(noise(cd), 2500) * env(cd, 0.0002, 0.01)
    pop = np.zeros(int(SR * cd))
    pop[0:30] = np.linspace(1, -1, 30)
    slap_ = bp(noise(cd), 700, 4000) * env(cd, 0.0004, 0.045)
    body = thump(300, 130, cd, 0.04)
    place(out, soft_clip(mix(snap * 1.4, pop, slap_ * 0.9, body * 0.6), 3.0) * 1.2, at)
    td = 0.65
    tt = secs(td)
    f = 210 * (1 + 0.18 * np.sin(2 * np.pi * 17 * tt) * np.exp(-tt * 2.5)) * (1 - 0.15 * tt / td)
    twang = (sine(f) + 0.35 * square(f, 0.4)) * env(td, 0.004, 0.5)
    place(out, lp(twang, 2500) * 0.45, at + 0.02)
    return reverb(out, 0.2, 0.18, 0.4)


def towel_aah(pitch, d, vowel_to, crack_at):
    """The victim's 'AAAAH!': a yelp that shoots up, holds with a shaky vibrato and cracks into falsetto."""
    x = voice(pitch, pitch * 1.6, d, "a", vowel_to, breath=0.18, rough=0.08)
    t = secs(d)
    x *= 1 + 0.3 * np.sin(2 * np.pi * 7.5 * t) * np.clip(t / 0.15, 0, 1)
    hi = voice(pitch * 2.1, pitch * 2.4, d * (1 - crack_at), "a", vowel_to, breath=0.1)
    out = x.copy()
    place(out, hi * 0.6, d * crack_at)
    return out


def towel_sounds():
    global rng
    rng = np.random.default_rng(61)
    sfx("towel_snap", towel_snap(), 0.85)
    sfx("towel_aah_1", towel_aah(300, 0.7, "a", 0.55), 0.8)
    sfx("towel_aah_2", towel_aah(280, 0.75, "uh", 0.6), 0.8)
    sfx("towel_aah_3", towel_aah(320, 0.65, "o", 0.5), 0.8)


# --- Main -------------------------------------------------------------------------

def main():
    for i in range(1, 4):
        sfx(f"punch_{i}", punch(i))
        sfx(f"kick_{i}", kick_hit(i))
        sfx(f"whoosh_{i}", whoosh(0.16, 600, 2400, i), 0.6)
        sfx(f"jump_{i}", jump(i), 0.6)
        sfx(f"slap_{i}", slap(i))
        sfx(f"step_{i}", footstep(i), 0.5)
        sfx(f"throw_{i}", throw(i), 0.7)
        sfx(f"clunk_{i}", wood_clunk(i), 0.7)
    for i in range(1, 3):
        sfx(f"punch_heavy_{i}", punch_heavy(i))
    sfx("whoosh_big", whoosh(0.3, 300, 1500), 0.7)
    sfx("double_jump", double_jump(), 0.6)
    sfx("land", land(False), 0.6)
    sfx("land_heavy", land(True), 0.85)
    sfx("bonk", bonk())
    sfx("crack", crack())
    sfx("ko", ko_boom(), 0.95)
    sfx("pickup", pickup(), 0.6)
    sfx("weapon_fall", weapon_fall(), 0.5)
    sfx("clatter", metal_clatter(), 0.6)
    sfx("pan_swing", pan_swing(), 0.7)
    sfx("towel_swing", towel_swing(), 0.6)
    sfx("bell", bell(), 0.8)
    sfx("fight", fight_stinger(), 0.9)
    sfx("round", round_whoosh(), 0.7)
    sfx("tick", countdown_tick(), 0.5)
    sfx("win", win_fanfare(), 0.85)
    sfx("draw", draw_jingle(), 0.7)
    sfx("ui_move", ui_move(), 0.45)
    sfx("ui_confirm", ui_confirm(), 0.55)
    sfx("ui_back", ui_back(), 0.5)
    sfx("ui_join", ui_join(), 0.55)
    sfx("ui_start", ui_start(), 0.75)
    sfx("sparkle", sparkle(), 0.5)
    sfx("dizzy", dizzy(), 0.4)
    hurt_voices()
    music()
    cat_sounds()   # after the rest, so the seeded noise of the older sounds stays the same
    ult_sounds()
    stage_sounds()
    nerf_sounds()
    groin_sounds()
    guitar_sounds()
    grandma_sounds()
    towel_sounds()
    jan_sounds()
    ivar_sounds()
    janna_sounds()
    johan_sounds()
    playground_sounds()
    home_sounds()
    taunt_sounds()
    soaker_sounds()
    sfx("slurp", slurp(), 0.6)
    print("wrote", len(os.listdir(SFX_DIR)), "sfx and", len(os.listdir(MUSIC_DIR)), "music loops")


if __name__ == "__main__":
    if sys.argv[1:] == ["ult"]:
        ult_sounds()
    elif sys.argv[1:] == ["taunt"]:
        taunt_sounds()
    elif sys.argv[1:] == ["stage"]:
        stage_sounds()
    elif sys.argv[1:] == ["nerf"]:
        nerf_sounds()
    elif sys.argv[1:] == ["soaker"]:
        soaker_sounds()
    elif sys.argv[1:] == ["groin"]:
        groin_sounds()
    elif sys.argv[1:] == ["guitar"]:
        guitar_sounds()
    elif sys.argv[1:] == ["grandma"]:
        grandma_sounds()
    elif sys.argv[1:] == ["towel"]:
        towel_sounds()
    elif sys.argv[1:] == ["jan"]:
        jan_sounds()
    elif sys.argv[1:] == ["ivar"]:
        ivar_sounds()
    elif sys.argv[1:] == ["janna"]:
        janna_sounds()
    elif sys.argv[1:] == ["johan"]:
        johan_sounds()
    elif sys.argv[1:] == ["playground"]:
        playground_sounds()
    elif sys.argv[1:] == ["home"]:
        home_sounds()
    elif sys.argv[1:] == ["soup"]:
        sfx("slurp", slurp(), 0.6)
    elif sys.argv[1:] == ["win"]:
        sfx("win", win_fanfare(), 0.85)
    else:
        main()
