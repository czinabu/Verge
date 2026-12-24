# Gear finishes (Material Maker)

Surface textures for worn gear: armor plates, helmets, packs, straps and
rubber. They are laid on by `GearShapes.dress_finish`
(`core/visual/gear_shapes.gd`), projected triplanar in the piece's own space,
and tinted by the finish's colour. Every map is a neutral grey that tiles
seamlessly (except rustpaint's rust, which is brown; its paint is
grey). The exported maps live in `assets/textures/gear/<finish>/`:

| File          | Contents                                                        |
|---------------|-----------------------------------------------------------------|
| `Color.png`   | albedo (grey, sRGB)                                             |
| `NormalGL.png`| normal map, OpenGL convention (green = +Y), as Godot expects    |
| `ORM.png`     | R ambient occlusion, G roughness, B metalness                   |

## The materials

| Finish folder | Graph            | What it is                                                                                   |
|---------------|------------------|----------------------------------------------------------------------------------------------|
| `plate`       | `armor_plate`    | Painted composite/steel plate: mottled paint, fine dents, scratches and paint chips that show bare metal (the only metallic finish, about 6% of the tile). |
| `fabric`      | `fabric_weave`   | 500D Cordura-style 2x2 basket weave, 256 yarns across the tile.                              |
| `webbing`     | `webbing`        | Woven nylon strap (MOLLE webbing): fine ribs along U, 256 across the tile.                   |
| `rubber`      | `rubber`         | Matte rubber with fine grain and faint scuffs.                                               |
| `gunmetal`    | `gunmetal`       | Machined steel/aluminium (gun receivers): fine brushing along U, a few tiny tool marks, slight burnished wear spots; metallic about 0.85. Tile about 0.25 m. |
| `polymer`     | `polymer`        | Injection-moulded gun polymer: fine grip stipple, faint mould mottling, a few light scuffs. Tile about 0.15 m. |
| `carpaint`    | `carpaint`       | A race car's clear-coated metal-flake paint: very faint orange peel, a few fine swirl scratches, faint road dust in a few soft patches (slightly lighter and rougher, seen up close), rare small stone chips (about 2% of grid cells) to a mid-grey primer (about 0.35 sRGB). Metallic about 0.35. Tile about 1.0 m. |
| `rustpaint`   | `rustpaint`      | Weathered painted metal for war-zone props: mostly clean faded grey paint (mottled about +-3%); a low-frequency mask picks a few weathered zones per tile, and only there does it break down into ragged flaking, clusters of small rust pits, scratches through to rust and short rust runs and stains along V, with a little grime. Rust is a dark, dull brown (about 8% of the tile, rough, metal 0.2). Tile about 0.6 m. |

## Our own guns' grain

`gun_detail.py` (plain Python, no Material Maker) writes
`assets/textures/gear/gun_detail.png`, the four grains our own guns and
attachments share: brushed metal, stippled polymer, smooth paint and pitted
scrap, side by side and read as a texture array by
`assets/shaders/gun_surface.gdshader`. What is worn, dirty or marked is not
here: that is each model's own atlas, baked by `tools/blender/gunskin.py`.

## Armor's grain

`armor_detail.py` writes `assets/textures/gear/armor_detail.png` the same
way, five grains for armor, helmets and packs: painted plate, bare metal,
woven nylon, webbing and rubber, read by
`assets/shaders/armor_surface.gdshaderinc`. Where it is worn and dirty is in
each mesh (`GearShapes.surface`).

## World surfaces

More graphs make tileable sets for built world surfaces, read by
`assets/shaders/surface.gdshader` (world-space triplanar; the colour map is
used as it is, times the world's tint). They are laid out like the ambientCG
sets beside them: `assets/textures/<Name>/Color.jpg` (sRGB),
`NormalGL.jpg` (OpenGL, green = +Y) and `Roughness.jpg` (greyscale), JPG
quality 90. `export_surfaces.ps1` exports them and `convert_surfaces.py`
turns Material Maker's PNGs into that layout, scales the colour map so its
mean lands on the set's target exactly, and prints its means, luminance
spread, roughness and a seam check. A set can name a base scan: then the graph's albedo is a colour
multiplier (stored halved), its roughness an offset around 0.5, and its normal
is blended over the scan's.

| Set            | Graph           | Tile   | Size | What it is |
|----------------|-----------------|--------|------|------------|
| `ConcreteCast` | `concrete_cast` | 4.5 m  | 2048 | Weathered cast-in-place concrete (for the `concrete` kind) on the ambientCG Concrete012 scan: the scan, tiled once per 4.5 m as it was used before and upscaled, gives the base colour, pores, aggregate and roughness; the graph lays the structure over it. Formwork panels on a 1.5 m grid, set half a panel in from the tile edge: joint grooves about 1 cm wide and 1.5 mm deep (35 % darker) with a little spalling, each panel one flat shade (+-5 %), dark tie holes about 2.5 cm across near some panel corners, hairline cracks in a few places and water stains 30 to 60 cm long dripping down from stretches of the horizontal joints (about 15 % darker, a little smoother; down the wall is towards smaller V). The mean is Concrete012's (linear 0.249, 0.216, 0.163). |
| `SteelWorn`    | `steel_worn`    | 2.5 m  | 1024 | Worn painted steel (for the `metal` kind): near-neutral grey paint (sRGB mean 0.43, worlds tint it), faintly mottled, soft wear patches to darker bare steel, small light scratches (a few through to the steel), a faint brown-grey rust bloom and a few shallow dents. Roughness about 0.74 to 0.8 on paint, 0.5 on bare steel. |
| `RiverIce`     | `river_ice`     | 4 m    | 1024 | A frozen river's safe ice (for `Look.ice_sheet`), U across the river and V along its flow: milky blue-grey ice, cloudy in layers, under wind-packed snow in patches along V, bubble trails stretched along the flow, white hairline cracks a hand or two across and a few long fractures. sRGB mean about 0.61, 0.70, 0.77. |
| `ThinIce`      | `thin_ice`      | 4 m    | 1024 | Young black ice over deep water (the lake's thin ice in `Look.ice_sheet`): near-black blue-green, glassy (roughness about 0.05), stacked discs of frozen gas in loose clusters, jagged white fractures round plates about a metre across with finer ones off them, a few frost flowers. sRGB mean about 0.08, 0.13, 0.16: it must stay far darker than RiverIce. |
| `WoodPlanks`   | `wood_planks`   | 2 m    | 2048 | Oiled plank flooring for the base lounge (`Look` "wood": its floor, bar, shelves and table): twelve boards across the tile (U), each column cut once or twice at staggered joints, every board its own shade and warmth, long grain along V, faint rings, a few small dark knots and a 2 mm dark gap between boards (the tile's U edge falls on a gap, so the seam check reads near 0 there). sRGB mean about 0.42, 0.26, 0.15, roughness about 0.5. |
| `Leather`      | `leather`       | 1 m    | 1024 | Worn upholstery leather for the lounge's sofa and stools (`Look` "leather"): pebble grain about 4.5 mm across, soft creases a hand long, burnished patches a little lighter and glossier. sRGB mean about 0.30, 0.16, 0.10, roughness about 0.6 (0.36 burnished). |

```
pwsh -File tools\materials\export_surfaces.ps1 [-Only concrete_cast] [-Python <python with Pillow and numpy>]
```

## Files

- `src/common.glsl`: shared helpers. All noise is periodic over UV 0..1, so
  every output tiles.
- `src/<graph>.glsl`: one surface per material. Each defines
  `ares_out_albedo`, `ares_out_metallic`, `ares_out_roughness`,
  `ares_out_ao` and `ares_out_height` (height in millimetres).
- `build_ptex.py`: writes `<graph>.ptex` next to itself from the GLSL. Each
  graph is one custom shader node, Material Maker's `normal_map2` node (height
  to normal, strength set from the metres the tile covers (0.5 m unless the
  material gives its own) and a per-material exaggeration),
  and the Material node.
- `export_surfaces.ps1`, `convert_surfaces.py`: the world-surface export (above).
- `<graph>.ptex`: the generated graphs (open them in Material Maker to look
  around; edit the GLSL, not the graph).
- `export_all.ps1`: rebuilds the graphs, exports them and copies the maps
  into `assets/textures/gear/<finish>/` with the names above.
- `texcheck.ps1`: checks the exported maps (value ranges, tiling seams,
  normal orientation) and writes a shaded preview sheet.
- `mm_fix/`: the startup crash fix for command-line export (see below).

## Re-exporting

Needs Python 3 and Material Maker 1.8 with the crash fix installed.

```
pwsh -File tools\materials\export_all.ps1
pwsh -File tools\materials\export_all.ps1 -Only armor_plate,rubber -Size 1024
pwsh -File tools\materials\export_all.ps1 -MaterialMaker D:\apps\material_maker\material_maker.exe
pwsh -File tools\materials\texcheck.ps1
```

The Material Maker path defaults to
`C:\Users\caleb\AresAssets\tools\material_maker\material_maker.exe`
(`$MaterialMaker` at the top of `export_all.ps1`). Material Maker exports
with its "Godot/Godot 4 Standard" target into a scratch folder in `%TEMP%`;
the script then copies `<graph>_albedo/_normal/_orm.png` into the finish
folder. The `.tres` it also writes is not used.

If a finish's mean albedo, roughness or metalness changes, update its entry
in `GearShapes.FINISHES` (the means are divided out so a finish keeps the
look its flat colour had on average). `texcheck.ps1` prints them.

## Startup crash fix (upstream issue #1506)

Material Maker 1.8's `--export-material` crashes with an access violation
(exit code -1073741819) right after "Output dir:": its renderer creates its
RenderingDevice on a worker thread and the export starts using it before it
exists (RodZill4/material-maker#1506). `mm_fix/mm_wait_device.gd`, registered
as an extra autoload through an `override.cfg` next to `material_maker.exe`,
waits for the device before the export starts. Setup is in
[`mm_fix/README.md`](mm_fix/README.md).

## Measured means

Means over every pixel of the 1024 x 1024 maps as committed, in the encoded
0..1 values (albedo in sRGB). Albedo luma uses Rec. 709 weights; the maps are
grey, so it equals each channel (except rustpaint, whose rust is brown).

| Finish    | Albedo (luma) | AO (ORM R) | Roughness (ORM G) | Metalness (ORM B) |
|-----------|---------------|------------|-------------------|-------------------|
| `plate`   | 0.5246        | 0.9942     | 0.5363            | 0.1390            |
| `fabric`  | 0.5084        | 0.9554     | 0.8938            | 0.0000            |
| `webbing` | 0.5071        | 0.9824     | 0.8428            | 0.0000            |
| `rubber`  | 0.4681        | 0.9679     | 0.8972            | 0.0000            |
| `gunmetal`| 0.5443        | 0.9980     | 0.4205            | 0.8482            |
| `polymer` | 0.4887        | 0.9316     | 0.7654            | 0.0000            |
| `carpaint`| 0.573         | 1.000      | 0.266             | 0.357             |
| `rustpaint`| 0.490        | 0.993      | 0.660             | 0.106             |

`GearShapes.FINISHES` takes the albedo mean in linear light instead (the
shader multiplies there): plate 0.2385, fabric 0.2222, webbing 0.2209,
rubber 0.1858, gunmetal 0.2575, polymer 0.2038, carpaint 0.2881, rustpaint
0.2081 (luma of the linear channel means R 0.2107, G 0.2076, B 0.2059)
(`texcheck.ps1` prints it as "albedo linear mean", and per channel for a
coloured finish, with the rust share: 8.2% for rustpaint). For rustpaint the
game divides by the paint-only means instead (pixels with ORM metal <= 0.15), so
the paint keeps its shade and the rust only darkens: albedo linear luma 0.2237
(R 0.2247, G 0.2235, B 0.2226), roughness 0.6425, metalness 0.0985
(`texcheck.ps1` prints them as "paint only").
After re-exporting the plate (or any finish with chips), run
`python tools/materials/make_mask.py assets/textures/gear/plate` to remake
its `Mask.png`, the worn-through areas where the game lays bare metal over
the paint.
