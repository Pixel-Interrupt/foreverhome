extends RefCounted
## Needs (design 4.3): every person's needs change each tick by their driver, reach
## deprivation stages, and the stages' effects add up to mood, capacity and damage.
## Health is one number (0..100) until combat brings Cairn's model: a stage with
## kills_after_hours drains it at 100 / that many hours, and it recovers slowly while
## nothing is doing damage. At 0 the person dies.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Features := preload("res://sim/core/features.gd")   # 0.79 (costs079): tools only, empty in play
const Clock := preload("res://sim/core/clock.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Wear := preload("res://sim/systems/wear.gd")   # 0.47: a worn building keeps less warmth and weather out
const Inventory := preload("res://sim/systems/inventory.gd")   # 0.72.1: answers kept while the pack is the same (pack_memo)
const Entity := preload("res://sim/state/entity.gd")   # 0.79: Entity.glow_rev (_glowing)
const Drench := preload("res://sim/systems/drench.gd")   # 0.98: caught out in a storm (storms)
const Hardening := preload("res://sim/systems/hardening.gd")   # 1.3 (belonging_hardens): the floor under belonging

const NONE := {}
const NO_TAGS := []

## Needs change over hours, so they're updated once a game minute rather than every tick.
const EVERY := 60


## `asleep_fraction` (the day step): this share of the time was spent asleep, the rest awake,
## instead of reading the person's action.
const SLOW_EVERY := 3
const SLOW_DRIVERS := ["from_safety", "from_goal", "from_regard", "from_bonds", "from_comfort"]   # 0.39: comfort too
static var profiling := false   # (tools only: per need, the microseconds a tick spends)
const FEATURE_OF_DRIVER := {"from_safety": "upper needs", "from_regard": "upper needs", "from_goal": "upper needs", "from_comfort": "upper needs", "exposure": "warmth"}   # 0.79 (costs079): Features.off
static var PROF := {}
const RELAX_SHARE := 0.3   # 0.31+: of what sleep gives back an hour, what an hour's quiet rest does
const NAP_SHARE := 0.5   # 0.97: a nap (sleep with `until`) restores rest at half a night's rate

const HARDY_DRIVERS := ["constant", "awake", "exposure"]   # 0.55: the body needs that harden (Hardening)

static func tick(world, defs, e, seconds: int, asleep_fraction := -1.0) -> void:
	if e.ai.has("undead"):
		return   # 0.31+: the risen need nothing (systems/undead.gd)
	var hours := float(seconds) / Clock.HOUR
	var asleep: bool = e.action != null and e.action.type == "sleep"
	var damage := 0.0
	var felt := NAN
	Drench.tick(world, defs, e, seconds)   # 0.98: soaked in a storm, dried under a roof or by a fire (systems/drench.gd)
	# 0.37 (speed): in the day step of a skip, the needs that settle toward a target (safety,
	# esteem, purpose, belonging) are worked out every SLOW_EVERY days, that many days' worth
	# at once, each person on their own day: the targets move slowly, and they were a third
	# of a person-day's needs.
	var slow_turn := 1.0
	var day_step: bool = world.skipping and asleep_fraction >= 0.0
	if day_step:
		slow_turn = float(SLOW_EVERY) if (Clock.day(world.time) + int(e.id)) % SLOW_EVERY == 0 else 0.0
	# 0.49 (speed): the lasting changes multiplied out once for all the needs (rate_mult's
	# products, each need's in the modifiers' order), not a pass over them for every need.
	var mults: Dictionary = NONE if e.modifiers.is_empty() else _rate_mults(e)
	var least: float = 0.0 if world.dreaming.is_empty() else float(Lazy.l("res://sim/systems/dreaming.gd").FLOOR)   # 0.84 (dream): no need falls past its first stage in the tutorial dream
	for rec in _records(defs):
		var tp := Time.get_ticks_usec() if profiling else 0
		var id: String = rec[0]
		var d: Dictionary = rec[1]
		var before: float = e.needs.get(id, 100.0)
		var c: Dictionary = rec[2]
		if day_step and slow_turn == 0.0 and rec[4]:
			continue
		if not Features.off.is_empty() and Features.off.has(FEATURE_OF_DRIVER.get(rec[3], "")):
			continue   # (0.79 costs079: tools only, a need taken away for the cost's measure)
		var mult := 1.0 if mults.is_empty() else float(mults.get(id, 1.0))   # (0.46: most have no lasting changes)
		var level := before
		match rec[3]:
			"constant":
				level -= 100.0 / c.empty_after_hours * mult * hours
			"awake":
				if asleep_fraction >= 0.0:
					var boost: float = 1.0 + c.get("boost_per_point", 0.0) * _property_here(world, defs, e, c.get("boosted_by", ""))
					var share := 1.0 - asleep_fraction
					var adm = rec[5].get(share)   # 0.46 (speed): awake_day_mult is fixed by the data and the share
					if adm == null:
						adm = awake_day_mult(c, share)
						rec[5][share] = adm
					level -= 100.0 / c.empty_after_hours * mult * hours * (1.0 - asleep_fraction) * float(adm)
					level += c.sleep_restores_per_hour * boost * hours * asleep_fraction
				elif asleep:
					var boost: float = 1.0 + c.get("boost_per_point", 0.0) * _property_here(world, defs, e, c.get("boosted_by", ""))
					if e.action != null and e.action.has("until"):
						boost *= NAP_SHARE   # 0.97 (playtest: "Nap for 2 hours seems too good... 14 rest for 2 hours vs 30ish for a full night's sleep"): a nap is light sleep
					level += c.sleep_restores_per_hour * boost * hours
				elif e.action != null and e.action.type == "relax":   # 0.31+: sitting quietly, awake: a little back
					level += c.sleep_restores_per_hour * RELAX_SHARE * hours
				else:
					level -= 100.0 / c.empty_after_hours * mult * hours * awake_mult(c, world.time, seconds)
			"exposure":
				if is_nan(felt):
					felt = felt_temperature(world, defs, e)
				var short: float = c.comfortable_c - felt
				if short > 0.0:
					level -= short * c.loss_per_degree_hour * mult * hours
				elif e.ai.has(Drench.KEY):
					level += c.recover_per_hour * Drench.recover_mult(e) * hours   # 0.98: drenched warms up slower
				else:
					level += c.recover_per_hour * hours
			"from_safety":   # 0.31+: tier 2 (systems/standing.gd)
				if e.kind == "person":
					var goal: float = Lazy.l("res://sim/systems/standing.gd").safety(world, defs, e, c).target
					level = move_toward(level, goal, float(c.fall_per_hour if goal < level else c.rise_per_hour) * hours * slow_turn)
			"from_goal":   # 0.31+: tier 5 (systems/purpose.gd)
				if e.kind == "person":
					level = move_toward(level, Lazy.l("res://sim/systems/purpose.gd").target(world, defs, e, c), float(c.approach_per_hour) * hours * slow_turn)
			"from_regard":   # 0.31+: tier 4
				if e.kind == "person":
					level = move_toward(level, Lazy.l("res://sim/systems/standing.gd").esteem(world, e, c).target, float(c.approach_per_hour) * hours * slow_turn)
			"from_comfort":   # 0.39: tier 4, expectations (systems/comfort.gd)
				if e.kind == "person":
					level = move_toward(level, Lazy.l("res://sim/systems/comfort.gd").target(world, defs, e, c), float(c.approach_per_hour) * hours * slow_turn)
			"from_bonds":
				# A lasting modifier on a need that comes from bonds scales what the bonds give
				# (the dark art's price, slice 6: ×1.3 means company gives a third less).
				var target := belonging_goal(world, defs, e, id, c)
				level = move_toward(level, target, c.approach_per_hour * hours * slow_turn)
		level = clampf(level, least, 100.0)
		e.needs[id] = level
		var memo = e._stages.get(id)   # 0.37 (speed): the stage it was at is usually remembered (stage_of)
		var was: Dictionary = memo[1] if memo != null and memo[0] == before else stage(d, before)
		var now: Dictionary = was if level == before else stage(d, level)   # 0.46: unchanged (at 100, or settled), the same stage
		if memo != null:
			memo[0] = level
			memo[1] = now
		else:
			e._stages[id] = [level, now]
		if now.get("id", "") != was.get("id", ""):
			_record_stage(world, e, id, was, now, d)
		if not now.is_empty():   # (0.49: no stage, no harm: the same sum without the call)
			damage += _damage_per_hour(now) * hours
			# 0.55 (playtest: "it should be possible to get hardened against chilled. winter vikings"):
			# the day's time spent in a stage of a body need, for Hardening.day (it used to read only
			# the level at midnight, when most are warm in bed).
			if rec[6]:   # (its driver in HARDY_DRIVERS: 0.79, read once with the records)
				var hd: Dictionary = e.ai.get("hard", {})
				hd[id] = int(hd.get(id, 0)) + seconds
				e.ai["hard"] = hd
		if profiling:
			PROF[id] = int(PROF.get(id, 0)) + Time.get_ticks_usec() - tp
	damage += Disease.damage_per_hour(defs, e) * hours  # slice 5: a deadly stage of sickness
	if damage > 0.0:
		e.health = maxf(0.0, e.health - damage)
		if e.health <= 0.0:
			die(world, defs, e)
	else:
		e.health = minf(100.0, e.health + defs.config.person.health_recover_per_hour * hours)


## 0.46 (speed): each need as [id, definition, its change block, driver, whether it is one of
## SLOW_DRIVERS, {awake share: awake_day_mult}, whether it is one of HARDY_DRIVERS (0.79), its `well`
## block or null (0.88)], in id order. Fixed by the data (the blocks are
## the definitions' own, not copies): tick asked the definitions for each of them, for
## everyone, every step.
static var _records_defs = null
static var _records_cache := []
static var _per_insulation := 0.0

## 0.79: `_records` of the needs with a `capacity` effect in some stage (capacity's: the rest give 1).
static var _cap_defs = null
static var _cap_cache := []

static func _cap_records(defs) -> Array:
	if _cap_defs != defs:
		_cap_cache = []
		for rec in _records(defs):
			for st in rec[1].stages:
				if st.get("effects", NONE).has("capacity"):
					_cap_cache.append(rec)
					break
		_cap_defs = defs
	return _cap_cache


static func _records(defs) -> Array:
	if _records_defs != defs:
		_records_cache = []
		for id in defs.ids("needs"):
			var d: Dictionary = defs.get_def("needs", id)
			var c: Dictionary = d.change
			_records_cache.append([id, d, c, c.driver, String(c.driver) in SLOW_DRIVERS, {}, String(c.driver) in HARDY_DRIVERS, d.get("well")])
		_per_insulation = 0.0
		for rec in _records_cache:
			if rec[3] == "exposure":
				_per_insulation = rec[2].degrees_per_insulation
		_records_defs = defs
	return _records_cache


## 0.43 (playtest: "We need sleep cycles so people are more likely to sleep at night. Maybe
## rest goes down quicker during 'sleep hours'"): how fast an "awake" need falls, by the clock,
## over the `seconds` up to `t_end` (Needs.tick runs after the time has passed): x `night.mult`
## from `night.from` to `night.until` (o'clock, round midnight), x `day_mult` the rest of the
## day. Both are the need's data (rest: data/needs/physiological.json); without them, 1.
static func awake_mult(c: Dictionary, t_end: int, seconds: int) -> float:
	if not c.has("night") and not c.has("day_mult"):
		return 1.0
	var t := maxi(0, t_end - seconds)
	if t >= t_end:
		return hour_mult(c, Clock.hour(t_end))
	var total := 0.0
	while t < t_end:
		var next := mini(t_end, (t / Clock.HOUR + 1) * Clock.HOUR)
		total += float(next - t) * hour_mult(c, Clock.hour(t))
		t = next
	return total / float(t_end - maxi(0, t_end - seconds))


## The multiplier for one o'clock hour (0..23).
static func hour_mult(c: Dictionary, h: int) -> float:
	var n: Dictionary = c.get("night", NONE)
	if not n.is_empty():
		var from := int(n.from)
		var until := int(n.until)
		if (h >= from and h < until) if from <= until else (h >= from or h < until):
			return float(n.mult)
	return float(c.get("day_mult", 1.0))


## The day step (Chronicle: sixteen hours awake and eight asleep in one pass): the waking
## hours are taken to start when the night ends (`night.until`), so a day step's rest falls
## as a live day's does for someone who sleeps the night through.
static func awake_day_mult(c: Dictionary, awake_share: float) -> float:
	if not c.has("night") and not c.has("day_mult"):
		return 1.0
	var n := int(roundf(24.0 * awake_share))
	if n <= 0:
		return 1.0
	var start := int(c.get("night", NONE).get("until", 6))
	var total := 0.0
	for i in n:
		total += hour_mult(c, (start + i) % 24)
	return total / float(n)


## The most severe stage a level has reached, or {} if the need is met well enough.
static func stage(d: Dictionary, level: float) -> Dictionary:
	var out := {}
	for s in d.stages:  # mild to severe, each at a lower level
		if level <= s.at_or_below:
			out = s
	return out


## The stage a person's need is at. Remembered per person until the level changes: mood,
## capacity and the AI ask for it many times a minute.
static func stage_of(defs, e, id: String) -> Dictionary:
	var level: float = e.needs.get(id, 100.0)
	var memo = e._stages.get(id)
	if memo != null and memo[0] == level:
		return memo[1]
	var s := stage(defs.get_def("needs", id), level)
	e._stages[id] = [level, s]
	return s


## Mood: the base plus every current stage's mood effect, and (0.88) every need well met's lift.
static func mood(defs, e) -> float:
	var m: float = defs.config.person.base_mood
	var memos: Dictionary = e._stages
	for rec in _records(defs):
		var id: String = rec[0]
		var memo = memos.get(id)   # 0.49 (speed): stage_of's memo read here, as capacity does (asked every minute for everyone)
		var st: Dictionary = memo[1] if memo != null and memo[0] == e.needs.get(id, 100.0) else stage_of(defs, e, id)
		if st.is_empty():
			if rec[7] != null and float(e.needs.get(id, 100.0)) >= float(rec[7].at_or_above):
				m += float(rec[7].mood)
		else:
			m += st.get("effects", NONE).get("mood", 0.0)
	for ml in e.moodlets:  # temporary: a good talk, relief after a break...
		m += ml.value
	m += Disease.mood(defs, e)
	return clampf(m, 0.0, 100.0)


## 0.88 (mood above content; the designer: "60 is effectively the ceiling for a well-cared-for
## person"): a need's `well` block ({id, label, at_or_above, mood}, data/needs/*.json) when its level
## is at or above it and no stage is reached, else {}. An upper need well met lifts mood (`mood`):
## base 60 is content; all five well met (safety 3, esteem 5, comfort 5, belonging 5, purpose 6)
## reach 84, thriving. Separate from `stages` on purpose: a stage is a deprivation everywhere it is
## read (the AI's wants, Needs.worst, the HUD, breaks' why, the need_stage events), and a lift is none.
## Ties and cost: the needs' own levels and the stage memo mood already reads; one compare a need
## a mood (the block is on `_records`, fixed by the data). No new state, nothing saved.
static func well_of(defs, e, id: String) -> Dictionary:
	var w = defs.get_def("needs", id).get("well")
	if w == null or not stage_of(defs, e, id).is_empty():
		return NONE
	return w if float(e.needs.get(id, 100.0)) >= float(w.at_or_above) else NONE


## 0.88: someone thriving (mood at or above `person.thriving_mood`, 75) learns by doing x
## `person.thriving_learn` (1.05): Work.grow_skill's one hook. 1 otherwise.
## Ties and cost: Needs.mood (the stage memo) once per grow_skill, which runs as work is done.
static func thriving_mult(defs, e) -> float:
	var cfg: Dictionary = defs.config.person
	if not cfg.has("thriving_mood") or e.kind != "person":
		return 1.0
	return float(cfg.get("thriving_learn", 1.0)) if mood(defs, e) >= float(cfg.thriving_mood) else 1.0


## How well the person can work and walk, 0..1: the weakest of the stages' capacities,
## times what their injuries leave them (systems/injuries.gd).
static func capacity(defs, e) -> float:
	var c := 1.0
	var memos: Dictionary = e._stages
	for rec in _cap_records(defs):   # 0.79 (speed): a need none of whose stages has a capacity effect gives 1, which min() leaves be
		var id: String = rec[0]
		var memo = memos.get(id)   # 0.46 (speed): stage_of's memo read here (asked several times a person-day)
		var st: Dictionary = memo[1] if memo != null and memo[0] == e.needs.get(id, 100.0) else stage_of(defs, e, id)
		c = minf(c, st.get("effects", NONE).get("capacity", 1.0))
	return c * Injuries.capacity_mult(defs, e) * Disease.capacity_mult(defs, e)


## 0.50.3 (playtest: "If I'm tired I should work slower, otherwise there's no disadvantage to
## only sleeping every second day"): how fast someone works, 0..1, from their needs' stages
## with a `work_pace` effect (rest's). A continuous function of the level: 1 down to the first
## stage's top, then each stage's `work_pace` is the pace at its floor (the next stage's top,
## or 0), reached in a straight line from the pace at its own top; a stage without the effect
## keeps the pace it was given. On top of `capacity` (the stages' step: an exhausted stage's
## 0.7 still applies), and only for work: walking is capacity's alone.
static func work_pace(defs, e) -> float:
	var p := 1.0
	for curve in _pace_curves(defs):
		var level: float = float(e.needs.get(curve[0], 100.0))
		var pts: Array = curve[1]   # [[level, pace], ...], from the top down
		if level >= float(pts[0][0]):
			continue
		var got: float = float(pts[-1][1])
		for i in range(1, pts.size()):
			if level >= float(pts[i][0]):
				var hi: Array = pts[i - 1]
				var lo: Array = pts[i]
				var span: float = float(hi[0]) - float(lo[0])
				got = float(lo[1]) if span <= 0.0 else lerpf(float(lo[1]), float(hi[1]), (level - float(lo[0])) / span)
				break
		p *= got
	return p


## Capacity for work: `capacity` x `work_pace`. What every labour reckoning reads (processes,
## building, the day step's hours, the hourly tier's), in every tier.
static func work_capacity(defs, e) -> float:
	return capacity(defs, e) * work_pace(defs, e)


## [[need, [[level, pace], ...]], ...] for the needs whose stages set a work pace: fixed by the data.
static var _pace_defs = null
static var _pace_cache := []

static func _pace_curves(defs) -> Array:
	if _pace_defs != defs:
		_pace_defs = defs
		_pace_cache = []
		for id in defs.ids("needs"):
			var stages: Array = defs.get_def("needs", id).get("stages", [])
			if not stages.any(func(st): return st.get("effects", NONE).has("work_pace")):
				continue
			var pts := [[float(stages[0].at_or_below), 1.0]]
			var pace := 1.0
			for i in stages.size():
				var floor_at: float = float(stages[i + 1].at_or_below) if i + 1 < stages.size() else 0.0
				pace = float(stages[i].get("effects", NONE).get("work_pace", pace))
				if floor_at < float(pts[-1][0]) or i + 1 == stages.size():
					pts.append([floor_at, pace])
			_pace_cache.append([id, pts])
	return _pace_cache


## The worst need for the screen: [need id, stage] for the most severe stage reached
## (deadly first, then by how low the level is), or [] when all is well.
static func worst(defs, e) -> Array:
	var best := []
	var score := -1.0
	for rec in _records(defs):
		var id: String = rec[0]
		var s := stage_of(defs, e, id)
		if s.is_empty():
			continue
		var sc: float = (1000.0 if _damage_per_hour(s) > 0 else 0.0) + (100.0 - e.needs[id]) - 40.0 * (int(rec[1].get("tier", 1)) - 1)   # (0.31+: a hunger outranks feeling overlooked)
		if sc > score:
			score = sc
			best = [id, s]
	return best


## The temperature the person feels: air, plus clothing, plus the structure they're in,
## plus a fire within reach (config person.warm_radius).
## 0.49 (tier 3): while a far villager's day is lived at once, the air is the day's own mean
## (systems/tier3.gd sets this to the day's 10:00, where the daily curve crosses its mean),
## not the moment's; -1 the rest of the time.
static var felt_at := -1

## The moment today whose air is the day's own mean: Weather's daily curve crosses it halfway from its coldest hour to its warmest.
static func mean_hour(world) -> int:
	return Clock.day(world.time) * Clock.DAY + int((Weather.COLDEST_HOUR + Weather.WARMEST_HOUR) * 0.5 * Clock.HOUR)


## 1.6 (storm_by_nature): what it feels like to `e` out in the open now, in what they wear, no fire by.
static func felt_out(world, defs, e) -> float:
	_records(defs)
	var cover: float = minf(1.0, carried_property(defs, e, "weatherproofing") * float(defs.config.climate.weather.get("cover_per_proofing", 0.0)))
	return Weather.air_temp(world, defs, world.time) + _per_insulation * carried_property(defs, e, "insulation") - Weather.exposure_c(world, defs) * (1.0 - cover)


static func felt_temperature(world, defs, e) -> float:
	var t := Weather.air_temp(world, defs, world.time if felt_at < 0 else felt_at)
	_records(defs)
	var per: float = _per_insulation   # (the last need driven by exposure says how much a point is worth)
	# 0.79 (perf079): the pack's answers asked for once (carried_property's memo, the same dict for
	# both properties: nothing between the two asks changes the pack), not a deep compare each.
	var a: Dictionary = Inventory.pack_memo(defs, e)
	var ins = a.get("insulation")
	if ins == null:
		ins = _carried_property(defs, e, "insulation")
		a["insulation"] = ins
	var s = world.structure_at(e.pos) if e.pos != null else null   # (_property_here's structure, found once)
	t += per * (float(ins) + _property_of(defs, s, "insulation"))
	t += fire_warmth(world, defs, e.pos)
	# 0.31: rain, storm and snow chill whoever is out in them; a roof keeps it off, and what
	# they wear that keeps the rain off (weatherproofing) takes a share of it each point.
	var exposed: float = Weather.exposure_c(world, defs)
	if exposed > 0.0 and _property_of(defs, s, "weatherproofing") <= 0.0:
		var wp = a.get("weatherproofing")
		if wp == null:
			wp = _carried_property(defs, e, "weatherproofing")
			a["weatherproofing"] = wp
		var cover: float = minf(1.0, float(wp) * float(defs.config.climate.weather.get("cover_per_proofing", 0.0)))
		t -= exposed * (1.0 - cover)
	if e.ai.has(Drench.KEY):
		t -= Drench.chill_c(e)   # 0.98: wet through, colder still until dry
	if not e.glow.is_empty() and world.time < int(e.glow.get("until", 0)):  # a warmth spell (systems/magic.gd)
		t += float(e.glow.get("c", defs.get_def("spells", String(e.glow.get("spell", ""))).get("effect", NONE).get("c", 0.0)))
	elif e.pos != null:
		# 0.29 (playtest: "make sure hearthglow warms up people around me as well"): someone
		# glowing is a hearth to those within the same reach as a fire's. The warmest counts.
		# (glow_warmth below says the same in full, for the screen: keep the two alike.)
		var near := 0.0
		var r: int = defs.config.person.warm_radius
		for g in _glowing(world):
			if g.pos != null and g.id != e.id and absi(g.pos.x - e.pos.x) <= r and absi(g.pos.y - e.pos.y) <= r:
				near = maxf(near, float(g.glow.get("c", defs.get_def("spells", String(g.glow.get("spell", ""))).get("effect", NONE).get("c", 0.0))))
		t += near
	return t


## The warmth spell someone feels, as felt_temperature counts it: their own glow, else the
## warmest glow of someone within a fire's reach of them. {c: degrees (0 for none), spell:
## its id, by: the glowing one's id (their own, someone else's, or -1)}. 0.43: for the
## warmth sheet's "Why" (playtest: "Hearthglow... it's not listed when I click warmth").
## felt_temperature keeps its own copy of the sum: it is asked every minute for everyone.
static func glow_warmth(world, defs, e) -> Dictionary:
	if not e.glow.is_empty() and world.time < int(e.glow.get("until", 0)):
		return {"c": float(e.glow.get("c", defs.get_def("spells", String(e.glow.get("spell", ""))).get("effect", NONE).get("c", 0.0))), "spell": String(e.glow.get("spell", "")), "by": e.id}
	var out := {"c": 0.0, "spell": "", "by": -1}
	if e.pos != null:
		# 0.29 (playtest: "make sure hearthglow warms up people around me as well"): someone
		# glowing is a hearth to those within the same reach as a fire's. The warmest counts.
		var r: int = defs.config.person.warm_radius
		for g in _glowing(world):
			if g.pos != null and g.id != e.id and absi(g.pos.x - e.pos.x) <= r and absi(g.pos.y - e.pos.y) <= r:
				var c := float(g.glow.get("c", defs.get_def("spells", String(g.glow.get("spell", ""))).get("effect", NONE).get("c", 0.0)))
				if c > float(out.c):
					out = {"c": c, "spell": String(g.glow.get("spell", "")), "by": g.id}
	return out


## Everyone carrying a warmth spell now. Worked out once per moment of game time (it is
## asked for every person's warmth): nothing remembered that the world doesn't hold.
## 0.79 (perf079: every entity, ~400 with the herds, walked once a game minute): from the list of
## those whose glow isn't empty, in the entities' order, kept while the entities' list is the same
## one and nobody's glow has been set (`Entity.glow_rev`), as World.hostiles keeps its list. The
## same people in the same order as the walk over everyone.
static var _glow_at := [-1, -1, []]
static var _glow_ids: Array = []
static var _glow_rev := -1
static var _glow_any: Array = []

static func _glowing(world) -> Array:
	if _glow_at[0] != world.get_instance_id() or _glow_at[1] != world.time:
		var ids: Array = world.entity_ids()
		if not is_same(ids, _glow_ids) or _glow_rev != Entity.glow_rev:
			_glow_any = []
			for id in ids:
				var o = world.entities[id]
				if not o.glow.is_empty():
					_glow_any.append(o)
			_glow_ids = ids
			_glow_rev = Entity.glow_rev
		var out := []
		for o in _glow_any:
			if o.alive and world.time < int(o.glow.get("until", 0)):
				out.append(o)
		_glow_at = [world.get_instance_id(), world.time, out]
	return _glow_at[2]


## The warmest fire within reach of a tile (0 if none).
static func fire_warmth(world, _defs, pos: Vector2i) -> float:
	return world.warmth_at(pos)


## The sum of a property over what someone carries that gives it (one of each item kind:
## two cloaks don't double the warmth).
static func carried_property(defs, e, prop: String) -> float:
	var a: Dictionary = Inventory.pack_memo(defs, e)   # 0.72.1 (speed): kept while the pack and what is chosen to wear are the same
	var got = a.get(prop)
	if got == null:
		got = _carried_property(defs, e, prop)
		a[prop] = got
	return got


static func _carried_property(defs, e, prop: String) -> float:
	# 0.28 (playtest: "wearing hide cloak and wool cloak at the same time, intended?" It was:
	# everything carried counted). Clothing has a `slot` now (body, cloak): of the things
	# carried for a slot, the one best at this counts; clothing with no slot counts as before.
	# 0.30: a good or fine piece of slotted clothing is +1 insulation a grade (GRADE_INSULATION).
	var total := 0.0
	var best := {}
	var seen := {}
	var cloth := _clothing(defs)
	var chose = e.ai.get("wear")   # 0.65: a slot left bare (`_bare`) counts nothing
	for s in e.inventory:
		var c = cloth.get(s.item)   # 0.46 (speed): [slot, properties] of a clothing item
		if c == null:
			continue
		var v: float = c[1].get(prop, 0.0)
		var slot: String = c[0]
		if slot == "":
			if not seen.has(s.item):
				seen[s.item] = true
				total += v
		elif chose != null and _bare(chose, slot):
			continue
		else:
			# 0.60 (playtest: "armour 2" with a lined cloak worn and a hide cloak carried): what a
			# slot gives is the one piece worn there, the warmest (as `worn` says), for every
			# property; the best of each property from different pieces wore two cloaks at once.
			if prop == "insulation":
				v += GRADE_INSULATION * int(s.get("q", 0))
				if s.has("en"):   # 0.64: Warmth-weave (systems/enchant.gd)
					v += Lazy.l("res://sim/systems/enchant.gd").insulation(defs, s)
			var w := _slot_rank(defs, e, slot, s)
			if not best.has(slot) or w > float(best[slot][0]):
				best[slot] = [w, v]
	for slot in best:
		total += float(best[slot][1])
	return total


## 0.46 (speed): item -> [slot ("" for none), properties] for every item tagged clothing: fixed
## by the data (carried_property is asked for everyone's warmth every step).
static var _clothing_defs = null
static var _clothing_cache := {}

static func _clothing(defs) -> Dictionary:
	if _clothing_defs != defs:
		_clothing_cache = {}
		for id in defs.ids("items"):
			var d: Dictionary = defs.get_def("items", id)
			if "clothing" in d.get("tags", NO_TAGS):
				_clothing_cache[id] = [String(d.get("slot", "")), d.get("properties", NONE)]
		_clothing_defs = defs
	return _clothing_cache


const GRADE_INSULATION := 1.0   # as Quality.INSULATION_PER_GRADE (quality.gd preloads this file)
const GRADE_DAMAGE := 1         # as Quality.DAMAGE_PER_GRADE


## What someone is wearing: for each slot the warmest thing they carry for it (slot ->
## item id), plus any clothing with no slot under "" as a list.
static func worn(defs, e) -> Dictionary:
	var out := {}
	var warm := {}
	var cloth := _clothing(defs)
	var chose = e.ai.get("wear")   # 0.65: nothing is worn in a slot left bare
	for s in e.inventory:
		var c = cloth.get(s.item)   # 0.46 (speed): [slot, properties] of a clothing item
		if c == null:
			continue
		var slot: String = c[0]
		if slot == "":
			var loose: Array = out.get("", [])
			if not s.item in loose:
				loose.append(s.item)
			out[""] = loose
		elif chose == null or not _bare(chose, slot):
			var w := _slot_rank(defs, e, slot, s)
			if not out.has(slot) or w > float(warm[slot]):
				out[slot] = s.item
				warm[slot] = w
	return out


## 0.64: the stack worn in each slot (slot -> the stack itself), as `worn` ranks them; what an
## enchantment on it gives is read off it (the gear sheet, villagers' enchanting).
static func worn_stacks(defs, e) -> Dictionary:
	var out := {}
	var warm := {}
	var cloth := _clothing(defs)
	for s in e.inventory:
		var c = cloth.get(s.item)
		if c == null or String(c[0]) == "":
			continue
		var slot: String = c[0]
		var w := _slot_rank(defs, e, slot, s)
		if not out.has(slot) or w > float(warm[slot]):
			out[slot] = s
			warm[slot] = w
	return out


## The grade of what is worn in each slot (0.30): slot -> 0, 1 or 2, for the slots `worn` names.
static func worn_grades(defs, e) -> Dictionary:
	var on: Dictionary = worn(defs, e)
	var out := {}
	for slot in on:
		if slot == "":
			continue
		var pick: Array = chosen(e, slot)
		if not pick.is_empty() and String(pick[0]) == String(on[slot]):
			out[slot] = int(pick[1])
			continue
		var best := 0
		for s in e.inventory:
			if s.item == on[slot]:
				best = maxi(best, int(s.get("q", 0)))
		out[slot] = best
	return out


## 0.60.1 (playtest: "I want to wear a hide cloak for the armor and carry a stack of fine wool
## cloaks for trading, but it auto-equips the fine wool cloak and I lose the armor"): what someone
## has chosen to wear in a slot, `ai.wear` slot -> [item, grade] (command `wear`), while they
## carry that piece; else [] and the slot takes the warmest carried, as it always has. Anyone may
## choose (the rule is everyone's); villagers never do, so they dress as before.
static func chosen(e, slot: String) -> Array:
	var w = e.ai.get("wear")
	if not (w is Dictionary) or not w.has(slot):
		return NO_PICK
	var pick: Array = w[slot]
	for s in e.inventory:
		if String(s.item) == String(pick[0]) and int(s.get("q", 0)) == int(pick[1]):
			return pick
	return NO_PICK


const NO_PICK := []
const CHOSEN_RANK := 1.0e9   # a chosen piece outranks any warmth


## 0.65 (playtest, agreed: an Unequip leaves the slot empty while the piece stays carried, until
## something is put on): `wear {slot, none: true}` sets `ai.wear` slot -> ["", 0], and nothing is
## worn there (`worn`, `carried_property`, `carried_armour` pass the slot's pieces over) until
## `wear {item, q}` or `wear {slot, auto: true}`. Everyone's rule; villagers never choose.
static func bare(e, slot: String) -> bool:
	return _bare(e.ai.get("wear"), slot)


static func _bare(chose, slot: String) -> bool:
	return chose is Dictionary and chose.has(slot) and String(chose[slot][0]) == ""


## How a carried stack ranks for its slot: the chosen piece first, else by warmth.
const ARMED := "armed_up"     # 0.68.1: ai: threatened, armour first (Clothes.arm_up); what was taken for it
const ARMOUR_RANK := 1000.0   # ...a point of armour outranks any warmth

static func _slot_rank(defs, e, slot: String, s) -> float:
	var w = e.ai.get("wear")
	var warm := _warmth(defs, s.item, int(s.get("q", 0)))
	if s.has("en"):   # 0.64: a warmth-woven piece is warmer (and so worn first)
		warm += Lazy.l("res://sim/systems/enchant.gd").insulation(defs, s)
	if w is Dictionary and w.has(slot) and String(w[slot][0]) == String(s.item) and int(w[slot][1]) == int(s.get("q", 0)):
		return CHOSEN_RANK + (warm if s.has("en") else 0.0)   # (0.64: of two chosen alike, the enchanted)
	# 0.68.1 (systems/clothes.gd arm_up): threatened, the most armour is worn first, then the warmest
	if e.ai.has(ARMED):
		return ARMOUR_RANK * float(defs.get_def("items", s.item).get("armour", 0)) + warm
	return warm + 0.0001 * Lazy.l("res://sim/systems/finery.gd").piece(defs, String(s.item), int(s.get("q", 0)))   # (1.5: of two as warm, the finer)


static func _warmth(defs, item: String, q := 0) -> float:
	var p: Dictionary = defs.get_def("items", item).get("properties", NONE)
	return float(p.get("insulation", 0.0)) + float(p.get("weatherproofing", 0.0)) * 0.5 + GRADE_INSULATION * q


## Armour worn (Cairn: armour is taken off every hit). 0.42 (systems/arms.gd): by slot, the
## best piece for each (a hide cloak, an iron cap), added up to ARMOUR_MAX; a shield's block
## is Arms.armour's, as it depends on the hand. Clothing with no slot counts its best alone.
## Animals carry theirs in their definition.
const ARMOUR_MAX := 5   # 0.63 (playtest: "Raise it to 5"): was 3, Cairn's cap; a cap, a cloak, a jerkin and a shield now count in full


static func carried_armour(defs, e) -> int:
	if e.kind == "animal" and defs.has("animals", e.animal):
		return int(defs.get_def("animals", e.animal).armour)
	# 0.60: a slot's armour is the piece worn there (the warmest, as `worn` says), not the most
	# armoured piece carried for it: a hide cloak in the pack under a lined cloak gave none.
	var by_slot := {}   # slot -> [warmth, armour]
	var chose = e.ai.get("wear")   # 0.65: a slot left bare gives no armour
	for s in e.inventory:
		var d: Dictionary = defs.get_def("items", s.item)
		if "clothing" in d.get("tags", NO_TAGS):
			var slot := String(d.get("slot", ""))
			var arm := int(d.get("armour", 0))
			if s.has("en"):   # 0.64: Warding (systems/enchant.gd)
				arm += Lazy.l("res://sim/systems/enchant.gd").armour(defs, s)
			if slot == "":
				by_slot[""] = [0.0, maxi(int(by_slot.get("", [0.0, 0])[1]), arm)]
				continue
			if chose != null and _bare(chose, slot):
				continue
			var w := _slot_rank(defs, e, slot, s)
			if not by_slot.has(slot) or w > float(by_slot[slot][0]):
				by_slot[slot] = [w, arm]
	var total := 0
	for slot in by_slot:
		total += int(by_slot[slot][1])
	return mini(ARMOUR_MAX, total)


## The best weapon carried of a kind ("melee" / "ranged"), as its item definition, or
## an empty Dictionary: unarmed (Combat treats that as melee d4).
static func carried_weapon(defs, e, kind: String) -> Dictionary:
	return _best_weapon(defs, e, kind)[0]


## The grade of that weapon (0.30): each grade is +1 damage. 0 unarmed.
static func weapon_grade(defs, e, kind: String) -> int:
	return _best_weapon(defs, e, kind)[1]


## [definition, grade] of the weapon in hand. 0.42: the one the stance's grip takes up
## (systems/arms.gd: the die, a grade, reach, traits and a shield beside a one-handed weapon,
## weighed by the intent), so everything that asks "the weapon in hand" agrees with the fight.
static func _best_weapon(defs, e, kind: String) -> Array:
	if e.kind == "person" and (e.stance is Dictionary or e.ai.has("hand")):   # 0.65: a hand chosen (`wield`) is Arms' to read
		var h: Dictionary = Lazy.l("res://sim/systems/arms.gd").hand(defs, e, kind)
		if h.is_empty() or String(h.item) == "":
			return [{}, 0]
		return [defs.get_def("items", String(h.item)), int(h.q)]
	return _hardest(defs, e, kind)


## [definition, grade] of the hardest-hitting weapon carried: by the die, a grade counting
## as two faces (+1 damage); the bigger die on a tie (before 0.42, the weapon in hand).
static func _hardest(defs, e, kind: String) -> Array:
	var best := {}
	var best_q := 0
	var best_score := 0
	var best_die := 0
	for s in e.inventory:
		var d: Dictionary = defs.get_def("items", s.item)
		if not d.has("weapon") or d.weapon.kind != kind:
			continue
		var die := int(String(d.weapon.damage).get_slice("d", 1))
		var q := int(s.get("q", 0))
		var score := die + 2 * GRADE_DAMAGE * q
		if score > best_score or (score == best_score and die > best_die):
			best_score = score
			best_die = die
			best = d
			best_q = q
	return [best, best_q]


## A property of the structure standing on the person's tile (a hut's insulation,
## comfort...), or 0 out in the open.
static func _property_here(world, defs, e, prop: String) -> float:
	if prop == "" or e.pos == null:
		return 0.0
	return _property_of(defs, structure_at(world, defs, e.pos), prop)


## 0.79: _property_here of a structure already found (null: none).
static func _property_of(defs, s, prop: String) -> float:
	if s == null:
		return 0.0
	if s.has("condition"):   # 0.47: a worn roof keeps less out (systems/wear.gd)
		return Wear.property(defs, s, prop)
	return defs.get_def("structures", s.type).get("properties", NONE).get(prop, 0.0)


static func structure_at(world, _defs, pos: Vector2i):
	return world.structure_at(pos)


## What a person's bonds give the from_bonds driver: per_bond for each person they like
## at least opinion_at_least, a home of their own (1.6, home_is_people: little by itself, Company.home_gives),
## and (groups, slice 6) per_place_bond for each living group whose side of the bond provides belonging.
static func belonging_target(world, defs, e, c: Dictionary) -> float:
	var total := 0.0
	for b in world.bond_index().get(e.id, []):   # (0.31+: only their own bonds, from the index)
		var other := -1
		if b.a == e.id:
			other = b.b
		elif b.b == e.id:
			other = b.a
		if other < 0 or not world.entities.has(other):
			continue
		var o = world.entities[other]
		if o.kind == "place":
			total += Lazy.l("res://sim/systems/company.gd").home_gives(defs, e, c)
		elif o.kind == "group":
			if o.alive and _group_provides(defs, b, "belonging"):
				total += c.per_place_bond
		elif world.opinions.get(Vector2i(e.id, other), 0.0) >= c.opinion_at_least:
			total += c.per_bond
	# 0.54 (systems/bent.gd; playtest: "That should heavily affect belonging - people around me that
	# share my point of view"): their fit to home (the village's bent and those under their roof,
	# -1..1, kept from the day's turn) x per_shared_view: among their own kind they belong; among
	# people who think otherwise they are lonely whatever their bonds.
	var fit = e.ai.get("fit")
	if fit != null:
		total += float(c.get("per_shared_view", 0.0)) * float(fit) / 100.0
	var land = e.ai.get("land_fit")   # 0.54 (playtest: "maybe people get belonging from their environment?"): the land about home, smaller
	if land != null:
		total += float(c.get("per_shared_land", 0.0)) * float(land) / 100.0
	if e.ai.has("worship"):   # 0.60 (systems/worship.gd; playtest: "be among people who worship the same god"): the day of prayer kept lately, friends or none
		total += Lazy.l("res://sim/systems/worship.gd").belonging(world, defs, e, c)
	if e.ai.has("faith"):   # 0.81 (systems/gods.gd): others of your god at home, or none
		total += Lazy.l("res://sim/systems/gods.gd").belonging(defs, e)
	# 0.88 (pets give belonging): a living pet of their own, not starving, adds `per_pet` once
	# (systems/pets.gd `has_fed_pet`: the household's cat, their own dog). The player and villagers alike.
	# Ties and cost: Livestock.owned's herd index once an hour per household, memoised in Pets.
	if float(c.get("per_pet", 0.0)) > 0.0 and e.kind == "person" and Lazy.l("res://sim/systems/pets.gd").has_fed_pet(world, defs, e):
		total += float(c.per_pet)
	if e.kind == "person" and float(c.get("per_housemate", 0.0)) > 0.0:   # 1.0 (belonging_lonely): everyday life together
		for part in together_parts(world, defs, e, c):
			total += float(part[1])
	return clampf(total, 0.0, 100.0)


## 1.0 (belonging_lonely; the designer, 2026-12-23: "Villagers seek company only once lonely (belonging's
## second stage); otherwise belonging comes from living and working together, chats, and feasts"): what
## everyday life gives belonging, [[key, points]] for those that give any: "home" `per_housemate` for each
## other person living there (to `housemates_most`; nothing to the solitary); "work" `per_work` x their share of a day's work for
## the household (Share's rolling figure over `work_full` hours, only living with others); "talk"
## `per_chat` x t / (t + `chat_half`), t their chats lately (Social.talk_lately: each chat as it counted,
## halving every two days); "feast" `per_feast` fading over `feast_days` since they last sat at one
## (Comfort's `ai.feast`). The player as anyone; the Belonging sheet says which. Cost: the home's roster
## (cached), and three small reads off `ai`.
static func together_parts(world, defs, e, c: Dictionary) -> Array:
	var out := []
	var n := housemates(world, e)
	if n > 0:
		var by_them: float = Lazy.l("res://sim/systems/company.gd").housemates_give(defs, e, c, n)
		if by_them > 0.0:   # (1.6, true_hermits: nothing, to the solitary)
			out.append(["home", by_them])
		var wf: float = Lazy.l("res://sim/systems/share.gd").figure(e)
		if wf > 0.0 and float(c.get("per_work", 0.0)) > 0.0:
			out.append(["work", float(c.per_work) * minf(1.0, wf / maxf(0.1, float(c.get("work_full", 4.0))))])
	var t: float = Lazy.l("res://sim/systems/social.gd").talk_lately(world, e)
	if t > 0.0 and float(c.get("per_chat", 0.0)) > 0.0:
		out.append(["talk", float(c.per_chat) * t / (t + maxf(0.1, float(c.get("chat_half", 2.0))))])
	var fe := int(e.ai.get("feast", -1))
	var fd: float = float(c.get("feast_days", 0.0))
	if fe >= 0 and fd > 0.0 and float(c.get("per_feast", 0.0)) > 0.0:
		var ago: float = float(world.time - fe) / Clock.DAY
		if ago < fd:
			out.append(["feast", float(c.per_feast) * (1.0 - ago / fd)])
	return out


## 1.0: the others living at `e`'s home (not a band's camp), traders and the risen aside. 1.3: Hardening's
## crowded house reads it too.
static func housemates(world, e) -> int:
	var Pl = Lazy.l("res://sim/systems/places.gd")
	var home: String = Pl.home_id(world, e)
	var n := 0
	if home != "" and not Pl.is_group_home(home):
		for o in Pl.members(world, home):
			if o != e and o.kind == "person" and o.alive and not o.ai.has("trader") and not o.ai.has("undead"):
				n += 1
	return n


## What a from_bonds need settles toward: what the bonds give, scaled by the lasting
## modifiers on it (the dark art's ×1.3 means a third less; a hardening below 1 would mean
## more), never above 100.
## 1.3 (belonging_hardens): never below the floor that long loneliness has hardened them to
## (Hardening.bel_floor: 0 for most).
static func belonging_goal(world, defs, e, need: String, c: Dictionary) -> float:
	var goal := company_goal(world, defs, e, need, c)
	return goal if e.kind != "person" else maxf(goal, Hardening.bel_floor(defs, e))


## 1.3: what company alone gives (belonging_goal without hardening's floor): Hardening judges a
## lonely day by it.
static func company_goal(world, defs, e, need: String, c: Dictionary) -> float:
	var target := belonging_target(world, defs, e, c)
	var mult := rate_mult(e, need)
	return target if mult == 1.0 else minf(100.0, target / mult)
## Whether the group side (the second role) of a person-group bond provides something.
static func _group_provides(defs, b: Dictionary, what: String) -> bool:
	var roles: Array = defs.get_def("bonds", b.type).get("roles", NONE).keys()
	if roles.size() < 2:
		return false
	return what in defs.get_def("bonds", b.type).roles[roles[1]].get("provides", NO_TAGS)


## 0.49: rate_mult for every need at once: need -> the product of its modifiers' rate_mult,
## each multiplied in in the modifiers' order (as rate_mult does), for the needs that have any.
static func _rate_mults(e) -> Dictionary:
	var out := {}
	for mod in e.modifiers:
		var n = mod.get("need", "")
		out[n] = float(out.get(n, 1.0)) * mod.get("rate_mult", 1.0)
	return out


## Lasting changes to how fast a need runs down (hardening lowers it, magic raises it).
static func rate_mult(e, need: String) -> float:
	var m := 1.0
	for mod in e.modifiers:
		if mod.get("need", "") == need:
			m *= mod.get("rate_mult", 1.0)
	return m


static func _damage_per_hour(s: Dictionary) -> float:
	var k = s.get("effects", NONE).get("kills_after_hours")
	return 0.0 if k == null else 100.0 / k


static func _record_stage(world, e, id: String, was: Dictionary, now: Dictionary, d: Dictionary) -> void:
	if now.is_empty():
		world.record("need_met", [e.id], {"need": id})
	else:
		var worse: bool = was.is_empty() or now.at_or_below < was.at_or_below
		world.record("need_stage", [e.id], {"need": id, "stage": now.id, "worse": worse})


## Death: the need doing the most damage is the cause, unless one is given ("wounds", from
## Combat). Recorded in the event log, the homestead's history and the obituaries.
## 1.2 (wounds_by; the designer: "'Died of wounds' says who or what dealt them"): `by_name`, who dealt
## the wounds when it was a fight decided by the numbers (a clash's other side), kept on the
## obituary as a blow's slayer is (Combat._note_slayer, which a real blow's death overwrites it with).
static func die(world, defs, e, given_cause := "", by_name := "") -> void:
	if e.kind == "child":
		return   # 0.84: a child cannot die (sim/systems/children.gd: cosmetic until grown)
	if not world.dreaming.is_empty():
		return   # 0.84 (dream): nobody dies in the tutorial dream (sim/systems/dreaming.gd)
	var cause := given_cause
	var most := 0.0
	if cause == "":
		for id in defs.ids("needs"):
			var dmg := _damage_per_hour(stage_of(defs, e, id))
			if dmg > most:
				most = dmg
				cause = id
		if Disease.damage_per_hour(defs, e) > most:
			cause = Disease.deadliest(defs, e)
	Lazy.l("res://sim/systems/rafts.gd").land(world, defs, e)   # 0.62: the raft is left where it floats, the body on the bank
	Lazy.l("res://sim/systems/raids.gd").drop_taken(world, defs, e)   # 0.70: a raider drops the goods they took
	if e.ai.has("haul") and e.id != world.pc:
		Lazy.l("res://sim/systems/piles.gd").set_down(world, defs, e)   # 0.72: what they were carrying in from a pile goes where it was going
	Lazy.l("res://sim/systems/restless.gd").note(world, defs, e)   # 1.6 (dead_unfinished): what they would come back for
	e.alive = false
	e.action = null
	e.died = world.time
	e.cause = cause
	var stage_id: String = stage_of(defs, e, cause).get("id", "") if defs.has("needs", cause) else ""
	var data := {"cause": cause, "stage": stage_id}
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	if Places.is_group_home(home):   # 0.45: one of a band dies: the news names the band, not the nearest village
		data["band"] = Places.label(world, home)
	world.record("died", [e.id], data, true)
	if e.id == world.pc and not world.skipping:
		Lazy.l("res://sim/systems/camp_band.gd").pc_died(world, defs, e)   # 0.92: the player's band goes on under a new leader
	world.obituaries.append({"id": e.id, "name": e.name, "born": e.born, "died": world.time, "cause": cause, "stage": stage_id})
	if by_name != "" and cause == "wounds":
		world.obituaries[-1]["by_name"] = by_name
	if not world.skipping and e.kind == "person":   # guard0832: a band whose last one this was ends now, not at midnight (a skip's day does it)
		var Groups = Lazy.l("res://sim/systems/groups.gd")
		var b: Dictionary = Groups.bond_of(world, e.id)
		if not b.is_empty():
			Groups.end_if_empty(world, defs, world.entities.get(int(b.b)))
