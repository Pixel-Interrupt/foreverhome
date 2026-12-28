extends SceneTree
## 1.3 taming, fires, and felling: the designer's later 1.2.1 notes, each a named scenario.
##  - tame_stray_stay: an animal nobody keeps holds still for a taming begun on it (the player's or a
##    villager's), and goes about again once the taming ends or is broken off (livestock.gd, animals.gd)
##  - tame_stray_flee: an awake stray dog backs off only a short way and slowly from someone carrying
##    what it eats, so a meal can be tossed to it; once they have fed it, it holds (companion.gd)
##  - smelter_charcoal: charcoal is made at a lit smelter as at any fire (work.gd, the data)
##  - fuel_store: a building whose fire burns firewood (the forge, the smelter) keeps firewood in its
##    store by hand, and its fire is fed from that store, by the player and by a village smith
##  - zero_harvest: a round on hard-worked land that yields nothing says so, never "+0 poles"
## tests/test_tame130.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_tame130.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Land := preload("res://sim/systems/land.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const AI := preload("res://sim/systems/ai.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-01-01T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	for m in defs.maps:   # (no stranger moves into the emptied village at nightfall)
		defs.maps[m].meta.erase("passers_by")
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["a_stray_goat_stays_put_for_the_taming", "a_feral_goat_stays_put_too", "a_villager_holds_it_the_same_way",
			"breaking_off_lets_it_go", "an_awake_stray_dog_can_be_tamed_with_patience", "charcoal_at_the_smelter",
			"the_forge_keeps_firewood_and_burns_it", "a_smith_feeds_the_forge_from_its_store", "a_bare_round_says_so",
			"help_says_so"]:
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 9 * Clock.HOUR   # spring, by day
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _strip(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p.slice(0, 3)]


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## An open tile `d` tiles east of `from` (or the nearest walkable one past it), nothing built there.
func _open(w: World, from: Vector2i, d: int) -> Vector2i:
	for k in 40:
		for dy in [0, 1, -1, 2, -2, 3, -3]:
			var p := from + Vector2i(d + k, dy)
			if w.map.walkable(p) and w.structure_at(p) == null:
				return p
	return Vector2i(-1, -1)


## A free 2 x 2 at home with a free ring about it (for a forge or a smelter set down for a check).
func _site(w: World, area: Rect2i) -> Vector2i:
	for y in range(area.position.y + 1, area.end.y - 3):
		for x in range(area.position.x + 1, area.end.x - 3):
			var ok := true
			for dy in range(-1, 3):
				for dx in range(-1, 3):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## Time a minute at a time, keeping the player (and `also`) well; returns the animal's spots.
func _run(w: World, minutes: int, watch = null, also := []) -> Array:
	var spots := []
	for i in minutes:
		Sim.run(w, defs, 60)
		_feed(w.pc_entity())
		for o in also:
			_feed(o)
		if watch != null and watch.pos != null:
			spots.append(watch.pos)
	return spots


func _moved(spots: Array, at: Vector2i) -> int:
	var n := 0
	for p in spots:
		if p != at:
			n += 1
	return n


## Brackenford's people all dead: its animals are nobody's.
func _empty_brackenford(w: World) -> void:
	for m in Raids.members(w, "brackenford"):
		Needs.die(w, defs, m)


# --- tame_stray_stay --------------------------------------------------------------------------------

## The playtest: a goat nobody keeps, loose beside the player out at home (it would make back for its
## old village), tamed from the Do list with no lure: it walked off, and the try ended "Stopped: No
## goat without a keeper within reach." Now it holds for the whole round, the try is had, and it is
## let go after.
func a_stray_goat_stays_put_for_the_taming() -> String:
	var w := _world()
	_empty_brackenford(w)
	var pc := w.pc_entity()
	pc.skills["animal_handling"] = 0.0
	var at := _open(w, pc.pos, 1)
	var goat := Livestock.keep(w, defs, "goat", "brackenford", at)
	if not Livestock.keeperless(w, defs, goat):
		return "a goat of an empty village is nobody's"
	var err := Commands.apply(w, defs, {"type": "work", "process": "tame_goat", "repeat": false})
	if err != "":
		return "the try should start beside it: %s" % err
	if int(pc.action.get("target", -1)) != goat.id or int(goat.ai.get(Livestock.HELD, -1)) != pc.id:
		return "the goat beside them is the one the try is for, and it is held (target %s, held %s)" % [pc.action.get("target"), goat.ai.get(Livestock.HELD)]
	var spots := _run(w, Work.labour_seconds(defs, pc, "tame_goat", w) / 60 + 3, goat)
	if not _events(w, "work_stopped").is_empty():
		return "the try was stopped: %s" % _events(w, "work_stopped")[0].data.why
	if _events(w, "tame_failed").size() + _events(w, "tamed_animal").size() != 1:
		return "one try was had (failed %d, tamed %d)" % [_events(w, "tame_failed").size(), _events(w, "tamed_animal").size()]
	var held_for := Work.labour_seconds(defs, pc, "tame_goat", w) / 60 - 2
	if _moved(spots.slice(0, held_for), at) > 0:
		return "it stood still for the taming (moved %d minutes of %d)" % [_moved(spots.slice(0, held_for), at), held_for]
	if goat.ai.has(Livestock.HELD):
		return "the try over, it is let go"
	return _problems(w)


## The same for a feral goat out on its own ground (Feral.ai_tick).
func a_feral_goat_stays_put_too() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var at := _open(w, pc.pos, 1)
	var goat = Feral._feral_at(w, defs, "goat", at, at + Vector2i(20, 0), -1)   # its ground off east: it wants to go back
	var err := Commands.apply(w, defs, {"type": "work", "process": "tame_goat", "target": goat.id, "repeat": false})
	if err != "":
		return "the try should start: %s" % err
	var mins := Work.labour_seconds(defs, pc, "tame_goat", w) / 60 - 2
	var spots := _run(w, mins, goat)
	if _moved(spots, at) > 0 or pc.action == null:
		return "a feral goat holds for the taming too (moved %d of %d minutes, try %s)" % [_moved(spots, at), mins, "on" if pc.action != null else "over"]
	_run(w, 5)
	if not _events(w, "work_stopped").is_empty():
		return "the try was stopped: %s" % _events(w, "work_stopped")[0].data.why
	return _problems(w)


## Parity: a villager's taming holds the animal by the same rule (Work.start, everyone's).
func a_villager_holds_it_the_same_way() -> String:
	var w := _world()
	_empty_brackenford(w)
	var pc := w.pc_entity()
	var v = Places.members(w, Places.home_id(w, pc)).filter(func(x): return x.id != pc.id)[0]
	v.pos = _open(w, pc.pos, 6)
	v.action = null
	var at := _open(w, v.pos, 1)
	var goat := Livestock.keep(w, defs, "goat", "brackenford", at)
	var err := Work.start(w, defs, v, "tame_goat", false)
	if err != "":
		return "the villager's try should start: %s" % err
	if int(goat.ai.get(Livestock.HELD, -1)) != v.id:
		return "held for the villager"
	for i in 30:
		w.time += 60
		Animals.ai_tick(w, defs, goat)
		Animals.catch_up(w)
	if goat.pos != at:
		return "it held still for the villager"
	v.action = null   # given up
	for i in 30:
		w.time += 60
		Animals.ai_tick(w, defs, goat)
		Animals.catch_up(w)
	if goat.ai.has(Livestock.HELD) or goat.pos == at:
		return "the villager gone off, it goes about again (held %s, at %s)" % [goat.ai.has(Livestock.HELD), goat.pos == at]
	return ""


## Broken off half-way (the player walks away), it is let go at once, and a save of a hold round-trips.
func breaking_off_lets_it_go() -> String:
	var w := _world()
	_empty_brackenford(w)
	var pc := w.pc_entity()
	var at := _open(w, pc.pos, 1)
	var goat := Livestock.keep(w, defs, "goat", "brackenford", at)
	Commands.apply(w, defs, {"type": "work", "process": "tame_goat", "target": goat.id, "repeat": false})
	_run(w, 10, goat)
	var Codec = load("res://sim/save/codec.gd")
	var r: Dictionary = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2 = r.world
	var g2 = w2.entities.get(goat.id)
	if g2 == null or int(g2.ai.get(Livestock.HELD, -1)) != pc.id or not Livestock.held(w2, defs, g2):
		return "a hold under way survives a save"
	pc.action = null
	_run(w, 1, goat)
	if goat.ai.has(Livestock.HELD):
		return "broken off, it is let go"
	return _problems(w)


# --- tame_stray_flee --------------------------------------------------------------------------------

## The playtest: "basically impossible without them being asleep". A stray dog standing three tiles
## from the player with meat in their pack backs off a tile in a minute, not three, and a meal can be
## tossed to it from there; fed once, it holds while they stand two tiles off; someone with nothing
## it eats still sends it off at its full pace.
func an_awake_stray_dog_can_be_tamed_with_patience() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["hunting"] = 0.0
	for o in Places.members(w, Places.home_id(w, pc)):
		if o.id != pc.id:
			o.pos = pc.pos + Vector2i(0, 60) if w.map.walkable(pc.pos + Vector2i(0, 60)) else o.pos
	var at := _open(w, pc.pos, 6)
	var dog = Animals.spawn_at(w, defs, "dog", at)
	_give(w, pc.inventory, "dried_meat", 4)
	# walking up with meat in the pack: six tiles off it doesn't run (it bolted from anyone walking
	# within its sight, three tiles a minute, so nobody awake ever got within a toss)
	pc.action = {"type": "walk", "path": []}
	for i in 3:
		var was: Vector2i = dog.pos
		_dog_minute(w, dog)
		if Combat.dist(dog.pos, pc.pos) > 6 + 1 or Combat.dist(dog.pos, was) > 1:
			return "walking up with meat six tiles off, it doesn't run (minute %d: %d tiles off)" % [i, Combat.dist(dog.pos, pc.pos)]
	# then three tiles off, standing: it backs off a tile, slowly, and stays within a toss
	var near := _open(w, pc.pos, 3)
	dog.pos = near
	pc.action = null
	var d0 := Combat.dist(dog.pos, pc.pos)
	_dog_minute(w, dog)
	var d1 := Combat.dist(dog.pos, pc.pos)
	if d1 - d0 > Companion.SHY_TILES or d1 <= d0:
		return "with meat in the pack three tiles off, it backs off a tile (from %d to %d)" % [d0, d1]
	var why := Companion.cannot_feed(w, defs, pc, dog)
	if why != "":
		return "from there a meal can be tossed: %s" % why
	if Commands.apply(w, defs, {"type": "toss_food", "target": dog.id}) != "":
		return "the toss"
	# fed once: the taming begun, it lets them near: two tiles off, standing or walking, it keeps within a
	# toss and never runs (an amble of a tile at most a minute)
	for off in [Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2)]:
		if w.map.walkable(dog.pos + off) and w.structure_at(dog.pos + off) == null:
			pc.pos = dog.pos + off
			break
	for i in 10:
		pc.action = {"type": "walk", "path": []} if i % 2 == 0 else null
		var was: Vector2i = dog.pos
		_dog_minute(w, dog)
		if Combat.dist(dog.pos, was) > 1 or Combat.dist(dog.pos, pc.pos) > Companion.TOSS_REACH:
			return "fed once, it lets them near (minute %d: went %d tiles, %d from them)" % [i, Combat.dist(dog.pos, was), Combat.dist(dog.pos, pc.pos)]
	# with nothing it eats, someone walking up still sends it off at its full pace
	var w2 := _world()
	var pc2 := w2.pc_entity()
	pc2.skills["hunting"] = 0.0
	var dog2 = Animals.spawn_at(w2, defs, "dog", _open(w2, pc2.pos, 3))
	for id in w2.entity_ids():
		var o = w2.entities[id]
		if o.kind == "person" and o.id != pc2.id and o.pos != null and Combat.dist(o.pos, dog2.pos) < 12:
			o.pos = o.pos + Vector2i(0, 40) if w2.map.walkable(o.pos + Vector2i(0, 40)) else o.pos
	pc2.action = null
	var start: Vector2i = dog2.pos
	_dog_minute(w2, dog2)
	var went: int = absi(dog2.pos.x - start.x) + absi(dog2.pos.y - start.y)
	if went < 2 or Combat.dist(dog2.pos, pc2.pos) <= Combat.dist(start, pc2.pos):
		return "with nothing it eats, it bolts at its full pace (went %d tiles, %d to %d from them)" % [went, Combat.dist(start, pc2.pos), Combat.dist(dog2.pos, pc2.pos)]
	return _problems(w)


func _dog_minute(w: World, dog) -> void:
	w.time += 60
	Animals.ai_tick(w, defs, dog)
	Animals.catch_up(w)


# --- smelter_charcoal -------------------------------------------------------------------------------

func _smelter_at_home(w: World, fuel: float) -> Dictionary:
	var pc := w.pc_entity()
	var site := _site(w, Places.home_area(w, pc))
	var s := w.add_structure(defs, "smelter", site, fuel)
	pc.pos = site + Vector2i(-1, 0)
	pc.action = null
	return s


func charcoal_at_the_smelter() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var sm := _smelter_at_home(w, 0.0)
	_strip(w, pc.inventory, "charcoal")
	_strip(w, pc.inventory, "firewood")
	_give(w, pc.inventory, "firewood", 4)
	if Work.check(w, defs, pc, "make_charcoal").why != "The fire is out: feed it first.":
		return "an unlit smelter: '%s'" % Work.check(w, defs, pc, "make_charcoal").why
	sm.fuel = 6.0
	w.rewarm(defs, [sm])
	var why: String = Work.check(w, defs, pc, "make_charcoal").why
	if why != "":
		return "at a lit smelter charcoal can be made: '%s'" % why
	if Work.options(w, defs, pc).filter(func(o): return o[0] == "make_charcoal").is_empty():
		return "the Do list offers it beside the smelter"
	if Commands.apply(w, defs, {"type": "work", "process": "make_charcoal", "repeat": false}) != "":
		return "the work starts"
	_run(w, Work.labour_seconds(defs, pc, "make_charcoal", w) / 60 + 2)
	if Inventory.count(pc.inventory, "charcoal") != 2 or Inventory.count(pc.inventory, "firewood") != 0:
		return "four firewood into two charcoal (charcoal %d, firewood %d)" % [Inventory.count(pc.inventory, "charcoal"), Inventory.count(pc.inventory, "firewood")]
	if not _events(w, "work_stopped").is_empty():
		return "stopped: %s" % _events(w, "work_stopped")[0].data.why
	# still nothing else of a fire's at the smelter: no cooking there
	_give(w, pc.inventory, "raw_meat", 1)
	for o in Work.options(w, defs, pc):
		var req: Dictionary = defs.get_def("processes", String(o[0])).get("requires", {})
		if String(req.get("station", "")) == "fire" and String(o[0]) != "make_charcoal" and Work.check(w, defs, pc, String(o[0])).why == "":
			return "only charcoal of a fire's work is done at a smelter (%s offered)" % o[0]
	return _problems(w)


# --- fuel_store -------------------------------------------------------------------------------------

func the_forge_keeps_firewood_and_burns_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var area := Places.home_area(w, pc)
	var site := _site(w, area)
	var forge := w.add_structure(defs, "forge", site, 0.0)
	for t in ["forge", "smelter", "infirmary"]:
		if not Places.accepts(defs, {"type": t, "storage": []}, "firewood"):
			return "a %s, whose fire burns firewood, takes firewood in its store" % t
	if Places.accepts(defs, {"type": "mint", "storage": []}, "firewood"):
		return "a store with no fire doesn't"
	if not Places.accepts(defs, forge, "iron_ore") or Places.accepts(defs, forge, "raw_meat"):
		return "the forge keeps what it kept, and nothing else"
	# put away never sends the household's firewood there: it is stored by hand
	if forge in Places.put_order(w, defs, pc, area, "firewood"):
		return "firewood is never put away in the forge"
	pc.pos = site + Vector2i(-1, 0)
	pc.action = null
	_strip(w, pc.inventory, "firewood")
	_strip(w, pc.inventory, "charcoal")
	_give(w, pc.inventory, "firewood", 6)
	var err := Commands.apply(w, defs, {"type": "store", "item": "firewood", "qty": 6, "at": forge.id})
	if err != "" or Inventory.count(forge.storage, "firewood") != 6:
		return "firewood stored in the forge by hand: '%s' (%d there)" % [err, Inventory.count(forge.storage, "firewood")]
	if not Buildings.keeps_line(defs, forge).contains("Firewood for its fire"):
		return "the forge's sheet says it keeps firewood for its fire: '%s'" % Buildings.keeps_line(defs, forge)
	# the screen's Add firewood: none carried, it comes from the forge's own store
	var pile = Fire.store_at_hand(w, defs, pc, forge, "firewood")
	if pile != forge:
		return "the forge's own store is the one its Add firewood takes from (%s)" % [pile]
	err = Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": forge.id, "item": "firewood", "from": forge.id})
	if err != "" or not Fire.lit(forge) or Inventory.count(forge.storage, "firewood") != 5:
		return "fed from its own store: '%s' (lit %s, %d left)" % [err, Fire.lit(forge), Inventory.count(forge.storage, "firewood")]
	# the smelter likewise
	var w2 := _world()
	var sm := _smelter_at_home(w2, 0.0)
	var pc2 := w2.pc_entity()
	_strip(w2, pc2.inventory, "firewood")
	_give(w2, pc2.inventory, "firewood", 3)
	if Commands.apply(w2, defs, {"type": "store", "item": "firewood", "qty": 3, "at": sm.id}) != "":
		return "firewood stored in the smelter"
	if Fire.store_at_hand(w2, defs, pc2, sm, "firewood") != sm or Commands.apply(w2, defs, {"type": "feed_fire", "qty": 2, "fire": sm.id, "item": "firewood", "from": sm.id}) != "" or not Fire.lit(sm):
		return "the smelter's fire fed from its own store"
	var p := _problems(w)
	return p if p != "" else _problems(w2)


## A village smith with nothing to burn in their pack lights the forge from the firewood in its store,
## straight from the store (the player's rule), and keeps the charcoal for smelting.
func a_smith_feeds_the_forge_from_its_store() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "brackenford")
	var orrin = _who(w, "Orrin")
	var forge = Smithing.forge_at(w, defs, home)
	if orrin == null or forge == null:
		return "Brackenford has a smith and a forge"
	forge.fuel = 0.0
	for s in Places.stores(w, defs, home):
		for it in ["firewood", "charcoal"]:
			_strip(w, s.storage, it)
	for it in ["firewood", "charcoal"]:
		_strip(w, orrin.inventory, it)
	_give(w, forge.storage, "firewood", 4)
	_give(w, forge.storage, "charcoal", 2)
	orrin.pos = Places.beside(w, defs, forge, orrin.pos)
	orrin.action = null
	var err := AI._do(w, defs, orrin, Fire.own_feed(defs, forge, 1))
	if err != "" or not Fire.lit(forge):
		return "the smith's feeding from the forge's store: '%s' (%s)" % [err, Fire.own_feed(defs, forge, 1)]
	if Inventory.count(forge.storage, "firewood") != 3 or Inventory.count(forge.storage, "charcoal") != 2:
		return "firewood burned first, the charcoal kept (firewood %d, charcoal %d)" % [Inventory.count(forge.storage, "firewood"), Inventory.count(forge.storage, "charcoal")]
	if Fire.own_feed(defs, {"type": "forge", "storage": []}, 1).size() != 0:
		return "nothing in its store, nothing to feed from"
	return _problems(w)


# --- zero_harvest -----------------------------------------------------------------------------------

## The playtest: "+3 poles, +5 firewood", then "+0 poles, +0 firewood". On woods worked hard (the land's
## floor) a round's fraction of a pole can round down to none: fairly, at random, so nothing is lost
## over many rounds; but a round that gave nothing records no "+0": it says so.
func a_bare_round_says_so() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var wood := Vector2i(-1, -1)
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				if wood.x < 0 and maxi(absi(dx), absi(dy)) == r and w.map.in_bounds(p) and w.map.has_tag(p, "forest") and w.map.place_at(p).is_empty() and w.structure_at(p) == null:
					for s in Combat.WAYS:
						if wood.x < 0 and w.map.walkable(p + s) and w.structure_at(p + s) == null:
							wood = p
							pc.pos = p + s
	if wood.x < 0:
		return "no woods near home"
	pc.action = null
	_give(w, pc.inventory, "axe", 1)
	pc.skills["construction"] = 0.0
	var cell := Land.cell_of(w, defs, wood)
	Land.draw(w, defs, "fell_timber", cell, 5000.0)   # worked to the floor
	if Land.mult_at(w, defs, "fell_timber", wood) > 0.11 * 1.3:
		return "the woods are worked hard (%.2f)" % Land.mult_at(w, defs, "fell_timber", wood)
	var zero := 0
	var some := 0
	for i in 40:
		pc.action = null
		pc.pos = pc.pos
		for pid in ["fell_timber"]:
			if w.depleted.has(pid):
				w.depleted[pid].clear()
		var c := Work.check(w, defs, pc, "fell_timber")
		if c.why != "":
			return "felling: %s" % c.why
		var before := w.events.size()
		Work._complete(w, defs, pc, "fell_timber", c.source)
		for ev in w.events.slice(before):
			if String(ev.kind) == "made":
				for k in ev.data.made:
					if int(ev.data.made[k]) <= 0:
						return "a made event with nothing of %s in it: %s" % [k, ev.data]
				some += 1
				if ", ".join(Quality.made_bits(defs, ev.data)).contains("+0"):
					return "a +0 in the toast: %s" % [Quality.made_bits(defs, ev.data)]
			elif String(ev.kind) == "made_nothing":
				zero += 1
				var said := EventText.told(ev, w, defs)
				if said.contains("+0") or said == "" or said.length() > 110:
					return "the words for a bare round: '%s'" % said
	if zero == 0 or some == 0:
		return "on woods at the floor some rounds give a little and some nothing (some %d, nothing %d)" % [some, zero]
	# the view's guard: a made event's zeros are never shown
	if Quality.made_bits(defs, {"process": "fell_timber", "made": {"poles": 0, "firewood": 2}}) != PackedStringArray(["+2 firewood"]):
		return "a zero is left out of the toast: %s" % [Quality.made_bits(defs, {"process": "fell_timber", "made": {"poles": 0, "firewood": 2}})]
	print("  on worked-out woods: %d rounds gave something, %d nothing ('%s')" % [some, zero, EventText.told(_events(w, "made_nothing")[0], w, defs)])
	return _problems(w)


# --- help -------------------------------------------------------------------------------------------

func help_says_so() -> String:
	var all := ""
	for k in Help.TITLES:
		all += Help.text(String(k), defs) + "\n"
	for want in ["smelter", "store of firewood", "stray dog"]:
		if not all.contains(want):
			return "help mentions %s" % want
	return ""
