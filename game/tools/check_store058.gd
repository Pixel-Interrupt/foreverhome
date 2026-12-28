extends SceneTree
## 0.58: everything in its place (playtest: "Craft-specific storage and storage priority... The
## real problem I want to solve is that I currently have to check three or four buildings to
## find something specific"; and "a specialist armoury building... Make it stone like the
## forge"). tests/test_store058.py.
##   godot --headless --path game --script res://tools/check_store058.gd -- [--playtest /abs/world5.json] [--only name ...]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const AI := preload("res://sim/systems/ai.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Args := preload("res://tools/args.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Needs := preload("res://sim/systems/needs.gd")

var defs: Defs
var playtest := ""

const DEFAULT := [
	"each_craft_store_keeps_its_own", "the_armoury_keeps_arms_by_what_they_are",
	"the_armoury_is_stone_and_its_plan_is_learned",
	"the_order_is_the_craft_then_the_store_then_the_huts", "food_stays_in_the_huts",
	"a_home_of_huts_puts_away_as_before",
	"the_smith_finds_the_forges_iron", "the_day_step_forges_from_the_forges_iron",
	"sowing_finds_the_granarys_seed", "the_day_step_puts_what_it_gathers_in_its_place",
	"a_villager_takes_a_spear_from_the_armoury", "trade_sells_from_every_store",
	"tidy_moves_a_few_things_a_day", "tidy_never_moves_hut_to_hut",
	"put_away_where_it_belongs", "put_away_keeps_what_you_wear_and_hold",
	"a_store_says_what_it_keeps", "the_board_says_where_things_are_kept",
	"a_skip_with_craft_stores_keeps_the_ledger",
	"playtest_first_days_settle_things_in",
]


func _initialize() -> void:
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names: Array = DEFAULT.duplicate()
	var raw: Array = Array(OS.get_cmdline_user_args())
	var at := raw.find("--only")
	if at >= 0:
		names = raw.slice(at + 1).filter(func(x): return not String(x).begins_with("--"))
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offers)
	return w


func _home(w: World) -> Rect2i:
	return Places.area(w, "homestead")


## A free spot at home for a structure of `type` (its footprint walkable and clear), and it built there.
func _build(w: World, type: String) -> Dictionary:
	var home := _home(w)
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1])):
		for x in range(home.position.x, home.end.x - int(fp[0])):
			var ok := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok:
				return w.add_structure(defs, type, Vector2i(x, y))
	return {}


func _give(w: World, stacks: Array, item: String, qty: int, q := 0) -> void:
	Inventory.add(stacks, item, qty, 0.0, q)
	w.ledger_change(item, qty)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _villager(w: World):
	for e in Places.members(w, "homestead"):
		if e.id != w.pc and e.alive and e.kind == "person":
			return e
	return null


func _type_of(s) -> String:
	return String(s.type) if s != null else "none"


func _season(w: World, index: int, day_in := 4, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


# --- 1. what each store keeps ------------------------------------------------------------------

func each_craft_store_keeps_its_own() -> String:
	var want := {"forge": ["iron_ore", "charcoal", "iron", "poles"], "workshop": ["wool", "flax", "poles"],
			"loom": ["yarn", "linen_thread"], "granary": ["hoe", "stone_hoe", "sickle", "stone_sickle"],
			"stone_granary": ["hoe", "sickle"], "infirmary": ["woundwort", "wound_salve", "fever_draught"]}
	for t in want:
		var k: Dictionary = Places.keeps(defs, t)
		for i in want[t]:
			if not k.has(i):
				return "%s keeps %s (it keeps %s)" % [t, i, k.keys()]
	for t in ["hut", "storehouse", "stone_house", "root_cellar"]:
		if not Places.keeps(defs, t).is_empty():
			return "%s keeps no craft's things first" % t
	var w := _world()
	var forge := _build(w, "forge")
	var granary := _build(w, "granary")
	if forge.is_empty() or granary.is_empty():
		return "room for a forge and a granary at home"
	if not forge.has("storage") or not Places.is_store(defs, forge):
		return "a forge has a store"
	if Places.accepts(defs, forge, "barley") or not Places.accepts(defs, forge, "iron_ore"):
		return "the forge takes its own things only"
	if not Places.accepts(defs, granary, "barley") or not Places.accepts(defs, granary, "hoe") or Places.accepts(defs, granary, "axe"):
		return "the granary takes its crops and the farm tools, not an axe"
	if Places.general(defs, forge) or not Places.general(defs, Places.store(w, defs, w.pc_entity(), _home(w))):
		return "a craft's store is never the home store"
	return ""


## Classified by what an item is (its blocks and tags), never a list of ids: a new weapon routes
## to the armoury without anyone listing it.
func the_armoury_keeps_arms_by_what_they_are() -> String:
	var k: Dictionary = Places.keeps(defs, "armoury")
	for i in ["club", "spear", "sling", "bow", "longbow", "iron_spear", "shield", "iron_cap", "hide_cloak", "quilted_jerkin"]:   # (0.68.1: a jerkin and a hide cloak too)
		if not k.has(i):
			return "the armoury keeps %s" % i
	for i in ["axe", "knife", "torch", "lantern", "peasant_clothes", "pickaxe"]:
		if k.has(i):
			return "the armoury doesn't keep %s (a work tool, a light or clothes)" % i
	# Any item with a weapon block that isn't a work tool or a light, any block, any armour (0.68.1: whatever its warmth):
	for id in defs.listed("items"):
		var d: Dictionary = defs.get_def("items", id)
		var arms: bool = ((d.has("weapon") or "weapon" in d.get("tags", [])) and not Tools.takes_slot(defs, id) and not d.has("light")) \
				or float(d.get("block", 0.0)) > 0.0 \
				or float(d.get("armour", 0.0)) > 0.0
		if arms != k.has(id):
			return "%s: arms %s, kept %s" % [id, arms, k.has(id)]
	return ""


func the_armoury_is_stone_and_its_plan_is_learned() -> String:
	var d: Dictionary = defs.get_def("structures", "armoury")
	if d.is_empty() or not bool(d.build.get("plan", false)):
		return "an armoury, plan-gated"
	var stone := 0
	for i in d.build.inputs:
		if String(i.item) == "stone":
			stone = int(i.qty)
	if stone < 20:
		return "built of stone like the forge (%d)" % stone
	if int(d.storage.slots) < 16:
		return "good storage (%d kinds)" % int(d.storage.slots)
	var w := _world()
	var orrin = _who(w, "Orrin")
	if orrin == null or not Plans.knows(orrin, "armoury"):
		return "Orrin knows its plan"
	if not Plans.needs_plan(defs, "armoury") or Plans.knows(w.pc_entity(), "armoury"):
		return "the player must learn it"
	if not defs.has("items", "written_plan_armoury"):
		return "a written plan"
	return ""


# --- 2. the order --------------------------------------------------------------------------

func the_order_is_the_craft_then_the_store_then_the_huts() -> String:
	var w := _world()
	var home := _home(w)
	var pc := w.pc_entity()
	var hut = Places.store(w, defs, pc, home)
	var forge := _build(w, "forge")
	var house := _build(w, "storehouse")
	var granary := _build(w, "granary")
	var armoury := _build(w, "armoury")
	if forge.is_empty() or house.is_empty() or granary.is_empty() or armoury.is_empty() or hut == null:
		return "room at home for a forge, a storehouse, a granary and an armoury"
	var cases := {"iron_ore": forge, "charcoal": forge, "spear": armoury, "shield": armoury, "iron_cap": armoury,
			"hoe": granary, "barley": granary, "barley_seed": granary, "firewood": hut, "hay": house,
			"axe": house, "coin": house, "stone": house, "water": hut}
	for item in cases:
		var got = Places.store_for(w, defs, pc, home, item)
		if got != cases[item]:
			return "%s goes to the %s (went to the %s)" % [item, cases[item].type, _type_of(got)]
	# The forge full of kinds (grades make kinds): ore overflows to the storehouse, then the huts.
	forge.storage = [{"item": "charcoal", "qty": 1, "spoil": 0.0}, {"item": "iron", "qty": 1, "spoil": 0.0}, {"item": "poles", "qty": 1, "spoil": 0.0},
			{"item": "charcoal", "qty": 1, "spoil": 0.0, "q": 1}, {"item": "iron", "qty": 1, "spoil": 0.0, "q": 1}, {"item": "poles", "qty": 1, "spoil": 0.0, "q": 1}]
	if Places.store_for(w, defs, pc, home, "iron_ore") != house:
		return "a full forge's ore goes to the storehouse (%s)" % _type_of(Places.store_for(w, defs, pc, home, "iron_ore"))
	w.structures.erase(house)
	w.index_structures(defs)
	if Places.store_for(w, defs, pc, home, "iron_ore") != hut:
		return "and with no storehouse, to the hut"
	forge.storage = []
	return ""


func food_stays_in_the_huts() -> String:
	var w := _world()
	var home := _home(w)
	var pc := w.pc_entity()
	var hut = Places.store(w, defs, pc, home)
	var house := _build(w, "storehouse")
	var cellar := _build(w, "root_cellar")
	if house.is_empty() or cellar.is_empty():
		return "room for a storehouse and a cellar"
	if Places.store_for(w, defs, pc, home, "raw_meat") != cellar or Places.store_for(w, defs, pc, home, "milk") != cellar:
		return "what won't keep to the cellar"
	if Places.store_for(w, defs, pc, home, "water") != hut:
		return "water in the hut (%s)" % _type_of(Places.store_for(w, defs, pc, home, "water"))
	if Places.store_for(w, defs, pc, home, "firewood") != hut:
		return "firewood by the hearth, in the hut"
	# The huts and the cellar full: food overflows to the storehouse, last.
	var fill: Array = defs.listed("items").filter(func(i): return not Places.larder(defs, String(i)))
	for s in Places.stores(w, defs, home):
		if Places.dwelling(defs, s) or s == cellar:
			var k := 0
			while s.storage.size() < int(defs.get_def("structures", s.type).storage.slots) and k < fill.size():
				if Inventory.count(s.storage, String(fill[k])) == 0:
					s.storage.append({"item": String(fill[k]), "qty": 1, "spoil": 0.0})
				k += 1
	var got = Places.store_for(w, defs, pc, home, "dried_meat")
	if got != house:
		return "food the huts can't hold goes to the storehouse (%s)" % _type_of(got)
	return ""


## Exactness: a home of huts alone (most villages) puts each thing where it did before 0.58.
func a_home_of_huts_puts_away_as_before() -> String:
	var w := _world()
	for place in w.map.places:
		var home: Rect2i = place.area
		var mem: Array = Places.members(w, String(place.id))
		var stores := Places.stores(w, defs, home)
		if mem.is_empty() or stores.is_empty() or stores.any(func(s): return not Places.dwelling(defs, s) or not Places.general(defs, s)):
			continue
		for e in mem:
			var first = Places.store(w, defs, e, home)
			for item in ["barley", "firewood", "iron_ore", "spear", "water", "hoe"]:
				var old = null   # 0.37's rule: the bed's store with room, else the next with room
				for s in [first] + stores.filter(func(x): return x != first):
					if s != null and Places.room_for(defs, s, item):
						old = s
						break
				if Places.store_for(w, defs, e, home, item) != old:
					return "%s at %s for %s" % [item, place.id, e.name]
	return ""


# --- 3. everything that fetches or counts reads every store ---------------------------------

func the_smith_finds_the_forges_iron() -> String:
	var w := _world()
	var bf := Places.area(w, "brackenford")
	var orrin = _who(w, "Orrin")
	var forge = Smithing.forge_at(w, defs, bf)
	if orrin == null or forge == null or not forge.has("storage"):
		return "Orrin and Brackenford's forge, with its store"
	# Every bit of iron at Brackenford moved into the forge's store.
	var n := 0
	for s in Places.stores(w, defs, bf):
		if s != forge:
			var got := Inventory.take(s.storage, "iron", 1 << 20)
			n += int(got.qty)
	_give(w, forge.storage, "iron", 3)
	var store = Places.store(w, defs, orrin, bf)
	if Inventory.count(store.storage, "iron") != 0:
		return "no iron in the hut"
	var stock: Array = Places.stock_from(w, defs, bf, store)
	if not Smithing._inputs_to_hand(defs, orrin, stock, "forge_spear"):
		return "a spear's iron is to hand (in the forge)"
	# Tier 2: an hour at the forge takes the iron from the forge's store.
	orrin.inventory = orrin.inventory.filter(func(st): return st.item != "iron")
	Places.fetch_at(w, defs, bf, "iron", 1, orrin.inventory, store)
	if Inventory.count(orrin.inventory, "iron") != 1 or Inventory.count(forge.storage, "iron") != 2:
		return "fetched from the forge's store"
	w.ledger_change("iron", -n)
	return _problems(w)


func the_day_step_forges_from_the_forges_iron() -> String:
	var w := _world()
	var bf := Places.area(w, "brackenford")
	var orrin = _who(w, "Orrin")
	var forge = Smithing.forge_at(w, defs, bf)
	var store = Places.store(w, defs, orrin, bf)
	for s in Places.stores(w, defs, bf):
		for item in ["iron", "charcoal", "firewood", "poles"]:
			var got := Inventory.take(s.storage, item, 1 << 20)
			w.ledger_change(item, -int(got.qty))
	for st in orrin.inventory.duplicate():
		if String(st.item) in ["iron", "charcoal", "firewood", "poles"]:
			var got := Inventory.take(orrin.inventory, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(got.qty))
	_give(w, forge.storage, "iron", 2)
	_give(w, forge.storage, "charcoal", 4)
	_give(w, forge.storage, "firewood", 4)   # (1.3: a forge burns firewood; charcoal is no fire's fuel)
	_give(w, forge.storage, "poles", 2)
	forge.fuel = 0.0
	var used := Smithing._forge_day(w, defs, orrin, bf, store, "forge_spear", 8.0, {}, {})
	if used <= 0.0 or Inventory.count(forge.storage, "iron") != 1:
		return "the day's forging took the forge's iron (%.1f h, %d left)" % [used, Inventory.count(forge.storage, "iron")]
	if Inventory.count(forge.storage, "firewood") >= 4 or Inventory.count(forge.storage, "charcoal") != 4:
		return "and lit the forge from its own firewood, its charcoal left (%d firewood, %d charcoal)" % [Inventory.count(forge.storage, "firewood"), Inventory.count(forge.storage, "charcoal")]
	return _problems(w)


## A bug as well as the feature: since 0.40 the day's tidy moved seed into a granary, and
## sowing looked in the hut by the bed alone, so a household with a granary sowed nothing.
func sowing_finds_the_granarys_seed() -> String:
	var w := _world()
	var home := _home(w)
	var e = _villager(w)
	var granary := _build(w, "granary")
	if e == null or granary.is_empty():
		return "a housemate and a granary"
	for s in Places.stores(w, defs, home):
		if s != granary:
			var got := Inventory.take(s.storage, "barley_seed", 1 << 20)
			w.ledger_change("barley_seed", -int(got.qty))
	e.inventory = e.inventory.filter(func(st): return st.item != "barley_seed")
	_give(w, granary.storage, "barley_seed", 12)
	var store = Places.store(w, defs, e, home)
	if Farming.has_seed(defs, e, store, "sow_barley"):
		return "(the old reading: the hut alone has none)"
	if not Farming.has_seed(defs, e, store, "sow_barley", w):
		return "the granary's seed counts"
	# The day step sows from it.
	var f := _build(w, "field")
	if f.is_empty():
		return "room for a field"
	_season(w, 0, 3, 9)
	var used := Farming.member_day(w, defs, e, home, store, 8.0)
	if Inventory.count(granary.storage, "barley_seed") >= 12 and Inventory.count(granary.storage, "turnip_seed") == 0:
		return "a field sown from the granary's seed (%.1f h, %d left)" % [used, Inventory.count(granary.storage, "barley_seed")]
	return _problems(w)


func the_day_step_puts_what_it_gathers_in_its_place() -> String:
	var w := _world()
	var home := _home(w)
	var e = _villager(w)
	var house := _build(w, "storehouse")
	if e == null or house.is_empty():
		return "a housemate and a storehouse"
	var store = Places.store(w, defs, e, home)
	var before_hut := Inventory.count(store.storage, "thatch")
	var before := Inventory.count(house.storage, "thatch")
	var used := Chronicle._work(w, defs, e, "cut_thatch", 4.0, store.storage, 20, {}, {}, home)
	if used <= 0.0:
		return "a morning's thatch"
	if Inventory.count(house.storage, "thatch") <= before or Inventory.count(store.storage, "thatch") != before_hut:
		return "into the storehouse, not the hut (%d, %d)" % [Inventory.count(house.storage, "thatch"), Inventory.count(store.storage, "thatch")]
	var wood_hut := Inventory.count(store.storage, "firewood")
	Chronicle._work(w, defs, e, "chop_firewood", 2.0, store.storage, 20, {}, {}, home)
	if Inventory.count(store.storage, "firewood") <= wood_hut:
		return "and firewood by the hearth"
	return _problems(w)


func a_villager_takes_a_spear_from_the_armoury() -> String:
	var w := _world()
	var home := _home(w)
	var e = _villager(w)
	var armoury := _build(w, "armoury")
	if e == null or armoury.is_empty():
		return "a housemate and an armoury"
	for st in e.inventory.duplicate():
		var d: Dictionary = defs.get_def("items", String(st.item))
		if d.has("weapon") or float(d.get("block", 0.0)) > 0.0:
			var got := Inventory.take(e.inventory, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(got.qty))
	for s in Places.stores(w, defs, home):
		for st in s.storage.duplicate():
			if defs.get_def("items", String(st.item)).has("weapon"):
				var got := Inventory.take(s.storage, String(st.item), int(st.qty))
				w.ledger_change(String(st.item), -int(got.qty))
	for item in ["spear", "sling", "club"]:
		_give(w, armoury.storage, item, 2)
	var want: Dictionary = Arms.want(defs, e, Places.stock_from(w, defs, home, Places.store(w, defs, e, home)))
	if want.is_empty() or String(want.pid) != "":
		return "one to take from the armoury, not one to make (%s)" % [want]
	var item := String(want.item)
	e.tier = 2
	Tiers._arm_hour(w, defs, e, home)
	if Inventory.count(e.inventory, item) != 1 or Inventory.count(armoury.storage, item) != 1:
		return "the %s taken from the armoury" % item
	# In the bubble: the walk is to the armoury.
	var e2 = null
	for o in Places.members(w, "homestead"):
		if o.id != w.pc and o.id != e.id and o.alive:
			e2 = o
	if e2 != null:
		for st in e2.inventory.duplicate():
			if defs.get_def("items", String(st.item)).has("weapon"):
				var got := Inventory.take(e2.inventory, String(st.item), int(st.qty))
				w.ledger_change(String(st.item), -int(got.qty))
		e2.tier = 1
		e2.action = null
		AI._fetch_home(w, defs, e2, home, Places.store(w, defs, e2, home), "spear", 1)
		var to = e2.action.path[-1] if e2.action != null and e2.action.type == "walk" and not e2.action.path.is_empty() else null
		if Places.touches(defs, armoury, e2.pos):
			if Inventory.count(e2.inventory, "spear") != 1:
				return "beside it, taken"
		elif to == null or not Places.touches(defs, armoury, Vector2i(int(to[0]), int(to[1]))):
			return "the walk is to the armoury (%s)" % [to]
	return _problems(w)


func trade_sells_from_every_store() -> String:
	var w := _world()
	var bf := Places.area(w, "brackenford")
	var orrin = _who(w, "Orrin")
	if orrin == null:
		return "Orrin"
	orrin.pos = bf.get_center()
	var src := Trade.sources(w, defs, orrin)
	if src.size() != 1 + Places.stores(w, defs, bf).size():
		return "his pack and every store at home (%d of %d)" % [src.size(), 1 + Places.stores(w, defs, bf).size()]
	return ""


# --- 4. the tidy ---------------------------------------------------------------------------

func tidy_moves_a_few_things_a_day() -> String:
	var w := _world()
	var home := _home(w)
	var pc := w.pc_entity()
	var hut = Places.store(w, defs, pc, home)
	var house := _build(w, "storehouse")
	var forge := _build(w, "forge")
	var granary := _build(w, "granary")
	if house.is_empty() or forge.is_empty() or granary.is_empty():
		return "room for a storehouse, a forge and a granary"
	for st in hut.storage.duplicate():   # (the hut's own things out, through the ledger: only what's put in below is moved)
		var got := Inventory.take(hut.storage, String(st.item), int(st.qty), int(st.get("q", 0)))
		w.ledger_change(String(st.item), -int(got.qty))
	for item in ["iron_ore", "charcoal", "iron", "hay", "stone", "hide", "thatch", "rabbit_pelt", "coin", "lantern"]:
		_give(w, hut.storage, item, 5)
	_give(w, hut.storage, "barley", 40)
	_give(w, hut.storage, "turnip_seed", 4)
	var moved := Buildings.tidy(w, defs, home)
	if Inventory.count(granary.storage, "barley") != 40 or Inventory.count(granary.storage, "turnip_seed") != 4:
		return "the grain and seed go at once, as since 0.40"
	if moved != 2 + Buildings.TIDY_STACKS:
		return "and a few stacks more a day: %d moved" % moved
	var days := 1
	while Buildings.tidy(w, defs, home) > 0 and days < 10:
		days += 1
	for item in ["iron_ore", "charcoal", "iron", "hide"]:   # (0.58 arms058: a greatsword is forged with a hide, so the forge keeps hides)
		if Inventory.count(forge.storage, item) != 5:
			return "%s to the forge in the end" % item
	for item in ["hay", "stone", "coin", "lantern"]:
		if Inventory.count(house.storage, item) != 5:
			return "%s to the storehouse in the end" % item
	if days > 3:
		return "settled in a few days (%d)" % days
	return ""


func tidy_never_moves_hut_to_hut() -> String:
	var w := _world()
	var home := _home(w)
	var huts := Places.stores(w, defs, home).filter(func(s): return Places.dwelling(defs, s))
	if huts.size() < 2:
		var h2 := _build(w, "hut")
		if h2.is_empty():
			return "room for a second hut"
		huts.append(h2)
	_give(w, huts[1].storage, "water", 7)
	_give(w, huts[1].storage, "firewood", 7)
	var before: Array = huts.map(func(s): return s.storage.duplicate(true))
	Buildings.tidy(w, defs, home)
	for i in huts.size():
		if JSON.stringify(huts[i].storage) != JSON.stringify(before[i]):
			return "hut %d's store unchanged with nowhere better" % i
	return ""


# --- 5. the player -------------------------------------------------------------------------

func put_away_where_it_belongs() -> String:
	var w := _world()
	var home := _home(w)
	var pc := w.pc_entity()
	var hut = Places.store(w, defs, pc, home)
	var forge := _build(w, "forge")
	var armoury := _build(w, "armoury")
	var granary := _build(w, "granary")
	if forge.is_empty() or armoury.is_empty() or granary.is_empty():
		return "room for a forge, an armoury and a granary"
	pc.pos = Places.beside(w, defs, hut, pc.pos)
	_give(w, pc.inventory, "iron_ore", 6)
	_give(w, pc.inventory, "spear", 2)
	_give(w, pc.inventory, "barley", 9)
	_give(w, pc.inventory, "water", 3)
	var why := Commands.apply(w, defs, {"type": "put_away", "who": w.pc})
	if why != "":
		return why
	# 0.61 (playtest: "Nearby stores only"): from the hut, only the stores within reach; walked
	# round the rest, each takes its own
	for s in [forge, armoury, granary]:
		if not Buildings.in_reach(defs, s, pc.pos):
			pc.pos = Places.beside(w, defs, s, pc.pos)
			why = Commands.apply(w, defs, {"type": "put_away", "who": w.pc})
			if why != "" and not "Nothing in your pack belongs" in why:
				return why
	if Inventory.count(forge.storage, "iron_ore") != 6 or Inventory.count(granary.storage, "barley") < 9:
		return "ore to the forge, barley to the granary (%s; %s)" % [forge.storage, granary.storage]
	if Inventory.count(armoury.storage, "spear") < 1:
		return "a spear to the armoury"
	if Inventory.count(pc.inventory, "water") != 0 or Inventory.count(hut.storage, "water") < 3:
		return "water in the hut"
	# Away from a store at home, it says so.
	pc.pos = home.position + Vector2i(-30, -30)
	if Commands.apply(w, defs, {"type": "put_away", "who": w.pc}) == "":
		return "only at a store at home"
	return _problems(w)


func put_away_keeps_what_you_wear_and_hold() -> String:
	var w := _world()
	var home := _home(w)
	var pc := w.pc_entity()
	var hut = Places.store(w, defs, pc, home)
	pc.pos = Places.beside(w, defs, hut, pc.pos)
	var worn: Dictionary = Needs.worn(defs, pc)
	var held := Tools.held(defs, pc)
	var melee: Dictionary = Arms.hand(defs, pc, "melee")
	Commands.apply(w, defs, {"type": "put_away", "who": w.pc})
	for slot in worn:
		if slot != "" and Inventory.count(pc.inventory, String(worn[slot])) < 1:
			return "still wearing %s" % worn[slot]
	if held != "" and Inventory.count(pc.inventory, held) < 1:
		return "still holding %s" % held
	if not melee.is_empty() and String(melee.get("item", "")) != "" and Inventory.count(pc.inventory, String(melee.item)) < 1:
		return "still holding the %s" % melee.item
	return _problems(w)


# --- 6. the words --------------------------------------------------------------------------

func a_store_says_what_it_keeps() -> String:
	var w := _world()
	var forge := _build(w, "forge")
	var armoury := _build(w, "armoury")
	var line := Buildings.keeps_line(defs, forge)
	print("  " + line)
	if not ("iron ore" in line and "charcoal" in line and "poles" in line):
		return "the forge's line names its things"
	line = Buildings.keeps_line(defs, armoury)
	print("  " + line)
	if not ("weapons" in line and "armour" in line and "shields" in line):
		return "the armoury's"
	var hut = Places.store(w, defs, w.pc_entity(), _home(w))
	if not "anything" in Buildings.keeps_line(defs, hut):
		return "a hut takes anything"
	# Storing the wrong thing at a craft's store says what it takes.
	var pc := w.pc_entity()
	pc.pos = Places.beside(w, defs, forge, pc.pos)
	_give(w, pc.inventory, "barley", 2)
	var why := Commands.apply(w, defs, {"type": "store", "who": w.pc, "item": "barley", "qty": 1, "at": int(forge.id)})
	print("  " + why)
	if not "takes only" in why:
		return "the forge refuses barley in words"
	return ""


func the_board_says_where_things_are_kept() -> String:
	var w := _world()
	var forge := _build(w, "forge")
	_give(w, forge.storage, "iron", 3)
	var rows: Array = Buildings.kept_where(w, defs, _home(w))
	if rows.size() < 2 or rows[0][0] != forge or not "iron 3" in String(rows[0][1]):
		return "the forge first, with its iron: %s" % [rows.map(func(r): return [r[0].type, r[1]])]
	var Chores = load("res://view/chores.gd")
	var out := []
	Chores.kept(w, defs, "homestead", out)
	var text := " ".join(out.map(func(r): return String(r[1])))
	print("  " + text.substr(0, 300))
	if not "Where things are kept" in text or not "Forge" in text:
		return "the chore board's section"
	return ""


# --- 7. the ledger, and the player's world ----------------------------------------------------

func a_skip_with_craft_stores_keeps_the_ledger() -> String:
	var w := _world()
	for t in ["storehouse", "forge", "workshop", "armoury", "granary", "root_cellar"]:
		if _build(w, t).is_empty():
			return "room for a %s" % t
	var home := _home(w)
	var house = null
	for s in Places.stores(w, defs, home):
		if s.type == "storehouse":
			house = s
	var Skip = load("res://sim/systems/skip.gd")
	Skip.begin(w, defs)
	Skip.run(w, defs, 8)
	var probs := _problems(w)   # (while the skip lasts: the player is in the day step)
	if probs != "":
		return probs
	var hut = Places.store(w, defs, w.pc_entity(), home)
	for st in hut.storage:
		var to = Places.store_for(w, defs, null, home, String(st.item))
		if to != null and Places.place_rank(defs, to, String(st.item)) < Places.place_rank(defs, hut, String(st.item)) - 0 and to != hut and not Places.larder(defs, String(st.item)):
			print("  (still in the hut after 8 days: %s, its place the %s)" % [st.item, to.type])
	if house == null or house.storage.is_empty():
		return "the storehouse took the household's things (it holds nothing)"
	return ""


## His world (0.56.0, day 158): two huts, a storehouse, a stone granary, a root cellar, a forge,
## a workshop, a loom and an infirmary. Two days at home: things come to their places a few a
## day, nothing is lost, and nobody spends the days carrying.
func playtest_first_days_settle_things_in() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	var w: World = r.world
	w._defs = defs
	var home := _home(w)
	var pc := w.pc_entity()
	var misplaced := func() -> int:
		var n := 0
		for s in Places.stores(w, defs, home):
			for st in s.storage:
				var to = Places.store_for(w, defs, null, home, String(st.item))
				if to != null and to != s and Places.place_rank(defs, to, String(st.item)) < Places.place_rank(defs, s, String(st.item)):
					n += 1
		return n
	var before: int = misplaced.call()
	var food0: float = Places.food_at(w, defs, home)
	var samples := 0
	var carrying := 0
	for i in 2 * 24 * 6:
		for n in ["food", "water", "warmth", "rest"]:
			pc.needs[n] = 100.0
		Sim.run(w, defs, 600)
		for m in Places.members(w, "homestead"):
			if m.id != w.pc and m.alive and m.tier == 1:
				samples += 1
				if String(m.ai.get("goal", "")) == "put_away":
					carrying += 1
	var after: int = misplaced.call()
	print("  misplaced stacks %d -> %d; food %.0f -> %.0f; put_away %d of %d samples" % [before, after, food0, Places.food_at(w, defs, home), carrying, samples])
	for s in Places.stores(w, defs, home):
		print("  %s: %s" % [s.type, ", ".join(s.storage.map(func(st): return "%s %d" % [st.item, st.qty]))])
	if before == 0 or after > before - 2 * Buildings.TIDY_STACKS + 2:
		return "a few stacks a day into their places (%d -> %d)" % [before, after]
	if samples > 0 and float(carrying) / samples > 0.15:
		return "no flood of carrying (%d of %d)" % [carrying, samples]
	for item in ["woundwort", "flax"]:
		var where = Places.store_with(w, defs, home, item)
		if where != null and not Places.keeps_item(defs, where, item):
			print("  (%s still in the %s)" % [item, where.type])
	return _problems(w)
