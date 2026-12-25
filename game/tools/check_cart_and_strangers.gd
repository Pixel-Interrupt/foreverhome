extends SceneTree
## 0.38 playtest: a loaded handcart slows its pusher (Inventory.pace_mult, Movement), and a
## stranger who reaches a village nobody lives in moves in (Newcomer.settle_empty).
## tests/test_cart_and_strangers.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Far := preload("res://sim/systems/far.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const AI := preload("res://sim/systems/ai.gd")
const Social := preload("res://sim/systems/social.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["a_cart_slows_by_its_load", "walking_with_a_full_cart_takes_twice_as_long", "the_road_away_is_slower_with_a_load",
			"a_traders_round_still_completes", "a_stranger_settles_an_empty_village", "a_stranger_carries_on_where_people_live",
			"no_bed_no_settling", "the_player_can_settle_an_empty_village"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


## Empties `e`'s pack (out of the ledger) and gives it exactly `stacks` (into it).
func _pack(w: World, e, stacks: Dictionary) -> void:
	for st in e.inventory:
		w.ledger_change(st.item, -int(st.qty))
	e.inventory = []
	for item in stacks:
		Inventory.add(e.inventory, item, int(stacks[item]))
		w.ledger_change(item, int(stacks[item]))


## The cart's 15 kg aside, a Strength-10 pusher has 105 kg of room: 52 stone and 2 charcoal
## fill it exactly, half that is half full.
const EMPTY := {"handcart": 1}
const HALF := {"handcart": 1, "stone": 26, "charcoal": 1}
const FULL := {"handcart": 1, "stone": 52, "charcoal": 2}
const NO_CART := {"stone": 15}   # 30 kg: all a Strength-10 back carries


func a_cart_slows_by_its_load() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.attributes["strength"] = 10
	for c in [[NO_CART, -1.0, 1.0], [EMPTY, 0.0, 1.0], [HALF, 0.5, 1.5], [FULL, 1.0, 2.0]]:
		_pack(w, pc, c[0])
		var share := Inventory.cart_load(defs, pc)
		var mult := Inventory.pace_mult(defs, pc)
		if absf(share - float(c[1])) > 1e-9 or absf(mult - float(c[2])) > 1e-9:
			return "%s: load %s and pace x%s, expected %s and x%s" % [c[0], share, mult, c[1], c[2]]
	_pack(w, pc, {"handcart": 1, "stone": 80})   # more than it holds (Strength lost): no slower than full
	if Inventory.pace_mult(defs, pc) != 2.0:
		return "an overloaded cart should be as slow as a full one, x%s" % Inventory.pace_mult(defs, pc)
	return _problems(w)


## Game seconds `e` takes to walk from `p` to the tile right of it.
func _step_time(w: World, e, p: Vector2i) -> int:
	e.pos = p
	e.action = null
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	if Commands.apply(w, defs, {"type": "walk_to", "x": p.x + 1, "y": p.y, "who": e.id}) != "":
		return -1
	var t := 0
	while e.pos == p and t < 2000:
		Commands.apply(w, defs, {"type": "advance", "seconds": Sim.TICK})
		t += Sim.TICK
	return t


func _grass_row(w: World) -> Vector2i:
	for r in range(0, 120):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = w.map.spawn + Vector2i(dx, dy)
				if w.map.terrain_at(p) == "grass" and w.map.terrain_at(p + Vector2i(1, 0)) == "grass" and w.structure_at(p + Vector2i(1, 0)) == null:
					return p
	return Vector2i(-1, -1)


func walking_with_a_full_cart_takes_twice_as_long() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.attributes["strength"] = 10
	var p := _grass_row(w)
	if p.x < 0:
		return "no grass to walk on"
	var times := {}
	for c in [["no cart", NO_CART], ["empty", EMPTY], ["half", HALF], ["full", FULL]]:
		_pack(w, pc, c[1])
		times[c[0]] = _step_time(w, pc, p)
	var base: int = times["no cart"]
	print("  a step on grass: no cart (30 kg) %d s, empty cart %d s, half full %d s, full %d s" % [base, times.empty, times.half, times.full])
	if base <= 0 or absi(int(times.empty) - base) > Sim.TICK:
		return "an empty cart should keep full pace: %s" % [times]
	if absi(int(times.half) - roundi(base * 1.5)) > Sim.TICK:
		return "a half-full cart should be half as slow again: %s" % [times]
	if absi(int(times.full) - base * 2) > Sim.TICK:
		return "a full cart should be twice as slow: %s" % [times]
	return _problems(w)


func the_road_away_is_slower_with_a_load() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.attributes["strength"] = 10
	var per_hour := int(Clock.HOUR / float(defs.config.clock.tile_walk_seconds))
	for c in [[NO_CART, per_hour], [EMPTY, per_hour], [HALF, int(per_hour / 1.5)], [FULL, per_hour / 2]]:
		_pack(w, pc, c[0])
		if Movement.tiles_an_hour(defs, pc) != int(c[1]):
			return "%s: %d tiles an hour on the road away, expected %d" % [c[0], Movement.tiles_an_hour(defs, pc), c[1]]
	return _problems(w)


## Far's own round (check_far), with the cart's pace now: a trader still reaches the villages,
## the homestead, and the gate again.
func a_traders_round_still_completes() -> String:
	var w := _world()
	Sim.run(w, defs, Clock.HOUR)
	Far.ensure(w, defs)
	var p: Dictionary = {}
	for fp in w.far.places:
		if fp.gate == "east":
			fp.kind = "ironworks"
			fp.cond = ""
			fp.hungry = 0
			fp.food = int(fp.people) * 12 * Far.UNIT
			p = fp
			break
	if p.is_empty():
		return "no far place beyond the east gate"
	w.far.due = {"from": int(p.id), "at": w.time}
	var t = null
	var loads := []
	var paces := []
	var came := -1
	for h in 400:
		Sim.run(w, defs, Clock.HOUR)
		var pc := w.pc_entity()
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		var problems := Invariants.check(w, defs)
		if not problems.is_empty():
			return "hour %d: %s" % [h, problems]
		if t == null and Far.trader(w) != null:
			t = Far.trader(w)
			came = w.time
		if t != null and w.entities.has(t.id):
			loads.append(snappedf(Inventory.cart_load(defs, t), 0.01))
			paces.append(Movement.tiles_an_hour(defs, t))
		if not _events(w, "trader_left").is_empty():
			break
	if t == null:
		return "no trader came"
	if _events(w, "trader_left").is_empty():
		return "the trader's round never finished (at %s, %s)" % [t.pos, t.ai.get("trader")]
	if not t.alive:
		return "the trader died on the round"
	var stops: Array = _events(w, "trader_at").map(func(e): return String(e.data.place))
	if not "homestead" in stops:
		return "the trader should still call at the homestead: %s" % [stops]
	var hours := (int(_events(w, "trader_left")[0].t) - came) / Clock.HOUR
	print("  the round: %d hours, stops %s; the cart %d%% to %d%% full, %d to %d tiles an hour away from the player" % [
			hours, stops, roundi(loads.min() * 100), roundi(loads.max() * 100), paces.min(), paces.max()])
	if loads.max() > 0.0 and paces.min() >= int(Clock.HOUR / float(defs.config.clock.tile_walk_seconds)):
		return "a trader with a loaded cart should travel slower"
	return ""


## Everyone who lives at Brackenford dies; returns how many did.
func _empty_brackenford(w: World) -> int:
	var gone := Raids.members(w, "brackenford")
	for m in gone:
		Needs.die(w, defs, m, "test")
	return gone.size()


func _into_brackenford(w: World) -> void:
	var pc := w.pc_entity()
	var area := Places.area(w, "brackenford")
	pc.action = null
	pc.pos = Places.free_beside(w, Rect2i(area.get_center(), Vector2i.ONE), area.get_center())


func _spring(w: World) -> void:
	w.time = 3 * Clock.DAY + 10 * Clock.HOUR   # a passer-by comes in spring and summer
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func a_stranger_settles_an_empty_village() -> String:
	var w := _world()
	_spring(w)
	if _empty_brackenford(w) == 0:
		return "Brackenford should have had people"
	if not Newcomer.stands_empty(w, defs, "brackenford"):
		return "an emptied Brackenford with huts should stand empty"
	_into_brackenford(w)
	Sim.run(w, defs, 60)
	var passing := _events(w, "passing_through")
	var settled := _events(w, "settled").filter(func(e): return bool(e.data.get("empty", false)))
	if passing.size() != 1 or not settled.is_empty():
		return "by day the stranger only passes through (the player has the empty village's day): passing %s, settled %s" % [passing, settled]
	# At nightfall, rather than sleep in the field, they move in.
	Sim.run(w, defs, (Tiers.SETTLE_FROM_HOUR - Clock.hour(w.time)) * Clock.HOUR + 120)
	settled = _events(w, "settled").filter(func(e): return bool(e.data.get("empty", false)))
	if settled.size() != 1 or int(settled[0].who[0]) != int(passing[0].who[0]):
		return "the passer-by should settle at nightfall: passing %s, settled %s" % [passing, settled]
	var s = w.entities.get(int(settled[0].who[0]))
	if s == null or not s.alive:
		return "the settler should be in the world"
	if Places.home_id(w, s) != "brackenford" or s.bed == null or not Places.area(w, "brackenford").has_point(s.bed) or not s.persistent:
		return "the settler should belong to Brackenford with a bed there (home %s, bed %s, persistent %s)" % [Places.home_id(w, s), s.bed, s.persistent]
	if s.ai.has("visit") or not w.passer.has("settled"):
		return "the settler is no longer a passer-by (%s; passer %s)" % [s.ai.keys(), w.passer]
	if s.inventory.is_empty():   # (a day at the village has them eating and gathering: what they carry is theirs; the ledger is checked below)
		return "the settler's pack should stay theirs: %s" % [s.inventory]
	var text: String = load("res://view/event_text.gd").sentence(settled[0], w, defs)
	print("  " + text)
	if not text.contains("settled at Brackenford, which stood empty"):
		return "the event should say so: %s" % text
	var bad := _problems(w)
	if bad != "":
		return bad
	# Nobody else passes through while the player stays; the place is theirs now.
	Sim.run(w, defs, 30 * 60)
	if _events(w, "passing_through").size() != 1 or _events(w, "settled").size() != 1:
		return "one stranger a visit: %d passing, %d settled" % [_events(w, "passing_through").size(), _events(w, "settled").size()]
	# A save round trip keeps them a member.
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return "the save didn't load: %s" % r.error
	var w2: World = r.world
	var s2 = w2.entities.get(s.id)
	if s2 == null or Places.home_id(w2, s2) != "brackenford" or s2.bed != s.bed or not s2.persistent or int(w2.passer.get("settled", -1)) != s.id:
		return "after a save the settler should still live at Brackenford (%s)" % [[Places.home_id(w2, s2) if s2 != null else "gone", w2.passer]]
	bad = _problems(w2)
	if bad != "":
		return "after a save: " + bad
	# The player goes home; the settler lives there as anyone does, away from the player.
	var pc := w2.pc_entity()
	pc.pos = Places.free_beside(w2, Rect2i(Places.area(w2, "homestead").get_center(), Vector2i.ONE), Places.area(w2, "homestead").get_center())
	pc.action = null
	var store = Places.store(w2, defs, s2, Places.area(w2, "brackenford"))
	var food_before: float = AI.food_in(defs, store.storage) if store != null else 0.0
	for d in 3:
		for h in 24:
			Sim.run(w2, defs, Clock.HOUR)
			for n in defs.ids("needs"):
				pc.needs[n] = 100.0
		bad = _problems(w2)
		if bad != "":
			return "day %d away: %s" % [d + 1, bad]
	if not w2.passer.is_empty():
		return "the visit is over once the player leaves: %s" % [w2.passer]
	if not s2.alive or Places.home_id(w2, s2) != "brackenford" or s2.tier < 2:   # (0.49: tier 2 or, Brackenford being far, 3)
		return "three days on the settler should be living at Brackenford, away from the player (alive %s, home %s, tier %d)" % [s2.alive, Places.home_id(w2, s2), s2.tier]
	var food_after: float = AI.food_in(defs, store.storage) if store != null else 0.0
	var lows := []
	for n in ["food", "water"]:
		if float(s2.needs.get(n, 100.0)) < 40.0:
			lows.append("%s %d" % [n, roundi(s2.needs[n])])
	print("  three days on: %s at Brackenford, food %d, water %d, warmth %d; the store's food %.0f -> %.0f" % [s2.name, roundi(s2.needs.food), roundi(s2.needs.water), roundi(s2.needs.get("warmth", 100.0)), food_before, food_after])
	if not lows.is_empty():
		return "the settler should be keeping fed from the village: %s" % [lows]
	# The next visit: Brackenford is lived in now, so the next stranger only passes through.
	_into_brackenford(w2)
	Sim.run(w2, defs, 60)
	if _events(w2, "passing_through").size() != 2 or _events(w2, "settled").size() != 1:
		return "the next stranger should pass through a lived-in Brackenford: %d passing, %d settled" % [_events(w2, "passing_through").size(), _events(w2, "settled").size()]
	return _problems(w2)


func a_stranger_carries_on_where_people_live() -> String:
	var w := _world()
	_spring(w)
	_into_brackenford(w)
	Sim.run(w, defs, 60)
	var passing := _events(w, "passing_through")
	if passing.size() != 1:
		return "a passer-by should come to Brackenford: %s" % [passing]
	if not _events(w, "settled").is_empty() or Places.home_id(w, w.entities[int(passing[0].who[0])]) != "":
		return "nobody settles where people live"
	if Newcomer.stands_empty(w, defs, "brackenford") or Newcomer.stands_empty(w, defs, "homestead"):
		return "a lived-in place doesn't stand empty"
	var why := Newcomer.settle_refusal(w, defs, w.pc_entity())
	if not why.contains("People live here"):
		return "the player can't settle a lived-in place: %s" % why
	if Commands.apply(w, defs, {"type": "settle"}) == "":
		return "the settle command should refuse a lived-in place"
	return _problems(w)


func no_bed_no_settling() -> String:
	var w := _world()
	_spring(w)
	_empty_brackenford(w)
	var area := Places.area(w, "brackenford")
	for s in w.structures.duplicate():   # every dwelling gone: nowhere to sleep (what they held stays counted)
		var d: Dictionary = defs.get_def("structures", s.type)
		if int(d.get("capacity", 0)) > 0 and area.has_point(Vector2i(s.pos[0], s.pos[1])):
			for st in s.get("storage", []):
				w.ledger_change(st.item, -int(st.qty))
			w.structures.erase(s)
	if Newcomer.stands_empty(w, defs, "brackenford"):
		return "a village with no bed doesn't stand open to settle"
	_into_brackenford(w)
	Sim.run(w, defs, 60)
	if _events(w, "passing_through").size() != 1 or not _events(w, "settled").is_empty():
		return "with no bed the stranger carries on as before"
	if not Newcomer.settle_refusal(w, defs, w.pc_entity()).contains("no bed"):
		return "the player is told there's no bed: %s" % Newcomer.settle_refusal(w, defs, w.pc_entity())
	return _problems(w)


func the_player_can_settle_an_empty_village() -> String:
	var w := _world()
	w.time = 3 * int(defs.config.calendar.season_days) * Clock.DAY + 2 * Clock.DAY + 10 * Clock.HOUR   # winter: no passer-by to beat the player to it
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	_empty_brackenford(w)
	_into_brackenford(w)
	var pc := w.pc_entity()
	var items := Invariants.count_items(w)
	var err := Commands.apply(w, defs, {"type": "settle"})
	if err != "":
		return "the player should settle an empty Brackenford: %s" % err
	if Places.home_id(w, pc) != "brackenford" or pc.bed == null or not Places.area(w, "brackenford").has_point(pc.bed):
		return "Brackenford should be the player's home, with a bed (home %s, bed %s)" % [Places.home_id(w, pc), pc.bed]
	if Social.bonds_of(w, pc.id, "home").size() != 1:
		return "one home at a time: %d home bonds" % Social.bonds_of(w, pc.id, "home").size()
	if Invariants.count_items(w) != items:
		return "settling moves nothing"
	if _events(w, "settled").size() != 1 or not bool(_events(w, "settled")[0].data.get("empty", false)):
		return "settling is an event"
	if Commands.apply(w, defs, {"type": "settle"}) == "":
		return "settling twice should be refused"
	return _problems(w)

