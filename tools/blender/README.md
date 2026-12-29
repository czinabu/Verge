# Blender tools

Verge's animation clips are written as data and built by Blender running
headless (the `bpy` module, version pinned in `BPY_VERSION`, installed by
`run.sh` on first use). Nobody needs Blender open: the Python here is the
source, and every clip file is rebuilt from it.

- `vb.py`: shared helpers. Loads a game body (`assets/characters/humans/body_*.glb`)
  so clips fit the skeleton the game ships, puts a melee model in the hand,
  sets up a plain studio and renders.
- `keyer.py`: turns a clip spec into a clip (IK hands and feet, arcs through the
  keys, the trunk turning from the hips up), bakes it, checks it against the
  melee rules (the weapon arm's reach, the zone in front of the eyes) and exports
  it with its timing marks. What a set blocked from whole-body poses
  (`clips/fists.py`, `clips/sword.py`) turns on in its spec, each explained where `keyer.py`
  reads it: "feet_flat" (soles on the floor, which the library's stands
  float over), "by_head" (how much of the head's way a resting fist goes
  with it), "knee_L_way" and "knee_R_way" (which way each knee points),
  "wrist_most" and "soft_wrist" (a fist held in line with its forearm) and
  "fit_body" (hands and elbows moved in and down to a smaller body's head
  and shoulders, so one set of keys fits all four builds), "hinged_legs"
  (each knee just the way its keys point it; the IK threw a back knee from
  side to side in a long lunge), "fist_past" (how far a straight arm's fist
  reaches past its wrist, for a thrust), "steps" (a foot picked up over
  the ground it crosses), "ahead" (how many frames the hips and the chest
  run before the hands in a blow) and "off_from_shoulder" (the empty hand and its elbow
  placed from this body's own shoulder; `clips/blocking.py` sets it when the
  poses say where a "free" arm goes, and springs swing it there).
- `clips/<set>.py`: the specs, one file per weapon or set.
- `clips/blocking.py`: what sets blocked from whole-body poses share (the bare
  hands' and the one-handed blade's): the fighting stance, a pose written as
  what differs from another, and the spec made from a list of them. The sets
  of the katana, spear, hammer, axe and knife hold a weapon with `holding`:
  where the weapon fist is from the middle of the shoulders, which way the
  weapon runs out of it, and `slide`, how far up it the other hand is. The
  arms are worked out from those over the whole clip at once
  (`haft.py`), never keyed. `picks_feet_up` lifts each foot that moves,
  one after the other. A knife held reversed has a negative `tip` and takes
  its handle's way from the forearm (`_handle` in `clips/knife.py`), or every
  new place for the fist broke the wrist. An upper arm turned over 100
  degrees about its length makes the game's `JointLimits` flip the elbow, so
  `haft.py` prices it (`WRUNG`).
- `clips/keyposes.py`: builds a walking or running cycle from a few key poses given as joint
  angles, with the planted foot solved to the ground at the clip's speed. The
  walk, the slow run, the run, the runs back and the sprint in `clips/gait.py` are made with it, and the crouched walks and the slide in `clips/crouch.py`; make the next movement cycles so too.
  `clips/jump.py` writes the jump, the fall and the landings in the same joint
  angles, over the share of the rise and fall rather than a pace.
- `clips/roll.py`: the ground roll over each shoulder, out of a stand and out of a sprint, and the step back. It has its own `build`: the hips' height is solved so the lowest point of the body's mesh rests on the floor, which a roll needs and a cycle does not.
- `mocap/`: motion capture into a spec (plain Python, no Blender): `bvh.py`
  reads a BVH, `gait_cycle.py` turns runs into one even, mirrored, looping cycle
  table in `clips/mocap/` that `clips/gait.py` keys from
  (`python3 tools/blender/mocap/gait_cycle.py <bvh>... --out tools/blender/clips/mocap/<name>.json`).
  `gait.py` keys each cycle at the speed the game plays it (`pace`, written
  into the clip's marks), so a new movement clip names its pace there.
  `clips/stance.py` is the breathing stand (the empty-handed idle): it
  keeps every bone of the rig's "Idle_Stand" and lays a breath and a small
  drift on it bone by bone (its own `build`, which `build_clips.py` uses
  in place of the keyer), exported as `verge_stance_<build>.glb`.
- `build_clips.py`: builds a set, renders each clip from the side, the front and
  the eyes (GIF and contact sheet), and with `--export` writes the clips-only GLB.
- `render_clips.py`: renders any clip already on a body, such as the library's.
- `retarget.py`: carries motion capture (CMU BVH takes, fetched into the
  ignored `.takes` folder) onto a game body by each bone's turn from the
  take's T-pose, then retimes a blow to the game's pace (`_snap`), raises
  the guard, plants the feet on the home stance and warps the striking
  wrist onto its target by IK (`_plant`). A set whose spec has `MOCAP` is
  built through it by `build_clips.py`; none does now (the last was the bare
  hands' `clips/mocap_fists.py`, in the git history).

```
tools/blender/run.sh tools/blender/build_clips.py -- --set sword --out /tmp/sword        # build and render
tools/blender/run.sh tools/blender/build_clips.py -- --set sword --norender \
    --export assets/characters/humans/clips/verge_sword.glb                                # write the game's file
tools/blender/run.sh tools/blender/render_clips.py -- --clips Sword_Light_A --weapon sword --out /tmp/lib
```

The export writes `<file>.glb` (the armature and the clips, no meshes; track
paths match every body, so the game adds them to a body's animation player as
they are) and `<file>.glb.marks.json` (each clip's timing marks in frames at 30
a second: windup start, the swing's lead, the hit, the end of the
follow-through, back at ready). Rename the marks file to `<file>.marks.json`
beside the clip in `assets/`.

After exporting clips for a body, run `python3 tools/human_rig/upgrade_rig.py`
(it sets the export's `Root` to the game's upright one) and then
`godot --headless --path . --import`.

The eye view is placed where the game's first-person camera is
(`ActorSkin.eye_point`), with the head and hair hidden as the game hides them,
so a clip is checked from the eyes before it reaches the game.

## Fitted grips

`make_grips.py` fits the weapon hand's fingers to every melee model's handle,
for each body build, and writes `assets/characters/humans/clips/verge_grips_<build>.glb`
(two one-frame finger clips a model: the handle straight across the hand, and
`_Lean`, at the slant the clip sets hold it) and `.tres` (where the handle runs through
each fitted hand, in a frame built from the knuckles, so it reads the same in
Godot). It first runs the game (`godot` on the path, or `--godot <path>`) with
`game_grips.gd`, which builds each model the way `Look._melee_model` does
(handle slimmed by `Look.slim_handle`) and says where the hand closes on it,
so the fit is made on exactly what the game shows.

```
tools/blender/run.sh tools/blender/make_grips.py --                          # all builds, into the game
tools/blender/run.sh tools/blender/make_grips.py -- --builds m --out /tmp/g --render /tmp/g/r   # one build, with close-ups
godot --headless --path . --import                                            # then import, and commit the .import files
```

The fit (`grip_check.wrap_grip`): the handle is seated against the palm, then
each finger and the thumb close joint by joint from straight toward the game's
fist until the rest of the finger would touch the handle's surface. A flat or
ridged handle counts as round at most of its width (`GRIP_SHARE`), since the
game rolls a blade in the fist through a cut. Run it again after changing a
melee model, its length, `Look.grip_radius` or `Look._fit_hands`.

## Melee weapons

`melee.py` builds the sword, the Arc Blade, the knife, the axe and the
hammer (`--only sword,axe`, `--export assets/weapons/verge/melee`). Each
stands along +Z from its pommel, edge toward +X, at its size in the game.
Blades are ground to an edge (`ground`), and each model gets a wear atlas
beside it, `<name>_Wear.png` (red near a corner, green open to the air, blue
near the cutting edge), baked through `gunskin.py`.
After changing one, run `make_grips.py` to re-fit the hand to it.

## Wildlife

`creatures/` sculpts the Spore Marsh's and Frostline's beasts as signed
distance fields (`ckit.py`: ellipsoids and round cones blended smoothly,
cut for mouths and sockets), meshes them with marching cubes and skins
them to the walking skeleton (`Leela.glb`) by the bones each shape is
tagged with. `draft.py` renders rough sheets for review
(`--kind stalker --out /tmp/c`); `build.py` makes the game's model
(`--kinds marsh_stalker,feral --export assets/characters/creatures`):
thinned to its triangle budget (`LOOKS`), unwrapped, its hide baked to
colour, normal, roughness and glow maps from the full sculpt, its hard
parts (teeth, claws, eyes, eggs, moss) kept as named surfaces.
`detail.py` writes the tiled fine scales and fur the hide shader repeats.
`attacks.py` keys each kind's blows on the skeleton (`SETS`: claw, ram,
snap, slap, hooks; from the right, the left and overhead) with a windup
that reads, baked and exported to `creature_attacks.glb` with its marks
(`.marks.json`). `forelimbs.py` gives a built model's forelimbs bones of
their own; run it after `build.py` exports one with arms. After changing a
model, re-run the hit bake (`docs/systems/hit-zones.md`).

## Helmets

`helmets.py` models all seven helmets in the game (`HelmetModel.MODELS`,
picked by visor `mode` or the item's `"model"` stat): `scav`, `spotter`,
`seeker`, `warden`, `ember`, `ronin`, and `apex`. Shells are superellipsoid
patches and hard-surface parts with edge-split smoothing; every material slot
is named for the kit material it takes in the game, which swaps its own in
by name, so the Blender colours are a preview only (`Mk2Trim` parts export
inside the GLB and are enabled for `tier >= 2`). Built at the size of the
game's helmet frame (+Z up, face toward +Y in Blender, -Z in Godot).
`blender --background --python tools/blender/helmets.py -- --out /tmp/helm --export assets/gear/helmets`
renders 4-angle contact sheets (plus `--mk2` to preview Mk2 trims) and writes
`helm_<name>.glb`.

## Guns and attachments

The game's own guns are built from code in `guns/` with the kit in
`gunkit.py` (parts as extruded profiles, sections and tubes with bevels,
a small palette of materials, and the named markers the game reads).
Every gun is laid out along +X, butt at x 0 and bore at z 0, its
measurements taken from the body the game poses (`tools/gun_fit`).

```
tools/blender/run.sh tools/blender/build_guns.py -- --guns carbine,marksman,smg,shotgun,pistol,machine_pistol,hand_cannon --out /tmp/guns --export assets/weapons/verge
tools/blender/run.sh tools/blender/build_guns.py -- --attachments all --out /tmp/guns --export assets/weapons/verge/attachments
tools/blender/run.sh tools/blender/build_guns.py -- --guns carbine --out /tmp/guns --fit reflex+vertical_grip,scope+drum   # fitted concept shots
godot --headless --path . res://tools/gun_fit/gun_fit.tscn -- --guns rifle_carbine --dump /tmp/held   # how the body holds it, in numbers
tools/blender/run.sh tools/blender/render_held.py -- --dump /tmp/held --out /tmp/held/png   # and rendered as the game poses it
```

Variants import their base and change its constants (`marksman.py` from
`carbine.py`, `smg.py` and `shotgun.py` from `conventional.py`,
`machine_pistol.py` and `hand_cannon.py` from `pistol.py`), so a family
keeps one grip, trigger and sight line.

The four power weapons are built the same way (`rail_lance.py`,
`helion.py`, `arc_mortar.py`, `storm_cannon.py`, sharing the raked grip,
rings and frames in `power_parts.py`), their hand places kept where the old
box models had them. Parts marked "Glow" are lit in the weapon's own colour
by the game, and the Storm Cannon's barrels hang under a "Barrels" empty on
the spin axis so the game can turn them. The Helion and Rail Lance ride
the shoulder, so each has an open sight out on the left where the eye is
and a "Sight" marker; the Storm Cannon and Arc Mortar are braced at the
hip, the off hand over a carry handle on top.

```
tools/blender/run.sh tools/blender/build_guns.py -- --guns rail_lance,helion,arc_mortar,storm_cannon --out /tmp/power --export assets/weapons/verge
```

## Buildings

A world's buildings are built from code in `buildings/` with the kit in
`bkit.py` (faces built straight into one mesh: walls cut round their
windows, recesses, ledges, parapets, soot, joints, lamps, pipes), one
module an archetype (Ashfront's `block.py`, `hall.py`, `shed.py`,
`stack.py` and `steel.py`, the Works' catwalks and gantries; the Concourse's `civic.py`, `residence.py`, `shopfront.py` and `tower.py`, from its own
clean glass-and-alloy parts in `concourse.py`). Each
is modelled round its footprint's middle on the ground its solid box
stands on, at that box's exact size; the faces only name a kit material (concrete,
concrete_dark, metal, glass, glass_lit, interior, soot, rust, ember, trim,
hazard, glow), which the game draws with its triplanar surfaces, so there are no
UVs. Which buildings, and their sizes, come from the game:

```
godot --headless --path . -s tools/blender/game_buildings.gd -- ashfront tools/blender/buildings/ashfront.json
tools/blender/run.sh tools/blender/build_buildings.py -- --world ashfront --export assets/buildings/ashfront   # every building
tools/blender/run.sh tools/blender/build_buildings.py -- --world ashfront --out /tmp/b --only hall   # studio renders of one archetype
godot --headless --path . --import                                            # then import, and commit the .import files
```

The Concourse's the same way, with `plaza` for `ashfront`
(`tools/blender/buildings/plaza.json`, `assets/buildings/plaza`).

Ashfront's are all built from the close-up kit, `weathered.py` (recessed
walls, chipped edges, broken panes, wear painted in the vertices).

Each building's wear (lit and burnt-out windows, where the parapet fell)
is seeded by its file name, so a rebuild makes the same model.

## Firing effects

`fx/build_fx.py` builds the solid pieces of the firing effects
(`ShotFx`, docs/systems/guns-and-feel.md "Firing effects"): the muzzle-flash
shapes (star, cone, brake, ring; their UVs run from the bore out, read by
`shot_flash.gdshader`), the spent cases (rifle, pistol, shotgun shell, the
Rail Lance's cell) and the rounds that fly (the Helion's rocket, the Arc
Mortar's charge, the rail slug). Each is one mesh at its size in the game,
pointing along Godot's -Z.

```
tools/blender/run.sh tools/blender/fx/build_fx.py -- --export assets/weapons/verge/fx
tools/blender/run.sh tools/blender/fx/build_fx.py -- --only round_rocket,casing_shell --render /tmp/fx
godot --headless --path . --import                                            # then commit the .import files
```

## The home base's kit

`base/` builds the two-floor hubs' pieces (`HomeBase._build_loft`), each hung
in place of a greybox or over the plain shell by `Look.base_kit`:
`atrium.py` its stairs, deck piers and skylight truss, `hangar.py` its
arched roof, front shutter, stairs and parked gunship, and `cliff.py` the
cliffside's rock face and landing deck (the rock kept clear of the gallery),
and `rooms.py` the rooms' furniture (the armory's pegboard panels, loadout
table and runner, the section signs, the gear hall's helmet cubbies, armor
plinths, rig wall and chip counter, the garage's turntable, lift, roll-up
door, tool wall, tire stacks and bay plates, the stores' pallet rack,
its crates and the fabricator's booth, the ops room's trader counter,
wardrobe booth, trophy wall and mastery column, the briefing room's
world screen, round war table, tiered bench and ceiling ring, and the
lounge den's L sofa, low table, bar, trophy shelves, screen and plant), all with the kit in `kit.py`. Faces only name a shell surface (floor, seal, beam, rib, kick,
glow, accent, hazard, glass, paint, rock, rubber, warm, crate, crate_blue, red, wood, leather, bottle, leaf), which the game swaps for the finish
being built in, so there are no UVs. Their measures follow `HomeBase.LOFTS`
and `HUB_SIZES`.

```
tools/blender/run.sh tools/blender/base/atrium.py -- --export assets/base --render /tmp/atrium
tools/blender/run.sh tools/blender/base/hangar.py -- --export assets/base --render /tmp/hangar
tools/blender/run.sh tools/blender/base/cliff.py -- --export assets/base --render /tmp/cliff
tools/blender/run.sh tools/blender/base/rooms.py -- --export assets/base --render /tmp/rooms
godot --headless --path . --import                                            # then commit the .import files
```
