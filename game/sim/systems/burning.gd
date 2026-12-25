extends RefCounted
## 0.77 Viking: buildings set alight, fought, burned down, and villages razed.
##
## **Setting alight** (`set_alight`, command `set_alight {structure}`): anyone beside a building
## with a torch (a lit one is spent in the thatch, else one from the pack). A building burns if it
## is built of wood or thatch (`burnable`): mostly stone (STONE_PROOF of its materials) never
## does; half stone (STONE_SLOW) burns at a third the pace. Not a bridge, a planting, a grave, a
## pile, a ruin, a tent, a raft or a lamp. Someone else's building is a crime like theft: those of
## the household who see it (Theft.watchers) think far less of the fire-raiser, the rest less,
## bonds are tested, a grudge is held, event `set_alight {seen}` (a repute deed `fire_raiser`).
##
## **The fire** is state on the structure, `fire {h, b, by, t, c}`: heat 0..1, how far it has
## burned 0..1, who set it, when, and whether it has caught (`c`). It starts smouldering at
## START_HEAT and catches at CATCH_AT: a smoulder is easily beaten out, a fire that has caught
## takes several. Heat grows by GROW_SMOULDER / GROW_CAUGHT an hour (x the weather: rain, snow,
## a storm slow it; x STONE_MULT for half-stone); it burns at BURN_RATE x heat an hour. Everyone
## beating at it takes BEAT_HAND an hour off the heat, BEAT_WATER with water to hand (a well or
## a stream within WATER_WITHIN, or water carried: one spent every WATER_EVERY seconds), twice
## that on a smoulder. At heat 0 it is out: the building stands, worn by what burned
## (Wear's condition); at burned 1 it is down (Wear.fall's burned form: its ruin, `burned` on it,
## stores lost but for BURN_SURVIVE of what won't spoil, through the ledger), and the village's
## border is worked out again without it (Places.grow_areas: ruins don't grow a home).
## No spreading to the next building: descoped for cost.
##
## **Fighting it** is the top chore: AI goal `fight_fire` (FIGHT_SCORE, above everything but a
## deadly need, a raid and fleeing) for anyone not of the fire-raiser's side within ALARM_WITHIN
## tiles, in the bubble. When the fire catches, the sleepers of the place within WAKE_WITHIN wake.
## Away from the player the place's people (tier 2 and 3) fight it as a whole, after ALARM_DELAY,
## up to AWAY_MOST of them, with water if the place has it near.
##
## **Razing** (`raze`, command `raze`): every building of a place set alight. A place is razed
## when a fire set by an outsider burns down its last dwelling: the place entity's `ai.razed {t,
## by}` (struck off for ever: systems/salt.gd), its people yield to the razer (YIELD, moved to the
## razer's village) or flee (Groups.leave); REVENGE of the time two or more who fled band together
## (Groups.found_band, `g.ai.revenge_on`: the razer). Event `razed` (a repute deed `razer`: most
## fear it, `dread`, read by Pacts.weigh); friends and kin of the razed think the less of the razer.
## Then its ground may be salted (systems/salt.gd). Only villages on the map: far places stay off
## it until "Here be dragons".
##
## **Cost**: `world.fires` (rebuilt by index_structures) is empty almost always: Burning.tick is
## then one check a minute and the AI's option one check a think. Nothing else ticks.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Social := preload("res://sim/systems/social.gd")

const START_HEAT := 0.1
const CATCH_AT := 0.3
const GROW_SMOULDER := 0.3      # heat an hour while smouldering
const GROW_CAUGHT := 0.8        # ...and once caught
const BURN_RATE := 0.5          # burned an hour at full heat
const STONE_SLOW := 0.5         # this share of stone in its making: slow to burn
const STONE_MULT := 0.3
const STONE_PROOF := 0.7        # ...this share: it won't burn
const SKY := {"rain": 0.4, "storm": 0.25, "snow": 0.6}
const BEAT_HAND := 0.5          # heat an hour each beater takes off
const BEAT_WATER := 1.5         # ...with water to hand
const SMOULDER_BEAT := 2.0      # x on a smoulder
const WATER_WITHIN := 8
const WATER_EVERY := 900        # seconds of beating a carried water lasts
const ALARM_WITHIN := 20
const WAKE_WITHIN := 6
const FIGHT_SCORE := 1.1
const ALARM_DELAY := 900        # away: seconds before the place turns out
const AWAY_MOST := 4
const SEEN_ANGER := 40.0
const HEARD_SHARE := 0.5
const FRIENDS_REMEMBER := 30.0  # a friend or kin of the razed: regard off the razer
const SURVIVOR_ANGER := 50.0
const YIELD := 0.3
const REVENGE := 0.25
const NOT_BURNABLE := ["bridge", "grows", "grave", "loose", "fallen", "tent", "raft", "lamp", "finds", "soak", "ground_mark"]   # (0.96: a burial ground's marker)
const NONE := {}

static var _water := {}         # structure id -> water near (worked out once a fire)


# --- what burns --------------------------------------------------------------------------------

## The share of stone in a kind's making (0..1), or -1 if it has no making.
static func stone_share(defs, type: String) -> float:
	var inputs: Array = defs.get_def("structures", type).get("build", NONE).get("inputs", [])
	var all := 0
	var stone := 0
	for inp in inputs:
		all += int(inp.qty)
		if String(inp.item) == "stone":
			stone += int(inp.qty)
	return -1.0 if all <= 0 else float(stone) / float(all)


## Whether a kind of building can be set alight.
static func burnable(defs, type: String) -> bool:
	var d: Dictionary = defs.get_def("structures", type)
	if d.is_empty() or not d.has("build"):
		return false
	for k in NOT_BURNABLE:
		if d.has(k) and (not (d[k] is bool) or bool(d[k])):
			return false
	var share := stone_share(defs, type)
	return share >= 0.0 and share < STONE_PROOF


static func _pace(defs, type: String) -> float:
	return STONE_MULT if stone_share(defs, type) >= STONE_SLOW else 1.0


static func burning(s) -> bool:
	return s != null and s.has("fire")


static func has_torch(world, defs, e) -> bool:
	return String(Lazy.l("res://sim/systems/light.gd").lit(world, e).get("item", "")) == "torch" or Inventory.count(e.inventory, "torch") > 0


static func _label(defs, s: Dictionary) -> String:
	return String(defs.get_def("structures", String(s.type)).get("label", s.type)).to_lower()


static func structure(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


# --- setting alight ----------------------------------------------------------------------------

## Why `who` can't set `s` alight now, or "".
static func refusal(world, defs, who, s, abstract := false) -> String:
	if s == null:
		return "There's nothing there to burn."
	if s.has("fire"):
		return "It's alight already."
	if not burnable(defs, String(s.type)):
		return "Stone won't take fire." if stone_share(defs, String(s.type)) >= STONE_PROOF else "There's nothing there that will burn."
	if abstract:
		return ""
	if who.pos == null or not Fire.touches(defs, s, who.pos):
		return "Stand beside the %s first." % _label(defs, s)
	if not has_torch(world, defs, who):
		return "%s needs a torch to set it alight." % who.name
	return ""


## `who` sets the building `structure_id` alight: "" or why not. The hook for bands: a raider
## beaten back or refused tribute burns (`abstract`: away from the player, no torch or standing
## beside it needed).
static func set_alight(world, defs, who, structure_id: int, abstract := false) -> String:
	var s: Variant = structure(world, structure_id)
	var why := refusal(world, defs, who, s, abstract)
	if why != "":
		return why
	var Light = Lazy.l("res://sim/systems/light.gd")
	if String(Light.lit(world, who).get("item", "")) == "torch":
		who.ai.erase("light")   # spent in the thatch
	elif Inventory.count(who.inventory, "torch") > 0:
		Inventory.take(who.inventory, "torch", 1)
		world.ledger_change("torch", -1)
	s["fire"] = {"h": START_HEAT, "b": 0.0, "by": int(who.id), "t": world.time, "c": 0}
	world.index_structures(defs)
	var place: String = Lazy.l("res://sim/systems/wear.gd").place_of(world, s)
	var data := {"structure": int(s.id), "type": String(s.type), "pos": [int(s.pos[0]), int(s.pos[1])], "seen": false}
	var seen := []
	if place != "":
		data["place"] = place
		if place != Places.home_id(world, who):
			seen = _crime(world, defs, who, place)
			data["seen"] = not seen.is_empty()
		else:
			data["own"] = true
	world.record("set_alight", [who.id] + seen.map(func(m): return m.id), data, true)
	_alarm(world, defs, s, false)
	return ""


## Someone else's building: those of its household who see it think far less of the fire-raiser.
static func _crime(world, defs, who, place: String) -> Array:
	var Theft = Lazy.l("res://sim/systems/theft.gd")
	var w: Array = Theft.watchers(world, place, who.pos if who.pos != null else Places.area(world, place).get_center(), who.id)
	var seen: Array = w[0]
	if seen.is_empty():
		return seen
	var saw := {}
	for m in seen:
		saw[m.id] = true
		Social.shift(world, m.id, who.id, -SEEN_ANGER)
	for m in Places.members(world, place):
		if m.alive and m.id != who.id and not saw.has(m.id):
			Social.shift(world, m.id, who.id, -SEEN_ANGER * HEARD_SHARE)
	Theft._strain(world, defs, who, place)
	Lazy.l("res://sim/systems/grudges.gd").on_caught(world, defs, who, seen[0], place)
	return seen


## The cry goes up: whoever is near thinks again now; once it has caught, the place's sleepers
## near it wake.
static func _alarm(world, defs, s: Dictionary, caught: bool) -> void:
	var r := _rect(defs, s)
	var by := int(s.fire.by)
	var place: String = Lazy.l("res://sim/systems/wear.gd").place_of(world, s) if caught else ""
	var Rouse = Lazy.l("res://sim/systems/rouse.gd")
	for o in world.bubble():
		if o.kind != "person" or not o.alive or o.pos == null or o.id == by:
			continue
		var d := _dist(r, o.pos)
		if d > ALARM_WITHIN:
			continue
		if caught and Rouse.asleep(o) and d <= WAKE_WITHIN and place != "" and Places.home_id(world, o) == place:
			Rouse.wake(world, defs, o, null)
		elif not Rouse.asleep(o):
			o.ai["next_think"] = 0
			o.ai["idle_until"] = 0


static func _rect(defs, s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", String(s.type)).footprint
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))


static func _dist(r: Rect2i, p: Vector2i) -> int:
	var dx := maxi(r.position.x - p.x, maxi(0, p.x - (r.end.x - 1)))
	var dy := maxi(r.position.y - p.y, maxi(0, p.y - (r.end.y - 1)))
	return maxi(dx, dy)


# --- the minute --------------------------------------------------------------------------------

## Every game minute (Sim phase 2, with Fire.tick), only while something burns.
static func tick(world, defs, seconds: int) -> void:
	if world.fires.is_empty():
		return
	var hours := float(seconds) / Clock.HOUR
	var sky := float(SKY.get(String(world.weather.get("sky", "fair")), 1.0))
	var ended := []
	for s in world.fires.duplicate():
		if not s.has("fire"):
			continue
		var f: Dictionary = s.fire
		var pace := _pace(defs, String(s.type))
		var grow: float = (GROW_CAUGHT if int(f.c) == 1 else GROW_SMOULDER) * pace * sky
		var beat := _beating(world, defs, s, seconds)
		if int(f.c) == 0:
			beat *= SMOULDER_BEAT
		f.h = clampf(float(f.h) + (grow - beat) * hours, -1.0, 1.0)
		f.b = minf(1.0, float(f.b) + BURN_RATE * maxf(0.0, float(f.h)) * pace * hours)
		if int(f.c) == 0 and float(f.h) >= CATCH_AT:
			f.c = 1
			world.record("fire_caught", [], {"structure": int(s.id), "type": String(s.type), "pos": [int(s.pos[0]), int(s.pos[1])],
					"place": Lazy.l("res://sim/systems/wear.gd").place_of(world, s)})
			_alarm(world, defs, s, true)
		if float(f.h) <= 0.0:
			ended.append([s, false])
		elif float(f.b) >= 1.0:
			ended.append([s, true])
	for x in ended:
		if x[1]:
			_burned_down(world, defs, x[0])
		else:
			_put_out(world, defs, x[0])


## The heat an hour taken off `s` by those beating at it (in the bubble: those at it; away: its
## place's people as a whole).
static func _beating(world, defs, s: Dictionary, seconds: int) -> float:
	var near := _water_near(world, defs, s)
	var by := 0.0
	var any := false
	for o in world.bubble():
		if o.kind != "person" or not o.alive or o.action == null or String(o.action.get("type", "")) != "fight_fire" \
				or int(o.action.get("structure", -1)) != int(s.id) or o.pos == null or not Fire.touches(defs, s, o.pos):
			continue
		any = true
		if near:
			by += BEAT_WATER
		elif Inventory.count(o.inventory, "water") > 0:
			by += BEAT_WATER
			o.action["w"] = int(o.action.get("w", 0)) + seconds
			if int(o.action.w) >= WATER_EVERY:
				o.action.w = int(o.action.w) - WATER_EVERY
				Inventory.take(o.inventory, "water", 1)
				world.ledger_change("water", -1)
		else:
			by += BEAT_HAND
	if any or world.time - int(s.fire.t) < ALARM_DELAY:
		return by
	var place: String = Lazy.l("res://sim/systems/wear.gd").place_of(world, s)
	if place == "":
		return by
	var n := 0
	var setter = world.entities.get(int(s.fire.by))
	for m in Places.members(world, place):
		if m.tier == 1 or not m.alive or m.in_break or m.hostile or (setter != null and _their_side(world, setter, m)):
			continue
		n += 1
		if n >= AWAY_MOST:
			break
	return by + float(n) * (BEAT_WATER if near else BEAT_HAND)


## Water to hand at `s`: a well (a structure that gives drink) or a stream within WATER_WITHIN.
static func _water_near(world, defs, s: Dictionary) -> bool:
	var id := int(s.id)
	if _water.has(id):
		return bool(_water[id])
	var r := _rect(defs, s)
	var got := false
	for o in world.structures:
		if float(defs.get_def("structures", String(o.type)).get("properties", NONE).get("hydration", 0.0)) > 0.0 \
				and _dist(r, Vector2i(int(o.pos[0]), int(o.pos[1]))) <= WATER_WITHIN:
			got = true
			break
	if not got:
		var spot: Vector2i = Lazy.l("res://sim/systems/ai.gd").nearest_drink_spot(world, defs, r.get_center())
		got = spot.x >= 0 and _dist(r, spot) <= WATER_WITHIN
	_water[id] = got
	return got


static func _their_side(world, setter, o) -> bool:
	if o == setter:
		return true
	if Lazy.l("res://sim/systems/combat.gd").one_party(world, setter, o):
		return true
	var hs := Places.home_id(world, setter)
	return hs != "" and Places.is_group_home(hs) and Places.home_id(world, o) == hs


static func _stand_down(world, s: Dictionary) -> void:
	for o in world.bubble():
		if o.action != null and String(o.action.get("type", "")) == "fight_fire" and int(o.action.get("structure", -1)) == int(s.id):
			o.action = null
			o.ai["next_think"] = 0
			o.ai["idle_until"] = 0


static func _put_out(world, defs, s: Dictionary) -> void:
	var f: Dictionary = s.fire
	var burnt := float(f.b)
	s.erase("fire")
	_water.erase(int(s.id))
	var Wear = Lazy.l("res://sim/systems/wear.gd")
	var data := {"structure": int(s.id), "type": String(s.type), "pos": [int(s.pos[0]), int(s.pos[1])], "burnt": roundi(burnt * 100.0)}
	if Wear.wears(defs, String(s.type)) and burnt > 0.0:
		var c: int = maxi(1, Wear.condition(s) - roundi(burnt * float(Wear.FULL)))
		s["condition"] = c
		data["condition"] = c
	var place: String = Wear.place_of(world, s)
	if place != "":
		data["place"] = place
	var pc = world.pc_entity()
	world.record("fire_put_out", [], data, place != "" and pc != null and place == Places.home_id(world, pc))
	_stand_down(world, s)
	world.index_structures(defs)


static func _burned_down(world, defs, s: Dictionary) -> void:
	var by := int(s.fire.by)
	var Wear = Lazy.l("res://sim/systems/wear.gd")
	var place: String = Wear.place_of(world, s)
	var was := String(s.type)
	_stand_down(world, s)
	_water.erase(int(s.id))
	s.erase("fire")
	var dwelling := int(defs.get_def("structures", was).get("capacity", 0)) > 0
	var setter_e = world.entities.get(by)
	if setter_e != null:
		Lazy.l("res://sim/systems/gods.gd").shrine_wronged(world, defs, setter_e, s, "burn")   # 0.86: a god's shrine burned down angers its god
	Wear.fall(world, defs, s, true)   # (its ruin, `burned`; stores lost through the ledger; the border worked out again)
	var setter = world.entities.get(by)
	if dwelling and place != "" and setter != null and Places.home_id(world, setter) != place and not Lazy.l("res://sim/systems/salt.gd").struck(world, place) \
			and not _dwelling_stands(world, defs, place):
		_razed(world, defs, setter, place)


## Whether any dwelling of `place` still stands (a tent or a band's camp aside).
static func _dwelling_stands(world, defs, place: String) -> bool:
	var Wear = Lazy.l("res://sim/systems/wear.gd")
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", String(s.type))
		if int(d.get("capacity", 0)) > 0 and not d.has("tent") and String(s.type) != "camp" and Wear.place_of(world, s) == place:
			return true
	return false


# --- razing ------------------------------------------------------------------------------------

## The map place `pos` is in or at the edge of (4 tiles), else "".
static func place_near(world, pos) -> String:
	if pos == null:
		return ""
	for p in world.map.places:
		if (p.area as Rect2i).grow(4).has_point(pos):
			return String(p.id)
	return ""


## Why `who` can't raze `place` now, or "".
static func raze_refusal(world, defs, who, place: String) -> String:
	if place == "" or not world.place_ids.has(place):
		return "There's no village here to raze."
	if Places.home_id(world, who) == place:
		return "That's your own village."
	if Lazy.l("res://sim/systems/salt.gd").struck(world, place):
		return "It was razed already."
	if Places.area(world, place).size != Vector2i.ZERO and who.pos != null and not Places.area(world, place).grow(4).has_point(who.pos):
		return "Go into the village first."
	if not has_torch(world, defs, who):
		return "%s needs a torch." % who.name
	if to_burn(world, defs, place).is_empty():
		return "Nothing there will burn."
	return ""


## The burnable buildings of a place not yet alight, in the structures' order.
static func to_burn(world, defs, place: String) -> Array:
	var Wear = Lazy.l("res://sim/systems/wear.gd")
	var out := []
	for s in world.structures:
		if not s.has("fire") and burnable(defs, String(s.type)) and Wear.place_of(world, s) == place:
			out.append(s)
	return out


## `who` puts every building of `place` to the torch (one torch does for a village): "" or why
## not. A hook for bands (`abstract`: away, no torch needed). It is razed when the last
## dwelling burns down.
static func raze(world, defs, who, place: String, abstract := false) -> String:
	if not abstract:
		var why := raze_refusal(world, defs, who, place)
		if why != "":
			return why
	var list := to_burn(world, defs, place)
	if list.is_empty():
		return "Nothing there will burn."
	var first := true
	for s in list:
		if first:
			set_alight(world, defs, who, int(s.id), true)   # (the torch spent on the first)
			first = false
		else:
			s["fire"] = {"h": START_HEAT, "b": 0.0, "by": int(who.id), "t": world.time, "c": 0}
	world.index_structures(defs)
	world.record("raze_begun", [who.id], {"place": place, "n": list.size()}, true)
	return ""


## The village is gone: struck off, its people scattered or yielded, its friends remembering.
static func _razed(world, defs, by, place: String) -> void:
	var pe = world.entities.get(int(world.place_ids.get(place, -1)))
	if pe == null:
		return
	pe.ai["razed"] = {"t": world.time, "by": int(by.id)}
	var survivors: Array = Places.members(world, place).duplicate()
	var razed_ids := {}
	for m in survivors:
		razed_ids[m.id] = true
	# their friends and kin elsewhere remember it
	var told := {}
	for m in survivors:
		for b in Social.bonds_of(world, m.id):
			if not String(b.type) in ["friend", "parent", "partner"]:
				continue
			var o = world.entities.get(Social.other(b, m.id))
			if o == null or not o.alive or o.kind != "person" or razed_ids.has(o.id) or o.id == by.id or told.has(o.id):
				continue
			told[o.id] = true
			Social.shift(world, o.id, by.id, -FRIENDS_REMEMBER)
	var to := Places.home_id(world, by)
	var can_yield: bool = to != "" and not Places.is_group_home(to) and world.place_ids.has(to) and to != place
	var fled := []
	var yielded := []
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	for m in survivors:
		if m.id == world.pc:
			continue   # (the player's own village razed: the player stays, to choose what to do)
		Lazy.l("res://sim/systems/combat.gd").leave_combat(world, m)
		if can_yield and world.rng.randf() < YIELD:
			Lazy.l("res://sim/systems/moving.gd").move(world, defs, m, to, "yielded")
			yielded.append(m.id)
		else:
			Social.shift(world, m.id, by.id, -SURVIVOR_ANGER)
			Groups.leave(world, m, place)
			fled.append(m)
	var data := {"place": place, "fled": fled.size(), "yielded": yielded.size()}
	if fled.size() >= 2 and world.rng.randf() < REVENGE:
		if Groups.found_band(world, defs, fled, {"revenge": int(by.id), "razed": place}):
			var g = Groups.group_of(world, fled[0])
			if g != null:
				Lazy.l("res://sim/systems/bands.gd").sworn(world, defs, g, by)   # 0.87: the razer their foe, each a grudge
				data["revenge"] = int(g.id)
	world.record("razed", [by.id], data, true)
	var Bands = Lazy.l("res://sim/systems/bands.gd")
	if Bands.salts(world, defs, by, place):   # 0.87: a band that razed it for a grudge salts its ground (NPC parity)
		Bands.razed_by(world, defs, by, place)


## How much `listener` dreads `razer_id` for a village razed (0..1, from what they have heard):
## Pacts.weigh reads it for tribute and fealty.
static func dread(world, listener, razer_id: int) -> float:
	if listener == null or listener.id == world.pc:
		return 0.0
	var n: float = Lazy.l("res://sim/systems/repute.gd").heard_as(world, listener, razer_id, "razer")
	return sqrt(clampf(n / 100.0, 0.0, 1.0))


# --- the bubble's firefighters -----------------------------------------------------------------

## The fire `e` would fight now ({name: fight_fire, score, structure}), else {}: only while
## something burns (one check a think otherwise).
static func npc_option(world, defs, e) -> Dictionary:
	if world.fires.is_empty() or e.pos == null or e.hostile or e.ai.has("raid") or e.ai.has("undead") or e.in_break:
		return NONE
	var best = null
	var bd := ALARM_WITHIN + 1
	for s in world.fires:
		var setter = world.entities.get(int(s.fire.by))
		if setter != null and _their_side(world, setter, e):
			continue
		var d := _dist(_rect(defs, s), e.pos)
		if d < bd:
			bd = d
			best = s
	if best == null:
		return NONE
	return {"name": "fight_fire", "score": FIGHT_SCORE, "structure": int(best.id)}


## Acting on it: to the fire, and beating at it (`fight_fire`), water fetched first if a store
## beside the way has some (never a walk for it).
static func act(world, defs, e, goal: Dictionary, AI) -> void:
	var s: Variant = structure(world, int(goal.get("structure", -1)))
	if s == null or not s.has("fire"):
		return
	if e.action != null and String(e.action.get("type", "")) == "fight_fire" and int(e.action.get("structure", -1)) == int(s.id):
		return
	if Fire.touches(defs, s, e.pos):
		AI._do(world, defs, e, {"type": "fight_fire", "structure": int(s.id)})
	else:
		AI._walk(world, defs, e, AI._beside(world, defs, s, e.pos))


## Command `fight_fire {structure}`: beat at a burning building beside you. "" or why not.
static func fight(world, defs, e, structure_id: int) -> String:
	var s: Variant = structure(world, structure_id)
	if s == null or not s.has("fire"):
		return "Nothing's burning there."
	if e.pos == null or not Fire.touches(defs, s, e.pos):
		return "Get beside the fire first."
	e.action = {"type": "fight_fire", "structure": int(s.id), "since": world.time}
	return ""


# --- the glow-lantern --------------------------------------------------------------------------

const CHARGE_MULT := 12.0       # a cast into the staff burns this many times the spell's own hours (0.97, the designer: "last a few days": Glimmer's 6 h -> 3 days; was 4)
const CHARGE_SPELLS := ["glimmer", "hearthglow"]

## The spell `e` would charge a glow-lantern with ("" none): the first of CHARGE_SPELLS they know.
static func charge_spell(defs, e) -> String:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	for sp in CHARGE_SPELLS:
		if defs.has("spells", sp) and Magic.knows_spell(defs, e, sp):
			return sp
	return ""


## Command `charge_lantern {structure, spell?}`: cast Hearthglow or Glimmer into a glow-lantern
## beside you: the cast's price as any cast's, the land strained as any cast strains it
## (Magic.pay), then it burns CHARGE_MULT x the spell's hours. "" or why not.
static func charge(world, defs, e, structure_id: int, spell := "") -> String:
	var s: Variant = structure(world, structure_id)
	if s == null or not bool(defs.get_def("structures", String(s.type)).get("burns", NONE).get("magic", false)):
		return "There's no glow-lantern there."
	if e.pos == null or not Fire.touches(defs, s, e.pos):
		return "Stand beside the glow-lantern."
	if spell == "":
		spell = charge_spell(defs, e)
	if spell == "" or not spell in CHARGE_SPELLS:
		return "It takes Hearthglow or Glimmer cast into it."
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var why: String = Magic.can_cast(world, defs, e, spell, e)
	if why != "":
		return why
	var d: Dictionary = defs.get_def("spells", spell)
	var was_lit := Fire.lit(s)
	if not Magic.pay(world, defs, e, spell, -1):
		world.record("lantern_charged", [e.id], {"structure": int(s.id), "spell": spell, "awry": true})
		return ""
	var per := float(defs.get_def("structures", String(s.type)).burns.fuel_per_hour)
	s["fuel"] = float(s.get("fuel", 0.0)) + CHARGE_MULT * float(d.effect.get("hours", 4)) * per
	world.record("lantern_charged", [e.id], {"structure": int(s.id), "spell": spell, "hours": Fire.hours_left(defs, s)})
	if not was_lit:
		world.index_structures(defs)
	return ""


# --- words -------------------------------------------------------------------------------------

## How a fire stands: "Smouldering: it can still be beaten out quickly." / "Burning fiercely; about
## half gone."
static func state_words(s: Dictionary) -> String:
	if not s.has("fire"):
		return ""
	var f: Dictionary = s.fire
	var gone := roundi(float(f.b) * 100.0)
	if int(f.c) == 0:
		return "Smouldering: beaten at now, it is soon out."
	var how := "Burning fiercely" if float(f.h) >= 0.7 else ("Burning" if float(f.h) >= 0.35 else "Burning low")
	return "%s; %s." % [how, "barely touched yet" if gone < 10 else ("about %d%% gone" % gone)]


## What water there is to hand for `e` fighting `s`.
static func water_words(world, defs, s: Dictionary, e) -> String:
	if _water_near(world, defs, s):
		return "Water's close by: it goes three times as fast."
	if Inventory.count(e.inventory, "water") > 0:
		return "Your water makes it three times as fast (one used each quarter hour)."
	return "No water to hand: it goes slower."
