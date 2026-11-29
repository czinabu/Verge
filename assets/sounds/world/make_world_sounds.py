"""Makes the world's sounds in this folder: footsteps, engines, wind, music.

Two kinds of file come out of it, both CC0 (see assets/LICENSES.md):

* Cut from Kenney's CC0 packs (Impact, Sci-Fi, Foley, RPG Audio and
  Interface Sounds, kenney.nl): the footsteps ("step_<ground>_N"), the
  engine loops ("engine_<kind>") and the voices of `VOICES` ("<voice>_N":
  melee, hits, reloads, looting, bullet impacts, the phone, the watch and
  the emotes). Pass the folder the packs' .ogg files were put in with
  --kenney; without it those files are left as they are. The crowd's
  murmur ("crowd_murmur") is layered from Kenney's CC0 Voiceover Pack,
  passed with --voices.
* Made here from nothing but code (no samples, nothing to credit): the
  cold wind ("wind_cold"), the tyre squeal ("skid"), the cheer's claps
  ("emote_cheer_N"), the dance's beat ("emote_dance") and the plaza's
  music ("music_plaza").

Run with plain Python 3 and numpy; it writes .ogg through ffmpeg
(libvorbis) beside itself.

    python3 assets/sounds/world/make_world_sounds.py [--kenney DIR] [--voices DIR] [names]

names: steps, engines, voices, claps, dance, murmur, skid, wind, music (all
when none is given).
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
    # Melee: a blade through the air, a blade meeting a guard, the bright
    # ring of a parry, a heavy weapon slamming the ground.
    "swing": [_t(("woosh%d" % i, 1.0, 1.0, 0.0)) for i in range(1, 9)],
    "dash": [_t(("woosh%d" % i, 0.8, 1.0, 0.0), lp=2500) for i in (2, 3, 7, 8)],
    "block": [_t(("swordMetal%d" % i, 0.85, 1.0, 0.0), ("impactPunch_medium_00%d" % (i - 1), 0.9, 0.5, 0.0))
            for i in range(1, 5)],
    "parry": [_t(("swordMetal%d" % i, 1.12, 1.0, 0.0), ("hitHelmet%d" % (i - 3), 1.3, 0.35, 0.01))
            for i in range(5, 8)],
    "slam": [_t(("impactPunch_heavy_00%d" % i, 0.75, 1.0, 0.0), ("impactSoft_heavy_00%d" % i, 0.7, 0.8, 0.0),
            ("stonesHit%d" % (i % 2 + 1), 1.0, 0.4, 0.03)) for i in range(3)],
    # Taking a hit, and a body going down (a thud with its gear rattling).
    "hurt": [_t(("impactPunch_medium_00%d" % i, 1.0, 1.0, 0.0)) for i in range(5)],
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
    # A round striking: a body, hard ground and walls, metal, soft ground, wood.
    "impact_flesh": [_t(("impactPunch_medium_00%d" % i, 1.15, 1.0, 0.0), cut=0.22) for i in range(5)],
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
    # The emotes (`Emotes`), heard from the body: the cloth of an arm going
    # up, a heel stamped for a salute, a sit settling, a lean creaking,
    # fists on a chest for a taunt. The cheer's claps and the dance's beat
    # are made from code (`make_claps`, `make_dance`).
    "emote_wave": [_t(("cloth1", 1.0, 1.0, 0.0), ("cloth3", 1.1, 0.6, 0.35)),
            _t(("cloth3", 1.0, 1.0, 0.0), ("cloth1", 1.1, 0.6, 0.4))],
    "emote_salute": [_t(("footstep0%d" % i, 0.85, 1.0, 0.0), ("clothBelt", 1.1, 0.6, 0.12),
            ("woosh%d" % (i + 1), 1.4, 0.35, 0.0), lp=5000) for i in (1, 4)],
    "emote_point": [_t(("woosh%d" % i, 1.3, 0.8, 0.0), ("cloth2", 1.1, 0.7, 0.05), cut=0.5) for i in (4, 6)],
    "emote_sit": [_t(("cloth4", 0.9, 0.8, 0.0), ("impactSoft_medium_00%d" % i, 0.8, 1.0, 0.3),
            ("creak%d" % (i + 1), 1.0, 0.3, 0.45)) for i in (0, 2)],
    "emote_lean": [_t(("clothBelt%s" % k, 0.95, 0.9, 0.0), ("creak%d" % c, 0.9, 0.45, 0.25))
            for k, c in (("", 2), ("2", 3))],
    "emote_taunt": [_t(("impactPunch_heavy_00%d" % i, 0.8, 1.0, 0.0), ("impactPunch_heavy_00%d" % (i + 1), 0.85, 0.9, 0.3),
            ("cloth2", 1.0, 0.5, 0.0), lp=2200) for i in (0, 2)],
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
    names = names or ["steps", "engines", "voices", "claps", "dance", "murmur", "skid", "wind", "music"]
    for name in names:
        if name in ("steps", "engines", "voices") and kenney is None:
            print("skipping %s: pass --kenney DIR with the Kenney packs' .ogg files" % name)
            continue
        if name == "murmur" and voices is None:
            print("skipping murmur: pass --voices DIR with Kenney's Voiceover Pack")
            continue
        {"steps": lambda: make_steps(kenney), "engines": lambda: make_engines(kenney),
                "voices": lambda: make_voices(kenney), "claps": make_claps, "dance": make_dance,
                "murmur": lambda: make_murmur(voices), "skid": make_skid,
                "wind": make_wind, "music": make_music}[name]()


if __name__ == "__main__":
    main(sys.argv[1:])
