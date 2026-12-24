"""Makes the sounds of armor being worn in this folder (`Footsteps`,
`FrameDrawIn`), from code and from this folder's own CC0 takes (`impact_*`,
`melee_armor_*`, see assets/LICENSES.md), so no outside pack is
needed.

	python3 assets/sounds/world/make_wear_sounds.py [names]

What an armor frame adds to a footstep, laid over the ground's own sound. It
starts with the foot's strike and the plates settle just after it:

* wear_webbing_1-4: a slim carrier: straps creak, one small buckle ticks.
* wear_plates_1-4: plates in a carrier: a dull knock, cloth, a buckle.
* wear_heavy_1-4: a hard shell: a low clank and the weight coming down.
* wear_scrap_1-4: bolted scrap: loose tin rattling.
* wear_lacquer_1-4: laced lames: a quick run of dry, woody clacks.
* wear_quilt_1-4: a quilted liner: padded cloth brushing, nothing hard.
* wear_shell_1-4: thin white shells: one light, hollow click.

A frame going on and coming off, each two takes:

* armor_on_light, _medium, _heavy: the watch's light rising while the pieces
  come in, and each latching home. `LATCHES` are the moments
  `FrameDrawIn.STARTS` plus `piece_time` show them whole: change both.
* armor_off: buckles let go and the light falling away.
"""

import sys

import numpy as np

from make_armor_sounds import SR, mix, own, ring
from make_world_sounds import _snap, _sub, fft_filter, norm, write_ogg

LATCHES = (0.3, 0.42, 0.54, 0.68)


def cloth(rng, gain, length, low=500.0, high=3200.0, rise=0.3):
	"""Cloth and webbing moving: soft noise that swells and dies away."""
	n = int(length * SR)
	k = np.linspace(0.0, 1.0, n)
	x = fft_filter(rng.standard_normal(n), SR, low=low, high=high)
	return norm(x * np.minimum(k / rise, 1.0) * (1.0 - k) ** 1.5, 1.0) * gain


def buckle(rng, gain, hz=3200.0):
	hz *= rng.uniform(0.92, 1.08)
	return ring(gain, [hz, hz * 1.62], 0.012)


def wear_webbing(rng, i):
	return mix([(cloth(rng, 0.6, 0.13, 900.0, 4200.0), 0.0),
			(buckle(rng, 0.35, 3600.0), rng.uniform(0.03, 0.05))], 0.2, 1.1)


def wear_plates(rng, i):
	return mix([(own("impact_pad_%d" % (i + 1), 0.55, 0.9, low=160.0, length=0.12), 0.0),
			(ring(0.35, [620.0 + 45.0 * i, 1130.0 + 60.0 * i], 0.02), 0.012),
			(cloth(rng, 0.35, 0.16, 700.0, 3000.0), 0.01),
			(buckle(rng, 0.22), rng.uniform(0.05, 0.075))], 0.24, 1.3)


def wear_heavy(rng, i):
	base = 290.0 * (1.0 + 0.06 * i)
	return mix([(_sub(0.4, 130.0, 60.0, 0.045), 0.0),
			(own("melee_armor_%d" % (i % 3 + 1), 0.6, 0.6, low=180.0, high=2600.0, length=0.2), 0.0),
			(ring(0.75, [base, base * 2.3, base * 3.9], 0.045), 0.008),
			(ring(0.28, [base * 1.7, base * 4.4], 0.03), rng.uniform(0.07, 0.095))], 0.34, 1.5)


def wear_scrap(rng, i):
	parts = [(own("impact_metal_%d" % (i + 1), 0.35, 1.15, low=700.0, length=0.07), 0.0)]
	for k in range(5):
		hz = rng.uniform(1300.0, 2700.0)
		parts.append((ring(0.5 * 0.78 ** k, [hz, hz * 1.47, hz * 2.21], 0.022), 0.012 + 0.03 * k + rng.uniform(0.0, 0.014)))
	return mix(parts, 0.28, 1.4)


def wear_lacquer(rng, i):
	parts = [(cloth(rng, 0.25, 0.16, 800.0, 2600.0), 0.0)]
	for k in range(4):
		hz = rng.uniform(780.0, 1050.0) * (1.0 + 0.09 * k)
		clack = ring(0.6 * 0.8 ** k, [hz, hz * 2.6], 0.009)
		parts.append((clack, 0.006 + 0.021 * k + rng.uniform(0.0, 0.006)))
	return mix(parts, 0.2, 1.2)


def wear_quilt(rng, i):
	return mix([(cloth(rng, 0.9, 0.2, 300.0, 1700.0, 0.4), 0.0),
			(own("impact_soft_%d" % (i + 1), 0.3, 0.7, high=900.0, length=0.1), 0.0)], 0.24, 1.0)


def wear_shell(rng, i):
	hz = 1500.0 * (1.0 + 0.05 * i)
	return mix([(ring(0.7, [hz, hz * 1.9, hz * 3.1], 0.011), 0.004),
			(ring(0.3, [hz * 1.25, hz * 2.4], 0.009), rng.uniform(0.045, 0.06)),
			(cloth(rng, 0.2, 0.1, 1200.0, 5000.0), 0.0)], 0.16, 1.1)


def shimmer(rng, gain, length, start_hz, end_hz):
	"""The light a piece comes in under: a soft glassy sweep."""
	n = int(length * SR)
	t = np.arange(n) / SR
	k = t / length
	f = start_hz * (end_hz / start_hz) ** k
	turn = 2 * np.pi * np.cumsum(f) / SR
	x = np.sin(turn) + 0.5 * np.sin(1.503 * turn) + 0.25 * np.sin(2.01 * turn)
	x *= 0.75 + 0.25 * np.sin(2 * np.pi * 27.0 * t)
	x += 0.5 * norm(fft_filter(rng.standard_normal(n), SR, low=2500.0, high=7000.0), 1.0)
	return norm(x * np.minimum(k / 0.15, 1.0) * (1.0 - k) ** 1.2, 1.0) * gain


def latch(rng, gain, weight):
	"""One piece home: a click, then the body of it, deeper the heavier."""
	hz = {"light": 1700.0, "medium": 980.0, "heavy": 430.0}[weight] * rng.uniform(0.94, 1.06)
	low = {"light": 0.12, "medium": 0.35, "heavy": 0.7}[weight]
	return mix([(_snap(rng, 0.5, 2400.0, 0.003), 0.0),
			(ring(0.6, [hz, hz * 1.8, hz * 3.1], 0.02 if weight == "light" else 0.035), 0.002),
			(own("impact_pad_%d" % rng.integers(1, 5), 0.4, 0.85, low=90.0 if weight == "heavy" else 260.0), 0.0),
			(_sub(low, 150.0, 60.0, 0.05), 0.0)], 0.24, 1.4) * gain


def armor_on(weight):
	def make(rng, i):
		parts = [(shimmer(rng, 0.3, 0.72, 420.0, 1500.0), 0.0), (cloth(rng, 0.2, 0.5), 0.05)]
		for at, gain in zip(LATCHES, (0.75, 0.5, 0.6, 0.9)):
			parts.append((latch(rng, gain, weight), at))
		return mix(parts, 0.98, 1.3)
	return make


def armor_off(rng, i):
	return mix([(buckle(rng, 0.5, 2600.0), 0.0), (_snap(rng, 0.4, 2000.0, 0.004), 0.0),
			(buckle(rng, 0.4, 2300.0), 0.09), (cloth(rng, 0.45, 0.35, 400.0, 2600.0), 0.03),
			(shimmer(rng, 0.28, 0.42, 1300.0, 380.0), 0.06)], 0.52, 1.2)


VOICES = {"wear_webbing": (wear_webbing, 4), "wear_plates": (wear_plates, 4), "wear_heavy": (wear_heavy, 4),
		"wear_scrap": (wear_scrap, 4), "wear_lacquer": (wear_lacquer, 4), "wear_quilt": (wear_quilt, 4),
		"wear_shell": (wear_shell, 4), "armor_on_light": (armor_on("light"), 2),
		"armor_on_medium": (armor_on("medium"), 2), "armor_on_heavy": (armor_on("heavy"), 2),
		"armor_off": (armor_off, 2)}


if __name__ == "__main__":
	for voice, (make, takes) in VOICES.items():
		if len(sys.argv) > 1 and voice not in sys.argv[1:]:
			continue
		rng = np.random.default_rng(sum(map(ord, voice)))
		for take in range(takes):
			write_ogg("%s_%d" % (voice, take + 1), make(rng, take), SR, 4)
