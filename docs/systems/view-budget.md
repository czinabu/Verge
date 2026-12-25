# The view's update budget

Rules for `ViewBudget` (`core/visual/view_budget.gd`), the one shared
scheduler for the view's own upkeep. These are part of the rules in
`CLAUDE.md` that must not be broken: read this file before changing anything
it covers, and keep it up to date in the same PR.

## What it is for

A lot of what keeps the picture up to date need not run every frame: a
vehicle 200 m off leaning into a turn, the watch card's icons while only the
watch face shows, the visor's scan of everyone in the world for marks, race
control's desk boards. Each of these used to carry its own timer or frame
count. `ViewBudget` gives them one way to say how often, one set of distance
tiers, and one cap on what they may take together in a frame.

- **View only.** A job shows something; it never changes the simulation,
  never deals damage, never decides an outcome, and never runs on the server
  for anything the server needs. A job that runs late shows something a few
  frames old and nothing else. Server ticks (`Raid._tick_*`, `BotBrain`,
  `Race._drive_ai`, `NetSession`) are not jobs and stay on the server's own
  thinning (`Actor.thin`, `PATHS_PER_TICK`, interest tiers).
- **Pulled, not pushed.** A system keeps a `ViewBudget.Job` and asks it in
  its own `_process`: `if _job.ready(step, delta): ...work...; _job.done()`.
  The work stays where it was, in the same order in the frame, so nothing
  waits a frame for a scheduler to come round.
- **The step.** `ready(step, delta)` says yes once the job has waited `step`
  frames. Step 1 is every frame and is never held back. The first ask always
  runs. Jobs made together are spread over their step the first time one
  runs less than every frame, so a field of vehicles is not all due at once.
- **The cap.** `ViewBudget.frame_cap_ms` (1 ms) is what all jobs together may
  take in a frame, measured with `Time.get_ticks_usec` around each run (not
  counted). A due job whose usual cost (`Job.cost_usec`, smoothed) does not
  fit waits for the next frame, but never past twice its step. Every-frame
  jobs count toward the cap, so far work gives way to near work.
- **Time.** `Job.elapsed` is the frames' own `delta`s added up since the
  last run, so a fixed-step bench (`--fixed-fps 60 --seed 7`) is the same run
  to run. Anything stepped by time uses it, and a spring stepped by it is
  still stepped in short slices (`CLAUDE.md`, conventions).
- **Poke.** `Job.poke()` has it run at the next ask whatever its step: use
  it when something the job shows has just changed (a ping, a waypoint, a
  bench's kit fitted).
- **Distance tiers.** `ViewBudget.step_at(node, steps, offscreen, radius)`
  picks a step from how far `node` is from the camera (`RANGES`: 30, 60, 120
  and 200 m at an 80° view, scaled by the camera's zoom, so a scope brings
  detail back) and whether the camera frames a ball of `radius` round it
  (`offscreen` past the first range; inside it, out of frame is still the
  near step, since its shadow may show). No 3D camera, or a node outside the
  tree, is every frame: a headless server and most tests see the old
  behaviour. `seen_distance` and `tier_of` are there for a system that needs
  the tier without a step.
- **Off switch and numbers.** `ViewBudget.enabled = false` runs every job
  every frame, for before-and-after comparisons
  (`frame_bench.tscn -- --no-view-budget`). `ViewBudget.stats()` keeps, per
  job name, the runs, the times the cap held it back and the time spent;
  the frame bench prints them a frame ("view budget a frame: ...").
- **Catch-up ticks.** When a frame runs long, Godot runs several game
  ticks in the next one to keep up, and a tick that costs most of its
  16.7 ms snowballs: a 120-bot Ashfront on a fast PC sat at about 7 ticks
  a frame and 10 fps. With no server involved (solo and the base) `Main`
  caps it at `Main.solo_catch_up` (2) ticks a frame
  (`Engine.max_physics_steps_per_frame`), so a heavy fight runs a little
  slower than real time at a playable frame rate. Online, the client and
  the server keep Godot's default (8): the server plays one input a tick,
  so a client that fell behind would have its inputs guessed. What a tick
  costs is the fix there (`tests/catch_up_tests.gd`).

## Who uses it

- **Vehicles** (`Vehicle._process`, job "vehicle"): the legs, hover bob,
  airship parts, damage smoke, tyre smoke, crash reading and the body's pose
  (`_pose_model`, `_turn_parts`) run every `view_steps` frames by distance
  (1, 2, 3, 6, 10) and `view_offscreen_step` (10) out of frame. Unpacking is
  every frame. The one the camera rides with is close, so every frame. Rest
  (`_at_rest`) is still checked every frame.
- **The watch** (`Hud._process`, job "watch"): the card's icons
  (`watch_slots`, the mission list, the map, the death text, the pack line)
  are worked out every frame while the card can be seen (raised, still
  unfolding, or dead) and every `watch_down_step` (6) frames with the watch
  down, where only the face shows. The face's tint, the prompt, the toys and
  the weapons on the wrist are every frame. A waypoint set pokes it.
- **The visor** (`VisorHud`, job "visor"): the pass over the "actors" group
  that finds the squad and which bodies carry a tag, glint, ember, threat
  outline or heat shell runs every `around_step` (3) frames; the marks it
  found are moved onto their bodies every frame (`_place_actor_marks`), so
  they never trail. What the heading strip and minimap mark
  (`shown_marks`, from `compass_marks`) is worked out every `marks_step` (3)
  frames; each mark is still placed from the wearer's yaw every frame. A
  ping or a new waypoint pokes it. `compass_marks` and `scope_points(p)`
  still work everything out fresh for anyone who asks.
- **Race control** (`RaceView`, job "race"): the desks' and benches'
  "Status" words and a forming race's board run every `words_step` (20)
  frames, and only desks and benches within `words_range` (60 m) of the
  camera are rewritten. The prompt at the desk you stand at is every frame.

## Adding a user

A new view-side cost that runs every frame and grows with what is in the
world (a scan of a group, a mark per actor, a label per prop) should be a job:
pick a step (or `step_at` with steps of its own for something in the world),
keep anything that must follow the view or a moving body every frame, and
poke the job when what it shows changes. Give it a name of its own in
`ViewBudget.job(name)` so the frame bench shows it. Body posing
(`ActorSkin.detail_step`, `far_poses_per_frame`) and the drawn-between-ticks
motion (`ShownMotion`) keep their own budgets for now; they are the
frame-rate work's to move over. Bots past the second range are not posed
at all but drawn as baked copies (`FarBodies`, its `far_range` is
`RANGES[1]`; docs/systems/bodies-and-animation.md "Far bodies").


## Waiting on the renderer

Anything that asks the renderer for something back waits until it has
caught up, and with Godot's separate render thread
(`--render-thread separate`, which ran the 120-bot bench at 22 fps
against 17.5 on Caleb's PC) every such question stops the frame and logs
"causing RenderingServer synchronizations". So nothing that runs while
playing reads back from it:

- A mesh's arrays come from `MeshArrays.of(mesh, surface)`, read once and
  kept until the mesh changes, never `surface_get_arrays` each time. The
  arrays it hands out are shared: never write to them.
- A skinned part's bone transforms are worked out from its `Skeleton3D`
  (`PoseBaker._bind_transforms`), never `skeleton_bone_get_transform`.
- A `ShaderMaterial` is copied with `Look.copy_shader_material`, never
  `duplicate()`, which reads the shader's uniforms and their defaults from
  the renderer (`get_shader_uniform_list`, `shader_get_parameter_default`).
  `get_shader_parameter` on a material is fine: it reads what was set.
- `SurfaceTool.append_from` and `create_from` read a mesh back too: join
  many shapes with `MeshArrays.joined` and `blocks`, and make the mesh with
  `MeshArrays.mesh_of`, which keeps its arrays for whoever asks next.
- A texture's image (`get_image`) is read once and kept.
- `RenderingServer` getters (`get_rendering_info`, measured render times)
  belong in benches only, and a bench asks for those times from the
  drawing's own thread (`RenderingServer.call_on_render_thread`), or it
  counts its own waiting.

Each of these waits for the rest of the frame being drawn, however little
it asks for (timed one by one against a slow frame, Godot 4.7, Dec 2026):

- A field of copies: `MultiMesh.get_aabb()` (a `custom_aabb` does not help)
  and its node's, `get_instance_transform()`, reading `buffer`, and
  `MultiMesh.duplicate()`. Keep what was put in, and work the bounds out
  from that.
- A mesh: `surface_get_arrays()`, `ArrayMesh.duplicate()` (share the mesh and
  put another material over it), `get_mesh_arrays()` of a box or a sphere,
  `SurfaceTool.create_from()` and `append_from()`.
- A material: `ShaderMaterial.duplicate()`, `Shader.get_shader_uniform_list()`.
- An instance's own shader setting: `get_instance_shader_parameter()`, a
  tween on one (it reads where it starts from) and setting one to null.
  `RenderingServer.global_shader_parameter_get()` too.
- `Texture2D.get_image()`, `GPUParticles3D.capture_aabb()`,
  `RenderingServer.get_video_adapter_name()`, and `SubViewport.new()`, once
  for each one made.

These only send, and never wait: moving things, adding surfaces, materials,
lights, decals and particles, a viewport's settings, `duplicate()` of a node,
a `StandardMaterial3D` or an `Environment`, `PackedScene.instantiate()`,
`ArrayMesh.get_aabb()` and `get_shader_parameter()`.

A small picture made in code (`CurveTexture`, `GradientTexture1D`,
`ImageTexture`) is copied to the card there and then, which on a card that
copies and draws in one queue waits as well. Share one between every effect
that wants the same: `Look.life_curve` and `Look.life_ramp` for a particle's
size and colour over its life, `Look.smoke_puff` for its card.

`tests/render_sync_tests.gd` checks the material copy and those pictures.

