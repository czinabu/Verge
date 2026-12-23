extends RefCounted
## The helmet models, one per visor `mode` or `model` stat (see `Visor` and
## `ItemDB`), modelled in Blender (`tools/blender/helmets.py`, exported to
## `assets/gear/helmets/`) and worn the same in every view (first person
## leaves them out with the head, `ActorSkin.hide_head`; never a copy of
## their own). Used through `ActorSkin.build_helmet`.
##
## Sci-fi soldier, battle and tactical designs, each built around an
## anatomical combat profile (flat-crested crown, overhanging brow peak,
## recessed optics, hollowed cheeks, V-tapered jaw and ballistic nape
## undercut):
## - Junker (scrap, ""): welded Stahlhelm/trench-raider combat pot with
##   flared ear skirts, riveted seam band, crown weld ridge, bolted patch,
##   canted brow brim, octagonal cracked monocular goggle + welded slit eye,
##   V-tapered gas mask with swept cheek filter cans, hose and neck wrap.
## - Spotter ("zoom", recon): high-cut SF recon ballistic helm with beveled
##   sniper brow peak, rear counterweight bustle, forehead NVG mount +
##   articulated tri-lens telescopic rangefinder pod ("Lens0".."Lens2"),
##   narrow cheek-weld mandible, high-cut comms earcups and swept antennas.
## - Seeker ("scan", intel): stealth-fighter faceted cowl with pointed brow
##   beak, V-tapered eyeless faceplate with three V-angled lit radar slits,
##   dorsal radar spine with crown pulse-emitter fin ("Fin") and dome,
##   louvered ear sensor baffles and swept temple transceiver stalks.
## - Warden ("threat", assault) & exo "slit": chiseled heavy assault helm
##   with overhanging "Brow", recessed V-chevron visor, layered cheek plates
##   into a forward mandible prow, 360-degree threat-sense camera pods,
##   dorsal command crest, temple blades, bolted ear armor + rails,
##   occipital neck lames, dual rear batteries and IFF strobe.
## - Ember ("thermal"): angular ceramic thermal-hunter battle mask with
##   stepped brow hood, recessed V-tapered dark faceplate, octagonal IR
##   cyclops camera ("Lens") flanked by slanted thermal eyes, rebreather
##   snout with corrugated hoses, triple dorsal radiator fins, louvered ear
##   heat-sinks and rear thermal exhaust.
## - Ronin ("ronin"), "Wandering Blade": round black kabuto bowl with ribs
##   edged in gold, short riveted peak, small crescent with one tip broken
##   off, four flared crimson neck lames tied in gold cord, sculpted face
##   mask with two lit mouth slots and an indigo cloth knotted behind.
## - Apex ("apex"), "Slipstream": white racing shell drawn back to a point,
##   two dark channels over the crown, a visor swept round the sides, an
##   orange stripe down behind teardrop ear covers, angled chin vents and a
##   fairing that runs into the lamp.
##
## Worn with an armor frame, every helmet but the scrap visor takes the
## frame's plate, trim and fabric colours. Sized to the head per axis
## (`ActorSkin.helmet_size`).
## The head is hidden under a helmet, so each has a dark hood: an open face
## reads as a balaclava, never as a hole. A Mk2 wears custom-fitted `Mk2Trim`
## seams toggled on by `tier >= 2`. Built from `GearShapes` and merged into
## a mesh per material. Front is -Z; the middle of the head is the origin.

const G := preload("res://core/visual/gear_shapes.gd")

## The head a helmet is built round (`ActorSkin.helmet_size`); a helmet is
## drawn this much smaller than its measure, so it sits on a head.
const HEAD := Vector3(0.27, 0.31, 0.31)
const FIT := 0.86
## The hood under every helmet.
const R := Vector3(0.127, 0.146, 0.146)


## The materials one helmet is made of.
class Kit:
	var plate: StandardMaterial3D
	var plate2: StandardMaterial3D
	var fabric: StandardMaterial3D
	var metal: StandardMaterial3D
	var rubber: StandardMaterial3D
	var hood: StandardMaterial3D
	var glow: StandardMaterial3D
	var dim: StandardMaterial3D
	var visor: StandardMaterial3D
	var glass: StandardMaterial3D
	var glint: StandardMaterial3D
	var trim: StandardMaterial3D

	func _init(mode: String, accent: Color, shell: Color, colors := {}) -> void:
		var base: Color = PALETTE.get(mode, shell)
		if mode == "slit":
			base = shell
		# The two sets' helmets are bare lacquer and ceramic, as their plates.
		var set_own: Dictionary = SETS.get(mode, {})
		var sleek := not set_own.is_empty()
		var rough := 0.85 if mode == "" else (0.32 if sleek else 0.62)
		# Worn with an armor frame, the shell takes the frame's colours (its
		# paint too), so helmet and plates read as one kit.
		base = colors.get("plate", base)
		plate = G.mat(base, rough, 0.15 if mode != "" else 0.35, "plate", sleek)
		plate2 = G.mat(colors.get("plate2", set_own.get("plate2", base.darkened(0.42))), 0.32 if sleek else 0.7, 0.2, "plate", sleek)
		fabric = G.mat(colors.get("fabric", set_own.get("fabric", base.darkened(0.3).lerp(Color(0.3, 0.28, 0.24), 0.5))), 0.97, 0.0, "fabric")
		metal = G.mat(set_own.get("metal", Color(0.55, 0.56, 0.57)), 0.32, 0.85)
		rubber = G.mat(Color(0.05, 0.05, 0.055), 0.92, 0.0, "rubber")
		hood = G.mat(Color(0.05, 0.05, 0.055), 0.95, 0.0, "fabric")
		glow = G.glow(accent, 2.6)
		dim = G.glow(accent, 0.9)
		visor = G.glow(accent, 1.2)
		glass = G.glass(accent)
		glint = G.glint()
		trim = G.glow(accent, 1.4)


## Each design's shell colour; "slit" takes the colour it is given.
const PALETTE := {
	"": Color(0.42, 0.3, 0.2),
	"zoom": Color(0.44, 0.48, 0.53),
	"scan": Color(0.36, 0.37, 0.27),
	"threat": Color(0.26, 0.27, 0.29),
	"thermal": Color(0.54, 0.55, 0.54),
	"ronin": Color(0.46, 0.07, 0.06),
	"apex": Color(0.8, 0.81, 0.8),
}

## The helmets of the two armor sets (`ArmorModel` "sets"): their own second
## plate, cloth and metal, worn without their frame.
const SETS := {
	"ronin": {"plate2": Color(0.05, 0.05, 0.06), "fabric": Color(0.11, 0.12, 0.22), "metal": Color(0.78, 0.62, 0.34)},
	"apex": {"plate2": Color(0.78, 0.3, 0.08)},
}

## Every helmet modelled in Blender (`tools/blender/helmets.py`), by visor
## `mode` or item `model` stat (`ActorSkin.helmet_design`).
const MODELS := {
	"": "res://assets/gear/helmets/helm_scav.glb",
	"zoom": "res://assets/gear/helmets/helm_spotter.glb",
	"scan": "res://assets/gear/helmets/helm_seeker.glb",
	"threat": "res://assets/gear/helmets/helm_warden.glb",
	"slit": "res://assets/gear/helmets/helm_warden.glb",
	"thermal": "res://assets/gear/helmets/helm_ember.glb",
	"ronin": "res://assets/gear/helmets/helm_ronin.glb",
	"apex": "res://assets/gear/helmets/helm_apex.glb",
}


## The helmet for `mode`, its glass lit in `glass`, sized round a head of
## `size`; `shell_color` colours an exo's closed helm ("slit"). `tier` 2
## enables the model's `Mk2Trim` parts. The model is merged: what it is made
## of is listed in its "parts" meta (`GearShapes.has_part`). `colors`
## ("plate", "plate2", "fabric") are the worn frame's
## (`ActorSkin.helmet_colors`), {} for the helmet's own.
static func build(mode: String, glass: Color, size: Vector3, shell_color: Color, tier := 1, colors := {}) -> Node3D:
	var root := Node3D.new()
	root.name = "HelmetModel"
	root.scale = FIT * size / HEAD
	var m := Kit.new(mode, glass, shell_color, colors)
	_hood(root, m, not SETS.has(mode))
	var mk_tier := 1 if mode in ["", "slit"] else tier
	_from_model(root, m, MODELS.get(mode, MODELS[""]), mk_tier)
	return G.merge(root)


## Hangs a Blender helmet's parts on `root`, each surface in the kit's
## material its slot is named for ("plate", "glass", ...), so it is painted
## in the worn frame's colours and merged like any other helmet. Loaded at
## run time (an import a fresh checkout may not have yet). `Mk2Trim` parts
## are included only when `tier >= 2`.
static func _from_model(root: Node3D, m: Kit, path: String, tier := 1) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var inst := scene.instantiate() as Node3D
	var kit := {
		"plate": m.plate, "plate2": m.plate2, "fabric": m.fabric, "metal": m.metal,
		"rubber": m.rubber, "hood": m.hood, "glow": m.glow, "dim": m.dim,
		"visor": m.visor, "glass": m.glass, "trim": m.trim, "glint": m.glint,
	}
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		# "Lace.001" (Blender's copies) is a "Lace".
		var part := str(mi.name).get_slice(".", 0).get_slice("_0", 0)
		if tier < 2 and part.begins_with("Mk2Trim"):
			continue
		var xform := Transform3D.IDENTITY
		var at: Node = mi
		while at != inst and at is Node3D:
			xform = (at as Node3D).transform * xform
			at = at.get_parent()
		for i in mi.mesh.get_surface_count():
			var source := mi.mesh.surface_get_material(i)
			var slot := source.resource_name.get_slice(".", 0) if source != null else "plate"
			var one := ArrayMesh.new()
			one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mi.mesh.surface_get_arrays(i))
			G.add(root, part, one, kit.get(slot, m.plate), xform.origin, xform.basis)
	inst.free()


## The balaclava over the whole head, and the neck (a set's helmet leaves it
## to the suit's own collar, or to its cloth).
static func _hood(root: Node3D, m: Kit, neck := true) -> void:
	# Kept under the lowest crown, so it never shows through.
	G.add(root, "Hood", G.cap(R * Vector3(0.92, 0.86, 0.93), G.const_of(0.0), G.const_of(PI * 0.97), -PI, PI, 0.003, 20, 8),
			m.hood, Vector3(0, -R.y * 0.16, R.z * 0.02))
	if neck:
		G.cyl(root, "Neck", R.x * 0.62, R.y * 0.5, m.hood, Vector3(0, -R.y * 1.0, R.z * 0.12))
