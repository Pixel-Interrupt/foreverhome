extends RefCounted
## 1.3 (skill_pace_retrofit; the designer, of two: "Lift them once"): a made map's villagers start with
## skills that grow with their years (Mapgen.Gen.AGE_LEVELS: the village kind's level x (1 + (age -
## 18) / AGE_LEVELS) for its head, and at least 0.45 of that for the rest). A world made before 1.3
## gave everyone the kind's flat levels, so its grown villagers were overtaken within weeks. Once, on
## the first load in 1.3 (Store._attach_atlas: the atlas knows each place's kind), every grown living
## villager of a made map's village is raised to at least what a newly made villager of their age
## would have: the head to the head's level, the rest to the least a made one gets. Nothing is ever
## lowered; the player is left alone; a world founded in 1.3 is only stamped (`populate`), so a reload
## is the same. A grown (hand-made) map's places have no kind and are left as they are.
## Ties and cost: Mapgen's rule and table (config mapgen.kinds), Rings.kind_of, Pacts.head_of; one
## pass over the living, once.

const Lazy := preload("res://sim/core/lazy.gd")
const STAMP := "age_skills130"
const LEAST := 0.45   # (Mapgen gives the rest between 0.45 and 0.8 of the head's)


static func _home(world):
	return world.entities.get(world.homestead)


## A new world: only the stamp (its villagers were made by the rule already).
static func populate(world, _defs) -> void:
	var h = _home(world)
	if h != null:
		h.ai[STAMP] = 1


## Raise an older world's villagers once. Returns how many skills were raised.
static func lift(world, defs) -> int:
	var h = _home(world)
	if h == null or h.ai.has(STAMP):
		return 0
	h.ai[STAMP] = 1
	var kinds := {}
	for k in defs.config.get("mapgen", {}).get("kinds", []):
		kinds[String(k.id)] = k
	var Rings = Lazy.l("res://sim/systems/rings.gd")
	var Places = Lazy.l("res://sim/systems/places.gd")
	var Pacts = Lazy.l("res://sim/systems/pacts.gd")
	var Children = Lazy.l("res://sim/systems/children.gd")
	var ages: float = Lazy.l("res://sim/systems/mapgen.gd").Gen.AGE_LEVELS
	var heads := {}
	var n := 0
	for e in world.living_people():
		if e.id == world.pc or e.kind != "person" or e.ai.has("trader") or e.ai.has("undead"):
			continue
		var pid := String(Places.home_id(world, e))
		if pid == "":
			continue
		var kind: Dictionary = kinds.get(Rings.kind_of(world, pid), {})
		if kind.is_empty():
			continue
		var age: float = Children.years(world, defs, e)
		if age < 18.0:
			continue
		if not heads.has(pid):
			var hd = Pacts.head_of(world, defs, pid)
			heads[pid] = int(hd.id) if hd != null else -1
		var share := 1.0 if int(heads[pid]) == int(e.id) else LEAST
		var grow := 1.0 + (age - 18.0) / ages
		var skills: Dictionary = kind.get("skills", {})
		for s in skills:
			var want := maxi(1, roundi(float(skills[s]) * grow * share))
			if float(e.skills.get(s, 0.0)) < float(want):
				e.skills[s] = float(want)
				n += 1
	return n
