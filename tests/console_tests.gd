extends RefCounted
## Checks for the console frame every in-world panel wears (`ConsoleScreen`,
## `ConsoleList`, `ConsoleAction`), on the shop page. The test runner finds
## this file by itself (`-- --only console`).

const Economy := preload("res://core/economy/economy.gd")
const ShopPanel := preload("res://core/economy/shop_panel.gd")


static func run(t: Node) -> void:
	print("Console: the frame every panel wears")
	Profile.reset()
	Profile.scrip = 5000
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	view.disable_3d = true
	t.add_child(view)
	var console := ConsoleScreen.new()
	console.crumb = "The Concourse"
	console.title = "Armory"
	view.add_child(console)
	var shop: ShopPanel = ShopPanel.new()
	shop.shop_filter = "armory"
	console.add_page(shop, "Armory")
	console.offer([shop])
	await t.frames(2)
	t.check(console.lines().map(func(line: Array) -> String: return str(line[1])) == ["armory", "sell"]
			and console.page == shop and console.tab == "armory",
			"a page's own tabs are the rail's lines, and the first is open")
	t.check(console._title.text == "ARMORY" and console._crumb.text == "THE CONCOURSE"
			and console._chips.get_child_count() == 2, "the top says where you are, what this is and what you carry")

	var first: String = Economy.stock("armory")[0]
	t.check(shop.picked() == first and shop.card.item_id == first and shop.action.verb() == "BUY"
			and not shop.action.button.disabled, "the first row is picked, on the card, with its big button")
	var scrip := Profile.scrip
	var second: String = Economy.stock("armory")[1]
	shop.pick(second)
	t.check(Profile.scrip == scrip and shop.card.item_id == second, "picking a row spends nothing")
	var e := InputEventKey.new()
	e.keycode = KEY_E
	e.pressed = true
	view.push_input(e)
	await t.frames(1)
	t.check(Profile.scrip == scrip - Economy.price_in("armory", second) and second in Profile.stash,
			"E buys the picked item")

	var two := InputEventKey.new()
	two.keycode = KEY_2
	two.pressed = true
	view.push_input(two)
	await t.frames(1)
	t.check(console.tab == "sell" and shop.current == "sell" and shop.action.verb() == "SELL",
			"a number key opens its rail line")
	var down := InputEventKey.new()
	down.keycode = KEY_DOWN
	down.pressed = true
	var before := shop.picked()
	view.push_input(down)
	await t.frames(1)
	t.check(shop._list.keys().size() < 2 or shop.picked() != before, "Down moves the pick")

	var left := [false]
	console.closed.connect(func() -> void: left[0] = true)
	console.step_away.pressed.emit()
	t.check(left[0], "Step away asks the host to close")
	t.check(console._rail.visible == (console.lines().size() > 1), "the rail shows only when there is a choice")
	view.queue_free()
	await t.frames(1)
	Profile.reset()
