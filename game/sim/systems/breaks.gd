extends RefCounted
## Mental breaks (design 4.3). Below person.break_below_mood a person may break, more
## likely the lower their mood. During a break the AI pursues only food, water, warmth and
## sleep, and ignores bonds and obligations. It lasts at least break_min_hours (more for a
## worse mood) and until those needs are met; then a relief mood keeps it from looping.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")

## The needs a break pursues: survival only.
const SURVIVAL_DRIVERS := ["constant", "exposure", "awake"]


## Once a game minute for each living person.
static func tick(world, defs, e, seconds: int) -> void:
	if not e.moodlets.is_empty():   # (0.49: most have none: no new list made for nothing)
		e.moodlets = e.moodlets.filter(func(m): return m.until > world.time)
	var cfg: Dictionary = defs.config.person
	if e.in_break:
		if world.time >= int(e.break_state.until) and survival_met(defs, e):
			e.in_break = false
			Social.add_moodlet(world, e, cfg.relief_mood, cfg.relief_hours, "the break has passed")
			world.record("break_ended", [e.id], {"hours": float(world.time - int(e.break_state.since)) / Clock.HOUR})
			e.break_state = {}
		return
	var mood := Needs.mood(defs, e)
	var below: float = cfg.break_below_mood
	if mood >= below:
		return
	var per_hour: float = cfg.break_chance_per_hour * (below - mood) / below * Lazy.l("res://sim/systems/body.gd").break_mult(e) * Lazy.l("res://sim/systems/peoples.gd").break_mult(defs, e)   # 0.31: Willpower steadies; the peoples: dwarves are hard to break
	if world.rng.randf() < per_hour * seconds / Clock.HOUR:
		if Lazy.l("res://sim/systems/magic.gd").steadied(world, defs, e):
			return   # 0.64: within a friend's Steadfast no break starts
		start(world, defs, e, mood)


static func start(world, defs, e, mood: float) -> void:
	var cfg: Dictionary = defs.config.person
	var worst := Needs.worst(defs, e)
	var why := "too much to bear"
	var need := ""
	if not worst.is_empty():
		need = worst[0]
		why = String(worst[1].get("label", worst[1].id)).to_lower()
	var severity: float = clampf((cfg.break_below_mood - mood) / cfg.break_below_mood, 0.0, 1.0)
	var hours: float = cfg.break_min_hours * (1.0 + severity)
	e.in_break = true
	e.break_state = {"since": world.time, "until": world.time + int(hours * Clock.HOUR), "why": why, "need": need}
	if e.action != null and e.action.type != "sleep":
		e.action = null
	# Commitments made to others are dropped: broken promises.
	if e.ai.has("commit"):
		var c: Dictionary = e.ai.commit
		for b in Social.bonds_between(world, e.id, int(c.get("for", -1))):
			Social.broke(world, defs, b, e.id, c.get("kind", "promise"))
			break
		e.ai.erase("commit")
	world.record("break_started", [e.id], {"why": why, "need": need, "hours": hours}, e.id == world.pc)


## Food, water and warmth are out of their deprivation stages, and they're not exhausted.
static func survival_met(defs, e) -> bool:
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		# 0.35 (the player's world: Corbin's break never ended, because "thirsty" begins at 80 and
		# nobody bedridden drinks before it's worse): met means no need is bad enough to sap
		# their strength (a stage with a capacity effect), as it always meant for rest.
		if d.change.driver in SURVIVAL_DRIVERS and Needs.stage_of(defs, e, id).get("effects", {}).has("capacity"):
			return false
	return true
