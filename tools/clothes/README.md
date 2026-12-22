# Clothes

Makes the modelled outfits (`core/visual/clothes.gd`): a jacket, cargo
trousers and combat boots ("Field kit") cut and sewn on the game's own
bodies by Python in Blender, run headless. The Python here is the source;
nobody needs Blender open, and nothing comes from outside.

1. `dump.gd` writes each build's body as the game draws it at rest (points,
   weights, bones) into a folder outside the project. Needs a display or xvfb.
2. `make.py` makes the clothes (`bpy` 5.x from pip, with `numpy`).
3. `bake.gd` turns them into `assets/characters/clothes/*.res`, with their
   coarser levels. Needs a display or xvfb.

```
godot --path . res://tools/clothes/dump.tscn -- <dir> m f
python3 tools/clothes/make.py <dir> m f          # about a minute and a half a build
godot --path . res://tools/clothes/bake.tscn -- <dir> m f
```

- `make.py`: the workshop. A garment starts as rounded shells round the body
  joined into one sheet and cut open, hangs as cloth on the body with its
  arms lowered until it has folds, then goes back to the rest pose. Pieces
  are sewn on (`patch`, `band`, `tube`, `stud`, `box`), weights are carried
  over from the body, how much light reaches each point is worked out
  (`shade`), and the closer fits are pressed in (`pulled_in`).
- `field.py`: the outfit itself, one function a garment. Sizes come from the
  body's own marks, so one pattern fits any build. A new outfit is a new file
  like it.

What a point is made of is its number in `make.py` (`PACK` to `LACE`), the
same numbers as in `character.gdshader` (`modelled_look`); keep them in step.

After making them again run `-- --groups clothes`,
`tools/armor_fit/clip_check.tscn -- --clothes Field`, and look:
`visual_check.tscn -- <dir> --clothes-only` (with `worn`, `move` or `eyes`).
