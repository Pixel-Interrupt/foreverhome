extends RefCounted
## Wear, mending and ruin (0.47; playtest: "buildings should require repair over time. small
## contributions of original material types. over years. buildings that don't get repaired
## eventually become ruins, with a chance they contain non-perishable things the building
## contained. that way we can have 'dead' villages. ruins can be demolished but not rebuilt.
## demolishing ruins is a lot of work and yields no resources.").
##
## Condition: `condition` on a structure, per mille (FULL 1000 when it isn't there: every older
## world's buildings start sound). A kind with `wear` in the data loses FULL over `wear.years`
## of ordinary weather, a little more on a wet day and twice as much in a storm (SKY_MULT),
## once a day, live and in the day step alike (`day`). Whole points come as a running total at
## the rate (offset by the structure's id), not from the world's dice: the wear itself draws
## nothing. Words: sound (SOUND+), weathered, in need of repair (below WEATHERED), failing
## (below FAILING).
##
## What a worn building does (`property`): below WEATHERED a dwelling's walls keep less of their
## warmth (down to LEAST_KEPT at nothing) and its roof less of the weather; below FAILING the
## roof leaks (no weatherproofing: the rain comes in, food in it keeps as if outdoors). A store
## in need of repair spoils faster (`spoil_mult`, up to 1.5x). Comfort reads the same roof.
##
## Mending (`lay_mend`): a plan laid over the building (`on`, `mend: 1`): a tenth of its
## materials by kind (MEND_SHARE, at least one of each) and a tenth of its labour (MEND_LABOUR,
## half an hour at least), worked like any plan (delivered, claimed, helped: Building), and
## finished it puts back MEND_GAIN (to FULL at most). Anyone may mend anything that wears
## (a building of another village: its people think the better of the mender, THANKS); there's
## nothing to mend while it's sound. Households lay one for the worst of their buildings
## once it is in need of repair (`_households`, a mend at a time, before any new plan), so a
## lived-in village keeps its buildings up: the AI's own plan wants supply it and build it
## (both tiers), and the day step's `_build`. The player's home too (housemates see to it); a
## player living alone has it on the chore board and the building's sheet.
##
## Ruin (`fall`): at nothing it falls: to its `wear.ruin` kind where it stands (the same id and
## ground; `was` names what it was), or to nothing (a pen's hurdles, a rack). Those who slept
## there lose their beds (Places.settle_beds finds them another), its fire goes out, its plans
## lapse. What it kept: what spoils is lost, each other stack is under the rubble with chance
## SURVIVE (`left` on the ruin, counted by the ledger as anything stored is); the rest is lost,
## through the ledger. A fallen kind is searched (`search_ruin`, systems/ruins.gd) a stack at a
## time. It is remembered as taken down (Dismantle) so the map doesn't put it back on load.
##
## Clearing (`lay_clear`): a fallen ruin, or a plain ruin of the map's once picked over, can be
## cleared by a plan of labour alone (its `demolish_hours`, or the fallen building's own labour
## if more): a lot of work, and nothing comes of it but the ground (what was still under the
## rubble turns up in a pile). The map's named sites can't. Nothing is ever mended or built back
## from a ruin: build afresh on the cleared ground. Villagers clear one at home only when a
## building they want has no room (`clear_for`).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const FULL := 1000
const SOUND := 750           # at or above: sound
const WEATHERED := 500       # below: in need of repair (households mend it)
const FAILING := 250         # below: failing (the roof leaks)
const MEND_AT := WEATHERED
const MEND_GAIN := 500       # a mend puts back this much (to FULL at most)
const MEND_SHARE := 0.1      # of each of its materials
const MEND_LABOUR := 0.1     # of its labour
const MEND_MIN_HOURS := 0.5
const SURVIVE := 0.4         # chance each stack that won't spoil is still in the ruin
const LEAST_KEPT := 0.5      # a building at nothing keeps this share of its warmth and roof
const STORE_SPOIL_MOST := 1.5   # a store at nothing spoils food this much faster
const THANKS := 3.0          # each of another household thinks this much better of whoever mends theirs
const SKY_MULT := {"rain": 1.25, "snow": 1.25, "storm": 2.0}
const BURN_SURVIVE := 0.25   # 0.77: chance each stack that won't spoil comes through a fire (systems/burning.gd)
const REBUILD_SHARE := 0.6   # 0.77: a burned building raised again on its ruin: this share of its materials and labour
## 0.98 (empty_wear; the designer: buildings in a village nobody lives in wear faster): a map
## place with nobody living there wears its buildings x(1 + EMPTY_MOST x the share of
## EMPTY_RAMP_DAYS it has stood empty), so the first empty day is barely felt and a year on a
## hut that would stand twenty years untended stands five. Kept on the place entity as
## `ai.empty_since` (the day it was first seen empty, a whole number; gone when someone lives
## there again). An older world's empty village starts its ramp the first day it is seen.
## Ties and cost: the day's wear pass (the same running totals, a second share on top, as the
## weather's), Priorities.members for who lives where, Places.in_area for a place's buildings;
## a pass over the map's places a day, and in_area's list only for an empty place.
const EMPTY_MOST := 3.0
const EMPTY_RAMP_DAYS := 60

const NONE := {}


# --- the data ----------------------------------------------------------------------------------

static func wears(defs, type: String) -> bool:
	return defs.get_def("structures", type).has("wear")


static func fallen(defs, type: String) -> bool:
	return bool(defs.get_def("structures", type).get("fallen", false))


static func condition(s: Dictionary) -> int:
	return int(s.get("condition", FULL))


static func _days_a_year(defs) -> float:
	var cal: Dictionary = defs.config.calendar
	return float(cal.season_days) * float(cal.seasons.size())


## Per mille a day of ordinary weather.
static func per_day(defs, type: String) -> float:
	var d: Dictionary = defs.get_def("structures", type)
	if not d.has("wear"):
		return 0.0
	return float(FULL) / (float(d.wear.years) * _days_a_year(defs))


## "sound", "weathered", "in need of repair", "failing".
static func words(c: int) -> String:
	if c >= SOUND:
		return "sound"
	if c >= WEATHERED:
		return "weathered"
	if c >= FAILING:
		return "in need of repair"
	return "failing"


## How much of what it should give a building gives as it stands: 1 to WEATHERED, then down
## to LEAST_KEPT at nothing.
static func kept(c: int) -> float:
	if c >= WEATHERED:
		return 1.0
	return LEAST_KEPT + (1.0 - LEAST_KEPT) * float(maxi(0, c)) / float(WEATHERED)


## A structure's property as it stands: insulation and weatherproofing fall off with its
## condition, and a failing roof keeps none of the weather out. Anything else is the data's.
static func property(defs, s: Dictionary, prop: String) -> float:
	var v := float(defs.get_def("structures", s.type).get("properties", NONE).get(prop, 0.0))
	if v == 0.0 or not s.has("condition"):
		return v
	var c := condition(s)
	if c >= WEATHERED or not (prop == "insulation" or prop == "weatherproofing"):
		return v
	if prop == "weatherproofing" and c < FAILING:
		return 0.0
	return v * kept(c)


## A store's spoilage as it stands: x1 to WEATHERED, up to STORE_SPOIL_MOST at nothing.
static func spoil_mult(s: Dictionary) -> float:
	var c := condition(s)
	if c >= WEATHERED:
		return 1.0
	return 1.0 + (STORE_SPOIL_MOST - 1.0) * (1.0 - float(maxi(0, c)) / float(WEATHERED))


## What mending a `type` takes, item -> qty: a tenth of each of its materials, at least one.
static func mend_inputs(defs, type: String) -> Dictionary:
	var out := {}
	for inp in defs.get_def("structures", type).get("build", NONE).get("inputs", []):
		if int(inp.qty) > 0:
			out[String(inp.item)] = int(out.get(String(inp.item), 0)) + maxi(1, roundi(float(inp.qty) * MEND_SHARE))
	return out


static func mend_hours(defs, type: String) -> float:
	return maxf(MEND_MIN_HOURS, float(defs.get_def("structures", type).get("build", NONE).get("labour_hours", 0.0)) * MEND_LABOUR)


## Hours clearing a ruin takes: its kind's demolish_hours, or what the fallen building took to
## raise, whichever is more.
static func clear_hours(defs, s: Dictionary) -> float:
	var h := float(defs.get_def("structures", String(s.type)).get("demolish_hours", 0.0))
	var was := String(s.get("was", ""))
	if was != "" and defs.has("structures", was):
		h = maxf(h, float(defs.get_def("structures", was).get("build", NONE).get("labour_hours", 0.0)))
	return h


## A plan's own reckoning (Building asks): its materials, its hours.
static func plan_inputs(defs, plan: Dictionary) -> Dictionary:
	if plan.has("rebuild"):
		return rebuild_inputs(defs, String(plan.type))
	return mend_inputs(defs, String(plan.type)) if plan.has("mend") else {}


static func plan_hours(defs, plan: Dictionary) -> float:
	if plan.has("rebuild"):
		return rebuild_hours(defs, String(plan.type))
	if plan.has("mend"):
		return mend_hours(defs, String(plan.type))
	return float(plan.get("hours", 1))   # a clearing's, reckoned from its ruin when laid


## 0.77: what raising a burned `type` again on its ruin takes: REBUILD_SHARE of its materials.
static func rebuild_inputs(defs, type: String) -> Dictionary:
	var out := {}
	for inp in defs.get_def("structures", type).get("build", NONE).get("inputs", []):
		if int(inp.qty) > 0:
			out[String(inp.item)] = int(out.get(String(inp.item), 0)) + maxi(1, roundi(float(inp.qty) * REBUILD_SHARE))
	return out


static func rebuild_hours(defs, type: String) -> float:
	return maxf(MEND_MIN_HOURS, float(defs.get_def("structures", type).get("build", NONE).get("labour_hours", 0.0)) * REBUILD_SHARE)


## 0.77: whether `s` is a burned building's ruin that can be raised again (what it was still exists).
static func rebuildable(defs, s) -> bool:
	return s != null and int(s.get("burned", 0)) == 1 and defs.has("structures", String(s.get("was", "")))


static func is_wear_plan(plan: Dictionary) -> bool:
	return plan.has("mend") or plan.has("clear")


static func structure(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


## The mend or clearing laid over a structure, or null.
static func plan_on(world, structure_id: int):
	for pl in world.plans:
		if int(pl.get("on", -1)) == structure_id and is_wear_plan(pl):
			return pl
	return null


static func _rect(defs, s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", String(s.type)).footprint
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))


static func _label(defs, type: String) -> String:
	return String(defs.get_def("structures", type).get("label", type)).to_lower()


## The map place a structure belongs to ("" in the wilds).
static func place_of(world, s: Dictionary) -> String:
	return Lazy.l("res://sim/systems/hospitality.gd").place_of(world, s)


# --- the day -----------------------------------------------------------------------------------

## Once a day (Sim._life_day live, Chronicle.day in a skip): everything that wears wears; what
## reaches nothing falls; each household lays a mend for its worst building in need of one.
static func day(world, defs) -> void:
	var dn := Clock.day(world.time)
	var mult := float(SKY_MULT.get(String(world.weather.get("sky", "fair")), 1.0))
	var dpy := _days_a_year(defs)
	var fell := []
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own buildings only)
	var part: String = Night.part
	var skey: Dictionary = Night.structure_keys(world) if part != "" else {}
	var emptied: Dictionary = _emptied(world, dn)   # 0.98: structure id -> how much faster, for a village nobody lives in
	for s in world.structures:
		if part != "" and String(skey.get(int(s.id), Night.REST)) != part:
			continue
		var d: Dictionary = defs.get_def("structures", s.type)
		if not d.has("wear"):
			continue
		var rate: float = float(FULL) / (float(d.wear.years) * dpy)
		var phase := fposmod(float(int(s.id)) * 0.6180339887, 1.0)
		var loss := _points(rate, dn, phase)
		if mult > 1.0:   # the weather's share on top, on the days it comes
			loss += _points(rate * (mult - 1.0), dn, fposmod(phase + 0.5, 1.0))
		if not emptied.is_empty():
			var em: float = float(emptied.get(int(s.id), 1.0))
			if em > 1.0:   # 0.98: nobody lives there: the neglect's share on top
				loss += _points(rate * (em - 1.0), dn, fposmod(phase + 0.25, 1.0))
		var c := condition(s) - loss
		if c <= 0:
			s["condition"] = 0
			fell.append(s)
		elif loss > 0:
			s["condition"] = c
	for s in fell:
		fall(world, defs, s)
	_households(world, defs)


## 0.98 (empty_wear): how much faster each building of an empty map place wears today, by
## structure id ({} when every place is lived in), and each place's `empty_since` kept.
static func empty_mult(days_empty: int) -> float:
	return 1.0 + EMPTY_MOST * clampf(float(days_empty) / float(EMPTY_RAMP_DAYS), 0.0, 1.0)


static func _emptied(world, dn: int) -> Dictionary:
	var out := {}
	var Priorities = Lazy.l("res://sim/systems/priorities.gd")
	for place in world.map.places:
		var pid := String(place.id)
		if not world.place_ids.has(pid):
			continue
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe == null:
			continue
		if not Priorities.members(world, pid).is_empty():
			if pe.ai.has("empty_since"):
				pe.ai.erase("empty_since")
			continue
		if not pe.ai.has("empty_since"):
			pe.ai["empty_since"] = dn
		var m := empty_mult(dn - int(pe.ai.empty_since))
		if m <= 1.0:
			continue
		for s in Places.in_area(world, place.area):
			out[int(s.id)] = m
	return out


## Whole points of wear on day `day` at `rate` points a day: the day's share of a running total
## (offset by `phase`, the structure's own), so the points come at exactly the rate over the
## years and nothing is drawn.
static func _points(rate: float, day: int, phase: float) -> int:
	return int(floor(rate * float(day + 1) + phase)) - int(floor(rate * float(day) + phase))


## Each household with someone to see to it (not the player alone: theirs to say, from the
## sheet; in a skip the household sees to it all) mends the worst of its buildings in need.
static func _households(world, defs) -> void:
	var Priorities = Lazy.l("res://sim/systems/priorities.gd")
	var Night = Lazy.l("res://sim/systems/night.gd")
	var burned_at := {}   # 0.77: each place's first burned ruin with nothing laid over it (raised again before anything is mended)
	for s in world.structures:
		if s.has("burned") and rebuildable(defs, s) and plan_on(world, int(s.id)) == null:
			var bp := place_of(world, s)
			if bp != "" and not burned_at.has(bp):
				burned_at[bp] = s
	for place in world.map.places:
		var pid := String(place.id)
		if not world.place_ids.has(pid) or not Night.mine_place(pid):
			continue
		var people: Array = Priorities.members(world, pid)
		var by = null
		for o in people:
			if o.id != world.pc or world.skipping:
				by = o
				break
		if by == null:
			continue
		var home: Rect2i = place.area
		var worst = null
		var mending := false
		var burned = burned_at.get(pid)
		for s in Places.in_area(world, home):
			if not wears(defs, String(s.type)):
				continue
			if plan_on(world, int(s.id)) != null:
				mending = true
				break
			if condition(s) < MEND_AT and (worst == null or condition(s) < condition(worst)):
				worst = s
		if burned != null and not mending:
			lay_rebuild(world, defs, by, burned)
		elif not mending and worst != null:
			lay_mend(world, defs, by, worst)


# --- mending -----------------------------------------------------------------------------------

## Why `e` can't lay a mend over `s` ("" if they can).
static func mend_refusal(world, defs, e, s) -> String:
	if s == null:
		return "There's nothing built there."
	var label := _label(defs, String(s.type))
	if fallen(defs, String(s.type)) or defs.get_def("structures", String(s.type)).has("finds"):
		return "A ruin can't be mended: clear it, and build afresh."
	if not wears(defs, String(s.type)):
		return "The %s doesn't wear." % label
	if plan_on(world, int(s.id)) != null:
		return "The %s is being mended already." % label if plan_on(world, int(s.id)).has("mend") else "The %s is being cleared." % label
	if Lazy.l("res://sim/systems/upgrades.gd").plan_on(world, int(s.id)) != null:
		return "The %s is being raised: it'll stand new." % label
	if condition(s) >= SOUND:
		return "The %s is sound: nothing to mend yet." % label
	return ""


## Lays the mend over `s` for `e`. "" or why not.
static func lay_mend(world, defs, e, s) -> String:
	var why := mend_refusal(world, defs, e, s)
	if why != "":
		return why
	var plan := {"id": world.new_id(), "type": String(s.type), "pos": [int(s.pos[0]), int(s.pos[1])], "delivered": {}, "labour": 0.0,
			"on": int(s.id), "mend": 1}
	world.plans.append(plan)
	world.record("planned", [e.id], {"plan": plan.id, "type": String(s.type), "on": int(s.id), "mend": 1})
	return ""


## Labour on a mend or a clearing (Building.add_labour hands it here); true when done.
static func add_labour(world, defs, e, plan: Dictionary, seconds: int) -> bool:
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	plan.labour += seconds * Needs.work_capacity(defs, e)
	Lazy.l("res://sim/systems/work.gd").Share.credit(world, defs, e, float(seconds) / Clock.HOUR)   # 0.50: mending counts (systems/share.gd)
	Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, "construction", float(seconds) / Clock.HOUR)
	if plan.labour < plan_hours(defs, plan) * Clock.HOUR:
		return false
	for item in plan.delivered:   # the materials go into the walls
		world.ledger_change(item, -int(plan.delivered[item]))
	world.plans.erase(plan)
	var s = structure(world, int(plan.on))
	if plan.has("rebuild"):
		_rebuilt(world, defs, e, plan, s)
	elif plan.has("mend"):
		_mended(world, defs, e, plan, s)
	else:
		_cleared(world, defs, e, s)
	return true


static func _mended(world, defs, e, plan: Dictionary, s) -> void:
	if s == null or String(s.type) != String(plan.type):
		return   # (fallen meanwhile: the plan lapses when it does, so only a safety)
	var c: int = mini(FULL, condition(s) + MEND_GAIN)
	if c >= FULL:
		s.erase("condition")   # sound as new (as an older world's are)
	else:
		s["condition"] = c
	var data := {"structure": int(s.id), "type": String(s.type), "condition": c}
	var place := place_of(world, s)
	if place != "" and place != Places.home_id(world, e):
		var any := false
		for m in Lazy.l("res://sim/systems/raids.gd").members(world, place):
			if m.alive and m.id != e.id and not m.ai.has("undead"):
				Lazy.l("res://sim/systems/social.gd").shift(world, m.id, e.id, THANKS)
				any = true
		if any:
			data["thanked"] = 1
			data["place"] = place
	world.record("mended", [e.id], data, e.id == world.pc)
	e.ai["built_count"] = int(e.ai.get("built_count", 0)) + 1   # (a life goal of building counts it: systems/purpose.gd)


# --- 0.77: raising a burned building again ----------------------------------------------------

## Why `e` can't lay a rebuild over the burned ruin `s` ("" if they can).
static func rebuild_refusal(world, defs, e, s) -> String:
	if s == null:
		return "There's nothing there."
	if not rebuildable(defs, s):
		return "Only a burned building's ruin can be raised again."
	if plan_on(world, int(s.id)) != null:
		return "It's being raised again already." if plan_on(world, int(s.id)).has("rebuild") else "It's being cleared."
	return ""


## Lays the rebuild over the burned ruin `s`. "" or why not.
static func lay_rebuild(world, defs, e, s) -> String:
	var why := rebuild_refusal(world, defs, e, s)
	if why != "":
		return why
	var plan := {"id": world.new_id(), "type": String(s.was), "pos": [int(s.pos[0]), int(s.pos[1])], "delivered": {}, "labour": 0.0,
			"on": int(s.id), "mend": 1, "rebuild": 1}
	world.plans.append(plan)
	world.record("planned", [e.id], {"plan": plan.id, "type": String(s.was), "on": int(s.id), "rebuild": 1})
	return ""


## The rebuild is done: the ruin stands again as what it was, in place, sound; what lay in the
## rubble goes back into its store (a building without one leaves it as a pile).
static func _rebuilt(world, defs, e, plan: Dictionary, s) -> void:
	if s == null or not rebuildable(defs, s):
		return
	var to := String(s.was)
	var keep_id := int(s.id)
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var left: Array = s.get("left", [])
	s.clear()
	s["id"] = keep_id
	s["type"] = to
	s["pos"] = [at.x, at.y]
	var d: Dictionary = defs.get_def("structures", to)
	if d.has("burns"):
		s["fuel"] = 0.0
	if d.has("storage"):
		s["storage"] = left
	elif not left.is_empty():
		_pile(world, defs, at, left)
	var home = world.entities.get(world.homestead)   # no longer down
	if home != null and home.ai.has("taken_down"):
		home.ai.taken_down.erase("%s:%d,%d" % [to, at.x, at.y])
	world.index_structures(defs)
	world.record("rebuilt", [e.id], {"structure": keep_id, "type": to, "pos": [at.x, at.y]}, e.id == world.pc or place_of(world, s) == Places.home_id(world, world.pc_entity()))
	e.ai["built_count"] = int(e.ai.get("built_count", 0)) + 1


# --- ruin --------------------------------------------------------------------------------------

## `s` falls: to its ruin where it stands, or to nothing.
static func fall(world, defs, s: Dictionary, burned := false) -> void:   # (0.77 `burned`: burned down, systems/burning.gd)
	var d: Dictionary = defs.get_def("structures", String(s.type))
	var was := String(s.type)
	var to := String(d.get("wear", NONE).get("ruin", ""))
	if to != "" and not defs.has("structures", to):
		to = ""
	var rect := _rect(defs, s)
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	for o in world.living_people():   # their beds are gone (they settle elsewhere: Places.settle_beds)
		if o.bed != null and rect.has_point(o.bed):
			o.bed = null
	var left := []
	var lost := {}
	for st in s.get("storage", []):
		var id := String(st.item)
		if to != "" and not defs.get_def("items", id).has("spoilage") and world.rng.randf() < (BURN_SURVIVE if burned else SURVIVE):
			left.append(st)
		else:
			lost[id] = int(lost.get(id, 0)) + int(st.qty)
			world.ledger_change(id, -int(st.qty))
	# Plans on it lapse (a mend never finished); what was brought for them lies in the rubble.
	var brought := []
	for pl in world.plans.duplicate():
		if int(pl.get("on", -1)) != int(s.id):
			continue
		for item in pl.delivered:
			if int(pl.delivered[item]) > 0:
				Inventory.add(brought, String(item), int(pl.delivered[item]))
		world.plans.erase(pl)
		for o in world.living_people():
			if o.action != null and String(o.action.type) == "build" and int(o.action.get("plan", -1)) == int(pl.id):
				o.action = null
	var home = world.entities.get(world.homestead)   # remembered as down: the map doesn't put it back on load
	if home != null:
		var gone: Array = home.ai.get("taken_down", [])
		gone.append("%s:%d,%d" % [was, at.x, at.y])
		home.ai["taken_down"] = gone
	var place := place_of(world, s)
	if to == "":
		world.structures.erase(s)
		if not brought.is_empty():
			_pile(world, defs, at, brought)
	else:
		var keep_id := int(s.id)
		s.clear()
		s["id"] = keep_id
		s["type"] = to
		s["pos"] = [at.x, at.y]
		for st in brought:
			left.append(st)
		if not left.is_empty():
			s["left"] = left
		s["was"] = was
		if burned:
			s["burned"] = 1
	world.index_structures(defs)
	var data := {"structure": int(s.get("id", -1)), "type": was, "ruin": to, "lost": lost, "left": left.size(), "pos": [at.x, at.y]}
	if place != "":
		data["place"] = place
	var pc = world.pc_entity()
	world.record("burned_down" if burned else "fell", [], data, place != "" and pc != null and place == Places.home_id(world, pc))


static func _pile(world, defs, at: Vector2i, stacks: Array) -> void:
	var Commands = Lazy.l("res://sim/core/commands.gd")
	var pile = Commands.pile_at(world, defs, at)
	if pile == null and Commands.loose_kind(defs) != "":
		pile = world.add_structure(defs, Commands.loose_kind(defs), at)
	for st in stacks:
		if pile != null:
			pile.storage.append(st)
		else:
			world.ledger_change(String(st.item), -int(st.qty))   # (no pile kind in the data: lost)


## What a fallen ruin still holds under its rubble: [stack, ...].
static func left_in(s: Dictionary) -> Array:
	return s.get("left", [])


## A search of a fallen ruin (systems/ruins.gd): the next thing under the rubble into the pack,
## {item: qty}; {} when nothing's left.
static func search(world, defs, e, s: Dictionary) -> Dictionary:
	var left: Array = s.get("left", [])
	if left.is_empty():
		return {}
	var st: Dictionary = left.pop_front()
	if left.is_empty():
		s.erase("left")
	if not _merge(e.inventory, st):
		e.inventory.append(st)
	s["searched"] = int(s.get("searched", 0)) + 1
	world.record("searched_ruin", [e.id], {"what": "goods", "ruin": int(s.id), "site": String(s.type), "item": String(st.item), "qty": int(st.qty), "fallen": 1}, true)
	return {String(st.item): int(st.qty)}


static func _merge(into: Array, st: Dictionary) -> bool:
	for o in into:
		if String(o.item) == String(st.item) and int(o.get("q", 0)) == int(st.get("q", 0)):
			var n := int(o.qty) + int(st.qty)
			o.spoil = (float(o.get("spoil", 0.0)) * int(o.qty) + float(st.get("spoil", 0.0)) * int(st.qty)) / float(maxi(1, n))
			o.qty = n
			return true
	return false


# --- clearing ruins ------------------------------------------------------------------------------

## Whether a structure is a ruin that may be cleared at all: a fallen building, or one of the
## map's plain ruins (not a named site).
static func clearable(defs, s: Dictionary) -> bool:
	var d: Dictionary = defs.get_def("structures", String(s.type))
	return d.has("demolish_hours") and (bool(d.get("fallen", false)) or (d.has("finds") and not d.has("told_as")))


## Why `e` can't lay a clearing over `s` ("" if they can).
static func clear_refusal(world, defs, e, s) -> String:
	if s == null:
		return "There's nothing there."
	var d: Dictionary = defs.get_def("structures", String(s.type))
	var label := _label(defs, String(s.type))
	if not clearable(defs, s):
		if d.has("finds"):
			return "The %s is older than anyone's memory: it isn't yours to clear away." % label
		return "That isn't a ruin: take it down (Here → Take something down)." if d.has("build") else "That can't be cleared."
	if d.has("finds") and not Lazy.l("res://sim/systems/ruins.gd").picked_over(defs, s):
		return "Search it first: there may be something left in it."
	if plan_on(world, int(s.id)) != null:
		return "The %s is being cleared already." % label
	var place := place_of(world, s)
	if place != "" and place != Places.home_id(world, e):
		for m in Lazy.l("res://sim/systems/raids.gd").members(world, place):
			if m.alive and m.id != e.id:
				return "That's %s's ground: theirs to clear." % Places.mid(world, place)
	return ""


static func lay_clear(world, defs, e, s) -> String:
	var why := clear_refusal(world, defs, e, s)
	if why != "":
		return why
	var plan := {"id": world.new_id(), "type": String(s.type), "pos": [int(s.pos[0]), int(s.pos[1])], "delivered": {}, "labour": 0.0,
			"on": int(s.id), "clear": 1, "hours": ceili(clear_hours(defs, s))}
	world.plans.append(plan)
	world.record("planned", [e.id], {"plan": plan.id, "type": String(s.type), "on": int(s.id), "clear": 1})
	return ""


static func _cleared(world, defs, e, s) -> void:
	if s == null:
		return
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var data := {"type": String(s.type), "was": String(s.get("was", "")), "pos": [at.x, at.y]}
	var left: Array = s.get("left", [])
	var stone: int = Lazy.l("res://sim/systems/stone.gd").left_in(defs, s)
	if stone > 0:   # 1.5 (ruin_salvage): the stone nobody had picked out of it yet
		left = left.duplicate(true)
		Inventory.add(left, "stone", stone)
		world.ledger_change("stone", stone)
		data["stone"] = stone
	world.structures.erase(s)
	var home = world.entities.get(world.homestead)   # (the map's own ruin doesn't come back on load)
	if home != null:
		var gone: Array = home.ai.get("taken_down", [])
		var key := "%s:%d,%d" % [String(s.type), at.x, at.y]
		if not key in gone:
			gone.append(key)
			home.ai["taken_down"] = gone
	if not left.is_empty():
		_pile(world, defs, at, left)   # what was still under the rubble comes to light (1.5: and a share of its stone)
		data["found"] = left.size()
	world.index_structures(defs)
	world.record("cleared", [e.id], data, e.id == world.pc)
	e.ai["built_count"] = int(e.ai.get("built_count", 0)) + 1


## A household short of ground for a building it wants clears a ruin at home: the first fallen
## ruin there (by id) with nothing on it. "" when one was laid.
static func clear_for(world, defs, e, home: Rect2i) -> String:
	var best = null
	for s in Places.in_area(world, home):
		if fallen(defs, String(s.type)) and plan_on(world, int(s.id)) == null and home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) \
				and (best == null or int(s.id) < int(best.id)):
			best = s
	if best == null:
		return "no ruin to clear"
	return lay_clear(world, defs, e, best)


# --- words -------------------------------------------------------------------------------------

## "Weathered (62%)": how it stands.
static func condition_words(s: Dictionary) -> String:
	var c := condition(s)
	var w := words(c)
	return "%s%s (%d%%)" % [w.substr(0, 1).to_upper(), w.substr(1), roundi(float(c) / 10.0)]


## What a mend takes, in words: "2 poles and 3 thatch".
static func mend_words(defs, type: String) -> String:
	return Lazy.l("res://sim/systems/building.gd").materials_words(defs, mend_inputs(defs, type))


## How long it has before it falls, untended, in ordinary weather: "about 6 years" / "about 40 days".
static func time_left_words(defs, s: Dictionary) -> String:
	var r := per_day(defs, String(s.type))
	if r <= 0.0:
		return ""
	var days := float(condition(s)) / r
	if days >= _days_a_year(defs):
		var y := roundi(days / _days_a_year(defs))
		return "about %d year%s" % [y, "" if y == 1 else "s"]
	var dd := maxi(1, roundi(days))
	return "about %d day%s" % [dd, "" if dd == 1 else "s"]


## "Mend the hut" / "Clear the ruined hut": a wear plan's name.
static func plan_words(defs, plan: Dictionary) -> String:
	if plan.has("rebuild"):
		return "Raise the %s again" % _label(defs, String(plan.type))
	return ("Mend the %s" if plan.has("mend") else "Clear the %s") % _label(defs, String(plan.type))
