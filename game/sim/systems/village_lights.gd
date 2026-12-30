extends RefCounted
## 1.5 (village_lights): villagers put up lights of their own. The designer, 2026-12-27: "is there a point at
## which villagers start putting up lanterns?" (never: they only kept lit what the player planted), and then
## "yeah log it for 1.5"; "light helps keep predators away, so we can tie that into need".
##
## A household that is comfortable (no food, fuel, or beds wanting, and water near enough) lights its
## home: the stores' doors first, then the pens, then the huts, each light set by a path when there is one
## near. One light for every PER_LIGHT people, from safety's `light_full` (3) to MOST. The kind is the best it
## can both make and keep lit (`KINDS`): a sung glow-lantern (an oaksinger), a glow-lantern (a caster with
## Glimmer or Hearthglow, and a staff), a standing lantern (a smith who knows the lantern, with charcoal to
## spare), else a standing torch, which anyone can plant. A lantern or a lantern-staff not yet made is made
## first, as the household's home craft (`craft`).
##
## Kept lit by the chores there were (AI's `tend_lamp`, the oaksinger's waking song), and since 1.5 a caster
## casts into a glow-lantern that would go dark before dawn (`to_charge`). A household short of wood lets its
## torches go dark before its hearths, so a thriving village glows and a struggling one doesn't.
##
## Driven by: safety, which lit ground about home raises at night; and stores and herds kept from wolves
## and raiders, who shun the light. No new effect: Standing's `light`, Combat.tile_is_refuge, Raids.
## Over-optimised: every torch eats a log a night, every lantern charcoal the smith wanted, and every
## glow-lantern the caster's strength.
## Ties and cost: Priorities' "lights" and "home_craft" wants, Building's plans, the lamp chores. No new
## state. What is dark is worked out once per change of the structures or plans, for a comfortable home only.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const OAK := "res://sim/systems/oaksong.gd"
const BURNING := "res://sim/systems/burning.gd"
const NONE := {}

const U := 0.3           # as slight a building want as there is: anything else comes first
const PER_LIGHT := 2     # people to a light
const MOST := 8          # lights a home puts up of its own
const EACH := 3          # magical lights one keeper can keep (1.5, lanterns_out_by_day: about six nights to a waking)
const CHARCOAL := 12     # charcoal put by before a lantern is wanted (a smelt takes some)
const REACH := 4         # how far from what it lights a light may stand
const PRESSING := ["food", "fuel", "beds"]
const THIRSTY := 0.5     # water wanting by this much presses too (a little is always wanted)

## [structure, the item it is made round, the process that makes that]
const KINDS := [["sung_lantern", "lantern_staff", "sing_lantern_staff"], ["glow_lantern", "staff", "carve_staff"],
		["standing_lantern", "lantern", "forge_lantern"], ["standing_torch", "", ""]]


## Priorities' "lights" for a comfortable home with something in the dark: {u, type, by}, or
## {craft: {pid, item, u, keep}} when the light wants an item made first, or {}.
static func want(world, defs, home_id: String, home: Rect2i, people: Array, stacks: Array, out: Dictionary) -> Dictionary:
	for k in PRESSING:
		if out.has(k):
			return NONE
	if float(out.get("water", NONE).get("u", 0.0)) >= THIRSTY:
		return NONE
	var folk := people.filter(func(o): return o.id != world.pc)
	if folk.is_empty() or home.size == Vector2i.ZERO or not defs.has("structures", "standing_torch"):
		return NONE
	if planned(world, defs, home):
		return NONE
	var mine := lights(world, defs, home)
	if mine.size() >= wanted(defs, people.size()) or dark(world, defs, home).is_empty():
		return NONE
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	for k in KINDS:
		var type := String(k[0])
		if not defs.has("structures", type) or Bent.against(world, defs, home_id, type):
			continue
		if not _kept(world, defs, folk, type, stacks, mine):
			continue
		var item := String(k[1])
		if item == "" or _count(stacks, folk, item) > 0:
			return {"u": U, "type": type, "by": int(folk[0].id)}
		var pid := String(k[2])
		if _makes(world, defs, home, folk, stacks, pid):
			return {"craft": {"pid": pid, "item": item, "u": 0.0, "keep": 1}}
	return NONE


## Whether a light is planned at `home` already (one at a time).
static func planned(world, defs, home: Rect2i) -> bool:
	return world.plans.any(func(p): return bool(defs.get_def("structures", String(p.type)).get("lamp", false)) and home.has_point(Vector2i(int(p.pos[0]), int(p.pos[1]))))


## How many lights a home of `n` puts up.
static func wanted(defs, n: int) -> int:
	return clampi(ceili(float(n) / PER_LIGHT), int(defs.get_def("needs", "safety").get("change", NONE).get("light_full", 3)), MOST)


## The lamps of `home`, standing or planned: [[type, centre, radius]].
static func lights(world, defs, home: Rect2i) -> Array:
	var Light = Lazy.l("res://sim/systems/light.gd")
	var out := []
	for s in Places.in_area(world, home) + world.plans:
		var d: Dictionary = defs.get_def("structures", String(s.type))
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if bool(d.get("lamp", false)) and home.has_point(p):
			out.append([String(s.type), p, int(Light.tiles_of(defs, d))])
	return out


static var _dark_key := []
static var _dark := {}

## What of `home` stands in the dark were all its lamps lit: tiles, the stores' first (the fullest first),
## then the pens', then the huts'.
static func dark(world, defs, home: Rect2i) -> Array:
	var key := [world.get_instance_id(), world.structures_gen, world.structures.size(), world.plans.size()]
	if key != _dark_key:
		_dark_key = key
		_dark = {}
	if _dark.has(home):
		return _dark[home]
	var ls := lights(world, defs, home)
	var rows := []
	for s in Places.in_area(world, home):
		var d: Dictionary = defs.get_def("structures", s.type)
		var rank := 2 if int(d.get("capacity", 0)) > 0 else (0 if d.has("storage") and not d.has("burns") else (1 if d.has("pen_room") else -1))
		if rank < 0:
			continue
		var fp: Array = d.get("footprint", [1, 1])
		var c := Vector2i(int(s.pos[0]) + int(fp[0]) / 2, int(s.pos[1]) + int(fp[1]) / 2)
		if not _lit_by(ls, c):
			rows.append([rank, int(s.id), c])
	rows.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var out := rows.map(func(r): return r[2])
	_dark[home] = out
	return out


static func _lit_by(ls: Array, p: Vector2i) -> bool:
	return ls.any(func(l): return (p - l[1]).length_squared() <= int(l[2]) * int(l[2]))


## Where a light of `type` goes: near the first thing in the dark, where it lights the most of them, by a path
## when it can; (-1, -1) when there is no room by any of them.
static func site(world, defs, home: Rect2i, type: String) -> Vector2i:
	var B = Lazy.l("res://sim/systems/building.gd")
	var Priorities = Lazy.l("res://sim/systems/priorities.gd")
	var laid: Array = Lazy.l("res://sim/systems/paths.gd").cfg(defs).laid
	var r: int = Lazy.l("res://sim/systems/light.gd").tiles_of(defs, defs.get_def("structures", type))
	var mid: Vector2i = Priorities.meet_mid(world, home)
	var all := dark(world, defs, home)
	for target in all:
		var best := Vector2i(-1, -1)
		var best_v := -INF
		for dy in range(-REACH, REACH + 1):
			for dx in range(-REACH, REACH + 1):
				var p: Vector2i = target + Vector2i(dx, dy)
				if not home.has_point(p) or dx * dx + dy * dy > r * r or not world.map.walkable(p) or world.structure_at(p) != null \
						or Priorities._on_laid(world, p, laid) or Priorities._meeting(world, p, mid) or world.map.terrain_at(p) == "path":
					continue
				var v := -0.1 * (absi(dx) + absi(dy))
				for t in all:
					if (t - p).length_squared() <= r * r:
						v += 1.0
				var doors := 0
				for off in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var q: Vector2i = p + off
					if world.map.in_bounds(q) and (world.map.terrain_at(q) == "path" or Priorities._on_laid(world, q, laid)):
						v += 0.3
					if world.map.in_bounds(q) and world.structure_at(q) != null:
						doors += 1
				if doors >= 2:
					continue   # (never wedged between two buildings: the way through stays open)
				if v > best_v and B.placement_problem(world, defs, type, p) == "":
					best = p
					best_v = v
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


static func _count(stacks: Array, folk: Array, item: String) -> int:
	var n := Inventory.count(stacks, item)
	for o in folk:
		n += Inventory.count(o.inventory, item)
	return n


## Whether one of `folk` can keep one more light of `type` lit.
static func _kept(world, defs, folk: Array, type: String, stacks: Array, mine: Array) -> bool:
	var b: Dictionary = defs.get_def("structures", type).get("burns", NONE)
	if bool(b.get("magic", false)):
		var keepers := folk.filter(func(o): return _can_wake(defs, o) if type == "sung_lantern" else (Lazy.l(BURNING).charge_spell(defs, o) != "" and not Lazy.l("res://sim/systems/strain.gd").holds_back(world, defs, o)))
		var has: int = mine.filter(func(l): return bool(defs.get_def("structures", String(l[0])).burns.get("magic", false))).size()
		return has < keepers.size() * EACH
	var fuel := String(b.get("fuel", ""))
	return fuel == "" or Inventory.count(stacks, fuel) >= CHARCOAL * (1 + mine.filter(func(l): return String(l[0]) == type).size())


static func _can_wake(defs, o) -> bool:
	var Oak = Lazy.l(OAK)
	var d: Dictionary = defs.get_def("processes", Oak.WAKE)
	return Oak.knows(o) and not d.is_empty() and float(o.skills.get(Oak.SKILL, 0.0)) >= float(d.get("requires", NONE).get("skill_level", 0))


## Whether one of `folk` could make `pid` now, of what is at home beyond what the plans there wait for.
static func _makes(world, defs, home: Rect2i, folk: Array, stacks: Array, pid: String) -> bool:
	var d: Dictionary = defs.get_def("processes", pid)
	if d.is_empty():
		return false
	var kept: Dictionary = Lazy.l("res://sim/systems/smithing.gd").kept_for_plans(world, defs, home)
	for i in d.get("inputs", []):
		if _count(stacks, folk, String(i.item)) < int(i.qty) + int(kept.get(String(i.item), 0)):
			return false
	var Hc = Lazy.l("res://sim/systems/home_crafts.gd")
	return folk.any(func(o): return Hc.can(world, defs, o, pid, home))


# --- a caster's glow-lanterns ------------------------------------------------------------------------

## For a villager who knows Glimmer or Hearthglow: the home's glow-lantern that would go dark before dawn,
## at lamp time, that they can cast into now; the darkest first. Null if none (never the player's to be told).
static func to_charge(world, defs, e, home: Rect2i, any_hour := false):
	if e.id == world.pc or home.size == Vector2i.ZERO or e.spells.is_empty():
		return null
	var Oak = Lazy.l(OAK)
	var B = Lazy.l(BURNING)
	var spell: String = B.charge_spell(defs, e)
	if spell == "":
		return null
	var dawn: Array = Places.to_dawn(world, defs)
	if not bool(dawn[1]) and not any_hour:
		return null
	var best = null
	for s in Places.in_area(world, home):
		if Oak.is_glow(defs, s) and Oak.hours_left(defs, s) < float(dawn[0]) and (best == null or float(s.get("fuel", 0.0)) < float(best.get("fuel", 0.0))):
			best = s
	if best == null or Lazy.l("res://sim/systems/strain.gd").holds_back(world, defs, e) or Lazy.l("res://sim/systems/magic.gd").can_cast(world, defs, e, spell, e) != "":
		return null
	return best


## The glow-lantern `e` would see to now, by song or by spell; null if none.
static func to_wake(world, defs, e, home: Rect2i):
	var s = Lazy.l(OAK).lantern_to_wake(world, defs, e, home) if e.skills.has(Lazy.l(OAK).SKILL) else null
	return s if s != null else to_charge(world, defs, e, home)


## The day step: every glow-lantern a day's burning would leave dark, as far as their strength goes (the step
## has no hour of its own, so lamp time is not asked).
static func wake_day(world, defs, e, home: Rect2i) -> void:
	var Oak = Lazy.l(OAK)
	if e.id == world.pc or home.size == Vector2i.ZERO:
		return
	var d: Dictionary = defs.get_def("processes", Oak.WAKE)
	var was = e.pos   # (back where the day has them after: left by the lantern they'd have spent the night out in the cold)
	for s in Places.in_area(world, home):
		if not Oak.is_glow(defs, s) or Oak.hours_left(defs, s) >= Lazy.l("res://sim/systems/fire.gd").dark_of(world, defs, 24.0):   # (1.5: a night's light, as they burn by night only)
			continue
		if e.skills.has(Oak.SKILL) and _can_wake(defs, e) and Oak.refusal(world, defs, e, d) == "":
			e.pos = Places.beside(world, defs, s, e.pos if e.pos != null else Vector2i(int(s.pos[0]), int(s.pos[1])))
			if not Oak.falters(world, defs, e, d, Oak.WAKE):
				Oak.wake(world, defs, e, d, s)
				Oak.paid(world, defs, e, d)
		elif to_charge(world, defs, e, home, true) != null:
			e.pos = Places.beside(world, defs, s, e.pos if e.pos != null else Vector2i(int(s.pos[0]), int(s.pos[1])))
			Lazy.l(BURNING).charge(world, defs, e, int(s.id))
		else:
			break
	e.pos = was


## Away from the player (the hourly tier): it seen to at once. The hours it took.
static func wake_away(world, defs, e, home: Rect2i) -> float:
	var Oak = Lazy.l(OAK)
	if e.skills.has(Oak.SKILL):
		var h: float = Oak.wake_away(world, defs, e, home)
		if h > 0.0:
			return h
	var s = to_charge(world, defs, e, home)
	if s == null:
		return 0.0
	e.pos = Places.beside(world, defs, s, e.pos if e.pos != null else Vector2i(int(s.pos[0]), int(s.pos[1])))
	Lazy.l(BURNING).charge(world, defs, e, int(s.id))
	return 0.25
