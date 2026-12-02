"""Turn a Material Maker export (<graph>_albedo/_normal/_orm.png) into an ambientCG-style set:
<textures>/<Name>/Color.jpg, NormalGL.jpg (OpenGL, +Y) and Roughness.jpg (greyscale, ORM's green),
JPG quality 90. The colour map is scaled per channel in linear light so its mean lands on the set's
target exactly (the graphs get within a few percent; this takes out the rest), then the result is
measured: means, luminance spread, roughness and how well opposite edges meet (on the maps
before JPG).

Usage: python -I convert_surfaces.py <graph> <export dir> <textures dir>   (needs Pillow and numpy)
"""
import pathlib
import sys

import numpy as np
from PIL import Image

# graph: (set name, target mean, "linear" or "srgb")
SETS = {
    # Concrete012's measured mean (linear 0.249, 0.216, 0.163 = sRGB about 0.535, 0.500, 0.438)
    "concrete_cast": ("ConcreteCast", (0.249, 0.216, 0.163), "linear"),
    "steel_worn": ("SteelWorn", (0.43, 0.43, 0.43), "srgb"),
}
LUMA = np.array([0.2126, 0.7152, 0.0722])


def to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(l):
    l = np.clip(l, 0.0, 1.0)
    return np.where(l <= 0.0031308, l * 12.92, 1.055 * l ** (1 / 2.4) - 0.055)


def load(p):
    return np.asarray(Image.open(p).convert("RGB"), np.float64) / 255.0


def seam(a):
    """Mean step across the wrap edges over the mean step between the edge pixels and their inner
    neighbours (about 1 = seamless; a hard seam shows as several times that)."""
    inner = (np.abs(a[1] - a[0]).mean() + np.abs(a[-1] - a[-2]).mean()
             + np.abs(a[:, 1] - a[:, 0]).mean() + np.abs(a[:, -1] - a[:, -2]).mean()) / 4
    edge = (np.abs(a[0] - a[-1]).mean() + np.abs(a[:, 0] - a[:, -1]).mean()) / 2
    return edge / max(inner, 1e-9)


def main(graph, src, dst):
    name, target, space = SETS[graph]
    src = pathlib.Path(src)
    out = pathlib.Path(dst) / name
    out.mkdir(parents=True, exist_ok=True)
    lin = to_lin(load(src / f"{graph}_albedo.png"))
    target = np.array(target)
    for _ in range(6):  # scale in linear light until the chosen mean hits the target
        m = lin.reshape(-1, 3).mean(0) if space == "linear" else to_srgb(lin).reshape(-1, 3).mean(0)
        k = target / m if space == "linear" else (to_lin(target) / to_lin(m))
        lin = lin * k
    col = to_srgb(lin)
    src_nrm = load(src / f"{graph}_normal.png")
    Image.fromarray(np.round(col * 255).astype(np.uint8)).save(out / "Color.jpg", quality=90)
    nrm = Image.open(src / f"{graph}_normal.png").convert("RGB")
    nrm.save(out / "NormalGL.jpg", quality=90)
    orm = np.asarray(Image.open(src / f"{graph}_orm.png").convert("RGB"))
    src_r = orm[:, :, 1] / 255.0
    Image.fromarray(orm[:, :, 1]).save(out / "Roughness.jpg", quality=90)

    c = load(out / "Color.jpg")
    l = to_lin(c)
    r = np.asarray(Image.open(out / "Roughness.jpg"), np.float64) / 255.0
    n = load(out / "NormalGL.jpg")
    print(f"{name}: {c.shape[1]}x{c.shape[0]}")
    print("  sRGB mean   ", np.round(c.reshape(-1, 3).mean(0), 3))
    print("  linear mean ", np.round(l.reshape(-1, 3).mean(0), 3))
    print("  luminance std (sRGB) %.3f" % (c @ LUMA).std())
    print("  roughness mean %.3f  p1 %.2f  p99 %.2f" % (r.mean(), np.percentile(r, 1), np.percentile(r, 99)))
    print("  normal mean ", np.round(n.reshape(-1, 3).mean(0), 3))
    # Measured on the maps before JPG: its 8 px blocks add about a level of step at any block edge.
    print("  seam ratio (1 = seamless): colour %.2f  normal %.2f  roughness %.2f" % (seam(col), seam(src_nrm), seam(src_r)))
    for f in ("Color.jpg", "NormalGL.jpg", "Roughness.jpg"):
        print("  %-13s %7.0f KB" % (f, (out / f).stat().st_size / 1024))


if __name__ == "__main__":
    main(*sys.argv[1:4])
