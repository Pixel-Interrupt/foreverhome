extends RefCounted
## Poison (0.46; playtest: "Poison. Make that advanced as fuck though, and very rare to teach and
## learn. And not very powerful. Utility though - poisoned arrows, poisoned blades, poisoned
## wells, poisoned food. Make it a medicine skill ability.")
##
## **Knowing it.** The poisoner's craft is a lore (vocab LORES), kept on `ai.lore` [ids]. The
## hermit knows it from the map (map person `lore`, given to older worlds once, by
## Magic.populate_map); anyone else learns it only from someone who knows it and thinks of them
## TEACH_REGARD or better (`ask_lore`), or from a poisoner's notes (rare in ruins: `read`),
## and either way only at LEARN_MEDICINE (5) Medicine or more. Nobody else is told: the craft
## and its rows are hidden from anyone who doesn't know it.
##
## **Making it.** `brew_poison` (data/processes/medicine.json): two deathcaps (a find among the
## mushrooms of a few woodland spots in autumn) and water at a fire, Medicine 5, the lore.
##
## **Using it** (the lore and a vial in the pack; one vial a use):
##  - `coat` a weapon (melee or ranged): the next COAT_HITS blows from it that land do
##    BLOW_DAMAGE more, and sicken a person struck (the `poisoned` disease, data/diseases); a
##    beast only takes the extra damage. Never a one-shot.
##  - `taint` a store or a well beside you: for TAINT_DAYS day's turns, each of the household of
##    the place it stands in (the poisoner too, if they live there) has CATCH_CHANCE of falling
##    ill (`poisoned`). Poisoned food and poisoned wells, the same rule.
## The `poisoned` disease is a day retching, two wracked; it rarely kills (only the already
## weak); treated by a healer in its first two days, purged at once by a charcoal draught,
## helped to break by the sickness remedies.
##
## **What it costs.** Tainting a household's store or well is a crime like theft (Theft's
## watchers): seen, each witness thinks SEEN_ANGER less of the poisoner, the household
## HEARD_ANGER, bonds are tested; unseen, when it first sickens someone the household finds
## out (event `poison_found`), and suspects the poisoner (SUSPECT_ANGER) if one of them was
## about at the time. Struck with a poisoned blade, the struck think STRUCK_ANGER less.
##
## **Villagers** (rarely, in character): a raider who knows the lore and carries a vial coats
## their weapon as they set out (Raids.start); someone who knows it keeps one vial brewed when
## the deathcaps are at hand (Remedies.job, the hourly tier, the day step).

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const LORE := "poison"
const ITEM := "poison"
const DISEASE := "poisoned"
const BREW := "brew_poison"
const LEARN_MEDICINE := 5.0
const TEACH_REGARD := 70.0
const COAT_HITS := 3
const BLOW_DAMAGE := 1
const TAINT_DAYS := 2
const CATCH_CHANCE := 0.35
const SEEN_ANGER := 40.0
const HEARD_ANGER := 20.0
const SUSPECT_ANGER := 15.0
const STRUCK_ANGER := 10.0
const NONE := {}


static func knows(e, lore := LORE) -> bool:
	return lore in e.ai.get("lore", [])


static func learn(world, e, lore: String, how: String, from := -1) -> void:
	if knows(e, lore):
		return
	var l: Array = e.ai.get("lore", []).duplicate()
	l.append(lore)
	l.sort()
	e.ai["lore"] = l
	var who := [e.id] if from < 0 else [e.id, from]
	world.record("learned_lore", who, {"lore": lore, "how": how}, e.id == world.pc)


## Why `e` can't learn the lore now ("" if they can). 0.58: a caster's lore (a staff's, an
## idol's) is Casting's, wanting magic instead of medicine.
static func learn_refusal(defs, e, lore := LORE) -> String:
	if lore != LORE:
		return Lazy.l("res://sim/systems/casting.gd").learn_refusal(defs, e, lore)
	if knows(e):
		return "%s knows it already." % e.name
	if float(e.skills.get("medicine", 0.0)) < LEARN_MEDICINE or not Lazy.l("res://sim/systems/work.gd").knows_skill(defs, e, "medicine"):
		return "It would mean nothing to %s without Medicine %d." % [e.name, int(LEARN_MEDICINE)]
	return ""


## The poisoner's notes (an item with `teaches_lore`), carried: read, and used up (1.2, writings_used_up;
## the designer: "otherwise they'll just circulate forever"), as a spell scroll is.
static func read(world, defs, e, item: String) -> String:
	var lore := String(defs.get_def("items", item).get("teaches_lore", ""))
	if lore == "":
		return "That teaches nothing."
	if lore != LORE:
		return Lazy.l("res://sim/systems/casting.gd").read(world, defs, e, item)   # 0.58: a caster's writing
	if Inventory.count(e.inventory, item) <= 0:
		return "You have no %s to hand." % String(defs.get_def("items", item).label).to_lower()
	var why := learn_refusal(defs, e)
	if why != "":
		return why
	learn(world, e, lore, "read")
	use_up(world, e.inventory, item)
	return ""


## 1.2 (writings_used_up): one of `item` taken out of `stacks` and out of the world (the ledger), as a
## writing read is used up. Every reader of a writing calls it: the player's read, a villager's.
static func use_up(world, stacks: Array, item: String) -> void:
	if int(Inventory.take(stacks, item, 1).qty) > 0:
		world.ledger_change(item, -1)


## Asked of someone who knows it (beside them): taught at once, or why not.
static func ask(world, defs, student, teacher) -> String:
	var Social = Lazy.l("res://sim/systems/social.gd")
	if teacher == null or not teacher.alive or teacher == student:
		return "Ask whom?"
	if student.pos == null or teacher.pos == null or (student.pos - teacher.pos).length() > 1.5:
		return "Go up to %s first." % teacher.name
	if not knows(teacher):
		return "%s looks at you blankly." % teacher.name
	var why := learn_refusal(defs, student)
	if why != "":
		return why
	if Social.opinion(world, teacher.id, student.id) < TEACH_REGARD:
		return "%s won't speak of it. (They'd have to think a great deal of you.)" % teacher.name
	learn(world, student, LORE, "taught", teacher.id)
	return ""


# --- coating a weapon -----------------------------------------------------------------------

## `e` coats the weapon of `kind` (melee, ranged) they'd fight with: one vial. "" or why not.
static func coat(world, defs, e, kind: String) -> String:
	if not knows(e):
		return "%s doesn't know how." % e.name
	if Inventory.count(e.inventory, ITEM) <= 0:
		return "%s has no poison." % e.name
	var h: Dictionary = Lazy.l("res://sim/systems/arms.gd").hand(defs, e, kind)
	if h.is_empty() or String(h.get("item", "")) == "":
		return "%s has no %s weapon to coat." % [e.name, kind]
	var c: Dictionary = e.ai.get("coated", NONE)
	if String(c.get("kind", "")) == kind and int(c.get("hits", 0)) >= COAT_HITS:
		return "It's coated already."
	Inventory.take(e.inventory, ITEM, 1)
	world.ledger_change(ITEM, -1)
	e.ai["coated"] = {"kind": kind, "hits": COAT_HITS, "item": String(h.item)}
	world.record("coated", [e.id], {"kind": kind, "item": String(h.item)}, e.id == world.pc)
	return ""


## Combat.attack: whether this blow is from a coated weapon (+BLOW_DAMAGE).
static func coated_blow(e, weapon: Dictionary) -> bool:
	var c: Dictionary = e.ai.get("coated", NONE) if e.kind == "person" else NONE
	return not c.is_empty() and int(c.get("hits", 0)) > 0 and String(weapon.get("kind", "")) == String(c.kind)


## After a coated blow that landed (damage > 0): a person struck is sickened; a charge is spent.
static func struck(world, defs, attacker, target) -> void:
	var c: Dictionary = attacker.ai.get("coated", NONE)
	if c.is_empty():
		return
	c["hits"] = int(c.hits) - 1
	if int(c.hits) <= 0:
		attacker.ai.erase("coated")
	if target.kind == "person" and target.alive:
		var Disease = Lazy.l("res://sim/systems/disease.gd")
		if not Disease.has(target, DISEASE):
			Disease.fall_ill(world, defs, target, DISEASE)
		Lazy.l("res://sim/systems/social.gd").shift(world, target.id, attacker.id, -STRUCK_ANGER)
		world.record("poison_struck", [target.id, attacker.id], {"by": attacker.id, "blade": true}, target.id == world.pc or attacker.id == world.pc)


## Raids.start: a raider who knows the lore and carries a vial coats what they'd fight with.
static func arm_raider(world, defs, e) -> void:
	if not knows(e) or Inventory.count(e.inventory, ITEM) <= 0 or e.ai.has("coated"):
		return
	for kind in ["melee", "ranged"]:
		if coat(world, defs, e, kind) == "":
			return


# --- tainting a store or a well ------------------------------------------------------------------

## A store (storage, not a loose pile or a nest) or a well (a structure that gives water).
static func taintable(defs, s: Dictionary) -> bool:
	var sd: Dictionary = defs.get_def("structures", s.type)
	if bool(sd.get("loose", false)) or bool(sd.get("nest", false)) or bool(sd.get("chest", false)):   # (0.99: nor a personal chest)
		return false
	return sd.has("storage") or float(sd.get("properties", NONE).get("hydration", 0.0)) > 0.0


## Why `e` can't taint `s` ("" if they can).
static func taint_refusal(world, defs, e, s) -> String:
	if s == null or not taintable(defs, s):
		return "Nothing there to poison."
	if not knows(e):
		return "%s doesn't know how." % e.name
	if Inventory.count(e.inventory, ITEM) <= 0:
		return "%s has no poison." % e.name
	if e.pos == null or not Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos):
		return "Go up to it first."
	if s.has("poisoned"):
		return "It's poisoned already."
	return ""


static func taint(world, defs, e, s) -> String:
	var why := taint_refusal(world, defs, e, s)
	if why != "":
		return why
	var place := String(world.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))
	var w: Array = Lazy.l("res://sim/systems/theft.gd").watchers(world, place, e.pos, e.id) if place != "" else [[], []]
	_taint(world, defs, e, s, place, w[0], w[1])
	return ""


## 0.94 (systems/parity.gd): a villager out of the player's sight taints a household's store or well
## off the map. Who of the household saw it, or was about, is a hash (`roll` 0..99: under
## Parity.SEEN_AWAY seen, under ABOUT_AWAY about), one of them awake; the rest is `taint`'s.
static func taint_away(world, defs, e, s, roll: int) -> String:
	if s == null or not taintable(defs, s):
		return "Nothing there to poison."
	if not knows(e):
		return "%s doesn't know how." % e.name
	if Inventory.count(e.inventory, ITEM) <= 0:
		return "%s has no poison." % e.name
	if s.has("poisoned"):
		return "It's poisoned already."
	var place := String(world.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))
	var Parity = Lazy.l("res://sim/systems/parity.gd")
	var seen := []
	var about := []
	for m in Lazy.l("res://sim/systems/raids.gd").members(world, place):
		if m.alive and m.id != e.id and not m.in_break:
			if roll < Parity.SEEN_AWAY:
				seen.append(m)
			elif roll < Parity.ABOUT_AWAY:
				about.append(m)
			break
	_taint(world, defs, e, s, place, seen, about)
	return ""


static func _taint(world, defs, e, s, place: String, seen: Array, about: Array) -> void:
	Inventory.take(e.inventory, ITEM, 1)
	world.ledger_change(ITEM, -1)
	var Theft = Lazy.l("res://sim/systems/theft.gd")
	var Social = Lazy.l("res://sim/systems/social.gd")
	s["poisoned"] = {"until": world.time + TAINT_DAYS * Clock.DAY, "by": e.id, "about": 1 if not about.is_empty() else 0, "seen": 1 if not seen.is_empty() else 0}
	var data := {"place": place, "structure": String(s.type), "seen": not seen.is_empty()}
	if not seen.is_empty():
		var saw := {}
		for m in seen:
			saw[m.id] = true
			Social.shift(world, m.id, e.id, -SEEN_ANGER)
		for m in Lazy.l("res://sim/systems/raids.gd").members(world, place):
			if m.id != e.id and not saw.has(m.id):
				Social.shift(world, m.id, e.id, -HEARD_ANGER)
		Theft._strain(world, defs, e, place)
		world.record("tainted", [e.id] + seen.map(func(m): return m.id), data, true)
	else:
		world.record("tainted", [e.id], data, e.id == world.pc)


## Once a day (Disease.day, both tiers and the day step): a tainted store or well sickens the
## household of its place; the first time, they find out (and suspect, if the poisoner was seen
## about). Worn off after TAINT_DAYS.
static func day(world, defs) -> void:
	var Disease = Lazy.l("res://sim/systems/disease.gd")
	var Social = Lazy.l("res://sim/systems/social.gd")
	var Raids = Lazy.l("res://sim/systems/raids.gd")
	for s in world.structures:
		if not s.has("poisoned"):
			continue
		var p: Dictionary = s.poisoned
		if world.time > int(p.get("until", 0)):   # (two day's turns for two days)
			s.erase("poisoned")
			continue
		var place := String(world.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))
		if place == "":
			continue
		var struck := []
		for m in Raids.members(world, place):
			if m.alive and not Disease.has(m, DISEASE) and world.rng.randf() < CATCH_CHANCE:
				Disease.fall_ill(world, defs, m, DISEASE)
				struck.append(m.id)
		if struck.is_empty() or int(p.get("found", 0)) > 0:
			continue
		p["found"] = 1
		var poisoner = world.entities.get(int(p.get("by", -1)))
		var suspected: bool = int(p.get("seen", 0)) == 0 and int(p.get("about", 0)) > 0 and poisoner != null and poisoner.alive
		if suspected:
			for m in Raids.members(world, place):
				if m.id != poisoner.id:
					Social.shift(world, m.id, poisoner.id, -SUSPECT_ANGER)
		world.record("poison_found", struck + ([poisoner.id] if suspected else []), {"place": place, "structure": String(s.type), "suspected": suspected, "by": poisoner.id if suspected else -1}, true)


# --- a vial kept (villagers) --------------------------------------------------------------------

## Someone who knows the lore and could brew a vial now from what they and their home have,
## and has none: the process, else "".
static func brew_job(world, defs, e) -> String:
	if not knows(e) or Inventory.count(e.inventory, ITEM) > 0:
		return ""
	var d: Dictionary = defs.get_def("processes", BREW)
	if d.is_empty() or float(e.skills.get("medicine", 0.0)) < float(d.get("requires", NONE).get("skill_level", 0.0)):
		return ""
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	var stock: Array = Places.stock(world, defs, Places.area(world, home)) if home != "" and not Places.is_group_home(home) else []
	if Inventory.count(stock, ITEM) > 0:
		return ""
	for inp in d.inputs:
		if Inventory.count(e.inventory, inp.item) + Inventory.count(stock, inp.item) < int(inp.qty):
			return ""
	return BREW
