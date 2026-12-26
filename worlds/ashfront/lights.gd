extends RefCounted
## The light along Ashfront's way in (Caleb's lighting pass, 22 Dec 2026):
## from each gate's yard, out through the gate, to the Works' street and the
## Forge at the end of it. Work floodlights on the gate beams, the glow every
## lamp hangs in the smoke, the beams under the Works' lamps, a wreck still
## smouldering by each gate's trail and the furnace glow the Forge stands
## against. View only, called from the map's dressing where `Look` is on.
## Cheap by design: every glow is one draw (`Look.halos`), every beam
## another (`beams`), and no light here casts a shadow.

const BURIED := preload("res://worlds/ashfront/buried.gd")

## Sodium work light: warm against the shade's cool and the gate's green.
const SODIUM := Color(1.0, 0.66, 0.34)
const GREEN := Color(0.25, 1.0, 0.5)
const FIRE := Color(1.0, 0.4, 0.12)
## A gate's floodlights: how far along the beam from its middle, how far down
## they lean from level, their reach (m) and strength.
const FLOOD_AT := 2.9
const FLOOD_LEAN := 0.95
const FLOOD_REACH := 24.0
const FLOOD_ENERGY := 9.0
const FLOOD_ANGLE := 38.0
## Lights fade out past this far from the camera (m).
const LIGHT_FADE := 90.0
## A wreck smoulders this near a gate at least and at most (m).
const SMOULDER_NEAR := Vector2(24.0, 95.0)

## Each glow: [where, size (m), colour (alpha its strength), flicker 0 to 1].
var glows: Array[Array] = []
## Each beam: [the lamp's transform (-Z the way it shines), length, foot radius].
var beams: Array[Array] = []
## Every gate's lamp housings, one mesh of two surfaces.
var _housings := KitMesh.new()


## A flood lamp's housing and light either side of the gate's middle, facing
## the field and the yard, hung from the beam whose middle is `mid`.
func gate(art: Node3D, mid: Vector3, turn: Basis) -> void:
	for face: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			var at := mid + turn * Vector3(side * FLOOD_AT, -0.12, face * 0.5)
			# Out along the way through the gate, down at the road.
			var aim := turn * Vector3(side * 0.12, -sin(FLOOD_LEAN), face * cos(FLOOD_LEAN))
			var frame := Transform3D(Basis.looking_at(aim, Vector3.UP), at)
			_housings.add_box("iron", Vector3(0.46, 0.34, 0.2), frame)
			_housings.add_box("lamp", Vector3(0.36, 0.24, 0.02), frame * Transform3D(Basis(), Vector3(0, 0, -0.11)))
			beams.append([frame, 8.5, 2.6])
			glows.append([at + aim * 0.2, 2.6, Color(SODIUM, 1.0), 0.0])
		# One light a face does for its pair.
		var light := SpotLight3D.new()
		light.light_color = SODIUM
		light.light_energy = FLOOD_ENERGY
		light.spot_range = FLOOD_REACH
		light.spot_angle = FLOOD_ANGLE + 14.0
		light.spot_attenuation = 1.1
		light.light_volumetric_fog_energy = 2.0
		_fade(light)
		light.transform = Transform3D(Basis.looking_at(turn * Vector3(0, -sin(FLOOD_LEAN), face * cos(FLOOD_LEAN)), Vector3.UP),
				mid + turn * Vector3(0, 0, face * 0.7))
		art.add_child(light)


## The green lamp on a gate post at `at`.
func post_lamp(at: Vector3) -> void:
	glows.append([at, 4.0, Color(GREEN, 0.5), 0.0])


## A small green lamp on a yard wall.
func wall_lamp(at: Vector3) -> void:
	glows.append([at, 1.9, Color(GREEN, 0.45), 0.0])


## A work lamp over the Works' street, its light falling straight down.
func street_lamp(at: Vector3, drop: float) -> void:
	beams.append([Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD), at), drop, 2.4])
	glows.append([at, 2.6, Color(SODIUM, 0.8), 0.0])


## The wrecks that smoulder, as indexes in `wrecks` (the map's `_wrecks`):
## for each of `gates` the nearest that is not already burning, near enough
## to light the way out.
static func smoulders(gates: PackedVector2Array, wrecks: Array) -> Array[int]:
	var found: Array[int] = []
	for gate in gates:
		var best := -1
		var nearest := SMOULDER_NEAR.y
		for i in wrecks.size():
			var spot: Vector3 = wrecks[i]["at"]
			var away := gate.distance_to(Vector2(spot.x, spot.z))
			if not wrecks[i]["burning"] and away > SMOULDER_NEAR.x and away < nearest:
				best = i
				nearest = away
		if best >= 0 and not found.has(best):
			found.append(best)
	return found


## A wreck burnt out but still hot inside.
func smoulder(art: Node3D, at: Vector3) -> void:
	glows.append([at + Vector3(0, 0.6, 0), 3.4, Color(FIRE, 0.55), 0.5])
	var light := Look.lamp(FIRE, 2.4, 9.0)
	light.light_volumetric_fog_energy = 0.8
	# No glitter on the churned ground in front of it.
	light.light_specular = 0.15
	_fade(light)
	light.position = at + Vector3(0, 1.0, 0)
	art.add_child(light)


## The furnace light in the smoke round the Forge, that it stands dark
## against from anywhere on the field: wide and low behind its foot, and
## another up at its shoulders.
func forge(base: Vector3) -> void:
	glows.append([base + Vector3(0, 12.0, 0), 130.0, Color(FIRE, 0.8), 0.12])
	glows.append([base + Vector3(0, 40.0, 0), 80.0, Color(FIRE, 0.45), 0.12])


## Hangs everything gathered: the glows and the beams one draw each, the
## housings (in `iron`) two.
func hang(art: Node3D, iron: Material) -> void:
	var housings := _housings.node("GateLamps", {"iron": iron, "lamp": Look.trim("work_lamp")})
	if housings != null:
		housings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art.add_child(housings)
	var halos := Look.halos(glows)
	if halos != null:
		art.add_child(halos)
	var shafts := beams_mesh()
	if shafts != null:
		var node := MeshInstance3D.new()
		node.name = "LampBeams"
		node.mesh = shafts
		node.material_override = Look.trim("lamp_beam")
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta("walk_through", "light in the smoke")
		art.add_child(node)


## All the beams as one mesh of open cones, each cone's top at its lamp.
func beams_mesh() -> ArrayMesh:
	if beams.is_empty():
		return null
	var cones := []
	for beam: Array in beams:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.14
		cone.bottom_radius = beam[2]
		cone.height = beam[1]
		cone.radial_segments = 20
		cone.rings = 1
		cone.cap_top = false
		cone.cap_bottom = false
		# The cone's top (its +Y) goes to the lamp, its foot out along -Z.
		var lie := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -float(beam[1]) * 0.5))
		cones.append([MeshArrays.of(cone, 0), (beam[0] as Transform3D) * lie])
	return MeshArrays.mesh_of(MeshArrays.joined(cones))


static func _fade(light: Light3D) -> void:
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = LIGHT_FADE
	light.distance_fade_length = 30.0
