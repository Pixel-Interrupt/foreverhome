extends SceneTree
## 1.3 Mercantile: the weavers (docs/MERCANTILE_130_PLAN.md pieces 6 and 7; docs/ASKS.md `dyes`,
## `hangings`, `weavers_mercantile`; sim/systems/dyes.gd):
##  - dyes: woad, madder, and weld grow wild and can be sown; the dye vat turns cloth and clothes blue,
##    red, or yellow; dyed things are worth more; worn, they show on the figure and earn a little esteem.
##  - hangings: woven at a loom, hung on a home's wall, a home more comfortable; they sell well.
##  - weavers_mercantile: the weaving village knows the dye vat and the dyeing, raises the vat, gathers
##    the plants, dyes and weaves at home, and hangs its hangings; the player by the same paths.
## tests/test_weavers130.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_weavers130.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Dyes := preload("res://sim/systems/dyes.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Textiles := preload("res://sim/systems/textiles.gd")
const Tailoring := preload("res://sim/systems/tailoring.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Building := preload("res://sim/systems/building.gd")
const Comfort := preload("res://sim/systems/comfort.gd")
const Standing := preload("res://sim/systems/standing.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const AI := preload("res://sim/systems/ai.gd")

var defs: Defs

const Quality := preload("res://sim/systems/quality.gd")
const SCENARIOS := [
	"the_dyes_in_the_data", "the_player_gathers_dye_plants_in_the_wild", "the_player_sows_woad",
	"the_dye_vat_turns_cloth_blue_red_and_yellow", "a_thing_made_over_is_one_thing", "dyed_clothes_show_and_earn_esteem",
	"a_hanging_on_the_wall_makes_a_home_comfortable", "hangings_and_dyed_goods_sell_well",
	"the_weavers_know_the_dye_vat_and_the_dyeing", "the_weavers_raise_a_dye_vat",
	"the_weavers_gather_dye_plants", "the_weavers_dye_and_weave_hangings_at_home",
	"villagers_hang_their_hangings", "a_save_keeps_the_hangings",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in SCENARIOS:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _reload(w: World) -> World:
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _ledger_problems(w: World) -> String:
	return Array(Invariants.check(w, defs)).filter(func(p): return "ledger" in String(p)).reduce(func(a, p): return a + String(p) + "; ", "")


func _who(w: World, name: String):
	for e in w.living_people():
		if e.name == name:
			return e
	return null


## The world's clock moved on to the first day of `season`.
func _to_season(w: World, season: String) -> void:
	var cal: Dictionary = defs.config.calendar
	while Clock.season(w.time, cal) != season:
		w.time += Clock.DAY


## A walkable tile beside ground with `tag`, near `from` (for the player to stand on).
func _spot(w: World, tag: String, pid: String, from: Vector2i) -> Vector2i:
	return AI._nearest_tag_spot(w, defs, from, tag, pid)


func _store(w: World, place: String):
	return Places.stores(w, defs, Places.area(w, place))[0]


## A free spot for a building of `type` near `near` (Building.placement_problem says yes).
func _site(w: World, type: String, near: Vector2i) -> Vector2i:
	for r in range(2, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := near + Vector2i(dx, dy)
				if Building.placement_problem(w, defs, type, p) == "":
					return p
	return Vector2i(-1, -1)


func _learn_all(w: World, e) -> void:
	for pid in defs.ids("processes"):
		var ps := String(pid)
		if ps.begins_with("dye_") or ps == "weave_hanging" or (ps.begins_with("sew_") and Dyes.is_dyed(defs, String(defs.get_def("processes", ps).outputs[0].item))):
			Knowledge.learn(w, defs, e, Knowledge.process_key(ps), "history")


# --- dyes -------------------------------------------------------------------------------------

## Three dye plants (woad blue, madder red, weld yellow), each a wild gathering in its seasons with
## its seed now and then, a seed, and a sowing whose crop is kept to one field; every base dyed each
## colour; dyed clothes are not sewn for warmth (Textiles, Tailoring pass them by); the weaving theme
## lists the vat and the dyed goods.
func the_dyes_in_the_data() -> String:
	var want := {"woad": "blue", "madder": "red", "weld": "yellow"}
	var plants := Dyes.plants(defs)
	if plants.size() != 3:
		return "three dye plants expected: %s" % [plants]
	for pl in plants:
		var it := String(pl[0])
		if Dyes.colour_of(defs, it) != String(want.get(it, "?")):
			return "%s should dye %s, dyes %s" % [it, want.get(it, "?"), Dyes.colour_of(defs, it)]
		var g: Dictionary = defs.get_def("processes", String(pl[1]))
		if String(g.get("requires", {}).get("terrain_tag", "")) == "" or g.get("requires", {}).get("season", []).is_empty():
			return "%s's gathering wants its ground and seasons: %s" % [it, g.get("requires", {})]
		if not g.get("finds", []).any(func(f): return String(f.item) == it + "_seed"):
			return "%s's gathering should now and then bring a seed" % it
		var sown := ""
		for pid in Farming.sow_processes(defs):
			if String(defs.get_def("processes", pid).get("plants", "")) == it:
				sown = String(pid)
		if sown == "" or int(defs.get_def("crops", it).get("max_fields", 0)) != 1:
			return "%s should be sown, on one field at most" % it
		if Dyes.is_dyed(defs, it):
			return "%s is a plant, not a dyed thing" % it
	for base in ["wool_cloth", "linen", "peasant_clothes", "wool_tunic"]:
		for c in ["blue", "red", "yellow"]:
			var id: String = c + "_" + base
			if not defs.has("items", id) or Dyes.colour_of(defs, id) != c or not Dyes.is_dyed(defs, id):
				return "%s should be in the data, dyed %s" % [id, c]
			if Textiles.garments(defs).any(func(g): return String(g[0]) == id) or Tailoring.is_fine(defs, id):
				return "%s is not sewn for warmth" % id
	var th: Dictionary = {}
	for t in Bent.ids(defs):
		if String(t) == "weaving":
			th = Bent._tdefs[t]
	if not "dye_vat" in th.get("buildings", []) or not "wall_hanging" in th.get("goods", {}).get("items", []) or not "blue_wool_cloth" in th.get("goods", {}).get("items", []):
		return "the weaving theme should list the dye vat and the dyed goods: %s" % [th]
	return ""


## Summer: weld and woad on the meadow, madder dug at the woods, by the player's own hand (Work, as anyone).
func the_player_gathers_dye_plants_in_the_wild() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_to_season(w, "summer")
	for pair in [["gather_woad", "woad", "meadow"], ["gather_weld", "weld", "meadow"], ["dig_madder", "madder", "forest"]]:
		var spot := _spot(w, String(pair[2]), String(pair[0]), pc.pos)
		if spot.x < 0:
			return "no %s ground about home" % pair[2]
		pc.pos = spot
		var why := String(Work.check(w, defs, pc, String(pair[0])).why)
		if why != "":
			return "%s refused: %s" % [pair[0], why]
		var before := Inventory.count(pc.inventory, String(pair[1]))
		Work._complete(w, defs, pc, String(pair[0]), null)
		if Inventory.count(pc.inventory, String(pair[1])) <= before:
			return "%s brought no %s" % [pair[0], pair[1]]
	_to_season(w, "winter")
	pc.pos = _spot(w, "meadow", "gather_woad", pc.pos)
	if String(Work.check(w, defs, pc, "gather_woad").why) == "":
		return "woad gathered in winter"
	return _ledger_problems(w)


## Spring: woad seed sown in a field (the player's work), a crop of woad; a household with its fill of
## woad doesn't sow it again (Textiles.sow_ok, as flax).
func the_player_sows_woad() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_to_season(w, "spring")
	var at := _site(w, "field", w.map.spawn + Vector2i(0, 3))
	if at.x < 0:
		return "no room for a field"
	var f: Dictionary = w.add_structure(defs, "field", at)
	pc.pos = Vector2i(int(f.pos[0]) + 2, int(f.pos[1]))
	_give(w, pc.inventory, "woad_seed", 4)
	var why := _go(w, {"type": "work", "process": "sow_woad"})
	if why != "":
		return "sowing woad refused: %s" % why
	Sim.run(w, defs, 2 * Clock.HOUR + 300)
	if String(Farming.crop_of(f).get("id", "")) != "woad":
		return "sowing left no woad: %s" % [Farming.crop_of(f)]
	var hale = _who(w, "Hale")
	if hale != null and Textiles.sow_ok(w, defs, hale, "woad"):
		return "a second field of woad"
	return _ledger_problems(w)


## Beside a dye vat with the recipes, cloth, the plant, and water, a round turns it blue, red, or
## yellow; without the recipe it is refused; dyed wool cloth sews into a dyed tunic.
func the_dye_vat_turns_cloth_blue_red_and_yellow() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _site(w, "dye_vat", pc.pos)
	var vat: Dictionary = w.add_structure(defs, "dye_vat", at)
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(int(vat.pos[0]), int(vat.pos[1])), Vector2i.ONE), pc.pos)
	pc.skills["crafting"] = 4.0
	_give(w, pc.inventory, "wool_cloth", 6)
	_give(w, pc.inventory, "water", 6)
	for pl in ["woad", "madder", "weld"]:
		_give(w, pc.inventory, pl, 4)
	var why0 := String(Work.check(w, defs, pc, "dye_wool_cloth_blue").why)
	if why0 == "":
		return "dyed without knowing how"
	_learn_all(w, pc)
	for c in ["blue", "red", "yellow"]:
		var pid: String = "dye_wool_cloth_" + c
		var why := String(Work.check(w, defs, pc, pid).why)
		if why != "":
			return "%s refused: %s" % [pid, why]
		Work._complete(w, defs, pc, pid, null)
		if Inventory.count(pc.inventory, c + "_wool_cloth") < 1:
			return "%s made no %s wool cloth" % [pid, c]
	_give(w, pc.inventory, "blue_wool_cloth", 1)
	var ws := String(Work.check(w, defs, pc, "sew_blue_wool_tunic").why)
	if ws != "":
		return "sewing a blue tunic refused: %s" % ws
	Work._complete(w, defs, pc, "sew_blue_wool_tunic", null)
	if Inventory.count(pc.inventory, "blue_wool_tunic") != 1:
		return "no blue tunic sewn"
	print("   without the recipe: \"%s\"" % why0)
	return _ledger_problems(w)


## A blue tunic worn: the figure's tunic is blue (Dyes.tunic_hex, read by the pictures), and esteem
## settles a little higher (upper.json per_dyed); a villager the same.
## 1.3.2 (playtest: "I dyed the wool tunic I was wearing blue... so dyeing my tunic created two new
## tunics"): a thing made over is that thing: the master's skill never keeps it and makes a second.
func a_thing_made_over_is_one_thing() -> String:
	var over := {}
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var it: String = Quality.made_over(defs, d)
		if it != "":
			over[String(pid)] = it
	for want in ["dye_wool_tunic_blue", "dye_peasant_clothes_red", "line_a_cloak", "stud_leather_jerkin"]:
		if not over.has(want):
			return "%s makes a thing over: %s" % [want, over]
	if over.has("dye_wool_cloth_blue") or over.has("sew_blue_wool_tunic"):
		return "cloth is a material, not a thing made over"
	var w := _world()
	var pc = w.pc_entity()
	for sk in ["crafting", "smithing"]:
		pc.skills[sk] = 60.0
	for pid in over:
		var d: Dictionary = defs.get_def("processes", pid)
		var out := String(d.outputs[0].item)
		for i in 40:
			pc.inventory.clear()
			for inp in d.inputs:
				Inventory.add(pc.inventory, String(inp.item), int(inp.qty), 0.0, 2 if String(inp.item) == String(over[pid]) else 0)
			pc.ai["wear"] = {String(defs.get_def("items", over[pid]).slot): [over[pid], 2]}
			Work._complete(w, defs, pc, pid, null)
			if Inventory.count(pc.inventory, over[pid]) != 0 or Inventory.count(pc.inventory, out) != 1:
				return "%s, round %d: one in, one out: %s" % [pid, i, pc.inventory]
			for st in pc.inventory:
				if String(st.item) == out and int(st.get("q", 0)) != 2:
					return "%s: a fine one comes out fine: %s" % [pid, st]
			if pc.ai.wear.values()[0] != [out, 2]:
				return "%s: what was worn is worn still: %s" % [pid, pc.ai.wear]
	return ""


func dyed_clothes_show_and_earn_esteem() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var c: Dictionary = defs.get_def("needs", "esteem").change
	var before: Dictionary = Standing.esteem(w, pc, c)
	if Dyes.tunic_hex(defs, pc) != "":
		return "a plain tunic drawn dyed"
	_give(w, pc.inventory, "blue_wool_tunic", 1)
	var after: Dictionary = Standing.esteem(w, pc, c)
	if Dyes.tunic_hex(defs, pc) != String(Dyes.COLOURS.blue):
		return "the blue tunic not shown: %s" % Dyes.tunic_hex(defs, pc)
	var rise := float(after.target) - float(before.target)
	var hopes := float(c.per_dyed) + float(c.get("per_finery", 0.0))   # (1.5: the wool's own finery too, one point: systems/finery.gd)
	if absf(rise - hopes) > 0.01:
		return "esteem rose %.2f, not %.2f" % [rise, hopes]
	var hale = _who(w, "Hale")
	for st in hale.inventory.duplicate():
		if String(defs.get_def("items", String(st.item)).get("slot", "")) == "body":
			var n := Inventory.count(hale.inventory, String(st.item))
			Inventory.take(hale.inventory, String(st.item), n)
			w.ledger_change(String(st.item), -n)
	_give(w, hale.inventory, "red_peasant_clothes", 1)
	if Dyes.tunic_hex(defs, hale) != String(Dyes.COLOURS.red) or float(Standing.esteem(w, hale, c).get("dress", 0.0)) <= 0.0:
		return "Hale's red clothes neither shown nor esteemed"
	print("   esteem %.1f -> %.1f" % [float(before.target), float(after.target)])
	return ""


## A hanging hung on the wall of Hale's hut (the player's household): whoever sleeps there is more
## comfortable; a second is refused, so is a hut of another village; the hanging leaves the pack.
func a_hanging_on_the_wall_makes_a_home_comfortable() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	if hale == null or hale.bed == null:
		return "Hale should have a bed at the homestead"
	var hut = w.structure_at(hale.bed)
	var c: Dictionary = defs.get_def("needs", "comfort").change
	var t0 := float(Comfort.parts(w, defs, hale, c).target)
	pc.pos = Places.beside(w, defs, hut, pc.pos)
	var none := _go(w, {"type": "hang", "structure": int(hut.id)})
	if none == "":
		return "hung a hanging from an empty pack"
	_give(w, pc.inventory, "wall_hanging", 2)
	var why := _go(w, {"type": "hang", "structure": int(hut.id)})
	if why != "":
		return "hanging refused: %s" % why
	if Dyes.hung(hut) != 1 or Inventory.count(pc.inventory, "wall_hanging") != 1:
		return "hung %d, %d left in the pack" % [Dyes.hung(hut), Inventory.count(pc.inventory, "wall_hanging")]
	var t1 := float(Comfort.parts(w, defs, hale, c).target)
	if absf(t1 - t0 - float(c.hanging)) > 0.01:
		return "comfort %.1f -> %.1f, not +%.1f" % [t0, t1, float(c.hanging)]
	if _go(w, {"type": "hang", "structure": int(hut.id)}) == "":
		return "a second hanging on the same wall"
	var other = null
	for s in Places.in_area(w, Places.area(w, "brackenford")):
		if Places.dwelling(defs, s):
			other = s
			break
	pc.pos = Places.beside(w, defs, other, pc.pos)
	var theirs := _go(w, {"type": "hang", "structure": int(other.id)})
	if theirs == "":
		return "hung a hanging in Brackenford's hut"
	print("   comfort %.1f -> %.1f; another's: \"%s\"" % [t0, t1, theirs])
	return _ledger_problems(w)


## Dyed cloth and clothes are worth more than plain, and a hanging more than the cloth (trade's worth);
## the weavers count them among their own goods.
func hangings_and_dyed_goods_sell_well() -> String:
	for base in ["wool_cloth", "linen", "peasant_clothes", "wool_tunic"]:
		for c in ["blue", "red", "yellow"]:
			if Trade.base_worth(defs, c + "_" + base) <= Trade.base_worth(defs, base) * 1.3:
				return "%s_%s worth %.1f against plain %.1f" % [c, base, Trade.base_worth(defs, c + "_" + base), Trade.base_worth(defs, base)]
	if Trade.base_worth(defs, "wall_hanging") <= Trade.base_worth(defs, "blue_wool_cloth"):
		return "a hanging is worth no more than dyed cloth"
	var w := _world()
	var wynn = _who(w, "Wynn")
	print("   wool cloth %.1f, blue %.1f, a hanging %.1f; to Wynn x%.2f" % [Trade.base_worth(defs, "wool_cloth"), Trade.base_worth(defs, "blue_wool_cloth"), Trade.base_worth(defs, "wall_hanging"), Bent.goods_mult(w, defs, wynn, "wall_hanging")])
	return ""


## A fresh world: Eastmere (its people know the loom) has its best crafter know the dye vat's plan and
## every dyeing and hanging recipe, and dye seed in its store; Brackenford has neither. Once only.
func the_weavers_know_the_dye_vat_and_the_dyeing() -> String:
	var w := _world()
	var wynn = _who(w, "Wynn")
	var orrin = _who(w, "Orrin")
	if wynn == null or not Knowledge.knows(w, defs, wynn, Knowledge.structure_key("dye_vat")):
		return "Wynn should know the dye vat's plan"
	for k in ["dye_wool_cloth_blue", "dye_linen_red", "weave_hanging", "sew_yellow_peasant_clothes"]:
		if not Knowledge.knows(w, defs, wynn, Knowledge.process_key(k)):
			return "Wynn should know %s" % k
	if orrin != null and Knowledge.knows(w, defs, orrin, Knowledge.structure_key("dye_vat")):
		return "Orrin (no weaver) knows the dye vat"
	var seed := Places.count_at(w, defs, Places.area(w, "eastmere"), "woad_seed")
	if seed < Dyes.SEED_KIT:
		return "Eastmere has %d woad seed" % seed
	if Places.count_at(w, defs, Places.area(w, "brackenford"), "woad_seed") > 0:
		return "Brackenford has woad seed"
	if not Dyes.populate(w, defs, false).is_empty():
		return "given the dyeing twice"
	return _ledger_problems(w)


## Eastmere's ways call for the dye vat (Bent.building_want: the weaving theme's buildings) and Wynn
## knows its plan: the village's building want names it.
func the_weavers_raise_a_dye_vat() -> String:
	var w := _world()
	var people: Array = Places.members(w, "eastmere")
	var have := {}
	for s in Places.in_area(w, Places.area(w, "eastmere")):
		have[String(s.type)] = true
	have.erase("dye_vat")
	var known := {}
	var wynn = _who(w, "Wynn")
	known["dye_vat"] = int(wynn.id)
	known["loom"] = int(wynn.id)
	have["loom"] = true
	have["workshop"] = true
	Bent.day(w, defs)
	var st: Dictionary = Bent.pushed(w, defs, "eastmere")
	var bw: Dictionary = Bent.building_want(w, defs, "eastmere", people, known, have)
	if String(bw.get("type", "")) != "dye_vat":
		return "Eastmere's ways should call for a dye vat: %s (ways %s)" % [bw, st]
	return ""


## Eastmere with a dye vat in summer and no plants: the household wants woad (Priorities `dyes`), a
## villager takes it up (the AI's job), and the day step brings plants into the stores.
func the_weavers_gather_dye_plants() -> String:
	var w := _world()
	_to_season(w, "summer")
	var home: Rect2i = Places.area(w, "eastmere")
	var at := _site(w, "dye_vat", home.get_center())
	w.add_structure(defs, "dye_vat", at)
	var wynn = _who(w, "Wynn")
	var pri: Dictionary = Priorities.of(w, defs, wynn)
	if not pri.has("dyes"):
		return "Eastmere wants no dye plants: %s" % [pri.keys()]
	var j: Dictionary = Dyes.job(w, defs, wynn, pri)
	if j.is_empty():
		return "Wynn has no dyeing job"
	var st = _store(w, "eastmere")
	var before := Places.count_at(w, defs, home, String(j.item))
	var used: float = Dyes.member_day(w, defs, wynn, home, 8.0, st.storage, 20, {}, {})
	var after := Places.count_at(w, defs, home, String(j.item))
	if used <= 0.0 or after <= before:
		return "a day's gathering brought no %s (%.1f h, %d -> %d)" % [j.item, used, before, after]
	print("   %s: %d -> %d in %.1f h" % [j.item, before, after, used])
	return _ledger_problems(w)


## Eastmere with a dye vat and a loom, yarn, wool cloth, linen, water, and the plants at home: its home
## crafts dye a length of each colour and weave a hanging (HomeCrafts, villagers_keep), days in.
func the_weavers_dye_and_weave_hangings_at_home() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "eastmere")
	w.add_structure(defs, "dye_vat", _site(w, "dye_vat", home.get_center()))
	if Places.station_in(w, defs, home, "loom") == null:
		w.add_structure(defs, "loom", _site(w, "loom", home.get_center()))
	var st = _store(w, "eastmere")
	for pair in [["yarn", 12], ["wool_cloth", 6], ["linen", 6], ["water", 12], ["woad", 12], ["madder", 12], ["weld", 12]]:
		_give(w, st.storage, String(pair[0]), int(pair[1]))
	var people: Array = Places.members(w, "eastmere")
	var made := {}
	var wants := []
	for day in 8:
		w.time += Clock.DAY
		for e in people:
			if e.id == w.pc:
				continue
			var hc: Dictionary = Priorities.of(w, defs, e).get("home_craft", {})
			if not hc.is_empty() and not String(hc.get("pid", "")) in wants:
				wants.append(String(hc.pid))
			HomeCrafts.member_day(w, defs, e, home, 6.0)
	for it in ["blue_wool_cloth", "red_wool_cloth", "yellow_wool_cloth", "wall_hanging"]:
		made[it] = Places.count_at(w, defs, home, it)
		for e in people:
			made[it] = int(made[it]) + Inventory.count(e.inventory, it)
	if int(made.wall_hanging) < 1 or int(made.blue_wool_cloth) + int(made.red_wool_cloth) + int(made.yellow_wool_cloth) < 1:
		return "Eastmere's home crafts made %s (wanted %s)" % [made, wants]
	print("   made at home: %s" % [made])
	return _ledger_problems(w)


## A hanging in Eastmere's store: at the day's turn it goes up on a dwelling of home with a bare wall.
func villagers_hang_their_hangings() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "eastmere")
	_give(w, _store(w, "eastmere").storage, "wall_hanging", 1)
	var n := Dyes.day(w, defs)
	var hung := 0
	for s in Places.in_area(w, home):
		hung += Dyes.hung(s)
	if n < 1 or hung != 1 or Places.count_at(w, defs, home, "wall_hanging") != 0:
		return "hung %d (%d on walls, %d left in store)" % [n, hung, Places.count_at(w, defs, home, "wall_hanging")]
	_give(w, _store(w, "homestead").storage, "wall_hanging", 1)
	Dyes.day(w, defs)
	if Places.count_at(w, defs, Places.area(w, "homestead"), "wall_hanging") != 1:
		return "the player's household's hanging was hung for them"
	return _ledger_problems(w)


## A hung hanging and the stamp come back the same after a reload; the form is the same.
func a_save_keeps_the_hangings() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var hut = w.structure_at(hale.bed)
	hut[Dyes.HUNG] = 1
	var w2 := _reload(w)
	var back = w2.structure_at(hale.bed)
	if back == null or Dyes.hung(back) != 1:
		return "the hanging was lost in the save"
	if not w2.entities[w2.homestead].ai.has(Dyes.STAMP):
		return "the stamp was lost"
	if _form(w) != _form(w2):
		return "the form changed on a reload"
	return ""
