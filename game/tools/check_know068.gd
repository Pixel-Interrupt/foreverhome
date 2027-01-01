extends SceneTree
## 0.68: the knowledge model (sim/systems/knowledge.gd): skills are separate from knowledge.
## tests/test_know068.py runs it; "ALL PASS" or "FAILED n". `--playtest <world file>` for the
## old-world scenarios (the player's world17); names after it run only those.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Work := preload("res://sim/systems/work.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Social := preload("res://sim/systems/social.gd")
const Unmake := preload("res://sim/systems/unmake.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Textiles := preload("res://sim/systems/textiles.gd")
const AI := preload("res://sim/systems/ai.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Places := preload("res://sim/systems/places.gd")
const Requests := preload("res://sim/systems/requests.gd")
const EventText := preload("res://view/event_text.gd")

var defs: Defs
var playtest := ""

# The designer's defaults (round D) and the data ids they are (`recipe: "default"`, or no plan).
const DEFAULT_MAKE := {
	"stone axe": ["make_stone_axe"], "stone pick": ["make_stone_pickaxe"], "stone hoe": ["make_stone_hoe"],
	"stone sickle": ["make_stone_sickle"], "club": ["make_club"], "sling": ["make_sling"], "spear": ["make_spear"],
	"torch": ["make_torches"], "reed cape": ["weave_reed_cape"], "hide cloak": ["sew_hide_cloak"],
	"cook": ["cook_mushroom_stew", "cook_fish", "cook_meat", "cook_eggs", "cook_porridge"],
	"dry": ["dry_berries", "dry_mushrooms", "dry_fish", "dry_meat"], "smoke": ["smoke_meat", "smoke_fish"],
	"charcoal": ["make_charcoal"],   # (0.97, the designer: "Everyone knows it")
	# 1.1 (every_skill_practicable; the designer: "medicine a default recipe (berry cordial), smithing brings
	# smelting iron with it"): a taught skill's first craft comes with the teaching; ink is a scribe's first work
	"berry cordial": ["brew_berry_cordial"], "smelting": ["smelt_iron"], "ink": ["make_ink"],
}
const DEFAULT_BUILD := ["campfire", "lean_to", "hut", "field", "pen", "drying_rack", "nest", "palisade", "palisade_ns"]
const LEARNED := ["make_pike_haft", "forge_pike", "sew_quilted_jerkin", "make_longbow", "make_bow", "forge_axe",
	"forge_knife", "weave_wool_cloth", "weave_linen", "make_handcart", "make_shield", "brew_fever_draught"]
const LEARNED_BUILD := ["stone_house", "stone_storehouse", "stone_granary", "timber_bridge", "stone_bridge", "loom", "forge", "well"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var only := []
	var i := 0
	while i < args.size():
		if args[i] == "--playtest" and i + 1 < args.size():
			playtest = args[i + 1]
			i += 2
			continue
		only.append(args[i])
		i += 1
	var failed := 0
	for name in ["the_defaults_are_the_designers_list", "an_unknown_recipe_is_refused_everywhere", "learning_is_recorded_once",
			"plans_are_the_same_knowledge", "map_people_know_their_roles", "a_lesson_passes_a_recipe", "the_player_asks_to_be_taught",
			"taking_apart_may_teach", "a_building_taken_down_may_teach", "what_you_cant_make_is_worth_more", "knowledge_is_saved_and_kept",
			"nobody_makes_what_they_dont_know", "an_old_world_keeps_what_its_people_did", "the_words_for_it"]:
		if not only.is_empty() and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


func _problems(w: World, already := {}) -> String:
	var fresh := []
	for p in Invariants.check(w, defs):
		if not already.has(String(p)):
			fresh.append(p)
	return "" if fresh.is_empty() else "invariants: %s" % [fresh.slice(0, 4)]


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _load(path: String) -> World:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return null
	var d := Codec.from_dict(parsed, defs)
	if d.world == null:
		print("  load: %s" % d.error)
		return null
	d.world._defs = defs
	return d.world


# --- the data --------------------------------------------------------------------------------------

func the_defaults_are_the_designers_list() -> String:
	var defaults := []
	for what in DEFAULT_MAKE:
		for pid in DEFAULT_MAKE[what]:
			if not defs.has("processes", pid):
				return "%s: no process %s" % [what, pid]
			if not Knowledge.is_recipe(defs, "process:" + pid) or not Knowledge.is_default(defs, "process:" + pid):
				return "%s (%s) is a default recipe" % [what, pid]
			defaults.append(pid)
	for pid in LEARNED:
		if Knowledge.is_default(defs, "process:" + pid) or not ("process:" + pid) in Knowledge.learnable(defs):
			return "%s is learned" % pid
	for sid in DEFAULT_BUILD:
		if not Knowledge.is_default(defs, "structure:" + sid):
			return "%s is built by anyone" % sid
	for sid in LEARNED_BUILD:
		if Knowledge.is_default(defs, "structure:" + sid):
			return "%s is learned" % sid
	# Gathering, farming, animal work, drills, rites and a lore's crafts are not recipes.
	for pid in ["forage_berries", "chop_firewood", "sow_barley", "harvest", "milk_goat", "cut_hay", "drill_melee", "carve_staff", "brew_poison", "mine_ore"]:
		if Knowledge.is_recipe(defs, "process:" + pid):
			return "%s isn't a recipe" % pid
	# Every craft that is a recipe says which it is in the data.
	for pid in defs.listed("processes"):
		if Knowledge.is_recipe(defs, "process:" + pid) and not defs.get_def("processes", pid).has("recipe"):
			return "%s should say `recipe` in the data" % pid
	var extra := []
	for pid in defs.listed("processes"):
		if Knowledge.is_recipe(defs, "process:" + pid) and Knowledge.is_default(defs, "process:" + pid) and not pid in defaults:
			extra.append(pid)
	# the two decided with the list (pelts into a hide, the stone rod), and the lead's at the 0.68
	# merge: rope and the hemp's first steps (cordage is on the list), the linen pouch and hide purse
	var decided := ["stitch_pelts", "make_stone_rod", "make_stone_hammer", "twist_reed_rope", "break_hemp", "beat_hemp", "twist_hemp_rope", "sew_linen_pouch", "sew_hide_purse"]
	# 0.70: the new crops' and beasts' everyday cooking and laying by, as the list's porridge, drying
	# and hide purse (cheese and tanning are laying-by recipes that villagers must know to keep
	# their milk and hides; the leather jerkin stays learned)
	decided.append_array(["cook_oat_porridge", "bake_rye_bread", "cook_pottage", "churn_butter", "make_cheese", "sew_leather_purse"])
	# 0.77 Viking: boiling down salt (for salting meat and fish) is everyday laying by too
	decided.append("boil_salt")
	# 0.94: rope twisted from flax too (cordage is on the list)
	decided.append_array(["twist_flax_rope", "make_hide_tent"])   # and the hide tent (0.94: anyone makes one)
	# 0.96 (the designer: "If villagers aren't crafting tools like hammers and hoes, they should"): the
	# iron work tools are the stone ones' shapes in iron; forging them still wants smithing taught and
	# a forge (the iron axe stays learned: a weapon too)
	decided.append_array(["forge_pickaxe", "forge_hoe", "forge_sickle", "forge_hammer"])
	# 0.92: the potion belts, everyday leatherwork like the purses (sim/systems/belt.gd)
	decided.append_array(["sew_hide_belt", "sew_leather_belt"])
	# 0.86 (playtest: "tan goat hides"): a hide tanned on the rack
	decided.append("tan_hide")
	# 0.87: salting meat and fish (a salt cures six raw, anywhere): everyday laying by, as boiling salt is
	decided.append_array(["salt_meat", "salt_fish"])
	# 0.91 (the designer: snares craftable, needed to hunt small game): anyone can make one from a pole
	decided.append("make_snare")
	# 0.95: Oaksinging's lesser works: open to anyone the art has been taught (the taught skill and its level gate them; the greatsword is learned)
	decided.append_array(["sing_heartwood_mace", "sing_ironwood_spear", "sing_bark_armour"])
	# 0.97: minting (sim/systems/mint.gd): gated by smithing (taught and 10 to smelt silver, 25 to cut the die) and by the mint (its plan, and only a village's head strikes), not by a recipe
	decided.append_array(["smelt_silver", "forge_die", "strike_coin"])
	# 0.98: Oaksinging's lantern-staff, a lesser work like 0.95's (the taught art and its level gate them)
	decided.append("sing_lantern_staff")
	# 1.1 Hunting & Foraging (docs/HUNTING_FORAGING_110.md, approved): pelt clothes "made without a
	# loom", a net knotted from cord or reeds, and a fish trap set like a snare (the snare is decided)
	decided.append_array(["sew_fur_hood", "sew_pelt_cloak", "knot_net", "knot_reed_net", "make_fish_trap"])
	# 1.2 Industrial (steel): gated by smithing 30 (1.3; 20 in 1.2) and the forge, not by a recipe (as the die and silver are)
	decided.append_array(["make_steel", "forge_steel_pickaxe", "forge_steel_hoe", "forge_steel_sickle", "forge_steel_hammer", "forge_steel_axe", "forge_steel_knife"])
	# 1.2 Industrial (smelter): smelting at a smelter is smelting iron (on the list) done at a better
	# furnace: gated by smithing taught and the smelter's plan, not by a recipe of its own, so any smith
	# whose village raises one smelts there
	decided.append("smelt_blooms")
	# 1.2 bands (travel_pack): the sumpter pack, poles and hide at crafting 4, made by anyone like the hide tent
	decided.append("make_sumpter_pack")
	decided.append("make_pikau")   # 1.6 (pikau_pack: "can make it with just rabbit pelts"; anybody can)
	# 1.5 (hide_leather_hands_feet, the designer's ask): home-made, as the purses and belts; plums dried as berries are
	decided.append_array(["sew_hide_boots", "sew_hide_gloves", "sew_leather_boots", "sew_leather_gloves", "dry_plums"])
	extra.sort()
	decided.sort()
	if extra != decided:
		return "defaults beyond the designer's list should be the ones decided %s: %s" % [decided, extra]
	print("  defaults: %d recipes; learnable: %d keys" % [defaults.size() + extra.size(), Knowledge.learnable(defs).size()])
	return ""


# --- the gate ---------------------------------------------------------------------------------------

func an_unknown_recipe_is_refused_everywhere() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.skills["crafting"] = 12.0
	_give(w, pc, "poles", 6)
	_give(w, pc, "hide", 4)
	var why: String = Work.check(w, defs, pc, "make_longbow").why
	if not why.begins_with("Not known yet"):
		return "Work.check refuses a longbow nobody taught: '%s'" % why
	if Commands.apply(w, defs, {"type": "work", "process": "make_longbow", "repeat": false}) == "":
		return "the work command refuses it"
	if Work.check(w, defs, pc, "make_club").why != "":
		return "a club is anyone's: %s" % Work.check(w, defs, pc, "make_club").why
	# The choosers: arms, tools, textiles, clothes, could_do.
	var npc = _who(w, "Tamsin")
	npc.skills["crafting"] = 12.0
	_give(w, npc, "poles", 4)
	_give(w, npc, "hide", 2)
	if Arms.can_make(defs, npc, "longbow", []) != "" or Arms.can_make(defs, npc, "bow", []) != "":
		return "Arms.can_make asks what they know"
	if Arms.can_make(defs, npc, "spear", []) == "":
		return "a spear is anyone's"
	if AI.could_do(w, defs, npc, "make_bow"):
		return "AI.could_do asks what they know"
	var home: Rect2i = Places.home_area(w, npc)
	if Textiles.can_do(w, defs, npc, "make_handcart", home):
		return "Textiles.can_do (and with it home crafts and the cart) asks what they know"
	Knowledge.learn(w, defs, npc, "process:make_bow", "taught")
	if Arms.can_make(defs, npc, "bow", []) != "make_bow" or not AI.could_do(w, defs, npc, "make_bow"):
		return "known, the bow is theirs to make"
	if Work.check(w, defs, pc, "make_longbow").why == "":
		return "what one knows, another doesn't"
	Knowledge.learn(w, defs, pc, "process:make_longbow", "taught")
	if Work.check(w, defs, pc, "make_longbow").why != "":
		return "known, it's made: %s" % Work.check(w, defs, pc, "make_longbow").why
	# A building: an unknown plan can't be laid out.
	pc.skills["construction"] = 30.0
	var spot := w.map.spawn + Vector2i(6, 6)
	if not Commands.apply(w, defs, {"type": "place_plan", "structure": "stone_house", "x": spot.x, "y": spot.y}).contains("Learn its plan"):
		return "an unknown building's plan is refused"
	return _problems(w)


func learning_is_recorded_once() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var before := w.events.size()
	Knowledge.learn(w, defs, pc, "process:make_bow", "taught")
	Knowledge.learn(w, defs, pc, "process:make_bow", "plan")
	Knowledge.learn(w, defs, pc, "process:make_club", "default")   # (a default: known already, nothing to record)
	var evs := w.events.slice(before).filter(func(ev): return ev.kind == "learned_recipe")
	if evs.size() != 1 or String(evs[0].data.key) != "process:make_bow" or String(evs[0].data.how) != "taught":
		return "one learned_recipe {key, how}: %s" % [evs]
	if pc.ai.get("recipes", []) != ["make_bow"]:
		return "kept on ai.recipes, whole words: %s" % [pc.ai.get("recipes")]
	if not Knowledge.knows(w, defs, pc, "process:make_bow") or Knowledge.knows(w, defs, pc, "process:make_longbow"):
		return "knows reads it"
	if not Knowledge.knows(w, defs, pc, "process:make_club") or not Knowledge.knows(w, defs, pc, "structure:hut"):
		return "the defaults are known to all"
	if not w.events.any(func(ev): return ev.kind == "learned_recipe"):
		return "it is history"
	return ""


func plans_are_the_same_knowledge() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if Knowledge.knows(w, defs, pc, "structure:well") or Plans.knows(pc, "well"):
		return "nobody starts with the well"
	pc.ai["plans"] = ["well"]   # (as an old save keeps it)
	if not Knowledge.knows(w, defs, pc, "structure:well"):
		return "0.36's ai.plans is read as it is"
	pc.ai.erase("plans")
	Plans.learn(w, defs, pc, "stone_house", "read")
	if not Plans.knows(pc, "stone_house") or not Knowledge.knows(w, defs, pc, "structure:stone_house"):
		return "Plans.learn goes through the knowledge model"
	var ev = w.events.filter(func(e): return e.kind == "learned_recipe")
	if ev.is_empty() or String(ev[-1].data.key) != "structure:stone_house" or String(ev[-1].data.get("plan", "")) != "stone_house":
		return "a plan learned is a learned_recipe with its key: %s" % [ev]
	Knowledge.learn(w, defs, pc, "structure:loom", "plan")
	if not Plans.knows(pc, "loom") or pc.ai.plans != ["loom", "stone_house"]:
		return "a structure key lands in ai.plans, sorted: %s" % [pc.ai.plans]
	return ""


func map_people_know_their_roles() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var tamsin = _who(w, "Tamsin")
	var pc := w.pc_entity()
	for pid in ["smelt_iron", "forge_axe", "forge_knife"]:
		if not Knowledge.can_make(defs, orrin, pid):
			return "Orrin, the smith, knows the forge's work: %s" % pid
	if Knowledge.can_make(defs, orrin, "make_longbow") or Knowledge.can_make(defs, tamsin, "make_bow"):
		return "a smith and a forager don't know the bow-maker's work"
	if Knowledge.can_make(defs, pc, "make_bow"):
		return "the player starts with the defaults: %s" % [pc.ai.get("recipes", [])]
	var w2 := World.new()
	w2.found(defs, 5, "2026-01-01T00:00:00Z", true, {"map": "grown_region"})
	var wynn = null
	for id in w2.entity_ids():
		if w2.entities[id].name == "Wynn":
			wynn = w2.entities[id]
	if wynn != null:
		if not Knowledge.can_make(defs, wynn, "weave_wool_cloth") or not Knowledge.can_make(defs, wynn, "make_longbow"):
			return "Wynn (crafting 8, the loom's plan) weaves and makes longbows: %s" % [wynn.ai.get("recipes", [])]
	if int(w.entities[w.homestead].ai.get("know068", 0)) != 1:
		return "a new world is marked: nothing to convert"
	return ""


# --- learning ---------------------------------------------------------------------------------------

func a_lesson_passes_a_recipe() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	var keys: Array = Knowledge.teachable(defs, orrin, bree)
	if not keys.any(func(k): return String(k).begins_with("process:")):
		return "Orrin has recipes to pass on: %s" % [keys]
	var what := Fellowship.lesson_for(w, defs, orrin, bree, 0.2)
	if not what.has("plan"):
		return "a lesson passes on a plan or a recipe: %s" % [what]
	# Recipes don't crowd out the rest: half the draws.
	bree.ai["plans"] = Plans.known(orrin).duplicate()   # (his buildings known: recipes are what's left)
	var r_lo := Fellowship.lesson_for(w, defs, orrin, bree, 0.2)
	var r_hi := Fellowship.lesson_for(w, defs, orrin, bree, 0.9)
	if not String(r_lo.get("plan", "")).begins_with("process:") or r_hi.has("plan"):
		return "a low draw a recipe, a high one the rest: %s / %s" % [r_lo, r_hi]
	var key := String(r_lo.plan)
	Fellowship.give(w, defs, orrin, bree, {"plan": key}, 2.0)
	if Knowledge.knows(w, defs, bree, key):
		return "two hours aren't the lesson's four"
	Fellowship.give(w, defs, orrin, bree, {"plan": key}, 2.0)
	if not Knowledge.knows(w, defs, bree, key):
		return "four hours teach it: %s" % key
	var ev = w.events.filter(func(e): return e.kind == "learned_recipe")
	if ev.is_empty() or ev[-1].who != [bree.id, orrin.id] or String(ev[-1].data.how) != "taught":
		return "taught by Orrin: %s" % [ev.slice(-1)]
	return ""


func the_player_asks_to_be_taught() -> String:
	var w := _world(11)
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	Social.form(w, "friend", pc.id, orrin.id)
	Social.shift(w, orrin.id, pc.id, 90.0)
	Social.shift(w, pc.id, orrin.id, 90.0)
	pc.pos = orrin.pos + Vector2i(1, 0) if w.map.walkable(orrin.pos + Vector2i(1, 0)) else orrin.pos + Vector2i(0, 1)
	orrin.action = null
	var rows: Array = Requests.options(w, defs, pc, orrin).filter(func(o): return String(o[0]).begins_with("teach_recipe:"))
	if rows.is_empty():
		return "a friend offers his recipes"
	var row: Array = rows.filter(func(o): return String(o[0]) == "teach_recipe:smelt_iron")[0] if rows.any(func(o): return String(o[0]) == "teach_recipe:smelt_iron") else rows[0]
	if not String(row[1]).begins_with("Ask how to make"):
		return "the row's words: %s" % row[1]
	var agreed := false
	for t in 8:
		Commands.apply(w, defs, {"type": "ask", "of": orrin.id, "request": String(row[0])})
		var c = orrin.ai.get("commit")
		if c is Dictionary and String(c.get("plan", "")).begins_with("process:"):
			agreed = true
			break
	if not agreed:
		return "a friend agrees (in a few asks): %s" % [orrin.ai.get("commit")]
	var key: String = Knowledge.process_key(String(row[0]).get_slice(":", 1))
	Sim.run(w, defs, 5 * Clock.HOUR)
	if not Knowledge.knows(w, defs, pc, key):
		return "five hours beside him teach it (%.2f): %s" % [Knowledge.lesson_progress(pc, key), pc.learning]
	return _problems(w)


func taking_apart_may_teach() -> String:
	var pc := _world().pc_entity()
	pc.skills["crafting"] = 0.0
	if absf(Knowledge.apart_chance(pc, "process:make_bow", "crafting") - 0.10) > 1e-6:
		return "10% at level 0"
	pc.skills["crafting"] = 12.6
	if absf(Knowledge.apart_chance(pc, "process:make_bow", "crafting") - 0.22) > 1e-6:
		return "+1% a whole level: %.3f" % Knowledge.apart_chance(pc, "process:make_bow", "crafting")
	pc.skills["crafting"] = 70.0
	if absf(Knowledge.apart_chance(pc, "process:make_bow", "crafting") - 0.40) > 1e-6:
		return "to 40%"
	pc.ai["apart_tries"] = {"process:make_bow": 8}
	if absf(Knowledge.apart_chance(pc, "process:make_bow", "crafting") - 0.50) > 1e-6:
		return "each try likelier, to 50% in all"
	pc.ai.erase("apart_tries")
	# Many novices, each taking bows apart until one shows them: tries remembered, the item used up.
	var w := _world(3)
	var learned_at := []
	var people := []
	for i in 40:
		people.append(w.pc_entity())   # (one novice forty times over: what they learned is forgotten between)
	var total := 0
	for e in people:
		e.skills["crafting"] = 0.0
		e.ai.erase("recipes")
		var n := 0
		while not Knowledge.can_make(defs, e, "make_bow") and n < 40:
			_give(w, e, "bow", 1)
			var got := Unmake.complete(w, defs, e, "bow", e.inventory, e.inventory)
			n += 1
			if Inventory.count(e.inventory, "bow") != 0:
				return "the bow is used up"
			if not Knowledge.can_make(defs, e, "make_bow") and int(e.ai.get("apart_tries", {}).get("process:make_bow", 0)) != n:
				return "the tries are remembered: %s after %d" % [e.ai.get("apart_tries"), n]
		if not Knowledge.can_make(defs, e, "make_bow"):
			return "within forty tries someone learns it"
		if e.ai.has("apart_tries"):
			return "once learned, the tries are forgotten"
		learned_at.append(n)
		total += n
	var mean := float(total) / people.size()
	print("  tries to learn a bow at crafting 0: mean %.1f (%s)" % [mean, learned_at.slice(0, 12)])
	if mean < 3.0 or mean > 9.0:
		return "about 10% rising 2% a try: the mean try is 4 to 7 (%.1f)" % mean
	if not w.events.any(func(ev): return ev.kind == "learned_recipe" and String(ev.data.how) == "took_apart"):
		return "recorded as took_apart"
	return ""


func a_building_taken_down_may_teach() -> String:
	var w := _world(4)
	var pc := w.pc_entity()
	pc.skills["construction"] = 100.0
	pc.ai["apart_tries"] = {"structure:storehouse": 30}   # (50%: a few tries)
	var learned := false
	for i in 30:
		var spot := w.map.spawn + Vector2i(8 + (i % 5) * 4, 8 + (i / 5) * 4)
		var s := w.add_structure(defs, "storehouse", spot)
		pc.pos = spot + Vector2i(-1, 0)
		var why := Commands.apply(w, defs, {"type": "dismantle", "structure": int(s.id)})
		if why != "":
			continue
		if Plans.knows(pc, "storehouse"):
			learned = true
			break
	if not learned:
		return "taking storehouses down shows how one is raised, in time"
	return ""


func what_you_cant_make_is_worth_more() -> String:
	var w := _world()
	var tamsin = _who(w, "Tamsin")
	if absf(Knowledge.want_mult(defs, tamsin, "bow") - Knowledge.WANT_MULT) > 1e-6 or Knowledge.want_mult(defs, tamsin, "club") != 1.0:
		return "a bow she can't make is worth more to her; a club isn't"
	var before := Trade.value(w, defs, tamsin, "bow")
	Knowledge.learn(w, defs, tamsin, "process:make_bow", "taught")
	var after := Trade.value(w, defs, tamsin, "bow")
	if absf(before / maxf(after, 0.001) - Knowledge.WANT_MULT) > 0.01:
		return "x%.2f in trade until she knows it (%.2f against %.2f)" % [Knowledge.WANT_MULT, before, after]
	return ""


func knowledge_is_saved_and_kept() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Knowledge.learn(w, defs, pc, "process:make_bow", "taught")
	pc.ai["apart_tries"] = {"process:make_longbow": 2}
	var d := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = d.world
	var pc2 := w2.pc_entity()
	if pc2.ai.get("recipes", []) != ["make_bow"] or int(pc2.ai.get("apart_tries", {}).get("process:make_longbow", 0)) != 2:
		return "recipes and tries are saved: %s %s" % [pc2.ai.get("recipes"), pc2.ai.get("apart_tries")]
	if JSON.stringify(Codec.to_dict(w2, defs, "t")) != JSON.stringify(Codec.to_dict(w, defs, "t")):
		return "the save round-trips"
	# Knowledge outlives the old character's step back at a skip.
	Skip.begin(w2, defs)
	if not Knowledge.can_make(defs, pc2, "make_bow"):
		return "stepping back, they still know it"
	return ""


# --- the whole world ----------------------------------------------------------------------------------

## Every `made` of a recipe since `from` was by someone who knew it (knowledge only grows: known
## at the end and learned, if learned, before the making).
func _made_unknown(w: World, from: int) -> Array:
	var learned_t := {}
	for ev in w.events:
		if ev.kind == "learned_recipe" and not ev.who.is_empty():
			learned_t["%d|%s" % [int(ev.who[0]), String(ev.data.key)]] = int(ev.t)
	var bad := []
	for ev in w.events:
		if ev.kind != "made" or int(ev.t) < from or ev.who.is_empty():
			continue
		var pid := String(ev.data.get("process", ""))
		if not Knowledge.is_recipe(defs, "process:" + pid) or Knowledge.is_default(defs, "process:" + pid):
			continue
		var e = w.entities.get(int(ev.who[0]))
		if e == null:
			continue
		var lk := "%d|process:%s" % [int(ev.who[0]), pid]
		if not Knowledge.can_make(defs, e, pid) or (learned_t.has(lk) and int(learned_t[lk]) > int(ev.t)):
			bad.append("%s %s day %d" % [e.name, pid, int(ev.t) / 86400])
	return bad


func nobody_makes_what_they_dont_know() -> String:
	var w := World.new()
	w.found(defs, 9, "2026-01-01T00:00:00Z", true, {"map": "grown_region"})
	w._defs = defs
	var t0 := w.time
	Sim.run(w, defs, 3 * Clock.DAY)   # the bubble, the hourly tier and tier 3
	var bad := _made_unknown(w, t0)
	if not bad.is_empty():
		return "made without knowing how, live: %s" % [bad.slice(0, 6)]
	var crafted := w.events.filter(func(ev): return ev.kind == "made" and int(ev.t) >= t0 and Knowledge.is_recipe(defs, "process:" + String(ev.data.get("process", ""))) \
			and not Knowledge.is_default(defs, "process:" + String(ev.data.get("process", ""))))
	Skip.begin(w, defs)
	var t1 := w.time
	Skip.run(w, defs, 40)   # the day step
	bad = _made_unknown(w, t1)
	var crafted2 := w.events.filter(func(ev): return ev.kind == "made" and int(ev.t) >= t1 and Knowledge.is_recipe(defs, "process:" + String(ev.data.get("process", ""))) \
			and not Knowledge.is_default(defs, "process:" + String(ev.data.get("process", ""))))
	print("  learned recipes made: %d live, %d in 40 skipped days; lessons of recipes %d" % [crafted.size(), crafted2.size(),
			w.events.filter(func(ev): return ev.kind == "learned_recipe" and String(ev.data.how) == "taught").size()])
	if not bad.is_empty():
		return "made without knowing how, in the day step: %s" % [bad.slice(0, 6)]
	return ""


## world17: everyone keeps what they had been doing. A control run (the same world with every
## recipe and plan known to everyone, so no gate bites) shows what each villager does over a few
## days; the real run must leave every one of those works known to them, and do the same works.
func an_old_world_keeps_what_its_people_did() -> String:
	if playtest == "":
		return ""   # (no world given)
	var w := _load(playtest)
	if w == null:
		return "can't load %s" % playtest
	if int(w.entities[w.homestead].ai.get("know068", 0)) != 1:
		return "the old world is converted on load, once"
	var already := {}
	for p in Invariants.check(w, defs):
		already[String(p)] = true
	# History: every recipe each living person's log shows them making is theirs.
	var missing := []
	for ev in w.events + w.homestead_history:
		if ev.kind != "made" or ev.who.is_empty():
			continue
		var e = w.entities.get(int(ev.who[0]))
		if e == null or not e.alive or e.kind != "person":
			continue
		var pid := String(ev.data.get("process", ""))
		if Knowledge.is_recipe(defs, "process:" + pid) and not Knowledge.can_make(defs, e, pid):
			missing.append("%s %s" % [e.name, pid])
	if not missing.is_empty():
		return "what the log shows them making is known: %s" % [missing.slice(0, 6)]
	var people := 0
	var knowers := 0
	for e in w.living_people():
		if e.kind != "person":
			continue
		people += 1
		if not e.ai.get("recipes", []).is_empty():
			knowers += 1
	print("  world17: %d living, %d know a learned recipe; e.g. %s" % [people, knowers, _sample(w)])
	# The control: everyone knows everything.
	var ctl := _load(playtest)
	for e in ctl.living_people():
		if e.kind == "person":
			for k in Knowledge.learnable(defs):
				Knowledge._add(e, k)
	var at_load := {}   # (person id -> what they know as loaded, before anything is taught)
	for e in w.living_people():
		if e.kind == "person":
			at_load[int(e.id)] = e.ai.get("recipes", []).duplicate()
	var days := 3
	var t0 := w.time
	Sim.run(ctl, defs, days * Clock.DAY)
	Sim.run(w, defs, days * Clock.DAY)
	var did := _recipe_works(ctl, t0)
	var does := _recipe_works(w, t0)
	var lost := []
	for k in did:
		var who := int(String(k).get_slice("|", 0))
		var pid := String(k).get_slice("|", 1)
		var e = w.entities.get(who)
		if e != null and Knowledge.is_recipe(defs, "process:" + pid) and not pid in at_load.get(who, []):
			lost.append("%s %s" % [e.name, pid])
	print("  %d days, learned recipes made (person, recipe): control %s, this %s" % [days, _named(w, did), _named(w, does)])
	if not lost.is_empty():
		return "what they did in the control they can't do now: %s" % [lost]
	var bad := _made_unknown(w, t0)
	if not bad.is_empty():
		return "made without knowing: %s" % [bad.slice(0, 6)]
	var d2 := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	if d2.world == null:
		return "saves and loads"
	return _problems(w, already)


func _recipe_works(w: World, from: int) -> Dictionary:
	var out := {}
	for ev in w.events:
		if ev.kind == "made" and int(ev.t) >= from and not ev.who.is_empty():
			var pid := String(ev.data.get("process", ""))
			if Knowledge.is_recipe(defs, "process:" + pid) and not Knowledge.is_default(defs, "process:" + pid):
				var k := "%d|%s" % [int(ev.who[0]), pid]
				out[k] = int(out.get(k, 0)) + 1
	return out


func _named(w: World, works: Dictionary) -> String:
	var out := PackedStringArray()
	for k in works:
		var e = w.entities.get(int(String(k).get_slice("|", 0)))
		out.append("%s %s x%d" % [e.name if e != null else "?", String(k).get_slice("|", 1), int(works[k])])
	return "[" + ", ".join(out) + "]"


func _sample(w: World) -> String:
	var out := PackedStringArray()
	for e in w.living_people():
		if e.kind == "person" and not e.ai.get("recipes", []).is_empty() and out.size() < 4:
			out.append("%s %s" % [e.name, e.ai.recipes.slice(0, 4)])
	return ", ".join(out)


# --- words ----------------------------------------------------------------------------------------------

func the_words_for_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var why: String = Knowledge.refusal(defs, pc, "make_bow")
	if why != "Not known yet: a teacher, a written plan or taking one apart.":
		return "a recipe's why: '%s'" % why
	if Knowledge.refusal(defs, pc, "cook_meat") != "" or Knowledge.how_words(defs, "process:cook_meat").contains("apart") or Knowledge.unknown_words(defs, "process:brew_fever_draught") != "Not known yet: a teacher or a written plan.":
		return "a meal isn't taken apart"
	if not Knowledge.how_words(defs, "structure:well").contains("studying one"):
		return "a building is studied"
	if Knowledge.thing_words(defs, "process:make_longbow") != "a longbow" or Knowledge.thing_words(defs, "process:make_charcoal") != "charcoal" or Knowledge.thing_words(defs, "structure:stone_house") != "a stone house":
		return "things in words: %s, %s, %s" % [Knowledge.thing_words(defs, "process:make_longbow"), Knowledge.thing_words(defs, "process:make_charcoal"), Knowledge.thing_words(defs, "structure:stone_house")]
	Knowledge.learn(w, defs, pc, "process:make_longbow", "took_apart")
	var ev = w.events.filter(func(e): return e.kind == "learned_recipe")[-1]
	var s := EventText.sentence(ev, w, defs)
	if not s.contains("how to make a longbow"):
		return "the history's line: %s" % s
	return ""
