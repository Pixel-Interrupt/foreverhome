extends RefCounted
## The bigger map (0.56; playtest: "about 4x the land area of today's 384x320, with about 12
## villages in all"; "new worlds get a map generated from the world's seed, stored in the save,
## so every new world differs").
##
## A map made from a seed: the same seed makes the same map on the same build, and a world keeps
## the map it was made with in its save (`World.map_made`, the save form below), so a later build
## that makes maps differently never moves a world's tiles. The hand-made map
## (data/maps/slice_region) grew by the same rules (`grow`): its old 384 x 320 block kept tile for
## tile, new land made east and south of it, drawn once by tools/make_map056.gd and committed.
##
## The shape (config `mapgen`, data/config/mapgen.json), in the order it is laid down, each part
## after the hand-made map's own:
##  - the ground: woods and open country by a slow noise (`bias`), trees where the wood's own
##    noise and the bias pass 0.78 (make_slice_map's rule), meadow by a third noise, the odd
##    lone rock; deep forest `edge_band` tiles in from the edge; grown, the old block's straight
##    edge strip frays out into the new land as Slice 7's did;
##  - rock hills (a solid heart, broken edges), high meadow round them (the feral goats' and
##    sheep's ground: meadow beside rock), two or three ore outcrops at each one's foot;
##  - meres with frayed shores, reeds all round and reed beds on one side;
##  - rivers two tiles wide with reeds on their banks and a ford every `ford_every` tiles; grown,
##    every stream that ran off the old map's south edge runs on to the new one;
##  - the first village (place id "homestead": where a new life begins; 0.97 a village of a drawn
##    kind like the rest, sited anywhere its kind suits), the hermitage (a hut in a clearing deep
##    in woods, its hermit the magic teacher) and `villages` villages at least `apart` apart, each
##    the kind (`kinds`) its land suits best, the kinds kept varied: a green, open ground about
##    it, a copse if there is little wood;
##  - berry thickets at the forest's edges;
##  - roads (a route grid over the land, open ground cheap, woods dearer, water dearest: where a
##    road crosses it, a ford) joining the villages as a tree with a few loops, and out to the
##    east and south gates on the edge; grown, they join the old map's east road and south track;
##  - ruins in the wilds, each kind where it belongs (a cave by rock, a mill by water, a lodge in
##    the woods), only where someone could walk to them;
##  - each place's buildings, people, bonds, regard, stores and animals, as map.json has them.
## Its chance is its own (a RandomNumberGenerator seeded from the world's seed), never
## `world.rng`: making a map moves no draw of the world's.

const Siting := preload("res://sim/systems/siting.gd")
const VERSION := 1
const ID_PREFIX := "made1_"
const FORM := "z1"
const Tongues := preload("res://sim/systems/tongues.gd")   # 0.93
const Villages := preload("res://sim/systems/villages.gd")
const Silver := preload("res://sim/systems/silver.gd")   # 0.97: silver veins on a made map

static var _made := {}
static var verbose := false   # tools: each part's time printed as it is made   # the last map made: id -> {meta, rows} (the new-world screen and World.found make it once)


## 0.92: what every made map must have someone to teach: "skill:<id>" for each skill only a
## teacher opens (`taught_gated`), "plan:<id>" for the planned buildings that alone give a station
## such a skill's work wants (the forge). Worked out once per definitions.
static func core_needs(defs) -> Array:
	return Gen.core_needs(defs)


static func cfg(defs) -> Dictionary:
	return defs.config.get("mapgen", {})


static func map_id_for(p_seed: int) -> String:
	return "%s%d" % [ID_PREFIX, p_seed]


## A whole map for a new world: {meta, rows}. Kept for the seed last asked (the screen shows its
## places before the world is founded on it).
static var _making := Mutex.new()   # (the new-world screen makes it on one worker, Begin may found on another)

## 0.79 (systems/atlas.gd): `wishes` [{name, kind, folk?, food?}] are the villages a summarised map
## promised (the far places' form): each wish takes the chosen village site its kind's land suits
## best, in order, with that name and kind (a mapgen kind id), `folk` people (huts for them) and
## its food `food` times the usual. None (every map before 0.79, and a new world's own): as before.
static func make(defs, p_seed: int, wishes: Array = []) -> Dictionary:
	_making.lock()
	var src: Dictionary = _make(defs, p_seed, wishes)
	_making.unlock()
	return src


static func _make(defs, p_seed: int, wishes: Array = []) -> Dictionary:
	var id := map_id_for(p_seed)
	if wishes.is_empty() and _made.has(id):
		return _made[id]
	var c := cfg(defs)
	var gen := Gen.new(defs, p_seed, int(c.size[0]), int(c.size[1]), {}, [])
	gen.verbose = verbose
	gen.wishes = wishes
	for wsh in wishes:
		gen.labels[String(wsh.get("name", "")).to_lower()] = true
	var src: Dictionary = gen.run()
	src.meta = _whole(src.meta)   # (as a save will read it back: the config's levels and counts whole)
	src.meta["id"] = id if wishes.is_empty() else id + "_w"   # (0.79: a map built to a summary is its own map: the caches keyed by map id never mix the two)
	if wishes.is_empty():
		_made = {id: src}
	return src


## The hand-made map grown (tools/make_map056.gd): `base` ({meta, rows}) kept tile for tile at the
## top left of a `w` x `h` map. Returns {rows, meta}: meta holds only what is new (places,
## structures, people, bonds, opinions, stores, livestock) and the gates where they now are.
## `avoid` is names not to give anyone.
static func grow(defs, p_seed: int, base: Dictionary, w: int, h: int, avoid: Array) -> Dictionary:
	var gen := Gen.new(defs, p_seed, w, h, base, avoid)
	gen.verbose = verbose
	var src: Dictionary = gen.run()
	src.meta = _whole(src.meta)
	return src


# --- the save form ---------------------------------------------------------------------------

## What a world on a made map saves: the map whole (it is never made again on load).
static func save_form(src: Dictionary, p_seed: int) -> Dictionary:
	return {"v": VERSION, "seed": str(p_seed), "size": [int(src.meta.size[0]), int(src.meta.size[1])],
			"terrain": terrain_form(src.rows), "meta": src.meta}


## The save form's terrain: the rows, deflated (0.97: also Mint.stamp_made's, an older map's silver laid).
static func terrain_form(rows: PackedStringArray) -> String:
	var raw := "\n".join(rows).to_ascii_buffer()
	return "%s:%d:%s" % [FORM, raw.size(), Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_DEFLATE))]


## {src: {meta, rows}, made: the save form as it will be saved again} from a save's `map.made`,
## or {error}.
static func from_save(defs, made: Dictionary) -> Dictionary:
	var bits := String(made.get("terrain", "")).split(":")
	if bits.size() != 3 or bits[0] != FORM:
		return {"error": "its terrain isn't in a form this version reads"}
	var n := int(bits[1])
	var raw: PackedByteArray = Marshalls.base64_to_raw(bits[2]).decompress(n, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != n:
		return {"error": "its terrain is damaged"}
	var rows := raw.get_string_from_ascii().split("\n")
	if not made.get("meta") is Dictionary or not made.meta.get("size") is Array or made.meta.size.size() != 2:
		return {"error": "it has no layout"}
	var whole: Dictionary = _whole(made)   # (the form kept for the next save: as it was made, whole numbers whole)
	var meta: Dictionary = whole.meta
	var w := int(meta.size[0])
	var h := int(meta.size[1])
	if rows.size() != h:
		return {"error": "it has %d rows, not %d" % [rows.size(), h]}
	var chars := {}
	for id in defs.ids("terrain"):
		chars[String(defs.get_def("terrain", id).char)] = true
	for y in h:
		if rows[y].length() != w:
			return {"error": "row %d is %d tiles, not %d" % [y, rows[y].length(), w]}
	for ch in _chars_in(raw):
		if not chars.has(ch):
			return {"error": "it has ground (\"%s\") this version doesn't know" % ch}
	return {"src": {"meta": meta, "rows": rows}, "made": whole}


static func _chars_in(raw: PackedByteArray) -> Array:
	var seen := PackedByteArray()
	seen.resize(256)
	for b in raw:
		seen[b] = 1
	var out := []
	for i in 256:
		if seen[i] != 0 and i != 10:
			out.append(String.chr(i))
	return out


## JSON reads every number as a float: the layout's whole numbers come back whole (positions,
## sizes, levels, ages), as data/maps' map.json would have them through the loader.
static func _whole(v):
	if v is float and v == floorf(v) and absf(v) < 9.0e15:
		return int(v)
	if v is Array:
		return v.map(_whole)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _whole(v[k])
		return out
	return v


# --- the maker -------------------------------------------------------------------------------

class Gen extends RefCounted:
	static var _core := []
	static var _core_defs = null

	static func core_needs(defs) -> Array:
		if _core_defs == defs:
			return _core
		var skills := []
		for sid in defs.ids("skills"):
			if bool(defs.get_def("skills", sid).get("taught_gated", false)):
				skills.append(String(sid))
		var res := []
		for sid in skills:
			res.append("skill:" + sid)
		var stations := {}
		for pid in defs.ids("processes"):
			var pd: Dictionary = defs.get_def("processes", pid)
			if skills.has(String(pd.get("skill", ""))):
				var stn := String(pd.get("requires", {}).get("station", ""))
				if stn != "":
					stations[stn] = true
		for stn in stations:
			var free := false
			var planned := []
			for sid in defs.ids("structures"):
				var sd: Dictionary = defs.get_def("structures", sid)
				if not sd.get("station_tags", []).has(stn):
					continue
				if sd.get("build", {}).get("plan", false):
					if not bool(sd.build.get("rare", false)):   # 0.97: the mint's plan is meant to be hard to come by
						planned.append(String(sid))
				else:
					free = true
			if not free:
				for pn in planned:
					res.append("plan:" + pn)
		_core = res
		_core_defs = defs
		return res

	const GRASS := 46    # "."
	const MEADOW := 44   # ","
	const TREE := 84     # "T"
	const BERRY := 98    # "b"
	const REED := 114    # "r"
	const WATER := 126   # "~"
	const FORD := 61     # "="
	const PATH := 35     # "#"
	const ROCK := 94     # "^"
	const ORE := 37      # "%"
	const GREEN := 95    # "_"
	const FLOOR := 102   # "f" (0.95: forest floor, under a woods village's forest paths)
	const VILLAGE_AREA := Vector2i(31, 23)
	const HERMIT_AREA := 13
	const TRAITS := ["bold", "steady", "caring", "curious", "ambitious", "timid", "lazy"]
	const OPPOSITE := {"bold": "timid", "timid": "bold", "ambitious": "lazy", "lazy": "ambitious"}

	var defs
	var c: Dictionary
	var r := RandomNumberGenerator.new()
	var seed_v := 0
	const OAK_MASTER_CHANCE := 0.5   # 0.99 (new_map_oak_teacher): an Oaksinging teacher who is a master of it
	const OAK_MASTER_LEVEL := 6      # (the Oaksung Glaive's level: their role then holds it and the longbow)
	## 1.3 (skill_pace; the designer: "I'm already higher level smithing than the highest level smith in
	## an already established village"): on a made map a villager's skills grow with their years, the
	## kind's level x (1 + (age - 18) / AGE_LEVELS): a head of 38 at 3.5 times it (smithing 6 -> 21), of
	## 58 at 6 times (36). No draw (the map's draws are as before); the grown map keeps its old rule.
	const AGE_LEVELS := 8.0
	var w := 0
	var h := 0
	var g := PackedByteArray()      # a terrain character a tile
	var used := PackedByteArray()   # 1 under a structure laid out
	var woods_ways := []            # 0.95: lane tiles of woods-look villages (forest paths on forest floor at the end)
	var _woods_lane := false
	var ring_holes := 0             # 0.94: a guard ring's stretches left open besides its gate (for checks)
	var ring_gates := []            # 0.94: each ring's gate tiles
	var lw := 0                     # the kept block (the hand-made map grown): x < lw and y < lh
	var lh := 0
	var base: Dictionary = {}
	var band := 7
	var f_bias := PackedByteArray()
	var f_wa := PackedByteArray()
	var f_wb := PackedByteArray()
	var f_fine := PackedByteArray()
	var f_mead := PackedByteArray()
	var f_rock := PackedByteArray()
	var f_reed := PackedByteArray()
	var f_fray := PackedByteArray()
	var hills := []      # [cx, cy, rx, ry]
	var meres := []      # [cx, cy, rx, ry]
	var places := []     # {id, label, kind, at: Vector2i, area: Rect2i}
	var old_places := [] # the base's: {at, area}
	var names := {}      # lower-case names taken
	var labels := {}     # place labels taken (lower case)
	var ids := {}        # ids taken (people and places)
	var reach := PackedByteArray()
	var spawn := Vector2i(-1, -1)
	var wishes: Array = []   # 0.79: [{name, kind, folk?, food?}] (make)
	var out := {"structures": [], "places": [], "people": [], "bonds": [], "opinions": [], "stores": [], "livestock": [], "gates": []}
	var timing := {}

	func _init(p_defs, p_seed: int, p_w: int, p_h: int, p_base: Dictionary, avoid: Array) -> void:
		defs = p_defs
		c = p_defs.config.get("mapgen", {})
		seed_v = p_seed
		r.seed = hash("foreverhome mapgen %d %d" % [1, p_seed])
		w = p_w
		h = p_h
		band = int(c.get("edge_band", 7))
		base = p_base
		g.resize(w * h)
		used.resize(w * h)
		for n in avoid:
			names[String(n).to_lower()] = true
		if not base.is_empty():
			var bm: Dictionary = base.meta
			lw = int(bm.size[0])
			lh = int(bm.size[1])
			var rows: PackedStringArray = base.rows
			for y in lh:
				var bytes := rows[y].to_ascii_buffer()
				for x in lw:
					g[y * w + x] = bytes[x]
			for p in bm.places:
				var a: Array = p.area
				var ar := Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
				old_places.append({"at": ar.get_center(), "area": ar})
				labels[String(p.label).to_lower()] = true
				ids[String(p.id)] = true
			for mp in bm.get("people", []):
				names[String(mp.name).to_lower()] = true
				ids[String(mp.id)] = true
			for s in bm.structures:
				var fp: Array = defs.get_def("structures", String(s.type)).footprint
				_mark_used(Vector2i(int(s.pos[0]), int(s.pos[1])), Vector2i(int(fp[0]), int(fp[1])))
			spawn = Vector2i(int(bm.spawn[0]), int(bm.spawn[1]))

	func run() -> Dictionary:
		var t := Time.get_ticks_usec()
		_fields()
		_lap("fields", t)
		t = Time.get_ticks_usec()
		_ground()
		_lap("ground", t)
		t = Time.get_ticks_usec()
		_hills()
		_meres()
		_rivers()
		if lw == 0:   # 0.84 (boats): a made map only (the grown map is committed, tile for tile)
			_join_waters()
		_lap("hills, meres, rivers", t)
		t = Time.get_ticks_usec()
		_sites()
		_lap("sites", t)
		t = Time.get_ticks_usec()
		_thickets()
		_lap("thickets", t)
		t = Time.get_ticks_usec()
		_roads()
		_lap("roads", t)
		t = Time.get_ticks_usec()
		_reach()
		_lap("reach", t)
		t = Time.get_ticks_usec()
		_ruins()
		_layout()
		_forest_paths()
		_lap("layout", t)
		var silver := []   # 0.97: a made map's silver veins, last, so nothing else on it moves (the grown map is committed: none)
		if lw == 0:
			silver = Silver.sites(defs, g, w, h, out.places, seed_v)
			Silver.lay(g, w, silver)
		var rows := PackedStringArray()
		for y in h:
			rows.append(g.slice(y * w, (y + 1) * w).get_string_from_ascii())
		var meta := {"id": "", "label": "The land", "notes": "Made from the world's seed by sim/systems/mapgen.gd (version %d)." % 1,
				"size": [w, h], "spawn": [spawn.x, spawn.y]}
		for k in out:
			meta[k] = out[k]
		meta["passers_by"] = _passers()
		if lw == 0:
			meta["silver"] = silver
		var kinds := {}   # 0.79: each village's kind, for the atlas's summary (not in the meta: a save's map is as before)
		for pl in places:
			if pl.kind is Dictionary:
				kinds[String(pl.id)] = String(pl.kind.id)
		return {"meta": meta, "rows": rows, "timing": timing, "kinds": kinds}

	var verbose := false

	## 0.95: the woods villages' lanes still lying as laid (village ground) become forest floor with
	## a forest path over it (`out.forest_paths`, tile indices; World.found lays them: Paths.lay_map).
	func _forest_paths() -> void:
		var tiles := []
		for i in woods_ways:
			if g[i] == GREEN and used[i] == 0:
				g[i] = FLOOR
				tiles.append(i)
		if not tiles.is_empty():
			out["forest_paths"] = tiles

	func _lap(what: String, t: int) -> void:
		timing[what] = (Time.get_ticks_usec() - t) / 1000.0
		if verbose:
			print("mapgen %s %.0f ms" % [what, timing[what]])

	# --- helpers -----------------------------------------------------------------------------

	func ok_at(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < w and y < h and not (x < lw and y < lh)

	func at(x: int, y: int) -> int:
		return g[y * w + x]

	func put(x: int, y: int, ch: int) -> void:
		if ok_at(x, y):
			g[y * w + x] = ch

	func _mark_used(pos: Vector2i, fp: Vector2i) -> void:
		for dy in fp.y:
			for dx in fp.x:
				var x := pos.x + dx
				var y := pos.y + dy
				if x >= 0 and y >= 0 and x < w and y < h:
					used[y * w + x] = 1

	## A box (the kept block grown by `margin` counts as taken) wholly in the new land.
	func box_free(b: Rect2i, margin := 0) -> bool:
		if b.position.x < 0 or b.position.y < 0 or b.end.x > w or b.end.y > h:
			return false
		if lw > 0 and b.intersects(Rect2i(0, 0, lw + margin, lh + margin)):
			return false
		return true

	func _field(cell: float, smooth := true) -> PackedByteArray:
		var nx := int(ceil(w / cell)) + 2
		var ny := int(ceil(h / cell)) + 2
		var a := PackedByteArray()
		a.resize(nx * ny)
		for i in a.size():
			a[i] = r.randi() % 256
		var img := Image.create_from_data(nx, ny, false, Image.FORMAT_L8, a)
		var tw := int(nx * cell)
		var th := int(ny * cell)
		if smooth and cell >= 8.0:
			# (speed) cubic to a quarter of the size, then straight lines between: cubic's shape
			# at a seventh of its cost; below four tiles the difference doesn't show
			img.resize(tw / 4 + 1, th / 4 + 1, Image.INTERPOLATE_CUBIC)
		img.resize(tw, th, Image.INTERPOLATE_BILINEAR)
		img.crop(w, h)
		return img.get_data()

	func _fields() -> void:
		f_bias = _field(84.0)
		f_wa = _field(22.0)
		f_wb = _field(8.8)
		f_fine = _field(3.7, false)
		f_mead = _field(18.0)
		f_rock = _field(9.0)
		f_reed = _field(4.0, false)
		f_fray = _field(13.0)

	# --- the ground --------------------------------------------------------------------------

	## (speed) whole numbers in tenths of the noise's 255: a tree where 6a + 3b + c (0..2550)
	## and the bias pass 1989 (0.78, make_slice_map's line); the bias read from a table.
	var thicket_at := PackedInt32Array()   # trees whose fine noise could make them a thicket

	func _ground() -> void:
		var bias := PackedInt32Array()
		bias.resize(256)
		for b in 256:
			bias[b] = roundi(clampf((b - 96) * 0.0048, -0.3, 0.45) * 2550.0)
		var deep := roundi(0.6 * 2550.0)
		for y in h:
			var row := y * w
			var x0 := lw if y < lh else 0
			var row_edge := y < band or y >= h - band
			for x in range(x0, w):
				var i := row + x
				var edge := row_edge or x < band or x >= w - band
				var woods: int = deep if edge else bias[f_bias[i]]
				if lw > 0 and not edge:
					# the old block's edge strip frays out into the new land (as Slice 7's did)
					var d := x - lw if y < lh else (y - lh if x < lw else maxi(x - lw, y - lh))
					if d < 4 + 22 * f_fray[i] / 255:
						woods = deep
				var fine: int = f_fine[i]
				if 6 * f_wa[i] + 3 * f_wb[i] + fine + woods > 1989:
					g[i] = TREE
					if fine > 140:
						thicket_at.append(i)
				elif f_mead[i] > 176:
					g[i] = MEADOW
				elif f_rock[i] > 240 and not edge:
					g[i] = ROCK
				else:
					g[i] = GRASS

	func _count(n0: Array) -> int:
		return r.randi_range(int(n0[0]), int(n0[1]))

	## How many of a feature for this map: the whole map's count, by the share of it that is new.
	func _scaled(n0: Array) -> int:
		var share := 1.0 - float(lw * lh) / float(w * h)
		return roundi(_count(n0) * share)

	## A spot for a feature of radius (rx, ry): `margin` from the edge, clear of the kept block and
	## of the features already laid (`others`, by their radii), or (-1, -1).
	func _feature_spot(rx: int, ry: int, margin: int, others: Array) -> Vector2i:
		for _try in 200:
			var p := Vector2i(r.randi_range(margin + rx, w - 1 - margin - rx), r.randi_range(margin + ry, h - 1 - margin - ry))
			if not box_free(Rect2i(p.x - rx - 20, p.y - ry - 20, 2 * rx + 41, 2 * ry + 41), 0):
				continue
			var ok := true
			for o in others:
				if Vector2(p - Vector2i(o[0], o[1])).length() < (rx + ry) * 0.5 + (o[2] + o[3]) * 0.5 + 40:
					ok = false
					break
			if ok:
				for op in old_places:
					if Vector2(p - op.at).length() < rx + 60:
						ok = false
						break
			if ok:
				return p
		return Vector2i(-1, -1)

	func _hills() -> void:
		for k in _scaled(c.get("hills", [4, 6])):
			var rx := r.randi_range(16, 28)
			var ry := r.randi_range(10, 18)
			var p := _feature_spot(rx, ry, 30, hills + meres)
			if p.x < 0:
				continue
			hills.append([p.x, p.y, rx, ry])
			for y in range(p.y - ry * 2, p.y + ry * 2 + 1):
				for x in range(p.x - rx * 2, p.x + rx * 2 + 1):
					if not ok_at(x, y):
						continue
					var dx := float(x - p.x) / rx
					var dy := float(y - p.y) / ry
					var d := dx * dx + dy * dy
					var i := y * w + x
					if d <= 1.0 and f_rock[i] / 255.0 + 0.7 * (1.0 - d) > 0.66:
						g[i] = ROCK
					elif d > 1.0 and d <= 2.6 and g[i] in [GRASS, TREE] and f_mead[i] > 90:
						g[i] = MEADOW   # high meadow round the rock
			# ore at the hill's foot
			var a0 := r.randf() * TAU
			var n_ore := r.randi_range(2, 3)
			for j in n_ore:
				var a := a0 + TAU * j / n_ore + r.randf_range(-0.4, 0.4)
				var oc := Vector2i(roundi(p.x + cos(a) * rx * 1.25), roundi(p.y + sin(a) * ry * 1.25))
				_outcrop(oc, 5, 4)

	func _outcrop(oc: Vector2i, rx: int, ry: int) -> void:
		var n := 0
		for y in range(oc.y - ry, oc.y + ry + 1):
			for x in range(oc.x - rx, oc.x + rx + 1):
				if not ok_at(x, y) or x < band or y < band or x >= w - band or y >= h - band:
					continue
				var d := pow(float(x - oc.x) / rx, 2) + pow(float(y - oc.y) / ry, 2)
				if d <= 1.0 and f_rock[y * w + x] / 255.0 + 0.5 * (1.0 - d) > 0.62:
					g[y * w + x] = ORE
					n += 1
		if n < 12:
			for y in range(oc.y - 2, oc.y + 3):
				for x in range(oc.x - 2, oc.x + 3):
					if ok_at(x, y):
						g[y * w + x] = ORE

	func _meres() -> void:
		for k in _scaled(c.get("meres", [3, 5])):
			var rx := r.randi_range(13, 24)
			var ry := r.randi_range(9, 16)
			var p := _feature_spot(rx, ry, 34, hills + meres)
			if p.x < 0:
				continue
			meres.append([p.x, p.y, rx, ry])
			var side := Vector2.from_angle(r.randf() * TAU)
			for y in range(p.y - ry * 2, p.y + ry * 2 + 1):
				for x in range(p.x - rx * 2, p.x + rx * 2 + 1):
					if not ok_at(x, y):
						continue
					var i := y * w + x
					var dx := float(x - p.x) / rx
					var dy := float(y - p.y) / ry
					var d := dx * dx + dy * dy + 0.35 * (f_fray[i] / 255.0 - 0.5)
					if d <= 1.0:
						g[i] = WATER
					elif d <= 1.3 and f_reed[i] > 76:
						g[i] = REED
					elif d <= 1.9 and Vector2(dx, dy).dot(side) > 0.2 and f_reed[i] > 107:
						g[i] = REED

	## A river two tiles wide, down (`south`) or across, from `start` (its first row or column) to
	## the map's edge, meandering about a line that drifts toward `to` (its last x or y).
	func _river(start: float, from: int, to_at: float, south: bool) -> void:
		var a0 := r.randf_range(18.0, 36.0)
		var p0 := r.randf_range(95.0, 150.0)
		var a1 := r.randf_range(4.0, 7.0)
		var p1 := r.randf_range(19.0, 27.0)
		var a2 := r.randf_range(1.5, 2.5)
		var p2 := r.randf_range(7.5, 10.0)
		var ph0 := r.randf() * TAU
		var ph1 := r.randf() * TAU
		var ph2 := r.randf() * TAU
		var length := (h if south else w) - from
		var fe: Array = c.get("ford_every", [45, 80])
		var next_ford := from + r.randi_range(int(fe[0]), int(fe[1]))
		var base0 := a0 * sin(from / p0 + ph0) + a1 * sin(from / p1 + ph1) + a2 * sin(from / p2 + ph2)
		for t in range(from, h if south else w):
			var share := float(t - from) / maxf(1.0, length)
			var cx := start + (to_at - start) * share + a0 * sin(t / p0 + ph0) + a1 * sin(t / p1 + ph1) + a2 * sin(t / p2 + ph2) - base0 * (1.0 - share)
			var ci := int(cx)
			var ford := t == next_ford
			if ford:
				next_ford += r.randi_range(int(fe[0]), int(fe[1]))
			for k in [ci - 1, ci]:
				var x: int = k if south else t
				var y: int = t if south else k
				if ok_at(x, y):
					g[y * w + x] = FORD if ford else WATER
			for k in [ci - 2, ci + 1]:
				var x: int = k if south else t
				var y: int = t if south else k
				if ok_at(x, y) and g[y * w + x] != WATER and g[y * w + x] != FORD and f_reed[y * w + x] > 127:
					g[y * w + x] = REED

	func _rivers() -> void:
		var starts := []   # [down, where]: the rivers' starting rows or columns
		if lw > 0:
			# every stream that ran off the old map's south edge runs on (its middle, the same wander)
			var x := 0
			while x < lw:
				if at(x, lh - 1) == WATER:
					var x0 := x
					while x < lw and at(x, lh - 1) == WATER:
						x += 1
					var mid := (x0 + x) / 2.0 + 0.5
					_river(mid, lh, clampf(mid + r.randf_range(-60.0, 60.0), 40.0, w - 40.0), true)
					starts.append([true, mid])
				x += 1
			for y in lh:
				if at(lw - 1, y) == WATER:
					_river(y + 1.0, lw, clampf(y + r.randf_range(-40.0, 40.0), 40.0, h - 40.0), false)
		var n := _scaled(c.get("rivers", [2, 3])) if lw > 0 else _count(c.get("rivers", [2, 3]))
		var first_south := r.randf() < 0.5
		for k in n:
			var south := first_south if k % 2 == 0 else not first_south
			var lo := (lw + 40) if (lw > 0 and south) else 40
			var span := w if south else h
			if lw > 0 and not south:
				lo = lh + 40
			if lo >= span - 40:
				continue
			var s0 := float(r.randi_range(lo, span - 40))
			for _try in 12:   # (two rivers side by side read as one wide one: kept apart)
				if not starts.any(func(st): return st[0] == south and absf(float(st[1]) - s0) < 110.0):
					break
				s0 = float(r.randi_range(lo, span - 40))
			starts.append([south, s0])
			_river(s0, 0, clampf(s0 + r.randf_range(-80.0, 80.0), lo, span - 40.0), south)
		# an outflow from some meres to the nearer of the south and east edges
		for m in meres:
			if r.randf() < 0.5:
				var south: bool = (h - int(m[1])) < (w - int(m[0]))
				_river(float(m[0] if south else m[1]), m[1] if south else m[0], float(m[0] if south else m[1]) + r.randf_range(-50.0, 50.0), south)

	# --- 0.84 (boats): one water ---------------------------------------------------------------
	## The designer: "mapgen should make waterways contiguous so you can sail across a map". The
	## rivers run edge to edge and cross one another, but a mere with no outflow, a mere's outflow
	## that meets no river, and a river broken where its meander jumped two tiles (corner to corner
	## only: no boat cuts a corner) were waters of their own. Each body of water a boat could sail on
	## (open water and the reeds and fords about it, joined side to side) with `JOIN_LEAST` tiles of
	## open water or more, not the largest (the one the rivers make, which reaches the map's edges),
	## is joined to it by a channel: two tiles wide like a river, dug from its nearest tile to the
	## largest along the steepest way down a walk's distance from it (round rock and ore where there
	## is a way round), reeds on its banks where the reed noise has them. Its chance is its own
	## (`jr`, seeded from the map's), so the rest of the map draws as it did.
	const JOIN_LEAST := 40
	const JOIN_CELL := 4

	func _wet(ch: int) -> bool:
		return ch == WATER or ch == REED or ch == FORD

	func _join_waters() -> void:
		var t0 := Time.get_ticks_usec()
		var n := w * h
		var comp := PackedInt32Array()
		comp.resize(n)
		comp.fill(-1)
		var opens := PackedInt32Array()   # open water tiles a body
		var starts := PackedInt32Array()  # where each body's tiles begin in `tiles`
		var tiles := PackedInt32Array()   # every body's tiles, body by body
		for i in n:
			var ch := g[i]
			if (ch != WATER and ch != REED and ch != FORD) or comp[i] >= 0:
				continue
			var id := opens.size()
			comp[i] = id
			starts.append(tiles.size())
			tiles.append(i)
			var at := tiles.size() - 1
			var o := 0
			while at < tiles.size():
				var j: int = tiles[at]
				at += 1
				if g[j] == WATER:
					o += 1
				var x := j % w
				for k in [j - w, j + w, j - 1 if x > 0 else -1, j + 1 if x < w - 1 else -1]:
					if k >= 0 and k < n and comp[k] < 0 and _wet(g[k]):
						comp[k] = id
						tiles.append(k)
			opens.append(o)
		starts.append(tiles.size())
		var main := -1
		for id in opens.size():
			if main < 0 or opens[id] > opens[main]:
				main = id
		if verbose:
			print("joins: %d bodies labelled in %d ms" % [opens.size(), (Time.get_ticks_usec() - t0) / 1000])
		if main < 0:
			return
		# The way to the main water is found on a coarse grid (JOIN_CELL tiles a cell: a search over
		# the whole map's tiles was a second and more), round the hills' rock; then dug tile by tile.
		var cw := ceili(float(w) / JOIN_CELL)
		var chh := ceili(float(h) / JOIN_CELL)
		var cn := cw * chh
		var c_main := PackedInt32Array()   # a linked water tile in the cell (+1), else 0
		c_main.resize(cn)
		for t in range(starts[main], starts[main + 1]):
			var i: int = tiles[t]
			var c := (i / w / JOIN_CELL) * cw + (i % w) / JOIN_CELL
			if c_main[c] == 0:
				c_main[c] = i + 1
		var c_hard := PackedByteArray()
		c_hard.resize(cn)
		for hl in hills:
			for cy in range(maxi(0, (int(hl[1]) - int(hl[3])) / JOIN_CELL), mini(chh, (int(hl[1]) + int(hl[3])) / JOIN_CELL + 1)):
				for cx in range(maxi(0, (int(hl[0]) - int(hl[2])) / JOIN_CELL), mini(cw, (int(hl[0]) + int(hl[2])) / JOIN_CELL + 1)):
					var dx := (cx * JOIN_CELL + JOIN_CELL / 2.0 - float(hl[0])) / float(hl[2])
					var dy := (cy * JOIN_CELL + JOIN_CELL / 2.0 - float(hl[1])) / float(hl[3])
					if dx * dx + dy * dy <= 1.0:
						c_hard[cy * cw + cx] = 1
		var seen := PackedInt32Array()
		seen.resize(cn)
		var prev := PackedInt32Array()
		prev.resize(cn)
		var from_tile := PackedInt32Array()   # a tile of the body in each of its cells (+1)
		from_tile.resize(cn)
		var q := PackedInt32Array()
		var jr := RandomNumberGenerator.new()
		jr.seed = hash("foreverhome mapgen joins %d" % seed_v)
		for id in opens.size():
			if id == main or opens[id] < JOIN_LEAST:
				continue
			var stamp := id + 1
			q.resize(0)
			var hit := -1
			for t in range(starts[id], starts[id + 1]):
				var i: int = tiles[t]
				var c := (i / w / JOIN_CELL) * cw + (i % w) / JOIN_CELL
				if seen[c] != stamp:
					seen[c] = stamp
					prev[c] = -1
					from_tile[c] = i + 1
					q.append(c)
					if c_main[c] > 0 and hit < 0:
						hit = c
			var head := 0
			while head < q.size() and hit < 0:
				var c: int = q[head]
				head += 1
				var cx := c % cw
				var ways := [c - cw, c + cw, c - 1 if cx > 0 else -1, c + 1 if cx < cw - 1 else -1]
				var r0 := jr.randi_range(0, 3)   # (each cell's ways in its own order: the channel wanders)
				for m in 4:
					var k: int = ways[(r0 + m) % 4]
					if k < 0 or k >= cn or seen[k] == stamp or c_hard[k] == 1:
						continue
					seen[k] = stamp
					prev[k] = c
					if c_main[k] > 0:
						hit = k
						break
					q.append(k)
			if hit < 0:
				continue
			# the cells back from the main water to the body, then dug from the body's tile through
			# each cell's middle to the main water's tile
			var cells := []
			var c := hit
			while c >= 0:
				cells.push_front(c)
				c = prev[c]
			var at := int(from_tile[cells[0]]) - 1
			var aims := []
			for k in range(1, cells.size() - 1):
				aims.append(Vector2i((cells[k] % cw) * JOIN_CELL + JOIN_CELL / 2, (cells[k] / cw) * JOIN_CELL + JOIN_CELL / 2))
			var end_t := int(c_main[hit]) - 1
			var p := Vector2i(at % w, at / w)
			var last := Vector2i(end_t % w, end_t / w)
			# a river's wander: the way through the cells swung to either side and back, most in the
			# middle, none at the ends
			var length := Vector2(last - p).length()
			var across := Vector2(-(last - p).y, (last - p).x).normalized() if length > 0.0 else Vector2.ZERO
			var amp := clampf(length / 7.0, 3.0, 22.0)
			var per := jr.randf_range(110.0, 170.0)
			var ph := jr.randf() * TAU
			var per1 := jr.randf_range(24.0, 32.0)
			var ph1 := jr.randf() * TAU
			for k in aims.size():
				var u := float(k + 1) / float(aims.size() + 1)
				var off := across * sin(PI * u) * (amp * sin(TAU * u * length / per + ph) + 2.5 * sin(TAU * u * length / per1 + ph1))
				aims[k] = Vector2i(clampi(roundi(aims[k].x + off.x), 1, w - 2), clampi(roundi(aims[k].y + off.y), 1, h - 2))
			aims.append(last)
			var side := jr.randi_range(0, 1)
			for aim: Vector2i in aims:
				while p != aim:
					var ddx := aim.x - p.x
					var ddy := aim.y - p.y
					var step := Vector2i(signi(ddx), 0) if jr.randi_range(1, absi(ddx) + absi(ddy)) <= absi(ddx) else Vector2i(0, signi(ddy))
					p += step
					var i := p.y * w + p.x
					if comp[i] >= 0 and c_main[(p.y / JOIN_CELL) * cw + p.x / JOIN_CELL] > 0 and comp[i] == main:
						break   # (in the main water already)
					_dig(i, step.x + step.y * w, side)
				if comp[p.y * w + p.x] == main:
					break
			for k in cells:   # (dug: what is joined is main water now, for the bodies after)
				if c_main[k] == 0:
					c_main[k] = int(from_tile[cells[0]])
			for t in range(starts[id], starts[id + 1]):
				comp[tiles[t]] = main
		if verbose:
			print("joins: done in %d ms" % ((Time.get_ticks_usec() - t0) / 1000))

	## A channel's tile at `i`, two wide (the second on the `side` square to its way `step`), its
	## banks reeds where the reed noise has them.
	func _dig(i: int, step: int, side: int) -> void:
		var x := i % w
		var y := i / w
		var across := Vector2i(1, 0) if absi(step) == w else Vector2i(0, 1)
		var o := across * (1 if side == 1 else -1)
		for p: Vector2i in [Vector2i(x, y), Vector2i(x, y) + o]:
			if ok_at(p.x, p.y) and g[p.y * w + p.x] != FORD:
				g[p.y * w + p.x] = WATER
		for p: Vector2i in [Vector2i(x, y) - o, Vector2i(x, y) + o * 2]:
			if ok_at(p.x, p.y):
				var k := p.y * w + p.x
				if not _wet(g[k]) and g[k] != ROCK and g[k] != ORE and f_reed[k] > 127:
					g[k] = REED

	# --- the places --------------------------------------------------------------------------

	func _water_near(p: Vector2i, d: int) -> bool:
		for y in range(maxi(0, p.y - d), mini(h, p.y + d + 1), 2):
			for x in range(maxi(0, p.x - d), mini(w, p.x + d + 1), 2):
				var ch := g[y * w + x]
				if ch == WATER or ch == FORD:
					return true
		return false

	## Nothing in the way of a green of (rx, ry) at p: no water, rock or ore within 1.5 of it.
	func _clear_for(p: Vector2i, rx: int, ry: int) -> bool:
		for y in range(p.y - ry - ry / 2, p.y + ry + ry / 2 + 1):
			for x in range(p.x - rx - rx / 2, p.x + rx + rx / 2 + 1):
				if x < 0 or y < 0 or x >= w or y >= h:
					return false
				var dx := float(x - p.x) / rx
				var dy := float(y - p.y) / ry
				if dx * dx + dy * dy > 2.25:
					continue
				var ch := g[y * w + x]
				if ch == WATER or ch == FORD or ch == ROCK or ch == ORE or ch == REED or ch == PATH or (x < lw and y < lh):
					return false
		return true

	func _share(p: Vector2i, d: int, chars: Array) -> float:
		var n := 0
		var all := 0
		for y in range(maxi(0, p.y - d), mini(h, p.y + d + 1), 2):
			for x in range(maxi(0, p.x - d), mini(w, p.x + d + 1), 2):
				all += 1
				if g[y * w + x] in chars:
					n += 1
		return float(n) / maxi(1, all)

	func _shuffled(a: Array) -> Array:
		for i in range(a.size() - 1, 0, -1):
			var j := r.randi_range(0, i)
			var t = a[i]
			a[i] = a[j]
			a[j] = t
		return a

	func _sites() -> void:
		if lw == 0:
			_sites_made()   # 0.93: a kind first, then its site
		else:
			_sites_grown()   # (the grown map is committed tile for tile: its old rules kept)

	## The grown map's rule (0.56-0.92): sites by one fitness test, then each the kind its land leans to.
	func _sites_grown() -> void:
		var kinds: Array = c.get("kinds", [])
		# villages: on an 8-tile grid, the land shuffled, taken while far enough from all before
		var cands := []
		for y in range(48, h - 48, 8):
			for x in range(48, w - 48, 8):
				if box_free(Rect2i(x - 24, y - 18, 49, 37), 24):
					cands.append(Vector2i(x, y))
		cands = _shuffled(cands)
		var want := int(c.get("villages", 10))
		if lw > 0:
			want = roundi(want * (1.0 - float(lw * lh) / float(w * h)))
		var apart := float(c.get("apart", 120))
		var least := float(c.get("apart_least", 80))
		var chosen := []
		var fit := {}   # candidate -> whether the land there takes a village (it doesn't change while choosing)
		_blocks()
		while chosen.size() < want and apart >= least:
			for p: Vector2i in cands:
				if chosen.size() >= want:
					break
				if not _far_from_all(p, apart, chosen):
					continue
				if not fit.has(p):
					fit[p] = _block_near(p, 26, 1) and not _block_near(p, 12, 1) and not _block_near(p, 16, 2) \
							and _water_near(p, 26) and not _water_near(p, 15) and _clear_for(p, 15, 11)
				if fit[p]:
					chosen.append(p)
			apart -= 10.0
		var counts := {}
		var wished := _wished(chosen, kinds)   # 0.79: site -> the wish it takes
		for p: Vector2i in chosen:
			var wsh: Dictionary = wished.get(p, {})
			var kind := _kind_for(p, kinds, counts) if wsh.is_empty() else _wish_kind(wsh, kinds)
			counts[kind.id] = int(counts.get(kind.id, 0)) + 1
			# 0.93: a made map's village has a naming culture by its kind (a hash: no draw), and its
			# name in that culture's style; the grown map draws as it did (it is committed tile for tile).
			var tongue := ""
			if lw == 0:
				tongue = Tongues.guess(defs, String(wsh.name)) if not wsh.is_empty() else Tongues.for_kind(defs, String(kind.id), absi(hash([seed_v, p.x, p.y, "tongue"])))
			var label := _village_name(tongue if wsh.is_empty() else "")
			if not wsh.is_empty():
				label = String(wsh.name)
			var id := _id_of(label)
			var area := Rect2i(p - Vector2i(15, 11), VILLAGE_AREA)
			places.append({"id": id, "label": label, "kind": kind, "at": p, "area": area, "tongue": tongue})
			_green(p, r.randi_range(12, 15), r.randi_range(9, 11))
			if _share(p, 30, [TREE, BERRY]) < 0.06:
				_copse(p)
		if lw == 0:   # 0.92: a made map only (the grown map is committed, and has them all)
			_ensure_core(kinds, wished)
			_ensure_prosperous(kinds, wished)

	# --- 0.93: a kind first, then the best site for it ------------------------------------------

	## 0.93 (the designer: "village kind picks its site and layout style"): the kinds are drawn first
	## (by `weight`, kept varied: as the atlas draws a summary's), a far land's wishes being its kinds
	## already; the core teachers are made sure of among them (`_core_kinds`); then the pickiest kind
	## first (`Siting.picky`: needs before leanings), each takes the free candidate its `site` scores
	## best (Siting.score over the land within `within`), its needs met (`near`, `least`), the land
	## there open enough for a village's small green (`_base_fit`), `apart` from every village chosen
	## (brought down to `apart_least`, then the needs let go, as the land allows). Then 0.92's
	## guarantees, and each village's ground laid by its look (`_ground_look`).
	## 0.97 (the designer, 2026-12-21: the first place "becomes an ordinary village of a drawn kind"):
	## the first village's kind is drawn with the rest (any one of the draw, by the map's rng; a far
	## land's is its first wished village), and it takes the best site for its kind anywhere on the
	## land (`_home_site`; the designer: anywhere, not only the west), before the hermitage
	## (32-64 tiles off it) and the others; it is named, peopled, and laid out as any village.
	func _sites_made() -> void:
		var kinds: Array = c.get("kinds", [])
		var cands := []
		for y in range(48, h - 48, 8):
			for x in range(48, w - 48, 8):
				if box_free(Rect2i(x - 24, y - 18, 49, 37), 24):
					cands.append(Vector2i(x, y))
		cands = _shuffled(cands)   # (ties go by this order)
		var want := int(c.get("villages", 10))
		_blocks()
		_land_sums()
		var todo := []   # [{kind, wish}]: the first village's first
		if wishes.is_empty():
			for kd in _draw_kinds(kinds, want + 1):
				todo.append({"kind": kd, "wish": {}})
			# (which of the drawn kinds is the first village's, by the map's rng: the draw favours the
			# heavier kinds first, so the first drawn would lean to farmers; any one is as any village's)
			var pick := r.randi_range(0, want)
			var first: Dictionary = todo[pick]
			todo.remove_at(pick)
			todo.push_front(first)
			_core_kinds(todo, kinds)
		else:   # (0.97, the designer: a far land has only the villages it was said to have: the first is where a band comes in)
			for wsh: Dictionary in wishes:
				todo.append({"kind": _wish_kind(wsh, kinds), "wish": wsh})
		var fit := {}
		_home_site(todo[0].kind, cands, fit, todo[0].wish)
		_hermit_site()
		var keys := []
		for i in range(1, todo.size()):
			keys.append(-Siting.picky(todo[i].kind) * 1000 + i)
		keys.sort()
		var chosen := []
		var at_of := {}
		for key in keys:
			var i: int = posmod(key, 1000)
			var p := _site_for_kind(todo[i].kind, cands, chosen, fit)
			if p.x < 0:
				continue
			chosen.append(p)
			at_of[i] = p
		var wished := {}
		if not home_wish.is_empty():
			wished[places[0].at] = home_wish
		for i in range(1, todo.size()):
			if not at_of.has(i):
				continue
			var p: Vector2i = at_of[i]
			var wsh: Dictionary = todo[i].wish
			# 0.93 (names093 on vil093's siting): the village's naming culture by its kind (a hash: no
			# draw), its name in that culture's style; a wished village's culture by its name
			var tongue: String = Tongues.guess(defs, String(wsh.name)) if not wsh.is_empty() else Tongues.for_kind(defs, String(todo[i].kind.id), absi(hash([seed_v, p.x, p.y, "tongue"])))
			var label := _village_name(tongue) if wsh.is_empty() else String(wsh.name)
			var id := _id_of(label)
			places.append({"id": id, "label": label, "kind": todo[i].kind, "at": p, "area": Rect2i(p - Vector2i(15, 11), VILLAGE_AREA), "tongue": tongue})
			if not wsh.is_empty():
				wished[p] = wsh
		_ensure_core(kinds, wished)
		_ensure_prosperous(kinds, wished)
		for pl in places:
			if pl.kind is Dictionary:
				_ground_look(pl)

	## `n` kinds by their weight, kept varied (Atlas._kinds' rule, on the map's own rng).
	func _draw_kinds(kinds: Array, n: int) -> Array:
		var out := []
		var counts := {}
		for _i in n:
			var best := {}
			var best_s := -1.0
			for k in kinds:
				var s: float = sqrt(float(k.weight)) / (1.0 + 3.0 * int(counts.get(k.id, 0))) * r.randf_range(0.6, 1.4)
				if s > best_s:
					best_s = s
					best = k
			counts[best.id] = int(counts.get(best.id, 0)) + 1
			out.append(best)
		return out

	## 0.92's core teachers made sure of among the kinds drawn, before any is sited (so the smiths
	## sit on their ore): a need nobody gives (the hermit, the kinds: the first village's among them) turns the last
	## kind there are two or more of to the kind that gives it best, else the last that gives no
	## other need alone. `_ensure_core` after siting stays as the backstop.
	func _core_kinds(todo: Array, kinds: Array) -> void:
		var core: Array = core_needs(defs)
		for key in core:
			var had := false
			if _gives("hermitage").has(key):
				had = true
			for t in todo:
				if _gives(t.kind).has(key):
					had = true
			if had:
				continue
			var best_k := {}
			var best_lv := 0
			for k in kinds:
				var lv := _gives_level(k, String(key))
				if lv > best_lv:
					best_lv = lv
					best_k = k
			if best_k.is_empty():
				continue
			var counts := {}
			for t in todo:
				counts[String(t.kind.id)] = int(counts.get(String(t.kind.id), 0)) + 1
			var pick := -1
			for i in range(todo.size() - 1, -1, -1):
				if int(counts[String(todo[i].kind.id)]) > 1:
					pick = i
					break
			if pick < 0:
				for i in range(todo.size() - 1, -1, -1):
					var alone := false
					for k2 in _gives(todo[i].kind):
						if not core.has(k2):
							continue
						var others := _gives("hermitage").has(k2)
						for j in todo.size():
							if j != i and _gives(todo[j].kind).has(k2):
								others = true
						if not others:
							alone = true
					if not alone:
						pick = i
						break
			if pick >= 0:
				todo[pick].kind = best_k

	## The best free site for kind `k`: (-1, -1) where none is left.
	func _site_for_kind(k: Dictionary, cands: Array, chosen: Array, fit: Dictionary) -> Vector2i:
		var st: Dictionary = Siting.site(k)
		var near: Dictionary = st.get("near", {})
		var hill_gap := 8 if (near.has("rock") or near.has("ore")) else 22
		for strict in [true, false]:
			var keys := PackedInt64Array()
			for ci in cands.size():
				var s := _kind_score(cands[ci], k, strict)
				if s > -1000.0:
					keys.append(-int(s * 10000.0) * 16384 + ci)
			keys.sort()
			var apart := float(c.get("apart", 120))
			var least := float(c.get("apart_least", 80))
			while apart >= least:
				for key in keys:
					var p: Vector2i = cands[posmod(key, 16384)]
					if not _far_from_all(p, apart, chosen, hill_gap):
						continue
					if not fit.has(p):
						fit[p] = _base_fit(p)
					if not fit[p]:
						continue
					if strict and not _needs_exact(p, near):
						continue
					return p
				apart -= 10.0
		return Vector2i(-1, -1)

	## The land at p takes a village's small green and the people's water: nothing in the way of
	## the green (water, rock, ore, reeds within 1.5 of a 6 x 5 green), water within 30 tiles.
	func _base_fit(p: Vector2i) -> bool:
		return _block_near(p, 30, 1) and _clear_for(p, 6, 5)

	## A kind's `near` (some of a land within so many tiles) to the tile, for the nearer ones (the
	## block sums were rough by up to a block).
	func _needs_exact(p: Vector2i, near: Dictionary) -> bool:
		for land in near:
			var d := int(near[land])
			if not _near_char(p, d, LAND_CHARS.get(String(land), [])):
				return false
		return true

	const LAND_CHARS := {"grass": [GRASS], "meadow": [MEADOW], "open": [GRASS, MEADOW], "forest": [TREE, BERRY], "berries": [BERRY],
			"reeds": [REED], "water": [WATER, FORD], "ford": [FORD], "rock": [ROCK], "ore": [ORE]}

	## Kind k's score at p from the block sums (-INF-ish where `strict` and a need is unmet). The
	## shares within the usual WITHIN are kept a candidate (`_share_memo`): most kinds read them.
	var _share_memo := {}

	func _kind_score(p: Vector2i, k: Dictionary, strict: bool) -> float:
		var st: Dictionary = Siting.site(k)
		var d := Siting.within(k)
		var shares: Dictionary
		if d == Siting.WITHIN:
			shares = _share_memo.get(p, {})
			if shares.is_empty():
				shares = _shares_at(p, d)
				_share_memo[p] = shares
		else:
			shares = _shares_at(p, d)
		if strict:
			if not Siting.least_met(k, shares):
				return -10000.0
			var near: Dictionary = st.get("near", {})
			for land in near:
				if _land_share(p, String(land), int(near[land])) <= 0.0:
					return -10000.0
		return Siting.score(k, shares)

	func _shares_at(p: Vector2i, d: int) -> Dictionary:
		var bx0 := maxi(0, (p.x - d) / BLOCK)
		var by0 := maxi(0, (p.y - d) / BLOCK)
		var bx1 := mini(bw, (p.x + d) / BLOCK + 1)
		var by1 := mini(bh, (p.y + d) / BLOCK + 1)
		var R := bw + 1
		var a := by1 * R + bx1
		var b := by0 * R + bx1
		var cc := by1 * R + bx0
		var dd := by0 * R + bx0
		var all := float(maxi(1, lsum_all[a] - lsum_all[b] - lsum_all[cc] + lsum_all[dd]))
		var out := {}
		for land in Siting.LANDS:
			var cs: PackedInt32Array = lsums[land]
			out[land] = float(cs[a] - cs[b] - cs[cc] + cs[dd]) / all
		return out

	## (speed) Each land's samples (every other tile) by 8-tile block, as sums from the corner.
	var lsums := {}
	var lsum_all := PackedInt32Array()

	func _land_sums() -> void:
		var n := bw * bh
		var cg := PackedInt32Array()
		cg.resize(n)
		var cm := cg.duplicate()
		var co := cg.duplicate()
		var cf := cg.duplicate()
		var cb := cg.duplicate()
		var cr := cg.duplicate()
		var cw := cg.duplicate()
		var cd := cg.duplicate()
		var ck := cg.duplicate()
		var ce := cg.duplicate()
		var all := cg.duplicate()
		for y in range(0, h, 2):
			var row := y * w
			var brow := (y / BLOCK) * bw
			for x in range(0, w, 2):
				var bi := brow + x / BLOCK
				all[bi] += 1
				var ch := g[row + x]
				if ch == GRASS:
					cg[bi] += 1
					co[bi] += 1
				elif ch == MEADOW:
					cm[bi] += 1
					co[bi] += 1
				elif ch == TREE:
					cf[bi] += 1
				elif ch == BERRY:
					cf[bi] += 1
					cb[bi] += 1
				elif ch == REED:
					cr[bi] += 1
				elif ch == WATER:
					cw[bi] += 1
				elif ch == FORD:
					cw[bi] += 1
					cd[bi] += 1
				elif ch == ROCK:
					ck[bi] += 1
				elif ch == ORE:
					ce[bi] += 1
		var by_land := {"grass": cg, "meadow": cm, "open": co, "forest": cf, "berries": cb, "reeds": cr, "water": cw, "ford": cd, "rock": ck, "ore": ce}
		for land in Siting.LANDS:
			lsums[land] = _corner_sums(by_land[land])
		lsum_all = _corner_sums(all)

	func _corner_sums(a: PackedInt32Array) -> PackedInt32Array:
		var out := PackedInt32Array()
		out.resize((bw + 1) * (bh + 1))
		for by in bh:
			var run := 0
			for bx in bw:
				run += a[by * bw + bx]
				out[(by + 1) * (bw + 1) + bx + 1] = out[by * (bw + 1) + bx + 1] + run
		return out

	func _land_share(p: Vector2i, land: String, d: int) -> float:
		var bx0 := maxi(0, (p.x - d) / BLOCK)
		var by0 := maxi(0, (p.y - d) / BLOCK)
		var bx1 := mini(bw, (p.x + d) / BLOCK + 1)
		var by1 := mini(bh, (p.y + d) / BLOCK + 1)
		var cs: PackedInt32Array = lsums[land]
		var R := bw + 1
		var n := cs[by1 * R + bx1] - cs[by0 * R + bx1] - cs[by1 * R + bx0] + cs[by0 * R + bx0]
		var all := lsum_all[by1 * R + bx1] - lsum_all[by0 * R + bx1] - lsum_all[by1 * R + bx0] + lsum_all[by0 * R + bx0]
		return float(n) / maxi(1, all)

	# --- 0.93: each village's ground by its look ------------------------------------------------

	## The ground a village is laid on, by its kind's look: every kind a SMALL green (the meeting
	## place: the fire, feasts and prayer days); smiths the big bare yard round it (bleak and
	## useful); `paths` open ground round the green; `woods` and `bank` the trees kept (their
	## buildings get clearings of their own as they are laid out).
	func _ground_look(pl: Dictionary) -> void:
		var p: Vector2i = pl.at
		var lk := Siting.look(pl.kind)
		pl["look"] = lk
		lk = base_look(lk)
		if lk == "yard":
			_green(p, r.randi_range(12, 15), r.randi_range(9, 11))
		else:
			var rx := r.randi_range(4, 5)
			var ry := r.randi_range(3, 4)
			var keep := lk == "woods" or lk == "bank"
			for y in range(p.y - 12, p.y + 13):
				for x in range(p.x - 15, p.x + 16):
					if not ok_at(x, y):
						continue
					var dx := float(x - p.x) / rx
					var dy := float(y - p.y) / ry
					var d := dx * dx + dy * dy
					var i := y * w + x
					if d <= 1.0:
						if g[i] != WATER and g[i] != FORD and g[i] != REED:   # (0.97: nor a small green, as `_green`)
							g[i] = GREEN
					elif keep:
						if d <= 2.0 and g[i] in [TREE, BERRY, ROCK]:
							g[i] = GRASS   # (a ring of open ground round the green, the woods kept beyond)
					else:
						var ox := float(x - p.x) / 13.0
						var oy := float(y - p.y) / 9.5
						if ox * ox + oy * oy <= 1.0 and g[i] in [TREE, BERRY, ROCK]:
							g[i] = GRASS   # (open ground for the houses and the yard about them)
		if lk != "woods" and lk != "bank" and _share(p, 30, [TREE, BERRY]) < 0.06:
			_copse(p)

	## 0.94: the three own looks are laid on another's ground and plan, with something of their own
	## added (`_own_look`): shore (fishers) the bank's, fort (guards) and herbs (healers) paths'.
	static func base_look(lk: String) -> String:
		return {"shore": "bank", "fort": "paths", "herbs": "paths"}.get(lk, lk)

	## 0.94: what the own looks add once the buildings stand: fishers' drying racks and a coracle
	## by the landing; guards a yard ringed with palisade, one gate (0.94: `_ring`), and a watch
	## spot; healers beds of their herbs (meadow for woundwort, thicket for bloodberry) by the green.
	func _own_look(own: String, at: Vector2i, area: Rect2i, landing: Vector2i, dv: Vector2i, laned: Array) -> void:
		if own == "shore" and landing.x >= 0:
			var pv := Vector2i(absi(dv.y), absi(dv.x))
			for side in [1, -1]:
				var t: Vector2i = landing - dv * 2 + pv * (3 * side)
				_clearing(t, 1.6, area)
				var pos := _spot("drying_rack", t, area, false)
				if pos.x >= 0 and Vector2(pos - landing).length() <= 6.0:
					_structure("drying_rack", pos)
					laned.append(["drying_rack", pos])
			if defs.has("structures", "coracle"):
				var bt := _bank_tile(landing + pv * 2, 3)
				if bt.x < 0:
					bt = _bank_tile(landing - pv * 2, 3)
				if bt.x >= 0:
					_structure("coracle", bt)
		elif own == "fort":
			if defs.has("structures", "watchtower"):
				var wp := _spot("watchtower", at + Vector2i(6, -4), area, false)
				if wp.x >= 0:
					_structure("watchtower", wp)
					laned.append(["watchtower", wp])
			_ring(at, area, laned)
		elif own == "herbs":
			var beds := 0
			for k in 12:
				if beds >= 3:
					break
				var a := TAU * k / 12.0
				var q := at + Vector2i(roundi(cos(a) * 6.5), roundi(sin(a) * 4.5))
				if _herb_bed(q, area, MEADOW if beds % 2 == 0 else BERRY):
					beds += 1

	## 0.94 (the designer: "the palisade stretches round the yard become a full ring with one
	## gate"): a ring of palisade round everything the guards built but their fields, a tile or more
	## clear of it, with one gap three tiles wide: where a road comes in, else the side toward their
	## fields. The ring's sides are whole stretches (three tiles each); trees under it are cleared,
	## water and rock close it of themselves. Of the rings a few tiles apart, the one with fewest
	## tiles that can't be walled (something already built there) is laid. `ring_holes` counts what
	## was left open besides the gate, for the checks.
	func _ring(at: Vector2i, area: Rect2i, laned: Array) -> void:
		if not defs.has("structures", "palisade") or not defs.has("structures", "palisade_ns"):
			return
		var box := Rect2i(at, Vector2i.ONE).grow(4)
		for lt in laned:
			if String(lt[0]) != "field":
				box = box.merge(Rect2i(lt[1], _fp(String(lt[0]))))
		var best := Rect2i()
		var best_bad := 1 << 30
		var lim := area.grow(6)
		for l in range(1, 7):
			for rr in range(1, 7):
				var x0 := box.position.x - l
				var wd := box.end.x + rr - x0
				if wd % 3 != 0:
					continue
				for t in range(1, 7):
					for b in range(1, 7):
						var y0 := box.position.y - t
						var ht := box.end.y + b - y0
						if (ht - 2) % 3 != 0:
							continue
						var r := Rect2i(x0, y0, wd, ht)
						if not lim.encloses(r) or r.position.x < 1 or r.position.y < 1 or r.end.x >= w - 1 or r.end.y >= h - 1:
							continue
						var bad := 0
						var gate_ok := false
						for seg in _ring_segments(r):
							var st := _seg_state(seg[2])
							if st == 1:
								bad += 1
							elif st == 0:
								gate_ok = true
						if not gate_ok:
							continue
						bad = bad * 1000 + wd + ht   # (fewest open, then the smallest)
						if bad < best_bad:
							best_bad = bad
							best = r
		if best.size == Vector2i.ZERO:
			return
		var segs := _ring_segments(best)
		var gate := -1
		var road_gate := -1
		var way := _open_way(at, area)
		var toward := Vector2(at) + Vector2(cos(way), sin(way)) * 40.0
		var gd := INF
		for i in segs.size():
			var free := true
			for t in segs[i][2]:
				if used[t.y * w + t.x] != 0 or g[t.y * w + t.x] in [WATER, ROCK, ORE]:
					free = false
			if not free:
				continue
			for t in segs[i][2]:
				if g[t.y * w + t.x] == PATH and road_gate < 0:
					road_gate = i
			var d := Vector2(segs[i][2][1]).distance_to(toward)
			if d < gd:
				gd = d
				gate = i
		if road_gate >= 0:
			gate = road_gate
		ring_gates.append(segs[gate][2] if gate >= 0 else [])
		for i in segs.size():
			if i == gate:
				for t in segs[i][2]:   # 0.95: the gate is a gate (walls block walking; friends through, hostiles barred)
					if g[t.y * w + t.x] in [TREE, BERRY]:
						g[t.y * w + t.x] = GRASS
					if g[t.y * w + t.x] in [GRASS, MEADOW, PATH, GREEN] and used[t.y * w + t.x] == 0:
						_structure("wooden_gate", t)
				continue
			var tiles: Array = segs[i][2]
			var st := _seg_state(tiles)
			if st == 2:
				continue   # (water or rock: closed of itself)
			if st == 1:
				ring_holes += 1
				continue
			for t in tiles:
				var ch := g[t.y * w + t.x]
				if ch in [TREE, BERRY, ROCK, ORE]:
					g[t.y * w + t.x] = GRASS
				elif ch == WATER:
					g[t.y * w + t.x] = REED
			_structure(String(segs[i][0]), segs[i][1])

	## A stretch of a ring: 0 open ground it can stand on (trees count: they're cleared), 1 a hole
	## (something built on it), 2 closed of itself (all water or rock), 3 part water or rock (its
	## edge turned to reeds or bare ground, and walled).
	func _seg_state(tiles: Array) -> int:
		var natural := 0
		for t in tiles:
			if used[t.y * w + t.x] != 0:
				return 1
			if g[t.y * w + t.x] in [WATER, ROCK, ORE]:
				natural += 1
		return 0 if natural == 0 else (2 if natural == tiles.size() else 3)

	## The stretches of a ring round r: [type, pos, tiles] each, the top and bottom rows (east-west)
	## then the sides between them (north-south).
	func _ring_segments(r: Rect2i) -> Array:
		var out := []
		for y in [r.position.y, r.end.y - 1]:
			for x in range(r.position.x, r.end.x, 3):
				out.append(["palisade", Vector2i(x, y), [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 2, y)]])
		for x in [r.position.x, r.end.x - 1]:
			for y in range(r.position.y + 1, r.end.y - 1, 3):
				out.append(["palisade_ns", Vector2i(x, y), [Vector2i(x, y), Vector2i(x, y + 1), Vector2i(x, y + 2)]])
		return out

	## A 3 x 2 bed of `ch` (meadow or thicket) at q when at least five of its tiles are open grass
	## or meadow with nothing on them; true if laid.
	func _herb_bed(q: Vector2i, area: Rect2i, ch: int) -> bool:
		var tiles := []
		for dy in 2:
			for dx in 3:
				var t: Vector2i = q + Vector2i(dx - 1, dy)
				if area.has_point(t) and ok_at(t.x, t.y) and used[t.y * w + t.x] == 0 and g[t.y * w + t.x] in [GRASS, MEADOW]:
					tiles.append(t)
		if tiles.size() < 5:
			return false
		for t in tiles:
			g[t.y * w + t.x] = ch
		return true

	## Trees and thickets in a round of `rad` about q (inside `area`, nothing laid there) made grass:
	## a clearing for a building in the woods.
	func _clearing(q: Vector2i, rad: float, area: Rect2i) -> void:
		var ri := ceili(rad)
		for y in range(q.y - ri, q.y + ri + 1):
			for x in range(q.x - ri, q.x + ri + 1):
				if not ok_at(x, y) or not area.has_point(Vector2i(x, y)) or used[y * w + x] != 0:
					continue
				if Vector2(x - q.x, y - q.y).length() <= rad and g[y * w + x] in [TREE, BERRY]:
					g[y * w + x] = GRASS

	## A lane of village ground (beaten earth) from `from` toward `to`, four ways a step, the longer
	## way first: over grass, meadow and woods, round nothing (a tile under a building is passed
	## over); it ends where it meets the green, another lane or a road, or water or rock.
	func _lane(from: Vector2i, to: Vector2i) -> void:
		var q := from
		for n in 80:
			if q == to:
				return
			if n > 0:
				var dx := to.x - q.x
				var dy := to.y - q.y
				q += Vector2i(signi(dx), 0) if absi(dx) >= absi(dy) else Vector2i(0, signi(dy))
			if not ok_at(q.x, q.y):
				return
			var i := q.y * w + q.x
			var ch := g[i]
			if used[i] != 0:
				continue
			if ch == GREEN or ch == PATH or ch == WATER or ch == FORD or ch == ROCK or ch == ORE or ch == REED:
				return
			g[i] = GREEN
			if _woods_lane:
				woods_ways.append(i)

	## The tile in front of a structure (below its footprint's middle): where its lane starts.
	func _front(type: String, pos: Vector2i) -> Vector2i:
		var fp := _fp(type)
		return pos + Vector2i(fp.x / 2, fp.y)

	## The way from p with the most open ground (grass or meadow) a ring of 9 to 12 tiles out, of
	## eight: where a village's fields go.
	func _open_way(p: Vector2i, area: Rect2i) -> float:
		var best := 0.0
		var best_n := -1
		for k in 8:
			var a := TAU * k / 8.0
			var n := 0
			for rr in [9, 11, 13]:
				for da in [-0.25, 0.0, 0.25]:
					var q := p + Vector2i(roundi(cos(a + da) * rr), roundi(sin(a + da) * rr * 0.75))
					if area.has_point(q) and ok_at(q.x, q.y) and g[q.y * w + q.x] in [GRASS, MEADOW]:
						n += 1
			if n > best_n:
				best_n = n
				best = a
		return best

	## The nearest water (a stream, a mere, a ford) within d of p: (-1, -1) if none.
	func _water_at(p: Vector2i, d: int) -> Vector2i:
		for rad in range(1, d + 1):
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					if maxi(absi(dx), absi(dy)) != rad:
						continue
					var q := p + Vector2i(dx, dy)
					if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and g[q.y * w + q.x] in [WATER, FORD]:
						return q
		return Vector2i(-1, -1)

	## The buildings of a made map's village by its look ({huts, pen}); the people are `_lay_village`'s.
	func _lay_buildings(pl: Dictionary, lk: String) -> Dictionary:
		var kind: Dictionary = pl.kind
		var at: Vector2i = pl.at
		var area: Rect2i = pl.area
		var own := lk
		lk = base_look(lk)
		_place_fixed("campfire", at, area)
		var laned := []   # [type, pos] given a lane to the green
		var huts := []
		var nh := int(kind.huts)
		var a0 := r.randf() * TAU
		# the bank: which way the water lies (`u`, and `dv` its nearer of the four ways), the landing, the far side
		var dv := Vector2i.ZERO
		var u := Vector2.ZERO
		var dist := 0.0
		var wt := Vector2i(-1, -1)
		if lk == "bank":
			wt = _water_at(at, 16)
			if wt.x >= 0:
				var dd := wt - at
				dv = Vector2i(signi(dd.x), 0) if absi(dd.x) >= absi(dd.y) else Vector2i(0, signi(dd.y))
				u = Vector2(dd).normalized()
				dist = Vector2(dd).length()
			else:
				lk = "paths"
		# the landing: the bank's dry edge straight toward the water, a raft drawn up on it
		var landing := Vector2i(-1, -1)
		var far_rect := Rect2i()
		if lk == "bank":
			var q := at   # (toward the nearest water, four ways a step, the longer way first)
			for _s in 40:
				var d2 := wt - q
				if d2 == Vector2i.ZERO:
					break
				var nq := q + (Vector2i(signi(d2.x), 0) if absi(d2.x) >= absi(d2.y) else Vector2i(0, signi(d2.y)))
				if not ok_at(nq.x, nq.y):
					break
				if g[nq.y * w + nq.x] in [WATER, FORD, REED]:
					if g[q.y * w + q.x] in [GRASS, MEADOW, TREE, BERRY, GREEN] and used[q.y * w + q.x] == 0:
						landing = q
						dv = nq - q
					break
				q = nq
			if landing.x < 0:   # (the way straight there is blocked: the nearest free bank tile about where it met the water)
				landing = _bank_tile(q, 5)
				if landing.x >= 0:
					for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var t: Vector2i = landing + nb
						if ok_at(t.x, t.y) and g[t.y * w + t.x] in [WATER, FORD, REED]:
							dv = nb
							break
			if landing.x >= 0:
				g[landing.y * w + landing.x] = GREEN
				if defs.has("structures", "raft"):
					_structure("raft", landing)
				# across: the first dry ground over the water, fields there where the area has room
				var f := landing + dv
				var across := 0
				while across < 10 and ok_at(f.x, f.y) and g[f.y * w + f.x] in [WATER, FORD, REED]:
					f += dv
					across += 1
				if across < 10 and ok_at(f.x, f.y) and area.has_point(f) and reach[f.y * w + f.x] != 0 and g[f.y * w + f.x] != ROCK:
					if dv.x > 0:
						far_rect = Rect2i(f.x, area.position.y, area.end.x - f.x, area.size.y)
					elif dv.x < 0:
						far_rect = Rect2i(area.position.x, area.position.y, f.x - area.position.x + 1, area.size.y)
					elif dv.y > 0:
						far_rect = Rect2i(area.position.x, f.y, area.size.x, area.end.y - f.y)
					else:
						far_rect = Rect2i(area.position.x, area.position.y, area.size.x, f.y - area.position.y + 1)
					if far_rect.size.x < 3 or far_rect.size.y < 3:
						far_rect = Rect2i()
		var perp := Vector2(-u.y, u.x)
		for k in nh:
			var target: Vector2i
			if lk == "bank":   # strung along the bank, four tiles back from the water, every five tiles
				var along := (k - (nh - 1) / 2.0) * 5.0
				var q := Vector2(at) + u * maxf(2.0, dist - 4.0 - (k % 2)) + perp * along
				target = Vector2i(roundi(q.x), roundi(q.y))
			else:
				var a := a0 + TAU * k / nh
				var rad := 8.0 if lk == "yard" else (9.5 if lk == "woods" else r.randf_range(7.0, 9.0))
				target = at + Vector2i(roundi(cos(a) * rad), roundi(sin(a) * rad * 0.7))
			if lk == "woods" or lk == "bank":
				_clearing(target, 2.6, area)
			var pos := _spot("hut", target, area, lk == "yard")
			if pos.x >= 0:
				_structure("hut", pos)
				huts.append(pos)
				laned.append(["hut", pos])
		if huts.is_empty():
			huts.append(_place_fixed("hut", at + Vector2i(-6, -5), area))
		var builds: Array = kind.build
		var pen := Vector2i(-1, -1)
		var last_field := Vector2i(-1, -1)
		var field_way := _open_way(at, area)
		var fields_far := far_rect.size != Vector2i.ZERO
		for k in builds.size():
			var type := String(builds[k])
			var pos := Vector2i(-1, -1)
			if type == "well":
				pos = _spot(type, at + Vector2i(0, 3), area, lk == "yard")
			elif type == "field":
				var frect: Rect2i = far_rect if fields_far else area
				if last_field.x >= 0:
					for step in [Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0)]:
						var nextp: Vector2i = last_field + step
						if frect.encloses(Rect2i(nextp, Vector2i(2, 2))) and _ground_ok(nextp, Vector2i(2, 2), lk == "yard") and _clear_of_others(nextp, Vector2i(2, 2), 0):
							pos = nextp
							break
				if pos.x < 0 and fields_far:
					var ft := Vector2i(far_rect.get_center())
					if lk == "bank":
						_clearing(ft, 3.0, far_rect)
					pos = _spot(type, ft, far_rect, lk == "yard")
					if pos.x < 0:
						fields_far = false
				if pos.x < 0:
					var t2 := at + Vector2i(roundi(cos(field_way) * 11.0), roundi(sin(field_way) * 7.5))
					if lk == "woods" or lk == "bank":
						_clearing(t2, 2.6, area)
					pos = _spot(type, t2, area, lk == "yard")
				if pos.x >= 0 and last_field.x < 0:
					laned.append([type, pos])
			elif lk == "bank" and landing.x >= 0 and type in ["market_stall", "storehouse"]:
				var pv := Vector2i(absi(dv.y), absi(dv.x))
				var t3 := landing - dv * 3 + pv * (2 if type == "market_stall" else -3)
				_clearing(t3, 2.0, area)
				pos = _spot(type, t3, area, lk == "yard")
				if pos.x >= 0:
					laned.append([type, pos])
			elif not defs.get_def("structures", type).get("works_on", []).is_empty() and _stone_spot(type, at, area).x >= 0:
				pos = _stone_spot(type, at, area)   # 1.7 (made_quarry_on_stone)
				laned.append([type, pos])
			else:
				var a := a0 + TAU * (k + 0.5) / maxi(1, builds.size()) + 0.3
				var t4 := at + Vector2i(roundi(cos(a) * 10.0), roundi(sin(a) * 7.0))
				if lk == "woods" or lk == "bank":
					_clearing(t4, 2.4, area)
				pos = _spot(type, t4, area, lk == "yard")
				if pos.x >= 0:
					laned.append([type, pos])
			if pos.x < 0:
				pos = _spot(type, at, area, lk == "yard")   # (nowhere about its angle: anywhere in the village)
				if pos.x < 0 and type != "field":
					pos = _spot(type, at, area)   # (and at a pinch on the green's edge)
				if pos.x >= 0 and type != "field":
					laned.append([type, pos])
			if pos.x < 0:
				continue
			_structure(type, pos)
			if type == "field":
				last_field = pos
			if type == "pen" and pen.x < 0:
				pen = pos
		_own_look(own, at, area, landing, dv, laned)
		if lk != "yard":
			_woods_lane = lk == "woods"   # 0.95: hunters' and wise folk's lanes are forest paths (`_forest_paths`)
			if landing.x >= 0:
				_lane(landing - dv, at)
			for lt in laned:
				_lane(_front(String(lt[0]), lt[1]), at)
			_woods_lane = false
		for lt in laned:
			if not defs.get_def("structures", String(lt[0])).get("works_on", []).is_empty():
				_stone_by(String(lt[0]), lt[1])
		return {"huts": huts, "pen": pen}

	## A dry tile within d of q, nothing laid on it, beside water or reeds (a landing): (-1, -1) if none.
	func _bank_tile(q: Vector2i, d: int) -> Vector2i:
		for rad in range(0, d + 1):
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					if maxi(absi(dx), absi(dy)) != rad:
						continue
					var t := q + Vector2i(dx, dy)
					if not ok_at(t.x, t.y) or used[t.y * w + t.x] != 0 or not g[t.y * w + t.x] in [GRASS, MEADOW, TREE, BERRY, GREEN]:
						continue
					for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var o: Vector2i = t + nb
						if ok_at(o.x, o.y) and g[o.y * w + o.x] in [WATER, FORD, REED]:
							return t
		return Vector2i(-1, -1)

	## 0.92 (designer: "every map must have the core teachers by default"): a skill only a teacher
	## can open (`taught_gated`), and the plan of the one building its work wants (a station no
	## unplanned building gives: the forge), each known on every made map. The hermitage gives
	## some (magic); a village kind gives what its head knows (0.97: the first village's too). One that
	## nobody gives turns a village to the kind that gives it best: a kind there is more than one of
	## first, then the site its land suits best. No draw: the map's rng runs as it did.
	func _ensure_core(kinds: Array, wished: Dictionary) -> void:
		var core: Array = core_needs(defs)
		var had := {}
		for pl in places:
			for key in _gives(pl.kind):
				had[key] = true
		for key in core:
			if had.has(key):
				continue
			var best_k := {}
			var best_lv := 0
			for k in kinds:
				var lv := _gives_level(k, String(key))
				if lv > best_lv:
					best_lv = lv
					best_k = k
			if best_k.is_empty():
				continue
			var counts := {}
			for pl in places:
				if pl.kind is Dictionary:
					counts[String(pl.kind.id)] = int(counts.get(String(pl.kind.id), 0)) + 1
			var pick := -1
			var pick_s := -INF
			for i in places.size():
				var pl: Dictionary = places[i]
				if not pl.kind is Dictionary:
					continue
				if _sole_giver(i, core):
					continue
				var s := _land_score(pl.at, best_k) + (100.0 if int(counts.get(String(pl.kind.id), 0)) > 1 else 0.0)
				if s > pick_s:
					pick_s = s
					pick = i
			if pick < 0:
				continue
			var was: Dictionary = places[pick].kind
			var kd: Dictionary = best_k.duplicate(true)
			for f in ["folk", "huts", "food_mult", "prosper"]:
				if was.has(f) and wished.has(places[pick].at):
					kd[f] = was[f]
			places[pick].kind = kd
			for k2 in _gives(kd):
				had[k2] = true

	## Whether village i alone gives one of the core needs (turning it would lose that).
	func _sole_giver(i: int, core: Array) -> bool:
		for key in _gives(places[i].kind):
			if not core.has(key):
				continue
			var others := false
			for j in places.size():
				if j != i and _gives(places[j].kind).has(key):
					others = true
					break
			if not others:
				return true
		return false

	## What a place gives of the core: "skill:<id>" (taught at CORE_LEVEL or better) and "plan:<id>".
	func _gives(kind) -> Array:
		var res := []
		var skill_sets := []
		var plans: Array = []
		if kind is String:
			var cfg_k: Dictionary = c.get(String(kind), {})
			var sk = cfg_k.get("skills", {})
			if sk is Array:
				skill_sets = sk
			else:
				skill_sets = [sk]
			plans = cfg_k.get("plans", [])
			skill_sets = skill_sets + [cfg_k.get("teaches", {})]   # 0.95: the head's art
		else:
			skill_sets = [kind.get("skills", {}), kind.get("teaches", {})]
			plans = kind.get("plans", [])
		for ss in skill_sets:
			for s in ss:
				if int(ss[s]) >= CORE_LEVEL:
					res.append("skill:" + String(s))
		for pn in plans:
			res.append("plan:" + String(pn))
		return res

	func _gives_level(kind: Dictionary, key: String) -> int:
		if key.begins_with("skill:"):
			var lv := maxi(int(kind.get("skills", {}).get(key.substr(6), 0)), int(kind.get("teaches", {}).get(key.substr(6), 0)))
			return lv if lv >= CORE_LEVEL else 0
		return 1 if kind.get("plans", []).has(key.substr(5)) else 0

	## 0.92 (designer: "every map at least one reasonably prosperous village of 5-6 people, else the
	## player dominates too easily"): the village best placed for it (a farming or trading kind
	## first; a promised village keeps its people unless it has fewer than five) is founded with
	## PROSPER_FOLK people, a hut for each two, PROSPER_FOOD times the food, and the goods of a
	## village well off (PROSPER_GOODS): comfortable or better by Prosperity's measure. Never the
	## first village (0.97): the player begins there, and the well-off village is there to rival them.
	func _ensure_prosperous(kinds: Array, wished: Dictionary) -> void:
		var pick := -1
		var pick_s := -INF
		for i in places.size():
			var pl: Dictionary = places[i]
			if not pl.kind is Dictionary or String(pl.id) == "homestead":
				continue   # (0.97: the well-off village is a rival; the first village, where a new life begins, is never it)
			var kd: Dictionary = pl.kind
			var n := int(kd.folk[1])
			if wished.has(pl.at) and n > PROSPER_FOLK[1]:
				continue   # (a promised village of more already)
			var s := float(PROSPER_KINDS.get(String(kd.id), 0)) * 10.0 + float(n) - float(i) * 0.01
			if s > pick_s:
				pick_s = s
				pick = i
		if pick < 0:
			return
		var kd: Dictionary = places[pick].kind.duplicate(true)
		var n := clampi(int(kd.folk[1]), PROSPER_FOLK[0], PROSPER_FOLK[1])
		if not wished.has(places[pick].at):
			n = PROSPER_FOLK[1] if posmod(seed_v, 2) == 0 else PROSPER_FOLK[0]
		kd["folk"] = [n, n]
		kd["huts"] = maxi(int(kd.huts), (n + 1) / 2)
		kd["food_mult"] = maxf(float(kd.get("food_mult", 1.0)), PROSPER_FOOD)
		kd["prosper"] = true
		var st: Array = kd.get("stores", []).duplicate(true)
		st += PROSPER_GOODS.duplicate(true)
		kd["stores"] = st
		var b: Array = kd.build.duplicate()
		for extra in PROSPER_BUILD:
			if not b.has(extra):
				b.append(extra)
		kd["build"] = b
		places[pick].kind = kd

	const CORE_LEVEL := 4   # a teacher's least level (Orrin's smithing on the hand-made map)
	const PROSPER_FOLK := [5, 6]
	const PROSPER_FOOD := 6.0
	const PROSPER_KINDS := {"traders": 3, "farmers": 3, "herders": 2, "smiths": 1, "weavers": 1}
	const PROSPER_GOODS := [{"item": "coin", "qty": 24}, {"item": "barley", "qty": 40}, {"item": "firewood", "qty": 40},
			{"item": "wool_cloak", "qty": 2}, {"item": "poles", "qty": 10}, {"item": "stone", "qty": 10}]
	const PROSPER_BUILD := ["storehouse", "field", "well"]

	## (speed) What 8-tile blocks hold, from every other tile: 1 water, 2 rock, ore or reeds.
	const BLOCK := 8
	var blocks := PackedByteArray()
	var bw := 0
	var bh := 0

	func _blocks() -> void:
		bw = (w + BLOCK - 1) / BLOCK
		bh = (h + BLOCK - 1) / BLOCK
		blocks = PackedByteArray()
		blocks.resize(bw * bh)
		for y in range(0, h, 2):
			var row := y * w
			var brow := (y / BLOCK) * bw
			for x in range(0, w, 2):
				var ch := g[row + x]
				if ch == WATER or ch == FORD:
					blocks[brow + x / BLOCK] |= 1
				elif ch == ROCK or ch == ORE or ch == REED:
					blocks[brow + x / BLOCK] |= 2

	## Whether any block within `d` tiles of p holds `bit` (a rough test before the exact one).
	func _block_near(p: Vector2i, d: int, bit: int) -> bool:
		for by in range(maxi(0, (p.y - d) / BLOCK), mini(bh - 1, (p.y + d) / BLOCK) + 1):
			for bx in range(maxi(0, (p.x - d) / BLOCK), mini(bw - 1, (p.x + d) / BLOCK) + 1):
				if blocks[by * bw + bx] & bit:
					return true
		return false

	func _far_from_all(p: Vector2i, apart: float, chosen: Array, hill_gap := 22) -> bool:
		for q in chosen:
			if Vector2(p - q).length() < apart:
				return false
		for pl in places:
			if Vector2(p - pl.at).length() < apart * (0.6 if pl.kind is String else 1.0):
				return false
		for op in old_places:
			if Vector2(p - op.at).length() < apart:
				return false
		for hl in hills:
			if Vector2(p - Vector2i(hl[0], hl[1])).length() < maxi(hl[2], hl[3]) + hill_gap:
				return false
		return true

	## 0.97: the first village (id "homestead") takes the best site for its kind (`_site_for_kind`,
	## as every village does); named in its kind's naming culture like the rest. The spawn is its
	## middle until its people are laid (`_layout` puts it beside the green).
	## 0.97 (the designer: "anywhere"): the best site for its kind anywhere on the land, not only
	## the west. A far land's first wished village takes this place with its own name.
	func _home_site(kind: Dictionary, cands: Array, fit: Dictionary, wish: Dictionary = {}) -> void:
		var best := _site_for_kind(kind, cands, [], fit)
		if best.x < 0:
			best = Vector2i(w / 2, h / 2)
		var tongue: String = Tongues.guess(defs, String(wish.name)) if not wish.is_empty() else Tongues.for_kind(defs, String(kind.id), absi(hash([seed_v, best.x, best.y, "tongue"])))
		ids["homestead"] = true
		places.append({"id": "homestead", "label": String(wish.name) if not wish.is_empty() else _village_name(tongue), "kind": kind, "at": best,
				"area": Rect2i(best - Vector2i(15, 11), VILLAGE_AREA), "tongue": tongue})
		spawn = best
		home_wish = wish

	var home_wish := {}   # (0.97: a far land's first wished village, sited as the first place)

	func _hermit_site() -> void:
		var home: Vector2i = places[0].at
		var best := Vector2i(-1, -1)
		var best_wood := -1.0
		for _try in 400:
			var a := r.randf() * TAU
			var d := r.randf_range(32.0, 64.0)
			var p := home + Vector2i(roundi(cos(a) * d), roundi(sin(a) * d))
			if p.x < 20 or p.y < 20 or p.x >= w - 20 or p.y >= h - 20 or not _clear_for(p, 4, 4):
				continue
			var wood := _share(p, 7, [TREE, BERRY])
			if wood > best_wood:
				best_wood = wood
				best = p
			if wood > 0.6:
				break
		if best.x < 0:
			best = home + Vector2i(30, -30)
		places.append({"id": "hermitage", "label": "The hermitage", "kind": "hermitage", "at": best,
				"area": Rect2i(best - Vector2i(6, 6), Vector2i(HERMIT_AREA, HERMIT_AREA))})
		for y in range(best.y - 4, best.y + 5):
			for x in range(best.x - 4, best.x + 5):
				if Vector2(x - best.x, y - best.y).length() <= 3.5 and ok_at(x, y):
					g[y * w + x] = MEADOW if f_mead[y * w + x] > 150 else GRASS
		# the woods about the hermitage are deep (Maud's are)
		for y in range(best.y - 16, best.y + 17):
			for x in range(best.x - 16, best.x + 17):
				var dd := Vector2(x - best.x, y - best.y).length()
				if dd > 5.0 and dd <= 15.0 and ok_at(x, y) and g[y * w + x] == GRASS and f_wa[y * w + x] > 100:
					g[y * w + x] = TREE

	## 0.79: each wish, in order, takes the chosen site its kind's land suits best: {site: wish}.
	func _wished(chosen: Array, kinds: Array) -> Dictionary:
		var out := {}
		if wishes.is_empty():
			return out
		var free := chosen.duplicate()
		for wsh: Dictionary in wishes:
			if free.is_empty():
				break
			var kd := _wish_kind(wsh, kinds)
			var best := 0
			var best_s := -1.0
			for i in free.size():
				var s := _land_score(free[i], kd)
				if s > best_s:
					best_s = s
					best = i
			out[free[best]] = wsh
			free.remove_at(best)
		return out

	## The kind a wish names, made over for its people and food (a copy: the config's is shared).
	func _wish_kind(wsh: Dictionary, kinds: Array) -> Dictionary:
		var kd: Dictionary = kinds[0]
		for k in kinds:
			if String(k.id) == String(wsh.get("kind", "")):
				kd = k
		kd = kd.duplicate(true)
		if wsh.has("folk"):
			var n := clampi(int(wsh.folk), 1, 12)
			kd["folk"] = [n, n]
			kd["huts"] = maxi(int(kd.huts), (n + 1) / 2)
		if wsh.has("food"):
			kd["food_mult"] = clampf(float(wsh.food), 0.0, 3.0)
		return kd

	func _land_score(p: Vector2i, k: Dictionary) -> float:
		var share := {"grass": _share(p, 40, [GRASS]), "meadow": _share(p, 40, [MEADOW]), "forest": _share(p, 40, [TREE, BERRY]),
				"berries": _share(p, 40, [BERRY]), "reeds": _share(p, 40, [REED]), "water": _share(p, 40, [WATER, FORD]),
				"rock": _share(p, 60, [ROCK]), "ore": _share(p, 80, [ORE])}
		var s := 0.5
		for land in k.land:
			s += float(k.land[land]) * minf(3.0, float(share.get(land, 0.0)) / float(TYPICAL.get(land, 0.1)))
		return s

	const TYPICAL := {"grass": 0.4, "meadow": 0.12, "forest": 0.36, "berries": 0.004, "reeds": 0.012, "water": 0.03, "rock": 0.02, "ore": 0.003}

	func _kind_for(p: Vector2i, kinds: Array, counts: Dictionary) -> Dictionary:
		var share := {"grass": _share(p, 40, [GRASS]), "meadow": _share(p, 40, [MEADOW]), "forest": _share(p, 40, [TREE, BERRY]),
				"berries": _share(p, 40, [BERRY]), "reeds": _share(p, 40, [REED]), "water": _share(p, 40, [WATER, FORD]),
				"rock": _share(p, 60, [ROCK]), "ore": _share(p, 80, [ORE])}
		var best := {}
		var best_s := -1.0
		for k in kinds:
			var s := 0.5   # (any kind may live anywhere: the land leans, it doesn't decide)
			for land in k.land:
				s += float(k.land[land]) * minf(3.0, float(share.get(land, 0.0)) / float(TYPICAL.get(land, 0.1)))
			s *= sqrt(float(k.weight)) / (1.0 + 3.0 * int(counts.get(k.id, 0))) * r.randf_range(0.8, 1.2)
			if s > best_s:
				best_s = s
				best = k
		return best

	var heads_used := {}

	func _village_name(tongue := "") -> String:
		var style := Tongues.place_style(defs, tongue) if tongue != "" else "plain"
		if style != "plain":
			var list: Array = Villages.style_names(defs, style)
			for _try in 200:
				if list.is_empty():
					break
				var n := String(list[r.randi_range(0, list.size() - 1)])
				if not labels.has(n.to_lower()) and not names.has(n.to_lower()):
					labels[n.to_lower()] = true
					return n
		var vn: Dictionary = defs.config.start.get("village_names", {})
		var heads: Array = vn.get("heads", ["Ash"])
		var tails: Array = vn.get("tails", ["ton"])
		for _try in 200:
			var hs := String(heads[r.randi_range(0, heads.size() - 1)])
			var ts := String(tails[r.randi_range(0, tails.size() - 1)])
			if hs.substr(hs.length() - 1).to_lower() == ts.substr(0, 1).to_lower():
				continue
			var n := hs + ts
			if heads_used.has(hs) and _try < 150:
				continue   # (Hollybrook and Hollywick side by side read as one)
			if not labels.has(n.to_lower()) and not names.has(n.to_lower()):
				labels[n.to_lower()] = true
				heads_used[hs] = true
				return n
		return "Newstead %d" % places.size()

	func _id_of(label: String) -> String:
		var s := ""
		for ch in label.to_lower():
			if ch >= "a" and ch <= "z":
				s += ch
		if s == "":
			s = "place"
		var id := s
		var k := 2
		while ids.has(id):
			id = "%s%d" % [s, k]
			k += 1
		ids[id] = true
		return id

	func _green(p: Vector2i, rx: int, ry: int) -> void:
		for y in range(p.y - ry * 2, p.y + ry * 2 + 1):
			for x in range(p.x - rx * 2, p.x + rx * 2 + 1):
				if not ok_at(x, y):
					continue
				var dx := float(x - p.x) / rx
				var dy := float(y - p.y) / ry
				var d := dx * dx + dy * dy
				var i := y * w + x
				if d <= 1.0:
					if g[i] != WATER and g[i] != FORD and g[i] != REED:   # (0.97: the waters stay joined, `_join_waters`: seed 9's first map had a smiths' green fill a strait)
						g[i] = GREEN
				elif d <= 1.8 and g[i] in [TREE, BERRY, ROCK]:
					g[i] = GRASS   # open ground round the green

	func _copse(p: Vector2i) -> void:
		for _try in 40:
			var a := r.randf() * TAU
			var q := p + Vector2i(roundi(cos(a) * 22), roundi(sin(a) * 18))
			if not box_free(Rect2i(q - Vector2i(7, 7), Vector2i(15, 15))):
				continue
			for y in range(q.y - 7, q.y + 8):
				for x in range(q.x - 7, q.x + 8):
					if Vector2(x - q.x, y - q.y).length() <= 6.5 and g[y * w + x] in [GRASS, MEADOW]:
						g[y * w + x] = TREE
			return

	func _thickets() -> void:
		for i in thicket_at:
			if g[i] != TREE:
				continue
			var x := i % w
			var y := i / w
			if x < 1 or y < 1 or x >= w - 1 or y >= h - 1:
				continue
			var o1 := g[i + 1]
			var o2 := g[i - 1]
			var o3 := g[i + w]
			var o4 := g[i - w]
			if not (o1 == GRASS or o1 == MEADOW or o2 == GRASS or o2 == MEADOW or o3 == GRASS or o3 == MEADOW or o4 == GRASS or o4 == MEADOW):
				continue
			if f_fine[i] > 184:   # (0.97: no thicker ring about the first village: it is a village like the rest)
				g[i] = BERRY

	# --- roads ---------------------------------------------------------------------------------

	func _weight(ch: int) -> float:
		match ch:
			PATH:
				return 0.35
			FORD:
				return 1.2
			GREEN, GRASS, MEADOW:
				return 1.0
			TREE, BERRY:
				return 2.6
			REED:
				return 3.0
			WATER:
				return 9.0
			ORE:
				return 4.0
		return -1.0   # rock: solid

	func _grid() -> AStarGrid2D:
		var ag := AStarGrid2D.new()
		ag.region = Rect2i(0, 0, w, h)
		ag.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		ag.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		ag.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		ag.update()
		for y in h:
			var row := y * w
			var x := 0
			if y < lh:
				ag.fill_solid_region(Rect2i(0, y, lw, 1), true)
				x = lw
			while x < w:
				# a run of one ground at one of four levels of a slow noise: the noise lets the roads
				# wander as roads do (on even ground a route grid draws straight lines and corners)
				var ch := g[row + x]
				var lv := f_wb[row + x] >> 6
				var x0 := x
				x += 1
				while x < w and g[row + x] == ch and (f_wb[row + x] >> 6) == lv:
					x += 1
				var wt := _weight(ch)
				if wt < 0.0:
					ag.fill_solid_region(Rect2i(x0, y, x - x0, 1), true)
				else:
					ag.fill_weight_scale_region(Rect2i(x0, y, x - x0, 1), wt * (0.7 + 0.2 * lv))
		return ag

	func _lay(ag: AStarGrid2D, path: Array) -> void:
		for p: Vector2i in path:
			if not ok_at(p.x, p.y):
				continue
			var i := p.y * w + p.x
			var ch := g[i]
			if ch == GREEN:
				continue
			g[i] = FORD if (ch == WATER or ch == REED or ch == FORD) else PATH
			ag.set_point_solid(p, false)
			ag.set_point_weight_scale(p, _weight(g[i]))

	func _roads() -> void:
		var ag := _grid()
		var nodes := []   # Vector2i
		for pl in places:
			if String(pl.kind if pl.kind is String else "") != "hermitage":
				nodes.append(pl.at)
		var old_gates := {}
		if lw > 0:
			for gt in base.meta.get("gates", []):
				var gp := Vector2i(int(gt.pos[0]), int(gt.pos[1]))
				old_gates[String(gt.id)] = gp
				ag.set_point_solid(gp, false)
				nodes.append(gp)
		# a tree joining them (Prim's, nearest first), and the two shortest loops besides
		var joined := [0]
		var edges := []
		var rest := range(1, nodes.size())
		while not rest.is_empty():
			var best := [-1, -1, INF]
			for i in joined:
				for j in rest:
					var d := Vector2(nodes[i] - nodes[j]).length()
					if d < best[2]:
						best = [i, j, d]
			edges.append([best[0], best[1]])
			joined.append(best[1])
			rest.erase(best[1])
		var extra := []
		for i in nodes.size():
			for j in range(i + 1, nodes.size()):
				if edges.any(func(e): return (e[0] == i and e[1] == j) or (e[0] == j and e[1] == i)):
					continue
				extra.append([Vector2(nodes[i] - nodes[j]).length(), i, j])
		extra.sort()
		for k in mini(2, extra.size()):
			if extra[k][0] < 220.0:
				edges.append([extra[k][1], extra[k][2]])
		for e in edges:
			var path := ag.get_id_path(nodes[e[0]], nodes[e[1]])
			_lay(ag, path)
		# the gates: from the village nearest each edge, out to it
		for gate in ["east", "south"]:
			var from := Vector2i(-1, -1)
			for pl in places:
				if pl.kind is String and String(pl.kind) == "hermitage":
					continue
				if from.x < 0 or (pl.at.x > from.x if gate == "east" else pl.at.y > from.y):
					from = pl.at
			if from.x < 0:
				continue
			var to := Vector2i(w - 1, clampi(from.y + r.randi_range(-30, 30), 40, h - 41)) if gate == "east" \
					else Vector2i(clampi(from.x + r.randi_range(-30, 30), 40, w - 41), h - 1)
			ag.set_point_solid(to, false)
			var path := ag.get_id_path(from, to)
			if path.is_empty():
				continue
			_lay(ag, path)
			g[to.y * w + to.x] = PATH
			out.gates.append({"id": gate, "pos": [to.x, to.y]})

	# --- who can get where ---------------------------------------------------------------------

	func _walk(ch: int) -> bool:
		return ch != WATER and ch != ROCK

	## Who can get where: every tile that can be walked to from the spawn, by spans (a row's
	## run at a time, then the runs above and below it), not a tile at a time.
	func _reach() -> void:
		reach = PackedByteArray()
		reach.resize(w * h)
		var start := spawn
		if start.x < 0:
			start = places[0].at if not places.is_empty() else Vector2i(w / 2, h / 2)
		var stack := PackedInt32Array([start.y * w + start.x])
		while not stack.is_empty():
			var i: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			if reach[i] != 0:
				continue
			var y := i / w
			var row := y * w
			var a := i
			while a > row and reach[a - 1] == 0 and g[a - 1] != WATER and g[a - 1] != ROCK:
				a -= 1
			var b := i
			while b < row + w - 1 and reach[b + 1] == 0 and g[b + 1] != WATER and g[b + 1] != ROCK:
				b += 1
			for j in range(a, b + 1):
				reach[j] = 1
			for ny in [y - 1, y + 1]:
				if ny < 0 or ny >= h:
					continue
				var off: int = (ny - y) * w
				var inside := false
				for j in range(a, b + 1):
					var k: int = j + off
					if reach[k] == 0 and g[k] != WATER and g[k] != ROCK:
						if not inside:
							stack.append(k)
							inside = true
					else:
						inside = false

	func _near_char(p: Vector2i, d: int, chars: Array) -> bool:
		for y in range(maxi(0, p.y - d), mini(h, p.y + d + 1)):
			for x in range(maxi(0, p.x - d), mini(w, p.x + d + 1)):
				if g[y * w + x] in chars:
					return true
		return false

	func _ruins() -> void:
		var want: Dictionary = c.get("ruins", {})
		var kinds: Array = want.keys()
		kinds.sort()
		var share := 1.0 - float(lw * lh) / float(w * h)
		var laid := []
		var all_places := []
		for pl in places:
			all_places.append(pl.area)
		for op in old_places:
			all_places.append(op.area)
		for kind in kinds:
			for n in roundi(int(want[kind]) * share):
				for _try in 400:
					var p := Vector2i(r.randi_range(band + 2, w - band - 5), r.randi_range(band + 2, h - band - 5))
					if not box_free(Rect2i(p, Vector2i(3, 3)), 8) or not _ground_ok(p, Vector2i(3, 3), false):
						continue
					if reach[p.y * w + p.x] == 0:
						continue
					if all_places.any(func(a: Rect2i): return a.grow(40).has_point(p)):
						continue
					if laid.any(func(q): return Vector2(q - p).length() < 30.0):
						continue
					if not _ruin_ground(String(kind), p):
						continue
					laid.append(p)
					_structure(String(kind), p)
					break

	func _ruin_ground(kind: String, p: Vector2i) -> bool:
		var mid := p + Vector2i(1, 1)
		match kind:
			"cave", "masons_ruin":
				return _near_char(mid, 4 if kind == "cave" else 9, [ROCK])
			"old_mill":
				return _near_char(mid, 4, [WATER, FORD])
			"hunters_lodge", "healers_hut":
				return _share(mid, 5, [TREE, BERRY]) > 0.3
			"fallen_watchtower", "abandoned_farmstead":
				return _share(mid, 5, [MEADOW, GRASS]) > 0.6
		return true

	# --- laying out the places -----------------------------------------------------------------

	func _ground_ok(pos: Vector2i, fp: Vector2i, green_ok := true) -> bool:
		for dy in fp.y:
			for dx in fp.x:
				var x := pos.x + dx
				var y := pos.y + dy
				if not ok_at(x, y):
					return false
				var ch := g[y * w + x]
				if not (ch == GRASS or ch == MEADOW or (green_ok and ch == GREEN)):
					return false
		return true

	func _clear_of_others(pos: Vector2i, fp: Vector2i, margin: int) -> bool:
		for y in range(pos.y - margin, pos.y + fp.y + margin):
			for x in range(pos.x - margin, pos.x + fp.x + margin):
				if x >= 0 and y >= 0 and x < w and y < h and used[y * w + x] != 0:
					return false
		return true

	func _fp(type: String) -> Vector2i:
		var fp: Array = defs.get_def("structures", type).footprint
		return Vector2i(int(fp[0]), int(fp[1]))

	## Where a structure of `type` goes nearest `target` (its middle), inside `area`, on open ground
	## a tile clear of anything laid; (-1, -1) if nowhere within 12.
	func _spot(type: String, target: Vector2i, area: Rect2i, green_ok := true) -> Vector2i:
		var fp := _fp(type)
		var margin := 0 if type == "field" else 1
		for rad in 13:
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					if maxi(absi(dx), absi(dy)) != rad:
						continue
					var pos := target + Vector2i(dx, dy) - fp / 2
					if not area.encloses(Rect2i(pos, fp)):
						continue
					if _ground_ok(pos, fp, green_ok) and _clear_of_others(pos, fp, margin):
						return pos
		return Vector2i(-1, -1)

	## 1.7 (made_quarry_on_stone; the designer: "The quarry works ... that was there when the world was generated
	## isn't built on stone so we aren't getting benefits"): where a building that `works_on` ground goes: nearest
	## `at` in the village's area, a tile over or touching rock or ore (Buildings.works_ground), its front open and
	## to be walked to; (-1, -1) if there's none there. No draw.
	func _stone_spot(type: String, at: Vector2i, area: Rect2i) -> Vector2i:
		var fp := _fp(type)
		var best := Vector2i(-1, -1)
		var best_d := 1 << 30
		for y in range(area.position.y, area.end.y - fp.y):
			for x in range(area.position.x, area.end.x - fp.x + 1):
				var pos := Vector2i(x, y)
				var d := (pos + fp / 2 - at).length_squared()
				if d >= best_d or not _by_stone(pos, fp):
					continue
				var open := true
				for dy in fp.y:
					for dx in fp.x:
						open = open and ok_at(x + dx, y + dy) and g[(y + dy) * w + x + dx] in [GRASS, MEADOW, ROCK, ORE]
				var f := _front(type, pos)
				if open and ok_at(f.x, f.y) and g[f.y * w + f.x] in [GRASS, MEADOW, GREEN, PATH] and reach[f.y * w + f.x] != 0 and _clear_of_others(pos, fp, 1):
					best = pos
					best_d = d
		return best

	func _by_stone(pos: Vector2i, fp: Vector2i) -> bool:
		for y in range(pos.y - 1, pos.y + fp.y + 1):
			for x in range(pos.x - 1, pos.x + fp.x + 1):
				if ok_at(x, y) and g[y * w + x] in [ROCK, ORE]:
					return true
		return false

	## ...and where the village's ground has no stone, a small outcrop of it behind the works (two deep, on open
	## grass nothing is laid on), once the lanes lie.
	func _stone_by(type: String, pos: Vector2i) -> void:
		var fp := _fp(type)
		if _by_stone(pos, fp):
			return
		for k_way in 8:   # (open grass on any side first, then a village's green)
			var way: Vector2i = [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)][k_way % 4]
			var on: Array = [GRASS, MEADOW] if k_way < 4 else [GRASS, MEADOW, GREEN]
			var n := 0
			for deep in 2:
				for k in (fp.x if way.y != 0 else fp.y):
					var t: Vector2i = pos + (Vector2i(k, -1 - deep if way.y < 0 else fp.y + deep) if way.y != 0 else Vector2i(-1 - deep if way.x < 0 else fp.x + deep, k))
					if ok_at(t.x, t.y) and used[t.y * w + t.x] == 0 and g[t.y * w + t.x] in on and (deep == 0 or n > 0):
						g[t.y * w + t.x] = ROCK
						n += 1
			if n > 0:
				return

	func _structure(type: String, pos: Vector2i) -> Dictionary:
		var s := {"type": type, "pos": [pos.x, pos.y]}
		out.structures.append(s)
		_mark_used(pos, _fp(type))
		return s

	func _standing_spot(target: Vector2i, area: Rect2i) -> Vector2i:
		for rad in 12:
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					if maxi(absi(dx), absi(dy)) != rad:
						continue
					var p := target + Vector2i(dx, dy)
					if area.has_point(p) and ok_at(p.x, p.y) and used[p.y * w + p.x] == 0 and g[p.y * w + p.x] in [GRASS, MEADOW, GREEN, PATH]:
						return p
		return target

	## Each place's buildings, people, and stores. 0.97: the first village is laid as any village
	## (its kind's look, folk, and stores; none of them the player's friends, and no village nearer
	## it offers work of its own: anyone settled gives work, Requests.work_offer); the spawn is the
	## free tile nearest its green's south side, where a newcomer arrives (Villages.arrival_spot
	## keeps a spawn inside the start's area). The passers-by come by the village nearest it.
	func _layout() -> void:
		var nearest := ""
		var nearest_d := INF
		var home_at := Vector2i(-1, -1)
		if lw > 0:
			home_at = Vector2i(int(base.meta.spawn[0]), int(base.meta.spawn[1]))
		var home := {}
		for pl in places:
			if String(pl.id) == "homestead":
				home_at = pl.at
				home = pl
		for pl in places:
			if pl.kind is Dictionary and String(pl.id) != "homestead":
				var d := Vector2(pl.at - home_at).length()
				if d < nearest_d:
					nearest_d = d
					nearest = String(pl.id)
		for pl in places:
			out.places.append({"id": pl.id, "label": pl.label, "area": [pl.area.position.x, pl.area.position.y, pl.area.size.x, pl.area.size.y]})
			if String(pl.get("tongue", "")) != "":
				out.places[-1]["tongue"] = String(pl.tongue)   # 0.93
			if String(pl.id) == "hermitage":
				_lay_hermitage(pl)
			else:
				_lay_village(pl)
		if not home.is_empty():
			spawn = _standing_spot(home.at + Vector2i(0, 2), home.area)
		_nearest = nearest

	var _nearest := ""

	func _passers() -> Dictionary:
		var pb: Dictionary = c.get("passers_by", {}).duplicate(true)
		if base.is_empty() and _nearest != "":
			pb["place"] = _nearest
			return pb
		return {}

	# A person of the map's cast.
	func _person(pl: Dictionary, k: int, folk: String, age: int, bed: Vector2i, skills: Dictionary, traits: Array, kit: Array) -> Dictionary:
		var nm := _name(folk, String(pl.get("tongue", "")))
		var id := "%s_%d" % [pl.id, k]
		ids[id] = true
		var p := {"id": id, "name": nm, "pos": [0, 0], "age_years": age, "bed": [bed.x, bed.y],
				"colour": "#%02x%02x%02x" % [r.randi_range(0x3a, 0xa8), r.randi_range(0x3a, 0xa8), r.randi_range(0x3a, 0xa8)],
				"skills": skills, "kit": kit, "traits": traits}
		if folk != "human":
			p["people"] = folk
		var spot := _standing_spot(pl.at + Vector2i(k - 1, 1 + k % 2), pl.area)
		p.pos = [spot.x, spot.y]
		used[spot.y * w + spot.x] = 1   # (nobody starts on another's tile)
		out.people.append(p)
		out.bonds.append({"type": "home", "a": id, "b": pl.id})
		return p

	func _name(folk: String, tongue := "") -> String:
		var list: Array = Tongues.names(defs, tongue) if tongue != "" else []   # 0.93: the village's culture names its people
		if list.is_empty():
			list = defs.get_def("peoples", folk).get("names", []) if folk != "" and defs.has("peoples", folk) else []
		if list.is_empty():
			list = defs.config.newcomers.get("names", ["Ash"])
		for _try in 300:
			var n := String(list[r.randi_range(0, list.size() - 1)])
			if not names.has(n.to_lower()):
				names[n.to_lower()] = true
				return n
		return "Stranger %d" % out.people.size()

	func _traits(first: String) -> Array:
		var one := first if first != "" else String(TRAITS[r.randi_range(0, TRAITS.size() - 1)])
		for _try in 20:
			var two := String(TRAITS[r.randi_range(0, TRAITS.size() - 1)])
			if two != one and OPPOSITE.get(one, "") != two:
				return [one, two]
		return [one, "steady" if one != "steady" else "caring"]

	func _stack(item: String, qty: int) -> Dictionary:
		return {"item": item, "qty": qty}

	func _food(n: int) -> Array:
		var foods: Array = c.get("food", ["dried_berries"])
		var out_s := []
		var left := n
		for i in foods.size():
			var q := left if i == foods.size() - 1 else roundi(n * r.randf_range(0.25, 0.5))
			q = mini(q, left)
			if q > 0:
				out_s.append(_stack(String(foods[i]), q))
			left -= q
		return out_s

	func _regard(a: String, b: String, lo: int, hi: int) -> void:
		out.opinions.append({"from": a, "to": b, "value": r.randi_range(lo, hi)})

	func _place_fixed(type: String, pos: Vector2i, area: Rect2i) -> Vector2i:
		var fp := _fp(type)
		if not (_ground_ok(pos, fp) and _clear_of_others(pos, fp, 0)):
			pos = _spot(type, pos + fp / 2, area)
			if pos.x < 0:
				pos = area.get_center()
		for dy in fp.y:
			for dx in fp.x:
				var x := pos.x + dx
				var y := pos.y + dy
				if ok_at(x, y) and not g[y * w + x] in [GRASS, MEADOW, GREEN]:
					g[y * w + x] = GRASS   # (cleared for it)
		_structure(type, pos)
		return pos

	func _lay_hermitage(pl: Dictionary) -> void:
		var hc: Dictionary = c.get("hermitage", {})
		var at: Vector2i = pl.at
		var hut := _place_fixed("hut", at + Vector2i(-1, -1), pl.area)
		var rack := _spot("drying_rack", at + Vector2i(0, -3), pl.area)
		if rack.x >= 0:
			_structure("drying_rack", rack)
		var p := _person(pl, 0, "human", r.randi_range(55, 68), hut + Vector2i(1, 1), hc.get("skills", {}).duplicate(), _traits("curious"), hc.get("kit", []).duplicate(true))
		p["spells"] = hc.get("spells", []).duplicate()
		p["lore"] = hc.get("lore", []).duplicate()
		p["attributes"] = {"strength": 8, "willpower": 13}
		_regard(p.id, "pc", 0, 5)
		out.stores.append({"at": [hut.x, hut.y], "items": hc.get("stores", []).duplicate(true)})

	func _pick_people(weights: Dictionary) -> String:
		var keys: Array = weights.keys()
		keys.sort()
		var tot := 0.0
		for k in keys:
			tot += float(weights[k])
		var x := r.randf() * tot
		for k in keys:
			x -= float(weights[k])
			if x <= 0.0:
				return String(k)
		return String(keys[-1])

	func _lay_village(pl: Dictionary) -> void:
		var kind: Dictionary = pl.kind
		var huts := []
		var pen := Vector2i(-1, -1)
		if String(pl.get("look", "")) != "":
			var got := _lay_buildings(pl, String(pl.look))   # 0.93: by the kind's look
			huts = got.huts
			pen = got.pen
		else:
			var got := _lay_buildings_grown(pl)
			huts = got.huts
			pen = got.pen
		if pen.x >= 0:
			for lv in kind.get("livestock", []):
				out.livestock.append({"place": pl.id, "animal": lv.animal, "qty": int(lv.qty)})
		_lay_folk(pl, huts)

	## The grown map's buildings (0.56's rule, kept: the grown map is committed tile for tile).
	func _lay_buildings_grown(pl: Dictionary) -> Dictionary:
		var kind: Dictionary = pl.kind
		var at: Vector2i = pl.at
		var area: Rect2i = pl.area
		_place_fixed("campfire", at, area)
		var huts := []
		var a0 := r.randf() * TAU
		var nh := int(kind.huts)
		for k in nh:
			var a := a0 + TAU * k / nh
			var target := at + Vector2i(roundi(cos(a) * 8.0), roundi(sin(a) * 5.5))
			var pos := _spot("hut", target, area)
			if pos.x >= 0:
				_structure("hut", pos)
				huts.append(pos)
		if huts.is_empty():
			huts.append(_place_fixed("hut", at + Vector2i(-6, -5), area))
		var builds: Array = kind.build
		var pen := Vector2i(-1, -1)
		var last_field := Vector2i(-1, -1)
		for k in builds.size():
			var type := String(builds[k])
			var pos := Vector2i(-1, -1)
			if type == "well":
				pos = _spot(type, at + Vector2i(0, 3), area)
			elif type == "field":
				if last_field.x >= 0:
					var nextp := last_field + Vector2i(3, 0)
					if area.encloses(Rect2i(nextp, Vector2i(2, 2))) and _ground_ok(nextp, Vector2i(2, 2)) and _clear_of_others(nextp, Vector2i(2, 2), 0):
						pos = nextp
				if pos.x < 0:
					var a := a0 + PI + r.randf_range(-0.6, 0.6)
					pos = _spot(type, at + Vector2i(roundi(cos(a) * 11.0), roundi(sin(a) * 7.0)), area)
			else:
				var a := a0 + TAU * (k + 0.5) / maxi(1, builds.size()) + 0.3
				pos = _spot(type, at + Vector2i(roundi(cos(a) * 10.0), roundi(sin(a) * 7.0)), area)
			if pos.x < 0:
				pos = _spot(type, at, area)   # (nowhere about its angle: anywhere in the village)
			if pos.x < 0:
				continue
			_structure(type, pos)
			if type == "field":
				last_field = pos
			if type == "pen" and pen.x < 0:
				pen = pos
		return {"huts": huts, "pen": pen}

	## A made village's people, their bonds and regard, and its stores.
	func _lay_folk(pl: Dictionary, huts: Array) -> void:
		var kind: Dictionary = pl.kind
		# the people
		var folk_n := _count(kind.folk)
		var people := []
		var head_folk := _pick_people(kind.peoples)
		var skills: Dictionary = kind.skills
		for k in folk_n:
			var folk := head_folk if k < 2 else _pick_people(kind.peoples)
			# 0.70 (a couple in every village): the head and the second are partners, of an age
			var age := r.randi_range(36, 58) if k == 0 else (r.randi_range(maxi(18, int(people[0].age_years) - 10), mini(60, int(people[0].age_years) + 6)) if k == 1 and base.is_empty() else r.randi_range(18, 46))
			var sk := {}
			var grow := 1.0 + float(age - 18) / AGE_LEVELS if base.is_empty() else 1.0   # 1.3 (skill_pace)
			for s in skills:
				sk[s] = roundi(int(skills[s]) * grow) if k == 0 else maxi(1, roundi(int(skills[s]) * grow * r.randf_range(0.45, 0.8)))
			if not sk.has("foraging"):
				sk["foraging"] = r.randi_range(3, 5)
			if k == 0 and lw == 0:   # 0.95: what the head of the kind keeps and teaches (Oaksinging: hunters, wise folk), no draw; a made map only (the grown map is committed)
				for s in kind.get("teaches", {}):
					sk[s] = int(kind.teaches[s])
				# 0.99 (new_map_oak_teacher; the designer: new maps made in a world "have a chance of containing
				# an oaksinger teacher that knows them", the Oaksung longbow and Glaive): such a head is a master
				# of the art MASTER_CHANCE of the time, at MASTER_LEVEL, so their role (Knowledge.role_keys)
				# holds the Glaive as well as the longbow. By a hash of the seed and the first hut, no draw (a
				# draw here would move every map made after it).
				if sk.has("oaksinging") and not huts.is_empty() and posmod(hash([seed_v, huts[0].x, huts[0].y, "oak_master"]), 100) < roundi(OAK_MASTER_CHANCE * 100.0):
					sk["oaksinging"] = maxi(int(sk.oaksinging), OAK_MASTER_LEVEL)
			var kit := [_stack("peasant_clothes", 1), _stack("water", 2)]
			if k == 0:
				for st in kind.get("kit", []):
					kit.append(st.duplicate())
			elif r.randf() < 0.4:
				kit.append(_stack("wool_cloak", 1))
			var traits: Array = kind.traits
			var first := String(traits[0]) if k == 0 else (String(traits[r.randi_range(0, traits.size() - 1)]) if r.randf() < 0.6 else "")
			var hi := mini(k / 2, huts.size() - 1)
			var slot := k - 2 * hi
			var hut: Vector2i = huts[hi]
			var p := _person(pl, k, folk, age, hut + Vector2i(1 + slot % 2, 1 + slot / 2), sk, _traits(first), kit)
			if kind.has("attributes") and (k == 0 or r.randf() < 0.5):
				p["attributes"] = kind.attributes.duplicate()
			if k == 0:
				if not kind.get("plans", []).is_empty():
					p["plans"] = kind.plans.duplicate()
				if not kind.get("spells", []).is_empty():
					p["spells"] = kind.spells.duplicate()
			elif k == 1 and not kind.get("spells", []).is_empty() and kind.skills.has("magic"):   # (1.7: not healers, whose magic is the head's alone)
				p["spells"] = [kind.spells[0]]
			people.append(p)
		# their bonds and regard
		if people.size() >= 2:
			var a: Dictionary = people[0]
			var b: Dictionary = people[1]
			if not base.is_empty() and not (absi(int(a.age_years) - int(b.age_years)) <= 12 and r.randf() < 0.6):
				out.bonds.append({"type": "friend", "a": a.id, "b": b.id})   # the grown map keeps its old rule (tools/make_map056.gd draws data/ again)
				_regard(a.id, b.id, 50, 65)
				_regard(b.id, a.id, 50, 65)
			else:
				out.bonds.append({"type": "partner", "a": a.id, "b": b.id})   # 0.70: a made map's head and second are always a couple
				_regard(a.id, b.id, 65 if base.is_empty() else 60, 75)
				_regard(b.id, a.id, 65 if base.is_empty() else 60, 75)
		for i in people.size():
			for j in range(maxi(i + 1, 2 if i < 2 else i + 1), people.size()):
				var pi: Dictionary = people[i]
				var pj: Dictionary = people[j]
				if i == 0 and int(pi.age_years) - int(pj.age_years) >= 20 and r.randf() < 0.6:
					out.bonds.append({"type": "parent", "a": pi.id, "b": pj.id})
					_regard(pi.id, pj.id, 60, 70)
					_regard(pj.id, pi.id, 55, 65)
				elif r.randf() < 0.4:
					out.bonds.append({"type": "friend", "a": pi.id, "b": pj.id})
					_regard(pi.id, pj.id, 40, 60)
					_regard(pj.id, pi.id, 40, 60)
				else:
					_regard(pi.id, pj.id, 20, 40)
					_regard(pj.id, pi.id, 20, 40)
		for p in people:
			_regard(p.id, "pc", 0, 10)
		# the stores: the kind's goods and half the food in the first hut, the rest shared out
		var fuel: Array = c.get("fuel", [8, 20])
		var food := roundi(int(c.get("food_each", 30)) * people.size() * float(kind.get("food_mult", 1.0)))   # (0.79: a wish's food)
		for k in huts.size():
			var items := []
			if k == 0:
				for st in kind.stores:
					if int(st.qty) > 0:
						items.append(st.duplicate())
			var share := food / 2 if k == 0 else (food - food / 2) / maxi(1, huts.size() - 1)
			if huts.size() == 1:
				share = food
			items += _food(share)
			items.append(_stack("firewood", r.randi_range(int(fuel[0]), int(fuel[1]))))
			items.append(_stack("water", 8))
			out.stores.append({"at": [huts[k].x, huts[k].y], "items": _merged(items)})

	func _merged(items: Array) -> Array:
		var by := {}
		var order := []
		for st in items:
			if not by.has(st.item):
				by[st.item] = 0
				order.append(st.item)
			by[st.item] += int(st.qty)
		var res := []
		for it in order:
			res.append({"item": it, "qty": by[it]})
		return res
