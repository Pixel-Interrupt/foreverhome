extends RefCounted
## The undead (0.31+; design 3: "undead only through an incredibly rare dark spell that
## almost certainly kills the learner. They have no needs and are driven by a Master/Thrall
## bond. Masterless undead become wandering threats.")
##
##  - The spell (`raise_thrall`, effect `raise`) can't be taught: it is worked out alone, by
##    someone who knows the dark art (`requires_art`). The attempt could once kill (the spell's
##    `learn_kills`, read by `seeking_kills`); since 0.57's re-pricing the spell sets none, so a
##    failed seeking costs what any failed experiment does, and wears off after a season.
##  - Cast on a body dead `within_days` or less (range 1): it rises, `ai.undead` {master},
##    a `thrall` bond to the caster, its old home and bonds let go, its needs and its life's
##    aims gone (`frozen`: Needs.tick leaves it be), full HP. Its regard for its master is 100,
##    so it keeps its obligation (defend) as surely as anything does. Anyone awake who sees
##    it done (within Dark.WITNESS_WITHIN) thinks the caster far less of them.
##  - Each day a thrall draws `drain_per_day` rest from its master: magic needs balance.
##  - A thrall follows its master; if the master dies, or the bond ends, it is masterless:
##    hostile, and it goes for the nearest living person within sight, else it wanders.
##    It is ended (dead for good) by being brought down: Strength 0, as anyone.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")

const SIGHT := 10
const SEEN_WITHIN := 4
const SEEN_COST := 40.0


static func is_undead(e) -> bool:
	return e != null and e.kind == "person" and e.ai.has("undead")


static func master_of(world, e):
	if not is_undead(e):
		return null
	var m = world.entities.get(int(e.ai.undead.get("master", -1)))
	return m if m != null and m.alive and not Social.bonds_between(world, e.id, m.id, "thrall").is_empty() else null


## 1.5 (guardian_fights; the designer, of an old guardian: "it just sort of stood there while I plinked it with
## my sling"): the risen with nobody's will over them (a ruin's guardian, the restless dead, a thrall whose master
## is gone) go at whoever they fight and never give ground. They fought in the stance everyone starts in, which
## holds its ground until a foe is at arm's length, and backs off when hurt. A thrall fights as its master's.
static func goes_in(world, e) -> void:
	if e.hostile and not e.combat.get("panic", false) and String(e.stance.get("intent", "")) != "aggressive" and master_of(world, e) == null:
		e.stance["intent"] = "aggressive"


## The thralls of a master.
static func thralls_of(world, m) -> Array:
	var out := []
	for b in Social.bonds_of(world, m.id, "thrall"):
		if int(b.b) == m.id:
			var t = world.entities.get(int(b.a))
			if t != null and t.alive:
				out.append(t)
	return out


## Why `caster` can't raise `body` with `spell` ("" if they can).
static func cannot_raise(world, defs, caster, body, spell: String) -> String:
	var eff: Dictionary = Lazy.l("res://sim/systems/magic.gd").effect_of(defs, caster, spell)   # 0.82: older dead, by a modifier
	if body == null or body.kind != "person":
		return "Raise whom?"
	if body.ai.has("young"):   # 0.84: a child who died is left in peace
		return "Not a child."
	if body.alive:
		return "%s is alive." % body.name
	if is_undead(body):
		return "%s is past raising." % body.name
	if world.time - int(body.died) > int(float(eff.within_days) * Clock.DAY):
		return "%s is too long dead." % body.name
	if body.pos == null or caster.pos == null or maxi(absi(body.pos.x - caster.pos.x), absi(body.pos.y - caster.pos.y)) > 1:
		return "Stand over the body."
	return ""


## The raising itself (Magic.cast has paid the price).
static func raise(world, defs, caster, body, spell: String) -> void:
	for b in world.bonds.duplicate():
		if (int(b.a) == body.id or int(b.b) == body.id) and b.type != "parent":   # 0.45: kin stay kin (the family view)
			world.bonds.erase(b)
			world.touch_bonds()
	world._home_cache = {}
	body.alive = true
	body.cause = ""
	body.action = null
	body.combat = {}
	body.hostile = false
	body.hp = int(body.hp_max)
	body.health = 100.0
	body.in_break = false
	body.break_state = {}
	body.conditions = []
	body.bed = null
	for n in body.needs:
		body.needs[n] = 100.0
	body.ai = {"undead": {"master": caster.id, "since": world.time, "spell": spell}}
	body.persistent = true
	body.tier = caster.tier
	Social.form(world, "thrall", body.id, caster.id, {}, true)
	world.opinions[Vector2i(body.id, caster.id)] = 100.0
	world.record("raised", [caster.id, body.id], {"spell": spell}, true)
	# Seen done: anyone awake and near thinks the caster far less of them.
	for id in world.entity_ids():
		var o = world.entities[id]
		if o.kind != "person" or not o.alive or o == caster or o == body or is_undead(o) or o.pos == null or caster.pos == null:
			continue
		if o.action != null and o.action.type == "sleep":
			continue
		if maxi(absi(o.pos.x - caster.pos.x), absi(o.pos.y - caster.pos.y)) <= SEEN_WITHIN:
			Social.shift(world, o.id, caster.id, -SEEN_COST * Lazy.l("res://sim/systems/hollow.gd").unwilling(o))   # 0.86: less from one come round to it
			world.record("witnessed_raising", [o.id, caster.id], {}, false)


## The chance an attempt to work out `spell` kills the one who seeks it (0 for most spells).
static func seeking_kills(defs, spell: String) -> float:
	return float(defs.get_def("spells", spell).get("learn_kills", 0.0))


## 0.64 (Magic's Dispel): the binding broken. The thrall bond ends and the thing is masterless:
## it turns at once, as `day` turns one whose master is gone.
static func unbind(world, _defs, t) -> void:
	for b in Social.bonds_of(world, t.id, "thrall"):
		world.bonds.erase(b)
	world.touch_bonds()
	if t.ai.has("undead"):
		t.ai.undead["master"] = -1
	if not t.hostile:
		t.hostile = true
		t.persistent = true
		world.record("thrall_turned", [t.id], {"dispelled": 1}, true)


## Once a day: each thrall draws on its master; a thrall whose master is gone turns.
static func day(world, defs) -> void:
	for id in world.entity_ids():
		var t = world.entities[id]
		if not is_undead(t) or not t.alive or t.ai.has("restless"):   # (1.6: one of the restless goes with the night: systems/restless.gd)
			continue
		var m = master_of(world, t)
		if m == null:
			if not t.hostile:
				t.hostile = true
				t.persistent = true
				world.record("thrall_turned", [t.id], {}, true)
			continue
		var spell := String(t.ai.undead.get("spell", "raise_thrall"))
		var drain: float = float(Lazy.l("res://sim/systems/magic.gd").effect_of(defs, m, spell).get("drain_per_day", 0.0)) if defs.has("spells", spell) else 0.0   # 0.82: a lighter leash, by the master's modifier
		if drain > 0.0 and m.needs.has("rest"):
			m.needs["rest"] = maxf(0.0, float(m.needs.rest) - drain)
		Lazy.l("res://sim/systems/hollow.gd").thrall_day(world, defs, t, m)   # 0.86: its draw taints the land; it weeds its master's fields


## A thrall's minute (AI.tick hands it over): at its master's heel, or, masterless, after
## the living. Returns true (the AI does nothing else for it).
static func tick(world, defs, e) -> bool:
	if not e.combat.is_empty():
		# 0.55: a thrall only standing ready (a hostile near, no foe engaged) goes with its master
		# once they are off; it stood its ground for good over a wolf that never came at it.
		var m = master_of(world, e)
		if m == null or m.pos == null or e.pos == null or not e.combat.get("hold", false) or e.combat.has("target") \
				or maxi(absi(m.pos.x - e.pos.x), absi(m.pos.y - e.pos.y)) <= 2:
			return true
		Lazy.l("res://sim/systems/combat.gd").leave_combat(world, e)
	# 0.50.3 (playtest: "no teleporting" for anything that moves this way): the minute's tiles are
	# taken a step at a time over the minute (Animals.begin_moves / end_moves; Sim steps them)
	var Animals = Lazy.l("res://sim/systems/animals.gd")
	var start = Animals.begin_moves(e)
	_minute(world, defs, e, Animals)
	Animals.end_moves(world, e, start)
	return true


static func _minute(world, defs, e, Animals) -> bool:
	if e.ai.has("restless"):
		Lazy.l("res://sim/systems/restless.gd").minute(world, defs, e)   # 1.6 (dead_unfinished): after whoever they came for
		return true
	var m = master_of(world, e)
	if m != null:
		if m.pos != null and e.pos != null and maxi(absi(m.pos.x - e.pos.x), absi(m.pos.y - e.pos.y)) > 2:
			Animals._move_toward(world, e, m.pos, 2)
		return true
	if not e.hostile:
		return true   # (turns at the day's turn)
	var prey = null
	var best := SIGHT + 1
	for id in world.entity_ids():
		var o = world.entities[id]
		if o.kind != "person" or not o.alive or is_undead(o) or o.pos == null or e.pos == null:
			continue
		var d: int = maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y))
		if d < best:
			best = d
			prey = o
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	if prey != null:
		if best <= 1:
			Combat.engage(world, defs, e, prey)
		else:
			Animals._move_toward(world, e, prey.pos, 1)
	else:
		Animals._wander(world, e, 1)
	return true
