extends RefCounted
## Home outlives you (design 4.9, 4.11). When the player character dies, an heir can take over:
## someone alive whose home bond to their own village is old enough (config
## succession.min_days_at_home). The timeline continues; the heir keeps all they were, and the
## player's lineage records the change.
##
## 0.51 (the homestead is a village like any other): the heir may come from any household the
## player was part of or bound to, not only the homestead's: the dead character's own home
## first, then the homes of earlier characters of the line, then the households of those the
## character held a bond with of a kind in `succession.heir_bonds` (partner, parent, friend).
## A band's camp is no household to inherit.

const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Lazy := preload("res://sim/core/lazy.gd")   # 0.49

## home_since's answer for someone with no home bond (a real `since` can be negative:
## the map's cast settled before the world began).
const NO_HOME := 9223372036854775807


## The villages an heir may come from, in order: the player's home, the earlier characters'
## homes (newest first), then the homes of those the player holds an `heir_bonds` bond with.
static func heir_homes(world, defs) -> Array:
	var out := []
	var pc = world.pc_entity()
	if pc == null:
		return out
	var add := func(h: String) -> void:
		if h != "" and world.place_ids.has(h) and not h in out:
			out.append(h)
	add.call(Places.home_id(world, pc))
	for i in range(world.lineage.size() - 1, -1, -1):
		var e = world.entities.get(int(world.lineage[i].id))
		if e != null and e.id != pc.id:
			add.call(Places.home_id(world, e))
	var kinds: Array = defs.config.succession.get("heir_bonds", [])
	if not kinds.is_empty():
		var bonded := []
		for b in Social.bonds_of(world, pc.id):
			if not String(b.type) in kinds:
				continue
			var o = world.entities.get(Social.other(b, pc.id))
			if o != null and o.kind == "person" and o.alive:
				bonded.append(o)
		bonded.sort_custom(func(a, b): return a.id < b.id)
		for o in bonded:
			add.call(Places.home_id(world, o))
	return out


## Living people eligible to be the heir: of the heir homes in their order, most settled first.
static func heirs(world, defs) -> Array:
	var out := []
	var pc0 = world.pc_entity()
	if pc0 != null:   # 0.92: the player's permanent band first, its new leader at the head (systems/camp_band.gd)
		for e in Lazy.l("res://sim/systems/camp_band.gd").heirs(world, defs, pc0):
			out.append(e)
	var min_days: float = defs.config.succession.min_days_at_home
	var homes := heir_homes(world, defs)
	var by_home := {}
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		var id: int = e.id
		if e.kind != "person" or not e.alive or id == world.pc or e in out:
			continue
		var h := Places.home_id(world, e)
		if not h in homes:
			continue
		var since := home_since(world, id)
		if since == NO_HOME or world.time - since < min_days * Clock.DAY:
			continue
		if not by_home.has(h):
			by_home[h] = []
		by_home[h].append(e)
	for h in homes:
		var list: Array = by_home.get(h, [])
		list.sort_custom(func(a, b): return home_since(world, a.id) < home_since(world, b.id))
		out.append_array(list)
	return out


## When someone's home bond to the village they live in began, or NO_HOME.
static func home_since(world, id: int) -> int:
	var e = world.entities.get(id)
	if e == null:
		return NO_HOME
	var h := Places.home_id(world, e)
	if h == "" or not world.place_ids.has(h):
		return NO_HOME
	for b in Social.bonds_between(world, id, int(world.place_ids[h]), "home"):
		return int(b.since)
	return NO_HOME


## The heir becomes the player character.
static func succeed(world, defs, heir) -> String:
	var old = world.pc_entity()
	if old.alive:
		return "%s is still alive." % old.name
	if not heirs(world, defs).any(func(e): return e.id == heir.id):
		return "%s can't take on what %s left." % [heir.name, old.name]
	_close_lineage(world)
	world.pc = heir.id
	world.lineage.append({"id": heir.id, "from": world.time, "until": -1})
	if heir.tier == 3:
		Lazy.l("res://sim/systems/tier3.gd").lift_one(world, defs, heir)   # 0.49: their time since their village's last day, lived first
	Lazy.l("res://sim/systems/rafts.gd").land(world, defs, heir)   # 0.62: a raft they were on is left where it floats (its record is on their ai)
	var knew: Dictionary = Lazy.l("res://sim/systems/knowledge.gd").held(heir)   # 0.68: what they know how to make and build stays theirs
	heir.ai = {}  # the player decides now
	Lazy.l("res://sim/systems/knowledge.gd").restore(heir, knew)
	Lazy.l("res://sim/systems/nature.gd").begin(world, heir)   # 0.54.2: their nature is earned from here (the drawn one goes with the old ai)
	if heir.tier != 1:
		heir.tier = 1
		if heir.bed != null:
			heir.pos = heir.bed
		heir.t2 = {}
	if heir.action != null and heir.action.type != "sleep":
		heir.action = null
	world.record("succeeded", [heir.id, old.id], {}, true)
	Lazy.l("res://sim/systems/explore.gd").new_eyes(world, defs, old.id)   # 0.93: their own explored map
	return ""


static func _close_lineage(world) -> void:
	if not world.lineage.is_empty() and int(world.lineage[-1].until) < 0:
		world.lineage[-1].until = world.time
