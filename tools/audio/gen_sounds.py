"""Procedural sound effects and an ambient loop, written to res://audio/.

    python tools/audio/gen_sounds.py                 # everything
    python tools/audio/gen_sounds.py --only door_open
    python tools/audio/gen_sounds.py --out some/folder     # write somewhere else (used by the test)
    python tools/audio/gen_sounds.py --list

Like the art, the sound is generated from code (pure Python, no extra packages, seeded, so the
same command always writes the same files). Output is 22050 Hz, mono, 16-bit WAV:

    audio/sfx/<name>.wav          one-shots. Variants are named <name>_2.wav, <name>_3.wav ...;
                                  the game picks one at random when it plays <name>.
    audio/music/dungeon_drone.wav a 24 second loop that joins up with itself exactly.

To use a real recording instead, drop a WAV with the same name in the same folder (and keep it out
of the generator's way by deleting its entry from SOUNDS, or just don't re-run the generator).

How a sound is made: a few oscillators (sine, saw, triangle), filtered noise, an envelope, and
mixing at offsets, each a few lines in its recipe below. Every one-shot is faded in and out over a
few milliseconds so it never clicks, and scaled to its own peak level (the game adds a little
random pitch on top so repeats don't sound identical).
"""
import argparse
import math
import random
import struct
import sys
import wave
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT_ROOT = HERE.parent.parent
OUT_DIR = PROJECT_ROOT / "audio"
RATE = 22050
TAU = 2 * math.pi


# --------------------------------------------------------------------------
# Building blocks (signals are plain lists of floats in -1..1)
# --------------------------------------------------------------------------

def count(sec):
    return max(1, int(RATE * sec))


def osc(freq, sec, shape="sine", vibrato=0.0, vib_rate=6.0, phase=0.0):
    """A steady tone. freq may be a number or a function of time in seconds (a glide)."""
    out, ph = [], phase
    for i in range(count(sec)):
        t = i / RATE
        f = freq(t) if callable(freq) else freq
        if vibrato:
            f *= 1.0 + vibrato * math.sin(TAU * vib_rate * t)
        ph += f / RATE
        frac = ph % 1.0
        if shape == "sine":
            out.append(math.sin(TAU * ph))
        elif shape == "saw":
            out.append(2.0 * frac - 1.0)
        elif shape == "tri":
            out.append(4.0 * abs(frac - 0.5) - 1.0)
        elif shape == "square":
            out.append(1.0 if frac < 0.5 else -1.0)
        else:
            raise ValueError(shape)
    return out


def glide(f0, f1, sec, curve=2.0):
    """A frequency function that moves f0 -> f1 over `sec`, quickly at first (curve > 1)."""
    return lambda t: f1 + (f0 - f1) * max(0.0, 1.0 - t / sec) ** curve


def noise(sec, seed):
    rnd = random.Random(seed)
    return [rnd.uniform(-1.0, 1.0) for _ in range(count(sec))]


def lowpass(x, cutoff):
    a = 1.0 - math.exp(-TAU * cutoff / RATE)
    y, out = 0.0, []
    for s in x:
        y += a * (s - y)
        out.append(y)
    return out


def highpass(x, cutoff):
    return [s - l for s, l in zip(x, lowpass(x, cutoff))]


def bandpass(x, lo, hi):
    return highpass(lowpass(x, hi), lo)


def decay(x, tau, attack=0.002):
    """Exponential decay with a short attack ramp (a struck or plucked sound)."""
    out = []
    for i, s in enumerate(x):
        t = i / RATE
        out.append(s * math.exp(-t / tau) * min(1.0, t / attack if attack else 1.0))
    return out


def swell(x, attack, release):
    """Linear attack and release across the whole sound (a bowed or breathed sound)."""
    n = len(x)
    a, r = max(1, int(attack * RATE)), max(1, int(release * RATE))
    return [s * min(1.0, i / a, (n - 1 - i) / r) for i, s in enumerate(x)]


def tremolo(x, rate, depth):
    return [s * (1.0 - depth + depth * 0.5 * (1.0 + math.sin(TAU * rate * i / RATE))) for i, s in enumerate(x)]


def gain(x, g):
    return [s * g for s in x]


def mix(*layers):
    """Sum layers; each is a signal or a (signal, start_seconds) pair."""
    parts = [(l, 0.0) if not isinstance(l, tuple) else l for l in layers]
    n = max(int(RATE * off) + len(sig) for sig, off in parts)
    out = [0.0] * n
    for sig, off in parts:
        start = int(RATE * off)
        for i, s in enumerate(sig):
            out[start + i] += s
    return out


def finish(x, peak, fade_in=0.003, fade_out=0.012):
    """Fade the ends so it never clicks, then scale so the loudest sample is `peak`."""
    n = len(x)
    fi, fo = max(1, int(fade_in * RATE)), max(1, int(fade_out * RATE))
    x = [s * min(1.0, i / fi, (n - 1 - i) / fo) for i, s in enumerate(x)]
    top = max(abs(s) for s in x) or 1.0
    return [s * peak / top for s in x]


# --------------------------------------------------------------------------
# One-shots
# --------------------------------------------------------------------------

def thud(f0, f1, tau, sec, seed, grit=0.5, grit_cut=500):
    body = decay(osc(glide(f0, f1, sec * 0.6), sec), tau)
    return mix(body, gain(decay(lowpass(noise(sec, seed), grit_cut), tau * 0.6), grit))


def step(seed):
    return finish(thud(90, 45, 0.07, 0.2, seed, 0.5, 450), 0.5)


def turn():
    return finish(swell(gain(highpass(lowpass(noise(0.18, 3), 2500), 600), 1.0), 0.04, 0.12), 0.3)


def bump():
    return finish(thud(70, 35, 0.09, 0.24, 4, 0.6, 300), 0.7)


def door_open():
    creak = lowpass(osc(glide(120, 70, 1.0, 1.0), 1.0, "saw", vibrato=0.03, vib_rate=7), 900)
    rasp = gain(lowpass(noise(1.0, 5), 600), 0.5)
    return finish(swell(mix(creak, rasp), 0.12, 0.5), 0.6)


def portcullis():
    """A placeholder rattle: a grinding rumble with a run of clanking chain links."""
    grind = gain(lowpass(noise(1.3, 71), 500), 0.5)
    clanks = []
    for i in range(11):
        f = 700 + (i * 137) % 500
        clanks.append((decay(osc(f, 0.1, "square"), 0.025), 0.05 + 0.105 * i))
    return finish(swell(mix(grind, *clanks), 0.1, 0.35), 0.6)


def rumble():
    """A placeholder for a wall giving way: a deep rumble, a low boom, then stones clattering."""
    low = decay(lowpass(noise(1.5, 81), 260), 0.7)
    boom = decay(osc(glide(90, 32, 0.3), 1.2), 0.35)
    stones = []
    for i in range(14):
        t = 0.12 + i * 0.075 + ((i * 37) % 7) * 0.01
        f = 500 + (i * 211) % 1100
        stones.append((decay(bandpass(noise(0.12, 90 + i), 400, 3200), 0.03), t))
    return finish(mix(gain(low, 0.9), gain(boom, 0.8), *[(s, t) for s, t in stones]), 0.8)


def troll_roar():
    """The Troll's shout (a synthesised stand-in for a recorded roar): a ragged breath in, then a long low bellow, a saw growl
    with a fast wobble, a fifth above it, and a rasp of noise on top, sagging in pitch as the breath runs out."""
    breath = swell(bandpass(noise(0.4, 701), 200, 1100), 0.3, 0.08)
    growl = tremolo(lowpass(osc(glide(150, 62, 1.3, 1.3), 1.3, "saw", vibrato=0.05, vib_rate=26), 950), 24, 0.45)
    upper = lowpass(osc(glide(225, 95, 1.3, 1.3), 1.3, "saw", vibrato=0.06, vib_rate=31), 1500)
    rasp = tremolo(bandpass(noise(1.3, 702), 300, 2200), 24, 0.5)
    body = swell(mix(gain(growl, 1.0), gain(upper, 0.45), gain(rasp, 0.5)), 0.06, 0.7)
    return finish(mix(gain(breath, 0.35), (body, 0.35)), 0.9)


def rage():
    """A Barbarian's rage catching (a placeholder): two heavy heartbeats, then a short rising growl."""
    beat = decay(osc(glide(82, 44, 0.16), 0.22), 0.1)
    growl = tremolo(lowpass(osc(glide(88, 150, 0.7, 1.2), 0.7, "saw", vibrato=0.05, vib_rate=24), 1000), 26, 0.45)
    rasp = tremolo(bandpass(noise(0.7, 711), 300, 1900), 26, 0.5)
    return finish(mix(beat, (beat, 0.2), (swell(mix(gain(growl, 0.9), gain(rasp, 0.4)), 0.1, 0.3), 0.38)), 0.85)


def pluck(freq, sec, seed, damp=0.996, bright=2600):
    """One lute string (Karplus-Strong): a burst of noise going round a delay line, a little duller each time round."""
    n = max(2, round(RATE / freq - 0.5))
    line = lowpass(noise((n + 1) / RATE, seed), bright)[:n]
    out = []
    for i in range(count(sec)):
        a = line[i % n]
        line[i % n] = damp * 0.5 * (a + line[(i + 1) % n])
        out.append(a)
    return out


def lute(notes, seed, sec=1.1):
    """A lute phrase: notes are (start seconds, frequency) or (start, frequency, loudness). A faint room behind it."""
    dry = mix(*[(gain(pluck(n[1], sec, seed + i), n[2] if len(n) > 2 else 1.0), n[0]) for i, n in enumerate(notes)])
    middle = sum(dry) / len(dry)  # (Each string rings about its own noise's average: take it out.)
    dry = [s - middle for s in dry]
    return finish(mix(dry, (gain(lowpass(dry, 1400), 0.22), 0.07), (gain(lowpass(dry, 900), 0.12), 0.16)), 0.7, fade_out=0.25)


# The Bard's songs, all in D minor (D dorian): one phrase as each begins, one when any of them stops.
D3, F3, G3, A3, C4, D4, E4, F4, G4, A4 = 146.83, 174.61, 196.0, 220.0, 261.63, 293.66, 329.63, 349.23, 392.0, 440.0


def song_marching():
    """Marching: a stamping bass and a tune that climbs."""
    b = 0.25
    return lute([(0, D3), (0, D4), (b, A3, 0.5), (2 * b, D3), (2 * b, F4), (3 * b, D4, 0.6), (3.5 * b, E4, 0.6), (4 * b, D3), (4 * b, F4),
                 (5 * b, G4, 0.8), (6 * b, D3), (6 * b, A4), (6 * b, D4, 0.6)], 1101)


def song_supper():
    """Supper: a warm, rocking tune in threes."""
    b = 0.2
    return lute([(0, F3), (b, A3, 0.6), (2 * b, C4, 0.6), (3 * b, F4), (4 * b, E4, 0.7), (5 * b, C4, 0.6), (6 * b, G3), (6 * b, D4, 0.8), (7 * b, C4, 0.6),
                 (8 * b, A3, 0.6), (9 * b, F3), (9 * b, C4, 0.7), (9 * b, F4)], 1201, 1.2)


def song_patience():
    """Patience: slow single notes left to ring."""
    return lute([(0, D3), (0.4, A3, 0.8), (0.8, D4, 0.8), (1.2, F4), (1.75, E4, 0.7), (1.75, A3, 0.5)], 1301, 1.6)


def strum():
    """One hard strum across the strings, at a monster: a D minor chord, low to high."""
    return lute([(i * 0.018, f, 1.0 - 0.06 * i) for i, f in enumerate((D3, A3, D4, F4, A4))], 1351, 0.7)


def song_stop():
    """Any song ending: three notes down and a chord."""
    return lute([(0, A4, 0.7), (0.18, F4, 0.7), (0.36, E4, 0.7), (0.62, D4), (0.65, A3, 0.8), (0.68, F3, 0.8), (0.71, D3)], 1401, 1.3)


def thunder():
    """A placeholder for the intro's storm: a sharp crack, then a long low roll that dies away."""
    crack = decay(bandpass(noise(0.25, 301), 900, 5000), 0.06)
    body = decay(lowpass(noise(1.9, 302), 240), 0.8)
    roll = decay(lowpass(noise(1.7, 303), 110), 1.0)
    return finish(mix(gain(crack, 0.8), (gain(body, 0.9), 0.04), (gain(roll, 1.0), 0.25)), 0.85)


def lightning():
    """Chain Lightning: a tearing crack, a thunderclap that shakes the floor, then a long roll echoing off the stone. Driven hard
    (a soft clip) so it is the loudest thing in the dungeon."""
    cracks = [(decay(bandpass(noise(0.3, 311 + i), 700, 7000), 0.05 + 0.02 * i), at) for i, at in enumerate((0.0, 0.045, 0.11))]
    boom = decay(osc(glide(110, 28, 0.5), 2.2), 0.55)
    clap = decay(lowpass(noise(1.4, 321), 600), 0.4)
    roll = tremolo(decay(lowpass(noise(2.8, 322), 130), 1.3), 7.0, 0.5)
    echoes = [(gain(decay(lowpass(noise(0.9, 330 + i), 420 - 90 * i), 0.28), 0.8 - 0.2 * i), at) for i, at in enumerate((0.45, 0.85, 1.35))]
    whole = mix(*cracks, (gain(boom, 1.4), 0.02), (gain(clap, 1.5), 0.03), (gain(roll, 2.2), 0.2), *echoes)
    return finish([math.tanh(1.5 * s) for s in whole], 0.97)


def door_close():
    return finish(thud(80, 38, 0.12, 0.38, 6, 0.6, 700), 0.7)


def metal_click(seed):
    return mix(decay(bandpass(noise(0.05, seed), 1500, 3500), 0.012), gain(decay(osc(900, 0.05), 0.02), 0.4))


def door_locked():
    return finish(mix(metal_click(7), (metal_click(8), 0.09), (metal_click(9), 0.19)), 0.55)


def unlock():
    ring = mix(decay(osc(1400, 0.5), 0.12), gain(decay(osc(2100, 0.5), 0.08), 0.5))
    return finish(mix(metal_click(10), (metal_click(11), 0.07), (ring, 0.1)), 0.6)


def lever():
    return finish(mix(thud(120, 60, 0.05, 0.2, 12, 0.7, 900), (thud(90, 45, 0.07, 0.25, 13, 0.7, 700), 0.13)), 0.7)


def plate():
    return finish(mix(decay(osc(glide(260, 120, 0.15), 0.18), 0.06), gain(decay(noise(0.04, 14), 0.01), 0.4)), 0.5)


def trap_set():
    """Setting a bear trap: the spring is cranked open, ratchet clicks, then a soft metal settle."""
    clicks = mix(metal_click(41), (metal_click(42), 0.12), (metal_click(43), 0.24), (metal_click(44), 0.36))
    return finish(mix(clicks, (thud(110, 70, 0.05, 0.18, 45, 0.5, 900), 0.5)), 0.5)


def trap_snap():
    """A bear trap snapping shut: a hard iron clack with a ring and a thud."""
    clack = mix(decay(bandpass(noise(0.08, 46), 900, 4200), 0.02), gain(decay(osc(520, 0.3), 0.06), 0.5),
                gain(decay(osc(1310, 0.3), 0.04), 0.35))
    return finish(mix(clack, thud(140, 60, 0.06, 0.25, 47, 0.8, 800)), 0.85)


def shield_block():
    """A blow stopped dead on a steel shield: a dull clang and the thud behind it."""
    clang = mix(decay(bandpass(noise(0.06, 91), 700, 3000), 0.015), gain(decay(osc(392, 0.35), 0.09), 0.5), gain(decay(osc(933, 0.35), 0.05), 0.35))
    return finish(mix(clang, thud(110, 55, 0.08, 0.3, 92, 0.6, 600)), 0.8)


def sizzle():
    """Food on the fire: a rising hiss of noise with a handful of small pops and spits over it."""
    hiss = gain(swell(bandpass(noise(0.9, 61), 2500, 8500), 0.08, 0.55), 0.55)
    pops = mix(*[(gain(decay(bandpass(noise(0.04, 70 + i), 1400, 6500), 0.007), 0.7), 0.08 + 0.12 * i) for i in range(6)])
    return finish(mix(hiss, pops), 0.5)


def shaman_cast():
    """A goblin's spell: a rising raspy whine with a crackle under it, then a short fiery snap as the bolt leaves."""
    whine = gain(swell(osc(glide(280, 1000, 0.4), 0.4, "saw"), 0.06, 0.3), 0.3)
    crackle = gain(decay(bandpass(noise(0.4, 83), 1500, 7000), 0.14), 0.5)
    snap = gain(decay(bandpass(noise(0.08, 84), 800, 5000), 0.02), 0.7)
    return finish(mix(whine, crackle, (snap, 0.36)), 0.55)


def web_spit():
    """A spider spitting a web: a wet hiss that rises, with a thin falling whistle of silk as it flies."""
    hiss = gain(swell(bandpass(noise(0.45, 91), 2500, 9000), 0.03, 0.3), 0.55)
    silk = gain(swell(osc(glide(1800, 700, 0.4), 0.4, "sine"), 0.05, 0.3), 0.1)
    return finish(mix(hiss, silk), 0.5)


def web_stick():
    """The web landing: a soft sticky thud with a short wet smack on top."""
    thud = gain(decay(lowpass(noise(0.35, 92), 450), 0.09), 0.9)
    smack = gain(decay(bandpass(noise(0.1, 93), 900, 3500), 0.025), 0.5)
    return finish(mix(thud, (smack, 0.015)), 0.6)


def drain_gurgle():
    """PLACEHOLDER: something rising in a drain: a low bubbling gurgle that swells and breaks."""
    bubbles = gain(swell(tremolo(osc(glide(150, 260, 0.7), 0.7, "sine"), 14, 0.7), 0.15, 0.4), 0.5)
    wet = gain(swell(bandpass(noise(0.7, 101), 200, 1400), 0.2, 0.4), 0.5)
    return finish(mix(bubbles, wet), 0.5)


def drain_slither():
    """PLACEHOLDER: a long wet slither: filtered noise sliding up and down in pitch."""
    sl = gain(swell(bandpass(noise(0.8, 102), 600, 3800), 0.25, 0.45), 0.6)
    low = gain(swell(lowpass(noise(0.8, 103), 260), 0.3, 0.4), 0.5)
    return finish(mix(sl, low), 0.45)


def drain_slurp():
    """PLACEHOLDER: a tentacle whipping back down: a fast falling whoosh and a wet slurp."""
    whip = gain(decay(bandpass(noise(0.25, 104), 1200, 6000), 0.07), 0.6)
    slurp = gain(swell(osc(glide(900, 180, 0.3), 0.3, "sine"), 0.02, 0.22), 0.4)
    gulp = gain(decay(lowpass(noise(0.3, 105), 400), 0.1), 0.6)
    return finish(mix(whip, slurp, (gulp, 0.08)), 0.55)


def drain_drip():
    """PLACEHOLDER: a single drip into water."""
    plink = gain(decay(osc(glide(1500, 700, 0.1), 0.1, "sine"), 0.04), 0.7)
    return finish(plink, 0.3)


def ambush_scrape():
    """PLACEHOLDER: something big dragged along the other side of a wall: three slow rasps over a low grind, each nearer than the last."""
    grind = gain(swell(lowpass(noise(1.75, 901), 210), 1.2, 0.2), 0.7)
    rasps = []
    for i in range(3):
        rasp = tremolo(bandpass(noise(0.42, 902 + i), 700 + i * 150, 2600 + i * 500), 31 + i * 4, 0.7)
        rasps.append((gain(swell(rasp, 0.22, 0.14), 0.35 + i * 0.2), 0.1 + i * 0.52))
    return finish(mix(grind, *rasps), 0.6)


def ambush_sting():
    """PLACEHOLDER: the burst: a crack, a low slam and a sour cluster of strings that dies away."""
    crack = decay(bandpass(noise(0.3, 911), 500, 6000), 0.06)
    slam = decay(osc(glide(120, 34, 0.35), 0.9), 0.3)
    strings = [decay(lowpass(osc(f, 1.1, "saw", vibrato=0.012, vib_rate=7), 2600), 0.45) for f in (185, 196, 277, 294, 392)]
    return finish(mix(gain(crack, 0.8), gain(slam, 1.0), *[gain(s, 0.22) for s in strings]), 0.85)


def rest_sting():
    """PLACEHOLDER: a rest broken: a log cracks, and two low strings jar and stop short."""
    crack = decay(bandpass(noise(0.15, 931), 900, 5200), 0.03)
    strings = [decay(lowpass(osc(f, 0.6, "saw", vibrato=0.01, vib_rate=6), 1700), 0.2) for f in (110, 117, 165)]
    return finish(mix(gain(crack, 0.9), *[gain(s, 0.35) for s in strings]), 0.7)


def skull_drop():
    """PLACEHOLDER: a dry skull hitting stone: one hollow knock, then smaller and quicker ones as it rolls to rest."""
    knocks = []
    for i, at in enumerate((0.0, 0.17, 0.27, 0.33, 0.37)):
        knock = mix(decay(osc(520 + i * 45, 0.12, "tri"), 0.022), gain(decay(bandpass(noise(0.08, 921 + i), 700, 3400), 0.012), 0.7))
        knocks.append((gain(knock, 0.9 * 0.62 ** i), at))
    return finish(mix(gain(knocks[0][0], 1.0), *knocks[1:]), 0.7)


def bat_shriek():
    """PLACEHOLDER: a bat: three thin falling shrieks over leathery wingbeats."""
    shrieks = [(gain(swell(osc(glide(top, top * 0.55, 0.2), 0.2, "saw", 0.04, 38), 0.02, 0.12), 0.5), at) for top, at in ((3600, 0.0), (4100, 0.19), (3300, 0.42))]
    wings = [(gain(swell(lowpass(noise(0.07, 931 + i), 900), 0.02, 0.04), 0.8), i * 0.1) for i in range(8)]
    return finish(mix(gain(noise(0.8, 930), 0.001), *shrieks, *wings), 0.6)


def raise_dead():
    """PLACEHOLDER: a grave giving something back: a low groan rising over grinding earth, then bones knocking into place."""
    groan = gain(swell(lowpass(osc(glide(58, 92, 1.0), 1.0, "saw", 0.03, 5), 420), 0.35, 0.4), 0.7)
    earth = gain(swell(lowpass(noise(0.9, 141), 380), 0.25, 0.5), 0.6)
    knocks = [(gain(decay(bandpass(osc(f, 0.09, "tri"), 300, 2600), 0.02), 0.6), at) for f, at in ((620, 0.55), (760, 0.66), (540, 0.74), (880, 0.88))]
    return finish(mix(groan, earth, *knocks), 0.6)


def life_drain():
    """PLACEHOLDER: something drawn out in one long breath: a rising wet hiss and two dull heartbeats."""
    breath = gain(swell(bandpass(noise(0.6, 142), 500, 2400), 0.4, 0.12), 0.6)
    pull = gain(swell(osc(glide(140, 330, 0.55), 0.55, "sine"), 0.35, 0.15), 0.4)
    beat = decay(osc(glide(80, 45, 0.16), 0.16, "sine"), 0.06)
    return finish(mix(breath, pull, (beat, 0.05), (beat, 0.42)), 0.6)


def bone_armour():
    """PLACEHOLDER: dry bones clacking together, quicker and quicker, then a click as they lock."""
    clacks = [(gain(decay(bandpass(osc(f, 0.08, "tri"), 350, 3200), 0.018), 0.7), at)
              for f, at in ((700, 0.0), (590, 0.12), (820, 0.22), (640, 0.30), (900, 0.36), (720, 0.41), (520, 0.46))]
    lock = gain(decay(bandpass(noise(0.12, 143), 300, 1800), 0.03), 0.8)
    return finish(mix(*clacks, (lock, 0.5)), 0.6)


def enchant_fire():
    """PLACEHOLDER: a blade catching: a breath of flame rising along it over a faint steel ring."""
    breath = gain(swell(bandpass(noise(0.55, 151), 300, 1900), 0.18, 0.3), 0.8)
    ring = gain(decay(osc(1240, 0.5, "sine"), 0.16), 0.2)
    return finish(mix(breath, (ring, 0.04)), 0.6)


def enchant_frost():
    """PLACEHOLDER: ice creeping up steel: thin crackles, then a high cold ring."""
    cracks = [(gain(decay(bandpass(noise(0.05, 152 + i), 2200, 6500), 0.012), 0.6), at) for i, at in enumerate((0.0, 0.07, 0.12, 0.19, 0.23, 0.3))]
    ring = gain(decay(osc(2100, 0.5, "sine"), 0.18), 0.22)
    return finish(mix(*cracks, (ring, 0.22)), 0.6)


def enchant_shock():
    """PLACEHOLDER: sparks crawling up steel: a rough low buzz in three spurts and a snap."""
    buzz = [(gain(decay(bandpass(osc(f, 0.12, "saw"), 400, 4200), 0.05), 0.5), at) for f, at in ((92, 0.0), (118, 0.11), (150, 0.2))]
    snap = gain(decay(bandpass(noise(0.08, 159), 1400, 6000), 0.02), 0.8)
    return finish(mix(*buzz, (snap, 0.3)), 0.6)


def _rustle(sec, seed, lo=900, hi=5200):
    return swell(tremolo(bandpass(noise(sec, seed), lo, hi), 17, 0.7), sec * 0.3, sec * 0.5)


def shape_bear():
    """PLACEHOLDER: fur coming in, then a deep slow growl."""
    growl = tremolo(lowpass(osc(glide(96, 58, 0.8, 1.2), 0.8, "saw", vibrato=0.05, vib_rate=20), 700), 19, 0.5)
    rasp = tremolo(bandpass(noise(0.8, 161), 200, 1200), 19, 0.5)
    return finish(mix(gain(_rustle(0.35, 160), 0.35), (swell(mix(growl, gain(rasp, 0.4)), 0.1, 0.4), 0.2)), 0.8)


def shape_wolf():
    """PLACEHOLDER: fur coming in, then a short snarl, higher and quicker than the bear's."""
    snarl = tremolo(bandpass(osc(glide(170, 120, 0.5, 1.2), 0.5, "saw", vibrato=0.06, vib_rate=30), 150, 1900), 31, 0.5)
    rasp = tremolo(bandpass(noise(0.5, 163), 700, 3200), 31, 0.5)
    return finish(mix(gain(_rustle(0.3, 162), 0.35), (swell(mix(snarl, gain(rasp, 0.5)), 0.05, 0.3), 0.18)), 0.7)


def change_back():
    """PLACEHOLDER: the fur falling away: a dry rustle and a long breath out."""
    return finish(mix(_rustle(0.4, 164), (gain(swell(bandpass(noise(0.45, 165), 300, 1300), 0.08, 0.35), 0.6), 0.2)), 0.5)


def poultice():
    """PLACEHOLDER: leaves crushed in a fist and pressed on, wet."""
    crush = [(gain(_rustle(0.13, 166 + i), 0.8), at) for i, at in enumerate((0.0, 0.14, 0.27))]
    press = gain(decay(bandpass(noise(0.2, 169), 120, 700), 0.07, attack=0.02), 1.0)
    return finish(mix(*crush, (press, 0.42)), 0.55)


def reclaim():
    """PLACEHOLDER: roots working into stone: slow creaks, grit falling, a low hum under them."""
    creaks = [(gain(decay(bandpass(osc(glide(f, f * 1.5, 0.22), 0.22, "saw", vibrato=0.08, vib_rate=37), 250, 1700), 0.12, attack=0.03), 0.5), at)
              for f, at in ((70, 0.0), (88, 0.24), (62, 0.5))]
    grit = gain(swell(bandpass(noise(0.9, 170), 1500, 5000), 0.4, 0.4), 0.18)
    hum = gain(swell(osc(98, 1.0, "sine"), 0.3, 0.5), 0.35)
    return finish(mix(*creaks, grit, hum), 0.6)


def _bell(freq, seconds=1.2, tau=0.4):
    """A small old bell: a few partials, each dying at its own rate."""
    return mix(*[gain(decay(osc(freq * r, seconds, "sine"), tau * k), g) for r, k, g in ((1.0, 1.0, 0.5), (2.01, 0.6, 0.25), (2.74, 0.4, 0.16), (5.1, 0.15, 0.08))])


def lay_on_hands():
    """PLACEHOLDER: two warm notes swelling together, a breath over them."""
    warm = mix(gain(swell(osc(262, 1.0, "sine"), 0.25, 0.5), 0.5), (gain(swell(osc(392, 0.85, "sine"), 0.2, 0.5), 0.4), 0.15))
    return finish(mix(warm, gain(swell(bandpass(noise(0.8, 171), 600, 2200), 0.3, 0.4), 0.15)), 0.55)


def judgement():
    """PLACEHOLDER: a bell struck once, low, and a rising hum: it is ready."""
    return finish(mix(_bell(294, 1.1), (gain(swell(osc(glide(147, 220, 0.7), 0.7, "sine"), 0.4, 0.25), 0.3), 0.05)), 0.6)


def judgement_hit():
    """PLACEHOLDER: the bell again, high and hard, with a crack of light over it."""
    return finish(mix(_bell(587, 0.9, 0.25), gain(decay(bandpass(noise(0.25, 172), 1200, 6000), 0.06), 0.6), gain(decay(osc(glide(160, 70, 0.25), 0.25, "sine"), 0.1), 0.6)), 0.75)


def vow_broken():
    """PLACEHOLDER: two bell notes going down, the second a little flat."""
    return finish(mix(_bell(294, 1.0), (_bell(205, 1.4), 0.4)), 0.55)


def vow_restored():
    """PLACEHOLDER: the same two, going up and true."""
    return finish(mix(_bell(220, 1.0), (_bell(294, 1.4), 0.3)), 0.5)


def slime_gloop():
    """Slimes about to merge (and merging, played lower): three wet blips sliding down over a low squelch."""
    squelch = gain(decay(lowpass(noise(0.55, 95), 320), 0.2), 0.9)
    blips = [gain(decay(osc(glide(560 - 110 * i, 170, 0.16), 0.16, "sine"), 0.07), 0.55) for i in range(3)]
    return finish(mix(squelch, (blips[0], 0.02), (blips[1], 0.13), (blips[2], 0.26)), 0.6)


def pickup():
    return finish(mix(decay(osc(660, 0.1), 0.05), (decay(osc(990, 0.14), 0.07), 0.06)), 0.45)


def drop():
    return finish(thud(150, 90, 0.05, 0.16, 15, 0.5, 800), 0.5)


def swing():
    return finish(swell(highpass(lowpass(noise(0.24, 16), 3000), 500), 0.05, 0.16), 0.55)


def whiff():
    return finish(swell(highpass(noise(0.15, 17), 1200), 0.02, 0.1), 0.3)


def hit():
    return finish(mix(thud(180, 55, 0.06, 0.28, 18, 0.9, 1500)), 0.85)


def crit_hit():
    return finish(mix(thud(140, 40, 0.1, 0.42, 40, 1.0, 2000), gain(decay(highpass(noise(0.1, 41), 1500), 0.02), 0.6)), 0.88)


def crit_hurt():
    return finish(mix(decay(osc(glide(420, 90, 0.35), 0.36, "saw"), 0.14), gain(decay(bandpass(noise(0.3, 42), 300, 2200), 0.09), 0.7)), 0.8)


def fumble():
    """Something metal hits the floor, bounces, and settles: clumsy, not painful."""
    return finish(mix(metal_click(43), (gain(metal_click(44), 0.7), 0.11), (gain(metal_click(45), 0.45), 0.19), (thud(120, 80, 0.05, 0.12, 46, 0.4, 700), 0.02)), 0.55)


def throw():
    return finish(mix(swell(highpass(noise(0.2, 19), 800), 0.03, 0.12), gain(decay(osc(1800, 0.12), 0.05), 0.2)), 0.5)


def monster_attack():
    return finish(swell(lowpass(osc(70, 0.38, "saw", vibrato=0.05, vib_rate=28), 500), 0.05, 0.2), 0.6)


def monster_hurt():
    return finish(mix(decay(osc(glide(320, 110, 0.25), 0.26, "tri"), 0.1), gain(decay(bandpass(noise(0.2, 20), 400, 1800), 0.05), 0.5)), 0.65)


def monster_die():
    return finish(tremolo(decay(osc(glide(380, 50, 0.7, 1.5), 0.75, "saw"), 0.3), 18, 0.5), 0.65)


def hero_hurt():
    return finish(mix(decay(osc(glide(240, 170, 0.2), 0.2, "tri"), 0.08), gain(decay(lowpass(noise(0.15, 21), 900), 0.04), 0.5)), 0.6)


def hero_die():
    return finish(lowpass(decay(osc(glide(300, 60, 0.9, 1.5), 0.95, "saw"), 0.45), 600), 0.7)


def potion():
    pops = []
    rnd = random.Random(22)
    for i in range(6):
        f0 = 350 + rnd.uniform(0, 150)
        pops.append((decay(osc(glide(f0, f0 * 2.2, 0.05), 0.07), 0.02), 0.06 * i + rnd.uniform(0, 0.02)))
    gulp = (decay(osc(glide(220, 110, 0.12), 0.15), 0.06), 0.5)
    return finish(mix(*pops, gulp), 0.5)


def zap():
    return finish(mix(decay(lowpass(osc(glide(1800, 250, 0.35), 0.38, "saw"), 3000), 0.15), gain(decay(highpass(noise(0.3, 23), 3000), 0.1), 0.3)), 0.6)


def fireball():
    """A rising rush of flame: breathy noise swelling up, with a low saw growl underneath."""
    rush = swell(bandpass(noise(0.55, 61), 300, 2200), 0.3, 0.2)
    growl = swell(lowpass(osc(glide(90, 200, 0.5, 0.6), 0.55, "saw"), 700), 0.25, 0.25)
    return finish(mix(rush, gain(growl, 0.6)), 0.6)


def explosion():
    """A boom: a sine dropping into the floor, a rumble of low noise, a crackle of embers."""
    boom = decay(osc(glide(150, 36, 0.35), 0.9), 0.3)
    rumble = decay(lowpass(noise(0.9, 41), 700), 0.28)
    crackle = decay(highpass(noise(0.7, 42), 2500), 0.09)
    return finish(mix(boom, gain(rumble, 0.9), gain(crackle, 0.3)), 0.85)


def chord_tone(freq, sec, tau):
    return mix(decay(osc(freq, sec), tau), gain(decay(osc(freq * 2, sec), tau * 0.6), 0.3))


def heal():
    return finish(mix(chord_tone(523.25, 0.5, 0.25), (chord_tone(659.25, 0.5, 0.25), 0.09), (chord_tone(783.99, 0.6, 0.3), 0.18)), 0.55)


def shield():
    a = mix(osc(520, 0.7), osc(524, 0.7), gain(osc(1040, 0.7), 0.3))
    return finish(tremolo(swell(a, 0.15, 0.5), 8, 0.4), 0.5)


def bless():
    a = mix(osc(392, 1.0), osc(493.88, 1.0), osc(587.33, 1.0), gain(osc(784, 1.0), 0.25))
    return finish(swell(a, 0.25, 0.55), 0.5)


def level_tick():
    """The level-up screen: a number lands. A soft, low wooden tap with a faint warm ring, quieter than a UI click."""
    return finish(mix(decay(osc(330, 0.12), 0.03), gain(decay(osc(660, 0.12), 0.05), 0.25)), 0.3)


def level_chime():
    """The level-up screen: the last number has landed. One low warm chime (a soft open fifth that fades), no fanfare."""
    a = mix(osc(196, 1.6), gain(osc(293.66, 1.6), 0.6), gain(osc(392, 1.6), 0.25))
    return finish(decay(a, 0.55, attack=0.02), 0.42)


def ui_click():
    return finish(mix(decay(osc(1200, 0.05), 0.012), gain(decay(osc(800, 0.05), 0.012), 0.5)), 0.35)


def ui_swap():
    return finish(mix(decay(osc(900, 0.05), 0.012), (decay(osc(1200, 0.06), 0.015), 0.055)), 0.4)


def save():
    return finish(mix(decay(osc(660, 0.12), 0.05), (decay(osc(880, 0.2), 0.08), 0.07)), 0.45)


def load():
    return finish(mix(decay(osc(880, 0.12), 0.05), (decay(osc(660, 0.2), 0.08), 0.07)), 0.45)


def level_complete():
    notes = [(392, 0.0, 0.14), (523.25, 0.14, 0.14), (659.25, 0.28, 0.14), (783.99, 0.42, 0.5)]
    layers = [(swell(mix(osc(f, d + 0.05, "tri"), gain(osc(f * 2, d + 0.05), 0.2)), 0.01, 0.06 if d < 0.2 else 0.3), t) for f, t, d in notes]
    return finish(mix(*layers), 0.55)


def game_over():
    notes = [(392, 0.0, 0.32), (349.23, 0.32, 0.32), (311.13, 0.64, 0.32), (261.63, 0.96, 0.9)]
    layers = [(swell(lowpass(osc(f, d + 0.05, "saw"), 1200), 0.02, d * 0.6), t) for f, t, d in notes]
    return finish(mix(*layers), 0.55)


# name -> (function, sound name -> files). A tuple of seeds makes variants (name, name_2, ...).
SOUNDS = {
    "step": (step, (30, 31, 32)),
    "turn": (turn, None), "bump": (bump, None),
    "door_open": (door_open, None), "door_close": (door_close, None), "door_locked": (door_locked, None),
    "unlock": (unlock, None), "lever": (lever, None), "plate": (plate, None),
    "ambush_scrape": (ambush_scrape, None), "ambush_sting": (ambush_sting, None), "rest_sting": (rest_sting, None), "skull_drop": (skull_drop, None), "bat_shriek": (bat_shriek, None),
    "trap_set": (trap_set, None), "trap_snap": (trap_snap, None), "sizzle": (sizzle, None), "shaman_cast": (shaman_cast, None), "troll_roar": (troll_roar, None), "rage": (rage, None), "song_marching": (song_marching, None), "song_supper": (song_supper, None), "song_patience": (song_patience, None), "song_stop": (song_stop, None), "strum": (strum, None), "shield_block": (shield_block, None), "raise_dead": (raise_dead, None), "life_drain": (life_drain, None), "bone_armour": (bone_armour, None), "enchant_fire": (enchant_fire, None), "enchant_frost": (enchant_frost, None), "enchant_shock": (enchant_shock, None), "shape_bear": (shape_bear, None), "shape_wolf": (shape_wolf, None), "change_back": (change_back, None), "poultice": (poultice, None), "reclaim": (reclaim, None), "lay_on_hands": (lay_on_hands, None), "judgement": (judgement, None), "judgement_hit": (judgement_hit, None), "vow_broken": (vow_broken, None), "vow_restored": (vow_restored, None), "web_spit": (web_spit, None), "web_stick": (web_stick, None), "slime_gloop": (slime_gloop, None), "drain_gurgle": (drain_gurgle, None), "drain_slither": (drain_slither, None), "drain_slurp": (drain_slurp, None), "drain_drip": (drain_drip, None),
    "pickup": (pickup, None), "drop": (drop, None),
    "swing": (swing, None), "whiff": (whiff, None), "hit": (hit, None), "throw": (throw, None),
    "crit_hit": (crit_hit, None), "crit_hurt": (crit_hurt, None), "fumble": (fumble, None),
    "monster_attack": (monster_attack, None), "monster_hurt": (monster_hurt, None), "monster_die": (monster_die, None),
    "hero_hurt": (hero_hurt, None), "hero_die": (hero_die, None),
    "potion": (potion, None), "zap": (zap, None), "heal": (heal, None), "shield": (shield, None), "bless": (bless, None), "rumble": (rumble, None), "thunder": (thunder, None), "lightning": (lightning, None),"portcullis": (portcullis, None), "fireball": (fireball, None), "explosion": (explosion, None),
    "level_tick": (level_tick, None), "level_chime": (level_chime, None),
    "ui_click": (ui_click, None), "ui_swap": (ui_swap, None), "save": (save, None), "load": (load, None),
    "level_complete": (level_complete, None), "game_over": (game_over, None),
}


# --------------------------------------------------------------------------
# The ambient loop
# --------------------------------------------------------------------------

LOOP_SECONDS = 24


def dungeon_drone():
    """Low humming chord, a faint wind and a few drips. Every tone completes a whole number of
    cycles in the loop, and so does every slow swell, so the last sample runs straight into the first
    with no seam."""
    n = RATE * LOOP_SECONDS
    rnd = random.Random(40)

    def exact(f):  # The nearest frequency with a whole number of cycles in the loop.
        return round(f * LOOP_SECONDS) / LOOP_SECONDS

    tones = []  # (frequency, amplitude, swell cycles per loop, phase)
    for f, a in ((55, 0.5), (82.5, 0.3), (110.0, 0.2), (164.5, 0.12), (220, 0.06)):
        tones.append((exact(f), a, rnd.randint(1, 3), rnd.uniform(0, 1)))
    for _ in range(16):  # The wind: many quiet tones, each swelling on its own slow cycle.
        tones.append((exact(rnd.uniform(140, 800)), rnd.uniform(0.01, 0.03), rnd.randint(1, 6), rnd.uniform(0, 1)))
    out = [0.0] * n
    for f, a, m, ph in tones:
        for i in range(n):
            t = i / RATE
            swell_ = 0.65 + 0.35 * math.sin(TAU * (m * t / LOOP_SECONDS + ph))
            out[i] += a * swell_ * math.sin(TAU * (f * t + ph))
    for when, freq in ((4.2, 1380), (11.7, 1210), (19.3, 1560)):  # Drips: a ping and two fading echoes.
        for k, level in enumerate((1.0, 0.35, 0.12)):
            ping = decay(osc(freq, 0.6), 0.07)
            start = int((when + 0.23 * k) * RATE)
            for i, s in enumerate(ping):
                out[start + i] += 0.12 * level * s
    top = max(abs(s) for s in out)
    return [s * 0.5 / top for s in out]


# --------------------------------------------------------------------------
# Writing
# --------------------------------------------------------------------------

def write_wav(path, samples):
    path.parent.mkdir(parents=True, exist_ok=True)
    data = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767)) for s in samples)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)
    return path


def build(out=OUT_DIR, only=None):
    """Write every sound (or just `only`). Returns the paths written."""
    out = Path(out)
    written = []
    for name, (fn, seeds) in SOUNDS.items():
        if only and only != name:
            continue
        if seeds:
            for i, seed in enumerate(seeds):
                suffix = "" if i == 0 else f"_{i + 1}"
                written.append(write_wav(out / "sfx" / f"{name}{suffix}.wav", fn(seed)))
        else:
            written.append(write_wav(out / "sfx" / f"{name}.wav", fn()))
    if not only or only == "dungeon_drone":
        written.append(write_wav(out / "music" / "dungeon_drone.wav", dungeon_drone()))
    return written


def main(argv=None):
    ap = argparse.ArgumentParser(description="Generate the game's sound effects and ambient loop.")
    ap.add_argument("--only", help="just this sound (a name from --list)")
    ap.add_argument("--out", default=str(OUT_DIR), help="output folder (default: audio/ in the project)")
    ap.add_argument("--list", action="store_true", help="list the sound names and exit")
    args = ap.parse_args(argv)
    if args.list:
        print("\n".join(sorted(list(SOUNDS) + ["dungeon_drone"])))
        return 0
    paths = build(args.out, args.only)
    for p in paths:
        print(f"    wrote {p.relative_to(PROJECT_ROOT) if PROJECT_ROOT in p.parents else p}")
    print(f"{len(paths)} file(s)")
    return 0 if paths else 1


if __name__ == "__main__":
    sys.exit(main())
