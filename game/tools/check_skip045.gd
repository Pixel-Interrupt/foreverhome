extends SceneTree
## 0.45, skipping ahead (the player's notes from playing 0.43): the confirm says how long a
## century takes; the skip screen is a fixed window of the newest lines and a panel of the
## homestead's totals, nothing that scrolls or grows; the commentary is the homestead's own,
## with sowing, harvests and things made folded a line a season (the history screen folds
## harvests too); a grown child or a migrant arrives at home, under a roof, dressed for the
## season, and lives through the winter night that used to kill them; names are never a
## living person's, an unborn child's or a parent's, from lists several times deeper.
## tests/test_skip045.py runs it.
##   godot --headless --path game --script res://tools/check_skip045.gd [-- --export /abs/x.json]
## With --export (the player's world), five years of it are skipped through the commentary and
## the lines printed.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Social := preload("res://sim/systems/social.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")
const SkipStory := preload("res://view/skip_story.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in [
			# 1, 2. (0.80: the skip button, its confirm and screen are gone; the story stays, the history's)
			"the_commentary_window_stays_small_through_years",
			# 3. the commentary
			"routine_work_is_a_line_a_season", "only_the_homesteads_doings_are_told", "the_tally_counts_the_homestead",
			"the_history_folds_harvests_by_season",
			# 4. arriving
			"a_grown_child_home_in_midwinter_lives", "arrivals_dress_from_the_household_store",
			"strangers_in_the_cold_bring_a_cloak", "summer_arrivals_bring_nothing_extra",
			# 5. names
			"the_name_lists_are_deep", "names_dodge_the_living_and_the_unborn", "a_name_is_one_draw",
			"many_children_and_no_twins"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	var export_path := String(Args.parse().get("export", ""))
	if export_path != "":
		_from_export(export_path)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _to_season(w: World, season: String, into_days := 5) -> void:
	var cal: Dictionary = defs.config.calendar
	while Clock.season(w.time, cal) != season or Clock.day_of_season(w.time, cal) < into_days:
		w.time += Clock.DAY


## Every fire burning for days, and a store with a month's food: the arrival's own fate is
## what's measured, not the household's.
func _keep_house(w: World) -> void:
	for s in w.structures:
		if defs.get_def("structures", s.type).has("burns"):
			s.fuel = 300.0
	w.index_structures(defs)
	var store = Places.store(w, defs, _who(w, "Hale"), Places.area(w, "homestead"))
	Inventory.add(store.storage, "dried_berries", 120)
	w.ledger_change("dried_berries", 120)
	Inventory.add(store.storage, "firewood", 60)
	w.ledger_change("firewood", 60)


func _fill_beds(w: World) -> int:
	var area := Places.area(w, "homestead")
	var n := 0
	while Places.free_bed(w, defs, area).x >= 0 and n < 30:
		Chronicle._new_adult(w, defs, "Lodger %d" % n, w.time - 30 * Clock.year_seconds(defs.config.calendar), "homestead")
		n += 1
	return n


func _arrive_child(w: World, name: String):
	w.pending.append({"name": name, "born": w.time - 18 * Clock.year_seconds(defs.config.calendar), "parents": [_who(w, "Hale").id], "home": "homestead", "arrive": w.time, "people": ""})
	Chronicle._arrivals(w, defs)
	return _who(w, name)


func _dwelling_at(w: World, pos: Vector2i) -> bool:
	var s = w.structure_at(pos)
	return s != null and int(defs.get_def("structures", s.type).get("capacity", 0)) > 0


func _ins(e) -> float:
	return Needs.carried_property(defs, e, "insulation")


func _food(e) -> int:
	var n := 0
	for st in e.inventory:
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			n += int(st.qty)
	return n


## A field standing at the homestead, so its routine work shows.
func _field(w: World) -> void:
	var area := Places.area(w, "homestead")
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if Lazy_building().placement_problem(w, defs, "field", Vector2i(x, y)) == "":
				w.add_structure(defs, "field", Vector2i(x, y))
				return


func Lazy_building():
	return load("res://sim/systems/building.gd")


# --- 2. the story (0.80: the skip screen that showed it is gone) -----------------------------------

## Through five years of a world with a field at home: the kept lines never pass KEEP, no
## line is a single harvest, and the season lines' sowing is every sowing the homestead did
## (counted day by day against the log, so the purge never hid one from the screen's cursor).
func the_commentary_window_stays_small_through_years() -> String:
	var w := _world(11)
	_field(w)
	Skip.begin(w, defs)
	var story := SkipStory.new()
	story.start(w, defs)
	var ref := {"cursor": w.events.size(), "purged": w.events_purged, "sowed": 0, "brought": 0}
	var home := story.home
	var days := 5 * Clock.year_days(defs.config.calendar)
	var done := 0
	var chunk := 1
	while done < days:
		var n := mini(chunk, days - done)
		Skip.run(w, defs, n, func(_d):
			ref.cursor -= w.events_purged - ref.purged
			ref.purged = w.events_purged
			for i in range(maxi(int(ref.cursor), 0), w.events.size()):
				var ev = w.events[i]
				if ev.kind in ["sowed", "harvested"] and w.entities.has(int(ev.who[0])) and String(ev.data.get("of", Places.home_id(w, w.entities[int(ev.who[0])]))) == home:
					if ev.kind == "sowed":
						ref.sowed += 1
					else:
						for k in ev.data.made:
							ref.brought += int(ev.data.made[k])
			ref.cursor = w.events.size())
		done += n
		story.pump(w, defs)
		if story.lines.size() > SkipStory.KEEP:
			return "the story keeps %d lines (at most %d)" % [story.lines.size(), SkipStory.KEEP]
		for l in story.lines:
			if String(l.text).contains(" harvested the "):
				return "a single harvest shouldn't be a line: %s" % l.text
		chunk = chunk % SkipStory.MAX_DAYS_A_PUMP + 7   # 1, 8, 15 ... 36, 3, ...: every size of frame
	print("  five years with a field: sowed %d (story %d), brought in %d (story %d); %s" % [ref.sowed, story.tally.sown, ref.brought, story.tally.brought_in, story.lines.slice(-3).map(func(l): return l.text)])
	if ref.sowed == 0:
		return "the homestead's field should have been sown in five years"
	# (0.50.1: both read whose home a sowing was for from the event itself)
	if int(story.tally.sown) != int(ref.sowed) or int(story.tally.brought_in) != int(ref.brought):
		return "the story should count every sowing and harvest at home: sowed %d / %d, brought in %d / %d" % [story.tally.sown, ref.sowed, story.tally.brought_in, ref.brought]
	return ""


# --- 3. the commentary ----------------------------------------------------------------------

func _story_world() -> World:
	var w := _world()
	_to_season(w, "spring", 2)
	return w


func routine_work_is_a_line_a_season() -> String:
	var w := _story_world()
	var story := SkipStory.new()
	story.start(w, defs)
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	for i in 5:
		w.record("sowed", [hale.id], {"crop": "barley", "field": 900 + i})
	w.record("sowed", [tamsin.id], {"crop": "turnip", "field": 905})
	w.record("sowed", [tamsin.id], {"crop": "turnip", "field": 906})
	w.record("made", [tamsin.id], {"process": "weave_reed_cape", "made": {"reed_cape": 1}})
	w.time += 15 * Clock.DAY   # summer
	w.record("harvested", [hale.id], {"crop": "turnip", "field": 905, "made": {"turnip": 40, "turnip_seed": 3}, "neglect": 0}, true)
	w.record("harvested", [tamsin.id], {"crop": "turnip", "field": 906, "made": {"turnip": 35}, "neglect": 0}, true)
	w.time += 15 * Clock.DAY   # autumn
	story.pump(w, defs)
	var texts: Array = story.lines.map(func(l): return String(l.text))
	if texts.size() != 2:
		return "a spring's sowing and a summer's harvest are two lines: %s" % [texts]
	if not texts[0].begins_with("Spring: sowed 5 fields of barley and 2 of turnip") or not texts[0].contains("made 1 reed cape"):
		return "the spring line: %s" % texts[0]
	if not texts[1].begins_with("Summer: brought in 75 turnip"):
		return "the summer line: %s" % texts[1]
	if story.lines.any(func(l): return int(l.year) != Clock.year(w.time, defs.config.calendar)):
		return "each line carries its year"
	return ""


func only_the_homesteads_doings_are_told() -> String:
	var w := _story_world()
	var story := SkipStory.new()
	story.start(w, defs)
	var hale = _who(w, "Hale")
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	w.record("sowed", [orrin.id], {"crop": "barley", "field": 901})
	w.record("harvested", [bree.id], {"crop": "barley", "field": 902, "made": {"barley": 90}, "neglect": 0}, true)
	w.record("born", [orrin.id, bree.id], {"name": "Elsewhere", "place": "brackenford"}, true)
	w.record("died", [orrin.id], {"cause": "old_age", "stage": ""}, true)
	Social.form(w, "friend", orrin.id, bree.id)
	w.record("born", [hale.id, _who(w, "Tamsin").id], {"name": "Ours", "place": "homestead"}, true)
	Social.form(w, "friend", hale.id, _who(w, "Tamsin").id)
	w.time += 20 * Clock.DAY
	story.pump(w, defs)
	var texts: Array = story.lines.map(func(l): return String(l.text))
	for t in texts:
		if t.contains("Orrin") or t.contains("Bree"):
			return "Brackenford's doings aren't the homestead's: %s" % [texts]
	if texts.size() != 2 or not texts[0].contains("child was born to Hale") or not texts[1].contains("Hale and Tamsin"):
		return "the homestead's birth and friendship should be told, in order: %s" % [texts]
	return ""


func the_tally_counts_the_homestead() -> String:
	var w := _story_world()
	var story := SkipStory.new()
	story.start(w, defs)
	var people: int = story.tally.people
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	w.record("born", [hale.id, tamsin.id], {"name": "X", "place": "homestead"}, true)
	w.record("born", [hale.id, tamsin.id], {"name": "Y", "place": "homestead"}, true)
	Social.form(w, "partner", hale.id, tamsin.id)
	var e = _arrive_child(w, "Comer")
	tamsin.alive = false
	w.record("died", [tamsin.id], {"cause": "old_age", "stage": ""}, true)
	w.record("left", [hale.id], {"name": "Hale", "place": "homestead"}, true)
	w.record("built", [hale.id], {"structure": 1, "type": "hut"}, true)
	w.record("learned", [hale.id, e.id], {"skill": "medicine"}, true)
	w.time += Clock.year_seconds(defs.config.calendar) + Clock.DAY
	story.pump(w, defs)
	var t: Dictionary = story.tally
	var want := {"years": 1, "born": 2, "died": 1, "came_home": 1, "left": 1, "partnered": 1, "built": 1, "learned": 1}
	for k in want:
		if int(t[k]) != int(want[k]):
			return "%s: %d, not %d (%s)" % [k, int(t[k]), int(want[k]), t]
	# One came home and one died (Hale's "left" is only an event here): the same number living.
	if int(t.people) != people or int(t.most) < int(t.people):
		return "living here: %d, was %d; most %d (%s)" % [int(t.people), people, int(t.most), t]
	return ""


func the_history_folds_harvests_by_season() -> String:
	var w := _story_world()
	var hale = _who(w, "Hale")
	var bree = _who(w, "Bree")
	var n0: int = w.events.size()   # (0.82: the history keeps only the main points: the folding is shown on a list of its own)
	w.record("harvested", [hale.id], {"crop": "turnip", "field": 905, "made": {"turnip": 40}, "neglect": 0}, true)
	w.record("bond_formed", [hale.id, bree.id], {"type": "friend"}, true)
	w.record("harvested", [hale.id], {"crop": "turnip", "field": 906, "made": {"turnip": 35}, "neglect": 0}, true)
	w.record("harvested", [bree.id], {"crop": "barley", "field": 907, "made": {"barley": 90}, "neglect": 0}, true)
	w.time += 15 * Clock.DAY
	w.record("harvested", [hale.id], {"crop": "turnip", "field": 905, "made": {"turnip": 10}, "neglect": 0}, true)
	var lines: PackedStringArray = SkipStory.history_lines(w, defs, w.events.slice(n0))
	var joined := "\n".join(lines)
	if lines.size() != 4:
		return "five history entries, three of them one season's harvests at two places, fold to four lines: %s" % joined
	if not lines[0].contains("summer") or not lines[0].contains("10 turnip"):
		return "the newest season's harvest comes first: %s" % joined
	if not joined.contains("%s brought in 75 turnip" % Places.label(w, "homestead")) or not joined.contains("Brackenford brought in 90 barley"):
		return "each place's season is one line with its sum: %s" % joined
	if joined.contains("harvested the"):
		return "no single harvests: %s" % joined
	return ""


# --- 4. arriving ---------------------------------------------------------------------------

## Playtest: "I saw a kid come home during the 100 year skip and immediately die of cold."
## Reproduced in 0.44: a grown child home in midwinter to a homestead whose beds are all
## taken was set down at the middle of the clearing and spent the day step's night out by
## the yard fire in their summer clothes: dead of cold on the first day (warmth 0, cause
## "warmth"). Now they sleep on the floor of a hut whose hearth is lit, in a cloak.
func a_grown_child_home_in_midwinter_lives() -> String:
	var w := _world()
	Skip.begin(w, defs)
	_to_season(w, "winter", 4)
	_keep_house(w)
	var lodgers := _fill_beds(w)
	var kid = _arrive_child(w, "Comer")
	if kid == null:
		return "the child should have come home"
	var area := Places.area(w, "homestead")
	if kid.bed != null:
		return "every bed was taken (%d lodgers): the test needs a bedless child" % lodgers
	if not area.has_point(kid.pos) or not _dwelling_at(w, kid.pos):
		return "they should be set down at home under a roof, not at %s" % kid.pos
	if _ins(kid) < float(defs.config.person.winter_insulation):
		return "they should come dressed for winter (insulation %.0f)" % _ins(kid)
	if _food(kid) <= 0:
		return "they should bring a little food"
	var problems := Invariants.check(w, defs)
	if not problems.is_empty():
		return "%s" % problems
	for d in 10:
		Chronicle.day(w, defs)
		if not kid.alive:
			return "dead of %s on day %d of winter at home (warmth %.0f, at %s)" % [kid.cause, d, kid.needs.warmth, kid.pos]
	print("  home in midwinter with %d lodgers in the beds: on the hut floor at %s, insulation %.0f; ten days on, warmth %.0f" % [lodgers, kid.pos, _ins(kid), kid.needs.warmth])
	return ""


func arrivals_dress_from_the_household_store() -> String:
	var w := _world()
	Skip.begin(w, defs)
	_to_season(w, "winter", 2)
	var store = Places.store(w, defs, _who(w, "Hale"), Places.area(w, "homestead"))
	Inventory.add(store.storage, "hide_cloak", 1)
	w.ledger_change("hide_cloak", 1)
	var kid = _arrive_child(w, "Comer")
	if Inventory.count(kid.inventory, "hide_cloak") != 1 or Inventory.count(store.storage, "hide_cloak") != 0:
		return "the household's cloak should be theirs to wear (%s)" % [kid.inventory]
	if Inventory.count(kid.inventory, "reed_cape") != 0:
		return "warm enough from the store, they bring no cape of their own"
	var problems := Invariants.check(w, defs)
	return "" if problems.is_empty() else "%s" % problems


func strangers_in_the_cold_bring_a_cloak() -> String:
	var w := _world()
	_to_season(w, "winter", 2)
	var e := Newcomer.arrive(w, defs)
	if Inventory.count(e.inventory, "reed_cape") != 1:
		return "a new character arriving in winter should have a cape (%s)" % [e.inventory]
	var m := Chronicle._new_adult(w, defs, "Migrant", w.time - 25 * Clock.year_seconds(defs.config.calendar), "brackenford")
	if _ins(m) < float(defs.config.person.winter_insulation):
		return "a migrant in winter should come dressed for it (%s)" % [m.inventory]
	if not Places.area(w, "brackenford").has_point(m.pos):
		return "a migrant is set down at home, not at %s" % m.pos
	var problems := Invariants.check(w, defs)
	return "" if problems.is_empty() else "%s" % problems


func summer_arrivals_bring_nothing_extra() -> String:
	var w := _world()
	_to_season(w, "summer", 2)
	var e := Newcomer.arrive(w, defs)
	var m := Chronicle._new_adult(w, defs, "Migrant", w.time - 25 * Clock.year_seconds(defs.config.calendar), "brackenford")
	for p in [e, m]:
		if Inventory.count(p.inventory, "reed_cape") != 0:
			return "nobody needs a cape in high summer (%s)" % p.name
	return ""


# --- 5. names -----------------------------------------------------------------------------

func the_name_lists_are_deep() -> String:
	var lists := {"human": defs.config.newcomers.names}
	for pid in defs.ids("peoples"):
		var n: Array = defs.get_def("peoples", pid).get("names", [])
		if not n.is_empty():
			lists[pid] = n
	var taken := {}
	var map: Dictionary = defs.maps[String(defs.config.start.map)].meta   # (0.56: the hand-made map's cast; a grown or made map's draws on these lists)
	for p in map.get("people", []):
		taken[Newcomer.name_key(String(p.name))] = "the map's %s" % p.name
	for n in map.get("passers_by", {}).get("names", []):
		taken[Newcomer.name_key(String(n))] = "a passer-by, %s" % n
	var keys := lists.keys()
	keys.sort()
	# 0.87 (playtest: "chuck in some more Irish and Scots Gaelic names... Use those names for any race"):
	# a name every list holds is the shared pool any people may bear; any other name is one people's alone
	var count := {}
	for pid in keys:
		for n in lists[pid]:
			var k := Newcomer.name_key(String(n))
			count[k] = int(count.get(k, 0)) + 1
	for pid in keys:
		var want := 150 if pid == "human" else 50
		if lists[pid].size() < want:
			return "%s names: %d, want %d or more" % [pid, lists[pid].size(), want]
		for n in lists[pid]:
			var k := Newcomer.name_key(String(n))
			var shared: bool = int(count[k]) == keys.size()
			if taken.has(k) and not (shared and String(taken[k]).begins_with("the shared ")):
				return "%s's %s is also %s" % [pid, n, taken[k]]
			taken[k] = ("the shared %s" % n) if shared else "%s's %s" % [pid, n]
	if Newcomer.name_key("Wynn") != Newcomer.name_key("Wyn") or Newcomer.name_key("Corwen, a drover") != "corwen" or Newcomer.name_key("Elowen II") != "elowen":
		return "Wyn is Wynn, Corwen is Corwen, a drover, and Elowen II is an Elowen"
	return ""


func names_dodge_the_living_and_the_unborn() -> String:
	var w := _world()
	# Wynn lives at the homestead (the map); a child named Ada is being raised away.
	w.pending.append({"name": "Ada", "born": w.time, "parents": [], "home": "homestead", "arrive": w.time + 999999, "people": ""})
	var names := ["Ada", "Wyn", "Hale", "Tom"]
	for i in 30:
		var n := Newcomer._unused_name(w, names)
		if n != "Tom":
			return "with Ada unborn and Wynn and Hale living, the only free name is Tom, not %s" % n
	if Newcomer._unused_name(w, ["Tom", "Ned"], ["Tom"]) != "Ned":
		return "never a parent's name"
	var n2 := Newcomer._unused_name(w, ["Hale"])
	if n2 != "Hale II":
		return "every name taken: a second of it (%s)" % n2
	var n3 := Newcomer._unused_name(w, ["Tom"], ["Tom"])
	if n3 != "Tom II":
		return "only a parent's name left: their second (%s)" % n3
	var bree = _who(w, "Bree")
	bree.name = "Ysolde, a tinker"
	var n4 := Newcomer._unused_name(w, ["Ysolde, a tinker"])
	if n4 != "Ysolde II, a tinker":
		return "a titled name's numeral goes with the name (%s)" % n4
	# The dead's names come back once no one living has them, and before a numeral.
	bree.alive = false
	if Newcomer._unused_name(w, ["Ysolde, a tinker", "Hale"]) != "Ysolde, a tinker":
		return "a name dies with its last bearer"
	return ""


## The same draw count whatever the names: a world's later draws don't shift with a name.
func a_name_is_one_draw() -> String:
	# [names, how many it chooses among]: two free; both living (a numeral); Wyn barred by Wynn.
	for c in [[["Tom", "Ned"], 2], [["Hale", "Orrin"], 2], [["Ada", "Ned", "Tom", "Wyn"], 3]]:
		var names: Array = c[0]
		var w := _world()
		var probe := RandomNumberGenerator.new()
		probe.seed = w.rng.seed
		probe.state = w.rng.state
		probe.randi_range(0, int(c[1]) - 1)
		Newcomer._unused_name(w, names)
		if w.rng.state != probe.state:
			return "naming from %s took other than one draw" % [names]
	return ""


func many_children_and_no_twins() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var parents := {Newcomer.name_key(hale.name): true, Newcomer.name_key(tamsin.name): true}
	var seen := {}
	var dup := PackedStringArray()
	for i in 300:   # more than the list holds: the numerals take over
		var nm := String(preload("res://sim/systems/children.gd").bear(w, defs, hale, tamsin, "homestead").name)   # 0.84: a child at home (an entity)
		if parents.has(Newcomer.name_key(nm)):
			return "child %d is named %s, after a parent" % [i, nm]
		if seen.has(nm):
			dup.append(nm)
		seen[nm] = true
		# 0.93: a child is named from its village's culture's list, so the numerals come when that list runs out
		var Tg = preload("res://sim/systems/tongues.gd")
		if i < Tg.names(defs, Tg.of_place(w, defs, "homestead")).size() - 30 and nm.contains(" "):
			return "a numeral before the list ran out: %s (child %d)" % [nm, i]
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and seen.has(e.name):
			dup.append(e.name)
	if not dup.is_empty():
		return "names given twice among the living and unborn: %s" % [dup]
	return ""


# --- the player's world ------------------------------------------------------------------------

func _from_export(path: String) -> void:
	var r: Dictionary = Store.read_world_file(path, defs)
	if r.world == null:
		print("  could not read %s: %s" % [path, r.error])
		return
	var w = r.world
	Skip.begin(w, defs)
	var story := SkipStory.new()
	story.start(w, defs)
	var t0 := Time.get_ticks_msec()
	var all := []
	var days := 5 * Clock.year_days(defs.config.calendar)
	var done := 0
	while done < days:
		var n := mini(20, days - done)
		Skip.run(w, defs, n)
		done += n
		var before: int = story.version
		story.pump(w, defs)
		if story.version != before and not story.lines.is_empty():
			var last = story.lines.back()
			if all.is_empty() or all.back() != last:
				for l in story.lines:
					if not all.has(l):
						all.append(l)
	print("  the player's world, five years in %d ms; totals %s" % [Time.get_ticks_msec() - t0, story.tally])
	for l in all:
		print("    Year %d  %s" % [int(l.year), l.text])
