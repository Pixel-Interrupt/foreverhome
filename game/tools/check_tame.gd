extends SceneTree
## Taming (0.38 playtest, playtest: "Brackenford has a goat but noone living there to buy it
## off"): an animal whose keepers are gone is tamed with animal handling and led home (not
## theft); one someone keeps is refused; skill, the animal's kind and feed in the pack set the
## odds; the tamed animal survives a save; villagers with a pen take in strays out of sight.
## tests/test_tame.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	# No passer-by: a stranger moves into an empty village at nightfall (0.38 playtest), and
	# these checks are about its animals while it stands empty (check_cart_and_strangers has that).
	for m in defs.maps:
		defs.maps[m].meta.erase("passers_by")
	var failed := 0
	for name in ["the_data_has_taming", "an_empty_village_leaves_its_animals_to_nobody", "an_owned_animal_is_refused",
			"skill_kind_and_feed_set_the_odds", "a_failed_try_eats_the_lure_and_changes_nothing",
			"an_ownerless_goat_is_tamed_and_follows_home", "the_sheet_and_the_do_row",
			"a_tamed_goat_survives_a_save", "villagers_with_a_pen_take_in_strays", "no_strays_no_draws", "the_words_for_it"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Runs time an hour at a time, keeping the player well.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		pc.health = 100.0
		seconds -= s


func _give(w: World, e, item: String, qty: int) -> void:
	Inventory.add(e.inventory, item, qty)
	w.ledger_change(item, qty)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## Brackenford's people all dead: the village empty, as in the player's world.
func _empty_brackenford(w: World) -> void:
	for m in Raids.members(w, "brackenford"):
		Needs.die(w, defs, m)


func _bracken_pen(w: World) -> Dictionary:
	return Livestock.nearest_pen(w, defs, Places.area(w, "brackenford"), Places.area(w, "brackenford").get_center())


## Wren beside Brackenford's pen, in the bubble with its animals. Returns the first goat.
func _wren_at_the_pen(w: World):
	var wren := w.pc_entity()
	var pen := _bracken_pen(w)
	wren.pos = Places.beside(w, defs, pen, Vector2i(pen.pos[0] - 3, pen.pos[1] + 1))
	Sim.run(w, defs, 60)
	wren.action = null
	return Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat")[0]


## The next draw of world.rng, without taking it.
func _peek(w: World) -> float:
	var st := w.rng.state
	var r := w.rng.randf()
	w.rng.state = st
	return r


## Draws from world.rng until the next one is below (or at/above) `p`.
func _set_next(w: World, p: float, below: bool) -> void:
	for i in 10000:
		var r := _peek(w)
		if (r < p) == below:
			return
		w.rng.randf()


func _opinions(w: World) -> Dictionary:
	var out := {}
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person":
			out[id] = Social.opinion(w, id, w.pc)
	return out


# --- scenarios ------------------------------------------------------------------------

func the_data_has_taming() -> String:
	for kind in ["goat", "hen"]:
		var pid := Livestock.process_for(defs, kind, "tame")
		if pid != "tame_" + kind:
			return "a %s should be tamed by tame_%s (found '%s')" % [kind, kind, pid]
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.skill) != "animal_handling" or not d.inputs.is_empty() or not d.outputs.is_empty():
			return "%s: animal handling, no inputs (the lure is optional), nothing made" % pid
	if int(defs.get_def("processes", "tame_goat").labour_minutes) <= int(defs.get_def("processes", "tame_hen").labour_minutes):
		return "a goat takes longer than a hen"
	return ""


func an_empty_village_leaves_its_animals_to_nobody() -> String:
	var w := _world()
	var herd := Livestock.owned(w, "brackenford")
	if herd.is_empty():
		return "Brackenford should keep animals"
	for a in herd:
		if Livestock.keeperless(w, defs, a):
			return "with Orrin and Bree there, the %s is theirs" % a.name
	_empty_brackenford(w)
	for a in herd:
		if not Livestock.keeperless(w, defs, a):
			return "with nobody living at Brackenford, the %s is nobody's" % a.name
	var wolfish = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc:
			wolfish = e
			break
	var hen = herd.filter(func(a): return a.animal == "hen")[0]
	hen.owner = -1
	if not Livestock.keeperless(w, defs, hen):
		return "a hen with no owner at all is nobody's"
	hen.owner = wolfish.id
	if Livestock.keeperless(w, defs, hen):
		return "a hen whose owner is a living person is theirs"
	Needs.die(w, defs, wolfish)
	if not Livestock.keeperless(w, defs, hen):
		return "a hen whose owner is dead is nobody's"
	hen.owner = int(w.place_ids.brackenford)
	if Livestock.keeperless(w, defs, null):
		return "nothing is keeperless that isn't there"
	return _problems(w)


func an_owned_animal_is_refused() -> String:
	var w := _world()
	var goat = _wren_at_the_pen(w)
	var wren := w.pc_entity()
	wren.skills["animal_handling"] = 10.0
	var want := "Brackenford's goat: not yours to lead away. Someone of Brackenford may sell one."
	var why := Livestock.tame_refusal(w, defs, wren, goat)
	if why != want:
		return "an owned goat: '%s'" % why
	if _go(w, {"type": "work", "process": "tame_goat", "target": goat.id}) == "":
		return "the command should refuse an owned goat"
	for o in Work.options(w, defs, wren):
		if o[0] == "tame_goat":
			return "taming isn't offered beside someone's goats"
	var row := Livestock.tame_row(w, defs, wren, goat)
	if bool(row.ok) or String(row.sub) != want:
		return "the row should be closed with the words: %s" % [row]
	var mine := Livestock.keep(w, defs, "goat", "homestead", Places.free_beside(w, Rect2i(wren.pos, Vector2i.ONE), wren.pos))
	if Livestock.tame_refusal(w, defs, wren, mine) != "This goat is yours already.":
		return "your own goat: '%s'" % Livestock.tame_refusal(w, defs, wren, mine)
	if not _events(w, "tamed_animal").is_empty() or int(goat.owner) != int(w.place_ids.brackenford):
		return "nothing was tamed"
	return _problems(w)


func skill_kind_and_feed_set_the_odds() -> String:
	var w := _world()
	_empty_brackenford(w)
	var goat = _wren_at_the_pen(w)
	var hen = Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "hen")[0]
	var wren := w.pc_entity()
	wren.skills["animal_handling"] = 0.0
	var g0 := Livestock.tame_chance(w, defs, wren, goat, false)
	var h0 := Livestock.tame_chance(w, defs, wren, hen, false)
	if absf(g0 - 0.3) > 1e-6 or absf(h0 - 0.42) > 1e-6:
		return "unskilled, no lure: a goat 30%%, a hen 42%% (got %.3f, %.3f)" % [g0, h0]
	if Livestock.tame_chance(w, defs, wren, goat, true) - g0 < 0.149:
		return "feed in hand helps a fed goat"
	goat.needs["food"] = 0.0
	var starving := Livestock.tame_chance(w, defs, wren, goat, true)
	if absf(starving - 0.8) > 1e-6:
		return "a starving goat lured with hay: 80%% (got %.3f)" % starving
	if absf(Livestock.tame_chance(w, defs, wren, goat, false) - g0) > 1e-6:
		return "hunger alone, with nothing in hand, changes nothing"
	goat.needs["food"] = 100.0
	wren.skills["animal_handling"] = 10.0
	var g10 := Livestock.tame_chance(w, defs, wren, goat, false)
	if absf(g10 - 0.6) > 1e-6:
		return "animal handling 10: 60%% for a goat (got %.3f)" % g10
	wren.skills["animal_handling"] = 100.0
	goat.needs["food"] = 0.0
	if Livestock.tame_chance(w, defs, wren, goat, true) > Livestock.TAME_MAX + 1e-9:
		return "capped"
	# The lure is the kind's feed, from the pack.
	if Livestock.lure_process(defs, "goat", [wren.inventory]) != "":
		return "no hay, no lure"
	_give(w, wren, "hay", 1)
	_give(w, wren, "barley_seed", 1)
	if Livestock.lure_process(defs, "goat", [wren.inventory]) != "feed_goat" or Livestock.lure_process(defs, "hen", [wren.inventory]) != "feed_hen_seed":
		return "hay lures a goat, seed a hen"
	return _problems(w)


func a_failed_try_eats_the_lure_and_changes_nothing() -> String:
	var w := _world()
	_empty_brackenford(w)
	var goat = _wren_at_the_pen(w)
	var wren := w.pc_entity()
	_give(w, wren, "hay", 2)
	goat.needs["food"] = 40.0
	var before := _opinions(w)
	_set_next(w, Livestock.tame_chance(w, defs, wren, goat, true), false)   # this try fails
	if Livestock.tame(w, defs, wren, goat):
		return "the try should have failed"
	var failed := _events(w, "tame_failed")
	if failed.size() != 1 or not _events(w, "tamed_animal").is_empty():
		return "one failed try: %s" % [failed]
	if String(failed[0].data.lure) != "hay" or Inventory.count(wren.inventory, "hay") != 1 or float(goat.needs.food) < 99.0:
		return "the goat ate a hay from the hand (hay %d, food %.0f)" % [Inventory.count(wren.inventory, "hay"), goat.needs.food]
	if not Livestock.keeperless(w, defs, goat) or int(goat.owner) != int(w.place_ids.brackenford):
		return "a failed try leaves it nobody's"
	# Without hay, nothing is eaten.
	_set_next(w, Livestock.tame_chance(w, defs, wren, goat, true), false)
	Livestock.tame(w, defs, wren, goat)
	_set_next(w, Livestock.tame_chance(w, defs, wren, goat, false), false)
	Livestock.tame(w, defs, wren, goat)
	failed = _events(w, "tame_failed")
	if failed.size() != 3 or String(failed[2].data.lure) != "" or Inventory.count(wren.inventory, "hay") != 0:
		return "the second try ate the last hay, the third had none: %s" % [failed]
	if before != _opinions(w) or not _events(w, "theft").is_empty():
		return "trying is no theft"
	return _problems(w)


func an_ownerless_goat_is_tamed_and_follows_home() -> String:
	var w := _world()
	_empty_brackenford(w)
	var goat = _wren_at_the_pen(w)
	var wren := w.pc_entity()
	wren.skills["animal_handling"] = 10.0
	_give(w, wren, "hay", 20)
	var before := _opinions(w)
	var need := Work.labour_seconds(defs, wren, "tame_goat")
	if need < 100 * 60:
		return "a try at a goat is about two hours (%d s)" % need
	var tries := 0
	while _events(w, "tamed_animal").is_empty() and tries < 15:
		var err := _go(w, {"type": "work", "process": "tame_goat", "target": goat.id})
		if err != "":
			return "try %d: %s" % [tries + 1, err]
		var seen := _events(w, "tame_failed").size()
		_run(w, Work.labour_seconds(defs, wren, "tame_goat") - 120)
		if _events(w, "tame_failed").size() != seen or not _events(w, "tamed_animal").is_empty():
			return "a try takes its labour"
		_run(w, 10 * 60)
		if wren.action != null:
			return "a try is one round"
		tries += 1
	var tamed := _events(w, "tamed_animal")
	if tamed.size() != 1 or int(tamed[0].who[0]) != wren.id or int(tamed[0].who[1]) != goat.id:
		return "a tamed_animal event: %s (failed %d)" % [tamed, _events(w, "tame_failed").size()]
	if _events(w, "tame_failed").size() != tries - 1 or Inventory.count(wren.inventory, "hay") != 20 - tries:
		return "each try ate a hay (%d tries, %d hay left)" % [tries, Inventory.count(wren.inventory, "hay")]
	if String(tamed[0].data.from) != "brackenford" or String(tamed[0].data.place) != "homestead" or String(tamed[0].data.lure) != "hay":
		return "the event's data: %s" % [tamed[0].data]
	if int(goat.owner) != int(w.place_ids.homestead) or Livestock.place_of(w, goat) != "homestead" or not goat.persistent:
		return "the goat should be the homestead's, as a bought one is (owner %d)" % goat.owner
	if Livestock.keeperless(w, defs, goat):
		return "it has a keeper now"
	if float(wren.skills.animal_handling) <= 10.0:
		return "trying practises animal handling"
	if not _events(w, "theft").is_empty() or not _events(w, "theft_found").is_empty():
		return "taming a goat nobody keeps is no theft"
	var after := _opinions(w)
	for id in before:
		if absf(float(after.get(id, 0.0)) - float(before[id])) > 1.0:
			return "nobody thinks less of Wren for it"
	# 0.50.3 (playtest: "no teleporting"): not set down beside her: led, it walks after her a step at a time
	if int(goat.ai.get("led", -1)) != wren.id or Combat.dist(goat.pos, wren.pos) > 2:
		return "it's led by Wren, near her (at %s, Wren at %s, %s)" % [goat.pos, wren.pos, goat.ai]
	if w.events.filter(func(ev): return ev.kind == "tamed_animal").is_empty():
		return "the player's taming is in the history"
	var p := _problems(w)
	if p != "":
		return p
	# It follows her as she walks off toward home.
	var home := Places.area(w, "homestead").get_center()
	_go(w, {"type": "walk_to", "x": home.x, "y": home.y})
	_run(w, Clock.HOUR)
	if Livestock.pen_at(w, defs, goat.pos) != null or Combat.dist(goat.pos, wren.pos) > Livestock.FOLLOW_WITHIN:
		return "the goat should follow her (goat %s, Wren %s)" % [goat.pos, wren.pos]
	return _problems(w)


func the_sheet_and_the_do_row() -> String:
	var w := _world()
	_empty_brackenford(w)
	var goat = _wren_at_the_pen(w)
	var wren := w.pc_entity()
	wren.skills["animal_handling"] = 3.0
	var by := {}
	for o in Work.options(w, defs, wren):
		by[o[0]] = o[1]
	if by.get("tame_goat", "x") != "" or by.get("tame_hen", "x") != "":
		return "taming should be open beside the empty village's pen: %s" % [by]
	var row := Livestock.tame_row(w, defs, wren, goat)
	if String(row.get("title", "")) != "Tame and lead away (animal handling 3)" or not bool(row.ok):
		return "the row: %s" % [row]
	var sub := String(row.sub)
	if sub != "About 39% a try, 2 hours beside it; hay or oats in the pack would lure it (54%). Tamed, it follows you home." or sub.length() > 110:
		return "the row's words: '%s'" % sub
	_give(w, wren, "hay", 1)
	if Livestock.tame_words(w, defs, wren, goat) != "About 54% a try, 2 hours beside it; it eats the hay in your pack from your hand. Tamed, it follows you home.":
		return "with hay: '%s'" % Livestock.tame_words(w, defs, wren, goat)
	if not Livestock.describe(w, defs, "tame_goat", wren).begins_with("About 54% a try"):
		return "the Do sheet's words: '%s'" % Livestock.describe(w, defs, "tame_goat", wren)
	wren.pos = Places.area(w, "homestead").get_center()
	Sim.run(w, defs, 60)
	if Livestock.tame_refusal(w, defs, wren, goat) != "Walk over to the goat first.":
		return "from far off: '%s'" % Livestock.tame_refusal(w, defs, wren, goat)
	var row2 := Livestock.tame_row(w, defs, wren, goat)
	if bool(row2.ok):
		return "far off, the row is closed"
	return ""


func a_tamed_goat_survives_a_save() -> String:
	var w := _world()
	_empty_brackenford(w)
	var goat = _wren_at_the_pen(w)
	var wren := w.pc_entity()
	_set_next(w, 0.05, true)
	if not Livestock.tame(w, defs, wren, goat):
		return "the try should have come off"
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	var g2 = w2.entities.get(goat.id)
	if g2 == null or int(g2.owner) != int(w2.place_ids.homestead) or Livestock.keeperless(w2, defs, g2) or not g2.persistent:
		return "the tamed goat should still be the homestead's after a load"
	var others := Livestock.owned(w2, "brackenford")
	if others.is_empty() or not Livestock.keeperless(w2, defs, others[0]):
		return "the rest of the empty village's animals are still nobody's"
	var a := Codec.to_json(Codec.to_dict(w, defs, "t"))
	var b := Codec.to_json(Codec.to_dict(w2, defs, "t"))
	if a != b:
		return "the save should round-trip exactly"
	return _problems(w2)


func villagers_with_a_pen_take_in_strays() -> String:
	var w := _world()
	_empty_brackenford(w)
	var wren := w.pc_entity()
	var east := Places.area(w, "eastmere")
	# A pen at Eastmere, and a goat from Brackenford wandered near it; Wren far away.
	var pen = null
	for y in range(east.position.y, east.end.y - 3):
		for x in range(east.position.x, east.end.x - 3):
			if pen == null and Livestock._footprint_free(w, defs, "pen", Vector2i(x, y)):
				pen = w.add_structure(defs, "pen", Vector2i(x, y))
	if pen == null:
		return "no room for a pen at Eastmere"
	var goat = Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat")[0]
	goat.pos = Places.free_beside(w, Rect2i(Vector2i(east.position.x - 10, east.get_center().y), Vector2i.ONE), Vector2i(east.position.x - 10, east.get_center().y))
	goat.tier = 2
	var folk := Raids.members(w, "eastmere")
	if folk.is_empty():
		return "Eastmere should have people"
	for m in folk:
		m.skills["animal_handling"] = 0.0
		m.tier = 2
	# Nobody with the skill: nobody tries.
	for i in 20:
		Livestock.claim_strays(w, defs, false)
	if not Livestock.keeperless(w, defs, goat):
		return "a household without a hand for animals doesn't claim one"
	folk[0].skills["animal_handling"] = 6.0
	# In sight of the player (the bubble), it isn't claimed live.
	goat.tier = 1
	for i in 20:
		Livestock.claim_strays(w, defs, true)
	if not Livestock.keeperless(w, defs, goat):
		return "not claimed while the player could see it vanish"
	goat.tier = 2
	var days := 0
	while Livestock.keeperless(w, defs, goat) and days < 60:
		Livestock.claim_strays(w, defs, true)
		days += 1
	if Livestock.place_of(w, goat) != "eastmere":
		return "Eastmere should have taken the goat in within 60 days (owner %d)" % goat.owner
	if Livestock.pen_at(w, defs, goat.pos) == null or String(w.map.place_at(goat.pos).get("id", "")) != "eastmere" or goat.tier != 2:   # (0.54: a pen of Eastmere's: its sheep's stands now too)
		return "into its pen, in the settlement tier (at %s)" % goat.pos
	var ev := _events(w, "tamed_animal")
	if ev.size() != 1 or int(ev[0].who[0]) != folk[0].id or String(ev[0].data.place) != "eastmere":
		return "a tamed_animal event by the handler: %s" % [ev]
	# The player's own household never claims for the player.
	var hen = Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "hen")[0]
	var home := Places.area(w, "homestead")
	var hpen = null
	for y in range(home.position.y, home.end.y - 3):
		for x in range(home.position.x, home.end.x - 3):
			if hpen == null and Livestock._footprint_free(w, defs, "pen", Vector2i(x, y)):
				hpen = w.add_structure(defs, "pen", Vector2i(x, y))
	hen.pos = Places.free_beside(w, Rect2i(home.get_center(), Vector2i.ONE), home.get_center())
	hen.tier = 2
	for m in Raids.members(w, "homestead"):
		m.skills["animal_handling"] = 20.0
	wren.pos = east.get_center()
	for i in 30:
		Livestock.claim_strays(w, defs, false)
	if hpen == null or not Livestock.keeperless(w, defs, hen):
		return "the player's household doesn't take in strays by itself"
	return _problems(w)


func no_strays_no_draws() -> String:
	var w := _world()
	var st := w.rng.state
	Livestock.claim_strays(w, defs, false)
	Livestock.claim_strays(w, defs, true)
	if w.rng.state != st:
		return "with every animal kept, claiming draws nothing (old worlds go on the same)"
	_empty_brackenford(w)
	st = w.rng.state
	Livestock.claim_strays(w, defs, false)   # strays, but no household with a pen near enough
	if w.rng.state != st:
		return "with nobody to claim them, nothing is drawn"
	w.skipping = true
	Chronicle.run_days(w, defs, 2)   # the day step runs it without trouble
	return _problems(w)


func the_words_for_it() -> String:
	var w := _world()
	_empty_brackenford(w)
	var goat = _wren_at_the_pen(w)
	var wren := w.pc_entity()
	_give(w, wren, "hay", 1)
	_set_next(w, Livestock.tame_chance(w, defs, wren, goat, true), false)
	Livestock.tame(w, defs, wren, goat)
	_set_next(w, 0.05, true)
	Livestock.tame(w, defs, wren, goat)
	var failed: Dictionary = _events(w, "tame_failed")[0]
	var tamed: Dictionary = _events(w, "tamed_animal")[0]
	var want := {
		EventText.tame_toast(failed, defs): "The goat eats the hay from your hand, then shies off. Try again.",
		EventText.tame_toast(tamed, defs): "The goat comes to your hand and follows you home. Lead it to a pen to keep it.",
		EventText.sentence(failed, w, defs): "Wren tried to tame a goat; it shied off.",
		EventText.sentence(tamed, w, defs): "Wren tamed a goat left at Brackenford and led it home.",
		# 0.98: a cat roams, no pen, and is "they"
		EventText.tame_toast({"kind": "tamed_animal", "data": {"animal": "cat", "lure": ""}}, defs): "The cat comes to your hand and is yours now: they follow you home and keep about it, no pen needed.",
	}
	for got in want:
		if got != want[got]:
			return "'%s' should be '%s'" % [got, want[got]]
	return ""
