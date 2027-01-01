extends SceneTree
## 1.6 the dead (systems/restless.gd; the designer: "dead rabbits and deer that the village have killed rise
## again and take revenge", "game feels a bit too cosy atm"): the buried come back as they were, for whoever
## they hated, or to the door of whom they loved; and the game a village has overhunted rises on sour land.
## tests/test_dead160.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_dead160.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Restless := preload("res://sim/systems/restless.gd")
const Wildlife := preload("res://sim/systems/wildlife.gd")
const Land := preload("res://sim/systems/land.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const V := "brackenford"
const SCENARIOS := ["modest_hunting_builds_nothing", "overhunting_builds_a_tally_and_it_fades", "overhunting_sours_the_land", "overhunting_alone_brings_them",
	"the_kinds_rise_in_order", "they_go_for_the_hunter", "as_they_were", "the_hated_first", "the_loved_ones_door", "then_they_come_in", "a_mended_land_forgets", "else_the_nearest",
	"a_door_holds_then_gives", "a_gate_bars_them", "no_grave_and_no_tally_no_word", "a_village_of_three_lives", "down_for_good",
	"near_and_away_alike", "a_reload_in_the_night", "the_players_own_village", "the_dead_of_an_older_world", "a_skip_ends_the_night"]

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names: Array = [String(args.only)] if args.has("only") else SCENARIOS
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg = call(name)
		msg = msg if msg is String else "a script error"
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

## A founded world just after dark, the player (near or far) from Brackenford, which nobody else visits.
func _world(near := false, p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-12-31T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.passer = {"place": V, "settled": true}
	w.time = 3 * Clock.DAY + 22 * Clock.HOUR
	var pc := w.pc_entity()
	pc.pos = _free(w, Places.area(w, V).get_center()) if near else _free(w, Places.area(w, "homestead").get_center())
	Tiers.update(w, defs)
	return w


func _reload(w: World) -> World:
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var b: World = r.world
	b._defs = defs
	b.checks = true
	return b


func _free(w: World, at: Vector2i, not_in := true) -> Vector2i:
	for r in 20:
		for y in range(at.y - r, at.y + r + 1):
			for x in range(at.x - r, at.x + r + 1):
				var p := Vector2i(x, y)
				if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null and (not not_in or w.dwelling_at(p) == null):
					return p
	return at


func _pe(w: World, place: String):
	return w.entities[int(w.place_ids[place])]


func _sour(w: World, place: String, sev: float) -> void:
	var c := Strain.cfg(defs)
	_pe(w, place).ai["strain"] = roundi((float(c.felt_from) + sev * (float(c.full_at) - float(c.felt_from))) * 1000.0)


func _folk(w: World, place := V) -> Array:
	return Places.members(w, place).filter(func(o): return o.kind == "person" and o.alive and o.pos != null)


func _make(w: World, place: String) -> Entity:
	var e := Entity.new()
	e.id = w.new_id()
	e.kind = "person"
	e.name = "Old %d" % e.id
	e.people = "human"
	e.born = w.time - 40 * Clock.year_seconds(defs.config.calendar)
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	e.hp_max = 6
	e.hp = 6
	e.persistent = true
	e.tier = 2
	e.pos = _free(w, Places.area(w, place).get_center())
	w.add(e)
	return e


## Brackenford's people, made up to `n`, each with a bed there.
func _village(w: World, n: int) -> Array:
	while _folk(w).size() < n:
		var e := _make(w, V)
		var b := Places.free_bed(w, defs, Places.area(w, V))
		if b.x < 0:
			var at := _open(w, Places.area(w, V).get_center(), 2)
			w.add_structure(defs, "hut", at)
			b = Places.free_bed(w, defs, Places.area(w, V))
		e.bed = b
		Social.form(w, "home", e.id, w.place_ids[V], {}, true)
	Tiers.update(w, defs)
	return _folk(w)


## A tile with open walkable ground `r` tiles round it.
func _open(w: World, about: Vector2i, r: int) -> Vector2i:
	for d in range(0, 60):
		for a in 24:
			var p: Vector2i = about + Vector2i(Vector2(d, 0).rotated(a * TAU / 24.0))
			var all := true
			for y in range(-r, r + 1):
				for x in range(-r, r + 1):
					var q := p + Vector2i(x, y)
					all = all and w.map.in_bounds(q) and w.map.walkable(q) and w.structure_at(q) == null
			if all:
				return p
	return Vector2i(-1, -1)


## Someone who died at `place`, by the real road, buried just outside it: [the dead, their grave].
## `set_up` is given them alive.
func _bury(w: World, place: String, set_up := Callable()) -> Array:
	var e := _make(w, place)
	e.hp_max = 12
	e.hp = 12
	if set_up.is_valid():
		set_up.call(e)
	Needs.die(w, defs, e, "wounds")
	return [e, _grave(w, place, e)]


func _grave(w: World, place: String, e) -> Dictionary:
	var a: Rect2i = Places.area(w, place)
	for y in range(a.position.y, a.end.y + 14):
		for x in range(a.end.x + 2, a.end.x + 12):
			var p := Vector2i(x, y)
			if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null and w.map.walkable(p + Vector2i(0, 1)) and w.structure_at(p + Vector2i(0, 1)) == null and Strain.place_at(w, defs, p) == place:
				var g: Dictionary = w.add_structure(defs, "grave_marker", p)
				g["of"] = e.id
				e.ai["grave"] = int(g.id)
				return g
	return {}


func _think_of(w: World, a, b, r: float) -> void:
	w.opinions[Vector2i(a.id, b.id)] = r


## The night comes up, no roll: `graves` and `game` rise at once, and the event.
func _night(w: World, place: String, sev: float, graves: Array, game := {}) -> Dictionary:
	_sour(w, place, sev)
	var from := w.events.size()
	Restless.rise(w, defs, place, sev, graves, graves.size(), game)
	var got: Array = w.events.slice(from).filter(func(ev): return String(ev.kind) == "restless_dead")
	return got[-1] if not got.is_empty() else {}


func _hunt_out(w: World, place: String, kind: String, taken: float, by := -1) -> void:
	var middle: Vector2i = Places.area(w, place).get_center()
	var cells := _cells(w, middle, kind)
	for c in cells:
		Wildlife._put(w, defs, kind, c, Wildlife.carry(w, defs, kind, c) * 0.05)
	Restless.took(w, defs, place, kind, cells[0], taken, by)


func _cells(w: World, middle: Vector2i, kind: String) -> Array:
	var out := []
	var size: int = Land.cell_size(defs)
	for r in range(0, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := middle + Vector2i(dx, dy) * size
				if maxi(absi(dx), absi(dy)) == r and w.map.in_bounds(p):
					var c: int = Land.cell_of(w, defs, p)
					if Wildlife.carry(w, defs, kind, c) >= 1.0:
						out.append(c)
	return out


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p.slice(0, 4)]


func _up(w: World) -> Array:
	return w.entities.values().filter(func(e): return e.ai.has("restless") and e.alive)


## The night is put on whoever is asked for, with everyone of the place standing still by their beds.
func _to(w: World, to, why := "hated") -> void:
	for e in _up(w):
		e.ai.restless.to = to.id
		e.ai.restless.why = why


# --- the game ------------------------------------------------------------------------------------

func modest_hunting_builds_nothing() -> String:
	var w := _world()
	var hunter = _folk(w)[0]
	var cells := _cells(w, Places.area(w, V).get_center(), "rabbit")
	# a year of a steady hand: a rabbit every other day and a deer a month, off the nearest good ground
	for d in 96:
		w.time += Clock.DAY
		Wildlife.day(w, defs)
		Restless.day(w, defs)
		if d % 2 == 0:
			var best: int = cells[0]
			for c in cells.slice(0, 9):
				if Wildlife.number(w, defs, "rabbit", c) > Wildlife.number(w, defs, "rabbit", best):
					best = c
			Wildlife.take(w, defs, "rabbit", best, 1.0, V, hunter.id)
	var pe = _pe(w, V)
	if pe.ai.has("game") and not pe.ai.game.n.is_empty():
		return "a rabbit every other day built a tally: %s" % [pe.ai.game]
	if int(pe.ai.get("strain", 0)) != 0:
		return "it soured the land: %s" % pe.ai.strain
	if not Restless.rising(w, defs, V, 1.0).is_empty():
		return "something would rise on the worst land"
	return ""


func overhunting_builds_a_tally_and_it_fades() -> String:
	var w := _world()
	var hunter = _folk(w)[0]
	_hunt_out(w, V, "rabbit", 10.0, hunter.id)
	var pe = _pe(w, V)
	var n := int(pe.ai.get("game", {}).get("n", {}).get("rabbit", 0))
	if n < 500 or n > 1000:
		return "ten rabbits off emptied ground counted %d hundredths" % n
	if int(pe.ai.game.by.get(str(hunter.id), 0)) != 1000:
		return "not laid to the hunter: %s" % [pe.ai.game.by]
	var half := int(Restless.cfg(defs).game.rabbit.half_days)
	for d in half:
		Restless.day(w, defs)
	var left := int(pe.ai.game.n.rabbit)
	if absi(left - n / 2) > n / 10:
		return "after %d days %d of %d is left (want about half)" % [half, left, n]
	for d in half * 12:
		Restless.day(w, defs)
	return "" if not pe.ai.has("game") else "it never went: %s" % [pe.ai.game]


func overhunting_sours_the_land() -> String:
	var w := _world()
	var size := Strain.strain_of(w, V)
	_hunt_out(w, V, "deer", 2.0)
	var got := Strain.strain_of(w, V) - size
	if got <= 0.0:
		return "two deer off emptied ground soured nothing"
	if got > float(Strain.cfg(defs).full_at) / 2.0:
		return "two deer took the land half way to sick: %.1f" % got
	return ""


## No magic and no pits: four or five people hunting all day, every day, in the five nearest stretches, by their own
## rounds (a round is a third of a rabbit while there are plenty), until they walk.
func overhunting_alone_brings_them() -> String:
	var w := _world()
	var hunter = _folk(w)[0]
	var cells := _cells(w, Places.area(w, V).get_center(), "rabbit").slice(0, 5)
	var by_day := -1
	var told := []
	for d in 96:
		w.time += Clock.DAY
		for c in cells:
			Land.draw(w, defs, "hunt_small_game", c, 4.0, V, hunter.id)
		Strain.day(w, defs)
		told.append("%d: %.1f, %s" % [d, Strain.strain_of(w, V), _pe(w, V).ai.get("game", {}).get("n", {})])
		if by_day < 0 and Restless.can_rise(w, defs, V):
			by_day = d + 1
	if by_day < 0:
		return "a year of it, and the land is at %.2f with %s: nothing can rise: %s (%s)" % [Strain.severity(w, defs, V), _pe(w, V).ai.get("game"), told.slice(0, 30), cells.map(func(c): return Wildlife.carry(w, defs, "rabbit", c))]
	if by_day < 7:
		return "%d days of it is enough" % by_day
	if w.events.filter(func(ev): return String(ev.kind) == "restless_dead" and int(ev.data.get("game", {}).get("rabbit", 0)) > 0).is_empty():
		return "it could from day %d, and never did" % by_day
	print("  they could rise from day %d" % by_day)
	return ""


func the_kinds_rise_in_order() -> String:
	var w := _world()
	_pe(w, V).ai["game"] = {"n": {"rabbit": 2000, "deer": 2000, "boar": 2000}, "by": {}}
	var seen := []
	for i in range(0, 101):
		for k in Restless.rising(w, defs, V, float(i) / 100.0):
			if not k in seen:
				seen.append(k)
	if seen != ["rabbit", "deer", "boar"]:
		return "they rise in this order as the land worsens: %s" % [seen]
	if not Restless.rising(w, defs, V, 0.5).is_empty():
		return "they rise on land half sour"
	var some := Restless.rising(w, defs, V, 0.8)
	var most := Restless.rising(w, defs, V, 1.0)
	if int(some.get("rabbit", 0)) > int(most.rabbit) or int(most.rabbit) <= int(most.deer) or int(most.deer) < int(most.boar):
		return "the numbers don't follow: %s then %s" % [some, most]
	_pe(w, V).ai.game.n.rabbit = 200
	if int(Restless.rising(w, defs, V, 1.0).rabbit) >= int(most.rabbit):
		return "a tenth of the tally raises as many"
	return ""


func they_go_for_the_hunter() -> String:
	for near in [true, false]:
		var w := _world(near)
		var folk := _village(w, 4)
		var hunter = folk[-1]
		_hunt_out(w, V, "rabbit", 12.0, hunter.id)
		var before := int(_pe(w, V).ai.game.n.rabbit)
		var ev := _night(w, V, 1.0, [], Restless.rising(w, defs, V, 1.0))
		if ev.is_empty() or int(ev.data.get("game", {}).get("rabbit", 0)) < 1:
			return "no rabbits rose (near %s): %s" % [near, ev]
		if int(_pe(w, V).ai.game.n.get("rabbit", 0)) != before - int(ev.data.game.rabbit) * 100:
			return "what rose isn't off the tally"
		if near:
			for e in _up(w):
				if e.kind != "animal" or not e.hostile or int(e.ai.restless.to) != hunter.id:
					return "%s isn't after the hunter: %s" % [e.name, e.ai]
			var p := _problems(w)
			if p != "":
				return p
		else:
			for id in ev.who:
				var s = w.dwelling_at(hunter.bed) if hunter.bed != null else null
				var o = w.entities[int(id)]
				if o != hunter and (s == null or o.bed == null or w.dwelling_at(o.bed) != s):
					return "%s was troubled, who neither hunted nor lives with who did" % o.name
	var w2 := _world(true)   # nobody's in particular: the village's people
	_hunt_out(w2, V, "rabbit", 12.0)
	_night(w2, V, 1.0, [], Restless.rising(w2, defs, V, 1.0))
	var ids := _folk(w2).map(func(o): return o.id)
	for e in _up(w2):
		if not int(e.ai.restless.to) in ids:
			return "with no hunter known, one goes for somebody outside the village"
	return "" if not _up(w2).is_empty() else "nothing rose with no hunter known"


# --- the buried ----------------------------------------------------------------------------------

func as_they_were() -> String:
	var w := _world(true)
	var arm := "iron_spear" if defs.has("items", "iron_spear") else "spear"
	var got := _bury(w, V, func(e):
		e.attributes["strength"] = 14
		e.attributes["dexterity"] = 13
		e.skills = {"melee": 9.0, "ranged": 2.0}
		e.stance = {"intent": "defensive", "method": "melee"}
		Inventory.add(e.inventory, arm, 1)
		w.ledger_change(arm, 1))
	var dead = got[0]
	if String(dead.ai.get("unfinished", {}).get("arm", "")) != arm:
		return "what they fought with isn't noted: %s" % [dead.ai.get("unfinished")]
	_night(w, V, 0.6, [got[1]])
	var up := _up(w)
	if up.size() != 1:
		return "%d rose" % up.size()
	var e = up[0]
	if int(e.attributes.strength) != 14 or int(e.attributes.dexterity) != 13 or float(e.skills.get("melee", 0.0)) != 9.0:
		return "not as they were: %s %s" % [e.attributes, e.skills]
	if String(Combat.weapon_of(defs, e, "melee").get("item", arm)) != arm or Inventory.count(e.inventory, arm) != 1:
		return "not carrying a %s: %s" % [arm, e.inventory]
	if e.hp_max <= int(Strain.RISEN_HP) or e.hp_max != roundi(12.0 * (0.5 + 0.6)):
		return "%d HP, of 12 in life" % e.hp_max
	var p := _problems(w)
	if p != "":
		return "risen: " + p
	Restless.settle_all(w)
	p = _problems(w)
	if p != "":
		return "gone: " + p
	_night(w, V, 1.0, [got[1]])
	if _up(w)[0].hp_max <= e.hp_max:
		return "no tougher on worse land"
	# struck down at last: dust, with what they held
	var foe = _folk(w)[0]
	Combat._kill(w, defs, foe, _up(w)[0])
	return _problems(w)


func the_hated_first() -> String:
	var w := _world(true)
	var folk := _village(w, 3)
	var got := _bury(w, V, func(e):
		_think_of(w, e, folk[0], 70.0)
		_think_of(w, e, folk[1], -30.0)
		_think_of(w, e, folk[2], -70.0))
	var u: Dictionary = got[0].ai.unfinished
	if u.hated != [folk[2].id, folk[1].id] or not folk[0].id in u.loved:
		return "noted wrong: %s" % [u]
	_night(w, V, 0.8, [got[1]])
	var e = _up(w)[0]
	if int(e.ai.restless.to) != folk[2].id or String(e.ai.restless.why) != "hated" or not e.hostile:
		return "after %s" % [e.ai.restless]
	Restless.settle_all(w)
	Needs.die(w, defs, folk[2], "wounds")   # the worst of them dead: the next
	_night(w, V, 0.8, [got[1]])
	if int(_up(w)[0].ai.restless.to) != folk[1].id:
		return "with the worst-hated dead, not after the next"
	return ""


func the_loved_ones_door() -> String:
	for near in [true, false]:
		var w := _world(near)
		var love = _folk(w).filter(func(o): return o.bed != null and w.dwelling_at(o.bed) != null)[0]
		var got := _bury(w, V, func(e): _think_of(w, e, love, 80.0))
		love.needs["rest"] = 80.0
		love.needs["safety"] = 80.0
		var hp: int = love.hp
		if near:
			love.pos = love.bed
			love.action = null
			Tiers.update(w, defs)
		var ev := _night(w, V, 0.9, [got[1]])
		if near:
			var e = _up(w)[0]
			if e.hostile or String(e.ai.restless.why) != "loved":
				return "came in anger to one they loved: %s" % [e.ai.restless]
			for i in 240:
				w.time += 60
				love.pos = love.bed
				Restless.minute(w, defs, e)
				if not Restless.night_of(w, e).doors.is_empty():
					break
			var home = w.dwelling_at(love.bed)
			if not Doors.rect(defs, home).grow(1).has_point(e.pos) or w.dwelling_at(e.pos) != null:
				return "never came to stand at the door: %s, the door %s" % [e.pos, home.pos]
			for i in 400:
				Restless.minute(w, defs, e)
			if not Restless.night_of(w, e).open.is_empty():
				return "broke the door of one they loved"
			if w.events.filter(func(x): return String(x.kind) == "dead_at_door" and bool(x.data.loved)).size() != 1:
				return "the door isn't told once"
		elif not love.id in ev.data.get("scared", []) or not ev.data.get("killed", []).is_empty() or not ev.data.get("hurt", []).is_empty():
			return "away, they weren't only scared: %s" % [ev]
		if love.needs["rest"] >= 80.0 or love.needs["safety"] >= 80.0 or love.moodlets.is_empty():
			return "it cost them nothing (near %s): %s" % [near, love.needs]
		if love.hp != hp:
			return "it hurt them"
	return ""


## The warning unheeded: risen again from land still sour, the one who stood at the door comes in for the one they loved.
func then_they_come_in() -> String:
	for near in [true, false]:
		var w := _world(near)
		var love = _folk(w).filter(func(o): return o.bed != null and w.dwelling_at(o.bed) != null)[0]
		var got := _bury(w, V, func(e): _think_of(w, e, love, 80.0))
		got[0].attributes["strength"] = 30   # (a door that gives before dawn)
		if near:
			love.pos = love.bed
			love.action = null
			Tiers.update(w, defs)
		_night(w, V, 0.9, [got[1]])
		if near:
			for i in 400:
				love.pos = love.bed
				Restless.minute(w, defs, _up(w)[0])
			if not Restless.night_of(w, _up(w)[0]).open.is_empty():
				return "the first night, and the door is broken"
		if not int(got[0].id) in _pe(w, V).ai.get(Restless.STOOD, []):
			return "stood there, and it isn't remembered (near %s)" % near
		Restless._all_go(w, _pe(w, V))
		w = _reload(w)
		love = w.entities[love.id]
		w.time += Clock.DAY
		var hp: int = love.hp
		if near:
			love.pos = love.bed
			love.action = null
			Tiers.update(w, defs)
		var ev := _night(w, V, 0.9, [_grave_of(w, got[0].id)])
		if near:
			var e = _up(w)[0]
			if String(e.ai.restless.why) != "missed" or not e.hostile or int(e.ai.restless.to) != love.id:
				return "the second night they come for: %s, hostile %s" % [e.ai.restless, e.hostile]
			for i in 400:
				love.pos = love.bed
				Restless.minute(w, defs, e)
				if not Restless.night_of(w, e).open.is_empty():
					break
			if Restless.night_of(w, e).open.is_empty():
				return "the second night, and the door still holds against Strength 30"
		elif love.alive and love.hp == hp and love.wounds == 0:
			return "away, the second night did no harm: %s" % [ev]
		var bad := _problems(w)
		if bad != "":
			return bad
	return ""


## Land that has mended forgets who stood at whose door: they would only stand there again.
func a_mended_land_forgets() -> String:
	var w := _world(false)
	var love = _folk(w).filter(func(o): return o.bed != null and w.dwelling_at(o.bed) != null)[0]
	var got := _bury(w, V, func(e): _think_of(w, e, love, 80.0))
	_night(w, V, 0.9, [got[1]])
	if not int(got[0].id) in _pe(w, V).ai.get(Restless.STOOD, []):
		return "stood there, and it isn't remembered"
	_sour(w, V, 0.2)
	Strain.day(w, defs)
	if _pe(w, V).ai.has(Restless.STOOD):
		return "the land is well again, and it still remembers"
	w.time += Clock.DAY
	var ev := _night(w, V, 0.9, [got[1]])
	return "" if ev.data.why.has("loved") and ev.data.killed.is_empty() and ev.data.hurt.is_empty() else "risen anew they came in: %s" % [ev.data]


func _grave_of(w: World, of: int) -> Dictionary:
	for s in w.structures:
		if String(s.type) == "grave_marker" and int(s.get("of", -1)) == of:
			return s
	return {}


func else_the_nearest() -> String:
	var w := _world(true)
	var got := _bury(w, V, func(e): _think_of(w, e, _folk(w)[0], 45.0))   # (a friend, no more: no love, and no grudge)
	if not got[0].ai.unfinished.hated.is_empty() or not got[0].ai.unfinished.loved.is_empty():
		return "one who only liked a neighbour noted %s" % [got[0].ai.unfinished]
	_night(w, V, 0.8, [got[1]])
	var e = _up(w)[0]
	if int(e.ai.restless.to) != Restless._nearest(w, e.pos, 60) or String(e.ai.restless.why) != "near":
		return "%s" % [e.ai.restless]
	return ""


# --- doors, gates, and the end of it ----------------------------------------------------------------

func a_door_holds_then_gives() -> String:
	var w := _world(true)
	var o = _folk(w).filter(func(x): return x.bed != null and w.dwelling_at(x.bed) != null)[0]
	var s = w.dwelling_at(o.bed)
	var got := _bury(w, V, func(e): _think_of(w, e, o, -80.0))
	_night(w, V, 0.8, [got[1]])
	var e = _up(w)[0]
	e.pos = Restless._doorstep(w, defs, Doors.rect(defs, s), e.pos)
	o.pos = o.bed
	if bool(Doors.door(w, defs, s, e).open) or not Restless.shut_off(w, defs, e, o):
		return "a lived-in house stands open to the dead"
	var mins := 0
	while mins < 24 * 60 and Restless.night_of(w, e).get("open", []).is_empty():
		mins += 1
		o.pos = o.bed
		if not e.combat.is_empty():
			return "at blows through a shut door after %d minutes" % mins
		Restless.minute(w, defs, e)
	var want := Restless.holds(defs, s) / Restless.push(defs, e) * 60.0
	if absf(float(mins) - want) > want * 0.1 + 2.0:
		return "the door gave after %d minutes, not %.0f" % [mins, want]
	if mins < 90 or mins > 9 * 60:
		return "a %s held %d minutes" % [s.type, mins]
	if not bool(Doors.door(w, defs, s, e).open):
		return "given, and still shut"
	for i in 30:
		if not e.combat.is_empty():
			break
		o.pos = o.bed
		Restless.minute(w, defs, e)
	if e.combat.is_empty():
		return "inside, and never came to blows"
	var rabbit = Restless._beast(w, defs, "rabbit", _free(w, o.pos), V, o.id, "hunter", 1.0)
	if Restless.holds(defs, s) / (Restless.push(defs, rabbit) * float(Restless.cfg(defs).game.rabbit.most)) < 10.0:
		return "a rush of rabbits breaks a door in within a night"
	return ""


func a_gate_bars_them() -> String:
	var w := _world()
	var o = _folk(w)[0]
	var got := _bury(w, V)
	_night(w, V, 0.8, [])
	var e = Restless._person(w, defs, got[1], V, 0.8)
	for hostile in [true, false]:
		e.hostile = hostile
		if not Doors.hostile_walker(e):
			return "walks in at a gate (hostile %s)" % hostile
	# a ring of palisade with a gate in it round one of them out in the open
	var at := _open(w, Places.area(w, V).get_center() + Vector2i(24, 0), 4)
	if at.x < 0:
		return "no open ground to wall"
	for y in range(-2, 3):
		for x in range(-2, 3):
			if maxi(absi(x), absi(y)) == 2:
				w.add_structure(defs, "wooden_gate" if x == 0 and y == 2 else "palisade_post", at + Vector2i(x, y))
	o.pos = at
	o.bed = null
	o.tier = 2
	e.pos = at + Vector2i(0, 4)
	e.hostile = true
	for i in 60:
		Restless._step(w, defs, e, at, 1)
	if maxi(absi(e.pos.x - at.x), absi(e.pos.y - at.y)) <= 2:
		return "one got in by the gate at once: %s, the middle %s" % [e.pos, at]
	var pe = _pe(w, V)
	pe.ai["sour_night"] = {"t": w.time, "owed": 1, "paid": 0, "up": [e.id], "doors": {}, "open": []}
	var gate = w.gate_at(at + Vector2i(0, 2))
	var want := Restless.holds(defs, gate) / Restless.push(defs, e) * 60.0
	var mins := 0
	while mins < 1000 and maxi(absi(e.pos.x - at.x), absi(e.pos.y - at.y)) >= 2:
		mins += 1
		Restless._step(w, defs, e, at, 1)
	if absf(float(mins) - want) > want * 0.1 + 5.0:
		return "the gate held %d minutes, not %.0f: %s at %s, the gate %s, %s; way %s" % [mins, want, e.ai.restless, e.pos, gate.pos, pe.ai.sour_night, Doors.route(w, defs, e, e.pos, at)]
	e.pos = at + Vector2i(0, 4)
	e.ai.restless.to = o.id
	for why in ["loved", "hated"]:
		for given in [[int(want) - 30, false], [int(want) + 60, true]]:
			e.ai.restless.why = why
			pe.ai["sour_night"] = {"t": w.time, "owed": 1, "paid": 0, "up": [e.id], "doors": {}, "open": []}
			if not o.alive:
				return "dead too soon"
			var out := Restless.away(w, defs, pe, [e], given[0])
			if (out.hurt + out.killed + out.scared).is_empty() == (given[1] and why == "hated"):
				return "away, %s, with %d minutes of night: %s" % [why, given[0], out]
	return ""


func no_grave_and_no_tally_no_word() -> String:
	var w := _world()
	for s in w.structures:
		if s.has("of"):
			return "a new world has graves already"
	_sour(w, V, 1.0)
	if Strain.effect_words(w, defs, V, false).contains("restless") or Restless.can_rise(w, defs, V):
		return "told the dead are restless with nothing to rise: %s" % Strain.effect_words(w, defs, V, false)
	var t0 := w.events.size()
	for i in 20:
		_sour(w, V, 1.0)
		Strain.day(w, defs)
	if not w.events.slice(t0).filter(func(ev): return String(ev.kind) == "restless_dead").is_empty():
		return "something rose out of nothing"
	for o in w.living_people():
		for it in o.ai.get("news", []):
			if String(it.get("k", "")) == "strained" and it.has("d"):
				return "the news says so"
	_pe(w, V).ai["game"] = {"n": {"rabbit": 1000}, "by": {}}
	if not Strain.effect_words(w, defs, V, false).contains("restless"):
		return "with rabbits to rise, nothing is said"
	_pe(w, V).ai.erase("game")
	var got := _bury(w, V)
	if not Strain.effect_words(w, defs, V, false).contains("restless"):
		return "with a grave there, nothing is said"
	got[0].ai["laid"] = 1
	return "" if not Restless.can_rise(w, defs, V) else "one laid to rest can still rise"


func a_village_of_three_lives() -> String:
	var worst := 0
	var hurt := 0
	for sd in 8:
		var w := _world(false, 20 + sd)
		var folk := _village(w, 3)
		var graves := []
		for i in 3:
			graves.append(_bury(w, V, func(e):
				e.attributes["strength"] = 15
				e.skills = {"melee": 12.0}
				Inventory.add(e.inventory, "spear", 1)
				w.ledger_change("spear", 1)
				for o in folk:
					_think_of(w, e, o, -60.0))[1])
		_hunt_out(w, V, "boar", 6.0, folk[0].id)
		var ev := _night(w, V, 1.0, graves, {"boar": 2})
		var dead := folk.filter(func(o): return not o.alive).size()
		worst = maxi(worst, dead)
		hurt += ev.data.get("hurt", []).size() + dead
		var p := _problems(w)
		if p != "":
			return p
	if worst > 1:
		return "a night took %d of three" % worst
	return "" if hurt > 0 else "three swordsmen and two boars harmed nobody in eight worlds"


func down_for_good() -> String:
	var w := _world(true)
	var a := _bury(w, V)
	var b := _bury(w, V)
	_night(w, V, 0.8, [a[1], b[1]])
	var up := _up(w)
	var foe = _folk(w)[0]
	var deaths := w.events.filter(func(ev): return String(ev.kind) == "died").size()
	for e in up:
		if int(e.ai.restless.of) == a[0].id:
			Combat._kill(w, defs, foe, e)
			if not w.obituaries.filter(func(x): return int(x.get("id", -1)) == e.id).is_empty():
				return "a second obituary"
		else:
			Restless.lay(w, e)
	if w.events.filter(func(ev): return String(ev.kind) == "died").size() != deaths:
		return "died twice"
	if not a[0].ai.has("laid") or not b[0].ai.has("laid"):
		return "not down for good"
	if not Restless.unquiet(w, [a[1], b[1]]).is_empty():
		return "their graves are unquiet still"
	w.time = (Clock.day(w.time) + 1) * Clock.DAY + 7 * Clock.HOUR
	for e in up:
		e.combat = {}
	Strain.hour(w, defs)
	for e in up:
		if w.entities.has(e.id):
			return "still about at seven"
	return _problems(w)


## The same night by both roads, over many worlds: lived a minute at a time beside the player, and settled away.
func near_and_away_alike() -> String:
	var args := Args.parse()
	var got := {true: [0, 0], false: [0, 0]}
	var n := 14
	for near in [true, false]:
		for sd in n:
			var w := _world(near, 40 + sd)
			var pc := w.pc_entity()
			w.time = 4 * Clock.DAY + 600   # (the dead rise at the day's turn: everyone abed, the player asleep too, in the open)
			var folk := _village(w, 5)
			if not folk.has(pc):
				folk.append(pc)
			for x in folk:
				if x.bed != null and x != pc:
					x.pos = x.bed
				if near:
					Sim.start_sleep(w, x, false)
			w.checks = near   # (sleep outside the bubble is the hour's: set by hand here)
			Tiers.update(w, defs)
			var o = folk.filter(func(x): return x != pc and x.bed != null and w.dwelling_at(x.bed) != null)[sd % 2]
			var graves := []
			for i in 2:
				graves.append(_bury(w, V, func(e):
					e.attributes["strength"] = 14
					e.skills = {"melee": 6.0}
					Inventory.add(e.inventory, "spear", 1)
					w.ledger_change("spear", 1)
					_think_of(w, e, o, -70.0))[1])
			var was := {}
			for x in folk:
				was[x.id] = int(x.hp) + int(x.attributes.strength)
			_night(w, V, 0.9, graves)
			if near:
				pc.ai["offered_at"] = w.time
				var until: int = Clock.day(w.time) * Clock.DAY + 7 * Clock.HOUR
				while w.time < until and pc.alive and not _up(w).is_empty():
					Sim.run(w, defs, 600)
			var low := 0
			var dead := 0
			for x in folk:
				if not x.alive:
					dead += 1
				elif not x.injuries.is_empty() or int(x.hp) + int(x.attributes.strength) < was[x.id]:
					low += 1
			if args.has("tell"):
				print("  near %s seed %d after %s home %s: %s" % [near, 40 + sd, o.id, w.dwelling_at(o.bed).type, w.events.filter(func(ev): return String(ev.kind) in ["restless_dead", "dead_at_door", "door_broken", "restless_felled", "restless_gone", "killed", "died"]).slice(-9).map(func(ev): return [ev.t / 60 % 1440, ev.kind, ev.who])])
			got[near][0] += dead
			got[near][1] += low
			var p := _problems(w)
			if p != "":
				return "near %s, seed %d: %s" % [near, 40 + sd, p]
	print("  near: %d killed, %d hurt; away: %d killed, %d hurt (of %d nights each)" % [got[true][0], got[true][1], got[false][0], got[false][1], n])
	var a: int = got[true][0] + got[true][1]
	var b: int = got[false][0] + got[false][1]
	if a == 0 or b == 0:
		return "a night of two spearmen harms nobody one way: near %s, away %s" % [got[true], got[false]]
	return "" if maxi(a, b) <= mini(a, b) * 2 + 2 else "near %s and away %s are nothing alike" % [got[true], got[false]]


func a_reload_in_the_night() -> String:
	var w := _world(true)
	var o = _folk(w)[0]
	var got := _bury(w, V, func(e): _think_of(w, e, o, -70.0))
	_hunt_out(w, V, "rabbit", 12.0, o.id)
	_night(w, V, 0.9, [got[1]], {"rabbit": 3})
	Sim.run(w, defs, 20 * 60)
	var b := _reload(w)
	var ja := Codec.to_json(Codec.to_dict(w, defs, "t"))
	var jb := Codec.to_json(Codec.to_dict(b, defs, "t"))
	if ja != jb:
		for i in mini(ja.length(), jb.length()):
			if ja[i] != jb[i]:
				return "the save isn't the same after a reload: %s, then %s" % [ja.substr(maxi(0, i - 120), 200), jb.substr(maxi(0, i - 120), 200)]
	if _up(b).size() != _up(w).size() or _up(w).is_empty():
		return "%d about, %d after a reload" % [_up(w).size(), _up(b).size()]
	for x in [w, b]:
		Sim.run(x, defs, 2 * Clock.HOUR)
	var pa := _up(w).map(func(e): return [e.id, e.pos, e.hp, e.ai.restless])
	var pb := _up(b).map(func(e): return [e.id, e.pos, e.hp, e.ai.restless])
	if str(pa) != str(pb):
		return "two hours on they differ: %s and %s" % [pa, pb]
	return _problems(b)


func the_players_own_village() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_id(w, pc)
	if home == "":
		return "the player has no home here"
	_hunt_out(w, home, "rabbit", 12.0, pc.id)
	if int(_pe(w, home).ai.game.by.get(str(pc.id), 0)) != 1200:
		return "the player's hunting isn't laid to them"
	var got := _bury(w, home, func(e): _think_of(w, e, pc, -80.0))
	var ev := _night(w, home, 1.0, [got[1]], {"rabbit": 3})
	if not bool(ev.data.get("risen", false)):
		return "not there in the flesh"
	for e in _up(w):
		if int(e.ai.restless.to) != pc.id:
			return "%s isn't after the player" % e.name
	var words := EventText.sentence(ev, w, defs)
	if not words.contains("rabbits"):
		return "told as: %s" % words
	# a live rabbit struck down on emptied ground counts for the player, by the one road every kill takes
	var before := int(_pe(w, home).ai.game.by[str(pc.id)])
	var r = load("res://sim/systems/animals.gd").spawn_at(w, defs, "rabbit", _free(w, pc.pos))
	Combat._kill(w, defs, pc, r)
	if int(_pe(w, home).ai.game.by[str(pc.id)]) != before + 100:
		return "a rabbit the player kills isn't counted: %d then %s" % [before, _pe(w, home).ai.game]
	return ""


func the_dead_of_an_older_world() -> String:
	var w := _world(true)
	var folk := _folk(w)
	var got := _bury(w, V, func(e): e.skills = {"ranged": 5.0, "melee": 1.0})
	got[0].ai.erase("unfinished")
	_think_of(w, got[0], folk[1], -40.0)
	var b := _reload(w)
	var g: Dictionary = b.structures.filter(func(s): return int(s.get("of", -1)) == got[0].id)[0]
	_night(b, V, 0.8, [g])
	var e = _up(b)[0]
	if int(e.ai.restless.to) != folk[1].id or Inventory.count(e.inventory, "sling") != 1:
		return "after %s with %s" % [e.ai.restless, e.inventory]
	return _problems(b)


func a_skip_ends_the_night() -> String:
	var w := _world(true)
	var got := _bury(w, V)
	_night(w, V, 0.8, [got[1]])
	Restless.settle_all(w)
	if not _up(w).is_empty() or _pe(w, V).ai.has("sour_night"):
		return "still up"
	w.pc_entity().pos = _free(w, Places.area(w, "homestead").get_center())   # a night walked away from
	_night(w, V, 0.8, [got[1]])
	return _problems(w)
