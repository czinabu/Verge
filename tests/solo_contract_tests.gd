extends RefCounted
## Checks for solo contracts (Caleb's call, 2 December 2026): solo is offline
## play, with a contract board of its own on the records board in the base.
## Its jobs count a solo sign-out and pay into the solo profile, by the same
## rules as the server's board, and never move to an online account. Run
## from the main test runner. Nothing here starts a server.

const Contracts := preload("res://core/economy/contracts.gd")
const StashRules := preload("res://core/account/stash_rules.gd")


static func run(t: Node) -> void:
	print("Solo contracts")
	_board(t)
	_settle(t)
	Profile.reset()


## The records board carries the board, and the profile takes and drops jobs.
static func _board(t: Node) -> void:
	Profile.reset()
	t.check("jobs" in Hub.STATIONS["records"]["sections"], "the base's records board shows a contract board")
	var state := Profile.contracts_state()
	t.check(state.offers == Contracts.offers_for(Contracts.today()) and state.active.is_empty(),
			"a fresh profile sees today's board and holds nothing")
	var first: String = state.offers[0]
	t.check(Profile.contract("take", first).ok and not Profile.contract("take", first).ok
			and Profile.contracts_state().active.size() == 1, "a job is taken once")
	t.check(Profile.contract("drop", first).ok and Profile.contracts_state().active.is_empty(), "and dropped")
	t.check(not Profile.contract("sell", first).ok, "an unknown request changes nothing")
	var saved := Profile.to_dict()
	t.check(saved.has("contracts") and "contracts" not in StashRules.CARRIED,
			"the solo board is saved with the profile, and never carried to a server's account")


## A solo sign-out counts toward the jobs held and pays at once; a death
## counts nothing.
static func _settle(t: Node) -> void:
	Profile.reset()
	var state := Profile.contracts_state()
	state.offers = ["cull", "warlord"]
	Profile.contract("take", "cull")
	var before := Profile.scrip
	var dead := {"outcome": "died", "tally": {"kills": 20}, "loot": [], "banked": []}
	Profile.record_raid(dead)
	t.check(Profile.scrip == before and Profile.contracts_state().active[0].have == 0
			and not dead.has("contracts_finished"), "a solo death counts nothing")
	var left := {"outcome": "left", "tally": {"kills": 8}, "loot": [], "banked": []}
	Profile.record_raid(left)
	var pay := int(Contracts.job("cull").scrip)
	t.check(Profile.scrip == before + pay and Profile.contracts_state().active.is_empty()
			and "cull" in Profile.contracts_state().done,
			"a solo sign-out finishes the job and pays its %d scrip into the profile" % pay)
	t.check(left.get("contracts_finished", []) == [Contracts.job("cull").title] and int(left.get("contract_scrip", 0)) == pay,
			"and the life's result says so, for the phone's news")
