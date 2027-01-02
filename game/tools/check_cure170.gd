extends SceneTree
## 1.7 (systems/cure.gd; docs/HEALERS_170_PLAN.md): going to be healed. tests/test_cure170.py runs it.
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_cure170.gd [-- --only name]

const Args := preload("res://tools/args.gd")
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Social := preload("res://sim/systems/social.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Commands := preload("res://sim/core/commands.gd")
const EventText := preload("res://view/event_text.gd")
const Cure := preload("res://sim/systems/cure.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")

const UTC := "2026-12-31T00:00:00Z"
const NAMES := ["one_lesson_wont_do", "a_practised_healer_does", "they_go_and_come_home_well", "a_healer_at_home_keeps_them_home", "nobody_heard_of_nobody_goes", "too_far_to_be_in_time",
	"the_caring_are_owed", "the_greedy_want_paying", "a_debt_is_carried_over", "left_at_their_home", "a_skip_pays_what_is_owed", "gone_for_nothing_is_remembered", "an_old_limp_is_knitted", "a_save_on_the_road", "a_skip_sees_to_it", "they_come_to_you", "you_pay_or_owe", "medicine_to_sell", "no_one_turned_away",
		"healers_learn_to_knit", "healers_come_to_the_mender", "healers_live_by_it"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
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


## A made world with the fever on somebody of one village, nobody there with any medicine, and a healer of another they
## have heard of: {w, e, h, from, to}.
func _there(coin := 60) -> Dictionary:
	var w := World.new()
	w.found(defs, 1, UTC, true, {"map": "made"})
	w._defs = defs
	w.checks = true
	w.time += 7 * Clock.HOUR - w.time % Clock.DAY + Clock.DAY
	var home := Places.home_id(w, w.pc_entity())
	var ids := []
	for p in w.map.places:
		if String(p.id) != home and Places.members(w, String(p.id)).size() >= 3:
			ids.append(String(p.id))
	var best := []
	for a in ids:
		for b in ids:
			if a == b:
				continue
			var d := Vector2(Places.area(w, a).get_center()).distance_to(Vector2(Places.area(w, b).get_center()))
			if best.is_empty() or d < float(best[0]):
				best = [d, a, b]
	var from: String = best[1]
	var to: String = best[2]
	for p in w.living_people():
		p.skills.erase("medicine")
		p.conditions.clear()
		p.injuries.clear()
		p.ai.erase("news")
	var Trouble = load("res://sim/systems/trouble.gd")
	var e = Places.members(w, from).filter(func(m): return Trouble._grown(w, defs, m))[0]
	var h = Places.members(w, to).filter(func(m): return Trouble._grown(w, defs, m))[0]
	h.skills["medicine"] = 6.0
	h.ai["traits"] = ["steady", "curious"]
	Social.shift(w, e.id, h.id, 15.0)
	var st = Places.fullest_store(w, defs, Places.area(w, from))
	if coin > 0:
		_give(w, st.storage, Rounds._coin(defs), coin)
	else:
		for s in Places.stores(w, defs, Places.area(w, from)):
			_lose(w, s.storage, Rounds._coin(defs))
		_lose(w, e.inventory, Rounds._coin(defs))
	Disease.fall_ill(w, defs, e, "fever")
	return {"w": w, "e": e, "h": h, "from": from, "to": to}


func _give(w, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _lose(w, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


func _n(w, kind: String) -> int:
	return w.events.filter(func(ev): return String(ev.kind) == kind).size()


func _said(w) -> String:
	var out := PackedStringArray()
	for ev in w.events:
		if String(ev.kind) in ["went_to_heal", "came_to_heal", "healed_visitor", "went_home_well", "healer_wanted_pay", "healer_paid", "healer_unpaid", "died"]:
			out.append("%s day %d %02d:00 %s" % [ev.kind, Clock.day(int(ev.t)), Clock.hour(int(ev.t)), EventText.told(ev, w, defs)])
	return "; ".join(out.slice(-10))


## Hours of the world lived until `done` or `most` have gone.
func _live(t: Dictionary, done: Callable, most: int) -> bool:
	for i in most:
		Sim.run(t.w, defs, Clock.HOUR)
		if bool(done.call()):
			return true
	return false


func one_lesson_wont_do() -> String:
	var t := _there()
	t.h.skills["medicine"] = 1.5
	var why := Injuries.treat(t.w, defs, t.h, t.e, true)
	if why == "" or not "Medicine 5" in why:
		return "one lesson treated a fever: \"%s\"" % why
	t.e.conditions.clear()
	Disease.fall_ill(t.w, defs, t.e, "chill")
	why = Injuries.treat(t.w, defs, t.h, t.e, true)
	if why != "":
		return "and a chill it didn't: " + why
	Injuries.inflict(t.w, defs, t.e, "broken_arm")
	why = Injuries.treat(t.w, defs, t.h, t.e, true)
	if why == "" or not Injuries.has(t.e, "broken_arm") or bool(t.e.injuries[0].treated):
		return "a broken arm was treated, or spoiled: \"%s\" %s" % [why, t.e.injuries]
	return ""


func a_practised_healer_does() -> String:
	var t := _there()
	Injuries.inflict(t.w, defs, t.e, "broken_arm")
	var why := Injuries.treat(t.w, defs, t.h, t.e, true)
	if why != "" or Injuries.has(t.e, "broken_arm") or not bool(t.e.conditions[0].treated):
		return "not treated: \"%s\" %s %s" % [why, t.e.injuries, t.e.conditions]
	return ""


func they_go_and_come_home_well() -> String:
	var t := _there()
	var w = t.w
	var e = t.e
	if not _live(t, func(): return _n(w, "came_to_heal") > 0, 48):
		return "never got there: cure %s, weigh %s; %s" % [e.ai.get("cure"), Cure.weigh(w, defs, e), _said(w)]
	if not _live(t, func(): return _n(w, "healed_visitor") > 0, 36):
		return "never healed: cure %s, %s" % [e.ai.get("cure"), _said(w)]
	if e.ai.has(Cure.OWES):
		return "with coin for it, they owe %s" % [e.ai.owes]
	if not _live(t, func(): return not e.alive or (not e.ai.has("cure") and Places.home_area(w, e).grow(4).has_point(e.pos)), 24 * 14):
		return "not home after a fortnight: cure %s, conditions %s, at %s; %s" % [e.ai.get("cure"), e.conditions, e.pos, _said(w)]
	if not e.alive or not e.conditions.is_empty():
		return "home dead or sick: %s" % _said(w)
	print("  " + _said(w))
	var bad: Array = Invariants.check(w, defs)
	return "" if bad.is_empty() else str(bad)


func a_healer_at_home_keeps_them_home() -> String:
	var t := _there()
	var m = Places.members(t.w, t.from).filter(func(o): return o != t.e)[0]
	m.skills["medicine"] = 5.0
	var go := Cure.weigh(t.w, defs, t.e)
	if not go.is_empty():
		return "went to %s with a healer at home" % [go]
	m.skills["medicine"] = 4.9
	return "" if not Cure.weigh(t.w, defs, t.e).is_empty() else "stayed, with only a beginner at home"


func nobody_heard_of_nobody_goes() -> String:
	var t := _there()
	t.w.opinions.erase(Vector2i(t.e.id, t.h.id))
	for m in Places.members(t.w, t.from):
		t.w.opinions.erase(Vector2i(m.id, t.h.id))
	var go := Cure.weigh(t.w, defs, t.e)
	return "" if go.is_empty() else "went to a healer nobody at home knew of: %s" % [go]


func too_far_to_be_in_time() -> String:
	var t := _there()
	var hours := float(Cure.weigh(t.w, defs, t.e).get("hours", 0.0))
	t.e.conditions[0].since = t.w.time - 3 * Clock.DAY + int((hours - 0.5) * Clock.HOUR)
	return "" if hours > 0.5 and Cure.weigh(t.w, defs, t.e).is_empty() else "set out %.1f hours for it with less left" % hours


## There, with nothing to pay with.
func _broke(traits: Array) -> Dictionary:
	var t := _there(0)
	t.h.ai["traits"] = traits
	_live(t, func(): return _n(t.w, "healed_visitor") + _n(t.w, "healer_wanted_pay") > 0, 72)
	return t


func the_caring_are_owed() -> String:
	var t := _broke(["caring", "steady"])
	if _n(t.w, "healed_visitor") != 1 or not t.e.ai.has(Cure.OWES):
		return "not healed, or nothing owed: %s; %s" % [t.e.ai.get(Cure.OWES), _said(t.w)]
	return ""


func the_greedy_want_paying() -> String:
	var t := _broke(["greedy", "steady"])
	if _n(t.w, "healer_wanted_pay") != 1 or t.e.conditions.is_empty() or bool(t.e.conditions[0].treated):
		return "treated for nothing: %s" % _said(t.w)
	return ""


func a_debt_is_carried_over() -> String:
	var t := _there()
	t.e.conditions.clear()
	t.e.ai[Cure.OWES] = {"h": int(t.h.id), "to": t.to, "w": 20, "t": t.w.time}
	var coin := Rounds._coin(defs)
	var had := Inventory.count(t.h.inventory, coin)
	if not _live(t, func(): return _n(t.w, "healer_paid") > 0, 96):
		return "never paid: %s, cure %s; %s" % [t.e.ai.get(Cure.OWES), t.e.ai.get("cure"), _said(t.w)]
	if t.e.ai.has(Cure.OWES) or t.w.events.filter(func(ev): return ev.kind == "healer_paid")[0].data.items.is_empty():
		return "nothing handed over (%d before): %s" % [had, _said(t.w)]
	return ""


## The healer out when they come to pay: they wait a while, and leave it in the healer's stores.
func left_at_their_home() -> String:
	var t := _there()
	t.e.conditions.clear()
	var coin := Rounds._coin(defs)
	_lose(t.w, t.e.inventory, coin)
	_give(t.w, t.e.inventory, coin, 5)
	t.e.ai[Cure.OWES] = {"h": int(t.h.id), "to": t.to, "w": 20, "t": t.w.time}
	t.e.ai["cure"] = {"to": t.to, "h": int(t.h.id), "stage": "in", "t": t.w.time, "in": t.w.time, "why": "owes", "with": {coin: 5}}
	var area := Places.area(t.w, t.to)
	t.h.pos = Vector2i(5, 5)   # (out on the far side of the map)
	var had := Places.count_at(t.w, defs, area, coin)
	Cure._still(t.w, defs, t.e)
	if not t.e.ai.has(Cure.OWES) or String(t.e.ai.cure.stage) != "in":
		return "they didn't wait"
	t.w.time += Cure.LEAVE_IT
	Cure._still(t.w, defs, t.e)
	if t.e.ai.has(Cure.OWES) or Places.count_at(t.w, defs, area, coin) != had + 5:
		return "owes %s, %d coin in their stores, from %d" % [t.e.ai.get(Cure.OWES), Places.count_at(t.w, defs, area, coin), had]
	return ""


## With nobody there to see to them they go home, and don't set out again the next morning.
func gone_for_nothing_is_remembered() -> String:
	var t := _there()
	t.e.ai["cure"] = {"to": t.to, "h": int(t.h.id), "stage": "in", "t": t.w.time, "in": t.w.time, "why": "set"}
	t.w.time += Cure.WAIT_DAYS * Clock.DAY + Clock.HOUR
	Cure._still(t.w, defs, t.e)
	if String(t.e.ai.cure.stage) != "home":
		return "still there"
	var no := int(t.e.ai.get(Cure.NO_WAY, 0)) - int(t.w.time)
	return "" if no == Cure.VAIN_SET * Clock.DAY else "they'd set out again in %d hours" % (no / Clock.HOUR)


## An old hurt: they walk to somebody who knits, far from the player, and come home whole; and in a skip.
func an_old_limp_is_knitted() -> String:
	for skip in [false, true]:
		var t := _there()
		t.e.conditions.clear()
		t.e.injuries = [{"id": "limp", "since": t.w.time - 30 * Clock.DAY, "treated": false}]
		t.h.skills["magic"] = 20.0
		t.h.spells = ["mend", "knit"]
		for id in t.e.needs:
			t.e.needs[id] = 100.0
		if skip:
			t.w.skipping = true
			Cure.day(t.w, defs)
		else:
			_live(t, func(): return _n(t.w, "knitted") > 0, 96)
		if _n(t.w, "knitted") != 1 or not t.e.injuries.is_empty():
			return "%s: not knitted: cure %s, till %s; %s" % ["a skip" if skip else "live", t.e.ai.get("cure"), t.e.ai.get(Cure.NO_WAY), _said(t.w)]
	return ""


func a_save_on_the_road() -> String:
	var t := _there()
	if not _live(t, func(): return t.e.ai.has("cure"), 12):
		return "never set out"
	var d: Dictionary = Codec.to_dict(t.w, defs, UTC)
	var got = Codec.from_dict(JSON.parse_string(Codec.to_json(d)), defs)
	var w2 = got.world if got is Dictionary else got
	var e2 = w2.entities[t.e.id]
	if int(e2.ai.cure.h) != t.h.id or String(e2.ai.cure.to) != t.to:
		return "the errand was lost: %s" % [e2.ai.get("cure")]
	w2._defs = defs
	var t2 := {"w": w2, "e": e2}
	return "" if _live(t2, func(): return _n(w2, "healed_visitor") > 0, 72) else "never healed after the load: %s" % _said(w2)


func a_skip_sees_to_it() -> String:
	var t := _there()
	t.w.skipping = true
	Cure.day(t.w, defs)
	if t.e.ai.has("cure") or not bool(t.e.conditions[0].treated) or _n(t.w, "healed_visitor") != 1:
		return "not seen to: cure %s, %s; %s" % [t.e.ai.get("cure"), t.e.conditions, _said(t.w)]
	return ""


func a_skip_pays_what_is_owed() -> String:
	var t := _there()
	t.e.conditions.clear()
	t.e.ai[Cure.OWES] = {"h": int(t.h.id), "to": t.to, "w": 6, "t": t.w.time - 5 * Clock.DAY}
	var st = Places.fullest_store(t.w, defs, Places.area(t.w, t.from))
	_give(t.w, st.storage, "dried_berries", 600)
	t.w.skipping = true
	Cure.day(t.w, defs)
	if t.e.ai.has(Cure.OWES) or t.e.ai.has("cure") or _n(t.w, "healer_paid") != 1:
		return "still owed: %s, %s; %s" % [t.e.ai.get(Cure.OWES), t.e.ai.get("cure"), _said(t.w)]
	return ""


func they_come_to_you() -> String:
	var t := _there()
	var pc = t.w.pc_entity()
	t.h.skills.erase("medicine")
	pc.skills["medicine"] = 6.0
	Social.shift(t.w, t.e.id, pc.id, 15.0)
	var hours := float(Cure.weigh(t.w, defs, t.e).get("hours", 0.0))
	if hours <= 0.0:
		return "nobody would come to the player: %s" % [Cure.weigh(t.w, defs, t.e)]
	if not _live(t, func(): return _n(t.w, "came_to_heal") > 0, 48):
		return "never came: %s" % _said(t.w)
	var coin := Rounds._coin(defs)
	var had := Inventory.count(pc.inventory, coin)
	pc.pos = Places.free_beside(t.w, Rect2i(t.e.pos, Vector2i.ONE), t.e.pos)
	pc.action = null
	var why := Commands.apply(t.w, defs, {"type": "treat", "target": t.e.id})
	if why != "":
		return "the treatment was refused: " + why
	if Inventory.count(pc.inventory, coin) <= had or not t.e.ai.cure.has("seen"):
		return "not paid, or not marked seen: %s" % [t.e.ai.cure]
	return ""


func you_pay_or_owe() -> String:
	var t := _there()
	var pc = t.w.pc_entity()
	var coin := Rounds._coin(defs)
	t.h.ai["traits"] = ["caring", "steady"]
	pc.conditions.clear()
	Disease.fall_ill(t.w, defs, pc, "fever")
	var n := Cure.asks_coin(t.w, defs, t.h, pc)
	if n < 1:
		return "a stranger asks nothing for it"
	_lose(t.w, pc.inventory, coin)
	_give(t.w, pc.inventory, coin, n + 20)
	t.h.pos = Places.free_beside(t.w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	t.h.tier = 1
	var said := Commands.apply(t.w, defs, {"type": "ask", "of": t.h.id, "request": "treat"})
	if not bool(pc.conditions[0].treated) or Inventory.count(pc.inventory, coin) != 20 or pc.ai.has(Cure.OWES):
		return "asked %d coin: treated %s, %d coin left, owes %s (%s)" % [n, pc.conditions, Inventory.count(pc.inventory, coin), pc.ai.get(Cure.OWES), said]
	pc.conditions.clear()
	Disease.fall_ill(t.w, defs, pc, "flux")
	_lose(t.w, pc.inventory, coin)
	Commands.apply(t.w, defs, {"type": "ask", "of": t.h.id, "request": "treat"})
	if not bool(pc.conditions[0].treated) or Cure.owed_coin(defs, t.h, pc) < n:
		return "the caring healer didn't let the player owe it: %s, owes %s" % [pc.conditions, pc.ai.get(Cure.OWES)]
	_give(t.w, pc.inventory, coin, 50)
	var why := Commands.apply(t.w, defs, {"type": "pay_healer", "of": t.h.id})
	return "" if why == "" and not pc.ai.has(Cure.OWES) and Inventory.count(pc.inventory, coin) == 50 - n else "paying it: \"%s\", %d coin left" % [why, Inventory.count(pc.inventory, coin)]


## A healer who lives for it, in a village with enough to eat, brews for more than their own; one who doesn't keeps the few.
func medicine_to_sell() -> String:
	var Remedies = load("res://sim/systems/remedies.gd")
	var Undertakings = load("res://sim/systems/undertakings.gd")
	var t := _there()
	t.e.conditions.clear()
	var st = Places.fullest_store(t.w, defs, Places.area(t.w, t.to))
	_give(t.w, st.storage, "dried_berries", 600)
	if not Undertakings.fed(t.w, defs, t.to):
		return "%s isn't fed" % t.to
	t.h.ai["traits"] = ["steady", "curious"]
	t.h.ai["aim"] = {"id": "care"}
	var lots: int = Remedies.shelf_want(t.w, defs, t.to)
	t.w.time += Clock.DAY
	t.h.skills["medicine"] = 3.0
	var few: int = Remedies.shelf_want(t.w, defs, t.to)
	if few != Remedies.STOCK_DOSES or lots < few + 5:
		return "a healer who lives for it would have %d on the shelf, a beginner %d" % [lots, few]
	return ""


func no_one_turned_away() -> String:
	var Covenant = load("res://sim/systems/covenant.gd")
	var t := _there(0)
	t.h.ai["traits"] = ["greedy", "steady"]
	if bool(Cure.takes(t.w, defs, t.h, t.e)[0]):
		return "the greedy healer would take them for nothing anyway"
	var pe = t.w.entities[int(t.w.place_ids[t.to])]
	pe.ai["cov"] = {"id": "no_turning", "by": t.h.id}
	var kept := 0
	for d in 20:
		t.w.time += Clock.DAY
		if bool(Cure.takes(t.w, defs, t.h, t.e)[0]):
			kept += 1
	if kept < 12:
		return "with \"%s\", they'd be taken in on %d days of 20" % [Covenant.line("no_turning"), kept]
	# a head who heals, in a village that cares most for looking after people, comes round to it; one who can't heal, where nobody can, never
	t.h.ai["bent"] = {"hearth": 1.0}
	for m in Places.members(t.w, t.to):
		m.skills.erase("medicine")
	if Covenant.pick(t.w, defs, t.to, t.h) == "no_turning":
		return "nobody there can heal, and they promise it"
	return ""


func healers_learn_to_knit() -> String:
	var Surplus = load("res://sim/systems/surplus.gd")
	var t := _there()
	for m in t.w.living_people():
		m.spells = []
		m.skills.erase("magic")
	if not Surplus.healing_wanted(t.w, defs, t.to).is_empty():
		return "a healer who doesn't live for it wants magic"
	t.h.ai["aim"] = {"id": "care"}
	if Surplus.healing_wanted(t.w, defs, t.to) != ["skill:magic"]:
		return "first they'd learn magic: %s" % [Surplus.healing_wanted(t.w, defs, t.to)]
	t.h.skills["magic"] = 12.0
	var w1: Array = Surplus.healing_wanted(t.w, defs, t.to)
	if not "spell:mend" in w1:
		return "then to mend: %s" % [w1]
	var who = t.e
	who.skills["magic"] = 20.0
	who.spells = ["mend"]
	var te = Surplus.teacher_for(t.w, defs, t.h, "spell:mend", t.to)
	if te != who:
		return "the one who can teach it isn't found"
	t.h.spells = ["mend"]
	return "" if Surplus.healing_wanted(t.w, defs, t.to).is_empty() else "somebody there mends already"


func healers_come_to_the_mender() -> String:
	var Gods = load("res://sim/systems/gods.gd")
	var t := _there()
	var of := func(lv: float) -> float:
		t.h.skills["medicine"] = lv
		var all := 0.0
		var m := 0.0
		for r in Gods.weights(t.w, defs, t.h):
			all += float(r[1])
			if String(r[0]) == "mender":
				m = float(r[1])
		return m / all
	var a: float = of.call(0.0)
	var b: float = of.call(40.0)
	print("  drawn to the Mender: %.2f knowing nothing of healing, %.2f a master of it" % [a, b])
	return "" if b > a * 1.5 else "healing draws nobody to the Mender"


## healers_live_by_it: made worlds left alone for most of two seasons. The healing villages keep themselves in food, and what
## they do for others is paid for; they are still a village like any, so most of what its people do isn't healing.
func healers_live_by_it() -> String:
	var Rings = load("res://sim/systems/rings.gd")
	var Raids = load("res://sim/systems/raids.gd")
	var paid := 0
	var healed := 0
	var fed := 0
	var all := 0
	for seed_n in [2, 4]:
		var w := World.new()
		w.found(defs, seed_n, UTC, true, {"map": "made"})
		w._defs = defs
		Skip.begin(w, defs)
		var since: int = w.events.size()
		for d in 100:
			Chronicle.day(w, defs)
			since = mini(since, w.events.size())   # (old news goes as the days do)
			for i in range(since, w.events.size()):
				var ev: Dictionary = w.events[i]
				paid += 1 if String(ev.kind) == "healer_paid" or String(ev.kind) == "healed_visitor" and int(ev.data.paid) > 0 else 0
				healed += 1 if String(ev.kind) == "healed_visitor" else 0
			since = w.events.size()
		w.skipping = false
		for p in w.map.places:
			var pid := String(p.id)
			if Rings.kind_of(w, pid) != "healers" or Places.members(w, pid).is_empty():
				continue
			all += 1
			var days: float = Places.food_days(w, defs, pid, Raids.per_day_food(defs)).days
			fed += 1 if days >= 10.0 else 0
			print("    seed %d, %s: %d people, %.0f days of food" % [seed_n, pid, Places.members(w, pid).size(), days])
	print("    %d healed away from home, %d paid for it; %d of %d healing villages fed" % [healed, paid, fed, all])
	if all == 0:
		return "no healing village in either world"
	if fed * 2 <= all:
		return "%d of %d healing villages have ten days of food" % [fed, all]
	return "" if healed > 0 else "nobody from elsewhere was healed"
