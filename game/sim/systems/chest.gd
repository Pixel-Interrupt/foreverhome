extends RefCounted
## Personal chests (0.99, ask `personal_chest`; the designer, 2026-12-21: "Personal chests: made of
## poles, hold about 6 kinds of item, and are kept inside huts, storerooms, and so on; only the
## maker can open one, so good things (a fine wool cloak for winter) stay put and villagers don't use
## them. Villagers make them too. A thief may break one open or carry off the whole chest (heavy).")
##
## A chest is a structure (data `"chest": true`, data/structures/chest.json) with storage and an
## `owner` (an entity id, a whole number, carried by the codec). It stands on one tile inside a
## dwelling or a roofed store (`spot_refusal`), and it is never anyone's store: `Places.is_store`
## leaves it out, so the household's eating, put-away, fetching, building, trading, raids, vermin and
## the Pack's store tab never see it (the nest's precedent, 0.38). World.index_structures keeps it
## out of `structure_at` (so the hut's roof is still the roof over its tile) and lists it in
## `_chest_at` instead.
##
##  - **Opening**: only its holder (`holder`: the owner while they live; then the first living member
##    of the household of the dwelling it stands in; else nobody's, open to all) stores and takes,
##    with `at` (Commands' store/take). Anyone else is refused in words, even with `steal`: a chest
##    is locked. `Theft.owner` names the holder's household for anyone else, so the graves, the
##    calligrapher's and the planner's "what's at hand" leave it alone too.
##  - **Breaking it open** (`force_chest {at, steal: true}`): `FORCE_MINUTES` of noisy work beside it
##    (action `force_chest`, ticked by Sim); then whatever of it fits the pack is taken. It is theft by
##    Theft's rules with the noise for the eyes: anyone of the household awake within `NOISE_WITHIN`
##    knows. Unseen, it is found short at the day's turn (Theft.day), as a store is.
##  - **Carrying it off** (`carry_chest {at, steal}`): at once, if the chest (the item `chest`) and
##    everything in it fit the pack: its contents go into the pack with it. Its holder needs no
##    `steal` (moving their own chest); anyone else does, and it is theft by Theft's rules (missed at
##    once: seen, or suspected when one of them was about). `set_chest` sets a carried chest down on
##    a chest's spot where you stand: it stands again, and it is yours.
##  - **Villagers** (`day`, at the day's turn, live and in the day step): someone with a dwelling at
##    home, a good thing (a graded piece of gear or clothing) or coin to keep, and three poles at
##    home makes one now and then (`MAKE_CHANCE`, a hash, no draw) on a free tile of the dwelling they
##    sleep in. An owner keeps their spare good pieces in it (AI._to_put_away leaves them in the pack;
##    `day` moves them in), and dresses from it as they wake (Clothes.wake). A villager with a hot
##    grudge against someone of their own village whose chest stands there carries it off if they
##    can, else breaks it open (`THIEF_CHANCE`); a carried chest is set down in their own dwelling
##    at the next day's turn. A dead owner's chest passes to their household (`chest_passed`).
##
## Ties and cost: Places.is_store, Commands' store/take, Theft's watchers, anger, `missing` and day,
## Doors' households, Building's placement and completion, Dismantle, Clothes.wake, the AI's
## put-away, Grudges' heat, the ledger. Cost: one pass over the structures a day (the chests), a hash
## a villager a day; `holder` reads one entity. No world.rng draws.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const ITEM := "chest"            # the chest carried (an item of the structure's id)
const FORCE_MINUTES := 30        # breaking one open
const NOISE_WITHIN := 10         # tiles: breaking one open is heard this far (a quiet theft: Theft.SEEN_WITHIN 6)
const MAKE_CHANCE := 20          # in 1000 a day: a villager who would keep something makes a chest
const THIEF_CHANCE := 30         # in 1000 a day: a hot grudge goes for the target's chest
const COIN_TO_KEEP := 10         # coin carried that makes a chest worth having
const SALT_MAKE := 9901
const SALT_THIEF := 9902
const FORCE := "force_chest"     # the action


static func is_chest(defs, s) -> bool:
	return s != null and s is Dictionary and s.has("type") and bool(defs.get_def("structures", String(s.type)).get("chest", false))


## The chest kind in the data ("" if none).
static func kind(defs) -> String:
	for id in defs.listed("structures"):
		if bool(defs.get_def("structures", id).get("chest", false)):
			return id
	return ""


static func owner_id(s: Dictionary) -> int:
	return int(s.get("owner", -1))


## Who may open it now: the owner while they live; else the first living member (by id) of the
## household whose dwelling it stands in; else -1 (nobody's: open to anyone).
static func holder(world, defs, s: Dictionary) -> int:
	var o = world.entities.get(owner_id(s))
	if o != null and (o.alive or Lazy.l("res://sim/systems/atlas.gd").is_stub(o)):   # (1.2, chest_kept_away: away on another land, still theirs)
		return int(o.id)
	var Doors = Lazy.l("res://sim/systems/doors.gd")
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var dw = world.dwelling_at(at)
	var hh: String = Doors.household(world, defs, dw) if dw != null else Lazy.l("res://sim/systems/hospitality.gd").place_of(world, s)
	if hh == "":
		return -1
	for m in Doors.members(world, hh):
		if m.alive and m.kind == "person":
			return int(m.id)
	return -1


static func may_open(world, defs, s: Dictionary, e) -> bool:
	var h := holder(world, defs, s)
	return h < 0 or h == int(e.id)


## The household a chest's theft wrongs: the holder's home, else the dwelling's household.
static func household(world, defs, s: Dictionary) -> String:
	var h = world.entities.get(holder(world, defs, s))
	if h != null:
		var hid: String = Places.home_id(world, h)
		if hid != "":
			return hid
	var dw = world.dwelling_at(Vector2i(int(s.pos[0]), int(s.pos[1])))
	return Lazy.l("res://sim/systems/doors.gd").household(world, defs, dw) if dw != null else ""


## "Bree's chest", "your chest", "an open chest".
static func whose_words(world, defs, s: Dictionary, e = null) -> String:
	var h := holder(world, defs, s)
	if h < 0:
		return "a chest nobody owns"
	if e != null and h == int(e.id):
		return "your chest"
	var o = world.entities.get(h)
	return "%s's chest" % (o.name if o != null else "someone")


static func by_id(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


## The chests touching `pos`: the one it is on first (1.5, underfoot_first), then those beside it in the
## world's order.
static func beside(world, defs, pos) -> Array:
	var out := []
	if pos == null:
		return out
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c = world._chest_at.get(pos + Vector2i(dx, dy))
			if c != null and not c in out:
				out.append(c)
	out.sort_custom(func(a, b): return int(a.id) < int(b.id))
	return Places.underfoot_first(defs, out, pos)


## The chests `e` holds (and may open), in the world's order. A pass over the chests.
static func owned(world, defs, e) -> Array:
	var out := []
	if world._chest_at.is_empty():
		return out
	for s in world._chest_at.values():
		if holder(world, defs, s) == int(e.id) and not s in out:
			out.append(s)
	out.sort_custom(func(a, b): return int(a.id) < int(b.id))
	return out


# --- where one may stand ------------------------------------------------------------------------

## Why a chest can't stand at `pos` ("" if it can): inside a dwelling (not a tent) or a store with a
## roof, on open ground, with no chest or plan there already.
static func spot_refusal(world, defs, pos: Vector2i) -> String:
	if not world.map.in_bounds(pos) or not world.map.walkable(pos):
		return "A chest has to stand on open ground."
	if world._chest_at.has(pos):
		return "There's a chest there already."
	if Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, pos) != null and not _under_plan_ok(world, defs, pos):
		return "Something is being built there."
	if not indoors(world, defs, pos):
		return "A chest is kept indoors: inside a hut, a house, or a roofed store."
	return ""


## A plan covering the tile is only another chest's (the hut's own upgrade plan counts too: wait for it).
static func _under_plan_ok(_world, _defs, _pos: Vector2i) -> bool:
	return false


## Whether `pos` is inside a dwelling (not a tent: it is struck) or a roofed store.
static func indoors(world, defs, pos: Vector2i) -> bool:
	var dw = world.dwelling_at(pos)
	if dw != null and not defs.get_def("structures", String(dw.type)).has("tent"):
		return true
	var s = world.structure_at(pos)
	if s == null or not Places.is_store(defs, s):
		return false
	return float(defs.get_def("structures", String(s.type)).get("properties", {}).get("weatherproofing", 0.0)) > 0.0


## A free chest spot inside dwelling `dw` for its sleeper `e`: their bed's tile last (a chest at the
## foot of the bed), in reading order; (-1, -1) if none.
static func spot_in(world, defs, dw: Dictionary, e) -> Vector2i:
	var fp: Array = defs.get_def("structures", String(dw.type)).footprint
	var bed = e.bed if e != null else null
	var last := Vector2i(-1, -1)
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			var p := Vector2i(int(dw.pos[0]) + dx, int(dw.pos[1]) + dy)
			if spot_refusal(world, defs, p) != "":
				continue
			if bed != null and p == bed:
				last = p
				continue
			return p
	return last


# --- opening ------------------------------------------------------------------------------------

## Why `e` can't store into or take from chest `s` ("" if they can). (Beside it is Commands' check.)
static func open_refusal(world, defs, s: Dictionary, e) -> String:
	if may_open(world, defs, s, e):
		return ""
	return "Only %s can open it: %s. Breaking it open or carrying it off would be stealing." % [_holder_name(world, defs, s), whose_words(world, defs, s, e)]


static func _holder_name(world, defs, s: Dictionary) -> String:
	var o = world.entities.get(holder(world, defs, s))
	return o.name if o != null else "its owner"


# --- carrying -----------------------------------------------------------------------------------

## What the chest and everything in it weigh.
static func load_weight(defs, s: Dictionary) -> float:
	return float(defs.get_def("items", ITEM).get("weight", 0.0)) + Inventory.weight(defs, s.storage)


static func carry_refusal(world, defs, e, s, steal := false) -> String:
	if s == null or not is_chest(defs, s):
		return "There's no chest there."
	if e.pos == null or not Places.touches(defs, s, e.pos):
		return "Stand beside the chest first."
	if not defs.has("items", ITEM):
		return "A chest can't be carried."
	if not may_open(world, defs, s, e) and not steal:
		return "That's %s. Carrying it off would be stealing." % whose_words(world, defs, s, e)
	var room: float = Inventory.carry_limit(defs, e) - Inventory.weight(defs, e.inventory)
	var w := load_weight(defs, s)
	if w > room + 1e-6:
		return "Too heavy: the chest and what's in it weigh %s kg, and you can carry %s more." % [_kg(w), _kg(maxf(0.0, room))]
	return ""


static func _kg(x: float) -> String:
	return str(int(x)) if x == floorf(x) else "%.1f" % x


## Takes chest `s` up whole: its contents into the pack, then the chest itself as the item. A theft
## when it isn't theirs (missed at once). "" on success.
static func carry(world, defs, e, s, steal := false) -> String:
	var why := carry_refusal(world, defs, e, s, steal)
	if why != "":
		return why
	var mine := may_open(world, defs, s, e)
	var place := household(world, defs, s)
	var was := holder(world, defs, s)
	var items := _take_all(defs, s, e, true)
	Inventory.add(e.inventory, ITEM, 1)
	world.ledger_change(ITEM, 1)
	world.structures.erase(s)
	world.index_structures(defs)
	var data := {"owner": was, "items": items, "x": int(s.pos[0]), "y": int(s.pos[1])}
	if not mine:
		var stolen := items.duplicate()
		stolen[ITEM] = 1
		_stolen_whole(world, defs, e, s, place, stolen, was)
		data["stolen"] = true
	world.record("chest_carried", [e.id], data, not mine and e.id == world.pc)
	return ""


## Contents into `e`'s pack, whole stacks while they fit (`all`: every one, the caller has weighed
## it). Returns {item: qty} moved.
static func _take_all(defs, s: Dictionary, e, all := false) -> Dictionary:
	var moved := {}
	for st in s.storage.duplicate():
		var n := int(st.qty)
		if not all:
			n = mini(n, Inventory.room_for(defs, e, String(st.item)))
		if n <= 0:
			continue
		var got: Dictionary = Inventory.move(s.storage, e.inventory, String(st.item), n, int(st.get("q", 0)), Inventory.en_of(st), Inventory.plan_of(st))
		if int(got.qty) > 0:
			moved[String(st.item)] = int(moved.get(String(st.item), 0)) + int(got.qty)
	return moved


## A chest carried off that wasn't the thief's: seen, Theft's seen rule; unseen with one of them
## about, suspected at once (a chest is missed at once, as a boat is); else nobody knows who.
static func _stolen_whole(world, defs, thief, s: Dictionary, place: String, items: Dictionary, was: int) -> void:
	var Theft = Lazy.l("res://sim/systems/theft.gd")
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var w: Array = Theft.watchers(world, place, at, int(thief.id))
	if not (w[0] as Array).is_empty():
		Theft.stolen(world, defs, thief, s, place, items, Theft.SEEN_WITHIN, {"chest": was})
		return
	Lazy.l("res://sim/systems/covenant.gd").act(world, defs, thief, "steal", at)
	var suspected: bool = not (w[1] as Array).is_empty()
	if suspected:
		var by: float = Theft._anger(defs, items) * Theft.SUSPECT_SHARE
		for m in Lazy.l("res://sim/systems/raids.gd").members(world, place):
			if m.alive and m.id != thief.id:
				Lazy.l("res://sim/systems/social.gd").shift(world, m.id, thief.id, -by)
	world.record("theft", [thief.id], {"place": place, "items": items, "seen": false, "suspected": suspected, "chest": was})


static func set_refusal(world, defs, e) -> String:
	if Inventory.count(e.inventory, ITEM) < 1:
		return "You aren't carrying a chest."
	if e.pos == null:
		return "Not here."
	return spot_refusal(world, defs, e.pos)


## A carried chest set down where `e` stands: it stands again, and it is theirs.
static func set_down(world, defs, e) -> String:
	var why := set_refusal(world, defs, e)
	if why != "":
		return why
	var k := kind(defs)
	Inventory.take(e.inventory, ITEM, 1)
	world.ledger_change(ITEM, -1)
	var s: Dictionary = world.add_structure(defs, k, e.pos)
	s["owner"] = int(e.id)
	world.record("chest_set_down", [e.id], {"structure": int(s.id)})
	return ""


# --- breaking it open ---------------------------------------------------------------------------

static func force_refusal(world, defs, e, s, steal := false) -> String:
	if s == null or not is_chest(defs, s):
		return "There's no chest there."
	if e.pos == null or not Places.touches(defs, s, e.pos):
		return "Stand beside the chest first."
	if may_open(world, defs, s, e):
		return "It's yours to open: no need to break it."
	if not steal:
		return "That's %s. Breaking it open would be stealing." % whose_words(world, defs, s, e)
	if s.storage.is_empty():
		return "There's nothing in it."
	return ""


## Sets about breaking chest `s` open (FORCE_MINUTES beside it, then `forced`). "" on success.
static func force(world, defs, e, s, steal := false) -> String:
	var why := force_refusal(world, defs, e, s, steal)
	if why != "":
		return why
	e.action = {"type": FORCE, "at": int(s.id), "since": world.time, "until": world.time + FORCE_MINUTES * 60}
	return ""


## The action's tick (Sim._turn_rest): gone or left, it stops; at its end, the chest gives up.
static func force_tick(world, defs, e) -> void:
	var s = by_id(world, int(e.action.get("at", -1)))
	if s == null or e.pos == null or not Places.touches(defs, s, e.pos) or may_open(world, defs, s, e):
		e.action = null
		return
	if world.time < int(e.action.until):
		return
	e.action = null
	forced(world, defs, e, s)


static func force_progress(world, e) -> float:
	if e.action == null or String(e.action.get("type", "")) != FORCE:
		return -1.0
	return clampf(float(world.time - int(e.action.since)) / maxf(1.0, float(int(e.action.until) - int(e.action.since))), 0.0, 1.0)


## Chest `s` broken open by `e`: what fits their pack is theirs; a theft, heard within NOISE_WITHIN.
## Returns {item: qty} taken.
static func forced(world, defs, e, s: Dictionary) -> Dictionary:
	var place := household(world, defs, s)
	var was := holder(world, defs, s)
	var items := _take_all(defs, s, e)
	world.record("chest_forced", [e.id], {"owner": was, "items": items, "x": int(s.pos[0]), "y": int(s.pos[1])}, e.id == world.pc)
	if not items.is_empty():
		Lazy.l("res://sim/systems/theft.gd").stolen(world, defs, e, s, place, items, NOISE_WITHIN, {"chest": was})
	return items


# --- villagers ----------------------------------------------------------------------------------

static func _roll(world, e, salt: int) -> int:
	return absi(Lazy.l("res://sim/systems/aims.gd").mix(int(world.world_seed), int(e.id), Clock.day(world.time), salt)) % 1000


## A good thing: a piece of gear or clothing of a grade (good or fine).
static func good(defs, st: Dictionary) -> bool:
	if int(st.get("q", 0)) < 1:
		return false
	var d: Dictionary = defs.get_def("items", String(st.item))
	return d.has("weapon") or d.has("slot") or d.has("block") or "tool" in d.get("tags", [])


## The good things `e` carries and neither wears nor holds: [[item, grade, n], ...] (what is worn
## or held of an item is its best: those units come off the best grades first).
static func spare_goods(defs, e) -> Array:
	var on: Dictionary = {}
	var any := false
	for st in e.inventory:
		if good(defs, st):
			any = true
			break
	if not any:
		return []
	on = Lazy.l("res://sim/core/commands.gd").band_kept(defs, e)
	var by_item := {}
	for st in e.inventory:
		if good(defs, st):
			if not by_item.has(String(st.item)):
				by_item[String(st.item)] = []
			by_item[String(st.item)].append([int(st.get("q", 0)), int(st.qty)])
	var out := []
	for item in by_item:
		var rows: Array = by_item[item]
		rows.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
		var worn: int = int(on.get(item, 0))
		for r in rows:
			var n: int = int(r[1])
			var off := mini(worn, n)
			worn -= off
			n -= off
			if n > 0:
				out.append([String(item), int(r[0]), n])
	return out


## AI._to_put_away: of `qty` of an item about to go to the household's store, how many still go when
## `e` keeps their spare good things in a chest of their own (the rest stay for the chest).
static func keep_back(world, defs, e, item: String, qty: int) -> int:
	if world._chest_at.is_empty() or e.id == world.pc:
		return qty
	var any := false
	for st in e.inventory:
		if String(st.item) == item and good(defs, st):
			any = true
			break
	if not any or owned(world, defs, e).is_empty():
		return qty
	var spare := 0
	for r in spare_goods(defs, e):
		if String(r[0]) == item:
			spare += int(r[2])
	return maxi(0, qty - spare)


## Once a day (Sim._life_day, Chronicle.day): chests pass on, are made, filled, set down, and robbed.
static func day(world, defs) -> void:
	var k := kind(defs)
	if k == "" or not world.arena.is_empty():
		return
	var Night = Lazy.l("res://sim/systems/night.gd")
	for s in world._chest_at.values().duplicate():   # a dead owner's chest passes on
		if not Night.mine_s(world, s):
			continue
		var o = world.entities.get(owner_id(s))
		if o != null and (o.alive or Lazy.l("res://sim/systems/atlas.gd").is_stub(o)):
			continue   # (1.2, chest_kept_away: away on another land is not dead; the chest waits for them)
		var h := holder(world, defs, s)
		if h != owner_id(s):
			world.record("chest_passed", [h] if h >= 0 else [], {"from": owner_id(s), "structure": int(s.id)})
			s["owner"] = h
	for e in world.living_people():
		if e.id == world.pc or e.kind != "person" or not e.alive or not Night.mine(e) or not e.combat.is_empty() \
				or e.ai.has("undead") or e.ai.has("trader") or e.in_break:
			continue
		if Inventory.count(e.inventory, ITEM) > 0:
			_set_at_home(world, defs, e)
		var mine := owned(world, defs, e) if not world._chest_at.is_empty() else []
		if mine.is_empty():
			if _roll(world, e, SALT_MAKE) < MAKE_CHANCE:
				make(world, defs, e)
		else:
			_fill(world, defs, e, mine)
		if not world._chest_at.is_empty() and _roll(world, e, SALT_THIEF) < THIEF_CHANCE:
			_grudge_theft(world, defs, e)


## Why villager `e` wouldn't make a chest today ("" if they would): nothing worth keeping, no
## dwelling at home to keep it in, or no poles.
static func make_refusal(world, defs, e) -> String:
	var k := kind(defs)
	if k == "":
		return "no chests"
	if e.bed == null:
		return "no bed"
	var dw = world.dwelling_at(e.bed)
	if dw == null or defs.get_def("structures", String(dw.type)).has("tent"):
		return "no dwelling"
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return "no home"
	if spare_goods(defs, e).is_empty() and Inventory.count(e.inventory, "coin") < COIN_TO_KEEP:
		var worn := false
		for st in e.inventory:
			worn = worn or good(defs, st)
		if not worn:
			return "nothing to keep"
	for inp in defs.get_def("structures", k).build.inputs:
		if _have(world, defs, e, home, String(inp.item)) < int(inp.qty):
			return "no %s" % String(inp.item)
	if spot_in(world, defs, dw, e).x < 0:
		return "no room"
	return ""


static func _have(world, defs, e, home: Rect2i, item: String) -> int:
	var n := Inventory.count(e.inventory, item)
	for st in Places.stores(world, defs, home):
		n += Inventory.count(st.storage, item)
	return n


## Villager `e` makes a chest at once (off the map, as the day step's crafts are): its poles from the
## pack, then the stores at home, through the ledger; it stands in the dwelling they sleep in.
static func make(world, defs, e) -> String:
	var why := make_refusal(world, defs, e)
	if why != "":
		return why
	var k := kind(defs)
	var d: Dictionary = defs.get_def("structures", k)
	var home: Rect2i = Places.home_area(world, e)
	for inp in d.build.inputs:
		var left := int(inp.qty)
		var got: Dictionary = Inventory.take(e.inventory, String(inp.item), left)
		left -= int(got.qty)
		for st in Places.stores(world, defs, home):
			if left <= 0:
				break
			left -= int(Inventory.take(st.storage, String(inp.item), left).qty)
		world.ledger_change(String(inp.item), -int(inp.qty))
	var at := spot_in(world, defs, world.dwelling_at(e.bed), e)
	var s: Dictionary = world.add_structure(defs, k, at)
	s["owner"] = int(e.id)
	Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, String(d.build.get("skill", "")), float(d.build.labour_hours))
	world.record("chest_made", [e.id], {"structure": int(s.id)})
	_fill(world, defs, e, [s])
	return ""


## An owner's spare good things into their chest (the first with room), at the day's turn.
static func _fill(world, defs, e, chests: Array) -> void:
	var spares := spare_goods(defs, e)
	if spares.is_empty():
		return
	var at_home: bool = e.tier != 1 or (e.pos != null and Places.on_outskirts(world, Places.home_area(world, e), e.pos))
	if not at_home:
		return
	for r in spares:
		for c in chests:
			var slots: int = int(defs.get_def("structures", String(c.type)).storage.slots)
			if Inventory.count_grade(c.storage, String(r[0]), int(r[1])) == 0 and c.storage.size() >= slots:
				continue
			Inventory.move(e.inventory, c.storage, String(r[0]), int(r[2]), int(r[1]))
			break


## A carried chest set down in the dwelling `e` sleeps in, if there is room.
static func _set_at_home(world, defs, e) -> void:
	if e.bed == null:
		return
	var dw = world.dwelling_at(e.bed)
	if dw == null:
		return
	var at := spot_in(world, defs, dw, e)
	if at.x < 0:
		return
	Inventory.take(e.inventory, ITEM, 1)
	world.ledger_change(ITEM, -1)
	var s: Dictionary = world.add_structure(defs, kind(defs), at)
	s["owner"] = int(e.id)
	world.record("chest_set_down", [e.id], {"structure": int(s.id)})


## A villager with a hot grudge against someone of their own village goes for that one's chest:
## carried off if it fits their pack, else broken open. Off the map (the day's turn); the witnesses
## are Theft's (at night, mostly nobody: found short, or missed at once).
static func _grudge_theft(world, defs, e) -> void:
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	var act_at := float(Grudges._g(defs).act_at)
	var home := Places.home_id(world, e)
	if home == "":
		return
	for b in Grudges.held_by(world, e):
		if Grudges.heat(b) < act_at:
			break
		var t = world.entities.get(int(b.b))
		if t == null or not t.alive:
			continue
		for s in owned(world, defs, t):
			if Lazy.l("res://sim/systems/hospitality.gd").place_of(world, s) != home:
				continue
			var was_at = e.pos
			e.pos = Vector2i(int(s.pos[0]), int(s.pos[1]))   # (off the map: beside it for the deed)
			if carry_refusal(world, defs, e, s, true) == "":
				carry(world, defs, e, s, true)
			elif not s.storage.is_empty():
				forced(world, defs, e, s)
			e.pos = was_at
			return
