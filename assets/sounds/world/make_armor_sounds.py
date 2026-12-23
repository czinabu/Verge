"""Makes the sounds of armor being shot and breaking in this folder (`Sfx`,
`PlateWear`), from code and from this folder's own CC0 takes (`impact_*`,
`melee_armor_*`, see assets/LICENSES.md), so no outside pack is needed.

	python3 assets/sounds/world/make_armor_sounds.py [names]

* impact_plate_1-5: a round stopped by an armor plate: a hard tick, a short
  dull ring and a thump behind it. Shorter and drier than a round on a
  metal wall, so the two are told apart.
* impact_pad_1-4: a round soaked by armor's cloth and padding: a muffled
  slap with no ring.
* plate_break_1-3: armor giving way, heard by everyone near: a sharp crack,
  a splitting crunch and pieces falling.
* armor_lost_1-2: the same from inside it, for the wearer: heavier and
  lower, the crack muffled, then a short ringing.
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_world_sounds import HERE, _ring, _snap, _sub, fft_filter, norm, read, write_ogg  # noqa: E402

SR = 44100


def own(name, gain, speed=1.0, low=0.0, high=None, length=None):
	"""A take from this folder at `speed`, filtered and cut to `length` s."""
	x = read(os.path.join(HERE, name + ".ogg"), SR)
	x = np.interp(np.arange(0, len(x) - 1, speed), np.arange(len(x)), x)
	if low or high:
		x = fft_filter(x, SR, low=low, high=high)
	if length:
		x = x[: int(length * SR)].copy()
		x *= np.linspace(1.0, 0.0, len(x)) ** 1.5
	return norm(x, 1.0) * gain


def ring(gain, freqs, decay):
	return _ring(gain, freqs, decay)


def mix(parts, length, drive):
	y = np.zeros(int(length * SR))
	for x, delay in parts:
		d = int(delay * SR)
		k = min(len(x), len(y) - d)
		y[d : d + k] += x[:k]
	y = np.tanh(norm(y, 1.0) * drive)
	tail = int(0.05 * SR)
	y[-tail:] *= np.linspace(1.0, 0.0, tail)
	return norm(y, 0.9)


def shards(rng, gain, count, first, last):
	"""Small hard pieces knocking down, thinning out."""
	y = np.zeros(int((last + 0.15) * SR))
	for k in range(count):
		at = first + (last - first) * (k + rng.uniform(0.0, 0.8)) / count
		hit = ring(1.0, [rng.uniform(1500, 2600), rng.uniform(3000, 4600)], rng.uniform(0.01, 0.022))
		hit = hit * gain * (1.0 - 0.7 * k / count) * rng.uniform(0.5, 1.0)
		d = int(at * SR)
		n = min(len(hit), len(y) - d)
		y[d : d + n] += hit[:n]
	return y


def impact_plate(rng, i):
	base = 1150.0 * (1.0 + 0.07 * i)
	return mix([(_snap(rng, 0.8, 3000.0, 0.003), 0.0),
			(own("impact_metal_%d" % (i + 1), 0.6, 0.82, low=250.0, length=0.13), 0.0),
			(ring(0.4, [base, base * 1.83, base * 2.9], 0.035), 0.0),
			(own("impact_flesh_%d" % (i + 1), 0.4, 0.8, high=1400.0), 0.0),
			(_sub(0.35, 190.0, 80.0, 0.035), 0.0)], 0.24, 1.7)


def impact_pad(rng, i):
	return mix([(_snap(rng, 0.3, 1200.0, 0.004), 0.0),
			(own("impact_soft_%d" % (i + 1), 0.8, 0.85, high=2600.0), 0.0),
			(own("impact_flesh_%d" % (i + 1), 0.7, 0.72, high=1600.0), 0.0),
			(_sub(0.35, 140.0, 60.0, 0.05), 0.0)], 0.24, 1.5)


def plate_break(rng, i):
	return mix([(_snap(rng, 1.0, 2200.0, 0.006), 0.0),
			(own("impact_hard_%d" % (i + 1), 0.8, 0.8), 0.0),
			(own("melee_armor_%d" % (i + 1), 0.9, 0.74), 0.004),
			(own("impact_wood_%d" % (i + 1), 0.55, 1.25, low=500.0), 0.016),
			(_snap(rng, 0.5, 2600.0, 0.005), 0.034),
			(_sub(0.5, 150.0, 48.0, 0.09), 0.0),
			(shards(rng, 0.3, 11, 0.12, 0.55), 0.0)], 0.75, 1.8)


def armor_lost(rng, i):
	tone = np.arange(int(0.8 * SR)) / SR
	whine = 0.07 * np.sin(2 * np.pi * 2900.0 * tone) * np.minimum(tone / 0.08, 1.0) * np.exp(-tone / 0.25)
	return mix([(fft_filter(plate_break(rng, i), SR, high=2400.0), 0.0),
			(own("melee_heavy_%d" % (i + 1), 0.8, 0.7, high=1800.0), 0.0),
			(_snap(rng, 0.5, 1500.0, 0.005), 0.0),
			(_sub(0.9, 105.0, 36.0, 0.16, 0.02), 0.0),
			(whine, 0.03)], 0.95, 1.6)


VOICES = {"impact_plate": (impact_plate, 5), "impact_pad": (impact_pad, 4),
		"plate_break": (plate_break, 3), "armor_lost": (armor_lost, 2)}


if __name__ == "__main__":
	for voice, (make, takes) in VOICES.items():
		if len(sys.argv) > 1 and voice not in sys.argv[1:]:
			continue
		rng = np.random.default_rng(sum(map(ord, voice)))
		for take in range(takes):
			write_ogg("%s_%d" % (voice, take + 1), make(rng, take), SR, 4)
