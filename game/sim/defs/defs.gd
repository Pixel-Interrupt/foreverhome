extends RefCounted
## The definitions: everything under data/, loaded, validated and cross-checked.
## Read-only once loaded. If anything is wrong, `errors` lists all of it and the game
## refuses to start rather than run on half its data.
##
##   var defs := Defs.new()
##   if not defs.load_dir("res://data"): print("\n".join(defs.errors))

const Vocab := preload("res://sim/defs/vocab.gd")
const Schema := preload("res://sim/defs/schema.gd")
const Validator := preload("res://sim/defs/validate.gd")

## The version of the definition file format ("schema": 1 at the top of every file).
const DATA_SCHEMA := 1
const NONE := {}

var root := ""
var by_kind := {}      # kind -> {id -> definition}
var config := {}       # section -> settings, from data/config/
var aliases := {}      # kind -> {old id -> new id}: lets saves survive a renamed definition
var sources := {}      # "kind/id" -> file it came from
var maps := {}         # map id -> {"meta": map.json's "map", "rows": PackedStringArray, "sha256": terrain hash}
var errors := PackedStringArray()
var fingerprint := ""  # sha256 of every loaded definition; saves and exports record it
var _sorted := {}      # kind -> sorted ids (cached; definitions don't change once loaded)
var _order := {}       # kind -> ids in the order the files list them (files sorted by name)


func load_dir(p_root: String) -> bool:
	root = p_root
	_sorted = {}
	_order = {}
	var v := Validator.new()
	for kind: String in Vocab.KINDS:
		by_kind[kind] = {}
		for path in _json_files(root.path_join(kind)):
			var list = _read_doc(path, kind, v)
			if list == null:
				continue
			for i in list.size():
				_add(kind, list[i], path, i, v)
	_load_config(v)
	_load_aliases(v)
	_load_maps(v)
	if v.errors.is_empty():
		_cross_check(v)
	errors = v.errors
	fingerprint = JSON.stringify(snapshot(), "", true).sha256_text()
	return errors.is_empty()


## Ids of a kind, sorted. Iterate these, never a Dictionary's keys, so order is stable.
## Sorted once and shared (the simulation asks every tick): don't modify the result.
func ids(kind: String) -> Array:
	if not _sorted.has(kind):
		var out: Array = by_kind.get(kind, {}).keys()
		out.sort()
		_sorted[kind] = out
	return _sorted[kind]


## A definition, or an empty (read-only) Dictionary. Allocates nothing: it's called
## thousands of times an hour of game time.
## Ids in the order the data lists them, for showing things in a designed order (the
## simulation uses ids(), which doesn't depend on how files happen to be arranged).
func listed(kind: String) -> Array:
	return _order.get(kind, [])


func get_def(kind: String, id: String) -> Dictionary:
	var k = by_kind.get(kind)
	return NONE if k == null else k.get(id, NONE)


## 0.59 (playtest: "Yara eats 1 berries", "10 turnip", "whittled from 1 poles"): an item's
## name for `n` of it, in lower case. One: the item's `one` (a label that is already a plural:
## "Berries" -> "berry"), else its label. More (or none): its `plural`; its label as it is when
## `mass` (hay, barley, coin) or when the label already ends in an s; else the last word made
## plural by the plain rule (`plural_word`). Worked out once an item and number form.
func item_words(id: String, n: int) -> String:
	var key := id + ("|1" if n == 1 else "|n")
	var got = _words.get(key)
	if got != null:
		return got
	var d := get_def("items", id)
	var label := String(d.get("label", id.replace("_", " ")))
	var w := label
	if n == 1:
		w = String(d.get("one", label))
	elif d.has("plural"):
		w = String(d.plural)
	elif not bool(d.get("mass", false)) and not label.ends_with("s"):
		var at := label.rfind(" ")
		w = label.substr(0, at + 1) + plural_word(label.substr(at + 1))
	w = w.to_lower()
	_words[key] = w
	return w

var _words := {}


## "3 berries", "1 berry", "10 barley": a count and the item's name for it (item_words).
func count_words(id: String, n: int) -> String:
	return "%d %s" % [n, item_words(id, n)]


## The plain English plural of one word: torch -> torches, berry -> berries, hoe -> hoes.
static func plural_word(w: String) -> String:
	if w.ends_with("ch") or w.ends_with("sh") or w.ends_with("x") or w.ends_with("z") or w.ends_with("s"):
		return w + "es"
	if w.length() > 1 and w.ends_with("y") and not w[w.length() - 2] in "aeiou":
		return w.substr(0, w.length() - 1) + "ies"
	return w + "s"


func has(kind: String, id: String) -> bool:
	var k = by_kind.get(kind)
	return k != null and k.has(id)


## The current id for one found in a save: itself, its new name if it was renamed, or "".
func resolve(kind: String, id: String) -> String:
	if has(kind, id):
		return id
	return aliases.get(kind, {}).get(id, "")


func counts() -> Dictionary:
	var out := {}
	for kind: String in Vocab.KINDS:
		out[kind] = by_kind.get(kind, {}).size()
	out["maps"] = maps.size()
	return out


## Everything loaded, in a stable order: what exports carry and the fingerprint hashes.
func snapshot() -> Dictionary:
	var out := {"schema": DATA_SCHEMA, "config": config, "aliases": aliases}
	for kind: String in Vocab.KINDS:
		var list := []
		for id in ids(kind):
			list.append(by_kind[kind][id])
		out[kind] = list
	# Maps: the layout, and a hash of the terrain rather than 64 KB of it.
	var map_list := []
	var map_ids := maps.keys()
	map_ids.sort()
	for id in map_ids:
		var m: Dictionary = maps[id].meta.duplicate(true)
		m["terrain_sha256"] = maps[id].sha256
		map_list.append(m)
	out["maps"] = map_list
	return out


# --- loading -------------------------------------------------------------------------

func _json_files(dir: String) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var names := Array(DirAccess.get_files_at(dir))
	names.sort()
	for n: String in names:
		if n.ends_with(".json"):
			out.append(dir.path_join(n))
	return out


func _rel(path: String) -> String:
	return path.trim_prefix(root + "/")


## Parses a file; null (with the problem recorded) if it isn't valid JSON.
func _parse(path: String, v: Validator):
	var text := FileAccess.get_file_as_string(path)
	if text == "" and FileAccess.get_open_error() != OK:
		v.error(_rel(path), "can't be read (%s)" % error_string(FileAccess.get_open_error()))
		return null
	var json := JSON.new()
	if json.parse(text) != OK:
		v.error(_rel(path), "line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return null
	return json.data


## A definition file is {"schema": 1, "<kind>": [ ... ]}. Returns the list, or null.
func _read_doc(path: String, key: String, v: Validator):
	var doc = _parse(path, v)
	if doc == null:
		return null
	if not doc is Dictionary:
		v.error(_rel(path), "should be an object with \"schema\" and \"%s\"" % key)
		return null
	if doc.get("schema") != float(DATA_SCHEMA) and doc.get("schema") != DATA_SCHEMA:
		v.error(_rel(path), "\"schema\" should be %d" % DATA_SCHEMA)
		return null
	for k in doc:
		if k != "schema" and k != key:
			v.error(_rel(path), "unknown key \"%s\" (a file in %s/ holds \"schema\" and \"%s\")" % [k, key, key])
	if not doc.get(key) is Array:
		v.error(_rel(path), "\"%s\" should be a list" % key)
		return null
	return doc[key]


func _add(kind: String, def, path: String, i: int, v: Validator) -> void:
	var where := "%s: %s[%d]" % [_rel(path), kind, i]
	var id = def.get("id") if def is Dictionary else null
	if id is String:
		where += " (%s)" % id
	var before := v.errors.size()
	v.check(def, Schema.KINDS[kind], where)
	if not id is String or v.errors.size() > before:
		return
	if by_kind[kind].has(id):
		v.error(where, "\"%s\" is already defined in %s" % [id, sources[kind + "/" + id]])
		return
	by_kind[kind][id] = def
	sources[kind + "/" + id] = _rel(path)
	if not _order.has(kind):
		_order[kind] = []
	_order[kind].append(id)


func _load_config(v: Validator) -> void:
	config = {}
	for path in _json_files(root.path_join("config")):
		var doc = _parse(path, v)
		if doc == null:
			continue
		if not doc is Dictionary or (doc.get("schema") != float(DATA_SCHEMA) and doc.get("schema") != DATA_SCHEMA):
			v.error(_rel(path), "should be an object with \"schema\": %d" % DATA_SCHEMA)
			continue
		for section in doc:
			if section == "schema":
				continue
			if not Schema.CONFIG.has(section):
				v.error(_rel(path), "unknown section \"%s\" (allowed: %s)" % [section, ", ".join(Schema.CONFIG.keys())])
			elif config.has(section):
				v.error(_rel(path), "section \"%s\" is set in two config files" % section)
			else:
				v.check(doc[section], Schema.CONFIG[section], _rel(path) + ": " + section)
				config[section] = doc[section]
	for section: String in Schema.CONFIG:
		if not config.has(section):
			v.error("config", "no config file sets \"%s\"" % section)


## data/aliases.json (optional): {"schema": 1, "aliases": {"items": {"old_id": "new_id"}}}
func _load_aliases(v: Validator) -> void:
	aliases = {}
	var path := root.path_join("aliases.json")
	if not FileAccess.file_exists(path):
		return
	var doc = _parse(path, v)
	if doc == null:
		return
	var table = doc.get("aliases") if doc is Dictionary else null
	if not table is Dictionary:
		v.error("aliases.json", "should be {\"schema\": 1, \"aliases\": {kind: {old: new}}}")
		return
	for kind in table:
		if not kind in Vocab.KINDS or not table[kind] is Dictionary:
			v.error("aliases.json", "\"%s\" is not a definition kind with an object of renames" % kind)
			continue
		for old in table[kind]:
			v.refs.append([kind, table[kind][old], "aliases.json: %s.%s" % [kind, old]])
		aliases[kind] = table[kind]


## data/maps/<id>/: map.json (layout) + terrain.txt (one character per tile).
func _load_maps(v: Validator) -> void:
	maps = {}
	var dir := root.path_join("maps")
	if not DirAccess.dir_exists_absolute(dir):
		return
	var names := Array(DirAccess.get_directories_at(dir))
	names.sort()
	for name: String in names:
		var meta = _read_map_meta(dir.path_join(name).path_join("map.json"), v)
		if meta == null:
			continue
		var where := "maps/%s/map.json" % name
		var before := v.errors.size()
		v.check(meta, Schema.MAP, where)
		if v.errors.size() > before:
			continue
		if meta.id != name:
			v.error(where, "the map's id should match its folder (\"%s\")" % name)
			continue
		var tpath := dir.path_join(name).path_join("terrain.txt")
		var text := FileAccess.get_file_as_string(tpath)
		if text == "":
			v.error("maps/%s/terrain.txt" % name, "missing or empty")
			continue
		var rows := text.strip_edges(false, true).split("\n")
		maps[name] = {"meta": meta, "rows": rows, "sha256": text.sha256_text()}


func _read_map_meta(path: String, v: Validator):
	if not FileAccess.file_exists(path):
		v.error(_rel(path), "missing")
		return null
	var doc = _parse(path, v)
	if doc == null:
		return null
	if not doc is Dictionary or (doc.get("schema") != float(DATA_SCHEMA) and doc.get("schema") != DATA_SCHEMA) or not doc.get("map") is Dictionary:
		v.error(_rel(path), "should be {\"schema\": %d, \"map\": {...}}" % DATA_SCHEMA)
		return null
	return doc.map


# --- cross-checks: things one definition can't know about itself ----------------------

func _cross_check(v: Validator) -> void:
	for r in v.refs:
		if not has(r[0], r[1]):
			v.error(r[2], "there is no %s definition \"%s\"" % [r[0], r[1]])
	var declared := {"station": {}, "terrain": {}}
	for id in ids("structures"):
		for t in get_def("structures", id).get("station_tags", []):
			declared.station[t] = true
	for id in ids("terrain"):
		for t in get_def("terrain", id).get("tags", []):
			declared.terrain[t] = true
	for u in v.tag_uses:
		if not declared[u[0]].has(u[1]):
			v.error(u[2], "no %s declares the tag \"%s\"" % ["structure" if u[0] == "station" else "terrain", u[1]])
	for kind in aliases:
		for old in aliases[kind]:
			if has(kind, old):
				v.error("aliases.json: %s.%s" % [kind, old], "renames an id that still exists")

	for id in ids("needs"):
		var d := get_def("needs", id)
		var w := "%s: needs (%s)" % [sources["needs/" + id], id]
		var last := INF
		for s in d.stages:
			if s.at_or_below >= last:
				v.error(w, "stages should go from mild to severe, each at a lower level than the one before")
			last = s.at_or_below
		if d.has("well") and not d.stages.is_empty() and float(d.well.at_or_above) <= float(d.stages[0].at_or_below):
			v.error(w, "well met should lie above every stage")   # 0.88
	for id in ids("bonds"):
		_check_bond(id, v)
	for id in ids("items"):
		var d := get_def("items", id)
		if d.get("spoilage", {}).get("rots_into", "") == id:
			v.error("%s: items (%s)" % [sources["items/" + id], id], "can't rot into itself")
	for id in ids("processes"):
		var pd := get_def("processes", id)
		var pw := "%s: processes (%s)" % [sources["processes/" + id], id]
		var crop_work: bool = pd.has("plants") or pd.has("crop_work")  # farming: the field's crop is the output
		if pd.outputs.is_empty() and not crop_work and not pd.has("animal_work") and not pd.get("searches", false) and not pd.get("opens_cairn", false) and not pd.has("snare") and not pd.get("tracks", false) and not pd.get("buries", false) and not pd.get("buries_body", false) and not pd.get("tends_planting", false) and not pd.get("sings_stump", false) and not pd.has("sings_wall") and not pd.has("wakes_lantern") and not pd.has("drill") and not pd.has("sward"):  # (0.98: the waking song lights a lantern; 0.68: sowing a pen with fescue changes the ground; 0.54.1: tending a planting; 0.52: a drill grows a skill; animal work: the animal's product or drops; a search: what it finds; 0.58: the rite is a spell now, tend_land)
			v.error(pw, "should produce something (outputs is empty)")
		if crop_work and pd.get("requires", {}).get("station", "") != "field":
			v.error(pw, "work on a crop needs the \"field\" station (requires.station)")
		if pd.has("plants") and pd.has("crop_work"):
			v.error(pw, "a process either plants a crop or does crop_work, not both")
		if pd.has("plants") and has("crops", pd.plants):
			var seed: String = get_def("crops", pd.plants).seed
			if not pd.inputs.any(func(i): return i.item == seed):
				v.error(pw, "sowing %s should take its seed, %s, as an input" % [pd.plants, seed])
		if pd.has("animal_work"):  # livestock (slice 5): the animal is kept, a yield has a product, a feed has something to feed
			var aw: Dictionary = pd.animal_work
			var ad: Dictionary = get_def("animals", String(aw.animal))
			if not ad.is_empty() and not ad.has("livestock"):
				v.error(pw, "animal work on %s, which is wild (no \"livestock\" block)" % aw.animal)
			elif not ad.is_empty() and aw.work == "yield" and not ad.livestock.has("product"):
				v.error(pw, "a yield from %s, which has no \"product\"" % aw.animal)
			if aw.work == "feed" and pd.inputs.is_empty():
				v.error(pw, "feeding needs inputs (what the animal eats)")
			if crop_work:
				v.error(pw, "a process does crop work or animal work, not both")
	for id in ids("structures"):
		if get_def("structures", id).footprint.size() != 2:
			v.error("%s: structures (%s)" % [sources["structures/" + id], id], "footprint should be [width, height]")
	for id in ids("structures"):   # 0.62: a tent is pitched from its item, a raft built and boarded (systems/tents.gd, rafts.gd)
		var td := get_def("structures", id)
		var tw := "%s: structures (%s)" % [sources["structures/" + id], id]
		if (td.has("tent") or td.has("raft")) and td.footprint != [1, 1]:
			v.error(tw, "a tent or a raft stands on one tile (footprint [1, 1])")
		if td.has("tent") and (td.has("build") or int(td.get("capacity", 0)) > 0 or td.has("storage") or td.has("burns")):
			v.error(tw, "a tent is pitched from its item, not built, and is nobody's home: no build, capacity, storage or fire")
		if td.has("raft") and (not td.has("build") or int(td.get("capacity", 0)) > 0 or td.has("burns") or td.has("bridge")):
			v.error(tw, "a boat is built (build), and is nobody's home: no capacity, fire or bridge")
		if td.has("raft") and td.has("storage") and int(td.raft.get("crew", 1)) < 2:   # 0.77: a hold only in a boat with a crew (a longship)
			v.error(tw, "a boat for one has no hold (storage only with raft.crew 2 or more)")
	for id in ids("structures"):   # 0.47: what wears falls to a fallen kind of the same ground (systems/wear.gd)
		var wd := get_def("structures", id)
		var ww := "%s: structures (%s)" % [sources["structures/" + id], id]
		if wd.has("wear") and not wd.has("build"):
			v.error(ww, "only something built wears (wear without build)")
		if wd.has("wear") and wd.wear.has("ruin") and has("structures", String(wd.wear.ruin)):
			var rd := get_def("structures", String(wd.wear.ruin))
			if not bool(rd.get("fallen", false)) or rd.has("build") or rd.has("storage") or rd.has("burns") or int(rd.get("capacity", 0)) > 0:
				v.error(ww, "wear.ruin should name a fallen kind (fallen: true; no build, storage, fire or beds)")
			elif rd.footprint != wd.footprint:
				v.error(ww, "wear.ruin should cover the same ground (its footprint is %s)" % [rd.footprint])
		if bool(wd.get("fallen", false)) and not wd.has("demolish_hours"):
			v.error(ww, "a fallen kind needs demolish_hours (it can only be cleared)")
	var item_tags := {}   # 0.58: a store's `keeps` names item tags in use, or Vocab.STORE_KEEPS words
	for iid in ids("items"):
		for t in get_def("items", iid).get("tags", []):
			item_tags[String(t)] = true
	var station_tags := {}
	for pid in ids("processes"):
		var st := String(get_def("processes", pid).get("requires", {}).get("station", ""))
		if st != "":
			station_tags[st] = true
	for id in ids("structures"):
		for kw in get_def("structures", id).get("storage", {}).get("keeps", []):
			var k := String(kw)
			var ok: bool = item_tags.has(k) or k in Vocab.STORE_KEEPS or (k.begins_with(Vocab.STORE_KEEPS_WORK) and station_tags.has(k.substr(Vocab.STORE_KEEPS_WORK.length())))
			if not ok:
				v.error("%s: structures (%s)" % [sources["structures/" + id], id], "storage.keeps: \"%s\" is neither an item tag, nor %s, nor work_<a station some process needs>" % [k, ", ".join(Vocab.STORE_KEEPS)])
	for id in ids("structures"):   # 0.46: raised in place to its better kind (systems/upgrades.gd)
		var ud := get_def("structures", id)
		if not ud.has("upgrades_to") or not has("structures", String(ud.upgrades_to)):
			continue
		var uw := "%s: structures (%s)" % [sources["structures/" + id], id]
		var to := get_def("structures", String(ud.upgrades_to))
		if not ud.has("build") or not to.has("build") or ud.has("bridge") != to.has("bridge") or String(ud.upgrades_to) == id:
			v.error(uw, "upgrades_to should name another buildable structure (a bridge only another bridge: 0.57)")
		elif int(to.footprint[0]) < int(ud.footprint[0]) or int(to.footprint[1]) < int(ud.footprint[1]):
			v.error(uw, "upgrades_to should stand on at least the same ground (its footprint covers this one's)")
		elif ud.has("storage") and (not to.has("storage") or int(to.storage.slots) < int(ud.storage.slots) or to.storage.get("only_tags", []) != ud.storage.get("only_tags", []) or to.storage.get("keeps", []) != ud.storage.get("keeps", [])):
			v.error(uw, "upgrades_to should keep at least as many kinds, of the same sort (its storage)")
		elif bool(ud.get("grave", false)) != bool(to.get("grave", false)) or int(to.get("capacity", 0)) < mini(int(ud.get("capacity", 0)), int(ud.footprint[0]) * int(ud.footprint[1])):
			v.error(uw, "upgrades_to should be the same sort of thing, with beds for as many as sleep in this one")
	for id in ids("animals"):  # a wild animal has a spawn table; a kept one (livestock, slice 5) has none
		var ad := get_def("animals", id)
		if ad.has("spawn") == ad.has("livestock"):
			v.error("%s: animals (%s)" % [sources["animals/" + id], id], "an animal is wild (\"spawn\") or kept (\"livestock\"), one or the other")
		var hb: Dictionary = ad.get("livestock", {}).get("hatches", {})
		if not hb.is_empty() and has("structures", String(hb.nest)):   # 0.38 playtest: eggs go in a nest that holds them
			var nd := get_def("structures", String(hb.nest))
			if not bool(nd.get("nest", false)) or not nd.has("storage"):
				v.error("%s: animals (%s)" % [sources["animals/" + id], id], "hatches.nest should be a structure with storage and \"nest\": true")
	for id in ids("structures"):   # 0.99 (systems/chest.gd): a chest holds things, stands on one tile, and is carried as the item of its id
		var cd := get_def("structures", id)
		if bool(cd.get("chest", false)) and (not cd.has("storage") or int(cd.footprint[0]) * int(cd.footprint[1]) != 1 or not has("items", id)):
			v.error("%s: structures (%s)" % [sources["structures/" + id], id], "a chest needs storage, a 1 x 1 footprint, and an item of the same id (the chest carried)")
	for id in ids("skills"):
		var d := get_def("skills", id)
		if d.taught_gated and not d.has("teaching_hours_to_unlock"):
			v.error("%s: skills (%s)" % [sources["skills/" + id], id], "a taught-gated skill needs teaching_hours_to_unlock")
	for id in ids("methods"):
		var fb: String = get_def("methods", id).fallback
		if fb != "" and not has("methods", fb):
			v.error("%s: methods (%s)" % [sources["methods/" + id], id], "fallback \"%s\" is no method" % fb)
	for id in ids("groups"):  # groups (slice 6): the leader's and member's bonds join a person to a group
		var gd := get_def("groups", id)
		var gw := "%s: groups (%s)" % [sources["groups/" + id], id]
		for role in ["leader", "member"]:
			var bt: String = gd[role].bond
			if has("bonds", bt) and get_def("bonds", bt).get("between", []) != ["person", "group"]:
				v.error(gw, "the %s bond \"%s\" should be between [\"person\", \"group\"]" % [role, bt])
		if gd.leader.bond == gd.member.bond:
			v.error(gw, "the leader's bond and the members' bond should be different types")
		if gd.camp and gd.get("names", []).is_empty():
			v.error(gw, "a group that camps forms on its own, so it needs \"names\"")
	for id in ids("spells"):  # a bolt is the one combat effect; an art (dark magic) is never cast; the rest are cast from the Do sheet
		var d := get_def("spells", id)
		if (d.effect.type == "bolt") != (d.kind == "combat"):
			v.error("%s: spells (%s)" % [sources["spells/" + id], id], "a bolt is a combat spell and a combat spell is a bolt (kind \"%s\", effect \"%s\")" % [d.kind, d.effect.type])
		if (d.effect.type == "art") != (d.kind == "art"):
			v.error("%s: spells (%s)" % [sources["spells/" + id], id], "an art's effect is \"art\" and an \"art\" effect is an art's (kind \"%s\", effect \"%s\")" % [d.kind, d.effect.type])
		if (d.effect.type == "enchant") != (d.kind == "enchant"):   # 0.64
			v.error("%s: spells (%s)" % [sources["spells/" + id], id], "an enchantment is kind \"enchant\" with an \"enchant\" effect (kind \"%s\", effect \"%s\")" % [d.kind, d.effect.type])
		if d.has("cast_cost") == (d.kind == "art"):
			v.error("%s: spells (%s)" % [sources["spells/" + id], id], "an art is never cast and has no cast_cost; every other spell has one" if d.kind == "art" else "a spell that is cast needs a cast_cost")
		if d.get("experiment", false) and d.kind == "art":  # magic2
			v.error("%s: spells (%s)" % [sources["spells/" + id], id], "an art can't be worked out alone (\"experiment\")")
		if d.get("innate", false):   # 0.58: known to anyone with the magic skill, so nothing to learn, teach, work out or build on
			var lc: Dictionary = d.get("learn_cost", {})
			if d.kind != "utility" or d.get("experiment", false) or not d.get("requires_spells", []).is_empty() or d.get("requires_art", false) \
					or lc.has("need") or lc.has("also") or lc.has("attribute"):
				v.error("%s: spells (%s)" % [sources["spells/" + id], id], "an innate spell is a utility spell with an empty learn_cost, never worked out alone and building on nothing")
			for o in ids("spells"):
				if id in get_def("spells", o).get("requires_spells", []):
					v.error("%s: spells (%s)" % [sources["spells/" + o], o], "a spell can't build on an innate one (\"%s\")" % id)
		_check_spell_mods(v, id, d)   # 0.82
		# 0.42: the tree. A spell builds on others, never on itself (however far round), never on an art.
		for r in d.get("requires_spells", []):
			if has("spells", String(r)) and get_def("spells", String(r)).kind == "art":
				v.error("%s: spells (%s)" % [sources["spells/" + id], id], "a spell can't build on an art (\"%s\")" % r)
		var seen := {}
		var todo: Array = d.get("requires_spells", []).duplicate()
		while not todo.is_empty():
			var r := String(todo.pop_back())
			if r == id:
				v.error("%s: spells (%s)" % [sources["spells/" + id], id], "requires_spells comes back round to the spell itself")
				break
			if seen.has(r) or not has("spells", r):
				continue
			seen[r] = true
			todo.append_array(get_def("spells", r).get("requires_spells", []))
	_check_peoples(v, declared)
	var chars := {}
	for id in ids("terrain"):
		var c: String = get_def("terrain", id).char
		if chars.has(c):
			v.error("%s: terrain (%s)" % [sources["terrain/" + id], id], "map character \"%s\" is already used by %s" % [c, chars[c]])
		chars[c] = id
	_check_config(v)
	for id in maps:
		_check_map(id, chars, v)


## The peoples (design 3): one is the default; what their traits name exists (needs, skills
## that aren't taught-gated for a starting level, declared terrain tags).
func _check_peoples(v: Validator, declared: Dictionary) -> void:
	if ids("peoples").is_empty():
		return  # data from before the peoples: everyone is as the rest of the data has them
	var defaults := []
	for id in ids("peoples"):
		var d := get_def("peoples", id)
		var w := "%s: peoples (%s)" % [sources["peoples/" + id], id]
		if d.get("default", false):
			defaults.append(id)
		for n in d.get("need_rates", {}):
			if not has("needs", n):
				v.error(w + ".need_rates", "there is no need \"%s\"" % n)
		for sk in d.get("aptitudes", {}):
			if not has("skills", sk):
				v.error(w + ".aptitudes", "there is no skill \"%s\"" % sk)
		for sk in d.get("skills", {}):
			if not has("skills", sk):
				v.error(w + ".skills", "there is no skill \"%s\"" % sk)
			elif get_def("skills", sk).get("taught_gated", false):
				v.error(w + ".skills", "\"%s\" is taught-gated: a people can't be born knowing it (give an aptitude instead)" % sk)
		for t in d.get("walk", {}).get("terrain", {}):
			if not declared.terrain.has(t):
				v.error(w + ".walk.terrain", "no terrain declares the tag \"%s\"" % t)
	if defaults.size() != 1:
		v.error("peoples/", "exactly one people should be \"default\" (found %d: %s)" % [defaults.size(), ", ".join(defaults)])
	elif ids("peoples").all(func(p): return float(get_def("peoples", p).weight) <= 0.0):
		v.error("peoples/", "some people needs a weight above 0 (who would arrive from elsewhere?)")


func _check_bond(id: String, v: Validator) -> void:
	var d := get_def("bonds", id)
	var w := "%s: bonds (%s)" % [sources["bonds/" + id], id]
	var between: Array = d.between
	var roles: Array = d.roles.keys()
	if between.size() != 2:
		v.error(w, "\"between\" should name the two kinds of entity, e.g. [\"person\", \"place\"]")
		return
	if d.symmetric:
		if roles.size() != 1:
			v.error(w, "a symmetric bond has one role, used at both ends")
		if between[0] != between[1]:
			v.error(w, "a symmetric bond joins two entities of the same kind")
	elif roles.size() != 2:
		v.error(w, "a bond has two roles, in the same order as \"between\"")
		return
	for i in roles.size():
		var role: Dictionary = d.roles[roles[i]]
		if between[i] == "place":
			if role.has("obligations") or role.has("requests"):
				v.error(w + ".roles." + roles[i], "a place has no agency: give it \"provides\", not obligations or requests")
		elif between[i] == "group":  # groups (slice 6): the group entity acts only through its leader
			if role.has("obligations") or role.has("requests"):
				v.error(w + ".roles." + roles[i], "a group acts through its leader: give its side \"provides\", not obligations or requests")
		elif role.has("provides"):
			v.error(w + ".roles." + roles[i], "only a place or group role \"provides\"")


## 0.54 (systems/bent.gd): every theme's traits, skills, land words, effects and aims name what
## exists; opposed pairs name themes.
## 0.54.2: the nature section's deeds are vocabulary and name traits that exist.
func _check_nature(v: Validator) -> void:
	var trait_ids := {}
	for t in config.get("traits", []):
		trait_ids[String(t.id)] = true
	for d in config.get("nature", {}).get("deeds", {}):
		if not d in Vocab.NATURE_DEEDS:
			v.error("config: nature.deeds", "\"%s\" isn't a deed; allowed: %s" % [d, ", ".join(Vocab.NATURE_DEEDS)])
		for t in config.nature.deeds[d].traits:
			if not trait_ids.has(t):
				v.error("config: nature.deeds.%s" % d, "there is no trait \"%s\"" % t)


## 0.59 (systems/repute.gd): every source names a deed listed, deeds are listed once, and a
## deed's bents are themes (or `short`: how short of food the listener's village is).
func _check_repute(v: Validator) -> void:
	var r: Dictionary = config.get("repute", {})
	var themes := {"short": true}
	for t in config.get("themes", {}).get("list", []):
		themes[String(t.id)] = true
	var deeds := {}
	for d in r.get("deeds", []):
		if deeds.has(String(d.id)):
			v.error("config: repute.deeds", "\"%s\" is listed twice" % d.id)
		deeds[String(d.id)] = true
		for k in d.get("bents", {}):
			if not themes.has(k):
				v.error("config: repute.deeds.%s.bents" % d.id, "there is no theme \"%s\"" % k)
	for i in r.get("sources", []).size():
		var s: Dictionary = r.sources[i]
		if not deeds.has(String(s.deed)):
			v.error("config: repute.sources[%d]" % i, "there is no deed \"%s\"" % s.deed)
		for k in ["by", "for"]:
			var role := String(s.get(k, "who:0" if k == "by" else ""))
			if role != "" and not (role.begins_with("who:") or role.begins_with("data:")):
				v.error("config: repute.sources[%d].%s" % [i, k], "should be \"who:<n>\" or \"data:<key>\"")
		var at := String(s.get("at", ""))
		if at != "" and not (at.begins_with("data:") or at in ["near", "plan", "home:by"]):
			v.error("config: repute.sources[%d].at" % i, "should be \"data:<key>\", \"near\", \"plan\" or \"home:by\"")


func _check_themes(v: Validator) -> void:
	var th: Dictionary = config.get("themes", {})
	var ids := {}
	for t in th.get("list", []):
		ids[String(t.id)] = true
	var trait_ids := {}
	for t in config.get("traits", []):
		trait_ids[String(t.id)] = true
	for t in th.get("list", []):
		var w := "config: themes.%s" % t.id
		for k in t.traits:
			if not trait_ids.has(k):
				v.error(w + ".traits", "there is no trait \"%s\"" % k)
		for k in t.get("skills", {}):
			if not has("skills", k):
				v.error(w + ".skills", "there is no skill \"%s\"" % k)
		for k in t.get("land", {}):
			if not k in Vocab.THEME_LAND:
				v.error(w + ".land", "\"%s\" isn't a land word; allowed: %s" % [k, ", ".join(Vocab.THEME_LAND)])
		for k in t.get("effects", {}):
			if not k in Vocab.THEME_EFFECTS:
				v.error(w + ".effects", "\"%s\" isn't a theme effect; allowed: %s" % [k, ", ".join(Vocab.THEME_EFFECTS)])
		for k in t.get("env", {}):
			if not k in Vocab.THEME_ENV:
				v.error(w + ".env", "\"%s\" isn't a land feature; allowed: %s" % [k, ", ".join(Vocab.THEME_ENV)])
		for kind in ["grumble", "content"]:
			for dir in t.get(kind, {}):
				if (t[kind][dir] as Array).size() != 3:
					v.error(w + "." + kind, "%s: three phrasings (one says, several say, its folk say)" % dir)
	var env: Dictionary = th.get("env", {})
	for k in env.get("words", {}):
		if not k in Vocab.THEME_ENV:
			v.error("config: themes.env.words", "\"%s\" isn't a land feature" % k)
		for dir in ["more", "less", "love_more", "love_less"]:
			if (env.words[k].get(dir, []) as Array).size() != 3:
				v.error("config: themes.env.words.%s" % k, "%s: three phrasings" % dir)
		for tk in ["theme_more", "theme_less"]:
			if String(env.words[k].get(tk, "")) != "" and not ids.has(String(env.words[k][tk])):
				v.error("config: themes.env.words.%s" % k, "%s names no theme" % tk)
	for k in env.get("full", {}).keys() + env.get("base", {}).keys():
		if not k in Vocab.THEME_ENV:
			v.error("config: themes.env", "\"%s\" isn't a land feature" % k)
	for o in th.get("opposed", []):
		if not ids.has(String(o.a)) or not ids.has(String(o.b)):
			v.error("config: themes.opposed", "%s and %s should both be themes" % [o.a, o.b])
	for gid in ids("goals"):
		var g: Dictionary = get_def("goals", gid)
		if g.has("theme") and not ids.has(String(g.theme)):
			v.error("goals: %s" % gid, "there is no theme \"%s\"" % g.theme)
		if String(g.kind) == "skill" and g.get("skills", []).is_empty():
			v.error("goals: %s" % gid, "a skill aim names its skills")
		if String(g.kind) == "spells_of" and g.get("spells", []).is_empty():
			v.error("goals: %s" % gid, "a spells aim names its spells")
		for n in g.get("next", []):   # 0.76: a path goes on to a later tier
			if has("goals", String(n)) and int(get_def("goals", String(n)).get("tier", 1)) <= int(g.get("tier", 1)):
				v.error("goals: %s" % gid, "%s comes after it, so its tier should be higher" % n)
		for b in g.get("reward", {}).get("boons", []):
			if String(b.kind) == "need" and (not b.has("need") or not b.has("mult")):
				v.error("goals: %s" % gid, "a need boon names its need and mult")
			elif String(b.kind) == "sight" and not b.has("tiles"):
				v.error("goals: %s" % gid, "a sight boon names its tiles")
			elif String(b.kind) in ["learn", "yield", "pace"] and not b.has("mult"):
				v.error("goals: %s" % gid, "a %s boon names its mult" % b.kind)


func _check_config(v: Validator) -> void:
	var cal: Dictionary = config.calendar
	for s in cal.seasons:
		var d = cal.daylight.get(s)
		if d == null:
			v.error("config: calendar.daylight", "no sunrise and sunset for %s" % s)
		elif d.size() != 2 or d[0] >= d[1]:
			v.error("config: calendar.daylight.%s" % s, "should be [sunrise hour, sunset hour], sunrise first")
	for s in cal.daylight:
		if not s in cal.seasons:
			v.error("config: calendar.daylight.%s" % s, "isn't one of the calendar's seasons")
	for s in cal.seasons:
		var tr = config.climate.temperature.get(s)
		if tr == null or tr.size() != 2 or tr[0] > tr[1]:
			v.error("config: climate.temperature", "%s needs [coldest, warmest]" % s)
	for b in config.climate.get("bands", {}):   # 1.0: a band's seasons are the calendar's
		for part in ["temp_c", "wet_mult"]:
			for s in config.climate.bands[b].get(part, {}):
				if not s in cal.seasons:
					v.error("config: climate.bands.%s.%s.%s" % [b, part, s], "isn't one of the calendar's seasons")
	var pts: Array = config.spoilage.by_temperature
	for i in pts.size():
		if pts[i].size() != 2 or (i > 0 and pts[i][0] <= pts[i - 1][0]):
			v.error("config: spoilage.by_temperature", "should be [C, multiplier] points, coldest first")
	for sk in config.start.skills:
		if not has("skills", sk):
			v.error("config: start.skills", "there is no skill \"%s\"" % sk)
	for sk in config.skills.get("curves", {}):   # 0.60: a gathering skill's yield curve (Work.curve_at)
		if not has("skills", sk):
			v.error("config: skills.curves", "there is no skill \"%s\"" % sk)
		elif float(config.skills.curves[sk].most) < float(config.skills.curves[sk].least):
			v.error("config: skills.curves.%s" % sk, "most should be at least least: the curve rises")
	_check_themes(v)
	_check_repute(v)   # 0.59
	_check_gods(v)   # 0.81
	_check_nature(v)
	if not maps.has(config.start.map):
		v.error("config: start.map", "there is no map \"%s\" in data/maps/" % config.start.map)
	for item in config.trade.material_value:  # trade (slice 5): the materials table names items
		if not has("items", item):
			v.error("config: trade.material_value", "there is no item \"%s\"" % item)


func _check_map(id: String, chars: Dictionary, v: Validator) -> void:
	var m: Dictionary = maps[id].meta
	var rows: PackedStringArray = maps[id].rows
	var w := "maps/%s" % id
	if m.size.size() != 2:
		v.error(w + "/map.json: size", "should be [width, height]")
		return
	var width: int = m.size[0]
	var height: int = m.size[1]
	if rows.size() != height:
		v.error(w + "/terrain.txt", "has %d rows; map.json says %d" % [rows.size(), height])
		return
	for y in height:
		if rows[y].length() != width:
			v.error(w + "/terrain.txt", "row %d is %d tiles wide; map.json says %d" % [y + 1, rows[y].length(), width])
			return
		for x in width:
			if not chars.has(rows[y][x]):
				v.error(w + "/terrain.txt", "row %d, column %d: \"%s\" isn't any terrain's map character" % [y + 1, x + 1, rows[y][x]])
				return
	var walkable := func(p: Array) -> bool:
		return p[0] < width and p[1] < height and get_def("terrain", chars[rows[p[1]][p[0]]]).walkable
	if m.spawn.size() != 2 or not walkable.call(m.spawn):
		v.error(w + "/map.json: spawn", "should be [x, y] on a walkable tile inside the map")
	for i in m.structures.size():
		var s: Dictionary = m.structures[i]
		var fp: Array = get_def("structures", s.type).footprint
		if s.pos.size() != 2 or s.pos[0] + fp[0] > width or s.pos[1] + fp[1] > height:
			v.error(w + "/map.json: structures[%d]" % i, "%s doesn't fit inside the map at %s" % [s.type, s.pos])
			continue
		for dy in fp[1]:
			for dx in fp[0]:
				if not walkable.call([s.pos[0] + dx, s.pos[1] + dy]):
					v.error(w + "/map.json: structures[%d]" % i, "%s at %s stands on ground nobody can walk on" % [s.type, s.pos])
					return
	for i in m.places.size():
		var a: Array = m.places[i].area
		if a.size() != 4 or a[0] + a[2] > width or a[1] + a[3] > height:
			v.error(w + "/map.json: places[%d]" % i, "area should be [x, y, width, height] inside the map")
	var gate_ids := {}
	for i in m.get("gates", []).size():  # slice 7: a gate is a walkable tile on the map's edge, named once
		var gt: Dictionary = m.gates[i]
		var on_edge: bool = gt.pos.size() == 2 and (gt.pos[0] == 0 or gt.pos[1] == 0 or gt.pos[0] == width - 1 or gt.pos[1] == height - 1)
		if not on_edge or not walkable.call(gt.pos):
			v.error(w + "/map.json: gates[%d]" % i, "pos should be [x, y] on a walkable tile at the map's edge")
		if gate_ids.has(gt.id):
			v.error(w + "/map.json: gates[%d]" % i, "\"%s\" is already a gate" % gt.id)
		gate_ids[gt.id] = true
	_check_cast(id, m, walkable, v)


## The map's people, bonds, opinions and stores refer to things that exist.
func _check_cast(id: String, m: Dictionary, walkable: Callable, v: Validator) -> void:
	var w := "maps/%s/map.json" % id
	var who := {"pc": "person"}
	for p in m.places:
		who[p.id] = "place"
	var under := func(pos: Array) -> String:  # the structure type whose footprint covers pos
		for s in m.structures:
			var fp: Array = get_def("structures", s.type).footprint
			if Rect2i(s.pos[0], s.pos[1], fp[0], fp[1]).has_point(Vector2i(pos[0], pos[1])):
				return s.type
		return ""
	for i in m.get("people", []).size():
		var p: Dictionary = m.people[i]
		var at := w + ": people[%d] (%s)" % [i, p.id]
		if who.has(p.id):
			v.error(at, "\"%s\" is already used by another person or place" % p.id)
		who[p.id] = "person"
		if p.pos.size() != 2 or not walkable.call(p.pos):
			v.error(at, "pos should be [x, y] on walkable ground")
		var hut: String = under.call(p.bed) if p.bed.size() == 2 else ""
		if hut == "" or get_def("structures", hut).get("capacity", 0) <= 0:
			v.error(at, "bed should be a tile inside a dwelling (a structure with capacity)")
		for sk in p.get("skills", {}):
			if not has("skills", sk):
				v.error(at, "there is no skill \"%s\"" % sk)
	for i in m.get("bonds", []).size():
		var b: Dictionary = m.bonds[i]
		var between: Array = get_def("bonds", b.type).get("between", [])
		for side in [["a", 0], ["b", 1]]:
			var name: String = b[side[0]]
			if not who.has(name):
				v.error(w + ": bonds[%d]" % i, "\"%s\" isn't a person or place on this map" % name)
			elif between.size() == 2 and who[name] != between[side[1]]:
				v.error(w + ": bonds[%d]" % i, "a %s bond's %s should be a %s, \"%s\" is a %s" % [b.type, side[0], between[side[1]], name, who[name]])
	for i in m.get("opinions", []).size():
		var o: Dictionary = m.opinions[i]
		for name in [o.from, o.to]:
			if who.get(name, "") != "person":
				v.error(w + ": opinions[%d]" % i, "\"%s\" isn't a person on this map" % name)
	for i in m.get("stores", []).size():
		var t: String = under.call(m.stores[i].at)
		if t == "" or not get_def("structures", t).has("storage"):
			v.error(w + ": stores[%d]" % i, "at should be a tile of a structure with storage")
	for i in m.get("livestock", []).size():  # kept animals (slice 5): at a place of the map, of a kept kind
		var l: Dictionary = m.livestock[i]
		if who.get(l.place, "") != "place":
			v.error(w + ": livestock[%d]" % i, "\"%s\" isn't a place on this map" % l.place)
		if has("animals", l.animal) and not get_def("animals", l.animal).has("livestock"):
			v.error(w + ": livestock[%d]" % i, "%s is wild, not kept" % l.animal)


## 0.82 (systems/magic.gd, spellcraft): a spell grows 2 or 3 modifiers, each of its own id, each fitting the
## spell: numbers added only to the effect's own (a bolt's "bonus" its damage), never to nothing or below;
## a burn, a quickened step or a stun only on a bolt (a stun also on an unweaving), a block only on an
## unweaving, a hush only on the art, the next cast free only on a spell that is cast, more range only
## where the spell reaches (or the art). An art is never cast, so it never cools.
func _check_spell_mods(v: Validator, id: String, d: Dictionary) -> void:
	var w := "%s: spells (%s)" % [sources["spells/" + id], id]
	var mods: Array = d.get("modifiers", [])
	if mods.size() < 2 or mods.size() > 3:
		v.error(w, "a spell grows 2 or 3 modifiers (has %d)" % mods.size())
	if d.kind == "art" and int(d.get("cooldown", 0)) != 0:
		v.error(w, "an art is never cast, so its cooldown is 0")
	var eff: Dictionary = d.effect
	var t := String(eff.type)
	var ids := {}
	for m in mods:
		var mw := "%s modifier %s" % [w, String(m.get("id", "?"))]
		if ids.has(m.id):
			v.error(mw, "listed twice")
		ids[m.id] = true
		for k in m.get("add", {}):
			if k == "bonus":
				if t != "bolt":
					v.error(mw, "\"bonus\" (damage) is a bolt's")
			elif not eff.has(k) or not (eff[k] is float or eff[k] is int):
				v.error(mw, "adds to \"%s\", which the effect hasn't as a number" % k)
			elif float(eff[k]) + float(m.add[k]) <= 0.0:
				v.error(mw, "takes \"%s\" to nothing or below" % k)
		if (m.has("burn") or m.has("haste")) and t != "bolt":
			v.error(mw, "a burn or a quickened step is a bolt's")
		if m.has("stun") and t != "bolt" and t != "unweave":
			v.error(mw, "a stun is a bolt's or an unweaving's")
		if m.has("block") and t != "unweave":
			v.error(mw, "a block is an unweaving's")
		if m.has("hush") and t != "art":
			v.error(mw, "a hush is the art's")
		if m.get("free_next", false) and t == "art":
			v.error(mw, "an art is never cast: nothing to make free")
		if m.has("range") and int(d.range) <= 0 and t != "art":
			v.error(mw, "more range on a spell that works only on its caster")


## 0.81 (systems/gods.gd): the gods' traits, aims and shrines name what exists; six of them,
## each its own taboo; the shrines are three levels, each raised to the next.
func _check_gods(v: Validator) -> void:
	var c: Dictionary = config.get("gods", {})
	if c.is_empty():
		return
	var trait_ids := {}
	for t in config.get("traits", []):
		trait_ids[String(t.id)] = true
	var seen := {}
	var taboos := {}
	var lists: Array = [["godless", c.get("godless_traits", {}), c.get("godless_aims", {})]]
	for g in c.list:
		if seen.has(String(g.id)):
			v.error("config: gods.list", "\"%s\" is listed twice" % g.id)
		seen[String(g.id)] = true
		if taboos.has(String(g.taboo)):
			v.error("config: gods.list.%s" % g.id, "taboo \"%s\" is another god's" % g.taboo)
		taboos[String(g.taboo)] = true
		lists.append([String(g.id), g.traits, g.aims])
	for l in lists:
		for t in l[1]:
			if not trait_ids.has(String(t)):
				v.error("config: gods.%s.traits" % l[0], "there is no trait \"%s\"" % t)
		for a in l[2]:
			if not has("goals", String(a)):
				v.error("config: gods.%s.aims" % l[0], "there is no goal \"%s\"" % a)
	var sh: Array = c.shrines
	if sh.size() != 3 or c.per_offering.size() != 3 or c.raise_at.size() != 3:
		v.error("config: gods", "shrines, per_offering and raise_at should each have three, a level each")
		return
	for i in sh.size():
		var d: Dictionary = get_def("structures", String(sh[i]))
		if int(d.get("god_shrine", 0)) != i + 1:
			v.error("config: gods.shrines", "%s should have god_shrine %d" % [sh[i], i + 1])
		if i < 2 and String(d.get("upgrades_to", "")) != String(sh[i + 1]):
			v.error("config: gods.shrines", "%s should be raised to %s" % [sh[i], sh[i + 1]])
