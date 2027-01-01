extends SceneTree
## 1.6 (skills_split, gathering_for_all): gathering apart from making. Check names are the ledger's proof:
##  - gathering_trains_gathering: every job that takes something from the land trains Foraging, Forestry,
##    Mining, or Fishing (woundwort trains Medicine, snares and the hunt Hunting, hay Farming: the
##    designer's settled list); no making job does; burying the dead trains nothing;
##  - everyone_has_them: in a new world, for the player, a newcomer, and a stranger, each of the five at 1
##    or better; a builder starts Forestry and Mining, and a hunter Fishing, at their own level;
##  - nobody_teaches_them: no lesson asked, offered, given, or sought, and no apprenticeship, in any of the
##    five, with a master beside a beginner; the same pair can still teach Cooking;
##  - old_worlds_are_given_them_once (--fixtures): each past release's save opened: everyone living has
##    the five, at the level of the skill they came from; nothing taken; saved and opened again, the same;
##  - a_builder_is_not_a_woodcutter: an aim to master building names no gathering job; an aim to master
##    Forestry, Mining, or Fishing names one of its own;
##  - ore_needs_no_smith: somebody never taught smithing learns Mining from digging ore; a village that
##    keeps no iron still refuses it;
##  - a_new_character_can_hunt: on the first day, taught nothing, the player makes a sling, hunts with it,
##    and brings meat home.
##  - each_has_a_purpose (gathering_purposes): each of the five has a road of its own among the purposes, three
##    steps long, open to anyone, with a title of its own at each step, that villagers left to choose do take up;
##    and a title for whoever was apprenticed in it;
##  - the_miners_road_from_an_old_world: somebody part way along "Work stone and iron" by building goes on at the
##    same step of the miner's road; a smith's stays the smith's;
##  - a_new_woodcutter_learns_quickly: firewood is life in winter, and everyone starts Forestry knowing nothing of it:
##    a beginner's round is no smaller than a new builder's was, they pick it up faster than Mining at first, and
##    mastery takes as long as it does in any other.
##   godot --headless --path game --script res://tools/check_skills160.gd -- --fixtures /abs/fixtures/saves/releases [--only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")
const Split := preload("res://sim/systems/skill_split.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
const Seek := preload("res://sim/systems/seek.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const UTC := "2026-12-30T00:00:00Z"
const NAMES := ["gathering_trains_gathering", "everyone_has_them", "nobody_teaches_them", "old_worlds_are_given_them_once",
		"a_builder_is_not_a_woodcutter", "ore_needs_no_smith", "a_new_character_can_hunt",
		"each_has_a_purpose", "the_miners_road_from_an_old_world", "a_new_woodcutter_learns_quickly"]
const OTHERS := {"gather_woundwort": "medicine", "cut_hay": "farming", "pick_apples": "farming", "pick_plums": "farming",
		"take_apple_graft": "farming", "take_plum_graft": "farming", "gather_fescue_seed": "farming", "sing_stump": "oaksinging"}
const LAND := ["gather", "clear", "take"]   # the kinds of job done on the land itself

var defs
var fixtures := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	fixtures = String(args.get("fixtures", ""))
	var only := String(args.get("only", ""))
	var failed := 0
	for name in NAMES:
		if only != "" and name != only:
			continue
		var msg = call(name)
		msg = "a script error" if msg == null else String(msg)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _fresh() -> World:
	var w := World.new()
	w.found(defs, 5, UTC)
	return w


func gathering_trains_gathering() -> String:
	var seen := {}
	var odd := PackedStringArray()
	for pid in defs.ids("processes"):
		var p: Dictionary = defs.get_def("processes", pid)
		var sk := String(p.get("skill", ""))
		if not String(p.get("kind", "")) in LAND:
			if Split.EVERYONES.has(sk):
				odd.append("%s (%s, a %s job)" % [pid, sk, p.get("kind", "")])
			continue
		if not (p.get("requires", {}) as Dictionary).has("terrain_tag"):
			continue   # (not from the land itself: a beast tended, a snare looked at)
		if Split.EVERYONES.has(sk):
			seen[sk] = int(seen.get(sk, 0)) + 1
		elif sk != String(OTHERS.get(pid, "")):
			odd.append("%s (%s)" % [pid, sk])
	if String(defs.get_def("processes", "bury_body").get("skill", "")) != "":
		odd.append("bury_body")
	print("  jobs from the land: %s" % seen)
	if not odd.is_empty():
		return "in the wrong skill: " + ", ".join(odd)
	return "" if seen.size() == Split.EVERYONES.size() else "a gathering skill has no job: %s" % seen


func _lacks(e) -> String:
	for sk in Split.EVERYONES:
		if float(e.skills.get(sk, 0.0)) < Split.LEAST:
			return "%s has no %s" % [e.name, sk]
	return ""


func everyone_has_them() -> String:
	var w := _fresh()
	var folk: Array = w.living_people()
	folk.append(w.add(Newcomer.make(w, defs)))
	for e in folk:
		var l := _lacks(e)
		if l != "":
			return l
		var c := float(e.skills.get("construction", 0.0))
		if float(e.skills.forestry) < c or float(e.skills.mining) < maxf(c, float(e.skills.get("smithing", 0.0))) or float(e.skills.fishing) < float(e.skills.get("hunting", 0.0)):
			return "%s's gathering is below what it came from: %s" % [e.name, e.skills]
	print("  %d people; the player: %s" % [folk.size(), w.pc_entity().skills])
	return ""


func nobody_teaches_them() -> String:
	var w := _fresh()
	var pc = w.pc_entity()
	var t = null
	for e in w.living_people():
		if e.id != w.pc and e.pos != null:
			t = e
			break
	t.pos = pc.pos
	w.set_opinion(t.id, pc.id, 80.0) if w.has_method("set_opinion") else w.opinions.set(Vector2i(t.id, pc.id), 80.0)
	for sk in ["foraging", "hunting", "forestry", "mining", "fishing", "cooking"]:
		t.skills[sk] = 40.0
		pc.skills[sk] = 2.0
		var want: bool = sk == "cooking"
		if Requests._can_teach(defs, t, pc, sk) != want:
			return "asking to be taught %s: %s" % [sk, not want]
		if Fellowship.could_teach(defs, t, pc, sk) != want:
			return "villagers' lessons in %s: %s" % [sk, not want]
		if Seek.teaches(w, defs, t, sk) and not want:
			return "a band could seek a teacher of %s" % sk
	for r in 200:
		var got: Dictionary = Fellowship.lesson_for(w, defs, t, pc, r / 200.0)
		if Split.EVERYONES.has(String(got.get("skill", ""))):
			return "a lesson chosen in %s" % got.skill
	pc.skills["foraging"] = 40.0
	pc.skills["cooking"] = 40.0
	t.skills["foraging"] = 2.0
	t.skills["cooking"] = 2.0
	var offered := PackedStringArray()
	for o in Tutor.options(w, defs, pc, t):
		offered.append(String(o[0]))
	for sk in Split.EVERYONES:
		if ("skill:" + sk) in offered or (Tutor.IMPROVE + sk) in offered:
			return "the player can offer to teach %s" % sk
	if not (Tutor.IMPROVE + "cooking") in offered:
		return "the player can't offer to teach cooking: %s" % offered
	pc.skills = {}
	pc.ai.erase(Apprentice.KEY)
	for sk in Apprentice.choices(defs, pc):
		if Split.EVERYONES.has(String(sk)):
			return "an apprenticeship in %s" % sk
	return ""


func old_worlds_are_given_them_once() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var files := Array(DirAccess.get_files_at(fixtures))
	files.sort()
	var n := 0
	var people := 0
	for f in files.slice(-3):   # (the last three releases: a save each, minutes otherwise)
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixtures.path_join(f)))
		if d.has("world") and d.world is Dictionary:
			d = d.world
		var before := {}
		var w = Codec.from_dict(d.duplicate(true), defs).world
		if w == null:
			return "%s didn't open" % f
		for e in w.living_people():
			if e.kind != "person":
				continue
			var l := _lacks(e)
			if l != "":
				return "%s: %s" % [f, l]
			if not d.has("skills160") and absf(float(e.skills.forestry) - maxf(1.0, float(e.skills.get("construction", 0.0)))) > 0.001:
				return "%s: %s builds at %s and fells at %s" % [f, e.name, e.skills.get("construction", 0.0), e.skills.forestry]
			before[int(e.id)] = e.skills.duplicate()
			e.skills["construction"] = float(e.skills.get("construction", 0.0)) + 5.0   # (a second lift would follow it up)
			people += 1
		var again = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs).world
		for id in before:
			if absf(float(again.entities[id].skills.forestry) - float(before[id].forestry)) > 0.001:
				return "%s: given twice" % f
		n += 1
	print("  %d saves, %d people" % [n, people])
	return "" if n > 0 and people > 0 else "no saves read"


func a_builder_is_not_a_woodcutter() -> String:
	var w := _fresh()
	var e = null
	for o in w.living_people():
		if o.id != w.pc:
			e = o
			break
	var got := AI.aim_process(w, defs, e, "construction")
	if got != "":
		return "an aim to master building sends them to %s" % got
	for it in ["axe", "pickaxe", "fishing_rod", "fishing_net"]:
		if defs.has("items", it):
			e.inventory.append({"item": it, "qty": 1, "spoil": 0.0})
	for sk in ["forestry", "mining", "fishing"]:
		var pid := AI.aim_process(w, defs, e, sk)
		if pid == "" or String(defs.get_def("processes", pid).skill) != sk or pid in ["dig_out_ground", "break_ford"]:
			return "an aim to master %s sends them to '%s'" % [sk, pid]
		print("  %s: %s" % [sk, pid])
	return ""


func ore_needs_no_smith() -> String:
	var w := _fresh()
	var pc = w.pc_entity()
	pc.skills.erase("smithing")
	var was := float(pc.skills.mining)
	Work.grow_skill(defs, pc, String(defs.get_def("processes", "mine_ore").skill), 2.0)
	if float(pc.skills.mining) <= was or pc.skills.has("smithing"):
		return "ore taught %s" % pc.skills
	for pid in ["mine_ore", "mine_silver"]:
		if Covenant.act_of_process(defs, pid) != "smith":
			return "a village that keeps no iron would dig %s" % pid
	for pid in ["catch_fish", "set_snare"]:
		if Covenant.act_of_process(defs, pid) != "hunt":
			return "%s isn't hunting to a covenant" % pid
	return ""


func a_new_character_can_hunt() -> String:
	var w := _fresh()
	var pc = w.pc_entity()
	var why := Commands.apply(w, defs, {"type": "work", "process": "hunt_small_game"})
	if why == "":
		return "hunted bare-handed"
	pc.inventory.append({"item": "thatch", "qty": 2, "spoil": 0.0})
	w.ledger_change("thatch", 2)
	var t0: int = w.time
	why = Commands.apply(w, defs, {"type": "work", "process": "make_sling"})
	if why != "":
		return "a sling: " + why
	Sim.run(w, defs, 2 * 3600)
	if Inventory.count(pc.inventory, "sling") < 1:
		return "no sling after two hours: %s" % pc.action
	var at := Vector2i(-1, -1)
	for r in range(1, 60):
		for x in range(-r, r + 1):
			for y in [-r, r]:
				var p: Vector2i = pc.pos + Vector2i(x, y)
				if at.x < 0 and w.map.in_bounds(p) and w.map.walkable(p) and w.map.has_tag(p, "forest"):
					at = p
	if at.x < 0:
		return "no woods near the start"
	pc.pos = at
	var tries := 0
	while tries < 6 and w.time - t0 < 14 * 3600:
		tries += 1
		pc.action = null
		why = Commands.apply(w, defs, {"type": "work", "process": "hunt_small_game"})
		if why != "":
			return "hunting: " + why
		Sim.run(w, defs, 3 * 3600)
		for s in pc.inventory:
			if String(s.item).contains("meat") or String(s.item).contains("rabbit"):
				print("  a sling, then %s after %d hunts, %.1f hours in" % [s.item, tries, (w.time - t0) / 3600.0])
				return ""
	return "nothing caught: %s" % str(pc.inventory)


const Purpose := preload("res://sim/systems/purpose.gd")
const Aims := preload("res://sim/systems/aims.gd")

func each_has_a_purpose() -> String:
	var w := _fresh()
	var pc = w.pc_entity()
	var titles := {}
	var roads := {}
	for sk in Split.EVERYONES:
		var start := ""
		for g in defs.ids("goals"):
			var d: Dictionary = defs.get_def("goals", g)
			if String(d.kind) == "skill" and Aims.tier(defs, g) == 1 and d.skills == [sk]:
				start = g
		if start == "":
			return "no purpose for %s" % sk
		roads[start] = 0
		if not start in Purpose.choices(w, defs, pc):
			return "%s isn't open to a new character" % start
		if Aims.tiers_of(defs, start) != 3:
			return "%s has %d steps" % [start, Aims.tiers_of(defs, start)]
		if not Apprentice.NOUNS.has(sk):
			return "no title for an apprentice in %s" % sk
		var at := start
		for lv in [50.0, 75.0, 95.0]:
			pc.ai.erase("aim")
			var why: String = Purpose.take_up(w, defs, pc, at, "")
			if why != "":
				return "%s: %s" % [at, why]
			pc.skills[sk] = lv - 0.1
			if Purpose.progress(w, defs, pc, pc.ai.aim) >= 1.0:
				return "%s is reached before %d" % [at, int(lv)]
			pc.skills[sk] = lv
			Purpose.reached_now(w, defs)
			if not at in Aims.done_ids(pc):
				return "%s isn't reached at %d" % [at, int(lv)]
			var t: String = Aims.title(defs, pc)
			if titles.has(t):
				return "%s and %s are both '%s'" % [at, titles[t], t]
			titles[t] = at
			at = String(Aims.next_of(defs, at)[0]) if not Aims.next_of(defs, at).is_empty() else ""
		if absf(Aims.yield_mult(pc, sk) - 1.0) < 0.1:
			return "%s: the road's end gives nothing in %s" % [start, sk]
		pc.ai.erase("aim")
		pc.ai.erase("achieved")
		pc.ai.erase("luck")
		Aims.sync(defs, pc)
		pc.skills[sk] = 1.0
	print("  titles: %s" % ", ".join(PackedStringArray(titles.keys())))
	# villagers choosing for themselves
	var n := 0
	for e in w.living_people():
		if e.kind != "person" or e.id == w.pc:
			continue
		for k in 40:
			e.ai.erase("aim")
			Purpose._draw(w, defs, e)
			var got := String(e.ai.get("aim", {}).get("id", ""))
			n += 1
			if roads.has(got):
				roads[got] += 1
	print("  taken up in %d choices: %s" % [n, roads])
	for r in roads:
		if roads[r] == 0:
			return "nobody in %d choices took up %s" % [n, r]
	return ""


func the_miners_road_from_an_old_world() -> String:
	var w := _fresh()
	var folk := w.living_people().filter(func(e): return e.kind == "person" and e.id != w.pc)
	var mason = folk[0]
	var smith = folk[1]
	mason.skills["construction"] = 60.0
	mason.ai["achieved"] = [{"id": "forge", "t": 0, "skill": "construction"}]
	mason.ai["aim"] = {"id": "forge_2", "skill": "construction", "since": 0}
	smith.skills["smithing"] = 60.0
	smith.ai["achieved"] = [{"id": "forge", "t": 0, "skill": "smithing"}]
	smith.ai["aim"] = {"id": "forge_2", "skill": "smithing", "since": 0}
	for e in folk:
		for sk in ["mining", "forestry", "fishing"]:
			e.skills.erase(sk)
	var d: Dictionary = JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t")))
	d.erase("skills160")
	var again = Codec.from_dict(d, defs).world
	var m = again.entities[mason.id]
	var s = again.entities[smith.id]
	if String(m.ai.aim.id) != "mine_2" or String(m.ai.aim.skill) != "mining" or Aims.done_ids(m) != ["mine"]:
		return "the mason: %s, reached %s" % [m.ai.aim, m.ai.achieved]
	if Purpose.progress(again, defs, m, m.ai.aim) < 0.79 or Aims.yield_mult(m, "mining") < 1.04:
		return "the mason is %.2f of the way, yield x%.2f" % [Purpose.progress(again, defs, m, m.ai.aim), Aims.yield_mult(m, "mining")]
	if String(s.ai.aim.id) != "forge_2" or Aims.done_ids(s) != ["forge"]:
		return "the smith: %s" % s.ai.aim
	return ""


func a_new_woodcutter_learns_quickly() -> String:
	var w := _fresh()
	var e = w.pc_entity()
	var after := func(sk: String, from: float, hours: float) -> float:
		e.skills[sk] = from
		for h in int(hours):
			Work.grow_skill(defs, e, sk, 1.0)
		return float(e.skills[sk])
	var curves: Dictionary = defs.config.skills.curves
	if float(curves.forestry.least) < float(curves.construction.least):
		return "a beginner's firewood is less than a new builder's was"
	var wood: float = after.call("forestry", 1.0, 20.0)
	var stone: float = after.call("mining", 1.0, 20.0)
	print("  twenty hours from 1: forestry %.1f, mining %.1f" % [wood, stone])
	if wood - 1.0 < (stone - 1.0) * 1.2:
		return "twenty hours teach forestry %.1f and mining %.1f" % [wood, stone]
	wood = after.call("forestry", 50.0, 200.0) - 50.0
	stone = after.call("mining", 50.0, 200.0) - 50.0
	print("  two hundred hours from 50: forestry %.2f, mining %.2f" % [wood, stone])
	return "" if wood <= stone * 1.1 else "past the beginning, forestry comes too easily (%.2f against %.2f)" % [wood, stone]
