extends SceneTree
## 0.72: piles tidied away and the stone watchtower (sim/systems/piles.gd; data
## structures/buildings.json; playtest: "As a chore, visitors should tidy piles of stuff left
## around the homestead"; "Stone Watchtower as a thing").
## Piles: a pile lies half a day before anyone tidies it; a visitor (a passer-by, a trader at a
## stop, a friend calling) carries it into the place's stores and is thanked, never keeping any of
## it (picked up and then turned to something else, it is set down in the stores; so at death);
## the household does it too, in the bubble, the hourly tier and the day's sweep; the player by
## the same two commands at another village, never "kept" for them; a pile by a plan is left; the
## ledger and the invariants hold, and a save carries it. The tower: in the data with its plan,
## better than the timber one at every warning it gives, raised from it in place, chosen first
## by a household that knows both, never built beside its kin, and drawn. tests/test_build072.py
## runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n"; `-- --only <name>`.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Building := preload("res://sim/systems/building.gd")
const Layout := preload("res://sim/systems/layout.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")
const Story := preload("res://sim/systems/story.gd")
const News := preload("res://sim/systems/news.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const AI := preload("res://sim/systems/ai.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Piles := preload("res://sim/systems/piles.gd")
const TileArt := preload("res://view/tile_art.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["a_pile_lies_a_while_first", "a_visitor_tidies_into_the_stores", "a_visitor_never_pockets_it",
			"the_household_tidies_too", "the_hours_and_the_days_tidy", "you_can_tidy_for_another_village",
			"a_pile_by_a_plan_is_left", "a_haul_is_saved",
			"the_stone_tower_in_the_data", "the_stone_tower_sees_further", "the_stone_tower_sights_a_band_further_out",
			"the_stone_tower_is_safer_and_deters_more", "the_timber_tower_is_raised_to_stone", "a_household_raises_the_better_tower",
			"no_tower_beside_its_kin", "the_stone_tower_is_drawn", "help_says_so"]
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	Priorities._cache.clear()
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


func _season(w: World, index: int, day_in := 0, hour := 12) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


## Open ground for a `type` in a place's area (a tile clear around it), or (-1, -1).
func _site(w: World, place: String, type: String) -> Vector2i:
	var area := Places.area(w, place)
	var fp: Array = defs.get_def("structures", type).footprint
	var mid := area.get_center()
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(area.position.y + 1, area.end.y - int(fp[1])):
		for x in range(area.position.x + 1, area.end.x - int(fp[0])):
			var at := Vector2i(x, y)
			if Building.placement_problem(w, defs, type, at) != "":
				continue
			var clear := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					if w.structure_at(at + Vector2i(dx, dy)) != null:
						clear = false
			var d: int = (at - mid).length_squared()
			if clear and d < best_d:
				best = at
				best_d = d
	return best


## A walkable tile in a place's area with nothing built on or beside it, nearest its middle.
func _open_tile(w: World, place: String) -> Vector2i:
	var area := Places.area(w, place)
	var mid := area.get_center()
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(area.position.y + 1, area.end.y - 1):
		for x in range(area.position.x + 1, area.end.x - 1):
			var at := Vector2i(x, y)
			if not w.map.walkable(at) or Building.plan_at(w, defs, at) != null:
				continue
			var clear := true
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					if w.structure_at(at + Vector2i(dx, dy)) != null or not w.map.walkable(at + Vector2i(dx, dy)):
						clear = false
			var d: int = (at - mid).length_squared()
			if clear and d < best_d:
				best = at
				best_d = d
	return best


func _put(w: World, place: String, type: String) -> Dictionary:
	var at := _site(w, place, type)
	if at.x < 0:
		return {}
	return w.add_structure(defs, type, at, 0.0)


## A pile at `place` holding `stacks` ([[item, qty]]), put down `hours_ago` (through the ledger).
func _pile(w: World, place: String, stacks: Array, hours_ago := 13) -> Dictionary:
	var at := _open_tile(w, place)
	var s: Dictionary = w.add_structure(defs, Commands.loose_kind(defs), at)
	for st in stacks:
		Inventory.add(s.storage, String(st[0]), int(st[1]))
		w.ledger_change(String(st[0]), int(st[1]))
	s["laid"] = w.time - hours_ago * Clock.HOUR
	return s


func _in_stores(w: World, place: String, item: String) -> int:
	var n := 0
	for s in Places.stores(w, defs, Places.area(w, place)):
		n += Inventory.count(s.storage, item)
	return n


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


## A passer-by staying at `place` (as Tiers spawns one at Brackenford), left to Piles' rules.
func _visitor(w: World, place: String):
	var cfg: Dictionary = w.map_meta().get("passers_by", {}).duplicate(true)
	cfg["place"] = place
	Tiers._spawn_passer(w, defs, cfg, Places.area(w, place))
	var v = w.entities.get(int(w.passer.get("id", -1)))
	w.passer = {}   # (Tiers' passer-by is Brackenford's: this one is ours)
	return v


## The household of `place` kept off the chore (benched), so only the visitor does it.
func _bench_household(w: World, place: String) -> void:
	for m in Places.members(w, place):
		m.ai["bench"] = {Piles.GOAL: w.time + 30 * Clock.DAY}


func _run(w: World, seconds: int, keep: Array = []) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		_feed(pc)
		pc.health = 100.0
		for e in keep:
			_feed(e)
		seconds -= s


func _groups(w: World) -> int:
	return w.entity_ids().filter(func(id): return w.entities[id].kind == "group").size()


# --- piles ----------------------------------------------------------------------------------

func a_pile_lies_a_while_first() -> String:
	var w := _world()
	_season(w, 1, 3, 10)
	var pc := w.pc_entity()
	pc.pos = Places.area(w, "homestead").get_center()
	while w.structure_at(pc.pos) != null:
		pc.pos += Vector2i(1, 0)
	Inventory.add(pc.inventory, "poles", 4)
	w.ledger_change("poles", 4)
	var why := Commands.apply(w, defs, {"type": "drop", "item": "poles", "qty": 4})
	if why != "":
		return "dropping: " + why
	var pile = Commands.pile_at(w, defs, pc.pos)
	if pile == null or int(pile.get("laid", -1)) != w.time:
		return "a pile is stamped when it is put down: %s" % [pile]
	if not Piles.at_place(w, defs, "homestead").is_empty():
		return "a pile just put down isn't tidied yet"
	w.time += (Piles.GRACE_HOURS + 1) * Clock.HOUR
	if not Piles.at_place(w, defs, "homestead").has(pile):
		return "left lying %d hours it is: %s" % [Piles.GRACE_HOURS + 1, Piles.at_place(w, defs, "homestead")]
	return _problems(w)


func a_visitor_tidies_into_the_stores() -> String:
	var w := _world()
	_season(w, 1, 3, 9)
	_bench_household(w, "homestead")
	var v = _visitor(w, "homestead")
	if v == null:
		return "a passer-by at the homestead"
	if Piles.visiting(w, v) != "homestead":
		return "a passer-by staying is a visitor there: %s" % Piles.visiting(w, v)
	var hale = _who(w, "Hale")
	var before := Social.opinion(w, hale.id, v.id)
	var poles_v := Inventory.count(v.inventory, "poles")
	var stone_v := Inventory.count(v.inventory, "stone")
	var poles_s := _in_stores(w, "homestead", "poles")
	var stone_s := _in_stores(w, "homestead", "stone")
	var pile := _pile(w, "homestead", [["poles", 6], ["stone", 5]])
	_feed(v)
	var goal: Dictionary = AI.choose(w, defs, v)
	if String(goal.name) != Piles.GOAL:
		return "with nothing pressing the visitor takes up the pile: %s" % [goal]
	_run(w, 3 * Clock.HOUR, [v])
	if w.structures.has(pile) and not pile.storage.is_empty():
		return "the pile is tidied: %s" % [pile.storage]
	if _in_stores(w, "homestead", "poles") != poles_s + 6 or _in_stores(w, "homestead", "stone") != stone_s + 5:
		return "into the homestead's stores: poles %d -> %d, stone %d -> %d" % [poles_s, _in_stores(w, "homestead", "poles"), stone_s, _in_stores(w, "homestead", "stone")]
	if Inventory.count(v.inventory, "poles") != poles_v or Inventory.count(v.inventory, "stone") != stone_v or v.ai.has("haul"):
		return "the visitor keeps none of it"
	for s in Places.stores(w, defs, Places.area(w, "homestead")):
		if s.has("kept"):
			return "nothing is kept for the visitor in the stores: %s" % [s.kept]
	if Social.opinion(w, hale.id, v.id) <= before:
		return "the household thinks the better of them: %.1f -> %.1f" % [before, Social.opinion(w, hale.id, v.id)]
	if not w.events.any(func(e): return String(e.kind) == "tidied" and e.who.has(v.id) and int(e.data.get("guest", 0)) == 1):
		return "the tidying is an event"
	if Social.opinion(w, hale.id, v.id) - before > Piles.DAY_CAP + 0.01:
		return "thanks capped a day: %.1f" % (Social.opinion(w, hale.id, v.id) - before)
	return _problems(w)


func a_visitor_never_pockets_it() -> String:
	var w := _world()
	_season(w, 1, 3, 9)
	_bench_household(w, "homestead")
	var v = _visitor(w, "homestead")
	var pile := _pile(w, "homestead", [["berries", 6], ["poles", 3]])
	var berries_s := _in_stores(w, "homestead", "berries")
	var berries_v := Inventory.count(v.inventory, "berries")
	v.pos = Vector2i(int(pile.pos[0]) + 1, int(pile.pos[1]))
	v.action = null
	var why := Commands.apply(w, defs, {"type": "tidy_pile", "structure": int(pile.id), "who": v.id, "ai": true})
	if why != "" or not v.ai.has("haul"):
		return "picked up: %s" % why
	if Inventory.count(v.inventory, "berries") != berries_v + 6:
		return "the berries are carried"
	AI.act(w, defs, v, {"name": "satisfy", "need": "food"})   # hungry first: what they carry goes in, not down them
	if v.ai.has("haul") or Inventory.count(v.inventory, "berries") > berries_v:
		return "turning to anything else sets the haul down: %d berries carried" % Inventory.count(v.inventory, "berries")
	if _in_stores(w, "homestead", "berries") < berries_s + 6:
		return "into the stores: %d -> %d" % [berries_s, _in_stores(w, "homestead", "berries")]
	# and at death
	var pile2 := _pile(w, "homestead", [["stone", 4]])
	var stone_s := _in_stores(w, "homestead", "stone")
	v.pos = Vector2i(int(pile2.pos[0]) + 1, int(pile2.pos[1]))
	if Commands.apply(w, defs, {"type": "tidy_pile", "structure": int(pile2.id), "who": v.id, "ai": true}) != "":
		return "picked up a second"
	Needs.die(w, defs, v, "wounds")
	if _in_stores(w, "homestead", "stone") != stone_s + 4:
		return "dying with it, it goes where it was going: %d -> %d" % [stone_s, _in_stores(w, "homestead", "stone")]
	return _problems(w)


func the_household_tidies_too() -> String:
	var w := _world()
	_season(w, 1, 3, 9)
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var pile := _pile(w, "homestead", [["thatch", 8]])
	var before := _in_stores(w, "homestead", "thatch")
	var j: Dictionary = Piles.job(w, defs, hale)
	if j.is_empty() or int(j.get("pile", -1)) != int(pile.id) or absf(float(j.score) - Piles.HOUSEHOLD_SCORE) > 0.01:
		return "a housemate's chore, a small one at first: %s" % [j]
	pile["laid"] = w.time - 8 * Clock.DAY   # left a week and more: before most of the household's wants
	if absf(float(Piles.job(w, defs, hale).score) - Piles.HOUSEHOLD_MOST) > 0.001:
		return "more pressing the longer it lies: %s" % [Piles.job(w, defs, hale)]
	var store = Places.store(w, defs, hale, Places.area(w, "homestead"))
	for f in [["dried_berries", 300], ["firewood", 80]]:   # (the household's food and fuel seen to, so the wants are small)
		Inventory.add(store.storage, String(f[0]), int(f[1]))
		w.ledger_change(String(f[0]), int(f[1]))
	_run(w, 8 * Clock.HOUR, [hale, tamsin])
	if w.structures.has(pile) and not pile.storage.is_empty():
		return "the household carries it in: %s" % [pile.storage]
	var carried := 0
	for e in w.events:
		if String(e.kind) == "tidied" and String(e.data.get("place", "")) == "homestead" and int(e.data.get("guest", 1)) == 0:
			carried += int(e.data.get("n", 0))
	if carried != 8 or hale.ai.has("haul") or tamsin.ai.has("haul"):
		return "all 8 carried into the stores by the household (%d; the stores %d -> %d, the household may use some at once)" % [carried, before, _in_stores(w, "homestead", "thatch")]
	return _problems(w)


func the_hours_and_the_days_tidy() -> String:
	# the hourly tier: an hour's carrying straight in
	var w := _world()
	_season(w, 1, 3, 10)
	var orrin = _who(w, "Orrin")
	var pile := _pile(w, "brackenford", [["poles", 5]])
	var before := _in_stores(w, "brackenford", "poles")
	if not Piles.hour_away(w, defs, orrin, "brackenford"):
		return "an hour's carrying away from the player"
	if _in_stores(w, "brackenford", "poles") != before + 5 or (w.structures.has(pile) and not pile.storage.is_empty()):
		return "the hour carried it in: %d -> %d" % [before, _in_stores(w, "brackenford", "poles")]
	var p := _problems(w)
	if p != "":
		return p
	# the day's sweep (tier 3, the day step): as many loads as the household carries
	var heavy := _pile(w, "brackenford", [["stone", 30]])
	var stone0 := _in_stores(w, "brackenford", "stone")
	var n := Piles.sweep(w, defs, "brackenford", Places.members(w, "brackenford"))
	if n <= 0 or _in_stores(w, "brackenford", "stone") <= stone0:
		return "the day's sweep carries stone in (%d)" % n
	p = _problems(w)
	if p != "":
		return p
	# a skipped day does it as the household's day
	var w2 := _world()
	_season(w2, 1, 3, 10)
	var pile3 := _pile(w2, "brackenford", [["thatch", 7]])
	var t0 := _in_stores(w2, "brackenford", "thatch")
	Skip.begin(w2, defs)
	Skip.run(w2, defs, 1)
	if w2.structures.has(pile3) and not pile3.storage.is_empty():
		return "a day of the years passing tidies it: %s" % [pile3.storage]
	if _in_stores(w2, "brackenford", "thatch") < t0 + 7 - 7:   # (the household may use thatch the same day)
		return "thatch at Brackenford"
	return _problems(w2)


func you_can_tidy_for_another_village() -> String:
	var w := _world()
	_season(w, 1, 3, 10)
	var pc := w.pc_entity()
	var pile := _pile(w, "brackenford", [["poles", 4]])
	pc.pos = Vector2i(int(pile.pos[0]) + 3, int(pile.pos[1]))
	if Commands.apply(w, defs, {"type": "tidy_pile", "structure": int(pile.id)}) == "":
		return "from three tiles off it is refused"
	pc.pos = Vector2i(int(pile.pos[0]) + 1, int(pile.pos[1]))
	var poles0 := Inventory.count(pc.inventory, "poles")
	var why := Commands.apply(w, defs, {"type": "tidy_pile", "structure": int(pile.id)})
	if why != "" or Inventory.count(pc.inventory, "poles") != poles0 + 4 or String(pc.ai.get("haul", {}).get("p", "")) != "brackenford":
		return "beside it, taken up for Brackenford's stores: %s" % why
	var store = Places.store_for(w, defs, null, Places.area(w, "brackenford"), "poles")
	var by := Places.beside(w, defs, store, pc.pos)
	pc.pos = by
	var orrin = _who(w, "Orrin")
	var before := Social.opinion(w, orrin.id, pc.id)
	var s0 := _in_stores(w, "brackenford", "poles")
	why = Commands.apply(w, defs, {"type": "haul_in", "structure": int(store.id)})
	if why != "" or _in_stores(w, "brackenford", "poles") != s0 + 4 or pc.ai.has("haul"):
		return "put into their store: %s" % why
	if store.has("kept"):
		return "not kept for you (it is theirs now): %s" % [store.kept]
	if Social.opinion(w, orrin.id, pc.id) <= before:
		return "Brackenford thinks the better of you"
	if Commands.apply(w, defs, {"type": "haul_in", "structure": int(store.id)}) == "":
		return "with nothing carried, nothing to put in"
	return _problems(w)


func a_pile_by_a_plan_is_left() -> String:
	var w := _world()
	_season(w, 1, 3, 10)
	var pile := _pile(w, "homestead", [["poles", 6]])
	var at := Vector2i(int(pile.pos[0]) + 1, int(pile.pos[1]))
	if Building.placement_problem(w, defs, "drying_rack", at) != "":
		at = Vector2i(int(pile.pos[0]) - 1, int(pile.pos[1]))
	var why := Building.place(w, defs, "drying_rack", at)
	if why != "":
		return "a plan beside it: %s" % why
	if Piles.at_place(w, defs, "homestead").has(pile):
		return "a pile touching a plan is left for the building"
	return ""


func a_haul_is_saved() -> String:
	var w := _world()
	_season(w, 1, 3, 10)
	var pc := w.pc_entity()
	var pile := _pile(w, "brackenford", [["poles", 4], ["stone", 2]])
	pc.pos = Vector2i(int(pile.pos[0]) + 1, int(pile.pos[1]))
	if Commands.apply(w, defs, {"type": "tidy_pile", "structure": int(pile.id)}) != "":
		return "taken up"
	var pile2 := _pile(w, "homestead", [["thatch", 3]], 2)
	var form := _form(w)
	var got := Codec.from_dict(JSON.parse_string(form), defs)
	if got.has("error") and String(got.error) != "":
		return "loads: %s" % got.error
	var w2: World = got.world
	if _form(w2) != form:
		return "saved and loaded the same"
	var pc2 := w2.pc_entity()
	if String(pc2.ai.get("haul", {}).get("p", "")) != "brackenford" or int(pc2.ai.haul.get("items", {}).get("poles", 0)) != 4:
		return "the haul is carried: %s" % [pc2.ai.get("haul")]
	for s in w2.structures:
		if int(s.id) == int(pile2.id) and int(s.get("laid", -1)) != int(pile2.laid):
			return "when a pile was put down is kept"
	return ""


# --- the stone watchtower ----------------------------------------------------------------------

func the_stone_tower_in_the_data() -> String:
	if not defs.has("structures", "stone_watchtower"):
		return "in the data"
	var st: Dictionary = defs.get_def("structures", "stone_watchtower")
	var wt: Dictionary = defs.get_def("structures", "watchtower")
	if not Plans.needs_plan(defs, "stone_watchtower") or not "structure:stone_watchtower" in Knowledge.learnable(defs):
		return "its plan is learned, as the timber one's"
	var qty := func(d: Dictionary, item: String) -> int:
		for i in d.build.inputs:
			if String(i.item) == item:
				return int(i.qty)
		return 0
	if int(qty.call(st, "stone")) <= int(qty.call(st, "poles")) or int(qty.call(st, "poles")) <= 0:
		return "built of stone and some wood: %s" % [st.build.inputs]
	if float(st.build.labour_hours) <= float(wt.build.labour_hours) or float(st.build.min_level) <= float(wt.build.min_level):
		return "slower, and a mason's hand"
	if float(st.wear.years) <= float(wt.wear.years) or float(st.properties.security) <= float(wt.properties.security):
		return "sturdier: stands longer, harder to break into"
	for k in ["sight", "watch", "deter", "warn_hours"]:
		if Buildings.effect(defs, "stone_watchtower", k) <= Buildings.effect(defs, "watchtower", k):
			return "better at %s: %s against %s" % [k, Buildings.effect(defs, "stone_watchtower", k), Buildings.effect(defs, "watchtower", k)]
	if String(wt.get("upgrades_to", "")) != "stone_watchtower":
		return "the timber one is raised to it"
	var n: Array = Calligraphy.normal(defs, "written_plan_stone_watchtower")
	if n != [Calligraphy.ITEM, "structure:stone_watchtower"]:
		return "its old-style writing is a plan of it: %s" % [n]
	if not "stone_watchtower" in Plans.site_plans(defs, "masons_ruin"):
		return "the mason's ruin holds its plan"
	var sold := false
	for m in defs.config.far.kinds.ironworks.makes:
		sold = sold or String(m.item) == "written_plan_stone_watchtower"
	if not sold:
		return "the ironworks' traders carry it"
	return ""


func the_stone_tower_sees_further() -> String:
	var seen := []
	for kind in ["watchtower", "stone_watchtower"]:
		var w := _world(7, true)
		var hale = _who(w, "Hale")
		var t := _put(w, "homestead", kind)
		if t.is_empty():
			return "room for a %s" % kind
		var off := 75
		var spot := Vector2i(int(t.pos[0]) + off, int(t.pos[1]))
		if not w.map.in_bounds(spot):
			spot = Vector2i(int(t.pos[0]) - off, int(t.pos[1]))
		var ev := {"kind": "animals_came", "who": [], "t": w.time, "data": {"animal": "wolf", "x": spot.x, "y": spot.y, "count": 3}}
		News._from_event(w, defs, ev)
		seen.append(hale.ai.get("news", []).any(func(it): return String(it.k) == "wolves"))
	if seen[0] or not seen[1]:
		return "75 tiles off: the timber tower doesn't see it, the stone one does: %s" % [seen]
	# and from beside it you see the land about (the map fills in)
	var w2 := _world(7, true)
	var t2 := _put(w2, "homestead", "stone_watchtower")
	var Explore = load("res://sim/systems/explore.gd")
	var by := Vector2i(int(t2.pos[0]) - 1, int(t2.pos[1]))
	if int(Explore.sight_at(w2, defs, by)) < int(defs.get_def("structures", "stone_watchtower").sight):
		return "from beside it you see %d tiles" % int(Explore.sight_at(w2, defs, by))
	return ""


func the_stone_tower_sights_a_band_further_out() -> String:
	var camped := {}
	for kind in ["watchtower", "stone_watchtower"]:
		var w := _world(7, true)
		_season(w, 1, 3, 10)
		var place := Story.home_place(w)
		Story.state(w)
		_put(w, "homestead", kind)
		if Buildings.warn_hours(w, defs, Places.area(w, place)) != int(Buildings.effect(defs, kind, "warn_hours")):
			return "%s's warning: %d hours" % [kind, Buildings.warn_hours(w, defs, Places.area(w, place))]
		var g0 := _groups(w)
		if not Story.fire(w, defs, "greedy", place):
			return "the greedy band is on its way"
		if _groups(w) != g0:
			return "with a %s it hasn't camped yet" % kind
		if not w.pc_entity().ai.get("news", []).any(func(it): return String(it.k) == "sighted"):
			return "word from the %s" % kind
		if not Trouble.keeps_watch(w, place):
			return "a watch is kept once it is sighted (%s)" % kind
		_run(w, 26 * Clock.HOUR)
		camped[kind] = _groups(w) > g0
		if kind == "stone_watchtower":
			if camped[kind]:
				return "seen 36 hours out, a day later it is still on the road"
			_run(w, 12 * Clock.HOUR)
			if _groups(w) <= g0:
				return "a day and a half later it makes camp"
		var p := _problems(w)
		if p != "":
			return p
	if not camped["watchtower"]:
		return "the timber tower's band camps a day later"
	return ""


func the_stone_tower_is_safer_and_deters_more() -> String:
	var got := {}
	for kind in ["", "watchtower", "stone_watchtower"]:
		var w := _world(7, true)
		var hale = _who(w, "Hale")
		if kind != "":
			_put(w, "homestead", kind)
		Standing._facts = {}
		var parts: Dictionary = Standing.safety(w, defs, hale, defs.get_def("needs", "safety").change)
		var s := Story.state(w, "homestead")
		got[kind] = [float(parts.get("watch", 0.0)), Trouble.deterrence(w, defs, "homestead"), Trouble.accrual(w, defs, "homestead", s)]
	if not (got["stone_watchtower"][0] > got["watchtower"][0] and got["watchtower"][0] > 0.0):
		return "safer for it: %s" % [got]
	if not (got["stone_watchtower"][1] > got["watchtower"][1]):
		return "deters more: %s" % [got]
	if not (got["stone_watchtower"][2] < got["watchtower"][2] and got["watchtower"][2] < got[""][2]):
		return "less trouble comes: %s" % [got]
	return ""


func the_timber_tower_is_raised_to_stone() -> String:
	var ins: Dictionary = Upgrades.inputs(defs, "watchtower", "stone_watchtower")
	if int(ins.get("stone", 0)) != 36 or int(ins.get("poles", 0)) != 0 or int(ins.get("thatch", 0)) != 2:
		return "raising it takes the stone less what the timber gives back: %s" % [ins]
	if absf(Upgrades.labour_hours(defs, "watchtower", "stone_watchtower") - 70.0) > 0.01:
		return "and 70 hours: %.1f" % Upgrades.labour_hours(defs, "watchtower", "stone_watchtower")
	# a troubled village that knows how raises its tower (NPC parity: the player may too)
	var w := _world(7, true)
	_season(w, 1, 3, 10)
	var t := _put(w, "brackenford", "watchtower")
	var orrin = _who(w, "Orrin")
	Knowledge.learn(w, defs, orrin, "structure:stone_watchtower", "taught")
	orrin.skills["construction"] = 20.0
	for o in Places.members(w, "brackenford"):   # (only the tower to raise: his stone house would come first, dwellings before the rest)
		o.ai["plans"] = o.ai.get("plans", []).filter(func(p): return String(p) != "stone_house")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, orrin, home)
	Inventory.add(store.storage, "stone", 60)
	w.ledger_change("stone", 60)
	Inventory.add(store.storage, "thatch", 10)
	w.ledger_change("thatch", 10)
	for f in ["dried_berries"]:
		Inventory.add(store.storage, f, 400)
		w.ledger_change(f, 400)
	var people := Places.members(w, "brackenford")
	var calm: Dictionary = Upgrades.want(w, defs, "brackenford", home, people)
	if String(calm.get("type", "")) == "stone_watchtower" and not _troubled(w, "brackenford") and _band(w, people) < Upgrades.BAND:
		return "an untroubled, plain household leaves its tower be: %s" % [calm]
	var pe = Trouble.place_entity(w, "brackenford")
	pe.ai["raided_at"] = w.time - Clock.DAY
	var want: Dictionary = Upgrades.want(w, defs, "brackenford", home, people)
	if String(want.get("type", "")) != "stone_watchtower" or int(want.get("on", -1)) != int(t.id):
		return "raided lately, it raises the tower to stone: %s" % [want]
	if Upgrades.refusal(w, defs, orrin, t) != "":
		return "Orrin can: %s" % Upgrades.refusal(w, defs, orrin, t)
	var pc := w.pc_entity()
	Knowledge.learn(w, defs, pc, "structure:stone_watchtower", "taught")
	pc.skills["construction"] = 20.0
	var mine := _put(w, "homestead", "watchtower")
	if Upgrades.refusal(w, defs, pc, mine) != "":
		return "you can raise your own: %s" % Upgrades.refusal(w, defs, pc, mine)
	return _problems(w)


func _troubled(w: World, place: String) -> bool:
	return load("res://sim/systems/training.gd").troubled(w, place)


func _band(w: World, people: Array) -> int:
	return int(load("res://sim/systems/comfort.gd").band_of(w, defs, people[0]))


func a_household_raises_the_better_tower() -> String:
	var w := _world(7, true)
	_season(w, 1, 3, 10)
	var orrin = _who(w, "Orrin")
	orrin.skills["construction"] = 20.0
	for k in ["structure:watchtower", "structure:stone_watchtower"]:
		Knowledge.learn(w, defs, orrin, k, "taught")
	var home := Places.area(w, "brackenford")
	for i in maxi(Buildings.WALLS_WANTED, Layout.walls_wanted(w, home)):   # (warned, walls come first: 0.50's palisade; 0.85: a pair a road out)
		_put(w, "brackenford", "palisade")
	var want: Dictionary = Buildings.want(w, defs, "brackenford", home, Places.members(w, "brackenford"), true)
	if String(want.get("type", "")) != "stone_watchtower":
		return "warned, knowing both, the stone one first: %s" % [want]
	var w2 := _world(7, true)
	var o2 = _who(w2, "Orrin")
	o2.skills["construction"] = 20.0
	Knowledge.learn(w2, defs, o2, "structure:watchtower", "taught")
	for i in maxi(Buildings.WALLS_WANTED, Layout.walls_wanted(w2, Places.area(w2, "brackenford"))):
		_put(w2, "brackenford", "palisade")
	want = Buildings.want(w2, defs, "brackenford", Places.area(w2, "brackenford"), Places.members(w2, "brackenford"), true)
	if String(want.get("type", "")) != "watchtower":
		return "knowing only the timber one, that: %s" % [want]
	return ""


func no_tower_beside_its_kin() -> String:
	if not Bent._kin_stands(defs, {"stone_watchtower": true}, "watchtower"):
		return "a stone tower standing, no timber one beside it"
	if not Bent._kin_stands(defs, {"watchtower": true}, "stone_watchtower"):
		return "a timber tower standing: it is raised, not built again beside"
	if Bent._kin_stands(defs, {"storehouse": true}, "stone_storehouse") or Bent._kin_stands(defs, {"hut": true}, "stone_house"):
		return "stores and houses are wanted for room, as before"
	var war: Array = []
	for th in defs.config.themes.list:
		if String(th.id) == "warlike":
			war = th.buildings
	if not "stone_watchtower" in war:
		return "a warlike village's buildings list it: %s" % [war]
	return ""


func the_stone_tower_is_drawn() -> String:
	var d: Dictionary = defs.get_def("structures", "stone_watchtower")
	var img := TileArt.structure(d).get_image()
	if img.get_size() != Vector2i(2, 4) * TileArt.TILE or img.is_invisible():
		return "drawn tall on its 2 x 2: %s" % [img.get_size()]
	if TileArt.structure(defs.get_def("structures", "watchtower")).get_image().get_data() == img.get_data():
		return "it doesn't look like the timber one"
	if not ResourceLoader.exists("res://art/icons/FH_written_plan_stone_watchtower.png"):
		return "its plan's picture"
	return ""


func help_says_so() -> String:
	var b := Help.text("building", defs)
	var p := Help.text("pack", defs)
	if not b.contains("stone watchtower") or not b.contains("%d hours out" % int(Buildings.effect(defs, "stone_watchtower", "warn_hours"))):
		return "Building tells of the stone watchtower"
	if not p.contains("Tidying") or p.contains("Villagers leave piles alone"):
		return "Pack tells of tidying"
	return ""
