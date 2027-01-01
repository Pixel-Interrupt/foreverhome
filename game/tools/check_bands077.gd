extends SceneTree
## 0.77 Viking: bands grow teeth (sim/systems/bands.gd; docs/ROADMAP.md "## 0.77 Viking"). What a
## band's raiders take and in what order (food, then arms, armour and coin with nobody awake to stop
## them), that they wear and wield it, tribute paid and refused (an NPC head and the player), growing
## by the discontented and shrinking when beaten, the leader's renown, spending coin with the far
## traders, the band's name and its memory of each village, the cap and the split, at most three bands,
## a far band's day lived a day at a time, a prepared household against an unprepared one over many
## raids, and a save and a reload.
## tests/test_bands077.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Story := preload("res://sim/systems/story.gd")
const Bands := preload("res://sim/systems/bands.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Social := preload("res://sim/systems/social.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Far := preload("res://sim/systems/far.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-06T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var names := ["raiders_take_food_then_arms", "by_day_they_take_only_food", "bands_wear_their_loot", "tribute_paid_by_a_head",
			"tribute_refused_by_a_head", "tribute_asked_of_the_player", "the_player_refuses", "recruit_and_shrink", "renown",
			"spending", "a_smith_is_paid_where_coin_is_kept", "name_and_history", "cap_and_split", "three_bands_at_most", "far_band_lives_a_day_at_a_time",
			"prepared_against_unprepared", "the_storyteller_sends_a_band", "a_skip_runs_the_bands", "save_and_load", "help_says_so"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	Sim.run(w, defs, 60)   # (the tiers' first look: the villages away from the player out of the bubble)
	return w


## A band of `n` camped near `from` (its people came from there), Strength `strength` (the leader 2 more).
func _band(w: World, from: String, n: int, strength := 12, kit := []):
	var at: Vector2i = Places.area(w, from).get_center()
	var party := []
	for i in n:
		var e = Duel.person(w, defs, "Raider%d" % (w.new_id() % 1000), at, kit, "aggressive", "melee", {"strength": strength + (2 if i == 0 else 0)})
		e.ai["wandering"] = {"since": w.time, "from": from}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	var g = Groups.group_of(w, party[0])
	for e in party:
		e.t2["fed"] = true
	return g


func _store(w: World, place: String):
	return Places.fullest_store(w, defs, Places.area(w, place))


func _stock(w: World, st, items: Dictionary) -> void:
	for k in items:
		Inventory.add(st.storage, String(k), int(items[k]))
		w.ledger_change(String(k), int(items[k]))
	Prosperity._memo = {}


func _night(w: World) -> void:
	w.time += Clock.DAY - w.time % Clock.DAY + 2 * Clock.HOUR


func _noon(w: World) -> void:
	w.time += Clock.DAY - w.time % Clock.DAY + 12 * Clock.HOUR


func _problems(w: World, known := {}) -> String:
	var p := []
	for x in Invariants.check(w, defs):
		if not known.has(String(x)):
			p.append(x)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			for x in ev.data.problems:
				if not known.has(String(x)):
					p.append(x)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _food(item: String) -> bool:
	return float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0)) > 0.0


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


## The place's people kept out of a fight by the numbers (Trouble.defenders counts nobody in the
## bubble): the raid gets through, so what it takes can be looked at.
func _undefended(w: World, place: String) -> Array:
	var was := []
	for e in Places.members(w, place):
		was.append([e, e.tier])
		e.tier = 1
	return was


func _restore(was: Array) -> void:
	for x in was:
		x[0].tier = x[1]


# --- what they take --------------------------------------------------------------------------------

func raiders_take_food_then_arms() -> String:
	var w := _world()
	var g = _band(w, "hermitage", 4, 15)
	if g == null:
		return "no band could camp"
	var st = _store(w, "hermitage")
	if st == null:
		return "the hermitage has no store"
	_stock(w, st, {"dried_berries": 60, "iron_spear": 1, "spear": 1, "leather_jerkin": 2, "iron_cap": 1, "shield": 1, "coin": 40})
	_night(w)
	if not Bands.unwatched(w, defs, "hermitage"):
		return "at night with no watch kept nobody stops them"
	Trouble.set_watch(w, defs, "hermitage")
	if Bands.unwatched(w, defs, "hermitage"):
		return "a watch kept should stop them taking arms"
	_clear_watch(w, "hermitage")
	var was := _undefended(w, "hermitage")
	var before := Bands.burn_calls
	var res: Dictionary = Bands.raid_now(w, defs, g, "hermitage")
	_restore(was)
	if bool(res.held) or not bool(res.took):
		return "an undefended store at night should be raided: %s" % [res]
	var t: Dictionary = res.taken
	var foods := t.keys().filter(func(k): return _food(String(k)))
	if foods.is_empty():
		return "they take food first: %s" % [t]
	if not t.has("iron_spear"):
		return "the best weapon (iron spear) goes: %s" % [t]
	if not t.has("leather_jerkin") or not t.has("iron_cap") or not t.has("shield"):
		return "armour for each slot and a shield: %s" % [t]
	if int(t.get("coin", 0)) <= 0 or int(t.get("coin", 0)) > 4 * int(defs.config.bands.loot.coin):
		return "coin, up to loot.coin each: %s" % [t]
	if Inventory.count(st.storage, "coin") <= 0:
		return "a store keeps its share of coin from a raider in a hurry"
	if Bands.burn_calls != before:
		return "a raid that wasn't refused and got through burns nothing"
	var h := Bands.history(g, "hermitage")
	if int(h[Bands.H_RAID]) != 1 or int(h[Bands.H_WON]) != 1:
		return "the band remembers the raid: %s" % [h]
	print("  (taken: %s)" % [t])
	return _problems(w)


func _clear_watch(w: World, place: String) -> void:
	var pe = Trouble.place_entity(w, place)
	if pe != null and pe.ai.has("story"):
		pe.ai.story.erase("watch")


func by_day_they_take_only_food() -> String:
	var w := _world()
	var g = _band(w, "hermitage", 4, 15)
	if g == null:
		return "no band could camp"
	var st = _store(w, "hermitage")
	_stock(w, st, {"dried_berries": 60, "iron_spear": 1, "leather_jerkin": 1, "coin": 40})
	_noon(w)
	if Bands.unwatched(w, defs, "hermitage"):
		return "by day someone is always awake"
	var was := _undefended(w, "hermitage")
	var res: Dictionary = Bands.raid_now(w, defs, g, "hermitage")
	_restore(was)
	if not bool(res.took):
		return "the raid should get through: %s" % [res]
	for k in res.taken:
		if not _food(String(k)):
			return "by day only food: %s" % [res.taken]
	return _problems(w)


func bands_wear_their_loot() -> String:
	var w := _world()
	var g = _band(w, "hermitage", 3, 15)
	var st = _store(w, "hermitage")
	_stock(w, st, {"dried_berries": 60, "iron_spear": 2, "leather_jerkin": 2, "iron_cap": 1})
	_night(w)
	var was := _undefended(w, "hermitage")
	var res: Dictionary = Bands.raid_now(w, defs, g, "hermitage")
	_restore(was)
	if not bool(res.took):
		return "the raid should get through"
	var people := Groups.members(w, g)
	var wielding := 0
	var armoured := 0
	for e in people:
		if String(Needs.carried_weapon(defs, e, "melee").get("id", "")) == "iron_spear":
			wielding += 1
		if Needs.carried_armour(defs, e) > 0:
			armoured += 1
	if wielding < 2 or armoured < 1:
		return "they wield and wear what they took: %d with an iron spear, %d armoured (%s)" % [wielding, armoured, res.taken]
	# spares go to whoever has none
	var lead = Groups.leader(w, g)
	for e in people:
		for s in e.inventory.duplicate():
			if defs.get_def("items", String(s.item)).has("weapon"):
				var q := int(s.qty)
				Inventory.take(e.inventory, String(s.item), q)
				w.ledger_change(String(s.item), -q)
	Inventory.add(lead.inventory, "club", people.size())
	w.ledger_change("club", people.size())
	var moved := Bands.share_gear(w, defs, people)
	for e in people:
		if Needs.carried_weapon(defs, e, "melee").is_empty():
			return "every one of the band has a weapon once the spares are shared (%d moved)" % moved
	if Bands.armed(defs, people) != people.size():
		return "armed counts them"
	return _problems(w)


# --- tribute ----------------------------------------------------------------------------------------

func tribute_paid_by_a_head() -> String:
	var w := _world()
	var g = _band(w, "brackenford", 6, 14, ["spear"])
	if g == null:
		return "no band could camp"
	var lead = Groups.leader(w, g)
	_stock(w, _store(w, "brackenford"), {"dried_meat": 80, "coin": 60})
	var who = Trouble.decider(w, defs, "brackenford")
	if who == null:
		return "Brackenford has a head"
	Social.shift(w, who.id, lead.id, 100.0)
	lead.ai["renown"] = 20
	var want: int = Trouble.demand(w, defs, "brackenford")
	var had: Array = lead.inventory.duplicate(true)
	if not Bands._resolve_now(w, defs, g, "brackenford", want):
		return "the head answers"
	var ev := _events(w, "band_demand")
	if ev.is_empty() or String(ev[-1].data.choice) != "paid":
		return "a head who thinks well of a known leader pays: %s" % [ev]
	if JSON.stringify(lead.inventory) == JSON.stringify(had):
		return "the goods go to the leader"
	if int(Bands.history(g, "brackenford")[Bands.H_PAID]) != 1 or int(lead.ai.renown) != 21:
		return "paid is remembered and the leader's renown rises: %s, %d" % [Bands.history(g, "brackenford"), int(lead.ai.renown)]
	return _problems(w)


func tribute_refused_by_a_head() -> String:
	var w := _world()
	var g = _band(w, "brackenford", 3, 10)
	if g == null:
		return "no band could camp"
	var lead = Groups.leader(w, g)
	_stock(w, _store(w, "brackenford"), {"dried_meat": 80, "coin": 60, "spear": 6})
	var who = Trouble.decider(w, defs, "brackenford")
	Social.shift(w, who.id, lead.id, -100.0)
	for e in Places.members(w, "brackenford"):
		Inventory.add(e.inventory, "spear", 1)
		w.ledger_change("spear", 1)
	var before := Bands.burn_calls
	if not Bands._resolve_now(w, defs, g, "brackenford", Trouble.demand(w, defs, "brackenford")):
		return "the head answers"
	var ev := _events(w, "band_demand")
	if ev.is_empty() or String(ev[-1].data.choice) != "refused":
		return "a head who despises a weak band's leader refuses: %s" % [ev]
	var h := Bands.history(g, "brackenford")
	if int(h[Bands.H_REFUSED]) != 1 or int(h[Bands.H_WON]) + int(h[Bands.H_LOST]) != 1:
		return "refused, then the raid, remembered: %s" % [h]
	if Bands.burn_calls != before + 1:
		return "a refused band burns (the hook is reached once): %d" % (Bands.burn_calls - before)
	var alight := 0
	for st in w.structures:
		if st.has("fire") and load("res://sim/systems/wear.gd").place_of(w, st) == "brackenford":
			alight += 1
	if alight != 1:
		return "a refused band sets one of the village's buildings alight: %d" % alight
	if not Trouble.keeps_watch(w, "brackenford"):
		return "refusing, they keep a watch"
	return _problems(w)


## The band asks the player's home: it walks there, camps, and the demand waits in Talk.
func _asked(w: World) -> Array:
	var g = _band(w, "homestead", 5, 13, ["club"])
	if g == null:
		return ["no band could camp"]
	_stock(w, Places.stores(w, defs, Places.area(w, "homestead"))[0], {"coin": 300, "dried_meat": 90})
	if not Bands.demand(w, defs, g, "homestead"):
		return ["the band asks"]
	var st := Bands.state(g)
	if not st.has("go"):
		return ["under the player's eyes, the band walks there first"]
	var it := {}
	for x in Story.state(w, "homestead").next:
		if String(x.do) == "band" and int(x.get("extra", {}).get("rb", -1)) == g.id:
			it = x
	if it.is_empty():
		return ["its arrival is due in the storyteller's schedule"]
	Story.state(w, "homestead").next.erase(it)
	w.time = int(it.at)
	if not Story._run_due(w, defs, "homestead", it) or st.has("go"):
		return ["it arrives"]
	var on := {}
	for o in Story.state(w, "homestead").on:
		if int(o.get("rb", -1)) == g.id:
			on = o
	if on.is_empty() or int(on.get("g", -1)) != g.id:
		return ["the band itself is camped at home: %s" % [Story.state(w, "homestead").on]]
	for e in Groups.members(w, g):
		if e.tier == 3:
			return ["come to ask, they are out of tier 3"]
	var pet := {}
	for x in Story.state(w, "homestead").next:
		if String(x.do) == "petition" and int(x.p.get("rb", -1)) == g.id:
			pet = x
	if pet.is_empty():
		return ["the demand comes in the morning"]
	Story.state(w, "homestead").next.erase(pet)
	w.time = int(pet.at)
	if not Story._present(w, defs, "homestead", pet.p.duplicate(true)):
		return ["the petition is put to the player"]
	var p: Dictionary = w.pc_entity().ai.get("petition", {})
	if int(p.get("rb", -1)) != g.id:
		return ["the player has the band's petition: %s" % [p]]
	var words: String = Petitions.words(w, defs, p)
	if not words.contains(String(g.name)):
		return ["the petition names the band: %s" % words]
	print("  (%s)" % words)
	return [g, on]


func tribute_asked_of_the_player() -> String:
	var w := _world()
	var r := _asked(w)
	if r[0] is String:
		return r[0]
	var g = r[0]
	var lead = Groups.leader(w, g)
	var had := Inventory.count(lead.inventory, "coin") + Inventory.count(lead.inventory, "dried_meat")
	var why: String = Commands.apply(w, defs, {"type": "petition", "choice": "pay"})
	if why != "":
		return "paying: %s" % why
	var st := Bands.state(g)
	if int(Bands.history(g, "homestead")[Bands.H_PAID]) != 1 or int(st.y[0]) != 1:
		return "paid by the player, remembered: %s %s" % [Bands.history(g, "homestead"), st.y]
	if Inventory.count(lead.inventory, "coin") + Inventory.count(lead.inventory, "dried_meat") <= had:
		return "the leader carries what was paid"
	# their business done, they go back to their life rather than leaving the world
	var on: Dictionary = r[1]
	Story._end_band(w, defs, "homestead", on)
	if not g.alive or g.ai.has("story") or Groups.members(w, g).size() < 2:
		return "the band goes on living on the map"
	return _problems(w)


func the_player_refuses() -> String:
	var w := _world()
	var r := _asked(w)
	if r[0] is String:
		return r[0]
	var g = r[0]
	var on: Dictionary = r[1]
	var why: String = Commands.apply(w, defs, {"type": "petition", "choice": "refuse"})
	if why != "":
		return "refusing: %s" % why
	var st := Bands.state(g)
	if int(Bands.history(g, "homestead")[Bands.H_REFUSED]) != 1 or int(st.y[1]) != 1:
		return "refused by the player, remembered: %s %s" % [Bands.history(g, "homestead"), st.y]
	if String(on.stage) != "raid":
		return "refused, the raid comes: %s" % on.stage
	# beaten by day: they remember the loss, and burn
	var before := Bands.burn_calls
	Story.broken_by_day(w, defs, "homestead", on, "beaten")
	if int(Bands.history(g, "homestead")[Bands.H_LOST]) != 1 or Bands.burn_calls != before + 1:
		return "beaten, remembered and the burn hook reached: %s, %d" % [Bands.history(g, "homestead"), Bands.burn_calls - before]
	return _problems(w)


# --- growing and shrinking -------------------------------------------------------------------------

func recruit_and_shrink() -> String:
	var w := _world()
	var g = _band(w, "brackenford", 4, 12)
	if g == null:
		return "no band could camp"
	var st := Bands.state(g)
	g.ai["lean"] = 0
	var head = Trouble.decider(w, defs, "brackenford")
	var who = null
	for e in Places.members(w, "brackenford"):
		e.needs["belonging"] = 5.0
		if who == null and Bands.discontented(w, defs, e, head.id if head != null else -1):
			who = e
	if who == null:
		return "someone of Brackenford with nothing to keep them and little feeling for home is discontented"
	var cfg: Dictionary = defs.config.bands.recruit
	var was: float = cfg.chance
	cfg.chance = 1.0
	st["w"] = -1
	if Bands.recruit(w, defs, g, Groups.members(w, g), st) != null:
		cfg.chance = was
		return "a losing band takes nobody in"
	st["w"] = 1
	var got = Bands.recruit(w, defs, g, Groups.members(w, g), st)
	cfg.chance = was
	if got == null or Groups.group_of(w, got) != g or Places.home_id(w, got) != Places.GROUP_HOME + str(g.id):
		return "a fed and winning band takes one of the discontented in"
	if _events(w, "band_recruited").is_empty():
		return "it is recorded"
	var n := Groups.members(w, g).size()
	var lead = Groups.leader(w, g)
	lead.ai["renown"] = 5
	Bands.note(w, defs, g, "brackenford", "lost")
	if int(lead.ai.renown) != 5 - int(defs.config.bands.renown.lost):
		return "a fight lost costs the leader renown"
	var sc: Dictionary = defs.config.bands.scatter
	var was_s: float = sc.chance
	sc.chance = 1.0
	Bands._scatter(w, defs, g, Groups.members(w, g), st)
	sc.chance = was_s
	if Groups.members(w, g).size() != 1 or _events(w, "band_scattered").size() != n - 1:
		return "beaten, its people drift off (all but the leader at chance 1): %d of %d left" % [Groups.members(w, g).size(), n]
	return _problems(w)


func renown() -> String:
	var w := _world()
	var g = _band(w, "eastmere", 3)
	var lead = Groups.leader(w, g)
	var r: Dictionary = defs.config.bands.renown
	Bands.note(w, defs, g, "eastmere", "won")
	Bands.note(w, defs, g, "eastmere", "won")
	Bands.note(w, defs, g, "brackenford", "paid")
	Bands.note(w, defs, g, "eastmere", "lost")
	var want := 2 * int(r.won) + int(r.paid) - int(r.lost)
	if Bands.renown(w, g) != want:
		return "renown %d, want %d" % [Bands.renown(w, g), want]
	for i in 40:
		Bands.note(w, defs, g, "eastmere", "won")
	if Bands.renown(w, g) != int(r.most):
		return "renown stops at its most"
	if Bands.sway(w, defs, {"rb": g.id}, null) <= 0.0:
		return "a known name sways a head toward paying"
	return ""


func spending() -> String:
	var w := _world()
	var g = _band(w, "eastmere", 3)
	if g == null:
		return "no band could camp"
	var people := Groups.members(w, g)
	for e in people:
		for s in e.inventory.duplicate():
			if _food(String(s.item)) or defs.get_def("items", String(s.item)).has("weapon"):
				var q := int(s.qty)
				Inventory.take(e.inventory, String(s.item), q)
				w.ledger_change(String(s.item), -q)
	var coin: String = Far._coin(defs)
	var lead = Groups.leader(w, g)
	Inventory.add(lead.inventory, coin, 30)
	w.ledger_change(coin, 30)
	var market := Bands._market(w, defs)
	if market.is_empty():
		return "the far places make something"
	var bought := Bands.spend(w, defs, g, people)
	var purse := 0
	for e in people:
		purse += Inventory.count(e.inventory, coin)
	var foods := bought.keys().filter(func(k): return _food(String(k)))
	if foods.is_empty():
		return "a band short of food buys some: %s (market %s)" % [bought, market]
	if purse >= 30:
		return "the coin is spent"
	var weapon := Bands._best(defs, market, "weapon")
	if not weapon.is_empty() and purse >= int(weapon.price) and Bands.armed(defs, people) < people.size():
		return "with coin left, the unarmed buy a weapon: %s" % [bought]
	if _events(w, "band_bought").is_empty():
		return "it is recorded"
	print("  (bought %s; %d coin left)" % [bought, purse])
	return _problems(w)


## 1.6: an unarmed band buys a club out of a village's armoury, and its coin goes into a store that takes coin.
func a_smith_is_paid_where_coin_is_kept() -> String:
	var w := _world()
	var g = _band(w, "eastmere", 3)
	if g == null:
		return "no band could camp"
	var people := Groups.members(w, g)
	var coin: String = Far._coin(defs)
	for e in people:
		for s in e.inventory.duplicate():
			if defs.get_def("items", String(s.item)).has("weapon"):
				var q := int(s.qty)
				Inventory.take(e.inventory, String(s.item), q)
				w.ledger_change(String(s.item), -q)
		Inventory.add(e.inventory, "dried_meat", 80)
		w.ledger_change("dried_meat", 80)
		Inventory.add(e.inventory, coin, 10)
		w.ledger_change(coin, 10)
	var P = load("res://sim/systems/places.gd")
	var armouries := []
	for pid in w.place_ids:   # (each village keeps its clubs in an armoury)
		var home: Rect2i = P.area(w, String(pid))
		if home.size == Vector2i.ZERO or P.stores(w, defs, home).is_empty():
			continue
		for y in range(home.position.y, home.end.y - 3):
			var at := Vector2i(home.position.x + 1, y)
			if w.map.walkable(at) and w.structure_at(at) == null and w.structure_at(at + Vector2i(2, 2)) == null:
				var a: Dictionary = w.add_structure(defs, "armoury", at)
				Inventory.add(a.storage, "club", 12)
				w.ledger_change("club", 12)
				armouries.append(a)
				break
	w.index_structures(defs)
	var vw := Bands._village_weapon(w, defs, g)
	if vw.is_empty() or String(vw.store.type) != "armoury":
		return "a village in reach should have a club to sell out of its armoury: %s" % [vw.get("item", "nothing")]
	var bought := Bands.spend(w, defs, g, people)
	if int(bought.get(String(vw.item), 0)) < 1:
		return "an unarmed band with coin buys one: %s" % [bought]
	for a in armouries:
		if Inventory.count(a.storage, coin) > 0:
			return "the coin went into the armoury"
	return _problems(w)


func name_and_history() -> String:
	var w := _world()
	var g = _band(w, "eastmere", 3)
	if not defs.get_def("groups", String(g.ai.type)).names.has(g.name):
		return "a band has a name from the list: %s" % g.name
	Bands.note(w, defs, g, "brackenford", "raid")
	Bands.note(w, defs, g, "brackenford", "won")
	Bands.note(w, defs, g, "eastmere", "refused")
	Bands.note(w, defs, g, "eastmere", "lost")
	var hw := Bands.history_words(g, "brackenford")
	if hw != "raided it once":
		return "its history with Brackenford: %s" % hw
	if Bands.history_words(g, "eastmere") != "been refused once and been driven off once":
		return "its history with Eastmere: %s" % Bands.history_words(g, "eastmere")
	if Bands.history_words(g, "hermitage") != "":
		return "nothing with the hermitage"
	if Bands.origin_words(w, g) == "":
		return "it came from somewhere"
	return ""


# --- size --------------------------------------------------------------------------------------------

func cap_and_split() -> String:
	var w := _world()
	var g = _band(w, "eastmere", 13)
	if g == null:
		return "no band could camp"
	var lead = Groups.leader(w, g)
	lead.ai["renown"] = 10
	var ng = Bands.split(w, defs, g, Groups.members(w, g))
	if ng == null:
		return "past the cap it splits"
	var a := Groups.members(w, g).size()
	var b := Groups.members(w, ng).size()
	if a + b != 13 or a > Bands.cap(defs) or b > Bands.cap(defs) or absi(a - b) > 1:
		return "halves: %d and %d" % [a, b]
	var nl = Groups.leader(w, ng)
	if nl == null or nl == lead or Groups.leader(w, g) != lead:
		return "a new leader for the new band; the old keeps theirs"
	if ng.pos == null or ng.pos == g.pos:
		return "its own camp"
	if not String(Bands.state(ng).get("from", "")).begins_with("split:"):
		return "it remembers where it came from"
	if int(nl.ai.get("renown", 0)) < 5:
		return "the new leader has half the old one's name"
	print("  (%s %d at %s, %s %d at %s)" % [g.name, a, g.pos, ng.name, b, ng.pos])
	return _problems(w)


func three_bands_at_most() -> String:
	var w := _world()
	var a = _band(w, "eastmere", 13)
	var b = _band(w, "brackenford", 3)
	var c = _band(w, "hermitage", 3)
	if a == null or b == null or c == null:
		return "three bands camp"
	if Bands.room(w, defs):
		return "with %d there is no room for another" % int(defs.config.bands.most)
	if Bands.split(w, defs, a, Groups.members(w, a)) != null:
		return "no room: no split"
	if Groups.members(w, a).size() != Bands.cap(defs):
		return "no room: the newest past the cap go their way (%d)" % Groups.members(w, a).size()
	if not Bands.full(w, defs, a):
		return "a band at its cap with no room is full"
	var st := Bands.state(a)
	st["w"] = 1
	defs.config.bands.recruit.chance = 1.0
	var got = Bands.recruit(w, defs, a, Groups.members(w, a), st)
	defs.config.bands.recruit.chance = 0.25
	if got != null:
		return "a full band takes nobody in"
	# wanderers don't found a fourth
	var at: Vector2i = Places.area(w, "homestead").get_center()
	for i in 2:
		var e = Duel.person(w, defs, "Leaver%d" % i, at, [], "defensive", "melee")
		e.ai["wandering"] = {"since": w.time, "from": "homestead"}
	Groups._wanderers(w, defs)
	if Bands.bands(w, defs).size() != 3:
		return "no fourth band: %d" % Bands.bands(w, defs).size()
	return _problems(w)


# --- far bands ----------------------------------------------------------------------------------------

func far_band_lives_a_day_at_a_time() -> String:
	var w := _world()
	var g = _band(w, "eastmere", 4, 12)
	if g == null:
		return "no band could camp"
	var pc := w.pc_entity()
	var d: float = (Vector2(g.pos) - Vector2(pc.pos)).length()
	if d <= Tier3.radius(defs) + Tier3.hysteresis(defs):
		return "the Eastmere band's camp should be far from the homestead: %.0f" % d
	for e in Groups.members(w, g):
		Inventory.add(e.inventory, "dried_meat", 10)
		w.ledger_change("dried_meat", 10)
	w.time += Clock.DAY - w.time % Clock.DAY - 40 * Clock.MINUTE   # 23:20
	w.time -= w.time % (Tier3.UPDATE_EVERY * Clock.MINUTE)
	Sim.run(w, defs, 6 * 60)
	for e in Groups.members(w, g):
		if e.tier != 3:
			return "a far band goes into tier 3 (%s is in tier %d)" % [e.name, e.tier]
		e.t2[Tier3.KEY] = w.time - 13 * Clock.HOUR   # (as if lowered in the morning)
	var food_before := 0
	for e in Groups.members(w, g):
		food_before += Inventory.count(e.inventory, "dried_meat")
	var t0 := Time.get_ticks_usec()
	Sim.run(w, defs, 50 * 60)   # past midnight
	print("  (50 minutes over midnight: %.0f ms)" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var food_after := 0
	for e in Groups.members(w, g):
		if e.tier != 3:
			return "it stays in tier 3 over its day (%s: %d)" % [e.name, e.tier]
		if w.time - int(e.t2.get(Tier3.KEY, 0)) > Clock.HOUR:
			return "its day was lived at midnight"
		food_after += Inventory.count(e.inventory, "dried_meat")
	if food_after >= food_before:
		return "its people ate from their packs (%d -> %d)" % [food_before, food_after]
	var p := _problems(w)
	if p != "":
		return p
	# the player comes near: it lives an hour at a time again
	var spot: Vector2i = g.pos + Vector2i(3, 3)
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var q: Vector2i = g.pos + Vector2i(dx, dy)
			if w.map.walkable(q) and w.structure_at(q) == null and absi(dx) + absi(dy) >= 4:
				spot = q
	pc.pos = spot
	Sim.run(w, defs, 6 * 60)
	for e in Groups.members(w, g):
		if e.tier == 3:
			return "near the player it comes out of tier 3"
	return _problems(w)


# --- how hard ---------------------------------------------------------------------------------------------

func prepared_against_unprepared() -> String:
	var base := _world()
	var g = _band(base, "brackenford", 3, 12, ["club"])
	if g == null:
		return "no band could camp"
	_stock(base, _store(base, "brackenford"), {"dried_meat": 80, "coin": 40, "iron_spear": 2, "leather_jerkin": 2})
	_night(base)
	var d := Codec.to_dict(base, defs, "check")
	var rows := {}
	var n := 24
	for prepared in [false, true]:
		var through := 0
		var arms := 0
		var harmed := 0
		var raiders_lost := 0
		for i in n:
			var w: World = Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs).world
			w._defs = defs
			w.checks = false
			w.rng.seed = 1000 + i
			var gg = w.entities[g.id]
			if prepared:   # a watch kept, everyone grown armed and in a jerkin, two palisades at the way in
				Trouble.set_watch(w, defs, "brackenford")
				var area := Places.area(w, "brackenford")
				var walls := 0
				for y in range(area.position.y, area.end.y):
					for x in range(area.position.x, area.end.x - 3):
						if walls < 2 and [0, 1, 2].all(func(k): return w.map.walkable(Vector2i(x + k, y)) and w.structure_at(Vector2i(x + k, y)) == null):
							w.add_structure(defs, "palisade", Vector2i(x, y), 0.0)
							walls += 1
				for e in Places.members(w, "brackenford"):
					if Trouble._grown(w, defs, e):
						for it in ["spear", "leather_jerkin"]:
							Inventory.add(e.inventory, it, 1)
							w.ledger_change(it, 1)
			var hp := {}
			for e in Places.members(w, "brackenford"):
				hp[e.id] = e.hp
			var before := Groups.members(w, gg).size()
			var res: Dictionary = Bands.raid_now(w, defs, gg, "brackenford")
			if bool(res.took):
				through += 1
			for k in res.get("taken", {}):
				if not _food(String(k)):
					arms += 1
					break
			for id in hp:
				var e = w.entities.get(id)
				if e == null or not e.alive or e.hp < int(hp[id]):
					harmed += 1
					break
			raiders_lost += before - Groups.members(w, gg).size()
		rows["prepared" if prepared else "unprepared"] = {"through": through, "arms": arms, "harmed": harmed, "raiders_lost": raiders_lost}
	print("  (%d night raids by a band of 3 on Brackenford each way: %s)" % [n, rows])
	var u: Dictionary = rows.unprepared
	var p: Dictionary = rows.prepared
	if int(p.through) >= int(u.through):
		return "a prepared household turns more raids back: %s" % [rows]
	if int(p.arms) > 0:
		return "with a watch kept they take no arms: %s" % [rows]
	if int(u.arms) == 0:
		return "unprepared, some raids carry off arms: %s" % [rows]
	if int(p.through) * 3 > int(u.through) * 2 or int(p.through) + int(p.harmed) == 0:
		return "fairly safe (a third fewer get through, and those take only food), not unscathed: %s" % [rows]
	return ""


# --- the storyteller, the skip, saving ----------------------------------------------------------------------

func the_storyteller_sends_a_band() -> String:
	var w := _world()
	var g = _band(w, "brackenford", 5, 13)
	if g == null:
		return "no band could camp"
	g.ai["lean"] = 0
	_stock(w, _store(w, "brackenford"), {"dried_meat": 60, "coin": 40})
	if not Story.fire(w, defs, "greedy", "brackenford"):
		return "a greedy incident at Brackenford"
	if not Bands.state(g).get("dm", {}).has("brackenford"):
		return "the band in reach is the one that comes"
	if _events(w, "band_demand").is_empty():
		return "out of the player's sight the head answers at once"
	return _problems(w)


func a_skip_runs_the_bands() -> String:
	var w := _world()
	var a = _band(w, "brackenford", 6, 13)
	var b = _band(w, "eastmere", 4, 12)
	if a == null or b == null:
		return "two bands camp"
	for e in Groups.members(w, a) + Groups.members(w, b):
		Inventory.add(e.inventory, "dried_meat", 20)
		w.ledger_change("dried_meat", 20)
	Skip.begin(w, defs)
	var t0 := Time.get_ticks_msec()
	Skip.run(w, defs, 40)
	var kinds := {}
	for ev in w.events:
		if String(ev.kind).begins_with("band_") or ev.kind == "raided":
			kinds[ev.kind] = int(kinds.get(ev.kind, 0)) + 1
	print("  (40 days skipped in %.1f s: %s; bands %s)" % [(Time.get_ticks_msec() - t0) / 1000.0, kinds,
			Bands.bands(w, defs).map(func(g): return "%s %d" % [g.name, Groups.members(w, g).size()])])
	return _problems(w)


func save_and_load() -> String:
	var w := _world()
	var g = _band(w, "eastmere", 4)
	var lead = Groups.leader(w, g)
	Bands.note(w, defs, g, "brackenford", "raid")
	Bands.note(w, defs, g, "brackenford", "won")
	Bands.note(w, defs, g, "eastmere", "paid", true)
	Bands.state(g)["from"] = "came:eastmere"
	w.time -= w.time % (Tier3.UPDATE_EVERY * Clock.MINUTE)
	Sim.run(w, defs, 6 * 60)
	var tiers := Groups.members(w, g).map(func(e): return e.tier)
	var d := Codec.to_dict(w, defs, "check")
	var w2: World = Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs).world
	var g2 = w2.entities.get(g.id)
	if g2 == null or JSON.stringify(g2.ai.get("rb", {})) != JSON.stringify(g.ai.rb):
		return "the band's memory survives a reload: %s / %s" % [g.ai.rb, g2.ai.get("rb", {}) if g2 != null else null]
	if int(w2.entities[lead.id].ai.get("renown", -1)) != int(lead.ai.renown):
		return "and the leader's renown"
	if Groups.members(w2, g2).map(func(e): return e.tier) != tiers:
		return "and its people's tiers: %s / %s" % [tiers, Groups.members(w2, g2).map(func(e): return e.tier)]
	w2._defs = defs
	w2.checks = true
	Sim.run(w2, defs, 30 * 60)
	return _problems(w2)


func help_says_so() -> String:
	var t: String = Help.text("groups", defs)
	for want in ["Bands grow", "tribute", "weapons, armour, and coin", "splits", "Realm"]:
		if not t.contains(want):
			return "Help (groups) says %s" % want
	return ""
