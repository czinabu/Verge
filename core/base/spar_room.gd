extends Node3D
## The sparring room (Caleb: "a separate space by the shooting range"): a
## room of its own off the right of the firing range's lobby, with a mat, a
## partner standing on it, a wall of plates to pick the move and the
## partner's weapon from, and a board that keeps the score. The partner
## throws that one move again and again and says over its head how each
## answer went (`sparring.gd`).
##
## A piece of the base like its flight drills: `HomeBase._build_static` makes
## one and `HomeBase` ticks it. It is the one place in a base where a hit is
## real (`can_damage`), and even here nobody dies of one: both are held at
## 1 health while a set runs and are whole again for every try and after it.
## Practice pays nothing and goes on no record.
##
## The partner is only in your own game: guests in your base do not see it,
## and in a base you visit there is none.
##
## Load with `const SparRoom := preload("res://core/base/spar_room.gd")`.

const Sparring := preload("res://core/base/sparring.gd")
const Human := preload("res://core/visual/human.gd")
const ACCENT := Color(1.0, 0.62, 0.22)
const INK := Color(0.6, 0.95, 1.0)
const GOOD := Color(0.35, 1.0, 0.6)
const BAD := Color(1.0, 0.45, 0.3)
## What answers each move, on the board while it is picked.
const TIPS := {
	"light": "Raise your guard as the cut comes in,\nnot as it starts.",
	"heavy": "A slow blow: wait for it,\nthen parry or roll.",
	"kick": "No guard stops a kick.\nStep back, roll or strike first.",
	"feint": "Some heavies are let go.\nGuard only the real ones.",
	"mixed": "Any of them, untold.\nRead it off the body.",
}
## What the partner wears besides its weapon.
const KIT: Array[String] = ["plate_light", "visor_scav"]

## How long an answer stays over the partner's head (s), and how far over it (m).
var call_time := 1.4
var call_above := 0.42

var base: HomeBase
var move := "light"
var weapon := "blade_scrap"
var partner: Actor
## The set being fought, or null.
var sparring: Sparring
## The last set's score, "" before the first.
var last := ""
var plates: Array[Plate] = []
var board: Label3D
var caller: Label3D

var _fighter: Actor
var _called := 0
var _call_left := 0.0
var _rng := RandomNumberGenerator.new()


## One plate on the picking wall: a move, a weapon, or the one that starts
## and stops a set.
class Plate:
	extends Interactable

	var room: SparRoom
	## "move", "weapon" or "start".
	var kind := ""
	var id := ""
	var lit: Node3D
	var word: Label3D

	func get_prompt() -> String:
		if room.base.read_only:
			return "Sparring partner"
		match kind:
			"move":
				return "[F] Practice: %s" % Sparring.MOVE_NAMES[id]
			"weapon":
				return "[F] Partner's weapon: %s" % ItemDB.item_name(id)
		return "[F] Start sparring" if room.sparring == null else "[F] Stop sparring"

	func interact(actor: Actor) -> void:
		if room.base.read_only or actor != room.base.player:
			return
		match kind:
			"move":
				room.pick(id, room.weapon)
			"weapon":
				room.pick(room.move, id)
			_:
				if room.sparring == null:
					room.start()
				else:
					room.stop()

	func show_state() -> void:
		var on := id == (room.move if kind == "move" else room.weapon) if kind != "start" else room.sparring != null
		lit.visible = on
		word.modulate = Color(0.03, 0.06, 0.08) if on else INK
		if kind == "start":
			word.text = "STOP" if on else "START"


const SparRoom := preload("res://core/base/spar_room.gd")


## Builds the room into `p_base`.
func setup(p_base: HomeBase) -> void:
	base = p_base
	name = "SparRoom"
	base.add_child(self)
	_rng.randomize()
	_build_shell()
	_build_plates()
	_build_board()
	caller = Label3D.new()
	caller.name = "SparCall"
	caller.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	caller.pixel_size = 0.0016
	caller.font_size = 96
	caller.outline_size = 18
	caller.visible = false
	add_child(caller)
	_show()


# --- What it is made of -------------------------------------------------------

func _build_shell() -> void:
	var size := base.spar_size
	var mid := base.spar_middle()
	var half := size * 0.5
	var west := mid.x - half.x
	var shell := Node3D.new()
	shell.name = "SparShell"
	add_child(shell)
	base._into = shell
	# The floor runs under the range's wall, through the doorway.
	base._floor(Vector2(size.x + 0.5, size.z), mid - Vector3(0.25, 0, 0))
	base._ceiling(Vector2(size.x, size.z), mid, size.y)
	for side: float in [-1.0, 1.0]:
		base._wall(Vector3(size.x + 0.5, size.y, 0.5), mid + Vector3(0.25, half.y, side * (half.z + 0.25)), Vector3(0, 0, -side))
	base._wall(Vector3(0.5, size.y, size.z), mid + Vector3(half.x + 0.25, half.y, 0), Vector3.LEFT)
	# The range's own side wall is the fourth: panelled on this side too,
	# either side of the doorway.
	var door_z := -base.range_from() - base.spar_door.x
	var door_half := base.spar_door.y * 0.5
	for span: Vector2 in [Vector2(mid.z - half.z, door_z - door_half), Vector2(door_z + door_half, mid.z + half.z)]:
		base._trim(Vector3(0.5, size.y, span.y - span.x), Vector3(west - 0.25, half.y, (span.x + span.y) * 0.5), Vector3.RIGHT)
	var steel := Color(0.2, 0.21, 0.23)
	var high := base.spar_door.z
	for side: float in [-1.0, 1.0]:
		shell.add_child(base._part(Vector3(0.06, high, 0.14), Vector3(west + 0.03, high * 0.5, door_z + side * (door_half + 0.07)), steel))
	shell.add_child(base._part(Vector3(0.06, 0.14, base.spar_door.y + 0.28), Vector3(west + 0.03, high + 0.07, door_z), steel))
	var plate := base._name_plate("Sparring", base._spot(Vector3(west, 0, door_z), -PI / 2.0), ACCENT, high)
	shell.add_child(plate)
	# The mat, and a ring round the partner's mark.
	var mat := 7.6
	shell.add_child(base._part(Vector3(mat, 0.016, mat), mid + Vector3(0, 0.008, 0), Color(0.075, 0.08, 0.09)))
	for side: float in [-1.0, 1.0]:
		shell.add_child(base._part(Vector3(mat, 0.02, 0.06), mid + Vector3(0, 0.01, side * (mat * 0.5 - 0.03)), ACCENT, true))
		shell.add_child(base._part(Vector3(0.06, 0.02, mat - 0.12), mid + Vector3(side * (mat * 0.5 - 0.03), 0.01, 0), ACCENT, true))
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.94
	torus.outer_radius = 3.0
	torus.rings = 64
	torus.ring_segments = 4
	ring.mesh = torus
	ring.scale.y = 0.2
	var chalk := StandardMaterial3D.new()
	chalk.albedo_color = Color(0.6, 0.62, 0.64)
	ring.material_override = chalk
	ring.position = mid + Vector3(0, 0.017, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_child(ring)
	base._into = null
	if Look.enabled:
		Look.merge_pieces(shell, false, true)
		for side: float in [-1.0, 1.0]:
			var light := Look.lamp(base._lit(Color(1.0, 0.94, 0.85)), 3.0, 10.0)
			light.position = mid + Vector3(0, size.y - 0.5, side * 2.6)
			shell.add_child(light)


## The picking wall, right of the way in: a row of moves, a row of weapons
## and the plate that starts it.
func _build_plates() -> void:
	var size := base.spar_size
	var mid := base.spar_middle()
	var wall := Node3D.new()
	wall.name = "SparPlates"
	wall.transform = base._spot(Vector3(mid.x - size.x * 0.5 + 3.0, 0, mid.z + size.z * 0.5), PI)
	add_child(wall)
	wall.add_child(base._part(Vector3(4.3, 1.9, 0.08), Vector3(0, 1.55, 0.09), Color(0.1, 0.11, 0.12)))
	wall.add_child(base._part(Vector3(4.18, 1.78, 0.02), Vector3(0, 1.55, 0.135), Color(0.02, 0.05, 0.07), true))
	var heads := [["PRACTICE", 2.3], ["PARTNER'S WEAPON", 1.72]]
	for head: Array in heads:
		var text := base._label(head[0], INK.darkened(0.2), 0.1)
		text.outline_size = 0
		text.position = Vector3(0, head[1], 0.15)
		wall.add_child(text)
	for i in Sparring.MOVES.size():
		var id: String = Sparring.MOVES[i]
		_plate(wall, "move", id, str(Sparring.MOVE_NAMES[id]).to_upper(), Vector3((i - 2) * 0.8, 2.03, 0.17), Vector2(0.74, 0.3), 0.11)
	for i in Sparring.WEAPONS.size():
		var id: String = Sparring.WEAPONS[i]
		_plate(wall, "weapon", id, ItemDB.item_name(id).replace(" ", "\n"), Vector3((i - 2.5) * 0.67, 1.42, 0.17), Vector2(0.62, 0.36), 0.09)
	_plate(wall, "start", "", "START", Vector3(0, 0.92, 0.17), Vector2(1.6, 0.34), 0.17)


func _plate(wall: Node3D, kind: String, id: String, text: String, at: Vector3, size: Vector2, high: float) -> void:
	var plate := Plate.new()
	plate.room = self
	plate.kind = kind
	plate.id = id
	plate.name = "SparPlate_%s" % (id if id != "" else kind)
	plate.position = at
	base._add_collision(plate, Vector3(size.x, size.y, 0.06), Vector3.ZERO)
	plate.add_child(base._part(Vector3(size.x, size.y, 0.05), Vector3.ZERO, Color(0.13, 0.15, 0.17)))
	plate.lit = base._part(Vector3(size.x - 0.03, size.y - 0.03, 0.01), Vector3(0, 0, 0.026), INK, true)
	plate.add_child(plate.lit)
	plate.word = base._label(text, INK, high)
	plate.word.outline_size = 0
	# Printed on the plate: its colour turns with the light behind it.
	plate.word.set_meta("holo", false)
	plate.word.position = Vector3(0, 0, 0.034)
	plate.add_child(plate.word)
	wall.add_child(plate)
	plates.append(plate)


## The score, on the wall across from the way in, off to one side so the
## partner's words never hang in front of it as you come in.
func _build_board() -> void:
	var size := base.spar_size
	var mid := base.spar_middle()
	var frame := Node3D.new()
	frame.name = "SparBoard"
	frame.transform = base._spot(mid + Vector3(size.x * 0.5 - 0.16, 2.5, -3.2), -PI / 2.0)
	add_child(frame)
	frame.add_child(base._part(Vector3(4.2, 1.7, 0.12), Vector3(0, 0, -0.08), Color(0.1, 0.11, 0.12)))
	frame.add_child(base._part(Vector3(4.0, 1.5, 0.02), Vector3(0, 0, -0.01), Color(0.02, 0.05, 0.07), true))
	board = base._label("", INK, 0.19)
	board.name = "SparText"
	board.outline_size = 0
	board.position = Vector3(0, 0, 0.02)
	frame.add_child(board)


# --- Sparring -----------------------------------------------------------------

func pick(p_move: String, p_weapon: String) -> void:
	stop()
	move = Sparring.clean_move(p_move)
	weapon = Sparring.clean_weapon(p_weapon)
	if _has_partner():
		Loadout.refit(partner, _kit())
	_show()


## Starts a set with whoever's base it is. Their blade comes out for it, or
## their fists if they own none.
func start() -> void:
	stop()
	var player := base.player
	if base.read_only or player == null or not is_instance_valid(player) or player.is_dead:
		return
	if not _has_partner():
		_bring_partner()
	_fighter = player
	if Sparring.blade_of(player) == null:
		var blade := player.blade_index()
		player._draw_weapon(blade if blade >= 0 else Actor.FISTS)
	for who: Actor in [_fighter, partner]:
		who.health.min_health = 1.0
	sparring = Sparring.new(move, _fighter, partner, base.to_global(base.spar_middle()), _rng)
	_called = 0
	_show()


## Ends the set, if there is one, and puts both right again.
func stop() -> void:
	if sparring == null:
		return
	last = sparring.summary()
	sparring.close()
	sparring = null
	for who: Variant in [_fighter, partner]:
		if who == null or not is_instance_valid(who):
			continue
		var actor := who as Actor
		actor.health.min_health = 0.0
		if not actor.is_dead:
			actor.health.health = actor.health.max_health
			actor.health.armor = actor.health.max_armor
			actor.stamina = actor.max_stamina
	_fighter = null
	_show()


## Whether this blow is part of a set (`HomeBase.can_damage`).
func can_damage(source: Actor, target: Actor) -> bool:
	return sparring != null and _has_partner() \
			and ((source == _fighter and target == partner) or (source == partner and target == _fighter))


## Before the actors' own ticks, so the partner's presses are this tick's.
func tick(player: Actor, delta: float) -> void:
	var here := base.to_local(player.global_position)
	var in_room := base.in_spar_room(here)
	# Drawn only from where its doorway can be seen.
	visible = in_room or base.owns("firing_range") and (base.in_range(here) or base.in_corridor(here))
	if sparring != null:
		if player != _fighter or not in_room or not _has_partner() or player.is_dead or partner.is_dead:
			stop()
		elif sparring.tick(delta):
			if sparring.finished:
				stop()
			else:
				_show()
	if in_room and not base.read_only and not _has_partner():
		_bring_partner()
	elif _has_partner() and not in_room and not base.in_range(here):
		# Out of sight: it costs nothing while nobody is there.
		partner.queue_free()
		partner = null
	if _has_partner() and sparring == null:
		_idle(player)
	_show_call(delta)


func _has_partner() -> bool:
	return partner != null and is_instance_valid(partner) and not partner.is_queued_for_deletion()


func _kit() -> Array[String]:
	return ([weapon] as Array[String]) + KIT


func _bring_partner() -> void:
	partner = Actor.new()
	partner.name = "SparringPartner"
	partner.display_name = Sparring.PARTNER
	partner.position = base.spar_middle() + Vector3(0, 0.1, 0)
	partner.ground_map = base
	add_child(partner)
	Loadout.equip(partner, _kit())
	Loadout.arrive_unarmed(partner)
	Look.set_appearance(partner, Human.for_name(Sparring.PARTNER))


## Between sets it stands on its mark, weapon away, and watches you.
func _idle(player: Actor) -> void:
	var cmd := partner.cmd
	cmd.primary = false
	cmd.primary_pressed = false
	cmd.secondary = false
	cmd.kick_pressed = false
	cmd.switch_weapon = ActorCommand.HOLSTER if partner.active_weapon_index != -1 else -1
	var to := player.global_position - partner.global_position
	to.y = 0.0
	if to.length() > 0.5:
		cmd.yaw = atan2(-to.x, -to.z)
		cmd.aim_dir = to.normalized()
	var home := base.to_global(base.spar_middle()) - partner.global_position
	home.y = 0.0
	cmd.move = Vector2.ZERO
	if home.length() > 0.3:
		var local := Basis(Vector3.UP, cmd.yaw).inverse() * home
		cmd.move = Vector2(local.x, -local.z).limit_length(0.6)


# --- What it says -------------------------------------------------------------

## The words over the partner's head: the answer while it is `fresh`, else
## what it waits for, or nothing.
static func words(spar: Dictionary, fresh: bool) -> String:
	if fresh and str(spar.get("word", "")) != "":
		var note := str(spar.get("note", ""))
		return str(spar["word"]) + ("\n" + note if note != "" else "")
	return str(spar.get("hint", ""))


func _show_call(delta: float) -> void:
	if sparring == null or not _has_partner():
		caller.visible = false
		return
	var spar := sparring.view()
	if int(spar["answers"]) != _called:
		_called = int(spar["answers"])
		_call_left = call_time
	_call_left = maxf(_call_left - delta, 0.0)
	var fresh := _call_left > 0.0
	var text := words(spar, fresh)
	caller.visible = text != ""
	if caller.text != text:
		caller.text = text
	caller.modulate = HoloText.holo_color((GOOD if spar["good"] else BAD) if fresh else INK)
	caller.global_position = partner.global_position + Vector3(0, partner.stand_height + call_above, 0)


## The plates and the board, when something on them changed.
func _show() -> void:
	for plate in plates:
		plate.show_state()
	var title := "%s   %s" % [str(Sparring.MOVE_NAMES[move]).to_upper(), ItemDB.item_name(weapon)]
	if sparring != null:
		var spar := sparring.view()
		board.text = "%s\nTRY %d OF %d    RIGHT %d\nPut your weapon away to stop" % [title, spar["tries"], spar["of"], spar["right"]]
	else:
		board.text = "%s\n%s" % [title, TIPS[move] if last == "" else last + "\n" + str(TIPS[move])]
