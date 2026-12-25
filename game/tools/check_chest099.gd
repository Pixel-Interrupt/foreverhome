extends SceneTree
## 0.99 (personal_chest): personal chests (sim/systems/chest.gd). A chest stands only indoors, is
## its maker's, and is never the household's store; only its holder opens it; someone else may break
## it open (it takes a while, and the noise carries) or carry it off whole (heavy), and the player and
## villagers alike; it passes on when its owner dies; villagers make one, keep their spare good things
## in it, dress from it, and rob one out of a grudge; and a save keeps it all.
## tests/test_chest099.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_chest099.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Social := preload("res://sim/systems/social.gd")
const Theft := preload("res://sim/systems/theft.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Chest := preload("res://sim/systems/chest.gd")
const Clothes := preload("res://sim/systems/clothes.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const AI := preload("res://sim/systems/ai.gd")
const Sim := preload("res://sim/sim.gd")

const UTC := "2026-01-01T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := OS.get_cmdline_user_args()
	if only.has("--only"):
		only.erase("--only")
	var failed := 0
	for name in ["a_chest_stands_only_indoors", "it_is_built_and_its_makers", "only_its_holder_opens_it", "the_household_never_touches_it",
			"breaking_it_open_is_heard", "carrying_it_off_is_heavy", "its_owner_moves_it", "a_dead_owners_chest_passes_on",
			"taking_down_is_the_holders", "villagers_make_one", "villagers_keep_good_things_in_it", "villagers_dress_from_it",
			"a_grudge_robs_a_chest", "a_chest_survives_a_save", "the_day_runs_clean"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## The dwelling `e` sleeps in.
func _hut(w: World, e):
	if e.bed != null and w.dwelling_at(e.bed) != null:
		return w.dwelling_at(e.bed)
	for s in Places.in_area(w, Places.home_area(w, e)):
		if int(defs.get_def("structures", String(s.type)).get("capacity", 0)) > 0:
			return s
	return null


## A chest of `owner`'s standing in the dwelling `hut`, at its first free spot.
func _chest(w: World, hut, owner) -> Dictionary:
	var at := Chest.spot_in(w, defs, hut, null)
	var s: Dictionary = w.add_structure(defs, Chest.kind(defs), at)
	s["owner"] = int(owner.id)
	return s


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


## Everyone of the player's household awake, in the bubble, at `d` tiles from `at` (-1: asleep).
func _household(w: World, at: Vector2i, d: int) -> Array:
	var out := []
	for m in Places.members(w, Places.home_id(w, w.pc_entity())):
		if m.id == w.pc:
			continue
		m.tier = 1
		m.in_break = false
		m.combat = {}
		if d < 0:
			m.action = {"type": "sleep", "since": w.time}
			m.pos = at
		else:
			m.action = null
			m.pos = at + Vector2i(d, 0)
		out.append(m)
	return out


## [world, pc, hale, hut, chest of Hale's holding a fine wool cloak], the player beside it.
func _hales_chest() -> Array:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var hut = _hut(w, hale)
	var c := _chest(w, hut, hale)
	Inventory.add(c.storage, "wool_cloak", 1, 0.0, 2)
	pc.pos = Vector2i(int(c.pos[0]), int(c.pos[1]))
	pc.action = null
	pc.inventory = []
	w.ledger = Invariants.count_items(w)
	return [w, pc, hale, hut, c]


# --- scenarios ----------------------------------------------------------------------------------

func a_chest_stands_only_indoors() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hut = _hut(w, pc)
	if hut == null:
		return "the player's household has no dwelling"
	var k := Chest.kind(defs)
	if k != "chest" or int(defs.get_def("structures", k).storage.slots) != 6:
		return "the chest should be in the data, six kinds of thing"
	if Building.placement_problem(w, defs, k, Vector2i(int(hut.pos[0]), int(hut.pos[1]))) != "":
		return "inside the hut should do: " + Building.placement_problem(w, defs, k, Vector2i(int(hut.pos[0]), int(hut.pos[1])))
	var out := Vector2i(int(hut.pos[0]) - 3, int(hut.pos[1]))
	while not w.map.walkable(out) or w.structure_at(out) != null:
		out.x -= 1
	if not Building.placement_problem(w, defs, k, out).contains("indoors"):
		return "out in the open should be refused: '%s'" % Building.placement_problem(w, defs, k, out)
	var c := _chest(w, hut, pc)
	var p := Vector2i(int(c.pos[0]), int(c.pos[1]))
	if w.structure_at(p) != hut:
		return "the hut's roof is still what stands there (structure_at), not the chest"
	if not Building.placement_problem(w, defs, k, p).contains("already"):
		return "two chests on one tile"
	if Places.is_store(defs, c) or c in Places.stores(w, defs, Places.home_area(w, pc)):
		return "a chest is nobody's store"
	return ""


func it_is_built_and_its_makers() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hut = _hut(w, pc)
	var at := Chest.spot_in(w, defs, hut, null)
	pc.pos = at
	Inventory.add(pc.inventory, "poles", 3)
	w.ledger_change("poles", 3)
	var why := Building.place(w, defs, "chest", at, pc.id)
	if why != "":
		return "laying the plan: " + why
	var plan = Building.plan_at(w, defs, at)
	Building.deliver(w, defs, pc, plan)
	var done := false
	for i in 20:
		if Building.add_labour(w, defs, pc, plan, 1800):
			done = true
			break
	if not done:
		return "the chest should go up in an hour's work"
	var c = w._chest_at.get(at)
	if c == null or Chest.owner_id(c) != pc.id:
		return "it stands, and it is the player's: %s" % [c]
	return _problems(w)


func only_its_holder_opens_it() -> String:
	var t := _hales_chest()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	var c: Dictionary = t[4]
	var why := _go(w, {"type": "take", "item": "wool_cloak", "qty": 1, "at": int(c.id)})
	if not why.contains("Only Hale"):
		return "the player isn't its holder: '%s'" % why
	why = _go(w, {"type": "take", "item": "wool_cloak", "qty": 1, "at": int(c.id), "steal": true})
	if not why.contains("Only Hale") or Inventory.count(pc.inventory, "wool_cloak") != 0:
		return "even with steal, a chest is locked: '%s'" % why
	Inventory.add(pc.inventory, "stone", 1)
	w.ledger_change("stone", 1)
	if not _go(w, {"type": "store", "item": "stone", "qty": 1, "at": int(c.id)}).contains("Only Hale"):
		return "nor put in"
	hale.pos = pc.pos
	hale.action = null
	why = Commands.apply(w, defs, {"type": "take", "item": "wool_cloak", "qty": 1, "at": int(c.id), "who": hale.id})
	if why != "" or Inventory.count_grade(hale.inventory, "wool_cloak", 2) != 1:
		return "Hale opens his own: '%s'" % why
	var kinds := ["stone", "poles", "firewood", "thatch", "hide", "rope", "coin"]
	for item in kinds:
		Inventory.add(hale.inventory, item, 1)
		w.ledger_change(item, 1)
	for item in kinds:
		why = Commands.apply(w, defs, {"type": "store", "item": item, "qty": 1, "at": int(c.id), "who": hale.id})
		if item == "coin":
			if not why.contains("full"):
				return "six kinds of thing and no more: '%s'" % why
		elif why != "":
			return "storing %s: %s" % [item, why]
	if not _events(w, "theft").is_empty():
		return "nothing was stolen"
	return _problems(w)


func the_household_never_touches_it() -> String:
	var t := _hales_chest()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	var hut = t[3]
	var c: Dictionary = t[4]
	Inventory.add(c.storage, "dried_berries", 5)
	Inventory.add(c.storage, "poles", 4)
	w.ledger = Invariants.count_items(w)
	var p := Vector2i(int(c.pos[0]), int(c.pos[1]))
	var near = Commands.store_near(w, defs, p)
	if near == c:
		return "the store at hand is never a chest"
	for st in Places.stock(w, defs, Places.home_area(w, pc)):
		if st in c.storage:
			return "the household's stock leaves the chest out"
	if Places.store_for(w, defs, hale, Places.home_area(w, pc), "dried_berries") == c:
		return "nothing is put away into a chest by the household's rule"
	pc.needs["food"] = 30.0
	for s in w.structures:
		if Places.is_store(defs, s):
			s.storage = s.storage.filter(func(st): return float(defs.get_def("items", String(st.item)).get("properties", {}).get("nutrition", 0.0)) <= 0.0)
	pc.inventory = []
	w.ledger = Invariants.count_items(w)
	_go(w, {"type": "satisfy", "need": "food"})
	if Inventory.count(c.storage, "dried_berries") != 5:
		return "Eat leaves a chest alone"
	var plan := {"id": w.new_id(), "type": "hut", "pos": [p.x + 1, p.y], "delivered": {}, "labour": 0.0}
	for src in Building.delivery_sources(w, defs, pc, plan):
		if is_same(src, c.storage):
			return "a plan beside a chest never draws on it"
	if Theft.owner(w, defs, c, pc) == "":
		return "to the player, Hale's chest is someone else's"
	return _problems(w)


func breaking_it_open_is_heard() -> String:
	var t := _hales_chest()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	var c: Dictionary = t[4]
	var p := Vector2i(int(c.pos[0]), int(c.pos[1]))
	if not _go(w, {"type": "force_chest", "at": int(c.id)}).contains("stealing"):
		return "breaking it open is refused without steal"
	var others := _household(w, p, -1)
	hale.action = null
	hale.pos = p + Vector2i(Theft.SEEN_WITHIN + 2, 0)   # out of sight, but within earshot
	if not w.map.walkable(hale.pos):
		hale.pos = p + Vector2i(0, Theft.SEEN_WITHIN + 2)
	var o := Social.opinion(w, hale.id, pc.id)
	var why := _go(w, {"type": "force_chest", "at": int(c.id), "steal": true})
	if why != "" or pc.action == null or String(pc.action.type) != Chest.FORCE:
		return "with steal it is begun: '%s'" % why
	Chest.force_tick(w, defs, pc)
	if Inventory.count(pc.inventory, "wool_cloak") != 0:
		return "it takes a while"
	w.time += Chest.FORCE_MINUTES * 60
	Chest.force_tick(w, defs, pc)
	if pc.action != null or Inventory.count_grade(pc.inventory, "wool_cloak", 2) != 1 or not c.storage.is_empty():
		return "broken open, the fine cloak is the thief's"
	var ev := _events(w, "theft")
	if ev.size() != 1 or not bool(ev[0].data.seen) or not ev[0].who.has(hale.id) or int(ev[0].data.get("chest", -1)) != hale.id:
		return "Hale heard it from %d tiles: %s" % [Theft.SEEN_WITHIN + 2, ev]
	if o - Social.opinion(w, hale.id, pc.id) < Theft.SEEN_BASE:
		return "and thinks far less of the player"
	if others.size() > 0 and not ev[0].who.has(hale.id):
		return "the sleepers heard nothing"
	return _problems(w)


func carrying_it_off_is_heavy() -> String:
	var t := _hales_chest()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	var c: Dictionary = t[4]
	var p := Vector2i(int(c.pos[0]), int(c.pos[1]))
	_household(w, p, -1)
	if not _go(w, {"type": "carry_chest", "at": int(c.id)}).contains("stealing"):
		return "carrying it off is refused without steal"
	var room: float = Inventory.carry_limit(defs, pc) - Chest.load_weight(defs, c)
	Inventory.add(pc.inventory, "stone", int(ceil(room / float(defs.get_def("items", "stone").weight))) + 1)
	w.ledger = Invariants.count_items(w)
	if not _go(w, {"type": "carry_chest", "at": int(c.id), "steal": true}).contains("Too heavy"):
		return "with a full pack the chest and its load are too heavy"
	pc.inventory = []
	w.ledger = Invariants.count_items(w)
	var why := _go(w, {"type": "carry_chest", "at": int(c.id), "steal": true})
	if why != "":
		return "carried off: " + why
	if Inventory.count(pc.inventory, Chest.ITEM) != 1 or Inventory.count_grade(pc.inventory, "wool_cloak", 2) != 1 or w._chest_at.has(p):
		return "the chest and its cloak are in the pack, and it stands there no more"
	var ev := _events(w, "theft")
	if ev.size() != 1 or bool(ev[0].data.seen) or int(ev[0].data.items.get(Chest.ITEM, 0)) != 1:
		return "an unseen theft of the chest itself: %s" % [ev]
	var p2 := _problems(w)
	if p2 != "":
		return p2
	var hut = _hut(w, pc)
	pc.pos = Chest.spot_in(w, defs, hut, null)
	if _go(w, {"type": "set_chest"}) != "":
		return "set down in the player's own hut"
	var c2 = w._chest_at.get(pc.pos)
	if c2 == null or Chest.owner_id(c2) != pc.id or Inventory.count(pc.inventory, Chest.ITEM) != 0:
		return "set down, it is the player's now"
	return _problems(w)


func its_owner_moves_it() -> String:
	var t := _hales_chest()
	var w: World = t[0]
	var hale = t[2]
	var hut = t[3]
	var c: Dictionary = t[4]
	hale.pos = Vector2i(int(c.pos[0]), int(c.pos[1]))
	hale.action = null
	hale.inventory = []
	w.ledger = Invariants.count_items(w)
	var why := Commands.apply(w, defs, {"type": "carry_chest", "at": int(c.id), "who": hale.id})
	if why != "":
		return "an owner takes up his own without steal: " + why
	if not _events(w, "theft").is_empty():
		return "and it is no theft"
	var spot := Chest.spot_in(w, defs, hut, null)
	hale.pos = spot
	why = Commands.apply(w, defs, {"type": "set_chest", "who": hale.id})
	if why != "" or Chest.owner_id(w._chest_at.get(spot, {})) != hale.id:
		return "set down again, still his: " + why
	var outside := Vector2i(int(hut.pos[0]) - 2, int(hut.pos[1]))
	hale.pos = outside
	Inventory.add(hale.inventory, Chest.ITEM, 1)
	w.ledger_change(Chest.ITEM, 1)
	if not Commands.apply(w, defs, {"type": "set_chest", "who": hale.id}).contains("indoors"):
		return "never set down out of doors"
	return _problems(w)


func a_dead_owners_chest_passes_on() -> String:
	var t := _hales_chest()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	var c: Dictionary = t[4]
	Needs.die(w, defs, hale)
	var h := Chest.holder(w, defs, c)
	if h < 0 or h == hale.id:
		return "his household's now, at once: %d" % h
	Chest.day(w, defs)
	if Chest.owner_id(c) != h or _events(w, "chest_passed").size() != 1:
		return "passed on at the day's turn"
	for m in Places.members(w, Places.home_id(w, pc)).duplicate():
		Needs.die(w, defs, m)
	if Chest.holder(w, defs, c) >= 0 and w.entities.get(Chest.holder(w, defs, c)) != null and not w.entities[Chest.holder(w, defs, c)].alive:
		return "never a dead holder"
	return ""


func taking_down_is_the_holders() -> String:
	var t := _hales_chest()
	var w: World = t[0]
	var pc = t[1]
	var hut = t[3]
	var c: Dictionary = t[4]
	if not Dismantle.refusal(w, defs, pc, c).contains("Hale's chest"):
		return "only Hale takes his chest apart: '%s'" % Dismantle.refusal(w, defs, pc, c)
	pc.pos = Vector2i(int(hut.pos[0]) - 1, int(hut.pos[1]))
	if not Dismantle.refusal(w, defs, pc, hut).contains("chest stands inside"):
		return "the hut comes down only once the chest is out: '%s'" % Dismantle.refusal(w, defs, pc, hut)
	return ""


func villagers_make_one() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	if hale.bed == null:
		return "Hale has no bed"
	if Chest.make_refusal(w, defs, hale) == "":
		Inventory.take(hale.inventory, "coin", 999)
		for st in hale.inventory.duplicate():
			if Chest.good(defs, st):
				Inventory.take(hale.inventory, String(st.item), int(st.qty))
	w.ledger = Invariants.count_items(w)
	if Chest.make_refusal(w, defs, hale) != "nothing to keep":
		return "with nothing to keep, no chest: '%s'" % Chest.make_refusal(w, defs, hale)
	Inventory.add(hale.inventory, "wool_cloak", 2, 0.0, 2)
	var home := Places.home_area(w, hale)
	for s in Places.stores(w, defs, home):
		Inventory.take(s.storage, "poles", 999)
	Inventory.take(hale.inventory, "poles", 999)
	w.ledger = Invariants.count_items(w)
	if not Chest.make_refusal(w, defs, hale).begins_with("no poles"):
		return "no poles, no chest: '%s'" % Chest.make_refusal(w, defs, hale)
	Inventory.add(Places.stores(w, defs, home)[0].storage, "poles", 5)
	w.ledger = Invariants.count_items(w)
	var made_on := -1
	for d in 400:
		Chest.day(w, defs)
		if not Chest.owned(w, defs, hale).is_empty():
			made_on = d
			break
		w.time += Clock.DAY
	if made_on < 0:
		return "a villager with something to keep makes a chest in time"
	var c = Chest.owned(w, defs, hale)[0]
	if w.dwelling_at(Vector2i(int(c.pos[0]), int(c.pos[1]))) != w.dwelling_at(hale.bed):
		return "in the hut he sleeps in"
	if Inventory.count(Places.stock(w, defs, home), "poles") != 2:
		return "three poles off the household's store"
	if Inventory.count_grade(c.storage, "wool_cloak", 2) != 1:
		return "his spare fine cloak goes into it: %s" % [c.storage]
	print("  made on day %d" % made_on)
	return _problems(w)


func villagers_keep_good_things_in_it() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var c := _chest(w, _hut(w, hale), hale)
	Inventory.add(hale.inventory, "wool_cloak", 2, 0.0, 2)
	w.ledger = Invariants.count_items(w)
	for row in AI._to_put_away(w, defs, hale):
		if String(row[0]) == "wool_cloak":
			return "a chest's owner keeps the spare fine cloak for the chest, not the store: %s" % [row]
	c["owner"] = _who(w, "Tamsin").id
	var put := false
	for row in AI._to_put_away(w, defs, hale):
		put = put or String(row[0]) == "wool_cloak"
	if not put:
		return "without a chest it goes to the household's store, as ever"
	c["owner"] = hale.id
	Chest.day(w, defs)
	if Inventory.count_grade(c.storage, "wool_cloak", 2) != 1 or Inventory.count_grade(hale.inventory, "wool_cloak", 2) != 1:
		return "at the day's turn the spare goes in, the worn one stays on: chest %s, pack %s" % [c.storage, hale.inventory]
	return _problems(w)


func villagers_dress_from_it() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var c := _chest(w, _hut(w, hale), hale)
	for st in hale.inventory.duplicate():
		if String(defs.get_def("items", String(st.item)).get("slot", "")) == "cloak":
			Inventory.take(hale.inventory, String(st.item), int(st.qty))
	Inventory.add(hale.inventory, "reed_cape", 1)
	Inventory.add(c.storage, "wool_cloak", 1, 0.0, 1)
	hale.ai.erase(Needs.ARMED)
	w.ledger = Invariants.count_items(w)
	Clothes.wake(w, defs, hale, true)
	if Inventory.count_grade(hale.inventory, "wool_cloak", 1) != 1 or Inventory.count(c.storage, "reed_cape") != 1:
		return "the good cloak comes out of his chest, the cape goes in: pack %s, chest %s" % [hale.inventory, c.storage]
	return _problems(w)


func a_grudge_robs_a_chest() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var c := _chest(w, _hut(w, hale), hale)
	Inventory.add(c.storage, "wool_cloak", 1, 0.0, 2)
	tamsin.inventory = []
	w.ledger = Invariants.count_items(w)
	for m in Places.members(w, Places.home_id(w, hale)):
		m.action = {"type": "sleep", "since": w.time}
	Grudges.hold(w, defs, tamsin, hale, "robbed", 95.0)
	var robbed := false
	for d in 200:
		Chest.day(w, defs)
		if not _events(w, "theft").is_empty():
			robbed = true
			break
		w.time += Clock.DAY
	if not robbed:
		return "a hot grudge goes for the chest in time"
	if Inventory.count_grade(tamsin.inventory, "wool_cloak", 2) != 1 and not (Inventory.count(tamsin.inventory, Chest.ITEM) == 0 and not Chest.owned(w, defs, tamsin).is_empty()):
		return "Tamsin has the cloak (and the chest): %s" % [tamsin.inventory]
	return _problems(w)


func a_chest_survives_a_save() -> String:
	var t := _hales_chest()
	var w: World = t[0]
	var pc = t[1]
	var hale = t[2]
	var c: Dictionary = t[4]
	_household(w, Vector2i(int(c.pos[0]), int(c.pos[1])), -1)
	Inventory.add(c.storage, "dried_berries", 3)
	w.ledger = Invariants.count_items(w)
	pc.action = null
	_go(w, {"type": "force_chest", "at": int(c.id), "steal": true})
	var cid := int(c.id)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	var c2 = w2._chest_at.get(Vector2i(int(c.pos[0]), int(c.pos[1])))
	if c2 == null or int(c2.id) != cid or typeof(c2.owner) != TYPE_INT or int(c2.owner) != hale.id:
		return "the chest and its owner (a whole number) come back: %s" % [c2]
	if Inventory.count_grade(c2.storage, "wool_cloak", 2) != 1:
		return "and what is in it"
	var pc2 = w2.pc_entity()
	if pc2.action == null or String(pc2.action.type) != Chest.FORCE:
		return "and the breaking open under way"
	w2.time += Chest.FORCE_MINUTES * 60
	Chest.force_tick(w2, defs, pc2)
	if not c2.has("missing"):
		return "unheard, it is missed at the day's turn"
	var r2 := Codec.from_dict(Codec.to_dict(w2, defs, "t"), defs)
	var w3: World = r2.world
	var c3 = w3._chest_at.get(Vector2i(int(c.pos[0]), int(c.pos[1])))
	if c3 == null or not c3.has("missing"):
		return "the loss not yet found survives a save"
	Theft.day(w3, defs)
	if _events(w3, "theft_found").size() != 1:
		return "and is found after it"
	var d1: Dictionary = Codec.to_dict(w3, defs, "t")
	var d2: Dictionary = Codec.to_dict(Codec.from_dict(Codec.to_dict(w3, defs, "t"), defs).world, defs, "t")
	d1.erase("saved_at_utc")   # (the clock's own second may turn between the two saves)
	d2.erase("saved_at_utc")
	var j1 := Codec.to_json(d1)
	var j2 := Codec.to_json(d2)
	if j1 != j2:
		var at := 0
		while at < mini(j1.length(), j2.length()) and j1[at] == j2[at]:
			at += 1
		return "a reload writes the same world (first difference at %d: ...%s... against ...%s...)" % [at, j1.substr(maxi(0, at - 160), 220), j2.substr(maxi(0, at - 160), 220)]
	return _problems(w3)


## A fresh world run live for two days with chests in the homestead: the day's turn passes, nothing
## breaks, the ledger and invariants stay clean.
func the_day_runs_clean() -> String:
	var w := _world(5)
	w.checks = true
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	if hale == null:
		for id in w.entity_ids():
			var o = w.entities[id]
			if o.kind == "person" and o.id != pc.id and Places.home_id(w, o) == Places.home_id(w, pc):
				hale = o
				break
	var hut = _hut(w, pc)
	if hut == null or hale == null:
		return "no household"
	var c := _chest(w, hut, pc)
	Inventory.add(c.storage, "wool_cloak", 1, 0.0, 2)
	var c2 := _chest(w, hut, hale)
	Inventory.add(c2.storage, "wool_cloak", 1, 0.0, 1)
	w.ledger = Invariants.count_items(w)
	for i in 2:
		Sim.run(w, defs, Clock.DAY)
	if not w._chest_at.values().has(c) or Inventory.count(c.storage, "wool_cloak") != 1:
		return "the player's chest is untouched by a household's two days"
	return _problems(w)
