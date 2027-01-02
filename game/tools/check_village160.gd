extends SceneTree
## 1.6: what a village does together, and what its people take up beyond their chores (trade_projects,
## villagers_do_more, projects_by_backing, chore_thresholds, success_catches). tests/test_village160.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_village160.gd [-- --only <name>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Projects := preload("res://sim/systems/projects.gd")
const Undertakings := preload("res://sim/systems/undertakings.gd")
const Backing := preload("res://sim/systems/backing.gd")
const Doings := preload("res://sim/systems/doings.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Snares := preload("res://sim/systems/snares.gd")
const Habits := preload("res://sim/systems/habits.gd")
const Catching := preload("res://sim/systems/catching.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Longing := preload("res://sim/systems/longing.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const AI := preload("res://sim/systems/ai.gd")
const Claims := preload("res://sim/systems/claims.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-31T00:00:00Z"

const SCENARIOS := [
	"every_way_of_life_has_projects_of_its_own", "a_mining_village_digs_ore_not_a_field", "nothing_begun_that_cant_be_finished", "growing_rich_ends_when_they_are_home", "nothing_out_of_its_season", "a_hungry_village_works_at_food",
	"what_it_is_short_of_counts", "they_work_at_it_in_the_bubble", "the_day_step_works_at_it_and_ends_it", "a_project_that_stalls_is_let_go", "nobody_begins_what_none_can_finish",
	"the_player_chooses_from_the_same_list", "a_project_goes_on_after_a_reload",
	"a_plank_gate_is_raised_to_stone", "the_faithful_raise_a_temple", "a_spell_is_cast_for_a_hurt", "a_store_about_to_turn_is_kept",
	"a_housemate_walks_over_to_mend", "the_hunter_walks_the_snares",
	"a_project_starts_when_enough_are_behind_it", "the_player_backs_one_as_anybody_does", "a_head_may_refuse",
	"the_keenest_takes_a_chore_and_the_rest_leave_it", "a_chore_nobody_gets_to_is_taken_up", "a_chore_makes_its_own_habit", "a_home_comes_to_have_somebody_for_the_wood",
	"a_load_seen_makes_others_keener", "coming_home_empty_cools_it", "the_hourly_tier_does_as_much", "the_hungry_go_for_the_best_there_is", "all_of_it_goes_on_after_a_reload",
]

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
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


func _feed(w: World, pid: String, days: float) -> void:
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage.duplicate():
			if float(defs.get_def("items", sk.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(sk.item, -int(sk.qty))
				st.storage.erase(sk)
	var nut := float(defs.get_def("items", "dried_berries").properties.nutrition)
	_put(w, pid, "dried_berries", int(days * Raids.per_day_food(defs) / nut) * Places.members(w, pid).size())
	Priorities.forget(w)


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


func _world(seed_n := 3) -> World:
	var w := World.new()
	w.found(defs, seed_n, UTC, true, {"map": "made"})
	w._defs = defs
	w.checks = true
	w.time += 8 * Clock.HOUR
	return w


func _villages(w: World) -> Array:
	return w.map.places.map(func(p): return String(p.id)).filter(func(p): return not Places.members(w, p).is_empty() and not Places.is_group_home(p) and Raids.store_in(w, Places.area(w, p)) != null)


## `pid` given wholly to one way of life.
func _way(w: World, pid: String, th: String) -> void:
	var b := {}
	for t in Bent.ids(defs):
		b[t] = 1000 if t == th else 0
	w.entities[int(w.place_ids[pid])].ai["bent"] = b
	Bent._memo.clear()


func _fresh(w: World) -> void:
	Priorities.forget(w)
	Longing.forget(w)


## Fed, warm, and with nobody ailing: at ease.
func _ease(w: World, pid: String, wood := 300) -> void:
	_feed(w, pid, 120.0)
	_put(w, pid, "firewood", wood)
	for m in Places.members(w, pid):
		for n in m.needs:
			m.needs[n] = 100.0
	_fresh(w)


func _season(w: World, name: String) -> void:
	for i in 60:
		if Clock.season(w.time, defs.config.calendar) == name:
			break
		w.time += Clock.DAY
	_fresh(w)


func _head(w: World, pid: String):
	return Culture._head(w, defs, pid)


## Set by its head: `id` of what could be taken up now.
func _take_up(w: World, pid: String, id: String) -> bool:
	for o in Undertakings.offers(w, defs, pid, _head(w, pid)):
		if String(o.id) == id:
			o.p["t"] = Clock.day(w.time)
			Projects._assign(w, pid, _head(w, pid), o.p)
			Projects.lay(w, defs, pid)
			return true
	return false


func _days(w: World, n: int, each := Callable()) -> void:
	Skip.begin(w, defs)
	for i in n:
		Chronicle.day(w, defs)
		if each.is_valid():
			each.call()
	w.skipping = false


# --- trade_projects ----------------------------------------------------------------------------

func every_way_of_life_has_projects_of_its_own() -> String:
	for r in Undertakings.ROWS:
		for pr in r.get("by", []):
			if not defs.has("processes", pr):
				return "%s: no process %s" % [r.id, pr]
		for t in r.get("types", []) + r.get("kinds", []) + r.get("up", []):
			if not defs.has("structures", t):
				return "%s: no building %s" % [r.id, t]
		if not defs.has("items", r.icon) and not defs.has("structures", r.icon):
			return "%s: no picture of %s" % [r.id, r.icon]
	var w := _world()
	var ids := _villages(w)
	for pid in ids:
		_ease(w, pid)
	var got := {}
	for season in ["spring", "autumn"]:
		_season(w, season)
		for th in Bent.ids(defs):
			if not got.has(th):
				got[th] = {}
			for pid in ids:
				_way(w, pid, th)
				for o in Undertakings.offers(w, defs, pid, _head(w, pid)):
					if String(Undertakings.row(o.id).get("theme", "")) == th:
						got[th][o.id] = true
				if got[th].size() >= 3:
					break
	for th in got:
		print("    %s: %s" % [th, ", ".join(got[th].keys())])
	var few: Array = got.keys().filter(func(th): return got[th].size() < 2)
	return "" if few.is_empty() else "fewer than two they could begin on: %s" % [few]


## The designer: "why's it that and not "mine for ore" or something".
func a_mining_village_digs_ore_not_a_field() -> String:
	var w := _world()
	var n := 0
	for pid in _villages(w):
		if _head(w, pid) == null or _head(w, pid).id == w.pc or Places.members(w, pid).size() < 2:
			continue
		_way(w, pid, "mining")
		_ease(w, pid)
		if not Undertakings.at_ease(w, defs, pid, _head(w, pid)):
			print("    %s isn't at ease: %s" % [pid, Priorities.of(w, defs, _head(w, pid)).keys()])
			continue
		w.entities[int(w.place_ids[pid])].ai.erase(Projects.KEY)
		Undertakings.pick(w, defs, pid, _head(w, pid))
		var p := Projects.of(w, pid)
		if p.is_empty() and Undertakings.offers(w, defs, pid, _head(w, pid)).is_empty():
			continue   # (no rock, no ore, and nothing to build with about it)
		if p.is_empty():
			return "%s, fed and at ease, took nothing up" % pid
		if not Undertakings.is_own(w, defs, pid, p):
			return "%s, a mining village, took up %s" % [pid, p]
		n += 1
		print("    %s: %s" % [pid, Projects.words(w, defs, pid)])
		if n >= 5:
			break
	return "" if n >= 3 else "only %d villages were at ease" % n


## Packs want poles and hide, or pelts: with woods to cut and no beast about, nobody cuts poles for a pack there will never be.
func nothing_begun_that_cant_be_finished() -> String:
	var w := _world()
	var pid: String = _villages(w)[0]
	_ease(w, pid)
	var e = _head(w, pid)
	e.skills["crafting"] = 10.0
	var S = load("res://sim/systems/selling.gd")
	var c: Dictionary = Undertakings.look(w, defs, e, pid)
	var by: Array = ["make_sumpter_pack"]
	for item in ["hide", "poles"]:
		c.have.erase(item)
	c.supply = {}
	for g in S._gatherers(defs, "poles"):
		c.supply[g] = 50
	var got: Array = Undertakings.step(w, defs, e, by, c)
	if not got.is_empty():
		return "no hide to be had, and they begin on %s" % [got]
	c.have["hide"] = 2
	got = Undertakings.step(w, defs, e, by, c)
	if got.is_empty() or not bool(got[1]):
		return "with hide in store they'd go for the poles: %s" % [got]
	c.have["poles"] = 3
	got = Undertakings.step(w, defs, e, by, c)
	return "" if not got.is_empty() and String(got[0]) == "make_sumpter_pack" else "with both in store they'd make it: %s" % [got]


## A village growing rich sends somebody to market or a ruin, and is done when they are home: not before, and not for one sent under
## the project before it.
func growing_rich_ends_when_they_are_home() -> String:
	var w := _world()
	var pid: String = _villages(w)[0]
	var e = _head(w, pid)
	var P = load("res://sim/systems/projects.gd")
	var today: int = Clock.day(w.time)
	var p := {"k": "wealth", "p": 2, "t": today, "b": today - 3}
	if P.done(w, defs, pid, p):
		return "one sent before it was taken up doesn't end it"
	p.b = today
	e.ai["round"] = {"to": _villages(w)[1]}
	w.time += 2 * Clock.DAY
	if P.done(w, defs, pid, p):
		return "still out, and called done"
	e.ai.erase("round")
	return "" if P.done(w, defs, pid, p) else "home again, and not done"


func nothing_out_of_its_season() -> String:
	var w := _world()
	var seen := {}
	for season in ["spring", "summer", "autumn", "winter"]:
		_season(w, season)
		for pid in _villages(w):
			_way(w, pid, "farming")
			_ease(w, pid)
			for o in Undertakings.offers(w, defs, pid, _head(w, pid)):
				if String(o.id) == "orchard":
					seen[season] = true
				if String(o.p.k) == "store":
					var c := Undertakings.look(w, defs, _head(w, pid), pid)
					if not Places.members(w, pid).any(func(m): return not Undertakings.step(w, defs, m, Undertakings.works_at(defs, o.p), c).is_empty()):
						return "%s was offered %s in %s, and nobody could begin on it" % [pid, o.id, season]
	print("    an orchard was offered in: %s" % ", ".join(seen.keys()))
	return "" if seen.keys() == ["spring"] else "an orchard is set out in spring, not %s" % [seen.keys()]


func a_hungry_village_works_at_food() -> String:
	var w := _world()
	var pid := _miners(w)
	var id := ""
	for o in Undertakings.offers(w, defs, pid, _head(w, pid)):
		if String(o.p.k) == "store":
			id = String(o.id)
			break
	if id == "" or not _take_up(w, pid, id):
		return "no project to begin with"
	var p := Projects.of(w, pid)
	var keen: Array = Places.members(w, pid).filter(func(m): return not Projects.option(w, defs, m, Places.area(w, pid), Claims.EMPTY).is_empty())
	if keen.is_empty():
		return "nobody would work at %s even when fed" % id
	_feed(w, pid, 1.0)
	_fresh(w)
	for m in keen:
		if not Projects.option(w, defs, m, Places.area(w, pid), Claims.EMPTY).is_empty():
			return "%s would work at the project with a day's food left" % m.name
		if Undertakings.member_day(w, defs, m, pid, p, 6.0, _day_of(w, m, Places.area(w, pid), Chronicle._supply_for(w, defs, _place(w, pid)))) > 0.0:
			return "%s spent the day at it with a day's food left" % m.name
	w.entities[int(w.place_ids[pid])].ai.erase(Projects.KEY)
	Undertakings.pick(w, defs, pid, _head(w, pid))
	return "" if Projects.of(w, pid).is_empty() else "a hungry village took up %s" % [Projects.of(w, pid)]


## A village, not the player's, made wholly of stone and iron, fed and at ease, with ore about it: the most people.
func _miners(w: World) -> String:
	var ids := _villages(w).filter(func(p): return p != Places.home_id(w, w.pc_entity()) and Places.members(w, p).size() >= 2 and _head(w, p) != null)
	ids.sort_custom(func(a, b): return Places.members(w, a).size() > Places.members(w, b).size())
	for pid in ids:
		_way(w, pid, "mining")
		_ease(w, pid, 600)
		if _score(w, pid, "ore") > 0.0 and Undertakings.at_ease(w, defs, pid, _head(w, pid)):
			return pid
	return ""


func what_it_is_short_of_counts() -> String:
	var w := _world()
	var pid := _miners(w)
	var was := _score(w, pid, "ore")
	_put(w, pid, "iron_ore", 3)
	_fresh(w)
	var half := _score(w, pid, "ore")
	_put(w, pid, "iron_ore", 80)
	_fresh(w)
	var none := _score(w, pid, "ore")
	print("    ore weighs %.2f with none, %.2f with some, %.2f with plenty" % [was, half, none])
	return "" if was > half and half > none and none == 0.0 else "the less there is of a thing, the more it should weigh"


func _place(w: World, pid: String) -> Dictionary:
	return w.map.places.filter(func(p): return String(p.id) == pid)[0]


func _score(w: World, pid: String, id: String) -> float:
	for o in Undertakings.offers(w, defs, pid, _head(w, pid)):
		if String(o.id) == id:
			return float(o.score)
	return 0.0


func they_work_at_it_in_the_bubble() -> String:
	var w := _world()
	var pid := _miners(w)
	if not _take_up(w, pid, "ore"):
		return "no ore to dig about %s" % pid
	var chose := 0
	for m in Places.members(w, pid):
		m.tier = 1
		m.pos = Places.area(w, pid).get_center() if m.pos == null else m.pos
		var o := Projects.option(w, defs, m, Places.area(w, pid), Claims.EMPTY)
		if o.is_empty():
			continue
		if String(o.name) != "pursue_aim" or String(o.process) != "mine_ore" or float(o.score) > Projects.SCORE:
			return "ore is dug at the rock, under every chore: %s" % [o]
		chose += 1
	var before := Undertakings.count(w, defs, pid, ["mine_ore"])
	var pc = w.pc_entity()
	pc.pos = Places.members(w, pid)[0].pos + Vector2i(1, 0)
	var most := before
	var digger = Places.members(w, pid).filter(func(m): return not Projects.option(w, defs, m, Places.area(w, pid), Claims.EMPTY).is_empty())[0]
	for i in 12 * 12:   # (everything else of theirs is set aside, one thing after another)
		if most > before:
			break
		for n in digger.needs:
			digger.needs[n] = 100.0
		if not digger.ai.has(Undertakings.FOR_ALL):
			if digger.ai.get("goal", "") != "":
				var off: Dictionary = digger.ai.get("bench", {})
				off[String(digger.ai.goal)] = w.time + 9 * Clock.DAY
				digger.ai["bench"] = off
			digger.action = null
			digger.ai["next_think"] = 0
		Sim.run(w, defs, 5 * 60)
		most = before + w.events.filter(func(ev): return ev.data.get("process", "") == "mine_ore").size()   # (others smelt it as it comes in)
	print("    %d of %d would dig; %d ore before, %d rounds dug once %s was at it" % [chose, Places.members(w, pid).size(), before, most - before, digger.name])
	return "" if chose > 0 and most > before else "nobody brought any in"


func the_day_step_works_at_it_and_ends_it() -> String:
	var w := _world()
	var pid := _miners(w)
	if not _take_up(w, pid, "ore"):
		return "no ore to dig about %s" % pid
	var n := int(Projects.of(w, pid).n)
	var steps := []
	_days(w, 12, func():
		var p := Projects.of(w, pid)
		steps.append(int(p.m) if String(p.get("id", "")) == "ore" else -1))
	var done: Array = w.events.filter(func(ev): return ev.kind == "project_done" and String(ev.data.place) == pid)
	print("    %d wanted; day by day %s" % [n, steps])
	if done.is_empty():
		return "twelve days of the day step didn't bring %d ore in" % n
	var line := EventText.sentence(done[0], w, defs)
	print("    %s" % line)
	if not "ore for the forge" in line:
		return "the news of it says nothing: %s" % line
	return _ledger(w)


func a_project_that_stalls_is_let_go() -> String:
	var w := _world()
	var pid := _miners(w)
	if not _take_up(w, pid, "ore"):
		return "no ore to dig about %s" % pid
	Undertakings.keep(w, defs, pid, _head(w, pid))
	w.time += Undertakings.STALL_DAYS * Clock.DAY
	if not Undertakings.keep(w, defs, pid, _head(w, pid)).is_empty():
		return "nothing came in for %d days, and it stands" % Undertakings.STALL_DAYS
	_ease(w, pid)
	return "" if _score(w, pid, "ore") == 0.0 else "let go, and taken up again the same day"


## 1.7 (back_to_targets): with cloaks in the stores and no woad, the woad is gathered only where somebody could do the dyeing:
## a vat standing, and one who knows how. Whoever gathers needn't be the one who dyes.
func nobody_begins_what_none_can_finish() -> String:
	var w := _world()
	var pid := _miners(w)
	_put(w, pid, "wool_cloak", 4)
	_put(w, pid, "water", 20)
	_fresh(w)
	var folk := Undertakings._hands(w, pid)
	for m in folk:
		m.skills["crafting"] = 1.0
		m.ai.erase("recipes")
	var toward := func() -> Array:
		_fresh(w)
		var c := Undertakings.look(w, defs, folk[0], pid)
		c["supply"] = {"gather_woad": 20}
		return Undertakings.step(w, defs, folk[0], ["dye_wool_cloak_blue"], c)
	if not toward.call().is_empty():
		return "no vat and no dyer, and they'd gather %s" % [toward.call()]
	var area := Places.area(w, pid)
	var put := false
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if not put and Building.placement_problem(w, defs, "dye_vat", Vector2i(x, y)) == "":
				w.add_structure(defs, "dye_vat", Vector2i(x, y))
				put = true
	if not put:
		return "no room for a vat"
	if not toward.call().is_empty():
		return "a vat and no dyer, and they'd gather"
	var K = load("res://sim/systems/knowledge.gd")
	folk[1].skills["crafting"] = 5.0
	K.can_make(defs, folk[1], "dye_wool_cloak_blue")   # (a colour is known for every garment at once: by its one name)
	folk[1].ai[K.RECIPES] = [String(K._by.get("dye_wool_cloak_blue", "dye_wool_cloak_blue"))]
	var got: Array = toward.call()
	return "" if not got.is_empty() and String(got[0]) == "gather_woad" else "somebody there can dye, and the woad isn't gathered: %s (knows %s)" % [got, K.can_make(defs, folk[1], "dye_wool_cloak_blue")]


func the_player_chooses_from_the_same_list() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var pid := Places.home_id(w, pc)
	_way(w, pid, "weaving")
	_ease(w, pid)
	w.entities[int(w.place_ids[pid])].ai["head"] = pc.id
	var menu := Undertakings.menu(w, defs, pid, pc)
	print("    offered: %s" % ", ".join(menu.map(func(m): return "%s %s" % [m.words, m.how])))
	if menu.filter(func(m): return String(Undertakings.row(m.k).theme) == "weaving").size() < 2:
		return "a village of the loom is offered fewer than two of its own"
	var k := String(menu.filter(func(m): return String(Undertakings.row(m.k).k) == "store")[0].k)
	var why: String = Commands.apply(w, defs, {"type": "set_project", "k": k})
	if why != "":
		return "the player couldn't set %s: %s" % [k, why]
	var p := Projects.of(w, pid)
	var how := Undertakings.progress(w, defs, pid, p)
	if how.size() != 2 or int(how[0]) != 0:
		return "it should say how far along it is: %s" % [how]
	var item := Undertakings.made_by(defs, String(Undertakings.works_at(defs, p)[0]))
	Inventory.add(pc.inventory, item, 2)   # (what the player makes counts too)
	w.ledger_change(item, 2)
	if int(Undertakings.progress(w, defs, pid, p)[0]) != 2:
		return "two of the player's own %s should count" % item
	print("    %s" % Projects.words(w, defs, pid))
	w.time += Clock.DAY
	Projects.day(w, defs)
	if int(Projects.of(w, pid).get("m", 0)) != 2:
		return "the day's turn should count them: %s" % [Projects.of(w, pid)]
	w.time += 20 * Clock.DAY
	Projects.day(w, defs)
	if String(Projects.of(w, pid).get("id", "")) != k:
		return "the player's choice stands until it's done, or they drop it"
	why = Commands.apply(w, defs, {"type": "set_project", "k": "none"})
	if why != "" or not Projects.of(w, pid).is_empty():
		return "the player should drop it: %s" % why
	if Commands.apply(w, defs, {"type": "set_project", "k": "nonsense"}) == "":
		return "there is no such project"
	return ""


func a_project_goes_on_after_a_reload() -> String:
	var w := _world()
	for pid in _villages(w):
		_ease(w, pid)
	_days(w, 3)
	var n: int = _villages(w).filter(func(pid): return not Projects.of(w, pid).is_empty()).size()
	var w2: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
	w2._defs = defs
	_fresh(w)
	for i in 4:
		_days(w, 1)
		_days(w2, 1)
		for pid in _villages(w):
			if str(Projects.of(w, pid)) != str(Projects.of(w2, pid)):
				return "%s went on differently after %d days: %s and %s" % [pid, i + 1, Projects.of(w, pid), Projects.of(w2, pid)]
	print("    %d villages had one when it was saved" % n)
	return "" if n > 0 else "no village had a project"


# --- villagers_do_more -------------------------------------------------------------------------

## A village's plank gate becomes stone where a stone wall stands and somebody feels unsafe; not where all are
## at ease, and not when the stores are low.
func a_plank_gate_is_raised_to_stone() -> String:
	var w := _world()
	var pid := _big(w)
	var home := Places.area(w, pid)
	_ease(w, pid)
	var folk: Array = Places.members(w, pid)
	for m in folk:
		m.ai.erase("aim")
	for t in ["stone_wall_ns", "wooden_gate"]:
		var at := Priorities.site_for(w, defs, home, t)
		w.add_structure(defs, t, at)
	w.index_structures(defs)
	_put(w, pid, "stone", 60)
	_put(w, pid, "poles", 20)
	if not Doings.raise_want(w, defs, pid, home, folk).is_empty():
		return "everybody safe, and none a builder, and a stone gate was wanted"
	folk[-1].needs["safety"] = 20.0
	var got := Doings.raise_want(w, defs, pid, home, folk)
	if String(got.get("type", "")) != "stone_gate" or int(got.by) != int(folk[-1].id):
		return "%s feels unsafe behind planks: %s" % [folk[-1].name, got]
	_feed(w, pid, 2.0)
	if not Doings.raise_want(w, defs, pid, home, folk).is_empty():
		return "two days' food in store, and they were at the gate"
	_ease(w, pid)
	var days := 0
	while days < 60 and not w.structures.any(func(s): return String(s.type) == "stone_gate" and home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))):
		folk[-1].needs["safety"] = 20.0
		for need in [["stone", 60], ["poles", 20]]:   # (1.7.1: kept to hand: a contented village fills up, and its newcomers' houses had the stone first)
			_put(w, pid, need[0], maxi(0, int(need[1]) - Places.count_at(w, defs, home, need[0])))
		_days(w, 1)
		days += 1
	print("    %s: a stone gate after %d days, by %s's want" % [pid, days, folk[-1].name])
	return "" if days < 60 else "no stone gate in 60 days; plans %s" % [w.plans.filter(func(p): return home.has_point(Vector2i(int(p.pos[0]), int(p.pos[1])))).map(func(p): return p.type)]


func _big(w: World) -> String:
	var best := ""
	for pid in _villages(w):
		if pid != Places.home_id(w, w.pc_entity()) and (best == "" or Places.members(w, pid).size() > Places.members(w, best).size()):
			best = pid
	return best


func the_faithful_raise_a_temple() -> String:
	var w := _world()
	var pid := _big(w)
	var home := Places.area(w, pid)
	_ease(w, pid)
	var folk: Array = Places.members(w, pid)
	var G = load("res://sim/systems/gods.gd")
	var god: String = G.ids(defs)[0]
	for m in folk:
		m.ai[G.KEY] = {"g": god, "f": 50}
		m.ai["traits"] = []
		m.ai.erase("aim")
	var s: Dictionary = w.add_structure(defs, "god_shrine", Priorities.site_for(w, defs, home, "god_temple") + Vector2i(1, 1))
	s["god"] = god
	w.index_structures(defs)
	_put(w, pid, "stone", 60)
	_put(w, pid, "poles", 30)
	_put(w, pid, "thatch", 20)
	if folk.size() < Doings.TEMPLE_LEAST:
		return "the biggest village has %d people" % folk.size()
	if not Doings.raise_want(w, defs, pid, home, folk).is_empty():
		return "nobody devout, and a temple was wanted"
	folk[1].ai["traits"] = ["devout"]
	var got := Doings.raise_want(w, defs, pid, home, folk)
	if String(got.get("type", "")) != "god_temple":
		return "%s is devout, and %d follow the god: %s (%s)" % [folk[1].name, folk.size(), got, Upgrades.refusal(w, defs, folk[1], s)]
	var days := 0
	while days < 90 and String(s.type) != "god_temple":
		_days(w, 1)
		days += 1
	print("    %s: a temple after %d days" % [pid, days])
	return "" if days < 90 else "no temple in 90 days"


## A caster away from the player mends a housemate, pays for it, and the land bears it; nobody hurt, no cast.
func a_spell_is_cast_for_a_hurt() -> String:
	var w := _world()
	var pid := _big(w)
	_ease(w, pid)
	var folk: Array = Places.members(w, pid)
	for m in folk:
		m.tier = 3
		m.spells = []
		m.hp = m.hp_max
		m.injuries = []
	var healer = folk[0]
	var hurt = folk[1]
	healer.spells = ["mend"]
	healer.skills["magic"] = 20.0
	healer.skills["medicine"] = 0.0
	if Doings.caster_day(w, defs, healer):
		return "nobody was hurt, and %s cast" % healer.name
	hurt.hp = int(hurt.hp_max) - 5
	var rest := float(healer.needs.rest)
	if not Doings.caster_day(w, defs, healer):
		return "%s lay hurt and %s, who can mend, did nothing" % [hurt.name, healer.name]
	var awry: bool = w.events.any(func(ev): return String(ev.kind) == "cast" and ev.data.has("awry"))
	if float(healer.needs.rest) >= rest or (int(hurt.hp) != int(hurt.hp_max) - 1 and not awry):
		return "rest %.0f to %.0f, and %s at %d of %d" % [rest, healer.needs.rest, hurt.name, hurt.hp, hurt.hp_max]
	healer.needs["rest"] = 25.0
	hurt.hp = int(hurt.hp_max) - 5
	if Doings.caster_day(w, defs, healer):
		return "%s was worn out and cast all the same" % healer.name
	# a hurt that has set: only from one who thinks the world of them
	healer.needs["rest"] = 100.0
	hurt.hp = hurt.hp_max
	healer.spells = ["knit"]
	hurt.injuries = [{"id": "limp", "since": w.time - 10 * Clock.DAY, "treated": false}]
	var Social = load("res://sim/systems/social.gd")
	Social.shift(w, healer.id, hurt.id, -30.0)
	if Doings.caster_day(w, defs, healer):
		return "%s doesn't care for %s, and took their limp on" % [healer.name, hurt.name]
	Social.shift(w, healer.id, hurt.id, 150.0)
	if not Doings.caster_day(w, defs, healer):
		return "%s thinks %.0f of %s, and left them limping" % [healer.name, Social.opinion(w, healer.id, hurt.id), hurt.name]
	return "" if hurt.injuries.is_empty() and healer.ai.has("sympathy") else "knitted, but %s and %s" % [hurt.injuries, healer.ai.get("sympathy", {})]


func a_store_about_to_turn_is_kept() -> String:
	var w := _world()
	_season(w, "summer")
	var pid := _big(w)
	_ease(w, pid)
	var folk: Array = Places.members(w, pid)
	for m in folk:
		m.spells = []
	folk[0].spells = ["keep"]
	folk[0].skills["magic"] = 20.0
	var st = Raids.store_in(w, Places.area(w, pid))
	st.erase("keep_until")
	if Doings.caster_day(w, defs, folk[0]):
		return "only dried food in store, and it was kept"
	for item in ["berries", "raw_meat"]:
		Inventory.add(st.storage, item, 40)
		w.ledger_change(item, 40)
	for sk in st.storage:
		if String(sk.item) in ["berries", "raw_meat"]:
			sk["spoil"] = float(defs.get_def("items", sk.item).spoilage.fresh_for_hours) * 0.6
	_fresh(w)
	var cast := false
	for i in 8:   # (a cast goes awry now and then: paid, and nothing held)
		folk[0].needs["food"] = 100.0
		folk[0].needs["water"] = 100.0
		cast = Doings.caster_day(w, defs, folk[0]) or cast
	return "" if cast and w.structures.any(func(s): return int(s.get("keep_until", 0)) > w.time) else "berries and meat about to turn, and nothing was cast (%s)" % cast


func _with_player(w: World, pid: String) -> Array:
	var pc = w.pc_entity()
	var folk: Array = Places.members(w, pid)
	for m in folk:
		m.tier = 1
		if m.pos == null:
			m.pos = Places.free_beside(w, Rect2i(Places.area(w, pid).get_center(), Vector2i.ONE), Places.area(w, pid).get_center())
	pc.pos = Places.free_beside(w, Rect2i(folk[0].pos, Vector2i.ONE), folk[0].pos)
	return folk


func a_housemate_walks_over_to_mend() -> String:
	var w := _world()
	var pid := _big(w)
	_ease(w, pid)
	var folk := _with_player(w, pid)
	for m in folk:
		m.spells = []
		m.skills["medicine"] = 0.0
		m.injuries = []
	var healer = folk[0]
	var hurt = folk[1]
	healer.spells = ["mend"]
	healer.skills["magic"] = 20.0
	hurt.hp = int(hurt.hp_max) - 5
	for i in 40:
		healer.needs["rest"] = 100.0
		for n in healer.needs:
			healer.needs[n] = maxf(float(healer.needs[n]), 80.0)
		hurt.needs["rest"] = 100.0
		if w.events.any(func(ev): return String(ev.kind) == "cast" and ev.who[0] == healer.id and int(ev.data.target) == int(hurt.id)):
			print("    %s got to %s in %d minutes" % [healer.name, hurt.name, i * 5])
			return ""
		if healer.action != null and String(healer.action.type) != "walk":
			healer.action = null
		Sim.run(w, defs, 5 * 60)
	return "%s stood hurt (%d of %d) by %s for three hours: goal %s, options %s" % [hurt.name, hurt.hp, hurt.hp_max, healer.name, healer.ai.get("goal", ""), Doings.options(w, defs, healer, true)]


func the_hunter_walks_the_snares() -> String:
	var w := _world()
	_season(w, "summer")
	var pid := _big(w)
	_ease(w, pid)
	var folk := _with_player(w, pid)
	for m in folk:
		m.skills["hunting"] = 0.0
	var hunter = folk[0]
	hunter.skills["hunting"] = 30.0
	var at := Vector2i(-1, -1)
	for r in range(3, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = hunter.pos + Vector2i(dx, dy)
				if at.x < 0 and w.map.in_bounds(p) and Snares.ground_ok(w, p) and w.structure_at(p) == null:
					at = p
	if at.x < 0:
		return "no ground for a snare"
	var s: Dictionary = Snares._raise(w, defs, at, int(hunter.id), pid)
	s["sprung"] = "rabbit"
	w.index_structures(defs)
	if not Doings.walks_line(w, hunter, [s]) or Doings.walks_line(w, hunter, [s]):
		return "a sprung snare is left to the hunter for one day, and no more"
	Doings.walks_line(w, hunter, [s])
	for i in 60:
		for n in hunter.needs:
			hunter.needs[n] = maxf(float(hunter.needs[n]), 90.0)
		if hunter.action != null and not String(hunter.action.type) in ["walk", "work"]:
			hunter.action = null
		Sim.run(w, defs, 5 * 60)
		if w.events.any(func(ev): return String(ev.kind) == "snare_reset" and ev.who[0] == hunter.id):
			print("    %s was at the snare in %d minutes; %s" % [hunter.name, i * 5, _ledger(w)])
			return _ledger(w)
	return "the rabbit hung there five hours: goal %s, options %s" % [hunter.ai.get("goal", ""), Doings.options(w, defs, hunter, true)]


# --- projects_by_backing -----------------------------------------------------------------------

func _offer(id: String, score: float, skill_pid := "mine_ore") -> Dictionary:
	return {"id": id, "score": score, "p": {"id": id, "k": "store", "by": [skill_pid], "n": 10, "m": 0}}


## Wanted hard by everyone, a project starts in a day or two; a village split takes longer; what nobody much
## wants never starts; and a push nobody keeps up is forgotten.
func a_project_starts_when_enough_are_behind_it() -> String:
	var w := _world()
	var pid := _big(w)
	_ease(w, pid)
	var folk: Array = Backing._folk(w, pid)
	for m in folk:
		m.ai.erase("lean")
		m.ai.erase("aim")
	var days := {}
	for t in [["all", [_offer("ore", 0.6)]], ["weak", [_offer("ore", 0.1)]]]:
		var ai: Dictionary = Undertakings._pe(w, pid).ai
		ai.erase(Backing.PUSH)
		ai.erase(Backing.PUSH_DAY)
		var n := 0
		while n < 40:
			n += 1
			w.time += Clock.DAY
			if int(Backing.weigh(w, defs, pid, t[1]).get("ore", 0)) >= Backing.ENOUGH * folk.size():
				break
		days[t[0]] = n
	var half: Array = folk.slice(0, folk.size() / 2)
	for m in folk:
		m.ai["lean"] = {"mining": 100, "hunting": 60} if m in half else {"mining": 60, "hunting": 100}
	var ai: Dictionary = Undertakings._pe(w, pid).ai
	ai.erase(Backing.PUSH)
	ai.erase(Backing.PUSH_DAY)
	var n := 0
	while n < 40:
		n += 1
		w.time += Clock.DAY
		var p := Backing.weigh(w, defs, pid, [_offer("ore", 0.6), _offer("snares", 0.6, "hunt_small_game")])
		if maxi(int(p.get("ore", 0)), int(p.get("snares", 0))) >= Backing.ENOUGH * folk.size():
			break
	days["split"] = n
	var was := int(ai[Backing.PUSH].ore)
	w.time += 5 * Clock.DAY
	var later := int(Backing.weigh(w, defs, pid, [_offer("snares", 0.9, "hunt_small_game")]).get("ore", 0))
	print("    %d people: all of a mind in %d days, split in %d, hardly wanted in %s; a push of %d is %d in five days" % [folk.size(), days.all, days.split, "never" if days.weak == 40 else str(days.weak), was, later])
	if days.all > 3 or days.split <= days.all or days.weak < 40 or later > was / 2:
		return "%s" % days
	return ""


func the_player_backs_one_as_anybody_does() -> String:
	var w := _world()
	var pid := _big(w)
	var pc = w.pc_entity()
	load("res://sim/systems/moving.gd").move(w, defs, pc, pid, "food")
	_way(w, pid, "mining")
	_ease(w, pid)
	var head = _head(w, pid)
	if head.id == pc.id:
		return "the player heads it"
	var menu := Undertakings.menu(w, defs, pid, head)
	if menu.is_empty():
		return "nothing on offer at %s" % pid
	var k := String(menu[-1].k)
	var why: String = Commands.apply(w, defs, {"type": "back_project", "k": k})
	if why != "":
		return "the player couldn't back %s: %s" % [k, why]
	if Commands.apply(w, defs, {"type": "back_project", "k": "nonsense"}) == "":
		return "the player backed nonsense"
	var all := Undertakings.offers(w, defs, pid, head)
	var with := int(Backing.weigh(w, defs, pid, all).get(k, 0))
	pc.ai.erase(Backing.BACK)
	var ai: Dictionary = Undertakings._pe(w, pid).ai
	ai.erase(Backing.PUSH)
	ai.erase(Backing.PUSH_DAY)
	var without := int(Backing.weigh(w, defs, pid, all).get(k, 0))
	print("    %s: %d behind it with the player, %d without" % [Undertakings.row(k).words, with, without])
	return "" if with == without + 100 and Backing.back_refusal(w, defs, head, k) != "" else "one voice counts for %d" % (with - without)


func a_head_may_refuse() -> String:
	var w := _world()
	var pid := _big(w)
	_ease(w, pid)
	var head = _head(w, pid)
	for m in Backing._folk(w, pid):
		m.ai["lean"] = {"mining": 200, "hunting": 50}
	head.ai["lean"] = {"mining": 25, "hunting": 200}
	var all := [_offer("ore", 0.6), _offer("snares", 0.6, "hunt_small_game")]
	if not Backing.refuses(w, defs, head, all[0], all):
		return "%s cares for hunting alone, and didn't refuse the ore" % head.name
	var food := {"id": "food", "score": 0.1, "p": {"k": "food", "n": 10}}
	return "" if not Backing.refuses(w, defs, head, food, all + [food]) else "a head refused food"


# --- chore_thresholds --------------------------------------------------------------------------

func _alike(folk: Array) -> void:
	for m in folk:
		m.ai.erase(Habits.HABIT)
		m.ai.erase(Habits.HABIT_DAY)
		m.ai["lean"] = {}
		m.skills = m.skills.duplicate()
		for sk in Habits.CHORES.values():
			m.skills[sk] = 5.0


func the_keenest_takes_a_chore_and_the_rest_leave_it() -> String:
	var w := _world()
	var pid := _big(w)
	var folk: Array = Priorities.members(w, pid)
	_alike(folk)
	Habits.day(w, defs)
	if not folk.all(func(m): return Habits.takes(w, m, "fuel")):
		return "all alike, and somebody stood back"
	var a = folk[1]
	a.ai[Habits.HABIT] = {"fuel": 80}
	Habits.day(w, defs)
	var b = folk[0]
	if Habits.takes(w, b, "fuel") or not Habits.takes(w, a, "fuel"):
		return "%s always does the wood: %s takes it %s, %s %s" % [a.name, a.name, Habits.takes(w, a, "fuel"), b.name, Habits.takes(w, b, "fuel")]
	if not Habits.takes(w, b, "fuel", 1.0):
		return "the hearth was all but out, and %s left it to %s" % [b.name, a.name]
	var days := 0   # (off on the road: nobody asks them)
	Habits.takes(w, b, "fuel")
	while days < 9 and not Habits.takes(w, b, "fuel"):
		w.time += Clock.DAY
		days += 1
	print("    %s away, the wood waited %d days for %s" % [a.name, days, b.name])
	w.time -= days * Clock.DAY   # (back to the morning they were all at home)
	if days < 1 or days > 3:
		return "it waited %d days" % days
	Habits.did(w, a, "fuel", 0.1)
	if Habits.takes(w, b, "fuel"):
		return "%s was back, and %s went for the wood all the same" % [a.name, b.name]
	var opts := [{"name": "stock_firewood", "score": 0.3}, {"name": "gather_food", "score": 0.3}, {"name": "sleep", "score": 0.6}]
	Habits.weigh(w, b, opts)
	return "" if float(opts[0].score) < 0.3 and float(opts[0].score) >= 0.3 - Habits.SPAN and float(opts[1].score) == 0.3 and float(opts[2].score) == 0.6 else "the think: %s" % [opts]


## Whoever is known for it says they will, every morning, and never can (no tool, no hours left): it doesn't wait on
## them for good.
func a_chore_nobody_gets_to_is_taken_up() -> String:
	var w := _world()
	var pid := _big(w)
	var folk: Array = Priorities.members(w, pid)
	_alike(folk)
	folk[0].ai[Habits.HABIT] = {"garments": 100}
	Habits.day(w, defs)
	for day in 9:
		Habits.takes(w, folk[0], "garments")
		if Habits.takes(w, folk[1], "garments"):
			print("    %s took it up after %d days" % [folk[1].name, day])
			return "" if day >= 1 and day <= 4 else "after %d days" % day
		w.time += Clock.DAY
	return "%s couldn't do it, and it waited nine days" % folk[0].name


func a_chore_makes_its_own_habit() -> String:
	var w := _world()
	var folk: Array = Priorities.members(w, _big(w))
	_alike(folk)
	var a = folk[0]
	var on := []
	for i in 20:
		Habits.did(w, a, "fuel", 3.0)
		on.append(int(a.ai[Habits.HABIT].fuel))
		w.time += Clock.DAY
	var off_ := []
	for i in 60:
		Habits.day(w, defs)
		off_.append(int(a.ai.get(Habits.HABIT, {}).get("fuel", 0)))
		w.time += Clock.DAY
	print("    three hours a day: %d after a day, %d after ten, %d after twenty; left off, %d in ten days, %d in thirty" % [on[0], on[9], on[19], off_[9], off_[29]])
	return "" if on[0] < on[9] and on[19] <= 100 and off_[9] < on[19] and off_[59] == 0 and not a.ai.has(Habits.HABIT) else "%s then %s" % [on, off_]


## Left alone for a season, with everyone alike to begin with: one of them does most of the wood, more than an even share.
func a_home_comes_to_have_somebody_for_the_wood() -> String:
	var got := {}
	for on in [true, false]:
		Habits.off = not on
		var w := _world()
		_season(w, "autumn")
		var pid := _big(w)
		_ease(w, pid, 0)
		_alike(Priorities.members(w, pid))
		var sums := {}
		AI.why_on = true
		AI.why_who = {}
		_days(w, 24)
		var most := 0.0
		var all := 0.0
		for id in AI.why_who:
			if Places.home_id(w, w.entities[id]) == pid:
				var h := float(AI.why_who[id].get("fuel", 0.0))
				most = maxf(most, h)
				all += h
		AI.why_on = false
		got[on] = [most / maxf(all, 0.01), all, Places.members(w, pid).size()]
	Habits.off = false
	print("    %d people: the most any one did of the wood, %d%% of %d hours (without, %d%% of %d)" % [got[true][2], 100 * got[true][0], got[true][1], 100 * got[false][0], got[false][1]])
	return "" if got[true][1] > 0.0 and got[true][0] >= 0.5 else "nobody's chore: %s" % got


# --- success_catches ---------------------------------------------------------------------------

## In the bubble: a load of berries put in the store before somebody makes them keener on berries, and on the bush
## it came from; somebody out of sight is none the wiser.
func a_load_seen_makes_others_keener() -> String:
	var w := _world()
	_season(w, "summer")
	var pid := _big(w)
	_ease(w, pid)
	var folk := _with_player(w, pid)
	var a = folk[0]
	var b = folk[1]
	var c = folk[2]
	var st = Raids.store_in(w, Places.area(w, pid))
	a.pos = Places.free_beside(w, Rect2i(int(st.pos[0]), int(st.pos[1]), 3, 3), a.pos)
	b.pos = a.pos
	c.pos = a.pos + Vector2i(Catching.SEE + 5, 0)
	for i in 4:
		Catching.gathered(w, a, "gather_berries", a.pos + Vector2i(12, 0))
	Inventory.add(a.inventory, "berries", 8)
	w.ledger_change("berries", 8)
	var why := Commands.apply(w, defs, {"type": "store", "item": "berries", "qty": 8, "at": int(st.id), "who": a.id, "ai": true})
	if why != "":
		return "%s couldn't put the berries away: %s" % [a.name, why]
	var m := Catching.mult(w, b, "gather_berries")
	if m <= 1.0 or m > 1.0 + Catching.SWAY or Catching.mult(w, c, "gather_berries") != 1.0 or a.ai.has(Catching.LOAD):
		return "beside the store x%.3f, out of sight x%.3f" % [m, Catching.mult(w, c, "gather_berries")]
	if Catching.look_from(w, b, "gather_berries") != a.pos + Vector2i(12, 0):
		return "%s should make for the bush: %s" % [b.name, Catching.look_from(w, b, "gather_berries")]
	w.time += 6 * Clock.DAY
	print("    x%.3f on the day, x%.3f six days on" % [m, Catching.mult(w, b, "gather_berries")])
	return "" if Catching.mult(w, b, "gather_berries") < 1.0 + (m - 1.0) * 0.4 else "it doesn't fade"


func coming_home_empty_cools_it() -> String:
	var w := _world()
	var pid := _big(w)
	var folk: Array = Places.members(w, pid)
	for i in 3:
		Catching.home_day(w, folk[0], "gather_berries", 12, 0.9)
	var up := Catching.mult(w, folk[1], "gather_berries")
	for i in 6:
		Catching.home_day(w, folk[0], "gather_berries", 0, 0.9)
	var down := Catching.mult(w, folk[1], "gather_berries")
	print("    three good loads x%.3f, then six with nothing x%.3f" % [up, down])
	return "" if up > 1.0 and down < 1.0 and down >= 1.0 - Catching.SWAY else "x%.3f, then x%.3f" % [up, down]


## Away in the hourly tier: an hour's wood is an hour of the habit, and an hour's gathering is seen by the village.
func the_hourly_tier_does_as_much() -> String:
	var w := _world()
	_season(w, "summer")
	var pid := _big(w)
	_ease(w, pid)
	var e = Places.members(w, pid)[0]
	e.tier = 2
	e.t2 = {}
	Tiers.step_do(w, defs, e, {"name": "stock_firewood", "score": 0.3})
	Tiers.step_do(w, defs, e, {"name": "gather_food", "score": 0.3, "project": 1})
	var v: Dictionary = w.entities[int(w.place_ids[pid])].ai
	print("    habit %s, seen %s, for all %s" % [e.ai.get(Habits.HABIT), v.get(Catching.SEEN), e.ai.get("for_all")])
	if int(e.ai.get(Habits.HABIT, {}).get("fuel", 0)) < 5 or not v.has(Catching.SEEN) or not e.ai.has("for_all"):
		return "an hour at the wood and one at the gathering left no mark"
	Tiers.step_do(w, defs, e, {"name": "idle", "score": 0.0})
	return "" if not e.ai.has("for_all") else "idling counted as the village's work"


## Two foods as good as each other: the fed follow what they have seen; with nothing in store, nobody does.
func the_hungry_go_for_the_best_there_is() -> String:
	var w := _world()
	_season(w, "summer")
	var pid := _big(w)
	_ease(w, pid)
	var e = Places.members(w, pid)[0]
	var foods: Array = AI.food_processes(w, defs).filter(func(p): return Clock.season(w.time, defs.config.calendar) in defs.get_def("processes", p).get("requires", {}).get("season", ["summer"]))
	var was: Array = Chronicle.rank_by_land(w, defs, pid, foods, e)
	var second := String(was[1])
	e.ai[Catching.SEEN] = {second: 100, String(was[0]): -100}
	e.ai[Catching.SEEN_DAY] = Clock.day(w.time)
	var plain: Array = Chronicle.rank_by_land(w, defs, pid, foods, e, false)
	if plain != was:
		return "the hungry were swayed: %s" % [plain.slice(0, 3)]
	var got: Array = Chronicle.rank_by_land(w, defs, pid, foods, e, true)
	var worst := String(was[-1])
	e.ai[Catching.SEEN] = {worst: 100}
	var far: Array = Chronicle.rank_by_land(w, defs, pid, foods, e, true)
	print("    best first: %s; with %s seen: %s" % [was.slice(0, 3), second, got.slice(0, 3)])
	return "" if far[0] == was[0] else "a poor food became the best for being seen: %s" % worst


## Everything above together, away from the player: a world saved and loaded goes on as it would have.
func all_of_it_goes_on_after_a_reload() -> String:
	var w := _world(5)
	_days(w, 6)
	var w2: World = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
	w2._defs = defs
	_fresh(w)
	_days(w, 6)
	_days(w2, 6)
	var had := {}
	for e in w.living_people():
		for k in [Habits.HABIT, Catching.SEEN]:
			if e.ai.has(k):
				had[k] = int(had.get(k, 0)) + 1
	print("    habits and sights: %s" % had)
	return "" if _saved(w) == _saved(w2) else _diff(JSON.parse_string(_saved(w)), JSON.parse_string(_saved(w2)), "world")
