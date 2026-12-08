extends RefCounted
## Bots under fire (DESIGN.md "Enemy balance"): a gun bot hit by a round
## flinches and loosens its aim for a moment, at most once a second; by skill
## it breaks off to cover or strafes the other way; heavier kinds stand their
## ground; its bursts and pauses each run their own length; up close it may
## push in from the hip (always on a foe reloading, never on a blade), and
## caught reloading up close it draws a blade if it carries one. On the Test
## Range (`-- --only bot_under_fire` runs just these).

const DT := 1.0 / 60.0


static func run(t: Node) -> void:
	print("Bots under fire: flinch, move, burst, rush")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"])
	var player := raid.add_player(["rifle_carbine"])
	await t.frames(3)
	# In hand: a gun, with a blade on the belt for the blade check.
	if not player.weapons.any(func(w: Weapon) -> bool: return w is Gun):
		player.equip_weapon(Gun.new())
	if not player.weapons.any(func(w: Weapon) -> bool: return w is MeleeWeapon):
		player.equip_weapon(MeleeWeapon.new())
	for i in player.weapons.size():
		if player.weapons[i] is Gun:
			player.active_weapon_index = i
			break
	var pen: Node3D
	for marker in raid._map_nodes("spawn_bot"):
		if str(marker.get_meta("faction", "")) == "gunners":
			pen = marker
	t.check(pen != null, "under fire: the range has a gunners' pen")
	if pen == null:
		await t._end_raid(raid)
		return
	var bot := raid._add_bot(pen)
	await t.frames(2)
	var brain := bot.get_node("Brain") as BotBrain
	brain.set_physics_process(false)
	t.check(player.get_active_weapon() is Gun and bot.get_active_weapon() is Gun,
			"under fire: the player and the gunner both hold guns")

	_check_bursts(t, brain)
	await _check_flinch(t, raid, player, bot, brain)
	_check_shift(t, player, bot, brain)
	_check_rush(t, player, bot, brain)
	await t._end_raid(raid)


static func _check_bursts(t: Node, brain: BotBrain) -> void:
	brain._rng.seed = 11
	brain._burst_left = 0.0
	brain._pause_left = 0.0
	var bursts: Array[float] = []
	var pauses: Array[float] = []
	var cmd := ActorCommand.new()
	var firing := false
	var span := 0.0
	for i in 60 * 30:
		cmd.primary = false
		brain._fire_bursts(cmd, DT)
		if cmd.primary != firing:
			if span > 0.0:
				(bursts if firing else pauses).append(span)
			firing = cmd.primary
			span = 0.0
		span += DT
	bursts.pop_front()
	pauses.pop_front()
	var lo := brain.burst_time * brain.burst_jitter.x - DT * 2.0
	var hi := brain.burst_time * brain.burst_jitter.y + DT * 2.0
	t.check(bursts.size() > 5 and bursts.all(func(b: float) -> bool: return b >= lo and b <= hi),
			"under fire: every burst runs %.2f-%.2f s (%d bursts)" % [lo, hi, bursts.size()])
	t.check(bursts.max() - bursts.min() > brain.burst_time * 0.3,
			"under fire: bursts differ in length (%.2f to %.2f s)" % [bursts.min(), bursts.max()])
	t.check(pauses.max() - pauses.min() > brain.burst_pause * 0.2,
			"under fire: the pauses between differ too (%.2f to %.2f s)" % [pauses.min(), pauses.max()])


static func _check_flinch(t: Node, raid: Raid, player: Actor, bot: Actor, brain: BotBrain) -> void:
	bot.global_position = player.global_position + Vector3(0, 0, -15)
	brain.target = player
	brain.skill = 0.0
	brain.shift_chance = Vector2.ZERO
	brain._aim = Vector3.FORWARD
	brain._on_target = true
	brain._burst_left = 0.3
	brain._shot_flinch_at = -1000000
	var health := bot.health.health
	Combat.deal(bot, DamageInfo.make(5.0, player, "bullet", bot.global_position))
	t.check(bot.health.health < health, "under fire: the round lands")
	t.check(brain._flinch_left > 0.3 and brain._burst_left == 0.0 and not brain._on_target,
			"under fire: a green bot flinches off its burst for %.2f s" % brain._flinch_left)
	t.check(brain._shaken_left > 0.0, "under fire: and its aim is loose for a moment after")
	var first := brain._shot_flinch_at
	brain._flinch_left = 0.0
	Combat.deal(bot, DamageInfo.make(5.0, player, "bullet", bot.global_position))
	t.check(brain._shot_flinch_at == first and brain._flinch_left == 0.0,
			"under fire: a stream of rounds flinches it at most once every %.1f s" % brain.shot_flinch_every)
	# A sharp bot shakes it off quicker.
	brain.skill = 1.0
	brain._shot_flinch_at = -1000000
	brain._flinch_left = 0.0
	Combat.deal(bot, DamageInfo.make(5.0, player, "bullet", bot.global_position))
	t.check(brain._flinch_left > 0.0 and brain._flinch_left < brain.shot_flinch * 0.5,
			"under fire: a sharp bot flinches briefly (%.2f s)" % brain._flinch_left)
	# A kind that stands its ground never flinches.
	bot.set_meta("kind", "heavy")
	brain._shot_flinch_at = -1000000
	brain._flinch_left = 0.0
	Combat.deal(bot, DamageInfo.make(5.0, player, "bullet", bot.global_position))
	t.check(brain._flinch_left == 0.0, "under fire: a heavy stands its ground")
	bot.set_meta("kind", "gunners")
	# A fall or the cold is no gunfire.
	brain._shot_flinch_at = -1000000
	Combat.deal(bot, DamageInfo.make(5.0, null, "fall", bot.global_position))
	t.check(brain._flinch_left == 0.0, "under fire: only a round from a gun makes it flinch")
	bot.health.health = bot.health.max_health
	await t.frames(1)


static func _check_shift(t: Node, player: Actor, bot: Actor, brain: BotBrain) -> void:
	brain.shift_chance = Vector2(1.0, 1.0)
	brain._shift_at = -1000000
	brain._shot_flinch_at = -1000000
	var was := brain._strafe_sign
	Combat.deal(bot, DamageInfo.make(5.0, player, "bullet", bot.global_position))
	t.check(brain._shift_left > 0.0 and brain._strafe_sign == -was,
			"under fire: a bot that moves when shot breaks off the other way (%.2f s)" % brain._shift_left)
	var at := brain._shift_at
	brain._shot_flinch_at = -1000000
	Combat.deal(bot, DamageInfo.make(5.0, player, "bullet", bot.global_position))
	t.check(brain._shift_at == at, "under fire: and not again for %.1f s" % brain.shift_every)
	var cmd := bot.cmd
	cmd.move = Vector2.ZERO
	cmd.secondary = true
	brain._cover = Vector3.INF
	brain._shift(cmd, DT, 15.0)
	t.check(not cmd.secondary and (cmd.move.length() > 0.5 or cmd.crouch),
			"under fire: it moves from the hip, to cover or a strafe")
	brain._shift_left = 0.0
	brain.shift_chance = Vector2(0.2, 0.8)
	bot.health.health = bot.health.max_health


static func _check_rush(t: Node, player: Actor, bot: Actor, brain: BotBrain) -> void:
	brain.target = player
	brain._rush_roll = false
	var theirs := player.get_active_weapon() as Gun
	t.check(not brain._rushes(6.0), "under fire: up close it holds its distance by default")
	theirs._reload_left = 1.0
	t.check(brain._rushes(6.0), "under fire: it pushes in on a foe reloading up close")
	t.check(not brain._rushes(brain.close_sense_range + 1.0), "under fire: but not from afar")
	theirs._reload_left = 0.0
	brain._rush_roll = true
	t.check(brain._rushes(6.0), "under fire: a bold bot pushes in up close anyway")
	# Never at a blade.
	var held := player.active_weapon_index
	var blade_at := -1
	for i in player.weapons.size():
		if player.weapons[i] is MeleeWeapon:
			blade_at = i
	player.active_weapon_index = blade_at
	t.check(not brain._rushes(6.0), "under fire: it never walks in on a blade")
	player.active_weapon_index = held
	brain._rush_roll = false
	# Caught reloading up close with a blade on its belt: the blade.
	var knife := MeleeWeapon.new()
	knife.display_name = "Test Knife"
	bot.equip_weapon(knife)
	var gun_at := -1
	for i in bot.weapons.size():
		if bot.weapons[i] is Gun:
			gun_at = i
	bot.active_weapon_index = gun_at
	var gun := bot.weapons[gun_at] as Gun
	var cmd := ActorCommand.new()
	cmd.switch_weapon = -1
	t.check(not brain._draw_blade_close(cmd, 5.0), "under fire: a loaded gun stays up close")
	gun._reload_left = 1.0
	t.check(not brain._draw_blade_close(cmd, brain.close_sense_range + 2.0),
			"under fire: reloading at range keeps the gun")
	t.check(brain._draw_blade_close(cmd, 5.0) and bot.weapons[cmd.switch_weapon] is MeleeWeapon,
			"under fire: caught reloading up close, it draws its blade")
	gun._reload_left = 0.0
