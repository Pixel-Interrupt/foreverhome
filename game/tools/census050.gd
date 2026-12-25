extends SceneTree
## 0.50 (the player, after the century: "I'm not really challenged or pressured anymore"): a census
## of trouble. Runs a world for a stretch and counts every hostile thing that happens, place by
## place: raids against it (by hungry villagers, by bands of the world's own, by the
## storyteller's bands, by bands that are only ever told of), how they ended, what was taken,
## who died on each side, the storyteller's budget and what it fired, grudges formed and ended,
## help asked for and given.
##   godot --headless --path game --script res://tools/census050.gd -- \
##       --world playtest|young|fresh [--seed 5] --mode live|skip [--days 60] [--answer lapse|first|refuse]
##       [--every 60] [--json /abs/out.json]
## playtest: his day-6132 export (63 alive; Garrick set down at the homestead, as the benchmarks
## do); young: his day-120 export (Wren and four at home); fresh: a new world on --seed.
## live: the player stands at home (kept fed, warm and whole, so a census can't end by their
## death), the world runs hour by hour in its tiers; petitions are answered by --answer.
## skip: the day step (Skip.begin, Chronicle.run_days), as a century skip runs.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Store := preload("res://sim/save/store.gd")
const Places := preload("res://sim/systems/places.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Args := preload("res://tools/args.gd")

const PLAYTEST := "user://playtest/ex046/foreverhome-2026-11-19-day6132.json"
const YOUNG := "user://playtest/ex044/foreverhome-2026-11-18-day120.json"
const HOMESTEAD := Vector2i(45, 123)
const KINDS := ["raid_set_out", "raided", "raid_foiled", "band_formed", "far_band", "story", "petitioned", "petition_answered",
		"petition_lapsed", "paid_off", "demand_refused", "paid_tribute", "tribute_refused", "plea_given", "plea_refused",
		"took_in", "turned_away", "handed_over", "theft", "theft_found", "killed", "fight", "clash", "grudge_formed", "grudge_ended",
		"help_sent", "help_asked", "decided", "watch_kept", "disbanded"]

var defs: Defs
var w
var seen := 0
var purged := 0
var homes := {}      # person id -> home id as last seen (a death's side)
var raiders := {}    # person id -> true while on a raid (the side of a dead raider)
var story_bands := {}   # group id -> place it came for
var by_place := {}   # place -> counters
var totals := {}
var year := {}
var start_census := {}


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	var which := String(args.get("world", "fresh"))
	var mode := String(args.get("mode", "live"))
	var days := int(args.get("days", "60"))
	var every := int(args.get("every", "60"))
	var answer := String(args.get("answer", "lapse"))
	match which:
		"playtest", "young":
			var f := PLAYTEST if which == "playtest" else YOUNG
			if not FileAccess.file_exists(f):
				print("no export at " + f)
				quit(1)
				return
			w = Store.read_world_file(f, defs).world
			w._defs = defs
			if which == "playtest":
				var pc0 = w.pc_entity()
				pc0.pos = HOMESTEAD
				pc0.action = null
		_:
			w = World.new()
			w.found(defs, int(args.get("seed", "5")), "2026-11-21T00:00:00Z")
	w._defs = defs
	var pc = w.pc_entity()
	print("CENSUS050 world %s mode %s days %d answer %s, from day %d; player %s (home '%s')" % [which, mode, days, answer,
			Clock.day(w.time), pc.name, Places.home_id(w, pc)])
	start_census = _places_now()
	_print_places("start", start_census)
	seen = w.events.size()
	purged = w.events_purged
	_note_homes()
	var t0 := Time.get_ticks_msec()
	if mode == "skip":
		Skip.begin(w, defs)
		for d in days:
			Chronicle.day(w, defs)
			_note_homes()
			_tally()
			_day_stats()
			if (d + 1) % every == 0 or d + 1 == days:
				_report(d + 1, (Time.get_ticks_msec() - t0) / 1000.0)
	else:
		for d in days:
			for h in 24:
				Sim.run(w, defs, Clock.HOUR)
				_keep_pc(pc)
				_answer(pc, answer)
				_tally()
			_note_homes()
			_day_stats()
			if (d + 1) % 10 == 0:
				var problems := Invariants.check(w, defs)
				if not problems.is_empty():
					_inc(totals, "invariant_days")
					print("INVARIANT day %d: %s" % [Clock.day(w.time), str(problems).left(400)])
			if (d + 1) % every == 0 or d + 1 == days:
				_report(d + 1, (Time.get_ticks_msec() - t0) / 1000.0)
	_print_places("end", _places_now())
	if args.has("json"):
		var f := FileAccess.open(String(args.json), FileAccess.WRITE)
		f.store_string(JSON.stringify({"world": which, "mode": mode, "days": days, "by_place": by_place, "totals": totals,
				"start": start_census, "end": _places_now()}, "  "))
	quit(0)


## The player stays put and whole: a census mustn't end because they died.
func _keep_pc(pc) -> void:
	if not pc.alive:
		return
	for n in defs.ids("needs"):
		pc.needs[n] = 100.0
	pc.health = 100.0
	pc.hp = pc.hp_max


func _answer(pc, how: String) -> void:
	if how == "lapse" or not pc.ai.has("petition"):
		return
	var Petitions = load("res://sim/systems/petitions.gd")
	var opts: Array = Petitions.options(w, defs)
	var pick := ""
	for o in opts:
		if not bool(o.get("can", true)):
			continue
		if how == "first" and pick == "":
			pick = String(o.id)
		if how == "refuse" and String(o.id) in ["refuse", "fight", "turn_away"]:
			pick = String(o.id)
	if pick != "":
		Commands.apply(w, defs, {"type": "petition", "choice": pick})


func _note_homes() -> void:
	for e in w.living_people():
		homes[e.id] = Places.home_id(w, e)
		if e.ai.has("raid"):
			raiders[e.id] = true
	for g in Groups.groups(w):
		if g.ai.has("story") or g.ai.has("trouble"):
			story_bands[g.id] = true


func _side(id: int) -> String:
	var h := String(homes.get(id, ""))
	if raiders.has(id) or h.begins_with("group:"):
		return "raider"
	return h if h != "" else "stranger"


func _inc(d: Dictionary, k: String, by := 1) -> void:
	d[k] = int(d.get(k, 0)) + by


func _place(p: String) -> Dictionary:
	if not by_place.has(p):
		by_place[p] = {}
	return by_place[p]


func _worth(items: Dictionary) -> int:
	var t := 0.0
	for it in items:
		t += Prosperity.worth(defs, String(it)) * int(items[it])
	return roundi(t)


func _tally() -> void:
	if w.events_purged != purged:
		seen = maxi(0, seen - (w.events_purged - purged))
		purged = w.events_purged
	while seen < w.events.size():
		var ev: Dictionary = w.events[seen]
		seen += 1
		if not String(ev.kind) in KINDS and String(ev.kind) != "died" and String(ev.kind) != "bond_formed" and String(ev.kind) != "bond_ended":
			continue
		var d: Dictionary = ev.data
		var who: Array = ev.who
		match String(ev.kind):
			"raid_set_out":
				_inc(_place(String(d.get("target", "?"))), "raiders_set_out")
				if who.size() > 0:
					raiders[int(who[0])] = true
			"raided":
				var victim := String(d.get("from", "?"))
				var by := String(d.get("place", ""))
				var kind := "villager"
				if by.begins_with("group:"):
					kind = "story_band" if story_bands.has(by.substr(6).to_int()) else "band"
				if bool(d.get("told", false)):
					kind = "told_band"
				var pp := _place(victim)
				_inc(pp, "raids")
				_inc(pp, "raids_by_" + kind)
				_inc(pp, "goods_lost", _worth(d.get("taken", {})))
				_inc(totals, "raids")
				_inc(totals, "goods_lost", _worth(d.get("taken", {})))
			"raid_foiled":
				_inc(_place(String(d.get("place", "?"))), "raids_foiled")
			"died":
				var id := int(who[0]) if who.size() > 0 else -1
				var cause := String(d.get("cause", ""))
				var side := _side(id)
				if cause == "wounds":
					if side == "raider":
						_inc(totals, "raiders_killed")
					else:
						_inc(_place(side), "killed_defending")
						_inc(totals, "defenders_killed")
				_inc(_place(side if side != "raider" else "(raiders)"), "died_" + cause)
				raiders.erase(id)
			"story":
				var k := String(d.get("kind", ""))
				var at := String(d.get("place", ""))
				_inc(_place(at if at != "" else "homestead"), "story_" + k)
				_inc(totals, "story_" + k)
			"band_formed":
				_inc(totals, "bands_formed_story" if bool(d.get("story", false)) else "bands_formed")
				if bool(d.get("story", false)):
					story_bands[int(d.get("group", -1))] = true
			"bond_formed":
				if String(d.get("type", "")) == "grudge":
					_inc(totals, "grudges_formed")
			"bond_ended":
				if String(d.get("type", "")) == "grudge":
					_inc(totals, "grudges_ended")
					_inc(totals, "grudge_end_" + String(d.get("why", "")))
			_:
				var p := String(d.get("place", d.get("target", "")))
				if p != "":
					_inc(_place(p), String(ev.kind))
				_inc(totals, String(ev.kind))


## The storyteller's budget each day, per place that keeps one (the old one: the homestead's).
func _day_stats() -> void:
	for p in w.map.places:
		var pe = w.entities.get(int(w.place_ids.get(String(p.id), -1)))
		if pe == null:
			continue
		var s: Dictionary = pe.ai.get("story", pe.ai.get("trouble", {}))
		if s.is_empty():
			continue
		var pp := _place(String(p.id))
		pp["budget_last"] = float(s.get("b", 0)) / 100.0
		pp["budget_max"] = maxf(float(pp.get("budget_max", 0.0)), float(s.get("b", 0)) / 100.0)


func _places_now() -> Dictionary:
	var out := {}
	for p in w.map.places:
		var pid := String(p.id)
		var pr := Prosperity.of(w, defs, pid)
		var fd := Places.food_days(w, defs, pid, Raids.per_day_food(defs))
		out[pid] = {"people": int(pr.people), "wealth": roundi(float(pr.wealth)), "band": int(pr.band),
				"strength": snappedf(Threat.strength(w, defs, pid), 0.1), "mult": snappedf(Threat.mult(w, defs, pid), 0.01),
				"food_days": snappedf(float(fd.days), 0.1)}
	out["alive"] = w.living_people().size()
	out["day"] = Clock.day(w.time)
	return out


func _print_places(label: String, c: Dictionary) -> void:
	print("  %s day %d, %d alive" % [label, int(c.day), int(c.alive)])
	for p in w.map.places:
		print("    %s %s" % [p.id, JSON.stringify(c[String(p.id)])])


func _report(day: int, secs: float) -> void:
	print("-- after %d days (%.0f s), %d alive" % [day, secs, w.living_people().size()])
	var keys := by_place.keys()
	keys.sort()
	for p in keys:
		print("   %s %s" % [p, JSON.stringify(by_place[p])])
	print("   totals %s" % JSON.stringify(totals))
