extends RefCounted
## 0.51 (playtest: "consider: 'the homestead' not being unique. Give it a name like Brackenford
## or eastwhatever. Then it evolves just like any other village, and new PCs can join other
## villages seamlessly as the homestead"): every map place is a village with a name, and the
## player's home is whichever of them they live in.
##
## - **Names.** A place's name is its place entity's `name`; the map's place dicts carry it as
##   their `label` (`sync_names`), so everything that names a place (`Places.label`,
##   `map.place_at(...).label`, the map and the minimap) says it. A map place marked `unnamed`
##   (the map's first clearing, id "homestead") is named once a world in its naming culture's
##   style (0.97: by a hash, no draw): at founding, and once on load for an older world (`name_places`).
##   The entity's `ai.named` says it has been (a whole number: no format change).
## - **Renaming** (`rename_place {place, name}`): someone who lives there, or its head, may
##   give it a new name (`rename_refusal`). History event `renamed {place, from, to}`.
## - **Arriving.** `arrival_spot`: where someone comes to a place (the map's spawn for the place
##   that holds it, else the open walkable tile nearest the middle of its area).
## - **The line's home.** `line_home`: the player's home if it is a map place, else the home of
##   the last character of the lineage who had one, else the first place (`world.homestead`).
##   For what tells "your village's" story even while the player has no home (the skip).
##
## `world.homestead` stays the id of the first place entity: it still keeps the world's own
## book-keeping on its `ai` (the almanac, the worked land, the years, the asks' budget, the
## explored map, the news stamps, what was taken down...). That is the world's, not the
## village's: it does not follow the player.

const Places := preload("res://sim/systems/places.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const NAMED := "named"          # on a place entity's ai: 1 once a world has named it (or it was renamed)
const NAME_MIN := 2
const NAME_MAX := 24
const RENAME_KIND := "renamed"


## The name of a map place in this world (its entity's), else the map's label, else "".
static func name_of(world, place_id: String) -> String:
	var e = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if e != null and String(e.name) != "":
		return String(e.name)
	for p in world.map.places:
		if String(p.id) == place_id:
			return String(p.get("label", place_id))
	return ""


## Puts each place entity's name on the map's place dicts, as their label. Called after
## founding, after loading, and after a rename.
static func sync_names(world) -> void:
	for p in world.map.places:
		var e = world.entities.get(int(world.place_ids.get(String(p.id), -1)))
		if e != null and String(e.name) != "":
			p["label"] = _cap(String(e.name))


## Names every `unnamed` map place that no one has named yet (founding and, once, on load).
## `given` {place id: name} names those first (a new world's `opts.village_name`).
## 0.97 (the designer: "Drop the 'Homestead' concept: every place is a village, interchangeable"):
## the name is picked the way a founded village's is, in the place's naming culture (`pick_name`:
## the map place's `tongue`, else the entity's, else the plain English heads and tails), by a hash
## of the place and the world's seed: **no draw on `world.rng`** (0.51 drew one and put the state
## back; a hash needs neither, and a seed's world runs as it did). A place still carrying a
## placeholder for a name (`placeholder`: "the homestead", the data's `start.homestead_name`, or
## nothing at all on an `unnamed` place) is named too, even if stamped `ai.named` already: no
## world reads "the homestead" for a name. Stamped `ai.named` 1, so it happens once. Returns
## [[place id, the name it had, its name now]] for those the data named.
static func name_places(world, defs, given := {}) -> Array:
	var out := []
	for p in world.map.places:
		var pid := String(p.id)
		var e = world.entities.get(int(world.place_ids.get(pid, -1)))
		if e == null:
			continue
		var wanted := clean_name(String(given.get(pid, "")))
		if wanted != "" and name_clash(world, defs, wanted, pid) == "":
			e.name = wanted
			e.ai[NAMED] = 1
			continue
		var unnamed := bool(p.get("unnamed", false))
		var held := placeholder(defs, String(e.name)) and (unnamed or String(e.name) != "")
		if not held and (not unnamed or int(e.ai.get(NAMED, 0)) > 0):
			continue
		var was := String(e.name)
		var tongue := String(p.get("tongue", ""))
		if tongue == "":
			tongue = String(e.ai.get("tongue", ""))
		e.name = pick_name(world, defs, pid, tongue)
		e.ai[NAMED] = 1
		out.append([pid, was, String(e.name)])
	sync_names(world)
	return out


## 0.97: true for what a place was called before it had a name of its own: "", "the homestead",
## or the data's `start.homestead_name`, in any case.
static func placeholder(defs, n: String) -> bool:
	var l := n.strip_edges().to_lower()
	return l == "" or l == "the homestead" or l == String(defs.config.start.get("homestead_name", "the homestead")).to_lower()


## 0.97: a name for `pid` in the style of `tongue` (a naming culture; "" the plain English heads
## and tails), none taken by another place here or beyond the map, picked by a hash of the place
## and the world's seed, with no draw. Falls back to the plain style, then to every style in turn;
## never a placeholder.
static func pick_name(world, defs, pid: String, tongue := "") -> String:
	return pick_from(defs, name_key_of(pid, int(world.world_seed)), tongue, taken_keys(world, defs, pid))


## 0.97: the hash a place's name is picked by (`n` > 0: the new-world screen's "Suggest another").
static func name_key_of(pid: String, p_seed: int, n := 0) -> int:
	return absi(hash([pid, p_seed, "village name"])) if n == 0 else absi(hash([pid, p_seed, "village name", n]))


## 0.97: pick_name's rule on its own, with no world: the style of `tongue` first, then the plain one,
## then every style; the names whose `Newcomer.name_key` is in `taken` left out; `key` picks. The
## new-world screen suggests the start village's name by it, from the map it has made.
static func pick_from(defs, key: int, tongue: String, taken: Dictionary) -> String:
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	var tried := []
	var first := PLAIN
	if tongue != "":
		first = Lazy.l("res://sim/systems/tongues.gd").place_style(defs, tongue)
	for st in [first, PLAIN] + styles(defs):
		if st in tried:
			continue
		tried.append(st)
		var out := []
		for n in style_names(defs, st):
			if not taken.has(Newcomer.name_key(String(n))):
				out.append(n)
		if not out.is_empty():
			return String(out[posmod(key, out.size())])
	return "Newbury"   # (every name of every style taken: never on a real map)


## A name in the style of the map's villages: a head and a tail from `start.village_names`
## ("Alder" + "ley"), not one any place on the map or beyond it has (by `Newcomer.name_key`),
## and never a head ending in the letter its tail starts with ("Ash" + "hithe"). One draw.
## 0.84 (folk): with `peoples` ({people id: weight}, e.g. the founder's), the style is chosen for
## them first (`pick_style`, a hash of the place: no draw), then one draw among that style's names.
static func generate_name(world, defs, for_place := "", peoples := {}, tongue := "") -> String:
	var style := PLAIN if peoples.is_empty() else pick_style(defs, peoples, absi(hash([for_place, int(world.world_seed), "village name"])))
	if tongue != "":
		style = Lazy.l("res://sim/systems/tongues.gd").place_style(defs, tongue)   # 0.93: the village's culture
	var out := name_choices(world, defs, for_place, style)
	if out.is_empty() and style != PLAIN:
		out = name_choices(world, defs, for_place)
	if out.is_empty():
		return pick_name(world, defs, for_place)   # 0.97: never a placeholder (no draw: every name of the style was taken)
	return String(out[world.rng.randi_range(0, out.size() - 1)])


## Every name generate_name could give (heads and tails, in the data's order), none of them taken.
## 0.84 (folk): of a `style` (PLAIN, the English heads and tails; or one of `village_names.styles`).
static func name_choices(world, defs, for_place := "", style := PLAIN) -> Array:
	var taken := taken_keys(world, defs, for_place)
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	var out := []
	for n in style_names(defs, style):
		if not taken.has(Newcomer.name_key(String(n))):
			out.append(n)
	return out


## 0.83 (sim/systems/strikeout.gd): a name in the same style picked by `key` (a hash of the spot and
## how many times "Suggest another" was pressed), with no draw on world.rng: suggesting moves no
## other chance in the world. "" if every name is taken.
## 0.84 (folk; playtest: "still suggesting very english names"): with `peoples`, the style is picked
## by the key too (`pick_style`), so "Suggest another" goes through elvish, dwarvish, orcish and
## the old English ones by the founder's people.
static func suggest_name(world, defs, key: int, peoples := {}, tongue := "") -> String:
	var style := PLAIN if peoples.is_empty() else pick_style(defs, peoples, key)
	if tongue != "":
		style = Lazy.l("res://sim/systems/tongues.gd").place_style(defs, tongue)   # 0.93: the founders' culture
	var out := name_choices(world, defs, "", style)
	if out.is_empty() and style != PLAIN:
		out = name_choices(world, defs)
	if out.is_empty():
		return ""
	return String(out[posmod(key / 7 if style != PLAIN else key, out.size())])


# --- 0.84 (folk): name styles -------------------------------------------------------------------
#
# The designer: "The villages on this map are all very English sounding... Let's do more fantasy
# names. Elvish names, dwarvish names, orcish names. Don't copyright infringe obvs". Each style is
# a head and a tail from `start.village_names.styles.<style>` (invented syllables, held by
# tests/test_folk084.py against the place names of the well-known fantasy works); PLAIN is the old
# English heads and tails. A village's style is drawn by its people: `peoples` weights in each
# style (and `plain` for the old one), against the people of the village (a mapgen kind's
# `peoples`, a founder's own). New lands' villages (atlas.gd), Strike Out's suggestions, an
# Exodus's founding and the summaries of lands not yet built (`Atlas.restyle`) use them; the
# villages that stand keep their names.

const PLAIN := "plain"
const VOWELS := "aeiouy"
static var _style_names := {}
static var _style_defs = null


## Every head-and-tail name of a style, in the data's order: no head ending in the letter its tail
## begins with, and (the new styles) no vowel against a vowel ("Vae" + "ova").
static func style_names(defs, style: String) -> Array:
	if _style_defs != defs:
		_style_defs = defs
		_style_names = {}
	if _style_names.has(style):
		return _style_names[style]
	var cfg: Dictionary = defs.config.start.get("village_names", {})
	var src: Dictionary = cfg if style == PLAIN else cfg.get("styles", {}).get(style, {})
	var out := []
	for h in src.get("heads", []):
		for t in src.get("tails", []):
			var hs := String(h)
			var ts := String(t)
			if hs == "" or ts == "":
				continue
			var a := hs.substr(hs.length() - 1).to_lower()
			var b := ts.substr(0, 1).to_lower()
			if a == b or (style != PLAIN and VOWELS.contains(a) and VOWELS.contains(b)):
				continue
			out.append(hs + ts)
	_style_names[style] = out
	return out


## {people id: how many} of `folk` (people entities; the data's default people for none given).
static func peoples_of(folk: Array, defs) -> Dictionary:
	var out := {}
	var dflt: String = Lazy.l("res://sim/systems/peoples.gd").default_id(defs)
	for e in folk:
		if e == null:
			continue
		var p := String(e.people) if String(e.people) != "" else dflt
		out[p] = int(out.get(p, 0)) + 1
	if out.is_empty() and dflt != "":
		out[dflt] = 1
	return out


## The styles there are (PLAIN first).
static func styles(defs) -> Array:
	var out := [PLAIN]
	var st: Dictionary = defs.config.start.get("village_names", {}).get("styles", {})
	var ks := st.keys()
	ks.sort()
	out.append_array(ks)
	return out


## Each style's weight for a village of `peoples` ({people id: weight}).
static func style_weights(defs, peoples: Dictionary) -> Dictionary:
	var cfg: Dictionary = defs.config.start.get("village_names", {})
	var out := {}
	for style in styles(defs):
		var by: Dictionary = cfg.get("plain", {}) if style == PLAIN else cfg.styles[style].get("peoples", {})
		var wsum := 0.0
		for p in peoples:
			wsum += float(peoples[p]) * float(by.get(String(p), 0.0))
		out[style] = wsum
	return out


## A style for a village of `peoples`, by `key` (a hash: no draw), in proportion to the weights;
## PLAIN when nothing leans anywhere.
static func pick_style(defs, peoples: Dictionary, key: int) -> String:
	var ws := style_weights(defs, peoples)
	var total := 0.0
	for s in ws:
		total += float(ws[s])
	if total <= 0.0:
		return PLAIN
	var x := float(posmod(key, 10007)) / 10007.0 * total
	for s in styles(defs):
		x -= float(ws[s])
		if x < 0.0:
			return String(s)
	return PLAIN


## The name keys no new place may take: every place on the map but `for_place`, the far places,
## and (0.84 folk: names unique across the world) every village in the atlas's summaries.
static func taken_keys(world, defs, for_place := "") -> Dictionary:
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	var out := {}
	for p in world.map.places:
		if String(p.id) == for_place:
			continue
		out[Newcomer.name_key(name_of(world, String(p.id)))] = true
		out[Newcomer.name_key(String(p.get("map_label", "")))] = true
	if defs.config.has("far"):
		for fname in defs.config.far.get("names", []):
			out[Newcomer.name_key(String(fname))] = true
	for fp in world.far.get("places", []):
		out[Newcomer.name_key(String(fp.get("name", "")))] = true
	for k in world.atlas.get("maps", {}):
		for v in world.atlas.maps[k].get("villages", []):
			if k == world.cell and v.has("id") and String(v.id) == for_place:
				continue
			out[Newcomer.name_key(String(v.get("name", "")))] = true
	out.erase(Newcomer.name_key(""))
	return out


## A name as the player typed it, tidied: spaces collapsed and trimmed, each word's first
## letter raised. "" if it isn't a name (too short or long, or with anything but letters,
## spaces, hyphens and apostrophes in it).
static func clean_name(raw: String) -> String:
	var words := raw.strip_edges().split(" ", false)
	var bits := PackedStringArray()
	for w in words:
		bits.append(w.substr(0, 1).to_upper() + w.substr(1))
	var s := " ".join(bits)
	if s.length() < NAME_MIN or s.length() > NAME_MAX:
		return ""
	var letters := 0
	for ch in s:
		if ch == " " or ch == "-" or ch == "'":
			continue
		if ch.to_lower() == ch.to_upper():   # not a letter (digits, signs: neither case)
			return ""
		letters += 1
	return s if letters >= NAME_MIN else ""


## Why `n` can't be a place's name ("" if it can): another place on the map, or one beyond it,
## is called that already.
static func name_clash(world, defs, n: String, for_place := "") -> String:
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	var k: String = Newcomer.name_key(n)
	for p in world.map.places:
		if String(p.id) == for_place:
			continue
		if Newcomer.name_key(name_of(world, String(p.id))) == k or Newcomer.name_key(String(p.get("map_label", ""))) == k:
			return "%s is already the name of a place." % _cap(name_of(world, String(p.id)))
	var far_names: Array = []
	if defs.config.has("far"):
		far_names.append_array(defs.config.far.get("names", []))
	for fp in world.far.get("places", []):
		far_names.append(String(fp.get("name", "")))
	for kk in world.atlas.get("maps", {}):   # 0.84 (folk): unique across the world, the lands beyond too
		if kk == world.cell:
			continue
		for v in world.atlas.maps[kk].get("villages", []):
			far_names.append(String(v.get("name", "")))
	for fname in far_names:
		if Newcomer.name_key(String(fname)) == k:
			return "%s is a place beyond the map." % String(fname)
	return ""


## Whether `e` may name the place: they head it (0.96; nobody heading it, they live there).
static func may_rename(world, e, place_id: String) -> bool:
	if e == null or not e.alive or not world.place_ids.has(place_id):
		return false
	# 0.96 (the designer: "the player could rename a village without being its head"): its head names
	# it (Places.head_of: the one kept, else who would be); only a place nobody heads, its people
	var h = Places.head_of(world, world._defs, place_id) if world._defs != null else null
	if h != null:
		return int(h.id) == int(e.id)
	return Places.home_id(world, e) == place_id


## Why `e` can't rename the place `place_id` to `raw` ("" if they can).
static func rename_refusal(world, defs, e, place_id: String, raw: String) -> String:
	if not world.place_ids.has(place_id):
		return "That isn't a place that can be named."
	if not may_rename(world, e, place_id):
		return "Only the head of %s can rename it." % _cap(name_of(world, place_id))
	var n := clean_name(raw)
	if n == "":
		return "A name is %d to %d letters (and spaces, hyphens or apostrophes)." % [NAME_MIN, NAME_MAX]
	if n == name_of(world, place_id):
		return "It's called %s already." % n
	return name_clash(world, defs, n, place_id)


## The `rename_place` command: "" or why not.
static func rename(world, defs, e, place_id: String, raw: String) -> String:
	var why := rename_refusal(world, defs, e, place_id, raw)
	if why != "":
		return why
	var pe = world.entities[int(world.place_ids[place_id])]
	var was := name_of(world, place_id)
	pe.name = clean_name(raw)
	pe.ai[NAMED] = 1
	sync_names(world)
	world.record(RENAME_KIND, [e.id, pe.id], {"place": place_id, "from": was, "to": String(pe.name)}, true)
	return ""


## Where someone arriving at a place stands: the map's spawn if it lies in the place, else the
## walkable tile with nothing built on it nearest the middle of the place's area (ties to the
## north, then the west). The map's spawn when the place has no area.
static func arrival_spot(world, place_id: String) -> Vector2i:
	var area := Places.area(world, place_id)
	if area.size == Vector2i.ZERO or area.has_point(world.map.spawn):
		return world.map.spawn
	var mid: Vector2i = area.position + area.size / 2
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var p := Vector2i(x, y)
			if not world.map.walkable(p) or world.structure_at(p) != null:
				continue
			var d: int = (p - mid).length_squared()
			if d < best_d:
				best_d = d
				best = p
	return best if best.x >= 0 else world.map.spawn


## The village the line of player characters calls home: the player's own if it is a map place,
## else the last earlier character's who had one, else the first place.
static func line_home(world) -> String:
	var pc = world.pc_entity()
	var h: String = Places.home_id(world, pc) if pc != null else ""
	if h != "" and world.place_ids.has(h):
		return h
	for i in range(world.lineage.size() - 1, -1, -1):
		var e = world.entities.get(int(world.lineage[i].id))
		if e == null:
			continue
		h = Places.home_id(world, e)
		if h != "" and world.place_ids.has(h):
			return h
	for pid in world.place_ids:
		if int(world.place_ids[pid]) == int(world.homestead):
			return String(pid)
	return ""


static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s
