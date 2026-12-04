"""Makes the artifacts' relic sounds in this folder (`RelicView`), from code
only: no samples, nothing to credit (CC0, see assets/LICENSES.md).

	python3 assets/sounds/world/make_relic_sounds.py

* relic_open: the relic raised and opening, a latch click, a mechanism
  turning and a rising shimmer (played pitched per relic while it is raised).
* relic_rewind: Time Rewind, a clock ticking backwards faster and faster
  under a reversed swell, landing on a soft chime.
* relic_cloak_on: Phase Cloak going on, an airy shimmer falling away into
  a hush.
* relic_cloak_off: the cloak breaking or running out, a shimmer rising to
  a soft pop.
* relic_overclock: Overclock Core, a turbine spooling up into a bright hum.
* relic_burnout: the overclock burning out, a falling whine, sputtering
  pops, crackle and a hiss of steam.
* relic_bloom: Static Bloom, a deep electric thump, a rising zap and a
  spray of crackle as every rig near you cuts out.
* relic_ready: the relic ready again, a low soft bell (its wearer only).
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_world_sounds import fft_filter, norm, write_ogg  # noqa: E402
from make_chip_sounds import bell, env, glide, noise, pad, t_of  # noqa: E402

SR = 44100
rng = np.random.default_rng(11)


def click(seconds, f=3200, decay=180.0):
	n = int(SR * seconds)
	return fft_filter(noise(seconds), SR, f * 0.5, f * 2.5) * env(n, 0.0004, decay)


def place(out, piece, at):
	i = int(at * SR)
	end = min(len(out), i + len(piece))
	if i < len(out):
		out[i:end] += piece[:end - i]


def open_():
	s = 0.6
	out = np.zeros(int(SR * s))
	place(out, click(0.05, 2600) * 0.9, 0.0)
	place(out, click(0.05, 4200) * 0.5, 0.03)
	for i in range(7):
		place(out, click(0.03, 1800 + i * 200, 260.0) * 0.25, 0.08 + i * 0.045)
	n = len(out)
	rise = np.clip(np.arange(n) / n, 0, 1) ** 1.3
	shimmer = (glide(900, 2400, s, 1.4) * 0.25 + glide(1350, 3600, s, 1.4) * 0.12) * rise
	air = fft_filter(noise(s), SR, 3000, 10000) * rise * 0.12
	tail = np.minimum(1.0, (n - np.arange(n)) / (0.03 * SR))
	return norm((out + shimmer + air) * tail, 0.7)


def rewind():
	s = 1.3
	n = int(SR * s)
	out = np.zeros(n)
	# Ticks backwards: each tick's tail before its strike, closer and closer.
	at = 0.02
	gap = 0.16
	while at < 0.85:
		tick = click(0.04, 3800, 120.0)[::-1] * 0.6
		place(out, tick, at)
		at += gap
		gap = max(0.025, gap * 0.8)
	# A reversed swell: noise and a tone growing to a cut, as a tape run back.
	swell_s = 0.9
	m = int(SR * swell_s)
	grow = (np.arange(m) / m) ** 2.5
	swell = (fft_filter(noise(swell_s), SR, 400, 7000) * 0.5 + glide(220, 880, swell_s, 2.0) * 0.4) * grow
	place(out, swell, 0.0)
	place(out, bell([660, 990, 1320], 0.45, 7.0) * 0.5, 0.9)
	place(out, glide(160, 60, 0.4, 0.6) * env(int(SR * 0.4), 0.002, 9.0) * 0.6, 0.9)
	return norm(out, 0.85)


def cloak_on():
	s = 1.0
	n = int(SR * s)
	shimmer = sum(glide(f, f * 0.45, s, 0.6) * (0.3 / (1 + i)) for i, f in enumerate((2600, 3900, 5200)))
	air = fft_filter(noise(s), SR, 2500, 11000) * 0.35
	shape = env(n, 0.03, 3.2)
	hush = fft_filter(noise(s), SR, 300, 1500) * env(n, 0.15, 4.0) * 0.25
	return norm((shimmer + air) * shape + hush, 0.6)


def cloak_off():
	s = 0.6
	n = int(SR * s)
	rise = (np.arange(n) / n) ** 2
	shimmer = sum(glide(f * 0.5, f, s, 1.6) * (0.3 / (1 + i)) for i, f in enumerate((2400, 3600, 4800))) * rise
	air = fft_filter(noise(s), SR, 2500, 10000) * rise * 0.3
	out = (shimmer + air) * np.minimum(1.0, (n - np.arange(n)) / (0.02 * SR))
	full = pad(out, 0.9)
	place(full, bell([180, 360], 0.3, 18.0) * 0.6, 0.58)
	return norm(full, 0.6)


def overclock():
	s = 1.6
	n = int(SR * s)
	t = t_of(s)
	spool = glide(140, 1100, s, 0.45)
	harm = glide(280, 2200, s, 0.45) * 0.35
	whir = np.sign(glide(70, 520, s, 0.45)) * 0.12
	hum = (np.sin(2 * np.pi * 110 * t) * 0.3 + np.sin(2 * np.pi * 220.5 * t) * 0.15) * np.clip((t - 0.4) / 0.4, 0, 1)
	shape = np.clip(t / 0.08, 0, 1) * np.exp(-np.maximum(t - 1.0, 0) * 4.0)
	hiss = fft_filter(noise(s), SR, 4000, 12000) * 0.12 * shape
	return norm((spool * 0.5 + harm + fft_filter(whir, SR, 0, 3000) + hum) * shape + hiss, 0.75)


def burnout():
	s = 1.8
	n = int(SR * s)
	out = np.zeros(n)
	place(out, glide(1200, 90, 1.1, 0.5) * env(int(SR * 1.1), 0.002, 2.5) * 0.4, 0.0)
	for _ in range(14):
		at = rng.uniform(0.05, 1.2) ** 1.3
		pop = fft_filter(noise(0.08), SR, 200, 3000) * env(int(SR * 0.08), 0.0008, 60.0) * rng.uniform(0.4, 1.0)
		place(out, pop, at)
	crackle = np.zeros(n)
	for _ in range(220):
		at = int(rng.uniform(0.0, 1.0) ** 1.5 * SR)
		w = int(rng.uniform(0.0006, 0.003) * SR)
		crackle[at:at + w] += rng.uniform(-1, 1) * np.exp(-at / SR * 2.0)
	out += fft_filter(crackle, SR, 1500, 9000) * 0.7
	steam = fft_filter(noise(s), SR, 2500, 9000) * env(n, 0.3, 1.6) * 0.3
	return norm(out + steam, 0.8)


def bloom_():
	s = 1.5
	n = int(SR * s)
	thump = glide(70, 28, s, 0.5) * env(n, 0.003, 4.0)
	zap = glide(300, 2600, 0.35, 1.8) * env(int(SR * 0.35), 0.01, 3.0) * 0.4
	crackle = np.zeros(n)
	for _ in range(260):
		at = int(rng.uniform(0.02, 0.9) ** 1.4 * SR)
		w = int(rng.uniform(0.0006, 0.004) * SR)
		crackle[at:at + w] += rng.uniform(-1, 1) * np.exp(-at / SR * 2.5)
	crackle = fft_filter(crackle, SR, 1000, 10000)
	buzz = np.sign(glide(120, 60, s, 0.6)) * env(n, 0.005, 5.0) * 0.15
	out = thump + pad(zap, s) + crackle * 0.9 + fft_filter(buzz, SR, 0, 2500)
	return norm(out, 0.9)


def ready():
	s = 0.9
	a = bell([523.25, 1046.5], s, 4.5) * 0.5
	b = np.concatenate([np.zeros(int(0.12 * SR)), bell([784, 1568], s - 0.12, 4.5) * 0.4])
	return norm(a + pad(b, s)[:len(a)], 0.4)


SOUNDS = {"relic_open": open_, "relic_rewind": rewind, "relic_cloak_on": cloak_on, "relic_cloak_off": cloak_off,
		"relic_overclock": overclock, "relic_burnout": burnout, "relic_bloom": bloom_, "relic_ready": ready}

if __name__ == "__main__":
	for name in sys.argv[1:] or SOUNDS:
		write_ogg(name, SOUNDS[name](), SR)
		print("wrote", name)
