extends RefCounted
## 1.6 (band_scouting; the designer: "Spy out when a band will attack (scout the camp, a watcher, word from outside)"): a band
## looks before it robs, and its camp can be looked at.
##
## Theirs (`hour`): a band short of food (`food_days` under GOES_AT), or with a reason to rob somebody (Outlaws,
## a grudge: `grudge_place`), and a village within the player's sight (`_seen`) that it would rob (Raids.target_for), sends one of its
## people there by day, once in REST_DAYS (`e.ai.scout` {g, p, x, y, stage, t, until}: going -> looking, LOOK_HOURS beside the
## fullest store -> home). They walk as anybody does: the AI's goal in the bubble (`option`, `act`), an hour at a time out of it
## (`hour_away`). A band with a reason and food to eat waits for its scout, WAIT_DAYS at most (`waits`); a starving one doesn't.
##
## Seen: looking the stores over is prying (systems/unease.gd, "scout"). Asked their business they make off (`noticed`):
## who asked knows there's a band and where it camps (News), and the village keeps a watch (Trouble.set_watch), so the raid,
## if it comes, finds them awake: the odds the band itself weighs. A watchtower sees them on their way, by day.
## Home unseen, they have seen where the food is, and nobody is the wiser.
##
## Yours (`from_here`): within LOOK of a band's camp its food can be judged, which says about when it will
## come (`about_when`); remembered on the band (`g.ai.spied` {t, d}). Within SEE of anybody awake there, saying nothing to anyone,
## you are warned off in an hour, and set on the hour after; never on a village's ground, where they have come to you.
##
## Driven by: the band's hunger, or its greed; Safety, the village's; curiosity, the player's.
## Over-optimised: a camp watched too closely, for too long, comes after whoever is watching.
## Ties and cost: Raids, Unease, News, Trouble's watch, and Story's tower. An hourly look at each band's leader and stores by day, and
## nothing for a village the player is nowhere near, nor in a skip.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const GROUPS := "res://sim/systems/groups.gd"
const RAIDS := "res://sim/systems/raids.gd"
const UNEASE := "res://sim/systems/unease.gd"
const MOVEMENT := "res://sim/systems/movement.gd"

const GOES_AT := 2.0          # days of food left to a band when it starts to look about
const REST_DAYS := 3
const WAIT_DAYS := 2
const LOOK_HOURS := 3
const BACK_BY := 17           # the hour they must be able to be there by
const STALE := 36 * Clock.HOUR
const SCORE := 0.9
const FIT := 0.7              # of their health, to go
const TOWER_SEES := 40        # tiles off, by day
const LOOK := 16              # tiles from its camp that a band can be looked over from
const SEE := 7                # and that its people notice somebody from
const CAMP := 6               # ...those of them who are about the camp
const SPIED_DAYS := 3
const NONE := {}


# --- a band's food -----------------------------------------------------------------------------------------

## How many days' food a band has, in its camp's stores and its people's packs.
static func food_days(world, defs, g) -> float:
	var people: Array = Lazy.l(GROUPS).members(world, g)
	if people.is_empty():
		return 0.0
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var food := 0.0
	var home := Places.home_id(world, people[0])
	if home != "":
		food += Places.food_at(world, defs, Places.area(world, home))
	for e in people:
		food += AI.food_in(defs, e.inventory)
	return food / (float(people.size()) * Lazy.l(RAIDS).per_day_food(defs))


## The bands that rob: camped, theirs to decide, and not the player's.
static func _robbers(world, defs) -> Array:
	var Groups = Lazy.l(GROUPS)
	var out := []
	for g in Groups.groups(world):
		var kd: Dictionary = Groups.kind_of(defs, g)
		if g.pos != null and bool(kd.get("camp", false)) and "raid" in kd.get("decisions", []) and Groups.leader_id(g) != world.pc:
			out.append(g)
	return out


## A band the storyteller sent, or on its way with a demand, has said its piece: nothing to look over, and nothing to warn anybody of.
static func _spoken_for(g) -> bool:
	return g.ai.has("story") or g.ai.get("rb", NONE).has("go")


## Whether what goes on at a village is there for the player to see: their own, or the one they stand in.
static func _seen(world, pid: String) -> bool:
	var pc = world.pc_entity()
	return pc != null and pc.alive and pc.pos != null and world.place_ids.has(pid) \
			and (Places.home_id(world, pc) == pid or String(world.map.place_at(pc.pos).get("id", "")) == pid)


# --- theirs -------------------------------------------------------------------------------------------------

## Once a game hour (Sim, after Unease's).
static func hour(world, defs) -> void:
	if world.skipping:
		return
	var day: bool = Clock.daylight(world.time, defs.config.calendar) > 0.0
	for e in world.living_people():
		if e.ai.has("scout"):
			_mind(world, defs, e, day)
	for g in _robbers(world, defs):
		_spied(world, defs, g, day)
		if day and not _spoken_for(g):
			_send(world, defs, g)


## A scout's hour: called back when it has gone on too long, seen from a tower on the way.
static func _mind(world, defs, e, day: bool) -> void:
	var s: Dictionary = e.ai.scout
	var g = world.entities.get(int(s.g))
	if g == null or not g.alive or world.time - int(s.t) > STALE or Lazy.l(GROUPS).group_of(world, e) != g:
		e.ai.erase("scout")
		return
	if day and String(s.stage) == "going" and not s.has("tower") and e.pos != null \
			and Places.area(world, String(s.p)).grow(TOWER_SEES).has_point(e.pos) and Lazy.l("res://sim/systems/story.gd")._tower(world, defs, String(s.p)):
		s["tower"] = 1
		Lazy.l("res://sim/systems/story.gd")._word(world, defs, {"k": "sighted", "p": String(s.p), "t": world.time, "s": "scout", "a": e.id, "x": e.pos.x, "y": e.pos.y}, String(s.p))


## The village `g` has a mind to rob now, as Raids has it: {place, store}, or {}.
static func _mark(world, defs, g) -> Dictionary:
	var lead = Lazy.l(GROUPS).leader(world, g)
	if lead == null or not lead.alive or lead.pos == null:
		return NONE
	if String(g.ai.get("grudge_place", "")) == "" and food_days(world, defs, g) >= GOES_AT:
		return NONE
	return Lazy.l(RAIDS).target_for(world, defs, lead)


static func _send(world, defs, g) -> void:
	if g.ai.has("scouted") and world.time - int(g.ai.scouted.t) < REST_DAYS * Clock.DAY:
		return
	var people: Array = Lazy.l(GROUPS).members(world, g)
	if people.any(func(e): return e.ai.has("scout") or e.ai.has("raid")):
		return
	var m := _mark(world, defs, g)
	if m.is_empty() or not _seen(world, String(m.place)):
		return
	var lead = Lazy.l(GROUPS).leader(world, g)
	var fit := []
	for e in people:
		if e.pos != null and e.id != world.pc and not e.in_break and e.combat.is_empty() and not e.ai.has("follow") \
				and e.hp >= FIT * e.hp_max and (e != lead or people.size() == 1):
			fit.append(e)
	if fit.is_empty():
		return
	var who = fit[0]
	var to := Vector2i(int(m.store.pos[0]), int(m.store.pos[1]))
	var far := maxi(absi(who.pos.x - to.x), absi(who.pos.y - to.y))
	if Clock.hour(world.time) + ceili(float(far) / float(Lazy.l(MOVEMENT).tiles_an_hour(defs, who))) > BACK_BY:
		return   # (too late in the day to get there: in the morning)
	if who.tier == 3:
		Lazy.l("res://sim/systems/tier3.gd").lift_one(world, defs, who)
	if who.action != null and who.action.type == "sleep":
		who.action = null
	who.ai["scout"] = {"g": int(g.id), "p": String(m.place), "x": to.x, "y": to.y, "stage": "going", "t": world.time}
	who.ai["next_think"] = 0
	who.ai["idle_until"] = 0
	g.ai["scouted"] = {"p": String(m.place), "t": world.time}


## Whether a band with food to eat, set on robbing `pid`, holds off tonight for its scout's word (Groups._band_raid_live).
static func waits(world, defs, g, pid: String) -> bool:
	if _spoken_for(g) or not _seen(world, pid) or food_days(world, defs, g) <= 0.0:
		return false
	if Lazy.l(GROUPS).members(world, g).any(func(e): return e.ai.has("scout")):
		return true
	var s: Dictionary = g.ai.get("scouted", NONE)
	if String(s.get("p", "")) == pid and world.time - int(s.t) < REST_DAYS * Clock.DAY:
		g.ai.erase("scout_by")
		return false   # (they've had their look)
	if not g.ai.has("scout_by"):
		g.ai["scout_by"] = world.time + WAIT_DAYS * Clock.DAY
	if world.time < int(g.ai.scout_by):
		return true
	g.ai.erase("scout_by")
	return false


## The AI's option for one sent to look (AI._choose).
static func option(_world, _defs, e) -> Dictionary:
	return NONE if e.in_break else {"name": "scout", "score": SCORE}


static func act(world, defs, e) -> void:
	var s: Dictionary = e.ai.get("scout", NONE)
	if s.is_empty() or e.pos == null:
		return
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if String(s.stage) == "looking":
		if world.time < int(s.until):
			e.ai["next_think"] = world.time + 10 * 60
			return
		_turn_home(world, e)
	if _there(e, s):
		_arrived(world, e)
		return
	var to := Vector2i(int(s.x), int(s.y))
	var spot: Vector2i = Places.free_beside(world, Rect2i(to, Vector2i.ONE), e.pos)
	var kept: bool = AI.kept_from(world, defs, spot if spot.x >= 0 else to)   # (asked first: the walk refused forgets it)
	if not AI._walk(world, defs, e, spot if spot.x >= 0 else to) and not kept:
		e.ai.erase("scout")   # (no way there)


static func _there(e, s: Dictionary) -> bool:
	return maxi(absi(e.pos.x - int(s.x)), absi(e.pos.y - int(s.y))) <= 2


static func _arrived(world, e) -> void:
	var s: Dictionary = e.ai.scout
	if String(s.stage) == "going":
		s["stage"] = "looking"
		s["until"] = world.time + LOOK_HOURS * Clock.HOUR
	else:
		e.ai.erase("scout")


static func _turn_home(world, e) -> void:
	var s: Dictionary = e.ai.scout
	var g = world.entities.get(int(s.g))
	if g == null or g.pos == null:
		e.ai.erase("scout")
		return
	s["stage"] = "home"
	s["x"] = int(g.pos.x)
	s["y"] = int(g.pos.y)
	e.ai["next_think"] = 0
	e.ai["idle_until"] = 0


## The settlement tier's hour for a scout (Tiers.step). True when the hour went on that.
static func hour_away(world, defs, e) -> bool:
	if not e.ai.has("scout") or e.pos == null:
		return false
	var s: Dictionary = e.ai.scout
	if String(s.stage) == "looking":
		if world.time >= int(s.until):
			_turn_home(world, e)
		return true
	e.pos = Lazy.l(RAIDS)._toward(world, e.pos, Vector2i(int(s.x), int(s.y)), Lazy.l(MOVEMENT).tiles_an_hour(defs, e), defs)
	e.t2["activity"] = "travel"
	if _there(e, s):
		_arrived(world, e)
	return true


## A scout asked their business by `by` in `pid` (Unease.seen_at): they make off, and the village knows of the band.
static func noticed(world, defs, x, by, pid: String) -> void:
	if not x.ai.has("scout"):
		return
	var g = world.entities.get(int(x.ai.scout.g))
	_turn_home(world, x)
	Lazy.l("res://sim/systems/trouble.gd").set_watch(world, defs, pid)
	if g == null or g.pos == null:
		return
	Lazy.l("res://sim/systems/news.gd").learn(world, by, {"k": "band", "p": pid, "t": world.time, "a": int(g.id), "nm": String(g.name),
			"n": Lazy.l(GROUPS).members(world, g).size(), "x": int(g.pos.x), "y": int(g.pos.y)})


# --- yours -------------------------------------------------------------------------------------------------

## Whether the player is near enough to `g`'s camp to look it over.
static func from_here(world, g) -> bool:
	var pc = world.pc_entity()
	return pc != null and pc.alive and pc.pos != null and g.pos != null and _off(pc.pos, g.pos) <= LOOK


static func _off(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## What the player knows of how long `g`'s food will last, in days: from here now, or as they judged it within
## SPIED_DAYS; -1 for nothing.
static func judged(world, defs, g) -> float:
	if from_here(world, g):
		return food_days(world, defs, g)
	var s: Dictionary = g.ai.get("spied", NONE)
	var ago: int = world.time - int(s.get("t", -SPIED_DAYS * Clock.DAY))
	return -1.0 if ago >= SPIED_DAYS * Clock.DAY else maxf(0.0, float(s.d) / 10.0 - float(ago) / Clock.DAY)


## `judged` in words: when they are likely to come robbing.
static func about_when(days: float) -> String:
	if days < 0.0:
		return ""
	if days < 0.5:
		return "They've next to no food. They could go robbing tonight."
	if days < 2.0:
		return "They're nearly out of food. A day, maybe two, and they'll go robbing."
	return "They've food for about %d days. Hunger won't send them robbing before then." % int(days)


## The player by a camp: its food judged; and, close to somebody awake with no word said, warned off, then set on.
static func _spied(world, defs, g, day: bool) -> void:
	if not from_here(world, g):
		g.ai.erase("eyed")
		return
	g.ai["spied"] = {"t": world.time, "d": roundi(food_days(world, defs, g) * 10.0)}
	var pc = world.pc_entity()
	var mine = Lazy.l(GROUPS).group_of(world, pc)
	if mine == g or _spoken_for(g) or not pc.combat.is_empty() or String(world.map.place_at(pc.pos).get("id", "")) != "" or Lazy.l(UNEASE)._spoke(world, pc):
		return
	var within := SEE if day else SEE / 2
	var saw := []
	for e in Lazy.l(GROUPS).members(world, g):
		if e.tier == 1 and e.pos != null and e.id != world.pc and not e.in_break and e.combat.is_empty() \
				and not (e.action != null and e.action.type == "sleep") and _off(e.pos, pc.pos) <= within and _off(e.pos, g.pos) <= CAMP and not e.ai.has("raid") and not e.ai.has("scout") \
				and Social.opinion(world, e.id, pc.id) < Lazy.l(UNEASE).LIKED:
			saw.append(e)
	if saw.is_empty():
		return
	if not g.ai.has("eyed"):
		g.ai["eyed"] = world.time
		world.record("camp_warned", [saw[0].id, pc.id], {"nm": String(g.name)}, true)
		return
	world.record("camp_set_on", [saw[0].id, pc.id], {"nm": String(g.name)}, true)
	g.ai.erase("eyed")
	Lazy.l("res://sim/systems/combat.gd").engage(world, defs, saw[0], pc)
