extends SceneTree
## Smithing and tools (Slice 6, piece S): rock and ore on the map, quarrying and mining,
## charcoal at a fire, the forge (lit, and the taught skill), the axe and felling, Orrin's
## teaching, the iron spear, feeding a fire by name, the AI and the settlement tier making
## a settlement's axe, the day step with a forge, an old world loading.
## tests/test_smithing.py runs it.
##   godot --headless --path game --script res://tools/check_smithing.gd -- --fixtures /abs/fixtures/saves
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const AI := preload("res://sim/systems/ai.gd")
const Work := preload("res://sim/systems/work.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Building := preload("res://sim/systems/building.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const Places := preload("res://sim/systems/places.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["outcrops_are_on_the_map_and_reachable", "quarrying_and_mining_yield", "charcoal_at_a_fire",
			"smelting_needs_the_forge_and_the_skill", "the_axe_unlocks_felling", "orrin_teaches_smithing",
			"the_iron_spear_is_the_weapon_of_choice", "a_fire_is_fed_by_name", "the_ai_makes_an_axe_and_fells_timber",
			"the_settlement_tier_makes_the_axe", "the_day_step_with_a_forge", "a_v11_world_loads"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	load("res://sim/systems/knowledge.gd").all_know_all(w, defs)   # 0.68: this checks how the crafts work, not who knows them
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _structure(w: World, type: String):
	for s in w.structures:
		if s.type == type:
			return s
	return null


func _give(w: World, e, item: String, qty: int) -> void:
	Inventory.add(e.inventory, item, qty)
	w.ledger_change(item, qty)


func _stock(w: World, store: Dictionary, item: String, qty: int) -> void:
	Inventory.add(store.storage, item, qty)
	w.ledger_change(item, qty)


## The player character works a process to the end of one round (time runs for everyone).
func _craft(w: World, e, pid: String) -> String:
	var err := Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false})
	if err != "":
		return "%s: %s" % [pid, err]
	_run(w, Work.labour_seconds(defs, e, pid) + Clock.MINUTE)
	return ""


## Runs time, keeping the player character's needs full so they don't interfere.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		seconds -= s


func _ask(w: World, of, request: String) -> String:
	var err := Commands.apply(w, defs, {"type": "ask", "of": of.id, "request": request})
	if err != "":
		return err
	return w.events[-1].data.text if w.events[-1].kind == "reply" else ""


func _beside(w: World, a, b) -> void:
	a.pos = b.pos + Vector2i(1, 0) if w.map.walkable(b.pos + Vector2i(1, 0)) else b.pos + Vector2i(-1, 0)
	a.action = null
	b.action = null


## The nearest free, walkable tile to `from` that bears the tag itself (`on`) or has a
## neighbour that does, within `radius` tiles; (-1, -1) if none.
func _tile_by(w: World, from: Vector2i, tag: String, on: bool, radius := 80) -> Vector2i:
	for r in range(0, radius):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if not w.map.walkable(p) or w.structure_at(p) != null:
					continue
				if on:
					if w.map.has_tag(p, tag):
						return p
				elif Work.AROUND.slice(1).any(func(o): return w.map.has_tag(p + o, tag)):
					return p
	return Vector2i(-1, -1)


func _forge(w: World, pos: Vector2i, fuel: float) -> Dictionary:
	var why := Building.placement_problem(w, defs, "forge", pos)
	assert(why == "", "the test's forge at %s: %s" % [pos, why])
	return w.add_structure(defs, "forge", pos, fuel)


func _made(w: World, e, pid: String) -> bool:
	return w.events.any(func(ev): return ev.kind == "made" and ev.data.get("process", "") == pid and e.id in ev.who)


func _mid_autumn(w: World) -> void:
	var sd: int = defs.config.calendar.season_days
	w.time = (2 * sd + sd / 2) * Clock.DAY + 8 * Clock.HOUR


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


# --- scenarios ------------------------------------------------------------------------

## Three outcrops of walkable, ore-bearing rock, each reachable from the spawn, none inside
## a place or under a structure; nobody starts on ground they couldn't walk; Brackenford has
## its forge.
func outcrops_are_on_the_map_and_reachable() -> String:
	var w := _world()
	var m = w.map
	var ore := {}
	for y in m.height:
		for x in m.width:
			var p := Vector2i(x, y)
			if m.has_tag(p, "ore"):
				ore[p] = true
	if ore.size() < 60:
		return "expected outcrops on the map: %d ore tiles" % ore.size()
	var keys: Array = ore.keys()
	keys.sort()
	for p in keys:
		if not m.walkable(p) or not m.has_tag(p, "rock"):
			return "an outcrop is walkable rock: %s" % p
	var seen := {}
	var comps := []
	for p in keys:
		if seen.has(p):
			continue
		seen[p] = true
		var comp := []
		var q := [p]
		while not q.is_empty():
			var c: Vector2i = q.pop_back()
			comp.append(c)
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + off
				if ore.has(n) and not seen.has(n):
					seen[n] = true
					q.append(n)
		comps.append(comp)
	var big: Array = comps.filter(func(c): return c.size() >= 10)
	if big.size() < 3:  # three in the old land; the hill of ore in the south since slice 7
		return "three outcrops or more of ten tiles or more: %d" % big.size()
	for comp in big:
		comp.sort()
		if Pathing.find(m, m.spawn, comp[0]).is_empty():
			return "the outcrop at %s can't be walked to from the spawn" % comp[0]
		for p in comp:
			if not m.place_at(p).is_empty():
				return "the outcrop at %s is inside %s" % [p, m.place_at(p).id]
			if w.structure_at(p) != null:
				return "a structure stands on the outcrop at %s" % p
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.pos != null and not m.walkable(e.pos):
			return "%s starts on ground they can't walk: %s" % [e.name, e.pos]
	if Smithing.forge_at(w, defs, Places.area(w, "brackenford")) == null:
		return "Brackenford should start with a forge"
	return _problems(w)


## Stone from beside the homestead's boulders (then that spot is picked clean); ore from an
## outcrop. Mining teaches smithing only once it has been taught (the skill is gated).
func quarrying_and_mining_yield() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var spot := _tile_by(w, pc.pos, "rock", false)
	if spot.x < 0 or (spot - pc.pos).length() > 20.0:
		return "the homestead should have rock to quarry close by: %s" % spot
	pc.pos = spot
	var c := Work.check(w, defs, pc, "quarry_stone")
	if c.why != "":
		return "quarrying beside rock: %s" % c.why
	var err := _craft(w, pc, "quarry_stone")
	if err != "":
		return err
	if Inventory.count(pc.inventory, "stone") < 1:
		return "quarrying should yield stone: %s" % [pc.inventory]
	if not Work.depleted(w, c.source, "quarry_stone"):
		return "the quarried spot should be picked clean for a while"
	var ore := _tile_by(w, pc.pos, "ore", true, 200)
	if ore.x < 0:
		return "no ore outcrop to stand on"
	pc.pos = ore
	if Work.check(w, defs, pc, "mine_ore").why == "":
		return "0.54.2: no ore without a pickaxe"
	_give(w, pc, "pickaxe", 1)
	err = _craft(w, pc, "mine_ore")
	if err != "":
		return err
	if Inventory.count(pc.inventory, "iron_ore") < 1:
		return "mining should yield ore: %s" % [pc.inventory]
	if pc.skills.has("smithing"):
		return "mining mustn't teach smithing"
	var dug := float(pc.skills.get("mining", 0.0))   # 1.6: ore is mining's, which everyone has
	err = _craft(w, pc, "mine_ore")
	if err != "":
		return err
	if float(pc.skills.get("mining", 0.0)) <= dug or pc.skills.has("smithing"):
		return "mining grows mining, not smithing"
	return _problems(w)


func charcoal_at_a_fire() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if float(defs.get_def("items", "charcoal").get("properties", {}).get("fuel", 0.0)) > 0.0:
		return "charcoal is no fire's fuel since 1.3 (charcoal_unattended): it's for smelting and lanterns"
	var fire = _structure(w, "campfire")
	pc.pos = Places.beside(w, defs, fire, pc.pos)
	_give(w, pc, "firewood", 6)
	var err := Commands.apply(w, defs, {"type": "feed_fire", "qty": 2})
	if err != "":
		return err
	err = _craft(w, pc, "make_charcoal")
	if err != "":
		return err
	if Inventory.count(pc.inventory, "charcoal") < 1:
		return "a burn should give charcoal: %s" % [pc.inventory]
	if Inventory.count(pc.inventory, "firewood") != 0:
		return "four logs go into the burn: %s" % [pc.inventory]
	pc.pos = w.map.spawn
	var why: String = Work.check(w, defs, pc, "make_charcoal").why
	if not why.contains("next to you"):
		return "charcoal wants a fire station: %s" % why
	return _problems(w)


## At a campfire, smelting asks for a forge; at a cold forge, for fuel; lit, for the
## taught skill; taught, it makes iron and the skill grows.
func smelting_needs_the_forge_and_the_skill() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_give(w, pc, "iron_ore", 2)
	_give(w, pc, "charcoal", 2)
	_give(w, pc, "firewood", 1)   # (1.3: the forge burns firewood; the charcoal is the smelt's)
	var fire = _structure(w, "campfire")
	pc.pos = Places.beside(w, defs, fire, pc.pos)
	var why: String = Work.check(w, defs, pc, "smelt_iron").why
	if not why.to_lower().contains("forge"):
		return "smelting at a campfire should ask for a forge: %s" % why
	var forge := _forge(w, Vector2i(52, 131), 0.0)
	pc.pos = Places.beside(w, defs, forge, pc.pos)
	why = Work.check(w, defs, pc, "smelt_iron").why
	if not why.contains("fire is out"):
		return "a cold forge should ask to be fed: %s" % why
	var err := Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": forge.id})
	if err != "" or not Fire.lit(forge):
		return "feeding the forge: %s (fuel %s)" % [err, forge.get("fuel")]
	why = Work.check(w, defs, pc, "smelt_iron").why
	if not why.to_lower().contains("taught"):
		return "smelting untaught should be refused: %s" % why
	pc.skills["smithing"] = 0.0
	why = Work.check(w, defs, pc, "smelt_iron").why
	if why != "":
		return "a taught smith at a lit forge: %s" % why
	err = _craft(w, pc, "smelt_iron")
	if err != "":
		return err
	if Inventory.count(pc.inventory, "iron") < 1 or Inventory.count(pc.inventory, "iron_ore") != 0 or Inventory.count(pc.inventory, "charcoal") != 0:
		return "two ore and two charcoal should become iron: %s" % [pc.inventory]
	if pc.skills.smithing <= 0.0:
		return "smelting should grow smithing"
	return _problems(w)


func the_axe_unlocks_felling() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var spot := _tile_by(w, pc.pos, "forest", false)
	if spot.x < 0:
		return "no forest near the homestead"
	pc.pos = spot
	var why: String = Work.check(w, defs, pc, "fell_timber").why
	if why != "Needs a steel axe, an iron axe, a stone axe, or a handaxe.":   # 0.54.2: either axe (tools in tiers); 1.2: steel, the best first
		return "felling without an axe: \"%s\"" % why
	if not Work.options(w, defs, pc).any(func(o): return o[0] == "fell_timber" and o[1] == "Needs a steel axe, an iron axe, a stone axe, or a handaxe."):
		return "felling should be offered in the woods, with the reason"
	_give(w, pc, "axe", 1)
	why = Work.check(w, defs, pc, "fell_timber").why
	if why != "":
		return "with an axe: %s" % why
	var err := _craft(w, pc, "fell_timber")
	if err != "":
		return err
	if Inventory.count(pc.inventory, "poles") < 1 or Inventory.count(pc.inventory, "firewood") < 1:
		return "felling should give poles and firewood: %s" % [pc.inventory]
	if Inventory.count(pc.inventory, "axe") != 1:
		return "one round of felling leaves the axe in hand (1.2: it wears, one round in about three hundred)"
	return _problems(w)


func orrin_teaches_smithing() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	if float(orrin.skills.get("smithing", 0.0)) < 1.0:
		return "Orrin should know smithing: %s" % [orrin.skills]
	_beside(w, pc, orrin)
	Social.form(w, "friend", pc.id, orrin.id)
	w.opinions[Vector2i(orrin.id, pc.id)] = 60.0
	w.opinions[Vector2i(pc.id, orrin.id)] = 60.0
	var opts: Array = Requests.options(w, defs, pc, orrin).map(func(o): return o[0])
	if not "teach:smithing" in opts:
		return "Orrin, a friend, should offer to teach smithing: %s" % [opts]
	var reply := _ask(w, orrin, "teach:smithing")
	if not orrin.ai.has("commit"):
		return "Orrin should agree to teach: %s" % reply
	_run(w, 4 * Clock.HOUR)
	var hours: float = pc.learning.get("smithing", 0.0)
	if hours < 3.0:
		return "four hours of teaching gave %.1f h" % hours
	pc.learning["smithing"] = defs.get_def("skills", "smithing").teaching_hours_to_unlock - 0.05
	orrin.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "smithing", "until": w.time + Clock.HOUR}
	_run(w, Clock.HOUR)
	if not pc.skills.has("smithing"):
		return "smithing wasn't unlocked (learning %s)" % [pc.learning]
	_beside(w, pc, orrin)
	opts = Requests.options(w, defs, pc, orrin).map(func(o): return o[0])
	if "teach:smithing" in opts:
		return "once taught, there's no more to unlock"
	return _problems(w)


## The forge work makes the spear, the knife and the axe from iron; the iron spear (d10)
## is what someone carrying every melee weapon fights with.
func the_iron_spear_is_the_weapon_of_choice() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var forge := _forge(w, Vector2i(52, 131), 12.0)
	pc.pos = Places.beside(w, defs, forge, pc.pos)
	pc.skills["smithing"] = 2.0
	_give(w, pc, "iron", 3)
	_give(w, pc, "poles", 2)
	for pair in [["forge_spear", "iron_spear"], ["forge_knife", "knife"], ["forge_axe", "axe"]]:
		var err := _craft(w, pc, pair[0])
		if err != "":
			return err
		if Inventory.count(pc.inventory, pair[1]) < 1:
			return "%s should have made a %s: %s" % [pair[0], pair[1], pc.inventory]
	# (a unit a craft's skill saved stays: Quality.spend_inputs, a draw on the world's rng)
	var saved := w.events.filter(func(ev): return ev.kind == "made" and String(ev.data.get("saved", "")) == "iron").size()
	if Inventory.count(pc.inventory, "iron") != saved:
		return "three iron, three things (%d saved): %s" % [saved, pc.inventory]
	_give(w, pc, "club", 1)
	_give(w, pc, "spear", 1)
	var best := Needs.carried_weapon(defs, pc, "melee")
	if best.get("id", "") != "iron_spear":
		return "the iron spear (d10) should beat the spear (d8), the club and the knife (d6): %s" % best.get("id", "")
	return _problems(w)


## `feed_fire` feeds the nearest fire unless it names one: a second fire whose ring shares a
## tile with the campfire's is fed by name, and only by name.
func a_fire_is_fed_by_name() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var first = _structure(w, "campfire")
	var second: Dictionary = w.add_structure(defs, "campfire", Vector2i(53, 128), 0.0)
	pc.pos = Vector2i(52, 128)
	if not (Fire.touches(defs, first, pc.pos) and Fire.touches(defs, second, pc.pos)):
		return "the test tile should be beside both fires"
	_give(w, pc, "firewood", 3)
	var before: float = first.fuel
	var err := Commands.apply(w, defs, {"type": "feed_fire", "qty": 1})
	if err != "" or first.fuel <= before or Fire.lit(second):
		return "an unnamed feed goes to the nearest fire: %s (%s, %s)" % [err, first.fuel, second.fuel]
	err = Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": second.id})
	if err != "" or not Fire.lit(second):
		return "a named feed should light the second fire: %s" % err
	if Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": 987654}) == "":
		return "naming a fire that doesn't exist should fail"
	pc.pos = w.map.spawn
	if Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": second.id}) == "":
		return "a named fire still has to be within reach"
	return _problems(w)


## Orrin, in the bubble with a forge, iron in the store and the skill, makes Brackenford's
## axe (poles cut in the copse, the forge lit from the store); then, in the season before
## winter with the larder full, fells timber with it for the woodpile.
func the_ai_makes_an_axe_and_fells_timber() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	var area := Places.area(w, "brackenford")
	var store = Places.store(w, defs, orrin, area)
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(205, 122), Vector2i.ONE), Vector2i(207, 121))
	if Inventory.count(store.storage, "iron") < 1:
		return "Orrin's store should hold iron"
	if not Smithing.wants_tool(w, defs, orrin, area, store, "axe"):
		return "Orrin, with a forge and iron at home, should want an axe"
	var t0 := Time.get_ticks_msec()
	var hours := 0
	while hours < 72 and Inventory.count(orrin.inventory, "axe") == 0:
		_run(w, Clock.HOUR)
		hours += 1
	print("  the AI: %d ms, %d h; Orrin carries %s" % [Time.get_ticks_msec() - t0, hours, orrin.inventory.map(func(s): return s.item)])
	if Inventory.count(orrin.inventory, "axe") == 0:
		return "Orrin should have forged an axe within three days (goal %s, pack %s)" % [orrin.ai.get("goal"), orrin.inventory]
	if not _made(w, orrin, "forge_axe"):
		return "the axe should be in the events"
	if Smithing.wants_tool(w, defs, orrin, area, store, "axe"):
		return "one axe serves a settlement"
	_mid_autumn(w)
	var target: float = AI.winter_targets(w, defs, orrin, area).food
	var per: float = defs.get_def("items", "dried_berries").properties.nutrition
	_stock(w, store, "dried_berries", int(ceil(target / per)) + 20)  # the larder full for the winter, and the herd's hay
	_stock(w, store, "hay", 100)                                       # cut, so the woodpile is the chore left
	t0 = Time.get_ticks_msec()
	hours = 0
	# The peoples (format 14): five days, not three. When he first fells depends on the world's
	# draws (he chops firewood first while it is near); it was hour 55 of 72 before the peoples'
	# draws moved the sequence, and is hour 81 after. Nothing here concerns any people.
	while hours < 120 and not _made(w, orrin, "fell_timber"):
		# 0.30: ten minutes at a time with the woods kept clear. The scenario is about the axe,
		# not about wolves: with this seed's draws as they now fall (crafts draw for a grade and
		# for materials saved), a wolf killed Orrin at the copse two hours into the felling.
		for part in 6:
			_run(w, 10 * Clock.MINUTE)
			orrin.hp = orrin.hp_max
			for id in w.entity_ids().duplicate():
				var wild = w.entities[id]
				if wild.kind == "animal" and int(wild.owner) < 0:
					load("res://sim/systems/animals.gd").remove(w, wild)
		hours += 1
	print("  felling: %d ms, %d h; the store holds %s" % [Time.get_ticks_msec() - t0, hours, store.storage.map(func(s): return "%s x%d" % [s.item, s.qty])])
	if not _made(w, orrin, "fell_timber"):
		return "with an axe, Orrin should fell timber for the winter store (goal %s, pack %s)" % [orrin.ai.get("goal"), orrin.inventory]
	return _problems(w)


## With the player at home, Brackenford runs in the settlement tier: the hourly step has
## an arm for the smith goal, so the axe gets made there too (no idle hours on it).
func the_settlement_tier_makes_the_axe() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	var t0 := Time.get_ticks_msec()
	for day in 3:
		Commands.apply(w, defs, {"type": "wait", "hours": 24})
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		if Inventory.count(orrin.inventory, "axe") > 0:
			break
	print("  the settlement tier: %d ms; Orrin (tier %d) carries %s" % [Time.get_ticks_msec() - t0, orrin.tier, orrin.inventory.map(func(s): return s.item)])
	if orrin.tier != 2:
		return "Orrin should be in the settlement tier with the player at home (tier %d)" % orrin.tier
	if Inventory.count(orrin.inventory, "axe") == 0:
		return "in the settlement tier, Orrin should make the axe within three days (activity %s)" % orrin.t2.get("activity")
	if not _made(w, orrin, "forge_axe"):
		return "the axe should be in the events"
	return _problems(w)


## Skipping ahead: Brackenford's smith makes the axe in the day step, and with the
## woodpile short fells timber into the store with it. The land's firewood supply is set
## small here so the day isn't all spent chopping by hand (the chore that comes first).
func the_day_step_with_a_forge() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var area := Places.area(w, "brackenford")
	var store = Places.store(w, defs, orrin, area)
	var n := Inventory.count(store.storage, "firewood")
	Inventory.take(store.storage, "firewood", n)
	w.ledger_change("firewood", -n)
	Inventory.add(store.storage, "dried_berries", 400)   # (1.6: fed, for a hungry home goes for food before the forge, and makes do with a stone axe)
	w.ledger_change("dried_berries", 400)
	var place: Dictionary = w.map.places.filter(func(p): return p.id == "brackenford")[0]
	Chronicle._supply_base(w, defs, place)["chop_firewood"] = 4   # (1.5: the base the day's supply is worked out from)
	Skip.begin(w, defs)
	var t0 := Time.get_ticks_msec()
	var poles := 0   # (the most there on any evening: by the last they may have gone into snares or a plan)
	for d in 8:
		Chronicle.run_days(w, defs, 1)
		poles = maxi(poles, Places.count_at(w, defs, area, "poles"))
	print("  the day step: %d ms; Orrin carries %s; the store holds %s" % [Time.get_ticks_msec() - t0,
			orrin.inventory.map(func(s): return s.item), store.storage.map(func(s): return "%s x%d" % [s.item, s.qty])])
	if Inventory.count(orrin.inventory, "axe") == 0 or not _made(w, orrin, "forge_axe"):
		return "the day step should have Orrin forge the axe: %s" % [orrin.inventory]
	if not _made(w, orrin, "fell_timber"):
		return "with the axe and the woodpile short, the day step should fell timber"
	if poles < 1:   # 0.58: into the store they belong in (the forge keeps poles)
		return "felled poles go into a store at home: %s" % [store.storage]
	return _problems(w)


## A world saved before smithing loads: its Brackenford has no forge (nothing is put into an
## old place), the land has the new terrain, and a day of the bubble and two of the day
## step run clean.
func a_v11_world_loads() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v11_conditions_owner.json"), defs)
	if r.world == null:
		return r.error
	var w = r.world
	w.checks = true
	var p := _problems(w)
	if p != "":
		return "on load: " + p
	if Smithing.forge_at(w, defs, Places.area(w, "brackenford")) != null:
		return "an old world's Brackenford has no forge: it was saved before there was one"
	if _tile_by(w, w.map.spawn, "ore", true, 200).x < 0:
		return "the old world should see the new outcrops"
	var pc = w.pc_entity()
	var quarry := _tile_by(w, pc.pos, "rock", false)
	if quarry.x < 0 or (quarry - pc.pos).length() > 25.0:
		return "the old world's homestead should have rock to quarry: %s" % quarry
	Sim.run(w, defs, 2 * Clock.HOUR)
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 2)
	return _problems(w)
