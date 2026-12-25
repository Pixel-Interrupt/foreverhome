extends SceneTree
## 0.91 stories, teaching and piles (the designer's playtest notes). One scenario per point:
##  1. a story's kills: people by name ("killed Colin", never "a Colin"), beasts counted, three or fewer
##     all told, more summed: "killed 7, among them X, Y and Z"; the same name twice counted;
##  2. the player's story crosses lands: what they did on a land they left (founding a village there) is
##     told on the new land, "In <land>, ...", and the new land's opening says they crossed into it;
##     a digest from before 0.91 (no `mine`) gains it once from the old land's file;
##  3. Teach rows say what: "Teach how to use magic (n of m hours)" for a skill they lack, "Improve their
##     skill with crafting" for one they have, for every skill; spells they could learn once they know
##     magic are shown greyed;
##  4. a gated skill is taught to the end (the hours it still wants), so magic taught is magic known,
##     and then its spells may be taught;
##  5. a pile a building plan takes the last of is gone (no empty pile left on the ground);
##  6. (0.99, flora_not_built) trees and bushes are planted, not built: their own line in a story (and so
##     an obituary), and a tree sung from its stump likewise.
## tests/test_story091.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_story091.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Lands := preload("res://sim/systems/lands.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Building := preload("res://sim/systems/building.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Social := preload("res://sim/systems/social.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const LifeStory := preload("res://view/life_story.gd")
const LandsDigest := preload("res://view/lands_digest.gd")

const UTC := "2026-12-15T00:00:00Z"
const V := "0.91.0-check"
const SEED := 5

var defs: Defs
var out_dir := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	out_dir = ProjectSettings.globalize_path("user://check_story091")
	Atlas.build_days = 3
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["kills_are_named_and_summed", "the_story_crosses_lands", "teach_rows_say_what",
			"magic_is_taught_to_the_end_then_spells", "a_used_up_pile_goes", "trees_are_planted_not_built"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world() -> World:
	var w := World.new()
	w.found(defs, 7, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	w.time = (int(defs.config.calendar.seasons.find("summer")) * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR
	w.weather = {"day": int(w.time / Clock.DAY), "offset": 0.0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


func _store(name: String) -> Store:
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


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _lines(secs: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for s in secs:
		out.append_array(s[1])
	return out


# --- scenarios ----------------------------------------------------------------------------------

func kills_are_named_and_summed() -> String:
	var w1 := LifeStory.kills_words(PackedStringArray(["Colin"]), {})
	if w1 != "Colin":
		return "one person killed is named: '%s'" % w1
	var w2 := LifeStory.kills_words(PackedStringArray(["Colin", "Maud"]), {"wolf": 1})
	if not (w2.contains("Colin") and w2.contains("Maud") and w2.contains("a wolf")) or w2.contains("a Colin"):
		return "three or fewer all told: '%s'" % w2
	var w3 := LifeStory.kills_words(PackedStringArray(["Colin", "Maud", "Orrin", "Bree"]), {"wolf": 3})
	if not w3.begins_with("7, among them ") or w3.contains("Bree"):
		return "past three, the number and three of them: '%s'" % w3
	var w4 := LifeStory.kills_words(PackedStringArray(["An old guardian", "An old guardian"]), {})
	if not w4.contains("two old guardians"):
		return "the same nameless foe counted: '%s'" % w4
	# in a story: a person killed reads "killed Colin"
	var w := _world()
	var pc := w.pc_entity()
	var foe = null
	for e in w.living_people():
		if e.id != pc.id:
			foe = e
			break
	w.record("killed", [pc.id, foe.id], {"victim": foe.id}, true)
	var told := " ".join(LifeStory.story(w, defs, pc.id))
	if not told.contains("killed %s." % foe.name) or told.contains("killed a %s" % foe.name):
		return "the story names the one killed: %s" % told
	return ""


func the_story_crosses_lands() -> String:
	var st := _store("two")
	var a := World.new()
	var t := int(defs.config.start.hour) * Clock.HOUR + 4 * Clock.DAY
	a.found(defs, SEED, UTC, true, {"founds": true, "map": "made", "map_seed": Atlas.cell_seed(SEED, "0,1"), "time": t})
	Atlas.begin_world(a, defs, "0,1")
	LandsDigest.migrate(a, defs, st)
	var pc := a.pc_entity()
	var a_lines := _lines(LifeStory.sections(a, defs, pc.id))
	var opening := String(a_lines[0]) if not a_lines.is_empty() else ""
	if not opening.contains("founded "):
		return "(the founding isn't in the story on its own land: %s)" % [a_lines]
	var village := opening.substr(opening.find("founded ") + 8).trim_suffix(".")
	var a_name := Atlas.map_name(a.atlas, "0,1")
	# to the east edge and across
	var at := Vector2i(a.map.width - 1, a.map.height / 3)
	for i in 400:
		var p: Vector2i = at + Vector2i(0, i)
		if p.y < a.map.height and a.map.walkable(p) and a.structure_at(p) == null:
			pc.pos = p
			pc.action = null
			break
	var r := Atlas.cross(st, a, defs, Atlas.EAST, V, Callable(), func(ww, dd): return LandsDigest.make(ww, dd))
	if String(r.get("error", "")) != "":
		return "crossing: %s" % r.error
	var b: World = r.world
	var told := " ".join(_lines(LifeStory.sections(b, defs, b.pc)))
	if not told.contains("In %s, " % a_name) or not told.contains("founded " + village):
		return "the story on the new land tells the old: %s" % told.left(600)
	if not told.contains("crossed into"):
		return "the new land's opening says they crossed into it: %s" % told.left(400)
	if told.find(village) > told.find("crossed into"):
		return "the old land's opening comes first: %s" % told.left(400)
	# a digest from before 0.91: no `mine`; read once from the old land's file
	var dg: Dictionary = Lands.line(b).lands["0,1"]
	dg.erase("mine")
	if " ".join(_lines(LifeStory.sections(b, defs, b.pc))).contains("founded " + village):
		return "(without `mine` the old land isn't told)"
	if LandsDigest.migrate_mine(b, defs, st) != 1:
		return "an old digest is read once from its land's file"
	if not " ".join(_lines(LifeStory.sections(b, defs, b.pc))).contains("founded " + village):
		return "after the migration the old land is told again"
	if LandsDigest.migrate_mine(b, defs, st) != 0:
		return "and only once"
	return ""


func teach_rows_say_what() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var mate = null
	for o in w.living_people():
		if o.id != pc.id and Places.home_id(w, o) == Places.home_id(w, pc):
			mate = o
			break
	if mate == null:
		return "(no housemate)"
	mate.pos = pc.pos + Vector2i(1, 0)
	Social.shift(w, mate.id, pc.id, 80.0 - Social.opinion(w, mate.id, pc.id))
	var rows := func() -> Dictionary:
		var out := {}
		for o in Tutor.options(w, defs, pc, mate):
			out[String(o[0])] = o
		return out
	for sk in defs.listed("skills"):
		pc.skills[sk] = 25.0
		mate.skills.erase(sk)
	mate.learning.erase("magic")
	var r: Dictionary = rows.call()
	for sk in defs.listed("skills"):
		var row: Array = r.get("skill:" + sk, [])
		if row.is_empty():
			continue
		if String(row[1]).split(" (")[0] != Tutor.teach_words(defs, sk, String(mate.name)) or not String(row[1]).contains(String(mate.name)):   # (0.92.1: each skill its own words, with their name)
			return "%s's row says what is taught: '%s'" % [sk, row[1]]
	var mrow: Array = r.get("skill:magic", [])
	if mrow.is_empty() or not String(mrow[1]).begins_with("Teach %s the craft of magic (0 of %d hours)" % [mate.name, int(defs.get_def("skills", "magic").teaching_hours_to_unlock)]):
		return "magic: 'Teach <name> the craft of magic (0 of n hours)': %s" % [mrow]
	# the player knows a spell; the student, no magic: the spell shows greyed, "Once they know magic."
	var sp := ""
	for s in defs.ids("spells"):
		var sd: Dictionary = defs.get_def("spells", s)
		if not bool(sd.get("requires_art", false)) and not Tutor._is_dark(defs, s) and Tutor._spell_ok_but_magic(defs, mate, s):
			sp = s
			break
	if sp == "":
		return "(no plain spell)"
	Magic.learn(w, defs, pc, sp)
	if not Magic.knows(pc, sp):
		return "(the player couldn't be given %s)" % sp
	r = rows.call()
	var srow: Array = r.get("spell:" + sp, [])
	if srow.is_empty() or String(srow[2]) != "Once they know magic." or not String(srow[1]).begins_with("Teach "):
		return "a spell they could learn once they know magic, greyed: %s" % [srow]
	mate.skills["crafting"] = 5.0
	r = rows.call()
	var irow: Array = r.get(Tutor.IMPROVE + "crafting", [])
	if irow.is_empty() or String(irow[1]) != "Hone %s's handiwork" % mate.name:   # (0.92.1: crafting's own words)
		return "a skill they have: 'Hone <name>'s handiwork': %s" % [irow]
	return ""


func magic_is_taught_to_the_end_then_spells() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var mate = null
	for o in w.living_people():
		if o.id != pc.id and Places.home_id(w, o) == Places.home_id(w, pc):
			mate = o
			break
	if mate == null:
		return "(no housemate)"
	pc.skills["magic"] = 25.0
	mate.skills.erase("magic")
	mate.learning["magic"] = 15.0
	var need := float(defs.get_def("skills", "magic").teaching_hours_to_unlock)
	var hours := Tutor.lesson_hours(w, defs, mate, "skill:magic")
	if hours < (need - 15.0) * 0.5 or hours > (need - 15.0) * 2.0:
		return "the lesson is the hours magic still wants (%.1f of %d less 15), not %.1f" % [need - 15.0, int(need), hours]
	if absf(Tutor.lesson_hours(w, defs, mate, "skill:crafting") - Tutor.SKILL_HOURS) > 0.01:
		return "an ungated skill's lesson is as before"
	# the lesson, run: the student kept fed and rested beside the player
	Tutor._begin(w, defs, pc, mate, "skill:magic")
	mate.pos = pc.pos + Vector2i(1, 0)
	var guard := int(hours * 60) + 120
	for i in guard:
		_feed(pc)
		_feed(mate)
		Sim.run(w, defs, 60)
		if pc.action == null or String(pc.action.type) != "tutor":
			break
	if not mate.skills.has("magic"):
		return "taught to the end, they know magic (learning %.1f of %d)" % [float(mate.learning.get("magic", 0.0)), int(need)]
	if pc.action != null and String(pc.action.type) == "tutor":
		return "the lesson ends once it is known"
	# now a spell the player knows may be offered (not greyed)
	var any := false
	for sp in Magic.known(pc):
		var row: Array = []
		for o in Tutor.options(w, defs, pc, mate):
			if String(o[0]) == "spell:" + sp:
				row = o
		if not row.is_empty() and String(row[2]) != "Once they know magic.":
			any = true
	if not Magic.known(pc).is_empty() and not any:
		return "once they know magic, a spell of the player's may be taught"
	return _problems(w)


func a_used_up_pile_goes() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_feed(pc)
	# a plan a few tiles off, a pile of what it wants beside it
	var sid := "drying_rack" if defs.has("structures", "drying_rack") else "standing_torch"
	var at := Vector2i(-1, -1)
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			var p: Vector2i = pc.pos + Vector2i(dx, dy)
			var below: Vector2i = p + Vector2i(0, int(defs.get_def("structures", sid).footprint[1]))
			if Building.placement_problem(w, defs, sid, p) == "" and w.map.walkable(below) and w.structure_at(below) == null:
				at = p
				break
		if at.x >= 0:
			break
	if at.x < 0:
		return "(nowhere to plan a %s)" % sid
	var why := Commands.apply(w, defs, {"type": "place_plan", "structure": sid, "x": at.x, "y": at.y})
	if why != "":
		return "place_plan: %s" % why
	var plan: Dictionary = {}
	for s in w.plans:
		if int(s.pos[0]) == at.x and int(s.pos[1]) == at.y:
			plan = s
	if plan.is_empty():
		return "(the plan isn't there)"
	var need: Dictionary = Building.missing(defs, plan)
	if need.is_empty():
		return "(the plan needs nothing)"
	var item: String = need.keys()[0]
	var n := int(need[item])
	# the player stands below the plan and drops exactly what it wants there
	pc.pos = at + Vector2i(0, defs.get_def("structures", sid).footprint[1])
	pc.action = null
	Inventory.add(pc.inventory, item, n)
	w.ledger_change(item, n)
	why = Commands.apply(w, defs, {"type": "drop", "item": item, "qty": n})
	if why != "":
		return "drop: %s" % why
	var pile = null
	for s in w.structures:
		if Commands.is_loose(defs, s) and s.pos[0] == pc.pos.x and s.pos[1] == pc.pos.y:
			pile = s
	if pile == null:
		return "(no pile dropped)"
	if Inventory.count(pc.inventory, item) > 0:
		Inventory.take(pc.inventory, item, Inventory.count(pc.inventory, item))
	Building.deliver(w, defs, pc, plan)
	if not pile.storage.is_empty():
		return "(the plan didn't take the pile's %s: %s)" % [item, pile.storage]
	if w.structures.has(pile):
		return "a pile the plan took the last of is gone"
	return _problems(w)


func trees_are_planted_not_built() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for t in ["young_tree", "young_tree", "young_bush", "hut"]:
		w.record("built", [pc.id], {"type": t, "structure": 0}, true)
	w.record("sang_stump", [pc.id], {"x": 0, "y": 0, "structure": 0})
	var told := " ".join(LifeStory.story(w, defs, pc.id))
	if not told.contains("%s built a hut." % pc.name):
		return "the hut is still built: %s" % told
	if told.contains("built two young trees") or told.contains("young berry bush, and") or told.contains("built a young"):
		return "trees and bushes are not among what was built: %s" % told
	if not told.contains("%s planted two trees and a berry bush." % pc.name):
		return "trees and bushes have their own line: %s" % told
	if not told.contains("%s sang a tree green from its stump." % pc.name):
		return "a tree sung from its stump is told: %s" % told
	return ""
