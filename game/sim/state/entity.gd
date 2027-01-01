extends RefCounted
## Anything that can hold a bond: a person, animal, group or place (design 4.6).
## Plain data plus its save form. Behaviour lives in sim/systems, not here.

const Inventory_ := preload("res://sim/systems/inventory.gd")   # 0.64: a stack's enchantment's save form

var id := 0
## 0.46 (speed): bumped whenever any entity's kind or alive changes, so World.living_people
## knows its list is stale (not saved).
static var roster_rev := 0
static var hostile_rev := 0   # ...and whenever anyone's hostile changes (not saved)
static var keep_rev := 0      # 0.49 (speed): ...and whenever anyone's bed or owner changes (Places' roster of who sleeps where, Livestock.owned)
static var tier_rev := 0      # 0.55 (speed): ...and whenever anyone's tier changes (Claims.contenders: who may be on a job)
static var far_touch := 0     # 0.55: ...and whenever someone in tier 3 is given an action, a claim, a commitment, a goal or a field (Claims.touched)
static var glow_rev := 0      # 0.79 (speed): ...and whenever anyone's glow is set (Needs._glowing: who carries a warmth spell)

var kind := "person":         # person | animal | group | place
	set(v):
		roster_rev += 1
		kind = v
var name := ""
var persistent := true        # tracked for good (design 4.2.1); ephemeral ones are discarded on leaving
var born := 0                 # game seconds; negative = before the world began
static var away_moves := 0    # 0.72.1 (speed): ...and whenever an animal out of the bubble is set somewhere else (Tiers.update's far herds)
var pos = null:               # Vector2i on the map, or null (off the map: Tier 2/3, or a place)
	set(v):
		if kind == "animal" and tier != 1 and v != pos:
			away_moves += 1
		pos = v
var needs := {}               # need id -> level, 0..100 (100 = fully met)
var skills := {}              # skill id -> level
var attributes := {}          # strength / dexterity / willpower: whole numbers (Cairn)
var modifiers: Array = []     # lasting changes (hardening, magic learn costs): {need, rate_mult, source}
var inventory: Array = []     # stacks: {item, qty, spoil, q?} (systems/inventory.gd; q: a grade on made gear, format 13)
var health := 100.0           # 0..100 until combat brings Cairn's HP and Strength (design 4.8)
var alive := true:
	set(v):
		roster_rev += 1
		alive = v
var died := 0                 # game seconds, when not alive
var cause := ""               # the need that killed them
var in_break := false         # in a mental break: the AI drives them, obligations ignored
var break_state := {}         # {since, until, why, need}
var moodlets: Array = []      # temporary mood: {value, until, why}
var learning := {}            # skill -> hours taught so far (taught-gated skills unlock at the def's hours)
var ai := {}                  # the AI's memory: goal, commitments, a job (free-form, saved)
var bed = null:               # Vector2i: where they sleep (inside their home's dwelling)
	set(v):
		keep_rev += 1   # 0.49: Places' roster knows its beds are stale
		bed = v
var colour := ""              # how they're drawn
var offers_work := {}         # {process, rounds, wage}: work they'll give (an employer)
var tier := 1:                # 1: in the bubble, full detail; 2: away in their settlement, an hour at a time
	set(v):
		if v != tier:
			tier_rev += 1   # 0.55: Claims' list of who may be on a job knows it is stale
		tier = v
var t2 := {}                  # the settlement tier's memory: activity, spot, work in progress
var hp := 0                   # Cairn HP: guard, back quickly with rest. 0 until World.add gives it combat.base_hp (animals: their definition's)
var hp_max := 0
var wounds := 0               # Strength lost to wounds (damage past HP); comes back a point a day. Strength's max is strength + wounds
var injuries: Array = []      # lasting injuries: [{id, since, treated}] (systems/injuries.gd)
var stance := {"intent": "defensive", "method": "melee"}   # how they fight (design 4.8); animals ignore it
var animal := ""              # the animal definition id, for kind == "animal"
var hostile := false:         # attacks people on sight (hostile animals; bandits later)
	set(v):
		if v != hostile:
			hostile_rev += 1   # 0.46: World.hostiles knows its list is stale
		hostile = v
var combat := {}              # the fight they're in, or {} (systems/combat.gd lists the keys)
var spells: Array = []        # spell ids known (systems/magic.gd); learning one adds its learn cost to `modifiers`
var keep_until := 0           # a keep spell: the pack doesn't spoil until this game time
var glow := {}:               # a warmth spell on them: {spell, until}, or {} (set whole, never changed in place)
	set(v):
		glow_rev += 1   # 0.79: Needs._glowing knows its list of carriers is stale
		glow = v
var conditions: Array = []    # sicknesses: [{id, since, stage, treated}] (systems/disease.gd, Slice 5)
var owner := -1:              # kind "animal": the place entity that keeps it (livestock, Slice 5); -1 wild
	set(v):
		keep_rev += 1   # 0.49: Livestock.owned knows its lists are stale
		owner = v
var people := ""              # kind "person": their people (data/peoples, systems/peoples.gd; format 14); "" for others
var _stages := {}             # need -> [level, stage]: a cache for Needs.stage_of (not saved)
var action = null:            # what it's doing over time, or null: {"type": "walk", "path": [[x, y], ...], "progress": seconds}
	set(v):
		if v != null and tier == 3:
			far_touch += 1   # 0.55: (see far_touch)
		action = v


func to_dict() -> Dictionary:
	var stacks := []
	for s in inventory:
		stacks.append(s.duplicate())
	return {
		"id": id, "kind": kind, "name": name, "persistent": persistent, "born": born,
		"pos": null if pos == null else [pos.x, pos.y],
		"needs": needs.duplicate(), "skills": skills.duplicate(), "attributes": attributes.duplicate(),
		"modifiers": modifiers.duplicate(true), "inventory": stacks,
		"action": null if action == null else action.duplicate(true),
		"health": health, "alive": alive, "died": died, "cause": cause,
		"in_break": in_break, "break_state": break_state.duplicate(true), "moodlets": moodlets.duplicate(true),
		"learning": learning.duplicate(), "ai": ai.duplicate(true), "bed": null if bed == null else [bed.x, bed.y],
		"colour": colour, "offers_work": offers_work.duplicate(true),
		"tier": tier, "t2": t2.duplicate(true),
		"hp": hp, "hp_max": hp_max, "wounds": wounds, "injuries": injuries.duplicate(true),
		"stance": {"intent": stance.get("intent", "defensive"), "method": stance.get("method", "melee")},
		"animal": animal, "hostile": hostile, "combat": _sorted(combat),
		"spells": spells.duplicate(), "keep_until": keep_until, "glow": _sorted(glow),
		"conditions": conditions.duplicate(true), "owner": owner, "people": people,
	}


## A dictionary with its keys in order, so the save form doesn't depend on the order a
## fight happened to set them in.
static func _sorted(d: Dictionary) -> Dictionary:
	var keys := d.keys()
	keys.sort()
	var out := {}
	for k in keys:
		out[k] = d[k].duplicate(true) if (d[k] is Array or d[k] is Dictionary) else d[k]
	return out


## Fills this entity from its save form. Definition ids are resolved through the
## aliases; anything the data no longer defines is dropped and reported in `problems`.
func load_dict(d: Dictionary, defs, problems: Array) -> void:
	id = int(d.id)
	kind = d.kind
	name = d.name
	persistent = d.persistent
	born = int(d.born)
	pos = null if d.pos == null else Vector2i(int(d.pos[0]), int(d.pos[1]))
	needs = _resolved(d.needs, "needs", defs, problems)
	skills = _resolved(d.skills, "skills", defs, problems)
	attributes = {}
	for a in d.attributes:
		attributes[a] = int(d.attributes[a])
	modifiers = d.modifiers.duplicate(true)
	for mod in modifiers:   # 0.94: a modifier's `until` is a time (JSON reads it back as a float)
		if mod is Dictionary and mod.has("until"):
			mod["until"] = int(mod.until)
	action = _load_action(d.get("action"))
	health = float(d.health)
	alive = d.alive
	died = int(d.died)
	cause = d.cause
	in_break = d.in_break
	break_state = _whole(d.break_state)
	moodlets = _whole(d.moodlets)
	learning = {}
	for k in d.learning:
		learning[k] = float(d.learning[k])
	ai = _whole(d.ai)
	bed = null if d.bed == null else Vector2i(int(d.bed[0]), int(d.bed[1]))
	colour = d.colour
	offers_work = _whole(d.offers_work)
	tier = int(d.tier)
	t2 = _whole(d.t2)
	if t2.has("work"):  # hours of labour are a float, whole or not
		t2.work.progress = float(t2.work.progress)
	hp = int(d.hp)
	hp_max = int(d.hp_max)
	wounds = int(d.wounds)
	injuries = []
	for inj in d.injuries:
		var iid: String = defs.resolve("injuries", inj.id)
		if iid == "":
			problems.append("%s's injury \"%s\" no longer exists" % [name, inj.id])
			continue
		var one := {"id": iid, "since": int(inj.since), "treated": bool(inj.treated)}
		if inj.has("kept"):   # 0.46: a poultice or salve on it (systems/remedies.gd)
			one["kept"] = int(inj.kept)
		injuries.append(one)
	var intent: String = defs.resolve("intents", String(d.stance.get("intent", "defensive")))
	var method: String = defs.resolve("methods", String(d.stance.get("method", "melee")))
	if intent == "" or method == "":
		problems.append("%s's stance (%s, %s) no longer exists" % [name, d.stance.get("intent"), d.stance.get("method")])
	stance = {"intent": intent if intent != "" else "defensive", "method": method if method != "" else "melee"}
	hostile = bool(d.hostile)
	combat = _whole(d.combat)
	spells = []
	for sp in d.spells:
		var sid: String = defs.resolve("spells", String(sp))
		if sid == "":
			problems.append("%s's spell \"%s\" no longer exists" % [name, sp])
		elif not spells.has(sid):
			spells.append(sid)
	spells.sort()
	keep_until = int(d.keep_until)
	glow = _whole(d.glow)
	conditions = _whole(d.get("conditions", []))
	owner = int(d.get("owner", -1))
	people = ""
	if kind == "person" or kind == "child":  # format 14: their people; one the data no longer has becomes the default (0.84: a child's too)
		var was := String(d.get("people", ""))
		people = defs.resolve("peoples", was) if was != "" else ""
		if people == "" and not defs.ids("peoples").is_empty():
			if was != "":
				problems.append("%s's people \"%s\" no longer exists" % [name, was])
			for pid in defs.ids("peoples"):
				if defs.get_def("peoples", pid).get("default", false):
					people = pid
	if not glow.is_empty() and defs.resolve("spells", String(glow.get("spell", ""))) == "":
		problems.append("%s's glow came from a spell \"%s\" that no longer exists" % [name, glow.get("spell", "")])
		glow = {}
	elif not glow.is_empty():
		glow.spell = defs.resolve("spells", String(glow.spell))
	animal = ""
	if kind == "animal":
		animal = defs.resolve("animals", String(d.animal))
		if animal == "":
			problems.append("a %s (an animal) no longer exists in the data" % d.animal)
			alive = false  # it's gone; the next purge forgets it
			died = died if died > 0 else 0
			combat = {}
	inventory = []
	for s in d.inventory:
		var item: String = defs.resolve("items", s.item)
		if item == "":
			problems.append("%s carried %d %s, which no longer exists" % [name, int(s.qty), s.item])
			continue
		var stack: Dictionary = s.duplicate()
		stack.item = item
		stack.qty = int(s.qty)
		stack.spoil = float(s.spoil) if defs.get_def("items", item).has("spoilage") or float(defs.get_def("items", item).get("breaks_in_use", 0.0)) > 0.0 else 0.0   # 0.89: what keeps (remedies, since) carries no spoil: an older stack's is set to 0 (1.3 wear_on_card: a tool's is its wear)
		stack.erase("q")
		if int(s.get("q", 0)) > 0:  # format 13: a grade on made gear (absent = plain)
			stack["q"] = int(s.q)
		stack.erase("en")
		var en: Dictionary = Inventory_.en_form(s.get("en"), defs)   # format 16: an enchantment on it (systems/enchant.gd)
		if not en.is_empty():
			stack["en"] = en
		stack.erase("plan")
		if s.get("plan") is String and String(s.plan) != "":   # 0.68: what a written plan teaches (systems/calligraphy.gd)
			stack["plan"] = String(s.plan)
		inventory.append(stack)
	if kind == "person":  # a need added to the data since the save starts full
		for n in defs.ids("needs"):
			if not needs.has(n):
				needs[n] = 100.0


func _resolved(table: Dictionary, kind_name: String, defs, problems: Array) -> Dictionary:
	var out := {}
	for k in table:
		var now: String = defs.resolve(kind_name, k)
		if now == "":
			problems.append("%s's %s \"%s\" no longer exists" % [name, kind_name.trim_suffix("s"), k])
		else:
			out[now] = float(table[k])
	return out


static func _load_action(a):
	if a == null:
		return null
	var out: Dictionary = a.duplicate(true)
	if out.type == "walk":
		out.progress = int(out.progress)
		var path := []
		for p in out.path:
			path.append([int(p[0]), int(p[1])])
		out.path = path
		if out.has("dir"):
			out.dir = [int(out.dir[0]), int(out.dir[1])]
		if out.has("sail"):   # 0.77: a longship's heading and last step (systems/rafts.gd)
			out.sail = out.sail.map(func(v): return int(v))
		if out.has("thorn"):   # 1.1 (thornwall): a tree being sung as they walk, and the song still owed (systems/oaksong.gd)
			out.thorn = [int(out.thorn[0]), int(out.thorn[1])]
			out.thorn_left = int(out.get("thorn_left", 0))
	elif out.type == "sleep":
		out.since = int(out.since)
	elif out.type == "work":
		out.progress = int(out.progress)
		out.done = int(out.done)
		if out.has("hint"):
			out.hint = int(out.hint)
		if out.has("need"):   # 0.57: the round's length last worked out (Work.tick)
			out.need = int(out.need)
		if out.has("target"):  # the animal the work is for (livestock, slice 5)
			out.target = int(out.target)
	elif out.type == "build":
		out.plan = int(out.plan)
	elif out.type == "tutor":   # 0.82: the player teaching (systems/tutor.gd): whole numbers throughout
		out = _whole(out)
	elif out.type == "unmake" or out.type == "pitch":   # 0.46 (systems/unmake.gd); 0.62: a tent (systems/tents.gd)
		out.since = int(out.since)
		out.until = int(out.until)
		if out.has("strike"):
			out.strike = int(out.strike)
	elif out.type == "channel":   # 0.58: a spell worked standing still (Magic.begin_channel)
		out.since = int(out.since)
		out.until = int(out.until)
	elif out.type == "chat":
		out.until = int(out.until)
		out["since"] = int(out.get("since", out.until))
		out["with"] = int(out.get("with", -1))
		if out.has("by"):   # 1.6: a lesson sitting indoors (systems/indoors.gd)
			out.by = int(out.by)
	return out


## JSON brings back every number as a float; whole numbers in free-form state are ints.
static func _whole(v):
	if v is float and v == floorf(v) and absf(v) < 9.0e15:
		return int(v)
	if v is Array:
		return v.map(_whole)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _whole(v[k])
		return out
	return v
