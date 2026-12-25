extends SceneTree
## Also 0.99 (wounded_game_slow; the designer: "wounded animals should move slower"): a_wounded_beast_goes_slower.
## 0.99 (stance_hollow_cast; the designer: "I want to drain my enemies and firebolt them", then the
## choice "Foes Only, Foes First, then Anyone, Foes First, then Me, Me Only", beasts counted as
## foes): who pays for a bolt in a fight, for one who knows the hollow art.
## tests/test_hollow099.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Dark := preload("res://sim/systems/dark.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Commands := preload("res://sim/core/commands.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["the_choice_wants_the_art", "foes_only_a_wolf_pays_for_the_firebolt", "foes_only_with_no_foe_near_fights_another_way",
			"foes_first_then_me_pays_myself", "foes_first_then_anyone_draws_on_a_friend", "me_only_pays_as_before",
			"a_wounded_beast_goes_slower"]:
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


func _tile_at(w: World, from: Vector2i, d: int) -> Vector2i:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var p: Vector2i = from + dir * d
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


## The player, a mage who knows the hollow art and Firebolt, the stance Magic, warm enough to pay.
func _mage(w: World):
	var pc = w.pc_entity()
	pc.skills[Magic.SKILL] = 5.0
	Magic.learn(w, defs, pc, Dark.ART)
	Magic.learn(w, defs, pc, "firebolt")
	pc.stance = {"intent": "aggressive", "method": "magic"}
	pc.needs["warmth"] = 90.0
	for o in w.living_people():   # (the household out of the way: nobody near but who the scenario puts there)
		if o != pc and o.pos != null and Combat.dist(o.pos, pc.pos) <= 6:
			o.pos = Vector2i(pc.pos.x + 40, pc.pos.y)
	return pc


func _wolf(w: World, pc, d: int):
	var wolf = Animals.spawn_at(w, defs, "wolf", _tile_at(w, pc.pos, d))
	Combat.engage(w, defs, wolf, pc)
	Combat.engage(w, defs, pc, wolf)
	return wolf


func _cast_from(w: World) -> int:
	for i in range(w.events.size() - 1, -1, -1):
		if String(w.events[i].kind) == "cast":
			return int(w.events[i].data.get("from", -1))
	return -2


func the_choice_wants_the_art() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var why := Commands.apply(w, defs, {"type": "hollow_pay", "mode": "foes"})
	if why == "" or pc.ai.has("hollow_pay"):
		return "chosen without knowing the art"
	_mage(w)
	why = Commands.apply(w, defs, {"type": "hollow_pay", "mode": "foes"})
	if why != "" or Dark.fight_pay(defs, pc) != "foes":
		return "refused to one who knows it: %s" % why
	Commands.apply(w, defs, {"type": "hollow_pay", "mode": "me"})
	return "" if not pc.ai.has("hollow_pay") and Dark.fight_pay(defs, pc) == "me" else "Me only didn't clear it"


func foes_only_a_wolf_pays_for_the_firebolt() -> String:
	var w := _world()
	var pc = _mage(w)
	pc.ai["hollow_pay"] = "foes"
	var wolf = _wolf(w, pc, 1)
	var hp0 := int(wolf.hp)
	if Combat.effective_method(w, defs, pc) != "magic":
		return "the stance gave up its bolt with a wolf beside: %s" % str(Combat.blow_method(w, defs, pc))
	var payer = Combat._bolt_payer(w, defs, pc, wolf, "firebolt")
	if payer != wolf:
		return "the wolf isn't the one to pay: %s" % str(payer)
	Magic.pay(w, defs, pc, "firebolt", wolf.id, payer)
	if float(pc.needs.warmth) < 90.0:
		return "the player paid warmth all the same (%.1f)" % float(pc.needs.warmth)
	if int(wolf.hp) >= hp0:
		return "the wolf paid nothing (hp %d of %d)" % [wolf.hp, hp0]
	if _cast_from(w) != wolf.id:
		return "the cast doesn't say it was drawn from the wolf"
	if int(pc.ai.get("hollow", 0)) <= 0:
		return "a hollow cast left no mark on the caster"
	return ""


func foes_only_with_no_foe_near_fights_another_way() -> String:
	var w := _world()
	var pc = _mage(w)
	pc.ai["hollow_pay"] = "foes"
	_wolf(w, pc, 4)   # within a firebolt's reach (5), past the art's (2)
	var bm: Array = Combat.blow_method(w, defs, pc)
	if String(bm[0]) == "magic" or String(bm[1]) != "no_foe":
		return "with no foe near enough to draw on, the stance still bolts: %s" % str(bm)
	return ""


func foes_first_then_me_pays_myself() -> String:
	var w := _world()
	var pc = _mage(w)
	pc.ai["hollow_pay"] = "foes_me"
	var wolf = _wolf(w, pc, 4)
	if Combat.effective_method(w, defs, pc) != "magic":
		return "gave up the bolt: %s" % str(Combat.blow_method(w, defs, pc))
	var payer = Combat._bolt_payer(w, defs, pc, wolf, "firebolt")
	if payer != null:
		return "someone else pays with no foe in reach: %s" % str(payer)
	Magic.pay(w, defs, pc, "firebolt", wolf.id, payer)
	return "" if float(pc.needs.warmth) < 90.0 else "the player didn't pay"


func foes_first_then_anyone_draws_on_a_friend() -> String:
	var w := _world()
	var pc = _mage(w)
	pc.ai["hollow_pay"] = "foes_any"
	var friend = null
	for o in w.living_people():
		if o != pc:
			friend = o
			break
	if friend == null:
		return "nobody else in the world"
	friend.pos = _tile_at(w, pc.pos, 1)
	friend.tier = 1
	var wolf = _wolf(w, pc, 4)
	var payer = Combat._bolt_payer(w, defs, pc, wolf, "firebolt")
	return "" if payer == friend else "the friend beside wasn't drawn on: %s" % str(payer)


func me_only_pays_as_before() -> String:
	var w := _world()
	var pc = _mage(w)
	var wolf = _wolf(w, pc, 1)
	if Combat._bolt_payer(w, defs, pc, wolf, "firebolt") != null:
		return "Me only drew on someone"
	Magic.pay(w, defs, pc, "firebolt", wolf.id, null)
	return "" if float(pc.needs.warmth) < 90.0 and _cast_from(w) == -1 else "the player didn't pay their own bolt"


func a_wounded_beast_goes_slower() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var deer = Animals.spawn_at(w, defs, "deer", _tile_at(w, pc.pos, 3))
	var d: Dictionary = defs.get_def("animals", "deer")
	var whole_fight := Combat._pace(defs, deer)
	var whole_roam := Animals.tiles_a_minute(d, deer)
	deer.hp = maxi(1, int(deer.hp_max) / 4)
	var hurt_fight := Combat._pace(defs, deer)
	var hurt_roam := Animals.tiles_a_minute(d, deer)
	if hurt_fight <= whole_fight * 1.5:
		return "a deer at a quarter of its HP closes or runs about as fast in a fight (%.1f s a tile, whole %.1f)" % [hurt_fight, whole_fight]
	if hurt_roam >= whole_roam and whole_roam > 1:
		return "a deer at a quarter of its HP goes as far in a minute (%d tiles, whole %d)" % [hurt_roam, whole_roam]
	return ""
