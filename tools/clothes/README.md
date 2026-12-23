# Clothes

Makes the modelled outfits (`core/visual/clothes.gd`): Field kit, Hoodie,
Street, Rigger, Homesteader, Trooper, Suit, Punk, Scout, Sellsword, Envoy, Drifter, Void suit,
Warlord and Mystic, cut and sewn on the game's own bodies by
Python in Blender, run headless. The Python here is the source;
nobody needs Blender open, and nothing comes from outside.

1. `dump.gd` writes each build's body as the game draws it at rest (points,
   weights, bones) into a folder outside the project. Needs a display or xvfb.
2. `make.py` makes the clothes (`bpy` 5.x from pip, with `numpy`).
3. `bake.gd` turns them into `assets/characters/clothes/*.res`, with their
   coarser levels. Needs a display or xvfb.

```
godot --path . res://tools/clothes/dump.tscn -- <dir> m f
python3 tools/clothes/make.py <dir> --outfit Casual_Hoodie m rm   # about a minute a build; Field without --outfit
godot --path . res://tools/clothes/bake.tscn -- <dir> --outfit Casual_Hoodie m rm
```

An outfit is named as in `Human.OUTFITS`, and `Clothes.MODELLED` lists the
builds it is made for.

- `make.py`: the workshop. A garment starts as rounded shells round the body
  joined into one sheet and cut open, hangs as cloth on the body with its
  arms lowered until it has folds, then goes back to the rest pose. Pieces
  are sewn on (`patch`, `band`, `tube`, `stud`, `box`), weights are carried
  over from the body, how much light reaches each point is worked out
  (`shade`), and the closer fits are pressed in (`pulled_in`).
- `field.py`: the field kit, one function a garment, and what every outfit
  is cut from: `leg_shell`, `top_shell`, `boots` and `fitted`. Sizes come from
  the body's own marks, so one pattern fits any build.
- `starter.py`: the free starter outfits, and the smaller pieces they share
  (hem bands, cuffs, zips, tape, a hood, collars, trainers). A new outfit is a
  function like these, named in `OUTFITS`.
- `bought.py`: the outfits players buy (Trooper, Suit, Punk), and an opening
  over a shirt (`opening`), lapels, webbing, leg straps and rips. What is sewn
  onto their cloth goes inside it under an armor frame (`sink`).
- `bought_more.py`: Scout, Sellsword and Envoy, and a strap slung across the
  trunk (`slung`), a neckerchief, shoulder plates and cords.
- `bought_last.py`: Drifter, Void suit, Warlord and Mystic, cloth smoothed
  under what goes round it (`evened`), bands closed on themselves (`hoop`),
  hoses, a helmet's ring, pauldrons, greaves and lit marks (`glyphs`).

What a point is made of is its number in `make.py` (`PACK` to `UPPER2`), the
same numbers as in `character.gdshader` (`modelled_look`); keep them in step.

After making them again run `-- --groups clothes`,
`tools/armor_fit/clip_check.tscn -- --clothes Field`, and look:
`visual_check.tscn -- <dir> --clothes-only [--outfit <id>]` (with `worn`,
`move` or `eyes`).
