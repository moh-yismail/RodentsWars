#!/usr/bin/env python3
"""Generate a unique six-sound kit for every card.

Each card id in data/cards/**/*.tres gets a deterministic "voice" (base
pitch + waveform) derived from its id, and six event sounds rendered from
that voice:

    play    short rising blip when the card is played from hand
    deploy  low thud when a creature/field enters the battlefield
    attack  sharp downward sweep when the card attacks
    hit     noise burst when the card takes damage
    death   long descending cry when the card dies
    spell   shimmering chord when a spell resolves

Output: assets/cards/<kind>/<id>/<event>.wav  (22050 Hz mono 16-bit),
grouped into creatures/spells/relics/environments like data/cards/.
Each card folder also holds its art as .../<id>/icon.svg.
The paths are referenced from each card's .tres (CardDef.sound_*).

Usage:
    python3 tools/generate_card_sfx.py          # regenerate everything
    python3 tools/generate_card_sfx.py mouse_scout   # just one card
"""

import glob
import hashlib
import math
import os
import random
import re
import struct
import sys
import wave

SR = 22050
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CARDS_DIR = os.path.join(ROOT, "data", "cards")
OUT_DIR = os.path.join(ROOT, "assets", "cards")

EVENTS = ("play", "deploy", "attack", "hit", "death", "spell")
DURATION = {"play": 0.30, "deploy": 0.34, "attack": 0.24,
            "hit": 0.18, "death": 0.62, "spell": 0.56}


def card_targets():
    """[(kind_subdir, card_id), ...] mirroring data/cards/<kind>/<id>.tres."""
    out = []
    for path in sorted(glob.glob(os.path.join(CARDS_DIR, "**", "*.tres"),
                                 recursive=True)):
        with open(path) as fh:
            m = re.search(r'^id = "(.+)"$', fh.read(), re.M)
        if m:
            out.append((os.path.basename(os.path.dirname(path)), m.group(1)))
    return out


def rng_for(*parts):
    key = "|".join(parts).encode()
    return random.Random(int.from_bytes(hashlib.sha1(key).digest()[:8], "little"))


def voice(cid):
    r = rng_for(cid, "voice")
    return {
        "base": r.uniform(150.0, 520.0),
        "wave": r.choice(("sine", "square", "saw", "tri")),
        "noise": r.uniform(0.06, 0.30),
        "detune": r.uniform(0.985, 1.015),
    }


def osc(wave, phase):
    p = phase % 1.0
    if wave == "sine":
        return math.sin(2.0 * math.pi * p)
    if wave == "square":
        return 1.0 if p < 0.5 else -1.0
    if wave == "saw":
        return 2.0 * p - 1.0
    return 4.0 * abs(p - 0.5) - 1.0


def env_ad(attack, length, curve):
    """Attack ramp then exponential-ish decay that reaches 0 at `length`."""
    def f(t):
        if t < 0.0:
            return 0.0
        if t < attack:
            return t / attack
        x = (t - attack) / length
        if x >= 1.0:
            return 0.0
        return math.exp(-curve * x) * (1.0 - x)
    return f


def render(event, cid):
    r = rng_for(cid, event)
    v = voice(cid)
    base = v["base"] * v["detune"]
    dur = DURATION[event]
    n = int(dur * SR)
    out = [0.0] * n
    voices = []
    noise_bank = [r.uniform(-1.0, 1.0) for _ in range(n + 1)]
    # one-pole low-pass so the noise layer sits behind the tone
    lp = {"attack": 0.55, "hit": 0.6, "deploy": 0.28, "death": 0.35}.get(event, 0.4)
    for i in range(1, len(noise_bank)):
        noise_bank[i] = noise_bank[i - 1] + lp * (noise_bank[i] - noise_bank[i - 1])

    def add(freq_fn, env_fn, wave="sine", amp=1.0, start=0.0, noise=0.0):
        voices.append((freq_fn, env_fn, wave, amp, start, noise))

    if event == "play":
        notes = (1.0, 1.26, 1.52)
        step = 0.085
        for i, mult in enumerate(notes):
            f = base * mult
            add(lambda t, f=f: f,
                env_ad(0.004, 0.11, 6.0), v["wave"], 0.55, start=i * step)
    elif event == "deploy":
        add(lambda t: base * (0.42 + 1.35 * math.exp(-13.0 * t)),
            env_ad(0.002, 0.30, 5.5), v["wave"], 0.95, noise=0.35)
    elif event == "attack":
        add(lambda t: base * (0.85 + 1.95 * math.exp(-24.0 * t)),
            env_ad(0.002, 0.21, 6.5), v["wave"], 0.9, noise=0.45)
        add(lambda t: base * 2.0,
            env_ad(0.001, 0.03, 8.0), "square", 0.35)
    elif event == "hit":
        add(lambda t: base * 0.78,
            env_ad(0.001, 0.13, 7.0), v["wave"], 0.7, noise=0.8)
    elif event == "death":
        add(lambda t: base * (0.28 + 1.2 * math.exp(-4.2 * t))
            * (1.0 + 0.035 * math.sin(2.0 * math.pi * 5.5 * t)),
            env_ad(0.012, 0.58, 3.4), v["wave"], 0.9, noise=0.25)
    else:  # spell
        for mult, amp in ((1.0, 0.55), (2.01, 0.3), (3.02, 0.2)):
            f = base * mult
            add(lambda t, f=f: f,
                env_ad(0.035, 0.5, 4.0), "sine", amp,
                noise=0.12 * v["noise"])
        add(lambda t: base * 4.02,
            env_ad(0.10, 0.4, 5.0), "sine", 0.16)

    for i in range(n):
        t = i / SR
        s = 0.0
        for freq_fn, env_fn, wave, amp, start, noise in voices:
            e = env_fn(t - start)
            if e <= 0.0:
                continue
            s += amp * e * osc(wave, t * freq_fn(t))
            if noise > 0.0:
                s += amp * e * noise * noise_bank[i]
        out[i] = s
    return out


def write_wav(path, samples):
    peak = max(1e-6, max(abs(s) for s in samples))
    gain = 0.85 / peak
    fade = int(0.004 * SR)
    n = len(samples)
    frames = bytearray()
    for i, s in enumerate(samples):
        if i < fade:
            s *= i / fade
        elif i > n - fade:
            s *= (n - i) / fade
        frames += struct.pack("<h", int(max(-1.0, min(1.0, s * gain)) * 32767))
    with wave.open(path, "wb") as fh:
        fh.setnchannels(1)
        fh.setsampwidth(2)
        fh.setframerate(SR)
        fh.writeframes(bytes(frames))


def main():
    wanted = set(sys.argv[1:])
    targets = [t for t in card_targets() if not wanted or t[1] in wanted]
    if not targets:
        print("no cards matched")
        return 1
    for kind_dir, cid in targets:
        out_dir = os.path.join(OUT_DIR, kind_dir, cid)
        os.makedirs(out_dir, exist_ok=True)
        for event in EVENTS:
            write_wav(os.path.join(out_dir, event + ".wav"), render(event, cid))
        print("generated %s (%d sounds)" % (cid, len(EVENTS)))
    print("wrote %d sounds to %s" % (len(targets) * len(EVENTS),
                                     os.path.relpath(OUT_DIR, ROOT)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
