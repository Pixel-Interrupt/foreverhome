extends RefCounted
## Saplings and berry bushes (0.54; playtest: "the inverse [of grubbing stumps] - 'graft a sapling'
## or something. Get a tiny tree from a live tree that you can plant on grass and then grows into
## a big tree. Cultivating berry bushes would be cool too").
##
## Taking: processes of kind "take" (data/processes/gathering.json): Take a sapling in standing
## woods (`requires.standing`: not ground felled, cut over or chopped), Take berry cuttings at a
## thicket not picked bare. What they give wilts in about a week (the items' `spoilage`).
##
## Planting: a structure with `grows` (data/structures/plantings.json: the young tree, the young
## berry bush), laid out through Build like any other, its one input the sapling or a cutting.
## `build.on` keeps it to grass or meadow and `build.seasons` to spring (0.94; it was spring and autumn) (frozen or
## summer-dry ground won't take it): Building.placement_problem and Building.start ask. It stands
## on its tile while it grows (drawn, saved: `planted`, `by` on the structure).
##
## Growing (`day`, once a day: Sim's day turn after Farming.day, and Chronicle.day in a skip):
## at `grows.days` the structure goes and the tile is that ground for good (`Work.work_out`, kept
## on load by Work.reapply_worked): a young tree is woods after two years (120 days), a young bush
## a berry thicket after one (60), which bears from the next summer (`grows.bears`: the gathering
## waits there until that season begins). While younger than `frost.until_days` (its first
## winter), each winter day it dies with chance `per_degree` x the degrees the night's low
## (Farming.coldest_today: the season's curve, the day's swing, a lean year's cold) is below
## `below_c`: continuous, no switch. No draw on world.rng without a young planting in winter.
##
## Tending (0.54.1; playtest: "frost, drought, tending, chores"): as a field's crop, a young
## planting wants a hand every `tending.every_days` while younger than `tending.until_days`
## (`due_at`: rain waters it for Farming.RAIN_DAYS, a summer drought shortens the interval to
## the climate's drought_tend_days; nothing under the winter's snow). Overdue, it counts a day of
## neglect (it grows at half pace: `grown_days`) and dies with chance `wither.per_day` x the days
## overdue + `wither.per_degree` x the day's warmest above `wither.hot_c` x how dry the spell is
## (`wither_chance`): continuous, no switch; a draw only for an overdue planting. Anyone tends
## any planting (the process with `tends_planting`, beside it: `tend`); another household's
## earns its people's regard as a hand at their field does (Kindness.lent_a_hand).
##
## Villagers (needs and intents, PC parity): a household wants berry thickets and woods about
## home as a field want is driven (`target`, from the data's `grows.want`): bushes for a share of
## its eating (its mouths, no more than its hands, x what a thicket bears a year), woods for its
## hearths' firewood (what the fires burn a year over what a tile of woods gives back) and a few
## tiles a mouth (poles, forage, game); weighted by the village's ways (`bent_mult`, the themes'
## `plant` effect: hearth and the woods more, stone and iron next to none) and by the place itself
## (`vary`, a hash of the world's seed and the place id: +-VARY). Short of it they plant: a low
## chore (PLANT_SCORE, below every real want), in the bubble (`chore`/`act`: take, carry, lay the
## plan, plant), an hour at a time away (`hour_away`) and in the day step and tier 3 with spare
## hours (`member_day`). They tend their own (`owner`: the place nearest, within REACH) as a
## chore above an aim (`tend_chore`/`tend_act`, `tend_hour`, `tend_day`; the chore board's
## "tend_plantings").

const Nature := preload("res://sim/core/nature.gd")   # 0.99 (nature_jitter)
const Lazy := preload("res://sim/core/lazy.gd")
const Why := preload("res://sim/core/why.gd")   # 1.3 (report_parity): the debug tally of work done
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")

const ORCHARD := "res://sim/systems/orchard.gd"   # 1.5: what is only a fruit tree's
const OAK := "res://sim/systems/oaksong.gd"   # 0.95: Oaksinging's stump song
const REACH := 16             # tiles round a home's area that are "about home"
const TAKE_REACH := 40        # ...and how far a household goes for a sapling or cuttings (away: any such ground this near will do)
const FELLING := ["fell_timber", "cut_poles", "chop_firewood"]   # what leaves woods cut over (they grow back by themselves in a season or two)
const PLANT_SCORE := 0.15     # the chore: below an aim (0.2), every household want and (0.54.1) laying paths (0.18)
const PLANT_MOST := 1.25      # ...x the village's ways at most (0.1875: still below an aim)
const VARY := 0.25            # 0.54.1: each place wants up to this much more or less than another like it (a hash, not a draw)
const TEND_SCORE := 0.24      # 0.54.1: tending what they planted: above an aim (it dies untended), below the larder and the household's wants
const TEND_LATE := 0.1        # ...and up to this much more as it comes due (0.63: was 0.06, reached a whole interval overdue)
const TEND_LATE_DAYS := 1.0   # 0.63: rising over the day before it is due, at its most once due (the day's turn counts neglect from then)
const TEND_EACH := 4          # 0.63: another of the household lends a hand for every this many due beyond those already at it
const TEND_WALK_HOURS := 0.1  # away: the going between plantings, each
const SITE_LOOK := 40         # candidate sites tried against Building.placement_problem, best first
const SITE_RANK := 1 << 20     # 0.74: a site's score as a sort key (SITE_RANK less it: never below 0)
const OF_HOME := "#of_home"  # (world._plantings: every planting by the place that tends it)
const NO := {}
const NO_LIST := []


# --- the data -----------------------------------------------------------------------------

static var _cfg_for = null
static var _cfg := {}

## {types: [structure ids with grows], kinds: {"berries"|"woods"|a fruit's ("apples"): {type, item, take, takes, food, fuel}},
## of: {type: kind}, tend: the tending process id or ""}. `food`: nutrition a tile of what it
## grows into bears a year (its `bears` gathering: qty x nutrition x its season's days over its
## regrowth); `fuel`: fuel items a tile gives back a year (the gathering of that ground that
## yields fuel, all year over its regrowth).
static func cfg(defs) -> Dictionary:
	if _cfg_for == defs:
		return _cfg
	var out := {"types": [], "kinds": {}, "of": {}, "tend": ""}
	for pid in defs.ids("processes"):
		if defs.get_def("processes", pid).get("tends_planting", false):
			out.tend = pid
			break
	for id in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if not d.has("grows") or not d.has("build"):
			continue
		out.types.append(id)
		var tags: Array = defs.get_def("terrain", String(d.grows.into)).get("tags", NO_LIST)
		var kind := "berries" if "berries" in tags else ("woods" if "forest" in tags else "")
		if "fruit" in tags:   # 1.5 (systems/orchard.gd): by the fruit, its ground's own tag
			for t in tags:
				if String(t) != "fruit":
					kind = String(t)
		var item := String(d.build.inputs[0].item) if not d.build.inputs.is_empty() else ""
		var takes := []
		for pid in defs.ids("processes"):
			var pd: Dictionary = defs.get_def("processes", pid)
			if String(pd.get("kind", "")) == "take" and pd.outputs.any(func(o): return String(o.item) == item):
				if pd.requires.has("wild_share"):   # 1.5: a wild fruit tree, when there is none grown
					takes.append(String(pid))
				else:
					takes.push_front(String(pid))
		var take := String(takes[0]) if not takes.is_empty() else ""
		if kind != "" and item != "" and take != "" and not out.kinds.has(kind):
			out.kinds[kind] = {"type": id, "item": item, "take": take, "takes": takes, "food": _yearly(defs, d, tags, "nutrition"), "fuel": _yearly(defs, d, tags, "fuel")}
			out.of[id] = kind
	_cfg = out
	_cfg_for = defs
	return out


## What a tile of the ground a planting grows into gives a year of `prop` ("nutrition": its
## `bears` gathering's outputs; "fuel": the gathering on that ground whose outputs burn), or 0.
static func _yearly(defs, d: Dictionary, tags: Array, prop: String) -> float:
	var cal: Dictionary = defs.config.calendar
	var pids: Array = []
	if prop == "nutrition":
		if d.grows.has("bears"):
			pids = [String(d.grows.bears.process)]
	else:
		pids = defs.ids("processes")
	for pid in pids:
		var pd: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = pd.get("requires", NO)
		if String(pd.get("kind", "")) != "gather" or not String(req.get("terrain_tag", "")) in tags or not pd.has("depletes_source"):
			continue
		var per := 0.0
		for o in pd.outputs:
			per += float(o.qty) * float(defs.get_def("items", String(o.item)).get("properties", NO).get(prop, 0.0))
		if per <= 0.0:
			continue
		if prop == "fuel":
			per = 0.0
			for o in pd.outputs:   # (the household's fuel is counted in items: Priorities.fuel_in)
				if float(defs.get_def("items", String(o.item)).get("properties", NO).get("fuel", 0.0)) > 0.0:
					per += float(o.qty)
		var days := float(req.get("season", cal.seasons).size() * int(cal.season_days))
		return per * maxf(1.0, days / float(pd.depletes_source.regrows_after_days))   # (1.5: a crop once a year is a whole one)
	return 0.0


static func is_planting(defs, type: String) -> bool:
	return defs.get_def("structures", type).has("grows")


## 0.54: the village's ways weight this (systems/bent.gd). 0.54.1 (playtest: "hearth- and
## hunting/woods-bent villages plant more, mining/construction ('chaos dwarf') villages next to
## none"): 1 + the themes' `plant` effect (hearth +1 and the woods +1 a strength, stone and iron
## -1.5), from the strengths as its people's sayings push them (Bent.pushed: woodsmen missing
## the trees plant more), never below 0: a village of stone and iron at strength 2/3 or more
## plants nothing. The same for both kinds ("berries" or "woods").
## 1.5: and the effect a planting's `want.ways` names (fruit: `fields`, so farming villages have orchards).
static func bent_mult(world, defs, place_id: String, kind: String) -> float:
	var c := cfg(defs)
	var ways := String(defs.get_def("structures", String(c.kinds[kind].type)).grows.get("want", NO).get("ways", "")) if c.kinds.has(kind) else ""
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var st: Dictionary = Bent.pushed(world, defs, place_id)
	var v := 0.0
	for th in st:
		var fx: Dictionary = Bent._tdefs.get(th, NO).get("effects", NO)
		v += float(st[th]) * (float(fx.get("plant", 0.0)) + (maxf(0.0, float(fx.get(ways, 0.0))) if ways != "" else 0.0))
	return maxf(0.0, 1.0 + v)


## 0.54.1 (playtest: "vary it a bit"): this place's own leaning to plant, 1 +- VARY, from a hash of
## the world's seed and the place id (not world.rng: the same world wants the same, replayed or
## reloaded; another world's Eastmere may want more or less).
static func vary(world, place_id: String) -> float:
	var h: int = ("%d|%s" % [int(world.world_seed), place_id]).md5_text().substr(0, 4).hex_to_int()   # (String.hash's low bits bunch for names alike)
	return 1.0 + VARY * (2.0 * float(h) / 65535.0 - 1.0)


## 0.54.1: the tiles of `kind` ("berries" or "woods") a home wants about it, as Priorities'
## fields want is driven: the data's `grows.want` of its planting. `share` of its eating from
## what a tile bears (its mouths, no more than its hands: Priorities.fields_wanted's shape),
## `fuel` x its hearths' burning a year over what a tile gives back, `a_head` tiles a mouth (no
## more than its hands); x the village's ways and the place's own leaning. 0 with nobody home.
static func target(world, defs, place_id: String, kind: String) -> int:
	var c := cfg(defs)
	if not c.kinds.has(kind):
		return 0
	var k: Dictionary = c.kinds[kind]
	var want: Dictionary = defs.get_def("structures", String(k.type)).grows.get("want", NO)
	var Priorities = Lazy.l("res://sim/systems/priorities.gd")
	var people: Array = Priorities.members(world, place_id)
	if want.is_empty() or people.is_empty():
		return 0
	var year_s := float(Clock.year_seconds(defs.config.calendar))
	var workers := 0
	for o in people:
		if float(world.time - int(o.born)) / year_s >= Priorities.WORK_FROM_YEARS:
			workers += 1
	var heads := float(mini(people.size(), maxi(1, workers)))
	var year := float(Clock.year_days(defs.config.calendar))
	var n := 0.0
	if float(want.get("share", 0.0)) > 0.0 and float(k.food) > 0.0:
		n += float(want.share) * heads * Priorities._per_day(defs, "nutrition") * year / float(k.food)
	if float(want.get("fuel", 0.0)) > 0.0 and float(k.fuel) > 0.0:
		n += float(want.fuel) * Priorities.burn_per_day(world, defs, Places.area(world, place_id)) * year / float(k.fuel)
	n += float(want.get("a_head", 0.0)) * heads
	return roundi(n * bent_mult(world, defs, place_id, kind) * vary(world, place_id))


# --- growing ------------------------------------------------------------------------------

## Once a day (Sim's day turn after Farming.day; Chronicle.day in a skip): plantings grow into
## their ground, die of a hard frost in their first winter, or (0.54.1) wither untended.
static func day(world, defs) -> void:
	var season := Clock.season(world.time, defs.config.calendar)
	var cold := INF
	var warm := -INF
	var known := false
	var wet: bool = Lazy.l("res://sim/systems/farming.gd").rains(world, defs)
	var gone := []
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", String(s.type))
		if not d.has("grows"):
			continue
		if not s.has("planted"):
			s["planted"] = world.time   # (one put up some other way: its clock starts now)
			continue
		var g: Dictionary = d.grows
		var wild: bool = s.has("wild")   # 0.95 (systems/wilding.gd): come up by itself, nobody's: never tended, no neglect
		if g.has("tending") and not s.has("tended") and not wild:
			s["tended"] = world.time   # (0.54.1: one planted before tending: its clock starts now)
		var age := float(world.time - int(s.planted)) / float(Clock.DAY)
		if Lazy.l("res://sim/systems/salt.gd").blights(world, Vector2i(int(s.pos[0]), int(s.pos[1]))):   # 0.77: salted ground (systems/salt.gd)
			gone.append([s, "salt", 0.0])
			continue
		if g.has("tending") and age < float(g.tending.until_days) and not wild:
			if season == "winter":
				s["tended"] = world.time   # dormant under the snow: nothing to tend, and the clock starts again in spring
			else:
				if wet:
					s["watered"] = world.time
				if world.time > due_at(world, defs, s):
					s["neglect"] = int(s.get("neglect", 0)) + 1
					if warm == -INF:
						warm = warmest_today(world, defs)
					var pw := wither_chance(world, defs, s, warm)
					if pw > 0.0 and world.rng.randf() < pw:
						gone.append([s, "withered", warm])
						continue
		if g.has("frost") and season == "winter" and age < float(g.frost.until_days):
			if not known:
				cold = Lazy.l("res://sim/systems/farming.gd").coldest_today(world, defs)
				known = true
			var p := frost_chance(g, cold)
			if p > 0.0 and world.rng.randf() < p:
				gone.append([s, "frost", cold])
				continue
		if age >= grown_days(defs, s):
			gone.append([s, "grew", 0.0])
	for x in gone:
		var s: Dictionary = x[0]
		var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
		var by: int = int(s.get("by", -1))
		var who := [by] if world.entities.has(by) else []
		world.structures.erase(s)
		if s.has("wild"):   # 0.95: a wild one comes and goes unremarked (the ground changes as any planting's)
			if String(x[1]) == "grew":
				var gw: Dictionary = defs.get_def("structures", String(s.type)).grows
				Work.work_out(world, defs, at, String(gw.into))
				if gw.has("bears"):
					var bp := String(gw.bears.process)
					if not world.depleted.has(bp):
						world.depleted[bp] = {}
					world.depleted[bp][at] = next_season_start(world, defs, String(gw.bears.from))
			continue
		if String(x[1]) == "salt":
			world.record("planting_died", who, {"type": String(s.type), "x": at.x, "y": at.y, "why": "salt", "by": by})
			continue
		if String(x[1]) == "frost":
			world.record("planting_died", who, {"type": String(s.type), "x": at.x, "y": at.y, "why": "frost", "c": roundi(float(x[2])), "by": by})
			continue
		if String(x[1]) == "withered":   # 0.54.1: untended; "dry" when the heat and the dry spell had a hand in it
			var hot := _heat(world, defs, s, float(x[2])) > 0.0
			world.record("planting_died", who, {"type": String(s.type), "x": at.x, "y": at.y, "why": "dry" if hot else "neglect",
					"days": roundi(overdue_days(world, defs, s)), "c": roundi(float(x[2])), "by": by})
			continue
		var g: Dictionary = defs.get_def("structures", String(s.type)).grows
		Work.work_out(world, defs, at, String(g.into))
		if g.has("bears"):   # a new thicket bears from the next summer
			var pid := String(g.bears.process)
			if not world.depleted.has(pid):
				world.depleted[pid] = {}
			world.depleted[pid][at] = next_season_start(world, defs, String(g.bears.from))
		world.record("planting_grew", who, {"type": String(s.type), "into": String(g.into), "x": at.x, "y": at.y, "by": by})
	if not gone.is_empty():
		world.index_structures(defs)
	Lazy.l(ORCHARD).day(world, defs)   # 1.5: a late frost on the fruit trees' blossom


## 0.57 (a hook for wildlife that eats young plantings: herd057's rabbits and deer): `s` is lost
## where it stands, as frost or withering lose one: the structure goes (the route grid and the view
## follow), event `planting_died` {type, x, y, why, by} + `extra` (e.g. why "eaten", animal "deer":
## EventText words it). Not for the day's own frost and withering (`day` batches those).
static func lose(world, defs, s: Dictionary, why: String, extra := {}) -> void:
	if not world.structures.has(s):
		return
	var by: int = int(s.get("by", -1))
	var data := {"type": String(s.type), "x": int(s.pos[0]), "y": int(s.pos[1]), "why": why, "by": by}
	data.merge(extra)
	world.structures.erase(s)
	world.index_structures(defs)
	world.record("planting_died", [by] if world.entities.has(by) else [], data)


## 0.54.1: the days a planting takes to grow: its `grows.days`, and half a day more for each day
## it went untended (a neglected crop grows at half pace).
## 0.96: a sapling sung far from the singer's home (`wild` WILD_SUNG, systems/oaksong.gd) grows wild,
## WILD_SLOW times as long.
const WILD_SUNG := 2
const WILD_SLOW := 1.5

static func grown_days(defs, s: Dictionary) -> float:
	return float(defs.get_def("structures", String(s.type)).grows.days) * (WILD_SLOW if int(s.get("wild", 0)) == WILD_SUNG else 1.0) * Nature.mult(int(s.get("id", 0)), 2, Nature.GROW) + 0.5 * float(s.get("neglect", 0))   # (0.99 nature_jitter: each its own pace)


# --- tending (0.54.1) -----------------------------------------------------------------------

static func _tending(defs, type: String) -> Dictionary:
	return defs.get_def("structures", type).get("grows", NO).get("tending", NO)


## Whether a planting is still young enough to want a hand (under `tending.until_days`).
static func wants_tending(world, defs, s: Dictionary) -> bool:
	if s.has("wild"):
		return false   # 0.95: nobody's to tend
	var t := _tending(defs, String(s.type))
	return not t.is_empty() and float(world.time - int(s.get("planted", world.time))) / float(Clock.DAY) < float(t.until_days)


## When a young planting starts to count days of neglect (game seconds), as a field's crop
## (Farming.due_at): its interval from the last tending, shortened in a summer drought; a rain
## waters it for Farming.RAIN_DAYS, never past RAIN_MOST times the interval from a hand's tending.
static func due_at(world, defs, s: Dictionary, dry = null) -> int:   # (0.79: `dry`, the drought read once by a caller over many)
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var every := float(_tending(defs, String(s.type)).get("every_days", 5.0))
	if (bool(dry) if dry != null else Lazy.l("res://sim/systems/weather.gd").drought(world, defs)):
		every = minf(every, float(defs.config.climate.weather.drought_tend_days))
	var tended: int = int(s.get("tended", s.get("planted", world.time)))
	every *= Nature.mult(tended + int(s.get("id", 0)), 3, Nature.TEND)   # 0.99 (nature_jitter): a little more or less, each time
	var by_hand: int = tended + int(every * Clock.DAY)
	var by_rain: int = mini(int(s.get("watered", -(1 << 40))) + Farming.RAIN_DAYS * Clock.DAY, tended + int(Farming.RAIN_MOST * every * Clock.DAY))
	return maxi(by_hand, by_rain)


## Whether it wants tending now (a day before it would count as neglected, as a field), in a
## season it grows in.
static func tending_due(world, defs, s: Dictionary) -> bool:
	return wants_tending(world, defs, s) and Clock.season(world.time, defs.config.calendar) != "winter" \
			and world.time >= due_at(world, defs, s) - Clock.DAY


## Days past its tending (0 while it isn't overdue).
static func overdue_days(world, defs, s: Dictionary) -> float:
	return maxf(0.0, float(world.time - due_at(world, defs, s)) / float(Clock.DAY))


## Today's warmest air temperature (Weather's curve at its warmest hour, with today's swing).
static func warmest_today(world, defs) -> float:
	var Weather = Lazy.l("res://sim/systems/weather.gd")
	return Weather.air_temp(world, defs, Clock.day(world.time) * Clock.DAY + int(Weather.WARMEST_HOUR * Clock.HOUR))


## The heat's part of a day's withering: `per_degree` x the degrees the day's warmest stands above
## `hot_c`, x how far into a dry spell (fair days in a row over the climate's drought_days, 0..1).
static func _heat(world, defs, s: Dictionary, warm: float) -> float:
	var wi: Dictionary = _tending(defs, String(s.type)).get("wither", NO)
	if wi.is_empty():
		return 0.0
	var dry := clampf(float(world.weather.get("dry", 0)) / maxf(1.0, float(Lazy.l("res://sim/systems/climate.gd").drought_days(world, defs))), 0.0, 1.0)   # 1.0: the map's band
	return float(wi.per_degree) * maxf(0.0, warm - float(wi.hot_c)) * dry


## The day's chance an overdue planting withers and dies, at a day's warmest of `warm` °C:
## `per_day` x the days overdue, + the heat's part (`_heat`). 0 while it isn't overdue.
static func wither_chance(world, defs, s: Dictionary, warm: float) -> float:
	var wi: Dictionary = _tending(defs, String(s.type)).get("wither", NO)
	var od := overdue_days(world, defs, s)
	if wi.is_empty() or od <= 0.0:
		return 0.0
	return clampf(float(wi.per_day) * od + _heat(world, defs, s, warm), 0.0, 1.0)


## The place a planting is reckoned to (whose regard tending it earns, whose household tends
## it): the place whose area lies nearest it, within REACH; "" when none does.
static func owner(world, s: Dictionary) -> String:
	var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var best := ""
	var best_gap := REACH + 1
	for pl in world.map.places:
		var a: Rect2i = pl.area
		if a.size == Vector2i.ZERO:
			continue
		var gap: int = maxi(maxi(a.position.x - p.x, p.x - (a.end.x - 1)), maxi(a.position.y - p.y, p.y - (a.end.y - 1)))
		if gap < best_gap:
			best_gap = gap
			best = String(pl.id)
	return best


## The plantings a home tends (`owner` is it), in id order: kept while the structures, the
## world's ids and the map's places are as they were.
static func of_home(world, defs, place_id: String) -> Array:
	var key := [world.structures.size(), world.next_id, world.map.places.size()]
	var m: Dictionary = world._plantings.get(OF_HOME, NO)
	if m.is_empty() or m.key != key:
		var by := {}
		for s in world.structures:
			if defs.get_def("structures", String(s.type)).has("grows") and not s.has("wild"):   # (0.95: a wild one is nobody's)
				var o := owner(world, s)
				if not by.has(o):
					by[o] = []
				by[o].append(s)
		m = {"key": key, "by": by}
		world._plantings[OF_HOME] = m
	return m.by.get(place_id, NO_LIST)


## The planting of a home most in want of tending now (soonest due; the lower id on a tie), or null.
static func most_due(world, defs, place_id: String):
	var best = null
	var best_at := 0
	var list: Array = of_home(world, defs, place_id)
	if list.is_empty() or Clock.season(world.time, defs.config.calendar) == "winter":
		return null   # 0.79 (speed): tending_due's season and drought, read once for all of them
	var dry: bool = Lazy.l("res://sim/systems/weather.gd").drought(world, defs)
	for s in list:
		if not wants_tending(world, defs, s):
			continue
		var at := due_at(world, defs, s, dry)
		if world.time < at - Clock.DAY:
			continue
		if best == null or at < best_at:
			best = s
			best_at = at
	return best


## The planting beside `e` a tending acts on: of those that want a hand now (`tending_due`), the
## one most overdue (soonest due), else null. 0.57 (playtest: "Only show 'Tend the young planting'
## in Do when it's actually needed... Once a planting no longer needs tending, the action
## shouldn't keep repeating endlessly"): it was any planting still young enough to want tending
## some day, so the Do row stood beside every young planting and a tending repeated on one just
## tended, round after round. Now the row is there only while one beside wants it, and a tending
## goes on to the next beside that does, then stops: the rule villagers tend by (`most_due`).
static func tend_target(world, defs, e):
	if e.pos == null:
		return null
	var best = null
	for s in world.structures:
		if not defs.get_def("structures", String(s.type)).has("grows") or not Places.touches(defs, s, e.pos):
			continue
		if not tending_due(world, defs, s):
			continue
		if best == null or due_at(world, defs, s) < due_at(world, defs, best):
			best = s
	return best


## 0.57: a planting beside `e` still young enough to want tending some time (soonest due), or null.
static func young_beside(world, defs, e):
	if e.pos == null:
		return null
	var best = null
	for s in world.structures:
		if defs.get_def("structures", String(s.type)).has("grows") and Places.touches(defs, s, e.pos) and wants_tending(world, defs, s):
			if best == null or due_at(world, defs, s) < due_at(world, defs, best):
				best = s
	return best


## 0.57: the Do sheet's line under the tending: which planting, how it stands, and how often a
## young one wants a hand (playtest: "Planting a sapling says 'tend every day', but after tending it
## says 'every 5 days'. Which is it?": every `tending.every_days` through its first
## `tending.until_days`, oftener in a drought; one word for it everywhere, from the data).
static func tend_words(world, defs, e) -> String:
	var s = tend_target(world, defs, e)
	if s == null:
		return ""
	var n := 0
	for o in world.structures:
		if o != s and defs.get_def("structures", String(o.type)).has("grows") and Places.touches(defs, o, e.pos) and tending_due(world, defs, o):
			n += 1
	var od := overdue_days(world, defs, s)
	var state := ("Untended %s past its time: it grows slowly and may wither." % ("a day" if od < 1.5 else "%d days" % roundi(od))) if od > 0.0 else "Due: it wants a hand today."
	var t := _tending(defs, String(s.type))
	return "%s It wants one every %d days through its first %d (every %d in a drought; rain spares it a few).%s" % [state, int(t.every_days), int(t.until_days),
			int(defs.config.climate.weather.get("drought_tend_days", 2)), (" Then the %s more beside you that want it." % ("one" if n == 1 else str(n))) if n > 0 else ""]


## 1.0.1 (playtest: "Holy shit that's a long notification"): the toast for a planting set in the
## ground, in the designer's words: "Planted, will be a forest in about 2 years. Tend every 5 days
## (or more often during droughts) or it may wither."
static func planted_words(world, defs, type: String) -> String:
	var gd: Dictionary = defs.get_def("structures", type).get("grows", {})
	var yd: int = Clock.year_days(defs.config.calendar)
	var when := "a year" if int(gd.get("days", 0)) <= yd else "%d years" % roundi(float(gd.get("days", 0)) / yd)
	var into := String(defs.get_def("terrain", String(gd.get("into", ""))).get("label", "grown")).to_lower()
	var t := _tending(defs, type)
	var tend := (" Tend every %d days (or more often during droughts) or it may wither." % int(t.every_days)) if not t.is_empty() else ""
	return "Planted, will be a %s in about %s.%s" % [into, when, tend]


## 0.57: "A young tree wants a hand every 5 days through its first 60 (every 2 in a summer drought)."
static func often_words(world, defs, type: String) -> String:
	var t := _tending(defs, type)
	if t.is_empty():
		return ""
	var dr := int(defs.config.climate.weather.get("drought_tend_days", 2))
	return "A %s wants a hand every %d days through its first %d (every %d in a summer drought; rain spares it a few days)." % [
			String(defs.get_def("structures", type).label).to_lower(), int(t.every_days), int(t.until_days), dr]


## Why the tending can't be done beside `e` ("" if it can). Work.check asks.
static func tend_refusal(world, defs, e) -> String:
	if Clock.season(world.time, defs.config.calendar) == "winter":
		return "It's resting under the winter: nothing to tend till spring."
	if tend_target(world, defs, e) == null:
		var y = young_beside(world, defs, e)
		if y != null:   # 0.57: young, but tended lately (or rained on)
			var left := float(due_at(world, defs, y) - Clock.DAY - world.time) / float(Clock.DAY)
			return "No need yet: the %s wants a hand in %s." % [String(defs.get_def("structures", String(y.type)).label).to_lower(),
					"a day" if left <= 1.0 else "%d days" % ceili(left - 1e-9)]
		return "It's past needing a hand: it will grow on by itself now."
	return ""


## The tending done (Work._complete): the planting beside `e` most in want of it is tended now.
## Another household's: they think the better of `e`, as for a hand at their field.
static func tend(world, defs, e) -> void:
	var s = tend_target(world, defs, e)
	if s == null:
		return
	_tended(world, defs, e, s)
	if e.id == world.pc:
		world.record("tended_planting", [e.id], {"type": String(s.type), "x": int(s.pos[0]), "y": int(s.pos[1]),
				"days": maxi(1, ceili(float(due_at(world, defs, s) - world.time) / float(Clock.DAY) - 1e-9)),
				"drought": Lazy.l("res://sim/systems/weather.gd").drought(world, defs)})   # (0.97: a drought already on is said, not "sooner if a dry spell sets in")   # 0.57: when it is due again, drought or rain (was the data's interval whatever the weather)


static func _tended(world, defs, e, s: Dictionary) -> void:
	s["tended"] = world.time
	if Why.on:   # 1.3 (report_parity, debug builds only): a villager's tending records no event
		Why.by(world, e, "tend_planting")
	var theirs := owner(world, s)
	if theirs != "" and theirs != Places.home_id(world, e):
		Lazy.l("res://sim/systems/kindness.gd").lent_a_hand(world, e, theirs, false)


## The bubble's option (AI.choose): one of the household at a time, by day, to the planting of
## home most in want of it. {} when none wants a hand.
static func tend_chore(world, defs, e) -> Dictionary:
	if e.id == world.pc or e.in_break or e.pos == null or cfg(defs).tend == "" or Clock.daylight(world.time, defs.config.calendar) <= 0.0:
		return NO
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or of_home(world, defs, home).is_empty():
		return NO
	# 0.63 (finding 21: the homestead's young berry bushes, 17 of them, two days apart in a dry spell,
	# showed 2-3 days' neglect): one of the household at them was all they ever spared, a bush a trip,
	# and the chore stayed below every want until a whole interval overdue. Now another lends a hand
	# for every TEND_EACH due beyond those already at it, it rises to its most as it falls due, and a
	# trip tends every one beside them that wants it (tend_act's repeat).
	var at := 0
	for o in Places.members(world, home):
		if o != e and o.alive and String(o.ai.get("goal", "")) == "tend_planting":
			at += 1
	var s = most_due(world, defs, home)
	if s == null:
		return NO
	if at > 0 and due_count(world, defs, home) <= at * TEND_EACH:
		return NO
	return {"name": "tend_planting", "structure": int(s.id), "score": TEND_SCORE + TEND_LATE * clampf(1.0 - float(due_at(world, defs, s) - world.time) / (TEND_LATE_DAYS * Clock.DAY), 0.0, 1.0)}


## 0.63: how many of a home's plantings want tending now.
static func due_count(world, defs, place_id: String) -> int:
	var n := 0
	var list: Array = of_home(world, defs, place_id)
	if list.is_empty() or Clock.season(world.time, defs.config.calendar) == "winter":
		return 0   # 0.79 (speed): tending_due's season and drought, read once for all of them
	var dry: bool = Lazy.l("res://sim/systems/weather.gd").drought(world, defs)
	for s in list:
		if wants_tending(world, defs, s) and world.time >= due_at(world, defs, s, dry) - Clock.DAY:
			n += 1
	return n


## The bubble's arm (AI.act): to beside the planting, and the tending.
static func tend_act(world, defs, e, goal: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var s = null
	for x in of_home(world, defs, Places.home_id(world, e)):
		if int(x.id) == int(goal.get("structure", -1)):
			s = x
			break
	if s == null or not tending_due(world, defs, s):
		AI._idle(world, defs, e)
		return
	if Places.touches(defs, s, e.pos):
		if AI._do(world, defs, e, {"type": "work", "process": cfg(defs).tend, "repeat": true}) != "":   # 0.63: each one beside them that wants it
			AI._idle(world, defs, e)
		return
	var to := Places.beside(world, defs, s, e.pos)
	if to.x < 0 or not AI._walk(world, defs, e, to):
		AI._idle(world, defs, e)


## Away (the hourly tier, the day step, tier 3): `e` tends home's plantings that want it, as many
## as `hours` cover (each its labour and the going between). The hours used.
static func _tend_away(world, defs, e, hours: float) -> float:
	var pid: String = cfg(defs).tend
	var home := Places.home_id(world, e)
	if pid == "" or home == "" or Places.is_group_home(home):
		return 0.0
	var pd: Dictionary = defs.get_def("processes", pid)
	var each: float = float(pd.labour_minutes) / 60.0 / maxf(0.1, Needs.work_capacity(defs, e)) + TEND_WALK_HOURS
	var used := 0.0
	while used + each <= hours + 1e-6:
		var s = most_due(world, defs, home)
		if s == null:
			break
		_tended(world, defs, e, s)
		Work.Share.credit(world, defs, e, float(pd.labour_minutes) / 60.0)
		Work.grow_skill(defs, e, String(pd.get("skill", "")), float(pd.labour_minutes) / 60.0)
		used += each
	return used


## The hourly tier (Tiers.step): an hour of tending.
static func tend_hour(world, defs, e) -> void:
	_tend_away(world, defs, e, 1.0)


## The day step and tier 3 (Chronicle._member_work): with `hours` to spare, what wants tending
## (before any new planting). The hours used; -1 when nothing of home's wants a hand today.
static func tend_day(world, defs, e, hours: float) -> float:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or most_due(world, defs, home) == null:
		return -1.0
	return _tend_away(world, defs, e, hours)


## The day's chance a young planting dies of frost at a night's low of `cold` °C.
static func frost_chance(g: Dictionary, cold: float) -> float:
	if not g.has("frost"):
		return 0.0
	return clampf(float(g.frost.per_degree) * (float(g.frost.below_c) - cold), 0.0, 1.0)


## The game time the next `season` begins (a year on if it is that season now).
static func next_season_start(world, defs, season: String) -> int:
	var cal: Dictionary = defs.config.calendar
	var n: int = cal.seasons.size()
	var sd: int = int(cal.season_days)
	var k: int = cal.seasons.find(season)
	var d := Clock.day(world.time)
	var cur: int = (d / sd) % n
	var ahead: int = (k - cur + n) % n
	if ahead == 0:
		ahead = n
	return ((d / sd) + ahead) * sd * Clock.DAY


## Days until a planting is grown (0 when due), or -1 for something that doesn't grow.
static func days_left(world, defs, s: Dictionary) -> int:
	var d: Dictionary = defs.get_def("structures", String(s.type))
	if not d.has("grows"):
		return -1
	var age := float(world.time - int(s.get("planted", world.time))) / float(Clock.DAY)
	return maxi(0, ceili(grown_days(defs, s) - age))


## "planted by Hale 12 days ago; woods in about 108 days; a hard frost in its first winter may
## kill it." (the building sheet, the inspector)
static func words(world, defs, s: Dictionary) -> String:
	var d: Dictionary = defs.get_def("structures", String(s.type))
	if not d.has("grows"):
		return ""
	var age := int(world.time - int(s.get("planted", world.time))) / Clock.DAY
	var by = world.entities.get(int(s.get("by", -1)))
	var bits := PackedStringArray()
	var who := ("by " + (("you" if by.id == world.pc else String(by.name)) + " ")) if by != null else ""
	bits.append("planted %s%s" % [who, "today" if age <= 0 else ("yesterday" if age == 1 else "%d days ago" % age)])
	var left := days_left(world, defs, s)
	var into := String(defs.get_def("terrain", String(d.grows.into)).get("label", "")).to_lower()
	bits.append(("%s any day now" % into) if left <= 1 else ("%s in about %d days" % [into, left]))
	if tender(world, defs, s):
		bits.append("a hard frost in its first winter may kill it" if Clock.season(world.time, defs.config.calendar) != "winter" else "its first winter: a hard frost may kill it")
	var tw := tending_words(world, defs, s)
	if tw != "":
		bits.append(tw)
	return "; ".join(bits) + "."


## 0.54.1: "tended 2 days ago, wants a hand in 3 days" / "untended 4 days: it may wither" /
## "resting under the snow" / "" (past needing a hand).
static func tending_words(world, defs, s: Dictionary) -> String:
	if not wants_tending(world, defs, s):
		return ""
	if Clock.season(world.time, defs.config.calendar) == "winter":
		return "resting under the winter, nothing to tend till spring"
	var od := overdue_days(world, defs, s)
	if od > 0.0:
		return "untended %s past its time: it grows slowly and may wither" % ("a day" if od < 1.5 else "%d days" % roundi(od))
	var ago := int(world.time - int(s.get("tended", s.get("planted", world.time)))) / Clock.DAY
	var left := float(due_at(world, defs, s) - world.time) / float(Clock.DAY)
	var rain := " (the rain has watered it)" if s.has("watered") and Clock.day(int(s.watered)) == Clock.day(world.time) else ""
	# 0.57: "due" is when it would start to suffer (`due_at`); from a day before, it wants a hand
	# now (the Do sheet offers it, the map marks it), as a field does.
	return "tended %s%s, %s" % ["today" if ago <= 0 else ("yesterday" if ago == 1 else "%d days ago" % ago), rain,
			("wants a hand now (due %s)" % ("today" if left <= 0.5 else "tomorrow")) if tending_due(world, defs, s) else "due again in %s" % ("a day" if left <= 1.0 else "%d days" % ceili(left - 1e-9))]


## Whether a planting is still young enough for its first winter's frost to kill it.
static func tender(world, defs, s: Dictionary) -> bool:
	var g: Dictionary = defs.get_def("structures", String(s.type)).get("grows", NO)
	if not g.has("frost"):
		return false
	return float(world.time - int(s.get("planted", world.time))) / float(Clock.DAY) < float(g.frost.until_days)


# --- what a household wants ---------------------------------------------------------------

## A home's planting want: {kind, type, item, take, short} or {} (nothing wanted, out of season
## or nowhere to take it from). Kept for the day while nothing is built or planned.
static func want(world, defs, place_id: String) -> Dictionary:
	var m = _memo(world, place_id)
	if not m.has("want"):
		m["want"] = _want(world, defs, place_id)
	return m.want


## Kept while what they are worked out from stands: the day (the season, the day's turn that
## purges what has grown back), the buildings and plans, worked ground, paths, the marks of
## felling and picking (only ever added to between the day's turns), and (0.54.1) the
## household's number and the village's ways. Exactly what working them
## out again gives, so a reloaded world (which starts with none) goes on the same.
static func _memo(world, place_id: String) -> Dictionary:
	var marks := 0
	for pid in FELLING + ["forage_berries"]:
		marks = marks * 7919 + world.depleted.get(pid, NO).size()
	var key := [Clock.day(world.time), world.structures.size(), world.plans.size(), world.map.worked_sig.length(), world.paths_rev, marks,
			Places.members(world, place_id).size(), Lazy.l("res://sim/systems/bent.gd")._rev]   # (0.54.1: the target reads its people, its hearths and its ways)
	var m: Dictionary = world._plantings.get(place_id, NO)
	if m.is_empty() or m.key != key:
		m = {"key": key}
		world._plantings[place_id] = m
	return m


static func _want(world, defs, place_id: String) -> Dictionary:
	var c := cfg(defs)
	if c.kinds.is_empty() or Places.is_group_home(place_id):
		return NO
	var area := Places.area(world, place_id)
	if area.size == Vector2i.ZERO:
		return NO
	var counts := count_about(world, defs, place_id)
	var asked: Array = Lazy.l("res://sim/systems/undertakings.gd").trees_wanted(world, defs, place_id)   # 1.6 (trade_projects): the village's project
	if not asked.is_empty():
		return _with(c.kinds[asked[0]], String(asked[0]), int(asked[1]))
	if c.kinds.has("berries"):   # 0.54.1: what it wants (`target`), not a fixed dozen
		var short: int = target(world, defs, place_id, "berries") - int(counts.berries) - int(counts.young_berries)
		if short > 0 and int(counts.berry_source) > 0:
			return _with(c.kinds.berries, "berries", short)
	# 1.5 (systems/orchard.gd): fruit against the woods, whichever it is shorter of for what it wants (the
	# hearth's wood first when they are even), so a village short of sixty trees still sets out an orchard
	var fruit := NO
	var fruit_short := 0.0
	var outer := area.grow(TAKE_REACH).intersection(Rect2i(0, 0, world.map.width, world.map.height))
	for kind in Lazy.l(ORCHARD).cfg(defs).kinds:
		var wants: int = target(world, defs, place_id, String(kind))
		var short: int = wants - int(counts[kind]) - int(counts["young_" + String(kind)])
		if short > 0 and float(short) / wants > fruit_short and Lazy.l(ORCHARD).source_in(world, defs, String(kind), outer):
			fruit = _with(c.kinds[kind], String(kind), short)
			fruit_short = float(short) / wants
	if c.kinds.has("woods"):   # 0.54.1: its hearths' firewood and the woods' other gifts, not a fixed 60, nor only what it felled
		var short: int = target(world, defs, place_id, "woods") - int(counts.standing) - int(counts.young_woods)
		if short > 0 and int(counts.wood_source) > 0 and float(short) / maxi(1, target(world, defs, place_id, "woods")) >= fruit_short:
			return _with(c.kinds.woods, "woods", short)
	return fruit


static func _with(k: Dictionary, kind: String, short: int) -> Dictionary:
	var out := k.duplicate()
	out["kind"] = kind
	out["short"] = short
	return out


## What grows about a home (within REACH of its area): berry thicket tiles, standing woods
## (forest-tagged, not cut over), woods cut over (FELLING), ground grubbed to grass, the young
## plantings of each kind (standing or planned); and whether there is ground to take from
## within TAKE_REACH. Read off the ground as it is now (the map's tag masks are drawn once).
static func count_about(world, defs, place_id: String) -> Dictionary:
	var out := {"berries": 0, "standing": 0, "felled": 0, "grubbed": 0, "young_berries": 0, "young_woods": 0, "berry_source": 0, "wood_source": 0}
	var area := Places.area(world, place_id)
	var m = world.map
	var bounds := Rect2i(0, 0, m.width, m.height)
	var inner := area.grow(REACH).intersection(bounds)
	var outer := area.grow(TAKE_REACH).intersection(bounds)
	var berry_t := PackedByteArray()
	var forest_t := PackedByteArray()
	for tid in m.terrain_ids:
		var tags: Array = defs.get_def("terrain", tid).get("tags", NO_LIST)
		berry_t.append(1 if "berries" in tags else 0)
		forest_t.append(1 if "forest" in tags else 0)
	# (the marks as they stand since the day's turn purged what had grown back: not to the
	# second, so the answer holds all day, as `_memo` keeps it)
	var cut := {}
	for pid in FELLING:
		for p in world.depleted.get(pid, NO):
			if inner.has_point(p) and forest_t[m.terrain_index(p)] != 0:
				cut[p] = true
	out.felled = cut.size()
	var picked: Dictionary = world.depleted.get("forage_berries", NO)
	var w: int = m.width
	for y in range(outer.position.y, outer.end.y):
		var row := y * w
		for x in range(outer.position.x, outer.end.x):
			var t: int = m.cells[row + x]
			if berry_t[t] == 0 and forest_t[t] == 0:
				continue
			var p := Vector2i(x, y)
			var near := inner.has_point(p)
			if berry_t[t] != 0:
				if near:
					out.berries += 1
				if not picked.has(p):
					out.berry_source += 1
			elif forest_t[t] != 0:
				if near and not cut.has(p):
					out.standing += 1
				out.wood_source += 1
	var home = world.entities.get(world.homestead)
	if home != null:
		for wk in home.ai.get("worked", NO_LIST):
			var bits := String(wk).split(",")
			if bits.size() == 3 and bits[2] == "grass":
				var p := Vector2i(int(bits[0]), int(bits[1]))
				if inner.has_point(p) and m.terrain_at(p) == "grass":
					out.grubbed += 1
	var c := cfg(defs)
	for kind in Lazy.l(ORCHARD).cfg(defs).kinds:   # 1.5
		out[kind] = Lazy.l(ORCHARD).within(world, defs, String(kind), inner).size()
		out["young_" + String(kind)] = 0
	for s in world.structures:
		var k := String(c.of.get(String(s.type), ""))
		if k != "" and inner.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			out["young_" + k] += 1
	for pl in world.plans:
		var k := String(c.of.get(String(pl.type), ""))
		if k != "" and inner.has_point(Vector2i(int(pl.pos[0]), int(pl.pos[1]))):
			out["young_" + k] += 1
	return out


## Where a home would plant `kind` next: open grass or meadow about home (within REACH of its
## area), outside the village's footprint, not hard by a building; a tree at the woods' edge
## (the more woods round it the better), a bush among bushes; nearer home first. (-1, -1) if
## nowhere will take it now (Building.placement_problem: the season too). Kept for the day.
static func site(world, defs, place_id: String, kind: String) -> Vector2i:
	var c := cfg(defs)
	if not c.kinds.has(kind):
		return Vector2i(-1, -1)
	var type := String(c.kinds[kind].type)
	var m := _memo(world, place_id)
	var key := "site:" + kind
	if m.has(key):
		var at: Vector2i = m[key]
		if at.x < 0 or Building.placement_problem(world, defs, type, at) == "":
			return at
	m[key] = _site(world, defs, place_id, kind, type)
	return m[key]


static func _site(world, defs, place_id: String, kind: String, type: String) -> Vector2i:
	var area := Places.area(world, place_id)
	if area.size == Vector2i.ZERO or Building.season_refusal(world, defs, type) != "":
		return Vector2i(-1, -1)
	var mp = world.map
	var fruit: bool = Lazy.l(ORCHARD).is_fruit(defs, kind)   # 1.5: set out in rows, a tile between (Orchard.APART)
	var ring: int = Lazy.l(ORCHARD).APART if fruit else 1
	var box := area.grow(REACH).intersection(Rect2i(ring, ring, mp.width - 2 * ring, mp.height - 2 * ring))
	var village: Rect2i = Lazy.l("res://sim/systems/graves.gd").village(world, defs, place_id).grow(1)
	var grounds := {}
	for t in defs.get_def("structures", type).build.get("on", NO_LIST):
		grounds[mp.terrain_ids.find(String(t))] = true
	var tag := "berries" if kind == "berries" else ("fruit" if fruit else "forest")
	var tagged := PackedByteArray()
	for tid in mp.terrain_ids:
		tagged.append(1 if tag in defs.get_def("terrain", tid).get("tags", NO_LIST) else 0)
	# 0.74 (speed: ~110 ms a scan on a loaded dev PC, in one villager's think, and the memo turns
	# over with every felling and picking): the box and a tile round it read once into rows of
	# numbers, what stands there from the tiles things stand on (not looked up once a tile and
	# again for each of its neighbours): `kin1` a tile's own share of a neighbour's kin (the tag,
	# the very type standing there), `hard1` 1 for anything else standing but a planting; their
	# sums three across (`kin3`, `hard3`), so a tile's eight neighbours are three rows' sums less
	# its own. The candidates are sorted as whole numbers, the score first, highest first, then
	# the tile's index, lowest first: the order the pairs had.
	var bx := box.grow(ring)
	var bw: int = bx.size.x
	var n: int = maxi(0, bw * bx.size.y)
	var w: int = mp.width
	var taken := PackedByteArray()
	var kin1 := PackedInt32Array()
	var hard1 := PackedInt32Array()
	var c_of: Dictionary = cfg(defs).of
	taken.resize(n)
	kin1.resize(n)
	hard1.resize(n)
	for y in range(bx.position.y, bx.end.y):
		var row: int = (y - bx.position.y) * bw - bx.position.x
		for x in range(bx.position.x, bx.end.x):
			kin1[row + x] = tagged[mp.cells[y * w + x]]
	for q: Vector2i in world._structure_at:   # (every tile something stands on: fewer than the box's tiles)
		if not bx.has_point(q):
			continue
		var i: int = (q.y - bx.position.y) * bw + q.x - bx.position.x
		var st = world._structure_at[q]
		taken[i] = 1
		if String(st.type) == type or (fruit and Lazy.l(ORCHARD).is_fruit(defs, String(c_of.get(String(st.type), "")))):
			kin1[i] += 1   # (bushes in a clump, trees in a stand)
		elif not is_planting(defs, String(st.type)):
			hard1[i] = 1
	var kin3 := PackedInt32Array()
	var hard3 := PackedInt32Array()
	kin3.resize(n)
	hard3.resize(n)
	for i in range(1, n - 1):
		kin3[i] = kin1[i - 1] + kin1[i] + kin1[i + 1]
		hard3[i] = hard1[i - 1] + hard1[i] + hard1[i + 1]
	var cands := PackedInt64Array()
	for y in range(box.position.y, box.end.y):
		var row: int = (y - bx.position.y) * bw - bx.position.x
		for x in range(box.position.x, box.end.x):
			if not grounds.has(int(mp.cells[y * w + x])):
				continue
			var i: int = row + x
			if taken[i] != 0 or village.has_point(Vector2i(x, y)):
				continue
			if hard3[i - bw] + hard3[i] + hard3[i + bw] - hard1[i] > 0:
				continue
			var kin: int = kin3[i - bw] + kin3[i] + kin3[i + bw] - kin1[i]
			if kind == "woods" and kin == 0:
				continue
			if fruit:   # 1.5: none hard by, and as many as may be a row's step away
				if kin + kin1[i] > 0:
					continue
				kin = kin1[i - 2] + kin1[i + 2] + kin1[i - 2 * bw] + kin1[i + 2 * bw] + kin1[i - 2 * bw - 2] + kin1[i - 2 * bw + 2] + kin1[i + 2 * bw - 2] + kin1[i + 2 * bw + 2]
			var gap: int = maxi(maxi(area.position.x - x, x - (area.end.x - 1)), maxi(area.position.y - y, y - (area.end.y - 1)))
			cands.append(((SITE_RANK - (kin * 10 - gap)) << 32) | (y * w + x))
	cands.sort()
	for i in mini(SITE_LOOK, cands.size()):
		var at: int = cands[i] & 0xFFFFFFFF
		var p := Vector2i(at % w, at / w)
		if Building.placement_problem(world, defs, type, p) == "":
			return p
	return Vector2i(-1, -1)


## 1.5 (Orchard.populate): whether a row's next tree could stand at `p`: open ground it takes, outside the
## village's footprint, nothing built and no tree hard by.
static func orchard_ground(world, defs, place_id: String, type: String, p: Vector2i) -> bool:
	if not world.map.in_bounds(p) or Building.placement_problem(world, defs, type, p) != "" \
			or Lazy.l("res://sim/systems/graves.gd").village(world, defs, place_id).grow(1).has_point(p):
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			if world.structure_at(q) != null or (world.map.in_bounds(q) and world.map.has_tag(q, "fruit")):
				return false
	return true


## The first planting plan laid out for a home (its area or outskirts), or null.
static func pending_plan(world, defs, home: Rect2i):
	if home.size == Vector2i.ZERO:
		return null
	for pl in world.plans:
		if is_planting(defs, String(pl.type)) and Building.of_home(world, pl, home):
			return pl
	return null


## What `e`'s household would plant now: {type, kind, plan (-1 for a new one)} or {}. In season,
## for a village home: a planting already laid out first (the player's too), else the want.
static func decide(world, defs, e) -> Dictionary:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return NO
	var c := cfg(defs)
	if c.kinds.is_empty() or Building.season_refusal(world, defs, String(c.types[0])) != "":
		return NO   # (every planting keeps the same seasons)
	var area := Places.area(world, home)
	var plan = pending_plan(world, defs, area)
	if plan != null:
		var k := String(c.of.get(String(plan.type), ""))
		if k == "" or bent_mult(world, defs, home, k) <= 0.0:
			return NO
		for item in Building.missing(defs, plan):   # 0.94: what it still wants carried, or takeable now (a take's season)
			if not can_have(world, defs, e, String(item)):
				return NO
		return {"type": String(plan.type), "kind": k, "plan": int(plan.id), "mult": bent_mult(world, defs, home, k)}
	var wt := want(world, defs, home)
	if wt.is_empty() or not can_have(world, defs, e, String(wt.get("item", ""))) or site(world, defs, home, String(wt.kind)).x < 0:   # 0.94: out of the take's season, nothing new (cheapest first)
		return NO
	return {"type": String(wt.type), "kind": String(wt.kind), "plan": -1, "mult": bent_mult(world, defs, home, String(wt.kind))}


## 0.74 (speed: the want and its site ~20-110 ms on a loaded dev PC, in one villager's think):
## what `chore` would work out of them, a part a call, ahead of it in the same think
## (AI._choose_part), so the think can take them over frames. 0: the want; 1: its site. Only
## where `chore` and `decide` would come to them (the same gates, in order), and only into the
## memos (`want`, `site`), which `chore` then reads: nothing runs between, so it changes nothing.
static func ahead(world, defs, e, part: int) -> void:
	if e.id == world.pc or e.in_break or e.pos == null or Clock.daylight(world.time, defs.config.calendar) <= 0.0:
		return
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return
	for o in Places.members(world, home):
		if o != e and o.alive and String(o.ai.get("goal", "")) == "plant":
			return
	var c := cfg(defs)
	if c.kinds.is_empty() or Building.season_refusal(world, defs, String(c.types[0])) != "":
		return
	if pending_plan(world, defs, Places.area(world, home)) != null:
		return
	var wt := want(world, defs, home)
	if part == 1 and not wt.is_empty():
		site(world, defs, home, String(wt.kind))


# --- the bubble: AI.choose and AI.act -------------------------------------------------------

## The bubble's option (AI.choose): by day, in season, one of the household at a time.
static func chore(world, defs, e) -> Dictionary:
	if e.id == world.pc or e.in_break or e.pos == null or Clock.daylight(world.time, defs.config.calendar) <= 0.0:
		return NO
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return NO
	for o in Places.members(world, home):
		if o != e and o.alive and String(o.ai.get("goal", "")) == "plant":
			return NO
	var tg: Vector2i = Lazy.l(OAK).thorn_choice(world, defs, e)   # 1.1 (thornwall): an oaksinger closes a gap in the home's wall with thorn first
	if tg.x >= 0:
		return {"name": "plant", "type": String(cfg(defs).kinds.woods.type), "kind": "woods", "thorn": [tg.x, tg.y], "score": PLANT_SCORE * PLANT_MOST}
	var sp: Vector2i = Lazy.l(OAK).sing_choice(world, defs, e)   # 0.95: an oaksinger sings a stump about home green first
	if sp.x >= 0:
		return {"name": "plant", "type": String(cfg(defs).kinds.woods.type), "kind": "woods", "sing": [sp.x, sp.y], "score": PLANT_SCORE * PLANT_MOST}
	var d := decide(world, defs, e)
	if d.is_empty():
		return NO
	return {"name": "plant", "type": d.type, "kind": d.kind, "score": PLANT_SCORE * minf(PLANT_MOST, float(d.mult))}   # (0.54.1: the ways weigh what it wants, `target`; the chore stays below an aim)


## The bubble's arm (AI.act): with the planting carried, to the plan (or the site, to lay it
## out), and plant; without it, to standing woods or a thicket to take one.
static func act(world, defs, e, goal: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if goal.has("thorn"):   # 1.1 (thornwall): to the tree in the wall's gap, and sing it into thornwall where it stands
		var tg: Vector2i = Lazy.l(OAK).thorn_choice(world, defs, e)
		if tg.x < 0:
			AI._idle(world, defs, e)
		elif e.pos == tg and Work.check(world, defs, e, Lazy.l(OAK).WALL).why == "":
			AI._do(world, defs, e, {"type": "work", "process": Lazy.l(OAK).WALL, "repeat": false})
		elif not AI._walk(world, defs, e, tg):
			AI._idle(world, defs, e)
		return
	if goal.has("sing"):   # 0.95: to the stump, and sing it green (systems/oaksong.gd)
		var sp: Vector2i = Lazy.l(OAK).sing_choice(world, defs, e)
		if sp.x < 0:
			AI._idle(world, defs, e)
		elif maxi(absi(e.pos.x - sp.x), absi(e.pos.y - sp.y)) <= 1 and Work.check(world, defs, e, Lazy.l(OAK).STUMP).why == "":
			AI._do(world, defs, e, {"type": "work", "process": Lazy.l(OAK).STUMP, "repeat": false})
		elif not AI._walk(world, defs, e, sp):
			AI._idle(world, defs, e)
		return
	var c := cfg(defs)
	var kind := String(goal.get("kind", c.of.get(String(goal.get("type", "")), "")))
	if not c.kinds.has(kind):
		AI._idle(world, defs, e)
		return
	var k: Dictionary = c.kinds[kind]
	var home := Places.home_id(world, e)
	var plan = pending_plan(world, defs, Places.area(world, home))
	var item := String(k.item)
	if plan != null:
		var miss: Dictionary = Building.missing(defs, plan)
		var short_item := String(miss.keys()[0]) if not miss.is_empty() else ""
		if miss.is_empty() or Inventory.count(e.inventory, short_item) > 0:
			if Building.beside_plan(defs, plan, e):   # 0.63
				if AI._do(world, defs, e, {"type": "build", "plan": int(plan.id)}) != "":
					AI._idle(world, defs, e)
			elif not AI._walk(world, defs, e, Vector2i(int(plan.pos[0]), int(plan.pos[1]))):
				AI._idle(world, defs, e)
			return
		item = short_item
		kind = String(c.of.get(String(plan.type), kind))
	elif Inventory.count(e.inventory, item) > 0:
		var p := site(world, defs, home, kind)
		if p.x < 0:
			AI._idle(world, defs, e)
		elif maxi(absi(e.pos.x - p.x), absi(e.pos.y - p.y)) <= 1:
			if AI._do(world, defs, e, {"type": "place_plan", "structure": String(k.type), "x": p.x, "y": p.y}) == "":
				AI._do(world, defs, e, {"type": "build", "plan": int(world.plans[-1].id)})
			else:
				AI._idle(world, defs, e)
		elif not AI._walk(world, defs, e, p):
			AI._idle(world, defs, e)
		return
	for pid: String in takes_for(defs, item):   # (1.5: a grown fruit tree's grafts, else a wild one's)
		if Work.check(world, defs, e, pid).why == "":
			AI._do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
			return
		var spot := source_near(world, defs, e.pos, pid)
		if spot.x >= 0 and AI._walk(world, defs, e, spot):
			return
	AI._idle(world, defs, e)


## 0.94 (the designer: saplings and berry cuttings "should really only be spring"): whether the take
## that gives `item` can be done now, by its process's `requires.season` (the player's Work.check reads
## the same data). True for an item no take gives.
static func take_in_season(world, defs, item: String) -> bool:
	var pid := take_for(defs, item)
	if pid == "":
		return true
	var seasons: Array = defs.get_def("processes", pid).get("requires", NO).get("season", NO_LIST)
	return seasons.is_empty() or Clock.season(world.time, defs.config.calendar) in seasons


## Whether `e` can have the planting `item` now: carried, or its take in season.
static func can_have(world, defs, e, item: String) -> bool:
	return Inventory.count(e.inventory, item) > 0 or take_in_season(world, defs, item)


## The "take" process that gives `item`, or "".
static func take_for(defs, item: String) -> String:
	for k in cfg(defs).kinds.values():
		if String(k.item) == item:
			return String(k.take)
	return ""


## 1.5: every "take" that gives `item`, the likeliest first (a grown fruit tree before a wild one).
static func takes_for(defs, item: String) -> Array:
	for k in cfg(defs).kinds.values():
		if String(k.item) == item:
			return k.takes
	return NO_LIST


## A tile to stand on beside ground `pid` (a take) can be done on now, nearest first (the AI's
## gathering spot lists, checked against the ground as it is now), or (-1, -1).
static func source_near(world, defs, from: Vector2i, pid: String) -> Vector2i:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var req: Dictionary = defs.get_def("processes", pid).get("requires", NO)
	var tag := String(req.get("terrain_tag", ""))
	if tag == "":
		return Vector2i(-1, -1)
	var standing: Array = req.get("standing", NO_LIST)
	var grown: Vector2i = Lazy.l(ORCHARD).spot_near(world, defs, from, tag, pid, AI.FAR_NEAR)   # 1.5: one grown since the map was read
	if grown.x >= 0:
		return grown
	for radius in [AI.NEAR, AI.FAR_NEAR]:
		var key := "%s|%s|%d,%d|%d" % [world.map_id, tag, from.x / 8, from.y / 8, radius]
		if not AI._candidates.has(key):
			AI._candidates[key] = AI._list_tag_spots(world, Vector2i(from.x / 8 * 8 + 4, from.y / 8 * 8 + 4), tag, radius)
		for cand in AI._candidates[key]:
			var p: Vector2i = cand[0]
			if world.structure_at(p) != null:
				continue
			for q in cand[1]:
				if world.map.has_tag(q, tag) and Lazy.l(ORCHARD).wild_at(defs, pid, q) and not Work.depleted(world, q, pid) and not standing.any(func(sp): return Work.depleted(world, q, String(sp))):
					return p
	return Vector2i(-1, -1)


# --- away: the hourly tier, the day step and tier 3 -----------------------------------------

## The hourly tier (Tiers.step): an hour of it: the planting taken (from the land about home, as
## the hour's gathering is), the plan laid out if there is none, and planted.
static func hour_away(world, defs, e) -> void:
	if Lazy.l(OAK).thorn_away(world, defs, e) > 0.0:
		return   # 1.1 (thornwall): an oaksinger closes a gap in the home's wall with thorn
	if Lazy.l(OAK).sing_away(world, defs, e) > 0.0:
		return   # 0.95: an oaksinger sings a stump about home green
	var d := decide(world, defs, e)
	if not d.is_empty():
		_plant(world, defs, e, d, Lazy.l("res://sim/systems/tiers.gd").STEP)


## The day step and tier 3 (Chronicle._member_work): with an hour and a half to spare, one
## planting a household a day (`ctx.plant_done`). The hours used.
static func member_day(world, defs, e, hours: float, ctx: Dictionary) -> float:
	if hours < 1.5 or ctx.get("plant_done", false):
		return 0.0
	ctx["plant_done"] = true   # (the day step's household; tier 3 lives each member on their own, so the place keeps the day too)
	var pe = world.entities.get(int(world.place_ids.get(Places.home_id(world, e), -1)))
	var today := Clock.day(world.time)
	if pe != null and int(pe.ai.get("planted_on", -1)) == today:
		return 0.0
	var sung: float = Lazy.l(OAK).thorn_away(world, defs, e)   # 1.1 (thornwall): a gap in the home's wall closed with thorn first
	if sung <= 0.0:
		sung = Lazy.l(OAK).sing_away(world, defs, e)   # 0.95: an oaksinger sings a stump about home green
	if sung > 0.0:
		if pe != null:
			pe.ai["planted_on"] = today
		return sung
	var d := decide(world, defs, e)
	if d.is_empty():
		return 0.0
	var used := _plant(world, defs, e, d, -1)
	if used > 0.0 and pe != null:
		pe.ai["planted_on"] = today
	return used


## Takes what the planting wants (carried first, else from the land: through the ledger, the
## take's skill grown), lays the plan if there is none, and works `seconds` on it (-1: to the
## end). The hours it took.
static func _plant(world, defs, e, d: Dictionary, seconds: int) -> float:
	var plan = Building.get_plan(world, int(d.plan)) if int(d.plan) >= 0 else null
	if plan == null:
		var at := site(world, defs, Places.home_id(world, e), String(d.kind))
		if at.x < 0 or Building.place(world, defs, String(d.type), at, e.id) != "":
			return 0.0
		plan = world.plans[-1]
	var hours := 0.0
	var miss: Dictionary = Building.missing(defs, plan)
	for item in miss:
		var short: int = int(miss[item]) - Inventory.count(e.inventory, item)
		if short <= 0:
			continue
		var pid := take_for(defs, String(item))
		if Lazy.l(ORCHARD).is_fruit(defs, String(d.kind)) and Lazy.l(ORCHARD).within(world, defs, String(d.kind), Places.area(world, Places.home_id(world, e)).grow(TAKE_REACH)).is_empty():
			pid = String(takes_for(defs, String(item)).back())   # 1.5: no tree of theirs yet: a wild one's
		if pid == "" or not take_in_season(world, defs, String(item)):   # 0.94: a take out of its season (spring) can't be had from the land
			return hours
		Inventory.add(e.inventory, String(item), short)
		world.ledger_change(String(item), short)
		var pd: Dictionary = defs.get_def("processes", pid)
		Work.grow_skill(defs, e, String(pd.get("skill", "")), float(pd.labour_minutes) / 60.0)
		hours += float(pd.labour_minutes) / 60.0
	Building.deliver(world, defs, e, plan)
	if not Building.missing(defs, plan).is_empty():
		return hours
	var cap := maxf(0.1, Needs.work_capacity(defs, e))
	var need := int(Building.hours_left(defs, plan) * Clock.HOUR / cap) + 60
	hours += float(need) / Clock.HOUR
	Building.add_labour(world, defs, e, plan, need if seconds < 0 else mini(need, seconds))
	return hours
