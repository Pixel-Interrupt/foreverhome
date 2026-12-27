extends RefCounted
## 1.2 Industrial (new_seams; INDUSTRIAL_120_PLAN: "now and then a new seam of ore or silver turns up
## in a rock hill; word travels, and smiths' villages send a party").
##
##  - **The roll** (`day`, from Wilding.day's callers, once a day; acts on a season's first look): one
##    roll a season, a hash of the map and the season (no draw on world.rng), CHANCE of a new seam.
##  - **Where** (`site_for`): up to TRIES hashed tiles of the map looked at for plain rock inside a
##    hill (HILL of its eight neighbours rock too), CLEAR tiles or more from every place's area and
##    not built over. The first that fits is the seam. SILVER_SHARE of seams are silver (the
##    `silver_vein` terrain, mined from beside it), the rest iron (`ore_outcrop`); a seam is the tile
##    and up to TILES - 1 rock tiles about it (Work.work_out: kept in the homestead entity's
##    `ai.worked` as all worked ground is, so it is there again on load).
##  - **Word of it**: the people of the nearest village learn it as news: an iron seam as an ore tale
##    that is true (news kind `ore`: Prospect's prospectors go and look, and find it; Tales'
##    deposits list it from then), a silver one as news kind `seam`. It travels by every road news
##    takes. Work parties (systems/parties.gd) go to known ore and silver; a silver seam joins
##    the map's veins for villages that dig silver (Mint.veins).
##  - **The player**: hears it like any news, and digs it like any ore or vein (parity).
##
## State, whole numbers and words only: the homestead entity's `ai.seam_s` (the season last rolled)
## and `ai.seams` ["x,y,o" or "x,y,s", ...] (every tile of every seam struck). Ties and cost: news,
## Prospect, Tales' deposits, Mint's veins, worked ground; one look a season, TRIES tiles at most.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const SEASON := "seam_s"
const KEY := "seams"
const CHANCE := 0.3            # a season's chance of a new seam
const SILVER_SHARE := 0.25     # of seams, silver
const TRIES := 64              # hashed tiles looked at
const HILL := 6                # rock neighbours (of 8) a seam's tile has: inside a hill
const CLEAR := 8               # tiles from every place's area
const TILES := 3               # tiles a seam runs to
const ORE_T := "ore_outcrop"
const SILVER_T := "silver_vein"
const NEAR4 := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const NEAR8 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
const NO_LIST := []


static func _season(world, defs) -> int:
	return Clock.day(world.time) / maxi(1, int(defs.config.calendar.season_days))


static func _h(world, s: int, what: String) -> int:
	return absi(hash([String(world.map.id), int(world.world_seed), s, what]))


## The seams struck so far: [[Vector2i, "o" or "s"], ...].
static func struck(world) -> Array:
	var out := []
	var h = world.entities.get(world.homestead)
	if h == null:
		return out
	for r in h.ai.get(KEY, NO_LIST):
		var b := String(r).split(",")
		if b.size() == 3:
			out.append([Vector2i(int(b[0]), int(b[1])), b[2]])
	return out


## The silver tiles of seams struck that are still a vein, [[x, y], ...] (for Mint.veins).
static func silver(world) -> Array:
	var out := []
	for t in struck(world):
		if String(t[1]) == "s" and world.map.terrain_at(t[0]) == SILVER_T:
			out.append([t[0].x, t[0].y])
	return out


static func _rock(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.terrain_at(p) == "rock" and world.structure_at(p) == null


static func _hill(world, p: Vector2i) -> bool:
	var n := 0
	for off in NEAR8:
		var q: Vector2i = p + off
		if world.map.in_bounds(q) and (world.map.has_tag(q, "rock") or world.map.has_tag(q, "silver")):
			n += 1
	return n >= HILL


static func _clear(world, p: Vector2i) -> bool:
	for pl in world.map.places:
		if (pl.area as Rect2i).grow(CLEAR).has_point(p):
			return false
	return true


## Season `s`'s seam tile, else (-1, -1). Pure: a hash of the map and the season.
static func site_for(world, s: int) -> Vector2i:
	var m = world.map
	for i in TRIES:
		var h := _h(world, s, "at%d" % i)
		var p := Vector2i(h % int(m.width), (h / int(m.width)) % int(m.height))
		if _rock(world, p) and _hill(world, p) and _clear(world, p):
			return p
	return Vector2i(-1, -1)


## Once a day: on the first look of a season, the season's roll; a seam struck if it falls.
## Returns the seam's first tile, else (-1, -1).
static func day(world, defs) -> Vector2i:
	var h = world.entities.get(world.homestead)
	if h == null or world.map == null or not defs.has("terrain", ORE_T):
		return Vector2i(-1, -1)
	var s := _season(world, defs)
	if h.ai.has(SEASON) and int(h.ai[SEASON]) == s:
		return Vector2i(-1, -1)
	var first: bool = not h.ai.has(SEASON)
	h.ai[SEASON] = s
	if first:
		return Vector2i(-1, -1)   # (a world's first look only marks the season: no seam on load)
	if _h(world, s, "roll") % 1000 >= roundi(CHANCE * 1000.0):
		return Vector2i(-1, -1)
	return strike(world, defs, s)


## Season `s`'s seam struck now (the roll aside): the tiles turned, the word given. (-1, -1) with no site.
static func strike(world, defs, s: int) -> Vector2i:
	var p := site_for(world, s)
	if p.x < 0:
		return p
	var is_silver: bool = defs.has("terrain", SILVER_T) and _h(world, s, "kind") % 1000 < roundi(SILVER_SHARE * 1000.0)
	var to := SILVER_T if is_silver else ORE_T
	var tiles := [p]
	var start := _h(world, s, "run") % 4
	for k in 4:
		if tiles.size() >= TILES:
			break
		var q: Vector2i = p + NEAR4[(start + k) % 4]
		if _rock(world, q):
			tiles.append(q)
	var Work = Lazy.l("res://sim/systems/work.gd")
	var h = world.entities.get(world.homestead)
	var list: Array = h.ai.get(KEY, []).duplicate()
	for t in tiles:
		Work.work_out(world, defs, t, to)
		list.append("%d,%d,%s" % [t.x, t.y, "s" if is_silver else "o"])
	h.ai[KEY] = list
	var News = Lazy.l("res://sim/systems/news.gd")
	var near: String = News._nearest_place(world, p)
	var it := {"k": "seam" if is_silver else "ore", "p": near, "t": world.time, "x": p.x, "y": p.y}
	if is_silver:
		it["s"] = "silver"
	for e in News._members(world, near):
		News.learn(world, e, it)
	world.record("seam_struck", [], {"x": p.x, "y": p.y, "s": "silver" if is_silver else "ore", "p": near}, false)
	return p
