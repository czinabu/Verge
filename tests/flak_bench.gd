extends Node
## What a flak launcher is worth against someone flying, beside the other
## guns: a shooter whose aim wanders (`--error`, degrees) and who misjudges
## a lead by up to a fifth fires aimed shots at a mid kit (Trooper Frame, 85 armor) that
## circles and weaves round it on each flight rig, flown through real
## commands, and at one strafing on foot. Prints how many went down inside
## `TIME_LIMIT`, how long it took, the damage dealt a second and the worst
## single hit, so "threatens a flyer, never one shot, loses on the ground" is
## measured.
##
##   godot --headless --fixed-fps 60 --path . res://tests/flak_bench.tscn
##   ... -- --guns launcher_flak,rifle_carbine --ranges 25,40 --count 16 --only jetpack_mk1,foot --seed 1
##
## The bench holds each flyer's height (and wings at their cruise) and keeps
## its rig fuelled and cool: it asks how hard they are to hit in the air, not
## how long they stay there.

const DuelBench := preload("res://tests/duel_bench.gd")
const SPACING := 220.0
const HEIGHT := 14.0
const TIME_LIMIT := 20.0
## Each target: its rig ("" on foot).
const TARGETS: Array[String] = ["jetpack_mk1", "boots_thruster", "wings_glide", "foot"]

var _raid: Raid
## How far off its aim wanders, in degrees: a steady average hand.
var _error := 1.5


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var guns := _arg(args, "--guns", "launcher_flak,rifle_carbine,dmr_longshot").split(",")
	var ranges := _arg(args, "--ranges", "25,40").split(",")
	var only := _arg(args, "--only", "").split(",", false)
	var count := int(_arg(args, "--count", "16"))
	var seed_from := int(_arg(args, "--seed", "1")) * 1000
	_error = float(_arg(args, "--error", "1.5"))
	var field := WideField.new()
	field.source = Worlds.get_world("range")
	_raid = Raid.new()
	add_child(_raid)
	_raid.far_detail_step = 1
	_raid.start_server(field, 1)
	print("Flak bench: %d each, aim within %.1f degrees, target 100 health and 85 armor, %d s" % [count,
			_error, int(TIME_LIMIT)])
	print("%-16s %-15s %5s  %6s  %8s  %7s  %8s  %6s" % ["target", "gun", "range", "downed", "time", "dps", "worst hit", "speed"])
	for target in TARGETS:
		if not only.is_empty() and not target in only:
			continue
		for distance in ranges:
			for gun in guns:
				await _run(target, gun, float(distance), count, seed_from)
	get_tree().quit(0)


func _run(target: String, gun: String, distance: float, count: int, seed_from: int) -> void:
	var pairs: Array[Dictionary] = []
	for i in count:
		var at := Vector3((i % 4) * SPACING, 0.1, (i / 4) * SPACING)
		var ref := _raid.spawn_bot("Ref%d" % i, at, seed_from + i, false, "ref", 0, [gun, "frame_trooper"])
		var high := 0.0 if target == "foot" else HEIGHT
		var flat := sqrt(maxf(distance * distance - high * high, 1.0))
		var foe_kit: Array = ["blade_scrap", "frame_trooper"]
		if target != "foot":
			foe_kit.append(target)
		var foe := _raid.spawn_bot("Foe%d" % i, at + Vector3(flat, high, 0.0), seed_from + 500 + i, false, "foe", 0, foe_kit)
		var pilot := Pilot.new()
		pilot.actor = foe
		pilot.round_it = ref
		pilot.away = flat
		pilot.high = high
		pilot.phase = i * 0.7
		foe.add_child(pilot)
		var hand := Shooter.new()
		hand.name = "Brain"
		hand.actor = ref
		hand.foe = foe
		hand.error_deg = _error
		hand.rng.seed = seed_from + i
		ref.add_child(hand)
		ref.cmd.yaw = atan2(-flat, 0.0)
		var tally := {"ref": ref, "foe": foe, "ended": -1.0, "dealt": 0.0, "worst": 0.0, "pilot": pilot}
		foe.health.damaged.connect(func(info: DamageInfo) -> void:
			tally.dealt += info.amount
			tally.worst = maxf(tally.worst, info.amount))
		pairs.append(tally)
	var clock := 0.0
	var open := count
	while open > 0 and clock < TIME_LIMIT:
		await get_tree().physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
		for pair in pairs:
			if pair.ended < 0.0 and (pair.foe as Actor).is_dead:
				pair.ended = clock
				open -= 1
				pair.ref.get_node("Brain").set_physics_process(false)
	var downed := 0
	var time := 0.0
	var dealt := 0.0
	var spent := 0.0
	var worst := 0.0
	var speed := 0.0
	for pair in pairs:
		dealt += pair.dealt
		spent += pair.ended if pair.ended >= 0.0 else TIME_LIMIT
		worst = maxf(worst, pair.worst)
		speed += (pair.pilot as Pilot).mean_speed() / count
		if pair.ended >= 0.0:
			downed += 1
			time += pair.ended
		_raid._remove_actor(pair.ref)
		_raid._remove_actor(pair.foe)
	for shot in Gun.live_rounds.duplicate():
		if is_instance_valid(shot):
			shot.queue_free()
	await get_tree().physics_frame
	print("%-16s %-15s %4.0fm  %5.0f%%  %7.1fs  %7.1f  %8.0f  %4.0f m/s" % [target, gun, distance, 100.0 * downed / count,
			time / maxf(downed, 1), dealt / maxf(spent, 0.1), worst, speed])


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


## Aims at its foe, ahead of it by a shell's flight for a gun that throws
## one, off by a wander and a misjudged lead, and works the trigger and the
## reload. The kick is taken as held down, for every gun alike.
class Shooter extends Node:
	var actor: Actor
	var foe: Actor
	var error_deg := 1.5
	var rng := RandomNumberGenerator.new()
	var _wander := Vector2.ZERO
	var _goal := Vector2.ZERO
	var _judged := 1.0
	var _left := 0.0

	func _physics_process(delta: float) -> void:
		var cmd := actor.cmd
		cmd.clear_one_shots()
		cmd.primary = false
		var gun := actor.get_active_weapon() as Gun
		if gun == null or foe.is_dead or actor.is_dead:
			return
		_left -= delta
		if _left <= 0.0:
			_left = rng.randf_range(0.3, 0.6)
			_goal = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).limit_length(1.0)
			_judged = rng.randf_range(0.8, 1.2)
		_wander = _wander.lerp(_goal, clampf(delta * 5.0, 0.0, 1.0))
		var eye := actor.get_eye_position()
		var at := foe.global_position + Vector3(0.0, foe.body_height() * 0.6, 0.0)
		if gun.projectile != "":
			var time := eye.distance_to(at) / gun.projectile_speed
			at += foe.velocity * time * _judged + Vector3.UP * gun.projectile_gravity * 10.0 * time * time
		var to := (at - eye).normalized()
		var across := to.cross(Vector3.UP).normalized()
		var off := deg_to_rad(error_deg)
		to = (to + across * tan(_wander.x * off) + across.cross(to) * tan(_wander.y * off)).normalized()
		cmd.aim_dir = to
		cmd.yaw = atan2(-to.x, -to.z)
		cmd.pitch = asin(to.y)
		cmd.secondary = true
		if gun.ammo_in_mag <= 0:
			cmd.reload_pressed = not gun.is_reloading()
			return
		cmd.primary = true
		cmd.primary_pressed = true


## Flies (or runs) a circle round the shooter, weaving in and out, the way
## someone under fire would: its rig's own cruise, by command.
class Pilot extends Node:
	var actor: Actor
	var round_it: Actor
	var away := 20.0
	var high := 0.0
	var phase := 0.0
	var _clock := 0.0
	var _far := 0.0

	func mean_speed() -> float:
		return _far / maxf(_clock, 0.01)

	func _physics_process(delta: float) -> void:
		if actor.is_dead:
			return
		_clock += delta
		_far += actor.velocity.length() * delta
		var cmd := actor.cmd
		cmd.clear_one_shots()
		var out := actor.global_position - round_it.global_position
		out.y = 0.0
		var side := out.normalized().cross(Vector3.UP)
		# Weaves: every couple of seconds it leans in or out of the circle,
		# and on foot it doubles back.
		var lean := sin((_clock + phase) * 2.2) * 0.5 + (away - out.length()) * 0.12
		if high <= 0.0 and sin((_clock + phase) * 1.7) < 0.0:
			side = -side
		var way := (side + out.normalized() * clampf(lean, -1.0, 1.0)).normalized()
		cmd.yaw = atan2(-way.x, -way.z)
		cmd.pitch = 0.0
		cmd.move = Vector2(0.0, 1.0)
		if high <= 0.0:
			return
		var rig := actor.flight
		rig.fill()
		rig.heat = 0.0
		rig.overheated = false
		if rig.can_glide():
			# Level flight: neither diving nor pulling up.
			cmd.jump = true
			cmd.move = Vector2.ZERO
			var ahead := Vector3(actor.velocity.x, 0.0, actor.velocity.z)
			if ahead.length() > 1.0:
				ahead = ahead.normalized() * rig.glide_speed
			actor.velocity = ahead + Vector3.UP * clampf(actor.velocity.y, -3.0, 3.0)
		elif rig.can_hover():
			# Lit on the aim key, then Shift for the fast cruise.
			cmd.secondary = _clock < 0.4
			cmd.sprint = _clock >= 0.4
			cmd.sprint_pressed = _clock >= 0.4 and _clock - delta < 0.4
		else:
			cmd.jump = true
			cmd.sprint = true
			if fmod(_clock + phase, 1.6) < delta:
				cmd.sprint_pressed = true
		var gap := high - actor.global_position.y
		if absf(gap) > 1.5:
			actor.global_position.y += signf(gap) * (absf(gap) - 1.5)
			if not rig.can_glide():
				actor.velocity.y = 0.0


## The duel bench's empty flat field, wide enough for everyone here.
class WideField extends DuelBench.Field:
	func create_map() -> Node3D:
		var map := Node3D.new()
		var floor_body := StaticBody3D.new()
		floor_body.collision_layer = Actor.LAYER_WORLD
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2400.0, 1.0, 2400.0)
		shape.shape = box
		floor_body.add_child(shape)
		floor_body.position = Vector3(330.0, -0.5, 330.0)
		map.add_child(floor_body)
		return map
