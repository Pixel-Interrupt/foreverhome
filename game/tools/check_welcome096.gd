extends SceneTree
## 0.96: moving in asks the head first (sim/systems/welcome.gd).
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Welcome := preload("res://sim/systems/welcome.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Store := preload("res://sim/save/store.gd")
const Lazy := preload("res://sim/core/lazy.gd")
var defs
var failed := 0


func _initialize() -> void:
	defs = Defs.new()
	defs.load_dir("res://data")
	for n in ["the_player_as_head_is_asked", "turned_away_is_remembered", "an_npc_head_decides_by_regard", "nobody_heads_an_empty_place", "the_designers_world_asks"]:
		var msg: String = call(n)
		if msg != "":
			failed += 1
		print(("PASS " if msg == "" else "FAIL ") + n + ("" if msg == "" else ": " + msg))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	return w


## Someone of another village than `home`.
func _mover(w: World, home: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc and Places.home_id(w, e) != home and Places.home_id(w, e) != "" \
				and not Welcome.turned_from(w, e, home):   # (1.1: in the designer's world the first may have been turned away there already)
			return e
	return null


func the_player_as_head_is_asked() -> String:
	var w := _world()
	var home := Places.home_id(w, w.pc_entity())
	w.entities[w.place_ids[home]].ai["head"] = w.pc
	var e = _mover(w, home)
	if Welcome.may_move(w, defs, e, home, "food"):
		return "they went without asking"
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("kind", "")) != "settle" or int(p.who) != e.id:
		return "no card: %s" % p
	if not Petitions.words(w, defs, p).contains(e.name) or Petitions.options(w, defs, p).size() != 2:
		return "the card's words or options: %s" % Petitions.words(w, defs, p)
	Petitions.answer(w, defs, "take_in")
	if Places.home_id(w, e) != home:
		return "taken in but not moved"
	return ""


func turned_away_is_remembered() -> String:
	var w := _world()
	var home := Places.home_id(w, w.pc_entity())
	w.entities[w.place_ids[home]].ai["head"] = w.pc
	var e = _mover(w, home)
	var was := Places.home_id(w, e)
	Welcome.may_move(w, defs, e, home, "food")
	var before := Social.opinion(w, e.id, w.pc)
	Petitions.answer(w, defs, "turn_away")
	if Places.home_id(w, e) != was or not Welcome.turned_from(w, e, home):
		return "turned away but moved, or not remembered"
	if Social.opinion(w, e.id, w.pc) >= before:
		return "no snub felt"
	if Welcome.may_move(w, defs, e, home, "food") or not Petitions.pending(w).is_empty():
		return "asked again at once"
	return ""


func an_npc_head_decides_by_regard() -> String:
	var yes := 0
	var no := 0
	for s in 40:
		var w := World.new()
		w.found(defs, 100 + s, "2026-01-01T00:00:00Z")
		var e = null
		var to := ""
		for pid in w.place_ids:
			var head = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, pid)
			if head == null or head.id == w.pc:
				continue
			e = _mover(w, pid)
			if e != null:
				to = pid
				Social.shift(w, head.id, e.id, -200.0)
				break
		if e == null:
			continue
		if Welcome.may_move(w, defs, e, to, "food"):
			yes += 1
		else:
			no += 1
	if no == 0 or yes > no:
		return "a head who loathes them should mostly refuse: yes %d, no %d" % [yes, no]
	return ""


func nobody_heads_an_empty_place() -> String:
	var w := _world()
	for pid in w.place_ids:
		if Places.members(w, pid).is_empty() and Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, pid) == null:
			var e = _mover(w, pid)
			if not Welcome.may_move(w, defs, e, pid, "bed"):
				return "an empty place refused them"
			return ""
	return ""   # (no empty place on this map)


func the_designers_world_asks() -> String:
	var path := OS.get_environment("FH_PLAYTEST_WORLD")
	if path == "" or not FileAccess.file_exists(path):
		return ""
	var r = Store.read_world_file(path, defs)
	var w = r.world
	if w == null:
		return "didn't load"
	w._defs = defs
	var home := Places.home_id(w, w.pc_entity())
	if not w.place_ids.has(home):
		return ""   # (1.1: the player is away on another map: their home isn't one of this map's places)
	var dec = Lazy.l("res://sim/systems/trouble.gd").decider(w, defs, home)
	if dec == null or dec.id != w.pc:
		return ""   # (the player doesn't head home there)
	w.pc_entity().ai.erase("petition")
	var e = _mover(w, home)
	Welcome.may_move(w, defs, e, home, "food")
	if String(Petitions.pending(w).get("kind", "")) != "settle":
		return "no card in the designer's world"
	return ""
