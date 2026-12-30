extends RefCounted
## 1.5 (market_notice; the designer: "in game, how do I know when the market days are?"): what the player is
## told of a market in time to go: on the morning of their own village's, and the day before one they
## have heard of within a day's walk of where they are. Once each, never asleep (on waking instead).
##
## A market is heard of when the player carries word of it (News' `market` piece, a village's next market
## day), and a village once heard to hold one is remembered: they come round every fifth day. So nobody
## the player hasn't asked, or who hasn't told them, is given away here; asking what's new still matters.
##
## State: the player's `ai.markets` {place: the market day last told of, -1 when only heard of}: whole
## numbers, and an old save has none (every market it carries word of is told in its turn). Ties and
## cost: News' pieces and Mercantile's every-fifth-day rule; the few villages known of, looked at once a
## game hour by the screen (main's `_market_watch`). No draw on the rng; nobody's behaviour changes.
## Driven by: nobody's want: it tells the player what villagers going to market (Mercantile) already act on.
## Over-optimised: nothing to overdo: each market is told of once, and the walk there still costs the day.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Mercantile := preload("res://sim/systems/mercantile.gd")

const KEY := "markets"
const MORNING := 5          # told from this hour...
const TOO_LATE := 17        # ...and of today's at home, not when it is all but over
const WALK_HOURS := 8.0     # a day's walk
const ROADS_WIND := 1.3     # (as NewsText.walk)
const NONE := {}


## The villages the player has heard hold a market: {place: the market day last told of, or -1}.
static func heard(world, pc) -> Dictionary:
	var out: Dictionary = pc.ai.get(KEY, NONE).duplicate()
	for it in Lazy.l("res://sim/systems/news.gd").carried(world, pc):
		if String(it.get("k", "")) == "market" and not out.has(String(it.get("p", ""))):
			out[String(it.p)] = -1
	return out


## What to tell the player now: [{p: the place, d: its market day, own}], their own first, then in the
## map's order. Heard villages are kept (`ai.markets`); `mark` says which were told.
static func due(world, defs) -> Array:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null or world.skipping or not world.dreaming.is_empty() or not world.arena.is_empty():
		return []
	if pc.action != null and String(pc.action.get("type", "")) == "sleep":
		return []
	var h: int = Clock.hour(world.time)
	if h < MORNING:
		return []
	var known := heard(world, pc)
	if not known.is_empty() and known.size() != pc.ai.get(KEY, NONE).size():
		pc.ai[KEY] = known
	var today: int = Clock.day(world.time)
	var home: String = Places.home_id(world, pc)
	var out := []
	if home != "" and h < TOO_LATE and int(known.get(home, -1)) != today and Mercantile.is_market_day(world, defs, home):
		out.append({"p": home, "d": today, "own": true})
	for pl in world.map.places:
		var id := String(pl.id)
		if id == home or not known.has(id) or int(known[id]) == today + 1 or not Mercantile.is_market_day(world, defs, id, today + 1):
			continue
		if hours_to(world, defs, pc, id) <= WALK_HOURS:
			out.append({"p": id, "d": today + 1, "own": false})
	return out


static func mark(world, rows: Array) -> void:
	var pc = world.pc_entity()
	var known: Dictionary = pc.ai.get(KEY, NONE).duplicate()
	for r in rows:
		known[String(r.p)] = int(r.d)
	pc.ai[KEY] = known


## How long the walk to a village is from where the player stands, game hours.
static func hours_to(world, defs, pc, id: String) -> float:
	var r: Rect2i = Places.area(world, id)
	var c := r.position + r.size / 2
	return Vector2(c - pc.pos).length() * ROADS_WIND * float(defs.config.clock.get("tile_walk_seconds", 60)) / 3600.0
