extends RefCounted
## The almanac (0.28, playtest: "what do chickens eat? We should have an almanac type thing
## that shows a picture and some info. Add as I discover new things. LIKE THE POKEDEX"). What
## the player's characters have come across in this world: every kind of thing carried or
## seen in a store, every animal, building and kind of ground seen close to, every crop
## seen growing. Kept on the homestead's entity (`ai.almanac`: key -> the game day it was
## first met), so it belongs to the place and passes to an heir with it. 0.84 (lands): on a world of
## many maps the book is the player's line's, one for every land (sim/systems/lands.gd): the live
## map's homestead holds it in play, and a crossing carries it to the next map.
##
## Keys are "<kind>:<id>" with kind one of KINDS. `look` (every ten game minutes, from Sim.step: two seconds of play)
## notes what is in reach now and records one `discovered` event listing anything new. The
## book itself (pictures, words) is the screen's: view/almanac_screen.gd.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")

const KINDS := ["item", "animal", "structure", "terrain", "crop", "spell", "people", "injury", "disease"]   # (0.31+: magic, the peoples, hurts and sickness)
const SIGHT := 9          # tiles: animals, buildings and crops this near are seen
const GROUND := 3         # tiles: the ground this near is known


## Everything there is to find: every key the data defines, in the book's order.
static func all_keys(defs) -> Array:
	var out := []
	for id in defs.listed("items"):
		out.append("item:" + id)
	for id in defs.listed("animals"):
		out.append("animal:" + id)
	for id in defs.listed("structures"):
		if not defs.get_def("structures", id).has("turned"):   # 0.62: one entry for a kind and its turned twin
			out.append("structure:" + id)
	for id in defs.listed("terrain"):
		out.append("terrain:" + id)
	for id in defs.listed("crops"):
		out.append("crop:" + id)
	# 0.31+ (playtest: "magic needs an almanac entry... help is how to do things, almanac is what they are").
	for id in defs.listed("spells"):
		out.append("spell:" + id)
	for id in defs.listed("peoples"):
		out.append("people:" + id)
	for id in defs.listed("injuries"):
		out.append("injury:" + id)
	for id in defs.listed("diseases"):
		out.append("disease:" + id)
	return out


## The book: key -> the day it was first met.
static func known(world) -> Dictionary:
	var home = world.entities.get(world.homestead)
	return home.ai.get("almanac", {}) if home != null else {}


static func knows(world, key: String) -> bool:
	return known(world).has(key)


## Notes keys as met today. Returns the ones that were new (in the order given).
static func note(world, keys: Array) -> Array:
	var home = world.entities.get(world.homestead)
	if home == null:
		return []
	var book: Dictionary = home.ai.get("almanac", {})
	var fresh := []
	for k in keys:
		var key := String(k)
		if not book.has(key):
			book[key] = Clock.day(world.time)
			fresh.append(key)
	if not fresh.is_empty():
		home.ai["almanac"] = book
	return fresh


## What the player character is carrying, standing by or looking at now.
static func in_reach(world, defs) -> Array:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null:
		return []
	var out := []
	for st in pc.inventory:
		out.append("item:" + String(st.item))
	var Commands = Lazy.l("res://sim/core/commands.gd")
	var store = Commands.store_near(world, defs, pc.pos)
	if store != null:
		for st in store.storage:
			out.append("item:" + String(st.item))
	for s in world.structures:
		if maxi(absi(int(s.pos[0]) - pc.pos.x), absi(int(s.pos[1]) - pc.pos.y)) > SIGHT:
			continue
		var sd: Dictionary = defs.get_def("structures", s.type)
		if not bool(sd.get("loose", false)):
			out.append("structure:" + String(sd.get("turned", s.type)))   # 0.62: a palisade running north-south is the palisade
		if s.has("crop") and not s.crop.is_empty():
			out.append("crop:" + String(s.crop.id))
	for sp in pc.spells:   # 0.31+: a spell known (one seen cast is noted where it's cast)
		out.append("spell:" + String(sp))
	for inj in pc.injuries:
		out.append("injury:" + String(inj.id))
	for c in pc.conditions:
		out.append("disease:" + String(c.id))
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "animal" and e.alive and e.tier == 1 and e.pos != null \
				and maxi(absi(e.pos.x - pc.pos.x), absi(e.pos.y - pc.pos.y)) <= SIGHT:
			out.append("animal:" + String(e.animal))
		elif e.kind == "person" and e.alive and e.pos != null and String(e.people) != "" \
				and maxi(absi(e.pos.x - pc.pos.x), absi(e.pos.y - pc.pos.y)) <= SIGHT:
			out.append("people:" + String(e.people))
	for dy in range(-GROUND, GROUND + 1):
		for dx in range(-GROUND, GROUND + 1):
			var p: Vector2i = pc.pos + Vector2i(dx, dy)
			if world.map.in_bounds(p):
				out.append("terrain:" + String(world.map.terrain_at(p)))
	return out


## Every ten game minutes: what's in reach goes in the book; anything new is one event.
static func look(world, defs) -> void:
	if world.skipping:
		return
	var fresh := note(world, in_reach(world, defs))
	if not fresh.is_empty():
		world.record("discovered", [world.pc], {"keys": fresh})
