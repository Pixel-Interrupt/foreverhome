extends RefCounted
## Food spoils (design 4.10a): each item with `spoilage` gathers spoil hours, faster when
## warm, slower when cold (config spoilage.by_temperature), faster still out in the damp
## (spoilage.outdoors_mult: not under a weatherproof roof), and slower in storage with a
## spoilage_mult. When its spoil reaches fresh_for_hours a stack is gone (or becomes its
## rots_into item).

const Clock := preload("res://sim/core/clock.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Wear := preload("res://sim/systems/wear.gd")   # 0.47: a worn store keeps worse, a failing roof lets the wet in

## Spoiling is slow and even: it's worked out every ten game minutes.
const EVERY := 600


static func tick(world, defs, seconds: int) -> void:
	_tick(world, defs, float(seconds) / Clock.HOUR, temperature_mult(defs, Weather.air_temp(world, defs, world.time)))


## 0.46 (the player, ten days after a century's skip: "a thousand fish rotted... maybe food
## doesn't go off during the skip"): the day step's spoilage, a whole day at once, at the
## day's own warmth (DAY_SAMPLES readings through it, as the live game's ten-minute ticks
## follow the day's curve). It was the warmth of one moment, the hour the skip began, every
## day for a century: a skip begun in the small hours let food keep two or three times as long.
const DAY_SAMPLES := 8

static func day_tick(world, defs) -> void:
	_tick(world, defs, 24.0, day_mult(world, defs))


## The mean spoilage multiplier over the day from `world.time`.
static func day_mult(world, defs) -> float:
	var m := 0.0
	var step: int = Clock.DAY / DAY_SAMPLES
	for i in DAY_SAMPLES:
		m += temperature_mult(defs, Weather._air_temp(world, defs, world.time + step * i + step / 2))
	return m / float(DAY_SAMPLES)


static func _tick(world, defs, hours: float, t_mult: float) -> void:
	if t_mult == 0.0:
		return
	# 0.79 (speed: ~11 ms every ten game minutes on the dev PC, ~9 ms a frame on the phone): the wet
	# out of doors read once, not a pack at a time; what spoils of each item kept (`_sp`)
	var outdoors: float = float(defs.config.spoilage.outdoors_mult) * (1.5 if Weather.wet(world) else 1.0)   # 0.31: wetter in the rain
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.inventory.is_empty() or (e.kind == "person" and not e.alive):
			continue
		if world.time < int(e.keep_until):
			continue  # a keep spell holds their pack (systems/magic.gd)
		var cover := 1.0 if _roofed(world, defs, e.pos) else outdoors
		_spoil(world, defs, e.inventory, hours * t_mult * cover, e.id)
	for s in world.structures:
		var held = s.get("storage")
		if held == null or held.is_empty():
			continue
		if world.time < int(s.get("keep_until", 0)):
			continue   # 0.31+: a keep spell holds this store too
		if s.has("hen"):
			continue   # 0.38 playtest: a nest a hen is sitting on (Livestock.brood): the eggs are kept warm, not let go off
		var d: Dictionary = defs.get_def("structures", s.type)
		var worn: float = Wear.spoil_mult(s) if s.has("condition") else 1.0   # 0.47: a store in need of repair keeps worse
		_spoil(world, defs, s.storage, hours * t_mult * float(d.storage.get("spoilage_mult", 1.0)) * worn, s.id, s)


## Piecewise-linear multiplier from the config's [C, multiplier] points.
static func temperature_mult(defs, c: float) -> float:
	var pts: Array = defs.config.spoilage.by_temperature
	if c <= pts[0][0]:
		return pts[0][1]
	for i in range(1, pts.size()):
		if c <= pts[i][0]:
			var f: float = (c - pts[i - 1][0]) / (pts[i][0] - pts[i - 1][0])
			return lerpf(pts[i - 1][1], pts[i][1], f)
	return pts[-1][1]


## Under a roof: standing in a structure that keeps the weather out.
static func _roofed(world, defs, pos) -> bool:
	if pos == null:
		return true
	var s = world.structure_at(pos)
	if s != null and s.has("condition"):   # 0.47: a failing roof lets the wet in (systems/wear.gd)
		return Wear.property(defs, s, "weatherproofing") > 0.0
	return s != null and defs.get_def("structures", s.type).get("properties", {}).get("weatherproofing", 0.0) > 0.0


## 0.79: each item's `spoilage` block (null for one that keeps), by item, for these definitions.
static var _sp_defs = null
static var _sp_of := {}

static func _sp(defs, item) -> Variant:
	if not is_same(defs, _sp_defs):
		_sp_defs = defs
		_sp_of = {}
	var sp = _sp_of.get(item, false)
	if sp is bool:
		var d: Dictionary = defs.get_def("items", item).get("spoilage", {})
		sp = null if d.is_empty() else d
		_sp_of[item] = sp
	return sp


static func _spoil(world, defs, stacks: Array, amount: float, owner: int, store = null) -> void:
	var i := stacks.size() - 1
	while i >= 0:
		var s: Dictionary = stacks[i]
		var sp = _sp_of.get(s.item, false) if is_same(defs, _sp_defs) else false
		if sp is bool:
			sp = _sp(defs, s.item)
		if sp != null:
			s.spoil += amount
			if s.spoil >= sp.fresh_for_hours:
				stacks.remove_at(i)
				world.ledger_change(s.item, -s.qty)
				world.record("rotted", [owner], {"item": s.item, "qty": s.qty})
				if store != null:   # 0.70 (systems/cattle.gd): what rots in a store at home goes to the pigs
					Lazy.l("res://sim/systems/cattle.gd").scraps(world, defs, store, String(s.item), int(s.qty))
				if sp.has("rots_into"):
					Inventory.add(stacks, sp.rots_into, s.qty)
					world.ledger_change(sp.rots_into, s.qty)
		i -= 1


## How fresh a stack is, 0..1 (1 = just made), or -1 if it doesn't spoil.
static func freshness(defs, s: Dictionary) -> float:
	var sp: Dictionary = defs.get_def("items", s.item).get("spoilage", {})
	if sp.is_empty():
		return -1.0
	return clampf(1.0 - s.spoil / sp.fresh_for_hours, 0.0, 1.0)
