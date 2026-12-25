extends RefCounted
## Light in the dark (0.12, playtest: "torches, lanterns, maybe a light spell"). A carried
## light is lit by the `light` command: an item with a `light` block (`data/items`): a torch
## burns away over its hours, a lantern burns a fuel item from the pack for its hours. A
## light spell (effect `light`) lights the caster the same way. What's lit is `ai.light`
## {item, spell, radius, until} (free-form, saved); the screen draws a circle of light on
## the carrier at night (and a torch is a firebrand: a small weapon, d4, in a pinch).
## 0.87: lit ground matters at night (`lit_at`, config `light`): wolves and raiders shun it and
## people feel safer with lamps lit about home.

const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Lazy := preload("res://sim/core/lazy.gd")


## The light they carry lit, or {}. 0.90: else a witchfyre burning in them (systems/magic.gd
## `ai.fyre`): its little light, as {item: "", spell, radius, until}, the same shape.
static func lit(world, e) -> Dictionary:
	var l: Dictionary = e.ai.get("light", {})
	if l.is_empty() or world.time >= int(l.get("until", 0)):
		return _fyre_light(world, e)
	return l


const FYRE := "fyre"

static func _fyre_light(world, e) -> Dictionary:
	var f: Dictionary = e.ai.get(FYRE, {})
	if f.is_empty() or world.time >= int(f.get("until", 0)) or int(f.get("r", 0)) <= 0:
		return {}
	return {"item": "", "spell": String(f.get("s", "")), "radius": int(f.r), "until": int(f.until), "fyre": 1}   # (`fyre`: a warm light, the screen's)


## Lights `item` from the pack. "" or why not. 0.99.1 (the designer: what's beside you is at hand):
## a torch, or a lantern's fuel, the pack lacks comes from a pile or store at hand (Work.at_hand);
## a lantern itself is carried (it is your light).
static func light(world, defs, e, item: String) -> String:
	var d: Dictionary = defs.get_def("items", item)
	if d.is_empty() or not d.has("light"):
		return "That gives no light."
	var spec: Dictionary = d.light
	var fuel := String(spec.get("fuel", ""))
	var consumed: bool = fuel == "" and bool(spec.get("consumed", true))
	var near: Array = Lazy.l("res://sim/systems/work.gd").at_hand(world, defs, e) if Inventory.count(e.inventory, item) == 0 or (fuel != "" and Inventory.count(e.inventory, fuel) == 0) else []
	if Inventory.count(e.inventory, item) == 0 and not (consumed and _at_hand_has(near, item)):
		return "%s has no %s." % [e.name, String(d.label).to_lower()]
	if fuel != "":
		if Inventory.count(e.inventory, fuel) == 0 and not _at_hand_has(near, fuel):
			return "The %s needs %s to burn." % [String(d.label).to_lower(), defs.get_def("items", fuel).label.to_lower()]
		_take_at_hand(e, near, fuel)
		world.ledger_change(fuel, -1)
	elif consumed:
		_take_at_hand(e, near, item)
		world.ledger_change(item, -1)
	e.ai["light"] = {"item": item, "spell": "", "radius": int(spec.radius), "until": world.time + int(float(spec.hours) * Clock.HOUR)}
	world.record("lit", [e.id], {"item": item}, false)
	return ""


## A light spell on them.
static func shine(world, e, spell: String, radius: int, hours: float) -> void:
	e.ai["light"] = {"item": "", "spell": spell, "radius": radius, "until": world.time + int(hours * Clock.HOUR)}


static func douse(world, e) -> String:
	var l := lit(world, e)
	if l.is_empty():
		return "Nothing is lit."
	if not e.ai.has("light") or world.time >= int(e.ai.light.get("until", 0)):
		return "%s burns until its hour is out." % ("A witchfyre" if String(l.get("spell", "")) == "" else String(l.spell).capitalize())   # 0.90: a fire in the body isn't put out
	e.ai.erase("light")
	world.record("doused", [e.id], {}, false)
	return ""


## What they could light: item ids from the pack with a light block (fuelled or not).
static func lightable(defs, e, world = null) -> Array:
	var out := []
	for st in e.inventory:
		var d: Dictionary = defs.get_def("items", st.item)
		if d.has("light") and not out.has(st.item):
			out.append(st.item)
	if world != null:   # 0.99.1: a torch in a pile or store at hand lights too (a lantern is carried)
		for s in Lazy.l("res://sim/systems/work.gd").at_hand(world, defs, e):
			for st in s.storage:
				var d: Dictionary = defs.get_def("items", st.item)
				if d.has("light") and not d.light.has("fuel") and bool(d.light.get("consumed", true)) and not out.has(st.item):
					out.append(st.item)
	return out


## "a torch, 1 h 40 min left"
static func words(world, defs, e) -> String:
	var l := lit(world, e)
	if l.is_empty():
		return ""
	var what: String = defs.get_def("spells", String(l.spell)).get("label", "a light") if String(l.get("spell", "")) != "" else "a " + String(defs.get_def("items", String(l.item)).get("label", "light")).to_lower()
	var left: int = (int(l.until) - world.time) / Clock.MINUTE
	return "%s, %s left" % [what, ("%d h %d min" % [left / 60, left % 60]) if left >= 60 else ("%d min" % left)]


# --- 0.87: lit ground --------------------------------------------------------------------------------
#
# The orphaned-mechanics audit: lamps, torches and Glimmer lit nothing the simulation could see.
# Now a tile is lit (`lit_at`) within config `light.tiles` of a lit fire (a campfire, a lamp; a
# lamp's `light_scale` x `per_scale`; a dwelling's hearth is 0: it lights only its own door) or within a carried light's radius of
# its carrier. At night (`dark_lit`) wolves take nobody on lit ground and give up on whoever
# reaches it (Combat.tile_is_refuge); raiders go for a store in the dark and think less of a
# village lit all round (Raids.target_for); lamps and campfires lit about home add to safety
# (Standing.safety). Ties and cost: needs and intents (safety; the AI's existing fire and lamp
# chores keep the lights fuelled) and the beasts' and raiders' existing choices. The fires are
# indexed by 16-tile square once per change of the structures (World.structures_gen); a lookup
# is one dictionary read and a few distance tests, with fuel read live; carried lights are the
# bubble's few carriers, listed once a game tick.

const CELL := 16
static var _cells_key := []
static var _cells := {}          # Vector2i square -> [[structure, centre, radius²]]
static var _carried_key := []
static var _carried := []        # [[pos, radius²]] of the bubble's lit carriers


static func cfg(defs) -> Dictionary:
	return defs.config.get("light", {})


## Tiles a lit structure of def `d` lights round it (0: none).
static func tiles_of(defs, d: Dictionary) -> int:
	var c := cfg(defs)
	if c.is_empty() or not d.has("burns"):
		return 0
	if d.has("light_scale"):
		return roundi(float(d.light_scale) * float(c.per_scale))
	if bool(d.get("lamp", false)):
		return int(c.tiles.lamp)
	if int(d.get("capacity", 0)) > 0:
		return int(c.tiles.hearth)
	return int(c.tiles.fire)


static func _index(world, defs) -> Dictionary:
	var key := [world.get_instance_id(), world.structures_gen, world.structures.size()]
	if key == _cells_key:
		return _cells
	_cells_key = key
	_cells = {}
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		var r := tiles_of(defs, d)
		if r <= 0:
			continue
		var fp: Array = d.get("footprint", [1, 1])
		var at := Vector2i(int(s.pos[0]) + int(fp[0]) / 2, int(s.pos[1]) + int(fp[1]) / 2)
		var row := [s, at, r * r]
		for cy in range(floori(float(at.y - r) / CELL), floori(float(at.y + r) / CELL) + 1):
			for cx in range(floori(float(at.x - r) / CELL), floori(float(at.x + r) / CELL) + 1):
				var k := Vector2i(cx, cy)
				if not _cells.has(k):
					_cells[k] = []
				_cells[k].append(row)
	return _cells


static func _carriers(world, defs) -> Array:
	var key := [world.get_instance_id(), world.time]
	if key == _carried_key:
		return _carried
	_carried_key = key
	_carried = []
	var mult := float(cfg(defs).get("carried", 1.0))
	for o in world.bubble():
		if o.kind != "person" or not o.alive or o.pos == null or not (o.ai.has("light") or o.ai.has(FYRE)):   # (0.90: or a witchfyre)
			continue
		var l := lit(world, o)
		if not l.is_empty():
			var r := float(l.get("radius", 0)) * mult
			_carried.append([o.pos, r * r])
	return _carried


## Whether tile `p` is lit (by a lit fire or a carried light), day or night.
static func lit_at(world, defs, p: Vector2i) -> bool:
	if cfg(defs).is_empty():
		return false
	var row = _index(world, defs).get(Vector2i(floori(float(p.x) / CELL), floori(float(p.y) / CELL)))
	if row != null:
		for it in row:
			if float(it[0].get("fuel", 0.0)) > 0.0 and (p - it[1]).length_squared() <= int(it[2]):
				return true
	for c in _carriers(world, defs):
		if float((p - c[0]).length_squared()) <= float(c[1]):
			return true
	return false


## Night (no more than half daylight) and `p` lit.
static func dark(world, defs) -> bool:
	return Clock.daylight(world.time, defs.config.calendar) < 0.5


static func dark_lit(world, defs, p: Vector2i) -> bool:
	return dark(world, defs) and lit_at(world, defs, p)


## Lamps and campfires (lit fires but dwellings' hearths) standing within `near` of `area`: listed
## once per change of the structures by Standing; whether each is lit is read there.
static func lights_near(world, defs, area: Rect2i) -> Array:
	var out := []
	var near := area.grow(int(cfg(defs).get("near_home", 0)))
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if not d.has("burns") or int(d.get("capacity", 0)) > 0 or tiles_of(defs, d) <= 0:
			continue
		if near.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			out.append(s)
	return out


## The fullest store of `area` standing in the dark ([store, false]), else its fullest ([store, true]:
## every one lit), or [null, false].
static func raid_store(world, defs, area: Rect2i) -> Array:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var fullest = Places.fullest_store(world, defs, area)
	if fullest == null or cfg(defs).is_empty() or not lit_at(world, defs, Vector2i(int(fullest.pos[0]), int(fullest.pos[1]))):
		return [fullest, false]
	var best = null
	var most := -1.0
	for s in Places.stores(world, defs, area):
		if lit_at(world, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))):
			continue
		var n := 0.0
		for st in s.storage:
			n += float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) * int(st.qty)
		if n > most:
			best = s
			most = n
	return [best, false] if best != null else [fullest, true]


## 0.99.1: whether a pile or store of `near` holds `item`.
static func _at_hand_has(near: Array, item: String) -> bool:
	for s in near:
		if Inventory.count(s.storage, item) > 0:
			return true
	return false


## 0.99.1: one `item` from the pack, else from the first of `near` holding it.
static func _take_at_hand(e, near: Array, item: String) -> void:
	if Inventory.count(e.inventory, item) > 0:
		Inventory.take(e.inventory, item, 1)
		return
	for s in near:
		if Inventory.count(s.storage, item) > 0:
			Inventory.take(s.storage, item, 1)
			return
