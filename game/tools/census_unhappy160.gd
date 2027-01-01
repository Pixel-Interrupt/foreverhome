extends SceneTree
## 1.6 (unhappy_village_sim; docs/WANTS_160_PLAN.md): how often most of a village is really unhappy at once,
## over skipped years on a new world's own made map: why, what goes undone meanwhile, and how it ends. It
## only reports: nothing in the game rescues such a village on this tool's account.
##   --seed S (5)    the world
##   --years Y (20)  years by the day step; 100 for a release (or --days N)
##   --sour          one village (the one with most people, or --sour PLACE) starts with everybody unhappy:
##                   the wants of the heart at nothing, and SOUR_DAYS of low spirits (SOUR_MOOD)
## A village is having a bad spell while more than half its people (of LEAST or more) are really unhappy:
## mood at or under what people begin to break at. It ends mended (MEND_DAYS running without), emptied
## (they left), or died out (its last people died).
##   godot-4.8 --headless --path game --script res://tools/census_unhappy160.gd -- --seed 5 --years 20 [--sour]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Raids := preload("res://sim/systems/raids.gd")
const AI := preload("res://sim/systems/ai.gd")
const Args := preload("res://tools/args.gd")

const LEAST := 3
const MEND_DAYS := 3
const SOUR_DAYS := 15
const SOUR_MOOD := -30.0
const HEART := ["purpose", "esteem", "comfort", "belonging"]
const UNDONE_FOOD := 6.0     # days of food a head
const UNDONE_FUEL := 2       # firewood a head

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
	var soured := ""
	if args.has("sour"):
		soured = sour(w, String(args.sour))
	var r := run(w, int(args.get("days", str(int(args.get("years", "20")) * Clock.year_days(defs.config.calendar)))), soured)
	report(w, r, soured)
	quit()


## Everybody of a village unhappy at once; its id.
func sour(w, want: String) -> String:
	var at := ""
	var most := 0
	for p in w.map.places:
		var n: int = Places.members(w, String(p.id)).size()
		if String(p.id) == want or (n > most and at != want):
			at = String(p.id)
			most = n
	for e in Places.members(w, at):
		if e.id == w.pc:
			continue
		for n in HEART:
			e.needs[n] = 0.0
		Social.add_moodlet(w, e, SOUR_MOOD, 24.0 * SOUR_DAYS, "low spirits all round")
	return at


## `days` by the day step: {days, village_days, bad_days, spells: [{at, from, days, why, undone, end, n}]}.
func run(w, days: int, soured := "") -> Dictionary:
	var out := {"village_days": 0, "bad_days": 0, "unhappy_days": 0, "person_days": 0, "spells": []}
	var open := {}   # place -> its spell
	var low := float(defs.config.person.break_below_mood)
	var grief := {}  # place -> the day of its last death
	AI.why_on = true
	var t0 := Time.get_ticks_msec()
	for d in days:
		AI.why_far = {}
		AI.why_who = {}
		var last: int = w.events_purged + w.events.size()
		var homes := {}
		for e in w.living_people():
			homes[e.id] = Places.home_id(w, e)
		if d > 0:   # (the first day is judged as it was set up)
			Chronicle.day(w, defs)
		var died := {}
		for ev in w.events.slice(maxi(0, last - w.events_purged)):
			if String(ev.kind) == "died" and not ev.who.is_empty():
				var h := String(homes.get(int(ev.who[0]), ""))
				died[h] = int(died.get(h, 0)) + 1
				grief[h] = d
		for p in w.map.places:
			var pid := String(p.id)
			var folk: Array = Places.members(w, pid).filter(func(e): return e.kind == "person" and e.id != w.pc)
			var sp = open.get(pid)
			if folk.is_empty():
				if sp != null:
					sp.end = "died out" if died.has(pid) else "emptied"
					open.erase(pid)
				continue
			out.village_days += 1
			out.person_days += folk.size()
			var sad: Array = folk.filter(func(e): return float(Needs.mood(defs, e)) <= low)
			out.unhappy_days += sad.size()
			var bad: bool = sad.size() * 2 > folk.size() and (folk.size() >= LEAST or sp != null)
			if bad:
				out.bad_days += 1
				if sp == null:
					sp = {"at": pid, "from": d, "days": 0, "ok": 0, "n": folk.size(), "why": {}, "undone": {}, "end": "still going", "died": 0, "sour": pid == soured and d == 0}
					open[pid] = sp
					out.spells.append(sp)
				sp.days += 1
				sp.ok = 0
				for e in sad:
					for k in _why(e, d - int(grief.get(pid, -1000)) <= SOUR_DAYS):
						sp.why[k] = int(sp.why.get(k, 0)) + 1
				for k in _undone(w, pid, folk.size()):
					sp.undone[k] = int(sp.undone.get(k, 0)) + 1
			elif sp != null:
				sp.ok += 1
				if int(sp.ok) >= MEND_DAYS:
					sp.end = "mended"
					open.erase(pid)
			if sp != null:
				sp.died += int(died.get(pid, 0))
	AI.why_on = false
	out["secs"] = (Time.get_ticks_msec() - t0) / 1000.0
	out["days"] = days
	return out


## What weighs on someone: each need in a stage that lowers mood, low spirits by their word, a death at
## home lately, a sickness.
func _why(e, grieving: bool) -> Array:
	var out := []
	for id in defs.ids("needs"):
		if float(Needs.stage_of(defs, e, id).get("effects", {}).get("mood", 0.0)) < 0.0:
			out.append({"food": "hunger", "water": "thirst", "warmth": "cold", "rest": "no rest"}.get(id, "no " + String(id)))
	for ml in e.moodlets:
		if float(ml.value) < 0.0:
			out.append(String(ml.get("label", ml.get("why", "a bad memory"))))
	if grieving:
		out.append("a death at home")
	if not e.conditions.is_empty():
		out.append("sickness")
	return out


func _undone(w, pid: String, n: int) -> Array:
	var out := []
	if float(Places.food_days(w, defs, pid, per).days) < UNDONE_FOOD:
		out.append("food low")
	var area: Rect2i = Places.area(w, pid)
	if Places.count_at(w, defs, area, "firewood") < UNDONE_FUEL * n:
		out.append("firewood low")
	if w.plans.any(func(pl): return area.has_point(Vector2i(int(pl.pos[0]), int(pl.pos[1])))):
		out.append("a building waiting")
	var h: Dictionary = AI.why_far.get(pid, {})
	if float(h.get("fields", 0.0)) <= 0.0:
		out.append("no field work")
	if float(h.get("idle", 0.0)) > 2.0 * n:
		out.append("hands idle")
	return out


func report(w, r: Dictionary, soured: String) -> void:
	print("UNHAPPY %d days (%.0f s): %d people at the end; %d of %d village-days most were really unhappy, %.1f%% of person-days" % [r.days, r.secs, w.living_people().size(),
			r.bad_days, r.village_days, 100.0 * float(r.unhappy_days) / maxf(1.0, r.person_days)])
	var ends := {}
	for sp in r.spells:
		ends[sp.end] = int(ends.get(sp.end, 0)) + 1
	print("  %d bad spells: %s" % [r.spells.size(), ends])
	for sp in r.spells:
		print("  %s%s, year %d day %d, %d people: %d days, %s%s; why (people-days): %s; undone (days): %s" % [sp.at, " (soured)" if sp.sour else "", int(sp.from) / Clock.year_days(defs.config.calendar) + 1,
				int(sp.from) % Clock.year_days(defs.config.calendar) + 1, sp.n, sp.days, sp.end, ", %d died" % sp.died if int(sp.died) > 0 else "", _top(sp.why), _top(sp.undone)])
	if soured != "":
		var n: int = Places.members(w, soured).size()
		print("  %s, soured on the first day: %d people at the end, food for %.0f days" % [soured, n, float(Places.food_days(w, defs, soured, per).days) if n > 0 else 0.0])


func _top(d: Dictionary) -> String:
	var keys := d.keys()
	keys.sort_custom(func(a, b): return int(d[a]) > int(d[b]) or (int(d[a]) == int(d[b]) and String(a) < String(b)))
	return ", ".join(keys.slice(0, 6).map(func(k): return "%s %d" % [k, d[k]])) if not keys.is_empty() else "nothing"
