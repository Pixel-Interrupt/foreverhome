extends RefCounted
## Taking things down (0.23, playtest: "a way to dismantle fires. Maybe a dismantle function
## in general"). Anything built can be dismantled by someone standing beside it: it is gone
## at once, and half of what went into it (rounded down) is left in a pile where they
## stand. Not a loose pile (pick it up), not something in a village where other people
## live, not a dwelling someone sleeps in, and not a store with things still in it.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")

const BACK := 0.5   # of the materials
## 0.69.1 (playtest: "deconstructing gives a little crafting XP"): taking a building down is
## crafting practice for PRACTICE_SHARE of the hours that raised it, held to PRACTICE_LEAST..
## PRACTICE_MOST (a hut's 50 hours: 2.5, held to 2; a campfire a quarter of an hour).
const PRACTICE_SKILL := "crafting"
const PRACTICE_SHARE := 0.05
const PRACTICE_LEAST := 0.25
const PRACTICE_MOST := 2.0


static func footprint(defs, s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(s.pos[0], s.pos[1], fp[0], fp[1])


## What dismantling would give back: {item: qty}.
static func returns(defs, s: Dictionary) -> Dictionary:
	var out := {}
	for inp in defs.get_def("structures", s.type).get("build", {}).get("inputs", []):
		var n := int(floor(float(inp.qty) * BACK))
		if n > 0:
			out[inp.item] = n
	return out


## Why `e` can't dismantle a structure ("" if they can). `near`: they must be beside it.
static func refusal(world, defs, e, s, near := true) -> String:
	if s == null:
		return "There's nothing built there."
	var d: Dictionary = defs.get_def("structures", s.type)
	var label: String = String(d.label).to_lower()
	if bool(d.get("loose", false)):
		return "That's a pile: pick it up."
	if not d.has("build"):
		if d.has("tent"):   # 0.62 (systems/tents.gd)
			return "A tent is struck, not taken down: Do → Strike the tent."
		if d.has("demolish_hours"):   # 0.47: a ruin is cleared, not taken down (systems/wear.gd)
			return "A ruin isn't taken down: clear it away (a long job, and nothing comes back)."
		return "The %s can't be taken down." % label
	if bool(d.get("grave", false)):
		return "A grave isn't taken down: pick the %s up to move it." % label   # 0.45
	var rect := footprint(defs, s)
	if near and not rect.grow(1).has_point(e.pos):
		return "Stand beside the %s first." % label
	var place := String(world.map.place_at(rect.position).get("id", ""))
	if place != "" and place != Places.home_id(world, e):
		for m in Raids.members(world, place):
			if m.alive and m.id != e.id:
				return "That's %s's: not yours to take down." % String(world.map.place_at(rect.position).get("label", "theirs"))
	var Chest = Lazy.l("res://sim/systems/chest.gd")
	if Chest.is_chest(defs, s) and not Chest.may_open(world, defs, s, e):   # 0.99: only its holder takes a chest apart
		return "That's %s: not yours to take apart." % Chest.whose_words(world, defs, s, e)
	if not world._chest_at.is_empty() and not Chest.is_chest(defs, s):   # 0.99: a chest inside is taken up (or apart) first
		for c in world._chest_at.values():
			if rect.has_point(Vector2i(int(c.pos[0]), int(c.pos[1]))):
				return "A chest stands inside (%s): it has to be taken up first." % Chest.whose_words(world, defs, c, e)
	if s.has("storage") and not s.storage.is_empty():
		return "Empty the %s first: there are things stored in it." % label
	var sleepers := PackedStringArray()
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind == "person" and o.alive and o.id != e.id and o.bed != null and rect.has_point(o.bed):
			sleepers.append(o.name)
	if not sleepers.is_empty():
		return "%s sleep%s there." % [", ".join(sleepers), "s" if sleepers.size() == 1 else ""]
	if d.has("bridge") and Lazy.l("res://sim/systems/bridges.gd").occupied(world, defs, s):
		return "Someone is standing on the %s." % label   # 0.44: nobody is dropped in the stream
	for pl in world.plans:
		if int(pl.get("on", -1)) == int(s.id):
			return "Something is being built onto it."
	return ""


## Takes it down. "" on success.
static func dismantle(world, defs, e, s) -> String:
	var why := refusal(world, defs, e, s)
	if why != "":
		return why
	var back := returns(defs, s)
	var rect := footprint(defs, s)
	if e.bed != null and rect.has_point(e.bed):
		e.bed = null
	Lazy.l("res://sim/systems/gods.gd").shrine_wronged(world, defs, e, s, "dismantle")   # 0.86: a god's shrine taken down displeases its god
	world.structures.erase(s)
	world.index_structures(defs)
	# Remembered (on the homestead's entity, whose `ai` is saved as it is), so that what the
	# map gives a place isn't put back up on the next load (the pens, with fresh animals).
	var home = world.entities.get(world.homestead)
	if home != null:
		var gone: Array = home.ai.get("taken_down", [])
		gone.append(_key(s.type, Vector2i(s.pos[0], s.pos[1])))
		home.ai["taken_down"] = gone
	if not back.is_empty():
		var Commands = Lazy.l("res://sim/core/commands.gd")
		var pile = Commands.pile_at(world, defs, e.pos)
		if pile == null and Commands.loose_kind(defs) != "" and world.structure_at(e.pos) == null:
			pile = world.add_structure(defs, Commands.loose_kind(defs), e.pos)
		for item in back:
			if pile != null:
				Inventory.add(pile.storage, item, int(back[item]))
			else:
				Inventory.add(e.inventory, item, int(back[item]))  # nowhere to put it down: into the pack
			world.ledger_change(item, int(back[item]))
	world.record("dismantled", [e.id], {"type": s.type, "back": back}, true)
	Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, PRACTICE_SKILL, practice_hours(defs, String(s.type)))
	# 0.68: a building taken down may show how it was raised, as a thing taken apart does (systems/knowledge.gd)
	Lazy.l("res://sim/systems/knowledge.gd").try_apart(world, defs, e, "structure:" + String(s.type),
			String(defs.get_def("structures", String(s.type)).get("build", {}).get("skill", "construction")))
	return ""


## 0.69.1: the crafting practice taking a `type` down is worth, in hours.
static func practice_hours(defs, type: String) -> float:
	var h := float(defs.get_def("structures", type).get("build", {}).get("labour_hours", 0.0))
	return clampf(h * PRACTICE_SHARE, PRACTICE_LEAST, PRACTICE_MOST)


static func _key(type: String, pos: Vector2i) -> String:
	return "%s:%d,%d" % [type, pos.x, pos.y]


## Whether the structure the map puts at `pos` has been dismantled in this world.
static func was_taken_down(world, type: String, pos: Vector2i) -> bool:
	var home = world.entities.get(world.homestead)
	return home != null and _key(type, pos) in home.ai.get("taken_down", [])
