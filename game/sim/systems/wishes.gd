extends RefCounted
## 1.6: what people go after for comfort, for esteem, and for the life they are living for, where the work was there
## and nothing sent them to it (docs/ASKS.md; the designer, 2026-12-29: "Missing links between needs and behaviour -
## yes do all of those things, absolutely"). Each is a source of systems/longing.gd, weighed there against the others
## by what it gives for the hours, in every tier:
##  - `build` (builders_build): whoever lives for building works at home's plans, brings what one waits for, mends
##    what is worn before it must be, lays out what the village wants, and lays its paths. (A smith's ore, dug when
##    there is none at home, and iron forged to practise, come by Longing's own `goal_craft`.)
##  - `paths` (paths_for_comfort): a tile of home's own ways, for the comfort of it. `stone_home` and `stone_ways`
##    (pave_the_village): somebody who belongs among stone (their view of the land: Bent, config themes, `env`)
##    lays stone over them, for their comfort and to feel they belong; with none at home they quarry it.
##  - `other_food` (varied_table): something from the land they haven't eaten lately. A new dish is Longing's own.
##  - `hanging` (hangings_wanted): a hanging for the bare wall they sleep under, if they can weave one.
##  - `dye` (dye_for_esteem): what they wear, dyed. Dyed clothes at home are put on when as warm (`would_show`).
##  - `asked` and `order`: a hanging or a dyed garment for a housemate who wants one and can't make it, or for a neighbouring
##    village that does. What nobody at home can make is bought (`to_buy`, for the village's own traders:
##    Rounds.want_of).
##  - `be_kind` (long_to_be_loved): somebody whose life goal is to be thought well of sees to whoever at home thinks
##    least of them: a gift of what the household has to spare and the other has use for, else a lesson, else an
##    hour's company. They teach oftener (Fellowship._lessons) and help sooner (Kindness.help_score) too.
##  - `next_craft` (second_craft): somebody whose goal is several crafts works at the next one. One that has to be
##    taught, they ask for (Fellowship.wanted), and a spell of their goal they go and find a teacher of
##    (Traits.teacher_to_seek).
##
## Driven by: Comfort, Esteem, Belonging, and Purpose, and the life goals `built`, `regard`, `skills_at`, and
## `spells_of`. Hunger, cold, and danger come first, and a small home is fed first (Longing.stocked, Longing.fed).
## Over-optimised: stone, dye plants, and hours that feed nobody; cloth on a wall that nobody wears in winter;
## more hours a meal; goods given away that would have bought food; and a dabbler is master of none.
## Ties and cost: Building, Wear, Priorities, Paths, Dyes, Clothes, Kindness, Fellowship, Traits, and Rounds, each
## doing its own work. Looked at once a person an hour with the rest of Longing, the cheap questions first. State:
## `ai.kindly` {d: the day, n: kindnesses done that day}, whole numbers. Nothing drawn.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const LONGING := "res://sim/systems/longing.gd"
const PATHS := "res://sim/systems/paths.gd"
const DYES := "res://sim/systems/dyes.gd"
const SELLING := "res://sim/systems/selling.gd"
const TEXTILES := "res://sim/systems/textiles.gd"
const BENT := "res://sim/systems/bent.gd"
const BUILDING := "res://sim/systems/building.gd"
const WEAR := "res://sim/systems/wear.gd"
const PRIORITIES := "res://sim/systems/priorities.gd"
const KINDNESS := "res://sim/systems/kindness.gd"
const FELLOWSHIP := "res://sim/systems/fellowship.gd"
const SOCIAL := "res://sim/systems/social.gd"
const CHRONICLE := "res://sim/systems/chronicle.gd"
const AI := "res://sim/systems/ai.gd"

const BUILD_SKILL := "construction"
const STONE_PATH := "stone_path"
const KIND := "kindly"
const KIND_GOAL := "be_kind"
const KIND_A_DAY := 3       # kindnesses gone out of their way for, a day
const KIND_HOURS := 1.0     # ...an hour each, with the walk
const KIND_TEACHES := 2.0   # they give lessons this much oftener
const KIND_HELPS := 1.25    # ...and go to someone going short this much sooner
const GIFT_LEAST := 1.0     # a gift that would warm them less than this isn't worth the bringing
const STONE_LIKED := 0.05   # how much stone about home must please somebody before they pave for it
const ASKED_SHARE := 1.5    # work a housemate asked for, against the finest they could make: they know it is wanted
const FOOD_HOURS := 2.0     # the day step: the most of a day gone on one thing different to eat
const PAVE_HOURS := 2.0     # ...and on stone underfoot
const DYED := "@dyed"       # what a village's trader is asked for, when it is a kind of thing
const FOOD := "@food"
const EMPTY := {}
const NO_LIST := []

static var off := false     # tools: a world without any of this (tools/census_wishes160.gd)


# --- the life they live for ----------------------------------------------------------------------

static func _aim(defs, e) -> Dictionary:
	var g: Dictionary = e.ai.get("aim", EMPTY)
	return defs.get_def("goals", String(g.id)) if g.has("id") and defs.has("goals", String(g.id)) else EMPTY


## Whether their life's goal is building: to have raised so many, or to master the craft of it.
static func builds(defs, e) -> bool:
	if off or not e.ai.has("aim"):
		return false
	return String(e.ai.aim.get("skill", "")) == BUILD_SKILL or String(_aim(defs, e).get("kind", "")) == "built"


## Whether their life's goal is to be thought well of.
static func wants_love(defs, e) -> bool:
	return not off and e.ai.has("aim") and String(_aim(defs, e).get("kind", "")) == "regard"


## The crafts somebody after several still has to bring up to their goal, the nearest to it first.
static func next_skills(defs, e) -> Array:
	if off or not e.ai.has("aim"):
		return NO_LIST
	var g := _aim(defs, e)
	if String(g.get("kind", "")) != "skills_at":
		return NO_LIST
	var rows := []
	for sk in defs.listed("skills"):
		var lv := float(e.skills.get(sk, 0.0))
		if lv < float(g.level) and Lazy.l("res://sim/systems/skill_split.gd").EVERYONES.get(String(sk), NO_LIST).is_empty():
			rows.append([lv + float(Lazy.l("res://sim/systems/leanings.gd").mult(e, String(sk))), String(sk)])
	rows.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	return rows.map(func(r): return r[1])


## The next craft of a goal of several that they would have to be taught ("" for none): asked for before any other
## lesson (Fellowship.wanted).
static func to_be_taught(defs, e) -> String:
	for sk in next_skills(defs, e).slice(0, 3):
		if not e.skills.has(sk) and bool(defs.get_def("skills", sk).get("taught_gated", false)):
			return sk
	return ""


## The spells of their life's goal they don't know yet (a healer's), but for the hollow art's: nobody passes that on.
static func spells_wanted(defs, e) -> Array:
	if off or not e.ai.has("aim"):
		return NO_LIST
	var g := _aim(defs, e)
	if String(g.get("kind", "")) != "spells_of":
		return NO_LIST
	return g.spells.filter(func(sp): return not e.spells.has(String(sp)) and String(defs.get_def("spells", String(sp)).get("kind", "")) != "art" and not bool(defs.get_def("spells", String(sp)).get("requires_art", false)))


## Whether work at `skill` is work at what they live for, over and above a goal's one skill (Longing.gave).
static func lives_for(defs, e, skill: String) -> bool:
	return (skill == BUILD_SKILL and builds(defs, e)) or skill in next_skills(defs, e)


static func _rate(defs, need: String) -> float:
	return Lazy.l(LONGING)._per_hour(defs, need)


# --- building (builders_build) -------------------------------------------------------------------

## The wants of a household that are a building, in the order it goes by (Priorities).
const RAISES := ["beds", "building", "fields", "pen", "nest"]

## Purpose, for whoever lives for building: home's plans, then what is worn, then what the village wants laid out,
## then its paths.
static func _build(world, defs, e, c: Dictionary) -> Dictionary:
	if not builds(defs, e) or not c.light:
		return EMPTY
	var way := {"gives": _rate(defs, "purpose"), "hours": 1.0, "skill": BUILD_SKILL}
	var B = Lazy.l(BUILDING)
	var home: Rect2i = c.home
	for pl in world.plans:
		if not B.of_home(world, pl, home) or defs.get_def("structures", String(pl.type)).has("grows"):
			continue
		var next := toward(world, defs, e, home, pl, way)
		if not next.is_empty():
			return next
	var worn = worn_most(world, defs, e, home)
	if worn != null:
		return way.merged({"goal": "plan_build", "type": String(worn.type), "on": int(worn.id), "mend": true})
	var pri: Dictionary = Lazy.l(PRIORITIES).of(world, defs, e)
	if Lazy.l(PRIORITIES).home_plan(world, defs, home) == null:
		for k in RAISES:
			var w: Dictionary = pri.get(k, EMPTY)
			if w.has("type") and not c.get("not_now", EMPTY).has("plan:" + String(w.type)) and Lazy.l("res://sim/systems/plans.gd").place_refusal(defs, e, String(w.type)) == "" \
					and not Lazy.l(AI).benched(world, e, "plan_build:" + String(w.type)):
				return way.merged({"goal": "plan_build", "type": String(w.type), "on": int(w.get("on", -1))})
	var lay: Dictionary = Lazy.l(PATHS).chore(world, defs, e)
	if not lay.is_empty():
		return way.merged({"goal": "lay_paths", "at": lay.at, "kind": lay.kind, "hours": 0.25, "gives": 0.25 * float(way.gives)})
	return EMPTY


## The next step of raising the plan `pl`, as `way` with its goal: work on it, or fetching for it; {} with neither to be had.
static func toward(world, defs, e, home: Rect2i, pl: Dictionary, way: Dictionary) -> Dictionary:
	var B = Lazy.l(BUILDING)
	if B.season_refusal(world, defs, String(pl.type)) != "" or not Lazy.l("res://sim/systems/bridges.gd").workable(world, defs, pl):
		return EMPTY
	var miss: Dictionary = B.missing(defs, pl)
	if miss.is_empty():
		return way.merged({"goal": "build", "plan": int(pl.id)})
	var items: Array = miss.keys()
	items.sort()
	for item in items:
		if Lazy.l(AI).can_supply(world, defs, e, String(item), home):
			return way.merged({"goal": "supply_plan", "plan": int(pl.id), "item": String(item)})
	return EMPTY


## The building at home most in want of a mend: any that isn't sound (the household itself waits for worse).
static func worn_most(world, defs, e, home: Rect2i):
	var W = Lazy.l(WEAR)
	var worst = null
	for s in Places.in_area(world, home):
		if s.has("condition") and W.wears(defs, String(s.type)) and W.condition(s) < W.SOUND and (worst == null or W.condition(s) < W.condition(worst)) and W.mend_refusal(world, defs, e, s) == "":
			worst = s
	return worst


static func _build_day(world, defs, d, way: Dictionary, hours: float) -> float:
	var B = Lazy.l(BUILDING)
	var id := int(way.get("plan", -1))
	match String(way.goal):
		"lay_paths":
			return maxf(0.0, Lazy.l(PATHS).member_day(world, defs, d.e, minf(hours, PAVE_HOURS)))
		"plan_build":
			var n: int = world.plans.size()
			if Lazy.l(PRIORITIES).plan(world, defs, d.e, String(way.type), int(way.get("on", -1)), bool(way.get("mend", false))) != "" or world.plans.size() <= n:
				return 0.0
			id = int(world.plans[-1].id)
	var pl = B.get_plan(world, id)
	return Lazy.l(CHRONICLE)._build(world, defs, d.e, pl, hours, d.supply, d.taken) if pl != null else 0.0


# --- the ways about home (paths_for_comfort, pave_the_village) -----------------------------------

static func _comfort_data(defs) -> Dictionary:
	return defs.get_def("needs", "comfort").change


## What lasts counts for as many meals as a season has: a dish is new for `variety_days` and then to be had again.
static func _lasting(defs) -> float:
	return maxf(1.0, float(defs.config.calendar.season_days) / maxf(1.0, float(_comfort_data(defs).variety_days)))


static func _paved(world, hid: String) -> float:
	return float(Lazy.l("res://sim/systems/culture.gd").paved(world, hid))


## Comfort: the next tile of home's own ways, for its share of what paved ways give.
static func _paths(world, defs, e, c: Dictionary) -> Dictionary:
	if off or not c.light or _paved(world, c.hid) >= 100.0:
		return EMPTY
	var lay: Dictionary = Lazy.l(PATHS).chore(world, defs, e)
	if lay.is_empty():
		return EMPTY
	return {"goal": "lay_paths", "at": lay.at, "kind": lay.kind, "skill": BUILD_SKILL, "hours": _lay_hours(defs, String(lay.kind)), "gives": _tile_comfort(defs, String(lay.kind))}


static func _paths_day(world, defs, d, _way: Dictionary, hours: float) -> float:
	return maxf(0.0, Lazy.l(PATHS).member_day(world, defs, d.e, minf(hours, PAVE_HOURS)))


static func _lay_hours(defs, kind: String) -> float:
	return float(defs.get_def("paths", kind).lay.labour_minutes) / 60.0


static func _tile_comfort(defs, kind: String) -> float:
	var P = Lazy.l(PATHS)
	return float(_comfort_data(defs).get("paths", 0.0)) * (float(P.PAVED_STONE) if kind == STONE_PATH else 1.0) / float(P.PAVED_FULL) * _lasting(defs)


## How much more stone about home pleases `e`, or less, -1 to 1: the slope of how the land suits them
## (Bent.env_fit_parts) in the stone of it.
static func likes_stone(world, defs, e) -> float:
	var B = Lazy.l(BENT)
	var v: PackedFloat64Array = B.view_arr(world, defs, e)
	if v.is_empty():
		return 0.0
	var tids: Array = B.ids(defs)
	var sum := 0.0
	var s := 0.0
	for i in tids.size():
		var lean: float = v[i] * tids.size() - 1.0
		sum += absf(lean)
		s += lean * float(B.theme(defs, String(tids[i])).get("env", EMPTY).get("stone", 0.0))
	return s / sum if sum > 0.0 else 0.0


## Belonging: stone laid where they live, for how much it is their kind of place.
static func _stone_ways(world, defs, e, c: Dictionary) -> Dictionary:
	if off or not c.light or float(Lazy.l(BENT).env_kept(world, c.hid).get("stone", 0.0)) >= 1.0:
		return EMPTY
	var full: float = float(Lazy.l(BENT).cfg(defs).get("env", EMPTY).get("full", EMPTY).get("stone", 40.0))
	var land: float = float(defs.get_def("needs", "belonging").change.get("per_shared_land", 0.0))
	return _stone(world, defs, e, c, land / full)


## Comfort: the same, for those who like it: paved ways, and stone the kind they'd have.
static func _stone_home(world, defs, e, c: Dictionary) -> Dictionary:
	if off or not c.light or _paved(world, c.hid) >= 100.0:
		return EMPTY
	return _stone(world, defs, e, c, 0.0)


static func _stone(world, defs, e, c: Dictionary, per_liking: float) -> Dictionary:
	var p := stone_tile(world, defs, c.hid)
	if p.x < 0:
		return EMPTY
	var liked := likes_stone(world, defs, e)
	if liked < STONE_LIKED:
		return EMPTY
	var gives: float = per_liking * liked if per_liking > 0.0 else _tile_comfort(defs, STONE_PATH)
	var h := _lay_hours(defs, STONE_PATH)
	var inp: Dictionary = defs.get_def("paths", STONE_PATH).lay.inputs[0]
	if int(c.home_has.get(String(inp.item), 0)) >= int(inp.qty) + _promised(world, defs, c.home, String(inp.item)):
		return {"goal": "lay_paths", "at": [p.x, p.y], "kind": STONE_PATH, "own": 1, "skill": BUILD_SKILL, "gives": gives, "hours": h}
	for pid in Lazy.l(SELLING)._gatherers(defs, String(inp.item)):   # none to spare: a round at the rock first
		var d: Dictionary = defs.get_def("processes", pid)
		if int(c.supply.get(pid, 0)) > 0 and Lazy.l(SELLING)._tool_to_hand(defs, e, d, c.have):
			var n: int = Lazy.l(SELLING)._out_qty(d, String(inp.item))
			return {"goal": "pursue_aim", "process": String(pid), "skill": String(d.get("skill", "")), "gives": gives * n,
					"hours": float(d.labour_minutes) / 60.0 + h * n}
	return EMPTY


## What the plans at home still wait for of `item`: theirs before any path.
static func _promised(world, defs, home: Rect2i, item: String) -> int:
	var B = Lazy.l(BUILDING)
	var n := 0
	for pl in world.plans:
		if B.of_home(world, pl, home):
			n += int(B.missing(defs, pl).get(item, 0))
	return n


static var _stone_memo := {}   # home -> [key, the network, the next index]

## The next tile of home's ways that isn't stone and would take it, (-1, -1) for none.
static func stone_tile(world, defs, hid: String) -> Vector2i:
	var P = Lazy.l(PATHS)
	var net: Array = P.network(world, defs, hid)
	var key := [world.get_instance_id(), world.paths_rev, world.map.ground_key(), world.plans.size()]
	var got = _stone_memo.get(hid)
	if got != null and got[0] == key and is_same(got[1], net):
		return got[2]
	var out := Vector2i(-1, -1)
	for p in net:
		if P.rank(defs, P.at(world, p)) >= P.rank(defs, STONE_PATH) or P.lay_refusal(world, defs, null, STONE_PATH, p, false) != "" \
				or (not world.plans.is_empty() and Lazy.l(BUILDING).plan_at(world, defs, p) != null):
			continue
		out = p
		break
	_stone_memo[hid] = [key, net, out]
	return out


## Away from the player: up to `n` tiles laid in stone, from home's stores. How many.
static func pave(world, defs, e, n: int) -> int:
	var P = Lazy.l(PATHS)
	var hid := Places.home_id(world, e)
	var inp: Dictionary = defs.get_def("paths", STONE_PATH).lay.inputs[0]
	var done := 0
	while done < n and hid != "" and Places.count_at(world, defs, Places.area(world, hid), String(inp.item)) >= int(inp.qty) + _promised(world, defs, Places.area(world, hid), String(inp.item)):
		var p := stone_tile(world, defs, hid)
		if p.x < 0:
			break
		P._pay_from_home(world, defs, e, STONE_PATH, defs.get_def("paths", STONE_PATH).lay.inputs)
		P.set_kind(world, defs, p, STONE_PATH)
		P._credit(world, defs, e, STONE_PATH)
		done += 1
	return done


static func _stone_day(world, defs, d, way: Dictionary, hours: float) -> float:
	if way.has("process"):
		return Lazy.l(CHRONICLE)._work(world, defs, d.e, String(way.process), minf(hours, PAVE_HOURS), d.store.storage, d.slots, d.supply, d.taken, d.home)
	var h := _lay_hours(defs, STONE_PATH)
	return h * pave(world, defs, d.e, int(minf(hours, PAVE_HOURS) / h))


# --- a varied table (varied_table) ---------------------------------------------------------------

static var _wild_defs = null
static var _wild := []

## The gatherings that bring in something to eat, [process, item].
static func wild_foods(defs) -> Array:
	if not is_same(_wild_defs, defs):
		_wild_defs = defs
		_wild = []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("kind", "")) != "gather":
				continue
			for o in d.outputs:
				if _is_food(defs, String(o.item)):
					_wild.append([String(pid), String(o.item)])
					break
	return _wild


static func _is_food(defs, item: String) -> bool:
	return float(defs.get_def("items", item).get("properties", EMPTY).get("nutrition", 0.0)) > 0.0


## Whether `e` has eaten `item` in the days that Comfort remembers.
static func _had_lately(world, defs, e, item: String) -> bool:
	return Clock.day(world.time) - int(e.ai.get("ate", EMPTY).get(item, -1000)) < int(_comfort_data(defs).variety_days)


## Comfort: something from the land they haven't eaten lately, that home has none of.
static func _other_food(world, defs, e, c: Dictionary) -> Dictionary:
	if off or not c.light or c.supply.is_empty():
		return EMPTY
	var parts: Dictionary = Lazy.l(LONGING)._comfort(world, defs, e)
	var lack := -float(parts.get("variety", 0.0))
	if lack <= 0.0:
		return EMPTY
	var gives: float = minf(lack, lack / maxf(1.0, float(parts.variety_want) - float(parts.variety_n)))
	var heads: int = Places.members(world, c.hid).size()
	var best: Dictionary = EMPTY
	for row in wild_foods(defs):
		if int(c.supply.get(row[0], 0)) <= 0 or int(c.have.get(row[1], 0)) >= heads or _had_lately(world, defs, e, row[1]) or c.get("not_now", EMPTY).has(row[0]):
			continue
		var d: Dictionary = defs.get_def("processes", row[0])
		if not Lazy.l(SELLING)._tool_to_hand(defs, e, d, c.have):
			continue
		var h := float(d.labour_minutes) / 60.0
		if best.is_empty() or h < float(best.hours):
			best = {"goal": "pursue_aim", "process": row[0], "gives": gives, "hours": h, "skill": String(d.get("skill", ""))}
	return best


static func _other_food_day(world, defs, d, way: Dictionary, hours: float) -> float:
	return Lazy.l(CHRONICLE)._work(world, defs, d.e, String(way.process), minf(hours, FOOD_HOURS), d.store.storage, d.slots, d.supply, d.taken, d.home)


# --- hangings, and dyed clothes (hangings_wanted, dye_for_esteem) ----------------------------------

## Whether anything can be woven or dyed at a home at all, {loom, dye}: asked once an hour a home, before anyone in it
## is looked at (few have a loom, and fewer a vat).
static func _shop(world, defs, hid: String, home: Rect2i) -> Dictionary:
	var memo: Dictionary = Lazy.l(LONGING)._home_hour(world, hid)
	if not memo.has("shop"):
		var D = Lazy.l(DYES)
		memo["shop"] = {"loom": Places.station_in(world, defs, home, "loom") != null,
				"dye": Places.station_in(world, defs, home, D.VAT) != null or Places.stock(world, defs, home).any(func(st): return D.is_dyed(defs, String(st.item)))}
	return memo.shop


## The hours of a round of `pid` for `e`, with what it lacks made or gathered first; INF if it can't be had.
static func _reach(world, defs, e, c: Dictionary, pid: String) -> float:
	if not c.can.has(pid):
		c.can[pid] = Lazy.l(TEXTILES).can_do(world, defs, e, pid, c.home)
	if not c.can[pid] or c.get("not_now", EMPTY).has(pid):
		return INF
	var S = Lazy.l(SELLING)
	if not c.has("sub"):
		c["sub"] = {}
	var h: float = Lazy.l(TEXTILES).round_hours(world, defs, e, pid)
	for i in defs.get_def("processes", pid).inputs:
		var short: int = int(i.qty) - int(c.have.get(String(i.item), 0))
		if short > 0:
			var src: Array = S.source(world, defs, e, String(i.item), c.have, c.supply, c.home, S.DEPTH, c.sub)
			if src.is_empty():
				return INF
			h += float(short) * float(src[0])
	return h if h <= float(c.get("most", INF)) else INF


## Whether the wall they sleep by is bare, and they'd have more comfort.
static func bare_wall(world, defs, e) -> bool:
	if e.bed == null or Lazy.l(LONGING).short_of(defs, e, "comfort") <= 0.0:
		return false
	var s = world._dwelling_at.get(Vector2i(e.bed))
	return s != null and Places.dwelling(defs, s) and Lazy.l(DYES).hung(s) == 0


static func _weaves(defs) -> String:
	var all: Array = Lazy.l("res://sim/systems/knowledge.gd").makers(defs, Lazy.l(DYES).HANGING)
	return String(all[0]) if not all.is_empty() else ""


## Comfort: a hanging for that wall, woven, if they can, while home has none waiting to be hung.
static func _hanging(world, defs, e, c: Dictionary) -> Dictionary:
	if off or not _shop(world, defs, c.hid, c.home).loom or int(c.have.get(Lazy.l(DYES).HANGING, 0)) > 0 or not bare_wall(world, defs, e):
		return EMPTY
	var pid := _weaves(defs)
	var h := _reach(world, defs, e, c, pid) if pid != "" else INF
	return {"p": pid, "gives": float(_comfort_data(defs).get("hanging", 0.0)) * _lasting(defs), "hours": h, "skill": String(defs.get_def("processes", pid).get("skill", ""))} if h < INF else EMPTY


static func _hanging_still(world, defs, e, home: Rect2i) -> bool:
	return Places.count_at(world, defs, home, Lazy.l(DYES).HANGING) == 0 and bare_wall(world, defs, e)


static var _dyed_defs = null
static var _dyed_rows := []

## What makes a dyed garment, [process, garment, slot], the data's order: a garment dyed, or one sewn of dyed cloth.
static func dyed_garments(defs) -> Array:
	if not is_same(_dyed_defs, defs):
		_dyed_defs = defs
		_dyed_rows = []
		var D = Lazy.l(DYES)
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("kind", "")) != "craft" or d.outputs.is_empty():
				continue
			var item := String(d.outputs[0].item)
			var slot := String(defs.get_def("items", item).get("slot", ""))
			if slot != "" and D.is_dyed(defs, item):
				_dyed_rows.append([String(pid), item, slot])
	return _dyed_rows


## What another dyed piece would do for `e`'s esteem: nothing when they show all that counts, or have all they want.
static func dyed_gain(defs, e) -> float:
	var ec: Dictionary = defs.get_def("needs", "esteem").change if defs.has("needs", "esteem") else EMPTY
	if off or ec.is_empty() or Lazy.l(LONGING).short_of(defs, e, "esteem") <= 0.0:
		return 0.0
	return minf(float(ec.get("per_dyed", 0.0)), float(ec.get("dyed_max", 0.0)) - float(Lazy.l(DYES).esteem_part(defs, e, ec)))


## Whether `item`, no warmer than `has` which they wear, would be put on for its colour (Clothes.better_in).
static func would_show(defs, e, item: String, has: String) -> bool:
	var D = Lazy.l(DYES)
	return D.is_dyed(defs, item) and not D.is_dyed(defs, has) and dyed_gain(defs, e) > 0.0


## Esteem: one of the things they wear, dyed, or the like of it in colour: never one less warm.
static func _dye(world, defs, e, c: Dictionary) -> Dictionary:
	if off or not _shop(world, defs, c.hid, c.home).dye:
		return EMPTY
	var gives := dyed_gain(defs, e)
	return _dyed_for(world, defs, e, e, c, gives) if gives > 0.0 else EMPTY


## A dyed garment `e` could make for `who`, as a way worth `gives`: of a slot of theirs not in colour yet, as warm as
## what they wear in it.
static func _dyed_for(world, defs, e, who, c: Dictionary, gives: float) -> Dictionary:
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var worn: Dictionary = Needs.worn(defs, who)
	var grades: Dictionary = EMPTY
	var best: Dictionary = EMPTY
	for row in dyed_garments(defs):
		var has := String(worn.get(row[2], ""))
		if has != "" and Lazy.l(DYES).is_dyed(defs, has):
			continue
		if not c.can.has(row[0]):
			c.can[row[0]] = Lazy.l(TEXTILES).can_do(world, defs, e, row[0], c.home)
		if not c.can[row[0]]:
			continue
		if int(c.home_has.get(row[1], 0)) > 0:
			return EMPTY   # (one waits at home: put on as they next dress)
		if grades.is_empty():
			grades = Needs.worn_grades(defs, who)
		if has != "" and float(Needs._warmth(defs, row[1], 0)) < float(Needs._warmth(defs, has, int(grades.get(row[2], 0)))):
			continue
		var h := _reach(world, defs, e, c, row[0])
		if h < INF and (best.is_empty() or h < float(best.hours)):
			best = {"p": row[0], "gives": gives, "hours": h, "skill": String(defs.get_def("processes", row[0]).get("skill", ""))}
	return best


static func _dye_still(world, defs, e, home: Rect2i) -> bool:
	return dyed_gain(defs, e) > 0.0 and not _dyed_waits(world, defs, home)


static func _dyed_waits(world, defs, home: Rect2i) -> bool:
	return dyed_garments(defs).any(func(row): return Places.count_at(world, defs, home, row[1]) > 0)


## The day step: what they dyed, put on as soon as it is dry.
static func _dye_after(world, defs, d) -> void:
	Lazy.l("res://sim/systems/clothes.gd").wake(world, defs, d.e, true)


## Whether nobody at home but the one who can't would make it: somebody asks for what they can't make themselves.
static func _asks(world, defs, o, home: Rect2i) -> String:
	if o.id == world.pc or not Lazy.l(LONGING).moved(world, defs, o):
		return ""
	var T = Lazy.l(TEXTILES)
	var shop := _shop(world, defs, Places.home_id(world, o), home)
	if bare_wall(world, defs, o) and not (shop.loom and T.can_do(world, defs, o, _weaves(defs), home)):
		return Lazy.l(DYES).HANGING
	if dyed_gain(defs, o) > 0.0 and not (shop.dye and dyed_garments(defs).any(func(row): return T.can_do(world, defs, o, row[0], home))):
		return DYED
	return ""


## Esteem: what a housemate has asked for, a hanging or something dyed, worth more to be asked for.
static func _asked(world, defs, e, c: Dictionary) -> Dictionary:
	return _made_for(world, defs, e, c, _rate(defs, "esteem") * ASKED_SHARE)


## Purpose: the same, for somebody with a trade: work at it that is wanted, before any other.
static func _order(world, defs, e, c: Dictionary) -> Dictionary:
	return _made_for(world, defs, e, c, _rate(defs, "purpose") * float(Lazy.l(LONGING).TRADE_SHARE) * ASKED_SHARE)


static func _made_for(world, defs, e, c: Dictionary, rate: float) -> Dictionary:
	if off:
		return EMPTY
	var shop := _shop(world, defs, c.hid, c.home)
	if not shop.loom and not shop.dye:
		return EMPTY
	var T = Lazy.l(TEXTILES)
	var weaves := _weaves(defs)
	var hangs: bool = shop.loom and weaves != "" and int(c.have.get(Lazy.l(DYES).HANGING, 0)) == 0 and T.can_do(world, defs, e, weaves, c.home)
	var dyes: bool = shop.dye and dyed_garments(defs).any(func(row): return T.can_do(world, defs, e, row[0], c.home))
	if not hangs and not dyes:
		return EMPTY
	for o in Places.members(world, c.hid):
		if o == e:
			continue
		var what := _asks(world, defs, o, c.home)
		if what == DYED and dyes:
			var way := _dyed_for(world, defs, e, o, c, 1.0)
			if not way.is_empty():
				way["gives"] = rate * float(way.hours)
				return way
		elif what != "" and what != DYED and hangs:
			var h := _reach(world, defs, e, c, weaves)
			if h < INF:
				return {"p": weaves, "gives": rate * h, "hours": h, "skill": String(defs.get_def("processes", weaves).get("skill", ""))}
	var abroad := asked_abroad(world, defs, c.hid)
	if hangs and abroad.has(Lazy.l(DYES).HANGING):
		var h := _reach(world, defs, e, c, weaves)
		if h < INF:
			return {"p": weaves, "gives": rate * h, "hours": h, "skill": String(defs.get_def("processes", weaves).get("skill", ""))}
	if dyes and abroad.has(DYED) and not _dyed_waits(world, defs, c.home):
		var best: Dictionary = EMPTY
		for row in dyed_garments(defs):
			var h := _reach(world, defs, e, c, row[0])
			if h < INF and (best.is_empty() or h < float(best.hours)):
				best = {"p": row[0], "gives": rate * h, "hours": h, "skill": String(defs.get_def("processes", row[0]).get("skill", ""))}
		return best
	return EMPTY


## What the villages a trader goes to would like and can't make (`to_buy`), {what: true}: word of it comes home with
## whoever trades. Once an hour a village, for one with somebody who could make it.
static func asked_abroad(world, defs, hid: String) -> Dictionary:
	var memo: Dictionary = Lazy.l(LONGING)._home_hour(world, hid)
	if not memo.has("abroad"):
		var out := {}
		var R = Lazy.l("res://sim/systems/rounds.gd")
		for p in world.map.places:
			var pid := String(p.id)
			if pid == hid or Places.members(world, pid).is_empty() or float(Lazy.l("res://sim/systems/ways.gd").between(world, hid, pid)) > R.REACH:
				continue
			var theirs: Dictionary = Lazy.l(LONGING)._home_hour(world, pid)
			if not theirs.has("to_buy"):
				theirs["to_buy"] = to_buy(world, defs, pid)
			if theirs.to_buy.has("item"):
				out[String(theirs.to_buy.item)] = true
		memo["abroad"] = out
	return memo.abroad


static func _asked_still(world, defs, e, home: Rect2i) -> bool:
	if Places.count_at(world, defs, home, Lazy.l(DYES).HANGING) > 0 or _dyed_waits(world, defs, home):
		return false
	var abroad := asked_abroad(world, defs, Places.home_id(world, e))
	return abroad.has(Lazy.l(DYES).HANGING) or abroad.has(DYED) or Places.members(world, Places.home_id(world, e)).any(func(o): return o != e and _asks(world, defs, o, home) != "")


# --- what a village's trader is asked to bring home (Rounds.want_of) -------------------------------

## What the people of `pid` want that nobody of it can make: a hanging, dyed clothes, or, tired of the same food,
## anything else to eat. "" for nothing. Read when a village rolls to send a trader, after all it needs.
static func to_buy(world, defs, pid: String) -> Dictionary:
	if off:
		return EMPTY
	var home: Rect2i = Places.area(world, pid)
	var folk: Array = Places.members(world, pid).filter(func(o): return Lazy.l(LONGING).free_to(world, defs, o))
	var S = Lazy.l(SELLING)
	var n := {}
	var H: String = Lazy.l(DYES).HANGING
	var bare := 0
	var plain := 0
	var tired := 0
	for o in folk:
		bare += int(bare_wall(world, defs, o))
		plain += int(dyed_gain(defs, o) > 0.0)
		if Lazy.l(LONGING).short_of(defs, o, "comfort") > 0.0 and float(Lazy.l(LONGING)._comfort(world, defs, o).get("variety", 0.0)) < 0.0:
			tired += 1
	if bare > 0 and Places.count_at(world, defs, home, H) == 0 and not S.makes_it(world, defs, pid, folk, H):
		n[H] = bare
	if plain > 0 and not _dyed_waits(world, defs, home) and not dyed_garments(defs).any(func(row): return S.makes_it(world, defs, pid, folk, row[1])):
		n[DYED] = plain
	if tired > 0:
		n[FOOD] = tired
	var best := ""
	for k in [H, DYED, FOOD]:   # (what most of them want; alike, in this order)
		if n.has(k) and (best == "" or int(n[k]) > int(n[best])):
			best = k
	if best == "":
		return EMPTY
	var want := {"k": "wish", "item": best, "n": int(n[best])}
	if best == FOOD:   # (what they have at home is no change)
		var had := {}
		for st in Places.stock(world, defs, home):
			if _is_food(defs, String(st.item)):
				had[String(st.item)] = 1
		want["had"] = had
	return want


## What `pid` could part with of what a trader was asked for: hangings (its own bare walls take theirs in the
## night), clothes past what it keeps, and food of a kind the other hasn't, from a village not short itself.
static func spare_of(world, defs, pid: String, want: Dictionary) -> int:
	var home: Rect2i = Places.area(world, pid)
	var what := String(want.get("item", ""))
	var heads: int = Places.members(world, pid).size()
	if what == FOOD and heads > 0 and Places.food_at(world, defs, home) < 8.0 * Lazy.l(PRIORITIES)._per_day(defs, "nutrition") * heads:
		return 0
	var n := 0
	var seen := {}
	for st in Places.stock(world, defs, home):
		var item := String(st.item)
		if seen.has(item) or not is_wished(defs, what, item, want.get("had", EMPTY)):
			continue
		seen[item] = true
		if what == DYED:
			n += int(Lazy.l(SELLING).waiting(world, defs, home, item, heads))
		elif what == FOOD:
			n += int(Places.count_at(world, defs, home, item)) / 2
		else:
			n += int(Places.count_at(world, defs, home, item))
	return n


## Whether `item` is the kind of thing asked for (`what`). `had` is what the village has already, for a change of food.
static func is_wished(defs, what: String, item: String, had := EMPTY) -> bool:
	match what:
		DYED:
			return Lazy.l(DYES).is_dyed(defs, item) and String(defs.get_def("items", item).get("slot", "")) != ""
		FOOD:
			return _is_food(defs, item) and not had.has(item)
	return item == what


## What a village parts with to a trader asked for it (Rounds._allow): {item: how many} of what it was made to give.
static func allowed(world, defs, pid: String, want: Dictionary) -> Dictionary:
	var out := {}
	if String(want.get("item", "")) == FOOD:
		return out   # (food by the usual rule)
	var left := spare_of(world, defs, pid, want)
	for st in Places.stock(world, defs, Places.area(world, pid)):
		if left > 0 and not out.has(String(st.item)) and is_wished(defs, String(want.item), String(st.item)):
			out[String(st.item)] = left
	return out


static func wish_words(defs, what: String, n := 1) -> String:
	match what:
		DYED:
			return "dyed clothes"
		FOOD:
			return "different food"
	return Lazy.l("res://sim/systems/trade.gd").key_words(defs, what, n)


# --- longing to be loved (long_to_be_loved) --------------------------------------------------------

static func _kind_today(world, e) -> int:
	var k: Dictionary = e.ai.get(KIND, EMPTY)
	return int(k.get("n", 0)) if int(k.get("d", -1)) == Clock.day(world.time) else 0


## Those at home who think least of `e`, least first (the player aside: they have their own mind about gifts).
static func coldest(world, e, hid: String) -> Array:
	var rows := []
	for o in Places.members(world, hid):
		if o != e and o.id != world.pc and o.kind == "person" and not o.in_break and not o.ai.has("undead"):
			rows.append([float(world.opinions.get(Vector2i(o.id, e.id), 0.0)), int(o.id)])
	rows.sort()
	return rows.map(func(r): return world.entities[r[1]])


## Purpose, for somebody whose goal is to be thought well of: whoever thinks least of them, seen to.
static func _be_kind(world, defs, e, c: Dictionary) -> Dictionary:
	if not wants_love(defs, e) or not c.light:
		return EMPTY
	var n := _kind_today(world, e)
	if n >= KIND_A_DAY:
		return EMPTY
	var them := coldest(world, e, c.hid)
	for i in them.size():
		var o = them[(n + i) % them.size()]
		var item := present(world, defs, e, o, c.home)
		if e.tier != 1 or _about(o, item):
			return {"goal": KIND_GOAL, "target": int(o.id), "item": item, "gives": _rate(defs, "purpose") * KIND_HOURS, "hours": KIND_HOURS, "skill": "social"}
	return EMPTY


## In the bubble: whether `o` is about to be seen to. A thing can be handed to somebody at their work; for a talk or a
## lesson nobody is stopped.
static func _about(o, item: String) -> bool:
	if o.tier != 1 or o.pos == null or o.in_break:
		return false
	return o.action == null or String(o.action.type) == "walk" or (item != "" and not String(o.action.type) in ["sleep", "chat", "teach"])


## Something of the household's to spare (Selling.waiting: past what it keeps) that `o` would wear, or "".
static func present(world, defs, e, o, home: Rect2i) -> String:
	var K = Lazy.l(KINDNESS)
	if float(world.opinions.get(Vector2i(o.id, e.id), 0.0)) < K.GIFT_REFUSED_BELOW:
		return ""
	var heads: int = Places.members(world, Places.home_id(world, e)).size()
	var stock: Array = Places.stock(world, defs, home)
	var best := ""
	var most := GIFT_LEAST
	for row in Lazy.l("res://sim/systems/clothes.gd").better_in(defs, o, {"storage": stock}):
		var item := String(row[0])
		if K.giftable(defs, item) and Lazy.l(SELLING).waiting(world, defs, home, item, heads) > 0:
			var w: float = K.warmth_of(world, defs, e, o, item, int(row[2]))
			if w > most:
				best = item
				most = w
	return best


## The bubble: what they bring fetched, then over to them, and the kindness done.
static func act(world, defs, e, goal: Dictionary) -> void:
	var A = Lazy.l(AI)
	var o = world.entities.get(int(goal.target))
	var item := String(goal.get("item", ""))
	if o == null or not o.alive or not _about(o, item):
		A._bench(world, e, KIND_GOAL)
		return
	if item != "" and Inventory.count(e.inventory, item) < 1:
		if not A._fetch_home(world, defs, e, Places.home_area(world, e), null, item, 1):
			A._bench(world, e, KIND_GOAL)
		return
	if (Vector2(o.pos) - Vector2(e.pos)).length() > 1.5:
		var spot: Vector2i = Places.by_person(world, defs, o.pos, e.pos, e)
		if spot.x < 0 or not A._walk(world, defs, e, spot):
			A._bench(world, e, KIND_GOAL)
		return
	if item == "":   # an hour together, as any company
		var until: int = world.time + int(defs.config.person.chat_minutes) * 60
		e.action = {"type": "chat", "with": o.id, "since": world.time, "until": until, "lead": true}
		o.action = {"type": "chat", "with": e.id, "since": world.time, "until": until, "lead": false}
	do_kindness(world, defs, e, o, item, true)


## The kindness itself: the gift handed over, else a lesson in what they lack, else company.
static func do_kindness(world, defs, e, o, item: String, near := false) -> String:
	var did := "company"
	var K = Lazy.l(KINDNESS)
	if item != "" and Inventory.count(e.inventory, item) > 0 and (near or o.tier != 1):
		var at = e.pos
		if not near:
			e.pos = o.pos   # (positions are abstract away from the player)
		if K.gift(world, defs, e, o, item) == "":
			did = "gift"
		e.pos = at
	if did == "company":
		var what: Dictionary = Lazy.l(FELLOWSHIP).lesson_for(world, defs, e, o) if Lazy.l(FELLOWSHIP).of_an_age_to_learn(world, defs, o) else EMPTY
		if not what.is_empty():
			Lazy.l(FELLOWSHIP).give(world, defs, e, o, what, KIND_HOURS)
			did = "lesson"
		if not near:
			Lazy.l(SOCIAL).chatted(world, defs, e.id, o.id)
	e.ai[KIND] = {"d": Clock.day(world.time), "n": _kind_today(world, e) + 1}
	var s: Dictionary = Lazy.l(LONGING)._state(e)
	s["p"] = int(s.get("p", 0)) + roundi(100.0 * KIND_HOURS)
	return did


## Away from the player, an hour of it.
static func act_away(world, defs, e, goal: Dictionary) -> void:
	var o = world.entities.get(int(goal.target))
	if o == null or not o.alive or o.tier == 1:
		Lazy.l(AI)._bench(world, e, KIND_GOAL)
		return
	_bring(world, defs, e, String(goal.get("item", "")), Places.home_area(world, e))
	do_kindness(world, defs, e, o, String(goal.get("item", "")))


static func _bring(world, defs, e, item: String, home: Rect2i) -> void:
	if item != "" and Inventory.count(e.inventory, item) < 1:
		var st = Places.store_with(world, defs, home, item)
		if st != null:
			Inventory.move(st.storage, e.inventory, item, 1, Inventory.BEST)


static func _kind_day(world, defs, d, way: Dictionary, hours: float) -> float:
	var o = world.entities.get(int(way.target))
	if hours < KIND_HOURS or o == null or not o.alive:
		return 0.0
	_bring(world, defs, d.e, String(way.item), d.home)
	do_kindness(world, defs, d.e, o, String(way.item))
	return KIND_HOURS


# --- another craft (second_craft) ------------------------------------------------------------------

## Purpose, for somebody whose goal is several crafts: a craft of the next, or the gathering it is learned at.
static func _next_craft(world, defs, e, c: Dictionary) -> Dictionary:
	for sk in next_skills(defs, e).slice(0, 4):
		if not e.skills.has(sk) and bool(defs.get_def("skills", sk).get("taught_gated", false)):
			continue   # (a teacher first: `to_be_taught`)
		var way: Dictionary = Lazy.l(LONGING)._craft_way(world, defs, e, c, [sk], 1.0, false, "purpose")
		if not way.is_empty():
			return way
		if c.light:
			var pid: String = Lazy.l(AI).aim_process(world, defs, e, sk)
			if pid != "" and int(c.supply.get(pid, 0)) > 0:
				return {"goal": "pursue_aim", "process": pid, "gives": _rate(defs, "purpose"), "hours": 1.0, "skill": sk}
	return EMPTY


static func _next_craft_day(world, defs, d, way: Dictionary, hours: float) -> float:
	return Lazy.l(CHRONICLE)._work(world, defs, d.e, String(way.process), hours, d.store.storage, d.slots, d.supply, d.taken, d.home)

