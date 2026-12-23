extends RefCounted
## Flies the base's flight drills (`FlightDrills`) as a player would, for the
## `flight_drills` checks, the coach's runs (`flight_drill_record.gd`) and
## the renders (`--drills-only`).

const RIGS := {"burn": "jetpack_mk1", "kick": "boots_thruster", "pull": "wings_glide"}


## A base with its player on the drill lift, up at the top, wearing `rig`.
static func ready_up(t: Node, rig: String, at := Vector3.ZERO, extra := {}) -> HomeBase:
	var base := HomeBase.new()
	var kit := {"rig": rig}
	kit.merge(extra)
	base.show_gear([], kit)
	base.position = at
	t.add_child(base)
	for i in 10:
		await t.get_tree().physics_frame
	await ride_up(base)
	return base


static func ride_up(base: HomeBase) -> void:
	var p := base.player
	var drills := base.drills
	p.cmd = ActorCommand.new()
	p.velocity = Vector3.ZERO
	p.global_position = base.to_global(drills.lift.position + Vector3(0, 0.15, 0.6))
	for i in 5:
		await base.get_tree().physics_frame
	if not drills.is_up():
		drills.call_lift(p)
	for i in 600:
		await base.get_tree().physics_frame
		if is_equal_approx(drills.height(), drills._want):
			break
	for i in 10:
		await base.get_tree().physics_frame


## One tick's keys for `kind`, `tick` ticks after setting off. `skill` hits
## the move; without it the rig is flown on held Shift (wings: a held glide).
## `memo` is the pilot's own notes, {} at the start.
static func press(p: Actor, kind: String, tick: int, skill: bool, memo: Dictionary) -> void:
	p.cmd.jump_pressed = false
	p.cmd.sprint_pressed = false
	p.cmd.yaw = 0.0
	p.cmd.move = Vector2(0, 1)
	match kind:
		"burn":
			p.cmd.sprint = true
			p.cmd.sprint_pressed = tick == 30
			var burn: bool = skill and p.late_burn_open() and not memo.has("burned") \
					and p.height_above_ground(12.0) / maxf(-p.velocity.y, 0.1) < 0.22
			if burn:
				memo["burned"] = tick
				p.cmd.jump_pressed = true
			p.cmd.descend = skill and tick > 34 and not memo.has("burned")
		"kick":
			p.cmd.sprint = true
			# A hop off the floor lights the skate.
			p.cmd.jump_pressed = tick == 12
			if skill and not memo.has("kicked") and p.slope_kick_left > 0.0 and p.slope_kick_left < 0.25:
				memo["kicked"] = tick
				p.cmd.jump_pressed = true
		"pull":
			p.cmd.sprint = p.is_on_floor() or not skill
			p.cmd.jump = not p.is_on_floor()
			if not p.is_on_floor() and not memo.has("off"):
				memo["off"] = tick
				p.cmd.jump_pressed = true
			if skill and memo.has("off"):
				var flown: int = tick - memo["off"]
				p.cmd.move.y = 1.0 if flown < DIVE else (0.0 if flown < DIVE + 14 else (-1.0 if flown < DIVE + 60 else 0.0))
			elif memo.has("off"):
				p.cmd.move.y = 0.0

## Ticks the wings dive for.
const DIVE := 118


## Flies the drill to its end; returns `FlightDrills.last`.
static func fly(base: HomeBase, kind: String, skill: bool, each := Callable()) -> Dictionary:
	var p := base.player
	var memo := {}
	var begun := false
	for tick in 1500:
		press(p, kind, tick, skill, memo)
		await base.get_tree().physics_frame
		if each.is_valid():
			await each.call(tick)
		if OS.get_environment("DRILL_DEBUG") != "" and tick % 10 == 0:
			var lp := base.to_local(p.global_position)
			print("  %s t=%.2f z=%.1f y=%.1f x=%.1f v=%s %s" % [kind, base.drills.time, lp.z - base.drills.start_z, lp.y, lp.x,
					p.velocity.snapped(Vector3.ONE * 0.1), "floor" if p.is_on_floor() else ""])
		if base.drills.running != "":
			begun = true
		elif begun:
			break
	p.cmd = ActorCommand.new()
	return base.drills.last
