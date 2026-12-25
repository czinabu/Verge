extends RefCounted
## Checks that every attachment is a real trade (DESIGN.md "Trade-offs only"):
## each one has a gain and a cost that every primary feels, a spray's spread
## holds until the trigger rests, and an attachment and a mastery pick that
## better the same thing do not add up.

const GunBench := preload("res://tests/gun_bench.gd")
const MasteryDB := preload("res://core/progression/mastery_db.gd")
const ItemCard := preload("res://core/ui/item_card.gd")

## Under this many degrees a gun's standing spread is so tight that scaling
## it by a tenth is not something a player feels.
const FELT_SPREAD := 0.5


static func run(t: Node) -> void:
	print("Attachment trades")
	_every_part_trades(t)
	_spray(t)
	_stacking(t)
	_words(t)


static func _parts() -> Array[String]:
	return ItemDB.all_ids().filter(func(id: String) -> bool: return ItemDB.has_tag(id, "attachment"))


static func _every_part_trades(t: Node) -> void:
	for part in _parts():
		var stats := ItemDB.item_stats(part)
		var unknown := (stats.get("mult", {}) as Dictionary).keys().filter(
				func(key: String) -> bool: return not Gun.PART_STATS.has(key))
		t.check(unknown.is_empty(), "%s scales only stats with a known better way %s" % [part, unknown])
		var short: Array[String] = []
		for id in GunBench.primaries():
			var bare := GunBench.make(id)
			var fitted := GunBench.make(id)
			fitted.fit([part])
			var gains := 1 if fitted.quiet or fitted.ads_zoom > 1.0 else 0
			var costs := 0
			for key: String in Gun.PART_STATS:
				var change := float(fitted.get(key)) - float(bare.get(key))
				if is_zero_approx(change) or not _felt(bare, fitted, key):
					continue
				if (change > 0.0) == (int(Gun.PART_STATS[key][0]) > 0):
					gains += 1
				else:
					costs += 1
			if gains == 0 or costs == 0:
				short.append("%s: %d gains, %d costs" % [id, gains, costs])
			bare.free()
			fitted.free()
		t.check(short.is_empty(), "%s gains something and costs something on every primary %s" % [part, short])
	var bad: Array[String] = []
	for part in _parts():
		for id in GunBench.primaries():
			var bare := GunBench.make(id)
			var fitted := GunBench.make(id)
			fitted.fit([part])
			if fitted.damage != bare.damage:
				bad.append(part)
			bare.free()
			fitted.free()
	t.check(bad.is_empty(), "no attachment changes how hard a round hits %s" % [bad])


## Whether scaling `key` is something this gun's shooter meets at all.
static func _felt(bare: Gun, fitted: Gun, key: String) -> bool:
	match key:
		"spread_deg", "ads_spread_mult":
			return bare.spread_deg >= FELT_SPREAD
		"bloom_per_shot", "max_bloom", "bloom_recovery":
			return not is_equal_approx(GunBench.spray_spread(bare, 30, false) - bare.spread_deg,
					GunBench.spray_spread(fitted, 30, false) - fitted.spread_deg) \
					or (key == "bloom_recovery" and GunBench.spray_spread(bare, 30, false) > bare.spread_deg)
	return true


static func _spray(t: Node) -> void:
	for id: String in ["rifle_scrap", "rifle_carbine", "smg_stinger", "pistol_machine"]:
		var gun := GunBench.make(id)
		var first := GunBench.spray_spread(gun, 1, false)
		var fifth := GunBench.spray_spread(gun, 5, false)
		t.check(is_equal_approx(fifth, first + gun.bloom_per_shot * 4.0),
				"%s keeps the spread each shot of a spray adds (%.2f to %.2f)" % [id, first, fifth])
		GunBench.spray_spread(gun, 60, false)
		t.check(is_equal_approx(gun.current_spread_deg(), first + gun.max_bloom), "%s's spray stops widening" % id)
		for i in int(gun.spray_reset * 60.0) - 1:
			gun.tick(1.0 / 60.0)
		var held := gun.current_spread_deg()
		for i in 60:
			gun.tick(1.0 / 60.0)
		t.check(held > first + 0.1 and is_equal_approx(gun.current_spread_deg(), first),
				"%s settles once the trigger rests, not before" % id)
		gun.free()
	var spray := {}
	for part: String in ["", "grip_vertical", "muzzle_booster"]:
		var gun := GunBench.make("rifle_carbine")
		if part != "":
			gun.fit([part])
		spray[part] = GunBench.spray_spread(gun, 30, false)
		spray[part + "5"] = GunBench.spray_spread(gun, 5, false)
		gun.free()
	t.check(spray["grip_vertical"] < spray[""] - 0.2, "a vertical grip holds a long spray tighter")
	t.check(spray["muzzle_booster5"] > spray["5"] + 0.1, "a muzzle booster's spray opens sooner")


## An attachment and a mastery pick that better the same thing: the stronger
## one counts, and both keep their costs.
static func _stacking(t: Node) -> void:
	var bare := GunBench.make("rifle_carbine")
	var gun := _tuned("rifle_carbine", ["muzzle_booster"], "rifle", "cut_down")
	t.check(is_equal_approx(gun.fire_interval, bare.fire_interval * 0.87),
			"a muzzle booster and Cut Down fire no faster than the faster of them (%.3f s)" % gun.fire_interval)
	t.check(gun.recoil_kick_deg > bare.recoil_kick_deg * 1.2 * 1.2 and gun.spread_deg > bare.spread_deg * 1.25,
			"and kick and spread for both")
	gun.free()
	gun = _tuned("rifle_carbine", ["muzzle_booster"], "rifle", "long_barrel")
	t.check(is_equal_approx(gun.fire_interval, bare.fire_interval * 0.9 * 1.15), "a gain and a cost still meet")
	gun.free()
	bare.free()
	bare = GunBench.make("smg_stinger")
	gun = _tuned("smg_stinger", ["mag_drum"], "smg", "drum_mag")
	t.check(gun.mag_size == roundi(bare.mag_size * 2.2) and gun.ammo_in_mag == gun.mag_size,
			"two bigger magazines hold what the bigger one holds, loaded (%d)" % gun.mag_size)
	gun.free()
	gun = _tuned("smg_stinger", ["mag_quick"], "smg", "drum_mag")
	t.check(gun.mag_size == roundi(roundi(bare.mag_size * 0.85) * 1.5), "a smaller magazine still scales a bigger one")
	gun.free()
	bare.free()


static func _tuned(id: String, parts: Array, track: String, pick: String) -> Gun:
	var gun := GunBench.make(id)
	gun.fit(parts)
	MasteryDB.apply_mods(gun, gun.unstacked(MasteryDB.variant(track, pick).mods))
	return gun


static func _words(t: Node) -> void:
	for part in _parts():
		var effects := Gun.part_effects(part)
		t.check(not effects.gains.is_empty() and not effects.costs.is_empty(), "%s says what it gains and costs" % part)
	# The bench's card has room for everything a full set of parts changes.
	var most := 0
	var bare := HomeBase.bench_gun("rifle_carbine", [])
	var by_slot := {}
	for part in _parts():
		by_slot.get_or_add(Loadout.attachment_slot(part), []).append(part)
	for optic: String in by_slot.optic:
		for muzzle: String in by_slot.muzzle:
			for grip: String in by_slot.grip:
				for magazine: String in by_slot.magazine:
					var gun := HomeBase.bench_gun("rifle_carbine", [optic, muzzle, grip, magazine])
					most = maxi(most, HomeBase.spec_lines(gun, bare).size())
					gun.free()
	bare.free()
	t.check(most <= 12, "the bench card fits the most a set of parts can change (%d lines)" % most)
