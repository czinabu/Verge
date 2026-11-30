extends RefCounted
## The way through a portal (`PortalVeil`, `Main._plunge`, `Main._emerge`):
## Caleb's "there needs to be an immersive transition in and out of a
## portal". The way in opens the lane in the portal and brings it up to fill
## the view; the way out opens the world through the lane ahead of you. It
## is placed against whichever camera draws, so first and third person play
## it alike. Headless (no art) a trip goes at once. The test runner finds
## this file by itself.

const PortalVeil := preload("res://core/visual/portal_veil.gd")


static func run(t: Node) -> void:
	print("Portal passage")
	var camera := Camera3D.new()
	camera.fov = 75.0
	t.add_child(camera)
	camera.make_current()
	camera.global_position = Vector3(0, 1.6, 0)
	var lane := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGB8))

	# The way in: it opens at the portal, then comes up to fill the view.
	var portal := Vector3(0, 1.6, -4.0)
	var veil: Node3D = PortalVeil.new()
	veil.size = 1.4
	veil.setup(PortalVeil.IN, portal, lane, Color(1, 0.6, 0.3), 0.3)
	var ended := [0]
	veil.finished.connect(func() -> void: ended[0] += 1)
	t.add_child(veil)
	await t.frames(2)
	var sheet: MeshInstance3D = veil.get_node("Sheet")
	var mat := sheet.material_override as ShaderMaterial
	var first_spot := sheet.global_position
	var first_radius := float(mat.get_shader_parameter("radius"))
	t.check(first_spot.distance_to(portal) < 2.0 and int(mat.get_shader_parameter("mode")) == PortalVeil.IN,
			"stepping in, the lane opens where the portal is (%.1f m from it)" % first_spot.distance_to(portal))
	var to_camera := (camera.global_position - sheet.global_position).normalized()
	t.check(sheet.global_basis.z.normalized().dot(to_camera) > 0.99, "square on to the camera, so it is round on the screen")
	var waited := 0
	while ended[0] == 0 and waited < 120:
		await t.frames(1)
		waited += 1
	t.check(ended[0] == 1, "it plays out in its time and says so (%d frames)" % waited)
	var last_spot := sheet.global_position
	var hole := float(mat.get_shader_parameter("radius")) * sheet.global_basis.x.length()
	var angle := rad_to_deg(atan(hole / camera.global_position.distance_to(last_spot)))
	t.check(camera.global_position.distance_to(last_spot) < 0.3 and angle > 70.0,
			"and has come up to the view and fills it (%.0f degrees each way)" % angle)
	t.check(float(mat.get_shader_parameter("flare")) > 0.85,
			"flaring as the view between places does when it takes over (%.2f)" % float(mat.get_shader_parameter("flare")))
	t.check(first_radius < float(mat.get_shader_parameter("radius")), "the hole grows as it comes")
	await t.frames(3)
	t.check(ended[0] == 1, "and says so once")
	veil.queue_free()

	# It follows the camera that draws: turned away, it is still in front.
	var follow: Node3D = PortalVeil.new()
	follow.setup(PortalVeil.IN, portal, lane, Color.WHITE, 0.3)
	t.add_child(follow)
	camera.rotation.y = PI * 0.5
	await t.frames(40)
	var ahead := -camera.global_basis.z
	var spot: Vector3 = follow.get_node("Sheet").global_position - camera.global_position
	t.check(spot.normalized().dot(ahead) > 0.95, "a camera that turns (a third-person view swinging round) still ends looking into it")
	follow.queue_free()
	camera.rotation.y = 0.0

	# The way out: the lane fills the view, the world opens through it.
	var exit_at := camera.global_position + Vector3(0, 0, -4.0)
	var out: Node3D = PortalVeil.new()
	out.setup(PortalVeil.OUT, exit_at, lane, Color(0.5, 0.8, 1.0), 0.3)
	t.add_child(out)
	await t.frames(1)
	var out_mat := (out.get_node("Sheet") as MeshInstance3D).material_override as ShaderMaterial
	t.check(int(out_mat.get_shader_parameter("mode")) == PortalVeil.OUT and float(out_mat.get_shader_parameter("radius")) < 0.05
			and float(out_mat.get_shader_parameter("flare")) > 0.8,
			"arriving, the lane fills the view, flared as the trip lands, the world a pinhole ahead")
	await t.frames(40)
	t.check(float(out_mat.get_shader_parameter("radius")) > 0.15 and float(out_mat.get_shader_parameter("flare")) < 0.05
			and out.is_done(), "then the world opens through it until you are through")
	out.queue_free()
	camera.queue_free()

	# Headless there is no art: the passage never holds a trip up.
	t.check(Look.portal_veil(t, PortalVeil.IN, portal, 1.4, lane, Color.WHITE, 0.3) == null or Look.enabled,
			"with no art, no way in is played and the trip goes at once")
	await t.frames(2)
	await _through(t, lane)


## Walking through a portal's surface (`PortalVeil.THROUGH`, Caleb: "it
## doesnt feel like im actually walking through the portal"): the surface
## turns into the lane and the camera is carried through it, square on, the
## hand-over coming as the camera reaches it.
static func _through(t: Node, lane: Texture2D) -> void:
	var camera := Camera3D.new()
	camera.fov = 75.0
	t.add_child(camera)
	camera.make_current()
	# Standing off to one side of the door, looking past it.
	camera.global_transform = Transform3D(Basis.from_euler(Vector3(0, 0.6, 0)), Vector3(1.0, 1.6, 2.5))
	var door := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.6)
	door.mesh = quad
	door.set_meta("oval", true)
	t.add_child(door)
	door.global_position = Vector3(0, 1.3, 0)
	# Your body, standing between the camera and the door (third person):
	# an actor stays where it is, its look ("Skin") is what flies.
	var body := Node3D.new()
	var skin := MeshInstance3D.new()
	skin.name = "Skin"
	skin.mesh = BoxMesh.new()
	body.add_child(skin)
	t.add_child(body)
	body.global_position = Vector3(0.6, 0.0, 1.5)
	var veil: Node3D = PortalVeil.new()
	veil.setup_through(door.global_transform, quad.size, true, lane, Color(1, 0.6, 0.3), 0.4)
	veil.carry_body = body
	var ended := [0]
	var at_end := [Transform3D.IDENTITY]
	veil.finished.connect(func() -> void:
		ended[0] += 1
		at_end[0] = camera.global_transform)
	t.add_child(veil)
	await t.frames(2)
	var sheet: MeshInstance3D = veil.get_node("Sheet")
	var mat := sheet.material_override as ShaderMaterial
	t.check(sheet.global_position.distance_to(Vector3(0, 1.3, 0.02)) < 0.01 and bool(mat.get_shader_parameter("oval")),
			"walking through, the portal's own surface is laid over it on your side")
	var waited := 0
	var mix_half := -1.0
	while ended[0] == 0 and waited < 120:
		# The game places the view each frame; the way through takes it over.
		camera.global_transform = Transform3D(Basis.from_euler(Vector3(0, 0.6, 0)), Vector3(1.0, 1.6, 2.5))
		await t.frames(1)
		waited += 1
		if waited == 8:
			mix_half = float(mat.get_shader_parameter("lane_mix"))
	t.check(ended[0] == 1, "it plays out and says so (%d frames)" % waited)
	t.check(mix_half > 0.1, "the surface turns into the lane as you go (%.2f a few frames in)" % mix_half)
	var view: Transform3D = at_end[0]
	t.check(view.origin.z > 0.0 and view.origin.z < 0.2 and Vector2(view.origin.x, view.origin.y - 1.3).length() < 1.0,
			"the camera follows on up to the surface, inside it, still on your side (%.2f m off it)" % view.origin.z)
	var heading := Basis.from_euler(Vector3(0, 0.6, 0)) * Vector3.FORWARD
	t.check((-view.basis.z).dot(heading) > 0.9,
			"never swung round square on: it looks much as you were looking (Caleb: \"rather than just getting dragged aside\")")
	t.check(float(mat.get_shader_parameter("lane_mix")) >= 1.0, "where the surface is all lane, as the view between places is")
	t.check(skin.global_position.z < -0.3 and body.global_position.is_equal_approx(Vector3(0.6, 0.0, 1.5)),
			"your body has flown on through ahead of the camera (its look %.1f m beyond), the actor itself left where it stood" % -skin.global_position.z)
	await t.frames(3)
	t.check(ended[0] == 1, "and says so once")
	veil.queue_free()
	body.queue_free()
	door.queue_free()
	camera.queue_free()
