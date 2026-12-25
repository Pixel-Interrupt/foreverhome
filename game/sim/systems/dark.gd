extends RefCounted
## Dark magic (design 4.2.2 "Dark magic", slice 6): paying a spell's cost from someone else's
## wellbeing instead of your own. The dark art is a spell-like entry in data/spells of kind
## "art": it has no effect and no cast cost of its own; knowing it, `cast {spell, from}` pays
## the spell's price from `from`'s need (Magic.pay with a payer) when they are within the
## art's `range`. It must not be an easy choice, and the price is a spiral built from the
## systems that exist rather than a punishment:
##   1. Learning it costs belonging: the art's learn cost is a modifier on the belonging need,
##      and a modifier on a from_bonds need scales what the bonds give (Needs.tick), so dark
##      mages are lonelier, and the lonely break more often.
##   2. Breaks use what you know: a dark caster in a mental break makes their reflex casts
##      (warmth when cold, mending when hurt) at the nearest person's expense, family and
##      housemates included (Magic.reflex's break path). Nothing restrains it.
##   3. Victims feel symptoms, not causes: the one drained gets `drained {need, amount}` and
##      a memory of who was near; no caster is named. Witnesses know: anyone awake within
##      WITNESS_WITHIN tiles of the caster thinks WITNESS_OPINION less of them, and the bond
##      conditions do the rest (a friendship ends below 0). Suspicion from patterns (`day`):
##      someone drained SUSPECT_DRAINS times within MEMORY_DAYS with the same person near both
##      times thinks SUSPECT_OPINION less of them and `suspects` them. Innocents who were
##      near twice are suspected too: that's suspicion.
## Taught like any spell, by a teacher who knows it, but only once the teacher's opinion of
## the student is at least TEACH_OPINION. Nothing here draws on world.rng: a dark cast and its
## consequences are a function of who stood where.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.82: magic.gd looked up (it preloads this file)
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")

## The shipped art's id (any spell of kind "art" works the same: art_of).
const ART := "dark_art"
## Anyone awake this close (tiles) to the caster sees a dark cast and knows.
const WITNESS_WITHIN := 4
const WITNESS_OPINION := -30.0
## Drained this many times (within MEMORY_DAYS) with the same person near each time: suspicion.
const SUSPECT_DRAINS := 2
const SUSPECT_OPINION := -10.0
const MEMORY_DAYS := 10
## A teacher passes the art on only to a student they think this much of.
const TEACH_OPINION := 60.0
const NONE := {}
const NO_ONE := []


# --- knowing ---------------------------------------------------------------------------------

static func is_art(defs, spell: String) -> bool:
	return defs.has("spells", spell) and defs.get_def("spells", spell).get("kind", "") == "art"


## The art `e` knows (the first by id), or "".
static func art_of(defs, e) -> String:
	var ids: Array = e.spells.duplicate()
	ids.sort()
	for id in ids:
		if is_art(defs, id):
			return id
	return ""


## How far away (tiles) someone can be made to pay: the art's range; 0 without one.
static func reach(defs, e) -> int:
	var art := art_of(defs, e)
	return Lazy.l("res://sim/systems/magic.gd").range_of(defs, e, art) if art != "" else 0   # 0.82: a modifier's longer draw


## "" if `caster` could make `payer` pay a spell's price in `need` now, else why not.
static func can_draw(_world, defs, caster, payer, need: String) -> String:
	if art_of(defs, caster) == "":
		return "%s doesn't know the hollow art." % caster.name
	if payer == null or payer.kind != "person":
		return "Draw on whom?"
	if payer == caster:
		return "To pay it yourself, cast it plainly."
	if not payer.alive:
		return "%s is dead." % payer.name
	if caster.pos == null or payer.pos == null or payer.tier != 1 or _dist(caster.pos, payer.pos) > reach(defs, caster):
		return "Go up to %s first." % payer.name
	if float(payer.needs.get(need, 100.0)) <= 0.0:
		return "%s has nothing left to draw on." % payer.name
	return ""


## 0.99 (stance_hollow_cast; the designer: "I want to drain my enemies and firebolt them", then "Let the
## player decide. Options are - Foes Only, Foes First, then Anyone, Foes First, then Me, Me Only", and
## beasts count as foes): who pays for a bolt in a fight, for one who knows the art. `ai.hollow_pay`;
## absent is "me" (as before the art had any part in a fight). A foe is the one struck, else anyone
## in the fight against the caster within the art's reach; a beast pays in HP (`BEAST_HP_PER`).
const FIGHT_PAY := ["me", "foes", "foes_any", "foes_me"]
const BEAST_HP_PER := 10.0   # a drain of 10 (a need's points) is 1 HP off a beast, never below 1 HP

static func fight_pay(defs, e) -> String:
	if art_of(defs, e) == "":
		return "me"
	var m := String(e.ai.get("hollow_pay", "me"))
	return m if FIGHT_PAY.has(m) else "me"


## Who pays for `spell` cast at `target` in a fight: an entity, null (the caster pays), or false
## (Foes only, and no foe in reach that could: no bolt this round).
static func fight_payer(world, defs, caster, target, spell: String):
	var mode := fight_pay(defs, caster)
	if mode == "me" or caster.pos == null:
		return null
	var need := String(defs.get_def("spells", spell).get("cast_cost", {}).get("need", ""))
	var r := reach(defs, caster)
	var best = null
	var best_d := 1 << 30
	for o in [target] + world.hostiles() + world.living_people():
		if o == null or o == caster or not o.alive or o.pos == null or o.tier != 1 or (o.kind != "person" and o.kind != "animal"):
			continue
		var d := _dist(caster.pos, o.pos)
		if d > r or not can_pay(o, need):
			continue
		if o != target and not _foe(world, caster, o):
			continue
		if o == target:
			return o   # the one struck first
		if d < best_d or (d == best_d and best != null and o.id < best.id):
			best = o
			best_d = d
	if best != null:
		return best
	if mode == "foes_any":
		for o in payers(world, defs, caster):
			if can_pay(o, need):
				return o
	return false if mode == "foes" else null


## Whether `o` has anything for the art to take: a person the need, a beast its HP above 1.
static func can_pay(o, need: String) -> bool:
	if o.kind == "animal":
		return int(o.hp) > 1
	return need == "" or float(o.needs.get(need, 100.0)) > 0.0


static func _foe(world, caster, o) -> bool:
	var c = o.combat
	if c is Dictionary and int(c.get("target", -1)) == caster.id:
		return true
	return Lazy.l("res://sim/systems/combat.gd").hostile_to(world, caster, o)


## The living people within the art's reach of `caster` (not the caster), nearest first,
## ties by id: who the Cast sheet offers, and who a break draws on.
static func payers(world, defs, caster) -> Array:
	var out := []
	var r := reach(defs, caster)
	if r <= 0 or caster.pos == null:
		return out
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o == caster or o.kind != "person" or not o.alive or o.pos == null or o.tier != 1:
			continue
		if _dist(caster.pos, o.pos) <= r:
			out.append(o)
	out.sort_custom(func(a, b):
		var da := _dist(caster.pos, a.pos)
		var db := _dist(caster.pos, b.pos)
		return da < db or (da == db and a.id < b.id))
	return out


# --- the drain -------------------------------------------------------------------------------

## After Magic.pay has taken `amount` of `need` from `victim` for `caster`'s `spell`: the
## victim's symptom (no caster named) and memory of who was near; the witnesses' knowledge.
static func drained(world, defs, caster, victim, spell: String, need: String, amount: float) -> void:
	world.record("drained", [victim.id], {"need": need if victim.kind == "person" else "hp", "amount": amount})
	var near := []
	var witnesses := []
	var art := art_of(defs, caster)   # 0.82: a modifier's hush: they must stand closer to see it
	var seen: int = WITNESS_WITHIN - (int(Lazy.l("res://sim/systems/magic.gd").mod_with(defs, caster, art, "hush").get("hush", 0)) if art != "" else 0)
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		var id: int = o.id
		if o == victim or o.kind != "person" or not o.alive or o.pos == null or o.tier != 1:
			continue
		if _dist(o.pos, victim.pos) <= WITNESS_WITHIN:
			near.append(id)  # who the victim remembers being around (the caster among them)
		if o != caster and _awake(o) and _dist(o.pos, caster.pos) <= seen:
			witnesses.append(o)
	if victim.kind == "person":   # (0.99: a beast drawn on in a fight remembers nothing to suspect by)
		var memory: Array = victim.ai.get("drained", [])
		memory.append({"t": world.time, "need": need, "near": near})
		victim.ai["drained"] = memory
	for o in witnesses:
		world.record("witnessed_dark", [o.id, caster.id], {"victim": victim.id, "spell": spell, "need": need},
				o.id == world.pc or caster.id == world.pc)
		Social.shift(world, o.id, caster.id, WITNESS_OPINION * Lazy.l("res://sim/systems/hollow.gd").unwilling(o))   # 0.86: less from one who has come round to it
		for b in Social.bonds_between(world, o.id, caster.id):
			Social.check_breaks(world, defs, b)


## Once a day (Sim.step at the day change; Chronicle.day): memories older than MEMORY_DAYS
## are forgotten, and anyone drained SUSPECT_DRAINS times since they last suspected someone,
## with that someone near each time, suspects them: opinion SUSPECT_OPINION, `suspects`.
static func day(world, defs) -> void:
	var horizon: int = world.time - MEMORY_DAYS * Clock.DAY
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind != "person" or not e.ai.has("drained"):
			continue
		var memory: Array = e.ai.drained.filter(func(m): return int(m.t) >= horizon)
		if memory.is_empty():
			e.ai.erase("drained")
			continue
		e.ai["drained"] = memory
		if not e.alive:
			continue
		if not Lazy.l("res://sim/systems/hollow.gd").suspects(defs, e):
			continue   # 0.86: one come round to the hollow art doesn't go looking for whom to blame
		var suspects: Dictionary = e.ai.get("suspects", {})
		var counts := {}
		for m in memory:
			for who in m.get("near", NO_ONE):
				if int(m.t) > int(suspects.get(str(int(who)), -1)):
					counts[int(who)] = int(counts.get(int(who), 0)) + 1
		var ids := counts.keys()
		ids.sort()
		for who in ids:
			if counts[who] < SUSPECT_DRAINS or not world.entities.has(who):
				continue
			var c = world.entities[who]
			if c.kind != "person" or not c.alive:
				continue
			Social.shift(world, e.id, who, SUSPECT_OPINION * Lazy.l("res://sim/systems/hollow.gd").unwilling(e))
			for b in Social.bonds_between(world, e.id, who):
				Social.check_breaks(world, defs, b)
			suspects[str(who)] = world.time
			world.record("suspects", [e.id, who], {"drains": counts[who]}, e.id == world.pc or who == world.pc)
		if not suspects.is_empty():
			e.ai["suspects"] = suspects


## The ids `e` has come to suspect, sorted (the screen).
static func suspected_by(e) -> Array:
	var out := []
	for k in e.ai.get("suspects", NONE):
		out.append(int(k))
	out.sort()
	return out


# --- words -----------------------------------------------------------------------------------

## What being drained of a need feels like, from how the need works: "chilled", "spent",
## "hungry", "parched", "alone".
static func symptom_words(defs, need: String) -> String:
	if not defs.has("needs", need):
		return "drained"
	var d: Dictionary = defs.get_def("needs", need)
	match d.change.driver:
		"exposure":
			return "chilled"
		"awake":
			return "spent"
		"from_bonds":
			return "alone"
	match d.get("satisfied_by", ""):
		"nutrition":
			return "hungry"
		"hydration":
			return "parched"
	return "drained"


static func _awake(e) -> bool:
	return e.action == null or e.action.type != "sleep"


static func _dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
