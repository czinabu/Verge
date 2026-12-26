extends RefCounted
## The player's settings, changed from the phone and kept in their own file so
## they never mix with the stash save. One shared copy, held in static vars:
## load with `const GameSettings := preload("res://core/settings/game_settings.gd")`
## and read `GameSettings.mouse_sensitivity` and so on.
##
## Only the local game reads these. A server never does, and nothing here
## changes how the simulation runs: they are about how the game looks, sounds
## and feels in your hands. (The melee side control lives in `Profile`, which
## already saves it.)

const SAVE_PATH := "user://settings.json"
const SafeFile := preload("res://core/account/safe_file.gd")
const GearShapes := preload("res://core/visual/gear_shapes.gd")
const SENSITIVITY_RANGE := Vector2(0.0005, 0.006)
const FOV_RANGE := Vector2(60.0, 110.0)
## How far behind the character the third-person camera sits, in meters.
const CAMERA_DISTANCE_RANGE := Vector2(1.2, 4.5)
## How far the first-person camera sits back from the face, in meters.
const EYE_PULLBACK_RANGE := Vector2(0.0, 0.25)
## Smoothing of jagged edges, cheapest first: [name on the phone, MSAA,
## screen-space pass]. SMAA (the default) smooths every edge in one cheap
## pass after the frame; MSAA on top of it draws the outlines of shapes
## sharper, at a cost, and leaves no depth for the edge ink to read, so the
## ink is off in those modes. TAA is left out on purpose: it smears fast
## motion.
const ANTI_ALIASING := [
	["Off", Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED],
	["Light (FXAA)", Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA],
	["Smooth (SMAA)", Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_SMAA],
	["Sharp edges (MSAA 2x + SMAA)", Viewport.MSAA_2X, Viewport.SCREEN_SPACE_AA_SMAA],
	["Best (MSAA 4x + SMAA)", Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_SMAA],
]
const ANTI_ALIASING_DEFAULT := 2
## How the sun's shadows are drawn, best first: [name on the phone, splits
## (0 for none), share of the world's own shadow reach, shadow map size].
## "High" is the world as it was made; the others are for a slower graphics
## card, since every shadow split draws everything in it once more.
const SHADOWS := [
	["High", 4, 1.0, 4096],
	["Medium", 2, 0.6, 4096],
	["Low", 2, 0.35, 2048],
	["Off", 0, 0.0, 2048],
]
## Drawing the 3D view smaller and sharpening it up to the screen (AMD FSR
## 1), cheapest last: [name on the phone, scale]. The phone, the HUD and
## text are always drawn at full size. "Auto" (scale 0) lets `AutoScale`
## pick the scale from how long the graphics card takes over a frame, so a
## laptop keeps its frame rate in a heavy fight and sharpens up in a quiet
## spot or on a small screen.
const RENDER_SCALE := [
	["Full", 1.0],
	["Quality (77%)", 0.77],
	["Balanced (67%)", 0.67],
	["Performance (50%)", 0.5],
	["Auto (keeps the frame rate)", 0.0],
]
const RENDER_SCALE_AUTO := 4
## The scales "Auto" steps between, sharpest first, and the one it starts on.
const AUTO_SCALES: Array[float] = [1.0, 0.85, 0.77, 0.67, 0.58, 0.5]
const AUTO_SCALE_START := 3
## The graphics card time a frame "Auto" aims under, in ms: a little under
## 60 frames a second, so the rest of the frame has room.
const AUTO_TARGET_MS := 14.0
## How far and in how much detail a world is drawn, best first: [name on the
## phone, share of the world's own view reach (`view_far_for`), how far small
## things are drawn (a share of `Look`'s size rule), how far anything bigger
## is drawn (0: as far as the camera sees), mesh detail (the main view's
## `mesh_lod_threshold`: lower keeps more of a model's detail further out)].
## "High" is each world as it was made; "Ultra" draws the small things
## nearly twice as far and keeps model detail longer; "Medium" and "Low" are
## for a slower graphics card. (Caleb's ask: a short view spoils it.)
const VIEW_DISTANCE := [
	["Ultra", 1.0, 1.8, 0.0, 0.4],
	["High", 1.0, 1.0, 0.0, 1.0],
	["Medium", 0.75, 0.75, 1200.0, 1.5],
	["Low", 0.5, 0.5, 700.0, 2.5],
]
const VIEW_DISTANCE_DEFAULT := 1
## One pick that sets every PERFORMANCE setting at once (and the edge
## smoothing), best first: [name on the phone, then a value for each of
## `GRAPHICS_KEYS` in order]. "High" is the defaults, the world as made;
## "Low" is for a laptop's built-in graphics; "Lowest" for the weakest
## machines. Changing any one of those settings by hand reads "Custom" (the
## last row, which sets nothing). A weak graphics card is spotted on the
## first launch and given a lower one (`detect_graphics`).
const GRAPHICS := [
	["High", 0, 0, 1, true, true, 2, true, true, 0, true, true, true],
	["Medium", 1, 1, 1, false, true, 2, true, true, 0, false, false, true],
	["Low (laptops)", 2, RENDER_SCALE_AUTO, 2, false, false, 1, true, false, 1, false, false, false],
	["Lowest", 3, 3, 3, false, false, 1, false, false, 2, false, false, false],
	["Custom"],
]
const GRAPHICS_KEYS := ["shadows", "render_scale", "view_distance", "ambient_occlusion", "ground_smoke",
		"anti_aliasing", "edge_ink", "bloom", "war_scenery", "bounce_light", "fine_smoke", "surface_detail"]
## How busy a world's far, view-only war is (Ashfront's scenery army, flak,
## low sky, the horde past the rim, the air's embers): [name on the phone,
## share of the action kept]. Everything of it keeps happening on every
## pick, only fewer at once, so a laptop still sees a war.
const WAR_SCENERY := [
	["Full", 1.0],
	["Thinned", 0.6],
	["Light", 0.35],
]
## The crosshair's palettes (`Crosshair.PALETTES`, same order): the game's
## own, and one that keeps enemies and key marks apart for red-green colour
## blindness.
const CROSSHAIR_COLORS := [["Standard"], ["Colour-blind friendly"]]
## How big words are read: [name on the phone, how much bigger]. The whole
## readout grows with its words (the visor's glass, the watch's card, the
## phone's card), so nothing runs into anything else.
const TEXT_SIZES := [["Standard", 1.0], ["Large", 1.15], ["Larger", 1.3], ["Largest", 1.45]]
## The colours that carry a meaning, for each kind of eye (`seen`): [name on
## the phone, danger (reds), warning (oranges), good (greens)]. Picked so
## all three and the systems cyan stay apart when seen without red-green or
## without blue-yellow sight (`tests/comfort_tests.gd` works it out).
const COLOR_VISION := [
	["Standard"],
	["Red-green friendly", Color(1.0, 0.28, 0.05), Color(1.0, 0.9, 0.35), Color(0.45, 0.6, 1.0)],
	["Blue-yellow friendly", Color(1.0, 0.1, 0.2), Color(1.0, 0.72, 0.3), Color(0.96, 0.98, 1.0)],
]
## How solid the dark glass behind a hologram's words is as the game was
## made (the watch's card): `holo_opacity` starts here.
const HOLO_OPACITY := 0.7
const GRAPHICS_HIGH := 0
const GRAPHICS_MEDIUM := 1
const GRAPHICS_LOW := 2
const GRAPHICS_LOWEST := 3
const GRAPHICS_CUSTOM := 4
## Built-in graphics strong enough for Medium rather than Low, by a piece of
## their name (lower case).
const STRONG_BUILT_IN := ["780m", "880m", "890m", "8060s", "8050s", "arc(tm) 140", "arc 140", "arc(tm) b3", "apple m"]
## Software renderers (no graphics card at all): Lowest.
const SOFTWARE_GPU := ["llvmpipe", "lavapipe", "swiftshader", "softpipe", "microsoft basic render"]

## Every setting, in the order the phone's Settings app shows it (Caleb's
## call: a new setting is one row here and its var below, never new code in
## the phone). Each row: "key" (the var and the save file's key), "tab" (one
## of `Phone.SETTINGS_TABS`), "section" (a heading drawn above the first row
## of each section), "kind" ("slider", "toggle" or "choice"), "label",
## "default", and by kind: a slider's "range", "step" and "format" (see
## `shown`), a choice's "choices" (rows whose first field is the name on the
## phone). "preview" marks a view setting whose slider lets the view go while
## dragged. A row whose "tab" is "" is kept and saved but never drawn on the
## phone: a "list" (of strings) or a "text".
const SCHEMA := [
	{"key": "mouse_sensitivity", "tab": "input", "kind": "slider", "label": "Mouse sensitivity",
			"default": 0.0022, "range": SENSITIVITY_RANGE, "step": 0.0001, "format": "sensitivity"},
	{"key": "invert_y", "tab": "input", "kind": "toggle", "label": "Invert mouse up and down", "default": false},
	{"key": "fullscreen", "tab": "view", "section": "DISPLAY", "kind": "toggle", "label": "Fullscreen",
			"default": false},
	{"key": "anti_aliasing", "tab": "view", "section": "DISPLAY", "kind": "choice", "label": "Smooth edges",
			"default": ANTI_ALIASING_DEFAULT, "choices": ANTI_ALIASING},
	{"key": "edge_ink", "tab": "view", "section": "DISPLAY", "kind": "toggle",
			"label": "Outline far shapes (not with MSAA)", "default": true},
	{"key": "text_size", "tab": "view", "section": "COMFORT", "kind": "choice", "label": "Text size",
			"default": 0, "choices": TEXT_SIZES},
	{"key": "high_contrast", "tab": "view", "section": "COMFORT", "kind": "toggle",
			"label": "High contrast words", "default": false},
	{"key": "holo_opacity", "tab": "view", "section": "COMFORT", "kind": "slider",
			"label": "Hologram opacity", "default": HOLO_OPACITY, "range": Vector2(0.4, 1.0), "step": 0.05,
			"format": "percent"},
	{"key": "color_vision", "tab": "view", "section": "COMFORT", "kind": "choice",
			"label": "Colour-blind colours", "default": 0, "choices": COLOR_VISION},
	{"key": "portal_flash", "tab": "view", "section": "COMFORT", "kind": "slider",
			"label": "Portal flash", "default": 1.0, "range": Vector2(0.0, 1.0), "step": 0.05,
			"format": "percent"},
	{"key": "graphics", "tab": "view", "section": "PERFORMANCE", "kind": "choice",
			"label": "Graphics quality (sets the rows below)", "default": GRAPHICS_HIGH, "choices": GRAPHICS},
	{"key": "shadows", "tab": "view", "section": "PERFORMANCE", "kind": "choice", "label": "Shadows",
			"default": 0, "choices": SHADOWS},
	{"key": "render_scale", "tab": "view", "section": "PERFORMANCE", "kind": "choice", "label": "Render scale",
			"default": 0, "choices": RENDER_SCALE},
	{"key": "view_distance", "tab": "view", "section": "PERFORMANCE", "kind": "choice", "label": "View distance",
			"default": VIEW_DISTANCE_DEFAULT, "choices": VIEW_DISTANCE},
	{"key": "ambient_occlusion", "tab": "view", "section": "PERFORMANCE", "kind": "toggle",
			"label": "Ambient occlusion", "default": true},
	{"key": "bounce_light", "tab": "view", "section": "PERFORMANCE", "kind": "toggle",
			"label": "Bounce light", "default": true},
	{"key": "ground_smoke", "tab": "view", "section": "PERFORMANCE", "kind": "toggle",
			"label": "Battle smoke over the ground", "default": true},
	{"key": "fine_smoke", "tab": "view", "section": "PERFORMANCE", "kind": "toggle",
			"label": "Fine smoke detail", "default": true},
	{"key": "surface_detail", "tab": "view", "section": "PERFORMANCE", "kind": "toggle",
			"label": "Fine surface detail", "default": true},
	{"key": "bloom", "tab": "view", "section": "PERFORMANCE", "kind": "toggle",
			"label": "Glow around bright lights", "default": true},
	# Read by Godot at start from `RENDER_THREAD_PATH` (`save` writes it), so
	# it holds from the next start.
	{"key": "render_thread", "tab": "view", "section": "PERFORMANCE", "kind": "toggle",
			"label": "Render on its own thread (after a restart)", "default": true},
	{"key": "war_scenery", "tab": "view", "section": "PERFORMANCE", "kind": "choice",
			"label": "Far battle scenery", "default": 0, "choices": WAR_SCENERY},
	{"key": "field_of_view", "tab": "view", "section": "CAMERA", "kind": "slider",
			"label": "Field of view, first person", "default": 80.0, "range": FOV_RANGE, "step": 1.0,
			"format": "whole", "preview": true},
	{"key": "field_of_view_third", "tab": "view", "section": "CAMERA", "kind": "slider",
			"label": "Field of view, third person", "default": 80.0, "range": FOV_RANGE, "step": 1.0,
			"format": "whole", "preview": true},
	{"key": "camera_distance", "tab": "view", "section": "CAMERA", "kind": "slider",
			"label": "Camera distance, third person", "default": 2.0, "range": CAMERA_DISTANCE_RANGE,
			"step": 0.1, "format": "metres", "preview": true},
	{"key": "eye_pullback", "tab": "view", "section": "CAMERA", "kind": "slider",
			"label": "Camera pulled back, first person", "default": 0.15, "range": EYE_PULLBACK_RANGE,
			"step": 0.01, "format": "centimetres", "preview": true},
	{"key": "flight_camera_motion", "tab": "view", "section": "CAMERA", "kind": "slider",
			"label": "Camera motion in flight, first person", "default": 1.0, "range": Vector2(0.0, 1.0),
			"step": 0.05, "format": "percent"},
	{"key": "head_bob", "tab": "view", "section": "CAMERA", "kind": "slider",
			"label": "Head bob and landing nod, first person", "default": 0.0, "range": Vector2(0.0, 1.0),
			"step": 0.05, "format": "percent"},
	{"key": "flight_hologram", "tab": "view", "section": "CAMERA", "kind": "toggle",
			"label": "Flight hologram from the watch, first person", "default": true},
	{"key": "flight_cue", "tab": "view", "section": "CAMERA", "kind": "toggle",
			"label": "Flight timing mark in the helmet", "default": true},
	{"key": "show_nameplates", "tab": "view", "section": "CAMERA", "kind": "toggle",
			"label": "Names over other players", "default": true},
	{"key": "crosshair_size", "tab": "view", "section": "CROSSHAIR", "kind": "slider",
			"label": "Crosshair size", "default": 1.0, "range": Vector2(0.6, 1.6), "step": 0.05,
			"format": "percent"},
	{"key": "crosshair_opacity", "tab": "view", "section": "CROSSHAIR", "kind": "slider",
			"label": "Crosshair opacity", "default": 1.0, "range": Vector2(0.3, 1.0), "step": 0.05,
			"format": "percent"},
	{"key": "crosshair_dot_only", "tab": "view", "section": "CROSSHAIR", "kind": "toggle",
			"label": "Crosshair: centre dot only", "default": false},
	{"key": "crosshair_colors", "tab": "view", "section": "CROSSHAIR", "kind": "choice",
			"label": "Crosshair colours", "default": 0, "choices": CROSSHAIR_COLORS},
	{"key": "master_volume", "tab": "system", "kind": "slider", "label": "Volume", "default": 0.8,
			"range": Vector2(0.0, 1.0), "step": 0.05, "format": "percent"},
	{"key": "music_volume", "tab": "system", "kind": "slider", "label": "Music", "default": 0.8,
			"range": Vector2(0.0, 1.0), "step": 0.05, "format": "percent"},
	# Read by `CrashReport` (core/report/crash_report.gd) from the saved file
	# before each report, so turning it off holds from the next report on.
	{"key": "crash_reports", "tab": "system", "kind": "toggle",
			"label": "Send crash reports to the developers (nothing personal)", "default": true},
	# Kept but not on a Settings tab ("tab" ""): the watch's mission log.
	{"key": "untracked", "tab": "", "kind": "list", "default": []},
	{"key": "main_mission", "tab": "", "kind": "text", "default": ""},
	# The graphics card `detect_graphics` last looked at ("" before the first).
	{"key": "graphics_card", "tab": "", "kind": "text", "default": ""},
	# Keys rebound on Settings › Input, only those that differ from
	# `InputSetup`'s defaults, one "action=k:<physical key>" or
	# "action=m:<mouse button>" per binding (`rebind`).
	{"key": "key_binds", "tab": "", "kind": "list", "default": []},
]

## Tests turn this off so they never touch a real settings file.
static var persist := true
## The "Auto" render scale's node while it runs (`AutoScale`).
static var _auto: Node
## The values, by `SCHEMA` key. The typed vars below read and write here.
static var _values := {}
static var _loaded := false

static var mouse_sensitivity: float:
	get: return _values["mouse_sensitivity"]
	set(v): _values["mouse_sensitivity"] = v
static var invert_y: bool:
	get: return _values["invert_y"]
	set(v): _values["invert_y"] = v
## The crosshair (`core/ui/crosshair.gd`): its shapes' size (never the
## spread's gap), opacity, the centre dot alone, and its palette.
static var crosshair_size: float:
	get: return _values["crosshair_size"]
	set(v): _values["crosshair_size"] = v
static var crosshair_opacity: float:
	get: return _values["crosshair_opacity"]
	set(v): _values["crosshair_opacity"] = v
static var crosshair_dot_only: bool:
	get: return _values["crosshair_dot_only"]
	set(v): _values["crosshair_dot_only"] = v
static var crosshair_colors: int:
	get: return _values["crosshair_colors"]
	set(v): _values["crosshair_colors"] = v
## Comfort: how big words are (an index into `TEXT_SIZES`, read through
## `text_share`), words on darker backing, how solid holograms are (read
## through `glass`), the colours that carry a meaning (an index into
## `COLOR_VISION`, read through `seen`) and how bright a portal's flash is.
static var text_size: int:
	get: return _values["text_size"]
	set(v): _values["text_size"] = v
static var high_contrast: bool:
	get: return _values["high_contrast"]
	set(v): _values["high_contrast"] = v
static var holo_opacity: float:
	get: return _values["holo_opacity"]
	set(v): _values["holo_opacity"] = v
static var color_vision: int:
	get: return _values["color_vision"]
	set(v): _values["color_vision"] = v
static var portal_flash: float:
	get: return _values["portal_flash"]
	set(v): _values["portal_flash"] = v


## How much bigger than made words are drawn (`TEXT_SIZES`).
static func text_share() -> float:
	return TEXT_SIZES[clampi(text_size, 0, TEXT_SIZES.size() - 1)][1]


## How solid a hologram's dark glass is drawn that was made `alpha` solid:
## all as made at `HOLO_OPACITY`, clearer under it, up to solid at 1. High
## contrast never lets it be clear.
static func glass(alpha: float) -> float:
	var out := alpha * holo_opacity / HOLO_OPACITY if holo_opacity <= HOLO_OPACITY \
			else lerpf(alpha, 1.0, (holo_opacity - HOLO_OPACITY) / (1.0 - HOLO_OPACITY))
	return maxf(out, 0.92) if high_contrast else clampf(out, 0.0, 1.0)


## `color` as this player's eyes tell it from the others (`COLOR_VISION`):
## a red, an orange or a green that means something takes the picked set's
## colour for it, as solid as it was; anything else is left alone. For
## marks and warnings only, never for how the world itself looks.
static func seen(color: Color) -> Color:
	var row: Array = COLOR_VISION[clampi(color_vision, 0, COLOR_VISION.size() - 1)]
	if row.size() < 4 or color.s < 0.3:
		return color
	var hue := color.h * 360.0
	if hue < 18.0 or hue > 335.0:
		return Color(row[1], color.a)
	if hue < 40.0:
		return Color(row[2], color.a)
	if hue > 80.0 and hue < 165.0:
		return Color(row[3], color.a)
	return color


## Field of view in first person, and in third person. Each applies only while
## that view is active. (The first-person one keeps the old saved key.)
static var field_of_view: float:
	get: return _values["field_of_view"]
	set(v): _values["field_of_view"] = v
static var field_of_view_third: float:
	get: return _values["field_of_view_third"]
	set(v): _values["field_of_view_third"] = v
## How far behind the character the third-person camera sits, in meters.
static var camera_distance: float:
	get: return _values["camera_distance"]
	set(v): _values["camera_distance"] = v
## How far the first-person camera sits back from the face, in meters.
static var eye_pullback: float:
	get: return _values["eye_pullback"]
	set(v): _values["eye_pullback"] = v
## 0 to 1, applied to the master audio bus.
static var master_volume: float:
	get: return _values["master_volume"]
	set(v): _values["master_volume"] = v
## 0 to 1, applied to the music's own bus (`MUSIC_BUS`), under the volume.
static var music_volume: float:
	get: return _values["music_volume"]
	set(v): _values["music_volume"] = v
## Whether errors and crashes are reported (`CrashReport`), on unless the
## player turns it off.
static var crash_reports: bool:
	get: return _values.get("crash_reports", true)
	set(v): _values["crash_reports"] = v
static var fullscreen: bool:
	get: return _values["fullscreen"]
	set(v): _values["fullscreen"] = v
## How much the first-person view moves with flight (`PlayerController`'s
## flight motion: rolling with the wings' bank and a skate's carve, a
## boost's rumble), 0 for none.
static var flight_camera_motion: float:
	get: return _values.get("flight_camera_motion", 1.0)
	set(v): _values["flight_camera_motion"] = v
## How much first person's walking head bob and landing nod show, 0 for
## none, the default: the view holds still against the carried gun and watch
## on the run (`camera_tests`) until a player asks for the bob
## (`PlayerController._update_walk_bob`).
static var head_bob: float:
	get: return _values.get("head_bob", 0.0)
	set(v): _values["head_bob"] = v
## The small hologram of yourself the watch throws while you fly in first
## person (`FlightHolo`).
static var flight_hologram: bool:
	get: return _values.get("flight_hologram", true)
	set(v): _values["flight_hologram"] = v
## The helmet's small mark for a flying technique's moment (`FlightCue`), both views.
static var flight_cue: bool:
	get: return _values.get("flight_cue", true)
	set(v): _values["flight_cue"] = v
static var show_nameplates: bool:
	get: return _values["show_nameplates"]
	set(v): _values["show_nameplates"] = v
## An index into `ANTI_ALIASING`.
static var anti_aliasing: int:
	get: return _values["anti_aliasing"]
	set(v): _values["anti_aliasing"] = v
## A thin dark outline on far shapes out in a world (`Look.edge_ink`), so
## they read against the haze. Not drawn in the MSAA modes (`ink_shown`).
static var edge_ink: bool:
	get: return _values["edge_ink"]
	set(v): _values["edge_ink"] = v
## Godot's renderer on a thread of its own (`--render-thread separate`):
## the frame's drawing is handed over and the game goes on with the next
## tick (on Caleb's PC, 17.5 fps to 22 in the 120-bot bench, and a tenth
## of the frames over 50 ms). Godot still calls it experimental, so it can
## be switched off. Takes hold at the next start: Godot reads it from
## `RENDER_THREAD_PATH`, the project's settings override
## (`application/config/project_settings_override`), which `save` writes.
## `--render-thread safe` on the command line also turns it off.
static var render_thread: bool:
	get: return _values["render_thread"]
	set(v): _values["render_thread"] = v
## The file Godot reads its render thread setting from at start.
const RENDER_THREAD_PATH := "user://render_thread.cfg"
## The project setting that turns it on: for the shipped game only (an
## export template, Godot's "template" feature). A run of the editor's
## program (tests, benches, dev runs; pass `--render-thread separate` to
## try it there) and the dedicated server ("dedicated_server", listed
## first so it wins) keep one thread: headless, Godot's stand-in renderer
## is not safe on a thread of its own (hundreds of errors a test run).
const RENDER_THREAD_KEY := "driver/threads/thread_model.template"
## Godot's thread models (`rendering/driver/threads/thread_model`).
const THREAD_SAFE := 1
const THREAD_SEPARATE := 2
## An index into `SHADOWS`.
static var shadows: int:
	get: return _values["shadows"]
	set(v): _values["shadows"] = v
## An index into `RENDER_SCALE`.
static var render_scale: int:
	get: return _values["render_scale"]
	set(v): _values["render_scale"] = v
## Ambient occlusion (the soft shade in corners and under things).
static var ambient_occlusion: bool:
	get: return _values["ambient_occlusion"]
	set(v): _values["ambient_occlusion"] = v
## Light bounced off lit surfaces into the shade beside them (screen-space
## indirect light, `Look.bounce`): a sunlit wall warms the ground at its
## foot, a lamp tints the room. Costs about what ambient occlusion does, so
## only High has it.
static var bounce_light: bool:
	get: return _values["bounce_light"]
	set(v): _values["bounce_light"] = v
## Low battle smoke over the ground where a planet has some
## (`PlanetType.smoke`, `Planet.GroundSmoke`): volumetric fog, so it costs
## frame time and can be switched off.
static var ground_smoke: bool:
	get: return _values["ground_smoke"]
	set(v): _values["ground_smoke"] = v
## The battle smoke worked out on a finer grid (`FINE_SMOKE_GRID` instead
## of Godot's 64 by 64): sharp edges to its banks and shafts of light
## through it, not soft blotches, at a cost only High pays.
static var fine_smoke: bool:
	get: return _values["fine_smoke"]
	set(v): _values["fine_smoke"] = v
## Worn and woven textures on armor, helmets and packs
## (`GearShapes.FINISHES`); off, they keep their flat colours.
static var surface_detail: bool:
	get: return _values["surface_detail"]
	set(v): _values["surface_detail"] = v
## The fog grid's cells across and deep with `fine_smoke`, and without.
const FINE_SMOKE_GRID := Vector2i(160, 128)
const PLAIN_SMOKE_GRID := Vector2i(64, 64)
## The soft glow around bright and glowing things (the atmosphere's glow,
## `Look.atmosphere`): a few blurred copies of the frame, so a weak
## graphics card can do without.
static var bloom: bool:
	get: return _values["bloom"]
	set(v): _values["bloom"] = v
## An index into `WAR_SCENERY`.
static var war_scenery: int:
	get: return _values["war_scenery"]
	set(v): _values["war_scenery"] = v


## The share of the far, view-only war kept on this machine (`WAR_SCENERY`):
## 1 on Full. Read by the scenery each time it decides how much to show, so
## a change on the phone takes at once.
static func war_share() -> float:
	if not _values.has("war_scenery"):
		return 1.0
	return float(WAR_SCENERY[clampi(war_scenery, 0, WAR_SCENERY.size() - 1)][1])
## The watch's mission log: what the player took off the visor's objective
## block (a contract's id, or `TOUR_KEY` for the new player's tour). Every
## mission is tracked until it is picked off. View only.
static var untracked: Array[String]:
	get: return _values["untracked"]
	set(v): _values["untracked"] = v
## The keys rebound on Settings › Input (`rebind`, `apply_bindings`).
static var key_binds: Array[String]:
	get: return _values["key_binds"]
const TOUR_KEY := "tour"
## The one mission pinned as the main one (a key as in `untracked`, "" for
## none): listed first and lit on the visor. View only.
static var main_mission: String:
	get: return _values["main_mission"]
	set(v): _values["main_mission"] = v
## An index into `GRAPHICS`: the pick that set the PERFORMANCE rows, or
## `GRAPHICS_CUSTOM` once one of them was changed by hand.
static var graphics: int:
	get: return _values["graphics"]
	set(v): _values["graphics"] = v
## The name of the graphics card `detect_graphics` looked at, so it looks
## only once.
static var graphics_card: String:
	get: return _values["graphics_card"]
	set(v): _values["graphics_card"] = v
## An index into `VIEW_DISTANCE`.
static var view_distance: int:
	get: return _values["view_distance"]
	set(v): _values["view_distance"] = v


static func _static_init() -> void:
	reset()


## Loads once and applies. Safe to call any number of times.
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	load_settings()
	detect_graphics()
	apply()
	# Once more after the first frame: a window still being shown at start
	# can drop the mode set before it, leaving it the other way round from
	# the setting.
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.process_frame.connect(apply_window, CONNECT_ONE_SHOT)
		tree.process_frame.connect(fit_window_to_screen, CONNECT_ONE_SHOT)


static func reset() -> void:
	for row: Dictionary in SCHEMA:
		if row["kind"] == "list":
			var list: Array[String] = []
			_values[row["key"]] = list
		else:
			_values[row["key"]] = row["default"]


## The `SCHEMA` row for a key, or an empty one.
static func row_of(key: String) -> Dictionary:
	for row: Dictionary in SCHEMA:
		if row["key"] == key:
			return row
	return {}


## The rows one Settings tab shows, in order.
static func rows_in(tab: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in SCHEMA:
		if row["tab"] == tab:
			out.append(row)
	return out


## What a setting is now, as the phone shows it. Fullscreen is read off the
## window itself (`window_is_full`).
static func value_of(key: String) -> Variant:
	if key == "fullscreen":
		return window_is_full()
	return _values.get(key)


## A slider's value as the phone writes it beside the slider, by the row's
## "format".
static func shown(row: Dictionary, value: float) -> String:
	match row.get("format", ""):
		"sensitivity":
			return "%.1f" % (value * 1000.0)
		"whole":
			return "%d" % roundi(value)
		"metres":
			return "%.1f m" % value
		"centimetres":
			return "%d cm" % roundi(value * 100.0)
		"percent":
			return "%d%%" % roundi(value * 100.0)
	return "%.2f" % value


static func set_value(key: String, value: Variant) -> void:
	var row := row_of(key)
	if row.is_empty():
		return
	match row["kind"]:
		"slider":
			var range_: Vector2 = row["range"]
			_values[key] = clampf(float(value), range_.x, range_.y)
		"toggle":
			_values[key] = bool(value)
		"choice":
			_values[key] = clampi(int(value), 0, (row["choices"] as Array).size() - 1)
		"text":
			_values[key] = str(value)
		"list":
			var list: Array[String] = []
			if value is Array:
				for each: Variant in value:
					if str(each) != "" and str(each) not in list:
						list.append(str(each))
			_values[key] = list
	if key == "key_binds":
		apply_bindings()
	elif key == "graphics":
		_use_graphics(graphics)
	elif key in GRAPHICS_KEYS:
		_values["graphics"] = graphics_matching()
	apply()
	save()


## Sets every one of `GRAPHICS_KEYS` from the `GRAPHICS` row `pick` (not
## "Custom", which sets nothing).
static func _use_graphics(pick: int) -> void:
	var row: Array = GRAPHICS[pick]
	if row.size() < GRAPHICS_KEYS.size() + 1:
		return
	for i: int in GRAPHICS_KEYS.size():
		_values[GRAPHICS_KEYS[i]] = row[i + 1]
	_values["graphics"] = pick


## The `GRAPHICS` row the settings are on now, or `GRAPHICS_CUSTOM`.
static func graphics_matching() -> int:
	for pick: int in GRAPHICS.size():
		var row: Array = GRAPHICS[pick]
		if row.size() < GRAPHICS_KEYS.size() + 1:
			continue
		var same := true
		for i: int in GRAPHICS_KEYS.size():
			if _values[GRAPHICS_KEYS[i]] != row[i + 1]:
				same = false
				break
		if same:
			return pick
	return GRAPHICS_CUSTOM


## The `GRAPHICS` pick for a graphics card, from what Godot says of it
## (`RenderingServer.get_video_adapter_type` and `_name`) and whether the
## game is drawing with the full Vulkan renderer (`full_renderer`; false on
## the OpenGL fallback a card with no Vulkan gets). A laptop's built-in
## graphics gets Low (the strongest of them Medium), a software renderer
## Lowest, and a separate card High.
static func graphics_for(device_type: int, card: String, full_renderer := true) -> int:
	var lower := card.to_lower()
	for each: String in SOFTWARE_GPU:
		if lower.contains(each):
			return GRAPHICS_LOWEST
	if device_type == RenderingDevice.DEVICE_TYPE_CPU:
		return GRAPHICS_LOWEST
	if not full_renderer:
		return GRAPHICS_LOW
	match device_type:
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return GRAPHICS_HIGH
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			for each: String in STRONG_BUILT_IN:
				if lower.contains(each):
					return GRAPHICS_MEDIUM
			return GRAPHICS_LOW
	return GRAPHICS_MEDIUM


## On the first launch on a graphics card (`graphics_card` is the last one
## looked at), picks the `GRAPHICS` row for it (`graphics_for`), so a laptop
## starts on settings it can run. It only lowers the defaults: settings the
## player chose by hand are kept. Nothing with no window.
static func detect_graphics() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var card := RenderingServer.get_video_adapter_name()
	if card == "" or card == graphics_card:
		return
	var full := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	var pick := graphics_for(RenderingServer.get_video_adapter_type(), card, full)
	_values["graphics_card"] = card
	if graphics_matching() == GRAPHICS_HIGH and pick != GRAPHICS_HIGH:
		_use_graphics(pick)
		print("GameSettings: %s, starting on %s graphics" % [card, GRAPHICS[pick][0]])
	save()


static func to_dict() -> Dictionary:
	return _values.duplicate(true)


## Pushes the settings that live outside the game's own nodes: volume, the
## window and how the main view is drawn. Does nothing to the window when
## there is none.
static func apply() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.0001)))
		AudioServer.set_bus_mute(bus, master_volume <= 0.001)
	var music := music_bus()
	AudioServer.set_bus_volume_db(music, linear_to_db(maxf(music_volume, 0.0001)))
	AudioServer.set_bus_mute(music, music_volume <= 0.001)
	if DisplayServer.get_name() == "headless":
		return
	apply_graphics()
	apply_window()


## The bus the music plays on (`Sfx.music`), so it has its own volume.
const MUSIC_BUS := "Music"


## The music's bus (`MUSIC_BUS`), made under the master bus the first
## time it is asked for, so the music has a volume of its own.
static func music_bus() -> int:
	var bus := AudioServer.get_bus_index(MUSIC_BUS)
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, MUSIC_BUS)
		AudioServer.set_bus_send(bus, &"Master")
	return bus


## Whether the game's window is fullscreen now, read from the window
## itself (Caleb's report: the switch read the other way round when the
## window and the saved setting disagreed). With no window, the setting.
static func window_is_full() -> bool:
	if DisplayServer.get_name() == "headless":
		return fullscreen
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## Puts the window in the mode the setting asks for, whatever it is in now.
static func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if window_is_full() != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen
				else DisplayServer.WINDOW_MODE_WINDOWED)


## A window bigger than the screen it opens on (the game asks for 1600x900,
## more than many laptop screens) is shrunk to fit and put in the middle.
static func fit_window_to_screen() -> void:
	if DisplayServer.get_name() == "headless" or window_is_full():
		return
	var screen := DisplayServer.window_get_current_screen()
	var room := DisplayServer.screen_get_usable_rect(screen)
	if room.size.x <= 0 or room.size.y <= 0:
		return
	var size := DisplayServer.window_get_size()
	var fitted := window_fit(size, room.size)
	if fitted == size:
		return
	DisplayServer.window_set_size(fitted)
	DisplayServer.window_set_position(room.position + (room.size - fitted) / 2)


## A window of `size` shrunk, keeping its shape, to fit in `room` with a
## margin for the window's frame; the same size when it already fits.
static func window_fit(size: Vector2i, room: Vector2i) -> Vector2i:
	if size.x <= room.x and size.y <= room.y:
		return size
	var share := minf(room.x * 0.92 / size.x, room.y * 0.88 / size.y)
	return Vector2i(floori(size.x * share), floori(size.y * share))


## Sets the main view's edge smoothing and render scale (only the main
## view: the scope's and the mirror's small pictures keep their own), shows
## or hides the edge ink on far shapes, and fits every world's sun and
## atmosphere to the shadow and ambient occlusion settings.
static func apply_graphics() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var mode: Array = ANTI_ALIASING[anti_aliasing]
	# The OpenGL fallback (a card with no Vulkan) has neither the screen-space
	# smoothing nor FSR: it keeps MSAA and scales plainly.
	var full := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	tree.root.msaa_3d = mode[1]
	tree.root.screen_space_aa = mode[2] if full else Viewport.SCREEN_SPACE_AA_DISABLED
	if render_scale == RENDER_SCALE_AUTO:
		if not is_instance_valid(_auto):
			_auto = AutoScale.new()
			tree.root.add_child.call_deferred(_auto)
			AutoScale.set_scale(tree.root, AUTO_SCALES[AUTO_SCALE_START])
	else:
		if is_instance_valid(_auto):
			_auto.queue_free()
		_auto = null
		AutoScale.set_scale(tree.root, RENDER_SCALE[render_scale][1])
	for ink: Node in tree.get_nodes_in_group("edge_ink"):
		(ink as Node3D).visible = ink_shown()
	RenderingServer.directional_shadow_atlas_set_size(SHADOWS[shadows][3], true)
	for sun: Node in tree.get_nodes_in_group(SUN_GROUP):
		fit_sun(sun as DirectionalLight3D)
	for atmosphere: Node in tree.get_nodes_in_group(ATMOSPHERE_GROUP):
		fit_atmosphere(atmosphere as WorldEnvironment)
	for smoke: Node in tree.get_nodes_in_group("ground_smoke"):
		smoke.call("show_smoke", ground_smoke)
	var grid := FINE_SMOKE_GRID if fine_smoke else PLAIN_SMOKE_GRID
	RenderingServer.environment_set_volumetric_fog_volume_size(grid.x, grid.y)
	GearShapes.set_detail(surface_detail)
	Look.set_gear_detail(surface_detail)
	SurfaceDetail.fit(tree)
	HoloText.fit_glass()
	tree.root.mesh_lod_threshold = VIEW_DISTANCE[view_distance][4]
	for map: Node in tree.get_nodes_in_group(DRAWN_MAP_GROUP):
		Look.fit_draw_distance(map as Node3D)


## "Auto" render scale (`RENDER_SCALE_AUTO`): a node on the window's root
## while it is picked. It times the graphics card's work on the main view
## and every `WINDOW` seconds moves the scale a step (`next_step`). Each
## change rebuilds the view's buffers, a small hitch, so after one it waits
## `SETTLE` seconds and ignores that stretch. View only: nothing here
## touches the game, and first and third person are drawn alike.
class AutoScale extends Node:
	const NODE_NAME := "AutoRenderScale"
	const WINDOW := 1.5
	const SETTLE := 2.0
	var step := AUTO_SCALE_START
	var _time := 0.0
	var _gpu := 0.0
	var _frames := 0
	var _wait := SETTLE

	## Draws the main view's 3D at `scale` of the window, sharpened up with FSR
	## (plainly scaled on the OpenGL fallback, which has no FSR).
	static func set_scale(view: Viewport, scale: float) -> void:
		var full := RenderingServer.get_current_rendering_method() != "gl_compatibility"
		view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if scale < 1.0 and full else Viewport.SCALING_3D_MODE_BILINEAR
		view.scaling_3d_scale = scale

	## The `AUTO_SCALES` step "Auto" moves to from step `at`, after a stretch
	## whose frames took the graphics card `gpu_ms` on average: a step smaller
	## when over `AUTO_TARGET_MS` (two when far over), a step sharper when the
	## sharper step's pixels would still fit well under it (the cost taken as
	## growing with the pixels drawn, which overstates it), else the same.
	static func next_step(at: int, gpu_ms: float) -> int:
		var last := AUTO_SCALES.size() - 1
		if gpu_ms <= 0.0:
			return at
		if gpu_ms > AUTO_TARGET_MS * 1.4:
			return mini(at + 2, last)
		if gpu_ms > AUTO_TARGET_MS:
			return mini(at + 1, last)
		if at > 0:
			var grow := pow(AUTO_SCALES[at - 1] / AUTO_SCALES[at], 2.0)
			if gpu_ms * grow < AUTO_TARGET_MS * 0.85:
				return at - 1
		return at

	## The card's time is read one frame in this many (`_skip` counts).
	const SAMPLE_EVERY := 8
	var _skip := 0

	func _init() -> void:
		name = NODE_NAME
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _ready() -> void:
		if DisplayServer.get_name() == "headless":
			set_process(false)
			return
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)

	func _process(delta: float) -> void:
		# Under the lane between places the view draws no world
		# (`Main._draw_place`): a time of next to nothing there would sharpen
		# the picture just before a heavy place comes into view.
		if get_viewport().disable_3d:
			_time = 0.0
			_gpu = 0.0
			_frames = 0
			_wait = SETTLE
			return
		if _wait > 0.0:
			_wait -= delta
			return
		# Read one frame in `SAMPLE_EVERY`: with the renderer on its own
		# thread (`render_thread`) every read waits for it to catch up.
		_skip = (_skip + 1) % SAMPLE_EVERY
		if _skip != 0:
			_time += delta
			return
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		# No timing from the card (the OpenGL fallback gives none): the scale
		# it started on stays.
		if gpu <= 0.0:
			return
		_gpu += gpu
		_frames += 1
		_time += delta
		if _time < WINDOW:
			return
		var next := next_step(step, _gpu / maxi(_frames, 1))
		_time = 0.0
		_gpu = 0.0
		_frames = 0
		if next == step:
			return
		step = next
		set_scale(get_viewport(), AUTO_SCALES[step])
		_wait = SETTLE


## A world's sun and atmosphere (`Look.atmosphere`) are in these groups, so
## a changed setting reaches the world already standing.
const SUN_GROUP := "world_sun"
const ATMOSPHERE_GROUP := "world_atmosphere"


## Fits a world's sun to the shadow setting. `reach` is how far the world
## itself draws its shadows (kept on the sun for later changes); without one
## the sun keeps the reach it was given last.
static func fit_sun(sun: DirectionalLight3D, reach := -1.0) -> void:
	if sun == null:
		return
	if reach > 0.0:
		sun.set_meta("shadow_reach", reach)
	var own: float = sun.get_meta("shadow_reach", sun.directional_shadow_max_distance)
	var pick: Array = SHADOWS[shadows]
	sun.shadow_enabled = int(pick[1]) > 0
	if int(pick[1]) > 0:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(pick[1]) >= 4 \
				else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = own * float(pick[2])


## Fits a world's atmosphere to the ambient occlusion and bounce light
## settings.
static func fit_atmosphere(atmosphere: WorldEnvironment) -> void:
	if atmosphere == null or atmosphere.environment == null:
		return
	atmosphere.environment.ssao_enabled = ambient_occlusion
	atmosphere.environment.ssil_enabled = bounce_light
	atmosphere.environment.glow_enabled = bloom


## A map whose props `Look` gave a draw distance (`Look._limit_draw_distance`)
## is in this group, so a changed View distance reaches it at once.
const DRAWN_MAP_GROUP := "drawn_map"


## How far the player's view draws in a world that asks for `world_far`
## metres (its "view_far" or its planet's "horizon_far" meta), never under
## `floor`, at the View distance setting.
static func view_far_for(world_far: float, floor: float) -> float:
	return maxf(floor, world_far * float(VIEW_DISTANCE[view_distance][1]))


## How far small things are drawn, as a share of how `Look` would draw them.
static func detail_reach() -> float:
	return float(VIEW_DISTANCE[view_distance][2])


## How far anything too big for `detail_reach` is drawn: 0 for as far as
## the camera sees.
static func big_reach() -> float:
	return float(VIEW_DISTANCE[view_distance][3])


## Whether mission `key` shows in the visor's objective block.
static func is_tracked(key: String) -> bool:
	return key not in untracked


## Tracks mission `key` again, or takes it off the visor (the watch's
## mission log). Returns whether it is tracked now. A mission taken off is
## no longer the main one.
static func toggle_tracked(key: String) -> bool:
	var keys := untracked.duplicate()
	if key in keys:
		keys.erase(key)
	else:
		keys.append(key)
		if main_mission == key:
			set_value("main_mission", "")
	set_value("untracked", keys)
	return is_tracked(key)


## Where mission `key` stands on the visor: "main", "on" or "off".
static func mission_state(key: String) -> String:
	if not is_tracked(key):
		return "off"
	return "main" if key == main_mission else "on"


## A click on a mission in the watch's mission log: on the visor, it becomes
## the main one; the main one is taken off the visor; one off it goes back
## on. Returns the new state.
static func cycle_mission(key: String) -> String:
	match mission_state(key):
		"on":
			set_value("main_mission", key)
		"main":
			toggle_tracked(key)
		_:
			toggle_tracked(key)
	return mission_state(key)


## Whether the edge ink is drawn: switched on, and no MSAA, which leaves the
## ink no depth to read.
static func ink_shown() -> bool:
	return edge_ink and ANTI_ALIASING[anti_aliasing][1] == Viewport.MSAA_DISABLED


static func save() -> void:
	if not persist:
		return
	# Whole or not at all, so a crash mid-save keeps the old settings.
	if not SafeFile.write(SAVE_PATH, JSON.stringify(to_dict(), "\t")):
		push_warning("GameSettings: could not write %s" % SAVE_PATH)
	save_render_thread()


## Writes the render thread setting where Godot reads it at start
## (`RENDER_THREAD_PATH`).
static func save_render_thread() -> void:
	if not persist:
		return
	var text := render_thread_override(render_thread)
	if FileAccess.file_exists(RENDER_THREAD_PATH) and FileAccess.get_file_as_string(RENDER_THREAD_PATH) == text:
		return
	if not SafeFile.write(RENDER_THREAD_PATH, text):
		push_warning("GameSettings: could not write %s" % RENDER_THREAD_PATH)


## The settings override that picks the render thread: on, or Godot's
## usual one thread for the game and the renderer.
static func render_thread_override(on: bool) -> String:
	return "[rendering]\n\n%s=%d\n" % [RENDER_THREAD_KEY, THREAD_SEPARATE if on else THREAD_SAFE]


static func load_settings() -> void:
	if not persist or not SafeFile.exists(SAVE_PATH):
		return
	var data: Variant = SafeFile.read_json(SAVE_PATH)
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("GameSettings: %s is unreadable, using defaults" % SAVE_PATH)
		return
	use_saved(data)


## Takes the settings in `data` (as saved), without saving them again.
static func use_saved(data: Dictionary) -> void:
	var was_persisting := persist
	persist = false
	for key: String in to_dict():
		if data.has(key):
			set_value(key, data[key])
	# A saved Graphics quality pick (not Custom) takes the pick's rows as
	# they are now, so a player on Low gets what Low became since.
	var pick := int(data.get("graphics", GRAPHICS_CUSTOM))
	if pick >= 0 and pick < GRAPHICS_CUSTOM:
		_use_graphics(pick)
	persist = was_persisting


# ------------------------------------------------------------- key binds ----

const InputSetupScript := preload("res://core/input_setup.gd")


## Puts every `InputSetup` action back to its defaults, then lays the
## rebound keys (`key_binds`) over them.
static func apply_bindings() -> void:
	var saved := {}
	for entry: String in _values.get("key_binds", []):
		var parts := entry.split("=")
		if parts.size() != 2:
			continue
		var event := _bind_event(parts[1])
		if event != null:
			if not saved.has(parts[0]):
				saved[parts[0]] = []
			saved[parts[0]].append(event)
	for action: String in InputSetupScript.actions():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		for event: InputEvent in saved.get(action, InputSetupScript.default_events(action)):
			InputMap.action_add_event(action, event)


## Binds `event` (a key or a mouse button) to `action` in place of its
## binding of that kind. An action already on it gets `action`'s old one,
## so no two actions ever share a key. Saved at once. Returns the action
## that was on that key and was swapped over ("" when none was).
static func rebind(action: String, event: InputEvent) -> String:
	var code := bind_code(event)
	if code == "" or action not in InputSetupScript.actions():
		return ""
	var swapped := ""
	var kind := code.left(1)
	var old: InputEvent = null
	for each: InputEvent in InputMap.action_get_events(action):
		if bind_code(each).left(1) == kind:
			old = each
			break
	for other: String in InputSetupScript.actions():
		if other == action:
			continue
		for each: InputEvent in InputMap.action_get_events(other):
			if bind_code(each) == code:
				swapped = other
				InputMap.action_erase_event(other, each)
				if old != null:
					InputMap.action_add_event(other, old)
	if old != null:
		InputMap.action_erase_event(action, old)
	InputMap.action_add_event(action, _bind_event(code))
	_save_bindings()
	return swapped


## Whether `action` is bound other than it came.
static func binding_changed(action: String) -> bool:
	var now: Array[String] = []
	for each: InputEvent in InputMap.action_get_events(action) if InputMap.has_action(action) else []:
		now.append(bind_code(each))
	var was: Array[String] = []
	for each: InputEvent in InputSetupScript.default_events(action):
		was.append(bind_code(each))
	now.sort()
	was.sort()
	return now != was


## Puts one action back on the keys it came with. An action that has
## taken one of them since swaps over (`rebind`), so still no two share.
static func reset_binding(action: String) -> void:
	if not InputMap.has_action(action):
		return
	var kinds: Array[String] = []
	for each: InputEvent in InputSetupScript.default_events(action):
		kinds.append(bind_code(each).left(1))
		rebind(action, each)
	for each: InputEvent in InputMap.action_get_events(action):
		if bind_code(each).left(1) not in kinds:
			InputMap.action_erase_event(action, each)
	_save_bindings()


## Every key back as it came.
static func reset_bindings() -> void:
	set_value("key_binds", [])


## Whether any key differs from the defaults.
static func bindings_changed() -> bool:
	return not (_values.get("key_binds", []) as Array).is_empty()


## "k:<physical key>" or "m:<mouse button>" for a binding, "" for anything else.
static func bind_code(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		var physical := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return "k:%d" % physical if physical != KEY_NONE else ""
	if event is InputEventMouseButton:
		return "m:%d" % (event as InputEventMouseButton).button_index
	return ""


static func _bind_event(code: String) -> InputEvent:
	var number := code.substr(2).to_int()
	if code.begins_with("k:") and number > 0:
		var key := InputEventKey.new()
		key.physical_keycode = number as Key
		return key
	if code.begins_with("m:") and number > 0:
		var button := InputEventMouseButton.new()
		button.button_index = number as MouseButton
		return button
	return null


## Keeps the actions whose binding differs from the defaults.
static func _save_bindings() -> void:
	var out: Array[String] = []
	for action: String in InputSetupScript.actions():
		var now: Array[String] = []
		for each: InputEvent in InputMap.action_get_events(action):
			now.append(bind_code(each))
		var was: Array[String] = []
		for each: InputEvent in InputSetupScript.default_events(action):
			was.append(bind_code(each))
		var now_sorted := now.duplicate()
		now_sorted.sort()
		var was_sorted := was.duplicate()
		was_sorted.sort()
		if now_sorted != was_sorted:
			for code in now:
				out.append("%s=%s" % [action, code])
	_values["key_binds"] = out
	save()


## The rebound keys as saved (`key_binds`).
static func key_binds_saved() -> Array:
	return _values.get("key_binds", [])
