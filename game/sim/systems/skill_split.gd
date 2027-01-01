class_name SkillSplit
## 1.6 (skills_split, gathering_for_all): gathering apart from making. Pure sim.
##
## The designer, 2026-12-30, on a villager who walked half the land for firewood because she wanted to
## master building: "She gets building xp for gathering firewood. The fix is, unfortunately, to split the
## skills into gathering and production"; then: "by default everyone should have all gathering skills,
## don't make them teachable"; and of Hunting: "everyone starts knowing hunting. less realistic but also more
## fun. wandering round eating berries would kinda suck".
##
## So wood trains Forestry, stone and ore Mining, and fish Fishing (data/skills/gathering.json), beside
## Foraging. Everyone has these four, and Hunting (EVERYONES), at LEAST or better, and they grow by doing
## alone: no lesson, apprenticeship, journey for a teacher, or offer covers them
## (`taught_by_people`, asked wherever a lesson starts).
## A person made without one is given it at the best of what it was split from, or LEAST:
## an old builder has cut poles all their life. `lift` does the same once for a world from before 1.6.
##
## Driven by: the aims and leanings that pick work by its skill (Ai.aim_process, Leanings): an aim to
## master building is now served by building, and only somebody who wants forestry is served by felling.
## Over-optimised: a village where everybody lives by one gathering skill still wears its woods, rock, or
## water out (Depletion, Spoil), and has nobody who can make anything of what it brings in.
## Ties and cost: World.add, Codec's load, Requests, Fellowship, Tutor, Apprentice, Dreaming. Nothing in a
## tick: a look at five skills when a person joins the world.

const Lazy := preload("res://sim/core/lazy.gd")
const LEAST := 1.0
## The skills everyone has, each with what it was split from (nothing for the two there before 1.6).
const EVERYONES := {"foraging": [], "hunting": [], "forestry": ["construction"], "mining": ["construction", "smithing"], "fishing": ["hunting"]}


## Whether people teach `sk` to one another (not a skill everyone has).
static func taught_by_people(sk: String) -> bool:
	return not EVERYONES.has(sk)


## The skills everyone has, given to `e` where they lack them. How many were given.
static func give(defs, e) -> int:
	if e.kind != "person":
		return 0
	var n := 0
	for sk in EVERYONES:
		if float(e.skills.get(sk, 0.0)) >= LEAST or not defs.has("skills", sk):
			continue
		var lv := LEAST
		if not e.skills.has(sk):
			for from in EVERYONES[sk]:
				lv = maxf(lv, float(e.skills.get(from, 0.0)))
		e.skills[sk] = lv
		n += 1
	return n


## A world from before 1.6, once (Codec): everyone living is given them. How many people.
static func lift(world, defs) -> int:
	var n := 0
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and e.alive:
			_miners_road(defs, e)
			if give(defs, e) > 0:
				n += 1
	return n


## 1.6 (gathering_purposes; the designer: "Make sure the new gathering skills have corresponding life
## purposes like expert miner or whatever"): "Work stone and iron" was one road for the smith and for
## whoever cut stone. The stone is the miner's now: somebody on it, or part way along it, by building goes
## on at the same step of the miner's road.
static func _miners_road(defs, e) -> void:
	var moved := false
	for g in [e.ai.get("aim", {})] + e.ai.get("achieved", []):
		var id := String(g.get("id", ""))
		if (id == "forge" or id.begins_with("forge_")) and String(g.get("skill", "")) in ["construction", "mining"] and defs.has("goals", "mine" + id.trim_prefix("forge")):
			g["id"] = "mine" + id.trim_prefix("forge")
			g["skill"] = "mining"
			moved = true
	if moved:
		Lazy.l("res://sim/systems/aims.gd").sync(defs, e)   # (what a step reached gives goes to mining)
