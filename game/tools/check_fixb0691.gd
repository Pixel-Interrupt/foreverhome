extends SceneTree
## 0.69.1 (branch fixb0691): the designer's minor notes after 0.68.1, headless.
##  - Knives: the armoury takes a knife (a weapon that is a work tool); the tool slot never takes
##    the weapon out of the hand.
##  - A teacher whose spell is learned in a practice round stays beside the student to the round's end.
##  - Tower shields: block 2, heavy on the arm, shots miss more; a learned recipe; traded; a
##    shield wall's and a ring's front take them up from the armoury, a skirmish's archers a longbow.
##  - A forge that goes out mid-craft stops the work at once, the round's work kept for later.
##  - Spell scrolls: a ruin's spell is a scroll, never learned on the spot; read at the spell's
##    price; written only very hard (calligraphy AND magic); worth a great deal; villagers read
##    them; NPC scribes try only at a fair chance; saved with their spell.
##  - Burying where they lie: no marker, the body gone; villagers bury a band's dead that way.
##  - Lessons offered unasked need regard 60; asking stays a friend's.
##  - Taking down and taking apart are a little crafting practice.
##  - Deathcap: findable in spring and autumn, more on wooded banks (before/after measured).
##  - The player's world (world18) loads and runs.
## tests/test_fixb0691.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_fixb0691.gd -- [--only name] [--playtest world.json]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Clothes := preload("res://sim/systems/clothes.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Formations := preload("res://sim/systems/formations.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Graves := preload("res://sim/systems/graves.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Social := preload("res://sim/systems/social.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Unmake := preload("res://sim/systems/unmake.gd")
const Work := preload("res://sim/systems/work.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-03T00:00:00Z"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var names := ["knives_in_the_armoury_and_the_tool_slot", "the_teacher_stays_the_round_out", "tower_shields",
			"formation_gear_from_the_armoury", "forge_out_mid_craft", "ruin_spells_are_scrolls", "scrolls_are_read",
			"scrolls_are_written_hard", "villagers_and_scrolls", "burying_where_they_lie", "band_dead_buried_plain",
			"lessons_offered_need_regard", "taking_down_is_crafting_practice", "deathcap_findable", "the_players_world"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time
	return w


func _home(w: World) -> Rect2i:
	return Places.area(w, "homestead")


func _build(w: World, type: String) -> Dictionary:
	var home := _home(w)
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1])):
		for x in range(home.position.x, home.end.x - int(fp[0])):
			var ok := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok:
				return w.add_structure(defs, type, Vector2i(x, y))
	return {}


func _give(w: World, stacks: Array, item: String, n: int, q := 0, plan := "") -> void:
	Inventory.add(stacks, item, n, 0.0, q, Inventory.NO_EN, plan)
	w.ledger_change(item, n)


func _clear(w: World, stacks: Array, pred: Callable) -> void:
	for st in stacks.duplicate():
		if pred.call(String(st.item)):
			var got := Inventory.take(stacks, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(got.qty))


func _villagers(w: World) -> Array:
	return Places.members(w, "homestead").filter(func(e): return e.id != w.pc and e.alive and e.kind == "person")


func _beside_struct(w: World, s: Dictionary) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])).grow(1)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and w.structure_at(p) == null:
				return p
	return Vector2i(-1, -1)


func _beside(w: World, p: Vector2i, avoid := Vector2i(-99, -99)) -> Vector2i:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var q: Vector2i = p + d
		if q != avoid and w.map.walkable(q) and w.structure_at(q) == null:
			return q
	return p


func _fed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


func _run(w: World, seconds: int, keep := []) -> void:
	var left := seconds
	while left > 0:
		var s := mini(600, left)
		Sim.run(w, defs, s)
		for e in keep:
			_fed(e)
		left -= s


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


## A spell anyone with magic may learn at once: no tree, no level, not the art, writable.
func _plain_spell() -> String:
	for sp in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", sp)
		if Calligraphy.scroll_spell(defs, sp) and d.get("requires_spells", []).is_empty() and int(d.get("min_magic", 0)) == 0:
			return String(sp)
	return ""


# --- 4. knives ------------------------------------------------------------------------------------

func knives_in_the_armoury_and_the_tool_slot() -> String:
	var w := _world()
	var armoury := _build(w, "armoury")
	if armoury.is_empty():
		return "an armoury"
	if not Places.accepts(defs, armoury, "knife"):
		return "the armoury takes a knife (a weapon and a tool)"
	if Places.keeps_item(defs, armoury, "knife"):
		return "a knife is taken, not kept first (put away goes on as it did)"
	var put = Places.store_for(w, defs, w.pc_entity(), _home(w), "knife")
	if put != null and int(put.id) == int(armoury.id):
		return "put away never sends a knife to the armoury"
	if not Places.accepts(defs, armoury, "spear") or Places.accepts(defs, armoury, "berries"):
		return "the armoury takes its weapons, not berries"
	var pc = w.pc_entity()
	pc.pos = _beside_struct(w, armoury)
	_clear(w, pc.inventory, func(i): return defs.get_def("items", i).has("weapon"))
	_give(w, pc.inventory, "knife", 2)
	_give(w, pc.inventory, "club", 1)
	var why := Commands.apply(w, defs, {"type": "store", "item": "knife", "qty": 1, "at": int(armoury.id)})
	if why != "" or Inventory.count(armoury.storage, "knife") != 1:
		return "stored a knife in the armoury: '%s'" % why
	Commands.apply(w, defs, {"type": "wield", "item": "club", "q": 0})
	if String(Arms.hand(defs, pc, "melee").get("item", "")) != "club":
		return "the club in hand (%s)" % Arms.hand(defs, pc, "melee")
	why = Commands.apply(w, defs, {"type": "equip_tool", "item": "knife"})
	if why != "" or Tools.held(defs, pc) != "knife":
		return "the knife in the tool slot: '%s' (%s)" % [why, Tools.held(defs, pc)]
	if String(Arms.hand(defs, pc, "melee").get("item", "")) != "club":
		return "the tool slot took the club out of the hand (%s)" % Arms.hand(defs, pc, "melee")
	return _problems(w)


# --- 6. the teacher stays ----------------------------------------------------------------------------

func the_teacher_stays_the_round_out() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var t = _villagers(w)[0]
	var sp := _plain_spell()
	if sp == "":
		return "a spell to teach"
	t.spells = [sp]
	t.skills["magic"] = 10.0
	pc.skills["magic"] = 2.0
	t.pos = _beside(w, pc.pos)
	t.action = null
	pc.action = null
	w.opinions[Vector2i(t.id, pc.id)] = 100.0
	if Social.bonds_between(w, pc.id, t.id, "friend").is_empty():
		Social.form(w, "friend", pc.id, t.id)
	var said := ""
	for i in 20:
		said = Commands.apply(w, defs, {"type": "ask", "of": t.id, "request": "teach_spell:" + sp})
		if t.ai.has("commit"):
			break
	_run(w, 600, [pc, t])
	if t.action == null or String(t.action.type) != "teach":
		return "teaching (%s; %s)" % [t.action, said]
	var rounds := 0
	while not pc.spells.has(sp) and rounds < 12:
		var why := Commands.apply(w, defs, {"type": "practise", "score": 1.0})
		if why != "":
			return "a round: %s" % why
		rounds += 1
		if not pc.spells.has(sp):
			_run(w, Sim.PRACTICE_SECONDS, [pc, t])
	if not pc.spells.has(sp):
		return "learned in rounds"
	# learned in this round: the teacher stands by through its half hour
	for k in 5:
		_run(w, 5 * 60, [pc, t])
		if t.action == null or String(t.action.get("type", "")) != "teach" or (t.pos - pc.pos).length() > 1.5:
			return "the teacher walked off %d min into the round (%s, at %s)" % [(k + 1) * 5, t.action, t.pos]
	if Commands.apply(w, defs, {"type": "practise", "score": 1.0}) == "":
		return "no more rounds once it is learned"
	_run(w, 15 * 60, [pc, t])
	if t.action != null and String(t.action.get("type", "")) == "teach":
		return "the round out, the lesson ends"
	if w.events.filter(func(ev): return ev.kind == "kept_word" and ev.who == [t.id, pc.id]).is_empty():
		return "a promise kept"
	print("  learned %s in %d round(s); the teacher stayed the half hour, then went" % [sp, rounds])
	return _problems(w)


# --- 8. tower shields ------------------------------------------------------------------------------

func tower_shields() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var e = _villagers(w)[0]
	var d: Dictionary = defs.get_def("items", "tower_shield")
	if int(d.block) <= int(defs.get_def("items", "shield").block) or float(d.encumbrance) < 0.1 or float(d.get("block_shot", 0.0)) <= float(defs.get_def("items", "shield").get("block_shot", 0.0)):   # (0.95: shot_cover folded into block_shot)
		return "the data: more block, heavy, cover against shots"
	for who in [e]:
		_clear(w, who.inventory, func(i): return defs.get_def("items", i).has("weapon") or int(defs.get_def("items", i).get("block", 0)) > 0 or float(defs.get_def("items", i).get("armour", 0)) > 0)
		who.attributes["strength"] = 10
	_give(w, e.inventory, "club", 1)
	_give(w, e.inventory, "shield", 1)
	e.stance = {"intent": "defensive", "method": "melee"}
	var b_round := Movement.burden(defs, e)
	_give(w, e.inventory, "tower_shield", 1)
	if String(Arms.shield(defs, e).get("item", "")) != "tower_shield":
		return "the tower shield is the one taken up (%s)" % Arms.shield(defs, e)
	var b_tower := Movement.burden(defs, e)
	if b_tower < 0.1 or b_tower <= b_round:
		return "heavy on the arm: burden %.3f (a round shield %.3f)" % [b_tower, b_round]
	if Arms.armour(defs, e, "melee") < 2:
		return "turns two points (%d)" % Arms.armour(defs, e, "melee")
	# 0.95: more shots taken on it than on a round shield (one rule: block_shot; shot_cover is gone)
	var sling: Dictionary = defs.get_def("items", "sling").weapon
	var with_tower := Combat.shot_block_of(w, defs, e, sling)
	_clear(w, e.inventory, func(i): return i == "tower_shield")
	var with_round := Combat.shot_block_of(w, defs, e, sling)
	print("  burden %.3f (round %.3f); a sling-stone that would land is blocked %.2f behind it, %.2f behind a round shield" % [b_tower, b_round, with_tower, with_round])
	if with_tower <= with_round or absf(with_tower - float(d.block_shot)) > 0.001:
		return "more shots blocked behind it (%.2f against %.2f)" % [with_tower, with_round]
	# a learned recipe, made
	if Knowledge.is_default(defs, "process:make_tower_shield"):
		return "a learned recipe"
	if not "process:make_tower_shield" in Knowledge.learnable(defs) or not "process:make_tower_shield" in Calligraphy.learnable(defs):
		return "learnable and writable as a plan"
	pc.pos = _home(w).get_center()
	pc.skills["crafting"] = 8.0
	for inp in defs.get_def("processes", "make_tower_shield").inputs:
		_give(w, pc.inventory, String(inp.item), int(inp.qty))
	if Commands.apply(w, defs, {"type": "work", "process": "make_tower_shield", "repeat": false}) == "":
		return "refused while not known"
	Knowledge.learn(w, defs, pc, "process:make_tower_shield", "check")
	var why := Commands.apply(w, defs, {"type": "work", "process": "make_tower_shield", "repeat": false})
	if why != "":
		return "made once known: %s" % why
	_run(w, 8 * 3600, [pc])
	if Inventory.count(pc.inventory, "tower_shield") < 1:
		return "a tower shield made"
	# traded: the forge town makes them, worth more than a round shield
	var far_makes := false
	for k in defs.config.far.kinds:
		for g in defs.config.far.kinds[k].get("makes", []):
			if String(g.item) == "tower_shield":
				far_makes = true
	if not far_makes or Trade.base_worth(defs, "tower_shield") <= Trade.base_worth(defs, "shield"):
		return "traded: a far place makes them, worth more than a round one (%.1f, %.1f)" % [Trade.base_worth(defs, "tower_shield"), Trade.base_worth(defs, "shield")]
	return _problems(w)


func _expect_band(w: World, on: bool) -> void:
	var pe = w.entities[int(w.place_ids["homestead"])]
	var story: Dictionary = pe.ai.get("story", {})
	story["on"] = [{"refused_by": "check", "stage": "raid"}] if on else []
	pe.ai["story"] = story


func formation_gear_from_the_armoury() -> String:
	var w := _world()
	var armoury := _build(w, "armoury")
	if armoury.is_empty():
		return "an armoury"
	var e = _villagers(w)[0]
	_clear(w, e.inventory, func(i): return defs.get_def("items", i).has("weapon") or int(defs.get_def("items", i).get("block", 0)) > 0)
	_give(w, e.inventory, "club", 1)
	e.stance = {"intent": "defensive", "method": "melee"}
	e.pos = Vector2i(_home(w).get_center())
	_give(w, armoury.storage, "tower_shield", 1)
	var lead = Formations.leader_of(w, defs, e)
	if lead == null:
		return "a leader at home"
	lead.ai["formation"] = "shield_wall"
	Formations.forget()
	if Formations.gear_for(w, defs, e) != ["tower_shield"]:
		return "a shield wall's front wants a tower shield (%s; role %s)" % [Formations.gear_for(w, defs, e), Formations.role(w, defs, e)]
	_expect_band(w, true)
	Clothes.armed_hour(w, defs)
	if Inventory.count(e.inventory, "tower_shield") != 1 or Inventory.count(armoury.storage, "tower_shield") != 0:
		return "taken up from the armoury with a band expected"
	if String(Arms.shield(defs, e).get("item", "")) != "tower_shield":
		return "on the arm"
	_expect_band(w, false)
	Clothes.armed_hour(w, defs)
	if Inventory.count(e.inventory, "tower_shield") != 0 or Inventory.count(armoury.storage, "tower_shield") != 1:
		return "back in the armoury when the threat is past"
	lead.ai["formation"] = "ring"
	Formations.forget()
	if Formations.gear_for(w, defs, e) != ["tower_shield"]:
		return "a ring's front too"
	lead.ai["formation"] = "wedge"
	Formations.forget()
	if not Formations.gear_for(w, defs, e).is_empty():
		return "a wedge asks for nothing"
	lead.ai["formation"] = "skirmish"
	Formations.forget()
	_give(w, e.inventory, "sling", 1)
	e.stance = {"intent": "aggressive", "method": "ranged"}
	if Formations.role(w, defs, e) == "ranged" and Formations.gear_for(w, defs, e) != ["longbow"]:
		return "a skirmisher wants a longbow (%s)" % [Formations.gear_for(w, defs, e)]
	# never the player
	if not Formations.gear_for(w, defs, w.pc_entity()).is_empty():
		return "the player chooses their own"
	return _problems(w)


# --- 9. the forge goes out ------------------------------------------------------------------------

func forge_out_mid_craft() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var forge := _build(w, "forge")
	if forge.is_empty():
		return "a forge"
	pc.pos = _beside_struct(w, forge)
	pc.skills["smithing"] = 6.0
	Knowledge.know_all(defs, pc)
	var pid := "forge_knife"
	for inp in defs.get_def("processes", pid).inputs:
		_give(w, pc.inventory, String(inp.item), int(inp.qty) * 2)
	var need := Work.labour_seconds(defs, pc, pid, w)
	forge["fuel"] = float(defs.get_def("structures", "forge").burns.fuel_per_hour) * need / 3600.0 * 0.5   # out half-way
	w.index_structures(defs)
	var knives := Inventory.count(pc.inventory, "knife")
	var why := Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false})
	if why != "":
		return "begun: %s" % why
	var stopped_at := -1
	for i in 60:
		Sim.run(w, defs, 60)
		_fed(pc)
		if pc.action == null:
			stopped_at = w.time
			break
	if stopped_at < 0:
		return "the work stops when the forge goes out"
	var ev: Array = w.events.filter(func(x): return x.kind == "work_stopped" and int(x.who[0]) == pc.id)
	if ev.is_empty() or not String(ev[-1].data.why).contains("gone out"):
		return "stopped with a clear reason (%s)" % [ev]
	if Inventory.count(pc.inventory, "knife") != knives:
		return "nothing made yet, nothing lost"
	var held: Dictionary = pc.ai.get(Work.HELD, {})
	if held.is_empty() or int(held.progress) <= 0 or int(held.progress) >= int(held.need):
		return "the round's work so far kept (%s)" % [held]
	print("  the forge went out %d%% through the round: \"%s\"" % [roundi(100.0 * int(held.progress) / int(held.need)), String(ev[-1].data.why)])
	if Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false}) == "":
		return "refused while it is out"
	forge["fuel"] = 4.0
	w.index_structures(defs)
	why = Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false})
	if why != "" or int(pc.action.progress) <= 0:
		return "fed and begun again, it goes on from where it stopped (%s, %s)" % [why, pc.action]
	var t0 := w.time
	for i in 120:
		Sim.run(w, defs, 60)
		_fed(pc)
		if pc.action == null:
			break
	if Inventory.count(pc.inventory, "knife") != knives + 1:
		return "the knife made"
	if w.time - t0 > need * 0.8:
		return "the rest of the round only (%d of %d s)" % [w.time - t0, need]
	return _problems(w)


# --- 12. spell scrolls ---------------------------------------------------------------------------

func ruin_spells_are_scrolls() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var ruin = null
	for s in w.structures:
		if String(s.type) == "ruin":
			ruin = s
	if ruin == null:
		return "a ruin"
	pc.pos = _beside_struct(w, ruin)
	pc.skills["magic"] = 5.0
	var known: Array = pc.spells.duplicate()
	var scrolls := 0
	for i in 300:
		ruin["searched"] = 0
		Ruins.search(w, defs, pc)
		var ev: Dictionary = w.events[-1] if not w.events.is_empty() else {}
		if ev.get("kind", "") == "searched_ruin" and String(ev.data.what) == "spell":
			return "a spell learned on the spot"
		if ev.get("kind", "") == "searched_ruin" and String(ev.data.what) == "scroll":
			scrolls += 1
		if pc.spells != known:
			return "nothing learned by searching (%s)" % [pc.spells]
		if scrolls >= 3:
			break
	if scrolls == 0:
		return "a scroll found in 300 searches"
	var held := 0
	for st in pc.inventory:
		if String(st.item) == Calligraphy.SCROLL:
			if not Inventory.plan_of(st).begins_with("spell:"):
				return "a scroll carries its spell (%s)" % st
			held += int(st.qty)
	if held != scrolls:
		return "the scrolls in the pack (%d of %d)" % [held, scrolls]
	print("  %d scrolls found, nothing learned" % scrolls)
	return ""


func scrolls_are_read() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var sp := _plain_spell()
	var key := "spell:" + sp
	pc.skills.erase("magic")
	pc.spells = []
	_give(w, pc.inventory, Calligraphy.SCROLL, 1, 0, key)
	if Calligraphy.label(defs, key) != "Scroll: %s" % Calligraphy.thing_words(defs, key):
		return "its words (%s)" % Calligraphy.label(defs, key)
	if not key in Calligraphy.readable(w, defs, pc):
		return "listed to read"
	var why := Commands.apply(w, defs, {"type": "read", "item": Calligraphy.SCROLL, "plan": key})
	if why == "" or pc.spells.has(sp):
		return "without magic it can't be read"
	pc.skills["magic"] = 1.0
	var mods: int = pc.modifiers.size()
	why = Commands.apply(w, defs, {"type": "read", "item": Calligraphy.SCROLL, "plan": key})
	if why != "" or not pc.spells.has(sp):
		return "read: '%s'" % why
	if Inventory.count(pc.inventory, Calligraphy.SCROLL) != 0:
		return "used up"
	if pc.modifiers.size() <= mods and Magic.learn_parts(defs, sp).size() > 0:
		return "at its price"
	# a deeper spell's scroll waits for the mage
	for s2 in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", s2)
		if Calligraphy.scroll_spell(defs, s2) and int(d.get("min_magic", 0)) > 5 and d.get("requires_spells", []).is_empty():
			_give(w, pc.inventory, Calligraphy.SCROLL, 1, 0, "spell:" + s2)
			why = Commands.apply(w, defs, {"type": "read", "item": Calligraphy.SCROLL, "plan": "spell:" + s2})
			if why == "" or not why.contains("magic"):
				return "a deeper spell waits for the magic it asks: '%s'" % why
			break
	# kept through a save, by its spell
	_give(w, pc.inventory, Calligraphy.SCROLL, 2, 0, key)
	var got := Codec.from_dict(Codec.to_dict(w, defs, "check"), defs)
	if got.world == null:
		return "loaded: %s" % got.error
	var pc2 = got.world.pc_entity()
	var ok := false
	for st in pc2.inventory:
		if String(st.item) == Calligraphy.SCROLL and Inventory.plan_of(st).begins_with("spell:"):
			ok = true
	if not ok or Inventory.count_plan(pc2.inventory, Calligraphy.SCROLL, key) != 2:
		return "saved with its spell"
	return _problems(w)


func scrolls_are_written_hard() -> String:
	var table := []
	var cases := [[0, 0], [15, 40], [18, 40], [29, 60], [30, 30], [40, 10], [50, 40], [70, 70], [100, 100]]
	var w := _world()
	var pc = w.pc_entity()
	for c in cases:
		pc.skills["calligraphy"] = float(c[0])
		pc.skills["magic"] = float(c[1])
		table.append("%d/%d %.1f%%" % [c[0], c[1], Calligraphy.scroll_chance(pc) * 100.0])
	print("  calligraphy/magic -> chance: " + ", ".join(table))
	pc.skills["calligraphy"] = 18.0
	pc.skills["magic"] = 40.0
	if Calligraphy.scroll_chance(pc) > Calligraphy.SCROLL_LOW:
		return "low below %d in both" % int(Calligraphy.SCROLL_AT)
	pc.skills["calligraphy"] = 30.0
	pc.skills["magic"] = 30.0
	if absf(Calligraphy.scroll_chance(pc) - Calligraphy.SCROLL_FROM) > 0.001:
		return "a quarter at %d and %d" % [int(Calligraphy.SCROLL_AT), int(Calligraphy.SCROLL_AT)]
	# worth a great deal: more than any plan
	var sp := _plain_spell()
	var key := "spell:" + sp
	var most_plan := 0.0
	for k in Calligraphy.learnable(defs):
		most_plan = maxf(most_plan, Calligraphy.worth(defs, String(k)))
	print("  a scroll of %s is worth %.0f (the dearest plan %.0f)" % [sp, Calligraphy.worth(defs, key), most_plan])
	if Calligraphy.worth(defs, key) <= most_plan:
		return "a scroll is worth more than any plan"
	if Trade.value(w, defs, pc, Inventory.key(Calligraphy.SCROLL, 0, Inventory.NO_EN, key)) <= 0.0:
		return "Trade values it by its spell"
	# written: the player, 60/60, paper and ink, a spell they know
	pc.skills["calligraphy"] = 60.0
	pc.skills["magic"] = 60.0
	pc.spells = [sp]
	_give(w, pc.inventory, "paper", 1)
	_give(w, pc.inventory, "ink", 1)
	var why := Commands.apply(w, defs, {"type": "write_plan", "plan": key})
	if why != "":
		return "begun: %s" % why
	if int(pc.ai.write.until) - int(pc.ai.write.since) != int(Calligraphy.SCROLL_HOURS * Clock.HOUR):
		return "a scroll takes %d hours" % int(Calligraphy.SCROLL_HOURS)
	_run(w, int(Calligraphy.SCROLL_HOURS * Clock.HOUR) + 60, [pc])
	var done: Array = w.events.filter(func(ev): return ev.kind in ["wrote_plan", "plan_ruined"] and String(ev.data.get("plan", "")) == key)
	if done.is_empty():
		return "written or spoiled"
	if done[-1].kind == "wrote_plan" and Inventory.count_plan(pc.inventory, Calligraphy.SCROLL, key) != 1:
		return "the scroll in the pack"
	# the rate, by the roll alone
	var ok := 0
	var tries := 200
	for i in tries:
		_give(w, pc.inventory, "paper", 1)
		_give(w, pc.inventory, "ink", 1)
		if Calligraphy.finish(w, defs, pc, key, [pc.inventory]) == 1:
			ok += 1
		pc.skills["calligraphy"] = 60.0
	var want := Calligraphy.scroll_chance(pc)
	print("  60/60: %d clean in %d (chance %.0f%%)" % [ok, tries, want * 100.0])
	if absf(float(ok) / tries - want) > 0.12:
		return "the rate %.2f against %.2f" % [float(ok) / tries, want]
	return _problems(w)


func villagers_and_scrolls() -> String:
	var w := _world()
	var sp := _plain_spell()
	var key := "spell:" + sp
	var e = _villagers(w)[0]
	# a scribe tries only at a fair chance
	e.skills["calligraphy"] = 18.0
	e.skills["magic"] = 40.0
	e.spells = [sp]
	e.ai["recipes"] = []
	e.ai["plans"] = []
	var stacks := []
	_give(w, stacks, "paper", 3)
	_give(w, stacks, "ink", 3)
	var writable_plans: Array = Calligraphy.writable(w, defs, e)
	if writable_plans.is_empty():
		var j: Dictionary = Calligraphy._job_for(w, defs, e, stacks, 0)
		if not j.is_empty():
			return "a map scribe (18/40) doesn't try a scroll (%s)" % [j]
		e.skills["calligraphy"] = 40.0
		j = Calligraphy._job_for(w, defs, e, stacks, 0)
		if String(j.get("plan", "")) != key:
			return "a scribe at 40/40 tries one (%s)" % [j]
	# a household's mage reads a scroll it holds; one who can't, doesn't
	var w2 := _world()
	var store = Places.store(w2, defs, _villagers(w2)[0], _home(w2))
	if store == null:
		return "a store at home"
	var folk := _villagers(w2)
	for o in folk:
		o.spells = []
		o.skills.erase("magic")
	var pc_home := Places.home_id(w2, w2.pc_entity())
	if pc_home != "homestead":
		return "the player's home"
	# never the player's household: use Brackenford's
	var bfolk: Array = Places.members(w2, "brackenford").filter(func(o): return o.alive and o.id != w2.pc)
	if bfolk.is_empty():
		return "Brackenford's people"
	for o in bfolk:
		o.spells = []
		o.skills.erase("magic")
	var bstore = Places.store(w2, defs, bfolk[0], Places.area(w2, "brackenford"))
	_give(w2, bstore.storage, Calligraphy.SCROLL, 1, 0, key)
	Calligraphy.day(w2, defs)
	if Inventory.count(bstore.storage, Calligraphy.SCROLL) != 1:
		return "kept when nobody there knows magic (to sell)"
	bfolk[0].skills["magic"] = 3.0
	Calligraphy.day(w2, defs)
	if Inventory.count(bstore.storage, Calligraphy.SCROLL) != 0 or not bfolk[0].spells.has(sp):
		return "read by their mage (%s)" % [bfolk[0].spells]
	# their worth: to a mage who doesn't know it more than to one who does
	var k := Inventory.key(Calligraphy.SCROLL, 0, Inventory.NO_EN, key)
	var mage = bfolk[0]
	var other = bfolk[1] if bfolk.size() > 1 else null
	if other != null:
		other.skills["magic"] = 2.0
		if Trade.value(w2, defs, other, k) <= Trade.value(w2, defs, mage, k):
			return "worth more to a mage who doesn't know it (%.1f) than to one who does (%.1f)" % [Trade.value(w2, defs, other, k), Trade.value(w2, defs, mage, k)]
	return _problems(w2)


# --- 15. burying where they lie ---------------------------------------------------------------------

func burying_where_they_lie() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var e = _villagers(w)[0]
	e.pos = _beside(w, pc.pos)
	Needs.die(w, defs, e, "wounds")
	var at: Vector2i = e.pos
	if not Work.placed(w, defs, pc, Graves.PLAIN_PROCESS):
		return "offered beside the body"
	var n_structs := w.structures.size()
	var graves_planned := func(): return w.plans.filter(func(p): return Graves.is_grave(defs, p)).size()
	var n_plans: int = graves_planned.call()   # (0.85: a villager may lay a plan of their own meanwhile)
	var why := Commands.apply(w, defs, {"type": "work", "process": Graves.PLAIN_PROCESS, "repeat": false, "target": e.id})
	if why != "":
		return "begun: %s" % why
	_run(w, 2 * 3600, [pc])
	if e.pos != null:
		return "the body gone"
	if int(e.ai.get(Graves.UNMARKED, 0)) != 1 or int(e.ai.get("grave", 0)) != -1:
		return "unmarked (%s)" % [e.ai.get("grave")]
	if graves_planned.call() != n_plans:
		return "no grave plan"
	for s in w.structures:
		if Graves.is_grave(defs, s):
			return "no marker"
	var raised: Array = w.structures.slice(n_structs).filter(func(s): return String(s.type) != "cairn")   # (0.95: the hidden caches stand as cairns once first worked out)
	if raised.size() > 1:   # (a pile of what they carried, at most)
		return "nothing raised: %s" % [raised.map(func(s): return [s.type, s.pos])]
	if w.events.filter(func(ev): return ev.kind == "buried_plain" and ev.who == [pc.id, e.id]).is_empty():
		return "the event"
	if Work.placed(w, defs, pc, Graves.PLAIN_PROCESS):
		return "nobody left to bury there"
	print("  buried at %s with no marker" % at)
	return _problems(w)


func band_dead_buried_plain() -> String:
	var w := _world()
	var home := _home(w)
	var e = Places.members(w, "brackenford").filter(func(o): return o.alive and o.id != w.pc)[0]
	# one of a band: their home the band's camp
	for b in Social.bonds_of(w, e.id).duplicate():
		var o = w.entities.get(Social.other(b, e.id))
		if o != null and o.kind == "place":
			w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache.erase(e.id)
	var g = Groups._new_group(w, defs, "band", "the Testing band", home.end + Vector2i(30, 30))
	Groups._bind(w, defs, e, g, true)
	w._home_cache.erase(e.id)
	if not Places.is_group_home(Places.home_id(w, e)):
		return "a band's (%s)" % Places.home_id(w, e)
	e.pos = Vector2i(home.end.x + 2, home.get_center().y)
	if not w.map.walkable(e.pos):
		e.pos = _beside(w, e.pos)
	e.bed = null
	Needs.die(w, defs, e, "wounds")
	e.died = w.time - 8 * Clock.HOUR
	Graves.day(w, defs)
	if e.pos != null or int(e.ai.get(Graves.UNMARKED, 0)) != 1:
		return "buried where they lay by the homestead (%s)" % [e.pos]
	var ev: Array = w.events.filter(func(x): return x.kind == "buried_plain" and x.who.has(e.id))
	if ev.is_empty() or ev[0].who.size() < 2 or Places.home_id(w, w.entities[int(ev[0].who[0])]) != "homestead":
		return "by one of the homestead (%s)" % [ev]
	if Graves.plan_for(w, e.id) != null:
		return "no grave for them"
	var p: Array = Array(Invariants.check(w, defs)).filter(func(x): return not String(x).contains("has no shelter"))   # (the check's band has no camp)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- 16. lessons offered ------------------------------------------------------------------------------

func lessons_offered_need_regard() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var e = _villagers(w)[0]
	e.pos = _beside(w, pc.pos)
	e.ai.erase("commit")
	e.ai["offered_at"] = -Clock.DAY * 10
	if Social.bonds_between(w, pc.id, e.id, "friend").is_empty():
		Social.form(w, "friend", pc.id, e.id)
	e.skills["foraging"] = 20.0
	pc.skills["foraging"] = 0.0
	w.opinions[Vector2i(e.id, pc.id)] = 40.0
	if Offers.candidates(w, defs, e).any(func(o): return String(o.get("what", "")) == "teach"):
		return "a friend at 40 offers no lesson unasked"
	var opts: Array = Requests.options(w, defs, pc, e).map(func(o): return String(o[0]))
	if not "teach:foraging" in opts:
		return "asking still a friend's (%s)" % [opts]
	w.opinions[Vector2i(e.id, pc.id)] = 70.0
	if not Offers.candidates(w, defs, e).any(func(o): return String(o.get("what", "")) == "teach"):
		return "someone close (70) offers"
	return _problems(w)


# --- 17. crafting practice from taking things down -----------------------------------------------------

func taking_down_is_crafting_practice() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var fire := _build(w, "campfire")
	if fire.is_empty():
		return "a campfire"
	pc.pos = _beside_struct(w, fire)
	pc.skills["crafting"] = 0.0
	var why := Commands.apply(w, defs, {"type": "dismantle", "structure": int(fire.id)})
	if why != "":
		return "taken down: %s" % why
	var after_fire := float(pc.skills.get("crafting", 0.0))
	if after_fire <= 0.0:
		return "a little crafting from taking a campfire down"
	var hut_h := Dismantle.practice_hours(defs, "hut")
	if hut_h > Dismantle.PRACTICE_MOST or hut_h <= Dismantle.practice_hours(defs, "campfire"):
		return "a hut more than a campfire, held to the most (%.2f)" % hut_h
	# a forged thing taken apart: crafting too
	var c0 := float(pc.skills.get("crafting", 0.0))
	var s0 := float(pc.skills.get("smithing", 0.0))
	_give(w, pc.inventory, "knife", 1)
	Unmake.complete(w, defs, pc, "knife", pc.inventory, pc.inventory)
	if float(pc.skills.get("crafting", 0.0)) <= c0:
		return "a knife taken apart is crafting practice too"
	print("  crafting from nothing: +%.3f a campfire taken down, +%.3f a knife taken apart" % [after_fire, float(pc.skills.crafting) - c0])
	return _problems(w)


# --- 20. deathcap ------------------------------------------------------------------------------------------

func deathcap_findable() -> String:
	var w := _world()
	var d: Dictionary = defs.get_def("processes", "forage_mushrooms")
	var f: Dictionary = {}
	for x in d.finds:
		if String(x.item) == "deathcap":
			f = x
	if f.is_empty() or not f.has("beside"):
		return "the find, with its banks"
	var old := {"item": "deathcap", "share": 0.1, "chance": 0.25, "qty": [1, 1], "season": ["autumn"]}
	var m = w.map
	var forest := 0
	var bank := 0
	var bear_old := 0
	var bear_new := 0
	var bear_bank := 0
	var a_bank := Vector2i(-1, -1)
	for y in m.height:
		for x in m.width:
			var p := Vector2i(x, y)
			if not m.has_tag(p, "forest"):
				continue
			forest += 1
			var sh := Work.find_share(w, f, p)
			var on_bank := sh > float(f.share)
			if on_bank:
				bank += 1
			if Work.bears(p, "deathcap", 0.1):
				bear_old += 1
			if Work.bears(p, "deathcap", sh):
				bear_new += 1
				if on_bank:
					bear_bank += 1
					if a_bank.x < 0 and m.walkable(p):
						a_bank = p
	var pc = w.pc_entity()
	pc.skills["foraging"] = 0.0
	var ch_old := Work.find_chance(defs, pc, d, old)
	var ch_new := Work.find_chance(defs, pc, d, f)
	var r_old := float(bear_old) / forest * ch_old
	var r_new := float(bear_new) / forest * ch_new
	var r_bank := float(bear_bank) / maxi(1, bank) * ch_new
	print("  forest tiles %d, %d of them on a bank (%.1f%%)" % [forest, bank, 100.0 * bank / forest])
	print("  before: autumn only, %.1f%% of the woods bear it, %.2f%% a round of mushrooms (%.1f rounds a find)" % [100.0 * bear_old / forest, 100.0 * r_old, 1.0 / maxf(r_old, 1e-6)])
	print("  after: spring and autumn, %.1f%% of the woods (%.1f%% on the banks), %.2f%% a round anywhere, %.2f%% a round on a bank (%.1f rounds a find)" % [
			100.0 * bear_new / forest, 100.0 * bear_bank / maxi(1, bank), 100.0 * r_new, 100.0 * r_bank, 1.0 / maxf(r_bank, 1e-6)])
	if r_new <= r_old * 1.4 or r_bank < 0.12 or not "spring" in f.season:
		return "more findable, reliably on the banks"
	# a bearing bank spot, worked 200 rounds by the game's own roll, in autumn
	if a_bank.x < 0:
		return "a bank spot that bears it"
	var cal: Dictionary = defs.config.calendar
	for k in 4:
		if Clock.season(w.time, cal) == "autumn":
			break
		w.time += int(cal.season_days) * Clock.DAY
	var into := []
	var made := {}
	for i in 200:
		Work.finds(w, defs, pc, d, a_bank, into, made)
	var got := Inventory.count(into, "deathcap")
	w.ledger_change("deathcap", -got)
	print("  200 rounds on a bank spot that bears it, autumn: %d deathcaps (chance %.0f%%)" % [got, ch_new * 100.0])
	if got < 40:
		return "the roll on a bearing spot (%d)" % got
	return ""


# --- the player's world --------------------------------------------------------------------------------

func the_players_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return "the playtest world doesn't load: %s" % r.error
	var w: World = r.world
	w._defs = defs
	var before := {}
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person":
			before[id] = e.spells.duplicate()
	for id in before:
		if w.entities[id].spells != before[id]:
			return "spells already learned are kept"
	var pc = w.pc_entity()
	print("  %s, day %d: %d alive, %d armouries' worth of stores; scrolls %d" % [pc.name, Clock.day(w.time), w.living_people().size(),
			Places.armouries(w, defs, Places.home_area(w, pc)).size(), w.ledger.get(Calligraphy.SCROLL, 0)])
	var at_load: Array = Array(Invariants.check(w, defs))   # (the world's own complaints, there before this branch: discounted)
	if not at_load.is_empty():
		print("  the world's own complaints at load (discounted): %s" % [at_load])
	Sim.run(w, defs, 2 * 3600)
	var p: Array = Array(Invariants.check(w, defs)).filter(func(x): return not x in at_load)
	return "" if p.is_empty() else "invariants after two hours: %s" % [p]
