extends RefCounted
## 0.43: sharing out the work (playtest: "Villagers 'swarm' tasks - every morning they all go OMG
## MILK THE GOATS... if someone is milking the goats, everyone else goes and does something
## else. However - if we're building a stone hut that takes 60 hours, everyone should chip in.
## So the allocation should be based on how long the task takes one person to do.")
##
## A job someone takes on is claimed: `ai.claim = {k, until[, a]}` on them (free-form, whole
## numbers and words: a reloaded world carries on exactly). `k` names the job:
##   plan:<id>                  labour on a building plan (pooled: many hands share it)
##   supply:<plan>:<item>       bringing a plan's materials (0.98: one pair of hands, SUPPLY_HANDS)
##   yield:<place>:<kind>       a household's animal chore, the whole herd of a kind (0.79: feeding and care are gone)
##   fodder:<place>:<item>      hay for the winter (pooled)
##   eggs:<place>               eggs set in the nest
##   field:<id>                 a round of work on a field (one round: one pair of hands)
## `a` is the animal being seen to, so a second pair of hands (a big herd) takes another.
##
## Others weigh a claimed job by the work left against the hands on it (`hands_for`): a job
## one person finishes within SHORT_HOURS takes one; past that, one more per HOURS_PER_HAND
## of work left, to MAX_HANDS. A job with as many as it takes is passed over and the next
## thing done instead. The player counts: what their hands are doing (`action_job`) is their
## claim. A claim ends when the claimant chooses again (the job done, given up, or a need
## pulling them off), at once when they sleep, fight or break, and by time at TTL whatever
## happens (a claim is renewed each time they think and choose the job again: every half
## hour while busy, every hour in the settlement tier).
##
## Both tiers go through AI.choose, so the rule is the same near the player and away. The
## day step (skipping) has its own whole-day allocation and no claims.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Entity := preload("res://sim/state/entity.gd")

const SHORT_HOURS := 2.0         # a job one person finishes within this is one person's job
const HOURS_PER_HAND := 4.0      # past it, one more pair of hands per this many hours of work left
const MAX_HANDS := 8
const SUPPLY_HANDS := 1          # 0.98 (pole_loop): a plan's item, one supplier (several took the same poles and put them back)
const LONG_PULL := 0.05          # a long building job short of hands weighs this much more in AI.choose (0.29 -> 0.34)
const TTL := 90 * 60            # a claim not renewed lapses after this (a think every 30 min; an hourly step)

const EMPTY := {"keys": {}, "targets": {}}


## How many hands a job of `hours` (for one person at full strength) takes.
static func hands_for(hours: float) -> int:
	if hours <= SHORT_HOURS:
		return 1
	return mini(MAX_HANDS, 1 + ceili((hours - SHORT_HOURS) / HOURS_PER_HAND))


## The job `o` is on now: their standing claim, else what their hands are doing (the player's
## claim, and anyone's whose claim has lapsed while still at it). "" when none, or when they
## are asleep, fighting or in a break.
static func job_of(world, defs, o) -> String:
	if o.kind != "person" or not o.alive or o.in_break or not o.combat.is_empty():
		return ""
	if o.action != null and String(o.action.type) == "sleep":
		return ""
	var c = o.ai.get("claim")
	if c is Dictionary and world.time < int(c.get("until", 0)):
		return String(c.get("k", ""))
	return action_job(world, defs, o)


## The job a person's action shows: building a plan, animal work on their home's herd, a
## round on a field, or a promise to help with a plan. "" for anything else.
static func action_job(world, defs, o) -> String:
	if o.action != null:
		match String(o.action.type):
			"build":
				return "plan:%d" % int(o.action.plan)
			"work":
				var d: Dictionary = defs.get_def("processes", String(o.action.process))
				if d.has("animal_work"):
					var w := String(d.animal_work.work)
					if w == "yield":
						return "%s:%s:%s" % [w, Places.home_id(world, o), String(d.animal_work.animal)]
				elif d.has("plants") or d.has("crop_work"):
					var f = Lazy.l("res://sim/systems/farming.gd").field_for(world, defs, o, d)
					if f != null:
						return "field:%d" % int(f.id)
	var cm = o.ai.get("commit")
	if cm is Dictionary and String(cm.get("kind", "")) == "help" and cm.has("plan") and world.time < int(cm.get("until", 0)):
		return "plan:%d" % int(cm.plan)
	return ""


## Who is on what, apart from `e`: {keys: {job: hands}, targets: {animal id: true}}. Worked
## out once a choice (AI.choose) and handed to the chores it weighs.
static func board(world, defs, e) -> Dictionary:
	if world.skipping:
		return EMPTY
	var keys := {}
	var targets := {}
	var now: int = world.time
	var pc = world.entities.get(int(world.pc))
	if pc != null and pc != e and pc.ai.has("chore"):   # 0.95: a chore the player took on is theirs, whole
		for k in Lazy.l("res://sim/systems/chore_list.gd").taken_keys(world, pc):
			keys[String(k)] = int(keys.get(String(k), 0)) + MAX_HANDS
	for o in contenders(world):   # 0.55: the living who may be on a job, in id order (the rest are on none)
		if o == e or o.kind != "person" or not o.alive:
			continue
		# 0.49 (speed: everyone alive, every think): job_of, written out here, and action_job
		# asked only of someone with something in hand or a promise (else it is "").
		if o.in_break or not o.combat.is_empty():
			continue
		var act = o.action
		if act != null and String(act.type) == "sleep":
			continue
		var k := ""
		var cl = o.ai.get("claim")
		if cl is Dictionary and now < int(cl.get("until", 0)):
			k = String(cl.get("k", ""))
		elif act != null or o.ai.has("commit"):
			k = action_job(world, defs, o)
		if k == "":
			continue
		keys[k] = int(keys.get(k, 0)) + 1
		var c = o.ai.get("claim")
		if c is Dictionary and String(c.get("k", "")) == k and c.has("a"):
			targets[int(c.a)] = true
		if o.action != null and String(o.action.type) == "work" and o.action.has("target"):
			targets[int(o.action.target)] = true
	return {"keys": keys, "targets": targets}


## 0.55 (speed for a bigger world: every think looked at everyone alive, ~190 of 234 of them
## far away in tier 3 with nothing in hand): the living who may be on a job or farming a field,
## in id order: everyone but those in tier 3 with no action and no claim, commitment, goal or
## field in their `ai` (Tier3.lower drops all of them; while it lasts nothing gives them one).
## Kept while the living (`living_people()`, a new list whenever anyone is born, dies or
## arrives), everyone's tier (`Entity.tier_rev`) and `Entity.far_touch` (bumped whenever someone
## in tier 3 is given any of those: `action`'s setter, `touched`) are what it was made from, so
## the board and `Farming._farming` read the very people a scan of everyone would find on a job.
static var _cont_world := -1
static var _cont_people: Array = []
static var _cont_tier := -1
static var _cont_touch := -1
static var _cont: Array = []

static func contenders(world) -> Array:
	var people: Array = world.living_people()
	if _cont_world == world.get_instance_id() and is_same(_cont_people, people) and _cont_tier == Entity.tier_rev and _cont_touch == Entity.far_touch:
		return _cont
	var out := []
	for o in people:
		if o.tier != 3 or o.action != null or o.ai.has("claim") or o.ai.has("commit") or o.ai.has("goal") or o.ai.has("farm_field"):
			out.append(o)
	_cont_world = world.get_instance_id()
	_cont_people = people
	_cont_tier = Entity.tier_rev
	_cont_touch = Entity.far_touch
	_cont = out
	return out


## 0.55: `e` was given a claim, a commitment, a goal or a field (every writer of those calls
## this): if they are in tier 3, `contenders` is made afresh.
static func touched(e) -> void:
	if e.tier == 3:
		Entity.far_touch += 1


## How many others are on job `k`.
static func on(b: Dictionary, k: String) -> int:
	return int(b.keys.get(k, 0))


## Whether job `k`, with `hours` of work left for one person, has all the hands it takes
## (`cap`: a job that is one round, a field's, takes one however long it is).
static func full(b: Dictionary, k: String, hours: float, cap := MAX_HANDS) -> bool:
	return on(b, k) >= mini(cap, hands_for(hours))


## The board for someone thinking now (a convenience for callers outside AI.choose).
static func for_choice(world, defs, e, b = null) -> Dictionary:
	return b if b is Dictionary else board(world, defs, e)


## After a choice: `e` claims the job the chosen goal names, or lets go of any claim.
static func take(world, e, goal: Dictionary) -> void:
	touched(e)   # 0.55: (a goal was set with it, a claim may be)
	if world.skipping:
		return
	var k := goal_job(e, goal)
	if k == "":
		e.ai.erase("claim")
		return
	var c := {"k": k, "until": world.time + TTL}
	e.ai["claim"] = c


## The job a chosen goal is: from the goal (build, supply_plan), its job (farm, tend_animals),
## or a promise to help with a plan.
static func goal_job(e, goal: Dictionary) -> String:
	if goal.has("claim"):
		return String(goal.claim)
	var job = goal.get("job")
	if job is Dictionary and job.has("claim"):
		return String(job.claim)
	if String(goal.get("name", "")) == "help":
		var cm = e.ai.get("commit")
		if cm is Dictionary and cm.has("plan"):
			return "plan:%d" % int(cm.plan)
	return ""


## Hours of gathering `qty` of an item takes one person (for a plan's materials, hay), by
## the first gathering that yields it; `fallback` when nothing gathers it.
static func gather_hours(defs, item: String, qty: int, fallback := 1.0) -> float:
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.kind) != "gather":
			continue
		for o in d.get("outputs", []):
			if String(o.item) == item and int(o.qty) > 0:
				return float(d.labour_minutes) / 60.0 * float(qty) / float(o.qty)
	return fallback


## Everyone on job `k` now, the player included: [entity, ...] in id order (for words).
static func holders(world, defs, k: String) -> Array:
	var out := []
	if k == "":
		return out
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind == "person" and o.alive and job_of(world, defs, o) == k:
			out.append(o)
	return out
