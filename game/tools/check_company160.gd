extends SceneTree
## 1.6 (home_is_people, true_hermits, seek_company, feast_for_company; docs/BELONGING_160_PLAN.md):
## systems/company.gd and what it leans on. Each on a new made world, with somebody alone in one village and a
## friend of theirs in the next. tests/test_company160.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_company160.gd [-- --only <name>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Longing := preload("res://sim/systems/longing.gd")
const Company := preload("res://sim/systems/company.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Comfort := preload("res://sim/systems/comfort.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Hardening := preload("res://sim/systems/hardening.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const AI := preload("res://sim/systems/ai.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const NeedCards := preload("res://view/need_cards.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-31T00:00:00Z"

const SCENARIOS := [
	"an_empty_house_gives_little", "the_sheet_says_what_would_help", "a_band_is_company_as_it_was", "the_solitary_are_at_home_alone",
	"nobodys_need_jumps_on_an_old_save",
	"the_lonely_call_on_a_friend", "they_walk_there_by_the_hour", "the_day_step_makes_the_call_too", "nobody_calls_while_home_is_hungry", "nobody_calls_too_far",
	"a_friend_is_asked_home", "the_day_step_asks_them_too", "nobody_is_asked_who_would_not_come", "no_room_no_asking",
	"the_lonely_move_to_people_they_like", "a_low_home_holds_a_feast", "no_feast_out_of_the_winters_food",
	"a_life_goal_goes_courting_with_a_present", "a_friend_to_be_made_at_home", "a_lonely_friend_calls_on_the_player", "the_player_is_never_moved", "it_goes_on_the_same_after_a_reload",
]

var defs: Defs
var ch: Dictionary


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	ch = defs.get_def("needs", "belonging").change
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in SCENARIOS:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _saved(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _content(e) -> void:
	for n in e.needs:
		e.needs[n] = 100.0
	e.moodlets = []
	e.ai.erase("bench")


func _feed(w: World, pid: String, days: float) -> void:
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage.duplicate():
			if float(defs.get_def("items", sk.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(sk.item, -int(sk.qty))
				st.storage.erase(sk)
	var nut := float(defs.get_def("items", "dried_berries").properties.nutrition)
	_put(w, pid, "dried_berries", int(days * Raids.per_day_food(defs) / nut) * Places.members(w, pid).size())
	Priorities.forget(w)


func _storehouse(w: World, pid: String) -> void:
	var area := Places.area(w, pid)
	for y in range(area.position.y, area.end.y - 3):
		for x in range(area.position.x, area.end.x - 3):
			if Building.placement_problem(w, defs, "storehouse", Vector2i(x, y)) == "":
				w.add_structure(defs, "storehouse", Vector2i(x, y))
				return


func _put(w: World, pid: String, item: String, n: int) -> void:
	if n <= 0:
		return
	var area := Places.area(w, pid)
	var st = Places.store_for(w, defs, Places.members(w, pid)[0], area, item)
	if st == null:
		st = Raids.store_in(w, area)
	Inventory.add(st.storage, item, n)
	w.ledger_change(item, n)


func _think(w: World, e) -> AI.Think:
	var t: AI.Think = AI.think_of(e)
	while not AI.think_step(w, defs, t):
		pass
	return t


func _option(t: AI.Think, name: String) -> Dictionary:
	var best := {}
	for o in t.options:
		if String(o.name) == name and (best.is_empty() or float(o.score) > float(best.score)):
			best = o
	return best


func _day_of(w: World, e, home: Rect2i, supply := {}):
	var folk: Array = Places.members(w, Places.home_id(w, e))
	return Chronicle.day_of(e, home, Raids.store_in(w, home), Places.fires_in_use(w, defs, home), supply, {}, null, {"foods": [], "members": folk, "target": 0.0})


func _ledger(w: World) -> String:
	return Array(Invariants.check(w, defs)).filter(func(p): return "ledger" in String(p)).reduce(func(a, p): return a + String(p) + "; ", "")


func _diff(a, b, at: String) -> String:
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):
				return "%s.%s only in the first" % [at, k]
			var d := _diff(a[k], b[k], "%s.%s" % [at, k])
			if d != "":
				return d
		return "" if a.size() == b.size() else "%s has more in the second" % at
	if a is Array and b is Array:
		for i in mini(a.size(), b.size()):
			var d := _diff(a[i], b[i], "%s[%d]" % [at, i])
			if d != "":
				return d
		return "" if a.size() == b.size() else "%s: %d and %d" % [at, a.size(), b.size()]
	return "" if a == b else "%s: %s and %s" % [at, str(a).left(120), str(b).left(120)]


## Somebody alone at home, lonely, and their friend, in the next village: both villages fed, everybody else
## content, at eight in the morning: [world, them, the friend, their village, the friend's].
func _apart(days_food := 90.0) -> Array:
	var w := World.new()
	w.found(defs, 5, UTC, true, {"map": "made"})
	w._defs = defs
	w.checks = true
	var pc_home := Places.home_id(w, w.pc_entity())
	var ids: Array = w.map.places.map(func(p): return String(p.id)).filter(func(p): return p != pc_home and Places.members(w, p).size() >= 2)
	var best := []
	for a in ids:
		for b in ids:
			var d := Vector2(Places.area(w, a).get_center()).distance_to(Vector2(Places.area(w, b).get_center()))
			if a != b and (best.is_empty() or d < best[0]):
				best = [d, a, b]
	var at: String = best[1]
	var to: String = best[2]
	var t: int = w.time - w.time % Clock.DAY + 8 * Clock.HOUR
	w.time = t if t >= w.time else t + Clock.DAY
	var e = Places.members(w, at).filter(func(m): return Trouble._grown(w, defs, m))[0]
	for o in Places.members(w, at).duplicate():
		if o != e:
			Moving.move(w, defs, o, ids.filter(func(p): return p != at and p != to)[0], "food")
	var f = Places.members(w, to).filter(func(m): return Trouble._grown(w, defs, m))[0]
	for x in [e, f]:
		for b in Social.bonds_of(w, x.id):
			if String(b.type) != "home":
				Social.end(w, b, "faded")
		x.ai["traits"] = ["caring", "steady"]
	for o in w.living_people():
		_content(o)
		for k in ["aim", "faith", "fit", "land_fit", "moved_at"]:
			o.ai.erase(k)
	w.opinions[Vector2i(e.id, f.id)] = 45.0
	w.opinions[Vector2i(f.id, e.id)] = 45.0
	Social.form(w, "friend", e.id, f.id)
	for pid in [at, to]:
		_storehouse(w, pid)
		_storehouse(w, pid)
		_feed(w, pid, days_food)
	e.needs["belonging"] = 20.0
	Longing.forget(w)
	Priorities.forget(w)
	return [w, e, f, at, to]


func _went(w: World, kind := "went_to_see") -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


# --- what a home gives ----------------------------------------------------------------------------

func an_empty_house_gives_little() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	Social.end(w, Social.bonds_between(w, e.id, r[2].id, "friend")[0], "faded")
	var got := []
	for n in 5:
		got.append(roundi(Needs.belonging_target(w, defs, e, ch)))
		Chronicle._new_adult(w, defs, "Newcomer", w.time - 30 * Clock.year_seconds(defs.config.calendar), r[3])
	print("    alone %d; with one, two, three, and four others: %s" % [got[0], got.slice(1)])
	if got != [12, 25, 38, 51, 51]:
		return "expected 12, 25, 38, 51, and 51, got %s" % [got]
	return ""


func the_sheet_says_what_would_help() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var sum := 0.0
	var said := PackedStringArray()
	for p in NeedCards.belonging(w, defs, e, ch):
		sum += float(p[0])
		if float(p[0]) != 0.0:
			said.append("%d %s" % [roundi(float(p[0])), p[1]])
	var help := NeedCards.company_wanted(w, defs, e, ch)
	print("    %s. %s" % ["; ".join(said), help])
	if absf(sum - Needs.belonging_goal(w, defs, e, "belonging", ch)) > 0.01:
		return "the lines come to %.1f, and it settles towards %.1f" % [sum, Needs.belonging_goal(w, defs, e, "belonging", ch)]
	if not "empty house gives little" in help or not "Somebody to live with" in help:
		return "it should say what an empty house gives, and what would help: %s" % help
	e.ai["traits"] = ["solitary", "steady"]
	help = NeedCards.company_wanted(w, defs, e, ch)
	print("    solitary: %s" % help)
	return "the solitary aren't told to fill the house: %s" % help if "live with" in help else ""


func a_band_is_company_as_it_was() -> String:
	var r := _apart()
	var w: World = r[0]
	var m = r[2]
	var party: Array = Places.members(w, r[4]).slice(0, 2)
	for e in party:
		Social.end(w, Social.bonds_of(w, e.id, "home")[0], "left")
	if not Groups.found_band(w, defs, party):
		return "no band"
	var out := []
	for off in [true, false]:
		Company.off = off
		out.append(roundi(Needs.belonging_target(w, defs, m, ch)) if m in party else -1)
	print("    one of a band: %d before, %d now; lives at %s" % [out[0], out[1], Places.home_id(w, m)])
	return "" if out[0] == out[1] and out[1] >= 40 else "a band's people should have what they had"


func the_solitary_are_at_home_alone() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	e.ai["traits"] = ["solitary", "steady"]
	Social.end(w, Social.bonds_between(w, e.id, r[2].id, "friend")[0], "faded")
	var alone := Needs.belonging_target(w, defs, e, ch)
	Company.off = true
	var was := Needs.belonging_target(w, defs, e, ch)
	Company.off = false
	Chronicle._new_adult(w, defs, "Newcomer", w.time - 30 * Clock.year_seconds(defs.config.calendar), r[3])
	var two := Needs.belonging_target(w, defs, e, ch)
	print("    alone %.0f (1.5: %.0f), with somebody else there %.0f; missing company %.1f" % [alone, was, two, Company.misses(w, defs, e)])
	if alone != 40.0 or alone < was or two != alone:
		return "a home of their own is all they need"
	return "the solitary don't move for company" if Company.misses(w, defs, e) > 0.0 else ""


func nobodys_need_jumps_on_an_old_save() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	Social.end(w, Social.bonds_between(w, e.id, r[2].id, "friend")[0], "faded")
	e.needs["belonging"] = 40.0
	var w2: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
	w2._defs = defs
	var e2 = w2.entities[e.id]
	if float(e2.needs.belonging) != 40.0:
		return "it jumped on loading: %.1f" % float(e2.needs.belonging)
	for h in 5:
		Needs.tick(w2, defs, e2, Clock.HOUR)
		w2.time += Clock.HOUR
	print("    40 at loading, %.1f five hours on" % float(e2.needs.belonging))
	return "" if absf(float(e2.needs.belonging) - 35.0) < 0.6 else "a point an hour, no more"


# --- calling --------------------------------------------------------------------------------------

## With the player near: chosen, walked, and talked.
func the_lonely_call_on_a_friend() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var f = r[2]
	w.pc_entity().pos = Places.free_beside(w, Rect2i(e.pos, Vector2i.ONE), e.pos)
	e.tier = 1
	Social.shift(w, f.id, e.id, -20.0)   # (a friend, but not one who would move for them)
	var o := _option(_think(w, e), "see_friend")
	if not o.is_empty():
		return "with company not yet looked for at home, that comes first: %s" % o
	e.ai["bench"] = {"company": w.time + 6 * Clock.HOUR}
	o = _option(_think(w, e), "see_friend")
	print("    %s" % o)
	if o.is_empty() or int(o.t) != f.id or String(o.src) != "call" or absf(float(o.score) - AI.COMPANY_LONELY) > 0.001:
		return "nobody to talk to at home: their friend is called on, at company's own heed"
	if AI.why_reason(w, defs, e, o, {}) != "o:belonging:call":
		return "the report should know why: %s" % AI.why_reason(w, defs, e, o, {})
	e.needs["belonging"] = 90.0   # (hardly short of it: under every chore)
	Longing.forget(w)
	var l := Longing.option(w, defs, e, true, func(_s): return false)
	print("    hardly short of it: %s" % l)
	if not l.is_empty() and float(l.score) > Longing.HIGH:
		return "only the lonely put it before the chores"
	e.needs["belonging"] = 20.0
	Longing.forget(w)
	var was := float(Social.opinion(w, f.id, e.id))
	Company.act(w, defs, e, o)
	if not e.ai.has("seeing"):
		return "they should have set out"
	var hours := 0
	while _went(w).is_empty() and hours < 12:
		w.pc_entity().pos = Places.free_beside(w, Rect2i(e.pos, Vector2i.ONE), e.pos)   # (the bubble goes with them)
		_content(w.pc_entity())
		Sim.run(w, defs, Clock.HOUR)
		hours += 1
	print("    there in %d h; %s; %s thinks %.0f of them, was %.0f; talk lately %.2f" % [hours, _went(w).map(func(ev): return EventText.sentence(ev, w, defs)), f.name, Social.opinion(w, f.id, e.id), was, Social.talk_lately(w, e)])
	if _went(w).is_empty():
		return "nobody got there (%s)" % [e.ai.get("goal")]
	if Social.opinion(w, f.id, e.id) <= was or Social.talk_lately(w, e) <= 0.5 or e.ai.has("seeing"):
		return "a call warms both, is talk, and is over"
	return ""


func they_walk_there_by_the_hour() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var f = r[2]
	Social.shift(w, f.id, e.id, -20.0)
	e.tier = 2
	e.ai["bench"] = {"company": w.time + 24 * Clock.HOUR}
	var from: Vector2i = e.pos
	var t := _think(w, e)
	var o := _option(t, "see_friend")
	if o.is_empty():
		return "no call: %s" % [t.options.map(func(x): return "%s %.2f" % [x.name, x.score])]
	Company.act_away(w, defs, e, o)
	var mid: Vector2i = e.pos
	var n := 1
	while _went(w).is_empty() and n < 10:
		w.time += Clock.HOUR
		_content(e)
		Tiers.step(w, defs, e)
		n += 1
	print("    %s to %s after an hour; there in %d" % [from, mid, n])
	if _went(w).is_empty():
		return "nobody got there"
	return "" if mid != from else "an hour's walk should have got them somewhere"


func the_day_step_makes_the_call_too() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	Social.shift(w, r[2].id, e.id, -20.0)
	w.skipping = true
	var d = _day_of(w, e, Places.area(w, r[3]))
	AI.why_on = true
	AI.why_who = {}
	var used := Company.first(w, defs, d, 3.0)
	var noted: Dictionary = AI.why_who.get(e.id, {})
	AI.why_on = false
	print("    %.1f of 3 h, noted %s; %s" % [used, noted.keys(), _went(w).size()])
	if _went(w).size() != 1 or used <= 0.0 or not noted.has("own:belonging:call"):
		return "a call by the day"
	d = _day_of(w, e, Places.area(w, r[3]))
	w.time += Clock.DAY
	Company.first(w, defs, d, 8.0)
	if _went(w).size() != 1:
		return "not again the next day"
	w.time += 2 * Clock.DAY
	e.needs["belonging"] = 20.0
	Company.first(w, defs, d, 8.0)
	return "" if _went(w).size() == 2 else "but after a few"


func nobody_calls_while_home_is_hungry() -> String:
	var r := _apart(1.0)
	var w: World = r[0]
	var e = r[1]
	e.ai["bench"] = {"company": w.time + 24 * Clock.HOUR}
	for tier in [1, 2]:
		e.tier = tier
		var o := _option(_think(w, e), "see_friend")
		if not o.is_empty():
			return "with a day's food at home nobody goes visiting: %s" % o
	w.skipping = true
	Company.first(w, defs, _day_of(w, e, Places.area(w, r[3])), 8.0)
	if not _went(w).is_empty():
		return "nor by the day"
	return ""


func nobody_calls_too_far() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var c := {"light": true, "home": Places.area(w, r[3]), "hid": r[3]}
	var near: Array = Company._folk(w, defs, e, c)
	var mid := Vector2(Places.area(w, r[3]).get_center())
	var far := ""
	for p in w.map.places:
		if Places.members(w, String(p.id)).size() > 0 and (far == "" or Vector2(Places.area(w, String(p.id)).get_center()).distance_to(mid) > Vector2(Places.area(w, far).get_center()).distance_to(mid)):
			far = String(p.id)
	Moving.move(w, defs, r[2], far, "food")
	c.erase("folk")
	var out: Array = Company._folk(w, defs, e, c)
	print("    %.1f h there and back and a stay; from %s, none" % [float(near[0].hours) if not near.is_empty() else -1.0, far])
	return "" if near.size() == 1 and out.is_empty() else "a day there and back is as far as anybody goes (%d, %d)" % [near.size(), out.size()]


# --- asking them home ------------------------------------------------------------------------------

## The friend's own village is hungry and has little to hold them.
func _worse_off(w: World, f, pid: String) -> void:
	_feed(w, pid, 2.0)
	for o in Places.members(w, pid):
		w.opinions[Vector2i(f.id, o.id)] = 0.0
	w.opinions[Vector2i(f.id, f.id)] = 0.0


func a_friend_is_asked_home() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var f = r[2]
	_worse_off(w, f, r[4])
	e.tier = 2
	e.ai["bench"] = {"company": w.time + 24 * Clock.HOUR}
	var o := _option(_think(w, e), "see_friend")
	print("    they would gain %.2f; %s" % [Moving.gain_at(w, defs, f, r[3]), o])
	if o.is_empty() or String(o.src) != "ask_in":
		return "a friend who would come is asked"
	Company.act_away(w, defs, e, o)
	for n in 10:
		if not _went(w, "moved").filter(func(ev): return ev.data.why == "asked").is_empty():
			break
		w.time += Clock.HOUR
		_content(e)
		Tiers.step(w, defs, e)
	var evs: Array = _went(w, "moved").filter(func(ev): return ev.data.why == "asked")
	if evs.is_empty() or Places.home_id(w, f) != r[3]:
		return "they should have come home with them"
	print("    " + EventText.sentence(evs[0], w, defs))
	return "" if e.name + " asked them" in EventText.sentence(evs[0], w, defs) else "it should say who asked"


func the_day_step_asks_them_too() -> String:
	var r := _apart()
	var w: World = r[0]
	_worse_off(w, r[2], r[4])
	w.skipping = true
	var before := Needs.belonging_target(w, defs, r[1], ch)
	Company.first(w, defs, _day_of(w, r[1], Places.area(w, r[3])), 6.0)
	print("    lives at %s; belonging settles at %.0f, was %.0f" % [Places.home_id(w, r[2]), Needs.belonging_target(w, defs, r[1], ch), before])
	return "" if Places.home_id(w, r[2]) == r[3] and Needs.belonging_target(w, defs, r[1], ch) > before + 12.0 else "they should have come"


func nobody_is_asked_who_would_not_come() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var c := {"light": true, "home": Places.area(w, r[3]), "hid": r[3]}
	for o in Places.members(w, r[4]):
		w.opinions[Vector2i(r[2].id, o.id)] = 80.0
	if not Company._ask_in(w, defs, e, c).is_empty():
		return "well off among people they like, they wouldn't come (%.2f)" % Moving.gain_at(w, defs, r[2], r[3])
	if Company._call(w, defs, e, c).is_empty():
		return "but may be called on"
	return ""


func no_room_no_asking() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	_worse_off(w, r[2], r[4])
	var c := {"light": true, "home": Places.area(w, r[3]), "hid": r[3]}
	if Company._ask_in(w, defs, e, c).is_empty():
		return "with room, they are asked"
	e.ai["traits"] = ["solitary", "steady"]
	if not Company._ask_in(w, defs, e, c).is_empty():
		return "the solitary ask nobody in"
	e.ai["traits"] = ["caring", "steady"]
	var home := Places.area(w, r[3])
	var others: Array = w.living_people().filter(func(o): return o != e and o != r[2] and o.id != w.pc)
	while Places.free_beds(w, defs, home) > 0:
		others.pop_back().bed = Places.free_bed(w, defs, home)
		w._roster = {}
	return "" if Company._ask_in(w, defs, e, c).is_empty() else "with no bed free, nobody is"


# --- moving ---------------------------------------------------------------------------------------

func the_lonely_move_to_people_they_like() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var b0 := {}
	var out := []
	for lvl in [5.0, 60.0]:
		for o in Places.members(w, r[4]):
			w.opinions[Vector2i(e.id, o.id)] = 30.0
		e.needs["belonging"] = lvl
		b0 = Moving.better_place(w, defs, e)
		out.append([lvl, Company.misses(w, defs, e), snappedf(Moving.gain_at(w, defs, e, r[4]), 0.01), b0])
	print("    " + str(out))
	if out[0][3].is_empty() or String(out[0][3].why) != "company":
		return "isolated, they would go to people they like"
	if float(out[1][1]) != 0.0 or String(out[1][3].get("why", "")) == "company":
		return "nobody well off for company moves for it"
	Moving.go(w, defs, e, r[4], "company")
	print("    " + EventText.sentence(w.events[-1], w, defs))
	return ""


# --- the feast ------------------------------------------------------------------------------------

func _table(days_food: float) -> Array:
	var r := _apart(days_food)
	var w: World = r[0]
	for x in 2:
		_content(Chronicle._new_adult(w, defs, "Newcomer", w.time - 30 * Clock.year_seconds(defs.config.calendar), r[3]))
	_feed(w, r[3], days_food)
	for item in ["bread", "cheese", "smoked_fish", "berries", "roots"]:
		if defs.has("items", item):
			_put(w, r[3], item, 6)
	for o in Places.members(w, r[3]):
		_content(o)
		o.needs["belonging"] = 25.0
	for s in Places.in_area(w, Places.area(w, r[3])):
		if defs.get_def("structures", s.type).has("burns"):
			s["fuel"] = 24.0
	var pe = w.entities.get(int(w.place_ids[r[3]]))
	pe.ai.erase("feasted")
	Longing.forget(w)
	Priorities.forget(w)
	Comfort._due.clear()
	return r


func a_low_home_holds_a_feast() -> String:
	var r := _table(160.0)
	var w: World = r[0]
	var head = Trouble.decider(w, defs, r[3])
	w.time += 10 * Clock.HOUR
	Longing.forget(w)
	var who := Places.members(w, r[3]).filter(func(o): return Comfort.due(w, defs, o))
	print("    called by %s; %s decides there" % [who.map(func(o): return o.name), head.name])
	if who.size() != 1 or who[0] != head:
		return "whoever decides for the home calls it"
	head.tier = 2
	var o := _option(_think(w, head), "feast")
	if o.is_empty() or AI.why_reason(w, defs, head, o, {}) != "o:belonging:feast_for_company":
		return "the think offers it, and says what for: %s" % o
	var was := Needs.belonging_target(w, defs, head, ch)
	w.skipping = true
	while Clock.day(w.time) % Comfort.DAY_STEP_EVERY != 0:
		w.time += Clock.DAY
	Longing.forget(w)
	Comfort.day_step(w, defs, {"id": r[3]}, Places.members(w, r[3]))
	if _went(w, "feast").size() != 1:
		return "the day step holds it too"
	if Needs.belonging_target(w, defs, head, ch) < was + 9.0:
		return "a feast is good for belonging"
	for m in Places.members(w, r[3]):
		m.needs["belonging"] = 70.0
	w.entities[int(w.place_ids[r[3]])].ai.erase("feasted")
	Longing.forget(w)
	return "nobody calls one for company who has it" if Company.calls_feast(w, defs, head, r[3]) else ""


func no_feast_out_of_the_winters_food() -> String:
	var r := _table(160.0)
	var w: World = r[0]
	while Clock.season(w.time, defs.config.calendar) != "autumn" or Clock.season(w.time + Clock.DAY, defs.config.calendar) == "autumn":
		w.time += Clock.DAY   # (the last day of autumn: the winter's food should be in)
	var l: Dictionary = Priorities.larder(w, defs, r[3])
	for d in [160.0, 70.0, 30.0, 15.0, 10.0]:
		_feed(w, r[3], d)
		for item in ["berries", "roots", "smoked_fish"]:
			_put(w, r[3], item, 6)
		Longing.forget(w)
		l = Priorities.larder(w, defs, r[3])
		var by := Company._feast_caller(w, defs, r[3])
		var left := float(l.have) - Comfort.FEAST_PER_HEAD * Places.members(w, r[3]).size()
		if by >= 0 and left < float(l.want):
			return "a feast that leaves %.0f of the %.0f the season asks for" % [left, l.want]
		if by < 0 and d == 160.0:
			return "with plenty, one is called"
		if by < 0:
			print("    none with %.0f days in store (%.0f, and the season asks for %.0f)" % [d, l.have, l.want])
			return ""
	return "with ten days in store there should be none (%.0f, and the season asks for %.0f)" % [l.have, l.want]


# --- a life's goal --------------------------------------------------------------------------------

func a_life_goal_goes_courting_with_a_present() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var f = r[2]
	for x in [e, f]:
		x.born = w.time - 30 * Clock.year_seconds(defs.config.calendar)
	Social.shift(w, f.id, e.id, -20.0)
	_content(e)
	e.needs["purpose"] = 15.0
	e.ai["aim"] = {"id": "partner", "since": w.time}
	e.tier = 2
	Longing.forget(w)
	var o := Longing.option(w, defs, e, true, func(_s): return false)
	print("    %s" % o)
	if o.is_empty() or String(o.get("src", "")) != "goal_company" or int(o.t) != f.id:
		return "not lonely, but living for a partner, they go to see whoever might be one"
	var had: int = Inventory.count(f.inventory, "dried_berries")
	var was := Social.opinion(w, f.id, e.id)
	Company.act_away(w, defs, e, o)
	for n in 10:
		if not _went(w).is_empty():
			break
		w.time += Clock.HOUR
		_content(e)
		Tiers.step(w, defs, e)
	if _went(w).is_empty():
		return "nobody got there"
	print("    %s; regard %.0f, was %.0f; %.1f h at what they live for" % [EventText.sentence(_went(w)[0], w, defs), Social.opinion(w, f.id, e.id), was, float(e.ai.get("longing", {}).get("p", 0)) / 100.0])
	if Inventory.count(f.inventory, "dried_berries") <= had:
		return "with a present"
	if int(e.ai.get("longing", {}).get("p", 0)) <= 0:
		return "the hours count for Purpose"
	return _ledger(w)


func a_friend_to_be_made_at_home() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var n = Chronicle._new_adult(w, defs, "Newcomer", w.time - 30 * Clock.year_seconds(defs.config.calendar), r[3])
	_content(n)
	_content(e)
	_feed(w, r[3], 90.0)
	e.needs["purpose"] = 15.0
	e.ai["aim"] = {"id": "friends", "since": w.time}
	e.ai["seen_day"] = Clock.day(w.time)   # (no walk to anybody elsewhere today)
	Longing.forget(w)
	var o := Longing.option(w, defs, e, true, func(_s): return false)
	if o.is_empty() or int(o.get("t", -1)) != n.id:
		return "whoever they live with could be the friend they want: %s" % o
	w.skipping = true
	var d = _day_of(w, e, Places.area(w, r[3]))
	Company._see_day(w, defs, d, o, 4.0)
	print("    regard %.1f after an hour with them" % Social.opinion(w, e.id, n.id))
	if Social.opinion(w, e.id, n.id) <= 0.0 or int(e.ai.longing.p) <= 0:
		return "an hour's talk, for them and for Purpose"
	return ""


# --- the rest -------------------------------------------------------------------------------------

## The player is somebody to call on too: Kindness's own call, made because the caller is lonely.
func a_lonely_friend_calls_on_the_player() -> String:
	var r := _apart()
	var w: World = r[0]
	var e = r[1]
	var pc = w.pc_entity()
	for m in Places.members(w, r[4]).duplicate():   # (the player lives in the next village)
		w.opinions[Vector2i(e.id, m.id)] = 0.0
	Social.end(w, Social.bonds_between(w, e.id, r[2].id, "friend")[0], "faded")
	Moving.move(w, defs, pc, r[4], "food")
	pc.pos = Places.free_beside(w, Rect2i(Places.area(w, r[4]).get_center(), Vector2i.ONE), Places.area(w, r[4]).get_center())
	Social.form(w, "friend", e.id, pc.id)
	w.opinions[Vector2i(e.id, pc.id)] = 45.0
	w.opinions[Vector2i(pc.id, e.id)] = 45.0
	e.tier = 2
	e.ai["bench"] = {"company": w.time + 24 * Clock.HOUR}
	var o := _option(_think(w, e), "see_friend")
	if o.is_empty() or int(o.t) != pc.id:
		return "the player is who they like: %s" % o
	Company.act_away(w, defs, e, o)
	print("    %s" % [e.ai.get("calling", {})])
	if not Kindness.calling(w, e) or e.ai.has("seeing"):
		return "on their way, as any friend who calls"
	Longing.forget(w)
	return "one caller at a time, and not again at once" if Kindness.may_call(w, e, pc) else ""


func the_player_is_never_moved() -> String:
	var r := _apart()
	var w: World = r[0]
	var pc = w.pc_entity()
	w.opinions[Vector2i(pc.id, r[2].id)] = 60.0
	pc.needs["belonging"] = 5.0
	pc.ai["bench"] = {"company": w.time + 24 * Clock.HOUR}
	if not Company.lonely_option(w, defs, pc, 0.25).is_empty() or Longing.moved(w, defs, pc):
		return "the player's character goes where the player says"
	w.skipping = true
	Company.first(w, defs, _day_of(w, pc, Places.home_area(w, pc)), 8.0)
	return "" if _went(w).is_empty() else "nor in skipped days"


func it_goes_on_the_same_after_a_reload() -> String:
	var w := World.new()   # (the map in the data: a made world's paths are laid otherwise after a reload)
	w.found(defs, 7, UTC, true, {"founds": true})
	w._defs = defs
	Sim.run(w, defs, 8 * Clock.HOUR)
	var folk: Array = w.living_people().filter(func(e): return e.id != w.pc and e.kind == "person")
	var out := 0
	for e in folk:
		e.needs["belonging"] = 20.0
		e.ai["bench"] = {"company": w.time + 10 * Clock.HOUR}
		for o in folk:
			if o != e:
				w.opinions[Vector2i(e.id, o.id)] = 40.0
				if out < 3 and not e.ai.has("seeing") and Places.home_id(w, o) != Places.home_id(w, e) and Places.home_id(w, o) != "" and Places.home_id(w, e) != "":
					e.ai["seeing"] = {"t": o.id, "src": "call", "until": w.time + Clock.DAY}
					out += 1
	for pid in w.place_ids:
		if not Places.members(w, String(pid)).is_empty() and Raids.store_in(w, Places.area(w, String(pid))) != null:
			_feed(w, String(pid), 60.0)
	Longing.forget(w)
	var w2: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
	w2._defs = defs
	for h in 10:
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(w2, defs, Clock.HOUR)
		var diff := _diff(JSON.parse_string(_saved(w)), JSON.parse_string(_saved(w2)), "")
		if diff != "":
			return "a saved world went on differently after %d hours: %s" % [h + 1, diff]
	print("    %d on their way when it was saved; %d calls made" % [out, _went(w).size()])
	return "" if out > 0 and not _went(w).is_empty() else "nobody was on their way"
