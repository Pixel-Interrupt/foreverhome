extends RefCounted
## Remedies (0.46; playtest: "potion crafting using the Medicine skill, otherwise having Medicine
## is only useful on rare occasions"; "Basic potion can be water and berries. Egg water and
## berries. Then add more stuff."). Brewed at a fire by someone taught medicine (processes in
## data/processes/medicine.json), from what is gathered: berries and water, an egg, woundwort
## from the meadows, and the rare berries some bushes bear now and then (Work.finds). What a
## dose does is data, the item's `remedy` block (schema; vocab REMEDY_USES):
##
##  - **sickness** (`breaks`, `pulls_through`, `days`): while it works, a sickness at its height
##    breaks more often (x Disease.break_chance) and someone sinking is likelier to pull through
##    (x the day's survive chance). A healer treating in time still ends it outright and needs
##    nothing: a remedy only shortens the odds, for those past the window or far from a healer.
##  - **wounds** (`treats_wounds`, `keeps`, `mends`): a fresh wound that heals on its own (a deep
##    cut) is treated outright; an injury not yet set keeps twice as long for a healer (`kept`
##    on the injury); each day it works counts `mends` days more toward healing (`ai.salved`,
##    Buildings.mend_day). Never sets a bone: that is a healer's.
##  - **rest** (once in TONIC_HOURS), **mood** (a moodlet), **ends_break** (a bad spell ends).
##
## A good or fine dose (Quality: a remedy carries a grade, rolled from the brewer's Medicine)
## works GRADE_POTENCY better a grade. Anyone can give a dose (that is what a bottle is for);
## only someone taught medicine can brew one.
##
## State is whole numbers on `ai` (rule 7): `dose` {b, p (percent), until}, `salved` {x,
## until}, `tonic_at`; `kept` (1) on an injury.
##
## **Villagers** (NPC parity): `care` once a day (Disease.day, both tiers and the day step):
## someone of a household who is sick at a stage a remedy works on, hurt, or in a bad spell gets
## the best fitting dose the household has (stores, then packs), and with none, a housemate taught
## medicine brews one from what the household has and gives it (away from the player; in the
## bubble the AI does it in person: `job`, AI goal `remedy`). The player character in the bubble
## doses themself, as they ask for treatment themself (Disease._care).
##
## **0.89 (potions)**: remedies never spoil (no `spoilage` on them; an older save's spoil on a
## stack is set to 0 as it loads: Codec._stacks). A **healing draught** (`hp`) works only in a
## fight: anyone hurt below DRINK_BELOW of their HP who carries one drinks it as their round
## (`drink_in_fight`, from Combat._person_round: the player as anyone, with no tap). A healer with
## a fitting **dose in hand** (`in_hand`) treats in a window IN_HAND_WINDOW wider, and a sickness
## so treated runs IN_HAND_QUICK of its stage (`quick` on the case); the dose is used. A household
## with nobody to brew keeps WINTER_DOSES back (`reserve`): it values remedies NO_HEALER_WANT x
## while short of them (`short_for_winter`, Trade._worth), and in autumn and winter sends a round
## for them (Rounds' "remedy" lack). Far traders carry a few (`far.trader.remedies`). People
## setting out with a band or on a trip take a draught as kit (`kit_up`: Sally.start, Raids), and
## villagers take one with their arms when danger is about (`draught_want`: Priorities' `arms`,
## the AI's arm, Tiers._arm_hour, the day step's `arm_day`), only from beyond the reserve. A
## carried draught is kept in the pack (`keep_back`), never put on the shelf.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const NONE := {}
const NO_LIST := []
const TONIC_HOURS := 12
const GRADE_POTENCY := 0.25      # a good dose works a quarter better, a fine one half
const NEAR := 1.5
const SELLS_AT := 5.0            # 1.7: the Medicine of one who brews to sell
const SCORE_DOSE := 0.45         # AI: a dose to give a sick housemate (above a chore, below a pressing need)
const SCORE_BREW := 0.37         # AI: a remedy to brew for one
const SCORE_STOCK := 0.28        # AI: one to brew for the household's shelf (below gathering food)
const SCORE_VIAL := 0.22         # AI: a vial of poison kept by someone who knows how (above a life's aim)
const STOCK_DOSES := 3           # doses a household with a brewer keeps at home
const SALE_DOSES := 9             # 1.7 (medicine_for_sale): ...and this many more to sell, where a healer wants to (`shelf_want`)
const DRINK_BELOW := 0.5         # 0.89: a fighter under this share of their HP drinks a healing draught (the round)
const IN_HAND_WINDOW := 1.5      # 0.89: treating with a fitting dose in hand: the window this much wider
const IN_HAND_QUICK := 0.5       # 0.89: ...and a sickness so treated lasts this share of its stage
const WINTER_DOSES := 3          # 0.89: what a household with nobody to brew keeps back for winter
const NO_HEALER_WANT := 2.0      # 0.89: x a remedy's worth to such a household while it is short of them
const DANGER_DRAUGHTS := 2       # 0.89: healing draughts a brewer keeps at home beyond the shelf while danger is about
const KNOW_MARK := "know089"     # 0.89: homestead entity ai: an older world's salve-makers know the draught
const DRAUGHT_RECIPE := "brew_healing_draught"
const SALVE_RECIPE := "make_wound_salve"


static func spec(defs, item: String) -> Dictionary:
	return defs.get_def("items", item).get("remedy", NONE)


static func is_remedy(defs, item: String) -> bool:
	if not is_same(_remedy_of[0], defs):   # 0.49 (speed): by the definitions, once (asked for every stack in every store at home, every think)
		var items := {}
		for id in defs.ids("items"):
			if not spec(defs, String(id)).is_empty():
				items[String(id)] = true
		_remedy_of = [defs, items]
	return _remedy_of[1].has(item)

static var _remedy_of := [null, {}]


static func potency(q: int) -> float:
	return 1.0 + GRADE_POTENCY * maxi(0, q)


## The remedies, strongest first (by their worth in trade: the data's own ranking), those for a
## body's ills (sickness, wounds, poison) before those for the spirits: a sick housemate low in
## mood is given the fever draught, not the calming one.
static var _ranked_defs = null
static var _ranked := []

static func ranked(defs) -> Array:
	if _ranked_defs != defs:
		var out := []
		for id in defs.listed("items"):
			if is_remedy(defs, String(id)):
				out.append(String(id))
		var mv: Dictionary = defs.config.trade.get("material_value", NONE)
		var spirits := {}
		for id in out:
			var s := spec(defs, id)
			spirits[id] = (s.has("mood") or s.get("ends_break", false)) and not (s.has("breaks") or s.has("cures") or s.has("mends") or s.get("treats_wounds", false))
		out.sort_custom(func(a, b):
			if spirits[a] != spirits[b]:
				return not spirits[a]
			if float(mv.get(a, 0.0)) != float(mv.get(b, 0.0)):
				return float(mv.get(a, 0.0)) > float(mv.get(b, 0.0))
			return a < b)
		_ranked = out
		_ranked_defs = defs
	return _ranked


## The process that brews a remedy ("" if none).
static var _brews_defs = null
static var _brews := {}

static func brew_process(defs, item: String) -> String:
	if _brews_defs != defs:
		_brews = {}
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			for o in d.get("outputs", NO_LIST):
				if is_remedy(defs, String(o.item)) and not _brews.has(String(o.item)):
					_brews[String(o.item)] = String(pid)
		_brews_defs = defs
	return String(_brews.get(item, ""))


# --- what a dose would do ------------------------------------------------------------------

## A case a sickness remedy works on: untreated, at a stage that can break (with `breaks`) or
## that kills (with `pulls_through`).
static func _sick_now(defs, e, s: Dictionary) -> bool:
	for c in e.conditions:
		if c.get("treated", false):
			continue
		var fx: Dictionary = Lazy.l("res://sim/systems/disease.gd").stage_def(defs, c).get("effects", NONE)
		if (s.has("breaks") and float(fx.get("breaks_per_day", 0.0)) > 0.0) or (s.has("pulls_through") and float(fx.get("kills_after_days", 0.0)) > 0.0):
			return true
	return false


## 0.99 (health_which_remedy; the designer: "TELL ME WHICH REMEDY HELPS ME"): the remedies that help a
## sickness `c`, strongest first, each [item, the first stage index from the one it is at where a dose
## works] (-1: past every such stage). Read from the data as `refusal` reads it: a cure by name; else
## `breaks` at a stage that can break, `pulls_through` at one that kills.
static func for_condition(defs, c: Dictionary) -> Array:
	var stages: Array = defs.get_def("diseases", String(c.id)).stages
	var out := []
	for id in ranked(defs):
		var s := spec(defs, id)
		if s.has("cures"):
			if String(c.id) in s.cures:
				out.append([id, int(c.stage)])
			continue
		if not (s.has("breaks") or s.has("pulls_through")):
			continue
		var from := -1
		var ever := false
		for i in stages.size():
			var fx: Dictionary = stages[i].get("effects", NONE)
			if (s.has("breaks") and float(fx.get("breaks_per_day", 0.0)) > 0.0) or (s.has("pulls_through") and float(fx.get("kills_after_days", 0.0)) > 0.0):
				ever = true
				if from < 0 and i >= int(c.stage):
					from = i
		if ever:
			out.append([id, from])
	return out


static func _heals_alone(defs, inj: Dictionary) -> bool:
	return float(defs.get_def("injuries", String(inj.id)).get("heals_after_days", 0.0)) > 0.0


## "" when a dose of `item` would do something for `e` now, else why not (the screen's words).
static func refusal(world, defs, e, item: String) -> String:
	var s := spec(defs, item)
	if s.is_empty():
		return "That isn't a remedy."
	if not e.alive:
		return "%s is dead." % e.name
	var why := ""
	if s.has("breaks") or s.has("pulls_through"):
		var untreated: Array = e.conditions.filter(func(c): return not c.get("treated", false))
		if e.conditions.is_empty():
			why = "%s isn't sick." % e.name
		elif untreated.is_empty():
			why = "%s has been treated: it will pass." % e.name
		elif not _sick_now(defs, e, s):
			why = "Not yet: it works once the sickness is at its height."
		elif world.time < int(e.ai.get("dose", NONE).get("until", 0)) and int(e.ai.dose.get("b", 100)) >= roundi(100.0 * float(s.get("breaks", 1.0))):
			why = "%s is still dosed with something as strong." % e.name
		else:
			return ""
	if s.get("treats_wounds", false) or s.get("keeps", false) or s.has("mends"):
		var fresh: Array = Lazy.l("res://sim/systems/injuries.gd").treatable(world, defs, e)
		if s.get("treats_wounds", false) and fresh.any(func(inj): return _heals_alone(defs, inj)):
			return ""
		if s.get("keeps", false) and fresh.any(func(inj): return int(inj.get("kept", 0)) == 0):
			return ""
		if s.has("mends") and world.time >= int(e.ai.get("salved", NONE).get("until", 0)) and e.injuries.any(func(inj): return _heals_alone(defs, inj)):
			return ""
		if why == "":
			why = ("%s has no wound it would help." % e.name) if e.injuries.is_empty() else ("It would do nothing more for %s's injuries now." % e.name)
	if s.has("cures"):
		if e.conditions.any(func(c): return String(c.id) in s.cures):
			return ""
		if why == "":
			why = "%s has nothing it would purge." % e.name
	if s.has("rest"):
		var rest := _rest_need(defs)
		if rest != "" and float(e.needs.get(rest, 100.0)) <= 100.0 - float(s.rest) * 0.5 and world.time >= int(e.ai.get("tonic_at", -TONIC_HOURS * Clock.HOUR)) + TONIC_HOURS * Clock.HOUR:
			return ""
	if s.has("mood") or s.get("ends_break", false):
		if e.in_break or Lazy.l("res://sim/systems/needs.gd").mood(defs, e) < 60.0:
			return ""
		if why == "":
			why = "%s is in good enough spirits." % e.name
	if s.has("hp"):   # 0.89: a healing draught is for a fight
		if e.combat.is_empty():
			if why == "":
				why = "Keep it for a fight: rest mends the rest."
		elif int(e.hp) >= int(e.hp_max):
			if why == "":
				why = "%s isn't hurt." % e.name
		else:
			return ""
	return why if why != "" else "It would do nothing for %s now." % e.name


static var _rest_defs = null
static var _rest_id := ""

static func _rest_need(defs) -> String:
	if _rest_defs != defs:
		_rest_id = ""
		for id in defs.ids("needs"):
			if String(defs.get_def("needs", id).change.driver) == "awake":
				_rest_id = String(id)
				break
		_rest_defs = defs
	return _rest_id


# --- giving one ------------------------------------------------------------------------------

## `giver` gives `e` (themself, or someone beside them) a dose of `item` from their pack: the
## best grade first. "" when done, else why not.
static func give(world, defs, giver, e, item: String) -> String:
	if e == null or e.kind != "person":
		return "Give it to whom?"
	var s := spec(defs, item)
	if s.is_empty():
		return "That isn't a remedy."
	if Inventory.count(giver.inventory, item) <= 0:
		return "%s has no %s." % [giver.name, String(defs.get_def("items", item).label).to_lower()]
	if e != giver and (giver.pos == null or e.pos == null or (giver.pos - e.pos).length() > NEAR):
		return "Go up to %s first." % e.name
	if String(s.use) == "drink" and e != giver and e.action != null and e.action.type == "sleep":
		return "%s is asleep." % e.name
	var why := refusal(world, defs, e, item)
	if why != "":
		return why
	var got := Inventory.take(giver.inventory, item, 1, Inventory.BEST)
	world.ledger_change(item, -int(got.qty))
	apply(world, defs, e, item, int(got.parts[0][0]) if not got.parts.is_empty() else 0, giver)
	return ""


## What one dose (of grade `q`) does for `e`; `giver` is recorded. The ledger is the caller's.
static func apply(world, defs, e, item: String, q: int, giver) -> void:
	var s := spec(defs, item)
	var pot := potency(q)
	var did := PackedStringArray()
	if s.has("breaks") or s.has("pulls_through"):
		var b := roundi(100.0 * (1.0 + (float(s.get("breaks", 1.0)) - 1.0) * pot))
		var p := roundi(100.0 * (1.0 + (float(s.get("pulls_through", 1.0)) - 1.0) * pot))
		var until: int = world.time + int(float(s.get("days", 1.0)) * Clock.DAY)
		var was: Dictionary = e.ai.get("dose", NONE)
		if world.time < int(was.get("until", 0)):
			b = maxi(b, int(was.get("b", 100)))
			p = maxi(p, int(was.get("p", 100)))
			until = maxi(until, int(was.until))
		e.ai["dose"] = {"b": b, "p": p, "until": until}
		did.append("sickness")
	for c in e.conditions.duplicate():   # a charcoal draught purges a poison outright
		if String(c.id) in s.get("cures", NO_LIST):
			e.conditions.erase(c)
			world.record("recovered", [e.id], {"disease": String(c.id), "cured": item}, e.id == world.pc)
			did.append("cured")
	var Injuries = Lazy.l("res://sim/systems/injuries.gd")
	if s.get("treats_wounds", false) or s.get("keeps", false):
		for inj in Injuries.treatable(world, defs, e):
			if s.get("treats_wounds", false) and _heals_alone(defs, inj):
				e.injuries.erase(inj)
				world.record("treated", [e.id, giver.id if giver != null else e.id], {"injury": String(inj.id), "by": giver.id if giver != null else e.id, "remedy": item}, e.id == world.pc)
				did.append("treated")
			elif s.get("keeps", false):
				inj["kept"] = 1
				did.append("kept")
	if s.has("mends"):
		e.ai["salved"] = {"x": maxi(1, roundi(float(s.mends) * pot)), "until": world.time + int(float(s.get("days", 1.0)) * Clock.DAY)}
		did.append("mending")
	if s.has("rest"):
		var rest := _rest_need(defs)
		if rest != "":
			e.needs[rest] = minf(100.0, float(e.needs[rest]) + float(s.rest) * pot)
			e.ai["tonic_at"] = world.time
			did.append("rest")
	if s.has("mood"):
		Lazy.l("res://sim/systems/social.gd").add_moodlet(world, e, float(s.mood) * pot, float(s.get("mood_hours", 6.0)), String(defs.get_def("items", item).label).to_lower())
		did.append("mood")
	if s.has("hp"):   # 0.89: a healing draught, at once
		e.hp = mini(int(e.hp_max), int(e.hp) + maxi(1, roundi(float(s.hp) * pot)))
		did.append("hp")
	if s.get("ends_break", false) and e.in_break:
		e.in_break = false
		world.record("break_ended", [e.id], {"hours": float(world.time - int(e.break_state.get("since", world.time))) / Clock.HOUR, "calmed": item})
		e.break_state = {}
	world.record("dosed", [e.id, giver.id if giver != null else e.id], {"item": item, "q": q, "by": giver.id if giver != null else e.id},
			e.id == world.pc or (giver != null and giver.id == world.pc))


# --- read by sickness and healing --------------------------------------------------------------

## x the day's chance a sickness at its height breaks (Disease.break_chance).
static func break_mult(world, e) -> float:
	var d: Dictionary = e.ai.get("dose", NONE)
	if d.is_empty() or world.time >= int(d.until):
		return 1.0
	return float(d.get("b", 100)) / 100.0


## x the day's chance of pulling through a deadly stage (Disease._advance).
static func pull_mult(world, e) -> float:
	var d: Dictionary = e.ai.get("dose", NONE)
	if d.is_empty() or world.time >= int(d.until):
		return 1.0
	return float(d.get("p", 100)) / 100.0


## Days more toward a wound healing on its own today (Buildings.mend_day).
static func mend_extra(world, e) -> int:
	var s: Dictionary = e.ai.get("salved", NONE)
	if s.is_empty():
		return 0
	if world.time >= int(s.until) + Clock.DAY:   # (the day's turn after it wore off still counts the last day)
		e.ai.erase("salved")
		return 0
	return int(s.get("x", 1))


## x an injury's treatment window: a poultice or salve keeps it twice as long.
static func window_mult(inj: Dictionary) -> float:
	return 2.0 if int(inj.get("kept", 0)) > 0 else 1.0


## Forgets a dose that has worn off (the day's turn): keeps `ai` small.
static func forget(world, e) -> void:
	if e.ai.has("dose") and world.time >= int(e.ai.dose.get("until", 0)):
		e.ai.erase("dose")
	if e.ai.has("salved") and (e.injuries.is_empty() or world.time >= int(e.ai.salved.get("until", 0)) + Clock.DAY):
		e.ai.erase("salved")


# --- villagers -------------------------------------------------------------------------------

## Whether `e` might want any remedy now (cheap: asked of everyone once a day).
static func _ailing(e) -> bool:
	return not e.conditions.is_empty() or not e.injuries.is_empty() or e.in_break


## The household of a home: [members], in the world's order.
static func _household(world, home: String) -> Array:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var out := []
	for o in Places.members(world, home):   # 0.49: the living of the home, in id order (Places.members)
		if o.kind == "person" and o.alive:
			out.append(o)
	return out


## Where a household keeps a remedy: [[stacks, holder or null], ...]: the stores at home, then
## the patient's own pack, then the rest of the household's packs.
static func _sources(world, defs, home: String, members: Array, patient) -> Array:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var out := []
	if not Places.is_group_home(home):
		for s in Places.stores(world, defs, Places.area(world, home)):
			out.append([s.storage, null])
	out.append([patient.inventory, patient])
	for m in members:
		if m != patient:
			out.append([m.inventory, m])
	return out


## Someone of the household taught medicine (the best), or null.
static func _healer(defs, members: Array):
	var best = null
	for m in members:
		if Lazy.l("res://sim/systems/work.gd").knows_skill(defs, m, "medicine") and m.skills.has("medicine") and (best == null or float(m.skills.medicine) > float(best.skills.medicine)):
			best = m
	return best


## Once a day (Disease.day): every ailing person at a home gets the best dose that would help
## them from what the household has; with none, a housemate taught medicine and away from the
## player (or the years passing) brews one from the household's things and gives it.
static func care(world, defs, people: Array) -> void:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var households := {}
	for e in people:
		if e.alive:
			forget(world, e)
		if not e.alive or not _ailing(e):
			continue
		if e.id == world.pc and e.tier == 1 and not world.skipping:
			continue   # the player doses themself (as they ask for treatment themself)
		var home: String = Places.home_id(world, e)
		if home == "":
			continue
		if not households.has(home):
			households[home] = _household(world, home)
		var members: Array = households[home]
		if dose_from_home(world, defs, e, home, members):
			continue
		var h = _healer(defs, members)
		if h != null and (h.tier != 1 or world.skipping):
			if brew_for(world, defs, h, e, home):
				dose_from_home(world, defs, e, home, members)


## Gives `e` the best fitting dose the household has. Whether one was given.
static func dose_from_home(world, defs, e, home: String, members: Array) -> bool:
	for item in ranked(defs):
		if refusal(world, defs, e, item) != "":
			continue
		for src in _sources(world, defs, home, members, e):
			var stacks: Array = src[0]
			if Inventory.count(stacks, item) <= 0:
				continue
			var got := Inventory.take(stacks, item, 1, Inventory.BEST)
			world.ledger_change(item, -int(got.qty))
			var giver = src[1] if src[1] != null else _healer(defs, members)
			apply(world, defs, e, item, int(got.parts[0][0]) if not got.parts.is_empty() else 0, giver if giver != null else e)
			return true
	return false


## The remedy process `h` could brew for `e` (null: for the household's shelf) from the household's things (inputs in their pack
## or the stores at home), the best first: "" if none. A fire at home is the caller's to ask.
static func brew_pid(world, defs, h, e, home: String, kit := false) -> String:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	var stock: Array = Places.stock(world, defs, Places.area(world, home)) if not Places.is_group_home(home) else []
	for item in ranked(defs):
		var pid := brew_process(defs, item)
		if pid == "" or (e != null and refusal(world, defs, e, item) != "") or (e == null and spec(defs, item).has("cures")):   # (an antidote is brewed for the poisoned, not the shelf)
			continue
		if e == null and heals_hp(defs, item) != kit:   # 0.89: the shelf is for the sick; healing draughts are brewed as kit (`kit`), in danger
			continue
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", NONE)
		if not Work.knows_skill(defs, h, String(d.get("skill", ""))) or float(h.skills.get(String(d.get("skill", "")), 0.0)) < float(req.get("skill_level", 0.0)):
			continue
		if not Lazy.l("res://sim/systems/knowledge.gd").can_make(defs, h, pid):   # 0.68: a remedy they know how to brew
			continue
		if req.has("season") and not Clock.season(world.time, defs.config.calendar) in req.season:
			continue
		var ok := true
		for inp in d.inputs:
			if Inventory.count(h.inventory, inp.item) + Inventory.count(stock, inp.item) < int(inp.qty):
				ok = false
				break
		if ok:
			return pid
	return ""


## Away from the player: `h` brews one round of the best remedy for `e` (null: for the shelf) at home (a fire there),
## the inputs from their pack, then the stores; the doses into their pack. Whether they did.
static func brew_for(world, defs, h, e, home: String) -> bool:
	var Places = Lazy.l("res://sim/systems/places.gd")
	if Places.is_group_home(home) or Places.station_in(world, defs, Places.area(world, home), "fire") == null:
		return false
	return brew_round(world, defs, h, brew_pid(world, defs, h, e, home), home)


## One round of `pid` brewed by `h` away from the player: the inputs from their pack, then the
## stores at home; the outputs into their pack (ledgered, graded, the skill practised). Whether
## it was brewed (the inputs must all be to hand).
static func brew_round(world, defs, h, pid: String, home: String) -> bool:
	var Places = Lazy.l("res://sim/systems/places.gd")
	if pid == "" or Places.is_group_home(home):
		return false
	var Work = Lazy.l("res://sim/systems/work.gd")
	var Quality = Lazy.l("res://sim/systems/quality.gd")
	var d: Dictionary = defs.get_def("processes", pid)
	var stores: Array = Places.stores(world, defs, Places.area(world, home))
	for inp in d.inputs:
		var have := Inventory.count(h.inventory, inp.item)
		for s in stores:
			have += Inventory.count(s.storage, inp.item)
		if have < int(inp.qty):
			return false
	for inp in d.inputs:
		var short: int = int(inp.qty) - Inventory.count(h.inventory, inp.item)
		for s in stores:
			if short <= 0:
				break
			short -= int(Inventory.move(s.storage, h.inventory, inp.item, short).qty)
	var saved: String = Quality.spend_inputs(world, defs, h, d, h.inventory)
	var made := {}
	var grades := {}
	var mix := {}
	for o in d.outputs:
		var n: int = Work._yield(world, defs, h, d, int(o.qty))
		var q: int = Quality.add_made(world, defs, h, d, h.inventory, String(o.item), n, mix)
		if q > 0:
			grades[o.item] = q
		world.ledger_change(o.item, n)
		made[o.item] = n
	Work.grow_skill(defs, h, "medicine", float(d.labour_minutes) / 60.0)
	world.record("made", [h.id], Work.made_data(pid, made, grades, saved, mix))
	return true


## How many doses of remedies the household has at home (its stores, and `e`'s pack); 0.89: `kit`,
## only healing draughts, else everything but them (the shelf is for the sick).
static func stocked(world, defs, home: String, e = null, kit := false) -> int:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var n := 0
	var lists: Array = [] if Places.is_group_home(home) else Places.stores(world, defs, Places.area(world, home)).map(func(s): return s.storage)
	if e != null:
		lists.append(e.inventory)
	for stacks in lists:
		for st in stacks:
			if is_remedy(defs, String(st.item)) and heals_hp(defs, String(st.item)) == kit:
				n += int(st.qty)
	return n


## 1.7 (medicine_for_sale): the doses a household would have on its shelf: STOCK_DOSES of its own, and up to SALE_DOSES
## more for the sick of other villages, by how much its healer wants to heal, or be paid for it (Tend.want). None more
## while its people are hungry: what goes in a remedy can be eaten. Kept a day a home.
static var _shelf := {}
static var _shelf_world = null

static func shelf_want(world, defs, home: String) -> int:
	if not is_same(_shelf_world, world) or _shelf.size() > 256:
		_shelf = {}
		_shelf_world = world
	var k := "%s|%d" % [home, world.time / Clock.DAY]
	if not _shelf.has(k):
		var h = _healer(defs, Lazy.l("res://sim/systems/places.gd").members(world, home))
		var n := STOCK_DOSES
		if h != null and h.id != world.pc and float(h.skills.get("medicine", 0.0)) >= SELLS_AT and Lazy.l("res://sim/systems/undertakings.gd").fed(world, defs, home):
			n += roundi(SALE_DOSES * float(Lazy.l("res://sim/systems/tend.gd").want(world, defs, h)))
		_shelf[k] = n
	return int(_shelf[k])


## 0.89: the healing draught process `h` would brew for home while danger is about and fewer than
## DANGER_DRAUGHTS are at home ("" for none). The shelf comes first (the callers ask after it).
static func kit_pid(world, defs, h, home: String) -> String:
	if hp_items(defs).is_empty() or not danger(world, defs, home) or stocked(world, defs, home, h, true) >= DANGER_DRAUGHTS:
		return ""
	return brew_pid(world, defs, h, null, home, true)


## Someone who can brew: taught medicine and has some.
static func brewer(defs, e) -> bool:
	return e.skills.has("medicine") and Lazy.l("res://sim/systems/work.gd").knows_skill(defs, e, "medicine")


## AI goal `remedy` (both tiers): what `e` would do for a sick or hurt housemate, or for the
## household's shelf. {} or {kind "dose", item, patient} (carried), {kind "fetch", item, store,
## patient} (in a store at home), {kind "brew", pid, patient (-1: for the shelf)}. Never for the
## player character (their call). The patients are those of `e`'s tier (in the bubble they are
## gone to; away, all at once).
static func job(world, defs, e) -> Dictionary:
	if e.id == world.pc or e.in_break:
		return NONE
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return NONE
	var ailing := []
	for o in Places.members(world, home):   # 0.49: the living of the home, in id order (Places.members)
		if o.kind == "person" and o.alive and o.tier == e.tier and o.id != world.pc and _ailing(o):
			ailing.append(o)
	var stores: Array = Places.stores(world, defs, Places.area(world, home))
	for p in ailing:
		for item in ranked(defs):
			if refusal(world, defs, p, item) != "":
				continue
			if Inventory.count(e.inventory, item) > 0:
				return {"kind": "dose", "item": item, "patient": p.id}
			for s in stores:
				if Inventory.count(s.storage, item) > 0:
					return {"kind": "fetch", "item": item, "store": s.id, "patient": p.id}
	if not brewer(defs, e) or Places.station_in(world, defs, Places.area(world, home), "fire") == null:
		return NONE
	for p in ailing:
		if p.injuries.is_empty() and not _sick_now(defs, p, {"breaks": 1, "pulls_through": 1}) and not p.in_break:
			continue   # (early in a sickness: nothing to brew for yet)
		var pid := brew_pid(world, defs, e, p, home)
		if pid != "":
			return {"kind": "brew", "pid": pid, "patient": p.id}
	var spid := brew_pid(world, defs, e, null, home) if stocked(world, defs, home, e) < shelf_want(world, defs, home) else ""
	if spid == "":
		spid = kit_pid(world, defs, e, home)   # 0.89: in danger, a draught or two to carry
	if spid != "":
		return {"kind": "brew", "pid": spid, "patient": -1}
	var ppid: String = Lazy.l("res://sim/systems/poison.gd").brew_job(world, defs, e)   # someone who knows poisons keeps a vial
	if ppid != "":
		return {"kind": "brew", "pid": ppid, "patient": -1, "vial": true}
	return NONE


## The hourly tier's arm for `remedy`: done at once (no walking).
static func act_away(world, defs, e, j: Dictionary) -> void:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	var p = world.entities.get(int(j.get("patient", -1)))
	match String(j.get("kind", "")):
		"dose":
			if p != null and p.alive and Inventory.count(e.inventory, String(j.item)) > 0 and refusal(world, defs, p, String(j.item)) == "":
				var got := Inventory.take(e.inventory, String(j.item), 1, Inventory.BEST)
				world.ledger_change(String(j.item), -int(got.qty))
				apply(world, defs, p, String(j.item), int(got.parts[0][0]) if not got.parts.is_empty() else 0, e)
		"fetch":
			for s in world.structures:
				if int(s.id) == int(j.get("store", -1)) and Inventory.count(s.storage, String(j.item)) > 0 and p != null and p.alive and refusal(world, defs, p, String(j.item)) == "":
					var got := Inventory.take(s.storage, String(j.item), 1, Inventory.BEST)
					world.ledger_change(String(j.item), -int(got.qty))
					apply(world, defs, p, String(j.item), int(got.parts[0][0]) if not got.parts.is_empty() else 0, e)
		"brew":
			if Places.station_in(world, defs, Places.area(world, home), "fire") != null and brew_round(world, defs, e, String(j.pid), home) and (p == null or not p.alive):
				_shelve(world, defs, e, home)


## Doses brewed for the shelf go into a store at home.
static func _shelve(world, defs, e, home: String) -> void:
	var Places = Lazy.l("res://sim/systems/places.gd")
	for st in e.inventory.duplicate():
		if is_remedy(defs, String(st.item)):
			var into = Places.store_for(world, defs, e, Places.area(world, home), String(st.item))
			var n := keep_back(defs, String(st.item), int(st.qty))   # 0.89: one healing draught stays in the brewer's pack
			if into != null and n > 0:
				Inventory.move(e.inventory, into.storage, String(st.item), n)


## The day step (Chronicle._settlement_day): with fewer than STOCK_DOSES at home, the household's
## best brewer brews a round for the shelf.
static func stock_day(world, defs, place: Dictionary, members: Array) -> void:
	var h = _healer(defs, members)
	if h == null or h.id == world.pc:
		return
	var home := String(place.id)
	var pid := brew_pid(world, defs, h, null, home) if stocked(world, defs, home, h) < shelf_want(world, defs, home) else ""
	if pid == "":
		pid = kit_pid(world, defs, h, home)   # 0.89: in danger, a draught or two to carry
	if pid == "":
		return
	var Places = Lazy.l("res://sim/systems/places.gd")
	if Places.station_in(world, defs, Places.area(world, home), "fire") != null and brew_round(world, defs, h, pid, home):
		_shelve(world, defs, h, home)


## The day step: someone who knows poisons keeps a vial brewed, when the deathcaps are at hand.
static func vial_day(world, defs, place: Dictionary, members: Array) -> void:
	var Poison = Lazy.l("res://sim/systems/poison.gd")
	var Places = Lazy.l("res://sim/systems/places.gd")
	for m in members:
		if m.id != world.pc and Poison.knows(m) and Poison.brew_job(world, defs, m) != "" and Places.station_in(world, defs, place.area, "fire") != null:
			brew_round(world, defs, m, Poison.BREW, String(place.id))


# --- 0.89: potions ----------------------------------------------------------------------------

## The remedies that give HP back (a healing draught), strongest first.
static var _hp_defs = null
static var _hp := []

static func hp_items(defs) -> Array:
	if _hp_defs != defs:
		_hp = ranked(defs).filter(func(it): return spec(defs, it).has("hp"))
		_hp_defs = defs
	return _hp


static func heals_hp(defs, item: String) -> bool:
	return spec(defs, item).has("hp")


## A fighter's round (Combat._person_round, before anything else they would do: the player as
## anyone, with no tap): hurt below DRINK_BELOW of their HP and carrying a healing draught, they
## drink the best grade of the best kind. Whether that was the round. Cheap: one compare for the
## unhurt; no world.rng.
static func drink_in_fight(world, defs, e) -> bool:
	if e.kind != "person" or not e.alive or float(e.hp) >= float(e.hp_max) * DRINK_BELOW:
		return false
	for item in hp_items(defs):
		if Inventory.count(e.inventory, item) <= 0:
			continue
		var got := Inventory.take(e.inventory, item, 1, Inventory.BEST)
		world.ledger_change(item, -int(got.qty))
		apply(world, defs, e, item, int(got.parts[0][0]) if not got.parts.is_empty() else 0, e)
		return true
	return false


## A remedy fit to go with a treatment: for a sickness (`sick`) one that helps a sickness break or
## someone pull through; for an injury one that treats, keeps or mends a wound.
static func fits(defs, item: String, sick: bool) -> bool:
	var s := spec(defs, item)
	if sick:
		return s.has("breaks") or s.has("pulls_through")
	return s.get("treats_wounds", false) or s.get("keeps", false) or s.has("mends")


## A dose in hand for `healer` treating (`sick`: a sickness, else an injury): [stacks, item], the
## humblest that fits first (a cordial before a fever draught), from their pack; `from_home` (the
## household's care away from the player, a call answered off the map) also the stores at home.
## [] for none.
static func in_hand(world, defs, healer, sick: bool, from_home := false) -> Array:
	if healer == null:
		return NO_LIST
	var r: Array = ranked(defs)
	var lists: Array = [healer.inventory]
	if from_home:
		var Places = Lazy.l("res://sim/systems/places.gd")
		var home: String = Places.home_id(world, healer)
		if home != "" and not Places.is_group_home(home):
			for st in Places.stores(world, defs, Places.area(world, home)):
				lists.append(st.storage)
	for stacks in lists:
		var i := r.size() - 1
		while i >= 0:
			var item := String(r[i])
			if fits(defs, item, sick) and Inventory.count(stacks, item) > 0:
				return [stacks, item]
			i -= 1
	return NO_LIST


## The dose `in_hand` found, used up with the treatment (the ledger's).
static func use_in_hand(world, hand: Array) -> void:
	if hand.is_empty():
		return
	var got := Inventory.take(hand[0], String(hand[1]), 1)
	world.ledger_change(String(hand[1]), -int(got.qty))


## Whether anyone of the household at `home` can brew (taught medicine).
static func has_brewer(world, defs, home: String) -> bool:
	for m in Lazy.l("res://sim/systems/places.gd").members(world, home):
		if m.kind == "person" and m.alive and brewer(defs, m):
			return true
	return false


## What a household keeps back for winter: WINTER_DOSES with nobody to brew, none with a brewer
## (they brew again).
static func reserve(world, defs, home: String) -> int:
	return 0 if has_brewer(world, defs, home) else WINTER_DOSES


## How many remedies for the sick and hurt in `stacks` (the winter reserve's count): a healing
## draught is a fight's kit, not care, so it is never counted toward the reserve (designer's call,
## 2026-12-14: the reserve is what cures).
static func doses_in(defs, stacks: Array) -> int:
	var n := 0
	for st in stacks:
		if is_remedy(defs, String(st.item)) and not heals_hp(defs, String(st.item)):
			n += int(st.qty)
	return n


## Doses a village (`pid`, its stores `stacks`) is short of what it keeps back for winter: 0 with a
## brewer at home.
static func winter_short(world, defs, pid: String, stacks: Array) -> int:
	if has_brewer(world, defs, pid):
		return 0
	return maxi(0, WINTER_DOSES - doses_in(defs, stacks))


## Whether `e`'s household (a village's) has nobody to brew and fewer than WINTER_DOSES at home:
## remedies are worth NO_HEALER_WANT x to them (Trade._worth). Kept a game hour per home.
static var _short := {}
static var _short_world = null

static func short_for_winter(world, defs, e) -> bool:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return false
	var hour: int = world.time / Clock.HOUR
	if not is_same(_short_world, world) or _short.size() > 256:
		_short = {}
		_short_world = world
	var k := "%s|%d" % [home, hour]
	if not _short.has(k):
		_short[k] = winter_short(world, defs, home, Places.stock(world, defs, Places.area(world, home))) > 0
	return bool(_short[k])


## 0.89 (arming): the healing draught `e` would take from home (`stacks`, its stores) with their
## arms: a villager (not the player) carrying none, a draught in the stores at home (draughts are
## kit: the winter reserve is the remedies that cure, `doses_in`). "" for none.
static func draught_want(world, defs, e, stacks: Array) -> String:
	if e.kind != "person" or not e.alive or e.id == world.pc:
		return ""
	var item := ""
	for it in hp_items(defs):
		if Inventory.count(e.inventory, it) > 0:
			return ""
		if item == "" and Inventory.count(stacks, it) > 0:
			item = it
	if item == "":
		return ""
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return ""
	return item   # (draughts are kit, never the winter reserve: `doses_in`)


## Takes the draught `draught_want` names from the stores at home (at once: the hourly tier, the day
## step, arming as a fight starts, setting out). Whether one was taken.
static func take_draught(world, defs, e, area: Rect2i) -> bool:
	if area.size == Vector2i.ZERO:
		return false
	var Places = Lazy.l("res://sim/systems/places.gd")
	var item := draught_want(world, defs, e, Places.stock(world, defs, area))
	return item != "" and Places.fetch_at(world, defs, area, item, 1, e.inventory, null, Inventory.BEST) > 0


## Danger about a home, as the day step reads it: wolves this season or the next, or a band
## expected (Priorities' arms want reads the same, and word of trouble near, live).
static func danger(world, defs, home: String) -> bool:
	var P = Lazy.l("res://sim/systems/priorities.gd")
	var season := Clock.season(world.time, defs.config.calendar)
	return P._wolf_season(defs, season) or P._wolf_season(defs, P._next_season(defs.config.calendar, season)) \
			or Lazy.l("res://sim/systems/strike.gd").expected(world, home)


## The day step's arming (Chronicle._member_day, tier 3's too): in danger, a draught from home.
static func arm_day(world, defs, e) -> void:
	if e.id == world.pc or hp_items(defs).is_empty():
		return
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or not danger(world, defs, home):
		return
	take_draught(world, defs, e, Places.area(world, home))


## Setting out with a band or on a trip (Sally.start, Raids): each villager at home takes a draught
## as kit (by `draught_want`'s rule), and the first of them a salve or poultice for the band's hurts
## when the stores hold one beyond the household's reserve and they carry none.
static func kit_up(world, defs, people: Array) -> void:
	if hp_items(defs).is_empty() and ranked(defs).is_empty():
		return
	var Places = Lazy.l("res://sim/systems/places.gd")
	var salved := false
	for e in people:
		if e == null or not e.alive or e.kind != "person" or e.id == world.pc or not world.arena.is_empty():
			continue
		var home: String = Places.home_id(world, e)
		if home == "" or Places.is_group_home(home):
			continue
		var area: Rect2i = Places.area(world, home)
		if e.pos != null and e.tier == 1 and not Places.on_outskirts(world, area, e.pos):
			continue   # (in the player's sight: only from home)
		take_draught(world, defs, e, area)
		if salved:
			continue
		salved = true
		var stock: Array = Places.stock(world, defs, area)
		if doses_in(defs, stock) <= reserve(world, defs, home):
			continue
		for item in ranked(defs):
			if fits(defs, item, false) and Inventory.count(e.inventory, item) > 0:
				break
			if fits(defs, item, false) and Inventory.count(stock, item) > 0:
				Places.fetch_at(world, defs, area, item, 1, e.inventory, null, Inventory.BEST)
				break


## Of `n` of `item` someone carries, how many go on the shelf: one healing draught stays in the pack.
static func keep_back(defs, item: String, n: int) -> int:
	return maxi(0, n - 1) if heals_hp(defs, item) else n


## Whether `e` carries remedies for the shelf (beyond the draught they keep).
static func to_shelf(defs, e) -> bool:
	for st in e.inventory:   # (stack by stack, as the putting away goes: AI._to_put_away, Tiers._deposit)
		if is_remedy(defs, String(st.item)) and Lazy.l("res://sim/systems/belt.gd").keep_back(defs, e, String(st.item), keep_back(defs, String(st.item), int(st.qty))) > 0:   # (0.92: and the belt's)
			return true
	return false


## An older world (once, `know089` on the homestead entity): whoever knows the salve knows the
## draught (the same herbs, the same hands). A world founded now is marked (`mark_new`).
static func on_load(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or int(home.ai.get(KNOW_MARK, 0)) > 0 or not defs.has("processes", DRAUGHT_RECIPE):
		return
	home.ai[KNOW_MARK] = 1
	var K = Lazy.l("res://sim/systems/knowledge.gd")
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and K.can_make(defs, e, SALVE_RECIPE):
			K._add(e, K.PROCESS + DRAUGHT_RECIPE)


static func mark_new(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai[KNOW_MARK] = 1
