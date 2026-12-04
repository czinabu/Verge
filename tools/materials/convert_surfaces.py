"""Turn a Material Maker export (<graph>_albedo/_normal/_orm.png) into an ambientCG-style set:
<textures>/<Name>/Color.jpg, NormalGL.jpg (OpenGL, +Y) and Roughness.jpg (greyscale, ORM's green),
JPG quality 90. The colour map is scaled per channel in linear light so its mean lands on the set's
target exactly (the graphs get within a few percent; this takes out the rest), then the result is
measured: means, luminance spread, roughness and how well opposite edges meet (on the maps
before JPG).

A set may name a base scan (another set in <textures>, tileable): the scan is tiled once over the
graph's tile, upscaled to the export's size with wrap-around, and the graph is laid over it. Its
albedo is then a colour multiplier stored halved (0.5 = no change, applied in linear light), its
roughness an offset stored around 0.5, and its normal is blended over the scan's (whiteout blend).

Usage: python -I convert_surfaces.py <graph> <export dir> <textures dir>   (needs Pillow and numpy)
"""
import pathlib
import sys

import numpy as np
from PIL import Image

# graph: (set name, target mean, "linear" or "srgb", base scan or None)
SETS = {
    # On the Concrete012 scan, keeping its measured mean (linear 0.249, 0.216, 0.163).
    "concrete_cast": ("ConcreteCast", (0.249, 0.216, 0.163), "linear", "Concrete012"),
    "steel_worn": ("SteelWorn", (0.43, 0.43, 0.43), "srgb", None),
    # Rime over blue ice: the colour map is used as it is (worlds keep the ice white-blue).
    "glacial_ice": ("GlacialIce", (0.66, 0.75, 0.82), "srgb", None),
    # Frosted slate for the glacier's rock layer (the ground shader uses its detail, not its hue).
    "frost_rock": ("FrostRock", (0.36, 0.38, 0.41), "srgb", None),
    # A frozen river's safe ice under wind-packed snow, and young black ice over deep water
    # (ice_sheet.gdshader lays them; the two must stay far apart in brightness).
    "river_ice": ("RiverIce", (0.61, 0.70, 0.77), "srgb", None),
    "thin_ice": ("ThinIce", (0.083, 0.129, 0.159), "srgb", None),
    # The lounge's oiled planks and its sofa's leather (Look's "wood" and "leather", used untinted).
    "wood_planks": ("WoodPlanks", (0.42, 0.26, 0.15), "srgb", None),
    "leather": ("Leather", (0.30, 0.16, 0.10), "srgb", None),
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


def upscale_tiled(img, size):
    """Resize a tileable image to size x size without edge artefacts: resize a 3 x 3 tiling, keep the middle."""
    w = img.size[0]
    big = Image.new(img.mode, (w * 3, w * 3))
    for i in range(3):
        for j in range(3):
            big.paste(img, (i * w, j * w))
    big = big.resize((size * 3, size * 3), Image.LANCZOS)
    return big.crop((size, size, size * 2, size * 2))


def decode_n(a):
    return a * 2.0 - 1.0


def main(graph, src, dst):
    name, target, space, base = SETS[graph]
    src = pathlib.Path(src)
    out = pathlib.Path(dst) / name
    out.mkdir(parents=True, exist_ok=True)
    alb = load(src / f"{graph}_albedo.png")
    src_nrm = load(src / f"{graph}_normal.png")
    src_r = np.asarray(Image.open(src / f"{graph}_orm.png").convert("RGB"), np.float64)[:, :, 1] / 255.0
    if base:
        size = alb.shape[0]
        bdir = pathlib.Path(dst) / base
        b_col = np.asarray(upscale_tiled(Image.open(bdir / "Color.jpg").convert("RGB"), size), np.float64) / 255.0
        b_nrm = np.asarray(upscale_tiled(Image.open(bdir / "NormalGL.jpg").convert("RGB"), size), np.float64) / 255.0
        b_r = np.asarray(upscale_tiled(Image.open(bdir / "Roughness.jpg").convert("L"), size), np.float64) / 255.0
        lin = to_lin(np.clip(b_col, 0, 1)) * (alb * 2.0)
        n1, n2 = decode_n(b_nrm), decode_n(src_nrm)
        n = np.dstack([n1[..., 0] + n2[..., 0], n1[..., 1] + n2[..., 1], n1[..., 2] * n2[..., 2]])
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        src_nrm = n * 0.5 + 0.5
        src_r = np.clip(b_r + (src_r - 0.5), 0.0, 1.0)
    else:
        lin = to_lin(alb)
    target = np.array(target)
    for _ in range(6):  # scale in linear light until the chosen mean hits the target
        m = lin.reshape(-1, 3).mean(0) if space == "linear" else to_srgb(lin).reshape(-1, 3).mean(0)
        k = target / m if space == "linear" else (to_lin(target) / to_lin(m))
        lin = lin * k
    col = to_srgb(lin)
    Image.fromarray(np.round(col * 255).astype(np.uint8)).save(out / "Color.jpg", quality=90)
    Image.fromarray(np.round(src_nrm * 255).astype(np.uint8)).save(out / "NormalGL.jpg", quality=90)
    Image.fromarray(np.round(src_r * 255).astype(np.uint8)).save(out / "Roughness.jpg", quality=90)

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
