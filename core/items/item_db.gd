extends Node
## Autoload `ItemDB`: every item definition in the game.
##
## Items are plain data with tags. Worlds decide which tags they allow, which is
## what lets one stash work across very different worlds later.

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, RELIC }

const RARITY_NAMES := ["Common", "Uncommon", "Rare", "Epic", "Relic"]
const RARITY_COLORS := [
	Color(0.75, 0.75, 0.75),
	Color(0.35, 0.8, 0.4),
	Color(0.3, 0.55, 1.0),
	Color(0.7, 0.35, 0.95),
	Color(1.0, 0.65, 0.15),
]

## How much each Mk tier adds to a flight rig's strength (Caleb's call:
## about 15% a tier, to the strength only, never the weakness). Mk2 is
## Mk1 times this, Mk3 times it twice. See `_rig_tier`.
const RIG_TIER_STEP := 1.15
## How much each Mk tier adds to a gun's handling (Caleb's call, 2 December
## 2026: handling only, never damage or rate of fire, about +10% at Mk3).
## Each stat in `WEAPON_HANDLING` improves by this share a tier above Mk1.
## See `_weapon_tier`.
const WEAPON_TIER_STEP := 0.05

var _items := {}


func _ready() -> void:
	# Free scrap kit. Tagged "starter": every player owns one of each to
	# equip (`StashRules.free_items`), and it can never be stashed, so it
	# cannot be farmed.
	register("rifle_scrap", "Scrap Rifle", Rarity.COMMON, 0, ["weapon", "firearm", "rifle", "starter"],
			{"recoil_pattern": "sway", "shot_sound": "shot_scrap", "fx": "rifle", "headshot_mult": 1.5, "falloff_start": 40.0, "falloff_end": 90.0, "falloff_min": 0.75},
			"Worn automatic rifle.")
	register("blade_scrap", "Scrap Blade", Rarity.COMMON, 0, ["weapon", "melee", "one_handed", "blade", "starter"],
			{"ability": "counter_stance", "ability_windup": 0.8, "ability_recover": 0.2, "ability_cooldown": 10.0,
			"ability_stamina": 15.0},
			"A sharpened strip of plating.")
	register("pistol_service", "Service Pistol", Rarity.COMMON, 0,
			["weapon", "firearm", "sidearm", "pistol", "starter"],
			{"recoil_pattern": "kick", "shot_sound": "shot_pistol", "fx": "pistol", "semi_auto": true, "damage": 22.0, "headshot_mult": 1.75, "ads_time": 0.16, "move_spread_deg": 1.0, "fire_interval": 0.16, "mag_size": 12, "ammo_in_mag": 12,
			"reserve_ammo": 60, "reload_time": 1.1, "spread_deg": 0.6, "bloom_per_shot": 0.15,
			"recoil_kick_deg": 0.7, "max_range": 90.0, "falloff_start": 25.0, "falloff_end": 60.0, "falloff_min": 0.7},
			"Reliable semi-auto sidearm. Accurate, and quick to reload.")
	register("jetpack_mk1", "Mk1 Jetpack", Rarity.COMMON, 0, ["flight_rig", "starter"], JETPACK_MK1.duplicate(),
			"The straight-line rocket. Climb to 40 m and hover 8 s to fight from above with steady aim, or hold Shift to cruise at 22 m/s, the fastest of the rigs in a straight line but the widest in a turn. Clumsy under a roof, and loud and bright on scans and thermal.")
	register("plate_light", "Scrap Plate", Rarity.COMMON, 0, ["armor", "frame_light", "starter"],
			{"armor": 30.0, "weight": 4.0}, "30 armor. Light: 4 kg.")
	register("field_dressing", "Field Dressing", Rarity.COMMON, 0, ["consumable", "heal", "starter"],
			{"heal": 30.0}, "Heals 30.")

	# Firearms
	register("rifle_carbine", "Ashfront Carbine", Rarity.UNCOMMON, 450, ["weapon", "firearm", "rifle", "vendor"],
			{"recoil_pattern": "climb_right", "shot_sound": "shot_carbine", "fx": "rifle", "damage": 24.0, "headshot_mult": 1.5, "fire_interval": 0.1, "spread_deg": 0.9, "reserve_ammo": 150,
			"falloff_start": 50.0, "falloff_end": 100.0, "falloff_min": 0.8},
			"Reliable automatic. Harder hitting and tighter than the scrap rifle.")
	register("smg_stinger", "Stinger SMG", Rarity.UNCOMMON, 420, ["weapon", "firearm", "smg", "vendor"],
			{"recoil_pattern": "sway", "shot_sound": "shot_smg", "fx": "smg", "damage": 19.0, "headshot_mult": 1.3, "ads_time": 0.18, "move_spread_deg": 1.2, "fire_interval": 0.065, "mag_size": 40, "ammo_in_mag": 40,
			"reserve_ammo": 200, "spread_deg": 1.9, "bloom_per_shot": 0.06, "recoil_kick_deg": 0.3, "max_range": 80.0,
			"falloff_start": 12.0, "falloff_end": 30.0, "falloff_min": 0.55},
			"Very fast fire and light recoil. Out-kills a rifle up close, falls off past 12 m.")
	register("dmr_longshot", "Longshot DMR", Rarity.RARE, 900, ["weapon", "firearm", "marksman"],
			{"recoil_pattern": "kick", "shot_sound": "shot_dmr", "fx": "marksman", "damage": 60.0, "headshot_mult": 2.0, "ads_time": 0.35, "move_spread_deg": 3.0, "armor_pierce": 0.35, "fire_interval": 0.42, "mag_size": 12,
			"ammo_in_mag": 12, "reserve_ammo": 60, "spread_deg": 0.25, "recoil_kick_deg": 1.7, "bloom_per_shot": 0.9,
			"max_range": 220.0},
			"Slow, precise, and heavy hitting. Its rounds punch through plates: two headshots drop a mid kit.")
	register("shotgun_breacher", "Breacher Shotgun", Rarity.RARE, 850, ["weapon", "firearm", "shotgun"],
			{"recoil_pattern": "kick", "shot_sound": "shot_shotgun", "fx": "shotgun", "damage": 14.0, "pellets": 8, "headshot_mult": 1.0, "move_spread_deg": 0.8, "fire_interval": 0.75, "mag_size": 6, "ammo_in_mag": 6,
			"reserve_ammo": 36, "spread_deg": 4.5, "recoil_kick_deg": 2.4, "reload_time": 2.4,
			"max_range": 40.0, "falloff_start": 8.0, "falloff_end": 22.0, "falloff_min": 0.35, "stagger_time": 0.3},
			"Eight pellets a shot. Devastating in reach of a blade.")
	register("rifle_cell", "Cell Rifle", Rarity.RARE, 900, ["weapon", "firearm", "energy", "rifle"],
			{"recoil_pattern": "climb_left", "shot_sound": "shot_cell", "fx": "cell", "tracer_color": Color(0.35, 1.0, 0.62),
			"damage": 24.0, "armor_mult": 2.0, "flesh_mult": 0.85, "headshot_mult": 1.4, "fire_interval": 0.11,
			"mag_size": 28, "ammo_in_mag": 28, "reserve_ammo": 4, "reload_time": 1.9, "spread_deg": 0.9,
			"recoil_kick_deg": 0.45, "falloff_start": 40.0, "falloff_end": 85.0, "falloff_min": 0.7},
			"Fires bolts that strip armor and do less to the body under it. Its battery refills slowly by itself; an energy cell fills it at once.")
	register("launcher_flak", "Skyguard Flak Launcher", Rarity.RARE, 900, ["weapon", "firearm", "launcher", "flak"],
			{"recoil_pattern": "kick", "shot_sound": "shot_flak", "fx": "flak", "semi_auto": true, "projectile": "flak",
			"projectile_speed": 60.0, "projectile_gravity": 0.1, "fuse_time": 2.2, "damage": 20.0, "headshot_mult": 1.0,
			"splash_radius": 4.5, "splash_damage": 70.0, "airburst": 3.5, "ground_mult": 0.45, "damage_kind": "blast",
			"fire_interval": 0.85, "mag_size": 4, "ammo_in_mag": 4, "reserve_ammo": 12, "reload_time": 2.6, "ads_time": 0.3,
			"spread_deg": 0.5, "move_spread_deg": 1.5, "bloom_per_shot": 0.0, "recoil_kick_deg": 2.2, "max_range": 130.0,
			"tracer_color": Color(1.0, 0.72, 0.38), "weight": 5.0},
			"One slow shell at a time, each bursting by itself beside anyone flying. Lead them. Poor against people on the ground. Loads grenades.")

	# Their crafted tiers (DESIGN.md section 10, "Weapon Mk cap"): the same
	# gun handling a little better, from the same blueprint and upgrade data.
	_weapon_tier("dmr_longshot_mk2", "Mk2 Longshot DMR", Rarity.RARE, 1400, "dmr_longshot", 2,
			"The Longshot, reworked: an extra round, a quicker reload, a flatter kick and a longer reach. It hits no harder.")
	_weapon_tier("dmr_longshot_mk3", "Mk3 Longshot DMR", Rarity.EPIC, 2200, "dmr_longshot", 3,
			"The Longshot at its best: an extra round, the quickest reload, the flattest kick and the longest reach. It hits no harder.")
	_weapon_tier("shotgun_breacher_mk2", "Mk2 Breacher Shotgun", Rarity.RARE, 1350, "shotgun_breacher", 2,
			"The Breacher, reworked: a quicker reload, a softer kick and a tighter spread further out. It hits no harder.")
	_weapon_tier("shotgun_breacher_mk3", "Mk3 Breacher Shotgun", Rarity.EPIC, 2200, "shotgun_breacher", 3,
			"The Breacher at its best: an extra shell, the quickest reload, the softest kick and the longest reach. It hits no harder.")

	# Sidearms: worn on the hip and drawn when the primary runs dry.
	register("pistol_machine", "Hornet Machine Pistol", Rarity.UNCOMMON, 380,
			["weapon", "firearm", "sidearm", "machine_pistol", "vendor"],
			{"recoil_pattern": "climb_left", "shot_sound": "shot_mpistol", "fx": "pistol", "damage": 10.0, "headshot_mult": 1.3, "ads_time": 0.16, "move_spread_deg": 1.0, "fire_interval": 0.055, "mag_size": 20, "ammo_in_mag": 20, "reserve_ammo": 100,
			"reload_time": 1.4, "spread_deg": 2.6, "bloom_per_shot": 0.175, "max_bloom": 3.5,
			"recoil_kick_deg": 0.35, "max_range": 45.0, "falloff_start": 10.0, "falloff_end": 28.0, "falloff_min": 0.5},
			"Full-auto spray. Deadly up close, useless at range.")
	register("pistol_hand_cannon", "Warden Hand Cannon", Rarity.RARE, 750,
			["weapon", "firearm", "sidearm", "hand_cannon"],
			{"recoil_pattern": "kick", "shot_sound": "shot_cannon", "fx": "hand_cannon", "semi_auto": true, "damage": 55.0, "headshot_mult": 1.8, "stagger_time": 0.25, "ads_time": 0.2, "move_spread_deg": 1.6, "armor_pierce": 0.25, "fire_interval": 0.55, "mag_size": 6,
			"ammo_in_mag": 6, "reserve_ammo": 30, "reload_time": 2.2, "spread_deg": 0.4,
			"bloom_per_shot": 1.2, "recoil_kick_deg": 2.6, "max_range": 110.0,
			"falloff_start": 35.0, "falloff_end": 80.0, "falloff_min": 0.75},
			"Slow, heavy revolver. A headshot and any second hit drops a bare target.")

	# Power weapons: found in a PvP world, never bought. They lie on racks
	# (`PowerArmory`) and are scanned into the watch when taken. A bank or a
	# sign-out puts the one in the chamber on the armory wall; the value is
	# what the trader pays 40% of (a placeholder until a playtest prices
	# them). A few shots each; one that runs dry is thrown away. Death leaves
	# the gun on a rack beside the bag, never in the pack.
	register("power_rail_lance", "Rail Lance", Rarity.EPIC, 2500, ["weapon", "firearm", "power", "railgun"],
			{"recoil_pattern": "kick", "damage": 120.0, "charge_time": 0.85, "fire_interval": 0.6, "mag_size": 4, "ammo_in_mag": 4,
			"reserve_ammo": 0, "spread_deg": 0.0, "bloom_per_shot": 0.0, "pierce": 3, "wall_pierce": 2, "headshot_mult": 1.0,
			"max_range": 300.0, "recoil_kick_deg": 4.0, "beam_time": 1.4, "damage_kind": "rail",
			"tracer_color": Color(0.35, 0.95, 1.0), "shot_sound": "rail", "fx": "rail"},
			"Mag-rail. Hold to charge: the slug goes through three bodies and two walls, and its beam hangs in the air and gives you away. 4 shots.")
	register("power_helion", "Helion Plasma Launcher", Rarity.EPIC, 2500, ["weapon", "firearm", "power", "launcher"],
			{"recoil_pattern": "kick", "projectile": "rocket", "projectile_speed": 34.0, "damage": 40.0, "splash_radius": 5.5,
			"splash_damage": 110.0, "fire_interval": 1.0, "mag_size": 1, "ammo_in_mag": 1, "reserve_ammo": 3,
			"reload_time": 1.8, "spread_deg": 0.3, "bloom_per_shot": 0.0, "recoil_kick_deg": 3.0,
			"heat_seek_cone": 22.0, "damage_kind": "plasma", "tracer_color": Color(1.0, 0.45, 0.15),
			"shot_sound": "plasma_shot", "fx": "launcher"},
			"Plasma rockets that burst over a wide area. Aimed near a thrusting jetpack, they lock onto its heat. 4 shots.")
	register("power_arc_mortar", "Arc Mortar", Rarity.EPIC, 2500, ["weapon", "firearm", "power", "grenade_launcher"],
			{"recoil_pattern": "kick", "projectile": "grenade", "projectile_speed": 18.0, "projectile_gravity": 1.0, "bounces": 3,
			"fuse_time": 1.8, "damage": 30.0, "splash_radius": 5.0, "splash_damage": 85.0, "fire_interval": 0.55,
			"mag_size": 6, "ammo_in_mag": 6, "reserve_ammo": 0, "spread_deg": 0.4, "bloom_per_shot": 0.0,
			"recoil_kick_deg": 2.0, "damage_kind": "arc", "tracer_color": Color(0.7, 0.45, 1.0),
			"shot_sound": "arc_shot", "fx": "mortar"},
			"Lobs bouncing arc charges over cover. They burst on a body or when the fuse runs out. 6 shots.")
	register("power_storm_cannon", "Storm Cannon", Rarity.EPIC, 2500, ["weapon", "firearm", "power", "minigun"],
			{"recoil_pattern": "climb", "spin_up": 0.9, "spin_move_mult": 0.55, "damage": 13.0, "headshot_mult": 1.0, "fire_interval": 0.045, "mag_size": 180,
			"ammo_in_mag": 180, "reserve_ammo": 0, "spread_deg": 2.2, "bloom_per_shot": 0.0,
			"recoil_kick_deg": 0.15, "max_range": 110.0, "damage_kind": "plasma",
			"tracer_color": Color(1.0, 0.3, 0.85), "shot_sound": "pulse", "fx": "pulse"},
			"Rotary pulse cannon. Slow to spin up, slows you right down, shreds anything in front of it. 180 shots.")
	# Ammo (DESIGN.md "Ammo and energy cells", `Ammo`): one stack a pack
	# slot, shared by every gun of its kind. `weight` is the whole stack's.
	register("ammo_light", "Light Rounds", Rarity.COMMON, 40, ["ammo", "vendor"],
			{"ammo_kind": "light", "stack": 120, "weight": 1.0},
			"120 light rounds for pistols, machine pistols and SMGs. 1 kg.")
	register("ammo_rifle", "Rifle Rounds", Rarity.COMMON, 60, ["ammo", "vendor"],
			{"ammo_kind": "rifle", "stack": 90, "weight": 1.5},
			"90 rifle rounds for rifles, carbines, marksman guns and the hand cannon. 1.5 kg.")
	register("ammo_shells", "Shotgun Shells", Rarity.COMMON, 50, ["ammo", "vendor"],
			{"ammo_kind": "shell", "stack": 24, "weight": 1.2},
			"24 shells for shotguns. 1.2 kg.")
	register("ammo_cells", "Energy Cells", Rarity.UNCOMMON, 90, ["ammo"],
			{"ammo_kind": "cell", "stack": 4, "weight": 2.4},
			"4 cells for energy guns. One fills the battery at once; it also refills slowly on its own. 2.4 kg.")
	register("ammo_grenades", "Grenades", Rarity.RARE, 150, ["ammo"],
			{"ammo_kind": "grenade", "stack": 6, "weight": 1.8},
			"6 grenades for launchers outside the heavy chamber. 1.8 kg.")
	# Mounted guns (a vehicle seat's "gun"): drawn by whoever sits there,
	# never carried, looted or sold.
	register("mount_roof_gun", "Roof Gun", Rarity.RARE, 0, ["mounted"],
			{"damage": 17.0, "headshot_mult": 1.0, "fire_interval": 0.085, "mag_size": 120, "ammo_in_mag": 120,
			"reserve_ammo": 9999, "reload_time": 3.0, "spread_deg": 1.4, "bloom_per_shot": 0.0,
			"recoil_kick_deg": 0.25, "max_range": 140.0, "tracer_color": Color(1.0, 0.8, 0.4)},
			"A rover's roof gun: heavy rounds, a long belt, and the gunner's head and shoulders out in the open.")

	# The Outrider's (DESIGN.md section 8, "New machines"): lighter than the
	# rover's, on a rail round the tub. Between a carbine and the roof gun.
	register("mount_sidecar_gun", "Sidecar Gun", Rarity.RARE, 0, ["mounted"],
			{"damage": 15.0, "headshot_mult": 1.0, "fire_interval": 0.1, "mag_size": 90, "ammo_in_mag": 90,
			"reserve_ammo": 9999, "reload_time": 3.2, "spread_deg": 1.3, "bloom_per_shot": 0.0,
			"recoil_kick_deg": 0.2, "max_range": 130.0, "tracer_color": Color(1.0, 0.8, 0.4)},
			"The Outrider's gun: it swings from straight ahead round to the right, behind a shield that turns with it.")

	# Attachments for primaries. Each fits one slot on the gun (its second tag:
	# optic, muzzle, grip or magazine) and fits every primary. `Gun.fit` reads
	# the stats: "mult" scales the gun's own tuning values, "zoom" is how far an
	# optic magnifies while aiming, "quiet" hides the shot, and "model" picks the
	# shape built on the gun. Every one trades something away that every primary
	# feels (`Gun.PART_STATS`, `tests/attachment_trade_tests.gd`).
	_attachment("optic_reflex", "Reflex Sight", Rarity.UNCOMMON, 260, "optic", true,
			{"model": "reflex", "zoom": 1.35, "mult": {"ads_spread_mult": 0.8, "spread_deg": 1.1, "move_spread_deg": 1.1}},
			"Red dot in a small window. A little zoom, and steadier when aimed. A little looser from the hip.")
	_attachment("optic_scope", "4x Ranger Scope", Rarity.RARE, 700, "optic", false,
			{"model": "scope", "zoom": 2.6, "lens": true, "sway": 0.35, "mult": {"ads_spread_mult": 0.55, "spread_deg": 1.15, "ads_time": 1.15}},
			"Four times zoom and very steady when aimed, though it sways: hold your breath to still it. Looser from the hip and slower to the eye.")
	_attachment("optic_longscope", "8x Longscope", Rarity.EPIC, 1400, "optic", false,
			{"model": "longscope", "zoom": 4.6, "lens": true, "sway": 0.5, "mult": {"ads_spread_mult": 0.4, "spread_deg": 1.3, "ads_time": 1.4}},
			"Eight times zoom for picking off targets across the map. Sways more: hold your breath for the shot. Clumsy up close: loose from the hip and slow to the eye.")
	_attachment("muzzle_compensator", "Compensator", Rarity.UNCOMMON, 240, "muzzle", true,
			{"model": "compensator", "mult": {"recoil_kick_deg": 0.7, "recoil_side_deg": 0.75, "spread_deg": 1.12, "shot_noise": 1.3}},
			"Vents gas upward: much less kick. The blast is louder, and hip fire a little looser.")
	_attachment("muzzle_booster", "Muzzle Booster", Rarity.UNCOMMON, 300, "muzzle", true,
			{"model": "booster", "mult": {"fire_interval": 0.9, "falloff_start": 0.7, "falloff_end": 0.7, "max_range": 0.75,
			"recoil_kick_deg": 1.2, "bloom_per_shot": 1.4}},
			"Cycles the action faster. Rounds lose their punch sooner, and it kicks and spreads more.")
	_attachment("muzzle_suppressor", "Suppressor", Rarity.RARE, 650, "muzzle", false,
			{"model": "suppressor", "quiet": true, "mult": {"falloff_start": 0.8, "falloff_end": 0.8, "max_range": 0.8, "ads_time": 1.15}},
			"No tracers, no flash and a much quieter shot. Shorter reach, and slower to the eye.")
	_attachment("grip_vertical", "Vertical Grip", Rarity.UNCOMMON, 220, "grip", true,
			{"model": "vertical_grip", "mult": {"recoil_kick_deg": 0.8, "max_bloom": 0.75, "ads_time": 1.2}},
			"Holds a long spray down. Slower to the eye.")
	_attachment("grip_angled", "Angled Grip", Rarity.UNCOMMON, 220, "grip", true,
			{"model": "angled_grip", "mult": {"spread_deg": 0.88, "bloom_recovery": 1.5, "recoil_kick_deg": 1.15}},
			"Tighter shots, and a spray that settles sooner once you let go. More kick.")
	_attachment("mag_extended", "Extended Mag", Rarity.UNCOMMON, 280, "magazine", true,
			{"model": "extended_mag", "mult": {"mag_size": 1.5, "reload_time": 1.15}},
			"Half again as many rounds. Slower to reload.")
	_attachment("mag_quick", "Quick Mag", Rarity.UNCOMMON, 260, "magazine", true,
			{"model": "quick_mag", "mult": {"reload_time": 0.65, "mag_size": 0.85}},
			"Pull tabs and a flared well: reloads a third faster, holds a few less.")
	_attachment("mag_drum", "Drum Mag", Rarity.RARE, 750, "magazine", false,
			{"model": "drum", "mult": {"mag_size": 2.2, "reload_time": 1.45, "spread_deg": 1.1, "ads_time": 1.15}},
			"More than twice the rounds. Heavy: slow reloads, a wider spread and slower to the eye.")
	# Crafted only, from a blueprint found on an expedition (see below).
	_attachment("grip_glacier", "Glacier Grip", Rarity.UNCOMMON, 300, "grip", false,
			{"model": "angled_grip", "mult": {"move_spread_deg": 0.6, "ads_time": 1.2}},
			"Wrapped for gloved hands: much steadier on the move, slower to come up to the eye.")
	_attachment("muzzle_cryo_vent", "Cryo-Vent Barrel", Rarity.UNCOMMON, 280, "muzzle", false,
			{"model": "booster", "mult": {"spread_deg": 0.88, "move_spread_deg": 0.9, "recoil_kick_deg": 1.15}},
			"A fluted survey barrel that draws the cold over the chamber. Tighter shots, more kick.")
	_attachment("grip_amber_coil", "Amber-Coil Stabilizer", Rarity.RARE, 620, "grip", false,
			{"model": "vertical_grip", "mult": {"ads_time": 0.85, "recoil_kick_deg": 0.85, "reload_time": 1.2}},
			"A heated sleeve that keeps numb fingers tight on the gun. Quicker to the eye and less kick, slower reloads.")

	# Melee. Every melee item is tagged "one_handed" or "two_handed": light
	# one-handers move faster, two-handers slower but stagger and break armor
	# (`MeleeWeapon`), and the hands hold it that way (`Look.is_two_handed`).
	register("blade_arc", "Arc Blade", Rarity.RARE, 800, ["weapon", "melee", "two_handed", "blade"],
			{"light_damage": 26.0, "heavy_damage": 66.0, "balance": 0.35, "light_recover": 0.26, "parry_window": 0.23,
			"swing_style": "cut", "swing_voice": "swing_katana", "finish": "sweep", "ability": "counter_stance", "ability_windup": 0.8, "ability_recover": 0.2,
			"ability_cooldown": 10.0, "ability_stamina": 15.0},
			"Quick to recover and the most forgiving parry of any blade, for lighter cuts.")
	register("hammer_breaker", "Breaker Hammer", Rarity.UNCOMMON, 500, ["weapon", "melee", "two_handed", "hammer", "vendor"],
			{"light_damage": 49.0, "heavy_damage": 99.0, "balance": 0.75, "face": 0.05, "light_windup": 0.26, "light_recover": 0.48,
			"heavy_windup": 0.7, "heavy_recover": 0.75, "heavy_track": 0.6, "light_stamina": 18.0, "heavy_stamina": 40.0, "reach": 3.2,
			"block_stamina_per_damage": 0.36, "bullet_block_fraction": 0.7, "arc_deg": 140.0, "swing_style": "chop", "swing_voice": "swing_hammer", "slam_damage": 95.0, "slam_radius": 6.5, "finish": "down",
			"ability": "ground_pound", "ability_windup": 0.75},
			"Slow and brutal, the hardest hits of any weapon and the stoutest guard, wide open when a swing misses. Its wide swings catch a crowd and its dive slam hits a wide area. Its ground pound knocks everyone near off their feet.")
	register("knife_gutter", "Gutter Knife", Rarity.COMMON, 250, ["weapon", "melee", "one_handed", "knife", "vendor"],
			{"light_damage": 19.0, "heavy_damage": 40.0, "balance": 0.08, "face": 0.004, "reach": 2.1, "arc_deg": 90.0,
			"light_windup": 0.08, "light_recover": 0.15, "heavy_windup": 0.25, "heavy_recover": 0.35,
			"heavy_lunge": 12.0, "light_stamina": 6.0, "heavy_stamina": 18.0, "parry_window": 0.16,
			"slam_damage": 35.0, "slam_radius": 3.0, "backstab_mult": 2.2, "backstab_arc_deg": 180.0,
			"move_mult": 1.15, "heavy_style": "thrust", "swing_scale": 0.7, "swing_voice": "swing_knife", "finish": "slip",
			"ability": "shadow_step", "ability_windup": 0.3, "ability_recover": 0.15, "ability_radius": 5.0,
			"ability_cooldown": 12.0, "ability_stamina": 20.0},
			"Very quick, short and light. Cuts from behind do more than double, so get round their guard.")
	register("axe_splitter", "Splitter Axe", Rarity.UNCOMMON, 550, ["weapon", "melee", "one_handed", "axe", "vendor"],
			{"light_damage": 33.0, "heavy_damage": 85.0, "balance": 0.6, "face": 0.03, "reach": 2.6, "light_windup": 0.16,
			"light_recover": 0.34, "heavy_windup": 0.48, "light_stamina": 13.0, "heavy_stamina": 32.0,
			"guard_crush": 2.5, "swing_style": "chop", "swing_scale": 0.9, "swing_voice": "swing_axe", "finish": "drag",
			"ability": "guard_hook", "ability_windup": 0.45, "ability_recover": 0.35, "ability_radius": 3.0,
			"ability_damage": 8.0, "ability_knock": 8.0, "ability_cooldown": 12.0, "ability_stamina": 18.0},
			"Chops through guards. Blocking it costs two and a half times the stamina, so a few hits break a guard.")
	register("spear_lancer", "Lancer Spear", Rarity.RARE, 900, ["weapon", "melee", "two_handed", "spear"],
			{"light_damage": 29.0, "heavy_damage": 66.0, "balance": 0.45, "face": 0.015, "reach": 4.1, "arc_deg": 40.0,
			"vertical_reach": 3.8, "close_range": 1.5, "close_mult": 0.6, "light_windup": 0.14,
			"light_recover": 0.3, "heavy_windup": 0.42, "heavy_lunge": 6.0, "heavy_stagger": 0.6,
			"slam_damage": 40.0, "slam_radius": 3.5, "swing_style": "thrust", "swing_voice": "swing_spear", "finish": "spring",
			"ability": "vault", "ability_windup": 0.25, "ability_recover": 0.2, "ability_knock": 7.0,
			"ability_lift": 11.0, "ability_cooldown": 12.0, "ability_stamina": 20.0},
			"The longest reach of any blade, and it pokes fliers overhead. Narrow thrusts, weaker up close, and a heavy thrust staggers.")
	# The Spore Marsh's melee options (DESIGN.md "Spore Marsh"), crafted from
	# its blueprints: sidegrades, never a higher Mk.
	register("blade_hook", "Marsh Hookblade", Rarity.UNCOMMON, 600, ["weapon", "melee", "one_handed", "blade", "hookblade"],
			{"light_damage": 25.0, "heavy_damage": 56.0, "balance": 0.35, "face": 0.015, "reach": 2.5, "light_windup": 0.12, "light_recover": 0.2,
			"backstab_mult": 1.6, "backstab_arc_deg": 140.0, "swing_style": "slash", "finish": "reel",
			"ability": "trip", "ability_windup": 0.35, "ability_recover": 0.4, "ability_radius": 2.6,
			"ability_damage": 8.0, "ability_knockdown": 1.0, "ability_cooldown": 14.0, "ability_stamina": 18.0},
			"A hooked marsh blade. Quick cuts that bite harder from behind, but a lighter heavy.")
	register("spear_reed", "Reed Spear", Rarity.UNCOMMON, 650, ["weapon", "melee", "two_handed", "spear"],
			{"light_damage": 25.0, "heavy_damage": 56.0, "weight": 2.2, "balance": 0.4, "reach": 3.8, "arc_deg": 45.0,
			"vertical_reach": 3.4, "close_range": 1.4, "close_mult": 0.7, "light_windup": 0.12,
			"light_recover": 0.25, "heavy_windup": 0.38, "heavy_lunge": 8.0, "heavy_stagger": 0.4,
			"slam_damage": 32.0, "slam_radius": 3.0, "move_mult": 1.05, "swing_style": "thrust", "swing_voice": "swing_spear", "finish": "spring",
			"ability": "vault", "ability_windup": 0.25, "ability_recover": 0.2, "ability_knock": 7.0,
			"ability_lift": 11.0, "ability_cooldown": 12.0, "ability_stamina": 20.0},
			"A light spear of marsh reed and chitin. Long reach and quick to move with, but it hits softer.")
	# New weapons made by `tools/new_item` go in above this line.
	# The bare hands (DESIGN.md "Unarmed"): every actor has them
	# (`Actor.fists`), nobody carries them. Tagged "unarmed", not "weapon"
	# or "melee", so no slot, stash, bag, shop, loot table or mastery track
	# ever lists them. Quick, short and weak, blunt (plates soak a punch),
	# with a guard that parries in time but stops no round.
	register("fists", "Fists", Rarity.COMMON, 0, ["unarmed", "one_handed"],
			{"light_damage": 11.0, "combo_finisher_mult": 1.6, "heavy_damage": 30.0, "reach": 1.9, "arc_deg": 60.0,
			"light_windup": 0.08, "light_tell": 0.15, "light_recover": 0.2, "heavy_windup": 0.32,
			"heavy_recover": 0.4, "heavy_lunge": 7.0, "light_stamina": 6.0, "heavy_stamina": 18.0,
			"armor_pierce": 0.0, "stops_bullets": false, "block_stamina_per_damage": 1.2, "guard_stop": 0.75,
			"slam_damage": 25.0, "slam_radius": 2.5, "air_lunge_range": 4.0, "dash_range": 6.0,
			"swing_style": "box", "swing_voice": "swing", "swing_scale": 0.6, "finish": "wind"},
			"Bare hands. Quick to throw and to guard, weak against anyone armed or armored.")

	# Backpacks (Caleb's call: four sizes, bought from the Outfitter). None
	# worn is the 12-slot field pack everyone has; each bigger one carries
	# more, so more is at stake, and weighs a little more. What slows you is
	# what you fill it with (`CarryLoad`). "pack_size" sizes it on the back.
	register("pack_rucksack", "Rucksack", Rarity.UNCOMMON, 400, ["backpack", "vendor"],
			{"capacity": 16, "weight": 1.5, "pack_size": 1},
			"16 slots in the pack. 1.5 kg empty; a full pack is a heavier load.")
	register("pack_hauler", "Hauler Pack", Rarity.UNCOMMON, 900, ["backpack", "vendor"],
			{"capacity": 20, "weight": 2.5, "pack_size": 2},
			"20 slots in the pack. 2.5 kg empty; a full pack is a heavier load.")
	register("pack_mule", "Mule Frame", Rarity.UNCOMMON, 1800, ["backpack", "vendor"],
			{"capacity": 24, "weight": 4.0, "pack_size": 3},
			"24 slots on a carrying frame. 4 kg empty; a full one is a heavy load.")

	# Armor frames
	register("frame_runner", "Runner Frame", Rarity.UNCOMMON, 400, ["armor", "frame_light", "vendor"],
			{"armor": 45.0, "weight": 5.0, "heat_signature": 0.7},
			"Light: 45 armor at 5 kg, so a light kit stays quick and runs its rig cool. Dim on thermal.")
	register("frame_trooper", "Trooper Frame", Rarity.UNCOMMON, 450, ["armor", "frame_medium", "vendor"],
			{"armor": 85.0, "weight": 11.0},
			"Medium: 85 armor at 11 kg.")
	register("frame_bulwark", "Bulwark Frame", Rarity.RARE, 900, ["armor", "frame_heavy"],
			{"armor": 125.0, "weight": 22.0, "heat_signature": 1.3},
			"Heavy: 125 armor at 22 kg, enough to make most kits heavy: slower, and rigs run hotter (jetpacks carry it best). Bright on thermal.")
	# Sets of their own look (`ActorSkin.FRAME_STYLES`): the Ronin's laced
	# lamellar leaves the arms free under its hanging shoulder plates, the
	# Apex is a light ceramic hardsuit that runs cool.
	register("frame_ronin", "Ronin Frame", Rarity.RARE, 800, ["armor", "frame_medium", "vendor"],
			{"armor": 80.0, "weight": 9.5},
			"Medium: 80 armor at 9.5 kg. Laced lamellar plate that leaves the arms free.")
	register("frame_apex", "Apex Frame", Rarity.UNCOMMON, 550, ["armor", "frame_light", "vendor"],
			{"armor": 55.0, "weight": 6.0, "heat_signature": 0.85},
			"Light: 55 armor at 6 kg, a sealed ceramic shell. A little dim on thermal.")
	# Crafted only, from a blueprint found on an expedition. "insulation" is
	# the share of the cold's drain it keeps out (`Raid._tick_cold`).
	register("frame_thermal", "Thermal Frame", Rarity.UNCOMMON, 500, ["armor", "frame_medium"],
			{"armor": 65.0, "weight": 12.0, "insulation": 0.4, "heat_signature": 1.3},
			"Medium: 65 armor over a heated liner that keeps out 40% of the cold. Bright on thermal.")
	# From Gemini's launch draft: each dropped only in its world's loot
	# (Ashfront's rivet plate and slag guard, Frostline's parka and warden
	# harness), each in a look of its own (`ActorSkin.FRAME_LOOKS`).
	register("frame_rivet", "Legion Rivet Plate", Rarity.COMMON, 350,
			["armor", "frame_medium"], {"armor": 70.0, "weight": 12.0},
			"Medium: 70 armor at 12 kg. Blue enamel hammered thick enough to turn shrapnel.")
	register("frame_slag_guard", "Smelter's Slag-Guard", Rarity.EPIC, 1500,
			["armor", "frame_heavy"], {"armor": 115.0, "weight": 19.0, "heat_signature": 1.3},
			"Heavy: 115 armor at 19 kg, layered crucible weave off the Forge's operators. Bright on thermal.")
	register("frame_parka", "Basalt-Weave Parka", Rarity.COMMON, 300, ["armor", "frame_light"],
			{"armor": 35.0, "weight": 5.5, "insulation": 0.3},
			"Light: 35 armor at 5.5 kg. A quilted expedition shell that keeps out 30% of the cold.")
	register("frame_beacon_warden", "Beacon Warden Harness", Rarity.UNCOMMON, 650, ["armor", "frame_medium"],
			{"armor": 80.0, "weight": 13.0, "insulation": 0.55, "heat_signature": 1.3},
			"Medium: 80 armor at 13 kg, veined with amber heat tubes that keep out 55% of the cold. Bright on thermal.")

	# Flight rigs (the Mk1 numbers are `JETPACK_MK1`, `BOOTS_MK1` and
	# `WINGS_MK1` at the bottom of this file). Each comes in tiers: a higher
	# Mk adds about 15% to the rig's strength only (`_rig_tier`). Only Mk1
	# drops or is sold; Mk2 and up are crafted from blueprints (DESIGN.md
	# section 10) and are at stake like any gear.
	_rig_tier("jetpack_mk2", "Mk2 Jetpack", Rarity.RARE, 1000, "jetpack_mk1", 2,
			"Longer hover and cruise, more heat to burn, a faster climb and a higher ceiling. Still the slowest cruise, loud and bright.")
	_rig_tier("jetpack_mk3", "Mk3 Jetpack", Rarity.EPIC, 2200, "jetpack_mk1", 3,
			"The longest hover, the fastest climb and the highest ceiling of any rig. Still the slowest cruise, loud and bright.")
	register("boots_thruster", "Mk1 Thruster Boots", Rarity.UNCOMMON, 1000, ["flight_rig", "vendor"], BOOTS_MK1.duplicate(),
			"The suit flier: thrust from the feet. Hover on right mouse, climb to 36 m, hold Shift to cruise at 19 m/s (a low skim near the ground), cutting round tighter than any rig. Alt dashes in the air. 15% faster on foot, no fall damage, 4 charges for kicks and dashes, each dash a window where rounds only graze. Ctrl is the afterburner lunge: 10 m in a blink, shoving whoever you hit, every 12 s. Quiet and dim on scans, and full use indoors.")
	_rig_tier("boots_thruster_mk2", "Mk2 Thruster Boots", Rarity.RARE, 1300, "boots_thruster", 2,
			"One more charge, a faster refill, a longer cruise, harder dashes and kicks, and a sooner lunge.")
	_rig_tier("boots_thruster_mk3", "Mk3 Thruster Boots", Rarity.EPIC, 2200, "boots_thruster", 3,
			"Two more charges than the Mk1, the fastest refill, the longest cruise, the hardest dashes and the soonest lunge.")
	register("wings_glide", "Mk1 Glide Wings", Rarity.RARE, 1000, ["flight_rig"], WINGS_MK1.duplicate(),
			"Energy and range. Launch, then glide at 20 m/s and dive at 30, faster than any rig, gliding free as it sinks, or hold Shift to soar level and climb slowly on about 55 s of stamina that refills on the ground, the furthest on a bar, with a small boost tank (hold Shift to thrust, it refills when you let go, slowly after running dry). Hold right mouse in the air to hover on the pack's jet, indoors too, where they cannot glide. Poor aim and sidearm only while gliding.")
	_rig_tier("wings_glide_mk2", "Mk2 Glide Wings", Rarity.RARE, 1400, "wings_glide", 2,
			"Stronger boosts, longer glide stamina and a tighter turn.")
	_rig_tier("wings_glide_mk3", "Mk3 Glide Wings", Rarity.EPIC, 2200, "wings_glide", 3,
			"The strongest boosts, the longest glide and the tightest turn of any wings.")

	# Abilities
	register("chip_blink", "Phase Step", Rarity.RARE, 900, ["ability", "blink"],
			{"effect": "blink", "cooldown": 8.0, "windup": 0.12, "blink_range": 9.0},
			"Step nine meters in the direction you aim. Stops short of walls.")
	register("chip_barrier", "Kinetic Barrier", Rarity.UNCOMMON, 650, ["ability", "barrier"],
			{"effect": "barrier", "cooldown": 20.0, "windup": 0.15, "duration": 4.0, "damage_reduction": 0.6},
			"For four seconds you take 60% less damage from bullets and blades.")
	register("chip_pulse", "Shock Pulse", Rarity.RARE, 850, ["ability", "pulse"],
			{"effect": "pulse", "cooldown": 16.0, "windup": 0.3, "pulse_radius": 6.5, "pulse_damage": 18.0,
			"pulse_stagger": 1.3},
			"A shockwave that hurts and staggers everyone near you.")

	# Artifacts (DESIGN.md section 6): rare, powerful, one per outing on the
	# watch. `windup` is how long the relic is raised before it goes off. Earned, never sold: no "vendor" tag. `effect` picks what the
	# `Artifact` does; every one is seen or felt by the people it touches.
	register("artifact_rewind", "Time Rewind", Rarity.RELIC, 3000, ["artifact", "rewind"],
			{"effect": "rewind", "charges": 1, "rewind_seconds": 4.0, "windup": 0.3},
			"Once an outing: snap back to where you were, and how healthy you were, four seconds ago. Leaves a glowing trail the shooter can follow.")
	register("artifact_cloak", "Phase Cloak", Rarity.RELIC, 2800, ["artifact", "cloak"],
			{"effect": "cloak", "charges": 0, "cooldown": 90.0, "duration": 6.0, "cloak_sense_range": 4.0, "windup": 0.45},
			"Near-invisible for six seconds. Firing or swinging breaks it, anyone close still notices you, and a sign-out waits while it runs.")
	register("artifact_overclock", "Overclock Core", Rarity.RELIC, 2600, ["artifact", "overclock"],
			{"effect": "overclock", "charges": 0, "cooldown": 90.0, "duration": 10.0, "windup": 0.4},
			"Your flight rig makes no heat for ten seconds. Then it burns out and locks up overheated, wherever you are.")
	register("artifact_bloom", "Static Bloom", Rarity.RELIC, 2600, ["artifact", "bloom"],
			{"effect": "bloom", "charges": 0, "cooldown": 75.0, "bloom_radius": 14.0, "jam_time": 3.0, "windup": 0.5},
			"A pulse that shuts off every flight rig within 14 meters for three seconds. Yours too: everyone drops.")

	# Helmets. The visor is the wearer's display in first person, and `mode`
	# picks what it can do (see `Visor`). Mk2 helmets are never sold or
	# dropped: they are crafted from blueprints (DESIGN.md section 10).
	register("visor_scav", "Scav Visor", Rarity.COMMON, 0, ["helmet", "visor_plain", "starter"],
			{"mode": "", "glass_color": Color(0.8, 0.75, 0.6)},
			"A cracked visor. Shows how hurt you are and nothing else.")
	register("helm_spotter", "Spotter Helmet", Rarity.UNCOMMON, 500, ["helmet", "optic", "vendor"],
			{"mode": "zoom", "zoom_levels": [4.0, 8.0], "glass_color": Color(1.0, 0.75, 0.3)},
			"Binoculars at 4x and 8x with a range finder. Fire while zoomed to tag a target. The lens glints.")
	register("helm_spotter_mk2", "Spotter Helmet Mk2", Rarity.RARE, 1100, ["helmet", "optic"],
			{"tier": 2, "mode": "zoom", "zoom_levels": [4.0, 10.0], "tag_time": 7.0, "glass_color": Color(1.0, 0.75, 0.3)},
			"Binoculars at 4x and 10x. Tags last two seconds longer.")
	register("helm_seeker", "Seeker Helmet", Rarity.UNCOMMON, 550, ["helmet", "scanner", "vendor"],
			{"mode": "scan", "cooldown": 25.0, "scan_radius": 40.0, "glass_color": Color(0.4, 1.0, 0.8)},
			"A scan pulse shows where everyone within 40 meters stood. They hear it and know where it came from.")
	register("helm_seeker_mk2", "Seeker Helmet Mk2", Rarity.RARE, 1200, ["helmet", "scanner"],
			{"tier": 2, "mode": "scan", "cooldown": 21.0, "scan_radius": 48.0, "glass_color": Color(0.4, 1.0, 0.8)},
			"A wider scan pulse, 48 meters, that is ready again sooner.")

	# Helmets of the Ronin and Apex sets, modelled in Blender ("model",
	# `HelmetModel.MODELS`): the kabuto reads threats like the Warden's, the
	# racing shell scans like the Seeker's.
	register("helm_ronin", "Ronin Kabuto", Rarity.RARE, 700, ["helmet", "tactical", "vendor"],
			{"mode": "threat", "model": "ronin", "cooldown": 28.0, "threat_range": 60.0, "glass_color": Color(1.0, 0.68, 0.25)},
			"A lacquered kabuto and menpo. Threat Sense outlines anyone aiming at you for five seconds.")
	register("helm_apex", "Apex Helmet", Rarity.UNCOMMON, 560, ["helmet", "scanner", "vendor"],
			{"mode": "scan", "model": "apex", "cooldown": 25.0, "scan_radius": 40.0, "glass_color": Color(1.0, 0.45, 0.15)},
			"A sealed racing shell. A scan pulse shows where everyone within 40 meters stood. They hear it.")
	register("helm_warden", "Warden Helmet", Rarity.UNCOMMON, 600, ["helmet", "tactical", "vendor"],
			{"mode": "threat", "cooldown": 30.0, "threat_range": 60.0, "glass_color": Color(0.55, 0.8, 1.0)},
			"Shows where a hit came from, the health of who you aim at, and what is in nearby loot. "
			+ "Threat Sense outlines anyone aiming at you for five seconds.")
	register("helm_warden_mk2", "Warden Helmet Mk2", Rarity.RARE, 1300, ["helmet", "tactical"],
			{"tier": 2, "mode": "threat", "cooldown": 26.0, "threat_range": 75.0, "read_range": 40.0,
			"glass_color": Color(0.55, 0.8, 1.0)},
			"Threat Sense reaches 75 meters and is ready sooner. Reads targets out to 40 meters.")
	register("helm_ember", "Ember Helmet", Rarity.UNCOMMON, 580, ["helmet", "thermal", "vendor"],
			{"mode": "thermal", "battery": 12.0, "glass_color": Color(1.0, 0.45, 0.25)},
			"Thermal sight on a twelve second battery. Warm bodies stand out through smoke and storm, "
			+ "never through walls. A hot jetpack shines.")
	register("helm_ember_mk2", "Ember Helmet Mk2", Rarity.RARE, 1250, ["helmet", "thermal"],
			{"tier": 2, "mode": "thermal", "battery": 16.0, "battery_refill": 16.0, "glass_color": Color(1.0, 0.45, 0.25)},
			"Thermal sight with a sixteen second battery that refills faster.")

	# Vehicles. Not carried: the Raid parks one next to you when you deploy, and
	# whoever signs out riding it takes it home. Stats tune Vehicle.
	register("bike_scrapper", "Scrapper Bike", Rarity.UNCOMMON, 600, ["vehicle", "vendor"],
			{"body": "enduro", "rider_hang": 0.4, "max_speed": 24.0, "boost_speed": 32.0, "body_color": Color(0.6, 0.45, 0.3),
			"cargo_points": [Vector3(0.0, 0.92, 0.95)] as Array[Vector3], "race": RACE_SCRAPPER,
			"max_health": 220.0, "small_arms_share": 0.6},
			"Rattly motorbike. Fast, loud, and no cover for the rider.")
	# The Raider is a hoverbike: the "hover" tag floats it (`Vehicle`, "Hover").
	# Against the Scrapper it is a little quicker and glides over rough ground
	# and short gaps, but it drifts in turns, brakes and climbs worse, and two
	# up it is heavier (the `laden_*` shares). Reasoning in DESIGN.md section 8.
	register("bike_raider", "Raider Hoverbike", Rarity.RARE, 1400, ["vehicle", "hover"],
			{"model": "hoverbike", "body": "ducted", "max_speed": 26.0, "boost_speed": 35.0, "accel": 16.0,
			"turn_rate": 2.4, "full_turn_speed": 5.0, "pivot_turn": 0.8, "coast_decel": 2.5,
			"brake_decel": 22.0, "max_slope": 30.0, "grip": 4.0, "max_slip": 0.45,
			"hang_time": 0.45, "launch_keep": 0.6, "downforce": 1.6, "hover_height": 0.45,
			"lean_amount": 0.45, "rider_lean": 0.6, "rider_hang": 0.35,
			"seat_offset": Vector3(0.0, 0.1, 0.2), "seat_point": Vector3(0.0, 1.03, 0.2),
			"grip_points": [Vector3(-0.3, 1.3, -0.42), Vector3(0.3, 1.3, -0.42)] as Array[Vector3],
			"peg_points": [Vector3(-0.36, 0.74, -0.04), Vector3(0.36, 0.74, -0.04)] as Array[Vector3],
			"passenger_seat": true, "body_color": Color(0.85, 0.2, 0.15),
			"cargo_points": [Vector3(0.0, 0.95, 1.25)] as Array[Vector3],
			"footprint": Vector3(1.3, 1.3, 2.8), "watch_recharge": 10.0, "race": RACE_RAIDER,
			"max_health": 200.0, "small_arms_share": 0.6},
			"Two-seat hoverbike. Floats over rough ground and short gaps and drifts through turns. "
			+ "Brakes and climbs worse than wheels, and carries a passenger behind you.")
	# The Comet, a road racer (DESIGN.md section 8, "New machines"): the
	# fastest machine there is while the ground is smooth. Off a road
	# (`rough_speed`) it is slower than the Scrapper, a bank over 25 degrees
	# stops it, kerbs bump it, and it turns twice as wide. No crate rides on
	# its tail. Its bars, seat and pegs are where its model has them
	# (`tools/blender/vehicles/comet.py`).
	register("bike_comet", "Comet", Rarity.RARE, 1600, ["vehicle"],
			{"body": "racer", "max_speed": 30.0, "boost_speed": 40.0, "accel": 15.0, "turn_rate": 1.45,
			"full_turn_speed": 8.0, "max_slope": 25.0, "step_height": 0.15, "rough_speed": 0.7,
			"lean_amount": 0.55, "rider_lean": 1.05, "rider_foot_level": 0.6, "rider_hang": 0.45, "steer_view_angle": 0.2,
			"seat_offset": Vector3(0.0, -0.2, -0.05), "seat_point": Vector3(0.0, 0.8, 0.32),
			"grip_points": [Vector3(-0.32, 0.94, -0.46), Vector3(0.32, 0.94, -0.46)] as Array[Vector3],
			"peg_points": [Vector3(-0.25, 0.36, 0.34), Vector3(0.25, 0.36, 0.34)] as Array[Vector3],
			"body_size": Vector3(0.7, 0.72, 2.5), "contact_span": Vector2(0.0, 0.93),
			"body_color": Color(0.7, 0.61, 0.47), "footprint": Vector3(1.3, 1.2, 2.9), "watch_recharge": 14.0,
			"max_health": 180.0, "small_arms_share": 0.6},
			"Road racer. Nothing on the ground is faster on a road or a runway. Off it the Comet bogs down, "
			+ "cannot climb a steep bank and turns wide, and it is fragile.")
	# The Outrider, a sidecar bike (DESIGN.md section 8, "New machines"): the
	# driver on the left, and a gunner low in the tub on the right with a
	# mounted gun behind a shield. It is wide and slower than the other bikes
	# and stays flat in turns, and its gun stops short of the driver
	# ("arc"): nothing covers its left or its back. The seats, bars and gun are
	# where its model has them (`tools/blender/vehicles/outrider.py`).
	register("bike_outrider", "Outrider", Rarity.RARE, 1800, ["vehicle"],
			{"model": "sidecar", "max_speed": 22.0, "boost_speed": 27.0, "accel": 11.0, "turn_rate": 1.7,
			"full_turn_speed": 6.0, "brake_decel": 28.0, "max_slope": 35.0, "lean_amount": -0.04,
			"rider_lean": 0.18, "steer_view_angle": 0.35, "weight": 1.3,
			"seat_offset": Vector3(-0.5, 0.03, 0.22), "seat_point": Vector3(-0.5, 0.86, 0.22),
			"grip_points": [Vector3(-0.82, 1.12, -0.36), Vector3(-0.18, 1.12, -0.36)] as Array[Vector3],
			"peg_points": [Vector3(-0.75, 0.38, 0.0), Vector3(-0.25, 0.38, 0.0)] as Array[Vector3],
			"exit_offset": Vector3(-1.5, 0.1, 0.2), "body_size": Vector3(1.75, 1.0, 2.3), "contact_span": Vector2(0.65, 0.76),
			"passenger_seat": true, "seats": [{"offset": Vector3(0.36, -0.37, 0.55), "point": Vector3(0.36, 0.46, 0.55),
					"grips": [Vector3(0.222, 0.935, 0.26), Vector3(0.498, 0.935, 0.26)] as Array[Vector3],
					"pegs": [Vector3(0.24, 0.3, -0.15), Vector3(0.48, 0.3, -0.15)] as Array[Vector3],
					"lean": 0.05, "exit": Vector3(1.6, 0.1, 0.5), "gun": "mount_sidecar_gun",
					"arc": Vector2(-20.0, 90.0), "swivel": 0.75,
					"shield": AABB(Vector3(-0.3, 0.88, -0.58), Vector3(0.6, 0.33, 0.16))}],
			"laden_speed": 0.97, "laden_accel": 0.92, "laden_turn": 0.95,
			# What a shot strikes: the bike, the tub and the third wheel's guard.
			"hull_boxes": [AABB(Vector3(-0.68, 0.1, -1.2), Vector3(0.36, 0.8, 2.15)),
					AABB(Vector3(0.06, 0.2, -0.92), Vector3(0.6, 0.6, 2.04)),
					AABB(Vector3(0.66, 0.0, 0.1), Vector3(0.24, 0.78, 0.84))] as Array[AABB],
			"body_color": Color(0.7, 0.61, 0.47), "footprint": Vector3(2.1, 1.3, 2.9), "watch_recharge": 20.0, "bay_scale": 0.9,
			"max_health": 320.0, "small_arms_share": 0.6},
			"Sidecar motorbike for two. Whoever rides in the tub fires a mounted gun from behind a shield. "
			+ "It is wide and slower than the other bikes, and the gun does not reach its left side.")
	# The Husky, a snow bike (DESIGN.md section 8, "New machines"): a ski in
	# front and a track behind. On snow and ice it keeps its grip (`snow_grip`)
	# where wheels slide, and it is quicker there than the Scrapper; anywhere
	# dry it drags (`dry_speed`) and is the slowest bike. Common enough for
	# Frostline, which gives no rare gear. Its seat, bars and boards are where
	# its model has them (`tools/blender/vehicles/husky.py`).
	register("bike_husky", "Husky", Rarity.UNCOMMON, 900, ["vehicle"],
			{"body": "sled", "max_speed": 25.0, "boost_speed": 33.0, "accel": 13.0, "turn_rate": 2.0,
			"full_turn_speed": 6.0, "brake_decel": 28.0, "max_slope": 40.0, "snow_grip": 0.95, "dry_speed": 0.76,
			"lean_amount": 0.3, "rider_lean": 0.25, "rider_hang": 0.3, "steer_view_angle": 0.3, "stand_lean": 0.05,
			"seat_offset": Vector3(0.0, 0.06, 0.2), "seat_point": Vector3(0.0, 0.9, 0.2),
			"grip_points": [Vector3(-0.34, 1.14, -0.36), Vector3(0.34, 1.14, -0.36)] as Array[Vector3],
			"peg_points": [Vector3(-0.27, 0.385, -0.02), Vector3(0.27, 0.385, -0.02)] as Array[Vector3],
			"cargo_points": [Vector3(0.0, 0.64, 1.02)] as Array[Vector3],
			"body_size": Vector3(0.7, 0.72, 2.5), "contact_span": Vector2(0.0, 0.92),
			"body_color": Color(0.7, 0.61, 0.47), "footprint": Vector3(1.3, 1.4, 3.1), "watch_recharge": 14.0,
			"max_health": 220.0, "small_arms_share": 0.6},
			"Snow bike with a ski and a track. It holds its line on snow and ice where wheels slide. "
			+ "On dry ground it drags and is slower than any other bike.")
	# The Javelin, a solo hoverbike (DESIGN.md section 8, "New machines"): the
	# fastest machine over open ground with no road, where the Comet bogs
	# down. It pays for it with the least health of any vehicle, a turn far
	# wider than the Raider's and no seat or crate behind. Its rider lies
	# along the hull; the seat, bars and pegs are where its model has them
	# (`tools/blender/vehicles/javelin.py`).
	register("bike_javelin", "Javelin", Rarity.RARE, 1700, ["vehicle", "hover"],
			{"model": "hoverbike", "body": "needle", "max_speed": 28.0, "boost_speed": 38.0, "accel": 17.0,
			"turn_rate": 1.4, "full_turn_speed": 7.0, "pivot_turn": 0.6, "coast_decel": 2.5,
			"brake_decel": 20.0, "max_slope": 30.0, "grip": 3.2, "max_slip": 0.4,
			"hang_time": 0.45, "launch_keep": 0.6, "downforce": 1.6, "hover_height": 0.45,
			"lean_amount": 0.5, "rider_lean": 1.38, "rider_hip_tip": 0.95, "rider_foot_level": 0.6, "rider_hang": 0.3, "steer_view_angle": 0.22,
			"seat_offset": Vector3(0.0, -0.4, 0.0), "seat_point": Vector3(0.0, 0.83, 0.54),
			"grip_points": [Vector3(-0.3, 0.99, -0.34), Vector3(0.3, 0.99, -0.34)] as Array[Vector3],
			"peg_points": [Vector3(-0.25, 0.58, 0.9), Vector3(0.25, 0.58, 0.9)] as Array[Vector3],
			"body_size": Vector3(0.7, 0.72, 2.9), "contact_span": Vector2(0.0, 0.9),
			# What a shot strikes: the thin hull and the engine behind it.
			"hull_boxes": [AABB(Vector3(-0.17, 0.42, -1.3), Vector3(0.34, 0.5, 2.15)),
					AABB(Vector3(-0.21, 0.6, 0.85), Vector3(0.42, 0.52, 0.75))] as Array[AABB],
			"body_color": Color(0.7, 0.61, 0.47), "footprint": Vector3(1.3, 1.3, 3.5), "watch_recharge": 12.0,
			"max_health": 130.0, "small_arms_share": 0.6},
			"Solo hoverbike. Nothing is faster over open ground with no road. "
			+ "It turns wide, and a few good hits wreck it.")
	# The rest of the agreed roster (DESIGN.md section 8). `max_health` and
	# the rest of the damage stats are `Vehicle`'s (its "Damage").
	# `watch_recharge` is the watch's wait after one is thrown (heavier is
	# slower), `footprint` the clear ground it needs to unpack, and
	# `bay_scale` how small it parks in the base's garage bay, and `weight`
	# (tonnes) whether thin ice bears it (`WorldDef.ice_holds`).
	register("rover_warden", "Warden Rover", Rarity.RARE, 2400, ["vehicle", "rover"],
			{"model": "rover", "max_speed": 23.0, "boost_speed": 28.0, "accel": 9.0, "turn_rate": 1.5,
			"full_turn_speed": 8.0, "brake_decel": 24.0, "lean_amount": -0.06, "rider_lean": 0.2,
			"body_size": Vector3(2.0, 1.4, 4.2), "seat_offset": Vector3(-0.4, 0.13, 0.25),
			"seat_point": Vector3(-0.4, 0.95, 0.25),
			"grip_points": [Vector3(-0.58, 1.27, -0.25), Vector3(-0.22, 1.27, -0.25)] as Array[Vector3],
			"peg_points": [Vector3(-0.52, 0.86, -0.5), Vector3(-0.28, 0.86, -0.5)] as Array[Vector3],
			"exit_offset": Vector3(-1.9, 0.1, 0.0), "body_color": Color(0.42, 0.48, 0.32),
			# Four up (Caleb's call): the driver, the roof gunner standing up
			# through the roof, and two behind, a little higher, holding the
			# roll hoop's bar. Each passenger makes it only a little slower.
			"passenger_seat": true, "seats": _rover_seats(),
			"laden_speed": 0.97, "laden_accel": 0.94, "laden_turn": 0.97, "laden_hang": 1.0,
			# Four salvage crates: two on the tail deck, one on each flank rack.
			"cargo_points": [Vector3(-0.48, 0.95, 1.95), Vector3(0.48, 0.95, 1.95),
					Vector3(-1.32, 0.55, -0.6), Vector3(1.32, 0.55, -0.6)] as Array[Vector3],
			"footprint": Vector3(2.3, 1.4, 4.4), "watch_recharge": 30.0, "bay_scale": 0.6, "weight": 3.0,
			# Armored low and open on top (the crew show over the sides), so small
			# arms barely scratch it; its wheels are what they can break.
			"max_health": 900.0, "small_arms_share": 0.2, "hull_height": 1.0, "wheel_health": 150.0},
			"Armored four-wheeler. Slow to turn and needs open ground, but it shrugs off rough terrain.")
	# The Circuit class's cars (DESIGN.md section 9, Meridian): a race
	# track's own machines, tagged "track", so nobody owns, stores or
	# carries one (`StashRules.storable`); they wait in a car track's pit
	# bays and race only cars. They take no damage (a race refuses it
	# anyway) and keep their crew in a crash, like a rover.
	register("car_kestrel", "Kestrel", Rarity.RARE, 0, ["vehicle", "car", "track"],
			{"model": "car", "body": "dart", "max_speed": 32.0, "boost_speed": 39.0, "accel": 19.0,
			"turn_rate": 2.6, "full_turn_speed": 5.0, "brake_decel": 34.0, "coast_decel": 4.0,
			"lean_amount": -0.02, "rider_lean": -0.15, "weight": 0.7,
			"body_size": Vector3(1.9, 0.95, 4.0), "seat_offset": Vector3(0.0, -0.5, 0.1),
			"seat_point": Vector3(0.0, 0.32, 0.1),
			"grip_points": [Vector3(-0.15, 0.6, -0.34), Vector3(0.15, 0.6, -0.34)] as Array[Vector3],
			"peg_points": [Vector3(-0.12, 0.3, -0.78), Vector3(0.12, 0.3, -0.78)] as Array[Vector3],
			"exit_offset": Vector3(1.5, 0.1, 0.1), "body_color": Color(0.9, 0.48, 0.2),
			"contact_span": Vector2(0.8, 1.28), "race": RACE_KESTREL},
			"Light open-wheel racer. Brakes late, turns in sharp and slides early: it wins in the corners.")
	register("car_bastion", "Bastion", Rarity.RARE, 0, ["vehicle", "car", "track"],
			{"model": "car", "body": "tourer", "max_speed": 33.0, "boost_speed": 41.0, "accel": 13.0,
			"turn_rate": 1.9, "aero_turn": 0.15, "full_turn_speed": 6.0, "brake_decel": 26.0,
			"coast_decel": 3.0, "lean_amount": -0.04, "rider_lean": 0.0, "weight": 1.4,
			"body_size": Vector3(2.0, 1.2, 4.8), "seat_offset": Vector3(-0.36, -0.42, 0.26),
			"seat_point": Vector3(-0.36, 0.4, 0.26),
			"grip_points": [Vector3(-0.52, 0.7, -0.24), Vector3(-0.2, 0.7, -0.24)] as Array[Vector3],
			"peg_points": [Vector3(-0.46, 0.32, -0.7), Vector3(-0.26, 0.32, -0.7)] as Array[Vector3],
			"exit_offset": Vector3(-1.7, 0.1, 0.1), "body_color": Color(0.3, 0.72, 0.7),
			"contact_span": Vector2(0.84, 1.48), "race": RACE_BASTION},
			"Heavy grand tourer. Pulls away on the straights, holds fast bends on its downforce and shoves "
			+ "lighter cars aside: it wins on the straights.")
	register("mech_bulwark", "Bulwark Mech", Rarity.EPIC, 4200, ["vehicle", "walker"],
			{"model": "mech", "max_speed": 9.0, "boost_speed": 13.0, "accel": 8.0, "turn_rate": 1.2,
			"pivot_turn": 1.0, "full_turn_speed": 3.0, "jump_speed": 9.0, "handbrake": false, "lean_amount": -0.03,
			"rider_lean": 0.2, "body_size": Vector3(1.9, 3.3, 1.9), "seat_offset": Vector3(0.0, 1.52, 0.15),
			"seat_point": Vector3(0.0, 2.3, 0.15),
			"grip_points": [Vector3(-0.25, 2.5, -0.38), Vector3(0.25, 2.5, -0.38)] as Array[Vector3],
			"peg_points": [Vector3(-0.16, 2.08, -0.5), Vector3(0.16, 2.08, -0.5)] as Array[Vector3],
			"exit_offset": Vector3(1.8, 0.1, 0.0), "body_color": Color(0.55, 0.52, 0.45),
			"footprint": Vector3(2.0, 3.0, 2.0), "watch_recharge": 60.0, "bay_scale": 0.6, "weight": 6.0,
			"max_health": 1000.0, "small_arms_share": 0.15, "weak_mult": 2.5},
			"Compact walker. Slow and heavy, turns on the spot and hops on jump-jets. Its power unit "
			+ "sits exposed on its back.")
	# Shown as the Shrike, so it no longer shares a name with the race car
	# (the Kestrel). The id stays, or saved jets and blueprints would be lost.
	register("jet_kestrel", "Shrike Jet", Rarity.EPIC, 4600, ["vehicle", "aircraft"],
			{"model": "jet", "max_speed": 45.0, "boost_speed": 60.0, "accel": 10.0, "turn_rate": 1.3,
			"full_turn_speed": 8.0, "takeoff_speed": 24.0, "stall_speed": 22.0, "climb_rate": 10.0, "handbrake": false,
			"lean_amount": 0.0, "rider_lean": 0.1, "body_size": Vector3(1.3, 1.5, 6.4),
			"seat_offset": Vector3(0.0, 0.52, -0.55), "seat_point": Vector3(0.0, 1.3, -0.55),
			"grip_points": [Vector3(-0.22, 1.47, -1.05), Vector3(0.22, 1.47, -1.05)] as Array[Vector3],
			"peg_points": [Vector3(-0.15, 0.9, -1.6), Vector3(0.15, 0.9, -1.6)] as Array[Vector3],
			"exit_offset": Vector3(1.6, 0.1, -0.5), "body_color": Color(0.6, 0.65, 0.72),
			"footprint": Vector3(5.0, 1.8, 6.6), "watch_recharge": 60.0, "bay_scale": 0.42, "weight": 3.5,
			"max_health": 320.0, "small_arms_share": 0.5},
			"Starfighter. Fast across the map and fragile; it cannot hover, and only flies in worlds with open skies.")
	# The ship flight prototype (docs/systems/ships.md): dev only, on the Test
	# Range and in the space sandbox. The jet's body and seat until ships have
	# models; `ship` is its flight in space (`ShipFlight`).
	register("ship_prototype", "Prototype Ship", Rarity.EPIC, 0, ["vehicle", "aircraft", "ship"],
			{"model": "jet", "max_speed": 45.0, "boost_speed": 60.0, "accel": 10.0, "turn_rate": 1.3,
			"full_turn_speed": 8.0, "takeoff_speed": 24.0, "stall_speed": 22.0, "climb_rate": 10.0, "handbrake": false,
			"lean_amount": 0.0, "rider_lean": 0.1, "body_size": Vector3(1.3, 1.5, 6.4),
			"seat_offset": Vector3(0.0, 0.52, -0.55), "seat_point": Vector3(0.0, 1.3, -0.55),
			"grip_points": [Vector3(-0.22, 1.47, -1.05), Vector3(0.22, 1.47, -1.05)] as Array[Vector3],
			"peg_points": [Vector3(-0.15, 0.9, -1.6), Vector3(0.15, 0.9, -1.6)] as Array[Vector3],
			"exit_offset": Vector3(1.6, 0.1, -0.5), "body_color": Color(0.72, 0.62, 0.45),
			"footprint": Vector3(5.0, 1.8, 6.6), "watch_recharge": 60.0, "bay_scale": 0.42, "weight": 3.5,
			"max_health": 320.0, "small_arms_share": 0.5,
			"ship": {"top_speed": 190.0, "turn_rate": 1.85, "boost_regen": 16.0}},
			"Test hull for flight in space. Development only.")
	# New vehicles made by `tools/new_item` go in above this line.

	# Blueprints (DESIGN.md section 10). Found in the PvP world and at stake
	# until they are home; once in a stash a blueprint is learned for good
	# and what it makes is crafted at the gunsmith bench (`Crafting`). A copy
	# of one already known is loot to sell. Never sold in a shop.
	_blueprint("bp_jetpack", "Jetpack Blueprint", Rarity.RARE, 300,
			"Plans for the jetpack. Craft the Mk2 and Mk3 from it with upgrade data.")
	_blueprint("bp_boots_thruster", "Thruster Boots Blueprint", Rarity.RARE, 300,
			"Plans for the thruster boots. Craft the Mk2 and Mk3 from it with upgrade data.")
	_blueprint("bp_wings_glide", "Glide Wings Blueprint", Rarity.RARE, 300,
			"Plans for the glide wings. Craft the Mk2 and Mk3 from it with upgrade data.")
	_blueprint("bp_dmr_longshot", "Longshot DMR Blueprint", Rarity.RARE, 250,
			"Plans for the Longshot DMR. Craft one whenever you have the parts, and the Mk2 and Mk3 with upgrade data.")
	_blueprint("bp_shotgun_breacher", "Breacher Shotgun Blueprint", Rarity.RARE, 250,
			"Plans for the Breacher Shotgun. Craft one whenever you have the parts, and the Mk2 and Mk3 with upgrade data.")
	_blueprint("bp_mech_bulwark", "Bulwark Mech Blueprint", Rarity.EPIC, 1200,
			"Plans for the Bulwark Mech. The only way to own one.")
	_blueprint("bp_jet_kestrel", "Shrike Jet Blueprint", Rarity.EPIC, 1200,
			"Plans for the Shrike Jet. The only way to own one.")
	# Expedition blueprints (DESIGN.md "Frostline"): new options, never a
	# higher Mk. Tagged "expedition", they turn up only where a world puts
	# them in its own loot tables, never from `WorldDef.roll_crafting_loot`.
	_blueprint("bp_frame_thermal", "Thermal Frame Blueprint", Rarity.RARE, 300,
			"Plans for a heated armor frame that keeps out the cold.", ["expedition"])
	_blueprint("bp_grip_glacier", "Glacier Grip Blueprint", Rarity.RARE, 250,
			"Plans for a grip that holds steady on the move.", ["expedition"])
	_blueprint("bp_muzzle_cryo_vent", "Cryo-Vent Barrel Blueprint", Rarity.RARE, 250,
			"Plans for a cold-vented barrel that tightens your shots.", ["expedition"])
	_blueprint("bp_grip_amber_coil", "Amber-Coil Stabilizer Blueprint", Rarity.RARE, 300,
			"Plans for a heated grip sleeve that steadies the kick.", ["expedition"])
	# The Spore Marsh's: melee options from its hollows (DESIGN.md "Spore Marsh").
	_blueprint("bp_blade_hook", "Hookblade Blueprint", Rarity.RARE, 250,
			"Plans for a hooked marsh blade that bites from behind.", ["expedition"])
	_blueprint("bp_spear_reed", "Reed Spear Blueprint", Rarity.RARE, 250,
			"Plans for a light, long marsh spear.", ["expedition"])
	# What a Mk2 or Mk3 craft spends. Worth nothing to a shop, so it is never
	# sold by accident; it is only kept if you get it home.
	register("upgrade_data", "Upgrade Data", Rarity.RARE, 0, ["upgrade_data"], {},
			"Combat data pulled from the war. Steps a blueprint up to Mk2 and Mk3 at the gunsmith bench.")

	# Consumables
	register("medkit", "Medkit", Rarity.COMMON, 60, ["consumable", "heal", "vendor"], {"heal": 50.0}, "Heals 50.")

	# Loot
	register("scrap_metal", "Scrap Metal", Rarity.COMMON, 25, ["material"])
	register("circuit_board", "Circuit Board", Rarity.UNCOMMON, 70, ["material"])
	register("power_cell", "Power Cell", Rarity.UNCOMMON, 110, ["material"])
	register("alloy_ingot", "Alloy Ingot", Rarity.RARE, 240, ["material"])
	register("targeting_chip", "Targeting Chip", Rarity.RARE, 320, ["augment"])
	register("reactor_core", "Reactor Core", Rarity.EPIC, 900, ["material"])
	# Crafting parts from the expedition world (DESIGN.md "Frostline"): every
	# Mk2 and Mk3 needs them, so they are what the gentle world is for.
	register("cryo_core", "Cryo Core", Rarity.UNCOMMON, 150, ["material"], {},
			"A sealed coolant core from the valley stations. Every Mk2 and Mk3 needs one to run cool.")
	register("glacial_alloy", "Glacial Alloy", Rarity.RARE, 280, ["material"], {},
			"Metal tempered in the deep cold. Every Mk3 is built on it.")
	register("engine_coil", "Engine Coil", Rarity.RARE, 450, ["material"], {},
			"A winding from the Stilled Engine, still faintly warm. Every Mk3 needs one.")
	# The Spore Marsh's goods (DESIGN.md "Spore Marsh"): what its wildlife
	# and forests pay, and what its melee blueprints are made from. Tagged
	# "wildlife": only wildlife drops them.
	register("stalker_fang", "Stalker Fang", Rarity.COMMON, 40, ["material", "wildlife"], {},
			"A hooked fang from a marsh stalker. Traders take them by the jar.")
	register("chitin_plate", "Shellback Chitin", Rarity.UNCOMMON, 120, ["material", "wildlife"], {},
			"A plate of shell, light and harder than steel.")
	register("spore_sac", "Spore Sac", Rarity.UNCOMMON, 150, ["material", "wildlife"], {},
			"A bloater's sac, sealed. Do not squeeze.")
	register("glowcap", "Glowcap", Rarity.RARE, 400, ["material", "wildlife"], {},
			"A cap from the heart of a fungus forest. It glows for weeks after it is cut.")
	register("lattice_shard", "Lattice Shard", Rarity.RELIC, 2500, ["relic"])
	# The Pit's Blade Tournament (DESIGN.md "Gladiator arena"): its champion's
	# weekly prize, for the trophy shelf. Earned, never sold or traded.
	register("trophy_blade_champion", "Blade Champion Trophy", Rarity.EPIC, 0, ["trophy"], {},
			"A blade crossed over the Pit's ring, cast for a week's Blade Tournament champion.")

	# Furniture and decorations for a home base. Bought from the Furnisher,
	# kept in the stash, never taken on a raid. "footprint" is the size in
	# meters and "color" the base color, for whatever displays them.
	_furniture("furn_table", "Mess Table", 120, Vector3(1.6, 0.8, 0.9), Color(0.42, 0.36, 0.3),
			"A steel table that has seen a lot of card games.")
	_furniture("furn_bunk", "Steel Bunk", 150, Vector3(2.0, 0.6, 0.9), Color(0.35, 0.38, 0.42),
			"Somewhere to sleep between drops.")
	_furniture("furn_locker", "Gear Locker", 200, Vector3(0.9, 1.9, 0.5), Color(0.3, 0.4, 0.35),
			"Dented, lockable, yours.")
	_furniture("furn_couch", "Salvaged Couch", 250, Vector3(2.0, 0.8, 0.9), Color(0.5, 0.25, 0.2),
			"Pulled from a wreck and surprisingly comfortable.")
	_furniture("furn_workbench", "Workbench", 300, Vector3(1.8, 0.9, 0.8), Color(0.45, 0.4, 0.3),
			"A place to strip, clean and admire your gear.")
	_furniture("furn_armor_stand", "Armor Stand", 300, Vector3(0.7, 1.8, 0.7), Color(0.4, 0.4, 0.45),
			"Shows off a frame at full height.")
	_furniture("furn_weapon_rack", "Weapon Rack", 350, Vector3(1.8, 1.6, 0.4), Color(0.3, 0.3, 0.33),
			"Wall rack for the weapons you are proudest of.")
	_furniture("furn_trophy_case", "Trophy Case", 500, Vector3(1.4, 1.9, 0.5), Color(0.55, 0.45, 0.25),
			"Glass-fronted case for the rarest things you have brought home.", Rarity.UNCOMMON)
	_furniture("decor_lamp", "Work Lamp", 60, Vector3(0.3, 1.5, 0.3), Color(1.0, 0.85, 0.55),
			"Warm light on a tripod.", Rarity.COMMON, true)
	_furniture("decor_plant", "Potted Fern", 70, Vector3(0.5, 0.9, 0.5), Color(0.25, 0.55, 0.3),
			"Something green that is not trying to kill you.", Rarity.COMMON, true)
	_furniture("decor_rug", "Woven Rug", 80, Vector3(2.4, 0.03, 1.6), Color(0.55, 0.3, 0.25),
			"Takes the chill off a concrete floor.", Rarity.COMMON, true)
	_furniture("decor_banner", "War Banner", 100, Vector3(1.0, 1.8, 0.05), Color(0.7, 0.2, 0.15),
			"Hang your colors.", Rarity.COMMON, true)
	_furniture("decor_neon", "Neon Sign", 180, Vector3(1.2, 0.5, 0.1), Color(0.2, 0.9, 1.0),
			"Buzzes a little. Glows a lot.", Rarity.UNCOMMON, true)

	# Clothing. Cosmetic only: an outfit item in the stash unlocks the
	# character customizer outfits listed in its "outfits" stat (the ids the
	# customizer uses, one per body build that has the outfit). It fits no
	# loadout slot, so it never goes on a raid and is never lost.
	_outfit("outfit_scout", "Scout Outfit", 150, ["m_Adventurer"], "Hard-wearing field clothes.")
	_outfit("outfit_punk", "Punk Outfit", 200, ["m_Punk", "f_Punk"], "Loud, torn and proud of it.")
	_outfit("outfit_sellsword", "Sellsword Outfit", 300, ["f_Medieval"], "Old-world leathers for hired blades.",
			Rarity.UNCOMMON)
	_outfit("outfit_envoy", "Envoy Outfit", 350, ["f_Formal"], "Formal wear that says you are not here to shoot.",
			Rarity.UNCOMMON)
	_outfit("outfit_suit", "Suit", 350, ["m_Suit", "f_Suit"], "For when the deal matters more than the fight.",
			Rarity.UNCOMMON)
	_outfit("outfit_trooper", "Trooper Outfit", 400, ["m_Swat", "f_Soldier"], "Fatigues and webbing. Looks the part.",
			Rarity.UNCOMMON)

	# Armor paints (`ArmorPaint`): cosmetic like clothing, a colour scheme
	# for armor frames picked at the base's armor stands. The Tailor sells
	# the plain ones; the earned ones are Relic loot from the hardest fights.
	_paint_item("paint_ashen", "Ashen Paint", 250, "ashen", "Weathered grey with a warm glow.")
	_paint_item("paint_desert", "Desert Paint", 250, "desert", "Sand and coyote brown.")
	_paint_item("paint_woodland", "Woodland Paint", 250, "woodland", "Olive drab with a green glow.")
	_paint_item("paint_night", "Night Ops Paint", 350, "night", "Blue-black plates for the dark.")
	_paint_item("paint_arctic", "Arctic Paint", 450, "arctic", "Snow white over a cold blue glow.", Rarity.UNCOMMON)
	_paint_item("paint_cobalt", "Cobalt Paint", 450, "cobalt", "Deep blue plates, a pale glow.", Rarity.UNCOMMON)
	_paint_item("paint_crimson", "Crimson Paint", 600, "crimson", "Blood red plates. Hard to miss.", Rarity.UNCOMMON)
	_paint_item("paint_hazard", "Hazard Paint", 600, "hazard", "Warning yellow over black.", Rarity.UNCOMMON)
	_paint_item("paint_warlord", "Warlord Paint", 1500, "warlord",
			"Black and gold, stripped off a fallen warlord. Only Ashfront's warlords carry it.", Rarity.RELIC)
	_paint_item("paint_warden", "Heart Warden Paint", 1500, "warden",
			"Ice white and frozen blue, from the Heart Warden's vault deep in the Engine.", Rarity.RELIC)
	_paint_item("paint_lamplighter", "Lamplighter Paint", 1500, "lamplighter",
			"Slate steel and lamp amber, for walking every beacon to the Engine's Heart in one life.", Rarity.RELIC)
	_paint_item("paint_legion", "Legion Paint", 1500, "legion",
			"Navy and gunmetal. The Legion gives it only to the contractors it calls Champion.", Rarity.RELIC)
	_paint_item("paint_tide", "Tide Paint", 1500, "tide",
			"Rust and dust. The Tide gives it only to the contractors it calls Champion.", Rarity.RELIC)
	_paint_item("paint_spore", "Spore Paint", 1500, "spore",
			"Moss green and glowing gills, taken off the Grey Matriarch in the Spore Marsh.", Rarity.RELIC)

	# Thruster trails (`RigTrail`): cosmetic, the colour every rig's nozzles
	# burn in, picked at the base's rig stands. The Tailor sells the plain
	# ones; the earned ones are Relic loot from the hardest fights in the sky.
	_trail_item("trail_ember", "Ember Trail", 300, "ember", "Rig flames in a hot orange.")
	_trail_item("trail_toxic", "Toxic Trail", 300, "toxic", "Rig flames in a chemical green.")
	_trail_item("trail_violet", "Violet Trail", 450, "violet", "Rig flames in a deep violet.", Rarity.UNCOMMON)
	_trail_item("trail_redline", "Redline Trail", 450, "redline", "Rig flames in a hard red.", Rarity.UNCOMMON)
	_trail_item("trail_magma", "Magma Trail", 1500, "magma",
			"Red flames with a molten gold heart, taken off the warlord who holds the highest mesa over the lava.",
			Rarity.RELIC)
	_trail_item("trail_leviathan", "Leviathan Trail", 1500, "leviathan",
			"Gold flames with a white-hot heart, from the hold of a downed sky warship.", Rarity.RELIC)


## Registers a weapon attachment for `slot` (also its tag: see `Loadout.SLOTS`).
func _attachment(id: String, display_name: String, rarity: Rarity, value: int, slot: String, vendor: bool,
		stats: Dictionary, description: String) -> void:
	var tags := ["attachment", slot]
	if vendor:
		tags.append("vendor")
	register(id, display_name, rarity, value, tags, stats, description)


## The Warden Rover's three passenger seats (`Vehicle.seats`): the front
## passenger beside the driver, and two behind on raised seats.
func _rover_seats() -> Array:
	# The roof gun (DESIGN.md "Vehicles": a roof turret, Caleb's call for the
	# Dune Sea): the gunner stands up through the roof behind the front
	# seats, head and shoulders out, on the gun's grips.
	var out: Array = [{"offset": Vector3(0.0, 0.7, 0.6), "point": Vector3(0.0, 1.55, 0.6),
			"grips": [Vector3(-0.2, 1.95, 0.05), Vector3(0.2, 1.95, 0.05)] as Array[Vector3],
			"pegs": [Vector3(-0.15, 0.95, 0.6), Vector3(0.15, 0.95, 0.6)] as Array[Vector3],
			"lean": 0.0, "exit": Vector3(1.9, 0.1, 0.6), "gun": "mount_roof_gun"}]
	for side: float in [-1.0, 1.0]:
		var x := side * 0.4
		out.append({"offset": Vector3(x, 0.23, 1.4), "point": Vector3(x, 1.05, 1.4),
				"grips": [Vector3(x - 0.18, 1.42, 0.84), Vector3(x + 0.18, 1.42, 0.84)] as Array[Vector3],
				"pegs": [Vector3(x - 0.12, 0.9, 0.9), Vector3(x + 0.12, 0.9, 0.9)] as Array[Vector3],
				"lean": 0.15, "exit": Vector3(side * 1.9, 0.1, 1.4)})
	return out


## Registers a blueprint (see `core/progression/crafting.gd` for what it makes).
func _blueprint(id: String, display_name: String, rarity: Rarity, value: int, description: String,
		extra_tags: Array = []) -> void:
	register(id, display_name, rarity, value, ["blueprint"] + extra_tags, {}, description)


## Registers a clothing item that unlocks the customizer outfits `outfits`.
func _outfit(id: String, display_name: String, value: int, outfits: Array, description: String,
		rarity: Rarity = Rarity.COMMON) -> void:
	register(id, display_name, rarity, value, ["cosmetic", "vendor"], {"outfits": outfits}, description)


## Registers an armor paint item that unlocks the paint `paint` (an
## `ArmorPaint.PAINTS` id). Shop paints carry "vendor"; earned ones (Relic)
## do not, so only their content hands them out.
func _paint_item(id: String, display_name: String, value: int, paint: String, description: String,
		rarity: Rarity = Rarity.COMMON) -> void:
	var tags := ["cosmetic", "paint"]
	if rarity <= Rarity.UNCOMMON:
		tags.append("vendor")
	register(id, display_name, rarity, value, tags, {"paint": paint}, description)


## Registers a thruster trail item that unlocks the trail `trail` (a
## `RigTrail.TRAILS` id). Shop trails carry "vendor"; earned ones (Relic) do
## not, so only their content hands them out.
func _trail_item(id: String, display_name: String, value: int, trail: String, description: String,
		rarity: Rarity = Rarity.COMMON) -> void:
	var tags := ["cosmetic", "trail"]
	if rarity <= Rarity.UNCOMMON:
		tags.append("vendor")
	register(id, display_name, rarity, value, tags, {"trail": trail}, description)


## Registers a home base piece. Small pieces are also tagged "decor".
func _furniture(id: String, display_name: String, value: int, footprint: Vector3, color: Color,
		description: String, rarity: Rarity = Rarity.COMMON, decor := false) -> void:
	var tags := ["furniture", "vendor"]
	if decor:
		tags.append("decor")
	register(id, display_name, rarity, value, tags, {"footprint": footprint, "color": color}, description)


## A higher tier of a flight rig: the Mk1 `base` rig's stats with its
## strength scaled up by `RIG_TIER_STEP` once per tier above Mk1. Which
## stats are the strength is the rig's `RIG_STRENGTH` list: a stat named there
## grows, and one named with a leading "-" shrinks (a heat cost or a wait).
## Integer stats (charges) round. Tiers above Mk1 are crafted, never sold or
## handed out, so the base's "vendor" and "starter" tags are not copied.
func _rig_tier(id: String, display_name: String, rarity: Rarity, value: int, base: String, tier: int,
		description: String) -> void:
	var stats := item_stats(base).duplicate()
	var scale := pow(RIG_TIER_STEP, tier - 1)
	for entry: String in RIG_STRENGTH[base]:
		var shrink := entry.begins_with("-")
		var stat := entry.trim_prefix("-")
		var value_now: Variant = stats[stat]
		var scaled: float = float(value_now) / scale if shrink else float(value_now) * scale
		if stat == "max_charges":
			# Boots: one more charge a tier (Caleb's call), not 15% of four.
			stats[stat] = int(value_now) + tier - 1
		elif typeof(value_now) == TYPE_INT:
			stats[stat] = roundi(scaled)
		else:
			stats[stat] = snappedf(scaled, 0.01)
	stats["tier"] = tier
	var tags: Array = get_item(base).get("tags", []).filter(func(tag: String) -> bool:
			return tag != "vendor" and tag != "starter")
	register(id, display_name, rarity, value, tags, stats, description)


## A higher tier of a gun: the Mk1 `base` gun's stats with its handling
## (`WEAPON_HANDLING`) improved by `WEAPON_TIER_STEP` once per tier above
## Mk1. A stat the base leaves at the `Gun` default is read from there. The
## magazine rounds, and a Mk3 always holds at least one round more; spare
## rounds grow with it. Damage, rate of fire and spread never change.
## Crafted, never sold or dropped, so "vendor" and "starter" are not copied.
func _weapon_tier(id: String, display_name: String, rarity: Rarity, value: int, base: String, tier: int,
		description: String) -> void:
	var stats := item_stats(base).duplicate()
	var probe := Gun.new()
	var gain := 1.0 + WEAPON_TIER_STEP * (tier - 1)
	for entry: String in WEAPON_HANDLING:
		var shrink := entry.begins_with("-")
		var stat := entry.trim_prefix("-")
		var now := float(stats.get(stat, probe.get(stat)))
		if now <= 0.0:
			continue  # Not used by this gun (no falloff).
		if stat == "mag_size":
			var mag := int(now)
			var grown := maxi(roundi(mag * gain), mag + (1 if tier >= 3 else 0))
			var spare := int(stats.get("reserve_ammo", probe.reserve_ammo))
			stats["mag_size"] = grown
			stats["ammo_in_mag"] = grown
			stats["reserve_ammo"] = roundi(spare * float(grown) / mag)
		else:
			stats[stat] = snappedf(now / gain if shrink else now * gain, 0.01)
	probe.free()
	stats["tier"] = tier
	var tags: Array = get_item(base).get("tags", []).filter(func(tag: String) -> bool:
			return tag != "vendor" and tag != "starter")
	register(id, display_name, rarity, value, tags, stats, description)


## Tags also pick the mastery track an item trains: "rifle", "blink", "frame_heavy"
## and so on (see core/progression/mastery_db.gd).
## `stats` are applied to the weapon, rig or actor when the item is equipped.
func register(id: String, display_name: String, rarity: Rarity, value: int, tags: Array,
		stats: Dictionary = {}, description: String = "") -> void:
	_items[id] = {
		"id": id,
		"name": display_name,
		"rarity": rarity,
		"value": value,
		"tags": tags,
		"stats": stats,
		"description": description,
	}


func has_item(id: String) -> bool:
	return _items.has(id)


## Every registered item id, in the order they were registered.
func all_ids() -> Array:
	return _items.keys()


func get_item(id: String) -> Dictionary:
	return _items.get(id, {})


func item_name(id: String) -> String:
	return get_item(id).get("name", id)


func item_value(id: String) -> int:
	return get_item(id).get("value", 0)


func item_rarity(id: String) -> int:
	return get_item(id).get("rarity", Rarity.COMMON)


func has_tag(id: String, tag: String) -> bool:
	# Asked many times a frame by every body's pose, so nothing is built for
	# a missing answer.
	var item: Variant = _items.get(id)
	return item != null and tag in item["tags"]


func item_stats(id: String) -> Dictionary:
	return get_item(id).get("stats", {})


func item_description(id: String) -> String:
	return get_item(id).get("description", "")


func rarity_name(id: String) -> String:
	return RARITY_NAMES[item_rarity(id)]


func total_value(ids: Array) -> int:
	var total := 0
	for id: String in ids:
		total += item_value(id)
	return total


## Picks one item id from a weighted table: [{ "id": String, "weight": float }].
## Anything the launch holds back (`LaunchScope`) is never picked: the rest
## share its weight.
func roll(table: Array, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	var last := ""
	for entry: Dictionary in table:
		if LaunchScope.holds_item(entry.id):
			continue
		total += entry.weight
		last = entry.id
	if total <= 0.0:
		return ""
	var pick := rng.randf() * total
	for entry: Dictionary in table:
		if LaunchScope.holds_item(entry.id):
			continue
		pick -= entry.weight
		if pick <= 0.0:
			return entry.id
	return last


## "3x Scrap Metal, 1x Power Cell" style summary, most valuable first.
func summarize(ids: Array) -> String:
	if ids.is_empty():
		return "nothing"
	var counts := {}
	for id: String in ids:
		counts[id] = counts.get(id, 0) + 1
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return item_value(a) > item_value(b))
	var parts: Array[String] = []
	for id: String in keys:
		parts.append("%dx %s" % [counts[id], item_name(id)])
	return ", ".join(parts)


# The Mk1 flight rigs (Caleb's balance pass, DESIGN.md section 5). Each rig
# has one job and one weakness; tune them here. Heat is out of 100.

## Jetpack: height and hover. Hover burns `heat_per_sec` (8 s on a full
## bar), climbing 1.5x and boosting 2.5x (about 3 s). Climbs at 8 m/s to a
## 40 m ceiling, cruises at 14 and boosts at 18 m/s. Cools in 4 s on the
## ground. Steady in the air (+10% spread), half fall damage, clumsy under a
## roof, seen 120 m away on scans and thermal.
## Race profiles (DESIGN.md section 9): the tuning a vehicle races on in a
## race world, set on it by `Vehicle.apply_race_profile`, so combat balance
## never moves a lap time. Every Street machine lands within 3% of its class
## average round Coilrun; `tests/race_bench.gd` measures it. Each keeps its
## own character: the Scrapper corners and brakes harder, the Raider is
## quicker flat out and drifts.
const RACE_SCRAPPER := {
	"max_speed": 27.0, "boost_speed": 34.0, "accel": 16.0, "turn_rate": 2.5,
	"full_turn_speed": 6.0, "brake_decel": 32.0, "coast_decel": 4.0,
}
const RACE_RAIDER := {
	"max_speed": 28.0, "boost_speed": 35.0, "accel": 16.0, "turn_rate": 2.4,
	"full_turn_speed": 5.0, "brake_decel": 22.0, "coast_decel": 2.5,
}
## The Circuit class: the Kestrel corners and brakes harder, the Bastion
## is quicker flat out and holds fast bends on its downforce (`aero_turn`).
## Held within 3% of each other by `tests/race_bench.gd`.
const RACE_KESTREL := {
	"max_speed": 32.0, "boost_speed": 39.0, "accel": 19.0, "turn_rate": 2.6,
	"full_turn_speed": 5.0, "brake_decel": 34.0, "coast_decel": 4.0,
}
const RACE_BASTION := {
	"max_speed": 33.0, "boost_speed": 41.0, "accel": 13.0, "turn_rate": 1.9, "aero_turn": 0.15,
	"full_turn_speed": 6.0, "brake_decel": 26.0, "coast_decel": 3.0,
}

const JETPACK_MK1 := {
	"thrust_accel": 36.0, "max_rise_speed": 8.0, "fly_speed": 14.0, "boost_speed": 22.0,
	"boost_turn_rate": 1.0, "boost_turn_bleed": 0.12, "cruise_turn_rate": 1.0,
	"earned_drag": 2.5, "dive_speed": 28.0, "dive_sink": 18.0, "dive_accel": 9.0,
	"late_burn_rise": 18.0, "late_burn_heat": 2.5,
	"heat_per_sec": 12.5, "hover_heat_mult": 1.0, "cruise_heat_mult": 1.0, "climb_heat_mult": 1.3,
	"boost_heat_mult": 0.18, "cool_per_sec": 25.0, "coast_cool": 25.0, "ceiling": 40.0,
	"flight_aim": 0.1, "fall_damage_mult": 0.5, "scan_range": 120.0, "indoor_mult": 0.5,
	"heavy_lift": true, "gust_mult": 0.6, "noise_range": 60.0,
	"special": "burn", "special_cooldown": 20.0, "special_windup": 0.1, "special_distance": 12.0,
	"special_time": 0.6, "special_heat": 30.0, "special_radius": 2.5, "special_shove": 10.0, "special_stagger": 0.6,
	"tier": 1, "weight": 6.0,
}

## Thruster boots: the suit flier (DESIGN.md "Hero flight", Caleb's call):
## the quickest rig. Held aim in the air hovers on the heel jets (about 7 s
## of heat), held Space climbs at 7.5 m/s to a 36 m ceiling, and held Shift
## cruises: high up a flat, fast 18 m/s hero dive (`boost_speed`, about
## 45 s a bar), within `skate_reach` of the ground the 18 m/s skate (about
## 45 s too). The kicks stay: 4 charges for hops (14.5 m/s up, 14 m/s the
## way you steer) and 14 m/s air dashes, one back every 1.5 s. 15% faster on
## foot, no fall damage, a 0.2 s graze window on every dash, +10% spread
## hovering, full use indoors, quiet, seen only 30 m away on scans and
## thermal.
const BOOTS_MK1 := {
	"thrust_accel": 36.0, "max_rise_speed": 7.5, "fly_speed": 14.0, "boost_speed": 19.0,
	"boost_turn_rate": 3.4, "boost_turn_bleed": 0.05, "boost_accel": 26.0, "boost_launch_accel": 48.0,
	"cruise_turn_rate": 2.6, "fly_accel": 34.0,
	"heat_per_sec": 14.3, "hover_heat_mult": 1.0, "cruise_heat_mult": 1.0, "climb_heat_mult": 1.3,
	"boost_heat_mult": 0.155, "cool_per_sec": 25.0, "coast_cool": 25.0,
	"burst_velocity": 14.5, "burst_heat": 0.0, "burst_push": 14.0,
	"max_charges": 4, "charge_time": 1.5,
	"air_dash_speed": 14.0, "air_dash_time": 0.3,
	"air_dash_heat": 0.0, "air_dash_cooldown": 0.25, "ground_speed_mult": 1.15, "flight_aim": 0.0,
	"fall_damage_mult": 0.0, "graze_window": 0.2, "scan_range": 30.0, "indoor_mult": 1.0,
	"ceiling": 36.0, "gust_mult": 0.25, "skate_speed": 19.0, "skate_heat": 2.2, "wall_kick": 9.0, "wall_kick_push": 7.0,
	"earned_drag": 2.5, "slope_speed": 25.0, "slope_pull": 22.0, "slope_kick_push": 4.0,
	"wall_chain_push": 2.0, "flip_keep": 0.85, "rhythm_rest": 1.2, "rhythm_least": 0.4,
	"noise_range": 12.0, "special": "lunge", "special_cooldown": 12.0, "special_windup": 0.15,
	"special_distance": 10.0, "special_time": 0.35, "special_shove": 9.0, "special_stagger": 0.6,
	"tier": 1, "weight": 2.0,
}

## Glide wings: distance and speed. A free launch, then a 20 m/s glide that
## dives to 30 (DESIGN.md "Hero flight": the fastest cruise), held level on
## Shift (a soar, `soar_accel`), on about 55 s of glide stamina (`glide_heat`; a plain glide spends none, Caleb's call: free glide, fuel for power) that refills in 5 s on the ground only. A small boost tank (2 s of thrust, +10 m/s in all, or a small lift
## looking up) that refills at 0.2 a second unless burned, 4 s later after running dry. Aim held in the air flaps a hover
## (`flap_hover`) on the same stamina, about 6.5 s of it, Space climbing at
## 7 m/s, +20% spread, any gun; indoors that hover is all they do (no
## glide). Poor aim gliding (+50% spread), sidearm only while gliding, 5%
## slower on foot, no fall damage out of a glide, seen 80 m away.
const WINGS_MK1 := {
	"burst_velocity": 14.0, "burst_heat": 0.0, "launch_once": true,
	"cool_per_sec": 20.0, "ground_cool_only": true, "glide_heat": 1.82, "glide_cool": 0.0, "soar_accel": 8.0,
	"glide_fall_speed": 1.2, "glide_speed": 20.0, "glide_dive_gain": 0.5, "glide_turn_rate": 2.4,
	"glide_dive_accel": 5.0, "stoop_fall": 24.0, "stoop_speed": 34.0, "pull_keep": 0.85, "pull_clean_keep": 0.95,
	"swoop_keep": 0.8, "swoop_clean_keep": 0.93, "hug_reach": 4.0, "hug_fuel": 0.08, "wingover_time": 0.6,
	"stall_sink": 6.0, "air_dash_speed": 12.0, "air_dash_heat": 0.0, "air_dash_cooldown": 1.0,
	"glide_boost": 10.0, "glide_boost_climb": 6.0, "glide_boost_heat": 0.0,
	"fuel_max": 2.0, "fuel_regen": 0.2, "fuel_empty_delay": 4.0,
	"glide_sidearm_only": true, "slide_landing_speed": 18.0, "ground_speed_mult": 0.95,
	"flight_aim": 1.5, "fall_damage_mult": 1.0, "scan_range": 80.0, "indoor_mult": 0.0,
	"ceiling": 34.0, "gust_mult": 1.0, "noise_range": 30.0,
	"flap_hover": true, "thrust_accel": 30.0, "max_rise_speed": 7.0, "heat_per_sec": 15.4,
	"hover_heat_mult": 1.0, "climb_heat_mult": 1.3, "fly_speed": 6.0, "coast_cool": 0.0,
	"indoor_hover": 1.0, "hover_aim": 1.2,
	"special": "dive", "special_cooldown": 20.0, "special_windup": 0.25, "special_time": 3.0,
	"special_speed": 34.0, "special_accel": 40.0, "special_radius": 3.5, "special_stagger": 0.9,
	"tier": 1, "weight": 4.0,
}

## What a higher tier improves on each rig: its strength only (see
## `_rig_tier`; "-" lowers a cost or a wait). Jetpacks get more hover, heat
## and height, and climb faster; boots one more charge, a faster refill and
## harder dashes and sideways kicks; wings a stronger boost, more glide time
## and a tighter turn, but never a faster glide (Caleb's call): every
## tier cruises at 20 m/s, so over a long run a bike stays faster, and only
## a Mk3's boost keeps pace with one for a moment.
## A gun's handling: what a higher Mk improves (`_weapon_tier`), a leading
## "-" for a stat that shrinks (a wait or a kick). Never damage, rate of
## fire or spread (DESIGN.md "Weapon Mk cap").
const WEAPON_HANDLING: Array[String] = ["mag_size", "-reload_time", "-recoil_kick_deg", "max_range",
	"falloff_start", "falloff_end"]

const RIG_STRENGTH := {
	"jetpack_mk1": ["-heat_per_sec", "cool_per_sec", "coast_cool", "ceiling", "max_rise_speed", "thrust_accel", "-special_cooldown",
		"dive_accel", "-late_burn_heat"],
	"boots_thruster": ["max_charges", "-charge_time", "-skate_heat", "air_dash_speed", "burst_push", "-special_cooldown"],
	"wings_glide": ["glide_boost", "-glide_heat", "glide_turn_rate", "glide_boost_climb", "-special_cooldown",
		"glide_dive_accel"],
}
