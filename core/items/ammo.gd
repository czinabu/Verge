class_name Ammo
extends RefCounted
## Ammo as loot (DESIGN.md "Ammo and energy cells"). Rounds are pack items,
## one stack a pack slot, shared by every gun of a kind. A gun with a kind
## (`kind_of`) on a body that draws from its pack (`Actor.ammo_from_pack`,
## set by `Raid.add_player` where gear is at risk) reloads from them; a bot,
## the arena and the base keep the gun's own `reserve_ammo`.
##
## A reload takes loose rounds first (`Actor.ammo_loose`, the stack already
## opened), then opens a stack from the pack. Loose rounds count toward what
## is carried, dropped and brought home in whole stacks only, rounded down
## (`Actor.get_drop_items`), so a part stack never turns into a full one.
##
## Energy guns (`Gun.battery`) take a cell a reload and fill the whole mag;
## the mag also refills on its own (`Gun.recharge_time`).

## Kind -> its stack item. Light rounds: pistol, machine pistol, SMG. Rifle
## rounds: rifle, carbine, marksman, hand cannon. Shells: shotgun. Cells:
## energy guns. Grenades: launchers outside the heavy chamber.
const STACKS := {
	"light": "ammo_light",
	"rifle": "ammo_rifle",
	"shell": "ammo_shells",
	"cell": "ammo_cells",
	"grenade": "ammo_grenades",
}

## What each kind is called on the watch's pack line (`Hud.pack_text`).
const KIND_NAMES := {"light": "light rounds", "rifle": "rifle rounds", "shell": "shells", "cell": "cells",
		"grenade": "grenades"}

## A gun's tag -> its kind, the first that matches, when the gun names no
## `ammo_kind` of its own. Heavy weapons ("power") have none: they keep
## their own shots.
const TAG_KINDS := [
	["energy", "cell"], ["launcher", "grenade"], ["grenade_launcher", "grenade"],
	["shotgun", "shell"], ["marksman", "rifle"], ["hand_cannon", "rifle"], ["rifle", "rifle"],
	["smg", "light"], ["machine_pistol", "light"], ["pistol", "light"],
]

## How likely each kind is in an ammo can (`roll_can`).
const CAN_WEIGHTS := {"rifle": 4.0, "light": 4.0, "shell": 2.0, "cell": 1.0, "grenade": 0.5}
## The chance a bot carries a stack of the kind its gun fires.
static var bot_chance := 0.5


## The ammo kind weapon `id` loads, or "" for one that keeps its own.
static func kind_of(id: String) -> String:
	if id == "" or not ItemDB.has_item(id) or ItemDB.has_tag(id, "power") or not ItemDB.has_tag(id, "firearm"):
		return ""
	var named := str(ItemDB.item_stats(id).get("ammo_kind", ""))
	if named != "":
		return named
	for entry: Array in TAG_KINDS:
		if ItemDB.has_tag(id, entry[0]):
			return entry[1]
	return ""


## The stack item of `kind`, or "".
static func stack_item(kind: String) -> String:
	return str(STACKS.get(kind, ""))


## How many rounds (cells, grenades) one stack of `kind` holds.
static func stack_size(kind: String) -> int:
	var id := stack_item(kind)
	return maxi(1, int(ItemDB.item_stats(id).get("stack", 1))) if id != "" else 1


## The kind a stack item holds, or "" for anything else.
static func kind_of_stack(id: String) -> String:
	if not ItemDB.has_tag(id, "ammo"):
		return ""
	return str(ItemDB.item_stats(id).get("ammo_kind", ""))


## Rounds of `kind` `actor` carries: loose ones and every stack in the pack.
static func count(actor: Actor, kind: String) -> int:
	if actor == null or kind == "":
		return 0
	var item := stack_item(kind)
	return int(actor.ammo_loose.get(kind, 0)) + actor.inventory.items.count(item) * stack_size(kind)


## Takes up to `n` rounds of `kind` from `actor`, loose ones first, then
## opening stacks from the pack. Returns how many it took.
static func take(actor: Actor, kind: String, n: int) -> int:
	if actor == null or kind == "" or n <= 0:
		return 0
	var loose := int(actor.ammo_loose.get(kind, 0))
	var item := stack_item(kind)
	while loose < n and actor.inventory.has_item(item):
		actor.inventory.remove_item(item)
		loose += stack_size(kind)
	var got := mini(n, loose)
	var free := int(actor.ammo_free.get(kind, 0)) - got
	if free > 0:
		actor.ammo_free[kind] = free
	else:
		actor.ammo_free.erase(kind)
	set_loose(actor, kind, loose - got)
	return got


## Sets `actor`'s loose rounds of `kind`, telling whoever listens.
static func set_loose(actor: Actor, kind: String, rounds: int) -> void:
	var before := int(actor.ammo_loose.get(kind, 0))
	if rounds > 0:
		actor.ammo_loose[kind] = rounds
	else:
		actor.ammo_loose.erase(kind)
	if before != rounds:
		actor.ammo_changed.emit()


## Loose rounds as the whole stacks they make, rounded down: what they count
## as when carried, dropped or brought home.
static func loose_stacks(actor: Actor) -> Array[String]:
	var out: Array[String] = []
	for kind: String in actor.ammo_loose:
		var owned := int(actor.ammo_loose[kind]) - int(actor.ammo_free.get(kind, 0))
		for i in maxi(owned, 0) / stack_size(kind):
			out.append(stack_item(kind))
	return out


## The stack an ammo can holds (`Raid._place_can`): one, its kind by
## `CAN_WEIGHTS`.
static func roll_can(rng: RandomNumberGenerator) -> Array[String]:
	var total := 0.0
	for kind: String in CAN_WEIGHTS:
		total += float(CAN_WEIGHTS[kind])
	var pick := rng.randf() * total
	var out: Array[String] = [stack_item("rifle")]
	for kind: String in CAN_WEIGHTS:
		pick -= float(CAN_WEIGHTS[kind])
		if pick <= 0.0:
			out[0] = stack_item(kind)
			break
	return out


## Maybe a stack of the kind `bot`'s first gun fires, for its body to drop.
static func roll_bot(bot: Actor, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	for weapon in bot.weapons:
		var kind := kind_of(weapon.item_id)
		if kind != "":
			if rng.randf() < bot_chance:
				out.append(stack_item(kind))
			return out
	return out


## The scrap kit's safety net: every gun `actor` deploys with that has no
## rounds of its kind gets one stack's worth, loose and free.
static func give_free(actor: Actor) -> void:
	for weapon in actor.weapons:
		var kind := kind_of(weapon.item_id)
		if kind == "" or count(actor, kind) > 0:
			continue
		var rounds := stack_size(kind)
		actor.ammo_free[kind] = int(actor.ammo_free.get(kind, 0)) + rounds
		set_loose(actor, kind, int(actor.ammo_loose.get(kind, 0)) + rounds)
