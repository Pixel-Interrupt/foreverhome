extends RefCounted
## What the player can do and no villager ever did (1.6, villagers_do_more; the designer's report, day after
## day: buildings, plants, snares, and spells that only the player used), each because somebody wants it.
##
## - A stone gate: a village with a stone wall and a plank gate in it, where somebody lives for building or
##   doesn't feel safe, has the gate raised to stone (systems/upgrades.gd: `upgrades_to`, for the player too).
## - A temple: a god's stone shrine raised to one where somebody lives for their faith, or is devout, and
##   TEMPLE_LEAST or more there follow the god (many more of them need nobody to push: Gods.shrine_want).
## - The snares: in the bubble the household's hunter walks its line of a morning, and takes what was caught
##   and sets the snare again with their own hands; what they don't get to by the next night is seen to as
##   anywhere away from the player (Snares._lines, which now says what was done, for the world report).
## - Spells, when one answers a need somebody has: somebody at home hurt is mended; a hurt that has set is
##   knitted by one who thinks the world of them; a store about to spoil is kept; somebody near breaking is
##   calmed, and a beast that means harm; a housemate chilled through is warmed; the dark is lit for whoever
##   keeps the watch; the restless dead by home are laid down. Each at its price to the caster and the land,
##   and never on land known strained but for a hurt (Strain.holds_back).
## Far sight stays the player's: it fills in a map, and nobody else keeps one.
##
## Driven by: Safety (the gate, the watch's light, the beast, and the dead), Purpose (the faithful, the
## builder, and the hunter), and the need of the one the spell is for: health, food, warmth, or mood.
## Over-optimised: a healer who mends everybody goes short of rest themselves, and a village that casts for
## every want strains its land until its spells go awry and its crops sour; a stone gate and a temple take
## the stone and the hands a hard winter wants.
## Ties and cost: Upgrades, Gods, Snares, Magic, Injuries, Strain, and Priorities' own test of a store worth
## keeping. A home is asked for a building when it wants no other; a spell is weighed once a day by those
## few who know one, and in the bubble by them once in REFLEX_MINUTES. State: `ai.snare_line`, the day somebody
## has their snares to go round; `ai.cast_at`, the hour they last cast for a beast or the dark.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const MAGIC := "res://sim/systems/magic.gd"
const INJURIES := "res://sim/systems/injuries.gd"
const PRIORITIES := "res://sim/systems/priorities.gd"
const UPGRADES := "res://sim/systems/upgrades.gd"
const SNARES := "res://sim/systems/snares.gd"
const STRAIN := "res://sim/systems/strain.gd"
const LONGING := "res://sim/systems/longing.gd"

const GOAL := "doing"
const TEMPLE_LEAST := 4     # followers of the god at home, with one of them pushing for it
const WEIGH_DAYS := 5       # the day step: a home weighs these buildings this often
const WANT_U := 0.3         # as any building raised to its better kind
const LINE := "snare_line"
const CAST_AT := "cast_at"
const LINE_SCORE := 0.32    # going round the snares: food and pelts already caught, before gathering more (0.3)
const CARE_SCORE := 0.42    # a cast for somebody hurt or breaking: over the chores, under any need of their own
const REFLEX_MINUTES := 5
const AGAIN_HOURS := 3      # after a cast at a beast or the dark, before another
const NONE := {}

static var off := false     # (for tools: villagers as they were)


# --- buildings -----------------------------------------------------------------------------------

## A stone gate or a temple this home would raise now: {u, type, by, on}, or {}.
static func raise_want(world, defs, home_id: String, home: Rect2i, people: Array) -> Dictionary:
	if off or home_id == "" or home.size == Vector2i.ZERO or people.is_empty() or Places.is_group_home(home_id) or not world.place_ids.has(home_id):
		return NONE
	if world.skipping and posmod(Clock.day(world.time) + home_id.hash(), WEIGH_DAYS) != 0:
		return NONE
	var pc = world.pc_entity()
	if pc != null and pc.alive and Places.home_id(world, pc) == home_id:
		return NONE   # (the player's home is theirs to raise)
	var U = Lazy.l(UPGRADES)
	var gates := []
	var shrines := []
	var stone_wall := false
	for s in Places.in_area(world, home.grow(1)):
		var d: Dictionary = defs.get_def("structures", String(s.type))
		if bool(d.get("gate", false)):
			if U.target(defs, String(s.type)) != "":
				gates.append(s)
		elif String(s.type).begins_with("stone_wall"):
			stone_wall = true
		elif int(d.get("god_shrine", 0)) == 2:
			shrines.append(s)
	var by = null
	if stone_wall and not gates.is_empty():
		by = _who_wants_gate(defs, people, world.pc)
		if by != null:
			var got := _raise(world, defs, home, by, gates)
			if not got.is_empty():
				return got
	for s in shrines:
		by = _who_wants_temple(defs, people, String(s.get("god", "")), world.pc)
		if by != null:
			var got := _raise(world, defs, home, by, [s])
			if not got.is_empty():
				return got
	return NONE


## Whoever at home feels least safe, or, all of them safe, one who lives for building.
static func _who_wants_gate(defs, people: Array, pc: int):
	var L = Lazy.l(LONGING)
	var best = null
	var most := 0.0
	var builder = null
	for o in people:
		if o.id == pc or not o.alive:
			continue
		var s: float = L.short_of(defs, o, "safety")
		if s > most:
			most = s
			best = o
		if builder == null and Lazy.l("res://sim/systems/wishes.gd").builds(defs, o):
			builder = o
	return best if best != null else builder


## A follower of `god` who lives for their faith or is devout, where TEMPLE_LEAST follow it.
static func _who_wants_temple(defs, people: Array, god: String, pc: int):
	if god == "":
		return null
	var G = Lazy.l("res://sim/systems/gods.gd")
	var n := 0
	var by = null
	for o in people:
		if o.id == pc or not o.alive or G.of(o) != god:
			continue
		n += 1
		if by == null and ("devout" in o.ai.get("traits", []) or String(Lazy.l("res://sim/systems/wishes.gd")._aim(defs, o).get("kind", "")) == "worship"):
			by = o
	return by if n >= TEMPLE_LEAST else null


## `on` raised by `by`, when the home is fed as for any raise and its materials can be had.
static func _raise(world, defs, home: Rect2i, by, on: Array) -> Dictionary:
	var U = Lazy.l(UPGRADES)
	var P = Lazy.l(PRIORITIES)
	var people: int = Places.members(world, Places.home_id(world, by)).size()
	if Places.food_at(world, defs, home) < U.FOOD_DAYS * P._per_day(defs, "nutrition") * people:
		return NONE
	for s in on:
		if U.refusal(world, defs, by, s) != "":
			continue
		var to: String = U.target(defs, String(s.type))
		if U.inputs(defs, String(s.type), to).keys().all(func(it): return Lazy.l("res://sim/systems/ai.gd").can_supply(world, defs, by, String(it), home)):
			return {"u": WANT_U, "type": to, "by": int(by.id), "on": int(s.id)}
	return NONE


# --- the snares ----------------------------------------------------------------------------------

## Snares._lines: whether `keeper`, played out in the bubble, is left the line to walk today: true once,
## then the night after sees to what they didn't.
static func walks_line(world, keeper, line: Array) -> bool:
	if off or keeper == null or keeper.tier != 1:
		return false
	var S = Lazy.l(SNARES)
	if keeper.ai.has(LINE) or keeper.in_break or not line.any(func(s): return not S.state(s) in ["set", "broke"]):
		keeper.ai.erase(LINE)
		return false
	keeper.ai[LINE] = Clock.day(world.time)
	return true


## The nearest of `e`'s household's sprung traps, or null.
static func _next_snare(world, e):
	var S = Lazy.l(SNARES)
	var best = null
	var bd := 1 << 30
	for s in S.all(world, ""):
		if S.state(s) in ["set", "broke"] or int(s.get("by", -1)) == int(world.pc) or not S.mine(world, e, s):
			continue
		var d: int = (S.pos_of(s) - e.pos).length_squared()
		if d < bd:
			bd = d
			best = s
	return best


# --- spells --------------------------------------------------------------------------------------

## The day's cast of one away from the player (Magic.day, once a day), for the first of what they can
## answer: a hurt, one that has set, a store about to turn, somebody breaking. One a day.
static func caster_day(world, defs, e) -> bool:
	if off or e.in_break or e.ai.has("undead"):
		return false
	var hid: String = Places.home_id(world, e)
	if hid == "" or Places.is_group_home(hid):
		return false
	var M = Lazy.l(MAGIC)
	var by_effect := _by_effect(defs, e)
	if by_effect.is_empty():
		return false
	var folk: Array = Places.members(world, hid)
	for k in ["mend", "knit"]:
		if by_effect.has(k) and M.affordable(defs, e, by_effect[k]):
			var who = _hurt(world, defs, e, folk, k, by_effect[k], false)
			if who != null:
				if M.pay(world, defs, e, by_effect[k], int(who.id)):
					M._effect(world, defs, e, by_effect[k], who)
				return true
	if by_effect.has("keep") and M.affordable(defs, e, by_effect.keep) and Lazy.l(PRIORITIES).can_keep(e) and not Lazy.l(STRAIN).holds_back(world, defs, e):
		var s = _store_to_keep(world, defs, hid, folk)
		if s != null:
			if M.pay(world, defs, e, by_effect.keep, int(e.id)):
				s["keep_until"] = world.time + int(float(M.effect_of(defs, e, by_effect.keep).hours) * Clock.HOUR)
			return true
	if by_effect.has("calm") and M.affordable(defs, e, by_effect.calm) and not Lazy.l(STRAIN).holds_back(world, defs, e):
		for o in folk:
			if o != e and o.alive and o.in_break and o.tier != 1:
				if M.pay(world, defs, e, by_effect.calm, int(o.id)):
					M.calm_person(world, defs, o, float(M.effect_of(defs, e, by_effect.calm).hours))
				return true
	return false


## {effect: spell} of the utility spells `e` has learned.
static func _by_effect(defs, e) -> Dictionary:
	var out := {}
	for id in e.spells:
		if defs.has("spells", id):
			var d: Dictionary = defs.get_def("spells", id)
			if String(d.kind) == "utility":
				out[String(d.effect.get("type", ""))] = String(id)
	return out


## Whom of `folk` `e` would `mend` or `knit` now: the worst hurt first, themselves among those they mend.
## `near`: in the bubble, one who can be walked up to.
static func _hurt(world, defs, e, folk: Array, k: String, spell: String, near: bool):
	var I = Lazy.l(INJURIES)
	var M = Lazy.l(MAGIC)
	if k == "knit" and (not I.sympathy(e).is_empty() or int(e.hp) <= int(M.hp_cost(defs, spell)) + 1):
		return null
	var gives := int(defs.get_def("spells", spell).effect.get("hp", 0))
	var best = null
	var worst := 0
	for o in folk:
		if not o.alive or o.ai.has("undead") or o.kind != "person" or (near != (o.tier == 1)) or (near and o.pos == null):
			continue
		var w := 0
		if k == "mend":
			var down := int(o.hp_max) - int(o.hp)
			w = down if down >= gives else 0
			if w == 0 and not o.injuries.is_empty() and not I.treatable(world, defs, o).is_empty():
				w = 1
		elif o != e and not o.injuries.is_empty() and not I.set_in(world, defs, o).is_empty() and I.treatable(world, defs, o).is_empty() \
				and Lazy.l("res://sim/systems/social.gd").opinion(world, e.id, o.id) >= M.KNIT_UNASKED:
			w = 1
		if w > worst:
			worst = w
			best = o
	return best


static func _store_to_keep(world, defs, hid: String, folk: Array):
	var P = Lazy.l(PRIORITIES)
	var area: Rect2i = Places.area(world, hid)
	var kt: Dictionary = P.keep_target(world, defs, area, folk.size(), P._per_day(defs, "nutrition"),
			1.0 + maxf(0.0, Lazy.l("res://sim/systems/bent.gd").effect(world, defs, hid, "keep")))
	return Lazy.l(UPGRADES).structure(world, int(kt.store)) if kt.has("store") else null


# --- the bubble ----------------------------------------------------------------------------------

## What of all this `e` could set out to do now, as options for a think.
static func options(world, defs, e, light: bool) -> Array:
	if off or e.tier != 1 or e.pos == null or e.id == world.pc:
		return []
	var out := []
	if light and e.ai.has(LINE) and int(e.ai[LINE]) >= Clock.day(world.time) - 1:
		var s = _next_snare(world, e)
		if s == null:
			e.ai.erase(LINE)
		else:
			out.append({"name": GOAL, "snare": int(s.id), "score": LINE_SCORE})
	if not e.spells.is_empty():
		var by_effect := _by_effect(defs, e)
		if by_effect.has("mend") or by_effect.has("knit") or by_effect.has("calm"):
			var folk: Array = Places.members(world, Places.home_id(world, e))
			for k in ["mend", "knit", "calm"]:
				if not by_effect.has(k) or not Lazy.l(MAGIC).affordable(defs, e, by_effect[k]):
					continue
				var who = null
				if k != "calm":
					who = _hurt(world, defs, e, folk, k, by_effect[k], true)
				elif not Lazy.l(STRAIN).holds_back(world, defs, e):
					for o in folk:
						if o != e and o.alive and o.tier == 1 and o.pos != null and o.in_break and not o.hostile and world.time < int(o.break_state.get("until", 0)):
							who = o
							break
				if who != null and who != e:   # (their own hurt is a reflex: Magic.reflex)
					out.append({"name": GOAL, "spell": by_effect[k], "to": int(who.id), "score": CARE_SCORE})
					break
	return out


## The goal: up to the snare, or to whoever the spell is for, and the work or the cast.
static func act(world, defs, e, goal: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if goal.has("snare"):
		var S = Lazy.l(SNARES)
		var s = Lazy.l(UPGRADES).structure(world, int(goal.snare))
		if s == null or S.state(s) == "set":
			return
		var fish: bool = String(s.type) == S.FISH
		var season: bool = Clock.season(world.time, defs.config.calendar) in S.SEASONS
		var pid := ("reset_" if season else "collect_") + ("fish_trap" if fish else "snare")
		var at: Vector2i = S.pos_of(s)
		if maxi(absi(e.pos.x - at.x), absi(e.pos.y - at.y)) <= 1:
			AI._do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
		else:
			AI._walk(world, defs, e, AI._beside(world, defs, s, e.pos))
		return
	var o = world.entities.get(int(goal.get("to", -1)))
	if o == null or not o.alive or o.pos == null:
		return
	var reach := maxi(1, int(Lazy.l(MAGIC).range_of(defs, e, String(goal.spell))))
	if maxi(absi(e.pos.x - o.pos.x), absi(e.pos.y - o.pos.y)) <= reach:
		var self_cast: bool = int(defs.get_def("spells", String(goal.spell)).get("range", 0)) <= 0
		AI._do(world, defs, e, {"type": "cast", "spell": String(goal.spell), "target": int(e.id if self_cast else o.id)})
	else:
		AI._walk(world, defs, e, Places.free_beside(world, Rect2i(o.pos, Vector2i.ONE), e.pos))


## Magic.reflex, after its own: a cast for what is right beside them.
static func reflex(world, defs, e) -> Dictionary:
	if off or e.in_break or e.pos == null or posmod(world.time / Clock.MINUTE + int(e.id), REFLEX_MINUTES) != 0:
		return NONE
	var by_effect := _by_effect(defs, e)
	if by_effect.is_empty():
		return NONE
	var M = Lazy.l(MAGIC)
	var again: bool = world.time / Clock.HOUR - int(e.ai.get(CAST_AT, -AGAIN_HOURS)) >= AGAIN_HOURS
	if again and by_effect.has("lay_to_rest") and not M.rest_targets(world, e, int(M.effect_of(defs, e, by_effect.lay_to_rest).radius)).is_empty():
		return _cast(world, defs, e, by_effect.lay_to_rest)
	if again and by_effect.has("calm") and M.calm_targets(world, defs, e, int(M.effect_of(defs, e, by_effect.calm).radius)).any(func(a): return a.hostile):
		return _cast(world, defs, e, by_effect.calm)
	if Lazy.l(STRAIN).holds_back(world, defs, e):
		return NONE
	if again and by_effect.has("light") and _keeps_watch(world, e):
		var Light = Lazy.l("res://sim/systems/light.gd")
		if Light.dark(world, defs) and not Light.lit_at(world, defs, e.pos):
			return _cast(world, defs, e, by_effect.light)
	if by_effect.has("warmth") and not M.glowing(world, e):
		var hid: String = Places.home_id(world, e)
		for o in world.living_people():
			if o != e and o.tier == 1 and o.pos != null and o.kind == "person" and maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y)) <= 1 \
					and Places.home_id(world, o) == hid and M._cold(world, defs, o):
				return _cast(world, defs, e, by_effect.warmth, false)
	return NONE


static func _keeps_watch(world, e) -> bool:
	return Lazy.l("res://sim/systems/trouble.gd").on_watch(world, e)


static func _cast(world, defs, e, spell: String, note := true) -> Dictionary:
	var M = Lazy.l(MAGIC)
	if not M.affordable(defs, e, spell) or M.can_cast(world, defs, e, spell, e) != "":
		return NONE
	if note:
		e.ai[CAST_AT] = world.time / Clock.HOUR
	return {"type": "cast", "spell": spell}
