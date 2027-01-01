extends RefCounted
## Getting dressed (0.28, playtest: "if I gift or store things people should wear better
## clothes"). Someone wears the warmest thing they carry for each slot (Needs.worn). A
## gift is theirs at once, so it is worn at once. What is put in their household's store is
## put on when one of them is next at the store, or with the day's chores away from the
## player: whoever is worst off for that slot takes it, and what they had goes back.
##
## 0.79 (cheaper warmth; the designer chose: "villagers get dressed for the season once"): the AI
## goal `dress` (weighed in every think, a walk to the store and back) is gone. A villager dresses
## at a fixed moment instead: as they wake (`wake`, from Sleep.maybe_wake, both tiers; the day step
## on its own day), from every store at home, whenever something warmer is there. A season turns at
## midnight, so its first waking is the season's change. What they then wear is their seasonal
## outfit, `ai.outfit` [[item, grade], ...] (whole numbers and words). Armour for a fight, a band
## expected, a sally, a raid, a patrol or a levy goes on as before (`arm_up`), and dressing never
## undoes it: nothing is put on while `ai.armed_up` stands (better_in), and it stands while they are
## out with the band (`threatened`). When it is over and they are home (`stand_down`), the armour
## goes back and the outfit is put back on, from the stores at home if a piece was put away
## meanwhile. Clothes made for someone (Tailoring) are still put on as they are made. Not the
## player: they choose what they wear; their band follows these rules.

const Needs := preload("res://sim/systems/needs.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Lazy := preload("res://sim/core/lazy.gd")


static func _is_clothing(defs, item: String) -> bool:
	return "clothing" in defs.get_def("items", item).get("tags", [])


## The clothing in `store` that would be warmer for `e` than what they wear in its slot:
## [[item, the item it replaces or "", the grade of the one to take]], the biggest gain
## first. 0.30: a good or fine one is warmer, so the grade counts on both sides.
static func better_in(defs, e, store) -> Array:
	if store == null or not store.has("storage") or e.ai.has(Needs.ARMED):
		return []   # (0.68.1: not while armed for a fight: the armour stays on)
	# 0.46 (speed): nothing to weigh when the store holds no clothing with a slot (most stores,
	# most days): what they wear is only asked when there is something to weigh it against.
	var slotted := _slotted(defs)
	var any := false
	for st in store.storage:
		if slotted.has(st.item):
			any = true
			break
	if not any:
		return []
	var worn: Dictionary = Needs.worn(defs, e)
	var grades := {}   # Needs.worn_grades, from the `worn` already in hand
	for slot in worn:
		if slot == "":
			continue
		var best := 0
		for s in e.inventory:
			if s.item == worn[slot]:
				best = maxi(best, int(s.get("q", 0)))
		grades[slot] = best
	var by_slot := {}
	for st in store.storage:
		var item := String(st.item)
		var slot = slotted.get(item)
		if slot == null:
			continue   # not clothing, or clothing with no slot
		var has := String(worn.get(slot, ""))
		var q := int(st.get("q", 0))
		var gain: float = Needs._warmth(defs, item, q) - (Needs._warmth(defs, has, int(grades.get(slot, 0))) if has != "" else 0.0)
		if gain == 0.0 and has != "" and Lazy.l("res://sim/systems/wishes.gd").would_show(defs, e, item, has):
			gain = 0.001   # 1.6 (dye_for_esteem): as warm, and in colour
		if gain > 0.0 and gain > float(by_slot.get(slot, [0.0])[0]):
			by_slot[slot] = [gain, item, has, q]
	var out := []
	for slot in by_slot:
		out.append([by_slot[slot][1], by_slot[slot][2], by_slot[slot][0], by_slot[slot][3]])
	out.sort_custom(func(a, b): return a[2] > b[2] or (a[2] == b[2] and String(a[0]) < String(b[0])))
	return out.map(func(x): return [x[0], x[1], x[3]])


## 0.46: the clothing items with a slot (item -> its slot): fixed by the data.
static var _slotted_defs = null
static var _slotted_cache := {}

static func _slotted(defs) -> Dictionary:
	if _slotted_defs != defs:
		_slotted_cache = {}
		for id in defs.ids("items"):
			if _is_clothing(defs, id) and String(defs.get_def("items", id).get("slot", "")) != "":
				_slotted_cache[id] = String(defs.get_def("items", id).get("slot", ""))
		_slotted_defs = defs
	return _slotted_cache


## Puts on whatever in the store is warmer (one of each), and puts back what it replaces.
## The things move store to pack and back: nothing is made or lost. Returns what was put on.
static func dress(world, defs, e, store) -> Array:
	var put_on := []
	for pair in better_in(defs, e, store):
		var item := String(pair[0])
		var old := String(pair[1])
		# What comes off first (the plainest of it), then the one chosen goes on: the same
		# item in a better grade would otherwise be the one handed back.
		if old != "":
			# 0.99 (the designer's world: wool cloaks in the armoury once a hide cloak shed rain): only
			# into a store that takes it; else it stays in the pack, put away later where it belongs.
			if Inventory.count(e.inventory, old) > 0 and Inventory.count_grade(store.storage, item, int(pair[2])) > 0 \
					and Lazy.l("res://sim/systems/places.gd").room_for(defs, store, old):
				Inventory.move(e.inventory, store.storage, old, 1)
		var got: Dictionary = Inventory.move(store.storage, e.inventory, item, 1, int(pair[2]))
		if int(got.qty) < 1:
			continue
		put_on.append(item)
	if not put_on.is_empty():
		world.record("dressed", [e.id], {"items": put_on})
	return put_on


## 0.58 (everything in its place): the store at home with something warmer for `e` in it,
## `first` (the one by their bed) first, then the rest in the home's order; or null. Clothes
## go to the storehouse, a cap to the armoury: the one by the bed is not the only one to look in.
static func store_to_dress(world, defs, e, home: Rect2i, first):
	if home.size == Vector2i.ZERO:
		return first if first != null and not better_in(defs, e, first).is_empty() else null
	for s in Lazy.l("res://sim/systems/places.gd").take_order(world, defs, home, first):
		if not better_in(defs, e, s).is_empty():
			return s
	return null


## 0.58: dressed from every store at home (away from the player, positions abstract): `first`'s
## first, then each with something warmer. What came off goes back where it was taken from.
static func dress_at(world, defs, e, home: Rect2i, first) -> Array:
	if home.size == Vector2i.ZERO:
		return dress(world, defs, e, first) if first != null else []
	var out := []
	for s in Lazy.l("res://sim/systems/places.gd").take_order(world, defs, home, first):
		if not better_in(defs, e, s).is_empty():
			out.append_array(dress(world, defs, e, s))
	return out


# --- 0.79: dressed for the season as they wake --------------------------------------------------

const OUTFIT := "outfit"   # ai: the seasonal outfit, [[item, grade], ...]: the slot pieces worn when last dressed


## As `e` wakes (Sleep.maybe_wake; not a nap): at home, not armed, not the player, anything warmer
## the stores at home hold put on (dress_at), and what they then wear noted as their outfit.
## `abstract`: the day step's (positions abstract: no need to be at home). Returns what was put on.
static func wake(world, defs, e, abstract := false) -> Array:
	if e.kind != "person" or not e.alive or e.id == world.pc or e.ai.has(Needs.ARMED) or not world.arena.is_empty():
		return []
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO or (not abstract and (e.pos == null or not Places.on_outskirts(world, home, e.pos))):
		return []
	var on := dress_at(world, defs, e, home, Places.store(world, defs, e, home))
	if not world._chest_at.is_empty():   # 0.99: and from their own chest (systems/chest.gd): a winter cloak kept there comes out with the cold, what it replaces goes in
		for c in Lazy.l("res://sim/systems/chest.gd").owned(world, defs, e):
			on.append_array(dress(world, defs, e, c))
	note_outfit(defs, e)
	return on


## What `e` wears now (each slot's piece and its grade) kept as their seasonal outfit.
static func note_outfit(defs, e) -> void:
	if e.ai.has(Needs.ARMED):
		return
	var on: Dictionary = Needs.worn(defs, e)
	var grades: Dictionary = Needs.worn_grades(defs, e)
	var out := []
	for slot in on:
		if String(slot) != "":
			out.append([String(on[slot]), int(grades.get(slot, 0))])
	out.sort_custom(func(a, b): return String(a[0]) < String(b[0]))
	if out.is_empty():
		e.ai.erase(OUTFIT)
	elif e.ai.get(OUTFIT) != out:
		e.ai[OUTFIT] = out


## Whether `item` is a piece of `e`'s seasonal outfit.
static func in_outfit(e, item: String) -> bool:
	for p in e.ai.get(OUTFIT, NO_LIST):
		if String(p[0]) == item:
			return true
	return false

const NO_LIST := []


## Back to the outfit (stand_down, at home): a piece of it no longer carried (put away while armed)
## taken from the stores at home, the same grade first. Returns what was put back on.
static func _back_to_outfit(world, defs, e, home: Rect2i) -> Array:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var back := []
	for p in e.ai.get(OUTFIT, NO_LIST):
		var item := String(p[0])
		if Inventory.count(e.inventory, item) > 0 or not defs.has("items", item):
			continue
		for s in Places.take_order(world, defs, home):
			var q := int(p[1]) if Inventory.count_grade(s.storage, item, int(p[1])) > 0 else -1
			if q < 0 and Inventory.count(s.storage, item) < 1:
				continue
			var got: Dictionary = Inventory.move(s.storage, e.inventory, item, 1, q if q >= 0 else Inventory.BEST)
			if int(got.qty) > 0:
				back.append(item)
				break
	return back


# --- 0.68.1: armour on when threatened ------------------------------------------------------------
# (the designer: "in his last fight they kept warm clothes on with jerkins available"). While a
# band is expected at home (Strike's watch) or once a fight starts, a villager wears the most
# armour they carry in each slot (Needs._slot_rank), and takes the best piece the stores at home
# hold for a slot when it beats theirs (at home only). When the threat is past they go back to the
# warmest (cold or not, the warm things are still in the pack) and what they took goes back to
# its store (the armoury first). The rule is everyone's but the player's (they choose their own).

## Whether `e` is threatened: in a fight, or their home expects a band. 0.79: or, armed, still out
## (a sally, a trip, a levy, a raid: `out`), so the armour stays on until they are home.
static func threatened(world, e) -> bool:
	return not e.combat.is_empty() or Lazy.l("res://sim/systems/strike.gd").expected_for(world, e) or (e.ai.has(Needs.ARMED) and out(world, e))


## 0.79: whether `e` is out with a band or on the way home from it: following a leader, leading a
## sally or a trip, beyond a gate with one, raiding, or homeward after it.
static func out(world, e) -> bool:
	return e.ai.has("follow") or e.ai.has("sally") or e.ai.has("abroad") or e.ai.has("raid") \
			or (e.ai.has("homeward") and world.time < int(e.ai.homeward))


## 0.79: setting out to fight (Sally.start: a sally, a raid, a patrol, a levy; Raids.start): armour
## on at home before going, as for a band at the door. Villagers, not the player (nor a band's own).
static func set_out(world, defs, people: Array) -> void:
	var Places = Lazy.l("res://sim/systems/places.gd")
	for e in people:
		if e == null or not e.alive or e.kind != "person" or e.id == world.pc:
			continue
		var hid: String = Places.home_id(world, e)
		if hid != "" and not Places.is_group_home(hid):   # a villager (a band's own camp is not a home to arm from)
			arm_up(world, defs, e)


## Armour on: `ai.armed_up` set (the list of [item, grade] taken from the stores), and the best
## piece at home for each slot taken up when it has more armour than the one carried. Returns the
## items taken. Not the player; not in the Arena (its copies are kitted by its setup).
static func arm_up(world, defs, e) -> Array:
	if e.kind != "person" or e.id == world.pc or not world.arena.is_empty():
		return []
	if not e.ai.has(Needs.ARMED):
		e.ai[Needs.ARMED] = []
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO or not Places.on_outskirts(world, home, e.pos):
		return []
	var slotted := _slotted(defs)
	var have := {}   # slot -> the most armour carried for it
	for st in e.inventory:
		var slot = slotted.get(st.item)
		if slot != null:
			have[slot] = maxi(int(have.get(slot, 0)), _armour_of(defs, st))
	var took := []
	for s in Places.take_order(world, defs, home):
		for st in s.storage.duplicate():
			var slot = slotted.get(st.item)
			if slot == null or int(st.qty) <= 0:
				continue
			var a := _armour_of(defs, st)
			if a <= int(have.get(slot, 0)):
				continue
			var got: Dictionary = Inventory.move(s.storage, e.inventory, String(st.item), 1, int(st.get("q", 0)))
			if int(got.qty) < 1:
				continue
			have[slot] = a
			e.ai[Needs.ARMED].append([String(st.item), int(st.get("q", 0))])
			took.append(String(st.item))
	took.append_array(_formation_gear(world, defs, e, home))
	Lazy.l("res://sim/systems/remedies.gd").take_draught(world, defs, e, home)   # 0.89: a healing draught from home, beyond the winter's reserve (kept, not handed back)
	if not took.is_empty():
		world.record("dressed", [e.id], {"items": took, "armour": true})
	return took


## 0.69.1: the gear their place in the formation asks for (Formations.gear_for: a shield wall's
## front a tower shield, a skirmisher a longbow), one of each from the stores at home (the armoury
## first: Places.take_order) when they carry none; noted with the armour taken, so it goes back
## when the threat is past (`stand_down`).
static func _formation_gear(world, defs, e, home: Rect2i) -> Array:
	var want: Array = Lazy.l("res://sim/systems/formations.gd").gear_for(world, defs, e)
	var took := []
	if want.is_empty():
		return took
	var Places = Lazy.l("res://sim/systems/places.gd")
	for item in want:
		if Inventory.count(e.inventory, String(item)) > 0:
			continue
		for s in Places.armouries(world, defs, home) + Places.take_order(world, defs, home):
			if Inventory.count(s.storage, String(item)) < 1:
				continue
			var got: Dictionary = Inventory.move(s.storage, e.inventory, String(item), 1, Inventory.BEST)
			if int(got.qty) < 1:
				continue
			var q: int = int(got.parts[0][0]) if not got.parts.is_empty() else 0
			e.ai[Needs.ARMED].append([String(item), q])
			took.append(String(item))
			break
	return took


static func _armour_of(defs, st) -> int:
	var a := int(defs.get_def("items", String(st.item)).get("armour", 0))
	if st.has("en"):
		a += Lazy.l("res://sim/systems/enchant.gd").armour(defs, st)
	return a


## The threat past: the warmest worn again, and what was taken from the stores put back (the
## armoury first, Places.store_for) when at home; away, it is carried home and put away later.
## 0.79: away with things of home's armoury on, they stay armed until home (their outfit is still
## carried); at home, after the armour goes back, the outfit is put back on (`_back_to_outfit`).
static func stand_down(world, defs, e) -> void:
	var took = e.ai.get(Needs.ARMED)
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.home_area(world, e)
	var at_home: bool = home.size != Vector2i.ZERO and e.pos != null and Places.on_outskirts(world, home, e.pos)
	if took is Array and not took.is_empty() and home.size != Vector2i.ZERO and not at_home and e.alive:
		return   # (0.79: home first)
	e.ai.erase(Needs.ARMED)
	if not at_home:
		return
	var back := _back_to_outfit(world, defs, e, home)
	if not back.is_empty():
		world.record("dressed", [e.id], {"items": back})
	if not took is Array or took.is_empty():
		return
	for t in took:
		var item := String(t[0])
		if Inventory.count_grade(e.inventory, item, int(t[1])) < 1:
			continue
		var s = Places.store_for(world, defs, e, home, item)
		if s != null:
			Inventory.move(e.inventory, s.storage, item, 1, int(t[1]))


## Story's hour (Strike.hour): the threatened arm, and those no longer threatened stand down.
static func armed_hour(world, defs) -> void:
	for e in world.living_people():
		if e.id == world.pc:
			continue
		if threatened(world, e):
			if Lazy.l("res://sim/systems/strike.gd").expected_for(world, e) or not e.ai.has(Needs.ARMED):
				arm_up(world, defs, e)
		elif e.ai.has(Needs.ARMED):
			stand_down(world, defs, e)
