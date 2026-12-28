extends Node
## Autoload `Look`: the art layer.
##
## Gameplay scripts build plain greybox shapes and know nothing about art. This
## node watches the scene tree and dresses what appears: actors get animated
## models, held weapons get gun models, caches get crates. Maps ask it for
## surfaces, atmosphere and props. On a headless server it does nothing, so
## the simulation never depends on it.
##
## Nothing here names a world. Worlds pick from the generic kits below:
##   - surfaces by kind ("concrete", "asphalt", "metal", ...), see `SURFACES`
##   - skins by name, set with `actor.set_meta("look", "<skin>")`, see `SKINS`
##   - an atmosphere described by a dictionary, see `atmosphere`

const GearShapes := preload("res://core/visual/gear_shapes.gd")
const MaterialKinds := preload("res://core/visual/material_kinds.gd")
const SURFACE_SHADER := preload("res://assets/shaders/surface.gdshader")
const SKY_SHADER := preload("res://assets/shaders/sky.gdshader")
const CITY_SKY_SHADER := preload("res://assets/shaders/city_sky.gdshader")
const STORM_COLUMN_SHADER := preload("res://assets/shaders/storm_column.gdshader")
const GEAR_SHADER := preload("res://assets/shaders/gear.gdshader")
const GUN_SHADER := preload("res://assets/shaders/gun_surface.gdshader")
const MELEE_SHADER := preload("res://assets/shaders/melee.gdshader")
const ActorSkin := preload("res://core/visual/actor_skin.gd")
const Human := preload("res://core/visual/human.gd")
const WornFit := preload("res://core/visual/worn_fit.gd")
const SuitShape := preload("res://core/visual/suit_shape.gd")
const CHARACTER_SHADER := preload("res://assets/shaders/character.gdshader")
const EDGE_INK_SHADER := preload("res://assets/shaders/edge_ink.gdshader")
const SKYLINE_SHADER := preload("res://assets/shaders/skyline.gdshader")
const HORIZON_GLOW_SHADER := preload("res://assets/shaders/horizon_glow.gdshader")
const HAZE_BEAM_SHADER := preload("res://assets/shaders/haze_beam.gdshader")
const LAMP_HALO_SHADER := preload("res://assets/shaders/lamp_halo.gdshader")
const LAVA_SHADER := preload("res://assets/shaders/lava.gdshader")
const ICE_SHEET_SHADER := preload("res://assets/shaders/ice_sheet.gdshader")
const WINDOW_ROOMS_SHADER := preload("res://assets/shaders/window_rooms.gdshader")
const GameSettings := preload("res://core/settings/game_settings.gd")
const Vfx := preload("res://core/visual/vfx.gd")
const GateLook := preload("res://core/visual/gate_look.gd")
const PortalVeil := preload("res://core/visual/portal_veil.gd")
const PortalOpening := preload("res://core/visual/portal_opening.gd")
const RigModel := preload("res://core/visual/rig_model.gd")
const ShowForm := preload("res://core/visual/show_form.gd")
const MeleeClips := preload("res://core/visual/melee_clips.gd")
const PackModel := preload("res://core/visual/pack_model.gd")
const UiTheme := preload("res://core/visual/ui_theme.gd")
const LongJobs := preload("res://core/visual/long_jobs.gd")
const VEHICLE_SCRIPT := "res://core/vehicle/vehicle.gd"

const TEXTURES := "res://assets/textures/"
const PROPS := "res://assets/props/"
const WEAPONS := "res://assets/weapons/"
const CHARACTERS := "res://assets/characters/"

## Texture sets. `scale` is tiles per meter.
const SURFACES := {
	"concrete": {"tex": "ConcreteCast", "scale": 0.22},
	"asphalt": {"tex": "Asphalt021", "scale": 0.3},
	"road": {"tex": "Road001", "scale": 0.2},
	"brick": {"tex": "Bricks066", "scale": 0.35},
	"metal": {"tex": "SteelWorn", "scale": 0.4, "metal": 0.85},
	"panels": {"tex": "MetalPlates015A", "scale": 0.18, "metal": 0.6},
	"ground": {"tex": "Ground037", "scale": 0.25},
	"rock": {"tex": "Rock060", "scale": 0.12},
	"ash": {"tex": "Ground110", "scale": 0.3},
	"ash_ripple": {"tex": "Ground098", "scale": 0.3},
	# Scanned at true size: a tile is 1 / scale metres across, so a brick
	# is a brick's height and a cladding rib a rib's pitch.
	"brick_old": {"tex": "Bricks097", "scale": 0.55},
	"concrete_weathered": {"tex": "Concrete035", "scale": 0.3},
	"cladding": {"tex": "CorrugatedSteel009", "scale": 0.75, "metal": 0.7},
	"steel_rust": {"tex": "Metal021", "scale": 0.45, "metal": 0.6},
	# Glacial ice: rime worn through to fluted blue ice. Its graph tiles at
	# 3 m; drawn at about 6 m so a run of blue ice reads down a whole icefall.
	"ice": {"tex": "GlacialIce", "scale": 0.16},
	# The lounge's (Material Maker, `tools/materials`): oiled plank flooring
	# and worn leather, each a tile 2 m and 1 m across.
	"wood": {"tex": "WoodPlanks", "scale": 0.5},
	"leather": {"tex": "Leather", "scale": 1.0},
}

## Character models. `height` is how tall the model stands in meters.
## `anims` maps what the actor is doing to an animation in the file.
## Walk and run clips are measured from their feet (`feet`, default
## Foot.L and Foot.R) so they play at the speed the actor moves; `run_back`,
## `run_left` and `run_right` are optional (see `locomotion.gd`).
## A skin lists one or more `scenes`; each actor wearing it gets one of them,
## so a squad is not a row of clones. A skin of `people` is built from parts
## instead (see `human.gd`): the actor's chosen appearance if it has one
## (`set_appearance`), otherwise a random mix of the outfits listed, per
## build. `saturation`, `brightness`, `metal` and
## `rough` are optional and tune the character shader: people keep their
## colors, machines are pulled toward worn metal.
## `idle` is a relaxed stand with the hands empty (on people the upright
## stand `build_rig.gd` makes, "Idle_Stand"), `idle_gun` holds a gun low
## and `aim_gun` raises it to shoot from a stand (see `actor_skin.gd`).
## `stand_legs` is where the legs stand while a gun is held low. `fist` is
## the clip whose first frame closes the hands round a grip (`WeaponArm`
## learns its fist from it): the pack's own, whose fingers curl at the
## knuckles. `knock_fall` and `knock_rise` are a knockdown's: thrown onto
## the back, and up again from lying there. `vault` and `mantle` play over
## an obstacle (`Actor.vault_kind`), first and third person alike.
const HUMAN_ANIMS := {"idle": "Idle_Stand", "idle_gun": "Idle_Gun", "aim_gun": "Idle_Gun_Pointing",
	"stand_legs": "Idle_Neutral", "walk": "Walk", "walk_gun": "Walk_Gun", "jog": "Jog", "jog_gun": "Jog_Gun",
	"run": "Run", "death": "Death", "idle_melee": "Idle_Sword", "attack": "Sword_Slash", "move_gun": "Run_Shoot",
	"run_back": "Run_Back", "run_back_gun": "Run_Back_Gun", "jog_back": "Jog_Back", "jog_back_gun": "Jog_Back_Gun",
	"run_left": "Run_Left", "run_right": "Run_Right", "roll": "Roll", "roll_right": "Roll_Right", "backstep": "Backstep", "backstep_right": "Backstep_Right",
	"kick": "Kick_Right", "slide": "Slide_L", "slide_start": "Slide_Start_L",
	"slide_exit": "Slide_Exit_L", "fist": "Sword_Idle",
	"knock_fall": "Hit_Knockback", "knock_rise": "LayToIdle",
	"hit_chest": "Hit_Chest", "hit_head": "Hit_Head", "hit_stomach": "Hit_Stomach",
	"hit_left": "Hit_Shoulder_L", "hit_right": "Hit_Shoulder_R",
	"heal": "Bandage", "pickup_high": "PickUp_Table", "pickup_low": "PickUp_Kneeling",
	"pickup_crate": "Chest_Open", "sprint": "Sprint", "crouch_idle": "Crouch_Idle",
	"crouch_fwd": "Crouch_Fwd", "crouch_back": "Crouch_Bwd", "crouch_left": "Crouch_Left",
	"crouch_right": "Crouch_Right", "jump_up": "Jump", "jump_leap_l": "Leap_L", "jump_leap_r": "Leap_R",
	"jump_fall": "Jump_Fall", "jump_land": "Jump_Land", "jump_land_hard": "Jump_Land_Hard", "death_forward": "Death02",
	"vault": "SafetyVault", "mantle": "ClimbUp_1m"}
const HUMAN_ARM := ["UpperArm.R", "LowerArm.R", "Wrist.R"]
const HUMAN_OFF_ARM := ["UpperArm.L", "LowerArm.L", "Wrist.L"]
const HUMAN_FEET := ["Foot.L", "Foot.R"]
const HUMAN_SPINE := ["Abdomen", "Torso", "Chest"]
## Thigh, shin and foot of the leg that reaches forward in a slide, and of the
## one that folds under.
const HUMAN_LEAD_LEG := ["UpperLeg.L", "LowerLeg.L", "Foot.L"]
const HUMAN_TRAIL_LEG := ["UpperLeg.R", "LowerLeg.R", "Foot.R"]
const SKINS := {
	"raider": {
		"people": {"m": ["Swat", "Spacesuit", "Adventurer"], "f": ["Soldier", "SciFi", "Adventurer"]},
		"height": 1.8, "tint": Color(0.8, 0.82, 0.86), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.75, "brightness": 0.85, "metal": 0.0, "rough": 0.85,
		"anims": HUMAN_ANIMS,
	},
	"scavenger": {
		"people": {"m": ["Punk", "Casual_Hoodie", "Casual_2", "Farmer", "Beach"], "f": ["Punk", "Worker", "Casual", "Medieval"]},
		"height": 1.76, "tint": Color(0.86, 0.76, 0.68), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.7, "brightness": 0.75, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS,
	},
	# Frostline's station automata (Caleb's call: machines only where the
	# story has machines): a body built in code ("chassis": "android",
	# `ActorSkin._build_android`) round the walking skeleton of the scene,
	# whose own mesh is hidden. Pale ceramic shells over a graphite frame,
	# seams and a visor lit in the body's colour, and the weapon built into
	# the right forearm ("bare": no model held in the hand; a gun's barrel
	# comes up along the aim, `ActorSkin._aim_arm`).
	"sentinel": {
		"scenes": ["Stan.glb"], "height": 2.2, "hide": ["Stan"], "chassis": "android", "bare": true,
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "SwordSlash"},
	},
	# Ashfront's Legion riflemen: people in the army's uniform kit.
	"legionary": {
		"people": {"m": ["Swat", "Spacesuit"], "f": ["Soldier", "SciFi"]},
		"height": 1.8, "tint": Color(0.62, 0.68, 0.8), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.55, "brightness": 0.78, "metal": 0.0, "rough": 0.85,
		"anims": HUMAN_ANIMS,
	},
	# Ashfront's Tide riflemen: a rougher militia, still dressed for war.
	"tide": {
		"people": {"m": ["Adventurer", "Swat"], "f": ["Adventurer", "Soldier"]},
		"height": 1.78, "tint": Color(0.86, 0.72, 0.6), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.75, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS,
	},
	# Plain fighters with touches of their own ("gear", `ActorSkin._build_gear`),
	# so a marksman or a runner reads apart from the rifleman beside it. A
	# Legion Marksman: the Legion's kit under a hood and mantle.
	"legion_marksman": {
		"people": {"m": ["Swat", "Spacesuit"], "f": ["Soldier", "SciFi"]},
		"height": 1.8, "tint": Color(0.62, 0.68, 0.8), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.55, "brightness": 0.78, "metal": 0.0, "rough": 0.85,
		"anims": HUMAN_ANIMS, "gear": "hood",
	},
	# A Tide Runner: the militia's clothes stripped light, a scarf flying.
	"tide_runner": {
		"people": {"m": ["Adventurer", "Punk"], "f": ["Adventurer", "Punk"]},
		"height": 1.76, "tint": Color(0.86, 0.72, 0.6), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.75, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "gear": "scarf",
	},
	# The Dune Sea's raiders are desert nomads (Caleb's call): a Sand Raider
	# in light scrap plate sanded to the desert, a wrap, a scarf mask and
	# goggles; a Dune Marksman in a long duster and a hood.
	"sand_raider": {
		"people": {"m": ["Punk", "Casual_Hoodie", "Farmer"], "f": ["Punk", "Worker", "Medieval"]},
		"height": 1.76, "tint": Color(0.88, 0.78, 0.66), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.75, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "frame": "light:scrap", "paint": "desert", "gear": "nomad",
	},
	"dune_marksman": {
		"people": {"m": ["Adventurer", "Farmer"], "f": ["Adventurer", "Medieval"]},
		"height": 1.78, "tint": Color(0.88, 0.78, 0.66), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.75, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "gear": "duster",
	},
	# Heavies and bosses are people too (Caleb's call): big fighters in
	# full plate, each army's or world's own. A skin's own armor ("frame")
	# names its weight and, after a colon, the frame look it is built in
	# (`ActorSkin.FRAME_STYLES`), worn in the armor paint "paint"; its own
	# helmet ("helmet") takes the plates' colours. The Legion Vanguard:
	# gunmetal plate in the Legion's cobalt under a Warden helm.
	"vanguard": {
		"people": {"m": ["Swat"], "f": ["Soldier"]},
		"height": 1.95, "tint": Color(0.62, 0.68, 0.8), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.55, "brightness": 0.78, "metal": 0.0, "rough": 0.85,
		"anims": HUMAN_ANIMS, "frame": "heavy:bulwark", "paint": "cobalt", "helmet": "threat",
	},
	# The Tide Brute: a militia bruiser in rusted scrap plate and a
	# riveted bucket helm.
	"tide_brute": {
		"people": {"m": ["Punk", "Adventurer"], "f": ["Punk", "Medieval"]},
		"height": 1.95, "tint": Color(0.86, 0.72, 0.6), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.75, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "frame": "heavy:scrap", "paint": "crimson", "helmet": "scrap",
	},
	# The Dune Sea's Scrap Brute: scrap plate sanded to the desert's colour.
	"scrap_brute": {
		"people": {"m": ["Farmer", "Punk"], "f": ["Worker", "Punk"]},
		"height": 1.95, "tint": Color(0.88, 0.78, 0.66), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.65, "brightness": 0.78, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "frame": "heavy:scrap", "paint": "desert", "helmet": "scrap",
	},
	# The Basalt Rift's Slag Brute: heavy plate that runs hot (lit vents),
	# blackened by the lava, under a ceramic Ember helm.
	"slag_brute": {
		"people": {"m": ["Punk", "Adventurer"], "f": ["Punk", "Medieval"]},
		"height": 1.95, "tint": Color(0.84, 0.74, 0.68), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.72, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "frame": "heavy:bulwark", "paint": "ashen", "helmet": "thermal",
	},
	# The Basalt Rift's cult of the Crown: the Lord of the Crown's own, in
	# the Crown's crimson. A Crown Zealot: light plate and a ceramic Ember
	# helm, quick and close.
	"zealot": {
		"people": {"m": ["Punk", "Adventurer", "Casual_Hoodie"], "f": ["Punk", "Medieval", "Worker"]},
		"height": 1.8, "tint": Color(0.84, 0.74, 0.68), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.75, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "frame": "light:scrap", "paint": "crimson", "helmet": "thermal",
	},
	# A Crown Sharpshooter: the cult's long rifles in quilted heat-plate,
	# soot-grey, bare-headed to sight down the barrel.
	"sharpshooter": {
		"people": {"m": ["Swat", "Adventurer"], "f": ["Soldier", "Adventurer"]},
		"height": 1.8, "tint": Color(0.84, 0.74, 0.68), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.75, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "frame": "medium:thermal", "paint": "ashen",
	},
	# The Dune Sea's Salvage Runner: light runner's plate sanded to the
	# desert's colour, bare-headed, a knife in hand.
	"salvage_runner": {
		"people": {"m": ["Punk", "Casual_2", "Beach"], "f": ["Punk", "Casual", "Worker"]},
		"height": 1.76, "tint": Color(0.88, 0.78, 0.66), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.65, "brightness": 0.78, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "frame": "light:runner", "paint": "desert",
	},
	# Bosses: a body of their own, not a heavy with more health. Each is the
	# tallest person on the field in full plate, with "regalia" built in
	# code (`ActorSkin._build_regalia`). Ashfront's Warlord: black and gold
	# plate, a long cloak and a banner on its back in its army's colour.
	"warlord": {
		"people": {"m": ["King"], "f": ["Medieval"]},
		"height": 2.05, "tint": Color(0.82, 0.8, 0.78), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.78, "metal": 0.0, "rough": 0.85,
		"anims": HUMAN_ANIMS, "frame": "heavy:bulwark", "paint": "warlord", "helmet": "threat", "regalia": "warlord",
	},
	# The Dune Sea's Wreck Baron: hazard-striped scrap plate, a sand-torn
	# cloak and exhaust stacks off a salvaged engine block on its back.
	"baron": {
		"people": {"m": ["Punk"], "f": ["Punk"]},
		"height": 2.05, "tint": Color(0.88, 0.78, 0.66), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.65, "brightness": 0.78, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "frame": "heavy:scrap", "paint": "hazard", "helmet": "scrap", "regalia": "baron",
	},
	# The Basalt Rift's Lord of the Crown: crimson plate that runs hot, a
	# crown of basalt spikes lit with lava, and a cloak with a burning hem.
	"crown_lord": {
		"people": {"m": ["King"], "f": ["Medieval"]},
		"height": 2.05, "tint": Color(0.84, 0.74, 0.68), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.6, "brightness": 0.72, "metal": 0.0, "rough": 0.9,
		"anims": HUMAN_ANIMS, "frame": "heavy:bulwark", "paint": "crimson", "helmet": "thermal", "regalia": "crown",
	},
	# An exo trooper: an ordinary soldier strapped into a mechanical
	# exoskeleton. The person stays person-sized; the bulk is the suit
	# ("suit": `ActorSkin._build_exo_suit`: struts down the outside of each
	# limb, joints, actuators, a spine and shoulder yoke with a roll cage
	# over the head, a power pack), plus a chest rig ("frame") and a closed
	# helmet with a visor slit ("helmet") lit in the army's colour.
	"exo": {
		"people": {"m": ["Swat"], "f": ["Soldier"]},
		"height": 1.8, "tint": Color(0.5, 0.52, 0.55), "grip_bone": "Middle1.R", "arm": HUMAN_ARM, "off_arm": HUMAN_OFF_ARM,
		"spine": HUMAN_SPINE, "neck": "Neck", "lead_leg": HUMAN_LEAD_LEG, "trail_leg": HUMAN_TRAIL_LEG,
		"back_bone": "Chest", "hip_bone": "Hips", "feet": HUMAN_FEET,
		"saturation": 0.45, "brightness": 0.72, "metal": 0.0, "rough": 0.8,
		"anims": HUMAN_ANIMS, "frame": "light", "helmet": "slit", "suit": true,
	},
	# The Kiln Walker: a war machine of its own, built in code
	# ("chassis": `ActorSkin._build_walker`: a low, wide hull with the cannon
	# in its glacis and the heat vent, the weak spot, in its rear armor, on
	# two heavy legs) round the scene's walking skeleton, whose own mesh is
	# hidden ("hide"). Its cannon draws a tracking beam while it aims ("beam").
	"walker": {
		"scenes": ["Leela.glb"], "height": 2.75, "hide": ["Leela"],
		"chassis": "walker", "beam": true,
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Shoot"},
	},
	# A colossus: the automaton built nearly four metres tall, a heavy guard
	# machine ("heavy_chassis": broader shells, a reactor on its back and a
	# missile pod on the left shoulder, a lance for a forearm). Its weapon
	# draws a tracking beam while it aims ("beam", in "beam_color").
	"colossus": {
		"scenes": ["Stan.glb"], "height": 3.9, "hide": ["Stan"], "chassis": "android", "heavy_chassis": true,
		"bare": true, "beam": true, "beam_color": Color(0.25, 0.95, 0.9),
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A core colossus: the same machine as the deepest guard, in dark plate,
	# its core bared in a cage of ribs on its chest, a crown of lit vents
	# behind its head, horns and a third layer of shoulder plate
	# ("core_chassis", `ActorSkin._build_android`).
	"core_colossus": {
		"scenes": ["Stan.glb"], "height": 3.9, "hide": ["Stan"], "chassis": "android", "heavy_chassis": true,
		"core_chassis": true, "bare": true, "beam": true, "beam_color": Color(0.35, 0.8, 1.0),
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# Wildlife (DESIGN.md "Spore Marsh"): beasts of their own, built in code
	# like the walker ("creature": `ActorSkin._build_creature`) round the
	# scene's walking skeleton, whose mesh is hidden. They carry no weapon
	# you can see ("bare": the claws and the bash are the body's own).
	# A marsh stalker: a lean, low raptor with a long jaw, hooked foreclaws,
	# a spined back and a long tail, its eyes lit.
	"marsh_stalker": {
		"scenes": ["Leela.glb"], "height": 1.6, "hide": ["Leela"], "creature": "stalker", "bare": true,
		"model": "marsh_stalker", "attack_set": "Claw",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# The Grey Matriarch: the stalkers' mother, a heavier beast of her own
	# with a scarred hide, a crown of spines, moss down her back and a lit
	# crystal grown into the left of her neck.
	"grey_matriarch": {
		"scenes": ["Leela.glb"], "height": 2.9, "hide": ["Leela"], "creature": "stalker", "bare": true,
		"model": "grey_matriarch", "attack_set": "Claw",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A shellback: a broad, low grazer under a plated dome, its soft rear
	# (the weak spot) a pale, glowing hide between the shell's back plates.
	"shellback": {
		"scenes": ["Leela.glb"], "height": 1.6, "hide": ["Leela"], "creature": "shellback", "bare": true,
		"model": "shellback", "attack_set": "Ram",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A lurker: a long, flat ambusher with a lit lure over its snout, which
	# lies under the black water ("lurks": how far the body sinks while it
	# lies low, `ActorSkin._update_lurk`).
	"lurker": {
		"scenes": ["Leela.glb"], "height": 1.4, "hide": ["Leela"], "creature": "lurker", "bare": true, "lurks": 0.75,
		"model": "lurker", "attack_set": "Snap",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A brood keeper: a hunched giant of the stalkers' kind with its egg
	# sacs lit on its back, and the broodlings it spills, little stalkers.
	"brood_keeper": {
		"scenes": ["Leela.glb"], "height": 2.4, "hide": ["Leela"], "creature": "keeper", "bare": true,
		"model": "brood_keeper", "attack_set": "Hooks",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A brood mother: a brood keeper grown old and huge, dragging a swollen
	# abdomen of lit eggs, roots grown out of her back.
	"brood_mother": {
		"scenes": ["Leela.glb"], "height": 3.4, "hide": ["Leela"], "creature": "brood_mother", "bare": true,
		"model": "brood_mother", "attack_set": "Hooks",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A shellback elder: a shellback grown huge and old, a ram of horn on
	# its brow, great horns, a garden of fungus on its back.
	"shellback_elder": {
		"scenes": ["Leela.glb"], "height": 3.2, "hide": ["Leela"], "creature": "elder", "bare": true,
		"model": "shellback_elder", "attack_set": "Ram",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A drowned lurker: a lurker grown huge in the deep, crowned with lures,
	# weed-bearded, roots stuck through its back. It lies right under
	# ("lurks" its whole height) until it rises.
	"drowned_lurker": {
		"scenes": ["Leela.glb"], "height": 2.6, "hide": ["Leela"], "creature": "drowned", "bare": true, "lurks": 3.0,
		"model": "drowned_lurker", "attack_set": "Snap",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	"broodling": {
		"scenes": ["Leela.glb"], "height": 0.9, "hide": ["Leela"], "creature": "broodling", "bare": true,
		"model": "broodling", "attack_set": "Claw",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# Frostline's Feral Stalker: a lean pack beast of the ice, built like a
	# marsh stalker but furred against the cold, a mane of frost-lit ice
	# spines down its back and hooked foreclaws for its blades.
	"feral": {
		"scenes": ["Leela.glb"], "height": 1.6, "hide": ["Leela"], "creature": "feral", "bare": true,
		"model": "feral", "attack_set": "Claw", "detail": "fur",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# The Basalt Rift's lava beasts, kept by the Crown's cult: lit by the
	# lava ("creature" kinds of the planet's heat, `ActorSkin.LAVA_GLOW`).
	# A Cinder Hound: the stalker's lean body under basalt plates, lava
	# showing in the cracks between them, a jaw that glows inside.
	"cinder_hound": {
		"scenes": ["Leela.glb"], "height": 1.6, "hide": ["Leela"], "creature": "hound", "bare": true, "attack_set": "Claw",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A Magma Crawler: a shellback's build under a dome of cooling basalt,
	# lava running in its seams and dripping from its belly, a soft rear
	# that glows white-hot.
	"magma_crawler": {
		"scenes": ["Leela.glb"], "height": 1.6, "hide": ["Leela"], "creature": "crawler", "bare": true, "attack_set": "Ram",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# The Dune Sea's Dune Burrower: a lurker's long, flat body in a sand
	# hide, no lure, a ridge of digging spades down its back and a shovel
	# snout; it lies under the sand ("lurks") until it comes up.
	"dune_burrower": {
		"scenes": ["Leela.glb"], "height": 1.4, "hide": ["Leela"], "creature": "burrower", "bare": true, "lurks": 0.9,
		"attack_set": "Snap",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A bloater: a swollen sac of spores on stubby legs, studded with lit
	# pustules and trailing tendrils.
	"bloater": {
		"scenes": ["Leela.glb"], "height": 2.1, "hide": ["Leela"], "creature": "bloater", "bare": true,
		"model": "bloater", "attack_set": "Slap",
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
	# A machine's weak spot riding on it (an airship's engine pod, say): the
	# machine's own model is its body, so nothing of the bot shows, nor
	# its weapon.
	"ship_part": {
		"scenes": ["Leela.glb"], "height": 1.8, "hide": ["Leela"], "bare": true,
		"anims": {"idle": "Idle", "walk": "Walk", "run": "Run", "death": "Death", "attack": "Punch"},
	},
}
const DEFAULT_SKIN := "raider"

## Gun models picked by item tag, first match wins. Tags, never ids. An
## optional third value is the length in meters (default `GUN_LENGTH`); 0
## keeps the size it was built at (our own guns, `OWN_GUNS`).
const GUN_MODELS := [
	["flak", "Verge_Flak.glb", 0.0],
	["hand_cannon", "Verge_HandCannon.glb", 0.0],
	["machine_pistol", "Verge_MachinePistol.glb", 0.0],
	["sidearm", "Verge_Pistol.glb", 0.0],
	["smg", "Verge_SMG.glb", 0.0],
	["marksman", "Verge_Marksman.glb", 0.0],
	["shotgun", "Verge_Shotgun.glb", 0.0],
	["starter", "Verge_Scrap.glb", 0.0],
	["energy", "Verge_CellRifle.glb", 0.0],
	["rifle", "Verge_Carbine.glb", 0.0],
]
## Vehicles built for this game in Blender (`tools/blender/vehicles/`):
## each carries its own CC0 materials (`assets/vehicles/verge/`).
const OWN_VEHICLES := "res://assets/vehicles/verge/"
const DEFAULT_GUN := "AR_3.glb"
## Guns built for this game in Blender (`tools/blender/build_guns.py`):
## files named `Verge_*`, kept here. Each carries its own materials and
## named markers for the hands and attachments (`_read_markers`).
const OWN_GUNS := "res://assets/weapons/verge/"
const OWN_GUN_PREFIX := "Verge_"
## Our own guns are held by their real grip, like a hero gun, so their low
## carry is lifted the same way (`ActionPose.carry_point`).
const OWN_CARRY := Vector3(0.0, 0.05, -0.02)
const OWN_CARRY_SIDEARM := Vector3(0.0, 0.05, 0.0)
## Where attachments sit on each gun model. The optic sits on top of the gun
## and the muzzle device on the end of the barrel, both found from the mesh;
## this gives how far along the gun the optic goes (0 at the stock, 1 at the
## muzzle), and the grip and magazine mounts as [along, up from the bottom].
const GUN_MOUNTS := {
	"AR_2.glb": {"optic": 0.5, "grip": [0.82, 0.62], "magazine": [0.6, 0.5]},
	"SMG_1.glb": {"optic": 0.62, "grip": [0.66, 0.62], "magazine": [0.84, 0.55]},
	"Sniper_2.glb": {"optic": 0.5, "grip": [0.72, 0.4], "magazine": [0.45, 0.32]},
	"AR_6.glb": {"optic": 0.45, "grip": [0.8, 0.35], "magazine": [0.4, 0.3]},
	"AR_3.glb": {"optic": 0.5, "grip": [0.8, 0.5], "magazine": [0.55, 0.45]},
	# A hero gun's "sight" is where the eye goes when aiming with nothing
	# fitted, [along, up, irons]: on the pistol, where its own sights line
	# up; on the Carbine, through its own sight window ("bore", see
	# `_clear_sight`) with a lit dot this share of its length ahead [4th];
	# on the DMR, through its own scope.
	# "scope" is an optic built into the model: [the middle of its
	# eyepiece, the radius of the clear glass inside its rim, in the model
	# file's own space, whether it is closed (no view through it but a lens
	# picture), and how far behind the eyepiece the eye sits with a lens
	# scope fitted, and with anything else (metres in the game, as fitted:
	# a fitted scope's eye relief; the Carbine's sight is small, so a scope's
	# picture brings the eye closer, and a reflex is aimed from where its
	# bare sight is)]. A
	# fitted optic shows no model of its own on such a gun: it works
	# through the gun's own scope (`_builtin_scope`).
	# "hold" names where the hands go when the outline would mislead
	# `_measure_hold` (see `_measure_mounts`).
}
## Energy colour for a gun's glowing parts, picked by item tag, first match
## wins. The warm (wood and leather) parts of the pack's models become glowing
## cells and coils in this colour, and a glowing emitter ring sits on the muzzle.
const GUN_GLOW := [
	["hand_cannon", Color(0.8, 0.35, 1.0)],
	["machine_pistol", Color(1.0, 0.55, 0.15)],
	["sidearm", Color(0.3, 0.85, 1.0)],
	# Primaries, matching the cyan lit details on their attachments.
	["smg", Color(1.0, 0.55, 0.15)],
	["marksman", Color(0.8, 0.35, 1.0)],
	["shotgun", Color(1.0, 0.3, 0.25)],
	["flak", Color(0.9, 0.95, 1.0)],
	["rifle", Color(0.25, 0.9, 1.0)],
]
## Melee models picked by item tag, first match wins: file, length in meters,
## how far up from the pommel the hand grips it, and how it folds away when holstered (see `set_extend`): "blade" draws the
## blade into the hilt, "telescope" slides the shaft or haft into itself
## (`_haft_fold`), "" keeps
## its shape, and how it is held ready in one hand (a key of
## `ActionPose.ready_holds`; two-handed weapons are carried instead), and
## the way its striking face (an axe's bit, a hammer's face, a blade's edge)
## points in the pack model's own space, across its length. No file means
## the model is built in code (see `_spear_model`). The model is turned so
## that face points along `STRIKE_FACE`, the way every technique leads with
## (`ActionPose.cut_edge`); a pack model may face any way across, so the
## face is read from the model, never assumed (assuming it held the axe and
## hammer sideways through their swings). `melee_orientation_tests.gd`
## checks each face against the model's shape.
const MELEE_MODELS := [
	["hammer", "Verge_Hammer.glb", 1.27, 0.42, "telescope", "upright", Vector3(1, 0, 0)],
	["knife", "Verge_Knife.glb", 0.5, 0.1, "blade", "knife", Vector3(1, 0, 0)],
	["axe", "Verge_Axe.glb", 0.95, 0.26, "telescope", "upright", Vector3(1, 0, 0)],
	["spear", "", 1.8, 0.45, "telescope", "upright", Vector3(1, 0, 0)],
	["starter", "Verge_Sword.glb", 0.7, 0.085, "blade", "upright", Vector3(1, 0, 0)],
	["hookblade", "Verge_Sword.glb", 0.9, 0.1, "blade", "upright", Vector3(1, 0, 0)],
	["blade", "Verge_ArcBlade.glb", 1.28, 0.225, "blade", "katana", Vector3(1, 0, 0)],
]
const DEFAULT_MELEE := ["", "Verge_Sword.glb", 1.15, 0.13, "blade", "upright", Vector3(1, 0, 0)]
## Melee weapons built for this game in Blender (`tools/blender/melee.py`),
## files named `Verge_*`: each stands along +Y from its pommel with its
## edge or face toward +X, and is dressed by `_tech_melee` like a pack
## model (its "Edge", "Fitting" and "Wrap" parts read by lightness).
const OWN_MELEE := "res://assets/weapons/verge/melee/"


## Where a melee model's file is: ours (`OWN_MELEE`) or a pack's.
static func melee_path(file: String) -> String:
	return (OWN_MELEE if file.begins_with(OWN_GUN_PREFIX) else WEAPONS) + file
## Which way a melee model's striking face points once it is built (its
## holder's space; the length runs along +Y).
const STRIKE_FACE := Vector3(0, 0, -1)
const GUN_LENGTH := 0.72

## False on a headless server: nothing is dressed and no art is loaded.
var enabled := DisplayServer.get_name() != "headless"

## How dark it is, 0 (day) to 1 (night): a planet's light cycle sets it
## (`Planet.SkyCycle`), and every atmosphere starts it at its own "night"
## (0 unless it says). Street lamps (`light_lamp`) and lit signs
## (`neon_sign`) come on with it (`set_night`).
var night := 0.0
## Lights that come on at night: the group, each light's full energy in
## the meta `NIGHT_ENERGY`.
const NIGHT_GROUP := "night_light"
const NIGHT_ENERGY := "night_energy"
## A night light's energy by day, if it shines then too (a headlight), and
## a spot's reach (day, night) if it throws further in the dark.
const NIGHT_DAY := "night_day"
const NIGHT_RANGE := "night_range"
## A scrip pile dressed after the world has run this many seconds bursts
## out of the body (`ScripCoins`); one there from the start (what a client
## is handed on arriving) is already hovering.
var pile_burst_after := 3.0
## A vehicle's headlights: energy and reach by day and at full night.
var headlight_day := Vector2(6.0, 26.0)
var headlight_night := Vector2(18.0, 55.0)
## How bright a night glow (`night_glow`) stays in full day, as a share.
var night_glow_day := 0.2
## How far a street lamp's pool of light and a sign's glow are lit: lights
## further off fade out (`light_lamp`, `neon_sign`).
var night_light_reach := 150.0
## The night glows made so far, [material, full energy, share left by day].
var _night_glows: Array = []
## Surfaces that are wet by night (`wet_at_night`): [material, wetness at
## full night, its rough_mult by day, its tint by day].
var _night_wet: Array = []
## How much of its roughness a wet-at-night surface keeps at full night: a
## sheen for the lamps to catch between the puddles.
var night_sheen := 0.55
## How much lighter a wet-at-night road is drawn at full night, so the
## driving line reads under the lamps and the giant's light (Caleb: "hard
## to see"); dark asphalt would otherwise stay black.
var night_road_lift := 2.2

## Storm readability. A hot war may close the horizon in; it must not turn
## the fight into a brown wall. Depth fog (a mood that sets `fog_depth_end`)
## cannot start closer than `storm_fog_begin_min` and cannot be solid closer
## than `storm_fog_solid_min`. Godot multiplies that 0–1 curve by
## `fog_density`, which `storm_depth_amount_cap` keeps under a full wipe.
## An exponential war mood, which hazes every distance at once, is capped
## at `storm_fog_density_cap`. Height fog stays a layer on the ground.
## Distances are meters. Tuned in DESIGN.md, "The war's storm".
var storm_follow := 0.22
var storm_fog_begin_min := 28.0
var storm_fog_solid_min := 110.0
var storm_depth_amount_cap := 0.9
var storm_fog_density_cap := 0.0055
var storm_fog_height_max := 1.6
var storm_height_density_cap := 0.2
## Actors keep `actor_fog_min` of the fog inside `actor_fog_clear`, and the
## world's full fog by `actor_fog_full`. A near fight stays readable and a
## far figure still disappears, so this is not a wallhack. The faction rim
## is strongest between those two distances.
var actor_fog_clear := 16.0
var actor_fog_full := 72.0
var actor_fog_min := 0.2
var actor_rim_strength := 1.0
## Smoke over a fight fades out this close to the camera. The cards are
## `column_card` metres across; there are `column_particles` of them.
var column_clear_near := 14.0
var column_clear_far := 36.0
var column_particles := 80
var column_card := 12.0
var column_glow := 1.8
## Weather specks (`weather`) fade in from `weather_clear_near` to
## `weather_clear_far` metres from the camera; the big near ash flakes from
## `flakes_clear_near` to `flakes_clear_far`, past a third person camera's
## own figure.
var weather_clear_near := 0.8
var weather_clear_far := 2.5
var flakes_clear_near := 1.5
var flakes_clear_far := 4.5
## Lighting. The shade is filled from the sky picture itself (its radiance),
## not one flat colour, so a face turned to the bright horizon is lit warmer
## than one turned to the dark zenith and shapes read in shadow. `sky_fill`
## is the share of the ambient taken from the sky (the rest is the mood's
## "ambient_color"); a mood may set its own "sky_fill". Rooms have no sky
## and keep the flat fill (`interior`).
var sky_fill := 0.55
## Bounce light (`GameSettings.bounce_light`, screen-space indirect light):
## how strong, and how far in metres a lit surface throws its colour.
var bounce_intensity := 1.3
var bounce_radius := 5.0
## The curve that turns the lit scene into screen colours, for every
## outdoor world and room.
var tonemapper := Environment.TONE_MAPPER_ACES

var _storm_globals_ready := false
## A storm crossing the map (DESIGN.md "Weather: ash storms") lowers those
## floors while the camera is in it, by `weather_cover` (0 clear air, 1 the
## thick of it): at the heart depth fog may start at `weather_fog_begin_min`
## and be solid by `weather_fog_solid_min`, about 70 m gone (Caleb's pick).
## The map's storm mood eases in at `weather_follow` a second.
var weather_fog_begin_min := 4.0
var weather_fog_solid_min := 50.0
var weather_depth_amount_cap := 0.985
var weather_follow := 0.35
var weather_cover := 0.0
## How far into close air the view is (a planet's `close` mood, the map's
## "close_here" meta), 0 to 1: like `weather_cover` it brings the depth fog's
## floor down, so a forest can shut the view in (Caleb's call: close
## quarters read smoky).
var close_cover := 0.0
var close_follow := 0.5
## The far skyline's haze (`skyline_haze`): how much it wears at a far fog
## of `skyline_haze_from` or less, rising to all of it at `skyline_haze_gone`.
var skyline_haze_clear := 0.42
var skyline_haze_from := 0.66
var skyline_haze_gone := 0.98
## The skyline's foot wears the world fog's haze at this many metres
## (`skyline_foot_haze`), never more than `skyline_foot_max` of it, and the
## shader thins it out up the blocks so their tops still stand dark.
var skyline_foot_distance := 700.0
var skyline_foot_max := 0.92

var _materials := {}
var _noise: Texture2D
## Every picture and block of noise made so far, by title (`noise_picture`).
var _noise_kept := {}
var _gear_materials := {}
## Mesh surface and placement -> how far up the model it runs (`_surface_span`).
var _spans := {}
## A foldable melee material's id -> a weak reference to its folded copy
## (see `set_extend`, `_folded_copy`). Weak, so a storm-lit copy made for
## one soldier (`_pop_storm`) goes when the soldier does.
var _folded := {}
var _prop_sizes := {}
## Gun model file -> attachment slot -> mount point (see `mount_attachments`).
var _gun_mounts := {}
## Hero gun meshes with their sight bore cleared (`_clear_sight`), by mesh.
var _bored := {}
## A worn weapon's pieces, as `bake_worn` found them -> which it took and
## the meshes it merged them into, shared by every body wearing that model.
var _worn_bakes := {}
## A worn part's key -> the meshes and materials its first copy was drawn
## with (`share_alike`).
var _alike := {}
## Map props are drawn out to this many metres for each metre of their size
## (`_limit_draw_distance`), never nearer than `draw_distance_min`; one that
## would reach `draw_distance_cap` is drawn as far as the camera sees.
var draw_distance_per_metre := 70.0
var draw_distance_min := 40.0
var draw_distance_cap := 380.0
## Map props smaller than this (metres, their longest side) cast no sun
## shadow (`_limit_draw_distance`).
var shadow_min_size := 0.6
## Iron sights (`_iron_sights`) are drawn out to this many metres: further
## the widest of them is about two pixels at 1080p, so on someone else's gun
## they are not drawn at all (your own are always within reach).
var iron_sight_reach := 15.0


## A world's decoration (the `Dressing` under its map) can be built a slice
## at a time, so standing a world up is never one long frame: while
## `spread_dressing` is on (`Main` turns it on while the lane between worlds
## covers the view), whatever builds takes turns (`_turn`), one step each,
## until the frame has had its slice, `dress_slice_ms` from its start. Off,
## nothing waits and a map is dressed as it is built.
var spread_dressing := false
## On while the game is played in a window (`Main`, once the opening is over):
## slow art for a body already in view (armor nobody wore before, how its gear
## sits, its shadow) is left to the workers with no lane up as well, and the
## frames go on (`on_workers`). Off, it is made at once: a test, a picture or
## the opening's still curtain then has the whole body in its first frame.
var in_play := false
## Hologram labels (`HoloText`) whose plates are refitted in turn, and how
## many are looked at a frame.
var holo_refits_per_frame := 6
var _holo_labels: Array[int] = []
var _holo_cursor := -1
## Half of a frame at 60 a second: the rest is the game's own tick and the
## drawing, which go on while the lane runs.
var dress_slice_ms := 8.0
## A frame that began late (a tick caught up on) still builds for this long,
## so a slow computer gets there.
var dress_least_ms := 3.0
var _frame_began := 0
var _ticked := false
var _slice_ends := 0
## Those waiting to build a step (`_turn`), first come first served, and the
## jobs still on a worker (`off_thread`).
var _turns: Array[Turn] = []
var _off_frame := 0
var _jobs: Array[LongJobs.Job] = []


## One wait for room in a frame. `who` waited (`report_slow`).
class Turn extends RefCounted:
	signal come
	var who := ""


## The decoration nodes still being built (`dressing`, `dressed`), by id.
var _dressing := {}


## Leaving at quit: empties the armor's mesh caches and lets go of the workers
## before the renderer shuts down (`ArmorModel.release`,
## `GearShapes.release`, `HeadShape.release`, files still loading).
func _exit_tree() -> void:
	# Asked by path: `ArmorModel` names `Look`, so naming it here would be a cycle.
	LongJobs.release()
	(load("res://core/visual/armor_model.gd") as Script).call("release")
	(load("res://core/visual/gear_shapes.gd") as Script).call("release")
	Human.HeadShape.release()
	MaterialKinds.let_go()
	PoseBaker.let_go()
	for job: Learning in _learning.values():
		if job.work != null:
			LongJobs.finish(job.work)
		job.rig.free()
	_learning.clear()
	finish_jobs()
	_files_due.clear()
	for job: ComingFile in _files_coming.values():
		if job.task < 0:
			continue
		# It may be waiting for this very thread to draw.
		while not WorkerThreadPool.is_task_completed(job.task):
			RenderingServer.force_sync()
			OS.delay_msec(1)
		WorkerThreadPool.wait_for_task_completion(job.task)
	_files_coming.clear()


## Waits for whatever is being worked out on other threads (`prepare_ahead`,
## `off_thread`). At quit a worker still at it when the game's scripts are let
## go hangs the game or takes it down.
func finish_jobs() -> void:
	for job: LongJobs.Job in _maps_due.values() + _jobs:
		LongJobs.finish(job)
	_maps_due.clear()
	_jobs.clear()


func _ready() -> void:
	_add_storm_globals()
	get_tree().node_added.connect(_on_node_added)
	get_tree().physics_frame.connect(_on_tick)
	get_tree().process_frame.connect(_on_frame)
	if enabled:
		UiTheme.apply()
		warm_people()


## Files wanted soon, first wanted first: [path, the place they are for,
## whether its meshes are read back too].
var _files_due: Array = []
## Those on their way in on other threads, by path.
var _files_coming := {}
## What has come, held so that what is built of it finds it in memory:
## place -> the files. Some are held for good (`load_ahead`'s `keep`).
var _files_held := {}
var _files_kept: Array[String] = []
var _fetching := false
## When the last file came, and how long a place waits for the next
## (`_awaits_place`): one that never comes holds nothing up for long.
var _file_came := 0
var file_patience_ms := 1500
## The place the lane is taking you to (a world's id, "" for home): nothing
## is built under the lane until its files are in and its map worked out.
var awaited_place := ""
## Maps being worked out ahead (`WorldDef.prepare_map`): place -> its job. A
## build that came to one before it was done would stop on it.
var _maps_due := {}
## The builds of the people in the places asked for, to be learned
## (`learn_build`) once the files are in.
var _builds_due: Array[String] = []
## The gun models that came in, to be measured (`_learn_gun`).
var _guns_due: Array[String] = []
## The files loading at once. No more than the engine runs side by side in
## its slow lane (three threads in ten): one asked for in the frame that
## needs it is waited for, and so are all those ahead of it.
var files_at_once := maxi(1, int(OS.get_processor_count() * 0.3))
## Whether files are loaded ahead at all. Never without a display: the
## engine's stand-in for the renderer breaks when two threads make a mesh. A
## bench that turns it on there gets them on the game's own thread instead.
var files_ahead := DisplayServer.get_name() != "headless"


## A file on its way in, the places it is for, and once it is here its
## meshes' arrays if they were asked for: [mesh, surface, arrays] each.
class ComingFile:
	var path: String
	var places: Array = []
	var read := false
	var file: Resource
	var arrays: Array = []
	## The worker reading its meshes back.
	var task := -1


## Loads `files` on other threads, a few at a time, for a place about to be
## seen (`place`, a world's id), and holds them until the next place is asked
## for (`keep`: for good). A place dressed with its files on disk loads each
## in the frame that needs it, a third of what kept the frames under the
## lane late. `files` is path -> whether what is built of it reads its
## meshes' arrays (`MeshArrays`): those are read back from the graphics card
## there and then too, or each would stop the frame that asks. The place
## asked for last goes first.
func load_ahead(place: String, files: Dictionary, keep := false) -> void:
	if not enabled or not files_ahead or files.is_empty():
		return
	if keep and place not in _files_kept:
		_files_kept.append(place)
	for other: String in _files_held.keys():
		if other != place and other not in _files_kept:
			_files_held.erase(other)
	var due: Array = []
	if _files_held.has(place):
		due = _files_due.filter(func(entry: Array) -> bool: return entry[1] == place)
		_files_due = _files_due.filter(func(entry: Array) -> bool: return entry[1] != place)
	else:
		_files_held[place] = []
		for path: String in files:
			due.append([path, place, files[path]])
	_files_due = due + _files_due
	_file_came = Time.get_ticks_msec()
	if place != PEOPLE:
		for build: String in Human.BUILDS:
			if files.has(Human.rig_path(build)) and build not in _builds_due:
				_builds_due.append(build)
	if not _fetching:
		_fetch()


## Whether files asked for ahead for `place` (any, when "") are still to come.
func is_loading(place := "") -> bool:
	if place == "":
		return _fetching
	return _files_due.any(func(entry: Array) -> bool: return entry[1] == place) \
			or _files_coming.values().any(func(job: ComingFile) -> bool: return place in job.places)


## Kinds of material still to be made ahead (`make_kinds`), and how long (ms)
## one waits after another while you are somewhere to be seen: each takes the
## renderer most of a frame. Under the lane there is one a frame.
var _kinds_due: Array = []
var _making_kinds := false
var kind_gap_ms := 120


## Makes the shaders of a place never visited yet ahead of the trip, one kind
## of material (`WorldDef.art_kinds`) at a time: a body or a building with
## five new ones is a frame that waits for all five. Those of a place left
## are kept (`MaterialKinds.keep`), so this is asked once for each.
func make_kinds(kinds: Array) -> void:
	if not enabled:
		return
	_kinds_due = kinds.duplicate() + _kinds_due
	if _making_kinds:
		return
	_making_kinds = true
	while not _kinds_due.is_empty():
		if not MaterialKinds.make(_kinds_due.pop_front()):
			continue
		if spread_dressing:
			await get_tree().process_frame
		else:
			await get_tree().create_timer(kind_gap_ms / 1000.0).timeout
	_making_kinds = false


## Works `place`'s map out ahead on another thread (`WorldDef.prepare_map`).
## Building it under the lane waits for that.
func prepare_ahead(place: String, work: Callable) -> void:
	_maps_due[place] = LongJobs.start(work, true)


## Whether the place the lane is taking you to is not ready to be built.
func _awaits_place() -> bool:
	if awaited_place == "":
		return false
	if _maps_due.has(awaited_place):
		if not LongJobs.is_done(_maps_due[awaited_place]):
			return true
		_maps_due.erase(awaited_place)
	return is_loading(awaited_place) and Time.get_ticks_msec() - _file_came < file_patience_ms


func _fetch() -> void:
	_fetching = true
	while not (_files_due.is_empty() and _files_coming.is_empty()):
		for path: String in _files_coming.keys():
			if _has_come(_files_coming[path]):
				_hold(_files_coming[path])
				_files_coming.erase(path)
		while _files_coming.size() < files_at_once and not _files_due.is_empty():
			var next: Array = _files_due.pop_front()
			var path: String = next[0]
			if not _files_held.has(next[1]) or not ResourceLoader.exists(path):
				continue
			if _files_coming.has(path):
				(_files_coming[path] as ComingFile).places.append(next[1])
				continue
			var job := ComingFile.new()
			job.path = path
			job.places = [next[1]]
			# One in memory already has most likely had its meshes read too.
			job.read = bool(next[2]) and not (ResourceLoader.has_cached(path) and _is_read(load(path)))
			if DisplayServer.get_name() == "headless" or (ResourceLoader.has_cached(path) and not job.read):
				job.file = load(path)
				if job.read:
					_read_back(job)
				_hold(job)
				if not has_room():
					break
			elif ResourceLoader.load_threaded_request(path) == OK:
				_files_coming[path] = job
		await get_tree().process_frame
	_fetching = false
	# Then the people it has: what the bodies of a build share.
	while not _fetching and not _builds_due.is_empty():
		if learn_build(_builds_due[0]):
			_builds_due.pop_front()
		await get_tree().process_frame
	# And the guns: where hands and attachments go on each.
	while not _fetching and not _guns_due.is_empty():
		_learn_gun(_guns_due.pop_front())
		await get_tree().process_frame


## Whether a file is in, its meshes read back too if they will be wanted. The
## engine loads it (`load_threaded_request`), never a plain `load` on a
## worker: one of those may wait for the main thread to end its frame, and
## the main thread, waiting for it in turn, never would.
func _has_come(job: ComingFile) -> bool:
	if job.task < 0:
		if ResourceLoader.load_threaded_get_status(job.path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		job.file = ResourceLoader.load_threaded_get(job.path)
		if job.file == null or not job.read:
			return true
		job.task = WorkerThreadPool.add_task(_read_back.bind(job), false, "Reading ahead")
	if not WorkerThreadPool.is_task_completed(job.task):
		return false
	WorkerThreadPool.wait_for_task_completion(job.task)
	return true


static func _read_back(job: ComingFile) -> void:
	for mesh in _meshes_in(job.file):
		for s in mesh.get_surface_count():
			job.arrays.append([mesh, s, mesh.surface_get_arrays(s)])


func _hold(job: ComingFile) -> void:
	_file_came = Time.get_ticks_msec()
	for entry: Array in job.arrays:
		if not MeshArrays.has(entry[0], entry[1]):
			MeshArrays.keep(entry[0], entry[1], entry[2])
	for place: String in job.places:
		if job.file != null and _files_held.has(place):
			(_files_held[place] as Array).append(job.file)
	if job.path.ends_with(".glb") and (job.path.begins_with(OWN_GUNS) or job.path.begins_with(WEAPONS)) \
			and job.path.get_file() not in _guns_due:
		_guns_due.append(job.path.get_file())


## Measures the gun whose model is `file` on another thread (`_mounts_of`),
## before anyone carries it: 25 ms of the frame the first of them is dressed
## in, otherwise.
func _learn_gun(file: String) -> void:
	var gun := Gun.new()
	if file != DEFAULT_GUN:
		for id: String in ItemDB.all_ids():
			if ItemDB.has_tag(id, "firearm") and not ItemDB.has_tag(id, "power") and _gun_entry(id)[1] == file:
				gun.item_id = id
				break
	var model := weapon_model(gun) if gun.item_id != "" or file == DEFAULT_GUN else null
	gun.free()
	if model == null:
		return
	var key := _mounts_key(model)
	if not _gun_mounts.has(key):
		var mounts: Variant = await off_thread(self, _mounts_of.bind(_read_gun(model), GUN_MOUNTS.get(file, GUN_MOUNTS[DEFAULT_GUN])), true)
		if mounts != null and not _gun_mounts.has(key):
			_gun_mounts[key] = mounts
	model.free()


## The meshes a model's file holds.
static func _meshes_in(file: Resource) -> Array[Mesh]:
	var out: Array[Mesh] = []
	if file is Mesh:
		out.append(file)
	elif file is PackedScene:
		var state := (file as PackedScene).get_state()
		for node in state.get_node_count():
			for p in state.get_node_property_count(node):
				var value: Variant = state.get_node_property_value(node, p)
				if value is Mesh and value not in out:
					out.append(value)
	return out


static func _is_read(file: Resource) -> bool:
	return _meshes_in(file).all(func(mesh: Mesh) -> bool:
		return range(mesh.get_surface_count()).all(func(s: int) -> bool: return MeshArrays.has(mesh, s)))


## The "place" everyone's bodies are loaded ahead for (`warm_people`).
const PEOPLE := "people"


## People's bodies and the hero models, loaded ahead of anyone being dressed:
## the first person a place stands up otherwise loads each body file in the
## frame it is dressed in, the longest frame of an arrival in a crowded
## place. Held for good.
func warm_people() -> void:
	var files := {}
	for build: String in Human.BUILDS:
		files[Human.rig_path(build)] = true
		for part: String in SuitShape.CUT_PARTS:
			files[SuitShape.baked_path(build, part)] = true
	# The Scrapper's enduro model too: painted PBR textures, which the
	# first showroom that shows it otherwise loads in its frame.
	files[OWN_VEHICLES + "Verge_Scrapper.glb"] = true  # `VehicleModel.ENDURO`
	files[OWN_VEHICLES + "Verge_Comet.glb"] = true  # `VehicleModel.RACER`
	files[OWN_VEHICLES + "Verge_Outrider.glb"] = true  # `VehicleModel.OUTRIDER`
	files[OWN_VEHICLES + "Verge_Husky.glb"] = true  # `VehicleModel.SLED`
	files[OWN_VEHICLES + "Verge_Javelin.glb"] = true  # `VehicleModel.NEEDLE`
	load_ahead(PEOPLE, files, true)


## A frame begins with the ticks it catches up on, when it has any.
func _on_tick() -> void:
	if not _ticked:
		_ticked = true
		_frame_began = Time.get_ticks_usec()


func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if not _ticked:
		_frame_began = now
	_ticked = false
	_slice_ends = maxi(_frame_began + int(dress_slice_ms * 1000.0), now + int(minf(dress_least_ms, dress_slice_ms) * 1000.0))
	_refit_holo_labels()
	_give_turns()


## Lets those waiting build, one step each in turn, until the frame's slice
## is used up. One step always goes: however late the frame is, something
## gets built.
func _give_turns() -> void:
	if _awaits_place():
		return
	var given := 0
	turns_built.clear()
	while not _turns.is_empty() and (given == 0 or has_room()):
		given += 1
		var turn: Turn = _turns.pop_front()
		var began := Time.get_ticks_usec()
		turn.come.emit()
		if report_slow:
			turns_built.append([(Time.get_ticks_usec() - began) / 1000.0, turn.who])


## Whether slow art for a body in view is the workers' to make now
## (`in_play`), not this frame's.
func on_workers() -> bool:
	return spread_dressing or in_play


## Whether this frame has time left to build in.
func has_room() -> bool:
	return Time.get_ticks_usec() < _slice_ends


## Awaited before a step of building: goes on at once while the frame has
## room and nobody is waiting, else when its turn comes.
func _turn() -> void:
	if _turns.is_empty() and has_room() and not _awaits_place():
		return
	var turn := Turn.new()
	if report_slow:
		turn.who = _waiter()
	_turns.append(turn)
	await turn.come


## Every piece of floating world text gets the one hologram look
## (`HoloText`): a label that turns to face you floats, so it gets the
## projected plate too; one fixed to a wall, a screen or the ground keeps
## to the words unless it asks for the plate (meta "holo_plate").
func _dress_label(label: Label3D) -> void:
	if label.has_meta("holo_dressed"):
		return
	var floating := label.billboard != BaseMaterial3D.BILLBOARD_DISABLED
	HoloText.dress(label, label.get_meta("holo_plate", floating))
	if label.has_node(HoloText.PLATE_NAME):
		_holo_labels.append(label.get_instance_id())


## Dresses a label that is all set (its text, size and colour) in the step
## that made it, so its words are drawn once, in the look they keep. Left to
## the end of the frame they are drawn plain first, letters and all.
func dress_label_now(label: Label3D) -> void:
	if enabled:
		_dress_label(label)


## Awaited before a sign goes up: has the letters of `text` drawn at
## `font_size` off the frame while decoration is spread. A big letter takes a
## millisecond the first time, its outline another, and the Concourse's signs
## held a frame for 15. False if `art` went meanwhile.
func letters(art: Node, text: String, font_size: int) -> bool:
	if not enabled or not spread_dressing or HoloText.font() == null:
		return true
	return await off_thread(art, HoloText.draw_letters.bind(HoloText.font().get_rids(), text, font_size)) != null


## A plate follows its words when they change (a countdown, a board of
## times): `holo_refits_per_frame` labels are looked at a frame, in turn, so
## the cost stays flat however many labels a place has.
func _refit_holo_labels() -> void:
	var checks := mini(holo_refits_per_frame, _holo_labels.size())
	for k in checks:
		if _holo_labels.is_empty():
			return
		_holo_cursor = (_holo_cursor + 1) % _holo_labels.size()
		var label := instance_from_id(_holo_labels[_holo_cursor]) as Label3D
		if label == null:
			_holo_labels.remove_at(_holo_cursor)
			_holo_cursor -= 1
			continue
		if HoloText.needs_fit(label):
			HoloText.fit_plate(label)


## Starts a map's decoration: the `Dressing` node its pieces go under,
## counted as still being dressed (`is_dressing`) until `dressed` is called
## for it or it is freed. A map dresses itself like this:
##
##     var art := Look.dressing(self)
##     for step: Callable in [_dress_this, _dress_that]:
##         if not await Look.breathe(art):
##             return
##         await step.call(art)
##     Look.dressed(art)
##
## and a step with a long loop breathes in it (`breathe`) too. Every step is
## awaited in turn, so the decoration's own RNG runs in the same order
## however many frames it takes. View only: nothing solid goes in it.
func dressing(map: Node3D) -> Node3D:
	var art := Node3D.new()
	art.name = "Dressing"
	map.add_child(art)
	_dressing[art.get_instance_id()] = true
	return art


## Ends a map's decoration. If the map's draw distances were already set
## (`_limit_draw_distance`, the frame after it stood), the decoration's
## pieces get theirs now.
func dressed(art: Node3D) -> void:
	_dressing.erase(art.get_instance_id())
	var map := art.get_parent() as Node3D
	if map != null and map.is_in_group(GameSettings.DRAWN_MAP_GROUP):
		_fit_added(art)


## A place built a step a frame (`breathe`) counts as decoration still
## being built until `built`, so the lane between worlds stays up over it.
func building(place: Node) -> void:
	_dressing[place.get_instance_id()] = true


func built(place: Node) -> void:
	_dressing.erase(place.get_instance_id())
	# Its draw distances were set when it joined the world, nearly empty
	# (`_limit_draw_distance`): what was built since gets its own now.
	var map := place as Node3D
	if map != null and map.is_in_group(GameSettings.DRAWN_MAP_GROUP):
		_fit_added(map)


## Gives what was built under `root` since its map's draw distances were set
## (`_limit_draw_distance`) its own, a few at a time while decoration is
## spread over frames: a field's thousands of pieces were 17 ms in one go.
func _fit_added(root: Node3D) -> void:
	var added := root.find_children("*", "GeometryInstance3D", true, false)
	for i in added.size():
		if i % 128 == 0 and not await breathe(root):
			return
		var shape: Variant = added[i]
		if is_instance_valid(shape):
			_draw_base(shape)
			_fit_distance(shape)


## Whether `place` is still being built a step a frame (`building`).
func is_building(place: Node) -> bool:
	return place != null and _dressing.has(place.get_instance_id())


## True while some map's decoration is still being built, or anything else
## (a shop's display, a body) is waiting its turn or on a worker.
func is_dressing() -> bool:
	for id: int in _dressing.keys():
		if not is_instance_valid(instance_from_id(id)):
			_dressing.erase(id)
	return not _dressing.is_empty() or not _turns.is_empty() or _off_frame > 0


## Called in a decoration's loops, and awaited: carries on at once, unless
## decoration is spread (`spread_dressing`) and this frame has had its
## slice or others are waiting, then it waits its turn (`_turn`). False if
## `art` went meanwhile (the map was freed), and the loop must stop.
func breathe(art: Node) -> bool:
	_report_slow("a build step", _since_breath)
	var placed := _placed(art)
	if spread_dressing:
		await _turn()
	_since_breath = Time.get_ticks_usec()
	return _still_there(art, placed)


## Whether `node` is somewhere, so that out of the tree means gone
## (`_still_there`): it is in the tree now, or it was as its building began
## (`building`, `dressing`). A step told that its place went ends, and the
## next one, asking only then, must be told so too.
func _placed(node: Node) -> bool:
	return node.is_inside_tree() or _dressing.has(node.get_instance_id())


## Whether `node` is still there after a wait. A place being left comes out
## of the tree whole and is freed a piece at a time (`Main._take_down`), so
## one that had its place (`_placed`) and is no longer in the tree is gone.
static func _still_there(node: Variant, placed: bool) -> bool:
	return is_instance_valid(node) and (not placed or (node as Node).is_inside_tree())


## Works `job` out and returns what it gives: on another thread while
## decoration is spread under the lane (`spread_dressing`), the frames going
## on meanwhile, else at once. For plain data only (mesh arrays, numbers):
## `job` may read the map but never touch the scene tree. Null if `art` went
## meanwhile, and the caller must stop. `spread` is for work that began while
## decoration was spread and goes on after it (`_dress_display`). `first`: the
## rest of the place waits for this one, so it goes ahead of everything else
## (the Concourse's corners, 14 ms of work, once waited half a second behind
## the shops' displays).
func off_thread(art: Node, job: Callable, spread := spread_dressing, first := false) -> Variant:
	if not spread:
		return job.call()
	var placed := _placed(art)
	var out := []
	var work := LongJobs.start(func() -> void: out.append(job.call()), first)
	_jobs.append(work)
	_off_frame += 1
	while not LongJobs.is_done(work):
		await get_tree().process_frame
	_jobs.erase(work)
	_off_frame -= 1
	# What is made of it is a step like any other.
	await _turn()
	_since_breath = Time.get_ticks_usec()
	if not _still_there(art, placed) or out.is_empty():
		return null
	return out[0]


## Benches (`tests/visual/trip.gd`) turn this on: a build step or an
## end-of-frame dressing that runs longer than `slow_ms` in one go prints
## what it was and where it was called from, so a long frame on another
## computer names its cause.
var report_slow := false
var slow_ms := 40.0
var _since_breath := 0
## What this frame's turns built: [milliseconds, who was waiting] each.
var turns_built := []
## The functions a build step waits in (`_waiter`): not what it builds.
const WAITS: Array[StringName] = [&"_waiter", &"_turn", &"rest", &"_worn_ready", &"gear_ready", &"breathe", &"off_thread", &"_pause",
		&"_give_turns", &"_on_frame"]


## Who called, the nearest first, from `skip` calls up.
static func _stack(skip: int) -> String:
	return " < ".join(get_stack().slice(skip + 1, skip + 5).map(_call_named))


## The build step that waits its turn: the first caller that is not itself a
## way of waiting, and the one it was called by.
static func _waiter() -> String:
	var calls := get_stack().filter(func(frame: Dictionary) -> bool: return frame.get("function", "") not in WAITS)
	return " < ".join(calls.slice(0, 2).map(_call_named))


static func _call_named(frame: Dictionary) -> String:
	return "%s:%d %s" % [str(frame.get("source", "")).get_file(), int(frame.get("line", 0)), frame.get("function", "")]


func _report_slow(what: String, since: int) -> void:
	# Only work within this frame: a step from an earlier one is not this.
	if not report_slow or since <= 0 or since < _frame_began:
		return
	var ms := (Time.get_ticks_usec() - since) / 1000.0
	if ms < slow_ms:
		return
	print("  slow: %s %.0f ms, ending at %s" % [what, ms, _stack(2)])


## A dark backdrop with a warm glow low in the frame, for menu screens.
func backdrop() -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.2, 0.11, 0.06))
	gradient.set_color(1, Color(0.035, 0.035, 0.04))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 1.05)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 256
	texture.height = 256
	return texture


func _on_node_added(node: Node) -> void:
	if not enabled:
		return
	var dress := Callable()
	if node.has_meta("display_item"):
		dress = _dress_display
	elif node is Actor:
		dress = _dress_actor
	elif node is LootContainer:
		dress = _dress_cache
	elif node is SalvageCrate:
		dress = _dress_salvage_crate
	elif node is LoreObject:
		dress = LoreView.dress
	elif node is Depot:
		dress = _dress_depot
	elif node is CharacterBody3D and node.get_script() != null \
			and node.get_script().resource_path == VEHICLE_SCRIPT:
		dress = _dress_vehicle
	elif node.name == "Map" and node.get_parent() is Raid:
		dress = _limit_draw_distance
	elif node is Label3D:
		dress = _dress_label
	if dress.is_valid():
		_dress_when_ready.call_deferred(dress, node.get_instance_id())


## Dresses a node once the frame it entered is done, if it is still there:
## one freed in that frame cannot be handed to a typed argument. While
## spreading, it waits for a frame with room left in its slice.
func _dress_when_ready(dress: Callable, id: int) -> void:
	# A place built a slice at a time (`spread_dressing`) dresses its bodies,
	# displays and props within the frame's slice too: a plaza's shop
	# displays all dressed on its first frame were a long one.
	var spread := spread_dressing
	if on_workers():
		await _face_ready(instance_from_id(id) as Actor)
	if spread:
		await _turn()
	var node := instance_from_id(id) as Node
	if enabled and node != null and node.is_inside_tree():
		var began := Time.get_ticks_usec()
		if spread and node.has_meta("display_item"):
			node.set_meta("dress_spread", true)
		dress.call(node)
		if report_slow and (Time.get_ticks_usec() - began) / 1000.0 >= slow_ms:
			print("  slow: dressing %s (%s) %.0f ms" % [node.name, dress.get_method(), (Time.get_ticks_usec() - began) / 1000.0])


## Map props are drawn only as far as their size lets anyone make them
## out: each mesh fades out at `draw_distance_per_metre` times its size, so
## a crate goes long before a building does. Big open maps draw hundreds of
## small props (and their shadows) otherwise. A mesh (or a multimesh) that
## already has a visibility range keeps it as its own. Either is then
## scaled by the View distance setting (`fit_draw_distance`), so each mesh
## keeps what it was made with in `DRAW_BASE`: 0 for one drawn as far as
## the camera sees.
func _limit_draw_distance(map: Node3D) -> void:
	if not is_instance_valid(map):
		return
	_draw_bases(map)
	map.add_to_group(GameSettings.DRAWN_MAP_GROUP)
	fit_draw_distance(map)


## Gives each mesh under `root` that has none yet its draw distance for its
## size (`DRAW_BASE`), and takes the sun shadow off the smallest.
func _draw_bases(root: Node3D) -> void:
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		_draw_base(node as GeometryInstance3D)


func _draw_base(shape: GeometryInstance3D) -> void:
	if not (shape is MeshInstance3D or shape is MultiMeshInstance3D) or shape.has_meta(DRAW_BASE) \
			or shape.has_meta(OWN_LODS):
		return
	var base := shape.visibility_range_end
	if base <= 0.0:
		var mesh := shape as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			return
		var size := (mesh.global_transform * mesh.get_aabb()).size
		# A prop smaller than `shadow_min_size` casts no sun shadow: a
		# pebble's shadow is a few pixels, but it is drawn again in every
		# shadow split (on Ashfront the sun's shadows were nine draws in
		# ten).
		if maxf(size.x, maxf(size.y, size.z)) < shadow_min_size \
				and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var reach := maxf(size.x, maxf(size.y, size.z)) * draw_distance_per_metre
		base = maxf(reach, draw_distance_min) if reach < draw_distance_cap else 0.0
	shape.set_meta(DRAW_BASE, base)


## The meta `_limit_draw_distance` keeps a mesh's own draw distance in.
const DRAW_BASE := "draw_base"
## The meta on a mesh whose distances its model sets itself
## (`authored_lods`): `_limit_draw_distance` leaves it alone.
const OWN_LODS := "own_lods"


## A model built with its own levels of detail (`<Name>_LOD0`, `_LOD1`,
## `_LOD2`... as the outside art specs ask, docs/systems/worlds-and-war.md)
## and collision guides (`<Name>_COL...`): the guides are dropped (a world
## builds its own solids, on the server too) and each level is drawn from
## the distance the one before stops, `switch` (metres) giving where each
## level after the first takes over. The last is drawn to `reach` (0: as far
## as the camera sees). The distances are the model's own, never scaled by
## the detail setting, and carry no margins, so two levels never leave a gap
## between them: with a margin, a view first looking from within it of a
## switch drew neither level (a gate with no frame from 34 to 46 m).
static func authored_lods(model: Node3D, switch: Array, reach := 0.0) -> void:
	for found in model.find_children("*_COL*", "Node3D", true, false):
		found.get_parent().remove_child(found)
		found.queue_free()
	var levels: Array[GeometryInstance3D] = []
	for i in switch.size() + 1:
		var level := model.find_children("*_LOD%d" % i, "GeometryInstance3D", true, false)
		if level.is_empty():
			break
		levels.append(level[0] as GeometryInstance3D)
	for i in levels.size():
		var shape := levels[i]
		shape.set_meta(OWN_LODS, true)
		shape.visibility_range_begin = float(switch[i - 1]) if i > 0 else 0.0
		shape.visibility_range_end = float(switch[i]) if i < switch.size() and i < levels.size() - 1 else reach
		shape.visibility_range_begin_margin = 0.0
		shape.visibility_range_end_margin = 0.0
		shape.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


## Fits a dressed map's draw distances to the View distance setting
## (`GameSettings.detail_reach`, `big_reach`).
func fit_draw_distance(map: Node3D) -> void:
	if not is_instance_valid(map):
		return
	for node in map.find_children("*", "GeometryInstance3D", true, false):
		_fit_distance(node as GeometryInstance3D)


func _fit_distance(shape: GeometryInstance3D) -> void:
	if not shape.has_meta(DRAW_BASE):
		return
	var base: float = shape.get_meta(DRAW_BASE)
	var big := GameSettings.big_reach()
	var end := base * GameSettings.detail_reach() if base > 0.0 else big
	if big > 0.0:
		end = minf(end, big)
	shape.visibility_range_end = end
	shape.visibility_range_end_margin = end * 0.15
	if end > 0.0:
		shape.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## Merges the plain pieces standing right under `root` (a model built from
## boxes and shells that never move apart: a helmet, armor plates, a cooling
## pack, iron sights) into one mesh per material, so a model of thirty
## pieces costs a handful of draws in every pass, shadows included, and
## looks exactly the same. Only a piece with no children, no skin, no
## override or overlay, default layers and nothing faded or hidden is
## taken; anything else, and any node under a child that is not a piece
## (a cannon that turns), is left as it is. Pieces that differ in shadow
## casting or vertex format never share a mesh. With `keep_named`, a piece
## given a name of its own (a vehicle's "Thruster1", found by name and
## moved) is left out too. With `alike`, pieces whose plain materials
## (`StandardMaterial3D`) are set the same share a mesh even when each was
## given its own copy (a gun attachment's parts, `Gun.build_attachment`).
## With `lods`, a merged mesh of more than `LOD_FROM` triangles is given
## levels of detail (`_with_lods`), for a big model seen from far off (a
## vehicle). View only.
static func merge_pieces(root: Node3D, keep_named := false, alike := false, lods := false) -> void:
	if root == null:
		return
	var found := {}
	for child in root.get_children():
		_sort_piece(child as MeshInstance3D, found, keep_named, alike)
	for group: Array in _merge_groups(found):
		var mesh := _merged_mesh(group[1], _piece_material(group[1][0]))
		if mesh != null:
			_put_merged(root, group, _with_lods(mesh) if lods else mesh)


## `merge_pieces` for a place going up under the lane: the merging itself
## runs on another thread and each merged mesh goes in on a step of its own
## (`breathe`). Anywhere else it is `merge_pieces`. Awaited, by whoever goes on
## to use the merged meshes; `root` may still be out of the tree, which spares
## its pieces the way in and out of it.
func merge_spread(root: Node3D, keep_named := false, alike := false, lods := false) -> void:
	if not spread_dressing:
		merge_pieces(root, keep_named, alike, lods)
		return
	if not await breathe(root):
		return
	var found := {}
	var pieces := root.get_children()
	for i in pieces.size():
		_sort_piece(pieces[i] as MeshInstance3D, found, keep_named, alike)
		if i % 10 == 9 and not await breathe(root):
			return
	var groups := _merge_groups(found)
	var parts := []
	for group in groups:
		parts.append(_merge_parts(group[1]))
		if not await breathe(root):
			return
	var joined: Variant = await off_thread(root, func() -> Array: return parts.map(MeshArrays.joined))
	if joined == null:
		return
	var meshes: Array[ArrayMesh] = []
	for i in groups.size():
		meshes.append(_mesh_of(joined[i], _piece_material(groups[i][1][0])))
	if lods and not await _give_lods(root, meshes):
		return
	for i in groups.size():
		_put_merged(root, groups[i], meshes[i])
		if not await breathe(root):
			return


## Puts a piece `merge_pieces` may take with those it can share a mesh with:
## their key -> the pieces.
static func _sort_piece(piece: MeshInstance3D, into: Dictionary, keep_named: bool, alike: bool) -> void:
	if piece == null or not _mergeable(piece) or keep_named and not str(piece.name).begins_with("@"):
		return
	var mat := _piece_material(piece)
	var layout := _layout(MeshArrays.of(piece.mesh, 0))
	if mat == null or layout == "":
		return
	var key := "%s:%d:%s" % [_material_key(mat) if alike else str(mat.get_instance_id()), piece.cast_shadow, layout]
	if not into.has(key):
		into[key] = []
	(into[key] as Array).append(piece)


## The meshes to make of the pieces `sorted` (`_sort_piece`), those of one
## piece left out: [the mesh's number, its pieces] each.
static func _merge_groups(sorted: Dictionary) -> Array:
	var out := []
	var number := 0
	for key: String in sorted:
		if (sorted[key] as Array).size() >= 2:
			out.append([number, sorted[key]])
		number += 1
	return out


static func _put_merged(root: Node3D, group: Array, mesh: ArrayMesh) -> void:
	var merged := MeshInstance3D.new()
	merged.name = "Merged%d" % group[0]
	merged.mesh = mesh
	merged.cast_shadow = (group[1][0] as MeshInstance3D).cast_shadow
	root.add_child(merged)
	for piece: MeshInstance3D in group[1]:
		root.remove_child(piece)
		piece.free()


## A thing on show that never moves (a gun on a shop's rack, a machine in
## a showroom) baked whole: every visible mesh under `root`, however deep,
## becomes part of one mesh per material, which casts a shadow only with
## `shadows` (a machine big enough to need one under it) and, with `reach`
## over 0, is drawn only that far. A gun on a rack was eighty-odd
## draws in every pass, its shadows included; baked it is a handful. Only
## pieces `merge_pieces` would take are baked (no skin, overlay, fade or
## hidden piece; a piece's own draw distance gives way to `reach`); a piece
## left out stays as it is, its shadow off unless `shadows`. Pieces whose
## materials are set alike share a mesh even when each was given its own
## copy (a rig's worn parts, `_bake_key`). Lights,
## labels and other nodes are left alone. Call it once the thing is
## dressed; nothing under `root` may move afterwards. View only.
static func bake_still(root: Node3D, reach := 0.0, shadows := false) -> void:
	if root == null:
		return
	var plan := _still_plan(root, shadows)
	_put_still(root, plan, _still_arrays(plan), reach, shadows)


## The first third of `bake_still`: what is baked with what, [[material,
## [[a surface's arrays, where it sits], ...]] a group, the pieces taken].
## The middle one (`_still_arrays`) runs on any thread.
static func _still_plan(root: Node3D, shadows: bool) -> Array:
	var groups := {}
	var order: Array[String] = []
	var taken: Array[MeshInstance3D] = []
	for found in root.find_children("*", "MeshInstance3D", true, false):
		var piece := found as MeshInstance3D
		if not shadows:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not _still_piece(piece, root):
			continue
		var place := Transform3D.IDENTITY
		var at: Node = piece
		while at != root:
			place = (at as Node3D).transform * place
			at = at.get_parent()
		if place.basis.determinant() <= 0.0:
			continue
		var surfaces: Array = []
		for s in piece.mesh.get_surface_count():
			if piece.mesh is ArrayMesh and (piece.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				break
			var mat := piece.material_override
			if mat == null:
				mat = piece.get_surface_override_material(s)
			if mat == null:
				mat = piece.mesh.surface_get_material(s)
			var arrays := MeshArrays.of(piece.mesh, s)
			var layout := _layout(arrays)
			if mat == null or layout == "":
				break
			surfaces.append(["%s:%s" % [_bake_key(mat), layout], mat, arrays])
		if surfaces.size() != piece.mesh.get_surface_count():
			continue
		for surface: Array in surfaces:
			var key: String = surface[0]
			if not groups.has(key):
				groups[key] = [surface[1], []]
				order.append(key)
			(groups[key][1] as Array).append([surface[2], place])
		taken.append(piece)
	return [order.map(func(key: String) -> Array: return groups[key]), taken]


## Each group's one surface (`MeshArrays.joined`).
static func _still_arrays(plan: Array) -> Array:
	return (plan[0] as Array).map(func(group: Array) -> Array: return MeshArrays.joined(group[1]))


static func _put_still(root: Node3D, plan: Array, joined: Array, reach: float, shadows: bool) -> void:
	for i in joined.size():
		var merged := MeshInstance3D.new()
		merged.name = "Still%d" % i
		merged.mesh = _mesh_of(joined[i], plan[0][i][0])
		merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if reach > 0.0:
			merged.visibility_range_end = reach
			merged.visibility_range_end_margin = reach * 0.1
			merged.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(merged)
	# A piece holding others (a gun's body with its sights under it) only
	# stops drawing; a bare one goes.
	for held: Variant in plan[1]:
		if not is_instance_valid(held):
			continue
		var piece := held as MeshInstance3D
		if piece.get_child_count() > 0:
			piece.mesh = null
		else:
			piece.get_parent().remove_child(piece)
			piece.free()


## A weapon worn put away (`ActorSkin._stow`) baked into one mesh per
## material, as `bake_still` bakes a gun on a rack: a holstered rifle of
## ours was some fifty draws and a sidearm a dozen, on every body in a
## crowd. What moves or changes on its own is left as it is: a hidden or
## skinned piece, one with children or an overlay, one under a script, and
## a blade's folding surfaces (`set_extend`). Each piece keeps its shadow
## casting, layers and draw distance (`ActorSkin._gear_shadows` still finds
## the merged ones). The merged meshes are kept by what was merged (meshes,
## materials as set, places), so every body wearing the same model shares
## them and only the first pays for the merge. Call it once the model is
## dressed and placed in its holder; nothing under `root` may move
## afterwards. View only.
func bake_worn(root: Node3D) -> void:
	if root == null or not enabled:
		return
	var pieces: Array[MeshInstance3D] = []
	var places: Array[Transform3D] = []
	var mats: Array = []
	var signature := PackedStringArray()
	for found in root.find_children("*", "MeshInstance3D", true, false):
		var piece := found as MeshInstance3D
		var place := _worn_place(piece, root)
		if place.basis.determinant() <= 0.0:
			continue
		var own: Array[Material] = []
		for s in piece.mesh.get_surface_count():
			var mat := piece.material_override
			if mat == null:
				mat = piece.get_surface_override_material(s)
			if mat == null:
				mat = piece.mesh.surface_get_material(s)
			if mat == null or mat.has_meta("tech_fold") or mat.has_meta("tech_full") \
					or (piece.mesh is ArrayMesh and (piece.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES):
				own.clear()
				break
			own.append(mat)
		if own.is_empty():
			continue
		pieces.append(piece)
		places.append(place)
		mats.append(own)
		var keys := PackedStringArray()
		for mat: Material in own:
			keys.append(_bake_key(mat))
		signature.append("%d/%s/%d/%d/%.2f/%s" % [piece.mesh.get_instance_id(), ",".join(keys),
				piece.cast_shadow, piece.layers, piece.visibility_range_end, place])
	if pieces.size() < 2:
		return
	var sig := "\n".join(signature)
	var bake: Dictionary = _worn_bakes.get(sig, {})
	if bake.is_empty():
		bake = _bake_worn_meshes(pieces, places, mats)
		_worn_bakes[sig] = bake
	var taken: PackedInt32Array = bake["taken"]
	if taken.size() < 2:
		return
	for merged_at in (bake["meshes"] as Array).size():
		var entry: Array = bake["meshes"][merged_at]
		var merged := MeshInstance3D.new()
		merged.name = "Worn%d" % merged_at
		merged.mesh = entry[0]
		merged.cast_shadow = entry[1]
		merged.layers = entry[2]
		merged.visibility_range_end = entry[3]
		if entry[3] > 0.0:
			merged.visibility_range_end_margin = entry[4]
			merged.visibility_range_fade_mode = entry[5]
		root.add_child(merged)
	for i in taken:
		var piece := pieces[i]
		piece.get_parent().remove_child(piece)
		piece.free()


## Gives `part` the very meshes and materials the first part built under
## `key` was given, when it was built the same way (a rig is built afresh
## for every wearer, from its item alone). The renderer draws identical
## mesh and material pairs together, so a crowd's thirty jetpacks cost
## about what one does, where each with its own copies cost a draw for
## every piece. Only the meshes and materials set when this is called are
## shared: anything later set on a node (a storm accent, a cloak, a boot's
## refitted shell) is set on that node alone, as before. A part whose
## pieces differ from the first one's is left as it is. View only.
func share_alike(part: Node3D, key: String) -> void:
	if part == null or not enabled:
		return
	var pieces := part.find_children("*", "MeshInstance3D", true, false)
	var shape := PackedStringArray()
	for node in pieces:
		var piece := node as MeshInstance3D
		# Where it hangs by child order: a node named by Godot ("@Node3D@12")
		# is named differently in every copy.
		var at := ""
		var up: Node = piece
		while up != part:
			at = "%d/%s" % [up.get_index(), at]
			up = up.get_parent()
		shape.append("%s:%d:%s" % [at, piece.mesh.get_surface_count() if piece.mesh else -1, piece.get_aabb()])
	var sig := "|".join(shape)
	var first: Array = _alike.get(key, [])
	if first.is_empty():
		var kept: Array = []
		for node in pieces:
			var piece := node as MeshInstance3D
			var overrides: Array = []
			if piece.mesh != null:
				for i in piece.mesh.get_surface_count():
					overrides.append(piece.get_surface_override_material(i))
			kept.append([piece.mesh, piece.material_override, overrides])
		_alike[key] = [sig, kept]
		return
	if first[0] != sig:
		return
	var kept: Array = first[1]
	for k in pieces.size():
		var piece := pieces[k] as MeshInstance3D
		var entry: Array = kept[k]
		piece.mesh = entry[0]
		piece.material_override = entry[1]
		for i in (entry[2] as Array).size():
			piece.set_surface_override_material(i, entry[2][i])


## Where `piece` sits under `root`, or a flat transform (left out) when it is
## not one `bake_worn` may take.
static func _worn_place(piece: MeshInstance3D, root: Node3D) -> Transform3D:
	var flat := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	if piece.mesh == null or piece.mesh.get_surface_count() == 0 or piece.get_child_count() > 0 \
			or piece.skin != null or piece.material_overlay != null or piece.transparency != 0.0 \
			or piece.get_script() != null:
		return flat
	if piece.mesh is ArrayMesh and (piece.mesh as ArrayMesh).get_blend_shape_count() > 0:
		return flat
	var place := Transform3D.IDENTITY
	var at: Node = piece
	while at != root:
		if at == null or not at is Node3D or at is Skeleton3D or at is BoneAttachment3D \
				or not (at as Node3D).visible or (at != piece and at.get_script() != null):
			return flat
		place = (at as Node3D).transform * place
		at = at.get_parent()
	return place


## The merge behind `bake_worn`: {"taken": which pieces went in (by their
## place in `pieces`), "meshes": [mesh, shadow casting, layers, draw
## distance, its margin, its fade] for each merged mesh}.
func _bake_worn_meshes(pieces: Array[MeshInstance3D], places: Array[Transform3D], mats: Array) -> Dictionary:
	var groups := {}
	var order: Array[String] = []
	var taken := PackedInt32Array()
	for i in pieces.size():
		var piece := pieces[i]
		var surfaces: Array = []
		for s in piece.mesh.get_surface_count():
			var arrays := MeshArrays.of(piece.mesh, s)
			var layout := _layout(arrays)
			if layout == "":
				break
			var mat: Material = mats[i][s]
			surfaces.append(["%s:%s:%d:%d:%.2f" % [_bake_key(mat), layout, piece.cast_shadow, piece.layers,
					piece.visibility_range_end], mat, arrays])
		if surfaces.size() != piece.mesh.get_surface_count():
			continue
		for surface: Array in surfaces:
			var key: String = surface[0]
			if not groups.has(key):
				groups[key] = [surface[1], [], piece]
				order.append(key)
			(groups[key][1] as Array).append([surface[2], places[i]])
		taken.append(i)
	var meshes: Array = []
	for key in order:
		var group: Array = groups[key]
		var first: MeshInstance3D = group[2]
		meshes.append([_joined_mesh(group[1], group[0]), first.cast_shadow, first.layers,
				first.visibility_range_end, first.visibility_range_end_margin, first.visibility_range_fade_mode])
	return {"taken": taken, "meshes": meshes}


## A material by what it is set to, so copies set alike bake together: a
## plain one as `_material_key`, a shader one by its shader and every
## parameter it was given.
static func _bake_key(mat: Material) -> String:
	var shader := mat as ShaderMaterial
	if shader == null:
		return _material_key(mat)
	var set_to: Array = [shader.shader, shader.next_pass, shader.render_priority]
	for name in _uniform_names(shader.shader):
		set_to.append(shader.get_shader_parameter(name))
	return "s%d" % _alike_number(set_to)


static func _still_piece(piece: MeshInstance3D, root: Node3D) -> bool:
	if piece.mesh == null or not piece.is_visible_in_tree() or piece.skin != null \
			or piece.material_overlay != null or piece.transparency != 0.0 or piece.layers != 1 \
			or piece.get_script() != null:
		return false
	if piece.mesh is ArrayMesh and (piece.mesh as ArrayMesh).get_blend_shape_count() > 0:
		return false
	# Under a skeleton it is posed, never still.
	var at: Node = piece.get_parent()
	while at != null and at != root:
		if at is Skeleton3D or at is BoneAttachment3D or not at is Node3D:
			return false
		at = at.get_parent()
	return at == root


## RigModel builds identical rigid geometry for each jetpack item. Only the
## shell and the two fixed bell assemblies share this shadow. Fitted straps,
## the display and the flames on the markers retain their own visibility.
var _jetpack_shadows := {}


func combine_jetpack_shadow(pack: Node3D, id: String) -> void:
	var roots: Array[Node3D] = [pack]
	for nozzle in RigModel.nozzles(pack):
		var bell := nozzle.get_parent() as Node3D
		if bell != null and not roots.has(bell):
			roots.append(bell)
	var pieces: Array[MeshInstance3D] = []
	for root in roots:
		for child in root.get_children():
			if child is MeshInstance3D and _hung_casts(child, pack):
				pieces.append(child)
	if pieces.size() < 2:
		return
	if not _jetpack_shadows.has(id):
		var parts := []
		for piece in pieces:
			var place := _relative(pack, piece)
			for s in piece.mesh.get_surface_count():
				var source := MeshArrays.of(piece.mesh, s)
				# Keep positions and normals for shadow bias. Materials and UVs
				# belong to the original meshes, which still draw normally.
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_INDEX]:
					arrays[slot] = source[slot]
				parts.append([arrays, place])
		_jetpack_shadows[id] = _joined_mesh(parts, null)
	var shadow := MeshInstance3D.new()
	shadow.name = "JetpackShadow"
	shadow.mesh = _jetpack_shadows[id]
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	pack.add_child(shadow)
	for piece in pieces:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Still pieces hung on a skeleton's bones (`BoneAttachment3D`s, an exo
## suit's struts and joints, a walker's hull) as one shadow-only skinned
## surface: each piece's vertices placed where it sits on its bone and
## bound to that bone alone, so the copy moves exactly as the pieces do.
## [mesh, skin, the pieces used], or [] for fewer than two. Every piece
## must stay put on its bone: one that moves on its own is left out by the
## caller (`skip`: nodes whose pieces are left out). Only positions and normals are kept (the shadow pass's normal
## bias reads them).
static func hung_shadow(skeleton: Skeleton3D, attaches: Array, skip: Array = []) -> Array:
	var used: Array[MeshInstance3D] = []
	var skin := Skin.new()
	var binds := {}
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	# The bind of each surface taken, and how many corners it has.
	var bound: Array[Vector2i] = []
	for node: Variant in attaches:
		var attach := node as BoneAttachment3D
		if attach == null or attach.get_parent() != skeleton or attach.use_external_skeleton:
			continue
		var bone := skeleton.find_bone(attach.bone_name)
		if bone < 0:
			continue
		for found in attach.find_children("*", "MeshInstance3D", true, false):
			var piece := found as MeshInstance3D
			if not _hung_casts(piece, attach) or skip.any(func(n: Node) -> bool: return n == piece or n.is_ancestor_of(piece)):
				continue
			# Where the piece sits on its bone: its transforms up to the
			# attachment, which follows the bone.
			var place := Transform3D.IDENTITY
			var at: Node = piece
			while at != attach:
				place = (at as Node3D).transform * place
				at = at.get_parent()
			# A stretched piece's normals come out longer or shorter, which the
			# mesh does not keep.
			var turn := Transform3D(place.basis.inverse().transposed(), Vector3.ZERO)
			if not binds.has(bone):
				binds[bone] = skin.get_bind_count()
				skin.add_bind(bone, Transform3D.IDENTITY)
			for s in piece.mesh.get_surface_count():
				var arrays := MeshArrays.of(piece.mesh, s)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var base := verts.size()
				verts.append_array(place * points)
				bound.append(Vector2i(binds[bone], points.size()))
				var own_normals: Variant = arrays[Mesh.ARRAY_NORMAL]
				if own_normals is PackedVector3Array and (own_normals as PackedVector3Array).size() == points.size():
					normals.append_array(turn * (own_normals as PackedVector3Array))
				else:
					normals.resize(verts.size())
					for v in range(base, verts.size()):
						normals[v] = Vector3.UP
				var own_index: Variant = arrays[Mesh.ARRAY_INDEX]
				if own_index is PackedInt32Array and not (own_index as PackedInt32Array).is_empty():
					for v: int in own_index:
						indices.append(base + v)
				else:
					for v in points.size():
						indices.append(base + v)
			used.append(piece)
	if used.size() < 2:
		return []
	# Four bones a corner, of which only the first holds it.
	var bones := PackedInt32Array()
	bones.resize(verts.size() * 4)
	bones.fill(0)
	var weights := PackedFloat32Array()
	weights.resize(verts.size() * 4)
	weights.fill(0.0)
	var slot := 0
	for surface in bound:
		for v in surface.y:
			bones[slot] = surface.x
			weights[slot] = 1.0
			slot += 4
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	out[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return [mesh, skin, used]


## Whether a hung piece is still and casts its own shadow, so it can be
## folded into `hung_shadow`: drawn, triangles, not skinned, mirrored or
## scripted, and nothing between it and its bone scripted either.
static func _hung_casts(piece: MeshInstance3D, attach: Node) -> bool:
	if piece.mesh == null or not piece.visible or piece.skin != null \
			or piece.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
			or piece.layers != 1 or piece.transparency != 0.0 or piece.get_script() != null:
		return false
	for s in piece.mesh.get_surface_count():
		if piece.mesh is ArrayMesh and ((piece.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES \
				or (piece.mesh as ArrayMesh).get_blend_shape_count() > 0):
			return false
	var at := piece.get_parent()
	while at != attach:
		if at == null or at.get_script() != null or not (at as Node3D).visible:
			return false
		at = at.get_parent()
	return true


## Skinned parts on one skeleton merged into one surface with one skin, for
## a body's shadow (`ActorSkin._update_shadow_body`): [mesh, skin, the parts
## used], or [] when fewer than two surfaces would be saved. Only positions,
## normals, bones and weights are kept: a shadow needs nothing else. Made
## once for each set of part meshes and shared by every body wearing them.
## Awaited: with a picture to draw the corners are gone through on another
## thread, frames going on meanwhile (a crowd's were over a second of the
## Concourse's arrival).
var _shadow_bodies := {}
## The ones being made on another thread: anyone dressed alike waits for it.
var _shadows_due := {}


func shadow_body(parts: Array[MeshInstance3D]) -> Array:
	var used: Array[MeshInstance3D] = []
	var surfaces := 0
	for part in parts:
		if part.skin != null and part.transform.is_equal_approx(parts[0].transform):
			used.append(part)
			surfaces += part.mesh.get_surface_count()
	if surfaces < 2:
		return []
	var skeleton := used[0].get_node_or_null(used[0].skeleton) as Skeleton3D
	if skeleton == null:
		return []
	var ids := []
	for part in used:
		ids.append_array([part.mesh.get_rid().get_id(), part.skin.get_instance_id()])
	ids.append(skeleton.get_bone_count())
	var key := hash(ids)
	while _shadows_due.has(key):
		await get_tree().process_frame
	var cached: Variant = _shadow_bodies.get(key)
	if cached != null:
		return [cached[0], cached[1], used]
	var eight := false
	var pieces := []
	for part in used:
		for i in part.mesh.get_surface_count():
			if part.mesh.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS:
				eight = true
			var arrays := MeshArrays.of(part.mesh, i)
			if arrays[Mesh.ARRAY_BONES] != null and arrays[Mesh.ARRAY_WEIGHTS] != null \
					and not (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
				pieces.append([arrays, part.skin])
	if pieces.is_empty():
		return []
	_shadows_due[key] = true
	var out: Variant = await off_thread(used[0], _shadow_arrays.bind(pieces, 8 if eight else 4), on_workers())
	_shadows_due.erase(key)
	if out == null:
		return []
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out[0], [], {},
			Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if eight else 0)
	_shadow_bodies[key] = [mesh, out[1]]
	return [mesh, out[1], used]


## `shadow_body`'s one surface and its skin, [arrays, skin], from `pieces`,
## each [a surface's arrays, the skin it hangs by], `per` bones a corner.
## Runs on any thread.
static func _shadow_arrays(pieces: Array, per: int) -> Array:
	var skin := Skin.new()
	# Each skin's binds -> where they are in the shared one. Parts from one
	# body file have the same bones in the same rest, so most are shared.
	var remaps := {}
	var binds := {}
	for piece: Array in pieces:
		var own: Skin = piece[1]
		if remaps.has(own):
			continue
		var remap := PackedInt32Array()
		for b in own.get_bind_count():
			var bind_name := own.get_bind_name(b)
			var bone := own.get_bind_bone(b)
			var pose := own.get_bind_pose(b)
			# To a tenth of a millimetre: the same bone's rest differs by a
			# hair from one body file to the next.
			var bind := [bind_name, bone, pose.basis.x.snappedf(0.0001), pose.basis.y.snappedf(0.0001),
					pose.basis.z.snappedf(0.0001), pose.origin.snappedf(0.0001)]
			if not binds.has(bind):
				binds[bind] = skin.get_bind_count()
				if bind_name != &"":
					skin.add_named_bind(bind_name, pose)
				else:
					skin.add_bind(bone, pose)
			remap.append(binds[bind])
		remaps[own] = remap
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	for piece: Array in pieces:
		var arrays: Array = piece[0]
		var remap: PackedInt32Array = remaps[piece[1]]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var base := verts.size()
		verts.append_array(points)
		if arrays[Mesh.ARRAY_NORMAL] != null:
			normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		else:
			normals.resize(verts.size())
		var own_bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var own_weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var own_per := own_bones.size() / points.size()
		for v in points.size():
			for k in per:
				if k < own_per:
					var bind := own_bones[v * own_per + k]
					bones.append(remap[bind] if bind < remap.size() else 0)
					weights.append(own_weights[v * own_per + k])
				else:
					bones.append(0)
					weights.append(0.0)
		var own_index: Variant = arrays[Mesh.ARRAY_INDEX]
		if own_index == null:
			for v in points.size():
				indices.append(base + v)
		else:
			for v: int in own_index:
				indices.append(base + v)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	out[Mesh.ARRAY_INDEX] = indices
	return [out, skin]


## One mesh of `pieces` (one surface each, the same format), each placed by
## its transform under the shared parent: positions moved, normals by the
## inverse transpose (so a stretched cylinder stays lit as it was) and
## tangents turned with the piece.
static func _merged_mesh(pieces: Array, mat: Material) -> ArrayMesh:
	return _joined_mesh(_merge_parts(pieces), mat)


static func _merge_parts(pieces: Array) -> Array:
	return pieces.map(func(piece: MeshInstance3D) -> Array: return [MeshArrays.of(piece.mesh, 0), piece.transform])


## One mesh in `mat` from `parts`, each [a surface's arrays, where it sits].
## Every part must carry the same arrays (`_layout`).
static func _joined_mesh(parts: Array, mat: Material) -> ArrayMesh:
	return _mesh_of(MeshArrays.joined(parts), mat)


static func _mesh_of(arrays: Array, mat: Material) -> ArrayMesh:
	var mesh := MeshArrays.mesh_of(arrays, mat, GearShapes.SURFACE_FORMAT if _is_worn(arrays) else 0)
	MeshArrays.keep(mesh, 0, arrays)
	return mesh


## What a one-surface piece is drawn in: its override, else its surface's.
## A merged mesh needs more triangles than this to be given levels of
## detail: a few boxes gain nothing from them.
const LOD_FROM := 400
## Merged meshes given levels of detail, by their points and material, so
## every vehicle of a kind shares one and makes it once.
static var _lod_meshes := {}


## `mesh` (one surface) with levels of detail made for it, as Godot's import
## makes them, or `mesh` itself when it is small. The same shape is made
## once (`_lod_meshes`).
static func _with_lods(mesh: ArrayMesh) -> ArrayMesh:
	var key := _lod_key(mesh)
	if key < 0:
		return mesh
	if not _lod_meshes.has(key):
		_lod_meshes[key] = _levels_of(MeshArrays.of(mesh, 0), mesh.surface_get_material(0), mesh.surface_get_format(0)).get_mesh()
	return _lod_meshes[key]


## `mesh` in `_lod_meshes`: its points and its material. -1 for a small one.
static func _lod_key(mesh: ArrayMesh) -> int:
	var arrays := MeshArrays.of(mesh, 0)
	var index: Variant = arrays[Mesh.ARRAY_INDEX]
	if index == null or (index as PackedInt32Array).size() / 3 <= LOD_FROM:
		return -1
	var mat := mesh.surface_get_material(0)
	return hash([arrays[Mesh.ARRAY_VERTEX], index, mat.get_instance_id() if mat != null else 0])


## The levels worked out, on any thread; `get_mesh` is the main thread's.
static func _levels_of(arrays: Array, mat: Material, format: int) -> ImporterMesh:
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat, "", format)
	made.generate_lods(25.0, 0.0, [])
	return made


## `_with_lods` for each of `meshes`, in place, the levels nobody has made yet
## worked out on another thread. Awaited; false if `root` went meanwhile.
func _give_lods(root: Node, meshes: Array[ArrayMesh]) -> bool:
	var due := {}
	for mesh in meshes:
		var key := _lod_key(mesh)
		if key >= 0 and not _lod_meshes.has(key):
			due[key] = _levels_of.bind(MeshArrays.of(mesh, 0), mesh.surface_get_material(0), mesh.surface_get_format(0))
	if not due.is_empty():
		var made: Variant = await off_thread(root, func() -> Array: return due.values().map(func(work: Callable) -> ImporterMesh: return work.call()))
		if made == null:
			return false
		for i in due.size():
			# The same shape may have been made for another meanwhile.
			if not _lod_meshes.has(due.keys()[i]):
				_lod_meshes[due.keys()[i]] = (made[i] as ImporterMesh).get_mesh()
	for i in meshes.size():
		meshes[i] = _with_lods(meshes[i])
	return true


## A plain material by what it is set to (every stored property), so two
## copies set alike give the same key; any other material by itself.
static func _material_key(mat: Material) -> String:
	if not mat is StandardMaterial3D:
		return str(mat.get_instance_id())
	if _plain_settings.is_empty():
		for prop: Dictionary in ClassDB.class_get_property_list("StandardMaterial3D"):
			# (Its emission intensity can only be asked for with physical
			# light units, which the game does not use.)
			if int(prop["usage"]) & PROPERTY_USAGE_STORAGE and prop["name"] not in ["resource_name", "emission_intensity"]:
				_plain_settings.append(StringName(prop["name"]))
	var set_to := []
	for name in _plain_settings:
		set_to.append(mat.get(name))
	return "p%d" % _alike_number(set_to)


## What a plain material can be set to: asked once, since a merge compares
## every piece's material and Godot writes the whole list out each time.
static var _plain_settings: Array[StringName] = []
## Values -> the number they were given (`_alike_number`).
static var _alike_numbers := {}


## The same number for the same values, objects by which one they are.
static func _alike_number(values: Array) -> int:
	var written := var_to_bytes(values)
	if not _alike_numbers.has(written):
		_alike_numbers[written] = _alike_numbers.size()
	return _alike_numbers[written]


static func _piece_material(piece: MeshInstance3D) -> Material:
	if piece.material_override != null:
		return piece.material_override
	var mat := piece.get_surface_override_material(0)
	return mat if mat != null else piece.mesh.surface_get_material(0)


## Which arrays a surface carries, as a key; "" for one that cannot be
## merged (skinned, or with custom channels other than worn gear's,
## `GearShapes.SURFACE_FORMAT`, which `_joined_mesh` carries).
static func _layout(arrays: Array) -> String:
	for skip in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_CUSTOM3]:
		if arrays[skip] != null:
			return ""
	var key := ""
	if _is_worn(arrays):
		key = "worn"
	elif arrays[Mesh.ARRAY_CUSTOM0] != null or arrays[Mesh.ARRAY_CUSTOM1] != null or arrays[Mesh.ARRAY_CUSTOM2] != null:
		return ""
	for kind in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
		key += "1" if arrays[kind] != null else "0"
	return key


## Whether these are worn gear's arrays (`GearShapes.surface`).
static func _is_worn(arrays: Array) -> bool:
	return arrays[Mesh.ARRAY_CUSTOM0] is PackedFloat32Array and arrays[Mesh.ARRAY_CUSTOM1] is PackedByteArray \
			and arrays[Mesh.ARRAY_CUSTOM2] is PackedFloat32Array


static func _mergeable(piece: MeshInstance3D) -> bool:
	return piece.mesh != null and piece.mesh.get_surface_count() == 1 \
			and (piece.mesh is PrimitiveMesh or (piece.mesh is ArrayMesh
				and (piece.mesh as ArrayMesh).surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES)) \
			and piece.transform.basis.determinant() > 0.0 \
			and piece.visible and piece.get_child_count() == 0 and piece.skin == null \
			and piece.material_overlay == null \
			and piece.transparency == 0.0 and piece.layers == 1 and piece.visibility_range_end == 0.0 \
			and (not piece.mesh is ArrayMesh or (piece.mesh as ArrayMesh).get_blend_shape_count() == 0) \
			and piece.get_script() == null


# --- Surfaces -----------------------------------------------------------------

## A world-space PBR material. `opts` may set: tint (Color), scale (float),
## blend (surface kind to mix in), blend_amount, wetness, snow, snow_patchy,
## grime, wear (0..1, how much of the texture's chips and stains shows),
## saturation, metal (overrides the kind's metalness),
## rough_mult, lit_windows (chance 0..1), window_glow (Color).
func surface(kind: String, opts := {}) -> Material:
	var key := kind + str(opts)
	if _materials.has(key):
		return _materials[key]
	var def: Dictionary = SURFACES.get(kind, SURFACES["concrete"])
	var tint: Color = opts.get("tint", Color.WHITE)
	var mat: Material
	if not enabled:
		var plain := StandardMaterial3D.new()
		plain.albedo_color = tint * 0.5
		mat = plain
	else:
		var sm := ShaderMaterial.new()
		sm.shader = SURFACE_SHADER
		_set_textures(sm, "", def["tex"])
		sm.set_shader_parameter("noise_tex", _noise_texture())
		sm.set_shader_parameter("tint", tint)
		sm.set_shader_parameter("tex_scale", opts.get("scale", def["scale"]))
		sm.set_shader_parameter("metal", opts.get("metal", def.get("metal", 0.0)))
		sm.set_shader_parameter("rough_mult", opts.get("rough_mult", 1.0))
		sm.set_shader_parameter("wetness", opts.get("wetness", 0.0))
		sm.set_shader_parameter("snow", opts.get("snow", 0.0))
		if opts.has("snow_color"):
			sm.set_shader_parameter("snow_color", (opts["snow_color"] as Color).srgb_to_linear())
		sm.set_shader_parameter("grime", opts.get("grime", 0.4))
		sm.set_shader_parameter("wear", opts.get("wear", 1.0))
		sm.set_shader_parameter("snow_patchy", opts.get("snow_patchy", 0.0))
		sm.set_shader_parameter("saturation", opts.get("saturation", 0.8))
		sm.set_shader_parameter("window_lit_chance", opts.get("lit_windows", 0.05))
		sm.set_shader_parameter("window_glow", opts.get("window_glow", Color(1.0, 0.62, 0.3)))
		if opts.has("blend"):
			var other: Dictionary = SURFACES.get(opts["blend"], def)
			_set_textures(sm, "blend_", other["tex"])
			sm.set_shader_parameter("blend_amount", opts.get("blend_amount", 0.5))
		if opts.get("masked", false):
			# Masks painted in the model's vertices (`weathered.py`), "under"
			# the surface that shows where its coat has come off.
			sm.set_shader_parameter("masked", true)
			if opts.has("under"):
				var bare: Dictionary = SURFACES.get(opts["under"], def)
				_set_textures(sm, "blend_", bare["tex"])
				sm.set_shader_parameter("has_under", true)
				sm.set_shader_parameter("under_scale", bare["scale"])
		mat = sm
	# So a round striking it knows what it is made of (`StruckGround`).
	mat.set_meta(StruckGround.SURFACE_META, kind)
	_materials[key] = mat
	return mat


## True where `kind`'s texture set is in the game (`SURFACES`): a set
## exported later than the code that asks for it falls back to a plain
## colour until then.
func has_surface(kind: String) -> bool:
	var def: Variant = SURFACES.get(kind)
	return def != null and ResourceLoader.exists(TEXTURES + str(def["tex"]) + "/Color.jpg")


## Frozen water: a river's or a lake's sheet of ice (`ice_sheet.gdshader`),
## safe ice (RiverIce) and young black ice (ThinIce) from Material Maker.
## The mesh carries its UV in metres (across and along a river, or x and z
## on a lake), UV2.x how far inside the thin ice a vertex is in metres
## (below 0 for safe ice) and COLOR.r the snow drifted onto it at a bank,
## and needs tangents. Options: "tint" (the safe ice), "dust" (how much
## wind-blown snow lies on it, 0 to 1) and "lamps" (up to 8, each a lamp
## whose light lies on the ice, w how strong). Plain dark ice where Look is
## off.
func ice_sheet(opts := {}) -> Material:
	var key := "ice_sheet" + str(opts)
	if _materials.has(key):
		return _materials[key]
	var mat: Material
	if not enabled:
		var plain := StandardMaterial3D.new()
		plain.albedo_color = Color(0.4, 0.55, 0.65)
		mat = plain
	else:
		var sm := ShaderMaterial.new()
		sm.shader = ICE_SHEET_SHADER
		for part: Array in [["safe_", "RiverIce"], ["thin_", "ThinIce"]]:
			var dir := TEXTURES + String(part[1]) + "/"
			sm.set_shader_parameter(part[0] + "albedo", load(dir + "Color.jpg"))
			sm.set_shader_parameter(part[0] + "normal", load(dir + "NormalGL.jpg"))
			sm.set_shader_parameter(part[0] + "rough", load(dir + "Roughness.jpg"))
		sm.set_shader_parameter("noise_tex", _noise_texture())
		sm.set_shader_parameter("tint", opts.get("tint", Color.WHITE))
		sm.set_shader_parameter("dust", opts.get("dust", 0.3))
		sm.set_shader_parameter("lamps", opts.get("lamps", PackedVector4Array()))
		mat = sm
	_materials[key] = mat
	return mat

## Turns a box mesh into a building face: windows are laid out from its size.
func make_building(mesh_node: MeshInstance3D, size: Vector3, seed_value: float) -> void:
	if not enabled:
		return
	mesh_node.set_instance_shader_parameter("box_size", size)
	mesh_node.set_instance_shader_parameter("seed", seed_value)


func _set_textures(mat: ShaderMaterial, prefix: String, tex: String) -> void:
	var dir := TEXTURES + tex + "/"
	mat.set_shader_parameter(prefix + "albedo_tex", load(dir + "Color.jpg"))
	mat.set_shader_parameter(prefix + "normal_tex", load(dir + "NormalGL.jpg"))
	# A scan without a roughness map is evenly rough (the shader's white).
	if prefix == "" and ResourceLoader.exists(dir + "Roughness.jpg"):
		mat.set_shader_parameter("rough_tex", load(dir + "Roughness.jpg"))


func _noise_texture() -> Texture2D:
	if _noise == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		_noise = noise_picture("wear", 512, noise)
	return _noise


## A picture of `noise` that tiles, `across` pixels a side, for shaders to
## read, kept for good by its `title` (so a title always comes with the same
## noise). In place of a `NoiseTexture2D`, which works its first picture out
## on the game's own thread whatever its settings say: a storm's was 74 ms of
## one frame in every trip to its world. This one is worked out on another
## thread while decoration is spread under the lane (`off_thread`), blank
## until it is done.
func noise_picture(title: String, across: int, noise: FastNoiseLite) -> ImageTexture:
	if _noise_kept.has(title):
		return _noise_kept[title]
	var picture := ImageTexture.new()
	_noise_kept[title] = picture
	var job := func() -> Image:
		var image := noise.get_seamless_image(across, across)
		image.generate_mipmaps()
		return image
	_draw_noise(job, picture.set_image)
	return picture


## The same as a block of `size` pixels, for fog: in place of a
## `NoiseTexture3D`.
func noise_block(title: String, size: Vector3i, noise: FastNoiseLite) -> ImageTexture3D:
	if _noise_kept.has(title):
		return _noise_kept[title]
	var block := ImageTexture3D.new()
	_noise_kept[title] = block
	var job := func() -> Array[Image]: return noise.get_seamless_image_3d(size.x, size.y, size.z)
	var show := func(slices: Array[Image]) -> void:
		block.create(slices[0].get_format(), size.x, size.y, size.z, false, slices)
	_draw_noise(job, show)
	return block


func _draw_noise(job: Callable, show: Callable) -> void:
	var drawn: Variant = await off_thread(self, job)
	if drawn != null:
		show.call(drawn)


# --- Atmosphere ---------------------------------------------------------------

## Sky, fog, sun and post-processing for a map. Keys, all optional:
##   sky (hdr file name), sky_tint, sky_energy, sky_saturation, sky_rotation,
##   clouds (a file made by `tools/sky_clouds`) for a worked-out city sky in
##   place of the photo, sky_look (its own colours, stars and moon: the
##   uniforms of `city_sky.gdshader`),
##   fog_color, fog_density, fog_depth_begin, fog_depth_end, fog_depth_curve,
##   fog_height, fog_height_density, haze_height,
##   sun_color, sun_energy, sun_angles (degrees),
##   ambient_color, ambient_energy, exposure, saturation, contrast, glow,
##   actor_rim (a faint rim of the fog's colour round every figure's edges,
##   up close as far off, so a dark suit against a bright haze keeps its
##   outline; 0, none, unless a mood asks).
## `fog_depth_end` above `fog_depth_begin` selects depth fog: nothing until
## the begin distance, solid (times `fog_density`) at the end. Godot
## multiplies that curve by `fog_density`, so in depth mode density is an
## opacity at the far end (about 0.6 to 0.9), not the small exponential
## number. Without a depth range, `fog_density` is exponential. Height fog
## is a ground layer under `fog_height` and never replaces the depth falloff
## above it. The war end of a blend is passed through `soften_storm`, so a
## mood cannot ask for a whiteout.
## `war` holds the same keys for the same place in the middle of a battle.
## When it is given, the mood blends from `p` towards it as the map's
## "war_intensity" meta climbs from 0 to 1, and a column of smoke stands over
## its "war_centre" meta. Whoever runs the world sets those metas; nothing
## here knows who.
## `storm` holds the same keys for the thick of a storm crossing the map
## (DESIGN.md "Weather: ash storms"). The mood blends towards it by the
## map's "weather_here" meta (set by `WeatherView`: how far into a storm the
## camera is), through `soften_weather`, which lets it close in to about
## 70 m but no closer.
## On a headless server this only adds a plain sun, which nothing sees.
func atmosphere(parent: Node3D, p := {}, war := {}, storm := {}, close := {}) -> void:
	set_night(float(p.get("night", 0.0)))
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = p.get("sun_angles", Vector3(-45, 30, 0))
	sun.light_color = p.get("sun_color", Color.WHITE)
	sun.light_energy = p.get("sun_energy", 1.0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.add_to_group(GameSettings.SUN_GROUP)
	GameSettings.fit_sun(sun, 140.0)
	sun.shadow_blur = 1.5
	parent.add_child(sun)
	if not enabled:
		return

	var sky_mat := ShaderMaterial.new()
	if p.has("clouds"):
		sky_mat.shader = CITY_SKY_SHADER
		sky_mat.set_shader_parameter("clouds", load("res://assets/sky/" + p.clouds))
		var own: Dictionary = p.get("sky_look", {})
		for key: String in own:
			sky_mat.set_shader_parameter(key, own[key])
	else:
		sky_mat.shader = SKY_SHADER
		sky_mat.set_shader_parameter("panorama", load("res://assets/sky/" + p.get("sky", "kloppenheim_06_puresky_2k.hdr")))
	sky_mat.set_shader_parameter("rotation", p.get("sky_rotation", 0.0))
	sky_mat.set_shader_parameter("haze_height", p.get("haze_height", 0.22))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = tonemapper
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0
	env.fog_sun_scatter = p.get("sun_scatter", 0.15)
	env.fog_height = p.get("fog_height", 30.0)
	env.fog_height_density = p.get("fog_height_density", 0.0)
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.6
	env.ssao_power = 1.6
	bounce(env)
	env.glow_enabled = true
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	var world_env := WorldEnvironment.new()
	world_env.name = "Atmosphere"
	world_env.environment = env
	world_env.add_to_group(GameSettings.ATMOSPHERE_GROUP)
	GameSettings.fit_atmosphere(world_env)
	parent.add_child(world_env)
	parent.add_child(edge_ink())
	var calm := mood_values(p)
	weather_cover = 0.0
	close_cover = 0.0
	apply_mood(calm, env, sky_mat, sun)
	if war.is_empty() and storm.is_empty() and close.is_empty():
		return
	var mood := WarMood.new()
	mood.name = "WarMood"
	mood.follow = storm_follow
	mood.calm = calm
	mood.war = soften_storm(mood_values(war, calm)) if not war.is_empty() else calm
	mood.storm = soften_weather(mood_values(storm, calm)) if not storm.is_empty() else {}
	mood.close = mood_values(close, calm) if not close.is_empty() else {}
	mood.env = env
	mood.sky_mat = sky_mat
	mood.sun = sun
	mood.ink = parent.get_node_or_null("EdgeInk") as MeshInstance3D
	parent.add_child(mood)
	if not war.is_empty():
		mood.column = _war_column()
		mood.add_child(mood.column)


## Sets up `env`'s bounce light (screen-space indirect light); whether it
## is on is `GameSettings.bounce_light`, through `fit_atmosphere`.
func bounce(env: Environment) -> void:
	env.ssil_intensity = bounce_intensity
	env.ssil_radius = bounce_radius
	env.ssil_normal_rejection = 1.0
	env.ssil_sharpness = 0.98


## The edge ink over an outdoor map (`assets/shaders/edge_ink.gdshader`): a
## quad the shader stretches over whatever camera draws it, so every view of
## the map gets the same outlines on far shapes. It is in the group
## "edge_ink", shown while `GameSettings.ink_shown()`. Drawn first of the
## see-through things, so glass, holograms and effects stay on top of it.
func edge_ink() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mat := ShaderMaterial.new()
	mat.shader = EDGE_INK_SHADER
	mat.render_priority = Material.RENDER_PRIORITY_MIN
	quad.material = mat
	quad.custom_aabb = AABB(Vector3(-1.0, -1.0, -1.0) * 1.0e5, Vector3.ONE * 2.0e5)
	var ink := MeshInstance3D.new()
	ink.name = "EdgeInk"
	ink.mesh = quad
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink.extra_cull_margin = 16384.0
	ink.add_to_group("edge_ink")
	ink.visible = GameSettings.ink_shown()
	return ink


## The part of an atmosphere that can shift while a world runs, with every
## key filled in. Keys missing from `p` come from `fallback`, or from the
## defaults when there is none.
func mood_values(p: Dictionary, fallback := {}) -> Dictionary:
	var fog: Color = p.get("fog_color", fallback.get("fog_color", Color(0.5, 0.5, 0.5)))
	var base := {
		"sky_tint": Color.WHITE, "sky_energy": 1.0, "sky_saturation": 1.0,
		"fog_color": fog, "fog_density": 0.01,
		"fog_depth_begin": 0.0, "fog_depth_end": 0.0, "fog_depth_curve": 1.0,
		"fog_height": 0.0, "fog_height_density": 0.0, "haze_height": 0.22,
		"sun_color": Color.WHITE, "sun_energy": 1.0,
		"ambient_color": fog.lerp(Color.WHITE, 0.4), "ambient_energy": 1.0,
		"exposure": 1.0, "saturation": 0.9, "contrast": 1.08, "glow": 0.7,
		"sky_fill": sky_fill, "actor_rim": 0.0,
	}
	var out := {}
	for key: String in base:
		out[key] = p.get(key, fallback.get(key, base[key]))
	return out


## A mood part of the way from `a` to `b`.
func blend_moods(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key: String in a:
		out[key] = lerp(a[key], b.get(key, a[key]), clampf(t, 0.0, 1.0))
	return out


func apply_mood(m: Dictionary, env: Environment, sky_mat: ShaderMaterial, sun: DirectionalLight3D) -> void:
	sky_mat.set_shader_parameter("tint", m.sky_tint)
	sky_mat.set_shader_parameter("energy", m.sky_energy)
	sky_mat.set_shader_parameter("saturation", m.sky_saturation)
	sky_mat.set_shader_parameter("haze_color", m.fog_color)
	sky_mat.set_shader_parameter("haze_height", m.haze_height)
	apply_fog(env, m)
	env.ambient_light_color = m.ambient_color
	env.ambient_light_energy = m.ambient_energy
	env.ambient_light_sky_contribution = m.sky_fill
	env.tonemap_exposure = m.exposure
	env.glow_intensity = m.glow
	env.adjustment_saturation = m.saturation
	env.adjustment_contrast = m.contrast
	sun.light_color = m.sun_color
	sun.light_energy = m.sun_energy
	if _storm_globals_ready:
		RenderingServer.global_shader_parameter_set("storm_haze_rim", float(m.actor_rim))
	var foot := skyline_foot_haze(m)
	for key: String in ["trim:distant", "trim:distant_lit", "trim:distant_relief", "trim:distant_window"]:
		if _materials.has(key):
			var skyline := _materials[key] as ShaderMaterial
			skyline.set_shader_parameter("haze", m.fog_color)
			skyline.set_shader_parameter("haze_amount", skyline_haze(float(m.fog_density)))
			skyline.set_shader_parameter("foot_haze", foot)


## How much haze the far skyline wears for a mood's far fog: a veil on a
## clear day, more as war closes the horizon in, gone in the thick of a storm.
func skyline_haze(fog_density: float) -> float:
	var t := clampf(inverse_lerp(skyline_haze_from, skyline_haze_gone, fog_density), 0.0, 1.0)
	return lerpf(skyline_haze_clear, 1.0, t * t)


## How deep in the haze the skyline's foot stands for a mood: as deep as
## the world's own fog has the far land at `skyline_foot_distance`, so the
## rim and the land in front (drawn in that fog) never read paler than the
## blocks behind them, which made the blocks look cut off and floating.
func skyline_foot_haze(m: Dictionary) -> float:
	var begin := float(m.fog_depth_begin)
	var end := float(m.fog_depth_end)
	var use_depth := end > begin + 1.0
	var amount := fog_amount_at(skyline_foot_distance, 1000.0, float(m.fog_density), begin, end,
			float(m.fog_depth_curve), use_depth, 0.0, 0.0)
	return minf(amount, skyline_foot_max)


## Pulls a war mood back inside the readability caps. Depth fog cannot start
## inside engagement range or turn solid there, and its far opacity stays a
## veil. Exponential fog, which tints near and far together, is held to a
## thin haze. Height fog cannot rise over a standing head.
func soften_storm(m: Dictionary) -> Dictionary:
	var out := m.duplicate()
	if float(out.fog_depth_end) > float(out.fog_depth_begin) + 1.0:
		out.fog_depth_begin = maxf(out.fog_depth_begin, storm_fog_begin_min)
		out.fog_depth_end = maxf(out.fog_depth_end, storm_fog_solid_min)
		out.fog_depth_curve = maxf(out.fog_depth_curve, 0.75)
		out.fog_density = clampf(out.fog_density, 0.0, storm_depth_amount_cap)
	else:
		out.fog_density = minf(out.fog_density, storm_fog_density_cap)
	if absf(out.fog_height_density) > 0.0001:
		out.fog_height_density = clampf(out.fog_height_density, 0.0, storm_height_density_cap)
		out.fog_height = minf(out.fog_height, storm_fog_height_max)
	return out


## Pulls a storm mood back inside its own floor: depth fog may close in
## further than the war's (`weather_fog_begin_min`, `weather_fog_solid_min`)
## but never into the face, and never to a full wipe.
func soften_weather(m: Dictionary) -> Dictionary:
	var out := m.duplicate()
	if float(out.fog_depth_end) > float(out.fog_depth_begin) + 1.0:
		out.fog_depth_begin = maxf(out.fog_depth_begin, weather_fog_begin_min)
		out.fog_depth_end = maxf(out.fog_depth_end, weather_fog_solid_min)
		out.fog_depth_curve = maxf(out.fog_depth_curve, 0.75)
		out.fog_density = clampf(out.fog_density, 0.0, weather_depth_amount_cap)
	else:
		out.fog_density = minf(out.fog_density, storm_fog_density_cap * 4.0)
	if absf(out.fog_height_density) > 0.0001:
		out.fog_height_density = clampf(out.fog_height_density, 0.0, storm_height_density_cap)
		out.fog_height = minf(out.fog_height, storm_fog_height_max)
	return out


## Writes `m` onto `env`'s fog and onto the globals the character, gear and
## melee shaders read (they replace the engine fog, so they need the same
## numbers). Depth mode when the range is real; otherwise exponential.
func apply_fog(env: Environment, m: Dictionary) -> void:
	var density: float = m.fog_density
	var begin: float = m.fog_depth_begin
	var end: float = m.fog_depth_end
	var curve: float = m.fog_depth_curve
	var height: float = m.fog_height
	var height_density: float = m.fog_height_density
	var use_depth := end > begin + 1.0
	if use_depth:
		# In a storm, or close air, the floor comes down with how far in
		# the camera is.
		var cover := clampf(maxf(weather_cover, close_cover), 0.0, 1.0)
		begin = maxf(begin, lerpf(storm_fog_begin_min, weather_fog_begin_min, cover))
		end = maxf(end, lerpf(storm_fog_solid_min, weather_fog_solid_min, cover))
		curve = maxf(curve, 0.75)
		density = clampf(density, 0.0, lerpf(storm_depth_amount_cap, weather_depth_amount_cap, cover))
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = begin
		env.fog_depth_end = end
		env.fog_depth_curve = curve
	else:
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	if absf(height_density) > 0.0001:
		height_density = clampf(height_density, 0.0, storm_height_density_cap)
		height = minf(height, storm_fog_height_max)
	env.fog_light_color = m.fog_color
	env.fog_density = density
	env.fog_height = height
	env.fog_height_density = height_density
	_push_storm_fog(use_depth, m.fog_color, density, begin, end, curve, height, height_density)


## How thick the fog is at `distance` metres from the camera and `world_y`
## metres up. The same curve as Godot's fog and as the actor shaders, so a
## test can say what a player would see without a GPU.
func fog_amount_at(distance: float, world_y: float, density: float, depth_begin: float, depth_end: float,
		curve: float, use_depth: bool, height: float, height_density: float) -> float:
	var amount := 0.0
	if use_depth:
		var t := smoothstep(depth_begin, depth_end, distance)
		amount = pow(maxf(t, 0.0), maxf(curve, 0.001)) * density
	else:
		amount = 1.0 - exp(-distance * maxf(density, 0.0))
	if absf(height_density) >= 0.0001:
		var y_dist := world_y - height
		var vfog := 1.0 - exp(minf(0.0, y_dist * height_density))
		amount = maxf(amount, vfog)
	return clampf(amount, 0.0, 1.0)


## Share of the world fog an actor keeps at `distance` metres. 1 is the
## world's own fog. Near the camera it drops to `actor_fog_min`.
func actor_fog_keep(distance: float) -> float:
	var span := maxf(actor_fog_full - actor_fog_clear, 0.001)
	var far := clampf((distance - actor_fog_clear) / span, 0.0, 1.0)
	return lerpf(actor_fog_min, 1.0, far)


## A faction paint (`Actor.body_color`) pushed into the teal / pink energy
## glow the guns already use, so a figure separates from orange storm air.
## Cool paint leans teal, warm paint leans pink. Nothing here names a world.
func storm_accent(body: Color) -> Color:
	var accent := body
	accent.s = clampf(maxf(accent.s, 0.75), 0.0, 1.0)
	accent.v = clampf(maxf(accent.v, 0.9), 0.0, 1.0)
	if accent.r > accent.b:
		accent = accent.lerp(Color(1.0, 0.32, 0.78), 0.55)
	else:
		accent = accent.lerp(Color(0.25, 0.9, 1.0), 0.45)
	accent.s = clampf(maxf(accent.s, 0.7), 0.0, 1.0)
	accent.v = 1.0
	return accent


## Marks meshes under `root` so they keep less fog up close and take a faction
## rim. A material shared with props (storm_pop still 0) is copied first, so
## a crate is not pulled out of the fog with the soldier. No per-instance
## shader parameters: a battle's worth of props would overflow that buffer.
func mark_storm_readable(root: Node, accent: Color) -> void:
	if root == null or not enabled:
		return
	var meshes: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		meshes.append(root)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node)
	for mesh in meshes:
		if mesh.mesh:
			for i in mesh.mesh.get_surface_count():
				var mat := mesh.get_surface_override_material(i) as ShaderMaterial
				if mat == null:
					mat = mesh.mesh.surface_get_material(i) as ShaderMaterial
				var popped := _pop_storm(mat, accent)
				if popped != null and popped != mat:
					_swap_surface(mesh, i, popped)
		var over := mesh.material_override as ShaderMaterial
		var popped_over := _pop_storm(over, accent)
		if popped_over != null and popped_over != over:
			_hold_material(mesh, over)
			_hold_material(mesh, popped_over)
			mesh.material_override = popped_over


## The material to draw, or null when `mat` has no storm uniforms. Copies a
## shared material the first time so props keep `storm_pop` at 0.
func _pop_storm(mat: ShaderMaterial, accent: Color) -> ShaderMaterial:
	if mat == null:
		return null
	var pop: Variant = mat.get_shader_parameter("storm_pop")
	if pop == null:
		return null
	if mat.has_meta("tech_full"):
		# A folding blade worn folded or half drawn: light its drawn-out
		# material and fold that copy the same way, so `set_extend` swaps
		# between lit copies and never back to the unlit pair.
		var lit := _pop_storm(mat.get_meta("tech_full"), accent)
		var extend := float(mat.get_shader_parameter("extend"))
		if extend >= 1.0:
			return lit
		if extend <= 0.0:
			return _folded_copy(lit)
		var part := copy_shader_material(lit)
		part.set_meta("tech_full", lit)
		part.set_shader_parameter("extend", extend)
		return part
	var use := mat
	if float(pop) < 0.5:
		use = copy_shader_material(mat)
		use.set_shader_parameter("storm_pop", 1.0)
	use.set_shader_parameter("storm_rim", Vector3(accent.r, accent.g, accent.b))
	_bind_storm(use)
	if use.has_meta("tech_fold"):
		# A folding blade's drawn-out material: its folded copy is lit the
		# same (a fresh copy gets one made from it, already lit).
		var folded := _folded_copy(use)
		folded.set_shader_parameter("storm_pop", 1.0)
		folded.set_shader_parameter("storm_rim", Vector3(accent.r, accent.g, accent.b))
		_bind_storm(folded)
	return use


func _bind_storm(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("storm_clear", actor_fog_clear)
	mat.set_shader_parameter("storm_full", actor_fog_full)
	mat.set_shader_parameter("storm_keep_near", actor_fog_min)
	mat.set_shader_parameter("storm_rim_strength", actor_rim_strength)


func _add_storm_globals() -> void:
	if _storm_globals_ready:
		return
	# Added once, before any storm material compiles. Listing the globals
	# back (`global_shader_parameter_get_list`) is an editor call and hangs
	# a running game, so this does not check first.
	var specs: Array = [
		["storm_fog_active", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
		["storm_fog_color", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0.5, 0.5, 0.5)],
		["storm_fog_density", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.01],
		["storm_fog_depth", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
		["storm_fog_begin", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
		["storm_fog_end", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
		["storm_fog_curve", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0],
		["storm_fog_height", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
		["storm_fog_height_density", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
		["gear_detail", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0],
		["storm_haze_rim", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
	]
	for spec: Array in specs:
		RenderingServer.global_shader_parameter_add(spec[0], spec[1], spec[2])
	_storm_globals_ready = true


## The "Fine surface detail on gear" setting for the gun finishes drawn by
## `gear.gdshader` (`GameSettings.apply_graphics`; armor's finishes are
## `GearShapes.set_detail`).
func set_gear_detail(on: bool) -> void:
	if not enabled:
		return
	_add_storm_globals()
	RenderingServer.global_shader_parameter_set("gear_detail", 1.0 if on else 0.0)


func _push_storm_fog(use_depth: bool, color: Color, density: float, begin: float, end: float, curve: float,
		height: float, height_density: float) -> void:
	if not _storm_globals_ready:
		return
	RenderingServer.global_shader_parameter_set("storm_fog_active", 1.0)
	RenderingServer.global_shader_parameter_set("storm_fog_color", Vector3(color.r, color.g, color.b))
	RenderingServer.global_shader_parameter_set("storm_fog_density", density)
	RenderingServer.global_shader_parameter_set("storm_fog_depth", 1.0 if use_depth else 0.0)
	RenderingServer.global_shader_parameter_set("storm_fog_begin", begin)
	RenderingServer.global_shader_parameter_set("storm_fog_end", end)
	RenderingServer.global_shader_parameter_set("storm_fog_curve", curve)
	RenderingServer.global_shader_parameter_set("storm_fog_height", height)
	RenderingServer.global_shader_parameter_set("storm_fog_height_density", height_density)


func _clear_storm_fog() -> void:
	if _storm_globals_ready:
		RenderingServer.global_shader_parameter_set("storm_fog_active", 0.0)
		RenderingServer.global_shader_parameter_set("storm_haze_rim", 0.0)


## Smoke and flakes only fly while the view draws them, which under the lane
## between places it does not (`Main._draw_place`). Air that comes and goes
## with the storm or the war has no head start of its own (`preprocess`), so
## what was in it before you came is let go at once, as the place is first
## drawn: `particles` gets a whole life's worth.
static func fill_air(particles: GPUParticles3D) -> void:
	if particles.emitting:
		particles.request_particles_process(particles.lifetime)


## Smoke, ash and red light standing over the heaviest fighting.
func _war_column() -> Node3D:
	var column := Node3D.new()
	column.name = "WarColumn"
	var smoke := GPUParticles3D.new()
	smoke.name = "Smoke"
	# Rises above head height. The dense part of the column is overhead,
	# not a wall at eye level.
	smoke.position.y = 16.0
	smoke.amount = column_particles
	smoke.lifetime = 14.0
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 8.0
	mat.direction = Vector3(0.15, 1, 0.05)
	mat.spread = 12.0
	mat.gravity = Vector3(0.4, 0.2, 0.15)
	mat.initial_velocity_min = 4.0
	mat.initial_velocity_max = 7.0
	mat.scale_min = 0.45
	mat.scale_max = 1.15
	mat.turbulence_enabled = true
	mat.turbulence_noise_scale = 3.0
	mat.turbulence_influence_min = 0.02
	mat.turbulence_influence_max = 0.08
	mat.scale_curve = life_curve([Vector2(0.0, 0.35), Vector2(1.0, 1.0)])
	mat.color_ramp = life_ramp([0.0, 0.12, 0.5, 1.0], [Color(0.55, 0.22, 0.08, 0.0),
			Color(0.42, 0.18, 0.08, 0.22), Color(0.2, 0.12, 0.09, 0.16), Color(0.07, 0.04, 0.03, 0.0)])
	var quad := QuadMesh.new()
	quad.size = Vector2(column_card, column_card)
	var draw := ShaderMaterial.new()
	draw.shader = STORM_COLUMN_SHADER
	draw.set_shader_parameter("soft_tex", smoke_puff())
	draw.set_shader_parameter("clear_near", column_clear_near)
	draw.set_shader_parameter("clear_far", column_clear_far)
	quad.material = draw
	smoke.process_material = mat
	smoke.draw_pass_1 = quad
	smoke.visibility_aabb = AABB(Vector3(-50, -20, -50), Vector3(100, 160, 100))
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.emitting = false
	column.add_child(smoke)
	var glow := OmniLight3D.new()
	glow.name = "Glow"
	glow.light_color = Color(1.0, 0.35, 0.15)
	glow.omni_range = 36.0
	glow.light_energy = 0.0
	glow.position.y = 22.0
	column.add_child(glow)
	return column


## Shifts a map's mood with the war. Reads the metas "war_intensity" and
## "war_centre" from the node it was added to, and eases towards them so the
## sky never snaps. View only.
class WarMood:
	extends Node

	## How fast the mood follows the meter, per second.
	var follow := 0.12
	## The column of smoke shows above this intensity.
	var column_from := 0.3
	var calm := {}
	var war := {}
	## The thick of a storm (`Look.atmosphere`'s `storm`), or empty.
	var storm := {}
	## Close air (`Look.atmosphere`'s `close`), or empty.
	var close := {}
	## How far into close air the view is shown to be, 0 to 1.
	var close_shown := 0.0
	var env: Environment
	var sky_mat: ShaderMaterial
	var sun: DirectionalLight3D
	var column: Node3D
	## The map's edge ink, which a storm fades out: outlines would draw the
	## shapes the ash hides.
	var ink: MeshInstance3D
	## The intensity shown right now.
	var shown := 0.0
	## How far into a storm the view is shown to be, 0 to 1.
	var storm_shown := 0.0
	var _ink_strength := -1.0
	## Whether the view drew the place last frame (`Look.fill_air`).
	var _drawn := false
	## The (war, storm, close air) shown when the mood was last written.
	var _applied := Vector3(-1.0, -1.0, -1.0)
	## The smallest change in the mood worth redrawing the sky for: a blend
	## step this small is not seen.
	const MOOD_STEP := 0.004

	func _process(delta: float) -> void:
		var parent := get_parent()
		var target := clampf(float(parent.get_meta("war_intensity", 0.0)), 0.0, 1.0)
		shown = move_toward(shown, target, follow * delta)
		if not storm.is_empty():
			var here := clampf(float(parent.get_meta("weather_here", 0.0)), 0.0, 1.0)
			storm_shown = move_toward(storm_shown, here, Look.weather_follow * delta)
		if not close.is_empty():
			var shut := clampf(float(parent.get_meta("close_here", 0.0)), 0.0, 1.0)
			close_shown = move_toward(close_shown, shut, Look.close_follow * delta)
		var centre: Vector3 = parent.get_meta("war_centre", Vector3.ZERO)
		# The mood is written only when it has moved a visible step (or
		# reached where it was going): any write to the sky's material, even
		# of the same value, has the renderer redraw the sky's light map
		# (radiance) that frame, a real cost on built-in graphics.
		if mood_moved(_applied, Vector3(shown, storm_shown, close_shown)):
			show_intensity(shown, centre)
		else:
			_move_column(shown, centre)
		var drawn := not get_viewport().disable_3d
		if drawn and not _drawn and column != null:
			Look.fill_air(column.get_node("Smoke") as GPUParticles3D)
		_drawn = drawn

	## Whether a mood shown at `now` (war, storm, close air) is worth writing
	## over the one written at `was`: a step of `MOOD_STEP` or more on any of
	## them, or any change that lands on 0 or 1 (calm and full war are shown
	## exactly).
	static func mood_moved(was: Vector3, now: Vector3) -> bool:
		for i: int in 3:
			var step := absf(now[i] - was[i])
			if step >= MOOD_STEP or (step > 0.0 and (now[i] == 0.0 or now[i] == 1.0)):
				return true
		return false

	## Sets the mood for an intensity at once. `_process` calls this with the eased value.
	func show_intensity(value: float, centre: Vector3) -> void:
		shown = value
		_applied = Vector3(shown, storm_shown, close_shown)
		var mood := Look.blend_moods(calm, war, value)
		if not close.is_empty():
			mood = Look.blend_moods(mood, close, close_shown)
		Look.close_cover = close_shown if not close.is_empty() else 0.0
		if not storm.is_empty():
			mood = Look.blend_moods(mood, storm, storm_shown)
		Look.weather_cover = storm_shown if not storm.is_empty() else 0.0
		Look.apply_mood(mood, env, sky_mat, sun)
		# In a storm, or close air, the air hides the sky too, and outlines
		# fade with it.
		env.fog_sky_affect = maxf(Look.weather_cover, Look.close_cover)
		if ink != null and is_instance_valid(ink):
			var mat := (ink.mesh as QuadMesh).material as ShaderMaterial if ink.mesh is QuadMesh else null
			if mat != null:
				if _ink_strength < 0.0:
					var base: Variant = mat.get_shader_parameter("strength")
					_ink_strength = float(base) if base != null else 0.8
				mat.set_shader_parameter("strength", _ink_strength * (1.0 - maxf(Look.weather_cover, Look.close_cover)))
		_move_column(value, centre)

	## The war's smoke column: as strong as the war, drifting to its centre.
	func _move_column(value: float, centre: Vector3) -> void:
		if column == null:
			return
		var smoke: GPUParticles3D = column.get_node("Smoke")
		var glow: OmniLight3D = column.get_node("Glow")
		var strength := clampf((value - column_from) / maxf(1.0 - column_from, 0.001), 0.0, 1.0)
		smoke.emitting = strength > 0.0
		smoke.amount_ratio = strength
		glow.light_energy = strength * Look.column_glow
		if strength > 0.0:
			column.global_position = column.global_position.lerp(centre, 0.02) \
					if column.global_position.distance_to(centre) < 120.0 else centre


## How each kind of storm looks (`WeatherView`): the wall's dark and lit
## colour, the driven streaks and the billows around the viewer, and how
## steeply the streaks fall. A world picks a kind; nothing here names one.
const WEATHER_KITS := {
	"ash": {
		"wall_tint": Color(0.15, 0.075, 0.055), "wall_lit": Color(0.44, 0.23, 0.15),
		"streak": Color(0.55, 0.32, 0.22, 0.55), "streak_size": Vector2(0.025, 0.55),
		"billow": Color(0.42, 0.24, 0.17, 0.22), "fall": -0.06, "wall_height": 95.0,
	},
	"snow": {
		"wall_tint": Color(0.6, 0.66, 0.75), "wall_lit": Color(0.95, 0.97, 1.0),
		"streak": Color(1.0, 1.0, 1.0, 0.8), "streak_size": Vector2(0.04, 0.4),
		"billow": Color(0.92, 0.94, 0.98, 0.28), "fall": -0.22, "wall_height": 70.0,
		# Spindrift off the edges a map offers (`WeatherView`).
		"drift": true,
	},
	# Rain: long thin streaks falling steeply, a grey-green wall of it.
	"rain": {
		"wall_tint": Color(0.2, 0.25, 0.25), "wall_lit": Color(0.5, 0.58, 0.58),
		"streak": Color(0.75, 0.85, 0.85, 0.35), "streak_size": Vector2(0.012, 0.9),
		"billow": Color(0.45, 0.52, 0.52, 0.16), "fall": -2.2, "wall_height": 80.0,
		# What the storm sounds like round you (`Sfx`; "wind" by default).
		"sound": "rain",
		# Rain falls out of the air round the camera fast: more streaks,
		# each shorter lived.
		"streaks": 6000, "streak_life": 1.6,
	},
	# Sand: a tall ochre wall, the grit driven flat and low along the wind.
	"sand": {
		"wall_tint": Color(0.36, 0.24, 0.13), "wall_lit": Color(0.82, 0.6, 0.36),
		"streak": Color(0.86, 0.66, 0.42, 0.5), "streak_size": Vector2(0.02, 0.45),
		"billow": Color(0.74, 0.54, 0.33, 0.26), "fall": -0.02, "wall_height": 120.0,
	},
}


func weather_kit(kind: String) -> Dictionary:
	return WEATHER_KITS.get(kind, WEATHER_KITS["ash"])


## Drifting particles that fill the air over the whole map: "embers", "snow"
## or "ash". Or, kept close round the camera so the air at your face is
## thick (a world moves them with the camera): "flakes", big soft ash
## flakes fluttering down, and "sparks", bright embers rising on the heat.
## Purely visual.
func weather(parent: Node3D, kind: String, extent: float, height := 26.0) -> void:
	if not enabled:
		return
	var particles := GPUParticles3D.new()
	particles.name = "Weather"
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(extent, height * 0.5, extent)
	mat.turbulence_enabled = true
	mat.turbulence_noise_scale = 6.0
	var quad := QuadMesh.new()
	var draw := StandardMaterial3D.new()
	draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.vertex_color_use_as_albedo = true
	draw.albedo_texture = _soft_dot()
	# Nothing drifts right in front of the lens: a speck fades in from
	# `weather_clear_near` to `weather_clear_far` metres from the camera, so
	# the air reads as falling ash and not as snow or spots on the lens
	# (Caleb's playtest). Both views alike, the same particles.
	draw.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	draw.distance_fade_min_distance = weather_clear_near
	draw.distance_fade_max_distance = weather_clear_far
	match kind:
		"embers":
			particles.amount = 900
			particles.lifetime = 9.0
			mat.gravity = Vector3(0.6, 0.5, 0.2)
			mat.initial_velocity_min = 0.3
			mat.initial_velocity_max = 1.6
			mat.direction = Vector3(0.4, 1, 0.1)
			mat.spread = 60.0
			mat.turbulence_influence_min = 0.05
			mat.turbulence_influence_max = 0.2
			mat.color = Color(3.2, 1.1, 0.25)
			mat.scale_min = 0.5
			mat.scale_max = 1.4
			quad.size = Vector2(0.05, 0.05)
			draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		"snow":
			particles.amount = 2600
			particles.lifetime = 8.0
			mat.gravity = Vector3(-1.6, -1.8, 0.7)
			mat.initial_velocity_min = 0.5
			mat.initial_velocity_max = 2.5
			mat.direction = Vector3(-1, -0.4, 0.3)
			mat.spread = 35.0
			mat.turbulence_influence_min = 0.05
			mat.turbulence_influence_max = 0.15
			mat.color = Color(0.95, 0.97, 1.0, 0.85)
			mat.scale_min = 0.5
			mat.scale_max = 1.5
			quad.size = Vector2(0.07, 0.07)
		"flakes":
			# Charcoal ash, small, sharp and few, drifting sideways and
			# fluttering: big pale flakes this close looked like snow
			# (Caleb's playtest). Lit, see `_charcoal`.
			particles.amount = 700
			particles.lifetime = 8.0
			mat.gravity = Vector3(0.7, -0.35, 0.3)
			mat.initial_velocity_max = 0.3
			mat.turbulence_noise_scale = 2.0
			mat.turbulence_influence_min = 0.35
			mat.turbulence_influence_max = 0.7
			mat.color = Color(0.11, 0.1, 0.095, 0.9)
			mat.scale_min = 0.5
			mat.scale_max = 1.2
			quad.size = Vector2(0.06, 0.06)
			_charcoal(draw)
			draw.distance_fade_min_distance = flakes_clear_near
			draw.distance_fade_max_distance = flakes_clear_far
		"sparks":
			particles.amount = 360
			particles.lifetime = 3.5
			mat.gravity = Vector3(0.7, 0.9, 0.3)
			mat.initial_velocity_min = 0.4
			mat.initial_velocity_max = 1.8
			mat.direction = Vector3(0.3, 1, 0.1)
			mat.spread = 70.0
			mat.turbulence_noise_scale = 2.0
			mat.turbulence_influence_min = 0.3
			mat.turbulence_influence_max = 0.6
			mat.color = Color(4.0, 1.4, 0.3)
			mat.scale_min = 0.5
			mat.scale_max = 1.3
			quad.size = Vector2(0.06, 0.06)
			draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_:
			# "ash": charcoal specks drifting slowly sideways, lit by the
			# scene (`_charcoal`), never pale grey dots over the haze.
			particles.amount = 700
			particles.lifetime = 12.0
			mat.gravity = Vector3(0.6, -0.25, 0.25)
			mat.initial_velocity_max = 0.5
			mat.turbulence_influence_min = 0.1
			mat.turbulence_influence_max = 0.3
			mat.color = Color(0.13, 0.115, 0.105, 0.85)
			mat.scale_min = 0.5
			mat.scale_max = 1.3
			quad.size = Vector2(0.045, 0.045)
			_charcoal(draw)
	quad.material = draw
	particles.process_material = mat
	particles.draw_pass_1 = quad
	particles.preprocess = particles.lifetime
	particles.position.y = height * 0.5
	particles.visibility_aabb = AABB(Vector3(-extent, -height, -extent), Vector3(extent, height, extent) * 2.0)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)


## Dresses a falling ash speck: its colour read as written (sRGB, so a
## charcoal colour draws charcoal, not the pale grey it drew read as
## linear), lit by the scene (dark in shadow, catching the light only near
## fires and toward the sun) and sharp-edged, a speck and not a soft blob.
func _charcoal(draw: StandardMaterial3D) -> void:
	draw.vertex_color_is_srgb = true
	draw.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	draw.albedo_texture = _speck()
	draw.roughness = 1.0
	draw.specular_mode = BaseMaterial3D.SPECULAR_DISABLED


var _speck_tex: GradientTexture2D

## A small speck with a solid core and a short soft rim.
func _speck() -> GradientTexture2D:
	if _speck_tex == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.add_point(0.55, Color(1, 1, 1, 0.9))
		gradient.set_color(gradient.get_point_count() - 1, Color(1, 1, 1, 0))
		_speck_tex = GradientTexture2D.new()
		_speck_tex.gradient = gradient
		_speck_tex.fill = GradientTexture2D.FILL_RADIAL
		_speck_tex.fill_from = Vector2(0.5, 0.5)
		_speck_tex.fill_to = Vector2(1.0, 0.5)
		_speck_tex.width = 32
		_speck_tex.height = 32
	return _speck_tex


var _dot: GradientTexture2D

func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = gradient
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 32
		_dot.height = 32
	return _dot


var _puff: GradientTexture2D

## A soft round puff for smoke cards: finer than `_soft_dot` and eased
## off at the rim, so a card many metres across shows no facets or hard
## edge where it is magnified (Caleb's playtest: blocky smoke in the sky).
func smoke_puff() -> GradientTexture2D:
	if _puff == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.add_point(0.3, Color(1, 1, 1, 0.82))
		gradient.add_point(0.6, Color(1, 1, 1, 0.38))
		gradient.add_point(0.82, Color(1, 1, 1, 0.1))
		gradient.set_color(gradient.get_point_count() - 1, Color(1, 1, 1, 0))
		gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		_puff = GradientTexture2D.new()
		_puff.gradient = gradient
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
		_puff.width = 128
		_puff.height = 128
	return _puff


## The pictures Godot reads a particle's size and colour over its life from,
## one for each set of points however many effects ask for it. Making one
## copies it to the card there and then, and a card with a single queue has
## to finish what it is drawing first: every plume over Ashfront did that
## twice. They are shared, so give an effect another one, never change one.
var _life_pictures := {}


## A particle's size over its life, through `points` (when, how big).
func life_curve(points: PackedVector2Array) -> CurveTexture:
	if not _life_pictures.has(points):
		var curve := Curve.new()
		for point in points:
			curve.add_point(point)
		var picture := CurveTexture.new()
		picture.curve = curve
		_life_pictures[points] = picture
	return _life_pictures[points]


## A particle's colour over its life: `colours` at the moments in `whens`.
func life_ramp(whens: PackedFloat32Array, colours: PackedColorArray) -> GradientTexture1D:
	var key := [whens, colours]
	if not _life_pictures.has(key):
		var ramp := Gradient.new()
		ramp.offsets = whens
		ramp.colors = colours
		var picture := GradientTexture1D.new()
		picture.gradient = ramp
		_life_pictures[key] = picture
	return _life_pictures[key]


## The material for a smoke card a particle system draws: unshaded, soft,
## and its colour ramp read as sRGB, the colours written. Read as linear
## (the default) a dark smoke ramp drew pale grey-peach over the haze
## (Caleb's playtest shots), and the compatibility renderer, which reads it
## the other way, hid the difference. `clear_near` to `clear_far` metres
## from the camera a card fades in, so smoke never smears across the lens.
func smoke_card(clear_near := 3.0, clear_far := 10.0) -> StandardMaterial3D:
	var draw := StandardMaterial3D.new()
	draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.vertex_color_use_as_albedo = true
	draw.vertex_color_is_srgb = true
	draw.albedo_texture = smoke_puff()
	draw.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	draw.distance_fade_min_distance = clear_near
	draw.distance_fade_max_distance = clear_far
	return draw


## The quiet sign of air rising over a hot spot (`RisingAir`): a few soft
## puffs of what lies there (steam, sand) carried up `tall` metres from a
## patch `wide` metres across, thinning to nothing. `color`'s alpha is how
## much shows at the thickest: keep it low, it is part of the place and
## never a beam (Caleb: flight signs must not distract). One draw, gone past
## `RISING_AIR_REACH`, and air to walk through.
const RISING_AIR_REACH := 420.0
func rising_air(tall: float, wide: float, color: Color) -> GPUParticles3D:
	var air := GPUParticles3D.new()
	air.name = "RisingAir"
	air.set_meta("walk_through", "air")
	air.amount = 26
	air.lifetime = tall / 4.0
	air.preprocess = air.lifetime
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = wide
	mat.direction = Vector3.UP
	mat.spread = 5.0
	mat.initial_velocity_min = 3.4
	mat.initial_velocity_max = 4.4
	mat.gravity = Vector3.ZERO
	mat.scale_curve = life_curve([Vector2(0.0, 0.35), Vector2(1.0, 1.0)])
	mat.color_ramp = life_ramp([0.0, 0.15, 0.6, 1.0], [Color(color, 0.0), color,
			Color(color, color.a * 0.6), Color(color, 0.0)])
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (3.0 + wide * 1.3)
	quad.material = smoke_card(4.0, 14.0)
	air.process_material = mat
	air.draw_pass_1 = quad
	air.visibility_aabb = AABB(Vector3(-wide * 3.0, -2.0, -wide * 3.0), Vector3(wide * 6.0, tall + 8.0, wide * 6.0))
	air.visibility_range_end = RISING_AIR_REACH
	air.visibility_range_end_margin = 60.0
	air.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return air


## The snow a track throws up behind it (`Vehicle._throw_snow`): soft puffs
## flung back and up from a patch `wide` m either side, left hanging where
## they were thrown. Null with nothing to draw on.
func snow_spray(wide: float) -> GPUParticles3D:
	if not enabled:
		return null
	var spray := GPUParticles3D.new()
	spray.name = "SnowSpray"
	spray.emitting = false
	spray.amount = 110
	spray.lifetime = 0.6
	# A step a frame: at 30 a fast machine leaves them in clumps.
	spray.fixed_fps = 60
	spray.local_coords = false
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(wide, 0.03, 0.3)
	mat.direction = Vector3(0.0, 0.55, 1.0)
	mat.spread = 16.0
	mat.initial_velocity_min = 1.0
	mat.initial_velocity_max = 4.5
	mat.gravity = Vector3(0.0, -5.0, 0.0)
	mat.scale_min = 0.4
	mat.scale_max = 1.5
	mat.scale_curve = life_curve([Vector2(0.0, 0.3), Vector2(1.0, 1.0)])
	var snow := Color(0.7, 0.78, 0.9, 0.26)
	mat.color_ramp = life_ramp([0.0, 0.1, 1.0], [Color(snow, 0.0), snow, Color(snow, 0.0)])
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.55
	quad.material = smoke_card(0.8, 2.0)
	spray.process_material = mat
	spray.draw_pass_1 = quad
	spray.visibility_aabb = AABB(Vector3(-4.0, -1.0, -3.0), Vector3(8.0, 5.0, 28.0))
	spray.visibility_range_end = 90.0
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return spray


# --- Props --------------------------------------------------------------------

## A prop model from assets/props, scaled so its longest side is `size` meters
## and resting on the ground. No collision: props never change gameplay.
## Returns null on a headless server.
func prop(file: String, size: float, wear := 0.6) -> Node3D:
	if not enabled:
		return null
	var holder := Node3D.new()
	var model := _instance(PROPS + file)
	if model == null:
		return holder
	holder.add_child(model)
	_fit(model, PROPS + file, size, false)
	# A big prop wears its finish larger, so a wreck's few weathered patches
	# don't repeat across its hull in a grid.
	_weather_model(model, wear, 0.3, prop_finishes(file), maxf(1.0, size / PROP_TILE_SIZE))
	return holder


## A building modelled in Blender (`tools/blender/build_buildings.py`): the
## model at `path`, standing on its origin, each face dressed by the kit
## material it is named for (`building_material`), `looks` (name to
## material) overriding any of them, such as a building's own shade of
## concrete. A world keeps the building's solid box and turns it into the
## model's shadow (one plain draw a split), so the model casts none. Null
## when headless or when there is no such file, so a world falls back to
## its dressed box.
func building_model(path: String, looks := {}) -> Node3D:
	if not enabled or not ResourceLoader.exists(path):
		return null
	var model := _instance(path)
	if model == null:
		return null
	for found in model.find_children("*", "MeshInstance3D", true, false):
		var shape := found as MeshInstance3D
		shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in shape.mesh.get_surface_count():
			var named := shape.mesh.surface_get_material(i)
			var kind := named.resource_name if named != null else "concrete"
			shape.set_surface_override_material(i, looks[kind] if looks.has(kind) else building_material(kind))
	_light_building(model)
	return model


## A piece of the home base's Blender kit (`assets/base/<file>.glb`, built
## by `tools/blender/base/`), each face in the surface `surfaces` gives for
## the name the model gives it: a Material as it is, a Color as plain paint
## (lit where the name is "glow", "accent" or "warm"). Null where `Look` is off or
## the kit has no such piece. Its faces stay one mesh per surface as
## modelled, so a piece costs a draw or two whatever its detail.
func base_kit(file: String, surfaces: Dictionary) -> Node3D:
	var path := "res://assets/base/%s.glb" % file
	if not enabled or not ResourceLoader.exists(path):
		return null
	var model := _instance(path)
	if model == null:
		return null
	for found in model.find_children("*", "MeshInstance3D", true, false):
		var shape := found as MeshInstance3D
		for i in shape.mesh.get_surface_count():
			var named := shape.mesh.surface_get_material(i)
			var kind := named.resource_name if named != null else "seal"
			var pick: Variant = surfaces.get(kind, surfaces.get("seal"))
			if pick is Color:
				pick = _base_paint(pick, kind in ["glow", "accent", "warm", "bottle"])
			if pick is Material:
				shape.set_surface_override_material(i, pick)
	return model


## A plain material in `color` for the base kit, shared by every piece that
## asks for it; lit where `glow`.
func _base_paint(color: Color, glow: bool) -> Material:
	var key := "base_paint:%s:%s" % [color.to_html(), glow]
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.45
	mat.metallic = 0.5
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.0
	_materials[key] = mat
	return mat


## Hangs a real light at each mark a Blender building carries (an empty
## named light_<kind>_<n>: under a wall lamp, in a burning room), so the
## street level is lit where the model shows a lamp. No shadows, at most
## `BUILDING_LIGHTS` a building, faded out past `BUILDING_LIGHT_FADE` m.
func _light_building(model: Node3D) -> void:
	var marks: Array[Node] = []
	for node in model.find_children("light_*", "Node3D", true, false):
		if not node is MeshInstance3D:
			marks.append(node)
	var step := maxf(1.0, float(marks.size()) / BUILDING_LIGHTS)
	var i := 0.0
	while int(i) < marks.size():
		var mark := marks[int(i)] as Node3D
		var ember := mark.name.begins_with("light_ember")
		var light := lamp(Color(1.0, 0.4, 0.12) if ember else Color(1.0, 0.66, 0.38), 2.4 if ember else 2.2,
				8.0 if ember else 10.0)
		light.name = "Light"
		light.distance_fade_enabled = true
		light.distance_fade_begin = BUILDING_LIGHT_FADE
		light.distance_fade_length = 20.0
		mark.add_child(light)
		i += step


## The most real lights one Blender building hangs (`_light_building`).
const BUILDING_LIGHTS := 3
## Metres from the camera past which a building's lights fade out.
const BUILDING_LIGHT_FADE := 40.0


## Many copies of one Blender building (`building_model`, `looks` the
## same for all), placed by `placed`, drawn together: one MultiMesh, a draw
## a material for them all. For a model that stands over and over (a
## chimney stack), never for one of a kind. Casts no shadow, like the
## model. Null when headless or when there is no such file.
func building_field(path: String, placed: Array[Transform3D], looks := {}) -> MultiMeshInstance3D:
	var model := building_model(path, looks)
	if model == null:
		return null
	var holder := Node3D.new()
	holder.add_child(model)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _baked_still(holder)
	holder.free()
	mm.instance_count = placed.size()
	for i in placed.size():
		mm.set_instance_transform(i, placed[i])
	var node := MultiMeshInstance3D.new()
	node.name = path.get_file().get_basename() + "Field"
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## The kit's material for a face of a Blender building (`building_model`),
## by the name the model gives it: concrete, concrete_dark, metal, glass,
## glass_lit, interior, soot, rust, ember, trim, hazard, glow, banner or
## screen.
func building_material(kind: String) -> Material:
	var key := "building:" + kind
	if _materials.has(key):
		return _materials[key]
	var mat: Material
	match kind:
		"concrete_dark":
			mat = surface("concrete", {"tint": Color(0.5, 0.45, 0.42), "grime": 1.0, "scale": 0.2})
		"metal":
			mat = surface("metal", {"tint": Color(0.52, 0.48, 0.45), "grime": 0.8, "scale": 0.3})
		"glass", "glass_lit":
			# A room behind the glass (`window_rooms.gdshader`), lit or dark;
			# the storey's height is set per building
			# (`set_instance_shader_parameter("storey", ...)`).
			var rooms := ShaderMaterial.new()
			rooms.shader = WINDOW_ROOMS_SHADER
			rooms.set_shader_parameter("lit", 1.0 if kind == "glass_lit" else 0.0)
			mat = rooms
		"interior", "soot":
			var dark := StandardMaterial3D.new()
			dark.albedo_color = Color(0.012, 0.01, 0.01) if kind == "interior" else Color(0.035, 0.03, 0.028)
			dark.roughness = 1.0
			mat = dark
		"glow":
			mat = trim("orange")
		"trim":
			mat = trim("teal")
		"hazard":
			mat = trim("hazard")
		"rust":
			mat = surface("metal", {"tint": Color(0.8, 0.45, 0.3), "grime": 0.9, "scale": 0.35})
		"banner":
			# Cloth hung on a wall: matte, a touch of its own light so it
			# reads at night (a world gives its own colour).
			var cloth := StandardMaterial3D.new()
			cloth.albedo_color = Color(0.3, 0.08, 0.06)
			cloth.roughness = 0.95
			cloth.emission_enabled = true
			cloth.emission = Color(0.3, 0.08, 0.06)
			cloth.emission_energy_multiplier = 0.25
			cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat = cloth
		"screen":
			mat = trim("orange")
		"ember":
			# A burnt-out room still smouldering: dark, with a low orange glow.
			var ember := StandardMaterial3D.new()
			ember.albedo_color = Color(0.08, 0.03, 0.015)
			ember.roughness = 1.0
			ember.emission_enabled = true
			ember.emission = Color(1.0, 0.32, 0.08)
			ember.emission_energy_multiplier = 1.4
			mat = ember
		_:
			mat = surface("concrete", {"tint": Color(0.8, 0.74, 0.7), "grime": 0.8})
	_materials[key] = mat
	return mat


## The prop size, metres, past which its finish's tile grows with it.
const PROP_TILE_SIZE := 2.5
## Metres a side of the squares `prop_field` cuts a field of copies into.
const PROP_FIELD_CELL := 160.0


## Many copies of the pack prop `file` as `prop` would make each (`size`,
## `wear`), placed by the transforms `placed` (a scale in one sizes that
## copy), drawn together: the model baked in its rest pose into one mesh, a
## surface a material, and one MultiMesh of it a `PROP_FIELD_CELL` square.
## A field of them then costs a few draws, and shadow draws, instead of one
## a surface a copy. Null when headless.
func prop_field(file: String, size: float, wear: float, placed: Array[Transform3D]) -> Node3D:
	if not enabled:
		return null
	var root := Node3D.new()
	root.name = file.get_basename() + "Field"
	var holder := Node3D.new()
	var model := _instance(PROPS + file)
	if model == null:
		holder.free()
		return root
	holder.add_child(model)
	_fit(model, PROPS + file, size, false)
	var shape := MeshInstance3D.new()
	shape.mesh = _baked_still(holder)
	holder.free()
	var turn := Node3D.new()
	turn.add_child(shape)
	_weather_model(turn, wear, 0.3, prop_finishes(file), maxf(1.0, size / PROP_TILE_SIZE))
	var mesh := shape.mesh as ArrayMesh
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, shape.get_active_material(i))
	turn.free()
	var cells := {}
	for at in placed:
		var cell := Vector2i(floori(at.origin.x / PROP_FIELD_CELL), floori(at.origin.z / PROP_FIELD_CELL))
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(at)
	for cell: Vector2i in cells:
		var list: Array = cells[cell]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.name = "Cell_%d_%d" % [cell.x, cell.y]
		node.multimesh = mm
		root.add_child(node)
	return root


## Every mesh under `root` in `root`'s space as one mesh, a surface a
## material, skinned pieces set in their skeleton's rest pose. Keeps
## positions, normals, tangents and the first UVs.
func _baked_still(root: Node3D) -> ArrayMesh:
	var parts := {}
	for found in root.find_children("*", "MeshInstance3D", true, false):
		var piece := found as MeshInstance3D
		if piece.mesh == null:
			continue
		var place := _relative(root, piece)
		var skeleton: Skeleton3D = null
		var binds: Array[Transform3D] = []
		if piece.skin != null:
			skeleton = piece.get_node_or_null(piece.skeleton) as Skeleton3D
		if skeleton != null:
			for b in piece.skin.get_bind_count():
				var name := piece.skin.get_bind_name(b)
				var bone := skeleton.find_bone(name) if name != &"" else piece.skin.get_bind_bone(b)
				binds.append(skeleton.get_bone_global_rest(maxi(bone, 0)) * piece.skin.get_bind_pose(b))
		for i in piece.mesh.get_surface_count():
			var material := piece.get_active_material(i)
			if not parts.has(material):
				parts[material] = [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(), PackedVector2Array(), PackedInt32Array()]
			var into: Array = parts[material]
			var arrays := MeshArrays.of(piece.mesh, i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
			var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
			var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
			var bones: Variant = arrays[Mesh.ARRAY_BONES] if not binds.is_empty() else null
			var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
			var per := 0 if bones == null or weights == null else (bones as PackedInt32Array).size() / maxi(points.size(), 1)
			# Packed arrays are values: worked on here and put back.
			var verts: PackedVector3Array = into[0]
			var norms: PackedVector3Array = into[1]
			var tans: PackedFloat32Array = into[2]
			var maps: PackedVector2Array = into[3]
			var index: PackedInt32Array = into[4]
			var base := verts.size()
			for v in points.size():
				var xform := place
				if per > 0:
					var blend := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
					var total := 0.0
					for k in per:
						var w: float = weights[v * per + k]
						var b: int = bones[v * per + k]
						if w <= 0.0 or b >= binds.size():
							continue
						var m := binds[b]
						blend = Transform3D(Basis(blend.basis.x + m.basis.x * w, blend.basis.y + m.basis.y * w, blend.basis.z + m.basis.z * w), blend.origin + m.origin * w)
						total += w
					if total > 0.0:
						xform = place * blend
				verts.append(xform * points[v])
				norms.append((xform.basis * (normals as PackedVector3Array)[v]).normalized() if normals != null else Vector3.UP)
				if tangents != null:
					var t: PackedFloat32Array = tangents
					var along := (xform.basis * Vector3(t[v * 4], t[v * 4 + 1], t[v * 4 + 2])).normalized()
					tans.append_array(PackedFloat32Array([along.x, along.y, along.z, t[v * 4 + 3]]))
				else:
					tans.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
				maps.append((uvs as PackedVector2Array)[v] if uvs != null else Vector2.ZERO)
			var own: Variant = arrays[Mesh.ARRAY_INDEX]
			if own == null:
				for v in points.size():
					index.append(base + v)
			else:
				for v: int in own:
					index.append(base + v)
			parts[material] = [verts, norms, tans, maps, index]
	var mesh := ArrayMesh.new()
	for material: Material in parts:
		var into: Array = parts[material]
		if (into[4] as PackedInt32Array).is_empty():
			continue
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = into[0]
		out[Mesh.ARRAY_NORMAL] = into[1]
		out[Mesh.ARRAY_TANGENT] = into[2]
		out[Mesh.ARRAY_TEX_UV] = into[3]
		out[Mesh.ARRAY_INDEX] = into[4]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


## The finishes a pack prop's surfaces wear, dark then light
## (`GearShapes.FINISHES`): painted metal gone to rust for most of the kit,
## cloth for tents and bags, plastic for screens and boxes. Empty for a prop
## left plain (a bonfire).
static func prop_finishes(file: String) -> Array:
	return PROP_FINISHES.get(file.get_file(), DEFAULT_PROP_FINISHES)


const DEFAULT_PROP_FINISHES := ["rustpaint", "rustpaint"]
const PROP_FINISHES := {
	"Bonfire.glb": [],
	"Tent.glb": ["fabric", "fabric"],
	"Backpack.glb": ["fabric", "fabric"],
	"Computer.glb": ["rustpaint", "polymer"],
	"Computer_Large.glb": ["rustpaint", "polymer"],
	"TV_1.glb": ["polymer", "polymer"],
	"TV_2.glb": ["polymer", "polymer"],
	"Cable_Long.glb": ["rubber", "rubber"],
	"Cable_Thick.glb": ["rubber", "rubber"],
}


## Sets how dark it is (`night`) and turns the night's lights to it: the
## lamps and sign glows in `NIGHT_GROUP`, off once dark enough to miss, and
## every `night_glow`.
func set_night(value: float) -> void:
	night = clampf(value, 0.0, 1.0)
	if not enabled or not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group(NIGHT_GROUP):
		var light := node as Light3D
		if light != null:
			var day := float(light.get_meta(NIGHT_DAY, 0.0))
			light.light_energy = lerpf(day, float(light.get_meta(NIGHT_ENERGY, 1.0)), night)
			light.visible = light.light_energy > 0.02
			if light.has_meta(NIGHT_RANGE) and light is SpotLight3D:
				var reach: Vector2 = light.get_meta(NIGHT_RANGE)
				(light as SpotLight3D).spot_range = lerpf(reach.x, reach.y, night)
	for entry: Array in _night_glows:
		var mat := entry[0] as StandardMaterial3D
		mat.emission_energy_multiplier = float(entry[1]) * lerpf(float(entry[2]), 1.0, night)
	for entry: Array in _night_wet:
		var wet := entry[0] as ShaderMaterial
		wet.set_shader_parameter("wetness", float(entry[1]) * night)
		wet.set_shader_parameter("rough_mult", float(entry[2]) * lerpf(1.0, night_sheen, night))
		wet.set_shader_parameter("tint", (entry[3] as Color) * lerpf(1.0, night_road_lift, night))


## Makes a `surface` wet as night falls (`set_night`): puddles up to
## `amount`, a sheen, and drawn lighter (`night_road_lift`), so a road
## shines under its lamps and reads in the dark. A surface is
## shared by everything with the same options, so a map asks for its own.
func wet_at_night(mat: Material, amount := 0.8) -> void:
	var sm := mat as ShaderMaterial
	if not enabled or sm == null:
		return
	for entry: Array in _night_wet:
		if entry[0] == sm:
			return
	var rough: Variant = sm.get_shader_parameter("rough_mult")
	var tint: Variant = sm.get_shader_parameter("tint")
	_night_wet.append([sm, amount, float(rough) if rough != null else 1.0,
			tint if tint is Color else Color.WHITE])
	sm.set_shader_parameter("wetness", amount * night)
	if tint is Color:
		sm.set_shader_parameter("tint", (tint as Color) * lerpf(1.0, night_road_lift, night))


## A glowing material that brightens as night falls (`set_night`): a lamp's
## lens or a sign's tubes. One per colour, energy and day share.
func night_glow(color: Color, energy: float, day := -1.0) -> StandardMaterial3D:
	var keep := night_glow_day if day < 0.0 else day
	var key := "night_glow:%s:%s:%s" % [color.to_html(), energy, keep]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.3)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy * lerpf(keep, 1.0, night)
	_materials[key] = m
	_night_glows.append([m, energy, keep])
	return m


## Lights a street lamp model hung by `prop` (or `SolidProp.place`): its
## lens ("Light" surfaces) glows `color` by night and a spot light under
## its head throws a pool `reach` metres down, coming on with `night`. The
## spot is the lens's middle, aimed down and a little along the model's +z
## (where a road lamp's head leans), with no shadow, and fades
## out past `night_light_reach`.
func light_lamp(lamp: Node3D, color: Color, energy := 6.0, reach := 22.0) -> void:
	if not enabled or lamp == null:
		return
	var lens := night_glow(color, 5.0, 0.05)
	var centre := Vector3.ZERO
	var found := 0
	for node: Node in lamp.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat == null or not String(mat.resource_name).begins_with("Light"):
				continue
			mi.set_surface_override_material(i, lens)
			var box := AABB()
			var verts: PackedVector3Array = MeshArrays.of(mi.mesh, i)[Mesh.ARRAY_VERTEX]
			if verts.is_empty():
				continue
			var to_lamp := lamp.global_transform.affine_inverse() * mi.global_transform \
					if lamp.is_inside_tree() else _relative(lamp, mi)
			box.position = to_lamp * verts[0]
			for v: Vector3 in verts:
				box = box.expand(to_lamp * v)
			centre += box.get_center()
			found += 1
	if found == 0:
		return
	var spot := SpotLight3D.new()
	spot.name = "Pool"
	spot.light_color = color
	spot.set_meta(NIGHT_ENERGY, energy)
	spot.light_energy = energy * night
	spot.visible = night > 0.02
	spot.spot_range = reach
	spot.spot_angle = 78.0
	spot.spot_attenuation = 1.2
	spot.shadow_enabled = false
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = night_light_reach
	spot.distance_fade_length = 40.0
	spot.position = centre / found - Vector3(0, 0.3, 0)
	# Down, leaning a little the way the head does (the model's +z).
	spot.rotation_degrees = Vector3(-118, 0, 0)
	spot.add_to_group(NIGHT_GROUP)
	lamp.add_child(spot)


## `node`'s transform in `root`'s space, out of the tree.
func _relative(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != root:
		if at is Node3D:
			t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


## A lit sign `width` metres across on its own frame, its words in `color`
## tubes that brighten at night (`night_glow`), with a soft glow thrown in
## front of it. Built facing -Z (its words read from there), its bottom
## edge at y = 0; the map stands it on posts and makes those solid.
func neon_sign(text: String, color: Color, width: float, height := 2.8) -> Node3D:
	if not enabled:
		return null
	var sign := Node3D.new()
	sign.name = "NeonSign"
	var back := StandardMaterial3D.new()
	back.albedo_color = Color(0.04, 0.04, 0.05)
	back.roughness = 0.6
	var tube := night_glow(color, 5.0, 0.35)
	var parts: Array = [
		[Vector3(width, height, 0.25), Vector3(0, height * 0.5, 0.15), back],
		[Vector3(width, 0.12, 0.1), Vector3(0, height, 0), tube],
		[Vector3(width, 0.12, 0.1), Vector3(0, 0, 0), tube],
		[Vector3(0.12, height, 0.1), Vector3(-width * 0.5, height * 0.5, 0), tube],
		[Vector3(0.12, height, 0.1), Vector3(width * 0.5, height * 0.5, 0), tube],
	]
	for part: Array in parts:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = part[2]
		mi.mesh = box
		mi.position = part[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign.add_child(mi)
	var words := Label3D.new()
	words.name = "Words"
	words.text = text
	words.font_size = 200
	words.pixel_size = minf(0.016, width * 0.8 / maxf(float(text.length()) * 120.0, 1.0))
	words.modulate = Color(color.r * 2.5, color.g * 2.5, color.b * 2.5)
	words.outline_size = 0
	words.shaded = false
	words.double_sided = false
	words.position = Vector3(0, height * 0.5, -0.05)
	words.rotation_degrees = Vector3(0, 180, 0)
	sign.add_child(words)
	var glow := OmniLight3D.new()
	glow.name = "Glow"
	glow.light_color = color
	glow.set_meta(NIGHT_ENERGY, 3.0)
	glow.light_energy = 3.0 * night
	glow.visible = night > 0.02
	glow.omni_range = maxf(12.0, width * 1.3)
	glow.shadow_enabled = false
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = night_light_reach
	glow.distance_fade_length = 40.0
	glow.position = Vector3(0, height * 0.5, -1.8)
	glow.add_to_group(NIGHT_GROUP)
	sign.add_child(glow)
	return sign


## Lighting for a closed room: a flat ambient fill and a dark backdrop, so an
## interior is readable without a sun. Does nothing on a headless server.
func interior(parent: Node3D, ambient: Color, energy: float) -> void:
	if not enabled:
		return
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient
	env.ambient_light_energy = energy
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.ssao_enabled = true
	bounce(env)
	var world_env := WorldEnvironment.new()
	world_env.name = "Interior"
	world_env.environment = env
	world_env.add_to_group(GameSettings.ATMOSPHERE_GROUP)
	GameSettings.fit_atmosphere(world_env)
	parent.add_child(world_env)
	# An interior has no storm. Characters must not keep the last raid's fog.
	_clear_storm_fog()


## The trim every built thing in a warzone shares, so a map's pieces read as
## one kit instead of loose props: "teal" running lights, "band" (a teal
## strip turned down low enough to keep its colour on a lit wall), "orange" furnace
## light, "beacon" (a red light that cuts through the haze, never fogged),
## "slag" (molten metal), "lava" (a sea of it, crust and drifting seams), "molten" (a puddle of
## the same, its crust cut small), "crack" (a dimmer glow for cracks in the ground),
## "scorch" (charred ground), "track" (a packed gravel road), "rut" (a dark wheel rut), "hazard" (orange and black stripes),
## "sandbag", "halo" (a glow round a far light), "flash" (a far blast),
## "beam" (a searchlight), "lamp_beam" (a work lamp's light in the smoke), "work_lamp" (its glass), "lance" (an orbital strike's column), "distant" (skyline silhouettes), "distant_lit" (the same with lit windows and burning floors),
## "distant_relief" (the same faintly lit by how a face turns, for the giants), "distant_window" (a lit window
## in a far hull, hazed with the silhouettes) and
## "horizon_glow" (fires past the rim, on a ring). Cached, so every piece
## shares one material.
## A kit trim sheet (`assets/props/megakit/textures`, the Megakit's own
## panel textures) as a material for `KitMesh` surfaces, which keep the
## kit's UVs: `sheet` names it ("Trim_01", "Props_Crates"), `tint` darkens and warms the
## kit's clean grey to suit a world. Plain colour where Look is off.
func kit_trim(sheet: String, tint: Color, rough := 0.75, metal := 0.45) -> Material:
	var key := "kit_trim:%s:%s:%s:%s" % [sheet, tint, rough, metal]
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	if enabled:
		var dir := "res://assets/props/megakit/textures/T_%s_" % sheet
		mat.albedo_texture = load(dir + "BaseColor.png") as Texture2D
		var bumps := load(dir + "Normal.png") as Texture2D
		if bumps != null:
			mat.normal_enabled = true
			mat.normal_texture = bumps
		mat.roughness = rough
		mat.metallic = metal
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		mat.albedo_color = tint * 0.5
	_materials[key] = mat
	return mat


func trim(kind: String) -> Material:
	var key := "trim:" + kind
	if _materials.has(key):
		return _materials[key]
	if kind in ["sun_shaft", "beam", "lamp_beam"]:
		# Light in the smoke with no hard sides or ends (`haze_beam.gdshader`):
		# sunlight through a break, each shaft faded by its instance "fade",
		# or a searchlight's pale beam, lit from its lamp at the top.
		var shaft := ShaderMaterial.new()
		shaft.shader = HAZE_BEAM_SHADER
		if kind == "beam":
			shaft.set_shader_parameter("tint", Color(0.9, 0.85, 0.72))
			shaft.set_shader_parameter("strength", 0.09)
			shaft.set_shader_parameter("top_fade", 0.04)
			shaft.set_shader_parameter("foot", 0.0)
			shaft.set_shader_parameter("near_fade", 40.0)
		elif kind == "lamp_beam":
			# A work lamp's light in the smoke under it, a few metres long.
			shaft.set_shader_parameter("tint", Color(1.0, 0.66, 0.34))
			shaft.set_shader_parameter("strength", LAMP_BEAM)
			shaft.set_shader_parameter("top_fade", 0.03)
			shaft.set_shader_parameter("foot", 0.0)
			shaft.set_shader_parameter("near_fade", 7.0)
		else:
			# Sunlight through smoke takes the smoke's colour: a deep amber,
			# never a pale cream band across the haze.
			shaft.set_shader_parameter("tint", Color(1.0, 0.5, 0.24))
		_materials[key] = shaft
		return shaft
	if kind == "lava" or kind == "molten":
		# A sea of lava (`lava.gdshader`): crust broken by drifting seams.
		# "molten" is a puddle's worth: the same, its crust and seams cut
		# small enough to show in a few metres, and burning lower.
		var lava := ShaderMaterial.new()
		lava.shader = LAVA_SHADER
		lava.set_shader_parameter("noise_tex", _noise_texture())
		if kind == "molten":
			lava.set_shader_parameter("scale", 0.14)
			lava.set_shader_parameter("flow", 0.01)
			lava.set_shader_parameter("glow", 1.7)
			lava.set_shader_parameter("ember", 0.12)
		_materials[key] = lava
		return lava
	if kind in ["distant", "distant_lit", "distant_relief", "distant_window", "horizon_glow"]:
		# Shaded by hand, so they hold their own against the haze:
		# `apply_mood` sets the silhouettes' haze from the mood.
		# "distant_lit" is the same with a far city's life in it: scattered
		# lit windows and burning floors, drawn in the shader, no lights.
		var shaded := ShaderMaterial.new()
		shaded.shader = HORIZON_GLOW_SHADER if kind == "horizon_glow" else SKYLINE_SHADER
		if kind == "distant_lit":
			shaded.set_shader_parameter("lit", 1.0)
		elif kind == "distant_relief":
			shaded.set_shader_parameter("relief", 1.6)
		elif kind == "distant_window":
			shaded.set_shader_parameter("dark", Color(0.95, 0.55, 0.24))
		_materials[key] = shaded
		return shaded
	var mat := StandardMaterial3D.new()
	match kind:
		"work_lamp":
			# A sodium work lamp's glass.
			mat.albedo_color = Color(0.3, 0.2, 0.1)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.7, 0.4)
			mat.emission_energy_multiplier = 5.0
		"band":
			# A stripe of old teal paint, worn to the steel: it never glows.
			return _keep(key, surface("metal", {"tint": Color(0.3, 0.72, 0.7), "metal": 0.1, "grime": 0.7,
					"saturation": 1.0, "scale": 0.5}))
		"teal", "orange", "beacon", "slag", "crack":
			var glow: Color = {"teal": Color(0.3, 0.95, 0.88), "orange": Color(1.0, 0.42, 0.1),
					"beacon": Color(1.0, 0.1, 0.06), "slag": Color(1.0, 0.36, 0.08), "crack": Color(1.0, 0.3, 0.05)}[kind]
			mat.albedo_color = glow * 0.25 if kind in ["teal", "orange", "beacon"] else Color(0.25, 0.06, 0.02)
			mat.emission_enabled = true
			mat.emission = glow
			mat.emission_energy_multiplier = {"teal": 1.6, "orange": 2.4, "beacon": 7.0, "slag": 2.6, "crack": 1.1}[kind]
			mat.roughness = 0.4
			if kind == "beacon":
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.albedo_color = glow
				mat.disable_fog = true
		# Ground worn by use or fire wears a scanned ground, so it reads up
		# close as earth and gravel rather than flat paint.
		"scorch":
			return _keep(key, surface("ground", {"tint": Color(0.2, 0.16, 0.14), "grime": 0.0, "saturation": 0.4,
					"scale": 0.35, "blend": "concrete", "blend_amount": 0.25}))
		"track":
			# Packed gravel: paler and greyer than any dirt, so a road reads.
			return _keep(key, surface("road", {"tint": Color(0.72, 0.68, 0.64), "grime": 0.0, "saturation": 0.35,
					"scale": 0.25, "blend": "ground", "blend_amount": 0.35}))
		"rut":
			return _keep(key, surface("ground", {"tint": Color(0.3, 0.25, 0.22), "grime": 0.0, "saturation": 0.4,
					"scale": 0.6, "wetness": 0.6}))
		"halo":
			# A soft glow round a far light, drawn over the haze.
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.albedo_texture = _soft_dot()
			mat.albedo_color = Color(1.0, 0.16, 0.08, 0.9)
			mat.disable_fog = true
		"flash":
			# A far gun flash or blast on the horizon: a bright soft glow the
			# haze never hides. Fade it with the instance's transparency.
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.albedo_texture = _soft_dot()
			mat.albedo_color = Color(1.0, 0.62, 0.3)
			mat.disable_fog = true
			# Sized by the instance's scale, which a billboard drops otherwise.
			mat.billboard_keep_scale = true
		"tracer":
			# A far tracer round: a bright streak the haze never hides,
			# coloured and faded by its instance colour (a MultiMesh's).
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.vertex_color_use_as_albedo = true
			mat.albedo_color = Color(1.0, 0.55, 0.22)
			mat.disable_fog = true
		"lance":
			# An orbital lance: a white-hot column from the sky that the haze
			# never hides. Fade it with the instance's transparency.
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.albedo_color = Color(0.82, 0.9, 1.0, 0.85)
			mat.disable_fog = true
		"flak_smoke":
			# The puff a flak shell leaves hanging, lit by the fires below: haze softens it like
			# any far smoke. Fade it with the instance's transparency.
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_texture = smoke_puff()
			mat.albedo_color = Color(0.24, 0.12, 0.08, 0.65)
			mat.billboard_keep_scale = true
		"hazard":
			var stripes := Image.create(32, 32, false, Image.FORMAT_RGB8)
			for y in 32:
				for x in 32:
					stripes.set_pixel(x, y, Color(0.85, 0.42, 0.1) if (x + y) % 32 < 16 else Color(0.07, 0.06, 0.06))
			stripes.generate_mipmaps()
			mat.albedo_texture = ImageTexture.create_from_image(stripes)
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_scale = Vector3(0.9, 0.9, 0.9)
			mat.roughness = 0.7
			mat.metallic = 0.3
		"sandbag":
			return surface("ground", {"tint": Color(0.62, 0.52, 0.4), "grime": 0.7, "saturation": 0.5, "scale": 0.9})
		_:
			mat.albedo_color = Color(0.3, 0.28, 0.27)
	_materials[key] = mat
	return mat


func _keep(key: String, mat: Material) -> Material:
	_materials[key] = mat
	return mat


## A small light with no shadow, for lamps and fires.
## The way through a portal out in the world (`PortalVeil`): `mode`
## `PortalVeil.IN` opens the lane at `at` (a portal `size` metres across)
## and brings it up to fill the view; `PortalVeil.OUT` starts with the view
## filled by the lane and opens the world through it at `at`. `lane` is the
## view between places' own texture, `tint` its light. Added under `parent`
## (anything in the world the camera draws); frees itself once played.
## Null when headless.
func portal_veil(parent: Node, mode: int, at: Vector3, size: float, lane: Texture2D, tint: Color, time: float) -> Node3D:
	if not enabled or parent == null or not parent.is_inside_tree():
		return null
	var veil: Node3D = PortalVeil.new()
	veil.name = "PortalVeil"
	veil.size = size
	veil.setup(mode, at, lane, tint, time)
	parent.add_child(veil)
	return veil


## The way through a portal's surface `sheet` (a quad facing +Z; meta
## "oval" for an upright oval, "over" for one laid over a look of its own,
## `Portal.surface`): it turns into the lane as the camera is
## carried through it (`PortalVeil.THROUGH`). Null when headless.
func portal_through(parent: Node, sheet: MeshInstance3D, lane: Texture2D, tint: Color, time: float) -> Node3D:
	if not enabled or parent == null or not parent.is_inside_tree() or sheet == null or not sheet.is_inside_tree():
		return null
	var quad := sheet.mesh as QuadMesh
	if quad == null:
		return null
	var veil: Node3D = PortalVeil.new()
	veil.name = "PortalVeil"
	veil.setup_through(sheet.global_transform, quad.size * Vector2(sheet.global_basis.x.length(), sheet.global_basis.y.length()),
			bool(sheet.get_meta("oval", false)), lane, tint, time, bool(sheet.get_meta("over", false)))
	parent.add_child(veil)
	return veil


## A portal you walk through, standing: an upright oval `size` metres of
## moving light in `tint` with a lit rim, facing +Z
## (`portal_surface.gdshader`), the one the way through starts from.
func portal_surface(size: Vector2, tint: Color) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/portal_surface.gdshader")
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("oval", true)
	var quad := QuadMesh.new()
	quad.size = size
	var sheet := MeshInstance3D.new()
	sheet.name = "Surface"
	sheet.mesh = quad
	sheet.material_override = mat
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.set_meta("oval", true)
	return sheet


## A watch portal's look (`PortalOpening`): an upright oval cut in the air,
## standing on the ground and facing +Z, with the picture `view_path` of the
## place it leads to behind it (its far wall `reach` m off), edged and lit in
## `tint`, `type`'s weather drifting out of it. Null when headless.
func portal_opening(view_path: String, reach: float, tint: Color, type: PlanetType, usable: bool) -> Node3D:
	if not enabled:
		return null
	var weather := ""
	var speck := Color.WHITE
	if type != null:
		weather = str(type.weather.get("air", ""))
		if weather == "":
			weather = str(type.weather.get("storm", ""))
		speck = type.ground.get("crack_glow", Color(1.0, 0.4, 0.1)) if weather == "embers" \
				else GateLook.SPECK_COLORS.get(weather, Color.WHITE)
	var opening: Node3D = PortalOpening.new()
	opening.setup(view_path, reach, tint, weather, speck, usable)
	return opening


## The view between places (`GateLook.transit`): the lane drawn from
## `lane`, and pointing its flare at a destination's planet.
func gate_transit(lane: Texture2D) -> ShaderMaterial:
	return GateLook.transit(lane)


func aim_gate_transit(mat: ShaderMaterial, type: PlanetType) -> void:
	GateLook.aim_transit(mat, type)


## A deploy gate's glimpse of the world it leads to, from that world's
## planet (`GateLook.window`): a sheet `size` metres facing +Z.
func gate_window(type: PlanetType, size: Vector2, rim: Color, seed := 0.0) -> MeshInstance3D:
	return GateLook.window(type, size, rim, seed)


## The colour a world's gate glows in, from its planet (`GateLook.world_color`).
## Pure data: callable headless, where the map still builds its trims.
func gate_color(type: PlanetType) -> Color:
	return GateLook.world_color(type)


## A world's emblem for its gate (`GateLook.crest`).
func gate_crest(type: PlanetType, size: float, color: Color) -> MeshInstance3D:
	return GateLook.crest(type, size, color)


## A sealed gate's frosted shutter with a hologram on it (`GateLook.teaser`).
func gate_teaser(size: Vector2, rim: Color) -> MeshInstance3D:
	return GateLook.teaser(size, rim)


## A slatted panel showing how full a world is (`GateLook.meter`).
func gate_meter(size: Vector2, color: Color, slats: int) -> MeshInstance3D:
	return GateLook.meter(size, color, slats)


## A strip of gate trim that a pulse can run up (`GateLook.trim`).
func gate_trim(strip: MeshInstance3D, color: Color, height: float) -> void:
	GateLook.trim(strip, color, height)


## Someone arriving in a safe zone: a column of light drops from high
## overhead onto `at`'s spot, flares on the floor in a widening ring and
## draws in to nothing, then frees itself. View only, no light cast;
## `PlazaView` calls it for each newcomer. Null where `Look` is off.
func arrival_beam(parent: Node3D, at: Vector3, color: Color, height := 70.0, time := 1.6) -> Node3D:
	if not enabled or parent == null:
		return null
	var root := Node3D.new()
	root.name = "ArrivalBeam"
	parent.add_child(root)
	root.global_position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mat.albedo_color = Color(color.r, color.g, color.b, 0.0)
	var shaft := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.2
	tube.bottom_radius = 0.75
	tube.height = height
	tube.radial_segments = 16
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	shaft.mesh = tube
	shaft.material_override = mat
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# It falls: the column grows down from the sky to the floor.
	shaft.position.y = height * 1.5
	root.add_child(shaft)
	var ring_mat := mat.duplicate() as StandardMaterial3D
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.7
	torus.rings = 24
	torus.ring_segments = 6
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.1, 1.0)
	ring.position.y = 0.05
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var bright := Color(color.r, color.g, color.b, 0.85)
	var gone := Color(color.r, color.g, color.b, 0.0)
	var drop := time * 0.25
	# Two steps: the fall, then the landing (the ring spreads, the column
	# draws in and both fade).
	var tween := root.create_tween()
	tween.tween_property(shaft, "position:y", height * 0.5, drop).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(mat, "albedo_color", bright, drop * 0.6)
	tween.tween_property(ring_mat, "albedo_color", bright, 0.06)
	tween.tween_property(ring, "scale", Vector3(3.2, 0.1, 3.2), time - drop).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_property(shaft, "scale", Vector3(0.05, 1.0, 0.05), time - drop).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(mat, "albedo_color", gone, time - drop).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(ring_mat, "albedo_color", gone, time - drop)
	tween.tween_callback(root.queue_free)
	return root


func lamp(color: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	return light


## The glow lamps and fires hang in smoky air (`lamp_halo.gdshader`), all in
## one draw however many: each of `glows` is [where, size in metres, colour
## (its alpha how strong), flicker 0 to 1]. Each fades with distance as the
## smoke takes it; `show_lamp_glow` hides them all in a storm.
func halos(glows: Array[Array]) -> MultiMeshInstance3D:
	if not enabled or glows.is_empty():
		return null
	var quad := QuadMesh.new()
	quad.material = _halo_material()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = quad
	many.instance_count = glows.size()
	var box := AABB(glows[0][0], Vector3.ZERO)
	for i in glows.size():
		var at: Vector3 = glows[i][0]
		var size: float = glows[i][1]
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
		many.set_instance_color(i, glows[i][2])
		many.set_instance_custom_data(i, Color(fposmod(i * 0.381, 1.0), glows[i][3], 0.0, 0.0))
		box = box.merge(AABB(at - Vector3.ONE * size * 0.5, Vector3.ONE * size))
	var node := MultiMeshInstance3D.new()
	node.name = "Halos"
	node.multimesh = many
	node.custom_aabb = box
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _halo_material() -> ShaderMaterial:
	if not _materials.has("halos"):
		var mat := ShaderMaterial.new()
		mat.shader = LAMP_HALO_SHADER
		_materials["halos"] = mat
	return _materials["halos"]


## How much of every halo and lamp beam shows (0 to 1): a storm's ash hides
## them. Asked every frame, written only when it changes.
func show_lamp_glow(share: float) -> void:
	if not enabled or is_equal_approx(share, _lamp_glow):
		return
	_lamp_glow = share
	_halo_material().set_shader_parameter("shown", share)
	(trim("lamp_beam") as ShaderMaterial).set_shader_parameter("strength", LAMP_BEAM * share)


## A lamp beam's strength in clear smoke.
const LAMP_BEAM := 0.16
var _lamp_glow := 1.0


## The model files opened so far, whose kinds of material are kept.
var _files_opened := {}

## A model from its file, as it is in there.
func _instance(path: String) -> Node3D:
	var scene := load(path) as PackedScene
	if scene == null:
		push_warning("Look: missing model %s" % path)
		return null
	var made := scene.instantiate() as Node3D
	if made != null:
		# It holds the file it came from: the next copy is made of what is in
		# memory, clips and materials included, not read from disk again
		# (9 ms a person, over 100 with every clip).
		made.set_meta("file", scene)
		if not _files_opened.has(path):
			# What a model wears in its file is often painted over at once, so
			# nobody would find its kind of material when the model goes.
			_files_opened[path] = true
			MaterialKinds.keep(made, {})
	return made


## Scales `model` so it measures `target` meters (tallest side if `by_height`,
## else longest side), centers it on X and Z, and rests it on y = 0.
func _fit(model: Node3D, key: String, target: float, by_height: bool) -> void:
	var box: AABB
	if _prop_sizes.has(key):
		box = _prop_sizes[key]
	else:
		box = model_bounds(model)
		_prop_sizes[key] = box
	var measure := box.size.y if by_height else maxf(box.size.x, maxf(box.size.y, box.size.z))
	if measure <= 0.0001:
		return
	var s := target / measure
	model.scale *= s
	var center := box.get_center()
	model.position -= Vector3(center.x, box.position.y, center.z) * s


## Bounds of every mesh under `root`, in `root`'s parent space. Works before
## the node is in the tree.
static func model_bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		var xform := mesh_node.transform
		var up := mesh_node.get_parent()
		while up != null and up != root.get_parent():
			if up is Node3D:
				xform = (up as Node3D).transform * xform
			up = up.get_parent()
		var box := xform * mesh_node.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


## Swaps a model's clean pack materials for worn ones that keep its colors.
## With `finishes` (dark, light: `GUN_FINISHES` for a pack gun, light shells
## polymer and dark frames gunmetal; `prop_finishes` for a prop), its
## surfaces also wear gear finishes, each tile `tile_scale` times its size.
func _weather_model(model: Node3D, wear: float, metal: float, finishes: Array = [], tile_scale := 1.0) -> void:
	var finished := finishes.size() == 2
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		# Metres one unit of the mesh's own space spans: the finish's tile is
		# in metres, the model is scaled to its length (`_fit`), and the pack's
		# meshes sit under nodes of their own scale (100 in the guns).
		var unit := 1.0
		if finished:
			unit = absf(_relative(model.get_parent() if model.get_parent() else model, mesh_node).basis.get_scale().x) / tile_scale
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.get_active_material(i) as BaseMaterial3D
			if source == null:
				continue
			var finish := ""
			if finished and not source.emission_enabled:
				finish = finishes[1] if source.albedo_color.get_luminance() > 0.3 else finishes[0]
			mesh_node.set_surface_override_material(i, _worn(source, wear, metal, finish, unit))


## The finishes a pack gun's frame and shell wear (`GearShapes.FINISHES`).
const GUN_FINISHES: Array[String] = ["gunmetal", "polymer"]


func _worn(source: BaseMaterial3D, wear: float, metal: float, finish := "", unit := 1.0) -> ShaderMaterial:
	var key := "%d/%.2f/%.2f/%s/%.3f" % [source.get_instance_id(), wear, metal, finish, unit]
	if _gear_materials.has(key):
		return _gear_materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = GEAR_SHADER
	if source.albedo_texture:
		mat.set_shader_parameter("base_tex", source.albedo_texture)
	mat.set_shader_parameter("base_color", source.albedo_color)
	if source.emission_enabled:
		mat.set_shader_parameter("emission_color", source.emission * source.emission_energy_multiplier)
	if source.vertex_color_use_as_albedo and source.vertex_color_is_srgb:
		# Painted in its vertices, their alpha saying what glows (`RigModel.paint`).
		mat.set_shader_parameter("vertex_paint", 1.0)
		mat.set_shader_parameter("vertex_glow", source.emission_energy_multiplier)
	var dir := TEXTURES + "Metal063/"
	mat.set_shader_parameter("grime_albedo", load(dir + "Color.jpg"))
	mat.set_shader_parameter("grime_rough", load(dir + "Roughness.jpg"))
	mat.set_shader_parameter("wear", wear)
	mat.set_shader_parameter("metal", metal)
	var maps := GearShapes.finish_maps(finish) if finish != "" else {}
	if not maps.is_empty():
		var def: Dictionary = GearShapes.FINISHES[finish]
		mat.set_shader_parameter("finish_on", 1.0)
		mat.set_shader_parameter("finish_albedo", maps["Color"])
		mat.set_shader_parameter("finish_normal", maps["NormalGL"])
		mat.set_shader_parameter("finish_orm", maps["ORM"])
		mat.set_shader_parameter("finish_scale", unit / float(def["tile"]))
		mat.set_shader_parameter("finish_rough_mean", def["rough"])
		mat.set_shader_parameter("finish_metal_mean", def["metal"])
	_bind_storm(mat)
	_gear_materials[key] = mat
	return mat


# --- Dressing what the game spawns -----------------------------------------------

## Dresses `actor` now rather than at the end of the frame it entered, so
## whoever spawns a crowd can spread their bodies over frames
## (`breathe` between them) instead of having them all built in one.
func dress_actor_now(actor: Actor) -> void:
	if enabled:
		_dress_actor(actor)


## Has workers make what is slow about a person's look, and what their build
## shares, before they are dressed in it (`Human.prepare`): ask for a whole
## crowd ahead, then again before dressing each. True when they can be dressed
## without a wait.
func prepare_person(appearance: Dictionary) -> bool:
	return not enabled or Human.prepare(self, appearance)


## Waits, the frames going on, until other threads have shaped the face and hair
## of whoever `body` is to be drawn as (`prepare_person`): up to 50 ms for each
## soldier with ones nobody wore before. The plain shape it stands in for the
## body with is not drawn meanwhile. For a body that is no person, or one with
## nothing left to make, there is no wait.
func _face_ready(body: Actor) -> void:
	if body == null or body.has_node("Skin"):
		return
	var who := _person(SKINS.get(body.get_meta("look", DEFAULT_SKIN), SKINS[DEFAULT_SKIN]), body.get_meta("appearance", {}),
			String(body.name), body.get_meta("uniform", {}))
	if who.is_empty():
		return
	# Even asking for a face takes up to 8 ms the first time, and an army asks
	# in one frame.
	if spread_dressing:
		await _turn()
	if not is_instance_valid(body) or prepare_person(who):
		return
	ActorSkin.take_plain(body)
	_off_frame += 1
	while is_instance_valid(body) and on_workers() and not prepare_person(who):
		await get_tree().process_frame
	_off_frame -= 1


func _dress_actor(actor: Actor) -> void:
	if not is_instance_valid(actor) or actor.has_node("Skin"):
		return
	var skin := ActorSkin.new()
	skin.name = "Skin"
	skin.look = self
	skin.actor = actor
	actor.add_child(skin)
	_show_between_ticks(actor)


## Shows `body` smoothly between physics ticks (`ShownMotion`).
func _show_between_ticks(body: Node3D) -> void:
	if is_instance_valid(body) and not body.has_node("ShownMotion"):
		var motion := ShownMotion.new()
		motion.name = "ShownMotion"
		body.add_child(motion)


## Gives an actor a chosen appearance (see `human.gd`), now or before it is
## dressed. Cosmetic only, and safe on a headless server, where it just
## records the choice so it can be sent on to clients.
func set_appearance(actor: Actor, appearance: Variant) -> void:
	actor.set_meta("appearance", Human.sanitize(appearance))
	var old := actor.get_node_or_null("Skin")
	if not enabled or old == null:
		return
	old.name = "OldSkin"
	old.queue_free()
	_dress_actor(actor)


## The person a skin of people (`def`, its entry in `SKINS`) is drawn as: the
## `appearance` chosen, or for anyone who has chosen none a steady random look
## picked by `who`, in `uniform` when one is given ("top" and "bottom"
## `Human.CLOTH_COLORS` indices, an army's). {} for a skin that is no person.
static func _person(def: Dictionary, appearance: Dictionary, who: String, uniform: Dictionary) -> Dictionary:
	if not def.has("people"):
		return {}
	if not appearance.is_empty():
		return Human.sanitize(appearance)
	var chosen := Human.for_name(who, def["people"])
	if uniform.is_empty():
		return chosen
	chosen.merge(uniform, true)
	return Human.sanitize(chosen)


## The model a skin wears, with its materials made: {"model": Node3D,
## "materials": Array[ShaderMaterial], "chosen": the person's appearance (empty
## for a skin that is not a person)}, or {} when the art is missing.
## `appearance` and `uniform` only matter for skins of people (`_person`);
## `who` picks their look, or which of its models another skin wears.
func character(skin_name: String, appearance: Dictionary = {}, who := "", uniform: Dictionary = {}) -> Dictionary:
	var def: Dictionary = SKINS.get(skin_name, SKINS[DEFAULT_SKIN])
	var model: Node3D
	var chosen := _person(def, appearance, who, uniform)
	if not chosen.is_empty():
		model = Human.build(self, chosen)
	else:
		var scenes: Array = def["scenes"]
		model = _instance(CHARACTERS + scenes[hash(who) % scenes.size()])
	if model == null:
		return {}
	for hidden: String in def.get("hide", []):
		var node := model.find_child(hidden, true, false) as Node3D
		if node:
			node.visible = false
	var materials: Array[ShaderMaterial] = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		materials.append_array(dress_surfaces(node as MeshInstance3D, def, chosen))
	return {"model": model, "materials": materials, "chosen": chosen}


## Gives each surface of a character's `mesh_node` its own
## `character.gdshader` material, made from the surface's pack material, and
## returns them. `def` is the skin's entry in `SKINS`; `chosen`, a person's
## appearance (empty for a skin that is not a person).
func dress_surfaces(mesh_node: MeshInstance3D, def: Dictionary, chosen: Dictionary) -> Array[ShaderMaterial]:
	var materials: Array[ShaderMaterial] = []
	var tint: Color = def.get("tint", Color.WHITE)
	for i in mesh_node.mesh.get_surface_count():
		var source := mesh_node.get_active_material(i) as BaseMaterial3D
		if source == null:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = CHARACTER_SHADER
		if source.albedo_texture:
			mat.set_shader_parameter("base_tex", source.albedo_texture)
		mat.set_shader_parameter("base_color", source.albedo_color)
		mat.set_shader_parameter("tint", tint)
		for param: String in ["saturation", "brightness", "metal", "rough"]:
			if def.has(param):
				mat.set_shader_parameter(param, def[param])
		if source.emission_enabled:
			mat.set_shader_parameter("emission_color", source.emission * 2.5)
		_bind_storm(mat)
		if not chosen.is_empty():
			var slot: String = mesh_node.get_meta("slot", "")
			if source.normal_enabled and source.normal_texture:
				mat.set_shader_parameter("normal_tex", source.normal_texture)
				mat.set_shader_parameter("normal_amount", 1.0)
			if source.roughness_texture:
				mat.set_shader_parameter("rough_tex", source.roughness_texture)
				mat.set_shader_parameter("rough_from_tex", 1.0)
			mat.set_shader_parameter("has_rest", 1.0)
			var kind := Human.surface_kind(slot, source.resource_name)
			mat.set_shader_parameter("surface_kind", kind)
			var pick := Human.color_for(chosen, slot, source.resource_name, mesh_node.name == Human.SLOT_NODES["head"])
			if pick.has("color"):
				mat.set_shader_parameter("recolor", pick["color"])
				mat.set_shader_parameter("recolor_amount", 1.0)
				mat.set_shader_parameter("recolor_shading", 1.0 if pick["keep_shading"] else 0.0)
			var iris: Variant = Human.iris_for(chosen)
			if kind == 3 and iris != null:
				mat.set_shader_parameter("iris_color", iris)
				mat.set_shader_parameter("iris_amount", 1.0)
			var suit := Human.suit_for(chosen, slot)
			if kind == 2 and not suit.is_empty():
				# The tactical suit: `ActorSkin._wear_undersuit` recolours it
				# under a frame and gives this back.
				mat.set_meta("own_suit", suit)
				mat.set_meta("suit_slot", slot)
				mat.set_shader_parameter("suit", 1.0)
				mat.set_shader_parameter("modelled", 1.0 if Human.Clothes.worn(mesh_node) else 0.0)
				mat.set_shader_parameter("suit_color", suit["color"])
				mat.set_shader_parameter("suit_trim", suit["trim"])
				mat.set_shader_parameter("suit_pattern", suit.get("pattern", 0))
				mat.set_shader_parameter("suit_cut", suit["cut"])
				mat.set_shader_parameter("suit_material", suit["material"])
				mat.set_shader_parameter("suit_second", suit["second"])
				mat.set_shader_parameter("suit_leather", suit["leather"])
				mat.set_shader_parameter("suit_gear", suit["gear"])
				var boots := Human.boot_for(chosen)
				mat.set_shader_parameter("suit_boot", boots["boot"])
				mat.set_shader_parameter("suit_boot_color", boots["color"])
				var marks := Human.body_marks(chosen.get("build", "m"))
				for mark: String in marks:
					mat.set_shader_parameter(mark, marks[mark])
		mesh_node.set_surface_override_material(i, mat)
		materials.append(mat)
	return materials


## How far a person's boots reach under the rig's floor, a share of the height.
const SOLE_UNDER := 0.005


## Scales a character model to `height` meters and puts its feet at the
## origin of `holder`, the node it sits under, going by where the skeleton's
## bones are in the current pose. Mesh bounds are no use here: skinned meshes
## report their unposed size.
func stand_model(holder: Node3D, model: Node3D, height: float) -> void:
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		_fit(model, "skin:" + model.name, height, true)
		return
	var to_holder := holder.global_transform.affine_inverse() * skeleton.global_transform
	var low := INF
	var high := -INF
	for i in skeleton.get_bone_count():
		var y := (to_holder * skeleton.get_bone_global_pose(i).origin).y
		low = minf(low, y)
		high = maxf(high, y)
	if high - low < 0.001:
		return
	# Bones stop at the ankle and the base of the head; allow for both ends.
	var head_up := height * (1.0 / 1.22 + 0.06)
	var foot_up := height * 0.06
	var root := skeleton.find_bone("Root")
	if root >= 0 and skeleton.get_bone_parent(root) < 0 \
			and (to_holder * skeleton.get_bone_global_pose(root).origin).y <= low + 0.001:
		# A person's rig has a bone on the floor itself, between the soles:
		# left the ankle's allowance as well, everyone hung 10 cm in the air.
		foot_up = SOLE_UNDER * height
	var s := (head_up - foot_up) / (high - low)
	model.scale *= s
	model.position.y = -low * s + foot_up


## A valid appearance from anything a save file or a client hands over.
func clean_appearance(raw: Variant, owned: Array = []) -> Dictionary:
	return Human.player_look(raw, owned)


## Power weapons built for this game in Blender (`tools/blender/guns/`:
## `rail_lance.py`, `helion.py`, `arc_mortar.py`, `storm_cannon.py`), picked
## by tag, first match wins. Each keeps the hand places of the box model it
## replaced (`_power_model`, still the fallback), so holds and recoil read
## the same.
const POWER_MODELS := [
	["railgun", "Verge_RailLance.glb"],
	["launcher", "Verge_Helion.glb"],
	["grenade_launcher", "Verge_ArcMortar.glb"],
	["minigun", "Verge_StormCannon.glb"],
]


## One of our own power weapon models, laid out like `_power_model`'s: a
## "Model" node pointing along -Z with every piece and marker as its own
## child (the still pieces merged one mesh per material), its "Glow" parts
## lit in the weapon's colour (`Gun.tracer_color`), a rotary gun's barrels
## under a "Barrels" node on the spin axis, and no shadows. Null when the
## weapon has no model of ours.
func _own_power_model(gun: Gun) -> Node3D:
	var file := ""
	for entry: Array in POWER_MODELS:
		if ItemDB.has_tag(gun.item_id, entry[0]):
			file = entry[1]
			break
	if file == "" or not ResourceLoader.exists(OWN_GUNS + file):
		return null
	var model := _instance(OWN_GUNS + file)
	if model == null:
		return null
	_paint_gun(model, OWN_GUNS + file)
	var holder := Node3D.new()
	holder.name = "Model"
	# Built along +X like our other guns; held along -Z.
	model.rotation.y = PI / 2.0
	holder.add_child(model)
	var glow: Color = gun.tracer_color
	var lit := _power_mat(glow, 0.0, 0.4, glow, 1.4)
	var spin: Node3D = null
	var from_spin := model.find_child("Barrels", true, false) as Node3D
	if from_spin != null:
		spin = Node3D.new()
		spin.name = "Barrels"
		holder.add_child(spin)
	for node in model.find_children("*", "Node3D", true, false):
		var piece := node as Node3D
		var mesh := piece as MeshInstance3D
		if mesh == null and not piece.name in ["Grip", "Trigger", "TriggerRest", "ForeGrip", "Muzzle", "Stock", "Sight"]:
			continue
		var at := _relative(holder, piece)
		var to: Node3D = spin if spin != null and from_spin.is_ancestor_of(piece) else holder
		var marker: Node3D = piece
		if mesh != null:
			mesh.get_parent().remove_child(mesh)
			mesh.transform = at
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			to.add_child(mesh)
		else:
			# A marker comes out as a plain node with its frame.
			marker = Marker3D.new()
			# The rear sight is where the eye looks along it (`ActionPose.sight_local`).
			marker.name = "IronSight" if piece.name == "Sight" else piece.name
			marker.transform = at
			to.add_child(marker)
	model.free()
	if spin != null:
		merge_pieces(spin)
	merge_pieces(holder)
	# Lit in the weapon's own colour, once merged (an override keeps a piece
	# out of a merge).
	for node in holder.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(i)
			if mat != null and mat.resource_name == "Glow":
				mesh.set_surface_override_material(i, lit)
	var fore := holder.get_node_or_null("ForeGrip") as Node3D
	var grip := holder.get_node_or_null("Grip") as Node3D
	if fore != null and grip != null and fore.position.y > grip.position.y + 0.05:
		# A fore grip above the gun hand is a carry handle on top (the
		# Storm Cannon's, the Arc Mortar's), held from above, palm on the
		# bar and fingers curled over its front (`WeaponArm._support_turn`).
		fore.set_meta("fingers", Vector3(0.3, -0.35, -1.0))
		fore.set_meta("palm", Vector3(0.0, -1.0, 0.0))
	return holder


## Power weapons are sci-fi through and through: dark armoured bodies
## with glowing coils, cells and vents in the weapon's own colour
## (`Gun.tracer_color`). Built from shapes, picked by tag, pointing along -Z.
func _power_model(gun: Gun) -> Node3D:
	# The house finish the guns share (`_dress_gun`): graphite frames,
	# ceramic shells and the weapon's own light in coils and cells.
	var glow: Color = gun.tracer_color
	var body := _power_mat(GUN_FRAME, 0.55, 0.4)
	var shell := _power_mat(GUN_SHELL.darkened(0.08), 0.1, 0.45)
	var trim := _power_mat(Color(0.42, 0.45, 0.5), 0.75, 0.3)
	var lit := _power_mat(glow, 0.0, 0.4, glow, 1.4)
	var holder := Node3D.new()
	holder.name = "Model"
	var tags: Array = ItemDB.get_item(gun.item_id).get("tags", [])
	if "railgun" in tags:
		# Rail Lance: a ceramic-shelled receiver, a capacitor bank on top,
		# and two long rails with charge coils and a lit spine between them.
		_power_box(holder, Vector3(0.09, 0.12, 0.5), Vector3(0, -0.02, 0.0), body)
		_power_box(holder, Vector3(0.1, 0.05, 0.4), Vector3(0, 0.055, -0.02), shell)
		_power_box(holder, Vector3(0.06, 0.1, 0.2), Vector3(0, -0.03, 0.33), body)
		_power_box(holder, Vector3(0.064, 0.04, 0.16), Vector3(0, 0.03, 0.33), shell)
		for i in 3:
			_power_box(holder, Vector3(0.03, 0.022, 0.05), Vector3(0, 0.09, -0.12 + i * 0.07), lit)
		for side in [-1.0, 1.0]:
			_power_box(holder, Vector3(0.025, 0.06, 0.85), Vector3(0.045 * side, 0.02, -0.55), trim)
			_power_box(holder, Vector3(0.028, 0.02, 0.8), Vector3(0.045 * side, 0.058, -0.53), shell)
			_power_box(holder, Vector3(0.03, 0.03, 0.04), Vector3(0.045 * side, 0.02, -0.99), lit)
			_power_box(holder, Vector3(0.004, 0.012, 0.3), Vector3(0.052 * side, -0.01, 0.02), lit)
		for i in 6:
			_power_box(holder, Vector3(0.07, 0.07, 0.022), Vector3(0, 0.02, -0.28 - i * 0.12), lit)
		_power_cyl(holder, 0.008, 0.72, Vector3(0, 0.02, -0.6), lit)
		_power_grip(holder, Vector3(0.05, 0.14, 0.08), Vector3(0, -0.14, 0.08), body, Vector3(0, -0.075, -0.2))
		_power_box(holder, Vector3(0.05, 0.03, 0.14), Vector3(0, -0.095, -0.2), shell)
	elif "launcher" in tags:
		# Helion: a ceramic plasma tube banded in graphite, a lit vent at the
		# mouth and the exhaust, a sight box and a battery along its side.
		_power_cyl(holder, 0.085, 0.85, Vector3(0, 0.02, -0.25), shell)
		for z: float in [-0.6, -0.25, 0.1]:
			_power_cyl(holder, 0.092, 0.05, Vector3(0, 0.02, z), body)
		_power_cyl(holder, 0.075, 0.03, Vector3(0, 0.02, -0.675), lit)
		_power_cyl(holder, 0.07, 0.03, Vector3(0, 0.02, 0.17), lit)
		_power_box(holder, Vector3(0.05, 0.05, 0.14), Vector3(-0.06, 0.12, -0.05), body)
		_power_box(holder, Vector3(0.03, 0.02, 0.02), Vector3(-0.06, 0.12, -0.125), lit)
		_power_box(holder, Vector3(0.03, 0.06, 0.4), Vector3(0.095, 0.0, -0.25), body)
		_power_box(holder, Vector3(0.006, 0.02, 0.34), Vector3(0.112, 0.0, -0.25), lit)
		_power_grip(holder, Vector3(0.05, 0.14, 0.07), Vector3(0, -0.12, -0.05), body, Vector3(0, -0.06, -0.38))
		_power_box(holder, Vector3(0.04, 0.09, 0.05), Vector3(0, -0.09, -0.38), body)
	elif "grenade_launcher" in tags:
		# Arc Mortar: a short fat barrel ringed with coils over a lit drum of
		# arc charges half sheathed in ceramic, and a stub stock.
		_power_box(holder, Vector3(0.08, 0.1, 0.45), Vector3(0, 0.0, -0.15), body)
		_power_box(holder, Vector3(0.09, 0.04, 0.32), Vector3(0, 0.06, -0.1), shell)
		_power_cyl(holder, 0.05, 0.35, Vector3(0, 0.05, -0.45), trim)
		_power_cyl(holder, 0.06, 0.04, Vector3(0, 0.05, -0.62), body)
		for i in 3:
			_power_cyl(holder, 0.056, 0.012, Vector3(0, 0.05, -0.36 - i * 0.07), lit)
		var drum := _power_cyl(holder, 0.1, 0.12, Vector3(0, -0.06, -0.12), _power_mat(glow.darkened(0.3), 0.0, 0.4, glow, 0.7))
		drum.rotation = Vector3(0, 0, PI / 2.0)
		for side in [-1.0, 1.0]:
			var cover := _power_cyl(holder, 0.075, 0.01, Vector3(0.062 * side, -0.06, -0.12), shell)
			cover.rotation = Vector3(0, 0, PI / 2.0)
		_power_box(holder, Vector3(0.06, 0.08, 0.16), Vector3(0, -0.01, 0.15), body)
		_power_box(holder, Vector3(0.065, 0.03, 0.12), Vector3(0, 0.04, 0.16), shell)
		_power_grip(holder, Vector3(0.05, 0.14, 0.07), Vector3(0, -0.13, 0.08), body, Vector3(0, -0.045, -0.3))
	else:
		_minigun(holder, body, shell, trim, lit)
	return holder


## The Storm Cannon, a rotary gun after Caleb's references: a motor
## housing with a cluster of six barrels in front that spins on its own
## (the "Barrels" node, turned by `ActorSkin._update_barrels` from
## `Gun.spin_fraction`), clamped by collars, a D-shaped spade grip at the
## back for the gun hand, a carry handle across the top for the off hand
## and an ammo drum feeding it from the right. Held braced at the hip
## (`ActionPose.shoulders_never`). Still pieces are merged one mesh per
## material, the spinning ones under their own node the same way.
func _minigun(holder: Node3D, body: Material, shell: Material, trim: Material, lit: Material) -> void:
	var barrel := _power_mat(Color(0.17, 0.18, 0.2), 0.85, 0.32)
	# The motor housing and its fairing.
	_power_cyl(holder, 0.09, 0.3, Vector3(0, 0, 0.04), body)
	_power_box(holder, Vector3(0.15, 0.05, 0.26), Vector3(0, 0.075, 0.04), shell)
	_power_cyl(holder, 0.072, 0.04, Vector3(0, 0, 0.2), trim)
	_power_cyl(holder, 0.094, 0.022, Vector3(0, 0, -0.075), lit)
	_power_cyl(holder, 0.1, 0.05, Vector3(0, 0, -0.13), trim)
	# The spade grip: a post raked like a pistol grip, closed top and bottom
	# into a D by two arms off the back of the housing, a lit trigger on it.
	var post := _power_box(holder, Vector3(0.042, 0.14, 0.05), Vector3(0, 0.05, 0.34), body)
	post.rotation.x = -0.25
	_power_box(holder, Vector3(0.036, 0.03, 0.16), Vector3(0, 0.125, 0.27), body)
	_power_box(holder, Vector3(0.036, 0.024, 0.14), Vector3(0, -0.025, 0.27), trim)
	_power_box(holder, Vector3(0.016, 0.022, 0.014), Vector3(0, 0.085, 0.31), lit)
	# The carry handle across the top, over the front of the housing.
	for side: float in [-1.0, 1.0]:
		_power_box(holder, Vector3(0.022, 0.1, 0.032), Vector3(0.068 * side, 0.14, 0.18), body)
	var bar := _power_cyl(holder, 0.015, 0.16, Vector3(0, 0.19, 0.18), trim)
	bar.rotation = Vector3(0, 0, PI / 2.0)
	var wrap := _power_cyl(holder, 0.019, 0.1, Vector3(0, 0.19, 0.18), shell)
	wrap.rotation = Vector3(0, 0, PI / 2.0)
	# The drum on the right and the chute it feeds the housing through.
	var drum := _power_cyl(holder, 0.1, 0.09, Vector3(0.155, -0.07, 0.07), body)
	drum.rotation = Vector3(0, 0, PI / 2.0)
	for x: float in [0.105, 0.205]:
		var rim := _power_cyl(holder, 0.104, 0.012, Vector3(x, -0.07, 0.07), trim)
		rim.rotation = Vector3(0, 0, PI / 2.0)
	var cover := _power_cyl(holder, 0.08, 0.006, Vector3(0.21, -0.07, 0.07), shell)
	cover.rotation = Vector3(0, 0, PI / 2.0)
	var window := _power_cyl(holder, 0.035, 0.006, Vector3(0.215, -0.07, 0.07), lit)
	window.rotation = Vector3(0, 0, PI / 2.0)
	_power_box(holder, Vector3(0.05, 0.06, 0.12), Vector3(0.095, 0.0, -0.01), trim)
	# The barrels: six round a lit spindle, clamped by collars, each with a
	# lit bore. One collar carries a lit notch, so the spin reads up close.
	var spin := Node3D.new()
	spin.name = "Barrels"
	holder.add_child(spin)
	for i in 6:
		var a := TAU * i / 6.0
		var at := Vector3(cos(a) * 0.058, sin(a) * 0.058, 0.0)
		_power_cyl(spin, 0.016, 0.62, at + Vector3(0, 0, -0.46), barrel)
		_power_cyl(spin, 0.009, 0.01, at + Vector3(0, 0, -0.772), lit)
	_power_cyl(spin, 0.02, 0.62, Vector3(0, 0, -0.46), lit)
	for z: float in [-0.3, -0.56]:
		_power_cyl(spin, 0.084, 0.03, Vector3(0, 0, z), body)
	_power_cyl(spin, 0.082, 0.026, Vector3(0, 0, -0.74), shell)
	_power_box(spin, Vector3(0.024, 0.012, 0.034), Vector3(0, 0.086, -0.3), lit)
	_power_box(spin, Vector3(0.024, 0.012, 0.03), Vector3(0, 0.084, -0.74), lit)
	# Where the hands go and where shots leave. The gun hand closes on the
	# top of the spade grip; the off hand comes down over the carry handle,
	# palm on the bar and fingers curled over its front (`WeaponArm`
	# reads "fingers" and "palm", in the gun's space, from the marker).
	var hold := Marker3D.new()
	hold.name = "Grip"
	hold.position = Vector3(0, 0.08, 0.335)
	hold.set_meta("up", Vector3(0.0, cos(0.25), -sin(0.25)))
	holder.add_child(hold)
	var trigger := Marker3D.new()
	trigger.name = "Trigger"
	trigger.position = Vector3(0, 0.08, 0.305)
	holder.add_child(trigger)
	var fore := Marker3D.new()
	fore.name = "ForeGrip"
	# On the bar's near (left) end, the side the off hand reaches from.
	fore.position = Vector3(-0.04, 0.19, 0.18)
	fore.set_meta("fingers", Vector3(0.3, -0.35, -1.0))
	fore.set_meta("palm", Vector3(0.0, -1.0, 0.0))
	holder.add_child(fore)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0, -0.78)
	holder.add_child(muzzle)
	merge_pieces(holder)
	merge_pieces(spin)
	# Built a size too small for how much it weighs: a big gun, so it reads
	# beside the body from the third-person camera behind it.
	holder.scale = Vector3.ONE * minigun_scale


## A power weapon's hand grip, a box hanging under it, and the "Grip" and
## "Trigger" markers where the gun hand closes on it (see `_measure_hold`),
## and the "ForeGrip" marker at `fore`, where the off hand holds it.
func _power_grip(holder: Node3D, size: Vector3, at: Vector3, mat: Material, fore: Vector3) -> void:
	_power_box(holder, size, at, mat)
	var support := Marker3D.new()
	support.name = "ForeGrip"
	support.position = fore
	holder.add_child(support)
	var hold := Marker3D.new()
	hold.name = "Grip"
	hold.position = at + Vector3(0.0, size.y * 0.5 - 0.035, 0.0)
	hold.set_meta("up", Vector3.UP)
	holder.add_child(hold)
	var trigger := Marker3D.new()
	trigger.name = "Trigger"
	trigger.position = hold.position + Vector3(0.0, 0.0, -size.z * 0.5 - 0.015)
	holder.add_child(trigger)


func _power_mat(color: Color, metal: float, rough: float, glow := Color.BLACK,
		glow_energy := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = rough
	if glow_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = glow
		mat.emission_energy_multiplier = glow_energy
		# The coils stay readable through a storm. The dark body still fogs.
		mat.disable_fog = true
	return mat


func _power_box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


## A cylinder lying along -Z (the barrel direction).
func _power_cyl(parent: Node3D, radius: float, length: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 12
	mesh.material = mat
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.rotation = Vector3(PI / 2.0, 0, 0)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


## The model for a held weapon, or null to keep the greybox one.
func weapon_model(weapon: Weapon) -> Node3D:
	# The bare hands are the body's own: nothing is held (`Actor.fists`).
	if weapon.item_id != "" and ItemDB.has_tag(weapon.item_id, "unarmed"):
		return null
	if weapon is MeleeWeapon:
		return _melee_model(weapon)
	if not weapon is Gun:
		return null
	if weapon.item_id != "" and ItemDB.has_tag(weapon.item_id, "power"):
		var own := _own_power_model(weapon as Gun)
		return own if own != null else _power_model(weapon as Gun)
	var entry_used := _gun_entry(weapon.item_id)
	var file: String = entry_used[1]
	var length: float = entry_used[2] if entry_used.size() > 2 else GUN_LENGTH
	var path := WEAPONS + file
	var hero := false
	# Our own guns (`tools/blender/build_guns.py`) come with their own
	# materials and markers, like a hero gun.
	if file.begins_with(OWN_GUN_PREFIX) and ResourceLoader.exists(OWN_GUNS + file):
		path = OWN_GUNS + file
		hero = true
	var model := _instance(path)
	if model == null:
		return null
	var holder := Node3D.new()
	holder.name = "Model"
	# A hero gun held by its real grip sits further forward of the hand
	# than a pack gun, so its low carry lifts it back into the view
	# (`ActionPose.carry_point`).
	if hero and GUN_MOUNTS.get(file, {}).has("carry"):
		holder.set_meta("carry_lift", GUN_MOUNTS[file]["carry"])
	elif hero and file.begins_with(OWN_GUN_PREFIX):
		holder.set_meta("carry_lift", OWN_CARRY_SIDEARM if weapon is Gun and (weapon as Gun).is_sidearm else OWN_CARRY)
	holder.add_child(model)
	if length <= 0.0:
		var built := model_bounds(model).size
		length = maxf(built.x, maxf(built.y, built.z))
	_fit(model, path, length, false)
	for entry: Array in ([] if hero else GUN_GLOW):
		if weapon.item_id != "" and ItemDB.has_tag(weapon.item_id, entry[0]):
			var scrap := ItemDB.has_tag(weapon.item_id, "starter") and not ItemDB.has_tag(weapon.item_id, "sidearm")
			_dress_gun(model, entry[1], scrap)
			_energize(model, holder, entry[1])
			_gun_kit(holder, model, weapon.item_id, entry[1], scrap)
			break
	if not hero:
		_weather_model(model, 0.8 if weapon.item_id == "" else 0.5, 0.75, GUN_FINISHES)
	elif GUN_MOUNTS.get(file, {}).has("bore"):
		_clear_sight(model, GUN_MOUNTS[file]["bore"])
	if path.begins_with(OWN_GUNS):
		_paint_gun(model, path)
	# The packs point guns along +X. Hands hold them pointing along -Z.
	holder.rotation.y = PI / 2.0
	holder.position = Vector3(0, -0.1, -0.08)
	holder.set_meta("gun_file", file)
	holder.set_meta("gun_length", length)
	return holder


## The `GUN_MODELS` line for gun `id`: its tag, file and length.
func _gun_entry(id: String) -> Array:
	for entry: Array in GUN_MODELS:
		if id != "" and ItemDB.has_tag(id, entry[0]):
			return entry
	return ["", DEFAULT_GUN]


## The big files `weapon_model` loads for weapon `id`, for a view that has
## them loaded on a thread first (`ItemPictures`): a gun's cost most of a
## second in the frame that asks for its model.
func weapon_files(id: String) -> Array[String]:
	var out: Array[String] = []
	if ItemDB.has_tag(id, "unarmed"):
		return out
	if ItemDB.has_tag(id, "melee"):
		var blade := MeleeWeapon.new()
		blade.item_id = id
		var pick := _melee_pick(blade)
		blade.free()
		if pick[1] != "":
			out.append_array([melee_path(pick[1]), melee_path(pick[1]).get_basename() + "_Wear.png"])
	elif ItemDB.has_tag(id, "firearm") and not ItemDB.has_tag(id, "power"):
		var file: String = _gun_entry(id)[1]
		var own := OWN_GUNS + file
		if file.begins_with(OWN_GUN_PREFIX) and ResourceLoader.exists(own):
			out.append_array([own, own.get_basename() + "_Wear.png"])
		else:
			out.append(WEAPONS + file)
	return out.filter(func(path: String) -> bool: return ResourceLoader.exists(path))


## The files gear `id` is held or worn as, a weapon's or a helmet's, each
## with whether its meshes are read back (as in `WorldDef.art_files`).
func gear_files(id: String) -> Dictionary:
	var out := {}
	for path in weapon_files(id):
		out[path] = path.ends_with(".glb")
	if ItemDB.has_tag(id, "helmet"):
		out[ActorSkin.HelmetModel.MODELS[ActorSkin.helmet_design(id, str(ItemDB.item_stats(id).get("mode", "")))]] = true
	return out


## How worn each of our own guns is (`gun_surface.gdshader` "wear", 0 as
## issued to 1 a wreck) and how dirty, by its file; anything else has
## `GUN_WEAR_USUAL`.
const GUN_WEAR := {
	"Verge_Scrap.glb": [0.85, 1.0],
}
const GUN_WEAR_USUAL := [0.35, 0.3]
const GUN_DETAIL := "res://assets/textures/gear/gun_detail.png"
## One worn surface a model file, shared by every body holding it.
var _gun_surfaces := {}


## The surface of one of our own guns or attachments, from its file: its
## baked wear and markings (`<file>_Wear.png`, `tools/blender/gunskin.py`)
## over the grain they all share. Null for a model with none baked.
func gun_surface(path: String) -> ShaderMaterial:
	if _gun_surfaces.has(path):
		return _gun_surfaces[path]
	var map := path.get_basename() + "_Wear.png"
	if not enabled or not ResourceLoader.exists(map):
		return null
	_add_storm_globals()
	var mat := ShaderMaterial.new()
	mat.resource_name = "Paint"
	mat.shader = GUN_SHADER
	mat.set_shader_parameter("wear_map", load(map))
	mat.set_shader_parameter("detail_map", load(GUN_DETAIL))
	var amount: Array = GUN_WEAR.get(path.get_file(), GUN_WEAR_USUAL)
	mat.set_shader_parameter("wear", amount[0])
	mat.set_shader_parameter("grime", amount[1])
	_gun_surfaces[path] = mat
	return mat


## Puts a gun's own surface on its "Paint" parts. Set in the meshes, which
## every copy of the model shares, so it is done once a file and a piece
## still merges and bakes like any other (`merge_pieces`, `bake_worn`).
func _paint_gun(model: Node3D, path: String) -> void:
	var mat := gun_surface(path)
	if mat == null:
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		for i in (mesh.get_surface_count() if mesh != null else 0):
			var was := mesh.surface_get_material(i)
			if was != mat and was != null and was.resource_name == "Paint":
				mesh.surface_set_material(i, mat)


## A hero gun with a sight of its own to look through (`GUN_MOUNTS`
## "bore": its axis from and to, and radius, in the model file's own
## space): the parts inside the bore are taken out (the sight's inner
## workings, which blocked the view) and its glass made clear. Each mesh is
## cut once and shared.
func _clear_sight(model: Node3D, bore: Array) -> void:
	var from: Vector3 = bore[0]
	var to: Vector3 = bore[1]
	var radius: float = bore[2]
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		var mesh := mesh_node.mesh as ArrayMesh
		if mesh == null:
			continue
		if not _bored.has(mesh):
			_bored[mesh] = _cut_bore(mesh, from, to, radius)
		mesh_node.mesh = _bored[mesh]


func _cut_bore(mesh: ArrayMesh, from: Vector3, to: Vector3, radius: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	var cut := []
	for i in mesh.get_surface_count():
		var arrays := MeshArrays.copy_of(mesh, i)
		cut.append(arrays)
		var mat := mesh.surface_get_material(i)
		var glass := mat != null and mat.resource_name.to_lower().contains("glass")
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if not glass and not index.is_empty():
			var kept := PackedInt32Array()
			for t in range(0, index.size(), 3):
				var mid := (verts[index[t]] + verts[index[t + 1]] + verts[index[t + 2]]) / 3.0
				var on := Geometry3D.get_closest_point_to_segment(mid, from, to)
				var inside := on.distance_to(mid) < radius and on != from and on != to
				if not inside:
					kept.append_array([index[t], index[t + 1], index[t + 2]])
			arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if glass and mat is StandardMaterial3D:
			var clear := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			clear.albedo_color.a = 0.06
			clear.metallic = 0.0
			clear.roughness = 0.05
			mat = clear
		out.surface_set_material(i, mat)
		out.surface_set_name(i, mesh.surface_get_name(i))
	for i in cut.size():
		MeshArrays.keep(out, i, cut[i])
	return out


## A lit aiming dot inside a hero gun's own sight (`GUN_MOUNTS` "sight",
## its fourth entry: how far ahead of the eye point, a share of the gun's
## length), shown while no optic is fitted.
func _sight_dot(visual: Node3D, shown: bool, at: Vector3) -> void:
	var old := visual.get_node_or_null("SightDot")
	if old != null:
		old.free()
	if not shown:
		return
	var dot := Weapon.make_part(Vector3(0.0016, 0.0016, 0.0008), at, Color(1.0, 0.25, 0.15), true)
	dot.name = "SightDot"
	dot.visibility_range_end = iron_sight_reach
	visual.add_child(dot)


## What a gun model's mounts are kept by (`_gun_mounts`): one model is used at
## more than one size (two pistols), so it is measured once per size.
static func _mounts_key(model: Node3D) -> String:
	return "%s@%.3f" % [model.get_meta("gun_file"), float(model.get_meta("gun_length", GUN_LENGTH))]


## Moves a gun's attachments (the "Attachments" child of `visual`, see
## `Gun.build_attachment`) from the greybox mounts onto its real model (the
## "Model" child that `weapon_model` built). Safe to call more than once.
func mount_attachments(visual: Node3D) -> void:
	var fitted := visual.get_node_or_null("Attachments") as Node3D
	var model := visual.get_node_or_null("Model") as Node3D
	if model == null or not model.has_meta("gun_file"):
		return
	var file: String = model.get_meta("gun_file")
	var key := _mounts_key(model)
	if not _gun_mounts.has(key):
		_gun_mounts[key] = _measure_mounts(model, GUN_MOUNTS.get(file, GUN_MOUNTS[DEFAULT_GUN]))
	var mounts: Dictionary = _gun_mounts[key]
	if fitted != null:
		for part in fitted.get_children():
			if part is Node3D and mounts.has(part.name):
				(part as Node3D).position = mounts[part.name]
				if part.name == "magazine" and mounts.has("magazine_up"):
					(part as Node3D).basis = Basis(Quaternion(Vector3.UP, mounts["magazine_up"]))
				part.set_meta("mounted", true)
	if mounts.get("marked", false):
		_fold_own_parts(model, fitted)
	if fitted != null:
		for part in fitted.get_children():
			if part is Node3D and part.name == "magazine" and mounts.get("no_magazine", false):
				(part as Node3D).visible = false
			elif part is Node3D and not (part.name == "optic" and mounts.has("scope")):
				dress_attachment(part as Node3D)
	if mounts.has("scope"):
		_builtin_scope(visual, fitted, mounts)
	_place_muzzle(visual, fitted, mounts)
	if fitted == null:
		return
	# An optic raised to see over the front sight stands on a riser.
	var optic := fitted.get_node_or_null("optic") as Node3D
	if optic and mounts.has("rail") and not mounts.has("scope") and not optic.has_node("Riser"):
		var rise: float = optic.position.y - float(mounts["rail"])
		if rise > 0.003:
			var riser := Weapon.make_part(Vector3(0.026, rise, 0.07), Vector3(0, -rise * 0.5, 0), Color(0.1, 0.11, 0.13))
			riser.name = "Riser"
			optic.add_child(riser)
	# Each attachment's plain parts as one mesh per look: an optic is some
	# thirty boxes, a draw each in every pass for every gun in the world.
	# Named parts (its "Lens") and markers are left as they are.
	for part in fitted.get_children():
		if part is Node3D:
			merge_pieces(part as Node3D, true, true)


## Our own attachment models (`tools/blender/guns/attachments.py`), one for
## each attachment `model` stat: `Verge_Att_<model>.glb`. Built like our
## guns (along Blender +X, origin where it mounts) and in the same kit.
const OWN_ATTACHMENTS := "res://assets/weapons/verge/attachments/"


## Swaps an attachment's greybox (`Gun.build_attachment`) for its own model,
## when it has one. Its "Sight" eye point moves to the model's "Sight"
## marker, and a scope's "Lens" glass (`PlayerController._update_scope`) to
## its "Eyepiece", sized to the eyepiece's glass. The model's parts are
## hung straight under the attachment, unnamed, so `merge_pieces` folds
## them into one mesh per material like the greybox's boxes. Safe to call
## more than once; does nothing headless or for an attachment with no model.
func dress_attachment(part: Node3D) -> void:
	if not enabled or part == null or part.has_meta("dressed"):
		return
	var id := str(part.get_meta("attachment", ""))
	var path := OWN_ATTACHMENTS + "Verge_Att_%s.glb" % str(ItemDB.item_stats(id).get("model", ""))
	if id == "" or not ResourceLoader.exists(path):
		return
	var scene := load(path) as PackedScene
	if scene == null:
		return
	part.set_meta("dressed", true)
	part.set_meta("file", scene)  # See `_instance`.
	var model := scene.instantiate() as Node3D
	_paint_gun(model, path)
	var lens := part.get_node_or_null("Lens") as MeshInstance3D
	var sight := part.get_node_or_null("Sight") as Node3D
	for child in part.get_children():
		if child != lens and child != sight:
			part.remove_child(child)
			child.queue_free()
	# Built along Blender +X, which comes in as +X: a quarter turn points it
	# along -Z like the gun.
	var turn := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)
	for node in model.find_children("*", "Node3D", true, false):
		var xform := turn * _under(node as Node3D, model)
		if node is MeshInstance3D:
			var source := node as MeshInstance3D
			if str(source.name) == "Eyeglass" and lens != null:
				var aabb := source.get_aabb()
				var glass := minf(aabb.size.y, aabb.size.z) * 0.97
				(lens.mesh as QuadMesh).size = Vector2(glass, glass)
			var piece := MeshInstance3D.new()
			piece.mesh = source.mesh
			piece.transform = xform
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.add_child(piece)
		elif str(node.name) == "Sight" and sight != null:
			sight.position = xform.origin
		elif str(node.name) == "Eyepiece" and lens != null:
			lens.position = xform.origin
	model.free()


## `node`'s transform in `top`'s space.
static func _under(node: Node3D, top: Node3D) -> Transform3D:
	var xform := node.transform
	var up := node.get_parent()
	while up != null and up != top:
		if up is Node3D:
			xform = (up as Node3D).transform * xform
		up = up.get_parent()
	return xform


## A gun whose model has an optic of its own (`GUN_MOUNTS` "scope": the
## Carbine's sight, the DMR's scope) is never fitted with a second one on
## top. A fitted optic keeps its node, so it is still fitted (its stats,
## its slot, its item), but its model is taken off: it works through the
## gun's own scope. Its "Sight" eye point goes the scope's relief behind
## that eyepiece, on its axis. Where a picture is wanted (a fitted lens scope,
## or a closed scope with nothing to see through) the eyepiece gets a
## "Lens" glass, which `PlayerController._update_scope` draws the view on.
## Safe to call more than once.
func _builtin_scope(visual: Node3D, fitted: Node3D, mounts: Dictionary) -> void:
	var eyepiece: Vector3 = mounts["scope"]
	var optic := fitted.get_node_or_null("optic") as Node3D if fitted != null else null
	var lens_scope := false
	if optic != null:
		var id := str(optic.get_meta("attachment", ""))
		lens_scope = bool(ItemDB.item_stats(id).get("lens", false))
		for child in optic.get_children():
			child.free()
		var sight := Marker3D.new()
		sight.name = "Sight"
		optic.add_child(sight)
		var relief := float(mounts["scope_relief"]) if lens_scope else float(mounts["reflex_relief"])
		sight.position = eyepiece + Vector3(0.0, 0.0, relief) - optic.position
	# Nothing fitted on a closed scope: still looked through, from the same
	# eye point as with an optic.
	var bare := visual.get_node_or_null("ScopeSight")
	if bare != null:
		bare.free()
	if optic == null and bool(mounts["scope_closed"]):
		_marker(visual, "ScopeSight").position = eyepiece + Vector3(0.0, 0.0, float(mounts["reflex_relief"]))
	var old := visual.get_node_or_null("Lens")
	if old != null:
		old.free()
	if not (lens_scope or bool(mounts["scope_closed"])):
		return
	# Just behind the eyepiece's rim, nearer the eye than any of the scope,
	# and inside it, so no edge of the scope crosses the picture.
	var size := float(mounts["scope_radius"]) * 2.0 * 0.97
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.25, 0.4, 0.45, 0.35)
	glass.metallic_specular = 1.0
	glass.roughness = 0.05
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = glass
	var lens := MeshInstance3D.new()
	lens.name = "Lens"
	lens.mesh = mesh
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.position = eyepiece + Vector3(0.0, 0.0, 0.002)
	visual.add_child(lens)


## Puts a "Muzzle" marker on the gun's visual where shots leave it: the front
## of the barrel, or of a fitted muzzle device. Muzzle flashes and tracers
## start there in both views (`Gun.muzzle_point`). A "ForeGrip" marker shows
## where the off hand holds it, and an "IronSight" marker where the eye looks
## along it.
func _place_muzzle(visual: Node3D, fitted: Node3D, mounts: Dictionary) -> void:
	if not mounts.has("muzzle"):
		return
	var at: Vector3 = mounts["muzzle"]
	var device := fitted.get_node_or_null("muzzle") as Node3D if fitted != null else null
	if device != null:
		var box := model_bounds(device)
		if box.size != Vector3.ZERO:
			at = fitted.transform * Vector3(box.get_center().x, box.get_center().y, box.position.z)
	_marker(visual, "Muzzle").position = at
	# The rear of the plain sights, where an eye looks along the gun when
	# aiming without an optic (`ActionPose.sight_local`): just over whatever
	# stands highest along the top, a little behind the optic's spot.
	if mounts.has("sight"):
		# A hero gun (`GUN_MOUNTS` "sight"): the eye goes where its own
		# sights line up, or just over its housing or scope with plain iron
		# sights added along its top ("irons").
		_marker(visual, "IronSight").position = mounts["sight"]
		var optic := fitted.get_node_or_null("optic") as Node3D if fitted != null else null
		_iron_sights(visual, optic == null and mounts.get("irons", false), mounts["sight"], at, float(mounts.get("stand", 0.0)))
		# A gun's own sight keeps its dot under a fitted sight that has no
		# lens picture (a reflex works through it); a scope's reticle is drawn on its lens.
		var dotted := optic == null or (mounts.has("scope") and not visual.has_node("Lens"))
		_sight_dot(visual, dotted and mounts.has("dot"), mounts["sight"] + Vector3(0.0, 0.0, -float(mounts.get("dot", 0.0))))
	elif mounts.has("optic"):
		_marker(visual, "IronSight").position = (mounts["optic"] as Vector3) + Vector3(0.0, 0.012, 0.06)
		var optic := fitted.get_node_or_null("optic") as Node3D if fitted != null else null
		_iron_sights(visual, optic == null, _marker(visual, "IronSight").position, at)
	# Where the off hand holds the fore end, first person (the fore grip
	# mount, or a fitted grip).
	if mounts.has("grip"):
		var grip := fitted.get_node_or_null("grip") as Node3D if fitted != null else null
		_marker(visual, "ForeGrip").position = grip.position if grip != null else mounts.get("fore", mounts["grip"])
	# Where the gun hand closes on the pistol grip and which way the grip
	# runs, and the trigger, found from the model (`_measure_hold`).
	if mounts.has("hold"):
		var hold := _marker(visual, "Grip")
		hold.position = mounts["hold"]
		hold.set_meta("up", mounts["hold_up"])
		_marker(visual, "Trigger").position = mounts["trigger"]


## Plain sights on a long gun with no optic (playtest pass: aimed without
## one there was nothing to line up, only the top of the gun): a rear notch
## at the "IronSight" marker and a front post near the muzzle standing up to
## the same line, with a glowing dot on its tip, so aiming lays the dot in
## the notch on what you look at, in both views. An optic folds them away
## (real flip-up sights do the same).
## How far under the sight line the rear sight's base ends (`_iron_sights`).
const IRON_BASE_DROP := 0.02


func _iron_sights(visual: Node3D, shown: bool, rear: Vector3, muzzle: Vector3, stand := 0.0) -> void:
	var old := visual.get_node_or_null("IronSights")
	if old != null:
		old.free()
	if not shown:
		return
	var sights := Node3D.new()
	sights.name = "IronSights"
	visual.add_child(sights)
	var dark := Color(0.08, 0.09, 0.1)
	var parts: Array[MeshInstance3D] = []
	# The rear: two ears either side of the sight line over a base.
	for side in [-1.0, 1.0]:
		parts.append(Weapon.make_part(Vector3(0.006, 0.02, 0.01), rear + Vector3(side * 0.0095, -0.004, 0.0), dark))
	parts.append(Weapon.make_part(Vector3(0.026, 0.008, 0.012), rear + Vector3(0.0, -0.016, 0.0), dark))
	# Raised over a tall gun (a hero gun's sight housing), on a riser down
	# to it, never floating.
	if stand > 0.001:
		parts.append(Weapon.make_part(Vector3(0.016, stand, 0.02), rear + Vector3(0.0, -IRON_BASE_DROP - stand * 0.5, 0.0), dark))
	# The front post, a little behind the muzzle, from the barrel up to the
	# line, with its dot just under the top.
	var front_z := lerpf(muzzle.z, rear.z, 0.08)
	var low := minf(muzzle.y, rear.y - 0.03)
	var height := rear.y - low
	parts.append(Weapon.make_part(Vector3(0.004, height, 0.008), Vector3(0.0, low + height * 0.5, front_z), dark))
	# The dark parts share one material, so they draw as one mesh.
	var shared: Material = (parts[0].mesh as PrimitiveMesh).material
	for part in parts:
		(part.mesh as PrimitiveMesh).material = shared
	parts.append(Weapon.make_part(Vector3(0.004, 0.004, 0.004), Vector3(0.0, rear.y - 0.003, front_z - 0.005), GUN_GLOW[GUN_GLOW.size() - 1][1], true))
	for part in parts:
		sights.add_child(part)
	merge_pieces(sights)
	# A few millimetres of metal: past `iron_sight_reach` they are not drawn.
	for node in sights.get_children():
		var shape := node as GeometryInstance3D
		if shape != null:
			shape.visibility_range_end = iron_sight_reach


func _marker(visual: Node3D, marker_name: String) -> Marker3D:
	var marker := visual.get_node_or_null(marker_name) as Marker3D
	if marker == null:
		marker = Marker3D.new()
		marker.name = marker_name
		visual.add_child(marker)
	return marker


## Finds the attachment mounts on a gun model, in the space of its parent.
func _measure_mounts(model: Node3D, along: Dictionary) -> Dictionary:
	return _mounts_of(_read_gun(model), along)


## The named markers on one of our own guns (`_read_markers`).
const GUN_MARKERS: Array[String] = ["Grip", "Trigger", "Optic", "Muzzle", "Underbarrel", "Mag", "MagWell", "ForeGrip", "Sight"]


## What a gun model is measured by (`_mounts_of`), read off it on the game's
## own thread: "meshes" ([each surface's arrays, where the mesh is]), "file"
## (its file's space) and "markers" (`GUN_MARKERS`), all in the space of its
## parent.
static func _read_gun(model: Node3D) -> Dictionary:
	var to_visual := func(node: Node3D) -> Transform3D:
		var xform := node.transform
		var up := node.get_parent()
		while up != null and up != model.get_parent():
			if up is Node3D:
				xform = (up as Node3D).transform * xform
			up = up.get_parent()
		return xform
	var meshes := []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null or mesh_node.get_parent().name == "Kit":
			continue
		meshes.append([MeshArrays.triangles(mesh_node.mesh), to_visual.call(mesh_node)])
	var markers := {}
	for title in GUN_MARKERS:
		var marker := model.find_child(title, true, false) as Node3D
		if marker != null:
			markers[title] = to_visual.call(marker)
	var file := model.get_child(0) as Node3D if model.get_child_count() > 0 else null
	return {"meshes": meshes, "markers": markers, "file": model.transform * file.transform if file != null else model.transform}


## `_measure_mounts` from what `_read_gun` read. Numbers only: any thread.
static func _mounts_of(read: Dictionary, along: Dictionary) -> Dictionary:
	var points := PackedVector3Array()
	for entry: Array in read["meshes"]:
		for arrays: Array in entry[0]:
			points.append_array((entry[1] as Transform3D) * MeshArrays.corners_of(arrays))
	if points.is_empty():
		return {}
	var low := points[0]
	var high := points[0]
	for p in points:
		low = low.min(p)
		high = high.max(p)
	var length := high.z - low.z
	var height := high.y - low.y
	var mid_x := (low.x + high.x) * 0.5
	# The optic sits on whatever is highest around its spot.
	var optic_z := high.z - float(along.get("optic", 0.5)) * length
	var top := -INF
	# Sights further forward (a front post) must not block the optic's view.
	var ahead := -INF
	# The muzzle device goes on the middle of whatever is at the very front.
	var front_low := INF
	var front_high := -INF
	for p in points:
		if absf(p.z - optic_z) < length * 0.08:
			top = maxf(top, p.y)
		elif p.z < optic_z:
			ahead = maxf(ahead, p.y)
		if p.z < low.z + length * 0.03:
			front_low = minf(front_low, p.y)
			front_high = maxf(front_high, p.y)
	var out := {
		"optic": Vector3(mid_x, maxf(top if top > -INF else high.y, ahead + 0.004), optic_z),
		"rail": top if top > -INF else high.y,
		"muzzle": Vector3(mid_x, (front_low + front_high) * 0.5 if front_high > -INF else low.y + height * 0.7, low.z),
	}
	if along.has("scope"):
		# Read through the model's own placing (`_fit`), the file's space
		# to the gun's visual.
		var to_visual: Transform3D = read["file"]
		var scope: Array = along["scope"]
		out["scope"] = to_visual * (scope[0] as Vector3)
		out["scope_radius"] = float(scope[1]) * to_visual.basis.get_scale().x
		out["scope_closed"] = bool(scope[2])
		out["scope_relief"] = float(scope[3])
		out["reflex_relief"] = float(scope[4])
	if along.has("sight"):
		var eye: Array = along["sight"]
		out["sight"] = Vector3(mid_x, low.y + float(eye[1]) * height, high.z - float(eye[0]) * length)
		if out.has("scope") and bool(out["scope_closed"]):
			# Looked through a closed scope: the eye lines up with its axis.
			out["sight"] = out["scope"]
		out["irons"] = eye.size() > 2 and bool(eye[2])
		if eye.size() > 3:
			out["dot"] = float(eye[3]) * length
		# Raised plain sights stand on the gun: how far the rear sight's
		# base is over whatever is highest under it.
		var under := -INF
		for p in points:
			if absf(p.z - (out["sight"] as Vector3).z) < length * 0.02:
				under = maxf(under, p.y)
		if under > -INF:
			out["stand"] = maxf((out["sight"] as Vector3).y - IRON_BASE_DROP - under, 0.0)
	for slot: String in ["grip", "magazine"]:
		var spot: Array = along.get(slot, [0.6, 0.4])
		out[slot] = Vector3(mid_x, low.y + float(spot[1]) * height, high.z - float(spot[0]) * length)
	_measure_hold(points, low, high, out)
	# A hero gun's outline can fool the guard search (a thumbhole stock, holes
	# in a muzzle brake), so it names its hold: [grip along, trigger along,
	# up, fore along, fore up, rake], fractions from the back and the bottom,
	# and how far the grip leans back (`_measure_hold`'s slope, metres of
	# length a metre of height, negative as it leans back).
	if along.has("hold"):
		var hold: Array = along["hold"]
		var at := func(a: float, u: float) -> Vector3:
			return Vector3(mid_x, low.y + u * height, high.z - a * length)
		out["hold"] = at.call(float(hold[0]), float(hold[2]))
		out["hold_up"] = Vector3(0.0, 1.0, float(hold[5])).normalized()
		out["trigger"] = at.call(float(hold[1]), float(hold[2]))
		out["fore"] = at.call(float(hold[3]), float(hold[4]))
	_read_markers(read["markers"], out)
	return out


## On one of our own guns, a fitted optic folds its iron sights away (parts
## named `Iron*`) and a fitted magazine takes the place of its own
## (`Magazine*`), unless the gun takes no box magazine (no "Mag" marker, the
## cell rifle): its own cell stays.
func _fold_own_parts(model: Node3D, fitted: Node3D) -> void:
	var optic := fitted != null and fitted.has_node("optic")
	var mag := fitted != null and fitted.has_node("magazine") and model.find_child("Mag", true, false) != null
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as Node3D
		if part.name.begins_with("Iron"):
			part.visible = not optic
		elif part.name.begins_with("Magazine"):
			part.visible = not mag


## A gun built in Blender for this game (`tools/blender/gunkit.py`) says
## where everything goes with named markers, so nothing is guessed from its
## outline: they override what was measured (in the gun's visual space).
## The fist closes on the "Grip" marker, the off hand's fist sits
## `FORE_CUP` under the "ForeGrip" palm, the eye looks along "Sight", and
## the attachments go on "Optic", "Muzzle", "Underbarrel" and "Mag".
static func _read_markers(markers: Dictionary, out: Dictionary) -> void:
	if not markers.has("Grip"):
		return
	var g: Transform3D = markers["Grip"]
	out["hold"] = g.origin
	out["hold_up"] = g.basis.y.normalized()
	out["marked"] = true
	for pair: Array in [["Trigger", "trigger"], ["Optic", "optic"], ["Muzzle", "muzzle"], ["Underbarrel", "grip"],
			["Mag", "magazine"]]:
		var at: Variant = markers.get(pair[0])
		if at != null:
			out[pair[1]] = (at as Transform3D).origin
	# A gun of ours with no "Mag" marker takes no box magazine (the pump
	# shotgun feeds from its tube): a fitted one still counts, unseen.
	if not markers.has("Mag"):
		out.erase("magazine")
		out["no_magazine"] = true
	# A magazine hangs the way the gun's own goes in, raked like it (a
	# grip magazine down the grip).
	var well: Variant = markers.get("MagWell")
	if well != null and out.has("magazine"):
		out["magazine_up"] = (well as Transform3D).basis.y.normalized()
	var fore: Variant = markers.get("ForeGrip")
	if fore != null:
		var f: Transform3D = fore
		out["fore"] = f.origin - f.basis.y.normalized() * FORE_CUP * f.basis.get_scale().y
	var optic: Variant = markers.get("Optic")
	if optic != null:
		out["rail"] = (optic as Transform3D).origin.y
	var sight: Variant = markers.get("Sight")
	if sight != null:
		out["sight"] = (sight as Transform3D).origin
		out["irons"] = false


## Where the hands go on a gun model, read off its side outline (the mesh
## seen from the side, in squares a 160th of its length): the trigger guard is the
## hole low in the outline, the pistol grip the solid just behind it running
## down, and the fore end the underside some way ahead of the guard. Adds to
## `out` (all in the gun's visual space) "hold" (the grip's middle, level
## with the trigger, where the fist closes), "hold_up" (up along the grip),
## "trigger", and "fore" (where the off hand cups the fore end). Adds none
## when the outline has no trigger guard.
## How far ahead of the trigger the off hand reaches along a long gun, and
## how far under the fore end's underside the middle of its fist is.
const FORE_REACH := 0.26
const FORE_CUP := 0.015


static func _measure_hold(points: PackedVector3Array, low: Vector3, high: Vector3, out: Dictionary) -> void:
	var size_cell := maxf((high.z - low.z) / 160.0, 0.0015)
	var nz := int((high.z - low.z) / size_cell) + 2
	var ny := int((high.y - low.y) / size_cell) + 2
	var cells := func(metres: float) -> int:
		return maxi(int(round(metres / size_cell)), 1)
	var solid := PackedByteArray()
	solid.resize(nz * ny)
	var cell := func(q: Vector3) -> Vector2:
		return Vector2((q.z - low.z) / size_cell, (q.y - low.y) / size_cell)
	for i in range(0, points.size() - 2, 3):
		var a: Vector2 = cell.call(points[i])
		var b: Vector2 = cell.call(points[i + 1])
		var c: Vector2 = cell.call(points[i + 2])
		var area := (b - a).cross(c - a)
		for corner: Vector2 in [a, b, c]:
			solid[clampi(int(corner.x), 0, nz - 1) * ny + clampi(int(corner.y), 0, ny - 1)] = 1
		if absf(area) < 0.0001:
			continue
		for z in range(maxi(int(minf(a.x, minf(b.x, c.x))), 0), mini(int(maxf(a.x, maxf(b.x, c.x))) + 1, nz)):
			for y in range(maxi(int(minf(a.y, minf(b.y, c.y))), 0), mini(int(maxf(a.y, maxf(b.y, c.y))) + 1, ny)):
				var q := Vector2(z + 0.5, y + 0.5)
				var u := (b - q).cross(c - q) / area
				var v := (c - q).cross(a - q) / area
				if u >= -0.02 and v >= -0.02 and 1.0 - u - v >= -0.02:
					solid[z * ny + y] = 1
	# Everything empty that the outside cannot reach is a hole.
	var mark := PackedInt32Array()
	mark.resize(nz * ny)
	var todo: Array[int] = []
	for z in nz:
		todo.append(z * ny)
		todo.append(z * ny + ny - 1)
	for y in ny:
		todo.append(y)
		todo.append((nz - 1) * ny + y)
	_flood(solid, mark, todo, nz, ny, -1)
	var holes: Array[Dictionary] = []
	for start in nz * ny:
		if solid[start] == 0 and mark[start] == 0:
			holes.append(_flood(solid, mark, [start], nz, ny, holes.size() + 1))
	# The guard: the front-most finger-sized hole low in the outline with a
	# grip behind it (on a bullpup the thumbhole behind the grip is a hole
	# too, and a bigger one).
	holes.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["front"] < q["front"])
	var mid_x: float = (out["muzzle"] as Vector3).x
	var to_space := func(z: float, yy: float) -> Vector3:
		return Vector3(mid_x, low.y + (yy + 0.5) * size_cell, low.z + (z + 0.5) * size_cell)
	var bore := int(((out["muzzle"] as Vector3).y - low.y) / size_cell)
	for guard in holes:
		var size: Vector2i = guard["size"]
		if size.x < cells.call(0.009) or size.y < cells.call(0.008) or size.x > cells.call(0.1) \
				or size.y > cells.call(0.07) or float(guard["top"]) > ny * 0.75:
			continue
		var grip := _trace_grip(solid, guard, nz, ny, cells)
		if grip.is_empty():
			continue
		var level: float = float(guard["top"] + guard["bottom"]) * 0.5
		# The fist closes behind the guard, never in it.
		var hold_z := maxf(grip["k"] * level + grip["m"], float(guard["back"]) + cells.call(0.012))
		out["hold"] = to_space.call(hold_z, level)
		out["hold_up"] = Vector3(0.0, 1.0, grip["k"]).normalized()
		out["trigger"] = to_space.call(float(guard["front"] + guard["back"]) * 0.5, level)
		# The fore end: the underside FORE_REACH ahead of the trigger, or
		# the front of the gun where it is shorter, the palm under the
		# barrel's own part of the outline (not a magazine hanging below).
		var fore_z := maxi(int(guard["front"]) - cells.call(FORE_REACH), cells.call(0.03))
		var under := clampi(bore, 0, ny - 1)
		# Down from the bore to the barrel or fore end's top, then to its
		# underside.
		while under > 0 and solid[fore_z * ny + under] == 0 and bore - under < cells.call(0.04):
			under -= 1
		if solid[fore_z * ny + under] == 1:
			while under > 0 and solid[fore_z * ny + under - 1] == 1 and bore - under < cells.call(0.08):
				under -= 1
			# The palm cups the underside, the fist's middle just under it.
			out["fore"] = to_space.call(fore_z, under - 0.5) + Vector3(0.0, -FORE_CUP, 0.0)
		return


## The pistol grip behind a trigger guard (a hole in the outline, see
## `_flood`), read row by row from the guard's top down: the line down its
## middle as z = k * y + m in cells, or empty where nothing runs down. Where
## the solid behind the guard runs on back (a stock's wrist, as on a pump
## gun), the hand closes just behind the guard and the grip leans back
## along the wrist's underside.
static func _trace_grip(solid: PackedByteArray, guard: Dictionary, nz: int, ny: int, cells: Callable) -> Dictionary:
	var mids := PackedVector2Array()
	var unders := PackedVector2Array()
	var widest: int = cells.call(0.055)
	var from: int = int(guard["back"]) - cells.call(0.01)
	var last_back := -1
	var long := false
	for y in range(int(guard["top"]), maxi(int(guard["top"]) - cells.call(0.13), -1), -1):
		var z := from
		while z < nz - 1 and z <= from + cells.call(0.05) and solid[z * ny + y] == 0:
			z += 1
		if solid[z * ny + y] == 0:
			break
		var front := z
		while z < nz and solid[z * ny + y] == 1:
			z += 1
		if z - front > widest:
			long = true
			if y <= int(guard["bottom"]):
				unders.append(Vector2(front, y))
			from = front - cells.call(0.01)
			continue
		# Where the back edge jumps the grip has ended (or run into a stock).
		if last_back >= 0 and absi(z - last_back) > cells.call(0.02):
			break
		mids.append(Vector2((front + z) * 0.5, y))
		from = front - cells.call(0.01)
		last_back = z
	if long and mids.size() < 4 or mids.size() < 2:
		# A stock's wrist: the hand behind the guard, the grip leaning back
		# as the front of the solid behind the guard does below it.
		var k := -1.0
		if unders.size() >= 2:
			k = minf((unders[unders.size() - 1].x - unders[0].x) / minf(unders[unders.size() - 1].y - unders[0].y, -1.0), -0.3)
		var back: float = float(guard["back"]) + cells.call(0.022)
		return {"k": k, "m": back - k * float(guard["top"] + guard["bottom"]) * 0.5}
	# A line through the middles, by least squares.
	var sy := 0.0
	var sz := 0.0
	var syy := 0.0
	var syz := 0.0
	for r in mids:
		sy += r.y
		sz += r.x
		syy += r.y * r.y
		syz += r.y * r.x
	var count := float(mids.size())
	var k := (count * syz - sy * sz) / maxf(count * syy - sy * sy, 0.0001)
	# Grips rake back, from upright to about 40 degrees.
	k = clampf(k, -0.85, 0.0)
	return {"k": k, "m": (sz - k * sy) / count}


## Fills the connected empty cells from `todo` with `id` and returns the
## region's extent in cells.
static func _flood(solid: PackedByteArray, mark: PackedInt32Array, todo: Array, nz: int, ny: int, id: int) -> Dictionary:
	var region := {"front": nz, "back": -1, "top": -1, "bottom": ny, "cells": 0}
	while not todo.is_empty():
		var at: int = todo.pop_back()
		if solid[at] == 1 or mark[at] != 0:
			continue
		mark[at] = id
		var z := at / ny
		var y := at % ny
		region["cells"] += 1
		region["front"] = mini(region["front"], z)
		region["back"] = maxi(region["back"], z)
		region["bottom"] = mini(region["bottom"], y)
		region["top"] = maxi(region["top"], y)
		if z > 0: todo.append(at - ny)
		if z < nz - 1: todo.append(at + ny)
		if y > 0: todo.append(at - 1)
		if y < ny - 1: todo.append(at + 1)
	region["size"] = Vector2i(region["back"] - region["front"] + 1, region["top"] - region["bottom"] + 1)
	return region


## The glowing emitter ring in `glow` on a gun's muzzle. `holder` is the
## model's parent; guns point along +X in it.
func _energize(model: Node3D, holder: Node3D, glow: Color) -> void:
	var box := model_bounds(model)
	var ring := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	var radius := box.size.y * 0.07
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = box.size.x * 0.035
	tube.material = _gun_lit(glow, 1.6)
	ring.mesh = tube
	ring.name = "Emitter"
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.rotation.z = PI / 2.0
	ring.position = Vector3(box.end.x, box.position.y + box.size.y * 0.78, box.get_center().z)
	holder.add_child(ring)


## The house finish every gun shares (the weapon pass, to sit with the
## sci-fi armor, helmets and vehicles): a graphite frame, light ceramic
## shells over it, and the gun's role colour only in lit accent panels and
## trim, never a whole surface aglow. The scrap rifle's shells are worn tan
## and its light runs dim.
const GUN_FRAME := Color(0.1, 0.11, 0.125)
const GUN_SHELL := Color(0.92, 0.93, 0.9)
const SCRAP_SHELL := Color(0.47, 0.41, 0.33)
var gun_accent_glow := 0.5
## How much bigger than built the Storm Cannon is drawn (`_minigun`).
var minigun_scale := 1.2
var _gun_finishes := {}
var _gun_slices := {}


func _dress_gun(model: Node3D, glow: Color, scrap: bool) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.get_active_material(i) as BaseMaterial3D
			if source == null:
				continue
			var key := "%d/%s/%s" % [source.get_instance_id(), glow.to_html(), scrap]
			if not _gun_finishes.has(key):
				_gun_finishes[key] = _gun_finish(source, glow, scrap)
			mesh_node.set_surface_override_material(i, _gun_finishes[key])


func _gun_finish(source: BaseMaterial3D, glow: Color, scrap: bool) -> BaseMaterial3D:
	var c := source.albedo_color
	var mat := source.duplicate() as BaseMaterial3D
	if c.r - c.b > 0.08 and c.r > 0.15:
		mat.albedo_color = glow.darkened(0.6 if scrap else 0.35)
		mat.emission_enabled = true
		mat.emission = glow
		mat.emission_energy_multiplier = gun_accent_glow * (0.3 if scrap else 1.0)
	elif c.get_luminance() > 0.4:
		mat.albedo_color = SCRAP_SHELL if scrap else GUN_SHELL
	else:
		mat.albedo_color = GUN_FRAME.lerp(c, 0.3)
	return mat


## A lit trim material in `glow`, kept readable through a storm.
func _gun_lit(glow: Color, energy: float) -> StandardMaterial3D:
	var key := "lit/%s/%.2f" % [glow.to_html(), energy]
	if not _gun_finishes.has(key):
		_gun_finishes[key] = _power_mat(glow.darkened(0.2), 0.0, 0.4, glow, energy)
	return _gun_finishes[key]


func _gun_plain(color: Color, metal: float, rough: float) -> StandardMaterial3D:
	var key := "plain/%s/%.2f/%.2f" % [color.to_html(), metal, rough]
	if not _gun_finishes.has(key):
		_gun_finishes[key] = _power_mat(color, metal, rough)
	return _gun_finishes[key]


## The gun's outline sliced along its length (in the holder's space, the gun
## lying along +X): for each of 40 slices the bottom, top, and the widest
## reach either side, read off its triangles. Kit parts stand on it.
func _gun_outline(model: Node3D, key: String) -> Array:
	if _gun_slices.has(key):
		return _gun_slices[key]
	var box := model_bounds(model)
	var n := 40
	var out := []
	for i in n:
		out.append(Vector4(INF, -INF, INF, -INF))
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var xform := mesh_node.transform
		var up := mesh_node.get_parent()
		while up != null and up != model.get_parent():
			if up is Node3D:
				xform = (up as Node3D).transform * xform
			up = up.get_parent()
		var faces := MeshArrays.corners(mesh_node.mesh)
		for f in range(0, faces.size(), 3):
			var a := xform * faces[f]
			var b := xform * faces[f + 1]
			var c := xform * faces[f + 2]
			var lo := mini(n - 1, maxi(0, int((minf(a.x, minf(b.x, c.x)) - box.position.x) / box.size.x * n)))
			var hi := mini(n - 1, maxi(0, int((maxf(a.x, maxf(b.x, c.x)) - box.position.x) / box.size.x * n)))
			for s in range(lo, hi + 1):
				var v: Vector4 = out[s]
				out[s] = Vector4(minf(v.x, minf(a.y, minf(b.y, c.y))), maxf(v.y, maxf(a.y, maxf(b.y, c.y))),
						minf(v.z, minf(a.z, minf(b.z, c.z))), maxf(v.w, maxf(a.z, maxf(b.z, c.z))))
	_gun_slices[key] = out
	return out


## What makes each gun its own on top of the finish: parts that hang under a
## "Kit" node, which measuring skips (`_measure_mounts`), so they never move
## a grip, a sight or the muzzle. Placed on the gun's outline
## (`_gun_outline`) by how far along it they go, 0 at the stock and 1 at the
## muzzle. View only.
func _gun_kit(holder: Node3D, model: Node3D, item_id: String, glow: Color, scrap: bool) -> void:
	var kit := Node3D.new()
	kit.name = "Kit"
	holder.add_child(kit)
	var box := model_bounds(model)
	var outline := _gun_outline(model, "%s@%.3f" % [model.scene_file_path, box.size.x])
	var length := box.size.x
	var x_at := func(along: float) -> float:
		return box.position.x + length * along
	var slice := func(along: float) -> Vector4:
		return outline[clampi(int(along * outline.size()), 0, outline.size() - 1)]
	var frame := _gun_plain(GUN_FRAME, 0.6, 0.4)
	var shell := _gun_plain(SCRAP_SHELL if scrap else GUN_SHELL, 0.1, 0.5)
	var lit := _gun_lit(glow, 0.3 if scrap else 1.5)
	var tags: Array = ItemDB.get_item(item_id).get("tags", [])
	var mid_z := box.get_center().z
	# The barrel's line, from the front slice.
	var front: Vector4 = slice.call(0.99)
	var bore := Vector3(box.end.x, (front.x + front.y) * 0.5, (front.z + front.w) * 0.5)
	var bore_r := maxf((front.y - front.x) * 0.5, 0.006)
	if scrap:
		# Scrap: tape wound round the fore end and a patch plate riveted on
		# the side, the same make-do as the scrap blade.
		var tape := _gun_plain(Color(0.16, 0.15, 0.13), 0.0, 0.9)
		for along: float in [0.66, 0.7]:
			var s: Vector4 = slice.call(along)
			_power_box(kit, Vector3(0.012, s.y - s.x + 0.004, s.w - s.z + 0.004),
					Vector3(x_at.call(along), (s.x + s.y) * 0.5, (s.z + s.w) * 0.5), tape)
		var s2: Vector4 = slice.call(0.45)
		var patch := _power_box(kit, Vector3(0.07, (s2.y - s2.x) * 0.35, 0.004),
				Vector3(x_at.call(0.45), s2.x + (s2.y - s2.x) * 0.62, s2.w + 0.002), _gun_plain(Color(0.5, 0.5, 0.52), 0.7, 0.6))
		patch.rotation.z = 0.12
		for dx: float in [-0.026, 0.026]:
			_power_box(kit, Vector3(0.007, 0.007, 0.004), patch.position + Vector3(dx, dx * 0.12, 0.003), frame)
		return
	if "shotgun" in tags:
		# Breacher: a wide choke round the bore with a lit ring inside, and a
		# side carrier of four lit shells.
		_kit_cyl(kit, bore_r * 1.5, 0.03, bore + Vector3(-0.02, 0, 0), frame)
		_kit_cyl(kit, bore_r * 1.18, 0.032, bore + Vector3(-0.02, 0, 0), lit)
		var s: Vector4 = slice.call(0.42)
		for i in 4:
			var shell_at := Vector3(x_at.call(0.36) + i * 0.028, s.x + (s.y - s.x) * 0.55, s.w + 0.009)
			var round_part := _kit_cyl(kit, 0.009, 0.05, shell_at, lit)
			round_part.rotation = Vector3(0, 0, 0)
		_power_box(kit, Vector3(0.13, 0.016, 0.006), Vector3(x_at.call(0.36) + 0.042, s.x + (s.y - s.x) * 0.55 - 0.03, s.w + 0.004), shell)
	elif "marksman" in tags:
		# Longshot: charge coils round the barrel ahead of the fore end.
		for i in 4:
			_kit_cyl(kit, bore_r + 0.006, 0.008, bore - Vector3(length * (0.07 + i * 0.03), 0, 0), lit)
	elif "smg" in tags:
		# Stinger: a vented shroud over the barrel, lit through its slots.
		_kit_cyl(kit, bore_r + 0.01, length * 0.1, bore - Vector3(length * 0.08, 0, 0), frame)
		for i in 3:
			_kit_cyl(kit, bore_r + 0.012, 0.006, bore - Vector3(length * (0.05 + i * 0.025), 0, 0), lit)
	elif "hand_cannon" in tags:
		# Warden: a heavy cell drum in the frame and a lit slot down the
		# barrel's top.
		var s: Vector4 = slice.call(0.5)
		var drum_at := Vector3(x_at.call(0.5), s.x + (s.y - s.x) * 0.7, mid_z)
		var drum := _kit_cyl(kit, (s.y - s.x) * 0.24, 0.05, drum_at, frame)
		drum.rotation = Vector3.ZERO
		drum.rotation.x = PI / 2.0
		for side in [-1.0, 1.0]:
			var face := _kit_cyl(kit, (s.y - s.x) * 0.15, 0.004, drum_at + Vector3(0, 0, side * 0.026), lit)
			face.rotation = Vector3(PI / 2.0, 0, 0)
		var t: Vector4 = slice.call(0.8)
		_power_box(kit, Vector3(length * 0.3, 0.004, 0.012), Vector3(x_at.call(0.78), t.y + 0.001, mid_z), lit)
	elif "machine_pistol" in tags:
		_kit_cyl(kit, bore_r + 0.006, 0.008, bore - Vector3(length * 0.06, 0, 0), lit)
	elif "rifle" in tags:
		# Carbine: a lit power cell set in a ceramic housing on each side.
		var s: Vector4 = slice.call(0.6)
		for side in [-1.0, 1.0]:
			var face := s.w if side > 0.0 else s.z
			var y := s.x + (s.y - s.x) * 0.55
			_power_box(kit, Vector3(length * 0.16, (s.y - s.x) * 0.26, 0.006), Vector3(x_at.call(0.6), y, face + side * 0.002), shell)
			_power_box(kit, Vector3(length * 0.12, 0.007, 0.008), Vector3(x_at.call(0.6), y, face + side * 0.003), lit)
	elif "sidearm" in tags:
		# Service pistol: a lit status strip on each side of the slide.
		var s: Vector4 = slice.call(0.7)
		for side in [-1.0, 1.0]:
			var face := s.w if side > 0.0 else s.z
			_power_box(kit, Vector3(length * 0.25, 0.004, 0.003), Vector3(x_at.call(0.7), s.y - (s.y - s.x) * 0.25, face + side * 0.001), lit)


## A cylinder lying along the gun (+X in the holder's space).
func _kit_cyl(parent: Node3D, radius: float, length: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var part := _power_cyl(parent, radius, length, at, mat)
	part.rotation = Vector3(0, 0, PI / 2.0)
	return part


## Melee models stand along +Y with the handle down, the way the greybox
## blade is built, so the weapon's own windup, swing and guard poses carry over.
func _melee_model(weapon: Weapon) -> Node3D:
	var pick := _melee_pick(weapon)
	if pick[1] == "":
		var spear := _spear_model(pick[2], pick[3], energy_color(weapon.item_id), energy_strength(weapon.item_id))
		var head := spear.get_node("Spear") as Node3D
		head.transform = Transform3D(strike_turn(pick[6]), Vector3.ZERO) * head.transform
		# Its grip is wrapped where the weapon hand goes, so it keeps that spot.
		_fit_hands(spear, "spear@%.2f" % pick[2], is_two_handed(weapon), pick[3])
		return spear
	var path := melee_path(pick[1])
	var model := _instance(path)
	if model == null:
		return null
	var holder := Node3D.new()
	holder.name = "Model"
	holder.add_child(model)
	_fit(model, path, pick[2], true)
	# Turned about its length so its striking face leads every swing.
	var turn := strike_turn(pick[6])
	model.transform = Transform3D(turn, Vector3.ZERO) * model.transform
	holder.position.y = -pick[3]
	var key := "%s@%.2f" % [pick[1], pick[2]]
	_fit_hands(holder, key, is_two_handed(weapon), haft_grip(pick))
	slim_handle(holder, key, path)
	# The weapon hand closes round this handle with a grip fitted to it
	# (`grip_clip`, `WeaponArm.use_grip`).
	holder.set_meta("grip_clip", grip_name(pick[1], pick[2]))
	if is_two_handed(weapon) and not holder.has_meta("off_grip"):
		# No handle read off the shape (the katana's runs into its blade with
		# no guard to mark it): the off hand closes by the pommel, which sits
		# `pick[3]` under the weapon hand.
		holder.set_meta("off_grip", -(pick[3] - HAND_WIDTH * 0.63))
	var scrap := ItemDB.has_tag(weapon.item_id, "starter")
	if scrap:
		_scrap_bits(holder, _handles.get(key, {}), turn)
	if ItemDB.has_tag(weapon.item_id, "hookblade"):
		_hook_bits(holder, _handles.get(key, {}), turn, pick[2])
	var map := path.get_basename() + "_Wear.png"
	# Scrap runs dim and worn: a faint edge on beaten metal.
	_tech_melee(holder, energy_color(weapon.item_id), energy_strength(weapon.item_id) * (scrap_energy if scrap else 1.0),
			scrap_wear if scrap else (0.7 if weapon.item_id == "" else 0.3), _haft_fold(holder, key, pick),
			not ItemDB.has_tag(weapon.item_id, "hammer"), map if ResourceLoader.exists(map) else "")
	return holder


## Where a hand closes on a haft: up it where the table says (an axe or a
## hammer is never held by its foot), or -1 for a hilt, whose hand goes
## under the guard (`_fit_hands`).
static func haft_grip(pick: Array) -> float:
	return pick[3] if pick[3] > HAND_WIDTH * 2.0 else -1.0


## How a melee model folds away (`_tech_melee`'s `fold`). A hafted model
## that telescopes (an axe, a hammer) slides the haft between the top of
## the weapon hand and its head into itself, so the head comes down to just
## over the fist; anything else folds by its mode.
var haft_keep := 0.15


func _haft_fold(holder: Node3D, key: String, pick: Array) -> Dictionary:
	if pick[4] != "telescope":
		return {"mode": pick[4]}
	var handle: Dictionary = _handles.get(key, {})
	var hilt := -holder.position.y + HAND_WIDTH * 0.6
	var top: float = handle.get("top", float(pick[2]) * 0.7)
	if top - hilt < 0.05:
		return {}
	return {"hilt": hilt, "slide": top - hilt, "keep": haft_keep}


## The fitted grip of the weapon hand on each melee model, one finger pose
## a model, made in Blender against the handle where `_fit_hands` closes the
## hand (`tools/blender/make_grips.py`). One file per body build, since a
## finger pose is turned from that body's own rest.
const GRIPS := "res://assets/characters/humans/clips/verge_grips_%s.glb"
## The end of the name of a grip fitted to a handle leaning across the palm,
## as the hand-keyed clips hold it (`tools/blender/make_grips.py` `LEAN`).
const LEAN_GRIP := "_Lean"
## Where the handle runs through each fitted grip, in the hand's own frame
## (`WeaponArm._hand_frame`), one file a build beside the clips.
const GRIP_LINES := "res://assets/characters/humans/clips/verge_grips_%s.tres"
## build -> {clip name -> Animation}, loaded the first time a build asks.
var _grips := {}
var _grip_lines := {}


## How thick a melee handle is drawn where hands hold it, as a radius: the
## models come scaled to their length with handles 5 to 10 cm thick, which
## no hand closes round. View only; the weapon's reach is its own.
var grip_radius := 0.0175
## How far up into the guard or head the slimming fades out, in metres.
var grip_slim_fade := 0.015
## key -> slimmed meshes, one entry a mesh under the model (null: as it was).
var _slim_meshes := {}
var _slim_scenes := {}


## Draws a melee model's handle (`_fit_hands` measured it) no thicker than
## `grip_radius`, from its foot to its guard or head, fading out into those,
## so the fitted grip (`grip_clip`) closes round it. Each model's slimmed
## meshes are made once and shared. A handle already that slim is left be.
func slim_handle(holder: Node3D, key: String, path: String) -> void:
	var handle: Dictionary = _handles.get(key, {})
	if handle.is_empty():
		# No handle read off the shape (the katana's): its foot up to a
		# little past where the weapon hand closes.
		handle = {"bottom": 0.0, "top": -holder.position.y + HAND_WIDTH * 0.5,
				"centre": Vector2(-holder.position.x, -holder.position.z)}
	var meshes := holder.find_children("*", "MeshInstance3D", true, false)
	if not _slim_meshes.has(key):
		# The model's scene is kept, so every model of this kind shares its
		# materials (now overrides on the slimmed meshes, which carry none)
		# and the finishes made from them (`_tech_material`).
		_slim_scenes[key] = load(path)
		_slim_meshes[key] = _slimmed(holder, meshes, handle, -holder.position.y)
	var made: Array = _slim_meshes[key]
	if made.size() != meshes.size():
		return
	for i in meshes.size():
		if made[i] == null:
			continue
		var node := meshes[i] as MeshInstance3D
		# The slimmed mesh is shared by every model of this kind, so it
		# carries no materials: each surface keeps its own as an override,
		# where `_tech_melee` reads it.
		for surface in node.mesh.get_surface_count():
			if node.get_surface_override_material(surface) == null:
				node.set_surface_override_material(surface, node.mesh.surface_get_material(surface))
		node.mesh = made[i]
		node.add_child(SlimGuard.new())


## Lets go of a slimmed mesh before its node goes: a mesh made at runtime
## left the renderer holding the node's materials (a fold's own copy) after
## they were freed, an error each time a model was freed.
class SlimGuard extends Node:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and get_parent() is MeshInstance3D:
			(get_parent() as MeshInstance3D).mesh = null


func _slimmed(holder: Node3D, meshes: Array[Node], handle: Dictionary, grip: float) -> Array:
	var bottom: float = handle["bottom"]
	var top: float = handle["top"]
	var centre: Vector2 = handle["centre"]
	var xforms: Array[Transform3D] = []
	for node in meshes:
		var xform := (node as Node3D).transform
		var up := node.get_parent()
		while up != null and up != holder:
			if up is Node3D:
				xform = (up as Node3D).transform * xform
			up = up.get_parent()
		xforms.append(xform)
	# How thick it is where the hand closes: most of the way out, not its
	# furthest corner (a flat or ridged handle is not one width).
	var radii: Array[float] = []
	for i in meshes.size():
		var mesh := (meshes[i] as MeshInstance3D).mesh
		if mesh == null:
			continue
		# Along every edge, since a low-poly haft has corners only at its ends.
		var faces := MeshArrays.corners(mesh)
		for f in range(0, faces.size() - 2, 3):
			for e in 3:
				var a := xforms[i] * faces[f + e]
				var b := xforms[i] * faces[f + (e + 1) % 3]
				for step in 9:
					var q := a.lerp(b, step / 8.0)
					if absf(q.y - grip) < 0.03:
						radii.append(Vector2(q.x - centre.x, q.z - centre.y).length())
	var out := []
	out.resize(meshes.size())
	if radii.is_empty():
		return out
	radii.sort()
	var thick := radii[int(radii.size() * 0.6)]
	if thick <= grip_radius * 1.05:
		return out
	var squeeze := grip_radius / thick
	for i in meshes.size():
		var mesh := (meshes[i] as MeshInstance3D).mesh
		if mesh == null or mesh.get_blend_shape_count() > 0:
			continue
		var inverse := xforms[i].affine_inverse()
		var made := ArrayMesh.new()
		var touched := false
		var slim := []
		for surface in mesh.get_surface_count():
			var arrays := MeshArrays.copy_of(mesh, surface)
			slim.append(arrays)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for k in points.size():
				var q := xforms[i] * points[k]
				var w := clampf((top + grip_slim_fade - q.y) / grip_slim_fade, 0.0, 1.0) if q.y > top else 1.0
				if q.y < bottom or w <= 0.0:
					continue
				var across := Vector2(q.x - centre.x, q.z - centre.y) * lerpf(1.0, squeeze, w)
				points[k] = inverse * Vector3(centre.x + across.x, q.y, centre.y + across.y)
				touched = true
			arrays[Mesh.ARRAY_VERTEX] = points
			made.add_surface_from_arrays(mesh.surface_get_primitive_type(surface), arrays)
		if touched:
			out[i] = made
			for surface in slim.size():
				MeshArrays.keep(made, surface, slim[surface])
	return out


## The name of the fitted grip clip for a melee model file at a length
## (as `tools/blender/make_grips.py` names it).
static func grip_name(file: String, length: float) -> String:
	return "Grip_%s_%d" % [file.get_basename(), roundi(length * 100.0)]


## The fitted grip clip `clip` for a body of `build` (`Human.BUILDS`), or
## null when there is none (another body, a model with no fitted grip).
func grip_clip(build: String, clip: String) -> Animation:
	if not _grips.has(build):
		var found := {}
		var path := GRIPS % build
		if ResourceLoader.exists(path):
			var scene := load(path) as PackedScene
			var root: Node = scene.instantiate() if scene != null else null
			var player: AnimationPlayer = root.find_child("AnimationPlayer", true, false) if root != null else null
			if player != null:
				for name: StringName in player.get_animation_list():
					found[String(name)] = player.get_animation(name)
			if root != null:
				root.free()
		_grips[build] = found
	return _grips[build].get(clip)


## The hand-keyed melee clips made in Blender (`tools/blender/clips/<set>.py`,
## exported by `build_clips.py`), one file a body build like the grips,
## since each clip is keyed on that body's own bones. `%s` is the set, then
## the build.
const MELEE_CLIPS := "res://assets/characters/humans/clips/verge_%s_%s.glb"
## "set@build" -> {"anims": {clip name -> Animation}, "marks": {clip name ->
## {mark -> frame}}, "fps": frames a second}, loaded the first time asked.
var _melee_clips := {}
## What a body of a build reads of those sets, worked out for the first one
## (`MeleeClips._book`).
var melee_books := {}


## The clip set `set` (as "sword") made for a body of `build`, as
## {"anims", "marks", "fps"}, or {} when there is none (another body).
func melee_clips(set_name: String, build: String) -> Dictionary:
	know_build(build)
	var key := set_name + "@" + build
	if not _melee_clips.has(key):
		_melee_clips[key] = _clips_in(Array(_clip_files(set_name, build)).map(func(path: String) -> Resource: return load(path)))
	return _melee_clips[key]


## The files a set of clips is in, the clips and their marks, or none.
static func _clip_files(set_name: String, build: String) -> PackedStringArray:
	var path := MELEE_CLIPS % [set_name, build]
	return [path, path + ".marks.json"] if ResourceLoader.exists(path) and ResourceLoader.exists(path + ".marks.json") else []


## `melee_clips` out of its two files. Any thread.
static func _clips_in(files: Array) -> Dictionary:
	if files.size() < 2 or files[0] == null or files[1] == null or not (files[1] as JSON).data is Dictionary:
		return {}
	var root := (files[0] as PackedScene).instantiate()
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var anims := {}
	if player != null:
		for clip: StringName in player.get_animation_list():
			anims[String(clip)] = player.get_animation(clip)
	root.free()
	var marks: Dictionary = (files[1] as JSON).data
	return {"anims": anims, "marks": marks.get("clips", {}), "fps": float(marks.get("fps", 30)),
			"reach": marks.get("reach", {}), "slide": marks.get("slide", {})} if not anims.is_empty() else {}


## What every body of a build shares, learned by a worker before the first of
## them is dressed (`learn_build`): 50 ms and more, all in one frame, when
## that body has to work it out itself.
class Learning extends RefCounted:
	## Each set of clips' files (`_clip_files`), and those that are in by path.
	var paths := {}
	var files := {}
	## A body of the build, never in the tree, for the worker to read.
	var rig: Node3D
	var skeleton: Skeleton3D
	## Every set of clips by name (`melee_clips`), what the body's library
	## takes from them (`_body_clips_of`) and how melee reads them
	## (`MeleeClips.make_book`).
	var sets := {}
	var clips := {}
	var book := {}
	## Its boots (`BootShape`), null when they are made already.
	var boots: MeshArrays.Draft
	var work: LongJobs.Job


## The builds being learned, and those there is nothing left to learn ahead of.
var _learning := {}
var _builds_known := {}


## Has other threads learn what the bodies of `build` share. True once it is
## known: ask again every frame until it is.
func learn_build(build: String) -> bool:
	if _builds_known.has(build):
		return true
	var job: Learning = _learning.get(build)
	if job == null:
		job = Learning.new()
		job.rig = _instance(Human.rig_path(build))
		job.skeleton = job.rig.find_child("Skeleton3D", true, false) as Skeleton3D if job.rig != null else null
		if job.skeleton == null:
			_builds_known[build] = true
			return true
		SuitShape.apply(job.rig, build)
		Human.HeadShape.learn(job.skeleton, build)
		job.boots = Human.BootShape.ask(job.rig, build)
		for set_name: String in MeleeClips.SETS.keys() + BODY_SETS.keys():
			job.paths[set_name] = _clip_files(set_name, build)
			for path: String in job.paths[set_name]:
				ResourceLoader.load_threaded_request(path)
		_learning[build] = job
	if job.work == null:
		if not _clips_are_in(job, false):
			return false
		job.work = LongJobs.start(_learn.bind(job))
	if not LongJobs.is_done(job.work):
		return false
	know_build(build)
	# And the body worn gear is fitted over, which nobody waits for here.
	off_thread(self, WornFit.body.bind(build), true)
	return true


## Takes in the clips that have been loaded; with `wait`, all of them.
static func _clips_are_in(job: Learning, wait: bool) -> bool:
	for paths: PackedStringArray in job.paths.values():
		for path in paths:
			if job.files.has(path):
				continue
			if not wait and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return false
			job.files[path] = ResourceLoader.load_threaded_get(path)
	return true


## What there is to learn of a build. Touches nothing but the job and the
## clips it was given, loads nothing: the main thread may have to wait for it.
static func _learn(job: Learning) -> void:
	for set_name: String in job.paths:
		job.sets[set_name] = _clips_in(Array(job.paths[set_name]).map(func(path: String) -> Resource: return job.files[path]))
	job.clips = _body_clips_of(job.sets)
	job.book = MeleeClips.make_book(job.sets, job.skeleton)
	if job.boots != null:
		Human.BootShape.shape(job.boots)


## Takes over what is learned of `build`, waiting for a worker still at it:
## it changes the very clips it reads, so nobody else may touch them till
## then. From here on whatever is missing is worked out as it is asked for.
func know_build(build: String) -> void:
	if _builds_known.has(build):
		return
	_builds_known[build] = true
	var job: Learning = _learning.get(build)
	if job == null:
		return
	_learning.erase(build)
	if job.work != null:
		LongJobs.finish(job.work)
	else:
		_clips_are_in(job, true)
		_learn(job)
	for set_name: String in job.sets:
		_melee_clips[set_name + "@" + build] = job.sets[set_name]
	_body_clips[build] = job.clips
	melee_books[MeleeClips.book_key(build, job.skeleton)] = job.book
	if job.boots != null:
		Human.BootShape.take(build, job.boots)
	use_gait(job.rig, build)
	job.rig.free()


## The walk and run cycles keyed in Blender (`tools/blender/clips/gait.py`, the
## "gait" set in the same files as the melee clips): the body's clip -> the
## clip that takes its place. The library's jog kept a foot down only about
## a quarter of the time and locked the knees; these keep one down most of
## the time, knees bent through the stride (`tests/run_feel_tests.gd`).
## "Run_Shoot" is the run with a gun up: the same legs under the gun's hold.
## The rest have no library clip of their own and are added: "Jog", the slow
## run between the walk and the run, "Jog_Back", backing up that slowly, and the
## walk, the slow run and both runs back with a gun up.
const GAIT_CLIPS := {"Walk": "Verge_Walk", "Walk_Gun": "Verge_Walk_Gun", "Jog": "Verge_Jog", "Jog_Gun": "Verge_Jog_Gun",
	"Run": "Verge_Run", "Sprint": "Verge_Sprint", "Run_Shoot": "Verge_Run_Gun",
	"Run_Back": "Verge_Back", "Run_Back_Gun": "Verge_Back_Gun", "Jog_Back": "Verge_Back_Slow", "Jog_Back_Gun": "Verge_Back_Slow_Gun",
	"Run_Left": "Verge_Strafe_L", "Run_Right": "Verge_Strafe_R"}
## The crouched stand, the crouched walks and the slide's three parts, keyed
## the same way (`tools/blender/clips/crouch.py`, the "crouch" set).
const CROUCH_CLIPS := {"Crouch_Idle": "Verge_Crouch_Idle", "Crouch_Fwd": "Verge_Crouch_Fwd", "Crouch_Bwd": "Verge_Crouch_Back",
	"Crouch_Left": "Verge_Crouch_Left", "Crouch_Right": "Verge_Crouch_Right",
	"Slide_Start_L": "Verge_Slide_In", "Slide_L": "Verge_Slide", "Slide_Exit_L": "Verge_Slide_Out"}
## The ground roll over the left shoulder and over the right, out of a stand
## and out of a sprint ("Dive"), and the step back off the left foot and off the
## right (`tools/blender/clips/roll.py`, the "roll" set).
const ROLL_CLIPS := {"Roll": "Verge_Roll_L", "Roll_Right": "Verge_Roll_R", "Dive": "Verge_Dive_L",
		"Dive_Right": "Verge_Dive_R", "Backstep": "Verge_Backstep_L", "Backstep_Right": "Verge_Backstep_R"}
## The jump on the spot, the running leap off either foot, the long fall and
## the two landings (`tools/blender/clips/jump.py`, the "jump" set).
const JUMP_CLIPS := {"Jump": "Verge_Jump", "Leap_L": "Verge_Leap_L", "Leap_R": "Verge_Leap_R", "Jump_Fall": "Verge_Fall",
	"Jump_Land": "Verge_Land", "Jump_Land_Hard": "Verge_Land_Hard"}
## The empty-handed stand with a breath laid on it (`tools/blender/clips/stance.py`,
## the "stance" set): the stand's own pose on its first frame, the chest
## and shoulders rising with each breath and a barely seen drift over an
## 8 s loop, the hips and feet left as they stand.
const STANCE_CLIPS := {"Idle_Stand": "Verge_Idle"}


## The sets a body's own library takes clips from (`use_gait`): set -> the
## library's name for each clip -> its name in the set.
const BODY_SETS := {"stance": STANCE_CLIPS, "gait": GAIT_CLIPS, "crouch": CROUCH_CLIPS, "jump": JUMP_CLIPS, "roll": ROLL_CLIPS}
## build -> what its bodies' library takes from them (`_body_clips_of`).
var _body_clips := {}


## Puts the Blender walk and run cycles and the breathing stand (`STANCE_CLIPS`) in
## place of the library's in `rig`'s AnimationPlayer, a body of `build`. The library is the body file's own,
## shared by every body of that build, so this swaps it once; the rest of
## the game (`Locomotion` measuring the stride, `ActorSkin` looping it)
## reads "Run", "Sprint" and the strafes as before.
func use_gait(rig: Node, build: String) -> void:
	know_build(build)
	var player := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not player.has_animation_library(""):
		return
	if not _body_clips.has(build):
		var sets := {}
		for set_name: String in BODY_SETS:
			sets[set_name] = melee_clips(set_name, build)
		_body_clips[build] = _body_clips_of(sets)
	var library := player.get_animation_library("")
	var clips: Dictionary = _body_clips[build]
	for clip: String in clips:
		if library.has_animation(clip):
			if library.get_animation(clip) == clips[clip]:
				continue
			library.remove_animation(clip)
		library.add_animation(clip, clips[clip])


## The name of a clip `share` of the way from `a` to `b`, two clips in
## `library` keyed on the same times, made once and kept there: every body of
## a build shares it.
static func mixed_clip(library: AnimationLibrary, a: String, b: String, share: float) -> String:
	const STEPS := 6
	var step := clampi(roundi(share * STEPS), 0, STEPS)
	if step == 0 or not library.has_animation(b):
		return a
	if step == STEPS:
		return b
	var made := "%s_%s_%d" % [a, b, step]
	if library.has_animation(made):
		return made
	var from := library.get_animation(a)
	var to := library.get_animation(b)
	var mixed := Animation.new()
	mixed.length = from.length
	for key in from.get_meta_list():
		mixed.set_meta(key, from.get_meta(key))
	var weight := float(step) / STEPS
	var frames := maxi(roundi(from.length * 60.0), 1)
	for track in from.get_track_count():
		var type := from.track_get_type(track)
		var other := to.find_track(from.track_get_path(track), type)
		if other < 0:
			continue
		var into := mixed.add_track(type)
		mixed.track_set_path(into, from.track_get_path(track))
		for frame in frames + 1:
			var at := from.length * frame / frames
			if type == Animation.TYPE_ROTATION_3D:
				mixed.rotation_track_insert_key(into, at, from.rotation_track_interpolate(track, at) \
						.slerp(to.rotation_track_interpolate(other, at), weight))
			elif type == Animation.TYPE_POSITION_3D:
				mixed.position_track_insert_key(into, at, from.position_track_interpolate(track, at) \
						.lerp(to.position_track_interpolate(other, at), weight))
	library.add_animation(made, mixed)
	return made


## The clips a body's library takes from `sets` (name -> `melee_clips`), by its own
## name for each, made ready to play there. Any thread.
static func _body_clips_of(sets: Dictionary) -> Dictionary:
	var out := {}
	for set_name: String in BODY_SETS:
		var found: Dictionary = sets[set_name]
		if found.is_empty():
			continue
		for clip: String in BODY_SETS[set_name]:
			var named: String = BODY_SETS[set_name][clip]
			var anim: Animation = found["anims"].get(named)
			if anim == null:
				continue
			_trim_clip(anim)
			out[clip] = anim
			if set_name == "stance":
				continue
			# Grounded as keyed: `Locomotion`'s settle leaves it whole.
			anim.set_meta("grounded", true)
			# Keyed at the speed the game plays it (`gait.py`'s `pace`, m/s, in
			# the clip's marks): `Locomotion` plays it by that.
			var marks: Variant = found["marks"].get(named)
			if marks is Dictionary and float((marks as Dictionary).get("pace", 0.0)) > 0.0:
				anim.set_meta("pace", float((marks as Dictionary)["pace"]))
				# A strafe's way and which way its legs face (radians to the left).
				anim.set_meta("heading", float((marks as Dictionary).get("heading", 0.0)))
				anim.set_meta("legs_yaw", float((marks as Dictionary).get("legs_yaw", 0.0)))
				_speed_up(anim, float((marks as Dictionary).get("rate", 1.0)))
	return out


## Plays `anim` `rate` times faster, for a clip keyed that much more finely
## than the 30 frames a second Blender writes (`keyposes.py`, `RATE`): a
## sprint's stride is 14 frames, and in straight lines between so few each
## limb changed its speed all at once at every key. Once a clip: every body
## of a build shares it.
static func _speed_up(anim: Animation, rate: float) -> void:
	if rate <= 1.0 or anim.has_meta("rate"):
		return
	anim.set_meta("rate", rate)
	for track in anim.get_track_count():
		for key in anim.track_get_key_count(track):
			anim.track_set_key_time(track, key, anim.track_get_key_time(track, key) / rate)
	anim.length /= rate


## Keeps what a body clip from the library has: a turn for each bone and a
## place for the hips. Blender writes a place and a size for every bone and
## keys the root, which the body sets itself; each would be a track to play.
static func _trim_clip(anim: Animation) -> void:
	for track in range(anim.get_track_count() - 1, -1, -1):
		var type := anim.track_get_type(track)
		var bone := String(anim.track_get_path(track)).get_slice(":", 1)
		var keep := type == Animation.TYPE_ROTATION_3D or (type == Animation.TYPE_POSITION_3D and bone == "Hips")
		# The helper bones are placed from the limbs after every pose
		# (`JointLimits`): a clip built on a body that has them keys them
		# at rest, which would only be tracks to play.
		if not keep or bone == "Root" or bone.contains("Twist") or bone.contains("Half"):
			anim.remove_track(track)


## Where the handle runs through the fitted grip `clip` of a `build` body:
## [middle, direction toward the blade] in the hand's frame
## (`WeaponArm._hand_frame`), or [] when there is none.
func grip_line(build: String, clip: String) -> Array:
	if not _grip_lines.has(build):
		var path := GRIP_LINES % build
		var res: Resource = load(path) if ResourceLoader.exists(path) else null
		_grip_lines[build] = res.get_meta("lines", {}) if res != null else {}
	return _grip_lines[build].get(clip, [])


## How a melee model is turned about its length (+Y) so the striking face
## it has in its own space (`face`, the last field of `MELEE_MODELS`) points
## along `STRIKE_FACE`.
static func strike_turn(face: Vector3) -> Basis:
	var across := Vector3(face.x, 0.0, face.z)
	if across.length() < 0.001:
		return Basis.IDENTITY
	var angle := Vector2(across.x, across.z).angle_to(Vector2(STRIKE_FACE.x, STRIKE_FACE.z))
	# A turn of the XZ plane by `angle` is a turn about +Y the other way.
	return Basis(Vector3.UP, -angle)


## The scrap kit's blade is a sword made from scrap (Caleb's call): welded
## patch plates and rivets on the blade, wire wound round the grip, tape on
## the guard and a hex nut for a pommel, on the plain sword model. Built
## after the hands are fitted, so the bits never move the grip, and before
## it is dressed, so they fold away with the blade and take its finish.
## `handle` is the model's measured handle (`_measure_handle`); with none
## found the model is left plain.
var scrap_blade_width := 0.04
var scrap_blade_thick := 0.008
var scrap_grip_radius := 0.016
var scrap_energy := 0.4
var scrap_wear := 0.95

func _scrap_bits(holder: Node3D, handle: Dictionary, turn := Basis.IDENTITY) -> void:
	if handle.is_empty():
		return
	var bits := Node3D.new()
	bits.name = "Scrap"
	holder.add_child(bits)
	# Built across the pack model's own flat, then turned with it.
	bits.basis = turn
	var flat := turn.inverse() * Vector3(handle["centre"].x, 0.0, handle["centre"].y)
	var centre := Vector2(flat.x, flat.z)
	var guard: float = handle["top"]
	var bottom: float = handle["bottom"]
	var at := func(y: float, x := 0.0) -> Vector3:
		return Vector3(centre.x + x, y, centre.y)
	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color(0.55, 0.55, 0.57)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.62, 0.62, 0.64)
	var wire := StandardMaterial3D.new()
	wire.albedo_color = Color(0.14, 0.13, 0.12)
	var w := scrap_blade_width
	var t := scrap_blade_thick
	# Patch plates welded on crooked, each held by a pair of rivets.
	# (height up the blade, tilt, height of the plate, shift across)
	for patch: Array in [[0.08, 0.3, 0.04, 0.25], [0.24, -0.25, 0.03, -0.28], [0.37, 0.2, 0.026, 0.2]]:
		var y: float = guard + patch[0]
		var shift: float = w * patch[3]
		var piece := _scrap_box(bits, Vector3(w * 0.6, patch[2], t * 1.8), at.call(y, shift), plate)
		piece.rotation.z = patch[1]
		for side in [-1.0, 1.0]:
			var off := Vector3(side * w * 0.2, 0.0, 0.0).rotated(Vector3.BACK, patch[1])
			_scrap_box(bits, Vector3(0.007, 0.007, t * 2.4), at.call(y + off.y, shift + off.x), steel)
	# Wire wound round the grip, and tape over one arm of the guard.
	var span := guard - bottom
	for i in 4:
		var ring := MeshInstance3D.new()
		var mesh := _cylinder(scrap_grip_radius, 0.006)
		mesh.material = wire
		ring.mesh = mesh
		ring.position = at.call(bottom + span * (0.2 + 0.2 * i))
		ring.rotation.z = 0.15 if i % 2 == 0 else -0.15
		bits.add_child(ring)
	_scrap_box(bits, Vector3(0.03, 0.02, t * 3.0), at.call(guard - 0.005, w * 0.8), wire)
	# A hex nut threaded on for a pommel.
	var nut := MeshInstance3D.new()
	var hex := _cylinder(scrap_grip_radius * 1.2, 0.018)
	hex.radial_segments = 6
	hex.material = steel
	nut.mesh = hex
	nut.position = at.call(bottom - 0.004)
	bits.add_child(nut)


## The Marsh Hookblade is a one-handed sword whose point curls back over
## the spine into a hook (what its trip catches an ankle with), built on the
## plain sword model like the scrap blade's bits: after the hands are fitted
## and before it is dressed, so it takes the blade's finish. `length` is the
## model's length up from the pommel; `hook_radius` sizes the curl and
## `hook_barb` how far its end hangs back down beside the blade.
var hook_radius := 0.055
var hook_barb := 0.05
var hook_width := 0.02
var hook_thick := 0.008

func _hook_bits(holder: Node3D, handle: Dictionary, turn: Basis, length: float) -> void:
	if handle.is_empty():
		return
	var bits := Node3D.new()
	bits.name = "Hook"
	holder.add_child(bits)
	bits.basis = turn
	var flat := turn.inverse() * Vector3(handle["centre"].x, 0.0, handle["centre"].y)
	var tip: float = handle["bottom"] + length
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.6, 0.6, 0.62)
	# The edge faces +X in the model's own space and the spine -X: from just
	# under the point the steel arcs up and over to the spine side, then
	# hangs down as a barb.
	var centre := Vector2(flat.x - hook_radius * 0.6, tip - hook_radius * 0.6)
	var steps := 7
	var last := Vector2.ZERO
	for i in steps + 1:
		var angle := lerpf(-0.3, PI, float(i) / steps)
		var at := centre + Vector2(cos(angle), sin(angle)) * hook_radius
		if i > 0:
			_hook_piece(bits, last, at, flat.z, steel)
		last = at
	_hook_piece(bits, last, last + Vector2(0.012, -hook_barb), flat.z, steel)


## One straight piece of the hook from `a` to `b` (across, up) at depth `z`.
func _hook_piece(parent: Node3D, a: Vector2, b: Vector2, z: float, mat: Material) -> void:
	var span := b - a
	var piece := _scrap_box(parent, Vector3(hook_width, span.length() + hook_width * 0.5, hook_thick),
			Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, z), mat)
	piece.rotation.z = atan2(-span.x, span.y)


func _scrap_box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part


## Where the hands go on a melee model, read off its shape: sliced along its
## length (pommel at the bottom), the handle runs up to the first slice
## clearly wider than the rest below (a guard or a head). The weapon hand
## closes just under the guard on a short handle and near the end of a long
## haft; the holder
## moves so that spot, on the handle's middle line, is the visual's origin
## (where the fist is). A two-handed weapon also gets an "off_grip" meta:
## where the off hand closes, from the weapon hand along the handle: a
## hand's width below on a short handle (a long sword's two-hand grip), up
## the haft on a long one, which is carried across the body
## (`WeaponArm.carry_point`) with the weapon hand low near its end. A
## model with no handle found keeps `holder`'s place. `key` caches the
## measuring per model.
const HAND_WIDTH := 0.095
## How far up a long haft the off hand closes above the weapon hand.
const HAND_CARRY := 0.3
## How much wider than the handle below it a guard or head is.
const HANDLE_GUARD := 1.15
var _handles := {}


func _fit_hands(holder: Node3D, key: String, two_handed: bool, fixed_grip := -1.0) -> void:
	var at := holder.position
	holder.position = Vector3.ZERO
	if not _handles.has(key):
		_handles[key] = _measure_handle(holder)
	var handle: Dictionary = _handles[key]
	holder.position = at
	if handle.is_empty():
		return
	var bottom: float = handle["bottom"]
	var top: float = handle["top"]
	var span := top - bottom
	var grip := top - HAND_WIDTH * 0.55
	if span >= 0.35:
		grip = bottom + HAND_WIDTH
	if fixed_grip >= 0.0:
		grip = fixed_grip
	grip = clampf(grip, bottom + HAND_WIDTH * 0.4, maxf(top - HAND_WIDTH * 0.4, bottom + HAND_WIDTH * 0.4))
	var centre: Vector2 = handle["centre"]
	holder.position = Vector3(-centre.x, -grip, -centre.y)
	if two_handed:
		if span < 0.35:
			holder.set_meta("off_grip", -maxf(minf(HAND_WIDTH, grip - bottom - HAND_WIDTH * 0.3), HAND_WIDTH * 0.8))
		else:
			holder.set_meta("off_grip", maxf(minf(HAND_CARRY, top - grip - HAND_WIDTH * 0.5), HAND_WIDTH * 0.8))


## A melee model's handle in its holder's space: {"bottom", "top"} up its
## length and "centre" (x, z) across it, or empty when nothing marks where
## it ends (a knife all one width keeps its table grip).
func _measure_handle(holder: Node3D) -> Dictionary:
	var points := PackedVector3Array()
	for node in holder.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var xform := mesh_node.transform
		var up := mesh_node.get_parent()
		while up != null and up != holder:
			if up is Node3D:
				xform = (up as Node3D).transform * xform
			up = up.get_parent()
		for v in MeshArrays.corners(mesh_node.mesh):
			points.append(xform * v)
	if points.size() < 3:
		return {}
	var low := points[0]
	var high := points[0]
	for q in points:
		low = low.min(q)
		high = high.max(q)
	var slice := maxf((high.y - low.y) / 120.0, 0.004)
	var count := int((high.y - low.y) / slice) + 1
	var lows: Array[Vector3] = []
	var highs: Array[Vector3] = []
	for i in count:
		lows.append(Vector3.INF)
		highs.append(-Vector3.INF)
	# Every triangle's sides, sampled finer than a slice, so long faces count
	# too: what a slice cuts from a face is widest on its sides.
	for i in range(0, points.size() - 2, 3):
		for side in 3:
			var a := points[i + side]
			var b := points[i + (side + 1) % 3]
			var steps := mini(int(absf(a.y - b.y) / (slice * 0.5)) + 1, 400)
			for step in steps:
				var q := a.lerp(b, float(step) / steps)
				var row := clampi(int((q.y - low.y) / slice), 0, count - 1)
				lows[row] = lows[row].min(q)
				highs[row] = highs[row].max(q)
	# The handle runs up from the bottom to the guard, cross-guard or head:
	# the first slice clearly wider than anything below it (a pommel too).
	var widest := 0.0
	var guard := -1
	for row in count:
		if lows[row] == Vector3.INF:
			continue
		var size := highs[row] - lows[row]
		var width := maxf(size.x, size.z)
		if row * slice > HAND_WIDTH and width > widest * HANDLE_GUARD:
			guard = row
			break
		widest = maxf(widest, width)
	if guard < 0:
		return {}
	var best := Vector2i(0, guard)
	var centre := Vector2.ZERO
	for row in range(best.x, best.y):
		centre += Vector2(lows[row].x + highs[row].x, lows[row].z + highs[row].z) * 0.5
	centre /= best.y - best.x
	return {"bottom": low.y + best.x * slice, "top": low.y + best.y * slice, "centre": centre}


## The glow a melee weapon's energy edge takes: its rarity color, with plain
## Common gear in the cyan of the scrap kit.
func energy_color(item_id: String) -> Color:
	var rarity := ItemDB.item_rarity(item_id) if item_id != "" else ItemDB.Rarity.COMMON
	if rarity == ItemDB.Rarity.COMMON:
		return Color(0.3, 0.85, 1.0)
	return ItemDB.RARITY_COLORS[rarity]


## Rarer weapons burn brighter.
func energy_strength(item_id: String) -> float:
	return 1.0 + 0.2 * (ItemDB.item_rarity(item_id) if item_id != "" else 0)


## Restyles a melee model as tech (see assets/shaders/melee.gdshader): light
## parts become alloy with an energy edge in `glow` (`strength` times as
## bright), dark parts black polymer with glowing seams. `root` is the holder,
## so seams are spaced in meters. `fold` says how the model folds away when
## holstered: {"mode": "blade"} finds the blade (the parts that start highest
## up the model) and draws it into the hilt; {"hilt", "slide", "keep"} in
## meters up the model slides `slide` meters above `hilt` down to `keep` of
## its length, and carries everything above along with it. `edged` false
## (a hammer) gives no part a cutting edge.
func _tech_melee(root: Node3D, glow: Color, strength: float, wear: float, fold := {}, edged := true, map := "") -> void:
	var surfaces: Array[Dictionary] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var xform := mesh_node.transform
		var up := mesh_node.get_parent()
		while up != null and up != root:
			if up is Node3D:
				xform = (up as Node3D).transform * xform
			up = up.get_parent()
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.get_active_material(i) as BaseMaterial3D
			if source == null:
				continue
			var span := _surface_span(mesh_node.mesh, i, xform)
			surfaces.append({"node": mesh_node, "index": i, "source": source, "xform": xform,
				"low": span.x, "high": span.y})
	# Where the model folds, in meters up the model, and which parts move.
	var hilt := INF
	var slide := 0.0
	var keep := 1.0
	var mode: String = fold.get("mode", "")
	if mode == "blade" and not surfaces.is_empty():
		var top: Dictionary = surfaces[0]
		for s in surfaces:
			if s["high"] > top["high"]:
				top = s
		var length: float = top["high"]
		var start: float = top["low"]
		hilt = start
		for s in surfaces:
			if s["low"] >= start - 0.1 * length:
				hilt = minf(hilt, s["low"])
		slide = length
		keep = 0.0
	elif fold.has("hilt"):
		hilt = fold["hilt"]
		slide = fold["slide"]
		keep = fold["keep"]
	for s in surfaces:
		var mesh_node: MeshInstance3D = s["node"]
		var xform: Transform3D = s["xform"]
		# Plates welded on a scrap blade have no edge of their own.
		var cuts := edged and mesh_node.get_parent().name != &"Scrap"
		var retract := {}
		# A blade folds only the parts that start at the hilt, so a guard
		# or pommel cast in one piece with the hilt keeps its shape.
		if hilt < INF and (mode != "blade" or s["low"] >= hilt - 0.001):
			var inv := xform.affine_inverse()
			var axis := inv.basis * Vector3.UP
			retract = {"origin": inv * Vector3(0, hilt, 0), "axis": axis.normalized(),
				"slide": slide * axis.length(), "keep": keep}
		mesh_node.set_surface_override_material(s["index"],
				_tech_material(s["source"], glow, strength, wear, xform.basis.get_scale()[_up_axis(xform)],
					_surface_box(mesh_node.mesh, s["index"]) if cuts else AABB(), retract, _up_axis(xform),
					# Bits built in code (scrap, a hook) are not on the atlas.
					map if (s["source"] as Material).resource_name in ["Edge", "Fitting", "Wrap"] else ""))
	if hilt < INF:
		root.set_meta("fold", {"hilt": hilt, "slide": slide, "keep": keep})
	_note_edge(root, surfaces, mode == "blade")


## Leaves on the model where its striking edge runs, [inner end, tip] in the
## model's own space, for the trail behind it (`BladeTrail`) and the spot a
## cut lands ("edge_line"); a thrust's runs across the head
## ("edge_line_thrust"). Read off the bare metal: a blade from `EDGE_FROM`
## of the way up to its point, an axe's bit or a hammer's face whole, on the
## side the model strikes with (`STRIKE_FACE`).
const EDGE_FROM := 0.45

func _note_edge(root: Node3D, surfaces: Array[Dictionary], blade: bool) -> void:
	var box := AABB()
	var tip := Vector3(0.0, -INF, 0.0)
	for s in surfaces:
		if tech_part((s["source"] as BaseMaterial3D).albedo_color) < 1.0:
			continue
		var mesh: Mesh = (s["node"] as MeshInstance3D).mesh
		var part: AABB = (s["xform"] as Transform3D) * _surface_box(mesh, s["index"])
		if tip.y == -INF or part.size.y > box.size.y:
			box = part
			tip = _top_of(mesh, s["index"], s["xform"])
	if tip.y == -INF:
		return
	var middle := box.get_center()
	var inner := Vector3(middle.x, lerpf(box.position.y, box.end.y, EDGE_FROM), 0.0)
	if not blade:
		inner = Vector3(middle.x, box.position.y, box.position.z)
		tip = Vector3(middle.x, box.end.y, box.position.z)
	root.set_meta("edge_line", [inner, tip])
	var wide := maxf(box.size.z, 0.04) * 0.5
	var ahead := lerpf(box.position.y, box.end.y, 0.8)
	root.set_meta("edge_line_thrust", [Vector3(middle.x, ahead, middle.z + wide), Vector3(middle.x, ahead, middle.z - wide)])


## The highest point of a surface up the model, once placed by `xform`.
func _top_of(mesh: Mesh, surface: int, xform: Transform3D) -> Vector3:
	var key := "top/%d/%d/%s" % [mesh.get_instance_id(), surface, xform]
	if not _spans.has(key):
		var top := Vector3(0.0, -INF, 0.0)
		for v: Vector3 in MeshArrays.of(mesh, surface)[Mesh.ARRAY_VERTEX]:
			var at := xform * v
			if at.y > top.y:
				top = at
		_spans[key] = top
	return _spans[key]


## Which of a mesh's own axes stands up the weapon once placed by `xform`.
static func _up_axis(xform: Transform3D) -> int:
	var up := xform.basis.inverse() * Vector3.UP
	var best := 0
	for a in 3:
		if absf(up[a]) > absf(up[best]):
			best = a
	return best


## How high up a melee model a point `y` meters from its pommel sits once
## folded away (`fold` as `_tech_melee` stores it on the holder).
static func fold_height(y: float, fold: Dictionary) -> float:
	var d: float = y - fold["hilt"]
	if d <= 0.0:
		return y
	var slide: float = fold["slide"]
	var keep: float = fold["keep"]
	return fold["hilt"] + (d * keep if d < slide else d - slide * (1.0 - keep))


## `model_bounds` of a melee model as it is worn, folded away.
static func folded_bounds(model: Node3D) -> AABB:
	var box := model_bounds(model)
	if not model.has_meta("fold"):
		return box
	var top := fold_height(box.end.y - model.position.y, model.get_meta("fold")) + model.position.y
	box.size.y = maxf(top - box.position.y, 0.0)
	return box


## How far up the model (its +Y, in the holder) one surface of a mesh runs.
func _surface_span(mesh: Mesh, surface: int, xform: Transform3D) -> Vector2:
	var key := "%d/%d/%s" % [mesh.get_instance_id(), surface, xform]
	if _spans.has(key):
		return _spans[key]
	var span := Vector2(INF, -INF)
	var verts: PackedVector3Array = MeshArrays.of(mesh, surface)[Mesh.ARRAY_VERTEX]
	for v in verts:
		var y := (xform * v).y
		span = Vector2(minf(span.x, y), maxf(span.y, y))
	_spans[key] = span
	return span


## Folds a melee model away (`extend` 0, how it is worn holstered) or out
## (1, how it is held), or anywhere between while it is drawn or put away.
## Only models built by `weapon_model` fold; anything else is left alone.
## Fully out or folded share materials between every copy; in between, the
## model gets its own until it settles.
func set_extend(model: Node3D, extend: float) -> void:
	if model == null:
		return
	extend = clampf(extend, 0.0, 1.0)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		for i in mesh_node.mesh.get_surface_count():
			var mat := mesh_node.get_surface_override_material(i) as ShaderMaterial
			if mat == null:
				continue
			var full: ShaderMaterial = mat.get_meta("tech_full") if mat.has_meta("tech_full") \
					else (mat if mat.has_meta("tech_fold") else null)
			if full == null:
				continue
			var folded := _folded_copy(full)
			var pick: ShaderMaterial
			if extend >= 1.0:
				pick = full
			elif extend <= 0.0:
				pick = folded
			else:
				# One part-drawn copy per surface, kept on the node and reused.
				var key := "tech_part_%d" % i
				var part: ShaderMaterial = mesh_node.get_meta(key) if mesh_node.has_meta(key) else null
				if part == null or part.get_meta("tech_full") != full:
					part = copy_shader_material(full)
					mesh_node.set_meta(key, part)
				pick = part
				pick.set_meta("tech_full", full)
				pick.set_shader_parameter("extend", extend)
			if pick != mat:
				_swap_surface(mesh_node, i, pick)


## Sets a surface's material, keeping the one it replaces and the new one
## alive as long as the mesh node (`_hold_material`).
func _swap_surface(mesh_node: MeshInstance3D, surface: int, mat: Material) -> void:
	_hold_material(mesh_node, mesh_node.get_surface_override_material(surface))
	_hold_material(mesh_node, mat)
	mesh_node.set_surface_override_material(surface, mat)


## Keeps `mat` alive as long as `mesh_node`. A material Look swaps onto a
## mesh (a folded or part-drawn blade, a storm-lit copy) can be held by
## nothing else, and the renderer reads a drawn instance's materials once
## more when it updates or frees it: a material freed first logs "Parameter
## "material" is null" (folding blades put away and freed did, every time).
## The node's metadata goes after its render instance does.
func _hold_material(mesh_node: MeshInstance3D, mat: Material) -> void:
	if mat == null:
		return
	var held: Dictionary = mesh_node.get_meta("held_materials", {})
	if held.is_empty():
		mesh_node.set_meta("held_materials", held)
	held[mat.get_instance_id()] = mat


## Which part of a melee model a pack color is: 1 for bare light metal (an
## edge or head), 0.5 for mid grey metal (a guard or fitting), 0 for anything
## colored or dark (wood, leather, wraps).
static func tech_part(color: Color) -> float:
	var saturation := maxf(color.r, maxf(color.g, color.b)) - minf(color.r, minf(color.g, color.b))
	var light := color.r * 0.299 + color.g * 0.587 + color.b * 0.114
	if saturation > 0.12 or light < 0.3:
		return 0.0
	return 1.0 if light > 0.45 else 0.5


## Which axis a flat blade is wide along (0 for X, 2 for Z), or -1 when the
## part is not flat enough to have a cutting edge.
static func edge_axis(box: AABB, length_axis := 1) -> int:
	return blade_axes(box, length_axis).x


## A flat part's axes in its mesh's own space, given the axis its length
## runs along (the one that stands up the weapon): x the axis it is wide
## along, where its cutting edges are, and y the thin one, the flat's
## normal; both -1 when it is not flat enough to have an edge. A pack model
## may lie along any axis in its own mesh, so the length is asked for, never
## assumed (assuming Y lit the whole flat of a blade lying along Z).
static func blade_axes(box: AABB, length_axis := 1) -> Vector2i:
	var across: Array[int] = []
	for a in 3:
		if a != length_axis:
			across.append(a)
	var wide := across[0] if box.size[across[0]] >= box.size[across[1]] else across[1]
	var thin := across[1] if wide == across[0] else across[0]
	if box.size[wide] <= 0.0 or box.size[thin] > box.size[wide] * 0.5:
		return Vector2i(-1, -1)
	return Vector2i(wide, thin)


## The bounds of one surface of `mesh`, in the mesh's own space.
func _surface_box(mesh: Mesh, surface: int) -> AABB:
	var key := "box/%d/%d" % [mesh.get_instance_id(), surface]
	if _spans.has(key):
		return _spans[key]
	var verts: PackedVector3Array = MeshArrays.of(mesh, surface)[Mesh.ARRAY_VERTEX]
	var box := AABB(verts[0], Vector3.ZERO) if not verts.is_empty() else mesh.get_aabb()
	for v in verts:
		box = box.expand(v)
	_spans[key] = box
	return box


func _tech_material(source: BaseMaterial3D, glow: Color, strength: float, wear: float, meters: float,
		box: AABB, retract := {}, length_axis := 1, map := "") -> ShaderMaterial:
	var key := "tech/%d/%s/%.2f/%.2f/%.4f/%s/%s/%d/%s" % [source.get_instance_id(), glow.to_html(), strength, wear, meters,
		box, retract, length_axis, map]
	if _gear_materials.has(key):
		return _gear_materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = MELEE_SHADER
	mat.set_shader_parameter("energy_color", glow)
	mat.set_shader_parameter("energy", strength)
	mat.set_shader_parameter("box_min", box.position)
	mat.set_shader_parameter("box_max", box.end)
	var axes := blade_axes(box, length_axis)
	mat.set_shader_parameter("edge_axis", axes.x)
	mat.set_shader_parameter("flat_axis", axes.y)
	mat.set_shader_parameter("length_axis", length_axis)
	mat.set_shader_parameter("unit", 1.0 / maxf(meters, 0.0001))
	mat.set_shader_parameter("part", tech_part(source.albedo_color))
	mat.set_shader_parameter("detail_map", load(GUN_DETAIL))
	mat.set_shader_parameter("wear", wear)
	mat.set_shader_parameter("grime", wear)
	if map != "":
		mat.set_shader_parameter("mapped", true)
		mat.set_shader_parameter("wear_map", load(map))
	_bind_storm(mat)
	if not retract.is_empty():
		mat.set_shader_parameter("fold_origin", retract["origin"])
		mat.set_shader_parameter("fold_axis", retract["axis"])
		mat.set_shader_parameter("fold_slide", retract["slide"])
		mat.set_shader_parameter("fold_keep", retract["keep"])
		mat.set_shader_parameter("extend", 1.0)
		# The copy worn holstered, folded away; `set_extend` swaps between them.
		mat.set_meta("tech_fold", true)
		_folded_copy(mat)
	_gear_materials[key] = mat
	return mat


## The uniforms each shader declares, by its code (no renderer asked):
## [code length, names].
static var _uniforms := {}
static var _uniform_regex: RegEx
static var _include_regex: RegEx


## A copy of `mat` as `duplicate()` makes it (shader, priority, next pass,
## every parameter set on it, its metadata), without the property list
## `duplicate()` reads, which asks the renderer for the shader's uniforms
## and their defaults and so waits on it (every frame under a separate
## render thread). A parameter never set keeps the shader's default, as it
## would in a duplicate.
static func copy_shader_material(mat: ShaderMaterial) -> ShaderMaterial:
	var copy := ShaderMaterial.new()
	copy.shader = mat.shader
	copy.render_priority = mat.render_priority
	copy.next_pass = mat.next_pass
	for param: String in _uniform_names(mat.shader):
		var value: Variant = mat.get_shader_parameter(param)
		if value != null:
			copy.set_shader_parameter(param, value)
	for key: StringName in mat.get_meta_list():
		copy.set_meta(key, mat.get_meta(key))
	return copy


static func _uniform_names(shader: Shader) -> PackedStringArray:
	if shader == null:
		return PackedStringArray()
	var code := shader.code
	var known: Variant = _uniforms.get(shader.get_instance_id())
	if known != null and int(known[0]) == code.length():
		return known[1]
	var names := PackedStringArray()
	_read_uniforms(code, names, PackedStringArray())
	_uniforms[shader.get_instance_id()] = [code.length(), names]
	return names


## Adds the uniforms `code` declares to `names`, those of the files it
## includes too (`read` are the ones gone through).
static func _read_uniforms(code: String, names: PackedStringArray, read: PackedStringArray) -> void:
	if _uniform_regex == null:
		_uniform_regex = RegEx.create_from_string("(?m)^[ \\t]*uniform\\s+(?:(?:lowp|mediump|highp)\\s+)?\\w+\\s+(\\w+)")
		_include_regex = RegEx.create_from_string("(?m)^[ \\t]*#include\\s+\"([^\"]+)\"")
	for found in _uniform_regex.search_all(code):
		names.append(found.get_string(1))
	for found in _include_regex.search_all(code):
		var path := found.get_string(1)
		if path in read:
			continue
		read.append(path)
		var file := load(path) as ShaderInclude
		if file != null:
			_read_uniforms(file.code, names, read)


## The folded copy of the drawn-out material `full` (one marked "tech_fold"),
## made the first time it is asked for. Every drawn-out material has one,
## including copies of it (a storm-lit one, `_pop_storm`), so `set_extend`
## can always fold what it is given.
func _folded_copy(full: ShaderMaterial) -> ShaderMaterial:
	var id := full.get_instance_id()
	var known: WeakRef = _folded.get(id)
	var folded: ShaderMaterial = known.get_ref() if known != null else null
	if folded == null:
		folded = copy_shader_material(full)
		folded.set_shader_parameter("extend", 0.0)
		folded.set_meta("tech_full", full)
		_folded[id] = weakref(folded)
	return folded


## No pack has a spear, so it is built here: a dark shaft, alloy collars
## and a long leaf head, standing along +Y like the pack models.
func _spear_model(length: float, grip: float, glow: Color, strength: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Model"
	var model := Node3D.new()
	model.name = "Spear"
	holder.add_child(model)
	var shaft := StandardMaterial3D.new()
	shaft.albedo_color = Color(0.2, 0.2, 0.22)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.62, 0.63, 0.66)
	steel.metallic = 0.9
	steel.roughness = 0.35
	var wrap := StandardMaterial3D.new()
	wrap.albedo_color = Color(0.12, 0.11, 0.1)
	wrap.roughness = 0.95
	var head_len := 0.34
	var shaft_len := length - head_len
	_spear_part(model, _cylinder(0.018, shaft_len), Vector3(0, shaft_len * 0.5, 0), shaft)
	_spear_part(model, _cylinder(0.024, 0.3), Vector3(0, grip, 0), wrap)
	_spear_part(model, _cylinder(0.022, 0.06), Vector3(0, 0.03, 0), steel)
	_spear_part(model, _cylinder(0.026, 0.07), Vector3(0, shaft_len - 0.02, 0), steel)
	# The head: a flattened double cone, widest a third of the way up.
	var lower := CylinderMesh.new()
	lower.top_radius = 0.055
	lower.bottom_radius = 0.02
	lower.height = head_len * 0.3
	_spear_part(model, lower, Vector3(0, shaft_len + head_len * 0.15, 0), steel, Vector3(1, 1, 0.3))
	var upper := CylinderMesh.new()
	upper.top_radius = 0.0
	upper.bottom_radius = 0.055
	upper.height = head_len * 0.7
	_spear_part(model, upper, Vector3(0, shaft_len + head_len * 0.65, 0), steel, Vector3(1, 1, 0.3))
	# Holstered, the shaft above the butt collar slides into itself and
	# carries the head down with it.
	_tech_melee(holder, glow, strength, 0.3, {"hilt": 0.2, "slide": shaft_len - 0.3, "keep": 0.2})
	holder.position.y = -grip
	return holder


func _cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	return mesh


func _spear_part(model: Node3D, mesh: PrimitiveMesh, at: Vector3, mat: Material, scale := Vector3.ONE) -> void:
	var part := MeshInstance3D.new()
	mesh.material = mat
	part.mesh = mesh
	part.position = at
	part.scale = scale
	model.add_child(part)


## How far a melee weapon reaches past the hand that grips it, in meters.
func blade_reach(weapon: Weapon) -> float:
	var pick := _melee_pick(weapon)
	return maxf(float(pick[2]) - float(pick[3]), 0.1)


## How `weapon` is held ready in one hand (see `MELEE_MODELS`).
func ready_hold(weapon: Weapon) -> String:
	return _melee_pick(weapon)[5]


func _melee_pick(weapon: Weapon) -> Array:
	for entry: Array in MELEE_MODELS:
		if weapon.item_id != "" and ItemDB.has_tag(weapon.item_id, entry[0]):
			return entry
	return DEFAULT_MELEE


## True when the weapon is held with both hands: the item's "two_handed"
## tag (`MeleeWeapon.is_two_handed_id`), the same flag gameplay reads.
## The one place a view asks; the grip and the sling follow it.
func is_two_handed(weapon: Weapon) -> bool:
	return weapon is MeleeWeapon and MeleeWeapon.is_two_handed_id(weapon.item_id)


## True when a two-handed weapon is carried across the body (a hammer, a
## spear, an axe in both hands): every two-hander but one held at the hilt
## like a katana (`MELEE_MODELS` hold "katana"), which keeps its own ready
## hold and cuts with the off hand under the weapon hand.
func is_carried(weapon: Weapon) -> bool:
	return is_two_handed(weapon) and ready_hold(weapon) != "katana"


## Fallback when a melee model is missing: greybox parts keep their shape and get metal and a hot edge.
func restyle_melee(visual: Node3D) -> void:
	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		var source := mesh_node.mesh.surface_get_material(0) as StandardMaterial3D if mesh_node.mesh else null
		if source == null:
			continue
		var mat := source.duplicate() as StandardMaterial3D
		if mat.emission_enabled:
			mat.emission_energy_multiplier = 1.5
			mat.albedo_color = mat.albedo_color * 0.25
		else:
			mat.metallic = 0.9
			mat.roughness = 0.35
			mat.albedo_color = mat.albedo_color * 0.7
		mesh_node.material_override = mat


func _dress_cache(cache: LootContainer) -> void:
	if not is_instance_valid(cache) or cache.has_node("Crate"):
		return
	var marker: MeshInstance3D = null
	for child in cache.get_children():
		if child is MeshInstance3D:
			marker = child
			break
	if marker == null:
		return
	var box := marker.mesh as BoxMesh
	var size := box.size if box else Vector3(1, 0.8, 0.8)
	if cache.is_rack():
		_dress_power_rack(cache, marker, size)
		return
	if cache.pile:
		_dress_pile(cache, marker, size)
		return
	var file := "Backpack.glb" if cache.is_bag else "Lootbox.glb"
	if cache.label == LootContainer.AMMO_LABEL:
		file = "debris/litter_ammo.glb"  # The scanned ammo can the maps' litter uses.
	var crate := prop(file, maxf(size.x, size.z) * (0.9 if cache.is_bag else 1.15), 0.7)
	crate.name = "Crate"
	cache.add_child(crate)
	# The game colors the marker mesh by the best item inside. Keep that signal
	# as a glowing band around the crate rather than a whole glowing box.
	var band := BoxMesh.new()
	band.size = Vector3(size.x * 1.08, 0.05, size.z * 1.08)
	marker.mesh = band
	marker.position.y = size.y * (0.2 if cache.is_bag else 0.55)
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if cache.label == LootContainer.AMMO_LABEL:
		# An ammo can is a small map prop: drawn out to the distance for
		# its size and casting no sun shadow, like the litter it matches.
		_limit_draw_distance(cache)


## A salvage crate (`SalvageCrate`, DESIGN.md "The Dune Sea"): a dented
## sand-coloured freight box with dark steel corner posts and bands and an
## ochre stripe, so it reads apart from a cache. Built of still pieces, one
## mesh a material (`merge_pieces`). View only.
func _dress_salvage_crate(crate: SalvageCrate) -> void:
	if not is_instance_valid(crate) or crate.has_node("Freight"):
		return
	var body := crate.get_node_or_null("Body") as MeshInstance3D
	if body == null:
		return
	var size := SalvageCrate.SIZE
	var shell := surface("metal", {"tint": Color(0.72, 0.62, 0.46), "grime": 0.8, "scale": 0.6})
	var steel := surface("metal", {"tint": Color(0.25, 0.25, 0.26), "grime": 0.6, "scale": 0.6})
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.85, 0.55, 0.15)
	stripe.roughness = 0.7
	(body.mesh as BoxMesh).material = shell
	var freight := Node3D.new()
	freight.name = "Freight"
	var pieces: Array = []
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			pieces.append([Vector3(0.07, size.y + 0.02, 0.07), Vector3(sx * (size.x * 0.5 - 0.02), 0, sz * (size.z * 0.5 - 0.02)), steel])
	for bx: float in [-0.28, 0.28]:
		pieces.append([Vector3(0.06, size.y + 0.015, size.z + 0.015), Vector3(bx, 0, 0), steel])
	pieces.append([Vector3(size.x * 0.5, 0.07, size.z + 0.012), Vector3(0, size.y * 0.18, 0), stripe])
	pieces.append([Vector3(0.3, 0.05, 0.08), Vector3(0, size.y * 0.5 + 0.03, 0), steel])
	for piece: Array in pieces:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = piece[0]
		box.material = piece[2]
		mesh.mesh = box
		mesh.position = piece[1]
		freight.add_child(mesh)
	crate.add_child(freight)
	merge_pieces(freight)


## A scrip pile (DESIGN.md "Scrip piles"): a swarm of glowing amber chits
## hovering over the spot (`ScripCoins`, which bursts them out of a fresh
## kill and streams them into whoever takes it) with a short column of
## light over it, so a fresh kill draws eyes; a bounty's swarm is bigger,
## redder and taller. The game's marker stays as a band round it in the
## bonus item's rarity. View only.
func _dress_pile(pile: LootContainer, marker: MeshInstance3D, size: Vector3) -> void:
	var heap := Node3D.new()
	heap.name = "Crate"
	pile.add_child(heap)
	var hot := pile.bounty > 0
	var color := LootContainer.PILE_BOUNTY_COLOR if hot else LootContainer.PILE_COLOR
	var column := MeshInstance3D.new()
	var beam := CylinderMesh.new()
	beam.top_radius = 0.03
	beam.bottom_radius = 0.09 if hot else 0.06
	beam.height = 6.0 if hot else 3.5
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(color.r, color.g, color.b, 0.4 if hot else 0.28)
	beam.material = glow
	column.mesh = beam
	column.position.y = 0.2 + beam.height * 0.5
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	heap.add_child(column)
	if hot:
		# Only a bounty's heap casts light: the war leaves many piles, and a
		# lamp each would cost the frame.
		var light := lamp(color, 1.6, 4.0)
		light.position.y = 0.6
		heap.add_child(light)
	heap.visible = pile.scrip > 0
	if pile.scrip > 0 and pile.get_parent() != null:
		# A pile that drops while the world runs bursts out of the body; one
		# already lying there when you arrive is simply hovering.
		var raid := Raid.of(pile)
		var fresh := raid != null and raid.clock > pile_burst_after
		ScripCoins.make(pile, pile.get_parent(), fresh, heap)
	var band := BoxMesh.new()
	band.size = Vector3(size.x * 0.5, 0.04, size.z * 0.5)
	marker.mesh = band
	marker.position.y = 0.03
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A power rack: an armoured weapon stand with glowing clamps and a thin
## light column, so a power weapon can be spotted across the field. The
## game's marker (coloured by what is inside) stays as the glowing cradle.
func _dress_power_rack(rack: LootContainer, marker: MeshInstance3D, size: Vector3) -> void:
	var frame := Node3D.new()
	frame.name = "Crate"
	rack.add_child(frame)
	var steel := _power_mat(Color(0.24, 0.26, 0.31), 0.5, 0.45)
	var cyan := Color(0.35, 0.95, 1.0)
	var lit := _power_mat(cyan, 0.0, 0.4, cyan, 1.6)
	_power_box(frame, Vector3(size.x * 1.2, 0.12, size.z * 1.0), Vector3(0, 0.06, 0), steel)
	for side in [-1.0, 1.0]:
		_power_box(frame, Vector3(0.1, 1.3, 0.1), Vector3(size.x * 0.5 * side, 0.7, 0), steel)
		_power_box(frame, Vector3(0.14, 0.06, 0.3), Vector3(size.x * 0.5 * side, 1.05, 0), lit)
	_power_box(frame, Vector3(size.x * 1.05, 0.06, 0.06), Vector3(0, 1.36, 0), lit)
	var column := MeshInstance3D.new()
	var beam := CylinderMesh.new()
	beam.top_radius = 0.04
	beam.bottom_radius = 0.04
	beam.height = 9.0
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(cyan.r, cyan.g, cyan.b, 0.35)
	beam.material = glow
	column.mesh = beam
	column.position.y = 1.4 + beam.height * 0.5
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.add_child(column)
	var light := lamp(cyan, 1.5, 6.0)
	light.position.y = 1.2
	frame.add_child(light)
	# The marker becomes the cradle the weapon rests in.
	var cradle := BoxMesh.new()
	cradle.size = Vector3(size.x * 0.9, 0.08, 0.22)
	marker.mesh = cradle
	marker.position.y = 0.9
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A depot as an uplink station: a plated pad with a lit green rim (the bank
## area, so you can see where to stand), lamp posts at its corners, a
## terminal at the back with a lit screen that says what it does, and a mast
## with a slow green beacon and a faint uplink beam you find it by from far.
func _dress_depot(zone: Depot) -> void:
	if not is_instance_valid(zone) or zone.has_meta("dressed"):
		return
	zone.set_meta("dressed", true)
	var green := Color(0.3, 1.0, 0.55)
	var floor_y := -zone.size.y * 0.5
	var pad := zone.get_node_or_null("Pad") as MeshInstance3D
	if pad != null:
		pad.material_override = surface("panels", {"tint": Color(0.42, 0.44, 0.43), "scale": 0.35, "grime": 0.5})
	var rim := StandardMaterial3D.new()
	rim.albedo_color = green * 0.3
	rim.emission_enabled = true
	rim.emission = green
	rim.emission_energy_multiplier = 0.9
	var steel := surface("metal", {"tint": Color(0.36, 0.38, 0.37), "scale": 0.5, "grime": 0.6})
	var station := Node3D.new()
	station.name = "Station"
	station.set_meta("walk_through", "the pad's lit rim and slim corner lamps")
	zone.add_child(station)
	# The rim: a lit strip just inside each edge of the pad, so the bank
	# area's edge reads from any side.
	var half := Vector2(zone.size.x, zone.size.z) * 0.5 - Vector2(0.25, 0.25)
	for edge in 4:
		var along_x := edge < 2
		var strip := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(half.x * 2.0, 0.04, 0.16) if along_x else Vector3(0.16, 0.04, half.y * 2.0)
		bar.material = rim
		strip.mesh = bar
		var side := 1.0 if edge % 2 == 0 else -1.0
		strip.position = Vector3(0, floor_y + 0.12, side * half.y) if along_x else Vector3(side * half.x, floor_y + 0.12, 0)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		station.add_child(strip)
	# Short posts at the corners, each with a green lamp on top.
	for corner in 4:
		var at := Vector3((1.0 if corner % 2 == 0 else -1.0) * half.x, floor_y, (1.0 if corner < 2 else -1.0) * half.y)
		var post := MeshInstance3D.new()
		var pole := BoxMesh.new()
		pole.size = Vector3(0.22, 1.0, 0.22)
		pole.material = trim("hazard")
		post.mesh = pole
		post.position = at + Vector3(0, 0.5, 0)
		station.add_child(post)
		var cap := MeshInstance3D.new()
		var lens := BoxMesh.new()
		lens.size = Vector3(0.26, 0.14, 0.26)
		lens.material = rim
		cap.mesh = lens
		cap.position = at + Vector3(0, 1.07, 0)
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		station.add_child(cap)
	var light := lamp(green, 0.7, 8.0)
	light.position.y = floor_y + 3.0
	station.add_child(light)

	var terminal := zone.get_node_or_null("Terminal") as Node3D
	if terminal == null:
		merge_pieces(station, true)
		return
	var body := terminal.get_node_or_null("Body") as MeshInstance3D
	var size := Depot.TERMINAL_SIZE
	if body != null:
		body.material_override = steel
	# A hazard band round its foot, and a hood over the screen.
	var band := MeshInstance3D.new()
	var foot := BoxMesh.new()
	foot.size = Vector3(size.x + 0.06, 0.22, size.z + 0.06)
	foot.material = trim("hazard")
	band.mesh = foot
	band.position.y = 0.11
	terminal.add_child(band)
	# The screen leans back on the face toward the pad (local -Z).
	var screen_at := Vector3(0, size.y * 0.72, -size.z * 0.5 - 0.02)
	var screen := MeshInstance3D.new()
	var glass := BoxMesh.new()
	glass.size = Vector3(size.x * 0.82, 0.62, 0.05)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.02, 0.08, 0.05)
	glow.emission_enabled = true
	glow.emission = green * 0.55
	glow.emission_energy_multiplier = 1.2
	glow.roughness = 0.15
	glass.material = glow
	screen.mesh = glass
	screen.position = screen_at
	screen.rotation.x = deg_to_rad(-14.0)
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terminal.add_child(screen)
	var hood := MeshInstance3D.new()
	var lid := BoxMesh.new()
	lid.size = Vector3(size.x * 0.92, 0.06, 0.32)
	lid.material = steel
	hood.mesh = lid
	hood.position = Vector3(0, size.y * 0.72 + 0.36, -size.z * 0.5 - 0.12)
	terminal.add_child(hood)
	# The words sit on the glass, so they lean with it.
	var label := Label3D.new()
	label.text = "DEPOT UPLINK\nstand on the pad to send\nyour pack home"
	label.font_size = 30
	label.pixel_size = 0.004
	label.outline_size = 0
	label.modulate = Color(0.75, 1.0, 0.82)
	label.double_sided = false
	label.position = Vector3(0, 0, -0.035)
	label.rotation.y = PI
	screen.add_child(label)
	# A row of status lamps under the screen, and vents down each side.
	for k in 4:
		var led := MeshInstance3D.new()
		var dot := BoxMesh.new()
		dot.size = Vector3(0.1, 0.06, 0.03)
		dot.material = rim if k < 3 else trim("orange")
		led.mesh = dot
		led.position = Vector3(-0.3 + k * 0.2, size.y * 0.42, -size.z * 0.5 - 0.015)
		led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		terminal.add_child(led)
	for side: float in [-1.0, 1.0]:
		for k in 4:
			var vent := MeshInstance3D.new()
			var slat := BoxMesh.new()
			slat.size = Vector3(0.03, 0.05, size.z * 0.7)
			slat.material = trim("rut")
			vent.mesh = slat
			vent.position = Vector3(side * (size.x * 0.5 + 0.015), 0.5 + k * 0.12, 0)
			terminal.add_child(vent)
	# The mast's beacon, pulsing slowly, and a faint beam up from it.
	var mast := terminal.get_node_or_null("Mast") as MeshInstance3D
	if mast == null:
		merge_pieces(station, true)
		merge_pieces(terminal, true)
		return
	mast.material_override = steel
	var top := mast.position + Vector3(0, Depot.MAST_HEIGHT * 0.5, 0)
	for rung in 3:
		var dish := MeshInstance3D.new()
		var arm := BoxMesh.new()
		arm.size = Vector3(0.7 - rung * 0.15, 0.06, 0.06)
		arm.material = steel
		dish.mesh = arm
		dish.position = top - Vector3(0, 1.0 + rung * 0.9, 0)
		dish.rotation.y = rung * 0.9
		terminal.add_child(dish)
	var beacon := MeshInstance3D.new()
	var bulb := SphereMesh.new()
	bulb.radius = 0.22
	bulb.height = 0.44
	var bright := StandardMaterial3D.new()
	bright.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bright.albedo_color = Color(0.6, 1.0, 0.75)
	bright.disable_fog = true
	bulb.material = bright
	beacon.mesh = bulb
	beacon.position = top + Vector3(0, 0.15, 0)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terminal.add_child(beacon)
	var beacon_light := lamp(green, 2.0, 12.0)
	beacon_light.position = beacon.position
	terminal.add_child(beacon_light)
	var pulse := beacon_light.create_tween().set_loops()
	pulse.tween_property(beacon_light, "light_energy", 0.4, 1.1).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(beacon_light, "light_energy", 2.0, 1.1).set_trans(Tween.TRANS_SINE)
	var beam := MeshInstance3D.new()
	var column := CylinderMesh.new()
	column.top_radius = 0.05
	column.bottom_radius = 0.12
	column.height = 60.0
	column.radial_segments = 8
	column.rings = 1
	var faint := StandardMaterial3D.new()
	faint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	faint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	faint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	faint.albedo_color = Color(0.3, 1.0, 0.55, 0.22)
	faint.cull_mode = BaseMaterial3D.CULL_DISABLED
	column.material = faint
	beam.mesh = column
	beam.position = beacon.position + Vector3(0, column.height * 0.5 + 0.2, 0)
	beam.set_meta("walk_through", "a beam of light")
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terminal.add_child(beam)
	# Thirty-odd boxes a depot: one mesh per material (the named body and
	# mast, the screen with its words and the lights stay apart).
	merge_pieces(station, true)
	merge_pieces(terminal, true)


## Something on show (a home base display): a node with the meta
## "display_item" (an item id) and a "Model" child holding its greybox shape.
## Weapons get their real model, laid out the way the greybox one was;
## vehicles get the worn paint they have in a raid. One that will never be
## picked up or moved (a shop's goods, the meta "still": how far it is
## drawn, 0 for as far as the map draws it; "still_shadow" for one big
## enough to cast a shadow) is then baked (`bake_still`), and with the meta
## "still_near" (metres) is drawn in full only that close, past it as one
## light copy in one draw (`_far_still`). A "form" (`ShowForm`'s spec) shows
## a dummy dressed in it instead of the item, and a "piece" ([file,
## surfaces], `base_kit`) one of the base kit's models.
##
## While decoration is spread (`spread_dressing`) the heavy half (building what
## a dummy wears, posing, merging and simplifying: plain arrays) runs off the
## frame, several displays side by side, and what is made of it waits its
## turn like any step. The lane waits for them. Else it is all done at once.
func _dress_display(display: Node3D) -> void:
	if not is_instance_valid(display):
		return
	var spread := spread_dressing or display.has_meta("dress_spread")
	if not display.has_meta("form"):
		_dress_shown(display, spread)
		return
	_forming += 1
	await _dress_shown(display, spread)
	_forming -= 1
	if _forming == 0:
		ShowForm.let_go()


## How many dummies are being dressed just now: the bodies they are made from
## are let go with the last of them (`ShowForm.let_go`).
var _forming := 0


## Waits, the frames going on, until the workers are done with the worn
## surfaces under `model` (`GearShapes.Unfinished`); then for its turn. False
## if it went meanwhile.
func _worn_ready(model: Variant) -> bool:
	var placed := _placed(model)
	_off_frame += 1
	while is_instance_valid(model) and not GearShapes.ready(model):
		await get_tree().process_frame
	_off_frame -= 1
	await _turn()
	return _still_there(model, placed)


## Has the workers build the worn gear `recipes` name ([key, what builds it]
## each: `ActorSkin.frame_recipes` and its like) and waits until it is all
## there to be hung up, the frames going on; then for its turn. At once if not
## `spread`: each piece is then built as it is asked for. False if `node` went
## meanwhile.
func gear_ready(node: Variant, recipes: Array, spread := spread_dressing) -> bool:
	if not spread:
		return true
	var placed := _placed(node)
	_off_frame += 1
	while is_instance_valid(node):
		var there := true
		for recipe: Array in recipes:
			there = GearShapes.prepare(recipe[0], recipe[1]) and there
		if there:
			break
		await get_tree().process_frame
	_off_frame -= 1
	await _turn()
	return _still_there(node, placed)


## Waits its turn (`_turn`) if `spread`; false if `node` went meanwhile.
func rest(node: Variant, spread: bool) -> bool:
	var placed := _placed(node)
	if spread:
		await _turn()
	return _still_there(node, placed)


func _dress_shown(display: Node3D, spread: bool) -> void:
	await _dress_display_model(display, spread)
	if not is_instance_valid(display) or not display.has_meta("still"):
		return
	var model := display.get_node_or_null("Model") as Node3D
	if model == null:
		return
	var reach := float(display.get_meta("still"))
	var shadows := bool(display.get_meta("still_shadow", false))
	# Worn gear's surface is on a worker still: baking it now would wait.
	if spread and not await _worn_ready(model):
		return
	var plan := _still_plan(model, shadows)
	var joined: Variant = await off_thread(model, _still_arrays.bind(plan), spread)
	if joined == null:
		return
	_put_still(model, plan, joined, reach, shadows)
	if display.has_meta("still_near"):
		if not await rest(model, spread):
			return
		await _far_still(model, float(display.get_meta("still_near")), reach,
				float(display.get_meta("still_detail", FAR_STILL_DETAIL)), spread)
	if is_instance_valid(display) and display.has_meta("copies"):
		_copy_still(model, display.get_meta("copies"))


## Triangles a far copy (`_far_still`) keeps for each metre the thing is
## long (a display's meta "still_detail" asks for more), and the most and fewest it keeps.
const FAR_STILL_DETAIL := 900.0
const FAR_STILL_LIMITS := Vector2(700, 2200)
## Anything lighter than this is drawn as it is at any distance.
const FAR_STILL_LEAST := 2000
## A baked piece this heavy gets steps of its own close by (`_steps`).
const STEP_LEAST := 500
static var _far_still_mat: StandardMaterial3D


## Gives a baked display (`bake_still`) a light copy for far off: every
## piece merged into one mesh coloured in its vertices, simplified, drawn
## from `near` metres out to `reach` where the full ones stop. A rifle of
## 12,000 triangles in four materials is one draw of 800 across the street.
## Both keep these distances whatever the View distance setting
## (`OWN_LODS`), so there is never a gap between them. View only.
func _far_still(model: Node3D, near: float, reach: float, detail := FAR_STILL_DETAIL, spread := false) -> void:
	if model == null or not model.is_inside_tree():
		return
	var pieces: Array[MeshInstance3D] = []
	var plans := []
	var box := AABB()
	var full := 0
	for found in model.find_children("*", "MeshInstance3D", true, false):
		var piece := found as MeshInstance3D
		if piece.mesh == null or not piece.visible:
			continue
		var own := _relative(model, piece) * piece.get_aabb()
		box = own if pieces.is_empty() else box.merge(own)
		pieces.append(piece)
		plans.append(_step_plan(piece.mesh as ArrayMesh) if piece.mesh is ArrayMesh else [])
		for s in piece.mesh.get_surface_count():
			var arrays := MeshArrays.of(piece.mesh, s)
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			full += (index.size() if index is PackedInt32Array and not index.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	if full < FAR_STILL_LEAST:
		return
	var baker := PoseBaker.new()
	baker.metal_dark = 0.6
	# What `PoseBaker.snapshot` would gather, its colours (the slow part,
	# worked out vertex by vertex) left to the other thread.
	var parts := []
	var painted: Array[Material] = []
	for piece in pieces:
		var place := _relative(model, piece)
		for s in piece.mesh.get_surface_count():
			var mat := piece.get_active_material(s)
			var painted_with: Texture2D = null
			if mat is BaseMaterial3D:
				painted_with = (mat as BaseMaterial3D).albedo_texture
			elif mat is ShaderMaterial:
				painted_with = (mat as ShaderMaterial).get_shader_parameter("base_tex") as Texture2D
			# One with a file is read from that, on the other thread.
			if not painted_with is CompressedTexture2D:
				PoseBaker._image(painted_with)
			parts.append([MeshArrays.of(piece.mesh, s), null, place, null])
			painted.append(mat)
	var most := int(clampf(box.get_longest_axis_size() * detail, FAR_STILL_LIMITS.x, FAR_STILL_LIMITS.y * detail / FAR_STILL_DETAIL))
	var made: Variant = await off_thread(model, func() -> Array:
		var key := [most, _painted_alike(baker, parts, painted)]
		var light: Variant = _simplified.known(key)
		if light == null:
			for i in parts.size():
				parts[i][3] = baker._colours(painted[i], parts[i][0])
			light = _light_arrays(PoseBaker.build(parts), most)
			_simplified.keep(key, light)
		return [light, plans.map(_steps)], spread)
	baker.free()
	if made == null:
		return
	for i in pieces.size():
		var piece := pieces[i]
		if made[1][i] != null:
			piece.mesh = (made[1][i] as ImporterMesh).get_mesh()
		piece.visibility_range_end = near
		piece.visibility_range_end_margin = 0.0
		piece.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		piece.set_meta(OWN_LODS, true)
	var far := MeshInstance3D.new()
	far.name = "StillFar"
	far.mesh = _light_mesh(made[0])
	far.cast_shadow = pieces[0].cast_shadow
	far.visibility_range_begin = near
	far.visibility_range_end = reach
	far.visibility_range_end_margin = reach * 0.1
	far.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	far.set_meta(OWN_LODS, true)
	model.add_child(far)
	# All of it is measured from one middle, or a piece off to a side would
	# go before the copy came.
	for piece in pieces:
		piece.custom_aabb = _relative(model, piece).affine_inverse() * box
	far.custom_aabb = box


## What goods on show were simplified to (`_far_still`, `_steps`), by what
## went in: a place shows the same ones every visit, and simplifying the
## Concourse's again held the lane for a second. Their far copies are kept
## and which triangles each step leaves, some 10 MB: no mesh and no picture.
static var _simplified := MeshArrays.Kept.new()


## The same for `parts` (`PoseBaker.build`) of the same shapes, placed alike
## and `painted` alike, going by the colours of a few points of each. Runs on
## any thread.
static func _painted_alike(baker: PoseBaker, parts: Array, painted: Array[Material]) -> Array:
	var out := []
	for i in parts.size():
		var arrays: Array = parts[i][0]
		var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var some := PackedInt32Array(range(0, count, maxi(1, count / 32)))
		out.append([MeshArrays.alike(arrays), parts[i][2], hash(baker._colours(painted[i], MeshArrays.picked(arrays, some)))])
	return out


## What `_steps` needs of a baked piece's mesh, a surface at a time: its
## arrays, material and format. Empty for one too light to need steps.
static func _step_plan(mesh: ArrayMesh) -> Array:
	var plan := []
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return []
		var arrays := MeshArrays.of(mesh, s)
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		if not index is PackedInt32Array or (index as PackedInt32Array).size() / 3 < STEP_LEAST:
			return []
		var customs := 0
		for c in 4:
			customs |= mesh.surface_get_format(s) & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
					+ c * Mesh.ARRAY_FORMAT_CUSTOM_BITS))
		plan.append([arrays, mesh.surface_get_material(s), customs])
	return plan


## A baked piece's mesh with the level-of-detail steps an imported model
## has, which the renderer picks from by its size on screen: a dummy's armor
## of 30,000 triangles needs a fraction of them from the shop's door. Null
## for an empty plan. Runs on any thread.
static func _steps(plan: Array) -> ImporterMesh:
	if plan.is_empty():
		return null
	var keys := plan.map(func(surface: Array) -> Array: return MeshArrays.alike(surface[0]))
	var known := keys.map(func(key: Array) -> Variant: return _simplified.known(key))
	var fresh := known.has(null)
	var importer := ImporterMesh.new()
	for s in plan.size():
		var surface: Array = plan[s]
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, surface[0], [], {} if fresh else known[s], surface[1], "", surface[2])
	if fresh:
		importer.generate_lods(60.0, 25.0, [])
		for s in plan.size():
			var steps := {}
			for l in importer.get_surface_lod_count(s):
				steps[importer.get_surface_lod_size(s, l)] = importer.get_surface_lod_indices(s, l)
			_simplified.keep(keys[s], steps)
	return importer


## `arrays` (coloured in its vertices) cut to about `most` triangles, or as
## near as it simplifies to well. Runs on any thread.
static func _light_arrays(arrays: Array, most: int) -> Array:
	if (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 <= most:
		return arrays
	var light := arrays.duplicate()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, 0.0, [])
	for l in importer.get_surface_lod_count(0):
		var fewer := importer.get_surface_lod_indices(0, l)
		var had := (light[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		# The last steps come in leaps, where a dummy loses its head: rather a
		# little over than far under.
		if fewer.size() / 3 < most * 0.35 and had < most * 2.5:
			break
		light[Mesh.ARRAY_INDEX] = fewer
		if fewer.size() / 3 <= most:
			break
	return _used_only(light)


static func _light_mesh(light: Array) -> ArrayMesh:
	if _far_still_mat == null:
		_far_still_mat = StandardMaterial3D.new()
		_far_still_mat.vertex_color_use_as_albedo = true
		_far_still_mat.vertex_color_is_srgb = true
		_far_still_mat.roughness = 0.6
		_far_still_mat.metallic = 0.1
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, light)
	mesh.surface_set_material(0, _far_still_mat)
	MeshArrays.keep(mesh, 0, light)
	return mesh


## `arrays` (points, normals, colours) with only the points its triangles use.
static func _used_only(arrays: Array) -> Array:
	var moved := {}
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		if not moved.has(i):
			moved[i] = verts.size()
			verts.append(arrays[Mesh.ARRAY_VERTEX][i])
			normals.append(arrays[Mesh.ARRAY_NORMAL][i])
			colors.append(arrays[Mesh.ARRAY_COLOR][i])
		index.append(moved[i])
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_INDEX] = index
	return out


## A baked display put out many times over (the meta "copies": where each
## stands, in the display's own space): one MultiMesh a material in place of
## its one copy, so a rack of ten rifles draws like one.
static func _copy_still(model: Node3D, places: Array) -> void:
	if model == null:
		return
	var box := AABB()
	for i in places.size():
		for found in model.find_children("*", "MeshInstance3D", false, false):
			var one: AABB = (places[i] as Transform3D) * (found as MeshInstance3D).get_aabb()
			box = one if box.size == Vector3.ZERO else box.merge(one)
	for found in model.find_children("Still*", "MeshInstance3D", false, false):
		var piece := found as MeshInstance3D
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = piece.mesh
		many.instance_count = places.size()
		for i in places.size():
			many.set_instance_transform(i, places[i])
		var node := MultiMeshInstance3D.new()
		node.name = "Copies"
		node.multimesh = many
		node.cast_shadow = piece.cast_shadow
		node.visibility_range_begin = piece.visibility_range_begin
		node.visibility_range_end = piece.visibility_range_end
		node.visibility_range_end_margin = piece.visibility_range_end_margin
		node.visibility_range_fade_mode = piece.visibility_range_fade_mode
		if piece.has_meta(OWN_LODS):
			node.set_meta(OWN_LODS, true)
			node.custom_aabb = box
		model.remove_child(piece)
		piece.free()
		model.add_child(node, true)


func _dress_display_model(display: Node3D, spread := false) -> void:
	var model := display.get_node_or_null("Model") as Node3D
	if model == null or model.has_meta("dressed"):
		return
	var id: String = display.get_meta("display_item")
	if display.has_meta("form") or display.has_meta("piece"):
		model.set_meta("dressed", true)
		for child in model.get_children():
			child.free()
		var made: Node3D = null
		if display.has_meta("form"):
			made = await ShowForm.build(self, display.get_meta("form"), display, spread)
		else:
			var piece: Array = display.get_meta("piece")
			made = base_kit(piece[0], piece[1])
		if made != null:
			model.add_child(made)
		return
	if display.has_meta("still") and (ItemDB.has_tag(id, "helmet") or ItemDB.has_tag(id, "backpack")):
		# On a shop's shelf or hook, front to the room.
		model.set_meta("dressed", true)
		var helmet := ItemDB.has_tag(id, "helmet")
		var size := int(ItemDB.item_stats(id).get("pack_size", 1))
		var style: Dictionary = ActorSkin.FRAME_STYLES["trooper"]
		if not await gear_ready(display, [ShowForm.helmet_recipe(id, ShowForm.HELMET_SIZE * 1.15)] if helmet
				else PackModel.recipes(size, "", style).values(), spread):
			return
		var gear: Node3D = ShowForm.helmet_model(id, ShowForm.HELMET_SIZE * 1.15) if helmet else PackModel.display(size, style)
		gear.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * gear.transform
		model.add_child(gear)
		return
	var weapon: Weapon = null
	if ItemDB.has_tag(id, "firearm"):
		weapon = Gun.new()
	elif ItemDB.has_tag(id, "melee"):
		weapon = MeleeWeapon.new()
	if weapon == null:
		# `_dress_vehicle` marks the model itself, and leaves other shapes alone.
		if ItemDB.has_tag(id, "vehicle"):
			_dress_vehicle(display)
		elif ItemDB.has_tag(id, "flight_rig"):
			_dress_rig_stand(model, id)
		return
	model.set_meta("dressed", true)
	weapon.item_id = id
	var real := weapon_model(weapon)
	weapon.free()
	var grey := model.get_child(0) as Node3D if model.get_child_count() > 0 else null
	if real == null or grey == null:
		return
	# The real model sits where the hand would hold it, inside the greybox
	# shape's own turn and scale.
	var holder := Node3D.new()
	holder.transform = grey.transform
	holder.add_child(real)
	# Attachments fitted to a gun on show move across onto the real model.
	var fitted := grey.get_node_or_null("Attachments")
	if fitted:
		grey.remove_child(fitted)
		holder.add_child(fitted)
		mount_attachments(holder)
	model.remove_child(grey)
	grey.queue_free()
	model.add_child(holder)
	if display.has_meta("centre"):
		_centre_across(model)


## Shifts a weapon on a rack along it, so its middle (not its grip, which
## is where it is built round) stands in the middle of its panel.
static func _centre_across(model: Node3D) -> void:
	var low := INF
	var high := -INF
	for found in model.find_children("*", "MeshInstance3D", true, false):
		var piece := found as MeshInstance3D
		if piece.mesh == null or not piece.visible:
			continue
		var xf := piece.transform
		var up := piece.get_parent()
		while up != model:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		var box := xf * piece.mesh.get_aabb()
		low = minf(low, box.position.x)
		high = maxf(high, box.end.x)
	if high > low:
		model.position.x -= (low + high) * 0.5


## A flight rig on show: its real model on a faceless mannequin, which stands
## with its back to the room so a back-worn rig faces you. Boots stand on
## the base.
func _dress_rig_stand(model: Node3D, id: String) -> void:
	model.set_meta("dressed", true)
	for child in model.get_children():
		model.remove_child(child)
		child.queue_free()
	var dummy := StandardMaterial3D.new()
	dummy.albedo_color = Color(0.22, 0.22, 0.24)
	var stand := Node3D.new()
	stand.name = "Mannequin"
	for piece: Array in [[Vector3(0.7, 0.08, 0.7), Vector3(0, 0.04, 0)], [Vector3(0.1, 0.9, 0.1), Vector3(0, 0.5, 0)],
			[Vector3(0.42, 0.6, 0.24), Vector3(0, 1.25, 0)], [Vector3(0.24, 0.26, 0.24), Vector3(0, 1.72, 0)]]:
		var box := BoxMesh.new()
		box.size = piece[0]
		box.material = dummy
		var part := MeshInstance3D.new()
		part.mesh = box
		part.position = piece[1]
		stand.add_child(part)
	model.add_child(stand)
	var back := RigModel.build_back(id)
	if back:
		back.position = Vector3(0, 1.36, 0.12)
		if back.has_node("WingL"):
			RigModel.set_wing_spread(back, 1.0)
		_weather_model(back, 0.5, 0.6)
		model.add_child(back)
	for side: float in [-1.0, 1.0]:
		var boot := RigModel.build_boot(id, side)
		if boot:
			# Set down on the base either side of the pole, heel to the room.
			boot.position = Vector3(side * 0.16, 0.15, 0.05)
			_weather_model(boot, 0.5, 0.6)
			model.add_child(boot)


## The gear finish a vehicle's surface wears (`GearShapes.FINISHES`): bare
## steel brushed metal, the rough trim plastic, glass none, and the paint
## clear-coated car paint.
static func vehicle_finish(source: BaseMaterial3D) -> String:
	if source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return ""
	if source.metallic >= 0.75:
		return "gunmetal"
	if source.roughness >= 0.65:
		return "polymer"
	return "carpaint"


func _dress_vehicle(vehicle: Node3D) -> void:
	if not is_instance_valid(vehicle):
		return
	var model := vehicle.get_node_or_null("Model") as Node3D
	if model == null or model.has_meta("dressed"):
		return
	model.set_meta("dressed", true)
	_show_between_ticks(vehicle)
	# How grimy the model asks to be (`VehicleModel.WEAR`).
	var wear := float(model.get_meta("wear", 0.7))
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		# A bought-in model keeps its own painted, worn materials.
		if mesh_node.has_meta("own_look"):
			continue
		var source := mesh_node.mesh.surface_get_material(0) as StandardMaterial3D if mesh_node.mesh else null
		if source == null:
			continue
		if source.emission_enabled:
			var lit := source.duplicate() as StandardMaterial3D
			lit.emission_energy_multiplier = 4.0
			mesh_node.material_override = lit
			# Brighter and further as night falls (`set_night`).
			var beam := SpotLight3D.new()
			beam.light_color = Color(1.0, 0.9, 0.7)
			beam.set_meta(NIGHT_DAY, headlight_day.x)
			beam.set_meta(NIGHT_ENERGY, headlight_night.x)
			beam.set_meta(NIGHT_RANGE, Vector2(headlight_day.y, headlight_night.y))
			beam.light_energy = lerpf(headlight_day.x, headlight_night.x, night)
			beam.spot_range = lerpf(headlight_day.y, headlight_night.y, night)
			beam.add_to_group(NIGHT_GROUP)
			beam.spot_angle = 30.0
			beam.shadow_enabled = false
			beam.position = mesh_node.position + Vector3(0, 0, -0.1)
			model.add_child(beam)
		else:
			mesh_node.material_override = _worn(source, wear, 0.7, vehicle_finish(source),
					absf(_relative(model, mesh_node).basis.get_scale().x))
	# One on show for good is baked whole instead, now it is dressed
	# (`_dress_shown`).
	if vehicle.has_meta("still"):
		return
	# A parked vehicle was a draw for every panel, strut and bolt (about fifty
	# a bike): its still pieces are one mesh per material now. Named pieces
	# (thrusters, engines, the canopy) and anything under a moving part (a
	# walker's legs, an airship's weak spots) stay as they are.
	merge_spread(model, true, false, true)
	# A wheel or a steering pivot turns as one: its own pieces are merged
	# among themselves ("merge", `VehicleModel._wheel_set`, `_pivot`).
	var turning := model.find_children("*", "Node3D", true, false).filter(
			func(part: Node) -> bool: return part.get_meta("merge", false))
	for part: Node3D in turning:
		merge_spread(part, true, false, true)
