extends SceneTree
## 0.89 "potions" (designer, 2026-12-13): remedies matter more. One scenario per point:
##  1. a healing draught drunk in a fight gives HP back as the round, by itself (the player with no
##     input, a villager the same; the unhurt keep theirs; out of a fight it is refused);
##  2. a village with nobody to brew keeps doses for winter: worth more to it, a round sent for them
##     in autumn, and far traders bring some;
##  3. a dose in hand treats later (a wider window) and shorter (the case runs half its stage), the
##     dose used; an injury's window wider too;
##  4. a band setting out takes remedies as kit (beyond the household's winter reserve);
##  5. remedies never spoil, and an older save's spoil on one is set to 0;
##  6. villagers carry a draught when danger is about (the day step and the hourly tier; the bubble's
##     arm want), never from the winter reserve, never outside danger;
## and a world with all of it round-trips through a save, and an older world's salve-makers know
## the draught. tests/test_potions089.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or
## "FAILED n".   godot --headless --path game --script res://tools/check_potions089.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Remedies := preload("res://sim/systems/remedies.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Commands := preload("res://sim/core/commands.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Far := preload("res://sim/systems/far.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Duel := preload("res://tools/duel_lib.gd")

const DRAUGHT := "healing_draught"

var defs: Defs
var a := ""   # a village of the made world


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["a_hurt_fighter_drinks_by_themself", "a_village_with_no_healer_keeps_doses_for_winter",
			"a_dose_in_hand_treats_later_and_shorter", "a_band_takes_remedies_as_kit", "remedies_never_spoil",
			"villagers_carry_a_draught_in_danger", "it_round_trips_and_old_healers_know_the_draught"]:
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

## A made world and a village of it with two or more people (a).
func _world(p_seed := 5) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"map": "made"})
	w.checks = true
	w._defs = defs
	a = ""
	for x in Rounds.markets(w, defs):
		if not x.get("lone", false):   # (1.2: villages of one are markets too; these checks want a household of two)
			a = String(x.id)
			break
	return w


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func _at(w: World, season: String, day := 2, hour := 10) -> void:
	var i: int = defs.config.calendar.seasons.find(season)
	w.time = (i * int(defs.config.calendar.season_days) + day - 1) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


## Every remedy out of the village's stores and its people's packs; nobody there can brew.
func _bare(w: World, pid: String) -> void:
	for m in Places.members(w, pid):
		m.skills.erase("medicine")
		_strip(w, m.inventory)
	for st in Places.stores(w, defs, Places.area(w, pid)):
		_strip(w, st.storage)


func _strip(w: World, stacks: Array) -> void:
	for st in stacks.duplicate():
		if Remedies.is_remedy(defs, String(st.item)):
			stacks.erase(st)
			w.ledger_change(String(st.item), -int(st.qty))


func _put(w: World, pid: String, item: String, n: int) -> void:
	var st = Raids.store_in(w, Places.area(w, pid))
	Inventory.add(st.storage, item, n)
	w.ledger_change(item, n)


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _home_doses(w: World, pid: String, item := "") -> int:
	var n := 0
	for st in Places.stock(w, defs, Places.area(w, pid)):
		if (item == "" and Remedies.is_remedy(defs, String(st.item))) or String(st.item) == item:
			n += int(st.qty)
	return n


# --- 1. in a fight ------------------------------------------------------------------------------

## The player, hurt below half with a draught in the pack, drinks it as their round with no command
## given; a villager the same; a fighter above half keeps theirs; out of a fight it is refused.
func a_hurt_fighter_drinks_by_themself() -> String:
	var w := Duel.world(defs, 31)
	w._defs = defs
	var pc = w.pc_entity()
	var spot := Duel.wild_tile(w, pc.pos, 14, 6)
	pc.pos = spot
	pc.action = null
	var v = Duel.person(w, defs, "Villager", spot + Vector2i(0, 3), [], "defensive", "melee")
	for who in [pc, v]:
		who.hp_max = 6
		who.hp = 6
		_give(w, who, DRAUGHT, 2)
	if Remedies.refusal(w, defs, pc, DRAUGHT) == "":
		return "out of a fight, a healing draught would do something"
	var wolves := []
	for who in [pc, v]:
		var wolf = Animals.spawn_at(w, defs, "wolf", who.pos + Vector2i(1, 0))
		wolf.hostile = true
		wolves.append(wolf)
		Combat.engage(w, defs, wolf, who)
	if pc.combat.is_empty() or v.combat.is_empty():
		return "the fights didn't start"
	# unhurt (4 of 6: not below half): a round goes by and both draughts stay
	for who in [pc, v]:
		who.hp = 4
		who.combat["next"] = 0
		Combat.tick(w, defs, who)
		if Inventory.count(who.inventory, DRAUGHT) != 2:
			return "%s at 4 of 6 HP drank a draught" % who.name
	var before := w.events.size()
	for who in [pc, v]:
		if who.combat.is_empty():
			return "%s's fight ended before they were hurt" % who.name
		who.hp = 2
		who.combat["next"] = 0
		Combat.tick(w, defs, who)   # (no command for the player: the round is the sim's)
		if Inventory.count(who.inventory, DRAUGHT) != 1:
			return "%s at 2 of 6 HP didn't drink (carries %d)" % [who.name, Inventory.count(who.inventory, DRAUGHT)]
		if int(who.hp) != 5:
			return "%s drank and has %d HP (want 2 + 3)" % [who.name, who.hp]
	var dosed := 0
	for i in range(before, w.events.size()):
		if String(w.events[i].kind) == "dosed" and String(w.events[i].data.get("item", "")) == DRAUGHT:
			dosed += 1
	if dosed != 2:
		return "%d dosed events for the two drinks" % dosed
	# a good one gives back a quarter more (3 x 1.25, rounded)
	pc.hp = 1
	_strip(w, pc.inventory)
	Inventory.add(pc.inventory, DRAUGHT, 1, 0.0, 1)
	w.ledger_change(DRAUGHT, 1)
	pc.combat["next"] = 0
	Combat.tick(w, defs, pc)
	if int(pc.hp) != 5:
		return "a good draught gave back %d (want 4)" % (int(pc.hp) - 1)
	# given by hand in a fight, the dose is the round (never needed)
	pc.hp = 2
	_give(w, pc, DRAUGHT, 1)
	var nxt := w.time + 3
	pc.combat["next"] = nxt
	if Commands.apply(w, defs, {"type": "dose", "item": DRAUGHT}) != "":
		return "drinking one by hand in a fight was refused"
	if int(pc.combat.get("next", 0)) != nxt + int(defs.config.combat.round_seconds):
		return "a dose by hand didn't cost the round (next %d, want %d)" % [int(pc.combat.get("next", 0)), nxt + int(defs.config.combat.round_seconds)]
	return ""


# --- 2. no healer, winter ---------------------------------------------------------------------------

func a_village_with_no_healer_keeps_doses_for_winter() -> String:
	var w := _world()
	if a == "":
		return "no village"
	_at(w, "autumn")
	_bare(w, a)
	var m = Places.members(w, a)[0]
	if not Remedies.short_for_winter(w, defs, m):
		return "a village with nobody to brew and no doses isn't short for winter"
	var bare_worth := Trade.value(w, defs, m, "fever_draught")
	m.skills["medicine"] = 2.0   # a brewer at home
	w.time += Clock.HOUR   # (the reading is kept an hour)
	if Remedies.short_for_winter(w, defs, m):
		return "a village with a brewer is short for winter"
	var brewer_worth := Trade.value(w, defs, m, "fever_draught")
	if bare_worth < brewer_worth * 1.5:
		return "a fever draught worth %.2f with no healer, %.2f with one" % [bare_worth, brewer_worth]
	m.skills.erase("medicine")
	w.time += Clock.HOUR
	# with its doses laid by it isn't short any more
	_put(w, a, "fever_draught", Remedies.WINTER_DOSES)
	if Remedies.short_for_winter(w, defs, m) or Remedies.winter_short(w, defs, a, Places.stock(w, defs, Places.area(w, a))) != 0:
		return "with %d doses laid by, still short" % Remedies.WINTER_DOSES
	_bare(w, a)
	# the round's lack: other lacks met (firewood, seed, everyone armed, tools), autumn sends for remedies
	_put(w, a, "firewood", 400)
	for st in defs.ids("items"):
		if "seed" in defs.get_def("items", st).get("tags", []) or String(st).ends_with("_seed"):
			_put(w, a, String(st), 20)
	for o in Places.members(w, a):
		_give(w, o, "spear", 1)
	for i in 8:   # (1.2: and the tools its work wants that nobody at home can make, Rounds.tool_want)
		var tw: String = Rounds.tool_want(w, defs, a)
		if tw == "":
			break
		_put(w, a, tw, 1)
	var mk := {}
	for x in Rounds.markets(w, defs):
		if String(x.id) == a:
			mk = x
	var want: Dictionary = Rounds.want_of(w, defs, mk)
	if String(want.get("k", "")) != "remedy" or int(want.get("n", 0)) != Remedies.WINTER_DOSES:
		return "autumn, no healer, no doses: the village's lack is %s" % [want]
	if not Rounds.wants_item(defs, want, "wound_salve") or Rounds.wants_item(defs, want, "barley"):
		return "a remedy round is after the wrong things"
	if Rounds.want_words(defs, "remedy") != "remedies":
		return "the round's words: '%s'" % Rounds.want_words(defs, "remedy")
	_at(w, "summer")
	if String(Rounds.want_of(w, defs, mk).get("k", "")) == "remedy":
		return "a remedy round in summer"
	# far traders carry a few
	Far.ensure(w, defs)
	var fp: Array = w.far.get("places", [])
	if fp.is_empty():
		return "no far places"
	var pk: Dictionary = Far._pack(w, defs, fp[0])
	var got := {}
	for st in pk.stacks:
		got[String(st.item)] = int(got.get(String(st.item), 0)) + int(st.qty)
	for r in defs.config.far.trader.get("remedies", []):
		if int(got.get(String(r.item), 0)) < int(r.qty):
			return "a far trader's pack lacks %s: %s" % [r.item, got]
	if pk.kit.has(DRAUGHT):
		return "the trader's doses are kit (never sold)"
	return ""


# --- 3. a dose in hand ------------------------------------------------------------------------------

func a_dose_in_hand_treats_later_and_shorter() -> String:
	var w := Duel.world(defs, 33)
	w._defs = defs
	var spot := Duel.wild_tile(w, w.pc_entity().pos, 14, 6)
	var healer = Duel.person(w, defs, "Healer", spot, [], "defensive", "melee")
	healer.skills["medicine"] = 5.0
	var late_days := float(defs.get_def("diseases", "fever").treat_within_days) * 1.25
	var sick := []
	for i in 3:
		var p = Duel.person(w, defs, "Sick %d" % i, spot + Vector2i(1, i), [], "defensive", "melee")
		p.conditions.append({"id": "fever", "since": w.time - int(late_days * Clock.DAY), "stage": 0, "stage_since": w.time, "treated": false})
		sick.append(p)
	# past the plain window, no dose: too late
	if Disease.treat(w, defs, healer, sick[0]) == "":
		return "treated past the window with nothing in hand"
	# with a cordial in hand: treated, the case quick, the cordial used
	_give(w, healer, "berry_cordial", 1)
	if Disease.treat(w, defs, healer, sick[1]) != "":
		return "past the plain window, inside the wider one, with a cordial in hand: not treated"
	var c: Dictionary = sick[1].conditions[0]
	if not c.get("treated", false) or int(c.get("quick", 0)) != 1:
		return "treated with a dose: %s" % [c]
	if Inventory.count(healer.inventory, "berry_cordial") != 0:
		return "the cordial wasn't used"
	# far past even the wider window: too late with a dose too (and the dose kept)
	var gone = Duel.person(w, defs, "Gone", spot + Vector2i(2, 0), [], "defensive", "melee")
	gone.conditions.append({"id": "fever", "since": w.time - int(late_days * 2.0 * Clock.DAY), "stage": 0, "stage_since": w.time, "treated": false})
	_give(w, healer, "berry_cordial", 1)
	if Disease.treat(w, defs, healer, gone) == "" or Inventory.count(healer.inventory, "berry_cordial") != 1:
		return "twice the window: treated, or the dose spent for nothing"
	# shorter: in a stage 60% through, the quick case is over, a plain treated one isn't
	var plain = sick[2]
	plain.conditions[0]["since"] = w.time
	_strip(w, healer.inventory)
	if Disease.treat(w, defs, healer, plain) != "" or int(plain.conditions[0].get("quick", 0)) != 0:
		return "a plain treatment in the window: %s" % [plain.conditions]
	var days := float(Disease.stage_def(defs, c).days)
	for p in [sick[1], plain]:
		p.conditions[0]["stage_since"] = w.time - int(days * 0.6 * Clock.DAY)
		Disease._advance(w, defs, p)
	if not sick[1].conditions.is_empty():
		return "treated with a dose, 60%% through its stage: still sick"
	if plain.conditions.is_empty():
		return "treated plainly, 60%% through its stage: already well"
	# an injury: past its window, inside the wider one, a salve in hand treats it
	var inj_id := ""
	for iid in defs.ids("injuries"):
		if float(defs.get_def("injuries", iid).treat_within_hours) > 0.0:
			inj_id = String(iid)
			break
	if inj_id == "":
		return "no treatable injury"
	var hrs := float(defs.get_def("injuries", inj_id).treat_within_hours) * 1.25
	var hurt := []
	for i in 2:
		var p = Duel.person(w, defs, "Hurt %d" % i, healer.pos + Vector2i(-1, i), [], "defensive", "melee")
		p.injuries.append({"id": inj_id, "since": w.time - int(hrs * Clock.HOUR), "treated": false})
		hurt.append(p)
	if Injuries.treat(w, defs, healer, hurt[0]) == "":
		return "an injury past its window treated with nothing in hand"
	_give(w, healer, "woundwort_poultice", 1)
	if Injuries.treat(w, defs, healer, hurt[1]) != "" or not hurt[1].injuries.is_empty():
		return "an injury inside the wider window, a poultice in hand: not treated"
	if Inventory.count(healer.inventory, "woundwort_poultice") != 0:
		return "the poultice wasn't used"
	return ""


# --- 4. a band's kit -----------------------------------------------------------------------------

func a_band_takes_remedies_as_kit() -> String:
	var w := _world()
	if a == "":
		return "no village"
	_bare(w, a)
	var ms: Array = Places.members(w, a)
	if ms.size() < 2:
		return "a village of one"
	var area := Places.area(w, a)
	for m in ms:
		m.pos = Places.beside(w, defs, Raids.store_in(w, area), area.get_center())
	_put(w, a, DRAUGHT, 3)
	_put(w, a, "fever_draught", Remedies.WINTER_DOSES)   # (the winter reserve is what cures: draughts are kit)
	_put(w, a, "wound_salve", 2)
	var leader = ms[0]
	var f = ms[1]
	var err: String = Sally.start(w, defs, leader, {"k": "trip", "tk": "hunt", "g": -1, "x": area.get_center().x, "y": area.get_center().y}, [f])
	if err != "":
		return "the band didn't set out: %s" % err
	for who in [leader, f]:
		if Inventory.count(who.inventory, DRAUGHT) != 1:
			return "%s set out with %d draughts" % [who.name, Inventory.count(who.inventory, DRAUGHT)]
	if Inventory.count(leader.inventory, "wound_salve") != 1 or Inventory.count(f.inventory, "wound_salve") != 0:
		return "the band's salve: leader %d, follower %d" % [Inventory.count(leader.inventory, "wound_salve"), Inventory.count(f.inventory, "wound_salve")]
	# a household down to its winter reserve sends nobody out with one
	var w2 := _world()
	_bare(w2, a)
	var ms2: Array = Places.members(w2, a)
	var area2 := Places.area(w2, a)
	for m in ms2:
		m.pos = Places.beside(w2, defs, Raids.store_in(w2, area2), area2.get_center())
	_put(w2, a, "fever_draught", Remedies.WINTER_DOSES)
	Sally.start(w2, defs, ms2[0], {"k": "trip", "tk": "hunt", "g": -1, "x": area2.get_center().x, "y": area2.get_center().y}, [ms2[1]])
	if Inventory.count(ms2[0].inventory, "fever_draught") + Inventory.count(ms2[1].inventory, "fever_draught") != 0 or _home_doses(w2, a, "fever_draught") != Remedies.WINTER_DOSES:
		return "the winter reserve went out with the band"
	return ""


# --- 5. never spoil ------------------------------------------------------------------------------

func remedies_never_spoil() -> String:
	for id in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		if d.has("remedy") and d.has("spoilage"):
			return "%s spoils" % id
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "fever_draught", 2)
	pc.inventory[-1]["spoil"] = 300.0   # (an older save's stack)
	var st = Raids.store_in(w, Places.area(w, a)) if a != "" else null
	if st != null:
		Inventory.add(st.storage, "egg_posset", 1, 120.0)
		w.ledger_change("egg_posset", 1)
	var w2 := _reload(w)
	if w2 == null:
		return "the world didn't reload"
	for s in w2.pc_entity().inventory:
		if Remedies.is_remedy(defs, String(s.item)) and float(s.spoil) != 0.0:
			return "a carried %s kept spoil %.1f on loading" % [s.item, s.spoil]
	for s2 in w2.structures:
		for s in s2.get("storage", []):
			if Remedies.is_remedy(defs, String(s.item)) and float(s.spoil) != 0.0:
				return "a stored %s kept spoil %.1f on loading" % [s.item, s.spoil]
	return ""


# --- 6. danger about -------------------------------------------------------------------------------

func villagers_carry_a_draught_in_danger() -> String:
	var w := _world()
	if a == "":
		return "no village"
	_at(w, "autumn")   # wolves
	_bare(w, a)
	var ms: Array = Places.members(w, a)
	if ms.size() < 2:
		return "a village of one"
	var area := Places.area(w, a)
	_put(w, a, DRAUGHT, 2)
	_put(w, a, "fever_draught", Remedies.WINTER_DOSES)   # (the winter reserve: what cures)
	if not Remedies.danger(w, defs, a):
		return "autumn isn't danger"
	if Remedies.draught_want(w, defs, ms[0], Places.stock(w, defs, area)) != DRAUGHT:
		return "the arm want doesn't name a draught (the bubble's arm fetches it)"
	Remedies.arm_day(w, defs, ms[0])   # the day step (and tier 3's day)
	if Inventory.count(ms[0].inventory, DRAUGHT) != 1:
		return "the day step: %s carries %d draughts in wolf season" % [ms[0].name, Inventory.count(ms[0].inventory, DRAUGHT)]
	Remedies.arm_day(w, defs, ms[0])
	if Inventory.count(ms[0].inventory, DRAUGHT) != 1:
		return "a second day took a second draught"
	Tiers._arm_hour(w, defs, ms[1], area)   # the hourly tier's arm
	if Inventory.count(ms[1].inventory, DRAUGHT) != 1:
		return "the hourly tier: %s carries %d draughts" % [ms[1].name, Inventory.count(ms[1].inventory, DRAUGHT)]
	if _home_doses(w, a, DRAUGHT) != 0:
		return "%d draughts left at home (want 0: two taken)" % _home_doses(w, a, DRAUGHT)
	# the reserve stays: a third villager takes no remedy that cures
	if ms.size() > 2:
		Remedies.arm_day(w, defs, ms[2])
		if Inventory.count(ms[2].inventory, DRAUGHT) + Inventory.count(ms[2].inventory, "fever_draught") != 0 or _home_doses(w, a, "fever_draught") != Remedies.WINTER_DOSES:
			return "the winter reserve was taken"
	if Remedies.draught_want(w, defs, ms[0], Places.stock(w, defs, area)) != "":
		return "one who carries a draught wants another"
	# the carried draught stays in the pack when they put things away
	if Remedies.to_shelf(defs, ms[0]) or Remedies.keep_back(defs, DRAUGHT, 1) != 0:
		return "the carried draught would go back on the shelf"
	# a brewer at home: the shelf is for the sick (no draught brewed for it), and in danger a draught
	# or two are brewed as kit once the shelf is full
	var h = ms[0]
	h.skills["medicine"] = 2.0
	Knowledge._add(h, Knowledge.PROCESS + Remedies.DRAUGHT_RECIPE)
	_strip(w, h.inventory)
	for st in Places.stores(w, defs, area):
		_strip(w, st.storage)
	for it in [["water", 4], ["bloodberry", 2], ["woundwort", 4]]:
		_put(w, a, it[0], it[1])
	if Remedies.brew_pid(w, defs, h, null, a) == Remedies.DRAUGHT_RECIPE:
		return "a healing draught brewed for the sick's shelf"
	if Remedies.kit_pid(w, defs, h, a) != Remedies.DRAUGHT_RECIPE:
		return "in wolf season a brewer brews no draught as kit (%s)" % Remedies.kit_pid(w, defs, h, a)
	_put(w, a, DRAUGHT, Remedies.DANGER_DRAUGHTS)
	if Remedies.kit_pid(w, defs, h, a) != "":
		return "a brewer brews draughts past %d at home" % Remedies.DANGER_DRAUGHTS
	# out of danger (spring: no wolves now or next) nobody takes one
	var w2 := _world()
	_at(w2, "spring")
	_bare(w2, a)
	_put(w2, a, DRAUGHT, Remedies.WINTER_DOSES + 2)
	if Remedies.danger(w2, defs, a):
		return "spring is danger"
	var m2 = Places.members(w2, a)[0]
	Remedies.arm_day(w2, defs, m2)
	if Inventory.count(m2.inventory, DRAUGHT) != 0:
		return "a draught taken in spring"
	m2.skills["medicine"] = 2.0
	Knowledge._add(m2, Knowledge.PROCESS + Remedies.DRAUGHT_RECIPE)
	_strip(w2, Raids.store_in(w2, Places.area(w2, a)).storage)
	for it in [["water", 4], ["bloodberry", 2], ["woundwort", 4]]:
		_put(w2, a, it[0], it[1])
	if Remedies.kit_pid(w2, defs, m2, a) != "":
		return "a draught brewed as kit in spring"
	# the player is never armed for: their pack is theirs
	_at(w2, "autumn")
	if Remedies.draught_want(w2, defs, w2.pc_entity(), Places.stock(w2, defs, Places.area(w2, a))) != "":
		return "the player is handed a draught"
	return ""


# --- the save ---------------------------------------------------------------------------------------

func it_round_trips_and_old_healers_know_the_draught() -> String:
	var w := _world()
	if a == "":
		return "no village"
	var ms: Array = Places.members(w, a)
	var p = ms[0]
	p.conditions.append({"id": "fever", "since": w.time, "stage": 0, "stage_since": w.time, "treated": true, "quick": 1})
	_give(w, p, DRAUGHT, 1)
	var d1 := Codec.to_dict(w, defs, "t")
	var w2 := _reload(w)
	if w2 == null:
		return "the world didn't reload"
	var d2 := Codec.to_dict(w2, defs, "t")
	for k in ["saved_at", "saved_at_utc"]:
		d1.erase(k)
		d2.erase(k)
	if JSON.stringify(d1) != JSON.stringify(d2):
		for k in d1:
			if JSON.stringify(d1[k]) != JSON.stringify(d2.get(k)):
				if d1[k] is Array and d2.get(k) is Array:
					for i in mini(d1[k].size(), d2[k].size()):
						if JSON.stringify(d1[k][i]) != JSON.stringify(d2[k][i]):
							return "to_dict differs after a reload at %s[%d]: %s vs %s" % [k, i, JSON.stringify(d1[k][i]).left(600), JSON.stringify(d2[k][i]).left(600)]
				return "to_dict differs after a reload at %s" % k
		return "to_dict differs after a reload"
	# an older world (no know089 mark): whoever knows the salve learns the draught on load
	var h = ms[1] if ms.size() > 1 else ms[0]
	Knowledge._add(h, Knowledge.PROCESS + Remedies.SALVE_RECIPE)
	var home = w.entities[w.homestead]
	home.ai.erase(Remedies.KNOW_MARK)
	var w3 := _reload(w)
	var h3 = w3.entities[h.id]
	if not Knowledge.can_make(defs, h3, Remedies.DRAUGHT_RECIPE):
		return "an older world's salve-maker doesn't know the draught"
	if int(w3.entities[w3.homestead].ai.get(Remedies.KNOW_MARK, 0)) != 1:
		return "the older world wasn't marked"
	# a world founded now is marked already (nothing to teach on load)
	if int(_world().entities[w.homestead].ai.get(Remedies.KNOW_MARK, 0)) != 1:
		return "a new world isn't marked"
	return ""
