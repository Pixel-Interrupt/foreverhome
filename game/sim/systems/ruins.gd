extends RefCounted
## Ruins (0.34; design 4.2.2: the rare fantastic, and spells from "rare discoveries"). A few
## tumbled walls stand out in the wilds (the map's structures of kind `ruin`; an older world
## gains them on load, once). Searching one (process `search_ruin`, `searches: true`) is a
## couple of hours' work beside it; it gives what its data's `finds` say, by weight, from
## `world.rng`:
##  - nothing; old coin; a thing finely made (grade 2: Quality);
##  - a spell in faded writing: someone who knows magic learns a spell they didn't know, at
##    its price, as any spell (magic needs balance); without magic it can't be read;
##  - a guardian: one of the old dead rises, masterless, and goes for the living (Undead).
## After `searches` searches it's picked over (`searched` on the structure, carried by the
## codec). Villagers leave ruins alone: they are the player's to find.

const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Lazy := preload("res://sim/core/lazy.gd")


## The ruin touching where `e` stands, or null.
static func beside(world, defs, e) -> Variant:
	if e.pos == null:
		return null
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if (d.has("finds") or bool(d.get("fallen", false))) and Fire.touches(defs, s, e.pos):   # 0.47: or a fallen building (systems/wear.gd)
			return s
	return null


static func picked_over(defs, s) -> bool:
	if bool(defs.get_def("structures", s.type).get("fallen", false)):   # 0.47: a fallen building: while anything's under its rubble
		return s.get("left", []).is_empty()
	return int(s.get("searched", 0)) >= int(defs.get_def("structures", s.type).get("searches", 1))


## Why a search can't be made here ("" if it can).
static func refusal(world, defs, e) -> String:
	var r = beside(world, defs, e)
	if r == null:
		return "Needs a ruin: stand in it or beside it."
	if picked_over(defs, r):
		if bool(defs.get_def("structures", r.type).get("fallen", false)):
			return "Nothing worth having is left under the rubble."
		return "Picked over: there's nothing left to find here."
	return ""


## A search: what was found, as `made` ({item: qty}), the find recorded.
static func search(world, defs, e) -> Dictionary:
	var r = beside(world, defs, e)
	if r == null or picked_over(defs, r):
		return {}
	if bool(defs.get_def("structures", r.type).get("fallen", false)):   # 0.47: what the building kept, a stack a search
		return Lazy.l("res://sim/systems/wear.gd").search(world, defs, e, r)
	return search_in(world, defs, e, r)


## 0.92 (an exploring band, systems/trip.gd): a search of site `r` by `e` wherever they stand. `away`
## (settled by the numbers, out of the player's sight, or beyond a gate): a guardian woken is fought
## off by the band then and there, and the one who woke it takes a wound (no risen thing walks out of
## the bubble). `r` may be a site of no map (beyond a gate: {type, id -1}).
static func search_in(world, defs, e, r, away := false) -> Dictionary:
	r["searched"] = int(r.get("searched", 0)) + 1
	# 0.40 sites: a plan the finder knows already (or one whose building isn't in the data)
	# is passed over, and the last search turns up the site's plan if it hasn't come yet.
	var finds: Array = defs.get_def("structures", r.type).get("finds", []).filter(func(f): return _open(defs, e, f))
	var pick: Dictionary = finds[-1] if not finds.is_empty() else {"what": "nothing"}
	var held: Array = finds.filter(func(f): return f.has("plans"))
	if not held.is_empty() and picked_over(defs, r):
		pick = held[0]
	else:
		var total := 0.0
		for f in finds:
			total += float(f.weight)
		var roll: float = world.rng.randf() * total
		for f in finds:
			roll -= float(f.weight)
			if roll <= 0.0:
				pick = f
				break
	var made := {}
	var data := {"what": String(pick.what), "ruin": r.id, "site": String(r.type)}
	match String(pick.what):
		"coin":
			var span: Array = pick.get("qty", [3, 9])
			var n: int = world.rng.randi_range(int(span[0]), int(span[1]))
			var coin := ""
			for id in defs.ids("items"):
				if "coin" in defs.get_def("items", id).get("tags", []):
					coin = id
					break
			if coin != "" and n > 0:
				Inventory.add(e.inventory, coin, n)
				world.ledger_change(coin, n)
				made[coin] = n
		"gear":
			var items: Array = pick.get("items", []).filter(func(i): return defs.has("items", i))
			if not items.is_empty():
				var item: String = items[world.rng.randi_range(0, items.size() - 1)]
				var Quality = Lazy.l("res://sim/systems/quality.gd")
				Inventory.add(e.inventory, item, 1, 0.0, 2 if Quality.gradable(defs, item) else 0)
				world.ledger_change(item, 1)
				made[item] = 1
				data["item"] = item
				if Lazy.l("res://sim/systems/plans.gd").found_key != "":   # 0.68: a plan in ink: what it teaches
					data["plan_key"] = Lazy.l("res://sim/systems/plans.gd").found_key
		"spell":
			var Magic = Lazy.l("res://sim/systems/magic.gd")
			var C = Lazy.l("res://sim/systems/calligraphy.gd")
			if defs.has("items", C.SCROLL):
				# 0.69.1 (playtest: "ruin spells on paper: don't auto-learn spells from ruins; give the spell as
				# writing, consumed when learned"): a spell scroll into the pack, never learned on the spot,
				# whoever finds it (one who knows no magic has something to sell). Of the site's own writing,
				# else any spell that can be written; one the finder doesn't know first, the open ones (it
				# builds on what they know, their magic reaches) before the rest.
				var own: Array = pick.get("spells", [])
				var pool: Array = (own if not own.is_empty() else defs.ids("spells")).filter(func(sp): return C.scroll_spell(defs, String(sp)))
				var unknown: Array = pool.filter(func(sp): return not Magic.knows(e, String(sp)))
				var open: Array = unknown.filter(func(sp): return Magic.can_learn(defs, e, String(sp)) == "")
				var from: Array = open if not open.is_empty() else (unknown if not unknown.is_empty() else pool)
				if from.is_empty():
					data["what"] = "nothing"
				else:
					var sp: String = String(from[world.rng.randi_range(0, from.size() - 1)])
					var key := "%s:%s" % [C.SPELL, sp]
					Inventory.add(e.inventory, C.SCROLL, 1, 0.0, 0, Inventory.NO_EN, key)
					world.ledger_change(C.SCROLL, 1)
					made[C.SCROLL] = 1
					data["what"] = "scroll"
					data["spell"] = sp
			elif not e.skills.has(Magic.SKILL):
				data["what"] = "writing"   # faded writing nobody here can read
			else:
				var open := []
				var own: Array = pick.get("spells", [])   # 0.42: a site's own writing
				for sp in (own if not own.is_empty() else defs.ids("spells")):
					var sd: Dictionary = defs.get_def("spells", sp)
					if String(sd.get("kind", "")) != "art" and not Magic.knows(e, sp) and not sd.get("requires_art", false) and not sd.get("innate", false) \
							and Magic.unmet(defs, e, sp).is_empty() and Magic.magic_enough(defs, e, sp):   # 0.42: only what builds on what they know (0.64: and their magic reaches)
						open.append(sp)
				var beyond: Array = own.filter(func(sp): return not Magic.knows(e, String(sp)) and (not Magic.unmet(defs, e, String(sp)).is_empty() or not Magic.magic_enough(defs, e, String(sp))))
				if open.is_empty() and not beyond.is_empty():
					# 0.42: the site's writing is there, and beyond them yet: it says what it builds on.
					data["what"] = "writing"
					data["spell"] = String(beyond[0])
					data["needs"] = Magic.unmet(defs, e, String(beyond[0]))
					if not Magic.magic_enough(defs, e, String(beyond[0])):
						data["level"] = Magic.min_magic(defs, String(beyond[0]))   # 0.64: beyond their magic yet
				elif open.is_empty():
					data["what"] = "nothing"
				else:
					var sp: String = open[world.rng.randi_range(0, open.size() - 1)]
					Magic.learn(world, defs, e, sp)
					data["spell"] = sp
		"guardian":
			if away:   # 0.92: fought off by the band, a wound for the one who woke it
				var Inj = Lazy.l("res://sim/systems/injuries.gd")
				data["what"] = "hurt"
				data["guardian"] = -1
				var inj := "deep_cut" if defs.has("injuries", "deep_cut") and not Inj.has(e, "deep_cut") else ""
				if inj != "":
					data["injury"] = inj
					world.record("searched_ruin", [e.id], data, true)
					Inj.inflict(world, defs, e, inj)
					return made
				data["what"] = "nothing"
			else:
				data["guardian"] = _guardian(world, defs, r).id
		"plan":   # 0.35: an old written plan (systems/plans.gd)
			if pick.has("plans"):   # 0.40: a site's own: how one of its buildings was raised, worked out on the spot
				var open: Array = _open_plans(defs, e, pick)
				var plan: String = open[world.rng.randi_range(0, open.size() - 1)]
				data["plan"] = plan
				world.record("searched_ruin", [e.id], data, true)
				Lazy.l("res://sim/systems/plans.gd").learn(world, defs, e, plan, "found")
				return made
			var item: String = Lazy.l("res://sim/systems/plans.gd").find(world, defs, e, by_water(world, r))   # 0.98: a ruin by the water may hold the longship's
			if item == "":
				data["what"] = "nothing"
			else:
				made[item] = 1
				data["item"] = item
		"goods":   # 0.40: a few plain things, left behind
			var items: Array = pick.get("items", []).filter(func(i): return defs.has("items", i))
			var span: Array = pick.get("qty", [1, 3])
			if items.is_empty():
				data["what"] = "nothing"
			else:
				var item: String = items[world.rng.randi_range(0, items.size() - 1)]
				var n: int = world.rng.randi_range(int(span[0]), int(span[-1]))
				if n > 0:
					Inventory.add(e.inventory, item, n)
					world.ledger_change(item, n)
					made[item] = n
					data["item"] = item
					data["qty"] = n
				else:
					data["what"] = "nothing"
		"hurt":   # 0.40: falling stone, a rotten floor
			var hurts: Array = pick.get("injuries", []).filter(func(i): return defs.has("injuries", i) and not Lazy.l("res://sim/systems/injuries.gd").has(e, i))
			if hurts.is_empty():
				data["what"] = "nothing"
			else:
				var inj: String = hurts[world.rng.randi_range(0, hurts.size() - 1)]
				data["injury"] = inj
				world.record("searched_ruin", [e.id], data, true)
				Lazy.l("res://sim/systems/injuries.gd").inflict(world, defs, e, inj)
				return made
	world.record("searched_ruin", [e.id], data, String(data.what) != "nothing")
	return made


## 0.40: a find that can be had: a `plan` find with `plans` only while one of them is in
## the data and unknown to the searcher (B's buildings may not be in the data yet).
## 0.98 (longship_plan): a ruin with open water within BY_WATER tiles (a found plan may then be
## the longship's: Plans.find). A 13 x 13 look at the map's tags, only when a plan is found.
const BY_WATER := 6

static func by_water(world, r) -> bool:
	if r == null or not (r.get("pos") is Array):
		return false
	var at := Vector2i(int(r.pos[0]), int(r.pos[1]))
	for dy in range(-BY_WATER, BY_WATER + 1):
		for dx in range(-BY_WATER, BY_WATER + 1):
			var p := at + Vector2i(dx, dy)
			if world.map.in_bounds(p) and world.map.has_tag(p, "water"):
				return true
	return false


static func _open(defs, e, f: Dictionary) -> bool:
	if f.has("spells"):   # 0.42: a site's own writing, while some of it is still unknown to the searcher
		return f.spells.any(func(sp): return not e.spells.has(String(sp)))
	return not f.has("plans") or not _open_plans(defs, e, f).is_empty()


static func _open_plans(defs, e, f: Dictionary) -> Array:
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	return f.get("plans", []).filter(func(id): return defs.has("structures", String(id)) and not Plans.knows(e, String(id)))


## One of the old dead, risen and masterless, beside the ruin.
static func _guardian(world, defs, r):
	var Entity = Lazy.l("res://sim/state/entity.gd")
	var g = Entity.new()
	g.id = world.new_id()
	g.kind = "person"
	g.name = "An old guardian"
	g.born = world.time - 300 * Clock.year_seconds(defs.config.calendar)
	for n in defs.ids("needs"):
		g.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		g.attributes[a] = 10
	g.attributes["strength"] = 12
	g.hp_max = 8
	g.hp = 8
	g.hostile = true
	g.persistent = true
	g.ai = {"undead": {"master": -1, "since": world.time, "spell": "raise_thrall"}}
	var fp: Array = defs.get_def("structures", r.type).footprint
	var spot := Vector2i(int(r.pos[0]) + int(fp[0]), int(r.pos[1]))
	for off in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-2, 0), Vector2i(0, -1)]:
		if world.map.walkable(spot + off) and world.structure_at(spot + off) == null:
			spot = spot + off
			break
	g.pos = spot
	g.tier = 1
	world._defs = defs
	world.add(g)
	return g


const SAME_SITE_WITHIN := 3

## On load: an older world gains the map's ruins, once (none that stand already).
static func populate_map(world, defs) -> void:
	var meta: Dictionary = world.map_meta()
	var have := []
	for s in world.structures:
		if defs.get_def("structures", s.type).has("finds"):
			have.append(s)
	var added := 0
	for ms in meta.structures:
		if not defs.get_def("structures", ms.type).has("finds"):
			continue
		# 0.43: ruins grew to a hut's size, and two moved a tile on the map to stand clear
		# of trees: one of the same kind within a few tiles of where the map has it is that
		# one (an older world keeps its site where it stands, and gets no second).
		if have.any(func(s): return s.type == ms.type and absi(int(s.pos[0]) - int(ms.pos[0])) <= SAME_SITE_WITHIN and absi(int(s.pos[1]) - int(ms.pos[1])) <= SAME_SITE_WITHIN):
			continue
		if Lazy.l("res://sim/systems/dismantle.gd").was_taken_down(world, String(ms.type), Vector2i(int(ms.pos[0]), int(ms.pos[1]))):
			continue   # 0.47: cleared away (systems/wear.gd): it stays gone
		if not _clear(world, defs, ms.type, Vector2i(ms.pos[0], ms.pos[1])):
			continue   # 0.40: something of theirs stands there: leave it (it's tried again next load)
		world.add_structure(defs, ms.type, Vector2i(ms.pos[0], ms.pos[1]), 0.0, false)
		added += 1
	if added > 0:
		world.index_structures(defs)


static func _clear(world, defs, type: String, at: Vector2i) -> bool:
	var fp: Array = defs.get_def("structures", type).footprint
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			var p := at + Vector2i(dx, dy)
			if not world.map.walkable(p) or world.structure_at(p) != null:
				return false
	return true
