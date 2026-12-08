# The Test Range

Rules for the Test Range (`worlds/range/`), a small flat world for
development only. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

## Use it for renders and tests

Loading Ashfront (or any real world) costs a long time, and in the cloud a
render can stall on it. When a check needs only a body, a gun, a rig, a
vehicle or a few enemies, start the range instead:

```gdscript
var raid := Raid.new()
add_child(raid)
raid.start(Worlds.get_world("range"), 42, ["rifle_carbine", "jetpack_mk1"])
```

It starts in about a second headless (`tests/range_tests.gd` holds it
under `START_BUDGET_MS`). Keep the real world where the check is about that
world (its map, its rules, its look).

Before-and-after renders, first and third person, from fixed spots:

```
godot --path . res://tests/visual_check.tscn -- <dir> --range-only --tag before   # on main
godot --path . res://tests/visual_check.tscn -- <dir> --range-only --tag after --against before   # on your branch
```

Each run saves `<dir>/range/<tag>/<view>.png` for `first`, `third` (the
player's own camera) and the rig's `front`, `side`, `back`, `high` and
`wide`; `--against` also saves `<dir>/range/before_vs_after.png`, the pairs
side by side. `--kit id,id,...` picks what the player wears and holds,
`--views a,b` the views. Another visual mode can stage the same shot with
`tests/visual/range.gd`'s `stage`, `rig_camera` and `shoot_views`
(`const RangeShots := preload("res://tests/visual/range.gd")`).

## What is there

All round the stage (`map.gd`'s `STAGE`), where players arrive facing north:

- Grid markings on the floor (view only): a line every 5 m, brighter every
  25 m, and every metre on the pad round the stage.
- Target dummies: a lane straight ahead at 10, 25, 50 and 80 m, and a line
  across at 8 m. They are guards ("spawn_guard") of the "dummy" faction:
  unarmed, rooted and blind, hurt only through `Combat.deal` like anyone,
  and standing again `guard_respawn_time` (4 s) after they fall, in plain
  view (marker meta "refill_clear" 0). The world's `pocket_wake` covers the
  whole map, so they are always up while anyone is there.
- Bots on demand, never by themselves (`bot_count` 0): a bot's faction
  picks its kind (`world.gd`'s `KINDS`), "gunners" with a rifle, "blades"
  with a blade. The pens far north-west and north-east are "spawn_bot"
  markers of each; a test calls `raid._add_bot(marker)` on one, and in a
  dev run the console's `bots 4 gunners` or `bots 4 blades` brings them to
  you. The two are different factions, so out together they fight each
  other too.
- Cover walls to the west, waist and head high (the waist-high ones
  vaulted, `docs/systems/bodies-and-animation.md` "Vaulting and mantling"),
  and a chest-high block (1.3 m, 3 m deep) south of them to mantle onto; a ledge (3 m) with a ramp
  and a rooftop (8 m) with its own ramp and a parapet to the east, for
  throws, drops and take-offs (`range_ledge`, `range_roof` markers on their
  tops).
- A roofed hall to the north-west, 24 by 24 m inside and 9 m to its roof,
  with its door toward the stage: hovering and flying under a roof
  (`range_hall` marker, an "indoors" room).
- Racks beside the stage: caches of every flight rig ("rigs"), guns, kit,
  and "new": every weapon `tools/new_item` made, in hand at once
  (docs/systems/content-lint.md).
- A vehicle row to the south-east: one bay per vehicle `ItemDB` knows
  ("vehicle:<id>"), refilled `vehicle_respawn_time` (20 s) after one leaves.
- The camera rig: "camera_rig" markers (meta "name" and "look") round the
  stage; `map.rig_spot(name)` gives where a camera stands and looks.

## Rules

- Dev only. `WorldDef.dev_only` keeps it out of every list `Worlds` gives
  (`all`, `raid_worlds`, `offered`, the portal's destinations, the plaza),
  in every build, the dev build too. Only `Worlds.get_world("range")`
  finds it. In the game the only way in is the phone's Console app (dev
  mode, `range`), from your own base solo; out in a world it refuses, since
  a life there ends only by its sign-out. No flat menu leads there.
- Nothing is at stake and nothing leaves (`gear_at_risk` off): what you
  find on the racks or the floor never comes home, and no depot stands
  there to bank it. Signing out takes 3 s.
- Quiet by default: no war, events, storms, shelling or army. A check that
  wants them starts them itself (the console, or the `Raid`'s own calls).
- Keep it cheap: no `Terrain`, no horizon or scatter, plain boxes `Look`
  dresses, one mesh for the grid. Anything added must not slow its start;
  `range_tests.gd` fails past `START_BUDGET_MS`.
- A new feature that needs a fixture (a target, a height, a room) may add
  it here; add a check for it to `tests/range_tests.gd` and a line above.
