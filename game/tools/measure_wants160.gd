extends SceneTree
## 1.6 (enough_then_craft, no_empty_errands): where people's hours go in a fed village, before and after
## the pull (systems/longing.gd). It uses only what 1.5 already had (it reads systems/longing.gd's tally
## only where there is one), so the same script measures an older checkout: give its --path and this
## file's absolute path as --script.
##   --seed S          the world (made map)
##   --skip D          days by the day step first (103: into the second year's autumn), each village-day's
##                     hours summed by the want they served, fed village-days (FED_DAYS of food a head) apart
##   --live L          then days lived hour by hour, the player a newcomer in the village with most people
##                     and enough food, kept fed; everyone in the near and hourly tiers read each hour
##   --names           with --live, each person's hours by goal
##   godot-4.8 --headless --path game --script res://tools/measure_wants160.gd -- --seed 5 --skip 103 --live 5

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Needs := preload("res://sim/systems/needs.gd")
const AI := preload("res://sim/systems/ai.gd")
const Args := preload("res://tools/args.gd")

const FED_DAYS := 15.0
const UPPER := ["purpose", "esteem", "comfort", "belonging", "safety"]

var defs: Defs
var per := 12.5


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	per = Raids.per_day_food(defs)
	var w := World.new()
	w.found(defs, int(args.get("seed", "5")), "2026-12-27T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	Skip.begin(w, defs)
	_skip(w, int(args.get("skip", "103")))
	var live := int(args.get("live", "0"))
	if live > 0:
		_live(w, live, args.has("names"))
	quit()


func _food(w, pid: String) -> float:
	return float(Places.food_days(w, defs, pid, per).days)


func _skip(w, days: int) -> void:
	AI.why_on = true
	Chronicle.tally = {}
	var got := {"fed": {}, "all": {}, "fed_n": 0, "all_n": 0, "empty": 0.0, "food_h": 0.0}
	var t0 := Time.get_ticks_msec()
	for d in days:
		AI.why_far = {}
		Chronicle.tally = {}
		var had := {}
		for p in w.map.places:
			had[String(p.id)] = [_food(w, String(p.id)), Places.members(w, String(p.id)).size()]
		Chronicle.day(w, defs)
		for pid in AI.why_far:
			if not had.has(pid) or int(had[pid][1]) == 0:
				continue
			var h: Dictionary = AI.why_far[pid]
			var fed: bool = float(had[pid][0]) >= FED_DAYS
			for k in ["all"] + (["fed"] if fed else []):
				got[k + "_n"] += int(had[pid][1])
				for want in h:
					got[k][want] = float(got[k].get(want, 0.0)) + float(h[want])
			got.food_h += float(h.get("food", 0.0))
			if float(Chronicle.tally.get(pid, 0.0)) <= 0.0:
				got.empty += float(h.get("food", 0.0))
	AI.why_on = false
	Chronicle.tally = null
	print("SKIP %d days (%.0f s), %d people: person-days %d, in fed villages %d" % [days, (Time.get_ticks_msec() - t0) / 1000.0, w.living_people().size(), got.all_n, got.fed_n])
	for k in ["fed", "all"]:
		print("  %s, hours a person a day: %s" % [k, _table(got[k], float(got[k + "_n"]))])
	print("  hours a person a day gathering food that brought nothing home: %.2f of %.2f" % [got.empty / maxf(1.0, got.all_n), got.food_h / maxf(1.0, got.all_n)])
	_needs(w, "")


func _table(h: Dictionary, n: float) -> String:
	var keys := h.keys()
	keys.sort_custom(func(a, b): return float(h[a]) > float(h[b]))
	return ", ".join(keys.map(func(k): return "%s %.2f" % [k, float(h[k]) / maxf(1.0, n)]))


## The upper needs' means, and the food in store.
func _needs(w, only: String) -> void:
	var sums := {}
	var n := 0
	for e in w.living_people():
		var h := Places.home_id(w, e)
		if e.kind != "person" or e.id == w.pc or h == "" or Places.is_group_home(h) or (only != "" and h != only):
			continue
		n += 1
		for id in UPPER:
			sums[id] = float(sums.get(id, 0.0)) + float(e.needs.get(id, 0.0))
		sums["mood"] = float(sums.get("mood", 0.0)) + float(Needs.mood(defs, e))
	var foods := []
	for p in w.map.places:
		if not Places.members(w, String(p.id)).is_empty() and (only == "" or String(p.id) == only):
			foods.append("%s %.0f" % [p.id, _food(w, String(p.id))])
	print("  means of %d people: %s; days of food a head: %s" % [n, _table(sums, n), ", ".join(foods)])


func _live(w, days: int, names: bool) -> void:
	var at := ""
	var most := 0
	for p in w.map.places:
		var n: int = Places.members(w, String(p.id)).size()
		if n > most and _food(w, String(p.id)) >= FED_DAYS:
			most = n
			at = String(p.id)
	if at == "":
		print("LIVE: no fed village")
		return
	Skip.finish(w, defs, 1, at)
	print("LIVE at %s (%d people), day %d of %s" % [at, most, Clock.day_of_season(w.time, defs.config.calendar), Clock.season(w.time, defs.config.calendar)])
	_needs(w, at)
	AI.why_on = true
	var by := {}         # goal -> hours, of the fed village's people near
	var who := {}        # name -> goal -> hours
	var reasons := {}
	var hours := 0
	var asleep_over := 0 # asleep and rested (85, where a night's sleep is no longer wanted)
	var made := {}       # person id -> {hour: true} food made
	var out := {}        # person id -> [hours on gather_food]
	var seen: int = w.events_purged + w.events.size()
	var t0 := Time.get_ticks_msec()
	for h in days * 24:
		Sim.run(w, defs, Clock.HOUR)
		var pc = w.pc_entity()
		if pc != null and pc.alive:
			for n in defs.ids("needs"):
				pc.needs[n] = maxf(float(pc.needs[n]), 60.0)
			pc.health = 100.0
		for ev in w.events.slice(maxi(0, seen - w.events_purged)):
			if String(ev.kind) == "made" and not ev.who.is_empty() and _is_food(ev.data):
				var m: Dictionary = made.get(int(ev.who[0]), {})
				m[h] = true
				made[int(ev.who[0])] = m
		seen = w.events_purged + w.events.size()
		for e in Places.members(w, at):
			if e.id == w.pc or e.kind != "person" or not e.alive or int(e.tier) >= 3:
				continue
			hours += 1
			var g := String(e.ai.get("goal", ""))
			var asleep: bool = e.action != null and String(e.action.type) == "sleep"
			if asleep:
				g = "asleep"
				if float(e.needs.rest) >= 85.0:
					asleep_over += 1
			elif g == "sleep":
				g = "to bed"
			elif not e.combat.is_empty():
				g = "fight"
			if g == "gather_food":
				var l: Array = out.get(e.id, [])
				l.append(h)
				out[e.id] = l
				var r = AI.why.get(e.id)
				if r != null:
					reasons[r[1].get_slice(":", 0) + ":" + r[1].get_slice(":", 1)] = int(reasons.get(r[1].get_slice(":", 0) + ":" + r[1].get_slice(":", 1), 0)) + 1
			by[g] = int(by.get(g, 0)) + 1
			var mine: Dictionary = who.get(e.name, {})
			mine[g] = int(mine.get(g, 0)) + 1
			who[e.name] = mine
	var wasted := 0
	for id in out:
		var m: Dictionary = made.get(id, {})
		for h in out[id]:
			if not (m.has(h - 1) or m.has(h) or m.has(h + 1) or m.has(h + 2)):
				wasted += 1
	var pd := hours / 24.0
	print("LIVED %d days (%.0f s), %.0f person-days, hours a person a day: %s" % [days, (Time.get_ticks_msec() - t0) / 1000.0, pd, _table(by, pd)])
	print("  asleep though rested %.2f, idle %.2f, out for food with nothing brought in %.2f of %.2f (why: %s)" % [asleep_over / pd, float(by.get("idle", 0)) / pd,
			wasted / pd, float(by.get("gather_food", 0)) / pd, reasons])
	_needs(w, at)
	if names:
		for k in who:
			print("  %s: %s" % [k, _table(who[k], float(days))])


func _is_food(d: Dictionary) -> bool:
	for it in d.get("made", {}):
		if float(defs.get_def("items", String(it)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			return true
	return false
