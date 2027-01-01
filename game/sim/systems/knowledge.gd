extends RefCounted
## Knowledge (0.68; the designer: "skills are separate from knowledge. Crafting 100 doesn't mean
## you know every recipe"). What someone knows how to make or build, apart from how well they do
## it. One model for both: a craft's recipe and a building's plan (0.36's `ai.plans`, now behind
## this API).
##
##  - **Keys**: "process:<id>" (a craft recipe) and "structure:<id>" (a building).
##  - **What has knowledge** (`is_recipe`): a craft (kind "craft") with item outputs, not animal
##    work and not one a lore gates (the poisoner's, staff and idol making keep 0.46/0.58's
##    `ai.lore`); a buildable structure. Gathering, farming, animal work, drills, spells and rites
##    are not recipes: nobody has to learn them.
##  - **Defaults are in the data**: a process's `recipe` ("default" or "learned"; a craft without
##    one is learned: everything else is); a structure is default unless its `build.plan` is set
##    (0.36's flag: the same meaning, "only someone who knows its plan can place it").
##  - **Stored** in `ai` as whole words: `ai.recipes` the learned process ids, sorted; `ai.plans`
##    the learned structure ids, sorted (as 0.36 kept them: old saves' plans are read as they are).
##    Defaults are never stored: everyone knows them. `ai.apart_tries` {key: n} counts the times
##    someone has taken one of a kind apart without learning it (each try a little likelier).
##  - **Learned** (`learn`, event `learned_recipe` {key, how}; idempotent): taught (a lesson, the
##    player's "teach" request or Fellowship's), "plan" (a written plan read: write068's), took
##    apart (Unmake / Dismantle: `try_apart`), studied (a building beside you), found, read (0.36's
##    per-building writings). "default"/"history" are the seeding words: those are added quietly.
##  - **One thing known, several done** (1.6, dyes_by_colour): a process with `known_as` in the data isn't
##    learned by itself: whoever knows the one it names can do it. Blue is known, not each blue thing;
##    `known_label` is what that is called. `by_colour` turned the older worlds' recipes into colours.
##  - **Old worlds** (`on_load`, once a world, marked `know068` on the homestead entity): everyone
##    knows the defaults; plus what their history shows they made or built (the event log's `made`,
##    folded `made` tallies by item, `built`, and the work in hand now); plus what a map person's
##    skills and the map's plans for them imply (`role_keys`); plus, for anyone taught a gated skill
##    (smithing, medicine), that skill's recipes up to their level (they could do all of it before).
##  - **New worlds**: a map person knows their role's recipes from the start (`seed_person`, at
##    placement); children and newcomers learn from their household and friends in lessons.
##  - **The gate** is everyone's: Work.check refuses an unknown recipe, Plans.place_refusal an
##    unknown building, and every chooser asks `can_make` before it picks a craft.

const Lazy := preload("res://sim/core/lazy.gd")

const PROCESS := "process:"
const STRUCTURE := "structure:"
const RECIPES := "recipes"          # ai key: learned process ids, sorted
const PLANS := "plans"              # ai key: learned structure ids, sorted (0.36)
const TRIES := "apart_tries"        # ai key: {key: tries} taken apart without learning
const MARK := "know068"             # homestead entity ai key: the old world's knowledge seeded
const HOWS := ["taught", "plan", "took_apart", "default", "history", "studied", "read", "found", "bought"]

const ROLE_LEVEL := 3.0             # a map person's skill at this or more is their role: its recipes up to their level
const LESSON_HOURS := 4.0           # a recipe's lesson, as a plan's (Plans.LESSON_HOURS)
const LESSON_PROMISE_HOURS := 8.0

# Taking one apart (round E: "about 10% + 1% per level of the item's craft skill (to ~40%); each
# later try on the same kind is a little likelier").
const APART_BASE := 0.10
const APART_PER_LEVEL := 0.01
const APART_CAP := 0.40
const APART_PER_TRY := 0.02
const APART_MOST := 0.50

const NONE := {}
const NO_LIST := []

static var _defs = null
static var _state := {}        # process id -> "default" | "learned" (recipes only)
static var _learnable := []    # every key that has to be learned, processes then structures, listed order
static var _makers := {}       # item -> [recipe process ids that make it], listed order
static var _by := {}           # 1.6 (dyes_by_colour): process id -> the one it is known by (`known_as`)
static var _reads := {}        # and an older world's key of one -> the key it stands for now (`plan_teaches`)
static var _names := {}        # key -> what knowing it is called (`known_label`)


static func _ix(defs) -> void:
	if _defs == defs:
		return
	_defs = defs
	_state = {}
	_learnable = []
	_makers = {}
	_by = {}
	_reads = {}
	_names = {}
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if not _recipe_shaped(d):
			continue
		var st := String(d.get("recipe", "learned"))
		_state[String(pid)] = st
		if d.has("known_label"):
			_names[PROCESS + String(pid)] = String(d.known_label)
		if d.has("known_as"):   # 1.6: nothing to learn of its own
			_by[String(pid)] = String(d.known_as)
			_reads[PROCESS + String(pid)] = PROCESS + String(d.get("plan_teaches", d.known_as))
		elif st != "default":
			_learnable.append(PROCESS + String(pid))
		for o in d.get("outputs", NO_LIST):
			var it := String(o.item)
			if not _makers.has(it):
				_makers[it] = []
			_makers[it].append(String(pid))
	for old in Lazy.l("res://sim/systems/dyes.gd").RETIRED:   # 1.6 (dye_the_garment): what dyed cloth, and sewed it, stands for now
		var to: Array = Lazy.l("res://sim/systems/dyes.gd").RETIRED[old]
		if defs.has("processes", String(to[0])) and defs.has("processes", String(to[1])):
			_by[String(old)] = String(to[0])
			_reads[PROCESS + String(old)] = PROCESS + String(to[1])
	for sid in defs.listed("structures"):
		if bool(defs.get_def("structures", sid).get("build", NONE).get("plan", false)):
			_learnable.append(STRUCTURE + String(sid))


## A craft that is a recipe: made by hand from something, into something (not animal work, not
## a lore's: those have their own knowing).
static func _recipe_shaped(d: Dictionary) -> bool:
	if String(d.get("kind", "")) != "craft" or d.get("outputs", NO_LIST).is_empty():
		return false
	if d.has("animal_work") or d.has("plants") or d.has("crop_work") or d.has("drill"):
		return false
	if d.get("requires", NONE).has("lore"):
		return false
	return true


# --- keys --------------------------------------------------------------------------------------

## The key someone who can do `pid` knows: its own, or that of the one it is known by (1.6: dyeing
## linen blue is blue; sewing a blue tunic is sewing a tunic).
static func process_key(pid: String) -> String:
	return PROCESS + String(_by.get(pid, pid))


static func structure_key(sid: String) -> String:
	return STRUCTURE + sid


## A bare id (0.36's plan lessons and promises carried the structure's id alone) is a structure. 1.6
## (dyes_by_colour): one of the old eighteen dye recipes, written down or half taught in an older
## world, is its colour.
static func normal(key: String) -> String:
	return String(_reads.get(key, key)) if key.contains(":") else STRUCTURE + key


static func kind_of(key: String) -> String:
	return "process" if key.begins_with(PROCESS) else ("structure" if key.begins_with(STRUCTURE) else "")


static func id_of(key: String) -> String:
	return key.get_slice(":", 1) if key.contains(":") else key


## Whether `key` names something knowledge applies to: a recipe, or a buildable structure.
static func is_recipe(defs, key: String) -> bool:
	_ix(defs)
	key = normal(key)
	if key.begins_with(PROCESS):
		return _state.has(id_of(key))
	return defs.has("structures", id_of(key)) and defs.get_def("structures", id_of(key)).has("build")


static func is_default(defs, key: String) -> bool:
	_ix(defs)
	key = normal(key)
	if key.begins_with(PROCESS):
		return String(_state.get(id_of(key), "default")) == "default"
	var sid := id_of(key)
	return not (defs.has("structures", sid) and bool(defs.get_def("structures", sid).get("build", NONE).get("plan", false)))


## Every key that has to be learned (not a default), processes then structures, in listed order.
static func learnable(defs) -> Array:
	_ix(defs)
	return _learnable.duplicate()


## The recipes (process ids) that make `item`, listed order.
static func makers(defs, item: String) -> Array:
	_ix(defs)
	return _makers.get(item, NO_LIST)


# --- knowing ---------------------------------------------------------------------------------

static func knows(_world, defs, e, key: String) -> bool:
	if e == null:
		return false
	_ix(defs)
	key = normal(key)
	if key.begins_with(PROCESS):
		return can_make(defs, e, id_of(key))
	if is_default(defs, key):
		return true
	return id_of(key) in e.ai.get(PLANS, NO_LIST)


## Whether `e` knows how to do process `pid`: anything that isn't a learned recipe, or one of theirs.
static func can_make(defs, e, pid: String) -> bool:
	_ix(defs)
	pid = String(_by.get(pid, pid))
	var st = _state.get(pid)
	if st == null or String(st) == "default":
		return true
	return pid in e.ai.get(RECIPES, NO_LIST)


## The learnable keys `e` knows, processes then structures, listed order.
static func known(defs, e) -> Array:
	var out := []
	var rs: Array = e.ai.get(RECIPES, NO_LIST)
	var ps: Array = e.ai.get(PLANS, NO_LIST)
	for k in learnable(defs):
		if (k.begins_with(PROCESS) and id_of(k) in rs) or (k.begins_with(STRUCTURE) and id_of(k) in ps):
			out.append(k)
	return out


## Learns `key` (idempotent): into `ai`, the lesson's hours cleared, event `learned_recipe`.
static func learn(world, defs, e, key: String, how: String, from_id := -1) -> void:
	_ix(defs)
	key = normal(key)
	if e == null or not is_recipe(defs, key) or knows(world, defs, e, key):
		return
	_add(e, key)
	e.learning.erase(_lesson_key(key))
	var data := {"key": key, "how": how}
	if key.begins_with(STRUCTURE):
		data["plan"] = id_of(key)   # (what 0.36's readers of a learned plan read)
	if how == "taught":
		Lazy.l("res://sim/systems/gratitude.gd").learned(world, defs, e, from_id, "plan:" + key, data)   # 1.6 (teaching_regard)
	world.record("learned_recipe", [e.id] if from_id < 0 else [e.id, from_id], data, true)


## Into `ai`, quietly (seeding: defaults, history, a role). Whole words, sorted.
static func _add(e, key: String) -> void:
	key = normal(key)
	var slot := RECIPES if key.begins_with(PROCESS) else PLANS
	var have: Array = e.ai.get(slot, NO_LIST)
	var id := id_of(key)
	if id in have:
		return
	var out: Array = have.duplicate()
	out.append(id)
	out.sort()
	e.ai[slot] = out


# --- words -----------------------------------------------------------------------------------

## Whether what `key` teaches has a name of its own ("blue dye"), and takes no article.
static func named(key: String) -> bool:
	return _names.has(normal(key))



## "a longbow", "a stone house": what `key` makes or builds.
static func label(defs, key: String) -> String:
	_ix(defs)
	key = normal(key)
	if _names.has(key):
		return _names[key]
	var id := id_of(key)
	if key.begins_with(STRUCTURE):
		return String(defs.get_def("structures", id).get("label", id)).to_lower()
	var d: Dictionary = defs.get_def("processes", id)
	if not d.get("outputs", NO_LIST).is_empty():
		return String(defs.get_def("items", String(d.outputs[0].item)).get("label", id)).to_lower()
	return String(d.get("label", id)).to_lower()


## "a longbow", "charcoal", "dried berries", "a stone house": the thing, as said mid-sentence
## (an article for a thing one keeps or a building, none for a stuff).
static func thing_words(defs, key: String) -> String:
	var w := label(defs, key)
	key = normal(key)
	if _names.has(key):
		return w
	var counted := key.begins_with(STRUCTURE)
	if not counted:
		var outs: Array = defs.get_def("processes", id_of(key)).get("outputs", NO_LIST)
		var it := String(outs[0].item) if not outs.is_empty() else ""
		var d: Dictionary = defs.get_def("items", it)
		counted = d.has("weapon") or d.has("slot") or int(d.get("block", 0)) > 0 or "tool" in d.get("tags", NO_LIST) or float(d.get("carry_mult", 1.0)) > 1.0 or d.has("light")
		if outs.size() > 0 and int(outs[0].qty) > 1:
			counted = false
	if not counted:
		return w
	return ("an " if w.left(1) in ["a", "e", "i", "o", "u"] else "a ") + w


## How `key` can be learned, in a few words.
static func how_words(defs, key: String) -> String:
	_ix(defs)
	key = normal(key)
	var ways := ["from someone who knows it", "from a written plan"]
	if key.begins_with(STRUCTURE):
		ways.append("by studying one")
	elif _names.has(key):   # 1.6: a colour, from a dyed garment
		ways.append("by taking a garment dyed with it apart")
	elif Lazy.l("res://sim/systems/unmake.gd").making(defs, _first_output(defs, id_of(key))) == id_of(key):
		ways.append("by taking one apart")
	if ways.size() == 2:
		return "Learn it %s or %s." % ways
	return "Learn it %s, %s, or %s." % ways


static func _first_output(defs, pid: String) -> String:
	var outs: Array = defs.get_def("processes", pid).get("outputs", NO_LIST)
	return String(outs[0].item) if not outs.is_empty() else ""


## Work.check's why for a recipe `e` doesn't know ("" when known): one short line (a greyed row
## shows its first sentence), the ways it is learned.
static func refusal(defs, e, pid: String) -> String:
	if can_make(defs, e, pid):
		return ""
	return unknown_words(defs, process_key(pid))


## "Not known yet: a teacher, a written plan or taking one apart."
static func unknown_words(defs, key: String) -> String:
	_ix(defs)
	key = normal(key)
	var third := ""
	if key.begins_with(STRUCTURE):
		third = "studying one"
	elif _names.has(key):
		third = "taking a garment dyed with it apart"
	elif Lazy.l("res://sim/systems/unmake.gd").making(defs, _first_output(defs, id_of(key))) == id_of(key):
		third = "taking one apart"
	return "Not known yet: a teacher, a written plan or %s." % third if third != "" else "Not known yet: a teacher or a written plan."


# --- wanting what you can't make ---------------------------------------------------------------

## 0.68 (the household that wants a thing nobody knows gets it in trade): a kept thing (gear, a
## tool) some recipe makes and `e` knows none of them is worth WANT_MULT to them in trade, so they
## buy it rather than wait on a craft they can't do (Trade._worth).
const WANT_MULT := 1.25

static func want_mult(defs, e, item: String) -> float:
	var ms: Array = makers(defs, item)
	if ms.is_empty():
		return 1.0
	for pid in ms:
		if can_make(defs, e, String(pid)):
			return 1.0
	return WANT_MULT


# --- taught ----------------------------------------------------------------------------------

## The learnable keys `teacher` knows that `student` doesn't: buildings first (as 0.37 passed
## plans on), then recipes, those of the skills the student has most of first (what's useful to
## them), listed order between equals.
static func teachable(defs, teacher, student) -> Array:
	var plans := []
	var recipes := []
	for k in known(defs, teacher):
		if knows(null, defs, student, k):
			continue
		if not k.begins_with(STRUCTURE):   # 0.95: no recipe of a taught art the student hasn't been taught (an Oaksung longbow to someone who can't sing)
			var sk := String(defs.get_def("processes", id_of(k)).get("skill", ""))
			if sk != "" and defs.has("skills", sk) and bool(defs.get_def("skills", sk).get("taught_gated", false)) and not student.skills.has(sk):
				continue
		(plans if k.begins_with(STRUCTURE) else recipes).append(k)
	if recipes.size() > 1:
		var order := {}
		for i in recipes.size():
			order[recipes[i]] = i
		recipes.sort_custom(func(a, b):
			var la := float(student.skills.get(String(defs.get_def("processes", id_of(a)).get("skill", "")), 0.0))
			var lb := float(student.skills.get(String(defs.get_def("processes", id_of(b)).get("skill", "")), 0.0))
			return la > lb or (la == lb and int(order[a]) < int(order[b])))
	return plans + recipes


static func _lesson_key(key: String) -> String:
	key = normal(key)
	return ("plan:" + id_of(key)) if key.begins_with(STRUCTURE) else key   # (0.36's plan lessons kept "plan:<id>")


## A tick of a lesson: true when the hours are in and it is learned.
static func lesson_tick(world, defs, teacher, student, key: String, hours: float) -> bool:
	_ix(defs)
	key = normal(key)
	if knows(world, defs, student, key):
		return true
	var lk := _lesson_key(key)
	student.learning[lk] = float(student.learning.get(lk, 0.0)) + hours
	if float(student.learning[lk]) < LESSON_HOURS:
		return false
	learn(world, defs, student, key, "taught", teacher.id)
	return true


static func lesson_progress(student, key: String) -> float:
	return clampf(float(student.learning.get(_lesson_key(key), 0.0)) / LESSON_HOURS, 0.0, 1.0)


# --- taken apart -----------------------------------------------------------------------------

## The chance a take-apart of `key` teaches `e` how it is made: 10% + 1% a level of `skill`
## (to 40%), + 2% for each try before on the same kind (to 50%).
static func apart_chance(e, key: String, skill: String) -> float:
	var lvl := floorf(float(e.skills.get(skill, 0.0)))
	var tries := int(e.ai.get(TRIES, NONE).get(normal(key), 0))
	return minf(APART_MOST, minf(APART_CAP, APART_BASE + APART_PER_LEVEL * lvl) + APART_PER_TRY * tries)


## After `e` takes one of `key` apart: if they don't know it, a draw (world.rng) at apart_chance;
## learned, or the try remembered. Whether they learned it.
static func try_apart(world, defs, e, key: String, skill: String) -> bool:
	_ix(defs)
	key = normal(key)
	if not is_recipe(defs, key) or knows(world, defs, e, key):
		return false
	var p := apart_chance(e, key, skill)
	if world.rng.randf() < p:
		var tries: Dictionary = e.ai.get(TRIES, NONE).duplicate()
		tries.erase(key)
		if tries.is_empty():
			e.ai.erase(TRIES)
		else:
			e.ai[TRIES] = tries
		learn(world, defs, e, key, "took_apart")
		return true
	var t: Dictionary = e.ai.get(TRIES, NONE).duplicate()
	t[key] = int(t.get(key, 0)) + 1
	e.ai[TRIES] = t
	return false


## Every recipe (and, with `plans`, every building) known to `e`: for the checks of how a craft
## works, where knowing isn't the question (as everyone could before 0.68).
static func know_all(defs, e, plans := false) -> void:
	for k in learnable(defs):
		if plans or String(k).begins_with(PROCESS):
			_add(e, k)


## Everyone alive in `world` knows every recipe (know_all), for the checks.
static func all_know_all(world, defs) -> void:
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person":
			know_all(defs, e)


## What someone knows, to be kept across a reset of their `ai` (an heir taking over, the old
## character stepping back at a skip or a new playthrough): knowledge isn't a mood of the moment.
static func held(e) -> Dictionary:
	var out := {}
	for k in [RECIPES, PLANS, TRIES]:
		if e.ai.has(k):
			out[k] = e.ai[k].duplicate()
	return out


static func restore(e, kept: Dictionary) -> void:
	for k in kept:
		e.ai[k] = kept[k]


# --- seeding -----------------------------------------------------------------------------------

## What a map person's role implies: every learned recipe of a skill they hold at ROLE_LEVEL or
## more, up to their level (its `requires.skill_level`; a taught skill's only once they have it),
## and every learned recipe worked at a station of a building the map gives them the plan of
## (the loom's weaving to one who knows the loom; the forge's work to one who knows the forge).
static func role_keys(defs, skills: Dictionary, plans: Array) -> Array:
	_ix(defs)
	var stations := {}
	for sid in plans:
		for tag in defs.get_def("structures", String(sid)).get("station_tags", NO_LIST):
			stations[String(tag)] = true
	var out := []
	for k in _learnable:
		if not k.begins_with(PROCESS):
			continue
		var d: Dictionary = defs.get_def("processes", id_of(k))
		var req: Dictionary = d.get("requires", NONE)
		var sk := String(d.get("skill", ""))
		var lvl := float(skills.get(sk, -1.0))
		var by_skill: bool = sk != "" and lvl >= ROLE_LEVEL and lvl >= float(req.get("skill_level", 0.0))
		var by_station: bool = stations.has(String(req.get("station", ""))) and (not bool(req.get("taught", false)) or skills.has(sk))
		if by_skill or by_station:
			out.append(k)
	return out


## A map person placed into the world (founding, or a place gained since): their role's recipes.
static func seed_person(defs, e, mp: Dictionary) -> void:
	for k in role_keys(defs, mp.get("skills", NONE), mp.get("plans", NO_LIST)):
		_add(e, k)


## A world founded now has nothing to convert.
static func mark_new(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai[MARK] = 1
		home.ai[BY_COLOUR] = 1


## Once a world from before 0.68: nobody loses what they've been doing (see the head of the file).
static func on_load(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or int(home.ai.get(MARK, 0)) > 0:
		return
	home.ai[MARK] = 1
	_ix(defs)
	var gets := {}   # person id -> {key: true}
	var people := {}
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and e.alive:
			people[int(id)] = e
			gets[int(id)] = {}
	var Work = Lazy.l("res://sim/systems/work.gd")
	for log in [world.events, world.homestead_history]:
		for ev in log:
			if ev.who.is_empty() or not gets.has(int(ev.who[0])):
				continue
			var mine: Dictionary = gets[int(ev.who[0])]
			match String(ev.kind):
				"made":
					var pid := String(ev.data.get("process", ""))
					if _state.has(pid):
						mine[process_key(pid)] = true
					elif pid == "folded":   # (a month and more ago: what they made, by item)
						for it in ev.data.get("made", NONE):
							for mp in _makers.get(String(it), NO_LIST):
								mine[process_key(String(mp))] = true
				"built":
					var t := String(ev.data.get("type", ""))
					if t != "":
						mine[STRUCTURE + t] = true
	var meta: Dictionary = world.map_meta()
	var homes := {}
	for b in meta.get("bonds", NO_LIST):
		if String(b.get("type", "")) == "home":
			homes[b.a] = b.b
	var Places = Lazy.l("res://sim/systems/places.gd")
	for mp in meta.get("people", NO_LIST):
		var who = Places.map_person(world, String(mp.name), String(homes.get(mp.id, "")))
		if who == null or not gets.has(int(who.id)):
			continue
		var sk: Dictionary = mp.get("skills", NONE).duplicate()
		for s in who.skills:
			sk[s] = maxf(float(sk.get(s, 0.0)), float(who.skills[s]))
		for k in role_keys(defs, sk, mp.get("plans", NO_LIST)):
			gets[int(who.id)][k] = true
	for id in people:
		var e = people[id]
		var mine: Dictionary = gets[id]
		for pid in _doing(e):
			if _state.has(pid):
				mine[process_key(pid)] = true
		for k in _learnable:   # a gated skill taught: its recipes up to their level, as they could before
			if not k.begins_with(PROCESS):
				continue
			var d: Dictionary = defs.get_def("processes", id_of(k))
			var sk := String(d.get("skill", ""))
			if sk == "" or not bool(defs.get_def("skills", sk).get("taught_gated", false)) or not e.skills.has(sk) or not Work.knows_skill(defs, e, sk):
				continue
			if float(e.skills.get(sk, 0.0)) >= float(d.get("requires", NONE).get("skill_level", 0.0)):
				mine[k] = true
		var ks: Array = mine.keys()
		ks.sort()
		for k in ks:
			if is_recipe(defs, k) and not is_default(defs, k):
				_add(e, k)


const BY_COLOUR := "dyed160"   # the homestead entity's stamp: `by_colour` has been round this world (it was "colour160" while cloth was dyed)

## 1.6 (dyes_by_colour; the designer: "Do we need a separate learned recipe for each different colour for
## each different type of clothing? Is there a smarter way to handle that?"): eighteen recipes became three
## colours. Once a world (Codec.from_dict): whoever knew one of the old ones knows
## its colour, and, where it was the sewing of a dyed garment, the garment too, so nothing they could make
## is lost; lessons half given, garments taken apart, and plans in writing are of the colour. Driven by:
## nothing (it only reads what was known). Returns how many people it changed.
static func by_colour(world, defs) -> int:
	_ix(defs)
	var home = world.entities.get(world.homestead)
	if home == null or home.ai.has(BY_COLOUR) or _by.is_empty():
		return 0
	home.ai[BY_COLOUR] = 1
	var n := 0
	for id in world.entity_ids():
		var e = world.entities[id]
		_plans_by_colour(e.inventory)
		if e.kind != "person":
			continue
		var had: Array = e.ai.get(RECIPES, NO_LIST)
		var old: Array = had.filter(func(pid): return _by.has(String(pid)))
		if not old.is_empty():
			n += 1
			e.ai[RECIPES] = had.filter(func(pid): return not _by.has(String(pid)))
			for pid in old:
				for key in [normal(PROCESS + String(pid)), process_key(String(pid))]:
					if not is_default(defs, key):
						_add(e, key)
		for k in e.learning.keys():   # (the hours of lessons on two blues are hours on blue)
			if _reads.has(String(k)):
				var to := normal(String(k))
				if not knows(world, defs, e, to):
					e.learning[to] = float(e.learning.get(to, 0.0)) + float(e.learning[k])
				e.learning.erase(k)
		var tries: Dictionary = e.ai.get(TRIES, NONE)
		if tries.keys().any(func(k): return _reads.has(String(k))):
			var out := {}
			for k in tries:
				var to := normal(String(k))
				if to == String(k) or not knows(world, defs, e, to):
					out[to] = int(out.get(to, 0)) + int(tries[k])
			if out.is_empty():
				e.ai.erase(TRIES)
			else:
				e.ai[TRIES] = out
	for s in world.structures:
		if s.get("storage") is Array:
			_plans_by_colour(s.storage)
	return n


static func _plans_by_colour(stacks: Array) -> void:
	for st in stacks:
		if st.has("plan") and _reads.has(String(st.plan)):
			st["plan"] = normal(String(st.plan))


## 1.3.1 (handaxe_known; the designer: "Does anyone in my village know the recipe for handaxes?"): the
## handaxe came in 1.3, and only a smith made with a new world was given it, so in an older world
## nobody knew it and nobody could ever teach it. On the first load by 1.3.1 (Codec.from_dict), once a
## land: in each village where nobody knows it, the best smith who forges axes does. Never the player,
## who asks for the lesson like anyone. Returns [[name, village id], ...].
static func give_handaxe(world, defs) -> Array:
	var out := []
	var key := process_key("forge_handaxe")
	if not is_recipe(defs, key) or is_default(defs, key):
		return out
	var Places = Lazy.l("res://sim/systems/places.gd")
	for p in world.map.places:
		var folk: Array = Places.members(world, String(p.id)).filter(func(o): return o.id != world.pc and o.alive and not o.ai.has("undead"))
		if folk.any(func(o): return knows(world, defs, o, key)):
			continue
		var best = null
		for o in folk:
			var lvl := float(o.skills.get("smithing", 0.0))
			if lvl >= ROLE_LEVEL and can_make(defs, o, "forge_axe") and (best == null or lvl > float(best.skills.get("smithing", 0.0))):
				best = o
		if best != null:
			_add(best, key)
			out.append([best.name, String(p.id)])
	return out


## The processes someone has in hand now: the work they are at (both tiers), a household job.
static func _doing(e) -> Array:
	var out := []
	if e.action is Dictionary and String(e.action.get("type", "")) == "work":
		out.append(String(e.action.get("process", "")))
	var w = e.t2.get("work") if e.t2 is Dictionary else null
	if w is Dictionary and w.has("process"):
		out.append(String(w.process))
	for k in ["hcraft", "cloth", "cart"]:
		var j = e.t2.get(k) if e.t2 is Dictionary else null
		if j is Dictionary and j.has("pid"):
			out.append(String(j.pid))
	return out
