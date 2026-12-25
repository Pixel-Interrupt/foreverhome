extends SceneTree
## 0.95, Oaksinging (sim/systems/oaksong.gd, data/processes/sung.json): a taught art that sings
## wood. Taught-gated; the stump song makes a young tree; sung works graded, costing rest and
## straining the land; villagers sing stumps and arm themselves (a no-iron covenant village too);
## every new map has someone who knows it; an older world's maps each get one teacher, once, also
## after a save and reload; the Oaksung Glaive takes both hands; the Oaksung longbow is sung,
## shoots a tile further than a longbow, and Arms ranks it above the longbow. 0.95 (the designer,
## 2026-12-20): a sung work wants a living tree beside the singer, no poles, and the song takes the
## tree: its tile forest floor with a young tree on it, the singer's, which grows back into woods
## only if tended; villagers walk to a tree first (the bubble, the hourly tier, the day step); a
## reload mid-song goes on the same.
## tests/test_oak095.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...`; `-- --playtest <world.json>` (its atlas.json and maps/ beside it).

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Saplings := preload("res://sim/systems/saplings.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Places := preload("res://sim/systems/places.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const AI := preload("res://sim/systems/ai.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")

var defs: Defs
var playtest := ""
var out_dir := ""


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true   # 0.99 (nature_jitter): these count exact days
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	out_dir = ProjectSettings.globalize_path("user://check_oak095")
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	for name in ["sung_things_are_gifts", "taught_and_gated", "the_stump_song_makes_a_planting", "works_are_graded_and_cost_rest_and_strain",
			"the_glaive_takes_both_hands", "the_oaksung_longbow", "villagers_sing_stumps", "villagers_arm_themselves",
			"a_no_iron_village_arms_with_sung_weapons", "every_new_map_has_a_teacher", "an_old_world_is_taught_once",
			"a_gear_song_wants_a_living_tree", "the_song_takes_the_tree", "the_young_tree_wants_tending",
			"a_villager_walks_to_a_tree_to_sing", "a_reload_mid_song_goes_on_the_same", "the_designers_world", "a_cut_thicket_is_no_stump", "a_song_costs_a_fitting_need_too"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 9 * Clock.HOUR   # spring, by day
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _knowers(w: World) -> Array:
	return w.living_people().filter(func(e): return e.skills.has(Oaksong.SKILL))


## A forest tile near `from` with nothing on it, felled (a stump), and its tile.
func _stump(w: World, from: Vector2i) -> Vector2i:
	for r in range(1, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := from + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.terrain_at(p) == "forest" and w.map.walkable(p) and w.structure_at(p) == null and not w.built_over(p):
					if not w.depleted.has("fell_timber"):
						w.depleted["fell_timber"] = {}
					w.depleted["fell_timber"][p] = w.time + 30 * Clock.DAY
					return p
	return Vector2i(-1, -1)


## A living tree near `from` (woods, nothing on it, not felled, cut over, or chopped) with open,
## walkable ground beside it: [the tile to stand on, the tree]; [(-1, -1), (-1, -1)] if none.
func _tree(w: World, from: Vector2i) -> Array:
	for r in range(1, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := from + Vector2i(dx, dy)
				if not w.map.in_bounds(t) or w.map.terrain_at(t) != "forest" or w.structure_at(t) != null or w.built_over(t):
					continue
				if ["fell_timber", "cut_poles", "chop_firewood"].any(func(pid): return Work.depleted(w, t, pid)):
					continue
				for off in Work.AROUND:
					var q: Vector2i = t + off
					if off != Vector2i.ZERO and w.map.in_bounds(q) and w.map.walkable(q) and w.structure_at(q) == null and not w.built_over(q):
						return [q, Oaksong.tree_beside(w, defs, q)]
	return [Vector2i(-1, -1), Vector2i(-1, -1)]


## A walkable tile near `from` with no living tree beside it (nor on it).
func _treeless(w: World, from: Vector2i) -> Vector2i:
	for r in range(0, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := from + Vector2i(dx, dy)
				if w.map.in_bounds(q) and w.map.walkable(q) and w.structure_at(q) == null and Oaksong.tree_beside(w, defs, q) == null:
					return q
	return Vector2i(-1, -1)


func _run(w: World, seconds: int) -> void:
	var stop := w.time + seconds
	while w.time < stop:
		Sim.step(w, defs)


## 0.99 (gift_oaksung; the designer couldn't give oaksung things to a healer they were courting): a sung
## work is a made thing, a gift, though it takes no materials; the stump song's planting is not an item.
func sung_things_are_gifts() -> String:
	var Kindness = load("res://sim/systems/kindness.gd")
	for it in ["ironwood_spear", "bark_armour", "heartwood_mace"]:
		if not Kindness.giftable(defs, it):
			return "%s can't be given" % it
	if Kindness.giftable(defs, "berries") or Kindness.giftable(defs, "firewood"):
		return "gathered things still aren't gifts"
	return ""


func taught_and_gated() -> String:
	var sk: Dictionary = defs.get_def("skills", Oaksong.SKILL)
	if not bool(sk.get("taught_gated", false)):
		return "not taught-gated"
	var w := _world()
	var pc = w.pc_entity()
	pc.skills.erase(Oaksong.SKILL)
	pc.inventory.append({"item": "poles", "qty": 4, "spoil": 0.0})
	var p := _stump(w, pc.pos)
	pc.pos = p
	var why := String(Work.check(w, defs, pc, Oaksong.STUMP).why)
	if not why.contains("taught"):
		return "the stump song without the skill: %s" % why
	why = String(Work.check(w, defs, pc, "sing_heartwood_mace").why)
	if not why.contains("taught") and not why.contains("oaksinging 1"):
		return "a mace without the skill: %s" % why
	pc.skills[Oaksong.SKILL] = 1.0
	pc.pos = _tree(w, p)[0]
	why = String(Work.check(w, defs, pc, "sing_ironwood_spear").why)
	if not why.contains("oaksinging 2"):
		return "the spear at level 1: %s" % why
	if Work.check(w, defs, pc, "sing_heartwood_mace").why != "":
		return "a mace at level 1: %s" % Work.check(w, defs, pc, "sing_heartwood_mace").why
	pc.needs["rest"] = 30.0
	why = String(Work.check(w, defs, pc, "sing_heartwood_mace").why)
	if not why.begins_with("Too worn"):
		return "worn out, singing: %s" % why
	return ""


func the_stump_song_makes_a_planting() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[Oaksong.SKILL] = 1.0
	pc.needs["rest"] = 100.0
	var home := Places.home_id(w, pc)
	var a: Rect2i = Places.area(w, home)
	var p := _stump(w, a.position + a.size / 2)
	if p.x < 0:
		return "no forest by home"
	pc.pos = p
	var place := Strain.place_of(w, defs, pc)
	var s0 := Strain.strain_of(w, place)
	var why := Commands.apply(w, defs, {"type": "work", "process": Oaksong.STUMP, "repeat": false})
	if why != "":
		return "refused: %s" % why
	_run(w, 40 * 60)
	var s = w.structure_at(p)
	if s == null or String(s.type) != "young_tree":
		return "no young tree at the stump (%s)" % [s]
	if Work.depleted(w, p, "fell_timber"):
		return "the stump is still marked felled"
	if w.map.terrain_at(p) != "forest_floor":
		return "the young tree stands on %s, not forest floor (the grown wood drawn under it)" % w.map.terrain_at(p)
	if int(s.get("by", -1)) != pc.id:
		return "not planted by the singer"
	if float(pc.needs.rest) > 92.0:
		return "rest not paid: %.1f" % float(pc.needs.rest)
	if place != "" and Strain.strain_of(w, place) <= s0:
		return "no strain on %s" % place
	if not w.events.any(func(ev): return String(ev.kind) == Oaksong.SANG):
		return "no sang_stump event"
	w.time = (3 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR   # winter: the wood sleeps
	var q := _stump(w, p)
	pc.pos = q
	if not String(Work.check(w, defs, pc, Oaksong.STUMP).why).begins_with("Only in"):
		return "sung in winter: %s" % Work.check(w, defs, pc, Oaksong.STUMP).why
	return ""


func works_are_graded_and_cost_rest_and_strain() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[Oaksong.SKILL] = 30.0
	var place := Strain.place_of(w, defs, pc)
	var grades := {}
	var rest_lost := 0.0
	var s0 := Strain.strain_of(w, place)
	for k in 30:
		pc.needs["rest"] = 100.0
		pc.inventory = []
		Work._complete(w, defs, pc, "sing_ironwood_spear", null)   # (no tree named: the grades and the price alone)
		rest_lost += 100.0 - float(pc.needs.rest)
		for st in pc.inventory:
			if String(st.item) == "ironwood_spear":
				var g := int(st.get("q", 0))
				grades[g] = int(grades.get(g, 0)) + 1
	if grades.size() < 2 or not grades.has(1) and not grades.has(2):
		return "no good or fine work at level 30: %s" % [grades]
	if absf(rest_lost / 30.0 - 15.0) > 6.0:
		return "rest a round %.1f (data 15)" % (rest_lost / 30.0)
	if place != "" and Strain.strain_of(w, place) <= s0:
		return "the land not strained"
	var sp: Dictionary = defs.get_def("items", "ironwood_spear").weapon
	var ir: Dictionary = defs.get_def("items", "iron_spear").weapon
	if String(sp.damage) != String(ir.damage) or int(sp.get("range", 1)) != int(ir.get("range", 1)):
		return "the ironwood spear isn't an iron spear's match"
	print("  (grades over 30 spears at Oaksinging 30: %s)" % [grades])
	return ""


## A pack replaced, the world's ledger kept (its checks are on).
func _pack(w: World, e, stacks: Array) -> void:
	for st in e.inventory:
		w.ledger_change(String(st.item), -int(st.qty))
	e.inventory = stacks
	for st in stacks:
		w.ledger_change(String(st.item), int(st.qty))


func the_glaive_takes_both_hands() -> String:
	if defs.has("items", "heartwood_greatsword") or defs.has("processes", "sing_heartwood_greatsword"):
		return "the old heartwood greatsword is still in the data"
	var gd: Dictionary = defs.get_def("items", "oaksung_glaive")
	if String(gd.label) != "Oaksung Glaive" or String(defs.get_def("processes", "sing_oaksung_glaive").label) != "Sing an Oaksung Glaive":
		return "named '%s', sung by '%s'" % [gd.label, defs.get_def("processes", "sing_oaksung_glaive").label]
	if String(gd.get("look", {}).get("shape", "")) != "glaive" or String(gd.icon) != "FH_oaksung_glaive":
		return "not drawn as a glaive: %s, %s" % [gd.get("look"), gd.icon]
	var w := _world()
	var pc = w.pc_entity()
	pc.inventory = [{"item": "oaksung_glaive", "qty": 1, "spoil": 0.0}, {"item": "shield", "qty": 1, "spoil": 0.0}]
	pc.stance = {"intent": "aggressive", "method": "melee"}
	var h := Arms.hand(defs, pc, "melee")
	if String(h.get("item", "")) != "oaksung_glaive":
		return "Aggressive doesn't take up the glaive: %s" % [h]
	if Arms.shield_held(defs, pc, "melee"):
		return "a shield beside a two-handed glaive"
	var gs: Dictionary = defs.get_def("items", "greatsword").weapon
	var hs: Dictionary = gd.weapon
	if String(gs.damage) != String(hs.damage) or int(hs.get("hands", 1)) != 2 or not "cleave" in hs.get("traits", []):
		return "not a greatsword's match: %s" % [hs]
	if float(gd.weight) >= float(defs.get_def("items", "greatsword").weight):
		return "no lighter than iron"
	var sp: Dictionary = defs.get_def("processes", "sing_oaksung_glaive")
	if String(sp.recipe) != "learned" or int(sp.requires.skill_level) != 6:
		return "the glaive's song isn't learned at Oaksinging 6"
	return ""


func the_oaksung_longbow() -> String:
	var ob: Dictionary = defs.get_def("items", "oaksung_longbow")
	var lb: Dictionary = defs.get_def("items", "longbow")
	var ow: Dictionary = ob.weapon
	var lw: Dictionary = lb.weapon
	if String(ow.kind) != "ranged" or String(ow.damage) != String(lw.damage) or int(ow.range) != 9 or int(ow.range) <= int(lw.range) or int(ow.get("hands", 1)) != 2 or float(ob.weight) >= float(lb.weight):
		return "not a little better than a longbow: %s (%.1f) against %s (%.1f)" % [ow, float(ob.weight), lw, float(lb.weight)]
	if Arms.RANGED_LADDER.find("oaksung_longbow") != 0 or Arms.RANGED_LADDER.find("longbow") != 1:
		return "the ladder: %s" % [Arms.RANGED_LADDER]
	# Sung: Oaksinging 4, its recipe learned (as the longbow's is), poles and a hide, no iron.
	var w := _world()
	var pc = w.pc_entity()
	var pid := "sing_oaksung_longbow"
	var pd: Dictionary = defs.get_def("processes", pid)
	if not pd.has("sung") or String(pd.recipe) != String(defs.get_def("processes", "make_longbow").recipe) or int(pd.requires.skill_level) != 4:
		return "the song: %s" % [pd]
	if pd.inputs.any(func(i): return String(i.item) == "iron") or Covenant.act_of_process(defs, pid) != "":
		return "iron in it, or a covenant act"
	pc.skills[Oaksong.SKILL] = 4.0
	for k in pc.needs:
		pc.needs[k] = 100.0
	_pack(w, pc, [{"item": "hide", "qty": 1, "spoil": 0.0}])
	var bt: Array = _tree(w, pc.pos)
	pc.pos = bt[0]
	if not Work.check(w, defs, pc, pid).why.begins_with("Not known yet"):
		return "sung without the recipe: '%s'" % Work.check(w, defs, pc, pid).why
	Knowledge.learn(w, defs, pc, "process:" + pid, "taught")
	if Work.check(w, defs, pc, pid).why != "":
		return "at Oaksinging 4 with the recipe, refused: %s" % Work.check(w, defs, pc, pid).why
	if Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false}) != "":
		return "the work command refuses it"
	_run(w, int(pd.labour_minutes) * 60 + 2 * Clock.HOUR)
	if Inventory.count(pc.inventory, "oaksung_longbow") != 1:
		return "no Oaksung longbow sung (%s)" % [pc.action]
	if Inventory.count(pc.inventory, "hide") != 0 or Inventory.count(pc.inventory, "poles") != 0:
		return "the hide not taken, or poles about: %s" % [pc.inventory]
	var bt1 := _sung_at(w, pid)
	var ys = w.structure_at(bt1)
	if ys == null or String(ys.type) != "young_tree" or int(ys.get("by", -1)) != pc.id or w.map.terrain_at(bt1) != "forest_floor" or maxi(absi(bt1.x - bt[0].x), absi(bt1.y - bt[0].y)) > 1:
		return "the tree sung isn't a young tree of the singer's on forest floor beside them: %s on %s" % [ys, w.map.terrain_at(bt1)]
	# Ranked above the longbow: carried beside one, both plain, it is the one taken up, whatever the pack's order.
	pc.inventory = [{"item": "longbow", "qty": 1, "spoil": 0.0}, {"item": "oaksung_longbow", "qty": 1, "spoil": 0.0}]
	pc.stance = {"intent": "aggressive", "method": "ranged"}
	var h := Arms.hand(defs, pc, "ranged")
	if String(h.get("item", "")) != "oaksung_longbow":
		return "with a longbow beside it, %s is taken up" % [h]
	pc.inventory.reverse()
	Arms._hand_memo.clear()
	if String(Arms.hand(defs, pc, "ranged").get("item", "")) != "oaksung_longbow":
		return "the pack's order decides it"
	var order := Arms.ranged_order(defs, pc)
	if order.find("oaksung_longbow") > order.find("longbow"):
		return "ranked below the longbow: %s" % [order]
	# A nimble villager oaksinger who knows the song sings one to arm with.
	var v = _villager(w)
	v.skills[Oaksong.SKILL] = 4.0
	v.skills["ranged"] = 8.0
	v.attributes["dexterity"] = 16
	v.ai[Knowledge.RECIPES] = [pid]
	v.inventory = [{"item": "hide", "qty": 1, "spoil": 0.0}]
	v.stance = {"intent": "aggressive", "method": "ranged"}
	if not Arms.ranged_minded(v):
		return "the villager isn't nimble"
	var want := Arms.want(defs, v, [], "spring")
	if String(want.get("item", "")) != "oaksung_longbow" or String(want.get("pid", "")) != pid:
		return "unarmed, a nimble oaksinger wants %s" % [want]
	v.inventory.append({"item": "bow", "qty": 1, "spoil": 0.0})
	v.inventory.append({"item": "club", "qty": 1, "spoil": 0.0})
	Arms._hand_memo.clear()
	want = Arms.want(defs, v, [], "spring")
	if String(want.get("item", "")) != "oaksung_longbow":
		return "with a bow, a nimble oaksinger wants %s" % [want]
	print("  (sung in %.1f h; ranged order %s)" % [float(pd.labour_minutes) / 60.0, order])
	return ""


func _villager(w: World):
	for e in w.living_people():
		if e.id != w.pc and Places.home_id(w, e) == Places.home_id(w, w.pc_entity()):
			return e
	return null


func villagers_sing_stumps() -> String:
	var w := _world()
	var v = _villager(w)
	if v == null:
		return "no housemate"
	v.skills[Oaksong.SKILL] = 2.0
	v.needs["rest"] = 100.0
	var home := Places.home_id(w, v)
	var a: Rect2i = Places.area(w, home)
	var want: Dictionary = defs.get_def("structures", "young_tree").grows.want
	var was = want.a_head
	want["a_head"] = 1000   # (the household wants woods: more than stand about it)
	var p := _stump(w, a.position + a.size / 2)
	var msg := ""
	var ch := Saplings.chore(w, defs, v)
	if not ch.has("sing"):
		msg = "the chore isn't the stump song: %s" % [ch]
	else:
		v.pos = p
		Saplings.act(w, defs, v, ch)
		if v.action == null or String(v.action.get("process", "")) != Oaksong.STUMP:
			msg = "beside the stump, not singing: %s" % [v.action]
	if msg == "":
		v.action = null
		var used := Saplings.member_day(w, defs, v, 4.0, {})
		var s = w.structure_at(p)
		if used <= 0.0 or s == null or String(s.type) != "young_tree":
			msg = "the day step sang nothing (%.2f h, %s)" % [used, s]
	want["a_head"] = was
	return msg


func villagers_arm_themselves() -> String:
	var w := _world()
	var v = _villager(w)
	v.skills[Oaksong.SKILL] = 3.0
	v.skills["melee"] = 6.0   # (a close fighter: the nimble go on to a sling first)
	v.inventory = []
	v.pos = _tree(w, v.pos)[0]
	v.stance = {"intent": "aggressive", "method": "melee"}
	var want := Arms.want(defs, v, [], "spring")
	if not String(want.get("item", "")) in Oaksong.SUNG_ARMS:
		return "unarmed, an oaksinger wants %s" % [want]
	if Work.check(w, defs, v, String(want.pid)).why != "":
		return "can't sing it: %s" % Work.check(w, defs, v, String(want.pid)).why
	v.inventory.append({"item": String(want.item), "qty": 1, "spoil": 0.0})
	var next := Arms.want(defs, v, [], "spring")
	if String(next.get("item", "")) != "bark_armour":
		return "armed, no bark armour wanted: %s" % [next]
	return ""


func a_no_iron_village_arms_with_sung_weapons() -> String:
	var w := _world()
	var v = _villager(w)
	var pe = w.entities[int(w.place_ids[Places.home_id(w, v)])]
	pe.ai[Covenant.KEY] = {"id": "no_iron"}
	v.skills[Oaksong.SKILL] = 3.0
	v.skills["smithing"] = 5.0
	for pid in ["sing_heartwood_mace", "sing_ironwood_spear", "sing_bark_armour", "sing_oaksung_longbow", "sing_oaksung_glaive", Oaksong.STUMP]:
		if Covenant.act_of_process(defs, pid) != "":
			return "%s breaks a covenant (%s)" % [pid, Covenant.act_of_process(defs, pid)]
	if Covenant.act_of_process(defs, "forge_maul") != "smith":
		return "forging isn't the no-iron act"
	v.inventory = []
	v.pos = _tree(w, v.pos)[0]
	var want := Arms.want(defs, v, [], "spring")
	if not String(want.get("item", "")) in Oaksong.SUNG_ARMS or Work.check(w, defs, v, String(want.pid)).why != "":
		return "the no-iron village's oaksinger doesn't sing a weapon: %s" % [want]
	return ""


func every_new_map_has_a_teacher() -> String:
	for sd in [3, 11]:
		var w := World.new()
		w.found(defs, sd, "2026-01-01T00:00:00Z", true, {"map": "made"})
		w._defs = defs
		var k := _knowers(w).filter(func(e): return float(e.skills[Oaksong.SKILL]) >= Oaksong.TEACH_LEVEL)
		if k.is_empty():
			return "seed %d: nobody can teach Oaksinging" % sd
		print("  (seed %d: %s)" % [sd, ", ".join(k.map(func(e): return "%s of %s" % [e.name, Places.home_id(w, e)]))])
	var w2 := _world(5)
	if _knowers(w2).size() != 1:
		return "the hand-made map: %d know it" % _knowers(w2).size()
	return ""


func an_old_world_is_taught_once() -> String:
	var w := _world()
	for e in w.living_people():
		e.skills.erase(Oaksong.SKILL)
	var d := Codec.to_dict(w, defs, "0.94.0")
	if not d.has("oak095"):
		return "the save carries no stamp"
	d.erase("oak095")
	var w1: World = Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs).world
	var k1 := _knowers(w1)
	if k1.size() != 1:
		return "on load %d know it" % k1.size()
	var who: int = k1[0].id
	var d2 := Codec.to_dict(w1, defs, "0.95.0")
	var w2: World = Codec.from_dict(JSON.parse_string(JSON.stringify(d2)), defs).world
	if _knowers(w2).size() != 1 or _knowers(w2)[0].id != who:
		return "reloaded: %d know it" % _knowers(w2).size()
	w2.entities[who].skills.erase(Oaksong.SKILL)   # (the stamp holds: nobody else is taught; the map's own Maud gets back what the map lists, Magic.populate_map)
	var taught := func(ww): return ww.events.filter(func(ev): return String(ev.kind) == "learned" and String(ev.data.get("how", "")) == "map").size()
	var w3: World = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w2, defs, "0.95.0"))), defs).world
	if taught.call(w3) != taught.call(w2) or _knowers(w3).any(func(e): return e.id != who):
		return "taught again under the stamp"
	print("  (taught %s, of %s)" % [k1[0].name, Places.home_id(w1, k1[0])])
	return ""


## 0.95 (the designer, 2026-12-20): no poles; a living tree beside the singer, in season.
func a_gear_song_wants_a_living_tree() -> String:
	for pid in ["sing_heartwood_mace", "sing_ironwood_spear", "sing_bark_armour", "sing_oaksung_longbow", "sing_oaksung_glaive"]:
		var d: Dictionary = defs.get_def("processes", pid)
		if not d.get("sings_tree", false) or d.inputs.any(func(i): return String(i.item) in ["poles", "firewood"]):
			return "%s still wants poles, or no tree: %s" % [pid, d.inputs]
		if d.requires.get("season", []) != defs.get_def("processes", Oaksong.STUMP).requires.season:
			return "%s's seasons aren't the stump song's" % pid
		var hide: bool = d.inputs.any(func(i): return String(i.item) == "hide")
		if hide != (pid in ["sing_oaksung_longbow", "sing_oaksung_glaive"]):
			return "%s: hide %s" % [pid, hide]
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[Oaksong.SKILL] = 3.0
	pc.needs["rest"] = 100.0
	_pack(w, pc, [])
	pc.pos = _treeless(w, pc.pos)
	var why := String(Work.check(w, defs, pc, "sing_heartwood_mace").why)
	if why != Oaksong.TREE_WHY:
		return "with no tree beside: '%s'" % why
	var bt: Array = _tree(w, pc.pos)
	if bt[0].x < 0:
		return "no woods"
	pc.pos = bt[0]
	if Work.check(w, defs, pc, "sing_heartwood_mace").why != "":
		return "beside a living tree, empty-handed, refused: %s" % Work.check(w, defs, pc, "sing_heartwood_mace").why
	# every tree round felled, cut over, or chopped: nothing living beside
	for off in Work.AROUND:
		var q: Vector2i = bt[0] + off
		if w.map.terrain_at(q) == "forest":
			var pid: String = ["fell_timber", "cut_poles", "chop_firewood"][absi(off.x + 3 * off.y) % 3]
			if not w.depleted.has(pid):
				w.depleted[pid] = {}
			w.depleted[pid][q] = w.time + 30 * Clock.DAY
	if String(Work.check(w, defs, pc, "sing_heartwood_mace").why) != Oaksong.TREE_WHY:
		return "beside felled and cut-over woods: '%s'" % Work.check(w, defs, pc, "sing_heartwood_mace").why
	if Oaksong.tree_ok(w, defs, bt[1]):
		return "a felled tree counts as living"
	# a berry thicket is not a tree
	for id in defs.ids("terrain"):
		if id != "forest" and "forest" in defs.get_def("terrain", id).get("tags", []) and Oaksong.woods_terrain(defs) == id:
			return "the woods are %s" % id
	# winter: no young tree can be set
	var w2 := _world()
	var pc2 = w2.pc_entity()
	pc2.skills[Oaksong.SKILL] = 3.0
	pc2.needs["rest"] = 100.0
	pc2.pos = _tree(w2, pc2.pos)[0]
	w2.time = (3 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR
	why = String(Work.check(w2, defs, pc2, "sing_heartwood_mace").why)
	if not why.begins_with("Only in"):
		return "sung in winter: '%s'" % why
	if Arms.can_make(defs, pc2, "heartwood_mace", [], "winter") != "" or Arms.can_make(defs, pc2, "heartwood_mace", [], "spring") == "":
		return "the arming's season: winter '%s', spring '%s'" % [Arms.can_make(defs, pc2, "heartwood_mace", [], "winter"), Arms.can_make(defs, pc2, "heartwood_mace", [], "spring")]
	return ""


## Sung beside a living tree: the work made from nothing carried, the tree's tile forest floor with
## a young tree on it, planted by the singer and tended from now; the made event says so; a second
## round takes another tree.
func the_song_takes_the_tree() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[Oaksong.SKILL] = 3.0
	for k in pc.needs:
		pc.needs[k] = 100.0
	_pack(w, pc, [])
	var home := Places.home_id(w, pc)
	var a: Rect2i = Places.area(w, home)
	var bt: Array = _tree(w, a.position + a.size / 2)
	pc.pos = bt[0]
	var t: Vector2i = bt[1]
	var worked0: int = w.entities[w.homestead].ai.get("worked", []).size()
	if Commands.apply(w, defs, {"type": "work", "process": "sing_heartwood_mace", "repeat": false}) != "":
		return "refused: %s" % Work.check(w, defs, pc, "sing_heartwood_mace").why
	_run(w, 70 * 60)
	if Inventory.count(pc.inventory, "heartwood_mace") != 1:
		return "no mace (%s)" % [pc.inventory]
	var s = w.structure_at(t)
	if s == null or String(s.type) != "young_tree":
		return "no young tree where the tree stood: %s" % [s]
	if int(s.get("by", -1)) != pc.id or not s.has("planted") or int(s.get("tended", -1)) != int(s.planted):
		return "the young tree isn't the singer's, planted and tended now: %s" % [s]
	if w.map.terrain_at(t) != "forest_floor" or w.entities[w.homestead].ai.get("worked", []).size() != worked0 + 1:
		return "the tile is %s (worked %d)" % [w.map.terrain_at(t), w.entities[w.homestead].ai.get("worked", []).size()]
	var ev: Array = w.events.filter(func(e): return String(e.kind) == "made" and String(e.data.get("process", "")) == "sing_heartwood_mace")
	if ev.is_empty() or ev[-1].data.get("tree", []) != [t.x, t.y]:
		return "the made event names no tree: %s" % [ev]
	var EventText = load("res://view/event_text.gd")
	var line: String = EventText.line(ev[-1], w, defs)
	if not line.contains("sapling"):
		return "the event's words: %s" % line
	if Saplings.owner(w, s) != home:
		return "the young tree is reckoned to '%s', not %s" % [Saplings.owner(w, s), home]
	# beside it still: a second song takes another tree, or says there's none
	var nb = Oaksong.tree_beside(w, defs, pc.pos)
	if nb == t:
		return "the young tree counts as a living tree"
	print("  (sang at %s: %s; %s)" % [t, w.map.terrain_at(t), line])
	return ""


## The young tree a song leaves is a planting like any: it wants tending; neglected it withers and
## the ground stays forest floor; tended to its days it is woods again; the household tends it.
func the_young_tree_wants_tending() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var v = _villager(w)
	var home := Places.home_id(w, v)
	var a: Rect2i = Places.area(w, home)
	var bt: Array = _tree(w, a.position + a.size / 2)
	var t: Vector2i = bt[1]
	var s: Dictionary = Oaksong.take_tree(w, defs, v, t)
	if s.is_empty():
		return "no young tree"
	if not Saplings.wants_tending(w, defs, s):
		return "it doesn't want tending"
	# the household tends it when it comes due (Saplings' own want)
	w.time += 6 * Clock.DAY
	if not Saplings.of_home(w, defs, home).has(s) or not Saplings.tending_due(w, defs, s):
		return "not among the household's plantings, or not due"
	var tc: Dictionary = Saplings.tend_chore(w, defs, v)
	if tc.is_empty():
		return "no tending chore for the household"
	# neglected through summer: it withers, and the woods don't come back
	w.time = (int(defs.config.calendar.season_days) + 2) * Clock.DAY + 13 * Clock.HOUR
	s["planted"] = w.time - 3 * Clock.DAY
	s["tended"] = w.time - 3 * Clock.DAY
	var died := false
	for day in 40:
		Saplings.day(w, defs)
		if w.structure_at(t) == null:
			died = true
			break
		w.time += Clock.DAY
	if not died:
		return "neglected 40 days of summer, it lives"
	if w.map.terrain_at(t) != "forest_floor":
		return "withered, the tile is %s" % w.map.terrain_at(t)
	if not w.events.any(func(e): return String(e.kind) == "planting_died" and int(e.data.get("x", -1)) == t.x and int(e.data.get("y", -1)) == t.y):
		return "no planting_died event"
	# another, tended to its days: woods again
	var bt2: Array = _tree(w, a.position + a.size / 2)
	var s2: Dictionary = Oaksong.take_tree(w, defs, pc, bt2[1])
	s2["planted"] = w.time - 121 * Clock.DAY
	s2["tended"] = w.time
	Saplings.day(w, defs)
	if w.structure_at(bt2[1]) != null or w.map.terrain_at(bt2[1]) != "forest":
		return "tended to its days, %s on %s" % [w.structure_at(bt2[1]), w.map.terrain_at(bt2[1])]
	return ""


## Villagers walk to a living tree to sing: the bubble walks there first and sings beside it; the
## hourly tier works its hours beside one and the tree is taken; the day step's bark armour takes one.
func a_villager_walks_to_a_tree_to_sing() -> String:
	var w := _world()
	var v = _villager(w)
	v.skills[Oaksong.SKILL] = 3.0
	v.skills["melee"] = 6.0
	for k in v.needs:
		v.needs[k] = 100.0
	_pack(w, v, [])
	v.stance = {"intent": "aggressive", "method": "melee"}
	var home := Places.home_id(w, v)
	var a: Rect2i = Places.area(w, home)
	v.pos = _treeless(w, a.position + a.size / 2)
	var want := Arms.want(defs, v, [], "spring")
	if not String(want.get("item", "")) in Oaksong.SUNG_ARMS:
		return "wants %s" % [want]
	v.action = null
	AI._arm(w, defs, v)
	var ts: Vector2i = Oaksong.tree_spot(w, defs, Oaksong.home_from(w, v))
	var dest = v.action.path[-1] if v.action != null and v.action.has("path") and not v.action.path.is_empty() else null
	if ts.x < 0 or dest == null or Vector2i(int(dest[0]), int(dest[1])) != ts:
		return "not walking to the tree (%s): %s" % [ts, v.action]
	v.action = null
	v.pos = ts
	AI._arm(w, defs, v)
	if v.action == null or String(v.action.get("process", "")) != String(want.pid):
		return "beside the tree, not singing: %s" % [v.action]
	# the hourly tier: the hours beside the tree nearest home, and the tree taken
	v.action = null
	v.pos = _treeless(w, a.position + a.size / 2)
	var t: Vector2i = Oaksong.tree_beside(w, defs, ts)
	for h in 6:
		Tiers._arm_hour(w, defs, v, a)
		if Inventory.count(v.inventory, String(want.item)) > 0:
			break
	if Inventory.count(v.inventory, String(want.item)) != 1:
		return "the hourly tier sang nothing: %s at %s" % [v.inventory, v.pos]
	var s = w.structure_at(t)
	if s == null or String(s.type) != "young_tree" or int(s.get("by", -1)) != v.id:
		return "the hourly tier's tree isn't a young tree of theirs: %s" % [s]
	# the day step: bark armour in autumn takes the tree nearest home
	w.time = (2 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR
	var pid := AI.clothing_process(defs, v, w)
	if pid != "sing_bark_armour":
		print("  (the day step's clothes are %s, not bark armour: asked straight)" % pid)
	var ts2: Vector2i = Oaksong.tree_spot(w, defs, Oaksong.home_from(w, v))
	var t2 = Oaksong.tree_beside(w, defs, ts2)
	if pid == "sing_bark_armour":
		var used: float = Chronicle._clothes(w, defs, v, 8.0, {}, {})
		if used <= 0.0 or Inventory.count(v.inventory, "bark_armour") != 1:
			return "the day step made no bark armour (%.2f h)" % used
		var s2 = w.structure_at(t2)
		if s2 == null or int(s2.get("by", -1)) != v.id:
			return "the day step took no tree: %s" % [s2]
	# out of season, or with no tree about, bark armour isn't the pick
	w.time = (3 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR
	if AI.clothing_process(defs, v, w) == "sing_bark_armour":
		return "bark armour picked in winter"
	return ""


## A song saved and reloaded half-way goes on the same: the tree taken at the same moment, the
## ground and the young tree identical.
func a_reload_mid_song_goes_on_the_same() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[Oaksong.SKILL] = 3.0
	for k in pc.needs:
		pc.needs[k] = 100.0
	_pack(w, pc, [])
	var bt: Array = _tree(w, pc.pos)
	pc.pos = bt[0]
	if Commands.apply(w, defs, {"type": "work", "process": "sing_bark_armour", "repeat": false}) != "":
		return "refused"
	_run(w, 50 * 60)
	var w2 := _reload(w)
	if _form(w) != _form(w2):
		return "the reloaded form differs"
	_run(w, 2 * Clock.HOUR)
	_run(w2, 2 * Clock.HOUR)
	if w.map.cells != w2.map.cells:
		return "the land went on differently"
	if _form(w) != _form(w2):
		return "the forms went on differently"
	var t := _sung_at(w2, "sing_bark_armour")   # (the tree beside them when the round ended: a villager may have cut the first meanwhile)
	var s = w2.structure_at(t)
	if s == null or String(s.type) != "young_tree" or w2.map.terrain_at(t) != "forest_floor" or maxi(absi(t.x - bt[0].x), absi(t.y - bt[0].y)) > 1:
		return "after the reload, %s on %s at %s (stood at %s)" % [s, w2.map.terrain_at(t), t, bt[0]]
	var w3 := _reload(w2)
	if w3.map.terrain_at(t) != "forest_floor" or w3.structure_at(t) == null:
		return "reloaded after: %s on %s" % [w3.structure_at(t), w3.map.terrain_at(t)]
	return ""


## Where the last round of `pid` took its tree (its made event's `tree`), or (-1, -1).
func _sung_at(w: World, pid: String) -> Vector2i:
	for k in range(w.events.size() - 1, -1, -1):
		var ev: Dictionary = w.events[k]
		if String(ev.kind) == "made" and String(ev.data.get("process", "")) == pid and ev.data.has("tree"):
			return Vector2i(int(ev.data.tree[0]), int(ev.data.tree[1]))
	return Vector2i(-1, -1)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


func _reload(w: World) -> World:
	var r = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func the_designers_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var src := playtest.get_base_dir()
	var d := out_dir.path_join("playtest")
	if DirAccess.dir_exists_absolute(d):
		for f in DirAccess.get_files_at(d.path_join("maps")):
			DirAccess.remove_absolute(d.path_join("maps").path_join(f))
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))
	DirAccess.make_dir_recursive_absolute(d.path_join("maps"))
	DirAccess.copy_absolute(playtest, d.path_join("world.json"))
	if FileAccess.file_exists(src.path_join("atlas.json")):
		DirAccess.copy_absolute(src.path_join("atlas.json"), d.path_join("atlas.json"))
	for f in DirAccess.get_files_at(src.path_join("maps")):
		DirAccess.copy_absolute(src.path_join("maps").path_join(f), d.path_join("maps").path_join(f))
	var st := Store.new(d)
	var r := st.load_world(defs)
	if r.world == null:
		return "load: %s" % r.get("fatal", "")
	var w: World = r.world
	var k := _knowers(w)
	if k.is_empty():   # (0.98: at least one: taught on since, a land comes to have more, as the designer's has)
		return "the live land (%s): %d know it" % [w.cell, k.size()]
	print("  (%s: %s of %s)" % [w.cell, k[0].name, Places.home_id(w, k[0])])
	var w2: World = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "0.95.0"))), defs).world
	if _knowers(w2).size() != k.size():
		return "the live land reloaded: %d know it" % _knowers(w2).size()
	var others := []
	for f in DirAccess.get_files_at(d.path_join("maps")):
		if f.ends_with(".json"):
			var key := f.get_basename().replace("_", ",")
			if key != String(w.cell):
				others.append(key)
	for key in others:
		var m = st.load_map(key, defs)
		if m.get("world") == null:
			return "load %s: %s" % [key, m]
		var mw: World = m.world
		var mk := _knowers(mw)
		if mk.is_empty():
			return "the land %s: %d know it" % [key, mk.size()]
		print("  (%s: %s of %s)" % [key, mk[0].name, Places.home_id(mw, mk[0])])
		var again: World = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(mw, defs, "0.95.0"))), defs).world
		if _knowers(again).size() != mk.size():
			return "the land %s reloaded: %d know it" % [key, _knowers(again).size()]
	_run(w2, 2 * Clock.HOUR)
	# 0.95 (gear from a living tree): the live land's oaksinger sings a mace beside the tree nearest home
	var o = _knowers(w2)[0]
	var ts: Vector2i = Oaksong.tree_spot(w2, defs, Oaksong.home_from(w2, o))
	if ts.x < 0:
		print("  (no living tree about %s's home)" % o.name)
		return ""
	o.pos = ts
	o.needs["rest"] = 100.0
	if Clock.season(w2.time, defs.config.calendar) == "winter":   # (the save pulled in winter: no singing till spring, by design)
		print("  (winter in the designer's world: the tree sleeps)")
		return ""
	var c := Work.check(w2, defs, o, "sing_heartwood_mace")
	if c.why != "":
		return "the live land's oaksinger can't sing beside a tree: %s" % c.why
	Work._complete(w2, defs, o, "sing_heartwood_mace", c.source)
	var yt = w2.structure_at(c.source)
	if yt == null or int(yt.get("by", -1)) != o.id or w2.map.terrain_at(c.source) != "forest_floor":
		return "the live land's tree: %s on %s" % [yt, w2.map.terrain_at(c.source)]
	var w4: World = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w2, defs, "0.95.0"))), defs).world
	if w4.structure_at(c.source) == null or w4.map.terrain_at(c.source) != "forest_floor":
		return "the live land's sung tree after a reload: %s on %s" % [w4.structure_at(c.source), w4.map.terrain_at(c.source)]
	print("  (%s sang a mace from the tree at %s, reckoned to %s)" % [o.name, c.source, Saplings.owner(w2, yt)])
	return ""


## The designer's world (2026-12-21: "sing the stump green works on more than just stumps"): a
## berry thicket is tagged forest, and one cut for firewood (or felled) was sung into a young tree
## over its bushes. The song wants a tree's stump in the woods; villagers look for one the same way.
func a_cut_thicket_is_no_stump() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[Oaksong.SKILL] = 1.0
	pc.needs["rest"] = 100.0
	var t := Vector2i(-1, -1)
	for r in range(1, 120):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r or t.x >= 0:
					continue
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.terrain_at(p) == "berry_thicket" and w.structure_at(p) == null and not w.built_over(p):
					t = p
	if t.x < 0:
		return "no berry thicket on the map"
	for pid in ["fell_timber", "chop_firewood"]:
		if not w.depleted.has(pid):
			w.depleted[pid] = {}
		w.depleted[pid][t] = w.time + 30 * Clock.DAY
	# stand beside it, with no woods' stump in reach
	var stand := Vector2i(-1, -1)
	for off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		if w.map.walkable(t + off) and w.structure_at(t + off) == null:
			stand = t + off
			break
	if stand.x < 0:
		return "nowhere to stand by the thicket"
	for pid in ["fell_timber", "chop_firewood", "cut_poles"]:
		for q in w.depleted.get(pid, {}).keys():
			if q != t and maxi(absi(q.x - stand.x), absi(q.y - stand.y)) <= 1:
				w.depleted[pid].erase(q)
	pc.pos = stand
	var c: Dictionary = Work.check(w, defs, pc, Oaksong.STUMP)
	if String(c.why) == "" and c.get("source") == t:
		return "the cut thicket at %s was offered as a stump" % [t]
	if Oaksong.sing(w, defs, pc, t).size() > 0:
		return "the thicket was sung into a young tree"
	if w.structure_at(t) != null:
		return "something stands on the thicket now"
	return ""


## 0.99 (oaksong_cost; designer 2026-12-22: "about a tenth of the rest price, on a need that fits the
## song"): each song pays a tenth of its rest from its own need as well (growing: water; light: warmth;
## weapons and armour: food), and is refused at that need's weak stage, as rest's.
func a_song_costs_a_fitting_need_too() -> String:
	var fits := {"sing_stump": "water", "sing_ironwood_spear": "food", "sing_bark_armour": "food", "sing_lantern_staff": "warmth", "wake_lantern": "warmth"}
	var w := _world()
	var pc = w.pc_entity()
	pc.skills[Oaksong.SKILL] = 30.0
	for pid in fits:
		var d: Dictionary = defs.get_def("processes", pid)
		var need: String = fits[pid]
		var sc: Array = Oaksong.second_cost(w, defs, pc, d)
		if sc.is_empty() or String(sc[0]) != need:
			return "%s: its second need should be %s: %s" % [pid, need, sc]
		var rest := Oaksong.rest_cost(w, defs, pc, d)
		if absf(float(sc[1]) - rest * 0.1) > 0.001:
			return "%s: a tenth of its rest (%.1f), got %.2f" % [pid, rest, float(sc[1])]
		for n in ["rest", "water", "food", "warmth"]:
			pc.needs[n] = 100.0
		Oaksong.paid(w, defs, pc, d)
		if absf(100.0 - float(pc.needs[need]) - float(sc[1])) > 0.001 or absf(100.0 - float(pc.needs.rest) - rest) > 0.001:
			return "%s: paid %.2f %s and %.2f rest, not %.2f and %.2f" % [pid, 100.0 - float(pc.needs[need]), need, 100.0 - float(pc.needs.rest), float(sc[1]), rest]
		for n in ["water", "food", "warmth"]:
			if n != need and float(pc.needs[n]) != 100.0:
				return "%s: took %s too" % [pid, n]
		# at the need's weak stage, refused in words; rested, but not refused for rest
		pc.needs["rest"] = 100.0
		var floor: float = Magic.weak_floor(defs.get_def("needs", need))
		pc.needs[need] = floor + float(sc[1]) * 0.5
		var why := Oaksong.refusal(w, defs, pc, d)
		if not why.begins_with("Too ") or not why.contains(need):
			return "%s: at the weak stage of %s it should be refused: '%s'" % [pid, need, why]
		pc.needs[need] = 100.0
		if Oaksong.refusal(w, defs, pc, d) != "":
			return "%s: rested and fed it should sing" % pid
	# a path through the woods: water, a tenth of 3
	var pk: Dictionary = defs.get_def("paths", "forest_path")
	var ps: Array = Oaksong.second_cost(w, defs, pc, pk)
	if ps.is_empty() or String(ps[0]) != "water":
		return "the forest path's song should cost water: %s" % [ps]
	return ""
