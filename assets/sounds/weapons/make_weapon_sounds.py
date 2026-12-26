"""Makes every weapon sound in this folder: from code, with a real gunshot
laid under each ballistic gun.

Each gun is built from layers the way a recorded gunshot is cut together in
a game. The layers are ours; the recordings (`recorded/`) are CC0, cut from
The Free Firearm Sound Library by `recorded/cut_recordings.py`.

Ballistic guns:
  transient  the first 2-5 ms: a sharp click and crack of bright noise
  mech       the action: short metal resonances (bolt, slide, hammer)
  body       the punch: a sine that drops in pitch fast, plus low noise
  bark       a real gun of its kind, recorded close: the middle (500 to
             2,000 Hz) that code alone leaves thin, and small speakers need
  tail       the place answering: an outdoor echo off far ground, or a
             tight indoor slap, baked into separate takes
  cycle      what the gun does after (slide back, a pump, a revolver click)

Energy weapons swap the crack for a charged snap, the body for a falling
FM zap or a plasma hiss, and add a ring or crackle in place of the action.

Every gun gets three near takes outdoors ("_out_N"), three each in a
passage, a room and a hall ("_tight_N", "_in_N", "_hall_N") and two far takes ("_far_N": no transient or action, low passed,
a long roll). Run with plain Python 3 and numpy; it writes .ogg through
ffmpeg (libvorbis) beside itself.

    python3 assets/sounds/weapons/make_weapon_sounds.py [--wav DIR] [names]
"""

import os
import subprocess
import sys
import wave

import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))


# --------------------------------------------------------------------------
# Building blocks
# --------------------------------------------------------------------------

def secs(n):
    return np.arange(n) / SR


def samples(duration):
    return int(duration * SR)


def biquad(x, kind, freq, q=0.707, gain_db=0.0):
    """RBJ cookbook biquad, run sample by sample (causal, so no pre-ring)."""
    freq = min(freq, SR * 0.45)
    w0 = 2 * np.pi * freq / SR
    alpha = np.sin(w0) / (2 * q)
    cw = np.cos(w0)
    a = 10 ** (gain_db / 40)
    if kind == "lp":
        b = [(1 - cw) / 2, 1 - cw, (1 - cw) / 2]
        aa = [1 + alpha, -2 * cw, 1 - alpha]
    elif kind == "hp":
        b = [(1 + cw) / 2, -(1 + cw), (1 + cw) / 2]
        aa = [1 + alpha, -2 * cw, 1 - alpha]
    elif kind == "bp":
        b = [alpha, 0, -alpha]
        aa = [1 + alpha, -2 * cw, 1 - alpha]
    elif kind == "peak":
        b = [1 + alpha * a, -2 * cw, 1 - alpha * a]
        aa = [1 + alpha / a, -2 * cw, 1 - alpha / a]
    else:
        raise ValueError(kind)
    b = [v / aa[0] for v in b]
    a1, a2 = aa[1] / aa[0], aa[2] / aa[0]
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    b0, b1, b2 = b
    for i, xi in enumerate(x):
        yi = b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, xi
        y2, y1 = y1, yi
        y[i] = yi
    return y


def onepole_lp(x, freq):
    a = np.exp(-2 * np.pi * freq / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, xi in enumerate(x):
        acc = (1 - a) * xi + a * acc
        y[i] = acc
    return y


def env(n, attack, tau, hold=0.0):
    """Fast linear attack, an optional hold, then an exponential fall."""
    t = secs(n)
    e = np.exp(-np.maximum(t - attack - hold, 0) / tau)
    if attack > 0:
        e *= np.clip(t / attack, 0, 1)
    return e


def place(out, sig, at):
    s = int(at * SR)
    if s >= len(out):
        return
    e = min(len(out), s + len(sig))
    out[s:e] += sig[: e - s]


def norm(x, peak=1.0):
    m = np.max(np.abs(x))
    return x if m < 1e-9 else x / m * peak


def sat(x, drive):
    """Soft clip: the glue that makes layers hit as one."""
    return np.tanh(x * drive) / np.tanh(drive)


def drop_sine(n, f0, f1, k, rng, phase_noise=0.0):
    """A sine falling from f0 to f1 with time constant k: the punch."""
    t = secs(n)
    f = f1 + (f0 - f1) * np.exp(-t / k)
    if phase_noise:
        f = f * (1 + phase_noise * onepole_lp(rng.standard_normal(n), 60) * 4)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def metal(n, freqs, tau, rng, spread=0.012):
    """Ringing metal: a few detuned partials, each its own decay."""
    t = secs(n)
    out = np.zeros(n)
    for i, f in enumerate(freqs):
        f = f * (1 + rng.uniform(-spread, spread))
        out += np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / (tau / (1 + 0.4 * i))) / (1 + 0.3 * i)
    return out


def clack(rng, bright=3200, ring=(2300, 3700, 5200), tau=0.012, gain=1.0, dur=0.06):
    """A metal part hitting home: a click of noise and a short ring."""
    n = samples(dur)
    click = biquad(rng.standard_normal(n), "bp", bright, 1.2) * env(n, 0.0002, 0.003)
    # Mostly click: a ring that lasts reads as a bell, so it dies in a few ms.
    return (click * 1.6 + metal(n, list(ring), min(tau, 0.004), rng) * 0.2) * gain


# --------------------------------------------------------------------------
# Rooms: a shot's tail is the place answering it
# --------------------------------------------------------------------------

def ir_outdoor(rng, length=1.4, size=1.0):
    """Open ground: almost no early sound, then a few discrete echoes off
    far slopes and ruins, each duller than the last, over a soft roll."""
    n = samples(length)
    ir = np.zeros(n)
    t = secs(n)
    roll = onepole_lp(rng.standard_normal(n), 900) * np.exp(-t / (0.18 * size))
    roll *= np.clip((t - 0.03) / 0.08, 0, 1)
    ir += roll * 0.5
    for d, g in [(0.09, 0.3), (0.21, 0.14), (0.38, 0.07)]:
        d *= size * rng.uniform(0.9, 1.1)
        m = samples(0.09)
        burst = onepole_lp(rng.standard_normal(m), 1400 / (1 + d * 3)) * env(m, 0.004, 0.02)
        place(ir, burst * g * 3, d)
    return ir


def ir_indoor(rng, length=0.6, size=1.0):
    """Concrete and steel close round you: dense early slaps and a short,
    bright decay with a boxy mid."""
    n = samples(length)
    t = secs(n)
    ir = np.zeros(n)
    for _ in range(14):
        d = rng.uniform(0.003, 0.035) * size
        place(ir, np.array([rng.uniform(0.3, 0.8) * rng.choice([-1, 1])]), d)
    diffuse = rng.standard_normal(n) * np.exp(-t / (0.06 * size))
    diffuse *= np.clip((t - 0.004) / 0.01, 0, 1)
    diffuse = biquad(diffuse, "peak", 420, 0.9, 6.0)
    diffuse = biquad(diffuse, "lp", 6500)
    ir += diffuse * 0.16
    return ir


def ir_tight(rng, length=0.35, size=1.0):
    """A tunnel or a corridor: the walls are an arm away, so the shot slaps
    back and forth between them, hard and close, and is gone."""
    n = samples(length)
    ir = np.zeros(n)
    gap = 0.0068 * size * rng.uniform(0.95, 1.05)
    for k in range(1, 9):
        # Each trip between the walls comes back a little duller and smeared.
        m = samples(0.004)
        slap = onepole_lp(rng.standard_normal(m), 7000 / (1 + 0.35 * k)) * env(m, 0.0, 0.0008)
        place(ir, slap * 1.5 * 0.7 ** k, gap * k * rng.uniform(0.97, 1.03))
    t = secs(n)
    diffuse = rng.standard_normal(n) * np.exp(-t / 0.035) * np.clip(t / 0.004, 0, 1)
    diffuse = biquad(biquad(diffuse, "peak", 700, 0.9, 7.0), "lp", 5500)
    return ir + diffuse * 0.12


def ir_hall(rng, length=0.8, size=1.0):
    """A hangar or a great hall: a beat of nothing while the sound crosses
    it, a few separate walls, then a soft dark swell that falls away. Kept
    short of an echo that hangs on."""
    n = samples(length)
    t = secs(n)
    ir = np.zeros(n)
    for d, g in [(0.024, 0.5), (0.037, 0.42), (0.052, 0.36), (0.071, 0.28), (0.096, 0.2)]:
        m = samples(0.02)
        wall = onepole_lp(rng.standard_normal(m), 3200) * env(m, 0.0008, 0.004)
        place(ir, wall * g * 2.2, d * rng.uniform(0.92, 1.08))
    diffuse = rng.standard_normal(n) * np.exp(-t / 0.15) * np.clip((t - 0.02) / 0.05, 0, 1)
    return ir + biquad(diffuse, "lp", 2600) * 0.22


def convolve(x, ir):
    m = len(x) + len(ir) - 1
    size = 1 << (m - 1).bit_length()
    return np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:m]


# --------------------------------------------------------------------------
# Gun recipes
# --------------------------------------------------------------------------

class Gun:
    """The numbers that make one gun's voice."""

    def __init__(self, **kw):
        self.crack_hz = 4500       # where the crack's brightness sits
        self.crack = 1.0           # how loud the crack is
        self.crack_tau = 0.004
        self.body_f0 = 180.0       # punch: starting pitch
        self.body_f1 = 55.0        # and where it falls to
        self.body_k = 0.025        # how fast it falls
        self.body_tau = 0.06       # how long the punch lasts
        self.body = 1.0
        self.rumble_hz = 260.0     # the low noise under the punch
        self.rumble = 0.6
        self.rumble_tau = 0.07
        self.mid_hz = 1100.0       # a gun's own colour: a resonant mid
        self.mid = 0.4
        self.mid_q = 1.6
        self.mech = None           # list of (time, clack kwargs)
        self.cycle = None          # list of (time, clack kwargs) after the shot
        self.drive = 1.2
        self.length = 0.6
        self.room = 1.0            # how big the place sounds for it
        self.tail_out = 0.55
        self.tail_in = 0.45
        self.far_hz = 900.0
        self.far_len = 1.8
        self.extra = None          # a function(rng, n) -> layer for odd guns
        self.bark = 0.0            # how loud the real gun under it is
        self.bark_pitch = 1.0      # and how it is pitched (below 1: a bigger gun)
        self.bark_of = ""          # a voice with no recording of its own borrows this one's
        self.tail_tight = 0.5
        self.tail_hall = 0.5
        self.pow = 0.0             # the 'pow': a fat mid-low blast (Caleb's ask)
        self.pow_hz = 300.0        # where the pow sits
        self.__dict__.update(kw)


def ballistic_dry(g, rng):
    """The gun alone, before any room: transient, action, body, colour."""
    n = samples(g.length)
    t = secs(n)
    out = np.zeros(n)
    jitter = lambda v, s=0.06: v * (1 + rng.uniform(-s, s))

    # Transient: one sample spike into bright, very short noise. This is
    # what makes it feel instant.
    tr = rng.standard_normal(n) * env(n, 0.0001, jitter(g.crack_tau))
    tr = biquad(tr, "hp", jitter(g.crack_hz) * 0.5)
    tr = biquad(tr, "peak", jitter(g.crack_hz), 0.8, 8.0)
    tr[0:3] += np.array([1.0, -0.7, 0.3]) * 2.5
    out += tr * g.crack * 1.8

    # Body: the punch in the chest.
    body = drop_sine(n, jitter(g.body_f0), jitter(g.body_f1), jitter(g.body_k), rng)
    out += body * env(n, 0.0008, jitter(g.body_tau) * 0.6) * g.body * 0.4

    # Rumble: low noise that fills the punch out.
    rum = onepole_lp(rng.standard_normal(n), jitter(g.rumble_hz))
    rum = onepole_lp(rum, jitter(g.rumble_hz) * 1.5)
    out += norm(rum) * env(n, 0.001, jitter(g.rumble_tau)) * g.rumble * 0.85

    # Pow: the blast itself, a fat mid-low pop that lands at once and is gone
    # in a few tens of ms. A falling tone so it reads as one hit, with
    # low-passed noise so it is a blast and never a note.
    if g.pow > 0.0:
        hz = jitter(g.pow_hz)
        pop = drop_sine(n, hz * 2.4, hz, 0.006, rng) * env(n, 0.0004, 0.022)
        air = onepole_lp(onepole_lp(rng.standard_normal(n), hz * 5), hz * 6)
        out += (pop * 0.7 + norm(air) * env(n, 0.0003, 0.018) * 0.9) * g.pow

    # Colour: a resonant band of noise that makes each gun its own.
    mid = biquad(rng.standard_normal(n), "bp", jitter(g.mid_hz, 0.04), g.mid_q)
    out += norm(mid) * env(n, 0.0005, 0.03) * g.mid

    for at, kw in (g.mech or []):
        place(out, clack(rng, **kw), at + rng.uniform(0, 0.002))
    if g.extra:
        out += g.extra(rng, n)
    out = sat(out, g.drive)
    return fade_end(out)


RECORDED = os.path.join(HERE, "recorded")


def bark(name, i, g):
    """Recording `i` of a gun of `name`'s kind, kept to its middle and pressed
    so the few tens of ms after the crack are heard, not only the crack."""
    with wave.open(os.path.join(RECORDED, "%s_%d.wav" % (name, i % 3 + 1))) as w:
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768
    if g.bark_pitch != 1.0:
        x = np.interp(np.arange(0, len(x) - 1, g.bark_pitch), np.arange(len(x)), x)
    x = biquad(biquad(x, "hp", 380), "hp", 300)
    x = biquad(biquad(x, "peak", 1050, 0.6, 4.0), "lp", 6000)
    x = sat(norm(x), 3.0)
    # Gone before the next round of a fast gun, and never a room of its own.
    return fade_end(x * env(len(x), 0.0, 0.07, 0.02), 0.1)


def take(g, rng, where, name="", i=0):
    dry = norm(ballistic_dry(g, rng) if not callable(g.dry) else fade_end(g.dry(g, rng), 0.25))
    if g.bark > 0.0:
        real = bark(g.bark_of or name, i, g) * g.bark
        dry = dry + np.pad(real, (0, max(0, len(dry) - len(real))))[: len(dry)]
        dry = norm(sat(norm(dry), 2.0))
    # The room never drowns the gun: the tail's peak is set against the
    # shot's, so the first few milliseconds are always the loudest part.
    if where == "out":
        # Low end out of the echo, or it booms on as a wobble.
        wet = norm(biquad(convolve(dry, ir_outdoor(rng, 0.9, g.room)), "hp", 140), g.tail_out * 0.22)
    elif where == "tight":
        wet = norm(biquad(convolve(dry, ir_tight(rng, 0.3, g.room)), "hp", 160), g.tail_tight * 0.62)
    elif where == "hall":
        wet = norm(biquad(convolve(dry, ir_hall(rng, 0.7, g.room)), "hp", 120), g.tail_hall * 0.42)
    else:
        wet = norm(biquad(convolve(dry, ir_indoor(rng, 0.4, g.room)), "hp", 110), g.tail_in * 0.35)
    length = len(dry) + samples({"out": 0.6, "in": 0.3, "tight": 0.2, "hall": 0.6}[where]) * g.room
    shot = np.zeros(int(length))
    place(shot, dry, 0)
    place(shot, wet[: len(shot)], 0)
    # The action cycling: after the shot and outside the room's punch.
    for at, kw in (g.cycle or []):
        # Heard, but well under the shot: about 15 dB down.
        c = norm(clack(rng, **kw), 0.2 * kw.get("gain", 0.5) / 0.5)
        place(shot, c, at + rng.uniform(-0.01, 0.01))
        room = fade_end(convolve(c, ir_indoor(rng, 0.3) if where != "out" else ir_outdoor(rng, 0.8))[: len(c) * 6], 0.1)
        place(shot, norm(room, np.max(np.abs(c)) * 0.3), at)
    return finish(shot)


def far_take(g, rng):
    """Heard from far off: the crack is gone, the punch is a dull thud and
    the ground rolls it back for a long while."""
    n = samples(0.4)
    t = secs(n)
    thud = drop_sine(n, g.body_f0 * 0.7, g.body_f1, g.body_k * 2, rng) * env(n, 0.004, g.body_tau * 1.1) * 0.35
    rum = onepole_lp(rng.standard_normal(n), g.far_hz)
    thud = thud * g.body + norm(rum) * env(n, 0.002, 0.05) * 0.8
    thud = fade_end(onepole_lp(onepole_lp(thud, g.far_hz * 1.4), g.far_hz * 2), 0.15)
    shot = np.zeros(samples(g.far_len * 0.75))
    place(shot, norm(thud), 0)
    roll = biquad(onepole_lp(convolve(thud, ir_outdoor(rng, g.far_len * 0.75, g.room * 1.3)), 1500), "hp", 90)
    place(shot, norm(roll[: len(shot)], 0.3), 0)
    return finish(shot, peak=0.85)


def fade_end(x, seconds=0.06):
    f = min(len(x), samples(seconds))
    x = x.copy()
    x[-f:] *= np.linspace(1, 0, f) ** 2
    return x


def finish(x, peak=0.97):
    x = x - np.mean(x[:64]) * 0
    x = norm(x, 1.0)
    # Fade the very end so nothing clicks off.
    f = min(len(x), samples(0.08))
    x[-f:] *= np.linspace(1, 0, f)
    # A last gentle limit keeps the crack loud against the tail.
    return sat(x, 1.1) * peak


# --------------------------------------------------------------------------
# Energy layers
# --------------------------------------------------------------------------

def zap(n, f0, f1, k, rng, fm_ratio=1.5, fm_depth=2.0):
    """A falling FM tone: the sci-fi 'pew', kept short and fat."""
    t = secs(n)
    f = f1 + (f0 - f1) * np.exp(-t / k)
    phase = 2 * np.pi * np.cumsum(f) / SR
    mod = np.sin(phase * fm_ratio) * fm_depth * np.exp(-t / (k * 3))
    return np.sin(phase + mod)


def crackle(n, rate, rng, hz=5000, tau=0.0015):
    """Electric arcing: random sharp clicks through a bright band."""
    out = np.zeros(n)
    t = 0.0
    while True:
        t += rng.exponential(1 / rate)
        if t * SR >= n:
            break
        m = samples(0.01)
        c = rng.standard_normal(m) * env(m, 0.0, tau) * rng.uniform(0.3, 1.0)
        place(out, c, t)
    return biquad(out, "bp", hz, 0.9)


def energy_dry(kind):
    def build(g, rng):
        n = samples(g.length)
        t = secs(n)
        j = lambda v, s=0.05: v * (1 + rng.uniform(-s, s))
        out = np.zeros(n)
        if kind == "rail":
            # The slug leaving the rails: a hard electric snap and crack,
            # a deep 'thoom' of the air, a metal ring as the rails settle and
            # a sizzle that dies away.
            snap = rng.standard_normal(n) * env(n, 0.0, 0.002)
            snap = biquad(snap, "hp", 2500)
            snap[0:3] += np.array([1.0, -0.8, 0.4]) * 3
            out += snap * 1.4
            out += zap(n, j(2400), j(90), 0.012, rng, 0.5, 3.0) * env(n, 0.0005, 0.05) * 0.8
            out += drop_sine(n, j(150), 48, 0.04, rng) * env(n, 0.002, 0.12) * 0.7
            out += metal(n, [j(1830), j(2770), j(4120), j(6230)], 0.05, rng, 0.03) * env(n, 0.001, 0.06) * 0.08
            out += crackle(n, 260, rng, 6500) * env(n, 0.0, 0.14) * 0.5
            out += biquad(rng.standard_normal(n), "bp", 9000, 0.7) * env(n, 0.0, 0.2) * 0.035
            return sat(out, 1.2)
        if kind == "plasma":
            # A launcher: the tube coughs a plasma ball out with a low whump,
            # a roaring hiss and a warble as it leaves.
            out += drop_sine(n, j(110), 50, 0.04, rng) * env(n, 0.003, 0.1) * 0.8
            hiss = biquad(rng.standard_normal(n), "bp", j(1800), 0.6)
            out += norm(hiss) * env(n, 0.008, 0.16) * 0.7
            warble = zap(n, j(700), j(180), 0.12, rng, 0.25, 5.0) * (0.6 + 0.4 * np.sin(2 * np.pi * 28 * t))
            out += warble * env(n, 0.004, 0.2) * 0.5
            out += crackle(n, 120, rng, 3500) * env(n, 0.0, 0.2) * 0.5
            pop = biquad(rng.standard_normal(n), "lp", 900) * env(n, 0.0003, 0.012)
            out += norm(pop) * 1.2
            return sat(out, 1.3)
        if kind == "arc":
            # A mortar: a hollow tube 'thoonk', the charge leaving with a
            # zip and a spray of arcs round the muzzle.
            out += drop_sine(n, j(240), 95, 0.03, rng) * env(n, 0.001, 0.06) * 0.8
            tube = biquad(rng.standard_normal(n), "bp", j(520), 4.0)
            out += norm(tube) * env(n, 0.001, 0.07) * 0.8
            out += zap(n, j(900), j(3400), 0.06, rng, 2.0, 1.5) * env(n, 0.01, 0.06) * 0.35
            out += crackle(n, 700, rng, 4200) * env(n, 0.003, 0.12) * 1.2
            return sat(out, 1.2)
        if kind == "pulse":
            # A rotary pulse cannon: each round a short, fat zap with a
            # low thump under it, so a stream of them purrs.
            out += zap(n, j(1600), j(220), 0.008, rng, 1.0, 2.5) * env(n, 0.0005, 0.035) * 0.9
            out += drop_sine(n, j(170), 60, 0.012, rng) * env(n, 0.0008, 0.03) * 0.7
            snap = biquad(rng.standard_normal(n), "hp", 3000) * env(n, 0.0, 0.0025)
            out += snap * 1.0
            out += crackle(n, 300, rng, 7000) * env(n, 0.0, 0.03) * 0.5
            return sat(out, 1.3)
        if kind == "cell":
            # The cell rifle: a round let go down two rails. A hard snap, a
            # short bright chirp that falls fast, and a thump under it so it
            # stays a gun; a faint sizzle after. Higher and drier than the
            # rotary cannon's purr.
            snap = biquad(rng.standard_normal(n), "hp", 2800) * env(n, 0.0, 0.003)
            snap[0:3] += np.array([1.0, -0.8, 0.3]) * 2.0
            out += snap * 1.3
            out += zap(n, j(2900), j(420), 0.014, rng, 1.5, 1.6) * env(n, 0.0004, 0.028) * 0.75
            out += drop_sine(n, j(210), 78, 0.014, rng) * env(n, 0.0008, 0.04) * 0.95
            pop = biquad(rng.standard_normal(n), "bp", j(850), 0.9)
            out += norm(pop) * env(n, 0.0003, 0.016) * 0.7
            out += crackle(n, 240, rng, 6200) * env(n, 0.0, 0.05) * 0.45
            return sat(out, 1.4)
        raise ValueError(kind)
    return build


# --------------------------------------------------------------------------
# The guns
# --------------------------------------------------------------------------

SLIDE = dict(bright=3800, ring=(2600, 4100, 6100), tau=0.01, gain=0.55)
BOLT = dict(bright=2600, ring=(1700, 2900, 4300), tau=0.016, gain=0.6)
RATTLE = dict(bright=2100, ring=(1200, 1900, 3300), tau=0.03, gain=0.5)

GUNS = {
    # Scrap Rifle: the starter, a worn automatic. Lower and rougher than the
    # carbine, with a loose part rattling after each shot.
    "shot_scrap": Gun(bark=1.00, bark_pitch=0.95, pow=0.90, pow_hz=270, crack_hz=3600, crack=0.64, body_f0=165, body_f1=52, body_tau=0.07,
            rumble_hz=230, rumble=0.75, mid_hz=850, mid=0.55, mid_q=1.2,
            mech=[(0.004, BOLT), (0.018, RATTLE)], drive=1.3, length=0.35,
            tail_out=0.5, tail_in=0.42),
    # Ashfront Carbine: the all-rounder. Tight, crisp and clean, a firm punch.
    "shot_carbine": Gun(bark=0.80, bark_pitch=1.00, pow=0.95, pow_hz=300, crack_hz=5200, crack=0.88, body_f0=200, body_f1=58, body_tau=0.055,
            rumble_hz=280, rumble=0.6, mid_hz=1400, mid=0.35, mech=[(0.003, BOLT)],
            drive=1.2, length=0.32, tail_out=0.55, tail_in=0.45),
    # Stinger SMG: very fast, so every round is short and snappy, light in
    # the low end and bright, so a burst is a crisp rip, not mush.
    "shot_smg": Gun(bark=0.60, bark_pitch=1.00, pow=0.50, pow_hz=380, crack_hz=6200, crack=0.90, crack_tau=0.003, body_f0=240, body_f1=90,
            body_k=0.012, body_tau=0.03, body=0.8, rumble_hz=380, rumble=0.4, rumble_tau=0.035,
            mid_hz=2100, mid=0.35, mech=[(0.002, dict(SLIDE, gain=0.4))], drive=1.0,
            length=0.2, room=0.8, tail_out=0.38, tail_in=0.35),
    # Longshot DMR: the big one. A hard crack, a heavy punch, its coils
    # giving the shot a short electric edge, a long roll, and the bolt.
    "shot_dmr": Gun(bark=1.50, bark_pitch=0.90, pow=1.00, pow_hz=240, crack_hz=4200, crack=1.10, crack_tau=0.006, body_f0=150, body_f1=50,
            body_k=0.035, body_tau=0.11, body=1.3, rumble_hz=200, rumble=0.9, rumble_tau=0.12,
            mid_hz=950, mid=0.4, mech=[(0.003, BOLT)], drive=1.4, length=0.6, room=1.3,
            tail_out=0.7, tail_in=0.55, far_len=2.4,
            extra=lambda rng, n: zap(n, 5200, 1400, 0.015, rng, 0.5, 1.0) * env(n, 0.0, 0.03) * 0.18,
            cycle=[(0.2, dict(BOLT, gain=0.45)), (0.3, dict(BOLT, bright=3000, gain=0.5))]),
    # Breacher Shotgun: a wide, deep boom, more push than crack, then the
    # pump racked back and forward.
    "shot_shotgun": Gun(bark=1.50, bark_pitch=0.85, pow=1.00, pow_hz=200, crack_hz=3000, crack=0.77, crack_tau=0.008, body_f0=120, body_f1=50,
            body_k=0.04, body_tau=0.1, body=1.5, rumble_hz=170, rumble=1.2, rumble_tau=0.09,
            mid_hz=650, mid=0.5, mid_q=0.9, drive=1.5, length=0.6, room=1.2,
            tail_out=0.65, tail_in=0.55, far_len=2.2,
            cycle=[(0.3, dict(bright=1800, ring=(900, 1500, 2600), tau=0.025, gain=0.7)),
                   (0.42, dict(bright=2600, ring=(1400, 2300, 3600), tau=0.02, gain=0.8))]),
    # Service Pistol: a sharp, bright crack and a short punch, the slide
    # snapping home.
    "shot_pistol": Gun(bark=0.75, bark_pitch=1.00, pow=1.05, pow_hz=330, crack_hz=5600, crack=0.92, crack_tau=0.0035, body_f0=230, body_f1=70,
            body_k=0.015, body_tau=0.04, body=0.9, rumble_hz=320, rumble=0.45, rumble_tau=0.045,
            mid_hz=1700, mid=0.35, mech=[(0.002, SLIDE), (0.035, dict(SLIDE, gain=0.35))],
            drive=1.1, length=0.25, room=0.9, tail_out=0.45, tail_in=0.42),
    # Hornet Machine Pistol: thin and buzzy, a high, light pop.
    "shot_mpistol": Gun(bark=0.60, bark_pitch=1.05, pow=0.45, pow_hz=430, crack_hz=6800, crack=0.81, crack_tau=0.0025, body_f0=280, body_f1=110,
            body_k=0.01, body_tau=0.025, body=0.7, rumble_hz=420, rumble=0.35, rumble_tau=0.03,
            mid_hz=2600, mid=0.45, mid_q=2.2, mech=[(0.002, dict(SLIDE, gain=0.35))], drive=0.9,
            length=0.17, room=0.75, tail_out=0.33, tail_in=0.32),
    # Warden Hand Cannon: a slow, heavy revolver. A deep boom with a
    # ringing frame, and the cylinder clicking round after.
    "shot_cannon": Gun(bark=1.50, bark_pitch=0.72, pow=1.20, pow_hz=220, crack_hz=3800, crack=0.96, crack_tau=0.006, body_f0=135, body_f1=50,
            body_k=0.03, body_tau=0.12, body=1.5, rumble_hz=190, rumble=1.0, rumble_tau=0.12,
            mid_hz=780, mid=0.45, mech=[(0.002, dict(bright=3300, ring=(2100, 3150, 4700), tau=0.004, gain=0.5))],
            drive=1.5, length=0.6, room=1.2, tail_out=0.68, tail_in=0.55, far_len=2.2,
            cycle=[(0.32, dict(bright=4200, ring=(3100, 4700), tau=0.008, gain=0.45))]),
    # Power weapons.
    "rail": Gun(dry=energy_dry("rail"), length=1.2, room=1.5, tail_out=0.55, tail_in=0.45,
            body_f0=140, body_f1=50, body_k=0.06, body_tau=0.25, body=1.3, far_hz=700, far_len=2.6),
    "plasma_shot": Gun(dry=energy_dry("plasma"), length=0.6, room=1.2, tail_out=0.5, tail_in=0.45,
            body_f0=110, body_f1=50, body_k=0.05, body_tau=0.18, body=1.2, far_hz=600, far_len=2.0),
    "arc_shot": Gun(dry=energy_dry("arc"), length=0.4, room=1.0, tail_out=0.45, tail_in=0.42,
            body_f0=240, body_f1=95, body_k=0.03, body_tau=0.09, body=1.0, far_hz=800, far_len=1.6),
    "pulse": Gun(dry=energy_dry("pulse"), length=0.14, room=0.8, tail_out=0.34, tail_in=0.32,
            body_f0=170, body_f1=60, body_k=0.012, body_tau=0.04, body=1.0, far_hz=1000, far_len=1.3),
    # New voices go in here, at the end: each one's noise is seeded by its
    # place in this list, so one put in the middle changes every gun after it.
    # The carried energy rifle.
    "shot_cell": Gun(dry=energy_dry("cell"), length=0.22, room=0.9, tail_out=0.42, tail_in=0.38,
            body_f0=210, body_f1=75, body_k=0.016, body_tau=0.05, body=1.0, far_hz=950, far_len=1.4),
    # Skyguard Flak Launcher: a wide tube throwing a fat shell. A hollow
    # 'thoonk' with a real gun's thump under it, more push than crack, then
    # the heavy bolt running home.
    "shot_flak": Gun(bark=1.10, bark_of="shot_shotgun", bark_pitch=0.62, pow=1.35, pow_hz=165, crack_hz=2300, crack=0.42,
            crack_tau=0.006, body_f0=190, body_f1=62, body_k=0.045, body_tau=0.12, body=1.6, rumble_hz=150, rumble=0.9,
            rumble_tau=0.08, mid_hz=430, mid=0.95, mid_q=4.5, drive=1.4, length=0.6, room=1.1,
            tail_out=0.6, tail_in=0.52, far_len=1.9,
            cycle=[(0.2, dict(bright=1700, ring=(820, 1400, 2300), tau=0.022, gain=0.6)),
                   (0.34, dict(bright=2300, ring=(1150, 1900, 3100), tau=0.018, gain=0.7))]),
    # Its shell going off in the air: a hard flat crack and a dull slap, no
    # deep boom, the sky rolling it back.
    "flak_burst": Gun(bark=1.40, bark_of="shot_dmr", bark_pitch=0.7, pow=1.25, pow_hz=210, crack_hz=3300, crack=1.0,
            crack_tau=0.009, body_f0=130, body_f1=48, body_k=0.03, body_tau=0.1, body=1.3, rumble_hz=260, rumble=1.3,
            rumble_tau=0.14, mid_hz=700, mid=0.6, mid_q=0.8, drive=1.7, length=0.7, room=1.6,
            tail_out=0.85, tail_in=0.55, far_hz=800, far_len=2.4),
}
for _g in GUNS.values():
    if not hasattr(_g, "dry"):
        _g.dry = None


# --------------------------------------------------------------------------
# Everything else a weapon says
# --------------------------------------------------------------------------

def blip(n, f, odd=0.3):
    """A digital pip: a sine with a little of its odd partials, squarer."""
    t = secs(n)
    ph = 2 * np.pi * f * t
    return np.sin(ph) + odd * np.sin(3 * ph) / 3 + odd * 0.6 * np.sin(5 * ph) / 5


def stepped(n, f0, f1, steps):
    """A tone falling (or rising) from f0 to f1 in hard steps: a readout."""
    t = secs(n)
    p = np.floor(t / t[-1] * steps) / steps
    f = f0 + (f1 - f0) * p
    return np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.5 + np.sin(2 * np.pi * np.cumsum(f) / SR) * 0.5


def confirms(rng):
    """The hit marker's voices, matched to its cut-corner look: each one a
    machine readout over a little real impact, so the ear tells them apart
    as quickly as the eye. Never shrill: the bright parts are a few ms."""
    out = {}

    # Hit: a dry, crisp digital 'tk'. A click, a 14 ms pip and a touch of weight.
    n = samples(0.07)
    hit = biquad(rng.standard_normal(n), "bp", 3000, 1.6) * env(n, 0.0, 0.004) * 1.1
    hit += blip(n, 1850, 0.5) * env(n, 0.0004, 0.006) * 0.45
    hit += drop_sine(n, 700, 300, 0.008, rng) * env(n, 0.0005, 0.014) * 0.5
    out["hit"] = finish(sat(hit, 2.0), 0.7)

    # Head: sharper, higher and doubled, 'tk-tink': a hard click, then two
    # quick pips a fifth apart and a short glassy ring. The key mark's voice.
    n = samples(0.26)
    hs = biquad(rng.standard_normal(n), "bp", 3800, 1.4) * env(n, 0.0, 0.002) * 1.1
    hs += drop_sine(n, 1100, 500, 0.006, rng) * env(n, 0.0004, 0.012) * 0.45
    pip = samples(0.05)
    place(hs, blip(pip, 2640, 0.4) * env(pip, 0.0003, 0.008) * 0.5, 0.004)
    place(hs, blip(pip, 3960, 0.3) * env(pip, 0.0003, 0.012) * 0.45, 0.032)
    ring = samples(0.2)
    place(hs, metal(ring, [3960, 5940], 0.035, rng, 0.004) * 0.25, 0.032)
    out["headshot"] = finish(hs, 0.75)

    # Plates soaking it: a muffled 'tunk' with a low shield buzz under it,
    # duller and lower than a plain hit.
    n = samples(0.11)
    t = secs(n)
    ah = metal(n, [760, 1240, 1900], 0.012, rng, 0.02) * 0.8
    ah += biquad(rng.standard_normal(n), "bp", 1300, 1.2) * env(n, 0.0, 0.005)
    buzz = np.sign(np.sin(2 * np.pi * 140 * t)) * env(n, 0.002, 0.03) * 0.18
    ah += onepole_lp(buzz, 1800)
    out["armor_hit"] = finish(ah, 0.6)

    # Plates breaking: a shield failing. A glassy crack, then a readout that
    # steps down and cuts out, over a low drop.
    n = samples(0.45)
    t = secs(n)
    ab = crackle(n, 1100, rng, 6000, 0.002) * env(n, 0.0, 0.07) * 1.3
    ab += metal(n, [2900, 3720, 4610], 0.02, rng, 0.03) * 0.25
    fall = samples(0.22)
    place(ab, stepped(fall, 2400, 700, 6) * env(fall, 0.002, 0.08) * 0.22, 0.03)
    ab += drop_sine(n, 420, 110, 0.04, rng) * env(n, 0.001, 0.07) * 0.6
    out["armor_break"] = finish(ab, 0.8)

    # Kill: the deepest of them. A heavy sub thud you feel, a dull punch on
    # top, and a two-pip readout rising to confirm it (the game raises the
    # whole sound's pitch a step for each kill of a streak).
    n = samples(0.6)
    k = drop_sine(n, 150, 38, 0.045, rng) * env(n, 0.001, 0.09) * 1.3
    k += drop_sine(n, 420, 160, 0.01, rng) * env(n, 0.0005, 0.02) * 0.5
    k += biquad(rng.standard_normal(n), "bp", 1800, 1.0) * env(n, 0.0, 0.004) * 0.7
    chime = np.zeros(n)
    for at, f in [(0.05, 1175), (0.11, 1760)]:
        m = samples(0.16)
        place(chime, blip(m, f, 0.35) * env(m, 0.001, 0.035) * 0.22, at)
    out["kill"] = finish(sat(k, 1.8) + chime, 0.85)
    return out


def breaths(rng):
    """Holding the breath behind a scope: a short drawn breath in, a soft
    let-go, and the gasp when it was held too long. Shaped breath noise."""
    out = {}

    def air(dur, lo, hi, shape):
        n = samples(dur)
        p = np.linspace(0, 1, n)
        x = rng.standard_normal(n)
        # The mouth's shape: a band that slides as the breath moves.
        y = np.zeros(n)
        chunk = samples(0.02)
        for s in range(0, n, chunk):
            f = lo + (hi - lo) * p[s]
            seg = slice(max(0, s - chunk), min(n, s + chunk))
            y[s:s + chunk] = biquad(x[seg], "bp", f, 0.9)[-len(y[s:s + chunk]):]
        return onepole_lp(onepole_lp(y, 2200), 2200) * shape(p)

    out["breath_in"] = finish(air(0.38, 700, 1500, lambda p: np.sin(np.pi * np.clip(p * 1.3, 0, 1)) ** 2), 0.45)
    out["breath_out"] = finish(air(0.55, 1100, 500, lambda p: np.clip(p / 0.1, 0, 1) * np.exp(-p * 3.0)), 0.4)
    gasp = np.concatenate([air(0.2, 900, 1900, lambda p: np.sin(np.pi * p) ** 1.5) * 1.2,
            air(0.6, 1200, 450, lambda p: np.clip(p / 0.05, 0, 1) * np.exp(-p * 2.5))])
    out["breath_gasp"] = finish(gasp, 0.55)
    return out


def one_shots(rng):
    """Draws, charge and spin loops (the confirms are `confirms`)."""
    out = {}
    t = secs(samples(0.28))

    # Drawing a gun: cloth, then the weapon seating in the hands.
    n = samples(0.28)
    cloth = onepole_lp(rng.standard_normal(n), 2500) * np.sin(np.pi * np.clip(t[:n] / 0.16, 0, 1)) ** 2
    draw = cloth * 0.5
    place(draw, clack(rng, bright=2400, ring=(1600, 2500, 3900), tau=0.02, gain=0.9), 0.15)
    out["draw_gun"] = finish(draw, 0.55)
    # A blade drawn: a short, bright metallic slide.
    n = samples(0.32)
    t = secs(n)
    slide = biquad(rng.standard_normal(n), "bp", 5200, 2.0) * np.sin(np.pi * np.clip(t / 0.25, 0, 1)) ** 2
    slide += metal(n, [3400, 5100], 0.02, rng) * env(n, 0.22, 0.05) * 0.3
    out["draw_blade"] = finish(slide, 0.5)

    # The Rail Lance charging: a rising whine with a hum under it. Played
    # from the start of a charge and held at its top while still held.
    n = samples(1.0)
    t = secs(n)
    f = 180 + 2600 * (t / 1.0) ** 1.6
    whine = np.sin(2 * np.pi * np.cumsum(f) / SR) * 0.4 + np.sin(2 * np.pi * np.cumsum(f * 2.01) / SR) * 0.15
    hum = np.sin(2 * np.pi * 60 * t) * 0.25 + crackle(n, 400, rng, 6000) * 0.5 * t * t
    out["rail_charge"] = finish((whine + hum) * np.clip(t / 0.05, 0, 1), 0.6)

    # The Storm Cannon's barrels spinning: a whirr that loops seamlessly
    # (whole cycles in one second, the noise crossfaded round). The game
    # raises its pitch and volume with the spin.
    n = samples(1.0)
    t = secs(n)
    ph = 2 * np.pi * 180 * t
    band = biquad(rng.standard_normal(n + samples(0.2)), "bp", 1200, 1.5)
    fade = samples(0.2)
    band[:fade] = band[:fade] * np.linspace(0, 1, fade) + band[n:n + fade] * np.linspace(1, 0, fade)
    band = norm(band[:n])
    whirr = np.sin(ph * 3) * 0.3 + np.sin(ph * 7) * 0.15 + band * 0.25 * (0.5 + 0.5 * np.sin(ph))
    out["storm_spin"] = norm(whirr, 0.5)
    return out


# --------------------------------------------------------------------------
# Reloads: one set per kind of gun (`ReloadCues.KINDS`), a sound for each
# thing the hand does. Each starts on its loudest moment, so it lands on the
# frame the hand gets there.

# `size` scales the pitch of every part (a small gun is higher), `mass` is
# how much low thump the magazine and the action carry, `plastic` how dull
# its magazine is, `slack` how long its parts take to settle.
RELOADS = {
    "pistol": dict(size=1.3, mass=0.35, plastic=0.3, slack=0.022),
    "smg": dict(size=1.12, mass=0.5, plastic=0.15, slack=0.026),
    "rifle": dict(size=0.92, mass=0.75, plastic=0.55, slack=0.034),
    "marksman": dict(size=0.76, mass=1.0, plastic=0.3, slack=0.045),
    "heavy": dict(size=0.55, mass=1.5, plastic=0.1, slack=0.07),
}


def scrape(rng, dur, lo, hi, gain=1.0):
    """Metal or plastic drawn along a guide: a band of noise that slides
    from `lo` to `hi` Hz, a little rough."""
    n = samples(dur)
    x = rng.standard_normal(n)
    p = np.linspace(0, 1, n)
    low, high = biquad(x, "bp", lo, 1.4), biquad(x, "bp", hi, 1.4)
    rough = 0.65 + 0.35 * np.sin(2 * np.pi * 95 * p * dur * (1 + 0.6 * p))
    return (low * (1 - p) + high * p) * rough * np.sin(np.pi * np.clip(p, 0, 1)) ** 0.7 * gain


def knock(rng, size, mass, gain=1.0, dull=0.0):
    """Two solid parts meeting: the click, a short body and a low thump."""
    n = samples(0.14)
    out = np.zeros(n)
    place(out, clack(rng, bright=3000 * size * (1 - 0.45 * dull), ring=(1900 * size, 3100 * size, 4700 * size),
            tau=0.02, gain=1.0 - 0.35 * dull), 0.001)
    out += biquad(rng.standard_normal(n), "bp", 900 * size, 1.1) * env(n, 0.0004, 0.009) * (0.5 + 0.5 * dull)
    out += drop_sine(n, 260 * size, 95 * size, 0.012, rng) * env(n, 0.0008, 0.022) * 0.7 * mass
    return out * gain


def reload_take(kind, step, rng):
    n = samples(0.34)
    out = np.zeros(n)
    if kind == "shotgun":
        if step == "shell":
            # The shell's rim clicks past the latch, its hull slides up the tube.
            place(out, knock(rng, 1.0, 0.5, 0.9, 0.5), 0.0)
            place(out, scrape(rng, 0.07, 1300, 2300, 0.3), 0.012)
            place(out, clack(rng, bright=3400, ring=(2300, 3600), gain=0.45), 0.075)
        elif step == "back":
            place(out, knock(rng, 0.72, 1.1), 0.0)
            place(out, scrape(rng, 0.1, 900, 1900, 0.4), 0.004)
            place(out, knock(rng, 0.6, 0.9, 0.6), 0.085)
        else:
            place(out, knock(rng, 0.8, 1.2), 0.0)
            place(out, clack(rng, bright=2600, ring=(1400, 2300, 3600), gain=0.6), 0.028)
        return finish(sat(norm(out), 1.4), 0.7)
    if kind == "revolver":
        if step == "out":
            # The latch, the cylinder swinging to its stop, the brass knocked out.
            place(out, clack(rng, bright=4000, ring=(2900, 4300, 6100), gain=0.9), 0.0)
            place(out, knock(rng, 1.0, 0.7, 0.7), 0.05)
            for i in range(6):
                tiny = samples(0.05)
                place(out, metal(tiny, [5200, 7400], 0.012, rng, 0.08) * rng.uniform(0.08, 0.2), 0.13 + rng.uniform(0, 0.12))
        elif step == "in":
            place(out, knock(rng, 1.1, 0.7, 0.9), 0.0)
            for i in range(5):
                place(out, clack(rng, bright=4400, ring=(3300, 5100), gain=rng.uniform(0.2, 0.45)), 0.012 + i * 0.011)
        elif step == "shut":
            place(out, knock(rng, 0.85, 1.1), 0.0)
            place(out, clack(rng, bright=3600, ring=(2400, 3900), gain=0.4), 0.03)
        else:
            # The hammer drawn back over its two notches.
            place(out, clack(rng, bright=4200, ring=(3100, 4700), tau=0.008, gain=0.55), 0.0)
            place(out, clack(rng, bright=3600, ring=(2700, 4100), tau=0.008, gain=0.9), 0.055)
        return finish(sat(norm(out), 1.3), 0.65)
    if kind == "cell":
        if step == "out":
            # The latch, the charge dying in a falling whine, the cell drawn out.
            place(out, clack(rng, bright=3600, ring=(2500, 3900), gain=0.8), 0.0)
            m = samples(0.16)
            place(out, zap(m, 1500 * rng.uniform(0.96, 1.04), 260, 0.05, rng, 0.5, 0.6) * env(m, 0.004, 0.05) * 0.3, 0.01)
            place(out, scrape(rng, 0.11, 1700, 900, 0.45), 0.02)
        elif step == "in":
            # Glass and steel up against the stop, the latch, the charge rising.
            place(out, knock(rng, 0.8, 1.1, 1.0, 0.25), 0.0)
            place(out, clack(rng, bright=3900, ring=(2800, 4400), gain=0.6), 0.035)
            m = samples(0.24)
            rise = np.sin(2 * np.pi * np.cumsum(np.linspace(420, 1250, m) * rng.uniform(0.97, 1.03)) / SR)
            place(out, rise * np.sin(np.pi * np.linspace(0, 1, m)) * 0.22, 0.05)
        elif step == "back":
            place(out, clack(rng, bright=3000, ring=(2000, 3300), gain=0.7), 0.0)
            place(out, scrape(rng, 0.06, 1400, 2500, 0.45), 0.004)
        else:
            place(out, knock(rng, 0.95, 0.9), 0.0)
            place(out, clack(rng, bright=3500, ring=(2400, 3900), gain=0.45), 0.02)
        return finish(sat(norm(out), 1.3), 0.65)
    g = RELOADS[kind]
    size, mass, dull, slack = g["size"], g["mass"], g["plastic"], g["slack"]
    if step == "out":
        # The catch, then the magazine sliding out of the well.
        place(out, clack(rng, bright=3700 * size, ring=(2600 * size, 4000 * size), gain=0.9), 0.0)
        place(out, scrape(rng, 0.09 + slack, 2100 * size, 1200 * size, 0.42), 0.01)
        place(out, knock(rng, size * 0.9, mass, 0.4, dull), 0.05 + slack)
    elif step == "in":
        # Home against its stop, the catch snapping over just after.
        place(out, knock(rng, size * 0.85, mass * 1.3, 1.0, dull), 0.0)
        place(out, clack(rng, bright=3900 * size, ring=(2700 * size, 4300 * size), gain=0.55), slack * 0.8)
    elif step == "back":
        place(out, clack(rng, bright=2900 * size, ring=(1900 * size, 3200 * size), gain=0.7), 0.0)
        place(out, scrape(rng, 0.05 + slack, 1500 * size, 2900 * size, 0.55), 0.002)
        place(out, knock(rng, size, mass * 0.6, 0.55), 0.045 + slack)
    else:
        # Let go: the spring drives it home.
        place(out, knock(rng, size, mass * 1.1), 0.0)
        place(out, clack(rng, bright=3300 * size, ring=(2300 * size, 3700 * size, 5600 * size), tau=0.02, gain=0.5), slack * 0.5)
    return finish(sat(norm(out), 1.3), 0.65)


# --------------------------------------------------------------------------
# Spent cases landing: one for each case `ShotFx` throws and each ground

# The ringing partials of each case, how much body it has and how long it
# rings (s). A brass case is a small open tube: high, thin and gone at once.
CASES = {
    "rifle": dict(ring=(3150, 5230, 7900), body=1500, tau=0.016, weight=0.35),
    "pistol": dict(ring=(4550, 7100, 9800), body=2300, tau=0.011, weight=0.2),
    "shell": dict(ring=(1850, 3300), body=820, tau=0.006, weight=0.6),
    "cell": dict(ring=(940, 1710, 2900), body=520, tau=0.02, weight=1.0),
}


def case_take(kind, ground, rng):
    c = CASES[kind]
    n = samples(0.2)
    off = rng.uniform(0.94, 1.06)
    ring = [f * off for f in c["ring"]]
    out = np.zeros(n)

    def tap(at, gain):
        m = samples(0.12)
        click = biquad(rng.standard_normal(m), "bp", ring[0] * 1.2, 0.9) * env(m, 0.0, 0.0012)
        body = biquad(rng.standard_normal(m), "bp", c["body"] * off, 2.2) * env(m, 0.0003, 0.006)
        note = metal(m, ring, c["tau"], rng, 0.02)
        if ground == "soft":
            # Dirt or snow swallows it: a small pat and no ring.
            pat = onepole_lp(rng.standard_normal(m), 900) * env(m, 0.001, 0.012)
            hit = norm(pat) * 0.8 + norm(body) * 0.25 + note * 0.02
        elif ground == "wood":
            board = drop_sine(m, 520 * off, 310 * off, 0.01, rng) * env(m, 0.0004, 0.014)
            hit = norm(click) * 0.4 + norm(body) * 0.6 + board * (0.4 + c["weight"]) + note * 0.12
        elif ground == "metal":
            # The plate it lands on answers under the case's own ring.
            plate = metal(m, [610 * off, 1370 * off, 2240 * off], 0.022, rng, 0.03)
            hit = norm(click) * 0.7 + norm(body) * 0.4 + note * 0.4 + plate * 0.22
        else:
            hit = norm(click) * 0.7 + norm(body) * (0.3 + 0.4 * c["weight"]) + note * 0.42
        place(out, hit * gain, at)

    tap(0.0, 1.0)
    if ground != "soft":
        # It lands on its rim and tips over onto its side.
        tap(rng.uniform(0.022, 0.05), rng.uniform(0.3, 0.55))
    return finish(out, 0.6)


def cases():
    out = {}
    for k, kind in enumerate(CASES):
        for j, ground in enumerate(["hard", "metal", "wood", "soft"]):
            rng = np.random.default_rng(6000 + k * 31 + j * 7)
            for i in range(3):
                out["case_%s_%s_%d" % (kind, ground, i + 1)] = case_take(kind, ground, rng)
    return out


def reloads():
    out = {}
    sets = {kind: ["out", "in", "back", "home"] for kind in RELOADS}
    sets["revolver"] = ["out", "in", "shut", "back"]
    sets["shotgun"] = ["shell", "back", "home"]
    sets["cell"] = ["out", "in", "back", "home"]
    for k, (kind, steps) in enumerate(sets.items()):
        for j, step in enumerate(steps):
            rng = np.random.default_rng(3000 + k * 31 + j * 7)
            for i in range(3 if step == "shell" else 2):
                out["reload_%s_%s_%d" % (kind, step, i + 1)] = reload_take(kind, step, rng)
    return out


# --------------------------------------------------------------------------

def write_ogg(path, x):
    pcm = (np.clip(x, -1, 1) * 32000).astype("<i2").tobytes()
    tmp = path + ".tmp.wav"
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp, "-c:a", "libvorbis",
            "-q:a", "7", path], check=True)
    os.remove(tmp)


def write_wav(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32000).astype("<i2").tobytes())


def main():
    args = sys.argv[1:]
    wav_dir = None
    if "--wav" in args:
        i = args.index("--wav")
        wav_dir = args[i + 1]
        del args[i:i + 2]
    names = set(args)
    made = {}
    for seed, (name, g) in enumerate(GUNS.items()):
        if names and name not in names:
            continue
        rng = np.random.default_rng(1000 + seed * 17)
        for i in range(3):
            made["%s_out_%d" % (name, i + 1)] = take(g, rng, "out", name, i)
            made["%s_in_%d" % (name, i + 1)] = take(g, rng, "in", name, i)
        for i in range(2):
            made["%s_far_%d" % (name, i + 1)] = far_take(g, rng)
        # Their own chance, so adding a place never changes the takes above.
        rng = np.random.default_rng(5000 + seed * 17)
        for i in range(3):
            made["%s_tight_%d" % (name, i + 1)] = take(g, rng, "tight", name, i)
            made["%s_hall_%d" % (name, i + 1)] = take(g, rng, "hall", name, i)
    if not names or "misc" in names:
        made.update(one_shots(np.random.default_rng(7)))
    if not names or "confirms" in names:
        made.update(confirms(np.random.default_rng(11)))
        made.update(breaths(np.random.default_rng(13)))
    if not names or "reloads" in names:
        made.update(reloads())
    if not names or "cases" in names:
        made.update(cases())
    for name, x in made.items():
        if wav_dir:
            write_wav(os.path.join(wav_dir, name + ".wav"), x)
        else:
            write_ogg(os.path.join(HERE, name + ".ogg"), x)
        print(name, "%.2f s" % (len(x) / SR))


if __name__ == "__main__":
    main()
