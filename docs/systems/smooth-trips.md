# Smooth trips: getting there without a long frame

Read this before you add anything a place is built or dressed from, or
touch how a trip goes. What a trip looks like and where it connects is in
`online.md`; this page is how the work behind it is kept out of the frame.

The rule (Caleb: "the teleporting screen should take as long as it needs to
smoothly load up the next world"): from the step into a portal until you
stand in the new place, no frame waits for work that could be done a piece at
a time, on another core, or before you left.

## The order of a trip

1. At home and near a gate, the next place is made ready (`Main._load_ahead`):
   its map worked out on another thread (`WorldDef.prepare_map`) and its files
   loaded (`Look.load_ahead`). The Concourse's as soon as you are home, and
   for good, since every trip leads back to it.
2. You are carried through the portal (`Main._plunge`). Out of the base the
   game connects meanwhile (`Main._reach_out`): a connection takes half a
   second of handshake whatever the computer.
3. The lane covers the view. The people of the place you left go first, a
   few a frame (`PlazaLocals.make_way`), then the place comes out of the tree
   whole and is freed a piece at a time between the next one's steps
   (`Main._take_down`).
4. The new place goes up a step at a time (below), once its files are in and
   its map worked out (`Look.awaited_place`; a file that never comes holds it
   `file_patience_ms` at most). The view does not draw it meanwhile
   (`Main._draw_place`, below).
5. Once nothing is being dressed (`Main._still_dressing`) the place is drawn,
   whole, still under the lane, which clears when the frames are even
   (`_settled`).

Home goes the same way: `HomeBase` raises itself a step a frame when it
enters the tree under the lane (`rising`, `raised`), and is `Main.base` only
once it stands, so `await` what opens it (`go_home`, `_open_base`).

So does a world run in the game itself (from the base's war table with no
server): `Raid.raise` puts it up under the lane (`Raid.going_up`), and
`Main.start_raid` makes it `Main.raid` and takes your kit out of the stash
only once it stands, so quitting on the way loses nothing. A test that starts
one waits for `main.raid`, never a number of frames. Its vehicles are all
rolled first and then put in one a step (`Raid._spawn_map_vehicles`): 21 of
them at once were most of a 90 ms frame on Ashfront.

## A step at a time

- While `Look.spread_dressing` is on, whatever builds asks for its turn
  before each step: `if not await Look.breathe(art): return`. It goes on at
  once while the frame has room (`dress_slice_ms`, 8 ms from the frame's
  start) and nobody is ahead of it, else it waits. One step always goes,
  however late the frame, so **a step is the longest frame you can make**:
  keep each under about 10 ms on a small computer.
- False means the place went meanwhile: stop, touching nothing. After any
  `await`, whatever you hold may be gone.
- Off the lane, headless and on a server nothing waits: the same code builds
  the place in one go, in the same order. Steps are awaited one after
  another, so `_art_rng` and the layout's random numbers come out the same.
  `tests/place_spread_tests.gd` raises every launch world and the base both
  ways and compares each solid shape, mark and drawn thing: run it after any
  change to how one is built.
- A map that spreads its layout (Ashfront, Frostline, the Concourse) keeps its
  steps in a list with a pause before each, counts as being built until it
  stands (`Look.building`, `Look.built`), and the raid neither ticks nor
  reads its markers before then. Its first step waits too: the map joins the
  world inside a network message, outside the frame's slice.
- A crowd stands up a body a turn and holds still until the last is up, then
  wakes `wake_per_frame` at a time: a first pose costs far more than the rest.

## On another core

`await Look.off_thread(art, job)` runs `job` on another thread while the lane
is up and at once otherwise, and gives back what it returns (null if `art`
went).

- The threads are the art's own (`LongJobs`, `core/visual/long_jobs.gd`), on
  half the cores. **Nothing longer than a few milliseconds goes to the
  engine's workers** (`WorkerThreadPool`): the physics step hands them its own
  work every tick and waits until they have got through it, so with a piece
  of armor on each of them a tick took 130 to 180 ms.
- A job somebody stands waiting for is started `first`: ahead of the rest, and
  in the order asked for among its like.
- Numbers only: mesh arrays, noise, a kit's fit, letters. Never the scene
  tree, never the renderer, never a `load()` (one on a worker can wait for
  the main thread, which may be waiting for it): what a job reads from a file
  is loaded before it is given out (`GearShapes._load_finishes`).
- Never `self` of a node, nor a method or lambda of one: the place may be
  freed while the job runs. Copy what it needs into locals, pass a static
  function its arguments with `bind`, and ask `Terrain.height_reader()` for the
  ground.
- The mesh or texture made of the result is a step on the main thread. A big
  one goes over a surface at a time (`KitMesh.raised`).
- Collision cannot be made there: the physics server works on the main thread
  whoever asks.
- When what a job was for goes, let go of it (`LongJobs.drop`), never wait for
  it in an `_exit_tree`: leaving a solo world held the picture 75 to 200 ms
  for poses nobody would see.
- When the game closes a job still running a script hangs it or brings it
  down. `LongJobs.release` sees to the art's own; one given to the engine's
  workers has to be waited for (`Look.finish_jobs`).
- What comes out the same every visit is worked out once and kept by the
  numbers that went in (`MeshArrays.Kept`, `MeshArrays.alike`): the city's
  shapes and air lanes, what the shops' goods are simplified to
  (`Look._simplified`: 3.3 s of a worker again on every trip back, and the lane
  waited a second for it). Keep numbers, never a mesh or a picture: those hold
  the graphics card's memory for a place you are not in.
- A world's walking map: `await NavTiles.bake(region, mesh)`. Only reading the
  ground has to be on the main thread (60 ms, once a world and session); the
  bake and the cut into tiles, 1.2 to 3 s, are not.
- There are ready-made ones: `KitMesh.merged` and `raised` (scenery from kit
  pieces), `Look.merge_spread` (`merge_pieces` for a place going up, levels
  of detail included),
  `Look.noise_picture` and `noise_block`, `Look.letters`, `Look.gear_ready`
  (worn gear and helmets), `GroundDress.mark_arrays`, `Planet.horizon_arrays`,
  `Terrain.tile_arrays`, and `MeshArrays.joined`, `blocks` and `mesh_of` for
  many shapes as one mesh.

## What a body puts on

The face, the armor, the fit of the gear and the shadow of a body are built off
the frame under the lane and all through play (`Look.on_workers`: `spread_dressing`
or `in_play`): a soldier's kit made in the frame he came into view was one of
up to a second, for each look in an army. In a test, a picture and behind the
opening's still curtain all of it is there at once.

- A new piece to wear is a recipe: a key and a `make` that touches no node
  (`ActorSkin.frame_recipes`, `helmet_recipe`, `PackModel.recipes`), handed to
  `GearShapes.prepare` and taken in once it is made. `GearShapes.cached` makes
  it on the spot, for whoever cannot wait.
- A body goes up in one step, and nobody puts anything on in that frame
  (`ActorSkin._wear_frame`). What is big enough to be a step of its own goes on
  after it, as armor does: an exo trooper's suit, half of the whole trooper
  (`_put_suit_on`).
- A face and hair nobody has worn yet are shaped before their body goes up
  (`Look._face_ready`, `HeadShape.prepare`; up to 50 ms a soldier), and the
  plain shape it stands in for the body with is not drawn meanwhile.
- The body keeps what it had on until every new piece is there
  (`ActorSkin._ready_to_wear`), then puts it on a step a frame. Whatever asks
  what a body wears right after a change asks `awaits_gear` first; the lane
  does (`Look.is_dressing`), and no far copy is taken of it meanwhile.
- All of it is fitted to the body standing (`ActorSkin._skeleton_at`), never by
  where the body is in the world: by the time a piece is made its body may lean,
  or lie flat in flight, and would wear it crooked from then on.
- What two bodies with the same build and kit share (the plates laid on the
  body, the outline the arms keep clear of, how the gear hangs) is worked out
  for the first and kept.

## What costs a long frame without looking like it

Each of these was one, with what it cost in a headless run in the cloud.

- **Reading a mesh back.** `surface_get_arrays`, `get_faces`,
  `SurfaceTool.append_from` and `create_from` make the graphics card finish
  what it is drawing first. `MeshArrays.of` keeps what was made or loaded,
  works boxes, cylinders, spheres, rings and wedges out itself, and reads
  nothing twice. A trip to the Concourse did it 4,500 times; now never.
- **Anything else asked of the renderer** waits the same way: a field of
  copies' bounds, a copied mesh or shader material, a tween on an instance's
  shader setting. `view-budget.md` ("Waiting on the renderer") has the list.
  Headless there is nothing to wait for, so none of it shows there.
- **A file nobody holds.** The engine forgets a file when the last thing made
  of it goes, and reads it from disk again at the next `load`. What
  `Look._instance` makes holds its file (meta `file`); do the same with
  anything built from one and shown again and again.
- **A body with many shapes.** The physics engine fits a body already in the
  world together again for every shape added. Build it whole, a step at a
  time while it is held out of the world, then add it (Frostline's Engine:
  157 ms, then 31, and now five steps).
- **Ground.** A height field's first time in the world is 25 to 45 ms, kept
  with its shape: hand `Terrain.build_solid` the one from the last visit.
- **`NoiseTexture2D` and `NoiseTexture3D`** draw their first picture on the
  game's own thread whatever they are set to (a storm's: 74 ms).
- **Big letters.** A font draws each letter at each size, and again for each
  outline, the first time a label shows it: 15 ms for one shop sign. Under the
  lane, `Look.letters` first; then `Look.dress_label_now` in the step that
  makes the label, or its words are drawn plain and then again as a hologram.
- **A shared `Animation` changed**, by even one key, makes every body playing
  from its library go through all its clips again. Copy the clip, or set it
  once when the library is made (`clips_by_skin`).
- **`get_child(i)` after a `remove_child`** sorts all the children again each
  time: take `get_children()` once.
- **A first of anything**: the first body of a build measures it
  (`Look.learn_build` does it ahead), the first of each gun finds where hands
  and attachments go (`_learn_gun`, as its file comes in), a new kit is fitted
  to the body (`WornFit.work_out`; the gear hangs unfitted for a few frames).

## Shaders

Godot makes a shader for each kind of material in use (which options are on,
never the colours, numbers or pictures), draws all of that kind with it, and
throws it away with the last of them. Making one holds the drawing up for 6
to 26 ms, even from its store on disk, where one there already takes under
0.1. A trip met 20 to 50 of them, on every visit. **No headless run shows
this.** `MaterialKinds` (`core/visual/material_kinds.gd`) keeps them:

- A place that goes leaves one bare material of each kind behind
  (`Main._free_left_over`), so the next visit finds them all made.
- A place nobody has been to has its kinds made ahead of the trip, one every
  `kind_gap_ms` (`Look.make_kinds`), from its `art_kinds.json`
  (`WorldDef.art_kinds`).
- What a model wears in its own file is often painted over at once, so its
  kinds are kept as the file is first opened (`Look._instance`).
- A shader written in a script comes from `Look.MaterialKinds.written(code)`,
  never a `Shader.new()` each time: each of those is a kind of its own. The
  watch, the visor and the phone alone made 14 again with every new life.

To count them, make a trip with the real renderer (below) and `--verbose`,
which prints a "Shader cache miss" for each while the run has no store of its
own.

## Not drawn until it stands

From the lane coming up until the place stands, the main view draws nothing in
3D (`Main._draw_place`). It used to draw the half-built world behind the lane,
unseen, and a frame waited each time something came into it before the
renderer had the pipeline to draw it with. Godot makes those pipelines in the
background as a thing enters the world, drawn or not, so once the place is
whole they are there.

- Nothing built under the lane may wait for the view to have drawn it: a
  `GPUParticles3D` runs, a room's reflections are taken (once and for good, so
  sooner they would be of a room half built) and a `VisibleOnScreenNotifier3D`
  answers only once the place is drawn. A `SubViewport` draws as ever.
- Smoke or flakes that were in the air before you came have `preprocess`, or,
  where they come and go with a storm or the war, are let go as the place is
  first drawn (`Look.fill_air`), or you arrive in a storm with an empty sky.
- Whatever judges the picture by what it costs to draw stops judging while
  the view's `disable_3d` is on (`GameSettings.AutoScale`): it would find the
  lane cheap, and ask for more just before a heavy place comes into view.
- One pipeline Godot cannot make ahead: an opaque thing on its way out with
  distance (`visibility_range_fade_mode`, `transparency`) is drawn as a
  see-through one, and the frame that first shows it so makes it on the spot.
  The Concourse meets three as it is first drawn.

## Files ahead

A world's `art_files.json` beside its `world.gd` lists the files it is dressed
from (`WorldDef.art_files`): path to whether its meshes' arrays are wanted.
They load on the engine's own threads, `files_at_once` at a time, and are held
until another place is asked for. After changing what a world is dressed from,
have the trip bench add what it found loading in the frame, once with
`--route plaza,<world>` and once with `--route <world>`: straight from your base
nothing the Concourse loads for itself (soldiers' bodies and clothes) is there.

```
godot --headless --verbose --path . res://tests/visual_check.tscn -- <dir> --trip-only --look --write-files --route plaza,<world>
```

The list is in the order things were first asked for, and a new find goes at its
end. What a map's own fields ask for (`@onready var WALL := Look.surface(...)`)
is wanted the moment the map enters the tree, before anything waits for the
files, so move those up to the top by hand.

A file missing from the list is only slower (it loads as it is needed); one in
the list that is gone is skipped. The same run writes the world's kinds of
material (`art_kinds.json`, above). One run sees one roll of what raiders bring,
so the game adds the models of all they may bring by itself
(`WorldDef.raider_gear`): a gun put in their tables needs no line here
(`-- --groups art_lists` checks it).

## Your own server stays up

The server your game starts while you are home (`online.md`) stays up when you
come home from it (`Main._keeps_server`), so going straight out again does not
wait up to `server_boot` seconds for another. Its worlds go on meanwhile, as
any server's do. It takes your profile on at each sign-in with your pass, so
`_hand_over_profile` drops the last trip's token, and never leaves a copy of
the profile no sign-in will read: the next one would put you back to it.

## Measuring a trip

`--trip-only` (`tests/visual/trip.gd`, which lists its flags) makes real trips
through a server of your own and times every frame from the door until two
seconds after the lane is gone, with what each long one went to. In the cloud
or for scripts alone, headless:

```
godot --headless --path . res://tests/visual_check.tscn -- <dir> --trip-only --look --route plaza,home,plaza --home-wait 14 --slow 14
```

`--route` takes `plaza`, `home` and any world's id (one straight from home is
the solo trip), `--slow <ms>` names every build step over that, and
`tools/profile/profile.gd --scene res://tests/visual_check.tscn` profiles one
leg (`--profile-leg <n>`). The worlds have their armies in the field, whose
bodies are most of what a trip to Ashfront dresses; `--bots 0` leaves them out.
Headless frames never take under 7 ms, one run of the same code can be twice as
late as the next, and nothing about the graphics card shows: compare several
runs on a quiet machine. Never run two at once: they share a port.

With a renderer (a window, or a virtual screen and software drawing) drop
`--headless` and add `--render-thread separate`, or the drawing is counted as
the game's own. Software drawing takes minutes a trip and its times mean
nothing, but it shows what goes wrong only there: files, shaders and read-backs
a headless run never asks for.
