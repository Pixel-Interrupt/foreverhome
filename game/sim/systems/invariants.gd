extends RefCounted
## What must always be true of a world (M5). Checked on every move between tiers when
## world.checks is on (tests, the headless soak), and by tools/soak.gd every game hour.
## Returns the problems found; [] means all is well.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Needs := preload("res://sim/systems/needs.gd")
const Clock := preload("res://sim/core/clock.gd")
const Groups := preload("res://sim/systems/groups.gd")   # slice 6: groups, their leaders and their bonds
const Quality := preload("res://sim/systems/quality.gd")
const Inventory := preload("res://sim/systems/inventory.gd")   # (a stack's whole key)


static func check(world, defs) -> PackedStringArray:
	var out := PackedStringArray()
	# Items: what exists equals what the ledger says should.
	var counts := count_items(world)
	for item in counts:
		if counts[item] != int(world.ledger.get(item, 0)):
			out.append("%s: %d exist, the ledger says %d" % [item, counts[item], int(world.ledger.get(item, 0))])
	for item in world.ledger:
		if not counts.has(item):
			out.append("%s: none exist, the ledger says %d" % [item, int(world.ledger[item])])
	# Ids: unique across everything, all below next_id.
	var seen := {}
	var rafts := []   # 0.62: a raft being ridden is carried on its rider (systems/rafts.gd)
	for id in world.entity_ids():
		var r = world.entities[id].ai.get("raft")
		if r is Dictionary:
			rafts.append(int(r.get("id", -1)))
	var lists := {"entity": world.entities.keys(), "structure": world.structures.map(func(s): return s.id) + rafts,
			"plan": world.plans.map(func(p): return p.id), "bond": world.bonds.map(func(b): return b.id)}
	for kind in lists:
		for id in lists[kind]:
			if seen.has(id):
				out.append("id %d is both a %s and a %s" % [id, seen[id], kind])
			seen[id] = kind
			if id >= world.next_id:
				out.append("%s id %d isn't below next_id %d" % [kind, id, world.next_id])
	# People.
	var pc = world.entities.get(world.pc)
	if pc == null or (pc.tier != 1 and not world.skipping and not (not pc.alive and pc.ai.get("away") is Dictionary)):   # (0.79: on a map the player has left, or never been to, their stub: Atlas._stub)
		out.append("the player character must exist and be in the bubble")
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "animal":
			_check_animal(world, defs, e, out)
		if e.kind == "person" or e.kind == "animal":
			# Combat (design 4.8): HP within its max, the living have Strength, wounds add up.
			if e.hp < 0 or e.hp > e.hp_max:
				out.append("%s's HP is %d of %d" % [e.name, e.hp, e.hp_max])
			if e.alive and int(e.attributes.get("strength", 10)) <= 0:
				out.append("%s is alive with no Strength" % e.name)
			if e.wounds < 0:
				out.append("%s's wounds are %d" % [e.name, e.wounds])
			if not e.alive and not e.combat.is_empty():
				out.append("%s is dead but still in a fight" % e.name)
			if e.combat.has("target") and not world.entities.has(int(e.combat.target)):
				out.append("%s is fighting someone who doesn't exist" % e.name)
			for inj in e.injuries:
				if not defs.has("injuries", inj.id):
					out.append("%s has an unknown injury %s" % [e.name, inj.id])
		if e.kind != "person":
			continue
		for n in e.needs:
			if e.needs[n] < 0.0 or e.needs[n] > 100.0:
				out.append("%s's %s is %f" % [e.name, n, e.needs[n]])
		if e.health < 0.0 or e.health > 100.0:
			out.append("%s's health is %f" % [e.name, e.health])
		if not e.alive and e.action != null:
			out.append("%s is dead but still doing %s" % [e.name, e.action.type])
		if e.tier < 1 or e.tier > 3:
			out.append("%s is in tier %d" % [e.name, e.tier])
		if e.alive and e.tier == 3:
			_check_far(world, defs, e, out)   # 0.49
		var afloat: bool = e.ai.has("raft") or e.ai.has("crew") or (e.ai.has("lap") and Lazy.l("res://sim/systems/rafts.gd").in_lap(world, e))   # 0.62: aboard a raft, on the water (systems/rafts.gd; 0.77: or one of its crew; 1.0.2: or in a lap aboard)
		if e.ai.has("crew"):   # 0.77: one of a crew: on their helm's tile, in the boat's list, alive and in the bubble
			var h = world.entities.get(int(e.ai.crew))
			if h == null or not h.alive or not (h.ai.get("raft") is Dictionary) or not int(e.id) in h.ai.raft.get("crew", []).map(func(i): return int(i)) or h.pos != e.pos:
				out.append("%s is one of a crew with no helm" % e.name)
			if e.ai.has("raft"):
				out.append("%s is at a helm and one of a crew" % e.name)
		if e.ai.get("raft") is Dictionary:
			var cap := int(defs.get_def("structures", String(e.ai.raft.get("type", "raft"))).get("raft", {}).get("crew", 1)) if defs.has("structures", String(e.ai.raft.get("type", ""))) else 1
			if e.ai.raft.get("crew", []).size() + 1 > cap:
				out.append("%s's boat carries more than %d" % [e.name, cap])
		if e.alive and e.tier == 1 and (e.pos == null or not (world.map.walkable(e.pos) or (afloat and world.map.has_tag(e.pos, "water")))):
			out.append("%s is in the bubble at %s, which isn't walkable" % [e.name, e.pos])
		if e.ai.has("raft"):
			var r = e.ai.raft
			if not (r is Dictionary) or not defs.has("structures", String(r.get("type", ""))) or not defs.get_def("structures", String(r.type)).has("raft"):
				out.append("%s is aboard something that isn't a raft" % e.name)
			if not e.alive or (e.tier != 1 and not Lazy.l("res://sim/systems/oxcarts.gd").driving(e)):   # (1.5: a cart is driven on out of sight)
				out.append("%s is aboard a raft %s" % [e.name, "dead" if not e.alive else "in tier %d" % e.tier])
		elif e.ai.has("crew") and (not e.alive or e.tier != 1):
			out.append("%s is one of a crew %s" % [e.name, "dead" if not e.alive else "in tier %d" % e.tier])
		if e.alive and e.tier == 2 and e.action != null and e.action.type != "sleep":
			out.append("%s is in the settlement tier but %s" % [e.name, e.action.type])
	for k in world.opinions:
		var v: float = world.opinions[k]
		if v < -100.0 or v > 100.0:
			out.append("opinion %s is %f" % [k, v])
	for b in world.bonds:
		if not world.entities.has(b.a) or not world.entities.has(b.b):
			out.append("a %s bond refers to someone who doesn't exist" % b.type)
	Groups.check(world, defs, out)  # slice 6
	# 0.30 (format 13): a grade is 1 or 2, only on things that carry one, and one stack a grade.
	for id in world.entity_ids():
		_check_grades(defs, world.entities[id].inventory, "%s's pack" % world.entities[id].name, out)
	for st in world.structures:
		if st.has("storage"):
			_check_grades(defs, st.storage, "the %s at %s" % [st.type, st.pos], out)
			for s in st.storage:   # 0.40: a granary holds field crops and seed only (systems/buildings.gd)
				if not Lazy.l("res://sim/systems/places.gd").accepts(defs, st, String(s.item)):
					out.append("the %s at %s holds %s, which it doesn't take" % [st.type, st.pos, s.item])
	return out


## 0.49 (systems/tier3.gd): someone (or a kept animal) living a day at a time: nothing under
## way, somewhere on the map, their time lived to no later than now, of a map place that is not
## the player's home and lies beyond tiers.far_radius of where the player stood at the last tier
## update (once a game minute). Never while the years are skipped.
static func _check_far(world, defs, e, out: PackedStringArray) -> void:
	var Tier3 = Lazy.l("res://sim/systems/tier3.gd")
	var Places = Lazy.l("res://sim/systems/places.gd")
	if world.skipping:
		out.append("%s is in tier 3 while the years are skipped" % e.name)
	if e.action != null:
		out.append("%s is in tier 3 but %s" % [e.name, e.action.type])
	if e.pos == null:
		out.append("%s is in tier 3 with no place on the map" % e.name)
	if int(e.t2.get(Tier3.KEY, world.time)) > world.time:
		out.append("%s in tier 3 has lived ahead of the world's time" % e.name)
	var home: String = Places.home_id(world, e) if e.kind == "person" else Lazy.l("res://sim/systems/livestock.gd").place_of(world, e)
	var pc = world.entities.get(world.pc)
	if Places.is_group_home(home) and e.kind == "person":   # 0.77: a far band lives a day at a time too (systems/bands.gd)
		var pc0 = world.entities.get(world.pc)
		var why: String = Lazy.l("res://sim/systems/bands.gd").far_ok(world, defs, e, Tier3.pc_at(world, pc0) if pc0 != null and pc0.pos != null else Vector2i(-100000, -100000))
		if why != "":
			out.append("%s is in tier 3 %s" % [e.name, why])
	elif home == "" or Places.is_group_home(home):
		out.append("%s is in tier 3 with no village for a home" % e.name)
	elif pc != null and pc.pos != null:
		if pc.kind == "person" and home == Places.home_id(world, pc):
			out.append("%s is in tier 3 at the player's own home" % e.name)
		elif Tier3.reach(Places.area(world, home), Tier3.pc_at(world, pc)) <= Tier3.radius(defs) and not Tier3.lifting(world, e):   # (out of it at their turn this step)
			out.append("%s is in tier 3 though %s is only %.0f tiles off" % [e.name, home, Tier3.reach(Places.area(world, home), Tier3.pc_at(world, pc))])


static func _check_grades(defs, stacks: Array, where: String, out: PackedStringArray) -> void:
	var seen := {}
	for s in stacks:
		var q := int(s.get("q", 0))
		if s.has("q") and (q < 1 or q > 2):
			out.append("%s holds %s with grade %s" % [where, s.item, s.q])
		elif q > 0 and not Quality.graded(defs, String(s.item)):
			out.append("%s holds a graded %s, which carries no grade" % [where, s.item])
		if q > 0:
			var k: String = Inventory.stack_key(s)   # (an enchanted or a written stack is its own: it never merges with a plain one)
			if seen.has(k):
				out.append("%s holds two stacks of %s at grade %d" % [where, s.item, q])
			seen[k] = true


## Wild animals are ephemeral: in the bubble, on open ground, of a kind the data knows,
## carrying nothing (their drops enter the killer's pack through the ledger), and gone
## within a day of dying (Animals.purge runs hourly; the skip clears them all). A kept
## animal (livestock, slice 5: `owner` set) is persistent, owned by a place entity, of a
## kind with a livestock block, in either tier (on open ground when in the bubble), and
## its carcass too is removed within a day (Animals.purge; Livestock.day in the day step).
static func _check_animal(world, defs, e, out: PackedStringArray) -> void:
	if not defs.has("animals", e.animal):
		out.append("%s is an animal of an unknown kind \"%s\"" % [e.name, e.animal])
	var feral: bool = Lazy.l("res://sim/systems/feral.gd").is_feral(e)   # 0.48: feral livestock, nobody's and persistent
	if feral and not e.ai.has("stray_at") and defs.has("animals", e.animal) and Lazy.l("res://sim/systems/feral.gd").block(defs, e.animal).is_empty():   # (0.50: a stray cat come for the mice, systems/vermin.gd, has none)
		out.append("%s is feral but %s has no feral block in the data" % [e.name, e.animal])
	var kept: bool = int(e.owner) >= 0
	if kept:
		var o = world.entities.get(int(e.owner))
		if o == null or not (o.kind == "place" or (o.kind == "group" and (o.alive or world.time - o.died <= Clock.HOUR))):   # (1.7: or a band's, taken on the road; a band gone, it is loose within the hour)
			out.append("%s (a kept animal) is owned by %s, not a place" % [e.name, "nothing" if o == null else o.name])
		if not e.persistent:
			out.append("%s (a kept animal) isn't persistent" % e.name)
		if defs.has("animals", e.animal) and not defs.get_def("animals", e.animal).has("livestock"):
			out.append("%s is kept but %s isn't livestock in the data" % [e.name, e.animal])
	elif e.persistent and not feral and not e.ai.has("fed_by") and not e.ai.has("restless") and Lazy.l("res://sim/systems/companion.gd").keeper(world, e) == null:
		out.append("%s (an animal) is persistent" % e.name)   # (0.31: a companion is, while its bond lasts; 0.96: so is a stray fed by someone, `fed_by`, while it remembers them: found by check_small110; 1.6: and dead game, for its night)
	if not e.inventory.is_empty():
		out.append("%s (an animal) is carrying things" % e.name)
	if e.alive:
		if kept or feral:
			if e.tier < 1 or e.tier > 3:
				out.append("%s (a kept animal) is in tier %d" % [e.name, e.tier])
			if e.tier == 3:
				_check_far(world, defs, e, out)   # 0.49
			if e.pos == null or (e.tier == 1 and not world.map.walkable(e.pos)):
				out.append("%s (a kept animal) is alive at %s in tier %d" % [e.name, e.pos, e.tier])
		elif e.tier != 1 or e.pos == null or not (world.map.walkable(e.pos) or Lazy.l("res://sim/systems/rafts.gd").in_lap(world, e)):   # (1.0.2: or on the water in a lap aboard)
			out.append("%s (an animal) is alive at %s in tier %d" % [e.name, e.pos, e.tier])
	elif world.time - e.died > Clock.DAY + Clock.HOUR and not world.skipping:
		out.append("%s has been dead %.1f days and should have been removed" % [e.name, float(world.time - e.died) / Clock.DAY])


## Every item in the world: packs, stores, and materials delivered to plans.
static func count_items(world) -> Dictionary:
	var out := {}
	for id in world.entities:
		for s in world.entities[id].inventory:
			out[s.item] = out.get(s.item, 0) + int(s.qty)
		var boat = world.entities[id].ai.get("raft")   # 0.77: a longship's hold, carried by its helm
		if boat is Dictionary:
			for s in boat.get("storage", []):
				out[s.item] = out.get(s.item, 0) + int(s.qty)
	for st in world.structures:
		for s in st.get("storage", []):
			out[s.item] = out.get(s.item, 0) + int(s.qty)
		for s in st.get("left", []):   # 0.47: under a fallen building's rubble (systems/wear.gd)
			out[s.item] = out.get(s.item, 0) + int(s.qty)
	for pl in world.plans:
		for item in pl.delivered:
			out[item] = out.get(item, 0) + int(pl.delivered[item])
	for k in out.keys():
		if out[k] == 0:
			out.erase(k)
	return out
