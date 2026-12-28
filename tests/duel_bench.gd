extends Node
## Measures how the enemy types fight: a reference player (a bot in a mid
## kit, steady average aim, see `REF_KIT`) duels each enemy type many times
## on open, flat ground, and the bench prints who won, how fast and with how
## much health left, beside the target for each type (`TARGETS`, DESIGN.md
## "Enemy balance"). Every duel of a matchup runs at once, far apart.
##
##   godot --headless --fixed-fps 60 --path . res://tests/duel_bench.tscn
##   ... -- --duels 40 --ranges 12,25 --only raider,warlord --world ashfront --seed 1
##   (--world ashfront, frostline, marsh, dunes or rift)
##   ... -- --melee blade_scrap   (the melee bench: the reference fights with
##   that blade only, against each type; DESIGN.md "Melee bots")
##   ... -- --melee blade_scrap --rush   (with --melee: the reference is not a
##   bot but a scripted rusher, `Rusher`: it sprints at the nearest foe, opens
##   with a dash-strike, cuts as fast as its stamina lets it and goes on to
##   the next, the way a person charges a crowd)
##   ... -- --melee blade_scrap --pressure 0.6 --parry-wear 40   (how fast
##   the reference's blows and parries wear a guard, to tune by)
##   ... -- --gun rifle_cell   (the reference carries that primary instead)
##   ... -- --cover   (the ground between is broken up as Ashfront's open
##   field is, `_lay_cover`: no spot further than the map's `APPROACH_GAP`
##   from a wreck or barricade; add --smoke for a smoke screen beside the
##   way in. A navmesh is baked over it so bots path round the pieces)
##
## Enemies are built the way the world builds them (`equip_bot`,
## `raider_kit`, `make_warlord`), so tuning the world's numbers moves these.

## The reference player: a carbine, a sidearm, a knife, a medium frame and a
## medkit, no rig or helmet, aiming at 0.5 (`BotBrain.skill`).
const REF_KIT: Array[String] = ["rifle_carbine", "pistol_machine", "knife_gutter", "frame_trooper", "medkit"]
const REF_SKILL := 0.5
const REF_BREATH := Vector2(0.25, 0.65)
## Each enemy type: how it is made, and the share of duels the reference
## player should win (a band, low to high).
const TARGETS := {
	"soldier_outer": {"kind": "soldier", "zone": 0, "win": Vector2(0.85, 0.97), "role": "fodder: teaches the basics"},
	"soldier_core": {"kind": "soldier", "zone": 2, "win": Vector2(0.65, 0.85), "role": "pressure, deadly in numbers"},
	"heavy_outer": {"kind": "heavy", "zone": 0, "win": Vector2(0.75, 0.95), "role": "parry practice"},
	"heavy_core": {"kind": "heavy", "zone": 2, "win": Vector2(0.55, 0.8), "role": "punishes panic"},
	"raider": {"kind": "raider", "zone": 0, "win": Vector2(0.4, 0.6), "role": "an equal"},
	"warlord": {"kind": "warlord", "zone": 2, "win": Vector2(0.1, 0.35), "role": "a squad fight"},
	# Heavy units (DESIGN.md "Heavy units"), last so the rows above keep their seeds.
	"exo_outer": {"kind": "exo", "zone": 0, "win": Vector2(0.7, 0.9), "role": "the tougher soldier"},
	"exo_core": {"kind": "exo", "zone": 2, "win": Vector2(0.45, 0.7), "role": "armor that needs a plan"},
	"walker_middle": {"kind": "walker", "zone": 1, "win": Vector2(0.15, 0.4), "role": "a fight for two players"},
	"walker_core": {"kind": "walker", "zone": 2, "win": Vector2(0.1, 0.3), "role": "a fight for two players"},
	# The armies' own kinds (the enemy AI pass, step 3), inside the soldiers' bands.
	# A marksman is easy up close and wins about half at 50 m (`--ranges 50`).
	"marksman_outer": {"kind": "marksman", "zone": 0, "win": Vector2(0.85, 1.0), "role": "the Legion's long eye, easy up close"},
	"marksman_core": {"kind": "marksman", "zone": 2, "win": Vector2(0.75, 1.0), "role": "the Legion's long eye, easy up close"},
	"runner_outer": {"kind": "runner", "zone": 0, "win": Vector2(0.85, 0.97), "role": "the Tide's first in"},
	"runner_core": {"kind": "runner", "zone": 2, "win": Vector2(0.65, 0.85), "role": "the Tide's first in"},
}
## Other worlds' enemies, by world id (the enemy AI pass): a "faction" row is
## built from that faction's marker, as the map would. Frostline's bands are
## for one enemy alone, a stray: its danger is the pack or the grid, read
## from `--group` (the enemy AI pass, step 2).
const WORLD_TARGETS := {
	"frostline": {
		"warden_mouth": {"kind": "warden", "faction": "warden", "zone": 0, "win": Vector2(0.85, 1.0), "role": "a sentry you learn to slip past"},
		"warden_head": {"kind": "warden", "faction": "warden", "zone": 2, "win": Vector2(0.8, 1.0), "role": "one post of the grid at the glacier head"},
		"feral_mouth": {"kind": "feral", "faction": "feral", "zone": 0, "win": Vector2(0.9, 1.0), "role": "a stray from a small pack"},
		"feral_head": {"kind": "feral", "faction": "feral", "zone": 2, "win": Vector2(0.85, 1.0), "role": "a stray from a big pack"},
		# A "boss" row is built as its "spawn_boss" marker would build it.
		"engine_sentinel": {"kind": "boss", "faction": "warden", "boss": "sentinel", "zone": 2, "win": Vector2(0.1, 0.35), "role": "a squad fight"},
		"heart_warden": {"kind": "boss", "faction": "warden", "boss": "heart_warden", "zone": 2, "win": Vector2(0.05, 0.3), "role": "the Engine's last fight, a squad"},
	},
	# The bands below are proposed (the layout plan, 25 Nov), by role as on
	# Ashfront: fodder 85-100%, standard 65-85%, tough 55-80%, a hive guard or
	# elite 35-65%, a boss 5-35%. A pack's danger is read from `--group`.
	"marsh": {
		"stalker": {"kind": "stalker", "faction": "stalker", "zone": 1, "win": Vector2(0.85, 1.0), "role": "a stray from a pack"},
		"bloater": {"kind": "bloater", "faction": "bloater", "zone": 1, "win": Vector2(0.85, 1.0), "role": "area denial, shoot it first"},
		"broodling": {"kind": "broodling", "faction": "broodling", "zone": 1, "win": Vector2(0.95, 1.0), "role": "a keeper's swarm"},
		"lurker": {"kind": "lurker", "faction": "lurker", "zone": 1, "win": Vector2(0.65, 0.85), "role": "an ambusher you can read"},
		"shellback": {"kind": "shellback", "faction": "shellback", "zone": 1, "win": Vector2(0.55, 0.8), "role": "the tank"},
		"keeper": {"kind": "keeper", "faction": "keeper", "zone": 1, "win": Vector2(0.35, 0.65), "role": "a hive guard"},
		"matriarch": {"kind": "boss", "faction": "stalker", "boss": "matriarch", "zone": 2, "win": Vector2(0.1, 0.35), "role": "a squad fight"},
		"rootmother": {"kind": "boss", "faction": "keeper", "boss": "rootmother", "zone": 2, "win": Vector2(0.1, 0.35), "role": "a squad fight"},
		"elder": {"kind": "boss", "faction": "shellback", "boss": "elder", "zone": 2, "win": Vector2(0.05, 0.3), "role": "a squad fight"},
		"drowned": {"kind": "boss", "faction": "lurker", "boss": "drowned", "zone": 2, "win": Vector2(0.05, 0.3), "role": "a squad fight"},
	},
	"dunes": {
		"grunt_outer": {"kind": "grunt", "zone": 0, "win": Vector2(0.85, 0.97), "role": "fodder"},
		"grunt_core": {"kind": "grunt", "zone": 2, "win": Vector2(0.65, 0.85), "role": "pressure, deadly in numbers"},
		"marksman_outer": {"kind": "marksman", "zone": 0, "win": Vector2(0.85, 1.0), "role": "a long eye, easy up close"},
		"marksman_core": {"kind": "marksman", "zone": 2, "win": Vector2(0.75, 1.0), "role": "a long eye, easy up close"},
		"brute_outer": {"kind": "brute", "zone": 0, "win": Vector2(0.75, 0.95), "role": "parry practice"},
		"brute_core": {"kind": "brute", "zone": 2, "win": Vector2(0.55, 0.8), "role": "punishes panic"},
		"warlord": {"kind": "warlord", "zone": 2, "win": Vector2(0.1, 0.35), "role": "a squad fight"},
		"runner_outer": {"kind": "runner", "zone": 0, "win": Vector2(0.85, 0.97), "role": "a knife on the flank"},
		"runner_core": {"kind": "runner", "zone": 2, "win": Vector2(0.65, 0.85), "role": "a knife on the flank"},
		"burrower": {"kind": "burrower", "faction": "burrower", "zone": 1, "win": Vector2(0.65, 0.85), "role": "an ambusher you can read"},
	},
	# The Rift's own roster (Caleb's call): the Crown's cult and its beasts.
	"rift": {
		"grunt_outer": {"kind": "grunt", "zone": 0, "win": Vector2(0.85, 0.97), "role": "fodder that closes in"},
		"grunt_core": {"kind": "grunt", "zone": 2, "win": Vector2(0.65, 0.85), "role": "pressure, deadly in numbers"},
		"marksman_outer": {"kind": "marksman", "zone": 0, "win": Vector2(0.85, 1.0), "role": "a long eye, easy up close"},
		"marksman_core": {"kind": "marksman", "zone": 2, "win": Vector2(0.75, 1.0), "role": "a long eye, easy up close"},
		"brute_outer": {"kind": "brute", "zone": 0, "win": Vector2(0.75, 0.95), "role": "parry practice"},
		"brute_core": {"kind": "brute", "zone": 2, "win": Vector2(0.55, 0.8), "role": "punishes panic"},
		"crawler_outer": {"kind": "crawler", "zone": 0, "win": Vector2(0.6, 0.85), "role": "the tank, get behind it"},
		"crawler_core": {"kind": "crawler", "zone": 2, "win": Vector2(0.5, 0.75), "role": "the tank, get behind it"},
		"hound": {"kind": "hound", "faction": "hound", "zone": 1, "win": Vector2(0.9, 1.0), "role": "a stray from a pack of three"},
		"warlord": {"kind": "warlord", "zone": 2, "win": Vector2(0.1, 0.35), "role": "a squad fight"},
	},
}

## The rows a group fight (`--group`) runs, by world.
const GROUP_TYPES := {
	"ashfront": ["soldier_outer", "soldier_core", "heavy_outer", "runner_core"],
	"frostline": ["feral_mouth", "feral_head", "warden_head"],
	"marsh": ["stalker", "broodling"],
	"dunes": ["grunt_outer", "grunt_core"],
	"rift": ["grunt_outer", "grunt_core", "hound"],
}
## Seconds before an unfinished duel counts as a draw.
const TIME_LIMIT := 45.0
## Metres between duels, so no stray round reaches the next pair.
const SPACING := 160.0
## Ashfront's map, for its approach cover rule (`--cover`).
const AshfrontMap := preload("res://worlds/ashfront/map.gd")
## The cover laid with `--cover`: a tank hull and a barricade lot as the
## map builds them (length, height, depth).
const COVER_HULL := Vector3(3.8, 2.0, 6.8)
const COVER_LOT := Vector3(9.0, 1.1, 0.8)
## How far a piece's middle is from its edge, roughly (the map counts a
## spot's gap to a piece's edge).
const COVER_REACH := 3.5

var _world: WorldDef
var _raid: Raid
## The reference's kit: `REF_KIT`, or a blade, the frame and the medkit for
## the melee bench.
var _ref_kit: Array[String] = REF_KIT.duplicate()
var _melee := false
## The rows for this world: `TARGETS` for Ashfront, else `WORLD_TARGETS`.
var _targets: Dictionary = TARGETS
var _rush := false
## The reference's `MeleeWeapon.pressure` and `parry_wear`, below zero for its own.
var _pressure := -1.0
var _parry_wear := -1.0
var _cover := false
var _smoke := false
## What `_lay_cover` put down for the matchup running, freed after it.
var _laid: Array[Node] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var duels := int(_arg(args, "--duels", "30"))
	var ranges: Array[float] = []
	for part in _arg(args, "--ranges", "12,25").split(","):
		ranges.append(float(part))
	# One row, or several separated by commas.
	var only: PackedStringArray = _arg(args, "--only", "").split(",", false)
	var seed_base := int(_arg(args, "--seed", "1"))
	_world = Worlds.get_world(_arg(args, "--world", "ashfront"))
	_targets = WORLD_TARGETS.get(_world.id, TARGETS)
	_ref_kit[0] = _arg(args, "--gun", _ref_kit[0])
	var blade := _arg(args, "--melee", "")
	if blade != "":
		_melee = true
		_ref_kit.assign([blade, "frame_trooper", "medkit"])
	_rush = _melee and args.has("--rush")
	_pressure = float(_arg(args, "--pressure", "-1"))
	_parry_wear = float(_arg(args, "--parry-wear", "-1"))
	_cover = args.has("--cover")
	_smoke = args.has("--smoke")
	var field := Field.new()
	field.source = _world
	field.gun_fouling = _world.gun_fouling
	field.rows = duels
	_raid = Raid.new()
	add_child(_raid)
	# A duel is the fight a player is standing in, so both bodies simulate
	# every tick. With no player nearby the raid would thin every bot out to
	# every fourth tick, and the bench would measure that coarser fight.
	_raid.far_detail_step = 1
	_raid.start_server(field, seed_base)
	print("Duel bench: %s, %d duels a matchup, reference kit %s at skill %.2f%s" % [_world.id, duels,
			", ".join(_ref_kit), REF_SKILL, (", cover %.0f m apart%s" % [AshfrontMap.APPROACH_GAP,
			" and smoke" if _smoke else ""]) if _cover else ", open ground"])
	print("%-14s %5s  %6s %6s %6s  %8s %8s  %7s  %s" % ["enemy", "range", "win", "loss", "draw",
			"ttk win", "ttk loss", "hp left", "target"])
	var groups := _arg(args, "--group", "")
	if groups != "":
		BotBrain.ration_attacks = _arg(args, "--slots", "on") != "off"
		print("Group fights: the reference against several at once (attack slots %s)" % (
				"on" if BotBrain.ration_attacks else "off"))
		var g_off := 0
		for type: String in GROUP_TYPES.get(_world.id, GROUP_TYPES["ashfront"]):
			if not only.is_empty() and not only.has(type):
				continue
			for size in groups.split(","):
				for distance in ranges:
					var r: Dictionary = await _matchup(type, distance, duels, seed_base * 1000 + g_off, int(size))
					g_off += duels
					_report("%s x%s" % [type, size], distance, r, type)
		get_tree().quit()
		return
	var off := 0
	for type: String in _targets:
		if not only.is_empty() and not only.has(type):
			continue
		for distance in ranges:
			var result: Dictionary = await _matchup(type, distance, duels, seed_base * 1000 + off)
			off += duels
			_report(type, distance, result)
	get_tree().quit()


## Runs `count` duels of the reference player against `type` at once and
## returns the tallies.
func _matchup(type: String, distance: float, count: int, seed_from: int, group := 1) -> Dictionary:
	var pairs: Array[Dictionary] = []
	var finishers := [0]
	for i in count:
		var row := Vector3((i % 6) * SPACING, 0.0, (i / 6) * SPACING)
		var ref := _make_ref(row, seed_from + i)
		var foes: Array[Actor] = []
		for g in group:
			# A group stands in an arc in front of the reference.
			var angle := (g - (group - 1) * 0.5) * deg_to_rad(18.0)
			var at := row + Vector3(cos(angle), 0, sin(angle)) * distance
			var foe := _make_enemy(type, at, seed_from + i + g * 100003)
			_face(foe, ref)
			foes.append(foe)
		_face(ref, foes[0])
		ref.hit_confirmed.connect(func(_who: Actor, info: DamageInfo, _dead: bool) -> void:
			finishers[0] += 1 if info.finisher else 0)
		var held := ref.weapons[0] as MeleeWeapon if not ref.weapons.is_empty() else null
		if held != null:
			held.pressure = _pressure if _pressure >= 0.0 else held.pressure
			held.parry_wear = _parry_wear if _parry_wear >= 0.0 else held.parry_wear
		if _rush:
			ref.get_node("Brain").free()
			var rusher := Rusher.new()
			rusher.name = "Brain"
			rusher.actor = ref
			rusher.foes = foes
			ref.add_child(rusher)
		pairs.append({"ref": ref, "foe": foes[0], "foes": foes, "ended": -1.0, "winner": ""})
		if _cover:
			_lay_cover(row, foes, seed_from + i)
	if _cover:
		await _bake()
	var clock := 0.0
	var step := 1.0 / Engine.physics_ticks_per_second
	var open := count
	while open > 0 and clock < TIME_LIMIT:
		await get_tree().physics_frame
		clock += step
		for pair in pairs:
			if pair.ended >= 0.0:
				continue
			var ref: Actor = pair.ref
			var foes: Array[Actor] = pair.foes
			if _melee and not pair.has("closed") and not ref.is_dead:
				# The blade's first time in reach of a foe standing: the
				# crossing done, and what it cost.
				var blade := ref.get_active_weapon() as MeleeWeapon
				for f in foes:
					if blade != null and not f.is_dead and _flat(f.global_position - ref.global_position) <= blade.reach * 1.2:
						pair.closed = ref.health.health / ref.health.max_health
						break
			var all_down := foes.all(func(f: Actor) -> bool: return f.is_dead)
			if ref.is_dead or all_down:
				pair.ended = clock
				pair.winner = "ref" if all_down else "foe"
				pair.hp = ref.health.health / ref.health.max_health if all_down else 0.0
				open -= 1
				_stop(ref)
				for f in foes:
					_stop(f)
	var out := {"win": 0, "loss": 0, "draw": 0, "ttk_win": 0.0, "ttk_loss": 0.0, "hp": 0.0, "closed": 0, "closed_hp": 0.0, "downed": 0, "finishers": finishers[0]}
	for pair in pairs:
		out.downed += (pair.foes as Array).filter(func(f: Actor) -> bool: return f.is_dead).size()
		if pair.has("closed"):
			out.closed += 1
			out.closed_hp += pair.closed
		if pair.winner == "ref":
			out.win += 1
			out.ttk_win += pair.ended
			out.hp += pair.hp
		elif pair.winner == "foe":
			out.loss += 1
			out.ttk_loss += pair.ended
		else:
			out.draw += 1
		_raid._remove_actor(pair.ref)
		for actor: Actor in pair.foes:
			_raid._remove_actor(actor)
	for node in _laid:
		node.queue_free()
	_laid.clear()
	_raid.smoke.clear()
	await get_tree().physics_frame
	return out


## Breaks up the ground between the reference at `row` and its foes the way
## Ashfront's approach cover does (`AshfrontMap.APPROACH_GAP`): over a lane
## from behind the reference to past the foes, a hull or a barricade lot is
## dropped on the spot furthest from any cover until none is further than
## the gap. Nothing within a few metres of where anyone stands. With
## `--smoke`, a smoke screen stands beside the way in, halfway.
func _lay_cover(row: Vector3, foes: Array[Actor], lay_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = lay_seed
	var stands: Array[Vector3] = [row]
	var far := row
	for foe in foes:
		stands.append(foe.global_position)
		far = foe.global_position if foe.global_position.distance_to(row) > far.distance_to(row) else far
	var length := far.distance_to(row)
	var along := (far - row).normalized()
	var across := along.cross(Vector3.UP)
	var gap: float = AshfrontMap.APPROACH_GAP
	var cells: Array[Vector3] = []
	var step := 2.0
	for a in range(int(-12.0 / step), int((length + 12.0) / step) + 1):
		for b in range(int(-24.0 / step), int(24.0 / step) + 1):
			cells.append(row + along * a * step + across * b * step)
	var pieces: Array[Vector3] = []
	if _smoke:
		var at := row + along * length * 0.5 + across * 3.0 * (1.0 if rng.randf() < 0.5 else -1.0)
		_raid.smoke.add_standing(at, AshfrontMap.SCREEN_RADIUS, AshfrontMap.SCREEN_HEIGHT)
		pieces.append(at)
	while true:
		var worst := Vector3.INF
		var worst_gap := gap
		for cell in cells:
			var near := INF
			for piece in pieces:
				near = minf(near, cell.distance_to(piece) - COVER_REACH)
			# Ties broken at random, so each duel's ground is its own.
			near += rng.randf() * 0.5
			if near > worst_gap and stands.all(func(p: Vector3) -> bool: return cell.distance_to(p) > 4.5):
				worst_gap = near
				worst = cell
		if not worst.is_finite():
			break
		pieces.append(worst)
		var yaw := atan2(along.x, along.z) + rng.randf_range(-0.9, 0.9)
		var size := COVER_HULL if rng.randf() < 0.6 else COVER_LOT
		var body := StaticBody3D.new()
		body.collision_layer = Actor.LAYER_WORLD
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		body.transform = Transform3D(Basis(Vector3.UP, yaw), worst + Vector3(0, size.y * 0.5, 0))
		_nav_region().add_child(body)
		_laid.append(body)


## The navigation region the laid cover sits under, made on first use.
func _nav_region() -> NavigationRegion3D:
	var region := _raid.map.get_node_or_null("Nav") as NavigationRegion3D
	if region == null:
		region = NavigationRegion3D.new()
		region.name = "Nav"
		_raid.map.add_child(region)
		var floor_body: Node = _raid.map.get_child(0)
		floor_body.reparent(region)
	return region


## A navmesh over the floor and the laid cover, so bots path round it.
func _bake() -> void:
	var navmesh := NavigationMesh.new()
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_collision_mask = Actor.LAYER_WORLD
	navmesh.cell_size = 0.5
	navmesh.cell_height = 0.25
	navmesh.agent_radius = 0.5
	navmesh.agent_height = 1.75
	navmesh.agent_max_climb = 0.5
	var region := _nav_region()
	region.navigation_mesh = navmesh
	region.bake_navigation_mesh(false)
	await get_tree().physics_frame
	await get_tree().physics_frame


func _report(type: String, distance: float, r: Dictionary, kind := "") -> void:
	var total := maxf(r.win + r.loss + r.draw, 1)
	var share: float = r.win / total
	# With a blade: how often it got in reach of a foe at all, and with how
	# much health (`closed`, the crossing `--cover` is for).
	var closed := ("  closed %3.0f%% at %3.0f%% hp" % [r.closed / total * 100.0,
			r.closed_hp / maxf(r.closed, 1) * 100.0]) if _melee else ""
	# Finishing blows landed a fight (`MeleeWeapon._finish_open`).
	var finished: float = r.finishers / total
	if kind != "":
		closed += "  downed %.2f a fight" % (r.downed / total)
	if kind != "":
		# Group rows have no agreed band yet: print the numbers only.
		print("%-18s %4.0fm  %5.0f%% %5.0f%% %5.0f%%  %7.1fs %7.1fs  %6.0f%%%s" % [type, distance,
				share * 100.0, r.loss / total * 100.0, r.draw / total * 100.0,
				r.ttk_win / maxf(r.win, 1), r.ttk_loss / maxf(r.loss, 1), r.hp / maxf(r.win, 1) * 100.0, closed])
		return
	if _melee:
		# Melee rows have no agreed band yet: the numbers and the role only.
		print("%-14s %4.0fm  %5.0f%% %5.0f%% %5.0f%%  %7.1fs %7.1fs  %6.0f%%  %.2f finishers  melee (%s)" % [type, distance,
				share * 100.0, r.loss / total * 100.0, r.draw / total * 100.0,
				r.ttk_win / maxf(r.win, 1), r.ttk_loss / maxf(r.loss, 1), r.hp / maxf(r.win, 1) * 100.0,
				finished, _targets[type].role])
		return
	var band: Vector2 = _targets[type].win
	var verdict := "ok" if share >= band.x and share <= band.y else ("TOO HARD" if share < band.x else "TOO EASY")
	print("%-14s %4.0fm  %5.0f%% %5.0f%% %5.0f%%  %7.1fs %7.1fs  %6.0f%%  %.0f-%.0f%% %s (%s)" % [type, distance,
			share * 100.0, r.loss / total * 100.0, r.draw / total * 100.0,
			r.ttk_win / maxf(r.win, 1), r.ttk_loss / maxf(r.loss, 1), r.hp / maxf(r.win, 1) * 100.0,
			band.x * 100.0, band.y * 100.0, verdict, _targets[type].role])


func _make_ref(at: Vector3, equip_seed: int) -> Actor:
	var ref := _raid.spawn_bot("Ref%d" % equip_seed, at, equip_seed, false, "ref", 0, _ref_kit)
	ref.display_name = "Reference"
	var brain := _brain(ref, equip_seed, Vector2(REF_SKILL, REF_SKILL), true)
	# It stands in for a person, so it keeps its own pace between strings
	# (`REF_BREATH`), not the longer breath an enemy takes.
	brain.kit_breath = REF_BREATH
	_seed_guns(ref, equip_seed)
	return ref


func _make_enemy(type: String, at: Vector3, equip_seed: int) -> Actor:
	var def: Dictionary = _targets[type]
	var bot: Actor
	if def.has("boss"):
		bot = _raid.spawn_bot("Foe%d" % equip_seed, at, equip_seed, true, def.faction, def.zone, [], def.boss)
		_brain(bot, equip_seed, _world.bot_skill_range(bot, true), false)
		_seed_guns(bot, equip_seed)
		return bot
	if def.has("faction"):
		# Built as the faction's own marker would build it.
		bot = _raid.spawn_bot("Foe%d" % equip_seed, at, equip_seed, false, def.faction, def.zone)
		_brain(bot, equip_seed, _world.bot_skill_range(bot, false), false)
		_seed_guns(bot, equip_seed)
		return bot
	match def.kind:
		"raider":
			var rng := RandomNumberGenerator.new()
			rng.seed = equip_seed
			bot = _raid.spawn_bot("Foe%d" % equip_seed, at, equip_seed, false, "raider:Foe", def.zone,
					_world.raider_kit(rng))
			var brain := _brain(bot, equip_seed, _world.raider_skill, true)
			brain.flies = bot.flight.enabled
		"warlord":
			# Rolled until the world would let it be a warlord
			# (`WorldDef.bot_allowed`: never a walker or a crawler).
			var try_seed := equip_seed
			while true:
				bot = _raid.spawn_bot("Foe%d" % try_seed, at, try_seed, true, "", def.zone)
				if _world.bot_allowed(bot, _raid):
					break
				_raid._remove_actor(bot)
				try_seed += 7919
			_brain(bot, equip_seed, _world.bot_skill_range(bot, true), false)
		_:
			# The world rolls the kind from the seed (its meta "kind", or for
			# a world that sets none, a blade means a heavy): try seeds until
			# it gives the kind asked for.
			var try_seed := equip_seed
			while true:
				bot = _raid.spawn_bot("Foe%d" % try_seed, at, try_seed, false, "", def.zone)
				var kind: String = bot.get_meta("kind",
						"heavy" if bot.get_active_weapon() is MeleeWeapon else "soldier")
				if kind == def.kind:
					break
				_raid._remove_actor(bot)
				try_seed += 7919
			_brain(bot, equip_seed, _world.bot_skill_range(bot, false), false)
	_seed_guns(bot, equip_seed)
	return bot


## Guns draw their spread from an unseeded generator, so the same duel would
## not repeat. Pin it from the duel seed; the fights stay a sample, and the
## table can be run again.
func _seed_guns(actor: Actor, salt: int) -> void:
	var i := 0
	for weapon in actor.weapons:
		var gun := weapon as Gun
		if gun:
			gun._rng.seed = hash(salt * 1000 + i)
		i += 1


func _brain(actor: Actor, brain_seed: int, skill_range: Vector2, kit: bool) -> BotBrain:
	var brain := BotBrain.new()
	brain.name = "Brain"
	brain.seed_value = brain_seed
	brain.skill_range = skill_range
	brain.uses_kit = kit
	# A duel is a stand-up fight: nobody wanders off to patrol.
	brain.patrol_radius = 2.0
	actor.add_child(brain)
	return brain


func _face(actor: Actor, other: Actor) -> void:
	var to := other.global_position - actor.global_position
	actor.cmd.yaw = atan2(-to.x, -to.z)


func _stop(actor: Actor) -> void:
	var brain := actor.get_node_or_null("Brain")
	if brain:
		brain.set_physics_process(false)
	actor.cmd.apply_array(ActorCommand.new().to_array())


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


## A scripted player with a blade (`--rush`): sprints at the nearest foe
## standing, opens with a dash-strike, taps its string in reach and moves on.
## No guard but when it is too tired to swing.
class Rusher extends Node:
	var actor: Actor
	var foes: Array[Actor] = []

	func _physics_process(_delta: float) -> void:
		if actor.is_dead:
			return
		var cmd := actor.cmd
		cmd.clear_one_shots()
		cmd.primary = false
		cmd.secondary = false
		cmd.sprint = false
		cmd.move = Vector2.ZERO
		var foe: Actor = null
		var near := INF
		for other in foes:
			var gap := actor.global_position.distance_to(other.global_position)
			if not other.is_dead and gap < near:
				near = gap
				foe = other
		var blade := actor.get_active_weapon() as MeleeWeapon
		if foe == null or blade == null:
			return
		var to := foe.global_position - actor.global_position
		cmd.yaw = atan2(-to.x, -to.z)
		cmd.aim_dir = to.normalized()
		if near > blade.reach * 0.7:
			cmd.move = Vector2(0.0, 1.0)
			cmd.sprint = true
		if blade.is_winding_up():
			return
		if near > blade.reach * 1.4:
			if near < blade.reach + blade.dash_range * 0.8 and not blade.is_busy() \
					and actor.stamina >= blade.heavy_stamina + blade.dash_stamina:
				cmd.tertiary_pressed = true
		elif near <= blade.reach:
			if actor.stamina >= blade.light_stamina:
				cmd.primary_pressed = true
			else:
				cmd.secondary = true


## Open, flat ground with nothing on it, and the source world's rules and
## soldiers. No armies, events or raiders of its own.
class Field extends WorldDef:
	var source: WorldDef
	var rows := 30

	func _init() -> void:
		id = "duel_field"
		display_name = "Duel field"
		bot_count = 0
		raider_count = 0
		event_interval = 0.0
		power_weapon_rate = 0.0
		war_scale = 0.0
		assault_size = 0

	func create_map() -> Node3D:
		var map := Node3D.new()
		var floor_body := StaticBody3D.new()
		floor_body.collision_layer = Actor.LAYER_WORLD
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var span := SPACING * (6.0 + ceilf(rows / 6.0)) + 200.0
		box.size = Vector3(span, 1.0, span)
		shape.shape = box
		floor_body.add_child(shape)
		floor_body.position = Vector3(span * 0.4, -0.5, span * 0.4)
		map.add_child(floor_body)
		return map

	func can_damage(attacker: Node, target: Node, info: DamageInfo) -> bool:
		return source.can_damage(attacker, target, info)

	func equip_bot(bot: Actor, rng: RandomNumberGenerator) -> void:
		source.equip_bot(bot, rng)
		# No edges here and no navmesh to keep to: a bot that keeps off a
		# mesa's edge (the Rift's) would never take a step.
		bot.remove_meta("edge_guard")

	func bot_allowed(bot: Actor, raid: Node) -> bool:
		return source.bot_allowed(bot, raid)

	func make_warlord(bot: Actor) -> void:
		source.make_warlord(bot)

	func bot_skill_range(bot: Actor, warlord: bool) -> Vector2:
		return source.bot_skill_range(bot, warlord)

	func zone_at(pos: Vector3) -> int:
		return 1
