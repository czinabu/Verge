class_name ShotFx
extends Node3D
## The firing effects: muzzle flashes, the light they throw, smoke, spent
## casings, tracers on their way, rail beams, rounds in flight and what a
## round does where it lands (docs/systems/guns-and-feel.md "Firing effects").
##
## View only, and skipped entirely on a headless server: nothing here
## touches the simulation. Every gun belongs to one effect family (its
## item's "fx" stat, `FAMILIES`), so a new gun picks a family as data and
## never needs new effect code. The same calls draw a shot in the first
## and the third person: they start at `Gun.muzzle_point`, wherever the
## gun is drawn, and are drawn in the world, never on the camera.
##
## Cheap at scale (docs/systems/performance.md): one `ShotFx` node per
## world holds a few layers, each one `MultiMesh` drawn in one call however
## many shots are live, with the particles stepped here and written into
## its buffer once a frame. Nothing is made or freed per shot. Each layer
## has a cap; past it a new particle takes the place of a live one. What a
## far shot would add that nobody could see (smoke, casings, sparks) is
## never made (`SMOKE_RANGE`, `CASING_RANGE`, `IMPACT_RANGE`), and the few
## flash lights (`LIGHTS`, no shadows) go to the flashes nearest the camera.

## Effect families. Every gun's item names one with its "fx" stat
## ("rifle" when it names none). Lengths in metres, times in seconds.
##   flash          the Blender flash shape ("star", "cone", "brake",
##                  "ring", or "" for none), `flash_len` long and
##                  `flash_width` wide, lasting `flash_life`
##   glow           the radius of the bloom at the muzzle
##   light          the flash light's energy (0 for none)
##   smoke          puffs left at the muzzle, `smoke_size` across
##   casing         the spent case thrown out ("rifle", "pistol", "shell",
##                  "cell", or "" when the gun keeps it)
##   worked         true: the case waits for the action to be worked by hand
##                  (`GunAction` throws it with `ShotFx.casing`)
##   spill          the cases a revolver drops as it is reloaded
##   tracer_*       the tracer: its width and length, and how fast it
##                  flies (0 draws the whole line at once, a beam)
##   core           how white-hot the tracer's middle is
##   energy         true: the flash and the glow take the gun's own colour
##                  (`Gun.tracer_color`), not the hot yellow of powder
##   impact         what a round does where it lands: "dust" (the world
##                  breaks up as what it is made of, `HITS`), "plasma",
##                  "arc" or "rail" (its own burst, and a burn)
##   hit            how hard it lands on the world: scales what is thrown up
##                  and the hole it leaves (1 when unset)
##   backblast      puffs thrown out behind (a launcher)
const FAMILIES := {
	"rifle": {"flash": "star", "flash_len": 0.42, "flash_width": 0.26, "flash_life": 0.05, "glow": 0.22,
		"light": 2.4, "smoke": 1, "smoke_size": 0.12, "casing": "rifle", "tracer_width": 0.03,
		"tracer_len": 7.0, "tracer_speed": 420.0, "core": 0.7, "impact": "dust"},
	"smg": {"flash": "star", "flash_len": 0.34, "flash_width": 0.24, "flash_life": 0.04, "glow": 0.17,
		"light": 1.6, "smoke": 1, "smoke_size": 0.09, "casing": "pistol", "tracer_width": 0.024,
		"tracer_len": 5.0, "tracer_speed": 380.0, "core": 0.6, "hit": 0.8, "impact": "dust"},
	"pistol": {"flash": "star", "flash_len": 0.28, "flash_width": 0.24, "flash_life": 0.045, "glow": 0.16,
		"light": 1.6, "smoke": 1, "smoke_size": 0.09, "casing": "pistol", "tracer_width": 0.026,
		"tracer_len": 5.0, "tracer_speed": 360.0, "core": 0.6, "hit": 0.8, "impact": "dust"},
	"marksman": {"flash": "brake", "flash_len": 0.75, "flash_width": 0.75, "flash_life": 0.065, "glow": 0.3,
		"light": 3.2, "smoke": 3, "smoke_size": 0.2, "casing": "rifle", "tracer_width": 0.04,
		"tracer_len": 12.0, "tracer_speed": 620.0, "core": 0.9, "hit": 1.5, "impact": "dust"},
	"shotgun": {"flash": "cone", "flash_len": 0.55, "flash_width": 0.55, "flash_life": 0.06, "glow": 0.34,
		"light": 3.4, "smoke": 3, "smoke_size": 0.22, "casing": "shell", "worked": true, "tracer_width": 0.016,
		"tracer_len": 2.5, "tracer_speed": 300.0, "core": 0.4, "hit": 0.6, "impact": "dust"},
	"hand_cannon": {"flash": "cone", "flash_len": 0.48, "flash_width": 0.46, "flash_life": 0.06, "glow": 0.3,
		"light": 3.0, "smoke": 2, "smoke_size": 0.16, "casing": "", "spill": "pistol", "tracer_width": 0.036,
		"tracer_len": 8.0, "tracer_speed": 460.0, "core": 0.8, "hit": 1.35, "impact": "dust"},
	"rail": {"flash": "ring", "flash_len": 0.05, "flash_width": 0.3, "flash_life": 0.18, "glow": 0.5,
		"light": 5.0, "smoke": 0, "smoke_size": 0.0, "casing": "cell", "tracer_width": 0.07,
		"tracer_len": 0.0, "tracer_speed": 0.0, "core": 1.0, "energy": true, "hit": 2.0, "impact": "rail"},
	"pulse": {"flash": "ring", "flash_len": 0.05, "flash_width": 0.16, "flash_life": 0.05, "glow": 0.24,
		"light": 1.6, "smoke": 0, "smoke_size": 0.0, "casing": "", "tracer_width": 0.07,
		"tracer_len": 3.2, "tracer_speed": 170.0, "core": 0.7, "energy": true, "impact": "plasma"},
	"cell": {"flash": "ring", "flash_len": 0.05, "flash_width": 0.13, "flash_life": 0.045, "glow": 0.18,
		"light": 1.6, "smoke": 0, "smoke_size": 0.0, "casing": "", "tracer_width": 0.05,
		"tracer_len": 2.4, "tracer_speed": 260.0, "core": 0.3, "energy": true, "hit": 0.6, "impact": "plasma"},
	"launcher": {"flash": "cone", "flash_len": 0.55, "flash_width": 0.7, "flash_life": 0.08, "glow": 0.45,
		"light": 4.0, "smoke": 2, "smoke_size": 0.25, "casing": "", "tracer_width": 0.0,
		"tracer_len": 0.0, "tracer_speed": 0.0, "core": 0.0, "energy": true, "impact": "plasma",
		"backblast": 6},
	"mortar": {"flash": "ring", "flash_len": 0.05, "flash_width": 0.3, "flash_life": 0.1, "glow": 0.35,
		"light": 2.6, "smoke": 2, "smoke_size": 0.18, "casing": "", "tracer_width": 0.0,
		"tracer_len": 0.0, "tracer_speed": 0.0, "core": 0.0, "energy": true, "impact": "arc"},
	"flak": {"flash": "cone", "flash_len": 0.5, "flash_width": 0.6, "flash_life": 0.07, "glow": 0.36,
		"light": 3.2, "smoke": 3, "smoke_size": 0.2, "casing": "", "tracer_width": 0.0,
		"tracer_len": 0.0, "tracer_speed": 0.0, "core": 0.0, "impact": "dust"},
}
## Powder's flash, before a gun's own colour.
const POWDER := Color(1.0, 0.62, 0.26)

## Past this from the camera a flash is only its glow (a far gunfight still
## sparkles), past `GLOW_RANGE` not even that; tracers are always drawn.
const FLASH_RANGE := 120.0
const GLOW_RANGE := 400.0
## How far from the camera smoke, casings and impacts are made at all.
const SMOKE_RANGE := 40.0
const CASING_RANGE := 14.0
const IMPACT_RANGE := 70.0
## A flash or glow nearer the camera than `NEAR_DIM` is dimmed toward
## `NEAR_DIM_MIN` of its brightness, so one at the eyes (anyone's, in either
## view) never whites out the screen.
const NEAR_DIM := 1.6
const NEAR_DIM_MIN := 0.4
## What a round does to each kind of ground (`StruckGround.KINDS`), at `hit` 1.
## Sizes in metres, speeds in metres a second.
##   puffs, puff, thick, life   how many puffs of dust, how wide each grows,
##                  how dense it starts and how long it hangs
##   throw, spread, fall   how fast the dust leaves the face, how far off
##                  straight, and how it falls (below 0 it drifts up)
##   bits, bit, bit_size, bit_speed   the solid pieces thrown: how many, the
##                  shape ("chip" or "splinter"), their size and speed
##   sparks, spark_odds   sparks off it, and how often there are any
##   mark, mark_size   the hole left (`MARKS`) and how wide
const HITS := {
	"hard": {"puffs": 4, "puff": 0.4, "thick": 0.85, "life": 0.7, "throw": 4.0, "spread": 0.22, "fall": 0.5,
		"bits": 8, "bit": "chip", "bit_size": 0.85, "bit_speed": 4.0, "sparks": 2, "spark_odds": 0.35,
		"mark": "hard", "mark_size": 0.2},
	"dirt": {"puffs": 6, "puff": 0.42, "thick": 0.95, "life": 0.9, "throw": 6.4, "spread": 0.13, "fall": 4.0,
		"bits": 10, "bit": "chip", "bit_size": 0.95, "bit_speed": 4.6, "sparks": 0, "spark_odds": 0.0,
		"mark": "soft", "mark_size": 0.26},
	"soft": {"puffs": 6, "puff": 0.44, "thick": 0.9, "life": 0.95, "throw": 6.4, "spread": 0.13, "fall": 4.0,
		"bits": 0, "bit": "chip", "bit_size": 0.4, "bit_speed": 3.0, "sparks": 0, "spark_odds": 0.0,
		"mark": "soft", "mark_size": 0.28},
	"snow": {"puffs": 6, "puff": 0.44, "thick": 0.95, "life": 1.1, "throw": 7.0, "spread": 0.13, "fall": 3.0,
		"bits": 8, "bit": "chip", "bit_size": 0.8, "bit_speed": 4.4, "sparks": 0, "spark_odds": 0.0,
		"mark": "soft", "mark_size": 0.28},
	"ice": {"puffs": 3, "puff": 0.28, "thick": 0.7, "life": 0.5, "throw": 3.0, "spread": 0.25, "fall": 1.0,
		"bits": 11, "bit": "chip", "bit_size": 0.8, "bit_speed": 4.6, "sparks": 0, "spark_odds": 0.0,
		"mark": "ice", "mark_size": 0.4},
	"wood": {"puffs": 3, "puff": 0.24, "thick": 0.6, "life": 0.5, "throw": 2.4, "spread": 0.4, "fall": 0.6,
		"bits": 9, "bit": "splinter", "bit_size": 1.3, "bit_speed": 3.8, "sparks": 0, "spark_odds": 0.0,
		"mark": "wood", "mark_size": 0.16},
	"metal": {"puffs": 1, "puff": 0.18, "thick": 0.4, "life": 0.4, "throw": 1.6, "spread": 0.4, "fall": -0.3,
		"bits": 0, "bit": "chip", "bit_size": 0.4, "bit_speed": 3.0, "sparks": 9, "spark_odds": 1.0,
		"mark": "metal", "mark_size": 0.12},
}
## The holes `shot_mark.gdshader` draws, in its order. "burn" is what a
## plasma, arc or rail round leaves on anything.
const MARKS := ["hard", "soft", "ice", "wood", "metal", "burn"]
## The most holes kept in a world at once (the oldest goes first), and how
## long one stays, in seconds.
const MOST_MARKS := 128
const MARK_LIFE := 20.0
## How far from the camera the bits a hit throws are made; past `SMOKE_RANGE`
## a hit is one larger puff, so a long shot still shows where it landed.
const BIT_RANGE := 22.0
## How many near hits a frame are drawn in full; the rest that frame are a
## puff and a hole, so a big fight or a shotgun costs little more than one gun.
const FULL_HITS := 3
## Flash lights: how many, and how far from the camera one is worth lighting.
const LIGHTS := 4
const LIGHT_RANGE := 40.0
## Each layer's cap: past it a new particle replaces a live one.
const CAPS := {"streak": 256, "glow": 256, "smoke": 128, "flash": 48, "rifle": 32, "pistol": 32,
		"shell": 16, "cell": 8, "slug": 8, "shard": 54,
		"dust": 96, "chip": 72, "splinter": 32, "billow": 64, "skirt": 36, "blast": 16, "earth": 8}
## The pieces modelled in Blender (`tools/blender/fx/build_fx.py`).
const BOOK_DIR := "res://assets/textures/fx/"
const MODEL_DIR := "res://assets/weapons/verge/fx/"
const FLASH_MODELS := {"star": "flash_star", "cone": "flash_cone", "brake": "flash_brake", "ring": "flash_ring"}
const CASING_MODELS := {"rifle": "casing_rifle", "pistol": "casing_pistol", "shell": "casing_shell", "cell": "casing_cell"}
const ROUND_MODELS := {"rocket": "round_rocket", "grenade": "round_arc", "slug": "round_slug", "flak": "round_flak"}

## An explosion (`_blast`), against its radius: half the width of the filmed
## card (its fire fills about two thirds of it), how long it plays for a
## blast of 1 m (longer with the square root of its size), how high its
## earth is thrown, and how wide the scorch it leaves. The soot colour of
## the smoke that hangs after it, and how many billows there are.
var blast_wide := 1.6
var blast_time := 1.15
var earth_high := 1.7
var scorch := 0.55
var billows := 6
## Dark puffs a flak shell leaves in the air (`_flak`).
var flak_puffs := 5
var soot := Color(0.12, 0.1, 0.086, 0.6)
## The kinds of ground (`StruckGround.KINDS`) a blast throws up in spikes.
const LOOSE := ["dirt", "snow", "soft"]

## False on a headless server: every call is then a no-op. Tests may turn
## it on to step the effects without drawing them.
static var enabled := DisplayServer.get_name() != "headless"
## Shapes loaded from `MODEL_DIR`, shared by every world (null: not there).
static var _models := {}

## Where the camera was this frame (effects far from it are skipped).
var _cam := Vector3.ZERO
var _has_cam := false
var _layers := {}
var _lights: Array[OmniLight3D] = []
var _light_life: PackedFloat32Array = PackedFloat32Array()
var _light_age: PackedFloat32Array = PackedFloat32Array()
var _light_energy: PackedFloat32Array = PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
## Live particles a frame ago, all layers together (for tests and benches).
var live := 0


# ------------------------------------------------------------- public calls

## The effects host of the world `parent` is in, made the first time
## (null when effects are off). One per world, freed with it.
static func of(parent: Node) -> ShotFx:
	if not enabled or parent == null or not parent.is_inside_tree():
		return null
	var raid := Raid.of(parent)
	var home: Node = raid if raid != null else parent
	var host := home.get_node_or_null("ShotFx") as ShotFx
	if host == null:
		host = ShotFx.new()
		host.name = "ShotFx"
		home.add_child(host)
	return host


## The family a gun's "fx" stat names, "rifle" when unknown.
static func family(name: String) -> Dictionary:
	return FAMILIES.get(name, FAMILIES["rifle"])


## A shot leaving the muzzle at `at` along `dir`: the flash, its glow and
## light, the smoke, and the spent case thrown out at `eject` (to the
## right of `dir`), bouncing on `floor_y`. `color` is the gun's
## (`Gun.tracer_color`); `own` marks the camera holder's own shot, whose
## flash always gets a light; `quiet` (a suppressor) shows no flash.
static func muzzle(parent: Node, fx: String, at: Vector3, dir: Vector3, color: Color, eject: Vector3,
		floor_y: float, own := false, quiet := false) -> void:
	var host := of(parent)
	if host != null:
		host._muzzle(family(fx), at, dir, color, eject, floor_y, own, quiet)


## One spent case thrown out at `at` by the hand working the action, to the
## right of `dir`; `spilled`, it only drops (a revolver's cylinder).
static func casing(parent: Node, fx: String, at: Vector3, dir: Vector3, floor_y: float, spilled := false) -> void:
	var host := of(parent)
	if host == null or host._far(at) >= CASING_RANGE:
		return
	var case := str(family(fx).get("spill" if spilled else "casing", ""))
	if case != "":
		host._casing(case, at, dir, floor_y, POWDER, host._rng.randf_range(0.02, 0.22) if spilled else 1.0)


## A round's tracer from `from` to `to`, flying at the family's speed (or
## drawn at once and left to fade over `life` for a beam).
static func tracer(parent: Node, fx: String, from: Vector3, to: Vector3, color: Color, life := 0.0) -> void:
	var host := of(parent)
	if host != null:
		host._tracer(family(fx), from, to, color, life)


## Where a round struck: what the family's "impact" makes, on a body or
## on the world (the face's `normal`, zero when unknown). The world breaks up
## as what `collider` is made of there (`StruckGround`) and keeps a hole.
## `struck` says what a round on a body hit, as the shooter can tell it
## (`Gun.struck_kind`): "flesh", "plate" (armor soaking it) or "head"; a
## body round then shows that instead of the plain spark, the same in both
## views. `along` is the round's way, for what sprays out behind.
static func impact(parent: Node, fx: String, at: Vector3, normal: Vector3, on_body: bool, color: Color,
		struck := "", along := Vector3.ZERO, collider: Object = null) -> void:
	var host := of(parent)
	if host != null:
		host._impact(family(fx), at, normal, on_body, color, struck, along, collider)
		if on_body:
			# A Kinetic Barrier's shell rings where it is struck.
			ChipView.struck(at)


## What a round on `body` is seen and heard to hit: `kind`
## (`Gun.struck_kind`), but "cloth" where its armor held and there is no
## plate there, only the frame's cloth or the suit under it. A body with no
## frame of its own to look at (a creature, a far copy) keeps `kind`.
static func struck_on(body: Actor, kind: String, at: Vector3, dir: Vector3) -> String:
	if kind != "plate" or not enabled or body.frame_id == "":
		return kind
	var host := of(body.get_parent())
	if host == null or host._far(at) > IMPACT_RANGE:
		return kind
	var skin := body.get_node_or_null("Skin")
	if skin == null or not "plate_wear" in skin or skin.plate_wear == null or skin.far:
		return kind
	return "plate" if skin.plate_wear.struck(at, dir) == "plate" else "cloth"


## Armor giving way at `at`: a hard flash, sparks and grit thrown `out` with
## pieces of plate in its `paint`, which fall to `floor_at` and lie a moment.
static func armor_break(parent: Node, at: Vector3, out: Vector3, paint: Color, floor_at: float) -> void:
	var host := of(parent)
	if host != null:
		host._armor_break(at, out, paint, floor_at)


## A round in flight's exhaust between two ticks: a rocket's fire and
## smoke, an arc charge's crackle.
static func exhaust(parent: Node, kind: String, from: Vector3, to: Vector3, color: Color) -> void:
	var host := of(parent)
	if host != null:
		host._exhaust(kind, from, to, color)


## An explosion reaching `radius`: a fireball in `color` that rolls up into
## smoke, sparks, and whatever ground is under it thrown up and scorched.
static func blast(parent: Node, at: Vector3, radius: float, color: Color) -> void:
	var host := of(parent)
	if host != null:
		host._blast(at, radius, color)


## A flak shell going off, its steel reaching `radius`, flying along `dir`: a
## hard flash, splinters thrown out all round and most of them on ahead, and
## a dark puff left hanging where it burst.
static func flak(parent: Node, at: Vector3, radius: float, dir: Vector3, color: Color) -> void:
	var host := of(parent)
	if host != null:
		host._flak(at, radius, dir, color)


## A vehicle or a big machine going up: burning fuel, `radius` across.
static func wreck(parent: Node, at: Vector3, radius: float) -> void:
	blast(parent, at, radius, Color(1.0, 0.5, 0.17))


## The model of a round in flight ("rocket", "grenade", "flak" or "slug"), pointing
## along -Z, or null when effects are off. One shared mesh.
static func round_model(kind: String) -> MeshInstance3D:
	if not enabled:
		return null
	var mesh := model(str(ROUND_MODELS.get(kind, "")))
	if mesh == null:
		return null
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## The mesh of Blender piece `piece` (`MODEL_DIR`), or null when it is not
## there (a fresh checkout before Godot has imported it).
static func model(piece: String) -> Mesh:
	if piece == "":
		return null
	if _models.has(piece):
		return _models[piece]
	var mesh: Mesh = null
	var path := MODEL_DIR + piece + ".glb"
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			var root := scene.instantiate()
			var found := root.find_children("*", "MeshInstance3D", true, false)
			if root is MeshInstance3D:
				mesh = (root as MeshInstance3D).mesh
			elif not found.is_empty():
				mesh = (found[0] as MeshInstance3D).mesh
			root.free()
	_models[piece] = mesh
	return mesh


# ------------------------------------------------------------------ layers

## One kind of particle drawn as one `MultiMesh`.
class Layer:
	enum Kind { STREAK, GLOW, SMOKE, FLASH, BODY, FILM }
	const STRIDE := 20
	var kind: Kind
	var cap := 0
	var count := 0
	var node: MultiMeshInstance3D
	var mm: MultiMesh
	var buffer := PackedFloat32Array()
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	## STREAK: the far end; FLASH: the way it points; BODY: the spin axis.
	var a := PackedVector3Array()
	## BODY: the length's direction at the start.
	var b := PackedVector3Array()
	var age := PackedFloat32Array()
	var life := PackedFloat32Array()
	## Size at the start and the end of its life (BODY: `s0` the scale of a
	## bit off the ground, which `shape` 1 marks; STREAK: width; a
	## travelling tracer keeps its speed in `s0`, its length in `s1` and
	## its width in `spin`).
	var s0 := PackedFloat32Array()
	var s1 := PackedFloat32Array()
	var col := PackedColorArray()
	var seed := PackedFloat32Array()
	var spin := PackedFloat32Array()
	## STREAK: 0 a spark stretched by its speed, 1 a tracer on its way,
	## 2 a beam fading in place. BODY: 0 thrown (falls, bounces), 1 flies
	## straight along `vel` (a slug). Otherwise unused.
	var mode := PackedInt32Array()
	## STREAK: the white core's share. GLOW: how star-shaped. FILM: how far
	## down the card the ground lies (0 none). FLASH: unused.
	var shape := PackedFloat32Array()
	var drag := PackedFloat32Array()
	var gravity := PackedFloat32Array()
	var floor_y := PackedFloat32Array()
	var drawn := PackedByteArray()
	## BODY: the spent case this layer draws (`Sfx.CASES`), heard as each one
	## lands, or "" for pieces that land in silence; and where the camera is.
	var case := ""
	var ear := Vector3.ZERO
	var _was_live := false

	func _init(host: Node3D, layer_kind: Kind, mesh: Mesh, material: Material, layer_cap: int) -> void:
		kind = layer_kind
		cap = layer_cap
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = cap
		mm.visible_instance_count = 0
		buffer.resize(cap * STRIDE)
		node = MultiMeshInstance3D.new()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if material != null:
			node.material_override = material
		# The shaders place the streaks and sprites themselves: never cull.
		node.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
		host.add_child(node)
		for arr: Variant in [pos, vel, a, b, age, life, s0, s1, col, seed, spin, mode, shape, drag, gravity, floor_y, drawn]:
			arr.resize(cap)

	## A new particle's index: the next free one, or a live one taken over.
	func take(rng: RandomNumberGenerator) -> int:
		var i := count
		if count < cap:
			count += 1
		else:
			i = rng.randi_range(0, cap - 1)
		age[i] = 0.0
		drawn[i] = 0
		vel[i] = Vector3.ZERO
		drag[i] = 0.0
		gravity[i] = 0.0
		mode[i] = 0
		spin[i] = 0.0
		shape[i] = 0.0
		seed[i] = rng.randf()
		return i

	func _kill(i: int) -> void:
		count -= 1
		if i == count:
			return
		pos[i] = pos[count]; vel[i] = vel[count]; a[i] = a[count]; b[i] = b[count]
		age[i] = age[count]; life[i] = life[count]; s0[i] = s0[count]; s1[i] = s1[count]
		col[i] = col[count]; seed[i] = seed[count]; spin[i] = spin[count]; mode[i] = mode[count]
		shape[i] = shape[count]; drag[i] = drag[count]; gravity[i] = gravity[count]
		floor_y[i] = floor_y[count]; drawn[i] = drawn[count]

	func step(delta: float) -> void:
		var i := 0
		while i < count:
			# A particle's life starts the frame it is first drawn, so a flash
			# shows at full however long the frame it was fired in.
			if drawn[i] == 0:
				i += 1
				continue
			age[i] += delta
			if age[i] >= life[i]:
				_kill(i)
				continue
			if kind == Kind.SMOKE or kind == Kind.GLOW or (kind == Kind.STREAK and mode[i] == 0):
				var v := vel[i]
				v *= maxf(0.0, 1.0 - drag[i] * delta)
				v.y -= gravity[i] * delta
				vel[i] = v
				pos[i] += v * delta
			elif kind == Kind.BODY:
				var v := vel[i]
				if mode[i] == 0:
					v.y -= 9.8 * delta
				var p := pos[i] + v * delta
				if mode[i] == 0 and p.y < floor_y[i] and v.y < 0.0:
					# A casing rings off the ground once or twice, then lies still.
					p.y = floor_y[i]
					if case != "":
						Sfx.case_fell(case, p, -v.y, node.get_world_3d(), ear)
					v = Vector3(v.x * 0.55, -v.y * 0.32, v.z * 0.55)
					spin[i] *= 0.5
					if v.y < 0.4:
						v = Vector3.ZERO
						spin[i] = 0.0
				vel[i] = v
				pos[i] = p
			i += 1

	func write() -> void:
		if count == 0 and not _was_live:
			return
		_was_live = count > 0
		if kind == Kind.GLOW or kind == Kind.SMOKE or kind == Kind.FILM:
			_write_sprites()
			return
		for i in count:
			drawn[i] = 1
			var t := clampf(age[i] / maxf(life[i], 0.0001), 0.0, 1.0)
			var c := col[i]
			match kind:
				Kind.STREAK:
					_write_streak(i, t, c)
				Kind.FLASH:
					var fwd := a[i]
					var basis := Basis.looking_at(fwd, Vector3.UP if absf(fwd.y) < 0.98 else Vector3.RIGHT)
					basis = basis.rotated(fwd, seed[i] * TAU)
					var grow := 0.7 + 0.5 * t
					c.a *= 1.0 - t * t
					# The shape's length runs along its -Z: `s1` long, `s0` wide.
					_put(i, basis.x * s0[i] * grow, basis.y * s0[i] * grow, basis.z * s1[i] * grow, pos[i], c,
							seed[i], t)
				Kind.BODY:
					var axis := a[i]
					var roll := spin[i] * age[i]
					if shape[i] > 0.0:
						# A bit off the ground, any way up: only its tumble, and it
						# shrinks away at the end.
						var scale := s0[i] * (1.0 - t * t * t)
						var tumble := Basis(axis, seed[i] * TAU + roll)
						_put(i, tumble.x * scale, tumble.y * scale, tumble.z * scale, pos[i], c, 0.0, 0.0)
						continue
					var length_dir := b[i] if mode[i] == 0 else vel[i].normalized()
					var basis := Basis.looking_at(length_dir, Vector3.UP if absf(length_dir.y) < 0.98 else Vector3.RIGHT)
					if mode[i] == 0 and absf(roll) > 0.0:
						basis = Basis(axis, roll) * basis
					_put(i, basis.x, basis.y, basis.z, pos[i], c, 0.0, 0.0)
		mm.buffer = buffer
		mm.visible_instance_count = count

	## Glows and smoke, the most numerous, written straight into the buffer:
	## a sprite needs only its middle, its size, colour and turn.
	func _write_sprites() -> void:
		var buf := buffer
		var smoke := kind == Kind.SMOKE
		var film := kind == Kind.FILM
		for i in count:
			drawn[i] = 1
			var t := clampf(age[i] / maxf(life[i], 0.0001), 0.0, 1.0)
			var c := col[i]
			var size: float
			if film:
				# The shader plays it, and thins it out at the end.
				size = s0[i]
			elif smoke:
				size = lerpf(s0[i], s1[i], 1.0 - (1.0 - t) * (1.0 - t))
				c.a *= minf(1.0, t * 8.0) * (1.0 - t)
			else:
				size = lerpf(s0[i], s1[i], t)
				c.a *= (1.0 - t) * (1.0 - t)
			var o := pos[i]
			var k := i * STRIDE
			buf[k] = size; buf[k + 1] = 0.0; buf[k + 2] = 0.0; buf[k + 3] = o.x
			buf[k + 4] = 0.0; buf[k + 5] = size; buf[k + 6] = 0.0; buf[k + 7] = o.y
			buf[k + 8] = 0.0; buf[k + 9] = 0.0; buf[k + 10] = size; buf[k + 11] = o.z
			buf[k + 12] = c.r; buf[k + 13] = c.g; buf[k + 14] = c.b; buf[k + 15] = c.a
			buf[k + 16] = t if film else seed[i] * TAU + spin[i] * age[i]; buf[k + 17] = shape[i] if kind == Kind.GLOW else seed[i]
			if film:
				buf[k + 18] = shape[i]
		buffer = buf
		mm.buffer = buf
		mm.visible_instance_count = count

	func _write_streak(i: int, t: float, c: Color) -> void:
		var tail := pos[i]
		var head := a[i]
		var width := s0[i]
		match mode[i]:
			0:
				# A spark: stretched along its way by its speed.
				var v := vel[i]
				var speed := v.length()
				head = pos[i]
				tail = head - (v / maxf(speed, 0.001)) * clampf(speed * 0.025, 0.03, 0.4)
				width = lerpf(s0[i], s1[i], t)
				c.a *= 1.0 - t
			1:
				# A tracer on its way: the stretch of `s1` behind its head.
				var whole := pos[i].distance_to(a[i])
				var dir := (a[i] - pos[i]) / maxf(whole, 0.001)
				var head_d := minf(age[i] * s0[i], whole)
				var tail_d := clampf(head_d - s1[i], 0.0, whole)
				head = pos[i] + dir * head_d
				tail = pos[i] + dir * tail_d
				width = lerpf(spin[i], spin[i] * 0.7, t)
				if head_d >= whole:
					# Arrived: what is left of it runs into the mark and is gone.
					c.a *= clampf(1.0 - (tail_d / maxf(whole, 0.001) - 0.98) * 50.0, 0.0, 1.0)
			2:
				width = lerpf(s0[i], s1[i], t)
				c.a *= (1.0 - t) * (1.0 - t * 0.5)
		var axis := head - tail
		var side := axis.cross(Vector3.UP)
		if side.length_squared() < 1e-8:
			side = axis.cross(Vector3.RIGHT)
		side = side.normalized() * width
		var third := axis.cross(side).normalized() * width
		_put(i, axis, side, third, (head + tail) * 0.5, c, shape[i], 0.6 if mode[i] == 1 else 0.2)

	func _put(i: int, x: Vector3, y: Vector3, z: Vector3, o: Vector3, c: Color, cu_x: float, cu_y: float) -> void:
		var k := i * STRIDE
		buffer[k] = x.x; buffer[k + 1] = y.x; buffer[k + 2] = z.x; buffer[k + 3] = o.x
		buffer[k + 4] = x.y; buffer[k + 5] = y.y; buffer[k + 6] = z.y; buffer[k + 7] = o.y
		buffer[k + 8] = x.z; buffer[k + 9] = y.z; buffer[k + 10] = z.z; buffer[k + 11] = o.z
		buffer[k + 12] = c.r; buffer[k + 13] = c.g; buffer[k + 14] = c.b; buffer[k + 15] = c.a
		buffer[k + 16] = cu_x; buffer[k + 17] = cu_y; buffer[k + 18] = 0.0; buffer[k + 19] = 0.0


## The holes rounds leave on the world: one `MultiMesh`, written only when
## one is made. The shader fades each by its own age, so holes that only lie
## there cost nothing but one number a frame.
class Holes:
	var node: MultiMeshInstance3D
	var mm: MultiMesh
	var mat: ShaderMaterial
	var births := PackedFloat32Array()
	var count := 0
	var clock := 0.0
	var _next := 0
	var _left := 0.0

	func _init(host: Node3D) -> void:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		mat = ShaderMaterial.new()
		mat.shader = load("res://assets/shaders/shot_mark.gdshader") as Shader
		mat.set_shader_parameter("life", MARK_LIFE)
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = MOST_MARKS
		mm.visible_instance_count = 0
		births.resize(MOST_MARKS)
		node = MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
		node.visible = false
		host.add_child(node)

	func add(at: Vector3, normal: Vector3, size: float, mark: String, color: Color, rng: RandomNumberGenerator) -> void:
		var up := Vector3.RIGHT if absf(normal.y) > 0.99 else Vector3.UP
		# A quad faces its +Z, so +Z points out of the face.
		var basis := Basis.looking_at(-normal, up)
		# Turned any way round, but for wood, whose grain runs along or up.
		if mark != "wood":
			basis = basis.rotated(normal, rng.randf() * TAU)
		var i := _next
		_next = (_next + 1) % MOST_MARKS
		count = mini(count + 1, MOST_MARKS)
		births[i] = clock
		mm.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE * size), at + normal * 0.006))
		mm.set_instance_color(i, color)
		mm.set_instance_custom_data(i, Color(MARKS.find(mark), rng.randf(), clock, 0.0))
		mm.visible_instance_count = count
		node.visible = true
		_left = MARK_LIFE

	func step(delta: float) -> void:
		if not node.visible:
			return
		clock += delta
		_left -= delta
		if _left <= 0.0:
			# All gone: start over, which also keeps the clock small.
			node.visible = false
			count = 0
			_next = 0
			clock = 0.0
			mm.visible_instance_count = 0
		mat.set_shader_parameter("now", clock)


var _holes: Holes
## Hits drawn in full since the last frame (`FULL_HITS`).
var _full := 0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rng.randomize()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_layers["streak"] = Layer.new(self, Layer.Kind.STREAK, quad, _shader_mat("shot_streak"), CAPS["streak"])
	_layers["glow"] = Layer.new(self, Layer.Kind.GLOW, quad, _shader_mat("shot_glow"), CAPS["glow"])
	_layers["smoke"] = Layer.new(self, Layer.Kind.SMOKE, quad, _shader_mat("shot_smoke", {"puffs": "puff"}), CAPS["smoke"])
	_layers["dust"] = Layer.new(self, Layer.Kind.SMOKE, quad, _shader_mat("shot_dust"), CAPS["dust"])
	_layers["billow"] = Layer.new(self, Layer.Kind.SMOKE, quad, _shader_mat("shot_billow", {"puffs": "puff"}), CAPS["billow"])
	_layers["skirt"] = Layer.new(self, Layer.Kind.SMOKE, quad, _shader_mat("shot_billow", {"puffs": "puff"}), CAPS["skirt"])
	_layers["blast"] = Layer.new(self, Layer.Kind.FILM, quad, _shader_mat("shot_blast", {"book": "burst"}), CAPS["blast"])
	_layers["earth"] = Layer.new(self, Layer.Kind.FILM, quad, _shader_mat("shot_blast",
			{"book": "dirt", "frames": 32.0, "burns": false}), CAPS["earth"])
	# Smoke behind, then the fire, then what is thrown up in front of it.
	(_layers["skirt"] as Layer).node.sorting_offset = 0.15
	(_layers["blast"] as Layer).node.sorting_offset = 0.1
	(_layers["earth"] as Layer).node.sorting_offset = 0.2
	(_layers["glow"] as Layer).node.sorting_offset = 0.3
	(_layers["streak"] as Layer).node.sorting_offset = 0.3
	# Made with the rest, so the first hit does not wait for them.
	_bit_layer("chip")
	_bit_layer("splinter")
	_holes = Holes.new(self)
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.visible = false
		light.omni_attenuation = 1.6
		add_child(light)
		_lights.append(light)
	_light_life.resize(LIGHTS)
	_light_age.resize(LIGHTS)
	_light_energy.resize(LIGHTS)


## The flash layer for shape `shape`, made on first use.
func _flash_layer(shape: String) -> Layer:
	var key := "flash_" + shape
	if not _layers.has(key):
		var mesh := model(str(FLASH_MODELS.get(shape, "")))
		if mesh == null:
			# Not imported yet: a crossed pair of quads stands in.
			mesh = _crossed_quads()
		_layers[key] = Layer.new(self, Layer.Kind.FLASH, mesh, _shader_mat("shot_flash"), CAPS["flash"])
	return _layers[key]


## The layer of solid piece `piece` (a casing or a slug), null without its model.
func _body_layer(piece: String, cap_key: String) -> Layer:
	var key := "body_" + piece
	if not _layers.has(key):
		var mesh := model(piece)
		if mesh == null:
			_layers[key] = null
		else:
			_layers[key] = Layer.new(self, Layer.Kind.BODY, mesh, null, CAPS[cap_key])
	return _layers[key]


static var _materials := {}
static var _books := {}

## The material of `shader` with `settings` (a String is a sheet of pictures
## in `BOOK_DIR`), one for each pair, shared by every world.
static func _shader_mat(shader: String, settings := {}) -> ShaderMaterial:
	var key := shader if settings.is_empty() else shader + str(settings)
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = load("res://assets/shaders/%s.gdshader" % shader) as Shader
		for setting: String in settings:
			mat.set_shader_parameter(setting, book(settings[setting]) if settings[setting] is String else settings[setting])
		_materials[key] = mat
	return _materials[key]


## Sheet `name` of the explosion pictures (`tools/blast_sheets`), or null when
## it is not there (a fresh checkout before Godot has imported it). Kept once
## loaded, so no blast waits for the disk.
static func book(name: String) -> TextureLayered:
	if not _books.has(name):
		var path := BOOK_DIR + name + ".png"
		_books[name] = load(path) as TextureLayered if ResourceLoader.exists(path) else null
	return _books[name]


static func _crossed_quads() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: Vector3 in [Vector3.RIGHT, Vector3.UP]:
		var pts := [Vector3.ZERO - side * 0.5, Vector3.ZERO + side * 0.5, Vector3(0, 0, -1) + side * 0.2, Vector3(0, 0, -1) - side * 0.2]
		var uvs := [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[k])
			st.add_vertex(pts[k])
	return st.commit()


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	_has_cam = camera != null
	if _has_cam:
		_cam = camera.global_position
	delta = minf(delta, 0.1)
	var total := 0
	for key: String in _layers:
		var layer: Variant = _layers[key]
		if layer == null:
			continue
		(layer as Layer).ear = _cam
		(layer as Layer).step(delta)
		(layer as Layer).write()
		total += (layer as Layer).count
	live = total
	_full = 0
	_holes.step(delta)
	for i in LIGHTS:
		var light := _lights[i]
		if not light.visible:
			continue
		_light_age[i] += delta
		var t := _light_age[i] / maxf(_light_life[i], 0.001)
		if t >= 1.0:
			light.visible = false
		else:
			light.light_energy = _light_energy[i] * (1.0 - t) * (1.0 - t)


func _far(at: Vector3) -> float:
	return _cam.distance_to(at) if _has_cam else 0.0


# ------------------------------------------------------------------ makers

func _muzzle(fam: Dictionary, at: Vector3, dir: Vector3, color: Color, eject: Vector3, floor_at: float,
		own: bool, quiet: bool) -> void:
	var far := _far(at)
	var hot: Color = color if bool(fam.get("energy", false)) else POWDER
	var dim := lerpf(NEAR_DIM_MIN, 1.0, smoothstep(0.3, NEAR_DIM, far)) if _has_cam else 1.0
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	if not quiet and far < GLOW_RANGE:
		var shape := str(fam.get("flash", ""))
		if shape != "" and far < FLASH_RANGE:
			var layer := _flash_layer(shape)
			var i := layer.take(_rng)
			layer.pos[i] = at
			layer.a[i] = dir
			layer.life[i] = float(fam.flash_life)
			if shape == "ring":
				# A ring stands across the bore (the shape lies across its -Z) and swells.
				layer.s0[i] = float(fam.flash_width)
				layer.s1[i] = float(fam.flash_width)
			else:
				var jitter := _rng.randf_range(0.8, 1.15)
				layer.s0[i] = float(fam.flash_width) * jitter
				layer.s1[i] = float(fam.flash_len) * jitter
			layer.col[i] = Color(hot.r, hot.g, hot.b, 1.8 * dim)
		# The bloom round the muzzle, seen from anywhere.
		var g := _glow(at + dir * 0.04, float(fam.glow), float(fam.glow) * 1.4,
				maxf(0.05, float(fam.flash_life) * 1.3), Color(hot.r, hot.g, hot.b, (1.4 * dim) if far < FLASH_RANGE else 2.4))
		if far >= FLASH_RANGE:
			# Far off the glow alone carries the flash: keep it a few pixels across.
			(_layers["glow"] as Layer).s0[g] = maxf(float(fam.glow), far * 0.004)
			(_layers["glow"] as Layer).s1[g] = (_layers["glow"] as Layer).s0[g]
		if float(fam.get("light", 0.0)) > 0.0 and far < LIGHT_RANGE:
			_light(at + dir * 0.2, hot, float(fam.light), float(fam.flash_life) * 1.6, own)
	if far < SMOKE_RANGE:
		var puffs := int(fam.get("smoke", 0))
		if quiet:
			puffs = maxi(puffs, 1)
		for k in puffs:
			var s := _smoke(at + dir * (0.05 + 0.08 * k), float(fam.smoke_size) * _rng.randf_range(0.6, 1.0),
					float(fam.smoke_size) * _rng.randf_range(2.6, 3.8), _rng.randf_range(0.7, 1.3),
					Color(0.62, 0.6, 0.57, 0.28))
			(_layers["smoke"] as Layer).vel[s] = dir * _rng.randf_range(1.0, 3.0) + _rand_dir() * 0.25 + Vector3.UP * 0.2
			(_layers["smoke"] as Layer).drag[s] = 3.0
			(_layers["smoke"] as Layer).gravity[s] = -0.35
		for k in int(fam.get("backblast", 0)):
			var s := _smoke(at - dir * 0.9, 0.2, _rng.randf_range(0.8, 1.3), _rng.randf_range(0.9, 1.6),
					Color(0.55, 0.53, 0.5, 0.4))
			(_layers["smoke"] as Layer).vel[s] = -dir * _rng.randf_range(4.0, 9.0) + _rand_dir() * 1.5
			(_layers["smoke"] as Layer).drag[s] = 2.5
			(_layers["smoke"] as Layer).gravity[s] = -0.3
	var case := str(fam.get("casing", ""))
	if case != "" and far < CASING_RANGE and not bool(fam.get("worked", false)):
		_casing(case, eject, dir, floor_at, color)


func _casing(case: String, at: Vector3, dir: Vector3, floor_at: float, color: Color, thrown := 1.0) -> void:
	var layer := _body_layer(str(CASING_MODELS.get(case, "")), case)
	if layer == null:
		return
	layer.case = case
	var right := dir.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT
	var i := layer.take(_rng)
	layer.pos[i] = at
	layer.vel[i] = (right * _rng.randf_range(2.2, 3.4) + Vector3.UP * _rng.randf_range(1.4, 2.4) \
			- dir * _rng.randf_range(0.0, 0.8)) * thrown
	layer.a[i] = (_rand_dir() + Vector3(0.01, 0.0, 0.0)).normalized()
	layer.b[i] = right
	layer.spin[i] = _rng.randf_range(14.0, 26.0)
	layer.life[i] = 1.2
	layer.floor_y[i] = floor_at
	layer.mode[i] = 0
	if case == "cell":
		# A spent rail cell sheds a last glow as it falls.
		_glow(at, 0.05, 0.02, 0.4, Color(color.r, color.g, color.b, 1.2))


func _tracer(fam: Dictionary, from: Vector3, to: Vector3, color: Color, life: float) -> void:
	var streaks: Layer = _layers["streak"]
	var whole := from.distance_to(to)
	if whole < 0.1:
		return
	var speed := float(fam.get("tracer_speed", 0.0))
	var width := float(fam.get("tracer_width", 0.03))
	if width <= 0.0:
		return
	var i := streaks.take(_rng)
	streaks.pos[i] = from
	streaks.a[i] = to
	streaks.shape[i] = float(fam.get("core", 0.6))
	streaks.col[i] = Color(color.r, color.g, color.b, 1.6)
	if speed > 0.0 and life <= 0.0:
		streaks.mode[i] = 1
		streaks.s0[i] = speed
		streaks.spin[i] = width
		streaks.s1[i] = float(fam.tracer_len)
		streaks.life[i] = whole / speed + float(fam.tracer_len) / speed
		return
	# A beam: the whole line at once, thinning as it fades, a wide soft
	# sheath round a white core, and motes winding round it.
	life = maxf(life, 0.08)
	streaks.mode[i] = 2
	streaks.s0[i] = width
	streaks.s1[i] = width * 0.25
	streaks.life[i] = life
	streaks.col[i] = Color(color.r, color.g, color.b, 2.5)
	var sheath := streaks.take(_rng)
	streaks.pos[sheath] = from
	streaks.a[sheath] = to
	streaks.mode[sheath] = 2
	streaks.s0[sheath] = width * 4.0
	streaks.s1[sheath] = width * 7.0
	streaks.life[sheath] = life * 0.7
	streaks.shape[sheath] = 0.0
	streaks.col[sheath] = Color(color.r, color.g, color.b, 0.5)
	var dir := (to - from) / whole
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var up := side.cross(dir).normalized()
	var motes := mini(90, int(whole / 0.7))
	var glows: Layer = _layers["glow"]
	for k in motes:
		var s := whole * (float(k) + _rng.randf()) / float(maxi(motes, 1))
		var turn := s * 2.4
		var round_at := (side * cos(turn) + up * sin(turn))
		var g := _glow(from + dir * s + round_at * 0.11, 0.05, 0.12, life * _rng.randf_range(0.5, 1.0),
				Color(color.r, color.g, color.b, 0.9))
		glows.vel[g] = round_at * 0.25
		glows.drag[g] = 0.5
	# The slug itself, gone down the line in a blink.
	var slugs := _body_layer("round_slug", "slug")
	if slugs != null:
		var j := slugs.take(_rng)
		slugs.pos[j] = from
		slugs.vel[j] = dir * 900.0
		slugs.mode[j] = 1
		slugs.life[j] = whole / 900.0


func _impact(fam: Dictionary, at: Vector3, normal: Vector3, on_body: bool, color: Color, struck := "",
		along := Vector3.ZERO, collider: Object = null) -> void:
	if _far(at) > IMPACT_RANGE:
		return
	var kind := str(fam.get("impact", "dust"))
	var out := normal if not normal.is_zero_approx() else Vector3.UP
	if not on_body:
		_ground_hit(fam, at, normal, along, StruckGround.of(collider, Worlds.current, at), collider)
	if on_body and struck != "":
		_body_impact(struck, at, out, along)
		if kind == "dust":
			return
	match kind:
		"dust":
			if on_body:
				_glow(at, 0.05, 0.14, 0.12, Color(1.0, 0.5, 0.22, 1.4))
				_sparks(at, out, 3, Color(1.0, 0.55, 0.25), 3.0)
		"plasma", "arc":
			var c := color
			_glow(at + out * 0.05, 0.1, 0.28, 0.14, Color(c.r, c.g, c.b, 1.8))
			_sparks(at, out, 4 if kind == "plasma" else 6, c, 4.0)
		"rail":
			_glow(at + out * 0.05, 0.2, 0.6, 0.35, Color(color.r, color.g, color.b, 2.4))
			_sparks(at, out, 10, color.lerp(Color.WHITE, 0.4), 7.0)
			var s := _smoke(at + out * 0.1, 0.15, 0.6, 1.2, Color(0.6, 0.62, 0.65, 0.4))
			(_layers["smoke"] as Layer).vel[s] = out * 1.2
			(_layers["smoke"] as Layer).drag[s] = 2.0


## The world breaking up where a round struck it: `ground` is its kind and
## dust colour (`StruckGround.of`), `HITS` what that kind does.
func _ground_hit(fam: Dictionary, at: Vector3, normal: Vector3, along: Vector3, ground: Array,
		collider: Object) -> void:
	var kind: String = ground[0]
	var dust: Color = ground[1]
	var hit: Dictionary = HITS[kind]
	var size := float(fam.get("hit", 1.0))
	var far := _far(at)
	var out := normal if not normal.is_zero_approx() else (-along if not along.is_zero_approx() else Vector3.UP)
	# What is thrown leans the way the round would have glanced.
	var glance := along.bounce(out).normalized() if not along.is_zero_approx() and along.dot(out) < 0.0 else out
	var way := (out + glance * 0.45).normalized()
	var powder := str(fam.get("impact", "dust")) == "dust"
	if powder and int(hit.sparks) > 0 and _rng.randf() < float(hit.spark_odds):
		_glow(at + out * 0.03, 0.04, 0.12, 0.06, Color(1.0, 0.7, 0.4, 1.6))
		_sparks(at, way, _rng.randi_range(1, int(hit.sparks)) if kind != "metal" else roundi(int(hit.sparks) * size),
				Color(1.0, 0.72, 0.35), 6.0)
	var layer: Layer = _layers["dust"]
	var tint := dust.srgb_to_linear()
	# Ground to powder it is paler than the face it came off, so it shows.
	var pale := (tint * 1.35 + Color(0.03, 0.03, 0.03)).clamp()
	var full := far < SMOKE_RANGE and _full < FULL_HITS
	if full:
		_full += 1
	var puffs := int(hit.puffs) if full else 1
	if size < 0.7:
		# A pellet, one of many together.
		puffs = mini(puffs, 2)
	for k in puffs:
		# One plume: the first puff goes far, each after it less, the last
		# billowing where it struck.
		var reach := 1.0 - 0.9 * k / maxf(puffs - 1, 1.0)
		var i := layer.take(_rng)
		layer.pos[i] = at + out * 0.03
		layer.vel[i] = (way + _rand_dir() * float(hit.spread) ) * float(hit.throw) * reach * sqrt(size)
		layer.drag[i] = 4.5
		layer.gravity[i] = float(hit.fall)
		layer.s0[i] = 0.035 * size
		layer.s1[i] = float(hit.puff) * size * _rng.randf_range(0.75, 1.1) * (1.0 if far < SMOKE_RANGE else 1.5)
		layer.life[i] = float(hit.life) * _rng.randf_range(0.75, 1.15)
		layer.col[i] = Color(pale.r, pale.g, pale.b, float(hit.thick))
		layer.spin[i] = _rng.randf_range(-0.8, 0.8)
	if full and far < BIT_RANGE:
		_bits(hit, at, out, way, dust, size)
	# A hole in something that moves would hang in the air behind it.
	if not normal.is_zero_approx() and not (collider is Node and ((collider as Node).is_in_group("vehicles") \
			or collider is AnimatableBody3D or collider is RigidBody3D or collider is CharacterBody3D)):
		_holes.add(at, normal, float(hit.mark_size) * sqrt(size) * _rng.randf_range(0.8, 1.2) * (1.0 if powder else 1.5),
				str(hit.mark) if powder else "burn", tint, _rng)


## The solid pieces a hit throws: chips of stone, clods, ice or splinters.
func _bits(hit: Dictionary, at: Vector3, out: Vector3, way: Vector3, color: Color, size: float) -> void:
	var count := roundi(int(hit.bits) * size * _rng.randf_range(0.6, 1.2))
	if count <= 0:
		return
	var layer := _bit_layer(str(hit.bit))
	for k in count:
		var i := layer.take(_rng)
		layer.pos[i] = at + out * 0.02
		layer.vel[i] = (way + _rand_dir() * 0.75).normalized() * float(hit.bit_speed) * _rng.randf_range(0.35, 1.0)
		layer.a[i] = (_rand_dir() + Vector3(0.01, 0.0, 0.0)).normalized()
		layer.spin[i] = _rng.randf_range(8.0, 24.0)
		layer.s0[i] = float(hit.bit_size) * _rng.randf_range(0.5, 1.2) * minf(size, 1.4)
		layer.shape[i] = 1.0
		layer.life[i] = _rng.randf_range(0.5, 1.0)
		# Off the ground they come down on it; off a wall they are gone first.
		layer.floor_y[i] = at.y + 0.008 if out.y > 0.6 else at.y - 1.5
		layer.mode[i] = 0
		layer.col[i] = color.darkened(_rng.randf_range(0.0, 0.35))



## What a round does to a body, by what it hit (`impact`'s `struck`):
## flesh a dark spray that bursts out of the wound and a fainter one out
## behind; plates a bright cyan-white crack of sparks off the metal and a
## puff of grit; a head a hot white flash with a ring of sparks and the
## spray, so it reads at a glance from the shooter's eyes.
var flesh_color := Color(0.38, 0.03, 0.025, 0.8)
var plate_spark := Color(0.75, 0.95, 1.0)
var pad_puff := Color(0.36, 0.34, 0.31, 0.5)
var head_flash := Color(1.0, 0.85, 0.6, 2.2)


func _body_impact(struck: String, at: Vector3, out: Vector3, along: Vector3) -> void:
	var back := along.normalized() if not along.is_zero_approx() else -out
	var near := _far(at) < SMOKE_RANGE
	match struck:
		"plate":
			_glow(at + out * 0.03, 0.06, 0.18, 0.09, Color(0.7, 0.92, 1.0, 1.8))
			_sparks(at, out, _rng.randi_range(5, 8), plate_spark, 6.5)
			if near:
				var s := _smoke(at + out * 0.04, 0.04, 0.16, 0.35, Color(0.55, 0.58, 0.6, 0.4))
				(_layers["smoke"] as Layer).vel[s] = out * 1.5 + _rand_dir() * 0.4
				(_layers["smoke"] as Layer).drag[s] = 5.0
		"cloth":
			# Soaked by padding: a puff of fibre and dust, no metal in it.
			_glow(at + out * 0.02, 0.03, 0.08, 0.05, Color(1.0, 0.75, 0.5, 0.8))
			if near:
				for k in 2:
					var s := _smoke(at + out * 0.03, 0.04, _rng.randf_range(0.14, 0.22), _rng.randf_range(0.3, 0.5), pad_puff)
					(_layers["smoke"] as Layer).vel[s] = out * _rng.randf_range(0.8, 1.8) + _rand_dir() * 0.4
					(_layers["smoke"] as Layer).drag[s] = 5.0
		"head":
			_glow(at + out * 0.04, 0.08, 0.3, 0.12, head_flash)
			_sparks(at, out, 8, Color(1.0, 0.8, 0.45), 5.5)
			if near:
				_spray(at, out, back, 1.4)
		_:
			_glow(at, 0.03, 0.08, 0.06, Color(1.0, 0.45, 0.25, 0.9))
			if near:
				_spray(at, out, back, 1.0)


## How many pieces of plate a break throws (`_armor_break`).
var shard_count := 9


func _armor_break(at: Vector3, out: Vector3, paint: Color, floor_at: float) -> void:
	var far := _far(at)
	if far > IMPACT_RANGE:
		return
	# Broken on the body whose eyes these are: thrown wide, no flash in them.
	var own := far < 1.0
	if not own:
		_glow(at + out * 0.06, 0.16, 0.5, 0.12, Color(0.8, 0.94, 1.0, 2.2))
	_sparks(at, out, 14, plate_spark, 7.5)
	if far > SMOKE_RANGE:
		return
	if not own:
		for k in 3:
			var s := _smoke(at + out * 0.06, 0.08, _rng.randf_range(0.35, 0.5), _rng.randf_range(0.5, 0.8),
					Color(0.42, 0.42, 0.43, 0.5))
			(_layers["smoke"] as Layer).vel[s] = out * _rng.randf_range(0.8, 2.0) + _rand_dir() * 0.7
			(_layers["smoke"] as Layer).drag[s] = 3.5
	var layer := _shard_layer()
	for k in shard_count:
		var i := layer.take(_rng)
		layer.pos[i] = at + _rand_dir() * 0.06
		layer.vel[i] = (out + _rand_dir() * 0.9) * _rng.randf_range(1.6, 3.8) + Vector3.UP * _rng.randf_range(0.8, 2.4)
		layer.a[i] = (_rand_dir() + Vector3(0.01, 0.0, 0.0)).normalized()
		layer.b[i] = (_rand_dir() + Vector3(0.0, 0.0, 0.01)).normalized()
		layer.spin[i] = _rng.randf_range(8.0, 22.0)
		layer.life[i] = _rng.randf_range(1.2, 2.0)
		layer.floor_y[i] = floor_at + 0.012
		layer.mode[i] = 0
		# Its paint on most, the bare back of the plate on the rest.
		layer.col[i] = paint if _rng.randf() < 0.65 else Color(0.2, 0.2, 0.21)


## The layer of plate pieces: a jagged chip, one mesh for all.
func _shard_layer() -> Layer:
	if not _layers.has("body_shard"):
		var rim := [Vector3(-0.035, 0, -0.022), Vector3(0.008, 0, -0.034), Vector3(0.04, 0, -0.004),
				Vector3(0.012, 0, 0.03), Vector3(-0.026, 0, 0.018)]
		_layers["body_shard"] = Layer.new(self, Layer.Kind.BODY, _flake(rim, 0.0045), _bit_mat(0.6, 0.3), CAPS["shard"])
	return _layers["body_shard"]


## The layer of what a hit breaks off the world: a "chip" or a "splinter".
func _bit_layer(bit: String) -> Layer:
	var key := "body_" + bit
	if not _layers.has(key):
		var rim := [Vector3(-0.024, 0, -0.012), Vector3(0.004, 0, -0.026), Vector3(0.026, 0, 0.002), Vector3(-0.006, 0, 0.022)]
		var thick := 0.009
		if bit == "splinter":
			rim = [Vector3(-0.003, 0, 0.03), Vector3(-0.004, 0, -0.012), Vector3(0.001, 0, -0.04), Vector3(0.004, 0, 0.014)]
			thick = 0.0022
		_layers[key] = Layer.new(self, Layer.Kind.BODY, _flake(rim, thick), _bit_mat(0.95, 0.0), CAPS[bit])
	return _layers[key]


## A flat jagged piece with the outline `rim`, `thick` from its middle to
## each face, a little proud in the middle of one.
static func _flake(rim: Array, thick: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var up := Vector3(0, thick, 0)
	for k in rim.size():
		var a: Vector3 = rim[k]
		var b: Vector3 = rim[(k + 1) % rim.size()]
		for p: Vector3 in [up * 1.6, a + up, b + up, -up, b - up, a - up, a + up, a - up, b - up, a + up, b - up, b + up]:
			st.add_vertex(p)
	st.generate_normals()
	return st.commit()


static func _bit_mat(rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = rough
	mat.metallic = metal
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## A dark spray out of the wound toward the shooter and a fainter one out
## behind along the round, `size` times the usual.
func _spray(at: Vector3, out: Vector3, back: Vector3, size: float) -> void:
	var layer: Layer = _layers["smoke"]
	for k in 2:
		var s := _smoke(at + out * 0.03, 0.03 * size, _rng.randf_range(0.14, 0.2) * size, _rng.randf_range(0.28, 0.4),
				flesh_color)
		layer.vel[s] = out * _rng.randf_range(0.8, 1.6) + _rand_dir() * 0.5
		layer.drag[s] = 6.0
		layer.gravity[s] = 1.5
	var b := _smoke(at + back * 0.12, 0.04 * size, 0.3 * size, 0.45, Color(flesh_color.r, flesh_color.g, flesh_color.b, 0.45))
	layer.vel[b] = back * _rng.randf_range(2.0, 3.2)
	layer.drag[b] = 5.0
	layer.gravity[b] = 1.2


func _exhaust(kind: String, from: Vector3, to: Vector3, color: Color) -> void:
	var far := _far(to)
	if far > GLOW_RANGE:
		return
	var back := (from - to)
	var step := back.length()
	back = back / maxf(step, 0.001)
	if kind == "rocket":
		_glow(to + back * 0.32, 0.14, 0.05, 0.08, Color(color.r, color.g, color.b, 2.0))
		if far < SMOKE_RANGE * 2.0:
			for k in 2:
				var s := _smoke(to + back * (0.35 + step * 0.5 * k), 0.08, _rng.randf_range(0.4, 0.7),
						_rng.randf_range(0.9, 1.5), Color(0.58, 0.56, 0.54, 0.35))
				(_layers["smoke"] as Layer).vel[s] = _rand_dir() * 0.4
				(_layers["smoke"] as Layer).drag[s] = 1.5
				(_layers["smoke"] as Layer).gravity[s] = -0.15
	elif kind == "flak":
		# A tracer in its base, and a thin thread of smoke to follow it by.
		_glow(to + back * 0.06, 0.1, 0.05, 0.07, Color(color.r, color.g, color.b, 1.6))
		if far < SMOKE_RANGE * 2.0:
			var s := _smoke(to + back * 0.15, 0.05, 0.22, 0.6, Color(0.6, 0.59, 0.57, 0.22))
			(_layers["smoke"] as Layer).gravity[s] = -0.05
	else:
		_glow(to, 0.12, 0.04, 0.18, Color(color.r, color.g, color.b, 1.2))
		if _rng.randf() < 0.5:
			_sparks(to, _rand_dir(), 1, color.lerp(Color.WHITE, 0.3), 2.5)


func _blast(at: Vector3, radius: float, color: Color) -> void:
	var far := _far(at)
	if far > GLOW_RANGE:
		return
	var life := blast_time * sqrt(maxf(radius, 0.1))
	# A hard white flash, gone as the fire opens.
	_glow(at, radius * 0.5, radius * 1.3, 0.12, Color(color.r, color.g, color.b, 2.0).lerp(Color(1, 1, 1, 2.0), 0.4))
	_light(at + Vector3.UP * radius * 0.5, color, 9.0, life * 0.35, true)
	var fire: Layer = _layers["blast"]
	var i := fire.take(_rng)
	fire.s0[i] = radius * blast_wide
	# The charge sits a little under the middle of the picture.
	fire.pos[i] = at + Vector3.UP * fire.s0[i] * 0.2
	fire.life[i] = life
	fire.col[i] = Color(color.r, color.g, color.b, 1.0)
	if far > IMPACT_RANGE:
		return
	var under := _under(at, radius)
	if not under.is_empty():
		# Where on the card the ground lies, so the fire thins out into it.
		fire.shape[i] = 0.5 + (fire.pos[i].y - (under.position as Vector3).y) / (2.0 * fire.s0[i])
	_sparks(at, Vector3.UP * 0.6, 22, color.lerp(Color.WHITE, 0.3), 5.0 + radius * 1.6)
	var layer: Layer = _layers["billow"]
	for k in billows:
		# Smoke rolling out and up, left hanging once the fireball has gone.
		var way := _rand_dir()
		way.y = absf(way.y) * 0.7
		var s := layer.take(_rng)
		layer.pos[s] = at + way * radius * 0.35
		layer.vel[s] = way * radius * 0.7 + Vector3.UP * 0.9
		layer.drag[s] = 1.8
		layer.gravity[s] = -0.35
		layer.s0[s] = radius * 0.2
		layer.s1[s] = radius * _rng.randf_range(0.45, 0.7)
		layer.life[s] = life * _rng.randf_range(1.1, 1.7)
		layer.col[s] = soot
		layer.spin[s] = _rng.randf_range(-0.15, 0.15)
	if not under.is_empty():
		_blast_ground(under, radius, life)


func _flak(at: Vector3, radius: float, dir: Vector3, color: Color) -> void:
	var far := _far(at)
	if far > GLOW_RANGE:
		return
	_glow(at, radius * 0.55, radius * 0.9, 0.1, Color(color.r, color.g, color.b, 2.0).lerp(Color(1, 1, 1, 2.0), 0.5))
	_light(at, color, 7.0, 0.14, true)
	var fire: Layer = _layers["blast"]
	var i := fire.take(_rng)
	fire.s0[i] = radius * 0.5 * blast_wide
	fire.pos[i] = at + Vector3.UP * fire.s0[i] * 0.2
	fire.life[i] = 0.55
	fire.col[i] = Color(color.r, color.g, color.b, 1.0)
	# The puff: seen from across the map, so everyone knows a flyer is shot at.
	var layer: Layer = _layers["billow"]
	for k in flak_puffs:
		var way := _rand_dir()
		var s := layer.take(_rng)
		layer.pos[s] = at + way * radius * 0.16
		layer.vel[s] = way * radius * 0.7 + dir * radius * 0.35
		layer.drag[s] = 3.2
		layer.gravity[s] = -0.1
		layer.s0[s] = radius * 0.14
		layer.s1[s] = radius * _rng.randf_range(0.3, 0.45)
		layer.life[s] = _rng.randf_range(1.3, 2.0)
		layer.col[s] = soot
		layer.spin[s] = _rng.randf_range(-0.2, 0.2)
	if far > IMPACT_RANGE:
		return
	_sparks(at, dir * 0.9, 16, color.lerp(Color.WHITE, 0.45), radius * 7.0)
	_sparks(at, Vector3.ZERO, 10, color.lerp(Color.WHITE, 0.3), radius * 5.0)
	var under := _under(at, radius)
	if not under.is_empty():
		_blast_ground(under, radius * 0.55, 0.6)


## The ground close under a blast at `at`, as a ray query gives it, or empty.
func _under(at: Vector3, radius: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, at + Vector3.DOWN * radius * 0.5, Actor.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query)


## The ground `under` a blast torn up: earth thrown in spikes, dust rolling
## out along it, clods, and a scorch.
func _blast_ground(under: Dictionary, radius: float, life: float) -> void:
	var foot: Vector3 = under.position
	var out: Vector3 = under.normal
	var ground := StruckGround.of(under.collider, Worlds.current, foot)
	var tint := (ground[1] as Color).srgb_to_linear()
	var loose := str(ground[0]) in LOOSE
	if loose:
		var earth: Layer = _layers["earth"]
		var e := earth.take(_rng)
		earth.s0[e] = radius * earth_high * 0.5 * _rng.randf_range(0.9, 1.15)
		earth.pos[e] = foot + Vector3.UP * earth.s0[e] * 0.95
		earth.life[e] = life * 0.6
		earth.col[e] = Color(tint.r * 0.35, tint.g * 0.35, tint.b * 0.35, 1.0)
	var layer: Layer = _layers["skirt"]
	var rolls := 11
	var from := _rng.randf() * TAU
	for k in rolls:
		var turn := from + TAU * (k + _rng.randf_range(-0.3, 0.3)) / rolls
		var way := Vector3(cos(turn), 0.0, sin(turn)).slide(out).normalized()
		var s := layer.take(_rng)
		layer.pos[s] = foot + way * radius * 0.25 + out * radius * 0.08
		layer.vel[s] = way * radius * _rng.randf_range(1.2, 2.5) + out * 0.3
		layer.drag[s] = 2.4
		layer.gravity[s] = -0.12
		layer.s0[s] = radius * 0.12
		layer.s1[s] = radius * _rng.randf_range(0.28, 0.55)
		layer.life[s] = life * _rng.randf_range(0.7, 1.1)
		layer.col[s] = Color(tint.r * 0.6, tint.g * 0.6, tint.b * 0.6, 0.75 if loose else 0.6)
		layer.spin[s] = _rng.randf_range(-0.4, 0.4)
	if _far(foot) < SMOKE_RANGE:
		_bits(HITS[ground[0]], foot, out, out, ground[1], 2.6)
	if under.collider is StaticBody3D and not under.collider is AnimatableBody3D:
		_holes.add(foot, out, radius * scorch, "burn", tint, _rng)


# ------------------------------------------------------------------ pieces

func _glow(at: Vector3, from_size: float, to_size: float, life: float, color: Color) -> int:
	var layer: Layer = _layers["glow"]
	var i := layer.take(_rng)
	layer.pos[i] = at
	layer.s0[i] = from_size
	layer.s1[i] = to_size
	layer.life[i] = life
	layer.col[i] = color
	return i


func _smoke(at: Vector3, from_size: float, to_size: float, life: float, color: Color) -> int:
	var layer: Layer = _layers["smoke"]
	var i := layer.take(_rng)
	layer.pos[i] = at
	layer.s0[i] = from_size
	layer.s1[i] = to_size
	layer.life[i] = life
	layer.col[i] = color
	layer.spin[i] = _rng.randf_range(-0.6, 0.6)
	return i


func _sparks(at: Vector3, out: Vector3, count: int, color: Color, speed: float) -> void:
	var layer: Layer = _layers["streak"]
	for k in count:
		var i := layer.take(_rng)
		layer.mode[i] = 0
		layer.pos[i] = at
		layer.vel[i] = (out + _rand_dir() * 0.8).normalized() * speed * _rng.randf_range(0.5, 1.2)
		layer.gravity[i] = 9.8
		layer.drag[i] = 1.5
		layer.s0[i] = 0.012
		layer.s1[i] = 0.004
		layer.life[i] = _rng.randf_range(0.2, 0.45)
		layer.shape[i] = 0.8
		layer.col[i] = Color(color.r, color.g, color.b, 2.0)


func _light(at: Vector3, color: Color, energy: float, life: float, own: bool) -> void:
	# The free light, else the one nearest its end; the camera holder's own
	# flash always takes one, anyone else's only a free or fading one.
	var pick := -1
	var best := -1.0
	for i in LIGHTS:
		if not _lights[i].visible:
			pick = i
			break
		var left := _light_age[i] / maxf(_light_life[i], 0.001)
		if left > best:
			best = left
			pick = i
	if pick < 0 or (not own and _lights[pick].visible and best < 0.5):
		return
	var light := _lights[pick]
	light.global_position = at
	light.light_color = color
	light.omni_range = 4.0 + energy
	light.light_energy = energy
	light.visible = true
	_light_age[pick] = 0.0
	_light_life[pick] = maxf(life, 0.05)
	_light_energy[pick] = energy


func _rand_dir() -> Vector3:
	return Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).limit_length(1.0)
