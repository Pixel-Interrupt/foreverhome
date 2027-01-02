extends RefCounted
## Pulling your weight (0.50, the margin; bonds pillar. The player, playing Garrick in a household
## of 17: "Garrick is still going to wake up in the morning and not need to do anything to
## survive"). A household's stores are the household's: housemates notice who carries the house
## and who coasts on it.
##
## Each person keeps a rolling figure of their work for the household (`ai.share` {"w": hours a
## day, the memory's mean, in hundredths; "t": today's so far}: whole numbers): the labour of
## every work round (gathering, crafting, the fields, the animals), building, feeding a fire at
## home; in the day step and tier 3, the working day they give (Chronicle._member_day). A day's
## figure is folded in at the day's turn over `margin.share.days` (and a figure only begun, a
## newcomer's or an older world's, has that many days' grace before it is judged).
##
## What can be expected of someone (`expect`, 0..1) is one rule for everyone: by age (none
## below `age_from`, in full from `age_full`, less from `old_from` to none at `old_to`, by their
## people's lifespan), by how able they are (Needs.capacity: the sick, the hurt and the
## starving less), none in a bad spell. Away on the household's business (a call, a
## raid, a trade) a day doesn't count against them, nor out with a band, nor on the walk home once it is
## over (1.7, band_way_home: `way_home`, below). Their fair share is the household's work
## shared by what can be expected of each; with `n` who can be expected to work, someone doing
## less than `idle_share` x (n - 1) / n of theirs is idle (in a household of two, doing
## anything at all is enough; in one of seventeen, a fair part of a day's work is wanted), more
## than `carry_share` x it carries the house.
##
## What follows (daily, `day`, live and in the day step alike; the player as anyone):
##  - carrying the house: each housemate thinks `praise` a day better of them;
##  - idle: each thinks up to `grumble` a day less of them (the idler the worse), the idle days
##    count up (and back down twice as fast once they work); after `ask_after` one of them asks
##    them to do their share (`asked_share`); after `turn_out_after`, if the household thinks
##    less than `turn_out_regard` of them on the whole, they lose their place at the table and
##    their bed (`turned_out`): a villager moves to where there is a bed (Moving.move) or goes
##    off as a wanderer (Groups.leave); the player is left without a home (ask to move in
##    somewhere, or settle an empty place, as anyone).
## The lazy trait (`work` in config `traits`) offers less of a day; being asked makes them try
## for `asked_days` (AI: idling scores higher in the lazy; Chronicle: their working day).
##
## 1.7 (band_way_home; the designer: "Once my explorer band is over and I'm a million miles from home...
## Might need a grace period equal to the travel time of the band"): as a band that has set out ends, or
## someone leaves it on the road, each of them, villager or player, is given as long as the way home from
## there takes them at their own pace, with the nights it takes (`WAY`, a stamp worked out once, never
## moved on). Home sooner, it is over; dawdle past it, and the days count again.
##   Driven by: the household's regard (bonds): who is thought idle follows from who could have been at work.
##   Over-optimised: always out with a band, nobody grumbles, but nobody thanks you either (a day away is
##     never `carry`), your own stores are kept by others, and belonging falls with no housemates by.
##   Ties and cost: Trip (`out_with_band`, its end), Movement's pace, Atlas for a home on another map. One
##     stamp a person; read once a day a head and by the screen.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")

const NONE := {}
const KEY := "share"
const AWAY_ON := ["calling", "visit", "raid", "commit", "trader", "round", "escort", "cure"]   # the household's business, or someone else's errand
const TRIP := "res://sim/systems/trip.gd"
const WAY := "way_home"        # 1.7: the walk home from a band is over by then (a game second)
const ROADS_WIND := 1.3        # tiles walked for a tile as the crow flies (Traits, NewsText)
const WALK_DAY := 10           # hours walked in a day's going; the rest of it is camp and sleep

## The abstract tiers count their working day themselves (Chronicle._member_day): while set,
## the rounds and building inside it don't count again.
static var muted := false


static func cfg(defs) -> Dictionary:
	return defs.config.get("margin", NONE).get("share", NONE)


## `hours` of work for the household by `e`.
static func credit(world, defs, e, hours: float) -> void:
	if muted or hours <= 0.0 or e == null or e.kind != "person" or cfg(defs).is_empty():
		return
	var s: Dictionary = e.ai.get(KEY, NONE)
	if s.is_empty():
		s = {"w": -1, "t": 0}
		e.ai[KEY] = s
	s["t"] = int(s.get("t", 0)) + roundi(hours * 100.0)
	if e.id == world.pc:
		Lazy.l("res://sim/systems/nature.gd").worked(world, e, hours)   # 0.54.2: a steady day, or not an idle hour


## 1.6 (systems/longing.gd): `hours` of a day already credited that went to themselves instead.
static func uncredit(e, hours: float) -> void:
	var s: Dictionary = e.ai.get(KEY, NONE)
	if hours > 0.0 and not s.is_empty():
		s["t"] = maxi(0, int(s.get("t", 0)) - roundi(hours * 100.0))


## Fuel fed to a fire at home counts a little (`fire_feed_hours` a unit).
static func fed_fire(world, defs, e, qty: int) -> void:
	credit(world, defs, e, float(cfg(defs).get("fire_feed_hours", 0.0)) * qty)


## The share of a day's work `e` offers: their traits' `work` (the lazy), unless asked lately.
static func work_mult(world, defs, e) -> float:
	if int(e.ai.get(KEY, NONE).get("asked_until", 0)) > world.time:
		return 1.0
	var m := 1.0
	var T = Lazy.l("res://sim/systems/traits.gd")
	for t in T.of(defs, e):
		m *= float(T.def_of(defs, t).get("work", 1.0))
	return m


## How much work can be expected of `e`, 0..1.
static func expect(world, defs, e) -> float:
	var c := cfg(defs)
	if c.is_empty() or e.kind != "person" or not e.alive or e.ai.has("undead") or e.in_break:
		return 0.0
	var years := float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))
	years /= maxf(0.1, float(Lazy.l("res://sim/systems/peoples.gd").lifespan(defs, e)))
	var age := 1.0
	if years < float(c.age_full):
		age = clampf((years - float(c.age_from)) / maxf(0.5, float(c.age_full) - float(c.age_from)), 0.0, 1.0)
	elif years > float(c.old_from):
		age = clampf(1.0 - (years - float(c.old_from)) / maxf(0.5, float(c.old_to) - float(c.old_from)), 0.0, 1.0)
	return age * clampf(Needs.capacity(defs, e), 0.0, 1.0)


## Whether `e`'s household thinks them idle lately, or has asked them to do their share: the
## AI then looks for work for the household (needs and intents answering the bond).
static func wanted(world, e) -> bool:
	var s: Dictionary = e.ai.get(KEY, NONE)
	return int(s.get("i", 0)) > 0 or int(s.get("asked_until", 0)) > world.time


static func away(world, e) -> bool:
	for k in AWAY_ON:
		if e.ai.has(k):
			return true
	return on_the_road(world, e)


## 1.7: out with a band, or walking home from one.
static func on_the_road(world, e) -> bool:
	if world.time < int(e.ai.get(WAY, 0)):
		return true
	return (e.ai.has("sally") or e.ai.has("follow") or e.ai.has("abroad")) and Lazy.l(TRIP).out_with_band(world, e)


## 1.7: `e`'s band is over, or they have left it, where they stand: as long as the way home takes them.
static func way_home(world, defs, e) -> void:
	if world.skipping or e == null or not e.alive or e.kind != "person" or e.pos == null or cfg(defs).is_empty():
		return
	var tiles := _tiles_home(world, e)
	if tiles <= 0.0:
		return
	var hours: float = tiles * ROADS_WIND / maxf(1.0, float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e)))
	e.ai[WAY] = world.time + ceili(hours * Clock.HOUR) + floori(hours / WALK_DAY) * (24 - WALK_DAY) * Clock.HOUR


## Tiles from `e` to their home's ground as the crow flies, 0 for there already or no home. A home on another
## map: to the edge toward it, a map's width for each between, and half of the last.
static func _tiles_home(world, e) -> float:
	var area := Places.home_area(world, e)
	if area.size != Vector2i.ZERO:
		if area.has_point(e.pos):
			return 0.0
		var near := Vector2i(clampi(e.pos.x, area.position.x, area.end.x - 1), clampi(e.pos.y, area.position.y, area.end.y - 1))
		return (Vector2(near) - Vector2(e.pos)).length()
	var Atlas = Lazy.l("res://sim/systems/atlas.gd")
	if not Atlas.on(world):
		return 0.0
	var k: String = Atlas.home_key(world) if e.id == world.pc else Atlas.away_home(world, e)
	if k == "" or k == String(world.cell):
		return 0.0
	var edge: Vector2i = Atlas.edge_toward(world, k, e.pos)
	var a: Vector2i = Atlas.cell_of(String(world.cell))
	var b: Vector2i = Atlas.cell_of(k)
	var cols := int(world.atlas.get("cols", Atlas.COLS))
	var across: int = absi(a.x - b.x)
	var maps: int = mini(across, cols - across) + absi(a.y - b.y)
	return ((Vector2(edge) - Vector2(e.pos)).length() if edge.x >= 0 else world.map.width / 2.0) + world.map.width * (maxi(1, maps) - 0.5)


## Their rolling figure, hours a day (with today's so far, for the screen).
static func figure(e) -> float:
	var s: Dictionary = e.ai.get(KEY, NONE)
	return maxf(0.0, float(s.get("w", 0))) / 100.0


# --- the day's reckoning -----------------------------------------------------------------------

## The household members a reckoning is among: the living people of a map place (no traders, no
## risen), in id order.
static func household(world, home_id: String) -> Array:
	var out := []
	for o in Places.members(world, home_id):
		if o.kind == "person" and o.alive and not o.ai.has("undead") and not o.ai.has("trader"):
			out.append(o)
	return out


## Once a day (Sim's day turn, Chronicle.day): each household's figures folded in, and what
## the household thinks of each.
static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	world._defs = defs
	var keep: float = exp(-1.0 / maxf(0.1, float(c.days)))
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own household only)
	for p in world.map.places:
		if not Night.mine_place(String(p.id)):
			continue
		var people := household(world, String(p.id))
		if people.is_empty():
			continue
		var xs := {}
		var off := {}
		var total := 0.0
		var expected := 0.0
		var able := 0
		for e in people:
			var s: Dictionary = e.ai.get(KEY, NONE)
			if s.is_empty():
				s = {}
				e.ai[KEY] = s
			var t := float(s.get("t", 0)) / 100.0
			var w0 := float(s.get("w", -1)) / 100.0
			var x := expect(world, defs, e)
			var is_off: bool = away(world, e) or x <= 0.0
			if e.ai.has(WAY):   # 1.7: a day with any of the walk home in it is a day on the road
				is_off = is_off or int(e.ai[WAY]) > world.time - Clock.DAY
				if int(e.ai[WAY]) <= world.time or (e.pos != null and Rect2i(p.area).has_point(e.pos)):
					e.ai.erase(WAY)
			var w: float
			if w0 < 0.0:
				w = t   # (a first day: what they did; and a week's grace while the figure means little)
				s["g"] = int(c.days)
			elif is_off:
				w = maxf(w0, w0 * keep + t * (1.0 - keep))   # a day away on business, or one they couldn't work, doesn't count against them
			else:
				w = w0 * keep + t * (1.0 - keep)
			s["w"] = roundi(w * 100.0)
			s["t"] = 0
			xs[e.id] = x
			off[e.id] = is_off
			total += w
			expected += x
			if x >= 0.5:
				able += 1
		if people.size() < 2 or able < 2 or expected <= 0.0 or total <= 0.0:
			for e in people:
				_mend(e)
			continue
		var idle_at: float = float(c.idle_share) * float(able - 1) / float(able)
		for e in people:
			var x: float = xs[e.id]
			if x <= 0.0 or off[e.id]:
				continue
			var sg: Dictionary = e.ai[KEY]
			if int(sg.get("g", 0)) > 0:   # new to the household (or the reckoning): not judged yet
				sg["g"] = int(sg.g) - 1
				continue
			var fair: float = total * x / expected
			var ratio: float = figure(e) / maxf(0.01, fair)
			var s: Dictionary = e.ai[KEY]
			s["r"] = roundi(ratio * 100.0)   # (for the screen: their share against fair, in hundredths)
			if ratio >= float(c.carry_share):
				for o in people:
					if o.id != e.id and float(xs[o.id]) > 0.0:
						Social.shift(world, o.id, e.id, float(c.praise))
				_mend(e)
			elif ratio < idle_at:
				var how_idle: float = 1.0 - ratio / maxf(0.01, idle_at)
				for o in people:
					if o.id != e.id and float(xs[o.id]) > 0.0:
						Social.shift(world, o.id, e.id, -float(c.grumble) * how_idle)
				s["i"] = int(s.get("i", 0)) + 1
				_reckon(world, defs, p, e, people, int(s.i))
			else:
				_mend(e)


static func _mend(e) -> void:
	var s: Dictionary = e.ai.get(KEY, NONE)
	if s.is_empty() or int(s.get("i", 0)) <= 0:
		return
	s["i"] = maxi(0, int(s.i) - 2)


## An idler's household speaks up, and in the end turns them out.
static func _reckon(world, defs, place: Dictionary, e, people: Array, days: int) -> void:
	var c := cfg(defs)
	var others := people.filter(func(o): return o.id != e.id and expect(world, defs, o) > 0.0)
	if others.is_empty():
		return
	var regard := 0.0
	var by = others[0]
	for o in others:
		var v := Social.opinion(world, o.id, e.id)
		regard += v
		if v < Social.opinion(world, by.id, e.id):
			by = o   # the one who thinks least of them says it
	regard /= float(others.size())
	var s: Dictionary = e.ai[KEY]
	if days == int(c.ask_after) or (days > int(c.ask_after) and days % int(c.ask_after) == 0 and days < int(c.turn_out_after)):
		s["asked_until"] = world.time + int(c.asked_days) * Clock.DAY
		world.record("asked_share", [e.id, by.id], {"place": String(place.id), "days": days, "last": days + int(c.ask_after) >= int(c.turn_out_after)}, e.id == world.pc)
	if days >= int(c.turn_out_after) and regard < float(c.turn_out_regard):
		turn_out(world, defs, e, String(place.id), by)


## `e` loses their place at the table and their bed.
static func turn_out(world, defs, e, home_id: String, by) -> void:
	var s: Dictionary = e.ai.get(KEY, NONE)
	if not s.is_empty():
		s["i"] = 0
		s["w"] = -1
		s.erase("r")
	world.record("turned_out", [e.id, by.id if by != null else -1], {"place": home_id}, true)
	if e.id == world.pc:
		for b in Social.bonds_of(world, e.id, "home"):
			Social.end(world, b, "turned_out")
		e.bed = null
		world._home_cache = {}
		return
	var to := "" if Lazy.l("res://sim/systems/outlaws.gd").takes_road(world, defs, e, home_id) else _somewhere(world, defs, e, home_id)   # 1.5: or to the band camped near
	if to != "":
		Lazy.l("res://sim/systems/moving.gd").move(world, defs, e, to, "turned_out")
	else:
		Lazy.l("res://sim/systems/groups.gd").leave(world, e, home_id)


## Another place with a bed free and someone living there, the best provided first, or "".
static func _somewhere(world, defs, e, home_id: String) -> String:
	var Moving = Lazy.l("res://sim/systems/moving.gd")
	var best := ""
	var best_score := -1.0
	var seen := {}
	for p in world.map.places:
		var pid := String(p.id)
		if pid == home_id or not world.place_ids.has(pid):
			continue
		var pr: Dictionary = Moving.provision(world, defs, pid, e, false, seen)
		if not bool(pr.bed) or Moving._place(world, defs, pid, seen).people.is_empty():
			continue
		if float(pr.score) > best_score:
			best_score = float(pr.score)
			best = pid
	return best


# --- words -------------------------------------------------------------------------------------

## For the screen: {"state": "carries"/"fair"/"idle"/"exempt"/"away"/"alone", "ratio", "days", "line"}.
static func status(world, defs, e) -> Dictionary:
	var c := cfg(defs)
	if c.is_empty():
		return {}
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return {"state": "alone", "line": ""}
	var people := household(world, home)
	var able := 0
	for o in people:
		if expect(world, defs, o) >= 0.5:
			able += 1
	var s: Dictionary = e.ai.get(KEY, NONE)
	var out := {"ratio": float(s.get("r", 100)) / 100.0, "days": int(s.get("i", 0)), "hours": figure(e)}
	if people.size() < 2 or able < 2:
		out["state"] = "alone"
		out["line"] = ""
		return out
	if expect(world, defs, e) <= 0.0:
		out["state"] = "exempt"
		out["line"] = "Nobody at home expects work of %s now." % e.name
		return out
	var idle_at: float = float(c.idle_share) * float(able - 1) / float(able)
	out["idle_at"] = idle_at
	var you: bool = e.id == world.pc
	if on_the_road(world, e):   # 1.7
		out["state"] = "away"
		out["line"] = "Nobody at home holds the days on the road against %s." % ("you" if you else e.name)
		return out
	var who := "Your housemates think you" if you else "Their housemates think %s" % e.name
	if out.ratio >= float(c.carry_share):
		out["state"] = "carries"
		out["line"] = "%s carry this house." % who
	elif out.ratio < idle_at:
		out["state"] = "idle"
		out["line"] = "%s have been idle." % who if you else "%s has been idle." % who
		if int(out.days) >= int(c.ask_after):
			out["line"] += " They've asked %s to do %s share." % ["you" if you else e.name, "your" if you else "their"]
	else:
		out["state"] = "fair"
		out["line"] = "%s pull your weight." % who if you else "%s pulls their weight." % who
	return out
