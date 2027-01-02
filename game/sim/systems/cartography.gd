extends RefCounted
## 1.3: the cartographer and maps on the watchtower (docs/MERCANTILE_130_PLAN.md pieces 8 and 9, from
## the old 0.93; asks `cartographer`, `tower_maps`: "Cartographer chore: an explorer weighted by
## calligraphy writes and posts maps"; "Maps posted on the village watchtower (shared sight, can't be
## taken down)").
##
## Built on the written maps of 0.76 (systems/maps.gd: the squares, a map's key, reading one) and the
## writing of 0.68 (systems/calligraphy.gd: paper and ink, the roll), the chore board's wants and the
## watchtower (data `posts_maps`).
##
##  - **The tower's maps**: a watchtower carries what has been posted on it as one map key on the
##    structure (`maps`, carried by the codec: "map:w:<village>:<w>x<h>:<hex>[:c<i>.<i>]", Maps' own
##    form). Posting (`post`, command `post_map {structure}`) merges a written map's squares and the
##    caches it marks into it and uses the map up; nothing ever takes one off: posted maps can't be
##    taken down, only added to. Only the village's own people post on its tower.
##  - **Shared sight**: everyone who lives there knows what the tower shows (a villager's squares,
##    `ai.seen16`, merged at the posting and once a day for whoever came since: `day`), the player
##    too (1.7). At another village's tower the player reads it beside it (command `read_tower
##    {structure}`: Maps.read_into, the tower's maps left as they are).
##  - **The cartographer** (`cartographer`): of a household with a watchtower at home, the one best
##    placed to map: an explorer (Maps.explorer) or someone with calligraphy, weighted by it (an
##    explorer EXPLORER_WEIGHT times over, x (1 + their effective calligraphy)). Never the player
##    (theirs to choose). They are marked (`ai.mapper`) once a day, and Maps.day lets them roam as an
##    explorer does (their seen squares grow out from home).
##  - **The chore** (Priorities' `maps`, AI goal `cartographer`, the chore board's "Maps to write and
##    post on the watchtower"): with a map carried or at home that adds to the tower, post it (walk to
##    the tower, `post_map`); else, with POST_AT squares or more seen that the tower lacks, paper and
##    ink to hand, and WRITE_EVERY days since their last, write a map of all they have seen (Commands'
##    `write_plan` "map:all": the roll by their calligraphy) and then post it. The bubble walks and
##    acts through Commands; the hourly tier and the day step (and tier 3) write and post at once.
##    The player answers the same want with the same commands.
##
## Ties and cost: needs and intents (the explorer's aim and calligraphy weigh who takes it; a household
## want shared out like any); bonds (a village's shared knowledge: one tower, everyone's sight). Cost:
## a want worked out with the household's others once a game hour (two short bit-array reads); one
## merge at a posting and a cheap compare a day per resident; nothing a minute. Saved state: the
## tower's `maps` and a villager's `ai.mapper` / `ai.mapped`; words and whole numbers.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const MAPS := "res://sim/systems/maps.gd"
const CALLIGRAPHY := "res://sim/systems/calligraphy.gd"
const ITEM := "written_map"
const KEY := "maps"              # Priorities' want; and the tower's key on the structure
const GOAL := "cartographer"
const MARK := "mapper"           # ai key on the household's cartographer (Maps.day lets them roam)
const MAPPED := "mapped"         # ai key: the day they last wrote a map (Maps' own)
const SCORE := 0.27              # AI: above a home craft (0.26), below raising a building (0.29)
const POST_U := 0.5
const WRITE_U := 0.35
const EXPLORER_WEIGHT := 3.0     # an explorer counts this many times over someone who only writes
const MIN_CALLIGRAPHY := 1.0     # someone not walking the Explorer's path maps from this level
const POST_AT := 4               # squares seen that the tower lacks before a map is worth writing for it
const WRITE_EVERY := 6           # days between a cartographer's maps
const NONE := {}
const NO_LIST := []


static func _maps():
	return Lazy.l(MAPS)


static func is_tower(defs, s) -> bool:
	return s is Dictionary and bool(defs.get_def("structures", String(s.get("type", ""))).get("posts_maps", false))


## The watchtower standing at a home, or null (the first in the world's order).
static func tower_at(world, defs, home: Rect2i):
	if home.size == Vector2i.ZERO:
		return null
	for s in Places.in_area(world, home):
		if is_tower(defs, s):
			return s
	return null


## The village (map place id) a tower stands in, or "".
static func village_of(world, defs, s) -> String:
	for p in world.map.places:
		var hid := String(p.id)
		if not Places.is_group_home(hid) and s in Places.in_area(world, Places.area(world, hid)):
			return hid
	return ""


## The tower's maps (a map key; "" for none posted).
static func posted(s) -> String:
	return String(s.get(KEY, "")) if s is Dictionary else ""


static func _bits(world, key: String) -> PackedByteArray:
	var M = _maps()
	var m: Dictionary = M.parse(key) if key != "" else NONE
	if m.is_empty() or int(m.w) != M.sq_w(world.map) or int(m.h) != M.sq_h(world.map):
		return M.blank(M.sq_w(world.map) * M.sq_h(world.map))
	return (m.bits as PackedByteArray).duplicate()


## How many squares `b` shows that the tower's maps don't.
static func adds(world, s, b: PackedByteArray) -> int:
	var M = _maps()
	var have := _bits(world, posted(s))
	var n := 0
	for i in mini(b.size(), have.size()):
		var v: int = b[i] & ~have[i]
		if v != 0:
			n += M.count(PackedByteArray([v]))
	return n


## How many squares and caches a written map (`key`) would add to the tower: [squares, caches].
static func map_adds(world, s, key: String) -> Array:
	var M = _maps()
	var m: Dictionary = M.parse(key)
	if m.is_empty() or int(m.w) != M.sq_w(world.map) or int(m.h) != M.sq_h(world.map):
		return [0, 0]
	var had: Dictionary = M.parse(posted(s)) if posted(s) != "" else NONE
	var cs: Array = had.get("caches", NO_LIST)
	var c := 0
	for i in m.caches:
		if not int(i) in cs:
			c += 1
	return [adds(world, s, m.bits), c]


# --- 1.7: what a village does with its tower's maps (tower_maps_used) ------------------------------------
# The designer: "is there any advantage in me posting maps to watchtowers? do the villagers benefit from the extra
# map awareness in any way?" (and "Yes" to this). Everybody of a village knows what its tower shows:
#  - its foragers, snarers, fishers, and woodcutters go to good ground it shows past their own reach, when what is
#    at hand is worked poor or there is none (Land.tower_ground in sight, Land.tower_zone by the day);
#  - its traders know the way to the villages it shows: out to Rounds.FAR_REACH, not only the next ones (Rounds.target);
#  - its grown people know those villages by name and way, and tell others (Whereabouts.neighbours), its bands too.
# Driven by: the want that sends them out (food, fuel, stuffs, goods); the walk is weighed as any walk is.
# Over-optimised: ground everybody knows of is soon picked thin, further and further out, and whoever is on a long
# walk isn't at home.
# Ties and cost: Maps' squares, the land's memory of what is taken, Ways. One look at the tower a village, kept until
# something is built, a day goes by, or a map is posted; nothing by the minute, nothing saved.

static var _tower_key := []
static var _towers := {}    # place id -> its tower or null
static var _shown := {}     # place id -> {key, bits, places, stamp}

## What the tower of `pid` shows: {key, bits, places: {village id: true}, stamp}, or {} with no tower or no map on it.
static func shown(world, defs, pid: String) -> Dictionary:
	if defs == null or pid == "" or not world.place_ids.has(pid):
		return NONE
	var k := [world.get_instance_id(), world.structures_gen, world.structures.size(), Clock.day(world.time)]
	if k != _tower_key:
		_tower_key = k
		_towers = {}
		_shown = {}
	if not _towers.has(pid):
		_towers[pid] = tower_at(world, defs, Places.area(world, pid))
	var key := posted(_towers[pid])
	if key == "":
		return NONE
	var got: Dictionary = _shown.get(pid, NONE)
	if got.is_empty() or String(got.key) != key:
		var bits := _bits(world, key)
		var there := {}
		for p in world.map.places:
			var id := String(p.id)
			if id != pid and not Places.is_group_home(id) and _maps().has_bit(bits, _maps().square_of(world.map, Places.area(world, id).get_center())):
				there[id] = true
		got = {"key": key, "bits": bits, "places": there, "stamp": hash(key)}
		_shown[pid] = got
	return got


# --- posting and reading ------------------------------------------------------------------------

## "" if `e` could post a map on `s` now, else why not. `key` "" asks about any map they carry.
static func post_refusal(world, defs, e, s, key := "") -> String:
	if not is_tower(defs, s):
		return "There's no watchtower here to post a map on."
	var hid := village_of(world, defs, s)
	if hid == "" or Places.home_id(world, e) != hid:
		return "Only the people of %s post maps on its tower." % Places.label(world, hid) if hid != "" else "Only the village's own people post maps on its tower."
	if e.pos != null and not Places.touches(defs, s, e.pos):
		return "Go over to the watchtower first."
	if key == "":
		key = best_carried(world, defs, e, s)
		if key == "" and Inventory.count(e.inventory, ITEM) < 1:
			return "You have no map to post." if e.id == world.pc else "%s has no map to post." % e.name
		if key == "":
			return "Everything your maps show is on the tower already." if e.id == world.pc else "Everything %s's maps show is on the tower already." % e.name
	elif Inventory.count_plan(e.inventory, ITEM, key) < 1:
		return "You have no such map." if e.id == world.pc else "%s has no such map." % e.name
	var a := map_adds(world, s, key)
	if int(a[0]) == 0 and int(a[1]) == 0:
		return "Everything that map shows is on the tower already."
	return ""


## Of the maps `e` carries, the one that adds most to the tower ("" none adds anything).
static func best_carried(world, defs, e, s) -> String:
	var best := ""
	var bn := 0
	for st in e.inventory:
		if String(st.item) != ITEM:
			continue
		var k := Inventory.plan_of(st)
		var a := map_adds(world, s, k)
		var n: int = int(a[0]) * 4 + int(a[1])
		if n > bn:
			best = k
			bn = n
	return best


## Posting: the map's squares and caches merged into the tower's, the map used up (the ledger), and
## everyone who lives there knows them now. The squares it added (-1 refused: see post_refusal).
static func post(world, defs, e, s, key := "") -> int:
	if key == "":
		key = best_carried(world, defs, e, s)
	if post_refusal(world, defs, e, s, key) != "":
		return -1
	var M = _maps()
	var m: Dictionary = M.parse(key)
	var n := adds(world, s, m.bits)
	var b := _bits(world, posted(s))
	var mb: PackedByteArray = m.bits
	for i in mini(b.size(), mb.size()):
		b[i] = b[i] | mb[i]
	var had: Dictionary = M.parse(posted(s)) if posted(s) != "" else NONE
	var cs: Array = had.get("caches", NO_LIST).duplicate()
	for i in m.caches:
		if not int(i) in cs:
			cs.append(int(i))
	cs.sort()
	Inventory.take(e.inventory, ITEM, 1, Inventory.LOWEST, null, key)
	world.ledger_change(ITEM, -1)
	var hid := village_of(world, defs, s)
	var label := Places.label(world, hid).replace(":", " ").replace("#", " ").replace("@", " ").replace("+", " ")
	var k := "%s:w:%s:%dx%d:%s" % [M.KIND, label, M.sq_w(world.map), M.sq_h(world.map), b.hex_encode()]
	if not cs.is_empty():
		k += ":c" + ".".join(cs.map(func(i): return str(i)))
	s[KEY] = k
	world.record("posted_map", [e.id], {"structure": int(s.id), "place": hid, "squares": n})
	share(world, defs, s, e)
	return n


## Command `post_map {structure}`: the carried map that adds most, posted.
static func post_map(world, defs, e, s) -> String:
	var why := post_refusal(world, defs, e, s)
	if why != "":
		return why
	post(world, defs, e, s)
	return ""


## The tower's maps into everyone who lives in its village (a villager's squares; the caches it marks
## found). 1.7 (tower_map_toast; the designer: "fill it in straight away"): the player too, when they live there
## (`tower_known`, for the toast: who posted it, if it was just now); at another village's tower they read it by hand
## (`read_tower`). How many were told something new.
static func share(world, defs, s, by = null) -> int:
	var key := posted(s)
	var hid := village_of(world, defs, s)
	if key == "" or hid == "":
		return 0
	var M = _maps()
	var m: Dictionary = M.parse(key)
	if m.is_empty() or int(m.w) != M.sq_w(world.map) or int(m.h) != M.sq_h(world.map):
		return 0
	var n := 0
	var tb: PackedByteArray = m.bits
	for o in Places.members(world, hid):
		if o.id == world.pc and o.alive and not M.adds_nothing(world, defs, o, key):
			var told: Array = M.fresh(world, defs, o, key)
			M.read_into(world, defs, o, key, false)
			world.record("tower_known", [o.id] + ([by.id] if by != null else []), {"place": hid, "squares": int(told[0]), "caches": int(told[1])})
			n += 1
		if o.id == world.pc or not o.alive or o.kind != "person":
			continue
		var have: PackedByteArray = M.own_bits(world, o)
		var changed := false
		for i in mini(have.size(), tb.size()):
			var v: int = have[i] | tb[i]
			if v != have[i]:
				have[i] = v
				changed = true
		if changed:
			o.ai["seen16"] = have.hex_encode()
			n += 1
		Lazy.l("res://sim/systems/tales.gd").forget_disproved(world, defs, o)   # 1.7 (maps_stop_rumours)
		var got: Array = M.found_by(o)
		for i in m.caches:
			if not int(i) in got:
				M.find(world, defs, o, int(i), true)
	return n


## "" if `e` could read the maps on `s` now, else why not.
static func read_refusal(world, defs, e, s) -> String:
	if not is_tower(defs, s):
		return "There's no watchtower here."
	if posted(s) == "":
		return "No maps are posted on this tower yet."
	if e.pos != null and not Places.touches(defs, s, e.pos):
		return "Go over to the watchtower first."
	if _maps().adds_nothing(world, defs, e, posted(s)):
		return "You know everything the maps here show."
	return ""


## Command `read_tower {structure}`: what the tower's maps show, onto `e`'s map (the player's
## explored map); the maps stay. The squares newly seen.
static func read_tower(world, defs, e, s) -> String:
	var why := read_refusal(world, defs, e, s)
	if why != "":
		return why
	_maps().read_into(world, defs, e, posted(s))
	return ""


## The watchtower `e` stands beside (posts_maps), or null.
static func tower_beside(world, defs, e):
	if e.pos == null:
		return null
	var beside = null
	for s in world.structures:
		if is_tower(defs, s) and Places.touches(defs, s, e.pos):
			if Places.on(defs, s, e.pos):   # 1.5 (underfoot_first)
				return s
			if beside == null:
				beside = s
	return beside


# --- the cartographer ----------------------------------------------------------------------------

## How well placed `e` is to map for their household: 0 for nobody.
static func weight(world, defs, e) -> float:
	if e.id == world.pc or not e.alive or e.kind != "person" or e.ai.has("trader") or e.ai.has("undead"):
		return 0.0
	var lv: float = Lazy.l("res://sim/systems/work.gd").effective_level(defs, float(e.skills.get("calligraphy", 0.0)))
	var explorer: bool = _maps().explorer(defs, e)
	if not explorer and float(e.skills.get("calligraphy", 0.0)) < MIN_CALLIGRAPHY:
		return 0.0
	return (EXPLORER_WEIGHT if explorer else 1.0) * (1.0 + lv)


## The household's cartographer among `people`: the best weighted (ties by id), or null.
static func cartographer(world, defs, people: Array):
	var best = null
	var bw := 0.0
	for o in people:
		var w := weight(world, defs, o)
		if w > bw or (w == bw and w > 0.0 and best != null and int(o.id) < int(best.id)):
			best = o
			bw = w
	return best


static func _paper_ink(e, stacks: Array) -> bool:
	var C = Lazy.l(CALLIGRAPHY)
	for item in [C.PAPER, C.INK]:
		if Inventory.count(stacks, item) + Inventory.count(e.inventory, item) < 1:
			return false
	return true


## Priorities' `maps` for a home with a watchtower: {by, u, do: "post", key} when a map in the
## cartographer's pack or a store at home adds to the tower; {by, u, do: "write"} when they have seen
## POST_AT squares the tower lacks, with paper and ink to hand and WRITE_EVERY days since their last
## map; else {}.
static func want(world, defs, home: Rect2i, people: Array, stacks: Array) -> Dictionary:
	if not defs.has("items", ITEM):
		return NONE
	var s = tower_at(world, defs, home)
	if s == null:
		return NONE
	var c = cartographer(world, defs, people)
	if c == null:
		return NONE
	for src in [c.inventory, stacks]:
		for st in src:
			if String(st.item) == ITEM:
				var a := map_adds(world, s, Inventory.plan_of(st))
				if int(a[0]) > 0 or int(a[1]) > 0:
					return {"by": int(c.id), "u": POST_U, "do": "post", "key": Inventory.plan_of(st)}
	if Clock.day(world.time) - int(c.ai.get(MAPPED, -WRITE_EVERY)) < WRITE_EVERY or not _paper_ink(c, stacks):
		return NONE
	if adds(world, s, _maps().own_bits(world, c)) < POST_AT:
		return NONE
	return {"by": int(c.id), "u": WRITE_U, "do": "write"}


## The AI's job for `e` (every tier): the want, when it is theirs.
static func job(world, defs, e, pri: Dictionary) -> Dictionary:
	if e.id == world.pc or e.in_break or not pri.has(KEY) or int(pri[KEY].get("by", -1)) != int(e.id):
		return NONE
	return pri[KEY]


## The bubble, a step a think: a map to post fetched (from the store at home it is in), carried to
## the tower and posted; or the paper and ink fetched and the map written (Commands `write_plan`).
static func act(world, defs, e, j: Dictionary) -> void:
	if e.action != null and e.action.type == "write":
		return   # (writing: let it run)
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var home: Rect2i = Places.home_area(world, e)
	var s = tower_at(world, defs, home)
	if s == null:
		AI._bench(world, e, GOAL)
		return
	if String(j.get("do", "")) == "post":
		var key := String(j.get("key", ""))
		if Inventory.count_plan(e.inventory, ITEM, key) < 1:
			var st = null
			for o in Places.stores(world, defs, home):
				if Inventory.count_plan(o.storage, ITEM, key) > 0:
					st = o
					break
			if st == null:
				AI._bench(world, e, GOAL)
				return
			if not Places.touches(defs, st, e.pos):
				AI._walk(world, defs, e, AI._beside(world, defs, st, e.pos))
				return
			Inventory.move(st.storage, e.inventory, ITEM, 1, Inventory.LOWEST, null, key)
			return
		if not Places.touches(defs, s, e.pos):
			AI._walk(world, defs, e, AI._beside(world, defs, s, e.pos))
			return
		if AI._do(world, defs, e, {"type": "post_map", "structure": int(s.id)}) != "":
			AI._bench(world, e, GOAL)
		return
	var C = Lazy.l(CALLIGRAPHY)
	for item in [C.PAPER, C.INK]:
		if Inventory.count(e.inventory, item) < 1:
			if not AI._fetch_home(world, defs, e, home, null, item, 1):
				AI._bench(world, e, GOAL)
			return
	e.ai[MAPPED] = Clock.day(world.time)
	if AI._do(world, defs, e, {"type": "write_plan", "plan": C.MAP_ALL}) != "":
		AI._bench(world, e, GOAL)


## Away from the player (the hourly tier, the day step, tier 3): the want done at once. A map
## written (C.finish, from the pack and the stores at home: the roll), then every map at hand that
## adds to the tower posted. Hours used.
static func _at_once(world, defs, e, j: Dictionary) -> float:
	var home: Rect2i = Places.home_area(world, e)
	var s = tower_at(world, defs, home)
	if s == null:
		return 0.0
	var hours := 0.0
	var M = _maps()
	var lists: Array = [e.inventory] + Places.stores(world, defs, home).map(func(o): return o.storage)
	if String(j.get("do", "")) == "write":
		var key: String = M.key_for(world, defs, e, false)
		if key == "":
			return 0.0
		e.ai[MAPPED] = Clock.day(world.time)
		Lazy.l(CALLIGRAPHY).finish(world, defs, e, key, lists)
		hours += M.HOURS
	for src in lists:
		for st in src.duplicate():
			if String(st.item) != ITEM:
				continue
			var k := Inventory.plan_of(st)
			var a := map_adds(world, s, k)
			if int(a[0]) == 0 and int(a[1]) == 0:
				continue
			if not src == e.inventory:
				Inventory.move(src, e.inventory, ITEM, 1, Inventory.LOWEST, null, k)
			var at = e.pos
			e.pos = null   # (away from the player: the tower is beside them in the hour's abstraction)
			post(world, defs, e, s, k)
			e.pos = at
	return hours


static func act_away(world, defs, e, j: Dictionary) -> void:
	_at_once(world, defs, e, j)


static func member_day(world, defs, e, home: Rect2i, hours: float) -> float:
	if e.id == world.pc or hours < 1.0:
		return 0.0
	var j := job(world, defs, e, Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e))
	if j.is_empty():
		return 0.0
	return minf(hours, _at_once(world, defs, e, j))


# --- once a day ------------------------------------------------------------------------------------

## Once a day (live and the day step): each village with a watchtower marks its cartographer (who
## roams as an explorer does: Maps.day) and its tower's maps reach whoever has come to live there
## since (`share`). The villages with a tower.
static func day(world, defs) -> int:
	var n := 0
	for p in world.map.places:
		var hid := String(p.id)
		if Places.is_group_home(hid):
			continue
		var people: Array = Places.members(world, hid)
		var s = tower_at(world, defs, Places.area(world, hid))
		var c = cartographer(world, defs, people) if s != null else null
		for o in people:
			if o != c and o.ai.has(MARK):
				o.ai.erase(MARK)
		if s == null:
			continue
		n += 1
		if c != null:
			c.ai[MARK] = 1
		if posted(s) != "":
			share(world, defs, s)
	return n
