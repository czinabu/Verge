# Camera and views

Rules for the camera, first and third person, the head and eyes, what is drawn between ticks, picture quality settings. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- The camera never changes view on its own. First/third-person switches only
  when the player presses the toggle (playtest feedback). The one exception:
  getting on a vehicle uses a separate riding view (third-person by default),
  and getting off restores the on-foot view. The on-foot view goes with you
  from place to place and life to life (`Main._view_mode`, read from the
  controller each frame and given to each new one), so a trip never
  switches it back to first person. The phone never moves the
  third-person camera (Caleb's call, replacing the old reading view and
  zoom): its screen rises beside the character as a hologram
  (`Phone.HoloScreen`, see `ui-phone-watch.md`), so the world stays in view.
  The one time it moves for the phone is the Mirror app's dressing room
  (`PlayerController.dressing_room`): it swings round in front of the
  character, turned by a drag, and back when the app goes.
  In first person the eyes drop to the phone while it is out
  (`phone_view_pitch`, from when the hand is at the pocket, `phone_look_from`; less with the mirror up), the view only: `pitch`
  and the aim stay put, and the view zooms in on it like aiming down sights
  until the phone stands `phone_zoom` of the view's height, whatever the
  field of view setting, with all of it kept in frame (`phone_fit_fov`,
  Caleb's pick so the screen reads; not with the mirror up). While a
  view setting's slider is dragged on the phone (`GameSettings.SCHEMA`'s "preview")
  all of that lets go (`PlayerController.phone_preview`) so the change is
  seen live, and the slider follows the mouse's motion. The Mirror app
  keeps the phone up, its screen thrown beside your reflection as the
  third-person dressing room has it (Caleb's comparison of the two views);
  its "Put the phone down" button lowers it (`Phone.mirror_lowered`, `held`)
  so the mirror shows the whole kit, and a click, right click or Esc brings
  it up.
  The third-person camera stands over the right shoulder
  (`PlayerController.shoulder`) and, aiming, moves in and further out
  over it (`shoulder_aim`), so the head never sits on the sight line;
  both fade in as it leaves the eyes, so a view switch glides. It never
  ends inside anything solid (Caleb's playtest: it went into walls, one
  frame black): its way out is swept as a ball (`camera_radius`,
  `PlayerController.clear_run`) from inside the body's own collision up to
  the eyes, out to the shoulder, then back, so a lintel or low ceiling over
  the head stops it too. A sweep that starts inside something gets nowhere
  (Jolt's `cast_motion` answers 1 for a shape that starts overlapping,
  which sent the camera straight through), and each one stops a hair short
  of the touch (`CLEAR_SKIN`) so the next starts clear. A wall pulls it in
  at once, sideways and back; it eases out again (`wall_ease`, no faster
  than `wall_return`). Pressed in close to the body it stays a third-person
  view (a wall never turns it into first person or the sight view): the
  own body fades out of it (`close_fade_from` to `close_fade_to`, measured
  to the drawn head and spine, since flight lays the body out ahead of the
  eyes) and the head leaves the view as in first person, view only. A
  capture's chase camera stands where `PlayerController.clear_spot` lets
  it. Check with `camera_walls_tests.gd` and
  `visual_check.tscn -- <dir> --camera-walls-only` (walking, strafing,
  backing and flying along and into a wall and under a lintel; it prints
  the frames inside a wall or black, which must be 0). Riding frames a bigger vehicle from
  further back (`ride_scale`). Check with
  `visual_check.tscn -- <dir> --camera-only`.
- The head looks where its owner aims (Caleb's call, so others see where
  you look): `Locomotion._look_pose` turns the neck and head onto
  `Actor.get_aim_dir()` from whatever pose the body is in, no further than
  `look_reach` side to side from the chest and `look_up` back or
  `look_down` down from it (measured in the chest's frame, so a body laid
  out in flight lifts its head rather than folding it back), and gives
  way to the phone. View only, the
  same body in both views; first person's eyes simply ride the turned head.
- Flight moves the first-person camera a little (the rigs' style pass,
  Caleb's call): the view rolls with a third of the wings' bank and a
  quarter of a skate's carve, sways with the skate's strides, jolts as a
  jetpack boost lights and rumbles while it runs
  (`PlayerController._update_flight_motion`, `flight_bank_roll`,
  `skate_carve_roll`, `boost_rumble_deg`), read from the skin
  (`ActorSkin.flight_bank`, `skate_carve`, `stride_phase`, `boost_push`).
  Camera only and first person only (`_eyes_weight`): the body is the same
  in both views and third person sees it roll. It also leans with the
  turn the body leads into in a hover or skate (`ActorSkin.flight_lean`,
  `flight_lean_roll`), and the eyes bob on a spring stepped in short
  slices (`_update_flight_bob`: sunk by a hard push up, `flight_bob_gain`
  up to `flight_bob_max`, a hover's slow breath `hover_bob`, a skate's
  stride `skate_bob`). The phone's "Camera motion
  in flight" slider (`GameSettings.flight_camera_motion`) scales it, down
  to none.
- A ground roll in first person: the view stays level and never tumbles,
  but the eyes cannot ride the drawn head, which goes through the body. They
  go ahead of the body through the leap (`PlayerController.roll_eyes_in`),
  duck to `roll_eyes_up` for the tumble (`roll_eyes_duck`), rise again
  before the body does (`roll_eyes_rise`) and only then draw back into the
  head (`roll_eyes_out`). That order matters: moved ahead or back while low,
  they pass through the gun held at the chest. They stay `roll_eyes_clear`
  ahead of the drawn head, and a ray against the world stops them short of a
  wall (`_open_way`). View only: shots and blows still come from the actor.
- Pace feel (`tests/camera_pace_tests.gd`): the third-person camera eases
  back `sprint_pullback` m in a ground sprint and `boost_pullback` m in a
  boosted flight (`_update_pullback`, none aimed, riding or down); first
  person bobs the head `walk_bob` m at a sprint, locked to ground covered
  (`_update_walk_bob`), still in the air, aimed or in a vehicle, and a
  landing nods the pitch a little on top of the body's squat. The phone's
  "Head bob and landing nod" slider (`GameSettings.head_bob`, View tab)
  scales the bob and the nod, off by default (it moves the head against
  the carried gun and watch, which `camera_tests` keeps still on the run);
  the pull-back is a framing
  change and stays.
- The watch's flight hologram (`FlightHolo`, `core/ui/flight_holo.gd`,
  mounted by `Hud.Wrist._mount_flight_holo`): first person only, while
  flying (`FlightHolo.flying`: in the air or skating with a working rig),
  not with the phone out, the card up or the sights up, and only with the
  phone's "Flight hologram" toggle (`GameSettings.flight_hologram`). It
  is your own body, never a second model or pose: the skin's one-piece
  mesh (`ActorSkin.shadow_copy`) drawn once more on the same skeleton, and
  the rig and helmet (`holo_pieces`) merged into one mesh whose pieces are
  put where their originals are each frame (`_merge`, at most
  `MOST_PIECES`), all carried into the small figure by the shader's
  `to_holo` (`flight_holo.gdshader`). With the strokes that is three draws
  a frame; keep it so. Its depth is squeezed up to the eye, nearer always
  greater, so it stands before the world and still hides its own far side.
  It is the watch's projection (Caleb's call): a faint beam runs to it from
  the watch on the wrist (`Wrist.watch_position`; no watch, no
  hologram), and since the wrist is out of view while flying it stands
  `ahead` of the eyes at a share of the screen (`corner`) worked
  out from the field of view. It is seen from behind, so a turn right
  leans right, from `view_down` above and `view_side` round, faced from
  the eyes to where it stands so its ring lies level. It stands left of the
  middle, a little under it (Caleb's ask): clear of the visor's minimap in
  the top left corner and the vitals in the bottom left. Its readouts
  (`readouts`) have no numbers, since the visor has those: the rig in its
  heat's colour (`Hud.heat_color`), a plate for the ground that rises to
  the feet as you come down (`plate_depth`, red on `Hud.landing_warning`)
  and an arrow where the body is really going. Every stroke is
  laid over a wider dark edge (`outline`, `outline_alpha`; all the edges
  first, then the strokes, in the same draw) and the body has a dark core
  with a bright rim, so it reads on bright sand and snow, the Dune Sea's
  glare included. The skin's `rig_marks` give the lit flames, `bones` the
  skeleton. Look at it with `--fp-flight-only --world range`.
- The very first frame is drawn right (Caleb's "broken first frame" on
  login): a `PlayerController` places its camera the moment it is made
  (`_ready` runs a zero step of `_process`), since a controller made after
  a frame's process step, as the scene Start changes to is, was otherwise
  drawn once from the base's floor through the plan table. Start's white
  flare stays up over the change of scene (`Start.OPENING_CURTAIN`, a layer
  under the window's root, which also hides the grey frame between the two
  scenes) and `Main._lift_opening` takes it away at the first process step
  with the view placed, all at once: no held or faded frames (a playtest
  read those as washed out).
  The first `_settle_frames` frames of a new controller start settled: the
  field of view, the eyes and the camera's distance take their targets
  (with the settings `Main._apply_settings` hands it just after) rather than
  easing in, and mouse motion is dropped, since capturing the mouse warps it
  and the jump arrived as a turn (playtest: the login's first frames swung
  and zoomed). Check with
  `visual_check.tscn -- <dir> --first-frame-only` and `opening_view_tests.gd`.
- Bodies are shown between physics ticks (Caleb plays at 144 Hz):
  `ShownMotion` (`core/visual/shown_motion.gd`, added by `Look` to every
  actor and vehicle it dresses, so a server has none) puts its parent
  where it is between its last two ticks for each drawn frame and back
  before the next tick (`SceneTree.physics_frame`), so the simulation
  never sees it; a jump (`JUMP`) is shown at once, and a thinned body or
  one drawn as a far copy (`ActorSkin.far`) is left alone. Setting a
  body's place tells every node under it (its whole skin), so a body
  already where it should be shown is never set again (about 2 ms a
  frame in a 120-bot Ashfront on Caleb's PC). A step up or down a curb or a
  stair, which the simulation takes in one tick, is shown as a rise on a
  spring (`STEP_PULL`; down, it sets off at once, `STEP_DOWN_KICK`, or a run
  down a flight is shown well over it), so the body, its weapon and both cameras climb
  together (`tests/ground_fit_tests.gd`). The player's own body turns with the mouse every frame
  (`PlayerController.LiveAim`, `ShownMotion.live_yaw`). A check of what
  is drawn reads it late in the frame or inside `skeleton_updated`, not
  after the next tick.
- First and third person differ only in where the camera is (Caleb's rule).
  Third person never shows more than the eyes see (Caleb's call): out in a
  world where gear is at stake, a hostile body the eyes have no line to
  (head, chest, hips or either side) fades out of the third-person view
  (`PlayerController.PeekFade`, `peek_rule_applies`), so peeking round a
  corner from over the shoulder gives nothing first person lacks. View only;
  squadmates and the dead are never faded. A body that stays hidden keeps
  the list of its drawn pieces between checks; a node added under it
  (`node_added`) has it found again, so nothing hung on it shows. A view
  that ends (every life makes a new controller, and a death is seen from
  outside even from first person) draws again whoever it had hidden
  (`PeekFade.release`), or they would go on shooting unseen.
  Both look at the one real body, posed by the same code and holding the
  same weapon in the same hand: first person puts the camera at the eyes
  (`ActorSkin.eye_point`, pulled back level by `GameSettings.eye_pullback`,
  which eases off as the view tips down while the eyes lean ahead,
  `PlayerController.look_down_lean`, so looking down sees the chest, never
  the shoulders from behind, and as the body leans off upright,
  `pullback_fade_tilt`: pulled back level from a body leaning into a hover,
  laid flat in a glide, knocked down, or rolling (`Chest` bone up vector and
  roll/knockdown gating), the camera sat in its back, the collar filling
  the view from inside and what stands up the back crossing it)
  from the head as drawn, in every pose (`ActorSkin._head_local`, the
  posed head; its steadying trails it by at most `eye_steady_reach`, the
  controller's easing by at most `eye_lag_reach`, and `head_posed` carries
  it on with the head posed after the camera was placed and refreshes 1P ADS
  to this frame's `sight_shown` so there is no 1-frame sight lag; no landing dip on
  top of the body's own squat), so the eyes never trail into the neck or
  the armor's collar (`camera_tests.gd`, `_check_eyes_stay_in_the_head`),
  and leaves out only the head (`ActorSkin.hide_head` moves it and what is
  worn on it to `Mirror.HEAD_LAYER`, which that camera culls; shadows and
  a mirror still see it). A station's own view (the bench's, a
  `WorldScreen`'s) stands about where the head is, so it leaves the head
  out the same way in either view (`PlayerController.screen_view_up`, its
  camera's `SCREEN_VIEW` meta; Caleb's feedback: it blocked the bench). Never build a first-person-only copy of the arms,
  a weapon or a prop, and never move anything in front of the camera for
  first person. Aiming down sights is a body animation, the same in both
  views (`ActionPose.ads`, eased by `ads_rate`, held off by `ActionPose.drawing`
  while the hand is still drawing from a holster): `WeaponArm._reach_sight`
  reaches the gun hand so the sight (`ActionPose.sight_local`: an optic's
  "Sight" marker, else the model's "IronSight", else the top of the model;
  a gun with no optic wears iron sights there, a rear notch and a lit
  front post, `Look._iron_sights`) sits on the line out of the model's eyes, `ActionPose.relief_for` in front
  of them (a sidearm out at arm's length, a long gun shouldered), and the
  off hand takes the "ForeGrip" (or cups a sidearm), sliding back along
  the gun where the arm cannot reach. A sight out of the gun arm's reach
  comes back toward the eye (`ActionPose.relief_now`, which first person
  follows; behind plain iron sights the first-person eye stays at least
  `PlayerController.iron_eye_min` back, so the rear notch is seen round
  the front post instead of cut by the near plane). Both wrists turn as the `aim_gun` clip holds the gun, turned
  with the aim (`WeaponArm._turn_to_aim`), so neither twists round it, and
  the shoulders take a stance (`ActionPose.ads_stance`: a long gun bladed,
  a sidearm squared up). Bone poses are only final inside the skeleton's
  `skeleton_updated`; a check of a posed bone reads it there. Guns tagged in
  `ads_hip_tags` (the Storm Cannon and the Arc Mortar) stay at the hip. First person then only
  settles the camera on the sight line as it comes up; never move the gun
  to the camera. Aimed on the move the body holds the gun still rather
  than the view being steadied (playtest feedback: the sight bounced):
  you walk at `Gun.ads_move_mult` and never sprint, the spine, shoulders
  and head follow the gait with a lag (`Locomotion.aim_still_time`), and the
  eyes the gun is brought to are steadied (`ActorSkin.eye_steady`, fully
  while aimed); measured in `ads_tests.gd` (`_check_on_the_move`). A view that follows the gun reads it where it was drawn
  (`ActionPose.sight_shown`, the hand's "shown_local" meta), never the hand
  node a physics tick parked (that was the range's ADS stutter). A weapon
  that takes no input on a tick stops aiming (`Weapon.drop_aim`). Each
  actor has one `ActionPose`
  (`core/visual/action_pose.gd`, a view-only child made by `ActionPose.of`):
  the melee reach and shoulder turn, the reload motion (brought in to the
  middle, where the eyes see it, `reload_reach`), the low ready, the
  drawing back of a held heavy and the easing back of a recovering blade,
  the gun brought up to the eye,
  the watch raise (from `ActorCommand.watch_up`), the phone hold
  (`ActionPose.phone`, from `ActorCommand.phone`, which `Locomotion` poses
  the body from) and the inspect key's look over (`ActionPose.inspect`,
  from the held flag `ActorCommand.inspect`: the item is held
  in front of the eyes the way its kind is looked over, `ActionPose.LOOKS`,
  see "Looking over what is in the hand" below, timed by each
  view from when it saw the flag; check with `visual_check.tscn -- <dir>
  --inspect-only`). `WeaponArm` and `ActorSkin` pose the model from it; a new
  hand or weapon animation goes there. Weapons are held, not floated
  (Caleb's call): the hand carries them, each by its own grip (Caleb's
  call), found on the model rather than tuned by hand. `Look._measure_hold`
  reads a gun's side outline for its trigger guard, the pistol grip behind
  it (its rake) and the fore end ("Grip", "Trigger", "ForeGrip" markers;
  a power weapon marks its grip in `_power_grip`); the fist's middle closes
  on the grip level with the trigger and the wrist bends to its rake
  (`WeaponArm._held_wrist`, `_bend_to_grip`). Whenever a gun is raised
  (aiming or shooting, not held low or reloading) the off hand supports it
  as in a real FPS hold (Caleb's references): under a long gun's fore end
  palm up, fingers up its side ("ForeGrip", found just under the fore end,
  `Look.FORE_CUP`), and wrapped round the shooting hand on a sidearm
  (`ActionPose.ads_cup`), thumb forward with the wrist in line with the
  forearm, the pistol held out in both hands; its wrist is turned by
  `WeaponArm._support_turn`.
  `Look._fit_hands` finds a melee handle (up to its guard or
  head), puts it through the fist and gives a two-handed weapon
  (`Look.is_two_handed`) its off hand's place: a hand below on a short
  handle, up the haft of a long one, which rests carried across the body
  (`WeaponArm.carry_point`). Check by eye with
  `visual_check.tscn -- <dir> --hands-only`. A one-handed weapon at rest is
  held ready, not left to the idle clip (Caleb's references): the arm
  reaches the hand to the lower right of the view and the weapon stands in
  the fist the way its hold says (`ActionPose.ready_holds`, picked by the
  last field of `Look.MELEE_MODELS`): a straight sword with the elbow bent,
  the fist by the hip and the point up toward a foe's face, a katana
  leaning in with the off hand under the weapon hand, a knife lying flat in
  a reverse grip. The empty hand beside a one-handed weapon hangs and swings
  with the walk out of a fight and is its clips' own in one
  (`WeaponArm.free_hand`); any other stays up as a guard
  (`ActionPose.off_guard`) through every swing and guard. On the ground
  the legs take a fighting stance while a blade is out (`Locomotion.fight`:
  knees bent, feet staggered standing still). Attacks start from the
  hold and ease back into it (`ActionPose.held_ready`). A blade lies along the closed fist
  and a gun held low turns with the wrist (`WeaponArm`); swings turn the
  arm through the technique's keys (`ActionPose.keyed_reach`, `elbow_pole`). Shots
  are judged from the eyes but drawn from the gun's "Muzzle" marker as it
  is shown (`Gun.muzzle_point`). Compare by eye with
  `visual_check.tscn -- <dir> --views-only [rows]` (`VIEW_MELEE=<item id>`
  picks the melee weapon), which also saves each shot full size under
  `views/`.
- Picture quality is settings and light shaders, never new art: edge
  smoothing is `GameSettings.anti_aliasing` (SMAA by default, MSAA on top
  as an option; never TAA, it smears motion), set on the main view by
  `GameSettings.apply_graphics`; world textures keep mipmaps (a test checks
  their `.import` files) and are filtered 16x. Far shapes out in a world get
  a thin outline from the depth buffer (`Look.edge_ink`,
  `assets/shaders/edge_ink.gdshader`, a quad the shader stretches over the
  camera, the same in both views), which MSAA leaves no depth for, so it is
  off in those modes (`GameSettings.ink_shown`). Both are on the phone's
  Settings, View tab. Compare by eye with `visual_check.tscn -- <dir>
  --graphics-only [--aa 0-4] [--ink 0|1]` and measure with the frame bench's
  `--aa` and `--ink`. For a slower graphics card the same tab offers
  Shadows (`GameSettings.SHADOWS`: High is the world as made), Render
  scale (FSR 1), Ambient occlusion, Bounce light (screen-space
  indirect light, `Look.bounce`, High only) and Fine smoke detail (the
  volumetric fog's grid, `FINE_SMOKE_GRID` against Godot's 64 by 64, set
  for the whole renderer in `apply_graphics`, High only); a world's sun and atmosphere take
  them through `GameSettings.fit_sun(sun, reach)` and `fit_atmosphere`,
  so set a sun's shadow reach only through `fit_sun`. View distance
  (`GameSettings.VIEW_DISTANCE`, Caleb's ask: a short view spoils it;
  High is each world as made, Ultra and Medium and Low either side) sets
  how far the player's camera reaches (`PlayerController._view_far`: the
  map's "view_far" meta or its planet's far land ring, "horizon_far" from
  `Planet.atmosphere`, by `view_far_for`), how far map props are drawn
  (`Look._limit_draw_distance` keeps each mesh's own reach in
  `Look.DRAW_BASE` and `fit_draw_distance` scales it, live) and mesh
  detail (`mesh_lod_threshold`). A map gives something a far reach of its
  own with a visibility range, which the setting scales too; compare by
  eye with `visual_check.tscn -- <dir> --sightlines-only [levels]`, which
  writes each shot's draw calls beside it.
- Light in the shade: an outdoor world's ambient comes from its sky
  picture (`Environment.AMBIENT_SOURCE_SKY`), blended with the mood's
  flat "ambient_color" by `Look.sky_fill` (a mood may set its own
  "sky_fill"), so shapes read in shadow and faces turned to a bright
  horizon are lit by it. It costs nothing new (the sky's radiance map is
  already drawn for reflections) and is on at every pick. Rooms
  (`Look.interior`) have no sky and keep a flat fill. The tone curve is
  `Look.tonemapper` (ACES; AgX was tried and greys the worlds out).
  Compare by eye with `visual_check.tscn -- <dir> --lighting-only
  [world ...]`: each spot with the old flat fill, the sky fill with bounce
  light, and that with AgX, side by side.
- The shipped game's renderer runs on a thread of its own
  (`rendering/driver/threads/thread_model.template` = Separate in
  `project.godot`, Caleb's call): the frame's drawing is handed over and
  the game goes on with its next tick. Only an export template has it
  (Godot's "template" feature): the dedicated server
  (`thread_model.dedicated_server`, listed first so it wins) and every run
  of the editor's program (tests, benches, dev runs) keep one thread,
  since headless Godot's stand-in renderer is not safe on a thread of its
  own (hundreds of errors a test run). Pass `--render-thread separate` to
  try it from the editor's program, as the benches do. On Caleb's PC the 120-bot bench went from 17.5 to
  22 fps, with about a tenth of the frames over 50 ms. Godot still calls
  it experimental, so Settings › View has "Render on its own thread"
  (`GameSettings.render_thread`, on by default): it takes hold at the
  next start, because Godot reads it from the project's settings override
  (`GameSettings.RENDER_THREAD_PATH`, `user://render_thread.cfg`, written
  by `save`, `GameSettings.RENDER_THREAD_KEY`) before it starts the
  renderer. `--render-thread safe` on the command line turns it off for
  one run. While it is on, anything that
  asks the renderer for something back stops the frame until it catches
  up, so nothing that runs every frame may (see "Waiting on the renderer"
  in `view-budget.md`). Godot logs a few "p_image.is_null()" errors from
  `_texture_2d_update` while starting and one "finalize" error at exit
  with it on. The [populated Concourse tour](../CONCOURSE_VERIFICATION.md)
  also reproduced an empty texture update during measurement at arrival.
- Laptops and low-end machines: one pick, Graphics quality
  (`GameSettings.GRAPHICS`: High, Medium, Low for laptops, Lowest), sets
  every performance row and the edge smoothing at once; changing one of
  them by hand reads Custom (`graphics_matching`), and the phone shows a
  pick's rows at once (`Phone._sync_setting_controls`, no redraw). High is
  the defaults. On the first launch on a graphics card
  (`GameSettings.detect_graphics`, once per card, kept in `graphics_card`)
  a laptop's built-in graphics starts on Low (the strongest of them on
  Medium), a software renderer on Lowest and the OpenGL fallback on Low
  (`graphics_for`); it only lowers untouched defaults, never settings the
  player chose. A saved pick (not Custom) takes the pick's rows as they are
  now when the settings load (`use_saved`), so a change to a pick reaches
  players already on it. Low's render scale is Auto (`RENDER_SCALE_AUTO`):
  `GameSettings.AutoScale` times the graphics card on the main view and
  every 1.5 s moves the scale a step between 100% and 50%
  (`AUTO_SCALES`, `AutoScale.next_step`) to keep it under `AUTO_TARGET_MS`,
  waiting 2 s after each change (it rebuilds the view's buffers); with no
  timing from the card (the OpenGL fallback) it stays on 67%. It reads the
  card's time one frame in `AutoScale.SAMPLE_EVERY`, since each read
  waits on the render thread (below). While the view draws no world (under
  the lane between places, `Main._draw_place`) it judges nothing. The glow
  around bright things (`bloom`, the atmosphere's glow) is a row of its
  own, off on Low and Lowest: about a seventh of a laptop-class frame.
  "Far battle scenery" (`war_scenery`, `WAR_SCENERY`) is one too: how
  much of a world's far, view-only war is shown (`war_share`: Full,
  Thinned on Low, Light on Lowest), read by each piece of it as it
  decides how much to show, so a change takes at once; see
  `marsh-and-ashfront.md`.
  A world's war mood (`Look.WarMood`) writes the sky only when it moved a
  visible step (`mood_moved`): any write to a sky material, even of the
  same value, has Godot redraw the sky's light map that frame. Every
  body part keeps levels of detail for far away (the bodies' import makes
  them; `SuitShape` makes them again for the suit it reshapes, and
  `laptop_frame_tests` checks the baked parts have them): without them a
  far body draws all its triangles, about a fifth of Ashfront's at Low.
  `HeadShape` makes them again for each face shape and haircut it builds
  (a few ms, once per cut and face). A merged vehicle (`Look.merge_pieces`
  with `lods`, over `LOD_FROM` triangles) gets them too, made once per
  shape (`_with_lods`): Ashfront's 21 parked vehicles went from about 330k
  triangles a frame to 23k. A window
  bigger than the screen it opens on is shrunk to
  fit (`fit_window_to_screen`). These are view only: a server, the
  simulation and first or third person are untouched. Compare the picks by
  eye and graphics card time with `visual_check.tscn -- <dir>
  --graphics-presets-only [world ...]`. The "Linux Client" export preset
  is the playtest build for Linux, built beside the Windows one.
- Thrown off a vehicle in a crash, the camera eases into a wide follow
  view of the body for as long as it is knocked down
  (`PlayerController._thrown_view`, `thrown_view_back`, `thrown_view_up`),
  pulled in only by world geometry (`Actor.LAYER_WORLD`), never by the
  machine it came off, then eases back to the normal view.
- In first person (`ActorSkin.worn_view`) your own body never takes the
  white hit flash (`ActorSkin._on_damaged`): the arms and knees under the
  eyes flashed into white and black shards across the view in a crash
  (playtest round 2). The HUD shows the hit. Sparks and crash debris keep
  clear of the eyes too (`Fx._past_eyes`, `docs/systems/vehicles.md`).

## Looking over what is in the hand

The inspect key (I), view only: nothing in the simulation reads it.

- `ActionPose.LOOKS` has a look per kind of item (`look_kind`: "long",
  "sidearm", "heavy", "slung" for a gun with its handle on top, "melee",
  "hand" for a toy vehicle): keys of [seconds,
  turn, middle from the eyes, off hand]. A new kind of item is a new entry
  there and in `LOOK_SIDES`. A gun is placed by the middle of its model
  (`model_box`), so a long one and a short one both sit in the view.
- A gun shows its left side held across the chest in both hands, then its
  right side stood up and rolled over by the forearm: the poses a wrist can
  do. Its magazine and action are checked in between (`CHECKS`,
  `ReloadCues.CHECK`), worked by the same `ReloadMotion` and `GunAction` as a
  reload and heard through `Gun.handling_sound`. It moves parts only: no
  round is loaded, lost or thrown.
- A blade is laid on the open off hand (`WeaponArm._under_blade`); a weapon
  carried by its haft stays in both hands.
- Tapped, the look plays once; tapped again, it stops. Held longer than
  `PlayerController.inspect_hold`, the item stays up and the mouse turns it
  between its two sides (`turn_inspected`) while the view stands still.
  Only the holder sees their own turning: the flag is all that is sent, and
  everyone else sees the look go round again until it goes off.
- The pose is the same in both views. Third person brings its camera in over
  the shoulder and turns it to the item (`inspect_distance`, `_face_item`),
  far enough out (`inspect_shoulder`) that the head never hides the item,
  and no nearer than `is_third_person` still counts as third person;
  where you aim stays with `yaw` and `pitch`.
- `InspectTag` is the hologram beside the item, for its holder only: name,
  kind and what is fitted. Numbers stay on the bench and the item cards.

Film it with `visual_check.tscn -- <dir> --inspect-only` (options in
`tests/visual/inspect.gd`); `tests/inspect_tests.gd` checks it.
