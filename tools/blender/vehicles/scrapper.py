"""Verge's Scrapper Enduro: the post-apoc dirt/enduro bike modelled in Blender.

Built cleanly from scratch to match the exact geometry and node contract of
`VehicleModel._enduro()` in `core/vehicle/vehicle_model.gd`:
  - Blender +X = right, +Y = forward (-Z in Godot), +Z = up (+Y in Godot)
  - Wheelbase 1.50 m: rear axle at (0, -0.75, 0.359), front at (0, +0.75, 0.359)
  - Wheel radius 0.359 m (`ENDURO_WHEEL`), mesh vertices local to axle origin
  - Steering head at (0, +0.43, 1.06) (`ENDURO_HEAD`), rake to front axle
  - Handlebar grips at (+/-0.30, +0.28, 1.36) (`ENDURO_GRIPS`)
  - Fork parts named `Fork`, `ForkFender`, `ForkBars`, `ForkLamp` -> `Steer` pivot
  - Wheels named `Wheel_Front`, `Wheel_Back` -> `Spin` inside `WheelFront`/`WheelBack`

Usage:
  blender --background --python tools/blender/vehicles/scrapper.py -- --out <dir>
  blender --background --python tools/blender/vehicles/scrapper.py -- --export assets/vehicles/verge --out <dir>
  (or tools/blender/run.sh tools/blender/vehicles/scrapper.py -- --export ... without a Blender install)
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bikekit
from bikekit import PI, TAU, PartBuilder, _pbr_mat, _solid_mat

WHEEL_R = 0.359
FRONT_AXLE = Vector((0.0, 0.75, WHEEL_R))
REAR_AXLE = Vector((0.0, -0.75, WHEEL_R))
STEER_HEAD = Vector((0.0, 0.43, 1.06))
GRIP_POS = Vector((0.30, 0.28, 1.36))
PEG_POS = Vector((0.21, -0.04, 0.43))
SWING_PIVOT = Vector((0.0, -0.10, 0.44))


def get_materials() -> dict[str, bpy.types.Material]:
	return {
		"paint": _pbr_mat("ScrapperPaint", os.path.join("gear", "rustpaint"),
				tint=(0.72, 0.40, 0.18), uv_scale=2.2),
		"paint_olive": _pbr_mat("ScrapperOlive", os.path.join("gear", "rustpaint"),
				tint=(0.24, 0.30, 0.18), uv_scale=2.6),
		"gunmetal": _pbr_mat("ScrapperGunmetal", os.path.join("gear", "gunmetal"),
				tint=(0.24, 0.25, 0.28), uv_scale=2.8),
		"steel": _pbr_mat("ScrapperSteel", "SteelWorn",
				tint=(0.76, 0.78, 0.80), metal_fallback=0.90, uv_scale=2.5),
		"chrome": _solid_mat("ScrapperChrome", (0.76, 0.78, 0.82), 1.0, 0.12),
		"gold": _solid_mat("ScrapperGold", (0.76, 0.54, 0.16), 0.92, 0.22),
		"rubber": _pbr_mat("ScrapperRubber", os.path.join("gear", "rubber"),
				tint=(0.045, 0.045, 0.050), rough_fallback=0.88, metal_fallback=0.0, uv_scale=3.2),
		"polymer": _pbr_mat("ScrapperPolymer", os.path.join("gear", "polymer"),
				tint=(0.11, 0.115, 0.125), rough_fallback=0.65, metal_fallback=0.05, uv_scale=3.0),
		"saddle": _pbr_mat("ScrapperSaddle", "Leather",
				tint=(0.26, 0.16, 0.10), metal_fallback=0.0, uv_scale=3.0),
		"webbing": _pbr_mat("ScrapperWebbing", os.path.join("gear", "webbing"),
				tint=(0.45, 0.42, 0.36), uv_scale=4.0),
		"lamp": _solid_mat("ScrapperLamp", (0.95, 0.92, 0.82), 0.1, 0.08,
				emit=(1.0, 0.92, 0.75), emit_strength=3.5),
		"tail": _solid_mat("ScrapperTail", (0.9, 0.08, 0.05), 0.1, 0.2,
				emit=(1.0, 0.12, 0.06), emit_strength=3.0),
		"dash": _solid_mat("ScrapperDash", (0.12, 0.75, 0.82), 0.0, 0.2,
				emit=(0.18, 0.85, 0.95), emit_strength=2.0),
		"glass": _solid_mat("ScrapperGlass", (0.03, 0.05, 0.06), 0.1, 0.06, alpha=0.55),
	}


# ----------------------------------------------------------------- bike parts

def build_wheel(name: str, axle: Vector, tire_w: float, is_front: bool) -> bpy.types.Object:
	pb = PartBuilder(name, origin=axle)
	tire_r = WHEEL_R - 0.011
	tube_r = tire_w * 0.47
	rim_r = tire_r - tube_r * 1.15
	c = axle

	# Contoured tire carcass (extruded revolved octagon profile)
	prof_segs = 10
	ring_segs = 36
	carcass_sections = []
	for i in range(ring_segs + 1):
		a = TAU * i / ring_segs
		cy, cz = math.cos(a), math.sin(a)
		sec = []
		for j in range(prof_segs):
			pa = TAU * j / prof_segs
			px = math.cos(pa) * (tire_w * 0.5)
			pr = (tire_r - tube_r * 0.85) + math.sin(pa) * (tube_r * 0.95)
			if math.sin(pa) < -0.55:
				pr = rim_r - 0.008
			sec.append((px, c.y + cy * pr, c.z + cz * pr))
		carcass_sections.append(sec)
	pb.add_loft(carcass_sections, "rubber", closed_u=True, cap_ends=False)

	# Chunky low-profile off-road knobby tread lugs sitting flush on carcass out to WHEEL_R
	lug_count = 24
	for i in range(lug_count):
		a = TAU * i / lug_count
		ca, sa = math.cos(a), math.sin(a)
		r_lug = WHEEL_R - 0.011
		pb.add_box((tire_w * 0.48, 0.028, 0.022),
				c + Vector((0.0, ca * r_lug, sa * r_lug)),
				"rubber", rot=(a + PI * 0.5, 0.0, 0.0), bevel=0.003)
		a_sh = a + TAU / (lug_count * 2.0)
		cs, ss = math.cos(a_sh), math.sin(a_sh)
		side_sign = 1.0 if i % 2 == 0 else -1.0
		pb.add_box((tire_w * 0.28, 0.025, 0.020),
				c + Vector((side_sign * tire_w * 0.33, cs * (r_lug - 0.005), ss * (r_lug - 0.005))),
				"rubber", rot=(a_sh + PI * 0.5, side_sign * 0.24, 0.0), bevel=0.003)

	# Deep rim barrel (beveled dark alloy hoop)
	rim_w = tire_w * 0.72
	rim_sections = []
	for i in range(ring_segs + 1):
		a = TAU * i / ring_segs
		ca, sa = math.cos(a), math.sin(a)
		rim_pts = [
			(-rim_w * 0.5, rim_r), (-rim_w * 0.5, rim_r - 0.028),
			(-rim_w * 0.32, rim_r - 0.036), (rim_w * 0.32, rim_r - 0.036),
			(rim_w * 0.5, rim_r - 0.028), (rim_w * 0.5, rim_r),
		]
		sec = [(x, c.y + ca * r, c.z + sa * r) for x, r in rim_pts]
		rim_sections.append(sec)
	pb.add_loft(rim_sections, "gunmetal", closed_u=True, cap_ends=False)

	# Machined hub & axle collars
	pb.add_cyl(0.056, 0.056, tire_w * 0.84, c, "gunmetal", rot=(0, PI * 0.5, 0), segs=18)
	pb.add_cyl(0.068, 0.068, 0.018, c + Vector((-tire_w * 0.34, 0, 0)), "steel", rot=(0, PI * 0.5, 0), segs=18)
	pb.add_cyl(0.068, 0.068, 0.018, c + Vector((tire_w * 0.34, 0, 0)), "steel", rot=(0, PI * 0.5, 0), segs=18)
	pb.add_cyl(0.022, 0.022, tire_w + 0.07, c, "steel", rot=(0, PI * 0.5, 0), segs=12)

	# 16 tangential laced steel wire spokes per side
	spokes = 16
	for side in (-1.0, 1.0):
		hub_x = side * (tire_w * 0.32)
		for k in range(spokes):
			a1 = TAU * k / spokes
			a2 = a1 + (0.28 if k % 2 == 0 else -0.28)
			p0 = c + Vector((hub_x, math.cos(a1) * 0.058, math.sin(a1) * 0.058))
			p1 = c + Vector((side * 0.018, math.cos(a2) * (rim_r - 0.032), math.sin(a2) * (rim_r - 0.032)))
			pb.add_strut(p0, p1, 0.004, 0.0035, "steel", segs=6, cap=False)

	# Brake rotor ring + carrier arms + center spider (ventilated rather than flat platter)
	disc_x = -tire_w * 0.44 if is_front else tire_w * 0.44
	disc_r = 0.145 if is_front else 0.120
	ring_in = disc_r * 0.72
	rotor_secs = []
	for i in range(25):
		a = TAU * i / 24
		ca, sa = math.cos(a), math.sin(a)
		rotor_secs.append([
			(disc_x - 0.003, c.y + ca * disc_r, c.z + sa * disc_r),
			(disc_x + 0.003, c.y + ca * disc_r, c.z + sa * disc_r),
			(disc_x + 0.003, c.y + ca * ring_in, c.z + sa * ring_in),
			(disc_x - 0.003, c.y + ca * ring_in, c.z + sa * ring_in),
		])
	pb.add_loft(rotor_secs, "steel", closed_u=True, cap_ends=False)
	for arm_i in range(6):
		ang = TAU * arm_i / 6.0
		pb.add_strut(
			c + Vector((disc_x, math.cos(ang) * 0.050, math.sin(ang) * 0.050)),
			c + Vector((disc_x, math.cos(ang + 0.25) * ring_in, math.sin(ang + 0.25) * ring_in)),
			0.007, 0.006, "gunmetal", segs=6)
	# Rear drive sprocket on left side (spoked ring)
	if not is_front:
		sp_x = -tire_w * 0.45
		sp_r = 0.115
		sp_in = 0.088
		sp_secs = []
		for i in range(25):
			a = TAU * i / 24
			ca, sa = math.cos(a), math.sin(a)
			sp_secs.append([
				(sp_x - 0.004, c.y + ca * sp_r, c.z + sa * sp_r),
				(sp_x + 0.004, c.y + ca * sp_r, c.z + sa * sp_r),
				(sp_x + 0.004, c.y + ca * sp_in, c.z + sa * sp_in),
				(sp_x - 0.004, c.y + ca * sp_in, c.z + sa * sp_in),
			])
		pb.add_loft(sp_secs, "steel", closed_u=True, cap_ends=False)
		for arm_i in range(5):
			ang = TAU * arm_i / 5.0
			pb.add_strut(
				c + Vector((sp_x, math.cos(ang) * 0.050, math.sin(ang) * 0.050)),
				c + Vector((sp_x, math.cos(ang) * sp_in, math.sin(ang) * sp_in)),
				0.009, 0.008, "gunmetal", segs=6)

	return pb.build()


def build_fork_assembly() -> list[bpy.types.Object]:
	objs = []
	rake = (FRONT_AXLE - STEER_HEAD).normalized()
	head_to_axle = (FRONT_AXLE - STEER_HEAD).length
	# Forward-pointing normal perpendicular to fork leg
	fork_fwd = Vector((0.0, -rake.z, rake.y)).normalized()

	# 1. Main Fork legs, triple clamps, caliper (`Fork` — exact name tested by hero_models_tests.gd)
	pb = PartBuilder("Fork")
	leg_off = 0.105
	for side in (-1.0, 1.0):
		top = STEER_HEAD + Vector((side * leg_off, 0.03, 0.0)) + rake * (-0.05)
		bot = FRONT_AXLE + Vector((side * leg_off, 0.0, 0.0))
		mid_sleeve = top.lerp(bot, 0.55)
		# Inverted USD anodized gold upper outer tube
		pb.add_strut(top, mid_sleeve, 0.029, 0.028, "gold", segs=14)
		# Machined collar rings on upper tube
		for frac in (0.08, 0.30):
			p_ring = top.lerp(bot, frac)
			pb.add_strut(p_ring - rake * 0.015, p_ring + rake * 0.015, 0.032, 0.032, "gunmetal", segs=14)
		# Chrome inner stanchion down to axle lug
		pb.add_strut(mid_sleeve - rake * 0.02, bot, 0.021, 0.021, "chrome", segs=14)
		# Billet axle clamp foot
		pb.add_box((0.048, 0.072, 0.082), bot + Vector((0, -0.008, 0.01)), "gunmetal",
				rot=(math.atan2(rake.y, -rake.z), 0.0, 0.0), bevel=0.004)
		# Wraparound polymer lower fork guard protecting stanchion front face
		pb.add_strut(mid_sleeve + fork_fwd * 0.024, bot + fork_fwd * 0.026 - rake * 0.04,
				0.024, 0.022, "polymer", segs=8)

	# Upper & lower machined triple clamps + steering stem
	for frac, thick in ((0.02, 0.028), (0.24, 0.032)):
		center = STEER_HEAD + rake * (head_to_axle * frac) + Vector((0.0, 0.02, 0.0))
		pb.add_box((0.26, 0.085, thick), center, "gunmetal",
				rot=(math.atan2(rake.y, -rake.z), 0.0, 0.0), bevel=0.005)
	pb.add_strut(STEER_HEAD - rake * 0.02, STEER_HEAD + rake * (head_to_axle * 0.25),
			0.022, 0.022, "steel", segs=12)
	# Front brake caliper on left lower leg
	pb.add_box((0.048, 0.075, 0.085), FRONT_AXLE + Vector((-0.078, -0.11, 0.06)),
			"gunmetal", rot=(-0.35, 0, 0), bevel=0.004)
	objs.append(pb.build())

	# 2. High motocross front beak fender (`ForkFender`)
	pb_f = PartBuilder("ForkFender")
	lower_clamp = STEER_HEAD + rake * (head_to_axle * 0.24) + Vector((0, 0.04, -0.02))
	fender_spine = [
		lower_clamp + Vector((0, -0.14, 0.02)),
		lower_clamp + Vector((0, 0.02, 0.01)),
		lower_clamp + Vector((0, 0.22, -0.01)),
		lower_clamp + Vector((0, 0.42, -0.04)),
		lower_clamp + Vector((0, 0.56, -0.09)),
	]
	fender_widths = [0.16, 0.19, 0.18, 0.145, 0.08]
	sections = []
	for pt, w in zip(fender_spine, fender_widths):
		hw = w * 0.5
		# Tapered arched blade cross-section
		sec = [
			Vector((-hw, pt.y, pt.z - 0.018)),
			Vector((-hw * 0.55, pt.y, pt.z + 0.008)),
			Vector((0.0, pt.y, pt.z + 0.016)),
			Vector((hw * 0.55, pt.y, pt.z + 0.008)),
			Vector((hw, pt.y, pt.z - 0.018)),
			Vector((hw * 0.45, pt.y, pt.z - 0.006)),
			Vector((0.0, pt.y, pt.z + 0.002)),
			Vector((-hw * 0.45, pt.y, pt.z - 0.006)),
		]
		sections.append(sec)
	pb_f.add_loft(sections, "paint", closed_u=True, cap_ends=True)
	objs.append(pb_f.build())

	# 3. Sleek risers, wide swept MX handlebars, crossbar, levers & handguards (`ForkBars`)
	pb_b = PartBuilder("ForkBars")
	top_clamp = STEER_HEAD + Vector((0, 0.02, 0.02))
	bar_center = Vector((0.0, GRIP_POS.y + 0.055, GRIP_POS.z - 0.075))
	for side in (-1.0, 1.0):
		# Machined angled risers from top triple clamp to bar clamp
		r_bot = top_clamp + Vector((side * 0.055, 0.0, 0.0))
		r_top = bar_center + Vector((side * 0.055, 0.0, 0.0))
		pb_b.add_strut(r_bot, r_top, 0.019, 0.017, "gunmetal", segs=10)
		pb_b.add_box((0.044, 0.046, 0.030), r_top, "gunmetal", bevel=0.004)
		# Tapered MX handlebar tube sweeping out & up to GRIP_POS
		elbow_bar = Vector((side * 0.155, bar_center.y - 0.015, GRIP_POS.z - 0.012))
		grip_mid = Vector((side * GRIP_POS.x, GRIP_POS.y, GRIP_POS.z))
		grip_tip = Vector((side * (GRIP_POS.x + 0.068), GRIP_POS.y - 0.018, GRIP_POS.z - 0.004))
		pb_b.add_tube_path([
			Vector((0.0, bar_center.y, bar_center.z)),
			Vector((side * 0.085, bar_center.y, bar_center.z + 0.012)),
			elbow_bar,
			grip_mid,
			grip_tip,
		], [0.016, 0.015, 0.013, 0.012, 0.012], "steel", segs=10)
		# Knurled rubber grip sleeve centered at GRIP_POS
		pb_b.add_strut(
			Vector((side * (GRIP_POS.x - 0.055), GRIP_POS.y + 0.012, GRIP_POS.z)),
			Vector((side * (GRIP_POS.x + 0.065), GRIP_POS.y - 0.018, GRIP_POS.z - 0.004)),
			0.020, 0.020, "rubber", segs=12)
		# Brake / clutch lever & perch
		pb_b.add_box((0.028, 0.032, 0.026),
				Vector((side * (GRIP_POS.x - 0.085), GRIP_POS.y + 0.02, GRIP_POS.z + 0.004)),
				"gunmetal", bevel=0.003)
		pb_b.add_tube_path([
			Vector((side * (GRIP_POS.x - 0.075), GRIP_POS.y + 0.045, GRIP_POS.z)),
			Vector((side * (GRIP_POS.x - 0.015), GRIP_POS.y + 0.062, GRIP_POS.z - 0.004)),
			Vector((side * (GRIP_POS.x + 0.045), GRIP_POS.y + 0.045, GRIP_POS.z - 0.008)),
		], [0.007, 0.006, 0.007], "steel", segs=8)
		# Wraparound polymer bark-buster handguards
		pb_b.add_tube_path([
			Vector((side * (GRIP_POS.x + 0.070), GRIP_POS.y - 0.018, GRIP_POS.z)),
			Vector((side * (GRIP_POS.x + 0.086), GRIP_POS.y + 0.045, GRIP_POS.z)),
			Vector((side * (GRIP_POS.x + 0.015), GRIP_POS.y + 0.082, GRIP_POS.z + 0.004)),
			Vector((side * 0.145, bar_center.y + 0.040, GRIP_POS.z - 0.006)),
			Vector((side * 0.138, bar_center.y - 0.005, GRIP_POS.z - 0.010)),
		], [0.011, 0.012, 0.015, 0.012, 0.010], "polymer", segs=8)
		pb_b.add_box((0.115, 0.016, 0.062),
				Vector((side * (GRIP_POS.x - 0.005), GRIP_POS.y + 0.076, GRIP_POS.z + 0.008)),
				"polymer", rot=(0.15, 0, -side * 0.30), bevel=0.004)
		# Compact stubby trail mirrors
		m_base = Vector((side * 0.19, bar_center.y + 0.002, GRIP_POS.z + 0.002))
		m_top = Vector((side * 0.23, bar_center.y + 0.025, GRIP_POS.z + 0.085))
		pb_b.add_strut(m_base, m_top, 0.006, 0.006, "gunmetal", segs=8)
		pb_b.add_box((0.082, 0.020, 0.048), m_top + Vector((side * 0.018, 0, 0.014)),
				"polymer", rot=(0.1, side * 0.08, -side * 0.25), bevel=0.004)
	# Crossbar + foam pad + digital dash pod
	pb_b.add_strut(Vector((-0.14, elbow_bar.y + 0.008, GRIP_POS.z + 0.005)),
			Vector((0.14, elbow_bar.y + 0.008, GRIP_POS.z + 0.005)), 0.009, 0.009, "steel", segs=8)
	pb_b.add_box((0.14, 0.042, 0.036), Vector((0.0, elbow_bar.y + 0.008, GRIP_POS.z + 0.005)),
			"polymer", bevel=0.008)
	# Trail nav dash pod on top clamp
	pb_b.add_box((0.105, 0.068, 0.032), top_clamp + Vector((0.0, 0.065, 0.06)),
			"polymer", rot=(-0.65, 0, 0), bevel=0.004)
	pb_b.add_box((0.076, 0.042, 0.008), top_clamp + Vector((0.0, 0.056, 0.071)),
			"dash", rot=(-0.65, 0, 0))
	objs.append(pb_b.build())

	# 4. Rally headlamp cowl, twin lamps, brush cage & swept rally windscreen (`ForkLamp`)
	pb_l = PartBuilder("ForkLamp")
	cowl_c = STEER_HEAD + Vector((0.0, 0.145, -0.055))
	# Sculpted rally mask + painted brow + curved tinted windscreen framing the dash
	pb_l.add_loft([
		[Vector((-0.105, cowl_c.y - 0.01, cowl_c.z - 0.09)), Vector((-0.118, cowl_c.y + 0.02, cowl_c.z - 0.09)),
		 Vector((0.118, cowl_c.y + 0.02, cowl_c.z - 0.09)), Vector((0.105, cowl_c.y - 0.01, cowl_c.z - 0.09))],
		[Vector((-0.110, cowl_c.y - 0.03, cowl_c.z + 0.085)), Vector((-0.120, cowl_c.y - 0.01, cowl_c.z + 0.085)),
		 Vector((0.120, cowl_c.y - 0.01, cowl_c.z + 0.085)), Vector((0.110, cowl_c.y - 0.03, cowl_c.z + 0.085))],
		[Vector((-0.092, cowl_c.y - 0.065, cowl_c.z + 0.155)), Vector((-0.095, cowl_c.y - 0.045, cowl_c.z + 0.155)),
		 Vector((0.095, cowl_c.y - 0.045, cowl_c.z + 0.155)), Vector((0.092, cowl_c.y - 0.065, cowl_c.z + 0.155))],
	], "polymer", closed_u=True, cap_ends=True)
	pb_l.add_loft([
		[Vector((-0.088, cowl_c.y - 0.042, cowl_c.z + 0.15)), Vector((-0.090, cowl_c.y - 0.032, cowl_c.z + 0.15)),
		 Vector((0.090, cowl_c.y - 0.032, cowl_c.z + 0.15)), Vector((0.088, cowl_c.y - 0.042, cowl_c.z + 0.15))],
		[Vector((-0.072, cowl_c.y - 0.105, cowl_c.z + 0.255)), Vector((-0.074, cowl_c.y - 0.095, cowl_c.z + 0.255)),
		 Vector((0.074, cowl_c.y - 0.095, cowl_c.z + 0.255)), Vector((0.072, cowl_c.y - 0.105, cowl_c.z + 0.255))],
	], "glass", closed_u=True, cap_ends=True)
	# Twin rally lamp housings + bright lenses + steel grille bars
	for side in (-1.0, 1.0):
		lamp_pos = cowl_c + Vector((side * 0.050, 0.022, -0.005))
		pb_l.add_cyl(0.044, 0.042, 0.052, lamp_pos, "gunmetal", rot=(PI * 0.5 - 0.28, 0, 0), segs=16)
		pb_l.add_cyl(0.036, 0.036, 0.012, lamp_pos + Vector((0, 0.024, -0.007)),
				"lamp", rot=(PI * 0.5 - 0.28, 0, 0), segs=16)
	for z_bar in (-0.060, -0.005, 0.050):
		pb_l.add_strut(cowl_c + Vector((-0.112, 0.052, z_bar)),
				cowl_c + Vector((0.112, 0.052, z_bar)), 0.0045, 0.0045, "steel", segs=6)
	for side in (-1.0, 1.0):
		pb_l.add_strut(cowl_c + Vector((side * 0.112, 0.052, -0.072)),
				cowl_c + Vector((side * 0.112, 0.052, 0.068)), 0.0055, 0.0055, "steel", segs=6)
	objs.append(pb_l.build())

	return objs


def build_body_chassis() -> list[bpy.types.Object]:
	objs = []

	# 1. Steel Trellis Frame, Bash Plate, Footpegs, Controls & Stand (`BodyFrame`)
	pb = PartBuilder("BodyFrame")
	# Steering headstock tube
	rake = (FRONT_AXLE - STEER_HEAD).normalized()
	pb.add_strut(STEER_HEAD - rake * 0.03, STEER_HEAD + rake * 0.19, 0.036, 0.036, "gunmetal", segs=14)
	head_top = STEER_HEAD + Vector((0, -0.03, 0.02))
	head_bot = STEER_HEAD + rake * 0.16 + Vector((0, -0.02, 0.0))

	sub_front = Vector((0.0, -0.10, 0.85))
	sub_rear = Vector((0.0, -0.68, 0.88))
	sub_mid_bot = Vector((0.0, -0.26, 0.64))
	cradle_front = Vector((0.0, 0.22, 0.42))

	for side in (-1.0, 1.0):
		w_top = Vector((side * 0.105, 0, 0))
		w_bot = Vector((side * 0.095, 0, 0))
		w_sub = Vector((side * 0.105, 0, 0))
		p_ht = head_top + Vector((side * 0.035, 0, 0))
		p_hb = head_bot + Vector((side * 0.035, 0, 0))
		p_sf = sub_front + w_top
		p_sr = sub_rear + Vector((side * 0.095, 0, 0))
		p_cf = cradle_front + w_bot
		p_sw = SWING_PIVOT + w_bot
		# Perimeter main trellis spars & triangulated braces
		tubes = [
			(p_ht, p_sf, 0.019),
			(p_hb, p_sf, 0.016),
			(p_hb, p_cf, 0.018),
			(p_cf, p_sw, 0.018),
			(p_sf, p_sw, 0.019),
			(p_ht.lerp(p_sf, 0.55), p_cf.lerp(p_sw, 0.40), 0.014),
			# Rear subframe trellis tucked cleanly under seat
			(sub_front + w_sub, p_sr, 0.015),
			(p_sw, p_sr, 0.015),
			((sub_front + w_sub).lerp(p_sr, 0.48), sub_mid_bot + w_sub, 0.012),
		]
		for a, b, rad in tubes:
			pb.add_strut(a, b, rad, rad, "gunmetal", segs=10)

		# Swingarm pivot gusset plates
		pb.add_box((0.024, 0.14, 0.24), SWING_PIVOT + Vector((side * 0.105, -0.01, 0.07)),
				"gunmetal", rot=(0.12, 0, 0), bevel=0.004)
		# Rider serrated footpeg & bracket at PEG_POS
		peg_in = Vector((side * 0.11, PEG_POS.y, PEG_POS.z + 0.02))
		peg_out = Vector((side * PEG_POS.x, PEG_POS.y, PEG_POS.z))
		pb.add_strut(peg_in, peg_out - Vector((side * 0.04, 0, 0)), 0.016, 0.016, "gunmetal", segs=8)
		pb.add_box((0.095, 0.052, 0.024), peg_out, "steel", bevel=0.003)

	# Ribbed aluminum engine skid / bash plate wrapping under cradle
	pb.add_loft([
		[Vector((-0.095, 0.30, 0.56)), Vector((0.0, 0.31, 0.55)), Vector((0.095, 0.30, 0.56))],
		[Vector((-0.105, 0.22, 0.37)), Vector((0.0, 0.23, 0.36)), Vector((0.105, 0.22, 0.37))],
		[Vector((-0.105, -0.10, 0.36)), Vector((0.0, -0.10, 0.35)), Vector((0.105, -0.10, 0.36))],
	], "steel", closed_u=False, cap_ends=False)
	# Tucked side kickstand on left
	pb.add_strut(Vector((-0.115, -0.12, 0.39)), Vector((-0.16, -0.44, 0.31)), 0.013, 0.010, "steel", segs=8)
	pb.add_box((0.045, 0.055, 0.010), Vector((-0.165, -0.45, 0.305)), "steel", rot=(0.2, 0, 0.1))
	objs.append(pb.build())

	# 2. Swingarm, Monoshock & Drive Chain (`BodySwingarm`)
	pb_s = PartBuilder("BodySwingarm")
	for side in (-1.0, 1.0):
		p0 = SWING_PIVOT + Vector((side * 0.115, 0.0, 0.0))
		p1 = REAR_AXLE + Vector((side * 0.125, 0.0, 0.0))
		# Tapered box-section arm
		pb_s.add_loft([
			[p0 + Vector((-0.022, 0.02, -0.042)), p0 + Vector((0.022, 0.02, -0.042)),
			 p0 + Vector((0.022, 0.02, 0.042)), p0 + Vector((-0.022, 0.02, 0.042))],
			[p1 + Vector((-0.018, 0.02, -0.028)), p1 + Vector((0.018, 0.02, -0.028)),
			 p1 + Vector((0.018, 0.02, 0.028)), p1 + Vector((-0.018, 0.02, 0.028))],
		], "steel", closed_u=True, cap_ends=True)
	# Cross-brace bridge behind engine
	pb_s.add_box((0.23, 0.075, 0.072), SWING_PIVOT + Vector((0, -0.10, 0.0)), "gunmetal", bevel=0.004)
	# Drive chain loop (top and bottom run from countershaft to rear sprocket)
	pb_s.add_strut(Vector((-0.12, -0.10, 0.49)), Vector((-0.105, -0.75, 0.465)), 0.010, 0.010, "gunmetal", segs=6)
	pb_s.add_strut(Vector((-0.12, -0.10, 0.42)), Vector((-0.105, -0.75, 0.255)), 0.010, 0.010, "gunmetal", segs=6)
	# Central coil-over monoshock + helical spring coils
	sh_top = Vector((0.0, -0.20, 0.78))
	sh_bot = Vector((0.0, -0.34, 0.44))
	pb_s.add_strut(sh_top, sh_bot, 0.024, 0.020, "gold", segs=12)
	sh_dir = (sh_bot - sh_top).normalized()
	sh_x = Vector((1, 0, 0))
	sh_y = sh_dir.cross(sh_x).normalized()
	coil_pts = []
	turns = 6.5
	steps = 56
	for k in range(steps + 1):
		t = k / steps
		ang = TAU * turns * t
		frac = 0.14 + 0.72 * t
		p = sh_top.lerp(sh_bot, frac) + (sh_x * math.cos(ang) + sh_y * math.sin(ang)) * 0.036
		coil_pts.append(p)
	pb_s.add_tube_path(coil_pts, 0.0085, "paint", segs=6, cap=True)
	# Piggyback shock reservoir
	pb_s.add_cyl(0.022, 0.022, 0.10, sh_top + Vector((0.035, -0.02, -0.02)), "gold", rot=(0.4, 0, 0), segs=12)
	objs.append(pb_s.build())

	# 3. Single-Cylinder Engine Block, Cooling Fins, Case Covers & Dual Radiators (`BodyEngine`)
	pb_e = PartBuilder("BodyEngine")
	eng_c = Vector((0.0, 0.05, 0.54))
	# Lower gearbox crankcase
	pb_e.add_box((0.22, 0.30, 0.19), Vector((0.0, 0.0, 0.49)), "gunmetal", bevel=0.012)
	# Sculpted clutch & stator side covers
	pb_e.add_cyl(0.088, 0.085, 0.055, Vector((0.125, 0.01, 0.49)), "gunmetal", rot=(0, PI * 0.5, 0), segs=18)
	pb_e.add_cyl(0.062, 0.062, 0.062, Vector((0.132, 0.01, 0.49)), "steel", rot=(0, PI * 0.5, 0), segs=16)
	pb_e.add_cyl(0.080, 0.076, 0.055, Vector((-0.125, -0.03, 0.49)), "gunmetal", rot=(0, PI * 0.5, 0), segs=18)
	pb_e.add_cyl(0.055, 0.055, 0.060, Vector((-0.132, 0.04, 0.50)), "steel", rot=(0, PI * 0.5, 0), segs=14)
	# Forward-tilted cylinder barrel + cooling fins + DOHC valve head
	cyl_tilt = -0.22
	pb_e.add_box((0.17, 0.16, 0.18), Vector((0.0, 0.07, 0.66)), "gunmetal", rot=(cyl_tilt, 0, 0), bevel=0.008)
	for f_idx in range(6):
		zf = 0.59 + f_idx * 0.024
		yf = 0.06 + f_idx * 0.005
		pb_e.add_box((0.205, 0.185, 0.008), Vector((0.0, yf, zf)), "steel", rot=(cyl_tilt, 0, 0))
	pb_e.add_box((0.185, 0.175, 0.068), Vector((0.0, 0.095, 0.775)), "steel", rot=(cyl_tilt, 0, 0), bevel=0.006)
	# Airbox & intake boot behind cylinder
	pb_e.add_box((0.19, 0.22, 0.17), Vector((0.0, -0.23, 0.76)), "polymer", bevel=0.01)
	pb_e.add_strut(Vector((0, -0.01, 0.72)), Vector((0, -0.14, 0.75)), 0.034, 0.042, "rubber", segs=12)
	# Twin angled side radiators ahead of engine
	for side in (-1.0, 1.0):
		pb_e.add_box((0.055, 0.115, 0.24), Vector((side * 0.125, 0.30, 0.79)),
				"steel", rot=(-0.28, 0, -side * 0.14), bevel=0.004)
		pb_e.add_box((0.018, 0.125, 0.25), Vector((side * 0.155, 0.30, 0.79)),
				"polymer", rot=(-0.28, 0, -side * 0.14), bevel=0.003)
	objs.append(pb_e.build())

	# 4. Swept High Scrambler Exhaust Header & Hex Muffler (`BodyExhaust`)
	pb_ex = PartBuilder("BodyExhaust")
	hdr_pts = [
		Vector((0.04, 0.18, 0.74)),
		Vector((0.10, 0.27, 0.72)),
		Vector((0.155, 0.25, 0.60)),
		Vector((0.16, 0.05, 0.56)),
		Vector((0.165, -0.15, 0.62)),
		Vector((0.165, -0.35, 0.75)),
		Vector((0.17, -0.48, 0.83)),
	]
	pb_ex.add_tube_path(hdr_pts, 0.023, "steel", segs=12, cap=True)
	# Perforated mid-pipe heat shield plate
	pb_ex.add_box((0.014, 0.22, 0.058), Vector((0.192, -0.14, 0.63)),
			"gunmetal", rot=(-0.48, 0, 0), bevel=0.003)
	# Beveled hexagonal scrambler muffler canister + dark tip
	muf_a = Vector((0.172, -0.47, 0.83))
	muf_b = Vector((0.175, -0.84, 0.96))
	pb_ex.add_strut(muf_a, muf_b, 0.056, 0.058, "gunmetal", segs=6, cap=True)
	pb_ex.add_strut(muf_b, muf_b + Vector((0, -0.045, 0.015)), 0.055, 0.036, "polymer", segs=6, cap=True)
	pb_ex.add_strut(muf_b + Vector((0, -0.02, 0.007)), muf_b + Vector((0, -0.055, 0.018)),
			0.022, 0.022, "steel", segs=10, cap=True)
	# Muffler clamp band
	pb_ex.add_strut(muf_a.lerp(muf_b, 0.55), muf_a.lerp(muf_b, 0.62), 0.062, 0.062, "steel", segs=6)
	objs.append(pb_ex.build())

	# 5. Sculpted Faceted Fuel Tank & Radiator Shrouds (`BodyTank`)
	pb_t = PartBuilder("BodyTank")
	# Tank main hull lofted cleanly along Y (from steering head back into seat junction)
	tank_secs = [
		# Front neck wrap
		[(0.065, 0.44, 0.99), (0.045, 0.44, 1.07), (0.0, 0.44, 1.08), (-0.045, 0.44, 1.07),
		 (-0.065, 0.44, 0.99), (-0.055, 0.44, 0.91), (0.055, 0.44, 0.91)],
		# Broad aggressive mid-shoulder
		[(0.175, 0.25, 0.98), (0.125, 0.25, 1.11), (0.0, 0.25, 1.14), (-0.125, 0.25, 1.11),
		 (-0.175, 0.25, 0.98), (-0.14, 0.25, 0.87), (0.14, 0.25, 0.87)],
		# Knee grip waist
		[(0.145, 0.08, 0.96), (0.105, 0.08, 1.07), (0.0, 0.08, 1.10), (-0.105, 0.08, 1.07),
		 (-0.145, 0.08, 0.96), (-0.115, 0.08, 0.88), (0.115, 0.08, 0.88)],
		# Tapering smoothly into seat nose
		[(0.095, -0.05, 0.92), (0.070, -0.05, 0.98), (0.0, -0.05, 0.99), (-0.070, -0.05, 0.98),
		 (-0.095, -0.05, 0.92), (-0.085, -0.05, 0.88), (0.085, -0.05, 0.88)],
	]
	pb_t.add_loft(tank_secs, "paint", closed_u=True, cap_ends=True)
	# Machined aluminum billet fuel cap & neck collar
	pb_t.add_cyl(0.036, 0.038, 0.022, Vector((0.0, 0.28, 1.142)), "steel", rot=(0.15, 0, 0), segs=14)
	pb_t.add_cyl(0.022, 0.022, 0.028, Vector((0.0, 0.28, 1.148)), "gunmetal", rot=(0.15, 0, 0), segs=8)
	# Forward swept radiator shroud wings wrapping cleanly from tank shoulders down over radiators
	pb_t.add_loft([
		[(0.115, 0.10, 1.01), (0.142, 0.10, 0.94), (0.125, 0.10, 0.87), (0.100, 0.10, 0.92)],
		[(0.140, 0.25, 1.01), (0.168, 0.25, 0.88), (0.145, 0.25, 0.74), (0.118, 0.25, 0.82)],
		[(0.125, 0.38, 0.96), (0.148, 0.38, 0.84), (0.130, 0.38, 0.72), (0.108, 0.38, 0.80)],
		[(0.088, 0.46, 0.91), (0.102, 0.46, 0.83), (0.090, 0.46, 0.75), (0.076, 0.46, 0.81)],
	], "paint", closed_u=True, cap_ends=True, mirror_x=True)
	pb_t.add_loft([
		[(0.132, 0.24, 0.76), (0.145, 0.24, 0.71), (0.122, 0.24, 0.68), (0.112, 0.24, 0.72)],
		[(0.120, 0.38, 0.74), (0.130, 0.38, 0.69), (0.112, 0.38, 0.67), (0.102, 0.38, 0.71)],
	], "polymer", closed_u=True, cap_ends=True, mirror_x=True)
	objs.append(pb_t.build())

	# 6. Contoured Ribbed Leather Saddle (`BodySeat`)
	pb_s2 = PartBuilder("BodySeat")
	seat_profiles = [
		(-0.04, 0.90, 0.99, 0.15),   # nose meeting tank
		(-0.18, 0.86, 0.95, 0.23),   # rider pocket (`seat_point` at y=-0.20)
		(-0.34, 0.86, 0.95, 0.24),   # rear pocket
		(-0.56, 0.88, 0.98, 0.21),   # pillion rise
		(-0.76, 0.91, 1.00, 0.16),   # tail taper
	]
	seat_secs = []
	for y, z_bot, z_top, w in seat_profiles:
		hw = w * 0.5
		seat_secs.append([
			Vector((hw, y, z_bot + 0.02)),
			Vector((hw * 0.86, y, z_top - 0.012)),
			Vector((0.0, y, z_top + 0.008)),
			Vector((-hw * 0.86, y, z_top - 0.012)),
			Vector((-hw, y, z_bot + 0.02)),
			Vector((-hw * 0.7, y, z_bot)),
			Vector((hw * 0.7, y, z_bot)),
		])
	pb_s2.add_loft(seat_secs, "saddle", closed_u=True, cap_ends=True)
	# Cross-stitched grip ribs along rider pocket
	for k in range(5):
		yr = -0.14 - k * 0.08
		pb_s2.add_box((0.18, 0.022, 0.016), Vector((0.0, yr, 0.952)), "rubber", bevel=0.005)
	objs.append(pb_s2.build())

	# 7. Tail Guard, Side Plates, LED Tail Light, Cargo Rack, Jerrycan & Roll Bag (`BodyTail`)
	pb_tl = PartBuilder("BodyTail")
	# Side number plates tucked flush under seat & airbox
	pb_tl.add_loft([
		[(0.105, -0.22, 0.86), (0.135, -0.22, 0.77), (0.120, -0.22, 0.69), (0.095, -0.22, 0.76)],
		[(0.122, -0.48, 0.89), (0.148, -0.48, 0.81), (0.130, -0.48, 0.74), (0.105, -0.48, 0.82)],
		[(0.100, -0.74, 0.93), (0.120, -0.74, 0.87), (0.102, -0.74, 0.83), (0.088, -0.74, 0.89)],
	], "paint", closed_u=True, cap_ends=True, mirror_x=True)

	# High swept rear tail fender
	tail_secs = [
		[(0.095, -0.72, 0.96), (0.06, -0.72, 0.985), (0.0, -0.72, 0.99),
		 (-0.06, -0.72, 0.985), (-0.095, -0.72, 0.96), (-0.08, -0.72, 0.945), (0.08, -0.72, 0.945)],
		[(0.085, -0.92, 1.00), (0.055, -0.92, 1.022), (0.0, -0.92, 1.028),
		 (-0.055, -0.92, 1.022), (-0.085, -0.92, 1.00), (-0.07, -0.92, 0.985), (0.07, -0.92, 0.985)],
		[(0.055, -1.10, 1.05), (0.035, -1.10, 1.066), (0.0, -1.10, 1.070),
		 (-0.035, -1.10, 1.066), (-0.055, -1.10, 1.05), (-0.045, -1.10, 1.04), (0.045, -1.10, 1.04)],
	]
	pb_tl.add_loft(tail_secs, "paint", closed_u=True, cap_ends=True)
	# Integrated red LED tail light bar + connected license/mud-flap under-tail
	pb_tl.add_box((0.125, 0.032, 0.026), Vector((0.0, -1.07, 1.028)), "tail", rot=(-0.22, 0, 0), bevel=0.003)
	pb_tl.add_loft([
		[Vector((-0.048, -0.95, 0.995)), Vector((0.048, -0.95, 0.995)),
		 Vector((0.048, -0.95, 0.978)), Vector((-0.048, -0.95, 0.978))],
		[Vector((-0.052, -1.06, 0.955)), Vector((0.052, -1.06, 0.955)),
		 Vector((0.052, -1.06, 0.938)), Vector((-0.052, -1.06, 0.938))],
		[Vector((-0.052, -1.09, 0.875)), Vector((0.052, -1.09, 0.875)),
		 Vector((0.052, -1.08, 0.865)), Vector((-0.052, -1.08, 0.865))],
	], "polymer", closed_u=True, cap_ends=True)

	# Tubular steel rear cargo rack + side pannier guard on left
	for side in (-1.0, 1.0):
		pb_tl.add_strut(Vector((side * 0.115, -0.68, 0.93)),
				Vector((side * 0.115, -0.98, 1.035)), 0.011, 0.011, "gunmetal", segs=8)
	pb_tl.add_strut(Vector((-0.115, -0.98, 1.035)), Vector((0.115, -0.98, 1.035)), 0.011, 0.011, "gunmetal", segs=8)
	# Lashed canvas/leather tail roll pack on rear rack
	pb_tl.add_cyl(0.068, 0.068, 0.25, Vector((0.0, -0.84, 1.065)), "saddle", rot=(0, PI * 0.5, 0), segs=14)
	for sx in (-0.075, 0.075):
		pb_tl.add_cyl(0.072, 0.072, 0.018, Vector((sx, -0.84, 1.065)), "webbing", rot=(0, PI * 0.5, 0), segs=14)
	# Olive-drab reserve fuel jerrycan bracketed on left tail rack (signature Scrapper detail)
	can_at = Vector((-0.205, -0.58, 0.79))
	pb_tl.add_box((0.095, 0.25, 0.22), can_at, "paint_olive", rot=(0.08, 0, 0), bevel=0.012)
	pb_tl.add_box((0.105, 0.26, 0.022), can_at + Vector((0, 0, 0.04)), "webbing", rot=(0.08, 0, 0), bevel=0.003)
	pb_tl.add_box((0.105, 0.26, 0.022), can_at + Vector((0, 0, -0.04)), "webbing", rot=(0.08, 0, 0), bevel=0.003)
	pb_tl.add_cyl(0.020, 0.020, 0.026, can_at + Vector((0, 0.06, 0.12)), "gunmetal", segs=10)
	objs.append(pb_tl.build())

	return objs


def build_scrapper() -> list[bpy.types.Object]:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bikekit._MAT_CACHE.clear()
	PartBuilder.materials = get_materials
	objs = []
	objs.append(build_wheel("Wheel_Front", FRONT_AXLE, 0.115, is_front=True))
	objs.append(build_wheel("Wheel_Back", REAR_AXLE, 0.150, is_front=False))
	objs.extend(build_fork_assembly())
	objs.extend(build_body_chassis())

	bikekit.report("Verge_Scrapper", objs)
	return objs


def main() -> None:
	a = bikekit.parse_args()
	objs = build_scrapper()
	if a.get("export"):
		bikekit.export_glb("Verge_Scrapper", objs, a["export"])
	if a.get("out"):
		bikekit.render_turnaround("scrapper", a["out"], samples=int(a.get("samples", 32)))


main()
