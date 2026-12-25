extends SceneTree
## 0.97 playtest notes (2026-12-21): a nap is light sleep (half a night's rest an hour); a village
## short of food with wild food in season round it gathers and hunts before it sends anyone to buy
## (and buys once it is down to a few days, or in a winter with nothing to gather); a tending done in
## a drought says so; the obituaries can show only the characters the player has been.
##   godot --headless --path game --script res://tools/check_notes097.gd [-- --only <scenario>]
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Args := preload("res://tools/args.gd")

var defs
var failed := 0

const SCENARIOS := ["a_nap_is_light_sleep", "a_short_village_forages_first", "it_buys_when_very_short_or_in_winter",
		"the_tending_toast_knows_a_drought", "obituaries_filter_to_your_characters",
		"a_glow_lantern_shines_for_days", "a_bridge_costs_more_than_a_raft", "wealth_says_its_steps",
		"a_trip_says_where_and_who", "blunt_weapons_crush_armour", "a_full_pack_is_emptied_where_it_stands",
		"to_raise_it_names_every_way"]


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(args.get("only", ""))
	for n in SCENARIOS:
		if only != "" and n != only:
			continue
		var msg: String = call(n)
		if msg != "":
			failed += 1
		print(("PASS " if msg == "" else "FAIL ") + n + ("" if msg == "" else ": " + msg))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(s := 7) -> World:
	var w := World.new()
	w.found(defs, s, "2026-01-01T00:00:00Z", true)
	return w


func _rest_id() -> String:
	for id in defs.listed("needs"):
		if String(defs.get_def("needs", id).change.get("driver", "")) == "awake":
			return id
	return ""


func a_nap_is_light_sleep() -> String:
	var rid := _rest_id()
	var gains := []
	for nap in [false, true]:
		var w := _world()
		var pc := w.pc_entity()
		pc.needs[rid] = 40.0
		pc.action = {"type": "sleep", "started": w.time}
		if nap:
			pc.action["until"] = w.time + 2 * Clock.HOUR
		for i in 120:
			Needs.tick(w, defs, pc, 60)
		gains.append(float(pc.needs[rid]) - 40.0)
	if not (gains[0] > 8.0 and absf(gains[1] - gains[0] * Needs.NAP_SHARE) < 0.6):
		return "two hours' sleep gave %.1f, a two-hour nap %.1f: the nap should give half" % [gains[0], gains[1]]
	return ""


## The first trading village that is not the player's home.
func _short(w: World) -> Dictionary:
	var pc_home := w.pc_entity()
	for p in w.map.places:
		var pid := String(p.id)
		var m := Rounds._market(w, defs, pid, Rounds.Lazy.l(Rounds.RAIDS).per_day_food(defs))
		if m.is_empty() or (pc_home != null and pid == Rounds.Places.home_id(w, pc_home)):
			continue
		return {"pid": pid, "m": m}
	return {}


func a_short_village_forages_first() -> String:
	var w := _world()
	w.time = int(defs.config.calendar.season_days) * Clock.DAY + 10 * Clock.DAY   # summer
	var got := _short(w)
	if got.is_empty():
		return "no village to trade"
	var m: Dictionary = got.m.duplicate()
	m["days"] = 4.5
	m["forage"] = Rounds.forage(w, defs, Rounds.Places.area(w, String(got.pid)))
	if float(m.forage) < Rounds.FORAGE_GOOD:
		return "summer's land round %s gives %.2f: expected wild food in season" % [got.pid, float(m.forage)]
	var r := Rounds.reason(m)
	if r == "buy":
		return "4.5 days a head with the land giving %.2f: sent to buy instead of gathering" % float(m.forage)
	return ""


func it_buys_when_very_short_or_in_winter() -> String:
	var w := _world()
	w.time = int(defs.config.calendar.season_days) * Clock.DAY + 10 * Clock.DAY
	var got := _short(w)
	var m: Dictionary = got.m.duplicate()
	m["days"] = 2.0
	m["forage"] = Rounds.forage(w, defs, Rounds.Places.area(w, String(got.pid)))
	if Rounds.reason(m) != "buy":
		return "2 days a head in summer: should go to buy (%s)" % Rounds.reason(m)
	var mw: Dictionary = got.m.duplicate()
	mw["days"] = 4.5
	mw["forage"] = 0.0   # (a winter with nothing to gather, or ground worked out)
	if Rounds.reason(mw) != "buy":
		return "4.5 days a head with nothing to gather: should go to buy (%s)" % Rounds.reason(mw)
	return ""


func the_tending_toast_knows_a_drought() -> String:
	var src := FileAccess.get_file_as_string("res://view/main.gd")
	var sap := FileAccess.get_file_as_string("res://sim/systems/saplings.gd")
	if not sap.contains("\"drought\": Lazy.l(\"res://sim/systems/weather.gd\").drought(world, defs)"):
		return "tended_planting doesn't carry the drought"
	if not src.contains("needs tending again in %d day%s: there's a drought."):
		return "the toast has no drought wording"
	return ""


func obituaries_filter_to_your_characters() -> String:
	var src := FileAccess.get_file_as_string("res://view/history_screens.gd")
	if not (src.contains("static var only_yours") and src.contains("Only your characters") and src.contains("yours.has(int(ob.id))")):
		return "no filter on the obituaries"
	return ""


func a_glow_lantern_shines_for_days() -> String:
	var B = load("res://sim/systems/burning.gd")
	var hrs: float = float(B.CHARGE_MULT) * float(defs.get_def("spells", "glimmer").effect.get("hours", 6))
	if hrs < 60.0:
		return "a Glimmer charge lasts %.0f hours: should be a few days" % hrs
	return ""


func _cost(sid: String) -> Dictionary:
	var out := {}
	for inp in defs.get_def("structures", sid).build.inputs:
		out[String(inp.item)] = int(inp.qty)
	return out


func a_bridge_costs_more_than_a_raft() -> String:
	var b := _cost("timber_bridge")
	var r := _cost("raft")
	if int(b.get("thatch", 0)) <= 0:
		return "a timber bridge needs no thatch: %s" % b
	if int(b.get("poles", 0)) <= int(r.get("poles", 0)) or int(b.get("thatch", 0)) <= int(r.get("thatch", 0)):
		return "a bridge %s isn't dearer than a raft %s" % [b, r]
	return ""


func wealth_says_its_steps() -> String:
	var C = load("res://sim/systems/culture.gd")
	var w: String = C.wealth_steps()
	if w.contains("doubling") or not w.contains("5 at 1,000 worth") or not w.contains("10 at 3,000"):
		return "the wealth steps read: %s" % w
	var h := FileAccess.get_file_as_string("res://view/help.gd")
	if h.contains("for each doubling"):
		return "Help still says 'for each doubling'"
	return ""


## 0.99 (playtest: "To raise it - more people (3 a head), more wealth (...), <null>."): every way a
## village's draw can rise has its words, and the list takes the serial comma.
func to_raise_it_names_every_way() -> String:
	var C = load("res://sim/systems/culture.gd")
	var w := _world()
	var pid := String(w.place_ids.keys()[0])
	var pe = C._pe(w, pid)
	for i in C.FACTORS.size():
		var f := []
		for j in C.FACTORS.size():
			f.append(0 if j == i else int(C.MOSTS[j]))
		var st: Dictionary = pe.ai.get(C.KEY, {}).duplicate(true)
		st["f"] = f
		pe.ai[C.KEY] = st
		var said: String = C.raise_words(w, pid)
		if said.contains("null") or said.length() < 8:
			return "%s alone: '%s'" % [C.FACTORS[i], said]
	var st2: Dictionary = pe.ai[C.KEY]
	st2["f"] = [0, 0, 0, 0, 0, 0]
	var three: String = C.raise_words(w, pid)
	if three.contains("null") or three.count(", and ") != 1:
		return "three ways, with the serial comma: '%s'" % three
	return ""


## Playtest: "Seek a teacher - Sedgeham, with 0. Do > Here: Go home ... all of that seems wrong".
## The trip's status line is a plain sentence: what, where, with whom, and how to end it.
func a_trip_says_where_and_who() -> String:
	var M = load("res://view/main.gd")
	var a: String = M._trip_words("seek", "sedgeham")
	if a != "Seeking a teacher at Sedgeham":
		return "the seek trip reads: %s" % a
	if M._company_words(0) != "on your own" or M._company_words(1) != "with 1 other" or M._company_words(3) != "with 3 others":
		return "the company reads: %s / %s / %s" % [M._company_words(0), M._company_words(1), M._company_words(3)]
	for k in ["raid", "trade", "hunt", "forage", "fish", "patrol", "explore", "tend", "seek", "prospect"]:
		if not M.TRIP_PHRASES.has(k):
			return "no phrase for a %s trip" % k
	var src := FileAccess.get_file_as_string("res://view/main.gd")
	if src.contains("Do → Here: Go home") or src.contains(", with %d. Do"):
		return "the old wording is still in main.gd"
	return ""


## Playtest: "why would I use the heartwood mace when the ironwood spear has more damage and reach?"
## The blunt weapons (the heartwood mace, the maul) crush: each blow ignores 2 points of armour, so
## against the armoured they out-hit the edged; the words say so.
func blunt_weapons_crush_armour() -> String:
	var Arms = load("res://sim/systems/arms.gd")
	for id in ["heartwood_mace", "maul"]:
		var w: Dictionary = defs.get_def("items", id).weapon
		if int(w.get("pierce", 0)) != 2:
			return "%s doesn't crush (pierce %s)" % [id, w.get("pierce", 0)]
		if not Arms.words(w).contains("crushing (each blow ignores 2 points of armour)") or not Arms.marks(w).has("crushing"):
			return "%s's words: %s" % [id, Arms.words(w)]
	# (on average, through 3 points of armour: the mace's d8 crushing beats the spear's d10)
	var mace: Dictionary = defs.get_def("items", "heartwood_mace").weapon
	var spear: Dictionary = defs.get_def("items", "ironwood_spear").weapon
	var through := func(w: Dictionary, armour: int) -> float:
		var sides := int(String(w.damage).substr(1))
		var a := maxi(0, armour - int(w.get("pierce", 0)))
		var t := 0.0
		for r in range(1, sides + 1):
			t += maxi(0, r - a)
		return t / sides
	if through.call(mace, 3) <= through.call(spear, 3):
		return "through 3 armour the mace does %.2f, the spear %.2f" % [through.call(mace, 3), through.call(spear, 3)]
	if through.call(mace, 0) >= through.call(spear, 0):
		return "unarmoured, the spear should still out-hit the mace"
	return ""


## The designer's world (2026-12-21, "hulda is in a loop. I've seen mabel in the same loop too"): a
## villager with a full pack at the root cellar, come for the meal's grain, made room by walking
## to the hut with the firewood (the first thing listed) and was sent back by cooking, all day.
## What belongs in a store within reach goes there first.
func a_full_pack_is_emptied_where_it_stands() -> String:
	var Places = load("res://sim/systems/places.gd")
	var AI = load("res://sim/systems/ai.gd")
	var Inventory = load("res://sim/systems/inventory.gd")
	var Fire = load("res://sim/systems/fire.gd")
	var w := _world()
	var m = null
	for p in Places.members(w, "homestead"):
		if p.id != w.pc:
			m = p
			break
	if m == null:
		return "no villager at home"
	var home: Rect2i = Places.home_area(w, m)
	# a cellar at the far side of home from the hut's store
	var hut_store = Places.store(w, defs, m, home)
	var spot := Vector2i(-1, -1)
	for y in range(home.position.y, home.end.y - 1):
		for x in range(home.position.x, home.end.x - 1):
			var p := Vector2i(x, y)
			if hut_store != null and (p - Vector2i(int(hut_store.pos[0]), int(hut_store.pos[1]))).length() < 5.0:
				continue
			if w.map.walkable(p) and w.map.walkable(p + Vector2i(1, 1)) and w.map.walkable(p + Vector2i(1, 0)) and w.map.walkable(p + Vector2i(0, 1)) \
					and w.structure_at(p) == null and w.structure_at(p + Vector2i(1, 1)) == null and w.structure_at(p + Vector2i(1, 0)) == null and w.structure_at(p + Vector2i(0, 1)) == null:
				spot = p
				break
		if spot.x >= 0:
			break
	if spot.x < 0:
		return "no room for a cellar at home"
	var cellar = w.add_structure(defs, "root_cellar", spot, 0.0)
	m.pos = Places.beside(w, defs, cellar, spot + Vector2i(3, 0))
	m.action = null
	m.inventory.clear()
	Inventory.add(m.inventory, "firewood", 7)
	w.ledger_change("firewood", 7)
	for it in [["raw_meat", 3], ["roots", 3]]:
		Inventory.add(m.inventory, it[0], it[1])
		w.ledger_change(it[0], it[1])
	if not Fire.touches(defs, cellar, m.pos):
		return "the villager isn't beside the cellar (%s, cellar at %s)" % [m.pos, spot]
	var fw = Places.store_for(w, defs, m, home, "firewood")
	if fw == null or fw == cellar or Fire.touches(defs, fw, m.pos):
		return "the setup wants the firewood's store out of reach (%s)" % [fw]
	var food_before: int = Inventory.count(m.inventory, "raw_meat") + Inventory.count(m.inventory, "roots")
	AI._put_away(w, defs, m)
	var food_after: int = Inventory.count(m.inventory, "raw_meat") + Inventory.count(m.inventory, "roots")
	if food_after >= food_before:
		return "beside the cellar with meat and roots, they walked off with them (doing %s)" % [m.action]
	# Every store at home full: what belongs in one goes on the ground where they stand.
	m.action = null
	Inventory.add(m.inventory, "roots", 5)
	w.ledger_change("roots", 5)
	var piles_before: int = w.structures.filter(func(x): return String(x.type) == "pile").size()
	if not AI._drop_overflow(w, defs, m):
		return "at home, nothing was dropped"
	if w.structures.filter(func(x): return String(x.type) == "pile").size() <= piles_before:
		return "dropped, but no pile lies there"
	return ""
