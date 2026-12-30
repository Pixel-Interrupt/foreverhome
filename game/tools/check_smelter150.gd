extends "res://tools/check_char130.gd"
## 1.5 (smelter_heat; the designer: "The smelter warms up and produces more when it's hot, so one chore
## becomes 'feed the smelter' With firewood to keep it going and at max productivity"): systems/smelter_heat.gd.
## tests/test_smelter150.py runs it.
##   godot --headless --path game --script res://tools/check_smelter150.gd [-- --only name]

const Heat := preload("res://sim/systems/smelter_heat.gd")
const MINE := ["it_warms_lit_and_cools_out", "hot_it_makes_more", "hot_it_eats_more_wood", "a_day_at_once_is_the_same",
		"villagers_keep_it_fed_while_they_smelt", "no_wood_or_no_ore_and_it_goes_cold", "a_chore_to_ask_for", "it_is_saved"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in MINE:
		if only != "" and name != only:
			continue
		var msg = call(name)
		msg = msg if msg is String else "stopped by an error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _alone(fuel := 40.0) -> Dictionary:
	var w := _world()
	return {"w": w, "sm": _build(w, Places.area(w, HOME), "smelter", fuel)}


func it_warms_lit_and_cools_out() -> String:
	var v := _alone()
	var sm: Dictionary = v.sm
	if Heat.share(defs, sm) != 0.0 or sm.has("heat"):
		return "a new one is cold"
	_minutes(v.w, 3.0)
	if absf(Heat.share(defs, sm) - 0.5) > 0.02:
		return "half hot in three hours: %.2f" % Heat.share(defs, sm)
	_minutes(v.w, 9.0)
	if Heat.share(defs, sm) != 1.0:
		return "hot, and no hotter: %.2f" % Heat.share(defs, sm)
	sm.fuel = 0.0
	_minutes(v.w, 6.0)
	if absf(Heat.share(defs, sm) - 0.5) > 0.02:
		return "out, half cold in six hours: %.2f" % Heat.share(defs, sm)
	_minutes(v.w, 7.0)
	return "" if not sm.has("heat") else "cold again: %s" % sm.heat


func hot_it_makes_more() -> String:
	var said := []
	for heat: float in [0.0, 0.5, 1.0]:
		var v := _brackenford(0)
		var sm: Dictionary = v.sm
		sm.fuel = 20.0
		if heat > 0.0:
			sm["heat"] = int(heat * 6 * Clock.HOUR)
		v.smith.skills["smithing"] = 40.0
		var d: Dictionary = defs.get_def("processes", "smelt_blooms")
		var n := 0
		for i in 400:
			n += Work._yield(v.w, defs, v.smith, d, 2)
		said.append(n / 400.0)
	print("   iron a round: cold %.2f, warm %.2f, hot %.2f" % said)
	var forge := Heat.yield_mult(_world(), defs, null, defs.get_def("processes", "smelt_iron"))
	if forge != 1.0:
		return "a forge has no heat of its own"
	return "" if absf(said[2] / said[0] - 1.5) < 0.08 and absf(said[1] / said[0] - 1.25) < 0.08 else "by how hot it is: %s" % [said]


func hot_it_eats_more_wood() -> String:
	var v := _alone()
	var sm: Dictionary = v.sm
	var cold := Fire.rate(v.w, defs, sm)
	_minutes(v.w, 8.0)
	var hot := Fire.rate(v.w, defs, sm)
	var f0 := float(sm.fuel)
	_minutes(v.w, 24.0)
	print("   firewood a day kept in: cold %.1f, hot %.1f (burned %.1f)" % [cold * 24.0, hot * 24.0, f0 - float(sm.fuel)])
	var forge := _build(v.w, Places.area(v.w, HOME), "forge", 20.0)
	_minutes(v.w, 8.0)
	if forge.has("heat") or Fire.rate(v.w, defs, forge) > 0.1:
		return "a forge banks down as it always did"
	return "" if hot > cold * 3.0 and f0 - float(sm.fuel) > 3.0 else "hot %.2f an hour, cold %.2f" % [hot, cold]


func a_day_at_once_is_the_same() -> String:
	for fuel: float in [0.0, 1.0, 30.0]:
		var a := _alone(fuel)
		var b := _alone(fuel)
		for v in [a, b]:
			v.sm["heat"] = 3 * Clock.HOUR
		_minutes(a.w, 24.0)
		Fire.warm(b.w, defs, b.sm, Clock.DAY)
		if absf(Heat.share(defs, a.sm) - Heat.share(defs, b.sm)) > 0.15:
			return "fuel %.0f: by the minute %.2f, by the day %.2f" % [fuel, Heat.share(defs, a.sm), Heat.share(defs, b.sm)]
	return ""


## Brackenford with ore, charcoal, and `logs` past its hearths', wanting iron.
func _smelting(logs: int) -> Dictionary:
	var v := _brackenford(0)
	_give(v.w, v.store.storage, "charcoal", 40)
	_give(v.w, v.store.storage, "iron_ore", 40)
	if logs > 0:
		_give(v.w, v.store.storage, "firewood", _plenty(v.w, v.home, logs))
	return v


func villagers_keep_it_fed_while_they_smelt() -> String:
	for way in ["day", "hour", "live"]:
		var v := _smelting(30)
		var w: World = v.w
		var pri := Priorities.of(w, defs, v.smith)
		if String(pri.get("home_craft", {}).get("pid", "")) != "smelt_blooms":
			return "setup: Brackenford wants iron from its smelter (%s)" % [pri.get("home_craft")]
		if Heat.to_feed(w, defs, v.smith, v.home, pri) == null:
			return "its cold smelter wants feeding"
		match way:
			"day":
				HomeCrafts.member_day(w, defs, v.smith, v.home, 8.0)
			"hour":
				Heat.feed_now(w, defs, v.smith, v.home)
			"live":
				var pc = w.pc_entity()
				pc.pos = Places.beside(w, defs, v.sm, pc.pos)
				Tiers.update(w, defs)
				var end := w.time + 8 * Clock.HOUR
				var fed := false
				while w.time < end and not fed:
					Sim.skip_idle(w, w.time + Sim.TICK)
					Sim.step_some(w, defs, Sim.step_begin(w, defs))
					fed = float(v.sm.get("fuel", 0.0)) > 3.0
		if float(v.sm.get("fuel", 0.0)) < 3.0:
			return "%s: fed an armful (fuel %.1f, goals %s)" % [way, float(v.sm.get("fuel", 0.0)), v.folk.map(func(o): return o.ai.get("goal", ""))]
		print("   %s: the smelter holds %.1f firewood" % [way, float(v.sm.fuel)])
		var p := _problems(w)
		if p != "":
			return way + ": " + p
	return ""


func no_wood_or_no_ore_and_it_goes_cold() -> String:
	var v := _smelting(0)
	if Heat.to_feed(v.w, defs, v.smith, v.home, Priorities.of(v.w, defs, v.smith)) != null:
		return "the hearths' wood comes first"
	v = _smelting(30)
	for s in v.w.structures:
		if s.has("storage"):
			_take(v.w, s.storage, "iron_ore")
	for o in v.folk:
		_take(v.w, o.inventory, "iron_ore")
	v.w.time += Clock.DAY   # (the wants looked at afresh)
	return "" if Heat.to_feed(v.w, defs, v.smith, v.home, Priorities.of(v.w, defs, v.smith)) == null else "no ore, and it is fed all the same"


func a_chore_to_ask_for() -> String:
	var v := _alone(0.0)
	var w: World = v.w
	var home := Places.area(w, HOME)
	var out := []
	ChoreList._smelter_now(w, defs, home, out)
	if not out.is_empty():
		return "a cold one with no ore is no chore: %s" % [out]
	v.sm["heat"] = 3600
	ChoreList._smelter_now(w, defs, home, out)
	if out.size() != 1:
		return "cooling, it is one"
	print("   " + String(out[0].text))
	v.sm.fuel = 0.5
	out.clear()
	ChoreList._smelter_now(w, defs, home, out)
	print("   " + String(out[0].text))
	v.sm.fuel = 30.0
	out.clear()
	ChoreList._smelter_now(w, defs, home, out)
	return "" if out.is_empty() else "fed, it isn't"


func it_is_saved() -> String:
	var v := _alone()
	_minutes(v.w, 2.0)
	var back = Charring._structure(_back(v.w), int(v.sm.id))
	if int(back.get("heat", 0)) != int(v.sm.heat) or not back.heat is int:
		return "%s came back %s" % [v.sm.heat, back.get("heat")]
	v.sm.erase("heat")   # a save from before 1.5
	back = Charring._structure(_back(v.w), int(v.sm.id))
	return "" if not back.has("heat") else "an old one starts cold"


func _back(w: World) -> World:
	return Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "1.5.0"))), defs).world
