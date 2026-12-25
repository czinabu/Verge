# Stains, room reflections and the ground's fine detail

Rules for `SurfaceDetail` (`core/visual/surface_detail.gd`) and for how open
ground reads its scans. All of it is view only: nothing collides, a headless
server builds none, and it changes no gameplay layout (each map uses its own
RNG for it). Read this before adding a stain or a room's reflections, and
keep it up to date in the same PR.

## The place layer

- `SurfaceDetail.mark(root)` puts a place's own surfaces and lamps on render
  layer 19 (`PLACE_LAYER`), beside the layers they had. Stains and captures
  touch only that layer, so oil is never painted on a boot and nobody who
  stood in a room haunts its reflections. It skips bodies and viewports.
  Call it last, once a place is dressed and its pieces are merged.
- A capture's `cull_mask` filters lamps too: an unmarked lamp leaves it
  black. The sun is never marked, since a capture draws no shadows and the
  sun would shine through the roof.

## Stains

- `stain(parent, kind, at, normal, size, turn, strength)` lays a `Decal`.
  Kinds are data (`STAINS`); their pictures come from
  `tools/stains/make_stains.py` (its own seeds, so it always makes the same
  ones) into `assets/textures/stains`. A new kind is a new picture and a row.
- A decal costs no draw call but does cost pixels, and the renderer takes
  512 lamps, decals and captures in view together. Keep a world under about
  200 stains. Each fades out at 14 times its longer side (`STAIN_FADE`).
- Put them where light falls: a dark stain on a wall in shade is not seen.
- Where they are: Ashfront's Works street, buildings and gate yards
  (`_dress_stains`), Frostline's huts, Drum Hall and galleries
  (`_dress_used`), the base's garage (`_stain_garage`). Tracks on open
  ground are still the maps' own (`Terrain` and the drag roads).

## Room reflections

- `reflect_room(parent, at, size, strength, from)` gives a closed room one
  `ReflectionProbe`, captured once and never again. Without it, metal
  indoors reflects the sky through the roof, or black.
- Never `interior`: it drops the ambient light from the capture and the room
  comes out black.
- The atlas (`project.godot`, `reflections/reflection_atlas`) holds 24 at
  64 pixels, about 20 MB of graphics memory taken whole at the first
  capture, however many there are (24 at 128 pixels are 80 MB, Godot's own
  setting 480 MB). 64 is enough: only a mirror would show the difference.
  The base has 9 at most, Frostline 13. More than 24 in one place throw
  each other out: raise the count if a world needs it.
- Godot 4.7 never frees 7 textures of a 3D world that held a capture and
  says so when it closes ("7 RIDs of type Texture were leaked"); a project
  with nothing but one `ReflectionProbe` does it too. Every place the player
  goes shares the one root world, so it happens once a session. Do not put
  captures in a `SubViewport` with a world of its own that comes and goes:
  each one would leave its own 7.
- They show on polished metal and glass and hardly at all on rough walls, so
  a room of matt panels gains little.

## The ground's scans

- Every scan a planet type names has `Color`, `NormalGL` and `Roughness`.
  In `planet_ground.gdshader` the roughness map moves the layer's own
  roughness round its average (`gloss_detail`), as the colour map does.
- `unrepeat` takes a scan a second time, turned and resized, in blots some
  ten metres wide, so its tile makes no pattern. A scan with a grain (wind
  ripples) needs a small `unrepeat_turn` in its planet type (0.25 to 0.3),
  or its ripples fan out where the two meet.
- `mottle` lets brightness and gloss wander over tens and hundreds of metres.

## Settings and checks

- "Fine surface detail" (off on Low and Lowest) switches the stains and all
  three ground steps; "bounce light" (High only) switches the reflections
  (`SurfaceDetail.fit`, from `GameSettings.apply_graphics`).
- Pictures, each view with it off and on in one run: `visual_check.tscn --
  <dir> --surface-detail-only --place base|frostline|ashfront [--views a,b]`.
  Headless runs do not compile shaders, so render after a shader change.
- Checks: `tests/surface_detail_tests.gd`.
