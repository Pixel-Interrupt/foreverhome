extends RefCounted
## 1.6 (walls_when_unsafe; docs/WANTS_160_PLAN.md): people who don't feel safe at home see to it, without waiting for word of
## a band at the gates. Until now walls and a watchtower went up only in the four days after such word (Buildings.want).
##
## **What troubles them** (`fear`). Trouble that came to their own lasts longer than the word of it: somebody of home robbed
## on the road, home raided, or wolves or a band close by, for as long as home still tells of it (the newest such news anyone
## there carries). It lowers Safety by the data's `fear`, less each day, and nothing after `fear_days`.
##
## **What they do about it**: three sources of Safety (Longing.SOURCES), each for the points it would add, by the hours it
## takes, by those well short of content (UNEASY: a village with a roof, a fire, and no trouble doesn't wall itself in):
##  - **walls**: the next stretch across a road out of home (Layout.wall_site), as many as Layout.walls_wanted. Walls standing count
##    for Safety by how much of that is up (`ring`); one stretch and a whole ring were alike before, and both less than a hut.
##  - **a tower**, for somebody who knows how to raise one.
##  - **lights**, as many as VillageLights.wanted, of the best kind home can make and keep; half counted, as they serve only at night.
## A plan is laid only when all it needs can be had (`_can_raise`), and home's hands raise it as they do any plan. Once word of a
## band does come, the household's own want takes over, sooner (Buildings.want).
##
## The player's character feels the same trouble and the same walls, and builds or not as the player likes.
##
## Driven by: Safety (in a fed home: Longing.stocked).
## Over-optimised: poles, stone, and days of work in walls are none of them food, or beds; and every light eats fuel each night.
## Ties and cost: News, Standing, Longing, Buildings, Layout, VillageLights, Wishes (raising a plan). `fear` is a look through home's
## news, once a home an hour. No state.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")

const LONGING := "res://sim/systems/longing.gd"
const STANDING := "res://sim/systems/standing.gd"
const BUILDINGS := "res://sim/systems/buildings.gd"
const BUILDING := "res://sim/systems/building.gd"
const LAYOUT := "res://sim/systems/layout.gd"
const LIGHTS := "res://sim/systems/village_lights.gd"
const PLANS := "res://sim/systems/plans.gd"
const PRIORITIES := "res://sim/systems/priorities.gd"
const WISHES := "res://sim/systems/wishes.gd"
const NEWS := "res://sim/systems/news.gd"
const BENT := "res://sim/systems/bent.gd"
const AI := "res://sim/systems/ai.gd"

const UNEASY := 8.0       # short of content by this much, and they see to it
const NIGHT := 0.5        # the share of the day a light is any use
const SKILL := "construction"
const EMPTY := {}

static var off := false   # tools: a world without any of this (tools/census_trade160.gd)
static var laid := {}     # tools: type -> how many were begun by any of this in skipped days, while AI.why_on


# --- what troubles them --------------------------------------------------------------------------

static var _troubles := {}    # "world|home" -> [hour, the time of the newest trouble]

## When trouble last came to `hid` or its own, as far as anyone there still tells of it; -1 for none.
static func trouble(world, hid: String) -> int:
	var key := "%d|%s" % [world.get_instance_id(), hid]
	var hour: int = world.time / Clock.HOUR
	var got = _troubles.get(key)
	if got != null and int(got[0]) == hour:
		return int(got[1])
	if _troubles.size() > 256:
		_troubles.clear()
	var News = Lazy.l(NEWS)
	var r: Rect2i = Places.area(world, hid)
	var mid := r.position + r.size / 2
	var last := -1
	for e in Places.members(world, hid):
		for it in e.ai.get("news", []):
			if int(it.get("t", -1)) <= last or not String(it.k) in News.THREAT_SAFETY_KINDS:
				continue
			var them = world.entities.get(int(it.get("a", -1)))
			var at: Vector2i = News.where(world, it)
			if (them != null and Places.home_id(world, them) == hid) \
					or (at.x >= 0 and absi(at.x - mid.x) <= News.NEAR_HOME and absi(at.y - mid.y) <= News.NEAR_HOME):
				last = int(it.t)
	_troubles[key] = [hour, last]
	return last


## What it takes from the Safety of the people of `hid` now, by the need's data `c`.
static func fear(world, hid: String, c: Dictionary) -> float:
	if off or float(c.get("fear", 0.0)) <= 0.0:
		return 0.0
	var t := trouble(world, hid)
	return 0.0 if t < 0 else float(c.fear) * clampf(1.0 - float(world.time - t) / (float(c.get("fear_days", 1.0)) * Clock.DAY), 0.0, 1.0)


## How much of the walls home wants stand, 0 to 1.
static func ring(world, defs, hid: String) -> float:
	if off:
		return 0.0
	var home: Rect2i = Places.area(world, hid)
	var n: int = Lazy.l(BUILDINGS).at_home(world, defs, home, "defence").size()
	return minf(1.0, float(n) / float(Lazy.l(LAYOUT).walls_wanted(world, home))) if n > 0 else 0.0


# --- what they do about it -----------------------------------------------------------------------

static func _data(defs) -> Dictionary:
	return defs.get_def("needs", "safety").get("change", EMPTY)


## The points of Safety `e` is short of content by, were they to rest at what they have; 0 when that is little (UNEASY), or this
## isn't for them now.
static func _short(world, defs, e, c: Dictionary) -> float:
	if off or not c.light or Lazy.l(NEWS).threat_near(world, e):
		return 0.0
	var short: float = float(defs.get_def("needs", "safety").well.at_or_above) - float(Lazy.l(STANDING).safety(world, defs, e, _data(defs)).target)
	return short if short >= UNEASY else 0.0


static func _walls(world, defs, e, c: Dictionary) -> Dictionary:
	var short := _short(world, defs, e, c)
	if short <= 0.0:
		return EMPTY
	var B = Lazy.l(BUILDINGS)
	var L = Lazy.l(LAYOUT)
	var wanted: int = L.walls_wanted(world, c.home)
	var adds: float = minf(short, float(_data(defs).get("ring", 0.0)) / wanted)
	var pl = _planned(world, defs, c.home, "defence")
	if pl != null:
		return _raise(world, defs, e, c, pl, adds)
	if B.at_home(world, defs, c.home, "defence").size() >= wanted:
		return EMPTY
	var kinds: Array = B.types_with(defs, "defence").filter(func(t): return defs.get_def("structures", t).has("build"))
	for t in kinds:
		if not Lazy.l(PLANS).needs_plan(defs, t) and L.wall_site(world, defs, c.home, t, Places.members(world, c.hid)).has("type"):
			return _lay(world, defs, e, c, B._wall_of(world, defs, c.hid, c.home, t, kinds), adds)
	return EMPTY


static func _tower(world, defs, e, c: Dictionary) -> Dictionary:
	var short := _short(world, defs, e, c)
	if short <= 0.0:
		return EMPTY
	var B = Lazy.l(BUILDINGS)
	var pl = _planned(world, defs, c.home, "watch")
	if pl != null:
		return _raise(world, defs, e, c, pl, minf(short, B.effect(defs, String(pl.type), "watch")))
	if not B.at_home(world, defs, c.home, "watch").is_empty():
		return EMPTY
	for t in B._best_first(defs, B.types_with(defs, "watch"), "watch"):
		var way := _lay(world, defs, e, c, t, minf(short, B.effect(defs, t, "watch")))
		if not way.is_empty():
			return way
	return EMPTY


static func _lights(world, defs, e, c: Dictionary) -> Dictionary:
	var short := _short(world, defs, e, c)
	if short <= 0.0:
		return EMPTY
	var d := _data(defs)
	var adds: float = minf(short, NIGHT * float(d.get("light", 0.0)) / maxf(1.0, float(d.get("light_full", 1))))
	for pl in world.plans:
		if bool(defs.get_def("structures", String(pl.type)).get("lamp", false)) and Lazy.l(BUILDING).of_home(world, pl, c.home):
			return _raise(world, defs, e, c, pl, adds)
	var w: Dictionary = Lazy.l(LIGHTS).want(world, defs, c.hid, c.home, Places.members(world, c.hid), Places.stock(world, defs, c.home), EMPTY)
	return _lay(world, defs, e, c, String(w.type), adds, true) if w.has("type") else EMPTY


static func _day(world, defs, d, way: Dictionary, hours: float) -> float:
	var used: float = Lazy.l(WISHES)._build_day(world, defs, d, way, hours)
	if used > 0.0 and String(way.goal) == "plan_build" and Lazy.l(AI).why_on:
		laid[String(way.type)] = int(laid.get(String(way.type), 0)) + 1
	return used


## Home's plan of a building with `effect`, or null.
static func _planned(world, defs, home: Rect2i, effect: String):
	for pl in world.plans:
		if Lazy.l(BUILDINGS).effect(defs, String(pl.type), effect) > 0.0 and Lazy.l(BUILDING).of_home(world, pl, home):
			return pl
	return null


static func _way(defs, type: String, adds: float) -> Dictionary:
	return {"gives": adds, "hours": maxf(1.0, float(defs.get_def("structures", type).get("build", EMPTY).get("labour_hours", 1.0))), "skill": SKILL}


static func _raise(world, defs, e, c: Dictionary, pl: Dictionary, adds: float) -> Dictionary:
	return Lazy.l(WISHES).toward(world, defs, e, c.home, pl, _way(defs, String(pl.type), adds))


## A plan for a `type` at home, when `e` may lay one there and all it needs can be had. `beside`: whatever else is planned.
static func _lay(world, defs, e, c: Dictionary, type: String, adds: float, beside := false) -> Dictionary:
	if (not beside and Lazy.l(PRIORITIES).home_plan(world, defs, c.home) != null) or Lazy.l(PLANS).place_refusal(defs, e, type) != "" or Lazy.l(BENT).against(world, defs, c.hid, type) \
			or Lazy.l(AI).benched(world, e, "plan_build:" + type) or not _can_raise(world, defs, e, c.home, type):
		return EMPTY
	return _way(defs, type, adds).merged({"goal": "plan_build", "type": type, "on": -1})


static func _can_raise(world, defs, e, home: Rect2i, type: String) -> bool:
	return defs.get_def("structures", type).get("build", EMPTY).get("inputs", []).all(func(i): return Lazy.l(AI).can_supply(world, defs, e, String(i.item), home))
