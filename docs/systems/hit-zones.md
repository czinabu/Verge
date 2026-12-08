# Hit zones

Rules for where a body can be hit. Read before touching `HitBody`,
`Combat.trace`/`sweep`, the bake tool or an enemy's model, look or height.

- A body is hit on the shapes of its own model, not on its movement
  capsule. `HitBody` (`core/combat/hit_body.gd`) gives each body a handful
  of capsules ("zones"), each tagged "head", "body", "limb" or "weak".
  "head" takes the gun's `headshot_mult` (`Combat.is_headshot`). "weak" (a
  walker's vent, a shellback's soft rear, the Rootmother's egg sacs, a
  magma crawler's back) takes the body's `Actor.rear_damage_mult`
  (`Actor.WEAK_SPOT_MULT` if its world set none) and reads as a critical
  hit, the head's marker and sound (`DamageInfo.headshot`). A shot that
  strikes a body with a weak zone is paid on the zone alone, so a round
  from behind on the armour beside the vent deals plain damage; a blade, a
  blast, or any hit on a body whose weak spot is not a zone (the Engine
  Sentinel's and Heart Warden's backs) is still paid by direction
  (`Actor.hit_from_behind`). A flying round's direct hit carries its zone
  too. The zone a hit struck travels in `DamageInfo.zone`.
- The zones are measured, never hand-placed: `tools/hit_bake` builds every
  enemy of the launch worlds the way its world builds it
  (`tests/hit_roster.gd`), dressed by `Look`, and fits capsules to what is
  drawn in four poses: standing, crouched (lying low for a beast that
  lurks), aiming up and aiming down. A person is fitted bone by bone
  (skinned on the processor from the pose the skeleton's modifiers leave,
  read in `skeleton_updated`), a beast sculpted in Blender
  (`CreatureModel`) the same way with its own bone groups (the trunk's
  front and back apart, its "Soft" and "Weak" surfaces its weak spot), a built body (a beast, a walker, an
  automaton) piece by piece, small and thin trim left out. Weapons,
  banners and cloaks are never zones. The result is
  `core/combat/hit_shapes_data.gd`, keyed by look and standing height
  (`HitBody.key_for`), checked in, never edited by hand.
- Re-run the bake (`godot --fixed-fps 60 --path . res://tools/hit_bake/hit_bake.tscn`,
  needs a display or xvfb; `--fixed-fps 60` settles bone poses cleanly before
  skinning) whenever an enemy's model, look, height, rig or
  equipment changes, or a new enemy is added (add it to
  `tests/hit_roster.gd` first). `hit_zone_tests.gd` fails while a launch
  enemy has no baked shapes. Look at the result with
  `godot --path . res://tests/visual_check.tscn -- <dir> --hitboxes-only [look]`:
  one sheet a body, the zones drawn over the model from the front, side
  and back, standing, crouched, aiming up and down, and walking.
- The simulation never runs the model. A server cannot afford to animate
  every bot and a hit must come out the same on every machine, so
  `HitBody.zones` blends the baked poses from the actor's own state
  (`crouch`/`slide_low` toward the crouch pose, `cmd.pitch` toward aiming
  up or down), turns them with the body and sets them at its feet. What the
  zones do not follow: the swing of a stride, an attack's lunge, a hit
  reaction, a death fall (a dead body takes no hits anyway); the
  `--hitboxes-only` sheets show how far a stride swings round them.
- A body that was not baked (a player, a new enemy before the bake) is the
  baked "person" scaled to its height. A look with nothing drawn
  (`CAPSULE_LOOKS`: an airship's weak spot, whose ship is its body) and a
  rider (whose seat moves the body, `Actor.vehicle`) keep their capsule,
  with the top `Actor.HEAD_SIZE` the head for a person.
- Finding bodies stays cheap: each actor carries a `HitBody.HitArea`, one
  ball on `Actor.LAYER_HITS` round all its zones in every pose, which
  neither watches nor is watched. `Combat.sweep` rays the world and those
  balls together, tests the zones of each ball it passes nearest first,
  and stops at a wall or a struck zone nearer than the next ball. The ball
  is sized when the body is dressed (deferred from `_ready`, since a world
  equips a bot after it enters the tree) and again on `set_stand_height`
  and `set_body_radius`. A new way to change a body's look after that must
  call `Actor.fit_hit_area`.
- Server and client agree because the same data and the same state make
  the same zones. A lag-compensated shot (`Combat.trace` with
  `positions_seen_by`) tests each body's zones where the shooter saw its
  feet, with its pose as it is now; the test covers that both paths give
  the same zone.
- Everything that asks "what does this ray hit" asks `Combat.sweep` (or
  `Combat.trace` for a shooter's aim): hitscan shots, flying rounds, the
  crosshair's probe, the visor's range, the third-person aim and a
  walker's beam, so what is under the crosshair is what the shot strikes.
  A piercing round passes the bodies it already struck (`ignore`).
- A blade reaches a big body's near side, not its middle: past `reach`,
  `MeleeWeapon` counts the body's own width toward the attacker
  (`HitBody.flat_gap`, measured over non-limb `"body"`/`"head"`/`"weak"` zones
  so outstretched limbs do not inflate melee reach). People are unchanged
  (`HIT_ALLOWANCE`).
- The movement capsule (`Actor.body_height`, `Combat.capsule_entry`) is
  still what bumps into walls and other bodies, and what low cover is
  judged against.
