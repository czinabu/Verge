"""Makes the sound of each kind of melee weapon cutting the air (`Sfx`,
`MeleeWeapon.swing_voice`), from code and this folder's own CC0 `swing_*`
takes (see assets/LICENSES.md), so no outside pack is needed.

	python3 assets/sounds/world/make_swing_sounds.py [voices]

A swing is air torn round a moving edge: noise in a band that climbs as the
blade speeds up and falls as it slows. What tells the weapons apart:

* swing_knife: short, high and thin, a flick.
* swing_blade: a sword's cut, the middle of the set.
* swing_katana: longer and cleaner, a narrow band that sings a little.
* swing_axe: lower, with the head's flutter in it.
* swing_spear: a thrust: a quick hiss that rises and stops, no sweep back.
* swing_hammer: long, slow and deep, a heave of air with almost no hiss.

The sound starts as the
blade begins to move (`MeleeWeapon._begin_swing`), so it peaks as the blow
lands. The bare hands keep the plain `swing` takes.
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_world_sounds import HERE, fft_filter, norm, read, write_ogg  # noqa: E402

SR = 44100
TAKES = 4
# length (s), peak (share of it), the band's low and high centre (Hz), its
# width (share of the centre), flutter (Hz, depth), body (Hz, gain), how much
# of a recorded woosh is under it and its speed, and how loud it ends up.
VOICES = {
	"swing_knife": (0.15, 0.35, 1100, 3300, 0.6, 0, 0.0, 0, 0.0, 0.35, 1.5, 0.5),
	"swing_blade": (0.24, 0.28, 480, 1800, 0.7, 0, 0.0, 170, 0.08, 0.5, 1.0, 0.7),
	"swing_katana": (0.3, 0.26, 650, 2500, 0.3, 0, 0.0, 210, 0.1, 0.35, 0.95, 0.7),
	"swing_axe": (0.32, 0.3, 300, 1050, 0.8, 34, 0.45, 110, 0.1, 0.5, 0.72, 0.8),
	"swing_spear": (0.2, 0.42, 800, 2600, 0.5, 0, 0.0, 150, 0.15, 0.3, 1.2, 0.65),
	"swing_hammer": (0.48, 0.3, 150, 520, 0.8, 17, 0.35, 75, 0.18, 0.45, 0.5, 0.95),
}


def swept(rng, n, centre, width):
	"""Noise through a two-pole band whose centre moves sample by sample."""
	x = rng.standard_normal(n)
	low = band = 0.0
	out = np.empty(n)
	f = 2.0 * np.sin(np.pi * np.minimum(centre, SR / 7) / SR)
	for i in range(n):
		low += f[i] * band
		band += f[i] * (x[i] - low - width * band)
		out[i] = band
	return out


def take(voice, i):
	length, peak, lo, hi, width, flutter, depth, body, body_gain, air, speed, loud = VOICES[voice]
	rng = np.random.default_rng(sum(map(ord, voice)) * 10 + i)
	length *= rng.uniform(0.93, 1.07)
	n = int(length * SR)
	u = np.linspace(0.0, 1.0, n)
	# How fast the edge goes: up to the peak, then easing off.
	pace = np.where(u < peak, np.sin(u / peak * np.pi / 2) ** 2, np.cos((u - peak) / (1 - peak) * np.pi / 2) ** 2)
	if voice == "swing_spear":
		pace = np.where(u < peak, (u / peak) ** 1.6, np.cos((u - peak) / (1 - peak) * np.pi / 2) ** 4)
	y = norm(swept(rng, n, lo + (hi - lo) * pace * rng.uniform(0.92, 1.08), width), 1.0)
	if flutter:
		y *= 1.0 - depth * (0.5 + 0.5 * np.sin(2 * np.pi * flutter * u * length + rng.uniform(0, 6)))
	y *= pace ** 1.3
	if body:
		tone = np.sin(2 * np.pi * np.cumsum(body * (0.75 + 0.5 * pace)) / SR) + 0.6 * norm(fft_filter(rng.standard_normal(n), SR, low=body * 0.6, high=body * 2.2), 1.0)
		y += body_gain * tone * pace ** 1.5
	# A real woosh under it, its own loudest moment laid on this one's.
	real = read(os.path.join(HERE, "swing_%d.ogg" % (1 + (i * 3 + len(voice)) % 8)), SR)
	real = norm(np.interp(np.arange(0, len(real) - 1, speed), np.arange(len(real)), real), 1.0)
	smooth = np.convolve(np.abs(real), np.ones(800) / 800, "same")
	start = int(peak * n) - int(np.argmax(smooth))
	for k in range(max(0, -start), min(len(real), n - start)):
		y[start + k] += air * real[k]
	fade = int(0.012 * SR)
	y[:fade // 3] *= np.linspace(0, 1, fade // 3)
	y[-fade:] *= np.linspace(1, 0, fade)
	return norm(np.tanh(norm(y, 1.0) * 1.3), loud)


if __name__ == "__main__":
	for voice in sys.argv[1:] or VOICES:
		for i in range(TAKES):
			y = take(voice, i)
			write_ogg(os.path.join(HERE, "%s_%d" % (voice, i + 1)), y, SR)
			spec = np.abs(np.fft.rfft(y)) ** 2
			hz = np.fft.rfftfreq(len(y), 1 / SR)
			loudest = np.argmax(np.convolve(y ** 2, np.ones(1500), "same")) / SR
			print("%s_%d %.2f s, loudest at %.0f ms, middle of its energy %.0f Hz, rms %.3f" % (
					voice, i + 1, len(y) / SR, loudest * 1000, hz[np.searchsorted(np.cumsum(spec), spec.sum() / 2)], np.sqrt((y ** 2).mean())))
