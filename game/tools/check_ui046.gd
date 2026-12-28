extends SceneTree
## 0.46 screens and names (the player's notes on his day-6132 world, a century skipped):
##   1. names: the living each their own name, once, on load (the player keeps theirs; the
##      map's cast keep theirs; else the eldest), new names from the person's people, by id,
##      the story kept coherent; and names drawn since stay unique (orc households, bands);
##   2. a dead field has its own work, "Clear the dead crop", on the Do sheet, and villagers
##      clear dead fields (bubble, day step, the chore asked for);
##   3. the Talk sheet's regard is a bar from dislike to warmth with no number on it (the
##      number in the card a tap opens), and no "know them better" words;
##   4. the workshop and the smokehouse have chimneys whose smoke rises (map_fx) while their
##      place is lived in, and huts' smoke leaves their drawn chimney;
##   5. anyone settled in a village can give work toward what their household wants (it was
##      only the map's employer, dead a century in the player's world);
##   6. the main menu has no "Lately", says the world in one line, and fits a 411x888 screen
##      with or without a (short) export message.
## tests/test_ui046.py runs it:
##   godot --headless --path game --script res://tools/check_ui046.gd -- --world-dir /abs/dir [--exports /abs/dir]
## With --exports (a folder holding the player's foreverhome-2026-11-19-day6132.json), each item is
## also played out from their world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Names := preload("res://sim/systems/names.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Kin := preload("res://sim/systems/kin.gd")
const Places := preload("res://sim/systems/places.gd")
const Farming := preload("res://sim/systems/farming.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Work := preload("res://sim/systems/work.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Moving := preload("res://sim/systems/moving.gd")
const TileArt := preload("res://view/tile_art.gd")
const Sheet := preload("res://view/sheet.gd")
const Args := preload("res://tools/args.gd")

const EXPORT := "foreverhome-2026-11-19-day6132.json"

var defs: Defs
var exports := ""
var failed := 0
var m = null
var n := 0
var step := "start"
var wait_until := 0


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	exports = String(Args.parse().get("exports", ""))
	for name in [
			# 1. names
			"the_living_get_their_own_names", "the_player_and_the_cast_keep_theirs", "a_renamed_life_reads_as_one_story",
			"renaming_is_once_and_draws_nothing", "renaming_is_the_same_every_load", "names_drawn_now_stay_unique",
			# 2. a dead field
			"a_dead_field_has_its_own_work", "clearing_is_only_offered_beside_a_dead_crop", "villagers_clear_a_dead_field",
			# 4. chimneys
			"chimneys_are_drawn_where_the_smoke_leaves",
			# 5. work
			"a_villager_gives_work_to_a_stranger", "no_work_from_your_own_household", "the_map_employer_is_as_before"]:
		_report(name, call(name))
	if exports != "":
		for name in ["export_names", "export_dead_fields", "export_work"]:
			_report(name, call(name))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _report(name: String, msg: String) -> void:
	print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
	if msg != "":
		failed += 1


func finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}   # no passer-by
	return w


func _who(w, name: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.name == name:
			return e
	return null


func _export():
	var r := Store.read_world_file(exports.path_join(EXPORT), defs)
	if r.world == null:
		return null
	r.world._defs = defs
	return r.world


## Living and unborn names held more than once (by Names.ident), {} if none.
func _dups(w) -> Dictionary:
	var c := {}
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive:
			var k := Names.ident(e.name)
			c[k] = int(c.get(k, 0)) + 1
	for p in w.pending:
		var k := Names.ident(String(p.name))
		c[k] = int(c.get(k, 0)) + 1
	var out := {}
	for k in c:
		if int(c[k]) > 1:
			out[k] = c[k]
	return out


# --- 1. names ---------------------------------------------------------------------------------

## A fresh world given the duplicates a century made in the player's: a second Wren (older than
## the player), a second Hale older than the map's Hale, three Krulls at Eastmere (one with a
## birth in the log and news about him), a Krull still growing up away, and Wyn/Wynn. The flag
## is cleared, as an older world's is.
func _crowded(p_seed := 7) -> World:
	var w := _world(p_seed)
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var year := Clock.year_seconds(defs.config.calendar)
	Chronicle._new_adult(w, defs, "Wren", w.time - 40 * year, "homestead")
	Chronicle._new_adult(w, defs, "Hale", w.time - 70 * year, "brackenford")
	var k1 = Chronicle._new_adult(w, defs, "Krull", w.time - 30 * year, "eastmere", "orc")
	var k2 = Chronicle._new_adult(w, defs, "Krull", w.time - 25 * year, "eastmere", "orc")
	var k3 = Chronicle._new_adult(w, defs, "Krull", w.time - 20 * year, "eastmere", "orc")
	w.record("born", [hale.id, tamsin.id], {"name": "Krull", "place": "eastmere"}, true)
	w.events[-1].t = k2.born   # k2's birth, as Fellowship.bear records one (0.82: Eastmere's births aren't the homestead's history)
	Chronicle._new_adult(w, defs, "Wyn", w.time - 22 * year, "brackenford")
	Chronicle._new_adult(w, defs, "Wynn", w.time - 21 * year, "eastmere")
	w.pending.append({"name": "Krull", "born": w.time - 3 * year, "parents": [k1.id, k3.id], "home": "eastmere", "arrive": w.time + 15 * year, "people": "orc"})
	w.record("born", [k1.id, k3.id], {"name": "Krull", "place": "eastmere"}, true)
	w.events[-1].t = w.time - 3 * year
	k1.ai["news"] = [{"k": "fell_ill", "p": "eastmere", "t": w.time, "a": k2.id, "nm": "Krull", "s": "chill", "id": "x"}]
	w.entities[w.homestead].ai.erase(Names.FLAG)
	return w


func the_living_get_their_own_names() -> String:
	var w := _crowded()
	if _dups(w).is_empty():
		return "the crowded world should start with names held twice"
	var renamed := Names.make_unique(w, defs)
	if not _dups(w).is_empty():
		return "names still held twice: %s" % [_dups(w)]
	var olds: Array = renamed.map(func(r): return String(r[0]))
	if olds.count("Wren") != 1 or olds.count("Hale") != 1 or olds.count("Krull") != 3 or olds.count("Wyn") + olds.count("Wynn") < 1:
		return "Wren, Hale, two Krulls, the unborn Krull and a Wyn renamed: %s" % [renamed]
	var orc_names: Array = defs.get_def("peoples", "orc").names + preload("res://sim/systems/tongues.gd").names(defs, "orcish")   # 0.93: a name of the name's culture
	for r in renamed:
		if String(r[0]) == "Krull" and not orc_names.has(String(r[1])):
			return "a Krull's new name should be an orc's: %s" % [r]
	for r in renamed:
		if String(r[0]) in ["Wren", "Hale", "Wyn", "Wynn"] and not defs.config.newcomers.names.has(String(r[1])):
			return "a human's new name should be from the newcomers' list: %s" % [r]
	return ""


func the_player_and_the_cast_keep_theirs() -> String:
	var w := _crowded()
	var pc = w.pc_entity()
	var hale = Places.map_person(w, "Hale", "homestead")
	var hale_id: int = hale.id
	Names.make_unique(w, defs)
	if pc.name != "Wren":
		return "the player keeps their name, older namesake or not: %s" % pc.name
	if w.entities[hale_id].name != "Hale":
		return "the map's Hale keeps his name over an older Hale: %s" % w.entities[hale_id].name
	var krulls := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.name == "Krull":
			krulls.append(e)
	if krulls.size() != 1:
		return "one Krull should be left: %d" % krulls.size()
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and String(e.people) == "orc" and e.born < krulls[0].born:
			return "the eldest Krull keeps the name"
	return ""


func a_renamed_life_reads_as_one_story() -> String:
	var w := _crowded()
	var hale = _who(w, "Hale")
	var krulls := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.name == "Krull":
			krulls.append(e)
	var k2 = krulls[1]
	var k1 = krulls[0]
	Names.make_unique(w, defs)
	if k2.name == "Krull":
		return "the second Krull should be renamed"
	if w.homestead_history.any(func(ev): return ev.kind == "born" and String(ev.data.get("place", "")) == "eastmere"):
		return "Eastmere's births aren't the homestead's history (0.82)"
	for log in [w.events]:
		var births: Array = log.filter(func(ev): return ev.kind == "born" and int(ev.t) == k2.born)
		if births.size() != 1 or String(births[0].data.name) != k2.name:
			return "his birth in the log should carry his new name: %s" % [births]
	var kids := Kin.children(w, hale.id).map(func(c): return String(c.name))
	if not kids.has(k2.name):
		return "Hale's children should list him by his new name: %s" % [kids]
	var unborn := String(w.pending[-1].name)
	if unborn == "Krull":
		return "the child still away should be renamed"
	var theirs := Kin.children(w, k1.id).map(func(c): return String(c.name))
	if not theirs.has(unborn):
		return "the child away is listed under the new name: %s" % [theirs]
	if String(k1.ai.news[0].nm) != k2.name:
		return "news about him names him as he is now: %s" % [k1.ai.news[0]]
	return "; ".join(Invariants.check(w, defs))


func renaming_is_once_and_draws_nothing() -> String:
	var w := _crowded()
	var state = w.rng.state
	Names.make_unique(w, defs)
	if w.rng.state != state:
		return "renaming draws on the world's rng"
	if int(w.entities[w.homestead].ai.get(Names.FLAG, 0)) != 1:
		return "the pass is recorded"
	Chronicle._new_adult(w, defs, "Krull", w.time, "eastmere", "orc")   # (as if a later build allowed it)
	if not Names.make_unique(w, defs).is_empty():
		return "a second pass renames nothing"
	var fresh := _world()
	if int(fresh.entities[fresh.homestead].ai.get(Names.FLAG, 0)) != 1:
		return "a new world is founded with the rule kept"
	var back = Codec.from_dict(Codec.to_dict(fresh, defs, "t"), defs).world
	if JSON.stringify(Codec.to_dict(back, defs, "t").entities) != JSON.stringify(Codec.to_dict(fresh, defs, "t").entities):
		return "a founded world round-trips unchanged"
	return ""


func renaming_is_the_same_every_load() -> String:
	var a := _crowded()
	var b := _crowded()
	var ra := Names.make_unique(a, defs)
	var rb := Names.make_unique(b, defs)
	if str(ra) != str(rb):
		return "two loads rename alike: %s vs %s" % [ra, rb]
	var c := _crowded()
	var d: Dictionary = Codec.to_dict(c, defs, "t")
	var loaded = Codec.from_dict(d, defs).world   # the pass runs on load
	if not _dups(loaded).is_empty():
		return "a load leaves names held twice: %s" % [_dups(loaded)]
	return ""


## Going forward (0.45's rule, held): an orc couple's many children, orc strangers settling, a
## band's names; none twice among the living and unborn.
func names_drawn_now_stay_unique() -> String:
	var w := _world()
	var year := Clock.year_seconds(defs.config.calendar)
	var a = Chronicle._new_adult(w, defs, Peoples.name_for(w, defs, "orc", defs.config.newcomers.names), w.time - 30 * year, "eastmere", "orc")
	var b = Chronicle._new_adult(w, defs, Peoples.name_for(w, defs, "orc", defs.config.newcomers.names), w.time - 30 * year, "eastmere", "orc")
	for i in 30:
		Fellowship.bear(w, defs, a, b, "eastmere")
	for i in 40:
		Chronicle._new_adult(w, defs, Peoples.name_for(w, defs, "orc", defs.config.newcomers.names), w.time - 20 * year, "eastmere", "orc")
	var seen := {}
	for id in w.entity_ids():
		var e = w.entities[id]
		if (e.kind == "person" or e.kind == "child") and e.alive:   # (0.84: the children at home are of the living)
			if seen.has(e.name):
				return "%s twice among the living" % e.name
			seen[e.name] = true
	for p in w.pending:
		if seen.has(String(p.name)):
			return "%s twice among the living and the unborn" % p.name
		seen[String(p.name)] = true
	return ""


# --- 2. a dead field ----------------------------------------------------------------------

func _dead_field(w, at := Vector2i(41, 131)) -> Dictionary:
	var f: Dictionary = w.add_structure(defs, "field", at)
	f["crop"] = {"id": "barley", "sown": w.time - 20 * Clock.DAY, "progress": 9.0, "tended": w.time - 2 * Clock.DAY, "neglect": 0, "failed": "frost"}
	return f


func _beside(w, f: Dictionary) -> Vector2i:
	return Places.beside(w, defs, f, Vector2i(int(f.pos[0]) - 3, int(f.pos[1])))


func _opts(w, e) -> Dictionary:
	var by := {}
	for o in Work.options(w, defs, e):
		by[o[0]] = o[1]
	return by


func a_dead_field_has_its_own_work() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var f := _dead_field(w)
	pc.pos = _beside(w, f)
	var by := _opts(w, pc)
	if not by.has("clear_field") or by.clear_field != "":
		return "beside a dead crop, Clear the dead crop can be done: %s" % [by]
	# 0.57: tending is offered only while a growing crop wants it (`Work.placed`,
	# `Farming.wants_tending_now`), so beside a dead crop there is no Tend row at all; clearing is
	# its row. Asked anyway (a command, a repeat), tending still says to clear it.
	if by.has("tend_field"):
		return "no tending row beside a dead crop: '%s'" % by.tend_field
	var tend_why := String(Work.check(w, defs, pc, "tend_field").why)
	if not tend_why.contains("clear the field"):
		return "tending a dead crop says to clear it: '%s'" % tend_why
	if not String(by.get("harvest", "")).contains("clear the field"):
		return "the harvest's why says to clear it: '%s'" % by.get("harvest", "")
	if not Farming.describe(w, defs, "clear_field", pc).begins_with("Pulls up the dead barley"):
		return "the row says what it does: %s" % Farming.describe(w, defs, "clear_field", pc)
	var err := Commands.apply(w, defs, {"type": "work", "process": "clear_field", "repeat": false})
	if err != "":
		return "clearing refused: %s" % err
	Sim.run(w, defs, Clock.HOUR + 10 * 60)
	if f.has("crop"):
		return "the dead crop should be gone: %s" % [f]
	if w.events.filter(func(ev): return ev.kind == "field_cleared").size() != 1:
		return "one field_cleared event"
	return "; ".join(Invariants.check(w, defs))


func clearing_is_only_offered_beside_a_dead_crop() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var f: Dictionary = w.add_structure(defs, "field", Vector2i(41, 131))
	# 0.57: tending is offered only once it is due (from a day before neglect counts), so the
	# growing crop here was last tended most of its interval ago: Tend is on offer, Clear is not.
	var every := float(defs.get_def("crops", "barley").get("needs_tending_every_days", 5.0))
	var last := w.time - int((every - 0.5) * Clock.DAY)
	f["crop"] = {"id": "barley", "sown": last, "progress": 3.0, "tended": last, "neglect": 0, "failed": ""}
	pc.pos = _beside(w, f)
	var by := _opts(w, pc)
	if by.has("clear_field"):
		return "no clearing row beside a growing crop: %s" % [by]
	if not by.has("tend_field") or by.tend_field != "":
		return "tending a growing crop that wants it is as before: %s" % [by]
	return ""


## Out of a sowing season (autumn), a household member's farm job on a dead field is to clear
## it, the day step clears it, the chore board lists it, and the chore asked for in spring
## (when sowing would turn it under) is clearing, not sowing.
func villagers_clear_a_dead_field() -> String:
	var w := _world()
	var cal: Dictionary = defs.config.calendar
	w.time = 2 * int(cal.season_days) * Clock.DAY + 10 * Clock.HOUR   # autumn
	var f := _dead_field(w)
	var hale = _who(w, "Hale")
	var home := Places.area(w, "homestead")
	var store = Places.store(w, defs, hale, home)
	var job := Farming.next_job(w, defs, hale, home, store)
	if String(job.get("pid", "")) != "clear_field" or int(job.get("field", -1)) != int(f.id):
		return "Hale's job should be clearing the dead field: %s" % [job]
	if not ChoreList.now(w, defs, "homestead").any(func(c): return String(c.id) == "clear"):
		return "the chore board lists the clearing: %s" % [ChoreList.now(w, defs, "homestead").map(func(c): return c.id)]
	Farming.member_day(w, defs, hale, home, store, 8.0)
	if f.has("crop"):
		return "the day step clears it: %s" % [f]
	var w2 := _world()
	var f2 := _dead_field(w2)
	var h2 = _who(w2, "Hale")
	Inventory.add(h2.inventory, "barley_seed", 8)
	w2.ledger_change("barley_seed", 8)
	var home2 := Places.area(w2, "homestead")
	var asked := Farming.next_job(w2, defs, h2, home2, Places.store(w2, defs, h2, home2), null, "clear")
	if String(asked.get("pid", "")) != "clear_field" or int(asked.get("field", -1)) != int(f2.id):
		return "asked to clear (in spring, with seed), Hale clears rather than sows: %s" % [asked]
	return ""


# --- 4. chimneys --------------------------------------------------------------------------

## Each look with a chimney has its smoke point on a drawn pixel of it (the top of the stack).
func chimneys_are_drawn_where_the_smoke_leaves() -> String:
	for id in ["hut", "stone_house", "infirmary", "workshop", "smokehouse", "forge"]:   # 0.54.1: the forge's own chimney
		var d: Dictionary = defs.get_def("structures", id)
		if not TileArt.has_chimney(d):
			return "%s should name its chimney" % id
		var img: Image = TileArt.structure(d, true).get_image()
		var at := TileArt.chimney(d) + Vector2(0, TileArt.rise(d) * TileArt.TILE) + Vector2(0, 1)
		if at.x < 0 or at.y < 0 or at.x >= img.get_width() or at.y >= img.get_height() or img.get_pixelv(Vector2i(at)).a < 0.5:
			return "%s: the smoke leaves at %s, where nothing is drawn" % [id, at]
	return ""


# --- 5. work ----------------------------------------------------------------------------------

## A stranger (a new character with no home yet) can ask a homestead villager for work: a
## task toward what the household wants, at the map employer's rate, paid when handed over.
func a_villager_gives_work_to_a_stranger() -> String:
	var w := _world()
	w.time += 4 * Clock.HOUR   # mid-morning: nobody asleep
	var pc = Newcomer.arrive(w, defs)
	var hale = _who(w, "Hale")
	hale.action = null
	pc.pos = hale.pos + Vector2i(1, 0)
	if not w.map.walkable(pc.pos):
		pc.pos = hale.pos + Vector2i(0, 1)
	var rows := Requests.options(w, defs, pc, hale).filter(func(o): return o[0] == "work")
	if rows.size() != 1 or String(rows[0][2]) != "":
		return "Hale offers work to a stranger: %s" % [rows]
	var offer := Requests.work_offer(w, defs, hale, pc)
	if offer.is_empty() or String(defs.get_def("processes", String(offer.process)).kind) != "gather":
		return "the work is a gathering: %s" % [offer]
	var err := Requests.ask(w, defs, pc, hale, "work")
	if err != "" or w.events[-1].kind != "reply" or String(w.events[-1].data.kind) != "agreed":
		return "asked, Hale sets a task: %s %s" % [err, w.events[-1]]
	var emp := Requests.employment(w, pc)
	if emp.is_empty() or emp[1] != hale or not emp[0].state.has("task"):
		return "the stranger is Hale's employee with a task"
	var need := Requests.task_items(defs, emp[0].state.task)
	var rows2 := Requests.options(w, defs, pc, hale).filter(func(o): return o[0] == "hand_over")
	if rows2.size() != 1 or not String(rows2[0][2]).begins_with("You have "):
		return "the row is Hand over now: %s" % [rows2]
	Inventory.add(pc.inventory, String(need.item), int(need.qty))
	w.ledger_change(String(need.item), int(need.qty))
	var before := Inventory.count(pc.inventory, String(need.item))
	Requests.ask(w, defs, pc, hale, "hand_over")
	if not String(w.events[-1].data.get("kind", "")) in ["paid", "unpaid"]:
		return "the hand-over is answered: %s" % [w.events[-1]]
	if Inventory.count(pc.inventory, String(need.item)) != before - int(need.qty):
		return "the work was handed over"
	return "; ".join(Invariants.check(w, defs))


func no_work_from_your_own_household() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	if Requests.options(w, defs, pc, hale).any(func(o): return o[0] == "work"):
		return "Wren's own housemate doesn't hire her (the chore board is that)"
	if not Requests.work_offer(w, defs, hale, pc).is_empty():
		return "no offer within a household"
	return ""


func the_map_employer_is_as_before() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	if Requests.work_offer(w, defs, orrin, pc) != orrin.offers_work:
		return "Orrin's work is his own: %s" % [Requests.work_offer(w, defs, orrin, pc)]
	var rows := Requests.options(w, defs, pc, orrin).filter(func(o): return o[0] == "work")
	if rows.size() != 1 or String(rows[0][1]) != "Ask for work":
		return "Orrin's row is as it was: %s" % [rows]
	return ""


# --- the player's world -------------------------------------------------------------------------

func export_names() -> String:
	var r := Store.read_world_file(exports.path_join(EXPORT), defs)
	if r.world == null:
		return "could not read the export"
	var w = r.world
	if not _dups(w).is_empty():
		return "their world still has names twice: %s" % [_dups(w)]
	if w.pc_entity().name != "Garrick":
		return "he is still Garrick: %s" % w.pc_entity().name
	if str(w.rng.state) != str(r.doc.get("rng_state", "")):
		return "loading drew on the world's rng"
	var krulls := 0
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.name == "Krull":
			krulls += 1
	if krulls != 1:
		return "one Krull left of ten: %d" % krulls
	var agra = w.entities.get(465)
	var kids: Array = Kin.children(w, 465).map(func(c): return String(c.name))
	if agra == null or kids.size() < 10:
		return "Agra's ten children are all still hers: %s" % [kids]
	var again = Store.read_world_file(exports.path_join(EXPORT), defs).world
	for id in w.entity_ids():
		if w.entities[id].name != again.entities[id].name:
			return "two loads rename alike (%d: %s / %s)" % [id, w.entities[id].name, again.entities[id].name]
	return ""


## His five fields two tiles west of home, dead since day 130: Garrick beside one is offered
## Clear the dead crop; out of sowing season the household's job is to clear them.
func export_dead_fields() -> String:
	var w = _export()
	var pc = w.pc_entity()
	pc.pos = Vector2i(37, 131)
	var by := _opts(w, pc)
	if not by.has("clear_field") or by.clear_field != "":
		return "beside field 88: %s" % [by]
	var hale = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and Places.home_id(w, e) == "homestead":
			hale = e
			break
	var home := Places.area(w, "homestead")
	var job := Farming.next_job(w, defs, hale, home, Places.store(w, defs, hale, home), null, "clear")
	if String(job.get("pid", "")) != "clear_field":
		return "asked to clear, %s clears: %s" % [hale.name, job]
	return ""


## Garrick (no home yet) and the homestead's people: every one awake can give him work.
func export_work() -> String:
	var w = _export()
	var pc = w.pc_entity()
	var asked := 0
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or not e.alive or Places.home_id(w, e) != "homestead" or (e.action != null and e.action.type == "sleep"):
			continue
		var rows := Requests.options(w, defs, pc, e).filter(func(o): return o[0] == "work")
		if rows.size() != 1 or String(rows[0][2]) != "":
			return "%s gives Garrick no work: %s" % [e.name, rows]
		asked += 1
	if asked == 0:
		return "nobody at the homestead to ask"
	return ""


# --- the screen ---------------------------------------------------------------------------

func _live(nodes: Array) -> Array:
	return nodes.filter(func(c): return not c.is_queued_for_deletion() and _in_live_tree(c))


func _in_live_tree(c: Node) -> bool:
	var p := c
	while p != null and p != m.sheet:   # (1.3, talk_sheet_redo: the pinned header and the foot are the sheet's too)
		if p.is_queued_for_deletion():
			return false
		p = p.get_parent()
	return p != null


func _texts() -> Array:   # (1.3: the list, the pinned header, and the rows under the list)
	var out := []
	for part in [m.sheet._pinned, m.sheet._rows, m.sheet._foot]:
		out += _live(part.find_children("*", "Label", true, false)).map(func(l): return l.text) \
				+ _live(part.find_children("*", "Button", true, false)).map(func(b): return b.text)
	return out


func _tap(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		c.gui_input.emit(ev)


func check(name: String, ok: bool, why := "") -> void:
	_report(name, "" if ok else (why if why != "" else "no"))


func _process(_d: float) -> bool:
	n += 1
	if m == null or m.world == null or m._booting:
		return false
	if n < 3 or n < wait_until:
		return false
	var w = m.world
	var pc = w.pc_entity()
	match step:
		"start":
			if m.get("title") != null and m.title != null and is_instance_valid(m.title):
				m.title.queue_free()
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time + 30 * Clock.DAY
			var hale = _who(w, "Hale")
			hale.pos = pc.pos + Vector2i(1, 0)
			hale.action = null
			w.opinions[Vector2i(hale.id, pc.id)] = 6.0
			m._open_talk(hale)
			step = "talk"
			wait_until = n + 2
		"talk":
			var texts := _texts()
			check("talk: no 'know them better' words", not texts.any(func(t): return t.contains("Know them better") or t.contains("know them well enough")), str(texts))
			var bars := _live(m.sheet._pinned.find_children("*", "", true, false) + m.sheet._rows.find_children("*", "", true, false)).filter(func(c): return c is Sheet.Balance)   # (1.3: the regard bar is in the pinned header)
			check("talk: a regard bar", bars.size() == 1, "%d bars" % bars.size())
			if bars.size() == 1:
				var row: Control = bars[0].get_parent().get_parent()
				var row_texts: Array = row.find_children("*", "Label", true, false).map(func(l): return l.text)
				# 0.62 (playtest: "put the number next to the bar somewhere (make it obvious it's not their age)"):
				# the number is said once, as "Thinks of you: 6", and nowhere else on the row.
				check("talk: the bar's number is said as regard, not bare", row_texts.any(func(t): return t.begins_with("Thinks of you: 6")) and not row_texts.any(func(t): return t.strip_edges() == "6"), str(row_texts))
				check("talk: the bar fills toward warmth, amber short of a friend", absf(bars[0].v - 0.06) < 0.001 and bars[0].colour == m._regard_colour(6.0) and m._regard_colour(6.0) != m._regard_colour(45.0) and m._regard_colour(-30.0) != m._regard_colour(6.0), "%s" % bars[0].v)
				_tap(row)
				check("talk: a tap on it shows the number", m.sheet._detail_body.text.contains("6") or m.sheet._detail_title.text.contains("6"), "%s / %s" % [m.sheet._detail_title.text, m.sheet._detail_body.text])
			m.sheet.close()
			# 2. a dead field on the Do sheet
			var f := _dead_field(w, w.map.spawn + Vector2i(0, 4))
			pc.pos = Places.beside(w, m.defs, f, pc.pos)
			m._open_do()
			step = "do"
			wait_until = n + 2
		"do":
			var buttons: Array = _live(m.sheet._rows.find_children("*", "Button", true, false)).map(func(b): return b.text)
			check("do: a dead field has a Clear row", buttons.any(func(t): return t.begins_with("Clear the dead crop")), str(buttons))
			m.sheet.close()
			# 4. the workshop smokes while home is lived in
			var ws: Dictionary = w.add_structure(m.defs, "workshop", Places.area(w, "homestead").position + Vector2i(1, 1))
			var fx = m.map_view._fx
			check("smoke: a lived-in home's workshop smokes", fx._lived_in(Vector2i(int(ws.pos[0]), int(ws.pos[1]))))
			check("smoke: an empty place's chimney doesn't", not fx._lived_in(Vector2i(2, 2)) or not w.map.place_at(Vector2i(2, 2)).is_empty())
			# 6. the menu
			m._open_menu()
			step = "menu"
			wait_until = n + 3
		"menu":
			var labels: Array = m.menu.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)
			check("menu: no Lately", not labels.any(func(t): return t.to_lower() == "lately"), str(labels))
			check("menu: the world in one line", not m.menu._world_info.text.contains("\n") and m.menu._world_info.text.begins_with("Year "), m.menu._world_info.text)
			check("menu: the data is a tap away", not m.menu._data_info.visible and m.menu._data_info.text.contains("fingerprint"))
			var sc: ScrollContainer = m.menu._scroll
			check("menu: fits the screen", sc.get_child(0).size.y <= sc.size.y + 0.5, "%s > %s" % [sc.get_child(0).size.y, sc.size.y])
			var words: String = m._export_words([OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).path_join("foreverhome-2026-11-19-day6132.json")])
			check("menu: the export message is short", words.length() <= 64 and not words.contains("/"), words)
			m.menu.say(words, Color.GREEN)
			step = "menu2"
			wait_until = n + 3
		"menu2":
			var sc: ScrollContainer = m.menu._scroll
			check("menu: fits with the export message", sc.get_child(0).size.y <= sc.size.y + 0.5, "%s > %s" % [sc.get_child(0).size.y, sc.size.y])
			finish()
	return false
