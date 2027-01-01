extends RefCounted
const Prof := preload("res://sim/core/prof.gd")   # (tools only)
const NONE := {}
const NO_TAGS := []
const Inventory := preload("res://sim/systems/inventory.gd")
## Where someone belongs: their home place (a "home" bond to a place entity), its area on
## the map, its store, its fire. Shared by the AI, requests and the settlement tier.

const Social := preload("res://sim/systems/social.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Entity := preload("res://sim/state/entity.gd")

## Groups (slice 6): a camping group's people call its camp home. Their home id is
## GROUP_HOME + the group's entity id ("group:17"); `area` is the camp, CAMP_SIZE square
## around the group's `pos`. No map place matches it, so to every settlement they are
## nobody's.
const GROUP_HOME := "group:"
const CAMP_SIZE := 6


## The map place id ("homestead", "brackenford") someone calls home, or, with no place, the
## camp of the group they belong to ("group:17"), or "".
static func home_id(world, e) -> String:
	if world._home_cache.has(e.id):
		return world._home_cache[e.id]
	var found := ""
	for b in Social.bonds_of(world, e.id):
		var o = world.entities.get(Social.other(b, e.id))
		if o == null or o.kind != "place":
			continue
		for map_id in world.place_ids:
			if world.place_ids[map_id] == o.id:
				found = map_id
		if found != "":
			break
	if found == "":
		found = group_home(world, e.id)
	world._home_cache[e.id] = found
	return found


## 0.83.3 (playtest: "How do I tell who lindenthorpes head is"): who heads a map place, as kept on
## it (Formations.head_of, nothing written: a screen may ask), or null (nobody lives there, or a
## band's camp). The screens' one way to it.
static func head_of(world, defs, place_id: String):
	if place_id == "" or is_group_home(place_id) or not world.place_ids.has(place_id):
		return null
	var h = Lazy.l("res://sim/systems/formations.gd").head_of(world, defs, place_id, false)
	if h != null:
		return h
	# none chosen yet (a head is chosen when one is first needed): who would be, nothing written
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var pe = Trouble.place_entity(world, place_id)
	if pe == null:
		return null
	var had: bool = pe.ai.has("head")
	var was = pe.ai.get("head")
	h = Trouble.decider(world, defs, place_id)
	if had:
		pe.ai["head"] = was
	else:
		pe.ai.erase("head")
	return h


## "Petronel heads Lindenthorpe." ("You head ..." for the player), "" when nobody does.
static func head_words(world, defs, place_id: String) -> String:
	var h = head_of(world, defs, place_id)
	if h == null:
		return ""
	var nm := label(world, place_id)
	if nm.begins_with("The "):
		nm = "the " + nm.substr(4)
	return ("You head %s." % nm) if int(h.id) == int(world.pc) else ("%s heads %s." % [h.name, nm])


## The living person a map entry stands for: of that name and still at the map's home for
## them, else (0.38 playtest: Orrin moved to the homestead and so never got the smithing and
## building plans the map gives him) the earliest-made living person of that name.
static func map_person(world, name: String, map_home: String):
	var first = null
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind != "person" or not e.alive or e.name != name:
			continue
		if home_id(world, e) == map_home:
			return e
		if first == null:
			first = e
	return first


## The camp of the living, camping group someone is bound to, as a home id, or "".
static func group_home(world, e_id: int) -> String:
	for b in world.bonds:
		if b.a != e_id:
			continue
		var o = world.entities.get(b.b)
		if o != null and o.kind == "group" and o.alive and o.pos != null:
			return GROUP_HOME + str(o.id)
	return ""


static func is_group_home(id: String) -> bool:
	return id.begins_with(GROUP_HOME)


## 0.45 (playtest: talking to bandits offered "ask to stay at group:270"): a home id in words:
## a map place's label, a band's camp by the band's name ("the Hollowoak band"), never the
## raw id. Everything that names a home goes through this.
static func label(world, id: String) -> String:
	if id == "":
		return ""
	if is_group_home(id):
		var g = world.entities.get(int(id.substr(GROUP_HOME.length())))
		return String(g.name) if g != null and String(g.name) != "" else "a band long gone"
	for p in world.map.places:
		if String(p.id) == id:
			return String(p.get("label", id))
	var pe = world.entities.get(int(world.place_ids.get(id, -1)))   # 0.53: a founding given up is off the map, its name kept
	if pe != null and String(pe.name) != "":
		return String(pe.name).substr(0, 1).to_upper() + String(pe.name).substr(1)
	return id.replace("_", " ")


## The label as it reads mid-sentence: "Ask to stay at the hermitage" (a label that begins
## "The " is a name only with its article; a sentence or a heading starts with `label`).
static func mid(world, id: String) -> String:
	var l := label(world, id)
	return ("the " + l.substr(4)) if l.begins_with("The ") else l


## A group's camp: CAMP_SIZE square with its `pos` at the middle; empty for one with none.
static func camp_rect(g) -> Rect2i:
	if g == null or g.pos == null:
		return Rect2i()
	return Rect2i(g.pos.x - CAMP_SIZE / 2, g.pos.y - CAMP_SIZE / 2, CAMP_SIZE, CAMP_SIZE)


## 0.85 (the designer: "wildling bands need an influence border like villages, they just don't get a
## land border, and it never grows"): a band's ground, its camp and the outskirts its home claims
## (`on_outskirts`, as for any home): what the map's dotted line round a band shows.
static func band_ground(g) -> Rect2i:
	var r := camp_rect(g)
	return r.grow(OUTSKIRTS) if r.size != Vector2i.ZERO else r


## A place's area: its map area grown over what its household has built about it (0.72,
## `grow_areas`). Everything that asks where a home is reads this (or `place.area`, the same).
static func area(world, map_place_id: String) -> Rect2i:
	if is_group_home(map_place_id):
		return camp_rect(world.entities.get(int(map_place_id.substr(GROUP_HOME.length()))))
	for p in world.map.places:
		if p.id == map_place_id:
			return p.area
	return Rect2i()


# --- 0.72: the home grows -------------------------------------------------------------------------
# Playtest: "'The homestead' as an area defined on the map would be nice, that expands as new stuff
# is built." A place's `area` is its map area (`base`: the map's, or for a village its people
# founded, the founding's) grown over everything of it built about it: a building whose corner is
# within GROW_GAP of the area so far (the reach OUTSKIRTS already gave the home's plans, fields and
# stores), out to GROW_LOOK from the map area, in no other place, takes the area over it and
# GROW_MARGIN round it; what that takes in reaches further in turn (graves.gd's village footprint,
# 0.48, from buildings alone). Not graves, ruins, dropped piles, a band's lean-to, a young tree,
# a tent or a raft (`grows`). A growth that would run into another place is not taken; places are
# grown in the map's order, each kept clear of those before it. Every village grows by the one
# rule (a household is a household), the player's included.
#
# Derived, never saved: a pure function of the structures and the places' map areas, worked out
# again whenever either changes (World.index_structures; a village founded or given up; a load), so
# an old world gets its grown areas the moment it loads, and a loaded world runs on as the saved one
# would have. Statically kept tables keyed by place id (the land's zones, a place's supply, the
# bands' camp sites) read the map area (`base_area`), so they stay the same whenever they're made.
const GROW_GAP := 8
const GROW_LOOK := 30
const GROW_MARGIN := 1

static var _grows_defs = null
static var _grows := {}   # structure type -> [w, h] (its footprint) when it grows a home, else []


## The map area of a place (the map's own, or the founding's), before what was built about it.
static func base_area(world, map_place_id: String) -> Rect2i:
	if is_group_home(map_place_id):
		return area(world, map_place_id)
	for p in world.map.places:
		if p.id == map_place_id:
			return p.get("base", p.area)
	return Rect2i()


## The map place whose map area holds `at`, or {} (Map.place_at, by the map areas).
static func base_place_at(world, at: Vector2i) -> Dictionary:
	for p in world.map.places:
		if (p.get("base", p.area) as Rect2i).has_point(at):
			return p
	return NONE


## 1.1 (camp_no_border; the designer: "Tents, campfires, and other such buildings don't expand a
## village's borders or give reputation for building them"): a structure marked `makeshift` in its
## definition (a tent, a campfire, a lean-to, a founders' camp, a standing torch or lantern, a nest,
## a chest, a snare) is a camp thing, not a building: it grows no village's ground (`grows`, so not
## Culture's kinds of building or its influence either), counts in no footprint (Graves, the
## screen's home reach), and makes nobody a name or a debt of thanks for raising it (Repute's
## `built` sources, Kindness.built_for, Nature's `built`, Legacy's buildings raised).
## Ties and cost: one flag in the data, read where the old hard-coded lean-to and tent tests were
## (Places.grows' table is cached per defs); validated by the schema. Nothing a tick.
static func makeshift(defs, type: String) -> bool:
	return bool(defs.get_def("structures", type).get("makeshift", false))


## Whether a kind of structure makes a home grow: its footprint, or [] for none.
static func grows(defs, type: String) -> Array:
	if _grows_defs != defs:
		_grows_defs = defs
		_grows = {}
	var got = _grows.get(type)
	if got != null:
		return got
	var d: Dictionary = defs.get_def("structures", type)
	var out := []
	if not (d.is_empty() or bool(d.get("grave", false)) or bool(d.get("ground_mark", false)) or d.has("finds") or bool(d.get("fallen", false)) or bool(d.get("loose", false))   # (0.77: a fallen or burned building's ruin, as the rule always said)
			or bool(d.get("makeshift", false)) or d.has("grows") or d.has("raft")):   # (1.1: a camp thing, see `makeshift`; the lean-to and the tent were named here before)
		var fp: Array = d.get("footprint", [1, 1])
		out = [int(fp[0]), int(fp[1])]
	_grows[type] = out
	return out


## Every place's area worked out again from the structures (see above), if they or the places have
## changed since it was last done.
static func grow_areas(world, defs) -> void:
	if defs == null or world.map == null or world.map.places.is_empty() or String(world.map.id).begins_with("arena"):
		return   # (an Arena's ground is cut from home's area as it stood: it doesn't grow again)
	var places: Array = world.map.places
	if _grows_defs != defs:
		grows(defs, "")
	# (what it is worked out from, as one number: the counted structures' corners and sizes and the
	# places' map areas; a phone's index_structures pays only this when nothing that counts moved)
	var key := places.size()
	for s in world.structures:
		var fp = _grows.get(s.type)
		if fp == null:
			fp = grows(defs, String(s.type))
		if fp.is_empty():
			continue
		var at: Array = s.pos
		key = (key * 1000003) ^ (int(at[0]) * 65536 + int(at[1]) * 16 + int(fp[0]) * 4 + int(fp[1]))
	for p in places:
		if not p.has("base"):
			p["base"] = p.area
		var b: Rect2i = p.base
		key = (key * 1000003) ^ (b.position.x * 65536 + b.position.y) ^ ((b.size.x * 4096 + b.size.y) << 32)
	if key == world._grown_key:
		return
	world._grown_key = key
	var parts: Array[Rect2i] = []
	for s in world.structures:
		var fp: Array = _grows[s.type]
		if not fp.is_empty():
			parts.append(Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])))
	var bounds := Rect2i(0, 0, int(world.map.width), int(world.map.height))
	var done: Array[Rect2i] = []
	for i in places.size():
		var base: Rect2i = places[i].base
		var others: Array[Rect2i] = []
		for j in places.size():
			if j != i:
				others.append(done[j] if j < i else (places[j].base as Rect2i))
		var look := base.grow(GROW_LOOK)
		var mine: Array[Rect2i] = []
		for r in parts:
			if look.has_point(r.position) and not base.encloses(r) and not others.any(func(o: Rect2i): return o.has_point(r.position)):
				mine.append(r)
		var a := base
		var grew := true
		while grew:
			grew = false
			var rest: Array[Rect2i] = []
			for r in mine:
				if not a.grow(GROW_GAP).intersects(r):
					rest.append(r)
					continue
				var m := a.merge(r.grow(GROW_MARGIN)).intersection(bounds)
				if others.all(func(o: Rect2i): return not o.intersects(m)):
					a = m
					grew = true
				# (else it would run into another place: left out)
			mine = rest
		places[i].area = a
		done.append(a)
	world._stores_at = {}   # (kept by rect: a new area is a new key, but nothing stale is kept either)
	world._area_at = {}


## 0.45 (playtest: "Villagers don't seem to bring resources to building plans"; his granary
## stood seven tiles west of the homestead's area, and five of his fields two tiles west):
## a plan or a field just outside a home's area, within OUTSKIRTS tiles of it and in no other
## place, is the household's as much as one inside it. Only plans and fields read this; the
## settlement area everything else uses (safety, errands after dark, raids) is unchanged.
const OUTSKIRTS := 8

static func on_outskirts(world, area: Rect2i, at: Vector2i) -> bool:
	if area.size == Vector2i.ZERO:
		return false
	if area.has_point(at):
		return true
	if not area.grow(OUTSKIRTS).has_point(at):
		return false
	# in no other place: 0.72, a tile in a place whose area meets this one is this place's (its area
	# grows: a rect read before it grew is still the same place's)
	var pl: Dictionary = world.map.place_at(at)
	return pl.is_empty() or (pl.area as Rect2i).intersects(area)


## 0.45: where a tile lies from the middle of an area: "north-west", ..., "middle" (the
## chore board's words, moved here for the offers: view/chores.gd `_where`).
static func bearing(area: Rect2i, at: Vector2i) -> String:
	var d := at - (area.position + area.size / 2)
	var ns := "north" if d.y < -absi(d.x) / 2 else "south" if d.y > absi(d.x) / 2 else ""
	var ew := "west" if d.x < -absi(d.y) / 2 else "east" if d.x > absi(d.y) / 2 else ""
	return "middle" if ns == "" and ew == "" else ns + ("-" if ns != "" and ew != "" else "") + ew


## 0.45: " north-west of home", " in the middle of home", or "" with no home.
static func bearing_words(area: Rect2i, at: Vector2i) -> String:
	if area.size == Vector2i.ZERO:
		return ""
	var b := bearing(area, at)
	return " in the middle of home" if b == "middle" else " %s of home" % b


## 0.49 (speed, from the phone's slow frames: a villager's think scanned everyone alive, asking
## each their home, five or six times over): who lives where and who sleeps where, worked out
## once and kept while nothing it reads changes: the living (World.living_people is a new list
## whenever anyone is born, dies or arrives), their homes (World._home_cache is a new table
## whenever a bond changes) and their beds (Entity.keep_rev). {"by_home": {home id -> the living
## of it, in id order ("" for the homeless)}, "beds": the beds of those with a home, in id order,
## "bedless": how many with a home have none, "taken": {bed -> true} for every living person's}.
## Read only.
const NO_PEOPLE := []

static func roster(world) -> Dictionary:
	var people: Array = world.living_people()
	var r: Dictionary = world._roster
	if not r.is_empty() and is_same(r.people, people) and is_same(r.homes, world._home_cache) and int(r.rev) == Entity.keep_rev:
		return r
	var by_home := {}
	var beds := []
	var bedless := 0
	var taken := {}
	for o in people:
		if o.kind != "person" or not o.alive:
			continue
		var h := home_id(world, o)
		var l = by_home.get(h)
		if l == null:
			l = []
			by_home[h] = l
		l.append(o)
		if o.bed != null:
			taken[o.bed] = true
		if h != "":
			if o.bed != null:
				beds.append(o.bed)
			else:
				bedless += 1
	for c in Lazy.l("res://sim/systems/children.gd").all(world):   # 0.84: a child at home holds a bed too (a bed's change bumps keep_rev)
		if c.bed != null:
			taken[c.bed] = true
	if String(world.cell) != "":
		for o in Lazy.l("res://sim/systems/atlas.gd").stubs(world):   # 1.2 (chest_kept_away): someone away on another land keeps their bed for coming back
			if o.bed != null:
				taken[o.bed] = true
	r = {"people": people, "homes": world._home_cache, "rev": Entity.keep_rev, "by_home": by_home, "beds": beds, "bedless": bedless, "taken": taken}
	world._roster = r
	return r


## 0.49 (speed): the living people whose home is `home_id`, in id order: the same as filtering
## World.living_people() by `home_id(world, o) == home_id` (roster). Read only.
static func members(world, home_id: String) -> Array:
	return roster(world).by_home.get(home_id, NO_PEOPLE)


static func home_area(world, e) -> Rect2i:
	var id := home_id(world, e)
	return Rect2i() if id == "" else area(world, id)


## A structure that keeps things for a household: storage, and neither a dropped pile nor
## (0.38 playtest) a nest, which holds eggs to hatch and nothing else.
static func is_store(defs, s: Dictionary) -> bool:
	if not s.has("storage"):
		return false
	var d: Dictionary = defs.get_def("structures", s.type)
	return not bool(d.get("loose", false)) and not bool(d.get("nest", false)) and not d.has("raft") and not bool(d.get("chest", false))   # (0.77: nor a boat's hold: it sails off; 0.99: nor a personal chest, systems/chest.gd)


## 0.40 (systems/buildings.gd): the tags a store is kept for ([] = anything).
static func only_tags(defs, s: Dictionary) -> Array:
	return defs.get_def("structures", s.type).get("storage", NONE).get("only_tags", [])


# --- 0.58: everything in its place --------------------------------------------------------
# (playtest: "Give each crafting building a small amount of storage for its own materials...
# Then make villagers store things in this order: (1) the matching craft building, if it has
# room; (2) the root cellar or storehouse, if one exists; (3) huts, as overflow and as primary
# storage for food that doesn't go in the granary. The real problem I want to solve is that I
# currently have to check three or four buildings to find something specific.")
#
# A store's `storage.keeps` (data) names what it keeps first: item tags, or the words of
# Vocab.STORE_KEEPS worked out from the data (`keeps`): "work_<station>" what work at that
# station takes in (the forge: ore, charcoal, iron, poles), "weapon" (a weapon block, not a
# work tool or a light), "armour" (0.68.1: anything with an armour value, whatever its warmth: a jerkin too), "shield"
# (`block`), "farm_tools" (what the fields' work wants in hand). Such a store, and one kept
# for some things only (`only_tags`: a granary, a cellar), takes only those: `general` is the
# rest (huts, stone houses, storehouses). `store_for` is the one order for putting anything
# away, for everyone in every tier and the day step; `count_at` / `take_at` / `store_with`
# read every store at home, so nothing put in its place is hidden from the work that wants it.

static var _keeps_defs = null
static var _keeps := {}     # structure type -> {item: true} it keeps first ({} = none)
static var _larder := {}    # item -> true: eaten or drunk (nutrition or hydration)
static var _armour := {}    # 0.68.1: item -> true: has an armour value
static var _armoury := {}   # 0.68.1: structure type -> true: keeps "armour"
## 0.69.1 (playtest: "can't store a knife in the armoury though it's a weapon"): what a store also
## takes though it doesn't keep it first: a store keeping "weapon" takes the weapons that are work
## tools too (a knife, an axe). Put away still sends them where tools go (the order is unchanged);
## stored there by hand, they stay, and the household's tools are fetched from every store at home.
static var _also := {}      # structure type -> {item: true}

static func _keeps_ix(defs) -> void:
	if is_same(_keeps_defs, defs):
		return
	_keeps_defs = defs
	_keeps = {}
	_general_t = {}
	_larder = {}
	_armour = {}
	_armoury = {}
	_also = {}
	var Tools = Lazy.l("res://sim/systems/tools.gd")
	var by_word := {}   # a STORE_KEEPS word -> {item: true}
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var st := String(d.get("requires", NONE).get("station", ""))
		if st != "":
			var w := "work_" + st
			if not by_word.has(w):
				by_word[w] = {}
			for i in d.get("inputs", []):
				by_word[w][String(i.item)] = true
		if String(d.get("skill", "")) == "farming":
			if not by_word.has("farm_tools"):
				by_word["farm_tools"] = {}
			for t in Tools.helping(defs, d):
				by_word["farm_tools"][String(t)] = true
	by_word["weapon"] = {}
	by_word["armour"] = {}
	by_word["shield"] = {}
	var tool_arms := {}   # 0.69.1: weapons that are work tools (a knife): an armoury takes them
	for id in defs.listed("items"):
		var d: Dictionary = defs.get_def("items", id)
		var props: Dictionary = d.get("properties", NONE)
		if float(props.get("nutrition", 0.0)) > 0.0 or float(props.get("hydration", 0.0)) > 0.0 or float(props.get("fuel", 0.0)) > 0.0:
			_larder[String(id)] = true   # (and what burns: the hearth's wood is kept by the hearth)
		if (d.has("weapon") or "weapon" in d.get("tags", [])) and not Tools.takes_slot(defs, String(id)) and not d.has("light"):
			by_word["weapon"][String(id)] = true
		elif d.has("weapon") and not d.has("light"):
			tool_arms[String(id)] = true
		# 0.68.1 (the designer: jerkins were kept in the huts as clothes): any armour value at all,
		# whatever its warmth, and the armoury comes before any other store for it.
		if float(d.get("armour", 0.0)) > 0.0:
			by_word["armour"][String(id)] = true
			_armour[String(id)] = true
		if float(d.get("block", 0.0)) > 0.0:
			by_word["shield"][String(id)] = true
	for t in defs.listed("structures"):
		var words: Array = defs.get_def("structures", t).get("storage", NONE).get("keeps", [])
		var got := {}
		if "armour" in words:
			_armoury[String(t)] = true
		if "weapon" in words:
			_also[String(t)] = tool_arms
		if burns_firewood(defs, String(t)) and (not words.is_empty() or not defs.get_def("structures", t).get("storage", NONE).get("only_tags", []).is_empty()):
			var also: Dictionary = _also.get(String(t), NONE).duplicate()   # 1.3 (fuel_store): a store kept for some things whose building burns firewood takes it too, by hand
			also[FIRE_STORE_FUEL] = true
			_also[String(t)] = also
		for w in words:
			if by_word.has(String(w)):
				for i in by_word[String(w)]:
					got[i] = true
			else:   # an item tag
				for id in defs.listed("items"):
					if String(w) in defs.get_def("items", id).get("tags", []):
						got[String(id)] = true
		_keeps[String(t)] = got


## 1.3 (fuel_store; the designer: "Allow firewood to be stored in buildings that consume firewood, like
## the forge and the smelter, and allow adding firewood to the building fire from that store"): a store
## kept for some things only (`keeps` or `only_tags`: the forge's iron and ore, the smelter's, the
## infirmary's remedies) on a building whose own fire burns firewood also takes FIRE_STORE_FUEL, as an
## armoury takes a knife (`_also`): stored there by hand it stays, put away never sends it there (the
## hearths keep theirs), and the fire is fed from it as a hut's hearth is from its woodpile
## (Fire.store_for: the fire's own building first; Fire.own_feed for a smith). A store that takes
## anything (a hut's) takes it already.
## Ties and cost: needs (warmth, the work a fire serves), the household's stores; worked out once with
## the definitions (`_keeps_ix`), nothing a minute.
const FIRE_STORE_FUEL := "firewood"


## Whether a kind of building's fire burns firewood (it burns, not on magic, and takes any fuel or
## that one).
static func burns_firewood(defs, type: String) -> bool:
	var b: Dictionary = defs.get_def("structures", type).get("burns", NONE)
	return not b.is_empty() and not bool(b.get("magic", false)) and String(b.get("fuel", FIRE_STORE_FUEL)) == FIRE_STORE_FUEL


## Whether `s` is a store kept for some things that takes firewood for its own fire.
static func keeps_fuel_for_fire(defs, s: Dictionary) -> bool:
	_keeps_ix(defs)
	return _also.get(String(s.type), NONE).has(FIRE_STORE_FUEL)


## 0.58: the items a kind of store keeps first, {item: true} ({} for one that keeps no craft's).
static func keeps(defs, type: String) -> Dictionary:
	_keeps_ix(defs)
	return _keeps.get(type, NONE)


## 0.68.1: whether `s` is an armoury (a store that keeps "armour"), and the armouries at home.
static func is_armoury(defs, s: Dictionary) -> bool:
	_keeps_ix(defs)
	return _armoury.has(String(s.type))


static func armouries(world, defs, home: Rect2i) -> Array:
	if home.size == Vector2i.ZERO:
		return []
	return _store_list(world, defs, home).filter(func(s): return is_armoury(defs, s))


## 0.58: whether `s` is a craft's store that keeps `item` first (the forge: iron ore).
static func keeps_item(defs, s: Dictionary, item: String) -> bool:
	_keeps_ix(defs)
	return _keeps.get(String(s.type), NONE).has(item)


## 0.58: food, drink or fuel (eaten, drunk or burned): kept in the huts, by the hearth, where
## it is used every day (firewood moved to the storehouse had villagers walking to and fro all
## evening for each feeding of a hearth: found on the player's world). A craft's store comes first
## still (the forge keeps its charcoal).
static func larder(defs, item: String) -> bool:
	_keeps_ix(defs)
	return _larder.has(item)


## 0.58: a store that takes anything (a hut's, a storehouse's): neither a craft's (`keeps`)
## nor one kept for some things only (`only_tags`). What `store` may name.
static func general(defs, s: Dictionary) -> bool:
	_keeps_ix(defs)   # (0.85 speed: kept by type, as keeps is; the memo goes with the definitions)
	var t := String(s.type)
	var g = _general_t.get(t)
	if g == null:
		g = only_tags(defs, s).is_empty() and keeps(defs, t).is_empty()
		_general_t[t] = g
	return g

static var _general_t := {}


## 0.58: a store with beds by it (a hut, a stone house): `capacity`.
static func dwelling(defs, s: Dictionary) -> bool:
	return int(defs.get_def("structures", s.type).get("capacity", 0)) > 0


## 0.40: whether a store takes an item at all (a granary: field crops and seed only).
## 0.58: a craft's store takes what it keeps (and a granary its tools too); a general one, anything.
static func accepts(defs, s: Dictionary, item: String) -> bool:
	if keeps_item(defs, s, item) or _also.get(String(s.type), NONE).has(item):   # (0.69.1: a knife in the armoury)
		return true
	var only: Array = only_tags(defs, s)
	if only.is_empty():
		return keeps(defs, String(s.type)).is_empty()
	for t in defs.get_def("items", item).get("tags", []):
		if t in only:
			return true
	return false


## 0.40: whether a store takes an item now: it accepts it, and has it already or a slot free.
## Every path that puts things into a store asks this (or `store`/`store_for`, which do).
static func room_for(defs, s: Dictionary, item: String) -> bool:
	if not accepts(defs, s, item):
		return false
	return Inventory.count(s.storage, item) > 0 or s.storage.size() < int(defs.get_def("structures", s.type).storage.slots)


## 0.40: the order a household fills its specialised stores in for an item (least first):
## food that won't keep goes where it keeps best; what keeps anyway, to the biggest.
const KEEPS_ANYWAY_HOURS := 1000.0

static func keeping_key(defs, s: Dictionary, item: String) -> Array:
	var st: Dictionary = defs.get_def("structures", s.type).storage
	var fresh: float = float(defs.get_def("items", item).get("spoilage", NONE).get("fresh_for_hours", 1e9))
	if fresh < KEEPS_ANYWAY_HOURS:
		return [float(st.get("spoilage_mult", 1.0)), -int(st.slots), int(s.id)]
	return [-int(st.slots), float(st.get("spoilage_mult", 1.0)), int(s.id)]


## The store at home: the one by their bed if there is one, else the first in the area. Never
## a store kept for some things only (0.40: a granary, a cellar; 0.58: a craft's): what goes
## into "the home store" may be anything.
static var _first_memo := {}

static func store(world, defs, e, home: Rect2i):
	var best = null
	var list: Array = _store_list(world, defs, home)
	if e == null or e.bed == null:   # 0.85 (speed): with no bed to be by, the first general store: kept with the list
		var m = _first_memo.get(home)
		if m != null and is_same(m[0], list):
			return m[1]
		for s in list:
			if general(defs, s):
				best = s
				break
		if _first_memo.size() > 256:
			_first_memo = {}
		_first_memo[home] = [list, best]
		return best
	for s in list:   # 0.49: the home's stores, kept (in_area's stores, in its order: not every field on the way)
		if general(defs, s):
			if best == null:
				best = s
			if e != null and e.bed != null and touches(defs, s, e.bed):
				return s
	return best


## 0.37: once a day, everyone living at a home with no bed of their own takes a free one
## there. (Counting the bedless as in a free bed kept the yard fire from being "in use";
## they must then sleep in it, or they sleep out by a fire nobody feeds.)
static func settle_beds(world, defs, members: Array, home: Rect2i) -> void:
	for e in members:
		if e.bed == null and e.alive and not e.ai.has("trader") and not e.ai.has("undead"):
			var spare := free_bed(world, defs, home, e)   # 0.74: as theirs (a partner's dwelling first, a partner's bed left)
			if spare.x < 0:
				return
			e.bed = spare
	_together(world, defs, members, home)


## 0.74 (playtest: the player and their partner slept in two houses at home): a couple sleeping
## in two dwellings at the same home is brought under one roof, once a day with settle_beds, after
## the bedless have theirs. In order: one moves into the other's dwelling where a bed is free
## (the player first, if one of them, else the first by id); else one swaps beds with someone
## sleeping in the other's dwelling who shares it with no partner (single, or partnered with
## someone sleeping elsewhere), never the player, the first by id (the player again the one
## moving in, so the one swapped out takes the player's old bed, never the other way); else
## both move into another dwelling at home with two beds free. Nothing free and nobody to swap
## with: they stay apart.
static func _together(world, defs, members: Array, home: Rect2i) -> void:
	var Fellowship = null
	var done := {}
	if Lazy.l("res://sim/systems/fellowship.gd").defs_has_partner(world):
		_gather(world, defs, Lazy.l("res://sim/systems/fellowship.gd"), members, home)   # 1.1: someone with more than one partner first
	for e in members:
		if e.bed == null or not e.alive or e.ai.has("trader") or e.ai.has("undead") or not home.has_point(e.bed) or done.has(e.id):
			continue
		if Fellowship == null:
			if not Lazy.l("res://sim/systems/fellowship.gd").defs_has_partner(world):
				return
			Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
		var q = Fellowship.partner_of(world, e)
		if q == null or q.bed == null or not home.has_point(q.bed) or q.ai.has("trader") or q.ai.has("undead"):
			continue
		done[q.id] = true
		if Fellowship.partners_of(world, e).size() > 1 or Fellowship.partners_of(world, q).size() > 1:
			continue   # 1.0.1 (playtest: "maybe multiple partners rearranging is a bit too complex?"): the pair rule never moves for more than one partner (the first partner alone was weighed: beds went back and forth); 1.1: `_gather` does it
		var de = world.dwelling_at(e.bed)
		var dq = world.dwelling_at(q.bed)
		if dq == null or is_same(dq, de):
			continue
		var pair := [q, e] if q.id == world.pc else [e, q]   # [the one to move first, the other]
		var place := home_id(world, e)
		var moved := false
		for m in [0, 1]:   # a bed free beside them
			var mover = pair[m]
			var to = world.dwelling_at(pair[1 - m].bed)
			if to == null:
				continue
			var r := _room(roster(world).taken, _dw(defs, to))
			if int(r[0]) > 0:
				mover.bed = r[1]
				world.record("moved_beds", [mover.id, pair[1 - m].id], {"type": String(to.type), "place": place})
				moved = true
				break
		if moved or de == null:
			continue
		for m in [0, 1]:   # someone there with no partner beside them swaps
			var mover = pair[m]
			var mate = pair[1 - m]
			var to = world.dwelling_at(mate.bed)
			var other = _swapper(world, Fellowship, members, to, mate)
			if other == null:
				continue
			var was: Vector2i = mover.bed
			var from = world.dwelling_at(was)
			mover.bed = other.bed
			other.bed = was
			world.record("moved_beds", [mover.id, mate.id], {"type": String(to.type), "place": place})
			world.record("made_room", [other.id, mover.id], {"type": String(from.type), "place": place})
			moved = true
			break
		if moved:
			continue
		for dw in _dwellings(world, defs, home):   # another dwelling with two beds free
			if is_same(dw[0], de) or is_same(dw[0], dq):
				continue
			var taken: Dictionary = roster(world).taken
			if int(_room(taken, dw)[0]) < 2:
				continue
			pair[0].bed = _room(taken, dw)[1]
			pair[1].bed = _room(roster(world).taken, dw)[1]
			world.record("moved_beds", [pair[0].id, pair[1].id], {"type": String(dw[0].type), "place": place, "both": 1})
			break


## 1.1 (multi_partner_gather; the designer, 2026-12-23: "yes, partners move into the multi-partner
## hut"): someone with more than one partner is the hub. Each partner of theirs sleeping at this home
## under another roof moves into the hub's dwelling (`World.dwelling_at`) while it has a bed free,
## in bond order; a partner with a hut of their own, shared with others, moves all the same. Nobody
## who already sleeps under one roof with any partner of theirs is moved (`_with_partner`), so a
## gathered household is never pulled apart again: every move adds someone sleeping beside a
## partner and takes nobody away from one, so the nightly turn settles and stays settled (it
## thrashed in 1.0.1 because one partner at a time was weighed). Children.roof_mult then rewards
## the partners under one roof, as it was meant to. Events `moved_beds` [partner, hub].
## Ties and cost: bonds (partners), the household's beds and dwellings (Places' roster and _room),
## the moved_beds event and its toast; once a day per home with settle_beds, a partner lookup per
## member (the bond index), nothing a tick.
static func _gather(world, defs, Fellowship, members: Array, home: Rect2i) -> void:
	var place := ""
	for h in members:
		if h.bed == null or not h.alive or h.ai.has("trader") or h.ai.has("undead") or not home.has_point(h.bed):
			continue
		var mates: Array = Fellowship.partners_of(world, h)
		if mates.size() < 2:
			continue
		var roof = world.dwelling_at(h.bed)
		if roof == null:
			continue
		for q in mates:
			if q.bed == null or not home.has_point(q.bed) or q.ai.has("trader") or q.ai.has("undead"):
				continue
			if is_same(world.dwelling_at(q.bed), roof) or _with_partner(world, Fellowship, q):
				continue
			var r := _room(roster(world).taken, _dw(defs, roof))
			if int(r[0]) <= 0:
				break
			if place == "":
				place = home_id(world, h)
			q.bed = r[1]
			world.record("moved_beds", [q.id, h.id], {"type": String(roof.type), "place": place})


## 1.1: whether `e` sleeps under one roof with any partner of theirs.
static func _with_partner(world, Fellowship, e) -> bool:
	if e.bed == null:
		return false
	var roof = world.dwelling_at(e.bed)
	if roof == null:
		return false
	for p in Fellowship.partners_of(world, e):
		if p.bed != null and is_same(world.dwelling_at(p.bed), roof):
			return true
	return false


## 0.74: a dwelling as _dwellings lists it ([structure, capacity, footprint]).
static func _dw(defs, s: Dictionary) -> Array:
	var d: Dictionary = defs.get_def("structures", s.type)
	return [s, int(d.get("capacity", 0)), d.footprint]


## 0.74: the first of `members` (by id) sleeping in `dw` who could swap beds to make room beside
## `mate`: not `mate`, not the player, not a trader or the risen, and not partnered with someone
## who sleeps in `dw` too. Or null.
static func _swapper(world, Fellowship, members: Array, dw, mate):
	if dw == null:
		return null
	for o in members:
		if o == mate or o.id == world.pc or o.bed == null or not o.alive or o.ai.has("trader") or o.ai.has("undead"):
			continue
		if not is_same(world.dwelling_at(o.bed), dw):
			continue
		if _with_partner(world, Fellowship, o):   # 1.1: any partner of theirs under that roof, not the first alone (a gathered household stays)
			continue
		return o
	return null


## 0.37: every store at home (a hut's, a stone house's; not a dropped pile).
## 0.45 (speed): the list is remembered per home until the structures are next indexed
## (World.index_structures, which every addition and removal calls), and a copy handed out:
## the scan was ~0.2 ms and the day step asked several times per person per day.
static func stores(world, defs, home: Rect2i) -> Array:
	return _store_list(world, defs, home).duplicate()


## stores' kept list itself (0.49: read only).
static func _store_list(world, defs, home: Rect2i) -> Array:
	var cached = world._stores_at.get(home) if world._stores_n == world.structures.size() else null
	if cached != null:
		return cached
	var out := []
	for s in in_area(world, home):
		if is_store(defs, s):
			out.append(s)
	world._stores_at[home] = out
	return out


## 0.45 (speed): the structures whose top-left tile is in `area` or on its outskirts (0.45),
## in the world's order:
## what every "in this home" scan filters, kept until the structures are next indexed. Read
## only: callers iterate it and never change it.
static func in_area(world, area: Rect2i) -> Array:
	if world._stores_n != world.structures.size():
		world._stores_at = {}
		world._area_at = {}
		world._stores_n = world.structures.size()
	var c = world._area_at.get(area)
	if c == null:
		c = []
		# 0.45: and its outskirts (`on_outskirts`), as plans and fields there count as the home's:
		# what's built there (the player's granary, 7 tiles past the homestead) is the home's too.
		for s in world.structures:
			if on_outskirts(world, area, Vector2i(s.pos[0], s.pos[1])):
				c.append(s)
		world._area_at[area] = c
	return c


## 0.46 (speed): the first structure in `area` (in_area's, in its order) with a station tag, or
## null. Remembered with in_area's very list (a new list is made whenever the structures
## change), so asking again is a lookup: the day step asks for the forge and the rack per
## person per day.
static var _station_memo := {}

static func station_in(world, defs, area: Rect2i, tag: String):
	var here: Array = in_area(world, area)
	var key := [area, tag]
	var memo = _station_memo.get(key)
	if memo != null and is_same(memo[0], here) and memo[2] == world.get_instance_id():
		return memo[1]
	var found = null
	for s in here:
		if tag in defs.get_def("structures", s.type).get("station_tags", NO_TAGS):
			found = s
			break
	_station_memo[key] = [here, found, world.get_instance_id()]
	return found


## 0.37 (the player's world: the hut's store was full, the new hut's empty beside it, and Orrin
## tried to put his milk away all day): the home store `e` would put `item` in: the usual
## one if it has the item or a slot free, else another at home that has, else null.
## 0.40: a store kept for it comes first (a granary for barley, a cellar for milk: the one
## that keeps it best, `keeping_key`), and no store that won't take it is ever offered.
## 0.58 (the player's order): (1) the craft's store that keeps it (ore to the forge), one holding
## it already first; (2) for food and drink a granary or cellar (as 0.40), for anything else
## a granary that takes it (seed) and then a storehouse, the biggest first; (3) the huts, the
## one by `e`'s bed first; and food the huts can't hold, a storehouse last. A pure function of
## the item and the home's stores (and `e`'s bed): every caller shares it.
static func store_for(world, defs, e, home: Rect2i, item: String):
	var order := put_order(world, defs, e, home, item)
	for s in order:
		if room_for(defs, s, item):
			return s
	return null


## 1.6: where `item` goes when it has to go somewhere (paid, given, sent back from a plan): the store it
## belongs in with room; else `first` if it takes the thing, then any at home that does, past its slots; else
## a pile on the ground beside a store, for the household to put away. Never a store that doesn't take it (a
## village whose huts had burnt was paid its coin into the armoury, and a plan's thatch went into the forge).
## Null with no store at home, or no ground for a pile.
static func lay_in(world, defs, e, home: Rect2i, item: String, first = null):
	var s = store_for(world, defs, e, home, item)
	if s != null:
		return s
	if first != null and accepts(defs, first, item):
		return first
	var list: Array = stores(world, defs, home)
	for st in list:
		if accepts(defs, st, item):
			return st
	if list.is_empty():
		return null
	var by: Dictionary = first if first != null else list[0]
	var fp: Array = defs.get_def("structures", by.type).footprint
	var rect := Rect2i(int(by.pos[0]), int(by.pos[1]), int(fp[0]), int(fp[1]))
	return Lazy.l("res://sim/systems/building.gd")._pile_beside(world, defs, rect, rect.get_center())


## 0.63 (finding 25: the household kept its water in two huts and let the one by the granary
## run down to 3, so whoever stood by the food store had nothing to drink): water drawn for the
## store goes to the dwelling's store at home that holds the least of it (the order store_for
## goes in on a tie), so every hut keeps some by it; store_for's choice when no dwelling has room.
static func water_into(world, defs, e, home: Rect2i, item: String):
	var best = null
	var best_n := 1 << 30
	for s in put_order(world, defs, e, home, item):
		if not dwelling(defs, s) or not room_for(defs, s, item):
			continue
		var n := Inventory.count(s.storage, item)
		if n < best_n:
			best = s
			best_n = n
	return best if best != null else store_for(world, defs, e, home, item)


## 0.63: a dwelling's store at home (with room for it) holding less than `low` of the water item,
## while another dwelling's store holds it, or null.
static func water_short(world, defs, home: Rect2i, item: String, low: int):
	var short = null
	var any_more := false
	for s in _store_list(world, defs, home):
		if not dwelling(defs, s) or not accepts(defs, s, item):
			continue
		var n := Inventory.count(s.storage, item)
		if n >= low:
			any_more = true
		elif short == null and room_for(defs, s, item):
			short = s
	return short if any_more else null


## 0.58: the stores at home that would take `item`, in the order it goes in (store_for's,
## room or none). Kept per home, item and first store until the structures change, a copy
## never made: read only.
static var _cls := {}
static var _cls_defs = null
static var _order_memo := {}

static func put_order(world, defs, e, home: Rect2i, item: String) -> Array:
	var _po := Prof.t()
	var all: Array = _store_list(world, defs, home)
	var first = store(world, defs, e, home)
	_po = Prof.lap("po first", _po)
	var key := [home, item, int(first.id) if first != null else -1]
	var memo = _order_memo.get(key)
	if memo != null and is_same(memo[0], all) and memo[2] == world.get_instance_id():
		Prof.lap("po hit", _po)
		return memo[1]
	_po = Prof.lap("po miss", _po)
	var crafts := []
	var specials := []
	var houses := []
	var dwellings := []
	_keeps_ix(defs)
	if not is_same(_cls_defs, defs):
		_cls_defs = defs
		_cls = {}
	for s in all:
		# 0.85 (speed: a household's tidy asked this for ~30 items a day, 0.85 ms each in a crowded
		# century): which list a store goes in is its type's and the item's alone, so kept by both
		var ck := String(s.type) + "|" + item
		var c = _cls.get(ck)
		if c == null:
			if not accepts(defs, s, item) or (not keeps_item(defs, s, item) and _also.get(String(s.type), NONE).has(item)):
				c = -1   # (0.69.1: what a store only takes by hand, a knife in the armoury, is never put away there)
			elif keeps_item(defs, s, item):
				c = 0
			elif not general(defs, s):
				c = 1
			elif dwelling(defs, s):
				c = 2
			else:
				c = 3
			_cls[ck] = c
		match int(c):
			0:
				crafts.append(s)
			1:
				specials.append(s)
			2:
				if s != first:
					dwellings.append(s)
			3:
				houses.append(s)
	if _armour.has(item) and crafts.size() > 1:   # 0.68.1: armour to the armoury before any other
		var first_arm := crafts.filter(func(c): return _armoury.has(String(c.type)))
		crafts = first_arm + crafts.filter(func(c): return not _armoury.has(String(c.type)))
	if specials.size() > 1:   # (0.85 speed: each key made once, not once a comparison; every key ends with the id, so the order is the same)
		var ks := specials.map(func(x): return [keeping_key(defs, x, item), x])
		ks.sort_custom(func(a, b): return _before(a[0], b[0]))
		specials = ks.map(func(k): return k[1])
	if houses.size() > 1:
		var kh := houses.map(func(x): return [[-int(defs.get_def("structures", x.type).storage.slots), int(x.id)], x])
		kh.sort_custom(func(a, b): return _before(a[0], b[0]))
		houses = kh.map(func(k): return k[1])
	var huts := ([first] if first != null and dwelling(defs, first) else []) + dwellings
	var out: Array = crafts + specials
	if larder(defs, item):
		out += huts + houses
	else:
		out += houses + huts
	if first != null and not first in out and accepts(defs, first, item):
		out.append(first)   # (a general store that is neither a hut nor a storehouse: a camp)
	if _order_memo.size() > 4096:
		_order_memo = {}
		Prof.lap("po RESET", Prof.t())
	_order_memo[key] = [all, out, world.get_instance_id()]
	Prof.lap("po build", _po)
	return out


## 0.58: how many of `item` every store at home holds (`which` a grade, or any).
static func count_at(world, defs, home: Rect2i, item: String, which := -1) -> int:
	var n := 0
	for s in _store_list(world, defs, home):
		n += Inventory.count(s.storage, item) if which < 0 else Inventory.count_grade(s.storage, item, which)
	return n


## 0.58: the stores at home, `first` (the one at hand) first, then the rest in the home's
## order: the order things are taken out of them. A new list.
static func take_order(world, defs, home: Rect2i, first = null) -> Array:
	var out := [first] if first != null else []
	for s in _store_list(world, defs, home):
		if s != first:
			out.append(s)
	return out


## 0.58: takes up to `qty` of `item` from the stores at home (`first` first, then the rest:
## take_order), as Inventory.take does from one: {qty, spoil, parts}. A move: the ledger is
## the caller's (as Inventory.take).
static func take_at(world, defs, home: Rect2i, item: String, qty: int, first = null, which := Inventory.LOWEST) -> Dictionary:
	var got := {"qty": 0, "spoil": 0.0, "parts": []}
	if qty <= 0:
		return got
	for s in take_order(world, defs, home, first):
		if got.qty >= qty:
			break
		var t := Inventory.take(s.storage, item, qty - int(got.qty), which)
		if int(t.qty) > 0:
			got.spoil = (float(got.spoil) * int(got.qty) + float(t.spoil) * int(t.qty)) / float(int(got.qty) + int(t.qty))
			got.qty = int(got.qty) + int(t.qty)
			got.parts.append_array(t.parts)
	return got


## 0.58: moves up to `qty` of `item` from the stores at home into `to` (a pack): take_at, then
## Inventory.give. Returns how many.
static func fetch_at(world, defs, home: Rect2i, item: String, qty: int, to: Array, first = null, which := Inventory.LOWEST) -> int:
	var got := take_at(world, defs, home, item, qty, first, which)
	if int(got.qty) > 0:
		Inventory.give(to, item, got)
	return int(got.qty)


## 0.58: the store at home holding `item` (any, or a grade) nearest `from` (the bubble walks
## there): `first` if it holds some, else the nearest; null if none does.
static func store_with(world, defs, home: Rect2i, item: String, from = null, first = null, which := -1):
	var has := func(s) -> bool:
		return (Inventory.count(s.storage, item) if which < 0 else Inventory.count_grade(s.storage, item, which)) > 0
	if first != null and has.call(first):
		return first
	var best = null
	var bd := INF
	for s in _store_list(world, defs, home):
		if not has.call(s):
			continue
		var d: float = 0.0 if from == null else (Vector2(s.pos[0], s.pos[1]) - Vector2(from)).length()
		if best == null or d < bd:
			best = s
			bd = d
	return best


## 0.58: every store at home's stacks, `first`'s first (take_order's): one list, for reading
## (what's to hand, the best of something). The stacks are the stores' own: never change the
## list itself (take with take_at).
static func stock_from(world, defs, home: Rect2i, first = null) -> Array:
	var out := []
	for s in take_order(world, defs, home, first):
		out.append_array(s.storage)
	return out


## 0.58: `n` of `item` made or brought home, into the store it belongs in (store_for): true, or
## false with nowhere for it (the caller's to say what then). Not the ledger's business.
static func put_at(world, defs, e, home: Rect2i, item: String, n: int, spoil := 0.0, q := 0) -> bool:
	var s = store_for(world, defs, e, home, item)
	if s == null:
		return false
	Inventory.add(s.storage, item, n, spoil, q)
	return true


## 0.58: `qty` of `item` moved from a pack (`from`) into the store it belongs in, and then the
## next with room, as long as any has: how many went. A move, no ledger.
static func put_away_from(world, defs, e, home: Rect2i, from: Array, item: String, qty: int, which := Inventory.LOWEST) -> int:
	var s = store_for(world, defs, e, home, item)
	if s == null or qty <= 0:
		return 0
	return int(Inventory.move(from, s.storage, item, qty, which).qty)


## 0.58: where `s` stands in the order for `item` (store_for's): 0 a craft's store that keeps
## it, 1 a granary or cellar kept for it (or a storehouse, for what isn't food), 2 the huts,
## 3 a storehouse holding food the huts had no room for. A tidy moves a thing only to a better
## place (a lower number), never from one hut to the next.
static func place_rank(defs, s: Dictionary, item: String) -> int:
	if keeps_item(defs, s, item):
		return 0
	if not general(defs, s):
		return 1
	if dwelling(defs, s):
		return 2
	return 3 if larder(defs, item) else 1


## 0.58: the store at home `item` belongs in (store_for's first choice, room or none), or null.
static func home_of(world, defs, e, home: Rect2i, item: String):
	var order := put_order(world, defs, e, home, item)
	return order[0] if not order.is_empty() else null


## 0.50 (firewood): the stores at home with something to burn, the one by `e`'s bed first
## (Places.store), then in the home's order. The fire is fed from all of them: from the bed's
## store only, a hearth stood cold beside wood put by in another hut or the woodshed (both
## tiers and the day step: the fodder fault of 0.48, for fuel).
static func fuel_stores(world, defs, e, home: Rect2i) -> Array:
	var out := []
	var first = store(world, defs, e, home) if e != null else null
	for s in ([first] if first != null else []) + _store_list(world, defs, home):
		if s in out:
			continue
		for st in s.storage:
			if float(defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0)) > 0.0:
				out.append(s)
				break
	return out


static func fuel_store(world, defs, e, home: Rect2i):
	var all := fuel_stores(world, defs, e, home)
	return all[0] if not all.is_empty() else null


## Everything in the stores at home, as one list of stacks (for counting).
static func stock(world, defs, home: Rect2i) -> Array:
	var out := []
	for s in stores(world, defs, home):
		out.append_array(s.storage)
	return out


# --- 0.38: food at home is one figure ----------------------------------------------------
# (playtest: "The huts have separate food stores but count all people in the homestead. Let's
# do a single shared food figure... make sure people take food from all huts not just one.")
# Bree left Brackenford "for food" with plenty in the other huts: the reckoning looked in the
# first store only. Everything that judges a home's food reads `food_at`; everyone who eats
# from home takes `food_first`, across every store.

## Units of a property (nutrition by default) in every store at home.
static func food_at(world, defs, home: Rect2i, prop := "nutrition") -> float:
	var n := 0.0
	var per: Dictionary = item_property(defs, prop)
	for s in stores(world, defs, home):
		for st in s.storage:
			n += float(per.get(st.item, 0.0)) * int(st.qty)
	return n


## 0.46 (speed): item id -> its `prop` property (0 for none), for every item: fixed by the data.
## food_at was asked per person per day in a skip, a definition lookup for every stack.
static var _prop_defs = null
static var _prop_cache := {}

static func item_property(defs, prop: String) -> Dictionary:
	if _prop_defs != defs:
		_prop_cache = {}
		_prop_defs = defs
	var got = _prop_cache.get(prop)
	if got == null:
		got = {}
		for id in defs.ids("items"):
			got[id] = float(defs.get_def("items", id).get("properties", NONE).get(prop, 0.0))
		_prop_cache[prop] = got
	return got


## The figure the screen gives: {food, people, per_day, days} for a map place's members.
## 0.57: `less_herd`, the screen's figure: without the people's food the herd's feed takes
## (barley for the hens over the winter: Livestock.feed_pools' `claim`), so nothing is counted
## both as the people's days and as the animals'. (What villagers weigh is the whole store.)
static func food_days(world, defs, place_id: String, per_day: float, less_herd := false) -> Dictionary:
	var people := 0
	for e in members(world, place_id):   # 0.49: the living of the home, in id order (members)
		if e.kind == "person" and e.alive and not e.ai.has("trader") and not e.ai.has("undead"):
			people += 1
	var food := food_at(world, defs, area(world, place_id))
	if less_herd:
		food = maxf(0.0, food - herd_food(world, defs, place_id))
	return {"food": food, "people": people, "per_day": per_day, "days": food / (per_day * maxi(1, people))}


## 0.57: the nutrition in the people's food a place's herd will eat as its feed (feed_pools' claim).
static func herd_food(world, defs, place_id: String) -> float:
	if place_id == "":
		return 0.0
	var n := 0.0
	var per: Dictionary = item_property(defs, "nutrition")
	for p in Lazy.l("res://sim/systems/livestock.gd").feed_pools(world, defs, place_id).pools:
		for i in p.claim:
			n += float(per.get(i, 0.0)) * int(p.claim[i])
	return n


## Hours a stack has before it spoils (INF if it keeps).
static func spoil_left(defs, st: Dictionary) -> float:
	var sp: Dictionary = defs.get_def("items", st.item).get("spoilage", NONE)
	if sp.is_empty():
		return INF
	return float(sp.fresh_for_hours) - float(st.get("spoil", 0.0))


## Whether an item is mostly for this need (water before stew when thirsty).
static func mostly_for(defs, item: String, prop: String) -> bool:
	var props: Dictionary = defs.get_def("items", item).get("properties", NONE)
	var v: float = float(props.get(prop, 0.0))
	for k in props:
		if k in ["nutrition", "hydration"] and float(props[k]) > v:
			return false
	return true


## What to eat (or drink) first from home, across every store: what is mostly for the need,
## then what will spoil soonest, then the smallest portion. [store, stack], or [] if none.
## 0.87: `keep` ({item: units}, Livestock.herd_keep): grain the household keeps back for its herd.
## Such an item is passed over while home holds no more of it than that; only when nothing else
## is left is the reserve eaten. The answer's third: how many of the stack may be taken.
static func food_first(world, defs, home: Rect2i, prop: String, keep := NONE) -> Array:
	var best := []
	var key := []
	var ss: Array = stores(world, defs, home)
	var free := {}
	if not keep.is_empty() and prop == "nutrition":
		for item in keep:
			var n := 0
			for s in ss:
				n += Inventory.count(s.storage, String(item))
			free[String(item)] = n - int(keep[item])
	for pass_i in 2:
		for s in ss:
			for st in s.storage:
				if int(free.get(st.item, 1)) <= 0:
					continue   # (the herd's: kept back while there is anything else)
				var k := eat_key(defs, st, prop)
				if k.is_empty():
					continue
				if best.is_empty() or _before(k, key):
					best = [s, st]
					key = k
		if not best.is_empty() or free.is_empty():
			break
		free = {}   # (nothing else left: the reserve is eaten)
	if best.is_empty():
		return best
	best.append(int(free.get(best[1].item, 1 << 30)))
	return best


## 0.50.3: the order Eat (and Drink) goes by, for one stack: [0 if it is mostly for the need
## else 1, hours before it spoils, the portion, the id], lowest first; [] if it does nothing
## for the need. The player's Eat (Commands._satisfy) sorts by the same rules.
static func eat_key(defs, st: Dictionary, prop: String) -> Array:
	var v: float = food_value(defs, String(st.item), prop)
	if v <= 0.0 or int(st.qty) <= 0:
		return []
	return [0 if mostly_for(defs, st.item, prop) else 1, spoil_left(defs, st), v, String(st.item)]


## 0.57: what one of `item` does for a need's property when it is eaten or drunk as it is: its
## property, but nothing for food if it must be cooked first (raw meat: `must_cook`). Every
## eating goes by this, the player's and everyone's; what food is worth (stores' days, trade,
## a raid's mark) still counts raw meat by its nutrition: it is food once cooked.
static func food_value(defs, item: String, prop: String) -> float:
	var d: Dictionary = defs.get_def("items", item)
	if prop == "nutrition" and bool(d.get("must_cook", false)):
		return 0.0
	return float(d.get("properties", NONE).get(prop, 0.0))


## 0.50.3 (playtest: "make sure 'eat' prioritises the closest to rotten food in both pack and
## store"): the key of what in `stacks` (a pack) would be eaten first, or [].
static func pack_first(defs, stacks: Array, prop: String) -> Array:
	var key := []
	for st in stacks:
		var k := eat_key(defs, st, prop)
		if not k.is_empty() and (key.is_empty() or _before(k, key)):
			key = k
	return key


## 0.50.3: whether what `food_first` found at home ([store, stack]) should be eaten before
## anything in the pack: it is as much for the need and nearer to spoiling. (A stack only as
## near is the pack's: there is no walk for it.)
static func store_before_pack(defs, first: Array, pack: Array, prop: String) -> bool:
	if first.is_empty():
		return false
	var pk := pack_first(defs, pack, prop)
	if pk.is_empty():
		return true
	var sk := eat_key(defs, first[1], prop)
	if int(sk[0]) != int(pk[0]):
		return int(sk[0]) < int(pk[0])
	return float(sk[1]) < float(pk[1])


static func _before(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] != b[i]:
			return a[i] < b[i]
	return false


## The store at home holding the most of a property (a raider's mark, alms' source).
static func fullest_store(world, defs, home: Rect2i, prop := "nutrition"):
	var best = null
	var most := 0.0
	for s in stores(world, defs, home):
		var n := 0.0
		for st in s.storage:
			n += float(defs.get_def("items", st.item).get("properties", NONE).get(prop, 0.0)) * int(st.qty)
		if best == null or n > most:
			best = s
			most = n
	return best


## The home fire most in need of fuel, among those in use.
static func fire(world, defs, home: Rect2i):
	var best = null
	var least := INF
	for s in fires_in_use(world, defs, home):
		var h: float = s.get("fuel", 0.0) / maxf(0.0001, float(defs.get_def("structures", s.type).burns.fuel_per_hour))
		if h < least:
			best = s
			least = h
	return best


## The fires worth feeding at a place: the hearth of every dwelling someone sleeps in, and
## fires out in the open only while someone there has no bed. An empty hut's hearth stays cold.
static func fires_in_use(world, defs, home: Rect2i) -> Array:
	var beds := []
	var bedless := false
	# 0.49 (speed): the beds of everyone with a home from the roster (it was a scan of everyone
	# alive, asking each their home, on every think).
	var r := roster(world)
	for b in r.beds:
		if home.has_point(b):
			beds.append(b)
	if int(r.bedless) > 0 and home.has_point(home.position):
		# 0.37 (the player's world: the player, with no bed of their own, kept the yard's
		# campfire "in use", and three housemates tended it all day): someone without a
		# bed sleeps in a hut at home with one free, so it's that hut's hearth they need.
		var spare := free_bed(world, defs, home)   # 0.47 (speed): asked once (nothing here changes it)
		if spare.x >= 0:
			beds.append(spare)
		else:
			bedless = true
	var out := []
	for c in _fire_kinds(world, defs, home):
		var s: Dictionary = c[0]
		match int(c[1]):
			0:   # a dwelling's hearth: kept while someone sleeps in it
				var rect: Rect2i = c[2]
				for b in beds:
					if rect.has_point(b):
						out.append(s)
						break
			1:   # 0.40: an infirmary's hearth is kept while someone at home is laid up (Buildings)
				if bedless or Lazy.l("res://sim/systems/buildings.gd").anyone_laid_up(world, defs, home):
					out.append(s)
			_:   # a fire in the open: while someone at home has no bed
				if bedless:
					out.append(s)
	return out


## 0.49 (speed): the fires in `area` that may be kept burning, as [structure, kind, rect] in
## in_area's order: kind 0 a dwelling's hearth (rect its footprint), 1 an infirmary's, 2 one in
## the open. Not a forge (lit for the work, not kept burning: 0.12, villages were feeding theirs
## all winter) nor a torch (lit for light, 0.37). Kept with in_area's very list.
static var _fire_memo := {}

static func _fire_kinds(world, defs, area: Rect2i) -> Array:
	var here: Array = in_area(world, area)
	var memo = _fire_memo.get(area)
	if memo != null and is_same(memo[0], here):
		return memo[1]
	var out := []
	for s in here:
		var d: Dictionary = defs.get_def("structures", s.type)
		if not d.has("burns"):
			continue
		if "forge" in d.get("station_tags", []) or bool(d.get("lamp", false)):
			continue
		if d.get("capacity", 0) > 0:
			var fp: Array = d.footprint
			out.append([s, 0, Rect2i(s.pos[0], s.pos[1], fp[0], fp[1])])
		elif float(d.get("effects", NONE).get("recovery", 0.0)) > 0.0:
			out.append([s, 1, Rect2i()])
		else:
			out.append([s, 2, Rect2i()])
	_fire_memo[area] = [here, out]
	return out


# --- 0.50.3: standing torches kept lit ----------------------------------------------------
#
# Playtest: "villagers aren't refilling standing torches with firewood". 0.37 left a `lamp` out of
# the fires a household keeps ("never a home fire to keep"); now a home's lamps are kept too,
# as a small chore below the hearth and everything that matters (AI goal `tend_lamp`), with
# wood only the woodpile can spare: never while the household is short of firewood
# (Priorities' `fuel` want, which counts the lamps' burning).
#
# 0.72.1 (the day-339 save: the homestead's torches went out 58 times; in autumn the winter's
# wood was always wanted, 261 firewood against 285, so no torch was ever given any): a torch is
# kept for the night. From `LAMP_DUSK_HOURS` before sunset to sunrise a torch that would not
# last to dawn is given `LAMP_NIGHT` firewood (one: twenty hours, more than the longest night
# and its dusk, so it is never wanted twice in a night); by day nobody sees to it, and one that
# burns out in the afternoon is lit again at dusk. The day step and tier 3 give it the same
# log a day. Wood is spared while the stores hold what the hearths want (`Priorities.lamp_wood`).
# 0.79 (cheaper warmth: "fires last longer"): four logs at a time (a torch burns 0.04 an hour, 25
# hours a log: a log a day, as before), so a torch is seen to every fourth night, not every night.

const LAMP_NIGHT := 4           # firewood a torch is given when it is seen to (0.79: was 1, a night's)
const LAMP_DAY := 1.0           # 0.79: ...and burns in a day (its fuel_per_hour x 24, about)
const LAMP_DUSK_HOURS := 2.0    # torches are seen to from this long before sunset

## The lamps (a `lamp` with `burns`) in `area`, in in_area's order. Kept with in_area's list.
static var _lamp_memo := {}

static func lamps(world, defs, area: Rect2i) -> Array:
	var here: Array = in_area(world, area)
	var memo = _lamp_memo.get(area)
	if memo != null and is_same(memo[0], here):
		return memo[1]
	var out := []
	for s in here:
		var d: Dictionary = defs.get_def("structures", s.type)
		if d.has("burns") and bool(d.get("lamp", false)) and not bool(d.burns.get("magic", false)):   # (0.77: a glow-lantern is charged by a cast, never fed)
			out.append(s)
	_lamp_memo[area] = [here, out]
	return out


## 0.77: the one fuel a lamp takes ("" = any: a standing torch takes firewood or charcoal; a
## standing lantern charcoal only).
static func lamp_fuel(defs, s: Dictionary) -> String:
	return String(defs.get_def("structures", s.type).get("burns", NONE).get("fuel", ""))


## 0.77: whether lamp `s` burns item `id`.
static func lamp_takes(defs, s: Dictionary, id: String) -> bool:
	return fuel_per(defs, id, lamp_fuel(defs, s)) > 0.0


## 1.3 (charcoal_unattended; the designer: "Firewood is fuel, charcoal is for smelting (and charcoal
## drafts etc)", lanterns keep burning charcoal): the hours of fuel one `id` gives a burner whose one
## fuel is `only` ("" for a fire that takes any). An item's `fuel` (firewood) burns in any fire; its
## `lamp_fuel` (charcoal) only in a lamp that names it as its one fuel (a standing lantern). 0 when
## it doesn't burn there. Every fire's feeding asks this, so charcoal goes on no hearth, campfire,
## forge, or smelter fire, and the stores' fuel (Priorities, the woodpile) is firewood alone.
static func fuel_per(defs, id: String, only := "") -> float:
	if only != "" and id != only:
		return 0.0
	var p: Dictionary = defs.get_def("items", id).get("properties", NONE)
	if only == "":
		return float(p.get("fuel", 0.0))
	return float(p.get("fuel", p.get("lamp_fuel", 0.0)))


## 0.77: a store at home holding something lamp `s` burns, the bed's first; else null.
## 1.3 (charcoal_unattended): every store of home, not only those with firewood (fuel_stores): a
## lantern's charcoal is no fire's fuel now.
static func lamp_store(world, defs, e, home: Rect2i, s: Dictionary):
	var first = store(world, defs, e, home) if e != null else null
	for st_s in ([first] if first != null else []) + _store_list(world, defs, home):
		for st in st_s.storage:
			if lamp_takes(defs, s, String(st.item)):
				return st_s
	return null


## Hours from now to the end of the night under way or the next one (sunrise and its half hour
## of twilight), and whether it is lamp time now (dusk, from LAMP_DUSK_HOURS before sunset, to
## sunrise). [hours, lamp time].
static func to_dawn(world, defs) -> Array:
	var cal: Dictionary = defs.config.calendar
	var hrs: Array = Clock.daylight_hours(world.time, cal)
	var h := float(world.time % Clock.DAY) / Clock.HOUR
	if h < float(hrs[0]):
		return [float(hrs[0]) + 0.5 - h, true]
	var next: Array = Clock.daylight_hours(world.time + Clock.DAY, cal)
	return [24.0 - h + float(next[0]) + 0.5, h >= float(hrs[1]) - LAMP_DUSK_HOURS]


## The hours a lamp burns on one firewood.
static func lamp_log_hours(defs, s: Dictionary) -> float:
	var only := lamp_fuel(defs, s)   # (0.77: a lantern's charcoal)
	return fuel_per(defs, only if only != "" else "firewood", only) / maxf(0.0001, float(defs.get_def("structures", s.type).burns.fuel_per_hour))


## Whether lamp `s` wants its night's log: it would not last `dawn` hours more, and it has not
## had one since it burned under a log's hours (so never twice a night).
static func lamp_wants(defs, s: Dictionary, dawn: float) -> bool:
	var h: float = float(s.get("fuel", 0.0)) / maxf(0.0001, float(defs.get_def("structures", s.type).burns.fuel_per_hour))
	return h < minf(dawn, lamp_log_hours(defs, s))


## The home's lamps wanting their night's log now, in in_area's order (none by day).
static func lamps_to_keep(world, defs, area: Rect2i) -> Array:
	var out := []
	var ls: Array = lamps(world, defs, area)
	if ls.is_empty():
		return out
	var dawn: Array = to_dawn(world, defs)
	if not bool(dawn[1]):
		return out
	for s in ls:
		if lamp_wants(defs, s, float(dawn[0])):
			out.append(s)
	return out


## The home's lamp wanting its log with least left, else null.
static func lamp_to_keep(world, defs, area: Rect2i):
	var best = null
	var least := INF
	for s in lamps_to_keep(world, defs, area):
		var f := float(s.get("fuel", 0.0))
		if f < least:
			best = s
			least = f
	return best


## The firewood the home's lamps take in a day (a log each).
static func lamps_burn_per_day(world, defs, area: Rect2i) -> float:
	var n := 0
	for s in lamps(world, defs, area):
		if lamp_fuel(defs, s) in ["", "firewood"]:   # (0.77: a lantern's charcoal isn't the woodpile's)
			n += 1
	return float(n) * LAMP_DAY


static func touches(defs, s: Dictionary, pos: Vector2i) -> bool:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(s.pos[0] - 1, s.pos[1] - 1, fp[0] + 2, fp[1] + 2).has_point(pos)


## 1.5 (underfoot_first; the designer: "Sheets should prioritise what I'm standing on top of, then what
## I'm adjacent to"): whether `pos` is on `s` itself (a structure or a plan), not only beside it.
static func on(defs, s: Dictionary, pos: Vector2i) -> bool:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])).has_point(pos)


## 1.5 (underfoot_first): structures (or plans) beside `pos`, what `pos` is on first, each part in the
## order it came. Every sheet that picks a thing beside you takes its list through here.
static func underfoot_first(defs, list: Array, pos: Vector2i) -> Array:
	if list.size() < 2:
		return list
	var under := list.filter(func(s): return on(defs, s, pos))
	return list if under.is_empty() else under + list.filter(func(s): return not on(defs, s, pos))


## A walkable tile next to a rectangle, nearest `from` (or (-1, -1)).
static func free_beside(world, r: Rect2i, from: Vector2i, on_bridges := false) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var p := Vector2i(x, y)
			if r.has_point(p) or not world.map.walkable(p) or (world.structure_at(p) != null and not (on_bridges and world.bridge_at(p))):   # 0.44: a builder may stand on a bridge
				continue
			var d: float = (p - from).length()
			if d < best_d:
				best = p
				best_d = d
	return best


## 1.6 (come_inside; the designer: "If someone comes to me, or any other NPC, when I am in a public
## building (or their home, or homes open to them), they should come inside and stand next to me"): where
## `e`, coming from `from`, stands to talk with someone at `at`, or (-1, -1).
##  - In a building one goes into (`indoors_at`) that is shared, or a dwelling whose door is open to them
##    (Doors): the nearest tile inside it beside the person, but for a chest's, the doorway's (`doorway`,
##    kept clear for whoever comes after), and one somebody stands on.
##  - In a dwelling shut to them: from its door, as ever: in front of it where that is beside the person,
##    else outside the wall nearest them, else in front of the door (Kindness calls from there).
##  - Anywhere else, or no room inside: the free tile beside them (`free_beside`).
## `e` null: whoever stands at `from` (the AI's callers pass only where they are).
## Driven by: whatever brought them (company, a promise, a kindness, a call); where they stand only.
## Ties and cost: Doors' own answer and nine tiles, when someone sets out for a person indoors; a person
## in the open costs one lookup more than before.
static func by_person(world, defs, at: Vector2i, from: Vector2i, e = null) -> Vector2i:
	var here := Rect2i(at, Vector2i.ONE)
	var s = indoors_at(world, defs, at)
	if s == null:
		return free_beside(world, here, from)
	var fp: Array = defs.get_def("structures", s.type).footprint
	var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))
	if shut_to(world, defs, s, from, e):
		var front := door_front(world, r)
		if front.x >= 0 and (front - at).length() <= 1.5:
			return front
		var wall := free_beside(world, here, from)
		return wall if wall.x >= 0 else front
	var taken := {}
	for o in world.bubble():
		if o.kind == "person" and o.alive and o.pos != null and o != e and r.has_point(o.pos):
			taken[o.pos] = true
	var ways := doorway(r)
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for y in range(maxi(at.y - 1, r.position.y), mini(at.y + 2, r.end.y)):
		for x in range(maxi(at.x - 1, r.position.x), mini(at.x + 2, r.end.x)):
			var p := Vector2i(x, y)
			if p == at or taken.has(p) or world._chest_at.has(p) or p in ways or not world.map.walkable(p):
				continue
			var d: float = (p - from).length()
			if d < best_d:
				best = p
				best_d = d
	return best if best.x >= 0 else free_beside(world, here, from)


## The building with a roof and walls that `pos` is inside of, or null: a dwelling but a tent, a store,
## a workshop, a hall (not a field, a pen, a wall, or a forge under the sky).
static func indoors_at(world, defs, pos: Vector2i):
	var s = world.structure_at(pos)
	if s == null:
		return null
	var d: Dictionary = defs.get_def("structures", s.type)
	return s if int(d.footprint[0]) >= 2 and int(d.footprint[1]) >= 2 and float(d.get("properties", {}).get("weatherproofing", 0.0)) > 0.0 else null


## Whether building `s` is a dwelling whose door is shut to `e` (null: to anyone standing at `from`).
static func shut_to(world, defs, s: Dictionary, from: Vector2i, e = null) -> bool:
	var Doors = Lazy.l("res://sim/systems/doors.gd")
	if not Doors.is_dwelling(defs, s):
		return false
	if e != null:
		return e.kind == "person" and Doors.is_shut(world, defs, s, e)
	for o in world.bubble():
		if o.kind == "person" and o.alive and o.pos == from and Doors.is_shut(world, defs, s, o):
			return true
	return false


## The tiles of a building's doorway: the middle of its front, as they are all drawn (two tiles when it
## is an even number wide).
static func doorway(r: Rect2i) -> Array:
	var y: int = r.end.y - 1
	var mid: int = r.position.x + r.size.x / 2
	return [Vector2i(mid, y)] if r.size.x % 2 == 1 else [Vector2i(mid - 1, y), Vector2i(mid, y)]


## Whether `pos` is in the doorway of a building one goes into: no place to stop and talk.
static func in_doorway(world, defs, pos: Vector2i) -> bool:
	var s = indoors_at(world, defs, pos)
	if s == null:
		return false
	var fp: Array = defs.get_def("structures", s.type).footprint
	return pos in doorway(Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])))


## The tile outside, in front of the door, or (-1, -1) if nobody can stand there.
static func door_front(world, r: Rect2i) -> Vector2i:
	for w in doorway(r):
		var p: Vector2i = w + Vector2i(0, 1)
		if world.map.in_bounds(p) and world.map.walkable(p) and world.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


static func beside(world, defs, s: Dictionary, from: Vector2i) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return free_beside(world, Rect2i(s.pos[0], s.pos[1], fp[0], fp[1]), from)


## A tile inside a dwelling in `home` that nobody sleeps in yet, or (-1, -1).
## 0.74 (playtest: "When the new people joined my village, they keep taking the beds in the
## house with Brida. If possible let's leave beds open for people with partners when villagers
## are picking beds."): `for_e`, the one the bed is for, when it is being given (not when only
## asked whether one is free, which stays as it was). Their partner's dwelling first, if it has
## room; else not a bed held for a partner (one per person here whose partner sleeps in that
## dwelling while they sleep elsewhere or have none); else a held one, rather than no bed.
static func free_bed(world, defs, home: Rect2i, for_e = null) -> Vector2i:
	var taken: Dictionary = roster(world).taken   # 0.49 (speed): every living person's bed, kept
	if for_e != null:
		return _bed_for(world, defs, home, for_e, taken)
	for dw in _dwellings(world, defs, home):
		var s: Dictionary = dw[0]
		var cap: int = dw[1]
		var fp: Array = dw[2]
		var beds := 0
		for dy in fp[1]:
			for dx in fp[0]:
				var p := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
				if taken.has(p):
					beds += 1
		if beds >= cap:
			continue
		for dy in fp[1]:
			for dx in fp[0]:
				var p := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
				if not taken.has(p):
					return p
	return Vector2i(-1, -1)


## 0.84: how many beds are free in a home's dwellings (children's beds count as taken).
static func free_beds(world, defs, home: Rect2i) -> int:
	var taken: Dictionary = roster(world).taken
	var n := 0
	for dw in _dwellings(world, defs, home):
		n += int(_room(taken, dw)[0])
	return n


## 0.74: [beds free, the first free tile] in a dwelling ([structure, capacity, footprint]).
static func _room(taken: Dictionary, dw: Array) -> Array:
	var s: Dictionary = dw[0]
	var fp: Array = dw[2]
	var beds := 0
	var first := Vector2i(-1, -1)
	var open := 0
	for dy in fp[1]:
		for dx in fp[0]:
			var p := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
			if taken.has(p):
				beds += 1
			else:
				open += 1
				if first.x < 0:
					first = p
	return [mini(int(dw[1]) - beds, open), first]


## 0.74: free_bed for someone being given a bed (see there).
static func _bed_for(world, defs, home: Rect2i, for_e, taken: Dictionary) -> Vector2i:
	var rooms := []   # [structure, beds free, first free tile], in free_bed's order
	for dw in _dwellings(world, defs, home):
		var r := _room(taken, dw)
		if int(r[0]) > 0:
			rooms.append([dw[0], r[0], r[1]])
	if rooms.is_empty():
		return Vector2i(-1, -1)
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	for mate in Fellowship.partners_of(world, for_e):   # 0.85: beside any of their partners, the first with room
		if mate.bed == null or not home.has_point(mate.bed):
			continue
		var dm = world.dwelling_at(mate.bed)
		for r in rooms:
			if is_same(r[0], dm):
				return r[2]
	if rooms.size() == 1:
		return rooms[0][2]   # held or not, it's the one there is
	var held := {}   # dwelling id -> beds held in it for a partner
	for r in rooms:
		held[int(r[0].id)] = 0
	for p in world.living_people():
		if p.kind != "person" or not p.alive or p.bed == null or p == for_e or not home.has_point(p.bed):
			continue
		var d = world.dwelling_at(p.bed)
		if d == null or not held.has(int(d.id)):
			continue
		var q = Fellowship.partner_of(world, p)
		if q == null or q == for_e or q.kind != "person":
			continue
		if q.bed != null and is_same(world.dwelling_at(q.bed), d):
			continue
		if home_area(world, q) != home:
			continue
		held[int(d.id)] += 1
	for r in rooms:
		if int(r[1]) > int(held[int(r[0].id)]):
			return r[2]
	return rooms[0][2]   # all held: a held bed rather than none


## 0.49 (speed): the dwellings in `area` (capacity > 0), as [structure, capacity, footprint] in
## in_area's order, kept with in_area's very list.
static var _dwell_memo := {}

static func _dwellings(world, defs, area: Rect2i) -> Array:
	var here: Array = in_area(world, area)
	var memo = _dwell_memo.get(area)
	if memo != null and is_same(memo[0], here):
		return memo[1]
	var out := []
	for s in here:
		var d: Dictionary = defs.get_def("structures", s.type)
		if d.get("capacity", 0) <= 0:
			continue
		out.append([s, int(d.capacity), d.footprint])
	_dwell_memo[area] = [here, out]
	return out


## Where someone sleeps warmest at home: their own bed if its hearth is lit (or the hut
## has none), else inside a hut whose hearth is lit, else beside a lit fire in the open,
## else their bed. People share a fire before they freeze alone. (Nearest first, a campfire
## counting half a tile further.) 0.45: `roof_first`, any hut whose hearth is lit before any
## fire in the open, however near: the day step's whole night for someone with no bed (a
## grown child home to a full house froze by the yard fire).
const HOMELESS_REACH := 40.0
const ROOF_FIRST := 1000.0


## 1.3 (beds_crowded; playtest: "Everyone's jammed into one house and Ottrek is sleeping on the
## ground, despite us having heaps of beds free in other houses"): someone at home whose own hearth
## is out sleeps in their own bed while its roof and what they wear keep them comfortable (a stone
## house is warmer than the ground beside a lit forge); only when it can't do they go to a free bed
## in a lit dwelling at home that is warmer, nearest first, one to a bed (nobody else lying or
## standing in it). Never the ground by another fire while they have a roof. The rule is everyone's.
## Ties and cost: the air, the pack's insulation memo, and the home's kept dwellings: no walk of
## the world's structures (the old way walked them all whenever a hearth was out).
static func _cold_bed_spot(world, defs, e, home: Rect2i, own) -> Vector2i:
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var od: Dictionary = defs.get_def("structures", own.type)
	var roof: float = float(od.get("properties", NONE).get("insulation", 0.0))
	var c := _comfortable_c(defs)
	var felt: float = Lazy.l("res://sim/systems/weather.gd").air_temp(world, defs, world.time) + _comfort_per * (Needs.carried_property(defs, e, "insulation") + roof)
	if felt >= c:
		return e.bed
	var taken: Dictionary = roster(world).taken
	var lying := {}   # tiles someone else of home stands or lies on
	for o in members(world, home_id(world, e)):
		if o != e and o.pos != null:
			lying[o.pos] = true
	var best: Vector2i = e.bed
	var best_d := INF
	for dw in _dwellings(world, defs, home):
		var s: Dictionary = dw[0]
		if is_same(s, own) or float(s.get("fuel", 0.0)) <= 0.0:
			continue
		var d: Dictionary = defs.get_def("structures", s.type)
		if not d.has("burns") or float(d.get("properties", NONE).get("insulation", 0.0)) + float(d.burns.get("warmth_c", 0.0)) <= roof:
			continue
		var free: int = int(_room(taken, dw)[0])
		var fp: Array = dw[2]
		var tiles := []
		for dy in fp[1]:
			for dx in fp[0]:
				var p := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
				if taken.has(p):
					continue
				if lying.has(p):
					free -= 1
				else:
					tiles.append(p)
		if free <= 0:
			continue
		for p in tiles:
			var dist: float = (p - e.bed).length()
			if dist < best_d:
				best = p
				best_d = dist
	return best


## The air at which nobody loses warmth (the exposure need's `comfortable_c`), read once, with its
## degrees a point of insulation is worth (`degrees_per_insulation`, in `_comfort_per`).
static var _comfort_defs = null
static var _comfort_c := 16.0
static var _comfort_per := 1.0

static func _comfortable_c(defs) -> float:
	if not is_same(_comfort_defs, defs):
		_comfort_defs = defs
		_comfort_c = 16.0
		_comfort_per = 1.0
		for id in defs.ids("needs"):
			var nd: Dictionary = defs.get_def("needs", id)
			if String(nd.get("change", NONE).get("driver", "")) == "exposure":
				_comfort_c = float(nd.change.get("comfortable_c", 16.0))
				_comfort_per = float(nd.change.get("degrees_per_insulation", 1.0))
	return _comfort_c

static func warm_spot(world, defs, e, home: Rect2i, roof_first := false, no_bed := false) -> Vector2i:
	var bed = null if no_bed else e.bed   # (1.3: `no_bed`, as for someone with no home: AI.away_spot)
	if bed != null:
		var own = world.structure_at(bed)
		if own == null or not defs.get_def("structures", own.type).has("burns") or own.get("fuel", 0.0) > 0.0:
			return bed
		if home.size != Vector2i.ZERO and home.has_point(bed):
			return _cold_bed_spot(world, defs, e, home, own)
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	var from: Vector2i = bed if bed != null else e.pos
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if not d.has("burns") or s.get("fuel", 0.0) <= 0.0:
			continue
		# 0.31 (the census: a passing tinker froze in a spring storm): someone with no home
		# goes to any lit fire within HOMELESS_REACH; with a home, only their own place's.
		if home.size == Vector2i.ZERO:
			if (Vector2(s.pos[0], s.pos[1]) - Vector2(from)).length() > HOMELESS_REACH:
				continue
		elif not home.has_point(Vector2i(s.pos[0], s.pos[1])):
			continue
		var fp: Array = d.footprint
		# 0.49: not into a household's hut that is shut to them (systems/doors.gd); 0.50: but
		# by its wall outside, where its hearth still warms (a trader froze in a lean winter)
		var shut: bool = home.size == Vector2i.ZERO and d.get("capacity", 0) > 0 and Lazy.l("res://sim/systems/doors.gd").is_shut(world, defs, s, e)
		if d.get("capacity", 0) > 0 and not shut:
			for dy in fp[1]:
				for dx in fp[0]:
					var p := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
					var dist: float = (p - from).length()
					if dist < best_d:
						best = p
						best_d = dist
		else:
			var p := beside(world, defs, s, from)
			var extra := ROOF_FIRST if roof_first else 0.5
			if p.x >= 0 and (p - from).length() + extra < best_d:  # a hut's warmth beats a campfire's
				best = p
				best_d = (p - from).length() + extra
	if best.x >= 0:
		return best
	return bed if bed != null else e.pos
