class_name StruckGround
extends RefCounted
## What a round that hits the world strikes: its kind (`KINDS`) and the
## colour it breaks up in. One answer for what a hit looks like
## (`ShotFx.impact`) and what it sounds like (`Sfx.impact_voice`), so the two
## always agree. View only (docs/systems/guns-and-feel.md "Ground hits").
##
## Found from what was struck, in this order:
##   - a "struck" meta on the body, naming one of `KINDS` (a map sets it on
##     collision whose look is drawn elsewhere), or a "footstep" meta;
##   - a vehicle, a prop that is one (`SolidProp`): metal;
##   - open ground (`Terrain`): what the world says it is there
##     (`WorldDef.footstep_ground`), in its own dust (`WorldDef.ground_dust`);
##   - anything built: the surface its own mesh is drawn in at that spot
##     (`Look.surface` names it on the material, `SURFACE_META`);
##   - else hard stone, in the world's own dust where its ground is stone.

const KINDS := ["hard", "dirt", "snow", "soft", "wood", "metal", "ice"]
const META := "struck"
## The meta `Look.surface` leaves on each material: the surface's name.
const SURFACE_META := "surface_kind"
## Where a body's own surfaces are kept once looked up (`_surfaces`).
const CACHE_META := "struck_surfaces"

## What each kind breaks up in when nothing says otherwise.
const DUST := {"hard": Color(0.62, 0.59, 0.54), "dirt": Color(0.4, 0.33, 0.26), "snow": Color(0.92, 0.95, 1.0),
		"soft": Color(0.72, 0.56, 0.38), "wood": Color(0.66, 0.47, 0.29), "metal": Color(0.4, 0.4, 0.41),
		"ice": Color(0.8, 0.9, 0.97)}
## Each of `Look.SURFACES`: its kind and the colour of its dust.
const SURFACES := {
	"concrete": ["hard", Color(0.64, 0.61, 0.55)],
	"concrete_weathered": ["hard", Color(0.62, 0.6, 0.55)],
	"asphalt": ["hard", Color(0.4, 0.4, 0.39)],
	"road": ["hard", Color(0.42, 0.41, 0.4)],
	"brick": ["hard", Color(0.62, 0.58, 0.54)],
	"brick_old": ["hard", Color(0.62, 0.42, 0.32)],
	"rock": ["hard", Color(0.48, 0.45, 0.43)],
	"metal": ["metal", Color(0.4, 0.4, 0.41)],
	"panels": ["metal", Color(0.4, 0.4, 0.41)],
	"cladding": ["metal", Color(0.4, 0.4, 0.41)],
	"steel_rust": ["metal", Color(0.45, 0.27, 0.17)],
	"ground": ["dirt", Color(0.45, 0.4, 0.27)],
	"ash": ["dirt", Color(0.36, 0.32, 0.28)],
	"ash_ripple": ["dirt", Color(0.4, 0.36, 0.32)],
	"ice": ["ice", Color(0.8, 0.9, 0.97)],
	"wood": ["wood", Color(0.66, 0.47, 0.29)],
	"leather": ["soft", Color(0.3, 0.22, 0.17)],
}
## A body with more meshes than this is not searched for the one struck.
const MOST_MESHES := 64
## How far off a mesh's box a hit may lie and still be on it, in metres.
const NEAR := 0.12


## What a round struck at `at` on `collider`: [kind, dust colour].
static func of(collider: Object, world: WorldDef, at: Vector3) -> Array:
	if not is_instance_valid(collider) or not collider is Node:
		return _plain("hard")
	var node := collider as Node
	if node.has_meta(META):
		return _plain(str(node.get_meta(META)))
	if node.has_meta("footstep"):
		return _plain(str(node.get_meta("footstep")))
	if node.is_in_group("vehicles"):
		return _plain("metal")
	if node.has_meta(SolidProp.META):
		return _plain("soft" if str(node.get_meta(SolidProp.META)) in SolidProp.CLOTH else "metal")
	if node is Terrain:
		if world == null:
			return _plain("dirt")
		if world.footstep_ground(at) == "snow":
			return ["snow", world.ground_dust()]
		# Ground too slick to be anything else is ice (`WorldDef.surface_grip`).
		if world.surface_grip(at) < 0.5:
			return _plain("ice")
		return [_known(world.footstep_ground(at)), world.ground_dust()]
	if node is Node3D:
		var name := _surface_at(node as Node3D, at)
		if name != "":
			var found: Array = SURFACES.get(name, [])
			return found if not found.is_empty() else _plain(name)
	# Rock a map draws its own way: the stone of a world whose ground is stone.
	if world != null and world.planet_type() != null and world.footstep_ground(at) == "hard" \
			and world.surface_grip(at) >= 0.5:
		return ["hard", world.ground_dust()]
	return _plain("hard")


static func _known(kind: String) -> String:
	return kind if kind in KINDS else "hard"


static func _plain(kind: String) -> Array:
	kind = _known(kind)
	return [kind, DUST[kind]]


## The surface drawn where `body` was struck, or "" when it draws none that
## says. The one whose box holds the spot most closely wins, so a trim on a
## wall counts before the wall.
static func _surface_at(body: Node3D, at: Vector3) -> String:
	var surfaces: Array = body.get_meta(CACHE_META) if body.has_meta(CACHE_META) else _surfaces(body)
	if surfaces.size() == 1:
		return surfaces[0][1]
	var here := body.global_transform.affine_inverse() * at
	var best := ""
	var least := INF
	for entry: Array in surfaces:
		var box: AABB = entry[0]
		if box.has_point(here) and box.get_volume() < least:
			least = box.get_volume()
			best = entry[1]
	return best


## Every mesh hung on `body` that says what it is made of, as [its box in the
## body's space, its surface], looked up once and kept on the body.
static func _surfaces(body: Node3D) -> Array:
	var out := []
	for child in body.get_children():
		var shown := child as MeshInstance3D
		if shown == null or shown.mesh == null:
			continue
		if out.size() >= MOST_MESHES:
			break
		var name := _surface_of(shown)
		if name != "":
			out.append([(shown.transform * shown.mesh.get_aabb()).grow(NEAR), name])
	body.set_meta(CACHE_META, out)
	return out


static func _surface_of(shown: MeshInstance3D) -> String:
	var mat := shown.material_override
	if mat == null and shown.mesh.get_surface_count() > 0:
		mat = shown.get_active_material(0)
	if mat == null:
		return ""
	if mat.has_meta(SURFACE_META):
		return str(mat.get_meta(SURFACE_META))
	# A plain painted metal.
	if mat is StandardMaterial3D and (mat as StandardMaterial3D).metallic >= 0.5:
		return "metal"
	return ""
