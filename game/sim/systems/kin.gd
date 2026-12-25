extends RefCounted
## Kin (0.45, playtest: "We should add family trees to the characters. So I can see who people's
## grandparents and stuff are."). Pure reads over what the world already keeps:
## - parent bonds (`parent`: a = the parent, b = the child), formed when a child comes of age
##   (Chronicle._arrivals); kept for the dead, and (0.45) through a raising;
## - children not yet grown are `world.pending` entries carrying their `parents`;
## - for anyone who has no parent bond, the `born` event at the moment they were born with their
##   name (who = the parents) recovers them: the event is kept for good (World.KEEP_KINDS);
## - partners: the partner bonds standing, and every partner bond ever formed (`bond_formed`).
## Each relative is {id, name, dead, pending (a child still growing up), half (a half-sibling)}.

const Social := preload("res://sim/systems/social.gd")


static func _entry(world, id: int, half := false) -> Dictionary:
	var e = world.entities.get(id)
	var away: bool = e != null and not e.alive and e.ai.has("left") and String(e.ai.left.get("to", "")) == "far"   # 0.56: gone home beyond the map (systems/settling.gd)
	return {"id": id, "name": e.name if e != null else "someone long gone", "dead": e == null or (not e.alive and not away), "pending": false, "half": half}


## Parent ids of `id`, by bond, else by the `born` event.
static func parent_ids(world, id: int) -> Array:
	var out := []
	for b in Social.bonds_of(world, id, "parent"):
		if int(b.b) == id and int(b.a) != id and not out.has(int(b.a)):
			out.append(int(b.a))
	if not out.is_empty():
		return out
	var e = world.entities.get(id)
	if e == null or e.kind != "person":
		return out
	for ev in _index(world).born_at.get(int(e.born), []):
		if String(ev.data.get("name", "")) == e.name:
			for p in ev.who:
				if world.entities.has(int(p)) and int(p) != id and not out.has(int(p)):
					out.append(int(p))
			break
	return out


## The `born` events by when they happened and by parent, and people by when they were born:
## made once for a look at the family (it is rebuilt when the log or the people change).
static var _idx := {}
static var _idx_key := []

static func _index(world) -> Dictionary:
	var key := [world.get_instance_id(), world.events.size(), world.events_purged, world.entities.size(), world.time]
	if key == _idx_key:
		return _idx
	var born_at := {}
	var by_parent := {}
	for ev in world.events:
		if ev.kind != "born":
			continue
		var t := int(ev.t)
		if not born_at.has(t):
			born_at[t] = []
		born_at[t].append(ev)
		for p in ev.who:
			if not by_parent.has(int(p)):
				by_parent[int(p)] = []
			by_parent[int(p)].append(ev)
	var people_born := {}
	for id in world.entity_ids():
		var c = world.entities[id]
		if c.kind == "person":
			if not people_born.has(int(c.born)):
				people_born[int(c.born)] = []
			people_born[int(c.born)].append(id)
	_idx = {"born_at": born_at, "by_parent": by_parent, "people_born": people_born}
	_idx_key = key
	return _idx


static func parents(world, id: int) -> Array:
	return parent_ids(world, id).map(func(p): return _entry(world, p))


## Grown children (entities) and those still growing up (pending), oldest first.
static func children(world, id: int) -> Array:
	var out := []
	var seen := {}
	for b in Social.bonds_of(world, id, "parent"):
		if int(b.a) == id and int(b.b) != id and not seen.has(int(b.b)):
			seen[int(b.b)] = true
			out.append(_entry(world, int(b.b)))
	var idx := _index(world)
	for ev in idx.by_parent.get(id, []):   # recovered from `born` events (no bond)
		for e_id in idx.people_born.get(int(ev.t), []):
			var c = world.entities[e_id]
			if not seen.has(e_id) and c.name == String(ev.data.get("name", "")) and Social.bonds_of(world, e_id, "parent").is_empty():
				seen[e_id] = true
				out.append(_entry(world, e_id))
	for p in world.pending:
		if id in p.get("parents", []).map(func(x): return int(x)):
			out.append({"id": -1, "name": String(p.get("name", "a child")), "dead": false, "pending": true, "half": false, "born": int(p.get("born", 0))})
	out.sort_custom(func(a, b): return _born(world, a) < _born(world, b))
	return out


static func _born(world, r: Dictionary) -> int:
	if r.get("pending", false):
		return int(r.get("born", 0))
	var e = world.entities.get(int(r.id))
	return int(e.born) if e != null else 0


static func grandparents(world, id: int) -> Array:
	var out := []
	var seen := {}
	for p in parent_ids(world, id):
		for g in parent_ids(world, p):
			if not seen.has(g):
				seen[g] = true
				out.append(_entry(world, g))
	return out


static func grandchildren(world, id: int) -> Array:
	var out := []
	var seen := {}
	for c in children(world, id):
		if c.pending:
			continue
		for g in children(world, int(c.id)):
			var k := ("p:%s:%d" % [g.name, int(g.get("born", 0))]) if g.pending else str(int(g.id))
			if not seen.has(k):
				seen[k] = true
				out.append(g)
	return out


## Brothers and sisters: anyone else with a parent in common (`half` when only one is shared).
static func siblings(world, id: int) -> Array:
	var mine := parent_ids(world, id)
	var out := []
	var seen := {id: true}
	for p in mine:
		for c in children(world, p):
			if c.pending:
				out.append(c)
				continue
			var cid := int(c.id)
			if seen.has(cid):
				continue
			seen[cid] = true
			var theirs := parent_ids(world, cid)
			var shared := 0
			for q in theirs:
				if q in mine:
					shared += 1
			out.append(_entry(world, cid, shared < maxi(mine.size(), theirs.size())))
	return out


## Partners, standing or past (`past` true when the bond has ended).
static func partners(world, id: int) -> Array:
	var out := []
	var now := {}
	for b in Social.bonds_of(world, id, "partner"):
		var o := int(Social.other(b, id))
		now[o] = true
		var r := _entry(world, o)
		r["past"] = false
		out.append(r)
	for list in [world.events, world.homestead_history]:
		for ev in list:
			if ev.kind != "bond_formed" or String(ev.data.get("type", "")) != "partner" or ev.who.size() < 2:
				continue
			var a := int(ev.who[0])
			var b := int(ev.who[1])
			if a != id and b != id:
				continue
			var o := b if a == id else a
			if now.has(o):
				continue
			now[o] = true
			var r := _entry(world, o)
			r["past"] = true
			out.append(r)
	return out


## Whether there is anything to show at all.
static func any(world, id: int) -> bool:
	return not (parent_ids(world, id).is_empty() and children(world, id).is_empty() and partners(world, id).is_empty())
