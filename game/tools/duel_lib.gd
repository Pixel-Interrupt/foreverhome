extends RefCounted
## Scripted fights for balance (0.42, piece A): a wolf against a villager with a kit, two
## villagers against each other, a band of three against a household of four. Each sets the
## fight up in the open, away from every place (wolves give up at a settlement), and runs it
## minute by minute until it's over. Used by tools/duels.gd (the report over many seeds) and
## tools/check_arms.gd (its balance checks). Only World, Combat and Animals: it runs on an
## older tree too, for a before-and-after (items an older tree lacks are skipped by the caller).

const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")


static func world(defs, p_seed: int) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", false)
	w.checks = true
	return w


## A villager (not the player) at `pos`: Strength/Dexterity/Willpower 10 unless `attrs` says,
## melee `skill`, carrying `kit`, in a stance.
static func person(w: World, defs, name: String, pos: Vector2i, kit: Array, intent: String, method: String, attrs := {}, skill := 0.0):
	var e = w._place_person(defs, {"name": name, "age_years": 30, "pos": [pos.x, pos.y], "bed": [pos.x, pos.y], "attributes": attrs})
	for item in kit:
		Inventory.add(e.inventory, String(item), 1)
		w.ledger_change(String(item), 1)
	if skill > 0.0:
		e.skills["melee"] = skill
		e.skills["ranged"] = skill
	e.stance = {"intent": intent, "method": method}
	return e


## Runs minute by minute, the people's needs kept met, until nobody's fighting.
static func until_over(w: World, defs, minutes: int) -> void:
	for i in minutes:
		Sim.run(w, defs, 60)
		var fighting := false
		for id in w.entity_ids():
			var o = w.entities[id]
			if o.kind == "person" and o.alive:
				for n in defs.ids("needs"):
					o.needs[n] = 100.0
			if o.alive and not o.combat.is_empty():
				fighting = true
		if not fighting:
			return


## A walkable, empty tile outside every place's area, `margin` clear of it, near `from`, with
## room around it (every tile within `room` walkable and empty).
static func wild_tile(w: World, from: Vector2i, margin := 14, room := 4) -> Vector2i:
	for r in range(1, 160):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if not _open(w, p, room):
					continue
				var clear := true
				for pl in w.map.places:
					if _dist_to(Places.area(w, pl.id), p) < margin:
						clear = false
				if clear:
					return p
	return Vector2i(-1, -1)


static func _open(w: World, p: Vector2i, room: int) -> bool:
	for dy in range(-room, room + 1):
		for dx in range(-room, room + 1):
			var q := p + Vector2i(dx, dy)
			if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null or w.warmth_at(q) > 0.0:
				return false
	return true


static func _dist_to(r: Rect2i, p: Vector2i) -> int:
	var dx := maxi(r.position.x - p.x, maxi(0, p.x - (r.end.x - 1)))
	var dy := maxi(r.position.y - p.y, maxi(0, p.y - (r.end.y - 1)))
	return maxi(dx, dy)


static func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


## A wolf `gap` tiles off comes for a villager with `kit` in a stance. {alive, strength,
## wolf_dead, wolf_fled, injured, first (who struck first: "villager" / "wolf" / ""), problems}.
static func wolf_duel(defs, p_seed: int, kit: Array, intent: String, method: String, gap := 3, attrs := {}) -> Dictionary:
	var w := world(defs, p_seed)
	var at := wild_tile(w, w.pc_entity().pos)
	var v = person(w, defs, "Villager", at, kit, intent, method, attrs)
	var wolf = Animals.spawn_at(w, defs, "wolf", at + Vector2i(gap, 0))
	wolf.needs["food"] = 20.0
	Combat.engage(w, defs, wolf, v)
	until_over(w, defs, 90)
	var first := ""
	for ev in _events(w, "attacked"):
		first = "villager" if int(ev.who[0]) == v.id else "wolf"
		break
	return {"alive": v.alive, "strength": int(v.attributes.get("strength", 10)), "wolf_dead": not wolf.alive,
			"wolf_fled": not _events(w, "fled").filter(func(e): return int(e.who[0]) == wolf.id).is_empty(),
			"injured": not v.injuries.is_empty(), "first": first, "problems": Invariants.check(w, defs)}


## Two villagers, A going for B: {a_alive, b_alive, a_fled, b_fled, problems}.
static func pair_duel(defs, p_seed: int, a_kit: Array, a_stance: Array, b_kit: Array, b_stance: Array, gap := 3) -> Dictionary:
	var w := world(defs, p_seed)
	var at := wild_tile(w, w.pc_entity().pos)
	var a = person(w, defs, "Ash", at, a_kit, String(a_stance[0]), String(a_stance[1]))
	var b = person(w, defs, "Birch", at + Vector2i(gap, 0), b_kit, String(b_stance[0]), String(b_stance[1]))
	a.hostile = true
	Combat.engage(w, defs, a, b)
	until_over(w, defs, 90)
	var fled := func(x): return not _events(w, "fled").filter(func(e): return int(e.who[0]) == x.id).is_empty()
	return {"a_alive": a.alive, "b_alive": b.alive, "a_fled": fled.call(a), "b_fled": fled.call(b),
			"problems": Invariants.check(w, defs)}


## A band of three (hostile, Aggressive, melee) comes at a household of four standing
## together, each of the household with a kit and a stance ([kit, intent, method]).
## {house_dead, band_dead, band_fled, house_hurt (Strength lost, all four), cleaves, stuns, problems}.
static func band_fight(defs, p_seed: int, band: Array, house: Array) -> Dictionary:
	var w := world(defs, p_seed)
	var at := wild_tile(w, w.pc_entity().pos, 14, 5)
	var hs := []
	for i in house.size():
		var h: Array = house[i]
		hs.append(person(w, defs, "House%d" % i, at + Vector2i(0, i - 1), h[0], String(h[1]), String(h[2])))
	var bs := []
	for i in band.size():
		var b = person(w, defs, "Band%d" % i, at + Vector2i(4, i - 1), band[i], "aggressive", "melee")
		b.hostile = true
		bs.append(b)
	for i in bs.size():
		Combat.engage(w, defs, bs[i], hs[i % hs.size()])
	until_over(w, defs, 120)
	var out := {"house_dead": 0, "band_dead": 0, "band_fled": 0, "house_hurt": 0, "problems": Invariants.check(w, defs)}
	for h in hs:
		if not h.alive:
			out.house_dead += 1
		else:
			out.house_hurt += int(h.wounds)
	for b in bs:
		if not b.alive:
			out.band_dead += 1
		elif not _events(w, "fled").filter(func(e): return int(e.who[0]) == b.id).is_empty():
			out.band_fled += 1
	var cleaves := 0
	var stuns := 0
	for ev in _events(w, "attacked"):
		cleaves += 1 if bool(ev.data.get("cleave", false)) else 0
		stuns += 1 if bool(ev.data.get("stunned", false)) else 0
	out["cleaves"] = cleaves
	out["stuns"] = stuns
	return out
