# Guns, loadouts and feel

Rules for loadout slots and keys, attachments, power weapons, recoil, handling, feel benches and feedback. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- A loadout carries one primary, one melee weapon and one sidearm. Keys are by
  type, not equip order: 1 primary, 2 sidearm, 3 melee, and 4 the heavy weapon
  in the watch's chamber (`Actor.slot_order`, `weapon_for_key`,
  `Loadout.power_index`); the
  mouse wheel cycles the same order. Sidearms are firearms also tagged "sidearm";
  `Loadout.fits(slot, id)` decides what goes in a slot (a sidearm never fits
  the primary slot), and `Weapon.is_sidearm` marks one once equipped. A gun
  never switches itself (Caleb's call): run dry in hand it stays there and
  never reloads on its own; the prompt under the crosshair asks for one
  (`Hud.reload_prompt`, on with or without a helmet, in both views) and a
  pull on the empty gun starts it too, and with nothing left to load a pull
  only clicks ("Out of ammo"). A reload press the gun cannot
  take yet (drawing, healing) is kept for `Actor.reload_buffer`. Only the
  player, or a bot's brain pressing the same key (`BotBrain._tend_kit`),
  changes weapons. A player arrives unarmed (Caleb's call): every life in
  every world starts with the weapons put away and key 1's weapon ready to
  draw (`Loadout.arrive_unarmed`, in `Raid.add_player` and the client's
  copy in `NetSession`), and comes out only by choice: a number key, Z, the
  wheel, or a pull of the trigger with empty hands, which only draws. While
  `Actor.weapons_locked` (a safe zone, a gate outpost, the base off the
  range, no longer the base) a weapon in hand is put away and nothing can be drawn
  (`Actor._simulate_weapons`). The home base is the exception (Caleb's call):
  a weapon comes out anywhere there, but `Actor.fire_safe` (set off the
  range by `HomeBase`) takes the trigger, swing, kick, abilities and healing
  away; a pull clicks and shows a visor line (`Actor.safety_click`). The
  base is a local scene, so no server is involved. Headshots come from
  `Combat.is_headshot` on a `Combat.trace` hit, which lands on the body's
  baked hit zones (`docs/systems/hit-zones.md`): a shot in the drawn head's
  "head" zone; a gun's `headshot_mult` scales them.
  Every gun has a range and a target it wins against (DESIGN.md "Gun
  roles"): each sets its own `headshot_mult` (more than 1 on every gun but
  a shotgun), close-range guns fall off with distance (`falloff_start`,
  `falloff_end`, `falloff_min`, `Gun.range_mult`) and marksman rounds go
  partly past armor (`Gun.armor_pierce`). Measure a change with
  `godot --headless --path . res://tests/gun_bench.tscn`, which prints
  every gun's time to kill by range and armor.
- Our own guns: every firearm but the scrap rifle wears a model built in
  Blender for this game (`tools/blender/guns`, exported by
  `tools/blender/build_guns.py` to `assets/weapons/verge/Verge_*.glb`,
  CC0): the bullpup Carbine and Longshot DMR, the Stinger SMG, the
  Breacher pump shotgun, the Service Pistol, the Machine Pistol and the
  Warden revolver. They are built round the game's body, measured with
  `tools/gun_fit` (length of pull, grip rake, sight height, the off hand's
  reach): every long gun shares the carbine's grip, trigger, stock and
  sight line, every sidearm the pistol's grip and trigger, so the same
  pose holds each family. Each carries named markers (`gunkit.MARKERS`:
  "Grip", "Trigger", "ForeGrip", "Sight", "MagWell", "Optic", "Muzzle",
  "Underbarrel", "Mag" and the rest) that `Look._read_markers` takes over
  anything measured from the outline, keeps its own materials like a hero
  gun and its built size (length 0 in `GUN_MODELS`). A fitted optic folds
  its "Iron*" parts away and a fitted magazine its "Magazine*" parts
  (`Look._fold_own_parts`); put away, its flip-up irons fold down
  (`ActorSkin._stow`), so a rig's rail clamps hold the gun's top, not
  the tip of its rear sight. Their optics co-witness: an optic's line sits
  `OPTIC_LINE` over the rail, on the irons' line. Change one by editing
  its file in `tools/blender/guns` and re-exporting; `own_guns_tests.gd`
  checks the markers.
- Hero guns: bought-in models for the "rifle", "marksman" and "sidearm"
  tags, now replaced by our own above and no longer picked (kept until
  Caleb decides to remove them). They wear bought-in models
  with their own painted, worn PBR materials (`Look.HERO_GUNS`, files in
  `assets/hero`, Fab Standard License: committed only while the repository
  is private; see its `README.md` and `tools/hero_models`). `Look.weapon_model` gives them
  no house finish, glowing kit, emitter ring or weathering, which would
  strip their maps. The DMR's model has its own scope and the Carbine its
  own sight (`GUN_MOUNTS` "scope": the eyepiece's middle and glass radius
  in the file's own space, and whether the scope is closed), so a fitted
  optic never stands over them: `Look._builtin_scope` takes the
  attachment's model off (the node stays, so it is still fitted, with its
  stats and slot) and puts its "Sight" a relief behind the gun's own
  eyepiece, on its axis. A lens scope (4x, 8x) gets a "Lens" on that
  eyepiece for its picture; so does the DMR's closed scope with nothing
  or a reflex fitted (its eye point then the visual's "ScopeSight", which
  `ActionPose.optic_sight` takes like a fitted optic's), drawn with no zoom of its own (the view carries a
  reflex's zoom, `PlayerController._update_scope`); the Carbine's sight is
  clear, so with nothing or a reflex fitted you look through it at its
  lit dot. Their outlines fool the
  grip search (`Look._measure_hold`: thumbhole stocks, holes in a muzzle
  brake), so each names its hold in `GUN_MOUNTS` ("hold") and its eye
  point ("sight"): the Carbine is aimed through its own sight window (its
  "bore": the inner parts there cut out once per mesh and the glass made
  clear by `Look._clear_sight`, with a lit dot), the DMR through its own
  scope at no zoom (zoom and sway stay the fitted optic's, which is
  gameplay; the picture is view only). Held by a real
  grip they sit further forward of the hand than a pack gun, so their low
  carry is lifted back into the first-person view ("carry", added in
  `ActionPose.carry_point`). Without the files each falls back to its pack
  model. Check by eye with `--hero_models-only`, `--builtin_optics-only`
  and `--arsenal-only`.
- Attachments are items tagged "attachment" plus their slot tag ("optic",
  "muzzle", "grip", "magazine"), each an optional loadout slot
  (`Loadout.ATTACHMENT_SLOTS`). They fit every primary and never a sidearm
  or a power weapon (tag "power", see `Loadout.is_primary`).
  `Loadout.equip` fits them with `Gun.fit` before the gun is equipped: their
  stats are data ("mult" scales the gun's tuning vars, "zoom" sets
  `Gun.ads_zoom`, "quiet" suppresses, "model" picks the shape). They go in
  `gear_items`, so they drop and come home with the gun. `Gun.build_attachment`
  builds each greybox shape with its origin at the mount; `Look.mount_attachments`
  moves them onto the real model (`Look.GUN_MOUNTS`), and
  `Look.dress_attachment` swaps each greybox for its own model,
  `assets/weapons/verge/attachments/Verge_Att_<model stat>.glb` (built by
  `build_guns.py --attachments all` from `tools/blender/guns/attachments.py`,
  every "model" stat must have one: `own_guns_tests.gd`), moving the
  "Sight" to the model's "Sight" marker and a scope's "Lens" to its
  "Eyepiece", sized to its glass. A magazine hangs raked the way the gun's
  own goes in (its "MagWell" marker's +Y, `magazine_up`), so it curves on
  forward like the gun's own, or down the grip of a grip-fed gun; a gun of
  ours with no "Mag" marker (the tube-fed pump shotgun) keeps a fitted
  magazine's stats but does not show it and merges each
  attachment's unnamed parts that are set alike into one mesh per look
  (`merge_pieces` with `alike`: an optic was some thirty draws on every
  gun in the world); named parts (the scope's "Lens") and markers stay. An optic's "Sight"
  marker is the eye point: aiming brings it up to the model's eyes in both
  views, first person looks through it, and zooms by `Weapon.aim_zoom()`. Scopes are
  real geometry you look down, never a screen overlay, and picture in
  picture (Caleb's call: never a blacked-out screen): a scope's item has
  `"lens": true` (`Gun.scope_lens`), its "Sight" sits a real eye relief
  behind the eyepiece so the scope is a picture in the middle of the view,
  the aimed view keeps `ads_fov`, and `PlayerController._update_scope`
  renders the magnified view from the eye onto the eyepiece's "Lens" glass
  (`assets/shaders/scope_lens.gdshader` draws the reticle there). A scope
  sways (Caleb's call): its item's `"sway"` (degrees each way, `Gun.sway_deg`;
  0.35 for the 4x, 0.5 for the 8x) is how far the aim traces a slow
  figure-eight once it is up (`Gun.sway_now`: grown with `aim_in`, less
  crouched, more on the move). `PlayerController._update_sway` moves the
  view itself, `yaw` and `pitch`, so the aim the server is sent drifts with
  it and the crosshair stays honest in both views; the mouse fights it as it
  fights recoil, and bots never sway. The sprint key held while a swaying
  scope is up holds the breath and is never a sprint, dash or boost then:
  the drift eases to `breath_steady` of itself for up to `breath_hold`
  seconds, then the shooter is winded for `winded_time` (wider and faster)
  and cannot hold again until it passes; the breath comes back over
  `breath_recover`. `Hud.BreathGauge` (on both HUDs) shows the breath as a
  row of cut cells under the middle while such a scope is up: cyan, amber
  while held, red while winded. Fitting happens at
  the home base's gunsmith bench (`BaseLayout` kind "gunsmith", which is
  kept at the bench, never hung on show: `BaseLayout.is_at_bench`).
- Power weapons are items tagged "power" (Rail Lance, Helion launcher, Arc
  Mortar, Storm Cannon), still plain `Gun` data: stats such as
  `charge_time`, `pierce`, `projectile` ("rocket"/"grenade", flown by
  `Gun.Round`), `splash_radius`, `heat_seek_cone` and `spin_up` pick the
  behavior (the Storm Cannon is a rotary gun built in code,
  `Look._minigun`: its "Barrels" node turns with `Gun.spin_fraction`,
  wound up and coasting down in `ActorSkin._update_barrels`, view only and
  the same in both views; `tests/minigun_tests.gd`, and
  `visual_check -- --minigun-only [gif]` films a spin from outside, close,
  third person and the eyes), and `Gun.splash` sends every blast through `Combat.deal`. They
  are found in a PvP world, not bought: `PowerArmory` (`core/war/power_armory.gd`,
  `Raid.armory`, authority only) puts them on power racks (a `LootContainer`
  labelled `LootContainer.RACK_LABEL`) at strongpoints, beside supply pods
  and sometimes beside a refilled cache, more often as `Raid.war` heats up,
  scaled by `WorldDef.power_weapon_rate` (0 in Frostline and the arena).
  Using a rack scans its weapon into the watch's heavy chamber, a fourth
  weapon slot filled through `Loadout.set_power` with `draw` false; one
  already carried goes on the rack with its shots. Key 4 draws it, as does
  the watch's weapon carousel (Caleb's call after a playtest, replacing
  "from the watch only"), and the wheel skips it (`Actor.slot_order`); it
  materializes over `Loadout.summon_time` (`Actor._draw_weapon`). Picked on
  the watch while in hand it goes back into the chamber, never the pack
  (`PlayerController.take_picked_weapon`). It takes the primary's place
  (Caleb's call): while it is out the primary waits in the watch
  (`Actor.primary_in_watch`) and materializes again whenever it next comes
  into the hand, by any path (`Actor._swap_primary_and_heavy`); the sidearm
  and blade stay instant. A spent one is thrown
  away. A dead player's is left on a rack beside the bag (never in the pack),
  and that death counts it as lost; where deaths drop scrip piles it is
  sold into the pile instead. `StashRules.storable` accepts them: a
  depot upload or a sign-out puts the chambered one in the stash, and it
  hangs on the home base's heavy weapon wall (`BaseLayout` kind `heavy_wall`,
  the `heavy_wall` upgrade) where copies stack. One may be equipped in the
  optional `power` loadout slot and is taken from the stash only when
  `WorldDef.carries_power_weapons` (a PvP world); the arena, Frostline and
  safe zones leave the chamber empty. They sell back at the trader for 40%
  and are never shop stock. Online the swap
  reaches clients as `Actor.power_changed` through `NetSession`. Their art is
  `Look._power_model` and `_dress_power_rack`; check by eye with
  `visual_check.tscn -- <dir> --power-only`.
- Feel is measured, not guessed: `godot --headless --fixed-fps 60 --path .
  res://tests/feel_bench.tscn` flies every rig through set moves and prints
  how long each takes to answer and the hardest jolt (velocity change in one
  tick, as m/s²). Movement eases: nothing but a jump, burst, pulse or dash
  may change an actor's velocity by more than its own accelerations in one
  tick (wings catch a fall at `FlightRig.glide_catch_accel` and roll into a
  bank at `glide_bank_rate`; never clamp a velocity straight to its target).
  Recoil is a pattern you can learn (Caleb's call, DESIGN.md "Recoil"):
  each gun's `recoil_pattern` ("climb", "climb_right", "climb_left",
  "sway", "kick") and a kick that builds through a spray
  (`Gun.recoil_for`, `spray_shot`, counted in `Gun._fire`, so simulated),
  with only `recoil_jitter` of the side kick left to chance; a new gun
  names a pattern in its stats. Bots take the same kick into their aim
  and pull against a share of it by skill (`BotBrain._take_recoil`,
  `RECOIL_CONTROL`); measure with `gun_bench.tscn -- --recoil`.
  What only the player sees is the controller's job and view only: recoil
  reaching the view over a few frames and settling back
  (`PlayerController._update_recoil`), the view widening with speed
  (`speed_fov`) and dipping on a landing (`land_dip`). A semi-auto keeps a
  pull made just before it is ready (`Gun.press_buffer`); that is simulated,
  so it is in `Gun`, from the command. Handling is simulated the same way
  (DESIGN.md "Handling"): moving widens a gun's spread by its
  `move_spread_deg` times the share of sprint speed on the ground
  (`Gun.move_share`), aiming tightens it over the gun's `ads_time`
  (`Gun.aim_in`), not at once, and you never shoot while sprinting: a held
  trigger or aim slows you to a walk, and a gun fires only
  `Actor.sprint_out_time` after the sprint ends (`Actor.sprint_recover`),
  keeping a pull made meanwhile. Light guns are quick and steady on the
  move; a DMR is slow to aim and wild on the run.
  Feedback is view only (DESIGN.md "Feedback"): every gun has a voice of
  its own (the item's `shot_sound`, one of `Sfx.GUN_VOICES`, never shared;
  a test checks it) that fits what it is: the everyday guns are ballistic
  (a crack, the action, a low punch, the cycle), the heavy weapons energy
  (a charged snap, a zap or plasma, crackle). They are made from code by
  `assets/sounds/weapons/make_weapon_sounds.py` (ours, no credit needed;
  short rings and short echoes, Caleb's feedback: never a bell, never a
  long echo), takes for the open, under a roof and far off.
  `Sfx.shot` plays your own the tick it fires, flat, and anyone else's
  where it went off: under a roof (`Sfx.roof_over`) the indoor take, past
  `Sfx.FAR_FROM` giving way to the far take after the sound's travel time.
  A rail's charge and a rotary gun's spin are heard from the gun's state
  (`ActorSkin._update_weapon_hum`), a draw as the hand takes the weapon,
  all heard out to `Gun.SHOT_REACH`, a round
  passing close is heard going by (`Sfx.pass_by`), a round leaves a puff
  and a wall a mark for a few seconds (`Fx.impact`, at most `Fx.MAX_MARKS`;
  `Combat.trace` gives the face's `normal`), the hit marker and its sound
  tell a head, plates soaking it (`DamageInfo.armored`, set by
  `HealthComponent`), plates breaking (`armor_broke`) and a kill apart
  (`Hud.HitMarker.kind_of`; online they ride `NetSession._hit_feedback`),
  and a round jolts the view (`PlayerController.bullet_flinch`), never the
  aim. Who shot you is not shown: that is the tactical visor's job.
  Check by eye with `visual_check.tscn -- <dir> --impacts-only`.
  The hit marker is four tapered blades that snap in at the diagonals:
  pale cyan for flesh, steel blue for plates soaking it, bright cyan with
  shards flying off for plates breaking, amber with a diamond round the
  middle for a head, and red for a kill, white-hot for a moment, with a
  diamond frame thrown outward. Its sounds match the look, each a machine
  readout over a little impact, made from code by
  `assets/sounds/weapons/make_weapon_sounds.py` (`confirms`): a dry digital
  tick for flesh, a sharper doubled "tk-tink" for a head, a muffled tunk
  with a shield buzz for plates soaking it, a crack and a readout stepping
  down for plates breaking, and for a kill a deep sub thud with a rising
  two-pip confirm, a whole tone higher for each kill of a streak up to the
  fourth (`PlayerController.streak_pitch`, `Sfx.play`'s `pitch`).
- Ammo is read on the gun itself (`Hud.AmmoScreen`, hung on the gun's
  visual as `Hud.AMMO_COUNTER`): a small slab of dark glass in a thin
  cyan frame with cut corners beside the top left of the receiver, between
  the grip and the sight, tipped up toward the eye. It is sized and placed
  from the gun as drawn (`ActionPose.model_box` and `sight_local`,
  refitted once the model is on; its meshes carry the "readout" meta so
  they never count in the gun's bounds), the rounds in the magazine large
  and the reserve small, over a bar that empties with the magazine: cyan,
  amber in the last quarter, red empty, an amber RELOAD with the bar
  refilling, in the crosshair's palette. It fades out as the gun comes up
  (`Gun.aim_in`), the same in both views, so it is never in the sight
  picture (Caleb's call: it stood on top of the gun and got in the way).
  Check by eye with `visual_check.tscn -- <dir> --ammo_screen-only`.
- The crosshair (`core/ui/crosshair.gd`, on `Hud` and the base's HUD) is
  the same in first and third person (Caleb's call), in the systems palette
  (cyan `#4DD9FF`, amber `#FF9E38` for key marks only, red `#FF4A3A` for
  hostile) and angular: a small diamond and four tapered blades whose tips
  sit at the gun's real spread (`Gun.current_spread_deg` in pixels at the
  camera's field of view), kicked out and flared a little per shot, so
  moving, jumping, spraying and aiming open and close it by what they do to
  the shots. It turns red with corner brackets over an enemy in range, goes
  dim with each blade broken when what is under it is past `max_range` or
  `falloff_end`, dim red with a hollow diamond when the magazine is out or
  jammed, and becomes a ring of eight segments lighting in turn during a
  reload (amber for a charge or a spin-up); a melee weapon gets the diamond
  alone. Each weapon kind draws its own shape (`style_of`): four blades
  for a rifle, an octagon the size of the pellet spread for a shotgun,
  fine blades left, right and below (nothing over the target) for a
  marksman or scoped gun, brackets either side for a launcher, with an
  amber diamond on whom a heat seeker would lock (`Gun.heat_target`), and
  for a melee weapon two chevrons that turn red when an enemy is within
  `reach`. The last quarter of a magazine pulses the blades amber
  (`low_ammo_share`), and a friend under it dims the blades and draws a
  cyan bar through the middle: hold fire. With a working helmet on, the
  helmet's display draws it (`glass`, the HUD's `VisorHud`): it sweeps in
  with the display's boot, flickers when you are hit (`glitch`), a plain
  worn visor drops it out for a moment every few seconds, and the helmet's
  kind weights the blades (`HELMET_WEIGHT`: a tactical visor heavy,
  binoculars fine); the gap is never scaled, only the shapes. Kills close
  together (`HitMarker.streak_window`) hold an extra diamond frame each,
  up to four. The phone's View tab sets its size, opacity, a centre dot
  only, and a colour-blind friendly palette (`Crosshair.PALETTES`, which
  the hit marks share). It fades out when the sight is up in first person; in third
  person aiming only closes it. It is view only: one ray along the aim
  every `probe_interval`, nothing in the simulation. Never put text on it,
  and every line on it must say something.
