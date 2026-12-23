extends RefCounted
## `--creatures-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --creatures-only [--kinds marsh:stalker,frostline:feral] [--move run]`
## stands the wildlife in a row on the Test Range, each built the way its
## world builds it (`WorldDef.equip_bot`), and shoots the row from the front,
## the side and three quarters, then each beast close. `--move run` plays
## them running in place, `--move attack` mid-swing (`--at` of the way through
## its windup, 0.6 by default). A pick may name the world's maker after
## an "@" (`marsh:keeper@_make_rootmother`) for a boss, and the boss's meta
## after a "#" where the maker asks for it
## (`marsh:stalker@make_warlord#matriarch`).

const DEFAULT := "marsh:stalker,marsh:shellback,marsh:bloater,marsh:lurker,marsh:keeper,marsh:broodling,frostline:feral"


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var picks := _arg(args, "--kinds", DEFAULT).split(",")
	var move := _arg(args, "--move", "idle")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	var player := raid.player
	player.set_physics_process(false)
	player.visible = false
	var origin := player.global_position + Vector3(0, 0, -14)
	var line: Array[Actor] = []
	for pick: String in picks:
		var world := Worlds.get_world(pick.get_slice(":", 0))
		var bot := Actor.new()
		var maker := pick.get_slice("@", 1) if "@" in pick else ""
		bot.faction = pick.get_slice(":", 1).get_slice("@", 0)
		bot.set_meta("zone", 1)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		world.equip_bot(bot, rng)
		if "#" in maker:
			bot.set_meta("boss", maker.get_slice("#", 1))
			maker = maker.get_slice("#", 0)
		if maker != "":
			world.call(maker, bot)
		bot.set_physics_process(false)
		raid.add_child(bot)
		line.append(bot)
	var spread := 3.4
	for i in line.size():
		line[i].global_position = origin + Vector3((i - (line.size() - 1) * 0.5) * spread, 0, 0)
		line[i].rotation.y = 0.0
	var cam := Camera3D.new()
	cam.fov = 38.0
	raid.add_child(cam)
	cam.current = true
	await v._settle(30)
	if move == "run":
		for bot in line:
			bot.velocity = Vector3(0, 0, -6.0)
	elif move == "attack":
		for bot in line:
			var melee := bot.get_active_weapon() as MeleeWeapon
			if melee:
				# Held `--at` of the way through its windup (the bot is
				# not ticking, so the pose stays put).
				melee._windup_total = maxf(melee.light_windup, 0.3)
				melee._swing_lead = minf(melee._swing_lead, melee._windup_total * 0.3) if melee._swing_lead > 0.0 \
						else melee._windup_total * 0.25
				melee._windup_left = melee._windup_total * (1.0 - float(_arg(args, "--at", "0.6")))
				melee._windup_kind = "light"
	await v._settle(4)
	var width := line.size() * spread
	var mid := origin + Vector3(0, 0.9, 0)
	for view: Array in [["front", Vector3(0, 1.0, -width * 1.1)], ["side", Vector3(width * 1.1, 1.0, 0)],
			["quarter", Vector3(width * 0.7, 2.0, -width * 0.8)]]:
		cam.look_at_from_position(mid + view[1], mid)
		await v._settle(3)
		await v._shot(out_dir.path_join("creatures_%s_%s.png" % [move + _arg(args, "--at", ""), view[0]]))
	for i in line.size():
		var bot := line[i]
		var at := bot.global_position + Vector3(0, bot.stand_height * 0.5, 0)
		var far := maxf(bot.stand_height, 1.2) * 2.6
		cam.look_at_from_position(at + Vector3(-far * 0.8, far * 0.35, -far), at)
		await v._settle(3)
		await v._shot(out_dir.path_join("creature_%s_%s.png" % [bot.get_meta("look", ""), move + _arg(args, "--at", "")]))
	raid.queue_free()


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback
