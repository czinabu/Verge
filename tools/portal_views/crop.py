#!/usr/bin/env python3
"""Cuts the pictures a watch portal shows from the all-round ones.

    godot --path . --resolution 1024x1024 res://tests/visual_check.tscn -- <dir> --portal-views-only
    python3 tools/portal_views/crop.py <dir> [place ...]

Reads <dir>/<place>_round.png (4096 x 2048, north in the middle) and writes
assets/portal_views/<place>.jpg: the half of the place that lies ahead when
facing HEADINGS[place] (degrees, clockwise from north), from 67.5 degrees up
to 67.5 down, the span `portal_opening.gdshader` reads. Needs Pillow.
"""
import pathlib
import sys

from PIL import Image, ImageChops

# The way each place looks its best and most like itself.
HEADINGS = {"home": 0, "plaza": 42, "ashfront": 20, "frostline": 6,
	"arena": 0, "marsh": -15, "dunes": -34, "rift": 0, "meridian": 95}
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets" / "portal_views"


def main() -> None:
	folder = pathlib.Path(sys.argv[1])
	for place in sys.argv[2:] or HEADINGS:
		round_view = Image.open(folder / f"{place}_round.png").convert("RGB")
		turned = ImageChops.offset(round_view, -round(HEADINGS[place] / 360 * 4096), 0)
		turned.crop((1024, 256, 3072, 1792)).save(OUT / f"{place}.jpg", quality=90)
		print("wrote", OUT / f"{place}.jpg")


if __name__ == "__main__":
	main()
