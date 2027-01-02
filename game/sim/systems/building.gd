extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Building from plans (design 4.10a): the player places a plan for a structure; its
## materials are delivered from the pack; then labour-hours are worked on it while time
## runs. The labour belongs to the plan, not to a person, so anyone can add to it (others
## help from M4). When done, the structure stands.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")


## Why a structure can't be planned with its top-left at pos ("" if it can).
static func placement_problem(world, defs, type: String, pos: Vector2i) -> String:
	var d: Dictionary = defs.get_def("structures", type)
	if d.is_empty() or not d.has("build"):
		return "That can't be built."
	if d.has("bridge"):   # 0.44: over water, a span from the tile tapped (systems/bridges.gd)
		return Lazy.l("res://sim/systems/bridges.gd").problem(world, defs, type, pos)
	if bool(d.get("gate", false)):   # 0.95: on a wall's tile, or on open ground in a wall's line
		return gate_problem(world, defs, pos)
	if d.has("caps") and world.structure_at(pos) != null:   # 1.5 (wall_end_caps): on a wall of its own kind (on open ground, as anything else)
		return cap_problem(world, defs, String(d.caps), pos)
	if bool(d.get("chest", false)):   # 0.99: inside a dwelling or a roofed store (systems/chest.gd)
		return Lazy.l("res://sim/systems/chest.gd").spot_refusal(world, defs, pos)
	var fp: Array = d.footprint
	var season_why := season_refusal(world, defs, type)   # 0.54: a planting, in spring or autumn only (0.94: spring only)
	if season_why != "":
		return season_why
	var grounds: Array = d.build.get("on", NONE_LIST)   # 0.54 (systems/saplings.gd): a planting only on grass or meadow
	var clear_of: Array = d.build.get("clear_of", NONE_LIST)   # 0.57: a field never on woods, stumps or bushes
	var works_on: Array = d.get("works_on", NONE_LIST)   # 0.83.3: a quarry stands on the stone it works (Buildings.works_ground)
	var on_stone := false
	var makeshift_ok := bool(d.get("makeshift", false)) and not d.has("caps")   # 1.3 (pit_allows): tents, torches, campfires, and the like: not buildings
	for dy in fp[1]:
		for dx in fp[0]:
			var p := pos + Vector2i(dx, dy)
			var stone: bool = not works_on.is_empty() and world.map.in_bounds(p) and works_on.any(func(t): return world.map.has_tag(p, String(t)))
			on_stone = on_stone or stone
			if not world.map.walkable(p) and not stone:   # (a quarry may stand over the rock face itself)
				return "It has to stand on open ground."
			if world.map.in_bounds(p) and world.map.has_tag(p, "spoil") and not makeshift_ok and not stone:   # (1.3 pit_head: a quarry over a pit's edge, as over a rock face)   # 1.2 (ground_wreck, systems/spoil.gd): dug-out ground bears no building; 1.3 (pit_allows): a camp thing (`makeshift`) stands there
				return "No building will stand on dug-out ground."
			var there = world.structure_at(p)
			if (there != null and not (grounds.is_empty() and is_planting(defs, there))) or plan_at(world, defs, p) != null:   # 0.99 (playtest: "I can't build buildings on top of tree saplings and new bushes"): a young planting is built over, cleared as it goes up (`clear_plantings`)
				return "Something is already there."
			if not clear_of.is_empty():
				var cw := clear_refusal(world, defs, p, clear_of)
				if cw != "":
					return cw
			if not grounds.is_empty():
				if not world.map.in_bounds(p) or not world.map.terrain_at(p) in grounds:
					return "It has to be planted on %s." % _ground_words(defs, grounds)
				if Lazy.l("res://sim/systems/paths.gd").at(world, p) != "":
					return "Not on a path: it would never take in the trodden earth."
	if not works_on.is_empty() and not on_stone and not Lazy.l("res://sim/systems/buildings.gd")._ground_by(world, Rect2i(pos, Vector2i(int(fp[0]), int(fp[1]))), works_on):   # (1.7: or touches it)   # 0.83.3 (playtest: "Build quarry on at least 1 stone tile to get the benefits. Prevent building elsewhere.")
		return "%s has to stand on or beside %s." % [_a_label(d), _ground_words(defs, _stone_terrains(defs, works_on))]
	if d.has("raft"):   # 0.62: at the water's edge (systems/rafts.gd)
		var rw: String = Lazy.l("res://sim/systems/rafts.gd").placement_refusal(world, defs, type, pos)
		if rw != "":
			return rw
	if not bool(d.get("grave", false)):   # 0.48: a burial ground's block is kept for the dead
		var why: String = Lazy.l("res://sim/systems/graves.gd").ground_refusal(world, Rect2i(pos, Vector2i(int(fp[0]), int(fp[1]))))
		if why != "":
			return why
	return ""


const NONE_LIST := []


## 0.95 (the designer: "built ON a palisade or stone wall tile, so if you build a palisade somewhere
## and want to let people in at that point later, you can; also on open ground in a wall's line"):
## why a gate can't go at `pos`, or "".
static func gate_problem(world, defs, pos: Vector2i) -> String:
	if not world.map.walkable(pos):
		return "It has to stand on open ground or a wall."
	if world.gate_at(pos) != null:
		return "There's a gate there already."
	if plan_at(world, defs, pos) != null:
		return "Something is already planned there."
	var s = world.structure_at(pos)
	if s != null:
		var sd: Dictionary = defs.get_def("structures", String(s.type))
		return "" if sd.has("cover") and not sd.has("caps") else "Something is already there."   # (1.5: not through a wall's post)
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = pos + off
		if world.map.walled(n) or world.gate_at(n) != null:
			return Lazy.l("res://sim/systems/graves.gd").ground_refusal(world, Rect2i(pos, Vector2i.ONE))
	return "A gate goes in a wall: on a palisade or stone wall, or beside one in its line."


## 1.5 (wall_end_caps; the designer: "let them be built on top of existing walls (of the same type) as
## well as on empty tile"): why a post for `wall`s can't go on what stands at `pos`, or "".
static func cap_problem(world, defs, wall: String, pos: Vector2i) -> String:
	var sd: Dictionary = defs.get_def("structures", String(world.structure_at(pos).type))
	if sd.has("caps"):
		return "One stands there already."
	if plan_at(world, defs, pos) != null:
		return "Something is already planned there."
	if String(sd.get("turned", sd.get("id", ""))) == wall:
		return ""
	return "It goes on a %s, or on open ground." % String(defs.get_def("structures", wall).label).to_lower() if sd.has("cover") else "Something is already there."


## "A quarry works" from a label ("Quarry works").
static func _a_label(d: Dictionary) -> String:
	var l := String(d.get("label", "It"))
	return "A " + l.to_lower() if l != "It" else l


## 0.83.3: the terrains bearing any of `tags` (a quarry's rock: rock, an ore outcrop, rubble), in the data's order.
static func _stone_terrains(defs, tags: Array) -> Array:
	var out := []
	for t in defs.listed("terrain"):
		var td: Dictionary = defs.get_def("terrain", t)
		if td.get("tags", NONE_LIST).any(func(x): return String(x) in tags):
			out.append(t)
	return out


## 0.57 (playtest: "I should have to rip up stumps and bushes before I can drop a field there"):
## why ground tagged with one of `tags` (a field's `build.clear_of`: forest, so woods, stumps and
## berry thickets) can't be built on until it's cleared, in words that say how ("" if it's clear).
## The same for everyone: villagers' sites (Priorities.site_for) pass over it the same way.
static func clear_refusal(world, defs, p: Vector2i, tags: Array) -> String:
	for t in tags:
		if not world.map.has_tag(p, String(t)):
			continue
		if world.map.has_tag(p, "berries"):
			return "Berry bushes grow here: grub them out first (Do → Grub out the bush)."
		if world.map.has_tag(p, "fruit"):   # 1.5 (systems/orchard.gd)
			return "A fruit tree grows here: fell it first (Do → Fell the fruit tree)."
		if world.map.has_tag(p, "forest"):
			if Work.depleted(world, p, "fell_timber"):
				return "Stumps here: grub them out first (Do → Grub out stumps)."
			return "Trees stand here: fell them and grub out the stumps first."
		return "The ground here has to be cleared first."
	return ""

## 0.54: why a planting (`build.seasons`) can't be laid out or worked on now ("" if it can):
## frozen ground in winter, summer-dry ground in summer.
static func season_refusal(world, defs, type: String) -> String:
	var seasons: Array = defs.get_def("structures", type).get("build", {}).get("seasons", NONE_LIST)
	if seasons.is_empty():
		return ""
	var now := Clock.season(world.time, defs.config.calendar)
	if now in seasons:
		return ""
	var ground: String = {"winter": "The ground is frozen", "summer": "The ground is summer-dry", "autumn": "It's autumn"}.get(now, "It isn't the season")
	return "%s: plant in %s." % [ground, Work.list_words(seasons)]


## "grass or meadow"
static func _ground_words(defs, grounds: Array) -> String:
	var words := []
	for t in grounds:
		words.append(String(defs.get_def("terrain", String(t)).get("label", t)).to_lower())
	if words.size() <= 1:
		return "" if words.is_empty() else String(words[0])
	return Words.or_list(words)


## 0.96 (check_vil093: a pen and a god's sticks went up on meeting places once the world's draws
## moved): whether a building of `type` at `pos` would stand on a village's meeting place
## (Priorities._meeting about its area's centre). Graves, piles, and plantings are not buildings
## here. Only tiles of village ground are looked at, so it costs nothing elsewhere.
static func _on_a_green(world, defs, type: String, pos: Vector2i) -> bool:
	var d: Dictionary = defs.get_def("structures", type)
	if bool(d.get("grave", false)) or bool(d.get("loose", false)) or d.has("grows"):
		return false
	var fp: Array = d.get("footprint", [1, 1])
	var Pri = null
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			var p := pos + Vector2i(dx, dy)
			if not world.map.in_bounds(p) or world.map.terrain_at(p) != "village_ground":
				continue
			if Pri == null:
				Pri = Lazy.l("res://sim/systems/priorities.gd")
			for pid in world.place_ids:
				var a: Rect2i = Lazy.l("res://sim/systems/places.gd").area(world, String(pid))
				if a.has_point(p) and Pri._meeting(world, p, Lazy.l("res://sim/systems/places.gd").base_area(world, String(pid)).get_center()):
					return true
	return false


static func place(world, defs, type: String, pos: Vector2i, by := -1) -> String:
	if defs.get_def("structures", type).has("bridge"):   # 0.44: a section a tile, bank to bank
		return Lazy.l("res://sim/systems/bridges.gd").place(world, defs, type, pos, by)
	var why := placement_problem(world, defs, type, pos)
	if why != "":
		return why
	if by >= 0 and by != world.pc and _on_a_green(world, defs, type, pos):   # 0.96: no villager's plan on a village's meeting place, whichever planner chose the spot
		return "That's the village's meeting place."
	var plan := {"id": world.new_id(), "type": type, "pos": [pos.x, pos.y], "delivered": {}, "labour": 0.0}
	var gw := ground_work(world, defs, type, pos)   # 0.91.1: trees and bushes under it are cleared as it goes up
	if int(gw.minutes) > 0:
		plan[TREES] = int(gw.minutes)
	if int(defs.get_def("structures", type).get("god_shrine", 0)) > 0:   # 0.81: a shrine is to one god (systems/gods.gd)
		var g: String = Lazy.l("res://sim/systems/gods.gd").god_for_plan(world, defs, by)
		if g == "":
			return "You follow no god: choose one on your Character sheet first." if by == world.pc else "Nobody here follows a god to raise it to."
		plan["god"] = g
	if by >= 0:
		plan["by"] = by   # 0.86: who laid it (a plan the player laid is never given up for them: systems/supply.gd)
	world.plans.append(plan)
	world.record("planned", [by] if by >= 0 else [], {"plan": plan.id, "type": type})
	return ""


## 0.44: whether a plan is a home's to finish: laid in its area, or laid for it (a bridge
## section carries the `home` it was laid for: the river may run past the home's edge).
static func of_home(world, pl: Dictionary, home: Rect2i) -> bool:
	if home.size == Vector2i.ZERO:
		return false
	if Lazy.l("res://sim/systems/places.gd").on_outskirts(world, home, Vector2i(pl.pos[0], pl.pos[1])):   # 0.45: or just outside it
		return true
	# 0.61 (playtest: building a bridge across a river far from home, "villagers from my homestead
	# started teleporting to me... and then walked home"): a plan laid for the home past its edge
	# (a bridge: Bridges.place tags it with the layer's home) is the household's only within
	# HOME_PLAN_REACH of its area. Further off it is its layer's own: the household doesn't
	# fetch for it or build it (away, their hour there costs no walk), so they aren't set down
	# beside it when the player's bubble reaches them.
	if not pl.has("home") or Lazy.l("res://sim/systems/places.gd").area(world, String(pl.home)) != home:
		return false
	return home.grow(HOME_PLAN_REACH).has_point(Vector2i(int(pl.pos[0]), int(pl.pos[1])))


const HOME_PLAN_REACH := 30   # tiles past the area's edge: a bridge over the home's own river, not one across the map


static func plan_at(world, defs, p: Vector2i):
	for pl in world.plans:
		var fp: Array = defs.get_def("structures", pl.type).footprint
		if Rect2i(pl.pos[0], pl.pos[1], fp[0], fp[1]).has_point(p):
			return pl
	return null


static func get_plan(world, id: int):
	for pl in world.plans:
		if pl.id == id:
			return pl
	return null


## The nearest plan the person is standing on or next to, or null.
static func plan_near(world, defs, e):
	for pl in world.plans:
		if beside_plan(defs, pl, e):
			return pl
	return null


## 0.63: whether `e` stands on or beside plan `pl` (diagonals count).
static func beside_plan(defs, pl: Dictionary, e) -> bool:
	if e.pos == null:
		return false
	var fp: Array = defs.get_def("structures", pl.type).footprint
	return Rect2i(pl.pos[0] - 1, pl.pos[1] - 1, fp[0] + 2, fp[1] + 2).has_point(e.pos)


## 0.63 (playtest: a plan just placed beside you was buried under the gathering rows): every plan
## `e` stands on or beside, the newest first (the one just laid out leads); 1.5 (underfoot_first): what
## they stand on before what they are beside.
static func plans_near(world, defs, e) -> Array:
	var out := []
	for pl in world.plans:
		if beside_plan(defs, pl, e):
			out.append(pl)
	out.sort_custom(func(a, b): return int(a.id) > int(b.id))
	return Lazy.l("res://sim/systems/places.gd").underfoot_first(defs, out, e.pos) if e.pos != null else out


## Materials still to deliver: item -> qty.
static func missing(defs, plan: Dictionary) -> Dictionary:
	var out := {}
	if plan.has("regrave"):   # 0.97: a burial ground's move is labour alone (systems/graves.gd)
		return {}
	if plan.has("from") or plan.has("mend") or plan.has("clear"):   # 0.46: an upgrade's own reckoning (0.47: a mend's, a clearing's)
		var all := inputs_of(defs, plan)
		for item in all:
			var m: int = int(all[item]) - int(plan.delivered.get(item, 0))
			if m > 0:
				out[item] = m
		return out
	for inp in defs.get_def("structures", plan.type).build.inputs:
		var n: int = inp.qty - int(plan.delivered.get(inp.item, 0))
		if n > 0:
			out[inp.item] = n
	return out


## Everything a plan takes, item -> qty: its building's inputs, or (0.46) for an upgrade raised
## over a standing building, the better kind's less what the old one gives (systems/upgrades.gd).
static func inputs_of(defs, plan: Dictionary) -> Dictionary:
	if plan.has("regrave"):   # 0.97: a burial ground's move takes nothing but work
		return {}
	if plan.has("mend") or plan.has("clear"):   # 0.47: a tenth of its materials, or none (systems/wear.gd)
		return Lazy.l("res://sim/systems/wear.gd").plan_inputs(defs, plan)
	if plan.has("from"):
		return Lazy.l("res://sim/systems/upgrades.gd").inputs(defs, String(plan.from), String(plan.type))
	var out := {}
	for inp in defs.get_def("structures", plan.type).build.inputs:
		out[inp.item] = int(out.get(inp.item, 0)) + int(inp.qty)
	return out


## The hours of labour a plan takes at full strength (0.46: an upgrade's are fewer).
static func labour_of(defs, plan: Dictionary) -> float:
	if plan.has("mend"):   # 0.47 (systems/wear.gd; 0.77: a rebuild's hours too)
		return Lazy.l("res://sim/systems/wear.gd").plan_hours(defs, plan)
	if plan.has("clear") or plan.has("regrave"):   # (its hours were reckoned from the ruin when it was laid; 0.97: a burial ground's move, from its graves)
		return float(plan.get("hours", 1))
	if plan.has("from"):
		return Lazy.l("res://sim/systems/upgrades.gd").labour_hours(defs, String(plan.from), String(plan.type))
	return float(defs.get_def("structures", plan.type).build.labour_hours) + float(plan.get(TREES, 0)) / 60.0   # 0.91.1: and the trees under it


## Hands over what the plan still needs from the person's pack.
static func deliver(world, defs, e, plan: Dictionary, more: Array = []) -> void:   # 0.46: `more`, other stacks to draw on (the day step: every store at home)
	var given := {}
	var need := missing(defs, plan)
	if need.is_empty():
		return   # 0.45 (speed): all delivered (the day step asked every member, every day of the labour)
	var sources := delivery_sources(world, defs, e, plan, more)
	var own := _own_sources(world, defs, e, plan, sources, more)   # 0.84: which of them are the deliverer's own to give
	var brought := 0.0
	for item in need:
		var got := 0
		for i in sources.size():
			if got < int(need[item]):
				var n := int(Inventory.take(sources[i], item, int(need[item]) - got).qty)
				got += n
				if own[i] and n > 0:
					brought += n * Lazy.l("res://sim/systems/trade.gd").base_worth(defs, item)
		if got > 0:
			plan.delivered[item] = int(plan.delivered.get(item, 0)) + got
			given[item] = got
	if brought > 0.0:
		hand(plan, e, 0, roundi(brought))
	# 0.91 (the designer: "a pile dropped on the ground then used up by construction leaves an empty,
	# blank tile instead of ground"): a pile the plan took the last of goes, as one emptied by hand does
	for i in range(1, sources.size()):
		if not given.is_empty() and (sources[i] as Array).is_empty():
			Lazy.l("res://sim/core/commands.gd").clear_empty_piles(world, defs)
			break
	if not given.is_empty():
		world.record("delivered", [e.id], {"plan": plan.id, "items": given})
		if e.id == world.pc and e.ai.has("promise"):   # 0.63: and what the player brings for it
			var n := 0
			for k in given:
				n += int(given[k])
			Lazy.l("res://sim/systems/offers.gd").worked(e, plan, 0, n)


## What a delivery draws on, in order: the pack, then anything kept beside the plan or the
## builder (0.15: a pile, a store; 0.22: never another household's for the player), then `more`.
static func delivery_sources(world, defs, e, plan: Dictionary, more: Array = []) -> Array:
	var fp: Array = defs.get_def("structures", plan.type).footprint
	var reach := Rect2i(plan.pos[0] - 1, plan.pos[1] - 1, fp[0] + 2, fp[1] + 2)
	var sources := [e.inventory]
	for s in world.structures:  # 0.15: and from anything kept beside the plan or the builder (a pile, a store)
		if not s.has("storage") or bool(defs.get_def("structures", s.type).get("chest", false)):   # (0.99: never from a chest: its owner takes out what they mean to use)
			continue
		var sfp: Array = defs.get_def("structures", s.type).footprint
		var srect := Rect2i(s.pos[0], s.pos[1], sfp[0], sfp[1])
		if reach.intersects(srect) or (e.pos != null and srect.grow(1).has_point(e.pos)):
			if e.id == world.pc and Lazy.l("res://sim/systems/theft.gd").owner(world, defs, s, e) != "":
				continue  # 0.22: another household's store isn't building material
			sources.append(s.storage)
	for stacks in more:
		if not stacks in sources:
			sources.append(stacks)
	return sources


## 0.84: for each of `sources` (delivery_sources' list), whether what comes from it is `e`'s own
## to give, so counts as their share of the plan: their pack, the stores `more` names (the day
## step's: their home's), a loose pile (dropped there to carry in trips), or a store of their own
## household. Not another household's store beside the plan: that is the household's own stuff.
static func _own_sources(world, defs, e, plan: Dictionary, sources: Array, more: Array) -> Array:
	var out := []
	out.resize(sources.size())
	out.fill(false)
	if sources.is_empty():
		return out
	out[0] = true   # (the pack: delivery_sources puts it first)
	if sources.size() == 1:
		return out   # (speed: nothing beside the plan, nothing from home)
	var fp: Array = defs.get_def("structures", plan.type).footprint
	var reach := Rect2i(plan.pos[0] - 1, plan.pos[1] - 1, fp[0] + 2, fp[1] + 2)
	var mine := ""
	for s in world.structures:
		if not s.has("storage"):
			continue
		var i := -1
		for j in range(1, sources.size()):
			if is_same(sources[j], s.storage):
				i = j
				break
		if i < 0:
			continue
		var sd: Dictionary = defs.get_def("structures", s.type)
		if bool(sd.get("loose", false)):
			out[i] = true
			continue
		if mine == "":
			mine = "?" + Lazy.l("res://sim/systems/places.gd").home_id(world, e)
		var sfp: Array = sd.footprint
		if mine != "?" and Lazy.l("res://sim/systems/places.gd").area(world, mine.substr(1)).intersects(Rect2i(s.pos[0], s.pos[1], sfp[0], sfp[1])):
			out[i] = true
	for j in range(1, sources.size()):
		for stacks in more:
			if is_same(sources[j], stacks):
				out[j] = true
	return out


## 0.84 (the designer: "regard should improve proportional to how much I spend on building
## something for another village"): what each has put into a plan, kept on it as
## `hands` {"<id>": [labour seconds at their capacity, plentiful worth of what they brought]},
## whole numbers (the codec carries it). Kindness.built_for thanks each by their share.
static func hand(plan: Dictionary, e, seconds: int, worth: int) -> void:
	if seconds <= 0 and worth <= 0:
		return
	if not plan.has("hands"):
		plan["hands"] = {}
	var k := str(e.id)
	var h: Array = plan.hands.get(k, [0, 0])
	plan.hands[k] = [int(h[0]) + maxi(0, seconds), int(h[1]) + maxi(0, worth)]


## 0.68 (playtest: Do → Work on it should say which materials are covered): how many of `item`
## a delivery by `e` now would find (delivery_sources: the pack and what's kept beside).
static func on_hand(world, defs, e, plan: Dictionary, item: String) -> int:
	var n := 0
	for stacks in delivery_sources(world, defs, e, plan):
		n += Inventory.count(stacks, item)
	return n


static func start(world, defs, e, plan_id: int) -> String:
	var plan = get_plan(world, plan_id)
	if plan == null:
		return "That plan is gone."
	if not beside_plan(defs, plan, e):   # 0.63: any plan beside them (it was only the first in the list)
		return "Walk to the plan first."
	var season_why := season_refusal(world, defs, String(plan.type))   # 0.54: a planting waits for its season
	if season_why != "":
		return season_why
	deliver(world, defs, e, plan)
	var need := missing(defs, plan)
	if not need.is_empty():
		return "It still needs %s." % materials_words(defs, need)
	e.action = {"type": "build", "plan": plan.id}
	return ""


static func tick(world, defs, e, seconds: int) -> void:
	var plan = get_plan(world, int(e.action.plan))
	if plan == null or add_labour(world, defs, e, plan, seconds):
		e.action = null


## Labour on a plan (from either tier); true when that finished it.
static func add_labour(world, defs, e, plan: Dictionary, seconds: int) -> bool:
	if e.id == world.pc and e.ai.has("pledge"):   # 0.59: hours on a plan the player offered a village (systems/services.gd)
		Lazy.l("res://sim/systems/services.gd").labour(world, e, plan, seconds)
	if e.id == world.pc and e.ai.has("promise"):   # 0.63: a hand promised with this plan counts the player's own hours (Offers.kept)
		Lazy.l("res://sim/systems/offers.gd").worked(e, plan, seconds, 0)
	# 0.85 (systems/tools.gd BUILD): a hammer held makes the labour go quicker (its `builds`)
	var T = Lazy.l("res://sim/systems/tools.gd")
	T.take_up(defs, e, T.BUILD_D)
	var hm: float = T.mult(defs, e, T.BUILD_D)
	T.hammer_wear(world, defs, e, seconds)   # 1.2 (tools_wear): the hammer wears with the hours
	if plan.has("mend") or plan.has("clear"):   # 0.47: a mend or a clearing (systems/wear.gd)
		return Lazy.l("res://sim/systems/wear.gd").add_labour(world, defs, e, plan, roundi(seconds / hm))
	if plan.has("regrave"):   # 0.97: moving a burial ground (systems/graves.gd)
		return Lazy.l("res://sim/systems/graves.gd").move_labour(world, defs, e, plan, roundi(seconds / hm))
	var d: Dictionary = defs.get_def("structures", plan.type)
	var did: float = seconds * Needs.work_capacity(defs, e) / hm
	hand(plan, e, roundi(minf(did, maxf(0.0, labour_of(defs, plan) * Clock.HOUR - plan.labour))), 0)   # 0.84: their share of it (Kindness.built_for), no more than it still wanted
	plan.labour += did
	Work.Share.credit(world, defs, e, float(seconds) / Clock.HOUR)   # 0.50: work for the household (systems/share.gd)
	Work.grow_skill(defs, e, d.build.get("skill", ""), float(seconds) / Clock.HOUR)
	if plan.labour < labour_of(defs, plan) * Clock.HOUR:
		return false
	for item in plan.delivered:  # the materials become the structure
		world.ledger_change(item, -int(plan.delivered[item]))
	if plan.has("on"):   # 0.46: raised over a standing building, which becomes the better kind in place
		return Lazy.l("res://sim/systems/upgrades.gd").finish(world, defs, e, plan)
	clear_plantings(world, defs, plan, e)   # 0.99: a young tree or bush under it gives way
	var s: Dictionary = world.add_structure(defs, plan.type, Vector2i(plan.pos[0], plan.pos[1]), 0.0)
	var cleared: Dictionary = clear_ground(world, defs, s, e) if plan.has(TREES) else NO_GROUND   # 0.91.1: the trees and bushes under it gone, their wood on a pile beside it (a plan laid before: left as it stands)
	if plan.has("god"):   # 0.81: the shrine's god (systems/gods.gd)
		s["god"] = String(plan.god)
	if bool(d.get("chest", false)):   # 0.99: a chest is its maker's: who laid it, if they live, else who finished it (systems/chest.gd)
		var by = world.entities.get(int(plan.get("by", -1)))
		s["owner"] = int(by.id) if by != null and by.alive and by.kind == "person" else int(e.id)
	if d.has("raft") and e.kind == "person":   # 0.88: a boat is its builder's household's (Rafts.holder)
		s["owner"] = Lazy.l("res://sim/systems/rafts.gd").home_of(world, e)
	world.plans.erase(plan)
	var whole := true
	if d.has("bridge"):   # 0.44: a section stands; the history tells of the span once it all does
		whole = Lazy.l("res://sim/systems/bridges.gd").built(world, plan, s)
	if bool(d.get("grave", false)):
		whole = false   # 0.45: the history tells of the burial (systems/graves.gd), not the stone
	if d.has("grows"):   # 0.54: a planting (systems/saplings.gd): when it went in, and by whom; not the history's
		s["planted"] = world.time
		s["by"] = e.id
		s["tended"] = world.time   # 0.54.1: planting it is its first tending (Saplings.due_at)
		whole = false
	var data := {"structure": s.id, "type": plan.type}
	if int(cleared.tiles) > 0:
		data["cleared"] = int(cleared.tiles)   # 0.91.1: tiles of trees or bushes it went up on
		data["wood"] = cleared.items
	Lazy.l("res://sim/systems/kindness.gd").built_for(world, defs, e, plan, data)   # 0.46: the household thinks the better of who built it (0.84: each by their share)
	world.record("built", [e.id], data, whole)
	Lazy.l("res://sim/systems/gates.gd").after_wall(world, defs, s)   # 0.95: a village's wall leaves gates where its gaps are (not the player's)
	Lazy.l("res://sim/systems/exodus.gd").built(world, defs, plan, s, e)   # 0.53: a founding's first hut: the camp is struck into it
	if plan.has("of"):   # 0.45: a grave raised over someone: it stands over them now
		Lazy.l("res://sim/systems/graves.gd").rest(world, defs, s, int(plan.of), e.id)
	if not bool(d.get("makeshift", false)):   # 1.1 (camp_no_border): a tent or a campfire is no building raised for a life goal either
		e.ai["built_count"] = int(e.ai.get("built_count", 0)) + 1   # 0.31+: a life goal counts it (systems/purpose.gd)
	return true


## Removes a plan; what was delivered goes back into the person's pack.
static func cancel(world, defs, e, plan_id: int) -> String:
	var plan = get_plan(world, plan_id)
	if plan == null:
		return "That plan is gone."
	var why := cancel_refusal(world, e, plan)
	if why != "":
		return why
	for item in plan.delivered:
		Inventory.add(e.inventory, item, int(plan.delivered[item]))
	world.plans.erase(plan)
	for id in world.entity_ids():
		var o = world.entities[id]
		if o.action != null and o.action.type == "build" and int(o.action.plan) == plan_id:
			o.action = null
	world.record("plan_cancelled", [e.id], {"type": plan.type})
	return ""


## 0.60 (playtest: "Cancel this plan" was offered at the hermitage on its own pen plan): a plan
## is cancelled by its own household, or by whoever laid it. Whose it is: the home it was laid
## for (a bridge's `home`), else the map place it stands in or on the outskirts of; one in the
## wilds, or in a place nobody lives in now, anyone may cancel. Who laid it is read from the
## log's "planned" event (a plan laid long ago in someone else's village and since forgotten
## stays theirs). "" or why not.
static func cancel_refusal(world, e, plan: Dictionary) -> String:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var place := String(plan.get("home", "")) if plan.has("home") else String(Lazy.l("res://sim/systems/hospitality.gd").place_of(world, plan))
	if place == "" or place == Places.home_id(world, e) or Places.members(world, place).is_empty():
		return ""
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if ev.kind == "planned" and int(ev.data.get("plan", -1)) == int(plan.id):
			if not ev.who.is_empty() and int(ev.who[0]) == int(e.id):
				return ""
			break
	return "That's %s's plan: theirs to cancel." % Places.mid(world, place)


## Hours of labour left on a plan for someone at full strength.
static func hours_left(defs, plan: Dictionary) -> float:
	return maxf(0.0, labour_of(defs, plan) - plan.labour / Clock.HOUR)


static func materials_words(defs, need: Dictionary) -> String:
	var bits := []
	for item in need:
		bits.append(defs.count_words(String(item), int(need[item])))
	return Work.list_words(bits)


# --- 0.91.1: building on trees ---------------------------------------------------------------------
# The designer: "I can drop a hut down on a forest and it doesn't cut down the trees under it. It
# should be harder to build a hut in a forest than on a plain... it takes longer, but it consumes the
# resources you drop it on top of." A plan laid over ground that a clearing works (the `clear`
# processes that leave walkable ground: grubbing stumps, grubbing a berry bush) takes that clearing's
# labour a tile, and where the clearing wants the ground felled first (stumps: a tree felled) and it
# isn't, the felling's too: a standing tree is fell_timber's 2 hours and grub_stumps' 3, stumps 3, a
# berry thicket 2. Reckoned when the plan is laid (`plan.trees`, minutes, a whole number: the codec
# carries it) and added to its labour, so everyone building it, the player or a household, works it
# off as part of the plan. When it stands, every such tile under it is cleared as the clearing
# clears it (Work.work_out: grass for good) and what the felling and grubbing would have given
# (their outputs, plain: no skill or rng) lands on a pile beside it, through the ledger.
# Nothing is gathered under a standing building (World.built_over), so an older world's huts on
# forest are left as they stand, and their trees can't be cut.
const TREES := "trees"
const NO_GROUND := {"tiles": 0, "minutes": 0, "items": {}}

static var _clears := []      # [[clearing pid, its tag, the felling it wants or ""], ...], from the data
static var _clears_defs = null

static func _clearings(defs) -> Array:
	if _clears_defs == defs:
		return _clears
	_clears = []
	_clears_defs = defs
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var to := String(d.get("clears_to", ""))
		var tag := String(d.get("requires", {}).get("terrain_tag", ""))
		if String(d.get("kind", "")) != "clear" or to == "" or tag == "" or not defs.has("terrain", to) or not bool(defs.get_def("terrain", to).get("walkable", true)):
			continue   # (breaking a ford leaves water: not ground to build on)
		_clears.append([String(pid), tag, String(d.requires.get("felled", ""))])
	return _clears


## What clearing tile `p` takes before a building can stand on it: {pid, felled} (the clearing,
## and the felling it wants first, "" when felled already or none), or {} when the ground is clear.
static func tile_clearing(world, defs, p: Vector2i) -> Dictionary:
	if not world.map.in_bounds(p):
		return {}
	for c in _clearings(defs):
		if not world.map.has_tag(p, String(c[1])):
			continue
		var fell := String(c[2])
		if fell != "" and Work.felled_at(world, defs.get_def("processes", String(c[0])).requires, p):
			fell = ""
		return {"pid": String(c[0]), "felled": fell}
	return {}


## The ground a structure of `type` at `pos` (top-left) stands on that has to be cleared:
## {tiles, minutes, items {item: qty}}. Nothing for a bridge, a planting, a boat, a pile, or a kind
## that doesn't take its ground (World.takes_ground: a quarry works the stone under it).
static func ground_work(world, defs, type: String, pos: Vector2i) -> Dictionary:
	var out := {"tiles": 0, "minutes": 0, "items": {}}
	var d: Dictionary = defs.get_def("structures", type)
	if d.is_empty() or not world.takes_ground(d) or not d.has("build"):
		return out
	var fp: Array = d.footprint
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			var c := tile_clearing(world, defs, pos + Vector2i(dx, dy))
			if c.is_empty():
				continue
			out.tiles = int(out.tiles) + 1
			for pid in ([String(c.felled)] if String(c.felled) != "" else []) + [String(c.pid)]:
				var pd: Dictionary = defs.get_def("processes", pid)
				out.minutes = int(out.minutes) + int(pd.labour_minutes)
				for o in pd.get("outputs", []):
					out.items[String(o.item)] = int(out.items.get(String(o.item), 0)) + int(o.qty)
	return out


## 0.99: a young planting (a structure that `grows`: a sapling, a young bush, one come up wild).
static func is_planting(defs, s) -> bool:
	return s is Dictionary and defs.get_def("structures", String(s.type)).has("grows")


## 0.99 (playtest: "I can't build buildings on top of tree saplings and new bushes, I don't think
## that's intended"): the young plantings under `plan`'s footprint, built over, are gone as it stands
## (a wild one unremarked; a planted one recorded as lost, "built over", the one who planted it told).
static func clear_plantings(world, defs, plan: Dictionary, by) -> void:
	var d: Dictionary = defs.get_def("structures", String(plan.type))
	var fp: Array = d.get("footprint", [1, 1])
	var rect := Rect2i(Vector2i(int(plan.pos[0]), int(plan.pos[1])), Vector2i(int(fp[0]), int(fp[1])))
	var under := []
	for st in world.structures:
		if is_planting(defs, st) and rect.has_point(Vector2i(int(st.pos[0]), int(st.pos[1]))):
			under.append(st)
	if under.is_empty():
		return
	var Saplings = Lazy.l("res://sim/systems/saplings.gd")
	for st in under:
		if st.has("wild"):
			world.structures.erase(st)
		else:
			Saplings.lose(world, defs, st, "built_over", {"builder": int(by.id) if by != null else -1})
	world.index_structures(defs)


## When `s` stands: the ground under it cleared, what it gave on a pile beside it (nearest `by`).
## Returns ground_work's reckoning of what was cleared.
static func clear_ground(world, defs, s: Dictionary, by) -> Dictionary:
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var gw := ground_work(world, defs, String(s.type), at)
	if int(gw.tiles) <= 0:
		return gw
	var fp: Array = defs.get_def("structures", s.type).footprint
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			var p := at + Vector2i(dx, dy)
			var c := tile_clearing(world, defs, p)
			if not c.is_empty():
				Work.work_out(world, defs, p, String(defs.get_def("processes", String(c.pid)).clears_to))
	var rect := Rect2i(at, Vector2i(int(fp[0]), int(fp[1])))
	var near: Vector2i = by.pos if by != null and by.pos != null else rect.get_center()
	var pile = _pile_beside(world, defs, rect, near)
	var items: Dictionary = gw.items
	for item in items:
		world.ledger_change(String(item), int(items[item]))
		if pile != null:
			Inventory.add(pile.storage, String(item), int(items[item]))
		elif by != null:
			Inventory.add(by.inventory, String(item), int(items[item]))   # (hemmed in on every side: into the builder's pack)
	if pile != null:
		world.index_structures(defs)
	return gw


## A pile beside `rect` for what its ground gave: one there already, else a new one on the free
## walkable tile round it nearest `near`; null when it is hemmed in.
static func _pile_beside(world, defs, rect: Rect2i, near: Vector2i):
	var Commands = Lazy.l("res://sim/core/commands.gd")
	var kind: String = Commands.loose_kind(defs)
	if kind == "":
		return null
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for ring in [1, 2]:
		var g := rect.grow(ring)
		for y in range(g.position.y, g.end.y):
			for x in range(g.position.x, g.end.x):
				var p := Vector2i(x, y)
				if rect.grow(ring - 1).has_point(p) or not world.map.in_bounds(p):
					continue
				var there = Commands.pile_at(world, defs, p)
				if there != null:
					return there
				if not world.map.walkable(p) or world.structure_at(p) != null or plan_at(world, defs, p) != null:
					continue
				var dd := absi(p.x - near.x) + absi(p.y - near.y)
				if dd < best_d:
					best = p
					best_d = dd
		if best.x >= 0:
			break
	if best.x < 0:
		return null
	return world.add_structure(defs, kind, best, 0.0, false)
