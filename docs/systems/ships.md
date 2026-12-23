# Ships and space travel

Post-launch. Nothing is built yet. The design is DESIGN.md section 16;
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

## Netcode and server risks

| Risk | Why | Plan |
| --- | --- | --- |
| Fast ships | 190 m/s (342 on boost) is about 6 m a tick at 60 Hz, so prediction errors and lag compensation get harder | Retune speeds down first, rewind ships in lag compensation like actors, widen the reconcile tolerance for ships |
| Big distances | `NEAR_RANGE` and the detail tiers are sized for ground fights; a fighter 2 km away still matters | Space tiers by distance and closing speed |
| Float precision | Single-precision positions jitter beyond a few km from the origin | Keep a Reach sector under about 8 km across with gates between sectors, or move the origin with the player on the client |
| Server cost | Encounters add many fast bots and projectiles | `battle_bench` and `server_bench` against the 16.7 ms budget before encounters ship |
| Hand-overs | World to Reach, Reach to world, plus reconnects | Reuse the ahead connection and the reclaim on reconnect |
