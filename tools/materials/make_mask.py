"""Makes a finish's chip mask (Mask.png) from its ORM map: white where the
paint is worn through to metal (ORM blue), black on paint. Run after a
re-export of a finish with chips (`GearShapes.FINISHES`):

    python tools/materials/make_mask.py assets/textures/gear/plate
"""
import sys
from pathlib import Path

from PIL import Image, ImageFilter

folder = Path(sys.argv[1])
blue = Image.open(folder / "ORM.png").convert("RGB").split()[2]
# Paint is metal 0.1, bare metal 0.9: a short ramp between keeps chip edges soft.
mask = blue.point(lambda v: max(0, min(255, int((v - 102) * 255 / (179 - 102)))))
# A pixel of blur, wrapped so the mask still tiles: soft edges glitter less.
mask = mask.convert("L")
w, h = mask.size
tiled = Image.new("L", (w * 3, h * 3))
for x in range(3):
    for y in range(3):
        tiled.paste(mask, (x * w, y * h))
mask = tiled.filter(ImageFilter.GaussianBlur(1)).crop((w, h, 2 * w, 2 * h))
mask.save(folder / "Mask.png", optimize=True)
