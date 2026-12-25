extends SceneTree
## 0.72: a beast at home is the household's fight (playtest: "A boar wandered onto the homestead, I
## attacked it and Orrin stood next to me and did nothing, he probably should have helped").
## A wild beast in a fight with one of the household at or near their home (one of them going for
## it, it going for one of them or one of their animals) is the fight of everyone of the household
## within the side's reach (`Combat.beast_on_mine`): a grown housemate of fighting worth comes to it
## by their stance, as to a raider on one of theirs; the player's side fight counts it (the Fight
## toggle, the clock, the player's own stance), so the player comes to a housemate's boar as a
## housemate comes to theirs. Children, the badly hurt, the laid up and those on Flee stay out; a
## beast nobody is fighting is left alone, and a rabbit hunted in the yard is the hunter's own.
## tests/test_help072.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Places := preload("res://sim/systems/places.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-05T00:00:00Z"
const JOIN_SECONDS := 180   # "a short time": three of the household's looks (Combat.watch, once a minute)

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["a_housemate_helps_the_player_with_a_boar", "a_defensive_housemate_stands_to", "the_player_comes_to_a_housemates_boar",
			"a_housemate_comes_to_a_housemates_boar", "a_beast_on_their_animals_is_theirs", "a_beast_nobody_fights_is_left_alone",
			"a_rabbit_hunted_at_home_is_the_hunters", "children_the_hurt_and_the_timid_stay_out", "help_says_who_joins"]
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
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
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offers)
	w.time = (w.time / Clock.DAY) * Clock.DAY + Clock.DAY + 11 * Clock.HOUR   # late morning, everyone up
	Tiers.update(w, defs)
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _free(w: World, p: Vector2i) -> bool:
	if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null:
		return false
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.alive and o.pos == p and o.tier == 1:
			return false
	return true


## A tile in the home's area with every tile within `room` free, nearest its middle.
func _yard(w: World, area: Rect2i, room := 2) -> Vector2i:
	var mid := area.get_center()
	for r in range(0, maxi(area.size.x, area.size.y)):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := mid + Vector2i(dx, dy)
				if not area.grow(-room).has_point(c):
					continue
				var ok := true
				for yy in range(-room, room + 1):
					for xx in range(-room, room + 1):
						ok = ok and _free(w, c + Vector2i(xx, yy))
				if ok:
					return c
	return Vector2i(-1, -1)


func _give(w: World, e, item: String) -> void:
	if Inventory.count(e.inventory, item) == 0:
		Inventory.add(e.inventory, item, 1)
		w.ledger_change(item, 1)


func _ready(w: World, e, intent: String, method: String, item: String) -> void:
	e.action = null
	e.combat = {}
	e.tier = 1
	e.stance = {"intent": intent, "method": method}
	e.ai.erase("no_fight_until")
	_give(w, e, item)
	for n in defs.ids("needs"):
		e.needs[n] = 100.0


func _fed(w: World) -> void:
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive:
			for n in defs.ids("needs"):
				o.needs[n] = maxf(float(o.needs[n]), 90.0)


## The yard at home in daylight: the player in it (Aggressive with a spear unless said), two grown
## housemates of fighting worth beside them, the rest of the house asleep in their beds, and a boar
## at the player's side. {w, pc, a, b, boar, home}, or {} when the world has no room for it.
func _scene(p_seed := 7, pc_intent := "aggressive", a_intent := "aggressive", beast := "boar") -> Dictionary:
	var w := _world(p_seed)
	var pc = w.pc_entity()
	var home_id := Places.home_id(w, pc)
	var area := Places.area(w, home_id)
	var at := _yard(w, area)
	if at.x < 0:
		return {}
	var house := []
	for m in Places.members(w, home_id):
		if m.id != w.pc and m.alive and Threat.fighter(w, defs, m) > 0.0:
			house.append(m)
	if house.size() < 2:
		return {}
	for m in Places.members(w, home_id):
		if m.id != w.pc and not house.slice(0, 2).has(m):
			if m.bed != null:
				m.pos = m.bed
			m.combat = {}
			m.action = {"type": "sleep", "since": w.time - Clock.HOUR, "forced": false}
	pc.pos = at
	_ready(w, pc, pc_intent, "melee", "spear")
	var a = house[0]
	var b = house[1]
	a.pos = at + Vector2i(0, 1)
	_ready(w, a, a_intent, "melee", "spear")
	b.pos = at + Vector2i(0, -2)
	_ready(w, b, "aggressive", "melee", "spear")
	var boar = Animals.spawn_at(w, defs, beast, at + Vector2i(1, 0))
	if boar == null:
		return {}
	boar.hp = 60   # (a long fight: time for the household to come to it)
	boar.hp_max = 60
	w._home_cache.clear()
	Tiers.update(w, defs)
	return {"w": w, "pc": pc, "a": a, "b": b, "boar": boar, "home": area}


## Who went for `beast` (an `engaged` with it as the target) from event `since` on.
func _went_for(w: World, beast, since := 0) -> Array:
	var out := []
	for i in range(since, w.events.size()):
		var ev = w.events[i]
		if ev.kind == "engaged" and int(ev.who[1]) == beast.id and not out.has(int(ev.who[0])):
			out.append(int(ev.who[0]))
	return out


## Runs up to `seconds` in rounds, needs met, until `done` says so (true) or time is up (false).
func _run_until(w: World, seconds: int, done: Callable) -> bool:
	var t := 0
	while t < seconds:
		Sim.run(w, defs, 10)
		t += 10
		_fed(w)
		if done.call():
			return true
	return false


## Combat.beast_on_mine, looked up (the checks run on an older tree too, for a before: none there).
func _bom(w: World, e) -> Array:
	var C = load("res://sim/systems/combat.gd")
	return C.call("beast_on_mine", w, defs, e) if C.has_method("beast_on_mine") else []


func _in_it(w: World, e, beast) -> bool:
	return int(e.combat.get("target", -1)) == beast.id or _went_for(w, beast).has(e.id)


# --- scenarios --------------------------------------------------------------------------------

## The playtest: the player attacks a boar in the yard, a grown housemate (Aggressive, a spear) at
## their side comes to it within a short time.
func a_housemate_helps_the_player_with_a_boar() -> String:
	var s := _scene()
	if s.is_empty():
		return "no scene"
	var w: World = s.w
	var boar = s.boar
	if not (s.home as Rect2i).has_point(boar.pos):
		return "the boar isn't in the yard"
	var why := Commands.apply(w, defs, {"type": "attack", "target": boar.id})
	if why != "":
		return "attack: " + why
	var bom := _bom(w, s.a)
	if not _run_until(w, JOIN_SECONDS, func(): return _in_it(w, s.a, boar)):
		return "%s stood by while the player fought the boar (%s; boar %s)" % [s.a.name, s.a.combat, boar.combat]
	if not _in_it(w, s.b, boar):
		_run_until(w, JOIN_SECONDS, func(): return _in_it(w, s.b, boar))
	if not _in_it(w, s.b, boar):
		return "%s, two tiles off, stood by too (%s)" % [s.b.name, s.b.combat]
	if not bom.has(boar):
		return "a boar the player is fighting in the yard is the housemate's fight too"
	return _problems(w)


## A Defensive housemate stands to beside the player (in the fight, holding, striking what comes in
## reach): the side's fight by their stance, as for a raider.
func a_defensive_housemate_stands_to() -> String:
	var s := _scene(7, "aggressive", "defensive")
	if s.is_empty():
		return "no scene"
	var w: World = s.w
	var a = s.a
	if Commands.apply(w, defs, {"type": "attack", "target": s.boar.id}) != "":
		return "attack refused"
	if not _run_until(w, JOIN_SECONDS, func(): return not a.combat.is_empty()):
		return "a Defensive housemate beside the player stays out of the boar fight (%s)" % [a.combat]
	if a.combat.get("flight", false):
		return "an armed Defensive housemate ran from a boar the player is fighting (%s)" % [a.combat]
	return _problems(w)


## Parity: a housemate goes for the boar beside the player; the player's side fight has it (the
## Fight toggle, the clock), and the player on Aggressive comes to it as the housemate would.
func the_player_comes_to_a_housemates_boar() -> String:
	var s := _scene()
	if s.is_empty():
		return "no scene"
	var w: World = s.w
	var pc = s.pc
	var boar = s.boar
	if Commands.apply(w, defs, {"type": "attack", "target": boar.id, "who": s.a.id}) != "":
		return "the housemate's attack refused"
	if int(s.a.combat.get("target", -1)) != boar.id:
		return "the housemate didn't go for it (%s)" % [s.a.combat]
	if Combat.side_fight(w, pc, true).is_empty():
		return "a housemate fighting a boar beside the player is no fight of the player's side"
	if not _run_until(w, JOIN_SECONDS, func(): return _in_it(w, pc, boar)):
		return "the player (Aggressive) stood by while a housemate fought the boar (%s)" % [pc.combat]
	# on Defensive the Fight toggle (join_fight) takes them into it at once, on the boar
	var s2 := _scene(7, "defensive")
	var w2: World = s2.w
	Commands.apply(w2, defs, {"type": "attack", "target": s2.boar.id, "who": s2.a.id})
	var why := Commands.apply(w2, defs, {"type": "join_fight"})
	if why != "" or int(s2.pc.combat.get("target", -1)) != s2.boar.id:
		return "the Fight toggle: %s %s" % [why, s2.pc.combat]
	return _problems(w)


## Parity among villagers: one housemate goes for the boar, the other beside them comes to it.
func a_housemate_comes_to_a_housemates_boar() -> String:
	var s := _scene()
	if s.is_empty():
		return "no scene"
	var w: World = s.w
	var pc = s.pc
	pc.pos = Vector2i(pc.pos.x - 30, pc.pos.y)   # (the player away: not part of it)
	pc.pos = Vector2i(-1, -1) if not w.map.in_bounds(pc.pos) else pc.pos
	if Commands.apply(w, defs, {"type": "attack", "target": s.boar.id, "who": s.a.id}) != "":
		return "the housemate's attack refused"
	if not _run_until(w, JOIN_SECONDS, func(): return _in_it(w, s.b, s.boar)):
		return "%s stood by while %s fought the boar (%s)" % [s.b.name, s.a.name, s.b.combat]
	return _problems(w)


## A beast going for one of the household's animals at home is the household's fight.
func a_beast_on_their_animals_is_theirs() -> String:
	var s := _scene()
	if s.is_empty():
		return "no scene"
	var w: World = s.w
	var home_id := Places.home_id(w, s.pc)
	var owner_id := int(w.place_ids.get(home_id, -1))
	var goat = Animals.spawn_at(w, defs, "goat", s.boar.pos + Vector2i(0, 1)) if defs.has("animals", "goat") else null
	if goat == null or owner_id < 0:
		return "no goat"
	goat.owner = owner_id
	goat.persistent = true
	if Livestock.place_of(w, goat) != home_id:
		return "the goat isn't the household's"
	Combat.engage(w, defs, s.boar, goat)
	if not _bom(w, s.a).has(s.boar):
		return "a boar going for the household's goat in the yard is the household's fight"
	if Combat.side_fight(w, s.pc, true).is_empty():
		return "nor the player's side's"
	return _problems(w)


## A boar in the yard that nobody is fighting is left alone (the household doesn't set on every
## beast that wanders by), as before.
func a_beast_nobody_fights_is_left_alone() -> String:
	var s := _scene()
	if s.is_empty():
		return "no scene"
	var w: World = s.w
	var boar = s.boar
	var since := w.events.size()
	for i in 18:
		Sim.run(w, defs, 10)
		_fed(w)
		if not boar.alive:
			break
		boar.pos = boar.pos if Combat.dist(boar.pos, s.pc.pos) <= 3 else s.pc.pos + Vector2i(2, 0)
	var who := _went_for(w, boar, since)
	if not who.is_empty():
		return "someone set on a boar nobody was fighting (%s)" % [who]
	if not _bom(w, s.a).is_empty():
		return "a boar nobody fights is nobody's fight"
	return _problems(w)


## A rabbit the player hunts in the yard is the player's own: no beast that fights back, nobody comes.
func a_rabbit_hunted_at_home_is_the_hunters() -> String:
	var s := _scene(7, "aggressive", "aggressive", "rabbit")
	if s.is_empty():
		return "no scene"
	var w: World = s.w
	var rabbit = s.boar
	if Commands.apply(w, defs, {"type": "attack", "target": rabbit.id}) != "":
		return "attack refused"
	if not _bom(w, s.a).is_empty():
		return "a hunted rabbit isn't the household's fight"
	if _run_until(w, 120, func(): return _in_it(w, s.a, rabbit) or _in_it(w, s.b, rabbit)):
		return "a housemate joined the player's rabbit hunt"
	return _problems(w)


## Children, the badly hurt, the laid up and those on Flee stay out of a beast fight.
func children_the_hurt_and_the_timid_stay_out() -> String:
	for case in ["child", "hurt", "flee"]:
		var s := _scene()
		if s.is_empty():
			return "no scene"
		var w: World = s.w
		var a = s.a
		s.b.pos = Vector2i(s.b.pos.x, s.b.pos.y - 40) if w.map.in_bounds(Vector2i(s.b.pos.x, s.b.pos.y - 40)) else Vector2i(s.b.pos.x, s.b.pos.y + 40)
		match case:
			"child":
				a.born = w.time - 9 * Clock.year_seconds(defs.config.calendar)
			"hurt":
				a.hp = 1
			"flee":
				a.stance = {"intent": "flee", "method": "melee"}
		if Commands.apply(w, defs, {"type": "attack", "target": s.boar.id}) != "":
			return "attack refused"
		var C = load("res://sim/systems/combat.gd")
		if C.has_method("takes_up_beasts") and C.call("takes_up_beasts", w, defs, a):
			return "%s: a boar fight is no place for them" % case
		_run_until(w, 120, func(): return false)
		if _went_for(w, s.boar).has(a.id) or int(a.combat.get("target", -1)) == s.boar.id:
			return "%s: went for the boar" % case
	return ""


## Help says who comes to a fight with a beast at home.
func help_says_who_joins() -> String:
	var text := Help.text("fighting", defs)
	if text.to_lower().find("at or near home a beast is the household's fight") < 0:
		return "Help (Fighting) doesn't say a beast fought at home is the household's fight"
	return ""
