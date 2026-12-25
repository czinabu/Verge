extends Node3D
## The sparring room (Caleb: "a separate space by the shooting range", then
## bigger, with bouts): a hall of its own off the right of the firing range's
## lobby, with a ring on the floor, a corner post at each end of it, two
## walls of plates and a board that keeps the score. Three things are done
## in it:
##   - practice: the partner throws one move again and again and says over
##     its head how each answer went (`sparring.gd`);
##   - a bout with the partner, who fights back at one of three levels
##     (`spar_brain.gd`);
##   - a bout with a friend in the same base online: each takes a corner.
## The rounds and the score are `spar_bout.gd`, the fighting `spar_fight.gd`.
##
## A piece of the base like its flight drills: `HomeBase._build_static` makes
## one and `HomeBase` ticks it. It is the one place in a base where a hit is
## real (`can_damage`), and even here nobody dies of one: both are held at
## 1 health and are whole again for every try and round and after it. It pays
## nothing and goes on no record.
##
## The partner comes when it is called and is only in your own game: guests
## in your base do not see it, and in a base you visit there is none.
##
## Load with `const SparRoom := preload("res://core/base/spar_room.gd")`.

const Sparring := preload("res://core/base/sparring.gd")
const SparBout := preload("res://core/base/spar_bout.gd")
const SparBrain := preload("res://core/base/spar_brain.gd")
const SparFight := preload("res://core/base/spar_fight.gd")
const Human := preload("res://core/visual/human.gd")
## The partner's name on the card of a bout.
const PARTNER_ID := "partner"
## The two corners a bout is fought from, by colour.
const CORNERS: Array[Color] = [Color(0.25, 0.75, 1.0), Color(1.0, 0.36, 0.3)]
const CORNER_NAMES: Array[String] = ["Blue corner", "Red corner"]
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
## How high the board's letters are (m), and how many of them fit a line: a
## longer line (two long names) makes them all smaller.
const BOARD_TEXT := 0.44
const BOARD_LINE := 34

## How long an answer stays over the partner's head (s), and how far over it (m).
var call_time := 1.4
var call_above := 0.42
## The ring on the floor, a square this wide (m).
var ring_size := 13.0

var base: HomeBase
var move := "light"
var weapon := "blade_scrap"
var partner: Actor
## The set being practiced, or null.
var sparring: Sparring
## How well the partner fights in a bout (`SparBrain.LEVELS`).
var level := "fighter"
## How many rounds win a bout (`SparBout.GOALS`).
var goal := 3
## The bout in the ring, whoever is in it.
var fight: SparFight
var posts: Array[Post] = []
## The last set's score, "" before the first.
var last := ""
var plates: Array[Plate] = []
var board: Label3D
var caller: Label3D

## The card of a bout with the partner, which this game keeps itself.
var _own: SparBout
var _brain: SparBrain
var _shown := []
var _leaving := false
## The last bout's result, "" before the first.
var _result := ""
var _fighter: Actor
var _called := 0
var _call_left := 0.0
var _rng := RandomNumberGenerator.new()


## One plate on the walls: a move, a weapon, a level or a number of rounds to
## pick, or one that starts something.
class Plate:
	extends Interactable

	var room: SparRoom
	## "move", "weapon", "level", "goal", "start" (practice), "bout" or
	## "partner" (calls it and sends it away).
	var kind := ""
	var id := ""
	var lit: Node3D
	var word: Label3D

	func get_prompt() -> String:
		if kind == "goal":
			return "First to %s" % id if room.fight.is_on() else "[F] Bouts: first to %s" % id
		if room.base.read_only:
			return "Sparring partner"
		if room.ring_taken() and kind in ["start", "bout", "partner"]:
			return "The ring is taken"
		match kind:
			"move":
				return "[F] Practice: %s" % Sparring.MOVE_NAMES[id]
			"weapon":
				return "[F] Partner's weapon: %s" % ItemDB.item_name(id)
			"level":
				return "[F] Partner: %s" % SparBrain.LEVEL_NAMES[id]
			"bout":
				return "[F] Fight the partner" if not room.fight.is_on() else "[F] Give up the bout"
			"partner":
				return "[F] Send the partner away" if room._has_partner() else "[F] Call the partner"
		return "[F] Start practice" if room.sparring == null else "[F] Stop practice"

	func interact(actor: Actor) -> void:
		if actor != room.base.player:
			return
		if kind == "goal":
			room.pick_goal(int(id))
			return
		if room.base.read_only or (room.ring_taken() and kind in ["start", "bout", "partner"]):
			return
		match kind:
			"move":
				room.pick(id, room.weapon)
			"weapon":
				room.pick(room.move, id)
			"level":
				room.pick_level(id)
			"bout":
				if room.fight.is_on():
					room.end_bout()
				else:
					room.start_bout()
			"partner":
				if room._has_partner():
					room.send_away()
				else:
					room.stop()
					room._bring_partner()
					room._show()
			_:
				if room.sparring == null:
					room.start()
				else:
					room.stop()

	func show_state() -> void:
		var on := false
		match kind:
			"move":
				on = id == room.move
			"weapon":
				on = id == room.weapon
			"level":
				on = id == room.level
			"goal":
				on = int(id) == room.goal
			"start":
				on = room.sparring != null
				word.text = "STOP" if on else "START PRACTICE"
			"bout":
				on = room._own != null
				word.text = "GIVE UP" if on else "FIGHT"
			"partner":
				word.text = "SEND AWAY" if room._has_partner() else "CALL PARTNER"
		lit.visible = on
		word.modulate = Color(0.03, 0.06, 0.08) if on else INK


## A corner of the ring: taking one offers a bout to whoever is in the base
## with you, and it starts when someone takes the other.
class Post:
	extends Interactable

	var room: SparRoom
	var corner := 0
	var lamp: Node3D
	var word: Label3D

	func _init() -> void:
		super()
		collision_layer |= Actor.LAYER_WORLD

	func holder() -> String:
		return str(room.fight.card["fighters"][corner])

	func get_prompt() -> String:
		var title := CORNER_NAMES[corner]
		if holder() == room.base.my_id:
			return "[F] Give up the bout" if room.fight.is_on() else "[F] Leave the %s" % title.to_lower()
		if holder() != "":
			return "%s: %s" % [title, room.fight.card["names"][corner]]
		if not room.base.spar_online:
			return "%s: spar a friend here when you are both online" % title
		if room.fight.is_on():
			return title
		return "[F] Take the %s" % title.to_lower()

	func interact(actor: Actor) -> void:
		if actor != room.base.player or not room.base.spar_online:
			return
		if holder() == room.base.my_id:
			room.base.spar_asked.emit("leave", 0)
		elif holder() == "" and not room.fight.is_on():
			room.stop()
			room.base.spar_asked.emit("take", corner)

	func show_state() -> void:
		var name_now := str(room.fight.card["names"][corner])
		word.text = name_now.to_upper() if holder() != "" else "OPEN"
		lamp.visible = holder() != ""


const SparRoom := preload("res://core/base/spar_room.gd")


## Builds the room into `p_base`.
func setup(p_base: HomeBase) -> void:
	base = p_base
	name = "SparRoom"
	base.add_child(self)
	_rng.randomize()
	fight = SparFight.new(base, SparBout.clean(base.spar_card))
	fight.beaten.connect(_on_beaten)
	fight.struck.connect(func(hit: Array) -> void: base.spar_struck.emit(hit))
	_build_shell()
	await base._step()
	_build_posts()
	_build_plates()
	await base._step()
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
	# The mat, its edge, and a ring round the middle.
	var mat := ring_size
	shell.add_child(base._part(Vector3(mat, 0.016, mat), mid + Vector3(0, 0.008, 0), Color(0.075, 0.08, 0.09)))
	for side: float in [-1.0, 1.0]:
		shell.add_child(base._part(Vector3(mat, 0.02, 0.06), mid + Vector3(0, 0.01, side * (mat * 0.5 - 0.03)), ACCENT, true))
		shell.add_child(base._part(Vector3(0.06, 0.02, mat - 0.12), mid + Vector3(side * (mat * 0.5 - 0.03), 0.01, 0), ACCENT, true))
	var chalk := StandardMaterial3D.new()
	chalk.albedo_color = Color(0.6, 0.62, 0.64)
	for radius: float in [1.0, 4.6]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = radius - 0.06
		torus.outer_radius = radius
		torus.rings = 64
		torus.ring_segments = 4
		ring.mesh = torus
		ring.scale.y = 0.2
		ring.material_override = chalk
		ring.position = mid + Vector3(0, 0.017, 0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.add_child(ring)
	# Each fighter's corner is painted on the mat in its colour.
	for i in 2:
		var at := corner_at(i) + Vector3(0, 0.0, 0)
		var inward := Vector3(signf(mid.x - at.x), 0, signf(mid.z - at.z))
		for arm: Array in [[Vector3(2.4, 0.004, 0.16), Vector3(1.4, 0.018, 0.2)], [Vector3(0.16, 0.004, 2.2), Vector3(0.2, 0.018, 1.5)]]:
			var off: Vector3 = arm[1]
			shell.add_child(base._part(arm[0], at + Vector3(inward.x * off.x, off.y, inward.z * off.z), CORNERS[i], true))
	# A frame of lights hung over the ring.
	var over := size.y - 1.0
	var span := mat * 0.62
	for side: float in [-1.0, 1.0]:
		for bar: Array in [[Vector3(span + 0.2, 0.18, 0.2), Vector3(0, over, side * span * 0.5)], [Vector3(0.2, 0.18, span), Vector3(side * span * 0.5, over, 0)]]:
			shell.add_child(base._part(bar[0], mid + bar[1], steel))
			shell.add_child(base._part(Vector3(bar[0].x - 0.1, 0.02, bar[0].z - 0.1), mid + bar[1] - Vector3(0, 0.1, 0), base._lit(Color(1.0, 0.94, 0.85)), true))
		for end: float in [-1.0, 1.0]:
			shell.add_child(base._part(Vector3(0.06, 1.0, 0.06), mid + Vector3(side * span * 0.5, over + 0.5, end * span * 0.5), steel))
	# Benches for whoever watches, along the far wall.
	for side: float in [-1.0, 1.0]:
		var bench := mid + Vector3(side * 3.4, 0, -half.z + 0.55)
		base._box(Vector3(4.8, 0.1, 0.55), bench + Vector3(0, 0.43, 0), base._shell("wall"))
		for leg: float in [-1.9, 1.9]:
			base._box(Vector3(0.12, 0.38, 0.45), bench + Vector3(leg, 0.19, 0), base._shell("wall"))
	base._into = null
	if Look.enabled:
		Look.merge_pieces(shell, false, true)
		for side: float in [-1.0, 1.0]:
			var light := Look.lamp(base._lit(Color(1.0, 0.94, 0.85)), 5.0, 17.0)
			light.position = mid + Vector3(0, size.y - 1.3, side * 5.0)
			shell.add_child(light)


## Where a fighter's corner of the ring is (local to the base): the blue one
## by the way in, the red one across from it.
func corner_at(corner: int) -> Vector3:
	var out := ring_size * 0.5
	return base.spar_middle() + (Vector3(-out, 0, out) if corner == 0 else Vector3(out, 0, -out))


## A post at each corner of the ring: two to fight from, two that only mark it.
func _build_posts() -> void:
	var steel := Color(0.2, 0.21, 0.23)
	var out := ring_size * 0.5
	for side: float in [-1.0, 1.0]:
		base._into = self
		base._box(Vector3(0.24, 1.15, 0.24), base.spar_middle() + Vector3(side * out, 0.575, side * out), base._shell("wall"))
		base._into = null
	for i in 2:
		var post := Post.new()
		post.room = self
		post.corner = i
		post.name = "SparCorner_%d" % i
		post.position = corner_at(i)
		base._add_collision(post, Vector3(0.36, 1.25, 0.36), Vector3(0, 0.625, 0))
		post.add_child(base._part(Vector3(0.3, 1.15, 0.3), Vector3(0, 0.575, 0), steel))
		post.add_child(base._part(Vector3(0.34, 0.06, 0.34), Vector3(0, 1.0, 0), CORNERS[i], true))
		post.lamp = base._part(Vector3(0.22, 0.1, 0.22), Vector3(0, 1.2, 0), CORNERS[i], true)
		post.add_child(post.lamp)
		post.word = base._label("", CORNERS[i].lightened(0.3), 0.2)
		post.word.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		post.word.position = Vector3(0, 1.6, 0)
		post.add_child(post.word)
		add_child(post)
		posts.append(post)


## The picking walls, right of the way in: the partner to fight nearest the
## door, and beside it the moves to practice one at a time.
func _build_plates() -> void:
	var size := base.spar_size
	var mid := base.spar_middle()
	var west := mid.x - size.x * 0.5
	var south := mid.z + size.z * 0.5
	var wall := _panel("SparPlates", Vector3(west + 4.0, 0, south), Vector2(4.3, 2.45), 1.52,
			[["SPARRING PARTNER", 2.6], ["ITS WEAPON", 1.98], ["BOUTS: FIRST TO", 1.33]])
	for i in SparBrain.LEVELS.size():
		var id: String = SparBrain.LEVELS[i]
		_plate(wall, "level", id, str(SparBrain.LEVEL_NAMES[id]).to_upper(), Vector3((i - 1) * 1.34, 2.33, 0.17), Vector2(1.28, 0.3), 0.13)
	for i in Sparring.WEAPONS.size():
		var id: String = Sparring.WEAPONS[i]
		_plate(wall, "weapon", id, ItemDB.item_name(id).replace(" ", "\n"), Vector3((i - 2.5) * 0.67, 1.69, 0.17), Vector2(0.62, 0.36), 0.09)
	for i in SparBout.GOALS.size():
		_plate(wall, "goal", str(SparBout.GOALS[i]), str(SparBout.GOALS[i]), Vector3((i - 1) * 1.34, 1.08, 0.17), Vector2(1.28, 0.28), 0.15)
	_plate(wall, "bout", "", "FIGHT", Vector3(-0.67, 0.6, 0.17), Vector2(2.62, 0.4), 0.2)
	_plate(wall, "partner", "", "CALL PARTNER", Vector3(1.38, 0.6, 0.17), Vector2(1.3, 0.4), 0.11)
	var drill := _panel("SparDrills", Vector3(west + 9.2, 0, south), Vector2(4.3, 1.5), 1.75, [["PRACTICE ONE MOVE", 2.3]])
	for i in Sparring.MOVES.size():
		var id: String = Sparring.MOVES[i]
		_plate(drill, "move", id, str(Sparring.MOVE_NAMES[id]).to_upper(), Vector3((i - 2) * 0.8, 1.95, 0.17), Vector2(0.74, 0.34), 0.11)
	_plate(drill, "start", "", "START PRACTICE", Vector3(0, 1.4, 0.17), Vector2(2.4, 0.4), 0.17)


## One dark panel on the near wall, `size` across and centred `up` the wall,
## with its headings ([words, height]).
func _panel(called: String, at: Vector3, size: Vector2, up: float, heads: Array) -> Node3D:
	var wall := Node3D.new()
	wall.name = called
	wall.transform = base._spot(at, PI)
	add_child(wall)
	wall.add_child(base._part(Vector3(size.x, size.y, 0.08), Vector3(0, up, 0.09), Color(0.1, 0.11, 0.12)))
	wall.add_child(base._part(Vector3(size.x - 0.12, size.y - 0.12, 0.02), Vector3(0, up, 0.135), Color(0.02, 0.05, 0.07), true))
	for head: Array in heads:
		var text := base._label(head[0], INK.darkened(0.2), 0.1)
		text.outline_size = 0
		text.position = Vector3(0, head[1], 0.15)
		wall.add_child(text)
	return wall


func _plate(wall: Node3D, kind: String, id: String, text: String, at: Vector3, size: Vector2, high: float) -> void:
	var plate := Plate.new()
	plate.room = self
	plate.kind = kind
	plate.id = id
	plate.name = "SparPlate_%s" % ("goal_" + id if kind == "goal" else (id if id != "" else kind))
	plate.position = at
	base._add_collision(plate, Vector3(size.x, size.y, 0.06), Vector3.ZERO)
	plate.add_child(base._part(Vector3(size.x, size.y, 0.05), Vector3.ZERO, Color(0.13, 0.15, 0.17)))
	# Turned down, or its glow washes out the word on it.
	plate.lit = base._part(Vector3(size.x - 0.03, size.y - 0.03, 0.01), Vector3(0, 0, 0.026), INK.darkened(0.55), true)
	plate.add_child(plate.lit)
	plate.word = base._label(text, INK, high)
	plate.word.outline_size = 0
	# Printed on the plate: its colour turns with the light behind it.
	plate.word.set_meta("holo", false)
	plate.word.position = Vector3(0, 0, 0.034)
	plate.add_child(plate.word)
	wall.add_child(plate)
	plates.append(plate)


## The score, high on the wall across from the way in, to be read from
## anywhere in the ring.
func _build_board() -> void:
	var size := base.spar_size
	var mid := base.spar_middle()
	var frame := Node3D.new()
	frame.name = "SparBoard"
	frame.transform = base._spot(mid + Vector3(size.x * 0.5 - 0.16, 3.35, 0), -PI / 2.0)
	add_child(frame)
	frame.add_child(base._part(Vector3(7.2, 2.5, 0.12), Vector3(0, 0, -0.08), Color(0.1, 0.11, 0.12)))
	frame.add_child(base._part(Vector3(7.0, 2.3, 0.02), Vector3(0, 0, -0.01), Color(0.02, 0.05, 0.07), true))
	board = base._label("", INK, BOARD_TEXT)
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
	end_bout()
	var player := base.player
	if base.read_only or ring_taken() or player == null or not is_instance_valid(player) or player.is_dead:
		return
	if not _has_partner():
		_bring_partner()
	_fighter = player
	if Sparring.blade_of(player) == null:
		var blade := player.blade_index()
		player._draw_weapon(blade if blade >= 0 else Actor.FISTS)
	for who: Actor in [_fighter, partner]:
		who.health.min_health = 1.0
	_result = ""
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
	# A press left on it would swing at nobody.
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


# --- Bouts --------------------------------------------------------------------

func pick_level(p_level: String) -> void:
	end_bout()
	level = SparBrain.clean_level(p_level)
	_show()


## What the next bout is fought to: everyone's to pick in a shared base, so
## there it is the server's to say (`take_card`).
func pick_goal(rounds: int) -> void:
	if fight.is_on() or rounds not in SparBout.GOALS:
		return
	if base.spar_online:
		base.spar_asked.emit("goal", rounds)
	else:
		goal = rounds
	_show()


## Whether people hold the ring, so the partner stays out of it.
func ring_taken() -> bool:
	return _own == null and (fight.card["fighters"] as Array).any(func(id: String) -> bool: return id != "")


## A bout with the partner, who comes if it was not here.
func start_bout() -> void:
	stop()
	end_bout()
	if base.read_only or ring_taken() or base.player == null or not is_instance_valid(base.player) or base.player.is_dead:
		return
	if not _has_partner():
		_bring_partner()
	last = ""
	_result = ""
	_own = SparBout.new()
	_own.goal = goal
	_own.take(base.my_id, "You", 0)
	_own.take(PARTNER_ID, Sparring.PARTNER, 1)
	_brain = SparBrain.new()
	_brain.name = "Brain"
	_brain.level = level
	_brain.foe = base.player
	# Never the same bout twice.
	_brain.seed_value = _rng.randi()
	_brain.set_physics_process(false)
	partner.add_child(_brain)
	fight.take_card(_own.view())
	_show()


## Gives up a bout with the partner, if there is one.
func end_bout() -> void:
	if _own == null:
		return
	_own.leave(base.my_id)
	_settle()


## The partner's bout moved on: a new round, or it is over.
func _settle() -> void:
	var card := _own.view()
	if not _own.is_on():
		_own = null
		_result = result_words(card["last"])
		if is_instance_valid(_brain):
			_brain.get_parent().remove_child(_brain)
			_brain.queue_free()
		_brain = null
	fight.take_card(card)
	if _own == null and base.spar_online:
		# Whoever took a corner meanwhile.
		fight.take_card(SparBout.clean(base.spar_card))
	_show()


## The server's card for this base's ring: who holds which corner, and how
## it stands. A bout between people takes the ring from the partner.
func take_card(data: Dictionary) -> void:
	var card := SparBout.clean(data)
	goal = card["goal"]
	if _own != null:
		if int(card["round"]) <= 0:
			_show()
			return
		end_bout()
	if int(card["round"]) > 0:
		stop()
		send_away()
	var was_on := fight.is_on()
	fight.take_card(card)
	if was_on and not fight.is_on() and not (card["last"] as Dictionary).is_empty():
		_result = result_words(card["last"])
	_show()


func _on_beaten(id: String, of_round: int) -> void:
	if _own != null:
		_own.beaten(id, of_round)
		_settle()
	else:
		base.spar_asked.emit("beaten", of_round)


## The body of a fighter on the card, or null.
func body_of(id: String) -> Actor:
	var body: Variant = partner if id == PARTNER_ID else (base.player if id == base.my_id else base.guests.get(id))
	return body if body != null and is_instance_valid(body) else null


## Whether `actor` is one of the two in a bout.
func in_bout(actor: Actor) -> bool:
	return fight.is_on() and (fight.card["fighters"] as Array).any(func(id: String) -> bool: return body_of(id) == actor)


func send_away() -> void:
	stop()
	end_bout()
	if _has_partner():
		partner.queue_free()
	partner = null
	_show()


## Whether this blow is part of a set or a bout (`HomeBase.can_damage`).
func can_damage(source: Actor, target: Actor) -> bool:
	if fight.can_damage(source, target):
		return true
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
	if fight.is_on() or ring_taken():
		_tick_bout(player, in_room, delta)
	elif not in_room:
		_leaving = false
	if _has_partner() and not in_room and not base.in_range(here):
		# Out of sight: it costs nothing while nobody is there.
		send_away()
	if _has_partner() and sparring == null and not (_brain != null and fight.live):
		_idle(player)
	_show_call(delta)


func _tick_bout(player: Actor, in_room: bool, delta: float) -> void:
	if _own != null and (not in_room or not _has_partner() or player.is_dead):
		end_bout()
		return
	if _own == null and base.my_id in fight.card["fighters"]:
		# Walking out gives up the corner: asked once, the server answers.
		if not in_room and not _leaving:
			base.spar_asked.emit("leave", 0)
		_leaving = not in_room
	fight.tick(delta)
	if _brain != null:
		_brain.foe = player
		_brain.set_physics_process(fight.live)
	if _own == null:
		var report := fight.report()
		if not report.is_empty():
			base.spar_reported.emit(report[0], report[1])
	# The board follows the health of both, to the nearest percent.
	var now := [_percent(0), _percent(1), ceili(fight.wait), fight.live]
	if now != _shown:
		_shown = now
		_show()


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
	Fx.ring(self, base.to_global(base.spar_middle()) + Vector3(0, 0.06, 0), 1.0, INK, 0.5, false)


## Between sets and rounds it stands on its mark and watches you, its weapon
## away unless a round is about to begin.
func _idle(player: Actor) -> void:
	var cmd := partner.cmd
	cmd.primary = false
	cmd.primary_pressed = false
	cmd.secondary = false
	cmd.kick_pressed = false
	cmd.primary_pressed = false
	cmd.dash = false
	cmd.sprint = false
	cmd.weapon_ability_pressed = false
	cmd.switch_weapon = ActorCommand.HOLSTER if partner.active_weapon_index != -1 and not fight.is_on() else -1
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
	if fight.is_on():
		_show_foe()
		return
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


## The countdown, then how much is left in them, over the foe's head; for
## whoever only watches, the countdown over the middle of the ring.
func _show_foe() -> void:
	var foe := fight.foe()
	var text := count_words(fight.wait, fight.count, int(fight.card["round"]))
	var color := INK
	if text == "" and foe != null and fight.live:
		var corner := 1 - (fight.card["fighters"] as Array).find(base.my_id)
		text = "%s\n%d%%" % [fight.card["names"][corner], _percent(corner)]
		color = CORNERS[corner].lightened(0.35)
	caller.visible = text != ""
	if caller.text != text:
		caller.text = text
	caller.modulate = HoloText.holo_color(color)
	caller.global_position = foe.global_position + Vector3(0, foe.stand_height + call_above, 0) if foe != null \
			else base.to_global(base.spar_middle() + Vector3(0, 2.6, 0))


## What is said while a round is waited for: its number, then 3, 2, 1.
static func count_words(wait: float, count: float, of_round: int) -> String:
	if wait <= 0.0:
		return ""
	return "Round %d" % of_round if wait > count else str(ceili(wait))


## How much of their health and armor a fighter has left, 0 to 100.
func _percent(corner: int) -> int:
	var body := body_of(str(fight.card["fighters"][corner]))
	if body == null or body.health.health <= 1.01:
		return 0
	return clampi(ceili(100.0 * (body.health.health + body.health.armor) / maxf(body.health.max_health + body.health.max_armor, 1.0)), 1, 100)


## The plates, the posts and the board, when something on them changed.
func _show() -> void:
	if board == null:
		return
	for plate in plates:
		plate.show_state()
	for post in posts:
		post.show_state()
	if sparring != null:
		var spar := sparring.view()
		board.text = "%s\nTRY %d OF %d    RIGHT %d\nPut your weapon away to stop" % [_title(), spar["tries"], spar["of"], spar["right"]]
	elif fight.is_on() or ring_taken():
		board.text = bout_words(fight.card, [_percent(0), _percent(1)], fight.wait, fight.count)
	elif last != "":
		board.text = "%s\n%s\n%s" % [_title(), last, TIPS[move]]
	elif _result != "":
		board.text = _result + "\nFirst to %d" % goal
	elif base.read_only or (base.spar_online and not base.guests.is_empty()):
		board.text = "SPARRING RING\nTake a corner each to fight.\nFirst to %d" % goal
	else:
		board.text = "SPARRING PARTNER   %s\n%s" % [str(SparBrain.LEVEL_NAMES[level]).to_upper(), SparBrain.TIPS[level]]
	var longest := 0
	for line in board.text.split("\n"):
		longest = maxi(longest, line.length())
	board.pixel_size = BOARD_TEXT / board.font_size * minf(1.0, float(BOARD_LINE) / maxi(longest, 1))


func _title() -> String:
	return "%s   %s" % [str(Sparring.MOVE_NAMES[move]).to_upper(), ItemDB.item_name(weapon)]


## The board during a bout, or while one corner waits for the other.
static func bout_words(card: Dictionary, left: Array, wait: float, count: float) -> String:
	var names: Array = card["names"]
	if int(card["round"]) <= 0:
		var waiting := str(names[0]) if str(card["fighters"][0]) != "" else str(names[1])
		return "%s wants a bout\nTake the other corner to fight.\nFirst to %d" % [waiting, card["goal"]]
	var state := count_words(wait, count, card["round"])
	return "%s  %d : %d  %s\n%d%%          %d%%\nRound %d, first to %d%s" % [names[0], card["score"][0], card["score"][1], names[1],
			left[0], left[1], card["round"], card["goal"], "" if state == "" or wait > count else "\n" + state]


static func result_words(was: Dictionary) -> String:
	var winner := int(was["winner"])
	var line := "%s won" % was["names"][winner] if was["names"][winner] != Sparring.PARTNER else "The partner won"
	return "%s  %d : %d%s" % [line, was["score"][winner], was["score"][1 - winner],
			"\n%s left the ring" % was["names"][1 - winner] if was["left"] else ""]
