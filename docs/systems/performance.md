# Performance: every world's frame budget

Rules for keeping every world, from now on, as fast as the work on
Ashfront left it (Caleb's call: "every world from here on out as well
optimized as possible"). They hold for every world, every new feature in
a world and every new kind of body. A world is not finished until it meets
the budget below, measured the way this file says. Where something here
names a technique, the system file that owns it has the details; this file
says when each one is required. Add what new measurements teach you here,
in the same PR.

## The budget

Measured on the reference PC (Caleb's: RTX 5070 12 GB, Ryzen 7 5700G,
32 GB), windowed, the shipped settings (High, the renderer on its own
thread, `--render-thread separate` from the editor's program), at the
world's own enemy budget (`WorldDef.enemy_cap`, or the project's), in both
first and third person:

| | target | where Ashfront stands (24 bots, Dec 2026) |
|---|---|---|
| median frame | 11 ms or less (90 fps) | 11.0 ms first person, 12.4 ms third |
| 1% worst frame | 25 ms or less | 20.7 ms, 22.9 ms |
| frames over 50 ms in 30 s | 5 or fewer | 3 |
| one game tick (`phys tick`, slowest of each second) | 9 ms or less | 8.5 ms |
| third person against first | within 15% of first person's fps | 76.6 against 87.6 fps |
| draw calls a frame | 3,500 or fewer | 3,270 |
| renderer CPU a frame | 7 ms or less | 6.4 ms |
| errors, warnings and renderer waits while playing | none | none |

At two and a half times the enemy budget (60 bots for Ashfront) a world
must still hold 50 fps (Ashfront: 55.8). The 120-bot run is a stress test:
track it (Ashfront: 25.6 fps), don't build to it. A server keeps the big
battle bench's 16.7 ms a tick (CLAUDE.md, "Big battles must stay
affordable"). These numbers are proposals until Caleb settles them; tighten
them as the game gets faster, never loosen them to let a world through.

## Measuring a world

See [Concourse verification, 16 December](../CONCOURSE_VERIFICATION.md)
for the populated tour, its missed targets and the separate walk test.
The timing tour relocates the actor. Use `--walk-plaza <folder>` with the
same plaza setup to check controller movement and sightlines separately.
Use `--probe-arrival` with 32 players to isolate visitor animation clips,
skeleton modifiers and gear mesh movement at the first two stops. Compare
each change with both adjacent normal samples. The costs overlap. Only
the regular tour measures performance against the frame budget.
Add `--reverse-arrival` to check for changes with stop order.
`--probe-gear` times idle equipment scripts in batches over all visitors
with no frame advance. Use it alone or after the arrival comparisons.
These are synchronous costs for a full batch, regardless of pose cadence.
They exclude deferred renderer work and cannot be subtracted from frame times.

Before the PR that makes a world playable merges, and again for any PR
that adds something drawn or simulated across the whole world (a weather,
a scenery army, a new prop kit):

1. `godot --render-thread separate --path . res://tests/frame_bench.tscn --
   --mode solo --world <id> --bots <enemy budget> --look --seed 7
   --seconds 30`, then the same with `--view third`, then `--bots` at
   two and a half times the budget. Windowed on the reference PC (with a
   heads-up to Caleb; frame-rate runs need the PC to themselves).
   Always pass `--bots` and `--render-thread separate`: without them the
   bench runs the 120-bot stress test on the editor's single render
   thread, which is far over the budget in every world (Ashfront at 120
   bots: about 4,900 draws and a 31 ms median) and says nothing about
   whether a world meets it.
   A safe zone has no enemies: its load is its people. `--world plaza
   --bots 0` measures the Concourse with the client's crowd of locals
   (`PlazaView`) and `--players <n>` stand-ins (32 by default, the plaza's
   cap), touring its districts.
2. `--probe` on the same run: what the draw calls go to (bodies, body
   shadow casters, far copies, sun shadows, and each big node of the map,
   "without <node>"). Anything over 500 draws gets a look.
3. `tools/profile/profile.gd -- --out <dir> --window --visual -- --world
   <id> --look --seed 7 --bots <budget>`: which script functions and
   renderer passes the frame goes to. Add `--spikes 0.03` when the slowest
   game tick is over budget: it lists what the slowest 3% of ticks spend
   more than the average tick, which the averages hide.
4. `battle_bench` and `server_bench` for the server side, as CLAUDE.md
   says.
5. Put the numbers in the PR, against the table above. Headless
   `--fixed-fps 60` runs with `--save` and `--against` compare two builds
   in the cloud, but only the reference PC says whether a world meets the
   budget.

A benchmark, the test suite and `visual_check` never touch the player's
data. `Boot` points `user://` at `test-runs/` inside the game's user folder
before anything reads or writes it, and the servers they start do the same,
so their profiles, accounts, backups, life logs and server logs land there.
Each run starts as a new player with dev mode off; a benchmark copies in the
player's `settings.json`, so graphics settings still apply. A new bench gets
this by its scene's name ending in `_bench.tscn`.

The bench reads the renderer's own times one frame in 15
(`frame_bench.RENDER_SAMPLE_EVERY`), because every read waits on the
render thread. A bench or tool that reads them every frame measures its own
waiting: reading them every frame once held a 93 fps game to 48.

## What every world must do

Drawing (the renderer's CPU and the draw calls):

- Map decoration is the biggest draw cost a world has (Ashfront's
  "Dressing", about 2,400 nodes, costs about 2,700 draws). Repeated props
  (rocks, crates, debris, posts, wreckage) are drawn together: many copies
  of one pack prop through `Look.prop_field`, hand-built repeats in a
  `MultiMeshInstance3D` per mesh and material, or merged one mesh per
  material per area (`Look.merge_pieces`). Never place hundreds of separate
  `MeshInstance3D`s.
- Things on show that never move (a shop's goods, a parked machine on
  display) are baked whole once dressed: the display meta "still" (how
  far it is drawn) makes `Look.bake_still` turn every mesh under it, however
  deep, into one mesh per material with no shadow ("still_shadow" for a
  machine big enough to need one). A gun's real model is thirty to eighty
  meshes; on a rack it is a handful.
- Small props fade out by their size (`Look._limit_draw_distance`). Open
  ground is drawn in tiles (`Terrain.tile_cells`).
- Sun shadows cost about as many draws as everything else together (about
  3,500 of Ashfront's 6,100 at 120 bots). Small props and decoration cast
  no shadow (`cast_shadow` off). Only the ground, buildings and big rocks
  cast. The sun's shadow distance comes from the world
  (`GameSettings.fit_sun` with the world's reach): keep it as short as the
  world's look allows.
- In the Concourse, each other player's jetpack casts one shadow for the
  rigid shell and both nozzle housings (`Look.combine_jetpack_shadow`).
  The mesh is shared per jetpack item. Keep fitted straps, moving parts and
  effects separate. Exclude the extra mesh from gear fitting. The
  `hung_shadow` tests check its vertices against the original pieces.
- The renderer draws pairs of the same mesh and the same material
  together, however many bodies show them, so a crowd in one kit costs
  about what one body does only while the bodies share their resources.
  A weapon worn put away is baked into one mesh per material
  (`Look.bake_worn`, called by `ActorSkin._stow`; a blade's folding
  surfaces and anything hidden, skinned or scripted stay apart), and the
  merged meshes are kept by what was merged, so every body wearing that
  model draws the same ones. A worn weapon and a rig are built afresh for
  every wearer from the item alone, so `Look.share_alike` gives each copy
  the first one's meshes and materials (`ActorSkin._stow`,
  `ActorSkin._wear_part`). Anything set on one body's node later (a storm
  accent, a cloak, a refitted boot shell) stays on that node. A new piece of
  gear built per wearer gets the same: share what is built from the item
  alone, and never change a shared mesh or material for one body
  (`tests/worn_share_tests.gd`). Read a crowd's draws in `--probe` as
  distinct mesh and material pairs, not as nodes.
- A body casts one shadow-only copy of its parts (`Look.shadow_body`),
  plus one for the still pieces a chassis hangs on its bones
  (`Look.hung_shadow`). A new enemy built from pieces gets the same:
  build it in the chassis builders (`ActorSkin._build_*`), so the pieces
  are folded, and keep a piece that moves on its own under a node that
  is left out. Its weapons, helmet and plates cast none.
- Far bodies are baked copies (`FarBodies`, `PoseBaker`). A new look must
  bake: test it with `tests/far_bodies_tests.gd`.
- A world's far, view-only spectacle (a scenery army, skyfire, giants)
  scales with `GameSettings.war_share` and costs no simulation.
- Firing effects (flashes, tracers, smoke, cases, sparks) never make a
  node a shot: they go through `ShotFx`, one `MultiMesh` a layer drawn in
  one call, with caps, ranges from the camera and a few shadowless flash
  lights (guns-and-feel.md, "Firing effects"). A new effect that fires
  often is a new layer or family there, not nodes and tweens.

Never waiting on the renderer (it stops the frame every time, see "Waiting
on the renderer" in `view-budget.md`):

- No `surface_get_arrays`, `SurfaceTool.append_from`, `get_image`,
  `ShaderMaterial.duplicate()` or `RenderingServer` getters while playing.
  Mesh arrays come from `MeshArrays.of`, and a mesh built in code hands its
  arrays over with `MeshArrays.keep`. A shader material is copied with
  `Look.copy_shader_material`. `view-budget.md` lists the calls that wait
  and the ones that never do.
- A frame bench run on the reference PC with the render thread must log no
  "causing RenderingServer synchronizations" warning while measuring.

Never one long frame on the way in: a world is built and dressed a step at
a time under the lane, its numbers worked out on other cores or before the
trip, its files loaded ahead. `smooth-trips.md` has how, the things that cost
a long frame without looking like it, and how to time a trip.

The game tick (it runs 60 times a second, whatever the frame rate):

- A world's enemies stay within its budget (`WorldDef.enemy_cap`), with
  encounter pockets that wake near players (`WorldDef.pocket_wake`) rather
  than a map full of live bots.
- Anything whose cost grows with the number of actors uses `ActorIndex.near`
  for "who is near", asks `Actor.ticks_now()` before driving an actor, and
  shares `PATHS_PER_TICK` for paths (CLAUDE.md, "Big battles").
- A standing body skips its physics move (`Actor.rest_skip`,
  `sim-cost.md`): don't put actors on moving platforms or give them
  velocity they don't need.
- World systems that tick (weather, events, heat) run on a timer of a
  fraction of a second, never every tick, unless they move something.

The view (each frame, on the main thread):

- Every per-frame check on a body or a world system skips when nothing
  changed: a dirty flag set by a signal (`ActorSkin._update_shadow_body`),
  or integers compared before strings are built (`ActorSkin._fit_worn`).
  No `hash([...])`, string formatting or `find_children` every frame.
- View-only upkeep that grows with the world (vehicles, watch, visor,
  markers) goes through `ViewBudget` by distance tier.
- Bodies are posed by distance and visibility (`ActorSkin.detail_step`,
  `offscreen_step`): never pose a new kind of body every frame
  regardless. The player's own body and first and third person are always
  the same; only the camera differs.

## Checks that run by themselves

- `tests/error_spam_tests.gd` and `tests/screen_sweep_tests.gd`: no errors
  while playing, in every world.
- `tests/hung_shadow_tests.gd`, `tests/pose_baker_tests.gd`,
  `tests/far_bodies_tests.gd`, `tests/render_sync_tests.gd`: the shadow
  copies, the bake and the material copy.
- The perf gate (`tools/perf_gate`, nightly and on a PR labelled `perf`):
  the benches on two builds side by side. Label a world's PR `perf`.
- A new world from `tools/new_world` gets a "Performance" section in its
  rules file to fill in with its measured numbers.

## What has been measured (keep adding)

- Dec 2026, Ashfront's 24 shared out anew (19 soldiers, a boss, 4
  raiders, and a warlord in place of three soldiers), headless on a 4-core
  cloud machine, `--bots 60 --enemy-cap 8 --look --warmup 200`, six seeds
  against main. Averaged over the seeds the median frame is the same (9.0
  ms both) and the slowest tick each second 6.2 against 7.4 ms. One seed
  says nothing here: the battle in view differs, and single seeds moved
  from 2.9 ms slower to 1.4 ms faster. Not measured on the reference PC.
- Dec 2026, Ashfront, reference PC. The separate render thread doubled the
  frame rate at 24 bots (42.8 to 87.6 fps). Reading mesh and bone data back
  from the renderer every pose had cost 30 ms hitches. Each exo suit,
  walker and android cast about 40 shadows before its pieces shared one
  copy (body shadow casters went from 623 to 172). At 120 bots the frame
  goes to the actors' movement (`move_and_slide`, about 40 µs a moving
  body a tick), the bots' thinking and posing the near bodies. Those are
  the next things to cut.
- Dec 2026, Ashfront at 24 bots, render thread, 600 frames with
  `--probe-process` (each kind of node switched off in turn): a 10.15 ms
  frame is many small costs, none over 1.7 ms. The biggest were the
  actors (1.7 ms for 26), the Doom's effects (1.5), the bodies' skins
  (1.2), the visor's display (1.2), 21 parked vehicles (1.2), the battle
  (1.1), engine sounds (0.8 for 21), 3D sound players (0.8 for 16), depots
  (0.7 for 9), sun shafts (0.7), the barrage (0.6) and the scoreboard
  (0.6). No single system is a hidden cost; the next gains come from
  many systems each doing less, through `ViewBudget`.
- Dec 2026, Ashfront at 24 bots, the Blender buildings' damage, lamps and
  slag puddles (PR #565). The first cut cost third person 0.9 ms a frame
  (render CPU +0.7 ms, about 120 draws), over the 11 ms median: every
  building's extra material surfaces, a mesh per puddle and per lamp
  fixture, and up to 4 real lights a building. Folding kinds drawn alike
  into one surface (`bkit.SAME_DRAW`), merging the puddles and fixtures
  into a mesh each and holding a building to 3 lights faded past 40 m
  brought it to +0.19 ms (TP 10.92 against main's 10.73 over 5 runs each,
  FP 10.38 against 9.74 over 2), every line passed. Lights without
  shadows are cheap; the surfaces and meshes they come with are not.
- Dec 2026, Frostline's baseline at its 8 enemies, reference PC, render
  thread, 30 s, before its visual overhaul (the plan: walls, ice, Blender
  buildings, the Engine's shell, sky, warm light, the floor). First person
  4.50 ms median (222 fps), 1% worst 11.3 ms, 0 over 50 ms, 2,178 draws,
  renderer CPU 2.51 ms; third person 4.25 ms, 1,674 draws. Sun shadows are
  about half the draws (2,177 with, 949 without); the map's Geometry about
  600 and its Dressing about 140. That leaves the overhaul roughly 300 draws
  of room under the 2,500 Frostline aims for. Drawing the river's ice plates
  and crack lines as one mesh a material (they were a box mesh each) cut 60
  draws in first person, about 150 in third, and 0.25 ms of renderer CPU.
  Two things over the budget, not from drawing: the slowest game tick is
  about 10.5 ms (budget 9), and at 20 enemies (two and a half times the cap)
  56 frames passed 50 ms, each where a body arrived (ticks up to 61 ms),
  though the median held 5.3 ms. Both are for the tick, not the look.
- Dec 2026, Frostline's walls (overhaul phase 2), reference PC, 8 enemies,
  30 s. Cladding the wall slabs in scanned cliff faces (two a slab, a rim
  row and six icefalls, `PlanetProps.field`) left the frame flat: first
  person 4.58 ms against main's 4.54, third 4.46 against 4.75, draws 2,075
  against 2,134 (the slabs' own meshes and shadows hidden; the faces, 48
  batches, cost about 105 draws with their shadows), GPU +0.2 ms and
  +138k primitives. A scan stretched one way to fit a box smeared into a
  smooth sheet: scale scans evenly and stack them instead.
- Dec 2026, Frostline's icefalls as Blender curtains (three variants,
  about 3,000 triangles each, one MultiMesh a variant, worn in the
  GlacialIce surface), reference PC, 8 enemies, 30 s, two back-to-back
  sets against the build before: no measurable cost. First person 4.91 ms
  against 5.34, third 5.79 against 5.56; the second set alone tied (4.82
  against 4.84, 5.45 against 5.46). GPU identical, about 10k fewer
  primitives, third person +7 draws. The same build's own spread on this
  bench is about 1.2 ms of median and about 100 draws from run to run:
  compare two builds back to back, alternating, never against an old log.
- Dec 2026, Frostline's walls rebuilt as a continuous cliff band (Blender
  pieces, 4,200 and 5,200 triangles, one MultiMesh a model and 120 m of
  valley, in place of the clad slabs and scans; Blender boulders for the
  cover rocks; FrostRock on the glacier's rock), reference PC, 8 enemies,
  30 s, two back-to-back sets against the build before. First person
  4.58 ms against 5.25, third 5.38 against 6.14; draws 1,677 against
  1,903 (first) and 1,842 against 2,080 (third), in every pair; GPU
  +0.36 ms and about +170k primitives, from the band's triangles. One frame
  over 50 ms in first person in each run (none before), inside the budget's
  five. The slowest game tick, 10 to 11 ms, is unchanged from before.
- Dec 2026, Frostline's frozen river and lake rebuilt (overhaul phase 3:
  one ice ribbon and one lake sheet in `Look.ice_sheet`, three Blender
  pressure ridge MultiMeshes, none casting shadows, in place of the plate
  boxes and discs), reference PC, 8 enemies (the bench ran 12), 30 s, two
  alternating sets against main. First person 4.60 and 4.59 ms against
  4.09 and 4.56, 1% worst 10.0 to 10.6 against 9.9 to 10.8, GPU the same
  (2.1 ms), draws 1,803 against 1,699, about +5k primitives. Third person
  (one valid pair; main's first run had the fight out of view, half the
  draws) 6.05 to 6.16 ms against 5.42, 1% worst about 1.4 ms worse, GPU
  the same, draws 1,863 against 1,966: the difference is on the CPU's
  side, inside this bench's run-to-run spread of about 1 ms. Everything
  inside Frostline's 10 ms median and 2,500 draws.
- Dec 2026, Frostline's shattered basalt (the outer ring's walls as broken
  columns with a crest over each rim, 4,200 to 7,200 triangles a piece, one
  MultiMesh a model and 120 m; fallen columns, stones, the landmark hut),
  reference PC, render thread, 1080p, 8 enemies (the bench ran 12), 30 s,
  alternating with main. First person, three pairs: 7.46 ms against 7.75,
  1% worst 18.0 to 20.4 against 14.9 to 19.8, draws 1,567 to 1,684 against
  1,594 to 1,639. Third, two pairs: 8.68 against 8.81, 1% worst 19.8 and
  20.4 against 16.3 and 17.9, draws 1,688 and 1,787 against 1,638 and 1,640.
  Asked for 20 enemies (24 ran), two pairs: 9.89 against 9.26, draws 1,749.
  Triangles up 23 to 30%, GPU at most 0.1 ms. The slowest game tick was over
  budget: 13.7 to 15.0 ms, against 6.3 to 13.9 on main. The profiler's
  `--spikes` put it on gunfire, not the map: `Vfx.muzzle_flash` costs about
  9 ms a shot on both builds (a new material, meshes and light each time),
  and the one slow profiled run had 49 shots against 15 or 16. Whether the
  new cover makes bots shoot more was not settled. Count the shots before
  blaming a map for a slow tick.
- Dec 2026, Frostline's other five huts and three strongpoint huts in the
  landmark's bunker (5,528 triangles each, before Godot's own LODs), cloud
  renderer, 320x180, the map with its bodies hidden, one still a view,
  against main: a hut's front 668 draws against 679, down the valley 943
  against 959, the Drift Post 317 against 323, from high up 723 against
  725, the river mouth 752 against 745. Triangles up 0.3 to 1.1%. Frame
  time was not measured.
- Dec 2026, the Concourse, cloud renderer (`--hub-only`, the map alone).
  Market Row's 28 displays were 1,007 meshes, 929 casting shadows: the
  plaza view drew 3,099 calls, Market Row 2,399, the skyline 2,851. Baked
  (`Look.bake_still`) they are 229 meshes and the views draw 1,309, 729 and
  1,064. About 500 of what is left in each is the check's own test body;
  the map's own shadows are about 430 in the plaza view. Headless
  (`--fixed-fps 60 --look`, a 4-core cloud Xeon) the crowd is the
  Concourse's real cost: 1.2 ms a frame with no locals, 11.4 ms with them,
  19.3 ms with 32 players too, against Ashfront's 8.9 ms at 24 bots on the
  same machine. Its 140-odd bodies' skins and moves (`actor_skin.gd`,
  `actor.gd`) are most of it: the next thing to cut there.
- Dec 2026, the Concourse's crowd, the same headless runs (two each, the
  32 stand-ins stepped as a client steps far players). Locals stepped by
  distance and frame (`PlazaLocals.thin_step`) and posed by half a body's
  distances (`DETAIL_RANGES`): the locals alone went from a 9.4 to 9.9 ms
  median frame to 7.5 (1% worst 19 to 20 ms down to 14.6, slowest tick
  6.1 to 4.3 ms); with 32 players from 14.7 to 16.0 ms to 12.0 to 13.4.
  What is left is near bodies' posing, the same per body as in any world.
- Dec 2026, the Concourse's district buildings modelled in Blender (the
  clan hall, quarters, four apartment blocks, arena gatehouse, transit
  hall, each built to look like what it is: the hall a citadel with
  towers and banners, the gatehouse fronting a stadium with masts and a
  screen, the transit hall a maglev terminal with a guideway and train,
  the apartments roof gardens; six to nine kit surfaces, no real
  lights), cloud renderer, `--hub-only`, the map alone, before and
  after: plaza 1,327 to 1,353 draws, Market Row 511 to 530, civic square
  173 to 183, residences 123 to 164, skyline 1,086 to 1,112, overview 609
  to 668; up close the clan hall 80 to 89, quarters 116 to 140, the
  apartment avenue 94 to 135, the arena gate 76 to 91, transit 60 to 69
  (the stadium view 180, the terminal from above 63).
  The most any view gained is 59, against Phase 2's +150. The boxes they
  stand in now cast the buildings' sun shadow as one shadow-only mesh
  (they cast none before), the stadium's drum and dome a few more. Frame
  times on the reference PC are still to measure.
- The Concourse's Market Row shopfronts and near towers modelled in
  Blender (Phase 2 again: six shops each under a block of studios, five
  model files, eight to nine kit surfaces each; the eight near towers,
  one file each, seven surfaces, their glass the megacity's shader; no
  real lights), cloud renderer, `--hub-only`, the map alone, before and
  after: plaza 1,353 to 1,370 draws, Market Row 530 to 590, civic square
  183 to 180, skyline 1,112 to 1,136, tower foot 211 to 214, the rim
  lookout 786 to 891, overview 668 to 773; the new views: the shopfronts
  from above 385 to 445, a shop's alley 221 to 264, the towers from a
  skybridge 28 to 38. The most any view gained is 105 (the lookout and
  the overview, where every tower and shop is in frame), against Phase
  2's +150. Frame times on the reference PC are still to measure.
- The Concourse's spire and flight club (Phase 2's last pieces: the spire
  a 285 m octagonal needle, one model file of six kit surfaces, about
  2,900 triangles; its three halo rings, their ribbons and the crest's
  three rings one draw each, turned and pulsed in `halo_ring.gdshader`
  with no script; the flight club one model file of seven surfaces, four
  boards and their labels, one new lamp over its roof), cloud renderer,
  `--hub-only`, the map alone, before and after: plaza 1,370 to 1,362
  draws, arrival 338 to 331, skyline 1,136 to 1,130, overview 773 to 796,
  the rim lookout 891 to 912, residences 160 to 183, quarters 138 to 162;
  the new views: looking up the spire 142 to 148, its foot 1,412 to
  1,424, its crown 32 to 41, the flight club 158 to 182, its roof 306 to
  326. The most any view gained is 24, against Phase 2's +150. On the
  reference PC (`frame_bench --world plaza --bots 0 --look --seed 7
  --seconds 30`, the crowd and 32 stand-ins), main then this change: first
  person median 17.98 to 17.79 ms, 1% worst 39.05 to 37.66 ms, 6 to 3
  frames over 50 ms, 3,064 to 3,058 draws, renderer CPU 5.99 to 6.14 ms;
  third person median 20.13 to 18.04 ms, 1% worst 41.54 to 39.34 ms, 7 to
  5 over 50 ms, 3,179 to 3,128 draws, renderer CPU 7.14 to 6.35 ms. No
  worse, but the Concourse with its crowd is still over the 11 ms median
  and 25 ms 1% targets, on main as here: the crowd's cost, Phase 0's open
  item.
- Dec 2026, the Concourse's 31 stand-ins standing about, reference PC,
  1920x1080, High, render thread, 32 players, seed 7, 30 s, two
  alternating rounds against main each time. First pass (resting
  bystanders stepped every fourth tick, `WorldDef.rest_thin`, and posed
  every third frame; headings compared as angles, `sim-cost.md`): first
  person median 14.33 to 13.25 ms, slowest tick 7.1 to 4.8 ms, third
  person 14.83 to 14.26 ms. Second pass (posed by distance,
  `ActorSkin.rest_pose_steps`: every 2nd frame within 6 m, 6th to 15 m,
  24th past; headless, the stand-ins' poses at the well fell from 3.4 to
  1.3 a frame): first person 65.5 to 76.6 fps, median 14.57 to 13.00 ms,
  1% worst 33.2 to 24.6 ms, 3.5 to 1.5 frames over 50 ms, slowest tick
  7.57 to 4.73 ms, the arrival stops 23.7 to 14.4 and 18.2 to 14.0 ms;
  third person 61.3 to 75.8 fps, 15.84 to 13.12 ms, 1% worst 32.8 to
  24.7 ms, tick 7.76 to 4.67 ms. Renderer CPU (about 5.2 ms) and GPU (1.7)
  unchanged; peak draws 5,330 to 4,910 (mean about 2,230). With one
  player both builds run about 9.2 to 9.7 ms, so the crowd still costs
  about 3.8 ms: inside the 1% worst, the tick and the hitch lines now,
  still 2 ms over the 11 ms median and over 3,500 peak draws. Headless
  timings on the cloud machine swing by 2 to 4 ms between identical runs:
  count calls in the profile there (`--spots 2` tours only the arrival
  well), and time on the reference PC.
- Dec 2026, the Concourse's crowd drawn together (`Look.bake_worn`,
  `Look.share_alike`). Each of the 31 stand-ins showed 131 shapes, 82 of
  them its three holstered weapons, and its jetpack and blade were built
  of meshes and materials of its own, so the renderer could not draw one
  body's pieces with another's. Baked and shared, a body shows 81 shapes
  and the crowd 454 distinct mesh and material pairs against 1,714.
  Cloud renderer (lavapipe), the crowd in view from 45 m: 2,776 to 1,713
  draws, 5,617 to 4,059 objects. Reference PC, 1920x1080, High, render
  thread, 32 players, seed 7, 30 s, two alternating rounds: peak draws
  per district 4,318 to 4,905 down to 2,878 to 3,371 (within the 3,500),
  mean 2,215 to 1,713; first person 77.4 and 78.1 to 85.3 and 80.9 fps,
  median 12.66 and 12.51 to 11.68 and 12.23 ms, 1% worst 25.0 and 25.1 to
  20.6 and 21.5 ms, renderer CPU 5.2 to 4.2 ms; third person 74.1 and
  71.6 against 72.6 and 66.8 fps, median 13.45 and 13.90 against 13.73
  and 14.69 ms, renderer CPU 5.3 and 5.5 to 4.6 and 4.65 (the head's two
  runs 6 fps apart: main-thread noise, the bake runs once a weapon). Still
  over the 11 ms median: what is left is the main thread's posing and
  stepping of the crowd.
- Dec 2026, the game tick, headless on a 4-core cloud Xeon (Ashfront at
  24 bots, `tools/profile/profile.gd --spikes 0.03`). The slowest 3% of
  ticks ran about 8 ms against a 3 ms average, and the one thing they spent
  far more on was bots' new paths (`is_navigation_finished`, where the
  agent searched): 2.8 ms in those ticks against 0.2 on average. Godot
  checks every polygon of the map for a path's two ends, so a path cost
  about 2 ms on Ashfront's 31,000 polygons, and two in a tick
  (`PATHS_PER_TICK`) up to 8 ms. Cutting the mesh into 48 m tiles and
  searching only the tiles round a path's ends (`NavTiles`, bots.md)
  brought a path to about 0.2 ms in a bench of the baked mesh alone (0.7
  in the game) and the paths' share of the slowest ticks to 0.35 to 0.5
  ms. The slowest tick each second (the bench's `physics tick`) went from
  9.3 to 10.1 ms to 6.7 to 7.8 ms in three paired runs, but the same pairs
  run again later swung 7.0 to 9.2 ms either way: on a shared cloud
  machine the rest of a slow tick is noise spread over every function,
  so only the reference PC says where a world's slowest tick now stands.
  Frostline at 20 bots: 8.6 to 8.8 ms to 7.3 to 7.8 ms, then 7.0 to 7.5
  against 6.7 to 7.3. The big battle bench's average tick is unchanged
  (13.6 against 13.6 ms, 12.4 against 12.5), with no navigation errors
  and as many stuck bots as main.
  On the reference PC (windowed, render thread, alternating runs) the
  slowest tick each second on Ashfront at 24 bots went from 10.2 and 8.6
  ms to 6.1 and 6.3 ms, now under the 9 ms budget; Frostline at 8 bots
  from 10.2 and 10.3 to 9.7 and 9.8 ms, still over; Frostline at 20 bots
  15.2 against 15.9 (one run each, noise). What is left in Ashfront's
  slowest ticks is bodies arriving: baking a far copy's LODs
  (`ImporterMesh.generate_lods`, about 2 ms), binding armor, building the
  legs and fitting worn gear, all in the tick the body arrives. Frostline's
  slowest tick still needs its own profile on the PC.
- Dec 2026, joint limits (`JointLimits`, `docs/systems/bodies-and-animation.md`),
  cloud runner, frame bench `--look --seed 7` (120 bots): timed inside the
  bench, the limits cost 0.38 ms a frame for 2.7 bodies (about 140 us
  each, nearly all of it laying arms and legs again), with the limits on
  only for bodies posed every frame within 12 m of the camera
  (`ActorSkin.joint_limit_range`); at 15 m it was 0.40 ms for 2.8. The
  whole frame bench against main moved inside its noise (main itself
  read 17.2 to 19.8 ms median across runs). Still to measure on the
  reference PC; if it shows, lower the range or lay a limb only every
  other frame. On the reference PC (Ashfront, 24 bots, third person, 3
  alternating runs each) the median went from 10.65 to 11.01 ms, the
  limits themselves 0.16 ms of it for 1.7 bodies; the range then came
  down to 8 m and a hand twisted past the wrist alone no longer lays its
  arm again. Measured again warm (base, limits off, head in turn): 10.87,
  10.64 and 10.92 ms median in third person, the limits 0.16 ms a frame
  for 1.7 bodies; with them off the build costs nothing over main.
- Dec 2026, the Concourse in pale stone (PR #679: one drawn floor, fluted
  walls, new lamps, trees, benches and fountain), reference PC, 32 players,
  High, `--seed 7`, two pairs a view, main always run just before the
  change: first person 12.35 and 12.20 ms median before, 12.25 and 12.88
  after; third 12.49 and 12.56 before, 13.26 and 12.76 after. Average
  draws fell 3 to 4% (first person 1,608 to 1,559), the graphics card's
  time stayed at 1.6 ms, and the slowest tick stayed under 4.8 ms. A
  fifth pair, first person with the change run first: 12.56 before, 12.18
  after. Slower in three of five pairs, 0.23 ms on average, less than its
  own repeats differ, so a cost is neither shown nor ruled out. Headless in the cloud (five
  runs each) it was no slower. Both builds miss the 11 ms median target:
  the crowd was already over it.
- Dec 2026, the Concourse's lighting pass (`plaza_lights.gd`), cloud
  machine, main then the change. Draws in the eight `--concourse-walk-only`
  views: 410, 612, 376, 329, 324, 340, 629, 796 and 409, 610, 375, 328, 321,
  337, 627, 794 (two new draws for glows and beams, paid for by the
  planters' shadows). Headless with the crowd and 32 players, two runs each:
  median 14.70 and 15.26 ms, then 13.98 and 15.20; 1% worst 30.06 and 29.31,
  then 34.63 and 30.89. Not timed on the reference PC, so the graphics card's
  share (eight more shadowless lights, more sums in the floor's shader) is
  unknown.
- Dec 2026, Ashfront's "buried front" art, reference PC, 24 bots, seed 7,
  median of 3 alternating runs each, first person, main then the art:
  median 10.86 and 10.92 ms, 1% worst 20.06 and 20.33 ms, 3 and 3 frames
  over 50 ms, slowest tick 6.98 and 6.92 ms, 3,189 and 3,191 draws,
  renderer CPU 5.72 and 5.65 ms, 3.78 and 4.07 million primitives. Each
  piece took a plainer one's place, merged a mesh an outpost.
  Third person the same way: median 11.60 and 11.29 ms (both over the
  11 ms target, the gap within the spread of runs), 1% worst 20.90 and
  20.83 ms, 4 and 4 frames over 50 ms, slowest tick 7.00 and 6.69 ms,
  3,102 and 3,036 draws, renderer CPU 5.72 and 5.43 ms.
- Dec 2026, Ashfront's lighting and effects on the way in (PR #682: gate
  floodlights, every lamp's glow and beam, blown ash in the ground's shader,
  ember streaks), reference PC, 24 bots, the PC's own saved settings (MSAA
  4x), three alternating 30 s runs a build. No clear cost: median first
  person 11.59 ms against main's 11.31, third 12.82 against 12.53, while runs
  of one build differed by 0.4 to 1.7 ms (the PC was in use for some). GPU 2.62
  against 2.67 ms and 2.89 against 2.81, draws level. Both builds miss the
  11 ms median. The graphics card has time to spare at this load and the
  processor does not: spend on light and shaders, not on nodes and draws.
- Dec 2026, Frostline's "Storm Break" sky, shade, lamp glow and ice streaks
  (PR #685), reference PC, `--bots 8`, seed 7, median of 3 alternating 30 s
  runs each, main then the change. First person: median 4.98 and 4.85 ms, 1%
  worst 13.05 and 12.24 ms, slowest tick 11.74 and 11.00 ms, 1,596 and 1,597
  draws, renderer CPU 2.77 and 2.65 ms, GPU 2.16 and 2.17 ms. Third person:
  median 5.33 and 5.52 ms, 1% worst 14.39 and 14.69 ms, slowest tick 11.24
  and 11.01 ms, 1,677 and 1,678 draws, renderer CPU 2.79 and 2.83 ms, GPU
  2.29 and 2.30 ms. At most 2 frames over 50 ms in any run. No measurable
  cost: every gap is within the spread of one build's runs (the PC was in
  use during two of main's runs and one of the change's). The slowest tick
  is over its 9 ms budget on both builds.
- Dec 2026, the limbs' helper bones (89 bones a person, 71 before), headless
  in the cloud, `--look --seed 7`, 121 bots on Ashfront, main and the change
  run at the same time in three pairs: median 27.77, 32.88 and 26.61 ms on
  main, 30.50, 28.47 and 25.32 with it; faster in two pairs of three, so no
  cost is shown. Four runs one after another before that (main, change,
  change, main) read 28.45, 36.37, 33.30 and 24.55 ms; the pairs did not
  repeat that gap. Placing the helper bones takes 8.9 us a posed body (4.7
  before). Not measured on the reference PC.
- Dec 2026, modelled player clothes (`Clothes`, "Field kit") against the same
  outfit drawn on the suit (`frame_bench --outfit Field`, `--drawn`),
  reference PC, third person, seed 7, 20 s runs, alternating, two runs each,
  modelled then drawn. Concourse, 32 players: median 15.97 and 15.86 ms
  against 15.39 and 17.65, GPU 2.04 and 2.13 ms against 2.01 and 2.16, 1,535
  and 1,641 draws against 1,644 and 1,665. Ashfront, 24 bots and 8 players
  close in front (`--stand-ins 8`): median 26.89 and 26.62 ms against 26.11
  and 25.16, GPU 3.05 and 3.11 against 3.13 and 3.08, 5,062 and 5,066 draws
  against 5,031 and 5,107, renderer CPU 8.93 and 8.94 against 8.89 and 8.82.
  No measurable graphics card cost. Ashfront's median was 1.1 ms slower with
  them, close to the 0.95 ms between its own two drawn runs, so a small
  processor cost is neither shown nor ruled out. Both scenes miss the 11 ms
  median with either kind of clothes. The PC was in use at the start of the
  first run.
- Dec 2026, the watch's layered card (`WatchModels`, two glass sheets, the
  carved map), cloud machine, Test Range, main then the change. Watch down:
  209 draws on both, headless frame 1.9 to 2.0 and 2.0 ms. Watch up on the
  weapons page: 369 and 310 draws (the old models over the card were many
  pieces each, the new ones are one picture), headless frame 2.7 to 2.8 and
  3.0 ms. On the map page 2.8 to 3.0 and 2.8 to 3.2 ms. Not timed on the
  reference PC.
- Dec 2026, armor that shows its hits (`PlateWear`), cloud machine, Test
  Range, one body close by. Draws, main then the change: Trooper 178 and
  178 whole or damaged, 180 broken; Bulwark 184 and 184, 186 broken. A
  round tried against the plates 18 to 27 us, the check each pose about
  1 us, redrawing the damage 0.3 to 0.9 ms, building a frame's pieces level
  with main (254 and 471 ms against 275 and 460, in pairs). The first hit of
  a session stalled 115 ms loading the worn shader; it is now drawn once as
  the armor goes on (`PlateWear._warm`) and takes under 1 ms. Making a piece
  ready for rays is 0.5 to 16 ms once for each look, one piece a pose. Not
  timed on the reference PC, so the shader's graphics card cost is unknown.
- Dec 2026, hits that match the ground (`ShotFx._ground_hit`), cloud machine,
  headless, script time only, main then the change, two runs each, every hit
  close by. One near hit a frame: 0.39 and 0.41 ms against 0.83 and 0.86.
  Four: 0.83 and 0.83 against 1.65 and 1.64. Twelve: 1.76 and 1.25 against
  2.05 and 2.02 (the layers' caps and `FULL_HITS` hold it there). Three more
  draws while hits are live (dust, bits, holes); the hole nodes, one draw and
  one tween each, up to 48, are gone. Not timed on the reference PC.
- Dec 2026, enemy blows on the body (`BeastAttack`, the sword clips), cloud
  machine, perf gate, main then the change. Ashfront: median 17.66 and 17.28
  ms, 1% worst 31.32 and 27.82. The Marsh's battles played out differently
  (17, 16 and 21 bodies near against 22, 26 and 23), so its gate was
  inconclusive: medians 16.58, 12.02 and 12.28 ms against 10.99, 10.59 and
  13.27. Not timed on the reference PC.
- Dec 2026, Ashfront's less blocky buildings (PR #746), reference PC, 24 bots,
  seed 7, the PC's own saved settings (1080p, MSAA 4x + SMAA), median of 3
  alternating 30 s runs each, main then the change. No measurable cost.
  First person: median 20.27 and 20.08 ms, 1% worst 32.53 and 33.43 ms, 4
  and 5 frames over 50 ms, slowest tick 6.83 and 6.59 ms, 3,308 and 3,268
  draws, 4.36 and 4.68 million primitives, renderer CPU 5.67 and 5.43 ms,
  GPU 2.67 and 2.79 ms. Third person: median 21.26 and 20.92 ms, 1% worst
  33.35 and 33.34 ms, 4 and 5 frames over 50 ms, slowest tick 6.62 and 6.73
  ms, 3,141 and 3,099 draws, 4.05 and 4.66 million primitives, renderer CPU
  5.38 and 5.21 ms, GPU 2.84 and 2.99 ms (the PC was in use for one of the
  three pairs). Both builds are far over the 11 ms median, and main was at
  10.86 ms in the "buried front" runs above: cause not found, not from this
  change.
- Dec 2026, believable Concourse towers (`worlds/plaza/skyscraper.gd`: 54
  towers in seven shared designs, the monorail, the near skyways), cloud
  renderer, six fixed views (`--skyline-only`), main then the change: at the
  rail 52 to 68 draws and 174,000 to 265,000 primitives, from the plaza 275
  to 304 and 297,000 to 435,000, by the glass 13 to 27. A design is 2,800 to
  11,600 triangles, built once in 5 to 25 ms on a frame of its own under the
  lane.
  On the reference PC (`frame_bench --world plaza --bots 0
  --players 32 --look --seed 7 --seconds 30`, fullscreen 1920x1080), main
  then the change: first person, two alternating pairs averaged, median
  14.78 to 14.58 ms, 1% worst 26.75 to 26.93 ms, GPU 2.01 to 2.10 ms; third
  person, one pair, median 14.22 to 14.78 ms, 1% worst 23.23 to 24.43 ms.
  Within the noise between runs (up to 1.7 ms), with the PC in light use.
  19 to 45 more draws. The Concourse is still over the 11 ms median on
  main as here: the crowd's cost.
- Dec 2026, the neon towers' second pass and the next ring built in full
  (118 near towers at most in nine shared designs), cloud renderer, the same
  views, main then the change: from the plaza 275 to 315 draws and 297,000
  to 512,000 primitives, at the rail 52 to 80 and 174,000 to 358,000. A
  design is 3,300 to 11,600 triangles near, 2,300 to 5,000 far off. On the
  reference PC (32 players, two alternating pairs each, main then the
  change): first person median 13.73 to 13.79 ms, third person 15.12 to
  14.71 ms, GPU 0.11 to 0.22 ms more, 41 to 74 more draws.
- Dec 2026, the Armory's fit-out (`worlds/plaza/shop_kit.gd`), cloud
  renderer, `--market-only`, main then the change: up the street 465 to 444
  draws, its front 402 to 382, a window 485 to 473, the door 400 to 399, the
  counter 440 to 438, the left wall 435 to 423, the right wall 760 to 754,
  back out to the street 583 to 589. Primitives rose by 270,000 to 380,000 a view: 52
  goods for 18, drawn a kind at a time with no lighter version far off. The
  room is 13,200 triangles in one draw, with two real lights, as before.
  Not timed on the reference PC.
- Dec 2026, the Outfitter's, Garage's, Furnisher's and Tailor's fit-outs
  and light copies of every shop's goods (`Look._far_still`), cloud
  renderer, `--market-only`, main then the change, primitives in thousands.
  The Armory, whose goods now have light copies: a view 1,965 to 2,269
  before, 1,637 to 1,850 after, and 4 to 114 fewer draws. Outfitter: street
  1,745 to 1,873, front 1,620 to 1,736, window 1,554 to 1,720, door 1,561
  to 1,776, counter 1,549 to 1,610, left 1,728 to 1,877, right 1,570 to
  1,765, back out 2,132 to 1,946; draws 681 to 720 up the street, 355 to
  467 at the door, the dearest. Garage: 1,545 to 2,245 before, 1,637 to
  1,890 after, up to 66 draws more. Furnisher: 1,479 to 2,161 before,
  1,548 to 1,924 after, draws level or fewer. Tailor: 1,485 to 2,114
  before, 1,562 to 1,996 after, draws level or fewer. The rooms are 6,700
  to 33,300 triangles, one draw each. A dressed dummy is 25,000 to 70,000
  triangles in full, 4,000 to 9,000 across the street. Dressed all at once
  the dummies were a 5 s frame on arrival (headless); one after another,
  their merging off the frame, none is over 160 ms there (main's longest
  is 136). Not timed on the reference PC, where the Concourse was already
  over its 11 ms.
- Dec 2026, the Concourse's night sky (`city_sky.gdshader` for the photo),
  cloud renderer, nothing but sky at 1920x1080: 63.1 ms a frame before, 66.8
  after, with the cloud map unpacked. (A software renderer unpacks a
  compressed texture by hand, which alone reads as 300 ms there; a graphics
  card does it for free.) No draws added; the map takes 4 MB of graphics
  memory, the photo took 8. Not timed on the reference PC.
- Dec 2026, filmed explosions (PR 760, guns-and-feel.md "Explosions"),
  reference PC, 1920x1080, render thread, Test Range, `--blast-cost-only`,
  two runs a build, old and new in turn. Graphics card time, median, old
  against new: one rocket at 9 m 1.28 to 1.90 ms, four at once 1.31 to
  2.76 ms, one shell at 26 m 1.45 to 1.59 ms, four 1.83 to 2.38 ms, the
  empty view the same (1.27). Whole frames 9.1 to 10.3 ms old, 8.8 to
  10.8 ms new, no steady change (the bench reads the card's timer every
  frame, which slows both). Ashfront itself was not timed.
- Dec 2026, the Concourse's flying craft (`skycar.gd`, `skycraft.gd`,
  `sky_lanes.gd`: about 1,300 cars, vans, buses and haulers and the
  trains), cloud renderer, `--traffic-only`, main then the change: over the
  rail 105 to 111 draws and 396,000 to 1,437,000 primitives. Near the deck a
  craft is 2,300 to 3,400 triangles, further off 350 to 600; a train car
  370 to 580. The roads take about half a second to work out, off the frame
  under the lane. Not timed on the reference PC.
- Dec 2026, the ring races (`docs/systems/ring-races.md`), cloud. The game's
  own frame, headless, `frame_bench --world plaza --bots 0 --players 8 --look
  --seed 7`, three pairs run at the same moment, main then the change: median
  11.70, 11.42 and 10.80 ms against 12.57, 11.21 and 10.98, 1% worst 26.1,
  23.4 and 22.6 against 26.1, 22.1 and 22.8, none over 50 ms: this machine's
  own spread. With nobody racing the view takes 5 microseconds a frame; for
  whoever races about 0.1 ms (the rings and the ghost 65, the line 23, taping
  the lap 15). The server's judge takes 0.14 ms a tick for 32 players, 0.17
  with all of them racing. A rig race adds 4 or 5 draws and 28,000
  primitives (three rings and the ghost's body), a bike race about 60 draws
  and 17,000 (the ghost bike comes in pieces; baked into one it was 5 draws,
  but the bake was a 66 ms frame), in views of 500 to 1,700 draws. Not timed
  on the reference PC.
- Dec 2026, Frostline's beacon run (`BeaconRun`), headless in the cloud, not
  the reference PC, the same battle on main and with it (`--world frostline
  --bots 8 --look --seed 7`): median 5.60 and 5.59 ms, 1% worst 9.84 and
  9.64 ms, none over 50 ms. It draws nothing new but a parcel's box.
- Dec 2026, posing the bodies near a third-person camera, cloud, headless,
  against main 388ec86. One dressed body with a rifle on the Test Range,
  nine moves: 1.27 to 1.12 ms a pose, every bone where it was (six weapons
  compared bone by bone over about 990 frames each: within 0.02 mm, the
  pistol within 0.35 mm on single frames). The third-person fade
  (`PlayerController.PeekFade`) in Ashfront: 0.29 to 0.08 ms a frame.
  Ashfront battles, third person, 24 bots, both builds at the same moment,
  median frame: seed 3, 10.7 to 10.3 ms; 5, 14.9 to 13.3; 7, 11.3 to 9.7;
  11, 12.0 to 11.7; 13, 13.3 to 11.8 (on average 12.4 to 11.4). The 1%
  worst was level or better on four and worse on seed 5 (23.0 to 30.1).
  The battles do not play out quite the same twice: a copy of the same
  code read 25% apart at 120 bots, so time such a change on several seeds
  and beside an unchanged copy. Not timed on the reference PC.
- Dec 2026, stains, room reflections and the ground's roughness maps
  (`SurfaceDetail`), cloud renderer, High, `--ash-walk-only`, main then the
  change: Ashfront's yard 2,610 and 2,593 draws, the field 2,786 and 2,798,
  the Works street 2,850 and 2,834. Decals add none; what they and the
  ground's extra samples cost is pixels. On the reference PC, 1080p, High
  with the best edge smoothing (MSAA 4x and SMAA), seed 7, 30 s, median of
  three runs in turn, main 3b47009 then the change:

  | | Median ms | 1% worst ms | Over 50 ms | Tick ms | Draws | Renderer CPU ms | GPU ms |
  |---|---|---|---|---|---|---|---|
  | Ashfront, 24 bots, first person | 10.20, 10.22 | 19.20, 19.40 | 4, 4 | 9.79, 9.95 | 3,085, 3,088 | 5.21, 5.34 | 2.74, 2.85 |
  | Ashfront, 24 bots, third person | 10.67, 10.89 | 20.23, 21.60 | 4, 5 | 9.50, 9.62 | 2,855, 2,864 | 5.14, 5.27 | 2.86, 2.98 |
  | Frostline, 8 bots, first person | 3.48, 3.52 | 7.90, 7.92 | 0, 0 | 3.33, 3.59 | 1,168, 1,174 | 1.72, 1.76 | 2.19, 2.35 |
  | Frostline, 8 bots, third person | 3.96, 3.94 | 8.94, 8.95 | 0, 0 | 3.34, 3.61 | 1,194, 1,193 | 1.85, 1.83 | 2.31, 2.47 |

  The card's time is up 0.11 to 0.16 ms in all four, and Ashfront in third
  person is slower past its runs' own spread (median 0.22 ms, 1% worst
  1.4 ms). Every target main met is still met; Ashfront's tick is over 9 ms
  on both. Frostline's tick reads 0.26 ms slower there, but not headless in
  the cloud (five pairs, third person: 4.38 and 4.27 ms on average), so it
  is not the game's own work; the cause was not found. Timed with the
  reflections at 128 pixels; they have been 64 since.
- Dec 2026, one worn surface for all armor, helmets and packs, cloud,
  against main c7acf57. One fighter in armor and a helmet, sun shadow
  included, on the Test Range: 88 to 31 draws in the Trooper frame, the same
  triangles. The game's own frame, headless, Ashfront, 24 bots, seed 7, four
  runs each in turn: medians 9.9, 10.2, 10.4 and 11.9 ms on main, 9.7, 10.8,
  11.1 and 14.3 with it, which is this machine's own spread; 120 bots, 32.5
  and 28.5 ms. The drawing time of that one fighter in software (no graphics
  card): 312 ms on main; 243 with the new grain stored plain, 482 as shipped,
  because unpacking the compressed grain, free on a card, is done by the
  processor there. A frame's gear holds more corners (45k from 31k for the
  Trooper). Not timed on the reference PC.
- Dec 2026, the Stilled Engine's inside rebuilt as a frozen furnace, in the
  cloud, not the reference PC. Drawn alone (`--engine-look-only`), 18 views:
  main 35 to 364 draws and 15,000 to 82,000 primitives, now 80 to 276 draws
  and 88,000 to 268,000 primitives. Fewer draws, as each level is a few merged
  chunks and only the levels in sight are shown. Even with a whole valley
  view's 1,170 draws added it stays under Frostline's 2,500. The same battle
  in the valley on both builds at the same moment, headless (`--world
  frostline --bots 8 --look --seed 7`), two rounds: median 4.50 and 4.49 ms
  on main, 4.79 and 4.28 with it; 1% worst 7.54 and 7.60, 7.52 and 7.46;
  none over 50 ms. Not timed on the reference PC.
- Dec 2026, portal trips without a stutter (`smooth-trips.md`), cloud, 4
  cores, headless, `--trip-only --look`, the worlds' armies in the field, two
  runs each, main 33c303b then the change. "Stood still" is what the trip's
  frames ran over 16.7 ms, added up, from the step into the portal until the
  lane was gone.

  | Trip | Seconds until you are there | Seconds stood still | Longest frame, ms | Frames over 50 ms |
  |---|---|---|---|---|
  | Base to Concourse, first | 18.9, 19.8 → 5.5, 5.9 | 13.4, 14.2 → 0.56, 0.47 | 345, 378 → 43, 54 | 149, 158 → 0, 1 |
  | Concourse to base | 2.8, 3.5 → 2.2, 2.1 | 1.7, 2.3 → 0.12, 0.07 | 1579, 2233 → 33, 30 | 2, 2 → 0, 0 |
  | Base to Concourse again | 24.4, 26.2 → 3.6, 3.8 | 7.1, 6.8 → 0.14, 0.11 | 138, 135 → 33, 34 | 114, 115 → 0, 0 |
  | Concourse to Ashfront, first | 16.2, 18.1 → 8.1, 6.5 | 13.3, 15.1 → 1.46, 1.05 | 1382, 2091 → 83, 48 | 48, 54 → 4, 0 |
  | Ashfront to Concourse | 11.7, 12.4 → 4.9, 5.0 | 6.8, 7.4 → 0.20, 0.41 | 491, 555 → 77, 64 | 114, 119 → 1, 1 |
  | Ashfront again | 7.9, 7.6 → 4.9, 4.6 | 4.9, 4.6 → 0.40, 0.28 | 380, 642 → 85, 50 | 45, 41 → 1, 0 |
  | Concourse to Frostline, first | 3.7, 3.7 → 2.5, 2.7 | 2.0, 2.0 → 0.09, 0.11 | 942, 866 → 36, 43 | 9, 8 → 0, 0 |
  | Base to Ashfront on your own, first | 16.6, 18.7 → 12.6, 10.2 | 12.9, 15.0 → 2.46, 1.71 | 2629, 3020 → 80, 81 | 45, 50 → 18, 9 |
  | Home from it | 3.9, 4.7 → 2.7, 2.7 | 1.7, 2.5 → 0.14, 0.08 | 1357, 1784 → 64, 57 | 3, 4 → 1, 1 |
  | Ashfront on your own again | 12.3, 11.0 → 5.1, 5.4 | 8.7, 7.3 → 0.64, 0.88 | 1356, 1390 → 57, 54 | 36, 40 → 1, 2 |

  Coming back out after 14 s at home, main's own server was still starting;
  after 45 s at home the same trip took 11.0 s there. What is left: one frame
  of 60 to 85 ms as a server's whole world is handed over, as Ashfront's 15,000
  nodes go out of the tree, or as the ground is read for the map a solo world's
  bots walk by (once a session); on a first trip on your own a few more of 50
  to 80 ms while its soldiers and vehicles go up; and on a first visit the
  other cores' own work, which four of them share. The graphics card's side is
  not in these numbers. Not timed on the reference PC.

  The same trips drawn in software (`xvfb`, 320x180, two of the four cores for
  the drawing) show what a card is asked for, not how long it takes: no model is
  read back, and no file is loaded in the frame but ten small ones of the base's
  own on the way home. Leaving the place undrawn until it stands
  (`Main._draw_place`) took the lane of a first trip to Ashfront from 101, 124
  and 274 s to 45 and 33 s, and the 8 to 15 frames in it that held the
  renderer's own thread 0.15 to 1.1 s to none. The finished Concourse, first
  drawn all at once, holds it 25 ms, and 0.25 s more for each of three kinds of
  prop just then fading out with distance (`smooth-trips.md`, "Not drawn until
  it stands").
- Dec 2026, the Comet road bike on the Test Range, Forward+ drawn in software
  (counts only, a vehicle shown and hidden from the same camera, shadows
  included): 16 draws and 10,900 triangles up close, 9 and 5,400 from 36 m.
  The Scrapper is 32 and 17,200, then 23 and 14,600; the Raider 22 and 5,400,
  then 22 and 4,400. Swapping some parked Scrappers for it makes Ashfront
  cheaper to draw. Its look down for the road (`Vehicle._rough_share`) is
  2 µs a tick, only while someone rides one. Not timed on the reference PC.
- Dec 2026, the Outrider sidecar bike, counted the same way but with each
  vehicle's label and shadows in every pass, so compare only within this entry:
  33 draws and 21,400 triangles at 6 m, 33 and 13,800 at 36 m. The Scrapper in
  the same run is 51 and 17,100, then 51 and 11,800; the Comet 34 and 9,400,
  then 34 and 5,000. Turning its gun mount and the gunner's hands is 3 µs a
  tick (`Vehicle._pose_mount`). Not timed on the reference PC.
- Dec 2026, the Husky snow bike, shown and hidden from the same camera on the
  Test Range (Forward+ in software, every pass counted, so compare only within
  this entry): 41 draws and 22,100 triangles at 6 m, 41 and 20,300 at 36 m.
  The Scrapper in the same run is 101 and 34,500, then 101 and 31,400; the
  Comet 67 and 23,900, then 67 and 13,600; the Outrider 66 and 44,800, then 66
  and 39,100. Frostline has three, far apart, so one is in view at a time. The
  snow it throws is one more draw (110 soft cards, gone past 90 m). Ridden, its
  look for snow (`Vehicle._dry_share`) is 4 µs a tick and `_throw_snow` 11 µs a
  frame. Not timed on the reference PC.
- Dec 2026, the Javelin hoverbike, shown and hidden from the same camera on the
  Test Range (Forward+ in software at 640x360, so compare only within this
  entry): 15 draws and 9,800 triangles at 6 m, 8 and 5,400 at 36 m. The Raider
  in the same run is 22 and 5,400, then 22 and 3,000; the Scrapper 36 and
  15,700, then 16 and 5,800; the Comet 17 and 6,800, then 5 and 3,200; the
  Husky 15 and 10,200, then 8 and 4,400. It adds nothing to a tick that the
  Raider does not. Not timed on the reference PC.
