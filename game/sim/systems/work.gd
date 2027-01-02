extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Processes (design 4.10a): inputs -> labour -> outputs. A process needs its requirements
## where the person stands: a source tile with the terrain tag (this tile or next to it,
## not already picked clean), a station next to them (a lit fire for "fire"), the season,
## a tool, and its inputs in the pack. It runs while time runs; a slower person (the weak
## stage) takes longer. Skill grows with the hours worked and raises the yield.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+
const Body := preload("res://sim/systems/body.gd")   # 0.31
const Clock := preload("res://sim/core/clock.gd")
const Pathing := preload("res://sim/systems/pathing.gd")   # 0.55: worked ground patches the route grid in place
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")   # slice 5: milking, feeding and slaughtering the animals within reach
const Quality := preload("res://sim/systems/quality.gd")       # 0.30: a grade on made gear, and materials saved by skill
const Leanings := preload("res://sim/systems/leanings.gd")   # 0.46: what each person leans to learning
const Aims := preload("res://sim/systems/aims.gd")   # 0.76: a life's path's boons and luck
const Land := preload("res://sim/systems/land.gd")   # 0.50: the land feels its numbers
const Share := preload("res://sim/systems/share.gd")   # 0.50: pulling your weight
const Tools := preload("res://sim/systems/tools.gd")   # 0.54.2: tools in tiers, one held at a time
const Knowledge := preload("res://sim/systems/knowledge.gd")   # 0.68: what someone knows how to make

const DOORS := "res://sim/systems/doors.gd"   # 1.1: a hearth behind a shut door (shut_hearth)
const STONE := "res://sim/systems/stone.gd"   # 1.5: rubble that runs out, and a ruin's stone
const NONE_D := {}
const AROUND := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]


## {"why": "" if it can be done now, else why not; "source": the tile it would use}
static func check(world, defs, e, pid: String) -> Dictionary:
	var d: Dictionary = defs.get_def("processes", pid)
	if d.is_empty():
		return {"why": "unknown process \"%s\"" % pid}
	if d.has("batch"):   # 0.83.3: a batch asks for the round it would be now (one at the least)
		d = round_of(d, batch_units(world, defs, e, d))
	var req: Dictionary = d.get("requires", {})
	var out := {"why": "", "source": null}
	if e.id != world.pc:
		var cw: String = Lazy.l("res://sim/systems/covenant.gd").process_refusal(world, defs, e, pid)   # 0.84: a villager keeps their village's covenant
		if cw != "":
			out.why = cw
			return out
	var kw: String = Knowledge.refusal(defs, e, pid)   # 0.68: a recipe not known can't be made (systems/knowledge.gd)
	if kw != "":
		out.why = kw
		return out
	var cal: Dictionary = defs.config.calendar
	if req.has("season") and not Clock.season(world.time, cal) in req.season:
		out.why = "Only in %s." % list_words(req.season)
		return out
	if req.has("terrain_tag"):
		var tagged := false
		var felled := String(req.get("felled", ""))   # 0.53 (grubbing stumps): ground another work left bare
		var standing: Array = req.get("standing", NO_LIST)   # 0.54 (saplings): ground none of these has left bare
		var bare := false
		for off in AROUND:
			var p: Vector2i = e.pos + off
			if d.get("ruins", false) and Lazy.l(STONE).ruin_beside(world, defs, e, p) != null:   # 1.5 (ruin_salvage): the stone in a ruin
				out.source = p
				break
			if world.built_over(p):
				continue   # 0.91.1: nothing is gathered under a standing building (World.built_over)
			if world.map.has_tag(p, req.terrain_tag) and on_ground(world, req, p):
				if not wild_here(req, pid, p):
					continue   # 1.5 (systems/orchard.gd): no wild fruit tree among these
				tagged = true
				if felled != "":
					if felled_at(world, req, p) and not depleted(world, p, pid):
						out.source = p
						break
				elif not depleted(world, p, pid):
					if not standing.is_empty() and standing.any(func(sp): return depleted(world, p, String(sp))):
						bare = true
						continue
					out.source = p
					break
		if out.source == null:
			if felled != "":
				out.why = "Fell a tree first: only stumps can be grubbed out." if tagged else "Needs %s close by." % _tag_words(defs, req.terrain_tag)
				return out
			if req.has("wild_share") and not tagged:   # 1.5
				out.why = "No wild fruit tree here. A few stand among the woods: look for their blossom in spring, and their fruit in summer and autumn."
				return out
			if bare:
				out.why = "Cut over or picked bare around here: it has to come from what's still standing. Try further along."
				return out
			out.why = ("Picked clean around here. It grows back; try further along." if tagged
					else "Needs %s close by." % _tag_words(defs, req.terrain_tag))
			return out
		if d.get("wrecks", false):   # 1.2 (ground_wreck, systems/spoil.gd): never a path, a plan, a grave, or under a building
			var site: Array = Lazy.l("res://sim/systems/spoil.gd").site(world, defs, e, AROUND, String(req.terrain_tag))   # 1.7.1 (dig_worn_path)
			if String(site[1]) != "":
				out.why = site[1]
				return out
			out.source = site[0]
		if d.get("breaks_ford", false):   # 0.72.1: a ford tile beside them before the one underfoot (systems/fords.gd)
			var fs: Dictionary = Lazy.l("res://sim/systems/fords.gd").source(world, defs, e)
			if String(fs.why) != "":
				out.why = String(fs.why)
				return out
			out.source = fs.source
	if req.has("station"):
		var found := false
		var unlit := false
		var shut = null
		var charring = null
		for s in world.structures:
			var sd: Dictionary = defs.get_def("structures", s.type)
			if at_station(req, sd.get("station_tags", NO_LIST)) and Fire.touches(defs, s, e.pos):
				if s.has("char") and not s.char.has("idle"):   # (1.3.2: a switch waiting for wood is no charring)
					charring = s   # 1.3 (charcoal_unattended): a smelter charring by itself is worked at by nobody
				elif shut_hearth(world, defs, s, sd, e):
					shut = s   # 1.1: a hearth behind a door shut to them is not theirs to work at
				elif sd.has("burns") and not Fire.lit(s):
					unlit = true
				else:
					found = true
					break
		if not found and e.ai.has(FYRE) and Lazy.l(MAGIC).cooks_on_fyre(world, defs, e, pid):
			found = true   # 0.90: cooked on the caster's own witchfyre (its warmth after the round: tick)
			out["fyre"] = true
		if not found:
			if charring != null and not unlit and shut == null:
				out.why = "The %s is charring firewood: nothing else is done at it till that's done or stopped." % String(defs.get_def("structures", charring.type).get("label", "smelter")).to_lower()
			elif shut != null and not unlit:
				out.why = "Not your hearth: that's %s." % Lazy.l(DOORS).whose_words(world, defs, shut)
			else:
				out.why = "The fire is out: feed it first." if unlit else "Needs %s next to you." % _a(_station_words(defs, req.station))
			return out
	if d.get("searches", false):   # 0.34: a ruin's search (systems/ruins.gd)
		var rw: String = Lazy.l("res://sim/systems/ruins.gd").refusal(world, defs, e)
		if rw != "":
			out.why = rw
			return out
	if d.get("mints", false):   # 0.97: a village's head, at its own mint, with a die (systems/mint.gd)
		var mw: String = Lazy.l(MINT).refusal(world, defs, e)
		if mw != "":
			out.why = mw
			return out
	if d.has("snare"):   # 0.96: a snare to set underfoot, or one of theirs beside them (systems/snares.gd)
		var snw: String = Lazy.l(SNARES).refusal(world, defs, e, String(d.snare), String(d.get("trap", "snare_trap")))   # (1.1: a fish trap's)
		if snw != "":
			out.why = snw
			return out
	if d.get("opens_cairn", false):   # 0.95: a cairn beside them (systems/maps.gd)
		var cw: String = Lazy.l("res://sim/systems/maps.gd").open_refusal(world, defs, e)
		if cw != "":
			out.why = cw
			return out
	if d.get("buries_body", false):   # 0.69.1: a body beside them, buried where it lies (Graves.bury_plain)
		var pw: String = Lazy.l("res://sim/systems/graves.gd").plain_refusal(world, defs, e)
		if pw != "":
			out.why = pw
			return out
	if d.get("buries", false):   # 0.50.3: a dead animal beside them (Animals.bury)
		var bw: String = Lazy.l("res://sim/systems/animals.gd").bury_refusal(world, defs, e)
		if bw != "":
			out.why = bw
			return out
	if d.has("drill"):   # 0.52: a ranged weapon for the butts; not worn out already (systems/training.gd)
		var dw: String = Lazy.l("res://sim/systems/training.gd").refusal(world, defs, e, d)
		if dw != "":
			out.why = dw
			return out
	if d.get("sings_stump", false):   # 0.95: the stump beside them free to be sung (systems/oaksong.gd)
		var ow: String = Lazy.l(OAK).stump_refusal(world, out.source)
		if ow != "":
			out.why = ow
			return out
	if d.has("wakes_lantern"):   # 0.98 (oak_lantern): a glow-lantern beside them, not shining long already (systems/oaksong.gd)
		var lw: String = Lazy.l(OAK).wake_refusal(world, defs, e, d)
		if lw != "":
			out.why = lw
			return out
	if d.has("sung"):   # 0.95: a song costs rest (systems/oaksong.gd)
		var rw: String = Lazy.l(OAK).refusal(world, defs, e, d)
		if rw != "":
			out.why = rw
			return out
	if d.get("tends_planting", false):   # 0.54.1: a young tree or bush beside them that still wants a hand (systems/saplings.gd)
		var pw: String = Lazy.l("res://sim/systems/saplings.gd").tend_refusal(world, defs, e)
		if pw != "":
			out.why = pw
			return out
	if d.has("sward"):   # 0.68: open ground in a pen beside them to sow with fescue (systems/sward.gd)
		var sw: String = Lazy.l("res://sim/systems/sward.gd").refusal(world, defs, e)
		if sw != "":
			out.why = sw
			return out
	var crop_why := Farming.check(world, defs, e, d)  # slice 4: sowing, tending, harvesting ask the field beside them
	if crop_why != "":
		out.why = crop_why
		return out
	var animal_why := Livestock.check(world, defs, e, pid, d)  # slice 5: animal work asks the herd within reach
	if animal_why != "":
		out.why = animal_why
		return out
	var tool_why := Tools.refusal(defs, e, d)   # 0.54.2: one carried (starting the work takes it up), else which would do
	if tool_why != "":
		out.why = tool_why
		return out
	if req.has("lore") and not String(req.lore) in e.ai.get("lore", []):   # 0.46: knowledge few hold (systems/poison.gd)
		out.why = "Needs a craft %s doesn't know." % e.name
		return out
	if req.has("skill_level") and float(e.skills.get(String(d.get("skill", "")), 0.0)) < float(req.skill_level):   # 0.35
		out.why = "Needs %s %d (you have %d)." % [String(defs.get_def("skills", String(d.skill)).label).to_lower(), int(req.skill_level), int(float(e.skills.get(String(d.skill), 0.0)))]
		return out
	if req.get("taught", false) and not knows_skill(defs, e, d.get("skill", "")):  # slice 6: forge work wants the taught skill
		out.why = "Needs to be taught %s first." % defs.get_def("skills", d.skill).label.to_lower()
		return out
	if d.get("sings_tree", false):   # 0.95: a living tree beside them, which the song takes (systems/oaksong.gd)
		out.source = Lazy.l(OAK).tree_beside(world, defs, e.pos)
		if out.source == null:
			out.why = Lazy.l(OAK).TREE_WHY
			return out
	if d.has("sings_wall"):   # 1.1 (thornwall): the standing tree underfoot, or (a gate) a thornwall beside them (systems/oaksong.gd)
		var ws: Dictionary = Lazy.l(OAK).wall_source(world, defs, e, d)
		if String(ws.why) != "":
			out.why = String(ws.why)
			return out
		out.source = ws.source
	var lacking := PackedStringArray()
	var shelf = home_store_beside(world, defs, e) if String(d.get("kind", "")) == "craft" else null   # 0.32+: the hut's store counts
	var shelves: Array = home_stores_beside(world, defs, e) if shelf != null else []   # 0.58: and every store of yours beside you (at the forge, its own)
	for inp in d.inputs:
		var have := Inventory.count(e.inventory, inp.item)
		for sh in shelves:
			have += Inventory.count(sh.storage, inp.item)
		if have < inp.qty:
			lacking.append("%s (have %d)" % [defs.count_words(String(inp.item), int(inp.qty)), have])
	if not lacking.is_empty():
		out.why = "Needs " + ", ".join(lacking) + "."
		var first := String(d.inputs[0].item)
		var got: int = Inventory.count(e.inventory, first) + _count_on(shelves, first)
		if bool(d.get("full_batch", false)) and got < int(d.inputs[0].qty) and d.inputs.size() > 1:
			out.why = FULL_BATCH_WHY % [defs.count_words(first, int(d.inputs[0].qty)), String(defs.get_def("items", String(d.inputs[1].item)).get("label", "it")).to_lower(), got]
		return out
	if shelf == null and pack_full(defs, e, d) and not spills(world, defs, e) and not clears_anyway(world, defs, e, d) and not piles_anyway(world, defs, e, d):
		out.why = no_room(e)
	return out


static var full := -1   # who was last refused work for want of room in their pack (AI.make_room)

## The refusal of work whose yield the pack can't take, noted so that the AI can see to it.
static func no_room(e) -> String:
	full = int(e.id)
	return "%s's pack is too full. Store or use something first." % e.name


## 0.95 (playtest: salt wasted on a single piece of meat): a `full_batch` process short of its
## whole round. Not "Needs ..." words, so the row shows it under the red chips.
const FULL_BATCH_WHY := "Only a full batch: %s to use the %s well (have %d)."


static func _count_on(shelves: Array, item: String) -> int:
	var n := 0
	for sh in shelves:
		n += Inventory.count(sh.storage, item)
	return n


## 0.86 (designer: "Grub out stumps" said the pack was full with an empty one): clearing ground
## (`kind` "clear": grubbing stumps or bush, breaking up a ford) is for the ground, not what it
## gives: it starts whatever the pack holds, and what won't fit goes on a pile where they stand
## (the 0.72.1 spill), when a pile can be had there. Everyone's rule.
static func clears_anyway(world, defs, e, d: Dictionary) -> bool:
	return String(d.get("kind", "")) == "clear" and spill_pile(world, defs, e, false) != null


## 0.91.1 (playtest: cutting firewood with a full pack was refused): wood is stacked where it is
## cut. A process marked `piles_when_full` (chopping firewood, cutting poles, felling) starts on a
## full pack as clearing does, and the round's spill puts what won't fit on a pile at the worker's
## feet. Everyone's rule: a villager puts a laden pack away first when they can (AI `_make_room`),
## so one only stacks wood in the woods with no room at home, where before they stood refused.
static func piles_anyway(world, defs, e, d: Dictionary) -> bool:
	return bool(d.get("piles_when_full", false)) and spill_pile(world, defs, e, false) != null


# --- 0.72.1: a full pack spills onto a pile ---------------------------------------------------
#
# The playtest's day-339 save: felling timber stopped three times in a day, "Yara's pack is too
# full. Store or use something first." Now a round of work under way (Work.tick: the check before
# a round is completed and the one before the next) whose pack can't take what it makes puts
# what won't fit on a pile at the worker's feet (a pile already there, else a new one, else one
# on a free tile beside them), and the work carries on. Everyone's rule, NPCs' too (parity): a
# villager works a round at a time and puts the pack away before a round that won't fit (AI
# `_make_room`, the gathering arms), so a villager seldom spills; one who does leaves a pile like
# anyone. Starting work on a pack already full is still refused: only work under way spills.
# What lies at a place is tidied into its stores after Piles.GRACE_HOURS (systems/piles.gd);
# out in the wilds it waits for whoever comes back for it. The first spill of a run is recorded
# (`spilled`), once, for the player's toast. Farming's and the herd's own pack checks ask
# `spills` too (the harvest, milk, a slaughter's drops).

static var _spill := -1   # the worker whose round is under way (set by tick around its checks)

## Whether `e`'s round under way may spill what won't fit onto a pile (a pile can be had).
static func spills(world, defs, e) -> bool:
	return _spill == int(e.id) and spill_pile(world, defs, e, false) != null


## Whether `e` is at work (an action with a process) that may spill onto a pile: what a round's
## own makers ask (a slaughter's drops) before they cap what they give at the pack's room.
static func under_way(world, defs, e) -> bool:
	return e.action != null and e.action is Dictionary and e.action.has("process") and spill_pile(world, defs, e, false) != null


## The pile at `e`'s feet for a spill: a pile there, else (`make`) a new one where nothing
## stands, else a pile or a free walkable tile beside them; null if there's nowhere (aboard a
## raft, hemmed in by buildings). With `make` false, a tile it could go on counts (a Dictionary
## stand-in), so asking makes nothing.
static func spill_pile(world, defs, e, make: bool):
	var Commands = Lazy.l("res://sim/core/commands.gd")
	var kind: String = Commands.loose_kind(defs)
	if kind == "" or e.pos == null or Lazy.l("res://sim/systems/rafts.gd").aboard(e):
		return null
	var at: Vector2i = e.pos
	var free := Vector2i(-1, -1)
	for dv in AROUND:
		var p: Vector2i = at + dv
		if world.map != null and (p.x < 0 or p.y < 0 or p.x >= world.map.width or p.y >= world.map.height):
			continue
		var pile = Commands.pile_at(world, defs, p)
		if pile != null:
			return pile
		if free.x < 0 and world.structure_at(p) == null and (p == at or world.map == null or world.map.walkable(p)):
			free = p
		if p == at and free == at:
			break   # nothing at their feet: a pile goes there
	if free.x < 0:
		return null
	if not make:
		return NONE_D
	return world.add_structure(defs, kind, free)


## After a round: what `made` put over `e`'s carry limit goes onto the spill pile (the round's
## own things only, the plainest last). Returns how many things went.
static func _spill_over(world, defs, e, made: Dictionary) -> int:
	var limit: float = Inventory.carry_limit(defs, e)
	if Inventory.weight(defs, e.inventory) <= limit + 1e-6:
		return 0
	var pile = spill_pile(world, defs, e, true)
	if pile == null:
		return 0
	var moved := {}
	for item in made:
		while Inventory.weight(defs, e.inventory) > limit + 1e-6 and Inventory.count(e.inventory, item) > 0:
			if Inventory.move(e.inventory, pile.storage, String(item), 1, Inventory.BEST).qty <= 0:
				break
			moved[item] = int(moved.get(item, 0)) + 1
	if moved.is_empty():
		return 0
	world.index_structures(defs)
	if e.action != null and not bool(e.action.get("spilled", false)):
		e.action["spilled"] = true
		world.record("spilled", [e.id], {"process": String(e.action.get("process", "")), "items": moved, "pile": int(pile.id)})
	var n := 0
	for item in moved:
		n += int(moved[item])
	return n


## Whether a round of `d` (a process's definition) would not fit in `e`'s pack.
static func pack_full(defs, e, d: Dictionary) -> bool:
	var added := 0.0
	for o in d.outputs:
		added += float(defs.get_def("items", o.item).get("weight", 0.0)) * ceili(o.qty * yield_mult(defs, e, d))   # 0.60: the process's own curve
	for inp in d.inputs:
		added -= float(defs.get_def("items", inp.item).get("weight", 0.0)) * inp.qty
	var made_items := []   # 0.45: a handcart made carries itself (its carry_mult counts at once)
	for o in d.outputs:
		made_items.append(String(o.item))
	return Inventory.weight(defs, e.inventory) + added > Inventory.limit_with(defs, e, made_items) + 1e-6


## 0.32+ (playtest: "need to be able to craft from the store if I'm standing in the hut; if
## there's no room in my pack just put items in the hut store"): a store of one's own
## household (or a pile) on or beside where someone stands, or null.
static func home_store_beside(world, defs, e):
	if e.pos == null:
		return null
	var s = Lazy.l("res://sim/core/commands.gd").store_near(world, defs, e.pos)
	if s == null or not s.has("storage"):
		return null
	return s if Lazy.l("res://sim/systems/theft.gd").owner(world, defs, s, e) == "" else null


## 0.99.1 (the designer: "if I'm standing next to a stack of firewood on the ground and a campfire...
## I should be able to directly feed the fire from the pile on the ground. See if that principle can
## be applied elsewhere"): what is at hand for `e` besides the pack: every store or pile on or beside
## where they stand that isn't someone else's (never a chest, a nest, or hemp in the water: each is
## reached its own way), the one underfoot first, then the world's order. The player's commands read
## it (feeding a fire, burning, lighting); the villagers' own paths are as they were.
static func at_hand(world, defs, e) -> Array:
	var out := []
	if e == null or e.pos == null:
		return out
	var Cmds = Lazy.l("res://sim/core/commands.gd")
	var Theft = Lazy.l("res://sim/systems/theft.gd")
	var under = Cmds.pile_at(world, defs, e.pos)
	if under != null and Theft.owner(world, defs, under, e) == "":
		out.append(under)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var s = world.structure_at(e.pos + Vector2i(dx, dy))
			if s == null or s in out or not s.has("storage"):
				continue
			var d: Dictionary = defs.get_def("structures", String(s.type))
			if bool(d.get("nest", false)) or bool(d.get("soak", false)) or bool(d.get("chest", false)):
				continue
			if Theft.owner(world, defs, s, e) == "":
				out.append(s)
	return out


## 1.5.3 (found by check_forest095: a weaver beside the infirmary left cloth and a cloak in it, which takes
## remedies and herbs only): the store beside `e` that takes `item`, `shelf` first, or null.
static func shelf_taking(world, defs, e, shelf, item: String) -> Variant:
	var P = Lazy.l("res://sim/systems/places.gd")
	if P.accepts(defs, shelf, item):
		return shelf
	for s in home_stores_beside(world, defs, e):
		if P.accepts(defs, s, item):
			return s
	return null


## 0.58: every store beside `e` that isn't someone else's (home_store_beside's first, then the
## rest in the world's order): at the forge, the forge's own store and the hut's beside it.
static func home_stores_beside(world, defs, e) -> Array:
	var first = home_store_beside(world, defs, e)
	if first == null:
		return []
	var out := [first]
	var Theft = Lazy.l("res://sim/systems/theft.gd")
	var P = Lazy.l("res://sim/systems/places.gd")
	for dy in range(-1, 2):   # (the tiles about them: what touches them covers one; no scan of every structure)
		for dx in range(-1, 2):
			var s = world.structure_at(e.pos + Vector2i(dx, dy))
			if s != null and not s in out and s.has("storage") and P.is_store(defs, s) and Theft.owner(world, defs, s, e) == "":
				out.append(s)
	return out


## Starts a process; asking again for the one already under way carries on with it
## (the round's progress is kept), rather than starting the round over. `target` (slice 5)
## is the animal the work is for (tapped on the map), kept on the action.
static func start(world, defs, e, pid: String, repeat: bool, target := -1) -> String:
	var c := check(world, defs, e, pid)
	if c.why != "":
		return c.why
	if target >= 0:
		var why := Livestock.target_problem(world, defs, e, pid, target)
		if why != "":
			return why
	Tools.take_up(defs, e, defs.get_def("processes", pid))   # 0.54.2: the best tool carried for it goes in the slot
	if e.action != null and e.action.type == "work" and e.action.process == pid:
		e.action.repeat = repeat
		if target >= 0:
			e.action["target"] = target
		Livestock.hold_for(world, defs, e, pid)
		return ""
	e.action = {"type": "work", "process": pid, "progress": 0, "repeat": repeat, "done": 0}
	if target >= 0:
		e.action["target"] = target
	Livestock.hold_for(world, defs, e, pid)   # 1.3 (tame_stray_stay): the stray a try is for holds still for it
	var held: Dictionary = e.ai.get(HELD, NONE_D)
	if not held.is_empty():   # 0.69.1: a round stopped when its fire went out goes on where it stopped
		e.ai.erase(HELD)
		if String(held.get("process", "")) == pid and int(held.get("need", 0)) > 0:
			var need := labour_seconds(defs, e, pid, world)
			e.action.progress = mini(need - 1, roundi(float(held.progress) * float(need) / float(held.need)))
			e.action["need"] = need
	return ""


## 0.69.1 (playtest: "forge fuel out mid-craft: the craft finishes but makes nothing"): a round was
## only looked at again at its end, so a forge that went out half-way let the bar run on and then
## stopped it with nothing made. Now the work stops the moment the fire it needs goes out (the same
## words as being refused at an unlit fire), and the round's work so far is kept (`ai.held_round`
## {process, progress, need}, whole seconds): fed and begun again, the same craft goes on from there.
## Anything else begun lets it go. Everyone's, through the one Work.tick: the player and villagers.
const HELD := "held_round"
const FYRE := "fyre"   # 0.90: witchfyre burning on someone (Magic.FYRE: looked up, magic.gd preloads this file)
const MAGIC := "res://sim/systems/magic.gd"
const OAK := "res://sim/systems/oaksong.gd"   # 0.95: Oaksinging
const MINT := "res://sim/systems/mint.gd"
const SNARES := "res://sim/systems/snares.gd"   # 0.96: snares set on the map
const TRACKS := "res://sim/systems/tracks.gd"   # 1.1: tracks read on the ground


## 0.90: a witchfyre burned out or dispelled while cooking on it, with no lit fire beside them: the
## round held as at a fire gone out (`fire_out`), and goes on at a fire or a fresh casting.
## 1.1 (cook_shut_hut; the designer: "No cooking meat (or other work) at a hut's hearth the player
## isn't allowed into"): a dwelling's station (a hut's hearth, a stone house's, a lean-to's fire)
## serves only someone its door is open to (Doors.door: who lives there, a friend, regard, asked in,
## a guests door). The same rule for everyone, the player and villagers alike: `check` refuses it
## with the hut's name ("Not your hearth: that's Bree's hut."), so the Do list shows the row with
## that reason, and a fire going out looks for another only among those that serve.
## Ties and cost: Doors' own door rule, nothing new to keep; asked only of a dwelling that touches
## the worker and has the station wanted (one or two at most), so a few dictionary reads a check.
static func shut_hearth(world, defs, s: Dictionary, sd: Dictionary, e) -> bool:
	if int(sd.get("capacity", 0)) <= 0 or e.kind != "person":
		return false
	return Lazy.l(DOORS).is_shut(world, defs, s, e)


static func fyre_out(world, defs, e) -> void:
	if e.action == null or String(e.action.get("type", "")) != "work" or not e.alive:
		return
	var pid := String(e.action.process)
	if not Lazy.l(MAGIC).fyre_processes(defs).has(pid):
		return
	var req: Dictionary = defs.get_def("processes", pid).get("requires", NONE_D)
	for o in world.structures:
		var od: Dictionary = defs.get_def("structures", o.type)
		if String(req.get("station", "")) in od.get("station_tags", NO_LIST) and Fire.touches(defs, o, e.pos) and (not od.has("burns") or Fire.lit(o)) and not shut_hearth(world, defs, o, od, e):
			return   # a lit fire beside them serves (1.1: one whose door is open to them)
	var a: Dictionary = e.action
	e.ai[HELD] = {"process": pid, "progress": int(a.progress), "need": int(a.get("need", labour_seconds(defs, e, pid, world)))}
	_stop(world, e, "The witchfyre has burned out: at a fire, or cast again, the cooking goes on where it stopped.")


static func fire_out(world, defs, s: Dictionary) -> void:
	var tags: Array = defs.get_def("structures", s.type).get("station_tags", NO_LIST)
	if tags.is_empty():
		return
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.action == null or String(e.action.get("type", "")) != "work" or not e.alive:
			continue
		var req: Dictionary = defs.get_def("processes", String(e.action.process)).get("requires", NONE_D)
		if not req.has("station") or not at_station(req, tags) or not Fire.touches(defs, s, e.pos):
			continue
		var served := false
		for o in world.structures:
			var od: Dictionary = defs.get_def("structures", o.type)
			if at_station(req, od.get("station_tags", NO_LIST)) and Fire.touches(defs, o, e.pos) and (not od.has("burns") or Fire.lit(o)) and not shut_hearth(world, defs, o, od, e):
				served = true
				break
		if served or (e.ai.has(FYRE) and Lazy.l(MAGIC).cooks_on_fyre(world, defs, e, String(e.action.process))):
			continue   # another lit one beside them serves (0.90: or their own witchfyre)
		var a: Dictionary = e.action
		e.ai[HELD] = {"process": String(a.process), "progress": int(a.progress), "need": int(a.get("need", labour_seconds(defs, e, String(a.process), world)))}
		_stop(world, e, "%s has gone out: feed it, and the work goes on where it stopped." % Lazy.l("res://sim/systems/fire.gd").out_words(defs, String(s.type), true))


## Game seconds one round of a process takes this person now.
static func labour_seconds(defs, e, pid: String, world = null) -> int:
	var d: Dictionary = defs.get_def("processes", pid)
	if d.has("batch"):   # 0.83.3: as long as the round it would be now (what to hand, up to `batch`)
		d = round_of(d, batch_units(world, defs, e, d))
	var pace: float = Needs.work_capacity(defs, e) * Body.speed(defs, e, String(d.get("skill", ""))) * Aims.pace_mult(e, String(d.get("skill", "")))   # 0.31: the skill's attribute (0.76: a path's pace boon)
	if world != null:
		pace *= workshop_pace(world, defs, e, d)   # 0.40: a workshop beside them
		if bool(d.get("wrecks", false)):   # 1.3 (pit_head): a quarry works at a pit near by
			pace *= Lazy.l("res://sim/systems/buildings.gd").pit_head_by(world, defs, Rect2i(e.pos, Vector2i.ONE))
	return maxi(1, roundi(d.labour_minutes * 60.0 * aided(defs, e, d, "labour_mult") / maxf(pace, 0.05)))


## 0.83.3 (playtest: "For smoking, cooking, drying - by default do batches of 4 but allow less than
## that and adjust time proportionally."): a process with `batch` takes up to that many of its first
## input a round. Its data's inputs, outputs and labour are for `inputs[0].qty` of it; a round of k
## is all of them x k / that (the other inputs rounded up: a fire's wood is a fire's wood), so a
## round of fewer is shorter and each one gives what it always gave. Everyone's, through the one
## round (Work.tick, check, labour_seconds): the player's and villagers'. A round made away from the
## bubble (`_complete` with no `k`: the day step, a household's laying-by) is the data's, or what
## there is of it.
## How many of a batch process's first input the next round takes: what `e` has to hand (the pack,
## and the stores of theirs beside them for a craft), up to `most` (the process's `batch`); 1 when
## there's none (the check then says what it needs).
static func batch_units(world, defs, e, d: Dictionary, most := -1) -> int:
	var cap: int = most if most > 0 else int(d.get("batch", 1))
	if not d.has("batch") or d.inputs.is_empty() or e == null:
		return 1
	if bool(d.get("full_batch", false)):
		return int(d.batch)   # 0.95 (salting): the whole batch or nothing; short, the check says so (FULL_BATCH_WHY)
	var shelves: Array = home_stores_beside(world, defs, e) if world != null and e.pos != null and String(d.get("kind", "")) == "craft" else []
	var n := maxi(1, int(d.inputs[0].qty))
	for k in range(cap, 0, -1):
		var ok := true
		for i in d.inputs.size():
			var inp: Dictionary = d.inputs[i]
			var want: int = k if i == 0 else ceili(float(inp.qty) * k / n)
			var have := Inventory.count(e.inventory, String(inp.item))
			for sh in shelves:
				have += Inventory.count(sh.storage, String(inp.item))
			if have < want:
				ok = false
				break
		if ok:
			return k
	return 1


## A batch process's definition for a round of `k` of its first input (round_of(d, its own qty) is d).
static func round_of(d: Dictionary, k: int) -> Dictionary:
	var n := maxi(1, int(d.inputs[0].qty)) if not d.inputs.is_empty() else 1
	if k == n or d.inputs.is_empty():
		return d
	var out := d.duplicate()
	var ins := []
	for i in d.inputs.size():
		var inp: Dictionary = d.inputs[i].duplicate()
		inp["qty"] = k if i == 0 else ceili(float(inp.qty) * k / n)
		ins.append(inp)
	var outs := []
	for o in d.outputs:
		var od: Dictionary = o.duplicate()
		od["qty"] = float(o.qty) * k / n
		outs.append(od)
	out["inputs"] = ins
	out["outputs"] = outs
	out["labour_minutes"] = float(d.labour_minutes) * k / n
	return out


## 0.40: how much faster a craft goes with a workshop beside `e` (1 without one). 0.57: the
## screen reads it too (the progress bar, the time left, the Do row's time), so the bar fills
## at that pace instead of running to the plain time and the round ending three-quarters along.
static func workshop_pace(world, defs, e, d: Dictionary) -> float:
	if world == null or String(d.get("kind", "")) != "craft":
		return 1.0
	return maxf(1.0, Lazy.l("res://sim/systems/buildings.gd").beside(world, defs, e, "craft_pace", String(d.get("skill", "")))) \
			* (1.0 + Lazy.l("res://sim/systems/bent.gd").craft(world, defs, e, "craft_pace", String(d.get("skill", ""))))   # 0.60: and its home's ways with the craft


## 0.43 (playtest: "I still don't know what axes and knives are for"): a process the data says
## goes better with a tool carried (`aided_by` {item, labour_mult, yield_mult}: a knife cuts
## reeds quicker and dresses snared game for more meat): the multiplier `which` when `e`
## carries the item, else 1. Not a requirement: without the tool the work is as it was.
## 0.54.2 (systems/tools.gd): the labour is the tool used's (the best carried for it, which
## the work takes up into the slot): a needed tool's tier (a stone pickaxe x2), a speed-up's
## (`tools`: a hoe x0.6), or the aid's.
static func aided(defs, e, d: Dictionary, which: String) -> float:
	if which == "labour_mult":
		return Tools.mult(defs, e, d)
	if which == "yield_mult":
		return Tools.yield_mult(defs, e, d)
	return 1.0


## 0.43: the best `dressing` among what someone carries (a knife: 0.5), the share more of a
## kill's or a slaughter's meat and hide they bring away. 0 with nothing to dress it with.
static func dressing(defs, e) -> float:
	var best := 0.0
	for s in e.inventory:
		best = maxf(best, float(defs.get_def("items", s.item).get("dressing", 0.0)))
	return best


## A carcass's drop of `qty`, dressed: x(1 + dressing), the fraction by the world's chance
## (no draw without a knife, so a world without one runs as before).
static func dressed(world, defs, e, qty: int) -> int:
	var dr := dressing(defs, e)
	if dr <= 0.0 or qty <= 0:
		return qty
	for s in e.inventory:   # 0.54.2: the knife dressing it is taken up (the tool slot)
		if float(defs.get_def("items", s.item).get("dressing", 0.0)) >= dr:
			e.ai[Tools.SLOT] = String(s.item)
			break
	var x := qty * (1.0 + dr)
	var n := int(floor(x))
	if world.rng.randf() < x - n:
		n += 1
	return n


## 0.57 (playtest: "Searching a ruin got stuck at '1 min remaining'. The game wasn't frozen, since
## time kept ticking. Moving to a new spot in the ruin fixed it"): the round's length was worked
## out once and waited for (`hint`): set while Yara was frozen and spent from her firebolts (a two
## hours' search near four and a half at her pace then), it held when she warmed at her new fire
## and the screen, at her pace now, read "1 min left" for the two hours more. Now the length is
## worked out again every RECHECK of work (and at the end), and the work done is kept as a share
## of the round (`need`, the length last worked out): a pace that changes changes how long what is
## left takes, both ways, and nothing done is lost or gained by it.
const RECHECK := 600


static func tick(world, defs, e, seconds: int) -> void:
	var a: Dictionary = e.action
	if not a.has("cov") and e.id != world.pc:
		# 0.96: looked at once an action: a felling round a keeper of a no-felling covenant has under
		# way inside its bounds (begun before 0.95 steered them out, or carried in an older save) is
		# dropped, and the AI chooses again (outside: Covenant.steer).
		a["cov"] = true   # (a bool: a whole number would read back as a float from the save)
		var Cov = Lazy.l("res://sim/systems/covenant.gd")
		var h: String = Cov.steer(world, defs, e, String(a.process))
		if h != "" and e.pos != null and Cov.bounds_rect(world, h).has_point(e.pos):
			e.action = null
			return
	a.progress += seconds
	if a.progress < int(a.get("hint", 0)) and a.has("need"):  # the round's length is only worked out every RECHECK (a round from before 0.57: at once)
		return
	var need := labour_seconds(defs, e, a.process, world)
	_stoke(world, defs, e, String(a.process))   # 0.91.1: work at a forge keeps it at full burn (Fire.stoke)
	var was := int(a.get("need", 0))
	if was > 0 and was != need:
		a.progress = roundi(float(a.progress) * float(need) / float(was))   # the share done, kept
	a["need"] = need
	if a.progress < need:
		a["hint"] = mini(need, int(a.progress) + RECHECK)
		return
	a.erase("hint")
	a.erase("need")
	_spill = int(e.id)   # 0.72.1: a round under way spills what won't fit onto a pile
	var c := check(world, defs, e, a.process)
	_spill = -1
	if c.why != "":
		if e.id != world.pc and bool(defs.get_def("processes", a.process).get("tends_planting", false)):
			e.action = null   # 0.63: a villager's tending run that someone else finished first is simply over (more hands at it now)
			return
		_stop(world, e, c.why)
		return
	Tools.take_up(defs, e, defs.get_def("processes", a.process))   # 0.54.2: (put away mid-round: taken up again)
	_complete(world, defs, e, a.process, c.source, batch_units(world, defs, e, defs.get_def("processes", a.process)))   # 0.83.3: a batch, what there is to hand
	if not world.dreaming.is_empty():
		Lazy.l("res://sim/systems/dreaming.gd").worked(world, defs, e, String(a.process))   # 1.7 (npe_steps_wait): the tutorial dream's step is a work finished
	if c.get("fyre", false):
		Lazy.l(MAGIC).fyre_cooked(world, defs, e)   # 0.90: cooked on witchfyre: its warmth
	a.done += 1
	a.progress = 0
	var just: Dictionary = defs.get_def("processes", a.process)
	if not a.repeat or bool(just.get("tracks", false)) \
			or (e.id == world.pc and bool(just.get("wrecks", false)) and c.source == e.pos):   # (1.1: a look for tracks is one round; 1.3.2, dig_underfoot: so is the player's dig under their own feet, never on into the ground beside it)
		e.action = null
		return
	_spill = int(e.id)
	var next := check(world, defs, e, a.process)
	_spill = -1
	if next.why == "" and e.ai.has("faith") and Lazy.l("res://sim/systems/gods.gd").bare_at(world, defs, e, String(a.process), next.source):
		_stop(world, e, Lazy.l("res://sim/systems/gods.gd").bare_words(defs))   # 0.95: a follower of the Green stops before the round that would work the ground bare
		return
	if next.why != "":
		# 0.54.2 (playtest: "the carcass is buried. stopped - nothing beside Yara to bury"): a burial
		# that has no more dead beside it is simply done, not stopped.
		var pd: Dictionary = defs.get_def("processes", String(a.process))
		if bool(pd.get("buries", false)) or bool(pd.get("buries_body", false)) or bool(pd.get("tends_planting", false)) or String(pd.get("crop_work", "")) == "tend" or pd.has("sward") or pd.has("snare"):
			e.action = null   # 0.57: a round of tending that leaves nothing beside wanting it is done (1.0.1: a snare set, collected, or set again likewise: playtest, "Stopped: no sprung snare of yours beside you")
			return
		_stop(world, e, next.why)


## 0.91.1: the burner that banks (a forge) serving `e`'s station work where they stand is stoked
## to full burn until the next look (RECHECK), and a little over. Only station work looks: the tiles
## about them, no scan of the structures.
static func _stoke(world, defs, e, pid: String) -> void:
	var req: Dictionary = defs.get_def("processes", pid).get("requires", NONE_D)
	if not req.has("station") or e.pos == null:
		return
	for off in AROUND:
		var s = world.structure_at(e.pos + off)
		if s != null and s.has("fuel") and float(s.fuel) > 0.0:
			var sd: Dictionary = defs.get_def("structures", s.type)
			if sd.get("burns", NONE_D).has("banked_per_hour") and at_station(req, sd.get("station_tags", NO_LIST)):
				Fire.stoke(world, defs, s, RECHECK + Fire.STOKE_SECONDS)
				return


## 1.3 (smelter_charcoal): whether a structure with these station tags serves a process's
## `requires`: its own station, or `also_station` (charcoal is made at a lit smelter as at any fire).
## Every station test of the work goes through here (check, placed, fire_out, _stoke).
static func at_station(req: Dictionary, tags: Array) -> bool:
	return tags.has(req.get("station", "")) or (req.has("also_station") and tags.has(req.also_station))


static func _stop(world, e, why: String) -> void:
	world.record("work_stopped", [e.id], {"process": e.action.process, "done": e.action.done, "why": why})
	e.action = null


static func _complete(world, defs, e, pid: String, source, k := 0) -> void:
	var d: Dictionary = defs.get_def("processes", pid)
	if d.has("batch"):   # 0.83.3: the round under way (Work.tick: `k`), else the data's round, or what there is of it
		d = round_of(d, k if k > 0 else mini(int(d.inputs[0].qty), maxi(1, batch_units(world, defs, e, d, int(d.inputs[0].qty)))))
	var shelf = home_store_beside(world, defs, e) if String(d.get("kind", "")) == "craft" else null
	if shelf != null:   # 0.32+: what the pack lacks comes off the home store's shelf (grades kept)
		for sh in home_stores_beside(world, defs, e):   # 0.58: the first beside you, then any other of yours (the forge's)
			for inp in d.inputs:
				var short: int = int(inp.qty) - Inventory.count(e.inventory, inp.item)
				if short > 0:
					Inventory.move(sh.storage, e.inventory, inp.item, short, Inventory.BEST if d.has("plants") else Inventory.LOWEST)
	Lazy.l("res://sim/systems/covenant.gd").on_work(world, defs, e, pid)   # 0.84: a round that breaks a village's covenant, seen
	Tools.wear_out(world, defs, e, d)   # 0.91: a snare may break in use (after the round: it was there for it)
	var over: String = Quality.made_over(defs, d)
	var over_q: int = Quality.over_grade(defs, d, e.inventory) if over != "" else 0   # 1.3.2: a tunic dyed is no plainer for it
	var sown_q := 0
	if d.has("plants"):   # 1.5 (good_seed): the grade of the seed this sowing uses, the best they carry
		for inp in d.inputs:
			sown_q = Lazy.l("res://sim/systems/seeds.gd").best(e.inventory, String(inp.item), int(inp.qty))
	if d.has("sung") and Lazy.l(OAK).falters(world, defs, e, d, pid):   # 1.5 (scarred_land_costs): the song fails by dug-out ground: its price paid, nothing made or taken
		return
	var saved := Quality.spend_inputs(world, defs, e, d, e.inventory)  # 0.30: skill sometimes saves a unit of the materials
	if d.has("sung"):
		Lazy.l(OAK).paid(world, defs, e, d)   # 0.95: a song's rest, and the land's strain
	var tree = null
	if d.get("sings_tree", false) and not d.get("tree_stands", false) and source != null and not Lazy.l(OAK).take_tree(world, defs, e, source).is_empty():   # (0.98: a lantern-staff leaves the tree standing)
		tree = source   # 0.95: the living tree beside them taken, a young tree in its place, theirs (systems/oaksong.gd)
	var made := {}
	var grades := {}
	var mix := {}   # 0.69.1: things made in more than one grade (Quality.add_made)
	if d.get("searches", false):   # 0.34: what the ruin gives up
		made = Lazy.l("res://sim/systems/ruins.gd").search(world, defs, e)
	elif d.get("mints", false):   # 0.97: exactly the data's coin, and what a strike costs (systems/mint.gd)
		made = Lazy.l(MINT).struck(world, defs, e, d)
	elif d.has("snare"):   # 0.96: set, collected, or set again (it records its own event)
		Lazy.l(SNARES).work(world, defs, e, String(d.snare), String(d.get("trap", "snare_trap")))
	elif d.get("tracks", false):   # 1.1: the ground read for tracks (it records `tracks_found` or `tracks_none`)
		Lazy.l(TRACKS).look(world, defs, e)
	elif d.get("opens_cairn", false):   # 0.95: what lay under the cairn, into the pack (it records `cache_found` itself)
		Lazy.l("res://sim/systems/maps.gd").open_beside(world, defs, e)
	elif d.get("buries_body", false):   # 0.69.1: the body beside them, the one tapped if it was (it records `buried_plain`)
		Lazy.l("res://sim/systems/graves.gd").bury_plain(world, defs, e, int(e.action.get("target", -1)) if e.action != null else -1)
	elif d.get("buries", false):   # 0.50.3: the carcass beside them, the one tapped if it was
		Lazy.l("res://sim/systems/animals.gd").bury(world, defs, e, int(e.action.get("target", -1)) if e.action != null else -1)
	elif d.has("drill"):   # 0.52: practice at the yard or the butts: it tires (the skill grows below, as any work's)
		Lazy.l("res://sim/systems/training.gd").drilled(world, defs, e, d)
		Lazy.l("res://sim/systems/gone_wild.gd").yard(world, defs, e, String(d.id))   # 1.6 (land_shows_kind): the ground about it trodden bare
	elif d.get("tends_planting", false):   # 0.54.1: the young planting beside them watered and weeded (systems/saplings.gd)
		Lazy.l("res://sim/systems/saplings.gd").tend(world, defs, e)
	elif d.has("wakes_lantern"):   # 0.98 (oak_lantern): the glow-lantern beside them woken by song (it records `lantern_charged`)
		Lazy.l(OAK).wake(world, defs, e, d)
	elif d.has("sings_wall") and source != null:   # 1.1 (thornwall): the tree (or a thornwall, for a gate) sung into the wall or the gate (it records `sang_wall`)
		Lazy.l(OAK).raise_wall(world, defs, e, source, String(d.sings_wall))
	elif d.get("sings_stump", false) and source != null:   # 0.95: the stump beside them sung into a young tree (it records `sang_stump`)
		Lazy.l(OAK).sing(world, defs, e, source)
	elif d.has("sward"):   # 0.68: a tile of the pen beside them sown with fescue (systems/sward.gd: it records its own event)
		Lazy.l("res://sim/systems/sward.gd").sow(world, defs, e)
	elif Farming.is_crop_work(d):  # slice 4: the field beside them is sown, tended or harvested (the harvest is what's made)
		made = Farming.complete(world, defs, e, d, sown_q)
	elif d.has("animal_work"):  # slice 5: the herd within reach is milked or slaughtered (the product or the drops are what's made)
		made = Livestock.complete(world, defs, e, pid, d)
	var lm := 1.0   # 0.50 (systems/land.gd): the land about the spot, as hard as it has been worked
	var wild: bool = source != null and Land.wild(defs, pid) and not Lazy.l("res://sim/systems/sward.gd").sown_ground(world, defs, source)   # (0.68: a pen's fescue is sown ground, not the wild land's)
	if wild:
		lm = Land.mult_at(world, defs, pid, source)
		if e.ai.has("faith"):
			Lazy.l("res://sim/systems/gods.gd").worked(world, defs, e, lm)   # 0.81: the Green's taboo, the land worked bare
		lm *= Lazy.l("res://sim/systems/hollow.gd").yield_mult_at(world, defs, source)   # 0.86: hollowed land gives less (after the taboo's reading: that is the work, not the land's grey)
	for o in (NO_LIST if d.get("mints", false) else d.outputs):   # (0.97: struck coin is put in by Mint.struck, no yield)
		var n := yield_of(world, defs, e, d, float(o.qty) * lm, 1 if lm >= 1.0 else 0) if wild else yield_of(world, defs, e, d, float(o.qty))
		if wild:
			Land.stat("live", pid, 1.0, n, lm)
		var q := Quality.add_made(world, defs, e, d, e.inventory, o.item, n, mix, over_q)  # 0.30: gear comes out plain, good or fine
		if q > 0:
			grades[o.item] = q
		world.ledger_change(o.item, n)
		if n > 0:   # 1.3 (zero_harvest): nothing of it, nothing said of it (never "+0 poles")
			made[o.item] = n
	if over != "" and e.ai.get("wear") is Dictionary and Inventory.count(e.inventory, over) <= 0:   # 1.3.2: chosen to wear, it is worn still, made over
		var ws: String = String(defs.get_def("items", over).get("slot", ""))
		var worn = e.ai.wear.get(ws)
		if worn is Array and String(worn[0]) == over and not d.outputs.is_empty() and String(defs.get_def("items", String(d.outputs[0].item)).get("slot", "")) == ws:
			e.ai.wear[ws] = [String(d.outputs[0].item), int(grades.get(String(d.outputs[0].item), 0))]
	var handed: bool = source != null and Lazy.l("res://sim/systems/orchard.gd").picked(world, defs, e, d, source, made)   # 1.5: fruit off another village's tree went to their store (it records its own `made`)
	finds(world, defs, e, d, source, e.inventory, made)   # 0.46: now and then something rarer (a bush that bears emberberries)
	if shelf != null:   # 0.32+: what won't fit in the pack goes on the shelf
		var limit: float = Inventory.carry_limit(defs, e)
		for o in d.outputs:
			if Inventory.weight(defs, e.inventory) <= limit + 1e-6:
				break
			var into = shelf_taking(world, defs, e, shelf, String(o.item))
			while into != null and Inventory.weight(defs, e.inventory) > limit + 1e-6 and Inventory.count(e.inventory, o.item) > 0:
				if Inventory.move(e.inventory, into.storage, o.item, 1, Inventory.BEST).qty <= 0:
					break
		if e.action is Dictionary and String(e.action.get("process", "")) == pid:   # (what no store beside them takes)
			_spill_over(world, defs, e, made)
	elif e.action != null and e.action is Dictionary and String(e.action.get("process", "")) == pid:   # 0.72.1: a round under way (Work.tick): the rest onto a pile at their feet
		_spill_over(world, defs, e, made)
	if source != null and Lazy.l(STONE).spend(world, defs, d, source):
		pass   # 1.5 (rubble_runs_out): used up, not resting
	elif source != null and d.has("depletes_source"):
		if not world.depleted.has(pid):
			world.depleted[pid] = {}
		world.depleted[pid][source] = maxi(world.time + int(d.depletes_source.regrows_after_days * Clock.DAY), Lazy.l("res://sim/systems/salt.gd").until_at(world, source))   # (0.77: salted ground grows back only when the salt is gone)
		for also in d.depletes_source.get("also", NO_LIST):   # 0.57: bare for another's gathering too (cuttings take the berries)
			var ad: Dictionary = defs.get_def("processes", String(also)).get("depletes_source", NONE_D)
			if ad.is_empty():
				continue
			if not world.depleted.has(also):
				world.depleted[also] = {}
			world.depleted[also][source] = maxi(int(world.depleted[also].get(source, 0)), world.time + int(float(ad.regrows_after_days) * Clock.DAY))
		work_out(world, defs, source)
	if source != null and d.has("clears_to"):   # 0.53 (grubbing stumps): the ground changed for good
		work_out(world, defs, source, String(d.clears_to))
	if e.tier == 1 and source is Vector2i and d.get("requires", {}).has("terrain_tag"):
		Lazy.l("res://sim/systems/catching.gd").gathered(world, e, pid, source)   # 1.6 (success_catches): a load to be seen coming home
	if wild:
		Land.draw(world, defs, pid, Land.cell_of(world, defs, source), 1.0, Lazy.l("res://sim/systems/places.gd").home_id(world, e), int(e.id))
	if not d.has("drill"):   # (0.52: drilling is for oneself, not the household's work)
		Share.credit(world, defs, e, d.labour_minutes / 60.0 * aided(defs, e, d, "labour_mult") * float(Lazy.l(LONGING).counts(e)))   # 0.50: work for the household (systems/share.gd; 1.6: less what they took for themselves ahead of it)
	grow_skill(defs, e, d.get("skill", ""), d.labour_minutes / 60.0)
	Lazy.l(LONGING).made(world, defs, e, pid, d.labour_minutes / 60.0)   # 1.6: making things is good for Esteem
	# 1.3 (zero_harvest; the designer: "0 poles 0 firewood harvested, that seems a bit off, rounding
	# error?"): on land worked hard (Land's floor, a tenth of untouched ground's) or hollowed, a round's
	# share of a pole is a fraction, rounded up or down at random by `yield_of` (fair: nothing is lost
	# over many rounds), so a round may give none of either; the event then listed each output at 0 and
	# the toast read "+0 poles, +0 firewood". Now a nothing is left out of `made`, and a round of the
	# land that gave nothing at all records `made_nothing` {process}: the toast says so plainly.
	if handed:
		pass
	elif made.is_empty() and wild:
		world.record("made_nothing", [e.id], {"process": pid})
	elif not made.is_empty() or not (Farming.is_crop_work(d) or d.has("animal_work") or d.get("buries", false) or d.get("buries_body", false) or d.has("drill") or d.get("tends_planting", false) or d.get("sings_stump", false) or d.has("sings_wall") or d.has("sward") or d.get("opens_cairn", false) or d.has("snare") or d.get("tracks", false)):  # (1.1: tracks record theirs; 0.96: the snares record theirs; 0.95: a cairn records `cache_found`; 0.68: sowing a pen records `sowed_sward`; 0.58: tending the land is a spell now, tend_land; 0.50.3: a burial `buried_animal`) sowing, tending and feeding make nothing: they record their own events
		var md := made_data(pid, made, grades, saved, mix)
		if tree != null:
			md["tree"] = [tree.x, tree.y]   # 0.95: where the tree was sung (EventText: a sapling to tend now)
		world.record("made", [e.id], md)


## 0.46 (playtest: "different types of rare berries ... that spawn only sometimes on random berry
## bushes"): a process's `finds`. Only `share` of its spots bear a find at all (`bears`: a hash
## of the spot and the item, fixed, no draw: a bush that bears emberberries always does), only
## in its seasons, and there `chance` a round (x 1 + FIND_PER_LEVEL a level of the process's
## skill, effective), `qty` [least, most]. Into `into`, through the ledger, onto `made`.
const FIND_PER_LEVEL := 0.02
const LONGING := "res://sim/systems/longing.gd"
const NO_LIST := []

static func bears(p: Vector2i, item: String, share: float) -> bool:
	var h: int = absi(((p.x * 73856093) ^ (p.y * 19349663) ^ item.hash()) % 1000003)
	return float(h % 1000) / 1000.0 < share


## 1.6 (wild_fruit_bears): whether the ground at `p` has the wild tree `pid` works at (its `wild_share`): true for
## work that asks for none. `wild_as` names the work whose trees these are, so fruit hangs where the grafts come from.
static func wild_here(req: Dictionary, pid: String, p: Vector2i) -> bool:
	return not req.has("wild_share") or bears(p, String(req.get("wild_as", pid)), float(req.wild_share))


## 0.69.1 (playtest: "deathcap more findable: forest plus riverbanks"): a find's share of the
## spots at `p`: `beside` {tag, share} bears at its own (higher) share where ground with that tag
## touches the spot (the eight round it): a wood on a stream's bank. Same hash, so a spot that
## bears at the plain share bears beside the water too.
static func find_share(world, f: Dictionary, p: Vector2i) -> float:
	var sh := float(f.share)
	var bs: Dictionary = f.get("beside", NONE_D)
	if bs.is_empty() or world == null or world.map == null:
		return sh
	var tag := String(bs.tag)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dy != 0) and world.map.has_tag(p + Vector2i(dx, dy), tag):
				return maxf(sh, float(bs.share))
	return sh


## What a find's chance a round is for `e` (the skill's eye for it). 0.60: a find with
## `by_level` {mid, width} comes only with skill: `chance` x the curve's rise from nothing at
## level 0 to all of it at the top (curve_at; a snare's pelt: none to speak of below 40, about
## a third by 75), in place of FIND_PER_LEVEL.
static func find_chance(defs, e, d: Dictionary, f: Dictionary) -> float:
	var level: float = float(e.skills.get(String(d.get("skill", "")), 0.0))
	if f.has("by_level"):
		return clampf(curve_at(defs, {"least": 0.0, "most": float(f.chance), "mid": f.by_level.mid, "width": f.by_level.width}, level), 0.0, 1.0)
	return minf(1.0, float(f.chance) * (1.0 + FIND_PER_LEVEL * effective_level(defs, level)))


static func finds(world, defs, e, d: Dictionary, source, into: Array, made: Dictionary) -> void:
	var fl: Array = d.get("finds", NO_LIST)
	if fl.is_empty() or source == null:
		return
	var season := Clock.season(world.time, defs.config.calendar)
	for f in fl:
		if f.has("season") and not season in f.season:
			continue
		if not bears(source, String(f.item), find_share(world, f, source)):
			continue
		if world.rng.randf() >= find_chance(defs, e, d, f):
			continue
		var n: int = world.rng.randi_range(int(f.qty[0]), int(f.qty[f.qty.size() - 1]))
		Inventory.add(into, String(f.item), n)
		world.ledger_change(String(f.item), n)
		made[String(f.item)] = int(made.get(String(f.item), 0)) + n


## 1.3 (charcoal_seams): the words told after a find of `item` by process `pid` ("from a seam of
## coal": the charcoal digging turns up), or "" when its find says none (or it is no find).
static func find_told(defs, pid: String, item: String) -> String:
	if pid == "" or not defs.has("processes", pid):
		return ""
	for f in defs.get_def("processes", pid).get("finds", NO_LIST):
		if String(f.item) == item:
			return String(f.get("told", ""))
	return ""


## The same for `rounds` rounds with no one spot (the day step's gathering): the expected
## number, the fraction by one draw, only for a process that has finds in season.
static func finds_abstract(world, defs, e, d: Dictionary, rounds: int, into: Array) -> void:
	var fl: Array = d.get("finds", NO_LIST)
	if fl.is_empty() or rounds <= 0:
		return
	var season := Clock.season(world.time, defs.config.calendar)
	for f in fl:
		if f.has("season") and not season in f.season:
			continue
		var x: float = rounds * float(f.share) * find_chance(defs, e, d, f) * (float(f.qty[0]) + float(f.qty[f.qty.size() - 1])) / 2.0
		var n := int(floor(x))
		if world.rng.randf() < x - n:
			n += 1
		if n > 0:
			Inventory.add(into, String(f.item), n)
			world.ledger_change(String(f.item), n)


## A `made` event's data: what was made, and (0.30) the best grade of anything better than
## plain (`q` {item: grade}) and the unit of material skill saved (`saved`), when there are any;
## 0.69.1: and `qn` {item: [plain, good, fine]} for a thing made in more than one grade at once.
static func made_data(pid: String, made: Dictionary, grades: Dictionary, saved: String, mix: Dictionary = {}) -> Dictionary:
	var data := {"process": pid, "made": made}
	if not grades.is_empty():
		data["q"] = grades
	if not mix.is_empty():
		data["qn"] = mix
	if saved != "":
		data["saved"] = saved
	return data


## Output count: qty x (yield_at_zero + level x yield_per_level), the fraction rounded up
## or down at random (the world's RNG), and never less than one.
static func _yield(world, defs, e, d: Dictionary, qty: int) -> int:
	return yield_of(world, defs, e, d, float(qty))


## The same for a quantity that isn't whole (an animal's product x Livestock.PLAIN_YIELD).
## (0.50: `least` 0 for a round on worked-out ground, which may find nothing: systems/land.gd.)
## 0.60: a gathering with a curve (skill_mult) reads it; anything else the old line.
static func yield_of(world, defs, e, d: Dictionary, qty: float, least := 1) -> int:
	if Quality.made_over(defs, d) != "":
		return int(qty)   # 1.3.2 (playtest: "dyeing my tunic created two new tunics"): one made over is one
	if Quality.makes_piece(defs, d):
		return int(qty)   # 1.6 (fewer_free_extras): never a second cloak, spear, or axe from one round, however skilled, lucky, or blessed: skill makes it finer (Quality.roll)
	var x: float = qty * skill_mult(defs, d, float(e.skills.get(d.get("skill", ""), 0.0))) * aided(defs, e, d, "yield_mult")   # 0.43: a knife dresses snared game
	x *= Lazy.l("res://sim/systems/buildings.gd").works_mult(world, defs, e, d)   # 0.54: a quarry works at home (stone, ore)
	x *= Lazy.l("res://sim/systems/smelter_heat.gd").yield_mult(world, defs, e, d)   # 1.5: a hot smelter
	x *= Aims.yield_mult(e, String(d.get("skill", "")))   # 0.76: a life's path's boons, and luck
	var n := int(floor(x))
	if world.rng.randf() < x - n:
		n += 1
	return maxi(least, n)


## 0.35: the most a round could yield for `e` at their own level in `skill` (pack-room
## checks: with skills to 100, the top of the scale is no longer anyone's yield). The old
## line: farming's harvest and the animals' products (0.60: gatherings read `yield_mult`).
static func yield_mult_for(defs, e, skill: String) -> float:
	var cfg: Dictionary = defs.config.skills
	return cfg.yield_at_zero + effective_level(defs, float(e.skills.get(skill, 0.0))) * cfg.yield_per_level


## 0.60 (playtest: "at skill 1 I shouldn't be getting 6 berries... maybe at level 100 I get 20
## berries but bell curve the shit out of it. same with all the gathering skills"): what a
## round of `d` yields for `e` at their level, x the round's quantity (before the land, the
## year, the knife, the quarry).
static func yield_mult(defs, e, d: Dictionary) -> float:
	return skill_mult(defs, d, float(e.skills.get(String(d.get("skill", "")), 0.0)))


## The multiplier at raw `level` of the process's skill. A gathering (`kind` gather) whose skill
## has a curve in `skills.curves` reads the curve; anything else (crafts, farming, the animals,
## a gathering of a skill with no curve) the old line, yield_at_zero + effective level x
## yield_per_level.
static func skill_mult(defs, d: Dictionary, level: float) -> float:
	var c: Dictionary = curve_of(defs, d)
	if not c.is_empty():
		return curve_at(defs, c, level)
	var cfg: Dictionary = defs.config.skills
	return cfg.yield_at_zero + effective_level(defs, level) * cfg.yield_per_level


## The curve a process's yield follows, or {} (the old line).
static func curve_of(defs, d: Dictionary) -> Dictionary:
	if String(d.get("kind", "")) != "gather":
		return NONE_D
	var sk := String(d.get("skill", ""))
	if sk == "":
		return NONE_D
	return defs.config.skills.get("curves", NONE_D).get(sk, NONE_D)


## A curve {least, most, mid, width}: a logistic in the raw level, `least` at 0 and `most` at
## max_level, steepest at `mid`, `width` levels to rise by about a quarter of the way: little
## at first, most of it through the middle, flat toward the top. Continuous and rising.
static func curve_at(defs, c: Dictionary, level: float) -> float:
	var top: float = float(defs.config.skills.max_level)
	var mid: float = float(c.mid)
	var w: float = float(c.width)
	var lo: float = _sig((0.0 - mid) / w)
	var hi: float = _sig((top - mid) / w)
	var s: float = (_sig((clampf(level, 0.0, top) - mid) / w) - lo) / maxf(hi - lo, 1e-9)
	return float(c.least) + (float(c.most) - float(c.least)) * s


## The raw level at which a curve reaches multiplier `m` (INF past its top; 0 below its foot):
## the Skills card's "the next whole item at level N".
static func curve_level_for(defs, c: Dictionary, m: float) -> float:
	var top: float = float(defs.config.skills.max_level)
	if m <= float(c.least):
		return 0.0
	if m > float(c.most) + 1e-9:
		return INF
	var mid: float = float(c.mid)
	var w: float = float(c.width)
	var lo: float = _sig((0.0 - mid) / w)
	var hi: float = _sig((top - mid) / w)
	var sg: float = lo + (m - float(c.least)) / maxf(float(c.most) - float(c.least), 1e-9) * (hi - lo)
	sg = clampf(sg, 1e-12, 1.0 - 1e-12)
	return clampf(mid + w * log(sg / (1.0 - sg)), 0.0, top)


static func _sig(x: float) -> float:
	return 1.0 / (1.0 + exp(-x))


## 0.35 (playtest: "stone picked clean should be difficult terrain, not impossible"): ground
## whose terrain names `worked_out_to` becomes that terrain once worked (a quarried rock is
## rubble), for good. Kept on the homestead entity's `ai.worked` ("x,y,terrain"), so a load
## puts it back (terrain is data, so the map would otherwise come back as it was drawn).
static func work_out(world, defs, p: Vector2i, to_terrain := "") -> void:
	var to := to_terrain if to_terrain != "" else String(defs.get_def("terrain", world.map.terrain_at(p)).get("worked_out_to", ""))
	if to_terrain == "" and world.map.has_tag(p, "rubble"):
		to = Lazy.l(STONE).ground_by(world, p, to)   # 1.6 (rubble_ground): the ground it lies in
	if to == "" or not defs.has("terrain", to):
		return
	var old_key: String = world.map.route_key()
	var was_walkable: bool = world.map.walkable(p)
	world.map.set_terrain(p, to)
	Pathing.patch_tiles(world.map, [p], old_key)   # 0.55: in place, not a new grid for the map
	if was_walkable != world.map.walkable(p):
		Lazy.l("res://sim/systems/ways.gd").touch(world, [p])   # 1.5: the ways between villages by here are measured again (1.7: only where the ground opens or shuts)
	if was_walkable and not world.map.walkable(p):   # 0.72.1 (a ford broken up): nobody left standing in the water
		Lazy.l("res://sim/systems/fords.gd").step_off(world, p, defs)
	var home = world.entities.get(world.homestead)
	if home != null:
		var list: Array = home.ai.get("worked", [])
		list.append("%d,%d,%s" % [p.x, p.y, to])
		home.ai["worked"] = list
	world.record("worked_out", [], {"x": p.x, "y": p.y, "to": to}, false)
	if to == "spoil":
		Lazy.l("res://sim/systems/spoil.gd").on_worked(world, defs, p)   # 1.2 (ground_wreck): kept with its day, the land strained


## On load: the ground as the world has worked it.
static func reapply_worked(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	for w in home.ai.get("worked", []):
		var bits := String(w).split(",")
		if bits.size() == 3 and defs.has("terrain", bits[2]):
			world.map.set_terrain(Vector2i(int(bits[0]), int(bits[1])), bits[2])


static func max_yield(defs) -> float:
	var cfg: Dictionary = defs.config.skills
	return cfg.yield_at_zero + effective_level(defs, float(cfg.max_level)) * cfg.yield_per_level


## 0.35 (playtest: "bump all skills to 100 max... just do diminishing returns on things like
## foraging so it doesn't become OP"): what a level is worth to anything it scales (yields,
## a blow's bonus, materials saved). Itself up to `soft_cap` (20, the old top); past it each
## level adds half as much again every `half_life_levels` (10), so 100 is worth about 33.5,
## and no level ever adds nothing. Levels are still shown and taught as they are.
static func effective_level(defs, level: float) -> float:
	var cfg: Dictionary = defs.config.skills
	var soft: float = float(cfg.get("soft_cap", cfg.max_level))
	if level <= soft:
		return level
	var hl: float = float(cfg.get("half_life_levels", 10.0))
	return soft + hl / log(2.0) * (1.0 - pow(0.5, (level - soft) / hl))


## The level whose effective level is `eff` (INF if no level reaches it): for the skill card.
static func level_for_effective(defs, eff: float) -> float:
	var cfg: Dictionary = defs.config.skills
	var soft: float = float(cfg.get("soft_cap", cfg.max_level))
	if eff <= soft:
		return eff
	var hl: float = float(cfg.get("half_life_levels", 10.0))
	var k: float = 1.0 - (eff - soft) * log(2.0) / hl
	if k <= 0.0:
		return INF
	return soft - hl * log(k) / log(2.0)


## Learning by doing (design 4.5). A taught-gated skill only grows once someone has
## taught it (the person then has it at some level, even 0).
static func grow_skill(defs, e, skill: String, hours: float, taught := false) -> void:
	if skill == "":
		return
	var sd: Dictionary = defs.get_def("skills", skill)
	Body.used(defs, e, skill, hours)   # 0.31: the attribute it leans on is used too
	if not taught:
		Lazy.l(LONGING).gave(defs, e, skill, hours)   # 1.6: work at what they live for is good for Purpose (systems/longing.gd)
	if sd.get("taught_gated", false) and not e.skills.has(skill):
		return
	var cfg: Dictionary = defs.config.skills
	e.skills[skill] = minf(cfg.max_level, e.skills.get(skill, 0.0) + hours * cfg.xp_per_hour * Body.Peoples.aptitude(defs, e, skill)   # the peoples: an aptitude learns faster
			* Leanings.mult(e, skill)   # 0.46: and so does a leaning (systems/leanings.gd)
			* (taught_mult(defs, skill, float(e.skills.get(skill, 0.0))) if taught else beginners_mult(defs, skill, float(e.skills.get(skill, 0.0))))   # 0.60: a gathering skill comes quickly at first; 1.1: a lesson at its own pace
			* Aims.learn_mult(e, skill)   # 0.76: a life's path's boons, and luck in the aim's skill (systems/aims.gd)
			* Needs.thriving_mult(defs, e))   # 0.88: someone thriving (mood 75+) learns a little faster (Needs.thriving_mult)


## 1.1 (lesson_xp_tune, Sim.LESSON_XP): how quickly a lesson's hours teach at `level`, x the plain rate.
## No beginner's boost (that is the quick start of doing the work), and fading as the student's level
## rises (half at TAUGHT_FADE, a third at twice it: a teacher has less to show a good hand), but a
## lesson-hour never teaches less than an hour of doing would, so a lesson is never slower than the work.
const TAUGHT_FADE := 20.0

static func taught_mult(defs, skill: String, level: float) -> float:
	var Sim = Lazy.l("res://sim/sim.gd")
	return maxf(1.0 / (1.0 + maxf(level, 0.0) / TAUGHT_FADE), beginners_mult(defs, skill, level) / float(Sim.LESSON_XP))


## 0.60: how quickly a gathering skill comes at `level`, x the plain rate: its first levels
## quickly (the curve's `learn_boost`, fading by e^(-level / `learn_fade`): the curve leaves a
## beginner little, and a few weeks of real work at it make a hand of them), the high ones
## slowly (/ (1 + (level / `learn_slow`)^2): half as fast at `learn_slow`, a fifth at twice
## it), so a forager who forages becomes good at it and a master is someone who has given
## years to it. 1 for a skill whose curve says neither (and for any skill without one).
static func beginners_mult(defs, skill: String, level: float) -> float:
	var c: Dictionary = defs.config.skills.get("curves", NONE_D).get(skill, NONE_D)
	if not c.has("learn_slow") and not c.has("learn_boost"):   # 0.60: a skill without a yield curve (crafting) has its pace in `skills.learning`
		c = defs.config.skills.get("learning", NONE_D).get(skill, NONE_D)
	if c.is_empty():
		return 1.0
	var lv := maxf(level, 0.0)
	var m := 1.0
	if c.has("learn_boost"):
		m += float(c.learn_boost) * exp(-lv / float(c.get("learn_fade", 10.0)))
	if c.has("learn_slow"):
		m /= 1.0 + pow(lv / float(c.learn_slow), 2.0)
	return m


## Whether someone knows a skill well enough to work a process that asks for it
## (`requires.taught`): a taught-gated skill once it has been taught (they then have it,
## even at 0); any other skill always. Gated skills are lost to a homestead whose last
## smith dies untaught (design 4.5): that is the point of the gate.
static func knows_skill(defs, e, skill: String) -> bool:
	if skill == "":
		return true
	return not defs.get_def("skills", skill).get("taught_gated", false) or e.skills.has(skill)


## 0.57: whether the tile `p` is ground a process with requirements `req` would take from now
## (Work.check's own test, tile by tile): tagged; for a `felled` one, left bare by that and not by
## this; else not picked clean by this and not left bare by any of `standing`. The Do sheet's
## "N remaining" counts with it.
## 0.85 (playtest: "grubbing out stumps doesn't remove the stump tile icon": the stump underfoot was
## firewood chopped, which shows a stump as felling does, but only felled ground could be grubbed):
## ground a `felled` process, or any of `felled_also`, has left bare.
static func felled_at(world, req: Dictionary, p: Vector2i) -> bool:
	var felled := String(req.get("felled", ""))
	if felled == "":
		return false
	if depleted(world, p, felled):
		return true
	for f in req.get("felled_also", NO_LIST):
		if depleted(world, p, String(f)):
			return true
	return false


## 0.97 (the designer: "sing the stump green works on more than just stumps": berry thickets carry
## the forest tag, so a chopped thicket was sung into a young tree over its bushes): `terrain`,
## where a process names one, is the very ground it wants, not only the tag.
static func on_ground(world, req: Dictionary, p: Vector2i) -> bool:
	return not req.has("terrain") or world.map.terrain_at(p) == String(req.terrain)


static func source_ok(world, req: Dictionary, p: Vector2i, pid: String) -> bool:
	if not world.map.has_tag(p, req.terrain_tag) or not on_ground(world, req, p) or world.built_over(p):   # (0.91.1: not under a building)
		return false
	var felled := String(req.get("felled", ""))
	if felled != "":
		return felled_at(world, req, p) and not depleted(world, p, pid)
	if depleted(world, p, pid) or not wild_here(req, pid, p):   # (1.5: a wild fruit tree)
		return false
	for sp in req.get("standing", NO_LIST):
		if depleted(world, p, String(sp)):
			return false
	return true


static func depleted(world, p: Vector2i, pid: String) -> bool:
	var spots = world.depleted.get(pid)
	return spots != null and spots.get(p, 0) > world.time


## 0.63 (the far band at the east edge, starving beside woods they had cut for firewood): the
## works a process wants not to have left a tile bare (0.54's `standing`: small game and herbs
## only where the trees still stand), [] for most. The spot searches ask `bare` as Work.check
## does, so nobody is sent to ground the work there then refuses: tier 2's hour was spent at
## it, hour after hour, and a band's land read as having game left (Groups.land_left).
static var _standing := {}
static var _standing_defs = null
static func standing_of(defs, pid: String) -> Array:
	if defs == null:
		return NO_LIST
	if _standing_defs != defs:
		_standing_defs = defs
		_standing = {}
	if not _standing.has(pid):
		_standing[pid] = defs.get_def("processes", pid).get("requires", NONE_D).get("standing", NO_LIST) if defs.has("processes", pid) else NO_LIST
	return _standing[pid]


## Whether another work has left tile `p` bare for `pid` (its `standing` list).
static func bare(world, standing: Array, p: Vector2i) -> bool:
	for sp in standing:
		if depleted(world, p, String(sp)):
			return true
	return false


## Forgets spots that have grown back (called once a day).
static func purge_regrown(world) -> void:
	for pid in world.depleted.keys():
		var spots: Dictionary = world.depleted[pid]
		for p in spots.keys():
			if spots[p] <= world.time:
				spots.erase(p)
		if spots.is_empty():
			world.depleted.erase(pid)


## The processes worth offering where someone stands: those whose place is right (the
## terrain or station they need is at hand, even if picked clean or unlit). Returns
## [[pid, why], ...]; why is "" when it can start now, else what's missing.
static func options(world, defs, e) -> Array:
	var out := []
	var here := stations_here(world, defs, e.pos)   # 0.95: one pass over the structures, not one a process
	for pid in defs.listed("processes"):
		if placed(world, defs, e, pid, here):
			out.append([pid, check(world, defs, e, pid).why])
	return out


## 0.95 (the Do menu took a second to open): the station tags of every structure touching `pos`, the
## very test `placed` makes (Fire.touches), worked out once for all the processes.
static func stations_here(world, defs, pos: Vector2i) -> Dictionary:
	var here := {}
	for s in world.structures:
		if absi(int(s.pos[0]) - pos.x) > 8 or absi(int(s.pos[1]) - pos.y) > 8:   # (no footprint is 7 across)
			continue
		if Fire.touches(defs, s, pos):
			for t in defs.get_def("structures", s.type).get("station_tags", []):
				here[t] = true
	return here


static func placed(world, defs, e, pid: String, here = null) -> bool:
	var d: Dictionary = defs.get_def("processes", pid)
	var req: Dictionary = d.get("requires", {})
	if d.has("animal_work"):
		var kind := String(d.animal_work.animal)
		if String(d.animal_work.work) == "feed":   # 0.79: what a kind eats from the stores by itself, never work
			return false
		if String(d.animal_work.work) == "tame":   # 0.38: taming is offered beside an animal nobody keeps
			if Livestock.strays_near(world, defs, e, kind).is_empty():
				return false
		elif Livestock.near(world, defs, e, kind).is_empty():
			return false  # slice 5: animal work is offered where one of your animals is within reach
	if String(d.get("crop_work", "")) == "clear" and not Farming.fields_near(world, defs, e.pos).any(func(f): return String(Farming.crop_of(f).get("failed", "")) != ""):
		return false   # 0.46: clearing is offered beside a dead crop, not at every field
	if String(d.get("crop_work", "")) == "tend" and not Farming.fields_near(world, defs, e.pos).any(func(f): return Farming.wants_tending_now(world, defs, f)):
		return false   # 0.57 (playtest: "only show 'Tend the field' in Do when it's actually needed")
	if d.has("snare") and not Lazy.l(SNARES).offered(world, e, String(d.snare), String(d.get("trap", "snare_trap"))):
		return false   # 0.96: setting while a snare is carried; collecting and setting again beside one of theirs
	if d.get("buries", false) and Lazy.l("res://sim/systems/animals.gd").carcasses_near(world, e).is_empty():
		return false   # 0.50.3: burying is offered beside a dead animal
	if d.get("buries_body", false) and Lazy.l("res://sim/systems/graves.gd").plain_refusal(world, defs, e) != "":
		return false   # 0.69.1: and a body beside someone
	if d.has("sward") and not Lazy.l("res://sim/systems/sward.gd").beside_pen(world, defs, e):
		return false   # 0.68: sowing fescue is offered beside a pen
	if d.get("tends_planting", false) and Lazy.l("res://sim/systems/saplings.gd").tend_target(world, defs, e) == null:
		return false   # 0.54.1: tending is offered beside a planting that wants it (0.57: now, not some day)
	if d.get("wrecks", false) and not d.get("tools", {}).keys().any(func(t): return Inventory.count(e.inventory, t) > 0):
		return false   # 1.2: digging the ground out is offered only with a pickaxe on you, so open ground isn't a row
	if req.has("terrain_tag"):
		var near := false
		var felled := String(req.get("felled", ""))
		for off in AROUND:
			if d.get("ruins", false) and Lazy.l(STONE).ruin_beside(world, defs, e, e.pos + off) != null:   # 1.5
				near = true
				break
			if not wild_here(req, pid, e.pos + off):
				continue   # 1.5 (systems/orchard.gd): a wild fruit tree's graft is offered beside one
			if world.map.has_tag(e.pos + off, req.terrain_tag) and on_ground(world, req, e.pos + off) and (felled == "" or felled_at(world, req, e.pos + off)) and not world.built_over(e.pos + off):   # (0.91.1: not under a building)
				near = true
				break
		if not near:
			return false
	if req.has("station"):
		var near := false
		if here != null:
			near = here.has(req.station) or (req.has("also_station") and here.has(req.also_station))
		else:
			for s in world.structures:
				if at_station(req, defs.get_def("structures", s.type).get("station_tags", NO_LIST)) and Fire.touches(defs, s, e.pos):
					near = true
					break
		if not near and not (e.ai.has(FYRE) and Lazy.l(MAGIC).cooks_on_fyre(world, defs, e, pid)):   # 0.90: witchfyre cooks anywhere
			return false
	return true


## "spring", "spring and summer", "spring, summer and autumn"
static func list_words(words: Array) -> String:
	if words.size() <= 1:
		return "" if words.is_empty() else str(words[0])
	return Words.and_list(words)


static func _tag_words(defs, tag: String) -> String:
	for id in defs.ids("terrain"):
		var t: Dictionary = defs.get_def("terrain", id)
		if tag in t.get("tags", []):
			return t.label.to_lower()
	return tag


## The structure a station tag is named after: the first listed whose own first tag it is
## (a campfire is a "fire" before a forge, which is a "forge" and then a "fire"), else the
## first listed that declares it at all.
static func _station_words(defs, tag: String) -> String:
	var fallback := tag
	for id in defs.listed("structures"):
		var tags: Array = defs.get_def("structures", id).get("station_tags", [])
		if not tags.is_empty() and tags[0] == tag:
			return defs.get_def("structures", id).label.to_lower()
		if tag in tags and fallback == tag:
			fallback = defs.get_def("structures", id).label.to_lower()
	return fallback


## "an axe", "a knife".
static func _a(words: String) -> String:
	return ("an " if words.length() > 0 and words[0] in "aeiou" else "a ") + words
