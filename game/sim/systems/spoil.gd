extends RefCounted
## 1.2 Industrial, piece 1 (ground_wreck; the designer, 2026-12-21: "Industrial villages can mine extra
## stone by wrecking the ground, leaving it unusable for anything else"; 2026-12-24: it "heals slowly
## over decades").
##
##  - **Digging it out** (data: `dig_out_ground`, kind "take" so nothing that seeks a gathering goes
##    for it): Do -> "Dig the ground out" (offered with a pickaxe on you) beside or on grass, meadow, or rock (terrain tag `dig`), a
##    day's hard work (eight hours, a pickaxe quicker) for 14 stone (a quarry round's 4, three and a
##    half times over) and, at a quarter of the spots (most beside ore), now and then ore
##    (`finds`). The source tile becomes **spoil** (`clears_to`, Work.work_out, kept in the homestead
##    entity's `ai.worked` as all worked ground is): walkable, slow going, no tag anything gathers by,
##    nothing built on it (Building.placement_problem) and nothing growing on it (Wilding passes
##    it over). Never under a path, a plan, a grave, or a building (`refusal`).
##  - **The land's strain** (systems/strain.gd, magic's balance): a tile dug out adds WRECK_STRAIN at
##    once to the land it lies in, and every spoil tile adds SPOIL_STRAIN_DAY a day while it lasts, so
##    a village that wrecks its ground strains its land as one that leans on magic does (crops slow and
##    sour, the dead grow restless), and tending the land or letting it rest answers it the same way.
##  - **Healing** (`day`): each spoil tile greens back to grass HEAL_YEARS to HEAL_YEARS + HEAL_SPREAD
##    years after it was dug (a hash of the tile: no draw), wherever it lies.
##  - **Industrial villages** (`village_day`): once a day, a village keen to clear its land (Bent's
##    `clears`, stone and iron's) that is short of stone (under STONE_LOW at home), not of the
##    player's household, and with nobody of it in the bubble, digs out a tile on WRECK_CHANCE of
##    days (a hash), at most one every WRECK_REST days: the nearest rock (else grass or meadow) within
##    WRECK_REACH of its area and outside it, by its best builder, the round by the numbers
##    (Work.yield_of, Work.finds), the stone and ore into its stores. Parity both ways: the player
##    digs it out by the same process.
##
## State, whole numbers and words only: the homestead entity's `ai.spoil` ["x,y,day", ...] (the day
## each tile was dug); a place entity's `ai.wreck_d` (the day it last dug). Ties and cost: the worked
## ground list, the land's strain, Bent's clearing keenness, Places' stores; one pass a day over the
## spoil list (tens of tiles at most) and a hash a village; nothing a tick.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SPOIL := "spoil"
const PROCESS := "dig_out_ground"
const KEY := "spoil"             # the homestead entity's ai: ["x,y,day", ...]
const LAST := "wreck_d"          # a place entity's ai: the day it last dug out ground
const WRECK_STRAIN := 4.0        # strain at once for a tile dug (a cast's price x per_drain is ~0.5-2)
const SPOIL_STRAIN_DAY := 0.2    # strain a day for each spoil tile standing (rest_per_day heals 0.5)
const HEAL_YEARS := 20           # spoil greens back this many years after it was dug...
const HEAL_SPREAD := 20          # ...and up to this many more (by the tile)
const WRECK_KEEN := 0.25         # Bent.clears at least this: a village that digs out ground
const STONE_LOW := 30            # ...while it has fewer stone than this at home
const WRECK_CHANCE := 0.3        # ...on this share of days (a hash of the place and the day)
const WRECK_REST := 4            # ...at most one tile every this many days
const WRECK_REACH := 12          # tiles out from its area it looks for ground to dig
const NO_LIST := []


static func _home(world):
	return world.entities.get(world.homestead)


## The spoil tiles standing: [[Vector2i, day dug], ...].
static func tiles(world) -> Array:
	var out := []
	var h = _home(world)
	if h == null:
		return out
	for r in h.ai.get(KEY, NO_LIST):
		var b := String(r).split(",")
		if b.size() == 3:
			out.append([Vector2i(int(b[0]), int(b[1])), int(b[2])])
	return out


## Why `source` can't be dug out ("" if it can): a path, a plan, a grave, or a building on it.
static func refusal(world, defs, source: Vector2i) -> String:
	if world.built_over(source) or world.structure_at(source) != null:
		return "Something stands there."
	if Lazy.l("res://sim/systems/paths.gd").at(world, source) != "" or world.map.terrain_at(source) in ["path", "village_ground"]:
		return "Not on a path."
	if Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, source) != null:
		return "Something is laid out there."
	if Lazy.l("res://sim/systems/graves.gd").ground_refusal(world, Rect2i(source, Vector2i.ONE)) != "":
		return "Not on the burial ground."
	return ""


## From Work.work_out, a tile turned to spoil: kept with the day it was dug, and the land strained.
static func on_worked(world, defs, p: Vector2i) -> void:
	var h = _home(world)
	if h != null:
		var list: Array = h.ai.get(KEY, []).duplicate()
		list.append("%d,%d,%d" % [p.x, p.y, Clock.day(world.time)])
		h.ai[KEY] = list
	_strain(world, defs, p, WRECK_STRAIN)


static func _strain(world, defs, p: Vector2i, amount: float) -> void:
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	if Strain.cfg(defs).is_empty():
		return
	var place: String = Strain.place_at(world, defs, p)
	if place != "":
		Strain._add(world, place, amount)


## The year a tile dug on `day` greens back (a hash of the tile), in days.
static func heal_day(defs, p: Vector2i, day: int) -> int:
	var yd := Clock.year_days(defs.config.calendar)
	var h := absi((p.x * 73856093) ^ (p.y * 19349663)) % (HEAL_SPREAD * yd + 1)
	return day + HEAL_YEARS * yd + h


## Once a day (Wilding.day's callers: live, the day step, the tools' day turn): spoil heals when its
## time comes, every spoil tile strains its land, and industrial villages dig.
static func day(world, defs) -> void:
	if not defs.has("terrain", SPOIL) or world.map == null:
		return
	var h = _home(world)
	if h != null and h.ai.has(KEY):
		var today := Clock.day(world.time)
		var keep := []
		var by_place := {}
		var Strain = Lazy.l("res://sim/systems/strain.gd")
		for t in tiles(world):
			var p: Vector2i = t[0]
			if world.map.terrain_at(p) != SPOIL:
				continue   # (built over by something else since: no longer spoil)
			if today >= heal_day(defs, p, int(t[1])):
				Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, "grass")
				continue
			keep.append("%d,%d,%d" % [p.x, p.y, int(t[1])])
			var place: String = Strain.place_at(world, defs, p)
			if place != "":
				by_place[place] = int(by_place.get(place, 0)) + 1
		if keep.is_empty():
			h.ai.erase(KEY)
		else:
			h.ai[KEY] = keep
		if not Strain.cfg(defs).is_empty():
			var places: Array = by_place.keys()
			places.sort()
			for place in places:
				Strain._add(world, String(place), SPOIL_STRAIN_DAY * float(by_place[place]))
	village_day(world, defs)


# --- industrial villages ---------------------------------------------------------------------------

static func _pe(world, pid: String):
	if pid == "" or Places.is_group_home(pid) or not world.place_ids.has(pid):
		return null
	return world.entities.get(int(world.place_ids[pid]))


## Whether village `pid` digs out ground today (the cheap tests first).
static func digs_today(world, defs, pid: String, folk: Array) -> bool:
	var today := Clock.day(world.time)
	if absi(hash([pid, today, PROCESS])) % 1000 >= roundi(WRECK_CHANCE * 1000.0):
		return false
	var pe = _pe(world, pid)
	if pe == null or today - int(pe.ai.get(LAST, -WRECK_REST)) < WRECK_REST:
		return false
	if folk.is_empty() or folk.any(func(o): return o.id == world.pc or int(o.tier) == 1):
		return false
	if Lazy.l("res://sim/systems/bent.gd").clears(world, defs, pid) < WRECK_KEEN:
		return false
	return Inventory.count(Places.stock(world, defs, Places.area(world, pid)), "stone") < STONE_LOW


## The tile village `pid` would dig: the nearest rock within WRECK_REACH of its area and outside it,
## else the nearest grass or meadow there; (-1, -1) with none.
static func site_for(world, defs, pid: String) -> Vector2i:
	var area: Rect2i = Places.area(world, pid)
	if area.size == Vector2i.ZERO:
		return Vector2i(-1, -1)
	var soft := Vector2i(-1, -1)
	for r in range(1, WRECK_REACH + 1):
		var ring := area.grow(r)
		for y in range(ring.position.y, ring.end.y):
			for x in range(ring.position.x, ring.end.x):
				if x != ring.position.x and x != ring.end.x - 1 and y != ring.position.y and y != ring.end.y - 1:
					continue
				var p := Vector2i(x, y)
				if not world.map.in_bounds(p) or not world.map.has_tag(p, "dig") or refusal(world, defs, p) != "":
					continue
				if world.map.has_tag(p, "rock"):
					return p
				if soft.x < 0:
					soft = p
	return soft


## The village's best builder, grown, alive, at home (not out with a band), or null.
static func digger_of(world, defs, folk: Array):
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	var best = null
	for o in folk:
		if not o.alive or o.id == world.pc or o.in_break or o.ai.has("undead") or Trip.out_with_band(world, o):
			continue
		if Lazy.l("res://sim/systems/children.gd").is_child(o):
			continue
		if best == null or float(o.skills.get("construction", 0.0)) > float(best.skills.get("construction", 0.0)):
			best = o
	return best


## Once a day: each industrial village short of stone may dig out a tile. Returns how many dug.
static func village_day(world, defs) -> int:
	if not defs.has("processes", PROCESS):
		return 0
	var n := 0
	var by_home: Dictionary = Places.roster(world).by_home
	var homes: Array = by_home.keys()
	homes.sort()
	for pid in homes:
		var folk: Array = by_home[pid]
		if String(pid) == "" or not digs_today(world, defs, String(pid), folk):
			continue
		if dig(world, defs, String(pid), folk):
			n += 1
	return n


## Village `pid` digs out a tile by the numbers: the stone and any ore into its stores. True if it did.
static func dig(world, defs, pid: String, folk: Array) -> bool:
	var e = digger_of(world, defs, folk)
	if e == null:
		return false
	var p := site_for(world, defs, pid)
	if p.x < 0:
		return false
	var Work = Lazy.l("res://sim/systems/work.gd")
	var d: Dictionary = defs.get_def("processes", PROCESS)
	var home: Rect2i = Places.area(world, pid)
	var got := []
	for o in d.outputs:
		Inventory.add(got, String(o.item), int(Work.yield_of(world, defs, e, d, float(o.qty))))
	var made := {}
	var found := []
	Work.finds(world, defs, e, d, p, found, made)
	for st in got:
		world.ledger_change(String(st.item), int(st.qty))
	for st in got + found:
		var item := String(st.item)
		var q := int(st.qty)
		if q > 0 and not Places.put_at(world, defs, e, home, item, q):
			Inventory.add(e.inventory, item, q)
		made[item] = int(made.get(item, 0)) + (q if not found.has(st) else 0)
	Work.work_out(world, defs, p, SPOIL)
	Work.grow_skill(defs, e, String(d.get("skill", "")), float(d.labour_minutes) / 60.0)
	var pe = _pe(world, pid)
	if pe != null:
		pe.ai[LAST] = Clock.day(world.time)
	world.record("made", [e.id], {"process": PROCESS, "made": made, "x": p.x, "y": p.y}, false)
	return true
