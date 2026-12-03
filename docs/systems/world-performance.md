# Every world's performance budget

Rules every world must meet, from Ashfront on: what it may cost a frame,
how to measure it, and the habits that keep a world cheap. These are part
of the rules in `CLAUDE.md` that must not be broken: read this file before
building or changing a world (its map, props, dressing, sky, weather,
roster or effects), and keep it up to date in the same PR. When a
measurement teaches something new, add it to "What we have measured" at
the bottom, with the numbers.

The rules for what a single system costs live with that system: bodies and
posing in `CLAUDE.md` ("Big battles must stay affordable"), the view's
upkeep in `view-budget.md`, the simulation's tick in `sim-cost.md`, sound
in `audio.md`. This file is the world's side: everything a world adds to
the frame, and the bar it has to clear before it ships.

## The budget (proposed, Caleb's call to change)

Measured on Caleb's PC (RTX 5070, Ryzen 7 5700G, 32 GB) with the shipped
render thread (`--render-thread separate` until it is the default), in
first person, at the world's own enemy budget (`WorldDef.bot_count`), on
the world's own map. The Ashfront column is the build with every open
frame-rate PR merged (December 2026):

| what | budget | Ashfront today (24 bots) |
|---|---|---|
| median frame | 11 ms or less (90 fps) | 11.0 ms |
| 1% worst frame | 25 ms or less | 20.7 ms |
| frames over 50 ms in 30 s | 3 or fewer (none after load) | 3 |
| draw calls | 4,000 or fewer | 3,272 |
| render CPU | 7 ms or less | 6.4 ms |
| third person | within 15% of first person's fps | 76.6 against 87.6 fps |
| errors logged while measuring | none | none |
| `RenderingServer synchronizations` warnings | none | none |

The game is CPU-bound, not GPU-bound: the GPU spends about 3 ms a frame
on every world measured so far, while the main thread and the renderer's
CPU side spend the rest. So the numbers that matter are draw calls, render
CPU and script time, not triangles or shader cost. A world that adds
something heavy on the GPU (volumetrics, many lights, big particles) should
still check render GPU stays under about 5 ms.

A world that sets more enemies than Ashfront's 24 must meet the budget at
its own count. Twice the bots costs much more than twice the time (60
bots: 55.8 fps; 120: 25.6 fps), so raising a world's `bot_count` is a
performance decision, not only a design one.

## Measuring a world

On a real GPU, windowed (a headless run has no renderer to measure), with
the PC to itself (no other Godot running):

```
godot --render-thread separate --path . res://tests/frame_bench.tscn -- --world <id> --mode solo --look --seed 7 --seconds 30 --bots <bot_count> --save <id>.json
godot --render-thread separate --path . res://tests/frame_bench.tscn -- --world <id> --mode solo --look --seed 7 --seconds 30 --bots <bot_count> --view third
godot --render-thread separate --path . res://tests/frame_bench.tscn -- --world <id> --mode solo --look --seed 7 --bots <bot_count> --probe
godot --render-thread separate --path . -s res://tools/profile/profile.gd -- --out <dir> --window --visual -- --world <id> --look --seed 7 --bots <bot_count>
```

- The first gives the table above; the second the third-person check.
- `--probe` lists what the draw calls go to: the body shadow casters, and
  what the frame drops to with far copies' shadows off, bodies' shadows
  off, bots hidden, sun shadows off, the map hidden, and each of the map's
  top-level nodes left out ("without Dressing (2431)"). Run it on every new
  world and every big map change.
- The profiler gives the top script functions by own time and with what
  they call, and with `--visual` the renderer's passes in CPU and GPU ms.
- To compare a change, alternate the runs (before, after, before, after)
  rather than running one side twice in a row: the first run after an
  import or a long idle is often slow, and single runs differ by 5 to 10%.
  Take the better of each pair and trust a difference only when both
  pairs agree.
- `--probe-process` (what the frame drops to with each kind of node turned
  off) needs `--probe-frames 600` or more; at 120 frames its numbers are
  noise. Read its "frame" column, not "process", which is the slowest of
  each second and swings by tens of ms on one hitch.
- `tools/perf_gate` runs the benches on two builds side by side (nightly,
  and on a PR labelled `perf`); label any PR that touches a world's map,
  dressing, sky, weather or roster `perf`.

## Rules for every world

### Draw calls

- **Many copies of one prop are one draw.** Scatter (rocks, debris, crates,
  plants, wrecks) goes through `Look.prop_field`, never one `Look.prop` a
  copy. A world's dressing is its biggest draw cost after shadows:
  Ashfront's Dressing node (2,431 nodes) is about 2,700 of its draws.
- **Still pieces are merged.** Anything built of several still boxes (a
  bunker, a landmark, a wreck) is merged one mesh per material
  (`Look.merge_pieces`); only a piece that moves on its own stays a node
  of its own.
- **Small things fade with distance.** Map props get their draw distance
  from their size (`Look._limit_draw_distance`); a new kind of prop that
  bypasses `Look` must set its own `visibility_range_end`.
- **Open ground is tiles.** Terrain is drawn in `Terrain.tile_cells` tiles
  so only the ones in view and shadow range draw.
- **Check it.** A new world's `--probe` "without <node>" rows show what
  each part of its map costs. No single top-level node of the map should
  cost more than about 1,500 draws without a reason written in the world's
  file.

### Shadows

- **Sun shadows are the biggest single cost.** On Ashfront they are about
  3,500 of 6,100 draws at 120 bots (the frame drops to 2,644 with them
  off). Every caster counts in every shadow split.
- **Only what reads as a shadow casts one.** Small props, scatter, debris,
  decals, particles, weapons, helmets and plates cast none
  (`cast_shadow = OFF`). Large landmarks, buildings, cliffs and bodies do.
- **One shadow per body.** A body's sun shadow is one shadow-only copy of
  its showing parts (`ActorSkin._update_shadow_body`), plus one for a
  chassis's hung pieces (`Look.hung_shadow`). Never a draw per part: per
  part, Ashfront's 87 near bodies cast 623 shadow surfaces; as one copy
  each, 172.
- **A world's own enemy kinds** (wildlife, walkers, wrecks that move) must
  come through the same shadow body. A new body built outside `ActorSkin`
  must cast one merged shadow, and `tests/hung_shadow_tests.gd` style
  checks should cover it.

### Bodies and enemies

- **Far bodies are baked copies.** A body past 60 m is drawn as one baked
  copy (`FarBodies`, `PoseBaker`). A world's enemy kinds must be able to go
  far (`ActorSkin.can_go_far`); anything a body shows must be in the copy or
  keep the body real. A world whose enemies can never go far pays the full
  posing cost for every one of them.
- **Searches for who is near ask `ActorIndex.near`**, never a scan of the
  "actors" group. On 120 bots the old scan was 3.6 ms a frame; through the
  index, 2.2 ms.
- **Paths are budgeted.** A world's own AI asks for a path only when its
  goal moved or its path ran out, and shares `PATHS_PER_TICK`. Never set
  `NavigationAgent3D.target_position` on a timer.
- **A standing body skips its physics move** (`Actor.rest_skip`,
  `sim-cost.md`). A world feature that moves bodies from outside (a moving
  floor, a push, a current) must break the rest the way that file says.
- **Thinning.** A world's own per-tick systems (wildlife herds, storms,
  convoys, events) that touch every actor must thin far ones the way
  `Actor.thin` does, or run as a `ViewBudget` job if they are view only.

### Nothing on the main thread waits for the renderer

With the renderer on its own thread, any call that reads something back
from the `RenderingServer` makes the main thread wait for the render
thread to catch up, every time. Godot prints "Call to X causing
RenderingServer synchronizations on every frame" for each one. Before the
pose baker stopped reading back, the render thread made Ashfront slower
(9.5 fps against 16); after, faster (22 against 17 at 120 bots), and at 24
bots it doubles the frame rate (87.6 against 42.8 fps).

- **Never read back from the renderer while playing:** no
  `skeleton_bone_get_transform`, `mesh_get_surface` or
  `Mesh.surface_get_arrays` on a renderer mesh, `viewport_get_texture` +
  `get_image`, `texture_2d_get`, `shader_get_parameter_default`,
  `get_shader_parameter_list`, or `viewport_get_measured_render_time_*`
  in anything that runs during play. Keep a copy of what you need on the
  script side (as `MeshArrays` does for mesh arrays, read once and handed
  out again), or compute it from the skeleton (`PoseBaker`).
- **Load time is fine.** Reading back once while a world loads, or once
  per new look, is allowed; a bench run's log still shows it, so do it
  before the bench starts measuring.
- **The check:** a frame bench run with `--render-thread separate` must log
  no "RenderingServer synchronizations" warnings while measuring. Treat
  one as a bug, like an error.

### No errors, no spam

- A running world logs no errors or warnings (`CLAUDE.md`, conventions);
  the frame bench's "errors and warnings logged here while measured" line
  must say "none". `tests/error_spam_tests.gd` and
  `tests/screen_sweep_tests.gd` must cover every new world.

### Effects, weather and sky

- **Particles:** prefer `GPUParticles3D`; `CPUParticles3D` cost the main
  thread. A world's weather (storms, ash, spores, snow) is one emitter
  following the camera, not many placed over the map.
- **Fog and volumetrics** are a GPU cost (Ashfront's volumetric fog is
  about 0.4 ms GPU). A world may add its own, but checks render GPU stays
  under the budget.
- **View-only upkeep** (a sky that moves, distant battles, giants, signs,
  scoreboards) runs as a `ViewBudget` job with a distance step, not in a
  plain `_process` every frame.

## Before a world ships

The world's file in `docs/systems/` gets a "Performance" section with:

1. The frame bench table at its `bot_count`, first and third person, with
   the render thread, from Caleb's PC (or noted as from another machine).
2. Its `--probe` block: draw calls, body shadow casters, and its map's
   top-level nodes.
3. The top five script functions by own time from the profiler, and any of
   its own systems in the top 25.
4. Confirmation of no errors and no "RenderingServer synchronizations"
   warnings while measuring.

A world over budget does not ship until it is fixed or Caleb accepts the
cost in its file.

## What we have measured

The optimise-frame-rate work (December 2026), on Caleb's PC, Ashfront, solo,
first person, `--look --seed 7`. Keep adding to this list.

- **Where a 24-bot frame goes** (render thread, 87.6 fps): script about
  9 ms of a 24 ms profiled frame before the bench fix; render CPU 6.4 ms,
  led by the depth pre-pass (1.6 ms) and opaque pass (1.4 ms); GPU 2.8 ms.
  7 of the 24 bots are within 70 m at a time.
- **Where a 120-bot frame goes:** `Actor._physics_process` about 10.5 ms
  with what it calls (`move_and_slide` about 50 µs a body a tick, the
  biggest single cost), `ActorSkin._process` 5.6 ms, `BotBrain` 5.6 ms,
  the weapon arm's skeleton hook 3.8 ms, render CPU 9 ms.
- **Readbacks:** the render thread at first cost 7,000+ waits a 20 s run
  (5,000 skeleton reads and 2,300 mesh reads from `PoseBaker.merge`);
  reading from the skeleton and keeping mesh arrays brought it to none
  outside the frame bench's own timing calls (fixed in the frame bench's
  own PR).
- **Shadows:** one shadow per body and one per chassis's hung pieces took
  body shadow casters from 623 surfaces to 172 and the frame from 7,224 to
  6,101 draws.
- **Bot search:** `ActorIndex` cut the bots' target search from 3.6 to
  2.2 ms a frame at 120 bots.
- **Resting bodies:** skipping the physics move for standing bodies cut
  `move_and_slide` calls from 77 to 47 a frame at 120 bots.
- **Off-thread posing:** baking far copies off the main thread cut the
  slowest process time a second from about 65 to 55 ms at 120 bots.
- **Bot count:** 24 bots 87.6 fps, 60 bots 55.8, 120 bots 25.6.
- **No single hidden cost at 24 bots:** the process probe over 600 frames
  (render thread, frame 10.15 ms) found no one kind of node worth more
  than about 1.7 ms of frame: actor.gd 1.7, doom.gd 1.5, actor_skin.gd
  1.2, the visor HUD 1.2 and the 21 parked vehicles 1.2 (all their
  scripts), battle.gd 1.1, engine sounds 0.8, 3D sound players 0.8. The
  rest of a 24-bot frame is many small costs, so a world's own systems
  each need to stay small too: anything per vehicle, per sound or per
  map object adds up. Most of the gap between process and script time
  in the earlier profile was the bench waiting on the renderer, since
  fixed.
- **Still to find:** the cost of the map's Dressing and of sun shadows on
  Ashfront, the two biggest draw costs left.
