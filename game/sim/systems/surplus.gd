extends RefCounted
## 1.0: villages beyond subsisting (ask `village_surplus`; the designer, 2026-12-22: "A village well
## past enough food (Broadham: 766 dried berries, ~50 days) wants something beyond subsisting").
## Four parts, each a continuous function of the world, the same in every tier (the bubble's AI and
## the hourly tier through AI.choose, the day step and tier 3 through Chronicle._member_day), for
## every household but the player's own where it spends the stores (the player's stores are the
## player's, as alms, rounds, and raises already have it):
##
##  1. Enough is enough (`reckon`, `taper`). A household's lasting food a head at home (Priorities'
##     count: food that keeps a month in full, the rest a quarter, every store at home), against
##     `enough_days` (30) x the lean-year multiplier (Years.store_mult) x the store bent's put-by, as
##     the food want has them. Past it the surplus strength `s` rises smoothly (smoothstep) to 1 over
##     `taper_days` (20) more, x the same multipliers. Food gathering and laying by are x (1 - s):
##     AI gather_food (the food want's and the share's) and preserve, so tier 2 too; the day step's
##     drying (pressing and not) and its food round, so tier 3 too.
##  2. Learn what the village lacks (`want_lesson`, `lesson_now`). On `lesson_chance` x s of days (a
##     hash of the place and the day: no world.rng), a household lacking a skill of `useful_skills`
##     (nobody of it at `has_level`, or `has_gated` for a taught skill), or the plan of a station an
##     aim of theirs wants (part 3) that nobody knows, sends one of its grown, free people to the
##     nearest teacher of another village within `reach` who could teach it (Fellowship.could_teach;
##     a plan: knowing it) and doesn't think ill of them. A lesson begun is seen through first. The
##     lesson (Fellowship.give: the same hours toward a taught skill, a plan's lesson, or practice)
##     is `lesson_hours` long and paid from the stores: lasting food beyond enough, the teacher's
##     favourite first, worth `fee_per_hour` an hour to the teacher (Trade.value), moved store to
##     store (nothing made or lost: the ledger stands). No pay, no lesson. In the bubble the seeker
##     walks there (AI seek_teacher with `paid`); in the hourly tier an hour's walk at a time; in
##     tier 3, the day step, or past `seek_days`, at once. The player pays a stranger the same way
##     (Requests' "pay_teach", from the pack).
##  3. Build up (`build_day`, `station_want`). On s of days (a hash), the household thinks itself
##     prosperous (Upgrades.want: a hut raised to a stone house when someone knows the plan), and an
##     aim whose skill works at a station the village lacks (smithing's forge, from the data: the
##     station most of the skill's processes need) wants it built when someone knows its plan
##     (Priorities' "building", AI plan_build, Chronicle._hut_plan); nobody knowing it is part 2's.
##  4. Trade the surplus (`trade_day`). On `trade_chance` x s of days (a hash), a parcel of the food
##     beyond enough (at most `trade_share` of it, and no more than the neighbour is short of) goes to
##     the neighbour within `reach` furthest under `short_days` a head (nearer likelier) that holds
##     something the household lacks: coin, iron, a tool none of it has, seed it is short of, or a
##     material a plan at home waits on. Priced at the middle of the two sides' worths (Trade.value,
##     the prices as they stood when the dealing began), made only when both sides gain and it is
##     worth `least_worth`; store to store both ways; `warmth` regard each way; a neighbour every
##     `rest_days`. Alms (Kindness.alms) are as they were.
## State (whole numbers and words, no format change): a seeker's `ai.seek_lesson` {t, k, until}; a
## student's `ai.paid_learn` (the key of a lesson begun); the place entity's `ai.surplus_at` (the day
## it was last traded with). Events `paid_lesson`, `paid_lesson_over`, `surplus_trade`.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")
const Features := preload("res://sim/core/features.gd")   # (tools only: "surplus" off, for a before and after)

const PRIORITIES := "res://sim/systems/priorities.gd"
const FELLOWSHIP := "res://sim/systems/fellowship.gd"
const KNOWLEDGE := "res://sim/systems/knowledge.gd"
const TRADE := "res://sim/systems/trade.gd"
const HEALER_AT := 5.0   # 1.7: the Medicine of a practised healer (the diseases' own `medicine`)
const REQUESTS := "res://sim/systems/requests.gd"
const PACTS := "res://sim/systems/pacts.gd"
const PLANS := "res://sim/systems/plans.gd"

const REFUSE_AT := -10.0      # a teacher thinking this little of the student, or a trader of the other household, won't deal
const SEEK_SCORE := 0.34      # the AI goal's pull by day when sent: among the household's other wants, below pressing needs
const SEEK_RISE := 0.12       # ... and more as the time runs out (0.46 at the end: over the wants, under a fire going out)
const WANT_U := 0.3           # a station's want (Upgrades.WANT_U, Buildings.WANT_U)
const SEED_KEEP := 8          # seed a household keeps of a kind (Rounds.SEED_KEEP)
const BUSY := ["trader", "undead", "raid", "sally", "follow", "abroad", "tithe", "round", "escort", "cure", "trip_goods", "calling",
		"visit", "commit", "wandering", "order", "summon", "trip", "seek_far", "prospect_far"]
const ROLL_LESSON := 1
const ROLL_BUILD := 2
const ROLL_TRADE := 3
const ROLL_HOUR := 4
const ROLL_ROUNDS := 5
const NONE := {}


static func cfg(defs) -> Dictionary:
	return defs.config.get("surplus", NONE)


# --- 1. how far past enough ----------------------------------------------------------------------

## The household of `home_id` against enough: {n, per, days (lasting food a head), enough (days),
## s (0..1), spare (nutrition beyond enough)}, or {} for no household (a band, nobody, a non-place).
## Kept for the game hour (as Priorities.of is, and forgotten with it on every save: `forget`, so a
## world loaded from a save reckons as the one saved goes on to); `fresh` works it out now (the day's
## lessons and trades, which spend what it reckons).
static var _cache := {}

static func forget(world) -> void:
	var me := "%d|" % world.get_instance_id()
	for k in _cache.keys():
		if String(k).begins_with(me):
			_cache.erase(k)


static func reckon(world, defs, home_id: String, fresh := false) -> Dictionary:
	var c := cfg(defs)
	if c.is_empty() or home_id == "" or Features.off.has("surplus") or Places.is_group_home(home_id) or not world.place_ids.has(home_id):
		return NONE
	var hour: int = world.time / Clock.HOUR
	var key := "%d|%s|%d" % [world.get_instance_id(), home_id, hour]
	if not fresh and _cache.has(key):
		return _cache[key]
	if _cache.size() > 256:
		var me := "%d|" % world.get_instance_id()
		for k in _cache.keys():
			var kh := int(String(k).get_slice("|", 2))
			if kh < hour - 48 or (kh < hour and String(k).begins_with(me)):
				_cache.erase(k)
		if _cache.size() > 4096:
			_cache.clear()
	var r := _reckon(world, defs, home_id, c)
	if not fresh:
		_cache[key] = r
	return r


static func _reckon(world, defs, home_id: String, c: Dictionary) -> Dictionary:
	var P = Lazy.l(PRIORITIES)
	var n: int = P.members(world, home_id).size()
	if n <= 0:
		return NONE
	var area: Rect2i = Places.area(world, home_id)
	var stores: Array = Places.stores(world, defs, area)
	var lasting: float = P.lasting_food(defs, [], stores) if not stores.is_empty() else 0.0
	var per: float = P._per_day(defs, "nutrition")
	var mult: float = float(Lazy.l("res://sim/systems/years.gd").store_mult(world, defs)) * (1.0 + maxf(0.0, float(Lazy.l("res://sim/systems/bent.gd").effect(world, defs, home_id, "store"))))
	var enough: float = float(c.enough_days) * mult
	var days: float = lasting / (per * float(n))
	var s: float = strength_at(days, enough, float(c.taper_days) * mult)
	return {"n": n, "per": per, "days": days, "enough": enough, "s": s, "spare": maxf(0.0, lasting - enough * per * float(n))}


## 0 at `enough` days or fewer, 1 at `enough + span` or more, smooth between.
static func strength_at(days: float, enough: float, span: float) -> float:
	return smoothstep(enough, enough + maxf(span, 0.001), days)


## How hard `home_id`'s household still works at food (1 - its surplus strength): 1 with no surplus.
static func taper(world, defs, home_id: String) -> float:
	if String(Lazy.l("res://sim/systems/projects.gd").of(world, home_id).get("k", "")) == "food":
		return 1.0   # 1.0 (systems/projects.gd): the village's project is more food laid by: no letting up
	var r := reckon(world, defs, home_id)
	return 1.0 - float(r.get("s", 0.0))


## `taper` for `e`'s home (1 for someone with none).
static func taper_of(world, defs, e) -> float:
	return taper(world, defs, Places.home_id(world, e))


## Whether `e` works at food (gathering it, laying it by) this game hour: always while the household
## has no surplus, never at the full surplus, between on `taper` of the hours (a hash of who and the
## hour: no draw on world.rng, the same after a reload). The bubble's and the hourly tier's AI.
## 1.0 (the designer, 2026-12-23: "cheese-making should carry on regardless, as production of trade
## goods"): laying by that makes a trade good (`trade_goods`, process ids) is never tapered.
static func makes_trade_good(defs, job: Dictionary) -> bool:
	return String(job.get("pid", "")) in cfg(defs).get("trade_goods", [])


static func works_at_food(world, defs, e) -> bool:
	var t := taper_of(world, defs, e)
	if t >= 1.0:
		return true
	if t <= 0.0:
		return false
	return roll(str(e.id), world.time / Clock.HOUR, ROLL_HOUR) < t


## The day step's and tier 3's share of `n` rounds of laying by: n x `taper`, the fraction one more
## round on that share of days (a hash of who and the day).
static func rounds_of(world, defs, e, n: int) -> int:
	var t := taper_of(world, defs, e)
	if t >= 1.0 or n <= 0:
		return n
	if t <= 0.0:
		return 0
	var x := float(n) * t
	return int(floor(x)) + (1 if roll(str(e.id), Clock.day(world.time), ROLL_ROUNDS) < x - floor(x) else 0)


## The day's chance for a place, 0..1: a hash of its id, the day, and what for (no draw on world.rng).
static func roll(pid: String, day: int, what: int) -> float:
	return float(absi(hash("surplus|%s|%d|%d" % [pid, day, what])) % 10007) / 10007.0


## Whether the household of `home_id` thinks of building up today (part 3): on s of days.
static func builds_up(world, defs, home_id: String) -> bool:
	var r := reckon(world, defs, home_id)
	return float(r.get("s", 0.0)) > 0.0 and roll(home_id, Clock.day(world.time), ROLL_BUILD) < float(r.s)


static func _pc_home(world) -> String:
	var pc = world.pc_entity()
	return Places.home_id(world, pc) if pc != null and pc.alive else ""


# --- the day (live from Night at 00:14, and Chronicle.day) ----------------------------------------

## Once a day: seekers past their time settled at once, then each household past enough (never the
## player's) may send for a lesson and trade a parcel with a neighbour.
static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	for e in world.living_people().duplicate():
		if e.ai.has("seek_lesson") and (world.skipping or world.time >= int(e.ai.seek_lesson.get("until", 0)) or e.tier >= 3):
			var t = world.entities.get(int(e.ai.seek_lesson.get("t", -1)))
			if t != null and t.alive:
				lesson_now(world, defs, e, t)
			e.ai.erase("seek_lesson")
	var pc_home := _pc_home(world)
	var today: int = Clock.day(world.time)
	for p in world.map.places:
		var pid := String(p.id)
		if pid == pc_home or not world.place_ids.has(pid):
			continue
		var r := reckon(world, defs, pid, true)
		var s: float = float(r.get("s", 0.0))
		if s <= 0.0:
			continue
		if roll(pid, today, ROLL_LESSON) < float(c.lesson_chance) * s:
			_send_for_lesson(world, defs, pid)
		if roll(pid, today, ROLL_TRADE) < float(c.trade_chance) * s:
			trade_day(world, defs, pid, r)


# --- 2. learning what the village lacks ----------------------------------------------------------

static func _folk(world, home_id: String) -> Array:
	return Lazy.l(PRIORITIES).members(world, home_id)


## Whether the household has `sk`: someone at `has_level` (a taught skill: `has_gated`).
static func has_skill(defs, folk: Array, sk: String) -> bool:
	var c := cfg(defs)
	var gated: bool = bool(defs.get_def("skills", sk).get("taught_gated", false))
	var at: float = float(c.get("has_gated", 1.0)) if gated else float(c.get("has_level", 5.0))
	for o in folk:
		if float(o.skills.get(sk, -1.0)) >= at:
			return true
	return false


## The skills of `useful_skills` nobody of the household has, in that order.
static func lacks(world, defs, home_id: String) -> Array:
	var folk := _folk(world, home_id)
	var out := []
	for sk in cfg(defs).get("useful_skills", []):
		if defs.has("skills", String(sk)) and not has_skill(defs, folk, String(sk)):
			out.append(String(sk))
	return out


## Whether `o` is free to go and learn: grown, not the player, not in a break, on no errand away.
static func free_to_learn(world, defs, o) -> bool:
	if o.id == world.pc or not o.alive or o.in_break or o.pos == null or not Lazy.l(FELLOWSHIP).of_an_age_to_learn(world, defs, o):
		return false
	for k in BUSY:
		if o.ai.has(k):
			return false
	return true


## What `what` is ({skill} or {plan: a knowledge key}) as one key: "skill:smithing", "structure:forge".
static func key_of(what: Dictionary) -> String:
	if what.has("spell"):
		return SPELL + String(what.spell)
	return ("skill:" + String(what.skill)) if what.has("skill") else String(what.get("plan", ""))


const SPELL := "spell:"
const HEAL_SPELLS := ["mend", "knit"]

## 1.7 (healers_know_magic): what the healers of a home who live for it would learn next, when nobody there can mend or
## knit by magic: magic itself, then the one and the other. [] where nobody heals for its own sake, or magic is hated.
static func healing_wanted(world, defs, home_id: String) -> Array:
	var folk := _folk(world, home_id)
	if folk.any(func(o): return HEAL_SPELLS.any(func(sp): return o.spells.has(sp))):
		return []
	var h = _best_healer(world, defs, folk)
	if h == null or not Lazy.l("res://sim/systems/bent.gd").teaches_spells(world, defs, h):
		return []
	if not h.skills.has("magic"):
		return ["skill:magic"]
	return HEAL_SPELLS.filter(func(sp): return Lazy.l("res://sim/systems/magic.gd").can_learn(defs, h, sp) == "").map(func(sp): return SPELL + sp)


## The best of `folk` at Medicine, if they can treat what takes a practised healer and live for it.
static func _best_healer(world, defs, folk: Array):
	var best = null
	for o in folk:
		if float(o.skills.get("medicine", 0.0)) >= HEALER_AT and Lazy.l("res://sim/systems/tend.gd").lives_for(o) \
				and (best == null or float(o.skills.medicine) > float(best.skills.medicine)):
			best = o
	return best


static func what_of(key: String) -> Dictionary:
	if key.begins_with(SPELL):
		return {"spell": key.trim_prefix(SPELL)}
	return {"skill": key.trim_prefix("skill:")} if key.begins_with("skill:") else {"plan": key}


## Whether `s` has what `key` teaches by now.
static func learned(world, defs, s, key: String) -> bool:
	var what := what_of(key)
	if what.has("skill"):
		return has_skill(defs, [s], String(what.skill))
	if what.has("spell"):
		return s.spells.has(String(what.spell))
	return Lazy.l(KNOWLEDGE).knows(world, defs, s, String(what.plan))


## The nearest teacher of `key` for `s` (of another village than `home_id`, its middle within
## `reach` of home's, not thinking ill of `s`; never the player, who is asked by hand), or null.
static func teacher_for(world, defs, s, key: String, home_id: String):
	var c := cfg(defs)
	var what := what_of(key)
	var Fellowship = Lazy.l(FELLOWSHIP)
	var Knowledge = Lazy.l(KNOWLEDGE)
	var from := Vector2(Places.area(world, home_id).get_center())
	var best = null
	var bd := INF
	for t in world.living_people():
		if t.id == world.pc or t.kind != "person" or not t.alive or t.pos == null or t.in_break or t.ai.has("undead") or t.ai.has("trader") or bool(t.hostile):
			continue
		var th := Places.home_id(world, t)
		if th == "" or th == home_id or Places.is_group_home(th) or not world.place_ids.has(th):
			continue
		if what.has("skill"):
			if not Fellowship.could_teach(defs, t, s, String(what.skill)):
				continue
		elif what.has("spell"):
			if not t.spells.has(String(what.spell)) or Lazy.l("res://sim/systems/magic.gd").can_learn(defs, s, String(what.spell)) != "" \
					or not Lazy.l("res://sim/systems/bent.gd").teaches_spells(world, defs, t):
				continue
		elif not Knowledge.knows(world, defs, t, String(what.plan)) or Knowledge.knows(world, defs, s, String(what.plan)):
			continue
		if Social.opinion(world, t.id, s.id) <= REFUSE_AT:
			continue
		var d: float = from.distance_to(Vector2(Places.area(world, th).get_center()))
		if d <= float(c.reach) and d < bd:
			best = t
			bd = d
	return best


## The lesson the household would send for: {s (the student), t (the teacher), k (the key)}, or {}.
## A lesson begun (`ai.paid_learn`) first; then the skills it lacks; then the plan of a station an
## aim wants that nobody knows (station_want's `plan`).
static func want_lesson(world, defs, home_id: String) -> Dictionary:
	var folk := _folk(world, home_id)
	for o in folk:
		var k := String(o.ai.get("paid_learn", ""))
		if k != "" and free_to_learn(world, defs, o):
			if learned(world, defs, o, k):
				o.ai.erase("paid_learn")
				continue
			var t = teacher_for(world, defs, o, k, home_id)
			if t != null:
				return {"s": o, "t": t, "k": k}
	var keys := []
	var sw := station_want(world, defs, home_id, Places.area(world, home_id), folk)
	if sw.has("plan"):   # (an aim's station first: someone of them wants it now)
		keys.append(Lazy.l(KNOWLEDGE).structure_key(String(sw.plan)))
	for sk in lacks(world, defs, home_id):
		keys.append("skill:" + sk)
	keys.append_array(healing_wanted(world, defs, home_id))
	for k in keys:
		var s = _student(world, defs, folk, k)
		if s == null:
			continue
		var t = teacher_for(world, defs, s, k, home_id)
		if t != null:
			return {"s": s, "t": t, "k": k}
	return NONE


## Who of the household learns `key`: free, the best at the skill (a plan: at its building skill)
## first, ties by id.
static func _student(world, defs, folk: Array, key: String):
	var what := what_of(key)
	var sk := String(what.get("skill", ""))
	if what.has("spell") or sk == "magic":   # (1.7: the healer it is for)
		var h = _best_healer(world, defs, folk)
		return h if h != null and free_to_learn(world, defs, h) else null
	if sk == "":
		sk = String(defs.get_def("structures", Lazy.l(KNOWLEDGE).id_of(String(what.plan))).get("build", NONE).get("skill", "construction"))
	var best = null
	var bv := -INF
	for o in folk:
		if not free_to_learn(world, defs, o):
			continue
		var v := float(o.skills.get(sk, 0.0))
		if best == null or v > bv:
			best = o
			bv = v
	return best


static func _send_for_lesson(world, defs, pid: String) -> void:
	for o in _folk(world, pid):
		if o.ai.has("seek_lesson"):
			return   # (one seeker out at a time)
	var wl := want_lesson(world, defs, pid)
	if wl.is_empty():
		return
	var s = wl.s
	var t = wl.t
	var c := cfg(defs)
	if fee_items(world, defs, pid, t, fee(defs), reckon(world, defs, pid, true)).is_empty():
		return   # (nothing beyond enough the teacher would take: no lesson)
	if world.skipping or s.tier >= 3:
		s.ai["paid_learn"] = String(wl.k)
		s.ai["seek_lesson"] = {"t": int(t.id), "k": String(wl.k), "until": world.time}
		lesson_now(world, defs, s, t)
		s.ai.erase("seek_lesson")
		return
	s.ai["paid_learn"] = String(wl.k)
	s.ai["seek_lesson"] = {"t": int(t.id), "k": String(wl.k), "until": world.time + int(c.seek_days) * Clock.DAY}


## How much the errand pulls a seeker: `SEEK_SCORE`, rising by `SEEK_RISE` as its time runs out
## (the household sent them: it outweighs the everyday wants by the end).
static func seek_score(world, defs, e) -> float:
	var sl: Dictionary = e.ai.get("seek_lesson", NONE)
	var span: float = float(cfg(defs).get("seek_days", 2)) * Clock.DAY
	var left: float = float(int(sl.get("until", world.time)) - world.time)
	return SEEK_SCORE + SEEK_RISE * clampf(1.0 - left / span, 0.0, 1.0)


## The teacher a live seeker is walking to, or null (AI's seek_teacher, `paid`).
static func seeking(world, e):
	var sl: Dictionary = e.ai.get("seek_lesson", NONE)
	if sl.is_empty():
		return null
	var t = world.entities.get(int(sl.get("t", -1)))
	if t == null or not t.alive or t.pos == null:
		e.ai.erase("seek_lesson")
		return null
	return t


## The hourly tier's seeker (Tiers.step_needs, before the hour's anchor at home): by day, with no
## body need pressing, an hour's walk toward the teacher, the lesson once beside them. True when
## the hour went on it.
static func hour_away(world, defs, e) -> bool:
	if e.in_break or Clock.daylight(world.time, defs.config.calendar) <= 0.0 or not Lazy.l("res://sim/systems/breaks.gd").survival_met(defs, e):
		return false
	var t = seeking(world, e)
	if t == null:
		return false
	var Raids = Lazy.l("res://sim/systems/raids.gd")
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var to: Vector2i = Traits.door(world, defs, t, e.pos)   # 1.3.2: to the door of the building they are deep inside of
	e.pos = Raids._toward(world, e.pos, to if to.x >= 0 else t.pos, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e), defs)
	e.t2["activity"] = "travel"
	if Traits.at_door(world, defs, e, t):
		lesson_now(world, defs, e, t, true)
	return true


## What a lesson costs, in the teacher's worth.
static func fee(defs) -> float:
	var c := cfg(defs)
	return float(c.fee_per_hour) * float(c.lesson_hours)


## The food `home_id` would pay `worth` (to `payee`) with: {item: qty} of lasting food in its stores,
## the payee's dearest first (ties by id), no more nutrition than is beyond enough (`r`). {} when it
## can't be met.
static func fee_items(world, defs, home_id: String, payee, worth: float, r: Dictionary) -> Dictionary:
	if r.is_empty() or worth <= 0.0:
		return NONE
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	var have := {}
	for st in Places.stores(world, defs, Places.area(world, home_id)):
		for x in st.storage:
			if float(nut.get(x.item, 0.0)) > 0.0 and _keeps(defs, String(x.item)):
				have[String(x.item)] = int(have.get(String(x.item), 0)) + int(x.qty)
	return _pick_pay(world, defs, have, payee, worth, float(r.get("spare", 0.0)))


## What the player (or anyone paying from their pack) would pay `worth` with: coin and food that
## keeps from `payer`'s pack, the payee's dearest first. {} when it can't be met.
static func pack_fee(world, defs, payer, payee, worth: float) -> Dictionary:
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	var coin := _coin(defs)
	var have := {}
	for x in payer.inventory:
		var item := String(x.item)
		if item == coin or (float(nut.get(item, 0.0)) > 0.0 and _keeps(defs, item)):
			have[item] = int(have.get(item, 0)) + int(x.qty)
	return _pick_pay(world, defs, have, payee, worth, INF)


## `worth` to `payee` made up of `have` ({item: qty}), the payee's dearest first (ties by id), no
## more nutrition than `room`: {item: qty}, or {} when it falls short.
static func _pick_pay(world, defs, have: Dictionary, payee, worth: float, room: float) -> Dictionary:
	if worth <= 0.0 or have.is_empty():
		return NONE
	var Trade = Lazy.l(TRADE)
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	var held = Trade.memo
	if held == null:
		Trade.memo = {}   # (the prices as they stand while the pay is made up)
	var opts := []
	for item in have:
		var v: float = Trade.value(world, defs, payee, String(item))
		if v > 0.0:
			opts.append([v, String(item)])
	if held == null:
		Trade.memo = null
	opts.sort_custom(func(a, b): return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and String(a[1]) < String(b[1])))
	var left := worth
	var out := {}
	for o in opts:
		if left <= 0.0:
			break
		var item: String = o[1]
		var per: float = float(nut.get(item, 0.0))
		var n: int = mini(int(have[item]), ceili(left / float(o[0])))
		if per > 0.0:
			n = mini(n, int(floor(room / per)))
		if n <= 0:
			continue
		out[item] = n
		left -= float(o[0]) * n
		if per > 0.0:
			room -= per * n
	return out if left <= 0.0 else NONE


# --- the player's paid lesson (Requests' "pay_teach": parity) ---------------------------------------

## The skills `t` could teach `s` for pay: the useful skills Fellowship would let them teach.
static func paid_skills(defs, t, s) -> Array:
	var out := []
	for sk in cfg(defs).get("useful_skills", []):
		if defs.has("skills", String(sk)) and Lazy.l(FELLOWSHIP).could_teach(defs, t, s, String(sk)):
			out.append(String(sk))
	return out


## Why `t` won't give `s` a paid lesson in `sk` now, or "".
static func pay_refusal(world, defs, s, t, sk: String) -> String:
	if t.id == world.pc or t.ai.has("undead") or t.ai.has("trader"):
		return "%s doesn't teach for pay." % t.name
	if not Lazy.l(FELLOWSHIP).could_teach(defs, t, s, sk):
		return "%s can't teach you that." % t.name
	if Social.opinion(world, t.id, s.id) <= REFUSE_AT:
		return "%s won't teach you." % t.name
	var c = t.ai.get("commit")
	if c is Dictionary and String(c.get("kind", "")) == "teach" and int(c.get("for", -1)) == s.id and not Lazy.l(REQUESTS).lesson_over(world, c):
		return "%s is teaching you now: stay beside them." % t.name
	var busy: String = Lazy.l(REQUESTS).busy_words(world, defs, t)
	if busy != "":
		return busy
	if pack_fee(world, defs, s, t, fee(defs)).is_empty():
		return "%s would want coin or food that keeps for it, and you don't carry enough." % t.name
	return ""


## 1.7 (paid_lesson_says): the hours one paid lesson in `sk` gives `s`: a lesson far from their leanings sticks slower.
static func lesson_gives(defs, s, sk: String) -> float:
	var h := float(cfg(defs).lesson_hours)
	return h * float(Lazy.l("res://sim/systems/leanings.gd").mult(s, sk)) if hours_to_learn(defs, s, sk) > 0 else h


## The hours of lessons it takes `s` to learn `sk` at all; 0 for one they have, or that needs no teacher.
static func hours_to_learn(defs, s, sk: String) -> int:
	var d: Dictionary = defs.get_def("skills", sk)
	return int(d.teaching_hours_to_unlock) if bool(d.get("taught_gated", false)) and not s.skills.has(sk) else 0


## The paid lesson itself: the pay from `s`'s pack into the teacher's stores at home (their pack with none), then a
## lesson as any other. 1.7 (paid_lesson_takes_time; the designer: "it's just money for an instant boost in a skill ...
## it should probably take time like everything else"): the teacher is promised to them for `lesson_hours`
## (Requests.lesson_seconds: half that by the clock, as for a friend's lesson), which count as they stand by or practise
## (Sim._teach_tick). "" or why not; `said` gets what was paid and how long it takes, in plain words (paid_lesson_says).
static func pay_lesson(world, defs, s, t, sk: String, said := []) -> String:
	var why := pay_refusal(world, defs, s, t, sk)
	if why != "":
		return why
	var pay := pack_fee(world, defs, s, t, fee(defs))
	var th := Places.home_id(world, t)
	var to_place: bool = th != "" and world.place_ids.has(th) and not Places.stores(world, defs, Places.area(world, th)).is_empty()
	var Pacts = Lazy.l(PACTS)
	var paid := {}
	var keys: Array = pay.keys()
	keys.sort()
	for item in keys:
		var got: Dictionary = Inventory.take(s.inventory, String(item), int(pay[item]))
		if int(got.qty) <= 0:
			continue
		paid[item] = int(got.qty)
		if to_place:
			Pacts._into_stores(world, defs, th, String(item), got)
		else:
			Inventory.give(t.inventory, String(item), got)
	world.record("paid_lesson", [s.id, t.id], {"k": "skill:" + sk, "pay": paid, "from": Places.home_id(world, s), "to": th})
	var secs: int = Lazy.l(REQUESTS).lesson_seconds(float(cfg(defs).lesson_hours))
	t.ai["commit"] = {"kind": "teach", "for": s.id, "skill": sk, "since": world.time, "until": world.time + secs, "left": secs, "of": secs,
			"paid": 1, "was": int(float(s.skills.get(sk, 0.0)))}
	Lazy.l("res://sim/systems/claims.gd").touched(t)
	if t.action != null and String(t.action.type) in ["teach", "work", "build", "walk"]:
		t.action = null
	t.ai["next_think"] = 0
	t.ai["idle_until"] = 0
	said.append("%s took %s. Stay beside them for %d hours to learn." % [t.name, Lazy.l(TRADE).items_words(defs, paid), maxi(1, roundi(float(secs) / Clock.HOUR))])
	return ""


## A paid lesson is over (AI._commitment_done): what came of it, for the one who paid.
static func lesson_ended(world, defs, t, c: Dictionary) -> void:
	var s = world.entities.get(int(c["for"]))
	if s == null or not s.alive:
		return
	var sk := String(c.skill)
	world.record("paid_lesson_over", [s.id, t.id], {"skill": sk, "need": hours_to_learn(defs, s, sk), "hours": int(float(s.learning.get(sk, 0.0))),
			"was": int(c.get("was", 0)), "now": int(float(s.skills.get(sk, 0.0))), "short": 1 if int(c.get("left", 0)) > 0 else 0}, s.id == world.pc)


static func _keeps(defs, item: String) -> bool:
	var sp: Dictionary = defs.get_def("items", item).get("spoilage", NONE)
	return sp.is_empty() or float(sp.get("fresh_for_hours", 1e9)) >= Lazy.l(PRIORITIES).LASTING_HOURS


## Takes `items` from the stores of `from_id` into those of `to_id` (or the pack of `to` when it has
## no village). What moved.
static func move_goods(world, defs, from_id: String, to_id: String, items: Dictionary, to = null) -> Dictionary:
	var moved := {}
	var Pacts = Lazy.l(PACTS)
	var to_stores: bool = to_id != "" and world.place_ids.has(to_id) and not Places.stores(world, defs, Places.area(world, to_id)).is_empty()
	if not to_stores and to == null:
		return moved   # (nowhere to put it: nothing moves)
	var stores: Array = Places.stores(world, defs, Places.area(world, from_id))
	var keys: Array = items.keys()
	keys.sort()
	for item in keys:
		var want: int = int(items[item])
		for st in stores:
			if want <= 0:
				break
			var got: Dictionary = Inventory.take(st.storage, String(item), want)
			if int(got.qty) <= 0:
				continue
			want -= int(got.qty)
			moved[item] = int(moved.get(item, 0)) + int(got.qty)
			if to_stores:
				Pacts._into_stores(world, defs, to_id, String(item), got)
			else:
				Inventory.give(to.inventory, String(item), got)
	return moved


## The lesson itself: paid from `s`'s household's stores, then Fellowship's lesson of `lesson_hours`
## (the same as any lesson: hours toward a taught skill, a plan's, or practice). False if it can't be
## paid or the teacher has nothing to give now.
static func lesson_now(world, defs, s, t, walked := false) -> bool:
	var sl: Dictionary = s.ai.get("seek_lesson", NONE)
	var key := String(sl.get("k", s.ai.get("paid_learn", "")))
	s.ai.erase("seek_lesson")
	var home := Places.home_id(world, s)
	if key == "" or home == "" or t == null or not t.alive:
		return false
	if learned(world, defs, s, key):
		s.ai.erase("paid_learn")
		return false
	var what := what_of(key)
	if what.has("skill") and not Lazy.l(FELLOWSHIP).could_teach(defs, t, s, String(what.skill)):
		return false
	if what.has("plan") and not Lazy.l(KNOWLEDGE).knows(world, defs, t, String(what.plan)):
		return false
	if what.has("spell") and not t.spells.has(String(what.spell)):
		return false
	var pay := fee_items(world, defs, home, t, fee(defs), reckon(world, defs, home, true))
	if pay.is_empty():
		return false
	var sit: bool = walked and s.tier == 1 and t.tier == 1   # 1.7 (paid_lesson_takes_time): in sight they sit down to it
	if sit and t.action != null and not String(t.action.type) in ["walk", "work"]:
		if not sl.is_empty():
			s.ai["seek_lesson"] = sl   # (busy: they wait their turn, as long as their errand lasts)
		return false
	var paid := move_goods(world, defs, home, Places.home_id(world, t), pay, t)
	var data := {"k": key, "pay": paid, "from": home, "to": Places.home_id(world, t)}
	if walked:
		data["walked"] = true
	world.record("paid_lesson", [s.id, t.id], data)
	if sit:
		var hours := float(cfg(defs).lesson_hours)
		for x in [[s, t], [t, s]]:
			x[0].action = {"type": "chat", "with": x[1].id, "since": world.time, "until": world.time + Lazy.l(REQUESTS).lesson_seconds(hours),
					"lead": x[0] == s, "teach": what.duplicate(), "by": t.id, "hours": roundi(hours)}   # (Indoors.over gives it, at the end)
		return true
	Lazy.l(FELLOWSHIP).give(world, defs, t, s, what, float(cfg(defs).lesson_hours))
	if learned(world, defs, s, key):
		s.ai.erase("paid_learn")
	return true


# --- 3. building up --------------------------------------------------------------------------------

## The station most of `sk`'s processes need (ties by the data's order), or "".
static var _station_defs = null
static var _station_of := {}

static func skill_station(defs, sk: String) -> String:
	if _station_defs != defs:
		_station_defs = defs
		_station_of = {}
	if _station_of.has(sk):
		return _station_of[sk]
	var counts := {}
	var order := []
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var st := String(d.get("requires", NONE).get("station", ""))
		if st == "" or String(d.get("skill", "")) != sk:
			continue
		if not counts.has(st):
			order.append(st)
		counts[st] = int(counts.get(st, 0)) + 1
	var best := ""
	for st in order:
		if best == "" or int(counts[st]) > int(counts[best]):
			best = st
	_station_of[sk] = best
	return best


## The structure kinds with a station tag, in the data's order (those that need a plan first).
static func station_types(defs, tag: String) -> Array:
	var planned := []
	var free := []
	for id in defs.listed("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if tag in d.get("station_tags", []) and d.has("build"):
			(planned if bool(d.build.get("plan", false)) else free).append(id)
	return planned + free


## Part 3's station: for an aim of the household's whose skill works at a station the village lacks,
## {u, type, by} when one of them can lay it out, {plan: type} when nobody knows its plan (part 2's),
## or {}. Only on a day the household builds up (`builds_up`), never at the player's home.
static func station_want(world, defs, home_id: String, home: Rect2i, people: Array) -> Dictionary:
	if people.is_empty() or home_id == _pc_home(world) or not builds_up(world, defs, home_id):
		return NONE
	var Plans = Lazy.l(PLANS)
	var have := {}
	for st in Places.in_area(world, home):
		for tag in defs.get_def("structures", st.type).get("station_tags", []):
			have[tag] = true
	for pl in world.plans:
		if Lazy.l("res://sim/systems/building.gd").of_home(world, pl, home):
			for tag in defs.get_def("structures", String(pl.type)).get("station_tags", []):
				have[tag] = true   # (one planned already: being built)
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	for o in people:
		var g: Dictionary = o.ai.get("aim", NONE)
		if g.is_empty() or not defs.has("goals", String(g.get("id", ""))):
			continue
		var gd: Dictionary = defs.get_def("goals", String(g.id))
		if not String(gd.kind) in ["skill", "skill_level"]:
			continue
		var skills: Array = gd.get("skills", [])
		if skills.is_empty() and String(g.get("skill", "")) != "":
			skills = [String(g.skill)]
		for sk in skills:
			var tag := skill_station(defs, String(sk))
			if tag == "" or have.has(tag):
				continue
			for t in station_types(defs, tag):
				if Bent.against(world, defs, home_id, String(t)):
					continue
				var known := false
				for b in people:
					if b.id != world.pc and Plans.place_refusal(defs, b, String(t)) == "":
						return {"u": WANT_U, "type": String(t), "by": int(b.id)}
					known = known or Plans.knows(b, String(t))
				if Plans.needs_plan(defs, String(t)) and not known:
					return {"plan": String(t)}   # (known but nobody able to lay it out: their skill grows by doing, as anyone's)
	return NONE


# --- 4. trading the surplus ------------------------------------------------------------------------

## What `pid`'s household lacks that a neighbour may hold: {item: how many it would take}. Coin, iron,
## a tool none of it holds, seed under SEED_KEEP of a kind, a material a plan at home waits on.
static func lacking_goods(world, defs, pid: String) -> Dictionary:
	var area := Places.area(world, pid)
	var stacks: Array = Places.stock(world, defs, area)
	var n: int = maxi(1, _folk(world, pid).size())
	var out := {}
	out[_coin(defs)] = 1048576
	if defs.has("items", "iron"):
		out["iron"] = maxi(0, 2 * n - Inventory.count(stacks, "iron"))
	for id in defs.listed("items"):
		var d: Dictionary = defs.get_def("items", String(id))
		var tags: Array = d.get("tags", [])
		if "tool" in tags and Inventory.count(stacks, String(id)) == 0 and not d.has("weapon"):
			out[String(id)] = 1
		elif "seed" in tags:
			var short: int = SEED_KEEP - Inventory.count(stacks, String(id))
			if short > 0:
				out[String(id)] = short
	var B = Lazy.l("res://sim/systems/building.gd")
	for pl in world.plans:
		if B.of_home(world, pl, area):
			var miss: Dictionary = B.missing(defs, pl)
			for item in miss:
				var lack: int = int(miss[item]) - Inventory.count(stacks, String(item))
				if lack > 0:
					out[String(item)] = maxi(int(out.get(String(item), 0)), lack)
	for k in out.keys():
		if int(out[k]) <= 0:
			out.erase(k)
	return out


static func _coin(defs) -> String:
	return Lazy.l("res://sim/systems/far.gd")._coin(defs)


## What `pid` would part with of `item`: half (coin, iron, materials); a tool beyond one a head; seed
## beyond SEED_KEEP.
static func spare_of(world, defs, pid: String, item: String, stacks: Array) -> int:
	var have := Inventory.count(stacks, item)
	var tags: Array = defs.get_def("items", item).get("tags", [])
	if "seed" in tags:
		return maxi(0, have - SEED_KEEP)
	if "tool" in tags:
		return maxi(0, have - _folk(world, pid).size())
	return have / 2


## A trade of `pid`'s food beyond enough with a neighbour short of it, for what `pid` lacks (part 4).
## True when one was made.
static func trade_day(world, defs, pid: String, r: Dictionary) -> bool:
	var c := cfg(defs)
	var pc_home := _pc_home(world)
	var today: int = Clock.day(world.time)
	var mid := Vector2(Places.area(world, pid).get_center())
	var lack := lacking_goods(world, defs, pid)
	var best := {}
	var bs := 0.0
	for p in world.map.places:
		var oid := String(p.id)
		if oid == pid or oid == pc_home or not world.place_ids.has(oid):
			continue
		var pe = world.entities.get(int(world.place_ids[oid]))
		if pe == null or today - int(pe.ai.get("surplus_at", -1048576)) < int(c.rest_days):
			continue
		var d: float = mid.distance_to(Vector2(Places.area(world, oid).get_center()))
		if d > float(c.reach):
			continue
		var orr := reckon(world, defs, oid, true)
		if orr.is_empty() or float(orr.days) >= float(c.short_days) or Places.stores(world, defs, Places.area(world, oid)).is_empty():
			continue
		var stacks: Array = Places.stock(world, defs, Places.area(world, oid))
		var goods := {}
		for item in lack:
			var sp := mini(spare_of(world, defs, oid, String(item), stacks), int(lack[item]))
			if sp > 0:
				goods[String(item)] = sp
		if goods.is_empty():
			continue
		var sc: float = (float(c.short_days) - float(orr.days)) / float(c.short_days) / (1.0 + d / float(c.reach))
		if sc > bs:
			bs = sc
			best = {"id": oid, "r": orr, "goods": goods}
	if best.is_empty():
		return false
	return _deal(world, defs, pid, r, String(best.id), best.r, best.goods)


static func _deal(world, defs, pid: String, r: Dictionary, oid: String, orr: Dictionary, goods: Dictionary) -> bool:
	var c := cfg(defs)
	var Trade = Lazy.l(TRADE)
	var g = _folk(world, pid)[0]
	var rv = _folk(world, oid)[0]
	if Social.opinion(world, rv.id, g.id) <= REFUSE_AT or Social.opinion(world, g.id, rv.id) <= REFUSE_AT:
		return false
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	var want_nut: float = minf(float(r.spare) * float(c.trade_share), maxf(0.0, float(c.short_days) - float(orr.days)) * float(orr.per) * float(orr.n))
	if want_nut <= 0.0:
		return false
	var held = Trade.memo
	Trade.memo = {}
	# the food: lasting food of the giver's stores, the most held first (ties by id)
	var have := {}
	for st in Places.stores(world, defs, Places.area(world, pid)):
		for x in st.storage:
			if float(nut.get(x.item, 0.0)) > 0.0 and _keeps(defs, String(x.item)):
				have[String(x.item)] = int(have.get(String(x.item), 0)) + int(x.qty)
	var foods: Array = have.keys()
	foods.sort_custom(func(a, b): return int(have[a]) > int(have[b]) or (int(have[a]) == int(have[b]) and String(a) < String(b)))
	var food := {}
	var left := want_nut
	for item in foods:
		if left <= 0.0:
			break
		var n: int = mini(int(have[item]), ceili(left / float(nut[item])))
		food[item] = n
		left -= float(nut[item]) * n
	var mid_of := func(item: String) -> float:
		return 0.5 * (float(Trade.value(world, defs, g, item)) + float(Trade.value(world, defs, rv, item)))
	var f_mid := 0.0
	for item in food:
		f_mid += mid_of.call(String(item)) * int(food[item])
	# the goods: what the giver values most against the other's worth first (ties by id), to the food's worth
	var gl: Array = goods.keys()
	var ratio := {}
	for item in gl:
		ratio[item] = float(Trade.value(world, defs, g, String(item))) / maxf(0.001, float(Trade.value(world, defs, rv, String(item))))
	gl.sort_custom(func(a, b): return float(ratio[a]) > float(ratio[b]) or (float(ratio[a]) == float(ratio[b]) and String(a) < String(b)))
	var got := {}
	var g_mid := 0.0
	for item in gl:
		var um: float = mid_of.call(String(item))
		if um <= 0.0:
			continue
		var n: int = mini(int(goods[item]), int(floor((f_mid - g_mid) / um)))
		if n > 0:
			got[item] = n
			g_mid += um * n
	var ok := not got.is_empty() and g_mid >= float(c.least_worth)
	if ok and g_mid < f_mid:   # goods short of the food's worth: as much food as they pay for, no more
		var scale: float = g_mid / f_mid
		f_mid = 0.0
		for item in food.keys():
			food[item] = int(floor(int(food[item]) * scale))
			if int(food[item]) <= 0:
				food.erase(item)
			else:
				f_mid += mid_of.call(String(item)) * int(food[item])
		ok = not food.is_empty()
	var gains := [0.0, 0.0, 0.0, 0.0]   # giver: goods, food; receiver: food, goods (each by their own worth)
	if ok:
		for item in got:
			gains[0] += float(Trade.value(world, defs, g, String(item))) * int(got[item])
			gains[3] += float(Trade.value(world, defs, rv, String(item))) * int(got[item])
		for item in food:
			gains[1] += float(Trade.value(world, defs, g, String(item))) * int(food[item])
			gains[2] += float(Trade.value(world, defs, rv, String(item))) * int(food[item])
		ok = gains[0] >= gains[1] and gains[2] >= gains[3] and gains[2] >= float(c.least_worth)
	Trade.memo = held
	if not ok:
		return false
	var gave := move_goods(world, defs, pid, oid, food)
	var took := move_goods(world, defs, oid, pid, got)
	var pe = world.entities.get(int(world.place_ids[oid]))
	if pe != null:
		pe.ai["surplus_at"] = Clock.day(world.time)
	Social.shift(world, rv.id, g.id, float(c.warmth))
	Social.shift(world, g.id, rv.id, float(c.warmth))
	world.record("surplus_trade", [g.id, rv.id], {"from": pid, "to": oid, "gave": gave, "got": took})
	return true
