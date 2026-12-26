extends Node
## Measures every gun's time to kill a person, with every round landing, so
## gun roles are tuned by number like the enemies are (`duel_bench.tscn`).
## For each gun it prints, at each range, how many rounds and how long it
## takes to drop 100 health behind each armor frame: body shots, then every
## round on the head. Built from `ItemDB` through `Loadout`, so tuning a gun's
## stats moves these. Spread is not counted: this is the gun at its best.
## A gun that throws a bursting round has no headshots: its two columns are
## a direct hit on someone flying, then on someone on the ground
## (`Gun.ground_mult`). How it does against flyers who move is
## `flak_bench.tscn`'s.
##
##   godot --headless --path . res://tests/gun_bench.tscn
##   ... -- --ranges 5,15,30,60 --only rifle_carbine,smg_stinger
##   ... -- --recoil   (each gun's recoil pattern: how far a spray climbs and
##   drifts with no pull against it, and what is left to chance; DESIGN.md
##   "Recoil")
##   ... -- --spread   (seconds to kill with the spread counted, standing,
##   held trigger, hip and aimed, and the spray's spread at its 1st, 5th and
##   10th shot; the kick is taken as pulled against)
##   ... -- --attachments   (the same for every primary with each attachment
##   alone, beside the bare gun; DESIGN.md "Gun attachments")

## Armor frames a target may wear, by name.
const ARMORS := {"none": 0.0, "scrap": 30.0, "runner": 45.0, "trooper": 85.0, "bulwark": 125.0}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var ranges: Array[float] = []
	for part in _arg(args, "--ranges", "5,15,30,60").split(","):
		ranges.append(float(part))
	var only := _arg(args, "--only", "")
	if "--spread" in args:
		_spread_table(only, ranges)
		get_tree().quit()
		return
	if "--attachments" in args:
		_attachment_table(only, ranges)
		get_tree().quit()
		return
	if "--recoil" in args:
		_recoil_table(only)
		get_tree().quit()
		return
	print("Gun bench: rounds / seconds to drop 100 health, every round landing (body | head)")
	var head := "%-22s %5s" % ["gun", "range"]
	for armor: String in ARMORS:
		head += "  %17s" % armor
	print(head)
	for id: String in guns():
		if only != "" and not id in only.split(","):
			continue
		var gun := make(id)
		for dist in ranges:
			if dist > gun.max_range:
				continue
			var row := "%-22s %4dm" % [id, int(dist)]
			for armor: String in ARMORS:
				var body := time_to_kill(gun, ARMORS[armor], dist, false)
				var top := time_to_kill(gun, ARMORS[armor], dist, true)
				row += "  %7s | %7s" % [_cell(body), _cell(top)]
			print(row)
		gun.free()
	get_tree().quit(0)


## Every conventional gun (firearms that are not power weapons).
static func guns() -> Array[String]:
	var out: Array[String] = []
	for id: String in ItemDB.all_ids():
		if ItemDB.has_tag(id, "firearm") and not ItemDB.has_tag(id, "power"):
			out.append(id)
	return out


## A gun built the way a loadout builds it.
static func make(id: String) -> Gun:
	var gun := Gun.new()
	gun.is_sidearm = ItemDB.has_tag(id, "sidearm")
	Loadout._setup_weapon(gun, id, ItemDB.item_stats(id))
	return gun


## [rounds, seconds] for `gun` to drop a 100-health target wearing `armor`,
## `dist` metres away, every round on the body or every one on the head.
## Every pellet of a shotgun lands. Reloads are not counted. For a round that
## bursts (`Gun.projectile`), `headshots` false is a direct hit in the air and
## true one on the ground.
static func time_to_kill(gun: Gun, armor: float, dist: float, headshots: bool) -> Vector2:
	var health := HealthComponent.new()
	health.set_armor(armor)
	var shots := 0
	while not health.is_dead and shots < 200:
		shots += 1
		for i in gun.pellets:
			var info := DamageInfo.make(gun.damage * gun.range_mult(dist), null, gun.damage_kind)
			info.armor_pierce = gun.armor_pierce
			info.armor_mult = gun.armor_mult
			info.flesh_mult = gun.flesh_mult
			if gun.projectile != "":
				info.amount = (gun.damage + gun.splash_damage) * (gun.ground_mult if headshots else 1.0)
			elif headshots:
				info.amount *= gun.headshot_mult
			health.apply_damage(info)
	health.free()
	return Vector2(shots, (shots - 1) * gun.fire_interval)


static func _cell(result: Vector2) -> String:
	return "%d/%.2f" % [int(result.x), result.y]


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


## Prints each gun's pattern from the hip: the kick of the 1st, 5th and 10th
## shot, how far a 5- and 10-round spray climbs and drifts when nobody pulls
## against it (degrees, and metres off at 20 m), and the jitter left to
## chance per shot. Aiming takes 60% of all of it.
func _recoil_table(only: String) -> void:
	print("Recoil bench: from the hip; aimed is 60% of every number")
	print("%-22s %-12s %17s  %22s  %22s  %7s" % ["gun", "pattern", "kick 1/5/10 deg",
			"5 rounds up/side deg", "10 rounds up/side deg", "jitter"])
	for id: String in guns():
		if only != "" and not id in only.split(","):
			continue
		var gun := make(id)
		var sums: Array[Vector2] = []
		var total := Vector2.ZERO
		var shots := mini(10, gun.mag_size)
		for shot in range(1, 11):
			if shot <= shots:
				total += gun.recoil_for(shot)
			sums.append(total)
		var five: Vector2 = sums[mini(5, shots) - 1]
		var ten: Vector2 = sums[shots - 1]
		print("%-22s %-12s %5.2f %5.2f %5.2f  %6.1f / %+5.1f (%4.1f m)  %6.1f / %+5.1f (%4.1f m)  %6.2f" % [
				id, gun.recoil_pattern, gun.recoil_for(1).x, gun.recoil_for(5).x, gun.recoil_for(10).x,
				five.x, five.y, tan(deg_to_rad(five.length())) * 20.0,
				ten.x, ten.y, tan(deg_to_rad(ten.length())) * 20.0,
				gun.recoil_side_deg * gun.recoil_jitter])
		gun.free()


## The armor the spread tables shoot at (a Trooper Frame).
const SPREAD_ARMOR := 85.0
## How many kills each spread number is the mean of.
const SPREAD_RUNS := 300


## Mean seconds for `gun` to drop a 100-health body wearing `SPREAD_ARMOR`,
## `dist` metres off, holding the trigger and aiming at the chest, each round
## going where the spread and the spray's bloom send it. The gun is stepped as
## in play, so the bloom builds and settles as it really does.
static func spread_kill(gun: Gun, dist: float, aimed: bool) -> float:
	if dist > gun.max_range:
		return INF
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var total := 0.0
	for run in SPREAD_RUNS:
		var health := HealthComponent.new()
		health.set_armor(SPREAD_ARMOR)
		_rest(gun, aimed)
		var time := 0.0
		var shots := 0
		while not health.is_dead and shots < 400:
			if shots > 0:
				time += _wait(gun)
			var reach := dist * tan(deg_to_rad(gun.current_spread_deg()))
			for i in gun.pellets:
				var turn := rng.randf() * TAU
				var out := sqrt(rng.randf()) * reach
				if _on_body(Vector2(cos(turn), sin(turn)) * out):
					var info := DamageInfo.make(gun.damage * gun.range_mult(dist), null, gun.damage_kind)
					info.armor_pierce = gun.armor_pierce
					health.apply_damage(info)
			_shoot(gun)
			shots += 1
			if shots % gun.mag_size == 0:
				time += gun.reload_time
		total += time
		health.free()
	return total / SPREAD_RUNS


## The spread in degrees at the `shot`th shot of a held trigger.
static func spray_spread(gun: Gun, shot: int, aimed: bool) -> float:
	_rest(gun, aimed)
	for i in shot - 1:
		_shoot(gun)
		_wait(gun)
	return gun.current_spread_deg()


## A gun settled and either at the hip or fully up at the eye.
static func _rest(gun: Gun, aimed: bool) -> void:
	gun._bloom = 0.0
	gun._since_fire = 99.0
	gun._cooldown = 0.0
	gun._aiming = aimed
	gun._aim_in = 1.0 if aimed else 0.0


static func _shoot(gun: Gun) -> void:
	gun._cooldown = gun.fire_interval
	gun._since_fire = 0.0
	gun.add_bloom()


## Steps the gun to its next shot, at the game's 60 ticks a second, and
## returns the fire interval (not the ticks: the tables show the gun's rate).
static func _wait(gun: Gun) -> float:
	while gun._cooldown > 0.0:
		gun.tick(1.0 / 60.0)
	return gun.fire_interval


## Whether a round this far off the chest (metres) lands on a standing body.
static func _on_body(off: Vector2) -> bool:
	return absf(off.x) < 0.24 and off.y < 0.5 and off.y > -1.2


## Every gun that takes attachments.
static func primaries() -> Array[String]:
	return guns().filter(func(id: String) -> bool:
			return Loadout.is_primary(id) and not id.contains("_mk"))


func _spread_table(only: String, ranges: Array[float]) -> void:
	print("Spread bench: seconds to drop 100 health behind %d armor, body shots, spread counted (hip | aimed)" % SPREAD_ARMOR)
	for id: String in guns():
		if only != "" and not id in only.split(",") or id.contains("_mk"):
			continue
		var gun := make(id)
		var row := "%-20s hip spread 1/5/10: %4.2f %4.2f %4.2f " % [id, spray_spread(gun, 1, false),
				spray_spread(gun, 5, false), spray_spread(gun, 10, false)]
		for dist in ranges:
			row += "  %2dm %5.2f | %5.2f" % [int(dist), spread_kill(gun, dist, false), spread_kill(gun, dist, true)]
		print(row)
		gun.free()


func _attachment_table(only: String, ranges: Array[float]) -> void:
	print("Attachment bench: seconds to drop 100 health behind %d armor, body shots, spread counted (hip | aimed)" % SPREAD_ARMOR)
	for id: String in primaries():
		if only != "" and not id in only.split(","):
			continue
		var fits: Array[String] = [""]
		for part: String in ItemDB.all_ids():
			if ItemDB.has_tag(part, "attachment"):
				fits.append(part)
		for part in fits:
			var gun := make(id)
			if part != "":
				gun.fit([part])
			var row := "%-17s %-20s" % [id, part if part != "" else "(bare)"]
			for dist in ranges:
				row += "  %2dm %5.2f | %5.2f" % [int(dist), spread_kill(gun, dist, false), spread_kill(gun, dist, true)]
			print(row + "  aim %.2f reload %.2f mag %d kick %.2f" % [gun.ads_time, gun.reload_time, gun.mag_size, gun.recoil_kick_deg])
			gun.free()
