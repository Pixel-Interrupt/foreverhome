extends RefCounted
## 0.94 (the designer's audit: "NPC parity for player-only mechanics"). Two things the player could
## do and villagers never did, done once a day by the very rules the player's are (nothing new a
## tick). The third, tents on a trip, is TripKit's (a villager on an overnight trip draws a tent
## from home, and the band's camp order already pitches the tents its people carry).
##
## **Working a spell out alone** (`experiment`): someone who knows magic, curious or ambitious by
## nature (Traits.of), not the player, with a lit fire at home (or where they stand), rolls a
## hashed daily chance (EXPERIMENT_CHANCE, both traits EXPERIMENT_BOTH); on a hit the attempt
## is made at once, off the map (as tier 2 does its work): the spell drawn by Magic.experiment_pick,
## the odds Magic.experiment_percent, the roll and the price Magic.experiment_tick's (the learn
## cost for good either way, a success the spell). Magic's three-day rest between attempts holds.
##
## 1.6 (experiment_glow; the designer: "a cool glowing blue animation around the character doing it", whoever
## it is): one in the player's sight (tier 1) sits down to it in the evening instead (`evening`, from
## EVENING, by the same day's roll): the hours the player gives it, by the fire they stand at, the same
## tick at its end. One who comes by no fire that evening makes the attempt at once at EVENING_ENDS, as before.
##
## **Poisoning out of a grudge** (`taint`): someone who knows the poisoner's craft and carries a
## vial, not the player, holding a grudge of POISON_HEAT or more against someone of another
## village (HOLLOW_HEAT for one who knows the hollow art), rolls a hashed daily chance
## (POISON_CHANCE). On a hit they taint that household's well, else its fullest store, by
## Poison.taint_away: the vial spent, the same sickening and finding out (Poison.day), and a
## witness by a hash (one of the household awake: seen, or about, as Theft's watchers would have
## it in sight), so a poisoner is caught or suspected as a thief is. In the player's sight (tier 1)
## it is done at a daytime hour instead, where the player may see it (the end of this file).
##
## Ties and cost: Magic's experiment rule and price, Poison's taint and its daily sickening, Grudges,
## Traits, Night's parts (`mine`), the day step (Chronicle.day). Cost: a pass over the living once a
## day, each person two dictionary reads unless they know magic or the poison lore; no world.rng
## but what Magic and Poison already draw.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const EXPERIMENT_CHANCE := 20     # in 1000 a day: curious or ambitious
const EXPERIMENT_BOTH := 35       # in 1000 a day: both
const POISON_CHANCE := 30         # in 1000 a day
const POISON_HEAT := 60.0         # a deep grudge (Grudges' act_at is 50)
const HOLLOW_HEAT := 30.0         # one who knows the hollow art needs less
const SEEN_AWAY := 20             # in 100: one of the household saw it
const ABOUT_AWAY := 50            # in 100: one of the household was about
const SALT_X := 9401
const SALT_P := 9402
const SALT_W := 9403
const SALT_H := 9404
const SPOT_TILES := 12            # the player sees a poisoning within this of the store or well
const SPOT_NEAR := 6              # or this of the poisoner
const SPOT_HOURS := 6             # what was seen waits this long for an answer
const PLAN := "poison_plans"      # on the homestead entity: [[poisoner, structure, hour, day]]
const SPOTTED := "spotted"        # on the player: {by, s, p, t, until}
const TOLD_THANKS := 5.0          # the head thinks the better of you for telling
const TOLD_GRUDGE := 40.0         # the poisoner's grudge against you for telling
const CONFRONT_ANGER := 15.0      # the poisoner thinks the less of you for a confronting

static var off := false


static func _roll(world, e, salt: int) -> int:
	return absi(Lazy.l("res://sim/systems/aims.gd").mix(int(world.world_seed), int(e.id), Clock.day(world.time), salt)) % 1000


static func day(world, defs) -> void:
	if off:
		return
	var Night = Lazy.l("res://sim/systems/night.gd")
	var Poison = Lazy.l("res://sim/systems/poison.gd")
	for e in world.living_people():
		if e.id == world.pc or e.kind != "person" or not e.alive or e.ai.has("undead") or e.ai.has("trader") \
				or not Night.mine(e) or not e.combat.is_empty():
			continue
		if e.skills.has("magic") and e.tier != 1:   # (1.6: tier 1 in the evening: `evening`)
			experiment(world, defs, e)
		if Poison.knows(e) and e.alive:
			poison(world, defs, e)


## One villager's daily chance to work a spell out alone. "" made, else why not.
static func experiment(world, defs, e) -> String:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var tr: Array = Lazy.l("res://sim/systems/traits.gd").of(defs, e)
	var cur: bool = "curious" in tr
	var amb: bool = "ambitious" in tr
	if not cur and not amb:
		return "not their nature"
	var why: String = Magic.experiment_open_refusal(world, defs, e)
	if why != "" and not why.begins_with("Work it out by a lit fire") and not why.ends_with("is asleep."):
		return why
	if not _fire_near(world, defs, e):
		return "no fire"
	if _roll(world, e, SALT_X) >= (EXPERIMENT_BOTH if cur and amb else EXPERIMENT_CHANCE):
		return "not today"
	var spell: String = Magic.experiment_pick(world, defs, e)
	if spell == "":
		return "nothing to work out"
	var was = e.action
	e.action = {"type": "experiment", "spell": spell}
	e.ai["experiment"] = {"spell": spell, "since": world.time, "until": world.time, "pct": Magic.experiment_percent(defs, e)}
	Magic.experiment_tick(world, defs, e)
	if e.alive and e.action == null:
		e.action = was
	return ""


## 1.6: the evening's hours, for the people about the player: whoever today's roll fell to sits down to it
## by the fire they are at (Magic.begin_experiment: the player's own rule, hours, and price), and minds
## nothing else till it is done; something that draws them off loses the hours and costs nothing, as ever.
const EVENING := 17
const EVENING_ENDS := 20

static func evening(world, defs) -> void:
	var hr := int(world.time % Clock.DAY) / 3600
	if off or hr < EVENING or hr > EVENING_ENDS:
		return
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	for e in world.living_people():
		if e.tier != 1 or e.id == world.pc or e.kind != "person" or not e.alive or not e.skills.has("magic") or e.ai.has("undead") \
				or e.ai.has("trader") or e.ai.has("follow") or not e.combat.is_empty() or e.in_break:
			continue
		if e.action != null and not String(e.action.type) in ["walk", "relax"]:
			continue   # (at something: they finish it first)
		if hr == EVENING_ENDS:
			experiment(world, defs, e)
			continue
		var tr: Array = Lazy.l("res://sim/systems/traits.gd").of(defs, e)
		var both: bool = "curious" in tr and "ambitious" in tr
		if not ("curious" in tr or "ambitious" in tr) or _roll(world, e, SALT_X) >= (EXPERIMENT_BOTH if both else EXPERIMENT_CHANCE):
			continue
		if Magic.begin_experiment(world, defs, e, "") == "":
			e.ai["next_think"] = int(e.ai.experiment.until)


static func _fire_near(world, defs, e) -> bool:
	if e.pos != null and world.warmth_at(e.pos) > 0.0:
		return true
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return false
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	for s in Places.fires_in_use(world, defs, Places.area(world, home)):
		if s is Dictionary and Fire.lit(s):
			return true
	return false


## One villager's daily chance to poison a household they hold a grudge against. "" done, else why not.
static func poison(world, defs, e) -> String:
	var Poison = Lazy.l("res://sim/systems/poison.gd")
	if Inventory.count(e.inventory, Poison.ITEM) <= 0:
		return "no vial"
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	var hollow: bool = Lazy.l("res://sim/systems/dark.gd").art_of(defs, e) != ""
	var need := HOLLOW_HEAT if hollow else POISON_HEAT
	var mine: String = Places.home_id(world, e)
	var target_home := ""
	for b in Grudges.held_by(world, e):
		if Grudges.heat(b) < need:
			break
		var t = world.entities.get(int(b.b))
		if t == null or not t.alive:
			continue
		var h: String = Places.home_id(world, t)
		if h != "" and h != mine and not Places.is_group_home(h) and world.place_ids.has(h):
			target_home = h
			break
	if target_home == "":
		return "no grudge deep enough"
	if _roll(world, e, SALT_P) >= POISON_CHANCE:
		return "not today"
	var s = target(world, defs, target_home)
	if s == null:
		return "nothing to poison"
	if e.tier == 1:   # in the player's sight: done at a daytime hour, where the player may see it
		_plan(world, e, s)
		return "planned"
	return Poison.taint_away(world, defs, e, s, absi(Lazy.l("res://sim/systems/aims.gd").mix(int(world.world_seed), int(e.id), Clock.day(world.time), SALT_W)) % 100)


## The household's well, else its fullest store (not one poisoned already).
static func target(world, defs, home: String):
	var Poison = Lazy.l("res://sim/systems/poison.gd")
	var area: Rect2i = Places.area(world, home)
	for s in world.structures:
		if s.has("poisoned") or not area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			continue
		var sd: Dictionary = defs.get_def("structures", s.type)
		if float(sd.get("properties", {}).get("hydration", 0.0)) > 0.0 and Poison.taintable(defs, s):
			return s
	var st = Places.fullest_store(world, defs, area)
	if st != null and not st.has("poisoned") and Poison.taintable(defs, st):
		return st
	return null


# --- 0.94: a poisoning the player may see --------------------------------------------------------
##
## A villager in the player's sight (tier 1) who would poison today does it at a daytime hour
## (10:00 to 18:00, a hash), not at the night's turn when the player sleeps: `_plan` keeps it on the
## homestead entity, `hour` does it. The household's own witnesses are Theft's watchers about the
## store or well; the player spots it within SPOT_TILES of the store or well or SPOT_NEAR of the
## poisoner, awake and out of a fight (event `poison_spotted`, `pc.ai.spotted`). Then a modal card
## (view): tell the place's head (its household thinks HEARD_ANGER the less of the poisoner, the
## poison is found and thrown out before it sickens anyone, the head thinks TOLD_THANKS the better
## of you, the poisoner holds a grudge), confront the poisoner (they think CONFRONT_ANGER the less of
## you; a bold one with the nerve comes at you, the rest lose the stomach for it: their grudge
## cools by half), or say nothing (as an unanswered card, after SPOT_HOURS).

static func _plan(world, e, s) -> void:
	var pe = world.entities.get(int(world.homestead))
	if pe == null:
		return
	var h := 10 + absi(Lazy.l("res://sim/systems/aims.gd").mix(int(world.world_seed), int(e.id), Clock.day(world.time), SALT_H)) % 9
	pe.ai.get_or_add(PLAN, []).append([int(e.id), int(s.id), h, Clock.day(world.time)])


## Sim's hour: plans due are done; what the player saw and left unanswered goes by.
static func hour(world, defs) -> void:
	evening(world, defs)   # 1.6
	var pc = world.entities.get(int(world.pc))
	if pc != null and pc.ai.has(SPOTTED) and world.time >= int(pc.ai[SPOTTED].get("until", 0)):
		pc.ai.erase(SPOTTED)
	var pe = world.entities.get(int(world.homestead))
	if pe == null or not pe.ai.has(PLAN):
		return
	var hr := int(world.time % Clock.DAY) / 3600
	var today := Clock.day(world.time)
	var left := []
	for p in pe.ai[PLAN]:
		if int(p[3]) == today and hr < int(p[2]):
			left.append(p)
			continue
		if int(p[3]) == today:
			_do_plan(world, defs, world.entities.get(int(p[0])), _structure(world, int(p[1])))
	if left.is_empty():
		pe.ai.erase(PLAN)
	else:
		pe.ai[PLAN] = left


static func _structure(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


static func _do_plan(world, defs, e, s) -> void:
	var Poison = Lazy.l("res://sim/systems/poison.gd")
	if e == null or not e.alive or s == null or s.has("poisoned") or not Poison.knows(e) \
			or Inventory.count(e.inventory, Poison.ITEM) <= 0 or e.in_break or not e.combat.is_empty():
		return
	if e.tier != 1:
		Poison.taint_away(world, defs, e, s, absi(Lazy.l("res://sim/systems/aims.gd").mix(int(world.world_seed), int(e.id), Clock.day(world.time), SALT_W)) % 100)
		return
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var place := String(world.map.place_at(at).get("id", ""))
	var w: Array = Lazy.l("res://sim/systems/theft.gd").watchers(world, place, at, e.id) if place != "" else [[], []]
	Poison._taint(world, defs, e, s, place, w[0], w[1])
	var pc = world.entities.get(int(world.pc))
	if pc == null or not pc.alive or pc.id == e.id or pc.in_break or not pc.combat.is_empty() \
			or (pc.action != null and String(pc.action.get("type", "")) == "sleep") or pc.ai.has(SPOTTED):
		return
	var d := maxi(absi(pc.pos.x - at.x), absi(pc.pos.y - at.y))
	var de := maxi(absi(pc.pos.x - e.pos.x), absi(pc.pos.y - e.pos.y))
	if d > SPOT_TILES and de > SPOT_NEAR:
		return
	pc.ai[SPOTTED] = {"by": int(e.id), "s": int(s.id), "p": place, "t": world.time, "until": world.time + SPOT_HOURS * 3600}
	world.record("poison_spotted", [e.id, pc.id], {"place": place, "structure": String(s.type)}, true)


## What the player saw, or {}.
static func spotted(world) -> Dictionary:
	var pc = world.entities.get(int(world.pc))
	return pc.ai.get(SPOTTED, {}) if pc != null else {}


## Why the player can't tell (or confront), else "".
static func answer_refusal(world, defs, choice: String) -> String:
	var sp := spotted(world)
	if sp.is_empty():
		return "You've seen nothing to tell."
	var by = world.entities.get(int(sp.by))
	if choice == "tell":
		var head = Places.head_of(world, defs, String(sp.p))
		if head == null or not head.alive:
			return "Nobody heads it to tell."
		if int(head.id) == int(sp.by):
			return "The poisoner heads it."
	elif choice == "confront":
		if by == null or not by.alive:
			return "They're gone."
	return ""


## The player's answer (command `spotted {choice}`): tell, confront or nothing.
static func answer(world, defs, pc, choice: String) -> String:
	var why := answer_refusal(world, defs, choice) if choice != "nothing" else ""
	if why != "":
		return why
	var sp := spotted(world)
	pc.ai.erase(SPOTTED)
	var by = world.entities.get(int(sp.get("by", -1)))
	var Social = Lazy.l("res://sim/systems/social.gd")
	var Poison = Lazy.l("res://sim/systems/poison.gd")
	match choice:
		"tell":
			var place := String(sp.p)
			var head = Places.head_of(world, defs, place)
			for m in Lazy.l("res://sim/systems/raids.gd").members(world, place):
				if m.id != by.id:
					Social.shift(world, m.id, by.id, -Poison.HEARD_ANGER)
			Social.shift(world, head.id, pc.id, TOLD_THANKS)
			var s = _structure(world, int(sp.s))
			if s != null and s.has("poisoned"):
				s.poisoned["found"] = 1   # found before it sickens anyone: thrown out
				s.erase("poisoned")
			if by != null and by.alive:
				Lazy.l("res://sim/systems/grudges.gd").hold(world, defs, by, pc, "told", TOLD_GRUDGE)
				Lazy.l("res://sim/systems/theft.gd")._strain(world, defs, by, place)
			world.record("poison_told", [pc.id, head.id, by.id], {"place": place}, true)
		"confront":
			Social.shift(world, by.id, pc.id, -CONFRONT_ANGER)
			var fights: bool = "bold" in Lazy.l("res://sim/systems/traits.gd").of(defs, by) \
					and Lazy.l("res://sim/systems/stances.gd").nerve(by) and by.tier == 1
			if fights:
				Lazy.l("res://sim/systems/combat.gd").engage(world, defs, by, pc)
			else:
				var Grudges = Lazy.l("res://sim/systems/grudges.gd")
				for b in Grudges.held_by(world, by):
					b.state["h"] = int(b.state.get("h", 0)) / 2
			world.record("poison_confronted", [pc.id, by.id], {"place": String(sp.p), "fights": fights}, true)
	return ""
