extends BotBrain
## The mind of the sparring partner in a bout (`spar_fight.gd`): the blade
## fighting every enemy in the game has (`BotBrain`), pointed at one person
## and set to one of three levels. It never looks for anyone else, so a guest
## at the ringside is safe from it.
##
## Load with `const SparBrain := preload("res://core/base/spar_brain.gd")`.

const LEVELS: Array[String] = ["rookie", "fighter", "master"]
const LEVEL_NAMES := {"rookie": "Rookie", "fighter": "Fighter", "master": "Master"}
## What each level is told about on the board.
const TIPS := {
	"rookie": "Slow to swing and slow to guard.\nLearn the distance.",
	"fighter": "Guards, kicks and feints.\nMake it miss, then answer.",
	"master": "Reads your habits and parries.\nNever swing the same way twice.",
}
## How each level fights: `BotBrain`'s own tuning, set over a plain bot's.
## "uses_kit" is a bot that fights as a person does: it strings its cuts and
## a light does not stun it, as it would not stun a friend.
const TUNING := {
	"rookie": {"reaction_time": 0.9, "guard_skill": 0.2, "parry_share": 0.15, "guard_reaction": 0.3,
			"heavy_share": 0.15, "kick_chance": 0.0, "feint_chance": 0.0, "heavy_feint_chance": 0.0,
			"string_chance": 0.1, "melee_dodge_chance": 0.0, "dash_chance": 0.0, "melee_tempo": 1.4},
	"fighter": {"reaction_time": 0.45, "guard_skill": 0.5, "parry_share": 0.35, "guard_reaction": 0.2,
			"heavy_share": 0.25, "kick_chance": 0.25, "feint_chance": 0.12, "heavy_feint_chance": 0.12,
			"melee_dodge_chance": 0.15, "dash_chance": 0.3, "uses_kit": true},
	"master": {"reaction_time": 0.2, "guard_skill": 0.88, "parry_share": 0.75, "guard_reaction": 0.1, "guard_lead_jitter": 0.04,
			"heavy_share": 0.3, "kick_chance": 0.4, "feint_chance": 0.25, "heavy_feint_chance": 0.25,
			"melee_dodge_chance": 0.25, "dash_chance": 0.5, "uses_kit": true},
}

var level := "fighter"
var foe: Actor


static func clean_level(value: Variant) -> String:
	return str(value) if str(value) in LEVELS else LEVELS[1]


func _ready() -> void:
	super()
	for key: String in TUNING[level]:
		set(key, TUNING[level][key])


## One against one: it never waits its turn, and the ring is its ground.
func _may_attack(_dist: float) -> bool:
	return true


func _refresh_hunt() -> void:
	_hunting = true


func _may_close(_point: Vector3) -> bool:
	return true


func _find_target() -> Actor:
	return foe if foe != null and is_instance_valid(foe) and not foe.is_dead else null
