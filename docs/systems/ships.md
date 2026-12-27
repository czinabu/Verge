# Ships and space travel

Post-launch. Only the flight prototype is built. The design is DESIGN.md section 16;
this file holds the rules ship code must keep, and records how each piece
works once it is built.

## Rules

- A ship is a `vehicle` item tagged "ship" (on top of "aircraft"). Hull
  numbers are item `stats`: a new hull is data, not a class.
- It uses the watch's existing summon path (`Raid.throw_toy`,
  `has_room_to_unpack`, `pack_vehicle`).
- In an atmosphere it flies with the jet's `_fly` and its guns are locked.
  In space it flies with `ShipFlight`.
- `ShipFlight` reads only `ActorCommand`, never `Input`, and steps on the
  fixed physics tick (a thinned ship asks `Actor.ticks_now()`). The server
  simulates every ship and the client predicts it; a client's pose is
  never trusted.
- One model and the same poses in both views. The cockpit is part of the
  ship model; nothing is hidden or swapped for first person.
- Cockpit screens and the watch are the interface. No flat menus or
  pop-ups.
- All damage, shields included, goes through `Combat.deal`.
- The Reach is a `WorldDef`. `core/` never names it.
- Launching from a world is a sign-out (`begin_sign_out`). Nothing carried
  flies from one world into another, and space loot stays in the hold
  until a landing banks it.
- The ship is kept on the account and never dropped or lost on death.
- Mastery pays for using ship guns in fights, never for finishing a trip.
- A disconnect leaves the ship holding course on autopilot for the
  sign-out time, then signs it out; reconnecting in time takes it back.
- Anything sent to the pilot asks `NetSession._owner_peer`, never a peer id
  kept from launch.
- Release builds do not see any of it until `LaunchScope` opens it.

## The flight prototype (dev only)

Built to answer one question: does Kiru Gate's flight (once Neon Trench)
survive the port?
Fly it: at home, phone > Console > `space`. Solo only.

- `ShipFlight` (`core/vehicle/ship_flight.gd`) is Kiru Gate's
  `js/openflight.js` and `js/update/flight.js` on the fixed tick: assisted
  and Newtonian flight, throttle, cruise control, boost cell, drift, strafe,
  lift, roll and brake. It
  holds the hull's `basis` and `velocity`, reads one `ActorCommand` a step
  and nothing else, so the same commands always fly the same line. An
  item's `ship` stats set its tuning vars by name (`tune`); every key must
  be one of them (`tests/ship_flight_tests.gd`).
- Assisted, the ship goes where it points: the path swings round to the nose
  (`grip`) and keeps most of its speed, a hard turn costs speed and easing
  the stick gives it back. Hands off the throttle it keeps its best turning
  speed, or the pace of a target ahead, and stops short of what is in its
  way; throttle held it settles behind a target instead of running past. The
  brake stops it and holds it stopped until speed is asked for, which is
  also how a ship starts (`braked`). Newtonian flight has none of this.
- The flight knows no world: what is round the ship is handed to it
  (`ShipFlight.Around`, filled by `Vehicle._look_around`). A target is a body
  in the "ship_target" group with its velocity in the meta "velocity", and
  the meta "practice" if it never shoots back. After a collision `Vehicle`
  calls `bumped()`, or strafing into a wall would build speed along it.
- It is held to Kiru Gate's own code: `tools/ship_flight/kiru_tracks.js` runs
  that code through 13 manoeuvres into `tests/data/kiru_tracks.json`, and
  `tests/ship_flight_tests.gd` flies the same keys and fails on 1 m or 1 m/s
  apart. To take a newer Kiru Gate, run the tool on its checkout first: the
  checks that fail are what changed. A retune of our own on purpose leaves
  its manoeuvres out of the tracks. Taken from f908446 (26 December 2026).
- `Vehicle` makes one for an item tagged "ship" and flies with it
  (`_fly_space`) while the world is space (`WorldDef.space`,
  `space_radius` turns a ship back at the edge). Under a sky the same ship
  is the jet (`_fly`). In space, anything that needs which way the hull
  points asks `hull_basis()`, never `heading`, since it rolls and loops.
- `ActorCommand` is unchanged. The stick is `aim_dir`, held off the nose
  (`stick_for`, `aim_for`), so a bot flies by aiming. `move` is throttle
  and strafe, `jump` and `descend` lift and sink, `sprint` boosts,
  `weapon_ability_pressed` and `free_look` roll, `rig_special_pressed`
  brakes, `dash` drifts, `visor_pressed` is cruise control and `kick_pressed` swaps
  assisted and Newtonian. Roll, brake and drift are presses sent every tick
  they are held.
- Keys: mouse steers (a stick that stays where it is put), W and S
  throttle, A and D strafe, Space and C up and down, Shift boost, Q and E
  roll, Ctrl brake, Alt drift, T cruise, V assisted or Newtonian, F off, Tab view.
- `ShipView` (`core/player/ship_view.gd`) is the pilot's side: it fills in
  the command, and places the cockpit or chase camera on the same hull.
  The ring (the stick) and the dot (the nose) are lights in the world
  ahead, and so is the green diamond, where the ship is really going when
  that is off the nose. The cabin leans into turns, in both views; the
  "Camera motion in flight" setting takes the pilot's eyes out of it. Speed
  and boost read on the dash screen, with HOLD for the brake, MATCH for a
  target's pace, CRUISE, and FREE for Newtonian. It sets the camera's
  field of view outright, since adding to the controller's own piles up.
- Nobody gets off in the middle of nowhere: only below `dock_speed` over a
  body in the "dock" group. An empty ship over a dock settles onto it.
- The sandbox is `worlds/space_range/`, a dev-only `WorldDef`: a dock,
  rocks and drifting drones. A moving body is placed before it is added,
  or it spends a tick at the origin and knocks what stands there.
- A space world sets `void_y` far below its sector: left at the default,
  flying down past it kills the pilot as fallen out of the world.
- The hull is the jet's model until ships have their own.
- Numbers: `godot --headless --fixed-fps 60 --path . res://tests/ship_bench.tscn`
  prints how each ship flies. Pictures:
  `visual_check.tscn -- <dir> --space-only`.
- Not ported or not built: guns, targets that take hits, crash damage in
  space, shields, power routing and its emergency burn, laser heat, boost pads, and anything
  online (a client neither predicts nor is sent a ship's flight).

## Netcode and server risks

| Risk | Why | Plan |
| --- | --- | --- |
| Fast ships | 190 m/s (342 on boost) is about 6 m a tick at 60 Hz, so prediction errors and lag compensation get harder | Retune speeds down first, rewind ships in lag compensation like actors, widen the reconcile tolerance for ships |
| Big distances | `NEAR_RANGE` and the detail tiers are sized for ground fights; a fighter 2 km away still matters | Space tiers by distance and closing speed |
| Float precision | Single-precision positions jitter beyond a few km from the origin | Keep a Reach sector under about 8 km across with gates between sectors, or move the origin with the player on the client |
| Server cost | Encounters add many fast bots and projectiles | `battle_bench` and `server_bench` against the 16.7 ms budget before encounters ship |
| Hand-overs | World to Reach, Reach to world, plus reconnects | Reuse the ahead connection and the reclaim on reconnect |
