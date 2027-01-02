extends RefCounted
## 1.6 (land_shows_kind; docs/ASKS.md, the rest of the lead's table): what people gather, cut, cast, drill,
## and plant shapes the ground about them, beside what imprint.gd keeps. Nothing here asks what kind a village is.
##
##  - **Healers and dyers** (`drawn`): whoever gathers woundwort, woad, weld, or madder shakes the seed out.
##    While the ground isn't picked faster than it can bear, the plant runs wild in that square (SEED_ROUNDS
##    rounds and it is everywhere), and gives up to MORE as much again; picked over, it thins out instead;
##    left alone, half of it is gone in WILD_HALF days. It takes the room of the food that grew there: up to
##    LESS fewer roots in the meadow, or mushrooms under the trees.
##  - **Fishers and thatchers** (`bared`): reeds cut faster than they grow leave the bank bare, and the young
##    fish have nowhere to hide: up to BARE_LESS fewer fish in that square, until the reeds are left to grow.
##  - **Casters** (`glow`): land with a little of magic's strain on it is good ground for mushrooms, up to
##    GLOW_MORE as many again; past the strain people feel, the more there is the fewer, and the ground withers.
##  - **Farmers** (`hedges`): berry bushes come up along the edges of fields with a crop in, never two side by
##    side, so there is always a way in; none where nobody ploughs.
##  - **Drill** (`yard`): an hour at the yard or the butts treads the ground about it, and it goes to bare earth.
##    A village that means to fight clears the woods near it too, by its people's own work (Bent.clear_job).
##
## Driven by: nothing of its own. People gather herbs for the sick and dyes for their clothes, cut reeds for
## roofs, cast for what they need, drill to be safe, and plough to eat; the ground keeps the mark of it.
## Over-optimised: a village that lives by its dyes has pushed the food out of its meadows; one that thatches
## everything has no fish; one that casts past what the land bears has withered ground; one that ploughs all
## about it has berries and no room.
##
## State, whole numbers: the homestead's `ai.gone_wild` {process: {"square": [thousandths, day]}}; the hedges are
## wild young plantings as Wilding's are. The rest is read from what is saved already (Land's memory of the
## rounds taken, Strain, the footfall). Ties and cost: Land's yields (memoised by the hour), Strain, Wilding's
## day, Saplings, Paths; one look at a field a village a day; nothing a tick.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Land := preload("res://sim/systems/land.gd")

const WILDING := "res://sim/systems/wilding.gd"
const STRAIN := "res://sim/systems/strain.gd"
const PATHS := "res://sim/systems/paths.gd"

const KEY := "gone_wild"
const SEEDS := {"gather_woundwort": "dig_roots", "gather_woad": "dig_roots", "gather_weld": "dig_roots", "dig_madder": "forage_mushrooms"}   # what it takes the room of
const SEED_ROUNDS := 12.0    # rounds gathered in a square, within what it bears, that seed it all over
const WILD_HALF := 120.0     # days (two years) half of it is gone in, with nobody gathering there
const MORE := 0.5
const LESS := 0.35

const REEDS := "cut_thatch"
const FISH := "catch_fish"
const BARE_LESS := 0.4

const MUSHROOMS := "forage_mushrooms"
const GLOW_MORE := 0.4

const HEDGE_YEAR := 0.5      # a field's edge looked over: the chance a year a bush has come up at each spot of it
const YARD_STEPS := 6        # footsteps an hour's drill is, on each tile beside the yard
const NONE := {}


# --- what seeds itself -------------------------------------------------------------------------------

## How far `pid`'s plant has run wild in a square, 0..1.
static func wild(world, pid: String, cell: int) -> float:
	var home = world.entities.get(world.homestead)
	if home == null or not home.ai.has(KEY):
		return 0.0
	var got = home.ai[KEY].get(pid, NONE).get(str(cell))
	if got == null:
		return 0.0
	return float(got[0]) / 1000.0 * pow(0.5, float(maxi(0, Clock.day(world.time) - int(got[1]))) / WILD_HALF)


## How hard a square is worked by `pid`: the rounds taken a day there, against what it bears.
static func worked(world, defs, pid: String, cell: int) -> float:
	var sp: Array = Land.spec(defs, pid)
	if sp.is_empty():
		return 0.0
	var cap: float = Land.bears(world, defs, pid, cell)
	return Land.pressure(world, defs, pid, cell) / (float(sp[2]) / 24.0) / cap if cap > 0.0 else 0.0


## `rounds` of `pid` gathered in a square (Land.draw, every tier).
static func drawn(world, defs, pid: String, cell: int, rounds: float) -> void:
	if not SEEDS.has(pid):
		return
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	var v := wild(world, pid, cell)
	var r := worked(world, defs, pid, cell)
	v = v + (1.0 - v) * (1.0 - exp(-rounds / SEED_ROUNDS)) * (1.0 - r) if r <= 1.0 else v * exp(-rounds / SEED_ROUNDS * minf(4.0, r - 1.0))
	var all: Dictionary = home.ai.get(KEY, {})
	var per: Dictionary = all.get(pid, {})
	var n := roundi(v * 1000.0)
	if n > 0:
		per[str(cell)] = [n, Clock.day(world.time)]
	else:
		per.erase(str(cell))
	all[pid] = per
	home.ai[KEY] = all


## What it all does to a round's yield of `pid` in a square (Land._mult).
static func mult(world, defs, pid: String, cell: int) -> float:
	var m := 1.0
	if SEEDS.has(pid):
		m += MORE * wild(world, pid, cell)
	elif pid == "dig_roots" or pid == MUSHROOMS:
		var most := 0.0
		for s in SEEDS:
			if SEEDS[s] == pid:
				most = maxf(most, wild(world, s, cell))
		m -= LESS * most
		if pid == MUSHROOMS:
			m *= 1.0 + GLOW_MORE * glow(world, defs, Land.cell_centre(world, defs, cell))
	elif pid == FISH:
		m -= BARE_LESS * bared(world, defs, cell)
	return m


## The squares forgotten once nothing is left of them (Land._forget).
static func forget(world) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or not home.ai.has(KEY):
		return
	for pid in home.ai[KEY].keys():
		for k in home.ai[KEY][pid].keys():
			if wild(world, String(pid), int(k)) < 0.01:
				home.ai[KEY][pid].erase(k)
		if home.ai[KEY][pid].is_empty():
			home.ai[KEY].erase(pid)
	if home.ai[KEY].is_empty():
		home.ai.erase(KEY)


# --- banks, and strained ground ------------------------------------------------------------------------

## How bare the banks of a square are of reeds, 0..1: none while they are cut no faster than half what they bear.
static func bared(world, defs, cell: int) -> float:
	return clampf((worked(world, defs, REEDS, cell) - 0.5) / 1.5, 0.0, 1.0)


## How good a place's strain has made the ground for mushrooms, -1..1: best at the strain people begin to feel,
## worse with every bit past it.
static func glow(world, defs, p: Vector2i) -> float:
	var Strain = Lazy.l(STRAIN)
	if not Strain.any_strain(world):
		return 0.0
	var s: float = Strain.strain_of(world, Strain.place_at(world, defs, p))
	var from: float = maxf(0.001, float(Strain.cfg(defs).get("felt_from", 1.0)))
	return s / from if s <= from else 1.0 - 2.0 * Strain.severity_of(defs, s)


# --- the edges of the fields -----------------------------------------------------------------------------

## A field a village a week (Wilding.day): where a bush has come up along its edge: [Vector2i, ...], `room` at most.
static func hedges(world, defs, today: int, room: int) -> Array:
	var out := []
	if room <= 0:
		return out
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var W = Lazy.l(WILDING)
	var yd := Clock.year_days(defs.config.calendar)
	for k in world.map.places.size():
		if (today + k) % int(W.CREEP_DAYS) != 0:
			continue   # 1.7: once a week (Wilding.CREEP_DAYS)
		var pl: Dictionary = world.map.places[k]
		var pid := String(pl.id)
		if not world.place_ids.has(pid) or Places.members(world, pid).is_empty():
			continue
		var fields := []
		for s in Places.in_area(world, Places.area(world, pid)):
			if Farming.is_field(defs, s) and s.get("crop") is Dictionary and not s.crop.is_empty() and String(s.crop.get("failed", "")) == "":
				fields.append(s)
		if fields.is_empty():
			continue
		var f: Dictionary = fields[((today + k) / int(W.CREEP_DAYS)) % fields.size()]
		var fp: Array = defs.get_def("structures", String(f.type)).footprint
		var r := Rect2i(int(f.pos[0]), int(f.pos[1]), int(fp[0]), int(fp[1]))
		var chance: float = W.per_visit(HEDGE_YEAR, float(fields.size() * int(W.CREEP_DAYS)), yd)
		var keep := {}
		for y in range(r.position.y - 1, r.end.y + 1):
			for x in range(r.position.x - 1, r.end.x + 1):
				var p := Vector2i(x, y)
				if r.has_point(p) or not world.map.in_bounds(p) or out.size() >= room:
					continue
				if W.roll(world, y * int(world.map.width) + x, today, 7) < chance and _takes(world, defs, pid, p, r, out, keep):
					out.append(p)
	return out


## Whether a bush may come up at `p`, on the edge of the field `r`: open ground nobody walks or means to use, with
## nothing beside it but the field itself.
static func _takes(world, defs, pid: String, p: Vector2i, r: Rect2i, new: Array, keep: Dictionary) -> bool:
	var i: int = p.y * int(world.map.width) + p.x
	if not world.map.terrain_at(p) in ["grass", "meadow"] or world.paths.has(i) or world.path_plans.has(i) \
			or int(world.footfall.get(i, 0)) >= int(Lazy.l(PATHS).cfg(defs).fade) or Lazy.l("res://sim/systems/salt.gd").share_at(world, p) > 0.0:
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			if q in new or not r.has_point(q) and (world.built_over(q) or world.structure_at(q) != null or world.map.has_tag(q, "berries")):
				return false
	for pl in world.plans:
		var fp: Array = defs.get_def("structures", String(pl.type)).footprint
		if Rect2i(int(pl.pos[0]), int(pl.pos[1]), int(fp[0]), int(fp[1])).has_point(p):
			return false
	if keep.is_empty():
		keep["w"] = {}
		for q in Lazy.l(PATHS).network(world, defs, pid):
			keep.w[q] = true
	return not keep.w.has(p) and Lazy.l("res://sim/systems/graves.gd").ground_refusal(world, Rect2i(p, Vector2i.ONE)) == ""


# --- the drill yard ----------------------------------------------------------------------------------------

## An hour's drill by `e` (Work._complete, in sight and out of it): the ground about the yard trodden.
static func yard(world, defs, e, pid: String) -> void:
	var s = Lazy.l("res://sim/systems/training.gd").station_at_home(world, defs, e, pid)
	if s == null:
		return
	var Paths = Lazy.l(PATHS)
	var fp: Array = defs.get_def("structures", String(s.type)).footprint
	var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			if not r.has_point(Vector2i(x, y)):
				Paths.trod(world, defs, Vector2i(x, y), int(Paths.STEP) * YARD_STEPS)


# --- words ---------------------------------------------------------------------------------------------------

const PLANTS := {"gather_woundwort": "Woundwort", "gather_woad": "Woad", "gather_weld": "Weld", "dig_madder": "Madder"}

## For the inspector, "" for nothing much.
static func words(world, defs, p: Vector2i) -> String:
	var cell := Land.cell_of(world, defs, p)
	var out := PackedStringArray()
	var t: String = world.map.terrain_at(p)
	for pid in SEEDS:
		if wild(world, pid, cell) >= 0.25 and world.map.has_tag(p, String(Land.spec(defs, pid)[0])):
			out.append("%s has run wild here, and there are fewer %s." % [PLANTS[pid], "roots" if SEEDS[pid] == "dig_roots" else "mushrooms"])
	if (world.map.has_tag(p, "water") or world.map.has_tag(p, "reeds")) and bared(world, defs, cell) >= 0.2:
		out.append("The reeds are cut bare, so there are fewer fish.")
	if t == "forest" or t == "forest_floor":
		var g := glow(world, defs, p)
		if g >= 0.4:
			out.append("There's a little magic in the ground, and mushrooms like it.")
		elif g < -0.2:
			out.append("Magic has worn the land out, and few mushrooms come up.")
	return " ".join(out)
