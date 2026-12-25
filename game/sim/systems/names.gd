extends RefCounted
## 0.46 (the player, after a century's skip: "Would be good to do some name resets, I'm garrick
## but there's another garrick, and heaps of other duplicate names"): his day-6132 world had
## three living Garricks (one of them him), ten Krulls, four Mogs, and threes and pairs of a
## dozen more. Names have been drawn unique since 0.45 (Newcomer._unused_name); this puts the
## living of an older world right, once, on load.
##
## Among the living and the children still growing up elsewhere (`world.pending`), each name
## that more than one carries (by `Newcomer.name_key`: Wyn and Wynn are one name) stays with
## one of them: the player always; else the map's own cast member (Orrin is Orrin, and the
## map's people are found by name); else the eldest. The rest get a fresh name from their
## people's list (else the newcomers' list), one no living or unborn person carries, best one
## nobody ever has, chosen by their id (no draw on `world.rng`: a world loads the same every
## time), or with a numeral when the list is spent ("Krull II").
##
## The story stays one story: a renamed person's own past events that hold their name as
## words (a birth's `name`, a hosting's, a trader's...) take the new one, as do the news
## pieces about them and a band called after them. The dead keep theirs: obituaries, and the
## events of the dead, are left as they were.
##
## Done once a world: `names_unique` on the homestead entity's `ai` (a whole number: the
## format's free-form rule), set at founding and after the first pass.

const Lazy := preload("res://sim/core/lazy.gd")
const FLAG := "names_unique"


## Marks a world as already holding to the rule (a new one, at founding).
static func mark(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai[FLAG] = 1


## The one-time pass. Returns [[old, new, id or -1 for a child still away], ...] (what was renamed).
static func make_unique(world, defs) -> Array:
	var home = world.entities.get(world.homestead)
	if home == null or int(home.ai.get(FLAG, 0)) > 0:
		return []
	home.ai[FLAG] = 1
	# Everyone who carries a name now: [key, born, id (-1 pending), entity or pending dict].
	var holders := {}
	var taken := {}
	var ever := {}
	for id in world.entity_ids():
		var e = world.entities[id]
		ever[ident(String(e.name))] = true
		if (e.kind == "person" or e.kind == "child") and e.alive:   # 0.84: and the children at home
			var k := ident(String(e.name))
			taken[k] = true
			if not holders.has(k):
				holders[k] = []
			holders[k].append({"born": int(e.born), "id": int(id), "e": e})
	for c in world.pending:
		var k := ident(String(c.get("name", "")))
		ever[k] = true
		taken[k] = true
		if not holders.has(k):
			holders[k] = []
		holders[k].append({"born": int(c.get("born", 0)), "id": -1, "e": c})
	var cast := _cast(world, defs)
	var keys: Array = holders.keys()
	keys.sort()
	var renamed := []
	for k in keys:
		var list: Array = holders[k]
		if list.size() < 2:
			continue
		var keep := _keeper(world, list, cast)
		# The rest in age order (eldest first), so the same world always renames alike.
		var rest: Array = list.filter(func(h): return h != keep)
		rest.sort_custom(func(a, b): return a.born < b.born or (a.born == b.born and a.id < b.id))
		for h in rest:
			var old := String(h.e.name) if h.id >= 0 else String(h.e.get("name", ""))
			var people := String(h.e.people) if h.id >= 0 else String(h.e.get("people", ""))
			var seed_id: int = h.id if h.id >= 0 else int(h.born)
			var nm := _fresh(defs, people, seed_id, taken, ever, old)
			taken[ident(nm)] = true
			if h.id >= 0:
				_rename(world, h.e, old, nm)
			else:
				_rename_pending(world, h.e, old, nm)
			renamed.append([old, nm, h.id])
	return renamed


## Who keeps a name among those who share it.
static func _keeper(world, list: Array, cast: Dictionary) -> Dictionary:
	for h in list:
		if h.id == int(world.pc):
			return h
	for h in list:
		if h.id >= 0 and cast.get(h.id, false):
			return h
	var best: Dictionary = list[0]
	for h in list:
		if h.born < best.born or (h.born == best.born and _order(h) < _order(best)):
			best = h
	return best


static func _order(h: Dictionary) -> int:
	return h.id if h.id >= 0 else 1 << 40


## The living map people, as Places.map_person finds them (by name, at their map home first).
static func _cast(world, defs) -> Dictionary:
	var out := {}
	var meta: Dictionary = world.map_meta()
	var homes := {}
	for b in meta.get("bonds", []):
		if b.type == "home":
			homes[b.a] = b.b
	for mp in meta.get("people", []):
		var e = Lazy.l("res://sim/systems/places.gd").map_person(world, String(mp.name), String(homes.get(mp.id, "")))
		if e != null:
			out[int(e.id)] = true
	return out


## Which name a name is: Newcomer.name_key (Wyn and Wynn are one name; "Corwen, a drover" is
## Corwen), with a numeral kept apart (Krull II is not Krull, nor Krull III).
static func ident(n: String) -> String:
	var s := n.get_slice(",", 0).strip_edges()
	var parts := s.split(" ", false)
	var nth := ""
	if parts.size() > 1 and parts[-1].to_lower().lstrip("ivx").is_empty():
		nth = parts[-1].to_upper()
		parts.remove_at(parts.size() - 1)
	return Lazy.l("res://sim/systems/newcomer.gd").name_key(" ".join(parts)) + ("|" + nth if nth != "" else "")


## A name nobody living or unborn carries: from their people's list (else the newcomers'),
## one never used if any is left, picked by `seed_id`; else the old name with a numeral.
static func _fresh(defs, people: String, seed_id: int, taken: Dictionary, ever: Dictionary, old: String) -> String:
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	var Tongues = Lazy.l("res://sim/systems/tongues.gd")   # 0.93: a name of their culture (their name's, else their people's)
	var by: String = String(Tongues._names_index(defs).get(Tongues._key(old), ""))
	var names: Array = Tongues.names(defs, by if by != "" else Tongues.for_people(defs, people))
	if names.is_empty():
		names = defs.get_def("peoples", people).get("names", []) if people != "" and defs.has("peoples", people) else []
	if names.is_empty():
		names = defs.config.newcomers.names
	var free: Array = names.filter(func(n): return not taken.has(ident(n)) and not ever.has(ident(n)))
	if free.is_empty():
		free = names.filter(func(n): return not taken.has(ident(n)))
	if not free.is_empty():
		return String(free[_pick(seed_id, free.size())])
	var base := old.get_slice(",", 0).strip_edges()
	var parts := base.split(" ", false)
	if parts.size() > 1 and parts[-1].to_lower().lstrip("ivx").is_empty():
		parts.remove_at(parts.size() - 1)
		base = " ".join(parts)
	for n in range(2, 100):
		var nm := "%s %s" % [base, Newcomer._numeral(n)]
		if not taken.has(ident(nm)):
			return nm
	return "%s %d" % [base, seed_id]


static func _pick(seed_id: int, n: int) -> int:
	var h: int = (seed_id * 2654435761 + 40503) & 0x7fffffff
	h = ((h >> 13) ^ h) * 1274126177 & 0x7fffffff
	return h % n


## A living person's new name, through what holds it as words.
static func _rename(world, e, old: String, nm: String) -> void:
	e.name = nm
	for log in [world.events, world.homestead_history]:
		for i in log.size():
			var ev: Dictionary = log[i]
			var d: Dictionary = ev.get("data", {})
			if String(d.get("name", "")) != old:
				continue
			var mine: bool = not ev.who.is_empty() and int(ev.who[0]) == int(e.id) and String(ev.kind) != "born"
			var birth: bool = String(ev.kind) == "born" and int(ev.t) == int(e.born)
			if mine or birth:
				log[i] = _with_name(ev, nm)   # a new record (the autosave shares the log's records)
	_rename_news(world, int(e.id), int(e.born), old, nm)
	for id in world.entity_ids():   # a band named for its leader
		var g = world.entities[id]
		if g.kind == "group" and int(g.ai.get("leader", -1)) == int(e.id) and String(g.name) == "%s's band" % old:
			g.name = "%s's band" % nm


## A child still growing up away: their record, and the birth that named them.
static func _rename_pending(world, c: Dictionary, old: String, nm: String) -> void:
	c["name"] = nm
	var parents: Array = c.get("parents", []).map(func(x): return int(x))
	for log in [world.events, world.homestead_history]:
		for i in log.size():
			var ev: Dictionary = log[i]
			if String(ev.kind) == "born" and int(ev.t) == int(c.get("born", -1)) and String(ev.get("data", {}).get("name", "")) == old \
					and ev.who.map(func(x): return int(x)) == parents:
				log[i] = _with_name(ev, nm)
	_rename_news(world, -1, int(c.get("born", -1)), old, nm)


static func _with_name(ev: Dictionary, nm: String) -> Dictionary:
	var copy: Dictionary = ev.duplicate(true)
	copy.data["name"] = nm
	return copy


## News carried about them: a piece whose subject they are (`a`), and word of their birth.
static func _rename_news(world, id: int, born: int, old: String, nm: String) -> void:
	for pid in world.entity_ids():
		var p = world.entities[pid]
		if p.kind != "person" or not p.ai.has("news"):
			continue
		for piece in p.ai.news:
			if id >= 0 and int(piece.get("a", -2)) == id and String(piece.get("nm", "")) == old:
				piece["nm"] = nm
			elif String(piece.get("k", "")) == "born" and String(piece.get("s", "")) == old and int(piece.get("t", -1)) == born:
				piece["s"] = nm
