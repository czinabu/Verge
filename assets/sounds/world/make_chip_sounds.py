"""Makes the ability chips' sounds in this folder (`ChipView`), from code
only: no samples, nothing to credit (CC0, see assets/LICENSES.md).

	python3 assets/sounds/world/make_chip_sounds.py

* chip_charge: the port winding up, a rising whine with a buzz under it
  (played pitched per chip while the chip charges).
* chip_blink: Phase Step, a sharp rush of air falling away and a pop.
* chip_barrier: Kinetic Barrier coming up, a low hum swelling under a
  glassy chord.
* chip_barrier_hit: a round striking the shell, a glassy tink.
* chip_barrier_break: the shell shattering when it runs out.
* chip_pulse: Shock Pulse, a deep thump, a crack and electric crackle.
* chip_ready: the chip ready again, two soft bell notes (heard by its
  wearer only).
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_world_sounds import fft_filter, norm, write_ogg  # noqa: E402

SR = 44100
rng = np.random.default_rng(7)


def t_of(seconds):
	return np.arange(int(SR * seconds)) / SR


def env(n, attack, decay):
	t = np.arange(n) / SR
	a = np.clip(t / max(attack, 1e-4), 0, 1)
	return a * np.exp(-np.maximum(t - attack, 0) * decay)


def glide(f0, f1, seconds, curve=1.0):
	t = t_of(seconds)
	f = f0 + (f1 - f0) * (t / seconds) ** curve
	return np.sin(2 * np.pi * np.cumsum(f) / SR)


def bell(freqs, seconds, decay):
	t = t_of(seconds)
	out = np.zeros_like(t)
	for i, f in enumerate(freqs):
		out += np.sin(2 * np.pi * f * t) * np.exp(-t * decay * (1 + 0.4 * i)) / (1 + i * 0.5)
	return out


def noise(seconds):
	return rng.standard_normal(int(SR * seconds))


def pad(x, seconds):
	out = np.zeros(int(SR * seconds))
	out[:len(x)] += x[:len(out)]
	return out


def charge():
	s = 0.4
	n = int(SR * s)
	whine = glide(380, 1500, s, 1.6) * 0.5 + glide(760, 3000, s, 1.6) * 0.18
	buzz = np.sign(glide(90, 180, s)) * 0.12
	hiss = fft_filter(noise(s), SR, 2000, 7000) * 0.15
	rise = np.clip(np.arange(n) / n, 0, 1) ** 1.5
	tail = np.minimum(1.0, (n - np.arange(n)) / (0.02 * SR))
	return norm((whine + fft_filter(buzz, SR, 0, 1500) + hiss) * rise * tail, 0.7)


def blink():
	s = 0.55
	n = int(SR * s)
	rush = fft_filter(noise(s), SR, 600, 9000) * env(n, 0.01, 9.0)
	fall = glide(2200, 180, s, 0.5) * env(n, 0.003, 7.0) * 0.6
	pop = bell([140, 290], s, 22.0) * 0.8
	sub = glide(120, 40, s, 0.7) * env(n, 0.002, 12.0) * 0.6
	return norm(rush * 0.7 + fall + pop + sub, 0.85)


def barrier():
	s = 1.2
	n = int(SR * s)
	t = t_of(s)
	hum = (np.sin(2 * np.pi * 110 * t) + 0.5 * np.sin(2 * np.pi * 220 * t) + 0.25 * np.sin(2 * np.pi * 331 * t))
	hum *= np.clip(t / 0.18, 0, 1) * np.exp(-np.maximum(t - 0.2, 0) * 3.0) * 0.5
	glass = bell([880, 1318.5, 1760, 2637], s, 3.5) * 0.45
	whoom = fft_filter(noise(s), SR, 200, 1800) * env(n, 0.08, 6.0) * 0.4
	return norm(hum + glass + whoom, 0.8)


def barrier_hit():
	s = 0.4
	n = int(SR * s)
	tink = bell([2320, 3710, 5150, 6980], s, 14.0)
	click = fft_filter(noise(s), SR, 3000, 12000) * env(n, 0.0005, 120.0)
	return norm(tink * 0.7 + click * 0.5, 0.7)


def barrier_break():
	s = 1.0
	out = np.zeros(int(SR * s))
	for _ in range(26):
		at = int(rng.uniform(0, 0.35) * SR)
		f = rng.uniform(1800, 6500)
		piece = bell([f, f * 1.47, f * 2.13], 0.25, rng.uniform(18, 40)) * rng.uniform(0.2, 0.6)
		out[at:at + len(piece)] += piece[:len(out) - at]
	n = len(out)
	crash = fft_filter(noise(s), SR, 1500, 11000) * env(n, 0.002, 7.0) * 0.6
	fall = glide(900, 120, s, 0.6) * env(n, 0.01, 4.0) * 0.35
	return norm(out + crash + fall, 0.8)


def pulse():
	s = 1.1
	n = int(SR * s)
	thump = glide(85, 32, s, 0.5) * env(n, 0.002, 5.0)
	crack = fft_filter(noise(s), SR, 800, 6000) * env(n, 0.0008, 30.0) * 0.8
	crackle = np.zeros(n)
	for _ in range(160):
		at = int(rng.uniform(0.01, 0.75) ** 1.6 * SR)
		w = int(rng.uniform(0.0008, 0.004) * SR)
		crackle[at:at + w] += rng.uniform(-1, 1) * np.exp(-at / SR * 3.0)
	crackle = fft_filter(crackle, SR, 1200, 9000) * 0.9
	zap = glide(1400, 300, s, 0.4) * env(n, 0.002, 10.0) * 0.25
	return norm(thump * 1.0 + crack + crackle + zap, 0.9)


def ready():
	s = 0.7
	a = bell([1046.5, 2093], s, 6.0) * 0.5
	b = np.concatenate([np.zeros(int(0.09 * SR)), bell([1568, 3136], s - 0.09, 6.0) * 0.5])
	return norm(a + pad(b, s)[:len(a)], 0.45)


SOUNDS = {"chip_charge": charge, "chip_blink": blink, "chip_barrier": barrier, "chip_barrier_hit": barrier_hit,
		"chip_barrier_break": barrier_break, "chip_pulse": pulse, "chip_ready": ready}

if __name__ == "__main__":
	for name in sys.argv[1:] or SOUNDS:
		write_ogg(name, SOUNDS[name](), SR)
		print("wrote", name)
