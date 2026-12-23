"""Makes the portals' sounds in this folder (`PortalSound`, `Main._plunge`),
from code only: no samples, nothing to credit (CC0, see assets/LICENSES.md).

	python3 assets/sounds/world/make_portal_sounds.py [names]

* portal_open: air drawn in and rising, then the ring blooming open on
  `BLOOM` seconds (`PortalSound.OPEN_LEAD`): a deep soft thump under an open
  glassy chord.
* portal_hum: the open ring, a low beating fifth with thin air moving
  round it (a loop with no seam).
* portal_through: you going through, a rush that swells past you on
  `THROUGH` seconds (`Main.through_time`) and falls away into the lane.
* portal_close: the ring folding over `FOLD` seconds (`Portal.fold_time`),
  everything falling into a point, and a small pop as it shuts.
* portal_snap: the ring cut off at once (a sign-out called off): the pop,
  with a fizz and a falling tone after it.
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_world_sounds import fft_filter, norm, write_ogg  # noqa: E402

SR = 44100
BLOOM = 0.5
THROUGH = 0.55
FOLD = 0.6
HUM = 8.0
## The portals' chord: A, E, B, E, an open one that is neither glad nor sad.
CHORD = [220.0, 329.6, 493.9, 659.3]


def t_of(seconds):
	return np.arange(int(SR * seconds)) / SR


def tone(freqs):
	"""A sine following `freqs` (Hz, one a sample)."""
	return np.sin(2 * np.pi * np.cumsum(freqs) / SR)


def sweep_noise(centre, width, rng):
	"""Air whose pitch follows `centre` (Hz, one a sample): fixed bands of
	noise, each let through while the centre is near it (`width` octaves)."""
	n = len(centre)
	out = np.zeros(n)
	where = np.log2(centre)
	spec = np.fft.rfft(rng.standard_normal(n))
	f = np.log2(np.maximum(np.fft.rfftfreq(n, 1.0 / SR), 1.0))
	for band in np.arange(6.0, 14.0, 0.33):
		part = np.fft.irfft(spec * np.exp(-0.5 * ((f - band) / 0.3) ** 2), n=n)
		part /= max(np.sqrt(np.mean(part ** 2)), 1e-9)
		out += part * np.exp(-0.5 * ((where - band) / width) ** 2)
	return out * 0.2


def after(t, at, attack, decay):
	"""An envelope that starts at `at`: up over `attack` s, then dying away."""
	u = t - at
	return np.clip(u / attack, 0, 1) * np.exp(-np.maximum(u - attack, 0) * decay) * (u >= 0)


def ends(x, fade_in=0.004, fade_out=0.15):
	a, b = int(fade_in * SR), int(fade_out * SR)
	x = x.copy()
	x[:a] *= np.linspace(0, 1, a)
	x[-b:] *= np.linspace(1, 0, b) ** 2
	return x


def glass(t, at, decay, attack=0.03):
	out = np.zeros_like(t)
	for i, f in enumerate(CHORD):
		for cents in (-4.0, 4.0):
			out += np.sin(2 * np.pi * f * 2 ** (cents / 1200) * t + i) * after(t, at, attack, decay * (1 + 0.25 * i)) / (1 + 0.45 * i)
	return out * 0.25


def pop(t, at):
	return (tone(55 + 170 * np.exp(-np.maximum(t - at, 0) / 0.02)) * after(t, at, 0.002, 26.0)
			+ np.sin(2 * np.pi * 1318.5 * t) * after(t, at, 0.002, 30.0) * 0.2)


def open_():
	rng = np.random.default_rng(11)
	t = t_of(1.9)
	up = np.clip(t / BLOOM, 0, 1)
	drawn = np.where(t < BLOOM, up ** 2.2, np.exp(-(t - BLOOM) * 5.0))
	air = sweep_noise(300 * 2 ** (3.4 * up), 0.6, rng) * drawn
	rise = tone(70 * 2 ** (1.65 * up ** 1.5)) * drawn * 0.45
	thump = tone(42 + 60 * np.exp(-np.maximum(t - BLOOM, 0) / 0.06)) * after(t, BLOOM - 0.01, 0.012, 6.0)
	return norm(ends(air * 0.55 + rise + thump * 0.8 + glass(t, BLOOM - 0.03, 2.6) * 1.1), 0.8)


def hum():
	"""Every part runs whole cycles of the loop, so it has no seam."""
	rng = np.random.default_rng(12)
	n = int(HUM * SR)
	t = np.arange(n) / SR

	def whole(f):
		return round(f * HUM) / HUM

	def slow(cycles, phase=0.0):
		return 0.5 + 0.5 * np.sin(2 * np.pi * cycles * t / HUM + phase)

	x = np.zeros(n)
	for f, level in ((55.0, 0.2), (110.0, 0.32), (165.0, 0.32), (220.0, 0.3), (330.0, 0.16)):
		x += level * (np.sin(2 * np.pi * whole(f) * t) + np.sin(2 * np.pi * (whole(f) + 3 / HUM) * t + f))
	x *= 0.8 + 0.2 * slow(3)
	spec = np.fft.rfft(rng.standard_normal(n))
	f = np.fft.rfftfreq(n, 1.0 / SR)
	for centre, cycles, phase, level in ((620.0, 2, 0.0, 0.26), (1250.0, 3, 2.0, 0.2), (2600.0, 5, 4.0, 0.09)):
		band = np.fft.irfft(spec * np.exp(-0.5 * ((f - centre) / (centre * 0.12)) ** 2), n=n)
		x += norm(band, 1.0) * level * 2.0 * (0.25 + 0.75 * slow(cycles, phase))
	return norm(x, 0.6)


def through():
	rng = np.random.default_rng(13)
	t = t_of(1.7)
	up = np.clip(t / THROUGH, 0, 1)
	past = np.maximum(t - THROUGH, 0)
	swell = np.where(t < THROUGH, up ** 1.8, np.exp(-past * 3.2))
	# The pitch of it falls as it goes by, as anything passing you does.
	air = sweep_noise(np.where(t < THROUGH, 420 * 2 ** (2.6 * up), 2546 * 2 ** (-2.8 * (1 - np.exp(-past * 4)))), 0.75, rng) * swell
	body = tone(np.where(t < THROUGH, 60 + 80 * up ** 2, 52 + 88 * np.exp(-past * 7))) * swell
	shimmer = glass(t, 0.05, 0.6, THROUGH - 0.05) * np.exp(-past * 4.0)
	return norm(ends(air * 0.8 + body * 0.75 + shimmer * 0.45, 0.01, 0.4), 0.85)


def close():
	rng = np.random.default_rng(14)
	t = t_of(1.0)
	down = np.clip(t / FOLD, 0, 1)
	going = np.where(t < FOLD, np.clip(t / 0.06, 0, 1) * (0.55 + 0.45 * down), 1.0 * np.exp(-(t - FOLD) * 40))
	air = sweep_noise(2600 * 2 ** (-3.0 * down), 0.5, rng) * going
	fall = (tone(330 * 2 ** (-2.0 * down ** 1.3)) + 0.5 * tone(494 * 2 ** (-2.0 * down ** 1.3))) * going
	return norm(ends(air * 0.55 + fall * 0.4 + pop(t, FOLD - 0.02) * 1.1), 0.7)


def snap():
	rng = np.random.default_rng(15)
	t = t_of(0.7)
	fizz = fft_filter(rng.standard_normal(len(t)), SR, 1500, 7000) * after(t, 0.0, 0.002, 14.0)
	fizz *= 0.4 + 0.6 * (np.interp(t, np.arange(0, 0.71, 0.012), rng.random(60)[:len(np.arange(0, 0.71, 0.012))]) > 0.45)
	fall = tone(90 + 400 * np.exp(-t * 9)) * after(t, 0.0, 0.004, 8.0)
	return norm(ends(pop(t, 0.0) * 0.8 + fizz * 0.25 + fall * 0.4, 0.001), 0.7)


SOUNDS = {"portal_open": open_, "portal_hum": hum, "portal_through": through, "portal_close": close,
		"portal_snap": snap}

if __name__ == "__main__":
	for name in sys.argv[1:] or SOUNDS:
		write_ogg(name, SOUNDS[name](), SR)
