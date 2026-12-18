# The simulation's cost a tick

Rules for what the game's own tick spends on bodies, on a server and in a
solo game alike (`Actor`, `BotBrain`, `Raid`). These are part of the rules
in `CLAUDE.md` that must not be broken: read this file before changing
anything it covers, and keep it up to date in the same PR. The view's own
upkeep is in `view-budget.md`; thinning far bots, the path budget and
interest are in `CLAUDE.md` ("Big battles must stay affordable").

## Measuring

The profiler (`tools/profile/profile.gd`, with `--native` for engine calls
such as `move_and_slide` and ray casts as rows of their own) around the
frame bench on a fixed battle:

```
godot --headless --path . -s res://tools/profile/profile.gd -- --out <dir> --native -- --look --seed 7 --bots 120
```

`--spikes 0.03` adds what the slowest 3% of ticks spend more than the
average tick: the slowest tick each second is what the budget judges, and
a cost that comes now and then (a path search) hides in the averages.

On a 120-bot Ashfront the tick's biggest single cost is the physics move
(`CharacterBody3D.move_and_slide`, about 50 µs a body a tick), then the
bots' target search and the skeleton posing of near bodies.

## Standing still skips the physics move

About half of a battle's bodies stand still at any moment (a shooter
holding a spot, a guard, a bot waiting its turn). `Actor._can_rest` lets
such a body reuse its last real move's outcome instead of making a new one:

- Only after a real move (`_after_move`) that left the body exactly where
  it was, on the floor, with no horizontal speed, no platform speed and
  touching nothing but plain `StaticBody3D` (never an `AnimatableBody3D`
  lift, a vehicle or another body).
- Only while this tick's move asks for nothing: no horizontal speed, no
  upward speed (a jump), no updraft, and the body still exactly where that
  move left it (anything that sets `global_position` from outside, a
  teleport, a seat, a knockback, brings the real move back at once).
- A real move still runs every `Actor.REST_RECHECK` (8) ticks, so ground
  that goes away or something pushed into a standing body is caught within
  a few hundredths of a second.
- A skipped move keeps the last move's floor, slide state and vertical
  speed, so `is_on_floor`, `get_real_velocity` and landing work as before.

`Actor.rest_skip = false` turns it off for comparisons
(`tests/body_rest_tests.gd`). Anything new that changes a standing body's
position or floor without a move (a floor that moves, a push) must either
show in those conditions or set `_rest_ok` false.

## A heading is compared as an angle

`Actor._physics_process` writes the body's heading only when it differs
from the command's by more than `Actor.YAW_SAME`, compared with
`angle_difference`. A transform set whole (`ShownMotion` putting a body
back, a teleport) reads the heading back wrapped to half a turn either
side, so a yaw of 4.9 reads -1.38; compared as plain numbers it was written
again every tick, telling every node of the equipped body
(`tests/crowd_rest_tests.gd`). `Actor.at_rest` (a client steps a body
standing still less often in a safe zone, `WorldDef.rest_thin`) uses the
same comparison.

## Strongpoints look only near themselves

`Raid._tick_strongpoints` asks `ActorIndex.near` for the bodies round each
site and checks only those (`Strongpoint.covers`), kept in the living
list's order, instead of checking every living body against every site:
on a 120-bot Ashfront about 69 checks a frame instead of 1,176. A full
scan gives the same counts (`tests/strongpoint_index_tests.gd`, with
`ActorIndex.enabled` off).
