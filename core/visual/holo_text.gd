class_name HoloText
extends RefCounted
## The one hologram look for every piece of floating world text (a `Label3D`
## anywhere in a world, the plaza, the base or the arena). `Look` dresses each
## label as it enters the tree, so gameplay and map scripts keep making plain
## labels. View only: nothing here runs headless.
##
## Readability comes first. The words themselves never flicker: they keep a
## steady bright colour (the label's own hue, or the systems cyan for white
## text) and a dark outline that holds them against any sky. The hologram is
## in the "plate", a faint projected field behind the words: a dark glass
## tint for contrast, scanlines, a slow sweep, a lit emitter edge along the
## bottom and corner brackets. All of it runs in one shared shader (a handful
## of variants for billboarding and depth), so a label costs one more draw
## and no script work a frame.
##
## Opt out with `label.set_meta("holo", false)` (text that is part of the
## watch, the phone or a camera-fixed marker, which have their own look), or
## keep the words but drop the plate with `set_meta("holo_plate", false)`
## (words printed on a screen or a board that already has a backing).

## The systems cyan (`UiTheme.SYSTEM`): gates, holograms, anything powered.
static var tint := Color(0.3, 0.85, 1.0)
## How far past 1.0 the words are pushed, so the glow catches them.
static var brightness := 1.35
## Outline round the words, as a share of the font size, and its colour.
static var outline_share := 0.14
static var outline_color := Color(0.0, 0.07, 0.1, 0.92)
## Room round the words inside the plate, in metres a pixel_size of 0.01.
static var plate_margin := Vector2(0.22, 0.12)
## How dark the plate's glass is (its alpha at its middle).
static var plate_glass := 0.5
## How far a plate is drawn when its words set no range of their own:
## this many metres for each metre of its width, and never less than the
## floor.
static var plate_range_per_metre := 30.0
static var plate_min_range := 35.0
## The faint projection under a plate: its length as a share of the
## plate's height (at most `beam_max` metres), and how strong it is.
static var beam_share := 1.1
static var beam_max := 2.5
static var beam_glow := 0.3

const GameSettings := preload("res://core/settings/game_settings.gd")
const PLATE_NAME := "HoloPlate"

static var _materials: Dictionary = {}
static var _font: FontVariation
static var _shader: Shader


## Dresses `label` as a hologram (once), with a plate behind it unless
## `plate` is false or it is opted out.
static func dress(label: Label3D, plate: bool = true) -> void:
	if not label.get_meta("holo", true) or label.has_meta("holo_dressed"):
		return
	label.set_meta("holo_dressed", true)
	var colour := holo_color(label.modulate)
	label.modulate = colour
	label.shaded = false
	label.outline_size = maxi(label.outline_size, outline_of(label.font_size))
	label.outline_modulate = outline_color
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if label.font == null and font() != null:
		label.font = font()
	if label.fixed_size:
		return
	if plate and label.get_meta("holo_plate", true):
		_add_plate(label, colour)
		fit_plate(label)


## The hologram colour for words first given `colour`: its hue, made bright
## and clean, or the systems cyan when it was a plain white or grey.
static func holo_color(colour: Color) -> Color:
	var c := tint
	if colour.s >= 0.18:
		c = Color.from_hsv(colour.h, clampf(colour.s, 0.45, 0.85), 1.0)
	return Color(c.r * brightness, c.g * brightness, c.b * brightness, colour.a)


## Sizes the plate to the words as they read now. Call again after a
## label's text changes (Look refits labels in turn).
static func fit_plate(label: Label3D) -> void:
	var plate := label.get_node_or_null(PLATE_NAME) as MeshInstance3D
	if plate == null:
		return
	var words := words_size(label)
	plate.visible = words.x > 0.0 and label.text.strip_edges() != ""
	if not plate.visible:
		return
	var margin := plate_margin * (label.pixel_size / 0.01) * float(label.font_size) / 64.0 * float(label.get_meta("holo_margin", 1.0))
	var size := words + margin * 2.0
	var beam := beam_length(label, size)
	(plate.mesh as QuadMesh).size = Vector2(size.x, size.y + beam)
	var middle := label.offset * label.pixel_size
	if label.vertical_alignment == VERTICAL_ALIGNMENT_TOP:
		middle.y -= words.y * 0.5
	elif label.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		middle.y += words.y * 0.5
	plate.position = Vector3(middle.x, middle.y - beam * 0.5, -0.01)
	plate.set_instance_shader_parameter("plate_size", size)
	plate.set_instance_shader_parameter("beam", beam)
	# A plate is backing, not the message: past where it adds anything (by
	# its size) it is not drawn, and the words carry on alone.
	if label.visibility_range_end <= 0.0:
		plate.visibility_range_end = maxf(plate_min_range, size.x * plate_range_per_metre)
	plate.set_meta("fit_text", label.text)


## The shared hologram face: the game's own (`UiTheme`'s Rajdhani), opened
## up a little so words read from further off.
static func font() -> Font:
	if _font == null and ThemeDB.fallback_font != null:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.spacing_glyph = 1
	return _font


## How thick the outline is round words of `font_size`.
static func outline_of(font_size: int) -> int:
	return roundi(float(font_size) * outline_share)


## Draws the letters of `text` at `font_size` and their outlines into the
## font's own store (`fonts`: `font().get_rids()`), where a label finds them
## later. For a worker (`Look.letters`): a letter is slow only the first time
## it is drawn at a size.
static func draw_letters(fonts: Array[RID], text: String, font_size: int) -> bool:
	var server := TextServerManager.get_primary_interface()
	var drawn := {}
	for i in text.length():
		var letter := text.unicode_at(i)
		if drawn.has(letter) or letter < 33:
			continue
		drawn[letter] = true
		for face in fonts:
			if not server.font_has_char(face, letter):
				continue
			var glyph := server.font_get_glyph_index(face, font_size, letter, 0)
			server.font_render_glyph(face, Vector2i(font_size, 0), glyph)
			server.font_render_glyph(face, Vector2i(font_size, outline_of(font_size)), glyph)
			break
	return true


## The size of `label`'s words in metres, from its font (its bounding box
## is no use: a billboard's is grown to cover every turn).
static func words_size(label: Label3D) -> Vector2:
	var font := label.font if label.font != null else ThemeDB.fallback_font
	if font == null or label.text == "":
		return Vector2.ZERO
	var width := label.width if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
	var size := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, width, label.font_size)
	var lines := label.text.count("\n") + 1
	size.y += label.line_spacing * float(lines - 1)
	return size * label.pixel_size


## How far below a plate of `size` its projector sits: none over a
## body's head (a name tag), where the beam would run through them, or for
## a label that says so (meta "holo_beam" false).
static func beam_length(label: Label3D, size: Vector2) -> float:
	if not label.get_meta("holo_beam", true) or label.get_parent() is Actor:
		return 0.0
	return clampf(size.y * beam_share, 0.15, beam_max)


## Whether `label`'s words changed since its plate was last fitted.
static func needs_fit(label: Label3D) -> bool:
	var plate := label.get_node_or_null(PLATE_NAME)
	return plate != null and plate.get_meta("fit_text", "") != label.text


static func _add_plate(label: Label3D, colour: Color) -> void:
	var plate := MeshInstance3D.new()
	plate.name = PLATE_NAME
	var quad := QuadMesh.new()
	plate.mesh = quad
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Seen where and as far as its words are.
	plate.layers = label.layers
	plate.visibility_range_begin = label.visibility_range_begin
	plate.visibility_range_end = label.visibility_range_end
	plate.visibility_range_fade_mode = label.visibility_range_fade_mode
	plate.material_override = _material(label.billboard, label.no_depth_test, label.double_sided)
	var c := Color(colour.r / brightness, colour.g / brightness, colour.b / brightness, 1.0)
	plate.set_instance_shader_parameter("tint", c)
	# Darker (or clearer) glass than the rest, for a card read against clutter.
	if label.has_meta("holo_glass"):
		plate.set_instance_shader_parameter("glass", float(label.get_meta("holo_glass")))
	# The words draw over their own plate.
	plate.sorting_offset = -0.05
	label.render_priority = maxi(label.render_priority, 4 if label.no_depth_test else 1)
	label.outline_render_priority = maxi(label.outline_render_priority, 3 if label.no_depth_test else 0)
	label.add_child(plate)


static func _material(billboard: int, no_depth: bool, both_sides: bool) -> ShaderMaterial:
	var key := "%d_%d_%d" % [billboard, int(no_depth), int(both_sides)]
	if _materials.has(key):
		return _materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = _shader_for(billboard, no_depth, both_sides)
	# One drawn through everything covers other words behind it too.
	mat.render_priority = 2 if no_depth else -1
	_materials[key] = mat
	mat.set_shader_parameter("solid", GameSettings.glass(plate_glass))
	return mat


## Fits every plate's glass to the hologram opacity and contrast settings.
static func fit_glass() -> void:
	for mat: ShaderMaterial in _materials.values():
		mat.set_shader_parameter("solid", GameSettings.glass(plate_glass))


static func _shader_for(billboard: int, no_depth: bool, both_sides: bool) -> Shader:
	var modes := "unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled"
	modes += ", cull_disabled" if both_sides or billboard != BaseMaterial3D.BILLBOARD_DISABLED else ", cull_back"
	if no_depth:
		modes += ", depth_test_disabled"
	var vertex := ""
	if billboard == BaseMaterial3D.BILLBOARD_ENABLED:
		vertex = "\tMODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);\n"
	elif billboard == BaseMaterial3D.BILLBOARD_FIXED_Y:
		vertex = "\tMODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);\n"
	if vertex != "":
		# Keep the node's scale, as a Label3D's own billboard does: a label
		# under a scaled parent (a miniature on a table) has words drawn
		# small, and its plate and beam must shrink with them.
		vertex += "\tMODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));\n"
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode %s;

instance uniform vec4 tint : source_color = vec4(0.3, 0.85, 1.0, 1.0);
instance uniform vec2 plate_size = vec2(1.0, 0.4);
instance uniform float beam = 0.0;
instance uniform float glass = %.3f;
uniform float beam_glow = %.3f;
// How solid a plain plate is now; one with a glass of its own keeps in step.
uniform float solid = %.3f;

void vertex() {
%s}

void fragment() {
	// Measured from the quad's bottom left, in metres: the beam below, then
	// the plate itself.
	vec2 q = vec2(UV.x, 1.0 - UV.y) * vec2(plate_size.x, plate_size.y + beam);
	vec2 m = vec2(q.x, q.y - beam);
	float flicker = 0.92 + 0.08 * sin(TIME * 23.0 + MODEL_MATRIX[3].x * 3.1) * sin(TIME * 7.0 + MODEL_MATRIX[3].z);
	if (m.y < 0.0) {
		// The projection: a very faint fan of light from a point under the
		// plate up to its emitter edge, brightest where it meets the plate.
		float up = q.y / max(beam, 0.001);
		float half_w = mix(0.03, plate_size.x * 0.46, up);
		float across = abs(q.x - plate_size.x * 0.5) / half_w;
		float fan = (1.0 - smoothstep(0.6, 1.0, across)) * mix(0.35, 1.0, up * up);
		// Soft rays fanning out from the lens, drifting slowly.
		float streak = 0.85 + 0.15 * sin((q.x - plate_size.x * 0.5) / max(half_w, 0.03) * 9.0 - TIME * 0.8);
		// The lens itself: a small bright point where the fan starts.
		float lens = exp(-length(vec2(q.x - plate_size.x * 0.5, q.y)) * 40.0);
		ALBEDO = tint.rgb;
		ALPHA = clamp(fan * streak * flicker * beam_glow + lens * 0.9, 0.0, 1.0);
	} else {
		vec2 to_edge = min(m, plate_size - m);
		float edge = min(to_edge.x, to_edge.y);
		float px = max(fwidth(m.x), 0.0005);
		// Soft dark glass, so the words stand out against any sky.
		float dark = clamp(glass + solid - %.3f, 0.0, 1.0);
		float alpha = dark * smoothstep(0.0, 0.08, edge);
		// The more solid the glass, the less of its own light it shows.
		float lit = min(1.0, 0.25 / max(dark * dark, 0.01));
		vec3 colour = vec3(0.0, 0.02, 0.035) + tint.rgb * 0.08 * lit;
		// Light thrown up from the emitter, fading toward the top.
		float low = 1.0 - m.y / max(plate_size.y, 0.001);
		colour += tint.rgb * low * low * 0.12 * lit;
		// Fine scanlines in screen space, the same thickness near and far.
		float line = step(0.5, fract(FRAGCOORD.y * 0.333));
		colour += tint.rgb * 0.09 * line * lit;
		// A slow bright sweep up the plate.
		float sweep = fract(TIME * 0.18 - m.y / max(plate_size.y, 0.001));
		float band = smoothstep(0.0, 0.06, sweep) * (1.0 - smoothstep(0.06, 0.12, sweep));
		colour += tint.rgb * band * 0.16 * lit;
		// A thin frame, corner brackets and the lit emitter edge along the bottom.
		float frame = 1.0 - smoothstep(px, px * 2.5, edge);
		float corner = step(min(to_edge.x, to_edge.y), 0.02) * step(max(to_edge.x, to_edge.y), min(0.14, plate_size.y * 0.3));
		float emitter = (1.0 - smoothstep(0.0, 0.025, m.y)) * smoothstep(0.0, 0.12, to_edge.x);
		colour += tint.rgb * (frame * 0.35 + corner * 0.9 + emitter * 1.4) * flicker;
		ALBEDO = colour;
		ALPHA = max(alpha, max(frame * 0.35, max(corner, emitter)) * 0.9 * flicker);
	}
}
""" % [modes, plate_glass, beam_glow, plate_glass, vertex, plate_glass]
	return shader
