# Vehicles

Rules for vehicles, riding, seats, aircraft, drifting and toy vehicles on the watch. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- A vehicle nobody rides that has stood still for `rest_after_frames`
  frames stops posing its body (`Vehicle._at_rest`, view only): its lean
  and spring have settled, and a battle's parked machines would otherwise
  each be posed every frame. Any move or rider wakes it; a hover (it bobs)
  and an airship (it drifts) never rest. `Raid._tick_vehicles` finds which
  vehicles stand at their spots once a tick rather than scanning every
  spot for every vehicle. What a world starts with is rolled for every spot
  first and then put there (`Raid._spawn_map_vehicles`), at once on a server
  and one a step under the lane of a trip on your own (`smooth-trips.md`), so
  a spot can be empty for a few frames after `Raid.start`.
- A vehicle's model is dressed once by `Look._dress_vehicle`: each plain
  surface becomes a worn one wearing a gear finish by its material
  (`Look.vehicle_finish`, see "Gear finishes" in `gear.md`), so a vehicle's
  own materials should keep to the paint, trim and steel `VehicleModel`
  makes (rough 0.65 or more reads as plastic, metal 0.75 or more as bare
  steel). It then
  merges its still pieces into one mesh per material
  (`Look.merge_pieces(model, true)`): a parked bike is a few draws, not
  fifty. Pieces given a name of their own (thrusters, engines, the canopy)
  and anything under a child node (a walker's legs, an airship's weak
  spots) are left alone, so a part the vehicle moves or finds by name must
  be named or sit under its own node.
- A vehicle's body is posed in `Vehicle._pose_model`, view only, on every
  machine (a client poses vehicles the server moves the same way): every
  frame close to the camera, less often far off or out of frame, with its
  legs, bob, smoke and wheels (`view_steps`, `ViewBudget`,
  `docs/systems/view-budget.md`), from where it is and which way it points, never from the rider's
  keys: the lean into a turn comes from how fast the heading swings. On the
  ground it tips to the slope under its wheels (rays under each end, and
  each side for a wide body, `contact_span`; a bike only pitches and leans,
  a walker never follows the ground), read again only once it has moved and
  only within `ground_view_range` of the camera, never headless (tests set
  `pose_headless`). A spring (`spring_rate`, `pitch_per_accel`, `land_kick`)
  dips the nose under braking, squats under the throttle and thumps down on
  a landing, tipping about the wheel that stays down so no wheel sinks into
  the ground. The simulation (collision, the seat, hitboxes) never reads
  the pose; the seated riders follow it through the model
  (`tests/vehicle_pose_tests.gd`).
- Moving parts (`Vehicle._turn_parts`, view only, from the same pose):
  each wheel is a "Wheel..." node (`VehicleModel._wheel_set`, with its
  "radius" and, for the rover's front pair, "steers") whose "Spin" child
  (the steel spokes and hub, all that shows the turning) spins with
  `speed`; the round tyre, rim face and lit rings stay put, so its bounds
  never dip below the ground. Parts that turn with the steering hang on a
  pivot (`VehicleModel._pivot`: its "axis" and "share" of `steer_view`):
  the bike's fork, front wheel and bars ("Steer"), the hoverbike's bars and
  rudder fins ("Fin0", "Fin1"), the rover's wheel ("SteerWheel"). A pivot
  with "grips" carries the rider's hands: the riding pose reads
  `Vehicle.posed_grips()`, the item's `grip_points` turned with it. `Look`
  merges each wheel's and pivot's own pieces ("merge"), so a wheel is three
  draws and a pivot one a material: about 18 draws a bike, 25 a rover
  (`tests/vehicle_parts_tests.gd`). A fan's rotor ("Rotor...", merged the
  same way) spins about its hub at `rotor_idle_rate` turns a second while
  the machine runs, up to `rotor_speed_rate` more at top speed, each fan
  the other way from the one before.
- A bike or a hoverbike wears one of several bodies, picked by the item's
  `body` stat (`Vehicle.body`, `VehicleModel.BODIES`, the first when the
  item names none): bikes are "scrambler" (the Scrapper: a rat dirt bike,
  bare tube frame, knobbly tread on the spinning part of each wheel, a
  finned power drum, a caged lamp, a high pipe), "street" (the first
  Scrapper, beaked), "fighter" (a naked streetfighter round a glowing
  finned block) and "junker" (a café racer from salvage); hoverbikes are
  "ducted" (the Raider: one hull over two open fans whose rotors spin),
  "pontoon" (the first Raider), "manta" (a wide flat wing) and "lancer" (a
  needle nose and two engine nacelles). Caleb picked the Scrapper's and
  the Raider's; the rest are kept for new bikes, which are then only data.
  The Scrapper wears "enduro", our Blender-built off-road enduro with its own
  CC0 PBR materials (`assets/vehicles/verge/Verge_Scrapper.glb`, built by
  `tools/blender/vehicles/scrapper.py`).
  `Look` leaves its materials alone (the "own_look" meta), its front end
  ("Fork", cut out of the body by the tool) steers with the front wheel,
  and since its bars stand higher than the greybox bodies' it hands the
  vehicle its own grips (the model's "grip_points" meta, applied in
  `Vehicle.build_visual`, view only). Without the file it wears the
  scrambler. Every other body is built round the item's own seat, grips
  and pegs, so any bike's tuning can wear any of its model's bodies; a bike stands on its
  wheels and a hover hangs nothing below its cushion
  (`tests/vehicle_bodies_tests.gd`). About 20 draws a Scrapper, 18 a
  Raider.
  The Comet wears "racer", its own Blender model (`Verge_Comet.glb`, built by
  `tools/blender/vehicles/comet.py`; "street" without the file). The Blender
  bikes are put together by `VehicleModel._own_bike` and share their
  materials, part builder, plated shells and exporter in `tools/blender/vehicles/bikekit.py`:
  the next one is a script there, a file, and a few constants. A material's
  tint never reaches the `.glb`, so a colour is baked into the picture
  (`bikekit.py` `_paint`), and the exporter strips the colour profile Blender
  puts in a JPEG, which Godot cannot read.
- The Comet (`bike_comet`) is the road bike: the fastest machine on a road,
  a floor or a deck (30 m/s, boost 40) and slower than the Scrapper anywhere
  else. That is `rough_speed` (0.7): the share of its top speed left on a
  world's open ground (`Terrain`) away from its roads. A world says where its
  roads are with `WorldDef.on_road` (none by default; Ashfront's supply roads,
  `ROAD_REACH` either side of the middle). Only a machine with a
  `rough_speed` under 1 pays for the look down, one ray a tick while ridden.
  It turns wide (`turn_rate` 1.45), a bank over 25 degrees is a wall to it
  (`max_slope`), and it is found parked at Ashfront's strongpoints, never
  sold. A bike's capsule is as long as its `body_size` (2 m by default).
  `tests/bike_comet_tests.gd`; pictures: `visual_check.tscn -- <dir>
  --comet-only` (`--ride <id>` for another vehicle).
- The Outrider (`bike_outrider`, `model` "sidecar") is a bike and a tub on a
  third wheel, for two: 22 m/s, boost 27, 320 health, about 1.8 m wide. It
  never leans or puts a foot down like a "bike", but throws its riders in a
  crash like one (`throws_off`). Its Blender model (`Verge_Outrider.glb`,
  `tools/blender/vehicles/outrider.py`) has its origin midway between the bike
  and the tub, so the driver sits left of it, and its third wheel is
  `Wheel_Side`. Found at Ashfront's strongpoints, never sold.
  - The passenger's seat is a gunner's with a gun the machine carries: the
    seat's "arc" (degrees right of straight ahead, least and most: -20 to 90).
    The model's "GunMount" turns with their aim and the "Gun" on it tips
    (`Vehicle._pose_mount`, view only); the held `Gun` has no `visual`, its
    shots are drawn from the model's "Muzzle" (the "drawn_muzzle" meta), and
    the gunner's hands stay on its bars (`Pillion.posed_grips`) while "swivel"
    of the turn goes to their hips. Aimed past the arc the gun follows as far
    as it goes and holds its fire (`Vehicle.gun_stopped`, asked in
    `Actor._simulate_weapons` on every machine), with a line saying why.
    A shot still leaves the gunner's eyes, like any other.
  - The seat's "shield" is a box that stops shots and turns with the gun
    (`Vehicle.hull_hit`), up to just under the gunner's eyes: their head shows,
    and nothing covers their left or back. `hull_boxes` (any vehicle may have
    them) are the boxes a shot strikes when one would not fit: the bike, the
    tub and the third wheel's guard, so the driver is as open as on any bike.
  - `tests/bike_outrider_tests.gd`; pictures: `visual_check.tscn -- <dir>
    --outrider-only`.
- The Husky (`bike_husky`, body "sled") is the snow bike: a ski and a track,
  25 m/s (boost 33) on snow and ice and 19 (boost 25) anywhere else, 220
  health. Two stats make it, and any vehicle may have them: `snow_grip` (0.95)
  is the grip it keeps where the ground is snow, however slick the world says
  it is (`_surface_grip`), and `dry_speed` (0.76) is the share of its top
  speed left off the snow (`_dry_share`). A world says where its snow is with
  `WorldDef.on_snow`: a planet type's "snow" rule, never where it is sheltered
  (the Engine's floors). Sand is not snow.
  - Its model (`Verge_Husky.glb`, `tools/blender/vehicles/husky.py`; the
    scrambler without the file) has no front wheel: the ski, its post and the
    bars are `ForkFront`. The belt is still, and its lugs are drawn in four
    places a quarter of their spacing apart (`Belt_0` to `Belt_3`, under
    "Belt", whose "spacing" meta `Vehicle` reads), one shown at a time as it
    rolls (`_turn_parts`): one draw, and no bones. A tracked machine to come
    can do the same.
  - View only: past `snow_spray_from` with a rider it throws snow up behind it
    (`_throw_snow`, `Look.snow_spray`, one draw, made the first time). Its
    trail is one belt-wide line without gaps (`frostline.md`, Tracks).
  - Parked at three places in Frostline (`frostline.md`), never sold.
    `tests/bike_husky_tests.gd`; pictures: `visual_check.tscn -- <dir>
    --husky-only` (Test Range), and with `--snow` in Frostline.
- The Javelin (`bike_javelin`, body "needle") is the solo hoverbike: 28 m/s
  (boost 38) over any ground, so the fastest machine wherever there is no
  road. It pays with the least health of any vehicle (130, which a test
  holds), a turn far wider than the Raider's (`turn_rate` 1.4) and no second
  seat or crate. Its model (`Verge_Javelin.glb`,
  `tools/blender/vehicles/javelin.py`; the lancer without the file) has two
  vanes ahead of the nose, which are its rudders and turn the way the bars do
  ("Fin0", "Fin1"); the glow under its two pads and in the engine is hung on
  in code. A hover's cushion is as long as its `body_size` (2.3 m at least).
  - Its rider lies forward: `rider_hip_tip` (radians) tips the hips over with
    the back, which would otherwise arch up off them, and `seat_offset` keeps
    the actor's eyes at the lowered head. A rider's hits are still tested on
    the upright capsule, so shots at the legs behind it strike the hull or
    pass.
  - Found parked at Ashfront's strongpoints, never sold.
    `tests/bike_javelin_tests.gd`; pictures: `visual_check.tscn -- <dir>
    --javelin-only` (`--views a,b` for a few, as for the Comet).
- A rider bent far forward over pegs set back: `rider_foot_level` turns the
  feet back toward level (0 leaves them square to the shins), and the lift
  that keeps a slung gun off an upright rider's back fades with the lean
  (`ActorSkin.ride_sling_flat`), or the gun would pass over the head; its
  lower end then tips in along the bent back (`ride_sling_tip`).
- A car (`model` "car", the Circuit class's, Caleb's call: DESIGN.md
  section 9) wears "dart" (the Kestrel: an open-wheel single-seater, every
  wheel on its wishbones in view, a front and a rear wing, the driver's
  head out of the tub) or "tourer" (the Bastion: a grand tourer with a
  long bonnet, a cabin under a fastback, flared arches and a ducktail,
  the driver on the left behind a wheel). Caleb picked both from the
  concept sheet. A car is the rover's driving with its own tuning: four
  wheels, the handbrake's drift, its crew kept aboard in a crash
  (`throws_off` is bikes only), and a body that barely rolls
  (`lean_amount` near 0). Downforce is `aero_turn`: the share of
  `turn_rate` added as the speed rises to `boost_speed`
  (`Vehicle.turn_rate_at`), which the AI's corner speed counts
  (`RaceDriver.corner_speed`). Cars are tagged "track": a race track's
  own machines, never stored (`StashRules.storable`), sold or carried on
  the watch, and held at launch (`LaunchScope.HELD_TAGS`)
  (`tests/race_car_tests.gd`).
- The rover and the Raider are dressed in still detail built in code
  (`VehicleModel._rover_kit`, `_ducted_kit`): the rover a skid plate, bull
  bar, grille, hood vents, bolted flank plates, mirrors, exhaust stacks, a
  roof lamp bar, a spare wheel and jerrycans, and lugged tyres; the Raider
  fan guards, flank fins and panels, glowing nozzles, tail lamps, a saddle,
  a nose cone and an aerial. `Look` merges it one mesh a material with the
  hull, so it costs a few draws. Caleb's call: these stand until bought models
  replace them (as the Scrapper's hero model does).
- Vehicles are items tagged `vehicle`, tuned by their stats, and spawned by
  `Raid` (never carried). `core/vehicle/vehicle.gd` reads its rider's
  `ActorCommand` and moves the rider; `Actor` skips its own movement while
  `Actor.vehicle` is set. The script has no `class_name`; preload it.
  Vehicles are on `Actor.LAYER_VEHICLES` (`Vehicle.LAYER_VEHICLES` is the
  same layer), which every actor's mask includes, so people bump into a
  vehicle instead of walking through it; a rider and its machine keep
  collision exceptions with each other.
  A rider sits, never stands: the vehicle carries the actor low at
  `seat_offset` (so the eyes and head hitbox are a seated rider's), and the
  skin seats the model from the vehicle's `seat_point`, `grip_points` and
  `peg_points` (`Locomotion._ride_pose`): hips on the seat, leaning forward,
  feet on the pegs, hands on the grips, the whole body tipped with the
  bike's lean (`ActorSkin.ride_frame`). On a bike the rider also hangs
  into a turn (Caleb's ask, "leaning left or right ... like for the player
  model"): the item's `rider_hang` stat (radians at full lock, Scrapper 0.4,
  Raider 0.35) times the steer the model shows (`Vehicle.steer_seen`), faded
  in above a walking pace, slides the hips to the inside of the seat
  (`Locomotion.ride_hang_hips`), rolls the spine into the turn and turns the
  head back toward level (`ride_hang_level`). It is the skin's pose, so
  first and third person see the same body (`tests/rider_hang_tests.gd`).
  The left hand keeps its grip; the
  right takes its grip only with nothing in it, holds a gun out toward the
  aim while shooting or aiming (or `aim_hold` after), and otherwise holds
  it lowered at the side beside the seat in that hand alone, as flying
  does (`ActorSkin.side_hold`, `ride_side_upper`, `ride_side_fore`,
  `ride_side_turn`; a passenger too, a gunner's seat's mounted gun
  excepted; `tests/gun_side_tests.gd`); a blade keeps its usual hold, so
  melee windups still show.
  The phone works riding too (Caleb's bug: it was unusable on a vehicle):
  with it out, the right hand leaves its grip to hold it, measured from the
  seated neck, the left keeps the bar (`Locomotion.phone_pose`), and the
  vehicle gets no throttle or steering, so it coasts
  (`tests/ride_phone_tests.gd`).
  Getting on and off is instant for the simulation (the seat, the exit
  spot) and shown over `ActorSkin.board_time` (0.42 s on) and
  `unboard_time` (0.32 s off): the skin starts the body where the actor
  just was and carries it across with a hop over the seat while the riding
  pose eases in or out, so a leg swings over; it is the one body, so first
  person rides along on the posed head. Off a vehicle faster than
  `board_max_speed` (a bail-out) or over a long step it stays instant.
  `ActorSkin.boarding` (1 to 0) is there for a sound to follow, as are the
  `Vehicle.mounted` and `dismounted` signals. Stopped on a bike
  (`foot_down_speed`), the rider puts the left foot on the ground
  (`Locomotion.ride_foot_down`, `foot_down_at`) and the bike rests tipped
  onto it (`Vehicle.stand_lean`; `tests/vehicle_mount_tests.gd`).
  The physics moves a body only in its own step, so whoever gets off is
  still in the seat to it until the tick is over: the vehicle and they stay
  see-through to each other for two ticks (`Vehicle._part_from`). Solid at
  once, a vehicle left rolling was pushed down out of them and through open
  ground, which is solid from above only
  (`tests/vehicle_step_off_tests.gd`).
  Back-slung weapons ride higher up the back (`ride_sling_lift`); weapons
  clamped to a back rig's rails stay in their clamps. Riding, the
  first-person eyes follow the seated head as posed (`ActorSkin._note_head`,
  since the ride pose exists only inside the skeleton's update), so a new
  vehicle's `seat_offset` keeps the actor's eyes (aim, head hitbox) near that
  head, and anything the rider looks through is see-through glass
  (the model's `glass`, a material override `Look` leaves alone: a faint
  tint, a soft sheen and only the near face drawn, so it stays clear from
  the seat; playtest round 2 found the rover's murky). A new
  vehicle type sets those anchor points for its model. Check by eye:
  `visual_check.tscn -- <dir> --ride-only` (`RIDE_VEHICLE=<item id>` for
  another vehicle). Every vehicle is that one class, picked by data: the
  `model` stat picks the body ("bike", "hoverbike", "rover", "mech",
  "jet"), built by `core/vehicle/vehicle_model.gd` in the sci-fi style the
  rigs wear (bevelled shells cut into panels, lit seams in the rarity
  colour, cyan thrusters; glass and glows are material overrides `Look`
  leaves alone, a lamp a surface glow it hangs a beam on) round the
  item's own anchors, so a restyle never moves a seat or a hitbox; check
  them side by side with `visual_check.tscn -- <dir> --vehicles-only`,
  `body_size` its collision box, wheels (and a hover) keep to the ground
  over a crest (`Vehicle._hold_crest`: pulled back within `crest_snap`
  unless they left it climbing at `crest_hold` or faster, so a dune top
  never throws a rover in the air where it cannot steer, while a ramp
  taken fast still launches it), `pivot_turn` lets a walker turn on the
  spot, `jump_speed` gives it a jump-jet hop, the "hover" tag floats it on
  a cushion ("hoverbike", the Raider: it drifts through turns by `slip`,
  which travels in the ride state and is corrected like `speed`, holds
  level over a gap for `hang_time` and hugs the ground off a ramp, never
  flying), `passenger_seat` adds passenger seats
  (`Vehicle.seats`, by default one pillion behind the rider from the
  `pillion_*` vars; the rover lists three, so it seats four, Caleb's call:
  the driver, the roof gunner and two behind; a seat with a "gun", an
  item tagged "mounted" such as `mount_roof_gun`, is a gunner's seat, and
  whoever sits there has that gun drawn as a weapon of their own, marked
  "mounted", put on in `Vehicle._arm_seat` and taken away with their old
  hand back in `_disarm_seat`, on every machine since both run from
  `mount` and `get_off`; it is never in `gear_items`, so it never drops;
  `Vehicle.passengers`, `mount(actor, true)`, which takes the free seat
  nearest them; the seat's interact puts the next player there; a
  passenger is seated by the same riding pose from their seat's anchors,
  `Vehicle.ride_anchor` (the hoverbike's pillion sits 0.75 m behind the
  rider, feet and hands back with it, so nobody's knees go through the
  driver; `hoverbike_tests.gd` checks the room, and a new body keeps its
  pillion pad, steps and fins round those anchors), and a passenger
  carries a gun muzzle up (`WeaponArm.pillion_carry_raise`, not on a
  gunner's seat) so a long one never reaches into the rider in front;
  each makes it heavier, the `laden_*` shares, and
  only the server decides who sits where, sent in the ride state; check anything that asks whether a vehicle is free with
  `is_occupied`, never `rider` alone), `cargo_points` gives it cargo
  space for salvage crates, one a point (`Vehicle.cargo`; the rover four,
  the bikes one; see `docs/systems/dunes.md`), and the "aircraft" tag flies
  it (`Vehicle._fly`: takes off past `takeoff_speed` with jump, never
  hovers, drops below `stall_speed` or with nobody at the stick, climbs no
  higher than `ceiling` over the world's ground; with "ship" too it flies
  on `ShipFlight` in space, docs/systems/ships.md), and the "airship" tag
  makes a world event's ship (`Vehicle.floats`, model "airship"): nobody
  rides it and it has no seat to interact with, so it is never ridden,
  packed or thrown; the `Raid` steers it by setting `Vehicle.course`
  (`_float`: it turns at `turn_rate` and climbs to the course's height,
  passing through everything; with no course it falls onto the world).
  Each of its `seats` with a "part" (a boss kind) holds a weak spot, a bot
  the `Raid` seats there, and a "piece" ("pod", "plate" or "turret") the
  model builds there as "Part<n>" with a wrecked "Broken<n>" beside it;
  `Vehicle._show_parts` swaps them once that seat has been manned and is
  empty, on every machine, from who sits where. Jump is the handbrake
  (`handbrake`, off for the mech and the jet, whose jump key is theirs):
  at speed it is a drift (`Vehicle.drifting`, the same `slip` a hover
  keeps, `drift_*` stats) whose clean exit on the throttle is a short
  burst (`drift_charge`, `_drift_exit`), and a world's slick ground
  (`WorldDef.surface_grip`, Frostline's snow and ice) lets wheels slide
  on their own; a hover ignores it. Every vehicle, the jet
  included, can be thrown in every world (Caleb's call), except a race
  world (`WorldDef.vehicle_toys` off), which races its own stock machines. A vehicle's `watch_recharge` and `footprint` stats
  set the watch's wait after a throw and the room it needs to unpack.
- Hitting things (`Vehicle._collide`, after every move; Caleb's bug:
  "vehicles currently stop anytime they collide with anything no matter how
  small it is ... if you bump into someone they just slow down instead of
  react normally"). Nothing scrubs the speed off any more. A low lip (a
  kerb, a plank, a rock) under `step_height` is driven over
  (`_step_over`). A wall keeps `bump_keep` of the speed along it and
  bounces back `bump_bounce` of the speed into it; a hit slower than
  `bump_min` only slides. Vehicles collide with each other
  (`LAYER_VEHICLES` is in their mask), and another vehicle or its rider is
  a body that moves too (`_bump_body`): the two trade speed along the line
  between them by their `weight` with `bump_bounce` of spring, so a racer
  bumped from the side is shoved aside and keeps its pace, a light bike
  rammed by a rover is thrown, and a person on foot counts for
  `person_weight`. A blow off the centre spins the body (`spin`, by
  `bump_spin`, capped at `max_spin`). The flat velocity is split into the
  speed along the heading and a shove, `knock`, which rides on top of the
  drive and dies away with `spin` at `knock_decay` (`_take`,
  `_shake_off`); a vehicle with either left is not parked. Online only the
  authority moves the other vehicle (`take_bump`); `knock` and `spin`
  travel in the ride state (`NetSession.WIRE_VEHICLE_STATE` 2) and are
  corrected like `speed` and `slip`. A vehicle leaving the world wakes
  the parked ones near it (`_exit_tree`), since one may stand on it
  (`tests/vehicle_bump_tests.gd`).
- A crash is felt (`Vehicle._feel_crash`, view only, on every machine;
  Caleb's pick after the collisions): read from the vehicle's motion
  (`moving_velocity`) jumping by `crash_from` m/s or more between frames,
  full strength at `crash_full`, so a bump the server decided shows on
  every client too while driving, braking and drifting never do. It plays
  a metal crunch (`impact_metal`, with `slam` for a hard one) and throws
  sparks (`Fx.sparks`: one shared mesh, no lights) on the side the blow
  came from, and counts it (`crash_count`, `crash_strength`, `crash_dir`),
  which the rider's `PlayerController._feel_ride_crash` turns into a jolt
  of the view (`ride_crash_kick_deg` to `ride_crash_kick_max_deg`, then a
  rattle dying over `ride_crash_rattle_time`), never the aim
  (`tests/crash_feel_tests.gd`), and the riding pose into a lurch of the
  back the way it threw them (`ActorSkin.crash_lurch`,
  `Locomotion.ride_lurch`). A smash (`crash_strength` past 0.3) also throws
  chunks of the machine and a soft dust cloud (`Fx.debris`, `Fx.dust`:
  round billboard puffs that grow, drift up and fade; the flat `Fx.puff`
  wedge read as a placeholder in third person, playtest round 5), the dust
  left out when the camera is within 3.5 m so it never fogs the first-person
  view. No spark or
  chunk flies within `Fx.NEAR_EYES` of the camera (`Fx._past_eyes`):
  against the eyes one filled the first-person view as a black and white
  shard (playtest round 2). A hard landing is a crash too: a fall faster
  than `land_crash_from` m/s sets `_land_jolt`, felt the same way and
  hurting those aboard as a jolt of the fall past it. The crash camera
  `visual_check.tscn -- <dir> --crash-only` (`CRASH_VEHICLE=<id>`) drives
  one into a wall with the real controls and shoots it frame by frame.
- A smash crumples: a wall or a vehicle hit springs it back with
  `bump_bounce` up to `bump_soft_speed` m/s, falling to `bump_bounce_hard`
  at `bump_hard_speed` (`_bounce`; the playtest's 32 m/s bike came off a
  wall at 9.6 m/s, now about 2.5). A crash jolting a bike or hoverbike by
  `throw_off_from` m/s or more (about 25 m/s head on) throws everyone
  aboard off over the front and knocks them down (`throws_off`,
  `_throw_off`, signal `thrown_off`; Caleb's call: a rover's or a mech's
  crew stay inside). Only the authority throws, and only when the crash
  could hurt them (`Combat.deal` let it), so a race or a safe zone throws
  nobody; getting off travels in the ride state like any other
  (`tests/crash_throw_tests.gd`). The thrown rider's own camera pulls back
  into a wide follow view behind and above the body along the machine's
  heading while they are knocked down (`PlayerController.thrown_view_back`,
  `thrown_view_up`, `_thrown_view`), easing in and out, so third person is
  never cramped over the body or under the bike's frame (playtest round 5).
- Crashes hurt (Caleb's pick after the collisions), through `Combat.deal`
  like any hit, so a world's rules refuse it (a race world has no
  weapons, a safe zone none), and only out in a world (`Raid.of`), never
  the home base; only the authority deals it. Everyone aboard takes kind
  "crash" for how hard their own vehicle's motion was jolted past
  `crash_hurt_from` (`crash_damage` a m/s: full tilt head on into a wall
  costs about 40, a scrape or a race bump nothing; `_hurt_aboard`). When
  two vehicles meet, the one that drove into the other names its rider as
  the one who hurt the riders it hit, and the one rammed names nobody, so
  being rammed never costs anyone drop-in protection. A person on foot run
  into takes kind "rammed" from the rider for the closing speed past
  `run_down_from` (`run_down_damage` a m/s) and is knocked down past
  `run_down_knock` (`_run_down`). A contact lasts several ticks and hurts
  each body once (`hurt_cooldown_ticks`; `tests/crash_damage_tests.gd`).
- Vehicles take damage (Caleb's pick after the crashes; DESIGN.md
  section 8's weaknesses), through `Combat.deal` like any hit
  (`Combat._deal_vehicle`, then `Vehicle.take_hit`, authority only): the
  world's rules are asked about its rider (or the vehicle itself when
  nobody rides it), a safe zone refuses, anyone aboard with drop-in
  protection shields it, and nobody hurts their own ride. A vehicle with
  `max_health` (an item stat; 0 for none, and never an airship) blocks
  shots on its hull: `Combat.sweep` and `Combat.trace` both ask
  `Combat.vehicle_hit`, which tests each vehicle's box (`hull_box`, cut to
  `hull_height` on the open-topped rover so its crew show over the sides)
  and wheels by geometry, not by the physics layer, which shots still
  ignore; lag compensation strikes a ridden one where its rider was seen.
  A rider's own shots pass out through their own ride. Small arms (kind
  "bullet" from anything but a "power" or "mounted" item) do
  `small_arms_share`, everything else all of it; a mech's back
  (`weak_mult`) takes extra; bursts reach it (`Gun.splash`) and its own
  crashes wear it (`crash_wear` per m/s past `crash_hurt_from`). A rover's
  four wheels (`wheel_health`, `wheel_point`) are struck on their own and
  take a hit whole: each one out costs `wheel_loss` of top speed and push
  and pulls the steering to its side (`wheel_share`, `wheel_drag`, in
  `_drive`, so a client predicting its own ride agrees). At no health it
  is a wreck (`_wreck`): everyone aboard is thrown off, it rolls to a stop,
  cannot be ridden or packed, and the `Raid` clears it after `wreck_clear`
  (`_tick_vehicles`, at its spot or not); whoever threw it loses it, as to
  thin ice (Caleb's call: loot like any other; `Raid._on_vehicle_wrecked`). Packing one back onto the watch
  repairs it; the watch's recharge is the price. `NetSession` sends health,
  wheels and wrecks (`damage_state`) in one reliable packet a snapshot for
  the vehicles hit since the last (`_vehicle_health`), and to a player who
  joins. View only: under 40% it trails smoke, a wreck goes up in a burst
  and smokes black, and a wheel shot out is gone from the model
  (`_show_damage`; `tests/vehicle_damage_tests.gd`).
- Toy vehicles: a vehicle a player owns in a world rides on their watch as
  a toy (`Raid.PlayerState.stowed`, read with `Raid.stowed_for`), never in
  the inventory. `Raid.throw_toy` throws one from the actor along their aim;
  the `Raid` flies it (`_tick_toys`) and unpacks it into the vehicle where it
  lands, if `has_room_to_unpack`, else it goes back on the watch.
  `Raid.pack_vehicle` packs the vehicle being looked at back onto the watch
  (a click with the watch raised: it has no key of its own).
  Limits are the `Raid`'s vars (`toy_cooldown`, `watch_capacity`) and
  `WorldDef.vehicle_toys`. Only the authority throws, lands and packs: a
  client sends `NetSession.throw_toy` / `pack_vehicle`, the server reads the
  aim from the actor it simulates, and clients get `_watch` (their own watch)
  and `_toy` (a toy to draw in flight, with who threw it). The toy in the
  hand is the one body's, seen by everyone (Caleb's call): taking one off
  the watch is `Raid.hold_toy` (online `NetSession.hold_toy`, the home base
  `HomeBase.hold_toy`), which sets `Actor.toy_in_hand`, and a throw bumps
  `Actor.toy_throws`; `NetSession._toy_hand` copies both to everyone else
  (the thrower's own game shows its hand at once). Nothing in the simulation
  reads them. The throw winds up before the toy flies: the `Raid` keeps it
  in `toys` with a `windup` (`Raid.toy_windup`, the same as
  `ActionPose.toy_release`) and lets it go along the aim as it is then; cut
  short (on a vehicle, dead) it goes back on the watch. The shown hold and
  overarm throw are `ActionPose.toy_hand_point` / `toy_turn`, reached by
  `WeaponArm`; the skin puts the weapon away meanwhile, digitizes the toy
  into the hand (`ActorSkin._update_toy`) and lets it go at the release. In
  the air a toy turns one flip and comes down level facing the way it
  unpacks (`Vehicle.toy_flight_basis`), so the vehicle grows out of it
  without a jump, with a ring of light (`Vehicle.unpack`). Check by eye with
  `visual_check.tscn -- <dir> --toys-only`. The picker on the watch
  (`PlayerController.held_toy`, `Hud.Wrist.show_toys`) is a view.
  A new vehicle is a new `vehicle` item; its toy is `toy_model(id)`.
- The launch scope (`docs/systems/launch-scope.md`) holds back the rover,
  mech and jet (items tagged "rover", "walker", "aircraft") and their
  blueprints: never sold, rolled, crafted or put on the watch. The bikes
  stay.
