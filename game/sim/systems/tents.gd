extends RefCounted
## 0.62: a tent (the player: "Let's introduce a Tent. Takes me six hours to put up a lean to and
## that's pretty much a day gone when I'm trying to be mobile. Linen and poles, and you can carry
## it around as an item and sleep in it. no fire, have to make a campfire separately.")
##
##  - **The item** `tent` (data/items/travel.json) is made by a craft (`make_tent`: 3 linen, 2
##    poles, crafting 3, four hours) and carried like anything else (5 kg).
##  - **Pitching** (command `pitch`): a short job where the carrier stands, on open dry ground
##    with nothing built or planned there (not the water's edge, a bridge, a burial ground):
##    action `pitch` {since, until} for the structure's `tent.pitch_minutes` (20). Done, the item
##    leaves the pack (ledger -1) and the structure `tent` stands on that tile with `pitched_by`
##    (their id) and `pitched` (when). Walking off, or anything else, ends it with nothing lost.
##  - **What it is**: one bed out of the wind and rain (its `properties`: less than a hut's, short
##    of a lean-to's warmth for want of a fire), and no hearth: a campfire is built beside it.
##    Sleeping in it reads its properties as any roof's (Needs._property_here).
##  - **Whose**: the pitcher's. Doors (systems/doors.gd) treats it as a dwelling of the pitcher's
##    household (their home's, or `bed:<id>` when they have none), so it is shut to anyone that
##    household's door is shut to, as a hut is; once its pitcher is dead it is nobody's (open).
##    It has no `capacity`: it is never a village's bed, home, store or fire (Places, Hospitality,
##    Exodus, Priorities, Comfort all count beds by `capacity`), settles nobody and makes no home.
##  - **Striking** (command `strike`): beside it or in it, a short job (`tent.strike_minutes`, 15)
##    by its pitcher or one of their household, or anyone once it is nobody's; never with someone
##    else in it. Done, the structure is gone and the item is in the striker's pack (ledger +1).
##  - **Anyone** can make, carry, pitch and strike one (parity): the commands take `who`.
##    Villagers don't set out to (left out: a trader's tent would be the natural first use).
##
## Saved: `pitched_by` and `pitched` on the structure (Codec.STRUCTURE_KEYS), the action's
## since/until on the entity (Entity._load_action). No format change.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const NONE := {}
const REACH := 1   # striking: from the tent's own tile or one beside it


static func is_tent(defs, s) -> bool:
	return s != null and defs.get_def("structures", String(s.type)).has("tent")


## The tent structure kind an item pitches as ("" for none), from the data.
static var _kinds_defs = null
static var _kinds := {}

static func kind_for(defs, item: String) -> String:
	if _kinds_defs != defs:
		_kinds = {}
		for id in defs.listed("structures"):
			var t: Dictionary = defs.get_def("structures", id).get("tent", NONE)
			if not t.is_empty() and not _kinds.has(String(t.item)):
				_kinds[String(t.item)] = String(id)
		_kinds_defs = defs
	return String(_kinds.get(item, ""))


## The tent items `e` carries, in the data's order (the first is what Pitch takes).
static func carried(defs, e) -> Array:
	var out := []
	for s in e.inventory:
		var it := String(s.item)
		if kind_for(defs, it) != "" and not out.has(it):
			out.append(it)
	return out


## The pitcher of a tent, living or dead, or null.
static func pitcher(world, s):
	return world.entities.get(int(s.get("pitched_by", -1)))


## Whose household a tent is ("" for nobody's: no pitcher, or they're dead), as Doors names
## households: the pitcher's home id, or "bed:<id>" for a pitcher with no home.
static func household(world, s) -> String:
	var p = pitcher(world, s)
	if p == null or not p.alive:
		return ""
	var h: String = Lazy.l("res://sim/systems/places.gd").home_id(world, p)
	return h if h != "" else "bed:" + str(p.id)


## "Bree's tent", or "a tent" when it's nobody's.
static func whose_words(world, defs, s) -> String:
	var label := String(defs.get_def("structures", String(s.type)).label).to_lower()
	var p = pitcher(world, s)
	if p == null or not p.alive:
		return "a %s nobody owns now" % label
	return "%s's %s" % [p.name, label]


# --- pitching --------------------------------------------------------------------------------------

## Why `e` can't pitch a tent where they stand ("" if they can).
static func pitch_refusal(world, defs, e) -> String:
	var items := carried(defs, e)
	if items.is_empty():
		return "You have no tent with you."
	if e.pos == null:
		return "There's nowhere to pitch it."
	if e.action != null and String(e.action.type) == "sleep":
		return "%s is asleep." % e.name
	if Lazy.l("res://sim/systems/rafts.gd").aboard(e):
		return "Not on a raft: pitch it on dry ground."
	if e.ai.has("carrying"):
		return "Your arms are full: set down what you carry first."
	return ground_refusal(world, defs, e.pos)


## Why a tent can't stand on `p` ("" if it can): open, dry ground with nothing built or planned.
static func ground_refusal(world, defs, p: Vector2i) -> String:
	if not world.map.walkable(p) or world.bridge_at(p):
		return "It has to stand on open ground."
	if world.map.has_tag(p, "water"):
		return "Not in the water: find dry ground."
	if world.structure_at(p) != null or Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, p) != null:
		return "Something is already here: find open ground."
	var why: String = Lazy.l("res://sim/systems/graves.gd").ground_refusal(world, Rect2i(p, Vector2i.ONE))
	if why != "":
		return why
	return ""


## Minutes a pitch (or a strike) takes.
static func minutes(defs, type: String, strike: bool) -> int:
	var t: Dictionary = defs.get_def("structures", type).get("tent", NONE)
	return maxi(1, roundi(float(t.get("strike_minutes" if strike else "pitch_minutes", 15))))


## The `pitch` command: begin pitching the first tent carried, where `e` stands.
static func begin_pitch(world, defs, e) -> String:
	var why := pitch_refusal(world, defs, e)
	if why != "":
		return why
	var item: String = carried(defs, e)[0]
	var type := kind_for(defs, item)
	e.action = {"type": "pitch", "item": item, "since": world.time, "until": world.time + minutes(defs, type, false) * Clock.MINUTE}
	return ""


# --- striking --------------------------------------------------------------------------------------

## The tents `e` stands in or beside, nearest first (then by id).
static func beside(world, defs, e) -> Array:
	var out := []
	if e.pos == null:
		return out
	for s in world.structures:
		if is_tent(defs, s) and Rect2i(int(s.pos[0]), int(s.pos[1]), 1, 1).grow(REACH).has_point(e.pos):
			out.append(s)
	out.sort_custom(func(a, b):
		var da := absi(int(a.pos[0]) - e.pos.x) + absi(int(a.pos[1]) - e.pos.y)
		var db := absi(int(b.pos[0]) - e.pos.x) + absi(int(b.pos[1]) - e.pos.y)
		return da < db if da != db else int(a.id) < int(b.id))
	return out


## Why `e` can't strike tent `s` ("" if they can).
static func strike_refusal(world, defs, e, s) -> String:
	if s == null or not is_tent(defs, s):
		return "There's no tent here to strike."
	if e.pos == null or not Rect2i(int(s.pos[0]), int(s.pos[1]), 1, 1).grow(REACH).has_point(e.pos):
		return "Stand in or beside the tent first."
	if e.action != null and String(e.action.type) == "sleep":
		return "%s is asleep." % e.name
	if Lazy.l("res://sim/systems/rafts.gd").aboard(e):
		return "Step off the raft first."
	var home := household(world, s)
	var Places = Lazy.l("res://sim/systems/places.gd")
	if home != "" and int(s.get("pitched_by", -1)) != e.id and home != Places.home_id(world, e):
		return "That's %s: not yours to strike." % whose_words(world, defs, s)
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	for o in world.living_people():
		if o.id != e.id and o.kind == "person" and o.pos == at:
			return "%s is in it." % o.name
	var item := String(defs.get_def("structures", String(s.type)).tent.item)
	if Inventory.room_for(defs, e, item) < 1:
		return "Your pack is too full to take the %s (%s kg): make room first." % [String(defs.get_def("items", item).label).to_lower(), _num(float(defs.get_def("items", item).get("weight", 0.0)))]
	return ""


## The `strike` command: begin striking tent `sid` (or the nearest beside `e`).
static func begin_strike(world, defs, e, sid := -1) -> String:
	var s = null
	for t in beside(world, defs, e):
		if sid < 0 or int(t.id) == sid:
			s = t
			break
	if s == null and sid >= 0:
		for t in world.structures:
			if int(t.id) == sid:
				s = t
	var why := strike_refusal(world, defs, e, s)
	if why != "":
		return why
	e.action = {"type": "pitch", "strike": int(s.id), "since": world.time, "until": world.time + minutes(defs, String(s.type), true) * Clock.MINUTE}
	return ""


# --- the job ---------------------------------------------------------------------------------------

## How far through the pitching or striking `e` is, 0..1.
static func progress(world, e) -> float:
	var a = e.action
	if a == null or String(a.type) != "pitch":
		return 0.0
	return clampf(float(world.time - int(a.since)) / maxf(1.0, float(int(a.until) - int(a.since))), 0.0, 1.0)


## Sim ticks the action: at its end the tent goes up (or comes down), if it still can.
static func tick(world, defs, e) -> void:
	var a: Dictionary = e.action
	if world.time < int(a.until):
		return
	e.action = null
	if a.has("strike"):
		var s = null
		for t in world.structures:
			if int(t.id) == int(a.strike):
				s = t
		var why := strike_refusal(world, defs, e, s)
		if why != "":
			world.record("pitch_failed", [e.id], {"why": why, "strike": true})
			return
		_struck(world, defs, e, s)
		return
	var item := String(a.get("item", ""))
	var why := pitch_refusal(world, defs, e)
	if why == "" and Inventory.count(e.inventory, item) < 1:
		why = "You have no tent with you."
	if why != "":
		world.record("pitch_failed", [e.id], {"why": why})
		return
	var s := _pitched(world, defs, e, item, e.pos)
	Lazy.l("res://sim/systems/orders.gd").pitched(world, e, s)   # 0.79: a band's camp remembers its tents


## The tent `item` up on `at` (out of the pack: ledger -1), `e` its pitcher.
static func _pitched(world, defs, e, item: String, at: Vector2i) -> Dictionary:
	Inventory.take(e.inventory, item, 1)
	world.ledger_change(item, -1)
	var type := kind_for(defs, item)
	var s: Dictionary = world.add_structure(defs, type, at)
	s["pitched_by"] = int(e.id)
	s["pitched"] = world.time
	world.record("pitched_tent", [e.id], {"type": type, "x": at.x, "y": at.y, "structure": int(s.id)})
	return s


## Tent `s` down and into `e`'s pack (ledger +1).
static func _struck(world, defs, e, s: Dictionary) -> void:
	var item := String(defs.get_def("structures", String(s.type)).tent.item)
	world.structures.erase(s)
	world.index_structures(defs)
	Inventory.add(e.inventory, item, 1)
	world.ledger_change(item, 1)
	world.record("struck_tent", [e.id], {"type": String(s.type), "x": int(s.pos[0]), "y": int(s.pos[1])})


## 0.79 (systems/orders.gd): pitched at once on `at` (the hour's way, away from the player's eyes, as
## tier 2 does its work): the first tent `e` carries, on open dry ground. The structure, or {}.
static func pitch_now(world, defs, e, at: Vector2i) -> Dictionary:
	var items := carried(defs, e)
	if items.is_empty() or ground_refusal(world, defs, at) != "":
		return {}
	return _pitched(world, defs, e, String(items[0]), at)


## 0.79: tent `s` struck at once into `e`'s pack (the hour's way; a band breaking up). Its pitcher's
## household only, and room in the pack; nobody in it (`awake_ok`: nobody asleep in it). True if struck.
static func strike_now(world, defs, e, s, awake_ok := false) -> bool:
	if s == null or not is_tent(defs, s):
		return false
	var home := household(world, s)
	if home != "" and int(s.get("pitched_by", -1)) != e.id and home != Lazy.l("res://sim/systems/places.gd").home_id(world, e):
		return false
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	for o in world.living_people():
		if o.id != e.id and o.kind == "person" and o.pos == at and (not awake_ok or (o.action != null and String(o.action.type) == "sleep")):
			return false   # (`awake_ok`: someone only standing on it steps aside; a sleeper inside never)
	if Inventory.room_for(defs, e, String(defs.get_def("structures", String(s.type)).tent.item)) < 1:
		return false
	_struck(world, defs, e, s)
	return true


static func _num(x: float) -> String:
	return str(int(x)) if x == floorf(x) else "%.1f" % x
