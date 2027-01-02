extends RefCounted
## Sickness (Slice 5, piece D; design 4.2.2: disease is one of nature's threats, 4.3). A
## disease is data (data/diseases): how it's caught (a daily chance, more for the cold, the
## hungry, and those close to someone who has it, if it's contagious), its stages (each so
## many days, with a capacity and a mood effect; a late stage may kill), a window in which
## Medicine (or a mend) can treat it, and whether one bout makes you immune.
##
## A case lives on the entity: conditions [{id, since, stage, stage_since, treated}]. Treated,
## the current stage is the last: it ends in recovery and can't kill. Immunity is kept in
## e.ai.immune (a list of disease ids): free-form, saved. Effects are read when asked
## (Needs.capacity, Needs.mood, Needs.tick's health drain), never written into the entity.
##
## Runs once a game day, both in the bubble (Sim.step at the day change) and in the day
## step (Chronicle.day): `day`. Catching uses the day's felt cold and hunger, so a settlement
## in the day step is judged by its people's needs as they stand.

const BREAK_NURSED := 1.5      # 0.39: abed, warm and fed, a fever breaks half as often again
const BREAK_NEGLECTED := 0.5   # cold or hungry, half as often
## 0.95 (the designer: "rest abed helps, work hurts"): the nursing is the day's hours actually spent
## abed (`abed`: asleep or resting on one's own bed, or on an infirmary's floor), not owning a bed:
## nothing for ABED_FROM hours or fewer (a night's sleep, a day of work), the whole of BREAK_NURSED at
## ABED_FULL or more, in between by the hour. Counted on `ai.abed` (whole hours) for the sick, at each
## game hour's first minute in the bubble (Sim.minute_step), and dropped at the daily roll (`day`).
## Away from the bubble (tier 2 and 3) and in a skip there are no minutes to count by: there the
## bedridden with a bed or a cot (the AI keeps them abed: AI's bedridden rule) count ABED_FULL.
const ABED := "abed"
const ABED_FROM := 8
const ABED_FULL := 16
const Clock := preload("res://sim/core/clock.gd")
const Prof := preload("res://sim/core/prof.gd")   # (tools only: a bool test when off)
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Weather := preload("res://sim/systems/weather.gd")

const NONE := {}


# --- reading a case -----------------------------------------------------------------------

static func has(e, disease_id: String) -> bool:
	for c in e.conditions:
		if c.id == disease_id:
			return true
	return false


static func immune(e, disease_id: String) -> bool:
	return disease_id in e.ai.get("immune", [])


static func stage_def(defs, c: Dictionary) -> Dictionary:
	var stages: Array = defs.get_def("diseases", c.id).stages
	return stages[clampi(int(c.stage), 0, stages.size() - 1)]


## Multiplier on how well they work and walk: the weakest of their conditions' stages.
static func capacity_mult(defs, e) -> float:
	var m := 1.0
	for c in e.conditions:
		m = minf(m, float(stage_def(defs, c).get("effects", NONE).get("capacity", 1.0)))
	return m


## What sickness adds to mood (0 or negative).
static func mood(defs, e) -> float:
	var m := 0.0
	for c in e.conditions:
		m += float(stage_def(defs, c).get("effects", NONE).get("mood", 0.0))
	return m


## Health lost an hour to a deadly stage (an untreated case only): 100 over kills_after_days.
static func damage_per_hour(defs, e) -> float:
	var dmg := 0.0
	for c in e.conditions:
		if c.get("treated", false):
			continue
		var kills: float = float(stage_def(defs, c).get("effects", NONE).get("kills_after_days", 0.0))
		if kills > 0.0:
			dmg += 100.0 / (kills * 24.0)
	return dmg * frail_mult(e)   # 0.50: the old and the very young sink faster


## The deadliest condition's id, for the cause of death ("" when none is deadly).
static func deadliest(defs, e) -> String:
	var worst := ""
	var most := 0.0
	for c in e.conditions:
		if c.get("treated", false):
			continue
		var kills: float = float(stage_def(defs, c).get("effects", NONE).get("kills_after_days", 0.0))
		if kills > 0.0 and (worst == "" or kills < most):
			worst = c.id
			most = kills
	return worst


## "shivering with a chill (day 2)": for the screen and the stories.
static func words(world, defs, c: Dictionary) -> String:
	var d: Dictionary = defs.get_def("diseases", c.id)
	var day: int = (world.time - int(c.since)) / Clock.DAY + 1
	return "%s, %s (day %d%s)" % [d.label, stage_def(defs, c).label, day, ", treated" if c.get("treated", false) else ""]


## 0.40: how much later a case can still be treated in or beside an infirmary (1 elsewhere).
static func treat_mult(world, defs, e) -> float:
	if e == null:
		return 1.0
	return maxf(1.0, Lazy.l("res://sim/systems/buildings.gd").beside(world, defs, e, "treat_window"))   # (in it, or beside it; away: one at home)


## 1.7 (healers_go_to): the Medicine it takes to treat a sickness or an injury (`medicine` in its data,
## 1 when it says nothing): the fever, the flux, the sweating sickness, poison, and a broken bone are
## beyond somebody with one lesson. The one test of it, for both (Injuries uses it too).
static func level_for(d: Dictionary) -> float:
	return float(d.get("medicine", 1))


static func skilled(healer, d: Dictionary) -> bool:
	return healer != null and float(healer.skills.get("medicine", 0.0)) >= level_for(d)


## Conditions a healer could still do something about: untreated and inside their window (0.89:
## `wide`, x the window: a dose in hand's).
static func treatable(world, defs, e, wide := 1.0) -> Array:
	var out := []
	var mult := -1.0   # (0.99.1: the infirmary looked for once, and only when there is an untreated case)
	for c in e.conditions:
		if c.get("treated", false):
			continue
		if mult < 0.0:
			mult = treat_mult(world, defs, e)
		if world.time - int(c.since) <= int(float(defs.get_def("diseases", c.id).treat_within_days) * Clock.DAY * mult * wide):   # 0.40: an infirmary
			out.append(c)
	return out



## 0.91.1 (playtest: Hamon's cough was asked about, then there was no Treat button): what `healer`
## could treat in `e` now, by the very window `treat` uses: the patient's or the healer's infirmary,
## whichever is longer, and Remedies.IN_HAND_WINDOW wider with a fitting dose in the healer's pack.
static func treatable_by(world, defs, healer, e) -> Array:
	if healer == null:
		return treatable(world, defs, e)
	var Remedies = Lazy.l("res://sim/systems/remedies.gd")
	var wide: float = Remedies.IN_HAND_WINDOW if not Remedies.in_hand(world, defs, healer, true).is_empty() else 1.0
	var mult: float = maxf(treat_mult(world, defs, e), treat_mult(world, defs, healer))
	var out := []
	for c in e.conditions:
		if c.get("treated", false) or not skilled(healer, defs.get_def("diseases", c.id)):   # 1.7: past their skill
			continue
		if world.time - int(c.since) <= int(float(defs.get_def("diseases", c.id).treat_within_days) * Clock.DAY * mult * wide):
			out.append(c)
	return out

# --- catching and the course --------------------------------------------------------------

static func fall_ill(world, defs, e, disease_id: String, extra := {}) -> String:
	if not defs.has("diseases", disease_id):
		return "unknown disease \"%s\"" % disease_id
	if has(e, disease_id):
		return "%s already has it." % e.name
	if not world.dreaming.is_empty():
		return "Nothing ails anyone in a dream."   # 0.84 (dream): no sickness in the tutorial dream (sim/systems/dreaming.gd)
	e.conditions.append({"id": disease_id, "since": world.time, "stage": 0, "stage_since": world.time, "treated": false})
	var data := {"disease": disease_id}
	data.merge(extra)   # 0.50 (systems/contagion.gd): `from`, who passed it on (an id), or how it came ("spark", "outside", "animals")
	world.record("fell_ill", [e.id], data, e.id == world.pc)
	_frail(world, defs, e)
	return ""


## 0.50: the frailty of the sick (Contagion.frailty, by age), kept on them as a whole hundredth
## (`ai.frail`) so a deadly stage's drain (damage_per_hour: no world to hand) can read it.
static func _frail(world, defs, e) -> void:
	if e.conditions.is_empty():
		e.ai.erase("frail")
		return
	var f := roundi(100.0 * Lazy.l("res://sim/systems/contagion.gd").frailty(world, defs, e))
	if f == 100:
		e.ai.erase("frail")
	else:
		e.ai["frail"] = f


static func frail_mult(e) -> float:
	return float(e.ai.get("frail", 100)) / 100.0


## `healer` treats `e`'s conditions (Medicine at 1 or more, next to them; a mend passes
## `by_spell`). Inside the window a case is marked treated: the stage it's in is its last,
## and it can't kill. "" when one was treated, else why not.
## 0.89: with a fitting dose in hand (Remedies.in_hand: the healer's pack; `from_home`, the stores at
## home too, for the household's care and a call answered off the map) the window is
## Remedies.IN_HAND_WINDOW wider and the case runs IN_HAND_QUICK of its stage (`quick`); the dose
## is used. Not for a spell's mending.
static func treat(world, defs, healer, e, by_spell := "", from_home := false) -> String:
	if e.conditions.is_empty():
		return "%s isn't sick." % e.name
	var Remedies = Lazy.l("res://sim/systems/remedies.gd")
	var hand: Array = Remedies.in_hand(world, defs, healer, true, from_home) if by_spell == "" else []
	var wide: float = Remedies.IN_HAND_WINDOW if not hand.is_empty() else 1.0
	var done := []
	var late := []
	var hard := []
	for c in e.conditions:
		if c.get("treated", false):
			continue
		var d: Dictionary = defs.get_def("diseases", c.id)
		if by_spell == "" and not skilled(healer, d):   # 1.7 (healers_go_to): it takes a practised healer
			hard.append(d)
			continue
		if world.time - int(c.since) <= int(float(d.treat_within_days) * Clock.DAY * maxf(treat_mult(world, defs, e), treat_mult(world, defs, healer)) * wide):   # 0.40: in or beside an infirmary, half as late again
			c["treated"] = true
			done.append(c.id)
			var data := {"disease": c.id, "by": healer.id}
			if by_spell != "":
				data["spell"] = by_spell
			if not hand.is_empty():
				c["quick"] = 1
				data["dose"] = String(hand[1])
			world.record("treated", [e.id, healer.id], data, e.id == world.pc)
		else:
			late.append(String(d.label).to_lower())
	if done.is_empty() and late.is_empty() and not hard.is_empty():
		return past_skill(healer, hard)
	if done.is_empty():
		return "Too late: %s has run too far to treat." % ", ".join(PackedStringArray(late))
	Remedies.use_in_hand(world, hand)
	return ""


## 1.7 (healers_go_to): why `healer` can't treat these (diseases' or injuries' data): what it takes.
static func past_skill(healer, what: Array) -> String:
	var names := PackedStringArray()
	var need := 1.0
	for d in what:
		names.append(String(d.label).to_lower())
		need = maxf(need, level_for(d))
	return "%s takes a practised healer: Medicine %d, and %s has %d." % [_first_up(Lazy.l("res://sim/core/words.gd").and_list(names)),
			int(need), healer.name, int(float(healer.skills.get("medicine", 0.0)))]


static func _first_up(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1)


## Once a game day: the course of every case, the household's care, then who falls ill.
static func day(world, defs) -> void:
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own only)
	var everyone := []
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind == "person" and e.alive and not e.ai.has("undead"):   # (0.31+: the risen take no sickness)
			everyone.append(e)
	# 0.55: in the night's parts, a part's own people (a household whole), the catching read
	# off everyone as before
	var people: Array = everyone if Night.part == "" else everyone.filter(func(e): return Night.mine(e))
	if Night.part != "" and people.is_empty():
		return
	var pt := Prof.t()
	for e in people:
		_advance(world, defs, e)
		e.ai.erase(ABED)   # 0.95: the day's hours abed, read by the roll, begin again
	pt = Prof.lap("disease advance", pt)
	if Night.part == "":   # (the night has its own minute for it)
		Lazy.l("res://sim/systems/poison.gd").day(world, defs)   # 0.46: a poisoned store or well sickens its household
	_care(world, defs, people)
	pt = Prof.lap("disease care", pt)
	Lazy.l("res://sim/systems/remedies.gd").care(world, defs, people)
	pt = Prof.lap("disease remedies", pt)   # 0.46: a dose for the sick and hurt from the household's remedies
	# 0.46 (speed): who has each disease, in the people's order, kept up as people fall ill
	# below: contact is asked per person per disease, and asking everyone was a scan of the
	# living for each of them (O(n²) in a crowded century).
	# 0.50: what passes person to person goes along real contact (systems/contagion.gd); the
	# rest (a chill, the gripe) is caught by the cold and the hungry as before.
	if Night.part == "":
		Lazy.l("res://sim/systems/contagion.gd").day(world, defs, everyone)
	else:   # (a part's people, and every sick one: the catching reads no one else; see Contagion.day)
		Lazy.l("res://sim/systems/contagion.gd").day(world, defs, everyone.filter(func(e): return Night.mine(e) or not e.conditions.is_empty()), people)
	pt = Prof.lap("disease contagion", pt)
	for e in people:
		if e.alive:
			_expose(world, defs, e)
			if not e.conditions.is_empty() or e.ai.has("frail"):
				_frail(world, defs, e)
	pt = Prof.lap("disease expose", pt)


## Daily care: someone of the same place who knows medicine sees to a treatable case (their
## own too). The player character in the bubble asks for it instead (their call); away, or
## while the years pass, the household looks after everyone.
static func _care(world, defs, people: Array) -> void:
	var Sight = Lazy.l("res://sim/systems/sight.gd")   # 0.50: who can treat is one test, the reading's too
	# 0.50: a healer sees to so many a day (contagion.care_a_day + care_per_level a level of
	# Medicine), the case nearest the end of its window first; then the next best at home. An
	# outbreak swamps a lone healer, and those left over go untreated (an untended death is a
	# real one). A healer keeping away from the sick (Contagion.shunning) tends nobody.
	var cfg: Dictionary = defs.config.contagion
	var Contagion = Lazy.l("res://sim/systems/contagion.gd")
	var waiting := {}   # home -> [[window left, e]]
	for e in people:
		if not e.alive:
			continue
		var open := treatable(world, defs, e, Lazy.l("res://sim/systems/remedies.gd").IN_HAND_WINDOW)   # 0.89: a dose at hand widens the window (a case past the plain one is tried, and counts only if treated)
		if open.is_empty():
			continue
		if e.id == world.pc and e.tier == 1 and not world.skipping:
			continue
		var home := Places.home_id(world, e)
		if home == "" or e.ai.has("cure"):   # (1.7: gone to be healed elsewhere: systems/cure.gd)
			continue
		var left := INF
		var serious := 1   # 1.7: those who need the practised healer are seen to first, so the best healer's day isn't spent on chills
		for c in open:
			if level_for(defs.get_def("diseases", c.id)) > 1.0:
				serious = 0
			left = minf(left, float(defs.get_def("diseases", c.id).treat_within_days) * Clock.DAY * treat_mult(world, defs, e) - float(world.time - int(c.since)))
		if not waiting.has(home):
			waiting[home] = []
		waiting[home].append([left, e, serious])
	var homes: Array = waiting.keys()
	homes.sort()
	for home in homes:
		var queue: Array = waiting[home]
		queue.sort_custom(func(a, b): return a[2] < b[2] if a[2] != b[2] else (a[0] < b[0] or (a[0] == b[0] and a[1].id < b[1].id)))
		# 0.46 (learning): the best healer at home first (a household's medicine grows in its healer)
		var healers: Array = Places.members(world, home).filter(func(h): return h.alive and Sight.can_treat(h) and not Contagion.shunning(world, defs, h))
		healers.sort_custom(func(a, b): return float(a.skills.medicine) > float(b.skills.medicine) or (float(a.skills.medicine) == float(b.skills.medicine) and a.id < b.id))
		var hi := 0
		var seen := 0
		var care: float = 1.0 + maxf(0.0, Lazy.l("res://sim/systems/bent.gd").effect(world, defs, String(home), "care"))   # 0.54: a caring village's healers see to more
		for q in queue:
			while hi < healers.size() and seen >= int(floor((float(cfg.care_a_day) + float(cfg.care_per_level) * float(healers[hi].skills.medicine)) * care)):
				hi += 1
				seen = 0
			if hi >= healers.size():
				break
			if treat(world, defs, healers[hi], q[1], "", true) == "":
				seen += 1


static func _advance(world, defs, e) -> void:
	for c in e.conditions.duplicate():
		var d: Dictionary = defs.get_def("diseases", c.id)
		var stage: Dictionary = stage_def(defs, c)
		# In a deadly stage, untreated, each day there's a chance of pulling through anyway
		# (config disease.survive_chance_per_day): about a coin flip over the stage.
		var pulled_through: bool = not c.get("treated", false) and float(stage.get("effects", NONE).get("kills_after_days", 0.0)) > 0.0 \
				and world.rng.randf() < float(defs.config.disease.survive_chance_per_day) * Lazy.l("res://sim/systems/remedies.gd").pull_mult(world, e) / frail_mult(e)   # 0.46: a dose (systems/remedies.gd); 0.50: the frail pull through less
		# 0.39 (playtest: "fever survivable without a healer, give it a % chance to break without
		# any medicine. Make that realistic"): a stage with `breaks_per_day` may break on its
		# own, untreated: "the fever broke". Nursing counts: abed, warm and fed, half as likely
		# again; cold or hungry, half as likely.
		var bp := break_chance(world, defs, e, stage)
		if not pulled_through and not c.get("treated", false) and bp > 0.0 and world.rng.randf() < bp:
			pulled_through = true
		if not pulled_through and world.time - int(c.stage_since) < int(float(stage.days) * Clock.DAY * (Lazy.l("res://sim/systems/remedies.gd").IN_HAND_QUICK if int(c.get("quick", 0)) > 0 else 1.0)):   # 0.89: treated with a dose in hand, sooner over
			continue
		var last: bool = pulled_through or c.get("treated", false) or int(c.stage) >= d.stages.size() - 1
		if last:
			e.conditions.erase(c)
			if bool(d.get("immune_after", false)):
				var im: Array = e.ai.get("immune", [])
				if not c.id in im:
					im.append(c.id)
					e.ai["immune"] = im
			Lazy.l("res://sim/systems/contagion.gd").recovered(world, defs, e, String(c.id))   # 0.50: resisted for a while
			world.record("recovered", [e.id], {"disease": c.id}, e.id == world.pc)
		else:
			c["stage"] = int(c.stage) + 1
			c["stage_since"] = world.time
			world.record("worsened", [e.id], {"disease": c.id, "stage": stage_def(defs, c).id}, e.id == world.pc)


## The day's chance an untreated case in this stage breaks on its own (0 if the stage can't).
static func break_chance(world, defs, e, stage: Dictionary) -> float:
	var p := float(stage.get("effects", NONE).get("breaks_per_day", 0.0))
	if p <= 0.0:
		return 0.0
	var cold := is_cold(world, defs, e)
	var hungry := is_hungry(defs, e)
	# 0.40: lying in an infirmary (systems/buildings.gd): a cot and a healer's care, x recovery
	var cared: float = maxf(1.0, Lazy.l("res://sim/systems/buildings.gd").lying_in(world, defs, e, "recovery"))
	var dosed: float = Lazy.l("res://sim/systems/remedies.gd").break_mult(world, e) / frail_mult(e)   # 0.46: a dose of a remedy (systems/remedies.gd); 0.50: the frail less often
	if cold or hungry:
		return minf(1.0, p * BREAK_NEGLECTED * cared * dosed)
	return minf(1.0, p * nursed_mult(abed_hours(world, defs, e, cared)) * cared * dosed)   # 0.95: warm, fed, and the day spent abed


## 0.95: the nursing a day's `hours` abed is worth: 1 to BREAK_NURSED (ABED_FROM to ABED_FULL hours).
static func nursed_mult(hours: int) -> float:
	return 1.0 + (BREAK_NURSED - 1.0) * clampf(float(hours - ABED_FROM) / float(ABED_FULL - ABED_FROM), 0.0, 1.0)


## 0.95: the hours `e` has lain abed today (`ai.abed`); away or in a skip, the bedridden with a bed
## or a cot (`cared` > 1: an infirmary) count ABED_FULL.
static func abed_hours(world, defs, e, cared := 1.0) -> int:
	var h := int(e.ai.get(ABED, 0))
	if (world.skipping or e.tier != 1) and bedridden(defs, e) and (e.bed != null or cared > 1.0):
		h = maxi(h, ABED_FULL)
	return h


## 0.95: whether `e` is abed now: asleep, resting, or idle (not walking or at work) on their own bed's
## tile, or on the floor of an infirmary (Buildings.lying_in).
static func abed(world, defs, e) -> bool:
	if e.pos == null or not e.alive:
		return false
	if e.action != null and not String(e.action.get("type", "")) in ["sleep", "relax", "stop"]:
		return false
	if e.bed != null and e.pos == e.bed:
		return true
	return Lazy.l("res://sim/systems/buildings.gd").lying_in(world, defs, e, "recovery") > 0.0


## 0.95: an hour's look (Sim.minute_step, the first minute of each game hour, for the sick only): one
## more hour abed today when they are.
static func abed_hour(world, defs, e) -> void:
	if abed(world, defs, e):
		e.ai[ABED] = mini(24, int(e.ai.get(ABED, 0)) + 1)


## A roll per disease they could catch: the daily chance from the data, by their state (0.50:
## contact is Contagion.day's; this is the base, the cold and the hungry).
static func _expose(world, defs, e) -> void:
	var cold := is_cold(world, defs, e)
	var hungry := is_hungry(defs, e)
	for id in defs.listed("diseases"):
		if has(e, id) or immune(e, id):
			continue
		var d: Dictionary = defs.get_def("diseases", id)
		var catch: Dictionary = d.catch
		var chance: float = float(catch.base_per_day)
		if cold:
			chance += float(catch.cold_per_day)
		if hungry:
			chance += float(catch.hungry_per_day)
		if chance > 0.0 and world.rng.randf() < chance:
			fall_ill(world, defs, e, id)


## Below the warmth need's first stage: felt temperature is what matters, not the season.
static func is_cold(world, defs, e) -> bool:
	var t: Array = _first_stage(defs)[0]
	return not t.is_empty() and float(e.needs.get(t[0], 100.0)) < float(t[1])


static func is_hungry(defs, e) -> bool:
	var t: Array = _first_stage(defs)[1]
	return not t.is_empty() and float(e.needs.get(t[0], 100.0)) < float(t[1])


## 0.46 (speed): [[need, its first stage's level] for warmth (the first need driven by exposure),
## the same for food (the first satisfied by nutrition)], [] where there's none or it has no
## stages. Fixed by the data; is_cold and is_hungry are asked per person per day.
static var _first_defs = null
static var _first := []

static func _first_stage(defs) -> Array:
	if _first_defs != defs:
		var cold := []
		var hungry := []
		var cold_done := false
		var hungry_done := false
		for id in defs.ids("needs"):
			var d: Dictionary = defs.get_def("needs", id)
			if not cold_done and d.change.driver == "exposure":
				cold_done = true
				if not d.stages.is_empty():
					cold = [id, float(d.stages[0].at_or_below)]
			if not hungry_done and d.get("satisfied_by", "") == "nutrition":
				hungry_done = true
				if not d.stages.is_empty():
					hungry = [id, float(d.stages[0].at_or_below)]
		_first = [cold, hungry]
		_first_defs = defs
	return _first




# --- the AI --------------------------------------------------------------------------------

## Too sick to work: the AI keeps them in bed by the hearth.
## 0.96 (the designer: "Almanac disease pages list how to treat it"): how a sickness is treated, in
## plain words, a line a way, all read from the data: a healer with Medicine in its window (and an
## infirmary's, and a dose in hand's), lying abed, the remedies that work on it, the gods' answered
## prayers, and what spells do and don't. Pure: the almanac's page and the checks read it.
static func treatment_lines(defs, id: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not defs.has("diseases", id):
		return out
	var d: Dictionary = defs.get_def("diseases", id)
	var breaks := false
	var kills := false
	for st in d.get("stages", []):
		var fx: Dictionary = st.get("effects", NONE)
		breaks = breaks or float(fx.get("breaks_per_day", 0.0)) > 0.0
		kills = kills or float(fx.get("kills_after_days", 0.0)) > 0.0
	var Words = Lazy.l("res://sim/core/words.gd")
	var Remedies = Lazy.l("res://sim/systems/remedies.gd")
	# a healer
	var win := float(d.get("treat_within_days", 0.0))
	var inf := ""
	var inf_mult := 1.0
	var cot := ""
	var cot_mult := 1.0
	for sid in defs.ids("structures"):
		var fx: Dictionary = defs.get_def("structures", sid).get("effects", NONE)
		if float(fx.get("treat_window", 0.0)) > inf_mult:
			inf_mult = float(fx.treat_window)
			inf = String(defs.get_def("structures", sid).label).to_lower()
		if float(fx.get("recovery", 0.0)) > cot_mult:
			cot_mult = float(fx.recovery)
			cot = String(defs.get_def("structures", sid).label).to_lower()
	if win > 0.0:
		var extra := PackedStringArray()
		if inf != "":
			extra.append("in or beside an %s" % inf if inf.substr(0, 1) in ["a", "e", "i", "o", "u"] else "in or beside a %s" % inf)
		extra.append("with a dose that works on it in hand")
		out.append("A healer: someone %s can treat it in its first %s%s. Treated in time, it goes no further and can't kill." % [
				"taught Medicine" if level_for(d) <= 1.0 else "with Medicine %d" % int(level_for(d)), _days_words(win), (" (later still %s)" % Words.or_list(extra)) if not extra.is_empty() else ""])
	# lying abed
	if breaks:
		out.append("Rest: lying abed (in your own bed or a cot) more than %d hours a day, warm and fed, helps it break: half as often again at %d hours or more. Cold or hungry, it breaks half as often.%s" % [
				ABED_FROM, ABED_FULL, (" In an %s it breaks %s as often." % [cot, "twice" if is_equal_approx(cot_mult, 2.0) else "%.1fx" % cot_mult]) if cot != "" else ""])
	# remedies
	var cure := PackedStringArray()
	var help_break := PackedStringArray()
	var help_pull := PackedStringArray()
	for iid in defs.ids("items"):
		if not Remedies.is_remedy(defs, iid):
			continue
		var r: Dictionary = Remedies.spec(defs, iid)
		var nm := String(defs.get_def("items", iid).label).to_lower()
		if id in r.get("cures", []):
			cure.append(nm)
		if breaks and float(r.get("breaks", 1.0)) > 1.0:
			help_break.append(nm)
		elif kills and float(r.get("pulls_through", 1.0)) > 1.0:
			help_pull.append(nm)
	if not cure.is_empty():
		out.append("A cure: %s purges it outright." % Words.or_list(cure))
	if not help_break.is_empty():
		out.append("Remedies: %s %s it break%s." % [Words.and_list(help_break), "helps" if help_break.size() == 1 else "each help", ", and the sinking pull through" if kills else ""])
	elif not help_pull.is_empty():
		out.append("Remedies: %s %s the sinking pull through." % [Words.and_list(help_pull), "helps" if help_pull.size() == 1 else "each help"])
	# the gods
	var Gods = Lazy.l("res://sim/systems/gods.gd")
	for gid in Gods.ids(defs):
		if String(Gods.god(defs, gid).get("answer", NONE).get("kind", "")) == "heal":
			out.append("Prayer: %s, answering a follower's prayer, can make the household's sick well." % Gods.name_of(defs, gid))
	# spells
	var wound := PackedStringArray()
	for sp in defs.ids("spells"):
		var t := String(defs.get_def("spells", sp).get("effect", NONE).get("type", ""))
		if t in ["mend", "knit"]:
			wound.append(String(defs.get_def("spells", sp).label))
	if not wound.is_empty():
		out.append("Spells: none cures a sickness; %s heal%s wounds, not this." % [Words.and_list(wound), "s" if wound.size() == 1 else ""])
	return out


static func _days_words(days: float) -> String:
	var n := roundi(days)
	return "day" if n == 1 else "%d days" % n


static func bedridden(defs, e) -> bool:
	return capacity_mult(defs, e) <= 0.5


## A housemate who knows medicine treats a sick person beside them (a reflex, like a mend).
## The command to do, or {}.
static func reflex(world, defs, e) -> Dictionary:
	if float(e.skills.get("medicine", 0.0)) < 1.0 or e.pos == null or e.tier != 1:
		return {}
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o == e or o.kind != "person" or not o.alive or o.pos == null or o.tier != 1 or o.ai.has("cure"):   # (1.7: who came to be healed is seen to for the pay, or not: systems/cure.gd)
			continue
		if maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y)) > 1:
			continue
		if treatable(world, defs, o).any(func(c): return skilled(e, defs.get_def("diseases", c.id))):
			return {"type": "treat", "target": o.id}
	return {}
