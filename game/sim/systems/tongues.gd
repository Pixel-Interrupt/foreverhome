extends RefCounted
## 0.93: naming cultures, "tongues" in the code (the player sees "culture"; `culture.gd` is 0.78's
## borders and draw). The designer: Saxon, Gaelic, Norse, Elvish, Orcish, Dwarven, names only,
## no mechanical effects, separate from a person's people (race).
##
## A village's tongue is its place entity's `ai.tongue` (a word). Made at making: a made map's
## village by its kind (`for_kind`: data/config/tongues.json `kinds` + `base`, by a hash: no draw),
## a founded one its founders' (`of_folk`); an older world's villages, and the data maps', once on
## load the tongue their name fits best (`guess`), stamped `tongues` on the homestead entity.
## Nobody is renamed. A place's own name is drawn from its tongue's `place_style`
## (start.village_names: plain, or a style's heads and tails).
##
## A person's tongue is `ai.tongue` when they were named by one (a birth, a newcomer, a migrant),
## else the one their name belongs to (`of_person`), else their people's. A child takes the tongue
## of the village they're born in; someone who moves keeps theirs.

const Lazy := preload("res://sim/core/lazy.gd")
const KEY := "tongue"
const FLAG := "tongues"

static var _defs = null
static var _by_name := {}


static func cfg(defs) -> Dictionary:
	return defs.config.get("tongues", {})


## The tongues, in the data's order.
static func ids(defs) -> Array:
	return cfg(defs).get("order", [])


static func has(defs, t: String) -> bool:
	return cfg(defs).get("list", {}).has(t)


static func default_id(defs) -> String:
	return String(cfg(defs).get("default", "saxon"))


static func def_of(defs, t: String) -> Dictionary:
	return cfg(defs).get("list", {}).get(t, {})


static func label(defs, t: String) -> String:
	return String(def_of(defs, t).get("label", t.capitalize()))


static func names(defs, t: String) -> Array:
	return def_of(defs, t).get("names", [])


## The village-name style it draws a place's name from (Villages.style_names).
static func place_style(defs, t: String) -> String:
	return String(def_of(defs, t).get("place_style", "plain"))


## A village's tongue: kept on its place entity, else the map's word for it, else its name's.
static func of_place(world, defs, place_id: String) -> String:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if pe != null and has(defs, String(pe.ai.get(KEY, ""))):
		return String(pe.ai[KEY])
	var mp = null
	if world.map != null:
		for p in world.map.places:
			if String(p.id) == place_id:
				mp = p
				break
	if mp != null and has(defs, String(mp.get("tongue", ""))):
		return String(mp.tongue)
	return guess(defs, String(pe.name) if pe != null else place_id)


## A person's tongue: theirs when named by one, else their name's, else their people's.
static func of_person(defs, e) -> String:
	if e == null:
		return default_id(defs)
	var t := String(e.ai.get(KEY, ""))
	if has(defs, t):
		return t
	var by: String = String(_names_index(defs).get(_key(String(e.name)), ""))
	if by != "":
		return by
	return for_people(defs, String(e.people))


## The tongue a people leans to most (for someone whose name says nothing).
static func for_people(defs, people: String) -> String:
	var p := people if people != "" else "human"
	var best := default_id(defs)
	var best_w := -1.0
	for t in ids(defs):
		var w := float(def_of(defs, t).get("peoples", {}).get(p, 0.0))
		if w > best_w:
			best_w = w
			best = t
	return best


## The most common tongue among `folk` (persons), ties by the data's order.
static func of_folk(defs, folk: Array) -> String:
	var count := {}
	for e in folk:
		if e != null:
			var t := of_person(defs, e)
			count[t] = int(count.get(t, 0)) + 1
	var best := default_id(defs)
	var n := 0
	for t in ids(defs):
		if int(count.get(t, 0)) > n:
			n = int(count[t])
			best = t
	return best


## A made village's tongue, by its kind's leanings and `base`, picked by `key` (a hash).
static func for_kind(defs, kind_id: String, key: int) -> String:
	var ws := []
	var total := 0.0
	for t in ids(defs):
		var d := def_of(defs, t)
		var w := float(d.get("base", 0.0)) + float(d.get("kinds", {}).get(kind_id, 0.0))
		ws.append(w)
		total += w
	if total <= 0.0:
		return default_id(defs)
	var x := float(posmod(key, 10007)) / 10007.0 * total
	var list: Array = ids(defs)
	for i in list.size():
		x -= float(ws[i])
		if x < 0.0:
			return String(list[i])
	return default_id(defs)


## The tongue a name fits best: a village name in a style's heads and tails (or a person's name
## in a tongue's list); else the most a head and a tail of a style match; else the default.
static func guess(defs, nm: String) -> String:
	var k := _key(nm)
	var by: String = String(_names_index(defs).get(k, ""))
	if by != "":
		return by
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	var vn: Dictionary = defs.config.start.get("village_names", {})
	var best := default_id(defs)
	var best_s := 0
	for t in ids(defs):
		var st := place_style(defs, t)
		var src: Dictionary = vn if st == Villages.PLAIN else vn.get("styles", {}).get(st, {})
		var s := 0
		for h in src.get("heads", []):
			if k.begins_with(String(h).to_lower()):
				s = maxi(s, 2 + String(h).length())
		for tl in src.get("tails", []):
			if k.ends_with(String(tl).to_lower()) and String(tl).length() >= 2:
				s += 1 + String(tl).length()
				break
		if s > best_s:
			best_s = s
			best = t
	return best


static func _key(nm: String) -> String:
	return nm.get_slice(",", 0).strip_edges().to_lower()


## name (lower) -> tongue: every person's name in each list, and every village name of each style.
static func _names_index(defs) -> Dictionary:
	if _defs == defs and not _by_name.is_empty():
		return _by_name
	_defs = defs
	_by_name = {}
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	for t in ids(defs):
		for n in names(defs, t):
			if not _by_name.has(String(n).to_lower()):
				_by_name[String(n).to_lower()] = t
		for n in Villages.style_names(defs, place_style(defs, t)):
			if not _by_name.has(String(n).to_lower()):
				_by_name[String(n).to_lower()] = t
	return _by_name


## A name for someone new of tongue `t` (Newcomer's rule: none the world has used if any is left;
## one draw on `world.rng`).
static func name_for(world, defs, t: String, avoid := []) -> String:
	var list: Array = names(defs, t)
	if list.is_empty():
		list = defs.config.newcomers.names
	return Lazy.l("res://sim/systems/newcomer.gd")._unused_name(world, list, avoid)


## Names a person by a tongue and marks it theirs.
static func set_of(e, t: String) -> void:
	if e != null and t != "":
		e.ai[KEY] = t


## Gives every place entity with none its tongue (the map's word, else its name's). Once a
## world (`FLAG`), at founding and on loading an older world; nobody is renamed.
static func assign(world, defs, force := false) -> int:
	var home = world.entities.get(world.homestead)
	if home == null:
		return 0
	if int(home.ai.get(FLAG, 0)) > 0 and not force:
		return 0
	home.ai[FLAG] = 1
	var n := 0
	for pid in world.place_ids:
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe == null or has(defs, String(pe.ai.get(KEY, ""))):
			continue
		pe.ai[KEY] = of_place(world, defs, String(pid))
		n += 1
	return n


## Suggestions for a new character: names from every tongue in turn, the `i`th (wraps).
static func suggestion(defs, i: int, seed := 0) -> String:
	var all := []
	var lists := []
	for t in ids(defs):
		lists.append(names(defs, t))
	var most := 0
	for l in lists:
		most = maxi(most, l.size())
	for j in most:
		for l in lists:
			if j < l.size():
				all.append(l[j])
	if all.is_empty():
		return ""
	return String(all[posmod(i + seed, all.size())])


## A far place's tongue: the one its name fits (its folk take it when they come).
static func of_far(defs, fp) -> String:
	if fp == null:
		return default_id(defs)
	return guess(defs, String(fp.get("name", "") if fp is Dictionary else fp.name))
