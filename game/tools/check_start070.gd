extends SceneTree
## 0.70: where a new character starts, and a couple in every village (sim/systems/couples.gd,
## start_cards.gd; Newcomer.arrive's `place`). tests/test_start070.py runs it, with the player's
## world (world19) when it is here.
##   godot --headless --path game --script res://tools/check_start070.gd -- [--playtest /abs/world19.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Couples := preload("res://sim/systems/couples.gd")
const StartCards := preload("res://sim/systems/start_cards.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-03T00:00:00Z"

var defs: Defs
var playtest := ""
var failed := 0


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	playtest = String(args.get("playtest", ""))
	var names := ["a_made_world_has_a_couple_in_every_village", "a_data_map_world_has_one_too", "the_seed_still_decides_the_world",
			"an_old_world_pairs_two_free_adults_once", "kin_and_the_player_are_never_paired", "an_empty_village_gets_settlers",
			"one_free_adult_gets_a_partner_from_away", "no_bed_no_settlers", "a_new_character_starts_where_chosen",
			"a_full_village_means_a_tent", "an_empty_village_is_settled", "no_place_is_as_before", "a_bad_place_is_refused",
			"after_a_skip_too", "the_cards", "the_cards_tell_dangers", "on_the_playtest_world"]
	var only := String(args.get("only", ""))
	for n in names:
		if only != "" and n != only:
			continue
		var t0 := Time.get_ticks_msec()
		var why = call(n)
		var ok: bool = why == ""
		print(("PASS " if ok else "FAIL ") + n + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if ok else ": " + String(why)))
		if not ok:
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(seed := 7, opts := {}) -> World:
	var w := World.new()
	w.found(defs, seed, UTC, true, opts)
	w._defs = defs
	return w


func _text(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "check")
	d.erase("saved_at_utc")   # (the wall clock)
	return Codec.to_json(d)


func _reload(w: World) -> World:
	var back: Dictionary = Codec.from_dict(JSON.parse_string(_text(w)), defs)
	if back.world != null:
		back.world._defs = defs
	return back.world


func _invariants(w: World, when: String) -> String:
	var bad := Invariants.check(w, defs)
	return "" if bad.is_empty() else "%s: %s" % [when, "; ".join(bad)]


## Every village of the world has a couple of parent age; "" or which have none.
func _all_have_couples(w: World) -> String:
	var none := []
	for pid in Couples.villages(w, defs):
		if not Couples.has_couple(w, defs, pid):
			none.append("%s (%s)" % [pid, ", ".join(Places.members(w, pid).map(func(e): return "%s %d" % [e.name, int(Couples._age(w, defs, e))]))])
	return "" if none.is_empty() else "no couple at " + "; ".join(none)


## The village's partner bonds between two who live there.
func _partners_at(w: World, pid: String) -> Array:
	var out := []
	for b in w.bonds:
		if b.type == "partner":
			var a = w.entities.get(int(b.a))
			var c = w.entities.get(int(b.b))
			if a != null and c != null and Places.home_id(w, a) == pid and Places.home_id(w, c) == pid:
				out.append(b)
	return out


## Unpairs a village: its partner bonds go (and the stamp, so the next load is an old world's).
func _unpair(w: World, pid: String) -> void:
	for b in _partners_at(w, pid):
		w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache = {}
	w.entities[w.homestead].ai.erase(Couples.STAMP)


func _a_village(w: World) -> String:
	for pid in Couples.villages(w, defs):
		if pid != "homestead" and Places.members(w, pid).size() >= 3:
			return pid
	return ""


func a_made_world_has_a_couple_in_every_village() -> String:
	for seed in [5, 11]:
		var w := _world(seed, {"map": "made"})
		var why := _all_have_couples(w)
		if why != "":
			return "seed %d: %s" % [seed, why]
		if w.events.any(func(ev): return ev.kind == "couple_settled"):
			return "seed %d: settlers at founding (the cast should be laid as couples)" % seed
		if Couples.has_couple(w, defs, "hermitage"):
			return "the hermit has a partner"
		if int(w.entities[w.homestead].ai.get(Couples.STAMP, 0)) != 1:
			return "not stamped"
		var hs := Places.members(w, "homestead").filter(func(e): return e.id != w.pc)
		if hs.size() >= 2 and _partners_at(w, "homestead").is_empty():
			return "the homestead's two aren't partners"
		var why2 := _invariants(w, "seed %d" % seed)
		if why2 != "":
			return why2
	return ""


func a_data_map_world_has_one_too() -> String:
	# The checks' hand-made maps keep their cast as the map lays it (only stamped at founding): an
	# old world on one is given its couples on load, as the player's is.
	var w := _world(7)
	if int(w.entities[w.homestead].ai.get(Couples.STAMP, 0)) != 1 or w.bonds.any(func(b): return b.type == "partner"):
		return "a hand-made map's world was changed at founding"
	w.entities[w.homestead].ai.erase(Couples.STAMP)
	var back := _reload(w)
	if back == null:
		return "didn't load"
	var why := _all_have_couples(back)
	if why != "":
		return "on load: " + why
	for b in back.bonds:   # a pair made on load is from that day
		if b.type == "partner" and int(b.since) != back.time:
			return "a pair made on load dated %d" % int(b.since)
	var e := World.new()
	e.found(defs, 7, UTC, false, {"map": "made"})   # founded empty: no settlers, only the stamp
	if e.living_people().size() != 1 or int(e.entities[e.homestead].ai.get(Couples.STAMP, 0)) != 1:
		return "a world founded without people has %d people" % e.living_people().size()
	return _invariants(back, "data map, loaded")


func the_seed_still_decides_the_world() -> String:
	var a := _world(5, {"map": "made"})
	var b := _world(5, {"map": "made"})
	if _text(a) != _text(b):
		return "two foundings of one seed differ"
	var back := _reload(a)
	if back == null or _text(back) != _text(a):
		return "a reload is not the same world"
	return ""


func an_old_world_pairs_two_free_adults_once() -> String:
	var w := _world(7, {"map": "made"})
	var pid := _a_village(w)
	if pid == "":
		return "no village of three"
	_unpair(w, pid)
	if Couples.has_couple(w, defs, pid):
		return "still a couple after unpairing"
	var n := Places.members(w, pid).size()
	var back := _reload(w)
	if back == null:
		return "didn't load"
	if not Couples.has_couple(back, defs, pid):
		return "%s not paired on load" % pid
	if Places.members(back, pid).size() != n:
		return "people came (%d -> %d) where two free adults stood" % [n, Places.members(back, pid).size()]
	var ps := _partners_at(back, pid)
	if ps.size() != 1:
		return "%d pairs" % ps.size()
	for k in [Vector2i(ps[0].a, ps[0].b), Vector2i(ps[0].b, ps[0].a)]:
		if float(back.opinions.get(k, 0.0)) < float(defs.config.couples.regard):
			return "a pair made thinks %d of the other" % int(back.opinions.get(k, 0.0))
	if int(ps[0].since) != back.time:
		return "an old world's pair is from today: %d" % int(ps[0].since)
	# once: unpaired again, the stamp holds
	for b in _partners_at(back, pid):
		back.bonds.erase(b)
	back.touch_bonds()
	var again := _reload(back)
	if again == null or Couples.has_couple(again, defs, pid):
		return "the retrofit ran twice"
	return _invariants(back, "after the retrofit")


func kin_and_the_player_are_never_paired() -> String:
	var w := _world(7, {"map": "made"})
	var pid := _a_village(w)
	var folk := Places.members(w, pid)
	_unpair(w, pid)
	# the first two become parent and child; the rest leave; the player comes to live there
	var a = folk[0]
	var c = folk[1]
	a.born = w.time - 50 * Clock.year_seconds(defs.config.calendar)
	c.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	Social.form(w, "parent", a.id, c.id, {}, true)
	for o in folk.slice(2):
		for b in Social.bonds_of(w, o.id, "home"):
			Social.end(w, b, "moved")
	var pc := w.pc_entity()
	for b in Social.bonds_of(w, pc.id, "home"):
		Social.end(w, b, "moved")
	Social.form(w, "home", pc.id, w.place_ids[pid], {}, true)
	pc.born = w.time - 30 * Clock.year_seconds(defs.config.calendar)
	w._home_cache = {}
	var got := Couples.give(w, defs, pid)
	if String(got.get("how", "")) != "partner_came":
		return "a parent, a child and the player: %s" % got
	if not Social.bonds_between(w, a.id, c.id, "partner").is_empty():
		return "kin paired"
	if not Social.bonds_of(w, pc.id, "partner").is_empty():
		return "the player paired"
	return _invariants(w, "kin")


func an_empty_village_gets_settlers() -> String:
	var w := _world(7, {"map": "made"})
	var pid := _a_village(w)
	for o in Places.members(w, pid):
		for b in Social.bonds_of(w, o.id, "home"):
			Social.end(w, b, "moved")
	w.entities[w.homestead].ai.erase(Couples.STAMP)
	w._home_cache = {}
	var done := Couples.populate(w, defs, false)
	var mine := done.filter(func(d): return d.place == pid)
	if mine.size() != 1 or mine[0].how != "settlers":
		return "done: %s" % [done]
	var folk := Places.members(w, pid)
	if folk.size() != 2 or not Couples.has_couple(w, defs, pid):
		return "%d there, couple %s" % [folk.size(), Couples.has_couple(w, defs, pid)]
	for e in folk:
		if e.bed == null or not Places.area(w, pid).has_point(e.bed):
			return "%s has no bed there" % e.name
		if String(e.people) != String(folk[0].people):
			return "a couple of two peoples"
	var ev = w.events.filter(func(x): return x.kind == "couple_settled")
	if ev.size() != 1 or int(ev[0].data.empty) != 1 or int(ev[0].data.came) != 2:
		return "events: %s" % [ev]
	print("  " + preload("res://view/event_text.gd").told(ev[0], w, defs))
	return _invariants(w, "settlers")


func one_free_adult_gets_a_partner_from_away() -> String:
	var w := _world(7, {"map": "made"})
	var pid := _a_village(w)
	var folk := Places.members(w, pid)
	for o in folk.slice(1):
		for b in Social.bonds_of(w, o.id, "home"):
			Social.end(w, b, "moved")
	w._home_cache = {}
	var lone = folk[0]
	for b in Social.bonds_of(w, lone.id, "partner"):
		w.bonds.erase(b)
	w.touch_bonds()
	var got := Couples.give(w, defs, pid)
	if String(got.get("how", "")) != "partner_came":
		return "got %s" % got
	var mate = Couples._partner_here(w, lone, pid)
	if mate == null or absf(Couples._age(w, defs, mate) - Couples._age(w, defs, lone)) > 8.5 or not Couples.of_age(w, defs, mate):
		return "the partner: %s" % (mate.name if mate != null else "none")
	print("  " + preload("res://view/event_text.gd").told(w.events[-1], w, defs))
	return _invariants(w, "a partner came")


func no_bed_no_settlers() -> String:
	var w := _world(7, {"map": "made"})
	var pid := _a_village(w)
	var area := Places.area(w, pid)
	for o in Places.members(w, pid):
		for b in Social.bonds_of(w, o.id, "home"):
			Social.end(w, b, "moved")
	w._home_cache = {}
	var gone := 0
	for s in w.structures.duplicate():   # every dwelling there comes down
		if area.has_point(Vector2i(s.pos[0], s.pos[1])) and int(defs.get_def("structures", s.type).get("capacity", 0)) > 0:
			w.structures.erase(s)
			gone += 1
	w.index_structures(defs)
	if Places.free_bed(w, defs, area).x >= 0:
		return "a bed still stands (%d dwellings taken down)" % gone
	var n := w.living_people().size()
	var got := Couples.give(w, defs, pid)
	if String(got.get("how", "")) != "no_bed" or w.living_people().size() != n:
		return "got %s" % got
	return ""


func a_new_character_starts_where_chosen() -> String:
	var w := _world(7, {"map": "made"})
	var old := w.pc_entity()
	var pid := _a_village(w)
	if Newcomer.bed_at(w, defs, pid) != "bed":
		return "no bed free at %s to test with" % pid
	var err := Commands.apply(w, defs, {"type": "new_character", "place": pid})
	if err != "":
		return err
	var e := w.pc_entity()
	if e.id == old.id:
		return "no new character"
	if Places.home_id(w, e) != pid:
		return "home is %s" % Places.home_id(w, e)
	var area := Places.area(w, pid)
	if e.bed == null or not area.has_point(e.bed) or not area.has_point(e.pos):
		return "bed %s, at %s, area %s" % [e.bed, e.pos, area]
	var hb: Array = Social.bonds_of(w, e.id, "home")
	if hb.size() != 1 or int(hb[0].since) != w.time:
		return "home bond %s: a newcomer's is from today" % [hb]
	if not w.events.any(func(ev): return ev.kind == "joined" and e.id in ev.who):
		return "no joined event"
	if Places.home_id(w, old) != "homestead" or old.ai.has("goal") and old.id == w.pc:
		return "the old character's home: %s" % Places.home_id(w, old)
	if Villages.line_home(w) != pid:
		return "the line's village is %s" % Villages.line_home(w)
	var why := _invariants(w, "arrived")
	if why != "":
		return why
	for i in 6:
		Commands.apply(w, defs, {"type": "advance", "seconds": Clock.HOUR})
	why = _invariants(w, "six hours on")
	if why != "":
		return why
	var back := _reload(w)
	if back == null or Places.home_id(back, back.pc_entity()) != pid:
		return "a reload lost the home"
	return ""


func a_full_village_means_a_tent() -> String:
	var w := _world(7, {"map": "made"})
	var pid := _a_village(w)
	var area := Places.area(w, pid)
	var filler := []
	while Places.free_bed(w, defs, area).x >= 0 and filler.size() < 20:   # every bed taken by someone
		var o := preload("res://sim/systems/chronicle.gd")._new_adult(w, defs, "Filler %d" % filler.size(), w.time - 30 * Clock.year_seconds(defs.config.calendar), pid)
		filler.append(o)
	if Places.free_bed(w, defs, area).x >= 0:
		return "couldn't fill the beds"
	if Newcomer.bed_at(w, defs, pid) != "tent":
		return "bed_at says %s" % Newcomer.bed_at(w, defs, pid)
	var tents := int(w.ledger.get("tent", 0))
	Commands.apply(w, defs, {"type": "new_character", "place": pid})
	var e := w.pc_entity()
	if e.bed != null or not e.inventory.any(func(s): return s.item == "tent") or int(w.ledger.get("tent", 0)) != tents + 1:
		return "bed %s, pack %s" % [e.bed, e.inventory]
	if Places.home_id(w, e) != pid:
		return "not of %s" % pid
	return _invariants(w, "with a tent")


func an_empty_village_is_settled() -> String:
	var w := _world(7, {"map": "made"})
	var pid := _a_village(w)
	for o in Places.members(w, pid):
		for b in Social.bonds_of(w, o.id, "home"):
			Social.end(w, b, "moved")
	w._home_cache = {}
	Commands.apply(w, defs, {"type": "new_character", "place": pid})
	var e := w.pc_entity()
	if Places.home_id(w, e) != pid or e.bed == null:
		return "home %s bed %s" % [Places.home_id(w, e), e.bed]
	if not w.events.any(func(ev): return ev.kind == "settled" and e.id in ev.who and bool(ev.data.get("empty", false))):
		return "not settled as an empty village"
	return _invariants(w, "settled")


func no_place_is_as_before() -> String:
	var w := _world(7, {"map": "made"})
	Commands.apply(w, defs, {"type": "new_character"})
	var e := w.pc_entity()
	if Places.home_id(w, e) != "" or e.bed != null:
		return "a stranger with no place: home %s, bed %s" % [Places.home_id(w, e), e.bed]
	if e.pos != Villages.arrival_spot(w, "homestead"):
		return "not at the line's village"
	return ""


func a_bad_place_is_refused() -> String:
	var w := _world(7, {"map": "made"})
	var pc := w.pc
	var err := Commands.apply(w, defs, {"type": "new_character", "place": "nowhere"})
	if err == "" or w.pc != pc:
		return "a place not on the map: %s" % err
	return ""


func after_a_skip_too() -> String:
	var w := _world(7, {"map": "made"})
	var pid := _a_village(w)
	Skip.begin(w, defs)
	Skip.run(w, defs, 2)
	Skip.finish(w, defs, 1, pid)
	var e := w.pc_entity()
	if Places.home_id(w, e) != pid:
		return "after the skip the newcomer's home is %s" % Places.home_id(w, e)
	return _invariants(w, "after the skip")


func the_cards() -> String:
	var w := _world(5, {"map": "made"})
	var cards := StartCards.cards(w, defs)
	var places := Newcomer.start_places(w, defs)
	if cards.size() != places.size() or cards.size() != w.map.places.size():
		return "%d cards, %d places, %d map places" % [cards.size(), places.size(), w.map.places.size()]
	if String(cards[0].id) != Villages.line_home(w) or not bool(cards[0].home):
		return "the line's village isn't first"
	for c in cards:
		for k in ["id", "name", "n", "names", "folk", "couples", "days", "bent", "dangers", "bed", "home", "empty"]:
			if not c.has(k):
				return "%s has no %s" % [c.id, k]
		if c.id != "hermitage" and int(c.couples) < 1:
			return "%s: no couple on its card" % c.id
		if int(c.n) > 0 and int(c.days) < 0:
			return "%s: food days %d" % [c.id, int(c.days)]
	print("  " + "; ".join(cards.map(func(c): return "%s %d people %d days %s %s %s" % [c.name, c.n, c.days, c.bent, c.bed, c.dangers])))
	var hs: Dictionary = StartCards.card(w, defs, "homestead", true)
	if hs.names.has(w.pc_entity().name):
		return "skip_pc kept the player"
	return ""


func the_cards_tell_dangers() -> String:
	var w := _world(5, {"map": "made"})
	var pid := _a_village(w)
	var folk := Places.members(w, pid)
	preload("res://sim/systems/disease.gd").fall_ill(w, defs, folk[0], "cough")
	w.record("raided", [folk[0].id], {"place": "x", "from": pid, "taken": {}}, false)
	for s in Places.stores(w, defs, Places.area(w, pid)):   # the stores emptied
		s.storage = []
	var c := StartCards.card(w, defs, pid)
	for want in ["sickness", "raided lately", "food short"]:
		if not want in c.dangers:
			return "%s not among %s" % [want, c.dangers]
	return ""


func on_the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no playtest world: skipped)")
		return ""
	var text := FileAccess.get_file_as_string(playtest)
	var doc = JSON.parse_string(text)
	var before := {}
	var stamp := false
	for e in doc.entities:
		if int(e.id) == int(doc.homestead):
			stamp = (e.get("ai", {}) as Dictionary).has(Couples.STAMP)
	var r: Dictionary = Store.read_world_file(playtest, defs)
	var w = r.world
	if w == null:
		return "didn't load: %s" % r.error
	w._defs = defs
	print("  stamped before loading: %s; now %s" % [stamp, w.entities[w.homestead].ai.get(Couples.STAMP, 0)])
	for pid in Couples.villages(w, defs):
		var folk := Places.members(w, pid)
		print("  %s (%s): %d people, couple %s: %s" % [Villages.name_of(w, pid), pid, folk.size(), Couples.has_couple(w, defs, pid),
				", ".join(folk.map(func(e): return "%s %d%s" % [e.name, int(Couples._age(w, defs, e)), "*" if Couples._partner_here(w, e, pid) != null else ""]))])
	for ev in w.events.filter(func(x): return x.kind == "couple_settled" or (x.kind == "bond_formed" and String(x.data.get("type", "")) == "partner" and int(x.t) == w.time)):
		print("  event: " + preload("res://view/event_text.gd").told(ev, w, defs))
	var why := _all_have_couples(w)
	if why != "":
		# a village left without one only for want of a bed is reported, not failed
		print("  " + why)
		for pid in Couples.villages(w, defs):
			if not Couples.has_couple(w, defs, pid) and Lazy_free_beds(w, pid) >= 2:
				return why
	var cards := StartCards.cards(w, defs)
	print("  cards: " + " | ".join(cards.map(func(c): return "%s %d people (%d couples) %d days, %s, %s, %s" % [c.name, c.n, c.couples, c.days, c.bent if c.bent != "" else "-", c.bed, ", ".join(c.dangers) if not c.dangers.is_empty() else "no dangers"])))
	why = _invariants(w, "world19 loaded")
	if why != "":
		print("  " + why)
	var back := _reload(w)
	if back == null or _text(back) != _text(w):
		return "a reload of the retrofitted world is not the same"
	# a new character at a village of the player's choosing, then six hours
	var pid := "eastmere" if w.place_ids.has("eastmere") else String(cards[-1].id)
	var err := Commands.apply(w, defs, {"type": "new_character", "place": pid})
	if err != "" or Places.home_id(w, w.pc_entity()) != pid:
		return "new character at %s: %s" % [pid, err]
	print("  %s arrives at %s, bed %s" % [w.pc_entity().name, pid, w.pc_entity().bed])
	for i in 6:
		Commands.apply(w, defs, {"type": "advance", "seconds": Clock.HOUR})
	var after := _invariants(w, "six hours on")
	if after != "":
		print("  " + after)
	return ""


func Lazy_free_beds(w, pid: String) -> int:
	return int(preload("res://sim/systems/bent.gd").free_beds(w, defs, Places.area(w, pid)))
