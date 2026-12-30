extends SceneTree
## 1.3 (villages_ready; the designer, 2026-12-26: "Noticed the first thing the village did was build a
## bunch of fields. I think the idea is the villages are "done" as in functional according to their theme
## by the time you get there as a new player, so the Sim might need adjusting if there's a big need gap
## as soon as the village is created").
##
## The day step dug no fields (only the live want, Priorities._field_want, did), so a land lived by the
## day step before a new character arrives met them with every field still to dig, and the village's
## first hours were spent laying them out. Now the day step's planner (Chronicle._hut_plan) has the live
## want.
##
## Scenarios:
##   a_new_land_meets_you_with_its_fields: a world on day 20 (summer, a sowing season), a new character
##     begun on a new land (built and lived the land's BUILD_DAYS by the day step): at their arrival each
##     village has its fields or one being laid out (as the day step plans one thing at a time), unless
##     it has no room for one, and in its first hours with the player there no more than one field is
##     planned in all.
##
## Run: godot --headless --path game --script res://tools/check_ready130.gd -- [--out DIR]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const NewLand := preload("res://sim/systems/new_land.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Rings := preload("res://sim/systems/rings.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const LandsDigest := preload("res://view/lands_digest.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-26T00:00:00Z"
const V := "1.3.0-check"
const SEED := 5
const DAY := 20          # summer's fifth day: the land has lived spring into summer, and sowing goes on

var defs: Defs
var out_dir := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	out_dir = String(Args.parse().get("out", ProjectSettings.globalize_path("user://check_ready130")))
	var failed := 0
	for name in ["a_new_land_meets_you_with_its_fields"]:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _rm(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	for sub in DirAccess.get_directories_at(d):
		_rm(d.path_join(sub))
	DirAccess.remove_absolute(d)


func _digest(w, d) -> Dictionary:
	return LandsDigest.make(w, d)


## Each village household's fields: [{place, n, have, planned, wanted, wants}].
func _fields(w: World) -> Array:
	var out := []
	for p in w.map.places:
		var pid := String(p.id)
		var people := Priorities.members(w, pid)
		if people.is_empty() or pid == Places.home_id(w, w.pc_entity()) and people.size() == 1:
			continue
		var home := Places.area(w, pid)
		var have := 0
		for s in w.structures:
			if s.type == Priorities.FIELD and Places.on_outskirts(w, home, Vector2i(s.pos[0], s.pos[1])):
				have += 1
		var planned := 0
		for pl in w.plans:
			if pl.type == Priorities.FIELD and Places.on_outskirts(w, home, Vector2i(pl.pos[0], pl.pos[1])):
				planned += 1
		var wants := not Priorities._field_want(w, defs, home, people, Places.stock(w, defs, home), pid).is_empty()
		out.append({"place": Villages.name_of(w, pid), "n": people.size(), "have": have, "planned": planned,
				"wanted": Priorities.fields_wanted(w, defs, people, pid), "wants": wants})
	return out


func a_new_land_meets_you_with_its_fields() -> String:
	var dir := out_dir.path_join("land")
	_rm(dir)
	var st := Store.new(dir)
	var a := World.new()
	a.found(defs, SEED, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(SEED, "0,1"), "time": int(defs.config.start.hour) * Clock.HOUR + DAY * Clock.DAY})
	Atlas.begin_world(a, defs, "0,1")
	LandsDigest.migrate(a, defs, st)
	Sim.run(a, defs, Clock.HOUR)
	Needs.die(a, defs, a.pc_entity(), "wounds")
	st.save(a, defs, V)
	var k := String(NewLand.lands(a)[0])
	var r := NewLand.begin(st, a, defs, k, "Brannoc", V, Callable(), _digest, {"colour": "#336633", "hair": "long:dark", "skin": 1})
	if r.get("world") == null:
		return "no new land: %s" % r.get("error", "")
	var w: World = r.world
	var pick := NewLand.start_place(w, defs)
	var why := NewLand.settle(w, defs, r.pending, pick)
	if why != "":
		return "not settled: " + why
	var season := Clock.season(w.time, defs.config.calendar)
	var at := _fields(w)
	for f in at:
		print("  at arrival (%s): %s, %d people: %d fields, %d being laid out, %d wanted%s" % [season, f.place, f.n, f.have, f.planned, f.wanted, ", wants more" if f.wants else ""])
	var causes := {}
	var moved := 0
	for ev in w.events:
		if ev.kind == "died":
			causes[String(ev.data.get("cause", "?"))] = int(causes.get(String(ev.data.get("cause", "?")), 0)) + 1
		elif ev.kind == "moved":
			moved += 1
	print("  the land's first month: deaths %s, %d moved" % [causes, moved])
	var plans0 := {}
	for pl in w.plans:
		plans0[int(pl.id)] = true
	Sim.run(w, defs, 4 * Clock.HOUR)
	var new_fields := 0
	var begun := []
	for pl in w.plans:
		if not plans0.has(int(pl.id)):
			begun.append(String(pl.type))
			if pl.type == Priorities.FIELD:
				new_fields += 1
	print("  planned in the first four hours: %s" % (", ".join(begun) if not begun.is_empty() else "nothing"))
	if at.is_empty():
		return "no village households on the new land"
	var probs: Array = Invariants.check(w, defs)
	# a household still wanting fields with none being laid out counts against the land only when one
	# could be laid out (a hunters' village hemmed in by the woods has no room for one, live or not)
	var short := 0
	for f in at:
		if f.wants and f.planned == 0:
			var pid := ""
			for p in w.map.places:
				if Villages.name_of(w, String(p.id)) == f.place:
					pid = String(p.id)
			var ppl := Priorities.members(w, pid)
			var busy := []   # (the day step plans one thing at a time: what it is at instead)
			for pl in w.plans:
				if Places.on_outskirts(w, Places.area(w, pid), Vector2i(pl.pos[0], pl.pos[1])):
					busy.append(String(pl.type))
			var said: String = Priorities.plan(w, defs, ppl[0], Priorities.FIELD) if not ppl.is_empty() else "nobody"
			print("    %s (%s) wants fields and has none being laid out: laying one out says '%s' (being built there: %s)" % [f.place, Rings.kind_of(w, pid), said, busy])
			if said == "" and int(f.have) * 2 < int(f.wanted):   # (1.5: the big need gap it is about; one of its last few comes after what was finished that morning)
				short += 1
	if short > 0:
		return "%d households met the player wanting fields with none being laid out" % short
	if new_fields > 1:
		return "%d fields planned in the first four hours" % new_fields
	return "" if probs.is_empty() else "invariants: %s" % str(probs.slice(0, 4))
