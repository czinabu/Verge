extends RefCounted
## Models for flight rigs, built in code like the rest of the greybox gear:
## hard-edged armor plates in dark paint, layered and chamfered, with flat
## slot thrusters and lit seams (Caleb's pick, "angular and tactical"; no
## tube or cylinder anywhere). Plain materials only, so a home base can
## build them headless; `Look` weathers them when the art layer is on.
##
## The item's stats pick the shape, as they pick how it flies (`FlightRig`):
##   jetpack - an armored exo pack: two shoulder plates over a screen, plates
##             lapping down the spine, and a wedge block either side that
##             splays out to a wide slot thruster, canted so the flames
##             clear the legs.
##   boots   - a shell of flat facets laid on each shin (`fit_shell`) with a
##             wedge thruster down its back, and a small stabilizer between
##             the shoulder blades (the jetpack stays the rig with a real
##             pack) whose two little slots burn with them.
##   wings   - a slim pack of two shells with an open slot down each side.
##             The wings lie folded in it and open like a machine: the
##             shoulder plates shrug aside, the arm swings out of its slot,
##             the elbow snaps straight, the tip runs out and the blades fan
##             out one after another (`set_wing_spread`).
## Each Mk looks more advanced than the one below it (Caleb's ask, "cooler
## and more advanced"): a Mk1 is plain field kit, a Mk2 adds plates and lit
## seams, and a Mk3 is near black, layered again and lit all over in its
## rarity's colour (`tier_look`).
##
## Every piece that moves on its own is one mesh, and every one of them wears
## the same material: the paint is in the vertices, and a vertex's alpha says
## how much it glows (1 not at all, `Look._worn`). A model is built once an
## item and copied from then on (`_kept`).
##
## Every model is built for a wearer facing -Z, the Actor's forward, so the
## back is +Z. Back models put their origin on the spine at chest height;
## boots put theirs at the ankle. Named children the skin uses:
##   "Nozzle*"     Marker3D, flame start, pointing down (-Y), scaled so the
##                 flame is as flat as its slot. Its meta "flame" is
##                 Vector2(radius, length) for the flame. A nozzle that may
##                 turn hangs under a "Vector*" node.
##   "WingL/R"     Node3D hinges; `set_wing_spread` opens and folds them.
##                 "Panel" is the upper arm, then "Fore" and "Tip", with
##                 "Blade0".. on each; "TipLight" (`wing_tip`) is the end.
##   "DoorL/R"     the shoulder plates over a wing's joint.
##   "Folded"      both wings and doors stowed, as one mesh, shown in their
##                 place while they are folded away.
##   "Shell"       a boot's plates, laid on the leg by `fit_shell`.
##   "HeatDisplay" Marker3D on a jetpack or wing pack: a clear flat face, looking back (+Z),
##                 kept free for an in-world heat readout. Its meta "size"
##                 (Vector2, meters) is the room there is.
##   "MountL/R"    Marker3D on a back rig: the face of the flush lock strip
##                 on each back corner, where a holstered long weapon is
##                 clamped. +Y runs up the strip (leaning out at the top, so
##                 the two weapons stand in a slight V) and +X points
##                 straight out of its face on the right side, into it on
##                 the left; the face is turned `mount_turn` from straight
##                 out toward the back, behind the shoulder blade.

const Self := preload("res://core/visual/rig_model.gd")

const DARK := Color(0.075, 0.08, 0.085)
## The harness plate against the back: lighter than the pack's dark trim,
## so in a side view it reads as part of the pack, not as a gap.
const HARNESS := Color(0.3, 0.31, 0.32)
const STEEL := Color(0.42, 0.42, 0.44)
const STRAP := Color(0.09, 0.085, 0.08)
const SEAM := Color(0.06, 0.06, 0.065)
## How hard a lit seam glows.
const GLOW := 1.5
## Where a back rig's shoulder straps run, either side of the spine, how
## wide they are, and the top of the harness plate they come out of.
const STRAP_X := 0.1
const STRAP_WIDTH := 0.05
const HARNESS_TOP := 0.15
## How thick a spread wing is at its arm, for keeping limbs off it.
const WING_THICK := 0.032
## The heights up the leg a boot's shell is fitted at, and its flat sides.
const SHELL_UP: Array[float] = [0.028, 0.05, 0.078, 0.104, 0.128]
const FACETS := 12
## How far a boot's heel thruster stands off the back of the leg.
const HEEL_GAP := 0.007

## How far each lock strip leans out at the top, and how far its face turns
## from straight out toward the back (all the way: a clamped weapon stands
## edge on behind the pack, slim from behind and clear of the arm).
var mount_lean := deg_to_rad(6.0)
var mount_turn := deg_to_rad(90.0)
## How far a jetpack's nozzles cant out and back from straight down, so the
## flames clear the legs (Caleb: no thruster may touch a leg, measured in
## `tests/flight_body_tests.gd`).
var nozzle_cant := 0.16
var nozzle_back_cant := 0.3
## The longer Mk3 exhaust needs extra clearance behind the knee in cruise.
var long_nozzle_back_cant := 0.35

static var _models := {}
static var _shells := {}
static var _paint: StandardMaterial3D


## Which model an item gets: "jetpack", "boots", "wings", or "" if it is not a
## flight rig.
static func kind_for(id: String) -> String:
	if not ItemDB.has_tag(id, "flight_rig"):
		return ""
	var stats := ItemDB.item_stats(id)
	if float(stats.get("glide_fall_speed", 0.0)) > 0.0:
		return "wings"
	if int(stats.get("max_charges", 0)) > 0:
		return "boots"
	return "jetpack"


## How a rig's tier dresses it: "main" for its armor, "second" for the
## plates between and "glow" for its lights. A Mk1 is field drab, a Mk2
## darker, and a Mk3 near-black lit in its rarity's colour.
static func tier_look(id: String) -> Dictionary:
	var tier := tier_of(id)
	var glow: Color = ItemDB.RARITY_COLORS[ItemDB.item_rarity(id)]
	glow.s = minf(glow.s * 1.3, 1.0)
	var main: Color = [Color(0.31, 0.325, 0.28), Color(0.25, 0.27, 0.25), Color(0.15, 0.16, 0.175)][tier - 1]
	var second: Color = [Color(0.38, 0.375, 0.32), Color(0.35, 0.355, 0.32), Color(0.235, 0.245, 0.265)][tier - 1]
	return {"main": main, "second": second, "glow": glow, "lit": Color(glow, 0.0)}


static func tier_of(id: String) -> int:
	return clampi(int(ItemDB.item_stats(id).get("tier", 1)), 1, 3)


## The part worn on the back, or null for rigs worn only on the feet.
static func build_back(id: String) -> Node3D:
	var kind := kind_for(id)
	if kind == "":
		return null
	return _kept(id, func() -> Node3D:
		var maker := Self.new()
		match kind:
			"jetpack":
				return maker._jetpack(id)
			"wings":
				return maker._wing_pack(id)
		return maker._stabilizers(id))


## One boot thruster. `side` is -1 for the left foot, 1 for the right. Null
## for rigs that put nothing on the feet.
static func build_boot(id: String, side: float) -> Node3D:
	if kind_for(id) != "boots":
		return null
	return _kept("%s/%d" % [id, int(side)], func() -> Node3D: return Self.new()._boot(id, side))


## A copy of the model `make` builds, which is built once: the copies share
## its meshes, so a crowd in the same rig costs one build and draws alike.
static func _kept(key: String, make: Callable) -> Node3D:
	if not _models.has(key):
		var model: Node3D = make.call()
		for node in model.find_children("*", "", true, false):
			node.owner = model
		var packed := PackedScene.new()
		packed.pack(model)
		model.free()
		_models[key] = packed
	return (_models[key] as PackedScene).instantiate() as Node3D


## Poses a wing pack: 0 folded into the pack, 1 spread to glide, joint by
## joint like a machine unfolding (Caleb's ask): the shoulder plates shrug
## aside, the folded arm swings out through the pack's side slot, the elbow
## snaps straight, the tip runs out and the blades fan out one after
## another. Nothing passes through anything on the way
## (`tests/rig_remodel_tests.gd`).
## `roll` (-1..1, positive banking right) twists the two wings opposite ways
## like ailerons, and `trim` (-1 flare .. 1 dive) pitches both together.
## The rest is how the wings answer the air (the style pass, Caleb's call):
## `sweep` (0..1) tucks them in for a dive or a climb, the arm swept back,
## the elbow folded and the fan mostly shut, as a falcon's stoop; `flex`
## (0..1) bends the tips up under load in a hard turn or pull, and `flutter`
## (radians) shakes them, as near a stall.
static func set_wing_spread(back: Node3D, amount: float, roll := 0.0, trim := 0.0,
		sweep := 0.0, flex := 0.0, flutter := 0.0) -> void:
	if back == null or not back.has_node("WingL"):
		return
	var t := clampf(amount, 0.0, 1.0)
	var tuck := clampf(sweep, 0.0, 1.0)
	var out := t > 0.001
	var folded := back.get_node_or_null("Folded") as Node3D
	if folded != null:
		folded.visible = not out
	# The joints below the shoulder only move while the wings open or tuck.
	var joints := Vector2(t, tuck)
	var moved: bool = back.get_meta("joints", Vector2.INF) != joints
	back.set_meta("joints", joints)
	back.set_meta("spread", t)
	var live := smoothstep(0.88, 1.0, t)
	var swing := _drive(t, 0.1, 0.42, 0.7)
	var elbow := _drive(t, 0.36, 0.66, 0.9)
	var shrug := _drive(t, 0.0, 0.16) - 0.55 * smoothstep(0.42, 0.6, t)
	for s: float in [-1.0, 1.0]:
		var end := "L" if s < 0.0 else "R"
		var hinge := back.get_node("Wing" + end) as Node3D
		var door := back.get_node("Door" + end) as Node3D
		hinge.visible = out
		door.visible = out
		# The arm hangs down inside the pack and swings out through its slot.
		var down := (1.0 - swing) * PI * 0.5 + (tuck * 0.55 + maxf(trim, -0.4) * 0.2) * live
		var twist := (s * roll * 0.35 - trim * 0.22 + flutter * s) * live
		var bend := s * clampf(flex, 0.0, 1.0) * 0.28 * live
		hinge.basis = Basis((hinge.get_meta("stowed") as Quaternion).slerp(hinge.get_meta("spread"), clampf(swing, 0.0, 1.0))) \
				* Basis(Vector3.UP, -s * down) * Basis(Vector3.BACK, bend) * Basis(Vector3.RIGHT, twist)
		if not moved:
			continue
		# In its own plane: a weapon clamped behind it is never touched.
		door.transform = Transform3D(Basis(Vector3.BACK, -s * 0.2 * shrug), Vector3(s * 0.016 * shrug, 0.016 * shrug, 0.0))
		var arm := hinge.get_node("Panel") as Node3D
		var fore := arm.get_node("Fore") as Node3D
		var tip := fore.get_node("Tip") as Node3D
		# The fore arm lies flat against the upper arm on a layer of its own,
		# and only comes up level with it once it has swung clear.
		fore.basis = Basis(Vector3.UP, -s * ((1.0 - elbow) * PI + (0.26 + tuck * 0.5) * live + 0.26 * elbow * (1.0 - live)))
		fore.position.y = -0.0275 * (1.0 - smoothstep(0.72, 1.0, elbow))
		tip.position = (tip.get_meta("in") as Vector3).lerp(tip.get_meta("home"), _drive(t, 0.56, 0.76, 0.6))
		var fan := 0.0
		for holder: Node3D in [arm, fore, tip]:
			for blade: Node3D in holder.get_children():
				if not blade.has_meta("open"):
					continue
				var order: int = blade.get_meta("order")
				var turn := _drive(t, 0.62 + order * 0.028, 0.8 + order * 0.03, 1.4) * (1.0 - tuck * live * 0.72)
				blade.position = (blade.get_meta("in") as Vector3).lerp(blade.get_meta("home"), clampf(turn, 0.0, 1.0))
				blade.basis = Basis(Vector3.UP, -s * lerpf(blade.get_meta("shut"), blade.get_meta("open"), turn))
				fan += turn / BLADES
		hinge.set_meta("fan", clampf(fan, 0.0, 1.0))


## A joint driven home: quick, a hair past, and back.
static func _drive(t: float, from: float, to: float, over := 1.1) -> float:
	var x := clampf((t - from) / (to - from), 0.0, 1.0) - 1.0
	return 1.0 + (over + 1.0) * x * x * x + over * x * x


## The end of a wing (`side` -1 left, 1 right), or null without wings.
static func wing_tip(back: Node3D, side: float) -> Node3D:
	return back.get_node_or_null(("WingL" if side < 0.0 else "WingR") + "/Panel/Fore/Tip/TipLight") as Node3D


## What a wing covers now, for keeping limbs off it: [node, from, to, lead,
## trail at `from`, trail at `to`] for each of its two arms, in that node's
## frame. `from` and `to` run out along the span, `lead` and the trails back
## along the chord (+Z), and it is `WING_THICK` deep.
static func wing_spans(hinge: Node3D) -> Array:
	var fan: float = hinge.get_meta("fan", 0.0)
	var arm := hinge.get_node("Panel") as Node3D
	var fore := arm.get_node("Fore") as Node3D
	var tip := (fore.get_node("Tip") as Node3D).position.x
	return [[arm, 0.0, 0.335, -0.05, 0.05 + 0.23 * fan, 0.05 + 0.23 * fan],
			[fore, 0.0, absf(tip) + 0.27, -0.034, 0.034 + 0.23 * fan, 0.02 + 0.14 * fan]]


## Every flame start in a model.
static func nozzles(model: Node3D) -> Array[Marker3D]:
	var out: Array[Marker3D] = []
	if model == null:
		return out
	for node in model.find_children("Nozzle*", "Marker3D", true, false):
		out.append(node as Marker3D)
	return out


# --- Jetpack ---------------------------------------------------------------------

func _jetpack(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Jetpack"
	var tier := tier_of(id)
	var c := tier_look(id)
	var pack := Cut.new()
	_straps(root)
	pack.plate(Cut.mirrored([0.1, 0.15, 0.13, 0.1, 0.12, -0.18, 0.06, -0.26]), 0.028, 0.006, HARNESS, _at(0, 0, 0.003))
	pack.plate(Cut.mirrored([0.09, 0.2, 0.15, 0.13, 0.12, -0.06, 0.05, -0.26]), 0.05, 0.015, DARK, _at(0, 0, 0.03))
	# The yoke: two shoulder-blade plates meeting in a V.
	for s: float in [-1.0, 1.0]:
		pack.plate(Cut.sided([0.008, 0.115, 0.05, 0.215, 0.125, 0.195, 0.168, 0.12, 0.12, 0.075, 0.075, 0.09], s), 0.045, 0.014, c.main, _at(0, 0, 0.075))
		var face := 0.12
		if tier >= 3:
			# A second plate laid over it, a lit gap under its edge.
			pack.plate(Cut.sided([0.036, 0.13, 0.064, 0.192, 0.112, 0.18, 0.138, 0.128, 0.112, 0.104, 0.08, 0.114], s), 0.004, 0.001, c.lit, _at(0, 0, 0.1175))
			pack.plate(Cut.sided([0.042, 0.134, 0.068, 0.187, 0.109, 0.175, 0.131, 0.129, 0.11, 0.11, 0.082, 0.119], s), 0.013, 0.005, c.second, _at(0, 0, 0.12))
			face = 0.133
		_pips(pack, tier, s, Vector3(s * 0.082, 0.147, face), c.lit)
	# Under it the screen, and plates lapping down the spine, lit in the gaps.
	pack.plate(Cut.mirrored([0.085, 0.09, 0.1, 0.06, 0.092, -0.075, 0.05, -0.095]), 0.052, 0.014, c.second, _at(0, 0, 0.075))
	_screen(root, pack, Vector3(0, 0.0, 0.126))
	_spine(pack, tier, 0.082, 0.016, -0.105, 0.044, 0.04, 0.006, 0.078, c)
	# The thruster blocks: flat wedges that splay out from under the shoulder
	# plates to a wide slot. A stronger pack's are longer and wider.
	var tall: float = [0.9, 1.0, 1.07][tier - 1]
	var wide: float = [0.92, 1.0, 1.06][tier - 1]
	for s: float in [-1.0, 1.0]:
		var end := "L" if s < 0.0 else "R"
		var at := Transform3D(Basis(Vector3.FORWARD, s * nozzle_cant), Vector3(s * 0.142, 0.0, 0.03))
		pack.plate(Cut.sided([-0.026, 0.13, 0.014, 0.13, 0.034 * wide, 0.08, 0.062 * wide, -0.12 * tall, 0.05 * wide, -0.18 * tall, -0.05, -0.18 * tall, -0.052, -0.06], s),
				0.09, 0.016, c.second, at)
		var laps := 2 if tier == 1 else 3
		for k in laps:
			var step := 0.255 / laps * tall
			var top := 0.1 - k * step
			var out := (0.03 + k * 0.033 / laps) * wide
			pack.plate(Cut.sided([-0.026 - k * 0.021 / laps, top - 0.012, out - 0.014, top, out, top - 0.026, out + 0.002, top - step + 0.011, -0.03 - k * 0.021 / laps, top - step - 0.015], s),
					0.013, 0.006, c.main, at * _at(0, 0, 0.088, Basis(Vector3.RIGHT, 0.05)))
			if k > 0 and tier >= 2:
				pack.box(Vector3(0.05 + k * 0.012, 0.004, 0.004), c.lit, at * _at(s * 0.004, top + 0.005, 0.093, Basis(Vector3.BACK, s * 0.2)))
		if tier >= 2:
			# An intake over the block, its throat lit on a Mk3.
			pack.hull([[0.118, 0.026, 0.04, 0.008, 0, 0.04], [0.158, 0.019, 0.026, 0.006, 0, 0.03]], c.main, at)
			pack.box(Vector3(0.026, 0.004, 0.034), c.lit if tier >= 3 else DARK, at * _at(0, 0.158, 0.03))
		if tier >= 3:
			# Lit slats down the block's outer flank.
			for k in 4:
				pack.box(Vector3(0.006, 0.005, 0.05), c.lit, at * _at(s * (0.045 + k * 0.0045) * wide, 0.02 - k * 0.03, 0.04, Basis(Vector3.BACK, s * 0.14)))
		_lock(root, pack, s, Vector3(s * 0.142, -0.02, 0.129), c.lit)
		# The slot thruster, on a joint of its own.
		var vector := Node3D.new()
		vector.name = "Vector" + end
		var cant := long_nozzle_back_cant if tier >= 3 else nozzle_back_cant
		vector.transform = at * _at(0, -0.186 * tall, 0.045, Basis(Vector3.RIGHT, -cant))
		root.add_child(vector)
		var jet := Cut.new()
		_slot_jet(vector, jet, Transform3D.IDENTITY, "Nozzle" + end, 0.052 * wide, 0.036, 1.0, tier, c,
				Vector2(0.042, [0.55, 0.7, 0.85][tier - 1]))
		jet.put(vector)
	pack.put(root)
	return root


# --- Pieces the rigs share --------------------------------------------------------

static func _at(x: float, y: float, z: float, basis := Basis.IDENTITY) -> Transform3D:
	return Transform3D(basis, Vector3(x, y, z))


## The tier in lit bars, slanted: one a Mk.
func _pips(to: Cut, tier: int, s: float, at: Vector3, lit: Color) -> void:
	for i in tier:
		to.box(Vector3(0.0055, 0.02, 0.003), lit, Transform3D(Basis(Vector3.BACK, -s * 0.45), at + Vector3(s * i * 0.012, 0, 0)))


## Chevron plates lapping down the spine below the screen, narrower and
## shallower each: `top` is the first's middle, `step` how far down the next
## is. A Mk1 has two and only the first is lit.
func _spine(to: Cut, tier: int, wide: float, narrow: float, top: float, step: float, deep: float, thin: float, z: float, c: Dictionary) -> void:
	for i in (2 if tier == 1 else 3):
		var w := wide - i * narrow
		var y := top - i * step
		var depth := deep - i * thin
		to.plate(Cut.mirrored([0.0, y - 0.012, w, y + 0.022, w * 0.92, y - 0.016, 0.0, y - 0.05]), depth, 0.008, c.main, _at(0, 0, z))
		if i > 0 and tier == 1:
			continue
		var tall := 0.006 if tier >= 3 else 0.004
		for s: float in [-1.0, 1.0]:
			to.box(Vector3(w * 0.95, tall, 0.004), c.lit, _at(s * w * 0.5, y + 0.012, z + depth - 0.0095, Basis(Vector3.BACK, s * 0.38)))


## A flat slot thruster at `xf` pointing down, `w` and `d` its half width
## and depth before `size`: a wedge shroud that flares sideways, a lit slit
## with vanes across it, and a longer armor lip behind. Nothing round.
func _slot_jet(root: Node3D, to: Cut, xf: Transform3D, called: String, w: float, d: float, size: float, tier: int, c: Dictionary, flame: Vector2) -> void:
	var at := xf * Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO)
	to.hull([[0.012, w * 0.84, d * 0.9, 0.006, 0, 0], [-0.034, w, d * 0.74, 0.005, 0, 0]], DARK, at)
	to.box(Vector3(w * 1.8, 0.004, d * 0.86), c.lit, at * _at(0, -0.0345, 0))
	var vanes := 3 + tier
	for i in vanes:
		to.box(Vector3(0.0035, 0.016, d * 1.2), DARK, at * _at((i - (vanes - 1) * 0.5) * w * 1.44 / (vanes - 1), -0.034, 0))
	for k: float in [-1.0, 1.0]:
		var drop := 0.05 if k > 0.0 else 0.038
		to.plate(Cut.mirrored([w * 0.8, 0.006, w * 1.06, -0.026, w * 0.8, -drop, w * 0.3, -drop + 0.009]), 0.008, 0.003, STEEL,
				at * _at(0, 0, k * d * 0.86 - 0.004, Basis(Vector3.RIGHT, k * 0.12)), true)
		if k > 0.0 and tier >= 3:
			to.box(Vector3(w * 1.1, 0.004, 0.003), c.lit, at * _at(0, -0.012, d * 0.86 + 0.0065, Basis(Vector3.RIGHT, 0.12)))
	var nozzle := Marker3D.new()
	nozzle.name = called
	nozzle.transform = xf * Transform3D(Basis.from_scale(Vector3(1.3, 1.0, 0.55)), Vector3(0, -0.04 * size, 0))
	nozzle.set_meta("flame", flame)
	root.add_child(nozzle)


## A flush lock strip for a holstered weapon on the pack's own back face,
## its two pads lit. Nothing sticks out of it while it is empty.
func _lock(root: Node3D, to: Cut, s: float, at: Vector3, lit: Color, half := 0.14) -> void:
	var basis := Basis(Vector3.BACK, -s * mount_lean)
	var xf := Transform3D(basis, at)
	to.plate(Cut.mirrored([0.007, half, 0.012, half - 0.012, 0.012, 0.012 - half, 0.007, -half]), 0.008, 0.003, DARK, xf)
	for y: float in [0.025 - half, half - 0.025]:
		to.box(Vector3(0.009, 0.014, 0.003), lit, xf * _at(0, y, 0.0085))
	var mount := Marker3D.new()
	mount.name = "Mount" + ("L" if s < 0.0 else "R")
	mount.transform = Transform3D(basis * Basis(Vector3.UP, -s * mount_turn), at + Vector3(0, 0, 0.008))
	root.add_child(mount)


## The bezel of a heat readout and the clear face it is drawn on.
func _screen(root: Node3D, to: Cut, at: Vector3) -> void:
	var size := Vector2(0.13, 0.13)
	var w := size.x * 0.5 + 0.012
	var h := size.y * 0.5 + 0.012
	to.plate(Cut.mirrored([w - 0.02, h, w, h - 0.02, w, -h + 0.02, w - 0.02, -h]), 0.006, 0.003, DARK, _at(at.x, at.y, at.z))
	var display := Marker3D.new()
	display.name = "HeatDisplay"
	display.position = at + Vector3(0, 0, 0.007)
	display.set_meta("size", size)
	root.add_child(display)


## Shoulder straps for a wearer of no particular shape: a body wearing the
## rig lays its own over its shoulders and armor (`ActorSkin._fit_straps`)
## and hides these.
func _straps(root: Node3D) -> void:
	var straps := Node3D.new()
	straps.name = "Straps"
	root.add_child(straps)
	var cut := Cut.new()
	for x: float in [-STRAP_X, STRAP_X]:
		cut.box(Vector3(STRAP_WIDTH, 0.026, 0.26), STRAP, _at(x, 0.13, -0.1))
		cut.box(Vector3(STRAP_WIDTH, 0.24, 0.02), STRAP, _at(x, 0.02, -0.225))
		cut.box(Vector3(STRAP_WIDTH + 0.008, 0.028, 0.026), STEEL, _at(x, -0.08, -0.228))
	cut.put(straps)


# --- Boots' stabilizers -------------------------------------------------------------

## The boots' stabilizers: a slim plate between the shoulder blades with a
## small wedge either side of the spine, canted out, each with a little slot
## that burns with the boots (Caleb's call: small, stabilizers, so the
## jetpack stays the rig with a real pack), and the lock strips every back
## rig has. One mesh: nothing on it moves.
func _stabilizers(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Stabilizers"
	var tier := tier_of(id)
	var c := tier_look(id)
	var cut := Cut.new()
	_straps(root)
	cut.plate(Cut.mirrored([0.035, 0.085, 0.062, 0.04, 0.05, -0.07, 0.02, -0.115]), 0.05, 0.012, DARK, _at(0, 0, 0.012))
	cut.plate(Cut.mirrored([0.022, 0.065, 0.042, 0.03, 0.032, -0.055, 0.012, -0.085]), 0.014, 0.006, c.main, _at(0, 0, 0.06))
	if tier >= 2:
		cut.box(Vector3(0.005, 0.07, 0.004), c.lit, _at(0, -0.02, 0.075))
	if tier >= 3:
		for s: float in [-1.0, 1.0]:
			for k in 2:
				cut.box(Vector3(0.022, 0.004, 0.004), c.lit, _at(s * 0.0155, -0.02 - k * 0.022, 0.0745, Basis(Vector3.BACK, s * 0.5)))
	for i in tier:
		cut.box(Vector3(0.016, 0.0045, 0.003), c.lit, _at(0, 0.026 + i * 0.01, 0.0745))
	for s: float in [-1.0, 1.0]:
		var at := Transform3D(Basis(Vector3.FORWARD, s * 0.22), Vector3(s * 0.068, -0.02, 0.03))
		cut.plate(Cut.sided([-0.014, 0.085, 0.006, 0.085, 0.026, -0.03, 0.02, -0.05, -0.022, -0.05], s), 0.034, 0.008, c.second, at)
		cut.plate(Cut.sided([-0.012, 0.074, 0.005, 0.077, 0.02, -0.022, -0.017, -0.04], s), 0.008, 0.004, c.main, at * _at(0, 0, 0.032))
		# Leant further back than a jetpack's: this plate lies closest to the
		# back, straight over the legs of a body lying in a cruise.
		_slot_jet(root, cut, at * _at(0, -0.052, 0.016, Basis(Vector3.RIGHT, -nozzle_back_cant - 0.25)), "Nozzle" + ("L" if s < 0.0 else "R"),
				0.046, 0.034, 0.5, tier, c, Vector2(0.014, 0.2))
		_lock(root, cut, s, Vector3(s * 0.073, -0.005, 0.066), c.lit, 0.075)
	cut.put(root)
	return root


# --- Wings ----------------------------------------------------------------------

## How many blades a wing fans.
const BLADES := 7


func _wing_pack(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "WingPack"
	var tier := tier_of(id)
	var c := tier_look(id)
	var pack := Cut.new()
	_straps(root)
	pack.plate(Cut.mirrored([0.08, 0.15, 0.11, 0.1, 0.11, -0.19, 0.07, -0.26]), 0.023, 0.005, HARNESS, _at(0, 0, 0.003))
	# Two shells with an open slot between them down each side: the folded
	# wings lie in it and swing out through it, touching nothing.
	var outline := Cut.mirrored([0.085, 0.2, 0.15, 0.135, 0.15, -0.195, 0.095, -0.285])
	pack.plate(outline, 0.009, 0.003, DARK, _at(0, 0, 0.026))
	pack.plate(outline, 0.016, 0.01, DARK, _at(0, 0, 0.096))
	pack.box(Vector3(0.012, 0.47, 0.064), DARK, _at(0, -0.04, 0.0655))
	pack.box(Vector3(0.17, 0.018, 0.064), DARK, _at(0, -0.274, 0.0655))
	var laps := 2 if tier == 1 else 3
	for s: float in [-1.0, 1.0]:
		for k in laps:
			var step := 0.255 / laps
			var y := 0.055 - k * step
			pack.plate(Cut.sided([0.1, y + 0.014, 0.147, y - 0.004, 0.143, y - step + 0.006, 0.097, y - step + 0.022], s), 0.018, 0.006, c.main, _at(0, 0, 0.106))
			if tier >= 3:
				pack.box(Vector3(0.04, 0.004, 0.004), c.lit, _at(s * 0.122, y - step + 0.013, 0.113, Basis(Vector3.BACK, -s * 0.36)))
	pack.plate(Cut.mirrored([0.08, 0.09, 0.09, 0.06, 0.085, -0.055, 0.05, -0.08]), 0.02, 0.01, c.second, _at(0, 0, 0.106))
	_spine(pack, tier, 0.082, 0.012, -0.1, 0.047, 0.02, 0.004, 0.106, c)
	_screen(root, pack, Vector3(0, 0.02, 0.123))
	# One short launch thruster at the bottom, its flame leant back off the
	# seat and the legs, as a jetpack's is.
	var vector := Node3D.new()
	vector.name = "Vector"
	vector.transform = _at(0, -0.296, 0.066, Basis(Vector3.RIGHT, -nozzle_back_cant))
	root.add_child(vector)
	var jet := Cut.new()
	_slot_jet(vector, jet, Transform3D.IDENTITY, "Nozzle", 0.056, 0.032, 1.0, tier, c, Vector2(0.036, 0.5))
	jet.put(vector)
	for s: float in [-1.0, 1.0]:
		var end := "L" if s < 0.0 else "R"
		_lock(root, pack, s, Vector3(s * 0.129, -0.07, 0.123), c.lit, 0.12)
		var door := Node3D.new()
		door.name = "Door" + end
		root.add_child(door)
		var plate := Cut.new()
		plate.plate(Cut.sided([0.008, 0.115, 0.05, 0.205, 0.112, 0.19, 0.151, 0.125, 0.128, 0.076, 0.075, 0.092], s), 0.024, 0.01, c.main, _at(0, 0, 0.1065))
		if tier >= 3:
			for k in 2:
				plate.box(Vector3(0.05, 0.004, 0.003), c.lit, _at(s * 0.096, 0.112 + k * 0.014, 0.1305, Basis(Vector3.BACK, s * 0.35)))
		_pips(plate, tier, s, Vector3(s * 0.066, 0.158, 0.1305), c.lit)
		plate.put(door)
		root.add_child(_wing(s, tier, c))
	pack.put(root)
	# Folded away, the wings are one still mesh in the pack.
	set_wing_spread(root, 0.0)
	var still := Cut.new()
	for part: String in ["WingL", "WingR", "DoorL", "DoorR"]:
		for node in root.get_node(part).find_children("*", "MeshInstance3D", true, false):
			var xf := Transform3D.IDENTITY
			var up: Node = node
			while up != root:
				xf = (up as Node3D).transform * xf
				up = up.get_parent()
			still.take((node as MeshInstance3D).mesh, xf)
	still.put(root, "Folded")
	return root


## A folding wing built to stow in the pack: a shoulder joint, an upper
## arm, an elbow, a fore arm with a tip that slides into it, and hard
## blades that lie inside the arms, each on a layer of its own. Local X runs
## out along the span, Z back toward the feet, Y out of the back.
func _wing(s: float, tier: int, c: Dictionary) -> Node3D:
	var hinge := Node3D.new()
	hinge.name = "WingL" if s < 0.0 else "WingR"
	hinge.position = Vector3(s * 0.071, 0.13, 0.078)
	var flat := Quaternion(Vector3(1, 0, 0), PI / 2.0)
	hinge.set_meta("stowed", flat)
	hinge.set_meta("spread", Quaternion(Vector3(0, 1, 0), -s * 0.03) * flat)
	var edge: Color = c.lit if tier >= 2 else SEAM
	var arm := _joint(hinge, "Panel", Vector3.ZERO)
	var cut := Cut.new()
	cut.wing_plate(s, [-0.035, -0.032, 0.0, -0.05, 0.12, -0.05, 0.33, -0.04, 0.375, -0.012, 0.365, 0.034, 0.33, 0.046, 0.0, 0.05, -0.035, 0.03], 0.026, c.main)
	cut.wing_plate(s, [0.04, -0.022, 0.2, -0.022, 0.28, 0.0, 0.2, 0.026, 0.04, 0.026], 0.030, DARK)
	cut.wing_plate(s, [0.305, 0.0, 0.32, -0.03, 0.35, -0.03, 0.368, 0.0, 0.35, 0.03, 0.32, 0.03], 0.031, DARK)
	cut.wing_line(s, Vector2(0.0, -0.049), Vector2(0.33, -0.039), 0.004, 0.009, edge)
	if tier >= 3:
		for k in 3:
			cut.wing_line(s, Vector2(0.07 + k * 0.03, -0.018), Vector2(0.085 + k * 0.03, 0.02), 0.005, 0.031, c.lit)
	cut.put(arm)
	var fore := _joint(arm, "Fore", Vector3(s * 0.335, 0, 0))
	cut = Cut.new()
	cut.wing_plate(s, [-0.03, -0.016, -0.01, -0.034, 0.26, -0.03, 0.315, -0.012, 0.315, 0.026, 0.0, 0.034, -0.03, 0.02], 0.022, c.second)
	cut.wing_line(s, Vector2(0.02, -0.033), Vector2(0.25, -0.029), 0.004, 0.009, edge)
	cut.put(fore)
	var tip := _joint(fore, "Tip", Vector3.ZERO)
	tip.set_meta("in", Vector3(s * 0.02, 0, 0))
	tip.set_meta("home", Vector3(s * 0.285, 0, 0))
	cut = Cut.new()
	cut.wing_plate(s, [0.0, -0.018, 0.2, -0.014, 0.27, 0.004, 0.25, 0.018, 0.0, 0.02], 0.014, c.main)
	cut.box(Vector3(0.012, 0.0142, 0.01), c.lit, _at(s * 0.262, 0, 0.006))
	cut.put(tip)
	var end := Marker3D.new()
	end.name = "TipLight"
	end.position = Vector3(s * 0.262, 0, 0.006)
	tip.add_child(end)
	# [holder, stowed at, open at, length, width, stowed angle, open angle, layer]
	var plan := [
		[arm, 0.075, 0.115, 0.275, 0.062, 0.0, 1.34, -0.0075],
		[arm, 0.07, 0.215, 0.285, 0.06, 0.0, 1.24, 0.0],
		[arm, 0.31, 0.318, 0.295, 0.058, PI, 1.12, 0.0075],
		[fore, 0.03, 0.09, 0.27, 0.048, 0.0, 1.0, -0.0065],
		[fore, 0.29, 0.22, 0.275, 0.046, PI, 0.88, 0.0065],
		[tip, 0.0, 0.06, 0.265, 0.03, 0.0, 0.74, -0.0035],
		[tip, 0.0, 0.175, 0.265, 0.03, 0.0, 0.5, 0.0035]]
	var lit_blades: Array = [[], [2, 6], range(BLADES)][tier - 1]
	for i in BLADES:
		var b: Array = plan[i]
		var reach: float = b[3]
		var wide: float = b[4]
		var blade := _joint(b[0], "Blade%d" % i, Vector3.ZERO)
		cut = Cut.new()
		cut.wing_plate(s, [-0.014, -wide * 0.3, 0.02, -wide * 0.5, reach - 0.055, -wide * 0.5, reach, wide * 0.1, reach - 0.03, wide * 0.5, 0.02, wide * 0.5, -0.014, wide * 0.25],
				0.0058, c.main if i % 2 == 0 else c.second)
		cut.wing_line(s, Vector2(0.05, 0.0), Vector2(reach - 0.07, 0.0), 0.005, 0.0064, c.lit if i in lit_blades else SEAM)
		cut.put(blade)
		blade.set_meta("in", Vector3(s * float(b[1]), b[7], 0))
		blade.set_meta("home", Vector3(s * float(b[2]), b[7], 0))
		blade.set_meta("shut", b[5])
		blade.set_meta("open", b[6])
		blade.set_meta("order", i)
	return hinge


func _joint(parent: Node3D, called: String, at: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.name = called
	joint.position = at
	parent.add_child(joint)
	return joint


# --- Boots ----------------------------------------------------------------------

func _boot(id: String, side: float) -> Node3D:
	var root := Node3D.new()
	root.name = "BootL" if side < 0.0 else "BootR"
	root.set_meta("rig", id)
	var tier := tier_of(id)
	var c := tier_look(id)
	# The heel thruster: a flat wedge lying along the back of the calf, wide
	# at its slot.
	var heel := _joint(root, "Heel", Vector3.ZERO)
	var cut := Cut.new()
	cut.plate(Cut.mirrored([0.014, 0.135, 0.024, 0.115, 0.036, 0.03, 0.034, 0.008]), 0.034, 0.009, c.second)
	var step: float = [0.0, 0.05, 0.034][tier - 1]
	for k in tier:
		var top := 0.128 - k * step
		var foot := top - (0.108 if tier == 1 else step + 0.022)
		cut.plate(Cut.mirrored([0.0, top, 0.017 + k * 0.005, top - 0.016, 0.021 + k * 0.005 + (0.007 if tier == 1 else 0.0), foot + 0.018, 0.0, foot]),
				0.009, 0.004, c.main, _at(0, 0, 0.033 - k * 0.001))
		if k > 0:
			for s: float in [-1.0, 1.0]:
				cut.box(Vector3(0.024, 0.0035, 0.0035), c.lit, _at(s * 0.012, top - 0.005, 0.0405 - k * 0.001, Basis(Vector3.BACK, -s * 0.75)))
	_pips(cut, tier, 1.0, Vector3(-0.006 * (tier - 1), 0.02, 0.034), c.lit)
	cut.put(heel)
	var vector := _joint(heel, "Vector", Vector3(0, 0.004, 0.018))
	vector.basis = Basis(Vector3.RIGHT, -0.2)
	cut = Cut.new()
	_slot_jet(vector, cut, Transform3D.IDENTITY, "Nozzle", 0.046, 0.026, 0.72, tier, c, Vector2(0.026, 0.3))
	cut.put(vector)
	# On show it stands round a leg of no one in particular.
	var rings := []
	for up in SHELL_UP:
		var ring := PackedFloat32Array()
		ring.resize(FACETS)
		ring.fill(0.05 + up * 0.06)
		rings.append(ring)
	var shell := MeshInstance3D.new()
	shell.name = "Shell"
	root.add_child(shell)
	fit_shell(root, side, rings, 1.0)
	return root


## Lays a boot's shell on the leg: `rings` has, for each height in
## `SHELL_UP`, how far the leg reaches out toward each facet
## (`WornFit.reach_round`), measured from the boot's origin in its own
## frame. `limit` is how far it may go toward the other leg. The heel
## thruster is set against the back of the leg, leant with it.
static func fit_shell(root: Node3D, s: float, rings: Array, limit: float) -> void:
	var id := str(root.get_meta("rig"))
	var key := "%s/%d/%.4f/%d" % [id, int(s), limit, hash(rings)]
	if not _shells.has(key):
		if _shells.size() > 200:
			_shells.clear()
		_shells[key] = _shell_mesh(id, s, rings, limit)
	(root.get_node("Shell") as MeshInstance3D).mesh = _shells[key]
	var heel := root.get_node("Heel") as Node3D
	var low := _reach(rings, 0.0, FACETS / 2)
	var high := _reach(rings, 1.0, FACETS / 2)
	var lean := clampf(atan2(high - low, SHELL_UP[-1] - SHELL_UP[0]), -0.12, 0.25)
	# Behind the leg at every height, wherever it bulges between.
	var back := -INF
	for i in SHELL_UP.size():
		back = maxf(back, float(rings[i][FACETS / 2]) - sin(lean) * SHELL_UP[i])
	heel.basis = Basis(Vector3.RIGHT, lean)
	heel.position = Vector3(0, 0, back + HEEL_GAP)


static func _shell_mesh(id: String, s: float, rings: Array, limit: float) -> ArrayMesh:
	var tier := tier_of(id)
	var c := tier_look(id)
	var every := range(FACETS)
	# Lapped plates over the outside and shin, short of the inside.
	var over := []
	for i in FACETS:
		var a := TAU * i / FACETS
		if sin(a) * s > -0.3 and cos(a) > -0.75:
			over.append(i)
	var plates: Array = [[0.4, 1.03], [0.37, 0.66, 0.70, 1.03], [0.35, 0.555, 0.59, 0.795, 0.83, 1.04]][tier - 1]
	var lights: Array = [[], [0.665, 0.695], [0.558, 0.587, 0.798, 0.827]][tier - 1]
	var cut := Cut.new()
	_band(cut, rings, limit, s, 0.002, 0.006, [0.0, 1.0], every, c.second)
	_band(cut, rings, limit, s, 0.005, 0.0085, [0.2, 0.31], every, DARK)
	_band(cut, rings, limit, s, 0.005, 0.0125, plates, over, c.main)
	_band(cut, rings, limit, s, 0.005, 0.0085, lights, over, c.lit)
	return cut.mesh()


static func _reach(rings: Array, t: float, facet: int) -> float:
	var at := clampf(t, 0.0, 1.0) * (rings.size() - 1)
	var i := mini(int(at), rings.size() - 2)
	return lerpf(rings[i][facet], rings[i + 1][facet], at - i)


## Facet 0 faces ahead (-Z), then round by the right.
static func _facet_dir(i: int) -> Vector2:
	var a := TAU * i / FACETS
	return Vector2(sin(a), -cos(a))


## Where facet `i` meets the next, `t` up the shell and `out` off the leg.
static func _corner(rings: Array, t: float, i: int, out: float, s: float, limit: float) -> Vector3:
	var j := (i + 1) % FACETS
	var p := _facet_dir(i)
	var q := _facet_dir(j)
	var hp := _reach(rings, t, i) + out
	var hq := _reach(rings, t, j) + out
	var det := p.x * q.y - p.y * q.x
	var x := (hp * q.y - hq * p.y) / det
	var z := (p.x * hq - q.x * hp) / det
	if x * -s > limit:
		x = -s * limit
	return Vector3(x, lerpf(SHELL_UP[0], SHELL_UP[-1], t), z)


## A band of flat facets: `spans` are pairs of heights (0 to 1 up the
## shell), `facets` which sides it covers, from `inside` to `outside` off
## the leg.
static func _band(to: Cut, rings: Array, limit: float, s: float, inside: float, outside: float, spans: Array, facets: Array, paint: Color) -> void:
	for k in range(0, spans.size(), 2):
		var from: float = spans[k]
		var high: float = spans[k + 1]
		var steps := 4 if high - from > 0.5 else (2 if high - from > 0.2 else 1)
		var lip := minf(0.045, (high - from) * 0.25)
		for i: int in facets:
			var h := (i + FACETS - 1) % FACETS
			var way := _facet_dir(i)
			var out := Vector3(way.x, 0, way.y)
			for step in steps:
				var a := lerpf(from + lip, high - lip, float(step) / steps)
				var b := lerpf(from + lip, high - lip, float(step + 1) / steps)
				to.quad(_corner(rings, a, h, outside, s, limit), _corner(rings, a, i, outside, s, limit),
						_corner(rings, b, i, outside, s, limit), _corner(rings, b, h, outside, s, limit), out, paint)
			for edge: Array in [[from, from + lip, -1.0], [high, high - lip, 1.0]]:
				to.quad(_corner(rings, edge[0], h, inside, s, limit), _corner(rings, edge[0], i, inside, s, limit),
						_corner(rings, edge[1], i, outside, s, limit), _corner(rings, edge[1], h, outside, s, limit), out * 0.3 + Vector3(0, edge[2], 0), paint)
			for end: Array in [[h, -1], [i, 1]]:
				var next: int = (i + int(end[1]) + FACETS) % FACETS
				if not facets.has(next):
					var other := _facet_dir(next)
					to.quad(_corner(rings, from, end[0], inside, s, limit), _corner(rings, high, end[0], inside, s, limit),
							_corner(rings, high - lip, end[0], outside, s, limit), _corner(rings, from + lip, end[0], outside, s, limit),
							Vector3(other.x, 0, other.y) - out * 0.5, paint)


# --- Cutting plates ----------------------------------------------------------------

## The one material every rig wears: its colour and glow are in the vertices.
static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.roughness = 0.6
		_paint.metallic = 0.4
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.emission_energy_multiplier = GLOW
	return _paint


## One mesh being cut: flat-faced pieces, each placed by a transform and
## painted, added up into a single surface.
class Cut:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()


	static func _points(list: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in range(0, list.size(), 2):
			out.append(Vector2(list[i], list[i + 1]))
		return out


	## Half an outline (x >= 0, top to bottom) mirrored into a whole one.
	static func mirrored(half: Array) -> PackedVector2Array:
		var out := _points(half)
		for i in range(out.size() - 1, -1, -1):
			if out[i].x > 0.0001:
				out.append(Vector2(-out[i].x, out[i].y))
		return out


	## An outline drawn for the right side, turned over for the left.
	static func sided(right: Array, s: float) -> PackedVector2Array:
		var out := _points(right)
		for i in out.size():
			out[i].x *= s
		return out


	static func _inset(o: PackedVector2Array, by: float) -> PackedVector2Array:
		var turn := -1.0 if Geometry2D.is_polygon_clockwise(o) else 1.0
		var out := PackedVector2Array()
		var n := o.size()
		for i in n:
			var e0 := (o[i] - o[(i + n - 1) % n]).normalized()
			var e1 := (o[(i + 1) % n] - o[i]).normalized()
			var n0 := Vector2(-e0.y, e0.x) * turn
			var n1 := Vector2(-e1.y, e1.x) * turn
			var m := (n0 + n1).normalized()
			out.append(o[i] + m * by / maxf(m.dot(n0), 0.45))
		return out


	## A triangle whose face looks toward `out`, whichever way it is given.
	func tri(a: Vector3, b: Vector3, c: Vector3, out: Vector3, paint: Color) -> void:
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-14:
			return
		n = n.normalized()
		if n.dot(out) < 0.0:
			n = -n
			var swap := b
			b = c
			c = swap
		for v: Vector3 in [a, c, b]:
			verts.append(v)
			normals.append(n)
			colours.append(paint)


	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, paint: Color) -> void:
		tri(a, b, c, out, paint)
		tri(a, c, d, out, paint)


	## A plate cut to `o` (XY), its back at z 0 and its face at `depth`, the
	## edge cut back in a hard chamfer `bevel` wide (on both faces if `both`).
	func plate(o: PackedVector2Array, depth: float, bevel: float, paint: Color, xf := Transform3D.IDENTITY, both := false) -> void:
		var face := _inset(o, bevel)
		var cut := minf(bevel, depth * (0.45 if both else 0.7))
		var rings := [[o, cut if both else 0.0], [o, depth - cut], [face, depth]]
		if both:
			rings.push_front([face, 0.0])
		var n := o.size()
		var turn := -1.0 if Geometry2D.is_polygon_clockwise(o) else 1.0
		for r in rings.size() - 1:
			var p: PackedVector2Array = rings[r][0]
			var q: PackedVector2Array = rings[r + 1][0]
			for i in n:
				var j := (i + 1) % n
				var e := (o[j] - o[i]).normalized() * turn
				var out := Vector3(e.y, -e.x, 0.3 if r == rings.size() - 2 else (-0.3 if both and r == 0 else 0.0))
				quad(xf * Vector3(p[i].x, p[i].y, rings[r][1]), xf * Vector3(p[j].x, p[j].y, rings[r][1]),
						xf * Vector3(q[j].x, q[j].y, rings[r + 1][1]), xf * Vector3(q[i].x, q[i].y, rings[r + 1][1]), xf.basis * out, paint)
		for cap: Array in [[rings[-1], 1.0], [rings[0], -1.0]]:
			var pts: PackedVector2Array = cap[0][0]
			var tris := Geometry2D.triangulate_polygon(pts)
			for i in range(0, tris.size(), 3):
				var v: Array[Vector3] = []
				for k in 3:
					v.append(xf * Vector3(pts[tris[i + k]].x, pts[tris[i + k]].y, cap[0][1]))
				tri(v[0], v[1], v[2], xf.basis * Vector3(0, 0, cap[1]), paint)


	func box(size: Vector3, paint: Color, xf := Transform3D.IDENTITY) -> void:
		var h := size * 0.5
		for axis in 3:
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			for side: float in [-1.0, 1.0]:
				var out := Vector3.ZERO
				out[axis] = side * h[axis]
				quad(xf * (out - u - v), xf * (out + u - v), xf * (out + u + v), xf * (out - u + v), xf.basis * out, paint)


	## A hard-edged body through chamfered-rectangle sections along Y: each is
	## [y, half width, half depth, chamfer, x shift, z shift].
	func hull(sections: Array, paint: Color, xf := Transform3D.IDENTITY) -> void:
		var rings := []
		var mids: Array[Vector3] = []
		for s: Array in sections:
			var w: float = s[1]
			var d: float = s[2]
			var c := minf(s[3], minf(w, d) * 0.98)
			var mid := Vector3(s[4], s[0], s[5])
			var ring: Array[Vector3] = []
			for p: Vector2 in [Vector2(w - c, d), Vector2(-w + c, d), Vector2(-w, d - c), Vector2(-w, -d + c),
					Vector2(-w + c, -d), Vector2(w - c, -d), Vector2(w, -d + c), Vector2(w, d - c)]:
				ring.append(xf * (mid + Vector3(p.x, 0, p.y)))
			rings.append(ring)
			mids.append(xf * mid)
		for r in rings.size() - 1:
			for i in 8:
				var j := (i + 1) % 8
				var out: Vector3 = (rings[r][i] + rings[r][j] + rings[r + 1][i] + rings[r + 1][j]) * 0.25 - (mids[r] + mids[r + 1]) * 0.5
				quad(rings[r][i], rings[r][j], rings[r + 1][j], rings[r + 1][i], out, paint)
		for end: Array in [[0, mids[0] - mids[1]], [rings.size() - 1, mids[-1] - mids[-2]]]:
			var ring: Array = rings[end[0]]
			for i in range(1, 7):
				tri(ring[0], ring[i], ring[i + 1], end[1], paint)


	## A flat plate on a wing: `o` as (out along the span, back along the
	## chord), its middle at the wing's own height.
	func wing_plate(s: float, o: Array, thick: float, paint: Color) -> void:
		plate(_points(o), thick, thick * 0.42, paint,
				Transform3D(Basis(Vector3(s, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)), Vector3(0, -thick * 0.5, 0)), true)


	func wing_line(s: float, from: Vector2, to: Vector2, wide: float, tall: float, paint: Color) -> void:
		var a := Vector3(s * from.x, 0, from.y)
		var b := Vector3(s * to.x, 0, to.y)
		box(Vector3(a.distance_to(b), tall, wide), paint, Transform3D(Basis(Vector3.UP, -atan2(b.z - a.z, b.x - a.x)), (a + b) * 0.5))


	## Adds another cut's mesh where `xf` puts it.
	func take(mesh: Mesh, xf: Transform3D) -> void:
		var arrays := MeshArrays.of(mesh, 0)
		verts.append_array(xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		normals.append_array(Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		colours.append_array(arrays[Mesh.ARRAY_COLOR])


	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(0, Self.paint())
		MeshArrays.keep(out, 0, arrays)
		return out


	## Puts what was cut on `root` as one piece.
	func put(root: Node3D, called := "Body") -> void:
		var part := MeshInstance3D.new()
		part.name = called
		part.mesh = mesh()
		root.add_child(part)
