extends RefCounted
## Models for flight rigs, built in code like the rest of the greybox gear.
## Plain materials only, so a home base can build them headless; `Look`
## weathers them when the art layer is on.
##
## The item's stats pick the shape, as they pick how it flies (`FlightRig`):
##   jetpack - an armored back pack: a rounded, bevelled core with a screen
##             bay, and a rounded thruster tank either side with a nozzle
##             under each, canted out so the flames clear the legs, and a
##             lit pip per tier.
## Each Mk looks more advanced than the one below it (Caleb's ask, "cooler
## and more advanced"): a Mk1 is plain field kit, a Mk2 darker and finned,
## and a Mk3 dark gunmetal or carbon lit in its rarity's colour, with glowing
## coil rings, vectoring shrouds, winglets and lit edges (`tier_look`).
##   boots   - a slim cuff and a heel thruster faired into it on each foot,
##             and two small stabilizer pods between the shoulder blades
##             (Caleb's ask, the suit flier's: small, so the jetpack stays
##             the rig with a real pack) whose short nozzles burn with them.
##   wings   - a slim rounded back pack with two wings that retract into it:
##             they slide out of slots in its sides swept back along the
##             flanks, then swing out from the shoulders to glide.
##
## Every model is built for a wearer facing -Z, the Actor's forward, so the
## back is +Z. Back models put their origin on the spine at chest height;
## boots put theirs at the ankle. Named children the skin uses:
##   "Nozzle*"     Marker3D, flame start, pointing down (-Y). Its meta
##                 "flame" is Vector2(radius, length) for the flame.
##   "WingL/R"     Node3D hinges; `set_wing_spread` opens and folds them.
##   "HeatDisplay" Marker3D on a jetpack or wing pack: a clear flat face, looking back (+Z),
##                 kept free for an in-world heat readout. Its meta "size"
##                 (Vector2, meters) is the room there is.
##   "MountL/R"    Marker3D on a jetpack or wing pack: the face of the flush
##                 weapon rail on each back corner, where a holstered long
##                 weapon is clamped. +Y runs up the rail (leaning out at
##                 the top, so the two weapons stand in a slight V) and +X
##                 points straight out of the rail's face on the right side,
##                 into it on the left; the face is turned `mount_turn` from
##                 straight out toward the back, behind the shoulder blade.

const Self := preload("res://core/visual/rig_model.gd")

const DARK := Color(0.13, 0.13, 0.14)
## The harness plate against the back: lighter than the pack's dark trim,
## so in a side view it reads as part of the pack, not as a gap.
const HARNESS := Color(0.3, 0.31, 0.32)
const STEEL := Color(0.42, 0.42, 0.44)
const STRAP := Color(0.09, 0.085, 0.08)
const EMBER := Color(1.0, 0.55, 0.2)
## Hazard marks by the nozzles, and the panel lines' dark.
const HAZARD := Color(0.86, 0.62, 0.14)
const SEAM := Color(0.06, 0.06, 0.065)
## Where a back rig's shoulder straps run, either side of the spine, how
## wide they are, and the top of the harness plate they come out of.
const STRAP_X := 0.1
const STRAP_WIDTH := 0.05
const HARNESS_TOP := 0.15
## How thick a spread wing is at its spar, for keeping limbs off it.
const WING_THICK := 0.03
## How far back along the flank (radians from spread) a wing is swept as it
## slides out of its slot, before it swings forward to open; how far a tuck
## sweeps it back past its spread for a dive or a climb, and how much of its
## span stays out then.
const WING_DEPLOY_SWEEP := 1.0
const WING_TUCK_SWEEP := 0.85
const WING_TUCK_SPAN := 0.8
## A boot thruster's cuff round the ankle: its radius across outside and
## inside, how much
## deeper it is front to back, where its middle is behind the ankle, and
## how far up it reaches. A body wearing it widens it to clear its leg
## (`ActorSkin._fit_worn`).
const CUFF_RADIUS := 0.062
const CUFF_INNER := 0.05
const CUFF_DEPTH := 1.15
const CUFF_Z := 0.01
const CUFF_TOP := 0.15
## The heel thruster's pod: how far back of the boot's origin its middle is,
## its radius, and how far down and up the leg it runs.
const HEEL_Z := 0.085
const HEEL_R := 0.039
const HEEL_SPAN := Vector2(-0.05, 0.14)
## How far from the middle between the feet a boot's cuff stops, metres:
## a cuff that would reach further is moved out (`ActorSkin._work_out_fit`).
const CUFF_PARTING := 0.006

## How much of each wing's span stays out of the pack when it is retracted,
## as a share of the full span: the wing is hidden there anyway.
var wing_stowed_span := 0.1
## Wing panel sizes, in meters.
var wing_span := 1.05
var wing_root_chord := 0.34
var wing_tip_chord := 0.12
var wing_sweep := 0.22
## How far each weapon rail leans out at the top, how far its face turns
## from straight out toward the back (all the way: a clamped weapon stands
## edge on behind the pack, slim from behind and clear of the arm), and its
## length.
var mount_lean := deg_to_rad(6.0)
var mount_turn := deg_to_rad(90.0)
var rail_length := 0.3
## How far a jetpack's nozzles cant out and back from straight down, so the
## flames clear the legs (Caleb: no thruster may touch a leg, measured in
## `tests/flight_body_tests.gd`).
var nozzle_cant := 0.16
var nozzle_back_cant := 0.3
## The longer Mk3 exhaust needs extra clearance behind the knee in cruise.
var long_nozzle_back_cant := 0.35
## How far behind the wing slots a wing pack's weapon rails stand: spread,
## the wings sweep back a little, and a clamped weapon must stay behind them.
var wing_rail_standoff := 0.11
## The radius of the boots' two little stabilizer pods.
var kicker_pod_radius := 0.022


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


## How a rig's tier dresses it: "paint" for its shell and "glow" for its
## lights. A Mk1 is plain field kit, a Mk2 darker, and a Mk3 near-black
## gunmetal or carbon lit in its rarity's colour (Caleb's ask: the higher
## tiers look cooler and more advanced).
static func tier_look(id: String) -> Dictionary:
	var tier := int(ItemDB.item_stats(id).get("tier", 1))
	var accent: Color = ItemDB.RARITY_COLORS[ItemDB.item_rarity(id)]
	match tier:
		1:
			return {"paint": Color(0.34, 0.42, 0.48) if kind_for(id) == "wings" else Color(0.32, 0.33, 0.36), "glow": accent}
		2:
			return {"paint": Color(0.22, 0.26, 0.31), "glow": accent.lightened(0.15)}
	return {"paint": Color(0.14, 0.145, 0.17), "glow": accent.lightened(0.2)}


## The part worn on the back, or null for rigs worn only on the feet.
static var concept: Object = null
static var hard_cuffs := false
static func build_back(id: String) -> Node3D:
	if concept != null:
		return concept.back(id)
	var maker := Self.new()
	match kind_for(id):
		"jetpack":
			return maker._jetpack(id)
		"wings":
			return maker._wing_pack(id)
		"boots":
			return maker._kicker(id)
	return null


## One boot thruster. `side` is -1 for the left foot, 1 for the right. Null
## for rigs that put nothing on the feet.
static func build_boot(id: String, side: float) -> Node3D:
	if kind_for(id) != "boots":
		return null
	if concept != null:
		return concept.boot(id, side)
	return Self.new()._boot(id, side)


## Poses a wing pack: 0 retracted into the pack, 1 spread to glide. Each
## wing opens like a bird's (Caleb's ask, the Falcon's): it slides out of
## its slot swept back along the flank (`WING_DEPLOY_SWEEP`), then swings
## forward and out from the shoulder to its spread, and its tip lifts last;
## folding away runs the other way.
## `roll` (-1..1, positive banking right) twists the two wings opposite ways
## like ailerons, and `trim` (-1 flare .. 1 dive) pitches both together.
## The rest is how the wings answer the air (the style pass, Caleb's call):
## `sweep` (0..1) tucks them in, swept back along the body and drawn part
## way in (`WING_TUCK_SWEEP`, `WING_TUCK_SPAN`), for a dive or a climb,
## as a falcon's stoop; `flex` (0..1) bends the tips up under load in a
## hard turn or pull, and `flutter` (radians) shakes them, as near a stall.
static func set_wing_spread(back: Node3D, amount: float, roll := 0.0, trim := 0.0,
		sweep := 0.0, flex := 0.0, flutter := 0.0) -> void:
	if back == null:
		return
	if concept != null:
		concept.pose_wings(back, amount, roll, trim, sweep, flex, flutter)
		return
	var t := clampf(amount, 0.0, 1.0)
	var out := smoothstep(0.0, 0.45, t)
	var open := smoothstep(0.35, 1.0, t)
	var turn := smoothstep(0.6, 1.0, t)
	var tuck := clampf(sweep, 0.0, 1.0)
	for wing_name: String in ["WingL", "WingR"]:
		var hinge := back.get_node_or_null(wing_name) as Node3D
		if hinge == null:
			continue
		var stowed: Quaternion = hinge.get_meta("stowed")
		var spread: Quaternion = hinge.get_meta("spread")
		var span: float = lerpf(hinge.get_meta("stowed_span"), 1.0, out) * lerpf(1.0, WING_TUCK_SPAN, tuck * open)
		var side := -1.0 if wing_name == "WingL" else 1.0
		var twist := (side * roll * 0.35 - trim * 0.22 + flutter * side) * turn
		# Swept back along the flank while it opens, tucked back in a dive or
		# a climb, spread wide in a flare.
		var fold := WING_DEPLOY_SWEEP * (1.0 - open) + (maxf(trim, -0.4) * 0.3 + tuck * WING_TUCK_SWEEP) * turn
		var back_sweep := Basis(Vector3.UP, -side * fold)
		# Loaded up in a hard turn, the tips bend up off the back.
		var bend := Basis(Vector3.BACK, side * clampf(flex, 0.0, 1.0) * 0.28 * turn)
		hinge.basis = Basis(stowed.slerp(spread, turn)) * back_sweep * bend * Basis(Vector3.RIGHT, twist) \
				* Basis.from_scale(Vector3(span, 1.0, 1.0))
		hinge.visible = t > 0.02
	back.set_meta("spread", t)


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
	# Stronger packs are bigger, darker and carry stabilizer fins; every tier
	# also wears its number of lit pips on each pod. A Mk3 is gunmetal lit
	# in its rarity's colour, with glowing coil rings round its pods,
	# vectoring shrouds on its nozzles, dorsal vanes and lit fin edges.
	var heavy: bool = ItemDB.item_rarity(id) >= ItemDB.Rarity.RARE
	var tier := int(ItemDB.item_stats(id).get("tier", 1))
	var top := tier >= 3
	var look := tier_look(id)
	var armor: Color = look["paint"] if top else (Color(0.27, 0.29, 0.33) if heavy else Color(0.33, 0.35, 0.31))
	var trim := Color(0.07, 0.07, 0.08) if top else Color(0.12, 0.12, 0.13)
	var glow: Color = look["glow"] if top else (Color(0.35, 0.8, 1.0) if heavy else Color(0.4, 1.0, 0.75))
	var pod_r := 0.058 if heavy else 0.05
	var pod_h := 0.36 if heavy else 0.32
	var pod_x := 0.155 if heavy else 0.145
	var pod_z := 0.08

	_harness(root, 0.28, 0.42)
	# The armored core: a rounded shell, bevelled at its edges, with a raised
	# back plate over it.
	_pillow(root, Vector2(0.27, 0.43), 0.085, 0.06, Vector3(0, -0.03, 0.08), _mat(trim))
	_pillow(root, Vector2(0.23, 0.38), 0.02, 0.05, Vector3(0, -0.03, 0.13), _mat(armor))
	# A recessed screen bay in the plate, kept clear for a heat readout.
	var bay_at := Vector3(0, -0.02, 0.141)
	_pillow(root, Vector2(0.155, 0.175), 0.006, 0.02, bay_at, _mat(trim))
	var display := Marker3D.new()
	display.name = "HeatDisplay"
	display.position = bay_at + Vector3(0, 0, 0.004)
	display.set_meta("size", Vector2(0.13, 0.15))
	root.add_child(display)
	# Inset vent slits across the top and a lit seam under the bay.
	for i in 4:
		root.add_child(_box(Vector3(0.022, 0.006, 0.012), Vector3(-0.036 + i * 0.024, 0.115, 0.141), _mat(DARK)))
	root.add_child(_box(Vector3(0.11, 0.006, 0.006), Vector3(0, -0.125, 0.141), _mat(glow, 2.0)))
	# The tactical dressing (Caleb's ask, "tactical and sci-fi"): panel
	# lines cut into the plate, a grille behind the vents, bolts at the
	# plate's corners, thin lit rails down its edges, and a darker
	# armored cap over the top for a second tone.
	var face := 0.1405
	for side: float in [-1.0, 1.0]:
		_strip(root, Vector3(side * 0.092, -0.205, face), Vector3(side * 0.092, 0.14, face), 0.003, 0.002, _mat(SEAM))
		_strip(root, Vector3(side * 0.107, -0.1, face), Vector3(side * 0.107, 0.02, face), 0.003, 0.003, _mat(glow, 2.2))
		for y: float in [0.148, -0.208]:
			_bolt(root, Vector3(side * 0.1, y, face), _mat(STEEL))
	_strip(root, Vector3(-0.092, 0.088, face), Vector3(0.092, 0.088, face), 0.003, 0.002, _mat(SEAM))
	_strip(root, Vector3(-0.092, -0.165, face), Vector3(0.092, -0.165, face), 0.003, 0.002, _mat(SEAM))
	root.add_child(_box(Vector3(0.11, 0.028, 0.003), Vector3(0, 0.115, face), _mat(SEAM)))
	_pillow(root, Vector2(0.2, 0.05), 0.012, 0.018, Vector3(0, 0.175, 0.118), _mat(armor.darkened(0.25)))

	for side: float in [-1.0, 1.0]:
		var x := side * pod_x
		# The thruster pod: a rounded tank, tucked in against the shell, with
		# a lit strip down its back where the wearer's own arm never covers it.
		root.add_child(_capsule(pod_r, pod_h + pod_r, Vector3(x, -0.03, pod_z), _mat(armor)))
		for y: float in [pod_h * 0.28, -pod_h * 0.28]:
			root.add_child(_cylinder(pod_r + 0.004, pod_r + 0.004, 0.014, Vector3(x, -0.03 + y, pod_z), _mat(trim), Vector3.ZERO, 16))
			if top:
				# The coil rings: a lit band either side of each clamp ring.
				for k: float in [-1.0, 1.0]:
					root.add_child(_cylinder(pod_r + 0.003, pod_r + 0.003, 0.004, Vector3(x, -0.03 + y + k * 0.012, pod_z), _mat(glow, 2.2), Vector3.ZERO, 16))
		root.add_child(_box(Vector3(0.006, pod_h * 0.32, 0.006), Vector3(x + side * pod_r * 0.5, -0.03, pod_z + pod_r * 0.86), _mat(glow, 2.0)))
		# Tier pips up the pod's back.
		for i in tier:
			root.add_child(_box(Vector3(0.012, 0.008, 0.004), Vector3(x - side * pod_r * 0.3, 0.06 + i * 0.016, pod_z + pod_r * 0.98), _mat(glow, 2.5)))
		_weapon_rail(root, side, Vector3(x, -0.03, pod_z), pod_r, glow)
		# Clamp bands tying the pod to the core, a bolt on each, a coolant
		# line over the top into the pod, and a hazard band above the nozzle.
		for y: float in [0.0, -0.155]:
			var band_from := 0.098
			var band_to := absf(x) + pod_r * 0.2
			root.add_child(_box(Vector3(band_to - band_from, 0.02, 0.012), Vector3(side * (band_from + band_to) * 0.5, y, pod_z + pod_r * 0.82), _mat(STEEL)))
			_bolt(root, Vector3(side * (band_from + band_to) * 0.5, y, pod_z + pod_r * 0.82 + 0.006), _mat(SEAM), 0.004)
		var hose_from := 0.06
		var hose_to := absf(x)
		root.add_child(_capsule(0.008, hose_to - hose_from + 0.016, Vector3(side * (hose_from + hose_to) * 0.5, 0.14, 0.1), _mat(trim), Vector3(0, 0, PI / 2.0)))
		var low := -0.03 - pod_h * 0.5 + pod_r * 0.15
		root.add_child(_cylinder(pod_r + 0.003, pod_r + 0.003, 0.016, Vector3(x, low, pod_z), _mat(HAZARD), Vector3.ZERO, 16))
		# The nozzle: a bell with a glowing throat, canted a little out and
		# back so the flame clears the legs.
		var nozzle_root := Node3D.new()
		var bottom := -0.03 - pod_h * 0.5 - pod_r * 0.3
		# Set a little forward, so the bell canted back stays in front of the
		# weapon rails.
		nozzle_root.position = Vector3(x, bottom, pod_z - 0.012)
		var cant := long_nozzle_back_cant if top else nozzle_back_cant
		nozzle_root.basis = Basis(Vector3.FORWARD, side * nozzle_cant) * Basis(Vector3.RIGHT, -cant)
		root.add_child(nozzle_root)
		nozzle_root.add_child(_cylinder(pod_r * 0.62, pod_r * 0.75, 0.026, Vector3(0, -0.013, 0), _mat(trim), Vector3.ZERO, 16))
		nozzle_root.add_child(_cylinder(pod_r * 0.6, pod_r * 0.9, 0.06, Vector3(0, -0.055, 0), _mat(STEEL), Vector3.ZERO, 16))
		nozzle_root.add_child(_cylinder(pod_r * 0.68, pod_r * 0.68, 0.004, Vector3(0, -0.084, 0), _mat(glow, 1.5), Vector3.ZERO, 16))
		# A heat-blued band round the bell's lip and cooling fins round it.
		nozzle_root.add_child(_cylinder(pod_r * 0.88, pod_r * 0.91, 0.012, Vector3(0, -0.078, 0), _mat(Color(0.22, 0.2, 0.26)), Vector3.ZERO, 16))
		for k in 4:
			var a := TAU * (k + 0.5) / 4.0
			var fin_at := Vector3(cos(a), 0.0, sin(a)) * pod_r * 0.8
			var nozzle_fin := _box(Vector3(0.016, 0.04, 0.003), fin_at + Vector3(0, -0.05, 0), _mat(trim))
			nozzle_fin.basis = Basis(Vector3.UP, -a)
			nozzle_root.add_child(nozzle_fin)
		if top:
			# A vectoring shroud round the bell, lit inside. Built on the pack
			# itself (in the nozzle's tilt), so it merges with the rest of the
			# pack instead of costing draws of its own.
			for part: MeshInstance3D in [_cylinder(pod_r * 1.08, pod_r * 1.12, 0.03, Vector3(0, -0.07, 0), _mat(trim), Vector3.ZERO, 16),
					_cylinder(pod_r * 1.0, pod_r * 1.0, 0.004, Vector3(0, -0.086, 0), _mat(glow, 2.2), Vector3.ZERO, 16),
					_cylinder(pod_r * 1.13, pod_r * 1.13, 0.003, Vector3(0, -0.058, 0), _mat(glow, 2.0), Vector3.ZERO, 16)]:
				part.transform = nozzle_root.transform * part.transform
				root.add_child(part)
		var nozzle := Marker3D.new()
		nozzle.name = "Nozzle" + ("L" if side < 0.0 else "R")
		nozzle.position = Vector3(0, -0.086, 0)
		nozzle.set_meta("flame", Vector2(pod_r * 0.8, 0.85 if top else (0.7 if heavy else 0.55)))
		nozzle_root.add_child(nozzle)
		if heavy:
			# A swept stabilizer back off the pod's outer side, clear of a
			# weapon on the rail behind it.
			var fin := _slab(_rounded(PackedVector2Array([Vector2(0, 0.06), Vector2(0.09, -0.03), Vector2(0.1, -0.11), Vector2(0, -0.08)]), 0.012),
					0.01, _mat(armor))
			fin.basis = Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
			fin.position = Vector3(x + side * pod_r * 0.85, -0.11, pod_z + pod_r * 0.2)
			root.add_child(fin)
			root.add_child(_box(Vector3(0.005, 0.045, 0.005), Vector3(x + side * pod_r * 0.85, -0.18, pod_z + pod_r * 0.2 + 0.1), _mat(glow, 2.0)))
			if top:
				# A lit leading edge down the fin, and a dorsal vane on the
				# pod's top with a glowing tip.
				var edge := _box(Vector3(0.004, 0.095, 0.004), Vector3(x + side * (pod_r * 0.85 + 0.005), -0.045, pod_z + pod_r * 0.2 + 0.045), _mat(glow, 2.2))
				edge.basis = Basis(Vector3.RIGHT, -0.75)
				root.add_child(edge)
				var vane := _slab(_rounded(PackedVector2Array([Vector2(-0.03, 0.0), Vector2(0.03, 0.0), Vector2(0.045, 0.07), Vector2(0.02, 0.075)]), 0.008),
						0.008, _mat(armor))
				vane.basis = Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
				vane.position = Vector3(x, -0.03 + (pod_h + pod_r) * 0.5 - 0.012, pod_z)
				root.add_child(vane)
				root.add_child(_box(Vector3(0.006, 0.006, 0.026), Vector3(x, -0.03 + (pod_h + pod_r) * 0.5 + 0.06, pod_z + 0.032), _mat(glow, 2.2)))
	if top:
		# Lit chevrons down the plate under the screen bay, and a glowing
		# band across the armored cap.
		for i in 3:
			for side: float in [-1.0, 1.0]:
				var chevron := _box(Vector3(0.03, 0.004, 0.003), Vector3(side * 0.013, -0.178 - i * 0.012, face + 0.001), _mat(glow, 2.2))
				chevron.basis = Basis(Vector3.BACK, side * 0.5)
				root.add_child(chevron)
		root.add_child(_box(Vector3(0.16, 0.005, 0.004), Vector3(0, 0.175, 0.131), _mat(glow, 2.2)))
	return root


## A weapon rail on the back of a back rig's side, on the curve of whatever
## stands there (a pod or the shell, `radius` from `at`; `standoff` further
## back on a fairing, where something slides out of that side): a flush
## mag-lock strip with two lit lock pads, its face turned `mount_turn` from
## straight out toward the back, so a clamped weapon stands edge on behind
## the pack, clear of the arm and the screen, and leaning out at the top.
## Nothing sticks out of it while it is empty. Holstered long weapons are
## worn against it ("MountL/R").
func _weapon_rail(root: Node3D, side: float, at: Vector3, radius: float, glow: Color, standoff := 0.0) -> void:
	if standoff > 0.0:
		# A fairing back from the pack's side to where the rail stands, so
		# the rail reads as part of the pack, not on a stalk.
		# It starts behind the side's slot, so nothing sliding out meets it.
		var fairing := _pillow_mesh(Vector2(standoff + radius - 0.03, rail_length * 0.85), 0.018, 0.02, _mat(DARK))
		fairing.basis = Basis(Vector3.UP, PI / 2.0)
		fairing.position = Vector3(at.x, at.y, at.z + (standoff + radius + 0.03) * 0.5)
		root.add_child(fairing)
		at.z += standoff
	var basis := Basis(Vector3.BACK, -side * mount_lean) * Basis(Vector3.UP, -side * mount_turn)
	var out := basis.x * side
	var up := basis.y
	var face := at + Vector3(out.x, 0.0, out.z).normalized() * radius
	var thick := 0.008
	var strip := _pillow_mesh(Vector2(0.028, rail_length), thick, 0.012, _mat(DARK))
	strip.basis = basis * Basis(Vector3.UP, side * PI / 2.0)
	strip.position = face + out * thick * 0.5
	root.add_child(strip)
	# The lock pads: a lit dot near each end of the strip.
	for t: float in [-0.38, 0.38]:
		var pad := _cylinder(0.007, 0.007, 0.003, Vector3.ZERO, _mat(glow, 2.0), Vector3.ZERO, 12)
		pad.basis = basis * Basis(Vector3.BACK, -side * PI / 2.0)
		pad.position = face + up * rail_length * t + out * (thick + 0.0015)
		root.add_child(pad)
	var mount := Marker3D.new()
	mount.name = "Mount" + ("L" if side < 0.0 else "R")
	mount.basis = basis
	mount.position = face + out * thick
	root.add_child(mount)


## Back plate and shoulder straps, shared by every back-worn rig.
func _harness(root: Node3D, width: float, height: float) -> void:
	_pillow(root, Vector2(width, height), 0.03, 0.05, Vector3(0, -0.06, 0.018), _mat(HARNESS))
	# Straps for a wearer of no particular shape, in "Straps": a body
	# wearing it lays its own over its shoulders and armor
	# (`ActorSkin._fit_straps`) and hides these.
	var straps := Node3D.new()
	straps.name = "Straps"
	root.add_child(straps)
	for x: float in [-STRAP_X, STRAP_X]:
		straps.add_child(_box(Vector3(STRAP_WIDTH, 0.026, 0.26), Vector3(x, 0.13, -0.1), _mat(STRAP)))
		straps.add_child(_box(Vector3(STRAP_WIDTH, 0.24, 0.02), Vector3(x, 0.02, -0.225), _mat(STRAP)))
		straps.add_child(_capsule(0.014, 0.05, Vector3(x, -0.08, -0.237), _mat(STEEL), Vector3(0, 0, PI / 2.0)))
	# A waist strap clip.
	root.add_child(_box(Vector3(width * 0.9, 0.036, 0.026), Vector3(0, -0.29, 0.02), _mat(STRAP)))


## The boots' stabilizers: a slim plate between the shoulder blades with a
## small thruster pod either side of the spine, canted out, each with a
## short nozzle that burns with the boots (Caleb's call: small, stabilizers,
## so the jetpack stays the rig with a real pack). The weapon rails ride on
## the pods' backs like every back rig's.
func _kicker(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Stabilizers"
	var tier := int(ItemDB.item_stats(id).get("tier", 1))
	var look := tier_look(id)
	var paint: Color = look["paint"]
	var glow: Color = look["glow"]
	var pod_r := kicker_pod_radius
	var pod_z := 0.05
	# Its own slim harness: the plate is the dark core, sat on the back,
	# no waist clip, so the whole unit is a handful of draws.
	var straps := Node3D.new()
	straps.name = "Straps"
	root.add_child(straps)
	for x: float in [-STRAP_X, STRAP_X]:
		straps.add_child(_box(Vector3(STRAP_WIDTH, 0.026, 0.26), Vector3(x, 0.13, -0.1), _mat(STRAP)))
		straps.add_child(_box(Vector3(STRAP_WIDTH, 0.24, 0.02), Vector3(x, 0.02, -0.225), _mat(STRAP)))
	_pillow(root, Vector2(0.11, 0.19), 0.05, 0.035, Vector3(0, -0.02, 0.035), _mat(DARK))
	root.add_child(_box(Vector3(0.005, 0.09, 0.004), Vector3(0, -0.02, 0.062), _mat(glow, 2.0)))
	for i in tier:
		root.add_child(_box(Vector3(0.012, 0.005, 0.003), Vector3(0.0, 0.045 + i * 0.01, 0.061), _mat(glow, 2.0)))
	for side: float in [-1.0, 1.0]:
		# Built on the plate itself in the pod's cant, so it merges with the
		# rest instead of costing draws of its own; only the flame's marker
		# hangs off the pod's frame.
		var pod := Transform3D(Basis(Vector3.FORWARD, side * 0.22) * Basis(Vector3.RIGHT, -nozzle_back_cant), Vector3(side * 0.07, -0.02, pod_z))
		for part: MeshInstance3D in [_capsule(pod_r, 0.13, Vector3.ZERO, _mat(paint)),
				_box(Vector3(0.004, 0.05, 0.004), Vector3(side * pod_r * 0.6, 0.0, pod_r * 0.75), _mat(glow, 2.0)),
				_cylinder(pod_r * 0.55, pod_r * 0.85, 0.03, Vector3(0, -0.075, 0), _mat(DARK), Vector3.ZERO, 12),
				_cylinder(pod_r * 0.6, pod_r * 0.6, 0.004, Vector3(0, -0.091, 0), _mat(glow, 2.0), Vector3.ZERO, 12)]:
			part.transform = pod * part.transform
			root.add_child(part)
		var nozzle := Marker3D.new()
		nozzle.name = "Nozzle" + ("L" if side < 0.0 else "R")
		nozzle.transform = pod * Transform3D(Basis.IDENTITY, Vector3(0, -0.093, 0))
		nozzle.set_meta("flame", Vector2(pod_r * 0.6, 0.2))
		root.add_child(nozzle)
		_weapon_rail(root, side, Vector3(side * 0.075, -0.02, pod_z), pod_r, glow)
	return root


# --- Wings ----------------------------------------------------------------------

func _wing_pack(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "WingPack"
	var look := tier_look(id)
	var tier := int(ItemDB.item_stats(id).get("tier", 1))
	var accent: Color = look["glow"]
	var paint: Color = look["paint"]
	_harness(root, 0.26, 0.4)
	# A slim rounded shell with a spine ridge, a wing slot down each side
	# and a rounded cap over the top.
	_pillow(root, Vector2(0.27, 0.44), 0.075, 0.07, Vector3(0, -0.06, 0.075), _mat(paint))
	_pillow(root, Vector2(0.21, 0.36), 0.012, 0.05, Vector3(0, -0.07, 0.116), _mat(paint.darkened(0.15)))
	root.add_child(_capsule(0.036, 0.26, Vector3(0, 0.15, 0.075), _mat(paint), Vector3(0, 0, PI / 2.0)))
	for x: float in [-0.136, 0.136]:
		root.add_child(_box(Vector3(0.004, 0.36, 0.026), Vector3(x, -0.06, 0.075), _mat(STRAP)))
	# A screen bay up top, kept clear for the heat readout as on a jetpack,
	# and the ridge below it.
	var bay_at := Vector3(0, 0.03, 0.124)
	_pillow(root, Vector2(0.15, 0.16), 0.006, 0.02, bay_at, _mat(DARK))
	var display := Marker3D.new()
	display.name = "HeatDisplay"
	display.position = bay_at + Vector3(0, 0, 0.004)
	display.set_meta("size", Vector2(0.13, 0.14))
	root.add_child(display)
	root.add_child(_capsule(0.016, 0.2, Vector3(0, -0.17, 0.124), _mat(DARK)))
	root.add_child(_box(Vector3(0.008, 0.15, 0.008), Vector3(0, -0.17, 0.14), _mat(accent, 2.0 if tier >= 3 else 1.2)))
	# The tactical dressing: panel lines down the plate, a grille either
	# side of the ridge, bolts at the plate's corners, lit wing locks by
	# the slots and a hazard band round the launch nozzle.
	var face := 0.1225
	for side: float in [-1.0, 1.0]:
		_strip(root, Vector3(side * 0.085, -0.25, face), Vector3(side * 0.085, 0.12, face), 0.003, 0.002, _mat(SEAM))
		root.add_child(_box(Vector3(0.04, 0.07, 0.003), Vector3(side * 0.05, -0.2, face), _mat(SEAM)))
		for k in 3:
			root.add_child(_box(Vector3(0.034, 0.005, 0.004), Vector3(side * 0.05, -0.22 + k * 0.02, face + 0.001), _mat(STEEL)))
		for y: float in [0.13, -0.26]:
			_bolt(root, Vector3(side * 0.1, y, face), _mat(STEEL))
		root.add_child(_box(Vector3(0.006, 0.03, 0.003), Vector3(side * 0.112, 0.06, face), _mat(accent, 2.0)))
	if tier >= 2:
		# Lit vents either side of the spine, more of them a tier.
		for side: float in [-1.0, 1.0]:
			for k in tier:
				root.add_child(_box(Vector3(0.026, 0.004, 0.003), Vector3(side * 0.05, -0.115 - k * 0.014, face + 0.001), _mat(accent, 2.0)))
	if tier >= 3:
		# A lit ring round the launch nozzle in place of the hazard band.
		root.add_child(_cylinder(0.051, 0.051, 0.006, Vector3(0, -0.282, 0.075), _mat(accent, 2.0), Vector3.ZERO, 16))
	else:
		root.add_child(_cylinder(0.05, 0.05, 0.01, Vector3(0, -0.282, 0.075), _mat(HAZARD), Vector3.ZERO, 16))
	# One short launch nozzle at the bottom.
	root.add_child(_cylinder(0.035, 0.048, 0.06, Vector3(0, -0.3, 0.075), _mat(STEEL)))
	root.add_child(_cylinder(0.038, 0.038, 0.004, Vector3(0, -0.331, 0.075), _mat(EMBER, 0.8)))
	var nozzle := Marker3D.new()
	nozzle.name = "Nozzle"
	nozzle.position = Vector3(0, -0.334, 0.075)
	# The flame leans back off the seat and the legs, as a jetpack's does.
	nozzle.basis = Basis(Vector3.RIGHT, -nozzle_back_cant * 0.7)
	nozzle.set_meta("flame", Vector2(0.045, 0.5))
	root.add_child(nozzle)

	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "WingL" if side < 0.0 else "WingR"
		hinge.position = Vector3(side * 0.03, -0.06, 0.075)
		# The wings lie in the plane of the back, leading edge toward the head,
		# so they are level when the wearer flies flat (see `ActorSkin`).
		# Stowed: inside the shell. Spread: slid out, tips swept a little up
		# off the back.
		var stowed := Quaternion(Vector3(1, 0, 0), PI / 2.0)
		var spread := Quaternion(Vector3(0, 1, 0), -side * 0.12) * stowed
		hinge.set_meta("spread", spread)
		hinge.set_meta("stowed", stowed)
		hinge.set_meta("stowed_span", wing_stowed_span)
		hinge.add_child(_wing(side, paint, accent, tier))
		root.add_child(hinge)
		# The weapon rail stands off the back corner, behind the wing slot,
		# so a clamped weapon never meets a wing sliding out.
		_weapon_rail(root, side, Vector3(side * 0.135, -0.08, 0.075), 0.03, accent, wing_rail_standoff)
	set_wing_spread(root, 0.0)
	return root


## One wing, lying flat (in XZ), reaching out along `side` * X from its hinge,
## leading edge forward (-Z) and swept back toward the tip.
func _wing(side: float, paint: Color, accent: Color, tier := 1) -> Node3D:
	var wing := Node3D.new()
	wing.name = "Panel"
	var span := wing_span
	var lead_tip := wing_sweep
	var outline := PackedVector2Array([
		Vector2(0.0, -wing_root_chord * 0.5),
		Vector2(span, -wing_root_chord * 0.5 + lead_tip),
		Vector2(span, -wing_root_chord * 0.5 + lead_tip + wing_tip_chord),
		Vector2(0.0, wing_root_chord * 0.5),
	])
	# `_slab` lies in XY; turn it flat so its Y becomes Z.
	var panel := _slab(outline, 0.018, _mat(paint))
	panel.basis = Basis(Vector3(side, 0, 0), Vector3(0, 0, 1), Vector3(0, -side, 0))
	wing.add_child(panel)
	# A spar down the leading edge, ribs across, and a light at the tip.
	var spar_len := Vector2(span, lead_tip).length()
	var spar := _box(Vector3(spar_len, 0.03, 0.03), Vector3(side * span * 0.5, 0.0, -wing_root_chord * 0.5 + lead_tip * 0.5), _mat(DARK))
	spar.rotation.y = -side * atan2(lead_tip, span)
	wing.add_child(spar)
	for f: float in [0.33, 0.66]:
		var x := span * f
		var front := -wing_root_chord * 0.5 + lead_tip * f
		var back := wing_root_chord * 0.5 + (lead_tip + wing_tip_chord - wing_root_chord) * f
		wing.add_child(_box(Vector3(0.016, 0.026, back - front), Vector3(side * x, 0.0, (front + back) * 0.5), _mat(DARK)))
		if tier >= 3:
			# Lit ribs: a glowing line along the top of each.
			wing.add_child(_box(Vector3(0.005, 0.03, (back - front) * 0.8), Vector3(side * x, 0.0, (front + back) * 0.5), _mat(accent, 1.6)))
	var tip := _box(Vector3(0.03, 0.03, wing_tip_chord * 0.8),
			Vector3(side * span, 0.0, -wing_root_chord * 0.5 + lead_tip + wing_tip_chord * 0.5), _mat(accent, 1.6))
	tip.name = "TipLight"
	wing.add_child(tip)
	# Panel lines along the span and a thin lit line on the leading edge.
	for f: float in [0.35, 0.65]:
		var seam_from := Vector3(side * 0.03, 0.0, -wing_root_chord * 0.5 + wing_root_chord * f)
		var seam_to := Vector3(side * span * 0.95, 0.0, -wing_root_chord * 0.5 + lead_tip * 0.95 + wing_tip_chord * f)
		var seam := _box(Vector3(seam_from.distance_to(seam_to), 0.0195, 0.003), (seam_from + seam_to) * 0.5, _mat(SEAM))
		seam.rotation.y = -atan2(seam_to.z - seam_from.z, seam_to.x - seam_from.x)
		wing.add_child(seam)
	var edge := _box(Vector3(spar_len * 0.85, 0.008, 0.004), Vector3(side * span * 0.5, 0.0, -wing_root_chord * 0.5 + lead_tip * 0.5 - 0.016), _mat(accent, 1.4))
	edge.rotation.y = -side * atan2(lead_tip, span)
	wing.add_child(edge)
	# A painted stripe near the trailing edge.
	wing.add_child(_box(Vector3(span * 0.5, 0.022, 0.025), Vector3(side * span * 0.42, 0.0, wing_root_chord * 0.5 - 0.04 + (lead_tip + wing_tip_chord - wing_root_chord) * 0.42), _mat(accent, 0.6)))
	if tier >= 2:
		# A winglet turned up off the tip, lit along its top on a Mk3.
		var tip_front := -wing_root_chord * 0.5 + lead_tip
		var winglet := _slab(_rounded(PackedVector2Array([Vector2(0.0, 0.0), Vector2(wing_tip_chord, 0.0),
				Vector2(wing_tip_chord * 0.95, 0.07), Vector2(wing_tip_chord * 0.55, 0.085)]), 0.01), 0.01, _mat(paint))
		# `_slab` lies in XY: its X runs back along the tip's chord, its Y up off the wing.
		winglet.basis = Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-side, 0, 0))
		winglet.position = Vector3(side * (span + 0.012), 0.0, tip_front)
		wing.add_child(winglet)
		if tier >= 3:
			wing.add_child(_box(Vector3(0.006, 0.005, wing_tip_chord * 0.45), Vector3(side * (span + 0.012), 0.083, tip_front + wing_tip_chord * 0.72), _mat(accent, 1.6)))
			# A second lit line down the trailing edge.
			var trail_from := Vector3(side * 0.05, 0.0, wing_root_chord * 0.5 - 0.006)
			var trail_to := Vector3(side * span * 0.95, 0.0, -wing_root_chord * 0.5 + lead_tip * 0.95 + wing_tip_chord - 0.006)
			var trail := _box(Vector3(trail_from.distance_to(trail_to), 0.02, 0.004), (trail_from + trail_to) * 0.5, _mat(accent, 1.4))
			trail.rotation.y = -atan2(trail_to.z - trail_from.z, trail_to.x - trail_from.x)
			wing.add_child(trail)
	return wing


# --- Boots ----------------------------------------------------------------------

func _boot(id: String, side: float) -> Node3D:
	var root := Node3D.new()
	root.name = "BootL" if side < 0.0 else "BootR"
	var look := tier_look(id)
	var accent: Color = look["glow"]
	var tier := int(ItemDB.item_stats(id).get("tier", 1))
	var paint: Color = look["paint"]
	# A slim cuff close round the ankle, open so the leg goes through it,
	# with a strap round it, and a lit strip and the tier pips up its
	# outside ("Side").
	var cuff := _cuff(CUFF_RADIUS, CUFF_INNER, 0.02, CUFF_TOP - 0.005, _mat(paint))
	cuff.name = "Cuff"
	root.add_child(cuff)
	# A Mk3's strap glows in its colour.
	var strap := _cuff(CUFF_RADIUS + 0.004, CUFF_RADIUS - 0.004, 0.047, 0.063, _mat(accent.darkened(0.3), 1.6) if tier >= 3 else _mat(STRAP))
	strap.name = "CuffStrap"
	root.add_child(strap)
	var outside := Node3D.new()
	outside.name = "Side"
	root.add_child(outside)
	outside.add_child(_box(Vector3(0.006, 0.05, 0.03), Vector3(side * 0.063, 0.1, -0.015), _mat(accent, 1.3)))
	for i in tier:
		outside.add_child(_box(Vector3(0.004, 0.006, 0.012), Vector3(side * 0.064, 0.13 + i * 0.012, 0.03), _mat(accent, 2.0)))
	# The heel thruster ("Heel"): a rounded pod faired into the back of the
	# cuff, firing straight down, with a small swept fin running back off it.
	var heel := Node3D.new()
	heel.name = "Heel"
	root.add_child(heel)
	var pod_z := HEEL_Z
	heel.add_child(_capsule(0.036, 0.15, Vector3(0, 0.06, pod_z), _mat(DARK)))
	heel.add_child(_cylinder(0.039, 0.039, 0.012, Vector3(0, 0.1, pod_z), _mat(STEEL), Vector3.ZERO, 16))
	heel.add_child(_cylinder(0.026, 0.04, 0.04, Vector3(0, -0.025, pod_z), _mat(STEEL), Vector3.ZERO, 16))
	heel.add_child(_cylinder(0.029, 0.029, 0.004, Vector3(0, -0.046, pod_z), _mat(accent, 1.8) if tier >= 3 else _mat(EMBER, 0.8), Vector3.ZERO, 16))
	var nozzle := Marker3D.new()
	nozzle.name = "Nozzle"
	nozzle.position = Vector3(0, -0.048, pod_z)
	nozzle.set_meta("flame", Vector2(0.032, 0.32))
	heel.add_child(nozzle)
	var fin := _slab(_rounded(PackedVector2Array([Vector2(0, 0.06), Vector2(0.045, -0.01), Vector2(0.045, -0.06), Vector2(0, -0.035)]), 0.008),
			0.008, _mat(paint))
	fin.basis = Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
	fin.position = Vector3(0, 0.06, pod_z + 0.032)
	heel.add_child(fin)
	# The tactical dressing: a hazard band over the nozzle, a steel ring,
	# lit lines either side of the fin and bolts on the cuff's side plate.
	heel.add_child(_cylinder(0.038, 0.038, 0.008, Vector3(0, 0.0, pod_z), _mat(accent, 1.8) if tier >= 3 else _mat(HAZARD), Vector3.ZERO, 16))
	if tier >= 2:
		# A lit coil ring round the pod, two on a Mk3.
		for k in tier - 1:
			heel.add_child(_cylinder(0.0395, 0.0395, 0.004, Vector3(0, 0.075 + k * 0.016, pod_z), _mat(accent, 1.8), Vector3.ZERO, 16))
	heel.add_child(_cylinder(0.039, 0.039, 0.006, Vector3(0, 0.04, pod_z), _mat(STEEL), Vector3.ZERO, 16))
	for x: float in [-0.022, 0.022]:
		heel.add_child(_box(Vector3(0.003, 0.06, 0.003), Vector3(x, 0.07, pod_z + 0.029), _mat(accent, 1.8)))
	for y: float in [0.05, 0.135]:
		outside.add_child(_cylinder(0.004, 0.004, 0.003, Vector3(side * 0.0635, y, -0.04), _mat(STEEL), Vector3(0, 0, PI / 2.0), 8))
	if tier >= 3:
		# Twin lit vents down the outside of the cuff.
		for z: float in [-0.03, -0.005]:
			outside.add_child(_box(Vector3(0.004, 0.04, 0.004), Vector3(side * 0.064, 0.085, z), _mat(accent, 2.0)))
	return root


## Opens a boot thruster's cuff wider (metres across, front to back) round
## a leg or shin armor bigger than it was made for, `grow` at its foot and
## `grow_top` at its top, so it follows the leg's taper close all the way up
## instead of standing off a thin ankle as wide as the calf (Caleb's ask):
## the cuff and its strap rebuilt to that shape, the lit side moved out and
## the heel thruster moved back with them.
static func fit_boot(boot: Node3D, side: float, grow: Vector2, grow_top: Variant = null) -> void:
	var cuff := boot.get_node_or_null("Cuff") as MeshInstance3D
	var strap := boot.get_node_or_null("CuffStrap") as MeshInstance3D
	if cuff == null or strap == null:
		return
	var top: Vector2 = grow if grow_top == null else grow_top
	cuff.mesh = _cuff(CUFF_RADIUS, CUFF_INNER, 0.02, CUFF_TOP - 0.005, cuff.material_override, grow, top).mesh
	strap.mesh = _cuff(CUFF_RADIUS + 0.004, CUFF_RADIUS - 0.004, 0.047, 0.063, strap.material_override,
			_cuff_grow(0.047, grow, top), _cuff_grow(0.063, grow, top)).mesh
	(boot.get_node("Side") as Node3D).position = Vector3(side * _cuff_grow(0.11, grow, top).x, 0.0, 0.0)
	(boot.get_node("Heel") as Node3D).position = Vector3(0.0, 0.0, _cuff_grow(0.06, grow, top).y)


## How much the cuff is opened at `y` up it, between `grow` at its foot and
## `grow_top` at its top.
static func _cuff_grow(y: float, grow: Vector2, grow_top: Vector2) -> Vector2:
	return grow.lerp(grow_top, clampf((y - 0.02) / (CUFF_TOP - 0.025), 0.0, 1.0))


## How far across a cuff opened `grow` wider reaches from its middle: its
## strap's outer edge.
static func cuff_reach(grow: Vector2) -> float:
	return CUFF_RADIUS + 0.004 + grow.x


# --- Parts ----------------------------------------------------------------------

## An open band round the ankle, `outer` to `inner` radius across (deeper
## front to back by `CUFF_DEPTH`, its middle `CUFF_Z` back) from `low` to
## `high` up, its edges rounded over, opened `grow` wider (across, front to
## back).
static func _cuff(outer: float, inner: float, low: float, high: float, mat: Material, grow := Vector2.ZERO,
		grow_top: Variant = null) -> MeshInstance3D:
	var top: Vector2 = grow if grow_top == null else grow_top
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12 if hard_cuffs else 28
	if hard_cuffs:
		st.set_smooth_group(-1)
	var lip := minf((outer - inner) * 0.5, (high - low) * 0.3)
	# The band's outline as it goes round: inner wall up, over the top, down
	# the outer wall and back under.
	var section := [Vector2(inner, low + lip), Vector2(inner, high - lip), Vector2(inner + lip, high), Vector2(outer - lip, high),
			Vector2(outer, high - lip), Vector2(outer, low + lip), Vector2(outer - lip, low), Vector2(inner + lip, low)]
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		for k in section.size():
			var p: Vector2 = section[k]
			var q: Vector2 = section[(k + 1) % section.size()]
			var gp := grow.lerp(top, clampf((p.y - low) / maxf(high - low, 0.001), 0.0, 1.0))
			var gq := grow.lerp(top, clampf((q.y - low) / maxf(high - low, 0.001), 0.0, 1.0))
			var v := [_cuff_at(p, a0, gp), _cuff_at(q, a0, gq), _cuff_at(q, a1, gq), _cuff_at(p, a1, gp)]
			st.add_vertex(v[0])
			st.add_vertex(v[2])
			st.add_vertex(v[1])
			st.add_vertex(v[0])
			st.add_vertex(v[3])
			st.add_vertex(v[2])
	st.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = st.commit()
	if mat is BaseMaterial3D:
		(mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	part.material_override = mat
	return part


static func _cuff_at(p: Vector2, a: float, grow: Vector2) -> Vector3:
	return Vector3(sin(a) * (p.x + grow.x), p.y, CUFF_Z - cos(a) * (p.x * CUFF_DEPTH + grow.y))


func _mat(color: Color, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	mat.metallic = 0.4
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	return mat


## A thin strip from `a` to `b` across a face looking back (+Z), `width`
## wide and `depth` deep: a panel line or a lit rail.
func _strip(root: Node3D, a: Vector3, b: Vector3, width: float, depth: float, mat: Material) -> void:
	var along := b - a
	var part := _box(Vector3(width, along.length(), depth), (a + b) * 0.5, mat)
	part.basis = Basis(Vector3.BACK, atan2(-along.x, along.y))
	root.add_child(part)


## A bolt head on a face looking back (+Z).
func _bolt(root: Node3D, at: Vector3, mat: Material, radius := 0.0055) -> void:
	root.add_child(_cylinder(radius, radius, 0.004, at, mat, Vector3(PI / 2.0, 0, 0), 8))


func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	return part


## A cylinder standing on Y, turned by `rot` (Euler).
func _cylinder(top: float, bottom: float, height: float, at: Vector3, mat: Material, rot := Vector3.ZERO, sides := 16) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.rotation = rot
	return part


## A flat plate cut to `outline` (in XY), `thickness` deep along Z and
## centered on it. For wings and fins.
func _slab(outline: PackedVector2Array, thickness: float, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := thickness * 0.5
	var tris := Geometry2D.triangulate_polygon(outline)
	# Every face is wound both ways, so the plate shows whichever way a
	# caller turns or mirrors it; the extra copies sit inside and are never seen.
	var ccw := not Geometry2D.is_polygon_clockwise(outline)
	for face: float in [1.0, -1.0]:
		st.set_normal(Vector3(0, 0, face))
		for i in range(0, tris.size(), 3):
			for k: int in [0, 1, 2, 0, 2, 1]:
				var p := outline[tris[i + k]]
				st.add_vertex(Vector3(p.x, p.y, half * face))
	var n := outline.size()
	for i in n:
		var a := outline[i]
		var b := outline[(i + 1) % n]
		var edge := (b - a).normalized()
		var out := Vector2(edge.y, -edge.x) if ccw else Vector2(-edge.y, edge.x)
		st.set_normal(Vector3(out.x, out.y, 0))
		var a0 := Vector3(a.x, a.y, -half)
		var a1 := Vector3(a.x, a.y, half)
		var b0 := Vector3(b.x, b.y, -half)
		var b1 := Vector3(b.x, b.y, half)
		for v: Vector3 in [a0, b1, b0, a0, a1, b1, a0, b0, b1, a0, b1, a1]:
			st.add_vertex(v)
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	return part


## A rounded slab: `size` (x wide, y tall) with corners of `radius`, `depth`
## deep along Z, and a bevel round its face (a second, thinner-edged slab
## inset over it), centred on `at`.
func _pillow(root: Node3D, size: Vector2, depth: float, radius: float, at: Vector3, mat: Material) -> void:
	var part := _pillow_mesh(size, depth, radius, mat)
	part.position = at
	root.add_child(part)


func _pillow_mesh(size: Vector2, depth: float, radius: float, mat: Material) -> Node3D:
	var holder := Node3D.new()
	var bevel := minf(0.008, minf(size.x, size.y) * 0.12)
	var back := _slab(_round_rect(size, radius), maxf(depth - bevel * 2.0, depth * 0.4), mat)
	holder.add_child(back)
	var inset := Vector2(maxf(size.x - bevel * 2.0, size.x * 0.6), maxf(size.y - bevel * 2.0, size.y * 0.6))
	holder.add_child(_slab(_round_rect(inset, maxf(radius - bevel, 0.002)), depth, mat))
	return holder


## The outline of a `size` rectangle round its middle with corners of `radius`.
static func _round_rect(size: Vector2, radius: float) -> PackedVector2Array:
	var r := minf(radius, minf(size.x, size.y) * 0.5)
	var hx := size.x * 0.5 - r
	var hy := size.y * 0.5 - r
	var out := PackedVector2Array()
	var steps := 4
	for corner in 4:
		var c := Vector2(hx if corner == 0 or corner == 3 else -hx, hy if corner < 2 else -hy)
		for i in steps + 1:
			var a := (corner + float(i) / steps) * PI * 0.5
			out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


## `outline` with each corner cut into a short round of `radius`.
static func _rounded(outline: PackedVector2Array, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := outline.size()
	for i in n:
		var p := outline[i]
		var prev := (outline[(i + n - 1) % n] - p)
		var next := (outline[(i + 1) % n] - p)
		var cut := minf(radius, minf(prev.length(), next.length()) * 0.4)
		out.append(p + prev.normalized() * cut)
		out.append(p + (prev.normalized() + next.normalized()) * cut * 0.3)
		out.append(p + next.normalized() * cut)
	return out


## A capsule standing on Y (`height` end to end), turned by `rot` (Euler).
func _capsule(radius: float, height: float, at: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(height, radius * 2.0)
	mesh.radial_segments = 16
	mesh.rings = 4
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.rotation = rot
	return part
