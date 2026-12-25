extends SceneTree
## 1.1 (playtest: "I was helping Tamsin and Hale build a house, I took a nap, and when I woke up they
## and the house were gone and all their stuff is on the ground"). Their home map had been frozen 382
## days; coming home lived 60 of them, they set out to found Stonehurst on the 57th, and the clock's
## jump over the untold rest made the founding 326 days old, so the next midnight gave it up. A
## founding's give-up clock now jumps with the world's over untold days (Atlas._untold).
##   godot --headless --path game --script res://tools/check_catchup110.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Places := preload("res://sim/systems/places.gd")
const Children := preload("res://sim/systems/children.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-24T00:00:00Z"

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["a_founding_made_in_the_catch_up_isnt_given_up_at_the_next_midnight",
			"a_founding_that_really_stalls_is_still_given_up"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A made world with a founding begun by one of its villagers: [world, place id] or [null, why].
func _founded() -> Array:
	var w := World.new()
	w.found(defs, 5, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(5, "0,1")})
	Atlas.begin_world(w, defs, "0,1")
	w._defs = defs
	var pc = w.pc_entity()
	for place in w.map.places:
		var pid := String(place.id)
		var folk: Array = Places.members(w, pid).filter(func(e): return e.id != pc.id and Places.home_id(w, pc) != pid)
		if folk.is_empty():
			continue
		var site := Exodus.find_site(w, defs, place, [folk[0]])
		if site.is_empty():
			continue
		var got := Exodus.found_village(w, defs, place, site, folk[0])
		if got != "":
			Exodus.rehome(w, defs, folk[0], got)   # (as Exodus's own leaving does)
			return [w, got]
	return [null, "(no village could found one)"]


func _founding(w: World, pid: String) -> Dictionary:
	var pe = w.entities.get(int(w.place_ids.get(pid, -1)))
	return pe.ai.get("founding", {}) if pe != null else {}


func a_founding_made_in_the_catch_up_isnt_given_up_at_the_next_midnight() -> String:
	var got := _founded()
	if got[0] == null:
		return got[1]
	var w: World = got[0]
	var pid: String = got[1]
	if _founding(w, pid).is_empty():
		return "the founding should be under way (its hut a plan)"
	# coming home: the founding was begun on the catch-up's last lived day (as Stonehurst was, on the
	# 57th of 60), then the clock jumps over 300 untold days
	var from := int(w.time)
	Atlas.catch_up_begin(w, defs)
	var now := int(w.time) + 300 * Clock.DAY
	Atlas.catch_up_end(w, defs, now, from, 0)
	var f := _founding(w, pid)
	if f.is_empty():
		return "the founding should still be under way"
	if int(w.time) - int(f.t) > Clock.DAY:
		return "the founding counts %d days, though it was lived none" % ((int(w.time) - int(f.t)) / Clock.DAY)
	Exodus.foundings(w, defs)
	if _founding(w, pid).is_empty() or w.entities[int(w.place_ids[pid])].ai.has("abandoned"):
		var why := w.events.filter(func(e): return e.kind == "founding_failed")
		return "given up at the first midnight home: %s; members %d" % [why.map(func(e): return e.data), Places.members(w, pid).size()]
	return ""


func a_founding_that_really_stalls_is_still_given_up() -> String:
	var got := _founded()
	if got[0] == null:
		return got[1]
	var w: World = got[0]
	var pid: String = got[1]
	var give_up := int(defs.config.exodus.give_up_days)
	var parent = Places.members(w, pid)[0]
	var back: String = String(w.entities[int(w.place_ids[pid])].ai.get("founded_from", ""))
	var ch = Children.make(w, defs, "Warin", int(w.time) - 9 * 4 * int(defs.config.calendar.season_days) * Clock.DAY, "", [parent.id], pid)
	_founding(w, pid)["t"] = int(w.time) - (give_up + 1) * Clock.DAY
	Exodus.foundings(w, defs)
	if not w.entities[int(w.place_ids[pid])].ai.has("abandoned"):
		return "a founding %d days without its hut should be given up" % (give_up + 1)
	# (playtest: their Warin was left homed to the camp that came down)
	if Children.home_of(w, ch) != back or Places.home_id(w, parent) != back:
		return "the child should go back with them to %s: the child's home %s, the parent's %s" % [back, Children.home_of(w, ch), Places.home_id(w, parent)]
	return ""
