extends SceneTree
## 0.64: cats, rods and the name box (CLAUDE.md "0.64: cats, rods and the name box"). Cats eat
## cooked and smoked fish and meat as well as raw and dried, what keeps least first, and the cat
## stays out of the winter's fodder; a stone and an iron fishing rod make fishing quicker in every
## tier (the bubble's round, the hourly tier, the day step) and a fishing household makes one; a
## named animal is called by its name in what is said of it.
## tests/test_small064.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_small064.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const EventText := preload("res://view/event_text.gd")
const FeedWords := preload("res://view/feed_words.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-29T00:00:00Z"
const CAT_FOODS := ["raw_fish", "raw_meat", "cooked_fish", "cooked_meat", "dried_fish", "dried_meat", "smoked_fish", "smoked_meat"]

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["a_cat_eats_every_fish_and_meat", "a_cat_takes_what_keeps_least_first", "the_cat_is_no_winter_fodder",
			"a_hungry_cat_is_fed_smoked_fish", "the_rods_are_tools", "a_rod_makes_fishing_quicker",
			"the_hourly_tier_fishes_with_a_rod", "the_day_step_fishes_with_a_rod", "a_fishing_household_makes_a_rod",
			"a_smith_forges_an_iron_rod", "the_help_says_so", "a_named_cat_is_called_by_its_name",
			"a_cat_eats_from_stores_shut_to_visitors"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _drop(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


func _empty_food(w: World, area: Rect2i) -> void:
	for st in Places.stores(w, defs, area):
		for s in st.storage.duplicate():
			if "food" in defs.get_def("items", String(s.item)).get("tags", []):
				_drop(w, st.storage, String(s.item))


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _held_in_household(w: World, home_id: String, items: Array) -> int:
	var n := 0
	for it in items:
		n += Inventory.count(Places.stock(w, defs, Places.area(w, home_id)), String(it))
		for o in Priorities.members(w, home_id):
			n += Inventory.count(o.inventory, String(it))
	return n


func _made(w: World, who, pid: String) -> bool:
	return w.events.any(func(ev): return ev.kind == "made" and (who == null or who.id in ev.who) and String(ev.data.get("process", "")) == pid)


func _water_by(w: World, from: Vector2i) -> Vector2i:
	for r in range(0, 200):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if w.map.walkable(p) and w.structure_at(p) == null and Work.AROUND.slice(1).any(func(o): return w.map.has_tag(p + o, "water")):
					return p
	return Vector2i(-1, -1)


func _cat(w: World):
	var area := Places.area(w, "homestead")
	var cat = Livestock.keep(w, defs, "cat", "homestead", area.get_center() + Vector2i(0, 3))
	return cat


func _eat_one(w: World, cat) -> String:
	cat.needs["food"] = 10.0
	cat.ai.erase("sought")
	Livestock._feed_itself(w, defs, cat)
	for i in range(w.events.size() - 1, -1, -1):
		var ev: Dictionary = w.events[i]
		if ev.kind == "fed_itself" and cat.id in ev.who:
			w.events.remove_at(i)
			return String(ev.data.process)
	return ""


# --- 1. cats ------------------------------------------------------------------------------------

## Every fish and meat there is, raw, cooked, dried or smoked, is a cat's food, as its notes say.
func a_cat_eats_every_fish_and_meat() -> String:
	var eats := []
	for fp in Livestock.feed_processes(defs, "cat"):
		for inp in defs.get_def("processes", fp).inputs:
			eats.append(String(inp.item))
	for f in CAT_FOODS:
		if not f in eats:
			return "a cat eats %s: %s" % [f, eats]
	var w := _world()
	var cat = _cat(w)
	var area := Places.area(w, "homestead")
	_empty_food(w, area)
	var store = Places.stores(w, defs, area)[0]
	for f in ["cooked_fish", "smoked_fish", "cooked_meat", "smoked_meat"]:
		_give(w, store.storage, f, 1)
		var got := _eat_one(w, cat)
		if got == "" or Inventory.count(store.storage, f) != 0 or float(cat.needs.food) < 100.0:
			return "a hungry cat eats the %s in the store (%s)" % [f, got]
	var words := Livestock.food_words(defs, "cat")
	if not words.contains("smoked fish") or not words.contains("cooked meat") or words.count(" or ") != 1:
		return "what it wants, in words: %s" % words
	cat.needs["food"] = 10.0
	if not Livestock.state_words(w, defs, cat).contains("cooked fish"):
		return "a hungry cat's sheet: %s" % Livestock.state_words(w, defs, cat)
	return _problems(w)


## The feed is listed by how long each keeps, and the cat (and whoever feeds it) takes the first
## it finds: the raw before the cooked, then the preserved by how long each keeps (0.88 changed it:
## smoked fish now keeps least of them, dried meat longest).
func a_cat_takes_what_keeps_least_first() -> String:
	var keeps := []
	for fp in Livestock.feed_processes(defs, "cat"):
		var it := String(defs.get_def("processes", fp).inputs[0].item)
		keeps.append(float(defs.get_def("items", it).get("spoilage", {}).get("fresh_for_hours", 1e9)))
	var sorted := keeps.duplicate()
	sorted.sort()
	if keeps != sorted:
		return "the cat's feed by how long each keeps: %s" % [keeps]
	var w := _world()
	var cat = _cat(w)
	var area := Places.area(w, "homestead")
	_empty_food(w, area)
	var store = Places.stores(w, defs, area)[0]
	for f in ["smoked_fish", "dried_meat", "cooked_fish", "raw_meat"]:
		_give(w, store.storage, f, 1)
	var order := []
	for i in 4:
		order.append(_eat_one(w, cat))
	# 0.88 changed it (realistic keeping: smoked fish half a year, dried meat a year and a half): what
	# keeps least first is now raw, cooked, smoked fish, dried meat.
	if order != ["feed_cat_meat", "feed_cat_cooked_fish", "feed_cat_smoked_fish", "feed_cat_dried_meat"]:
		return "raw, cooked, smoked fish, dried meat: %s" % [order]
	return _problems(w)


## 0.57 kept the cat out of the winter's fodder; more foods don't put it back in.
func the_cat_is_no_winter_fodder() -> String:
	var w := _world()
	_cat(w)
	var fp := Livestock.feed_pools(w, defs, "homestead")
	if not "cat" in fp.finds_own:
		return "the cat finds its own: %s" % [fp.finds_own]
	for p in fp.pools:
		if p.items.any(func(i): return String(i) in CAT_FOODS):
			return "no fish or meat among the winter's fodder: %s" % [p.items]
	# the season before winter: the jobs gather hay and barley, never the cat's fish
	var cal: Dictionary = defs.config.calendar
	var autumn: int = cal.seasons.find("autumn")
	w.time = (autumn * int(cal.season_days) + 3) * Clock.DAY + 10 * Clock.HOUR
	var pc := w.pc_entity()
	for j in Livestock.fodder_jobs(w, defs, pc, Places.area(w, "homestead"), null):
		if String(j.item) in CAT_FOODS:
			return "a fodder job for the cat: %s" % [j]
	var words: Array = FeedWords.days(w, defs, "homestead")
	if String(words[0]).contains("fish") or String(words[0]).contains("meat"):
		return "the season card's herd words: %s" % [words]
	if Places.herd_food(w, defs, "homestead") > 0.0 and fp.pools.is_empty():
		return "the people's food counted as the cat's"
	return _problems(w)


## Nothing raw or dried at home, only smoked fish: the cat eats it; with the cat's pantry bare,
## the chore board says so, and nobody carries it food (0.79: animals eat from the stores).
func a_hungry_cat_is_fed_smoked_fish() -> String:
	var w := _world()
	var cat = _cat(w)
	var area := Places.area(w, "homestead")
	_empty_food(w, area)
	cat.needs["food"] = 10.0
	var now_rows: Array = ChoreList.now(w, defs, "homestead")
	var feed_row: Array = now_rows.filter(func(c): return String(c.get("id", "")) == "hungry:cat")
	if feed_row.is_empty() or not String(feed_row[0].text).contains("nothing they eat in the stores at home") or bool(feed_row[0].get("ask", true)):
		return "the chore board: the cat hungry, nothing at home, nobody to ask: %s" % [now_rows.map(func(c): return c.get("text", ""))]
	var hale = _who(w, "Hale")
	var store = Places.store(w, defs, hale, area)
	_give(w, hale.inventory, "smoked_fish", 2)
	if Livestock.next_job(w, defs, hale, area, store).get("kind", "") == "feed":
		return "no feeding job, even with smoked fish in his pack"
	_drop(w, hale.inventory, "smoked_fish")
	_give(w, store.storage, "smoked_fish", 1)
	now_rows = ChoreList.now(w, defs, "homestead")
	if now_rows.any(func(c): return String(c.get("id", "")) == "hungry:cat"):
		return "the chore board: smoked fish at home is the cat's: %s" % [now_rows.map(func(c): return c.get("text", ""))]
	if _eat_one(w, cat) != "feed_cat_smoked_fish":
		return "the cat takes the smoked fish from the store itself"
	return _problems(w)


# --- 2. rods ------------------------------------------------------------------------------------

func the_rods_are_tools() -> String:
	for it in ["stone_rod", "iron_rod"]:
		var d: Dictionary = defs.get_def("items", it)
		if d.is_empty() or not "tool" in d.get("tags", []):
			return "%s is a tool" % it
		if not Quality.gradable(defs, it):
			return "%s takes a grade" % it
		if not Tools.takes_slot(defs, it):
			return "%s goes in the tool slot" % it
		if String(d.get("icon", "")) != "FH_" + it:
			return "%s has its own icon" % it
	var cf: Dictionary = defs.get_def("processes", "catch_fish")
	if Tools.helping(defs, cf) != {"iron_rod": 0.6, "stone_rod": 0.75, "net": 1.0} or Tools.needs_tool(defs, cf):   # (1.1 hf_nets: a net helps by catching more, not by speed)
		return "fishing goes quicker with a rod, never needs one: %s" % [Tools.helping(defs, cf)]
	var fam := Tools.family_of(defs, "stone_rod")
	if fam.is_empty() or String(fam.id) != "iron_rod" or fam.order != ["iron_rod", "net", "stone_rod"] or bool(fam.needed):   # (1.1 hf_nets: a net is one of the rods' family, ranked by a catch's time)
		return "the rods are a family, iron best: %s" % [fam]
	var sp: Dictionary = defs.get_def("processes", "make_stone_rod")
	var fp: Dictionary = defs.get_def("processes", "forge_rod")
	if sp.get("requires", {}).has("station") or String(fp.get("requires", {}).get("station", "")) != "forge" or not bool(fp.requires.get("taught", false)):
		return "a stone rod by hand, an iron one at the forge, smithing taught"
	# 0.87 (playtest: "Stone fishing rod should need reed rope"): the stone rod's line is rope, the iron one's linen thread
	for pl in [[sp, "rope"], [fp, "linen_thread"]]:
		var pd: Dictionary = pl[0]
		if not pd.inputs.any(func(i): return String(i.item) == String(pl[1])) or not pd.inputs.any(func(i): return String(i.item) == "poles"):
			return "%s: a pole and a line of %s" % [pd.id, pl[1]]
	if sp.inputs.any(func(i): return String(i.item) == "linen_thread"):
		return "the stone rod wants no linen thread"
	var w := _world()
	for it in ["iron_rod", "stone_rod", "pickaxe", "hoe", "sickle"]:
		var other := ""
		for jt in ["iron_rod", "stone_rod", "pickaxe", "hoe", "sickle"]:
			if jt != it and defs.get_def("items", jt).icon == defs.get_def("items", it).icon:
				other = jt
		if other != "":
			return "%s and %s share an icon" % [it, other]
	return ""


## The round's time: plain, x0.75 with a stone rod, x0.6 with an iron one; with both, the iron one
## is taken up; with none, fishing still works.
func a_rod_makes_fishing_quicker() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for s in pc.inventory.duplicate():
		if Tools.takes_slot(defs, String(s.item)):
			_drop(w, pc.inventory, String(s.item))
	var plain := Work.labour_seconds(defs, pc, "catch_fish", w)
	_give(w, pc.inventory, "stone_rod", 1)
	var stone := Work.labour_seconds(defs, pc, "catch_fish", w)
	_give(w, pc.inventory, "iron_rod", 1)
	var iron := Work.labour_seconds(defs, pc, "catch_fish", w)
	if absf(float(stone) / plain - 0.75) > 0.01 or absf(float(iron) / plain - 0.6) > 0.01:
		return "a round %d s plain, %d stone, %d iron" % [plain, stone, iron]
	pc.pos = _water_by(w, pc.pos)
	var month: int = defs.config.calendar.seasons.find("summer")
	w.time = (month * int(defs.config.calendar.season_days) + 3) * Clock.DAY + 9 * Clock.HOUR
	var err := Commands.apply(w, defs, {"type": "work", "process": "catch_fish", "repeat": false})
	if err != "":
		return "fishing with rods: %s" % err
	if Tools.held(defs, pc) != "iron_rod":
		return "the iron rod is taken up: %s" % Tools.held(defs, pc)
	pc.action = null
	_drop(w, pc.inventory, "iron_rod")
	_drop(w, pc.inventory, "stone_rod")
	var c := Work.check(w, defs, pc, "catch_fish")
	if c.why != "":
		return "fishing needs no rod: %s" % c.why
	_give(w, pc.inventory, "stone_rod", 1)
	var row: String = load("res://view/tool_words.gd").words(defs, pc, "catch_fish", "")
	if not row.to_lower().contains("rod"):
		return "the Do row's words name the rod: %s" % row
	return _problems(w)


## Tier 2's hour: a villager takes the household's rod from the store, and two hours at the water
## leave more over toward the next round with it (a round is 90 minutes plain, x0.75, x0.6).
func the_hourly_tier_fishes_with_a_rod() -> String:
	var counts := []
	var ahead := []
	for rod in ["", "stone_rod", "iron_rod"]:
		var w := _world()
		var hale = _who(w, "Hale")
		var area := Places.area(w, "homestead")
		var store = Places.store(w, defs, hale, area)
		for s in hale.inventory.duplicate():
			if Tools.takes_slot(defs, String(s.item)):
				_drop(w, hale.inventory, String(s.item))
		if rod != "":
			_give(w, store.storage, rod, 1)
		var month: int = defs.config.calendar.seasons.find("summer")
		w.time = (month * int(defs.config.calendar.season_days) + 3) * Clock.DAY + 8 * Clock.HOUR
		var spot := _water_by(w, Vector2i(store.pos[0], store.pos[1]))
		_drop(w, hale.inventory, "raw_fish")
		for id in defs.ids("needs"):
			hale.needs[id] = 100.0
		for h in 2:
			Tiers._work_hour(w, defs, hale, "catch_fish", spot)
		var rounds: int = w.events.filter(func(ev): return ev.kind == "made" and hale.id in ev.who and String(ev.data.get("process", "")) == "catch_fish").size()
		ahead.append(float(hale.t2.get("work", {}).get("progress", 0.0)))
		if rod != "" and (Inventory.count(hale.inventory, rod) != 1 or Tools.held(defs, hale) != rod):
			return "Hale took the %s from the store: %s" % [rod, hale.inventory]
		counts.append(rounds)
	if counts != [1, 1, 1] or not (ahead[0] < ahead[1] and ahead[1] < ahead[2]):
		return "two hours, none / stone / iron: rounds %s, banked toward the next %s" % [counts, ahead]
	return ""


## The day step: the same hours by a mere bring more fish with a rod, more again with an iron one.
func the_day_step_fishes_with_a_rod() -> String:
	var got := []
	for rod in ["", "stone_rod", "iron_rod"]:
		var w := _world()
		var hale = _who(w, "Hale")
		for s in hale.inventory.duplicate():
			if Tools.takes_slot(defs, String(s.item)):
				_drop(w, hale.inventory, String(s.item))
		if rod != "":
			_give(w, hale.inventory, rod, 1)
		hale.skills["fishing"] = 20.0
		var month: int = defs.config.calendar.seasons.find("summer")
		w.time = (month * int(defs.config.calendar.season_days) + 3) * Clock.DAY + 8 * Clock.HOUR
		var into := []
		w.rng.seed = 11
		Chronicle._work(w, defs, hale, "catch_fish", 6.0, into, 99, {"catch_fish": 100000}, {})
		got.append(Inventory.count(into, "raw_fish"))
	if not (got[0] < got[1] and got[1] < got[2]):
		return "fish in six hours, none / stone / iron: %s" % [got]
	return ""


## A household by water with a practised fisher wants a rod (the chore board says so); with a line
## (0.87: rope, twisted from reeds), a stone and a pole about, one of them makes a stone one in the day step, into
## the store. A household with no fisher, or no water, doesn't.
const FISHING_GEAR := ["stone_rod", "iron_rod", "net"]
const FISHING_GEAR_MADE := ["make_stone_rod", "knot_net", "knot_reed_net"]

func a_fishing_household_makes_a_rod() -> String:
	var w := _world()
	var hid := "eastmere"
	var people: Array = Priorities.members(w, hid)
	if people.is_empty():
		return "Eastmere has people"
	for o in people:
		o.skills["fishing"] = 0.0
	if Tools.wants(w, defs, hid, people).any(func(x): return String(x.fam.id) == "iron_rod"):
		return "nobody there fishes: no rod wanted"
	people[0].skills["fishing"] = 12.0
	var wants := Tools.wants(w, defs, hid, people).filter(func(x): return String(x.fam.id) == "iron_rod")
	if wants.is_empty() or String(wants[0].kind) != "missing" or absf(float(wants[0].u) - Tools.U_QUICKER) > 0.001:
		return "Eastmere by its mere, with a fisher, wants a rod: %s" % [Tools.wants(w, defs, hid, people).map(func(x): return [x.fam.id, x.kind])]
	var words := Tools.want_words(defs, {"tool": "iron_rod", "kind": "missing"})
	if not words.begins_with("An iron fishing rod to make") or not words.contains("catch fish"):
		return "the chore board's words: %s" % words
	var area := Places.area(w, hid)
	var store = Places.store(w, defs, people[0], area)
	for t in ["hoe", "sickle", "axe", "pickaxe", "snare"]:   # (its other tools seen to: the rod is what's left; 0.91: a snare, its fisher being a hunter)
		_give(w, store.storage, t, 1)
	_give(w, store.storage, "rope", 2)   # 0.87: the stone rod's line is rope
	_give(w, store.storage, "stone", 2)
	_give(w, store.storage, "poles", 2)
	for o in people:
		o.skills["crafting"] = maxf(float(o.skills.get("crafting", 0.0)), 1.0)
	var job := ""
	for o in people:
		job = Tools.job(w, defs, o, area, store, "need")
		if job in FISHING_GEAR_MADE:
			break
	if not job in FISHING_GEAR_MADE:   # (1.1 hf_nets: a net is of the rods' family, quicker to a catch than a stone rod: two rope knot one)
		return "with rope, stone and a pole at home, someone makes a rod or a net: %s" % job
	Skip.begin(w, defs)
	for day in 10:   # (each looks to the household's gear once a week: Smithing.gear_day; 1.6: and its hunter has
		# a snare line to set for want of hides first, so the net came on the eighth day, not the seventh)
		Chronicle.run_days(w, defs, 1)
		if _held_in_household(w, hid, FISHING_GEAR) >= 1:
			break
	if _held_in_household(w, hid, FISHING_GEAR) < 1 or not FISHING_GEAR_MADE.any(func(p): return _made(w, null, p)):
		return "within ten days Eastmere has a rod: %s" % [w.events.filter(func(ev): return ev.kind == "made").map(func(ev): return ev.data.get("process")).slice(-12)]
	if _held_in_household(w, hid, FISHING_GEAR) != 1:
		return "one, not one a day: %d" % _held_in_household(w, hid, FISHING_GEAR)
	return _problems(w)


## A smith with only a stone rod in the household, a forge, iron and thread: an iron one is forged
## for it (the "better" want, as for the hoe).
func a_smith_forges_an_iron_rod() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var hid := "brackenford"
	var area := Places.area(w, hid)
	var store = Places.store(w, defs, orrin, area)
	var people: Array = Priorities.members(w, hid)
	for o in people:
		o.skills["fishing"] = 12.0
	if Tools.wants(w, defs, hid, people).all(func(x): return String(x.fam.id) != "iron_rod"):
		return "Brackenford fishes too (there is water about): %s" % [Tools.wants(w, defs, hid, people).map(func(x): return x.fam.id)]
	_give(w, store.storage, "stone_rod", 1)
	_give(w, store.storage, "linen_thread", 2)
	_give(w, store.storage, "iron", 2)
	_give(w, store.storage, "poles", 2)
	var better := Tools.wants(w, defs, hid, people).filter(func(x): return String(x.fam.id) == "iron_rod")
	if better.is_empty() or String(better[0].kind) != "better":
		return "a stone rod: the iron one is better: %s" % [better]
	var mine := Tools._forge_pid(w, defs, orrin, area, store, "iron_rod")
	if mine != "forge_rod":
		return "Orrin could forge the iron rod: %s" % mine
	if Tools.job(w, defs, _who(w, "Bree"), area, store, "better") == "forge_rod":
		return "Bree, untaught, can't forge it"
	for t in ["hoe", "sickle", "axe"]:   # (its other tools seen to: the rod is what's left)
		_give(w, store.storage, t, 1)
	if Tools.job(w, defs, orrin, area, store, "better") != "forge_rod":
		return "Orrin's better tool to forge is the rod: %s" % Tools.job(w, defs, orrin, area, store, "better")
	orrin.pos = Places.beside(w, defs, Smithing.forge_at(w, defs, area), orrin.pos)
	for h in 3:   # the hourly tier's tool hours (Tiers.step's arm)
		Tiers._smith_hour(w, defs, orrin, area, true)
	if not _made(w, orrin, "forge_rod") or _held_in_household(w, hid, ["iron_rod"]) != 1:
		return "Orrin forges the hook in the hourly tier: %s" % [w.events.filter(func(ev): return ev.kind == "made" and orrin.id in ev.who).map(func(ev): return ev.data.get("process"))]
	return _problems(w)


func the_help_says_so() -> String:
	var page := ""
	for key in ["gathering", "livestock", "smithing", "fighting"]:
		page += Help.text(key, defs)
	if not page.contains("quicker with an iron fishing rod or a stone fishing rod"):
		return "Gathering: fishing is quicker with a rod"
	if not page.contains("what keeps longest goes last"):   # 0.88 changed it: smoked no longer keeps longest
		return "Livestock: what a cat eats, and in what order"
	if not page.contains("fishing rod wants a line as well: reed rope for a stone one"):
		return "the tools: a rod wants a line"
	return ""


# --- 3. names -----------------------------------------------------------------------------------

## A cat with a name of its own is called by it in what is said: fed, ate from the stores, strayed
## (its name kept on the event), killed, starved.
func a_named_cat_is_called_by_its_name() -> String:
	var w := _world()
	var cat = _cat(w)
	var pc := w.pc_entity()
	var why := Livestock.give_name(w, defs, pc, cat, "Moss")
	if why != "" or cat.name != "Moss" or not cat.ai.has("named"):
		return "named: %s (%s)" % [why, cat.name]
	var fed := {"kind": "fed_animal", "who": [pc.id, cat.id], "data": {"animal": "cat", "process": "feed_cat"}, "t": w.time}
	var s := EventText.sentence(fed, w, defs)
	if not s.contains("fed Moss"):
		return "fed: %s" % s
	var ate := {"kind": "fed_itself", "who": [cat.id], "data": {"animal": "cat", "process": "feed_cat"}, "t": w.time}
	if not EventText.sentence(ate, w, defs).begins_with("Moss ate"):
		return "ate: %s" % EventText.sentence(ate, w, defs)
	var hen = Livestock.keep(w, defs, "hen", "homestead", Places.area(w, "homestead").get_center())
	var hfed := {"kind": "fed_animal", "who": [pc.id, hen.id], "data": {"animal": "hen", "process": "feed_hen"}, "t": w.time}
	if not EventText.sentence(hfed, w, defs).contains("fed a hen"):
		return "an unnamed hen is still a hen: %s" % EventText.sentence(hfed, w, defs)
	Livestock._stray(w, defs, cat)
	var ev: Dictionary = w.events.filter(func(x): return x.kind == "strayed").back()
	if String(ev.data.get("nm", "")) != "Moss" or not EventText.sentence(ev, w, defs).begins_with("Moss,"):
		return "strayed: %s %s" % [ev.data, EventText.sentence(ev, w, defs)]
	var starved := {"kind": "livestock_starved", "who": [hen.id], "data": {"animal": "hen", "place": "homestead"}, "t": w.time}
	if not EventText.sentence(starved, w, defs).begins_with("A hen of"):
		return "an unnamed hen starved as before: %s" % EventText.sentence(starved, w, defs)
	return _problems(w)


## 0.66 (playtest: "make sure cats can eat out of the storage and root cellar even if they aren't
## open to visitors"): `share_food` is for guests; the household's own cat eats from every store
## at home, opened to visitors or not: a root cellar, a storehouse and a hut, each shut.
func a_cat_eats_from_stores_shut_to_visitors() -> String:
	var w := _world()
	var cat = _cat(w)
	var area := Places.area(w, "homestead")
	_empty_food(w, area)
	var c := area.get_center()
	var built := []
	for kind in ["root_cellar", "storehouse"]:
		var at := Vector2i(-1, -1)
		for dy in range(-8, 9):
			for dx in range(-8, 9):
				var p := c + Vector2i(dx, dy)
				if at.x < 0 and area.has_point(p) and area.has_point(p + Vector2i(1, 1)) and [p, p + Vector2i(1, 0), p + Vector2i(0, 1), p + Vector2i(1, 1)].all(func(q): return w.map.walkable(q) and w.structure_at(q) == null):
					at = p
		if at.x < 0:
			return "no room for a %s at home" % kind
		built.append(w.add_structure(defs, kind, at))
	var hut = null
	for st in Places.stores(w, defs, area):
		if String(st.type) == "hut":
			hut = st
	if hut == null:
		return "no hut store at home"
	built.append(hut)
	for st in built:
		st.erase("share_food")
		if not st in Places.stores(w, defs, area):
			return "the %s is not one of home's stores" % st.type
		_give(w, st.storage, "smoked_fish", 1)
		var got := _eat_one(w, cat)
		if got == "" or Inventory.count(st.storage, "smoked_fish") != 0 or float(cat.needs.food) < 100.0:
			return "a hungry cat eats the smoked fish in the %s, shut to visitors (%s)" % [st.type, got]
	return _problems(w)
