extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Magic (design 4.2.2, slice 4). Anyone can learn it, and it has a price. The skill is
## taught-gated like medicine (thirty hours of teaching); each spell (data/spells) is then
## its own lesson from someone who knows it, and spells pass person to person that way
## alone in this slice, so a spell can die with its last practitioner. Learning a spell
## is a permanent gain with a permanent, related loss: a modifier on the entity that makes
## a need run down faster for good. Casting pays a temporary, related price: the need is
## drained at once, and nothing stops a caster paying more than they can bear (the weak
## stage, a collapse, a death: design 4.2.2). Neighbours stop short of that.
##
## Effects (Vocab.SPELL_EFFECTS): a bolt is a ranged blow with the spell as the weapon,
## thrown by Combat under method "magic" (each bolt pays the cast cost); warmth is a glow
## carried for a while (Needs.felt_temperature reads e.glow); mend gives HP back and treats
## one injury still inside its window; keep pauses the spoiling of the caster's pack
## (Spoilage reads e.keep_until). Everything that affects a decision is on the entity:
## spells, glow, keep_until, modifiers, learning["spell:<id>"].
##
## Dark magic (slice 6, systems/dark.gd): someone who knows the dark art (a spell of kind
## "art", never cast itself) may cast any utility spell with `from`: the price is paid from
## that person's need instead (`pay` with a payer), within the art's range. The one drained
## feels the symptom and remembers who was near; anyone awake within four tiles sees it
## (Dark.drained). In a mental break a dark caster's reflex casts are paid by whoever is
## nearest (`reflex`). A bolt's price stays the thrower's own: Combat pays it round by round.
##
## magic2 (design 4.2.2, 4.8), each hung on "magic requires balance":
## - Experiment: someone who knows magic and a spell may try to work out a spell marked
##   `experiment` without a teacher (`experiment {spell}`): EXPERIMENT_HOURS within a lit
##   fire's warmth, odds from their magic level and the spells they know, and the spell's
##   learn cost is theirs whether it works or not (a failure is the price alone, for a season: 0.94).
##   State on `ai.experiment` while it runs and `ai.experimented` (when the last ended).
## - Knit: cures an injury that has set on someone else; the healer bears the same hurt for
##   the spell's `days` (Injuries.bear, `ai.sympathy`). Neighbours knit only for someone they
##   think well of (KNIT_ASKED when asked, KNIT_UNASKED of their own accord), one at a time.
## - Ward: blows on the warded do `armour` less for `rounds` combat rounds (`ai.ward`); cast
##   from Do, or by Combat for an intent with `magic_casts: "ward"` (Protect) under method magic.
##
## 0.42 (docs/RELEASE_042_PLAN.md, M): a tree with shape.
## - `requires_spells`: a spell is taught, worked out or read only by someone who knows those
##   (`unmet`, `can_learn`, `experimentable`, Ruins). `way_on` is what the known spells open.
## - Bolts of different prices (firebolt warmth, frost shard rest, stone fist food,
##   thunderbolt warmth and rest): Combat throws `ready_bolt`, the hardest that can be paid
##   (a neighbour above the weak stage, the player short of the deadly one, a collapse counted
##   as deadly), so a mage with several fights on as one need runs low; the player may name
##   the one thrown first (`choose_bolt`, `ai.bolt`). `struck`: frost shard's chill.
## - Quicken (a field's crop grows on, once: `quickened` on the crop), Calm (beasts turned
##   away on a nerve save; kept and straying ones soothed for taming: `ai.calmed_until`),
##   Far sight (the household's map: Explore.reveal). Villagers quicken their home fields
##   (reflex beside one, `day` away from the player) and calm what hunts them (`fight_cast`).

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Light := preload("res://sim/systems/light.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Work := preload("res://sim/systems/work.gd")
const Dark := preload("res://sim/systems/dark.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

const SPENT_FLOOR := 3   # 0.57: a spell's price on the body never takes an attribute below this
const SKILL := "magic"
## A spell lesson: this long idle beside a teacher who knows it (counted in learning["spell:<id>"]).
const LESSON_HOURS := 8.0
## The promise a teacher makes for a spell lesson: the lesson, with time to walk over and eat.
const LESSON_PROMISE_HOURS := 10.0
## Every cast is this much practice of the magic skill.
const PRACTICE_HOURS := 0.5
## A neighbour casts hearthglow when their warmth has fallen to this and it's cold where they stand.
const NPC_COLD_BELOW := 60.0
## magic2: working a spell out alone.
const EXPERIMENT_HOURS := 4
const EXPERIMENT_BASE := 0.10        # the odds before anything is known...
const EXPERIMENT_PER_LEVEL := 0.03   # ...and each level of magic...
const EXPERIMENT_PER_SPELL := 0.04   # ...and each spell already known (not an art)...
const EXPERIMENT_CAP := 0.60         # ...never better than this
const EXPERIMENT_REST := 3 * Clock.DAY   # between one attempt's end and the next
const EXPERIMENT_PRACTICE := 1.0     # hours of magic practice an attempt counts as, win or lose
## 0.34 (playtest: "a single button, Experiment with magic... if I'm exhausted maybe I learn a
## spell that needs rest"): an attempt names no spell. What the seeker lacks steers what they
## reach toward: each open spell weighs this floor + how far its cast cost's need is from full
## + half how far its learn cost's need is. The dark spells are never reached for by chance:
## seeking one stays a choice made by name.
const EXPERIMENT_LEAN_FLOOR := 10.0
## magic2: a neighbour knits for someone who asks only at this regard; unasked, at this.
const KNIT_ASKED := 40.0
const KNIT_UNASKED := 60.0
## And the one knitted thinks this much more of the healer.
const KNIT_THANKS := 10.0
const NONE := {}
const NO_LIST := []
const HERMITAGE := "hermitage"   # 0.64: the hermit's place id (the data's maps and every made map)


# --- knowing and learning -----------------------------------------------------------------

static func knows(e, spell: String) -> bool:
	return e.spells.has(spell)


## The spells someone knows, sorted (never e.spells' own order).
static func known(e) -> Array:
	var out: Array = e.spells.duplicate()
	out.sort()
	return out


## The utility spells someone knows, sorted: what the Do sheet lists (0.58: with the innate ones,
## Tend the land, for anyone who knows magic).
static func known_utility(defs, e) -> Array:
	var out: Array = known(e).filter(func(id): return defs.get_def("spells", id).get("kind", "") == "utility")
	var inn := innate(defs, e)
	if not inn.is_empty():
		for id in inn:
			if not out.has(id):
				out.append(id)
		out.sort()
	return out


## 0.58 (playtest: "anyone who knows magic automatically knows that spell and it has no cost to
## learn"): the spells marked `innate` are known to everyone with the magic skill, however they
## came by it (taught, a spell learned, the map, a birth), so they are never in `e.spells`: nothing
## to give on load or on learning, nothing taught or worked out, and `e.spells` stays the spells
## learned at a price (what "knows a spell" means to the ways of a village, the stories, Purpose).
static func innate_ids(defs) -> Array:
	var key: int = defs.get_instance_id()
	if _innate_key != key:
		_innate_key = key
		_innate = []
		for id in defs.ids("spells"):
			if defs.get_def("spells", id).get("innate", false):
				_innate.append(id)
	return _innate

static var _innate_key := -1
static var _innate: Array = []


## The innate spells `e` knows: all of them with the magic skill, else none. Sorted.
static func innate(defs, e) -> Array:
	return innate_ids(defs) if e.skills.has(SKILL) else []


static func is_innate(defs, spell: String) -> bool:
	return bool(defs.get_def("spells", spell).get("innate", false))


## Whether `e` knows `spell`: learned, or innate and they know magic.
static func knows_spell(defs, e, spell: String) -> bool:
	return e.spells.has(spell) or (e.skills.has(SKILL) and is_innate(defs, spell))


## The spells `teacher` could teach `student`: known to one, not the other, sorted.
static func teachable(_defs, teacher, student) -> Array:
	return known(teacher).filter(func(id): return not student.spells.has(id))


## "" if `student` could take a lesson in the spell now, else why not.
static func can_learn(defs, student, spell: String) -> String:
	if not defs.has("spells", spell):
		return "unknown spell \"%s\"" % spell
	if knows(student, spell):
		return "%s already knows %s." % [student.name, defs.get_def("spells", spell).label.to_lower()]
	if not student.skills.has(SKILL):
		return "Be taught %s first." % defs.get_def("skills", SKILL).label.to_lower()
	var missing := unmet(defs, student, spell)   # 0.42: the tree
	if not missing.is_empty():
		return "%s builds on %s: learn %s first." % [defs.get_def("spells", spell).label, spell_labels(defs, missing), "it" if missing.size() == 1 else "them"]
	if not magic_enough(defs, student, spell):   # 0.64: the deeper spells want a mage further on
		return "%s is for those further on in magic: magic %d first (%s has %d)." % [defs.get_def("spells", spell).label, min_magic(defs, spell), student.name, int(float(student.skills.get(SKILL, 0.0)))]
	return ""


## 0.64: the magic level a spell asks of whoever would learn it (0: none past knowing magic).
static func min_magic(defs, spell: String) -> int:
	return int(defs.get_def("spells", spell).get("min_magic", 0))


## 0.64: whether `e`'s magic (the level itself, whole) reaches the spell's minimum.
static func magic_enough(defs, e, spell: String) -> bool:
	return int(float(e.skills.get(SKILL, 0.0))) >= min_magic(defs, spell)


# --- the tree (0.42) ------------------------------------------------------------------------

## The spells `spell` builds on (`requires_spells`) that `e` doesn't know yet, in data order.
static func unmet(defs, e, spell: String) -> Array:
	return defs.get_def("spells", spell).get("requires_spells", []).filter(func(r): return not knows(e, String(r)))


## The spells that build on `spell` (what knowing it opens), sorted.
static func opens(defs, spell: String) -> Array:
	var out := []
	for id in defs.ids("spells"):
		if spell in defs.get_def("spells", id).get("requires_spells", []):
			out.append(id)
	out.sort()
	return out


## The spells `e` could take on next: not known, not an art, nothing unmet, and building on
## something they know (the way on from where they stand), sorted. The Magic tab lists them.
static func way_on(defs, e) -> Array:
	var out := []
	for id in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", id)
		if knows(e, id) or d.kind == "art" or d.get("requires_art", false) or d.get("requires_spells", []).is_empty():
			continue
		if unmet(defs, e, id).is_empty():
			out.append(id)
	out.sort()
	return out


## Where a spell can be had: "taught", "worked out alone", "written at the cave"...
static func sources_words(defs, spell: String) -> String:
	var bits := PackedStringArray(["taught by someone who knows it"])
	var d: Dictionary = defs.get_def("spells", spell)
	if d.get("experiment", false):
		bits.append("worked out alone")
	var sites := PackedStringArray()
	for sid in defs.ids("structures"):
		for f in defs.get_def("structures", sid).get("finds", []):
			if String(f.get("what", "")) == "spell" and spell in f.get("spells", []):
				sites.append(String(defs.get_def("structures", sid).label).to_lower())
	if not sites.is_empty():
		bits.append("read at the %s" % " or the ".join(sites))
	return ", ".join(bits.slice(0, bits.size() - 1)) + (" or " if bits.size() > 1 else "") + bits[-1]


static func spell_labels(defs, ids: Array) -> String:
	var ls: Array = ids.map(func(i): return String(defs.get_def("spells", String(i)).get("label", i)).to_lower())
	if ls.size() <= 1:
		return "".join(ls)
	return Words.and_list(ls)


## The spell is theirs: its learn cost goes on their modifiers for good (Needs.rate_mult
## reads them), recorded in the homestead's history. A teacher of -1 is no one (a tool, or
## `worked_out`: an experiment that succeeded, magic2).
static func learn(world, defs, student, spell: String, teacher_id := -1, worked_out := false) -> void:
	if knows(student, spell):
		return
	var d: Dictionary = defs.get_def("spells", spell)
	student.spells.append(spell)
	student.spells.sort()
	if not student.skills.has(SKILL):
		student.skills[SKILL] = 1.0
	var lc: Dictionary = d.learn_cost
	for part in learn_parts(defs, spell):   # 0.57: a lasting price on one or more needs...
		student.modifiers.append({"need": part.need, "rate_mult": float(part.rate_mult), "source": "spell:" + spell})
	var spent := _spend_attribute(world, student, lc)   # ...and/or on the body (Knit: Strength; the raising: maybe)
	student.learning.erase("spell:" + spell)
	var who := [student.id] if teacher_id < 0 else [student.id, teacher_id]
	var data := {"spell": spell, "need": String(lc.get("need", "")), "rate_mult": float(lc.get("rate_mult", 1.0))}
	if spent > 0:
		data["spent"] = {String(lc.attribute.id): spent}
	if worked_out:
		data["experiment"] = true
	Lazy.l("res://sim/systems/gratitude.gd").learned(world, defs, student, teacher_id, "spell:" + spell, data)   # 1.6 (teaching_regard)
	world.record("learned_spell", who, data, true)
	if Dark.is_art(defs, spell):   # 0.88: every god holds the hollow art taboo: theirs leaves them
		Lazy.l("res://sim/systems/gods.gd").learned_art(world, defs, student)


## 0.57 (playtest): a learn cost's lasting needs: its own `need`, then its `also` (Keep: water and food).
static func learn_parts(defs, spell: String) -> Array:
	var lc: Dictionary = defs.get_def("spells", spell).get("learn_cost", NONE)
	var out := []
	if lc.has("need"):
		out.append({"need": String(lc.need), "rate_mult": float(lc.rate_mult)})
	for a in lc.get("also", []):
		out.append({"need": String(a.need), "rate_mult": float(a.rate_mult)})
	return out


## 0.57 (playtest: "knit learn cost should be strength"; the raising "maybe 50% chance it
## permanently decreases strength"): a learn cost's `attribute` {id, by, ?chance} lowers it for
## good: the point is gone and the body can't train it back (`ai.spent`, read by Body.day).
## The draw is made only when there is a chance to draw. Returns how much was spent.
static func _spend_attribute(world, e, lc: Dictionary) -> int:
	if not lc.has("attribute"):
		return 0
	var at: Dictionary = lc.attribute
	if at.has("chance") and world.rng.randf() >= float(at.chance):
		return 0
	var a := String(at.id)
	var by := mini(int(at.by), maxi(0, int(e.attributes.get(a, 10)) - SPENT_FLOOR))
	if by <= 0:
		return 0
	e.attributes[a] = int(e.attributes.get(a, 10)) - by
	var sp: Dictionary = e.ai.get("spent", {})
	sp[a] = int(sp.get(a, 0)) + by
	e.ai["spent"] = sp
	return by


## A tick of a spell lesson (Sim._teach_tick, while the student stands with the teacher):
## true when the hours are in and the spell has been learned.
static func lesson_tick(world, defs, teacher, student, spell: String, hours: float) -> bool:
	if can_learn(defs, student, spell) != "":
		return true  # nothing left to teach (or nothing that can be): the lesson is over
	var key := "spell:" + spell
	student.learning[key] = float(student.learning.get(key, 0.0)) + hours
	if student.learning[key] < LESSON_HOURS:
		return false
	learn(world, defs, student, spell, teacher.id)
	return true


## How far a lesson in a spell has come, 0..1.
static func lesson_progress(student, spell: String) -> float:
	return clampf(float(student.learning.get("spell:" + spell, 0.0)) / LESSON_HOURS, 0.0, 1.0)


# --- working a spell out alone (magic2, design 4.2.2 "rare experimentation") ----------------

## The spells `e` could try to work out: marked `experiment` in the data, not known, sorted.
static func experimentable(defs, e) -> Array:
	var out := []
	for id in defs.ids("spells"):
		var sd: Dictionary = defs.get_def("spells", id)
		if sd.get("experiment", false) and not knows(e, id) and (not sd.get("requires_art", false) or not Dark.art_of(defs, e).is_empty()) \
				and unmet(defs, e, id).is_empty():   # 0.42: only what builds on what they know
			out.append(id)
	out.sort()
	return out


## The odds of an attempt, 0..EXPERIMENT_CAP: magic level and the spells already known.
static func experiment_chance(defs, e) -> float:
	var spells := 0
	for id in e.spells:
		if defs.get_def("spells", id).get("kind", "") != "art":
			spells += 1
	var c := EXPERIMENT_BASE + EXPERIMENT_PER_LEVEL * float(e.skills.get(SKILL, 0.0)) + EXPERIMENT_PER_SPELL * spells
	return clampf(c, 0.0, EXPERIMENT_CAP)


## The odds as the whole percent the attempt rolls against (and the screen shows).
static func experiment_percent(defs, e) -> int:
	return roundi(experiment_chance(defs, e) * 100.0)


## The spells an open experiment may reach toward: worked out alone, not known, not dark.
static func experiment_open(defs, e) -> Array:
	return experimentable(defs, e).filter(func(id): return not defs.get_def("spells", id).get("requires_art", false))


## How strongly `e` leans toward `spell` now: what it draws on is what they lack.
static func experiment_weight(defs, e, spell: String) -> float:
	var sd: Dictionary = defs.get_def("spells", spell)
	var w := EXPERIMENT_LEAN_FLOOR
	var cast_need := String(sd.get("cast_cost", {}).get("need", ""))
	if cast_need != "" and e.needs.has(cast_need):
		w += 100.0 - float(e.needs[cast_need])
	var learn_need := String(sd.get("learn_cost", {}).get("need", ""))
	if learn_need != "" and e.needs.has(learn_need):
		w += 0.5 * (100.0 - float(e.needs[learn_need]))
	return w


## The leaning, for the screen: {need: the cast need most likely reached toward, share: 0..1}
## ({} when nothing is open).
static func experiment_lean(defs, e) -> Dictionary:
	var by := {}
	var total := 0.0
	for sp in experiment_open(defs, e):
		var n := String(defs.get_def("spells", sp).get("cast_cost", {}).get("need", ""))
		var w := experiment_weight(defs, e, sp)
		by[n] = float(by.get(n, 0.0)) + w
		total += w
	if total <= 0.0:
		return {}
	var best := ""
	var keys: Array = by.keys()
	keys.sort()
	for n in keys:
		if best == "" or float(by[n]) > float(by[best]):
			best = n
	return {"need": best, "share": float(by[best]) / total}


## Which spell an open attempt reaches toward, drawn now from `world.rng` by the weights.
static func experiment_pick(world, defs, e) -> String:
	var open := experiment_open(defs, e)
	if open.is_empty():
		return ""
	var total := 0.0
	for sp in open:
		total += experiment_weight(defs, e, sp)
	var r: float = world.rng.randf() * total
	for sp in open:
		r -= experiment_weight(defs, e, sp)
		if r <= 0.0:
			return sp
	return open[-1]


## "" if `e` could start an open attempt now, else why not.
static func experiment_open_refusal(world, defs, e) -> String:
	var open := experiment_open(defs, e)
	if open.is_empty():
		return "There's nothing left that %s could work out alone." % e.name
	return experiment_refusal(world, defs, e, open[0])


## "" if `e` could start working out `spell` now, else why not.
static func experiment_refusal(world, defs, e, spell: String) -> String:
	if not defs.has("spells", spell):
		return "unknown spell \"%s\"" % spell
	var d: Dictionary = defs.get_def("spells", spell)
	if knows(e, spell):
		return "%s already knows %s." % [e.name, String(d.label).to_lower()]
	if not d.get("experiment", false):
		return "%s can't be worked out alone: it has to be taught." % d.label
	if d.get("requires_art", false) and Dark.art_of(defs, e).is_empty():
		return "Only someone who knows the hollow art could even begin."
	if not unmet(defs, e, spell).is_empty():   # 0.42
		return "%s builds on %s: know that first." % [d.label, spell_labels(defs, unmet(defs, e, spell))]
	if not e.skills.has(SKILL):
		return "Be taught %s first." % defs.get_def("skills", SKILL).label.to_lower()
	# 0.46.1 (playtest: "just learned magic from Perrin. I don't know any spells yet but there should
	# be an experiment button"): with Maud long dead, a first spell needn't wait on a teacher. The
	# tree keeps a beginner to the spells that build on nothing, and each spell known adds to the
	# odds (experiment_percent), so a first one is the hardest.
	if e.action != null and e.action.type == "sleep":
		return "%s is asleep." % e.name
	if not e.combat.is_empty():
		return "Not in the middle of a fight."
	var since := int(e.ai.get("experimented", -EXPERIMENT_REST))
	if world.time - since < EXPERIMENT_REST:
		var hours: int = ceili(float(since + EXPERIMENT_REST - world.time) / Clock.HOUR)
		return "The last attempt is still too fresh: try again in %s." % (("%d days" % ceili(hours / 24.0)) if hours > 36 else ("%d h" % hours))
	if e.pos == null or world.warmth_at(e.pos) <= 0.0:
		return "Work it out by a lit fire."
	return ""


## Starts the attempt: an action that runs while time runs (Sim calls experiment_tick), with
## the odds fixed now, as the screen stated them. With no spell named (0.34: the one button),
## the spell reached toward is drawn now from what `e` lacks (experiment_pick) and kept on
## the attempt (`open`), unshown until it ends. "" or why not.
static func begin_experiment(world, defs, e, spell: String) -> String:
	var open := spell == ""
	var why := experiment_open_refusal(world, defs, e) if open else experiment_refusal(world, defs, e, spell)
	if why != "":
		return why
	if open:
		spell = experiment_pick(world, defs, e)
	e.action = {"type": "experiment", "spell": spell}
	e.ai["experiment"] = {"spell": spell, "since": world.time, "until": world.time + EXPERIMENT_HOURS * Clock.HOUR,
			"pct": experiment_percent(defs, e)}
	if open:
		e.ai.experiment["open"] = 1
	return ""


## Each step of an attempt: at its end, the roll. Either way the learn cost goes on and the
## attempt counts as practice; on a success the spell is theirs (learned_spell with `experiment`)
## and the cost for good, on a failure only the price, for a season (`experiment_failed`; 0.94: the
## need modifiers' `until`, and an attribute point owed back, `ai.spent_back`). Walking away or sleeping
## before the end loses the hours and costs nothing.
static func experiment_tick(world, defs, e) -> void:
	var x: Dictionary = e.ai.get("experiment", NONE)
	if x.is_empty() or String(x.spell) != String(e.action.get("spell", "")):
		e.action = null
		e.ai.erase("experiment")
		return
	if world.time < int(x.until):
		return
	var spell := String(x.spell)
	e.action = null
	e.ai.erase("experiment")
	e.ai["experimented"] = world.time
	Work.grow_skill(defs, e, SKILL, EXPERIMENT_PRACTICE)
	if knows(e, spell):
		return
	# 0.31+ (design 3): a spell that almost certainly kills whoever seeks it, won or lost.
	var kills: float = Lazy.l("res://sim/systems/undead.gd").seeking_kills(defs, spell)
	if kills > 0.0 and world.rng.randf() < kills:
		world.record("seeking_killed", [e.id], {"spell": spell}, true)
		Needs.die(world, defs, e, "the dark")
		return
	if world.rng.randi_range(1, 100) <= int(x.pct):
		learn(world, defs, e, spell, -1, true)
		return
	var lc: Dictionary = defs.get_def("spells", spell).learn_cost
	# 0.94 (designer): a failed attempt's price wears off after a season; only learning is for good.
	var wears: int = world.time + failed_cost_days(defs) * Clock.DAY
	for part in learn_parts(defs, spell):
		e.modifiers.append({"need": part.need, "rate_mult": float(part.rate_mult), "source": "experiment:" + spell, "until": wears})
	var fail := {"spell": spell, "need": String(lc.get("need", "")), "rate_mult": float(lc.get("rate_mult", 1.0)), "pct": int(x.pct)}
	var spent := _spend_attribute(world, e, lc)   # 0.57: win or lose, the body's price too
	if spent > 0:
		fail["spent"] = {String(lc.attribute.id): spent}
		_owe_back(e, spell, String(lc.attribute.id), spent, wears)   # 0.94 (the designer): the point comes back with the rest
	world.record("experiment_failed", [e.id], fail, true)


## 0.94: how long a failed attempt's lasting price lasts, in days (data: spellcraft.failed_cost_days).
static func failed_cost_days(defs) -> int:
	return int(defs.config.get("spellcraft", {}).get("failed_cost_days", 15))


## 0.94: an older world's failed-attempt prices were for good: they wear off a season from load.
## The attribute point a failure took comes back with them where the log still tells of it (an
## `experiment_failed` with `spent`, by someone whose untimed price for that spell is being timed
## now: so once), never more than they have spent; one no record tells of stays lost.
static func wear_old_failures(world, defs) -> void:
	var wears: int = world.time + failed_cost_days(defs) * Clock.DAY
	var timed := {}   # entity id -> {spell: true}, the old failures timed now
	for e in world.entities.values():
		for mod in e.modifiers:
			if String(mod.get("source", "")).begins_with("experiment:") and not mod.has("until"):
				mod["until"] = wears
				if not timed.has(e.id):
					timed[e.id] = {}
				timed[e.id][String(mod.source).trim_prefix("experiment:")] = true
	if timed.is_empty():
		return
	for ev in world.events:
		if ev.kind != "experiment_failed" or not ev.data.has("spent") or ev.who.is_empty():
			continue
		var e = world.entities.get(int(ev.who[0]))
		var sp := String(ev.data.get("spell", ""))
		if e == null or not timed.has(e.id) or not timed[e.id].has(sp):
			continue
		for a in ev.data.spent:
			var owed := 0
			for o in e.ai.get(SPENT_BACK, []):
				if String(o.a) == String(a):
					owed += int(o.by)
			var by := mini(int(ev.data.spent[a]), int(e.ai.get("spent", {}).get(String(a), 0)) - owed)
			if by > 0:
				_owe_back(e, sp, String(a), by, wears)


## 0.94 (the designer, 2026-12-19: "a failed spell experiment's attribute point now comes back after
## the season too, like its needs price; only learning a spell is for good"): what a failure took
## from an attribute, owed back at `until` (`ai.spent_back`, a list: [{s, a, by, until}]).
const SPENT_BACK := "spent_back"


static func _owe_back(e, spell: String, a: String, by: int, until: int) -> void:
	var owed: Array = e.ai.get(SPENT_BACK, [])
	owed.append({"s": spell, "a": a, "by": by, "until": until})
	e.ai[SPENT_BACK] = owed


## 0.94: modifiers with an `until` past are dropped (from Hardening.day, the day's turn), and a
## failed attempt's attribute point owed back comes back then (`experiment_eased`).
static func wear_off(world, e) -> void:
	var i: int = e.modifiers.size() - 1
	while i >= 0:
		var mod = e.modifiers[i]
		if mod.has("until") and world.time >= int(mod.until):
			e.modifiers.remove_at(i)
		i -= 1
	if not e.ai.has(SPENT_BACK):
		return
	var left := []
	for o in e.ai[SPENT_BACK]:
		if world.time < int(o.until):
			left.append(o)
			continue
		var a := String(o.a)
		var sp: Dictionary = e.ai.get("spent", {})
		var by := mini(int(o.by), int(sp.get(a, 0)))   # (never more back than is still spent)
		if by <= 0:
			continue
		e.attributes[a] = int(e.attributes.get(a, 10)) + by
		sp[a] = int(sp[a]) - by
		if int(sp[a]) <= 0:
			sp.erase(a)
		if sp.is_empty():
			e.ai.erase("spent")
		world.record("experiment_eased", [e.id], {"spell": String(o.s), "attribute": a, "by": by}, e.id == world.pc)
	if left.is_empty():
		e.ai.erase(SPENT_BACK)
	else:
		e.ai[SPENT_BACK] = left


## How far an attempt has come, 0..1 (the screen's bar), or -1 when none is under way.
static func experiment_progress(world, e) -> float:
	var x: Dictionary = e.ai.get("experiment", NONE)
	if x.is_empty():
		return -1.0
	return clampf(float(world.time - int(x.since)) / maxf(1.0, float(int(x.until) - int(x.since))), 0.0, 1.0)


## A map person who has lived since before the map taught them a spell (knit and ward, magic2;
## glimmer, 0.12) learns it on load, as the map's people know theirs: for free, the way they
## came. Found by name and home. Nothing to do once they know them all. Never an art: the
## dark art is taught on trust (Dark.TEACH_OPINION), and an older world's Maud stays without it
## (check_dark's an_old_world_still_loads holds that).
static func populate_map(world, defs) -> void:
	var meta: Dictionary = world.map_meta()
	var homes := {}
	for b in meta.get("bonds", []):
		if b.type == "home":
			homes[b.a] = b.b
	var hermits := {}
	for pl in meta.get("places", []):
		if String(pl.get("id", "")) == "hermitage" or (pl.get("kind", "") is String and String(pl.get("kind", "")) == "hermitage"):
			hermits[String(pl.id)] = true
	for mp in meta.get("people", []):
		if (mp.get("spells", []).is_empty() and mp.get("skills", {}).is_empty()) or not homes.has(mp.id) or not world.place_ids.has(homes[mp.id]):
			continue
		for e in [Places.map_person(world, String(mp.name), String(homes[mp.id]))]:
			if e == null:
				continue
			# 0.35 (the player's world: "whoever could teach me smithing is dead, I think"): Orrin
			# was alive, but the world predates smithing, and skills the map has given its people
			# since were never added on load (spells were). A skill they lack entirely comes at
			# the map's level; one they have is left as it is.
			# 0.41: the map's build for them (Orrin the smith is strong), once, in older worlds
			# whose people were all made at 10s; attributes earned since stay as they are.
			if not e.ai.has("map_build"):
				for a in mp.get("attributes", {}):
					if int(e.attributes.get(a, 10)) == 10:
						e.attributes[a] = int(mp.attributes[a])
				e.ai["map_build"] = true
			Lazy.l("res://sim/systems/traits.gd").give_map(defs, e, mp)   # 0.41: their personality, once
			if not mp.get("lore", []).is_empty() and not e.ai.get("lore_from_map", false):   # 0.46: what the map says they know (the hermit's poisons), once
				var lr: Array = e.ai.get("lore", []).duplicate()
				for l in mp.lore:
					if not l in lr:
						lr.append(l)
				lr.sort()
				e.ai["lore"] = lr
				e.ai["lore_from_map"] = true
			var sks: Array = mp.get("skills", {}).keys()
			sks.sort()
			for sk in sks:
				if defs.has("skills", sk) and not e.skills.has(sk):
					e.skills[sk] = float(mp.skills[sk])
			var sps: Array = mp.get("spells", []).duplicate()
			if hermits.has(String(homes[mp.id])):
				# 0.64: a world whose map is kept in its save (made from its seed) has the hermit the map
				# had then: what the hermitage teaches now comes from the config as well
				sps.append_array(defs.config.get("mapgen", NONE).get("hermitage", NONE).get("spells", []))
			for sp in sps:
				if defs.has("spells", sp) and not e.spells.has(sp) and defs.get_def("spells", sp).kind != "art":
					e.spells.append(sp)
			e.spells.sort()


# --- spellcraft (0.82 Magic Expansion: spells grow with use, and cool between casts) ----------
## The designer, 2026-12-06. Every cast paid (`pay`: a bolt, a utility spell, an aura raised, an
## enchantment laid, a rite, an unweaving; one drawn from someone else counts for the art too) earns its
## caster XP in that spell, hidden (`ai.sx` {spell: xp}). At spellcraft.first XP, then x ratio, then x
## ratio again (8, 24, 72), the spell grows one of its own `modifiers` (data/spells) not had yet,
## drawn by a hash of the world, the person, the spell and the step (`ai.sm` {spell: bit mask over the
## data's order}; never world.rng). The player can't choose it; it is shown on the spell once had
## (`mod_words`). Each adds use or value and its `cost` to the price (`mod_mult`): numbers added to the
## effect (`effect_of`: a ward's armour, a glow's warmth, an aura's radius, a bolt's damage `bonus`),
## more range (`range_of`), or what follows a cast that took (`took`, `struck`): the next cast free
## (`ai.mf`), a burn (`combat.burn`, a round at a time: `burn_round`), a quickened step, a stun, a
## block on an unwoven spell (its caster's cooldown). Villagers the same (parity).
## Cooldowns: each spell's `cooldown`, in combat rounds (`ai.cd` {spell: rounds left}), set when it is
## paid in a fight in the bubble (out of one a cast is paced by its price, as before); a round off at each of the caster's rounds in a fight (`Combat.tick`), a minute's
## worth (spellcraft.per_minute) once a minute out of one (`tick`). A spell cooling isn't cast
## (`can_cast`), and a bolt cooling gives way to the next bolt, then to the method's fallback (`ready_bolt`,
## Combat._gives_way "cooling"). Cost: whole numbers on `ai`; nothing a tick for anyone who never casts.
const XP := "sx"
const MODS := "sm"
const COOL := "cd"
const FREE := "mf"
const SEEDED := "sx082"   # on the homestead: the casters of an older world given their XP, once

static func craft(defs) -> Dictionary:
	return defs.config.get("spellcraft", NONE)


## Hidden XP in a spell.
static func xp_of(e, spell: String) -> int:
	return int(e.ai.get(XP, NONE).get(spell, 0))


## The XP the k-th modifier (1-based) comes at: first x ratio^(k-1).
static func threshold(defs, k: int) -> int:
	var c := craft(defs)
	return roundi(float(c.get("first", 8)) * pow(float(c.get("ratio", 3.0)), float(maxi(0, k - 1))))


static func mask_of(e, spell: String) -> int:
	return int(e.ai.get(MODS, NONE).get(spell, 0)) if e != null else 0


static func _count(mask: int) -> int:
	var n := 0
	while mask > 0:
		n += mask & 1
		mask >>= 1
	return n


## The modifiers `e` has grown in a spell, in the data's order.
static func mods_of(defs, e, spell: String) -> Array:
	var mask := mask_of(e, spell)
	if mask == 0:
		return []
	var out := []
	var list: Array = defs.get_def("spells", spell).get("modifiers", [])
	for i in list.size():
		if mask & (1 << i):
			out.append(list[i])
	return out


## The first modifier had in a spell with `key`, or {}.
static func mod_with(defs, e, spell: String, key: String) -> Dictionary:
	if mask_of(e, spell) == 0:
		return NONE
	for m in mods_of(defs, e, spell):
		if m.has(key):
			return m
	return NONE


## The price, x this: 1 + the costs of the modifiers had.
static func mod_mult(defs, e, spell: String) -> float:
	if e == null or mask_of(e, spell) == 0:
		return 1.0
	var m := 1.0
	for md in mods_of(defs, e, spell):
		m += float(md.get("cost", 0.0))
	return m


## The spell's reach for `e`: its range and the range its modifiers add.
static func range_of(defs, e, spell: String) -> int:
	var r := int(defs.get_def("spells", spell).get("range", 0))
	if e != null and mask_of(e, spell) != 0:
		for md in mods_of(defs, e, spell):
			r += int(md.get("range", 0))
	return r


## The spell's effect as `e` casts it: its numbers and what the modifiers add (a bolt's `bonus`
## damage). The base dictionary itself for anyone without a modifier in it (never changed: read only).
static func effect_of(defs, e, spell: String) -> Dictionary:
	var base: Dictionary = defs.get_def("spells", spell).get("effect", NONE)
	var mask := mask_of(e, spell)
	if mask == 0:
		return base
	if _fx_defs != defs.get_instance_id():
		_fx_defs = defs.get_instance_id()
		_fx_memo = {}
	var key := "%s|%d" % [spell, mask]
	var got = _fx_memo.get(key)
	if got != null:
		return got
	var out := base.duplicate()
	for md in mods_of(defs, e, spell):
		var add: Dictionary = md.get("add", NONE)
		for k in add:
			var v = out.get(k, 0)
			out[k] = (int(v) + int(add[k])) if (v is int and float(add[k]) == floorf(float(add[k]))) else (float(v) + float(add[k]))
	_fx_memo[key] = out
	return out

static var _fx_defs := -1
static var _fx_memo := {}


## The spell's cooldown, in combat rounds.
static func cooldown(defs, spell: String) -> int:
	return int(defs.get_def("spells", spell).get("cooldown", 0))


## Rounds before `e` can cast `spell` again (0: ready).
static func cooling(e, spell: String) -> int:
	return int(e.ai.get(COOL, NONE).get(spell, 0)) if e.ai.has(COOL) else 0


## `rounds` off every cooldown `e` has; the spent ones forgotten (so the save doesn't carry them).
static func cool(e, rounds: int) -> void:
	var cd: Dictionary = e.ai.get(COOL, NONE)
	if cd.is_empty():
		e.ai.erase(COOL)
		return
	for sp in cd.keys():
		var left := int(cd[sp]) - rounds
		if left > 0:
			cd[sp] = left
		else:
			cd.erase(sp)
	if cd.is_empty():
		e.ai.erase(COOL)


## A spell starts cooling (paid in the bubble; or blocked by an unweaving: at least `rounds`).
static func set_cool(e, spell: String, rounds: int) -> void:
	if rounds <= 0:
		return
	var cd: Dictionary = e.ai.get(COOL, {})
	cd[spell] = maxi(int(cd.get(spell, 0)), rounds)
	e.ai[COOL] = cd


## A cast's XP: the spell's, and maybe a modifier with it.
static func gain(world, defs, e, spell: String) -> void:
	var c := craft(defs)
	if c.is_empty() or not defs.has("spells", spell):
		return
	var sx: Dictionary = e.ai.get(XP, {})
	sx[spell] = int(sx.get(spell, 0)) + int(c.get("cast_xp", 1))
	e.ai[XP] = sx
	_grow(world, defs, e, spell, false)


## Every modifier the spell's XP has reached and `e` hasn't grown yet, one at a time: the step's draw
## among those not had (a hash: the same in every run). `quiet`: no event (an older world's casters).
## Returns how many were grown.
static func _grow(world, defs, e, spell: String, quiet: bool) -> int:
	var list: Array = defs.get_def("spells", spell).get("modifiers", [])
	var mask := mask_of(e, spell)
	var had := _count(mask)
	var xp := xp_of(e, spell)
	var n := 0
	while had < list.size() and xp >= threshold(defs, had + 1):
		var open := []
		for i in list.size():
			if not (mask & (1 << i)):
				open.append(i)
		var pick: int = open[absi(("%d|%d|%s|%d" % [int(world.world_seed), int(e.id), spell, had + 1]).hash()) % open.size()]
		mask |= 1 << pick
		had += 1
		n += 1
		var sm: Dictionary = e.ai.get(MODS, {})
		sm[spell] = mask
		e.ai[MODS] = sm
		if not quiet:
			world.record("spell_grew", [e.id], {"spell": spell, "mod": String(list[pick].id)}, e.id == world.pc)
	return n


## Once (stamped on the homestead): everyone alive who knows magic starts with spellcraft.per_level XP
## a level of magic in each spell they know (the innate too), and the modifiers that reaches, quietly:
## an older world's casters (and a new world's cast) aren't blank. Returns how many were given XP.
static func seed_xp(world, defs) -> int:
	var hs = world.entities.get(world.homestead)
	var c := craft(defs)
	if c.is_empty() or hs == null or int(hs.ai.get(SEEDED, 0)) > 0:
		return 0
	hs.ai[SEEDED] = 1
	var n := 0
	for e in world.living_people():
		if e.kind != "person" or not e.skills.has(SKILL):
			continue
		var lvl := float(e.skills.get(SKILL, 0.0))
		var sx: Dictionary = e.ai.get(XP, {})
		var given := false
		for sp in known(e) + innate(defs, e):
			if sx.has(sp) or not defs.has("spells", sp):
				continue
			sx[sp] = roundi(lvl * float(c.get("per_level", 0.0)))
			given = true
		if not given:
			continue
		e.ai[XP] = sx
		for sp in sx:
			_grow(world, defs, e, String(sp), true)
		n += 1
	return n


## A cast that took (not awry): the next of it free, if a modifier says so (a utility spell's in `pay`,
## a bolt's when it strikes: `struck`).
static func _free_after(defs, e, spell: String) -> void:
	if not mod_with(defs, e, spell, "free_next").is_empty():
		var f: Dictionary = e.ai.get(FREE, {})
		f[spell] = 1
		e.ai[FREE] = f


## Whether the cast now is free to `e` (and the free one is used up).
static func _take_free(e, spell: String) -> bool:
	if not e.ai.has(FREE) or not e.ai[FREE].has(spell):
		return false
	e.ai[FREE].erase(spell)
	if e.ai[FREE].is_empty():
		e.ai.erase(FREE)
	return true


## A stun of `rounds` combat rounds on someone in a fight (a modifier's: Stone fist, Thunderbolt, an
## unweaving's backlash): their next round and blow put off, as a club's daze; not twice running.
static func stun(world, defs, t, rounds: int, by, spell: String) -> bool:
	if t == null or not t.alive or not (t.combat is Dictionary) or t.combat.is_empty():
		return false
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	if world.time - int(t.combat.get("dazed_at", -(1 << 30))) <= Combat.strike_seconds(defs, world):
		return false
	var rs := rounds * int(defs.config.combat.round_seconds)
	t.combat["next"] = maxi(int(t.combat.get("next", world.time)), world.time) + rs
	t.combat["strike_at"] = maxi(int(t.combat.get("strike_at", world.time)), world.time) + rs
	t.combat["dazed_at"] = world.time
	world.record("spell_stun", [by.id, t.id], {"spell": spell, "rounds": rounds}, false)
	return true


## A burn's round (Combat.tick, at the burning one's round): a spell's blow of its damage, through
## armour (a ward turns it), from whoever set it while they are still in the fight; then one fewer.
static func burn_round(world, defs, e) -> void:
	var b: Dictionary = e.combat.get("burn", NONE)
	var by = world.entities.get(int(b.get("by", -1)))
	if b.is_empty() or by == null or not by.alive or not (by.combat is Dictionary) or by.combat.is_empty():
		e.combat.erase("burn")
		return
	var left := int(b.get("n", 0)) - 1
	if left <= 0:
		e.combat.erase("burn")
	else:
		b["n"] = left
	Lazy.l("res://sim/systems/combat.gd")._strike(world, defs, by, e, 0, "magic",
			{"kind": "magic", "damage": "0", "spell": String(b.get("s", "")), "burn": true}, false, int(b.get("d", 1)))


## What the modifiers had in a spell say, for its row: "Smoulder, Kindling" ("" none).
static func mod_labels(defs, e, spell: String) -> String:
	return ", ".join(PackedStringArray(mods_of(defs, e, spell).map(func(m): return String(m.label))))


## The modifiers had, each with what it does: "Smoulder: what it strikes burns ...; Kindling: ..." ("" none).
static func mod_words(defs, e, spell: String) -> String:
	var bits := PackedStringArray()
	for m in mods_of(defs, e, spell):
		bits.append("%s: %s" % [String(m.label), String(m.words)])
	return "; ".join(bits)


## One modifier of a spell, as said: "smoulder: what it strikes burns two rounds more..." ("" unknown).
static func mod_text(defs, spell: String, mod: String) -> String:
	for m in defs.get_def("spells", spell).get("modifiers", NO_LIST):
		if String(m.id) == mod:
			return "%s (%s)" % [String(m.label).to_lower(), String(m.words)]
	return mod


# --- bolts (combat.gd asks; it never calls back into a fight from here) ------------------

## The best bolt spell known: the highest average damage, ties by id. {} if none.
static func best_bolt(defs, e) -> Dictionary:
	var all := bolts(defs, e)
	return all[0] if not all.is_empty() else NONE


## 0.42: every bolt known, hardest-hitting first (ties by id). Each is paid in its own needs,
## so a mage who knows several fights on while one need holds out and another runs low.
static func bolts(defs, e) -> Array:
	# 0.49 (speed: every minute for every caster, through Stances): what it reads is the spells
	# known, so the last answer is kept per person with a copy of them; a copy handed out.
	var key: int = e.get_instance_id()
	var memo = _bolts_memo.get(key)
	if memo != null and is_same(memo[0], defs) and memo[1] == e.spells:
		return memo[2].duplicate()
	var got := _bolts(defs, e)
	_bolts_memo[key] = [defs, e.spells.duplicate(), got]
	return got.duplicate()

static var _bolts_memo := {}


static func _bolts(defs, e) -> Array:
	var out := []
	for id in known(e):
		var d: Dictionary = defs.get_def("spells", id)
		if d.get("kind", "") == "combat" and d.get("effect", NONE).get("type", "") == "bolt":
			out.append(d)
	out.sort_custom(func(a, b): return _avg(String(a.effect.damage)) > _avg(String(b.effect.damage)) or (_avg(String(a.effect.damage)) == _avg(String(b.effect.damage)) and String(a.id) < String(b.id)))
	return out


## 0.42: the bolt they would throw now, or {}: the one chosen by name (`ai.bolt`, the
## player's Magic tab or a cast at a target) while it can be paid short of the deadly stage;
## else the hardest that leaves every need it costs above the weak stage (what a neighbour
## pays); else, without `floor`, the hardest that stops short of the deadly stage (0.40: the
## player's stance).
static func ready_bolt(defs, e, floor: bool) -> Dictionary:
	var all := bolts(defs, e)
	var chosen := String(e.ai.get("bolt", ""))
	if not floor and e.combat is Dictionary and e.combat.has("bolt"):
		chosen = String(e.combat.bolt)   # 0.75: the bolt a stance card's distance slot throws this round (Cards._slot)
	# 0.80: a card's distance slot has weighed its own rest guard (Cards._slot): only the deadly
	# line here. Anything else the player's stance throws is the default's to weigh (`spared`).
	# 0.82: a bolt still cooling gives way to the next that isn't; only when every bolt that can be paid
	# for is cooling is one of them the answer (so they are still armed: Combat._gives_way says "cooling")
	var slot: bool = not floor and e.combat is Dictionary and e.combat.has("bolt")
	var cooled = null
	if chosen != "" and not floor:
		for b in all:
			if String(b.id) == chosen and (survivable(defs, e, chosen) if slot else spared(defs, e, chosen)):
				if cooling(e, chosen) <= 0:
					return b
				cooled = b
	for b in all:
		if affordable(defs, e, String(b.id)):
			if cooling(e, String(b.id)) <= 0:
				return b
			if cooled == null:
				cooled = b
	if not floor:
		for b in all:
			if survivable(defs, e, String(b.id)) if slot else spared(defs, e, String(b.id)):
				if cooling(e, String(b.id)) <= 0:
					return b
				if cooled == null:
					cooled = b
	return cooled if cooled != null else NONE


## 0.82: the bolt they'd throw now is cooling (every one they could pay for is): the method gives way.
static func bolts_cooling(defs, e, floor: bool) -> bool:
	if not e.ai.has(COOL):
		return false
	var b := ready_bolt(defs, e, floor)
	return not b.is_empty() and cooling(e, String(b.id)) > 0


## The bolt as a weapon, in the shape Combat.weapon_of returns: {kind, damage, range, spell}:
## the one they'd throw now (0.42), else the hardest known (for the words when none can be paid).
static func bolt_weapon(defs, e) -> Dictionary:
	var b := ready_bolt(defs, e, false)
	if b.is_empty():
		b = best_bolt(defs, e)
	if b.is_empty():
		return NONE
	var w := {"kind": "magic", "damage": String(b.effect.damage), "range": range_of(defs, e, String(b.id)), "spell": String(b.id)}
	var bonus := int(effect_of(defs, e, String(b.id)).get("bonus", 0))   # 0.82: a modifier's harder blow
	if bonus != 0:
		w["bonus"] = bonus
	return w


## Whether they can throw a bolt now: one is known and, with `floor`, its cost can be paid
## without falling below the weak stage (what a neighbour stops at; the player's call is
## their own). 0.42: any bolt they know, each by its own price.
static func bolt_ready(defs, e, floor: bool) -> bool:
	return not ready_bolt(defs, e, floor).is_empty()   # 0.40: the player's stance stops short of the deadly stage


## 0.42: the player names the bolt their stance throws (command `choose_bolt`); "" or why not.
static func choose_bolt(defs, e, spell: String) -> String:
	if not defs.has("spells", spell) or String(defs.get_def("spells", spell).get("kind", "")) != "combat":
		return "That isn't a bolt."
	if not knows(e, spell):
		return "%s doesn't know %s." % [e.name, String(defs.get_def("spells", spell).label).to_lower()]
	e.ai["bolt"] = spell
	return ""


## 0.42: what a bolt does beyond its damage, once it has struck (Combat.attack): a chill
## (`chill_rounds`) costs the struck that many rounds' closing, once a fight (a second shard
## doesn't freeze it in place: a hunter hit every round would never close at all).
## 0.82: a bolt that struck is a cast that took: its modifiers' after-effects (a burn, the next one free,
## a quickened step, a stun).
static func struck(world, defs, attacker, target, spell: String) -> void:
	var eff: Dictionary = effect_of(defs, attacker, spell)
	var rounds := int(eff.get("chill_rounds", 0))
	if rounds > 0 and target.alive and target.combat is Dictionary and not target.combat.is_empty() and not target.combat.get("chilled", false):
		target.combat["chilled"] = true
		target.combat["move"] = mini(int(target.combat.get("move", 0)), 0) - rounds * int(defs.config.combat.round_seconds)
	if mask_of(attacker, spell) == 0:
		return
	if attacker.combat is Dictionary and attacker.combat.get("freed", false):
		attacker.combat.erase("freed")   # a free bolt: the one after is paid again
	else:
		_free_after(defs, attacker, spell)
	for m in mods_of(defs, attacker, spell):
		if m.has("burn") and target.alive and target.combat is Dictionary and not target.combat.is_empty():
			# `t`: set now, it burns from the struck one's next round (Combat.tick), never in the bolt's own instant
			target.combat["burn"] = {"n": int(m.burn.rounds), "d": int(m.burn.damage), "by": attacker.id, "s": spell, "t": int(world.time)}
		if m.has("haste") and attacker.combat is Dictionary and not attacker.combat.is_empty():
			attacker.combat["move"] = int(attacker.combat.get("move", 0)) + int(m.haste) * int(defs.config.combat.round_seconds)
			world.record("spell_haste", [attacker.id], {"spell": spell}, false)
		if m.has("stun"):
			stun(world, defs, target, int(m.stun), attacker, spell)


## 0.40 (playtest: "I just INCINERATED a wolf with firebolt and instantly made myself
## hypothermic"; the stance cast four bolts in four rounds in the snow, the third into
## Freezing): the stance throws a bolt only while paying for it leaves every need it costs
## above its deadliest stage (one that kills). The player can still cast by hand.
static func survivable(defs, e, spell: String) -> bool:
	for part in costs(defs, spell, e):   # 0.58: a staff or idol held for it costs less
		var nd: Dictionary = defs.get_def("needs", part.need)
		var floor := deadly_floor(nd)
		# 0.42.1 (playtest: "incinerated a bandit with firebolt, all the way down to 0 warmth, and
		# kept casting"): freezing begins only AT 0, so a cast leaving 3 counted as safe, and
		# the winter took the rest. A cast must leave a further cast's cost above the deadly
		# stage: room for the cold, the walk home, a second wind.
		if floor >= 0.0 and float(e.needs.get(part.need, 100.0)) - 2.0 * float(part.drain) <= floor:
			return false
	var hc := hp_cost(defs, spell)
	return hc <= 0 or int(e.hp) - 2 * hc >= 1


## 0.80 (the designer's day-409 fight, Protect · Magic: wards and unweaves at 15 rest each took rest
## through exhausted to a collapse, and firebolts warmth to hypothermic; "we have the ability to
## configure cards to stop casting before you hit the rest limit. Just make sure the default cards
## work that way too"): what the player's stance pays when nothing of theirs says otherwise (the
## presets, and every reflex outside a card's own slots: the Protect ward, Unweave, Calm, a bolt): as
## if every spell had a card's rest guard of DEFAULT_GUARD, above the need's dangerous line (the stage
## that forces sleep or kills, Magic.deadly_floor), and never past `survivable`. A neighbour already
## stops higher (`affordable`: above the weak stage). Their own cards keep their own guards.
const DEFAULT_GUARD := 25.0

static func spared(defs, e, spell: String) -> bool:
	if not survivable(defs, e, spell):
		return false
	for part in costs(defs, spell, e):
		var fl := deadly_floor(defs.get_def("needs", part.need))
		if fl >= 0.0 and float(e.needs.get(part.need, 100.0)) - float(part.drain) < fl + DEFAULT_GUARD:
			return false
	return true


## The level at or below which a need's stage can kill (-1 if none does). 0.42: a collapse
## (forced sleep) counts: dropping where you stand mid-fight is death by other means, and rest
## is what frost shard and thunderbolt are paid in.
static func deadly_floor(nd: Dictionary) -> float:
	for s in nd.get("stages", []):
		var fx: Dictionary = s.get("effects", NONE)
		if fx.has("kills_after_hours") or fx.has("kills_after_days") or fx.get("forced_sleep", false):
			return float(s.at_or_below)
	return -1.0


## The method a neighbour who knows a bolt should fight with: magic when the bolt is at
## least as hard-hitting as what they carry, else melee. "" when there's nothing to change.
static func preferred_method(defs, e) -> String:
	var b := best_bolt(defs, e)
	var current: String = e.stance.get("method", "melee")
	if b.is_empty():
		return "melee" if current == "magic" else ""
	var carried := Needs.carried_weapon(defs, e, "melee")
	var melee_avg := _avg(String(carried.weapon.damage)) + Needs.GRADE_DAMAGE * Needs.weapon_grade(defs, e, "melee") if not carried.is_empty() else 2.5
	var want := "magic" if _avg(String(b.effect.damage)) >= melee_avg else "melee"
	return want if want != current and defs.has("methods", want) else ""


# --- the price -----------------------------------------------------------------------------

## The cast's cost leaves the need above its weak stage (the mildest stage that cuts
## capacity; the second stage if none does). What a neighbour will still pay.
static func affordable(defs, e, spell: String) -> bool:
	for part in costs(defs, spell, e):   # 0.58: a staff or idol held for it costs less
		var nd: Dictionary = defs.get_def("needs", part.need)
		if float(e.needs.get(part.need, 100.0)) - float(part.drain) <= weak_floor(nd):
			return false
	var hc := hp_cost(defs, spell)
	return hc <= 0 or int(e.hp) > hc + 1


## Every need a cast drains: the cost's own, then its `also` (0.40: Keep costs food too).
## 0.58: with a caster `e`, as they'd pay it now: x the staff or idol they hold for it
## (systems/casting.gd); without, the spell's own price.
static func costs(defs, spell: String, e = null) -> Array:
	var cc: Dictionary = defs.get_def("spells", spell).get("cast_cost", NONE)
	if cc.is_empty():
		return []
	var m: float = Lazy.l("res://sim/systems/casting.gd").mult(defs, e, spell) * mod_mult(defs, e, spell) if e != null else 1.0   # 0.82: the modifiers grown in it
	var own: Array = [{"need": String(cc.need), "drain": float(cc.drain) * m}] if cc.has("need") else []
	return own + cc.get("also", []).map(func(a): return {"need": String(a.need), "drain": float(a.drain) * m})


## 0.57: the HP a cast costs (Knit), 0 for none.
static func hp_cost(defs, spell: String) -> int:
	return int(defs.get_def("spells", spell).get("cast_cost", NONE).get("hp", 0))


static func weak_floor(nd: Dictionary) -> float:
	var stages: Array = nd.stages
	for s in stages:  # mild to severe
		if s.get("effects", NONE).has("capacity"):
			return float(s.at_or_below)
	return float(stages[1].at_or_below) if stages.size() > 1 else 0.0


## Pays a spell's cost: the need is drained at once (a stage crossed is recorded as Needs
## would), the cast counts as practice, and a `cast` event is written. With a `payer` (dark
## magic: the caster knows the art, Dark.can_draw said yes) the drain comes off the payer's
## need instead, the event carries `from`, and Dark.drained records the symptom and the
## witnesses. The payer is never named in `who`: the cast is the caster's deed.
## 0.50 (systems/strain.gd): the land the cast is made in takes its share (Strain.on_cast);
## where it is strained the price is dearer (x Strain's mult), the cast may go awry (paid,
## nothing done: returns false), and the land may draw on someone near. True if it took.
static func pay(world, defs, e, spell: String, target_id: int, payer = null) -> bool:
	var d: Dictionary = defs.get_def("spells", spell)
	var cc: Dictionary = d.cast_cost
	var need: String = String(cc.get("need", ""))   # 0.57: a cast may cost only HP (Knit)
	var who_pays = payer if payer != null else e
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	var land: Dictionary = Strain.on_cast(world, defs, e, spell)
	# 0.54 (systems/bent.gd): a spell at one of a village against magic (a curse drawn from them,
	# or cast at them) goes awry Bent.ward of the time; a curse that doesn't take falls on its caster
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var at_them = payer if payer != null else (world.entities.get(target_id) if target_id >= 0 and target_id != e.id else null)
	var wv: float = Bent.ward(world, defs, at_them) if at_them != null else 0.0
	var warded: bool = wv > 0.0 and world.rng.randf() < wv
	if warded:
		land["awry"] = true
		if payer != null:
			who_pays = e
			payer = null
	if not bool(land.awry):
		# 0.64: someone against the caster near, who knows Unweave, may pull it apart as it forms:
		# paid in full, nothing comes of it (as awry). Never an unweaving itself (no cascade).
		var by = unweave_for(world, defs, e, spell)
		if by != null:
			land["awry"] = true
			land["unwoven"] = by.id
	var mult: float = float(land.mult)
	var Casting = Lazy.l("res://sim/systems/casting.gd")
	var held: float = Casting.mult(defs, e, spell)   # 0.58: a staff or idol held for it: the caster's, whoever pays
	mult *= held
	mult *= mod_mult(defs, e, spell)   # 0.82: the modifiers grown in it make it a little dearer
	var art := Dark.art_of(defs, e) if payer != null else ""
	if art != "":
		mult *= mod_mult(defs, e, art)   # (and the art's own, on what is drawn)
	var free := _take_free(e, spell)   # 0.82: a modifier's "the next one free": nothing off the caster (the land still pays)
	if free:
		mult = 0.0
	if String(d.kind) == "combat" and e.combat is Dictionary and not e.combat.is_empty():
		# (a free bolt that strikes doesn't free the next: `struck` reads it; else every hit would be free)
		if free:
			e.combat["freed"] = true
		else:
			e.combat.erase("freed")
	# 0.86 (systems/hollow.gd): the tithe. Drawn from one who has come round to the hollow art and
	# lives with others who have, the price is spread over them as a little rest each, no crime there
	var tithe: Array = Lazy.l("res://sim/systems/hollow.gd").tithe_of(world, defs, e, payer) if payer != null and not free and not cc.has("hp") else []
	var tithe_ids := []
	if not tithe.is_empty():
		var whole := float(cc.get("drain", 0.0))
		for extra in cc.get("also", []):
			whole += float(extra.drain)
		tithe_ids = Lazy.l("res://sim/systems/hollow.gd").pay_tithe(world, defs, tithe, whole * mult)
	var tithed := not tithe_ids.is_empty()   # (nothing more off anyone: the willing have paid it between them)
	if payer != null and payer.kind == "animal" and not free:
		# 0.99 (stance_hollow_cast): a beast drawn on pays in its own strength, every need's price as HP
		var whole_b := float(cc.get("drain", 0.0)) + float(cc.get("hp", 0.0)) * Dark.BEAST_HP_PER
		for extra in cc.get("also", []):
			whole_b += float(extra.drain)
		payer.hp = maxi(1, int(payer.hp) - maxi(1, roundi(whole_b * mult / Dark.BEAST_HP_PER)))
	var beast: bool = payer != null and payer.kind == "animal"
	if need != "" and not free and not tithed and not beast:
		var nd: Dictionary = defs.get_def("needs", need)
		var before: float = who_pays.needs.get(need, 100.0)
		var level := clampf(before - float(cc.drain) * mult, 0.0, 100.0)
		who_pays.needs[need] = level
		var was := Needs.stage(nd, before)
		var now := Needs.stage(nd, level)
		if now.get("id", "") != was.get("id", ""):
			Needs._record_stage(world, who_pays, need, was, now, nd)
	if cc.has("hp") and not free and not beast:   # 0.57 (playtest: "knit should cost strength - like a loss of HP"): the body pays, never below 1
		who_pays.hp = maxi(1, int(who_pays.hp) - maxi(1, roundi(float(cc.hp) * mult)))
	for extra in (cc.get("also", []) if not free and not tithed and not beast else []):   # 0.40: further needs the cast drains (Keep: food as well as water)
		var xn: String = String(extra.need)
		var xd: Dictionary = defs.get_def("needs", xn)
		var xb: float = who_pays.needs.get(xn, 100.0)
		var xl := clampf(xb - float(extra.drain) * mult, 0.0, 100.0)
		who_pays.needs[xn] = xl
		var xw := Needs.stage(xd, xb)
		var xnow := Needs.stage(xd, xl)
		if xnow.get("id", "") != xw.get("id", ""):
			Needs._record_stage(world, who_pays, xn, xw, xnow, xd)
	Work.grow_skill(defs, e, SKILL, PRACTICE_HOURS)
	gain(world, defs, e, spell)   # 0.82: the spell's XP, and maybe a modifier
	if art != "":
		gain(world, defs, e, art)
	if e.tier == 1 and not e.combat.is_empty():   # (a cooldown is a fight's: out of one, casting is paced by its price)
		set_cool(e, spell, cooldown(defs, spell))
	if not free and not bool(land.awry) and String(d.kind) != "combat" and String(d.get("effect", NONE).get("type", "")) != "unweave":
		_free_after(defs, e, spell)   # (a bolt's when it strikes: struck; a free one doesn't free the next, or a rite that never goes awry is free for good)
	var who := [e.id] if target_id == e.id or target_id < 0 else [e.id, target_id]
	var data := {"spell": spell, "kind": d.kind, "target": target_id, "need": need, "drain": float(cc.get("drain", 0.0)) * mult}
	if cc.has("hp") and not free:
		data["hp"] = maxi(1, roundi(float(cc.hp) * mult))
	if free:
		data["free"] = 1   # 0.82
	if payer != null:
		data["from"] = payer.id
	if not tithe_ids.is_empty():
		data["tithe"] = tithe_ids.size()   # 0.86: spread over the willing
	if land.has("unwoven"):
		data["unwoven"] = int(land.unwoven)   # 0.64: turned by an unweaving (not the land)
	elif bool(land.awry):
		data["awry"] = true
	if held < 1.0:
		data["focus"] = roundi(held * 100.0)   # 0.58: paid through a staff or idol (the share of the price, in percent)
	world.record("cast", who, data, false)
	if held < 1.0:
		Casting.used(world, defs, e, spell)   # 0.58: it may crack
	if payer != null and not free and not tithed:
		Dark.drained(world, defs, e, payer, spell, need, float(cc.get("drain", 0.0)) * mult)
	if not tithe_ids.is_empty():
		world.record("tithed", [e.id] + tithe_ids, {"spell": spell, "n": tithe_ids.size()}, false)
	if payer != null or bool(d.get("requires_art", false)):   # 0.86: hollow magic leaves its taint, and its mark
		Lazy.l("res://sim/systems/hollow.gd").on_cast(world, defs, e, spell, float(cc.get("drain", 0.0)) * (mult if mult > 0.0 else 1.0),
				payer, world.entities.get(target_id) if target_id >= 0 else null, tithe)
	Strain.after_cast(world, defs, e, spell, need, float(cc.get("drain", 0.0)), land)
	Bent.on_cast(world, defs, e, spell, String(land.get("place", "")))   # 0.54: seen casting in a village against magic
	Lazy.l("res://sim/systems/unease.gd").cast(world, defs, e)   # 1.6: and a stranger seen casting in any
	Lazy.l("res://sim/systems/covenant.gd").on_cast(world, defs, e, payer != null or bool(d.get("requires_art", false)))   # 0.84: a village's covenant against casting, or the dark art
	return not bool(land.awry)


# --- casting (utility spells; bolts go through Combat) --------------------------------------

## "" if `e` could cast the spell on `target` (themselves, or someone within its range) now,
## else why not. A combat spell is refused here: it is thrown in a fight. An art is never
## cast. With a `payer` (dark magic), they must be someone the caster can draw on (Dark).
## `beside` (1.7, healers_go_to): the two are known to be together, out of sight or with a wall between: how far and in which tier isn't asked.
static func can_cast(world, defs, e, spell: String, target, payer = null, beside := false) -> String:
	if not defs.has("spells", spell):
		return "unknown spell \"%s\"" % spell
	var d: Dictionary = defs.get_def("spells", spell)
	var label: String = d.label
	if not e.alive:
		return "%s is dead." % e.name
	if not knows_spell(defs, e, spell):   # (0.58: an innate spell is known with the magic skill)
		if is_innate(defs, spell):
			return "Only someone who knows magic can %s." % label.to_lower()
		return "%s doesn't know %s." % [e.name, label.to_lower()]
	if d.kind == "combat":
		return "%s is thrown in a fight: choose magic as the method and attack." % label
	var cd := cooling(e, spell)   # 0.82: each spell its own cooldown
	if cd > 0:
		return "%s is still gathering: %d round%s." % [label, cd, "" if cd == 1 else "s"]
	if d.kind == "art":
		return "%s is not cast: knowing it, a spell's price can be paid by someone near you." % label
	if d.kind == "enchant":   # 0.64: laid on a thing (systems/enchant.gd: Enchant.begin)
		return "%s is laid on something carried: Do → Cast, Enchant." % label
	if payer != null and String(d.effect.get("type", "")) == "tend":   # 0.58: the land is tended by your own hand
		return "%s is the caster's own to pay: it can't be drawn from %s." % [label, payer.name]
	if payer != null:
		var cannot := Dark.can_draw(world, defs, e, payer, String(d.cast_cost.need))
		if cannot != "":
			return cannot
	var etype := String(d.effect.get("type", ""))
	if etype == "unweave":   # 0.64: a reaction, never cast at will
		return "%s isn't cast at will: in a fight it pulls apart a spell cast against you or yours within %d tiles, as it forms." % [label, int(d.effect.radius)]
	if target == null or not (target.kind == "person" or (etype == "dispel" and target.kind == "animal")):
		return "Cast %s on whom?" % label.to_lower()
	if String(d.effect.get("type", "")) == "raise":   # 0.31+ (systems/undead.gd): cast on the dead
		return Lazy.l("res://sim/systems/undead.gd").cannot_raise(world, defs, e, target, spell)
	if target != e:
		if range_of(defs, e, spell) <= 0:
			return "%s works only on the caster." % label
		if not beside and (e.pos == null or target.pos == null or _dist(e.pos, target.pos) > range_of(defs, e, spell) or target.tier != 1):
			return "Go up to %s first." % target.name
		if not target.alive:
			return "%s is dead." % target.name
	var eff: Dictionary = effect_of(defs, e, spell)   # 0.82: as this caster casts it
	match eff.type:
		"warmth":
			if glowing(world, target):
				return "%s is still warm from the last casting." % target.name
		"fyre":  # 0.90
			if burning(world, target):
				return "%s's %s is still burning." % [target.name, label.to_lower()]
		"mend":
			if int(target.hp) >= int(target.hp_max) and Injuries.treatable(world, defs, target).is_empty():
				return "%s has nothing to mend." % target.name
		"keep":
			if keeping(world, target):
				return "%s's pack is already kept." % target.name
			if target.inventory.is_empty():
				return "%s is carrying nothing to keep." % target.name
		"knit":  # magic2
			if target == e:
				return "%s works on someone else: the healer takes the hurt on for a while." % label
			if Injuries.set_in(world, defs, target).is_empty():
				if not Injuries.treatable(world, defs, target).is_empty():
					return "%s's hurt is still fresh: mend or medicine will see to it." % target.name
				return "%s has nothing that has set." % target.name
			var sym := Injuries.sympathy(e)
			if not sym.is_empty():
				return "%s is still bearing %s for someone else." % [e.name, _an(_injury_label(defs, String(sym.injury)))]
		"ward":  # magic2
			if warded(world, target):
				return "%s is already warded." % target.name
		"quicken":  # 0.42
			return quicken_refusal(world, defs, e)
		"calm":  # 0.42
			if calm_targets(world, defs, e, int(eff.radius)).is_empty():
				return "Nothing within %d tiles to calm." % int(eff.radius)
		"tend":  # 0.58: where the land bears strain, once a day a place (systems/strain.gd)
			if channeling(e, spell):
				return "%s is tending the land already." % e.name
			var tw: String = Lazy.l("res://sim/systems/strain.gd").rite_refusal(world, defs, e)
			if tw != "":
				return tw
		"dispel":  # 0.64: something standing on them to end
			if dispel_on(world, defs, e, target, false).is_empty():
				return "Nothing is laid on %s to dispel." % ("you" if target == e else target.name)
		"lay_to_rest":  # 0.64
			if rest_targets(world, e, int(eff.radius)).is_empty():
				return "No undead within %d tiles to lay to rest." % int(eff.radius)
		"aura":  # 0.64: held about the caster
			if aura_of(e) == spell:
				return "%s is holding %s already." % [e.name, label.to_lower()]
		"sight":  # 0.42
			if not sees_for_home(world, e):
				return "Far sight shows the land to the household it's cast for: %s has no one to tell." % e.name
			if sight_gain(world, defs, e, int(eff.radius)) <= 0:
				return "Everything within %d tiles is known already." % int(eff.radius)
	var hc := hp_cost(defs, spell)   # 0.57: a cast that costs HP (Knit) after what the target needs is said
	if hc > 0 and int((payer if payer != null else e).hp) <= hc:
		return "%s is too hurt for it: %s takes %d HP." % [e.name, label, hc]
	return ""


## 0.50: whether the last `cast` went awry (paid for, nothing done), for whoever words it.
static var went_awry := false

## The `cast` command for utility spells: pays (the payer, if dark), then does the effect.
## "" or why not.
static func cast(world, defs, e, spell: String, target, payer = null, beside := false) -> String:
	var why := can_cast(world, defs, e, spell, target, payer, beside)
	if why != "":
		return why
	var d: Dictionary = defs.get_def("spells", spell)
	if channel_seconds(defs, spell, e) > 0:   # 0.58: a spell worked standing still for a while (Tend the land): the price at its end
		went_awry = false
		begin_channel(world, defs, e, spell)
		return ""
	went_awry = not pay(world, defs, e, spell, target.id, payer)
	if went_awry:
		return ""   # 0.50: the land is strained and the spell went awry: paid for, nothing done (Strain)
	_effect(world, defs, e, spell, target)
	return ""


## What a spell does once paid for (`cast`, and a channel's end).
static func _effect(world, defs, e, spell: String, target) -> void:
	var eff: Dictionary = effect_of(defs, e, spell)   # 0.82: the caster's modifiers in it
	match eff.type:
		"warmth":
			var g := {"spell": spell, "until": world.time + int(float(eff.hours) * Clock.HOUR)}
			if mask_of(e, spell) != 0:
				g["c"] = float(eff.c)   # 0.82: a deeper glow (Needs reads it)
			target.glow = g
		"mend":
			var was := int(target.hp)
			target.hp = mini(int(target.hp_max), int(target.hp) + int(eff.hp))
			if not world.arena.is_empty():
				world.record("mended", [e.id, target.id], {"spell": spell, "hp": int(target.hp) - was}, false)   # 0.67.1: the Arena's card counts healing
			var fresh := Injuries.treatable(world, defs, target)
			if not fresh.is_empty():
				var inj: Dictionary = fresh[0]
				target.injuries.erase(inj)
				world.record("treated", [target.id, e.id], {"injury": inj.id, "by": e.id, "spell": spell}, target.id == world.pc)
		"keep":
			target.keep_until = world.time + int(float(eff.hours) * Clock.HOUR)
			# 0.31+ (playtest: "keep should also work for the hut's store if I'm standing on the
			# hut"): a store under or beside the caster is held as well.
			var store = Lazy.l("res://sim/core/commands.gd").store_near(world, defs, e.pos)
			if store != null and store.has("storage"):
				store["keep_until"] = target.keep_until
		"light":  # 0.12: a light about them (systems/light.gd keeps it in ai.light)
			Light.shine(world, target, spell, int(eff.radius), float(eff.hours))
		"fyre":  # 0.90: a fire in the caster's own body (whole numbers on `ai.fyre`; Light.lit reads its light)
			target.ai[FYRE] = {"s": spell, "until": world.time + int(float(eff.hours) * Clock.HOUR), "r": int(eff.radius), "b": int(eff.burn), "k": int(eff.cook)}
		"knit":  # magic2: the first injury that has set is gone from them, and borne by the healer
			var inj: Dictionary = Injuries.set_in(world, defs, target)[0]
			target.injuries.erase(inj)
			var until: int = world.time + int(float(eff.days) * Clock.DAY)
			Injuries.bear(world, e, String(inj.id), target.id, until)
			Social.shift(world, target.id, e.id, KNIT_THANKS)
			world.record("knitted", [target.id, e.id], {"injury": String(inj.id), "by": e.id, "spell": spell, "until": until},
					target.id == world.pc or e.id == world.pc)
		"ward":  # magic2: blows turned for a few rounds (Combat.attack reads ward_armour)
			target.ai["ward"] = {"spell": spell, "until": world.time + int(eff.rounds) * int(defs.config.combat.round_seconds), "by": e.id}
			if mask_of(e, spell) != 0:
				target.ai.ward["a"] = int(eff.armour)   # 0.82: a thicker ward
		"raise":  # 0.31+: the dead rise as the caster's thrall
			Lazy.l("res://sim/systems/undead.gd").raise(world, defs, e, target, spell)
		"quicken":  # 0.42: the crop grows on, once
			_quicken(world, defs, e, quicken_field(world, defs, e), spell)
		"calm":  # 0.42: beasts that mean harm hold their nerve or go; kept and straying ones soothed
			_calm(world, defs, e, spell)
		"sight":  # 0.42: the household's map fills in
			var cells: int = Lazy.l("res://sim/systems/explore.gd").reveal(world, defs, e.pos, int(eff.radius))
			world.record("far_sight", [e.id], {"spell": spell, "cells": cells, "x": e.pos.x, "y": e.pos.y}, e.id == world.pc)
		"tend":  # 0.58: the land's strain eased where it was cast (systems/strain.gd)
			Lazy.l("res://sim/systems/strain.gd").rite(world, defs, e)
		"dispel":  # 0.64: what stands on them ends
			var ended := dispel_on(world, defs, e, target, true)
			world.record("dispelled", [e.id, target.id] if target != e else [e.id], {"spell": spell, "target": target.id, "ended": Array(ended)},
					e.id == world.pc or target.id == world.pc)
		"lay_to_rest":  # 0.64: the undead about them go back to the ground
			_lay_to_rest(world, defs, e, spell)
		"aura":  # 0.64: held until dropped, slept, dispelled or spent
			raise_aura(world, defs, e, spell)


# --- a spell worked standing still (0.58: Tend the land) -----------------------------------

## How long a spell is worked before it takes (game seconds; 0 for one cast at once).
static func channel_seconds(defs, spell: String, e = null) -> int:
	var eff: Dictionary = effect_of(defs, e, spell) if e != null else defs.get_def("spells", spell).get("effect", NONE)   # 0.82: quicker hands
	return int(eff.get("minutes", 0)) * 60 if String(eff.get("type", "")) in ["tend", "enchant"] else 0   # 0.64: an enchantment's hour


## Whether `e` is working `spell` now ("" any).
static func channeling(e, spell := "") -> bool:
	return e.action != null and String(e.action.type) == "channel" and (spell == "" or String(e.action.get("spell", "")) == spell)


## The channel begins: an action that runs while time runs (Sim calls channel_tick) and ends on a
## whole game minute (so a step that skips the idle ticks before a minute ends it on the same
## step as one that doesn't). Walking away, sleeping or a fight before the end loses it; nothing
## is paid until it ends.
static func begin_channel(world, defs, e, spell: String) -> void:
	var until: int = world.time + channel_seconds(defs, spell, e)
	until += (Clock.MINUTE - until % Clock.MINUTE) % Clock.MINUTE
	e.action = {"type": "channel", "spell": spell, "since": world.time, "until": until}


## Each step of a channel: at its end, asked again (the land may have been tended meanwhile), the
## price paid (Magic.pay: the `cast` event, the burst on the screen) and the spell takes.
static func channel_tick(world, defs, e) -> void:
	var spell := String(e.action.get("spell", ""))
	if not e.combat.is_empty() or not defs.has("spells", spell):
		e.action = null
		return
	if world.time < int(e.action.until):
		return
	var a: Dictionary = e.action
	e.action = null
	if a.has("item"):   # 0.64: an enchantment's working ends (systems/enchant.gd)
		Lazy.l("res://sim/systems/enchant.gd").finish(world, defs, e, a)
		return
	var why := can_cast(world, defs, e, spell, e)
	if why != "":
		world.record("cast_stopped", [e.id], {"spell": spell, "why": why}, e.id == world.pc)
		return
	if pay(world, defs, e, spell, e.id):
		_effect(world, defs, e, spell, e)


## How far a channel has come, 0..1, or -1 when none is under way.
static func channel_progress(world, e) -> float:
	if not channeling(e):
		return -1.0
	var since := int(e.action.get("since", world.time))
	return clampf(float(world.time - since) / maxf(1.0, float(int(e.action.until) - since)), 0.0, 1.0)


# --- quicken, calm, far sight (0.42) -------------------------------------------------------

## The field beside `e` whose crop a quickening would hurry: growing (not ripe, not failed)
## and not quickened yet; the least grown first, then by id. null if none.
static func quicken_field(world, defs, e):
	if e.pos == null:
		return null
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var best = null
	for f in Farming.fields_near(world, defs, e.pos):
		var crop: Dictionary = Farming.crop_of(f)
		if crop.is_empty() or String(crop.get("failed", "")) != "" or Farming.is_ripe(defs, crop) or int(crop.get("quickened", 0)) > 0:
			continue
		if best == null or float(crop.progress) < float(Farming.crop_of(best).progress) or (float(crop.progress) == float(Farming.crop_of(best).progress) and int(f.id) < int(best.id)):
			best = f
	return best


## "" if `e` could quicken a field beside them, else why not.
static func quicken_refusal(world, defs, e) -> String:
	if quicken_field(world, defs, e) != null:
		return ""
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var fields: Array = Farming.fields_near(world, defs, e.pos) if e.pos != null else []
	if fields.is_empty():
		return "Stand beside a field with something growing in it."
	for f in fields:
		if int(Farming.crop_of(f).get("quickened", 0)) > 0:
			return "This crop has been quickened once already: it can't be hurried twice."
	for f in fields:
		var crop: Dictionary = Farming.crop_of(f)
		if not crop.is_empty() and String(crop.get("failed", "")) == "" and Farming.is_ripe(defs, crop):
			return "The crop is ripe already: bring it in."
	return "Nothing is growing here to hurry."


static func _quicken(world, defs, e, f, spell: String) -> void:
	if f == null:
		return
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var crop: Dictionary = Farming.crop_of(f)
	var cd: Dictionary = defs.get_def("crops", String(crop.id))
	var days := float(effect_of(defs, e, spell).days)
	crop["progress"] = minf(float(cd.grow_days), float(crop.progress) + days)
	crop["quickened"] = 1
	world.record("quickened", [e.id], {"spell": spell, "field": f.id, "crop": String(crop.id), "days": days},
			e.id == world.pc or Places.home_area(world, world.pc_entity()).has_point(Vector2i(f.pos[0], f.pos[1])))
	if Farming.is_ripe(defs, crop):
		world.record("crop_ripe", [f.id], {"crop": crop.id, "field": f.id})


## The animals a calming within `radius` of `e` would reach: wild ones that mean harm (hostile,
## not already leaving) and kept or straying ones that can be tamed and aren't calm already.
static func calm_targets(world, defs, e, radius: int) -> Array:
	var out := []
	if e.pos == null:
		return out
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	for a in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if not a.alive or a.pos == null or a.tier != 1 or _dist(a.pos, e.pos) > radius:
			continue
		if a.kind == "person":   # 0.80: someone at the end of their tether (calm_person)
			if a != e and a.in_break and not a.hostile:
				out.append(a)
			continue
		if a.kind != "animal":
			continue
		if a.hostile and not a.ai.has("leaving"):
			out.append(a)
		elif not a.hostile and Livestock.process_for(defs, a.animal, "tame") != "" and not calmed(world, a):
			out.append(a)
	return out


## A calming soothes a tameable animal for a while (Livestock.tame_chance reads it).
static func calmed(world, a) -> bool:
	return world.time < int(a.ai.get("calmed_until", 0))


## What a calming adds to a try at taming the animal now.
const CALM_TAME := 0.25
static func calm_tame_bonus(world, a) -> float:
	return CALM_TAME if calmed(world, a) else 0.0


## A beast holds its nerve against a calming on d20 <= its Willpower - CALM_BITE - the
## caster's effective magic / 4 (a wolf, Willpower 10, against an untrained caster: 35%).
const CALM_BITE := 3


static func _calm(world, defs, e, spell: String) -> void:
	var eff: Dictionary = effect_of(defs, e, spell)
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	var turned := []
	var held := []
	var soothed := []
	var bite := CALM_BITE + int(floor(Work.effective_level(defs, float(e.skills.get(SKILL, 0.0))) / 4.0))
	var eased := []
	for a in calm_targets(world, defs, e, int(eff.radius)):
		if a.kind == "person":
			calm_person(world, defs, a, float(eff.hours))
			eased.append(a.id)
			continue
		if not a.hostile:
			a.ai["calmed_until"] = world.time + int(float(eff.hours) * Clock.HOUR)
			soothed.append(a.id)
			continue
		var wil: int = int(defs.get_def("animals", a.animal).get("willpower", 10))
		if world.rng.randi_range(1, 20) <= wil - bite:
			held.append(a.id)
			continue
		Combat.leave_combat(world, a)
		a.ai["fled_until"] = world.time + 2 * Clock.HOUR
		Combat.driven_off(a)
		a.combat = {"next": world.time, "move": 0, "flight": true}
		turned.append(a.id)
	world.record("calmed", [e.id], {"spell": spell, "turned": turned, "held": held, "soothed": soothed, "eased": eased},
			e.id == world.pc and (not turned.is_empty() or not soothed.is_empty() or not eased.is_empty()))


## 0.80 (designer, of a friend in a break: "how to 'calm him down' which I'm told is an option but
## there's no button for it"; Sight had long said "you could calm them" and the spell knew only
## beasts): a calming laid on someone in a break lifts them CALM_PERSON_MOOD for the spell's hours,
## and the break may end at once: its least length is waived, and it ends at their next minute
## (Breaks.tick) if food, water, warmth and rest no longer sap them. Still wanting those, they go
## on seeing to them, eased. No draw: a mind that wants calming takes it.
const CALM_PERSON_MOOD := 15

static func calm_person(world, defs, a, hours: float) -> void:
	Lazy.l("res://sim/systems/social.gd").add_moodlet(world, a, CALM_PERSON_MOOD, hours, "calmed")
	if a.in_break and not a.break_state.is_empty():
		a.break_state["until"] = mini(int(a.break_state.get("until", world.time)), world.time)


## Far sight is the household's: the player and those who share their home.
static func sees_for_home(world, e) -> bool:
	if e.id == world.pc:
		return true
	var pc = world.pc_entity()
	return pc != null and Places.home_id(world, e) != "" and Places.home_id(world, e) == Places.home_id(world, pc)


## How many cells a far sight from where `e` stands would add to the household's map.
static func sight_gain(world, defs, e, radius: int) -> int:
	if e.pos == null:
		return 0
	var Explore = Lazy.l("res://sim/systems/explore.gd")
	var b: PackedByteArray = Explore.grid(world, defs).duplicate()
	return Explore._disc(b, Explore.cells_w(world.map), Explore.cells_h(world.map), e.pos, radius)


## 0.42: in a fight (Combat._person_round, before anything else they'd do), a calming of the
## beasts about them: under an intent whose cell is calm (Subdue) with the Magic method, or,
## for a villager who knows it, whenever a beast means them or theirs harm and they aren't
## going in hard. Once a fight per caster (a beast that held its nerve is fought as ever);
## a neighbour pays only above the weak stage, the player short of the deadly one. True when
## a calming was cast: that is the round.
static func fight_cast(world, defs, e, intent: Dictionary) -> bool:
	var spell := spell_with(defs, e, "calm")
	if spell == "" or not (e.combat is Dictionary) or e.combat.is_empty() or e.combat.get("panic", false) or e.combat.get("calm_cast", false):
		return false
	var cell: bool = String(e.stance.get("method", "")) == "magic" and String(intent.get("magic_casts", "")) == "calm"
	if not cell and (e.id == world.pc or String(e.stance.get("intent", "")) == "aggressive"):
		return false
	if not (affordable(defs, e, spell) if e.id != world.pc else spared(defs, e, spell)):
		return false
	var beasts: Array = calm_targets(world, defs, e, int(effect_of(defs, e, spell).radius)).filter(func(a): return a.hostile)
	if beasts.is_empty() or can_cast(world, defs, e, spell, e) != "":
		return false
	e.combat["calm_cast"] = true
	return cast(world, defs, e, spell, e) == ""


## A warmth spell is on them now.
static func glowing(world, e) -> bool:
	return not e.glow.is_empty() and world.time < int(e.glow.get("until", 0))


## The degrees a glow adds to what they feel (Needs.felt_temperature reads e.glow itself,
## to stay free of this file; the screen asks here).
static func glow_c(world, defs, e) -> float:
	if not glowing(world, e):
		return 0.0
	return float(e.glow.get("c", defs.get_def("spells", String(e.glow.get("spell", ""))).get("effect", NONE).get("c", 0.0)))   # 0.82: a deeper glow as cast


## A keep spell holds their pack now.
static func keeping(world, e) -> bool:
	return world.time < int(e.keep_until)


## A ward is on them now (magic2).
static func warded(world, e) -> bool:
	return world.time < int(e.ai.get("ward", NONE).get("until", 0))


## How much a ward on them turns from each blow now (Combat.attack adds it to armour).
static func ward_armour(world, defs, e) -> int:
	if not warded(world, e):
		return 0
	if e.ai.ward.has("a"):
		return int(e.ai.ward.a)   # 0.82: a thicker ward, as it was cast
	return int(defs.get_def("spells", String(e.ai.ward.get("spell", ""))).get("effect", NONE).get("armour", 0))


## The spell `e` knows with that effect (the first by id), or "".
static func spell_with(defs, e, effect: String) -> String:
	for id in known(e):
		if defs.get_def("spells", id).get("effect", NONE).get("type", "") == effect:
			return id
	return ""


## "" if `healer` would knit `patient` now at `regard_needed` (KNIT_ASKED when asked,
## KNIT_UNASKED of their own accord), else why not. A neighbour never pays past the weak
## stage for it; the player's character is never asked this (their call is their own).
static func knit_refusal(world, defs, healer, patient, regard_needed: float) -> String:
	var spell := spell_with(defs, healer, "knit")
	if spell == "":
		return "%s can't knit." % healer.name
	var regard := Social.opinion(world, healer.id, patient.id)
	if regard < regard_needed:
		return "%s would need to think more of you to take your hurt on (regard %d, needs %d)." % [healer.name, roundi(regard), int(regard_needed)]
	var why := can_cast(world, defs, healer, spell, patient)
	if why != "":
		return why
	if not affordable(defs, healer, spell):
		return "%s is too spent for it now." % healer.name
	return ""


## Once a minute (Sim): an expired glow or ward is forgotten, so the save doesn't carry it for
## good, and a hurt borne for someone eases at its time (magic2).
static func tick(world, defs, e) -> void:
	if not e.glow.is_empty() and world.time >= int(e.glow.get("until", 0)):
		e.glow = {}
	if e.ai.has("ward") and not warded(world, e):
		e.ai.erase("ward")
	if e.ai.has(FYRE) and not burning(world, e):
		e.ai.erase(FYRE)   # 0.90: burned out; a cooking on it under way is held, as at a fire gone out
		Work.fyre_out(world, defs, e)
	if e.ai.has("sympathy"):
		Injuries.sympathy_tick(world, e)
	if e.ai.has("experiment") and (e.action == null or e.action.type != "experiment"):
		e.ai.erase("experiment")  # walked away from it, or slept: the hours are lost, nothing paid
	if e.ai.has("aura"):
		aura_tick(world, defs, e)   # 0.64: an aura held: its price by the minute, the land's by the hour
	if e.ai.has(COOL) and (not (e.combat is Dictionary) or e.combat.is_empty()):
		cool(e, int(craft(defs).get("per_minute", 6)))   # 0.82: out of a fight, a minute's rounds off


# --- witchfyre (0.90) -------------------------------------------------------------------------
## The designer: a spell that lasts an hour; the caster glows and gives off a little light, cooks
## food from their own body with no fire (each cooking costing extra warmth beyond the cast's), and
## hostiles who strike them in hand take a little fire. Its effect (`fyre`) is laid on the caster as
## `ai.fyre` {s: the spell, until, r: light radius, b: the burn back, k: warmth a cooking}, whole
## numbers, read where the game already looks: Work's station test (a fire's cooking of food, done on
## the caster: `cooks_on_fyre`, the warmth after the round: `fyre_cooked`), Light.lit (its light
## when nothing brighter is carried), Combat._strike (a blow in hand landed on them: `fyre_back`, a
## spell's blow as a burn's round is, no draw). Villagers cast it by reflex (`reflex`: hungry with
## only raw food on them and no fire near) and then cook on it (`fyre_cook`). Gone at its hour
## (`tick`), dispelled with the rest.
const FYRE := "fyre"
const NPC_HUNGRY_BELOW := 50.0   # a villager casts it to cook once their food need is down to this

static var _fyre_defs = null
static var _fyre_pids := []


## The witchfyre burning in `e` now, or {}.
static func fyre(world, e) -> Dictionary:
	if e == null or not e.ai.has(FYRE):
		return NONE
	var f: Dictionary = e.ai[FYRE]
	return f if world.time < int(f.get("until", 0)) else NONE


static func burning(world, e) -> bool:
	return not fyre(world, e).is_empty()


## What witchfyre cooks, from the data: a fire's work (station "fire") of the cooking skill that
## makes something to eat (an output with nutrition), in the data's order. Fixed by the data.
static func fyre_processes(defs) -> Array:
	if _fyre_defs != defs:
		_fyre_defs = defs
		_fyre_pids = []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("requires", NONE).get("station", "")) != "fire" or String(d.get("skill", "")) != "cooking" or String(d.get("kind", "")) != "craft":
				continue
			for o in d.get("outputs", NO_LIST):
				if float(defs.get_def("items", String(o.item)).get("properties", NONE).get("nutrition", 0.0)) > 0.0:
					_fyre_pids.append(pid)
					break
	return _fyre_pids


## Whether `e` would cook `pid` on their own witchfyre now (no fire needed).
static func cooks_on_fyre(world, defs, e, pid: String) -> bool:
	return e.ai.has(FYRE) and burning(world, e) and fyre_processes(defs).has(pid)


## A cooking done on witchfyre (Work.tick, after the round): its warmth, off the caster.
static func fyre_cooked(world, defs, e) -> void:
	var f := fyre(world, e)
	var k := float(f.get("k", 0))
	if f.is_empty() or k <= 0.0:
		return
	var need := String(defs.get_def("spells", String(f.get("s", ""))).get("cast_cost", NONE).get("need", "warmth"))
	var nd: Dictionary = defs.get_def("needs", need)
	var before := float(e.needs.get(need, 100.0))
	var level := clampf(before - k, 0.0, 100.0)
	e.needs[need] = level
	var was := Needs.stage(nd, before)
	var now := Needs.stage(nd, level)
	if now.get("id", "") != was.get("id", ""):
		Needs._record_stage(world, e, need, was, now, nd)


## A blow in hand landed on `e` while their witchfyre burns (Combat._strike): its striker is burned
## back, a spell's blow through armour (a ward turns it), as a burn's round is. Nothing to choose.
static func fyre_back(world, defs, e, striker) -> void:
	var f := fyre(world, e)
	if f.is_empty() or striker == null or not striker.alive or not e.alive or int(f.get("b", 0)) <= 0:
		return
	Lazy.l("res://sim/systems/combat.gd")._strike(world, defs, e, striker, 0, "magic",
			{"kind": "magic", "damage": "0", "spell": String(f.get("s", "")), "burn": true}, false, int(f.b))


## Hungry (food down to NPC_HUNGRY_BELOW), no fire's warmth where they stand, and nothing on them to
## eat as it is: when a villager would cook on witchfyre.
static func fyre_hungry(world, defs, e) -> bool:
	if e.pos == null or float(e.needs.get("food", 100.0)) >= NPC_HUNGRY_BELOW or world.warmth_at(e.pos) > 0.0:
		return false
	for st in e.inventory:
		if Places.food_value(defs, String(st.item), "nutrition") > 0.0:
			return false
	return true


## The first of witchfyre's cookings `e` carries every makings for and knows ("" none).
static func fyre_makings(defs, e) -> String:
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
	for pid in fyre_processes(defs):
		var ok := true
		for inp in defs.get_def("processes", pid).inputs:
			if Inventory.count(e.inventory, String(inp.item)) < int(inp.qty):
				ok = false
				break
		if ok and Knowledge.can_make(defs, e, pid):
			return pid
	return ""


## The cast and one cooking on it leave its need above the weak stage (what a villager will pay).
static func _fyre_affords(defs, e, spell: String) -> bool:
	if not affordable(defs, e, spell):
		return false
	var cook := float(effect_of(defs, e, spell).get("cook", 0))
	for part in costs(defs, spell, e):
		if float(e.needs.get(part.need, 100.0)) - float(part.drain) - cook <= weak_floor(defs.get_def("needs", part.need)):
			return false
		break   # (the cooking's warmth comes off the cast's own need)
	return true


## A villager's cooking on their witchfyre (the reflex): {} when they shouldn't.
static func fyre_cook(world, defs, e) -> Dictionary:
	if not burning(world, e) or (e.action != null and String(e.action.type) != "walk") or not fyre_hungry(world, defs, e):
		return NONE
	var pid := fyre_makings(defs, e)
	return NONE if pid == "" else {"type": "work", "process": pid, "repeat": false}


# --- neighbours (the AI asks once a minute, out of a fight) --------------------------------

## What a neighbour who knows spells wants to do about them right now, as a command for
## AI._do (so it goes through Commands like everything else), or {}: fight with a bolt
## when it beats what they carry; hearthglow when cold with no fire near; mend when hurt.
## Never past the weak stage of the need it costs: unless they know the dark art and are
## in a mental break (design 4.2.2: breaks use what you know), when the same casts are
## paid by the nearest person who can pay, whoever they are, and only then by themselves.
static func reflex(world, defs, e) -> Dictionary:
	if e.spells.is_empty() or not e.alive:
		return NONE
	# 0.41: how a villager fights is Stances' to say (their own choice, or what they agreed to);
	# a spell learned or a weapon picked up can change it at once.
	var st: Dictionary = Lazy.l("res://sim/systems/stances.gd").wanted(world, defs, e)
	if not st.is_empty():
		e.stance = {"intent": String(st.intent), "method": String(st.method)}   # settled quietly: the casting below goes on
	if e.action != null and e.action.type == "sleep":
		return NONE
	var payers: Array = Dark.payers(world, defs, e) if (e.in_break and Dark.art_of(defs, e) != "") else []
	if payers.is_empty() and not e.in_break and Dark.art_of(defs, e) != "":
		payers = Lazy.l("res://sim/systems/hollow.gd").willing_payers(world, defs, e)   # 0.86: one come round to the hollow art reaches for the tithe
	if e.ai.has(FYRE):   # 0.90: witchfyre burning, hungry, no fire near: cook on it
		var cook := fyre_cook(world, defs, e)
		if not cook.is_empty():
			return cook
	var sparing := -1   # 0.50: the land known strained: only casts for a need (a hurt); asked once, when it matters
	for id in known(e):
		var d: Dictionary = defs.get_def("spells", id)
		if d.kind != "utility":
			continue
		var wanted := false
		match d.effect.type:
			"warmth":
				wanted = _cold(world, defs, e)
			"mend":
				wanted = int(e.hp) + int(d.effect.hp) <= int(e.hp_max) or not Injuries.treatable(world, defs, e).is_empty()
			"fyre":   # 0.90: hungry with only raw food on them and no fire near (and the warmth for a cooking too)
				wanted = not burning(world, e) and fyre_hungry(world, defs, e) and fyre_makings(defs, e) != "" and _fyre_affords(defs, e, id)
			"quicken":   # 0.42: a field of their own home beside them, growing (never in a break)
				var f = quicken_field(world, defs, e) if not e.in_break else null
				wanted = f != null and Places.home_area(world, e).has_point(Vector2i(int(f.pos[0]), int(f.pos[1])))
		if not wanted:
			continue
		if d.effect.type != "mend" and not e.in_break:
			if sparing < 0:
				sparing = 1 if Lazy.l("res://sim/systems/strain.gd").holds_back(world, defs, e) else 0
			if sparing == 1:
				continue
		for payer in payers:  # a break, and the art: nearest first
			if can_cast(world, defs, e, id, e, payer) == "":
				return {"type": "cast", "spell": id, "from": payer.id}
		if affordable(defs, e, id) and can_cast(world, defs, e, id, e) == "":
			return {"type": "cast", "spell": id}
	# magic2: knit someone beside them whose hurt has set, only someone they think very well
	# of, never in a break, one borne hurt at a time (can_cast), never past the weak stage.
	if not e.in_break and e.pos != null and spell_with(defs, e, "knit") != "" and Injuries.sympathy(e).is_empty():
		var spell := spell_with(defs, e, "knit")
		var reach := int(defs.get_def("spells", spell).range)
		for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
			if o == e or o.kind != "person" or not o.alive or o.tier != 1 or o.pos == null or o.injuries.is_empty() or _dist(o.pos, e.pos) > reach:
				continue
			if knit_refusal(world, defs, e, o, KNIT_UNASKED) == "":
				return {"type": "cast", "spell": spell, "target": o.id}
	return Lazy.l("res://sim/systems/doings.gd").reflex(world, defs, e)   # 1.6: for whoever is beside them, or the dark


## 0.42: once a day (Sim's life day), someone away from the player (the settlement tier, where
## reflexes don't run) who knows a quickening hurries one growing field of their home, as they
## would standing beside it: never in a break, never past the weak stage. One field a day each.
static func day(world, defs) -> void:
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind != "person" or not e.alive or e.tier == 1 or e.id == world.pc or e.in_break or e.ai.has("undead") or e.spells.is_empty():
			continue
		if Lazy.l("res://sim/systems/doings.gd").caster_day(world, defs, e):
			continue   # 1.6 (villagers_do_more): somebody hurt, a store about to turn: before the fields
		var spell := spell_with(defs, e, "quicken")
		if spell == "" or not affordable(defs, e, spell):
			continue
		var home: Rect2i = Places.home_area(world, e)
		if home.size == Vector2i.ZERO:
			continue
		for f in Farming.fields_in(world, defs, home):
			var crop: Dictionary = Farming.crop_of(f)
			if crop.is_empty() or String(crop.get("failed", "")) != "" or Farming.is_ripe(defs, crop) or int(crop.get("quickened", 0)) > 0:
				continue
			if Lazy.l("res://sim/systems/strain.gd").holds_back(world, defs, e):
				break   # 0.50: the household knows its land is strained: no casting it doesn't need
			if pay(world, defs, e, spell, e.id):
				_quicken(world, defs, e, f, spell)
			break


## Cold enough to cast for: the warmth need down to NPC_COLD_BELOW, it's colder than
## comfortable where they stand, and no fire reaches them.
static func _cold(world, defs, e) -> bool:
	if e.pos == null or world.warmth_at(e.pos) > 0.0:
		return false
	for id in defs.ids("needs"):
		var nd: Dictionary = defs.get_def("needs", id)
		if nd.change.driver != "exposure":
			continue
		if float(e.needs.get(id, 100.0)) >= NPC_COLD_BELOW:
			return false
		return Needs.felt_temperature(world, defs, e) < float(nd.change.comfortable_c)
	return false


# --- unweaving, dispelling, laying to rest, auras (0.64) -----------------------------------
## 0.64 (playtest: "counterspells, auras, enchantments, all sorts of cool shit like that"), each
## hung on magic needs balance: paid in the caster's needs, and the land takes its share.
## - Unweave (effect `unweave`): a reaction. In a fight, when someone against a caster who knows
##   it casts within its radius (any spell paid through `pay`, a bolt's too, never an unweaving),
##   the caster may turn it: their own price paid first (`pay`, so it strains the land and may
##   itself go awry), then a draw at base + per_level x (their effective magic - the caster's),
##   least..most. Turned, the cast is paid in full and nothing comes of it, as an awry one
##   (`pay` returns false; event `unwove`). Villagers by reflex under Protect or the Magic
##   method (as the ward); the player in the same stances unless `ai.unweave_off`. Once a
##   strike's time each (`ai.unwove_at`). Draws only when someone could.
## - Dispel (effect `dispel`): ends what stands on the target (`dispel_on`). The enchantments'
##   hook: `dispel_hooks`, Callables (world, defs, caster, target, do_it) -> Array of words.
## - Lay to rest (effect `lay_to_rest`): the undead within its radius go down by a chance; the
##   land eases (Strain.ease) where any did, and the cast adds no strain of its own (Strain.lays).
## - Auras (effect `aura`, `ai.aura` {spell, since, h}): held about the caster; `aura_tick` drains
##   `per_hour` (the cast cost's needs scaled) a minute at a time, in a fight or out (a fight's
##   rounds cost what the same game time does), strains the land each whole hour held, and drops
##   it asleep, dead, away from the bubble, or once a need it draws on is at its weak stage.
##   Bulwark (armour: Combat.armour_of), Steadfast (nerve: Combat.morale_check/rally, and no
##   break starts: Breaks.tick), Dread (foes' nerve; wild beasts not at bay turned: Combat).

## Enchantments are ended in dispel_on itself (0.64 merge); any other system may add a Callable here: (world, defs, caster, target, do_it: bool)
## -> Array of words for what is (or, with do_it, was) ended on the target. Dispel reads them all.
static var dispel_hooks: Array = []


## Whether `o` is against `e` for an unweaving or an aura: e is o's foe, or going for one of o's own.
static func foe_of(world, o, e) -> bool:
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	if o == e:
		return false
	if Combat.against(world, o, e) or Combat.against(world, e, o):
		return true
	var t = world.entities.get(int(e.combat.get("target", -1))) if e.combat is Dictionary else null
	return t != null and t != e and (t == o or Combat.is_mine(world, o, t)) and not Combat.one_party(world, o, e)


## Whether `o` would unweave by reflex now: under Protect or the Magic method; the player unless
## they have turned it off (Stance sheet).
static func unweaves(o) -> bool:
	if o.ai.has("unweave_off"):
		return false
	return String(o.stance.get("intent", "")) == "protect" or String(o.stance.get("method", "")) == "magic"


## The one who pulls `e`'s cast of `spell` apart, or null: the counterer pays and draws here.
static func unweave_for(world, defs, e, spell: String):
	if e.pos == null or e.tier != 1 or not defs.has("spells", spell):
		return null
	var d: Dictionary = defs.get_def("spells", spell)
	var t := String(d.get("effect", NONE).get("type", ""))
	if t == "unweave" or t == "tend":
		return null
	var best = null
	var best_lvl := -1.0
	var uw := ""
	for o in world.living_people():
		if o == e or o.tier != 1 or o.pos == null or o.ai.has("undead"):
			continue
		var sp := spell_with(defs, o, "unweave")
		if sp == "":
			continue
		var r := int(effect_of(defs, o, sp).radius)   # 0.82: a wider reach
		if cooling(o, sp) > 0:
			continue   # 0.82: still gathering from the last
		if _dist(o.pos, e.pos) > r or (o.action != null and String(o.action.type) == "sleep"):
			continue
		if (o.combat.is_empty() and e.combat.is_empty()) or o.combat.get("panic", false) or o.combat.get("flight", false):
			continue
		if not unweaves(o) or world.time < int(o.ai.get("unwove_at", 0)) or not foe_of(world, o, e):
			continue
		if not (affordable(defs, o, sp) if o.id != world.pc else spared(defs, o, sp)):   # (0.80: the player's reflex, the default's guard)
			continue
		var lvl: float = Work.effective_level(defs, float(o.skills.get(SKILL, 0.0)))
		if lvl > best_lvl:
			best = o
			best_lvl = lvl
			uw = sp
	if best == null:
		return null
	best.ai["unwove_at"] = world.time + int(defs.config.combat.get("strike_seconds", defs.config.combat.round_seconds))
	var took_pay := pay(world, defs, best, uw, e.id)
	var chance := unweave_chance(defs, best, e, uw)
	var took: bool = took_pay and world.rng.randf() < chance
	world.record("unwove", [best.id, e.id], {"spell": spell, "by": uw, "took": 1 if took else 0, "pct": roundi(chance * 100.0)},
			best.id == world.pc or e.id == world.pc)
	if took and mask_of(best, uw) != 0:   # 0.82: what an unweaving that took does besides
		var bm := mod_with(defs, best, uw, "block")
		if not bm.is_empty() and e.tier == 1:
			set_cool(e, spell, cooldown(defs, spell) + int(bm.block))   # the spell can't be cast again by them for a while more than its own gathering
		var sm := mod_with(defs, best, uw, "stun")
		if not sm.is_empty():
			stun(world, defs, e, int(sm.stun), best, uw)
	return best if took else null


## The chance `o`'s unweaving turns `e`'s cast: base + per_level x (o's effective magic - e's).
static func unweave_chance(defs, o, e, spell := "unweave") -> float:
	var eff: Dictionary = effect_of(defs, o, spell)
	var diff: float = Work.effective_level(defs, float(o.skills.get(SKILL, 0.0))) - Work.effective_level(defs, float(e.skills.get(SKILL, 0.0)))
	return clampf(float(eff.base) + float(eff.per_level) * diff, float(eff.least), float(eff.most))


## What a dispel by `caster` would end on `target` (words), ending it with `do_it`.
static func dispel_on(world, defs, caster, target, do_it: bool) -> PackedStringArray:
	var out := PackedStringArray()
	if target.kind == "person":
		if warded(world, target):
			out.append("a ward")
			if do_it:
				target.ai.erase("ward")
		var a := aura_of(target)
		if a != "":
			out.append(String(defs.get_def("spells", a).label).to_lower())
			if do_it:
				drop_aura(world, defs, target, "dispelled")
		if glowing(world, target):
			out.append(String(defs.get_def("spells", String(target.glow.get("spell", ""))).get("label", "a glow")).to_lower())
			if do_it:
				target.glow = {}
		var lt: Dictionary = target.ai.get("light", NONE)
		if String(lt.get("spell", "")) != "" and world.time < int(lt.get("until", 0)):
			out.append(String(defs.get_def("spells", String(lt.spell)).get("label", "a light")).to_lower())
			if do_it:
				target.ai.erase("light")
		if burning(world, target):   # 0.90
			out.append(String(defs.get_def("spells", String(target.ai[FYRE].get("s", ""))).get("label", "a fire")).to_lower())
			if do_it:
				target.ai.erase(FYRE)
				Work.fyre_out(world, defs, target)
		if keeping(world, target):
			out.append("Keep on %s pack" % ("your" if target == caster else target.name + "'s"))
			if do_it:
				target.keep_until = 0
		# 0.64 (merge of spell064 + ench064): the enchantments on what they carry fade too
		var Enchant = Lazy.l("res://sim/systems/enchant.gd")
		for en in Enchant.carried(target):
			out.append("%s on %s" % [String(defs.get_def("spells", String(en.id)).get("label", "an enchantment")),
					Lazy.l("res://sim/systems/quality.gd").words(defs, String(en.item), int(en.q))])
		if do_it and not Enchant.carried(target).is_empty():
			Enchant.dispel(world, defs, target, "", int(caster.id) if caster != null else -1)
		var Undead = Lazy.l("res://sim/systems/undead.gd")
		if Undead.master_of(world, target) != null:
			out.append("the binding")
			if do_it:
				Undead.unbind(world, defs, target)
	elif target.kind == "animal" and calmed(world, target):
		out.append("a calming")
		if do_it:
			target.ai.erase("calmed_until")
	if caster.pos != null:
		var store = Lazy.l("res://sim/core/commands.gd").store_near(world, defs, caster.pos)
		if store != null and store.has("storage") and world.time < int(store.get("keep_until", 0)):
			out.append("Keep on the store")
			if do_it:
				store.erase("keep_until")
	for h in dispel_hooks:
		if h is Callable and h.is_valid():
			for w in h.call(world, defs, caster, target, do_it):
				out.append(String(w))
	return out


## The undead within `radius` of `e` a laying to rest would reach (id order).
static func rest_targets(world, e, radius: int) -> Array:
	var out := []
	if e.pos == null:
		return out
	for id in world.entity_ids():
		var o = world.entities[id]
		if o != e and (o.kind == "person" or o.ai.has("restless")) and o.alive and o.ai.has("undead") and o.pos != null and o.tier == 1 and _dist(o.pos, e.pos) <= radius:
			out.append(o)
	return out


static func _lay_to_rest(world, defs, e, spell: String) -> void:
	var eff: Dictionary = effect_of(defs, e, spell)
	var lvl: float = Work.effective_level(defs, float(e.skills.get(SKILL, 0.0)))
	var laid := []
	var held := []
	for u in rest_targets(world, e, int(eff.radius)):
		var base: float = float(eff.restless) if u.ai.has("restless") else float(eff.chance)
		if world.rng.randf() >= minf(0.95, base + float(eff.per_level) * lvl):
			held.append(u.name)
			continue
		laid.append(u.name)
		if u.ai.has("restless"):
			Lazy.l("res://sim/systems/restless.gd").lay(world, u)   # 1.6: and for good
			Lazy.l("res://sim/systems/animals.gd").remove(world, u)
		else:
			Lazy.l("res://sim/systems/combat.gd").leave_combat(world, u)
			Needs.die(world, defs, u, "laid_to_rest")
	var eased := 0.0
	if not laid.is_empty():
		eased = Lazy.l("res://sim/systems/strain.gd").ease(world, defs, e, float(eff.eases))
	world.record("laid_to_rest", [e.id], {"spell": spell, "laid": laid, "held": held, "eased": roundi(eased * 10.0)}, e.id == world.pc)


## The aura `e` holds now ("" none).
static func aura_of(e) -> String:
	return String(e.ai.get("aura", NONE).get("spell", "")) if e.ai.has("aura") else ""


## An aura is raised (the cast is paid): another held is let go first.
static func raise_aura(world, defs, e, spell: String) -> void:
	if aura_of(e) != "":
		drop_aura(world, defs, e, "changed")
	e.ai["aura"] = {"spell": spell, "since": world.time, "h": 0}
	_holders_key = [-1, -1]
	world.record("aura_raised", [e.id], {"spell": spell}, false)


## The aura held is let go: "dropped" (by choice), "slept", "spent", "dispelled", "fight_over",
## "changed", "away".
static func drop_aura(world, _defs, e, why: String) -> void:
	var a := aura_of(e)
	e.ai.erase("aura")
	_holders_key = [-1, -1]
	if a != "":
		world.record("aura_dropped", [e.id], {"spell": a, "why": why}, e.id == world.pc and why != "changed")


## The `drop_aura` command: "" or why not.
static func drop_command(world, defs, e) -> String:
	if aura_of(e) == "":
		return "%s is holding no aura." % e.name
	drop_aura(world, defs, e, "dropped")
	return ""


## An aura's price an hour held: each need of the cast cost, x per_hour / the cast's own drain.
static func aura_hourly(defs, spell: String, e = null) -> Array:
	var d: Dictionary = defs.get_def("spells", spell)
	var per := float(d.get("effect", NONE).get("per_hour", 0.0))
	var main := float(d.get("cast_cost", NONE).get("drain", 0.0))
	if per <= 0.0 or main <= 0.0:
		return []
	return costs(defs, spell, e).map(func(p): return {"need": String(p.need), "drain": float(p.drain) * per / main})


static func _hourly_words(defs, spell: String, e = null) -> String:
	var bits := PackedStringArray()
	for p in aura_hourly(defs, spell, e):
		bits.append("%s −%s" % [String(defs.get_def("needs", String(p.need)).label).to_lower(), _num(snappedf(float(p.drain), 0.1))])
	return ", ".join(bits)


## Once a minute while it is held (Magic.tick): asleep, dead or away it drops; else the minute's
## share of the hour's price, then the land's for each whole hour; spent (a need at its weak stage)
## it drops.
static func aura_tick(world, defs, e) -> void:
	var a := aura_of(e)
	if a == "" or not defs.has("spells", a):
		e.ai.erase("aura")
		return
	if not e.alive or e.tier != 1 or world.skipping:
		drop_aura(world, defs, e, "away")
		return
	if e.action != null and String(e.action.type) == "sleep":
		drop_aura(world, defs, e, "slept")
		return
	var parts := aura_hourly(defs, a, e)
	var whole := 0.0
	for p in parts:
		var nd: Dictionary = defs.get_def("needs", String(p.need))
		var before: float = float(e.needs.get(String(p.need), 100.0))
		var level := clampf(before - float(p.drain) / 60.0, 0.0, 100.0)
		e.needs[String(p.need)] = level
		whole += float(p.drain)
		var was := Needs.stage(nd, before)
		var now := Needs.stage(nd, level)
		if now.get("id", "") != was.get("id", ""):
			Needs._record_stage(world, e, String(p.need), was, now, nd)
	var held: Dictionary = e.ai.aura
	var hours: int = (world.time - int(held.get("since", world.time))) / Clock.HOUR
	if hours > int(held.get("h", 0)):
		var Strain = Lazy.l("res://sim/systems/strain.gd")
		for i in hours - int(held.get("h", 0)):
			Strain.on_hold(world, defs, e, whole)
			Work.grow_skill(defs, e, SKILL, PRACTICE_HOURS)
		held["h"] = hours
	for p in parts:
		if float(e.needs.get(String(p.need), 100.0)) <= weak_floor(defs.get_def("needs", String(p.need))):
			drop_aura(world, defs, e, "spent")
			return


## Who holds an aura now, in the bubble (id order), kept for the game second.
static func aura_holders(world) -> Array:
	if _holders_key[0] == world.get_instance_id() and _holders_key[1] == world.time:
		return _holders
	_holders = []
	for o in world.living_people():
		if o.ai.has("aura") and o.tier == 1 and o.pos != null:
			_holders.append(o)
	_holders_key = [world.get_instance_id(), world.time]
	return _holders

static var _holders: Array = []
static var _holders_key := [-1, -1]


## The effect of the first aura of `kind` held within its radius of `e` by a friend (`friend`) or
## a foe of theirs, or {}.
static func aura_near(world, defs, e, kind: String, friend: bool) -> Dictionary:
	if e.pos == null:
		return NONE
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	for h in aura_holders(world):
		var eff: Dictionary = effect_of(defs, h, aura_of(h))   # 0.82: a wider or stronger aura
		if String(eff.get("aura", "")) != kind or _dist(h.pos, e.pos) > int(eff.get("radius", 0)):
			continue
		if friend:
			if h == e or (e.kind == "person" and Combat.same_side(world, h, e) and not foe_of(world, h, e)):
				return eff
		elif h != e and foe_of(world, h, e):
			return eff
	return NONE


## Armour a Bulwark near adds (Combat.armour_of caps the whole at ARMOUR_MAX).
static func aura_armour(world, defs, e) -> int:
	if aura_holders(world).is_empty() or e.kind != "person":
		return 0
	return int(aura_near(world, defs, e, "bulwark", true).get("armour", 0))


## Willpower on a morale roll: + Steadfast held by a friend near, - Dread held by a foe near.
static func aura_nerve(world, defs, e) -> int:
	if aura_holders(world).is_empty():
		return 0
	var n := 0
	if e.kind == "person":
		n += int(aura_near(world, defs, e, "steadfast", true).get("willpower", 0))
	n -= int(aura_near(world, defs, e, "dread", false).get("willpower", 0))
	return n


## A Steadfast held over them by a friend: no new break starts (Breaks.tick).
static func steadied(world, defs, e) -> bool:
	return not aura_holders(world).is_empty() and not aura_near(world, defs, e, "steadfast", true).is_empty()


## A wild beast within a foe's Dread.
static func dreaded(world, defs, a) -> bool:
	return not aura_holders(world).is_empty() and a.kind == "animal" and int(a.owner) < 0 and not aura_near(world, defs, a, "dread", false).is_empty()


## The auras `e` knows, in the order they would take one up: the bold Dread; the caring Steadfast;
## a protector Bulwark; then the rest (the data's order). Only for someone the reflex holds them
## for (bold, caring, Protect or the Magic method).
static func aura_order(world, defs, e) -> Array:
	var known_auras := {}
	for id in known(e):
		var eff: Dictionary = defs.get_def("spells", id).get("effect", NONE)
		if String(eff.get("type", "")) == "aura":
			known_auras[String(eff.aura)] = id
	if known_auras.is_empty():
		return []
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var order: Array = []
	if Traits.has(defs, e, "bold"):
		order = ["dread", "bulwark", "steadfast"]
	elif Traits.has(defs, e, "caring"):
		order = ["steadfast", "bulwark", "dread"]
	elif String(e.stance.get("intent", "")) == "protect":
		order = ["bulwark", "steadfast", "dread"]
	elif String(e.stance.get("method", "")) == "magic":
		order = ["bulwark", "dread", "steadfast"]
	return order.filter(func(k): return known_auras.has(k)).map(func(k): return known_auras[k])


## In a fight (Combat._person_round, before the ward): a villager who knows an aura raises it once a
## fight, if they can pay above the weak stage. True when it was cast (that is the round).
static func aura_reflex(world, defs, e) -> bool:
	if e.id == world.pc or e.combat.is_empty() or e.combat.get("aura_cast", false) or aura_of(e) != "" or e.spells.is_empty():
		return false
	for sp in aura_order(world, defs, e):
		if affordable(defs, e, sp) and can_cast(world, defs, e, sp, e) == "":
			e.combat["aura_cast"] = true
			return cast(world, defs, e, sp, e) == ""
	return false


## In a fight: a villager who knows Lay to rest casts it on the undead about them, once a fight.
static func rest_reflex(world, defs, e) -> bool:
	if e.id == world.pc or e.spells.is_empty() or e.combat.is_empty() or e.combat.get("rest_cast", false):
		return false
	var sp := spell_with(defs, e, "lay_to_rest")
	if sp == "" or not affordable(defs, e, sp) or can_cast(world, defs, e, sp, e) != "":
		return false
	e.combat["rest_cast"] = true
	return cast(world, defs, e, sp, e) == ""


# --- words (the screen and the stories) -----------------------------------------------------

## "warmth −25"; an art (never cast) has no price of its own.
static func cost_words(defs, spell: String, e = null) -> String:
	var d: Dictionary = defs.get_def("spells", spell)
	if not d.has("cast_cost"):
		return "never cast"
	var bits := PackedStringArray()
	for part in costs(defs, spell, e):   # 0.58: as `e` would pay it (a staff or idol held), else the spell's own
		bits.append("%s −%d" % [defs.get_def("needs", part.need).label.to_lower(), roundi(float(part.drain))])
	if hp_cost(defs, spell) > 0:
		bits.append("HP −%d" % hp_cost(defs, spell))
	return ", ".join(bits)


## A spell's lasting price, in plain words: "you tire faster, for good"; "the cold bites much harder,
## and you thirst faster, for good"; for a need that comes from bonds (belonging, the dark art's price):
## "company gives you less belonging" (Needs.tick scales the goal); a body's point: "you lose a point
## of Strength". 1.3 (magic_price_shown; docs/WRITING.md): said in words, not by number ("rest runs
## down ×1.15 faster" before): a little, plain, or much by how far the need's rate is raised
## (`PRICE_LITTLE`, `PRICE_MUCH`). `they` for someone else's price ("they tire faster").
const PRICE_LITTLE := 1.1    # at most this: "a little"
const PRICE_MUCH := 1.25     # over this: "much"
const PRICE_VERB := {"food": ["hunger", "hungers"], "water": ["thirst", "thirsts"], "rest": ["tire", "tires"]}

static func learn_words(defs, spell: String, they := false) -> String:
	var lc: Dictionary = defs.get_def("spells", spell).learn_cost
	var who := "they" if they else "you"
	var bits := PackedStringArray()
	for part in learn_parts(defs, spell):
		var nd: Dictionary = defs.get_def("needs", part.need)
		var m := float(part.rate_mult)
		var how := "a little " if m <= PRICE_LITTLE + 0.001 else ("much " if m > PRICE_MUCH + 0.001 else "")
		var need_id := String(part.need)
		if nd.change.driver == "from_bonds":
			bits.append("company gives %s %sless %s" % ["them" if they else "you", how, String(nd.label).to_lower()])
		elif nd.change.driver == "exposure":
			bits.append("the cold bites %s %sharder" % ["them" if they else "you", how])
		elif PRICE_VERB.has(need_id):
			bits.append("%s %s %sfaster" % [who, PRICE_VERB[need_id][0], how])
		else:
			bits.append("%s runs down %sfaster" % [String(nd.label).to_lower(), how])
	if lc.has("attribute"):   # 0.57
		var at: Dictionary = lc.attribute
		var pts := "a point" if int(at.by) == 1 else "%d points" % int(at.by)
		bits.append("%s %s %s of %s" % [who, "may lose" if at.has("chance") else "lose", pts, String(at.id).capitalize()])
	if bits.is_empty():   # 0.58: an innate spell costs nothing to know
		return "nothing lasting"
	return Words.and_list(Array(bits)) + ", for good"


## 1.3 (magic_price_shown): the spell an open Experiment most likely reaches (the greatest weight), or "".
static func experiment_likeliest(defs, e) -> String:
	var best := ""
	var best_w := -1.0
	for sp in experiment_open(defs, e):
		var w := experiment_weight(defs, e, sp)
		if w > best_w:
			best = sp
			best_w = w
	return best


## 0.58: the price in a button's few words: "−6 each of five needs" where a spell takes the same
## from four needs or more (Tend the land), else cost_words.
static func cost_short(defs, spell: String, e = null) -> String:
	var parts := costs(defs, spell)
	if parts.size() >= 4 and hp_cost(defs, spell) <= 0 and parts.all(func(p): return float(p.drain) == float(parts[0].drain)):
		return "−%d each of %s needs" % [roundi(float(parts[0].drain)), ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"][mini(9, parts.size())]]
	return cost_words(defs, spell, e)   # 0.58 (arms058): what a staff or idol held takes off


## What the spell does, in a sentence.
static func effect_words(defs, spell: String) -> String:
	var d: Dictionary = defs.get_def("spells", spell)
	var eff: Dictionary = d.effect
	match eff.type:
		"bolt":
			var reach_words := ("at arm's length" if int(d.range) <= 1 else "at up to %d tiles" % int(d.range))
			var chill := (" What it strikes is stiffened with cold: %d rounds' closing lost." % int(eff.chill_rounds)) if int(eff.get("chill_rounds", 0)) > 0 else ""
			return "A bolt of %s %s, thrown in a fight; every bolt costs %s.%s" % [String(eff.damage), reach_words, cost_words(defs, spell), chill]
		"warmth":
			return "Feels %d °C warmer for %s hours, wherever you are, and so does anyone standing close to you (as near as a fire warms)." % [roundi(float(eff.c)), _num(float(eff.hours))]
		"mend":
			return "%d HP back, and one fresh injury healed%s." % [int(eff.hp), ", on you or someone beside you" if int(d.range) > 0 else ""]
		"keep":
			return "Nothing in your pack spoils for %s hours." % _num(float(eff.hours))
		"fyre":  # 0.90
			return "A fire in your own body for %s: you glow, lighting %d tiles about you; you cook food on your hands with no fire, each cooking %d %s more; and whoever strikes you in hand is burned for %d, through armour. Nothing to do in a fight: it burns by itself." % [
					"an hour" if float(eff.hours) == 1.0 else "%s hours" % _num(float(eff.hours)), int(eff.radius), int(eff.cook),
					String(defs.get_def("needs", String(d.cast_cost.get("need", "warmth"))).get("label", "warmth")).to_lower(), int(eff.burn)]
		"art":
			return "Never cast itself. Knowing it, any spell's price can be paid by someone within %d tiles instead of you: they feel it and don't know why; anyone awake within %d tiles sees it and knows." % [int(d.range), Dark.WITNESS_WITHIN]
		"knit":  # magic2
			return "Cures one injury that has set, even one for life, on someone beside you; you bear the same hurt for %s days." % _num(float(eff.days))
		"ward":  # magic2
			var secs: int = int(eff.rounds) * int(defs.config.combat.round_seconds)
			return "Every blow on you or someone within %d tiles does %d less for %d rounds (%s). Under Protect with the Magic method, cast on the friend under attack before any bolt." % [
					int(d.range), int(eff.armour), int(eff.rounds), ("%d s" % secs) if secs < 120 else ("%d min" % (secs / 60))]
		"quicken":  # 0.42
			return "The crop growing in a field beside you grows %s days on at once; a crop takes it once." % _num(float(eff.days))
		"calm":  # 0.42
			return "Every beast within %d tiles that means harm must hold its nerve or turn and leave; a kept or straying animal is calmed for %s hours, and goes more easily to whoever tames it (+%d%%); anyone in a bad spell feels %+d for as long, and comes out of it once food, water and warmth are seen to. Subdue with the Magic method calms before it strikes." % [
					int(eff.radius), _num(float(eff.hours)), roundi(CALM_TAME * 100.0), CALM_PERSON_MOOD]
		"sight":  # 0.42
			return "The land for %d tiles about you is seen as if walked: your household's map fills in, and any ruin or site in it." % int(eff.radius)
		"unweave":  # 0.64
			return "Never cast at will: in a fight, when someone against you casts within %d tiles, you pull their spell apart as it forms (%d%% between equals, %d points a level of magic either way, %d%% to %d%%). Their price is paid all the same; yours is %s. Done by reflex under Protect or the Magic method (Stance)." % [
					int(eff.radius), roundi(float(eff.base) * 100.0), roundi(float(eff.per_level) * 100.0), roundi(float(eff.least) * 100.0), roundi(float(eff.most) * 100.0), cost_words(defs, spell)]
		"dispel":  # 0.64
			return "Ends the spells laid on you or someone beside you: a ward, an aura, a calming, a hearthglow, a glimmer, Keep on their pack and on the store you stand at, and the enchantments on what they carry. On a thrall it breaks the binding, and the thing turns on the living."
		"lay_to_rest":  # 0.64
			return "The undead within %d tiles go back to the ground: the restless dead %d%% of the time, a risen guardian or a thrall %d%%, better with your magic. It puts no strain on the land, and where any go down the strain there eases a little." % [
					int(eff.radius), roundi(float(eff.restless) * 100.0), roundi(float(eff.chance) * 100.0)]
		"aura":  # 0.64
			var what := ""
			match String(eff.aura):
				"bulwark":
					what = "Everyone on your side within %d tiles, you too, has %d more armour (never past %d); spells still go through it" % [int(eff.radius), int(eff.get("armour", 1)), Needs.ARMOUR_MAX]
				"steadfast":
					what = "Everyone on your side within %d tiles, you too, holds their nerve %d better, and nobody within it falls into a break" % [int(eff.radius), int(eff.get("willpower", 3))]
				"dread":
					what = "Everyone against you within %d tiles holds their nerve %d worse, and a wild beast in it that isn't at bay won't close in and turns away" % [int(eff.radius), int(eff.get("willpower", 3))]
			return "%s. Held about you until you drop it, sleep, it is dispelled, or a need it draws on runs too low: %s to raise, then %s an hour, and the land strained every hour it is held." % [what, cost_words(defs, spell), _hourly_words(defs, spell)]
		"enchant":  # 0.64 (systems/enchant.gd)
			return "%s Paid once, at the end: %s; the land takes more of its strain than a cast's, for a working that lasts." % [
					Lazy.l("res://sim/systems/enchant.gd").effect_words(defs, spell), cost_words(defs, spell)]
		"tend":  # 0.58
			var c: Dictionary = defs.config.get("balance", NONE)
			return "%d minutes standing still, mending what casting has worn thin: the land's strain where you stand eases by %s (more the better your magic, twice beside standing stones), once a day a village's land, only where the land bears strain. Paid at the end, a little of everything (%s). The one spell that puts no strain on the land." % [
					int(eff.minutes), _num(float(c.get("rite_restores", 0.0))), cost_words(defs, spell)]
	return ""


## Trying to work out a spell alone, in a sentence: the odds and the price, plainly (magic2).
## The one button's words: where the seeker's thoughts lean first, then the hours and odds.
## 1.3 (magic_price_shown; a newcomer's playtest: "the button (4hr, 17%) and its long-press card never
## mention" that a failure makes water and food run down faster for a season; "felt cheated"): both
## outcomes, priced in plain words, before the tap. The price is the likeliest spell's: it is paid win
## or lose, for good if it works and for a season if not. "" with nothing to reach for.
static func experiment_open_words(defs, e) -> String:
	var lean := experiment_lean(defs, e)
	var where := ""
	if not lean.is_empty() and lean.need != "":
		var n := String(defs.get_def("needs", String(lean.need)).label).to_lower()
		where = "Most likely a spell that draws on %s: what you lack steers what you reach for. " % n
	var sp := experiment_likeliest(defs, e)
	var price := ""
	if sp != "":
		var lw := learn_words(defs, sp)
		price = "If it works, %s. If it fails, %s, for a season. " % [lw, lw.trim_suffix(", for good")] if lw != "nothing lasting" else "It costs nothing lasting. "
	return "%s%sHours by a lit fire, and the more magic you know, the likelier it works." % [where, price]


## The price an open Experiment will most likely bring, short, for its row: "tire faster" ("" for none).
static func experiment_price_short(defs, e) -> String:
	var sp := experiment_likeliest(defs, e)
	if sp == "":
		return ""
	var lw := learn_words(defs, sp).trim_suffix(", for good")
	return "" if lw == "nothing lasting" else lw


static func experiment_words(defs, e, spell: String) -> String:
	var lw := learn_words(defs, spell)
	return "Hours within a fire's warmth, and the more magic you know, the likelier it works. If it works, %s. If it fails, %s, for a season." % [lw, lw.trim_suffix(", for good")]


## The spells working on someone now: ["Hearthglow: 2 h left", "Keep: 40 h left"].
static func active_words(world, defs, e) -> PackedStringArray:
	var out := PackedStringArray()
	if glowing(world, e):
		out.append("%s: %s left." % [defs.get_def("spells", String(e.glow.spell)).get("label", "Warmth"), _left(world, int(e.glow.until))])
	if keeping(world, e):
		out.append("Kept: the pack won't spoil for %s." % _left(world, int(e.keep_until)))
	if burning(world, e):   # 0.90
		var fy: Dictionary = e.ai[FYRE]
		out.append("%s: %s left. Cook with no fire (%d warmth a cooking); a blow in hand on you burns its striker for %d." % [
				String(defs.get_def("spells", String(fy.get("s", ""))).get("label", "Witchfyre")), _left(world, int(fy.until)), int(fy.get("k", 0)), int(fy.get("b", 0))])
	if warded(world, e):  # magic2
		out.append("Warded: blows do %d less for %d s more." % [ward_armour(world, defs, e), maxi(0, int(e.ai.ward.until) - world.time)])
	var sym := Injuries.sympathy(e)
	if not sym.is_empty():
		out.append("Bearing %s for someone you knitted: it eases in %s." % [_an(_injury_label(defs, String(sym.injury))), _left(world, int(sym.until))])
	var held := aura_of(e)
	if held != "":   # 0.64
		out.append("Holding %s: %s an hour; drop it from Magic." % [String(defs.get_def("spells", held).label), _hourly_words(defs, held, e)])
	if channeling(e):   # 0.58
		out.append("%s: %s to go." % [String(defs.get_def("spells", String(e.action.spell)).get("label", "Casting")), _left(world, int(e.action.until))])
	var x: Dictionary = e.ai.get("experiment", NONE)
	if not x.is_empty() and e.action != null and e.action.type == "experiment":
		out.append("Working out %s: %s to go, %d%% it works." % [String(defs.get_def("spells", String(x.spell)).get("label", "a spell")).to_lower(), _left(world, int(x.until)), int(x.pct)])
	return out


static func _injury_label(defs, id: String) -> String:
	return String(defs.get_def("injuries", id).get("label", id.replace("_", " "))).to_lower()


static func _an(s: String) -> String:
	return ("an " if s.length() > 0 and s[0] in "aeiou" else "a ") + s


static func _left(world, until: int) -> String:
	var mins: int = maxi(0, until - world.time) / 60
	if mins > 72 * 60:
		return "%d days" % (mins / (24 * 60))
	return ("%d h" % (mins / 60)) if mins >= 120 else ("%d min" % mins)


static func _num(x: float) -> String:
	return ("%d" % int(x)) if x == floorf(x) else ("%s" % x)


static func _avg(dice: String) -> float:
	var n := 1
	var sides := 4
	var parts := dice.split("d")
	if parts.size() == 2:
		n = maxi(1, parts[0].to_int()) if parts[0] != "" else 1
		sides = maxi(1, parts[1].to_int())
	return n * (sides + 1) / 2.0


static func _dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
