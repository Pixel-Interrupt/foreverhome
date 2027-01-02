extends RefCounted
## 1.6 (enough_then_craft, own_needs_first; docs/WANTS_160_PLAN.md): what people want for themselves.
## The designer, 2026-12-28, on a fed village that idled and slept: "I'm expecting behaviour to be moving
## beyond gathering roots and more to crafting and refining"; and "if someone is really unhappy they
## should focus on their own needs first - making themselves happy by smithing - before doing chores".
##
## Purpose, Esteem, Comfort, Belonging, and Safety go up and down and, but for loneliness, moved nobody.
## Here they do, in two answers that every tier asks for alike:
##
## **How hard** (`pulls`, `strength`). Of the five, the one furthest below content pulls: how far is its
## level between its `well` and its last stage (data/needs), so each need's own data says what short
## means. The pull runs evenly from just above idling and a spare hour's practice (LOW) to just under
## the household's chores (HIGH). Low spirits lift it over the lesser chores (LIFT), coming in evenly
## round the mood at which people begin to break; it stays under hunger, thirst, cold, a night's sleep,
## a hearth going out, and danger, which are scored above it where they always were. All of it fades as
## the household's food runs down to nothing, from SHORT_DAYS: nobody forges while home starves. Nothing
## is rolled for.
##
## **A small home is fed first** (`stocked`; small_homes_fed_first). A home of SMALL people or fewer, grown
## and children and the player's own like any other, has nobody to make up for a bad week, so nothing here
## moves its people until its stores hold the food the season asks for (Priorities.larder, which is never under
## a standing few days), and a little more (SLACK); they leave off again when the stores fall as
## far below it. What answers Belonging and Safety by its own scoring (`by`) goes on as ever. In a bigger
## home there is no such switch, only the fading above.
##
## **After what** (`SOURCES`, `pick`). A table of what answers each need: a row is a piece of work that
## exists already. A row's `find` looks at the world and answers with a way to do it now, or nothing when
## it can't be had. Of the ways to the need that pulls, the one that gives most for the time wins, their
## hand at it and their leaning counting (`_hand`). When nothing answers that need, the next is asked.
##
##   To add a source, add a row and its `find`. A row is
##     {"id", "need", "at": script path ("" for this one), "find": the name of a static function there}
##   and `find(world, defs, e, c)` (`c`: home, hid, have, supply, fire, light; see `_look`) returns
##     {"gives": points of the need it is good for, "hours": what it takes, "skill": its skill or "", ...}
##   with how it is done, one of
##     "p": a craft (a process id): what it lacks is made or gathered first, and the thing goes to the
##          stores. Nothing more to write: every tier does it.
##     "goal": an AI goal that has its arms already, with whatever keys its option takes ("job",
##          "process", "target"...); and for the day step "day": the name of a static function at the
##          row's script, `day(world, defs, d, way, hours) -> hours used`.
##   or {} when it can't be had now. A row with "by" instead of `find` names an AI goal that answers the
##   need by its own scoring already (company, arms, the watch): it pulls as it did, and the world
##   report counts it (`links_happen`). Add the row's id to scripts/expectations.json (`happens`) too.
##
## **It eases** (`gave`, `made`, `eased`). A day's work at what they live for is part of what Purpose
## settles towards (half as much for work at any other trade), and making things is part of Esteem, up
## to the data's `per_work` at `work_full` hours lately; the hours fade by a fifth a day. The player's
## count as anyone's. Without this the smith at the forge would have been no happier for it: Purpose
## moved only with the slow climb of a skill.
##
## **The day** (`member_day`). In skipped years and far villages the same pull is in hours: the
## household's wants first, then theirs with what is left of the day; the unhappy keep back a share of it
## first (`first_share`). A craft in hand is worked every OWN_DAYS, with the hours saved for it since, so
## that everyone's isn't looked into every day; no hours are lost by it.
##
## **The household's view.** What is made goes into the stores to use or to sell, so it is work for the
## household, and counts (Share). But the hours the unhappy take ahead of the chores are for themselves
## alone and don't (`counts`): water stays undrawn meanwhile, and the people they live with grumble
## through systems/share.gd as they do at anyone idle. The player's character is never moved by any of it.
##
## Driven by: Purpose, Esteem, and Comfort (Belonging and Safety by what answers them already), and Mood.
## Hunger comes before all of them, soonest in a small home.
## Over-optimised: a home of unhappy people leaves its chores undone; a village that frees every hand for
## its crafts is caught by a bad harvest, and its stores fill with goods worth less and less; and a small
## home that hoards food past what the season asks gains nothing more by it than the days it cost.
## Ties and cost: Selling's appraisal, HomeCrafts' and Smithing's rounds, Tailoring, Preserve's dishes,
## Purpose, Standing, Comfort, Share, and the village's own traders, who carry the goods off. One option
## a think, worked out once a person an hour, and only when nothing already beats it. State: `ai.longing`,
## whole numbers and words: `p` and `e`, hundredths of an hour lately; `at`, the craft in hand, and `src`, the source it answers; `u`, the
## hundredths of it taken ahead of the chores; `out`, things made and not yet put away; `b`, hundredths of
## an hour done of a round too long for the day, or saved for the day they sit down to it (the day step).
## And `ai.larder_ok`, 1 on the people of a small home while its stores count as good.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")

const SELLING := "res://sim/systems/selling.gd"
const HOME_CRAFTS := "res://sim/systems/home_crafts.gd"
const TAILORING := "res://sim/systems/tailoring.gd"
const TEXTILES := "res://sim/systems/textiles.gd"
const COMFORT := "res://sim/systems/comfort.gd"
const PURPOSE := "res://sim/systems/purpose.gd"
const LEANINGS := "res://sim/systems/leanings.gd"
const PRIORITIES := "res://sim/systems/priorities.gd"

const WISHES := "res://sim/systems/wishes.gd"
const WARY := "res://sim/systems/wary.gd"
const RICHES := "res://sim/systems/riches.gd"

const GOAL := "longing"
const KEY := "longing"
const NEEDS := ["purpose", "esteem", "comfort", "belonging", "safety"]   # (ties in this order)

const SOURCES := [
	{"id": "goal_craft", "need": "purpose", "at": "", "find": "_goal_craft"},      # the craft they live for
	{"id": "goal_gather", "need": "purpose", "at": "", "find": "_goal_gather", "day": "_goal_gather_day"},   # or the gathering
	{"id": "best_trade", "need": "purpose", "at": "", "find": "_best_trade"},      # else the trade they're best at
	{"id": "fine_work", "need": "esteem", "at": "", "find": "_fine_work"},         # the thing others would value most
	{"id": "own_clothes", "need": "comfort", "at": "", "find": "_own_clothes", "day": "_own_clothes_day"},
	{"id": "new_dish", "need": "comfort", "at": "", "find": "_new_dish"},          # a dish they haven't had lately
	{"id": "company", "need": "belonging", "by": "company"},
	{"id": "call", "need": "belonging", "at": "res://sim/systems/company.gd", "find": "_call", "day": "_see_day"},     # on somebody they think well of, a walk away
	{"id": "ask_in", "need": "belonging", "at": "res://sim/systems/company.gd", "find": "_ask_in", "day": "_see_day"},   # ...and asking them to come and live with them
	{"id": "move_for_company", "need": "belonging", "by": "move_for_company"},     # (Moving's weighing, company.gd `draw`)
	{"id": "feast_for_company", "need": "belonging", "by": "feast_for_company"},   # (Comfort's feast, called by company.gd `calls_feast`)
	{"id": "goal_company", "need": "purpose", "at": "res://sim/systems/company.gd", "find": "_goal_company", "day": "_see_day"},   # a friend, a partner, or a family to live for
	{"id": "arms", "need": "safety", "by": "arm"},
	{"id": "watch", "need": "safety", "by": "keep_watch"},
	{"id": "walls", "need": "safety", "at": WARY, "again": true, "find": "_walls", "day": "_day"},           # (systems/wary.gd) across the roads home...
	{"id": "tower", "need": "safety", "at": WARY, "again": true, "find": "_tower", "day": "_day"},           # ...a watchtower...
	{"id": "lights", "need": "safety", "at": WARY, "again": true, "find": "_lights", "day": "_day"},         # ...and lights for the night
	# (systems/wishes.gd; `again`: found afresh each think, for the next tile, plan, or person; `still`: whether a craft in hand is wanted yet, `after`: once it is made)
	{"id": "build", "need": "purpose", "at": WISHES, "again": true, "find": "_build", "day": "_build_day"},                 # whoever lives for building
	{"id": "be_kind", "need": "purpose", "at": WISHES, "again": true, "find": "_be_kind", "day": "_kind_day"},              # ...for being thought well of
	{"id": "next_craft", "need": "purpose", "at": WISHES, "find": "_next_craft", "day": "_next_craft_day"},  # ...for several crafts
	{"id": "order", "need": "purpose", "at": WISHES, "find": "_order", "still": "_asked_still"},             # ...or for a trade, and asked for its work
	# (systems/riches.gd; `made`: told of each round's goods, item and how many)
	{"id": "to_sell", "need": "purpose", "at": RICHES, "find": "_to_sell", "made": "_made_day"},             # ...for wealth: what pays best
	{"id": "own_stall", "need": "purpose", "at": RICHES, "again": true, "find": "_stall", "day": "_stall_day"},   # ...and over to the stall with it
	{"id": "dye", "need": "esteem", "at": WISHES, "find": "_dye", "still": "_dye_still", "after": "_dye_after"},
	{"id": "asked", "need": "esteem", "at": WISHES, "find": "_asked", "still": "_asked_still"},              # what a housemate asked for
	{"id": "other_food", "need": "comfort", "at": WISHES, "again": true, "find": "_other_food", "day": "_other_food_day"},
	{"id": "hanging", "need": "comfort", "at": WISHES, "find": "_hanging", "still": "_hanging_still"},
	{"id": "paths", "need": "comfort", "at": WISHES, "again": true, "find": "_paths", "day": "_paths_day"},
	{"id": "stone_home", "need": "comfort", "at": WISHES, "again": true, "find": "_stone_home", "day": "_stone_day"},
	{"id": "stone_ways", "need": "belonging", "at": WISHES, "again": true, "find": "_stone_ways", "day": "_stone_day"},
]

const LOW := 0.125        # above idling (0.05) and a spare hour's practice (AI.FOCUS_SCORE 0.12)
const HIGH := 0.207       # ...to above a life's aim and the village's project (0.205), under every chore (a lamp 0.21)
const LIFT := 0.118       # low spirits: over water, wood, and building (0.27 to 0.32), under laying by (0.33) and any need (0.35)
const LIFT_SPREAD := 10.0 # points of mood either side of where people begin to break: none of it above, all below
const LIFT_FROM := 0.2    # ...in full for someone this short of what they want
const STIR := 0.005      # 1.7: ...and for the lazy, this much over idling
const FIRST_MOST := 0.5   # the day step: the most of a day the unhappy keep back for themselves
const SHORT_DAYS := 6.0   # days of food a head under which home comes first (Rounds.SHORT_DAYS)
const SMALL := 3          # a home of so many or fewer is fed before anything here moves its people
const SLACK := 0.1        # ...from this much over the food its season asks for, until this much under it
const LARDER_OK := "larder_ok"
const TRADE_SHARE := 0.5  # work at any other trade, against the craft they live for
const BEGUN_MOST := 4.0   # the day step: hours of a round begun one day and finished another
const OWN_DAYS := 3        # the day step: how often somebody sits down to the craft in hand, with the hours saved for it since
const SAVED_MOST := 12.0  # ...and the most hours saved
const WEIGH_DAYS := 6      # ...and how often it is weighed against the others (a multiple of OWN_DAYS)
const FADE := 0.8         # the hours lately, a day on
const HAND_FULL := 20.0   # levels of a skill that double what it gives them
const DISH_LEFT := 1      # a dish the stores hold this many of a head isn't new
const EMPTY := {}


# --- how hard ------------------------------------------------------------------------------------

## How far `need` lies from content (0) to its worst (1), by its own data.
static func short_of(defs, e, need: String) -> float:
	if not defs.has("needs", need) or not e.needs.has(need):
		return 0.0
	var d: Dictionary = defs.get_def("needs", need)
	var well: Dictionary = d.get("well", EMPTY)
	if well.is_empty() or d.stages.is_empty():
		return 0.0
	var top := float(well.at_or_above)
	return clampf((top - float(e.needs[need])) / maxf(1.0, top - float(d.stages[-1].at_or_below)), 0.0, 1.0)


## The needs below content, [[how far, need]], furthest first. Somebody content in all that work answers
## keeps a hand in at their craft with an hour to spare: the pull at its least, not a stop.
static func pulls(defs, e) -> Array:
	var out := []
	for need in NEEDS:
		var s := short_of(defs, e, need)
		if s > 0.0:
			out.append([s, need])
	out.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and NEEDS.find(a[1]) < NEEDS.find(b[1])))
	if not out.any(func(r): return r[1] == "purpose") and e.needs.has("purpose"):
		out.append([0.0, "purpose"])
	return out


## Low spirits, 0 to 1, evenly over LIFT_SPREAD either side of the mood people begin to break at.
static func unhappy(defs, e) -> float:
	var at := float(defs.config.person.break_below_mood)
	return clampf((at + LIFT_SPREAD - float(Needs.mood(defs, e))) / (2.0 * LIFT_SPREAD), 0.0, 1.0)


## How far home is from having food at all: 1 at SHORT_DAYS a head or more, 0 with none.
static func fed(world, defs, hid: String) -> float:
	var memo := _home_hour(world, hid)
	if not memo.has("fed"):
		var per: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
		memo["fed"] = clampf(float(Places.food_days(world, defs, hid, per).days) / SHORT_DAYS, 0.0, 1.0)
	return memo.fed


## Whether home has the food for its people to be moved by any of this: a bigger home always, a small one
## with a good store for the season. Asked once a home an hour; between the two bounds of SLACK it stays as
## it was, which is kept on its people (`ai.larder_ok`), so that a reloaded world goes on alike.
static func stocked(world, defs, hid: String) -> bool:
	var memo := _home_hour(world, hid)
	if not memo.has("stocked"):
		var P = Lazy.l(PRIORITIES)
		var folk: Array = P.members(world, hid)
		var good := true
		if folk.size() <= SMALL:
			var l: Dictionary = P.larder(world, defs, hid)
			var was: bool = folk.any(func(o): return o.ai.has(LARDER_OK))
			good = float(l.have) >= float(l.want) * (1.0 - SLACK if was else 1.0 + SLACK)
			for o in folk:
				if good:
					o.ai[LARDER_OK] = 1
				else:
					o.ai.erase(LARDER_OK)
		memo["stocked"] = good
	return memo.stocked


## The score of a pull `short` of content, for someone this `low` in spirits, in a home this `well_fed`.
static func strength(short: float, low: float, well_fed: float) -> float:
	return LOW + ((HIGH - LOW) * short + _lift(short, low)) * well_fed


## What low spirits add, all of it from LIFT_FROM short: nobody goes before the chores to an idle pastime.
static func _lift(short: float, low: float) -> float:
	return LIFT * low * minf(1.0, short / LIFT_FROM)


## 1.7 (village_idles_in_plenty): five of one village's eleven were lazy, and idling (AI.idle_pull) outbid all they wanted for themselves, so they sat about for
## want of a purpose. The lazy shirk the household's work, not their own: LIFT_FROM short of what they want
## or more, they are up just sooner than they'd idle. The chores they'd do anyway still come first, and
## nearer content they laze as before.
static func _stirs(world, defs, e, short: float) -> float:
	return Lazy.l("res://sim/systems/ai.gd").idle_pull(world, defs, e) + STIR if short >= LIFT_FROM else 0.0


# --- after what ----------------------------------------------------------------------------------

## What a `find` looks at: {home, hid, have (item -> how many, in the stores and their pack), home_has
## (in the stores alone), can (process -> whether they could) and ways (Selling._own_ways), both filled as
## they are asked for, supply (what
## the land in reach gives, empty after dark), fire (wood to spare for a forge), light; and in the
## day step `most`, the hours left, and `not_now`, what was tried today and couldn't be done}.
static func _look(world, defs, e, hid: String, light: bool, supply) -> Dictionary:
	var home: Rect2i = Places.home_area(world, e)
	var have := {}
	for st in Places.stock(world, defs, home):
		have[String(st.item)] = int(have.get(String(st.item), 0)) + int(st.qty)
	var home_has := have.duplicate()
	Lazy.l(SELLING)._leave(have, Lazy.l("res://sim/systems/smithing.gd").kept_for_plans(world, defs, home))
	Lazy.l(SELLING)._leave(have, Lazy.l("res://sim/systems/livestock.gd").herd_keep(world, defs, hid))   # (nor the grain the hens winter on)
	for st in e.inventory:
		have[String(st.item)] = int(have.get(String(st.item), 0)) + int(st.qty)
	var fuel: Dictionary = Lazy.l(PRIORITIES).of(world, defs, e).get("fuel", EMPTY)
	if supply == null:
		supply = _home_supply(world, defs, hid) if light else EMPTY
	return {"home": home, "hid": hid, "have": have, "home_has": home_has, "can": {}, "supply": supply, "light": light,
			"fire": float(fuel.get("u", 0.0)) < float(Lazy.l(HOME_CRAFTS).FUEL_PRESSED)}


static func _home_supply(world, defs, hid: String) -> Dictionary:
	var memo := _home_hour(world, hid)
	if not memo.has("supply"):
		memo["supply"] = EMPTY
		for p in world.map.places:
			if String(p.id) == hid:
				memo["supply"] = Lazy.l("res://sim/systems/chronicle.gd")._supply_for(world, defs, p)
				break
	return memo.supply


## How `e`'s own hand and leaning count for work of `skill`.
static func _hand(e, skill: String) -> float:
	return 1.0 if skill == "" else float(Lazy.l(LEANINGS).mult(e, skill)) * (1.0 + float(e.skills.get(skill, 0.0)) / HAND_FULL)


## The best way to what `e` wants most: the way (a `find`'s answer) with its `src`, `need`, and `short`;
## {} when nothing they want can be had.
static func pick(world, defs, e, c: Dictionary) -> Dictionary:
	for row in pulls(defs, e):
		var best: Dictionary = EMPTY
		var br := 0.0
		for s in SOURCES:
			if String(s.need) != String(row[1]) or s.has("by") or c.get("not_now", EMPTY).has(String(s.id)):
				continue
			var way: Dictionary = _at(s).call(String(s.find), world, defs, e, c)
			if way.is_empty():
				continue
			var r: float = float(way.gives) / maxf(0.1, float(way.hours)) * _hand(e, String(way.get("skill", "")))
			if r > br:
				br = r
				best = way
				best["src"] = String(s.id)
				best["need"] = String(row[1])
				best["short"] = float(row[0])
		if not best.is_empty():
			return best
	return EMPTY


static func _at(s: Dictionary):
	return Lazy.l("res://sim/systems/longing.gd" if String(s.get("at", "")) == "" else String(s.at))


static func source(id: String) -> Dictionary:
	for s in SOURCES:
		if String(s.id) == id:
			return s
	return EMPTY


# --- the sources ---------------------------------------------------------------------------------

## Purpose: a craft of the skill their life's goal is to master.
static func _goal_craft(world, defs, e, c: Dictionary) -> Dictionary:
	var sk := goal_skill(defs, e)
	return _craft_way(world, defs, e, c, [sk], 1.0, false, "purpose") if sk != "" else EMPTY


## Purpose: with no craft to it, the gathering that skill is practised at (what AI `pursue_aim` does).
static func _goal_gather(world, defs, e, c: Dictionary) -> Dictionary:
	if not c.light or goal_skill(defs, e) == "":
		return EMPTY
	var pid: String = Lazy.l("res://sim/systems/ai.gd").aim_process(world, defs, e)
	if pid == "" or int(c.supply.get(pid, 0)) <= 0:
		return EMPTY
	return {"goal": "pursue_aim", "process": pid, "gives": _per_hour(defs, "purpose"), "hours": 1.0, "skill": goal_skill(defs, e)}


static func _goal_gather_day(world, defs, d, way: Dictionary, hours: float) -> float:
	var C = Lazy.l("res://sim/systems/chronicle.gd")
	return C._work(world, defs, d.e, String(way.process), hours, d.store.storage, d.slots, d.supply, d.taken, d.home)


## Purpose: failing that, the trade they are best at, for half as much; when home has nothing for it, the
## next, and then one they are new to.
static func _best_trade(world, defs, e, c: Dictionary) -> Dictionary:
	for sk in _trades(defs, e):
		var way := _craft_way(world, defs, e, c, [sk], TRADE_SHARE, false, "purpose")
		if not way.is_empty():
			return way
	return EMPTY


## Esteem: of all they can make, the piece worth most to others.
static func _fine_work(world, defs, e, c: Dictionary) -> Dictionary:
	return _craft_way(world, defs, e, c, _trades(defs, e), 1.0, true, "esteem")


## A craft as a way: what making it gives of `need` by the hour, whatever it makes (of two crafts of one
## source, Selling.own_work has weighed what they are worth).
static func _craft_way(world, defs, e, c: Dictionary, skills: Array, share: float, finest: bool, need: String) -> Dictionary:
	if skills.is_empty():
		return EMPTY
	var w: Dictionary = Lazy.l(SELLING).own_work(world, defs, e, c, skills, finest)
	if w.is_empty():
		return EMPTY
	return {"p": String(w.p), "gives": _per_hour(defs, need) * float(w.h) * share, "hours": float(w.h), "skill": String(w.skill)}


## Comfort: better clothes for themselves, when they go without what home expects of them.
static func _own_clothes(world, defs, e, c: Dictionary) -> Dictionary:
	var lack := -float(_comfort(world, defs, e).get("clothes", 0.0))
	if lack <= 0.0:
		return EMPTY
	var T = Lazy.l(TAILORING)
	var j: Dictionary = T.job_for(world, defs, e, {"orders": T.orders_for(world, defs, [e], Places.stock(world, defs, c.home), false)})
	if j.is_empty() or bool(j.get("deliver", false)) or (bool(j.get("gather", false)) and int(c.supply.get(String(j.pid), 0)) <= 0):
		return EMPTY
	var Tex = Lazy.l(TEXTILES)
	var last: String = Tex.maker(defs, String(j.item))
	return {"goal": T.GOAL, "job": j, "gives": lack, "skill": String(defs.get_def("processes", String(j.pid)).get("skill", "")),
			"hours": Tex.round_hours(world, defs, e, String(j.pid)) + (Tex.round_hours(world, defs, e, last) if last != "" and last != String(j.pid) else 0.0)}


static func _own_clothes_day(world, defs, d, way: Dictionary, hours: float) -> float:
	var T = Lazy.l(TAILORING)
	var orders: Array = T.orders_for(world, defs, [d.e], Places.stock(world, defs, d.home), false)
	return T.make_day(world, defs, d.e, d.home, hours, d.supply, d.taken, {"orders": orders, "own": true})


## Comfort: a dish of what the stores hold that they haven't eaten lately and home has none of.
static func _new_dish(world, defs, e, c: Dictionary) -> Dictionary:
	var parts := _comfort(world, defs, e)
	var lack := -float(parts.get("variety", 0.0))
	if lack <= 0.0:
		return EMPTY
	var cc: Dictionary = defs.get_def("needs", "comfort").change
	var heads: int = Places.members(world, c.hid).size()
	var Tex = Lazy.l(TEXTILES)
	var best: Dictionary = EMPTY
	var br := 0.0
	for row in dishes(defs):
		var item := String(row[1])
		var ate: int = int(e.ai.get("ate", EMPTY).get(item, -1000))
		if int(c.have.get(item, 0)) >= DISH_LEFT * heads or Clock.day(world.time) - ate < int(cc.variety_days):
			continue
		var d: Dictionary = defs.get_def("processes", String(row[0]))
		if not d.inputs.all(func(i): return int(c.have.get(String(i.item), 0)) >= int(i.qty)) or not Tex.can_do(world, defs, e, String(row[0]), c.home):
			continue
		var gives: float = lack / maxf(1.0, float(parts.variety_want) - float(parts.variety_n)) * (float(cc.get("meal_counts", 2.0)) if bool(row[2]) else 1.0)
		var h: float = maxf(0.1, Tex.round_hours(world, defs, e, String(row[0])))
		if h > float(c.get("most", INF)) or c.get("not_now", EMPTY).has(String(row[0])):
			continue
		if gives / h > br:
			br = gives / h
			best = {"p": String(row[0]), "gives": minf(lack, gives), "hours": h, "skill": String(d.get("skill", ""))}
	return best


static func _comfort(world, defs, e) -> Dictionary:
	return Lazy.l(COMFORT).parts(world, defs, e, defs.get_def("needs", "comfort").change)


static var _dish_defs = null
static var _dishes := []

## The dishes cooked from other food without losing any of it, [process, item, a cooked meal], the data's order.
static func dishes(defs) -> Array:
	if is_same(_dish_defs, defs):
		return _dishes
	_dish_defs = defs
	_dishes = []
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("kind", "")) != "craft" or d.outputs.is_empty() or d.inputs.is_empty() or d.has("batch") or d.has("crop_work") or d.has("animal_work") or d.get("requires", EMPTY).has("terrain_tag"):
			continue
		var out := _food(defs, d.outputs)
		if out > 0.0 and out >= _food(defs, d.inputs):
			_dishes.append([String(pid), String(d.outputs[0].item), "meal" in defs.get_def("items", String(d.outputs[0].item)).get("tags", [])])
	return _dishes


static func _food(defs, rows: Array) -> float:
	var n := 0.0
	for r in rows:
		n += float(defs.get_def("items", String(r.item)).get("properties", EMPTY).get("nutrition", 0.0)) * float(r.qty)
	return n


## The skill their life's goal is to master ("" for any other goal).
static func goal_skill(defs, e) -> String:
	var g: Dictionary = e.ai.get("aim", EMPTY)
	if String(g.get("skill", "")) == "" or not defs.has("goals", String(g.get("id", ""))):
		return ""
	return String(g.skill)


## The skills with things to make for others: those they have a hand at, best first, then any they may
## begin at, by what they lean to.
static func _trades(defs, e) -> Array:
	var rows := []
	var least := float(Lazy.l(SELLING).SKILLS_FROM)
	for sk in _craft_skills(defs):
		if e.skills.has(sk) or not bool(defs.get_def("skills", sk).get("taught_gated", false)):
			rows.append([(1000.0 if float(e.skills.get(sk, 0.0)) >= least else 0.0) + _hand(e, sk), sk])
	rows.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	return rows.map(func(r): return r[1])


static var _skill_defs = null
static var _skills := []

static func _craft_skills(defs) -> Array:
	if not is_same(_skill_defs, defs):
		_skill_defs = defs
		_skills = []
		for pid in Lazy.l(SELLING).crafts(defs):
			var sk := String(defs.get_def("processes", pid).get("skill", ""))
			if sk != "" and not sk in _skills:
				_skills.append(sk)
	return _skills


# --- the live tiers ------------------------------------------------------------------------------

static var _jobs := {}    # "world|person" -> [hour, light, the way]
static var _homes := {}   # "world|home" -> {hour, fed, stocked, supply}


## A save lets go of the hour's workings, as of the wants (Priorities.forget).
static func forget(world) -> void:
	var me := "%d|" % world.get_instance_id()
	for memo in [_jobs, _homes]:
		for k in memo.keys():
			if String(k).begins_with(me):
				memo.erase(k)
	Lazy.l(SELLING).forget(world)
	Lazy.l("res://sim/systems/company.gd").forget(world)


static func _home_hour(world, hid: String) -> Dictionary:
	var hour: int = world.time / Clock.HOUR
	var key := "%d|%s" % [world.get_instance_id(), hid]
	var got = _homes.get(key)
	if got == null or int(got.hour) != hour:
		if _homes.size() > 256:
			_homes.clear()
		got = {"hour": hour}
		_homes[key] = got
	return got


## Whether `e` is moved by any of this: a grown villager of a place, never the player.
static func moved(world, defs, e) -> bool:
	if e.id == world.pc or e.kind != "person" or not e.alive or e.in_break or e.ai.has("undead") or e.ai.has("trader"):
		return false
	var hid := Places.home_id(world, e)
	return hid != "" and not Places.is_group_home(hid) and world.place_ids.has(hid) and Lazy.l("res://sim/systems/trouble.gd")._grown(world, defs, e)


## ...and whether home's food lets them be, now (`stocked`).
static func free_to(world, defs, e) -> bool:
	return moved(world, defs, e) and stocked(world, defs, Places.home_id(world, e))


## The think's option: what `e` would do for themself now, or {}. `beaten` (score -> bool) says whether
## something already weighed beats a score, so that nothing is looked for in vain. `asked`: home thinks
## them idle (Share), and work for the stores is as good an answer as food for it.
static func option(world, defs, e, light: bool, beaten: Callable, asked := 0.0) -> Dictionary:
	if not free_to(world, defs, e):
		return EMPTY
	var rows := pulls(defs, e)
	if rows.is_empty():
		return EMPTY
	var hid := Places.home_id(world, e)
	var low := unhappy(defs, e)
	var well_fed := fed(world, defs, hid)
	var least := maxf(asked, _stirs(world, defs, e, float(rows[0][0])) * well_fed)
	if beaten.call(maxf(least, strength(float(rows[0][0]), low, well_fed))):
		return EMPTY
	var hour: int = world.time / Clock.HOUR
	var key := "%d|%d" % [world.get_instance_id(), e.id]
	var c: Dictionary = EMPTY
	var got = _jobs.get(key)
	if got == null or int(got[0]) != hour or bool(got[1]) != light:
		if _jobs.size() > 512:
			_jobs.clear()
		c = _look(world, defs, e, hid, light, null)
		got = [hour, light, pick(world, defs, e, c), false]
		_jobs[key] = got
	var way: Dictionary = got[2]
	if c.is_empty() and not way.is_empty() and source(String(way.src)).has("again"):
		c = _look(world, defs, e, hid, light, null)
		var next: Dictionary = _at(source(String(way.src))).call(String(source(String(way.src)).find), world, defs, e, c)
		if next.is_empty():
			next = pick(world, defs, e, c)   # (that is done: what now)
		else:
			next.merge({"src": way.src, "need": way.need, "short": way.short})
		got[2] = next
		way = next
	if way.is_empty():
		return EMPTY
	var o: Dictionary = way.duplicate()
	o["score"] = maxf(asked, strength(float(way.short), low, well_fed))
	o["lift"] = roundi(100.0 * _lift(float(way.short), low) * well_fed / float(o.score)) if asked <= 0.0 else 0
	o["score"] = maxf(float(o.score), _stirs(world, defs, e, float(way.short)) * well_fed)
	if way.has("p"):
		if c.is_empty():
			c = _look(world, defs, e, hid, light, null)
		var st: Array = Lazy.l(SELLING).step_toward(world, defs, e, String(way.p), c.have, c.supply, c.home)
		if st.is_empty() or (not light and bool(st[1])):
			if bool(got[3]):
				return EMPTY
			got[2] = pick(world, defs, e, c)   # (used up, or taken: once more this hour, then something else)
			got[3] = true
			return option(world, defs, e, light, beaten, asked) if not got[2].is_empty() else EMPTY
		o["name"] = GOAL
		o["job"] = {"pid": String(st[0]), "gather": bool(st[1]), "p": String(way.p)}
	else:
		o["name"] = String(way.goal)
		o.erase("goal")
	return o


## Doing it, in the bubble: a step a think.
static func act(world, defs, e, goal: Dictionary) -> void:
	var j: Dictionary = goal.job
	_begin(e, goal)
	if bool(j.gather):
		Lazy.l("res://sim/systems/ai.gd")._gather_by(world, defs, e, String(j.pid))
	else:
		Lazy.l(HOME_CRAFTS).act(world, defs, e, {"pid": String(j.pid)}, GOAL)


## The hourly tier's, but for a gathering (Tiers does its hour as any).
static func act_away(world, defs, e, goal: Dictionary) -> void:
	var j: Dictionary = goal.job
	_begin(e, goal)
	Lazy.l(HOME_CRAFTS).act_away(world, defs, e, {"pid": String(j.pid), "item": String(defs.get_def("processes", String(j.pid)).outputs[0].item), "keep_own": true})


static func _begin(e, goal: Dictionary) -> void:
	var s := _state(e)
	s["at"] = String(goal.job.p)
	s["src"] = String(goal.get("src", ""))
	s["u"] = int(goal.get("lift", 0))


static func _state(e) -> Dictionary:
	var s = e.ai.get(KEY)
	if not s is Dictionary:
		s = {"p": 0, "e": 0}
		e.ai[KEY] = s
	return s


## The share of a round's hours that is work for the household: all of it, less what the unhappy took
## ahead of its chores.
static func counts(e) -> float:
	if String(e.ai.get("goal", "")) != GOAL:
		return 1.0
	return 1.0 - float(e.ai.get(KEY, EMPTY).get("u", 0)) / 100.0


## Things they made that belong in the stores (what they wear, wield, and work with has its own ways
## home): [[item, how many]].
static func to_shelve(e) -> Array:
	var out := []
	var s = e.ai.get(KEY)
	if s is Dictionary:
		for item in s.get("out", []):
			var n := Inventory.count(e.inventory, String(item))
			if n > 0:
				out.append([String(item), n])
	return out


# --- the day step and tier 3 ---------------------------------------------------------------------

## The share of a day the unhappy keep back for themselves before the household's wants.
static func first_share(world, defs, e) -> float:
	var rows := pulls(defs, e) if free_to(world, defs, e) else []
	if rows.is_empty():
		return 0.0
	return FIRST_MOST * unhappy(defs, e) * minf(1.0, float(rows[0][0]) / LIFT_FROM) * fed(world, defs, Places.home_id(world, e))


## Up to `hours` of `d`'s member's day (Chronicle.Day) at what they want for themselves. The hours used.
static func member_day(world, defs, d, hours: float) -> float:
	var s := day_begin(world, defs, d, hours)
	while not day_step(world, defs, d, s):
		pass
	return float(s.got)


## 1.7 (speed): `member_day` a step at a time (Chronicle's part of a far villager's day, a step a frame): a look
## at what there is, or one thing chosen and done. `s.got` is the hours used, once `day_step` says it's over.
static func day_begin(world, defs, d, hours: float) -> Dictionary:
	var e = d.e
	var s := {"at": 0, "got": 0.0, "hours": hours}
	if hours <= 0.0 or d.store == null or not free_to(world, defs, e):
		s.at = OVER
		return s
	var had: Dictionary = e.ai.get(KEY, EMPTY)
	var begun := float(had.get("b", 0)) / 100.0   # done of a round too long for the day before, or saved for it
	var src := source(String(had.get("src", "")))
	if String(had.get("at", "")) != "" and not src.is_empty() and (Clock.day(world.time) + e.id) % OWN_DAYS != 0 and begun + hours <= SAVED_MOST:
		had["b"] = roundi((begun + hours) * 100.0)   # (speed: the hours of a day between go to the same craft, and are worked together)
		_tally(world, e, {"need": src.need, "src": src.id}, hours)
		s.at = OVER
		s.got = hours
		return s
	s["begun"] = begun
	s["told"] = begun   # (hours the report has had already)
	s["all"] = hours + begun
	s["used"] = 0.0
	s["way"] = EMPTY
	return s


const OVER := 99
const TRIES := 5   # things chosen and done, or found they couldn't be, in a day

static func day_step(world, defs, d, s: Dictionary) -> bool:
	var e = d.e
	if s.at == OVER:
		return true
	if s.at == 0:   # the craft in hand
		s.at = 1
		s.way = _in_hand(world, defs, d)
		if not s.way.is_empty():
			s.used = _make_day(world, defs, d, s.way, s.all)
			_tally(world, e, s.way, s.used - s.told)
			_after(world, defs, d, s.way)
			s.told = maxf(0.0, s.told - s.used)
		if s.used > 0.0:
			s.at = OVER - 1
		return false
	if s.at == 1:   # nothing in hand, or it can't be gone on with: weighed afresh
		s.at = 2
		s.way = EMPTY
		s["tries"] = 0
		s["not_now"] = {}   # what couldn't be done after all: not weighed again today
		s["c"] = _look(world, defs, e, Places.home_id(world, e), true, _left_in_land(world, defs, d))
		s.c["not_now"] = s.not_now
		return false
	if s.at == 2:
		s.c["most"] = s.all - s.used
		s.way = pick(world, defs, e, s.c)
		s.at = 4 if s.way.is_empty() else 3
		return false
	if s.at == 3:
		s.tries += 1
		var way: Dictionary = s.way
		var left: float = s.all - s.used
		var u := 0.0
		if way.has("p"):
			u = _make_day(world, defs, d, way, minf(left, float(way.hours) + 0.01) if source(String(way.src)).has("still") else left)   # (one of a thing some homes have enough of)
		else:
			var at := source(String(way.src))
			u = _at(at).call(String(at.day), world, defs, d, way, left)
		if u <= 0.0:
			s.not_now[String(way.get("p", way.src))] = true
		else:
			s.used += u
			_tally(world, e, way, u - s.told)
			_after(world, defs, d, way)
			s.told = maxf(0.0, s.told - u)
			if s.all - s.used < 1.0:   # (the last of the day begins what it can of what was seen before)
				s.at = 4
				return false
			var can: Dictionary = s.c.can
			s["c"] = _look(world, defs, e, s.c.hid, true, _left_in_land(world, defs, d))
			s.c["not_now"] = s.not_now
			s.c["can"] = can
		s.at = 4 if s.tries >= TRIES else 2
		return false
	if s.at == 4:
		s.at = OVER - 1
		if s.way.is_empty() or not s.way.has("p"):   # (too long for what is left of the day, or for a whole one)
			s.c.erase("not_now")
			s.c.erase("most")
			s.c["folk"] = []   # (a craft can be begun in what is left; a call on somebody can't: systems/company.gd)
			s.way = pick(world, defs, e, s.c)
		return false
	s.at = OVER   # what is left goes into beginning a round, to be finished another day
	var kept := 0.0
	if s.all - s.used > 0.05 and s.way.has("p"):
		kept = minf(s.all - s.used, BEGUN_MOST)
		_tally(world, e, s.way, kept - s.told)
	if s.begun > 0.0 or kept > 0.0 or s.way.has("p"):
		var st := _state(e)
		st["b"] = roundi(kept * 100.0)
		st["at"] = String(s.way.get("p", ""))
		st["src"] = String(s.way.get("src", ""))
	s.got = clampf(s.used + kept - s.begun, 0.0, s.hours)
	return true


## The craft they had in hand the day before, gone on with while it still answers a want and more of it is
## wanted; weighed against the others again every WEIGH_DAYS (a multiple of OWN_DAYS).
static func _in_hand(world, defs, d) -> Dictionary:
	var e = d.e
	var s: Dictionary = e.ai.get(KEY, EMPTY)
	var at := String(s.get("at", ""))
	var src := source(String(s.get("src", "")))
	if at == "" or src.is_empty() or (Clock.day(world.time) + e.id) % WEIGH_DAYS == 0 or not at in Lazy.l(SELLING).crafts(defs):
		return EMPTY
	if not pulls(defs, e).any(func(r): return r[1] == src.need) or (src.has("still") and not _at(src).call(String(src.still), world, defs, e, d.home)):
		return EMPTY
	var S = Lazy.l(SELLING)
	if S.waiting(world, defs, d.home, String(defs.get_def("processes", at).outputs[0].item), Places.members(world, Places.home_id(world, e)).size()) >= S.STOCK_MOST or not Lazy.l(TEXTILES).can_do(world, defs, e, at, d.home):
		return EMPTY
	if S.shelf(world, defs, d.home, Places.home_id(world, e), String(defs.get_def("processes", at).outputs[0].item)) <= 0.0:
		return EMPTY   # (the shelves are for food first)
	return {"p": at, "src": String(src.id), "need": String(src.need)}


## Up to `hours` at the craft of `way`; a source that asks to be told (`made`) hears how many came of it.
static func _make_day(world, defs, d, way: Dictionary, hours: float) -> float:
	var s := source(String(way.src))
	if not s.has("made"):
		return Lazy.l(SELLING).make(world, defs, d, String(way.p), hours)
	var item := String(defs.get_def("processes", String(way.p)).outputs[0].item)
	var had: int = Places.count_at(world, defs, d.home, item)
	var used: float = Lazy.l(SELLING).make(world, defs, d, String(way.p), hours)
	_at(s).call(String(s.made), world, defs, d, item, Places.count_at(world, defs, d.home, item) - had)
	return used


static func _after(world, defs, d, way: Dictionary) -> void:
	var s := source(String(way.src))
	if s.has("after"):
		_at(s).call(String(s.after), world, defs, d)


static func _tally(world, e, way: Dictionary, hours: float) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if AI.why_on and hours > 0.0:
		AI.far_served(world, e, "own:%s:%s" % [way.need, way.src], hours)


## What the land about home still gives today: the day's supply less what has been worked out of it.
static func _left_in_land(world, defs, d) -> Dictionary:
	if d.taken.is_empty():
		return d.supply
	var land: Dictionary = Lazy.l("res://sim/systems/chronicle.gd").land_today(world, defs, Places.home_id(world, d.e))
	var out: Dictionary = d.supply.duplicate()
	for pid in d.supply:   # (Chronicle.rounds_allowed's two limits, for one round: the land's own, and the day's)
		if not d.taken.has(pid) and not d.taken.has("#" + String(pid)):
			continue
		var full := int(land.get(pid, 1 << 30))
		if int(d.taken.get("#" + String(pid), 0)) >= full or (int(d.supply[pid]) < full and int(d.taken.get(pid, 0)) >= int(d.supply[pid])):
			out.erase(pid)
	return out


# --- easing --------------------------------------------------------------------------------------

## Points an hour's work gives of `need`, as the data has it (`per_work` over `work_full` hours).
static func _per_hour(defs, need: String) -> float:
	var c: Dictionary = defs.get_def("needs", need).change
	return float(c.get("per_work", 0.0)) / maxf(1.0, float(c.get("work_full", 1.0)))


## `hours` of work at `skill`, by anyone (Work.grow_skill, which every tier's work goes through).
static func gave(defs, e, skill: String, hours: float) -> void:
	if hours <= 0.0 or e == null or e.kind != "person":
		return
	var share := 0.0
	if skill == goal_skill(defs, e) or Lazy.l(WISHES).lives_for(defs, e, skill) or Lazy.l(RICHES).lives_for(defs, e, skill):
		share = 1.0
	elif skill in _craft_skills(defs) or skill == Lazy.l(PURPOSE).best_skill(e):
		share = TRADE_SHARE
	if e.ai.has("for_all") and not skill in _craft_skills(defs):   # (trade_projects: what the village asked for is work others value; a craft's counts already, `made`)
		var v := _state(e)
		v["e"] = int(v.get("e", 0)) + roundi(hours * 100.0)
	if share > 0.0:
		var s := _state(e)
		s["p"] = int(s.get("p", 0)) + roundi(hours * share * 100.0)


## A round of `pid` made by `e`, `hours` of it: what makes things others value is good for Esteem, and what
## was made for its own sake waits to be put on the shelf.
static func made(world, defs, e, pid: String, hours: float) -> void:
	if e == null or e.kind != "person" or not pid in Lazy.l(SELLING).crafts(defs):
		return
	var s := _state(e)
	s["e"] = int(s.get("e", 0)) + roundi(hours * 100.0)
	if e.id != world.pc and String(e.ai.get("goal", "")) == GOAL and String(s.get("at", "")) == pid:
		var Trade = Lazy.l("res://sim/systems/trade.gd")
		var out: Array = s.get("out", [])
		for o in defs.get_def("processes", pid).outputs:
			if not String(o.item) in out and not Trade.is_kept_thing(defs, String(o.item)):
				out.append(String(o.item))
		s["out"] = out
		if source(String(s.get("src", ""))).has("made"):   # (to sell, for themselves)
			for o in defs.get_def("processes", pid).outputs.slice(0, 1):
				Lazy.l(RICHES).made(e, String(o.item), int(o.qty))


## What lately's work is good for of `need` (`which`: "p" or "e"), in points, by the need's data `c`.
static func eased(e, c: Dictionary, which: String) -> float:
	var s = e.ai.get(KEY)
	if not s is Dictionary or float(c.get("per_work", 0.0)) <= 0.0:
		return 0.0
	return float(c.per_work) * minf(1.0, float(s.get(which, 0)) / (100.0 * maxf(1.0, float(c.work_full))))


## The day's turn (Purpose.day, live and in the day step): the hours lately fade, and what is no longer
## carried is forgotten.
static func fade(e) -> void:
	var s = e.ai.get(KEY)
	if not s is Dictionary:
		return
	for k in ["p", "e"]:
		s[k] = int(float(int(s.get(k, 0))) * FADE)
	if s.has("out"):
		s["out"] = s.out.filter(func(item): return Inventory.count(e.inventory, String(item)) > 0)
		if s.out.is_empty():
			s.erase("out")
	if int(s.get("b", 0)) == 0:
		s.erase("b")
	if int(s.get("p", 0)) == 0 and int(s.get("e", 0)) == 0 and not s.has("out") and not s.has("b"):
		e.ai.erase(KEY)
