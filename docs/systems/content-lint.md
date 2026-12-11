# Content checks and the new-item starter

Rules for the content checker (`tests/content_lint_tests.gd`) and the
new-item starter (`tools/new_item/`). These are part of the rules in
`CLAUDE.md` that must not be broken: read this file before changing
anything it covers, and keep it up to date in the same PR.

## The content checker

Game data is copied onto objects by name: an item's `stats` onto the gun,
blade, rig, chip, artifact or visor that `Loadout.equip` builds
(`Loadout._apply_stats`), a vehicle's onto the `Vehicle` (`Vehicle.setup`),
a mounted gun's onto the gunner's `Gun`. A misspelt key was only a
`push_warning` the first time someone equipped the item, and its value was
lost. The `content_lint` group checks every piece of data at once, in the
offline tier, in a fraction of a second:

- Every stat of every item in `ItemDB` names a property of what its tag sets
  up (`TARGETS`, in order: vehicle and airship, mounted, firearm, melee,
  flight rig, ability, artifact, helmet), or is a key read by name
  somewhere else (`READ_ELSEWHERE`, by tag, with who reads it: "weight"
  for every item, an armor frame's "armor", a pack's "capacity", an
  attachment's "mult" and "zoom", and so on). A failure names the item, the
  key and the property it most likely meant.
- A value is the type of its property (a whole number for a float is
  fine), a gun's "recoil_pattern" is one of `Gun.PATTERNS`, and an
  attachment's "mult" scales only stats a gun has.
- Every vehicle's seats hold only seat keys (`SEAT_KEYS`), a seat's "gun"
  is an item tagged "mounted", and its "race" profile sets only vehicle
  properties.
- Every world (the dev ones too): its starter kit, convoy and airship name
  real items of the right kind; `roll_loot` for the core's sources and every
  "loot_source" its own scripts give a marker, and `raider_kit`, over 40
  seeds, give only real items; its contracts and the core's are rows the
  board reads (`CONTRACT_KEYS`) counting a stat something counts (the
  result's, or one `Raid._count` adds to a life's tally); and the bots
  `equip_bot` builds, for each faction its scripts name, carry only metas
  the game reads (`get_meta` or `has_meta` somewhere in `core/` or
  `worlds/`) and a look from `Look.SKINS`.

The checks are fed bad data on purpose first, so a pass means something.

### Rules

- A new stat key read by name, not as a property, goes in `READ_ELSEWHERE`
  under the tag that brings it, with a comment naming its reader. Never
  widen the "" list to make a failure go away: that is the typo it caught.
- A new class that item stats are copied onto is a new row in `TARGETS`
  (and `_probes`).
- A new seat key, contract key or contract kind goes in its list beside the
  code that reads it.
- A world's data stays checkable: loot sources as string literals in
  `"loot_source", "<source>"` metas, factions in `"faction", "<name>"`.

## The new-item starter

```
godot --headless --path . res://tools/new_item/new_item.tscn -- --weapon --id rifle_ember --name "Ember Rifle" [--like rifle_carbine]
godot --headless --path . res://tools/new_item/new_item.tscn -- --vehicle --id bike_ember --name "Ember Bike" [--like bike_scrapper]
```

A new gun, blade or vehicle starts as a copy of one that works:

- `core/items/item_db.gd` gets its `register` call above the line that
  marks where new weapons (or vehicles) go, with the `--like` item's tags,
  rarity, value and every stat written out as plain literals, wrapped like
  the rest of the file. A copy never takes "starter" or "vendor": free kit
  and the shop are choices made by hand.
- A weapon goes on the Test Range's "new" rack (`RACKS` in
  `worlds/range/world.gd`, a cache on the stage); a vehicle needs nothing,
  since the range parks one of every vehicle in its own bay.
- `tests/<id>_tests.gd`, found by the runner by itself: the content
  checker's rules for the item, and on the range a weapon equips, is drawn
  and hurts a dummy, and a vehicle is parked in its bay, takes a rider and
  drives.

It refuses an id that exists, a `--like` of the wrong kind (a heavy or a
mounted gun is not a weapon you carry) and never overwrites; `--dry` lists
what it would write and `--root` writes elsewhere (`tests/new_item_tests.gd`
works on copies under `user://`). It prints what is left by hand: the stats
and description, "vendor" or "starter", a model through `Look` if it needs
its own, its DESIGN.md line, and a check for what it does differently. A
gun also needs a voice of its own: the copy shares its original's
"shot_sound", and `weapon_sound` fails until it has one in `Sfx.GUN_VOICES`
that no other gun uses (a fight is read by ear). Take a weapon off the
"new" rack once it has a place in the game.

### Rules

- Keep the two marker lines in `ItemDB._ready` and the range's `"new": [`
  rack; the starter stops with a message if one is gone.
- A world's own item still goes in its `register_items`, by hand: the
  starter writes only to the core `ItemDB`.
- Every picture packed in a `.glb` must decode in the Godot the game
  targets (`tests/model_textures_tests.gd`): the import only logs one it
  cannot read and loads the model without it. Godot 4.7's JPEG reader
  refuses a picture carrying a colour profile (an APP2 segment, which
  Blender can write); strip the profile, not the picture, before adding
  the model.
