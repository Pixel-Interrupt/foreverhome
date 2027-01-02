extends RefCounted
## Lasting injuries (design 4.8): a critical hit (damage past HP, into Strength) can leave a
## named condition from data/injuries. Each has effects (a capacity or walking multiplier,
## a shorter reach for ranged weapons, an attribute change), a window in which someone with
## Medicine can treat it away, and for some a number of days after which it heals on its
## own. Untreated past its window and with no healing time, it lasts for life.
##
## Injuries live on the entity: [{id, since, treated}]. Effects are never written into the
## attributes themselves (Combat.attr adds them when asked), so removing one is just
## removing it.
##
## magic2: a healer who knits an injury that has set (Magic, effect "knit") bears that same
## hurt for a while: `ai.sympathy` = {injury, since, until, for}. Its effects count with the
## injuries' own (`_mult`, `attr_delta`) until it eases (`sympathy_tick`). It is on `ai`, not
## in `injuries`, so it is never treated, knitted, or taken for the real thing.

const Clock := preload("res://sim/core/clock.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const BUILDINGS := "res://sim/systems/buildings.gd"   # 0.99.1 (Buildings.most)

const NONE := {}


## Gives `e` the injury; "" if it did, or why not (unknown, or already has it).
static func inflict(world, defs, e, injury_id: String) -> String:
	if not defs.has("injuries", injury_id):
		return "unknown injury \"%s\"" % injury_id
	if has(e, injury_id):
		return "%s already has a %s" % [e.name, defs.get_def("injuries", injury_id).label.to_lower()]
	e.injuries.append({"id": injury_id, "since": world.time, "treated": false})
	world.record("injured", [e.id], {"injury": injury_id}, e.id == world.pc)
	return ""


static func has(e, injury_id: String) -> bool:
	for inj in e.injuries:
		if inj.id == injury_id:
			return true
	return false


## An injury `e` doesn't have yet, drawn from the world's RNG, or "" if they have them all.
static func random_new(world, defs, e) -> String:
	var choices := []
	for id in defs.ids("injuries"):
		if not has(e, id):
			choices.append(id)
	if choices.is_empty():
		return ""
	return choices[world.rng.randi_range(0, choices.size() - 1)]


## The injuries of `e` a healer could still do something about: untreated, treatable at
## all (treat_within_hours > 0), and within their window.
static func treatable(world, defs, e) -> Array:
	var out := []
	for inj in e.injuries:
		var d: Dictionary = defs.get_def("injuries", inj.id)
		# (0.99.1, the phone at Ithevael: a set limp, treated long ago, still asked whether an infirmary
		# was beside them (~0.2 ms, every villager's think twice over): the cheap tests first, the same answer)
		if inj.treated or float(d.treat_within_hours) <= 0.0:
			continue
		var kept_mult := 2.0 if int(inj.get("kept", 0)) > 0 else 1.0
		if world.time - int(inj.since) > int(float(d.treat_within_hours) * maxf(1.0, Lazy.l(BUILDINGS).most(defs, "treat_window")) * kept_mult * Clock.HOUR):
			continue   # (past even an infirmary's window: set, whatever is beside them)
		var window: float = d.treat_within_hours * Disease.treat_mult(world, defs, e) * (2.0 if int(inj.get("kept", 0)) > 0 else 1.0)   # 0.40: an infirmary; 0.46: a poultice or salve keeps it (systems/remedies.gd)
		if window <= 0.0:
			continue
		if world.time - int(inj.since) <= int(window * Clock.HOUR):
			out.append(inj)
	return out


## 1.7 (healers_go_to): those of `treatable` that `healer` has the skill for (a broken bone takes Medicine 5).
static func treatable_by(world, defs, healer, e) -> Array:
	return treatable(world, defs, e).filter(func(inj): return Disease.skilled(healer, defs.get_def("injuries", inj.id)))


## `healer` treats `e`'s injuries: needs Medicine at 1 or more and to be next to them.
## Every injury still inside its window is removed; one past it has set, and stays ("too
## late"). "" when at least one was treated, else why nothing could be done. Treatment is
## instant in this slice (like eating), and counts as an hour's practice of Medicine.
static func treat(world, defs, healer, e, away := false) -> String:
	if not healer.alive:
		return "%s is dead." % healer.name
	if healer.skills.get("medicine", 0.0) < 1.0:
		return "%s doesn't know medicine." % healer.name
	if healer != e and not away and (healer.pos == null or e.pos == null or (healer.pos - e.pos).length() > 1.5):   # (0.50: `away`, a call made off the map: systems/asks.gd)
		return "Go up to %s first." % e.name
	# 0.91.1 (playtest: "Villagers can treat coughing but I can't?"): a sickness is treated as it
	# always was when the only injuries are ones nothing more can be done for (a limp that has set
	# and been looked at, a scar): before, such an injury sent the visit down the injuries' path,
	# the cough was seen to on the way, and the healer was told "Nothing can be done for X's
	# injuries" (no thanks, no practice), as if the sickness couldn't be treated either.
	var open := false
	for inj in e.injuries:
		if not bool(inj.get("treated", false)) and float(defs.get_def("injuries", inj.id).get("treat_within_hours", 0.0)) > 0.0:
			open = true
			break
	if not open and not e.conditions.is_empty():
		var sick_only := Disease.treat(world, defs, healer, e, "", away)
		if sick_only == "":
			_practise(defs, healer, 1.0)
		return sick_only
	if e.injuries.is_empty():
		if e.conditions.is_empty():
			return "%s has no injuries." % e.name
		var sick := Disease.treat(world, defs, healer, e, "", away)  # slice 5: sickness is treated the same way (0.89: a dose at hand, from home when away)
		if sick == "":
			_practise(defs, healer, 1.0)
		return sick
	var fixed := []
	var late := []
	var hard := []
	var Remedies = Lazy.l("res://sim/systems/remedies.gd")
	var hand: Array = Remedies.in_hand(world, defs, healer, false, away)   # 0.89: a salve or poultice in hand: the window wider (used with the treatment)
	var wide: float = Remedies.IN_HAND_WINDOW if not hand.is_empty() else 1.0
	for inj in e.injuries.duplicate():
		var d: Dictionary = defs.get_def("injuries", inj.id)
		var window: float = d.treat_within_hours * maxf(Disease.treat_mult(world, defs, e), Disease.treat_mult(world, defs, healer)) * (2.0 if int(inj.get("kept", 0)) > 0 else 1.0) * wide   # 0.40: in or beside an infirmary; 0.46: kept by a poultice
		if inj.treated or window <= 0.0:
			continue
		if not Disease.skilled(healer, d) and world.time - int(inj.since) <= int(window * Clock.HOUR):   # 1.7: left for somebody who can
			hard.append(d)
			continue
		if world.time - int(inj.since) <= int(window * Clock.HOUR):
			e.injuries.erase(inj)
			fixed.append(inj.id)
			var tdata := {"injury": inj.id, "by": healer.id}
			if not hand.is_empty():
				tdata["dose"] = String(hand[1])
			world.record("treated", [e.id, healer.id], tdata, e.id == world.pc)
		else:
			inj.treated = true  # looked at, too late: it has set
			late.append(d.label.to_lower())
	if not fixed.is_empty():
		Remedies.use_in_hand(world, hand)
	var sick_too := ""
	if not e.conditions.is_empty():
		sick_too = Disease.treat(world, defs, healer, e, "", away)  # seen to in the same visit
	if fixed.is_empty():
		if not hard.is_empty():
			if not e.conditions.is_empty() and sick_too == "":   # (the sickness was treated, the bone wasn't)
				_practise(defs, healer, 1.0)
				return ""
			return Disease.past_skill(healer, hard)
		if late.is_empty():
			return "Nothing can be done for %s's injuries." % e.name
		return "Too late: %s's %s has set." % [e.name, ", ".join(PackedStringArray(late))]
	_practise(defs, healer, 1.0)
	return ""


## Learning by doing, without pulling in work.gd (which would make a cycle with needs.gd).
static func _practise(defs, healer, hours: float) -> void:
	var cfg: Dictionary = defs.config.skills
	healer.skills["medicine"] = minf(float(cfg.max_level), float(healer.skills.get("medicine", 0.0)) + hours * float(cfg.xp_per_hour)
			* Lazy.l("res://sim/systems/leanings.gd").mult(healer, "medicine"))   # 0.46: a leaning to it


## Once a day: injuries that heal on their own (heals_after_days > 0) go after that long.
static func tick_day(world, defs, e) -> void:
	sympathy_tick(world, e)
	if e.injuries.is_empty():
		e.ai.erase("mended")
		return
	var Buildings = Lazy.l("res://sim/systems/buildings.gd")
	Buildings.mend_day(world, defs, e)   # 0.40: a day lying in an infirmary counts double
	for inj in e.injuries.duplicate():
		var days: float = defs.get_def("injuries", inj.id).heals_after_days
		if days > 0.0 and world.time - int(inj.since) + Buildings.mended_days(e, String(inj.id)) * Clock.DAY >= int(days * Clock.DAY):
			e.injuries.erase(inj)
			world.record("injury_healed", [e.id], {"injury": inj.id}, e.id == world.pc)
	if e.injuries.is_empty():
		e.ai.erase("mended")


## The day's healing for everyone (called by Sim when the day changes).
static func day(world, defs) -> void:
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own only)
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind == "person" and e.alive and (not e.injuries.is_empty() or e.ai.has("sympathy")) and Night.mine(e):
			tick_day(world, defs, e)


## The injuries of `e` only magic can still do anything about (magic2, Magic's knit): past
## their window (or never treatable) and with an effect worth curing (not a scar).
static func set_in(world, defs, e) -> Array:
	var fresh := treatable(world, defs, e)
	var out := []
	for inj in e.injuries:
		if not fresh.has(inj) and not defs.get_def("injuries", inj.id).get("effects", NONE).is_empty():
			out.append(inj)
	return out


## Multiplier on how well they work and walk (Needs.capacity multiplies it in).
static func capacity_mult(defs, e) -> float:
	return _mult(defs, e, "capacity")


## Multiplier on walking pace (Movement multiplies it in with capacity).
static func walk_mult(defs, e) -> float:
	return _mult(defs, e, "walk")


## Multiplier on the reach of ranged weapons.
static func ranged_mult(defs, e) -> float:
	return _mult(defs, e, "ranged")


## What the injuries add to an attribute (negative for a loss).
static func attr_delta(defs, e, attribute: String) -> int:
	var total := 0
	for inj in e.injuries:
		var eff: Dictionary = defs.get_def("injuries", inj.id).get("effects", NONE)
		total += int(eff.get("attribute", NONE).get(attribute, 0))
	var sym: Dictionary = e.ai.get("sympathy", NONE)
	if not sym.is_empty():
		total += int(defs.get_def("injuries", String(sym.injury)).get("effects", NONE).get("attribute", NONE).get(attribute, 0))
	return total


static func _mult(defs, e, effect: String) -> float:
	var m := 1.0
	for inj in e.injuries:
		m *= float(defs.get_def("injuries", inj.id).get("effects", NONE).get(effect, 1.0))
	var sym: Dictionary = e.ai.get("sympathy", NONE)
	if not sym.is_empty():
		m *= float(defs.get_def("injuries", String(sym.injury)).get("effects", NONE).get(effect, 1.0))
	return m


# --- borne for another (magic2) -------------------------------------------------------------

## The hurt a healer is bearing for someone they knitted, or {}: {injury, since, until, for}.
static func sympathy(e) -> Dictionary:
	return e.ai.get("sympathy", NONE)


## The healer takes on `injury_id` until `until` for `patient_id` (Magic's knit).
static func bear(world, e, injury_id: String, patient_id: int, until: int) -> void:
	e.ai["sympathy"] = {"injury": injury_id, "since": world.time, "until": until, "for": patient_id}


## A borne hurt eases at its time (once a minute in the bubble from Magic.tick; at the day's
## turn for everyone): event `sympathy_eased`.
static func sympathy_tick(world, e) -> void:
	var sym: Dictionary = e.ai.get("sympathy", NONE)
	if sym.is_empty() or world.time < int(sym.until):
		return
	e.ai.erase("sympathy")
	world.record("sympathy_eased", [e.id], {"injury": String(sym.injury), "for": int(sym.get("for", -1))}, e.id == world.pc)


# --- 0.40: the travelling healer ---------------------------------------------------------------
# (playtest: "Make sure I can treat people in other villages, that'd be a cool thing. Travelling
# healer or whatever.") Treating someone outside your own household earns their thanks: they
# and their household think better of you, and the household presses something on you from
# its stores (a little coin, else food) if it can spare it and doesn't dislike you.

const THANKS_PATIENT := 10.0     # what the patient thinks of the healer, more
const THANKS_HOUSEHOLD := 4.0    # and each of their household
const THANKS_COIN := 3           # coin pressed on the healer, if their stores have it
const THANKS_FOOD := 4           # else portions of their most plentiful food


static func thank_healer(world, defs, healer, e) -> void:
	var Places = load("res://sim/systems/places.gd")
	var Social = load("res://sim/systems/social.gd")
	var Inventory = load("res://sim/systems/inventory.gd")
	var home: String = Places.home_id(world, e)
	if healer == e or home == "" or home == Places.home_id(world, healer):
		return
	Social.shift(world, e.id, healer.id, THANKS_PATIENT)
	var household := []
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind == "person" and o.alive and o != e and o != healer and Places.home_id(world, o) == home:
			household.append(o)
			Social.shift(world, o.id, healer.id, THANKS_HOUSEHOLD)
	var gift := {}
	if Social.opinion(world, e.id, healer.id) >= 0.0 and not Places.is_group_home(home):
		var stores: Array = Places.stores(world, defs, Places.area(world, home))
		for s in stores:   # coin first
			for st in s.storage.duplicate():
				if "coin" in defs.get_def("items", st.item).get("tags", []) and gift.is_empty():
					var got: Dictionary = Inventory.take(s.storage, st.item, THANKS_COIN)
					Inventory.give(healer.inventory, st.item, got)
					gift[st.item] = int(got.qty)
		if gift.is_empty():   # else food they have plenty of: the most plentiful stack
			var best = null
			var best_s = null
			for s in stores:
				for st in s.storage:
					if float(defs.get_def("items", st.item).get("properties", NONE).get("nutrition", 0.0)) > 0.0 and int(st.qty) > THANKS_FOOD * 3 and (best == null or int(st.qty) > int(best.qty)):
						best = st
						best_s = s
			if best != null:
				var got: Dictionary = Inventory.take(best_s.storage, best.item, THANKS_FOOD)
				Inventory.give(healer.inventory, best.item, got)
				gift[best.item] = int(got.qty)
	world.record("healer_thanked", [e.id, healer.id], {"place": home, "gift": gift}, healer.id == world.pc)

