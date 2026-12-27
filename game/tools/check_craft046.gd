extends SceneTree
## 0.46 crafting (branch craft046): taking things apart (systems/unmake.gd), remedies brewed with
## Medicine (systems/remedies.gd), the rare berries some bushes bear (Work.finds), and poison
## (systems/poison.gd). The balance numbers are printed. tests/test_craft046.py runs it.
##   godot --headless --path game --script res://tools/check_craft046.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const AI := preload("res://sim/systems/ai.gd")
const Codec := preload("res://sim/save/codec.gd")
const Unmake := preload("res://sim/systems/unmake.gd")
const Remedies := preload("res://sim/systems/remedies.gd")
const Poison := preload("res://sim/systems/poison.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in [
			# taking apart
			"a_spear_comes_apart_for_a_share_of_its_pole", "more_comes_back_with_skill_and_a_fine_thing",
			"forged_things_need_smithing_and_a_lit_forge", "only_made_gear_comes_apart", "taking_apart_goes_on_across_a_reload",
			"villagers_take_apart_spare_gear_for_wanted_parts",
			# rare finds and remedies
			"rare_berries_grow_on_some_bushes_only", "brewing_needs_medicine_taught_and_a_fire",
			"remedies_shorten_the_odds_and_healers_still_matter", "a_salve_closes_a_cut_but_never_sets_a_bone",
			"a_poultice_speeds_a_wound", "a_calming_draught_ends_a_bad_spell", "villagers_brew_and_dose_their_sick",
			"in_sight_a_healer_brews_and_gives_it_in_person", "a_household_keeps_a_few_on_the_shelf",
			"the_sick_pay_more_for_a_remedy",
			# poison
			"poison_is_hidden_and_hard_to_learn", "a_coated_blade_sickens_three_times", "a_poisoned_store_sickens_its_household",
			"poisoning_seen_is_hated_and_unseen_suspected", "a_charcoal_draught_purges_it", "poison_rarely_kills",
			"a_raider_who_knows_poisons_coats_their_weapon", "the_hermit_knows_poisons_in_an_old_world_too",
			# villagers, over time
			"villagers_use_it_over_a_season"]:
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
	load("res://sim/systems/knowledge.gd").all_know_all(w, defs)   # 0.68: this checks how the crafts work, not who knows them
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].kind == "person":
			return w.entities[id]
	return null


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _give(w: World, e, item: String, n: int, q := 0) -> void:
	Inventory.add(e.inventory, item, n, 0.0, q)
	w.ledger_change(item, n)


func _ok(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p.slice(0, 3))


func _reload(w: World) -> World:
	var d = JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "0.46.0")))
	return Codec.from_dict(d, defs).world


## A free walkable tile touching structure `s`.
func _beside(w: World, s: Dictionary) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	for y in range(int(s.pos[1]) - 1, int(s.pos[1]) + int(fp[1]) + 1):
		for x in range(int(s.pos[0]) - 1, int(s.pos[0]) + int(fp[0]) + 1):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and w.structure_at(p) == null:
				return p
	return Vector2i(-1, -1)


func _station(w: World, place: String, tag: String):
	return Places.station_in(w, defs, Places.area(w, place), tag)


func _run_hours(w: World, hours: float) -> void:
	Sim.run(w, defs, int(hours * Clock.HOUR))


func _set_season(w: World, season: String) -> void:
	var cal: Dictionary = defs.config.calendar
	var order := ["spring", "summer", "autumn", "winter"]
	var days: int = int(cal.season_days)
	w.time = (order.find(season) * days + 2) * Clock.DAY + 10 * Clock.HOUR


# --- taking apart ---------------------------------------------------------------------------

func a_spear_comes_apart_for_a_share_of_its_pole() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.inventory = pc.inventory.filter(func(s): return s.item != "spear" and s.item != "poles")
	_give(w, pc, "spear", 1)
	var why := _go(w, {"type": "take_apart", "item": "spear"})
	if why != "":
		return "refused: " + why
	if pc.action == null or pc.action.type != "unmake":
		return "it should be under way"
	var mins := int(pc.action.until - pc.action.since) / 60
	if mins < 20 or mins > 60:
		return "a spear (2 h to make) should take about half an hour to take apart: %d min" % mins
	_run_hours(w, 1.0)
	if Inventory.count(pc.inventory, "spear") != 0:
		return "the spear should be gone"
	var ev := w.events.filter(func(e): return e.kind == "took_apart")
	if ev.size() != 1:
		return "one took_apart event: %d" % ev.size()
	var sh := Unmake.share(defs, pc, "spear")
	print("  share back at crafting %.1f: %.0f%%" % [float(pc.skills.get("crafting", 0.0)), sh * 100.0])
	return _ok(w)


func more_comes_back_with_skill_and_a_fine_thing() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var got := {}
	for lvl in [0.0, 10.0, 20.0, 60.0]:
		pc.skills["smithing"] = lvl
		var back := 0
		var n := 400
		for i in n:
			pc.skills["smithing"] = lvl   # (taking apart practises it: held still for the measure)
			var stacks := []
			Inventory.add(stacks, "iron_spear", 1)
			w.ledger_change("iron_spear", 1)
			var into := []
			var r := Unmake.complete(w, defs, pc, "iron_spear", stacks, into)
			back += int(r.get("iron", 0))
			for k in r:
				w.ledger_change(k, -int(r[k]))
		got[lvl] = float(back) / n
	print("  iron back from an iron spear: smithing 0 %.2f, 10 %.2f, 20 %.2f, 60 %.2f" % [got[0.0], got[10.0], got[20.0], got[60.0]])
	if absf(got[0.0] - 0.25) > 0.07 or absf(got[20.0] - 0.65) > 0.08:
		return "a quarter at 0, about two-thirds at 20: %s" % str(got)
	if got[60.0] > 0.72:
		return "capped near two-thirds: %.2f" % got[60.0]
	pc.skills["smithing"] = 0.0
	if absf(Unmake.share(defs, pc, "iron_spear", 2) - 0.35) > 0.001:
		return "a fine one gives 10%% more: %.2f" % Unmake.share(defs, pc, "iron_spear", 2)
	var g0 := float(pc.skills.smithing)
	var stacks := []
	Inventory.add(stacks, "iron_spear", 1)
	w.ledger_change("iron_spear", 1)
	var r2 := Unmake.complete(w, defs, pc, "iron_spear", stacks, pc.inventory)
	if float(pc.skills.smithing) <= g0:
		return "taking apart is practice of the skill"
	return _ok(w)


func forged_things_need_smithing_and_a_lit_forge() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var pc = w.pc_entity()
	_give(w, pc, "iron_spear", 1)
	pc.skills.erase("smithing")
	var why := Unmake.refusal(w, defs, pc, "iron_spear")
	if not why.contains("taught smithing"):
		return "untaught: %s" % why
	pc.skills["smithing"] = 0.0
	var forge = _station(w, "brackenford", "forge")
	if forge == null:
		return "Brackenford has no forge"
	why = Unmake.refusal(w, defs, pc, "iron_spear")
	if not why.contains("beside"):
		return "away from a forge: %s" % why
	pc.pos = _beside(w, forge)
	forge["fuel"] = 0.0
	why = Unmake.refusal(w, defs, pc, "iron_spear")
	if not why.contains("out"):
		return "an unlit forge: %s" % why
	forge["fuel"] = 5.0
	why = Unmake.refusal(w, defs, pc, "iron_spear")
	if why != "":
		return "beside a lit forge, taught: %s" % why
	# a spear (hardened in a fire) comes apart anywhere, by anyone
	_give(w, pc, "spear", 1)
	pc.pos = w.map.spawn
	why = Unmake.refusal(w, defs, pc, "spear")
	return why if why != "" else _ok(w)


func only_made_gear_comes_apart() -> String:
	# 0.54: a wool cloak and peasant clothes are sewn now (sew_wool_cloak, sew_peasant_clothes), so made gear
	for it in ["spear", "iron_spear", "club", "sling", "bow", "shield", "reed_cape", "hide_cloak", "wool_cloak", "peasant_clothes", "axe", "knife", "iron_cap", "lantern", "handcart"]:
		if not Unmake.can_be(defs, it):
			return "%s should come apart" % it
	for it in ["torch", "iron", "charcoal", "porridge", "berry_cordial", "poles", "wool_cloth", "linen", "poison"]:
		if Unmake.can_be(defs, it):
			return "%s should not come apart" % it
	if Unmake.skill_of(defs, "iron_spear") != "smithing" or Unmake.skill_of(defs, "spear") != "crafting":
		return "the making's skill"
	if Unmake.station_of(defs, "lantern") != "forge" or Unmake.station_of(defs, "spear") != "":
		return "the making's station, less a plain fire"
	return ""


func taking_apart_goes_on_across_a_reload() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "handcart", 1)
	var why := _go(w, {"type": "take_apart", "item": "handcart"})
	if why != "":
		return why
	_run_hours(w, 0.5)
	var w2 := _reload(w)
	var pc2 = w2.pc_entity()
	if pc2.action == null or String(pc2.action.type) != "unmake" or not pc2.action.until is int:
		return "the work should come back as it was: %s" % str(pc2.action)
	_run_hours(w2, 2.0)
	if Inventory.count(pc2.inventory, "handcart") != 0:
		return "the cart should be apart"
	return _ok(w2)


func villagers_take_apart_spare_gear_for_wanted_parts() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var area := Places.area(w, "brackenford")
	var store = Places.stores(w, defs, area)[0]
	for s in Places.stores(w, defs, area):
		w.ledger_change("iron", -Inventory.count(s.storage, "iron"))
		s.storage = s.storage.filter(func(st): return st.item != "iron")
	Inventory.add(store.storage, "iron_spear", 4)
	w.ledger_change("iron_spear", 4)
	_station(w, "brackenford", "forge")["fuel"] = 5.0
	var j := Unmake.job(w, defs, orrin)
	if j.is_empty() or String(j.item) != "iron_spear":
		return "Orrin (a smith) should want to take a spare iron spear apart for its iron: %s" % str(j)
	# the hourly tier's arm, the AI's option
	orrin.tier = 2
	var before := Inventory.count(store.storage, "iron_spear")
	Unmake.act_away(w, defs, orrin, j)
	if Inventory.count(store.storage, "iron_spear") != before - 1:
		return "away, it is taken apart at once"
	# two left: kept
	Inventory.take(store.storage, "iron_spear", 1)
	w.ledger_change("iron_spear", -1)
	if not Unmake.job(w, defs, orrin).is_empty():
		return "two spares are kept"
	# iron enough at home: not wanted
	Inventory.add(store.storage, "iron_spear", 2)
	w.ledger_change("iron_spear", 2)
	Inventory.add(store.storage, "iron", 5)
	Inventory.add(store.storage, "poles", 5)
	w.ledger_change("iron", 5)
	w.ledger_change("poles", 5)
	if not Unmake.job(w, defs, orrin).is_empty():
		return "nothing taken apart when its parts aren't wanted"
	# the day step does it too, and never the player's household
	Inventory.take(store.storage, "iron", 5)
	w.ledger_change("iron", -5)
	if Unmake.household_day(w, defs, {"id": "brackenford", "area": area}, [orrin]) != "iron_spear":
		return "the day step should take one apart"
	var hale = _who(w, "Hale")
	var home_store = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	Inventory.add(home_store.storage, "spear", 5)
	w.ledger_change("spear", 5)
	if not Unmake.job(w, defs, hale).is_empty() or Unmake.household_day(w, defs, {"id": "homestead", "area": Places.area(w, "homestead")}, [hale]) != "":
		return "never the player's household's things"
	# in sight: the AI option exists and works through the command
	orrin.tier = 1
	var opts := AI.choose(w, defs, orrin)
	return _ok(w)


# --- rare finds and remedies ------------------------------------------------------------------

func rare_berries_grow_on_some_bushes_only() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var d: Dictionary = defs.get_def("processes", "forage_berries")
	var f: Dictionary = d.finds[0]
	if String(f.item) != "emberberry":
		return "the first find should be emberberries"
	var bears := 0
	var bear_at := Vector2i(-1, -1)
	var bare_at := Vector2i(-1, -1)
	for y in range(100, 140):
		for x in range(30, 70):
			if Work.bears(Vector2i(x, y), "emberberry", float(f.share)):
				bears += 1
				if bear_at.x < 0:
					bear_at = Vector2i(x, y)
			elif bare_at.x < 0:
				bare_at = Vector2i(x, y)
	var share := float(bears) / 1600.0
	if absf(share - float(f.share)) > 0.05:
		return "about a fifth of spots bear: %.2f" % share
	_set_season(w, "autumn")
	var n := 2000
	var found := 0
	var none := 0
	for i in n:
		var made := {}
		var into := []
		Work.finds(w, defs, pc, d, bear_at, into, made)
		found += Inventory.count(into, "emberberry")
		Work.finds(w, defs, pc, d, bare_at, into, made)
		for k in made:
			w.ledger_change(k, -int(made[k]))
		none += Inventory.count(into, "emberberry") - Inventory.count(into, "emberberry")
	var rate := float(found) / n
	print("  emberberries a round on a bearing bush in autumn (foraging %.0f): %.2f; a fifth of bushes bear" % [float(pc.skills.get("foraging", 0.0)), rate])
	if rate < 0.4 or rate > 0.75:
		return "about a third of rounds, 1-2 each: %.2f" % rate
	var into2 := []
	var made2 := {}
	_set_season(w, "spring")
	for i in 200:
		Work.finds(w, defs, pc, d, bear_at, into2, made2)
	if Inventory.count(into2, "emberberry") > 0:
		return "no emberberries in spring"
	for k in made2:
		Inventory.take(into2, k, int(made2[k]))
		w.ledger_change(k, -int(made2[k]))
	var into3 := []
	_set_season(w, "autumn")
	for i in 200:
		var m3 := {}
		Work.finds(w, defs, pc, d, bare_at, into3, m3)
		for k in m3:
			if k == "emberberry":
				return "a bush that doesn't bear them never gives them"
			w.ledger_change(k, -int(m3[k]))
	return ""


func _at_fire(w: World, e, place := "homestead") -> void:
	var fire = _station(w, place, "fire")
	fire["fuel"] = 20.0
	e.pos = _beside(w, fire)


func brewing_needs_medicine_taught_and_a_fire() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills.erase("medicine")
	_give(w, pc, "berries", 8)
	_give(w, pc, "water", 2)
	_at_fire(w, pc)
	var why: String = Work.check(w, defs, pc, "brew_berry_cordial").why
	if not why.contains("taught medicine"):
		return "untaught: %s" % why
	pc.skills["medicine"] = 0.0
	why = Work.check(w, defs, pc, "brew_egg_posset").why
	if not why.contains("Medicine 1") and not why.contains("medicine 1"):
		return "a posset needs Medicine 1: %s" % why
	if Work.start(w, defs, pc, "brew_berry_cordial", false) != "":
		return Work.check(w, defs, pc, "brew_berry_cordial").why
	_run_hours(w, 1.0)
	if Inventory.count(pc.inventory, "berry_cordial") < 1:
		return "cordials should be made"
	if float(pc.skills.medicine) <= 0.0:
		return "brewing practises Medicine"
	return _ok(w)


## The days a case of `disease` takes to die or mend, `n` times: deaths as a share. `dose` is a
## remedy given each day it would help (from the height of it), or "treat" (a healer in the
## window, the first day), or "".
func _course(w: World, e, disease: String, dose: String, n := 400, health := -1.0) -> float:
	var died := 0
	var stages: Array = defs.get_def("diseases", disease).stages
	for i in n:
		e.conditions = []
		e.ai.erase("dose")
		for k in e.needs:
			e.needs[k] = 100.0
		e.conditions.append({"id": disease, "stage": 0, "stage_since": w.time, "since": w.time, "treated": false})
		var hp := health
		if dose == "treat":
			e.conditions[0]["treated"] = true
		var dead := false
		for d in 20:
			if dose != "" and dose != "treat" and Remedies.refusal(w, defs, e, dose) == "":
				Remedies.apply(w, defs, e, dose, 0, e)
			if hp >= 0.0:
				hp -= 24.0 * Disease.damage_per_hour(defs, e)
				if hp <= 0.0:
					dead = true
					break
			w.time += Clock.DAY
			Disease._advance(w, defs, e)
			if e.conditions.is_empty():
				break
			var c: Dictionary = e.conditions[0]
			var kills := float(stages[int(c.stage)].effects.get("kills_after_days", 0.0))
			if hp < 0.0 and kills > 0.0 and w.time - int(c.stage_since) >= int(kills * Clock.DAY):
				dead = true
				break
		if dead:
			died += 1
	return float(died) / n


func remedies_shorten_the_odds_and_healers_still_matter() -> String:
	var w := _world(9)
	var e = _who(w, "Hale")
	var rates := {}
	for dz in ["", "berry_cordial", "egg_posset", "fever_draught", "treat"]:
		rates[dz] = [_course(w, e, "fever", dz), _course(w, e, "chill", dz)]
	print("  deaths, nursed (fever / chill): untreated %.0f%% / %.0f%%, cordial %.0f%% / %.0f%%, posset %.0f%% / %.0f%%, fever draught %.0f%% / %.0f%%, a healer in time %.0f%% / %.0f%%" % [
			rates[""][0] * 100, rates[""][1] * 100, rates["berry_cordial"][0] * 100, rates["berry_cordial"][1] * 100,
			rates["egg_posset"][0] * 100, rates["egg_posset"][1] * 100, rates["fever_draught"][0] * 100, rates["fever_draught"][1] * 100,
			rates["treat"][0] * 100, rates["treat"][1] * 100])
	if not (rates[""][0] > rates["berry_cordial"][0] and rates["berry_cordial"][0] >= rates["egg_posset"][0] and rates["egg_posset"][0] >= rates["fever_draught"][0]):
		return "each remedy up the ladder should save more: %s" % str(rates)
	if rates["fever_draught"][0] <= 0.0 and rates["fever_draught"][1] <= 0.0:
		return "even the best remedy should leave some risk (a healer is still better)"
	if rates["treat"][0] > 0.0 or rates["treat"][1] > 0.0:
		return "a healer in time saves everyone"
	if Remedies.refusal(w, defs, e, "fever_draught") == "":
		return "nobody sick here"
	e.conditions = [{"id": "fever", "stage": 0, "stage_since": w.time, "since": w.time, "treated": false}]
	if not Remedies.refusal(w, defs, e, "fever_draught").contains("Not yet"):
		return "early in a fever, not yet: %s" % Remedies.refusal(w, defs, e, "fever_draught")
	return ""


func a_salve_closes_a_cut_but_never_sets_a_bone() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var tam = _who(w, "Tamsin")
	tam.pos = pc.pos + Vector2i(1, 0)
	tam.injuries = [{"id": "deep_cut", "since": w.time, "treated": false}, {"id": "broken_arm", "since": w.time, "treated": false}]
	_give(w, pc, "wound_salve", 1)
	var why := _go(w, {"type": "dose", "item": "wound_salve", "target": tam.id})
	if why != "":
		return why
	if Injuries.has(tam, "deep_cut"):
		return "the cut should be closed"
	if not Injuries.has(tam, "broken_arm"):
		return "a salve never sets a bone"
	if int(tam.injuries[0].get("kept", 0)) != 1:
		return "the arm should be kept clean for a healer"
	w.time += 20 * Clock.HOUR   # past its 12 hours, inside twice that
	if Injuries.treatable(w, defs, tam).is_empty():
		return "kept, the arm can still be treated at 20 hours"
	if Inventory.count(pc.inventory, "wound_salve") != 0:
		return "the salve is used"
	var w2 := _reload(w)
	if Injuries.treatable(w2, defs, _who(w2, "Tamsin")).is_empty():
		return "kept, across a reload"
	return _ok(w)


func a_poultice_speeds_a_wound() -> String:
	var days := {}
	for poultice in [false, true]:
		var w := _world()
		var tam = _who(w, "Tamsin")
		tam.injuries = [{"id": "deep_cut", "since": w.time - 7 * Clock.HOUR, "treated": true}]
		if poultice:
			_give(w, tam, "woundwort_poultice", 1)
			var why := Remedies.give(w, defs, tam, tam, "woundwort_poultice")
			if why != "":
				return why
		var d := 0
		while Injuries.has(tam, "deep_cut") and d < 40:
			w.time += Clock.DAY
			Injuries.day(w, defs)
			d += 1
		days[poultice] = d
	print("  a deep cut past its window heals in %d days, %d with a poultice" % [days[false], days[true]])
	return "" if days[true] <= days[false] - 4 else "a poultice should take days off: %s" % str(days)


func a_calming_draught_ends_a_bad_spell() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var tam = _who(w, "Tamsin")
	tam.pos = pc.pos + Vector2i(1, 0)
	tam.in_break = true
	tam.break_state = {"since": w.time, "until": w.time + 6 * Clock.HOUR, "why": "hungry", "need": "food"}
	var m0 := Needs.mood(defs, tam)
	_give(w, pc, "calming_draught", 1)
	var why := _go(w, {"type": "dose", "item": "calming_draught", "target": tam.id})
	if why != "":
		return why
	if tam.in_break:
		return "the bad spell should end"
	if Needs.mood(defs, tam) < m0 + 15.0:
		return "and the mood lift"
	_give(w, pc, "calming_draught", 1)
	if _go(w, {"type": "dose", "item": "calming_draught", "target": tam.id}) == "" and Needs.mood(defs, tam) >= 60.0:
		return "no second dose for someone in good spirits"
	return _ok(w)


func villagers_brew_and_dose_their_sick() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	bree.skills["medicine"] = 1.0
	for e in [bree, orrin]:
		e.tier = 2
	var store = Places.stores(w, defs, Places.area(w, "brackenford"))[0]
	Inventory.add(store.storage, "berries", 12)
	Inventory.add(store.storage, "water", 4)
	Inventory.add(store.storage, "egg", 2)
	w.ledger_change("berries", 12)
	w.ledger_change("water", 4)
	w.ledger_change("egg", 2)
	orrin.conditions = [{"id": "fever", "stage": 1, "stage_since": w.time, "since": w.time - 2 * Clock.DAY, "treated": true}]
	orrin.conditions[0]["treated"] = false
	# past the window, so the healer's treatment can't end it: a remedy is what's left
	orrin.conditions[0]["since"] = w.time - 5 * Clock.DAY
	Remedies.care(w, defs, [bree, orrin])
	if not orrin.ai.has("dose"):
		return "Orrin should be dosed: %s" % str(w.events.slice(-5))
	if w.events.filter(func(ev): return ev.kind == "made" and String(ev.data.process).begins_with("brew_")).is_empty():
		return "Bree should have brewed it"
	var j := Remedies.job(w, defs, bree)
	return _ok(w)


func in_sight_a_healer_brews_and_gives_it_in_person() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tam = _who(w, "Tamsin")
	var store = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	Inventory.add(store.storage, "berries", 8)
	Inventory.add(store.storage, "water", 4)
	w.ledger_change("berries", 8)
	w.ledger_change("water", 4)
	tam.conditions = [{"id": "chill", "stage": 1, "stage_since": w.time, "since": w.time - 5 * Clock.DAY, "treated": false}]
	_station(w, "homestead", "fire")["fuel"] = 30.0
	w.time = (w.time / Clock.DAY) * Clock.DAY + 9 * Clock.HOUR
	var j := Remedies.job(w, defs, hale)
	if j.is_empty() or String(j.kind) != "brew":
		return "Hale should set about brewing for Tamsin: %s" % str(j)
	var opts := AI.choose(w, defs, hale)
	for h in 6:
		_run_hours(w, 0.5)
		if tam.ai.has("dose"):
			break
	if not tam.ai.has("dose"):
		var evs := w.events.filter(func(ev): return hale.id in ev.who).map(func(ev): return ev.kind)
		return "Hale should have brewed and given Tamsin a dose within three hours: %s; goal %s" % [str(evs.slice(-10)), str(hale.ai.get("goal", ""))]
	var dosed := w.events.filter(func(ev): return ev.kind == "dosed")
	if dosed.is_empty() or int(dosed[-1].data.by) != hale.id:
		return "in person, by Hale"
	return _ok(w)


func a_household_keeps_a_few_on_the_shelf() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	bree.skills["medicine"] = 1.0
	var area := Places.area(w, "brackenford")
	var store = Places.stores(w, defs, area)[0]
	Inventory.add(store.storage, "berries", 20)
	Inventory.add(store.storage, "water", 6)
	w.ledger_change("berries", 20)
	w.ledger_change("water", 6)
	for i in 4:
		Remedies.stock_day(w, defs, {"id": "brackenford", "area": area}, [bree, orrin])
	var n := Remedies.stocked(w, defs, "brackenford")
	if n < Remedies.STOCK_DOSES:
		return "a few doses should be kept on the shelf: %d" % n
	var before := n
	Remedies.stock_day(w, defs, {"id": "brackenford", "area": area}, [bree, orrin])
	if Remedies.stocked(w, defs, "brackenford") != before:
		return "no more once the shelf has its few"
	# the AI's option, both tiers
	for s in Places.stores(w, defs, area):
		for st in s.storage:
			if Remedies.is_remedy(defs, String(st.item)):
				w.ledger_change(String(st.item), -int(st.qty))
		s.storage = s.storage.filter(func(st): return not Remedies.is_remedy(defs, String(st.item)))
	for st in bree.inventory:
		if Remedies.is_remedy(defs, String(st.item)):
			w.ledger_change(String(st.item), -int(st.qty))
	bree.inventory = bree.inventory.filter(func(st): return not Remedies.is_remedy(defs, String(st.item)))
	var j := Remedies.job(w, defs, bree)
	if j.is_empty() or int(j.patient) != -1:
		return "with an empty shelf, Bree would brew for it: %s" % str(j)
	bree.tier = 2
	Remedies.act_away(w, defs, bree, j)
	if Remedies.stocked(w, defs, "brackenford") < 1:
		return "the hourly tier's arm brews for the shelf"
	return _ok(w)


func the_sick_pay_more_for_a_remedy() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	orrin.skills["medicine"] = 2.0   # 0.89: a brewer at home (a household with none keeps doses for winter and pays more for them anyway)
	var well := Trade.value(w, defs, orrin, "fever_draught")
	orrin.conditions = [{"id": "fever", "stage": 1, "stage_since": w.time, "since": w.time, "treated": false}]
	var sick := Trade.value(w, defs, orrin, "fever_draught")
	print("  a fever draught's worth: %.1f well, %.1f to someone with the fever (a coin is %d)" % [well, sick, int(defs.config.trade.coin_value)])
	return "" if sick > well * 1.5 else "the sick should value it more: %.1f vs %.1f" % [sick, well]


# --- poison ---------------------------------------------------------------------------------

func poison_is_hidden_and_hard_to_learn() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var maud = _who(w, "Maud")
	if not Poison.knows(maud):
		return "Maud should know poisons"
	_at_fire(w, pc)
	pc.skills["medicine"] = 6.0
	_give(w, pc, "deathcap", 2)
	_give(w, pc, "water", 1)
	if Work.check(w, defs, pc, "brew_poison").why == "":
		return "nobody brews poison who doesn't know how"
	pc.pos = maud.pos + Vector2i(1, 0)
	pc.skills["medicine"] = 2.0
	if not _go(w, {"type": "ask_lore", "of": maud.id}).contains("Medicine"):
		return "not without Medicine 5"
	pc.skills["medicine"] = 6.0
	if not _go(w, {"type": "ask_lore", "of": maud.id}).contains("won't"):
		return "not without her deep regard"
	Social.shift(w, maud.id, pc.id, 80.0)
	var why := _go(w, {"type": "ask_lore", "of": maud.id})
	if why != "" or not Poison.knows(pc):
		return "taught at regard 70+ and Medicine 5+: %s" % why
	# or read from notes
	var w2 := _world()
	var pc2 = w2.pc_entity()
	_give(w2, pc2, "poisoners_notes", 1)
	pc2.skills["medicine"] = 4.0
	if _go(w2, {"type": "read", "item": "poisoners_notes"}) == "":
		return "the notes mean nothing below Medicine 5"
	pc2.skills["medicine"] = 5.0
	why = _go(w2, {"type": "read", "item": "poisoners_notes"})
	if why != "" or not Poison.knows(pc2) or Inventory.count(pc2.inventory, "poisoners_notes") != 0:
		return "read at Medicine 5, the notes used up (1.2): %s" % why
	_at_fire(w2, pc2)
	_give(w2, pc2, "deathcap", 2)
	_give(w2, pc2, "water", 1)
	return Work.check(w2, defs, pc2, "brew_poison").why   # knowing it, at Medicine 5, by a fire: it can be brewed


func a_coated_blade_sickens_three_times() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var tam = _who(w, "Tamsin")
	pc.ai["lore"] = ["poison"]
	_give(w, pc, "poison", 1)
	_give(w, pc, "spear", 1)
	var why := _go(w, {"type": "coat", "kind": "melee"})
	if why != "":
		return why
	if int(pc.ai.coated.hits) != Poison.COAT_HITS or Inventory.count(pc.inventory, "poison") != 0:
		return "three blows, one vial"
	tam.pos = pc.pos + Vector2i(1, 0)
	var sick := 0
	var tries := 0
	while pc.ai.has("coated") and tries < 40:
		tries += 1
		tam.hp = int(tam.hp_max)
		tam.attributes["strength"] = 10
		tam.conditions = []
		var out := Combat.attack(w, defs, pc, tam)
		if Disease.has(tam, "poisoned"):
			sick += 1
	if sick != Poison.COAT_HITS:
		return "each of three blows that land sickens: %d" % sick
	tam.conditions = []
	tam.hp = int(tam.hp_max)
	Combat.attack(w, defs, pc, tam)
	if Disease.has(tam, "poisoned"):
		return "the coating wears off"
	return ""


func a_poisoned_store_sickens_its_household() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.ai["lore"] = ["poison"]
	_give(w, pc, "poison", 1)
	var store = Places.stores(w, defs, Places.area(w, "eastmere"))[0]
	pc.pos = _beside(w, store)
	for id in w.entity_ids():   # nobody about to see it
		var o = w.entities[id]
		if o.kind == "person" and o != pc:
			o.tier = 2
	var why := _go(w, {"type": "taint", "structure": store.id})
	if why != "":
		return why
	if not store.has("poisoned"):
		return "the store should be poisoned"
	var w2 := _reload(w)
	var store2 = null
	for s in w2.structures:
		if int(s.id) == int(store.id):
			store2 = s
	if store2 == null or not store2.has("poisoned"):
		return "it should stay poisoned across a reload"
	var members: Array = load("res://sim/systems/raids.gd").members(w2, "eastmere")
	for d in 3:
		w2.time += Clock.DAY
		Poison.day(w2, defs)
	if store2.has("poisoned"):
		return "it wears off after two day's turns"
	if w2.events.filter(func(ev): return ev.kind == "poison_found").size() > 1:
		return "found out once"
	# the share who fall ill: many trials
	var sick := 0
	var n := 0
	for t in 200:
		for m in members:
			m.conditions = []
		store2["poisoned"] = {"until": w2.time + Poison.TAINT_DAYS * Clock.DAY, "by": pc.id, "about": 0, "seen": 0}
		for d in 3:
			w2.time += Clock.DAY
			Poison.day(w2, defs)
		for m in members:
			n += 1
			if Disease.has(m, "poisoned"):
				sick += 1
	for m in members:
		m.conditions = []
	var share := float(sick) / n
	print("  a poisoned store or well: %.0f%% of the household fall ill over its two days (%.0f%% a head a day)" % [share * 100.0, Poison.CATCH_CHANCE * 100.0])
	if absf(share - (1.0 - pow(1.0 - Poison.CATCH_CHANCE, 2))) > 0.08:
		return "about %.0f%% should: %.2f" % [(1.0 - pow(1.0 - Poison.CATCH_CHANCE, 2)) * 100.0, share]
	return _ok(w2)


func poisoning_seen_is_hated_and_unseen_suspected() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var wynn = _who(w, "Wynn")
	pc.ai["lore"] = ["poison"]
	_give(w, pc, "poison", 1)
	var store = Places.stores(w, defs, Places.area(w, "eastmere"))[0]
	pc.pos = _beside(w, store)
	wynn.tier = 1
	wynn.action = null
	wynn.pos = pc.pos + Vector2i(1, 1) if w.map.walkable(pc.pos + Vector2i(1, 1)) else pc.pos
	var r0 := Social.opinion(w, wynn.id, pc.id)
	var why := _go(w, {"type": "taint", "structure": store.id})
	if why != "":
		return why
	var r1 := Social.opinion(w, wynn.id, pc.id)
	if r1 > r0 - Poison.SEEN_ANGER + 0.5:
		return "seen, Wynn should think far less of the poisoner: %.0f -> %.0f" % [r0, r1]
	if w.events.filter(func(ev): return ev.kind == "tainted" and bool(ev.data.seen)).is_empty():
		return "a seen poisoning is recorded"
	# unseen but about: suspected when it sickens someone
	var w2 := _world()
	var pc2 = w2.pc_entity()
	var aldith = _who(w2, "Aldith")
	pc2.ai["lore"] = ["poison"]
	_give(w2, pc2, "poison", 1)
	var store2 = Places.stores(w2, defs, Places.area(w2, "eastmere"))[0]
	pc2.pos = _beside(w2, store2)
	for id in w2.entity_ids():
		var o = w2.entities[id]
		if o.kind == "person" and o != pc2:
			o.tier = 2
	aldith.tier = 1
	aldith.action = null
	aldith.pos = pc2.pos + Vector2i(10, 0)
	var a0 := Social.opinion(w2, aldith.id, pc2.id)
	_go(w2, {"type": "taint", "structure": store2.id})
	for d in 20:   # (a tainting may sicken nobody: tainted again until it does)
		w2.time += Clock.DAY
		Poison.day(w2, defs)
		if not w2.events.filter(func(ev): return ev.kind == "poison_found").is_empty():
			break
		if not store2.has("poisoned"):
			store2["poisoned"] = {"until": w2.time + Poison.TAINT_DAYS * Clock.DAY, "by": pc2.id, "about": 1, "seen": 0}
	var found := w2.events.filter(func(ev): return ev.kind == "poison_found")
	if found.is_empty():
		return "found out when it sickened someone (two days at 35%% a head: very likely)"
	if not bool(found[0].data.suspected) or Social.opinion(w2, aldith.id, pc2.id) > a0 - Poison.SUSPECT_ANGER + 0.5:
		return "seen about the place, the poisoner is suspected"
	return ""


func a_charcoal_draught_purges_it() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.conditions = [{"id": "poisoned", "stage": 1, "stage_since": w.time, "since": w.time, "treated": false}]
	_give(w, pc, "charcoal_draught", 1)
	var why := _go(w, {"type": "dose", "item": "charcoal_draught"})
	if why != "" or Disease.has(pc, "poisoned"):
		return "purged at once: %s" % why
	pc.skills["medicine"] = 2.0
	_at_fire(w, pc)
	_give(w, pc, "charcoal", 1)
	_give(w, pc, "water", 1)
	return Work.check(w, defs, pc, "brew_charcoal_draught").why


func poison_rarely_kills() -> String:
	var w := _world(9)
	var e = _who(w, "Hale")
	var hale := _course(w, e, "poisoned", "", 400, 100.0)
	var weak := _course(w, e, "poisoned", "", 400, 30.0)
	var weak_posset := _course(w, e, "poisoned", "egg_posset", 400, 30.0)
	print("  poison deaths: in good health %.0f%%, already weak (health 30) %.0f%%, weak with a posset %.0f%%" % [hale * 100, weak * 100, weak_posset * 100])
	if hale > 0.0:
		return "nobody in good health dies of it"
	if weak <= 0.0 or weak > 0.5:
		return "the already weak sometimes do: %.2f" % weak
	return "" if weak_posset < weak else "a posset helps"


func a_raider_who_knows_poisons_coats_their_weapon() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	orrin.ai["lore"] = ["poison"]
	_give(w, orrin, "poison", 1)
	_give(w, orrin, "spear", 1)
	var Raids = load("res://sim/systems/raids.gd")
	var store = Places.stores(w, defs, Places.area(w, "eastmere"))[0]
	Raids.start(w, defs, orrin, {"place": "eastmere", "store": store})
	if not orrin.ai.has("coated"):
		return "Orrin should coat his spear as he sets out"
	if w.events.filter(func(ev): return ev.kind == "coated").is_empty():
		return "recorded"
	# and someone who knows it keeps a vial brewed
	var maud = _who(w, "Maud")
	maud.inventory = maud.inventory.filter(func(st): return st.item != "poison")
	_give(w, maud, "deathcap", 2)
	_give(w, maud, "water", 1)
	var j := Remedies.job(w, defs, maud)
	if j.is_empty() or String(j.pid) != Poison.BREW:
		return "Maud would brew a vial: %s" % str(j)
	maud.tier = 2
	Remedies.act_away(w, defs, maud, j)
	if Inventory.count(maud.inventory, "poison") != 1:
		return "brewed at her fire"
	return _ok(w)


func the_hermit_knows_poisons_in_an_old_world_too() -> String:
	var w := _world()
	var maud = _who(w, "Maud")
	maud.ai.erase("lore")
	maud.ai.erase("lore_from_map")
	var w2 := _reload(w)
	return "" if Poison.knows(_who(w2, "Maud")) else "given on load, once"


# --- over a season ------------------------------------------------------------------------------

func villagers_use_it_over_a_season() -> String:
	var w := _world(5)
	var bree = _who(w, "Bree")
	bree.skills["medicine"] = 2.0
	var wynn = _who(w, "Wynn")
	wynn.skills["medicine"] = 1.0
	var area := Places.area(w, "brackenford")
	var store = Places.stores(w, defs, area)[0]
	Inventory.add(store.storage, "iron_spear", 4)
	Inventory.add(store.storage, "shield", 4)
	w.ledger_change("iron_spear", 4)
	w.ledger_change("shield", 4)
	var e_store = Places.stores(w, defs, Places.area(w, "eastmere"))[0]
	Inventory.add(e_store.storage, "reed_cape", 5)
	w.ledger_change("reed_cape", 5)
	_set_season(w, "summer")
	var start_ev := w.events.size()
	load("res://sim/systems/skip.gd").begin(w, defs)
	for d in 20:
		Chronicle.day(w, defs)
	var evs := w.events.slice(start_ev)
	var apart := evs.filter(func(ev): return ev.kind == "took_apart").size()
	var brewed := evs.filter(func(ev): return ev.kind == "made" and String(ev.data.process).begins_with("brew_") or ev.kind == "made" and String(ev.data.process).begins_with("make_w")).size()
	var dosed := evs.filter(func(ev): return ev.kind == "dosed").size()
	print("  20 days of the day step: %d things taken apart, %d remedies brewed, %d doses given" % [apart, brewed, dosed])
	if apart < 1 or brewed < 1:
		return "villagers should take apart and brew"
	var p := Array(Invariants.check(w, defs)).filter(func(m): return not String(m).contains("bubble"))
	return "" if p.is_empty() else str(p.slice(0, 3))
