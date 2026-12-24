# Audio

Rules for the game's sound: footsteps, engines, each world's ambience and
the music. These are part of the rules in `CLAUDE.md` that must not be
broken; change this file in the same PR as the code. (Gun sounds are in
`guns-and-feel.md`.)

- All sound is view only. `Sfx` (`core/fx/sfx.gd`) does nothing on a
  headless server, and nothing here ever changes the simulation. Sound reads
  only what every client already has (positions, speeds, who rides what),
  so everyone hears the same thing.
- Files. The world's sounds live in `assets/sounds/world/` and are made by
  `make_world_sounds.py` there: footsteps and engine loops cut from Kenney's
  CC0 packs, the combat, looting and screen voices layered from them
  (`VOICES`: a few takes each, `<voice>_N.ogg`, listed in
  `Sfx.WORLD_VOICES`; one named like a synthesized voice replaces it), the
  cold wind, the tyre squeal and the plaza's music made from code (CC0),
  and the hits layered for punch (see Punch, below). Each
  is optional in code: a checkout without one goes without it. A new file is
  recorded in `assets/LICENSES.md` (CC0, or a royalty-free license that
  needs no credit, Caleb's call). The Sonniss clips of `assets/sounds/`
  stay out of the public repository (`assets/sounds/README.md`).
- Footsteps (`Footsteps`, `core/fx/footsteps.gd`). `Sfx` hangs one on every
  `Actor` as it enters the tree (`Sfx._on_node_added`), so nothing in
  `Actor`, `ActorSkin` or `Look` knows about it. A step comes from how far
  the body really moved on the ground (`step_length` by speed), never from
  its animation, so remote players, thinned far bots and your own body step
  alike. No steps in the air, sliding, riding or dead; a landing after
  `land_after` seconds in the air is a heavier step.
- The ground a step sounds like (`Footsteps.ground_for`): a collider with a
  "footstep" meta is that (one of `Sfx.STEP_GROUNDS`: hard, dirt, snow,
  soft, wood); the open ground (`Terrain`) is `WorldDef.footstep_ground`,
  which is "hard" where the ground is ice (`surface_grip` under half), else
  the world's `footsteps`, else its planet's (`PlanetType.footsteps`);
  anything else built is "hard". A map that wants metal or wood decks to
  sound so sets the meta on the body; `core/` never names a world.
- Armor in a step. The frame worn is laid over the ground's sound
  (`Footsteps.frame_worn`, `_play_frame`): a voice by its look
  (`FRAME_VOICES`: webbing, plates, heavy, scrap, lacquer, quilt, shell), so
  a Ronin clacks and a parka brushes, and by its weight (`FRAME_STEP`) how
  loud that voice is, a little more of the step itself and a lower pitch.
  An enemy whose look comes in plates sounds of those. It shares its step's
  place in the budget, is lost past `frame_reach` of the step's reach, and
  its player is made at the first step in a frame. A new frame look needs a
  `FRAME_VOICES` row (a test checks it). Putting a frame on or taking it off
  plays "armor_on_<weight>" or "armor_off" (`FrameDrawIn`, rules in
  `gear.md`). All are made by `assets/sounds/world/make_wear_sounds.py`.
- Engines (`EngineSound`, `core/fx/engine_sound.gd`). `Sfx` hangs one on
  every vehicle the same way, so `vehicle.gd` has no sound code. It runs
  only while the machine has a rider, pitched and louder with `speed`
  against `max_speed` (`voice`), one loop per kind (`kind_of`: "ground",
  "hover", "air"; an airship's deep and far). An empty machine is silent.
- Tyres and landings. `EngineSound` also squeals the tyres of a ridden
  ground machine on a slide (`skid_share`: `slip` past `skid_from` at
  `skid_speed` or more, and always in a handbrake drift; a hover's slide is
  silent) and thumps it down after `land_after` seconds in the air
  (`landed`, from `airborne_time`). Both read only what every client
  simulates.
- A body going down. `Footsteps` plays "death" where the body falls, on
  the edge of `Actor.is_dead` (a body already dead when it came in is
  silent), heard half again as far as its steps.
- Rounds striking (`Sfx.impact`, called beside `Fx.impact` in
  `Gun._trace_shot`): a body is "impact_flesh", or "impact_plate" and
  "impact_pad" while its armor holds, by what of it the round met
  (`ShotFx.struck_on`); armor giving way is "plate_break" from the body and
  "armor_lost" in the wearer's own ears (`PlateWear`), the four made by
  `assets/sounds/world/make_armor_sounds.py`; anything else sounds like
  its ground (`Sfx.impact_voice`, through `StruckGround.of`, which the
  look of the hit asks too, and `Sfx.IMPACT_BY_GROUND`; steel rings, wood
  thunks). They share
  `Sfx.IMPACTS_A_SECOND` a second and `IMPACT_REACH`, both scaled by the
  sound detail, so a big fight costs no more than a small one.
- Blades landing (`MeleeWeapon._contact`): a clean blow plays
  "melee_hit", "melee_armor" (on plates) or "melee_heavy" where it lands,
  heard by everyone near (the striker's in their ears).
- Swings. Each kind of melee weapon cuts the air with its own voice
  (`swing_voice`): "swing_knife", "swing_blade", "swing_katana",
  "swing_axe", "swing_spear", "swing_hammer", four takes each, made by
  `assets/sounds/world/make_swing_sounds.py` from code and this folder's own
  takes: the lighter the weapon the higher and shorter. Bare fists keep
  "swing". Each take is loudest about when its weapon's blow lands, so a
  change to a light's timing means retiming it there.
- Punch. Every sound of a blow landing ("melee_hit", "melee_heavy",
  "melee_armor", "block", "parry", "hurt", "impact_flesh", "slam") is built
  by `make_world_sounds.py melee` (`PUNCH`) from layers lined up on one
  instant: a few milliseconds of bright crack (made in code), the detail
  of what struck what and a punch's thud (Kenney's CC0 packs), a sine
  falling fast in pitch for the weight and, on a heavy, a bone crunch. Its
  loudest moment is in the first few milliseconds, never later, because
  it plays on the frame of contact (with the hitstop) and a peak that
  comes late reads as lag. They are kept at 44.1 kHz so the crack keeps
  its edge. A new hit sound follows the same recipe.
- Looting, banking and signing out. NetSession plays "loot" for a
  "Looted " notice online; the wrist (`Hud.notice_sound`) plays "bank" for
  "Banked ", "sign_out_start" for "Signing out" and "sign_out_cancel" for
  "Sign-out cancelled", solo and online alike (the notices reach the
  client through `NetSession._notice`). A finished sign-out chimes
  "sign_out_done" as `Main` takes the result (`_sign_out_sound`). A sound
  keyed to a notice's words must keep the words in step with `raid.gd`.
- Screens. Every `BaseButton` taps "ui_tap" when pressed (`Sfx._on_node_added`),
  the phone plays "phone_open" and "phone_close" (`Phone._set_open`), and
  the watch plays "watch_up", "watch_down", "watch_tick" as the focus
  moves and "watch_open" as an icon opens, from what changed since the
  last frame (`PlayerController.watch_sound`), however it changed.
- Portals (`PortalSound`, `core/fx/portal_sound.gd`). `Sfx` hangs one on
  every squad portal the same way, so `portal.gd` has no sound code. From
  the ring's age and how far it is unfolded: "portal_open" timed so it
  blooms as the ring is fully open (at the end of the countdown for one out
  of a world), "portal_hum" that rises with it (over a sign-out's countdown
  it winds up), "portal_close" as it folds, and "portal_snap" when it is
  taken away before folding (a sign-out called off, another opened in its
  place; never when the whole place goes). Everyone near hears them. The
  portals that always stand open have only the hum, hung where they are
  built (`PortalSound.standing`): the base's door, faint, and the
  Concourse's gates, deeper. Going through any portal plays
  "portal_through" flat in your own ears, from `Main._plunge`, and falls
  away into the lane's rush. Nothing tells a client that someone else went
  through, so that has no sound for others. The files are made from code by
  `make_portal_sounds.py`; the moments they peak on (`BLOOM`, `THROUGH`,
  `FOLD` there) go with `PortalSound.OPEN_LEAD`, `Main.through_time` and
  `Portal.fold_time`, so change them together.
- Emotes. Most are silent (Caleb's call: a sound on every gesture is too
  much). `Footsteps` plays the cheer's claps ("emote_cheer") from the body
  as it starts (`Footsteps.emote_sound`, read from the held
  `ActorCommand.emote` every client has), and the dance's beat
  ("emote_dance", a loop from the wrist's little speaker) for as long as
  the dance goes on. Both are kept low, and heard only within the body's
  step reach.
- The Concourse's crowd. Its people are `Actor`s, so they step like anyone.
  `PlazaLocals` also plays the crowd's murmur ("crowd_murmur", flat),
  louder the more people stand within `murmur_range` of you
  (`murmur_level`), counted in the same pass that thins the far ones, so it
  adds no scan of its own; silent with nobody near.
- Ambience is a `Soundscape` (`core/fx/soundscape.gd`) a map adds where
  `Look` is on, tuned by its vars: the rumble and wind loops it plays
  (`rumble_sound`, `wind_sound`), far gunfire, booms, `accents` (sounds of
  the place now and then, such as Frostline's ice groaning) and `shelter`
  (under cover the wind drops and the rumble rises). Ashfront's is the war
  past the rim; Frostline's is the cold wind, the Engine's hum (louder
  inside the Engine) and the ice.
- Between places the lane between worlds (`TitleBackdrop._start_beds`)
  plays the rush of the lane and the destination's wind, rain or snow wind
  (from its planet's weather) and, where anyone may fight, its war rumble,
  swelling as the trip runs and again as it jumps, from `Sfx`'s loops; it
  stops (`hush`) when the lane goes.
- Music. `Sfx.music(track)` fades to `music_<track>.ogg` (or out, for "")
  on its own bus (`GameSettings.MUSIC_BUS`, made by `music_bus`), turned by
  the phone's Music setting (`music_volume`, 80% by default) under the main
  Volume; at full it plays at `Sfx.MUSIC_DB`. The same
  track again plays on where it is. A world picks its track with
  `WorldDef.music`, `Raid._setup` asks for it, and the start screen and
  the home base play "plaza". The Concourse's plays on and on. A war
  world's is a piece played through once now and then (`WorldDef.music_gap`,
  Caleb's call), so the fight is what you hear most of the time: first
  after `Sfx.MUSIC_FIRST`, then again a gap after each play ends
  (`Sfx.music_wait`). Ashfront's is grim (low brass, far war drums, a
  lone lament), Frostline's sparse and icy (thin high air, falling glass
  bells); both are made from code (`WORLD_PIECES`, not looped).
- Kept light on a laptop. `Sfx.sound_detail` is the War scenery setting's
  share (the Low and Lowest presets turn it down). Past a body's `reach` or
  an engine's, nothing is done but one distance check. The bodies in
  earshot share `Sfx.STEPS_A_SECOND` steps a second (`Sfx.take_step`; your
  own never ask), at most `Sfx.engines_at_once` engines run together (yours
  always does), and both reaches, far gunfire and accents shrink with the
  detail. A new per-body sound needs the same treatment.
- Checks: `tests/audio_tests.gd`, `tests/frame_sound_tests.gd`, `tests/portal_sound_tests.gd`.
