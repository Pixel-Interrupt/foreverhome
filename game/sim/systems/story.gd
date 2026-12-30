extends RefCounted
## The storyteller (0.39; docs/STORY_PLAN.md piece S; design 4.4 "the storyteller's voice",
## after RimWorld's Cassandra). The player, day 86: "other than getting in enough food for winter
## there aren't really any pressure points for me to respond to".
##
## 0.50 (the player, a century on: "now we have like 50 days of food for a million people and what
## i do is inconsequential... make sure it scales nicely"): **every place has its own**. Each map
## place where people live keeps a budget on its place entity (`ai.story`), accrued daily by
## `Trouble.accrual` (what it is known to hold, how many live there, what deters, the world's
## age: continuous, no band steps), and its incidents come to *it*. Who answers is the place's
## decider (`Trouble.decider`): the player gets the petition only when they are that; anyone
## else answers by `Trouble.choose`, with the same options and the same consequences. A place
## the player can't see (nobody of it in the bubble) meets its trouble as a band that is only
## told of (`told` on the band: no people are made; its raid is a `Trouble.clash`), and in a
## skip every place's trouble runs that way in the day step (`day_step`). A band driven off
## remembers (Grudges: the place's `foes`) and comes back stronger (`revenge`).
##
## A budget accrues daily; when it is enough for one of the incidents whose conditions hold,
## the day may bring one, picked by weight with `world.rng`; it costs its points and leaves a
## quiet stretch after it in proportion (tension and release). Trouble the world makes on its
## own near the place (a raid by others, a far band, a band near, wolves) counts too: it buys a
## quiet stretch, so the storyteller doesn't pile on.
##
## The incidents (each a condition, a weight, a cost and a `_fire_*`; costs, weights and rests
## are data: `trouble` in data/config/trouble.json):
##  - greedy: a band that isn't hungry camps near a well-stocked place and demands goods worth
##    a share of them (Trouble.demand), as many as Trouble.band_size says. Pay and they go;
##    refuse (or let the petition lapse) and they raid the stores boldly, then go (0.67: mostly
##    by day, within hours, a cautious leader by night: systems/strike.gd), the village keeping a watch.
##  - tribute: a reeve from a strong far place demands dues. Pay: the far place's standing
##    rises (`Far.standing`, `regard` on the far place). Refuse: it falls, and enforcers (a
##    greedy band from there) come within the week.
##  - plea: someone from a far place in a hard season begs food. Give (ledger out, the far
##    store fills): standing up, and maybe a gift from them later. Refuse: standing down.
##  - fugitive: a stranger on the run asks shelter. Take them in and they join the household
##    (as a migrant does); their pursuers camp near days later and demand them back: hand them
##    over, or refuse and be raided. Turn them away and they move on.
##  - outbreak: a neighbour falls ill with a contagious sickness, and it spreads by contact
##    (Disease's own rules); word comes first. Treatment, spells and staying away answer it.
##  - revenge (0.50): a band that was driven off and holds it against the place comes back,
##    as many as it has recruited since, for a blood price. Pay it and the grudge is done.
##
## Word comes first (News): a band seen near, a reeve on the road, a plea on its way, a
## sickness at a neighbour's are pieces of news the place's people learn (and the player, when
## they live there or are near), and the petition comes later (the next morning).
##
## State: each place entity's `ai.story`, whole numbers only (budget in hundredths): {b,
## quiet, seen, last: {kind: time}, log: [...], next: [...] (things scheduled), on: [...]
## (bands and outbreaks under way), n, known, watch, asked, foes}. No draw on `world.rng`
## unless an incident could fire today.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Entity := preload("res://sim/state/entity.gd")
const Places := preload("res://sim/systems/places.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Groups := preload("res://sim/systems/groups.gd")
const News := preload("res://sim/systems/news.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Threat := preload("res://sim/systems/threat.gd")   # 0.46: bands sized by what the home could put up against them
const Trouble := preload("res://sim/systems/trouble.gd")   # 0.50: every place's budget, band, decider and clash
const Petitions := preload("res://sim/systems/petitions.gd")   # (petitions.gd reaches back by Lazy: no preload cycle)

# --- tunables (0.50: the budget, costs, weights and rests are data: `trouble`) ---------------

const TROUBLE_QUIET_DAYS := 3     # rest after trouble the world made on its own near the place
const TROUBLE_NEAR := 60          # tiles from the place: trouble this close counts
const LOG_MOST := 40

const ORDER := ["greedy", "tribute", "plea", "fugitive", "outbreak", "revenge"]

const GREEDY_SHARE := 0.08        # (Help's words; the rule is Trouble.demand: `trouble.demand_share`)
const TRIBUTE_SHARE := 0.04
const TRIBUTE_LEAST := 25
const TRIBUTE_PEOPLE := 12        # a far place this big (and not hungry) can send a reeve
const TRIBUTE_PAID := 12          # far standing for paying
const TRIBUTE_REFUSED := 15       # and lost for refusing
const ENFORCE_MULT := 1.5         # enforcers ask this much more
const ENFORCE_DAYS := [4, 7]
const PLEA_DAYS := 6              # person-days of food a plea asks, + PLEA_PER_BAND a band
const PLEA_PER_BAND := 3
const PLEA_GAVE := 15
const PLEA_LITTLE := 7
const PLEA_REFUSED := 8
const PLEA_PLACE_REST := 30       # days before the same far place pleads again
const GIFT_DAYS := [12, 20]
const PURSUIT_DAYS := [2, 3]      # pursuers camp near home this long after a fugitive is taken in
const PURSUIT_SHARE := 0.6        # pursuers come this many of a greedy band's number
const REVENGE_MULT := 1.5         # a blood price: this much of a greedy band's demand
const HANDED_OVER := 6.0          # the household thinks this much less of whoever gave a guest up
const ARMED_FROM_BAND := 3        # a band sent against a prosperous home (or enforcers) carries clubs
const CONSEQUENCE_QUIET_DAYS := 4 # enforcers or pursuers arriving: quiet after them too
const STAY_DAYS := 6             # a band of the storyteller's leaves after this long whatever happens
const OUTBREAK_DAYS := 12         # an outbreak's outcome is told after this long
const OUT_OF_SIGHT := 16          # tiles: a band leaves the world only this far from the player
const PETITION_HOUR := 10         # a petition comes in the morning (word the night before)
const WORD_NEAR := 40             # tiles: the player hears word of trouble at a place this near them

static var off := false           # benchmarks and older checks that want the world without it


# --- state -----------------------------------------------------------------------------------

## A place's storyteller state (the player's home when `place` is ""); {} if there is none.
static func state(world, place := "") -> Dictionary:
	var pid := place if place != "" else home_place(world)
	if pid == "":
		return {}
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	if pe == null:
		return {}
	if not pe.ai.has("story"):
		pe.ai["story"] = {}
	var s: Dictionary = pe.ai.story
	if not s.has("b"):   # (Trouble may have begun it with a watch or a call for help)
		for k in ["b", "quiet", "n"]:
			if not s.has(k):
				s[k] = 0
		s["seen"] = int(s.get("seen", world.time))
		for k in ["last"]:
			if not s.has(k):
				s[k] = {}
		for k in ["log", "next", "on"]:
			if not s.has(k):
				s[k] = []
	return s


## The player's home, if it is a map place (a band's camp is not a home the storyteller watches).
static func home_place(world) -> String:
	var pc = world.pc_entity()
	if pc == null or not pc.alive:
		return ""
	var id := Places.home_id(world, pc)
	return id if id != "" and not Places.is_group_home(id) and world.place_ids.has(id) else ""


static func budget(world, place := "") -> float:
	return float(state(world, place).get("b", 0)) / 100.0


static func _cfg(defs) -> Dictionary:
	return defs.config.trouble


static func cost_of(defs, kind: String) -> float:
	return float(_cfg(defs).costs.get(kind, 10.0))


## Whether people live at a place (its people are its own: a band's camp is not one).
static func _lived_in(world, place: String) -> bool:
	return not Places.members(world, place).is_empty()


# --- the day -----------------------------------------------------------------------------------

## Every place's day at once (the checks and tools; live play has each place's at its own hour
## in `hour`, so a game day's turn doesn't carry them all).
static func day(world, defs) -> void:
	if off or world.skipping:
		return
	for p in world.map.places:
		_place_day(world, defs, String(p.id))


## The hour of the day a place's storyteller day falls at (0.50: spread over the day, by its
## place entity's id; never the hours raiders set out).
static func day_hour(world, place: String) -> int:
	return 3 + (int(world.place_ids.get(place, 0)) * 7) % 19


## The day step's (Chronicle.day, a skip): every place's day, and whatever came of it at once.
static func day_step(world, defs) -> void:
	if off:
		return
	for p in world.map.places:
		var pid := String(p.id)
		_place_day(world, defs, pid)
		var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
		if pe == null or not pe.ai.has("story"):
			continue
		var s: Dictionary = pe.ai.story
		for it in s.get("next", []).duplicate():
			if int(it.at) <= world.time + Clock.DAY:
				s.next.erase(it)
				_run_due(world, defs, pid, it)
		for on in s.get("on", []).duplicate():
			if bool(on.get("told", false)):
				_told_day(world, defs, pid, on)
			elif on.has("g"):
				_end_band(world, defs, pid, on)   # (a band of people can't be in a skip: it moves on)


static func _place_day(world, defs, place: String) -> void:
	var pe = world.entities.get(int(world.place_ids.get(place, -1)))
	if pe == null:
		return
	var lived := _lived_in(world, place)
	if not lived and not pe.ai.has("story"):
		return
	var s := state(world, place)
	_count_trouble(world, defs, s, place)
	_follow_up(world, defs, s)
	Lazy.l("res://sim/systems/grudges.gd").foes_day(world, defs, place, s)
	if not lived:
		return
	Trouble.note_day(world, defs, place, s)
	var days: int = Clock.day(world.time)
	var bc: Dictionary = _cfg(defs).budget
	if days < int(bc.first_days):
		return
	s.b = mini(roundi(float(bc.most) * 100.0), int(s.b) + roundi(Trouble.accrual(world, defs, place, s) * 100.0))
	if world.time < int(s.quiet):
		return
	var can := candidates(world, defs, place)
	if can.is_empty():
		return
	if world.rng.randf() >= float(bc.fire_chance):
		return
	var w: Dictionary = _cfg(defs).weights
	var total := 0.0
	for k in can:
		total += float(w.get(k, 1.0))
	var roll: float = world.rng.randf() * total
	var kind: String = can[can.size() - 1]
	for k in can:
		roll -= float(w.get(k, 1.0))
		if roll < 0.0:
			kind = k
			break
	fire(world, defs, kind, place)


## The incidents that could come to a place today: affordable, rested, their conditions
## holding. No draws.
static func candidates(world, defs, place: String) -> Array:
	var s := state(world, place)
	var out := []
	if s.is_empty():
		return out
	var rest: Dictionary = _cfg(defs).rest_days
	var wt: Dictionary = _cfg(defs).weights
	for k in ORDER:
		if float(wt.get(k, 1.0)) <= 0.0:
			continue   # 0.50: weighed at nothing, it never comes (the pick fell back to the last one listed)
		if cost_of(defs, k) * 100.0 > float(s.b):
			continue
		if world.time - int(s.last.get(k, -1000000000)) < int(rest.get(k, 20)) * Clock.DAY:
			continue
		if _can(world, defs, k, place):
			out.append(k)
	return out


## Fires an incident at a place now (the day's pick, or a check's). True if it came about.
static func fire(world, defs, kind: String, place: String) -> bool:
	var s := state(world, place)
	if s.is_empty():
		return false
	var ok := false
	match kind:
		"greedy":
			ok = Lazy.l(BANDS).storyteller(world, defs, place) or _sight_or_fire(world, defs, place, "greedy")   # 0.77: a band on the map within reach comes first
		"tribute":
			ok = _fire_tribute(world, defs, place)
		"plea":
			ok = _fire_plea(world, defs, place)
		"fugitive":
			ok = _fire_fugitive(world, defs, place)
		"outbreak":
			ok = _fire_outbreak(world, defs, place)
		"revenge":
			ok = _fire_revenge(world, defs, place)
	if not ok:
		return false
	var cost: float = cost_of(defs, kind)
	s.b = maxi(0, int(s.b) - roundi(cost * 100.0))
	s.quiet = maxi(int(s.quiet), world.time + roundi(cost * float(_cfg(defs).budget.quiet_per_point) * Clock.DAY))
	s.last[kind] = world.time
	return true


static func _can(world, defs, kind: String, place: String) -> bool:
	match kind:
		"greedy":
			return _active(world, place, ["greedy", "pursuers", "revenge"]).is_empty() and Trouble.goods(world, defs, place) >= float(_cfg(defs).greedy_goods_least)
		"tribute":   # (a reeve calls on a household, not a hermit: two or more)
			return Places.members(world, place).size() >= 2 and not _pending(world, place, "tribute") and _tribute_place(world) != null
		"plea":
			return Places.members(world, place).size() >= 2 and not _pending(world, place, "plea") and _plea_place(world, place) != null \
					and Places.food_at(world, defs, Places.area(world, place)) >= 2.0 * _plea_food(world, defs, place)
		"fugitive":
			return not _pending(world, place, "fugitive") and _active(world, place, ["pursuers"]).is_empty() and _scheduled(world, place, "pursuers").is_empty() \
					and Places.free_bed(world, defs, Places.area(world, place)).x >= 0
		"outbreak":
			return _active(world, place, ["outbreak"]).is_empty() and not _outbreak_at(world, defs, place).is_empty()
		"revenge":
			return _active(world, place, ["greedy", "pursuers", "revenge"]).is_empty() and not Lazy.l("res://sim/systems/grudges.gd").foe_ready(world, defs, state(world, place)).is_empty()
	return false


## Trouble the world made on its own near the place since the last look: a quiet stretch after it.
static func _count_trouble(world, defs, s: Dictionary, place: String) -> void:
	var since: int = int(s.get("seen", world.time))
	s["seen"] = world.time
	var area := Places.area(world, place)
	var home: Vector2i = area.position + area.size / 2
	var i: int = world.events.size()
	while i > 0 and int(world.events[i - 1].t) > since:
		i -= 1
	for j in range(i, world.events.size()):
		var ev: Dictionary = world.events[j]
		var d: Dictionary = ev.data
		var hit := false
		match String(ev.kind):
			"raided":
				hit = String(d.get("from", "")) == place and not _ours(world, place, ev.who) and not bool(d.get("told", false))
			"far_band":
				hit = true
			"band_formed":
				var g = world.entities.get(int(d.get("group", -1)))
				hit = not bool(d.get("story", false)) and g != null and g.pos != null and _near(g.pos, home)
			"animals_came":
				hit = bool(defs.get_def("animals", String(d.get("animal", ""))).get("hostile", false)) \
						and _near(Vector2i(int(d.get("x", -9999)), int(d.get("y", -9999))), home)
		if hit:
			s.quiet = maxi(int(s.quiet), int(ev.t) + TROUBLE_QUIET_DAYS * Clock.DAY)
			s["trouble"] = int(s.get("trouble", 0)) + 1


static func _near(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) <= TROUBLE_NEAR and absi(a.y - b.y) <= TROUBLE_NEAR


## Whether any of these people is one of the place's storyteller bands (their raids are counted).
static func _ours(world, place: String, who: Array) -> bool:
	for on in state(world, place).get("on", []):
		for id in on.get("members", []):
			if who.has(int(id)):
				return true
	return false


# --- the hour: what was scheduled, petitions, bands under way ------------------------------------

## Once a game hour (Sim.step, live only).
static func hour(world, defs) -> void:
	if off or world.skipping:
		return
	Petitions.hour(world, defs)
	Trouble.hour(world, defs)   # 0.50: guards set for the night where a watch is kept
	Lazy.l(STRIKE).hour(world, defs)   # 0.67: and by day while a band is expected (systems/strike.gd)
	var h := Clock.hour(world.time)
	for p in world.map.places:
		var pid := String(p.id)
		if h == day_hour(world, pid):
			_place_day(world, defs, pid)   # 0.50: each place's day at its own hour
		var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
		if pe == null or not pe.ai.has("story"):
			continue
		var s: Dictionary = pe.ai.story
		var due := []
		var keep := []
		for it in s.get("next", []):
			if int(it.at) <= world.time:
				due.append(it)
			else:
				keep.append(it)
		if s.get("next", []).any(func(it): return String(it.do) in ["band", "enforcers", "pursuers"] and not it.has("seen")):
			_watch(world, defs, pid)   # 0.40: a watchtower at home sights a band a day out
		if not due.is_empty():
			s.next = keep
			for it in due:
				if world.time - int(it.at) > Clock.DAY:
					continue   # passed over (a skip, a long sleep at the wrong moment): let it go
				if not _run_due(world, defs, pid, it):
					s.next.append(_later(world, it))
		for on in s.get("on", []).duplicate():
			if bool(on.get("told", false)):
				_told_hour(world, defs, pid, on)
			else:
				_band_hour(world, defs, pid, on)
	Lazy.l(DEFEND).hour(world, defs)   # 0.69: a call waiting for the player, a call whose band is gone (systems/defend.gd)


## The next hour a petition can come (daylight, the player free of another).
static func _later(world, it: Dictionary) -> Dictionary:
	var out := it.duplicate(true)
	out["at"] = world.time + Clock.HOUR
	return out


## A scheduled thing comes due. False to try again in an hour.
static func _run_due(world, defs, place: String, it: Dictionary) -> bool:
	if String(it.do) in ["enforcers", "pursuers"]:   # a consequence comes whatever the budget; quiet after it all the same
		var s := state(world, place)
		s.quiet = maxi(int(s.quiet), world.time + CONSEQUENCE_QUIET_DAYS * Clock.DAY)
	var lived := _lived_in(world, place)
	match String(it.do):
		"petition":
			if not lived:
				return true
			return _present(world, defs, place, it.p.duplicate(true))
		"enforcers":
			if lived:
				var fp: Variant = _far(world, int(it.far))
				if fp != null and int(fp.people) > 0:
					_fire_greedy(world, defs, place, "greedy", {"far": int(it.far), "want": int(it.want), "enforce": 1})
			return true
		"pursuers":
			var f = world.entities.get(int(it.fid))
			if lived and f != null and f.alive and Places.home_id(world, f) == place:
				_fire_greedy(world, defs, place, "pursuers", {"fid": f.id})
			return true
		"gift":
			_gift(world, defs, it, place)
			return true
		"band":   # 0.40: a greedy band sighted from the watchtower a day ago arrives
			if lived and _active(world, place, ["greedy", "pursuers", "revenge"]).is_empty():
				var ex: Dictionary = it.get("extra", {}).duplicate(true)
				_fire_greedy(world, defs, place, String(it.get("kind", "greedy")), ex)
			return true
	return true


## A petition is put to the place's decider: the player (the petition sheet) or one of the
## place's own people, who answers at once by their lights (Trouble.choose). False to wait an
## hour (the player busy with another, or out of hours).
static func _present(world, defs, place: String, p: Dictionary) -> bool:
	p["place"] = place
	if not _petition_stands(world, p):
		return true
	var who = Trouble.decider(world, defs, place)
	if who == null:
		answered(world, defs, p, "lapse")
		return true
	if who.id == world.pc and not world.skipping:   # (in a skip the old character lives under the AI like anyone)
		var h := Clock.hour(world.time)
		if world.pc_entity().ai.has("petition") or h < 8 or h > 19:
			return false
		Petitions.arrive(world, defs, p)
		return true
	var choice := Trouble.choose(world, defs, place, p, who)
	var dd := {"place": place, "kind": String(p.kind), "choice": choice, "nm": String(p.get("nm", ""))}
	if Lazy.l("res://sim/systems/trip.gd").stands_in(world, place, who):   # 0.67: decided by the stand-in: word of it travels (News `decided`)
		var spe = Trouble.place_entity(world, place)
		dd["si"] = int(spe.ai.stand_in.get("by", -1))
	world.record("decided", [who.id], dd, Trouble._mine(world, place))
	if dd.has("si") and not world.skipping:
		Lazy.l("res://sim/systems/news.gd")._from_event(world, defs, world.events[-1])   # (now: the hour's news has read this hour's log already)
	answered(world, defs, p, choice)
	return true


# --- 0.40: the watchtower (systems/buildings.gd) ---------------------------------------------------

## Whether a place keeps a watch (a building with the `sight` effect there).
static func _tower(world, defs, place: String) -> bool:
	return place != "" and not Lazy.l("res://sim/systems/buildings.gd").at_home(world, defs, Places.area(world, place), "sight").is_empty()


## A greedy band: with a watchtower at home it is seen on the road first and camps a day
## later (`band` scheduled); without one it makes camp now, as before.
static func _sight_or_fire(world, defs, place: String, kind: String, extra := {}) -> bool:
	if not _tower(world, defs, place) or world.skipping:
		return _fire_greedy(world, defs, place, kind, extra)
	var Buildings = Lazy.l("res://sim/systems/buildings.gd")
	var lead: int = int(Buildings.warn_hours(world, defs, Places.area(world, place)))   # 0.72: the stone watchtower's 36 hours, the timber one's 24
	state(world, place).next.append({"do": "band", "at": world.time + lead * Clock.HOUR, "kind": kind, "extra": extra})
	Trouble.set_watch(world, defs, place)   # 0.50: they've seen them coming: a watch is kept
	_watch(world, defs, place)
	return true


## Bands on their way (a sighted greedy band, enforcers, pursuers) within a day of arriving:
## word from the watchtower, once each.
static func _watch(world, defs, place: String) -> void:
	if not _tower(world, defs, place):
		return
	var lead: int = int(Lazy.l("res://sim/systems/buildings.gd").warn_hours(world, defs, Places.area(world, place))) * Clock.HOUR   # 0.72: as far out as the best tower at home sees
	for it in state(world, place).next:
		if not String(it.do) in ["band", "enforcers", "pursuers"] or it.has("seen") or int(it.at) - world.time > lead:
			continue
		it["seen"] = 1
		var kind := String(it.get("kind", it.do)) if String(it.do) == "band" else String(it.do)
		var from := _coming_from(world, defs, place, it)   # 0.83.3 (playtest: "Watchtower warning 'a day out' should also state direction")
		var word := {"k": "sighted", "p": place, "t": world.time, "s": kind, "a": int(it.at) / Clock.HOUR}
		if from.x >= 0:
			word["x"] = from.x
			word["y"] = from.y
		_word(world, defs, word, place)


## 0.83.3: where a band sighted on its way to `place` is coming from, on this map (the towers that see
## it are this map's: only the live map's places keep a storyteller's hour, and Story.hour reads
## them): a far place's men by its gate (Far.gate_pos), anyone else from where they'll make camp
## (Groups.camp_spot by the place, the spot found_band will look for). (-1, -1) if there's none.
static func _coming_from(world, defs, place: String, it: Dictionary) -> Vector2i:
	var fid := int(it.get("far", it.get("extra", {}).get("far", -1)))
	var fp: Variant = _far(world, fid)
	if fp != null:
		return Lazy.l("res://sim/systems/far.gd").gate_pos(world, defs, String(fp.get("gate", "")))
	var area := Places.area(world, place)
	if area.size == Vector2i.ZERO:
		return Vector2i(-1, -1)
	return Groups.camp_spot(world, defs, area.get_center(), Vector2i(-1, -1))


## A band's demand still makes sense (they are still there; a fugitive still at home).
static func _petition_stands(world, p: Dictionary) -> bool:
	if p.has("on"):
		var on := _on(world, _place_of(world, p), int(p.on))
		if on.is_empty() or String(on.get("stage", "")) != "camped":
			return false
		if not bool(on.get("told", false)) and _alive_members(world, on).is_empty():
			return false
		if String(p.kind) == "pursuers":
			var f = world.entities.get(int(on.get("fid", -1)))
			return f != null and f.alive
	return true


## The place a petition is for (older petitions: the player's home).
static func _place_of(world, p: Dictionary) -> String:
	return String(p.get("place", "")) if String(p.get("place", "")) != "" else home_place(world)


# --- the answer (the player's: Petitions.answer / lapse; a decider's: _present) ---------------------

## What came of a petition. `choice` is an option's id, or "lapse" (counts as refusal).
static func answered(world, defs, p: Dictionary, choice: String) -> void:
	var place := _place_of(world, p)
	var area := Places.area(world, place) if place != "" else Rect2i()
	var kind := String(p.kind)
	var outcome := choice
	var who = Trouble.decider(world, defs, place) if place != "" else null
	var by: int = who.id if who != null else world.pc
	var mine := Trouble._mine(world, place)
	match kind:
		"greedy", "pursuers", "revenge":
			var on := _on(world, place, int(p.get("on", -1)))
			if on.is_empty():
				return
			if choice == "pay" and place != "":
				var to = null if bool(on.get("told", false)) else _receiver(world, on)
				var got := _hand_over(world, defs, area, int(on.want), to.inventory if to != null else null)
				on["paid"] = _worth_of(defs, got)
				on.stage = "leaving"
				outcome = "paid"
				var s := state(world, place)
				s["known"] = int(s.get("known", 0)) + roundi(float(on.paid) * float(_cfg(defs).paid_known))   # word that they pay
				world.record("paid_off", [by, to.id if to != null else -1], {"group": int(on.get("g", -1)), "worth": int(on.paid), "items": got,
						"far": int(on.get("far", -1)), "place": place, "kind": kind}, mine)
				if on.has("far"):
					var fp: Variant = _far(world, int(on.far))
					if fp != null:
						fp["regard"] = clampi(int(fp.get("regard", 0)) + 5, -60, 60)
				if on.has("foe"):
					Lazy.l("res://sim/systems/grudges.gd").foe_end(world, place, int(on.foe), "paid")
			elif choice == "hand_over":
				var f = world.entities.get(int(on.get("fid", -1)))
				on.stage = "leaving"
				outcome = "handed_over"
				if f != null and f.alive:
					for o in Places.members(world, place):
						if o.id != by and o.id != f.id:
							Social.shift(world, o.id, by, -HANDED_OVER)
					world.record("handed_over", [by, f.id], {"group": int(on.get("g", -1)), "place": place}, mine)
					Groups.forget(world, f)
			else:
				on.stage = "raid"
				outcome = "refused" if choice != "lapse" else "lapsed"
				on["refused_by"] = by
				Lazy.l(STRIKE).plan(world, defs, on)   # 0.67: by day or by night, by the leader's nature
				world.record("demand_refused", [by], {"group": int(on.get("g", -1)), "kind": kind, "lapsed": choice == "lapse", "place": place}, mine)
				Trouble.set_watch(world, defs, place)   # 0.50: they know it's coming: guards tonight
				Trouble.ask_help(world, defs, place, "band", int(on.get("n", 0)), int(on.get("g", -1)))
				Lazy.l(DEFEND).refused(world, defs, place, on)   # 0.69: its protector, allies and levy are called on (systems/defend.gd)
			_log_outcome(world, place, int(on.id), outcome)
			if kind == "greedy":
				Lazy.l(BANDS).answered(world, defs, on, outcome, by == world.pc)   # 0.77: the band remembers
		"tribute":
			var fp: Variant = _far(world, int(p.far))
			if choice == "pay" and place != "" and fp != null:
				var got := _hand_over(world, defs, area, int(p.want), null)
				_feed_far(world, defs, fp, got)
				fp["regard"] = clampi(int(fp.get("regard", 0)) + TRIBUTE_PAID, -60, 60)
				outcome = "paid"
				world.record("paid_tribute", [by], {"far": int(p.far), "name": String(fp.name), "worth": _worth_of(defs, got), "items": got, "place": place}, mine)
			else:
				outcome = "refused" if choice != "lapse" else "lapsed"
				if fp != null:
					fp["regard"] = clampi(int(fp.get("regard", 0)) - TRIBUTE_REFUSED, -60, 60)
					var s := state(world, place)
					var days: int = world.rng.randi_range(ENFORCE_DAYS[0], ENFORCE_DAYS[1])
					s.next.append({"do": "enforcers", "at": world.time + days * Clock.DAY, "far": int(p.far), "want": roundi(float(p.want) * ENFORCE_MULT)})
				world.record("tribute_refused", [by], {"far": int(p.far), "name": String(fp.name) if fp != null else "", "lapsed": choice == "lapse", "place": place}, mine)
			_log_outcome(world, place, int(p.get("log", -1)), outcome)
		"plea":
			var fp: Variant = _far(world, int(p.far))
			if (choice == "give" or choice == "little") and place != "" and fp != null:
				var want := float(p.food) * (1.0 if choice == "give" else 0.5)
				var got := _give_food(world, defs, area, want)
				_feed_far(world, defs, fp, got)
				fp["regard"] = clampi(int(fp.get("regard", 0)) + (PLEA_GAVE if choice == "give" else PLEA_LITTLE), -60, 60)
				outcome = "gave" if choice == "give" else "gave_little"
				world.record("plea_given", [by], {"far": int(p.far), "name": String(fp.name), "items": got, "little": choice == "little", "place": place}, mine)
				if choice == "give":
					var days: int = world.rng.randi_range(GIFT_DAYS[0], GIFT_DAYS[1])
					state(world, place).next.append({"do": "gift", "at": world.time + days * Clock.DAY, "far": int(p.far)})
			else:
				outcome = "refused" if choice != "lapse" else "lapsed"
				if fp != null:
					fp["regard"] = clampi(int(fp.get("regard", 0)) - PLEA_REFUSED, -60, 60)
				world.record("plea_refused", [by], {"far": int(p.far), "name": String(fp.name) if fp != null else "", "lapsed": choice == "lapse", "place": place}, mine)
			_log_outcome(world, place, int(p.get("log", -1)), outcome)
		"fugitive":
			if choice == "take_in" and place != "":
				var Chronicle = Lazy.l("res://sim/systems/chronicle.gd")
				var f = Chronicle._new_adult(world, defs, String(p.nm), int(p.born), place)
				f.ai["fugitive"] = 1
				Social.shift(world, f.id, by, 25.0)
				outcome = "took_in"
				world.record("took_in", [by, f.id], {"place": place}, mine)
				var days: int = world.rng.randi_range(PURSUIT_DAYS[0], PURSUIT_DAYS[1])
				state(world, place).next.append({"do": "pursuers", "at": world.time + days * Clock.DAY, "fid": f.id})
			else:
				outcome = "turned_away" if choice != "lapse" else "lapsed"
				world.record("turned_away", [by], {"name": String(p.nm), "lapsed": choice == "lapse", "place": place}, mine)
			_log_outcome(world, place, int(p.get("log", -1)), outcome)


# --- greedy bands, enforcers, pursuers and those come back for revenge ----------------------------

## Whether a place is under the player's eyes: their home, or anyone of it in the bubble. Only
## there does a band come as people; anywhere else it is told of (0.50: bands in the bubble
## cost the phone dear, and nobody would see them).
static func seen(world, place: String) -> bool:
	if world.skipping:
		return false
	if home_place(world) == place:
		return true
	for m in Places.members(world, place):
		if m.tier == 1:
			return true
	return false


## A band camps near a place with a demand: greedy ("greedy"; enforcers from a far place carry
## `far`), after a fugitive ("pursuers", `fid`) or back for revenge ("revenge", `foe`). Word
## now; the demand in the morning. As many as Trouble.band_size says (pursuers fewer; a band
## back for revenge as many as it has); armed as well as the place is.
static func _fire_greedy(world, defs, place: String, kind: String, extra: Dictionary) -> bool:
	if extra.has("rb"):
		return _band_comes(world, defs, place, extra)
	var n: int = Trouble.band_size(world, defs, place)
	if kind == "pursuers":
		n = maxi(int(_cfg(defs).band.least), roundi(n * PURSUIT_SHARE))
	if extra.has("n"):
		n = int(extra.n)
	var want: int = int(extra.get("want", Trouble.demand(world, defs, place)))
	var fp: Variant = _far(world, int(extra.get("far", -1)))
	var folk := String(extra.get("folk", Peoples.default_id(defs)))
	if fp != null:
		folk = Peoples.for_far(world, defs, fp)
	var spears: bool = Trouble.spears_against(world, defs, place)
	var armed: bool = int(Prosperity.of(world, defs, place).band) >= ARMED_FROM_BAND or extra.has("enforce") or spears or kind == "revenge" \
			or Threat.mult(world, defs, place) >= Threat.ARMED_MULT
	var s := state(world, place)
	s.n = int(s.n) + 1
	var on := {"id": int(s.n), "k": kind, "since": world.time, "stage": "camped", "want": want, "n": n, "place": place}
	for k in ["far", "fid", "enforce", "foe"]:
		if extra.has(k):
			on[k] = int(extra[k])
	var ncfg: Dictionary = defs.config.newcomers
	var area := Places.area(world, place)
	var lead_name := String(extra.get("lead", ""))
	var gname := ""
	var gid := -1
	var at := area.get_center()
	if seen(world, place):
		var party := _party(world, defs, place, kind, n, lead_name, folk, armed, spears, String(fp.name) if fp != null else "")
		if party.is_empty():
			s.n = int(s.n) - 1
			return false
		var g = _real_band(world, place, on, party)
		var lead = Groups.leader(world, g)
		lead_name = lead.name if lead != null else g.name
		gname = String(g.name)
		gid = g.id
		at = g.pos
		if extra.has("foe"):
			var Grudges = Lazy.l("res://sim/systems/grudges.gd")
			var foe: Dictionary = Grudges.foe_by_id(s, int(extra.foe))
			var t = world.entities.get(int(foe.get("at", -1)))
			if lead != null and t != null and t.alive:
				Grudges.hold(world, defs, lead, t, "came_back", float(foe.get("heat", 50)))
	else:
		# 0.50: told of, not seen: the band is numbers and a name (Trouble.clash decides its raid)
		if lead_name == "":
			lead_name = Peoples.name_for(world, defs, folk, ncfg.names)
		gname = "%s's band" % lead_name
		on["told"] = 1
		on["lead_name"] = lead_name
		on["nm"] = gname
		on["folk"] = folk
		on["spears"] = 1 if armed and spears else 0
		on["armed"] = 1 if armed else 0
		var off := Vector2i(world.rng.randi_range(-30, 30), world.rng.randi_range(-30, 30))
		at = area.get_center() + off
	s.on.append(on)
	_log(world, place, kind if not extra.has("enforce") else "enforcers", int(on.id), {"n": n, "want": want})
	Trouble.ask_help(world, defs, place, "band", n, gid, STAY_DAYS * 24)   # the mark: a village with a band camped against it
	# Word first: someone saw them make camp.
	var it := {"k": "pursuers" if kind == "pursuers" else "greedy", "p": place, "t": world.time, "a": gid, "nm": gname, "n": n,
			"x": at.x, "y": at.y}
	if kind == "pursuers":
		var f = world.entities.get(int(extra.get("fid", -1)))
		it["s"] = f.name if f != null else ""
	elif fp != null:
		it["s"] = String(fp.name)
	_word(world, defs, it, place)
	var pet := {"kind": kind, "from": int(on.get("lead", -1)), "nm": lead_name, "on": int(on.id),
			"want": want, "group": gname, "log": int(on.id), "n": n, "place": place}
	if kind == "pursuers":
		pet["fid"] = int(extra.fid)
	if extra.has("foe"):
		pet["foe"] = int(extra.foe)
	if fp != null:
		pet["far"] = int(fp.id)
		pet["far_name"] = String(fp.name)
	_schedule_petition(world, place, pet)
	return true


## 0.77: a band of the map's (systems/bands.gd) arrives to ask at `place`: its own people camp near
## it and the demand comes in the morning, as a storyteller's band's does (`on.rb`: the band's id,
## `str` its strength for Trouble.choose). Out of the player's sight by now, the head answers at once.
static func _band_comes(world, defs, place: String, extra: Dictionary) -> bool:
	var Bands = Lazy.l(BANDS)
	var g = Bands.band_by_id(world, int(extra.rb))
	if g == null:
		return false
	var want: int = int(extra.get("want", Trouble.demand(world, defs, place)))
	if not seen(world, place):
		Bands.state(g).erase("go")
		return Bands._resolve_now(world, defs, g, place, want)
	var party: Array = Bands.come(world, defs, g, place)
	if party.is_empty():
		return false
	var s := state(world, place)
	s.n = int(s.n) + 1
	var on := {"id": int(s.n), "k": "greedy", "since": world.time, "stage": "camped", "want": want, "n": party.size(), "place": place,
			"rb": int(g.id), "str": snappedf(Bands.strength(world, defs, party), 0.01)}
	_real_band(world, place, on, party)
	var lead = Groups.leader(world, g)
	var lead_name: String = lead.name if lead != null else String(g.name)
	s.on.append(on)
	_log(world, place, "greedy", int(on.id), {"n": party.size(), "want": want, "rb": int(g.id), "nm": String(g.name)})
	Trouble.ask_help(world, defs, place, "band", party.size(), g.id, STAY_DAYS * 24)
	_word(world, defs, {"k": "greedy", "p": place, "t": world.time, "a": g.id, "nm": String(g.name), "n": party.size(), "x": g.pos.x, "y": g.pos.y}, place)
	_schedule_petition(world, place, {"kind": "greedy", "from": int(on.get("lead", -1)), "nm": lead_name, "on": int(on.id),
			"want": want, "group": String(g.name), "log": int(on.id), "n": party.size(), "place": place, "rb": int(g.id), "str": float(on.str)})
	return true


## The band's people, camped (Groups.found_band) near `place`: [] if they couldn't camp (and are gone).
static func _party(world, defs, place: String, kind: String, n: int, lead_name: String, folk: String, armed: bool, spears: bool, far_name: String) -> Array:
	var ncfg: Dictionary = defs.config.newcomers
	var area := Places.area(world, place)
	var party := []
	for i in n:
		var born: int = world.time - world.rng.randi_range(int(ncfg.age_years[0]), int(ncfg.age_years[1]) + 10) * Clock.year_seconds(defs.config.calendar)
		var nm: String = lead_name if i == 0 and lead_name != "" else Peoples.name_for(world, defs, folk, ncfg.names)
		var e := _stranger(world, defs, nm, born, area.get_center(), folk, armed, "spear" if armed and spears and i % 2 == 0 else "club")
		e.ai["wandering"] = {"since": world.time, "from": place}   # (Groups camps them near where they "came from": here)
		if i == 0 and lead_name != "":
			e.attributes["strength"] = 12   # (the one who swore to come back)
		party.append(e)
	_hedge_mage(world, defs, place, party)   # 0.64: a band against casters brings one of its own
	var gextra := {"story": true, "kind": kind, "place": place}
	if far_name != "":
		gextra["far_name"] = far_name
	if not Groups.found_band(world, defs, party, gextra):
		for e in party:
			Groups.forget(world, e)
		return []
	return party


## The band `on` is these people: its group, members and leader.
static func _real_band(world, place: String, on: Dictionary, party: Array):
	var g = Groups.group_of(world, party[0])
	on["g"] = g.id
	on["members"] = party.map(func(e): return e.id)
	g.ai["story"] = int(on.id)
	g.ai["story_place"] = place
	var lead = Groups.leader(world, g)
	on["lead"] = lead.id if lead != null else -1
	return g


## 0.69 (systems/defend.gd): a band only told of becomes people at its camp, because someone came to
## stand with the place and is there to see it (the player said "I'll come" and came in time). Its
## number, name, leader's name, folk and arms are what was told; its stage and strike hour stand, so
## `_band_hour` takes it on from here and the fight is live. True if it is people now.
static func make_real(world, defs, place: String, on: Dictionary) -> bool:
	if not bool(on.get("told", false)) or world.skipping or not String(on.get("stage", "")) in ["camped", "raid"]:
		return false
	var fp: Variant = _far(world, int(on.get("far", -1)))
	var party := _party(world, defs, place, String(on.k), int(on.n), String(on.get("lead_name", "")),
			String(on.get("folk", Peoples.default_id(defs))), int(on.get("armed", 1)) == 1, int(on.get("spears", 0)) == 1,
			String(fp.name) if fp != null else "")
	if party.is_empty():
		return false
	var g = _real_band(world, place, on, party)
	on.erase("told")
	on["nm"] = String(g.name)
	var pe = Trouble.place_entity(world, place)
	if pe != null and pe.ai.has("trouble"):
		pe.ai.trouble["band"] = int(g.id)
	return true


## A foe of the place's comes back for what was done to them (Grudges' `foes`).
static func _fire_revenge(world, defs, place: String) -> bool:
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	var s := state(world, place)
	var foe: Dictionary = Grudges.foe_ready(world, defs, s)
	if foe.is_empty():
		return false
	foe["back"] = world.time + int(_cfg(defs).grudge.return_rest_days) * Clock.DAY
	var ex := {"foe": int(foe.id), "n": int(foe.n), "lead": String(foe.lead), "folk": String(foe.get("folk", "")),
			"want": roundi(float(Trouble.demand(world, defs, place)) * REVENGE_MULT)}
	if int(foe.get("far", -1)) >= 0:
		ex["far"] = int(foe.far)
	if String(ex.folk) == "":
		ex.erase("folk")
	return _sight_or_fire(world, defs, place, "revenge", ex)


## 0.66 (systems/sally.gd): a refused band's daylight hour. A sally against it is looked at (over
## when the fight is done); a band its people fought by day is judged (`Sally.band_broken`): beaten
## or scattered, it won't come tonight (`broken_by_day`); bloodied but holding, it still may. Where
## nobody sees it, a head who refused it may go out to it (`Sally.away`). True if it is done raiding.
const SALLY := "res://sim/systems/sally.gd"
const STRIKE := "res://sim/systems/strike.gd"   # 0.67: when a refused band strikes, and the watch while it's expected
const BANDS := "res://sim/systems/bands.gd"   # 0.77: the bands on the map come asking (systems/bands.gd)
const DEFEND := "res://sim/systems/defend.gd"   # 0.69: pact partners called to stand with a place a band comes for

static func _sally_hour(world, defs, place: String, on: Dictionary) -> bool:
	var Sally = Lazy.l(SALLY)
	var lead = world.entities.get(int(on.get("sally", -1)))
	if lead != null:
		Sally.check(world, defs, lead)
	if String(on.stage) != "raid":
		return true
	var broke: String = Sally.band_broken(world, on)
	if broke in ["beaten", "scattered"]:
		broken_by_day(world, defs, place, on, broke)
		return true
	if Clock.daylight(world.time, defs.config.calendar) > 0.0:
		Sally.away(world, defs, place, on)
	return String(on.stage) != "raid"


## A refused band beaten or scattered by day: it gives up the raid and goes (it remembers: a band
## that lost people is a foe, Grudges.foe_from at its end). `outcome` "beaten" or "scattered".
static func broken_by_day(world, defs, place: String, on: Dictionary, outcome: String) -> void:
	if not String(on.get("stage", "")) in ["raid", "camped"]:
		return
	on.stage = "leaving"
	on["took"] = 0
	on["raid_at"] = world.time
	on["broken"] = outcome
	_log_outcome(world, place, int(on.id), outcome, true)
	var s := state(world, place)
	s["known"] = roundi(float(s.get("known", 0)) * (1.0 - float(_cfg(defs).feared)))   # word that they fight
	for e in _alive_members(world, on):
		e.ai.erase("raid")
		e.hostile = false
	Trouble.all_clear(world, place)
	var g = world.entities.get(int(on.get("g", -1)))
	if g != null and String(on.get("k", "")) == "greedy":
		Lazy.l(BANDS).on_beaten(world, defs, g, place, true)   # 0.77: beaten by day (and they burn)


## A band of the storyteller's, each hour: the raid it was refused into, then leaving.
static func _band_hour(world, defs, place: String, on: Dictionary) -> void:
	if not on.has("g"):
		return
	var alive := _alive_members(world, on)
	var stage := String(on.stage)
	if alive.is_empty():
		_log_outcome(world, place, int(on.id), "beaten" if stage in ["raid", "raiding"] else "gone", true)
		_end_band(world, defs, place, on)
		return
	if world.time - int(on.since) > STAY_DAYS * Clock.DAY and stage != "leaving":
		on.stage = "leaving"
		stage = "leaving"
		_log_outcome(world, place, int(on.id), "moved_on", true)
	match stage:
		"raid":
			if _sally_hour(world, defs, place, on):
				return   # 0.66: beaten or scattered by day: no raid tonight (systems/sally.gd)
			if not _lived_in(world, place) or not Lazy.l(STRIKE).due(world, defs, on):
				return   # 0.67: when the leader means to strike, by day or by night (systems/strike.gd)
			var store = Places.fullest_store(world, defs, Places.area(world, place))
			if store == null:
				on.stage = "leaving"
				return
			Lazy.l(DEFEND).struck(world, defs, place, on)   # 0.69: who came to stand with them, and who broke their word
			for e in alive:
				if not e.in_break and not e.ai.has("raid"):
					Raids.start(world, defs, e, {"place": place, "store": store}, true)
			on.stage = "raiding"
			on["raid_at"] = world.time
		"raiding":
			for e in alive:
				if e.ai.has("raid"):
					return
			on.stage = "leaving"
			var took := false
			for i in range(world.events.size() - 1, -1, -1):
				var ev: Dictionary = world.events[i]
				if int(ev.t) < int(on.get("raid_at", 0)):
					break
				if ev.kind == "raided" and String(ev.data.get("from", "")) == place and not ev.who.is_empty() and on.members.has(int(ev.who[0])):
					took = true
					break
			on["took"] = 1 if took else 0
			_log_outcome(world, place, int(on.id), "raided" if took else "turned_back", true)
			if String(on.get("k", "")) == "greedy":
				Lazy.l(BANDS).raided(world, defs, on, took)   # 0.77: the band remembers (and burns: refused)
		"leaving":
			var pc = world.pc_entity()
			for e in alive:
				if not e.combat.is_empty() or (e.tier == 1 and pc.pos != null and e.pos != null and absi(e.pos.x - pc.pos.x) <= OUT_OF_SIGHT and absi(e.pos.y - pc.pos.y) <= OUT_OF_SIGHT):
					return   # not under the player's eyes: they go once nobody is watching
			_end_band(world, defs, place, on)


## The band goes: its people leave the world (what they carry leaves the ledger with them). One
## that was beaten off, or lost people, remembers it (Grudges.foe_from).
static func _end_band(world, defs, place: String, on: Dictionary) -> void:
	var g = world.entities.get(int(on.get("g", -1)))
	if Lazy.l(BANDS).end_of_demand(world, defs, place, on, g):   # 0.77: a band of the map's goes back to its life (one come as strangers may stay)
		_band_gone(world, defs, place, on)
		return
	var others := []   # 0.46: a band they joined since (theirs broke up over a skip): it goes on without them
	var alive := _alive_members(world, on)
	var lost: int = on.get("members", []).size() - alive.size()
	var lead = world.entities.get(int(on.get("lead", -1)))
	var lead_alive: bool = lead != null and lead.alive
	if not alive.is_empty() and not on.has("paid") and (lost > 0 or String(on.get("stage", "")) == "leaving" and int(on.get("took", 1)) == 0 and on.has("raid_at")):
		var hottest := 0.0
		var Grudges = Lazy.l("res://sim/systems/grudges.gd")
		for e in alive:
			for b in Social.bonds_of(world, e.id, "grudge"):
				if int(b.a) == e.id:
					hottest = maxf(hottest, float(b.state.get("heat", 0)))
		var nm: String = lead.name if lead_alive else alive[0].name
		Grudges.foe_from(world, defs, place, on, alive.size(), lost, nm, String(alive[0].people), hottest, not lead_alive and on.has("foe"))
	elif on.has("foe") and not lead_alive and lead != null:
		Lazy.l("res://sim/systems/grudges.gd").foe_end(world, place, int(on.foe), "slain")
	elif on.has("foe") and int(on.get("took", 0)) == 1:
		Lazy.l("res://sim/systems/grudges.gd").foe_end(world, place, int(on.foe), "took_it")   # they took their price out of the place
	for e in alive:
		var og = Groups.group_of(world, e)
		if og != null and og != g and not og in others:
			others.append(og)
		Groups.forget(world, e)
	if g != null and g.alive:
		Groups.disband(world, defs, g, "moved on")
	for og in others:
		if og.alive:
			Groups._membership(world, defs, og)   # (a new leader, or disbanded with nobody left)
	_band_gone(world, defs, place, on)


## The band's business at the place over: those out against it and those come to stand with the
## place go home; the place stands down.
static func _band_gone(world, defs, place: String, on: Dictionary) -> void:
	var out_lead = world.entities.get(int(on.get("sally", -1)))
	if out_lead != null and out_lead.ai.has("sally") and int(out_lead.ai.sally.get("on", -1)) == int(on.id):
		Lazy.l(SALLY).end(world, defs, out_lead, "gone")   # 0.66: the band gone, those out against it go home
	Lazy.l(DEFEND).band_over(world, defs, place, on)   # 0.69: those come to stand with them go home
	state(world, place).on.erase(on)
	Trouble.all_clear(world, place)


# --- 0.50: a band told of, not seen ---------------------------------------------------------------

## Each hour, live: a told band's refused raid comes when its leader means it to (0.67: mostly by
## day, systems/strike.gd); one paid off, or tired of waiting, goes.
static func _told_hour(world, defs, place: String, on: Dictionary) -> void:
	# 1.5 (told_band_seen; the designer, at a village as its band struck: "a whole bunch of them just instantly
	# dropped dead"): someone has come where they can see it, so the band is people at its camp from now on, and
	# its attack is a fight
	if seen(world, place) and make_real(world, defs, place, on):
		return
	var stage := String(on.stage)
	if world.time - int(on.since) > STAY_DAYS * Clock.DAY and stage == "camped":
		_log_outcome(world, place, int(on.id), "moved_on", true)
		stage = "leaving"
	match stage:
		"raid":
			if Clock.daylight(world.time, defs.config.calendar) > 0.0 and Lazy.l(SALLY).away(world, defs, place, on) and String(on.stage) == "leaving":
				_told_end(world, defs, place, on)   # 0.66: the head led them out by day and broke them
			elif String(on.stage) == "raid" and Lazy.l(STRIKE).due(world, defs, on):
				_told_raid(world, defs, place, on)   # 0.67: by day or by night (systems/strike.gd)
		"leaving":
			_told_end(world, defs, place, on)


## The day step's: the demand answered and any raid at once.
static func _told_day(world, defs, place: String, on: Dictionary) -> void:
	if String(on.stage) == "camped":
		var it := {"do": "petition", "at": world.time, "p": {"kind": String(on.k), "from": -1, "nm": String(on.get("lead_name", "")),
				"on": int(on.id), "want": int(on.want), "group": String(on.get("nm", "")), "log": int(on.id), "n": int(on.n), "place": place}}
		for k in ["fid", "far", "foe"]:
			if on.has(k):
				it.p[k] = int(on[k])
		for x in state(world, place).next.duplicate():
			if String(x.do) == "petition" and int(x.p.get("on", -1)) == int(on.id):
				state(world, place).next.erase(x)
		_run_due(world, defs, place, it)
	if String(on.stage) == "raid":
		Lazy.l(SALLY).away(world, defs, place, on)   # 0.66: a bold head may go out to them by day first
	if String(on.stage) == "raid":
		_told_raid(world, defs, place, on)   # (and gone)
	elif String(on.stage) in ["leaving", "camped"]:
		_told_end(world, defs, place, on)


## A told band's raid: a clash at the stores by the numbers, then off with what they took.
static func _told_raid(world, defs, place: String, on: Dictionary) -> void:
	Lazy.l(DEFEND).struck(world, defs, place, on)   # 0.69: who came to stand with them (Trouble.clash counts them), who broke their word
	var rows := []
	var n: int = int(on.n)
	for i in n:
		var w := Trouble.RAIDER_WORTH + (0.4 if int(on.get("spears", 0)) == 1 and i % 2 == 0 else 0.0) - (0.3 if int(on.get("armed", 1)) == 0 else 0.0)
		rows.append({"worth": w, "e": null, "nm": String(on.get("lead_name", "")) if i == 0 else ""})
	var res := Trouble.clash(world, defs, place, rows, {"warned": true, "by": String(on.get("nm", "")),
			"day": not world.skipping and Clock.daylight(world.time, defs.config.calendar) > 0.0})
	var alive := 0
	for r in rows:
		if not r.has("dead"):
			alive += 1
	var mine := Trouble._mine(world, place)
	if not bool(res.held) and alive > 0:
		var c: Dictionary = _cfg(defs).clash
		var worth := minf(Trouble.goods(world, defs, place) * float(c.take_most), alive * float(c.take_per_raider))
		var got := Trouble.plunder(world, defs, place, worth, null)
		if not got.is_empty():
			world.record("raided", [], {"place": "", "from": place, "taken": got, "band": n, "told": true, "nm": String(on.get("nm", ""))}, mine)
		on["took"] = 1
		_log_outcome(world, place, int(on.id), "raided", true)
	else:
		on["took"] = 0
		_log_outcome(world, place, int(on.id), "beaten" if alive < n else "turned_back", true)
		var s := state(world, place)
		s["known"] = roundi(float(s.get("known", 0)) * (1.0 - float(_cfg(defs).feared)))   # word that they fight
	on["alive"] = alive
	on["raid_at"] = world.time
	on["lead_dead"] = 1 if rows[0].has("dead") else 0
	on.stage = "leaving"
	_told_end(world, defs, place, on)


static func _told_end(world, defs, place: String, on: Dictionary) -> void:
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	var alive: int = int(on.get("alive", on.n))
	var lost: int = int(on.n) - alive
	if on.has("raid_at") and not on.has("paid") and alive > 0 and (lost > 0 or int(on.get("took", 1)) == 0) and int(on.get("lead_dead", 0)) == 0:
		Grudges.foe_from(world, defs, place, on, alive, lost, String(on.get("lead_name", "")), String(on.get("folk", "")), 0.0, false)
	elif on.has("foe") and int(on.get("lead_dead", 0)) == 1:
		Grudges.foe_end(world, place, int(on.foe), "slain")
	elif on.has("foe") and int(on.get("took", 0)) == 1:
		Grudges.foe_end(world, place, int(on.foe), "took_it")   # they took their price out of the place
	Lazy.l(DEFEND).band_over(world, defs, place, on)   # 0.69: those come to stand with them go home
	state(world, place).on.erase(on)
	Trouble.all_clear(world, place)


static func _alive_members(world, on: Dictionary) -> Array:
	var out := []
	for id in on.get("members", []):
		var e = world.entities.get(int(id))
		if e != null and e.alive:
			out.append(e)
	return out


## Who takes what the band is paid: the leader, else any of them.
static func _receiver(world, on: Dictionary):
	var g = world.entities.get(int(on.get("g", -1)))
	var lead = Groups.leader(world, g) if g != null and g.alive else null
	if lead != null and lead.alive:
		return lead
	var alive := _alive_members(world, on)
	return alive[0] if not alive.is_empty() else null


## Someone from beyond the map (a band's people): the newcomer's kit (a club if `armed`), not hungry.
## 0.64 (trouble that keeps pace; Trouble.casters_against): against a place whose people throw bolts
## or ward, the band's second knows magic (2) and a firebolt, and a ward; against one that can
## unweave, an unweaving too. They fight by the Magic method. The price of knowing them is theirs,
## as anyone's (the modifiers), with nothing in the history: strangers' learning isn't told.
const HEDGE_MAGIC := 2.0
static func _hedge_mage(world, defs, place: String, party: Array) -> void:
	if party.size() < 2 or not defs.has("skills", "magic"):
		return
	var want: Dictionary = Trouble.casters_against(world, defs, place)
	if not want.has("bolt"):
		return
	var e = party[1]
	e.skills["magic"] = maxf(float(e.skills.get("magic", 0.0)), HEDGE_MAGIC + (1.0 if want.has("unweave") else 0.0))
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	for sp in ["firebolt", "ward"] + (["unweave"] if want.has("unweave") else []):
		if defs.has("spells", sp) and not e.spells.has(sp):
			e.spells.append(sp)
			for part in Magic.learn_parts(defs, sp):
				e.modifiers.append({"need": part.need, "rate_mult": float(part.rate_mult), "source": "spell:" + sp})
	e.spells.sort()
	e.stance = {"intent": "aggressive", "method": "magic"}


static func _stranger(world, defs, name: String, born: int, at: Vector2i, folk: String, armed: bool, weapon := "club") -> Entity:
	var cfg: Dictionary = defs.config.newcomers
	var e := Entity.new()
	e.id = world.new_id()
	e.kind = "person"
	e.name = name
	e.born = born
	e.colour = cfg.get("colour", "")
	e.tier = 2
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	for sk in cfg.get("skills", {}):
		e.skills[sk] = float(cfg.skills[sk])
	if defs.has("skills", "melee"):
		e.skills["melee"] = maxf(float(e.skills.get("melee", 0.0)), 2.0)   # they came to fight if they must
	for st in cfg.get("kit", []):
		Inventory.add(e.inventory, String(st.item), int(st.qty))
		world.ledger_change(String(st.item), int(st.qty))
	Lazy.l("res://sim/systems/newcomer.gd").dress_for_season(world, defs, e)   # 0.45: strangers in the cold come with a cloak
	var w := weapon if defs.has("items", weapon) else "club"   # 0.46: a spear, against a strong home
	if armed and defs.has("items", w):
		Inventory.add(e.inventory, w, 1)
		world.ledger_change(w, 1)
	Peoples.become(defs, e, folk if folk != "" else Peoples.default_id(defs))
	e.pos = at
	world.add(e)
	return e


# --- tribute ------------------------------------------------------------------------------------

## The far place that sends a reeve: the most people, not hungry, big enough. Null if none.
static func _tribute_place(world) -> Variant:
	var best: Variant = null
	for p in world.far.get("places", []):
		if int(p.people) >= TRIBUTE_PEOPLE and int(p.hungry) == 0 and String(p.cond) == "":
			if best == null or int(p.people) > int(best.people):
				best = p
	return best


static func _fire_tribute(world, defs, place: String) -> bool:
	var fp: Variant = _tribute_place(world)
	if fp == null:
		return false
	var want: int = maxi(TRIBUTE_LEAST, roundi(Trouble.store_goods(world, defs, place) * TRIBUTE_SHARE))
	var reeve := Peoples.name_for(world, defs, Peoples.for_far(world, defs, fp), defs.config.newcomers.names, [], Lazy.l("res://sim/systems/tongues.gd").of_far(defs, fp))
	var id := _log(world, place, "tribute", -1, {"far": int(fp.id), "want": want})
	_word(world, defs, {"k": "tribute", "p": "far:%d" % int(fp.id), "t": world.time, "nm": String(fp.name), "s": String(fp.gate)}, place)
	_schedule_petition(world, place, {"kind": "tribute", "from": -1, "nm": reeve, "far": int(fp.id), "far_name": String(fp.name), "want": want, "log": id})
	return true


# --- a grain plea ------------------------------------------------------------------------------

## A far place in a hard season that hasn't pleaded to this place lately (most people first).
static func _plea_place(world, place: String) -> Variant:
	var s := state(world, place)
	var best: Variant = null
	for p in world.far.get("places", []):
		if int(p.people) <= 0 or (String(p.cond) == "" and int(p.hungry) == 0):
			continue
		if world.time - int(s.last.get("plea:%d" % int(p.id), -1000000000)) < PLEA_PLACE_REST * Clock.DAY:
			continue
		if best == null or int(p.people) > int(best.people):
			best = p
	return best


## Nutrition a plea asks of a place this well off.
static func _plea_food(world, defs, place: String) -> float:
	return Raids.per_day_food(defs) * float(PLEA_DAYS + PLEA_PER_BAND * int(Prosperity.of(world, defs, place).band))


static func _fire_plea(world, defs, place: String) -> bool:
	var fp: Variant = _plea_place(world, place)
	if fp == null:
		return false
	var food := _plea_food(world, defs, place)
	var nm := Peoples.name_for(world, defs, Peoples.for_far(world, defs, fp), defs.config.newcomers.names, [], Lazy.l("res://sim/systems/tongues.gd").of_far(defs, fp))
	state(world, place).last["plea:%d" % int(fp.id)] = world.time
	var id := _log(world, place, "plea", -1, {"far": int(fp.id), "food": roundi(food)})
	_word(world, defs, {"k": "plea", "p": "far:%d" % int(fp.id), "t": world.time, "nm": String(fp.name), "s": String(fp.gate)}, place)
	_schedule_petition(world, place, {"kind": "plea", "from": -1, "nm": nm, "far": int(fp.id), "far_name": String(fp.name), "food": roundi(food),
			"cond": String(fp.cond), "log": id})
	return true


## A far place that was given food remembers: a parcel of what it makes, some days later.
static func _gift(world, defs, it: Dictionary, place: String) -> void:
	var fp: Variant = _far(world, int(it.far))
	if fp == null or int(fp.people) <= 0 or place == "" or not _lived_in(world, place):
		return
	var makes: Array = defs.config.far.kinds.get(String(fp.kind), {}).get("makes", [])
	var area := Places.area(world, place)
	var to = Trouble.decider(world, defs, place)
	var got := {}
	for m in makes:
		var item := String(m.item)
		var n: int = maxi(1, int(m.qty) / 5)
		var store = Places.store_for(world, defs, to, area, item) if to != null else null
		if store == null or not defs.has("items", item):
			continue
		Inventory.add(store.storage, item, n)
		world.ledger_change(item, n)
		got[item] = n
		break
	if not got.is_empty():
		world.record("gift_came", [to.id], {"far": int(fp.id), "name": String(fp.name), "items": got, "place": place}, Trouble._mine(world, place))


# --- a fugitive -----------------------------------------------------------------------------------

static func _fire_fugitive(world, defs, place: String) -> bool:
	var ncfg: Dictionary = defs.config.newcomers
	var born: int = world.time - world.rng.randi_range(int(ncfg.age_years[0]), int(ncfg.age_years[1])) * Clock.year_seconds(defs.config.calendar)
	var nm := Peoples.name_for(world, defs, Peoples.default_id(defs), ncfg.names)
	var id := _log(world, place, "fugitive", -1, {})
	var pet := {"kind": "fugitive", "from": -1, "nm": nm, "born": born, "log": id, "place": place}
	var h := Clock.hour(world.time)
	if world.skipping or (h >= 8 and h <= 19 and not world.pc_entity().ai.has("petition")):
		_present(world, defs, place, pet)
	else:
		_schedule_petition(world, place, pet)
	return true


# --- an outbreak ------------------------------------------------------------------------------------

## The contagious sickness and the neighbour it would start at: [disease, place id] or [].
static func _outbreak_at(world, defs, home: String) -> Array:
	var disease := ""
	for id in defs.listed("diseases"):   # (0.50: the data's first that passes on, the fever, as before cough and the flux were added)
		if bool(defs.get_def("diseases", id).get("contagious", false)):
			disease = id
			break
	if disease == "":
		return []
	var harea := Places.area(world, home)
	var hc: Vector2i = harea.position + harea.size / 2
	var best := ""
	var best_d := 1 << 30
	for p in world.map.places:
		var pid := String(p.id)
		if pid == home:
			continue
		var open := 0
		var ill := false
		for e in Places.members(world, pid):   # (0.50: the roster, not a scan of the living per place)
			if Disease.has(e, disease):
				ill = true
			elif not Disease.immune(e, disease) and not e.ai.has("undead"):
				open += 1
		if ill or open < 2:
			continue
		var c: Vector2i = p.area.position + p.area.size / 2
		var d := (c - hc).length_squared()
		if d < best_d:
			best_d = d
			best = pid
	return [] if best == "" else [disease, best]


static func _fire_outbreak(world, defs, place: String) -> bool:
	var at := _outbreak_at(world, defs, place)
	if at.is_empty():
		return false
	var disease: String = at[0]
	var pid: String = at[1]
	var open := Raids.members(world, pid).filter(func(e): return not Disease.immune(e, disease) and not e.ai.has("undead") and e.id != world.pc)
	if open.is_empty():
		return false
	var e = open[world.rng.randi_range(0, open.size() - 1)]
	Disease.fall_ill(world, defs, e, disease)
	var s := state(world, place)
	s.n = int(s.n) + 1
	s.on.append({"id": int(s.n), "k": "outbreak", "since": world.time, "place": pid, "disease": disease, "first": e.id})
	_log(world, place, "outbreak", int(s.n), {"place": pid, "who": e.id})
	var it := {"k": "outbreak", "p": pid, "t": world.time, "a": e.id, "nm": e.name, "s": disease}
	for o in Raids.members(world, pid):
		News.learn(world, o, it)
	_word(world, defs, it, place)
	return true


## Daily: an outbreak's course is told once it has run (how many fell ill, how many died).
static func _follow_up(world, defs, s: Dictionary) -> void:
	for on in s.get("on", []).duplicate():
		if String(on.get("k", "")) != "outbreak" or world.time - int(on.since) < OUTBREAK_DAYS * Clock.DAY:
			continue
		var ill := 0
		var died := 0
		var disease := String(on.disease)
		for ev in world.events:
			if int(ev.t) < int(on.since):
				continue
			if ev.kind == "fell_ill" and String(ev.data.get("disease", "")) == disease:
				ill += 1
			elif ev.kind == "died" and String(ev.data.get("cause", "")) == disease:
				died += 1
		for row in s.get("log", []):
			if int(row.id) == int(on.id) and String(row.get("o", "")) == "":
				row["o"] = "%d ill, %d died" % [ill, died]
		world.record("outbreak_over", [], {"place": String(on.place), "disease": disease, "ill": ill, "died": died}, true)
		s.on.erase(on)


# --- goods -----------------------------------------------------------------------------------------

## Goods worth `want` (plentiful worth) from the stores in `area`: coin first, then food by
## worth, then the rest by worth; never seed. Into `to` (a pack: a move) or out of the world
## (null: through the ledger). {item: qty} of what went; {} if the stores can't make it up.
static func _hand_over(world, defs, area: Rect2i, want: int, to) -> Dictionary:
	var plan := goods_for(world, defs, area, want)
	if plan.is_empty():
		return {}
	for row in plan:
		var store: Dictionary = row[0]
		var got := Inventory.take(store.storage, String(row[1]), int(row[2]))
		if to != null:
			Inventory.give(to, String(row[1]), got)
		else:
			world.ledger_change(String(row[1]), -int(got.qty))
	var out := {}
	for row in plan:
		out[String(row[1])] = int(out.get(String(row[1]), 0)) + int(row[2])
	return out


## What `_hand_over` would take: [[store, item, qty], ...], or [] if it can't be made up.
static func goods_for(world, defs, area: Rect2i, want: int) -> Array:
	var rows := []
	for st in Places.stores(world, defs, area):
		for sk in st.storage:
			var item := String(sk.item)
			var d: Dictionary = defs.get_def("items", item)
			if "seed" in d.get("tags", []) or item.ends_with("_seed") or int(sk.qty) <= 0:
				continue
			var w := Prosperity.worth(defs, item)
			if w < 1.0:
				continue
			var coin: bool = "coin" in d.get("tags", [])
			var food: bool = float(d.get("properties", {}).get("nutrition", 0.0)) > 0.0
			rows.append([0 if coin else (1 if food else 2), -w, item, st, int(sk.qty)])
	rows.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else (a[1] < b[1] if a[1] != b[1] else (a[2] < b[2] if a[2] != b[2] else int(a[3].id) < int(b[3].id))))
	var left := float(want)
	var plan := []
	for r in rows:
		if left <= 0.0:
			break
		var w: float = -float(r[1])
		var n: int = mini(int(r[4]), int(ceil(left / w)))
		plan.append([r[3], r[2], n])
		left -= n * w
	return [] if left > 0.0 else plan


## Food (nutrition `want`) out of the stores in `area`, the most plentiful first. {item: qty}.
static func _give_food(world, defs, area: Rect2i, want: float) -> Dictionary:
	var totals := {}
	for st in Places.stores(world, defs, area):
		for sk in st.storage:
			var per := float(defs.get_def("items", String(sk.item)).get("properties", {}).get("nutrition", 0.0))
			if per > 0.0:
				totals[String(sk.item)] = float(totals.get(String(sk.item), 0.0)) + per * int(sk.qty)
	var items := totals.keys()
	items.sort_custom(func(a, b): return totals[a] > totals[b] if totals[a] != totals[b] else String(a) < String(b))
	var got := {}
	var left := want
	for item in items:
		if left <= 0.0:
			break
		var per := float(defs.get_def("items", item).properties.nutrition)
		for st in Places.stores(world, defs, area):
			if left <= 0.0:
				break
			var n := mini(Inventory.count(st.storage, item), int(ceil(left / per)))
			if n <= 0:
				continue
			var t := Inventory.take(st.storage, item, n)
			world.ledger_change(item, -int(t.qty))
			got[item] = int(got.get(item, 0)) + int(t.qty)
			left -= int(t.qty) * per
	return got


## Food given to a far place fills its store (hundredths of a person-day).
static func _feed_far(world, defs, fp: Dictionary, got: Dictionary) -> void:
	var n := 0.0
	for item in got:
		n += float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0)) * int(got[item])
	fp["food"] = int(fp.food) + roundi(n / Raids.per_day_food(defs) * 100.0)
	# 0.85 (the coin sink): dues paid in coin go into that place's purse, which its traders spend
	# back onto the map (Far.purse), not out of the world
	var Far = Lazy.l("res://sim/systems/far.gd")
	var coin: String = Far._coin(defs)
	if coin != "" and int(got.get(coin, 0)) > 0:
		fp["coin"] = mini(Far.PURSE_MOST, Far.purse(defs, fp) + int(got[coin]))


static func _worth_of(defs, got: Dictionary) -> int:
	var w := 0.0
	for item in got:
		w += Prosperity.worth(defs, item) * int(got[item])
	return roundi(w)


static func _food_days(world, defs, place: String) -> float:
	return float(Places.food_days(world, defs, place, Raids.per_day_food(defs)).days)


# --- word, scheduling, the log ------------------------------------------------------------------

## Word of it: the place's own people learn it, and the player hears it from one of them (or the
## nearest soul who isn't hostile) when they live there or are near (WORD_NEAR); elsewhere it
## reaches them as news travels.
static func _word(world, defs, it: Dictionary, place: String) -> void:
	world._defs = defs
	var pc = world.pc_entity()
	var teller = null
	for e in Places.members(world, place):
		if e.id != pc.id and not e.ai.has("undead") and not e.ai.has("fugitive"):
			News.learn(world, e, it)
			if teller == null:
				teller = e
	var area := Places.area(world, place)
	var near: bool = Places.home_id(world, pc) == place or (pc.pos != null and absi(pc.pos.x - area.get_center().x) <= WORD_NEAR \
			and absi(pc.pos.y - area.get_center().y) <= WORD_NEAR)
	if not near or not pc.alive:
		return
	if teller == null and pc.pos != null:
		var best := 1 << 30
		for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
			if e.kind != "person" or not e.alive or e.id == pc.id or e.hostile or e.pos == null or Groups.group_of(world, e) != null:
				continue
			var d: int = (e.pos - pc.pos).length_squared()
			if d < best:
				best = d
				teller = e
	if teller == null:
		return
	News.learn(world, teller, it)
	News.learn(world, pc, it, teller.id)


## A petition for the next morning (PETITION_HOUR), at least a few hours off.
static func _schedule_petition(world, place: String, p: Dictionary) -> void:
	p["place"] = place
	var at: int = Clock.day(world.time) * Clock.DAY + PETITION_HOUR * Clock.HOUR
	if at < world.time + 6 * Clock.HOUR:
		at += Clock.DAY
	state(world, place).next.append({"do": "petition", "at": at, "p": p})


static func _log(world, place: String, kind: String, id: int, data: Dictionary) -> int:
	var s := state(world, place)
	if id < 0:
		s.n = int(s.n) + 1
		id = int(s.n)
	var row := {"id": id, "k": kind, "t": world.time, "o": ""}
	row.merge(data)
	s.log.append(row)
	while s.log.size() > LOG_MOST:
		s.log.pop_front()
	world.record("story", [], {"kind": kind, "id": id, "place": place})
	return id


static func _log_entry(world, place: String, id: int) -> Dictionary:
	for row in state(world, place).get("log", []):
		if int(row.id) == id:
			return row
	return {}


## What came of it. `then`: a band's later news after the answer ("refused, raided"); the
## first outcome is kept otherwise.
static func _log_outcome(world, place: String, id: int, outcome: String, then := false) -> void:
	var row := _log_entry(world, place, id)
	if row.is_empty():
		return
	if String(row.get("o", "")) == "":
		row["o"] = outcome
	elif then and not String(row.o).contains(","):
		row["o"] = "%s, %s" % [String(row.o), outcome]


static func _on(world, place: String, id: int) -> Dictionary:
	for on in state(world, place).get("on", []):
		if int(on.id) == id:
			return on
	return {}


## Bands or outbreaks under way at a place, of these kinds.
static func _active(world, place: String, kinds: Array) -> Array:
	return state(world, place).get("on", []).filter(func(on): return String(on.k) in kinds)


## A petition of this kind for this place waiting for the player or scheduled.
static func _pending(world, place: String, kind: String) -> bool:
	var pc = world.pc_entity()
	if pc != null:
		var pp: Dictionary = pc.ai.get("petition", {})
		if String(pp.get("kind", "")) == kind and _place_of(world, pp) == place:
			return true
	for it in state(world, place).get("next", []):
		if String(it.do) == "petition" and String(it.p.kind) == kind:
			return true
	return false


static func _scheduled(world, place: String, what: String) -> Array:
	return state(world, place).get("next", []).filter(func(it): return String(it.do) == what)


static func _far(world, id: int) -> Variant:
	if id < 0:
		return null
	for p in world.far.get("places", []):
		if int(p.id) == id:
			return p
	return null


## 0.64 (playtest: "when a band turns up... they go 'gimme money' and i say no... is there a way
## for me to lead my villagers out and attack them preemptively?"): whether `target` is one of a
## band whose demand on `attacker`'s home was refused (it is coming tonight, or raiding now).
## Striking first at such a band is not an unprovoked assault (Combat.unprovoked).
static func refused_band_member(world, attacker, target) -> bool:
	if attacker == null or target == null:
		return false
	var home := Places.home_id(world, attacker)
	if home == "":
		return false
	var pe = world.entities.get(int(world.place_ids.get(home, -1)))
	if pe == null or not pe.ai.has("story"):
		return false
	for on in pe.ai.story.get("on", []):
		if _still_a_foe(on) and on.get("members", []).has(int(target.id)):
			return true
	var Defend = Lazy.l(DEFEND)   # 0.69: a band coming for a place whose call the attacker's home answered
	for c in Defend.calls(world):
		if String(c.d) == home and String(c.ans) in ["send", "come"]:
			var on := _on(world, String(c.p), int(c.on))
			if _still_a_foe(on, false) and on.get("members", []).has(int(target.id)):
				return true
	return false


## A refused band is a foe of the place while it means to strike (stage raid or raiding), and, 0.72.2
## (the playtest: three of a band the household had just scattered, left standing by its camp, were
## picked off one at a time, each read as an unprovoked assault and the player's household thinking
## less of her for it), while it is leaving beaten or scattered by day (`broken`) and its people are still about.
static func _still_a_foe(on: Dictionary, refused := true) -> bool:
	var stage := String(on.get("stage", ""))
	if refused and not on.has("refused_by"):
		return false
	return stage in ["raid", "raiding"] or (stage == "leaving" and on.has("broken"))


## 0.72.2: e is one of a storyteller's band refused at a place and still meaning to strike (stage raid or
## raiding): committed to taking it by force. Whoever it fights, it fights as the side that came to
## attack (Formations.attacking: an attacking formation, never a wall to wait behind, and its frame goes
## to the foe), wherever the fight finds them: a sally at their camp too.
static func committed(world, e) -> bool:
	if e == null or e.kind != "person":
		return false
	var g = Groups.group_of(world, e)
	if g == null or not g.ai.has("story"):
		return false
	var on := _on(world, String(g.ai.get("story_place", "")), int(g.ai.story))
	return on.has("refused_by") and String(on.get("stage", "")) in ["raid", "raiding"]
