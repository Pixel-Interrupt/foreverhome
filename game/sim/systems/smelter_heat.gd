extends RefCounted
## 1.5 (smelter_heat): a smelter kept fed grows hot, and hot it makes more. The designer (2026-12-27): "The
## smelter warms up and produces more when it's hot, so one chore becomes 'feed the smelter' With firewood to
## keep it going and at max productivity. Gives things more of an industrial feel."
##
## A building whose `burns` has `heat` {hours, cool_hours, hot_per_hour, yield} (the smelter) warms while its
## fire is lit, cold to hot in `hours`, and cools while it is out, hot to cold in `cool_hours`. A round
## worked at it gives up to x `yield`, by how hot it is; and the hotter it is, the more wood it takes to stay
## lit with nobody at it (`banked_per_hour` cold, `hot_per_hour` hot: Fire.rate). `heat` on the structure is
## the seconds it has warmed, a whole number (codec: `heat`), gone when it is cold.
##
## Driven by: the household's want for iron (Priorities' home_craft: a smelt at the
## smelter, its ore and charcoal to hand). While that stands, someone of the household feeds the smelter before it runs low
## (AI's `feed_smelter`, every tier: `to_feed`), with wood past what the hearths want (Charring.spare). No
## iron wanted, no ore, or no wood to spare: nobody feeds it, and it goes cold. The player's household has no
## such want: the player feeds it, or asks a housemate (ChoreList's `smelter`).
## Over-optimised: a smelter kept hot day and night eats five logs a day whether anyone smelts or not, and
## that wood is chopped: the woods about a smelting village go first, then its hearths' own wood is far off.
## Ties and cost: Fire's tick (two sums a minute for a smelter), Work's yield, HomeCrafts' want, and Charring's
## spare wood; the day step warms it a day at a time.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const KEY := "heat"
const GOAL := "feed_smelter"
const NONE := {}
const WOOD := "firewood"
const LOW_HOURS := 12.0    # fed when it would be out in less than this
const FEED := 6            # firewood a feeding: better than a day of staying hot
const FEED_MINUTES := 15   # the day step's time for it
const SCORE_OVER := 0.02   # over the smelting itself: fed first, then worked

static var _defs_seen = null
static var _types := {}      # structure type -> its `heat`, fixed by the data
static var _stations := {}   # station tag -> true, of those types


static func _read(defs) -> void:
	if is_same(_defs_seen, defs):
		return
	_defs_seen = defs
	_types = {}
	_stations = {}
	for id in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		var h: Dictionary = d.get("burns", NONE).get("heat", NONE)
		if not h.is_empty():
			_types[String(id)] = h
			for t in d.get("station_tags", []):
				_stations[String(t)] = true


## How a kind of building heats ({} for one that doesn't).
static func spec(defs, type: String) -> Dictionary:
	_read(defs)
	return _types.get(type, NONE)


static func _whole(h: Dictionary) -> int:
	return maxi(1, roundi(float(h.hours) * Clock.HOUR))


## How hot `s` is, 0 (cold) to 1 (hot).
static func share(defs, s: Dictionary) -> float:
	var h := spec(defs, String(s.type))
	return clampf(float(int(s.get(KEY, 0))) / float(_whole(h)), 0.0, 1.0) if not h.is_empty() else 0.0


## `seconds` pass at `s`, its fire lit for the first `lit` of them.
static func step(defs, s: Dictionary, seconds: int, lit: int) -> void:
	var h := spec(defs, String(s.type))
	if h.is_empty() or (lit <= 0 and not s.has(KEY)):
		return
	Lazy.l("res://sim/systems/imprint.gd").burn(s, mini(lit, seconds))   # 1.6 (soot_and_noise)
	var whole := _whole(h)
	var at := mini(whole, int(s.get(KEY, 0)) + mini(lit, seconds))
	if seconds > lit:
		at -= roundi(float(seconds - lit) * float(h.hours) / float(h.cool_hours))
	if at > 0:
		s[KEY] = at
	else:
		s.erase(KEY)


## What a fire kept in with nobody at it takes an hour, from its cold `banked` to its hot rate.
static func banked(defs, s: Dictionary, cold: float) -> float:
	var h := spec(defs, String(s.type))
	return lerpf(cold, float(h.hot_per_hour), share(defs, s)) if not h.is_empty() else cold


## What a round of `d` by `e` gives more by the heat of the smelter it is worked at (x).
static func yield_mult(world, defs, e, d: Dictionary) -> float:
	_read(defs)
	var station := String(d.get("requires", NONE).get("station", ""))
	if not _stations.has(station) or e == null:
		return 1.0
	var at = null
	if e.pos != null and e.tier == 1:
		for s in world.structures:
			if station in defs.get_def("structures", s.type).get("station_tags", []) and Places.touches(defs, s, e.pos) \
					and (at == null or share(defs, s) > share(defs, at)):
				at = s
	if at == null:
		at = Places.station_in(world, defs, Places.home_area(world, e), station)
	return mult(defs, at) if at != null else 1.0


static func mult(defs, s: Dictionary) -> float:
	var h := spec(defs, String(s.type))
	return 1.0 + (float(h["yield"]) - 1.0) * share(defs, s) if not h.is_empty() else 1.0


# --- feeding it ------------------------------------------------------------------------------------

## The smelter of `home` that is getting low, or null: not one set to char (its wood is for that).
static func low(world, defs, home: Rect2i):
	_read(defs)
	if home.size == Vector2i.ZERO:
		return null
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var Ch = Lazy.l("res://sim/systems/charring.gd")
	for s in Places.in_area(world, home):
		if _types.has(String(s.type)) and not Ch.switched(s) and Fire.hours_left(defs, s, world) < LOW_HOURS:
			return s
	return null


## Whether home holds what a round at a smelter takes of ore.
static func ore_at(world, defs, home: Rect2i) -> bool:
	_read(defs)
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if _stations.has(String(d.get("requires", NONE).get("station", ""))):
			if Places.count_at(world, defs, home, String(d.inputs[0].item)) >= int(d.inputs[0].qty):
				return true
	return false


## The smelter `e` should feed now for the household's iron (`pri`, its wants), or null.
static func to_feed(world, defs, e, home: Rect2i, pri: Dictionary):
	_read(defs)
	var pid := String(pri.get("home_craft", NONE).get("pid", ""))
	if e.id == world.pc or pid == "" or not _stations.has(String(defs.get_def("processes", pid).get("requires", NONE).get("station", ""))):
		return null
	var s = low(world, defs, home)
	return s if s != null and wood_for(world, defs, e, home) else null


## Whether the household has a feeding's wood past what its hearths want.
static func wood_for(world, defs, e, home: Rect2i) -> bool:
	return Lazy.l("res://sim/systems/charring.gd").spare(world, defs, e, home, WOOD) >= FEED


## The bubble, a step a think: the wood fetched from the stores, then onto the smelter's fire.
static func act(world, defs, e, home: Rect2i) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var s = low(world, defs, home)
	if s == null:
		return
	var have := Inventory.count(e.inventory, WOOD)
	if have < FEED and AI._fetch_home(world, defs, e, home, null, WOOD, FEED - have):
		return
	if have <= 0:
		AI._bench(world, e, GOAL)
	elif Places.touches(defs, s, e.pos):
		AI._do(world, defs, e, {"type": "feed_fire", "qty": mini(have, FEED), "fire": int(s.id), "item": WOOD})
	else:
		AI._walk(world, defs, e, AI._beside(world, defs, s, e.pos))


## The hourly tier and the day step: fed at once from the stores. True when it was.
static func feed_now(world, defs, e, home: Rect2i) -> bool:
	var s = low(world, defs, home)
	if s == null:
		return false
	var n := int(Places.take_at(world, defs, home, WOOD, FEED).qty)
	if n <= 0:
		return false
	var was_out: bool = float(s.get("fuel", 0.0)) <= 0.0
	s.fuel = float(s.get("fuel", 0.0)) + n * float(Places.fuel_per(defs, WOOD, ""))
	world.ledger_change(WOOD, -n)
	Lazy.l("res://sim/systems/share.gd").fed_fire(world, defs, e, n)
	if was_out:
		world.rewarm(defs, [s])
	return true
