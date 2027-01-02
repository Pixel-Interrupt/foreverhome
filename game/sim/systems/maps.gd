extends RefCounted
## 0.76 Alchemist: the Explorer's path, hidden caches and written maps (the designer: "uncover the
## map, fill the almanac, find every village, and something never talked about: hidden caches or
## ruins nobody knows"; "write down and share a map of what you've seen; reading one reveals those
## areas on the minimap. NPCs can use them too").
##
##  - **Squares**: the land in SQ (16) tile squares, a bit each. The player's are read off the
##    household's explored map (systems/explore.gd, the minimap's fog: no second record): a square
##    is seen when SEEN_AT of its SAMPLE-spaced cells are (`pc_bits`, worked out on an event and
##    kept while the explored map is the same). A villager walking the Explorer's path keeps their
##    own on `ai.seen16` (hex of the bits; 1920 squares on a 768 x 640 map: 480 letters).
##  - **Villagers' roaming** (`day`, from Purpose.day once a day, never in a think): an explorer
##    villager marks their home's square, where they stand, and ROAM_SPAN squares about a roaming
##    point that wanders ROAM squares a day from the last (`ai.roam` [sx, sy]), as if their spare
##    hours went to wandering. A cache in a square they roam is found (and opened, if nobody has).
##  - **Caches**: CACHES_A_TILE of the land's tiles (CACHES_LEAST..CACHES_MOST), placed once a world
##    on walkable ground well away from every place by the world's seed: `caches`, kept on the homestead
##    entity's `ai.caches` [[x, y, opened 0/1], ...], worked out once, so a later clearing or a
##    village growing never moves them. Never talked of. 0.95 (the designer: "The hidden cache
##    becomes a glowing cairn"): each stands on the map as a cairn (structure `cairn`, raised with
##    the caches: `raise_cairns`; an older world's once on load, stamp `cairn095`), which glows
##    while it holds anything. Known by coming within FIND_NEAR of one (the player: `look`, from
##    Explore.look as they walk) or by reading a map that marks it; opened only by walking up to it
##    and opening it (process `open_cairn`, Do → Open the cairn: `open_beside`), the first to open
##    it taking what it holds (`open`: coin, and a grade-2 thing from a ruin's finds). An explorer
##    villager whose roaming comes on one opens it the same way (`open_cairn`, the process's own
##    end). Each person's known ones: `ai.caches_found` [index, ...].
##  - **Written maps** (calligraphy.gd's third kind of writing, item `written_map`): a key
##    "map:<a|w>:<place>:<w>x<h>:<hex>[:c<i>.<i>]": the land about the writer (AROUND squares each
##    way) or all they have seen, where it was written, the bits, and the caches they had found.
##    Reading one merges its squares into the reader's (the player's explored map: every cell of
##    each square, so the minimap shows them) and its caches into theirs, and uses it up.
##  - **Villagers' maps**: an explorer villager with WRITE_AT squares seen, paper and ink to hand,
##    and fewer than KEEP maps in the household writes one of all they've seen (at most one every
##    WRITE_EVERY days; the plan's roll), into the store at home: to be bought (Trade, by its worth)
##    or read by another explorer of theirs.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SQ := 16
const SAMPLE := 4           # explored cells sampled this far apart each way (4 a square: cheap, and coarse as a map is)
const SEEN_AT := 2          # of a square's sampled cells (4), this many seen: the square is seen
const AROUND := 4           # a map of the land about here: squares this far each way (9 x 9)
const ITEM := "written_map"
const KIND := "map"
const HOURS := 2.0          # a map's writing
const BASE := 0.6           # its chance: BASE + PER_LEVEL x effective calligraphy, to MOST
const PER_LEVEL := 0.02
const MOST := 0.98
const W_BASE := 4.0         # its worth past the paper and ink, and a square more each
const W_SQUARE := 0.25
const FRESH_MULT := 1.5     # worth to someone it shows new land, x the share of it that's new
const KNOWN_MULT := 0.3     # to someone it shows nothing new: something to sell on
const CACHES_A_TILE := 1.0 / 30000.0
const CACHES_LEAST := 4
const CACHES_MOST := 12
const CACHE_CLEAR := 20     # tiles from any place's area
const CACHE_APART := 40     # tiles between two caches
const CACHE_EDGE := 6       # tiles from the map's edge
const FIND_NEAR := 1        # tiles (each way) a cache is found from
const CACHE_COIN := [5, 12]
const ROAM := 2             # squares a villager's roaming point moves a day
const ROAM_SPAN := 1        # squares about it marked (3 x 3)
const WRITE_AT := 12        # squares a villager has seen before writing a map
const WRITE_EVERY := 10     # days between a villager's maps
const KEEP := 1             # maps an explorer's household keeps by
const EXPLORE_KINDS := ["explored", "villages", "caches", "almanac"]

const NONE := {}
const NO_LIST := []


# --- squares ---------------------------------------------------------------------------------------

static func sq_w(map) -> int:
	return (int(map.width) + SQ - 1) / SQ


static func sq_h(map) -> int:
	return (int(map.height) + SQ - 1) / SQ


static func blank(n: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize((n + 7) / 8)
	return b


static func has_bit(b: PackedByteArray, i: int) -> bool:
	return i >= 0 and (i >> 3) < b.size() and (b[i >> 3] & (1 << (i & 7))) != 0


static func set_bit(b: PackedByteArray, i: int) -> bool:
	if i < 0 or (i >> 3) >= b.size() or (b[i >> 3] & (1 << (i & 7))) != 0:
		return false
	b[i >> 3] = b[i >> 3] | (1 << (i & 7))
	return true


static var _pop := PackedByteArray()

static func count(b: PackedByteArray) -> int:
	if _pop.is_empty():
		_pop.resize(256)
		for v in 256:
			var n := 0
			var x := v
			while x > 0:
				n += x & 1
				x >>= 1
			_pop[v] = n
	var n := 0
	for v in b:
		n += _pop[v]
	return n


static func square_of(map, p: Vector2i) -> int:
	return (p.y / SQ) * sq_w(map) + p.x / SQ


static var _pc := {}   # {w: world instance, s: the explored map's string, b: bits}

## The player's seen squares, from the household's explored map.
static func pc_bits(world, defs) -> PackedByteArray:
	var E = Lazy.l("res://sim/systems/explore.gd")
	var g: PackedByteArray = E.grid(world, defs)
	var home = world.entities.get(world.homestead)
	var s: String = String(home.ai.get("seen", "")) if home != null else ""
	if _pc.get("w", -1) == world.get_instance_id() and String(_pc.get("s", "~")) == s and _pc.has("b"):
		return _pc.b
	var cw: int = E.cells_w(world.map)
	var ch: int = E.cells_h(world.map)
	var per: int = SQ / int(E.CELL)
	var w := sq_w(world.map)
	var h := sq_h(world.map)
	var b := blank(w * h)
	for sy in h:
		for sx in w:
			var n := 0
			for oy in range(0, per, SAMPLE):
				var cy := sy * per + oy
				if cy >= ch:
					break
				var row := cy * cw
				for ox in range(0, per, SAMPLE):
					var cx := sx * per + ox
					if cx >= cw:
						break
					if g[row + cx] != 0:
						n += 1
			if n >= SEEN_AT:
				set_bit(b, sy * w + sx)
	_pc = {"w": world.get_instance_id(), "s": s, "b": b}
	return b


## A villager's seen squares (a copy; empty bits for someone who keeps none).
static func own_bits(world, e) -> PackedByteArray:
	var n := sq_w(world.map) * sq_h(world.map)
	var s := String(e.ai.get("seen16", ""))
	var b: PackedByteArray = s.hex_decode() if s != "" else PackedByteArray()
	if b.size() != (n + 7) / 8:
		var c := blank(n)
		for i in mini(b.size(), c.size()):
			c[i] = b[i]
		b = c
	return b


static func bits_of(world, defs, e) -> PackedByteArray:
	return pc_bits(world, defs) if e.id == world.pc else own_bits(world, e)


static var _share := {}   # seen16 string -> its count

## Of the land, the share `e` has seen (0..1): the player's explored map, a villager's squares.
static func share(world, defs, e) -> float:
	if e.id == world.pc:
		return float(Lazy.l("res://sim/systems/explore.gd").share(world, defs))
	var s := String(e.ai.get("seen16", ""))
	if s == "":
		return 0.0
	if not _share.has(s):
		if _share.size() > 64:
			_share.clear()
		_share[s] = count(own_bits(world, e))
	return float(_share[s]) / maxf(1.0, float(sq_w(world.map) * sq_h(world.map)))


## Whether `e` has seen tile `p`.
static func seen(world, defs, e, p: Vector2i) -> bool:
	if e.id == world.pc:
		return bool(Lazy.l("res://sim/systems/explore.gd").seen(world, defs, p))
	return has_bit(own_bits(world, e), square_of(world.map, p))


## 1.7 (maps_stop_rumours): villagers have been to `p`: the square is one they have seen.
static func been(world, people: Array, p: Vector2i) -> void:
	for e in people:
		if e.id == world.pc or e.kind != "person" or not e.alive:
			continue
		var b := own_bits(world, e)
		if set_bit(b, square_of(world.map, p)):
			e.ai["seen16"] = b.hex_encode()


## The villages (map places, not bands' camps) other than `e`'s home: [place, ...].
static func villages(world, e) -> Array:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	return world.map.places.filter(func(p): return String(p.id) != home and not Places.is_group_home(String(p.id)))


## Of the villages, the share `e` has seen (0..1).
static func villages_share(world, defs, e) -> float:
	var all := villages(world, e)
	if all.is_empty():
		return 1.0
	var n := 0
	for p in all:
		if seen(world, defs, e, (p.area as Rect2i).get_center()):
			n += 1
	return float(n) / float(all.size())


# --- caches ----------------------------------------------------------------------------------------

## The world's caches [[x, y, opened], ...], placed once (on first asking) by the seed.
static func caches(world, defs) -> Array:
	var home = world.entities.get(world.homestead)
	if home == null:
		return NO_LIST
	if home.ai.has("caches"):
		return home.ai.caches
	var W := int(world.map.width)
	var H := int(world.map.height)
	var n := clampi(int(float(W * H) * CACHES_A_TILE), CACHES_LEAST, CACHES_MOST)
	var rng := RandomNumberGenerator.new()
	rng.seed = Lazy.l("res://sim/systems/aims.gd").mix(world.world_seed, W, H, 7676)
	var out := []
	var tries := 0
	while out.size() < n and tries < 4000:
		tries += 1
		var p := Vector2i(rng.randi_range(CACHE_EDGE, W - 1 - CACHE_EDGE), rng.randi_range(CACHE_EDGE, H - 1 - CACHE_EDGE))
		if not world.map.ground_walkable(p) or world.map.has_tag(p, "water"):
			continue
		var ok := true
		for pl in world.map.places:
			if (pl.area as Rect2i).grow(CACHE_CLEAR).has_point(p):
				ok = false
				break
		if ok:
			for q in out:
				if maxi(absi(int(q[0]) - p.x), absi(int(q[1]) - p.y)) < CACHE_APART:
					ok = false
					break
		if ok:
			out.append([p.x, p.y, 0])
	home.ai["caches"] = out
	raise_cairns(world, defs)   # 0.95: each stands on the map as a cairn
	return out


# --- 0.95: the cairns --------------------------------------------------------------------------------

const CAIRN := "cairn"
const CAIRN_SHIFT := 3      # tiles a cairn is set aside from its cache's spot when something stands there

## The cairn over every cache nobody has opened that has none (a spot built on since: the nearest
## free ground within CAIRN_SHIFT, and the cache moves with it). How many were raised.
static func raise_cairns(world, defs) -> int:
	if not defs.has("structures", CAIRN):
		return 0
	var home = world.entities.get(world.homestead)
	if home == null or not home.ai.has("caches"):
		caches(world, defs)   # (works them out, and raises the cairns)
		return _count_cairns(world)
	var all: Array = home.ai.caches
	var n := 0
	var Building = Lazy.l("res://sim/systems/building.gd")
	for c in all:
		if int(c[2]) != 0 or cairn_at(world, Vector2i(int(c[0]), int(c[1]))) != null:
			continue
		var at := Vector2i(-1, -1)
		for r in CAIRN_SHIFT + 1:
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if at.x >= 0 or maxi(absi(dx), absi(dy)) != r:
						continue
					var q := Vector2i(int(c[0]) + dx, int(c[1]) + dy)
					if world.map.in_bounds(q) and world.map.ground_walkable(q) and not world.map.has_tag(q, "water") \
							and world.structure_at(q) == null and Building.plan_at(world, defs, q) == null:
						at = q
		if at.x < 0:
			continue
		c[0] = at.x
		c[1] = at.y
		world.add_structure(defs, CAIRN, at, 0.0, false)
		n += 1
	if n > 0:
		world.index_structures(defs)
	return n


static func _count_cairns(world) -> int:
	var n := 0
	for s in world.structures:
		if String(s.type) == CAIRN:
			n += 1
	return n


## The cairn standing on `p`, or null.
static func cairn_at(world, p: Vector2i):
	var s = world.structure_at(p)
	return s if s != null and String(s.type) == CAIRN else null


## The cache a cairn stands over (its index), or -1.
static func cache_of(world, defs, s) -> int:
	var all := caches(world, defs)
	for i in all.size():
		if int(all[i][0]) == int(s.pos[0]) and int(all[i][1]) == int(s.pos[1]):
			return i
	return -1


## Whether a cairn still holds what was left under it (it glows while it does).
static func holds(world, defs, s) -> bool:
	var i := cache_of(world, defs, s)
	return i >= 0 and int(caches(world, defs)[i][2]) == 0


## The cairns still holding something within `within` tiles of `near` (the map's glow; view only).
static func glowing(world, defs, near: Vector2i, within: int) -> Array:
	var out := []
	var home = world.entities.get(world.homestead)
	if home == null or not home.ai.has("caches"):
		return out
	for c in home.ai.caches:
		if int(c[2]) != 0 or absi(int(c[0]) - near.x) > within or absi(int(c[1]) - near.y) > within:
			continue
		var s = cairn_at(world, Vector2i(int(c[0]), int(c[1])))
		if s != null:
			out.append(s)
	return out


## The cairn where `e` stands (1.5, underfoot_first), else one beside them, or null.
static func cairn_beside(world, defs, e):
	if e.pos == null:
		return null
	for dy in [0, -1, 1]:
		for dx in [0, -1, 1]:
			var s = cairn_at(world, e.pos + Vector2i(dx, dy))
			if s != null:
				return s
	return null


## Why `e` can't open a cairn here ("" if they can).
static func open_refusal(world, defs, e) -> String:
	var s = cairn_beside(world, defs, e)
	if s == null:
		return "Needs a cairn: walk up to one."
	if not holds(world, defs, s):
		return "Opened already: nothing is left under these stones."
	return ""


## The process's end (Do → Open the cairn): the cairn beside `e` opened.
static func open_beside(world, defs, e) -> void:
	var s = cairn_beside(world, defs, e)
	if s != null:
		open_cairn(world, defs, e, cache_of(world, defs, s))


## Cache `i` opened by `e` (known to them from then on): what it holds into their pack (`open`).
static func open_cairn(world, defs, e, i: int) -> void:
	var all := caches(world, defs)
	if i < 0 or i >= all.size() or int(all[i][2]) != 0:
		return
	var got: Array = e.ai.get("caches_found", []).duplicate()
	if not i in got:
		got.append(i)
		got.sort()
		e.ai["caches_found"] = got
	open(world, defs, e, i)
	var s = cairn_at(world, Vector2i(int(all[i][0]), int(all[i][1])))
	if s != null:
		s["opened"] = 1   # (its capstone off: the map draws it so)


static func found_by(e) -> Array:
	return e.ai.get("caches_found", NO_LIST)


## `e` comes on cache `i` (knows of it from then on; 0.95: opened only by `open_cairn`): true if it was new to them.
static func find(world, defs, e, i: int, by_map := false) -> bool:
	var all := caches(world, defs)
	if i < 0 or i >= all.size():
		return false
	var got: Array = e.ai.get("caches_found", []).duplicate()
	if i in got:
		return false
	got.append(i)
	got.sort()
	e.ai["caches_found"] = got
	if by_map:
		world.record("cache_marked", [e.id], {"i": i, "x": int(all[i][0]), "y": int(all[i][1])})
		return true
	return true   # (0.95: seen, not opened: the cairn is walked up to and opened, `open_cairn`)


## What a cache holds, into `e`'s pack, if nobody has opened it. Event `cache_found`.
static func open(world, defs, e, i: int) -> void:
	var all := caches(world, defs)
	var c: Array = all[i]
	var data := {"i": i, "x": int(c[0]), "y": int(c[1])}
	if int(c[2]) != 0:
		data["empty"] = 1
		world.record("cache_found", [e.id], data, e.id == world.pc)
		return
	c[2] = 1
	var coin := "coin" if defs.has("items", "coin") else ""
	var made := {}
	if coin != "":
		var n: int = world.rng.randi_range(int(CACHE_COIN[0]), int(CACHE_COIN[1]))
		Inventory.add(e.inventory, coin, n)
		world.ledger_change(coin, n)
		made[coin] = n
	if defs.has("structures", "ruin"):   # a fine thing from a ruin's finds (gear that takes a grade: not its writings)
		var Quality = Lazy.l("res://sim/systems/quality.gd")
		var gear := []
		for f in defs.get_def("structures", "ruin").get("finds", NO_LIST):
			if String(f.get("what", "")) == "gear":
				gear.append_array(f.get("items", NO_LIST).filter(func(it): return defs.has("items", String(it)) and Quality.gradable(defs, String(it))))
		if not gear.is_empty():
			var it := String(gear[world.rng.randi_range(0, gear.size() - 1)])
			Inventory.add(e.inventory, it, 1, 0.0, 2)
			world.ledger_change(it, 1)
			made[it] = 1
	data["made"] = made
	world.record("cache_found", [e.id], data, e.id == world.pc)


## As the player walks (Explore.look, when they have moved): a cache within reach is found.
static func look(world, defs, pc) -> void:
	if not world.arena.is_empty():
		return
	var all := caches(world, defs)
	var got: Array = found_by(pc)
	for i in all.size():
		var c: Array = all[i]
		if maxi(absi(int(c[0]) - pc.pos.x), absi(int(c[1]) - pc.pos.y)) <= FIND_NEAR and not i in got:
			find(world, defs, pc, i)


## The caches `e` knows of that nobody has opened ([index, ...]): the minimap marks the player's.
static func marked(world, defs, e) -> Array:
	var all := caches(world, defs)
	return found_by(e).filter(func(i): return int(i) < all.size() and int(all[int(i)][2]) == 0)


# --- written maps ----------------------------------------------------------------------------------

## The key of a map `e` would write now: `around` the land about them, else all they've seen.
## "" when they've seen nothing there.
static func key_for(world, defs, e, around: bool) -> String:
	var w := sq_w(world.map)
	var h := sq_h(world.map)
	var src := bits_of(world, defs, e)
	var b := src
	if around:
		b = blank(w * h)
		var at: Vector2i = e.pos if e.pos != null else Vector2i.ZERO
		var sx := at.x / SQ
		var sy := at.y / SQ
		for y in range(maxi(0, sy - AROUND), mini(h - 1, sy + AROUND) + 1):
			for x in range(maxi(0, sx - AROUND), mini(w - 1, sx + AROUND) + 1):
				if has_bit(src, y * w + x):
					set_bit(b, y * w + x)
	if count(b) == 0:
		return ""
	var News = Lazy.l("res://sim/systems/news.gd")
	var place := ""
	if e.pos != null:
		var pid: String = News._nearest_place(world, e.pos)
		for p in world.map.places:
			if String(p.id) == pid:
				place = String(p.label)
	place = place.replace(":", " ").replace("#", " ").replace("@", " ").replace("+", " ")
	var k := "%s:%s:%s:%dx%d:%s" % [KIND, "a" if around else "w", place, w, h, b.hex_encode()]
	var cs: Array = found_by(e)
	if not cs.is_empty():
		k += ":c" + ".".join(cs.map(func(i): return str(i)))
	return k


static var _parsed := {}

## A map key's parts: {around, place, w, h, bits, caches}; {} if it isn't one.
static func parse(key: String) -> Dictionary:
	if _parsed.has(key):
		return _parsed[key]
	var bits := key.split(":")
	var out := {}
	if bits.size() >= 5 and bits[0] == KIND and bits[3].contains("x"):
		var w := int(bits[3].get_slice("x", 0))
		var h := int(bits[3].get_slice("x", 1))
		var b: PackedByteArray = bits[4].hex_decode()
		if w > 0 and h > 0 and b.size() == (w * h + 7) / 8:
			var cs := []
			if bits.size() >= 6 and bits[5].begins_with("c"):
				for t in bits[5].substr(1).split(".", false):
					cs.append(int(t))
			out = {"around": bits[1] == "a", "place": String(bits[2]), "w": w, "h": h, "bits": b, "caches": cs}
	if _parsed.size() > 64:
		_parsed.clear()
	_parsed[key] = out
	return out


static func valid(key: String) -> bool:
	return not parse(key).is_empty()


static func squares(key: String) -> int:
	var m := parse(key)
	return count(m.bits) if not m.is_empty() else 0


## "the land about Brackenford" / "all the land seen from Brackenford".
static func words(key: String) -> String:
	var m := parse(key)
	if m.is_empty():
		return "a map"
	var at := String(m.place)
	if bool(m.around):
		return "the land about %s" % at if at != "" else "the land about one place"
	return "all the land seen from %s" % at if at != "" else "all the land one traveller saw"


## Squares and caches a map would show `e` that they haven't (the first on its own: [squares, caches]).
static func fresh(world, defs, e, key: String) -> Array:
	var m := parse(key)
	if m.is_empty() or int(m.w) != sq_w(world.map) or int(m.h) != sq_h(world.map):
		return [0, 0]
	var have := bits_of(world, defs, e)
	var n := 0
	var b: PackedByteArray = m.bits
	for i in b.size():
		var v: int = b[i] & ~(have[i] if i < have.size() else 0)
		if v != 0:
			n += count(PackedByteArray([v]))
	var got: Array = found_by(e)
	var c := 0
	for i in m.caches:
		if not int(i) in got:
			c += 1
	return [n, c]


## Whether a map adds nothing for `e` (Calligraphy.knows: nothing to read).
static func adds_nothing(world, defs, e, key: String) -> bool:
	var f := fresh(world, defs, e, key)
	return int(f[0]) == 0 and int(f[1]) == 0


## Reading a map: its squares into `e`'s (the player's explored map, cell by cell), its caches
## found. The squares newly seen.
static func read_into(world, defs, e, key: String, told := true) -> int:   # (1.7: `told` false, told as something else: Cartography.share)
	var m := parse(key)
	if m.is_empty() or int(m.w) != sq_w(world.map) or int(m.h) != sq_h(world.map):
		return 0
	var w := int(m.w)
	var b: PackedByteArray = m.bits
	var n := 0
	if e.id == world.pc:
		var E = Lazy.l("res://sim/systems/explore.gd")
		var have := pc_bits(world, defs)
		var g: PackedByteArray = E.grid(world, defs)
		var cw: int = E.cells_w(world.map)
		var ch: int = E.cells_h(world.map)
		var per: int = SQ / int(E.CELL)
		for i in w * int(m.h):
			if not has_bit(b, i) or has_bit(have, i):
				continue
			n += 1
			var sx := i % w
			var sy := i / w
			for cy in range(sy * per, mini(ch, sy * per + per)):
				for cx in range(sx * per, mini(cw, sx * per + per)):
					g[cy * cw + cx] = 255
		if n > 0:
			E._save(world, g)
	else:
		var have := own_bits(world, e)
		for i in w * int(m.h):
			if has_bit(b, i) and set_bit(have, i):
				n += 1
		if n > 0:
			e.ai["seen16"] = have.hex_encode()
	for i in m.caches:
		find(world, defs, e, int(i), true)
	if told:
		world.record("read_map", [e.id], {"squares": n, "caches": m.caches.size()})
	return n


static func chance(defs, e) -> float:
	var lv: float = Lazy.l("res://sim/systems/work.gd").effective_level(defs, float(e.skills.get("calligraphy", 0.0)))
	return clampf(BASE + PER_LEVEL * lv, BASE, MOST)


## Its plentiful worth (Trade's units, with the paper and ink).
static func worth(defs, key: String) -> float:
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	return snappedf(Trade.base_worth(defs, "paper") + Trade.base_worth(defs, "ink") + W_BASE + W_SQUARE * float(squares(key)), 0.1)


## What a map is worth to `e`: a trader its worth; anyone else by the share of it that's new to them.
static func value_to(world, defs, e, key: String) -> float:
	var w := worth(defs, key)
	if e == null or e.ai.has("trader"):
		return w
	var f := fresh(world, defs, e, key)
	var all := maxf(1.0, float(squares(key)))
	return w * maxf(KNOWN_MULT, FRESH_MULT * float(f[0]) / all + (0.5 if int(f[1]) > 0 else 0.0))


# --- villagers -------------------------------------------------------------------------------------

## Whether `e` is walking the Explorer's path (their aim's kind is one of its).
static func explorer(defs, e) -> bool:
	var id := String(e.ai.get("aim", NONE).get("id", ""))
	return id != "" and defs.has("goals", id) and String(defs.get_def("goals", id).kind) in EXPLORE_KINDS


## Once a day for an explorer villager (Purpose.day): roaming, the caches it comes on, maps read
## and written.
static func day(world, defs, e) -> void:
	if e.id == world.pc or not (explorer(defs, e) or e.ai.has("mapper")):   # (1.3: or the household's cartographer, systems/cartography.gd)
		return
	var w := sq_w(world.map)
	var h := sq_h(world.map)
	var b := own_bits(world, e)
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.home_area(world, e)
	var hs: Vector2i = home.get_center() / SQ if home.size != Vector2i.ZERO else (e.pos / SQ if e.pos != null else Vector2i.ZERO)
	set_bit(b, hs.y * w + hs.x)
	if e.pos != null:
		set_bit(b, square_of(world.map, e.pos))
	var r: Array = e.ai.get("roam", [hs.x, hs.y])
	var Aims = Lazy.l("res://sim/systems/aims.gd")
	var m: int = Aims.mix(world.world_seed, Clock.day(world.time), int(e.id), 763)
	var at := Vector2i(clampi(int(r[0]) + (m % (2 * ROAM + 1)) - ROAM, 0, w - 1), clampi(int(r[1]) + ((m / 7) % (2 * ROAM + 1)) - ROAM, 0, h - 1))
	if (m / 49) % 4 == 0:
		at = Vector2i((at.x + hs.x) / 2, (at.y + hs.y) / 2)   # now and then back toward home
	e.ai["roam"] = [at.x, at.y]
	var all := caches(world, defs)
	for y in range(maxi(0, at.y - ROAM_SPAN), mini(h - 1, at.y + ROAM_SPAN) + 1):
		for x in range(maxi(0, at.x - ROAM_SPAN), mini(w - 1, at.x + ROAM_SPAN) + 1):
			set_bit(b, y * w + x)
	for i in all.size():
		var c: Array = all[i]
		if absi(int(c[0]) / SQ - at.x) <= ROAM_SPAN and absi(int(c[1]) / SQ - at.y) <= ROAM_SPAN:
			find(world, defs, e, i)
			open_cairn(world, defs, e, i)   # 0.95: walked up to and opened, as the player does (the process's own end)
	e.ai["seen16"] = b.hex_encode()
	Lazy.l("res://sim/systems/tales.gd").forget_disproved(world, defs, e)   # 1.7
	if home.size == Vector2i.ZERO:
		return
	var C = Lazy.l("res://sim/systems/calligraphy.gd")
	var lists: Array = [e.inventory] + Places.stores(world, defs, home).map(func(s): return s.storage)
	for src in lists:   # a map at home that shows them new land: read
		for st in src.duplicate():
			if String(st.item) == ITEM and Inventory.plan_of(st) != "" and not adds_nothing(world, defs, e, Inventory.plan_of(st)):
				C.read_from(world, defs, e, Inventory.plan_of(st), src)
	var held := 0
	for src in lists:
		held += Inventory.count(src, ITEM)
	if held >= KEEP or count(b) < WRITE_AT or Clock.day(world.time) - int(e.ai.get("mapped", -WRITE_EVERY)) < WRITE_EVERY:
		return
	var paper := 0
	var ink := 0
	for src in lists:
		paper += Inventory.count(src, "paper")
		ink += Inventory.count(src, "ink")
	if paper < 1 or ink < 1:
		return
	var key := key_for(world, defs, e, false)
	if key == "":
		return
	e.ai["mapped"] = Clock.day(world.time)
	if int(C.finish(world, defs, e, key, lists)) == 1:
		Places.put_away_from(world, defs, e, home, e.inventory, ITEM, Inventory.count(e.inventory, ITEM))
