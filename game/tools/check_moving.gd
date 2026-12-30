extends SceneTree
## People move (0.28, systems/moving.gd): to somewhere that provides much better, held by
## what they think of those they live with and of the player, rarely, and with a reason.
## tests/test_moving.py runs it.
##   godot --headless --path game --script res://tools/check_moving.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["well_provided_people_stay", "an_empty_store_sends_someone_to_a_full_one", "regard_for_the_player_holds_them",
			"nowhere_to_go_without_a_bed", "a_move_is_rare_and_then_they_settle", "the_player_and_bands_are_left_alone",
			"partners_move_together_or_stay"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## Empties a place's store of food, or fills it.
func _food(w: World, place: String, qty: int) -> void:
	var store = Raids.store_in(w, Places.area(w, place))
	for st in store.storage.duplicate():
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(st.item, -Inventory.take(store.storage, st.item, 99999).qty)
	if qty > 0:
		Inventory.add(store.storage, "dried_berries", qty)
		w.ledger_change("dried_berries", qty)


func _fill_all(w: World) -> void:
	for p in w.map.places:
		_food(w, String(p.id), 600)


func well_provided_people_stay() -> String:
	var w := _world()
	_fill_all(w)
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and id != w.pc and Moving._settled(w, e) and not Moving.better_place(w, defs, e).is_empty():
			return "%s, fed and housed, shouldn't want to move: %s" % [e.name, Moving.better_place(w, defs, e)]
	for i in 60:
		w.time += Clock.DAY
		_moving_day(w)
	return "" if w.events.filter(func(ev): return ev.kind == "moved").is_empty() else "nobody should have moved in sixty good days"


func an_empty_store_sends_someone_to_a_full_one() -> String:
	var w := _world()
	_fill_all(w)
	_food(w, "brackenford", 0)
	var orrin = _who(w, "Orrin")
	for m in Raids.members(w, "brackenford"):   # no great love between them to hold him
		w.opinions[Vector2i(orrin.id, m.id)] = 0.0
	var b := Moving.better_place(w, defs, orrin)
	if b.is_empty() or String(b.why) != "food":
		return "with Brackenford's store empty Orrin should think of going, for food: %s" % [b]
	var moved := false
	for i in 120:
		w.time += Clock.DAY
		_food(w, "brackenford", 0)
		_moving_day(w)
		if Places.home_id(w, orrin) != "brackenford":
			moved = true
			break
	if not moved:
		return "in a hundred and twenty hungry days Orrin should have moved"
	var to := Places.home_id(w, orrin)
	if orrin.bed == null or not Places.area(w, to).has_point(orrin.bed):
		return "he should have a bed at %s" % to
	var ev: Array = w.events.filter(func(e): return e.kind == "moved" and int(e.who[0]) == orrin.id)
	if ev.size() != 1 or String(ev[0].data.from) != "brackenford" or String(ev[0].data.why) != "food":
		return "the move, and why, should be in the record: %s" % [ev]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func regard_for_the_player_holds_them() -> String:
	var w := _world()
	_fill_all(w)
	_food(w, "homestead", 0)
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	if Places.home_id(w, hale) != "homestead" or Places.home_id(w, tamsin) != "homestead":
		return ""  # (this data doesn't house them with the player)
	# Hale is the player's friend and thinks the world of them; Tamsin thinks nothing of anyone.
	if Social.bonds_between(w, pc.id, hale.id, "friend").is_empty():
		Social.form(w, "friend", pc.id, hale.id)
	w.opinions[Vector2i(hale.id, pc.id)] = 100.0
	w.opinions[Vector2i(hale.id, tamsin.id)] = 80.0
	for id in w.entity_ids():
		w.opinions[Vector2i(tamsin.id, id)] = 0.0
	for b in Social.bonds_between(w, pc.id, tamsin.id, "friend"):
		w.bonds.erase(b)
	if not Moving.better_place(w, defs, hale).is_empty():
		return "Hale, a friend who thinks the world of the player, should stay through a hungry spell: %s (ties %s)" % [Moving.better_place(w, defs, hale), Moving.ties(w, hale, "homestead")]
	if Moving.better_place(w, defs, tamsin).is_empty():
		return "Tamsin, with nothing to hold her, should think of leaving (ties %s)" % Moving.ties(w, tamsin, "homestead")
	return "" if Moving.ties(w, hale, "homestead") > Moving.ties(w, tamsin, "homestead") + 0.3 else "regard for the player should be what makes the difference"


func nowhere_to_go_without_a_bed() -> String:
	var w := _world()
	_fill_all(w)
	_food(w, "brackenford", 0)
	var orrin = _who(w, "Orrin")
	for m in Raids.members(w, "brackenford"):
		w.opinions[Vector2i(orrin.id, m.id)] = 0.0
	# Every bed everywhere else is taken.
	var spare := []
	for p in w.map.places:
		if String(p.id) == "brackenford":
			continue
		var guard := 0
		while Places.free_bed(w, defs, p.area).x >= 0 and guard < 40:
			guard += 1
			var e = w.entities[w.entity_ids()[0]].get_script().new()
			e.id = w.new_id()
			e.kind = "person"
			e.name = "Lodger %d" % guard
			e.alive = true
			e.pos = p.area.get_center()
			e.bed = Places.free_bed(w, defs, p.area)
			for n in defs.ids("needs"):
				e.needs[n] = 100.0
			w.add(e)
			spare.append(e)
	return "" if Moving.better_place(w, defs, orrin).is_empty() else "with no bed to go to there's nowhere better: %s" % [Moving.better_place(w, defs, orrin)]


func a_move_is_rare_and_then_they_settle() -> String:
	var w := _world()
	_fill_all(w)
	_food(w, "brackenford", 0)
	var orrin = _who(w, "Orrin")
	for m in Raids.members(w, "brackenford"):
		w.opinions[Vector2i(orrin.id, m.id)] = 0.0
	# Not at once: the chance is a day's.
	var first := -1
	for i in 120:
		w.time += Clock.DAY
		_food(w, "brackenford", 0)
		_moving_day(w)
		if first < 0 and Places.home_id(w, orrin) != "brackenford":
			first = i
			break
	if first < 0:
		return "he never moved"
	# Now his new home goes hungry too, and Brackenford is full again: he doesn't bounce straight back.
	var now := Places.home_id(w, orrin)
	_fill_all(w)
	_food(w, now, 0)
	for i in Moving.SETTLE_DAYS - 2:
		w.time += Clock.DAY
		_food(w, now, 0)
		_moving_day(w)
		if Places.home_id(w, orrin) != now:
			return "having moved, he should stay put for %d days (left after %d)" % [Moving.SETTLE_DAYS, i + 1]
	return ""


func the_player_and_bands_are_left_alone() -> String:
	var w := _world()
	var pc = w.pc_entity()
	if Moving._settled(w, pc):
		return "the player is never moved"
	var orrin = _who(w, "Orrin")
	orrin.ai["commit"] = {"kind": "teach", "until": w.time + 3600}
	if Moving._settled(w, orrin):
		return "someone on a promise isn't weighed"
	orrin.ai.erase("commit")
	orrin.ai["trader"] = {}
	return "" if not Moving._settled(w, orrin) else "nor a trader"


## 0.96: a move to a village the player heads asks them first (sim/systems/welcome.gd): the player
## here takes in whoever asks, so the moving itself is what these scenarios measure.
func _moving_day(w) -> void:
	Moving.day(w, defs)
	var P = load("res://sim/systems/petitions.gd")
	if String(P.pending(w).get("kind", "")) == "settle":
		P.answer(w, defs, "take_in")


## 1.5 (partners_move_together): with nothing at home, Orrin and a partner go to the same place on the
## same day and stay there; a partner who can't go holds him where he is; and one living elsewhere draws him.
func partners_move_together_or_stay() -> String:
	var w := _world()
	_fill_all(w)
	_food(w, "brackenford", 0)
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	for id in w.entity_ids():
		w.opinions[Vector2i(orrin.id, id)] = 0.0
		w.opinions[Vector2i(bree.id, id)] = 0.0
	for b in Social.bonds_of(w, bree.id, "employer"):
		Social.end(w, b, "test")
	Social.form(w, "partner", orrin.id, bree.id)
	bree.ai["commit"] = {"kind": "teach", "until": w.time + 400 * Clock.DAY}   # not free to go
	var held := Moving.better_place(w, defs, orrin)
	bree.ai.erase("commit")
	var free := Moving.better_place(w, defs, orrin)
	if free.is_empty() or float(held.get("gain", 0.0)) >= float(free.gain):
		return "a partner who can't come should hold him: held %s, free %s" % [held, free]
	var to := ""
	for i in 200:
		w.time += Clock.DAY
		_food(w, "brackenford", 0)
		_moving_day(w)
		if Places.home_id(w, orrin) != Places.home_id(w, bree):
			return "parted on day %d: %s and %s" % [i, Places.home_id(w, orrin), Places.home_id(w, bree)]
		if Places.home_id(w, orrin) != "brackenford":
			to = Places.home_id(w, orrin)
			break
	if to == "":
		return "in two hundred hungry days they should have gone together"
	if orrin.bed == null or bree.bed == null or orrin.bed == bree.bed:
		return "a bed each at %s" % to
	var moves: Array = w.events.filter(func(ev): return ev.kind == "moved")
	if moves.size() != 2 or not moves[1].data.has("with"):
		return "two moves, the second to be with the first: %s" % [moves]
	var said: String = preload("res://view/event_text.gd").sentence(moves[1], w, defs)
	if not said.contains("their partner"):
		return "the words: %s" % said
	var hale = _who(w, "Hale")
	var before := Moving.pull(w, hale, "hermitage")
	Social.form(w, "partner", hale.id, _who(w, "Maud").id)
	if Moving.pull(w, hale, "hermitage") < before + Moving.PULL_PARTNER - 0.001:
		return "a partner living elsewhere should draw him"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)
