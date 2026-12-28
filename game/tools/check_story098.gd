extends SceneTree
## 0.98 (legacy_story): a life's mark. Every person's lifetime record (`ai.legacy`, sim/systems/legacy.gd)
## is written as the deeds are written (World.record), the same for the player and anyone, and the life
## story opens with "Their mark" (view/legacy_text.gd): impact, not lists, at most four lines, biggest
## first, with the second-order effects read when the story is opened.
## Scenarios: a healer (the player or a villager, by the same rule) is credited, and the children those
## they healed go on to have are told; a dead healer's story keeps unfolding as they do; a killer is told
## what those they killed had done; the food brought in is told against what the village eats a day (a
## cooked meal not counted twice); a place come to is told as it stood then and stands now; a founded
## place grows from nothing; lists are capped with the oldest folded into the count; never more than
## four lines; a reload keeps it whole and the same; an older world is read from its log once (never
## twice); the cost of the tally; the designer's world.
## tests/test_story098.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...`; `-- --playtest <world.json>`.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Children := preload("res://sim/systems/children.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Legacy := preload("res://sim/systems/legacy.gd")
const LegacyText := preload("res://view/legacy_text.gd")
const LifeStory := preload("res://view/life_story.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	if only.has("--only"):
		only.erase("--only")
	for name in ["a_healer_is_credited_the_player_too", "the_healed_go_on_to_have_children", "a_dead_healers_story_keeps_unfolding",
			"a_killer_is_told_what_their_dead_had_done", "the_food_fed_the_village_days", "cooking_is_not_counted_twice",
			"a_place_come_to_then_and_now", "a_place_founded_from_nothing", "lists_are_capped", "never_more_than_four_lines",
			"it_is_the_story_s_second_part", "a_reload_keeps_it", "an_older_world_is_read_once", "the_cost", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- worlds ----------------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.time = (int(defs.config.calendar.season_days) + 2) * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _reload(w: World) -> World:
	var r = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	var w2: World = r.world
	w2._defs = defs
	return w2


func _people(w: World) -> Array:
	var out := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc:
			out.append(e)
	return out


## A grown person of the world (a newcomer at home), for scenarios that want more people than the map has.
func _someone(w: World, nm: String, home := "homestead"):
	var Newcomer = load("res://sim/systems/newcomer.gd")
	var e = Newcomer.make(w, defs, nm)
	e.name = nm
	e.pos = w.pc_entity().pos
	w.add(e)
	w._ids_cache = []
	if home != "":
		w.bonds.append({"id": w.new_id(), "type": "home", "a": e.id, "b": int(w.place_ids[home]), "since": w.time, "state": {}})
		w.touch_bonds()
		w._home_cache = {}
	return e


func _injury() -> String:
	for id in defs.ids("injuries"):
		if float(defs.get_def("injuries", id).get("treat_within_hours", 0.0)) > 0.0:
			return id
	return ""


func _treat(w: World, healer, patient) -> String:
	healer.skills["medicine"] = maxf(2.0, float(healer.skills.get("medicine", 0.0)))
	patient.pos = healer.pos + Vector2i(1, 0) if healer.pos != null else patient.pos
	var inj := _injury()
	var err := Injuries.inflict(w, defs, patient, inj)
	if err != "":
		return err
	return Injuries.treat(w, defs, healer, patient)


func _lines(w: World, id: int) -> String:
	return " | ".join(LegacyText.lines(w, defs, id))


# --- scenarios -------------------------------------------------------------------------------------

func a_healer_is_credited_the_player_too() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var folk := _people(w)
	if folk.size() < 2:
		return "too few people"
	var a = folk[0]
	var b = folk[1]
	var err := _treat(w, a, b)   # a villager heals a villager
	if err != "":
		return "treat: " + err
	err = _treat(w, pc, a)       # the player heals a villager
	if err != "":
		return "pc treat: " + err
	var la: Dictionary = Legacy.of(w, a)
	var lp: Dictionary = Legacy.of(w, pc)
	if not (la.get("h", []) as Array).has(b.id) or not (lp.get("h", []) as Array).has(a.id):
		return "not credited: %s / %s" % [la, lp]
	if Legacy.of(w, b).has("h"):
		return "the healed was credited: %s" % Legacy.of(w, b)
	var said := _lines(w, a.id)
	if not said.contains("Healed %s" % b.name):
		return "not told: " + said
	if not _lines(w, pc.id).contains("Healed %s" % a.name):
		return "the player's not told: " + _lines(w, pc.id)
	return ""


func the_healed_go_on_to_have_children() -> String:
	var w := _world()
	var folk := _people(w)
	var healer = folk[0]
	var a = _someone(w, "Ashwin")
	var b = _someone(w, "Berit")
	for p in [a, b]:
		_treat(w, healer, p)
	var before := _lines(w, healer.id)
	if before.contains("children") or before.contains("a child"):
		return "children before any: " + before
	w.time += Clock.DAY
	Children.bear(w, defs, a, b, "homestead")
	w.time += Clock.DAY
	Children.bear(w, defs, a, b, "homestead")
	var said := _lines(w, healer.id)
	if not said.contains("Healed 2 people, who went on to have two children"):
		return said
	return ""


func a_dead_healers_story_keeps_unfolding() -> String:
	var w := _world()
	var healer = _someone(w, "Maren")
	var a = _someone(w, "Ashwin")
	var b = _someone(w, "Berit")
	_treat(w, healer, a)
	healer.alive = false
	healer.died = w.time
	w.record("died", [healer.id], {"cause": "old_age"})
	var then := _lines(w, healer.id)
	w.time += 30 * Clock.DAY
	Children.bear(w, defs, a, b, "homestead")
	var now := _lines(w, healer.id)
	if then.contains("child") or not now.contains("Healed Ashwin, who went on to have a child"):
		return "%s -> %s" % [then, now]
	return ""


func a_killer_is_told_what_their_dead_had_done() -> String:
	var w := _world()
	var hero = _someone(w, "Hrolf")
	var raider = _someone(w, "Grisk", "")
	var victim = _someone(w, "Edda")
	raider.ai["raid"] = {"stage": "going", "place": "homestead"}
	w.record("raided", [raider.id], {"place": "", "from": "homestead", "taken": {"coin": 5, "roots": 12}})
	w.record("killed", [raider.id, victim.id], {"victim": victim.id, "animal": ""})
	victim.alive = false
	w.record("killed", [hero.id, raider.id], {"victim": raider.id, "animal": ""})
	raider.alive = false
	var said := _lines(w, hero.id)
	if not said.contains("Killed Grisk, who had slain one person and carried off 5 coin and 12 goods"):
		return said
	if not _lines(w, raider.id).contains("Carried off 5 coin and 12 goods in raids and thefts"):
		return "the raider's own: " + _lines(w, raider.id)
	# several, mostly raiders: "raiders"
	for nm in ["Orm", "Ulf"]:
		var r = _someone(w, nm, "")
		r.ai["raid"] = {"stage": "going", "place": "homestead"}
		w.record("killed", [hero.id, r.id], {"victim": r.id, "animal": ""})
	said = _lines(w, hero.id)
	if not said.contains("Killed 3 raiders, who between them had slain one person"):
		return said
	return ""


func the_food_fed_the_village_days() -> String:
	var w := _world()
	var folk := _people(w)
	var e = folk[0]
	var raw := ""
	var per: Dictionary = Places.item_property(defs, "nutrition")
	for id in defs.ids("items"):
		if float(per.get(id, 0.0)) > 0.0 and Legacy._raw_food(defs).has(id):
			raw = id
			break
	var people := int(Places.food_days(w, defs, Places.home_id(w, e), 1.0).people)
	var day: float = Raids.per_day_food(defs) * people
	var qty := int(ceil(day * 40.0 / float(per[raw])))
	w.record("made", [e.id], {"process": "x", "made": {raw: qty}})
	var fd := int(Legacy.of(w, e).get("fd", 0))
	if fd != roundi(float(per[raw]) * qty):
		return "fd %d for %d %s" % [fd, qty, raw]
	var days := int(float(fd) / day)
	var said := _lines(w, e.id)
	var want := "fed %s for %s" % [LegacyText._where(w, Places.home_id(w, e)), LegacyText._span(days, defs.config.calendar)]
	if not said.contains(want):
		return "%s (wanted '%s', %d people)" % [said, want, people]
	return ""


func cooking_is_not_counted_twice() -> String:
	var w := _world()
	var e = _people(w)[0]
	var per: Dictionary = Places.item_property(defs, "nutrition")
	var raw: Dictionary = Legacy._raw_food(defs)
	var cooked := ""
	for id in per:
		if float(per[id]) > 0.0 and not raw.has(id):
			cooked = id
			break
	if cooked == "" or raw.is_empty():
		return "no cooked or raw food in the data"
	w.record("made", [e.id], {"process": "x", "made": {cooked: 50}})
	if Legacy.of(w, e).has("fd"):
		return "%s counted: %s" % [cooked, Legacy.of(w, e)]
	return ""


func a_place_come_to_then_and_now() -> String:
	var w := _world()
	var e = _someone(w, "Wenna", "")
	var pid := "homestead"
	var before := Legacy.snapshot(w, defs, pid)
	w.record("joined", [e.id], {"place": pid})
	w.bonds.append({"id": w.new_id(), "type": "home", "a": e.id, "b": int(w.place_ids[pid]), "since": w.time, "state": {}})
	w.touch_bonds()
	w._home_cache = {}
	var row: Array = Legacy.of(w, e).get("pl", {}).get(pid, [])
	if row.size() < 4 or int(row[1]) != int(before[0]) + 0 and int(row[1]) != int(before[0]):
		return "arrival not kept as it stood: %s vs %s" % [row, before]
	for nm in ["Aldo", "Bryn", "Cass", "Dunn"]:
		_someone(w, nm, pid)
	w.time += 5 * Clock.DAY
	var said := _lines(w, e.id)
	if said.contains("grew from"):
		return "growth told with no hand in it (nothing raised, no raids, not led): " + said
	var area := Places.area(w, pid)
	for k in 3:   # three buildings of theirs there
		var s := w.add_structure(defs, "hut", area.position + Vector2i(1 + 4 * k, 1))
		w.record("built", [e.id], {"structure": s.id, "type": "hut"})
	said = _lines(w, e.id)
	var grew := "it grew from %s to %d" % [LegacyText._people(int(row[1])), int(Legacy.snapshot(w, defs, pid)[0])]
	if not said.contains("Came to %s" % LegacyText._where(w, pid)) or not said.contains(grew) or not said.contains("they raised 3 of its buildings"):
		return "%s (wanted '%s')" % [said, grew]
	return ""


func a_place_founded_from_nothing() -> String:
	var w := _world()
	var e = _someone(w, "Fenn", "")
	var pid := ""
	for p in w.map.places:
		if String(p.id) != "homestead" and w.place_ids.has(String(p.id)):
			pid = String(p.id)
			break
	if pid == "":
		return "no other place"
	for b in w.bonds.duplicate():   # (nobody lives there: as a place left empty)
		if b.type == "home" and int(b.b) == int(w.place_ids[pid]):
			w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache = {}
	w.record("founded_village", [e.id], {"place": pid, "name": "X"})
	var row: Array = Legacy.of(w, e).get("pl", {}).get(pid, [])
	if row.size() < 4 or int(row[1]) != 0 or not (Legacy.of(w, e).get("fo", []) as Array).has(pid):
		return "not from nothing: %s" % Legacy.of(w, e)
	w.bonds.append({"id": w.new_id(), "type": "home", "a": e.id, "b": int(w.place_ids[pid]), "since": w.time, "state": {}})
	w.touch_bonds()
	w._home_cache = {}
	for nm in ["Gil", "Hob"]:
		_someone(w, nm, pid)
	var said := _lines(w, e.id)
	if not said.contains("Founded %s, now a village of 3" % LegacyText._where(w, pid)):
		return said
	return ""


func lists_are_capped() -> String:
	var w := _world()
	var healer = _someone(w, "Ilse")
	var first := -1
	for k in Legacy.MOST + 10:
		var p = _someone(w, "P%d" % k)
		if first < 0:
			first = p.id
		w.record("treated", [p.id, healer.id], {"injury": "x", "by": healer.id})
	var lg: Dictionary = Legacy.of(w, healer)
	if (lg.h as Array).size() != Legacy.MOST or int(lg.get("hn", 0)) != 10 or (lg.hd as Array).size() != Legacy.MOST or (lg.h as Array).has(first):
		return "h %d hn %d hd %d" % [(lg.h as Array).size(), int(lg.get("hn", 0)), (lg.hd as Array).size()]
	w.record("treated", [int(lg.h[0]), healer.id], {"injury": "x", "by": healer.id})   # (the same person again: once)
	if (Legacy.of(w, healer).h as Array).size() != Legacy.MOST or int(Legacy.of(w, healer).get("hn", 0)) != 10:
		return "counted twice"
	if not _lines(w, healer.id).contains("Healed %d people" % (Legacy.MOST + 10)):
		return _lines(w, healer.id)
	return ""


func never_more_than_four_lines() -> String:
	var w := _world()
	var e = _someone(w, "Joss")
	var other = _someone(w, "Kell")
	w.record("treated", [other.id, e.id], {"injury": "x", "by": e.id})
	w.record("killed", [e.id, _someone(w, "Lud").id], {"victim": -1, "animal": ""})
	w.record("raided", [e.id], {"taken": {"coin": 9}})
	w.record("taught", [e.id, other.id], {})
	w.record("took_in", [e.id, _someone(w, "Mab").id], {"place": "homestead"})
	w.record("raid_foiled", [_someone(w, "Ned").id, e.id], {"place": "homestead"})
	for k in 5:
		w.record("killed", [e.id, -1], {"victim": -1, "animal": "wolf"})
	var n := LegacyText.lines(w, defs, e.id).size()
	if n != LegacyText.MOST_LINES:
		return "%d lines: %s" % [n, _lines(w, e.id)]
	return ""


func it_is_the_story_s_second_part() -> String:
	var w := _world()
	var folk := _people(w)
	_treat(w, folk[0], folk[1])
	var secs := LifeStory.sections(w, defs, folk[0].id)
	if secs.size() < 2 or String(secs[1][0]) != "Their mark" or not " ".join(secs[1][1]).contains("Healed"):
		return str(secs.map(func(s): return s[0]))
	return ""


func a_reload_keeps_it() -> String:
	var w := _world()
	var folk := _people(w)
	_treat(w, folk[0], folk[1])
	w.record("made", [folk[0].id], {"process": "x", "made": {"roots": 30}})
	var before := JSON.stringify(Legacy.of(w, folk[0]))
	var w2 := _reload(w)
	var after := JSON.stringify(Legacy.of(w2, w2.entities[folk[0].id]))
	if before != after.replace(".0", ""):
		return "%s -> %s" % [before, after]
	var w3 := _reload(w2)
	if JSON.stringify(Legacy.of(w3, w3.entities[folk[0].id])) != after:
		return "a second reload differs"
	if _lines(w2, folk[0].id) != _lines(w, folk[0].id):
		return "told differently: %s / %s" % [_lines(w, folk[0].id), _lines(w2, folk[0].id)]
	w2.record("treated", [folk[1].id, folk[0].id], {"injury": "x", "by": folk[0].id})   # (the stamp came back: live, but still once)
	if (Legacy.of(w2, w2.entities[folk[0].id]).h as Array).size() != 1:
		return "the same person counted twice after a reload"
	return ""


func an_older_world_is_read_once() -> String:
	var w := _world()
	var folk := _people(w)
	_treat(w, folk[0], folk[1])
	w.record("made", [folk[0].id], {"process": "x", "made": {"roots": 30}})
	var want := JSON.stringify(Legacy.of(w, folk[0]))
	# as a world from before: no record, no stamp
	for id in w.entity_ids():
		w.entities[id].ai.erase(Legacy.KEY)
	w.entities[w.homestead].ai.erase(Legacy.STAMP)
	var w2 := _reload(w)
	var got := JSON.stringify(Legacy.of(w2, w2.entities[folk[0].id])).replace(".0", "")
	if got != want:
		return "seeded %s, wanted %s" % [got, want]
	var w3 := _reload(w2)
	if JSON.stringify(Legacy.of(w3, w3.entities[folk[0].id])).replace(".0", "") != want:
		return "read again on the second load"
	return ""


func the_cost() -> String:
	var w := _world()
	var e = _people(w)[0]
	var n := 20000
	var evs := [{"t": w.time, "kind": "made", "who": [e.id], "data": {"process": "x", "made": {"roots": 1}}},
		{"t": w.time, "kind": "taught", "who": [e.id, w.pc], "data": {}},
		{"t": w.time, "kind": "treated", "who": [w.pc, e.id], "data": {"by": e.id}}]
	var t2 := Time.get_ticks_usec()
	for k in n:
		w.record("chatted", [e.id, w.pc], {})
	var plain := float(Time.get_ticks_usec() - t2) / n
	w.events.resize(w.events.size() - n)
	print("  writing any event: %.2f us" % plain)
	var out := ""
	for ev in evs:
		var t0 := Time.get_ticks_usec()
		for k in n:
			Legacy.saw(w, ev)
		var us := float(Time.get_ticks_usec() - t0) / n
		print("  the tally of a %s: %.2f us" % [ev.kind, us])
		if us > 3.0 * plain:   # (the machine's speed varies: against writing an event at all)
			out += "%s %.1f us; " % [ev.kind, us]
	var t1 := Time.get_ticks_usec()
	for k in n:
		var _x: bool = Legacy.KINDS.has("chatted")
	print("  any other record: %.2f us (the lookup)" % (float(Time.get_ticks_usec() - t1) / n))
	return out


func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var d = JSON.parse_string(f.get_as_text())
	var r := Codec.from_dict(d, defs)
	if r.world == null:
		return "didn't load: %s" % [r.get("error", "")]
	var w: World = r.world
	w._defs = defs
	# how long the one-time read took
	for id in w.entity_ids():
		w.entities[id].ai.erase(Legacy.KEY)
	w.entities[w.homestead].ai.erase(Legacy.STAMP)
	var t0 := Time.get_ticks_msec()
	Legacy.recover(w, defs)
	var seed_ms := Time.get_ticks_msec() - t0
	var marked := 0
	var most := 0
	var t1 := Time.get_ticks_usec()
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person":
			continue
		var ls := LegacyText.lines(w, defs, id)
		most = maxi(most, ls.size())
		if not ls.is_empty():
			marked += 1
	var each := float(Time.get_ticks_usec() - t1) / maxf(1.0, float(w.entity_ids().size()))
	var pc = w.pc_entity()
	var secs := LifeStory.sections(w, defs, pc.id)
	var mark := ""
	for s in secs:
		if String(s[0]) == "Their mark":
			mark = " ".join(s[1])
	print("  the log read in %d ms (%d events); %d people with a mark; %.1f ms a person to tell; the player's mark: %s" % [seed_ms, w.events.size(), marked, each / 1000.0, mark])
	# (a character only lately begun has no mark yet: then none is shown, and none is asked for)
	var pc_lines := LegacyText.lines(w, defs, pc.id)
	if marked < 10 or most > LegacyText.MOST_LINES or (mark == "") != pc_lines.is_empty():
		return "marked %d, most lines %d, the player's '%s'" % [marked, most, mark]
	return ""
