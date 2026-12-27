extends RefCounted
## 0.84 (lands): the player's own records follow them across the lands of the cylinder
## (systems/atlas.gd). The designer, on a new land: "The almanac reset when I changed maps and it's
## adding everything from scratch", "changing maps wiped the fights history. it also wiped the history
## history", and "When I first came to this map some of it was already uncovered - specific paths
## between villages. How do I know that?".
##
## Before this the player's records lived on the live map's "homestead" place entity (`ai.almanac`,
## `ai.seen`), and the history, fights and obituaries in the map's own file: on a new land that entity
## is the land's first village (Southworth on the designer's 9,1), so the player had an empty book, a
## map handed over by Explore's start for an old world (every village and the roads between), and the
## reading screens showed only the live map.
##
## **The line** (`world.atlas.line`, saved with the atlas, so it belongs to the player's line and not to
## any map's place):
##   v        1 once a world from before it has been brought in (`migrate`)
##   almanac  {key: the day first met}: the union of every land's book as of the last crossing
##   seen     {map key: Explore's "z1:..." string}: the player's own explored map of each land
##   lands    {map key: the screen's digest of that land, made as it is left (`Atlas.cross`'s `digest`)}
## The live map's homestead entity still holds the book and the explored map *in play* (every reader
## is unchanged, and the atlas is not rewritten as the player walks or finds things): `leave` takes
## them onto the line as the map is left, `enter` lays them down on the map arrived at. So the atlas
## changes only at a crossing. A world of one map (no cell: every check's and tool's) never reaches
## any of this.
##
## Costs: a crossing merges two dictionaries of a few hundred keys and copies a string; the digest is
## the screen's (view/lands_digest.gd), capped there. `migrate` reads every other built map's file once,
## for a world from before it (the designer's: the home map, 4 MB, a few seconds once at start-up).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const V := 1
const SCOUTED_SIGHT := 8   # 0.92: tiles round each village of a land a band of the player's scouted, on the map the first time they go there
const EXPLORE := "res://sim/systems/explore.gd"
const ATLAS := "res://sim/systems/atlas.gd"
const PATHING := "res://sim/systems/pathing.gd"
const PLACES := "res://sim/systems/places.gd"


## The player's line on the cylinder (made empty the first time).
static func line(world) -> Dictionary:
	var ln = world.atlas.get("line")
	if not ln is Dictionary:
		ln = {}
		world.atlas["line"] = ln
	for k in ["almanac", "seen", "lands"]:
		if not ln.get(k) is Dictionary:
			ln[k] = {}
	return ln


static func _home(world):
	return world.entities.get(world.homestead)


## `from` merged into `into`: every key, the earlier day where both have it.
static func merge_book(into: Dictionary, from: Dictionary) -> void:
	for k in from:
		var d := int(from[k])
		if not into.has(k) or d < int(into[k]):
			into[k] = d


## The map being left: its book joins the line's, its explored map is kept under its key.
static func leave(world) -> void:
	var ln := line(world)
	var home = _home(world)
	if home == null:
		return
	merge_book(ln.almanac, home.ai.get("almanac", {}))
	_carry_dreams(ln, home, true)
	var s := String(home.ai.get("seen", ""))
	if s != "":
		ln.seen[String(world.cell)] = s
	thumbs(world)[String(world.cell)] = thumb(world.map)   # 0.92.1: its real ground, as it is left


## The map arrived at: the whole book laid down (whatever its homestead held as well), and the
## player's own explored map of it: the one kept from the last time, a blank one on a land never
## seen (`first`: built just now), or, on a map from before this (no explored map of theirs kept, and
## not new), what it holds.
static func enter(world, defs, first: bool) -> void:
	var ln := line(world)
	var home = _home(world)
	if home == null:
		return
	var book: Dictionary = (home.ai.get("almanac", {}) as Dictionary).duplicate()
	merge_book(book, ln.almanac)
	if not book.is_empty():
		home.ai["almanac"] = book
	_carry_dreams(ln, home, false)
	var k := String(world.cell)
	if ln.seen.has(k):
		home.ai["seen"] = String(ln.seen[k])
		Lazy.l(EXPLORE).see_known_built(world, defs)   # 0.92.1: once a land, its known villages' buildings (as at start-up)
	elif first or ln.has("fresh_eyes"):   # 0.93: a new character's, never the one before's (Explore.new_eyes)
		home.ai["seen"] = blank(world)
		if ln.get("scouted", {}) is Dictionary and ln.get("scouted", {}).has(k):   # 0.92: scouted by a band of theirs (systems/explore_trip.gd): its villages known
			for p in world.map.places:
				Lazy.l(EXPLORE).reveal(world, defs, p.area.get_center(), SCOUTED_SIGHT)
	home.ai.erase("seen_at")   # (where they last looked was on another map: look again where they stand)
	if not thumbs(world).has(k):
		thumbs(world)[k] = thumb(world.map)   # 0.92.1: the first visit (or the first since this): its real ground


## 1.2 (help_dreams): the help pages shown go with the line as the almanac does (HelpDreams.merge):
## onto it as a map is left (`out`), and laid down on the map arrived at.
static func _carry_dreams(ln: Dictionary, home, out: bool) -> void:
	var HelpDreams = Lazy.l("res://sim/systems/help_dreams.gd")
	var mine = home.ai.get(HelpDreams.KEY)
	if out:
		if mine is Dictionary:
			var got: Dictionary = ln.get(HelpDreams.KEY, {})
			HelpDreams.merge(got, mine)
			ln[HelpDreams.KEY] = got
	elif ln.get(HelpDreams.KEY) is Dictionary:
		var st: Dictionary = (mine as Dictionary).duplicate(true) if mine is Dictionary else {}
		HelpDreams.merge(st, ln[HelpDreams.KEY])
		if not st.is_empty():
			home.ai[HelpDreams.KEY] = st


# --- 0.92.1: the lands drawn small from their real ground -------------------------------------------
# The designer: the world map's pictures of the lands come from their real terrain, not their villages'
# kinds. The line keeps `thumbs` {map key: "t1:<terrain ids>:<THUMB x THUMB letters>"}: each letter
# one cell of the land (a THUMB-th of it each way), the commonest terrain under it, sampled every
# few tiles (an index into the ids, 0-9a-z). ~330 bytes a land. Made as a land is first come to and
# again each time it is left (`enter`, `leave`), and once at start-up for the live land and lands left
# before it (`backfill_thumbs`). The view draws it (view/old_map.gd); a land without one (never been
# to, or its file gone) is drawn from its villages' kinds as before. Nothing in the sim reads it.

const THUMB := 16
const THUMB_FORM := "t1"
const LETTERS := "0123456789abcdefghijklmnopqrstuvwxyz"


static func thumbs(world) -> Dictionary:
	var ln := line(world)
	if not ln.get("thumbs") is Dictionary:
		ln["thumbs"] = {}
	return ln.thumbs


## The land `map` drawn small: "t1:<ids>:<letters>" (see above).
static func thumb(map) -> String:
	var w := int(map.width)
	var h := int(map.height)
	if w <= 0 or h <= 0:
		return ""
	var cells: PackedByteArray = map.cells
	var ids: Array = map.terrain_ids
	var step := maxi(1, mini(w, h) / (THUMB * 8))   # ~8 x 8 looks a cell
	var used := []   # terrain index -> its letter's place in `names`
	used.resize(ids.size())
	used.fill(-1)
	var names := PackedStringArray()
	var out := ""
	var counts := PackedInt32Array()
	counts.resize(ids.size())
	for cy in THUMB:
		var y0 := cy * h / THUMB
		var y1 := maxi(y0 + 1, (cy + 1) * h / THUMB)
		for cx in THUMB:
			var x0 := cx * w / THUMB
			var x1 := maxi(x0 + 1, (cx + 1) * w / THUMB)
			counts.fill(0)
			for y in range(y0, y1, step):
				var row := y * w
				for x in range(x0, x1, step):
					counts[cells[row + x]] += 1
			var best := 0
			for i in counts.size():
				if counts[i] > counts[best]:
					best = i
			if used[best] < 0:
				if names.size() >= LETTERS.length():
					best = 0
				else:
					used[best] = names.size()
					names.append(String(ids[best]))
			out += LETTERS[maxi(0, used[best])]
	return "%s:%s:%s" % [THUMB_FORM, ",".join(names), out]


## A thumb read back: the terrain id of each cell, row by row ([] if it isn't one).
static func thumb_cells(s: String) -> Array:
	var bits := s.split(":")
	if bits.size() != 3 or bits[0] != THUMB_FORM or bits[2].length() != THUMB * THUMB:
		return []
	var names := bits[1].split(",")
	var out := []
	for ch in bits[2]:
		var i := LETTERS.find(ch)
		if i < 0 or i >= names.size():
			return []
		out.append(names[i])
	return out


## Once at start-up: the live land's thumb if it has none, and each land left before thumbs were kept
## read once from its frozen file (only its terrain: the newest copy's JSON and the map it names, no
## world made). A land whose file can't be read is marked "" and drawn as before. The lands read.
static func backfill_thumbs(world, defs, store) -> int:
	var Atlas = Lazy.l(ATLAS)
	if not Atlas.on(world):
		return 0
	var th := thumbs(world)
	var live := String(world.cell)
	if not th.has(live):
		th[live] = thumb(world.map)
	var read := 0
	var keys: Array = world.atlas.get("maps", {}).keys()
	keys.sort()
	for k in keys:
		k = String(k)
		if k == live or th.has(k) or not Atlas.built(world.atlas, k) or store == null or not store.has_map(k):
			continue
		var map = _frozen_terrain(store, k, defs)
		th[k] = thumb(map) if map != null else ""
		read += 1
	return read


## The terrain of frozen map `k` (a Map, or null): its newest file's map, as Codec would make it.
static func _frozen_terrain(store, k: String, defs):
	var best = null
	for p in store.triple(store.map_path(k)):
		var d = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary and d.get("map") is Dictionary and (best == null or int(d.get("save_seq", 0)) > int(best.get("save_seq", 0))):
			best = d
			break   # (the main file first: the newest complete one but after a crash)
	if best == null:
		return null
	var m: Dictionary = best.map
	var src := {}
	if m.get("made") is Dictionary:
		var got: Dictionary = Lazy.l("res://sim/systems/mapgen.gd").from_save(defs, m.made)
		if got.has("error"):
			return null
		src = got.src
	elif not defs.maps.has(String(m.get("id", ""))):
		return null
	var map = load("res://sim/state/map.gd").new()
	map.setup(defs, String(m.get("id", "")), src)
	return map


## An explored map with nothing seen, the size of `world`'s.
static func blank(world) -> String:
	var Explore = Lazy.l(EXPLORE)
	var cw: int = Explore.cells_w(world.map)
	var ch: int = Explore.cells_h(world.map)
	var b := PackedByteArray()
	b.resize(cw * ch)
	return Explore.encode(b, cw, ch)


## The screen's digest of the land being left, kept on the line under its key.
static func keep_digest(world, d: Dictionary) -> void:
	if d.is_empty():
		return
	line(world).lands[String(world.cell)] = d


## The digests of every land but the live one: [[key, digest]], newest left first.
static func other_lands(world) -> Array:
	var out := []
	if world == null or String(world.cell) == "" or not world.atlas.get("line") is Dictionary:
		return out
	var lands = world.atlas.line.get("lands", {})
	if not lands is Dictionary:
		return out
	for k in lands:
		if String(k) != String(world.cell) and lands[k] is Dictionary:
			out.append([String(k), lands[k]])
	out.sort_custom(func(a, b): return int(a[1].get("t", 0)) > int(b[1].get("t", 0)) or (int(a[1].get("t", 0)) == int(b[1].get("t", 0)) and a[0] < b[0]))
	return out


# --- a world from before 0.84 ------------------------------------------------------------------------

## Once, for a world on the cylinder from before the line (the app at start-up): every other built
## map's file is read once, its book joins the line's, its explored map is kept as the player's (a map
## the atlas built, the explored map Explore's start handed over taken back out: `recover_seen`), and
## `each` (the screen's: (key, its World)) is given it to make its digest. Then the live map: its
## explored map recovered likewise, and the whole book laid on it. The number of maps read.
static func migrate(world, defs, store, each := Callable()) -> int:
	var Atlas = Lazy.l(ATLAS)
	if not Atlas.on(world):
		return 0
	var ln := line(world)
	if int(ln.get("v", 0)) >= V:
		return 0
	var read := 0
	var keys: Array = world.atlas.get("maps", {}).keys()
	keys.sort()
	for k in keys:
		k = String(k)
		if k == String(world.cell) or not Atlas.built(world.atlas, k) or store == null or not store.has_map(k):
			continue
		var r: Dictionary = store.load_map(k, defs)
		if r.get("world") == null:
			continue
		var w = r.world
		w.atlas = world.atlas
		w.cell = k
		read += 1
		var home = _home(w)
		if home != null:
			merge_book(ln.almanac, home.ai.get("almanac", {}))
			if not ln.seen.has(k):
				recover_seen(w, defs)
				var s := String(home.ai.get("seen", ""))
				if s != "":
					ln.seen[k] = s
		if each.is_valid() and not ln.lands.has(k):
			each.call(k, w)
	recover_seen(world, defs)
	var home = _home(world)
	if home != null:
		merge_book(ln.almanac, home.ai.get("almanac", {}))
		var book: Dictionary = ln.almanac.duplicate()
		if not book.is_empty():
			home.ai["almanac"] = book
	ln["v"] = V
	return read


## The explored map of a land the atlas built (it has `built_at`), handed over before 0.84 by
## Explore's start for an old world (every village with the roads from the map's spawn), taken back
## to what the player can be shown to have seen. Kept: everything that start could not have given,
## and anything near where the event log puts the player (where they stood in an event, the
## buildings they used, the places they entered, where they stand now and their home). Taken out:
## the start's circle about the spawn and the villages they never entered with the roads to them.
## Only while the log still holds the whole stay (arrived within World.KEEP_DAYS: the log keeps the
## smaller events that long); otherwise, and on a map the atlas didn't build (the first home's,
## where the start's word was the household's own), the explored map is kept as it is. The cells
## taken out.
static func recover_seen(w, defs) -> int:
	var Atlas = Lazy.l(ATLAS)
	var Explore = Lazy.l(EXPLORE)
	var Places = Lazy.l(PLACES)
	if not Atlas.entry(w).has("built_at"):
		return 0
	var home = _home(w)
	if home == null:
		return 0
	var cw: int = Explore.cells_w(w.map)
	var ch: int = Explore.cells_h(w.map)
	var b: PackedByteArray = Explore.decode(String(home.ai.get("seen", "")), cw, ch)
	if b.is_empty():
		return 0
	var pcid := int(w.pc)
	var arrived := -1
	for ev in w.events:
		if ev.kind == "arrived_from" and not ev.who.is_empty() and int(ev.who[0]) == pcid:
			arrived = int(ev.t)
			break
	if arrived < 0 or int(w.time) - arrived > int(Lazy.l("res://sim/state/world.gd").KEEP_DAYS) * Clock.DAY:
		return 0
	# where the log puts the player
	var known := PackedByteArray()
	known.resize(cw * ch)
	var been := {}
	var by_id := {}
	for s in w.structures:
		by_id[int(s.id)] = s
	for ev in w.events:
		if int(ev.t) < arrived or not ev.who.has(pcid):
			continue
		var d: Dictionary = ev.data
		if ev.kind == "entered_place":
			been[String(d.get("place", ""))] = true
		if d.has("x") and d.has("y"):
			Explore._disc(known, cw, ch, Vector2i(int(d.x), int(d.y)), Explore.SIGHT)
		for key in ["structure", "store", "at", "plan"]:
			var v = d.get(key)
			if (v is int or v is float) and by_id.has(int(v)):
				var s = by_id[int(v)]
				Explore._disc(known, cw, ch, Vector2i(int(s.pos[0]), int(s.pos[1])), Explore.SIGHT)
	var pc = w.entities.get(pcid)
	if pc != null and pc.alive and pc.pos != null:
		Explore._disc(known, cw, ch, pc.pos, Explore.SIGHT)
	var last: Array = home.ai.get("seen_at", [])
	if last.size() == 2:
		Explore._disc(known, cw, ch, Vector2i(int(last[0]), int(last[1])), Explore.SIGHT)
	if pc != null:
		var h: String = Places.home_id(w, pc)
		if h != "":
			been[h] = true
	for p in w.map.places:
		if been.has(String(p.id)):
			var a: Rect2i = p.area
			Explore._disc(known, cw, ch, a.position + a.size / 2, maxi(a.size.x, a.size.y) / 2 + Explore.PLACE_SIGHT)
	# what the start would have handed over that the player never went to
	var given := PackedByteArray()
	given.resize(cw * ch)
	var spawn: Vector2i = w.map.spawn
	Explore._disc(given, cw, ch, spawn, Explore.HOME_SIGHT)
	var Pathing = Lazy.l(PATHING)
	var from: Vector2i = Explore._walkable_near(w, spawn)
	for p in w.map.places:
		if been.has(String(p.id)) or (p.area as Rect2i).has_point(spawn):
			continue
		var a: Rect2i = p.area
		var c: Vector2i = a.position + a.size / 2
		Explore._disc(given, cw, ch, c, maxi(a.size.x, a.size.y) / 2 + Explore.PLACE_SIGHT)
		var to: Vector2i = Explore._walkable_near(w, c)
		if from.x < 0 or to.x < 0:
			continue
		var route: Array = Pathing.find(w.map, from, to)
		for i in range(0, route.size(), 3):
			Explore._disc(given, cw, ch, route[i], Explore.ROAD_SIGHT)
	var n := 0
	for i in b.size():
		if b[i] != 0 and given[i] != 0 and known[i] == 0:
			b[i] = 0
			n += 1
	if n > 0:
		home.ai["seen"] = Explore.encode(b, cw, ch)
	return n
