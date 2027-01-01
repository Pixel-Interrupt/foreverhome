extends RefCounted
## Sleep: lying down (or collapsing), and waking when rested, after max_sleep_hours, or
## when another need turns deadly (unless they collapsed and haven't slept off the worst).

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Weather := preload("res://sim/systems/weather.gd")

## After collapsing, sleep lasts at least until rest is back to this.
const COLLAPSE_RECOVERY := 30.0

## 0.74 (the phone's log: "PERF frame 4930 ms ... ai Yara sleep ... act 4809": the player in a break,
## their AI lay them down, and the `sleep` command ran the whole night inside that minute, in one
## frame): while a bubble minute acts (Sim.Minute's part 2) `owing` is set, and the player's AI
## sleep leaves the night owed (`owed`: the time it runs to, Commands.night_limit) instead of running
## it; the minute then runs it a slice a part (part 4: Commands.rest_some) before the rest of the
## acting part (AI.tick_tail, part 5), so the world goes through the very same steps in the very
## same order. `in_parts` false (tools only) runs it in one go, as before.
static var owing := false
static var owed := -1
static var in_parts := true


## A need whose stage forces sleep (rest at its last stage) puts the person to sleep where
## they stand.
static func collapse_if_spent(world, defs, e) -> void:
	if e.action != null and e.action.type == "sleep":
		return
	for id in defs.ids("needs"):
		if Needs.stage_of(defs, e, id).get("effects", {}).get("forced_sleep", false):
			start(world, e, true)
			return


## 1.3 (sleep_until_morning; a newcomer's playtest: "slept at 18:47, woke 00:47 fully rested in the
## dark; no 'until morning'"): the first light after `t` (the season's sunrise, config
## calendar.daylight), as game seconds. A sleep with `morning` on its action doesn't end rested before
## it (maybe_wake); max_sleep_hours and a need turning deadly still wake them. Ties and cost: needs
## (rest; the night is still a night's rest); one sum when the sleep begins.
static func next_morning(defs, t: int) -> int:
	var cal: Dictionary = defs.config.calendar
	var day0: int = t - t % Clock.DAY
	for k in 3:
		var d: int = day0 + k * Clock.DAY
		var at: int = d + int(float(Clock.daylight_hours(d, cal)[0]) * Clock.HOUR)
		if at > t:
			return at
	return t + Clock.DAY


static func start(world, e, forced: bool) -> void:
	e.action = {"type": "sleep", "since": world.time, "forced": forced}
	world.record("collapsed" if forced else "fell_asleep", [e.id], {})
	if e.bed == null and e.pos != null and world._defs != null and world.structure_at(e.pos) != null:
		Lazy.l("res://sim/systems/hospitality.gd").slept(world, world._defs, e, e.pos)   # 0.45: a guest's night under a roof left open


## 0.80 (designer: "drop on the spot"): someone who collapsed and hasn't yet slept rest back to
## COLLAPSE_RECOVERY is out cold: nothing wakes them (the fight around them, a blow, a shout, a
## hand on the shoulder), as thirst and cold don't (maybe_wake's `spent`). In a fight they lie
## where they fell and take no turns (Combat.tick), still there to be struck and covered.
static func out_cold(defs, e) -> bool:
	if e == null or e.action == null or e.action.type != "sleep" or not e.action.get("forced", false):
		return false
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).change.driver == "awake" and float(e.needs.get(id, 100.0)) < COLLAPSE_RECOVERY:
			return true
	return false


## Sleep ends when rested, after max_sleep_hours, or when another need turns deadly
## (you wake shivering, or parched).
static func maybe_wake(world, defs, e) -> void:
	var reason := ""
	# Someone who collapsed can't be woken by thirst or cold until they've slept off the worst.
	var spent := false
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if d.change.driver == "awake" and e.action.get("forced", false) and e.needs[id] < COLLAPSE_RECOVERY:
			spent = true
	var slept: int = world.time - int(e.action.since)
	var nap: bool = e.action.has("until")   # 0.31+: a nap ends at its time, or when rested, whichever first
	if nap and world.time >= int(e.action.until):
		reason = "nap"
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if d.change.driver == "awake":
			if e.needs[id] >= 100.0 and (nap or slept >= int(float(defs.config.person.get("min_sleep_hours", 0.0)) * Clock.HOUR)) and world.time >= int(e.action.get("morning", 0)):
				reason = "rested"
		elif not spent and Needs.stage(d, e.needs[id]).get("effects", {}).has("kills_after_hours"):
			reason = id
			break
	if reason == "" and world.time - int(e.action.since) >= defs.config.person.max_sleep_hours * Clock.HOUR:
		reason = "slept_long"
	if reason != "":
		var data := {"reason": reason, "slept": world.time - int(e.action.since)}
		if defs.has("needs", reason):
			data["stage"] = Needs.stage_of(defs, e, reason).get("id", "")
		world.record("woke", [e.id], data)
		if e.id == world.pc and not nap and reason in ["rested", "slept_long"]:
			Lazy.l("res://sim/systems/omens.gd").dream(world, defs, e, int(data.slept))   # 0.76: now and then, a dream of the aim's road
			Lazy.l("res://sim/systems/strikeout.gd").woke(world, defs, e)   # 0.83: where they slept, and whether it could be a village
		e.action = null
		if not nap and e.id != world.pc:
			Lazy.l("res://sim/systems/clothes.gd").wake(world, defs, e)   # 0.79: dressed for the season as they wake (not an AI goal now)
		Lazy.l("res://sim/systems/tiers.gd").player_woke(world, defs, e)


## 1.6 (sleep_when_wake; the designer: "Sleep until morning and sleep until rested always seem to give
## the same rest number"): when `e`, lying down here now, would wake, and why: {t, why ("rested",
## "slept_long", or the need that would wake them), rest (what their rest would be by then)}. The
## night's own rules run ahead a minute at a time and nothing moved: rest at what this bed gives
## (Needs.tick), the body's needs as they run down, and warmth by the night's air (Weather), their
## clothes and roof, and a fire for as long as its fuel lasts. `morning`: a sleep until first light.
## What can't be known (a change in the weather, a raid, a shout) isn't guessed at: hence "about".
## Ties and cost: maybe_wake's own tests; some hundreds of small sums, only when the Rest sheet opens.
static func would_wake(world, defs, e, morning := false) -> Dictionary:
	var person: Dictionary = defs.config.person
	var t: int = world.time
	var until: int = next_morning(defs, t) if morning else 0
	var least: int = int(float(person.get("min_sleep_hours", 0.0)) * Clock.HOUR)
	var most: int = int(float(person.max_sleep_hours) * Clock.HOUR)
	var step: float = float(Needs.EVERY) / Clock.HOUR
	var mults: Dictionary = Needs._rate_mults(e)
	var runs := []   # [id, kind, level, a minute's change, the level that would wake them, its change block]
	var rest_at := -1
	for rec in Needs._records(defs):
		var id: String = rec[0]
		var c: Dictionary = rec[2]
		var deadly := -1.0
		for s in rec[1].stages:
			if s.get("effects", {}).has("kills_after_hours"):
				deadly = maxf(deadly, float(s.at_or_below))
		var level := float(e.needs.get(id, 100.0))
		var mult := float(mults.get(id, 1.0))
		match String(rec[3]):
			"awake":
				rest_at = runs.size()
				runs.append([id, "awake", level, float(c.sleep_restores_per_hour) * (1.0 + float(c.get("boost_per_point", 0.0)) * Needs._property_here(world, defs, e, String(c.get("boosted_by", "")))) * step, -1.0, c])
			"constant":
				runs.append([id, "constant", level, -100.0 / float(c.empty_after_hours) * mult * step, deadly, c])
			"exposure":
				runs.append([id, "exposure", level, mult, deadly, c])
	var air: float = Weather.air_temp(world, defs, t)
	var fire: float = world.warmth_at(e.pos) if e.pos != null else 0.0
	var felt: float = Needs.felt_temperature(world, defs, e) - air - fire   # (what clothes, a roof, and the weather make of the air)
	var fire_until: int = _fire_until(world, defs, e) if fire > 0.0 else 0
	while true:
		t += Needs.EVERY
		var rested := false
		var woken := ""
		for r in runs:
			match String(r[1]):
				"awake":
					r[2] = minf(100.0, r[2] + r[3])
					rested = r[2] >= 100.0
				"constant":
					r[2] = maxf(0.0, r[2] + r[3])
				"exposure":
					var short: float = float(r[5].comfortable_c) - (felt + Weather.air_temp(world, defs, t) + (fire if t <= fire_until else 0.0))
					r[2] = clampf(r[2] - short * float(r[5].loss_per_degree_hour) * r[3] * step if short > 0.0 else r[2] + float(r[5].recover_per_hour) * step, 0.0, 100.0)
			if woken == "" and float(r[4]) >= 0.0 and r[2] <= float(r[4]):
				woken = String(r[0])
		var slept: int = t - int(world.time)
		var why := woken
		if why == "" and rested and slept >= least and t >= until:
			why = "rested"
		if why == "" and slept >= most:
			why = "slept_long"
		if why != "":
			return {"t": t, "why": why, "rest": float(runs[rest_at][2]) if rest_at >= 0 else 100.0}
	return {}


## Until when the fires warming `e` where they lie would burn as they are: a fire of a home with others
## in it is theirs to keep in (they feed it), so it is taken to last.
static func _fire_until(world, defs, e) -> int:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var at: String = String(world.map.place_at(e.pos).get("id", ""))
	if at != "":
		for o in Places.members(world, at):
			if o.id != e.id and o.alive:
				return 1 << 60
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var last := 0.0
	for s in world.structures:
		if float(s.get("fuel", 0.0)) > 0.0 and maxi(absi(int(s.pos[0]) - e.pos.x), absi(int(s.pos[1]) - e.pos.y)) <= int(defs.config.person.warm_radius) + 2:
			last = maxf(last, Fire.hours_left(defs, s, world))
	return int(world.time) + int(last * Clock.HOUR)
