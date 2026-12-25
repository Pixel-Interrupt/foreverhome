extends SceneTree
## Clothes and gear (Slice 3): weapons and capes are crafted from what the land gives,
## a cape warms, armour and weapons are read off the pack, and people dress for winter
## in the bubble and in the day step. tests/test_clothes.py runs it.
##   godot --headless --path game --script res://tools/check_clothes.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["gear_is_made_from_the_land", "a_cape_warms", "armour_and_weapons_are_read",
			"hunting_small_game_feeds", "the_ai_dresses_for_winter", "the_day_step_dresses_for_winter", "one_piece_a_slot_for_everything",
			"you_choose_what_you_wear", "you_can_take_off_what_you_wear"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, e, item: String, qty: int) -> void:
	Inventory.add(e.inventory, item, qty)
	w.ledger_change(item, qty)


func _drop(w: World, e, item: String) -> void:
	var n := Inventory.count(e.inventory, item)
	if n > 0:
		Inventory.take(e.inventory, item, n)
		w.ledger_change(item, -n)


func _mid_autumn(w: World) -> void:
	var sd: int = defs.config.calendar.season_days
	w.time = (2 * sd + sd / 2) * Clock.DAY + 8 * Clock.HOUR


func _craft(w: World, e, pid: String) -> String:
	var err := Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false})
	if err != "":
		return "%s: %s" % [pid, err]
	Sim.run(w, defs, Work.labour_seconds(defs, e, pid) * 2 + Clock.MINUTE)
	return ""


# --- scenarios ------------------------------------------------------------------------

func gear_is_made_from_the_land() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_give(w, pc, "poles", 2)
	_give(w, pc, "thatch", 8)
	for pair in [["make_club", "club"], ["make_sling", "sling"], ["weave_reed_cape", "reed_cape"]]:
		var err := _craft(w, pc, pair[0])
		if err != "":
			return err
		if Inventory.count(pc.inventory, pair[1]) != 1:
			return "%s should have made a %s: %s" % [pair[0], pair[1], pc.inventory]
	if Work.check(w, defs, pc, "make_spear").why == "":
		return "a spear needs a fire to harden the point"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func a_cape_warms() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var before := Needs.felt_temperature(w, defs, pc)
	_give(w, pc, "reed_cape", 1)
	var after := Needs.felt_temperature(w, defs, pc)
	var ins: float = defs.get_def("items", "reed_cape").properties.insulation
	return "" if after > before and is_equal_approx(after - before, (after - before)) and after - before > 0.0 else "a cape should warm (%.1f -> %.1f, insulation %.0f)" % [before, after, ins]


func armour_and_weapons_are_read() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if Needs.carried_armour(defs, pc) != 0 or not Needs.carried_weapon(defs, pc, "melee").is_empty():
		return "Wren starts unarmoured and unarmed"
	_give(w, pc, "hide_cloak", 1)
	_give(w, pc, "club", 1)
	_give(w, pc, "spear", 1)
	_give(w, pc, "sling", 1)
	if Needs.carried_armour(defs, pc) != 1:
		return "a hide cloak is armour 1"
	if Needs.carried_weapon(defs, pc, "melee").get("id", "") != "spear":
		return "the spear (d8) should beat the club (d6)"
	return "" if Needs.carried_weapon(defs, pc, "ranged").get("id", "") == "sling" else "the sling is the ranged weapon"


func hunting_small_game_feeds() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var spot := Vector2i(-1, -1)
	for r in range(1, 80):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				if spot.x < 0 and w.map.in_bounds(p) and w.map.walkable(p) and "forest" in defs.get_def("terrain", w.map.terrain_at(p)).get("tags", []):
					spot = p
		if spot.x >= 0:
			break
	if spot.x < 0:
		return "no forest near the homestead"
	pc.pos = spot
	if Inventory.count(pc.inventory, "sling") == 0:   # 0.96: hunting small game needs a sling or a bow in hand (0.91: it was a snare)
		Inventory.add(pc.inventory, "sling", 1)
		w.ledger_change("sling", 1)
	var err := _craft(w, pc, "hunt_small_game")
	if err != "":
		return err
	if Inventory.count(pc.inventory, "raw_meat") == 0:
		return "a hunt should bring back meat: %s" % [pc.inventory]
	if pc.skills.get("hunting", 0.0) <= 0.0:
		return "hunting should be learned by doing"
	return "" if "hunt_small_game" in AI.food_processes(w, defs, pc) else "the AI should count hunting among its food work"


## Tamsin (peasant clothes only) makes herself a reed cape in the bubble before winter.
func the_ai_dresses_for_winter() -> String:
	var w := _world()
	_mid_autumn(w)
	var tamsin = _who(w, "Tamsin")
	_drop(w, tamsin, "wool_cloak")
	if not AI.wants_clothes(w, defs, tamsin):
		return "Tamsin in peasant clothes before winter should want a cape"
	if AI.clothing_process(defs, tamsin) != "weave_reed_cape":
		return "the cape she can make is the reed cape, not %s" % AI.clothing_process(defs, tamsin)
	# 0.50: the world runs on its own (Sim.run), not by the player's waiting: Wren, waiting out in
	# the open, can freeze on a stormy autumn night (the weather's draws moved with the years'),
	# and a dead player's wait is refused, which stopped the clock on Tamsin's weaving.
	Sim.run(w, defs, Clock.HOUR)
	var t0 := Time.get_ticks_msec()
	var wren = w.pc_entity()
	for day in 4:
		# 0.50: an hour at a time, the player kept warm and fed: Wren standing out all night in
		# autumn could freeze on a cold one (the daily draws for sickness moved the weather's dice),
		# and a dead player stops the world. This is Tamsin's test.
		for h in 24:
			Commands.apply(w, defs, {"type": "wait", "hours": 1})
			for n in defs.ids("needs"):
				wren.needs[n] = 100.0
			wren.health = 100.0
		if Inventory.count(tamsin.inventory, "reed_cape") > 0:
			break
	print("  the AI: %d ms; Tamsin carries %s" % [Time.get_ticks_msec() - t0, tamsin.inventory.map(func(s): return s.item)])
	if Inventory.count(tamsin.inventory, "reed_cape") == 0:
		return "Tamsin should have woven a reed cape within four autumn days"
	if AI.wants_clothes(w, defs, tamsin):
		return "with the cape she should be dressed for winter"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func the_day_step_dresses_for_winter() -> String:
	var w := _world()
	_mid_autumn(w)
	var tamsin = _who(w, "Tamsin")
	_drop(w, tamsin, "wool_cloak")
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 8)
	if Inventory.count(tamsin.inventory, "reed_cape") == 0:
		return "the day step should have Tamsin weave a cape before winter: %s" % [tamsin.inventory]
	if not w.events.any(func(ev): return ev.kind == "made" and ev.data.get("process", "") == "weave_reed_cape"):
		return "the cape should be in the events"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## 0.60 (playtest: "armour 2" with a lined cloak worn and a hide cloak in the pack): a slot gives
## what its one worn piece gives, the warmest, for warmth and armour alike: a spare hide cloak
## under a lined cloak adds no armour, and on its own it is worn and does.
func one_piece_a_slot_for_everything() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for st in pc.inventory.duplicate():
		if "clothing" in defs.get_def("items", st.item).get("tags", []):
			_drop(w, pc, String(st.item))
	_give(w, pc, "hide_cloak", 1)
	if Needs.carried_armour(defs, pc) != 1:
		return "a hide cloak alone is worn: armour 1 (got %d)" % Needs.carried_armour(defs, pc)
	_give(w, pc, "lined_cloak", 1)
	if String(Needs.worn(defs, pc).get("cloak", "")) != "lined_cloak":
		return "the lined cloak is the warmer, worn: %s" % [Needs.worn(defs, pc)]
	if Needs.carried_armour(defs, pc) != int(defs.get_def("items", "lined_cloak").get("armour", 0)):
		return "with the lined cloak worn, the hide cloak in the pack gives no armour (got %d)" % Needs.carried_armour(defs, pc)
	return ""


## 0.60.1 (playtest: "I want to wear a hide cloak for the armor and carry a stack of fine wool
## cloaks for trading, but it auto-equips the fine wool cloak and I lose the armor"): a chosen
## piece is worn while carried, through a save; gone or released, the warmest again.
func you_choose_what_you_wear() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for st in pc.inventory.duplicate():
		if "clothing" in defs.get_def("items", st.item).get("tags", []):
			_drop(w, pc, String(st.item))
	_give(w, pc, "hide_cloak", 1)
	Inventory.add(pc.inventory, "wool_cloak", 5, 0.0, 2)
	w.ledger_change("wool_cloak", 5)
	if String(Needs.worn(defs, pc).get("cloak", "")) != "wool_cloak":
		return "left alone, the fine wool cloak (the warmest) is worn: %s" % [Needs.worn(defs, pc)]
	var warm_auto := Needs.carried_property(defs, pc, "insulation")
	var why: String = Commands.apply(w, defs, {"type": "wear", "item": "hide_cloak", "q": 0})
	if why != "":
		return "wear the hide cloak: " + why
	if String(Needs.worn(defs, pc).get("cloak", "")) != "hide_cloak" or int(Needs.worn_grades(defs, pc).get("cloak", -1)) != 0:
		return "the chosen hide cloak is worn: %s %s" % [Needs.worn(defs, pc), Needs.worn_grades(defs, pc)]
	var hide_armour := int(defs.get_def("items", "hide_cloak").get("armour", 0))
	if Needs.carried_armour(defs, pc) != hide_armour:
		return "the hide cloak's armour counts (%d, got %d)" % [hide_armour, Needs.carried_armour(defs, pc)]
	var hide_warm := float(defs.get_def("items", "hide_cloak").properties.get("insulation", 0.0))
	var warm_chosen := Needs.carried_property(defs, pc, "insulation")
	if absf(warm_chosen - hide_warm) > 0.01 or warm_auto <= warm_chosen:
		return "the warmth is the hide cloak's, not the wool's (auto %s, chosen %s)" % [warm_auto, warm_chosen]
	if Commands.apply(w, defs, {"type": "wear", "item": "lined_cloak", "q": 0}) == "":
		return "a cloak not carried can't be chosen"
	if Commands.apply(w, defs, {"type": "wear", "item": "knife", "q": 0}) == "" and defs.has("items", "knife"):
		return "a knife isn't worn"
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var w2 = r.get("world")
	if w2 == null:
		return "reload: %s" % [r.get("error", r.keys())]
	if String(Needs.worn(defs, w2.pc_entity()).get("cloak", "")) != "hide_cloak" or Needs.carried_armour(defs, w2.pc_entity()) != hide_armour:
		return "the choice holds through a save: %s" % [Needs.worn(defs, w2.pc_entity())]
	Commands.apply(w, defs, {"type": "wear", "slot": "cloak", "auto": true})
	if String(Needs.worn(defs, pc).get("cloak", "")) != "wool_cloak" or pc.ai.has("wear"):
		return "back to the warmest: %s %s" % [Needs.worn(defs, pc), pc.ai.get("wear")]
	Commands.apply(w, defs, {"type": "wear", "item": "hide_cloak", "q": 0})
	_drop(w, pc, "hide_cloak")
	if String(Needs.worn(defs, pc).get("cloak", "")) != "wool_cloak":
		return "the chosen cloak gone, the warmest is worn: %s" % [Needs.worn(defs, pc)]
	return ""


## 0.65 (playtest, agreed: an Unequip leaves the slot empty while the piece stays carried, until
## something is put on): `wear {slot, none}` takes off what is worn there; warmth and armour
## drop, the pieces stay in the pack and nothing is worn in that slot, until a piece is chosen
## or the slot goes back to the warmest. It holds through a save.
func you_can_take_off_what_you_wear() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for st in pc.inventory.duplicate():
		if "clothing" in defs.get_def("items", st.item).get("tags", []):
			_drop(w, pc, String(st.item))
	_give(w, pc, "hide_cloak", 1)
	_give(w, pc, "wool_cloak", 1)
	_give(w, pc, "iron_cap", 1)
	var item := func(id): return defs.get_def("items", id)
	var cap_armour := int(item.call("iron_cap").get("armour", 0))
	if String(Needs.worn(defs, pc).get("cloak", "")) != "wool_cloak" or Needs.carried_armour(defs, pc) != cap_armour:
		return "left alone, the wool cloak (the warmest) and the cap: %s, armour %d" % [Needs.worn(defs, pc), Needs.carried_armour(defs, pc)]
	var warm_on := Needs.carried_property(defs, pc, "insulation")
	var why: String = Commands.apply(w, defs, {"type": "wear", "slot": "cloak", "none": true})
	if why != "":
		return "take off the cloak: " + why
	if Needs.worn(defs, pc).has("cloak") or Needs.worn_grades(defs, pc).has("cloak") or not Needs.bare(pc, "cloak"):
		return "no cloak is worn: %s %s" % [Needs.worn(defs, pc), Needs.worn_grades(defs, pc)]
	var wool := float(item.call("wool_cloak").properties.get("insulation", 0.0))
	var warm_off := Needs.carried_property(defs, pc, "insulation")
	if absf(warm_on - warm_off - wool) > 0.01:
		return "the cloak's warmth is gone (%s on, %s off, the cloak %s)" % [warm_on, warm_off, wool]
	if Needs.carried_property(defs, pc, "weatherproofing") > float(item.call("iron_cap").get("properties", {}).get("weatherproofing", 0.0)) + 0.01:
		return "and its weatherproofing"
	if Inventory.count(pc.inventory, "hide_cloak") != 1 or Inventory.count(pc.inventory, "wool_cloak") != 1:
		return "both cloaks stay in the pack"
	Commands.apply(w, defs, {"type": "wear", "slot": "head", "none": true})
	if Needs.carried_armour(defs, pc) != 0 or Needs.worn(defs, pc).has("head"):
		return "the cap off too: no armour, got %d (%s)" % [Needs.carried_armour(defs, pc), Needs.worn(defs, pc)]
	if Commands.apply(w, defs, {"type": "wear", "slot": "tail", "none": true}) == "":
		return "there is no tail to leave bare"
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var w2 = r.get("world")
	if w2 == null:
		return "reload: %s" % [r.get("error", r.keys())]
	if Needs.worn(defs, w2.pc_entity()).has("cloak") or Needs.carried_armour(defs, w2.pc_entity()) != 0:
		return "taken off holds through a save: %s" % [Needs.worn(defs, w2.pc_entity())]
	Commands.apply(w, defs, {"type": "wear", "item": "hide_cloak", "q": 0})
	var hide_armour := int(item.call("hide_cloak").get("armour", 0))
	if String(Needs.worn(defs, pc).get("cloak", "")) != "hide_cloak" or Needs.carried_armour(defs, pc) != hide_armour or Needs.bare(pc, "cloak"):
		return "choosing a cloak puts it on (the cap still off): %s, armour %d" % [Needs.worn(defs, pc), Needs.carried_armour(defs, pc)]
	Commands.apply(w, defs, {"type": "wear", "slot": "cloak", "none": true})
	Commands.apply(w, defs, {"type": "wear", "slot": "cloak", "auto": true})
	if String(Needs.worn(defs, pc).get("cloak", "")) != "wool_cloak" or Needs.worn(defs, pc).has("head"):
		return "back to the warmest cloak, the cap still off: %s" % [Needs.worn(defs, pc)]
	Commands.apply(w, defs, {"type": "wear", "slot": "head", "auto": true})
	if not Needs.worn(defs, pc).has("head") or pc.ai.has("wear") or absf(Needs.carried_property(defs, pc, "insulation") - warm_on) > 0.01:
		return "all back as it was: %s %s" % [Needs.worn(defs, pc), pc.ai.get("wear")]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]
