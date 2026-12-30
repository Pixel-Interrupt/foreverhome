extends SceneTree
## 1.3 (belonging_hardens; the designer: "yeah let belonging harden over time"; solitary_trait: "don't
## make solitude a life aim but maybe make it a trait? could be interesting"). Belonging hardens its
## own way (Hardening: days of loneliness got used to, `ai.bel_hard`, hold a floor under it), and the
## solitary trait hardens faster, starts part-way, and pays for company.
## - a_lone_person_eases_over_a_season_or_two: alone, the floor climbs out of Isolated within a
##   season and past Lonely within two, and belonging itself follows it up.
## - it_never_hardens_past_just_above_lonely: however long alone, the floor stops just above Lonely's
##   top, and belonging settles there: not Lonely, not more.
## - living_among_people_fades_it: with friends about, the hardening fades away again.
## - the_day_step_hardens_alike: a skip (belonging worked out every SLOW_EVERY days) hardens a month
##   alone as live days do.
## - a_solitary_person_hardens_faster: the solitary start part-way and are fully hardened within a
##   season; someone else is not; their company fades it no lower than where they started.
## - a_crowded_house_wears_on_the_solitary: a full house, or a lot of talk lately, leaves the solitary
##   a "crowded" moodlet, worse the more crowded; nobody else; and nothing when it isn't crowded.
## - solitary_is_drawn_rarely_and_reshuffles_nobody: by the id's hash, the two traits are the same as
##   before 1.3 for everyone but about one in draw_every, whose second becomes solitary (never beside
##   caring, its opposite).
## - the_player_grows_solitary_alone: days alone are the player's way to the trait (Nature).
## - old_saves_load_with_no_hardening: the newest save fixture loads with nobody hardened, nobody's
##   drawn traits changed, and nobody solitary.
## tests/test_belong130.py runs it.
##   godot --headless --path game --script res://tools/check_belong130.gd -- --fixtures <abs path> [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Hardening := preload("res://sim/systems/hardening.gd")
const Traits := preload("res://sim/systems/traits.gd")
const Nature := preload("res://sim/systems/nature.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-06-01T00:00:00Z"

var defs: Defs
var fixtures := ""
var c: Dictionary        # belonging's change block
var lonely_at := 0.0     # Lonely's top
var top := 0.0           # the floor's highest: just above Lonely


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args: Dictionary = Args.parse()
	fixtures = String(args.get("fixtures", ""))
	var only := String(args.get("only", ""))
	var d: Dictionary = defs.get_def("needs", "belonging")
	c = d.change
	lonely_at = float(d.stages[0].at_or_below)
	top = lonely_at + float(Hardening.bel_cfg(defs).above)
	var failed := 0
	for name in ["a_lone_person_eases_over_a_season_or_two", "it_never_hardens_past_just_above_lonely",
			"living_among_people_fades_it", "the_day_step_hardens_alike", "a_solitary_person_hardens_faster",
			"a_crowded_house_wears_on_the_solitary", "solitary_is_drawn_rarely_and_reshuffles_nobody",
			"the_player_grows_solitary_alone", "old_saves_load_with_no_hardening"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A world with the player alone (no villagers, and no home place: a place to call home gives
## belonging of itself), company giving them nothing.
func _lone(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, false)
	w._defs = defs
	var pc = w.pc_entity()
	pc.ai.erase("fit")
	pc.ai.erase("land_fit")
	var kept := []
	for b in w.bonds:
		var other: int = int(b.b) if int(b.a) == pc.id else (int(b.a) if int(b.b) == pc.id else -1)
		if other >= 0 and w.entities.has(other) and w.entities[other].kind == "place":
			continue
		kept.append(b)
	w.bonds = kept
	w.touch_bonds()
	w._home_cache.clear()
	w._roster = {}
	return w


func _people(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true)
	w._defs = defs
	w.checks = true
	return w


func _days(w: World, n: int) -> void:
	for i in n:
		w.time += Clock.DAY
		Hardening.day(w, defs)


## `hours` of needs for `e`, the others kept full: where belonging settles.
func _settle(w: World, e, hours: int) -> void:
	for i in hours:
		for n in defs.ids("needs"):
			if n != "belonging":
				e.needs[n] = 100.0
		e.health = 100.0
		Needs.tick(w, defs, e, int(Clock.HOUR))


func _company(w: World, e) -> float:
	return Needs.company_goal(w, defs, e, "belonging", c)


func a_lone_person_eases_over_a_season_or_two() -> String:
	var w := _lone()
	var pc = w.pc_entity()
	if _company(w, pc) > lonely_at:
		return "alone, company should leave the player Lonely (it gives %.1f)" % _company(w, pc)
	if Hardening.bel_floor(defs, pc) != 0.0 or pc.ai.has(Hardening.BEL):
		return "nobody starts hardened"
	pc.needs["belonging"] = 0.0
	var season := int(defs.config.calendar.season_days)
	_days(w, season)
	var f1 := Hardening.bel_floor(defs, pc)
	var isolated := float(defs.get_def("needs", "belonging").stages[1].at_or_below)
	if f1 <= isolated:
		return "a season alone should lift the floor out of Isolated (%.1f)" % f1
	if f1 > lonely_at:
		return "one season should not yet be enough to leave Lonely behind (%.1f): slower than cold" % f1
	_settle(w, pc, 48)
	if float(pc.needs.belonging) < f1 - 0.5:
		return "belonging should come up to the floor (%.1f against %.1f)" % [float(pc.needs.belonging), f1]
	_days(w, season)
	var f2 := Hardening.bel_floor(defs, pc)
	if f2 <= lonely_at:
		return "two seasons alone should lift the floor past Lonely (%.1f)" % f2
	if Hardening.words(defs, pc, "belonging") == "":
		return "the Belonging sheet should say they are used to their own company"
	print("   floor after one season alone %.1f, after two %.1f; belonging %.1f" % [f1, f2, float(pc.needs.belonging)])
	return ""


func it_never_hardens_past_just_above_lonely() -> String:
	var w := _lone()
	var pc = w.pc_entity()
	pc.needs["belonging"] = 0.0
	_days(w, 200)
	if int(pc.ai.get(Hardening.BEL, 0)) != int(Hardening.bel_cfg(defs).full_days):
		return "the days got used to should stop at full_days (%s)" % str(pc.ai.get(Hardening.BEL))
	var f := Hardening.bel_floor(defs, pc)
	if absf(f - top) > 0.001:
		return "the floor should stop just above Lonely (%.2f, not %.2f)" % [f, top]
	_settle(w, pc, 60)
	var b := float(pc.needs.belonging)
	if b > top + 0.01 or b <= lonely_at:
		return "belonging should settle just above Lonely (%.2f)" % b
	if not Needs.stage_of(defs, pc, "belonging").is_empty():
		return "fully hardened, a hermit is no longer Lonely"
	if not Needs.well_of(defs, pc, "belonging").is_empty():
		return "a hermit is not among friends"
	print("   after 200 days alone: floor %.1f, belonging %.1f" % [f, b])
	return ""


func living_among_people_fades_it() -> String:
	var w := _people()
	var e = w.pc_entity()
	e.ai[Hardening.BEL] = int(Hardening.bel_cfg(defs).full_days)
	var friends := 0
	for id in w.entity_ids():
		var o = w.entities[id]
		if o != e and o.kind == "person" and o.alive and friends < 2:
			w.opinions[Vector2i(e.id, o.id)] = 80.0
			friends += 1
	if _company(w, e) <= lonely_at:
		return "with two friends, company should meet belonging (%.1f)" % _company(w, e)
	var f0 := Hardening.bel_floor(defs, e)
	_days(w, 5)
	var f1 := Hardening.bel_floor(defs, e)
	if f1 >= f0:
		return "days among friends should fade it (%.1f then %.1f)" % [f0, f1]
	_days(w, 30)
	if e.ai.has(Hardening.BEL) or Hardening.bel_floor(defs, e) != 0.0:
		return "a month among friends should fade it away (%s)" % str(e.ai.get(Hardening.BEL))
	if Hardening.words(defs, e, "belonging") != "":
		return "faded, the sheet says nothing"
	print("   floor %.1f fully hardened, %.1f after five days among friends, then none" % [f0, f1])
	return ""


func the_day_step_hardens_alike() -> String:
	var live := _lone()
	var skip := _lone()
	skip.skipping = true
	_days(live, 30)
	_days(skip, 30)
	var a := int(live.pc_entity().ai.get(Hardening.BEL, 0))
	var b := int(skip.pc_entity().ai.get(Hardening.BEL, 0))
	if a != 30 or b != 30:
		return "a month alone should be a month got used to, live and in a skip (%d, %d)" % [a, b]
	_days(skip, 1)
	return ""


func _solitary(e) -> void:
	var other := "steady"
	e.ai["traits"] = [other, "solitary"]


func a_solitary_person_hardens_faster() -> String:
	var tb: Dictionary = Traits.def_of(defs, "solitary").get("belonging", {})
	if tb.is_empty():
		return "the solitary trait should have its belonging block"
	var w := _lone()
	var plain := _lone()
	var pc = w.pc_entity()
	_solitary(pc)
	if not Traits.has(defs, pc, "solitary"):
		return "setup: should be solitary"
	var f0 := Hardening.bel_floor(defs, pc)
	if f0 <= 0.0 or Hardening.bel_floor(defs, plain.pc_entity()) != 0.0:
		return "the solitary start part-way hardened, nobody else (%.1f)" % f0
	var season := int(defs.config.calendar.season_days)
	_days(w, season)
	_days(plain, season)
	var fs := Hardening.bel_floor(defs, pc)
	var fp := Hardening.bel_floor(defs, plain.pc_entity())
	if absf(fs - top) > 0.001:
		return "a season alone should harden the solitary fully (%.1f)" % fs
	if fp >= fs:
		return "someone else hardens slower (%.1f against %.1f)" % [fp, fs]
	# Among people it fades, never below where they started.
	pc.ai["fit"] = 100   # (sharing the village's view in full: company meets belonging)
	if _company(w, pc) <= lonely_at:
		return "setup: company should meet belonging (%.1f)" % _company(w, pc)
	_days(w, 60)
	if absf(Hardening.bel_floor(defs, pc) - f0) > 0.001:
		return "among people, the solitary's hardening fades back to where they started (%.1f, not %.1f)" % [Hardening.bel_floor(defs, pc), f0]
	print("   solitary: floor %.1f at first, %.1f after a season alone; anyone else %.1f" % [f0, fs, fp])
	return ""


func _crowd_of(e) -> int:
	for ml in e.moodlets:
		if String(ml.why) == Hardening.CROWD_WHY:
			return int(ml.value)
	return 0


func a_crowded_house_wears_on_the_solitary() -> String:
	var w := _people()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var others := []
	for id in w.entity_ids():
		var o = w.entities[id]
		if o != pc and o.kind == "person" and o.alive and not o.ai.has("trader"):
			others.append(o)
	if others.size() < 6:
		return "setup: need six others (%d)" % others.size()
	var solo = others[0]
	var plain = others[1]
	_solitary(solo)
	plain.ai["traits"] = ["steady", "bold"]
	for e in [solo, plain]:
		w._home_cache[e.id] = home
		e.ai.erase(Social.TALK_KEY)
	w._roster = {}
	# Not crowded: a small house, a quiet day.
	for o in others.slice(2):
		w._home_cache[o.id] = "elsewhere"
	for o in w.living_people():
		if o != solo and o != plain and o != pc and Places.home_id(w, o) == home:
			w._home_cache[o.id] = "elsewhere"
	w._roster = {}
	var n0 := Needs.housemates(w, solo)
	_days(w, 1)
	if _crowd_of(solo) != 0:
		return "with %d housemates and no talk, nothing wears on them (%d)" % [n0, _crowd_of(solo)]
	# A full house: two more than a few.
	for o in others.slice(2, 2 + int(Traits.def_of(defs, "solitary").belonging.crowd_housemates)):
		w._home_cache[o.id] = home
	w._roster = {}
	var n1 := Needs.housemates(w, solo)
	if n1 <= int(Traits.def_of(defs, "solitary").belonging.crowd_housemates):
		return "setup: the house should be crowded (%d)" % n1
	_days(w, 1)
	var m1 := _crowd_of(solo)
	if m1 >= 0:
		return "a crowded house should wear on the solitary (%d housemates)" % n1
	if _crowd_of(plain) != 0:
		return "a crowded house wears only on the solitary"
	# And a lot of talk lately on top: worse.
	solo.ai[Social.TALK_KEY] = [Clock.day(w.time), 900]
	plain.ai[Social.TALK_KEY] = [Clock.day(w.time), 900]
	_days(w, 1)
	var m2 := _crowd_of(solo)
	if m2 >= m1:
		return "a lot of talk on top should wear more (%d, then %d)" % [m1, m2]
	if m2 < -int(Traits.def_of(defs, "solitary").belonging.crowd_most):
		return "never more than crowd_most (%d)" % m2
	if _crowd_of(plain) != 0:
		return "talk wears only on the solitary"
	if Needs.mood(defs, solo) >= Needs.mood(defs, plain) + 0.001 and solo.needs == plain.needs:
		return "the moodlet should take from their mood"
	print("   solitary in a house of %d: %d to mood; with a lot of talk too: %d" % [n1 + 1, m1, m2])
	return ""


func solitary_is_drawn_rarely_and_reshuffles_nobody() -> String:
	var every := int(Traits.def_of(defs, "solitary").get("draw_every", 0))
	if every <= 0:
		return "solitary should be drawn for one in draw_every"
	var ids := []
	for t in Traits.list(defs):
		if int(t.get("draw_every", 0)) <= 0:
			ids.append(String(t.id))
	var n := 2400
	var solos := 0
	for i in n:
		var id := i + 1
		var h: int = absi(id * 2654435761 + 40503)
		var first: String = ids[h % ids.size()]
		var opp := String(Traits.def_of(defs, first).get("opposite", ""))
		var rest := []
		for x in ids:
			if x != first and x != opp:
				rest.append(x)
		var second: String = rest[(h / 7) % rest.size()]
		var e := {"id": id, "ai": {}, "kind": "person"}
		var got: Array = Traits.of(defs, e)
		if got == [first, second]:
			continue
		if got[0] == first and got[1] == "greedy":
			continue   # (1.5: the other rare one, drawn the same way)
		if got[0] != first or got[1] != "solitary":
			return "id %d: %s, before 1.3 %s: only the second may change, and only to solitary" % [id, str(got), str([first, second])]
		if first == "caring":
			return "id %d: solitary beside caring, its opposite" % id
		solos += 1
	var share := float(solos) / float(n)
	if share < 0.5 / float(every) or share > 1.5 / float(every):
		return "about one in %d should be solitary (%.3f)" % [every, share]
	print("   %d of %d drawn solitary (%.1f%%); everyone else as before" % [solos, n, share * 100.0])
	return ""


func the_player_grows_solitary_alone() -> String:
	var w := _lone()
	var pc = w.pc_entity()
	if not Nature.earned(pc):
		return "setup: the player earns their nature"
	_days(w, 20)
	Nature.update(w, defs, pc)
	if not Traits.has(defs, pc, "solitary"):
		return "twenty days alone should make the player solitary (%s; marks %s)" % [str(pc.ai.get("traits")), str(pc.ai.get(Nature.MARKS))]
	return ""


func old_saves_load_with_no_hardening() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var path := fixtures.path_join("v17_cylinder.json")
	var raw := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(raw)
	if not parsed is Dictionary:
		return "can't read " + path
	var r := Store.read_world_file(path, defs)
	if r.world == null:
		return str(r.error)
	var w: World = r.world
	var saved := {}   # id -> the traits the save kept
	for ed in parsed.get("entities", []):
		if ed is Dictionary and ed.get("ai", {}) is Dictionary and ed.get("ai", {}).has("traits"):
			saved[int(ed.id)] = ed.ai.traits
	var people := 0
	for e in w.living_people():
		if e.kind != "person":
			continue
		people += 1
		if e.ai.has(Hardening.BEL):
			return "%s loaded hardened" % e.name
		if saved.has(int(e.id)):
			if str(Traits.of(defs, e)) != str(saved[int(e.id)]):
				return "%s's traits changed on load: %s, saved %s" % [e.name, str(Traits.of(defs, e)), str(saved[int(e.id)])]
			if Hardening.bel_floor(defs, e) != 0.0:
				return "%s starts with a floor under belonging" % e.name
	if people == 0:
		return "setup: the fixture should have people"
	print("   %d people loaded, %d with traits kept from the save, none hardened" % [people, saved.size()])
	return ""
