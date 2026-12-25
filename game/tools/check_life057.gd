extends SceneTree
## 0.57: fights, villagers, food and the screen (the player's notes on 0.56.0, day 138 of their world).
## The simulation half, each scenario failing without its fix where that can be shown:
##  - a fight nobody landed a blow in (wolves that came at Tamsin and were shot) is written down;
##    the player's own two from their world, once, on load;
##  - a shield counts only beside a one-handed weapon or a bolt (and never with the axe or a bow);
##  - nobody eats raw meat (the player, a villager, the day step, a band at its camp); raw fish is
##    eaten; what won't dry is cooked at a lit hearth, the ledger exact;
##  - barley the hens will eat is counted once: the herd's, not the people's too;
##  - writing burns in a lit fire (gone, the ledger told), nothing else does;
##  - "Ask what's new (n you haven't heard)" counts what asking brings, a full head included;
##  - "a band camped" points at the band's camp, not the place's middle;
##  - a round of work follows the pace it's done at (a search set long while frozen ends when warm);
##  - a villager's craft is made at the workshop at home.
## tests/test_life057.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_life057.gd [-- --playtest /abs/world4.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Store := preload("res://sim/save/store.gd")
const Fights := preload("res://sim/systems/fights.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Places := preload("res://sim/systems/places.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const News := preload("res://sim/systems/news.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Clock := preload("res://sim/core/clock.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const PLAYTEST := "user://playtest/world4.json"

var defs: Defs
var playtest := PLAYTEST


func _initialize() -> void:
	var args := Args.parse()
	playtest = String(args.get("playtest", PLAYTEST))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := String(args.get("only", ""))
	for name in ["a_fight_with_no_blow_landed_is_written", "a_hunt_is_still_no_fight", "playtest_two_wolves",
			"a_shield_only_in_a_free_hand", "raw_meat_isnt_eaten", "raw_meat_is_cooked_at_home", "a_band_cooks_at_its_camp",
			"barley_is_counted_once", "writing_burns", "whats_new_counts_what_asking_brings", "a_band_camped_points_at_its_camp", "playtest_band_is_gone",
			"a_round_follows_the_pace", "crafts_are_made_at_the_workshop"]:
		if only != "" and name != only:
			continue
		var t := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A new world with its people, checked.
func _world(sd := 57) -> World:
	var w := World.new()
	w.found(defs, sd, "2026-11-27T00:00:00Z", true)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _fights(w: World) -> Array:
	return w.events.filter(func(ev): return ev.kind == "fight")


func _problems(w: World) -> String:
	var p: PackedStringArray = Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: " + "; ".join(p.slice(0, 3))


# --- fights ---------------------------------------------------------------------------------

## Two wolves come at a villager, who shoots one dead as it comes and the other as it runs; no
## wolf lands a blow (Tamsin's day 114). Written down as a fight, in the history (she's the
## player's household's).
func a_fight_with_no_blow_landed_is_written() -> String:
	var w := Duel.world(defs, 3)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Tamsin", at, ["longbow"], "defensive", "ranged")
	var a = Animals.spawn_at(w, defs, "wolf", at + Vector2i(5, 0))
	var b = Animals.spawn_at(w, defs, "wolf", at + Vector2i(6, 1))
	w.record("engaged", [a.id, v.id], {"target": v.id, "animal": "wolf", "victim_animal": ""})
	w.record("engaged", [b.id, v.id], {"target": v.id, "animal": "wolf", "victim_animal": ""})
	w.time += 10
	w.record("attacked", [v.id, a.id], {"target": a.id, "damage": 0, "missed": true, "method": "ranged", "item": "longbow"})
	w.time += 20
	w.record("attacked", [v.id, a.id], {"target": a.id, "damage": 9, "method": "ranged", "item": "longbow"})
	w.record("killed", [v.id, a.id], {"victim": a.id, "animal": "wolf"})
	w.time += 10
	w.record("morale_broke", [b.id], {"animal": "wolf"})
	w.record("fled", [b.id], {"animal": "wolf"})
	w.time += 20
	w.record("attacked", [v.id, b.id], {"target": b.id, "damage": 9, "method": "ranged", "item": "longbow"})
	w.record("killed", [v.id, b.id], {"victim": b.id, "animal": "wolf"})
	for e in [v, a, b]:
		e.combat = {}
	Fights.ended(w, v)
	var f := _fights(w)
	if f.size() != 1:
		return "%d fights written (want 1): two wolves came at her and never struck" % f.size()
	var d: Dictionary = f[0].data
	if d.beasts.size() != 2 or not d.names.has(str(v.id)):
		return "the record has %s and %s" % [d.names, d.beasts]
	Fights.ended(w, v)
	return "" if _fights(w).size() == 1 else "written twice"


## A deer shot that never came at anyone is still a hunt, not a fight.
func a_hunt_is_still_no_fight() -> String:
	var w := Duel.world(defs, 4)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var v = Duel.person(w, defs, "Hale", at, ["longbow"], "defensive", "ranged")
	var deer = Animals.spawn_at(w, defs, "deer", at + Vector2i(5, 0))
	w.record("engaged", [v.id, deer.id], {"target": deer.id, "animal": "", "victim_animal": "deer"})
	w.time += 20
	w.record("attacked", [v.id, deer.id], {"target": deer.id, "damage": 9, "method": "ranged", "item": "longbow"})
	w.record("killed", [v.id, deer.id], {"victim": deer.id, "animal": "deer"})
	v.combat = {}
	deer.combat = {}
	Fights.ended(w, v)
	return "" if _fights(w).is_empty() else "a hunt was written down as a fight"


## The player's world: the wolves of day 108 (four, at Bree; two wounded, two fled) and day 114 (two,
## at Tamsin, never a blow on her) are in Fights after loading, and the recovery is once only.
func playtest_two_wolves() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (the player's world isn't on this machine: skipped)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	var wolf_fights := []
	for ev in w.events:
		if ev.kind == "fight" and not ev.data.get("beasts", {}).is_empty() and String(ev.data.beasts.values()[0]) == "wolf" and int(ev.t) / Clock.DAY >= 100:
			wolf_fights.append(ev)
	var days := wolf_fights.map(func(ev): return int(ev.t) / Clock.DAY)
	if not 108 in days or not 114 in days:
		return "the history's wolf fights since day 100 are on days %s (want 108 and 114)" % [days]
	for ev in wolf_fights:
		print("  day %d: %s" % [int(ev.t) / Clock.DAY, ev.data.lines.map(func(l): return l[0])])
	var n := _fights(w).size()
	Fights.recover(w)
	if _fights(w).size() != n:
		return "a second recovery wrote them again"
	for list in [w.events, w.homestead_history]:
		for i in list.size():
			if list[i].kind != "fight" or not list[i] in wolf_fights and list != w.events:
				continue
			if (i > 0 and int(list[i - 1].t) > int(list[i].t)) or (i + 1 < list.size() and int(list[i + 1].t) < int(list[i].t)):
				return "a fight written afterwards isn't in its place in time (%d)" % i
	return ""


# --- the shield -------------------------------------------------------------------------------

## A two-handed axe or a bow leaves no hand for the shield: it gives nothing, and the gear
## sheet's test (Arms.shield_held) says so; beside a spear, or casting a bolt, it counts.
func a_shield_only_in_a_free_hand() -> String:
	var w := Duel.world(defs, 5)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var axe = Duel.person(w, defs, "Axe", at, ["axe", "shield"], "aggressive", "melee")
	var bow = Duel.person(w, defs, "Bow", at + Vector2i(0, 2), ["longbow", "shield"], "aggressive", "ranged")
	var spear = Duel.person(w, defs, "Spear", at + Vector2i(0, 4), ["spear", "shield"], "defensive", "melee")
	var bare = Duel.person(w, defs, "Bare", at + Vector2i(0, 6), ["axe"], "aggressive", "melee")
	var blk := int(defs.get_def("items", "shield").block)
	if Combat.armour_of(defs, axe, w) != Combat.armour_of(defs, bare, w):
		return "with a two-handed axe the shield still counted: armour %d against %d bare" % [Combat.armour_of(defs, axe, w), Combat.armour_of(defs, bare, w)]
	if not Arms.shield_held(defs, axe, "melee").is_empty() or not Arms.shield_held(defs, bow, "ranged").is_empty():
		return "the shield is held beside the axe or the bow"
	if Arms.armour(defs, bow, "ranged") != Arms.armour(defs, bare, "ranged"):
		return "with a longbow the shield still counted"
	if Arms.armour(defs, spear, "melee") != mini(Arms.ARMOUR_MAX, Arms.armour(defs, bare, "melee") + blk) or Arms.shield_held(defs, spear, "melee").is_empty():
		return "beside a spear the shield didn't count"
	if Arms.shield_held(defs, axe, "magic").is_empty():
		return "a bolt is thrown with one hand: the shield counts then"
	print("  axe %d, bow %d, spear %d, bare %d (block %d)" % [Combat.armour_of(defs, axe, w), Arms.armour(defs, bow, "ranged"), Arms.armour(defs, spear, "melee"), Combat.armour_of(defs, bare, w), blk])
	return ""


# --- food -----------------------------------------------------------------------------------

var _w: World

func _hungry(e) -> void:
	e.needs["food"] = 30.0
	for st in e.inventory:
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			_w.ledger_change(String(st.item), -int(st.qty))
	e.inventory = e.inventory.filter(func(s): return float(defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0)) <= 0.0)


## The player with raw meat only can't eat it (and is told why); with fish too, eats the fish;
## a villager the same through the very command; the day step's food value of raw meat is
## nothing, and Places' order passes it by.
func raw_meat_isnt_eaten() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_w = w
	pc.pos = Duel.wild_tile(w, pc.pos)   # no store beside them
	_hungry(pc)
	Inventory.add(pc.inventory, "raw_meat", 4)
	w.ledger_change("raw_meat", 4)
	var why := Commands.apply(w, defs, {"type": "satisfy", "need": "food"})
	if why == "" or Inventory.count(pc.inventory, "raw_meat") != 4:
		return "the player ate raw meat (%s)" % why
	if not "cooked" in why:
		return "the refusal doesn't say to cook it: %s" % why
	Inventory.add(pc.inventory, "raw_fish", 2)
	w.ledger_change("raw_fish", 2)
	why = Commands.apply(w, defs, {"type": "satisfy", "need": "food"})
	if why != "" or Inventory.count(pc.inventory, "raw_fish") == 2 or Inventory.count(pc.inventory, "raw_meat") != 4:
		return "with fish too: %s, fish %d, meat %d" % [why, Inventory.count(pc.inventory, "raw_fish"), Inventory.count(pc.inventory, "raw_meat")]
	var hale = _who(w, "Hale")
	hale.pos = Duel.wild_tile(w, hale.pos)
	_hungry(hale)
	Inventory.add(hale.inventory, "raw_meat", 4)
	w.ledger_change("raw_meat", 4)
	if Commands.apply(w, defs, {"type": "satisfy", "need": "food", "who": hale.id, "ai": true}) == "" or Inventory.count(hale.inventory, "raw_meat") != 4:
		return "a villager ate raw meat"
	if Places.food_value(defs, "raw_meat", "nutrition") != 0.0 or Places.food_value(defs, "raw_fish", "nutrition") <= 0.0:
		return "food values: meat %s, fish %s" % [Places.food_value(defs, "raw_meat", "nutrition"), Places.food_value(defs, "raw_fish", "nutrition")]
	if not Places.eat_key(defs, {"item": "raw_meat", "qty": 3}, "nutrition").is_empty():
		return "Places.eat_key would eat raw meat first"
	if float(Chronicle._eat_info(defs, "raw_meat", "nutrition")[1]) != 0.0:
		return "the day step eats raw meat"
	return _problems(w)


## At home with raw meat in the store, no rack (or none this season) and a lit hearth: the job
## is to cook it there, and doing it turns the meat into cooked meat, the ledger exact.
func raw_meat_is_cooked_at_home() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var home: Rect2i = Places.home_area(w, hale)
	w.structures = w.structures.filter(func(s): return not "drying" in defs.get_def("structures", s.type).get("station_tags", []) and not "smoking" in defs.get_def("structures", s.type).get("station_tags", []))
	w.index_structures(defs)
	var store = Places.store(w, defs, hale, home)
	if store == null:
		return "no home store"
	var lit := false
	for s in Places.in_area(w, home):
		if defs.get_def("structures", s.type).has("burns"):
			s["fuel"] = 10.0
			lit = true
	if not lit:
		return "no hearth at home"
	Inventory.add(store.storage, "raw_meat", 6)
	w.ledger_change("raw_meat", 6)
	var j := Preserve.job(w, defs, hale, home, store)
	if j.is_empty() or String(j.pid) != "cook_meat":
		return "the job at home is %s, not cooking the meat" % [j]
	var done := Preserve.dry(w, defs, hale, store, j, 6)   # 0.72.1: one at a time
	var cooked := Inventory.count(store.storage, "cooked_meat") + Inventory.count(hale.inventory, "cooked_meat")
	if done != 6 or Inventory.count(store.storage, "raw_meat") + Inventory.count(hale.inventory, "raw_meat") != 0 or cooked < 4:
		return "cooked %d rounds: %d raw left, %d cooked" % [done, Inventory.count(store.storage, "raw_meat"), cooked]
	return _problems(w)


## A band's day at its camp with a lit fire: the raw meat in a member's pack is cooked, then eaten.
func a_band_cooks_at_its_camp() -> String:
	var w := Duel.world(defs, 6)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var e = Duel.person(w, defs, "Rook", at, [], "aggressive", "melee")
	e.needs["food"] = 20.0
	Inventory.add(e.inventory, "raw_meat", 4)
	w.ledger_change("raw_meat", 4)
	var fire := w.add_structure(defs, "campfire", at + Vector2i(1, 0), 10.0)
	Groups._person_day(w, defs, e, Rect2i(at - Vector2i(2, 2), Vector2i(5, 5)), fire)
	if Inventory.count(e.inventory, "raw_meat") != 0:
		return "%d raw meat left after a day at a lit camp" % Inventory.count(e.inventory, "raw_meat")
	var e2 = Duel.person(w, defs, "Wren", at + Vector2i(0, 3), [], "aggressive", "melee")
	e2.needs["food"] = 20.0
	Inventory.add(e2.inventory, "raw_meat", 4)
	w.ledger_change("raw_meat", 4)
	Groups._person_day(w, defs, e2, Rect2i(), null)
	if Inventory.count(e2.inventory, "raw_meat") != 4:
		return "a wanderer with no fire ate raw meat"
	return _problems(w)


## Barley in the stores and hens that eat it: what the herd's want takes is the herd's, the rest
## the people's; the two figures add up to what is there, not more.
func barley_is_counted_once() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var area := Places.area(w, home)
	for s in Places.stores(w, defs, area):
		for st in s.storage:
			w.ledger_change(String(st.item), -int(st.qty))
		s.storage = []
	var store = Places.stores(w, defs, area)[0]
	Inventory.add(store.storage, "barley", 60)
	w.ledger_change("barley", 60)
	for a in Livestock.owned(w, home).duplicate():
		w.entities.erase(a.id)
	for i in 4:
		Livestock.keep(w, defs, "hen", home, area.get_center() + Vector2i(i, 0))
	var pools: Array = Livestock.feed_pools(w, defs, home).pools
	var hens: Array = pools.filter(func(p): return "hen" in p.kinds)
	if hens.is_empty():
		return "no hens' pool"
	var p: Dictionary = hens[0]
	var claim := int(p.get("claim", {}).get("barley", 0))
	var per: float = float(defs.get_def("items", "barley").properties.nutrition)
	var all_food := Places.food_at(w, defs, area)
	var people: float = float(Places.food_days(w, defs, home, 1.0, true).food)
	print("  60 barley: the hens' want %d rounds, claim %d, have %d; the people's %.0f of %.0f" % [int(p.want), claim, int(p.have), people, all_food])
	if claim <= 0 or claim > 60 or claim > int(p.want) * 1:
		return "the hens' claim is %d (want %d)" % [claim, int(p.want)]
	if absf(people + claim * per - all_food) > 0.01:
		return "the people's %.1f and the herd's %.1f don't add up to the %.1f there" % [people, claim * per, all_food]
	if int(p.have) > claim:
		return "the herd's figure counts %d rounds of barley, its share is %d" % [int(p.have), claim]
	return ""


# --- burning writing ------------------------------------------------------------------------

func writing_burns() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.pos = Duel.wild_tile(w, pc.pos)
	Inventory.add(pc.inventory, "written_plan_well", 2)
	w.ledger_change("written_plan_well", 2)
	Inventory.add(pc.inventory, "poisoners_notes", 1)
	w.ledger_change("poisoners_notes", 1)
	if Commands.apply(w, defs, {"type": "burn", "item": "written_plan_well", "qty": 2}) == "":
		return "burned with no fire beside"
	var fire := w.add_structure(defs, "campfire", pc.pos + Vector2i(1, 0), 0.0)
	if Commands.apply(w, defs, {"type": "burn", "item": "written_plan_well", "qty": 2}) == "":
		return "burned in a fire that isn't lit"
	fire["fuel"] = 5.0
	w.index_structures(defs)
	var why := Commands.apply(w, defs, {"type": "burn", "item": "written_plan_well", "qty": 2})
	if why != "" or Inventory.count(pc.inventory, "written_plan_well") != 0:
		return "the plans didn't burn: %s" % why
	why = Commands.apply(w, defs, {"type": "burn", "item": "poisoners_notes", "qty": 1})
	if why != "" or Inventory.count(pc.inventory, "poisoners_notes") != 0:
		return "the notes didn't burn: %s" % why
	Inventory.add(pc.inventory, "firewood", 1)
	w.ledger_change("firewood", 1)
	if Commands.apply(w, defs, {"type": "burn", "item": "firewood", "qty": 1}) == "":
		return "burn took firewood (that's fuel: feed_fire)"
	if w.events.filter(func(ev): return ev.kind == "burned").size() != 2:
		return "not two burnings recorded"
	return _problems(w)


# --- news -----------------------------------------------------------------------------------

func _piece(w: World, k: String, p: String, t: int, s := "") -> Dictionary:
	return {"k": k, "p": p, "t": t, "s": s, "a": -1}


## Yara's head full of 24 pieces fresher than Tamsin's two: the count on the button and what
## asking brings agree (none). And with 14 of Yara's gone stale, both are two.
func whats_new_counts_what_asking_brings() -> String:
	for stale in [false, true]:
		var w := _world()
		var pc = w.pc_entity()
		var tamsin = _who(w, "Tamsin")
		Lazy_social(w, tamsin, pc)
		pc.ai["news"] = []
		tamsin.ai["news"] = []
		var day := Clock.DAY
		w.time += 40 * day
		# The player's: 24 pieces. Long-kept "ways" (fresh for long); with `stale`, 14 of them are
		# short-lived "trader" pieces gone stale but newer than Tamsin's.
		for i in 24:
			var it: Dictionary
			if stale and i < 14:
				it = _piece(w, "trader", "far:1", w.time - (int(News.KEEP_DAYS.get("trader", 7)) + 1) * day + i * 60, "T%d" % i)
			else:
				it = _piece(w, "ways", "eastmere", w.time - day - i * 60, "w%d" % i)
			News.learn(w, pc, it, -1)
		# Tamsin's: two older than all of the player's fresh pieces, still fresh.
		for i in 2:
			News.learn(w, tamsin, _piece(w, "ways", "brackenford", w.time - 3 * day - i * 60, "b%d" % i), -1)
		var counted := News.untold(w, tamsin, pc).size()
		var told := News.ask(w, defs, pc, tamsin)
		var want := 2 if stale else 0
		print("  %s: the button says %d, asking told %d" % ["14 stale" if stale else "all fresh", counted, told])
		if counted != told:
			return "the button says %d you haven't heard, asking told %d" % [counted, told]
		if told != want:
			return "asking told %d (want %d: %s)" % [told, want, "stale pieces make room" if stale else "a full head of fresher news keeps them out"]
	return ""


func Lazy_social(w: World, a, b) -> void:
	var Social = load("res://sim/systems/social.gd")
	Social.shift(w, a.id, b.id, 60.0 - Social.opinion(w, a.id, b.id))   # (a thinks well of b: tells all)


# --- the threat case ------------------------------------------------------------------------

## A band camped 25 tiles off a village: its Need case stands at the camp, so the heading's
## tiles and way point there, and its words say where it is from the village.
func a_band_camped_points_at_its_camp() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var area := Places.area(w, home)
	var camp_at := Vector2i(-1, -1)
	for r in range(18, 40):
		var p := area.get_center() + Vector2i(r + area.size.x / 2, 0)
		if w.map.in_bounds(p) and w.map.walkable(p):
			camp_at = p
			break
	if camp_at.x < 0:
		return "no ground for a camp"
	var g = Groups._new_group(w, defs, "band", "the Test band", camp_at)
	var cases := Sight.place_cases(w, defs, home, Sight._members(w, home))
	var threat: Array = cases.filter(func(c): return String(c.k) == "threat")
	if threat.is_empty():
		return "no threat case for a band %d tiles off" % (camp_at.x - area.get_center().x)
	var at: Vector2i = Sight._case_pos(w, threat[0])
	var camp: Rect2i = Places.camp_rect(g)
	if not camp.grow(1).has_point(at):
		return "the case stands at %s, the camp is %s (the place's middle %s)" % [at, camp, area.get_center()]
	var line: String = load("res://view/sight_text.gd").what(w, defs, threat[0])
	print("  " + line)
	if not "tiles" in line:
		return "the words don't say where: " + line
	g.alive = false   # disbanded (killed to a man): its camp is no threat
	if not Sight.place_cases(w, defs, home, Sight._members(w, home)).filter(func(c): return String(c.k) == "threat").is_empty():
		return "a band that is gone is still camped near"
	return ""


## The player's world: the Greyfell band died to a man on day 105, its group gone (not alive) but its
## camp still on it. Talk > Need said "a band camped near" a month after, pointing at the hearth.
func playtest_band_is_gone() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (the player's world isn't on this machine: skipped)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	var pc = w.pc_entity()
	for c in Sight.cases(w, defs, pc):
		if String(c.k) == "threat":
			return "still \"%s\" at %d,%d" % [load("res://view/sight_text.gd").what(w, defs, c), int(c.x), int(c.y)]
	return ""


# --- work's pace ----------------------------------------------------------------------------

## A long round begun spent (exhausted, starving: half pace or worse) and finished rested: it
## takes about what is left at the new pace, not the length worked out at the start.
func a_round_follows_the_pace() -> String:
	var w := Duel.world(defs, 8)
	var at := Duel.wild_tile(w, w.pc_entity().pos)
	var e = w.pc_entity()   # (the player: no AI to take them off it)
	e.ai["recipes"] = ["make_handcart"]   # 0.68: known (systems/knowledge.gd): this checks the pace
	e.pos = at
	var pid := "make_handcart"
	e.skills["crafting"] = 10.0
	for d in defs.get_def("processes", pid).inputs:
		Inventory.add(e.inventory, String(d.item), int(d.qty))
		w.ledger_change(String(d.item), int(d.qty))
	var full := Work.labour_seconds(defs, e, pid, w)
	e.needs["rest"] = 5.0
	e.needs["food"] = 5.0
	var slow := Work.labour_seconds(defs, e, pid, w)
	if slow < full * 3 / 2:
		return "the spent pace isn't slow enough to tell (%d against %d)" % [slow, full]
	if Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false}) != "":
		return "couldn't start: " + Work.check(w, defs, e, pid).why
	var t0 := w.time
	for i in 10:
		Sim.run(w, defs, 60)
		e.needs["rest"] = 5.0
		e.needs["food"] = 5.0
	for i in 600:
		for n in defs.ids("needs"):
			e.needs[n] = 100.0
		if e.action == null:
			break
		Sim.run(w, defs, 60)
	var took := w.time - t0
	var bound := 600 + full + 600 + 120   # (Work.RECHECK: the length looked at again every 600 s of work)
	print("  %d s at full pace, %d spent; took %d s (bound %d)" % [full, slow, took, bound])
	if e.action != null:
		return "still at it after %d s" % took
	if w.events.filter(func(ev): return ev.kind == "made" and String(ev.data.get("process", "")) == pid).is_empty():
		return "the work stopped without the handcart made: %s" % [w.events.filter(func(ev): return ev.kind == "work_stopped").map(func(ev): return ev.data)]
	if took < full - 600:
		return "took %d s: less than what was left at full pace (%d)" % [took, full]
	if took > bound:
		return "took %d s: the length worked out while spent (%d) held after they were rested (%d at full pace)" % [took, slow, full]
	return _problems(w)


# --- the workshop ---------------------------------------------------------------------------

## A villager at home with a craft to make, beside the store, and a workshop across the yard:
## they go to the workshop first; beside it, they make it there.
func crafts_are_made_at_the_workshop() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var home: Rect2i = Places.home_area(w, hale)
	var spot := Vector2i(-1, -1)
	for y in range(home.position.y, home.end.y - 1):
		for x in range(home.position.x, home.end.x - 1):
			var ok := true
			for dy in 2:
				for dx in 2:
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok and spot.x < 0:
				spot = Vector2i(x, y)
	if spot.x < 0:
		return "no room at home for a workshop"
	var ws := w.add_structure(defs, "workshop", spot)
	var store = Places.store(w, defs, hale, home)
	hale.pos = Places.beside(w, defs, store, hale.pos)
	hale.action = null
	if Buildings_beside(w, hale) > 0.0:
		return "the test's store is beside the workshop already"
	if not AI.to_workshop(w, defs, hale, "make_club"):
		return "they didn't set off for the workshop"
	if hale.action == null or String(hale.action.type) != "walk" or hale.action.path.is_empty():
		return "no walk: %s" % [hale.action]
	var end: Array = hale.action.path[-1]
	hale.pos = Vector2i(int(end[0]), int(end[1]))
	hale.action = null
	if Buildings_beside(w, hale) <= 0.0:
		return "the walk ends at %s, not beside the workshop at %s" % [hale.pos, ws.pos]
	if AI.to_workshop(w, defs, hale, "make_club"):
		return "beside it, they set off again"
	if AI.to_workshop(w, defs, hale, "make_spear"):
		return "a craft with a station of its own (a fire) went to the workshop"
	return _problems(w)


func Buildings_beside(w: World, e) -> float:
	return load("res://sim/systems/buildings.gd").beside(w, defs, e, "craft_pace", "crafting")
