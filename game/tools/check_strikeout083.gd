extends SceneTree
## 0.83 Strike Out (sim/systems/strikeout.gd): the player founds a village of their own where they
## sleep, far from any other. What a bare camp, a founder's lot and an Exodus village on its founding
## day draw (Culture's draw, through the one shared code), and that the threshold lies between; no
## asking below it, the asking once a day at it, "not yet" holding it seven days; founding (the map
## place, its head, the home bonds, its area, whoever is bedded there joining, the old village
## choosing a new head, the partner left where they are but able to follow); a trader calling there;
## pacts to and from it; Culture's border for it; a save and load that keeps it exactly; the
## refusals (inside a village's ground or border, too near one, too little draw, a bad name, not the
## player); no draws on world.rng in the asking or the suggesting.
## tests/test_strikeout083.py runs it.
##   godot --headless --path game --script res://tools/check_strikeout083.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Strikeout := preload("res://sim/systems/strikeout.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Places := preload("res://sim/systems/places.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Social := preload("res://sim/systems/social.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Far := preload("res://sim/systems/far.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const History := preload("res://sim/systems/history.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const NewsText := preload("res://view/news_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-10T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var names := ["what_they_draw", "asked_once_a_day_and_not_yet", "founding_makes_the_place", "a_village_like_any_other",
			"a_trader_calls", "pacts_to_and_from_it", "it_saves_and_loads", "refusals", "no_draws"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "a script error (see above)"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers to answer while we watch)
	Sim.run(w, defs, 60)
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


## Room for the lot: a block of open, dry, walkable ground with nothing on it.
func _room(w: World, p: Vector2i, size: Vector2i) -> bool:
	for dy in size.y:
		for dx in size.x:
			var q := p + Vector2i(dx, dy)
			if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null:
				return false
			if w.map.has_tag(q, "water"):
				return false
	return true


## The open ground nearest home, past every village's ground and border, with a walk to it: the
## top-left of a 10 x 8 block for the lot.
func _site(w: World) -> Vector2i:
	var pc = w.pc_entity()
	var home := Places.area(w, Places.home_id(w, pc)).get_center()
	var cands := []
	for y in range(4, int(w.map.height) - 12, 3):
		for x in range(4, int(w.map.width) - 14, 3):
			var p := Vector2i(x, y)
			if Strikeout.place_refusal(w, defs, pc, p + Vector2i(2, 2), Rect2i(p, Vector2i(10, 8)).grow(16)) != "":   # (0.85: no gap any more, so clear of home's ground as it grows over what the player builds there)
				continue
			cands.append([(Vector2(p) - Vector2(home)).length(), p])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var start: Vector2i = pc.pos
	var tries := 0
	for c in cands:
		var p: Vector2i = c[1]
		if not _room(w, p, Vector2i(10, 8)):
			continue
		tries += 1
		if tries > 30:
			break
		if not Pathing.find(w.map, start, p + Vector2i(1, 4)).is_empty():
			return p
	return Vector2i(-1, -1)


## The player there: the pack set down, standing at `at`.
func _go(w: World, at: Vector2i) -> void:
	var pc = w.pc_entity()
	pc.action = null
	pc.pos = at
	preload("res://sim/systems/tiers.gd").update(w, defs)


## A bare camp at `p`: a lean-to and a fire, the player sleeping in the lean-to. The spot.
func _bare_camp(w: World, p: Vector2i) -> Vector2i:
	w.add_structure(defs, "lean_to", p, 8.0)
	w.add_structure(defs, "campfire", p + Vector2i(3, 0), 8.0)
	_go(w, p)
	return p


## A founder's lot at `p`: a hut they sleep in (a store, with ten days' food), a fire, a field. The spot.
func _lot(w: World, p: Vector2i, days := 10.0) -> Vector2i:
	var hut := w.add_structure(defs, "hut", p, 8.0)
	w.add_structure(defs, "campfire", p + Vector2i(4, 1), 8.0)
	w.add_structure(defs, "field", p + Vector2i(0, 4))
	var per := Raids.per_day_food(defs)
	var nut := float(defs.get_def("items", "dried_meat").properties.nutrition)
	var q := ceili(days * per / nut)
	Inventory.add(hut.storage, "dried_meat", q)
	w.ledger_change("dried_meat", q)
	_go(w, p + Vector2i(1, 1))
	return p + Vector2i(1, 1)


func _sleep(w: World) -> void:
	var pc = w.pc_entity()
	pc.needs["rest"] = 30.0
	Commands.apply(w, defs, {"type": "sleep"})


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind)


func _lived_other(w: World, not_these: Array) -> String:
	for pl in w.map.places:
		var pid := String(pl.id)
		if pid in not_these:
			continue
		if not Culture.people(w, pid).is_empty() and Pacts.head_of(w, defs, pid) != null:
			return pid
	return ""


## A fresh world with the lot built at a site and the night slept there.
func _ready_to_found(p_seed := 7) -> Array:
	var w := _world(p_seed)
	var site := _site(w)
	if site.x < 0:
		return [w, site, Vector2i(-1, -1)]
	var at := _lot(w, site)
	_sleep(w)
	return [w, site, at]


# --- scenarios ----------------------------------------------------------------------------------

## 0.83.3: a camp of `kinds` at `p` (top-left of the 10 x 8 block), `days` of food a head in its store
## (the hut's, else a storehouse's), the player sleeping under its roof. The spot.
func _camp(w: World, p: Vector2i, kinds: Array, days := 0.0) -> Vector2i:
	var at := p
	var store = null
	for k in kinds:
		match String(k):
			"tent":
				w.add_structure(defs, "tent", p)
			"lean_to":
				w.add_structure(defs, "lean_to", p, 8.0)
			"hut":
				store = w.add_structure(defs, "hut", p, 8.0)
				at = p + Vector2i(1, 1)
			"campfire":
				w.add_structure(defs, "campfire", p + Vector2i(4, 1), 8.0)
			"storehouse":
				store = w.add_structure(defs, "storehouse", p + Vector2i(6, 0))
			"field":
				w.add_structure(defs, "field", p + Vector2i(0, 4))
			"drying_rack":
				w.add_structure(defs, "drying_rack", p + Vector2i(3, 4), 8.0)
	if store != null and days > 0.0:
		var q := maxi(1, ceili(days * Raids.per_day_food(defs) / float(defs.get_def("items", "dried_meat").properties.nutrition)))
		Inventory.add(store.storage, "dried_meat", q)
		w.ledger_change("dried_meat", q)
	_go(w, at)
	return at


## [label, kinds, days, whether it should found]: from a tent to a founder's lot (CLAUDE.md "0.83.3").
const CAMPS := [
	["a tent", ["tent"], 0.0, false],
	["a tent and a fire", ["tent", "campfire"], 0.0, false],
	["a bare camp (lean-to, fire)", ["lean_to", "campfire"], 0.0, false],
	["a hut and a fire, a scrap of food", ["hut", "campfire"], 0.1, false],
	["a hut and a fire, 4 days' food", ["hut", "campfire"], 4.0, false],
	["a lean-to, a fire, a storehouse with 4 days' food", ["lean_to", "campfire", "storehouse"], 4.0, false],
	["+ a drying rack", ["lean_to", "campfire", "storehouse", "drying_rack"], 4.0, true],
	["+ a field", ["lean_to", "campfire", "storehouse", "field"], 4.0, true],
	["a hut, a fire, a field, 4 days' food", ["hut", "campfire", "field"], 4.0, true],
	["a hut, a fire, a drying rack, 4 days' food", ["hut", "campfire", "drying_rack"], 4.0, true],
	["a founder's lot (hut, ten days' food, fire, field)", ["hut", "campfire", "field"], 10.0, true],
]


func what_they_draw() -> String:
	var w0 := _world()
	var site := _site(w0)
	if site.x < 0:
		return "no site for a lot in the fresh world"
	var out := []
	for c in CAMPS:
		var w := _world()
		var at := _camp(w, site, c[1], float(c[2]))
		var r: Dictionary = Strikeout.reckon(w, defs, w.pc_entity(), at)
		var why: String = Strikeout.refusal(w, defs, w.pc_entity(), r)
		print("  %s: %s = %d%s" % [c[0], r.parts.map(func(x): return snappedf(float(x), 0.1)), int(r.draw), "" if why == "" else " (" + why + ")"])
		if (why == "") != bool(c[3]):
			out.append("%s %s: %s" % [c[0], "founds" if why == "" else "doesn't found", why])
	# 0.83.3: a full pack is no village (the playtest: a fire, a tent and a hundred coin)
	var wr := _world()
	var atr := _camp(wr, site, ["tent", "campfire"])
	var pc = wr.pc_entity()
	var r0: Dictionary = Strikeout.reckon(wr, defs, pc, atr)
	Inventory.add(pc.inventory, "coin", 105)
	wr.ledger_change("coin", 105)
	var r1: Dictionary = Strikeout.reckon(wr, defs, pc, atr)
	if int(r1.draw) != int(r0.draw) or r1.parts != r0.parts:
		out.append("a pack of coin draws: %d against %d" % [int(r1.draw), int(r0.draw)])
	# an Exodus village on its founding day: one founder, and two (as measured in 0.83)
	var ex := []
	for n in [1, 2]:
		var w4 := _world()
		var from := ""
		for pl in w4.map.places:
			if Culture.people(w4, String(pl.id)).size() >= n + 1 and String(pl.id) != Places.home_id(w4, w4.pc_entity()):
				from = String(pl.id)
				break
		if from == "":
			return "no village to lead %d out of" % n
		var place: Dictionary = {}
		for pl in w4.map.places:
			if String(pl.id) == from:
				place = pl
		var folk: Array = Culture.people(w4, from).slice(0, n)
		var s4: Dictionary = Exodus.find_site(w4, defs, place)
		if s4.is_empty():
			return "no site for an Exodus founding from %s" % from
		var data: Dictionary = Exodus.go(w4, defs, place, {"people": folk, "leader": folk[0], "children": []}, {"kind": "found", "site": s4}, "crowded")
		var pid := String(data.get("to", ""))
		var f: Array = Culture.parts(w4, defs, pid, Culture.people(w4, pid))
		ex.append([n, Culture.total(f), f.map(func(x): return snappedf(float(x), 0.1))])
	print("  Exodus on its founding day [founders, draw, parts]: %s; FOUND_DRAW %d" % [ex, Strikeout.FOUND_DRAW])
	var t0 := Time.get_ticks_usec()
	for i in 20:
		Strikeout.refusal(w0, defs, w0.pc_entity())
	print("  %.2f ms a reckoning" % ((Time.get_ticks_usec() - t0) / 20000.0))
	if not out.is_empty():
		return "; ".join(out)
	# one shared rule: the spot's parts are Culture's score of the same figures
	if Culture.score(1, 0, 0.0, 0.0, 0) != [Culture.PER_HEAD, 0.0, 0.0, 0.0, 0.0]:
		return "Culture.score of a lone sleeper"
	return _problems(wr)


func asked_once_a_day_and_not_yet() -> String:
	var w := _world()
	var site := _site(w)
	var pc = w.pc_entity()
	_bare_camp(w, site)
	_sleep(w)
	var st: Dictionary = Strikeout.state(pc)
	if not st.has("x") or Vector2i(int(st.x), int(st.y)) != site:
		return "the night's spot is noted as they wake: %s, slept at %s" % [st, site]
	if Strikeout.asking(pc):
		return "asked below the threshold (draw %d)" % int(Strikeout.reckon(w, defs, pc).draw)
	# the lot beside it: enough
	var hut := w.add_structure(defs, "hut", site + Vector2i(5, 0), 8.0)
	w.add_structure(defs, "field", site + Vector2i(0, 4))
	Inventory.add(hut.storage, "dried_meat", 40)
	w.ledger_change("dried_meat", 40)
	_go(w, site + Vector2i(6, 1))
	var t0 := w.time
	_sleep(w)
	if w.time - t0 < 4 * Clock.HOUR:
		return "the night was slept (%d s)" % (w.time - t0)
	if not Strikeout.asking(pc):
		return "asked at the threshold (draw %d): %s" % [int(Strikeout.reckon(w, defs, pc).draw), Strikeout.refusal(w, defs, pc)]
	var today := Clock.day(w.time)
	if int(Strikeout.state(pc).a) != today:
		return "asked today"
	# once a day: a second waking the same day asks nothing again
	Strikeout.not_yet(w, pc)
	Strikeout.state(pc).erase("r")
	Strikeout.woke(w, defs, pc)
	if Strikeout.asking(pc):
		return "asked twice in a day"
	# not yet: a week
	Strikeout.state(pc)["up"] = 1
	var why := Commands.apply(w, defs, {"type": "found_village", "not_yet": true})
	if why != "" or Strikeout.asking(pc) or int(Strikeout.state(pc).get("r", 0)) != today + Strikeout.ASK_REST_DAYS:
		return "not yet: %s %s" % [why, Strikeout.state(pc)]
	for d in range(1, Strikeout.ASK_REST_DAYS + 1):
		w.time += Clock.DAY
		Strikeout.woke(w, defs, pc)
		if Strikeout.asking(pc) != (d >= Strikeout.ASK_REST_DAYS):
			return "day %d after not yet: asking %s" % [d, Strikeout.asking(pc)]
	return _problems(w)


func founding_makes_the_place() -> String:
	var w := _world()
	var site := _site(w)
	var pc = w.pc_entity()
	var old := Places.home_id(w, pc)
	var ope = Trouble.place_entity(w, old)
	ope.ai["head"] = pc.id   # the player heads the village they leave
	var folk_old: Array = Culture.people(w, old).filter(func(e): return e.id != pc.id)
	if folk_old.size() < 2:
		return "the old village has %d others" % folk_old.size()
	var partner = folk_old[0]
	Social.form(w, "partner", pc.id, partner.id)
	w.opinions[Vector2i(partner.id, pc.id)] = 90.0
	var at := _lot(w, site)
	# someone else bedded in the hut joins
	var joiner = Chronicle._new_adult(w, defs, "Wend Joiner", w.time - 30 * Clock.year_seconds(defs.config.calendar), old)
	joiner.bed = site + Vector2i(2, 2)
	joiner.pos = site + Vector2i(2, 2)
	w._home_cache = {}
	_sleep(w)
	if not Strikeout.asking(pc):
		return "asked before founding: %s" % Strikeout.refusal(w, defs, pc)
	var r: Dictionary = Strikeout.reckon(w, defs, pc)
	var name := "Wrenhollow"
	var why := Commands.apply(w, defs, {"type": "found_village", "name": "  wrenhollow "})
	if why != "":
		return "founding refused: %s" % why
	var pid := Places.home_id(w, pc)
	var mp: Dictionary = {}
	for pl in w.map.places:
		if String(pl.id) == pid:
			mp = pl
	var pe = Trouble.place_entity(w, pid)
	if mp.is_empty() or not bool(mp.get("founded", false)) or pe == null:
		return "a founded map place: %s" % [mp]
	if String(pe.name) != name or Villages.name_of(w, pid) != name or Places.label(w, pid) != name:
		return "named as typed, tidied: %s" % pe.name
	if not pid.begins_with("v%d_%d" % [r.rect.position.x, r.rect.position.y]):
		return "the id from its corner: %s / %s" % [pid, r.rect]
	if String(pe.ai.get(Exodus.FROM, "")) != old or not pe.ai.has(Exodus.AREA) or int(pe.ai.get("founded_on", -1)) != w.time:
		return "founded_from, founded_area, founded_on: %s" % [pe.ai]
	if Trouble.decider(w, defs, pid) != pc or int(pe.ai.get("head", -1)) != pc.id:
		return "the player heads it"
	if Social.bonds_of(w, pc.id, "home").size() != 1:
		return "one home bond: %d" % Social.bonds_of(w, pc.id, "home").size()
	var area := Places.area(w, pid)
	if pc.bed == null or not area.has_point(pc.bed) or pc.bed != at:
		return "the player's bed is the hut they slept in: %s (slept at %s)" % [pc.bed, at]
	if Places.home_id(w, joiner) != pid or joiner.bed == null or not area.has_point(joiner.bed):
		return "the one bedded in the hut joined: %s" % Places.home_id(w, joiner)
	var types := Places.in_area(w, area).map(func(s): return String(s.type))
	for t in ["hut", "campfire", "field"]:
		if not t in types:
			return "the %s is the village's: %s" % [t, types]
	if Places.stores(w, defs, area).is_empty() or float(Places.food_days(w, defs, pid, Raids.per_day_food(defs)).days) <= 0.0:
		return "its store and food are the village's"
	# the old village: a new head, the partner stays (and may follow)
	var oh = Trouble.decider(w, defs, old)
	if oh == null or oh == pc or int(ope.ai.get("head", -1)) == pc.id:
		return "the old village chose a new head"
	if Places.home_id(w, partner) != old:
		return "the partner isn't moved"
	var mi: String = Requests.move_in_refusal(w, defs, pc, partner)
	if mi != "":
		return "the partner can be asked to move in: %s" % mi
	if Moving.pull(w, partner, pid) <= 0.0:
		return "Moving pulls the partner toward the new village"
	# words, history, news
	var ev: Array = _events(w, "founded_village")
	if ev.size() != 1 or not w.homestead_history.any(func(h): return String(h.kind) == "founded_village"):
		return "event founded_village, kept in the history"
	print("  " + EventText.sentence(ev[0], w, defs))
	if not History.keeps(w, ev[0]) or not "founded_village" in World.KEEP_KINDS:
		return "history and the event log keep it"
	Sim.run(w, defs, Clock.HOUR)   # (the hour's news)
	var told := false
	for e in Culture.people(w, old):
		for it in e.ai.get("news", []):
			if String(it.k) == "founded" and String(it.p) == pid:
				told = true
				print("  news at %s: %s" % [old, NewsText.words(w, defs, it, e)])
	if not told:
		return "the old village hears of it"
	if Strikeout.asking(pc) or Strikeout.refusal(w, defs, pc).find("ground already") < 0:
		return "no more asking once it's founded: %s" % Strikeout.refusal(w, defs, pc)
	return _problems(w)


func a_village_like_any_other() -> String:
	var got := _ready_to_found()
	var w: World = got[0]
	var pc = w.pc_entity()
	if Commands.apply(w, defs, {"type": "found_village", "name": "Hollin Ford"}) != "":
		return "founding refused"
	var pid := Places.home_id(w, pc)
	if Villages.line_home(w) != pid:
		return "the line's home is the new village"
	var d0 := Culture.draw(w, pid)
	for i in 4:
		Culture.day(w, defs)
	print("  draw on founding %d, after 4 days %d, reach %d, border %s, area %s" % [d0, Culture.draw(w, pid), Culture.reach(w, pid), Culture.border(w, pid), Places.area(w, pid)])
	if Culture.reach(w, pid) <= 0 or not Culture.border(w, pid).encloses(Places.area(w, pid).grow(1)):
		return "Culture draws a border for it"
	if not Culture.inside(w, Places.area(w, pid).get_center()):
		return "its border counts as a border"
	var place: Dictionary = {}
	for pl in w.map.places:
		if String(pl.id) == pid:
			place = pl
	var pr: Dictionary = Exodus.pressure(w, defs, place, Culture.people(w, pid))
	if pr == null:
		return "Exodus weighs it"
	var ph: Dictionary = preload("res://sim/systems/prosperity.gd").of(w, defs, pid)
	if int(ph.people) != 1:
		return "Prosperity counts its people"
	if preload("res://view/chores.gd").rows(w, defs, pid).is_empty():
		return "its chore board has rows"
	if preload("res://sim/systems/graves.gd").default_spot(w, defs, pid, Places.area(w, pid).get_center()).x < 0:
		return "it has somewhere to bury its dead"
	if Places.label(w, w.map.place_at(Places.area(w, pid).get_center()).get("id", "")) != "Hollin Ford":
		return "the map names it where it stands"
	# a day lived: never tier 3 (the player's home), the storyteller's day for it
	Sim.run(w, defs, Clock.DAY)
	for e in Places.members(w, pid):
		if e.tier == 3:
			return "the player's home never goes to tier 3"
	if not Trouble.place_entity(w, pid).ai.has("cw"):
		return "Culture keeps its state"
	return _problems(w)


func a_trader_calls() -> String:
	var got := _ready_to_found()
	var w: World = got[0]
	var pc = w.pc_entity()
	if Commands.apply(w, defs, {"type": "found_village", "name": "Hollin Ford"}) != "":
		return "founding refused"
	var pid := Places.home_id(w, pc)
	var fp = null
	for p in w.far.get("places", []):
		if int(p.get("people", 0)) > 0:
			fp = p
			break
	if fp == null:
		return "no far place"
	if not pid in Far._stops(w, defs, Far.gate_pos(w, defs, String(fp.gate))):
		return "the trader's round takes in the player's village"
	w.far.trader = {}
	w.far.due = {"from": int(fp.id), "at": w.time}
	var t0 := w.time
	var came := -1
	while w.time - t0 < 14 * Clock.DAY and came < 0:
		Sim.run(w, defs, Clock.HOUR)
		for ev in w.events.slice(-60):
			if String(ev.kind) == "trader_at" and String(ev.data.get("place", "")) == pid and int(ev.t) >= t0:
				came = int(ev.t)
	if came < 0:
		return "no trader called at %s in 14 days (trader %s)" % [pid, w.far.trader]
	print("  a trader called at %s %.1f days after setting out" % [Places.label(w, pid), float(came - t0) / Clock.DAY])
	return _problems(w)


func pacts_to_and_from_it() -> String:
	var got := _ready_to_found()
	var w: World = got[0]
	var pc = w.pc_entity()
	if Commands.apply(w, defs, {"type": "found_village", "name": "Hollin Ford"}) != "":
		return "founding refused"
	var pid := Places.home_id(w, pc)
	if not Pacts.player_heads(w, defs, pid):
		return "the player heads it for its pacts"
	var b := _lived_other(w, [pid])
	var why := Commands.apply(w, defs, {"type": "pact", "do": "ally", "to": b})
	var ans: Array = _events(w, "pact_answered").filter(func(ev): return String(ev.data.get("from", "")) == pid and String(ev.data.get("to", "")) == b)
	if why != "" or ans.is_empty():
		return "the player's offer from %s to %s: %s" % [pid, b, why]
	print("  %s's head on an alliance with %s: %s (%s)" % [Places.label(w, b), Places.label(w, pid), "yes" if int(ans[0].data.yes) == 1 else "no", ans[0].data.why])
	var c := _lived_other(w, [pid, b])
	var ch = Pacts.head_of(w, defs, c)
	why = Pacts.ask(w, defs, ch, "ally", pid, 0)
	if why != "" or not pc.ai.has("petition") or String(pc.ai.petition.get("kind", "")) != "pact":
		return "%s's head asks the player's village: %s %s" % [c, why, pc.ai.get("petition", {})]
	why = Commands.apply(w, defs, {"type": "petition", "choice": "accept"})
	if why != "" or Pacts.between(w, c, pid).is_empty():
		return "the alliance made from the petition: %s" % why
	return _problems(w)


func it_saves_and_loads() -> String:
	var got := _ready_to_found()
	var w: World = got[0]
	var pc = w.pc_entity()
	if Commands.apply(w, defs, {"type": "found_village", "name": "Hollin Ford"}) != "":
		return "founding refused"
	Culture.day(w, defs)
	var pid := Places.home_id(w, pc)
	var d1: Dictionary = Codec.to_dict(w, defs, "check")
	var a := JSON.stringify(d1)
	var w2: World = Codec.from_dict(JSON.parse_string(a), defs).world
	w2._defs = defs
	var d2: Dictionary = Codec.to_dict(w2, defs, "check")
	d1.erase("saved_at_utc")   # (the clock on the wall, not the world)
	d2.erase("saved_at_utc")
	a = JSON.stringify(d1)
	var b := JSON.stringify(d2)
	if a != b:
		var i := 0
		while i < mini(a.length(), b.length()) and a[i] == b[i]:
			i += 1
		return "a round trip changes the save at %d: ...%s... / ...%s..." % [i, a.substr(maxi(0, i - 80), 160), b.substr(maxi(0, i - 80), 160)]
	if Places.home_id(w2, w2.pc_entity()) != pid or Places.area(w2, pid) != Places.area(w, pid) or Places.label(w2, pid) != "Hollin Ford":
		return "the village is back on the map as it was"
	var mp := w2.map.places.filter(func(p): return String(p.id) == pid)
	if mp.size() != 1 or not bool(mp[0].get("founded", false)):
		return "one map place, founded"
	Sim.run(w, defs, 6 * Clock.HOUR)
	Sim.run(w2, defs, 6 * Clock.HOUR)
	if Culture.draw(w, pid) != Culture.draw(w2, pid) or Trouble.decider(w2, defs, pid) != w2.pc_entity():
		return "the reloaded world runs on as the saved one"
	return _problems(w2)


func refusals() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var area := Places.area(w, home)
	# at home: inside a village's ground
	_go(w, area.get_center())
	Strikeout.woke(w, defs, pc)
	var why := Strikeout.refusal(w, defs, pc)
	if why.find("ground already") < 0 or Strikeout.asking(pc):
		return "at home: %s" % why
	# inside a border, outside the ground
	var st: Dictionary = Trouble.place_entity(w, home).ai.get(Culture.KEY, {})
	Trouble.place_entity(w, home).ai[Culture.KEY] = st
	st["r"] = 30
	Culture.touch()
	var near := Vector2i(area.end.x + 15, area.get_center().y)
	why = Strikeout.place_refusal(w, defs, pc, near)
	if why.find("border") < 0:
		return "inside a border: %s" % why
	# 0.85: the border gone, the same spot 15 tiles off is fine: influence is the rule, not a gap
	st["r"] = 0
	Culture.touch()
	why = Strikeout.place_refusal(w, defs, pc, near)
	if why != "" and why.find("road out") < 0:
		return "outside the border, near a village: %s" % why
	# too little draw: a bare camp out in the wilds
	var site := _site(w)
	var at := _bare_camp(w, site)
	Strikeout.woke(w, defs, pc)
	why = Strikeout.refusal(w, defs, pc)
	if why.find("Not a start yet") < 0 or why.find("store") < 0:   # (0.83.3: a lean-to and a fire keep no food)
		return "too little draw: %s" % why
	if Commands.apply(w, defs, {"type": "found_village", "name": "Nowhere"}) == "":
		return "founded with too little draw"
	# the lot, then bad names
	var hut := w.add_structure(defs, "hut", site + Vector2i(5, 0), 8.0)
	w.add_structure(defs, "field", site + Vector2i(0, 4))
	Inventory.add(hut.storage, "dried_meat", 40)
	w.ledger_change("dried_meat", 40)
	_go(w, site + Vector2i(6, 1))
	Strikeout.woke(w, defs, pc)
	if Strikeout.refusal(w, defs, pc) != "":
		return "the lot qualifies: %s" % Strikeout.refusal(w, defs, pc)
	var places_n := w.map.places.size()
	var taken := Villages.name_of(w, home)
	for bad in ["", "A", "B@d place", "x".repeat(30), taken, taken.to_lower()]:
		why = Commands.apply(w, defs, {"type": "found_village", "name": bad})
		if why == "" or w.map.places.size() != places_n:
			return "a bad name founds: '%s'" % bad
	print("  e.g. '%s': %s" % [taken, Commands.apply(w, defs, {"type": "found_village", "name": taken})])
	var npc = Culture.people(w, home)[0]
	if npc.id == pc.id:
		npc = Culture.people(w, home)[1]
	if Commands.apply(w, defs, {"type": "found_village", "name": "Elsewick", "who": npc.id}) == "":
		return "an NPC founds by the command"
	return _problems(w)


func no_draws() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var site := _site(w)
	_lot(w, site)
	var s0 = w.rng.state
	Strikeout.woke(w, defs, pc)
	var names := {}
	for k in 6:
		names[Strikeout.suggest(w, defs, pc, k)] = true
	Strikeout.reckon(w, defs, pc)
	if w.rng.state != s0:
		return "the asking or the suggesting drew on world.rng"
	if names.size() < 5 or names.has(""):
		return "suggest another gives other names: %s" % [names.keys()]
	for n in names:
		if Strikeout.name_refusal(w, defs, String(n)) != "":
			return "a suggested name is refused: %s" % n
	if Strikeout.suggest(w, defs, pc, 0) != Strikeout.suggest(w, defs, pc, 0):
		return "the same suggestion for the same spot"
	print("  suggestions: %s" % [names.keys()])
	return ""
