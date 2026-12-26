# Guns, loadouts and feel

Rules for loadout slots and keys, attachments, power weapons, recoil, handling, feel benches and feedback. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- Ammo is loot (DESIGN.md "Ammo and energy cells"), in `Ammo`
  (`core/items/ammo.gd`). A gun's kind comes from its tags or an
  `ammo_kind` stat (`Ammo.kind_of`, set by `Loadout._setup_weapon`); heavy
  weapons and mounted guns have none and keep their own shots. Where gear
  is at stake (`Raid.pack_ammo`, set on the player as
  `Actor.ammo_from_pack` by `Raid.add_player` and the client's copy in
  `NetSession`) `Gun.reserve_ammo` reads the pack's rounds of that kind
  (`Ammo.count`) and setting it does nothing, so code that restores or
  tops up a reserve (a swap, the arena, the base range) never makes rounds
  out of nothing; a bot, the arena, the range and the base keep the gun's
  own. A reload (`Gun._load`) takes loose rounds first
  (`Actor.ammo_loose`), then opens a stack from the pack (`Ammo.take`).
  Loose rounds count as whole stacks only, rounded down, when carried,
  dropped or brought home (`Actor.get_drop_items`); the scrap kit's free
  rounds (`Ammo.give_free`, `Actor.ammo_free`) are spent first and never
  become a stack, so deploying and signing out never farms ammo. The
  server sends the pack and the loose rounds together (`NetSession._inventory`)
  whenever either changes; a client's predicted reload is overwritten by
  them. An energy gun (`Gun.battery`, any gun of kind "cell") loads one
  cell a reload, which fills it, and refills on its own after
  `recharge_delay`, from empty to full in `recharge_time`, put away too. It
  has no chamber, so swapping its cell is the same reload empty or not
  (`Gun.reloads_from_empty`), and where rounds are free it is given cells,
  not magazines (`Gun.full_reserve`). A bot between fights spends a cell
  only on a battery under a third full.
  How a reload looks (the hand stripping, dropping, seating and racking the
  magazine) is view only and lives in bodies-and-animation.md; it follows
  the reload clock and never changes its length.
  An ammo can (`LootContainer.AMMO_LABEL`, dressed with the scanned
  litter can, a small prop: no sun shadow, drawn out to its size's distance, stepped over like a bag so it never blocks a vehicle unpacking,
  through `Look._limit_draw_distance`) stands beside every "cache" marker where rounds are loot,
  holding one stack (`Raid._place_can`, `Ammo.roll_can`, its own
  `_ammo_rng`) and filling again after `WorldDef.cache_refill_time`
  (`_tick_cans`). Cans are kept apart from `_caches`, so contracts and
  raiders never count them as caches. Bots (`spawn_bot`, seeded from the
  bot's seed) carry stacks apart from the world's dice. The watch's pack
  line counts every kind carried (`Hud.pack_text`, `Ammo.KIND_NAMES`). Ammo
  is crafted at the fabricator with no blueprint (`Crafting.is_known`) and
  pays no salvage when lost.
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
  partly past armor (`Gun.armor_pierce`). An energy rifle strips armor:
  `Gun.armor_mult` wears out that many points of armor for each point it
  soaks, and `Gun.flesh_mult` scales what is left for the body
  (`DamageInfo`, applied in `HealthComponent.apply_damage`; both 1 on every
  other gun and on every blow; a vehicle's hull takes the plain damage). Measure a change with
  `godot --headless --path . res://tests/gun_bench.tscn`, which prints
  every gun's time to kill by range and armor.
- Our own guns: every firearm wears a model built in
  Blender for this game (`tools/blender/guns`, exported by
  `tools/blender/build_guns.py` to `assets/weapons/verge/Verge_*.glb`,
  CC0): the bullpup Carbine and Longshot DMR, the Stinger SMG, the
  Breacher pump shotgun, the Service Pistol, the Machine Pistol, the
  Warden revolver and the free Scrap Rifle (`guns/scrap.py`: the
  conventional rifle's frame, grip and markers dressed in salvage, a
  folded sheet stock, a drilled pipe fore end, tape and a taped-on cell,
  in the same seven-material budget), the Cell Rifle
  (`guns/cell_rifle.py`, Caleb's pick "Split barrel") and the Skyguard Flak Launcher
  (`guns/flak.py`: its cream, sage and brass are paints of its own in
  `gunkit.PALETTE`, worn like the kind `KIND_OF` names). They are built round the game's body, measured with
  `tools/gun_fit` (length of pull, grip rake, sight height, the off hand's
  reach): every long gun shares the carbine's grip, trigger, stock and
  sight line, every sidearm the pistol's grip and trigger, so the same
  pose holds each family. Each carries named markers (`gunkit.MARKERS`:
  "Grip", "Trigger", "ForeGrip", "Sight", "MagWell", "Optic", "Muzzle",
  "Underbarrel", "Mag" and the rest) that `Look._read_markers` takes over
  anything measured from the outline, keeps its own materials like a hero
  gun and its built size (length 0 in `GUN_MODELS`). A fitted optic folds
  its "Iron*" parts away and a fitted magazine its "Magazine*" parts
  (`Look._fold_own_parts`), unless the model has no "Mag" marker (the
  shotgun's tube, the Cell Rifle's cage): then a fitted magazine counts but
  is not shown, and the reloading hand works at "MagWell"; put away, its flip-up irons fold down
  (`ActorSkin._stow`), so a rig's rail clamps hold the gun's top, not
  the tip of its rear sight. Their optics co-witness: an optic's line sits
  `OPTIC_LINE` over the rail, on the irons' line. Change one by editing
  its file in `tools/blender/guns` and re-exporting; `own_guns_tests.gd`
  checks the markers.
- Worn surfaces on our own guns and attachments (Caleb's pick, "Field-worn"):
  when `build_guns.py` exports one, `tools/blender/gunskin.py` joins the
  pieces that never move on their own into "Body" (a part the game moves or
  hides by name keeps its own mesh: `group_of`, in step with `GunAction` and
  `Look._fold_own_parts`), paints its colours into the vertices (alpha says
  what a part is made of, `KINDS`), lays out two UV sets and bakes
  `<model>_Wear.png` beside the model: red near an outside corner, green
  open to the air, blue the gun's stencilled markings (`MARKINGS` in its
  spec) as a distance field. `Look.gun_surface` gives each model one shared
  material (`gun_surface.gdshader`) that wears the finish through to metal
  on the corners, puts dirt in the seams, and lays a grain along the gun
  (`gun_detail.png`, made by `tools/materials/gun_detail.py`). How worn and
  dirty a gun is: `Look.GUN_WEAR` (the Scrap Rifle is the battered one) and
  `GUN_WEAR_USUAL`. A new kind of part needs a row in `KINDS` and in each of
  the shader's tables. With "Fine surface detail" off, a gun is its
  flat colours and samples nothing. Never add a plain noise over a gun: it
  reads as camouflage. Check with `visual_check.tscn -- <dir>
  --gun-surface-only [--guns id,id] [--views left,right,first,aimed]` and
  `tests/gun_surface_tests.gd`.
- A gun model with its own optic or odd outline can say so in
  `Look.GUN_MOUNTS` (no gun uses these since the bought-in hero guns were
  removed, but `Look` still honours them): "scope" (the eyepiece's middle
  and glass radius in the file's own space, and whether it is closed) has
  `Look._builtin_scope` take a fitted optic's model off and look through
  the gun's own scope instead, with a "Lens" for a lens scope's picture;
  "bore" clears a sight window (`Look._clear_sight`); "hold" and "sight"
  name the hands and eye point where `Look._measure_hold` would be fooled;
  "carry" lifts the low carry back into the first-person view. Check
  guns by eye with `--arsenal-only`.
- Attachments are items tagged "attachment" plus their slot tag ("optic",
  "muzzle", "grip", "magazine"), each an optional loadout slot
  (`Loadout.ATTACHMENT_SLOTS`). They fit every primary and never a sidearm
  or a power weapon (tag "power", see `Loadout.is_primary`).
  `Loadout.equip` fits them with `Gun.fit` before the gun is equipped: their
  stats are data ("mult" scales the gun's tuning vars, "zoom" sets
  `Gun.ads_zoom`, "quiet" suppresses, "model" picks the shape). Each is a
  trade (DESIGN.md "Gun attachments"): "mult" names only stats in
  `Gun.PART_STATS`, which says which way is better and how a card words it
  (`Gun.part_effects`), and must hold a gain and a cost every primary feels,
  never damage (`tests/attachment_trade_tests.gd`; compare them with
  `gun_bench.tscn -- --attachments`). `falloff_start` does nothing on the
  DMR and bloom nothing on the shotgun, so neither may be a part's only
  cost. An attachment and a mastery pick never add up on `Gun.ONE_PART`
  stats (`Gun.unstacked`). They go in
  `gear_items`, so they drop and come home with the gun. `Gun.build_attachment`
  builds each greybox shape with its origin at the mount; `Look.mount_attachments`
  moves them onto the real model (`Look.GUN_MOUNTS`; where a model's mounts
  and holds are is measured once, off the frame when its file loads ahead of a
  trip, `Look._learn_gun`), and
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
  (`assets/shaders/scope_lens.gdshader` draws the reticle there). The
  picture fills about 60% of the view's height (Caleb found a third too
  narrow): that is the model's "Eyeglass" radius over how far its "Sight"
  sits behind its "Eyepiece", so change those two in `attachments.py`,
  never the zoom. A sight with no lens picture (the reflex, the frames on
  the Rail Lance and Helion) is looked through for real: its pane is
  "ClearGlass", its ring and dot "Reticle" (red, dim enough not to wash
  out white against sky or snow), and nothing else may stand in the window
  (`own_guns_tests.gd` looks through it). There is no crosshair with a sight
  up, so every sight needs a mark on the eye's line. See them all with
  `visual_check.tscn -- <dir> --sights-only [--guns a,b] [--optics a,none]`. A scope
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
- Flak: a carried launcher (item tag "flak", `launcher_flak`) whose
  `projectile` is "flak", a `Gun.Round` with `airburst` set: how near
  (metres) it must pass to someone `Gun.aloft` (nothing solid within
  `ALOFT`, 2 m, under them, so a jump or a rooftop is not flying; read from
  the world, so every machine agrees). It bursts at the nearest point of
  its path, not on entering the ball, so a better aimed shell hurts more.
  Friends (`Combat.same_side`), the protected, anyone the world shields and
  anyone behind a wall never set it off, nor does anything in its first
  `airburst_arm` metres. A burst with nobody flying in reach is worth
  `ground_mult` of its damage. As with every round, clients fly it for show
  and only the server's `Combat.deal` hurts. It loads "grenade" ammo from
  the pack, is found on Ashfront's rooftops and on some raiders, never sold,
  and trains the "flak" mastery track. It has a stock and is aimed down
  its sights like a rifle; only a "power" launcher's tube rides on the
  shoulder (`ActionPose.on_shoulder`). Its shell going off is
  `ShotFx.flak` and the "flak_burst" voice. A bot leads any gun whose
  rounds take time (`BotBrain._lead`), and one with a flak launcher takes
  its sidearm to people on the ground (`_pick_by_air`). Tuned on
  `tests/flak_bench.tscn` (each rig, against other guns) for three things:
  it beats the carbine on flyers past about 25 m, never kills from full
  health in one, and loses badly on foot. `tests/flak_tests.gd`.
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
  reaches clients as `Actor.power_changed` through `NetSession`. Their art is our own
  Blender models (`tools/blender/guns/`, loaded by `Look._own_power_model`:
  one mesh per material, "Glow" parts lit in `Gun.tracer_color`, the
  Storm Cannon's barrels under "Barrels" for `ActorSkin._update_barrels`,
  no `gun_file` meta so attachments leave them alone), with
  `Look._power_model`'s shapes kept as the fallback, and
  `_dress_power_rack`; check by eye with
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
  A spray's spread (`bloom_per_shot`, `max_bloom`) settles only once the gun
  has rested `spray_reset`, never between two shots, so a new gun's bloom is
  what a held trigger really costs it (`gun_bench.tscn -- --spread`).
  What only the player sees is the controller's job and view only: recoil
  reaching the view over a few frames and settling back
  (`PlayerController._update_recoil`), the view widening with speed
  (`speed_fov`) and dipping on a landing (`land_dip`). A semi-auto keeps a
  pull made just before it is ready (`Gun.press_buffer`); that is simulated,
  so it is in `Gun`, from the command. Handling is simulated the same way
  (DESIGN.md "Handling"): moving widens a gun's spread by its
  `move_spread_deg` times the share of sprint speed on the ground
  (`Gun.move_share`; out of a slide it counts only `Gun.slide_spread_mult`,
  0.65, of itself: the slide shot rewards moving in), aiming tightens it over the gun's `ads_time`
  (`Gun.aim_in`), not at once, and you never shoot while sprinting: a held
  trigger or aim slows you to a walk, and a gun fires only
  `Actor.sprint_out_time` after the sprint ends (`Actor.sprint_recover`),
  keeping a pull made meanwhile. V with a gun in hand kicks (the body's own
  fists' kick, `Gun._kick`, see melee.md): it cuts a reload off with its
  rounds unloaded, holds the gun (no aim, no shot) through the windup, and
  frees it the moment the kick lands. Light guns are quick and steady on the
  move; a DMR is slow to aim and wild on the run.
  Feedback is view only (DESIGN.md "Feedback"): every gun has a voice of
  its own (the item's `shot_sound`, one of `Sfx.GUN_VOICES`, never shared;
  a test checks it) that fits what it is: the everyday guns are ballistic
  (a crack, the action, a low punch, the cycle), the heavy weapons energy
  (a charged snap, a zap or plasma, crackle). They are made by
  `assets/sounds/weapons/make_weapon_sounds.py` (no credit needed;
  short rings and short echoes, Caleb's feedback: never a bell, never a
  long echo). Under each ballistic gun lies a real one of its kind, recorded
  close (`bark`, CC0, the cuts in `assets/sounds/weapons/recorded/`): it
  carries the middle, 500 to 2,000 Hz, that code leaves thin and small
  speakers need. Each voice has takes for the open, a passage, a room, a
  hall (`Sfx.PLACES`) and far off. A louder take is trimmed in
  `Sfx.GUN_VOICES`, so fuller never means louder.
  `Sfx.shot` plays your own the tick it fires, flat, and anyone else's
  where it went off: the takes of the place round it (`Sfx.place_at`: a look
  up and, under a roof, six across, trusted `PLACE_TRUST` seconds a shooter,
  so a new kind of place adds takes, never a look a shot), past
  `Sfx.FAR_FROM` giving way to the far take after the sound's travel time.
  Spent cases are heard landing (`Sfx.case_fell`, from the bounce `ShotFx`
  draws, so sound and brass agree): each kind of case on hard ground, metal,
  wood or soft ground (`StruckGround.of`), only within `CASE_REACH` and
  `CASES_A_SECOND` a second for all guns together, scaled by the sound
  detail; no ground under it, no sound. A new `casing` needs its takes.
  A rail's charge and a rotary gun's spin are heard from the gun's state
  (`ActorSkin._update_weapon_hum`), a draw as the hand takes the weapon,
  all heard out to `Gun.SHOT_REACH`, a round
  passing close is heard going by (`Sfx.pass_by`), a round leaves a puff
  and a wall a mark for a few seconds (`ShotFx.impact`, the mark at most
  `Fx.MAX_MARKS`; `Combat.trace` gives the face's `normal`), the hit marker and its sound
  tell a head, plates soaking it (`DamageInfo.armored`, set by
  `HealthComponent`), plates breaking (`armor_broke`) and a kill apart
  (`Hud.HitMarker.kind_of`; online they ride `NetSession._hit_feedback`),
  and a round jolts the view (`PlayerController.bullet_flinch`), never the
  aim. Each of your own shots punches the view too, never the aim: a small
  roll to a random side (`shot_roll_deg`) and the eyes pushed back along
  the view (`shot_push`), scaled by the gun's model kick and gone within a
  quarter second (`PlayerController._update_punch`, a stiff spring stepped
  in short slices), the same in both views (half-strength roll/push kept in 1P
  ADS too so aimed shots still kick without leaving the sight line); dressed
  actors take render-rate spring recoil through `ActionPose.kick` instead of
  the legacy physics-tick `Gun._fire` model offset, so guns never jitter or
  slide inside the fist. `Gun.tick` leaves settled visual transforms alone.
  A residual model kick resets immediately on a dressed actor and eases
  back on a greybox actor. Cooldown, reload and charge still tick. A round on a body shows what
  it hit, from what every machine knows (`Gun.struck_kind`, passed to
  `ShotFx.impact` as `struck`, so the shooter sees it the moment it fires,
  before the server's hit marker): "flesh" a short dark spray out of the
  wound and a fainter one behind along the round, "plate" (armor still
  holding, and a plate really there) a cyan-white crack of sparks and grit,
  "cloth" (armor holding, but the round met the frame's cloth or bare suit,
  `ShotFx.struck_on`) a puff of fibre with no metal in it, "head" a hot flash with
  a ring of sparks and the spray (`ShotFx._body_impact`). A body that is
  hit lights round its rim for a moment (`character.gdshader`'s `flash`
  and `flash_color`), no longer whitening the whole model.
- Bullet weight (DESIGN.md "Bullet weight"): a placed hit that leaves no
  armor slows by `Actor.hit_slow_mult` for `hit_slow_time`, worked out on
  every machine from the hit mark the state already carries
  (`Actor.take_hit_mark`, called by `_on_health_damaged` on the authority
  and by `NetSession` as a newer mark arrives), so no new field or
  `PROTOCOL` change; a round in a "limb" zone does `Gun.LIMB_MULT`; a gun
  whose item has a "stagger_time" stat staggers a body it hits with no
  armor left (`Actor.stagger`, quiet), within `falloff_start` where it
  has one. Bots take all of it the same way. `tests/bullet_weight_tests.gd`.
- A round is judged from the eyes but leaves the barrel (`Gun.barrel_stop`):
  when the world stands between the barrel and where the eyes' ray lands,
  within `BARREL_CHECK` (8 m), the round strikes that wall instead, so
  eyes over cover never shoot while the gun is still behind it. The barrel
  is a fixed spot from the eyes in the aim's frame (`BARREL_HIP`, up at the
  eye when aimed `BARREL_AIMED`), never read off the model, so a server
  with no models, every client and every bot judge it the same; checked
  on the first leg of a trace only, hitscan rounds only. The crosshair
  probes it too and turns amber with each blade broken ("blocked"), drawn
  on the visor glass with a helmet on, never a new overlay. Who shot you is not shown: that is the tactical visor's job.
  Check by eye with `visual_check.tscn -- <dir> --impacts-only`.
- A gun's moving parts (`core/visual/gun_action.gd`, owned by
  `WeaponArm.gun_action`, view only): read off the gun's clock
  (`Gun.since_fire`), its rounds and its reload, so they never change a fire
  rate. A slide or a bolt goes back and home inside the gun's own firing gap
  (`cycle`, `cycle_share`) and stays back on an empty magazine until a
  reload lets it home (never on a battery gun); a pump is drawn and pushed
  home by the off hand on the beats the shotgun's shot is heard at
  (`pump_beats`), throwing its case then, not as it fires ("worked" in
  `ShotFx.FAMILIES`); a revolver's hammer falls, then is cocked as the
  cylinder turns (`cock_beats`); every trigger is pulled. The parts are found
  by the names our Blender guns give them: "Slide" (with "Iron*" and "Line*"
  on it; "Crown", the barrel's mouth, is drawn out into the gap), "Bolt",
  "ChargeHandle*", "Pump" (with "Strip*", "UnderRail", the "ForeGrip" marker
  and a fitted grip), "Cylinder*", "Hammer*", "TriggerBlade". A new gun that
  uses those names works by itself; one without them stays still. Put away,
  every part goes back to its rest. Check by eye with
  `visual_check.tscn -- <dir> --gun-action-only`.
- When each part of a reload happens is one timetable
  (`core/combat/reload_cues.gd`), read by the hand (`ReloadMotion`), the
  moving parts and the sounds, so they cannot drift apart: change a moment
  there, never in one of them. `Gun.tick` plays "reload_<kind>_<step>" as the
  reload passes each step and emits `Gun.reload_step`; a reload cut off is
  heard no further. The kinds (`ReloadCues.KINDS`, by `Gun.fx`): pistol, smg,
  rifle, marksman, shotgun, revolver, heavy, cell (a battery's: cell out,
  cell in, nothing racked). A reload's length and what it
  loads are the gun's alone.
- Firing effects (`core/fx/shot_fx.gd`, view only, nothing on a headless
  server): every gun belongs to one effect family, named by its item's
  "fx" stat (`Gun.fx`, "rifle" when unset; `ShotFx.FAMILIES`: rifle, smg,
  pistol, marksman, shotgun, hand_cannon, rail, pulse, cell, launcher, mortar,
  flak).
  The family sets the muzzle flash's shape and size, its glow and light,
  the smoke, the spent case thrown out, the tracer (its width, length and
  speed: a tracer flies from the muzzle to where the round stopped, the
  hit itself still hitscan and judged from the eyes) and what a round does
  where it lands ("dust", "plasma", "arc", "rail"). A new gun picks a
  family as data; a new family is a new entry, never new effect code.
  Everyday guns flash in powder's yellow, energy families in the gun's own
  `tracer_color`. A suppressed gun (`quiet`) shows no flash, light or
  tracer, only a wisp of smoke and its case.
  The solid pieces are modelled in Blender (`tools/blender/fx/build_fx.py`,
  in `assets/weapons/verge/fx/`): the flash shapes (star, cone, brake and
  ring, drawn by `shot_flash.gdshader` from their UVs), the spent cases
  (rifle, pistol, shotgun shell, the Rail Lance's glowing cell), the
  Helion's rocket, the Arc Mortar's charge and the rail slug
  (`ShotFx.round_model`, on `Gun.Round`). The rest is shaders on plain
  quads: `shot_streak` (tracers, beams, sparks), `shot_glow` and
  `shot_smoke`.
  One view, one code path: every effect starts at `Gun.muzzle_point` (the
  case at `Gun.ejection_point`), where the gun is drawn in whichever view,
  and is drawn in the world, so first and third person show the same
  flash, smoke, case and tracer.
  Cheap at scale: one `ShotFx` node a world, a few layers each drawn as
  one `MultiMesh` however many shots are live, stepped and written once a
  frame; nothing is made or freed a shot, and each layer has a cap
  (`ShotFx.CAPS`, a new particle replacing a live one past it). Past
  `FLASH_RANGE` a flash is only its glow, held a few pixels across so a
  far fight still shows; smoke, cases and impacts are made only within
  `SMOKE_RANGE`, `CASING_RANGE` and `IMPACT_RANGE` of the camera; at most
  `LIGHTS` flash lights burn at once, without shadows, the camera holder's
  own shot always getting one. `tests/shot_fx_tests.gd` holds these;
  check by eye with `visual_check.tscn -- <dir> --shots-only` (each family
  firing on the Test Range, first and third person and from the side;
  `--against <tag>` makes a before-and-after sheet).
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
- Ground hits (`ShotFx._ground_hit`, view only): a round breaks the world up
  as what it is made of. `StruckGround.of` names what was struck, one of
  `StruckGround.KINDS` (hard, dirt, snow, soft, wood, metal, ice), and the
  colour of its dust; `Sfx.impact_voice` asks the same, so a hit always
  sounds like it looks. It is read from the body itself: a "struck" meta, a
  vehicle or `SolidProp`, the open ground (`WorldDef.footstep_ground` and
  `ground_dust`, a planet's `PlanetType.dust`; bare ice by `surface_grip`),
  else the material drawn there (`Look.surface` leaves its name on each).
  So a map built from `Look.surface` needs nothing; collision whose look is
  drawn elsewhere sets the "struck" meta if it is not stone. A new entry in
  `Look.SURFACES` needs one in `StruckGround.SURFACES` (a test holds it).
  `ShotFx.HITS` is the tuning table: each kind's plume, bits, sparks and
  hole. A gun family's "hit" scales it (a pellet 0.6, the Longshot 1.5).
  Plasma, arc and rail rounds throw up the same ground but leave a burn.
  The dust is lit (`shot_dust`), so snow is white by day and dark at night.
  Holes (`ShotFx.Holes`, `shot_mark`) are one `MultiMesh`, at most
  `MOST_MARKS`, each lying `MARK_LIFE` seconds; none is left on anything that
  moves. Only `FULL_HITS` near hits a frame are drawn in full, the rest are
  a puff and a hole; bits are made within `BIT_RANGE`, and a hit past
  `SMOKE_RANGE` is one larger puff. `tests/ground_hits_tests.gd` holds
  these; look with `visual_check.tscn -- <dir> --ground-hits-only`
  (`--tag`, `--against`, `--kinds`, `--fx`).
- Explosions (`ShotFx.blast`, view only: rockets, arc charges, and vehicles
  going up through `ShotFx.wreck`) are filmed, not dots or a swelling ball.
  A blast is one card playing the "burst" sheet (fire in the gun's own
  colour, rolling up into dark smoke), a flash, a light and sparks; within
  `IMPACT_RANGE` also the billows left hanging and, if there is ground close
  under it, dust rolling out along it in that ground's colour
  (`StruckGround`), clods and a scorch, and on loose ground (`LOOSE`) spikes
  of earth. Its fire opens to about the splash radius, so it still shows
  where it hurt, and it has thinned enough to see through within about two
  seconds. A flak shell
  (`ShotFx.flak`) is a smaller, harder one: splinters thrown mostly on ahead
  and dark puffs left hanging, seen from across the map. Never add `Fx.burst` to one: that is the old ball, kept for small
  magic-like pops (chips, relics, coins).
  The pictures (`assets/textures/fx`, `ShotFx.book`) are gas simulations
  drawn by `tools/blast_sheets/build_sheets.py` (about five minutes for all
  four): "burst", "shell", "dirt" and sixteen still smoke billows, "puff".
  A texel holds light from above, light from the right, heat and cover, and
  `blast_book.gdshaderinc` turns that into lit smoke and coloured fire, so
  one sheet serves every colour, world and time of day. All smoke `ShotFx`
  draws uses "puff"; what hangs after a blast is lit by the world
  (`shot_billow`), a muzzle's wisp is not (`shot_smoke`). They are layers
  like the rest (`CAPS`), so a blast makes no node. `tests/blast_tests.gd`
  holds these; look with `visual_check.tscn -- <dir> --blasts-only`
  (`--tag`, `--against`, `--what`, `--film`).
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
