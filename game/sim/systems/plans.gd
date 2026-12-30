extends RefCounted
## Building plans (0.35; playtest: "I'm happy for learning new building plans to require
## exploring, learning, making friends"). A structure whose `build` has `plan: true` can be
## placed only by someone who knows its plan, and only at its `min_level` of the build's
## skill. Known plans are ids in `ai.plans` (strings in free-form state: they round-trip, no
## save-form change). A plan is learned:
##  - taught: request `teach_plan:<id>` of someone who knows it and will (a lesson of
##    LESSON_HOURS beside them, as a spell is: Sim.lesson, `plan` on the promise);
##  - studied: command `study {structure}` beside a standing one, at its `study_level`,
##    `study_hours` by the clock (an action, like working out a spell);
##  - read: command `read {item}`, a written plan (`teaches_plan`) carried or in the store
##    beside you (the writing stays: keep it, give it, sell it). Ruins turn them up (find
##    `plan`) and far traders carry them (far.json `makes`);
##  - the map's people know the plans the map gives them (`plans`, added on load).
## Existing buildings have no plan: nobody loses what they could build before (0.46 and 0.98:
## the forge and the longship gained one later: `LATER_GATED`).

const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const LESSON_HOURS := 4.0
const LESSON_PROMISE_HOURS := 8.0
const STUDY_PRACTICE := 0.5    # hours of the build's skill a study counts as, an hour


static func known(e) -> Array:
	return e.ai.get("plans", [])


static func knows(e, type: String) -> bool:
	return type in known(e)


static func needs_plan(defs, type: String) -> bool:
	return bool(defs.get_def("structures", type).get("build", {}).get("plan", false))


## Every structure that has a plan, in the data's order.
static func planned(defs) -> Array:
	return defs.listed("structures").filter(func(id): return needs_plan(defs, id))


## "" if `e` could plan a `type` now, else why not (unknown plan, too little skill).
static func place_refusal(defs, e, type: String) -> String:
	var b: Dictionary = defs.get_def("structures", type).get("build", {})
	var label: String = String(defs.get_def("structures", type).label).to_lower()
	if needs_plan(defs, type) and not knows(e, type):
		return "You don't know how a %s is built. Learn its plan: from someone who knows it, a written plan, or by studying one." % label
	var sk := String(b.get("skill", ""))
	if sk != "" and float(e.skills.get(sk, 0.0)) < float(b.get("min_level", 0.0)):
		return "A %s wants %s %d (you have %d)." % [label, String(defs.get_def("skills", sk).label).to_lower(), int(b.min_level), int(float(e.skills.get(sk, 0.0)))]
	return ""


## 0.68: through the knowledge model (systems/knowledge.gd), which keeps the plan in `ai.plans`
## as before and records `learned_recipe` {key "structure:<type>", how, plan}.
static func learn(world, defs, e, type: String, how: String, from_id := -1) -> void:
	if knows(e, type) or not defs.has("structures", type):
		return
	Lazy.l("res://sim/systems/knowledge.gd").learn(world, defs, e, "structure:" + type, how, from_id)


# --- taught ------------------------------------------------------------------------------

## The plans `teacher` knows that `student` doesn't.
static func teachable(teacher, student) -> Array:
	return known(teacher).filter(func(id): return not knows(student, id))


## A tick of a plan lesson (Sim.lesson): true when the hours are in and the plan learned.
## 0.68: `type` may be a knowledge key ("process:<id>": a recipe) as well as a building's id.
static func lesson_tick(world, defs, teacher, student, type: String, hours: float) -> bool:
	return Lazy.l("res://sim/systems/knowledge.gd").lesson_tick(world, defs, teacher, student, type, hours)


static func lesson_progress(student, type: String) -> float:
	return Lazy.l("res://sim/systems/knowledge.gd").lesson_progress(student, type)


# --- studied -----------------------------------------------------------------------------

## 0.54.2 (playtest: "I went to the fallen watchtower ruin but didn't find the plans... do both but
## ... make it level 50 to study ruins"): a ruin or site that can hold plans (its `finds` list a
## `plan` find) can be worked out for each of them by a master builder (`RUIN_STUDY_LEVEL`), so no
## building hangs on one lucky search. `study_options_beside` lists [structure, plan] pairs: a
## standing building's own plan, or each plan a site beside them holds.
const RUIN_STUDY_LEVEL := 50.0
const RUIN_STUDY_HOURS := 6.0

static func site_plans(defs, type: String) -> Array:
	var out := []
	var fs = defs.get_def("structures", type).get("finds", [])
	if not (fs is Array):
		return out
	for f in fs:
		if String(f.get("what", "")) == "plan":
			for pl in f.get("plans", []):
				if defs.has("structures", String(pl)) and not String(pl) in out:
					out.append(String(pl))
	return out


static func study_options_beside(world, defs, e) -> Array:
	var out := []
	if e.pos == null:
		return out
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var near: Array = world.structures.filter(func(s): return Fire.touches(defs, s, e.pos))
	for s in Lazy.l("res://sim/systems/places.gd").underfoot_first(defs, near, e.pos):   # 1.5 (underfoot_first)
		if needs_plan(defs, s.type) and not knows(e, s.type):
			out.append([s, String(s.type)])
		for pl in site_plans(defs, String(s.type)):
			if needs_plan(defs, pl) and not knows(e, pl):
				out.append([s, pl])
	return out


## The standing structures beside `e` whose plan they could study ([structure dicts]).
static func studiable_beside(world, defs, e) -> Array:
	var out := []
	if e.pos == null:
		return out
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	for s in world.structures:
		if needs_plan(defs, s.type) and not knows(e, s.type) and Fire.touches(defs, s, e.pos):
			out.append(s)
	return out


static func study_refusal(world, defs, e, s, plan := "") -> String:
	if s == null:
		return "Stand beside the building you want to study."
	if plan != "" and plan != String(s.type):   # 0.54.2: a plan worked out from a ruin's remains
		if not plan in site_plans(defs, String(s.type)):
			return "There's no telling how a %s was built from this." % String(defs.get_def("structures", plan).get("label", plan)).to_lower()
		var pl_label: String = String(defs.get_def("structures", plan).label).to_lower()
		if knows(e, plan):
			return "You know how a %s is built." % pl_label
		var rsk := String(defs.get_def("structures", plan).build.get("skill", "construction"))
		if float(e.skills.get(rsk, 0.0)) < RUIN_STUDY_LEVEL:
			return "Working out a %s from what's left here wants %s %d (you have %d)." % [pl_label, String(defs.get_def("skills", rsk).label).to_lower(), int(RUIN_STUDY_LEVEL), int(float(e.skills.get(rsk, 0.0)))]
		if e.action != null and e.action.type == "sleep":
			return "%s is asleep." % e.name
		if not e.combat.is_empty():
			return "Not in the middle of a fight."
		if not Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos):
			return "Stand beside it."
		return ""
	if not needs_plan(defs, s.type):
		return "Anyone can build that already."
	var label: String = String(defs.get_def("structures", s.type).label).to_lower()
	if knows(e, s.type):
		return "You know how a %s is built." % label
	var b: Dictionary = defs.get_def("structures", s.type).build
	var sk := String(b.get("skill", "construction"))
	var need := float(b.get("study_level", b.get("min_level", 0.0)))
	if float(e.skills.get(sk, 0.0)) < need:
		return "Working out a %s by looking wants %s %d (you have %d)." % [label, String(defs.get_def("skills", sk).label).to_lower(), int(need), int(float(e.skills.get(sk, 0.0)))]
	if e.action != null and e.action.type == "sleep":
		return "%s is asleep." % e.name
	if not e.combat.is_empty():
		return "Not in the middle of a fight."
	if not Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos):
		return "Stand beside it."
	return ""


static func begin_study(world, defs, e, structure_id: int, plan := "") -> String:
	var s = null
	for st in world.structures:
		if int(st.id) == structure_id:
			s = st
	var why := study_refusal(world, defs, e, s, plan)
	if why != "":
		return why
	var what: String = plan if plan != "" else String(s.type)
	var hours := RUIN_STUDY_HOURS if what != String(s.type) else float(defs.get_def("structures", s.type).build.get("study_hours", 4.0))
	e.action = {"type": "study", "structure": int(s.id), "plan": what}
	e.ai["study"] = {"plan": what, "structure": int(s.id), "since": world.time, "until": world.time + int(hours * Clock.HOUR)}
	return ""


## Each step of a study (Sim): walking away ends it for nothing; at its end the plan is theirs.
static func study_tick(world, defs, e) -> void:
	var x: Dictionary = e.ai.get("study", {})
	var s = null
	for st in world.structures:
		if not x.is_empty() and int(st.id) == int(x.structure):
			s = st
	if x.is_empty() or s == null or not Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos):
		e.action = null
		e.ai.erase("study")
		return
	if world.time < int(x.until):
		return
	e.action = null
	e.ai.erase("study")
	var b: Dictionary = defs.get_def("structures", String(x.plan)).build
	Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, String(b.get("skill", "construction")),
			STUDY_PRACTICE * float(b.get("study_hours", 4.0)))
	learn(world, defs, e, String(x.plan), "studied")


static func study_progress(world, e) -> float:
	var x: Dictionary = e.ai.get("study", {})
	if x.is_empty():
		return -1.0
	return clampf(float(world.time - int(x.since)) / maxf(1.0, float(int(x.until) - int(x.since))), 0.0, 1.0)


# --- read --------------------------------------------------------------------------------

## The written plans `e` could read now: carried, or in a store beside them that is theirs
## to use ([item ids], sorted, ones they already know left out).
static func readable(world, defs, e) -> Array:
	var out := []
	var sources := [e.inventory]
	var Commands = Lazy.l("res://sim/core/commands.gd")
	var store = Commands.store_near(world, defs, e.pos) if e.pos != null else null
	if store != null and store.has("storage") and Lazy.l("res://sim/systems/theft.gd").owner(world, defs, store, e) == "":
		sources.append(store.storage)
	for src in sources:
		for st in src:
			var t := String(defs.get_def("items", st.item).get("teaches_plan", ""))
			if t != "" and not knows(e, t) and not st.item in out:
				out.append(st.item)
	out.sort()
	return out


static func read(world, defs, e, item: String) -> String:
	var t := String(defs.get_def("items", item).get("teaches_plan", ""))
	if t == "":
		return "That isn't a plan."
	if not item in readable(world, defs, e):
		return "You know it already." if knows(e, t) else "You have no %s to hand." % String(defs.get_def("items", item).label).to_lower()
	learn(world, defs, e, t, "read")
	# 1.2 (writings_used_up): the writing is used up, from the pack first, else the store beside
	var Poison = Lazy.l("res://sim/systems/poison.gd")
	if Inventory.count(e.inventory, item) > 0:
		Poison.use_up(world, e.inventory, item)
	else:
		var store = Lazy.l("res://sim/core/commands.gd").store_near(world, defs, e.pos) if e.pos != null else null
		if store != null and store.has("storage"):
			Poison.use_up(world, store.storage, item)
	return ""


# --- found -------------------------------------------------------------------------------

## A ruin's `plan` find: a written plan for a building the finder doesn't know (any, if they
## know them all), into their pack through the ledger. Returns the item, or "".
static var found_key := ""   # 0.68: the last find's plan key (what it teaches), for the event

## 0.98: `by_water`, a ruin by the water: only there are plans `found_by_water` (the longship's) found.
##
## 0.99 (ruin_recipes; the designer: "Ruins hold recipes"): RECIPE_SHARE of finds are a written craft
## recipe instead, one the finder doesn't know, a recipe nobody alive knows ORPHAN_WEIGHT times as
## likely (a craft that has died out of the world comes back this way: the Oaksung longbow and Glaive
## in the designer's world). A written plan like any other ("process:<id>"), used up when read.
const RECIPE_SHARE := 0.5
const ORPHAN_WEIGHT := 4.0

static func find(world, defs, e, by_water := false) -> String:
	if world.rng.randf() < RECIPE_SHARE:
		var key := _find_recipe(world, defs, e)
		if key != "" and defs.has("items", "written_plan"):
			Inventory.add(e.inventory, "written_plan", 1, 0.0, 0, Inventory.NO_EN, key)
			found_key = key
			world.ledger_change("written_plan", 1)
			return "written_plan"
	var items := []
	for id in defs.listed("items"):
		var t := String(defs.get_def("items", id).get("teaches_plan", ""))
		if t != "" and not knows(e, t) and (by_water or not bool(defs.get_def("items", id).get("found_by_water", false))):
			items.append(id)
	if items.is_empty():
		for id in defs.listed("items"):
			if String(defs.get_def("items", id).get("teaches_plan", "")) != "" and (by_water or not bool(defs.get_def("items", id).get("found_by_water", false))):
				items.append(id)
	if items.is_empty():
		return ""
	var item: String = items[world.rng.randi_range(0, items.size() - 1)]
	var as_plan: Array = Lazy.l("res://sim/systems/calligraphy.gd").normal(defs, item)   # 0.68: a plan in ink, of that building (used up when read)
	Inventory.add(e.inventory, String(as_plan[0]), 1, 0.0, 0, Inventory.NO_EN, String(as_plan[1]))
	found_key = String(as_plan[1])
	world.ledger_change(String(as_plan[0]), 1)
	return String(as_plan[0])


## 0.99 (ruin_recipes): a learned craft recipe `e` doesn't know, by weight (ORPHAN_WEIGHT for one no
## living person knows); "" if they know them all.
static func _find_recipe(world, defs, e) -> String:
	var K = Lazy.l("res://sim/systems/knowledge.gd")
	var known_by_someone := {}
	for o in world.living_people():
		for pid in o.ai.get("recipes", []):
			known_by_someone[String(pid)] = true
	var keys := []
	var weights := []
	var total := 0.0
	for k in K.learnable(defs):
		if not String(k).begins_with(K.PROCESS) or K.is_default(defs, k) or K.knows(world, defs, e, k):
			continue
		var wgt: float = 1.0 if known_by_someone.has(K.id_of(k)) else ORPHAN_WEIGHT
		keys.append(k)
		weights.append(wgt)
		total += wgt
	if keys.is_empty():
		return ""
	var roll: float = world.rng.randf() * total
	for i in keys.size():
		roll -= float(weights[i])
		if roll <= 0.0:
			return String(keys[i])
	return String(keys[-1])


# --- plans that came later ------------------------------------------------------------------

## 0.46 (playtest: "I shouldn't be able to build a forge at 'birth' I should have to learn that
## from someone"): buildings anyone could raise once, whose plan is learned now, and the skill
## whose people knew how all along. In a world from before, nobody who had one is stranded: on
## its first load, each living person who has one standing at home (or on its outskirts), or has
## been taught the skill (Work.knows_skill), keeps its plan (quietly: nothing they didn't know);
## the rest learn it as anyone does now. Done once a world, noted on the homestead entity
## (`plans_gated`: the types seen to); a world founded since is noted at founding.
## 0.98 (longship_plan; the designer: "Longships are learned, not a default build: taught, studied
## from a standing one (a raider's beached ship), found in a waterside ruin, or bought; older worlds
## keep it for anyone with one at home; raiders build theirs as now"): the longship's plan, with no
## skill that kept it (construction is everyone's): kept by whoever has one at home or its
## outskirts, or is at the helm of one, on the first load. Found only in a ruin by the water
## (`find`'s `by_water`, the item's `found_by_water`); a market town's trader carries it (far.json);
## a band's longship goes up with no plan (Sea.day), and standing beached is studied as any is.
## Ties and cost: the 0.46 gating stamp (`plans_gated`), the plan's every way of being learned;
## nothing a tick.
const LATER_GATED := {"forge": "smithing", "longship": ""}


static func mark_gated(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		var done: Array = LATER_GATED.keys()
		done.sort()
		home.ai["plans_gated"] = done


static func keep_gated(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	var done: Array = home.ai.get("plans_gated", []).duplicate()
	var types: Array = LATER_GATED.keys()
	types.sort()
	var Places = Lazy.l("res://sim/systems/places.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	for t in types:
		if t in done or not defs.has("structures", t) or not needs_plan(defs, t):
			continue
		var skill := String(LATER_GATED[t])
		var standing := {}   # home rect -> one stands there
		for id in world.entity_ids():
			var e = world.entities[id]
			if e.kind != "person" or not e.alive or knows(e, t):
				continue
			var keep: bool = skill != "" and defs.has("skills", skill) and Work.knows_skill(defs, e, skill) and float(e.skills.get(skill, 0.0)) > 0.0
			if not keep and e.ai.get("raft") is Dictionary and String(e.ai.raft.get("type", "")) == t:
				keep = true   # 0.98: at the helm of one (a ridden boat isn't standing anywhere)
			var home_rect: Rect2i = Places.home_area(world, e)
			if not keep and home_rect.size != Vector2i.ZERO:
				if not standing.has(home_rect):
					standing[home_rect] = Places.in_area(world, home_rect).any(func(s): return String(s.type) == t)
				keep = bool(standing[home_rect])
			if keep:
				var ps: Array = known(e).duplicate()
				ps.append(t)
				ps.sort()
				e.ai["plans"] = ps
		done.append(t)
	done.sort()
	home.ai["plans_gated"] = done


# --- on load ----------------------------------------------------------------------------

## The map's people know the plans the map gives them, and a place gains the planned
## buildings the map now gives it (Brackenford's well), once, where the ground is clear.
static func populate_map(world, defs) -> void:
	var meta: Dictionary = world.map_meta()
	var Places = Lazy.l("res://sim/systems/places.gd")
	var homes := {}
	for b in meta.get("bonds", []):
		if b.type == "home":
			homes[b.a] = b.b
	for mp in meta.get("people", []):
		if mp.get("plans", []).is_empty() or not homes.has(mp.id):
			continue
		for e in [Places.map_person(world, String(mp.name), String(homes[mp.id]))]:
			if e != null:
				var ps: Array = known(e).duplicate()
				for t in mp.plans:
					if defs.has("structures", t) and not t in ps:
						ps.append(t)
				ps.sort()
				e.ai["plans"] = ps
	keep_gated(world, defs)
	var added := 0
	var Building = Lazy.l("res://sim/systems/building.gd")
	for ms in meta.get("structures", []):
		if not needs_plan(defs, String(ms.type)) or LATER_GATED.has(String(ms.type)):
			continue   # (0.46: a forge the map gave a place, long gone, isn't put back because its plan is learned now)
		var at := Vector2i(int(ms.pos[0]), int(ms.pos[1]))
		var s = world.structure_at(at)
		if s != null:
			continue   # standing already (or something else is there)
		if Lazy.l("res://sim/systems/dismantle.gd").was_taken_down(world, String(ms.type), at) or Building.placement_problem(world, defs, String(ms.type), at) != "":
			continue
		world.add_structure(defs, String(ms.type), at, 0.0, false)
		added += 1
	if added > 0:
		world.index_structures(defs)
