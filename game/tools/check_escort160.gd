extends SceneTree
## 1.6 (systems/escort.gd; docs/ROAD_160_PLAN.md): guards for hire. tests/test_escort160.py runs it.
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_escort160.gd [-- --only name]

const Args := preload("res://tools/args.gd")
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Rings := preload("res://sim/systems/rings.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Social := preload("res://sim/systems/social.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const EventText := preload("res://view/event_text.gd")
const Waylay := preload("res://sim/systems/waylay.gd")
const Whereabouts := preload("res://sim/systems/whereabouts.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Commands := preload("res://sim/core/commands.gd")
const Escort := preload("res://sim/systems/escort.gd")

const UTC := "2026-12-31T00:00:00Z"
const NAMES := ["a_quiet_road_goes_unguarded", "heard_ill_of_they_hire", "good_fighters_of_any_village", "who_wants_for_nothing_stays", "half_stay_at_home", "paid_half_and_half",
	"paid_in_kind", "unpaid_they_mind", "along_and_home_again", "one_side_in_a_fight", "a_save_on_the_road", "a_skip_ends_it",
	"you_hire_them", "you_are_asked", "you_walk_off"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	if args.has("save"):   # (a world for ui_road160_check: `--what hire | guard`)
		var t := _gathering() if String(args.get("what", "hire")) == "hire" else _asked()
		var f := FileAccess.open(String(args.save), FileAccess.WRITE)
		f.store_string(Codec.to_json(Codec.to_dict(t.w, defs, UTC)))
		f.close()
		quit(0)
		return
	var only := String(args.get("only", ""))
	var failed := 0
	for name in NAMES:
		if only != "" and name != only:
			continue
		var got = call(name)
		var msg: String = got if got is String else "a script error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A made world with a mercenary village, and two others near it, `from` with a rich load for `to` and coin in store.
func _there(robbed := 3, esteem := 20.0) -> Dictionary:
	var w := World.new()
	w.found(defs, 1, UTC, true, {"map": "made"})
	w._defs = defs
	w.checks = true
	w.time += 7 * Clock.HOUR - w.time % Clock.DAY + Clock.DAY
	var merc := ""
	for p in w.map.places:
		if Rings.kind_of(w, String(p.id)) == Escort.KIND:
			merc = String(p.id)
	var home := Places.home_id(w, w.pc_entity())
	var near := []
	for p in w.map.places:
		var id := String(p.id)
		if id != merc and id != home and not Places.members(w, id).is_empty():
			near.append([Escort.Lazy.l(Escort.WAYS).between(w, merc, id), id])
	near.sort()
	var from: String = near[0][1]
	var to: String = near[1][1]
	for row in Trouble.fighters(w, defs, merc):
		row[1].needs["esteem"] = esteem
	var st = Places.fullest_store(w, defs, Places.area(w, from))
	_give(w, st.storage, Rounds._coin(defs), 200)
	for i in robbed:
		var a := Vector2(Places.area(w, from).get_center())
		var b := Vector2(Places.area(w, to).get_center())
		Waylay.ill(w, from, Vector2i(a.lerp(b, 0.4 + 0.1 * i)))
	var c = Rounds.carrier(w, defs, from)
	return {"w": w, "merc": merc, "from": from, "to": to, "c": c, "st": st}


func _give(w, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


## They set out with forty coin. How many guards.
func _go(t: Dictionary, n := 40) -> int:
	_give(t.w, t.st.storage, "coin", n)
	if not Rounds._set_out(t.w, defs, t.c, t.from, t.to, "sell", {"coin": n}):
		return -1
	return t.c.ai.round.get("guards", []).size()


func a_quiet_road_goes_unguarded() -> String:
	var t := _there(0)
	var n := _go(t)
	if n != 0:
		return "%d guards on a road nobody was ever robbed on" % n
	t = _there(3)
	n = _go(t, 1)
	return "" if n == 0 else "%d guards for one coin" % n


func heard_ill_of_they_hire() -> String:
	var t := _there()
	var n := _go(t)
	if n < 1:
		return "nobody hired (%d) for %.0f of goods at %.2f; offers %s" % [n, Waylay.worth_of(defs, {"coin": 40}), Waylay.danger(t.w, t.from, t.to),
				Escort.offers(t.w, defs, t.merc, 10.0, 0.9)]
	var ev := {}
	for x in t.w.events:
		if String(x.kind) == "hired_guards":
			ev = x
	if ev.is_empty() or not EventText.told(ev, t.w, defs).contains("hired"):
		return "not told: %s" % [ev]
	print("   ", EventText.told(ev, t.w, defs), "  pay ", Escort.of(t.w, t.c, true).map(func(m): return [m.inventory, m.ai.escort.owed]))
	Escort.gather(t.w, t.c)
	return "" if Waylay.beside(t.w, t.c).size() == n + 1 else "they don't count beside the load"


## Well fed, well thought of, and with no purpose in fighting: no pay is enough.
## With no mercenary village left, a good fighter of another village goes, for want of esteem; one who can't fight isn't asked.
func good_fighters_of_any_village() -> String:
	var t := _there()
	var w = t.w
	for m in Places.members(w, t.merc).duplicate():
		load("res://sim/systems/needs.gd").die(w, defs, m, "wounds")
	Escort.Lazy.l("res://sim/systems/bent.gd")._memo = {}
	var from := ""
	for v in Escort.villages(w, defs, t.from):
		if v[2] == 0:
			return "still a mercenary village: %s" % [v]
		if from == "" and v[1] != t.to and Places.members(w, v[1]).size() >= 2:
			from = v[1]
		for m in Places.members(w, v[1]):
			m.needs["esteem"] = 10.0
			for item in ["spear", "shield"]:
				var n: int = Inventory.count(m.inventory, item)
				if n > 0:
					Inventory.take(m.inventory, item, n)
					w.ledger_change(item, -n)
			m.skills["melee"] = 0.0
	if from == "":
		return "nobody lives near"
	for o in Escort.offers(w, defs, from, 5.0, 0.9):
		if o.worth < Escort.GOOD:
			return "somebody who can't fight (%.1f) offers to guard" % o.worth
	for e in Places.members(w, from).filter(func(m): return Escort.Lazy.l(Escort.THREAT).fighter(w, defs, m) > 0.0).slice(0, 2):
		e.skills["melee"] = 60.0
		e.attributes["strength"] = 16
		for item in ["spear", "shield"]:
			_give(w, e.inventory, item, 1)
	var got: Array = Escort.offers(w, defs, from, 5.0, 0.9)
	print("   %s: %s" % [from, got.map(func(o): return [o.m.name, snappedf(o.worth, 0.1), roundi(o.asks), o.why])])
	if got.is_empty():
		return "a good fighter who wants esteem doesn't offer"
	var n := _go(t)
	return "" if n >= 1 else "and nobody hires them"


func who_wants_for_nothing_stays() -> String:
	var t := _there(3, 95.0)
	var st = Places.fullest_store(t.w, defs, Places.area(t.w, t.merc))
	_give(t.w, st.storage, "cheese", 2000)
	for row in Trouble.fighters(t.w, defs, t.merc):
		row[1].ai.erase("purpose")
	var n := _go(t)
	return "" if n == 0 else "%d went, wanting for nothing" % n


func half_stay_at_home() -> String:
	var t := _there()
	var all: int = Trouble.fighters(t.w, defs, t.merc).size()
	var out := 0
	for i in 5:
		var c = Rounds.carrier(t.w, defs, t.from)
		if c == null:
			break
		t.c = c
		out += maxi(0, _go(t))
	if out < 1 or out > all / 2:
		return "%d of %d fighters are out" % [out, all]
	return ""


func paid_half_and_half() -> String:
	var t := _there()
	if _go(t) < 1:
		return "nobody hired"
	var m = Escort.of(t.w, t.c, true)[0]
	var owed: Dictionary = m.ai.escort.owed.duplicate()
	if owed.is_empty():
		return "nothing owed"
	var had := {}
	for item in owed:
		had[item] = Inventory.count(m.inventory, item)
		if int(had[item]) < int(owed[item]):
			return "%d %s in hand, %d owed" % [had[item], item, owed[item]]
	var r: Dictionary = t.c.ai.round
	Rounds._home(t.w, defs, t.c)
	for item in owed:
		if Inventory.count(m.inventory, item) != int(had[item]) + int(owed[item]):
			return "home, and paid %d of %d" % [Inventory.count(m.inventory, item) - int(had[item]), owed[item]]
	if String(m.ai.get("escort", {}).get("stage", "home")) != "home" or r.is_empty():
		return "paid, and not going home"
	var bad: Array = Array(Invariants.check(t.w, defs))
	return "" if bad.is_empty() else str(bad.slice(0, 3))


## 1.7 (guard_paid_in_kind): what was promised all eaten, its worth in coin; no coin either, in other goods.
func paid_in_kind() -> String:
	var T = Escort.Lazy.l("res://sim/systems/trade.gd")
	for how in ["coin", "goods"]:
		var t := _there()
		if _go(t) < 1:
			return "nobody hired"
		var w = t.w
		var m = Escort.of(w, t.c, true)[0]
		var area := Places.area(w, t.from)
		m.ai.escort.owed = {"pottage": 4}
		Places.take_at(w, defs, area, "pottage", 9999)
		for st in [t.c.inventory]:
			Inventory.take(st, "pottage", 9999)
		if how == "goods":
			Places.take_at(w, defs, area, "coin", 9999)
			Inventory.take(t.c.inventory, "coin", 9999)
		else:
			_give(w, Places.fullest_store(w, defs, area).storage, "coin", 40)
		_give(w, Places.fullest_store(w, defs, area).storage, "linen", 12)
		var was := Social.opinion(w, m.id, t.c.id)
		var off: Array = Array(Invariants.check(w, defs))   # (what this check itself took out of the stores)
		Rounds._home(w, defs, t.c)
		var ev := {}
		for x in w.events:
			if String(x.kind) == "guards_unpaid":
				return "%s: left unpaid: %s" % [how, x]
			if String(x.kind) == "guards_paid_kind":
				ev = x
		if ev.is_empty():
			return "%s: never told" % how
		print("  ", EventText.told(ev, w, defs))
		if (how == "coin") != ev.data.items.has("coin"):
			return "%s: paid %s" % [how, ev.data.items]
		var worth := 0.0
		for item in ev.data.items:
			worth += T.base_worth(defs, item) * int(ev.data.items[item])
		var due: float = 4.0 * T.base_worth(defs, "pottage")
		if absf(worth - due) > 0.5 * due + 0.5:
			return "%s: worth %.1f for %.1f: %s" % [how, worth, due, ev.data.items]
		if Social.opinion(w, m.id, t.c.id) < was:
			return "%s: paid, and thinks the worse of them" % how
		var bad: Array = Array(Invariants.check(w, defs)).filter(func(b): return not b in off)
		if not bad.is_empty():
			return str(bad.slice(0, 3))
	return ""


func unpaid_they_mind() -> String:
	var t := _there()
	if _go(t) < 1:
		return "nobody hired"
	var m = Escort.of(t.w, t.c, true)[0]
	var was := Social.opinion(t.w, m.id, t.c.id)
	for st in Places.stock_from(t.w, defs, Places.area(t.w, t.from)).duplicate():   # (1.7: nothing at all to pay with)
		Places.take_at(t.w, defs, Places.area(t.w, t.from), String(st.item), 9999)
	Rounds._home(t.w, defs, t.c)
	if Social.opinion(t.w, m.id, t.c.id) >= was:
		return "unpaid, and no worse thought of"
	for x in t.w.events:
		if String(x.kind) == "guards_unpaid":
			print("  ", EventText.told(x, t.w, defs))
			return ""
	return "never told"


## Hour by hour, away from the player: they come, the load waits for them, they go along, and home.
func along_and_home_again() -> String:
	var t := _there()
	var w = t.w
	if _go(t) < 1:
		return "nobody hired"
	var gs: Array = Escort.of(w, t.c, true)
	var with := 0
	var far := 0
	for i in 90:
		w.time += Clock.HOUR
		for p in [t.c] + gs:
			if p.ai.has("round"):
				if Escort.waiting(w, p) and Escort._off(p.pos, Places.area(w, t.from).get_center()) > 40:
					return "the load left without them"
				Rounds.hour_away(w, defs, p)
			elif p.ai.has("escort"):
				Escort.hour_away(w, defs, p)
		if t.c.ai.has("round") and not t.c.ai.round.has("meet"):
			var off: int = gs.map(func(m): return Escort._off(m.pos, t.c.pos)).max()
			with += int(off <= 12)
			far = maxi(far, off)
		if not t.c.ai.has("round") and gs.all(func(m): return not m.ai.has("escort")):
			break
	if t.c.ai.has("round"):
		return "ninety hours on, still on the road: %s" % [t.c.ai.round]
	if gs.any(func(m): return m.ai.has("escort")):
		return "the guards never got home: %s" % [gs.map(func(m): return [m.pos, m.ai.escort])]
	if with < 4:
		return "with the load %d hours only (%d tiles off at the most)" % [with, far]
	if gs.any(func(m): return not Places.area(w, t.merc).grow(3).has_point(m.pos)):
		return "home, and not there"
	return ""


func one_side_in_a_fight() -> String:
	var t := _there()
	if _go(t) < 1:
		return "nobody hired"
	var m = Escort.of(t.w, t.c, true)[0]
	if not Combat.friendly(t.w, m, t.c) or not Combat.friendly(t.w, t.c, m):
		return "a guard doesn't go to the help of the one they guard"
	var other = Places.members(t.w, t.to)[0]
	if Combat.friendly(t.w, m, other):
		return "...and goes to anybody's"
	Escort.gather(t.w, t.c)
	var S = Escort.Lazy.l(Escort.SALLY)
	var ours: float = S.strength(t.w, defs, Waylay.beside(t.w, t.c))
	if ours <= S.strength(t.w, defs, [t.c]):
		return "a guard adds nothing"
	return ""


func a_save_on_the_road() -> String:
	var t := _there()
	if _go(t) < 1:
		return "nobody hired"
	for i in 3:
		t.w.time += Clock.HOUR
		for m in Escort.of(t.w, t.c, true):
			Escort.hour_away(t.w, defs, m)
	var r = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(t.w, defs, "t"))), defs).world
	r._defs = defs
	var c = r.entities[t.c.id]
	if Escort.of(r, c, true).size() != Escort.of(t.w, t.c, true).size():
		return "forgotten by a save"
	Rounds._home(r, defs, c)
	return "" if r.entities[Escort.of(t.w, t.c, true)[0].id].ai.escort.owed.is_empty() else "after a reload, not paid"


## The rest of it at once (the day step): there, home, paid, and nobody left on the road.
func a_skip_ends_it() -> String:
	var t := _there()
	if _go(t) < 1:
		return "nobody hired"
	var gs: Array = Escort.of(t.w, t.c, true)
	t.w.skipping = true
	Rounds._finish(t.w, defs, t.c)
	t.w.skipping = false
	if t.c.ai.has("round") or gs.any(func(m): return m.ai.has("escort")):
		return "still at it"
	var bad: Array = Array(Invariants.check(t.w, defs))
	return "" if bad.is_empty() else str(bad.slice(0, 3))


# --- the player -----------------------------------------------------------------------------------------------

## The player's trading band, gathering, hires; the guard comes to them, and is paid the rest when it is over.
func _gathering() -> Dictionary:
	var t := _there(0)
	var w = t.w
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var Trip = Escort.Lazy.l(Escort.TRIPS)
	pc.pos = Places.free_beside(w, Places.area(w, home), Places.area(w, home).get_center())
	_give(w, pc.inventory, "coin", 60)
	for p in w.map.places:
		Whereabouts.learned(w, pc, String(p.id))
	var ways: Array = Trip.targets(w, defs, pc, "trade").filter(func(x): return String(x.to) != t.merc)
	if ways.is_empty():
		return {"why": "nowhere to trade"}
	t.to = String(ways[0].to)
	var why: String = Trip.set_trip(w, defs, pc, "trade", t.to)
	if why != "":
		return {"why": "no trip to %s: %s" % [t.to, why]}
	return t


func you_hire_them() -> String:
	var t := _gathering()
	if t.has("why"):
		return t.why
	var w = t.w
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var Trip = Escort.Lazy.l(Escort.TRIPS)
	var why := ""
	var rows := Escort.for_hire(w, defs)
	if rows.is_empty():
		return "nobody for hire; villages %s, known %s" % [Escort.villages(w, defs, home), Whereabouts.reachable(w, defs, pc).keys()]
	var m = rows[0].m
	var total := 0
	for x in rows[0].pay:
		total += int(x.qty)
	print("   ", m.name, " asks ", rows[0].pay, ", here in ", rows[0].come)
	var coin := Inventory.count(pc.inventory, "coin")
	why = Commands.apply(w, defs, {"type": "hire_guard", "of": m.id})
	if why != "":
		return why
	var owed: Dictionary = m.ai.escort.owed.duplicate()
	if Inventory.count(pc.inventory, "coin") >= coin or (owed.is_empty() and total > 1):   # (one coin has no half)
		return "nothing paid (%d of %d left), or nothing owed: %s" % [Inventory.count(pc.inventory, "coin"), coin, owed]
	if Escort.for_hire(w, defs).any(func(o): return o.m == m):
		return "hired, and still for hire"
	for i in 16:
		w.time += Clock.HOUR
		Tiers.step(w, defs, m)
		if Escort._off(m.pos, pc.pos) <= 3:
			break
	if Escort._off(m.pos, pc.pos) > 12:
		return "sixteen hours on they are %d tiles off" % Escort._off(m.pos, pc.pos)
	var g = Trip.band_of(w, pc)
	Trip.state(g)["out"] = w.time
	var had := {}
	for item in owed:
		had[item] = Inventory.count(m.inventory, item)
	Trip.finish(w, defs, g, "traded")
	if Trip.band_of(w, pc) != null:
		Trip.on_end(w, defs, g, "done")
	for item in owed:
		if Inventory.count(m.inventory, item) != int(had[item]) + int(owed[item]):
			return "over, and paid %d of %d %s" % [Inventory.count(m.inventory, item) - int(had[item]), owed[item], item]
	if String(m.ai.get("escort", {}).get("stage", "home")) != "home":
		return "over, and not going home"
	var bad: Array = Array(Invariants.check(w, defs))
	return "" if bad.is_empty() else str(bad.slice(0, 3))


## A player who can fight, living near, and a village with a load to guard.
func _asked(coin := 14) -> Dictionary:
	var t := _there()
	var pc = t.w.pc_entity()
	pc.born = t.w.time - 30 * Clock.year_seconds(defs.config.calendar)
	pc.skills["melee"] = 6.0
	pc.attributes["strength"] = 16
	for item in ["spear", "shield"]:
		_give(t.w, pc.inventory, item, 1)
	var home := Places.home_id(t.w, pc)
	pc.pos = Places.free_beside(t.w, Places.area(t.w, home), Places.area(t.w, home).get_center())
	_go(t, coin)
	return t


func you_are_asked() -> String:
	var t := _asked()
	var w = t.w
	var pc = w.pc_entity()
	var p: Dictionary = pc.ai.get("petition", {})
	if String(p.get("kind", "")) != "guard":
		return "not asked (as a fighter %.1f, %d tiles away): %s" % [Escort.Lazy.l(Escort.THREAT).fighter(w, defs, pc), int(Escort.Lazy.l(Escort.WAYS).between(w, Places.home_id(w, pc), t.from)), p]
	print("   ", Petitions.words(w, defs, p))
	print("   ", Petitions.options(w, defs, p)[0])
	if not Escort.waiting(w, t.c):
		return "they went without waiting for an answer"
	var why: String = Petitions.answer(w, defs, "yes")
	if why != "":
		return why
	if not Escort.waiting(w, t.c):
		return "they didn't wait for the player to come"
	pc.pos = Places.free_beside(w, Rect2i(t.c.pos, Vector2i.ONE), t.c.pos)
	var had := {}
	for item in pc.ai.escort.owed:
		had[item] = [Inventory.count(pc.inventory, item), int(pc.ai.escort.owed[item])]
	if Escort.waiting(w, t.c):
		return "the player there, and still they wait"
	if not Waylay.beside(w, t.c).has(pc):
		return "the player doesn't count beside the load"
	Rounds._home(w, defs, t.c)
	for item in had:
		if Inventory.count(pc.inventory, item) != int(had[item][0]) + int(had[item][1]):
			return "paid %d %s of %d" % [Inventory.count(pc.inventory, item) - int(had[item][0]), item, had[item][1]]
	if pc.ai.has("escort"):
		return "home, and still on it"
	for x in w.events:
		if String(x.kind) == "guard_paid":
			print("   ", EventText.told(x, w, defs))
	var bad: Array = Array(Invariants.check(w, defs))
	return "" if bad.is_empty() else str(bad.slice(0, 3))


func you_walk_off() -> String:
	var t := _asked()
	var w = t.w
	var pc = w.pc_entity()
	if String(pc.ai.get("petition", {}).get("kind", "")) != "guard":
		return "not asked"
	Petitions.answer(w, defs, "yes")
	pc.pos = Places.free_beside(w, Rect2i(t.c.pos, Vector2i.ONE), t.c.pos)
	Escort.waiting(w, t.c)
	var was := Social.opinion(w, t.c.id, pc.id)
	pc.pos = Places.free_beside(w, Rect2i(t.c.pos + Vector2i(-80, 0), Vector2i.ONE), t.c.pos)
	Escort.player_hour(w)
	if pc.ai.has("escort") or Social.opinion(w, t.c.id, pc.id) >= was:
		return "eighty tiles off, and nobody minds"
	print("   ", EventText.told(w.events[-1], w, defs))
	var no := _asked()
	Petitions.answer(no.w, defs, "no")
	return "" if not Escort.waiting(no.w, no.c) else "told no, they wait all the same"
