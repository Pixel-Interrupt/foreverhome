extends RefCounted
## Sown hay grass in pens (0.68; playtest: "Ability to propagate grass for hay growing. Give it a
## species name, whatever is common for hay. Don't let it spread outside the boundaries of a pen
## (I'll just re-use pens for fencing)").
##
## The grass is meadow fescue. Its seed, `fescue_seed`, is shaken from any meadow in summer or
## autumn (`gather_fescue_seed`, a "take": nothing that seeks a gathering goes for it). The sowing
## is the process with a `sward` block (`sow_fescue`): beside a pen (a structure whose station
## tags hold `sward.within`), one tile of its open ground (`sward.on`: grass, trodden village
## ground) becomes `sward.sown` ground (Work.work_out, so it is kept on the homestead entity's
## `ai.worked` and put back on load by Work.reapply_worked, as quarried rock and grubbed stumps
## are), in the process's seasons (spring, autumn).
##
## The terrain-change model, not the saplings' structure model: a pen already stands on those
## tiles (a planting is a structure of its own, and two can't share a tile), and what fescue
## becomes is ground, as a grubbed stump's grass is. What it takes to say when it comes up is one
## more list on the homestead entity, `ai.sown`: "x,y,day sown", whole numbers, gone once grown.
##
## Growing (`day`, once a day: Sim's day turn, the night's jobs, Chronicle.day in a skip): a sown
## tile that has had `sward.days` growing days since it was sown (winter's don't count) becomes
## `sward.into` ground for good (`fescue`, tagged meadow: Cut hay works on it in summer and autumn,
## seed is gathered from it). Spreading: on each day of `sward.spreads.seasons`, every open tile
## under a pen that has grown ground beside it (the four sides) takes with chance
## `spreads.per_day`: a hash of the world's seed, the tile and the day, no draw on world.rng, so a
## world with no sown ground runs as it did. Never outside a pen: a tile not under one never takes
## (pens side by side are one pen, so it crosses from one into the next). A pen taken down leaves
## its meadow; nothing spreads from it any more.
##
## Grazing: the herd in a pen grazes in its seasons wherever it stands (Livestock: grazing is the
## season's, not the ground's), so the fescue under it is grazed as any pasture and is not eaten
## bare: cutting it for hay is what leaves it bare (cut_hay's depletes_source, as any meadow).
##
## Villagers (needs and intents, PC parity): a household with animals that eat hay through the
## winter, short of hay in store for it and with fewer fescue tiles about home than a winter's hay
## takes, sows its pens (Priorities' "sward", `want`).
## Never the player's household: theirs to sow (as Pens never builds the player's pens). The
## bubble (AI goal `sow_sward`, `act`): seed carried, else fetched from a store at home, else
## gathered on a meadow in its season; then to the pen and the sowing. In summer, with no seed put
## by for the autumn, they gather some. The hourly tier (`act_away`) and the day step and tier 3
## (`member_day`) do it at once: seed from the pack, the stores or the land about home, a tile or
## more sown. Cutting the hay is the herd's fodder job, as before: the AI's hay spots (AI's
## search) and the day step's supply (`supply`) count the fescue about home too.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const GOAL := "sow_sward"
const SCORE := 0.27          # a household want (the herd's winter): with the larder's and the firewood's (0.3 / 0.29 and up), a half-hour a tile
const SCORE_PER_U := 0.08
const MEADOW_NEAR := 12      # tiles about home whose fescue counts as the household's
const SEED_NEAR := 40        # ...and how far away a household goes for seed; away, any meadow this near will do
const SEED_KEEP := 3         # in summer, with fewer put by than this, they gather seed for the autumn's sowing
const DAY_TILES := 4         # the day step: tiles one of a household sows in a day at most
const NONE := {}
const NO_LIST := []
const SIDES := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


# --- the data -------------------------------------------------------------------------------

static var _cfg_for = null
static var _cfg := {}

## {} with no sowing in the data, else {pid, seed: its input, take (the take process giving the
## seed), within, on, sown, into, days, per_day, seasons, sow_seasons, cut (the gathering on the
## grown ground giving fodder, "" if none), hay (its fodder item), per_tile (hay a tile gives a
## year: a round's qty x its seasons' days over its regrowth)}.
static func cfg(defs) -> Dictionary:
	if is_same(_cfg_for, defs):
		return _cfg
	_cfg_for = defs
	_cfg = {}
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if not d.has("sward") or d.inputs.is_empty():
			continue
		var sw: Dictionary = d.sward
		var out := {"pid": String(pid), "seed": String(d.inputs[0].item), "take": "", "within": String(sw.within), "on": sw.on,
				"sown": String(sw.sown), "into": String(sw.into), "days": int(sw.days), "per_day": float(sw.spreads.per_day),
				"seasons": sw.spreads.seasons, "sow_seasons": d.get("requires", NONE).get("season", NO_LIST), "cut": "", "hay": "", "per_tile": 0.0}
		for tp in defs.ids("processes"):
			var td: Dictionary = defs.get_def("processes", tp)
			if String(td.get("kind", "")) == "take" and td.outputs.any(func(o): return String(o.item) == out.seed):
				out.take = String(tp)
				break
		var tags: Array = defs.get_def("terrain", out.into).get("tags", NO_LIST)
		var cal: Dictionary = defs.config.calendar
		for gp in defs.ids("processes"):
			var gd: Dictionary = defs.get_def("processes", gp)
			if String(gd.get("kind", "")) != "gather" or not String(gd.get("requires", NONE).get("terrain_tag", "")) in tags or not gd.has("depletes_source"):
				continue
			for o in gd.outputs:
				if "fodder" in defs.get_def("items", String(o.item)).get("tags", NO_LIST):
					out.cut = String(gp)
					out.hay = String(o.item)
					var seasons: int = gd.requires.get("season", cal.seasons).size()
					out.per_tile = float(o.qty) * seasons * float(cal.season_days) / maxf(1.0, float(gd.depletes_source.regrows_after_days))
					break
			if out.cut != "":
				break
		_cfg = out
		break
	return _cfg


## Whether `p` is sown ground (sown or grown): hay cut there is the household's own, not the wild
## land's, so the land's memory (systems/land.gd) neither gives nor takes it (Work._complete).
static func sown_ground(world, defs, p: Vector2i) -> bool:
	var c := cfg(defs)
	if c.is_empty() or not world.map.in_bounds(p):
		return false
	var t: String = world.map.terrain_at(p)
	return t == c.into or t == c.sown


## Whether `p` is under a structure that keeps the sward in (a pen).
static func in_pen(world, defs, p: Vector2i) -> bool:
	var s = world.structure_at(p)
	return s != null and String(cfg(defs).get("within", "\t")) in defs.get_def("structures", String(s.type)).get("station_tags", NO_LIST)


## Whether `p` can be sown now (or spread to): under a pen, its ground one the sowing takes.
static func open(world, defs, p: Vector2i) -> bool:
	var c := cfg(defs)
	return not c.is_empty() and world.map.in_bounds(p) and world.map.terrain_at(p) in c.on and in_pen(world, defs, p)


## The tile beside `e` the sowing would take (Work.AROUND's order), or (-1, -1).
static func target(world, defs, e) -> Vector2i:
	if e.pos == null:
		return Vector2i(-1, -1)
	for off in Lazy.l("res://sim/systems/work.gd").AROUND:
		var p: Vector2i = e.pos + off
		if open(world, defs, p):
			return p
	return Vector2i(-1, -1)


## Whether a pen stands within reach of `e` (the Do sheet offers the sowing there).
static func beside_pen(world, defs, e) -> bool:
	if e.pos == null:
		return false
	for off in Lazy.l("res://sim/systems/work.gd").AROUND:
		if in_pen(world, defs, e.pos + off):
			return true
	return false


## Work.check's word for the sowing: "" when a tile beside `e` takes it.
static func refusal(world, defs, e) -> String:
	if target(world, defs, e).x >= 0:
		return ""
	if not beside_pen(world, defs, e):
		return "Only inside a pen: the hurdles keep it in."
	return "Nothing open to sow here: it's sown already."


## The sowing done (Work._complete, and away at once): the tile beside `e` is sown ground, the day
## kept on `ai.sown`.
static func sow(world, defs, e) -> void:
	sow_at(world, defs, e, target(world, defs, e))


static func sow_at(world, defs, e, p: Vector2i) -> void:
	var c := cfg(defs)
	if p.x < 0 or c.is_empty():
		return
	Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, String(c.sown))
	var home = world.entities.get(world.homestead)
	if home != null:
		var list: Array = home.ai.get("sown", [])
		list.append("%d,%d,%d" % [p.x, p.y, Clock.day(world.time)])
		home.ai["sown"] = list
	world.record("sowed_sward", [e.id], {"x": p.x, "y": p.y, "terrain": String(c.into)})


# --- the ground ---------------------------------------------------------------------------------

static var _tiles_key := []
static var _tiles := {}

## The sward on the map now: {"sown": [Vector2i], "grown": [Vector2i]}, from the homestead entity's
## lists (kept while they are the same length and the ground the same).
static func tiles(world, defs) -> Dictionary:
	var c := cfg(defs)
	var home = world.entities.get(world.homestead)
	if c.is_empty() or home == null:
		return {"sown": [], "grown": []}
	var worked: Array = home.ai.get("worked", NO_LIST)
	var sown: Array = home.ai.get("sown", NO_LIST)
	var key := [world.get_instance_id(), worked.size(), sown.size(), world.map.worked_sig.length()]
	if key == _tiles_key:
		return _tiles
	var seen := {}
	var out := {"sown": [], "grown": []}
	for w in worked:
		var bits := String(w).split(",")
		if bits.size() != 3 or (bits[2] != c.into and bits[2] != c.sown):
			continue
		var p := Vector2i(int(bits[0]), int(bits[1]))
		if seen.has(p):
			continue
		seen[p] = true
		var t: String = world.map.terrain_at(p) if world.map.in_bounds(p) else ""
		if t == c.into:
			out.grown.append(p)
		elif t == c.sown:
			out.sown.append(p)
	out.grown.sort()
	out.sown.sort()
	_tiles_key = key
	_tiles = out
	return out


## Growing days from day `from` to `to` (not counting `to`): the days not in winter.
static func growing_days(defs, from: int, to: int) -> int:
	var cal: Dictionary = defs.config.calendar
	var sd: int = int(cal.season_days)
	var n: int = cal.seasons.size()
	var got := 0
	for d in range(maxi(0, from), to):
		if String(cal.seasons[(d / sd) % n]) != "winter":
			got += 1
	return got


## Days still to grow for the sown tile at `p` (-1 if it isn't sown ground with a day kept).
static func days_left(world, defs, p: Vector2i) -> int:
	var c := cfg(defs)
	var home = world.entities.get(world.homestead)
	if c.is_empty() or home == null or world.map.terrain_at(p) != c.sown:
		return -1
	for s in home.ai.get("sown", NO_LIST):
		var bits := String(s).split(",")
		if bits.size() == 3 and int(bits[0]) == p.x and int(bits[1]) == p.y:
			return maxi(0, int(c.days) - growing_days(defs, int(bits[2]), Clock.day(world.time)))
	return -1


## Whether the spread takes at `p` today: a hash of the world's seed, the tile and the day.
static func takes(world, p: Vector2i, day: int, chance: float) -> bool:
	var h: int = (p.x * 73856093) ^ (p.y * 19349663) ^ (day * 83492791) ^ (int(world.world_seed) * 2654435761)
	h = absi(h ^ (h >> 13)) % 100000
	return float(h) / 100000.0 < chance


## The day's turn: sown ground come up, and the grown creeping to the open ground of its pen.
static func day(world, defs) -> void:
	var c := cfg(defs)
	var home = world.entities.get(world.homestead)
	if c.is_empty() or home == null:
		return
	var sown: Array = home.ai.get("sown", NO_LIST)
	var worked: Array = home.ai.get("worked", NO_LIST)
	if sown.is_empty() and not worked.any(func(w): return String(w).ends_with("," + String(c.into))):
		return
	var Work = Lazy.l("res://sim/systems/work.gd")
	var today := Clock.day(world.time)
	if not sown.is_empty():
		var keep := []
		for s in sown:
			var bits := String(s).split(",")
			if bits.size() != 3:
				continue
			var p := Vector2i(int(bits[0]), int(bits[1]))
			if not world.map.in_bounds(p) or world.map.terrain_at(p) != c.sown:
				continue   # (the ground changed under it: nothing more to grow)
			if growing_days(defs, int(bits[2]), today) >= int(c.days):
				Work.work_out(world, defs, p, String(c.into))
			else:
				keep.append(s)
		if keep.is_empty():
			home.ai.erase("sown")
		else:
			home.ai["sown"] = keep
	if not Clock.season(world.time, defs.config.calendar) in c.seasons:
		return
	var to := {}
	for p in tiles(world, defs).grown:
		for off in SIDES:
			var q: Vector2i = p + off
			if not to.has(q) and open(world, defs, q) and takes(world, q, today, float(c.per_day)):
				to[q] = true
	var qs: Array = to.keys()
	qs.sort()
	for q in qs:
		Work.work_out(world, defs, q, String(c.into))


## The sward about a home (its area grown by MEADOW_NEAR): {sown, grown} counts.
static func about(world, defs, home: Rect2i) -> Dictionary:
	var out := {"sown": 0, "grown": 0}
	var r := home.grow(MEADOW_NEAR)
	var t := tiles(world, defs)
	for p in t.sown:
		if r.has_point(p):
			out.sown += 1
	for p in t.grown:
		if r.has_point(p):
			out.grown += 1
	return out


## The day step's hay from the fescue about home (Chronicle's supply, for `pid` the cut): what the
## grown tiles give a day, as the map's meadows count in Chronicle._supply_for.
static func supply(world, defs, home: Rect2i, pid: String) -> int:
	var c := cfg(defs)
	if c.is_empty() or pid != String(c.cut):
		return 0
	var n: int = about(world, defs, home).grown
	if n == 0:
		return 0
	var d: Dictionary = defs.get_def("processes", pid)
	var per := 0
	for o in d.outputs:
		per += int(o.qty)
	return int(ceil(n * per / float(d.depletes_source.regrows_after_days)))


## The AI's hay spot (AI._nearest_tag_spot): the tile nearest `from` within `radius` beside grown
## sward not cut bare for `pid`, or (-1, -1). The map's spot lists are read from the ground as the
## session found it, so they don't hold what was sown since.
static func spot_near(world, defs, from: Vector2i, tag: String, pid: String, radius: int) -> Vector2i:
	var c := cfg(defs)
	if c.is_empty() or not tag in defs.get_def("terrain", String(c.into)).get("tags", NO_LIST):
		return Vector2i(-1, -1)
	var Work = Lazy.l("res://sim/systems/work.gd")
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for p in tiles(world, defs).grown:
		var d: int = maxi(absi(p.x - from.x), absi(p.y - from.y))
		if d < best_d and d <= radius and not Work.depleted(world, p, pid) and world.map.walkable(p):
			best = p
			best_d = d
	return best


# --- villagers ----------------------------------------------------------------------------------

## The hay a household's herd eats in a winter (the kinds that don't graze then), by the fodder
## rule (Livestock.fodder_jobs).
static func winter_hay(world, defs, place_id: String) -> float:
	var c := cfg(defs)
	var L = Lazy.l("res://sim/systems/livestock.gd")
	var need := 0.0
	var sd := float(defs.config.calendar.season_days)
	for a in L.owned(world, place_id):
		var lv: Dictionary = defs.get_def("animals", String(a.animal)).get("livestock", NONE)
		if "winter" in lv.get("grazes", NO_LIST) or bool(lv.get("self_feeds", false)):
			continue
		for inp in L.feed_of(defs, String(a.animal)):
			if String(inp.item) == String(c.hay):
				need += L.feed_per_day(defs, String(a.animal)) * sd * int(inp.qty)
	return need


## The open tiles of a home's pens, in order (the pens by id, each row by row).
static func open_tiles(world, defs, place_id: String) -> Array:
	var out := []
	var L = Lazy.l("res://sim/systems/livestock.gd")
	for g in Lazy.l("res://sim/systems/pens.gd").plan(world, defs, place_id).groups:
		for s in g.structs:
			var r: Rect2i = L._rect(defs, s)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					if open(world, defs, Vector2i(x, y)):
						out.append(Vector2i(x, y))
	return out


## Priorities' "sward" for a home: {u, have, want} when its herd eats hay in winter, its stores
## hold less than a winter's worth, its fescue about home (sown or grown, within MEADOW_NEAR of its
## area) is fewer tiles than that hay takes (a winter's hay over what a tile gives a year: two goats,
## four tiles; the spreading does the rest), and a pen of its has open ground; else {}. The map's own
## meadows don't count against it: hay at the pen is hay without the walk (the map has meadow near
## every village, so counting them, nobody ever sowed). Never the player's household.
static func want(world, defs, home_id: String, home: Rect2i, people: Array, stacks: Array) -> Dictionary:
	var c := cfg(defs)
	if c.is_empty() or String(c.cut) == "" or home.size == Vector2i.ZERO or people.any(func(o): return o.id == world.pc):
		return NONE
	return _want(world, defs, home_id, home, stacks)   # (Priorities keeps it the game hour)


static func _want(world, defs, home_id: String, home: Rect2i, stacks: Array) -> Dictionary:
	var c := cfg(defs)
	var need := winter_hay(world, defs, home_id)
	if need <= 0.0 or float(Inventory.count(stacks, String(c.hay))) >= need:
		return NONE
	var tiles_wanted: int = ceili(need / maxf(1.0, float(c.per_tile)))
	var ab := about(world, defs, home)
	var have: int = int(ab.sown) + int(ab.grown)
	if have >= tiles_wanted or open_tiles(world, defs, home_id).is_empty():
		return NONE
	return {"u": clampf(1.0 - float(have) / float(tiles_wanted), 0.0, 1.0), "have": have, "want": tiles_wanted}


static func score(pri: Dictionary) -> float:
	return SCORE + SCORE_PER_U * float(pri.get("sward", NONE).get("u", 0.0))


## Seed `e` can get hold of for the sowing: carried, then the stores at home.
static func _seed_have(world, defs, e, home: Rect2i) -> int:
	var item := String(cfg(defs).seed)
	return Inventory.count(e.inventory, item) + Inventory.count(Places.stock(world, defs, home), item)


## The AI's job for `e` from the household's want (every tier): {step: "sow"} in a sowing season
## with seed to hand or to be had now; {step: "seed"} in the seed's season with too little put by
## (for the autumn); else {}.
static func job(world, defs, e, pri: Dictionary) -> Dictionary:
	var c := cfg(defs)
	if c.is_empty() or e.id == world.pc or e.in_break or not pri.has("sward"):
		return NONE
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return NONE
	var season := Clock.season(world.time, defs.config.calendar)
	var have := _seed_have(world, defs, e, home)
	var seedable: bool = String(c.take) != "" and season in defs.get_def("processes", String(c.take)).get("requires", NONE).get("season", NO_LIST)
	if season in c.sow_seasons:
		if (have > 0 or seedable) and not open_tiles(world, defs, Places.home_id(world, e)).is_empty():
			return {"step": "sow"}
		return NONE
	if seedable and have < SEED_KEEP:
		return {"step": "seed"}
	return NONE


## The bubble, a step a think: seed carried (fetched from a store at home, else gathered on the
## nearest meadow), then to the nearest open tile of the pens and the sowing.
static func act(world, defs, e, j: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	var c := cfg(defs)
	var home: Rect2i = Places.home_area(world, e)
	var item := String(c.get("seed", ""))
	if c.is_empty() or home.size == Vector2i.ZERO:
		AI._bench(world, e, GOAL)
		return
	var sowing: bool = String(j.get("step", "")) == "sow"
	if Inventory.count(e.inventory, item) <= 0 or (not sowing and Inventory.count(e.inventory, item) < SEED_KEEP):
		if AI._fetch_home(world, defs, e, home, null, item, 1 if sowing else SEED_KEEP):
			return
		var take := String(c.take)
		if take != "" and Work.check(world, defs, e, take).why == "":
			AI._do(world, defs, e, {"type": "work", "process": take, "repeat": false})
			return
		var spot: Vector2i = Lazy.l("res://sim/systems/saplings.gd").source_near(world, defs, e.pos, take) if take != "" else Vector2i(-1, -1)
		if spot.x < 0 or not AI._walk(world, defs, e, spot):
			AI._bench(world, e, GOAL)
		return
	if not sowing:   # (seed put by for the autumn: into the stores with the rest, by the usual putting away)
		AI._bench(world, e, GOAL)
		return
	if Work.check(world, defs, e, String(c.pid)).why == "":
		AI._do(world, defs, e, {"type": "work", "process": String(c.pid), "repeat": false})
		return
	var p := _nearest_open(world, defs, Places.home_id(world, e), e.pos)
	if p.x < 0 or not AI._walk(world, defs, e, p):
		AI._bench(world, e, GOAL)


static func _nearest_open(world, defs, place_id: String, from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for p in open_tiles(world, defs, place_id):
		var d: int = maxi(absi(p.x - from.x), absi(p.y - from.y))
		if d < best_d:
			best = p
			best_d = d
	return best


## Seed for `n` sowings into `e`'s pack, away from the player: the pack's, then the stores at
## home's, then the land's (a take on a meadow within SEED_NEAR of home, in its season: through
## the ledger, its skill grown, its time counted). Returns [seed now carried, hours it took].
static func _seed_away(world, defs, e, home: Rect2i, n: int) -> Array:
	var c := cfg(defs)
	var item := String(c.seed)
	var hours := 0.0
	var short: int = n - Inventory.count(e.inventory, item)
	if short > 0:
		for s in Places.stores(world, defs, home):
			if short <= 0:
				break
			short -= int(Inventory.move(s.storage, e.inventory, item, short).qty)
	if short > 0 and String(c.take) != "":
		var td: Dictionary = defs.get_def("processes", String(c.take))
		var tag := String(td.get("requires", NONE).get("terrain_tag", ""))
		var season := Clock.season(world.time, defs.config.calendar)
		if season in td.get("requires", NONE).get("season", NO_LIST) and tag != "" \
				and Lazy.l("res://sim/systems/chronicle.gd").tag_tiles_within(world, home.get_center(), tag, SEED_NEAR) > 0:
			var per: int = int(td.outputs[0].qty)
			var Work = Lazy.l("res://sim/systems/work.gd")
			while short > 0:
				Inventory.add(e.inventory, item, per)
				world.ledger_change(item, per)
				Work.grow_skill(defs, e, String(td.get("skill", "")), float(td.labour_minutes) / 60.0)
				hours += float(td.labour_minutes) / 60.0
				short -= per
	return [Inventory.count(e.inventory, item), hours]


## Up to `most` tiles sown away from the player, seed got as `_seed_away` gets it. Hours used.
static func _sow_away(world, defs, e, most: int) -> float:
	var c := cfg(defs)
	var home: Rect2i = Places.home_area(world, e)
	var place := Places.home_id(world, e)
	var open_now := open_tiles(world, defs, place)
	var n := mini(most, open_now.size())
	if n <= 0 or not Clock.season(world.time, defs.config.calendar) in c.sow_seasons:
		return 0.0
	var got: Array = _seed_away(world, defs, e, home, n)
	var hours: float = got[1]
	var d: Dictionary = defs.get_def("processes", String(c.pid))
	var Work = Lazy.l("res://sim/systems/work.gd")
	for i in mini(n, int(got[0])):
		var p: Vector2i = open_now[i]
		world.ledger_change(String(c.seed), -int(Inventory.take(e.inventory, String(c.seed), 1).qty))
		sow_at(world, defs, e, p)
		Work.grow_skill(defs, e, String(d.get("skill", "")), float(d.labour_minutes) / 60.0)
		hours += float(d.labour_minutes) / 60.0
	return hours


## The hourly tier's arm for `sow_sward`: an hour's sowing (two tiles at the process's half an
## hour), or the seed put by for the autumn.
static func act_away(world, defs, e, j: Dictionary) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	if String(j.get("step", "")) == "sow":
		_sow_away(world, defs, e, maxi(1, int(60.0 / float(defs.get_def("processes", String(c.pid)).labour_minutes))))
	else:
		var home: Rect2i = Places.home_area(world, e)
		_seed_away(world, defs, e, home, SEED_KEEP)
		var n := Inventory.count(e.inventory, String(c.seed))
		if n > 0:
			Places.put_away_from(world, defs, e, home, e.inventory, String(c.seed), n)


## The day step and tier 3 (Chronicle._member_work): one of the household a day, with an hour to
## spare, sows up to DAY_TILES of the pens (seed from the pack, the stores or the land about home).
static func member_day(world, defs, e, hours: float, ctx: Dictionary) -> float:
	if hours < 1.0 or ctx.get("sward_done", false) or e.id == world.pc:
		return 0.0
	var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
	var j := job(world, defs, e, pri)
	if j.is_empty():
		return 0.0
	ctx["sward_done"] = true
	if String(j.step) != "sow":
		act_away(world, defs, e, j)
		return 0.5
	return minf(hours, _sow_away(world, defs, e, DAY_TILES))


# --- words ----------------------------------------------------------------------------------------

## The Do row's line for the sowing, beside a pen: which ground, how long, how it spreads.
static func sow_words(world, defs) -> String:
	var c := cfg(defs)
	if c.is_empty():
		return ""
	return "A tile of the pen sown: hay ground in about %d days' growing (not winter's), then it spreads through the pen in %s, never past the hurdles." % [
			int(c.days), Lazy.l("res://sim/systems/work.gd").list_words(c.seasons)]
