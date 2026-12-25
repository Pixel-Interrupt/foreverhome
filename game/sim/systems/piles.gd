extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.72: piles tidied away (playtest: "As a chore, visitors should tidy piles of stuff left around
## the homestead").
##
## A loose pile (Commands.loose_kind: things put down, half a building taken apart, what a fallen
## building or a dead raider left) that has lain at a place for GRACE_HOURS is carried into that
## place's stores, each thing where the household keeps it (Places.store_for), by:
##  - its visitors: someone in peace (Hospitality.guest_of) staying a while at a place they don't
##    live in: a trader at a stop on the round, a friend calling on the player once they have met,
##    a passer-by. A guest's chore: they deliver to the place's stores, never their own pack's
##    keeping (what they pick up is held as `ai.haul` and the next thing they choose that isn't
##    the carrying sets it down in the stores at once: `set_down`), never kept for them (Theft's
##    `kept`), and the household thinks a little the better of them for it (`REGARD` each load,
##    to `DAY_CAP` a day a visitor);
##  - the household itself, a small chore (just above a life's aim), more pressing the longer it
##    lies (`household_score`: a week on, before most wants).
## Everyone's rule, the player's too (parity), through Commands: `tidy_pile {structure}` beside a
## pile (what you can carry of what the place's stores have room for, into your pack as a haul)
## and `haul_in {structure}` beside one of that place's stores (the haul into it). Villagers walk
## the same two steps in the bubble (AI goal `tidy_piles`).
## Tiers: the bubble walks; the hourly tier moves `HOUR_LOADS` loads straight in for a member who
## takes the chore, and for a trader staying at a stop by day (`visitor_hour`); at the night's turn a
## household with nobody nearer than tier 3 (Sim._beds_day), and each household's day while the
## years pass (Chronicle._settlement_day), sweeps `SWEEP_LOADS` loads a member. A move between
## stacks, never the ledger's.
## A pile touching a building plan is left (a plan builds from what's beside it), and so is one
## without a place (out in the wilds: nobody's to tidy). `laid` on the pile (World.add_structure)
## is when it was put down; a pile from before it was stamped has lain long enough.
## State: `ai.haul` {p: place, items: {item: qty}} while carrying, `ai.tidied` {d: day, n: regard
## given today} on a visitor: whole numbers and words, no format change.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")

const GOAL := "tidy_piles"
const GRACE_HOURS := 12        # a pile lies this long before anyone tidies it (the player may mean to come back for it)
const VISITOR_SCORE := 0.22    # a guest's chore: above a staying trader's idling (0.06) and a life's aim, below the household wants (0.27+)
const HOUSEHOLD_SCORE := 0.21  # the household's: a small chore, above a life's aim (0.2) and laying paths (0.18), below every want...
const HOUSEHOLD_PER_DAY := 0.02   # ...rising this much a day the pile lies past its grace...
const HOUSEHOLD_MOST := 0.31      # ...to this: a pile lying a week is seen to before most wants, never before putting their own pack away (0.32)
const DELIVER_SCORE := 0.5     # carrying it in once picked up: above the day's chores, below a pressing need
const HOUR_LOADS := 2          # an hour away from the player: this many of a carrier's loads
const SWEEP_LOADS := 4         # a day's sweep: this many loads a member
const REGARD := 1.0            # each member of the household thinks this much better of a visitor, a load
const DAY_CAP := 3.0           # ...to this much a day a visitor

const NONE := {}


# --- which piles ---------------------------------------------------------------------------

static var _loose_gen := -1
static var _loose_world := -1
static var _loose: Array = []
static var _places := {}   # pile id -> its place, kept with `_loose` (a pile never moves)

## Every loose pile on the map (not hemp in the water), in the world's order; kept while the
## structures are the same list (World.structures_gen).
static func loose(world, defs) -> Array:
	if _loose_gen == int(world.structures_gen) and _loose_world == world.get_instance_id():
		return _loose
	var out := []
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if bool(d.get("loose", false)) and not bool(d.get("soak", false)) and s.has("storage"):
			out.append(s)
	_loose = out
	_loose_gen = int(world.structures_gen)
	_loose_world = world.get_instance_id()
	_places = {}
	return out


## The map place a pile lies in or on the outskirts of ("" in the wilds).
static func place_of(world, s: Dictionary) -> String:
	if _loose_gen == int(world.structures_gen) and _loose_world == world.get_instance_id():
		var got = _places.get(int(s.id))
		if got == null:
			got = Lazy.l("res://sim/systems/hospitality.gd").place_of(world, s)
			_places[int(s.id)] = got
		return got
	return Lazy.l("res://sim/systems/hospitality.gd").place_of(world, s)


## Whether a pile has lain long enough and isn't kept for a building plan beside it.
static func left_lying(world, defs, s: Dictionary) -> bool:
	if s.storage.is_empty() or world.time - int(s.get("laid", 0)) < GRACE_HOURS * Clock.HOUR:
		return false
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	for pl in world.plans:
		if Places.touches(defs, pl, at):
			return false
	return true


## Whether any of a pile has somewhere to go in `place`'s stores.
static func has_room(world, defs, place: String, s: Dictionary) -> bool:
	var area := Places.area(world, place)
	for st in s.storage:
		if Places.store_for(world, defs, null, area, String(st.item)) != null:
			return true
	return false


## The piles at `place` that want tidying, nearest `from` first (ties by id).
static func at_place(world, defs, place: String, from = null) -> Array:
	var out := []
	if place == "" or not world.place_ids.has(place):
		return out
	for s in loose(world, defs):
		if place_of(world, s) == place and left_lying(world, defs, s) and has_room(world, defs, place, s):
			out.append(s)
	if from is Vector2i:
		var f: Vector2i = from
		out.sort_custom(func(a, b):
			var da := maxi(absi(int(a.pos[0]) - f.x), absi(int(a.pos[1]) - f.y))
			var db := maxi(absi(int(b.pos[0]) - f.x), absi(int(b.pos[1]) - f.y))
			return da < db or (da == db and int(a.id) < int(b.id)))
	return out


# --- who tidies ------------------------------------------------------------------------------

## The place `e` is a visitor at now, staying a while ("" if none): a trader staying at a stop,
## a friend calling on the player once they have met, a passer-by; in peace, and not living there.
static func visiting(world, e) -> String:
	if e == null or e.kind != "person" or not e.alive or e.pos == null or e.id == world.pc:
		return ""
	var p := ""
	var tr = e.ai.get("trader")
	if tr is Dictionary:
		if String(tr.get("stage", "")) != "staying" or world.time >= int(tr.get("until", 0)):
			return ""
		var stops: Array = tr.get("stops", [])
		var at := int(tr.get("at", -1))
		if at < 0 or at >= stops.size():
			return ""
		p = String(stops[at])
	elif e.ai.get("calling") is Dictionary:
		if not bool(e.ai.calling.get("met", false)) or world.time > int(e.ai.calling.get("until", 0)):
			return ""
		var pc = world.pc_entity()
		p = Places.home_id(world, pc) if pc != null else ""
	elif e.ai.get("visit") is Array and e.ai.visit.size() >= 4:
		var v: Array = e.ai.visit
		p = String(world.map.place_at(Vector2i(int(v[0]) + int(v[2]) / 2, int(v[1]) + int(v[3]) / 2)).get("id", ""))
	if p == "" or not world.place_ids.has(p) or not Lazy.l("res://sim/systems/hospitality.gd").guest_of(world, e, p):
		return ""
	return p


## The place whose piles `e` would tidy: where they are visiting, else their own home (a map
## place, not a band's camp). "" for the player (theirs is by hand) and for anyone else.
static func tidies_at(world, e) -> String:
	if e == null or e.id == world.pc:
		return ""
	var v := visiting(world, e)
	if v != "":
		return v
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return ""
	return home


# --- the AI's chore ------------------------------------------------------------------------------

## The chore for `e` now, or {}: carrying in what they picked up (any hour), else the nearest
## pile at the place they tidy at that nobody else is on (by day): {deliver} or {pile, place,
## claim}, with its `score`.
static func job(world, defs, e) -> Dictionary:
	if e.id == world.pc or e.in_break or e.pos == null or not e.combat.is_empty():
		return NONE
	if e.ai.get("haul") is Dictionary:
		return {"deliver": true, "place": String(e.ai.haul.get("p", "")), "score": DELIVER_SCORE}
	if Clock.daylight(world.time, defs.config.calendar) <= 0.0 or loose(world, defs).is_empty():
		return NONE
	var place := tidies_at(world, e)
	if place == "":
		return NONE
	var piles := at_place(world, defs, place, e.pos)
	if piles.is_empty():
		return NONE
	var board: Dictionary = Lazy.l("res://sim/systems/claims.gd").board(world, defs, e)
	for s in piles:
		var k := "pile:%d" % int(s.id)
		if int(board.keys.get(k, 0)) > 0:
			continue   # (one pair of hands a pile: the next takes the next)
		if _can_take_any(world, defs, e, place, s):
			return {"pile": int(s.id), "place": place, "claim": k, "score": VISITOR_SCORE if visiting(world, e) != "" else household_score(world, s)}
	return NONE


## The household's score for a pile: a small chore at first, more pressing the longer it lies.
static func household_score(world, s: Dictionary) -> float:
	var days := float(world.time - int(s.get("laid", 0)) - GRACE_HOURS * Clock.HOUR) / float(Clock.DAY)
	return minf(HOUSEHOLD_MOST, HOUSEHOLD_SCORE + HOUSEHOLD_PER_DAY * maxf(0.0, days))


static func _can_take_any(world, defs, e, place: String, s: Dictionary) -> bool:
	var area := Places.area(world, place)
	for st in s.storage:
		if Inventory.room_for(defs, e, String(st.item)) > 0 and Places.store_for(world, defs, null, area, String(st.item)) != null:
			return true
	return false


## The bubble: to the pile and pick it up (`tidy_pile`), then to the store each thing goes in
## and put it in (`haul_in`), through Commands as anyone's.
static func act(world, defs, e, j: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if e.ai.get("haul") is Dictionary:
		var to = deliver_to(world, defs, e)
		if to == null:
			set_down(world, defs, e)
			return
		if not Places.touches(defs, to, e.pos):
			var by := Places.beside(world, defs, to, e.pos)
			if by.x < 0 or not AI._walk(world, defs, e, by):
				set_down(world, defs, e)
			return
		if AI._do(world, defs, e, {"type": "haul_in", "structure": int(to.id)}) != "":
			set_down(world, defs, e)
		return
	var s = _structure(world, int(j.get("pile", -1)))
	if s == null or not left_lying(world, defs, s):
		AI._bench(world, e, GOAL)
		return
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	if maxi(absi(at.x - e.pos.x), absi(at.y - e.pos.y)) > 1:
		var by := Places.free_beside(world, Rect2i(at, Vector2i.ONE), e.pos)
		if by.x < 0 or not AI._walk(world, defs, e, by):
			AI._bench(world, e, GOAL)
		return
	if AI._do(world, defs, e, {"type": "tidy_pile", "structure": int(s.id)}) != "":
		AI._bench(world, e, GOAL)


## The hourly tier: an hour's carrying at the job's place, straight into its stores.
static func act_away(world, defs, e, j: Dictionary) -> void:
	if e.ai.get("haul") is Dictionary:
		set_down(world, defs, e)
		return
	hour_away(world, defs, e, String(j.get("place", "")))


## The store the first thing `e` carries for the haul goes in, or null.
static func deliver_to(world, defs, e):
	var h = e.ai.get("haul")
	if not h is Dictionary:
		return null
	var area := Places.area(world, String(h.get("p", "")))
	if area.size == Vector2i.ZERO:
		return null
	var items: Array = h.get("items", NONE).keys()
	items.sort()
	for item in items:
		if Inventory.count(e.inventory, String(item)) <= 0:
			continue
		var s = Places.store_for(world, defs, null, area, String(item))
		if s != null:
			return s
	return null


static func _structure(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


# --- the commands (everyone's) ---------------------------------------------------------------

## Why `e` can't take up pile `s` for its place's stores ("" if they can).
static func pick_up_refusal(world, defs, e, s) -> String:
	if s == null or not s.has("storage") or not bool(defs.get_def("structures", s.type).get("loose", false)) or bool(defs.get_def("structures", s.type).get("soak", false)):
		return "There's no pile there."
	if e.pos == null or maxi(absi(int(s.pos[0]) - e.pos.x), absi(int(s.pos[1]) - e.pos.y)) > 1:
		return "Go beside the pile first."
	if s.storage.is_empty():
		return "There's nothing left in it."
	var place := place_of(world, s)
	if place == "" or not world.place_ids.has(place):
		return "Nobody lives near enough for it to be tidied into their stores: pick it up if you want it."
	var h = e.ai.get("haul")
	if h is Dictionary and String(h.get("p", "")) != place:
		return "Carry in what you have for %s first." % Places.label(world, String(h.get("p", "")))
	if not has_room(world, defs, place, s):
		return "The stores at %s have no room for any of it." % Places.label(world, place)
	return ""


## Command `tidy_pile {structure}`: what `e` can carry of the pile, of what the place's stores have
## room for, into their pack as a haul for those stores.
static func pick_up(world, defs, e, s) -> String:
	var why := pick_up_refusal(world, defs, e, s)
	if why != "":
		return why
	var place := place_of(world, s)
	var area := Places.area(world, place)
	var h: Dictionary = e.ai.get("haul", {"p": place, "items": {}}).duplicate(true)
	var items: Dictionary = h.items
	var got := 0
	for st in s.storage.duplicate():
		var item := String(st.item)
		if Places.store_for(world, defs, null, area, item) == null:
			continue
		var n := mini(int(st.qty), Inventory.room_for(defs, e, item))
		if n <= 0:
			continue
		var moved := Inventory.move(s.storage, e.inventory, item, n)
		if int(moved.qty) > 0:
			items[item] = int(items.get(item, 0)) + int(moved.qty)
			got += int(moved.qty)
	if got <= 0:
		return "%s can't carry any more." % e.name
	h["items"] = items
	e.ai["haul"] = h
	Lazy.l("res://sim/core/commands.gd").clear_empty_piles(world, defs)
	return ""


## Why `e` can't put their haul into store `s` ("" if they can).
static func put_in_refusal(world, defs, e, s) -> String:
	var h = e.ai.get("haul")
	if not h is Dictionary:
		return "You aren't carrying anything from a pile."
	if s == null or not s.has("storage") or not Places.is_store(defs, s):
		return "That isn't a store."
	if e.pos == null or not Places.touches(defs, s, e.pos):
		return "Go beside the store first."
	var place := String(h.get("p", ""))
	if not Places.area(world, place).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) and Lazy.l("res://sim/systems/hospitality.gd").place_of(world, s) != place:
		return "That isn't one of the stores at %s." % Places.label(world, place)
	for item in h.get("items", NONE):
		if Inventory.count(e.inventory, String(item)) > 0 and Places.room_for(defs, s, String(item)):
			return ""
	return "Nothing you carry from the pile goes in here."


## Command `haul_in {structure}`: what of the haul store `s` takes goes into it (the household's,
## not kept for whoever carried it); the rest is still to carry in.
static func put_in(world, defs, e, s) -> String:
	var why := put_in_refusal(world, defs, e, s)
	if why != "":
		return why
	var h: Dictionary = e.ai.haul
	var items: Dictionary = h.get("items", NONE).duplicate()
	var n := 0
	var keys: Array = items.keys()
	keys.sort()
	for item in keys:
		var want := mini(int(items[item]), Inventory.count(e.inventory, String(item)))
		if want <= 0:
			items.erase(item)
			continue
		if not Places.room_for(defs, s, String(item)):
			continue
		var moved := Inventory.move(e.inventory, s.storage, String(item), want)
		n += int(moved.qty)
		if int(items[item]) - int(moved.qty) <= 0:
			items.erase(item)
		else:
			items[item] = int(items[item]) - int(moved.qty)
	var place := String(h.get("p", ""))
	if items.is_empty():
		e.ai.erase("haul")
	else:
		h["items"] = items
	_done(world, defs, e, place, n)
	return ""


## What `e` picked up for a place's stores goes into them at once (anything else they turn to
## first, a move into the hours, death): each thing where it belongs, the rest in a pile where
## they stand, so a visitor never walks off with a place's things. The haul's mark goes.
static func set_down(world, defs, e) -> void:
	var h = e.ai.get("haul")
	if not h is Dictionary:
		return
	e.ai.erase("haul")
	var place := String(h.get("p", ""))
	var area := Places.area(world, place)
	var n := 0
	var left := {}
	var items: Dictionary = h.get("items", NONE)
	var keys: Array = items.keys()
	keys.sort()
	for item in keys:
		var want := mini(int(items[item]), Inventory.count(e.inventory, String(item)))
		if want <= 0:
			continue
		var put := Places.put_away_from(world, defs, null, area, e.inventory, String(item), want) if area.size != Vector2i.ZERO else 0
		n += put
		if want - put > 0:
			left[item] = want - put
	if not left.is_empty() and e.pos != null:
		var Commands = Lazy.l("res://sim/core/commands.gd")
		var pile = Commands.pile_at(world, defs, e.pos)
		if pile == null and Commands.loose_kind(defs) != "" and world.structure_at(e.pos) == null:
			pile = world.add_structure(defs, Commands.loose_kind(defs), e.pos)
		if pile != null:
			for item in left:
				Inventory.move(e.inventory, pile.storage, String(item), int(left[item]))
	_done(world, defs, e, place, n)


# --- away from the player ----------------------------------------------------------------------

## The hourly tier: `HOUR_LOADS` of `e`'s loads from the piles at `place` straight into its stores.
## True if anything moved.
static func hour_away(world, defs, e, place: String) -> bool:
	var n := carry_in(world, defs, place, Inventory.carry_limit(defs, e) * HOUR_LOADS)
	_done(world, defs, e, place, n)
	return n > 0


## A trader staying at a stop away from the player (Tiers.step, before their round's hour): an
## hour of the guest's chore by day, while there are piles to tidy.
static func visitor_hour(world, defs, e) -> void:
	if e.action != null and String(e.action.get("type", "")) == "sleep":
		return
	if Clock.daylight(world.time, defs.config.calendar) <= 0.0 or loose(world, defs).is_empty():
		return
	var place := visiting(world, e)
	if place != "":
		hour_away(world, defs, e, place)


## A household's day (tier 3 at the night's turn, the day step): `SWEEP_LOADS` loads a member
## from the piles at its place into its stores. How many things moved.
static func sweep(world, defs, place: String, members: Array) -> int:
	if loose(world, defs).is_empty():
		return 0
	var kg := 0.0
	var by := []
	for m in members:
		if m.alive and m.kind == "person" and m.id != world.pc:
			kg += Inventory.carry_limit(defs, m) * SWEEP_LOADS
			if by.is_empty():
				by.append(m.id)
	var n := carry_in(world, defs, place, kg)
	if n > 0 and not by.is_empty():
		world.record("tidied", by, {"place": place, "n": n, "guest": 0, "day": 1})
	return n


## Up to `kg` of what lies in the piles at `place` moved into its stores, nearest the middle
## first, each thing where it belongs. How many things moved. (Weightless things count nothing.)
static func carry_in(world, defs, place: String, kg: float) -> int:
	if kg <= 0.0 or place == "":
		return 0
	var area := Places.area(world, place)
	var piles := at_place(world, defs, place, area.get_center())
	var n := 0
	for s in piles:
		for st in s.storage.duplicate():
			if kg <= 0.0:
				break
			var item := String(st.item)
			var to = Places.store_for(world, defs, null, area, item)
			if to == null:
				continue
			var w := float(defs.get_def("items", item).get("weight", 0.0))
			var most := int(st.qty) if w <= 0.0 else mini(int(st.qty), int(floor(kg / w + 1e-9)))
			if most <= 0:
				continue
			var moved := Inventory.move(s.storage, to.storage, item, most)
			n += int(moved.qty)
			kg -= w * int(moved.qty)
	if n > 0:
		Lazy.l("res://sim/core/commands.gd").clear_empty_piles(world, defs)
	return n


# --- the household's thanks ----------------------------------------------------------------------

## `n` things carried in at `place` by `e`: the event, and a visitor's thanks (capped a day).
static func _done(world, defs, e, place: String, n: int) -> void:
	if n <= 0 or place == "":
		return
	var guest: bool = Places.home_id(world, e) != place
	var given := 0.0
	if guest:
		var day := Clock.day(world.time)
		var t: Dictionary = e.ai.get("tidied", NONE)
		var had := float(t.get("n", 0)) if int(t.get("d", -1)) == day else 0.0
		given = minf(REGARD, DAY_CAP - had)
		if given > 0.0:
			for m in Places.members(world, place):
				if m.alive and m.id != e.id:
					Social.shift(world, m.id, e.id, given)
			e.ai["tidied"] = {"d": day, "n": roundi(had + given)}
	world.record("tidied", [e.id], {"place": place, "n": n, "guest": 1 if guest else 0, "thanked": 1 if given > 0.0 else 0})


# --- words ------------------------------------------------------------------------------------------

## What `e` carries for a haul, in words ("3 poles and 2 stone"), "" for none.
static func haul_words(defs, e) -> String:
	var h = e.ai.get("haul")
	if not h is Dictionary:
		return ""
	var bits := PackedStringArray()
	var items: Dictionary = h.get("items", NONE)
	var keys: Array = items.keys()
	keys.sort()
	for item in keys:
		var n := mini(int(items[item]), Inventory.count(e.inventory, String(item)))
		if n > 0:
			bits.append("%d %s" % [n, defs.item_words(String(item), n)])
	if bits.size() <= 1:
		return "".join(bits)
	return Words.and_list(bits)


# --- 0.96: piles weather -------------------------------------------------------------------

## 0.96 (the designer: "items not made of iron or stone left in piles on the ground slowly
## deteriorate: a couple of seasons, not years"): once a day (each Wilding.day caller, after it),
## everything in a loose pile that is neither iron nor stone, nor food (food rots by Spoilage, faster
## out of doors), loses a share: each one has a 1 in WEATHER_DAYS chance a day of being gone (a lone
## thing lasts about a season; a heap is mostly gone in two). The share is a stack's qty / WEATHER_DAYS,
## its whole part lost and its fraction by a hash of the world seed, the pile, the item, and the day
## (Wilding.roll: never `world.rng`, so nothing else's draws move). Iron or stone: the item is (DURABLE)
## or is made from them (a recipe whose inputs hold one: an iron axe, a stone pickaxe, an idol).
## A pile lies WEATHER_GRACE_DAYS before it starts (`laid`; one from before the stamp has lain long).
## A pile emptied this way goes (Commands.clear_empty_piles). No state: a reload goes on the same.
## Cost: the loose piles (a cached list) once a day, a few lookups a stack.
const WEATHER_DAYS := 15.0
const DURABLE := ["stone", "iron", "iron_ore", "coin", "salt"]
const WEATHER_SALT := 96
const WEATHER_GRACE_DAYS := 2   # a pile put down lies this long before anything in it weathers

static var _keeps_defs = null
static var _keeps := {}

## Whether an item lasts out in the weather (iron or stone, or made of them; or food, which rots instead).
static func keeps(defs, item: String) -> bool:
	if not is_same(defs, _keeps_defs):
		_keeps_defs = defs
		_keeps = {}
		for id in DURABLE:
			_keeps[id] = true
		for pid in defs.ids("processes"):
			var pd: Dictionary = defs.get_def("processes", pid)
			if not pd.get("inputs", []).any(func(i): return String(i.get("item", "")) in ["iron", "stone"]):
				continue
			for o in pd.get("outputs", []):
				var it := String(o.get("item", ""))
				if it != "" and not defs.get_def("items", it).has("spoilage"):
					_keeps[it] = true
	if _keeps.has(item):
		return true
	return defs.get_def("items", item).has("spoilage")


static func weather(world, defs) -> void:
	var piles := loose(world, defs)
	if piles.is_empty():
		return
	var WildingS = Lazy.l("res://sim/systems/wilding.gd")
	var today := Clock.day(world.time)
	var emptied := false
	for s in piles:
		if world.time - int(s.get("laid", 0)) < WEATHER_GRACE_DAYS * Clock.DAY:
			continue   # just put down (a cart dropped for a fight, things set by to come back for)
		var st: Array = s.storage
		var i := st.size() - 1
		while i >= 0:
			var k: Dictionary = st[i]
			var item := String(k.item)
			if not keeps(defs, item):
				var share := float(k.qty) / WEATHER_DAYS
				var lost := int(share)
				if WildingS.roll(world, int(s.id) * 131 + item.hash() % 977, today, WEATHER_SALT) < share - float(lost):
					lost += 1
				lost = mini(lost, int(k.qty))
				if lost > 0:
					k.qty = int(k.qty) - lost
					world.ledger_change(item, -lost)
					if int(k.qty) <= 0:
						st.remove_at(i)
			i -= 1
		if st.is_empty():
			emptied = true
	if emptied:
		Lazy.l("res://sim/core/commands.gd").clear_empty_piles(world, defs)
