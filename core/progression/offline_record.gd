extends RefCounted
## What offline play counts for online (docs/solo-and-community.md, 1.1 B,
## Caleb's call of 3 December 2026): only what can't be traded and is worth
## nothing to anyone else. That is the rank title (lifetime renown), the
## service record (lives, sign-outs, kills) and the base's look (the design
## unlocks, `BaseUpgrades.DESIGNS`). Items, scrip, parts, blueprints,
## mastery and army standing never leave the offline save.
##
## The game sends its claim when it signs in (`NetSession._hello`, "offline")
## and the server keeps it beside the account (`StashService`), apart from
## what was earned online: the claim is the player's own word, so it never
## mixes into anything the server settles. A claim only ever raises what is
## kept (the highest of each number, every design ever claimed), so another
## computer or a fresh offline save never takes a title away.
##
## Plain data and pure functions, shared by `Profile`, `StashService`,
## `NetSession` and the hub. Load with
## `const OfflineRecord := preload("res://core/progression/offline_record.gd")`.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")

## The numbers a claim carries.
const COUNTS: Array[String] = ["renown", "lives", "signed_out", "kills"]
## The most any one number may claim: far past the top rank, low enough that
## a forged file cannot overflow a sum.
const CAP := 100_000_000


## The claim the offline save `profile` makes (the `Profile` autoload, or
## anything with its fields).
static func claim_of(profile: Object) -> Dictionary:
	var designs: Array[String] = []
	for id: Variant in profile.get("base_upgrades"):
		if BaseUpgrades.is_design(str(id)):
			designs.append(str(id))
	return clean({"renown": profile.get("renown"), "lives": profile.get("raids_played"),
			"signed_out": profile.get("raids_extracted"), "kills": profile.get("kills"), "designs": designs})


## A saved or sent record made safe: every count a whole number from 0 to
## `CAP`, and only known design unlocks, each once. Junk gives an empty record.
static func clean(saved: Variant) -> Dictionary:
	var out := fresh()
	if typeof(saved) != TYPE_DICTIONARY:
		return out
	for key: String in COUNTS:
		var value: Variant = saved.get(key)
		if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
			out[key] = clampi(int(value), 0, CAP)
	var designs: Variant = saved.get("designs")
	if typeof(designs) == TYPE_ARRAY:
		var kept: Array[String] = []
		for id: String in BaseUpgrades.clean(designs):
			if BaseUpgrades.is_design(id):
				kept.append(id)
		out["designs"] = kept
	return out


static func fresh() -> Dictionary:
	var designs: Array[String] = []
	return {"renown": 0, "lives": 0, "signed_out": 0, "kills": 0, "designs": designs}


## `kept` raised by `claim`: the higher of each count, and the designs of both.
static func merge(kept: Variant, claim: Variant) -> Dictionary:
	var out := clean(kept)
	var add := clean(claim)
	for key: String in COUNTS:
		out[key] = maxi(int(out[key]), int(add[key]))
	var designs: Array = (out.designs as Array).duplicate()
	designs.append_array(add.designs)
	out["designs"] = clean({"designs": designs}).designs
	return out


static func is_empty(record: Variant) -> bool:
	return clean(record) == fresh()


## The lifetime renown a rank is read from: what was earned online (the
## account's `renown`) and what the offline record holds. `account` is a
## `StashService.snapshot`.
static func title_renown(account: Dictionary) -> int:
	return maxi(0, int(account.get("renown", 0))) + int(clean(account.get("offline")).renown)


## The base upgrades that set how the base looks: those bought (`owned`) and
## the design unlocks of the offline record, in catalog order.
static func look_upgrades(owned: Array, record: Variant) -> Array[String]:
	var all: Array = owned.duplicate()
	all.append_array(clean(record).designs)
	return BaseUpgrades.clean(all)
