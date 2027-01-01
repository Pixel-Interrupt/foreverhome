extends SceneTree
## 0.98 simulation items: a plan's materials fetched from the store are held for it and one
## villager supplies each item (pole_loop); a storm drenches whoever is caught out in it, drenched
## warms slower, and villagers go in (storms); buildings in a village nobody lives in wear faster,
## more the longer it stands empty (empty_wear); a village's path network is laid edge to edge,
## never corner to corner (path_edges); the longship is a plan to learn, kept on load for anyone
## with one at home (longship_plan).
##   godot --headless --path game --script res://tools/check_sim098.gd [-- --only <scenario>]
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Args := preload("res://tools/args.gd")
const Drench := preload("res://sim/systems/drench.gd")
const Entity := preload("res://sim/state/entity.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Social := preload("res://sim/systems/social.gd")

var defs
var failed := 0

const SCENARIOS := ["supplies_are_held_and_one_brings_them", "what_is_beside_you_is_at_hand", "a_storm_drenches_and_drenched_warms_slower",
		"villagers_go_in_in_a_storm", "an_empty_village_wears_faster", "village_paths_join_edge_on",
		"the_longship_is_learned", "a_field_waits_out_the_storm", "a_hide_cloak_sheds_some_rain",
		"a_cloak_taken_off_stays_out_of_the_armoury", "a_stuck_plan_lets_the_promise_lapse",
		"a_soaking_dries_in_fair_air_and_under_a_roof"]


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
	w._defs = defs
	return w


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _villagers(w: World, home := "homestead") -> Array:
	return Places.members(w, home).filter(func(o): return o.id != w.pc)


## A storm all of today (the day's draw already made: Weather.update leaves it until midnight).
func _storm(w: World) -> void:
	w.weather["day"] = Clock.day(w.time)
	w.weather["sky"] = "storm"


func _fair(w: World) -> void:
	w.weather["day"] = Clock.day(w.time)
	w.weather["sky"] = "fair"


# --- pole_loop ---------------------------------------------------------------------------------

var _n := 0

## Another grown housemate at `place`, standing in its middle.
func _lodger(w: World, place: String):
	var e := Entity.new()
	e.id = w.new_id()
	e.kind = "person"
	e.persistent = true
	_n += 1
	e.name = "Lodger%d" % _n
	e.born = w.time - 30 * Clock.year_seconds(defs.config.calendar)
	for n in defs.ids("needs"):
		e.needs[n] = 95.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	Peoples.become(defs, e, Peoples.default_id(defs))
	e.pos = Places.area(w, place).get_center()
	e.tier = 1
	w.add(e)
	Social.form(w, "home", e.id, w.place_ids[place])
	w._home_cache = {}
	return e


## The designer's save: a raft planned 17 tiles from the poles' store; seven housemates each took
## poles and put them back in the same store about ten minutes later, some three times, before one
## brought them all. A household and a plan short of poles, the poles in a store at home far from it:
## over a game day no pole goes back into the store, no two of them supply the poles at once, and
## the plan gets them.
const PLAN_TYPE := "watchtower"   # (30 poles: a job for several hands as the board reckoned it)

func supplies_are_held_and_one_brings_them() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home: Rect2i = Places.area(w, "homestead")
	while _villagers(w).size() < 7:   # (seven housemates, as in the designer's village)
		_lodger(w, "homestead")
	var store = Places.store(w, defs, _villagers(w)[0], home) if not _villagers(w).is_empty() else null
	if store == null:
		return "no store at home"
	var sp := Vector2i(int(store.pos[0]), int(store.pos[1]))
	# the plan: a watchtower (all but its poles delivered), on home's outskirts as far from the store as it goes
	var best := Vector2i(-1, -1)
	var best_d := 0.0
	for y in range(home.position.y - Places.OUTSKIRTS, home.end.y + Places.OUTSKIRTS):
		for x in range(home.position.x - Places.OUTSKIRTS, home.end.x + Places.OUTSKIRTS):
			var p := Vector2i(x, y)
			var d := (p - sp).length()
			if d > best_d and d < 26.0 and Places.on_outskirts(w, home, p) and Building.placement_problem(w, defs, PLAN_TYPE, p) == "":
				best = p
				best_d = d
	if best.x < 0 or best_d < 14.0:
		return "no room for the plan 14+ tiles from the store (best %s, %.1f)" % [best, best_d]
	if Building.place(w, defs, PLAN_TYPE, best, int(pc.id)) != "":
		return "the plan wasn't laid at %s: %s" % [best, Building.placement_problem(w, defs, PLAN_TYPE, best)]
	var plan = Building.plan_at(w, defs, best)
	for i in defs.get_def("structures", PLAN_TYPE).build.inputs:   # (all but the poles delivered: counted as made)
		if String(i.item) != "poles":
			plan.delivered[String(i.item)] = int(i.qty)
			w.ledger_change(String(i.item), int(i.qty))
	var need: int = int(Building.missing(defs, plan).get("poles", 0))
	# every pole at home into that one store, plenty of them
	for s in Places.stores(w, defs, home):
		var n := Inventory.count(s.storage, "poles")
		if n > 0 and s != store:
			Inventory.take(s.storage, "poles", n)
			w.ledger_change("poles", -n)
	_give(w, store.storage, "poles", need * 2 - Inventory.count(store.storage, "poles"))
	for o in Places.members(w, "homestead"):
		_feed(o)
		Inventory.take(o.inventory, "poles", Inventory.count(o.inventory, "poles"))
	pc.pos = Vector2i(home.position.x + 1, home.position.y + 1)   # (the player at home, idle: the bubble)
	# The loop's cause: poles a villager takes at the store for the plan fill the pack, and a
	# heavy pack's materials were put away at the next think. Held for the plan, they stay.
	var AI = load("res://sim/systems/ai.gd")
	var m = _villagers(w)[0]
	m.pos = Places.beside(w, defs, store, sp + Vector2i(0, 3))
	m.action = null
	var before_take: int = Inventory.count(store.storage, "poles")
	AI._supply_plan(w, defs, m, int(plan.id), "poles")
	var took: int = Inventory.count(m.inventory, "poles")
	if took <= 0:
		return "beside the store, %s took no poles for the plan (doing %s)" % [m.name, m.action]
	if AI._to_put_away(w, defs, m).any(func(r): return String(r[0]) == "poles"):
		return "%d poles just taken for the plan are on the list to put away" % took
	AI._put_away(w, defs, m)
	if Inventory.count(store.storage, "poles") != before_take - took:
		return "putting away sent the plan's poles back into the store"
	var skey := "supply:%d:poles" % int(plan.id)
	var stored_back := 0
	var most_at_once := 0
	var last: int = Inventory.count(store.storage, "poles")
	var t0: int = w.time
	while w.time - t0 < Clock.DAY:
		Sim.run(w, defs, 5 * Clock.MINUTE)
		_feed(pc)
		var now: int = Inventory.count(store.storage, "poles")
		if now > last:
			stored_back += now - last
		last = now
		var on := 0
		for o in _villagers(w):
			var c = o.ai.get("claim")
			if c is Dictionary and String(c.get("k", "")) == skey and w.time < int(c.get("until", 0)):
				on += 1
		most_at_once = maxi(most_at_once, on)
		if Building.get_plan(w, int(plan.id)) == null or int(Building.missing(defs, plan).get("poles", 0)) == 0:
			break
	var left: int = int(Building.missing(defs, plan).get("poles", 0)) if Building.get_plan(w, int(plan.id)) != null else 0
	if stored_back > 0:
		return "%d poles taken for the plan went back into the store" % stored_back
	if most_at_once > 1:
		return "%d villagers supplied the plan's poles at once" % most_at_once
	if left > 0:
		return "a day on, the plan still wants %d of %d poles" % [left, need]
	return ""


# --- storms --------------------------------------------------------------------------------------

## Out in a winter storm someone is soon drenched: it feels colder, warmth drains faster than on a
## dry winter day (a real danger) but not in a few hours (not certain death), and back under a roof
## by a fire, warmth comes back slower until they dry; dried, it is gone. The same for the player.
func a_storm_drenches_and_drenched_warms_slower() -> String:
	var w := _world()
	var cal: Dictionary = defs.config.calendar
	w.time += 3 * int(cal.season_days) * Clock.DAY + 13 * Clock.HOUR - (w.time % Clock.DAY)   # winter, 13:00
	var pc = w.pc_entity()
	_feed(pc)
	# out in the open, well away from any roof or fire
	var open := Vector2i(-1, -1)
	for r in range(20, 80, 2):
		var p: Vector2i = pc.pos + Vector2i(r, 0)
		if w.map.walkable(p) and w.structure_at(p) == null and w.warmth_at(p) <= 0.0 and w.map.place_at(p).is_empty():
			open = p
			break
	if open.x < 0:
		return "no open ground"
	pc.pos = open
	pc.action = null
	var wid := "warmth"
	_fair(w)
	var dry_felt := Needs.felt_temperature(w, defs, pc)
	pc.needs[wid] = 100.0
	for i in 60:
		Needs.tick(w, defs, pc, 60)
	var dry_loss: float = 100.0 - float(pc.needs[wid])
	if pc.ai.has("drenched"):
		return "drenched on a fair day"
	_storm(w)
	pc.needs[wid] = 100.0
	for i in 60:
		Needs.tick(w, defs, pc, 60)
	var wet_loss: float = 100.0 - float(pc.needs[wid])
	var lv: int = int(pc.ai.get("drenched", 0))
	if lv < 50:
		return "an hour out in a storm, drenched only %d" % lv
	var wet_felt := Needs.felt_temperature(w, defs, pc)
	if dry_felt - wet_felt < float(defs.config.climate.weather.storm_c) + 4.0:
		return "drenched in the storm it feels %.1f°C, dry and fair %.1f°C: the soaking should be felt" % [wet_felt, dry_felt]
	if wet_loss < 1.5 * dry_loss:
		return "an hour in a winter storm took %.1f warmth against %.1f dry: not much of a danger" % [wet_loss, dry_loss]
	if wet_loss > 100.0 / 6.0:
		return "an hour in a winter storm took %.1f warmth: dead in a few hours" % wet_loss
	# home: under a roof by the hearth, a drenched twin against a dry one
	var hut = null
	for s in w.structures:
		if int(defs.get_def("structures", String(s.type)).get("capacity", 0)) > 0 and defs.get_def("structures", String(s.type)).get("properties", {}).get("weatherproofing", 0.0) > 0.0:
			hut = s
			break
	if hut == null:
		return "no hut"
	if defs.get_def("structures", String(hut.type)).has("burns"):
		hut["fuel"] = 40.0
		w.index_structures(defs)
	var inside := Vector2i(int(hut.pos[0]), int(hut.pos[1]))
	var gains := []
	for wet in [false, true]:
		pc.pos = inside
		pc.needs[wid] = 20.0
		if wet:
			pc.ai["drenched"] = 100
		else:
			pc.ai.erase("drenched")
		var before := Needs.felt_temperature(w, defs, pc)
		if before < float(defs.get_def("needs", wid).change.comfortable_c) and not wet:
			return "the hut by its hearth isn't warm enough to test in (%.1f°C)" % before
		for i in 30:
			Needs.tick(w, defs, pc, 60)
		gains.append(float(pc.needs[wid]) - 20.0)
	print("  (winter, an hour outdoors: dry %.1f warmth lost, a storm drenched %.1f; felt %.1f against %.1f°C; half an hour by the hearth: dry +%.1f, drenched +%.1f)" % [dry_loss, wet_loss, wet_felt, dry_felt, gains[0], gains[1]])
	if not (gains[1] < 0.6 * gains[0]):
		return "half an hour by the hearth: dry +%.1f, drenched +%.1f: drenched should warm slower" % [gains[0], gains[1]]
	for i in 6 * 60:
		Needs.tick(w, defs, pc, 60)
	if pc.ai.has("drenched"):
		return "six hours under a roof by the fire and still wet (%d)" % int(pc.ai.drenched)
	return ""


## 1.0 (the designer: "why am I drenched? It's sunny and 14c"): drenched out of doors on a fair day,
## or under a roof with no fire, someone dries as Drench says (a tenth of the soak an hour out of doors,
## a fifth under a roof), minute by minute as the game ticks it. The level was rounded to a whole point
## each minute, which put a sixth or a third of a point straight back: only a fire dried anyone.
func a_soaking_dries_in_fair_air_and_under_a_roof() -> String:
	var w := _world()
	var cal: Dictionary = defs.config.calendar
	w.time += int(cal.season_days) * Clock.DAY + 10 * Clock.HOUR - (w.time % Clock.DAY)   # summer, 10:00
	var pc = w.pc_entity()
	_feed(pc)
	_fair(w)
	var open := Vector2i(-1, -1)
	for r in range(20, 80, 2):
		var p: Vector2i = pc.pos + Vector2i(r, 0)
		if w.map.walkable(p) and w.structure_at(p) == null and w.warmth_at(p) <= 0.0 and w.map.place_at(p).is_empty():
			open = p
			break
	if open.x < 0:
		return "no open ground"
	var roofed := Vector2i(-1, -1)
	for st in w.structures:
		var d: Dictionary = defs.get_def("structures", String(st.type))
		if d.get("properties", {}).get("weatherproofing", 0.0) > 0.0 and not d.has("burns"):
			var at := Vector2i(int(st.pos[0]), int(st.pos[1]))
			if w.warmth_at(at) <= 0.0 and Drench.roofed(w, defs, at):
				roofed = at
				break
	pc.action = null
	var spots := [["out of doors on a fair day", open, Drench.DRY_AIR]]
	if roofed.x >= 0:
		spots.append(["under a roof with no fire", roofed, Drench.DRY_ROOF])
	for spot in spots:
		pc.pos = spot[1]
		pc.ai["drenched"] = 64
		pc.ai.erase(Drench.PART)
		for i in 60:
			Needs.tick(w, defs, pc, 60)
			_feed(pc)
		var after_hour := Drench.level(pc) + float(pc.ai.get(Drench.PART, 0)) / 1000.0
		var want: float = 64.0 - float(spot[2])
		print("  %s: 64 an hour ago, %.2f now (want %.1f)" % [spot[0], after_hour, want])
		if absf(after_hour - want) > 0.5:
			return "%s an hour dried 64 to %.2f, not %.1f" % [spot[0], after_hour, want]
		for i in int(ceil(64.0 / float(spot[2]))) * 60:
			Needs.tick(w, defs, pc, 60)
			_feed(pc)
		if pc.ai.has("drenched") or pc.ai.has(Drench.PART):
			return "%s still wet (%s) long after it should have dried" % [spot[0], pc.ai.get("drenched")]
	if roofed.x < 0:
		print("  (no roof without a fire on this map: out of doors only)")
	return ""


## A storm by day: a villager out at work goes in under a roof, and stays in until it has passed
## (nobody with a roof at home spends the storm out of doors).
func villagers_go_in_in_a_storm() -> String:
	var w := _world()
	w.time += 10 * Clock.HOUR - (w.time % Clock.DAY)   # 10:00
	var pc = w.pc_entity()
	var vs := _villagers(w)
	if vs.is_empty():
		return "no villagers"
	var home: Rect2i = Places.area(w, "homestead")
	pc.pos = Vector2i(home.position.x + 1, home.position.y + 1)
	Sim.run(w, defs, 30 * Clock.MINUTE)   # (out at their day's work)
	for o in Places.members(w, "homestead"):
		_feed(o)
		o.ai["traits"] = ["timid", "steady"]   # (1.6: those a storm always sends in; the rest: check_storm160)
	_storm(w)
	var outside := {}
	var t0: int = w.time
	while w.time - t0 < 4 * Clock.HOUR:
		Sim.run(w, defs, 5 * Clock.MINUTE)
		_feed(pc)
		if w.time - t0 < Clock.HOUR:
			continue   # (an hour to get in)
		for o in _villagers(w):
			if o.tier == 1 and o.alive and o.pos != null and not w.structure_at(o.pos) is Dictionary:
				outside[o.name] = int(outside.get(o.name, 0)) + 5
			elif o.tier == 1 and o.alive and o.pos != null:
				var sd: Dictionary = defs.get_def("structures", String(w.structure_at(o.pos).type))
				if float(sd.get("properties", {}).get("weatherproofing", 0.0)) <= 0.0:
					outside[o.name] = int(outside.get(o.name, 0)) + 5
	for n in outside:
		if int(outside[n]) > 45:
			return "%s spent %d minutes out in the storm after the first hour (%s)" % [n, int(outside[n]), outside]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## 0.99 (playtest: Hulda stepped out to her field and back in, over and over, through a storm): a
## field's errand walks by its own command, so it went out a step and was sent in again, all
## storm long. Now the walk out is put aside: everyone stays in, and hardly steps out at all.
func a_field_waits_out_the_storm() -> String:
	var w := _world()
	w.time += 10 * Clock.HOUR - (w.time % Clock.DAY)   # 10:00
	var pc = w.pc_entity()
	var vs := _villagers(w)
	if vs.is_empty():
		return "no villagers"
	var home: Rect2i = Places.area(w, "homestead")
	pc.pos = Vector2i(home.position.x + 1, home.position.y + 1)
	var pos := Vector2i(-1, -1)
	for y in range(home.position.y - 6, home.end.y + 6):
		for x in range(home.position.x - 6, home.end.x + 6):
			if pos.x < 0 and Building.placement_problem(w, defs, "field", Vector2i(x, y)) == "":
				pos = Vector2i(x, y)
	if pos.x < 0:
		return "no room for a field"
	var f: Dictionary = w.add_structure(defs, "field", pos)
	f["crop"] = {"id": "barley", "sown": w.time - 3 * Clock.DAY, "progress": 20.0, "tended": w.time - 3 * Clock.DAY, "neglect": 0, "failed": ""}
	_storm(w)
	for o in Places.members(w, "homestead"):
		_feed(o)
		o.ai["traits"] = ["timid", "steady"]
		if o.id != w.pc and o.bed != null:
			o.pos = Vector2i(o.bed)
			o.action = null
			o.ai["next_think"] = 0
	var outs := {}
	var was := {}
	var t0: int = w.time
	while w.time - t0 < 3 * Clock.HOUR:
		Sim.run(w, defs, Clock.MINUTE)
		_feed(pc)
		for o in _villagers(w):
			if o.tier != 1 or not o.alive or o.pos == null:
				continue
			var under: bool = Drench.roofed(w, defs, o.pos)
			if was.get(o.id, true) and not under:
				outs[o.name] = int(outs.get(o.name, 0)) + 1
			was[o.id] = under
	for n in outs:
		if int(outs[n]) > 3:
			return "%s stepped out %d times in three hours of storm (%s)" % [n, int(outs[n]), outs]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


## 0.99 (playtest: "hide capes should keep the rain off like a reed cape does"): a hide cloak keeps
## some of a storm off, less than a reed cape.
func a_hide_cloak_sheds_some_rain() -> String:
	var w := _world()
	var e = _villagers(w)[0]
	var cover := {}
	for it in ["", "hide_cloak", "reed_cape"]:
		e.inventory = e.inventory.filter(func(st): return not defs.get_def("items", String(st.item)).get("slot", "") == "cloak")
		if it != "":
			e.inventory.append({"item": it, "qty": 1, "spoil": 0.0})
		cover[it] = Drench.cover(defs, e)
	if not (float(cover[""]) < float(cover.hide_cloak) and float(cover.hide_cloak) < float(cover.reed_cape)):
		return "cover with nothing, a hide cloak, a reed cape: %s" % [cover]
	return ""



## 0.99 (the designer's world: wool cloaks in the armoury): someone who puts on the armoury's hide
## cloak (warmer now it sheds rain) keeps the wool cloak they take off, as the armoury doesn't take
## it, rather than leaving it there.
func a_cloak_taken_off_stays_out_of_the_armoury() -> String:
	var Clothes = load("res://sim/systems/clothes.gd")
	var w := _world()
	var e = _villagers(w)[0]
	e.inventory = e.inventory.filter(func(st): return not defs.get_def("items", String(st.item)).get("slot", "") == "cloak")
	e.inventory.append({"item": "wool_cloak", "qty": 1, "spoil": 0.0})
	var arm: Dictionary = w.add_structure(defs, "armoury", Vector2i(e.pos) + Vector2i(1, 0))
	arm.storage.append({"item": "hide_cloak", "qty": 1, "spoil": 0.0, "q": 2})   # (a fine one: warmer than wool now it sheds rain)
	if Places.accepts(defs, arm, "wool_cloak") or not Places.accepts(defs, arm, "hide_cloak"):
		return "the armoury should take a hide cloak and not a wool cloak"
	var on: Array = Clothes.dress(w, defs, e, arm)
	if not "hide_cloak" in on:
		return "the hide cloak wasn't put on: %s" % [on]
	if Inventory.count(arm.storage, "wool_cloak") > 0:
		return "the wool cloak was left in the armoury"
	if Inventory.count(e.inventory, "wool_cloak") != 1:
		return "the wool cloak isn't in the pack: %s" % [e.inventory]
	return ""


## 0.99.1 (the designer: "asked to build smokehouse, needs thatch, thatch doesnt grow in winter, broke
## word"): the player promised a hand with a housemate's smokehouse; it is short of thatch, there's
## none at home or in the pack, and none to cut in winter. The promise lapses (nothing owed), and is
## never counted as broken. With thatch in the pack, it stands.
## 0.99.1 (the designer: "if I'm standing next to a stack of firewood on the ground and a campfire...
## I should be able to directly feed the fire from the pile on the ground. See if that principle can
## be applied elsewhere"): a pile beside you feeds the fire, a torch in it lights, a writing in it
## burns; another household's store beside you is not at hand.
func what_is_beside_you_is_at_hand() -> String:
	var C = load("res://sim/core/commands.gd")
	var W = load("res://sim/systems/work.gd")
	var w := _world()
	var pc = w.pc_entity()
	var spot := Vector2i(-1, -1)
	for y in range(pc.pos.y - 25, pc.pos.y + 25):
		for x in range(pc.pos.x - 25, pc.pos.x + 25):
			var ok := true
			for dx in 3:
				var t := Vector2i(x + dx, y)
				if not w.map.walkable(t) or w.structure_at(t) != null or C.pile_at(w, defs, t) != null:
					ok = false
			if ok and spot.x < 0:
				spot = Vector2i(x, y)
	if spot.x < 0:
		return "no open ground for the test"
	pc.inventory = pc.inventory.filter(func(x): return not String(x.item) in ["firewood", "charcoal", "torch"])
	var fire: Dictionary = w.add_structure(defs, "campfire", spot + Vector2i(2, 0), 0.0)
	pc.pos = spot
	Inventory.add(pc.inventory, "firewood", 3)
	Inventory.add(pc.inventory, "torch", 1)
	var why := String(C.apply(w, defs, {"type": "drop", "item": "firewood", "qty": 3}))
	why += String(C.apply(w, defs, {"type": "drop", "item": "torch", "qty": 1}))
	if why != "":
		return "drop: " + why
	pc.pos = spot + Vector2i(1, 0)   # the pile on one side, the fire on the other: all three touching
	var pile = C.pile_at(w, defs, spot)
	if pile == null or not pile in W.at_hand(w, defs, pc):
		return "the pile beside you isn't at hand"
	var from = Fire.store_at_hand(w, defs, pc, fire, "firewood")
	if from != pile:
		return "the fire's fuel isn't found in the pile: %s" % [from]
	why = String(C.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": int(fire.id), "item": "firewood", "from": int(pile.id)}))
	if why != "" or float(fire.get("fuel", 0.0)) <= 0.0:
		return "fed from the pile: %s (fuel %s)" % [why, fire.get("fuel")]
	if Inventory.count(pile.storage, "firewood") != 2:
		return "the pile has %d firewood, not 2" % Inventory.count(pile.storage, "firewood")
	if not "torch" in load("res://sim/systems/light.gd").lightable(defs, pc, w):
		return "the torch in the pile isn't offered"
	why = String(C.apply(w, defs, {"type": "light", "item": "torch"}))
	if why != "" or not pc.ai.has("light"):
		return "lighting the pile's torch: %s" % why
	# another household's store beside you is theirs, not at hand
	var theirs = null
	for st in w.structures:
		if st.has("storage") and String(st.type) != "pile" and load("res://sim/systems/theft.gd").owner(w, defs, st, pc) != "":
			theirs = st
	if theirs != null:
		var was: Vector2i = pc.pos
		pc.pos = Vector2i(int(theirs.pos[0]) - 1, int(theirs.pos[1]))
		if theirs in W.at_hand(w, defs, pc):
			return "another household's store counts as at hand"
		pc.pos = was
	return ""


func a_stuck_plan_lets_the_promise_lapse() -> String:
	var Offers = load("res://sim/systems/offers.gd")
	var w := _world()
	var cal: Dictionary = defs.config.calendar
	var guard := 0
	while Clock.season(w.time, cal) != "winter" and guard < 400:
		w.time += Clock.DAY
		guard += 1
	var pc = w.pc_entity()
	var e = _villagers(w)[0]
	var home := Places.home_area(w, pc)
	for st in w.structures:
		if st.has("storage"):
			st.storage = st.storage.filter(func(x): return String(x.item) != "thatch")
	pc.inventory = pc.inventory.filter(func(x): return String(x.item) != "thatch")
	var pl := {"id": w.new_id(), "type": "smokehouse", "pos": [home.position.x + 1, home.end.y + 2], "delivered": {"poles": 10, "stone": 10}, "labour": 0.0, "by": e.id}
	w.plans.append(pl)
	var promise := {"kind": "help", "for": e.id, "plan": int(pl.id), "since": w.time, "until": w.time + 24 * Clock.HOUR, "labour_at": 0.0, "delivered_at": 20}
	# with thatch in the pack the player could bring it: the promise stands
	Inventory.add(pc.inventory, "thatch", 2)
	pc.ai["promise"] = promise.duplicate()
	Offers.hour(w, defs)
	if not pc.ai.has("promise"):
		return "with thatch in the pack the promise went: %s" % [w.events.slice(-3)]
	pc.inventory = pc.inventory.filter(func(x): return String(x.item) != "thatch")
	var n0: int = w.events.size()
	Offers.hour(w, defs)
	if pc.ai.has("promise"):
		return "with no thatch to be had the promise still stands (could help: %s)" % [Offers.could_help(w, defs, pc, pl)]
	var kinds: Array = w.events.slice(n0).map(func(ev): return String(ev.kind))
	if "promise_broken" in kinds or not "promise_lapsed" in kinds:
		return "events: %s" % [kinds]
	var lapse: Dictionary = w.events.slice(n0).filter(func(ev): return String(ev.kind) == "promise_lapsed")[0]
	if String(lapse.data.get("short", "")) != "thatch":
		return "short of: %s" % [lapse.data]
	var said: String = load("res://view/event_text.gd").told(lapse, w, defs)
	print("  said: %s" % said)
	if not said.contains("thatch") or not said.contains("isn't owed"):
		return "words: %s" % said
	return ""

# --- empty_wear ----------------------------------------------------------------------------------

## A village nobody lives in: its buildings wear faster the longer it stands empty (no cliff: the
## first days barely so), against the same village lived in; an older world's empty village begins
## its count the first day it is seen.
func an_empty_village_wears_faster() -> String:
	var Wear = load("res://sim/systems/wear.gd")
	var lived := _world()
	var empty := _world()
	var place := ""
	for p in empty.map.places:
		var pid := String(p.id)
		if pid != Places.home_id(empty, empty.pc_entity()) and not Places.members(empty, pid).is_empty() \
				and Places.in_area(empty, p.area).any(func(s): return Wear.wears(defs, String(s.type))):
			place = pid
			break
	if place == "":
		return "no other village with buildings that wear"
	for o in Places.members(empty, place).duplicate():
		o.alive = false
		o.bed = null
	Entity.roster_rev += 1
	if not Places.members(empty, place).is_empty():
		return "the village's people are still counted as living there"
	var area: Rect2i = Places.area(empty, place)
	var ids := []
	for s in Places.in_area(empty, area):
		if Wear.wears(defs, String(s.type)):
			ids.append(int(s.id))
	var sum_at := func(w: World) -> int:
		var t := 0
		for s in w.structures:
			if int(s.id) in ids:
				t += Wear.condition(s)
		return t
	var start_l: int = sum_at.call(lived)
	var start_e: int = sum_at.call(empty)
	var lost := []   # [lived, empty] by day
	for d in 120:
		for w in [lived, empty]:
			w.time += Clock.DAY
			Wear.day(w, defs)
		lost.append([start_l - sum_at.call(lived), start_e - sum_at.call(empty)])
	var first10: Array = [float(lost[9][0]), float(lost[9][1])]
	var late: Array = [float(lost[119][0] - lost[89][0]), float(lost[119][1] - lost[89][1])]
	if first10[0] <= 0.0 or late[0] <= 0.0:
		return "the lived-in village didn't wear (%s, %s)" % [first10, late]
	if first10[1] > 1.6 * first10[0]:
		return "the first ten empty days wore %d against %d lived in: a cliff, not a ramp" % [first10[1], first10[0]]
	if late[1] < 3.0 * late[0]:
		return "a season after a year empty wore %d against %d lived in: should be several times faster" % [late[1], late[0]]
	var pe = empty.entities.get(int(empty.place_ids[place]))
	if pe == null or not pe.ai.has("empty_since"):
		return "the place doesn't remember since when it is empty"
	return ""


# --- path_edges ----------------------------------------------------------------------------------

## A village's way to a building out on the grass, off on the diagonal: each tile of its network
## meets the next by an edge, so no two laid tiles touch at a corner only.
func village_paths_join_edge_on() -> String:
	var Paths = load("res://sim/systems/paths.gd")
	var w := _world()
	var home := "homestead"
	var area: Rect2i = Places.area(w, home)
	var placed := 0
	for corner in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var base := Vector2i(area.end.x + 4 if corner.x > 0 else area.position.x - 6, area.end.y + 4 if corner.y > 0 else area.position.y - 6)
		for r in 6:
			var at: Vector2i = base + corner * r
			if Building.placement_problem(w, defs, "drying_rack", at) == "":
				w.add_structure(defs, "drying_rack", at, 0.0)
				placed += 1
				break
	if placed < 2:
		return "only %d buildings set out on the diagonals" % placed
	w.index_structures(defs)
	var net: Array = Paths.network(w, defs, home)
	if net.is_empty():
		return "no path network"
	var on := {}
	for p in net:
		on[p] = true
	var c: Dictionary = Paths.cfg(defs)
	var cost: float = float(defs.get_def("paths", String(c.chore)).move_cost)
	var joins := func(q: Vector2i) -> bool:   # a tile a path meets edge on: laid, as quick already, or a building
		return on.has(q) or w.structure_at(q) != null or Paths.ground_cost(w, q) <= cost or Paths.at(w, q) != ""
	var bad := []
	for p: Vector2i in net:
		for d in [Vector2i(1, 1), Vector2i(1, -1)]:
			var q: Vector2i = p + d
			if on.has(q) and not joins.call(Vector2i(p.x, q.y)) and not joins.call(Vector2i(q.x, p.y)):
				bad.append([p, q])
	if not bad.is_empty():
		return "%d of %d network tiles meet the next only at a corner, e.g. %s" % [bad.size(), net.size(), bad[0]]
	return ""


# --- longship_plan -------------------------------------------------------------------------------

## The longship is a plan: refused to someone who doesn't know it, built by someone who does; worked
## out beside a standing one; a written plan of it found only in a ruin by the water, and a market
## town's trader carries one. An older world: whoever has one at home keeps the plan, once.
func the_longship_is_learned() -> String:
	var Plans = load("res://sim/systems/plans.gd")
	var w := _world()
	var pc = w.pc_entity()
	pc.skills["construction"] = 10.0
	if not Plans.needs_plan(defs, "longship"):
		return "the longship has no plan"
	if Plans.place_refusal(defs, pc, "longship") == "":
		return "someone who doesn't know the plan may lay a longship"
	pc.ai["plans"] = Plans.known(pc) + ["longship"]
	if Plans.place_refusal(defs, pc, "longship") != "":
		return "knowing the plan, still refused: %s" % Plans.place_refusal(defs, pc, "longship")
	if Plans.needs_plan(defs, "coracle"):
		return "the coracle wants a plan too"
	# the written plan, and where it is had
	var item := ""
	for id in defs.listed("items"):
		if String(defs.get_def("items", id).get("teaches_plan", "")) == "longship":
			item = id
	if item == "":
		return "no written plan teaches the longship"
	var sold := false
	for k in defs.config.far.kinds:
		for m in defs.config.far.kinds[k].get("makes", []):
			if String(m.item) == item:
				sold = true
	if not sold:
		return "no far trader carries the longship's plan"
	# found: never in a dry ruin, sometimes in one by the water
	var reader = w.pc_entity()
	var all := []
	for id in defs.listed("items"):
		var t := String(defs.get_def("items", id).get("teaches_plan", ""))
		if t != "" and t != "longship":
			all.append(t)
	reader.ai["plans"] = all   # (every other plan known: the longship's is the one left to find)
	var dry_any := false
	var wet_any := false
	for i in 20:
		reader.inventory.clear()
		Plans.find(w, defs, reader, false)
		if String(Plans.found_key).find("longship") >= 0:
			dry_any = true
		reader.inventory.clear()
		Plans.find(w, defs, reader, true)
		if String(Plans.found_key).find("longship") >= 0:
			wet_any = true
	if dry_any:
		return "a ruin away from the water gave the longship's plan"
	if not wet_any:
		return "a ruin by the water never gave the longship's plan (with every other plan known)"
	# studied beside a standing one (a band's, run up on a bank)
	var w2 := _world()
	var st_pc = w2.pc_entity()
	var bank := Vector2i(-1, -1)
	for r in range(1, 120):
		for dy in range(-r, r + 1):
			for dx in [-r, r]:
				var p: Vector2i = st_pc.pos + Vector2i(dx, dy)
				if w2.map.in_bounds(p) and w2.map.has_tag(p, "water") and not w2.map.walkable(p) and w2.structure_at(p) == null:
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						if w2.map.walkable(p + d) and w2.structure_at(p + d) == null:
							bank = p
							st_pc.pos = p + d
							break
				if bank.x >= 0:
					break
			if bank.x >= 0:
				break
		if bank.x >= 0:
			break
	if bank.x < 0:
		return "no water near the start"
	w2.add_structure(defs, "longship", bank)
	w2.index_structures(defs)
	var studies: Array = Plans.study_options_beside(w2, defs, st_pc)
	if not studies.any(func(o): return String(o[1]) == "longship"):
		return "beside a standing longship, its plan can't be studied (%s)" % [studies.map(func(o): return o[1])]
	# an older world: one at home keeps the plan, once
	var w3 := _world()
	var hid := Places.home_id(w3, w3.pc_entity())
	var harea: Rect2i = Places.area(w3, hid)
	var other := ""
	for p in w3.map.places:
		if String(p.id) != hid and not Places.members(w3, String(p.id)).is_empty():
			other = String(p.id)
			break
	var stamp = w3.entities.get(w3.homestead)
	var gated: Array = stamp.ai.get("plans_gated", []).duplicate()
	if not "longship" in gated:
		return "a new world isn't stamped for the longship (%s)" % [gated]
	gated.erase("longship")
	stamp.ai["plans_gated"] = gated
	var at := Vector2i(-1, -1)
	for y in range(harea.position.y, harea.end.y):
		for x in range(harea.position.x, harea.end.x):
			if at.x < 0 and w3.map.walkable(Vector2i(x, y)) and w3.structure_at(Vector2i(x, y)) == null:
				at = Vector2i(x, y)
	w3.add_structure(defs, "longship", at, 0.0, false)   # (where it lies doesn't matter to the stamp: at home)
	w3.index_structures(defs)
	for o in w3.living_people():
		o.ai["plans"] = Plans.known(o).filter(func(t): return t != "longship")
	Plans.keep_gated(w3, defs)
	for o in Places.members(w3, hid):
		if not Plans.knows(o, "longship"):
			return "%s has a longship at home and lost its plan" % o.name
	if other != "":
		for o in Places.members(w3, other):
			if Plans.knows(o, "longship"):
				return "%s of %s, with no longship, was given its plan" % [o.name, other]
	if not "longship" in stamp.ai.get("plans_gated", []):
		return "the older world wasn't stamped"
	var someone = Places.members(w3, hid)[0]
	someone.ai["plans"] = Plans.known(someone).filter(func(t): return t != "longship")
	Plans.keep_gated(w3, defs)
	if Plans.knows(someone, "longship"):
		return "stamped, yet the plan was given again"
	return ""
