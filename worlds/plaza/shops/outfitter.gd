extends RefCounted
## The Outfitter's fit-out (`worlds/plaza/shop_kit.gd`): a bright expedition
## store in white and birch behind a full-height glass front. Armor frames
## worn on dummies down the aisle, helmets in lit cubbies on the left wall,
## storage rigs and first aid on the right, flight rigs on the stage behind
## the counter and one in each window.

const KIT := preload("res://worlds/plaza/shop_kit.gd")
const WHITE := Color(0.80, 0.81, 0.79, 0.0)
const CHALK := Color(0.70, 0.715, 0.70, 0.0)
const BIRCH := Color(0.76, 0.65, 0.50, 0.0)
const SLATE := Color(0.24, 0.29, 0.28, 0.0)
const PALE := Color(0.63, 0.64, 0.62, 0.0)


static func build(f: KIT.Fit, accent: Color) -> void:
	f.light = Color(1.0, 0.95, 0.87)
	_room(f)
	_front(f, accent)
	_aisle(f, accent)
	_helmets(f, accent)
	_packs(f)
	_aid(f, accent)
	_stage(f, accent)
	KIT.counter(f, accent, [KIT.PAINT, WHITE], [KIT.TIMBER, BIRCH])
	# On it: a helmet to try, a first-aid kit, a stack of cards.
	f.show("helm_apex", Vector3(-1.9, 1.28, -6.35), Basis(Vector3.UP, 0.35))
	_kit_box(f, Vector3(2.2, 1.06, -6.4), accent, 0.0)
	_kit_box(f, Vector3(2.62, 1.06, -6.45), accent, 0.0)
	f.lamps.append([Vector3(0, 4.2, -3.2), 7.0, 9.5])
	f.lamps.append([Vector3(0, 4.0, -8.4), 7.0, 9.0])


static func _room(f: KIT.Fit) -> void:
	KIT.shell(f, [KIT.STONE, PALE], [KIT.PANEL, CHALK], [KIT.PAINT, WHITE.darkened(0.15)])
	f.trim(Vector3(3.0, 0.012, 1.1), Vector3(0, 0.05, -0.95), SLATE, 0.0, Basis.IDENTITY, KIT.CLOTH)
	# Birch ribs across the ceiling, a ring of light hung under them.
	for k in 8:
		f.block(Vector3(KIT.HALF * 2.0, 0.34, 0.09), Vector3(0, 5.75, -1.1 - k * 1.3), KIT.TIMBER, BIRCH, k == 0, 0.0, 0)
	for x: float in [-4.4, 4.4]:
		f.strip(Vector3(x, 5.2, -8.9), Vector3(x, 5.2, -1.5), 6.0, 4.6, 0.07)
	for z: float in [-8.9, -1.5]:
		f.strip(Vector3(-4.4, 5.2, z), Vector3(4.4, 5.2, z), 5.0, 3.2, 0.07)
		for x: float in [-4.4, 4.4]:
			f.bar(Vector3(x, 5.22, z), Vector3(x, 5.6, z), 0.012, KIT.STEEL, 5)
	# A birch skirting, so the white never meets the floor.
	for s: float in [-1.0, 1.0]:
		f.trim(Vector3(0.05, 0.22, 10.5), Vector3(s * 7.7, 0.13, -5.4), BIRCH, 0.0, Basis.IDENTITY, KIT.TIMBER)


## Glass from a low stone foot to under the name, in thin white steel, a
## birch portal standing out round the door.
static func _front(f: KIT.Fit, accent: Color) -> void:
	var span := 8.0 - KIT.DOOR
	for s: float in [-1.0, 1.0]:
		var mid := s * (KIT.DOOR + span * 0.5)
		f.block(Vector3(span, 0.26, 0.34), Vector3(mid, 0.13, 0), KIT.STONE, CHALK)
		f.trim(Vector3(span, 0.03, 0.02), Vector3(mid, 0.275, 0.17), accent, 1.2)
		f.bulk(Vector3(span, 5.6, 0.06), Vector3(mid, 3.1, 0))
		var inner := KIT.DOOR + 0.3
		var half := (7.75 - inner) / 2.0
		for k in 3:
			f.trim(Vector3(0.06, 5.5, 0.16), Vector3(s * (inner + half * k), 3.0, 0), WHITE)
		for y: float in [4.35, 5.72]:
			f.trim(Vector3(span, 0.07, 0.16), Vector3(mid, y, 0), WHITE)
		for k in 2:
			for band: Array in [[2.29, 4.08], [5.03, 1.3]]:
				f.pane(Vector3(half - 0.06, band[1], 0.0), Vector3(s * (inner + half * (k + 0.5)), band[0], 0))
		f.block(Vector3(0.5, 5.75, 0.8), Vector3(s * (KIT.DOOR + 0.13), 2.875, 0.12), KIT.TIMBER, BIRCH, true, 0.0, 1)
	f.trim(Vector3(16.0, 0.24, 0.2), Vector3(0, 5.88, 0), WHITE)
	# Over the door, a slatted panel with a lit green edge.
	f.block(Vector3(KIT.DOOR * 2.0, 1.75, 0.5), Vector3(0, 4.88, 0.1), KIT.SLATS, BIRCH, true, 0.0, 1)
	f.block(Vector3(4.6, 0.16, 1.15), Vector3(0, 3.98, 0.45), KIT.TIMBER, BIRCH, true, 0.0, 0)
	f.trim(Vector3(4.6, 0.05, 0.02), Vector3(0, 3.98, 1.035), accent, 1.6)
	f.strip(Vector3(-1.5, 3.87, 0.5), Vector3(1.5, 3.87, 0.5), 5.0, 2.2, 0.05)
	KIT.board(f, accent, SLATE, WHITE)
	# In each window a flight rig on a round stage, turned to show its back.
	for s: float in [-1.0, 1.0]:
		var at := Vector3(s * 4.9, 0.0, -1.35)
		_drum(f, at, 0.95, 0.36, accent)
		f.form({"rig": "jetpack_mk1" if s < 0.0 else "wings_glide", "spread": 0.75,
				"look": {"build": "m" if s < 0.0 else "f", "body": "Field", "legs": "Field", "feet": "Field"}},
				at + Vector3(0, 0.36, 0), PI + s * 0.35)
		f.strip(Vector3(s * 4.0, 5.5, -0.5), Vector3(s * 5.8, 5.5, -0.5), 6.5, 4.5, 0.05)


## A round white stage, its edge lit under the lip.
static func _drum(f: KIT.Fit, at: Vector3, wide: float, high: float, accent: Color) -> void:
	f.turned([Vector2(wide - 0.08, 0.0), Vector2(wide - 0.08, high - 0.1)], at, KIT.PAINT, SLATE, 28)
	f.turned([Vector2(wide - 0.07, high - 0.1), Vector2(wide - 0.07, high - 0.07)], at, KIT.PAINT, accent, 28, 1.3)
	f.turned([Vector2(wide - 0.08, high - 0.07), Vector2(wide, high - 0.07), Vector2(wide, high), Vector2(0.0, high)], at,
			KIT.TIMBER, BIRCH, 28)
	f.bulk(Vector3(wide * 1.7, high, wide * 1.7), at + Vector3(0, high * 0.5, 0))


## Either side of the aisle, a long low stage with two frames on it.
static func _aisle(f: KIT.Fit, accent: Color) -> void:
	var kits := {-1.0: [["frame_trooper", "helm_spotter", "m"], ["frame_ronin", "helm_ronin", "m"]],
			1.0: [["frame_apex", "helm_apex", "f"], ["frame_runner", "helm_seeker", "f"]]}
	for s: float in kits:
		var x := s * 3.9
		f.block(Vector3(1.5, 0.16, 3.4), Vector3(x, 0.1, -4.0), KIT.PAINT, SLATE)
		f.block(Vector3(1.6, 0.06, 3.5), Vector3(x, 0.21, -4.0), KIT.TIMBER, BIRCH, true, 0.0, 2)
		f.trim(Vector3(0.02, 0.03, 3.4), Vector3(x - s * 0.76, 0.16, -4.0), accent, 1.3)
		for k in 2:
			var worn: Array = kits[s][k]
			f.form({"frame": worn[0], "helmet": worn[1], "look": {"build": worn[2], "body": "Field", "legs": "Field", "feet": "Field"}},
					Vector3(x, 0.24, -3.1 - k * 1.8), -s * 0.45)
			_tag(f, Vector3(x - s * 0.62, 0.24, -2.72 - k * 1.8), accent)


## A small card on a stalk.
static func _tag(f: KIT.Fit, at: Vector3, accent: Color) -> void:
	f.bar(at, at + Vector3(0, 0.34, 0), 0.008, KIT.STEEL, 5)
	f.trim(Vector3(0.2, 0.13, 0.012), at + Vector3(0, 0.38, 0), KIT.CARD, 0.15)
	f.trim(Vector3(0.2, 0.025, 0.014), at + Vector3(0, 0.43, 0), accent.darkened(0.2), 0.4)


## The left wall: helmets in two rows of lit cubbies over drawers.
static func _helmets(f: KIT.Fit, accent: Color) -> void:
	var x := -KIT.HALF
	f.bulk(Vector3(0.62, 3.5, 6.6), Vector3(x + 0.31, 1.75, -5.6))
	f.trim(Vector3(0.04, 2.2, 6.6), Vector3(x + 0.05, 2.35, -5.6), BIRCH, 0.0, Basis.IDENTITY, KIT.TIMBER)
	f.block(Vector3(0.6, 1.1, 6.6), Vector3(x + 0.31, 0.6, -5.6), KIT.PAINT, WHITE, false)
	for k in 6:
		for j in 2:
			f.trim(Vector3(0.02, 0.46, 1.04), Vector3(x + 0.62, 0.36 + j * 0.5, -8.35 + k * 1.1), CHALK)
			f.trim(Vector3(0.03, 0.03, 0.3), Vector3(x + 0.64, 0.52 + j * 0.5, -8.35 + k * 1.1), SLATE)
	for y: float in [1.18, 2.3, 3.42]:
		f.trim(Vector3(0.6, 0.06, 6.66), Vector3(x + 0.31, y, -5.6), BIRCH, 0.0, Basis.IDENTITY, KIT.TIMBER)
	for k in 7:
		f.trim(Vector3(0.58, 2.24, 0.05), Vector3(x + 0.3, 2.3, -8.9 + k * 1.1), BIRCH, 0.0, Basis.IDENTITY, KIT.TIMBER)
	for y: float in [2.2, 3.32]:
		f.strip(Vector3(x + 0.52, y, -8.8), Vector3(x + 0.52, y, -2.4), 1.7, 3.4, 0.03)
	f.strips.append([Vector3(x + 1.3, 3.0, -8.6), Vector3(x + 1.3, 3.0, -2.6), 3.0, 2.0])
	var stock := ["helm_spotter", "helm_warden", "helm_seeker", "helm_ember", "helm_apex", "helm_ronin"]
	for k in 6:
		for j in 2:
			var at := Vector3(x + 0.33, 1.33 + j * 1.12, -8.35 + k * 1.1)
			f.turned([Vector2(0.13, -0.12), Vector2(0.13, -0.09), Vector2(0.05, -0.07), Vector2(0.05, 0.1)], at, KIT.PAINT, SLATE, 10)
			f.show(stock[(k + j * 3) % 6], at + Vector3(0, 0.27, 0), Basis(Vector3.UP, PI / 2.0))
	# Over them, a long panel in the shop's green.
	f.trim(Vector3(0.04, 1.3, 6.6), Vector3(x + 0.05, 4.4, -5.6), accent.darkened(0.55))
	for k in 3:
		f.trim(Vector3(0.02, 0.05, 6.6), Vector3(x + 0.08, 4.15 + k * 0.2, -5.6), WHITE)


## The right wall, by the street: the storage rigs worn by three dummies on
## a step before a birch board, kit folded in the drawers' tops beside them.
static func _packs(f: KIT.Fit) -> void:
	var x := KIT.HALF
	f.block(Vector3(0.08, 3.2, 3.5), Vector3(x - 0.08, 2.0, -3.85), KIT.TIMBER, BIRCH, true, 0.0, 2)
	f.strip(Vector3(x - 1.0, 3.62, -5.4), Vector3(x - 1.0, 3.62, -2.3), 4.2, 5.0, 0.05)
	f.trim(Vector3(1.05, 0.05, 3.5), Vector3(x - 0.55, 3.68, -3.85), WHITE)
	f.block(Vector3(0.95, 0.3, 3.5), Vector3(x - 0.5, 0.2, -3.85), KIT.PAINT, WHITE)
	f.block(Vector3(1.0, 0.05, 3.54), Vector3(x - 0.52, 0.375, -3.85), KIT.TIMBER, BIRCH, true, 0.0, 2)
	var stock := ["pack_rucksack", "pack_hauler", "pack_mule"]
	for k in 3:
		var z := -5.0 + k * 1.15
		f.form({"pack": stock[k], "look": {"build": "m" if k != 1 else "f", "body": "Field", "legs": "Field", "feet": "Field", "top": 2, "bottom": 2}},
				Vector3(x - 0.55, 0.4, z), -PI / 2.0 - 0.2 + 0.2 * k)
	var cloth: Array[Color] = [Color(0.36, 0.40, 0.28, 0.0), SLATE, Color(0.55, 0.47, 0.36, 0.0), Color(0.30, 0.33, 0.38, 0.0)]
	for k in 2:
		for j in 4 + k:
			f.pad(Vector3(0.42, 0.075, 0.36), Vector3(x - 0.3, 0.44 + j * 0.077, -4.42 + k * 1.15), 0.03, KIT.CLOTH, cloth[(k * 2 + j / 2) % 4])


## The right wall, by the counter: first aid on lit white shelves under a
## green cross.
static func _aid(f: KIT.Fit, accent: Color) -> void:
	var x := KIT.HALF
	f.bulk(Vector3(0.5, 3.4, 2.9), Vector3(x - 0.25, 1.75, -7.3))
	f.trim(Vector3(0.04, 3.3, 2.9), Vector3(x - 0.05, 1.8, -7.3), WHITE)
	for z: float in [-8.75, -7.3, -5.85]:
		f.trim(Vector3(0.48, 3.3, 0.05), Vector3(x - 0.26, 1.8, z), WHITE)
	for k in 6:
		var y := 0.2 + k * 0.6
		f.trim(Vector3(0.48, 0.05, 2.9), Vector3(x - 0.26, y, -7.3), WHITE)
		if k == 5:
			continue
		for j in 6:
			var z := -8.52 + j * 0.42 + (0.18 if j > 2 else 0.0)
			if k % 2 == 0:
				_kit_box(f, Vector3(x - 0.28, y + 0.03, z), accent, PI / 2.0)
			else:
				for i in 3:
					f.bar(Vector3(x - 0.34, y + 0.03, z - 0.1 + i * 0.11), Vector3(x - 0.34, y + 0.2, z - 0.1 + i * 0.11), 0.042,
							KIT.CARD if (i + j) % 3 else accent.darkened(0.25), 9)
	f.strip(Vector3(x - 0.62, 3.6, -8.7), Vector3(x - 0.62, 3.6, -5.9), 3.6, 4.0, 0.04)
	for size: Vector3 in [Vector3(0.05, 0.75, 0.25), Vector3(0.05, 0.25, 0.75)]:
		f.trim(size, Vector3(x - 0.09, 4.4, -7.3), accent, 1.5)


## A white first-aid case with a green cross on its lid's edge.
static func _kit_box(f: KIT.Fit, at: Vector3, accent: Color, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	f.pad(Vector3(0.34, 0.24, 0.2), at + Vector3(0, 0.12, 0), 0.025, KIT.PAINT, WHITE.lightened(0.3), false, turn)
	for s: float in [-1.0, 1.0]:
		for size: Vector3 in [Vector3(0.11, 0.035, 0.006), Vector3(0.035, 0.11, 0.006)]:
			f.trim(size, at + Vector3(0, 0.12, 0) + turn * Vector3(0, 0, s * 0.101), accent.darkened(0.2), 0.5, turn)
	f.trim(Vector3(0.12, 0.02, 0.03), at + Vector3(0, 0.25, 0), SLATE, 0.0, turn)


## Behind the counter: a stage along the back wall with the three kinds of
## flight rig on it, each before its own lit bay.
static func _stage(f: KIT.Fit, accent: Color) -> void:
	var z := KIT.BACK
	f.block(Vector3(12.4, 0.5, 1.5), Vector3(0, 0.27, z + 0.77), KIT.PAINT, WHITE)
	f.block(Vector3(12.5, 0.06, 1.56), Vector3(0, 0.55, z + 0.8), KIT.TIMBER, BIRCH, true, 0.0, 0)
	f.trim(Vector3(12.5, 0.03, 0.02), Vector3(0, 0.5, z + 1.59), accent, 1.4)
	f.trim(Vector3(12.4, 4.3, 0.06), Vector3(0, 2.75, z + 0.05), SLATE, 0.0, Basis.IDENTITY, KIT.PANEL)
	var rigs := ["boots_thruster", "wings_glide", "jetpack_mk1"]
	for k in 3:
		var x := -4.2 + k * 4.2
		f.block(Vector3(3.3, 3.5, 0.05), Vector3(x, 2.4, z + 0.12), KIT.SLATS, BIRCH, false, 0.0, 1)
		for s: float in [-1.0, 1.0]:
			f.trim(Vector3(0.05, 3.6, 0.2), Vector3(x + s * 1.68, 2.4, z + 0.15), WHITE)
		f.strip(Vector3(x - 1.5, 4.15, z + 0.35), Vector3(x + 1.5, 4.15, z + 0.35), 4.6, 6.0, 0.05)
		f.form({"rig": rigs[k], "spread": 0.8, "look": {"build": "m" if k != 1 else "f", "body": "Field", "legs": "Field", "feet": "Field"}},
				Vector3(x, 0.58, z + 0.95), 0.4 if k == 0 else PI - 0.25 + 0.25 * k)
