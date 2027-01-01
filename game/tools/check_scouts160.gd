extends SceneTree
## 1.6 (band_scouting): a band looks before it robs, and its camp can be looked at (sim/systems/scouts.gd). Check names
## (`check_scouts160.gd::<name>`) are the asks ledger's proof:
##  - a_hungry_band_looks_first: a band near out of food sends one of its people to the player's village by day, who
##    walks there, looks its stores over, and goes home; one with plenty sends nobody, nor does one with no reason;
##  - seen_they_make_off: seen at it by somebody awake, they are asked their business and make off; who asked knows
##    there is a band and where it camps, and the village keeps a watch;
##  - greed_waits_for_its_scout: a band with food, set on robbing the player's village, holds off for its scout, never
##    past WAIT_DAYS; the starving don't wait, nor does a band robbing a village the player is nowhere near;
##  - a_tower_sees_them: with a watchtower at home there is word of a stranger coming, and from where;
##  - the_camp_judged: from near their camp their food can be judged, in days, and it is remembered; from afar, nothing;
##  - watched_too_closely: close by those awake, and saying nothing, the player is warned off, then set on; not at a
##    distance, nor on good terms.
##   godot --headless --path game --script res://tools/check_scouts160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Args := preload("res://tools/args.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Unease := preload("res://sim/systems/unease.gd")
const Scouts := preload("res://sim/systems/scouts.gd")
const NewsText := preload("res://view/news_text.gd")
const EventText := preload("res://view/event_text.gd")

const UTC := "2026-12-31T00:00:00Z"
const NAMES := ["a_hungry_band_looks_first", "seen_they_make_off", "greed_waits_for_its_scout", "a_tower_sees_them", "the_camp_judged", "watched_too_closely"]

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
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The player at home at eight in the morning, its store full, and a band of four camped off it with `days` of food.
func _there(days: float) -> Array:
	var w := World.new()
	w.found(defs, 5, UTC)
	w._defs = defs
	w.time += 8 * Clock.HOUR - w.time % Clock.DAY + Clock.DAY
	var home := Places.home_id(w, w.pc_entity())
	var st = Places.fullest_store(w, defs, Places.area(w, home))
	_give(w, st.storage, "cheese", 60)
	var party := []
	for i in 4:
		var e = Duel.person(w, defs, "Raider%d" % i, Places.area(w, home).get_center(), [], "aggressive", "melee", {"strength": 13 if i == 0 else 11})
		e.ai["wandering"] = {"since": w.time, "from": home}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return []
	var g = Groups.group_of(w, party[0])
	var folk := Groups.members(w, g)
	for e in folk:
		e.pos = Vector2i(g.pos)
	var guard := 0
	while Scouts.food_days(w, defs, g) < days and guard < 200:
		_give(w, folk[guard % folk.size()].inventory, "cheese", 1)
		guard += 1
	return [w, g, home, folk]


func _give(w, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _scout(folk: Array):
	for e in folk:
		if e.ai.has("scout"):
			return e
	return null


## Their hours on the road, by the settlement tier's step.
func _walk_on(w, x, n: int, until: String) -> bool:
	for i in n:
		if not x.ai.has("scout"):
			return until == ""
		if String(x.ai.scout.stage) == until:
			return true
		w.time += Clock.HOUR
		Scouts.hour_away(w, defs, x)
	return until == "" and not x.ai.has("scout")


func a_hungry_band_looks_first() -> String:
	var t := _there(6.0)
	if t.is_empty():
		return "no camp to be had"
	Scouts.hour(t[0], defs)
	if _scout(t[3]) != null:
		return "a band with %.1f days of food sent somebody" % Scouts.food_days(t[0], defs, t[1])
	t = _there(1.0)
	var w = t[0]
	Scouts.hour(w, defs)
	var x = _scout(t[3])
	if x == null:
		return "a band with %.1f days of food sent nobody" % Scouts.food_days(w, defs, t[1])
	if x == Groups.leader(w, t[1]):
		return "the leader went, with others to send"
	if String(x.ai.scout.p) != t[2]:
		return "to %s" % x.ai.scout.p
	var from: Vector2i = x.pos
	var r = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
	if String(r.entities[x.id].ai.get("scout", {}).get("stage", "")) != "going":
		return "forgotten by a save"
	if not _walk_on(w, x, 12, "looking"):
		return "never got there from %s: %s at %s" % [from, x.ai.get("scout"), x.pos]
	print("  there by %d o'clock" % Clock.hour(w.time))
	if not _walk_on(w, x, 5, "home"):
		return "never turned for home"
	if not _walk_on(w, x, 24, ""):
		return "never got home"
	if Scouts._off(x.pos, t[1].pos) > 3:
		return "home is %s, not %s" % [t[1].pos, x.pos]
	Scouts.hour(w, defs)
	return "sent another the same day" if _scout(t[3]) != null else ""


func seen_they_make_off() -> String:
	var t := _there(1.0)
	var w = t[0]
	Scouts.hour(w, defs)
	var x = _scout(t[3])
	if x == null:
		return "nobody sent"
	x.tier = 1
	x.pos = Vector2i(int(x.ai.scout.x) + 1, int(x.ai.scout.y) + 1)
	w.time += Clock.HOUR
	Unease.hour(w, defs)
	if w.events.any(func(e): return String(e.kind) == "asked_business"):
		return "asked their business only for walking in"
	Scouts._arrived(w, x)
	var folk: Array = Places.members(w, t[2]).filter(func(m): return m.kind == "person" and m.id != w.pc)
	for o in folk:
		o.pos = x.pos + Vector2i(2, 0)
		o.tier = 1
		o.action = null
	w.time += Clock.HOUR
	Unease.hour(w, defs)
	var asked: Array = w.events.filter(func(e): return String(e.kind) == "asked_business")
	if asked.size() != 1:
		return "asked %d times" % asked.size()
	print("  " + EventText.told(asked[0], w, defs))
	if String(x.ai.get("scout", {}).get("stage", "")) != "home":
		return "stayed at it: %s" % [x.ai.get("scout")]
	if not Trouble.keeps_watch(w, t[2]):
		return "no watch kept"
	var by = w.entities[int(asked[0].who[0])]
	var known: Array = by.ai.get("news", []).filter(func(it): return String(it.k) == "band" and int(it.get("a", -1)) == t[1].id)
	if known.is_empty():
		return "whoever asked learned nothing of a band"
	print("  " + NewsText.words(w, defs, known[0], w.pc_entity()))
	return ""


func greed_waits_for_its_scout() -> String:
	var t := _there(6.0)
	var w = t[0]
	var g = t[1]
	g.ai["grudge_place"] = t[2]
	if not Scouts.waits(w, defs, g, t[2]):
		return "with food and a reason, they didn't wait"
	Scouts.hour(w, defs)
	var x = _scout(t[3])
	if x == null:
		return "and sent nobody"
	if not Scouts.waits(w, defs, g, t[2]):
		return "didn't wait for them to come home"
	x.ai.erase("scout")
	if Scouts.waits(w, defs, g, t[2]):
		return "still waiting with the look had"
	g.ai.erase("scouted")
	if not Scouts.waits(w, defs, g, t[2]):
		return "waits at first"
	w.time += Scouts.WAIT_DAYS * Clock.DAY
	if Scouts.waits(w, defs, g, t[2]):
		return "waiting past %d days" % Scouts.WAIT_DAYS
	for p in w.map.places:
		if String(p.id) != t[2] and w.place_ids.has(String(p.id)) and Scouts.waits(w, defs, g, String(p.id)):
			return "waits over %s, where the player isn't" % p.id
	var hungry := _there(0.0)
	hungry[1].ai["grudge_place"] = hungry[2]
	return "the starving wait" if Scouts.waits(hungry[0], defs, hungry[1], hungry[2]) else ""


func a_tower_sees_them() -> String:
	var t := _there(1.0)
	var w = t[0]
	Scouts.hour(w, defs)
	var x = _scout(t[3])
	if x == null:
		return "nobody sent"
	var area := Places.area(w, t[2])
	x.pos = area.position - Vector2i(10, 2)
	var sighted := func() -> Array: return Places.members(w, t[2]).filter(func(m): return m.ai.get("news", []).any(func(it): return String(it.k) == "sighted"))
	Scouts.hour(w, defs)
	if not sighted.call().is_empty():
		return "word with no tower"
	var tower: Dictionary = {}
	for s in w.structures:
		if area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) and not s.has("storage") and String(s.type) != "":
			tower = s
			break
	if tower.is_empty():
		return "nothing to make a tower of"
	tower["type"] = "watchtower"
	w._stores_n = -1   # (Places' kept lists, read again)
	Scouts.hour(w, defs)
	var known: Array = sighted.call()
	if known.is_empty():
		return "no word from the tower"
	var it: Dictionary = known[0].ai.news.filter(func(n): return String(n.k) == "sighted")[0]
	var said: String = NewsText.words(w, defs, it, w.pc_entity())
	print("  " + said)
	return "" if said.contains("stranger") else said


func the_camp_judged() -> String:
	var t := _there(1.0)
	var w = t[0]
	var g = t[1]
	var pc = w.pc_entity()
	pc.pos = Vector2i(g.pos) + Vector2i(Scouts.LOOK + 6, 0)
	Scouts.hour(w, defs)
	if Scouts.judged(w, defs, g) >= 0.0 or Scouts.about_when(Scouts.judged(w, defs, g)) != "":
		return "judged from afar"
	pc.pos = Vector2i(g.pos) + Vector2i(Scouts.LOOK - 2, 0)
	Scouts.hour(w, defs)
	var d := Scouts.judged(w, defs, g)
	if absf(d - Scouts.food_days(w, defs, g)) > 0.01:
		return "judged %.1f days" % d
	print("  " + Scouts.about_when(d))
	pc.pos = Vector2i(g.pos) + Vector2i(Scouts.LOOK + 6, 0)
	w.time += Clock.DAY / 2
	var later := Scouts.judged(w, defs, g)
	if absf(later - (d - 0.5)) > 0.11:
		return "half a day on it reads %.2f, not %.2f" % [later, d - 0.5]
	w.time += Scouts.SPIED_DAYS * Clock.DAY
	return "" if Scouts.judged(w, defs, g) < 0.0 else "remembered for ever"


func watched_too_closely() -> String:
	for how in ["near", "far", "friend", "at home", "demanding"]:
		var t := _there(6.0)
		var w = t[0]
		var g = t[1]
		var pc = w.pc_entity()
		pc.pos = Vector2i(g.pos) + Vector2i(4 if how != "far" else Scouts.SEE + 5, 0)
		pc.tier = 1
		if how == "at home":   # (their camp up against the village, the player on its ground)
			var gr: Vector2i = Places.area(w, t[2]).get_center()
			g.pos = gr + Vector2i(3, 0)
			pc.pos = gr
		elif how == "demanding":
			g.ai["story"] = 1
		for e in t[3]:
			e.tier = 1
			e.pos = Vector2i(g.pos)
			e.action = null
			w.opinions[Vector2i(e.id, pc.id)] = 40.0 if how == "friend" else 0.0
		var said := []
		for i in 2:
			w.time += Clock.HOUR
			Scouts.hour(w, defs)
			said.append(w.events.filter(func(e): return String(e.kind) in ["camp_warned", "camp_set_on"]).map(func(e): return String(e.kind)))
		var want := [["camp_warned"], ["camp_warned", "camp_set_on"]] if how == "near" else [[], []]
		if said != want:
			return "%s: %s" % [how, said]
		if (not pc.combat.is_empty()) != (how == "near"):
			return "%s: in a fight %s" % [how, not pc.combat.is_empty()]
	return ""
