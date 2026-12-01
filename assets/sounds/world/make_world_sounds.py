"""Makes the world's sounds in this folder: footsteps, engines, wind, music.

Two kinds of file come out of it, both CC0 (see assets/LICENSES.md):

* Cut from Kenney's CC0 packs (Impact, Sci-Fi, Foley, RPG Audio and
  Interface Sounds, kenney.nl): the footsteps ("step_<ground>_N"), the
  engine loops ("engine_<kind>") and the voices of `VOICES` ("<voice>_N":
  melee, hits, reloads, looting, bullet impacts, the phone and the watch). Pass the folder the packs' .ogg files were put in with
  --kenney; without it those files are left as they are. The crowd's
  murmur ("crowd_murmur") is layered from Kenney's CC0 Voiceover Pack,
  passed with --voices.
* Made here from nothing but code (no samples, nothing to credit): the
  cold wind ("wind_cold"), the tyre squeal ("skid"), the cheer's claps
  ("emote_cheer_N"), the dance's beat ("emote_dance") and the music: the
  plaza's ("music_plaza"), Ashfront's ("music_ashfront") and Frostline's
  ("music_frostline").

Run with plain Python 3 and numpy; it writes .ogg through ffmpeg
(libvorbis) beside itself.

    python3 assets/sounds/world/make_world_sounds.py [--kenney DIR] [--voices DIR] [names]

names: steps, engines, voices, melee, claps, dance, murmur, skid, wind,
music, ashfront_music, frostline_music (all when none is given). "melee"
layers the melee hits from the voices already made here.
"""

import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))


# --------------------------------------------------------------------------
# Files in and out
# --------------------------------------------------------------------------

def read(path, sr):
    """Any file ffmpeg reads, as mono float samples at `sr`."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "1",
            "-ar", str(sr), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)


def write_ogg(name, x, sr, quality=4):
    """`x` mono (n) or stereo (n, 2), written as <name>.ogg beside this script."""
    x = np.clip(x, -1.0, 1.0)
    pcm = (x * 32000).astype(np.int16)
    channels = 1 if pcm.ndim == 1 else pcm.shape[1]
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = os.path.join(tmp, "out.wav")
        with wave.open(wav_path, "wb") as w:
            w.setnchannels(channels)
            w.setsampwidth(2)
            w.setframerate(sr)
            w.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav_path, "-c:a", "libvorbis",
                "-q:a", str(quality), os.path.join(HERE, name + ".ogg")], check=True)
    print("wrote", name + ".ogg")


def norm(x, peak=0.9):
    m = np.max(np.abs(x))
    return x if m < 1e-9 else x / m * peak


def fft_filter(x, sr, low=0.0, high=None, slope=2.0):
    """A gentle band (no ringing): each side falls off as (f/edge)^slope."""
    spec = np.fft.rfft(x, axis=0)
    f = np.fft.rfftfreq(x.shape[0], 1.0 / sr)
    gain = np.ones_like(f)
    if low > 0.0:
        gain *= 1.0 / (1.0 + (low / np.maximum(f, 1e-3)) ** (2 * slope))
    if high is not None:
        gain *= 1.0 / (1.0 + (f / high) ** (2 * slope))
    if spec.ndim == 2:
        gain = gain[:, None]
    return np.fft.irfft(spec * gain, n=x.shape[0], axis=0)


def trim(x, sr, floor=0.01, tail=0.03):
    """Cuts the silence off both ends, leaving `tail` s of fade after."""
    loud = np.nonzero(np.abs(x) > floor * np.max(np.abs(x)))[0]
    if loud.size == 0:
        return x
    start = max(loud[0] - int(0.002 * sr), 0)
    end = min(loud[-1] + int(tail * sr), len(x))
    y = x[start:end].copy()
    fade = min(int(tail * sr), len(y))
    y[-fade:] *= np.linspace(1.0, 0.0, fade)
    return y


def seam_loop(x, sr, fade=0.4):
    """A clip that loops with no click: its tail crossfaded into its head."""
    n = int(fade * sr)
    head = x[:n]
    tail = x[-n:]
    k = np.linspace(0.0, 1.0, n)
    out = x[:-n].copy()
    out[:n] = head * np.sqrt(k) + tail * np.sqrt(1.0 - k)
    return out


# --------------------------------------------------------------------------
# Footsteps and engines, cut from Kenney's CC0 packs
# --------------------------------------------------------------------------

STEP_SR = 22050

## Each ground's footsteps: (Kenney files it is cut from, how it is shaped).
STEPS = {
    # Concrete, metal decks, rock, packed salt, ice: a short hard tap.
    "hard": ("footstep_concrete_00%d", "tap"),
    # Ash, dirt and gravel: the tap dulled, with a little grit under it.
    "dirt": ("footstep_concrete_00%d", "dirt"),
    "snow": ("footstep_snow_00%d", "plain"),
    # Grass, moss and mud: a soft rustle.
    "soft": ("footstep_grass_00%d", "soft"),
    "wood": ("footstep_wood_00%d", "plain"),
}


def make_steps(kenney):
    for ground, (pattern, shape) in STEPS.items():
        for i in range(5):
            x = read(os.path.join(kenney, pattern % i + ".ogg"), STEP_SR)
            if shape == "dirt":
                grit = read(os.path.join(kenney, "footstep_grass_00%d.ogg" % i), STEP_SR)
                grit = fft_filter(grit[: int(0.22 * STEP_SR)], STEP_SR, high=2500.0)
                grit *= np.linspace(1.0, 0.0, len(grit)) ** 2
                tap = fft_filter(x, STEP_SR, high=1800.0)
                y = np.zeros(max(len(tap), len(grit)))
                y[: len(tap)] += norm(tap, 1.0)
                y[: len(grit)] += norm(grit, 0.45)
                x = y
            elif shape == "soft":
                # A grass step runs most of a second: keep its first part.
                x = x[: int(0.32 * STEP_SR)] * np.linspace(1.0, 0.0, int(0.32 * STEP_SR)) ** 1.5
            x = trim(x, STEP_SR)
            write_ogg("step_%s_%d" % (ground, i + 1), norm(x, 0.9), STEP_SR, 3)


ENGINE_SR = 22050

## Each kind of machine's engine: the Kenney loop it is cut from. Played on
## and on, pitched by speed (`EngineSound`).
ENGINES = {
    # Bikes, buggies and walkers: a low motor rumble.
    "ground": "spaceEngineLow_004",
    # Hoverbikes: a smaller, higher whine.
    "hover": "spaceEngineSmall_002",
    # Anything that flies: a big turbine roar.
    "air": "spaceEngineLarge_002",
}


def make_engines(kenney):
    for kind, source in ENGINES.items():
        x = read(os.path.join(kenney, source + ".ogg"), ENGINE_SR)
        write_ogg("engine_" + kind, norm(seam_loop(x, ENGINE_SR), 0.8), ENGINE_SR, 3)


# --------------------------------------------------------------------------
# The cold wind, from code
# --------------------------------------------------------------------------

WIND_SR = 22050
WIND_LENGTH = 40.0


def periodic(t, length, harmonics, rng):
    """A slow wander that comes back to where it started after `length` s,
    so the loop it shapes has no seam: a few sines whole cycles long."""
    out = np.zeros_like(t)
    for k in harmonics:
        out += np.sin(2 * np.pi * k * t / length + rng.uniform(0, 2 * np.pi)) / k
    return out


def band_noise(n, sr, rng, centre, width):
    """Noise only in a band, made in the frequency domain so it loops."""
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1.0 / sr)
    spec *= np.exp(-0.5 * ((f - centre) / width) ** 2)
    return norm(np.fft.irfft(spec, n=n), 1.0)


def make_wind():
    """A cold wind over open snow: a low roar that gusts, and two thin
    whistles that come and go with the gusts. Every part is built whole
    cycles of the loop long, so it plays on and on with no seam."""
    rng = np.random.default_rng(7)
    n = int(WIND_LENGTH * WIND_SR)
    t = np.arange(n) / WIND_SR
    # The roar: noise falling off toward the top like far-off air moving.
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1.0 / WIND_SR)
    spec *= 1.0 / (1.0 + (f / 180.0) ** 2) * (1.0 / (1.0 + (25.0 / np.maximum(f, 1e-3)) ** 4))
    roar = norm(np.fft.irfft(spec, n=n), 1.0)
    # Gusts: a slow swell of the whole, and the brighter air riding it.
    gust = 0.5 + 0.5 * np.tanh(1.6 * periodic(t, WIND_LENGTH, [2, 3, 5, 7], rng))
    hiss = band_noise(n, WIND_SR, rng, 1400.0, 700.0)
    low_whistle = band_noise(n, WIND_SR, rng, 620.0, 18.0)
    high_whistle = band_noise(n, WIND_SR, rng, 910.0, 14.0)
    sway = 0.5 + 0.5 * periodic(t, WIND_LENGTH, [3, 4], rng) / 1.3
    whistle = (low_whistle * sway + high_whistle * (1.0 - sway)) * gust ** 3
    x = roar * (0.55 + 0.45 * gust) + hiss * 0.12 * gust ** 2 + whistle * 0.16
    write_ogg("wind_cold", norm(x, 0.8), WIND_SR, 3)


# --------------------------------------------------------------------------
# The plaza's music, from code
# --------------------------------------------------------------------------

MUSIC_SR = 44100
BPM = 72.0
BEAT = 60.0 / BPM
BAR = BEAT * 4
## Two bars a chord, eight chords a pass: D minor, falling and climbing back
## up through its brighter chords, the last one (A major) leading home.
CHORDS = [
    ("D", [50, 53, 57, 62]),   # Dm
    ("Bb", [46, 53, 58, 62]),  # Bb
    ("F", [41, 53, 57, 60]),   # F
    ("C", [48, 52, 55, 60]),   # C
    ("D", [50, 53, 57, 62]),   # Dm
    ("G", [43, 55, 58, 62]),   # Gm
    ("Bb", [46, 53, 58, 62]),  # Bb
    ("A", [45, 52, 57, 61]),   # A
]
BARS_PER_CHORD = 2
## What plays in each pass of the eight chords; the track is the passes in
## order and loops back to the first, which the last leads into.
PASSES = [
    {"pad": 0.55, "bass": False, "arp": False, "drums": False},  # the city at rest
    {"pad": 0.75, "bass": True, "arp": True, "drums": False},    # it wakes
    {"pad": 0.9, "bass": True, "arp": True, "drums": True},      # all of it
    {"pad": 1.0, "bass": False, "arp": True, "drums": False},    # the lift, easing off
]


def hz(midi):
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def pad_note(n, f, bright, rng):
    """A warm pad voice: three detuned saws, built from their harmonics
    with the top rolled off by `bright` (0 dark, 1 open)."""
    t = np.arange(n) / MUSIC_SR
    out = np.zeros(n)
    for cents in (-7.0, 0.0, 6.0):
        fd = f * 2.0 ** (cents / 1200.0)
        phase = rng.uniform(0, 2 * np.pi)
        for h in range(1, 13):
            if fd * h > 9000.0:
                break
            roll = np.exp(-(h - 1) / (1.5 + 4.0 * bright))
            out += np.sin(2 * np.pi * fd * h * t + phase * h) * roll / h
    # A slow breath in the level, so it never sits dead still.
    out *= 0.85 + 0.15 * np.sin(2 * np.pi * t / (BAR * 1.5) + rng.uniform(0, 6.28))
    return out / 3.0


def pluck(n, f):
    """A soft glassy pluck for the arpeggio."""
    t = np.arange(n) / MUSIC_SR
    tone = np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * 2 * f * t) + 0.12 * np.sin(2 * np.pi * 3 * f * t)
    return tone * np.exp(-t / 0.32) * np.clip(t / 0.004, 0, 1)


def kick(n):
    t = np.arange(n) / MUSIC_SR
    f = 42.0 + 50.0 * np.exp(-t / 0.035)
    return np.sin(2 * np.pi * np.cumsum(f) / MUSIC_SR) * np.exp(-t / 0.22)


def place(out, sig, at, gain=(1.0, 1.0)):
    """Adds `sig` (mono) into stereo `out` at sample `at`, wrapping round
    the end: the track loops, so what rings past its end rings into its start."""
    n = len(sig)
    idx = (np.arange(n) + at) % out.shape[0]
    out[idx, 0] += sig * gain[0]
    out[idx, 1] += sig * gain[1]


def make_music():
    """The plaza's track: slow, wide pads under a city that never sleeps,
    a pulse of bass and a glassy arpeggio coming in and going, and a soft
    beat in the third pass. About three and a half minutes, looping with
    no seam (everything that rings past the end rings into the start)."""
    rng = np.random.default_rng(1)
    chord_len = BAR * BARS_PER_CHORD
    pass_len = chord_len * len(CHORDS)
    total = int(round(pass_len * len(PASSES) * MUSIC_SR))
    dry = np.zeros((total, 2))
    arp_bus = np.zeros((total, 2))
    chord_n = int(chord_len * MUSIC_SR)
    fade = int(1.6 * MUSIC_SR)
    for p, part in enumerate(PASSES):
        bright = 0.25 + 0.6 * (part["pad"] - 0.55) / 0.45
        for c, (_, notes) in enumerate(CHORDS):
            start = int(round((p * pass_len + c * chord_len) * MUSIC_SR))
            # The pad: each chord swells in over the last one's fade.
            n = chord_n + fade
            env = np.ones(n)
            env[:fade] = np.sin(np.linspace(0, np.pi / 2, fade)) ** 2
            env[-fade:] = np.cos(np.linspace(0, np.pi / 2, fade)) ** 2
            for k, note in enumerate(notes[1:]):
                voice = pad_note(n, hz(note), bright, rng) * env * 0.11 * part["pad"]
                pan = 0.5 + (k - 1) * 0.28
                place(dry, voice, start - fade // 2, (np.sqrt(1 - pan), np.sqrt(pan)))
            root = hz(notes[0])
            # A low drone on the root under every pass.
            drone = np.sin(2 * np.pi * root / 2 * np.arange(n) / MUSIC_SR) * env * 0.09
            place(dry, drone, start - fade // 2, (0.7, 0.7))
            if part["bass"]:
                # The bass: eighth notes on the root, each swelling in late
                # like a pump, so it moves without a hard edge.
                step = int(BEAT / 2 * MUSIC_SR)
                for e in range(int(chord_len / (BEAT / 2))):
                    t = np.arange(step) / MUSIC_SR
                    shape = np.sin(np.pi * np.clip(t / (BEAT / 2), 0, 1)) ** 1.5
                    tone = np.sin(2 * np.pi * root * t) + 0.25 * np.sin(4 * np.pi * root * t)
                    place(dry, tone * shape * 0.16, start + e * step, (0.7, 0.7))
            if part["arp"]:
                # The arpeggio, an octave up: root, fifth, tenth, fifth and on.
                tones = [notes[1] + 12, notes[2] + 12, notes[3] + 12, notes[2] + 12,
                        notes[1] + 24, notes[3] + 12, notes[2] + 12, notes[3] + 12]
                step = int(BEAT / 2 * MUSIC_SR)
                for e in range(int(chord_len / (BEAT / 2))):
                    note = tones[e % len(tones)]
                    level = 0.07 * (0.75 + 0.25 * (e % 2 == 0))
                    pan = 0.3 if e % 2 == 0 else 0.7
                    place(arp_bus, pluck(int(1.2 * MUSIC_SR), hz(note)) * level, start + e * step,
                            (np.sqrt(1 - pan), np.sqrt(pan)))
            if part["drums"]:
                beat_n = int(BEAT * MUSIC_SR)
                for b in range(int(chord_len / BEAT)):
                    at = start + b * beat_n
                    if b % 2 == 0:
                        place(dry, kick(int(0.5 * MUSIC_SR)) * 0.22, at, (0.7, 0.7))
                    # A soft tick on the off-beat.
                    tick = rng.standard_normal(int(0.05 * MUSIC_SR))
                    tick = np.diff(tick, prepend=0.0) * np.exp(-np.arange(len(tick)) / (0.012 * MUSIC_SR))
                    place(dry, tick * 0.025, at + beat_n // 2, (0.55, 0.85) if b % 2 else (0.85, 0.55))
    # The arpeggio's echo: a dotted eighth, crossing sides, wrapping round.
    delay = int(BEAT * 0.75 * MUSIC_SR)
    echo = arp_bus.copy()
    tap = arp_bus.copy()
    for k in range(1, 5):
        tap = np.roll(tap[:, ::-1], delay, axis=0) * 0.42
        echo += fft_filter(tap, MUSIC_SR, high=3500.0)
    mix = dry + echo
    # A big dark hall round it all: a long decaying noise, convolved round
    # the loop (circular, so the tail of the end lands on the start).
    ir_n = int(3.2 * MUSIC_SR)
    decay = np.exp(-np.arange(ir_n) / (0.9 * MUSIC_SR))
    wet = np.zeros_like(mix)
    for ch in range(2):
        ir = np.zeros(total)
        ir[:ir_n] = rng.standard_normal(ir_n) * decay
        ir = fft_filter(ir, MUSIC_SR, low=120.0, high=4000.0)
        ir /= np.sqrt(np.sum(ir ** 2))
        wet[:, ch] = np.fft.irfft(np.fft.rfft(mix[:, ch]) * np.fft.rfft(ir), n=total)
    out = mix * 0.7 + wet * 0.55
    out = fft_filter(out, MUSIC_SR, low=28.0)
    out = np.tanh(out * 1.4) / 1.4
    rms = np.sqrt(np.mean(out ** 2))
    out *= 0.13 / rms
    out = np.clip(out, -0.97, 0.97)
    write_ogg("music_plaza", out, MUSIC_SR, 4)


def _hall(mix, rng, seconds, decay_s, low=120.0, high=4000.0):
    """A big room round a stereo `mix`: long decaying noise, convolved (the
    tail past the end is cut, since these pieces do not loop)."""
    n = mix.shape[0]
    ir_n = int(seconds * MUSIC_SR)
    decay = np.exp(-np.arange(ir_n) / (decay_s * MUSIC_SR))
    wet = np.zeros_like(mix)
    size = 1 << int(np.ceil(np.log2(n + ir_n)))
    for ch in range(2):
        ir = rng.standard_normal(ir_n) * decay
        ir = fft_filter(ir, MUSIC_SR, low=low, high=high)
        ir /= np.sqrt(np.sum(ir ** 2))
        wet[:, ch] = np.fft.irfft(np.fft.rfft(mix[:, ch], size) * np.fft.rfft(ir, size), size)[:n]
    return wet


def _finish(out, name, rms_to=0.11):
    """Rolls off the rumble, rounds the peaks, sets the level, fades the
    piece's very ends and writes it."""
    out = fft_filter(out, MUSIC_SR, low=30.0)
    out = np.tanh(out * 1.3) / 1.3
    out *= rms_to / np.sqrt(np.mean(out ** 2))
    k = int(0.5 * MUSIC_SR)
    out[:k] *= np.linspace(0.0, 1.0, k)[:, None]
    out[-k:] *= np.linspace(1.0, 0.0, k)[:, None]
    write_ogg(name, np.clip(out, -0.97, 0.97), MUSIC_SR, 4)


def _swell(n, rise, fall):
    """An envelope over `n` samples: up over `rise` s, down over the last `fall` s."""
    env = np.ones(n)
    a = min(int(rise * MUSIC_SR), n)
    b = min(int(fall * MUSIC_SR), n)
    env[:a] = np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    env[n - b:] *= np.cos(np.linspace(0, np.pi / 2, b)) ** 2
    return env


def _lead(n, f, vibrato=5.0, depth=0.004, breath=0.08):
    """A lone mournful voice: a soft horn-like tone with a slow vibrato that
    comes in late, as a held note does."""
    t = np.arange(n) / MUSIC_SR
    wobble = 1.0 + depth * np.sin(2 * np.pi * vibrato * t) * np.clip(t / 0.8, 0, 1)
    phase = 2 * np.pi * np.cumsum(f * wobble) / MUSIC_SR
    tone = np.sin(phase) + 0.45 * np.sin(2 * phase) + 0.2 * np.sin(3 * phase) + 0.08 * np.sin(4 * phase)
    return tone * _swell(n, breath + 0.25, 0.5)


def _toll(n, f, rng):
    """A deep war drum: a low thud with a long boom under it."""
    t = np.arange(n) / MUSIC_SR
    body = np.sin(2 * np.pi * np.cumsum(f * (1.0 + 0.6 * np.exp(-t / 0.05))) / MUSIC_SR) * np.exp(-t / 0.9)
    skin = fft_filter(rng.standard_normal(n) * np.exp(-t / 0.03), MUSIC_SR, low=80.0, high=900.0) * 0.4
    return body + skin


def _bell(n, f):
    """A glassy bell: a few inharmonic partials ringing down at their own rates."""
    t = np.arange(n) / MUSIC_SR
    out = np.zeros(n)
    for ratio, gain, decay in ((1.0, 1.0, 2.8), (2.76, 0.45, 1.4), (5.4, 0.22, 0.7), (8.93, 0.1, 0.35)):
        out += np.sin(2 * np.pi * f * ratio * t) * gain * np.exp(-t / decay)
    return out * np.clip(t / 0.003, 0, 1)


def make_ashfront_music():
    """Ashfront's piece (`music_ashfront`), heard now and then over the war:
    grim and slow. Low brass drones in C minor leaning on its dark flat
    second, war drums tolling far off, and one lone voice over it all
    playing a falling lament twice. About two and a quarter minutes, with
    its own swell in and out; it does not loop."""
    rng = np.random.default_rng(5)
    beat = 60.0 / 60.0
    bar = beat * 4
    # Root, chord tones of the brass under each two bars.
    plan = [(36, [48, 51, 55]), (37, [49, 53, 56]), (36, [48, 51, 55]), (32, [44, 48, 51]),
            (34, [46, 50, 53]), (37, [49, 53, 56]), (31, [43, 47, 50]), (36, [48, 51, 55])]
    span = bar * 2
    passes = 2
    total_s = span * len(plan) * passes + 8.0
    total = int(total_s * MUSIC_SR)
    dry = np.zeros((total, 2))
    lead_bus = np.zeros((total, 2))
    fade = int(2.5 * MUSIC_SR)
    for p in range(passes):
        for c, (root, notes) in enumerate(plan):
            start = int(((p * len(plan) + c) * span + 2.0) * MUSIC_SR)
            n = int(span * MUSIC_SR) + fade
            env = _swell(n, 2.5, 2.5)
            level = 0.7 + 0.3 * p
            for k, note in enumerate(notes):
                voice = pad_note(n, hz(note), 0.15 + 0.15 * p, rng) * env * 0.1 * level
                pan = 0.25 + 0.25 * k
                place(dry, voice, start - fade // 2, (np.sqrt(1 - pan), np.sqrt(pan)))
            drone = pad_note(n, hz(root), 0.05, rng) * env * 0.16
            place(dry, drone, start - fade // 2, (0.7, 0.7))
            # The drums: two slow tolls a bar from the second pass, one before.
            beats = [0, 2] if p == 1 else [0]
            for b in range(2):
                for d in beats:
                    at = start + int((b * bar + d * beat) * MUSIC_SR)
                    pan = 0.35 + 0.3 * rng.random()
                    place(dry, _toll(int(3.0 * MUSIC_SR), 48.0 + 6.0 * (d == 2), rng) * 0.3 * level, at,
                            (np.sqrt(1 - pan), np.sqrt(pan)))
    # The lament: a falling phrase over each half, twice (the second time an
    # octave up at its peak and held longer).
    phrase = [(67, 3.0), (68, 1.0), (67, 2.0), (63, 2.0), (65, 3.0), (63, 1.0), (62, 2.0), (60, 6.0),
              (63, 3.0), (65, 1.0), (67, 2.0), (68, 2.0), (67, 3.0), (65, 1.0), (63, 2.0), (62, 2.0), (60, 6.0)]
    for p in range(passes):
        at = (p * len(plan) * span + 2.0 + span * 1) * MUSIC_SR
        for note, beats in phrase:
            n = int(beats * beat * MUSIC_SR * 1.05)
            f = hz(note + (12 if p == 1 and note >= 67 else 0))
            place(lead_bus, _lead(n, f) * 0.085, int(at), (0.6, 0.75))
            at += beats * beat * MUSIC_SR
    lead_bus = fft_filter(lead_bus, MUSIC_SR, high=2800.0)
    mix = dry + lead_bus
    out = mix * 0.65 + _hall(mix, rng, 4.0, 1.2) * 0.6
    _finish(out * _swell(total, 6.0, 8.0)[:, None], "music_ashfront")


def make_frostline_music():
    """Frostline's piece (`music_frostline`), heard now and then over the
    wind: sparse and icy. Thin high strings of air on open fifths in E,
    glassy bells falling one by one through a slow figure, a deep low note
    now and then like the ice settling, all in a vast cold room. About two
    minutes, with its own swell in and out; it does not loop."""
    rng = np.random.default_rng(9)
    beat = 60.0 / 66.0
    bar = beat * 4
    plan = [(40, [52, 59, 66]), (36, [55, 60, 67]), (43, [55, 62, 66]), (38, [54, 57, 62]),
            (40, [52, 59, 64]), (36, [55, 60, 64]), (35, [54, 59, 63]), (40, [52, 59, 66])]
    span = bar * 2
    passes = 2
    total_s = span * len(plan) * passes + 10.0
    total = int(total_s * MUSIC_SR)
    dry = np.zeros((total, 2))
    bells = np.zeros((total, 2))
    fade = int(3.0 * MUSIC_SR)
    figure = [0, 2, 1, 2, 0, 1, 2, 1]
    for p in range(passes):
        for c, (root, notes) in enumerate(plan):
            start = int(((p * len(plan) + c) * span + 3.0) * MUSIC_SR)
            n = int(span * MUSIC_SR) + fade
            env = _swell(n, 3.0, 3.0)
            # The air: the chord's notes an octave up, thin and bright, with
            # a breath of high noise over it.
            for k, note in enumerate(notes):
                voice = pad_note(n, hz(note + 12), 0.9, rng) * env * 0.045
                pan = 0.2 + 0.3 * k
                place(dry, voice, start - fade // 2, (np.sqrt(1 - pan), np.sqrt(pan)))
            air = fft_filter(rng.standard_normal(n), MUSIC_SR, low=3500.0, high=9000.0) * env * 0.012
            place(dry, air, start - fade // 2, (0.7, 0.7))
            # The ice settling: a deep soft note on the root, every other chord.
            if c % 2 == 0:
                t = np.arange(int(5.0 * MUSIC_SR)) / MUSIC_SR
                low = np.sin(2 * np.pi * hz(root) * t) * np.exp(-t / 2.0) * np.clip(t / 0.4, 0, 1)
                place(dry, low * 0.12, start, (0.7, 0.7))
            # The bells: a slow falling figure through the chord, the second
            # pass a little busier.
            step = beat * (1.0 if p == 1 else 2.0)
            for e in range(int(span / step)):
                if p == 0 and e % 4 == 3:
                    continue
                note = notes[figure[(e + c) % len(figure)]] + 24 - (e % 3 == 2) * 12
                pan = rng.uniform(0.15, 0.85)
                place(bells, _bell(int(4.0 * MUSIC_SR), hz(note)) * rng.uniform(0.035, 0.05),
                        start + int(e * step * MUSIC_SR), (np.sqrt(1 - pan), np.sqrt(pan)))
    # The bells' echo: long and crossing, cold.
    delay = int(beat * 1.5 * MUSIC_SR)
    tap = bells.copy()
    echo = bells.copy()
    for k in range(4):
        tap = np.concatenate([np.zeros((delay, 2)), tap[:-delay, ::-1]]) * 0.45
        echo += fft_filter(tap, MUSIC_SR, high=5000.0)
    mix = dry + echo
    out = mix * 0.55 + _hall(mix, rng, 6.0, 2.0, low=200.0, high=7000.0) * 0.75
    _finish(out * _swell(total, 7.0, 9.0)[:, None], "music_frostline", 0.09)


# --------------------------------------------------------------------------
# The fight, looting and the hands' tools, cut from Kenney's CC0 packs
# --------------------------------------------------------------------------

FX_SR = 22050

## Each voice `Sfx` plays (it replaces the synthesized one of that name):
## a list of takes, each a list of layers (Kenney file, pitch, gain, delay s).
## Pitch is a plain speed change. Low-passed where "lp" is given.
def _t(*layers, lp=None, cut=None):
    return {"layers": layers, "lp": lp, "cut": cut}


VOICES = {
    # Melee: a blade through the air and a dash (the blows that land, the
    # guards and the slam are in `PUNCH`).
    "swing": [_t(("woosh%d" % i, 1.0, 1.0, 0.0)) for i in range(1, 9)],
    "dash": [_t(("woosh%d" % i, 0.8, 1.0, 0.0), lp=2500) for i in (2, 3, 7, 8)],
    # A body going down (a thud with its gear rattling).
    "death": [_t(("impactSoft_heavy_00%d" % i, 0.85, 1.0, 0.0), ("platesHit%d" % (i + 1), 0.9, 0.45, 0.07),
            ("dropLeather", 1.0, 0.5, 0.12)) for i in range(3)],
    # A reload: the mag coming out and going home, and a dry click.
    "reload_out": [_t(("beltHandle1", 1.1, 1.0, 0.0)), _t(("beltHandle2", 1.0, 1.0, 0.0), cut=0.3),
            _t(("metalLatch", 0.85, 1.0, 0.0))],
    "reload_in": [_t(("metalClick", 1.0, 1.0, 0.0), cut=0.3), _t(("metalLatch", 1.1, 1.0, 0.0)),
            _t(("impactMetal_medium_001", 1.2, 0.8, 0.0), ("metalLatch", 1.3, 0.6, 0.02))],
    "dry_fire": [_t(("tick_00%d" % i, 0.8, 1.0, 0.0), ("metalClick", 1.6, 0.4, 0.0), cut=0.12) for i in (1, 2, 4)],
    # Something going into the pack.
    "loot": [_t(("cloth2", 1.0, 1.0, 0.0), cut=0.35), _t(("cloth4", 1.0, 1.0, 0.0)),
            _t(("handleSmallLeather", 1.0, 1.0, 0.0)), _t(("handleSmallLeather2", 1.0, 1.0, 0.0))],
    # A round striking hard ground and walls, metal, soft ground, wood (a
    # body is `PUNCH`'s "impact_flesh").
    "impact_hard": [_t(("impactGeneric_light_00%d" % i, 1.0, 1.0, 0.0)) for i in range(5)],
    "impact_metal": [_t(("impactMetal_medium_00%d" % i, 1.0, 1.0, 0.0), cut=0.25) for i in range(5)],
    "impact_soft": [_t(("impactSoft_medium_00%d" % i, 1.0, 1.0, 0.0)) for i in range(5)],
    "impact_wood": [_t(("impactWood_light_00%d" % i, 1.0, 1.0, 0.0)) for i in range(5)],
    # A machine coming down hard on its wheels or skids.
    "vehicle_land": [_t(("impactPlate_heavy_00%d" % i, 0.7, 1.0, 0.0), ("impactMetal_heavy_00%d" % i, 0.6, 0.6, 0.0),
            lp=4000) for i in range(4)],
    # Banking and signing out, from the watch.
    "bank": [_t(("confirmation_00%d" % i, 1.0, 1.0, 0.0)) for i in (1, 3)],
    "sign_out_start": [_t(("maximize_00%d" % i, 0.9, 1.0, 0.0)) for i in (4, 5)],
    "sign_out_cancel": [_t(("error_00%d" % i, 1.0, 1.0, 0.0)) for i in (3, 5)],
    "sign_out_done": [_t(("forceField_00%d" % i, 1.0, 1.0, 0.0), ("confirmation_002", 1.0, 0.5, 0.15)) for i in (0, 2)],
    # The phone and the watch's hologram.
    "ui_tap": [_t(("select_00%d" % i, 1.0, 1.0, 0.0)) for i in (1, 2, 7, 8)],
    "phone_open": [_t(("open_00%d" % i, 1.0, 1.0, 0.0)) for i in (2, 3)],
    "phone_close": [_t(("close_00%d" % i, 1.0, 1.0, 0.0)) for i in (2, 3)],
    "watch_up": [_t(("maximize_00%d" % i, 1.1, 1.0, 0.0)) for i in (7, 8, 9)],
    "watch_down": [_t(("minimize_00%d" % i, 1.1, 1.0, 0.0)) for i in (7, 8, 9)],
    "watch_tick": [_t(("tick_00%d" % i, 1.0, 1.0, 0.0)) for i in (1, 2, 4)],
    "watch_open": [_t(("select_00%d" % i, 1.0, 1.0, 0.0)) for i in (3, 4)],
}


def _find(kenney, name):
    for root, _, files in os.walk(kenney):
        if name + ".ogg" in files:
            return os.path.join(root, name + ".ogg")
    raise FileNotFoundError(name)


def make_voices(kenney, only=None):
    for voice, takes in VOICES.items():
        if only and voice not in only:
            continue
        for n, take in enumerate(takes):
            parts = []
            for name, pitch, gain, delay in take["layers"]:
                # A speed change: read at a rate `pitch` times off and call it FX_SR.
                x = read(_find(kenney, name), int(round(FX_SR / pitch)))
                parts.append((x * gain, int(delay * FX_SR)))
            length = max(len(x) + d for x, d in parts)
            y = np.zeros(length)
            for x, d in parts:
                y[d:d + len(x)] += x
            if take["lp"]:
                y = fft_filter(y, FX_SR, high=float(take["lp"]))
            if take["cut"]:
                k = int(take["cut"] * FX_SR)
                if len(y) > k:
                    y = y[:k] * np.linspace(1.0, 0.0, k) ** 1.5
            y = trim(y, FX_SR)
            write_ogg("%s_%d" % (voice, n + 1), norm(y, 0.9), FX_SR, 3)


# --------------------------------------------------------------------------
# The fight's hits, layered for punch
# --------------------------------------------------------------------------

## Every sound of a blow landing is built the way a game's hit is cut
## together, each layer lined up on the same instant so the loudest moment
## is the first few milliseconds, where the eye sees the contact:
##
##   snap    a 2-4 ms crack of bright noise (made here): the "it landed"
##   detail  what struck what, from Kenney's CC0 packs (a blade through
##           flesh, a plate ringing, two blades meeting)
##   body    a punch's thud (Kenney's `impactPunch_*`): the weight
##   sub     a sine falling fast in pitch (made here): the hit in the chest
##   crunch  bone and grit (Kenney's `explosionCrunch_*`, high-passed)
##
## then a little saturation glues them and a fade cuts the tail short, at
## the full 44.1 kHz so the crack keeps its edge. The older voices were made
## at 22 kHz and their loudest moment came 15 to 280 ms after the contact.
PUNCH_SR = 44100


def _snap(rng, gain, bright=2200.0, length=0.004):
    n = int(0.03 * PUNCH_SR)
    t = np.arange(n) / PUNCH_SR
    x = rng.standard_normal(n) * np.exp(-t / length)
    x[:3] += np.array([1.0, -0.7, 0.3]) * 3.0
    return norm(fft_filter(x, PUNCH_SR, low=bright, slope=1.5), 1.0) * gain


def _sub(gain, start_hz, end_hz, decay, drop=0.025):
    n = int((decay * 5 + 0.02) * PUNCH_SR)
    t = np.arange(n) / PUNCH_SR
    f = end_hz + (start_hz - end_hz) * np.exp(-t / drop)
    x = np.sin(2 * np.pi * np.cumsum(f) / PUNCH_SR) * np.exp(-t / decay) * np.clip(t / 0.0008, 0, 1)
    return x * gain


def _ring(gain, freqs, decay):
    n = int(decay * 5 * PUNCH_SR)
    t = np.arange(n) / PUNCH_SR
    x = sum(np.sin(2 * np.pi * f * t) * np.exp(-t / (decay * (1.0 - 0.15 * i))) for i, f in enumerate(freqs))
    return x * np.clip(t / 0.0005, 0, 1) * gain / len(freqs)


def _cut(kenney, name, gain, pitch=1.0, high_pass=0.0, low_pass=None, length=None):
    x = read(_find(kenney, name), int(round(PUNCH_SR / pitch)))
    x = trim(x, PUNCH_SR, floor=0.05, tail=0.01)
    # Start at the take's own strike (2 ms before its peak): a soft swell
    # into it would put the loudest moment after the contact.
    x = x[max(int(np.argmax(np.abs(x))) - int(0.002 * PUNCH_SR), 0):]
    if length and len(x) > int(length * PUNCH_SR):
        k = int(length * PUNCH_SR)
        x = x[:k] * np.linspace(1.0, 0.0, k) ** 2
    if high_pass or low_pass:
        x = fft_filter(x, PUNCH_SR, low=high_pass, high=low_pass, slope=1.5)
    return norm(x, 1.0) * gain


## Each voice: a function of (kenney, rng, take) giving its layers as
## (samples, delay s), with the take's length and drive.
def _hit_takes(kenney, rng, i):
    slices = ["knifeSlice", "knifeSlice2", "chop", "knifeSlice", "chop"]
    return [(_snap(rng, 0.7), 0.0),
            (_cut(kenney, slices[i], 0.75, rng.uniform(0.9, 1.1), high_pass=900.0, length=0.14), 0.0),
            (_cut(kenney, "impactPunch_heavy_00%d" % i, 1.0, rng.uniform(0.95, 1.08), high_pass=90.0), 0.0),
            (_sub(0.25, 150.0, 60.0, 0.05), 0.0)]


def _heavy_takes(kenney, rng, i):
    return [(_snap(rng, 0.6, 1600.0, 0.005), 0.0),
            (_cut(kenney, "impactPunch_heavy_00%d" % (4 - i), 1.0, rng.uniform(0.78, 0.86), high_pass=70.0), 0.0),
            (_cut(kenney, "impactSoft_heavy_00%d" % i, 0.4, 0.8, high_pass=60.0), 0.0),
            (_cut(kenney, "explosionCrunch_00%d" % i, 0.55, 1.1, high_pass=1400.0, length=0.12), 0.003),
            (_sub(0.4, 125.0, 45.0, 0.12, 0.035), 0.0),
            (_cut(kenney, "stonesHit%d" % (i % 2 + 1), 0.22, 0.9, low_pass=3000.0), 0.035)]


def _armor_takes(kenney, rng, i):
    return [(_snap(rng, 0.5, 2800.0), 0.0),
            (_cut(kenney, "platesHit%d" % (i * 2 + 1), 0.85, rng.uniform(0.88, 0.96)), 0.0),
            (_cut(kenney, "impactMetal_heavy_00%d" % i, 0.55, 1.0, length=0.3), 0.0),
            (_cut(kenney, "impactPunch_medium_00%d" % i, 0.7, 0.85), 0.0),
            (_sub(0.3, 160.0, 65.0, 0.045), 0.0)]


def _block_takes(kenney, rng, i):
    return [(_snap(rng, 0.45, 2500.0), 0.0),
            (_cut(kenney, "swordMetal%d" % (i + 1), 0.85, 0.85, length=0.35), 0.0),
            (_cut(kenney, "impactPlate_medium_00%d" % i, 0.6, 0.9), 0.0),
            (_sub(0.3, 170.0, 80.0, 0.04), 0.0)]


def _parry_takes(kenney, rng, i):
    return [(_snap(rng, 0.7, 3200.0, 0.003), 0.0),
            (_cut(kenney, "swordMetal%d" % (i + 5), 0.8, 1.12, length=0.45), 0.0),
            (_cut(kenney, "hitHelmet%d" % (i + 2), 0.4, 1.3), 0.0),
            (_ring(0.35, [1800.0 * (1 + 0.03 * i), 2700.0, 3650.0], 0.09), 0.0),
            (_sub(0.25, 220.0, 90.0, 0.035), 0.0)]


def _hurt_takes(kenney, rng, i):
    return [(_snap(rng, 0.45, 1800.0), 0.0),
            (_cut(kenney, "impactPunch_medium_00%d" % i, 1.0, 0.9, high_pass=80.0), 0.0),
            (_sub(0.35, 110.0, 50.0, 0.06), 0.0)]


def _flesh_takes(kenney, rng, i):
    return [(_snap(rng, 0.45, 3000.0, 0.003), 0.0),
            (_cut(kenney, "impactPunch_medium_00%d" % i, 1.0, 1.15), 0.0),
            (_sub(0.25, 150.0, 70.0, 0.03), 0.0)]


def _slam_takes(kenney, rng, i):
    return [(_snap(rng, 0.5, 1500.0, 0.006), 0.0),
            (_cut(kenney, "stoneHit%d" % (i + 1), 0.9, 0.8, high_pass=150.0), 0.0),
            (_cut(kenney, "impactPunch_heavy_00%d" % i, 0.9, 0.75), 0.0),
            (_cut(kenney, "impactSoft_heavy_00%d" % i, 0.8, 0.7), 0.0),
            (_sub(0.55, 95.0, 38.0, 0.16, 0.04), 0.0),
            (_cut(kenney, "stonesHit%d" % (i % 2 + 1), 0.35, 1.0), 0.03)]


## voice: (layers, takes, length s, drive, sustain). "melee_hit" a light cut,
## "melee_heavy" a heavy blow's crunch, "melee_armor" a cut on plates (the
## clank over the thud, so it still lands), "block" a guard taking it,
## "parry" its bright ring, "hurt" a blow you take, "impact_flesh" a round
## into a body, "slam" a heavy weapon into the ground.
PUNCH = {
    "melee_hit": (_hit_takes, 5, 0.32, 1.8, 0.4),
    "melee_heavy": (_heavy_takes, 4, 0.6, 2.0, 0.3),
    "melee_armor": (_armor_takes, 4, 0.4, 1.6, 0.5),
    "block": (_block_takes, 4, 0.38, 1.6, 0.5),
    "parry": (_parry_takes, 3, 0.55, 1.4, 0.35),
    "hurt": (_hurt_takes, 5, 0.28, 1.8, 0.4),
    "impact_flesh": (_flesh_takes, 5, 0.2, 1.6, 0.4),
    "slam": (_slam_takes, 3, 0.7, 2.0, 0.3),
}


def make_punch(kenney, only=None):
    for voice, (layers, takes, length, drive, sustain) in PUNCH.items():
        if only and voice not in only:
            continue
        for old in range(takes + 1, 13):
            stale = os.path.join(HERE, "%s_%d.ogg" % (voice, old))
            for path in (stale, stale + ".import"):
                if os.path.exists(path):
                    os.remove(path)
        rng = np.random.default_rng(sum(map(ord, voice)))
        for i in range(takes):
            parts = layers(kenney, rng, i)
            n = int(length * PUNCH_SR)
            y = np.zeros(n)
            for x, delay in parts:
                d = int(delay * PUNCH_SR)
                k = min(len(x), n - d)
                if k > 0:
                    y[d:d + k] += x[:k]
            # Glue: a soft clip that thickens the body without dulling the snap.
            y = np.tanh(norm(y, 1.0) * drive) / np.tanh(drive)
            # A transient designer: past the first 10 ms the sound is let
            # down by up to `sustain` (a ring that swells late is held under
            # the contact), so the hit is the front and the rest its tail.
            t = np.arange(n) / PUNCH_SR
            y *= 1.0 - sustain * (1.0 - np.exp(-np.maximum(t - 0.01, 0.0) / 0.03))
            fade = int(0.35 * n)
            y[-fade:] *= np.linspace(1.0, 0.0, fade) ** 2
            # The whole point: the loudest moment (its loudest 5 ms) is the
            # contact itself.
            w = int(0.005 * PUNCH_SR)
            loudness = np.sqrt(np.convolve(y * y, np.ones(w) / w, "valid"))
            peak_ms = np.argmax(loudness) / PUNCH_SR * 1000.0
            assert peak_ms < 12.0, "%s_%d peaks %.0f ms late" % (voice, i + 1, peak_ms)
            write_ogg("%s_%d" % (voice, i + 1), norm(y, 0.95), PUNCH_SR, 5)


## A tyre squealing while a machine drifts (`EngineSound`): from code, a
## bright rubbery whine that wavers, looped with no seam.
def make_skid():
    rng = np.random.default_rng(11)
    sr = 22050
    length = 3.0
    n = int(length * sr)
    t = np.arange(n) / sr
    out = np.zeros(n)
    for centre, width, gain in ((1150.0, 60.0, 1.0), (2300.0, 90.0, 0.5), (3450.0, 120.0, 0.25)):
        out += band_noise(n, sr, rng, centre, width) * gain
    # The squeal wavers as the grip catches and lets go, whole cycles a loop.
    waver = 0.7 + 0.3 * np.sin(2 * np.pi * 7 * t / length) * np.sin(2 * np.pi * 3 * t / length)
    grit = band_noise(n, sr, rng, 600.0, 400.0) * 0.25
    write_ogg("skid", norm((out * waver + grit), 0.8), sr, 3)


## The cheer's claps (`emote_cheer_N`): from code, a few quick hand claps,
## each a burst of noise through the hollow of the palms.
def make_claps():
    rng = np.random.default_rng(23)
    for take, times in enumerate(((0.0, 0.21, 0.4, 0.58), (0.0, 0.19, 0.37, 0.56, 0.74))):
        n = int((times[-1] + 0.35) * FX_SR)
        out = np.zeros(n)
        for at in times:
            k = int(0.09 * FX_SR)
            t = np.arange(k) / FX_SR
            burst = rng.standard_normal(k) * np.exp(-t / 0.012) * np.clip(t / 0.0008, 0, 1)
            burst = fft_filter(burst, FX_SR, low=700.0, high=2600.0 * rng.uniform(0.85, 1.15), slope=1.5)
            i = int((at + rng.uniform(-0.01, 0.01)) * FX_SR)
            out[max(i, 0):max(i, 0) + k] += burst * rng.uniform(0.8, 1.0)
        # A little room under it.
        tail = rng.standard_normal(int(0.18 * FX_SR)) * np.exp(-np.arange(int(0.18 * FX_SR)) / FX_SR / 0.05)
        out = out + np.convolve(out, tail * 0.02)[:n]
        write_ogg("emote_cheer_%d" % (take + 1), norm(trim(out, FX_SR, tail=0.12), 0.9), FX_SR, 3)


## The dance's beat (`emote_dance.ogg`): from code, two bars of a bouncy
## groove (kick, claps, hats, a bass riff) played from the wrist's little
## speaker, so it is thin and bright, looping while the dance goes on.
def make_dance():
    sr = FX_SR
    bpm = 112.0
    beat = 60.0 / bpm
    n = int(round(beat * 8 * sr))
    out = np.zeros(n)
    rng = np.random.default_rng(31)

    def add(sig, at):
        i = int(round(at * sr)) % n
        idx = (np.arange(len(sig)) + i) % n
        out[idx] += sig

    t = np.arange(int(0.3 * sr)) / sr
    thump = np.sin(2 * np.pi * np.cumsum(60.0 + 90.0 * np.exp(-t / 0.03)) / sr) * np.exp(-t / 0.12)
    t2 = np.arange(int(0.12 * sr)) / sr
    snap = fft_filter(rng.standard_normal(len(t2)) * np.exp(-t2 / 0.02), sr, low=900.0, high=3500.0)
    t3 = np.arange(int(0.05 * sr)) / sr
    hat = fft_filter(rng.standard_normal(len(t3)) * np.exp(-t3 / 0.008), sr, low=6000.0)
    riff = [45, 45, 52, 45, 48, 48, 50, 52]
    for b in range(8):
        add(thump * 0.9, b * beat)
        if b % 2 == 1:
            add(norm(snap, 0.7), b * beat)
        add(norm(hat, 0.25), b * beat + beat / 2)
        add(norm(hat, 0.12), b * beat)
        f = hz(riff[b])
        tb = np.arange(int(beat * 0.45 * sr)) / sr
        bass = np.sign(np.sin(2 * np.pi * f * tb)) * 0.5 + np.sin(2 * np.pi * 2 * f * tb) * 0.3
        add(bass * np.exp(-tb / 0.12) * 0.35, b * beat + beat / 2)
    # A tiny speaker: no deep bass, a little edge.
    out = fft_filter(out, sr, low=280.0, high=6500.0)
    out = np.tanh(out * 1.6)
    write_ogg("emote_dance", norm(out, 0.85), sr, 3)


## The murmur of a crowd (`crowd_murmur.ogg`, played by `PlazaLocals` as
## more people stand about you): from Kenney's CC0 Voiceover Pack, a few
## dozen voices saying words over each other at their own pitches, softened
## past knowing any word, with a little room on it, looping with no seam.
def make_murmur(voices_dir):
    sr = FX_SR
    rng = np.random.default_rng(47)
    words = []
    for root, _, files in os.walk(voices_dir):
        for f in sorted(files):
            if f.endswith(".ogg") and "review" not in f:
                words.append(os.path.join(root, f))
    if not words:
        raise FileNotFoundError("no voices in %s" % voices_dir)
    length = 32.0
    n = int(length * sr)
    out = np.zeros(n)
    cache = {}
    for talker in range(26):
        pitch = rng.uniform(0.82, 1.18)
        gain = rng.uniform(0.25, 1.0)
        at = rng.uniform(0.0, 2.0)
        while at < length:
            for _ in range(rng.integers(2, 5)):
                path = words[rng.integers(len(words))]
                key = (path, round(pitch, 2))
                if key not in cache:
                    cache[key] = trim(read(path, int(round(sr / pitch))), sr)
                w = cache[key]
                i = int(at * sr)
                idx = (np.arange(len(w)) + i) % n
                out[idx] += w * gain
                at += len(w) / sr + rng.uniform(0.02, 0.12)
            at += rng.uniform(0.4, 2.2)
    out = fft_filter(out, sr, low=160.0, high=1300.0, slope=1.5)
    k = int(0.5 * sr)
    room = rng.standard_normal(k) * np.exp(-np.arange(k) / sr / 0.14)
    wet = np.convolve(np.concatenate([out, out[:k]]), room)[k:k + n]
    out = out + norm(wet, np.max(np.abs(out)) * 0.5)
    write_ogg("crowd_murmur", norm(seam_loop(out, sr, 0.6), 0.8), sr, 3)


def main(argv):
    kenney = None
    voices = None
    names = []
    i = 0
    while i < len(argv):
        if argv[i] == "--kenney":
            kenney = argv[i + 1]
            i += 2
            continue
        if argv[i] == "--voices":
            voices = argv[i + 1]
            i += 2
            continue
        names.append(argv[i])
        i += 1
    names = names or ["steps", "engines", "voices", "melee", "claps", "dance", "murmur", "skid", "wind", "music",
            "ashfront_music", "frostline_music"]
    for name in names:
        if name in ("steps", "engines", "voices", "melee") and kenney is None:
            print("skipping %s: pass --kenney DIR with the Kenney packs' .ogg files" % name)
            continue
        if name == "murmur" and voices is None:
            print("skipping murmur: pass --voices DIR with Kenney's Voiceover Pack")
            continue
        {"steps": lambda: make_steps(kenney), "engines": lambda: make_engines(kenney),
                "voices": lambda: make_voices(kenney), "melee": lambda: make_punch(kenney), "claps": make_claps, "dance": make_dance,
                "murmur": lambda: make_murmur(voices), "skid": make_skid,
                "wind": make_wind, "music": make_music, "ashfront_music": make_ashfront_music,
                "frostline_music": make_frostline_music}[name]()


if __name__ == "__main__":
    main(sys.argv[1:])
