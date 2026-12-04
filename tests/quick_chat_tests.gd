extends RefCounted
## Checks for the quick-chat lines (docs/solo-and-community.md 2.2): the
## list, how a line travels in the command, the emote wheel's outer ring,
## the card over the head and the phone's nearby log, a muted speaker left
## out, and online: a line reaches another player with whose body it is.

const PhoneScript := preload("res://core/phone/phone.gd")
const PORT := 26751


static func run(t: Node) -> void:
	_rules(t)
	await _controller(t)
	await _view(t)
	await _nearby_log(t)
	await _online(t)


static func _rules(t: Node) -> void:
	print("Quick chat: the lines and the command")
	t.check(QuickChat.IDS.size() == Emotes.IDS.size() and QuickChat.IDS.size() <= QuickChat.MAX_LINE,
			"a line for each slice of the wheel, each fits in the command's four bits")
	var round_trip := true
	for id in QuickChat.IDS:
		round_trip = round_trip and QuickChat.id_of(QuickChat.number_of(id)) == id \
				and QuickChat.name_of(id) != "" and QuickChat.text_of(id) != ""
	t.check(round_trip and QuickChat.id_of(0) == "" and QuickChat.id_of(15) == "" and QuickChat.number_of("nope") == 0,
			"each line has a number, a name and a card's text, and none is 0")
	for id in ["hello", "thanks", "help"]:
		t.check(id in QuickChat.IDS, "the lines include %s" % id)
	var cmd := ActorCommand.new()
	cmd.say = QuickChat.number_of("good_fight")
	cmd.emote = Emotes.number_of("sit")
	cmd.lamp = true
	cmd.rig_special_pressed = true
	var copy := ActorCommand.new()
	copy.apply_array(cmd.to_array())
	t.check(copy.say == cmd.say and copy.emote == cmd.emote and copy.lamp and copy.rig_special_pressed,
			"the line travels in the command beside the emote and the other keys")
	var sent: Array = NetSession.unpack_inputs(NetSession.pack_inputs([[1, cmd.to_array(), 0]]))[0][1]
	var online := ActorCommand.new()
	online.apply_array(sent)
	t.check(online.say == cmd.say and online.emote == cmd.emote, "and in the packed inputs a client sends")
	t.check(ActorCommand.HELD_MASK & ActorCommand.FLAG_SAY_MASK == ActorCommand.FLAG_SAY_MASK
			and ActorCommand.ONE_SHOT_MASK & ActorCommand.FLAG_SAY_MASK == 0,
			"it is held, so the states sent to other players keep it")
	var other_bits := ActorCommand.HELD_MASK & ~ActorCommand.FLAG_SAY_MASK | ActorCommand.ONE_SHOT_MASK \
			| ActorCommand.STATE_HOVERING | ActorCommand.STATE_SHELTERED | ActorCommand.STATE_SIGN_OUT_BEACON \
			| ActorCommand.STATE_CHILLED | ActorCommand.STATE_KNOCKED_DOWN | ActorCommand.STATE_HEALING
	t.check(other_bits & ActorCommand.FLAG_SAY_MASK == 0 and ActorCommand.FLAG_SAY_MASK >> 32 <= 0xFF,
			"its bits are its own, inside the byte the inputs send above the first 32")
	var bad := cmd.to_array()
	bad[ActorCommand.FLAGS_INDEX] = -1.0
	online.apply_array(bad)
	t.check(online.say >= 0 and online.say <= QuickChat.MAX_LINE, "a bad line from another machine stays in range")


static func _controller(t: Node) -> void:
	print("Quick chat: the wheel's outer ring")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 5, ["rifle_scrap"])
	await t.frames(20)
	var p := raid.player
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	controller.set_physics_process(false)
	await t.frames(5)
	t.check(Emotes.wheel_size() == Emotes.IDS.size() + QuickChat.IDS.size()
			and Emotes.wheel_ring(0) == 0 and Emotes.wheel_ring(Emotes.IDS.size()) == 1
			and Emotes.wheel_line(Emotes.IDS.size()) == QuickChat.IDS[0] and Emotes.wheel_line(0) == ""
			and Emotes.wheel_label(Emotes.IDS.size() + 1) == QuickChat.name_of("thanks"),
			"the wheel holds the emotes, then the lines")
	var far := controller.emote_wheel_ring + 10.0
	t.check(controller.wheel_slice(Vector2(0, -60)) == 0 and controller.wheel_slice(Vector2(0, -far)) == Emotes.IDS.size()
			and controller.wheel_slice(Vector2(far, 0)) == Emotes.IDS.size() + 2,
			"a short pull picks an emote, a long one the line on the same slice")
	controller.start_emote("sit")
	controller.open_emote_wheel()
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(far, 0.0) * 1.2
	controller._wheel_input(motion)
	t.check(controller.emote_wheel_pick == Emotes.IDS.size() + 2, "the mouse pulled far points at a line")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	controller._wheel_input(click)
	t.check(not controller.emote_wheel_open and controller.say_playing == QuickChat.IDS[2],
			"a click says it")
	t.check(controller.emote_playing == "sit", "and saying something does not stand you up")
	var cmd := p.cmd
	controller._tick_say(cmd, 0.1)
	t.check(cmd.say == QuickChat.number_of(QuickChat.IDS[2]), "the line goes out in the command")
	t.check(not controller.say_line("hello"), "not another straight away")
	controller._tick_say(cmd, QuickChat.COOLDOWN)
	t.check(controller.say_line("hello") and cmd.say != QuickChat.number_of("hello"), "a moment later, yes")
	controller._tick_say(cmd, 0.1)
	t.check(cmd.say == QuickChat.number_of("hello"), "and the new line replaces the old")
	cmd.move = Vector2(0, 1)
	controller._tick_say(cmd, 0.1)
	t.check(cmd.say == QuickChat.number_of("hello"), "moving does not cut it short")
	cmd.move = Vector2.ZERO
	controller._tick_say(cmd, QuickChat.SECONDS)
	t.check(controller.say_playing == "" and cmd.say == 0, "it ends on its own")
	# The wheel steps through both rings.
	controller.open_emote_wheel()
	controller.emote_wheel_pick = Emotes.wheel_size() - 1
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	controller._wheel_input(wheel)
	t.check(controller.emote_wheel_pick == 0, "the mouse wheel steps round both rings")
	controller.close_emote_wheel(false)
	var holo := Hud.EmoteHolo.new()
	raid.add_child(holo)
	holo.show_wheel(p, controller, p.global_position + Vector3(-0.3, 1.0, 0.0))
	t.check(holo._labels.size() == Emotes.wheel_size(), "the wrist's hologram names every emote and line")
	holo.queue_free()
	t.check(controller.say_line("thanks"), "said again")
	controller._tick_say(p.cmd, 0.1)
	p.is_dead = true
	controller._physics_process(1.0 / 60.0)
	t.check(controller.say_playing == "" and p.cmd.say == 0, "going down says nothing more")
	p.is_dead = false
	controller.queue_free()
	t._end_raid(raid)
	await t.frames(2)


static func _view(t: Node) -> void:
	print("Quick chat: the card over the head")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 5, ["rifle_scrap"])
	await t.frames(10)
	var p := raid.player
	var camera := Camera3D.new()
	raid.add_child(camera)
	camera.global_position = p.global_position + Vector3(0, 2, 6)
	camera.current = true
	var view := QuickChat.View.new()
	view.setup(raid)
	raid.add_child(view)
	var heard: Array = []
	view.heard.connect(func(_who_actor: Actor, who: String, text: String, mine: bool) -> void:
		heard.append([who, text, mine]))
	p.cmd.say = QuickChat.number_of("hello")
	view.listen()
	t.check(view.cards_up() == 1 and heard.size() == 1 and heard[0][1] == QuickChat.text_of("hello") and heard[0][2],
			"your own line shows over your head and goes in the log as yours")
	view.listen()
	t.check(heard.size() == 1, "a line held is said once")
	await t.frames(3)
	var card: SpeechPanel = view.get_child(0)
	t.check(card.visible and card.global_position.y > p.global_position.y + 2.0, "the card stands over the head")
	camera.global_position = p.get_eye_position()
	await t.frames(3)
	t.check(not card.visible, "but not with the camera in your own head")
	camera.global_position = p.global_position + Vector3(0, 2, 6)
	p.cmd.say = 0
	view.listen()
	view._follow(QuickChat.SECONDS + 1.0)
	await t.frames(2)
	t.check(view.cards_up() == 0, "it goes once the line is over")
	# Someone else: heard near, not far, and not once muted.
	var other := Actor.new()
	other.display_name = "Remy"
	raid.add_child(other)
	other.global_position = p.global_position + Vector3(4, 0, 0)
	var state := Raid.PlayerState.new()
	state.actor = other
	raid.players.append(state)
	other.set_meta("account", "acct-remy")
	other.cmd.say = QuickChat.number_of("thanks")
	view.listen()
	t.check(heard.size() == 2 and heard[1][0] == "Remy" and not heard[1][2], "another player near is heard by name")
	other.cmd.say = 0
	view.listen()
	view.muted = func(account_id: String) -> bool: return account_id == "acct-remy"
	other.cmd.say = QuickChat.number_of("nice")
	view.listen()
	t.check(heard.size() == 2, "a player you muted is not")
	view.muted = func(_account_id: String) -> bool: return false
	other.cmd.say = 0
	view.listen()
	other.global_position = p.global_position + Vector3(QuickChat.HEAR_RANGE + 10.0, 0, 0)
	other.cmd.say = QuickChat.number_of("sorry")
	view.listen()
	t.check(heard.size() == 2, "nor one too far away")
	t._end_raid(raid)
	await t.frames(2)


static func _nearby_log(t: Node) -> void:
	print("Quick chat: the phone's nearby log")
	var phone: CanvasLayer = PhoneScript.new()
	t.add_child(phone)
	await t.frames(2)
	phone.add_nearby_line("Remy", "Thanks!")
	phone.add_nearby_line("You", "Hello!")
	t.check(PhoneScript.NEARBY_CHAT in phone.conversations(), "the lines make a Nearby conversation")
	var log: Array = phone.conversation_with(PhoneScript.NEARBY_CHAT)
	t.check(log.size() == 2 and log[0].from_name == "Remy" and log[1].text == "Hello!", "with who said what, in order")
	t.check(phone.unread_from(PhoneScript.NEARBY_CHAT) == 0, "and never counted unread")
	for i in PhoneScript.NEARBY_KEEP + 5:
		phone.add_nearby_line("Remy", "Nice!")
	t.check(phone.conversation_with(PhoneScript.NEARBY_CHAT).size() == PhoneScript.NEARBY_KEEP,
			"it keeps only the latest lines")
	phone.open_app("messages")
	phone.chat_with = PhoneScript.NEARBY_CHAT
	phone.refresh(true)
	await t.frames(2)
	t.check(phone._compose == null, "it is read only: nothing to type into")
	phone.queue_free()
	await t.frames(2)


static func _online(t: Node) -> void:
	print("Quick chat: online")
	var pid: int = t._start_server(PORT, ["--bots", "0", "--squad-spawn"])
	var ada: NetSession = await _deployed(t, "Ada")
	var bo: NetSession = await _deployed(t, "Beck") if ada != null else null
	t.check(ada != null and bo != null, "two players join")
	if ada == null or bo == null:
		await t._leave(bo)
		await t._leave(ada)
		OS.kill(pid)
		return
	await t._wait_until(func() -> bool: return bo.actor_for(ada.my_actor_id) != null, 240)
	var seen := bo.actor_for(ada.my_actor_id)
	var account := str(seen.get_meta("account", "")) if seen != null else ""
	t.check(account != "" and account != str(bo.raid.player.get_meta("account", "x")),
			"another player's body comes with whose it is, for muting")
	var line := QuickChat.number_of("help")
	var got: bool = await t._wait_until(func() -> bool:
		ada.raid.player.cmd.say = line
		var other := bo.actor_for(ada.my_actor_id)
		return other != null and other.cmd.say == line, 300)
	t.check(got, "a line one player says reaches the other in the command")
	await t._leave(bo)
	await t._leave(ada)
	OS.kill(pid)


## Signs in and deploys as the account is (no gear needed to talk), giving
## the first world build on a slow machine its time.
static func _deployed(t: Node, who: String) -> NetSession:
	var session: NetSession = await t._sign_in(who, PORT)
	if session == null:
		return null
	session.deploy()
	await t._wait_until(func() -> bool: return session.raid != null and session.raid.player != null, 900)
	if session.raid != null and session.raid.player != null:
		return session
	await t._leave(session)
	return null
