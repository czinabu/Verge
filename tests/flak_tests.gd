extends RefCounted
## The flak launcher (docs/systems/guns-and-feel.md "Flak"): a shell bursts
## by itself beside someone flying, hurts more the nearer it passes, never
## kills from full health, does little on the ground, is not set off by
## people on their feet, friends or anyone behind a wall, and only the
## authority deals its damage. Plus its ammo, its loot and how bots use it.
## `-- --groups flak` runs just these.

const Bench := preload("res://tests/gun_bench.gd")
const DuelBench := preload("res://tests/duel_bench.gd")
const ID := "launcher_flak"
const HIGH := 12.0


static func run(t: Node) -> void:
	print("The flak launcher")
	_check_item(t)
	var field := DuelBench.Field.new()
	field.source = Worlds.get_world("range")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start_server(field, 7)
	await t.frames(2)
	var near: float = await _pass_by(t, raid, 0.6)
	var wide: float = await _pass_by(t, raid, 2.8)
	var past: float = await _pass_by(t, raid, 6.0)
	t.check(near > 40.0 and near < 100.0, "a shell passing a flyer close by bursts and hurts (%.0f)" % near)
	t.check(wide > 10.0 and wide < near, "one passing wider hurts less (%.0f)" % wide)
	t.check(past == 0.0, "one passing 6 m off does nothing")
	var direct: float = await _pass_by(t, raid, 0.0)
	t.check(direct > near and direct < 100.0, "a direct hit is the most it does, and never a kill from full (%.0f)" % direct)
	var jump: float = await _pass_by(t, raid, 0.6, {"high": 1.2})
	t.check(jump == 0.0, "it flies past someone no higher than a jump")
	var foot: float = await _pass_by(t, raid, 0.0, {"high": 0.0})
	t.check(foot > 0.0 and foot < direct * 0.6, "a hit on someone on their feet is weak (%.0f)" % foot)
	var wall: float = await _pass_by(t, raid, 2.0, {"wall": true})
	t.check(wall == 0.0, "a wall between keeps it from going off")
	var friend: float = await _pass_by(t, raid, 0.6, {"clan": "same"})
	t.check(friend == 0.0, "a clanmate does not set it off")
	var close: float = await _pass_by(t, raid, 0.6, {"away": 5.0})
	t.check(close == 0.0, "and it never goes off by itself in its shooter's face")
	Combat.authoritative = false
	var client: float = await _pass_by(t, raid, 0.6)
	Combat.authoritative = true
	t.check(client == 0.0, "a client's shell is for show: it deals nothing")
	await _check_bot(t, raid)
	raid.queue_free()
	await t.frames(2)
	_check_loot(t)


static func _check_item(t: Node) -> void:
	t.check(Loadout.slot_of(ID) == "primary" and not ItemDB.has_tag(ID, "power"), "it is a carried gun, not a heavy")
	t.check(Ammo.kind_of(ID) == "grenade", "it loads grenades from the pack")
	t.check(not ItemDB.has_tag(ID, "vendor") and not ItemDB.has_tag(ID, "starter"), "it is found, not bought")
	var gun := Bench.make(ID)
	t.check(gun.semi_auto and gun.mag_size > 1 and gun.mag_size <= 6, "one shell a pull, a few to a magazine")
	t.check(gun.damage + gun.splash_damage < 100.0, "a shell can never do a full health bar")
	var pose := ActionPose.new()
	t.check(not pose.on_shoulder(gun), "it is shouldered like a rifle and aimed down its sights, not ridden on the shoulder like a heavy's tube")
	if (pose as Object) is Node:
		pose.free()
	gun.free()


## Fires one shell level past someone `high` up, `away` metres off, `off`
## metres to the side of them, and returns the damage it did them.
static func _pass_by(t: Node, raid: Raid, off: float, how := {}) -> float:
	var high := float(how.get("high", HIGH))
	var away := float(how.get("away", 25.0))
	var shooter := raid.spawn_bot("FlakShooter", Vector3(0, high, 0), 1, false, "ref", 0, [ID])
	var foe := raid.spawn_bot("FlakFoe", Vector3(0, high, -away), 2, false, "foe", 0, ["blade_scrap"])
	shooter.clan = str(how.get("clan", ""))
	foe.clan = shooter.clan
	for actor: Actor in [shooter, foe]:
		actor.set_physics_process(false)
		actor.protected_left = 0.0
	var wall: StaticBody3D = null
	if how.get("wall", false):
		wall = StaticBody3D.new()
		wall.collision_layer = Actor.LAYER_WORLD
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.3, 8.0, 12.0)
		shape.shape = box
		wall.add_child(shape)
		raid.map.add_child(wall)
		wall.global_position = Vector3(off * 0.5, high, -away)
	await t.frames(3)
	var before := foe.health.health + foe.health.armor
	var gun := shooter.get_active_weapon() as Gun
	var chest := Vector3(off, high + foe.body_height() * 0.5, 0.0)
	gun.projectile_gravity = 0.0
	gun._launch(chest, Vector3.FORWARD)
	for i in 60:
		await t.frames(1)
		if Gun.live_rounds.is_empty():
			break
	var dealt := before - (foe.health.health + foe.health.armor)
	for shot: Variant in Gun.live_rounds.duplicate():
		if is_instance_valid(shot):
			(shot as Node).queue_free()
	raid._remove_actor(shooter)
	raid._remove_actor(foe)
	if wall != null:
		wall.queue_free()
	await t.frames(2)
	return dealt


## A bot with one leads a flyer, and takes its sidearm to someone on foot.
static func _check_bot(t: Node, raid: Raid) -> void:
	var bot := raid.spawn_bot("FlakBot", Vector3(0, 0.1, 0), 3, false, "ref", 0, [ID, "pistol_machine"])
	var foe := raid.spawn_bot("FlakPrey", Vector3(0, HIGH, -30), 4, false, "foe", 0, ["blade_scrap"])
	var brain := BotBrain.new()
	brain.uses_kit = true
	bot.add_child(brain)
	brain.set_physics_process(false)
	foe.set_physics_process(false)
	await t.frames(2)
	bot.set_physics_process(false)
	brain.target = foe
	foe.velocity = Vector3(20, 0, 0)
	foe.airborne_time = 5.0
	var lead := brain._lead(30.0)
	t.check(lead.x > 5.0 and lead.x < 15.0, "a bot aims ahead of a flyer by the shell's flight (%.1f m)" % lead.x)
	var cmd := ActorCommand.new()
	t.check(not brain._pick_by_air(cmd, bot.get_active_weapon() as Gun), "it keeps the launcher on someone in the air")
	foe.airborne_time = 0.0
	t.check(brain._pick_by_air(cmd, bot.get_active_weapon() as Gun) and bot.weapons[cmd.switch_weapon].is_sidearm,
			"and draws its sidearm on someone on the ground")
	bot._draw_weapon(cmd.switch_weapon)
	foe.airborne_time = 5.0
	t.check(brain._pick_by_air(cmd, bot.weapons[cmd.switch_weapon] as Gun) and bot.weapons[cmd.switch_weapon].item_id == ID,
			"and the launcher again once they fly")
	bot._draw_weapon(1)
	await t.frames(1)
	t.check((bot.get_active_weapon() as Gun).is_sidearm and brain._lead(30.0) == Vector3.ZERO,
			"a gun whose rounds land at once is not led")
	raid._remove_actor(bot)
	raid._remove_actor(foe)
	await t.frames(1)


static func _check_loot(t: Node) -> void:
	var world := Worlds.get_world("ashfront")
	var found := false
	for i in 400:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		if ID in world.roll_loot("rooftop", rng):
			found = true
			break
	t.check(found, "it turns up on Ashfront's rooftops")
