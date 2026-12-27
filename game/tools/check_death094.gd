extends SceneTree
## 0.94 (the death flow and starting again), the sim's side (sim/systems/new_land.gd,
## sim/systems/newcomer.gd `make`/`step_back`, the `new_character` command's `name`):
##  - a newcomer named by the player starts in a village here (the 0.70 picker's command), the name
##    cleaned as World.clean_name, a blank name the drawn one; made on the creation pages (people,
##    look, aim: 2026-12-19), with the same draws as one made with nothing chosen;
##  - the lands a new character may begin on: never the live one, nor one the line has lived on, the
##    nearest first; none in a world of one map;
##  - a new character begins on a new land after the player's death: that land made live, they live
##    in the village picked on the new land's own picker (never before it: 2026-12-19) with a bed, home is there, the land left frozen with the dead resting
##    there and the newcomer's stub as its player, the lineage carried, their explored map only
##    their own corner, the event written, the invariants hold, a reload identical;
##  - back across to the land left: the player there is the newcomer (Atlas.arrive sets it);
##  - a living character who starts again on a new land lives on in the land left under the AI;
##  - a failed experiment's attribute point comes back with the rest of its price after the season
##    (2026-12-19), through a reload, with its event; an older world's comes back only where the log
##    tells of it, once, never more than was spent;
##  - the designer's world (`--playtest <world.json>`, its atlas.json and maps/ beside it): loads with
##    the living character still the player and nothing of the death flow on it, plays an hour, and
##    with that character dead begins again on a new land.
## tests/test_death094.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_death094.gd [-- --only NAME] [--playtest <world.json>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Lands := preload("res://sim/systems/lands.gd")
const NewLand := preload("res://sim/systems/new_land.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Hardening := preload("res://sim/systems/hardening.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const LandsDigest := preload("res://view/lands_digest.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-18T00:00:00Z"
const V := "0.94.0-check"
const SEED := 5

var defs: Defs
var playtest := ""
var out_dir := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	out_dir = ProjectSettings.globalize_path("user://check_death094")
	Atlas.build_days = 3
	Atlas.catch_up_most = 5
	var names := ["a_named_newcomer_in_a_village_here", "names_are_cleaned", "a_newcomer_as_made", "the_lands_offered", "a_made_land_can_be_begun_on",
			"a_world_of_one_map_has_none", "a_new_land_after_a_death", "a_reload_is_identical",
			"back_across_the_player_is_the_newcomer", "a_living_character_lives_on",
			"a_failed_experiments_point_comes_back", "an_old_failures_point_comes_back_by_its_record", "the_designers_world"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

func store(name: String) -> Store:
	var d := out_dir.path_join(name)
	_rm(d)
	return Store.new(d)


func _rm(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	for sub in DirAccess.get_directories_at(d):
		_rm(d.path_join(sub))
	DirAccess.remove_absolute(d)


func fresh() -> World:
	var w := World.new()
	var t := int(defs.config.start.hour) * Clock.HOUR + 4 * Clock.DAY
	w.found(defs, SEED, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(SEED, "0,1"), "time": t})
	Atlas.begin_world(w, defs, "0,1")
	return w


func _sorted(s: String) -> String:
	return JSON.stringify(JSON.parse_string(s), "", true)


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, V)
	d.erase("saved_at_utc")
	d.erase("save_seq")
	return Codec.to_json(d)


func _digest(w, d) -> Dictionary:
	return LandsDigest.make(w, d)


func inv(w: World) -> String:
	var probs: Array = Invariants.check(w, defs)
	return "" if probs.is_empty() else "invariants: %s" % str(probs.slice(0, 4))


# --- scenarios ----------------------------------------------------------------------------------------

func a_named_newcomer_in_a_village_here() -> String:
	var w := fresh()
	var old := w.pc_entity()
	Needs.die(w, defs, old, "cold")
	var place := String(Newcomer.start_places(w, defs)[0])
	var err := Commands.apply(w, defs, {"type": "new_character", "place": place, "name": "Ysolde"})
	if err != "":
		return err
	var pc := w.pc_entity()
	if pc.name != "Ysolde" or not pc.alive or pc.id == old.id:
		return "the newcomer is %s (alive %s)" % [pc.name, pc.alive]
	if Places.home_id(w, pc) != place:
		return "not at home in %s" % place
	if int(w.lineage[-1].id) != pc.id or int(w.lineage[-2].until) < 0:
		return "the lineage wasn't carried on"
	return inv(w)


func names_are_cleaned() -> String:
	var a := fresh()
	var b := fresh()
	Commands.apply(a, defs, {"type": "new_character", "name": "  Eira\tof   the\nvale and far beyond it  "})
	if a.pc_entity().name != World.clean_name("  Eira\tof   the\nvale and far beyond it  ") or a.pc_entity().name.length() > World.NAME_MOST:
		return "not cleaned: '%s'" % a.pc_entity().name
	Commands.apply(b, defs, {"type": "new_character", "name": "   "})
	var c := fresh()
	Commands.apply(c, defs, {"type": "new_character"})
	if b.pc_entity().name != c.pc_entity().name:
		return "a blank name isn't the drawn one (%s, %s)" % [b.pc_entity().name, c.pc_entity().name]
	if _json(b) != _json(c):
		return "a blank name changed the world"
	return ""


## 2026-12-19 ("When I created Yara I picked name, appearance, race etc"): the newcomer as the
## creation pages made them: people, look, aim; the old character keeps the look they were given.
func a_newcomer_as_made() -> String:
	var w := fresh()
	var old := w.pc_entity()
	old.ai["look"] = {"tunic": "aa3322", "hair": "short:dark", "skin": 2}
	var people := ""
	for pid in defs.ids("peoples"):
		if people == "" and String(pid) != "human":
			people = String(pid)
	var aim := ""
	for gid in defs.ids("goals"):
		if aim == "" and String(defs.get_def("goals", gid).kind) != "skill_level":
			aim = String(gid)
	var pc := {"name": "Ysolde", "people": people, "colour": "#2244AA", "hair": "long:fair", "skin": 3, "aim": {"id": aim, "skill": ""}}
	var place := String(Newcomer.start_places(w, defs)[0])
	var err := Commands.apply(w, defs, {"type": "new_character", "place": place, "name": "Ysolde", "pc": pc})
	if err != "":
		return err
	var e := w.pc_entity()
	if e.name != "Ysolde" or String(e.people) != people:
		return "%s of %s" % [e.name, e.people]
	if String(e.ai.get("look", {}).get("tunic", "")) != "2244aa" or String(e.ai.look.get("hair", "")) != "long:fair" or int(e.ai.look.get("skin", -1)) != 3 or e.colour != "#2244aa":
		return "the look: %s" % str(e.ai.get("look"))
	if String(e.ai.get("aim", {}).get("id", "")) != aim:
		return "the aim: %s" % str(e.ai.get("aim"))
	if not w.events.any(func(ev): return ev.kind == "goal_set" and int(ev.who[0]) == e.id):
		return "no goal_set"
	if String(old.ai.get("look", {}).get("tunic", "")) != "aa3322":
		return "the old character lost their look"
	# the same draws as a newcomer made with nothing chosen (the world's chances don't move)
	var a := fresh()
	var b := fresh()
	Commands.apply(a, defs, {"type": "new_character"})
	Commands.apply(b, defs, {"type": "new_character", "pc": {"people": people}})
	if a.rng.state != b.rng.state:
		return "choosing a people moved the world's draws"
	return inv(w)


func the_lands_offered() -> String:
	var w := fresh()
	var ls := NewLand.lands(w)
	if ls.is_empty() or ls.size() > NewLand.MOST:
		return "%d lands" % ls.size()
	if "0,1" in ls:
		return "the live land offered"
	var first := Atlas.cell_of(String(ls[0]))
	if absi(first.x - 0) + absi(first.y - 1) != 1 and not (first.x == Atlas.COLS - 1 and first.y == 1):
		return "the nearest isn't first: %s" % ls[0]
	w.atlas.maps["1,1"]["state"] = "built"
	if not "1,1" in NewLand.lands(w) or NewLand.refusal(w, "1,1") != "":   # 1.2.1 (the designer: "Yes, any made land")
		return "a land the line has made isn't offered"
	if NewLand.refusal(w, String(w.cell)) == "":
		return "the live land offered as a new land"
	return ""


func a_world_of_one_map_has_none() -> String:
	var w := World.new()
	w.found(defs, 11, UTC, true)
	if NewLand.possible(w) or not NewLand.lands(w).is_empty():
		return "a world of one map offers lands"
	return ""


var _new := {}   # the new-land world, made once: {w, st, old_id, k, from}

func _begun() -> Dictionary:
	if not _new.is_empty():
		return _new
	var st := store("new")
	var a := fresh()
	LandsDigest.migrate(a, defs, st)
	Sim.run(a, defs, Clock.HOUR)
	var old := a.pc_entity()
	Needs.die(a, defs, old, "wounds")
	st.save(a, defs, V)
	var k := String(NewLand.lands(a)[0])
	var r := NewLand.begin(st, a, defs, k, "Brannoc", V, Callable(), _digest, {"colour": "#336633", "hair": "long:dark", "skin": 1})
	if r.get("world") == null:
		_new = {"error": String(r.get("error", ""))}
		return _new
	# 0.94 (the designer, 2026-12-19): the village is picked on the new land's own picker, no auto-pick.
	# Until then they are in no village and nothing of their arrival is told.
	var nw: World = r.world
	var npc := nw.pc_entity()
	var why := ""
	if Places.home_id(nw, npc) != "" or nw.events.any(func(ev): return ev.kind == "new_character" or ev.kind == "arrived"):
		why = "settled before the village was picked"
	var places: Array = Newcomer.start_places(nw, defs)
	if why == "" and places.size() < 2:
		why = "the new land offers %d villages" % places.size()
	var pick := ""
	for p in places:   # one that isn't the land's largest (the old auto-pick), so the pick is seen to count
		if String(p) != NewLand.start_place(nw, defs):
			pick = String(p)
	if why == "" and NewLand.settle(nw, defs, r.pending, "no-such-place") == "":
		why = "settled somewhere that isn't a village"
	if why == "":
		why = NewLand.settle(nw, defs, r.pending, pick)
	if why != "":
		_new = {"error": why}
		return _new
	print("  (the new land's villages: %s; picked %s)" % [", ".join(places), pick])
	st.save(nw, defs, V)
	_new = {"w": nw, "st": st, "old_id": int(old.id), "old_name": old.name, "k": k, "from": "0,1", "pick": pick}
	return _new


func a_new_land_after_a_death() -> String:
	var t := _begun()
	if t.has("error"):
		return t.error
	var w: World = t.w
	var pc := w.pc_entity()
	if w.cell != t.k or String(w.atlas.live) != t.k:
		return "the live land is %s" % w.cell
	if pc == null or not pc.alive or pc.name != "Brannoc" or pc.id == t.old_id:
		return "the player is %s" % (pc.name if pc != null else "nobody")
	if String(pc.ai.get("look", {}).get("tunic", "")) != "336633":
		return "not dressed as made: %s" % str(pc.ai.get("look"))
	var home := Places.home_id(w, pc)
	if home == "" or pc.bed == null and not pc.inventory.any(func(s): return String(s.item) == "tent"):
		return "no home and bed (home '%s')" % home
	if home != String(t.pick):
		return "living at %s, not %s (picked)" % [home, t.pick]
	if String(w.atlas.home) != t.k or Atlas.home_key(w) != t.k:
		return "home is %s" % w.atlas.home
	if int(w.lineage[-1].id) != pc.id or int(w.lineage[-2].id) != t.old_id:
		return "the lineage: %s" % str(w.lineage)
	if not w.events.any(func(ev): return ev.kind == "new_character" and String(ev.data.get("after", "")) == t.old_name):
		return "no new_character event"
	var line := ""
	for ev in w.events:
		if ev.kind == "new_character":
			line = EventText.sentence(ev, w, defs)
	if not t.old_name in line:
		return "the event's words don't name the one before: %s" % line
	# the land left: frozen, the dead resting there, the newcomer its stub player
	var st: Store = t.st
	if not st.has_map(t.from):
		return "the land left wasn't frozen"
	var left: World = st.load_map(t.from, defs).world
	var dead = left.entities.get(t.old_id)
	if dead == null or dead.alive or dead.cause != "wounds":
		return "the dead don't rest on the land left"
	if left.pc != pc.id or not Atlas.is_stub(left.pc_entity()):
		return "the land left's player is %d" % left.pc
	# their own corner only: the line's explored maps of other lands aren't theirs
	var ln := Lands.line(w)
	if ln.seen.has(t.from):
		return "the old character's map of the land left is still the player's"
	var home_e = w.entities.get(w.homestead)
	if String(home_e.ai.get("seen", "")) == "" or String(home_e.ai.seen) == Lands.blank(w):
		return "the newcomer sees nothing of where they are"
	return inv(w)


func a_reload_is_identical() -> String:
	var t := _begun()
	if t.has("error"):
		return t.error
	var w: World = t.w
	var r := Store.new(t.st.dir).load_world(defs)
	if r.world == null:
		return "reload: %s" % r.get("fatal", "")
	LandsDigest.migrate(r.world, defs, Store.new(t.st.dir))
	if _json(r.world) != _json(w):
		return "the world differs after a reload"
	Sim.run(w, defs, Clock.HOUR)
	Sim.run(r.world, defs, Clock.HOUR)
	# (keys sorted: within the hour a place's `supply` and `t3` can be first written in either order,
	# the same values either way; what the two worlds hold is what must match)
	if _sorted(_json(r.world)) != _sorted(_json(w)):
		return "an hour on, the two differ"
	return inv(w)


func back_across_the_player_is_the_newcomer() -> String:
	var t := _begun()
	if t.has("error"):
		return t.error
	var w: World = t.w
	var at := Atlas.cell_of(String(t.k))
	var dir := Vector2i.ZERO
	for d in [Atlas.EAST, Atlas.WEST, Atlas.NORTH, Atlas.SOUTH]:
		if Atlas.neighbour(w.atlas, String(t.k), d) == t.from:
			dir = d
	if dir == Vector2i.ZERO:
		return "the new land %s isn't beside the old (%s)" % [t.k, at]
	var pc := w.pc_entity()
	pc.action = null
	pc.combat = {}
	var p := Vector2i(w.map.width - 1 if dir.x > 0 else 0 if dir.x < 0 else w.map.width / 2, w.map.height - 1 if dir.y > 0 else 0 if dir.y < 0 else w.map.height / 2)
	pc.pos = Atlas.open_near(w, p)
	var r := Atlas.cross(t.st, w, defs, dir, V, Callable(), _digest)
	if r.get("world") == null:
		return "crossing back: %s" % r.get("error", "")
	var back: World = r.world
	if back.pc != pc.id or not back.pc_entity().alive:
		return "the player on the land left is %d" % back.pc
	var dead = back.entities.get(t.old_id)
	if dead == null or dead.alive:
		return "the dead walk"
	_new = {}   # (the shared world crossed on)
	return inv(back)


func a_living_character_lives_on() -> String:
	var st := store("alive")
	var a := fresh()
	var old := a.pc_entity()
	var old_id := int(old.id)
	var home := Places.home_id(a, old)
	st.save(a, defs, V)
	var k := String(NewLand.lands(a)[0])
	var r := NewLand.begin(st, a, defs, k, "", V, Callable(), _digest)
	if r.get("world") == null:
		return String(r.get("error", ""))
	NewLand.settle(r.world, defs, r.pending)
	var left: World = st.load_map("0,1", defs).world
	var o = left.entities.get(old_id)
	if o == null or not o.alive or left.pc == old_id or Places.home_id(left, o) != home:
		return "the old character doesn't live on at home"
	if not o.ai.is_empty() and o.ai.has("goal"):
		return "the old character kept the player's ai"
	return inv(r.world)


## 1.2.1 (the designer, 2026-12-25: "Yes, any made land"): a new character begins on a land the line
## has made: the first character lives on there and the land left (made just now) is begun on again by
## a third, who is woken into it as a crossing wakes it (Atlas.thaw), settles in a village, and finds
## the first still alive at home; the second lives on at home on the land left, the newcomer's stub beside.
func a_made_land_can_be_begun_on() -> String:
	var st := store("made")
	var a := fresh()
	var first := a.pc_entity()
	var first_id := int(first.id)
	var home := Places.home_id(a, first)
	st.save(a, defs, V)
	var from := String(a.cell)
	var k := String(NewLand.lands(a)[0])
	var r := NewLand.begin(st, a, defs, k, "Brannoc", V, Callable(), _digest)
	if r.get("world") == null:
		return "the first begin: %s" % r.get("error", "")
	var why := NewLand.settle(r.world, defs, r.pending)
	if why != "":
		return "the first settle: %s" % why
	var w1: World = r.world
	st.save(w1, defs, V)
	if not Atlas.built(w1.atlas, from):
		return "the land left isn't made"
	if NewLand.refusal(w1, from) != "" or not NewLand.lands(w1).has(from):
		return "the made land isn't offered: %s" % NewLand.refusal(w1, from)
	var second_id := int(w1.pc)
	var r2 := NewLand.begin(st, w1, defs, from, "Mairead", V, Callable(), _digest)
	if r2.get("world") == null:
		return "the begin on the made land: %s" % r2.get("error", "")
	var w2: World = r2.world
	if String(w2.cell) != from:
		return "begun on %s, not %s" % [w2.cell, from]
	why = NewLand.settle(w2, defs, r2.pending)
	if why != "":
		return "the settle on the made land: %s" % why
	var me := w2.pc_entity()
	if me.name != "Mairead" or not me.alive or Places.home_id(w2, me) == "":
		return "the newcomer isn't at home on the made land"
	var o = w2.entities.get(first_id)
	if o == null or not o.alive or Places.home_id(w2, o) != home:
		return "the first character doesn't live on at home there"
	st.save(w2, defs, V)
	var left: World = st.load_map(k, defs).world
	var s2 = left.entities.get(second_id)
	if s2 == null or not s2.alive or Places.home_id(left, s2) == "":
		return "the second character doesn't live on at home on the land left"
	var stub = left.entities.get(int(me.id))
	if stub == null or not Atlas.is_stub(stub):
		return "the newcomer isn't the player's stub on the land left"
	return inv(w2)


# --- the designer's world -----------------------------------------------------------------------------

## 0.94 (the designer, 2026-12-19): a failed attempt's attribute point comes back after the season,
## as its need price does (Knit: a Strength point, always; worked out here only as a check can).
func a_failed_experiments_point_comes_back() -> String:
	var st := store("point")
	var w := fresh()
	var p := w.pc_entity()
	p.skills["magic"] = 10.0
	var s0 := int(p.attributes.get("strength", 10))
	p.ai["experiment"] = {"spell": "knit", "since": w.time, "until": w.time, "pct": 0}
	p.action = {"type": "experiment", "spell": "knit"}
	Magic.experiment_tick(w, defs, p)
	var due: int = w.time + Magic.failed_cost_days(defs) * Clock.DAY
	if Magic.knows(p, "knit") or int(p.attributes.strength) != s0 - 1 or int(p.ai.get("spent", {}).get("strength", 0)) != 1:
		return "the failure's price: Strength %d (from %d), spent %s" % [int(p.attributes.strength), s0, p.ai.get("spent")]
	var owed: Array = p.ai.get(Magic.SPENT_BACK, [])
	if owed.size() != 1 or int(owed[0].by) != 1 or String(owed[0].a) != "strength" or int(owed[0].until) != due:
		return "owed back: %s (due %d)" % [owed, due]
	if not p.modifiers.any(func(m): return String(m.source) == "experiment:knit" and int(m.get("until", -1)) == due) and not Magic.learn_parts(defs, "knit").is_empty():
		return "the need price isn't timed the same"
	st.save(w, defs, V)
	var r := Store.new(st.dir).load_world(defs)
	if r.world == null or _json(r.world) != _json(w):
		return "a reload differs"
	w = r.world
	p = w.pc_entity()
	if typeof(p.ai[Magic.SPENT_BACK][0].until) != TYPE_INT:
		return "the due time came back as %s" % type_string(typeof(p.ai[Magic.SPENT_BACK][0].until))
	w.time = due - Clock.HOUR
	Hardening.day(w, defs)
	if int(p.attributes.strength) != s0 - 1 or not p.ai.has(Magic.SPENT_BACK):
		return "back before the season was out"
	w.time = due
	Hardening.day(w, defs)
	if int(p.attributes.strength) != s0 or p.ai.has("spent") or p.ai.has(Magic.SPENT_BACK):
		return "after the season: Strength %d (from %d), spent %s, owed %s" % [int(p.attributes.strength), s0, p.ai.get("spent"), p.ai.get(Magic.SPENT_BACK)]
	if p.modifiers.any(func(m): return String(m.source).begins_with("experiment:")):
		return "the need price didn't wear off with it"
	var said := ""
	for ev in w.events:
		if ev.kind == "experiment_eased":
			said = EventText.sentence(ev, w, defs)
	if not ("1 Strength back" in said and p.name in said):
		return "the event: '%s'" % said
	print("  (%s)" % said)
	# learning is for good: a spell learned keeps its point
	var q := w.pc_entity()
	q.ai["spent"] = {"strength": 1}
	q.attributes["strength"] = s0 - 1
	w.time += 30 * Clock.DAY
	Hardening.day(w, defs)
	if int(q.attributes.strength) != s0 - 1:
		return "a point spent learning came back"
	return inv(w)


## An older world's failure (its need price untimed, `Magic.wear_old_failures` on load): the point
## comes back only where the log tells of it, once, and never more than is still spent.
func an_old_failures_point_comes_back_by_its_record() -> String:
	var w := fresh()
	var folk: Array = w.living_people().filter(func(e): return e.kind == "person" and e.id != w.pc)
	if folk.size() < 2:
		return "too few people"
	var told = folk[0]
	var untold = folk[1]
	for e in [told, untold]:
		e.modifiers.append({"need": "rest", "rate_mult": 1.2, "source": "experiment:knit"})
		e.attributes["strength"] = 9
		e.ai["spent"] = {"strength": 1}
	w.record("experiment_failed", [told.id], {"spell": "knit", "need": "rest", "rate_mult": 1.2, "pct": 10, "spent": {"strength": 1}}, true)
	Magic.wear_old_failures(w, defs)
	Magic.wear_old_failures(w, defs)   # (every load: once)
	var owed: Array = told.ai.get(Magic.SPENT_BACK, [])
	if owed.size() != 1 or int(owed[0].by) != 1:
		return "the one the log tells of is owed %s" % [owed]
	if untold.ai.has(Magic.SPENT_BACK):
		return "a point no record tells of is owed back"
	w.time = int(owed[0].until)
	Hardening.day(w, defs)
	if int(told.attributes.strength) != 10 or int(untold.attributes.strength) != 9 or int(untold.ai.spent.strength) != 1:
		return "after the season: %d and %d" % [int(told.attributes.strength), int(untold.attributes.strength)]
	return ""


func the_designers_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var src := playtest.get_base_dir()
	var st := store("playtest")
	DirAccess.make_dir_recursive_absolute(st.dir.path_join("maps"))
	DirAccess.copy_absolute(playtest, st.dir.path_join("world.json"))
	if FileAccess.file_exists(src.path_join("atlas.json")):
		DirAccess.copy_absolute(src.path_join("atlas.json"), st.dir.path_join("atlas.json"))
	for f in DirAccess.get_files_at(src.path_join("maps")):
		DirAccess.copy_absolute(src.path_join("maps").path_join(f), st.dir.path_join("maps").path_join(f))
	var r := st.load_world(defs)
	if r.world == null:
		return "load: %s" % r.get("fatal", "")
	var w: World = r.world
	LandsDigest.migrate(w, defs, st)
	var pc := w.pc_entity()
	if pc == null or not pc.alive:
		return "the player isn't alive on load"
	for e in w.entities.values():
		if e.kind == "person" and e.ai.has("mourned"):
			return "%s is marked mourned" % e.name
	print("  (the player %s (%d); lands to begin on: %s)" % [pc.name, pc.id, ", ".join(NewLand.lands(w).map(func(k): return "%s %s" % [k, Atlas.map_name(w.atlas, k)]))])
	if NewLand.lands(w).any(func(k): return k == w.cell):
		return "the live land offered"
	Sim.run(w, defs, Clock.HOUR)
	var bad := inv(w)
	if bad != "" and not bad.contains("workshop"):
		print("  (%s)" % bad)
	var dead := pc
	Needs.die(w, defs, dead, "wounds")
	st.save(w, defs, V)
	var k := String(NewLand.lands(w)[0])
	var t0 := Time.get_ticks_msec()
	var nr := NewLand.begin(st, w, defs, k, "Morwen", V, Callable(), _digest)
	if nr.get("world") == null:
		return "begin: %s" % nr.get("error", "")
	var nw: World = nr.world
	var picks: Array = Newcomer.start_places(nw, defs)
	if picks.is_empty() or NewLand.settle(nw, defs, nr.pending, String(picks[-1])) != "":
		return "the new land's picker: %s" % str(picks)
	print("  (begun in %s in %.1f s: %s at %s)" % [Atlas.map_name(nw.atlas, k), (Time.get_ticks_msec() - t0) / 1000.0, nw.pc_entity().name, Places.home_id(nw, nw.pc_entity())])
	if nw.pc_entity().name != "Morwen" or not nw.pc_entity().alive:
		return "the newcomer"
	if st.save(nw, defs, V) != OK:
		return "save"
	var again := Store.new(st.dir).load_world(defs)
	if again.world == null or again.world.pc != nw.pc:
		return "reload after beginning"
	return ""
