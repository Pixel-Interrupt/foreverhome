extends RefCounted
## 0.96 (playtest: "Stray dogs and cats should stick around areas where they've been fed, and they
## should attempt to steal meat and fish from stores but run away if someone comes near them. If
## that's not too much of a performance hit.")
##
## A stray (a dog with `tames`, a keeperless cat that came for the mice) fed by someone (a tossed
## meal: Companion.eat; a lure eaten at a taming: Livestock._eat_lure) keeps a **patch**, the tile
## it was fed on (`ai.patch` [x, y]), and keeps within ROAM of it. Hungry (food under HUNGRY), and
## not inside RAID_REST of its last theft, it makes for a store within RAID_REACH of its patch that
## holds meat or fish (looked for at most once a game hour: `ai.raid` {s: store id, t}), and beside
## it takes one (`world.ledger_change`, event `stray_stole` {item, store, place}), is fed, and goes
## back to its patch. Anyone within FLEE tiles it doesn't trust sends it off (it runs, and the try
## is given up for the hour): a store with someone about is safe. Only in the bubble (tier 1: an
## animal away has no turn), so the cost is a few strays' minutes near the player.
## Ties and cost: needs (the animal's food), theft (stores lose food, ledger), the strays' taming;
## a dictionary look a minute per stray, a scan of the structures once a game hour when hungry.
const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const ROAM := 6
const HUNGRY := 60.0
const RAID_REACH := 14
const RAID_REST := 8 * 3600
const LOOK_EVERY := 3600
const FLEE := 4
const FOODS := ["raw_meat", "raw_fish", "cooked_meat", "cooked_fish", "dried_meat", "dried_fish", "smoked_fish"]


## `e` was fed at `at`: that's its patch now.
static func fed(e, at) -> void:
	if at != null:
		e.ai["patch"] = [int(at.x), int(at.y)]


static func _food_in(s: Dictionary) -> String:
	for item in FOODS:
		if Inventory.count(s.get("storage", []), item) > 0:
			return item
	return ""


## The animal's minute when it has a patch and no keeper: true when it acted.
static func tick(world, defs, e, tiles: int) -> bool:
	var pa = e.ai.get("patch")
	if not (pa is Array) or e.pos == null:
		return false
	var patch := Vector2i(int(pa[0]), int(pa[1]))
	var Animals = Lazy.l("res://sim/systems/animals.gd")
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	if float(e.needs.get("food", 100.0)) < HUNGRY and world.time - int(e.ai.get("stole_at", -RAID_REST)) >= RAID_REST:
		var r = e.ai.get("raid")
		if not (r is Dictionary) or world.time - int(r.get("t", 0)) >= LOOK_EVERY:
			r = {"s": _store_near(world, defs, patch), "t": world.time}
			e.ai["raid"] = r
		var s = _find(world, int(r.s))
		if s != null and _food_in(s) != "":
			var near = Animals._nearest_person(world, e, FLEE, false)
			if near != null and not Lazy.l("res://sim/systems/companion.gd").trusts(world, defs, e, near):
				Animals._run_from(world, e, near.pos, tiles)
				r["s"] = -1   # (seen off: not again this hour)
				return true
			var Fire = Lazy.l("res://sim/systems/fire.gd")
			if Fire.touches(defs, s, e.pos):
				_steal(world, defs, e, s)
				return true
			var spot: Vector2i = Lazy.l("res://sim/systems/places.gd").beside(world, defs, s, e.pos)
			if spot.x >= 0:
				Animals._move_toward(world, e, spot, tiles)
				return true
	if Combat.dist(e.pos, patch) > ROAM:
		Animals._move_toward(world, e, patch, tiles)
		return true
	return false


static func _find(world, sid: int):
	if sid < 0:
		return null
	for s in world.structures:
		if int(s.id) == sid:
			return s
	return null


static func _store_near(world, defs, patch: Vector2i) -> int:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var best := -1
	var best_d := RAID_REACH + 1
	for s in world.structures:
		var d := maxi(absi(int(s.pos[0]) - patch.x), absi(int(s.pos[1]) - patch.y))
		if d < best_d and Places.is_store(defs, s) and _food_in(s) != "":
			best = int(s.id)
			best_d = d
	return best


static func _steal(world, defs, e, s: Dictionary) -> void:
	var item := _food_in(s)
	if item == "":
		return
	var got := Inventory.take(s.storage, item, 1)
	world.ledger_change(item, -int(got.qty))
	e.needs["food"] = 100.0
	e.ai["stole_at"] = world.time
	e.ai.erase("raid")
	var place := ""
	var Places = Lazy.l("res://sim/systems/places.gd")
	for pid in world.place_ids:
		if Places.area(world, pid).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			place = pid
			break
	world.record("stray_stole", [e.id], {"item": item, "store": int(s.id), "place": place}, false)
