extends "res://tools/check_char130.gd"
## 1.5 (fine_clothes_social; the designer: "Consider giving 'fancier' clothes a boost to social interactions?
## So there's a point to them other than just how warm/how protected I am"): systems/finery.gd.
## tests/test_finery150.py runs it.
##   godot --headless --path game --script res://tools/check_finery150.gd [-- --only name]

const Finery := preload("res://sim/systems/finery.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Needs := preload("res://sim/systems/needs.gd")
const FINE := [["blue_wool_tunic", 2], ["lined_cloak", 2], ["leather_boots", 1], ["leather_gloves", 1]]
const MINE := ["a_piece_has_its_finery", "finely_dressed_people_agree_sooner", "and_ask_less_in_trade", "and_warm_to_you_faster",
		"it_lifts_esteem", "of_two_as_warm_the_finer_is_worn", "undressed_it_is_gone"]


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


func _strip(w: World, e) -> void:
	for st in e.inventory.duplicate():
		if "clothing" in defs.get_def("items", String(st.item)).get("tags", []):
			_take(w, e.inventory, String(st.item))


func _dress(w: World, e) -> void:
	for x in FINE:
		Inventory.add(e.inventory, String(x[0]), 1, 0.0, int(x[1]))
		w.ledger_change(String(x[0]), 1)


## [world, someone of Brackenford, another of it], both stripped.
func _two() -> Array:
	var w := _world()
	var folk := Places.members(w, "brackenford")
	for e in folk:
		_strip(w, e)
	return [w, folk[0], folk[1]]


func a_piece_has_its_finery() -> String:
	var want := {"wool_tunic": 1, "blue_wool_tunic": 3, "peasant_clothes": 0, "red_peasant_clothes": 2, "lined_cloak": 2, "studded_jerkin": 0, "iron_cap": 0, "axe": 0}
	for item in want:
		if Finery.piece(defs, item) != int(want[item]):
			return "%s: %d, not %d" % [item, Finery.piece(defs, item), want[item]]
	if Finery.piece(defs, "wool_tunic", 2) != 3:
		return "a fine one is 2 more"
	for id in defs.ids("items"):
		if defs.get_def("items", id).has("finery") and String(defs.get_def("items", id).get("slot", "")) == "":
			return "%s has finery, and isn't worn" % id
	return ""


func finely_dressed_people_agree_sooner() -> String:
	var v := _two()
	var w: World = v[0]
	var plain := Social.honour_chance(w, v[1].id, v[2].id)
	_dress(w, v[2])
	var fine := Social.honour_chance(w, v[1].id, v[2].id)
	print("   finery %d: asked, %d%% then %d%%" % [Finery.of(defs, v[2]), roundi(plain * 100), roundi(fine * 100)])
	if Finery.of(defs, v[2]) != Finery.FULL:
		return "all that is full finery: %d" % Finery.of(defs, v[2])
	if absf(Social.opinion(w, v[1].id, v[2].id)) > 90.0:
		return "setup: they think neither the world nor the worst of each other"
	return "" if absf(fine - plain - Finery.REGARD / 200.0) < 0.001 else "%.3f then %.3f" % [plain, fine]


func and_ask_less_in_trade() -> String:
	var v := _two()
	var w: World = v[0]
	_give(w, v[1].inventory, "axe", 1)
	_give(w, v[2].inventory, "coin", 200)
	var plain := float(Trade.appraise(w, defs, v[2], v[1], {"coin": 50}, {"axe": 1}).need)
	_dress(w, v[2])
	var fine := float(Trade.appraise(w, defs, v[2], v[1], {"coin": 50}, {"axe": 1}).need)
	print("   for an axe they want %.1f, then %.1f" % [plain, fine])
	return "" if fine < plain * 0.99 and fine > plain * 0.9 else "a little less, not %.2f to %.2f" % [plain, fine]


func and_warm_to_you_faster() -> String:
	var gains := []
	for fine in [false, true]:
		var v := _two()
		if fine:
			_dress(v[0], v[2])
		var a0 := Social.opinion(v[0], v[1].id, v[2].id)
		var b0 := Social.opinion(v[0], v[2].id, v[1].id)
		Social.chatted(v[0], defs, v[1].id, v[2].id)
		gains.append([Social.opinion(v[0], v[1].id, v[2].id) - a0, Social.opinion(v[0], v[2].id, v[1].id) - b0])
	print("   a chat: %s, then %s" % gains)
	if float(gains[1][0]) <= float(gains[0][0]):
		return "the other warms faster to the finely dressed: %s" % [gains]
	return "" if absf(float(gains[1][1]) - float(gains[0][1])) < 0.001 else "the well dressed think no more of the plain: %s" % [gains]


func it_lifts_esteem() -> String:
	var v := _two()
	var c: Dictionary = defs.get_def("needs", "esteem").change
	var plain := float(Standing.esteem(v[0], v[1], c).target)
	_give(v[0], v[1].inventory, "wool_tunic", 1)
	_give(v[0], v[1].inventory, "lined_cloak", 1)
	var wool := float(Standing.esteem(v[0], v[1], c).target)
	_strip(v[0], v[1])
	_dress(v[0], v[1])
	var fine := float(Standing.esteem(v[0], v[1], c).target)
	print("   esteem settles at %.1f, in good wool %.1f, in full finery %.1f" % [plain, wool, fine])
	return "" if wool > plain and fine > wool and fine - plain <= float(c.dyed_max) + float(c.finery_max) + 0.01 else "each step a little higher"


func of_two_as_warm_the_finer_is_worn() -> String:
	var v := _two()
	_give(v[0], v[1].inventory, "wool_tunic", 1)
	_give(v[0], v[1].inventory, "red_wool_tunic", 1)
	if String(Needs.worn(defs, v[1]).get("body", "")) != "red_wool_tunic":
		return "worn: %s" % [Needs.worn(defs, v[1])]
	_give(v[0], v[1].inventory, "wool_cape", 1)
	_give(v[0], v[1].inventory, "pelt_cloak", 1)
	var warmer := "pelt_cloak" if Needs._warmth(defs, "pelt_cloak") > Needs._warmth(defs, "wool_cape") else "wool_cape"
	return "" if String(Needs.worn(defs, v[1]).get("cloak", "")) == warmer else "warmth comes first"


func undressed_it_is_gone() -> String:
	var v := _two()
	var plain := Social.honour_chance(v[0], v[1].id, v[2].id)
	var regard := Social.opinion(v[0], v[1].id, v[2].id)
	_dress(v[0], v[2])
	if Social.opinion(v[0], v[1].id, v[2].id) != regard:
		return "what they truly think is not touched"
	_strip(v[0], v[2])
	return "" if absf(Social.honour_chance(v[0], v[1].id, v[2].id) - plain) < 0.0001 else "it stays when the clothes are off"
