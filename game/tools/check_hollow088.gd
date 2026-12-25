extends SceneTree
## 0.88 (the designer: learning hollow magic "can't unlearn it, and it's taboo to all gods"): learning
## the hollow art turns the learner's god from them; nobody who knows it may take up a god; an
## older world's knower who still follows one is let go at the day's turn (NPCs as the player).
## tests/test_hollow088.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Dark := preload("res://sim/systems/dark.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["learning_the_art_loses_your_god", "a_knower_cannot_take_up_a_god", "an_old_worlds_knower_is_let_go"]:
		if only.size() > 0 and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	return w


func learning_the_art_loses_your_god() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g: String = Gods.ids(defs)[0]
	var why := Gods.set_god(w, defs, pc, g)
	if why != "" or Gods.of(pc) != g:
		return "couldn't take up %s: %s" % [g, why]
	pc.skills[Magic.SKILL] = 5.0
	Magic.learn(w, defs, pc, Dark.ART)
	if Gods.of(pc) != "":
		return "still follows %s after learning the art" % Gods.of(pc)
	var ev = w.events[-1]
	if String(ev.kind) != "turned_to" or not ev.data.has("hollow"):
		return "no 'turned from them' event: %s" % ev.kind
	return ""


func a_knower_cannot_take_up_a_god() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[Magic.SKILL] = 5.0
	Magic.learn(w, defs, pc, Dark.ART)
	var why := Gods.set_god(w, defs, pc, Gods.ids(defs)[0])
	if why == "" or Gods.of(pc) != "":
		return "a knower took up a god"
	if not why.contains("hollow art"):
		return "the refusal doesn't say why: %s" % why
	return "" if Gods.set_god(w, defs, pc, "") == "" or Gods.of(pc) == "" else "following no god was refused"


func an_old_worlds_knower_is_let_go() -> String:
	var w := _world()
	var npc = null
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc:
			npc = e
			break
	if npc == null:
		return "nobody but the player"
	Gods.turn(w, defs, npc, Gods.ids(defs)[0])
	npc.spells.append(Dark.ART)   # as an older world had it: the art known, a god kept
	Gods.day(w, defs)
	if Gods.of(npc) != "":
		return "%s still follows %s" % [npc.name, Gods.of(npc)]
	Gods.day(w, defs)
	return "" if Gods.of(npc) == "" else "took a god up again"
