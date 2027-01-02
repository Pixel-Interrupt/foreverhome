extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Purposeful buildings (0.40; docs/RELEASE_040_PLAN.md piece B; playtest: "Let's add some more
## purposeful buildings... Don't just give me easy access to these buildings though, make me
## work for it"). Every one is plan-gated (`build.plan`, systems/plans.gd) and does something
## in the simulation, for the player and villagers alike:
##
##  - stores (storehouse, stone storehouse, granary, stone granary, root cellar): storage with
##    no beds. A store's `slots` are kinds of thing (a stack holds any number: Inventory.add),
##    so a storehouse keeps more kinds than a hut; `spoilage_mult` keeps food longer; a store
##    with `only_tags` takes only items carrying one of those tags (a granary: "field", the
##    crops and their seed; a root cellar: "food"). `Places.accepts` / `Places.room_for` are
##    the one rule every path that puts things into a store asks; `Places.store` (the usual
##    store) is never one of these, so a path that fills "the home store" can't break it.
##  - smokehouse: a "smoking" station; its recipes (data/processes/smoking.json) are laid by
##    by villagers through Preserve, before the rack's.
##  - workshop (`craft_levels`, `craft_pace`, for its `serves` skills): crafts done beside it.
##  - infirmary (`recovery`, `treat_window`): the laid-up who lie in it; a healer treating there.
##  - watchtower (`sight`, `watch`): the household at home sees threats from further and feels
##    safer; the storyteller's bands are sighted a day out (Story).
##
## "Beside" and "in" are where someone stands in the bubble; away from the player (the hourly
## tier) and while the years pass, a building at home counts for the household (positions are
## abstract there): `abstract`.

const Prof := preload("res://sim/core/prof.gd")   # (tools only)
const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const NONE := {}

## Priorities' building want (`want`): what makes each worth raising.
const FULL_FREE_SLOTS := 2          # the general stores at home have this few kinds' room left
const FIELD_SPILL := 40             # field crops and seed this many, and nowhere better for them
const MICE_WANT := 500             # 0.50: a store this thick with mice (per mille: systems/vermin.gd) wants a better one
const CELLAR_FOOD_DAYS := 3.0       # perishable food this many days a head, and no cellar
const SMOKE_INPUT := 6              # raw meat or fish in the stores (a batch)
const HUNTER_LEVEL := 3.0           # ...or someone at home who hunts this well
const CRAFTER_LEVEL := 5.0          # someone at home this good at a workshop's skill
const WANT_U := 0.4
const WALLS_WANTED := 2             # 0.50: a household warned of a band raises this many stretches of palisade
## Storyteller: how long before a band arrives the watchtower sights it (story.gd). 0.72: a
## tower's own `warn_hours` (the stone watchtower's 36) says; this is for one that says nothing.
const TOWER_LEAD_HOURS := 24


# --- reading the data -------------------------------------------------------------------

static func effect(defs, type: String, key: String) -> float:
	return float(defs.get_def("structures", type).get("effects", NONE).get(key, 0.0))


## 0.99.1: the most any building gives of `key` (0 if none does), from the data, kept per load:
## a cheap bound to test against before `beside` looks through every structure.
static var _most_defs = null
static var _most := {}

static func most(defs, key: String) -> float:
	if _most_defs != defs:
		_most_defs = defs
		_most = {}
	if not _most.has(key):
		var m := 0.0
		for id in defs.ids("structures"):
			m = maxf(m, effect(defs, String(id), key))
		_most[key] = m
	return float(_most[key])


static func serves(defs, type: String, skill: String) -> bool:
	var s: Array = defs.get_def("structures", type).get("serves", [])
	return s.is_empty() or skill in s


## Every structure kind with an effect, in the data's order.
static func types_with(defs, key: String) -> Array:
	return defs.listed("structures").filter(func(id): return effect(defs, id, key) > 0.0)


## Away from the player, or while the years pass: where someone stands doesn't decide.
static func abstract(world, e) -> bool:
	return world.skipping or e.tier != 1 or e.pos == null


## 0.86 (designer: "traders head for the marketplace"): a village's market stall (the first with a
## `market` effect in its area), or null. Arriving far traders and village rounds stand and deal by it
## (`market_spot`) and pass their stay about it (`market_ground`); they still sleep in the houses
## open to them and drink at the well (systems/hospitality.gd). Ties and cost: the 0.54 stall's own
## effect (a better price) now also brings the trade to it; one look at the area's kept list a leg.
const MARKET_GROUND := 3   # tiles round the stall a staying trader keeps to

static func market(world, defs, place_id: String):
	if place_id == "" or not world.place_ids.has(place_id):
		return null
	var m := at_home(world, defs, Places.area(world, place_id), "market")
	return null if m.is_empty() else m[0]


## A free tile beside the village's market stall, toward `from`; (-1, -1) with none.
static func market_spot(world, defs, place_id: String, from: Vector2i) -> Vector2i:
	var s = market(world, defs, place_id)
	return Vector2i(-1, -1) if s == null else Places.beside(world, defs, s, from)


## The ground about the market stall ([x, y, w, h], a visitor's `ai.visit`), or [] with none.
static func market_ground(world, defs, place_id: String) -> Array:
	var s = market(world, defs, place_id)
	if s == null:
		return []
	var r := _rect(defs, s).grow(MARKET_GROUND)
	return [r.position.x, r.position.y, r.size.x, r.size.y]


## The structures in a home area with an effect.
static func at_home(world, defs, home: Rect2i, key: String) -> Array:
	var out := []
	if home.size == Vector2i.ZERO:
		return out
	for s in Places.in_area(world, home):   # 0.45 (speed): the home's structures, kept
		if effect(defs, s.type, key) > 0.0:
			out.append(s)
	return out


static func _rect(defs, s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(s.pos[0], s.pos[1], fp[0], fp[1])


## The best `key` among the buildings beside `e` (touching their tile; away: any at their
## home), for work of `skill` ("" = any). 0 if none.
static func beside(world, defs, e, key: String, skill := "") -> float:
	var best := 0.0
	if abstract(world, e):
		for s in at_home(world, defs, Places.home_area(world, e), key):
			if skill == "" or serves(defs, s.type, skill):
				best = maxf(best, effect(defs, s.type, key))
		return best
	for s in world.structures:
		var v := effect(defs, s.type, key)
		if v > best and (skill == "" or serves(defs, s.type, skill)) and _rect(defs, s).grow(1).has_point(e.pos):
			best = v
	return best


## The best `key` among the buildings `e` lies in (standing on its floor; away: any at home,
## when they're laid up). 0 if none.
static func lying_in(world, defs, e, key: String) -> float:
	var best := 0.0
	if abstract(world, e):
		if not laid_up(defs, e):
			return 0.0
		for s in at_home(world, defs, care_area(world, e), key):
			best = maxf(best, effect(defs, s.type, key))
		return best
	for s in world.structures:
		var v := effect(defs, s.type, key)
		if v > best and _rect(defs, s).has_point(e.pos):
			best = v
	return best


## 0.72 (playtest: "Stone Watchtower as a thing"): how many hours out the towers of a home area
## sight a band on its way: the best `warn_hours` among the buildings there that see (`sight`),
## TOWER_LEAD_HOURS for one that doesn't say; 0 with none.
static func warn_hours(world, defs, home: Rect2i) -> int:
	var best := 0
	for s in at_home(world, defs, home, "sight"):
		var h := int(effect(defs, s.type, "warn_hours"))
		best = maxi(best, h if h > 0 else TOWER_LEAD_HOURS)
	return best


# --- the infirmary --------------------------------------------------------------------------

## Too sick to work, or carrying an injury that mends with time.
static func laid_up(defs, e) -> bool:
	if Lazy.l("res://sim/systems/disease.gd").bedridden(defs, e):
		return true
	for inj in e.injuries:
		if float(defs.get_def("injuries", inj.id).get("heals_after_days", 0.0)) > 0.0:
			return true
	return false


## 1.7 (healers_go_to): where `e` lies when sick: the village they went to be healed at, else their home.
static func care_area(world, e) -> Rect2i:
	var to: String = Lazy.l("res://sim/systems/cure.gd").at(e) if e.ai.has("cure") else ""
	return Places.area(world, to) if to != "" else Places.home_area(world, e)


## Where someone laid up lies at home: on the floor of an infirmary there whose hearth is lit
## (or that has none), the tile nearest them; else (-1, -1) and they go to bed as before.
static func sickbed(world, defs, e) -> Vector2i:
	if e.pos == null or not laid_up(defs, e):
		return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for s in at_home(world, defs, care_area(world, e), "recovery"):
		if defs.get_def("structures", s.type).has("burns") and float(s.get("fuel", 0.0)) <= 0.0:
			continue
		var r := _rect(defs, s)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var p := Vector2i(x, y)
				var d: int = (p - e.pos).length_squared()
				if world.map.walkable(p) and d < best_d:
					best = p
					best_d = d
	return best


## Whether anyone of a home is laid up (an infirmary's hearth is then a fire to keep).
static func anyone_laid_up(world, defs, home: Rect2i) -> bool:
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind == "person" and o.alive and laid_up(defs, o) and Places.home_area(world, o) == home:
			return true
	return false


## The day's mending of an injury in an infirmary (Injuries.tick_day): each day lying in one
## counts (recovery - 1) days more, kept in whole days on `ai.mended` {injury: days}.
static func mend_day(world, defs, e) -> void:
	var r := lying_in(world, defs, e, "recovery")
	var m: Dictionary = e.ai.get("mended", NONE).duplicate()
	for k in m.keys():
		if not e.injuries.any(func(inj): return String(inj.id) == String(k)):
			m.erase(k)
	var extra: int = (roundi(r - 1.0) if r > 1.0 else 0) + Lazy.l("res://sim/systems/remedies.gd").mend_extra(world, e)   # 0.46: a poultice or salve on it
	if extra > 0:
		for inj in e.injuries:
			if float(defs.get_def("injuries", inj.id).get("heals_after_days", 0.0)) > 0.0:
				m[String(inj.id)] = int(m.get(String(inj.id), 0)) + extra
	if m.is_empty():
		e.ai.erase("mended")
	else:
		e.ai["mended"] = m


static func mended_days(e, injury_id: String) -> int:
	return int(e.ai.get("mended", NONE).get(injury_id, 0))


# --- the stores: putting the right things in the right place --------------------------------

## Once a day, a household with a granary or a cellar moves what belongs there out of its
## other stores (as they'd tidy the stores by hand): field crops and seed to a granary,
## food that won't keep to a cellar. A move, not the ledger's business. Returns the stacks moved.
## 0.58 (everything in its place): and then a few stacks more (`TIDY_STACKS` a day) of anything
## that has a better place by Places.store_for's order (ore to the forge, the spears to the
## armoury, the tools to the storehouse), so a home's things come to where they belong over
## the first days without a day of nothing but carrying. Never from one hut to the next, nor
## anything worse placed (Places.place_rank). The grain and the cellar's food move at once, as
## since 0.40 (what won't keep can't wait its turn).
const TIDY_STACKS := 6

static func tidy(world, defs, home: Rect2i, most := TIDY_STACKS) -> int:
	if home.size == Vector2i.ZERO:
		return 0
	var _p0 := Prof.t()
	var all := Places.stores(world, defs, home)
	Prof.lap("tidy stores", _p0)
	if all.size() < 2:
		return 0
	var moved := 0
	var others := 0
	var where := {}   # 0.85 (speed): item -> its store_for, while nothing has moved (a move clears it)
	for from in all:
		for st in from.storage.duplicate():
			if from.has("kept") and from.kept.keys().any(func(k): return String(k).ends_with(":" + String(st.item))):
				continue   # (what an outsider left here is kept here for them: Theft)
			var item := String(st.item)
			var _pt := Prof.t()
			if not where.has(item):
				where[item] = Places.store_for(world, defs, null, home, item)
				_pt = Prof.lap("tidy store_for", _pt)
			var to = where[item]
			if to == null or to == from or Places.place_rank(defs, to, item) >= Places.place_rank(defs, from, item):
				Prof.lap("tidy rank", _pt)
				continue
			var urgent: bool = not Places.only_tags(defs, to).is_empty() and Places.general(defs, from) and _only_takes(defs, to, item)
			if not urgent:
				if others >= most:
					continue
				others += 1
			var got := Inventory.take(from.storage, item, int(st.qty), int(st.get("q", 0)))
			Inventory.give(to.storage, item, got)
			moved += 1
			where.clear()
			Prof.lap("tidy move", _pt)
	return moved


## Whether a store kept for some things (`only_tags`) is kept for this one (a granary's barley;
## not a hoe, which a granary keeps but needn't have tonight).
static func _only_takes(defs, s: Dictionary, item: String) -> bool:
	for t in defs.get_def("items", item).get("tags", []):
		if t in Places.only_tags(defs, s):
			return true
	return false


# --- 0.58: putting away where it belongs, and where things are kept ------------------------

## What of `e`'s pack would be put away by "Put away where it belongs": [[item, qty, grade]],
## everything but what they wear and hold (the weapons in hand and a shield, the tool held, a
## light, a cart). The player's one tap; the rule is the villagers' (Places.store_for).
static func put_away_list(defs, e) -> Array:
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var Tools = Lazy.l("res://sim/systems/tools.gd")
	var keep := {}
	for kind in ["melee", "ranged"]:
		var h: Dictionary = Arms.hand(defs, e, kind)
		if not h.is_empty() and String(h.get("item", "")) != "":
			keep[String(h.item)] = 1
	var sh: Dictionary = Arms.shield(defs, e)
	if not sh.is_empty():
		keep[String(sh.item)] = 1
	var on: Dictionary = Needs.worn(defs, e)
	for slot in on:
		if slot != "" and String(on[slot]) != "":
			keep[String(on[slot])] = int(keep.get(String(on[slot]), 0)) + 1
	var tool: String = Tools.held(defs, e)
	if tool != "":
		keep[tool] = maxi(1, int(keep.get(tool, 0)))
	# 0.68 (systems/pouch.gd): the worn pouch and the coin in it stay (none worn: nothing kept, as before)
	var Pouch = Lazy.l("res://sim/systems/pouch.gd")
	var pouch: String = Pouch.worn(defs, e)
	if pouch != "":
		keep[pouch] = int(keep.get(pouch, 0)) + 1
		var held: Dictionary = Pouch.held(defs, e)
		for c in held:
			keep[c] = int(keep.get(c, 0)) + int(held[c])
	var Belt = Lazy.l("res://sim/systems/belt.gd")   # 0.92: the worn belt and the potions on it stay
	var belt: String = Belt.worn(defs, e)
	if belt != "":
		keep[belt] = int(keep.get(belt, 0)) + 1
		for row in Belt.held(defs, e):
			keep[String(row[0])] = int(keep.get(String(row[0]), 0)) + int(row[1])
	var light_kept := false
	var out := []
	var stacks: Array = e.inventory.duplicate()
	stacks.sort_custom(func(a, b): return int(a.get("q", 0)) > int(b.get("q", 0)))   # (what's kept back is the best of it)
	for st in stacks:
		var item := String(st.item)
		var d: Dictionary = defs.get_def("items", item)
		var n := int(st.qty)
		if float(d.get("carry_mult", 0.0)) > 1.0:
			continue   # a cart carries the rest
		if d.has("light") and not light_kept:
			light_kept = true
			n -= 1
		var k: int = mini(n, int(keep.get(item, 0)))
		if k > 0:
			keep[item] = int(keep[item]) - k
			n -= k
		if n > 0:
			out.append([item, n, int(st.get("q", 0))])
	return out


## 0.61 (playtest: "Nearby stores only"): how far Put away where it belongs reaches: a store
## with a wall within this many tiles of you (1 is beside it, as a craft's shelf: Work.
## home_stores_beside). A villager walks each thing to its store; the player's one tap saves
## only these few steps, so it is no more than theirs.
const PUT_AWAY_REACH := 3


## Whether store `s` has a tile within `reach` of `pos` (Chebyshev).
static func in_reach(defs, s: Dictionary, pos: Vector2i, reach := PUT_AWAY_REACH) -> bool:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(int(s.pos[0]) - reach, int(s.pos[1]) - reach, int(fp[0]) + 2 * reach, int(fp[1]) + 2 * reach).has_point(pos)


## Tiles from `pos` to the nearest tile of `s` (Chebyshev).
static func tiles_to(defs, s: Dictionary, pos: Vector2i) -> int:
	var fp: Array = defs.get_def("structures", s.type).footprint
	var dx := maxi(int(s.pos[0]) - pos.x, maxi(0, pos.x - (int(s.pos[0]) + int(fp[0]) - 1)))
	var dy := maxi(int(s.pos[1]) - pos.y, maxi(0, pos.y - (int(s.pos[1]) + int(fp[1]) - 1)))
	return maxi(dx, dy)


## Two stores of one kind for putting away: the same building, or both dwellings (any hut's
## store is as good as the hut by your bed).
static func _alike(defs, a: Dictionary, b: Dictionary) -> bool:
	return String(a.type) == String(b.type) or (Places.dwelling(defs, a) and Places.dwelling(defs, b))


## 0.61: where each row of put_away_list goes from where `e` stands: [{item, qty, q, to, belongs}].
## `belongs` is the store the household's rule puts it in (Places.store_for: the first in its
## order with room), `to` that store if it is within PUT_AWAY_REACH, else one of the same kind
## within reach with room (the hut beside you for the hut by your bed), else null: it stays in
## the pack, and the words say where it belongs. Both null: no store at home has room.
static func put_away_plan(world, defs, e) -> Array:
	var out := []
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return out
	for row in put_away_list(defs, e):
		var item := String(row[0])
		var at := _put_where(world, defs, e, home, item)
		out.append({"item": item, "qty": int(row[1]), "q": int(row[2]), "to": at[0], "belongs": at[1]})
	return out


## [the store within reach `item` goes into or null, the store it belongs in or null].
static func _put_where(world, defs, e, home: Rect2i, item: String) -> Array:
	var best = Places.store_for(world, defs, e, home, item)
	if best == null:
		return [null, null]
	if in_reach(defs, best, e.pos):
		return [best, best]
	for s in Places.put_order(world, defs, e, home, item):
		if s != best and _alike(defs, s, best) and in_reach(defs, s, e.pos) and Places.room_for(defs, s, item):
			return [s, best]
	return [null, best]


## Puts `e`'s pack away into the stores at home within reach, each thing where it belongs
## (put_away_plan): {"moved": {store id: {item: qty}}, "left": [item...] (no store had room),
## "far": {store id: [item...]} (it belongs in a store out of reach: still in the pack)}. A
## move, no ledger.
static func put_away_all(world, defs, e) -> Dictionary:
	var moved := {}
	var left := []
	var far := {}
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return {"moved": moved, "left": left, "far": far}
	for row in put_away_list(defs, e):
		var item := String(row[0])
		var at := _put_where(world, defs, e, home, item)   # (row by row: what went in before takes its room)
		if at[0] == null:
			if at[1] == null:
				left.append(item)
			else:
				if not far.has(int(at[1].id)):
					far[int(at[1].id)] = []
				if not item in far[int(at[1].id)]:
					far[int(at[1].id)].append(item)
			continue
		var s: Dictionary = at[0]
		var got := Inventory.move(e.inventory, s.storage, item, int(row[1]), int(row[2]))
		if int(got.qty) > 0:
			if not moved.has(int(s.id)):
				moved[int(s.id)] = {}
			moved[int(s.id)][item] = int(moved[int(s.id)].get(item, 0)) + int(got.qty)
	return {"moved": moved, "left": left, "far": far}


## 0.61: "Iron ore stays in your pack: it belongs in the forge, 14 tiles north-east." for what
## put_away_all left for a store out of reach (`far`: {store id: [item...]}), "" for none.
static func far_words(world, defs, e, far: Dictionary) -> String:
	if far.is_empty():
		return ""
	var bits := PackedStringArray()
	var all := PackedStringArray()
	var ids: Array = far.keys()
	ids.sort()
	for sid in ids:
		var s = null
		for st in world.structures:
			if int(st.id) == int(sid):
				s = st
				break
		if s == null:
			continue
		var names := PackedStringArray()
		for item in far[sid]:
			names.append(defs.item_words(String(item), 2))
			all.append(defs.item_words(String(item), 2))
		var shown := Words.and_more(names.slice(0, 3), names.size() - 3)   # 1.3 (and_more_oxford)
		var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
		var way := Places.bearing(Rect2i(e.pos, Vector2i.ONE), at)
		# 0.83.3 (playtest: "Went 'store all' and it told me to put poles in the workshop, there isn't
		# one"): the store said whose it is and where it stands, so it can be found (`_kept_where`).
		bits.append("%s in %s, %d tiles %s" % [shown, _kept_where(world, defs, s), tiles_to(defs, s, e.pos), way if way != "middle" else "off"])
	if bits.is_empty():
		return ""
	return "Still in your pack, kept further off: %s. Take %s there to put %s away." % ["; ".join(bits), "it" if all.size() == 1 else "them", "it" if all.size() == 1 else "them"]


## 0.83.3: "Lindenthorpe's workshop, at its south edge": a store by its place and where in it it
## stands, so the words name a building that is there to be found ("the workshop" alone read as
## one at hand).
static func _kept_where(world, defs, s: Dictionary) -> String:
	var label := String(defs.get_def("structures", s.type).label).to_lower()
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var pid := String(world.map.place_at(at).get("id", "")) if world.map != null else ""
	if pid == "":
		return "the " + label
	var nm: String = Places.label(world, pid)
	var area: Rect2i = Places.area(world, pid)
	var off: Vector2i = at - area.get_center()
	var side: String = "middle" if absi(off.x) <= area.size.x / 6 and absi(off.y) <= area.size.y / 6 else Places.bearing(area, at)
	return "%s's %s%s" % [nm, label, (", at its %s side" % side) if side != "middle" else ", in the middle"]


## 0.83.3: what of `e`'s pack no store at home has room for, said plainly ("" if all of it has a place):
## "No store at home has room for thatch and reeds."
static func no_room_words(world, defs, e) -> String:
	var names := PackedStringArray()
	for p in put_away_plan(world, defs, e):
		if p.to == null and p.belongs == null:
			var w: String = defs.item_words(String(p.item), 2)
			if not w in names:
				names.append(w)
	if names.is_empty():
		return ""
	var shown := Words.and_more(names.slice(0, 3), names.size() - 3)   # 1.3 (and_more_oxford)
	return "No store at home has room for %s: %s in your pack." % [shown, "it stays" if names.size() == 1 else "they stay"]   # 0.91: they stay, not "they stays"


## 0.58 (playtest: "I currently have to check three or four buildings to find something
## specific"): each store at home with what it holds, in the order things go into them (the
## crafts' stores, the granary and cellar, the storehouse, the huts): [[store, words]], words
## "iron ore, charcoal and 3 more" or what it keeps when it holds nothing yet.
const KEPT_NAMES := 4

static func kept_where(world, defs, home: Rect2i) -> Array:
	var out := []
	if home.size == Vector2i.ZERO:
		return out
	var keyed := []
	for s in Places.stores(world, defs, home):
		var rank := 0 if not Places.keeps(defs, String(s.type)).is_empty() else (1 if not Places.only_tags(defs, s).is_empty() else (3 if Places.dwelling(defs, s) else 2))
		keyed.append([rank, int(s.id), s])
	keyed.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for k in keyed:
		var s: Dictionary = k[2]
		var names := PackedStringArray()
		var by := {}
		for st in s.storage:
			by[String(st.item)] = int(by.get(String(st.item), 0)) + int(st.qty)
		var ids: Array = by.keys()
		ids.sort_custom(func(a, b): return int(by[a]) > int(by[b]) or (int(by[a]) == int(by[b]) and String(a) < String(b)))
		for id in ids.slice(0, KEPT_NAMES):
			names.append("%s %d" % [String(defs.get_def("items", id).label).to_lower(), int(by[id])])
		var words := Words.and_more(names, ids.size() - KEPT_NAMES)   # 1.3 (and_more_oxford)
		if ids.is_empty():
			words = "nothing yet" + ((": it keeps " + keeps_words(defs, String(s.type))) if not Places.keeps(defs, String(s.type)).is_empty() else "")
		out.append([s, words])
	return out


## "iron ore, charcoal, iron and poles": what a kind of store keeps first, short ("" for none).
static func keeps_words(defs, type: String) -> String:
	var k: Dictionary = Places.keeps(defs, type)
	if k.is_empty():
		return ""
	var words: Array = defs.get_def("structures", type).get("storage", NONE).get("keeps", [])
	var bits := PackedStringArray()
	var named := {}
	for w in words:
		var ws := String(w)
		var label: String = {"weapon": "weapons", "armour": "armour", "shield": "shields", "farm_tools": "farm tools"}.get(ws, "")
		if label != "":
			bits.append(label)
			continue
		# a tag or a station's work: name the things themselves
		for id in defs.listed("items"):
			if k.has(id) and not named.has(id) and (ws.begins_with("work_") or ws in defs.get_def("items", id).get("tags", [])):
				named[id] = true
				bits.append(String(defs.get_def("items", id).label).to_lower())
	if bits.size() <= 1:
		return "".join(bits)
	return Words.and_list(bits)


## The line a store's own sheet gives: what it keeps first, or that it takes anything.
static func keeps_line(defs, s: Dictionary) -> String:
	var d: Dictionary = defs.get_def("structures", s.type)
	var label := String(d.label)
	var kw := keeps_words(defs, String(s.type))
	var only := only_words(defs, Places.only_tags(defs, s))
	if Places.keeps_fuel_for_fire(defs, s):   # 1.3 (fuel_store)
		var what := kw if kw != "" else only
		return "%s keeps %s: the household puts them here before anywhere else. Firewood for its fire can be stored here too." % [label, what]
	if kw != "" and only != "":
		return "%s keeps %s, and %s: the household puts them here before anywhere else." % [label, only, kw]
	if kw != "":
		return "%s keeps %s, and nothing else: the household puts them here before anywhere else." % [label, kw]
	if only != "":
		return "%s keeps %s only." % [label, only]
	if Places.dwelling(defs, s):
		return "%s takes anything: food and firewood are kept in the huts, and what has a better place goes there first." % label
	return "%s takes anything: what isn't food or firewood comes here before the huts, unless a craft's store keeps it." % label


## 1.6 (walls_of_stone; the designer: "pretty sure we had a shitton of stone in storage... I don't expect forest or
## farming villages to go straight to stone walls but we're a mining town"): the wall a village raises where it would
## raise `t`: its better kind when the stone for WALL_AHEAD stretches lies in its stores already (so nobody quarries for
## it), stone isn't against its ways, and what it lives by most isn't the fields or the woods, else `t`.
const WALL_AHEAD := 2
const WOOD_FIRST := ["farming", "hunting"]

static func _wall_of(world, defs, home_id: String, home: Rect2i, t: String, kinds: Array) -> String:
	var up := String(defs.get_def("structures", t).get("upgrades_to", ""))
	if up == "" or not up in kinds or Lazy.l("res://sim/systems/bent.gd").against(world, defs, home_id, up) \
			or Lazy.l("res://sim/systems/plans.gd").needs_plan(defs, up):
		return t
	var most: Array = Lazy.l("res://sim/systems/bent.gd").top(world, defs, home_id, 1)
	if not most.is_empty() and String(most[0]) in WOOD_FIRST:
		return t
	var need: int = Lazy.l("res://sim/systems/supply.gd").stone_of(defs, up)
	return up if Inventory.count(Places.stock(world, defs, home), "stone") >= WALL_AHEAD * need else t


# --- the household's want (Priorities) ------------------------------------------------------

## A building the household needs and one of them knows how to raise: {u, type, by} or {}.
static func want(world, defs, home_id: String, home: Rect2i, people: Array, warned: bool) -> Dictionary:
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	var _pb := Prof.t()
	# 0.50: word of a band near home, and walls at home fewer than WALLS_WANTED: a palisade
	# (no plan needed: anyone can set stakes in a ditch).
	# 0.85 (systems/layout.gd): two stretches a road leaving home (a gate across each, the road its gap),
	# WALLS_WANTED to Layout.WALLS_MOST, while a road still has a gate to finish.
	var wall_types := types_with(defs, "defence").filter(func(t): return defs.get_def("structures", t).has("build"))   # (1.1: a thornwall is sung, never built)
	var walls: int = at_home(world, defs, home, "defence").size() if warned and not people.is_empty() and not wall_types.is_empty() else 1 << 20
	var Layout = Lazy.l("res://sim/systems/layout.gd")
	if walls < WALLS_WANTED or (walls < Layout.walls_wanted(world, home) and Layout.wall_site(world, defs, home, String(wall_types[0]), people).has("type")):
		for t in wall_types:
			if not Plans.needs_plan(defs, t):
				var by = people[0]
				for o in people:
					if float(o.skills.get("construction", 0.0)) > float(by.skills.get("construction", 0.0)):
						by = o
				return {"u": WANT_U, "type": _wall_of(world, defs, home_id, home, t, wall_types), "by": int(by.id)}
	_pb = Prof.lap("bw walls", _pb)
	var known := {}
	for o in people:
		for t in Plans.known(o):
			if not known.has(t) and Plans.place_refusal(defs, o, t) == "" and defs.has("structures", t):
				known[t] = o.id
	var have := {}
	for s in Places.in_area(world, home):
		have[s.type] = true
	_pb = Prof.lap("bw known+have", _pb)
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	if known.is_empty():
		var bw: Dictionary = Bent.building_want(world, defs, home_id, people, known, have)
		if bw.is_empty():
			bw = Lazy.l("res://sim/systems/haulage.gd").want(world, defs, home_id, home, people, WANT_U)
		return bw if not bw.is_empty() else Lazy.l("res://sim/systems/trench.gd").want(world, defs, home_id, home, people, WANT_U)   # 0.54: what its ways call for, of what needs no plan
	# 0.86 (systems/supply.gd; the designer's save): a building wanting much stone, with none in a store
	# at home or in reach, is passed over: the timber kind instead (a storehouse, a granary), or nothing
	var Supply = Lazy.l("res://sim/systems/supply.gd")
	var stone := [null]   # (asked once, when a stone kind first comes up)
	var pick := func(types: Array) -> Dictionary:
		for t in types:
			if known.has(t) and not Bent.against(world, defs, home_id, t):   # 0.54: never one against its ways (a hunting village's stone)
				if Supply.stone_of(defs, t) > Supply.FEW_STONE:
					if stone[0] == null:
						stone[0] = Supply.stone_to_hand(world, defs, home, Places.stock(world, defs, home))
					if not stone[0]:
						continue
				return {"u": WANT_U, "type": t, "by": int(known[t])}
		return {}
	var stores := Places.stores(world, defs, home)
	# Stores full: a storehouse (stone if they can).
	var free := 0
	var general := 0
	for s in stores:
		if Places.general(defs, s):
			general += 1
			free += int(defs.get_def("structures", s.type).storage.slots) - s.storage.size()
	if general > 0 and free <= FULL_FREE_SLOTS:
		var w: Dictionary = pick.call(["stone_storehouse", "storehouse"])
		if not w.is_empty():
			return w
	_pb = Prof.lap("bw stores", _pb)
	var stacks := Places.stock(world, defs, home)
	_pb = Prof.lap("bw stock", _pb)
	# Field crops piling up with nowhere better: a granary.
	if not _has_kind(defs, stores, "field"):
		var n := 0
		for st in stacks:
			if "field" in defs.get_def("items", st.item).get("tags", []):
				n += int(st.qty)
		if n >= FIELD_SPILL:
			var w: Dictionary = pick.call(["stone_granary", "granary"])
			if not w.is_empty():
				return w
	# 0.50 (systems/vermin.gd): stores thick with mice: a store they can't get into so easily.
	var worst := 0
	for s in stores:
		worst = maxi(worst, int(s.get("mice", 0)))
	if worst >= MICE_WANT:
		for t in ["stone_granary", "granary", "stone_storehouse"]:
			if not have.has(t):
				var w: Dictionary = pick.call([t])
				if not w.is_empty():
					return w
	# Food that won't keep, a few days of it a head, and no cellar.
	var Priorities = Lazy.l("res://sim/systems/priorities.gd")
	if not _has_kind(defs, stores, "food") and not have.has("root_cellar"):
		var per_day: float = Priorities._per_day(defs, "nutrition")
		if Priorities.perishable_food(defs, stacks) >= per_day * CELLAR_FOOD_DAYS * people.size():
			var w: Dictionary = pick.call(["root_cellar"])
			if not w.is_empty():
				return w
	_pb = Prof.lap("bw mice+cellar", _pb)
	var laid := false
	for o in people:
		laid = laid or laid_up(defs, o) or not o.conditions.is_empty()
	if laid and at_home(world, defs, home, "recovery").is_empty():
		var w: Dictionary = pick.call(types_with(defs, "recovery"))
		if not w.is_empty():
			return w
	if warned and at_home(world, defs, home, "sight").is_empty():
		var w: Dictionary = pick.call(_best_first(defs, types_with(defs, "sight"), "sight"))   # 0.72: the stone watchtower before the timber, if they know it
		if not w.is_empty():
			return w
	# 0.52 (systems/training.gd): raided lately, a watch kept or foes about, a training yard; a
	# household member set on mastering melee or ranged, the building for it
	_pb = Prof.lap("bw laid+sight", _pb)
	var tw: Dictionary = pick.call(Lazy.l("res://sim/systems/training.gd").wanted(world, defs, home_id, home, people))
	_pb = Prof.lap("bw training", _pb)
	if not tw.is_empty():
		return tw
	if not _has_station(world, defs, home, "smoking"):
		var meat := 0
		var hunter := false
		for st in stacks:
			if st.item in ["raw_meat", "raw_fish"]:
				meat += int(st.qty)
		for o in people:
			hunter = hunter or float(o.skills.get("hunting", 0.0)) >= HUNTER_LEVEL
		if meat >= SMOKE_INPUT or hunter:
			var w: Dictionary = pick.call(_station_types(defs, "smoking"))
			if not w.is_empty():
				return w
	_pb = Prof.lap("bw smoking", _pb)
	if at_home(world, defs, home, "craft_levels").is_empty():
		for t in types_with(defs, "craft_levels"):
			if not known.has(t):
				continue
			for o in people:
				for sk in defs.get_def("structures", t).get("serves", []):
					if float(o.skills.get(sk, 0.0)) >= CRAFTER_LEVEL:
						return {"u": WANT_U, "type": t, "by": int(known[t])}
	# 0.54 (systems/bent.gd): what the village's ways call for (a quarry for miners, a market
	# stall for traders, standing stones for casters...)
	_pb = Prof.lap("bw craft", _pb)
	if known.has("mint") and not have.has("mint") and Lazy.l("res://sim/systems/mint.gd").wants_mint(world, defs, home_id, home, people):
		var mw: Dictionary = pick.call(["mint"])   # 0.97: silver at home and a die (or a smith to cut one): a mint, for its head to strike at
		if not mw.is_empty():
			return mw
	if known.has("smelter") and not have.has("smelter") and _wants_smelter(world, defs, home_id, home, people, stacks):
		var sw: Dictionary = pick.call(["smelter"])   # 1.2: a forge, a smith, and ore to smelt: two blooms a round
		if not sw.is_empty():
			return sw
	var themed: Dictionary = Bent.building_want(world, defs, home_id, people, known, have)
	_pb = Prof.lap("bw bent", _pb)
	if not themed.is_empty():
		return themed
	# 0.44: last, a bridge where the river by home has no crossing near (systems/bridges.gd).
	var cart: Dictionary = Lazy.l("res://sim/systems/haulage.gd").want(world, defs, home_id, home, people, WANT_U)   # 1.5: an oxcart, for more than a handcart holds
	if not cart.is_empty():
		return cart
	var bridge: Dictionary = Lazy.l("res://sim/systems/bridges.gd").want(world, defs, home, known, WANT_U)
	Prof.lap("bw bridge", _pb)
	if not bridge.is_empty() and not Bent.against(world, defs, home_id, String(bridge.get("type", ""))):
		return bridge
	return Lazy.l("res://sim/systems/trench.gd").want(world, defs, home_id, home, people, WANT_U)   # 1.6 (trench_palisade): with nothing else wanted


## 1.2 (smelter; the designer: industrial villages "make a lot"): a household raises a smelter when it
## has a forge, a smith (smithing taught, SMELTER_SMITH or more), and ore: SMELTER_ORE at home, or ore
## in the day's reach of home. Never the player's (their stores, their call).
const SMELTER_SMITH := 5.0
const SMELTER_ORE := 4

static func _wants_smelter(world, defs, home_id: String, home: Rect2i, people: Array, stacks: Array) -> bool:
	if world.pc_entity() != null and people.has(world.pc_entity()):
		return false
	if Places.station_in(world, defs, home, "forge") == null:
		return false
	var W = Lazy.l("res://sim/systems/work.gd")
	if not people.any(func(o): return W.knows_skill(defs, o, "smithing") and float(o.skills.get("smithing", 0.0)) >= SMELTER_SMITH):
		return false
	if Inventory.count(stacks, "iron_ore") >= SMELTER_ORE:
		return true
	for p in world.map.places:
		if String(p.id) == home_id:
			return int(Lazy.l("res://sim/systems/chronicle.gd")._supply_for(world, defs, p).get("mine_ore", 0)) > 0
	return false


## 0.54 (systems/bent.gd): a gathering of a terrain tag that a building at the worker's home
## `works_on` (a quarry: rock and ore) yields x its `works` effect, in every tier; 0.85: and, in the
## bubble, one within WORKS_REACH of where they work, anyone's, anywhere.
static func works_mult(world, defs, e, d: Dictionary) -> float:
	if String(d.get("kind", "")) != "gather":
		return 1.0
	var tag := String(d.get("requires", NONE).get("terrain_tag", ""))
	if tag == "" or e == null or not _works_tags(defs).has(tag):
		return 1.0
	var m := 1.0
	for s in _village_works(world, defs, Places.home_id(world, e)):
		if tag in defs.get_def("structures", s.type).get("works_on", []) and works_ground(world, defs, s):   # 0.83.3: only one standing on its stone
			m = maxf(m, effect(defs, String(s.type), "works"))
	# 0.85 (playtest: "Make sure quarry benefit works even outside influence. Works for anyone using
	# it"): where someone stands to work (the bubble), any quarry within WORKS_REACH tiles of them,
	# standing on its stone, wherever it is and whoever's it is
	if not abstract(world, e):
		var r := Rect2i(e.pos - Vector2i(WORKS_REACH, WORKS_REACH), Vector2i(2 * WORKS_REACH + 1, 2 * WORKS_REACH + 1))
		for s in world.structures:
			if not _works_types(defs).has(String(s.type)) or not tag in defs.get_def("structures", s.type).get("works_on", []):
				continue
			if r.intersects(_rect(defs, s)) and works_ground(world, defs, s):
				m = maxf(m, effect(defs, String(s.type), "works"))
	return m


## 1.7 (quarry_in_influence; the designer: "Make sure the benefits count for quarry works built within influence,
## not just border. 'Within' is at least one building tile inside"): the works that are a village's: with a tile in
## its area or in its border (Culture.border, which its influence draws).
## Driven by: the same wants that set anybody quarrying. Over-optimised: a works at the far edge is a long walk from
## the stores it fills. Ties and cost: Culture's reach; listed once an hour a village, and when anything is built.
static var _vw_key := []
static var _vw := {}

static func _village_works(world, defs, pid: String) -> Array:
	if pid == "":
		return []
	var key := [world.get_instance_id(), world.structures_gen, world.structures.size(), Lazy.l("res://sim/systems/culture.gd").rev(), world.time / Clock.HOUR]
	if key != _vw_key:
		_vw_key = key
		_vw = {}
	if not _vw.has(pid):
		var ground := _works_ground_of(world, pid)
		_vw[pid] = world.structures.filter(func(s): return _works_types(defs).has(String(s.type)) and ground.intersects(_rect(defs, s)))
	return _vw[pid]


static func _works_ground_of(world, pid: String) -> Rect2i:
	var a := Places.area(world, pid)
	return a if a.size == Vector2i.ZERO else a.merge(Lazy.l("res://sim/systems/culture.gd").border(world, pid))


## Whether a village has a quarry works at its pit, for Spoil.digs_today: as `pit_head_by`, for its whole ground.
static func pit_head_of(world, defs, pid: String, out: int) -> float:
	return pit_head_by(world, defs, _works_ground_of(world, pid).merge(Places.area(world, pid).grow(out)))


## 0.85: how near a quarry its face is worked (tiles from its footprint to where the worker stands).
const WORKS_REACH := 6
static var _wt_defs = null
static var _wt := {}

static func _works_types(defs) -> Dictionary:
	if not is_same(_wt_defs, defs):
		_wt = {}
		for t in types_with(defs, "works"):
			_wt[String(t)] = true
		_wt_defs = defs
	return _wt


## 0.83.3 (playtest: "Build quarry on at least 1 stone tile to get the benefits. Prevent building
## elsewhere."): whether a building that `works_on` ground stands on some of it, or (1.7) touches it
## (a tag it works: rock, an ore outcrop, rubble, a pit). Building.placement_problem holds new
## ones to it; one raised before, elsewhere, stands but gives nothing (its sheet says so).
## 1.3 (pit_head; the designer: "a reward/incentive for building one quarry building next to a pit,
## mainly because it'll add to the industrial aesthetic"): a quarry works standing with a tile over dug
## ground, or beside it (1.7) (its `works_on` has "spoil", as it stands over a rock face) is a pit head: its windlass and
## cart track haul the spoil out. Digging the ground out within PIT_HEAD_REACH tiles of its footprint
## goes x its `works` quicker (Work.labour_seconds), for anyone, and a village with one by its ground
## digs more often (Spoil.digs_today). Returns that `works` (1.0 with none near). A walk over the
## map's structures, only for a process that wrecks the ground.
const PIT_HEAD_REACH := 12
const PIT := "spoil"

static func pit_head_by(world, defs, r: Rect2i) -> float:
	var m := 1.0
	for s in world.structures:
		if not _works_types(defs).has(String(s.type)) or not PIT in defs.get_def("structures", s.type).get("works_on", []):
			continue
		var fp := _rect(defs, s)
		if not fp.grow(PIT_HEAD_REACH).intersects(r):
			continue
		if _ground_by(world, fp, [PIT]):   # (1.7, pit_by_quarry: over the pit or touching it)
			m = maxf(m, effect(defs, String(s.type), "works"))
	return m


static func works_ground(world, defs, s: Dictionary) -> bool:
	var tags: Array = defs.get_def("structures", s.type).get("works_on", [])
	if tags.is_empty():
		return true
	return _ground_by(world, _rect(defs, s), tags)


## 1.7 (pit_by_quarry; the designer: "a quarry works touching a pit tile would give the same benefits"): whether a
## footprint stands on or touches (corners too) ground of one of `tags`.
static func _ground_by(world, fp: Rect2i, tags: Array) -> bool:
	for y in range(fp.position.y - 1, fp.end.y + 1):
		for x in range(fp.position.x - 1, fp.end.x + 1):
			var p := Vector2i(x, y)
			if world.map.in_bounds(p):
				for t in tags:
					if world.map.has_tag(p, String(t)):
						return true
	return false


static var _works_defs = null
static var _works := {}

static func _works_tags(defs) -> Dictionary:
	if not is_same(_works_defs, defs):
		_works = {}
		for t in types_with(defs, "works"):
			for tag in defs.get_def("structures", t).get("works_on", []):
				_works[String(tag)] = true
		_works_defs = defs
	return _works


## 0.72: kinds by an effect, the most first (ties in the data's order).
static func _best_first(defs, types: Array, key: String) -> Array:
	var out := types.duplicate()
	out.sort_custom(func(a, b): return effect(defs, a, key) > effect(defs, b, key) or (effect(defs, a, key) == effect(defs, b, key) and types.find(a) < types.find(b)))
	return out


static func _has_kind(defs, stores: Array, tag: String) -> bool:
	for s in stores:
		if tag in Places.only_tags(defs, s):
			return true
	return false


static func _has_station(world, defs, home: Rect2i, tag: String) -> bool:
	return Places.station_in(world, defs, home, tag) != null


static func _station_types(defs, tag: String) -> Array:
	return defs.listed("structures").filter(func(id): return tag in defs.get_def("structures", id).get("station_tags", []))


# --- words (the building's sheet, the chore board, the Build tab) ---------------------------

## What it's for, in a line ("" for a building that isn't one of these).
static func purpose(defs, type: String) -> String:
	var d: Dictionary = defs.get_def("structures", type)
	if d.has("bridge"):   # 0.44
		return Lazy.l("res://sim/systems/bridges.gd").purpose(defs, type) + "."
	if d.has("caps"):   # 1.5 (wall_end_caps)
		return "Goes on a %s or on open ground: at its end, on a corner, along it, or either side of a gate." % String(defs.get_def("structures", String(d.caps)).label).to_lower()
	if d.has("slows"):   # 1.6 (systems/trench.gd)
		return "Crossing it takes %d times as long. Dig it along the outside of a wall, clear of the road, and whoever comes over the wall comes slowly." % int(d.slows)
	if d.has("raft"):   # 0.62 (systems/rafts.gd)
		if int(d.raft.get("crew", 1)) > 1:   # 0.77: a longship
			return "Carries %d (you at the helm, and your household or band) and a small hold over the water, a tile up onto a bank, and sails itself on a heading along the water." % int(d.raft.crew)
		return "Carries one person and their pack over rivers and meres, and a tile up onto a bank."
	if bool(d.get("chest", false)):   # 0.99 (systems/chest.gd)
		return "Keeps %d kinds of thing for whoever made it, and only they can open it: the household never eats, builds, or trades from it. It stands indoors, in a hut, a house, or a roofed store. A thief may break it open (it takes a while, and the noise carries) or carry it off whole, which is heavy." % int(d.storage.slots)
	if d.has("tent"):   # 0.62 (systems/tents.gd)
		return "A bed out of the wind and rain for whoever pitched it, and no hearth: make a campfire beside it. Struck, it goes back in the pack."
	var bits := PackedStringArray()
	if d.has("storage") and int(d.get("capacity", 0)) == 0 and not bool(d.get("loose", false)) and not bool(d.get("nest", false)):
		var st: Dictionary = d.storage
		var only := only_words(defs, st.get("only_tags", []))
		var kw := keeps_words(defs, type)   # 0.58: a craft's own store
		if kw != "" and only == "":
			bits.append("Keeps its own %s (%d kinds): the household puts them here before any other store" % [kw, int(st.slots)])
		else:
			bits.append("Keeps %d kinds of thing%s, no beds" % [int(st.slots), (": " + only + (", and " + kw if kw != "" else "") + " only") if only != "" else ""])
		var mult := float(st.get("spoilage_mult", 1.0))
		if mult < 1.0:
			bits.append("Food keeps %s as long" % _times(1.0 / mult))
	if "pen" in d.get("station_tags", []):   # 0.57 (systems/pens.gd): its room; 1.5 (pasture_units): in pasture
		var Pens = Lazy.l("res://sim/systems/pens.gd")
		bits.append("%d pasture on plain grass, %s. Pens side by side are one pen" % [Pens.pen_room(defs, {"type": type}), Pens.rich_words(defs)])
	if "smoking" in d.get("station_tags", []):
		bits.append("Smokes meat and fish, any season: keeps longer than dried")
	var e: Dictionary = d.get("effects", NONE)
	if e.has("craft_levels") or e.has("craft_pace"):
		var sk := PackedStringArray()
		for s in d.get("serves", []):
			sk.append(String(defs.get_def("skills", s).label).to_lower())
		bits.append("%s beside it: better work (as %d levels more) and %d%% faster" % [_cap(", ".join(sk)) if not sk.is_empty() else "Crafts", int(e.get("craft_levels", 0.0)), roundi((float(e.get("craft_pace", 1.0)) - 1.0) * 100.0)])
	if e.has("works"):   # 0.57 (playtest: "I have no idea how to use it"): what the quarry works is for, and how
		var gathers := PackedStringArray()
		for pid in defs.listed("processes"):
			var p: Dictionary = defs.get_def("processes", pid)
			if String(p.get("kind", "")) == "gather" and String(p.get("requires", NONE).get("terrain_tag", "")) in d.get("works_on", []):
				gathers.append(String(p.label).to_lower())
		bits.append("Raised on or beside rock, an ore outcrop, rubble, or a pit. It does no work itself: anyone who lives here and works the rock (%s) anywhere gets %d%% more from each round while it stands on the stone. Go to rock or an ore outcrop and choose the work in Do as before" % [
				", ".join(gathers) if not gathers.is_empty() else "quarrying", roundi((float(e.works) - 1.0) * 100.0)])
	if e.has("market"):   # 0.57: the stall's word too
		bits.append("Anyone trading with someone who lives here gets a better price, %d%% off what they'd ask" % roundi(float(e.market) * 100.0))
	if e.has("recovery"):
		bits.append("The sick and hurt lying in it mend %s as fast; a healer here can treat a case later" % _times(float(e.recovery)))
	if e.has("sight"):
		var wh := int(e.get("warn_hours", TOWER_LEAD_HOURS))   # 0.72: the stone one sees further, and sooner
		bits.append("The household at home sees trouble %d tiles off, a band %s out; safer for it" % [int(e.sight), "a day" if wh == 24 else "%d hours" % wh])
	var drill: String = Lazy.l("res://sim/systems/training.gd").purpose(defs, type)   # 0.52: a training yard, the butts
	if drill != "":
		bits.append(_cap(drill))
	return ". ".join(bits) + ("." if not bits.is_empty() else "")


## "barley, turnips and their seed" for the items carrying `tags` (short), or "food".
static func only_words(defs, tags: Array) -> String:
	if tags.is_empty():
		return ""
	if "food" in tags and tags.size() == 1:
		return "food"
	var foods := PackedStringArray()
	var seeds := 0
	var others := PackedStringArray()
	for id in defs.listed("items"):
		var d: Dictionary = defs.get_def("items", id)
		if not d.get("tags", []).any(func(t): return t in tags):
			continue
		if float(d.get("properties", NONE).get("nutrition", 0.0)) > 0.0:
			foods.append(String(d.label).to_lower())
		elif "seed" in d.get("tags", []):
			seeds += 1
		else:
			others.append(String(d.label).to_lower())
	var parts := foods.duplicate()
	parts.append_array(others)
	if seeds > 0:
		parts.append("their seed")   # 0.93: "barley, turnips, and their seed"
	return Words.and_list(parts)


## The state of one building, a line: "Granary: 3 of 12 kinds (barley, turnips and their seed only)."
static func state_words(world, defs, s: Dictionary) -> String:
	var d: Dictionary = defs.get_def("structures", s.type)
	var label := String(d.label)
	if s.has("storage") and d.has("storage") and not d.get("effects", NONE).has("recovery"):   # (0.58: the infirmary says who lies there first)
		var only := only_words(defs, d.storage.get("only_tags", []))
		var units := 0
		for st in s.storage:
			units += int(st.qty)
		var kw := keeps_words(defs, String(s.type))   # 0.58
		var what: String = (only + (", and " + kw if kw != "" else "")) if only != "" else kw
		return "%s: %d of %d kinds, %d things%s." % [label, s.storage.size(), int(d.storage.slots), units, (" (" + what + " only)") if what != "" else ""]
	var e: Dictionary = d.get("effects", NONE)
	if e.has("recovery"):
		var lying := PackedStringArray()
		for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
			if o.kind == "person" and o.alive and o.pos != null and _rect(defs, s).has_point(o.pos):
				lying.append("you" if o.id == world.pc else o.name)
		var fire := ""
		if d.has("burns"):
			fire = " The hearth is lit (%d h)." % int(float(s.get("fuel", 0.0)) / float(d.burns.fuel_per_hour)) if float(s.get("fuel", 0.0)) > 0.0 else " The hearth is cold: lit when someone is laid up."
		var shelf := ""
		if s.has("storage") and d.has("storage"):   # 0.58: its shelves
			shelf = " Its shelves: %d of %d kinds." % [s.storage.size(), int(d.storage.slots)]
		return "%s: %s.%s%s" % [label, ("lying here: " + ", ".join(lying)) if not lying.is_empty() else "nobody laid up here", fire, shelf]
	if e.has("sight"):
		return "%s: keeping watch %d tiles out." % [label, int(e.sight)]
	if e.has("works"):   # 0.83.3: a quarry raised off the stone gives nothing
		return ("%s: at its stone, working it." % label) if works_ground(world, defs, s) else ("%s: no stone or pit under it or beside it, so it gives nothing. Dig the ground out next to it and it will." % label)
	if e.has("craft_levels"):
		return "%s: for crafts made beside it." % label
	if "smoking" in d.get("station_tags", []):
		return "%s: smoke meat and fish beside it (Craft)." % label
	if d.has("bridge"):   # 0.44: how much of its span stands
		var span_id := int(s.get("span", -1))
		var standing: int = world.structures.filter(func(o): return int(o.get("span", -2)) == span_id).size() if span_id >= 0 else 1
		var left: int = Lazy.l("res://sim/systems/bridges.gd").sections_left(world, span_id).size() if span_id >= 0 else 0
		return ("%s: %d of %d sections standing." % [label, standing, standing + left]) if left > 0 else ("%s: it stands, %d section%s, bank to bank." % [label, standing, "" if standing == 1 else "s"])
	return label + "."


static func _times(x: float) -> String:
	if absf(x - 2.0) < 0.05:
		return "twice"
	if absf(x - roundf(x)) < 0.05:
		return "%d times" % roundi(x)
	return "%.1f times" % x


static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s
