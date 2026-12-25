extends RefCounted
## The Concourse's light (Caleb's lighting pass, 23 Dec 2026): warm pools
## under bronze lamps and skybridges against a dimmer, cooler dusk, each
## gate's own colour spilling out over the stone. The lamps set in the ways
## and the glow either side of the lines of light are the floor's own drawing
## (`concourse_stone.gdshader`), the canyon's rose haze the sky's. View only, called from the map's dressing
## where `Look` is on.
## Cheap by design, since a crowded Concourse has no frame time to spare:
## every glow is one draw (`Look.halos`), every beam another (`beams_mesh`),
## no light casts a shadow, and each fades out far from the camera.

const BEAM_SHADER := preload("res://assets/shaders/haze_beam.gdshader")

const LAMP := Color(1.0, 0.74, 0.42)
const SPIRE := Color(0.5, 0.9, 1.0)
## The downlights under a skybridge, either side of the way beneath it (m
## from its middle).
const DOWN_AT := 5.0
const DOWN_LAMPS := [-DOWN_AT, DOWN_AT]
## A gate's light on the floor: this far in front of the arch, this high.
const SPILL_AT := Vector3(0, 3.6, 4.6)
## Lights fade out past this far from the camera (m).
const LIGHT_FADE := 130.0

## Each glow: [where, size (m), colour (alpha its strength), flicker 0 to 1].
var glows: Array[Array] = []
## Each beam: [the lamp, its length straight down, its foot's radius].
var beams: Array[Array] = []


## A lamp people stand by: a soft pool on the stone, never a white glare off
## it, and the glow round its glass.
func street_lamp(art: Node3D, at: Vector3) -> void:
	var pool := _omni(art, at, LAMP, 15.0, 19.0)
	pool.light_specular = 0.3
	glows.append([at + Vector3(0, 0.15, 0), 4.2, Color(LAMP, 0.55), 0.0])


## The light up a near tower's stone foot.
func tower_foot(art: Node3D, at: Vector3) -> void:
	_omni(art, at, LAMP, 7.0, 19.0).light_specular = 0.25


## A gate's own colour out over the floor in front of it, and in the air.
func gate(art: Node3D, at: Vector3, color: Color) -> void:
	_omni(art, at + SPILL_AT, color, 16.0, 21.0).light_specular = 0.6
	glows.append([at + Vector3(0, 5.5, 1.5), 17.0, Color(color, 0.22), 0.0])


## The lamps under a skybridge, `at` its girder's underside over the way and
## `turn` its own (local Z along it), lighting the floor below it.
func bridge(art: Node3D, at: Vector3, turn: Basis) -> void:
	for along: float in DOWN_LAMPS:
		var lamp := at + turn * Vector3(0, -0.1, along)
		beams.append([lamp, at.y - 0.3, 3.4])
		glows.append([lamp, 3.0, Color(LAMP, 0.6), 0.0])
	# One light does for the pair.
	var light := SpotLight3D.new()
	light.light_color = LAMP
	light.light_energy = 22.0
	light.light_specular = 0.3
	light.spot_range = 24.0
	light.spot_angle = 50.0
	light.spot_attenuation = 1.0
	light.transform = Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD), at)
	_fade(light)
	art.add_child(light)


## The spire's light on the arrival well.
func spire_foot(art: Node3D) -> void:
	_omni(art, Vector3(0, 7.5, 0), SPIRE, 13.0, 24.0)
	glows.append([Vector3(0, 6.0, 0), 34.0, Color(SPIRE, 0.16), 0.0])


## A small warm glow in a tree's crown, from the lights hung in it.
func tree(at: Vector3) -> void:
	glows.append([at + Vector3(0, 4.0, 0), 7.5, Color(LAMP, 0.2), 0.0])


## Hangs everything gathered: the glows one draw, the beams another.
func hang(art: Node3D) -> void:
	# A storm in the last world may have hidden the glows, which all worlds share.
	Look.show_lamp_glow(1.0)
	var halos := Look.halos(glows)
	if halos != null:
		halos.name = "LampGlow"
		art.add_child(halos)
	var shafts := beams_mesh()
	if shafts != null:
		var node := MeshInstance3D.new()
		node.name = "LampBeams"
		node.mesh = shafts
		var mat := ShaderMaterial.new()
		mat.shader = BEAM_SHADER
		mat.set_shader_parameter("tint", LAMP)
		mat.set_shader_parameter("strength", 0.07)
		mat.set_shader_parameter("top_fade", 0.03)
		mat.set_shader_parameter("foot", 0.0)
		mat.set_shader_parameter("near_fade", 9.0)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta("walk_through", "light in the air")
		art.add_child(node)


## All the beams as one mesh of open cones, each cone's top at its lamp.
func beams_mesh() -> ArrayMesh:
	if beams.is_empty():
		return null
	var cones := []
	for beam: Array in beams:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.16
		cone.bottom_radius = beam[2]
		cone.height = beam[1]
		cone.radial_segments = 20
		cone.rings = 1
		cone.cap_top = false
		cone.cap_bottom = false
		cones.append([MeshArrays.of(cone, 0), Transform3D(Basis.IDENTITY, (beam[0] as Vector3) + Vector3.DOWN * float(beam[1]) * 0.5)])
	return MeshArrays.mesh_of(MeshArrays.joined(cones))


static func _omni(art: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var light := Look.lamp(color, energy, reach)
	light.position = at
	_fade(light)
	art.add_child(light)
	return light


static func _fade(light: Light3D) -> void:
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = LIGHT_FADE
	light.distance_fade_length = 40.0
