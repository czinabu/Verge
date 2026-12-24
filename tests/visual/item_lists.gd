extends RefCounted
## `--item-lists-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --item-lists-only [--tag now]` shoots the console lists
## that hold items (the trader's shops and Sell, the locker, the stash, the
## fabricator, insurance and the market kiosk) flat, with no world loaded,
## so it takes seconds: each row's picture (`ItemPictures`) and its mark
## against what you wear (`ConsoleList.Row.verdict`).

const RangeShots := preload("res://tests/visual/range.gd")
const MarketPanel := preload("res://core/economy/market_panel.gd")
const STASH := ["rifle_carbine", "dmr_longshot", "frame_trooper", "helm_seeker", "boots_thruster",
		"bike_scrapper", "optic_scope", "chip_blink", "bp_jetpack", "bp_dmr_longshot", "upgrade_data",
		"upgrade_data", "power_cell", "power_cell", "alloy_ingot", "scrap_metal", "scrap_metal", "medkit",
		"reactor_core", "artifact_cloak", "blade_arc"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := RangeShots._arg(args, "--tag", "now")
	Profile.persist = false
	Profile.reset()
	Profile.welcome_granted = true
	Profile.scrip = 1200
	Profile.add_to_stash(STASH)
	Profile.blueprints = ["bp_jetpack", "bp_dmr_longshot"]
	Profile.equip("primary", "rifle_carbine")
	Profile.equip("frame", "frame_trooper")
	Profile.equip("melee", "blade_scrap")
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	v.add_child(view)
	var hub := Hub.new()
	view.add_child(hub)
	await v._settle(4)
	for shot: Array in [["trader", "shop", "armory"], ["trader", "shop", "outfitter"], ["trader", "shop", "garage"],
			["trader", "shop", "sell"], ["locker", "loadout", ""], ["records", "records", ""],
			["craft", "craft", ""], ["craft", "insure", ""]]:
		hub.open_station(shot[0])
		hub.console.show_page(hub._sections[shot[1]], shot[2])
		await _save(v, view, out_dir, shot[2] if shot[2] != "" else shot[1], tag)
		hub.close()
	hub.queue_free()
	var kiosk: Control = (load("res://core/main.gd") as GDScript).ShopView.new()
	var market := MarketPanel.new()
	market.account = {"stash": STASH, "scrip": 1200, "loadout": Profile.loadout}
	market.state = {"trades_left": 6, "listed": 1, "listings": [
			{"id": 1, "item": "dmr_longshot", "count": 1, "price": 900, "mine": false, "seller": "Ada"},
			{"id": 2, "item": "pistol_service", "count": 1, "price": 100, "mine": false, "seller": "Bo"},
			{"id": 3, "item": "alloy_ingot", "count": 4, "price": 60, "mine": true, "days_left": 2, "seller": ""}]}
	kiosk.set("panel", market)
	kiosk.set("title", "Market")
	view.add_child(kiosk)
	await _save(v, view, out_dir, "market_buy", tag)
	market.current = "sell"
	market.refresh()
	await _save(v, view, out_dir, "market_sell", tag)
	view.queue_free()
	await v._settle(2)


static func _save(v: Node, view: SubViewport, out_dir: String, page: String, tag: String) -> void:
	await v._settle(50)
	var file := "list_%s_%s.png" % [page, tag]
	view.get_texture().get_image().save_png(out_dir.path_join(file))
	print("saved ", file)
