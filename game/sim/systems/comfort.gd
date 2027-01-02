extends RefCounted
## Comfort: expectations, and feasts (0.39; docs/STORY_PLAN.md piece X. The player, day 86: five on
## the homestead and "no pressure points". RimWorld's lesson: people expect more as they come
## to have more).
##
## The Comfort need (tier 4, driver `from_comfort`, data/needs/comfort.json) settles toward a
## base less what someone expects and hasn't got. What they expect rises with their home's
## prosperity band (`Prosperity.of(...).band`, 0 scraping by .. 4 rich): each part is a list
## by band, what its lack costs. A poor homestead expects nothing; a rich one wants:
##  - a bed of their own (a place in a dwelling, not the floor by a fire);
##  - a roof that keeps the weather out (their dwelling's weatherproofing, more by band:
##    a hut at first, a stone house when rich);
##  - decent clothes (insulation worn, grades counted);
##  - food that varies: the distinct foods eaten in the last `variety_days` days, cooked
##    dishes (tag `meal`) counting `meal_counts`; kept cheaply in `ai.ate` {item: day};
##  - a feast now and then (`ai.feast` = when they last sat at one), within `feast_days`.
## Unmet, it falls into Wanting, then Discontent: mood, so breaks and moving feel it
## (`Moving.better_place` reads `restless`).
##
## A feast (`hold`): at a lit hearth at home, a day's food a head (FEAST_PER_HEAD) of at
## least FEAST_MIN_KINDS foods, cooked dishes first, taken from the host's pack and every
## store at home through the ledger. Everyone awake there (within FEAST_REACH of the host,
## or the household at home away from the player) eats their share, gets a lasting moodlet,
## counts every dish served toward variety, and thinks a little better of the others
## present. The player holds one from Do → Here (command `feast`); a household holds one in
## the evening when someone's expectations are unmet, food is plentiful and the last was a
## season ago (AI goal `feast`, both tiers; `day_step` in the day step). The home's last
## feast is `ai.feasted` on the place's entity. Whole numbers only: no format change.
##
## 1.7.1 (feast_when_plenty): whoever missed the home's last feast, and wants one, holds their own
## (`holds_own`), with food enough that the season's is still whole after it. (A small feast of the
## player's, held while others slept or were out, used to put off everybody's for AI_EVERY_DAYS.)
##
## 1.7.1 (eat_varied): a varied plate. Everyone ate whatever was nearest to spoiling, and with a fresh
## pot always on that was porridge at every meal beside a dozen other foods. Now whoever Comfort tells
## to expect more kinds (`looks_for`) has one helping each of what they haven't had lately (`plate`)
## and fills up on what will spoil soonest, as before: in the day step (Chronicle._take_plate), and in
## the live tiers from the store that has most of it (`table_stop`), then Commands "satisfy". The
## player's own plate is the player's.
## Driven by: Comfort (its variety and feast parts) and Food; home's stores, and the season's target, say when.
## Over-optimised: the foods that keep go a helping at a time, and a pot left standing spoils sooner; feasts eat
## the stores, a day's food a head each. A home short of the season's food does neither.
## Ties and cost: Prosperity's band and Priorities.larder, each kept for the hour, and a look down `ai.ate` a meal.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const NEED_DRIVER := "from_comfort"
const FEAST_PER_HEAD := 12.0      # nutrition a head: about a day's food
const FEAST_MIN_KINDS := 3        # distinct foods for it to be a feast, not a meal
const FEAST_MAX_KINDS := 8
const FEAST_MIN_GUESTS := 2       # the host and one more at the least
const FEAST_REACH := 10           # tiles from the host: who sits down to it
const FEAST_MOOD := 12.0
const FEAST_MOOD_HOURS := 96.0    # four days
const FEAST_REGARD := 2.0         # each way, between everyone present
const FEAST_REST_DAYS := 3        # between feasts at one home, whoever holds them
const AI_EVERY_DAYS := 20         # a household's own: once a season or so at most
const AI_FROM_HOUR := 17
const AI_UNTIL_HOUR := 21
const AI_WANTED_MARGIN := 0.0    # someone at home this far into Comfort's first stage (Wanting): a feast is wanted
const AI_FOOD_DAYS := 20.0        # days of food a head at home, before the feast (plenty: the century showed 10 ate the surplus that draws migrants)
const AI_FOOD_PUT_BY := 0.75      # of the winter's food put by (Priorities), if they're still at it
const AI_SCORE := 0.41
const RESTLESS := 0.1             # Moving: a stage of Comfort's makes home this much less of a tie
const ATE_KEEP := 12              # ai.ate is pruned past this many entries
const HELPINGS := 6               # of one food, taken from a store for a meal
const TABLE_STOPS := 3            # the most stores gone to for one meal's plate
const DAY_STEP_EVERY := 3         # the day step weighs a household's feast every this many days
const BAND_DAYS_SKIPPING := 5     # and a home's prosperity band every this many

static var _due := {}
static var off := false           # tools: a world without the varied plate and the feast of one's own (1.7.1)


# --- what someone has, and expects ---------------------------------------------------------

## The Comfort need's definition change block (or {} without the need).
static func config(defs) -> Dictionary:
	for id in defs.ids("needs"):
		var c: Dictionary = defs.get_def("needs", id).change
		if String(c.driver) == NEED_DRIVER:
			return c
	return {}


static func need_id(defs) -> String:
	for id in defs.ids("needs"):
		if String(defs.get_def("needs", id).change.driver) == NEED_DRIVER:
			return id
	return ""


## The prosperity band of someone's home (0 with no map place for a home).
static func band_of(world, defs, e) -> int:
	return int(standing_of(world, defs, e)[0])


## [band, people] of someone's home ([0, 0] with no map place for a home).
static func standing_of(world, defs, e) -> Array:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home) or e.ai.has("trader"):
		return [0, 0]
	if world.skipping:
		# (speed: in a skip a place's band is weighed every BAND_DAYS_SKIPPING days, kept on its
		# entity as `ai.band_at` [period, band, people] so a skip run in pieces goes on the same)
		var pe = world.entities.get(int(world.place_ids[home]))
		var period: int = Clock.day(world.time) / BAND_DAYS_SKIPPING
		var memo = pe.ai.get("band_at") if pe != null else null
		if memo is Array and memo.size() == 3 and int(memo[0]) == period:
			return [int(memo[1]), int(memo[2])]
		var p: Dictionary = Lazy.l("res://sim/systems/prosperity.gd").of(world, defs, home)
		if pe != null:
			pe.ai["band_at"] = [period, int(p.band), int(p.people)]
		return [int(p.band), int(p.people)]
	var q: Dictionary = Lazy.l("res://sim/systems/prosperity.gd").of(world, defs, home)
	return [int(q.band), int(q.people)]


static func _by_band(c: Dictionary, key: String, band: int) -> float:
	var row: Array = c.get(key, [])
	if row.is_empty():
		return 0.0
	return float(row[clampi(band, 0, row.size() - 1)])


## Distinct foods eaten in the last `days` days, cooked dishes counting `meal_counts`.
static func variety(world, defs, e, days: int, meal_counts := 2.0) -> float:
	var ate: Dictionary = e.ai.get("ate", {})
	var since: int = Clock.day(world.time) - days + 1
	var n := 0.0
	if ate.is_empty():
		return n
	var meals := _meals(defs)
	for item in ate:
		if int(ate[item]) >= since:
			var m: int = int(meals.get(item, -1))
			if m >= 0:
				n += meal_counts if m == 1 else 1.0
	return n


static var _meals_defs = null
static var _meals_cache := {}

## item -> 1 for a cooked dish (tag `meal`), 0 for other food: fixed by the data.
static func _meals(defs) -> Dictionary:
	if _meals_defs != defs:
		_meals_cache = {}
		for id in defs.ids("items"):
			_meals_cache[id] = 1 if "meal" in defs.get_def("items", id).get("tags", []) else 0
		_meals_defs = defs
	return _meals_cache


## Remembers that `e` ate `item` today (the rolling record variety reads).
static func ate(world, e, item: String) -> void:
	var today: int = Clock.day(world.time)
	var rec: Dictionary = e.ai.get("ate", {})
	if not rec.has(item) and rec.size() >= ATE_KEEP:
		var oldest := ""
		for k in rec:
			if oldest == "" or int(rec[k]) < int(rec[oldest]) or (int(rec[k]) == int(rec[oldest]) and String(k) < oldest):
				oldest = String(k)
		rec.erase(oldest)
	rec[item] = today
	e.ai["ate"] = rec


## What Comfort settles toward, and its parts: {"target", "band", "base", and for each part
## expected and lacking its cost (negative): "bed", "roof", "clothes", "variety", "feast";
## "have": {part: true} for those they have; "variety_n", "variety_want", "feast_ago" (days, -1 never),
## "people" at home (a feast is expected only where there are two or more)}.
static func parts(world, defs, e, c: Dictionary) -> Dictionary:
	var standing := standing_of(world, defs, e)
	var band: int = int(standing[0])
	var out := {"band": band, "base": float(c.base), "have": {}, "people": int(standing[1])}
	var bed = world.structure_at(e.bed) if e.bed != null else null
	var bed_d: Dictionary = defs.get_def("structures", bed.type) if bed != null else {}
	if bed != null and int(bed_d.get("capacity", 0)) > 0:
		out.have["bed"] = true
	elif _by_band(c, "bed", band) > 0.0:
		out["bed"] = -_by_band(c, "bed", band)
	var proofing: float = float(bed_d.get("properties", {}).get("weatherproofing", 0.0))
	if bed != null and bed.has("condition"):   # 0.47: a roof in need of repair keeps less out (systems/wear.gd)
		proofing = Lazy.l("res://sim/systems/wear.gd").property(defs, bed, "weatherproofing")
	if proofing > 0.0 and proofing >= _by_band(c, "roof_proofing", band):
		out.have["roof"] = true
	elif _by_band(c, "roof", band) > 0.0:
		out["roof"] = -_by_band(c, "roof", band)
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var warmth: float = Needs.carried_property(defs, e, "insulation")
	if warmth >= _by_band(c, "clothes_insulation", band) and warmth > 0.0:
		out.have["clothes"] = true
	elif _by_band(c, "clothes", band) > 0.0 and warmth < _by_band(c, "clothes_insulation", band):
		out["clothes"] = -_by_band(c, "clothes", band)
	var want: float = _by_band(c, "variety_wanted", band)
	var n := variety(world, defs, e, int(c.variety_days), float(c.get("meal_counts", 2.0)))
	out["variety_n"] = n
	out["variety_want"] = want
	if want > 0.0 and n < want:
		out["variety"] = -_by_band(c, "variety", band) * (want - n) / want
	elif n > 0.0:
		out.have["variety"] = true
	var last: int = int(e.ai.get("feast", -1))
	out["feast_ago"] = (world.time - last) / Clock.DAY if last >= 0 else -1
	if last >= 0 and world.time - last < int(float(c.feast_days) * Clock.DAY):
		out.have["feast"] = true
	elif _by_band(c, "feast", band) > 0.0 and int(standing[1]) >= FEAST_MIN_GUESTS:
		out["feast"] = -_by_band(c, "feast", band)   # (someone living alone can't feast, so doesn't look for one)
	# 0.88 (roads tie to needs): good paths about home are a little comfort, `paths` at home's paths laid
	# in full (Culture.paved, from Paths.roads at the day's turn), in proportion below that. Something
	# had, never expected: it lifts the target over the base, where Comfort's `well` lies.
	# Ties and cost: the place's draw state, a read an hour (target's memo).
	var home_id := Places.home_id(world, e)
	if float(c.get("paths", 0.0)) > 0.0 and home_id != "" and not Places.is_group_home(home_id) and world.place_ids.has(home_id) and not e.ai.has("trader"):
		var pv: int = Lazy.l("res://sim/systems/culture.gd").paved(world, home_id)
		if pv > 0:
			out["paths"] = float(c.paths) * float(pv) / 100.0
			out.have["paths"] = true
	# 1.3 (systems/dyes.gd): a hanging on the wall of the dwelling they sleep in, had, never expected (as paths)
	if float(c.get("hanging", 0.0)) > 0.0 and bed != null and int(bed.get("hung", 0)) > 0:
		out["hanging"] = float(c.hanging)
		out.have["hanging"] = true
	var t: float = float(c.base)
	for k in ["bed", "roof", "clothes", "variety", "feast", "paths", "hanging"]:
		t += float(out.get(k, 0.0))
	out["target"] = clampf(t, 0.0, 100.0)
	return out


## What Comfort settles toward, worked out once a game hour per person and kept on the person
## (`ai.expect` [hour, target], whole numbers: so a loaded world goes on exactly as it was).
## The day step asks once a slow turn, so every ask there is fresh.
static func target(world, defs, e, c: Dictionary) -> float:
	var hour: int = world.time / Clock.HOUR
	var memo = e.ai.get("expect")
	if memo is Array and memo.size() == 2 and int(memo[0]) == hour:
		return float(memo[1])
	var t: int = roundi(float(parts(world, defs, e, c).target))
	e.ai["expect"] = [hour, t]
	return float(t)


## How restless Comfort makes someone at home (Moving): RESTLESS a stage reached.
static func restless(defs, e) -> float:
	var id := need_id(defs)
	if id == "":
		return 0.0
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var st: Dictionary = Needs.stage_of(defs, e, id)
	if st.is_empty():
		return 0.0
	return RESTLESS * float(defs.get_def("needs", id).stages.find(st) + 1)


# --- a varied plate (eat_varied) -------------------------------------------------------------

## How many kinds more `e` would have with this meal (a cooked dish counting as Comfort counts it): what they
## expect, less what they've had that will still count when they next sit down. 0 for the player, and where
## home's stores are short of the season's food: there what spoils soonest is eaten first, and nothing else.
static func looks_for(world, defs, e) -> float:
	if off or e.id == world.pc or e.kind != "person" or not e.needs.has("comfort"):
		return 0.0
	var c: Dictionary = defs.get_def("needs", "comfort").change
	var band: int = band_of(world, defs, e)
	if _by_band(c, "variety", band) <= 0.0:
		return 0.0
	var short: float = _by_band(c, "variety_wanted", band)
	var since := _new_since(world, defs, e, c)
	var ate: Dictionary = e.ai.get("ate", {})
	var meals := _meals(defs)
	for item in ate:
		if int(ate[item]) >= since:
			short -= _counts(c, meals, item)
	if short <= 0.0 or not _well_stocked(world, defs, Places.home_id(world, e)):
		return 0.0
	return short


## The day from which what they ate will still count at their next meal (a food eaten before it is new to them):
## as long from now as this meal lasts.
static func _new_since(world, defs, e, c: Dictionary) -> int:
	var per: float = 2400.0 / float(defs.get_def("needs", "food").change.empty_after_hours)
	var lasts: int = roundi((100.0 - float(e.needs.get("food", 100.0))) / maxf(1.0, per))
	return Clock.day(world.time) - int(c.variety_days) + 1 + clampi(lasts, 0, int(c.variety_days) - 1)


static func _counts(c: Dictionary, meals: Dictionary, item: String) -> float:
	return float(c.get("meal_counts", 2.0)) if int(meals.get(item, 0)) == 1 else 1.0


static func _well_stocked(world, defs, home_id: String) -> bool:
	var memo: Dictionary = Lazy.l("res://sim/systems/longing.gd")._home_hour(world, home_id)
	if not memo.has("table"):
		var l: Dictionary = Lazy.l("res://sim/systems/priorities.gd").larder(world, defs, home_id)
		memo["table"] = float(l.have) >= float(l.want)
	return memo.table


## Of `foods` (items, what spoils soonest first), those `e` has a helping each of for the sake of it, `short`
## kinds of them (looks_for).
static func plate(world, defs, e, foods: Array, short: float) -> Array:
	var c: Dictionary = defs.get_def("needs", "comfort").change
	var since := _new_since(world, defs, e, c)
	var ate: Dictionary = e.ai.get("ate", {})
	var out := []
	for item in foods:
		if short <= 0.0:
			break
		if int(ate.get(item, -1)) >= since or item in out:
			continue
		out.append(String(item))
		short -= _counts(c, _meals(defs), item)
	return out


## The live tiers: where at home `e` goes for more of a plate before they eat, [store, items], a helping of each:
## the store with most of what their pack, and what they'd eat anyway (`first`, Places.food_first), leaves them
## looking for. [] when there is no more to be had, or they are too hungry to be choosy.
static func table_stop(world, defs, e, home: Rect2i, keep: Dictionary, first: Array) -> Array:
	var stages: Array = defs.get_def("needs", "food").stages
	if stages.size() > 1 and float(e.needs.get("food", 0.0)) <= float(stages[1].at_or_below):
		return []
	var short := looks_for(world, defs, e)
	if short <= 0.0:
		return []
	var c: Dictionary = defs.get_def("needs", "comfort").change
	var meals := _meals(defs)
	var feeds := _feeds(defs)
	var since := _new_since(world, defs, e, c)
	var ate: Dictionary = e.ai.get("ate", {})
	var with_it := {}
	for st in e.inventory + ([first[1]] if not first.is_empty() else []):
		var item := String(st.item)
		if feeds.has(item) and int(st.qty) > 0 and not with_it.has(item) and int(ate.get(item, -1)) < since:
			with_it[item] = true
			short -= _counts(c, meals, item)
	if short <= 0.0:
		return []
	var best := []
	var most := 0.0
	for s in Places._store_list(world, defs, home):
		var new := []   # (speed: only what is new to them is looked at any further)
		var n := 0.0
		for st in s.storage:
			var item := String(st.item)
			if feeds.has(item) and int(st.qty) > 0 and int(ate.get(item, -1)) < since and not with_it.has(item) \
					and (not keep.has(item) or Places.count_at(world, defs, home, item) > int(keep[item])):
				if not new.any(func(o): return String(o.item) == item):
					n += _counts(c, meals, item)
				new.append(st)
		if minf(n, short) > most:
			most = minf(n, short)
			best = [s, new]
	if not best.is_empty():
		best[1] = plate(world, defs, e, _foods(defs, best[1]), short)
	return best


static var _feeds_defs = null
static var _feeds_cache := {}

## item -> what a helping of it gives, for what is eaten as it is, and is food before it is drink: fixed by the data.
static func _feeds(defs) -> Dictionary:
	if not is_same(_feeds_defs, defs):
		_feeds_cache = {}
		for id in defs.ids("items"):
			var v: float = Places.food_value(defs, id, "nutrition")
			if v > 0.0 and Places.mostly_for(defs, id, "nutrition"):
				_feeds_cache[id] = v
		_feeds_defs = defs
	return _feeds_cache


## How many helpings of `item`, from a store, `e` fills up with: as many as ever, or with a plate in their pack only
## what they have room for after it (what is carried off and not eaten spoils in the pack).
static func fill(world, defs, e, item: String) -> int:
	var short := looks_for(world, defs, e)
	var each: float = float(_feeds(defs).get(item, 0.0))
	if short <= 0.0 or each <= 0.0:
		return HELPINGS
	var room: float = 100.0 - float(e.needs.get("food", 100.0))
	for i in plate(world, defs, e, _foods(defs, e.inventory), short):
		room -= float(_feeds(defs)[i])
	return clampi(ceili(room / each), 1, HELPINGS)


## What there is to eat in `stacks`, an item once, what will spoil soonest first.
static func _foods(defs, stacks: Array) -> Array:
	var left := {}
	for st in stacks:
		var item := String(st.item)
		if int(st.qty) > 0 and _feeds(defs).has(item):
			left[item] = minf(float(left.get(item, INF)), Places.spoil_left(defs, st))
	var out: Array = left.keys()
	out.sort_custom(func(a, b): return left[a] < left[b] or (left[a] == left[b] and a < b))
	return out


# --- feasts ----------------------------------------------------------------------------------

## A lit hearth or fire at home that `pos` touches (a forge or a standing torch is not one), or null.
static func hearth_at(world, defs, home: Rect2i, pos: Vector2i):
	for s in world.structures:
		if _is_hearth(defs, s, home) and Places.touches(defs, s, pos):
			return s
	return null


## The lit hearth at home nearest `from` (a dwelling's first), or null.
static func hearth(world, defs, home: Rect2i, from: Vector2i):
	var best = null
	var best_d := INF
	for s in world.structures:
		if not _is_hearth(defs, s, home):
			continue
		var d: float = (Vector2(int(s.pos[0]), int(s.pos[1])) - Vector2(from)).length() - (100.0 if int(defs.get_def("structures", s.type).get("capacity", 0)) > 0 else 0.0)
		if d < best_d:
			best = s
			best_d = d
	return best


static func _is_hearth(defs, s: Dictionary, home: Rect2i) -> bool:
	var d: Dictionary = defs.get_def("structures", s.type)
	if not d.has("burns") or float(s.get("fuel", 0.0)) <= 0.0 or bool(d.get("lamp", false)) or "forge" in d.get("station_tags", []):
		return false
	return home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))


## Food that could go to a feast: [[stacks, item]] per stack from the pack and every store at
## home, and the totals: {"sources": [stack lists], "kinds": {item: count}, "nutrition"}.
static func larder(world, defs, e, home: Rect2i) -> Dictionary:
	var sources: Array = [e.inventory]
	for s in Places.stores(world, defs, home):
		sources.append(s.storage)
	var kinds := {}
	var total := 0.0
	for stacks in sources:
		for st in stacks:
			var v: float = float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0))
			if v > 0.0 and int(st.qty) > 0:
				kinds[String(st.item)] = int(kinds.get(String(st.item), 0)) + int(st.qty)
				total += v * int(st.qty)
	return {"sources": sources, "kinds": kinds, "nutrition": total}


## When this home last feasted (game seconds), or -1.
static func last_feast(world, place_id: String) -> int:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	return int(pe.ai.get("feasted", -1)) if pe != null else -1


## Who would sit down to a feast `host` holds now.
static func guests(world, defs, host, home_id: String, home: Rect2i) -> Array:
	var out := [host]
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.id == host.id or o.kind != "person" or not o.alive or o.pos == null or o.ai.has("undead") or o.hostile:
			continue
		if o.action != null and String(o.action.type) == "sleep":
			continue
		if not o.combat.is_empty():
			continue
		var near: bool = absi(o.pos.x - host.pos.x) <= FEAST_REACH and absi(o.pos.y - host.pos.y) <= FEAST_REACH
		var at_home: bool = o.tier >= 2 and host.tier >= 2 and Places.home_id(world, o) == home_id and home.has_point(o.pos) and not o.ai.has("trader")
		if near or at_home:
			out.append(o)
	return out


## Why `e` can't hold a feast here and now ("" if they can).
static func refusal(world, defs, e) -> String:
	var home_id := Places.home_id(world, e)
	if home_id == "" or Places.is_group_home(home_id) or not world.place_ids.has(home_id):
		return "A feast is held at home."
	var home := Places.area(world, home_id)
	if e.pos == null or not home.has_point(e.pos):
		return "A feast is held at home."
	if hearth_at(world, defs, home, e.pos) == null:
		return "Stand at a lit hearth or fire at home."
	var last := last_feast(world, home_id)
	if last >= 0 and world.time - last < FEAST_REST_DAYS * Clock.DAY:
		var left: int = int(ceil(float(last + FEAST_REST_DAYS * Clock.DAY - world.time) / float(Clock.DAY)))
		return "There was a feast here lately: in %d day%s." % [left, "" if left == 1 else "s"]
	var at: Array = guests(world, defs, e, home_id, home)
	if at.size() < FEAST_MIN_GUESTS:
		return "Nobody else is here to feast with."
	var l := larder(world, defs, e, home)
	if l.kinds.size() < FEAST_MIN_KINDS:
		return "A feast wants at least %d kinds of food, in the pack or the stores at home (%d now)." % [FEAST_MIN_KINDS, l.kinds.size()]
	var want: float = FEAST_PER_HEAD * at.size()
	if float(l.nutrition) < want:
		return "Not enough food for %d: a feast wants about a day's food each." % at.size()
	return ""


## Holds a feast: "" or why not. `at` (the day step) names who sits down; else `guests`.
static func hold(world, defs, e, at := []) -> String:
	var why := refusal(world, defs, e) if at.is_empty() else ""
	if why != "":
		return why
	var home_id := Places.home_id(world, e)
	var home := Places.area(world, home_id)
	if at.is_empty():
		at = guests(world, defs, e, home_id, home)
	var l := larder(world, defs, e, home)
	if l.kinds.size() < FEAST_MIN_KINDS or float(l.nutrition) < FEAST_PER_HEAD * at.size():
		return "Not enough food for a feast."
	# Cooked dishes first, then what will spoil soonest, a kind at a time round the table.
	var items: Array = l.kinds.keys()
	items.sort_custom(func(a, b):
		var ma: bool = "meal" in defs.get_def("items", a).get("tags", [])
		var mb: bool = "meal" in defs.get_def("items", b).get("tags", [])
		if ma != mb:
			return ma
		var fa: float = float(defs.get_def("items", a).get("spoilage", {}).get("fresh_for_hours", 1e9))
		var fb: float = float(defs.get_def("items", b).get("spoilage", {}).get("fresh_for_hours", 1e9))
		return fa < fb if fa != fb else String(a) < String(b))
	items = items.slice(0, FEAST_MAX_KINDS)
	var want: float = FEAST_PER_HEAD * at.size()
	var got := 0.0
	var used := {}
	var left: Dictionary = l.kinds.duplicate()
	while got < want:
		var any := false
		for item in items:
			if got >= want:
				break
			if int(left[item]) <= 0:
				continue
			for stacks in l.sources:
				if Inventory.count(stacks, item) > 0:
					Inventory.take(stacks, item, 1)
					break
			world.ledger_change(item, -1)
			left[item] = int(left[item]) - 1
			used[item] = int(used.get(item, 0)) + 1
			got += float(defs.get_def("items", item).properties.nutrition)
			any = true
		if not any:
			break
	e.inventory = e.inventory.filter(func(s): return int(s.qty) > 0)
	for s in Places.stores(world, defs, home):
		s.storage = s.storage.filter(func(st): return int(st.qty) > 0)
	var food_need := ""
	for id in defs.ids("needs"):
		if String(defs.get_def("needs", id).get("satisfied_by", "")) == "nutrition":
			food_need = id
	var share: float = got / float(at.size())
	var ids := []
	for g in at:
		ids.append(g.id)
		if food_need != "":
			g.needs[food_need] = minf(100.0, float(g.needs.get(food_need, 100.0)) + share)
		Social.add_moodlet(world, g, FEAST_MOOD, FEAST_MOOD_HOURS, "feast")
		g.ai["feast"] = world.time
		for item in used:
			ate(world, g, String(item))
	for a in at:
		for b in at:
			if a.id != b.id:
				Social.shift(world, a.id, b.id, FEAST_REGARD)
	var pe = world.entities.get(int(world.place_ids.get(home_id, -1)))
	if pe != null:
		pe.ai["feasted"] = world.time
	_due.clear()
	world.record("feast", ids, {"place": home_id, "host": e.id, "used": used, "kinds": used.size()}, e.id == world.pc or ids.has(world.pc))
	return ""


# --- households ------------------------------------------------------------------------------

## Whether `e`'s household would hold a feast now (the AI's goal; both tiers). `any_hour`:
## the day step, which has no evening.
static func due(world, defs, e, any_hour := false) -> bool:
	if e.id == world.pc or e.in_break or e.ai.has("trader") or e.ai.has("undead") or e.ai.has("raid") or e.ai.has("wandering"):
		return false
	if not any_hour:
		var h: int = Clock.hour(world.time)
		if h < AI_FROM_HOUR or h >= AI_UNTIL_HOUR:
			return false
	var home_id := Places.home_id(world, e)
	if home_id == "" or Places.is_group_home(home_id) or not world.place_ids.has(home_id):
		return false
	return household_due(world, defs, home_id) or calls_for_company(world, defs, e, home_id) or holds_own(world, defs, e, home_id)


## 1.7.1 (feast_when_plenty): whether `e` holds one of their own: they weren't at home's last, it is as long as
## Comfort minds since they sat at any, and the season's food would still be whole after it.
static func holds_own(world, defs, e, home_id: String) -> bool:
	if off or not missed(world, e, last_feast(world, home_id)):
		return false
	var c: Dictionary = defs.get_def("needs", "comfort").change
	if float(e.needs.get("comfort", 100.0)) > float(defs.get_def("needs", "comfort").stages[0].at_or_below) - AI_WANTED_MARGIN or not parts(world, defs, e, c).has("feast"):
		return false
	var memo: Dictionary = Lazy.l("res://sim/systems/longing.gd")._home_hour(world, home_id)
	if not memo.has("own_feast"):
		var P = Lazy.l("res://sim/systems/priorities.gd")
		var people: Array = P.members(world, home_id)
		var ok := could_hold(world, defs, home_id, people)
		if ok:
			var l: Dictionary = P.larder(world, defs, home_id)
			ok = float(l.have) - FEAST_PER_HEAD * people.size() >= float(l.want)
		memo["own_feast"] = ok
	return memo.own_feast


## Whether home's last feast (`last`, game seconds) went by without `e`, and the table has been cleared since.
static func missed(world, e, last: int) -> bool:
	return last >= 0 and int(e.ai.get("feast", -1)) < last and world.time - last >= FEAST_REST_DAYS * Clock.DAY


## 1.6 (feast_for_company, systems/company.gd): whether `e` calls one because home is short of company.
static func calls_for_company(world, defs, e, home_id: String) -> bool:
	return not feasted_lately(world, home_id) and Lazy.l("res://sim/systems/company.gd").calls_feast(world, defs, e, home_id)


static func feasted_lately(world, home_id: String) -> bool:
	var last := last_feast(world, home_id)
	return last >= 0 and world.time - last < AI_EVERY_DAYS * Clock.DAY


## The household's part of `due`, worked out once a game hour per home.
static func household_due(world, defs, home_id: String) -> bool:
	if feasted_lately(world, home_id):
		return false
	var hour: int = world.time / Clock.HOUR
	var key := "%d|%s|%d" % [world.get_instance_id(), home_id, hour]
	if _due.has(key):
		return bool(_due[key])
	if _due.size() > 256:
		_due.clear()
	var ok := _household_due(world, defs, home_id)
	_due[key] = ok
	return ok


static func _household_due(world, defs, home_id: String) -> bool:
	var nid := need_id(defs)
	if nid == "":
		return false
	var Priorities = Lazy.l("res://sim/systems/priorities.gd")
	var people: Array = Priorities.members(world, home_id)
	if people.size() < FEAST_MIN_GUESTS:
		return false
	var wanted := false
	var stages: Array = defs.get_def("needs", nid).get("stages", [])
	var below: float = float(stages[0].at_or_below) - AI_WANTED_MARGIN if not stages.is_empty() else 0.0
	for p in people:
		if float(p.needs.get(nid, 100.0)) <= below:
			wanted = true
			break
	return wanted and could_hold(world, defs, home_id, people)


## Whether a home could hold one: a hearth, plenty of food, of kinds enough, and the season's well put by.
static func could_hold(world, defs, home_id: String, people: Array) -> bool:
	if people.size() < FEAST_MIN_GUESTS:
		return false
	var Priorities = Lazy.l("res://sim/systems/priorities.gd")
	var home := Places.area(world, home_id)
	if hearth(world, defs, home, home.get_center()) == null:
		return false
	var per_day: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
	var fd: Dictionary = Places.food_days(world, defs, home_id, per_day)
	if float(fd.days) < AI_FOOD_DAYS:
		return false
	var l := larder(world, defs, people[0], home)
	if l.kinds.size() < FEAST_MIN_KINDS:
		return false
	for p in people:
		if p.id != world.pc:
			var pri: Dictionary = Priorities.of(world, defs, p)
			if pri.has("food") and float(pri.food.have) < AI_FOOD_PUT_BY * float(pri.food.want):
				return false
			break
	return true


## Tier 1: to the hearth, then the feast.
static func act(world, defs, e) -> bool:
	var home := Places.home_area(world, e)
	if hearth_at(world, defs, home, e.pos) != null:
		if Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "feast", "who": e.id, "ai": true}) == "":
			return true
		if not off:
			Lazy.l("res://sim/systems/ai.gd")._bench(world, e, "feast")   # (1.7.1: nobody about to sit down with: later)
		return false
	var h = hearth(world, defs, home, e.pos)
	if h == null:
		return false
	var to := Places.beside(world, defs, h, e.pos)
	if to.x < 0:
		return false
	return Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "walk_to", "x": to.x, "y": to.y, "who": e.id, "ai": true}) == ""


## Tier 2: an hour at home: by the hearth, and the feast.
static func act_away(world, defs, e) -> void:
	var home := Places.home_area(world, e)
	var h = hearth(world, defs, home, e.pos)
	if h == null:
		return
	var to := Places.beside(world, defs, h, e.pos)
	if to.x >= 0:
		e.pos = to
	Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "feast", "who": e.id, "ai": true})


## The day step: a settlement's household holds its feast when it's due (no evening to wait for).
static func day_step(world, defs, place: Dictionary, members: Array) -> void:
	if members.size() < FEAST_MIN_GUESTS:
		return
	if Clock.day(world.time) % DAY_STEP_EVERY != 0:
		return   # (speed: weighed every few days in a skip; a feast's timing needn't be finer)
	var last := last_feast(world, String(place.id))
	if feasted_lately(world, String(place.id)) and (off or not members.any(func(m): return missed(world, m, last))):
		return   # (the cheap tests first: most days end here)
	var nid := need_id(defs)
	var stages: Array = defs.get_def("needs", nid).get("stages", []) if nid != "" else []
	var Company = Lazy.l("res://sim/systems/company.gd")
	if stages.is_empty() or (not members.any(func(m): return float(m.needs.get(nid, 100.0)) <= float(stages[0].at_or_below) - AI_WANTED_MARGIN) and not Company.low_home(members)):
		return
	var host = null
	for m in members:
		if m.id != world.pc and due(world, defs, m, true):
			host = m
			break
	if host == null:
		return
	var at := members.filter(func(m): return m.alive and not m.ai.has("trader") and not m.ai.has("undead"))
	if at.size() >= FEAST_MIN_GUESTS:
		if not household_due(world, defs, String(place.id)) and not holds_own(world, defs, host, String(place.id)):
			Company.feasted_for(world, host)
		hold(world, defs, host, at)
