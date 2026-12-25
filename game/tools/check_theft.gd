extends SceneTree
## Theft (0.22, systems/theft.gd): whose store it is, the refusal without `steal`, seen and
## unseen, what is kept for you, eating and building beside someone's store, saves.
## tests/test_theft.py runs it.
##   godot --headless --path game --script res://tools/check_theft.gd
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Theft := preload("res://sim/systems/theft.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Codec := preload("res://sim/save/codec.gd")
const Needs := preload("res://sim/systems/needs.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["your_own_store_is_yours", "theirs_is_refused_without_saying_so", "stolen_in_sight", "a_friendship_can_end_on_it",
			"stolen_unseen_is_found_next_day", "seen_about_the_place_is_suspected", "what_you_leave_is_kept_for_you",
			"eating_leaves_their_store_alone", "an_empty_village_owns_nothing", "theft_survives_a_save"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## The player beside Brackenford's store; its people awake, in the bubble, `near` tiles off
## (0: beside the player; -1: asleep). [world, pc, store, members].
func _at_their_store(near := 0) -> Array:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	var area := Places.home_area(w, orrin)
	var store = Places.store(w, defs, orrin, area)
	pc.pos = Places.free_beside(w, Rect2i(store.pos[0], store.pos[1], 1, 1), Vector2i(store.pos[0], store.pos[1] + 3))
	pc.inventory = []
	w.ledger = Invariants.count_items(w)
	var members := Raids.members(w, "brackenford")
	for m in members:
		m.tier = 1
		m.in_break = false
		if near < 0:
			m.action = {"type": "sleep", "since": w.time}
			m.pos = pc.pos + Vector2i(1, 1)
		else:
			m.action = null
			m.pos = pc.pos + Vector2i(near, 0)
	return [w, pc, store, members]


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


# --- scenarios ------------------------------------------------------------------------

func your_own_store_is_yours() -> String:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	var pc = w.pc_entity()
	var hut = Places.store(w, defs, pc, Places.home_area(w, pc))
	if hut == null:
		return "the homestead has no store"
	if Theft.owner(w, defs, hut, pc) != "":
		return "your own household's store is yours"
	pc.pos = Places.free_beside(w, Rect2i(hut.pos[0], hut.pos[1], 1, 1), pc.pos)
	var item: String = hut.storage[0].item
	if _go(w, {"type": "take", "item": item, "qty": 1}) != "":
		return "taking from your own store should just work"
	return "" if _events(w, "theft").is_empty() else "and is no theft"


func theirs_is_refused_without_saying_so() -> String:
	var t := _at_their_store()
	var w: World = t[0]
	var pc = t[1]
	var store = t[2]
	if Theft.owner(w, defs, store, pc) != "brackenford":
		return "Brackenford's store is Brackenford's"
	var before: int = Inventory.count(store.storage, "dried_berries")
	var why := _go(w, {"type": "take", "item": "dried_berries", "qty": 3})
	if not why.contains("stealing"):
		return "a plain take should be refused, got '%s'" % why
	if Inventory.count(store.storage, "dried_berries") != before or Inventory.count(pc.inventory, "dried_berries") != 0:
		return "nothing should have moved"
	return "" if _events(w, "theft").is_empty() else "a refusal is no theft"


func stolen_in_sight() -> String:
	var t := _at_their_store(1)
	var w: World = t[0]
	var pc = t[1]
	var members: Array = t[3]
	var far_one = members[members.size() - 1]
	far_one.pos = pc.pos + Vector2i(Theft.ABOUT_WITHIN + 20, 0)
	var seer = members[0]
	var o_seer := Social.opinion(w, seer.id, pc.id)
	var o_far := Social.opinion(w, far_one.id, pc.id)
	var why := _go(w, {"type": "take", "item": "dried_berries", "qty": 4, "steal": true})
	if why != "":
		return why
	if Inventory.count(pc.inventory, "dried_berries") != 4:
		return "the berries should be in the pack"
	var d_seer := o_seer - Social.opinion(w, seer.id, pc.id)
	var d_far := o_far - Social.opinion(w, far_one.id, pc.id)
	if d_seer < Theft.SEEN_BASE:
		return "whoever saw it should think far less of you (%s)" % d_seer
	if not (d_far > 0.0 and d_far < d_seer):
		return "the rest hear of it and think less, but not as much: %s vs %s" % [d_far, d_seer]
	var ev := _events(w, "theft")
	if ev.size() != 1 or not bool(ev[0].data.seen) or not ev[0].who.has(seer.id):
		return "the theft, and who saw it, should be in the record"
	if store_missing(t[2]):
		return "seen at once: nothing left to find tomorrow"
	return _problems(w)


func store_missing(store) -> bool:
	return store.has("missing")


func a_friendship_can_end_on_it() -> String:
	var t := _at_their_store(1)
	var w: World = t[0]
	var pc = t[1]
	var seer = t[3][0]
	Social.form(w, "friend", pc.id, seer.id)
	w.opinions[Vector2i(seer.id, pc.id)] = 12.0
	w.opinions[Vector2i(pc.id, seer.id)] = 40.0
	_go(w, {"type": "take", "item": "dried_berries", "qty": 6, "steal": true})
	return "" if Social.bonds_between(w, pc.id, seer.id, "friend").is_empty() else "a friend who watches you rob them, and now dislikes you, is no friend (%s)" % Social.opinion(w, seer.id, pc.id)


func stolen_unseen_is_found_next_day() -> String:
	var t := _at_their_store(-1)
	var w: World = t[0]
	var pc = t[1]
	var store = t[2]
	var m = t[3][0]
	var o := Social.opinion(w, m.id, pc.id)
	if _go(w, {"type": "take", "item": "dried_berries", "qty": 4, "steal": true}) != "":
		return "couldn't steal with everyone asleep"
	if Social.opinion(w, m.id, pc.id) != o:
		return "nobody saw: nobody thinks anything yet"
	if not store.has("missing") or bool(store.missing.about):
		return "the loss should be waiting to be found, with nobody having seen you about"
	Theft.day(w, defs)
	var found := _events(w, "theft_found")
	if found.size() != 1 or bool(found[0].data.suspected):
		return "found short, with nobody to suspect: %s" % [found]
	if Social.opinion(w, m.id, pc.id) != o:
		return "with nobody to suspect, nobody thinks less of you"
	if store.has("missing"):
		return "found once"
	Theft.day(w, defs)
	return "" if _events(w, "theft_found").size() == 1 else "and not found again"


func seen_about_the_place_is_suspected() -> String:
	var t := _at_their_store(Theft.SEEN_WITHIN + 3)
	var w: World = t[0]
	var pc = t[1]
	var m = t[3][0]
	var o := Social.opinion(w, m.id, pc.id)
	_go(w, {"type": "take", "item": "dried_berries", "qty": 4, "steal": true})
	if Social.opinion(w, m.id, pc.id) != o or not _events(w, "theft")[0].data.seen == false:
		return "out of sight it isn't seen"
	Theft.day(w, defs)
	var found := _events(w, "theft_found")
	if found.is_empty() or not bool(found[0].data.suspected):
		return "someone who saw you about should suspect you"
	var drop := o - Social.opinion(w, m.id, pc.id)
	# Less than being caught at it.
	var t2 := _at_their_store(1)
	var m2 = t2[3][0]
	var o2 := Social.opinion(t2[0], m2.id, t2[1].id)
	_go(t2[0], {"type": "take", "item": "dried_berries", "qty": 4, "steal": true})
	var caught: float = o2 - Social.opinion(t2[0], m2.id, t2[1].id)
	return "" if drop > 0.0 and drop < caught else "suspicion should cost, but less than being seen: %s vs %s" % [drop, caught]


func what_you_leave_is_kept_for_you() -> String:
	var t := _at_their_store(1)
	var w: World = t[0]
	var pc = t[1]
	var store = t[2]
	Inventory.add(pc.inventory, "stone", 5)
	w.ledger_change("stone", 5)
	if _go(w, {"type": "store", "item": "stone", "qty": 5}) != "":
		return "couldn't leave stone in their store"
	if Theft.kept(store, pc, "stone") != 5:
		return "what you leave should be kept for you"
	if _go(w, {"type": "take", "item": "stone", "qty": 3}) != "":
		return "your own stone should come back without stealing"
	if Theft.kept(store, pc, "stone") != 2 or Inventory.count(pc.inventory, "stone") != 3:
		return "three back, two still kept"
	# Asking for more than is yours, plainly, gives only what is yours.
	Inventory.add(store.storage, "stone", 4)
	w.ledger_change("stone", 4)
	if _go(w, {"type": "take", "item": "stone", "qty": 6}) != "":
		return "taking what's left of yours should work"
	if Inventory.count(pc.inventory, "stone") != 5 or Inventory.count(store.storage, "stone") != 4:
		return "only your two more should have come: pack %d, store %d" % [Inventory.count(pc.inventory, "stone"), Inventory.count(store.storage, "stone")]
	if not _events(w, "theft").is_empty():
		return "taking back your own is no theft"
	if not _go(w, {"type": "take", "item": "stone", "qty": 1}).contains("stealing"):
		return "and the rest is theirs"
	return _problems(w)


func eating_leaves_their_store_alone() -> String:
	var t := _at_their_store(1)
	var w: World = t[0]
	var pc = t[1]
	var store = t[2]
	pc.needs["food"] = 40.0
	var food_before := 0
	for st in store.storage:
		food_before += int(st.qty)
	var why := _go(w, {"type": "satisfy", "need": "food"})
	var food_after := 0
	for st in store.storage:
		food_after += int(st.qty)
	if food_after != food_before or float(pc.needs["food"]) != 40.0:
		return "Eat beside their store shouldn't eat their food ('%s')" % why
	return "" if why != "" else "and it should say there's nothing of yours to eat"


func an_empty_village_owns_nothing() -> String:
	var t := _at_their_store(1)
	var w: World = t[0]
	var pc = t[1]
	var store = t[2]
	for m in t[3]:
		Needs.die(w, defs, m)
	if Theft.owner(w, defs, store, pc) != "":
		return "with nobody living there, the store is nobody's"
	if _go(w, {"type": "take", "item": "dried_berries", "qty": 1}) != "":
		return "and can be taken from"
	return "" if _events(w, "theft").is_empty() else "which is no theft"


func theft_survives_a_save() -> String:
	var t := _at_their_store(-1)
	var w: World = t[0]
	var pc = t[1]
	var store = t[2]
	Inventory.add(pc.inventory, "stone", 3)
	w.ledger_change("stone", 3)
	_go(w, {"type": "store", "item": "stone", "qty": 3})
	_go(w, {"type": "take", "item": "dried_berries", "qty": 2, "steal": true})
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	var store2 = w2.structure_at(Vector2i(store.pos[0], store.pos[1]))
	if Theft.kept(store2, w2.pc_entity(), "stone") != 3:
		return "what's kept for you should survive a save"
	if not store2.has("missing") or int(store2.missing.items.get("dried_berries", 0)) != 2:
		return "a loss not yet found should survive a save"
	Theft.day(w2, defs)
	if _events(w2, "theft_found").size() != 1:
		return "and be found after it"
	if Codec.to_json(Codec.to_dict(w, defs, "t")) == "":
		return "the save should still serialise"
	return _problems(w2)
