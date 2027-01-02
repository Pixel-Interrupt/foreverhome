extends "res://tools/check_longing160.gd"
## 1.6 (builders_build, paths_for_comfort, pave_the_village, varied_table, hangings_wanted, dye_for_esteem,
## long_to_be_loved, second_craft): systems/wishes.gd, what sends people to work that was there already, in the
## bubble, by the hour, and in the day step. Each on a new made world, in the smiths' village of
## tools/check_longing160.gd (whose helpers these are). tests/test_wishes160.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_wishes160.gd [-- --only <name>]

const Wishes := preload("res://sim/systems/wishes.gd")
const Wear := preload("res://sim/systems/wear.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Dyes := preload("res://sim/systems/dyes.gd")
const Clothes := preload("res://sim/systems/clothes.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Traits := preload("res://sim/systems/traits.gd")
const Culture := preload("res://sim/systems/culture.gd")

const WISHED := [
	"a_builder_mends_what_is_worn", "a_builder_brings_what_a_plan_waits_for", "a_smith_digs_ore_when_there_is_none", "they_lay_the_paths_by_home",
	"they_pave_in_stone_who_like_it", "tired_of_the_same_they_gather_something_else", "a_bare_wall_is_hung", "what_nobody_can_make_is_bought",
	"they_dye_what_they_wear", "dressed_in_colour_when_as_warm", "who_longs_to_be_loved_is_kind", "a_gift_for_who_thinks_least_of_them", "the_next_craft_and_its_teacher",
	"in_the_bubble_they_go_and_do_it",
	"none_of_it_when_hungry", "the_player_is_moved_by_none_of_it", "the_same_after_a_reload", "a_made_world_left_alone_does_it",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in WISHED:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += int(msg != "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _goal(kind: String, with := "") -> String:
	for id in defs.ids("goals"):
		if String(defs.get_def("goals", id).kind) == kind and (with == "" or with in defs.get_def("goals", id).get("spells", [])):
			return String(id)
	return ""


## The village, its people content but for `e`, who is this short of `need` and holds `aim`:
## [world, place, e, its area].
func _wanting(need: String, aim := "", days_food := 60.0) -> Array:
	var r := _smiths(days_food)
	var w: World = r[0]
	var e = r[2]
	if e == null:
		return r
	e.ai.erase("aim")
	e.skills.erase("smithing")
	if aim != "":
		e.ai["aim"] = {"id": aim, "skill": "", "since": w.time}
	e.needs[need] = 15.0
	Longing.forget(w)
	return [w, r[1], e, Places.area(w, r[1])]


## What `e` would go after of source `src`, asked of it alone, as the hour's look has it; {} for nothing.
func _way(w: World, e, src: String, light := true) -> Dictionary:
	Longing.forget(w)
	Priorities.forget(w)
	var c: Dictionary = Longing._look(w, defs, e, Places.home_id(w, e), light, null)
	return Longing._at(Longing.source(src)).call(String(Longing.source(src).find), w, defs, e, c)


## The option the think weighs, the others of its need put aside so that this one is what is looked at.
func _live(w: World, e, src: String) -> Dictionary:
	Longing.forget(w)
	Priorities.forget(w)
	return Longing.option(w, defs, e, true, func(_s): return false)


func _worn_down(w: World, area: Rect2i):
	for s in Places.in_area(w, area):
		if s.has("condition") and Wear.wears(defs, String(s.type)):
			s["condition"] = Wear.SOUND - 100
			return s
	for s in Places.in_area(w, area):
		if Wear.wears(defs, String(s.type)):
			s["condition"] = Wear.SOUND - 100
			return s
	return null


# --- builders_build ----------------------------------------------------------------------------

func a_builder_mends_what_is_worn() -> String:
	var r := _wanting("purpose", _goal("built"))
	var w: World = r[0]
	var e = r[2]
	w.plans.clear()
	var s = _worn_down(w, r[3])
	if s == null:
		return "nothing here wears"
	e.skills["construction"] = 6.0
	for item in ["poles", "thatch", "stone", "timber", "clay", "planks", "iron_nails"]:
		if defs.has("items", item):
			_put(w, r[1], item, 30)
	var way := _live(w, e, "build")
	print("    a hut at %d: %s" % [s.condition, way])
	if String(way.get("name", "")) != "plan_build" or not bool(way.get("mend", false)) or String(way.get("src", "")) != "build":
		return "with something worn at home, a builder goes after %s" % way
	var had := int(s.condition)
	var p0 := Purpose.goal_of(e)
	var used: float = Wishes._build_day(w, defs, _day_of(w, e, r[3]), _way(w, e, "build"), 12.0)
	if used <= 0.0:
		return "the day step did nothing of it"
	for i in 6:
		var pl = Building.get_plan(w, int(w.plans[-1].id)) if not w.plans.is_empty() else null
		if pl == null:
			break
		Chronicle._build(w, defs, e, pl, 12.0, {}, {})
	if Wear.condition(s) <= had:
		return "worked %.1f hours, and it is still at %d" % [used, Wear.condition(s)]
	if int(e.ai.get("longing", {}).get("p", 0)) <= 0:
		return "it gave their purpose nothing (%s)" % p0
	e.ai.erase("aim")
	if not _way(w, e, "build").is_empty():
		return "somebody who doesn't live for building is sent to it"
	return _ledger(w)


func a_builder_brings_what_a_plan_waits_for() -> String:
	var r := _wanting("purpose", _goal("built"))
	var w: World = r[0]
	var e = r[2]
	w.plans.clear()
	e.skills["construction"] = 10.0
	var spot := Vector2i(-1, -1)
	var area: Rect2i = r[3]
	for y in range(area.position.y, area.end.y - 3):
		for x in range(area.position.x, area.end.x - 3):
			if spot.x < 0 and Building.placement_problem(w, defs, "hut", Vector2i(x, y)) == "":
				spot = Vector2i(x, y)
	if spot.x < 0:
		return "no room for a hut"
	if Priorities.plan(w, defs, e, "hut") != "" or w.plans.is_empty():
		return "no plan could be laid"
	var pl: Dictionary = w.plans[-1]
	for item in Building.missing(defs, pl):
		_put(w, r[1], String(item), 40)
	var way := _way(w, e, "build")
	if String(way.get("goal", "")) != "supply_plan" or int(way.plan) != int(pl.id):
		return "with a plan at home short of its makings: %s" % way
	for m in Building.missing(defs, pl):
		pl.delivered[m] = int(pl.delivered.get(m, 0)) + int(Building.missing(defs, pl)[m]) if pl.has("delivered") else 0
	var way2 := _way(w, e, "build")
	print("    short: %s; with them there: %s" % [way, way2])
	if pl.has("delivered") and String(way2.get("goal", "")) != "build":
		return "with its makings there: %s" % way2
	return ""


func a_smith_digs_ore_when_there_is_none() -> String:
	var r := _smiths()
	var w: World = r[0]
	var e = r[2]
	var area := Places.area(w, r[1])
	e.needs["purpose"] = 15.0
	e.skills["smithing"] = 15.0
	for st in Places.stores(w, defs, area):
		for sk in st.storage.duplicate():
			if String(sk.item) in ["iron", "iron_ore", "steel", "bog_iron"]:
				w.ledger_change(sk.item, -int(sk.qty))
				st.storage.erase(sk)
	Priorities.forget(w)
	Longing.forget(w)
	var ore := ""
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("kind", "")) == "gather" and d.outputs.any(func(o): return String(o.item) == "iron_ore"):
			ore = String(pid)
	var supply := {ore: 6}
	var c: Dictionary = Longing._look(w, defs, e, r[1], true, supply)
	c.supply = supply
	c.have.erase("iron")
	c.have.erase("iron_ore")
	var way: Dictionary = Longing._goal_craft(w, defs, e, c)
	if way.is_empty():
		return "no iron, no ore, and ore in the ground: nothing to forge"
	var step: Array = Selling.step_toward(w, defs, e, String(way.p), c.have, supply, area)
	print("    to make %s: %s first" % [way.p, step])
	if step.is_empty() or String(step[0]) != ore or not bool(step[1]):
		return "the first step to %s is %s, not the ore" % [way.p, step]
	var none: Array = Selling.step_toward(w, defs, e, String(way.p), c.have, {}, area)
	return "with no ore in reach the step is still %s" % [none] if not none.is_empty() else ""


# --- paths_for_comfort, pave_the_village ---------------------------------------------------------

func _bare_ways(w: World, pid: String) -> void:
	for p in Paths.network(w, defs, pid):
		Paths.set_kind(w, defs, p, "")
	_paved(w, pid, 0)


func _paved(w: World, pid: String, n: int) -> void:
	Culture._st(w.entities[int(w.place_ids[pid])])["pv"] = n


func they_lay_the_paths_by_home() -> String:
	var r := _wanting("comfort")
	var w: World = r[0]
	var e = r[2]
	_bare_ways(w, r[1])
	var way := _way(w, e, "paths")
	print("    %s" % way)
	if String(way.get("goal", "")) != "lay_paths":
		return "with home's ways bare: %s (of %d tiles)" % [way, Paths.network(w, defs, r[1]).size()]
	if not _way(w, e, "paths", false).is_empty():
		return "laid in the dark"
	var used: float = Wishes._paths_day(w, defs, _day_of(w, e, r[3]), way, 6.0)
	var n := Paths.network(w, defs, r[1]).filter(func(p): return Paths.at(w, p) != "").size()
	if used <= 0.0 or n == 0:
		return "the day step laid %d in %.1f hours" % [n, used]
	_paved(w, r[1], 100)
	return "ways all paved, and still %s" % [_way(w, e, "paths")] if not _way(w, e, "paths").is_empty() else _ledger(w)


func they_pave_in_stone_who_like_it() -> String:
	var r := _wanting("comfort")
	var w: World = r[0]
	var e = r[2]
	var by := []
	for o in Places.members(w, r[1]):
		by.append([Wishes.likes_stone(w, defs, o), o.id])
	var liker = null
	var hater = null
	for o in w.living_people():
		if o.kind != "person" or o.id == w.pc or not Longing.moved(w, defs, o):
			continue
		var x: float = Wishes.likes_stone(w, defs, o)
		if x >= Wishes.STONE_LIKED and (liker == null or x > Wishes.likes_stone(w, defs, liker)):
			liker = o
		if x < 0.0 and hater == null:
			hater = o
	if liker == null or hater == null:
		return "nobody in the world likes stone, or nobody minds it (%s)" % [by]
	var pid := Places.home_id(w, liker)
	_bare_ways(w, pid)
	_content(liker)
	liker.needs["comfort"] = 15.0
	liker.needs["belonging"] = 15.0
	var st = Raids.store_in(w, Places.area(w, pid))
	Inventory.add(st.storage, "stone", 30)
	w.ledger_change("stone", 30)
	var way := _way(w, liker, "stone_home")
	var way2 := _way(w, liker, "stone_ways")
	print("    likes stone %.2f: %s, %s" % [Wishes.likes_stone(w, defs, liker), way, way2])
	if way.get("kind", "") != "stone_path" or way2.get("kind", "") != "stone_path":
		return "with stone in store: %s, %s" % [way, way2]
	var had := Places.count_at(w, defs, Places.area(w, pid), "stone")
	var d := Chronicle.day_of(liker, Places.area(w, pid), st, [], {}, {}, null, {"foods": [], "members": Places.members(w, pid), "target": 0.0})
	var used: float = Wishes._stone_day(w, defs, d, way, 1.0)
	var n := Paths.network(w, defs, pid).filter(func(p): return Paths.at(w, p) == "stone_path").size()
	if n == 0 or used <= 0.0 or Places.count_at(w, defs, Places.area(w, pid), "stone") >= had:
		return "the day step laid %d stones in %.1f hours" % [n, used]
	var more: int = Wishes.pave(w, defs, liker, 2)   # (by the hour)
	if more != 2:
		return "by the hour, %d of 2" % more
	for sk in Places.stores(w, defs, Places.area(w, pid)):
		for x in sk.storage.duplicate():
			if String(x.item) == "stone":
				w.ledger_change("stone", -int(x.qty))
				sk.storage.erase(x)
	Longing.forget(w)
	var c: Dictionary = Longing._look(w, defs, liker, pid, true, {"quarry_stone": 4})
	var dig: Dictionary = Wishes._stone_home(w, defs, liker, c)
	if String(dig.get("goal", "")) != "pursue_aim" or not String(dig.get("process", "")) in Selling._gatherers(defs, "stone"):
		return "with no stone at home but rock near: %s" % dig
	hater.needs["comfort"] = 15.0
	if not _way(w, hater, "stone_home").is_empty() or not _way(w, hater, "stone_ways").is_empty():
		return "somebody who dislikes stone lays it"
	return _ledger(w)


# --- varied_table --------------------------------------------------------------------------------

func tired_of_the_same_they_gather_something_else() -> String:
	var r := _wanting("comfort")
	var w: World = r[0]
	var e = r[2]
	var day := Clock.day(w.time)
	e.ai["ate"] = {"dried_berries": day}
	var foods: Array = Wishes.wild_foods(defs)
	var supply := {}
	for row in foods:
		supply[row[0]] = 5
	var look := func() -> Dictionary:
		Longing.forget(w)
		return Longing._look(w, defs, e, r[1], true, supply)
	var way: Dictionary = Wishes._other_food(w, defs, e, look.call())
	print("    of %d wild foods: %s" % [foods.size(), way])
	if String(way.get("goal", "")) != "pursue_aim" or not supply.has(way.get("process", "")):
		return "tired of dried berries: %s" % way
	var item := ""
	for row in foods:
		if row[0] == way.process:
			item = row[1]
	var used: float = Wishes._other_food_day(w, defs, _day_of(w, e, r[3], supply), way, 3.0)
	if used <= 0.0 or Places.count_at(w, defs, r[3], item) <= 0:
		return "%.1f hours brought no %s home" % [used, item]
	var next: Dictionary = Wishes._other_food(w, defs, e, look.call())
	e.ai.ate[item] = day
	for row in foods:
		e.ai.ate[row[1]] = day
	return "having eaten all there is lately, still %s" % [next] if not Wishes._other_food(w, defs, e, look.call()).is_empty() else _ledger(w)


# --- hangings_wanted -------------------------------------------------------------------------------

## A loom and a vat at `pid`, and the dyes and the yarn for them.
func _weavers(w: World, pid: String) -> String:
	for type in ["loom", "dye_vat"]:
		var area := Places.area(w, pid)
		var at := Vector2i(-1, -1)
		for y in range(area.position.y, area.end.y - 2):
			for x in range(area.position.x, area.end.x - 2):
				if at.x < 0 and Building.placement_problem(w, defs, type, Vector2i(x, y)) == "":
					at = Vector2i(x, y)
		if at.x < 0:
			return "no room for a %s" % type
		w.add_structure(defs, type, at)
	for item in ["yarn", "woad", "madder", "weld", "water"]:
		_put(w, pid, item, 12)
	Priorities.forget(w)
	return ""


func _to_bed(w: World, e, area: Rect2i) -> Dictionary:
	for s in Places.in_area(w, area):
		if Places.dwelling(defs, s):
			e.bed = Vector2i(s.pos[0], s.pos[1])
			s.erase("hung")
			return s
	return {}


func a_bare_wall_is_hung() -> String:
	var r := _wanting("comfort")
	var w: World = r[0]
	var e = r[2]
	var no := _weavers(w, r[1])
	if no != "":
		return no
	var hut: Dictionary = _to_bed(w, e, r[3])
	e.skills["crafting"] = 8.0
	for o in Places.members(w, r[1]):
		if o != e:
			o.skills["crafting"] = 0.0
	var way := _way(w, e, "hanging")
	print("    %s" % way)
	if String(way.get("p", "")) != "weave_hanging":
		return "a weaver under a bare wall: %s" % way
	var used: float = Selling.make(w, defs, _day_of(w, e, r[3]), "weave_hanging", 4.01)
	if Places.count_at(w, defs, r[3], Dyes.HANGING) != 1:
		return "the day step wove %d in %.1f hours" % [Places.count_at(w, defs, r[3], Dyes.HANGING), used]
	if not _way(w, e, "hanging").is_empty():
		return "one waits to be hung, and another is begun"
	hut["hung"] = 1
	for st in Places.stores(w, defs, r[3]):
		if Inventory.count(st.storage, Dyes.HANGING) > 0:
			Inventory.take(st.storage, Dyes.HANGING, 1)
			w.ledger_change(Dyes.HANGING, -1)
	if not _way(w, e, "hanging").is_empty():
		return "it hangs, and another is begun"
	# a housemate who can't weave asks the one who can
	var o = Places.members(w, r[1]).filter(func(m): return m != e and m.id != w.pc)[0]
	hut.erase("hung")
	o.bed = e.bed
	_content(e)
	e.needs["esteem"] = 15.0
	o.needs["comfort"] = 15.0
	var asked := _way(w, e, "asked")
	if String(asked.get("p", "")) != "weave_hanging":
		return "asked by a housemate, the weaver: %s" % asked
	if String(_way(w, e, "order").get("p", "")) != "weave_hanging":
		return "asked by a housemate, the weaver doesn't take the order"
	return _ledger(w)


func what_nobody_can_make_is_bought() -> String:
	var r := _wanting("comfort")
	var w: World = r[0]
	var e = r[2]
	_to_bed(w, e, r[3])
	for o in Places.members(w, r[1]):
		o.skills["crafting"] = 0.0
	var want: Dictionary = Wishes.to_buy(w, defs, r[1])
	print("    %s: %s" % [r[1], want])
	if String(want.get("item", "")) != Dyes.HANGING:
		return "a bare wall and no weaver: %s" % want
	if not Rounds.wants_item(defs, want, Dyes.HANGING) or Rounds.wants_item(defs, want, "stone"):
		return "the trader looks for the wrong thing"
	if Rounds.want_words(defs, "wish", Dyes.HANGING) == "" or Rounds.want_words(defs, "wish", Wishes.DYED) == "" or Rounds.want_words(defs, "wish", Wishes.FOOD) == "":
		return "no words for it"
	var from := String(_smiths()[3])
	var other := ""
	for m in Rounds.markets(w, defs):
		if String(m.id) != String(r[1]) and Raids.store_in(w, Places.area(w, String(m.id))) != null and not Places.members(w, String(m.id)).is_empty():
			other = String(m.id)
			break
	var had: float = Rounds.spare_of(w, defs, other, want)
	_put(w, other, Dyes.HANGING, 2)
	if Rounds.spare_of(w, defs, other, want) != had + 2.0:
		return "%s has two and could spare %.0f (%s)" % [other, Rounds.spare_of(w, defs, other, want), from]
	if Rounds.target({"id": r[1], "mid": Vector2.ZERO, "want": want}, "wish", [{"id": other, "mid": Vector2(5, 5), "spare": 2.0}]) != other:
		return "nobody would go there for it"
	if int(Rounds._allow(w, defs, other, want).get(Dyes.HANGING, 0)) != int(had) + 2:
		return "%s wouldn't part with them: %s" % [other, Rounds._allow(w, defs, other, want)]
	_content(e)
	return "content, and still wants %s" % [Wishes.to_buy(w, defs, r[1])] if not Wishes.to_buy(w, defs, r[1]).is_empty() else _ledger(w)


# --- dye_for_esteem --------------------------------------------------------------------------------

func _wears(w: World, e, item: String) -> void:
	for st in e.inventory.duplicate():
		if String(defs.get_def("items", String(st.item)).get("slot", "")) != "":
			w.ledger_change(st.item, -int(st.qty))
			e.inventory.erase(st)
	Inventory.add(e.inventory, item, 1)
	w.ledger_change(item, 1)


func they_dye_what_they_wear() -> String:
	var r := _wanting("esteem")
	var w: World = r[0]
	var e = r[2]
	var no := _weavers(w, r[1])
	if no != "":
		return no
	e.skills["crafting"] = 8.0
	_wears(w, e, "wool_tunic")
	var way := _way(w, e, "dye")
	print("    %s" % way)
	if String(way.get("p", "")) == "" or not Dyes.is_dyed(defs, String(defs.get_def("processes", way.p).outputs[0].item)):
		return "in undyed wool, by the vat: %s" % way
	var used: float = Selling.make(w, defs, _day_of(w, e, r[3]), String(way.p), 8.0)
	Wishes._dye_after(w, defs, _day_of(w, e, r[3]))
	var shown: Dictionary = Dyes.worn_colours(defs, e) if Dyes.worn_colours(defs, e) is Dictionary else {"n": Dyes.worn_colours(defs, e)}
	if shown.is_empty() or used <= 0.0:
		return "after %.1f hours at the vat they show %s" % [used, shown]
	return _ledger(w)


func dressed_in_colour_when_as_warm() -> String:
	var r := _wanting("esteem")
	var w: World = r[0]
	var e = r[2]
	_wears(w, e, "wool_tunic")
	var in_store := func(item: String) -> bool:
		return not Clothes.better_in(defs, e, {"storage": [{"item": item, "qty": 1, "spoil": 0.0}]}).is_empty()
	if not in_store.call("blue_wool_tunic"):
		return "a blue tunic as warm is left in the store"
	if in_store.call("blue_peasant_clothes"):
		return "a colder one is put on for its colour"
	if in_store.call("wool_tunic"):
		return "another undyed one is put on for nothing"
	e.needs["esteem"] = 100.0
	return "content, they dress up all the same" if in_store.call("blue_wool_tunic") else ""


# --- long_to_be_loved ------------------------------------------------------------------------------

func who_longs_to_be_loved_is_kind() -> String:
	var r := _wanting("purpose", _goal("regard"))
	var w: World = r[0]
	var e = r[2]
	_grow(w, r[1], 5)
	var folk: Array = Places.members(w, r[1]).filter(func(o): return o != e and o.id != w.pc)
	for i in folk.size():
		w.opinions[Vector2i(folk[i].id, e.id)] = 10.0 * i - 10.0
		folk[i].tier = e.tier
	var way := _way(w, e, "be_kind")
	print("    %s" % way)
	if String(way.get("goal", "")) != "be_kind" or int(way.target) != int(folk[0].id):
		return "the one who thinks least of them is %d: %s" % [folk[0].id, way]
	var before: float = w.opinions[Vector2i(folk[0].id, e.id)]
	for i in 3:
		way = _way(w, e, "be_kind")
		if way.is_empty() or Wishes._kind_day(w, defs, _day_of(w, e, r[3]), way, 2.0) <= 0.0:
			return "kindness %d of a day: %s" % [i + 1, way]
	if float(w.opinions[Vector2i(folk[0].id, e.id)]) <= before:
		return "it left what they think at %.1f" % before
	if not _way(w, e, "be_kind").is_empty():
		return "a fourth in a day"
	if Kindness.help_score(0.5, true) <= Kindness.help_score(0.5) or Kindness.help_score(1.0, true) != Kindness.help_score(1.0):
		return "they help no sooner"
	# by the hour, and in the bubble
	e.ai.erase("kindly")
	e.tier = 2
	for o in folk:
		o.tier = 2
	way = _way(w, e, "be_kind")
	Wishes.act_away(w, defs, e, way)
	if Wishes._kind_today(w, e) != 1:
		return "nothing by the hour"
	return _ledger(w)


func a_gift_for_who_thinks_least_of_them() -> String:
	var r := _wanting("purpose", _goal("regard"))
	var w: World = r[0]
	var e = r[2]
	_grow(w, r[1], 4)
	var o = Places.members(w, r[1]).filter(func(m): return m != e and m.id != w.pc)[0]
	for m in Places.members(w, r[1]):
		w.opinions[Vector2i(m.id, e.id)] = 30.0
	w.opinions[Vector2i(o.id, e.id)] = 0.0
	_wears(w, o, "peasant_clothes")
	_put(w, r[1], "wool_tunic", 12)
	e.tier = 2
	o.tier = 2
	var way := _way(w, e, "be_kind")
	print("    %s" % way)
	if String(way.get("item", "")) != "wool_tunic" or int(way.target) != o.id:
		return "with tunics to spare and one of them in thin clothes: %s" % way
	var n := Inventory.count(o.inventory, "wool_tunic")
	Wishes._kind_day(w, defs, _day_of(w, e, r[3]), way, 2.0)
	if Inventory.count(o.inventory, "wool_tunic") != n + 1 or float(w.opinions[Vector2i(o.id, e.id)]) <= 0.0:
		return "no gift reached them"
	w.opinions[Vector2i(o.id, e.id)] = -60.0
	if Wishes.present(w, defs, e, o, r[3]) != "":
		return "a gift for somebody who would refuse it"
	return _ledger(w)


# --- second_craft ----------------------------------------------------------------------------------

func the_next_craft_and_its_teacher() -> String:
	var r := _wanting("purpose", _goal("skills_at"))
	var w: World = r[0]
	var e = r[2]
	var lv := float(defs.get_def("goals", _goal("skills_at")).level)
	e.skills = {"foraging": lv + 1.0, "crafting": 20.0, "cooking": 3.0}
	e.ai.erase("lean")
	var next: Array = Wishes.next_skills(defs, e)
	if next.is_empty() or "foraging" in next or next[0] != "crafting":
		return "with foraging mastered the next is %s" % [next.slice(0, 4)]
	_put(w, r[1], "poles", 30)
	_put(w, r[1], "thatch", 30)
	var way := _way(w, e, "next_craft")
	print("    then %s: %s" % [next.slice(0, 4), way])
	if way.is_empty() or not String(way.get("skill", "")) in next.slice(0, 4):
		return "nothing to do about it"
	Longing.gave(defs, e, String(way.skill), 2.0)
	if int(e.ai.longing.p) < 200:
		return "work at it gives their purpose %d" % int(e.ai.longing.p)
	# one that has to be taught is asked for before any other lesson
	e.skills = {"foraging": lv + 1.0}
	for sk in defs.ids("skills"):
		if not bool(defs.get_def("skills", sk).get("taught_gated", false)):
			e.skills[sk] = lv + 1.0
	var gated: String = Wishes.to_be_taught(defs, e)
	if gated == "" or Fellowship.wanted(w, defs, e)[0] != gated:
		return "to be taught '%s', but asks for %s" % [gated, Fellowship.wanted(w, defs, e)]
	# a healer's spells: they go to somebody who knows one
	e.ai["aim"] = {"id": _goal("spells_of", "mend"), "skill": "", "since": w.time}
	e.skills["magic"] = 5.0
	e.spells = ["keep"]
	var t = Places.members(w, r[1]).filter(func(m): return m != e and m.id != w.pc)[0]
	for o in w.living_people():
		if o != e:
			o.spells = []
	if Traits.teacher_to_seek(w, defs, e) != null:
		return "they seek a teacher and nobody knows the spell"
	t.spells = ["mend"]
	t.skills["magic"] = 10.0
	t.ai.erase("asked_magic")
	if Wishes.spells_wanted(defs, e).is_empty():
		return "a healer wants no spells"
	var got = Traits.teacher_to_seek(w, defs, e)
	print("    to be taught %s; the spells %s from %s" % [gated, Wishes.spells_wanted(defs, e), got.id if got != null else null])
	return "" if got == t else "nobody to teach them"


# --- the rules ---------------------------------------------------------------------------------------

## Beside the player: `e` at `way` (a `find`'s answer), a think a time, till `done`; the game hours it took, -1 for never.
func _played(w: World, e, way: Callable, done: Callable, hours := 8) -> float:
	w.pc_entity().pos = e.pos
	Tiers.update(w, defs)
	for i in hours * 12:
		if done.call():
			return i / 12.0
		e.ai["next_think"] = w.time + Clock.DAY
		e.ai["idle_until"] = w.time + Clock.DAY
		if e.action == null:
			var now: Dictionary = way.call()
			if now.is_empty():
				return -1.0
			var goal: Dictionary = now.duplicate()
			goal["name"] = String(now.goal)
			e.ai["goal"] = goal.name
			AI.act(w, defs, e, goal)
		Sim.run(w, defs, 5 * 60)
	return -1.0


func in_the_bubble_they_go_and_do_it() -> String:
	var r := _wanting("comfort")
	var w: World = r[0]
	var e = r[2]
	_grow(w, r[1], 4)
	_bare_ways(w, r[1])
	_put(w, r[1], "stone", 20)
	var laid := func() -> bool: return Paths.network(w, defs, r[1]).any(func(p): return Paths.at(w, p) != "")
	var took := _played(w, e, func(): return _way(w, e, "paths"), laid)
	if took < 0.0:
		return "no path was laid in eight hours: %s, at %s" % [_way(w, e, "paths"), e.pos]
	e.ai["aim"] = {"id": _goal("regard"), "skill": "", "since": w.time}
	_put(w, r[1], "wool_tunic", 12)
	for o in Places.members(w, r[1]):
		w.opinions[Vector2i(o.id, e.id)] = 30.0
		if o != e:
			_wears(w, o, "peasant_clothes")
	var least = Places.members(w, r[1]).filter(func(m): return m != e and m.id != w.pc)[0]
	w.opinions[Vector2i(least.id, e.id)] = 0.0
	while w.time % Clock.DAY < 8 * Clock.HOUR or w.time % Clock.DAY > 9 * Clock.HOUR:   # (the next morning)
		w.time += Clock.HOUR
	var kind := _played(w, e, func(): return _way(w, e, "be_kind"), func() -> bool: return Wishes._kind_today(w, e) > 0)
	print("    a tile laid in %.1f hours, a kindness in %.1f; %s has %d tunics" % [took, kind, least.name, Inventory.count(least.inventory, "wool_tunic")])
	if kind < 0.0:
		return "no kindness done in eight hours: %s" % _way(w, e, "be_kind")
	return _ledger(w)


func none_of_it_when_hungry() -> String:
	var r := _wanting("comfort", _goal("built"))
	var w: World = r[0]
	var e = r[2]
	_bare_ways(w, r[1])
	for need in HEART:
		e.needs[need] = 15.0
	Longing.forget(w)
	var o := _live(w, e, "")
	if o.is_empty():
		return "fed, they want for nothing"
	e.needs["food"] = 20.0   # hungry, with food in the stores: they eat
	var t := _think(w, e)
	if String(t.best.name) != "satisfy":
		return "hungry, they went to %s" % t.best
	e.needs["food"] = 100.0
	var folk: Array = Places.members(w, r[1])
	for i in range(3, folk.size()):   # a small home, short for the season
		folk[i].bed = null
	_feed(w, r[1], 2.0)
	var fed: float = Longing.fed(w, defs, r[1])
	var hungry: float = Longing.strength(1.0, 1.0, fed)
	print("    two days of food: pulled at %.3f (%.3f fed)" % [hungry, Longing.strength(1.0, 1.0, 1.0)])
	if hungry >= Longing.strength(1.0, 1.0, 1.0) * 0.75:
		return "short of food at home they are pulled as hard as ever"
	_feed(w, r[1], 0.0)
	Longing.forget(w)
	return "with no food at home, %.3f" % Longing.strength(1.0, 1.0, Longing.fed(w, defs, r[1])) if Longing.strength(1.0, 1.0, Longing.fed(w, defs, r[1])) > Longing.LOW + 0.001 else ""


func the_player_is_moved_by_none_of_it() -> String:
	var r := _wanting("comfort", _goal("regard"))
	var w: World = r[0]
	var pc = w.pc_entity()
	for need in HEART:
		pc.needs[need] = 10.0
	pc.ai["aim"] = {"id": _goal("built"), "skill": "", "since": w.time}
	if not Longing.option(w, defs, pc, true, func(_s): return false).is_empty():
		return "the player is sent to it"
	return "the player is asked for" if Wishes.coldest(w, r[2], Places.home_id(w, pc)).has(pc) else ""


## By the hour and in the bubble, saved in the middle and gone on with: the same as without the save.
func the_same_after_a_reload() -> String:
	var w := World.new()   # (the map in the data: a made world's paths are laid otherwise after a reload, in 1.5 too)
	w.found(defs, 7, UTC, true, {"founds": true})
	w._defs = defs
	w.time += 9 * Clock.HOUR - w.time % Clock.DAY + (0 if w.time % Clock.DAY <= 9 * Clock.HOUR else Clock.DAY)
	var pid := Places.home_id(w, w.pc_entity())
	for p in w.map.places:
		if Places.members(w, pid).size() < 4 and Places.members(w, String(p.id)).size() >= 4:
			pid = String(p.id)
	_feed(w, pid, 60.0)
	_bare_ways(w, pid)
	w.pc_entity().pos = Places.members(w, pid).filter(func(e): return e.id != w.pc)[0].pos
	var aims := [_goal("regard"), _goal("built"), _goal("skills_at"), _goal("regard")]
	var i := 0
	for e in Places.members(w, pid):
		if e.id == w.pc:
			continue
		for need in HEART:
			e.needs[need] = 25.0
		e.ai["aim"] = {"id": aims[i % aims.size()], "skill": "", "since": w.time}
		i += 1
	Tiers.update(w, defs)
	for h in 2:
		_leave_chores(w, pid)
		Sim.run(w, defs, Clock.HOUR)
	var w2: World = _load(w)
	w2._defs = defs
	var did := {}
	for h in 4:
		for x in [w, w2]:
			_leave_chores(x, pid)
			Sim.run(x, defs, Clock.HOUR)
		for e in Places.members(w, pid):
			did[String(e.ai.get("goal", ""))] = true
	print("    %s went after: %s; kindnesses %s" % [pid, did.keys(), Places.members(w, pid).map(func(e): return e.ai.get("kindly", {}).get("n", 0))])
	if not did.has("lay_paths") and not did.has("be_kind") and not did.has("build") and not did.has("longing"):   # (1.7: a cordial for comfort, thatch for the house they want)
		return "nobody went after any of it"
	return _diff(JSON.parse_string(_saved(w)), JSON.parse_string(_saved(w2)), "")


## The household's own chores put aside for an hour, so that what people want for themselves is seen.
func _leave_chores(w: World, pid: String) -> void:
	for e in Places.members(w, pid):
		var b: Dictionary = e.ai.get("bench", {}).duplicate()
		for k in AI.WHY_CHORE.keys() + AI.WHY_WANT.keys():
			if not k in ["build", "lay_paths", "plan_build", "supply_plan"]:
				b[k] = w.time + Clock.HOUR
		e.ai["bench"] = b


func _load(w: World) -> World:
	return Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world


## A made world, a season and a half skipped and a day as played: somebody goes after a varied table, home's ways, and
## stone, of themselves.
func a_made_world_left_alone_does_it() -> String:
	var w := World.new()
	w.found(defs, 2, UTC, true, {"map": "made"})
	w._defs = defs
	AI.why_on = true
	AI.why_who = {}
	AI.why_far = {}
	Skip.begin(w, defs)
	var seen := {}
	for i in 24:
		Chronicle.day(w, defs)
		for id in AI.why_who:
			for k in AI.why_who[id]:
				if String(k).begins_with("own:"):
					seen[String(k).substr(4)] = true
		AI.why_who = {}
		AI.why_far = {}
	Skip.finish(w, defs, 24, Places.home_id(w, w.pc_entity()))
	AI.why_on = false
	var mine: Array = seen.keys().filter(func(k): return String(Longing.source(String(k).get_slice(":", 1)).get("at", "")) == Longing.WISHES)
	mine.sort()
	print("    in 24 days: %s" % [mine])
	for k in ["comfort:other_food", "comfort:paths"]:
		if not k in mine:
			return "nobody went after %s" % k
	return "; ".join(Array(Invariants.check(w, defs)).slice(0, 3))
