extends SceneTree
## 1.7 (back_to_targets, wants_tuning): every project the villages of a made world took up in so many skipped days, and
## how each ended: done, or let go, and for what (nobody could work at it, the village wasn't fed, nobody gave it
## hours, or they did and nothing came of it). With it what tuning mustn't cost: deaths, hungry village-days, villages
## emptied. One JSON line, "PROJ {...}".
## TRACE, a project's id: each day of every one of them, who could do what toward it, and what of its makings there was.
##   godot-4.8 --headless --path game --script res://tools/census_projects170.gd -- SEED DAYS [TRACE]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Projects := preload("res://sim/systems/projects.gd")
const Undertakings := preload("res://sim/systems/undertakings.gd")
const AI := preload("res://sim/systems/ai.gd")

var defs: Defs
var trace := ""
var open := {}   # place -> what stands: {key, id, t, days, fed, able, hours, m, n}
var out := {"ends": {}, "let_go": [], "deaths": 0, "hungry": 0, "village_days": 0, "made": {}}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	defs = Defs.new()
	if a.size() < 2 or not defs.load_dir("res://data"):
		print("give SEED DAYS")
		quit(1)
		return
	trace = String(a[2]) if a.size() > 2 else ""
	var w := World.new()
	w.found(defs, int(a[0]), "2026-12-31T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	AI.why_on = true
	var lived: Array = w.map.places.filter(func(p): return not Places.members(w, String(p.id)).is_empty()).map(func(p): return String(p.id))
	out["seed"] = int(a[0])
	out["people0"] = w.living_people().size()
	var per: float = Raids.per_day_food(defs)
	Skip.begin(w, defs)
	for day in int(a[1]):
		var last: int = w.events_purged + w.events.size()
		Chronicle.day(w, defs)
		var ended := {}
		for i in range(maxi(0, last - w.events_purged), w.events.size()):
			var ev: Dictionary = w.events[i]
			if String(ev.kind) == "project_done":
				ended[String(ev.data.place)] = String(ev.data.x)
			elif String(ev.kind) == "died":
				out.deaths += 1
		for p in w.map.places:
			var pid := String(p.id)
			if Places.members(w, pid).is_empty():
				open.erase(pid)
				continue
			out.village_days += 1
			if float(Places.food_days(w, defs, pid, per).days) < 1.0:
				out.hungry += 1
			_look(w, pid, ended)
		AI.why_who = {}
		AI.why_far = {}
	out["emptied"] = lived.filter(func(pid): return Places.members(w, pid).is_empty()).size()
	out["people"] = w.living_people().size()
	Skip.finish(w, defs, int(a[1]), Places.home_id(w, w.pc_entity()))
	for pid in open:
		_count(open[pid], "standing")
	print("PROJ " + JSON.stringify(out))
	quit()


func _look(w: World, pid: String, ended: Dictionary) -> void:
	var p: Dictionary = Projects.of(w, pid)
	var id := String(p.get("id", p.get("k", "")))
	var key := "%s@%d" % [id, int(p.get("t", 0))]
	var o: Dictionary = open.get(pid, {})
	if not o.is_empty() and o.key != key:
		_close(o, ended.has(pid))
		open.erase(pid)
		o = {}
	if id == "":
		return
	if o.is_empty():
		o = {"key": key, "id": id, "days": 0, "fed": 0, "able": 0, "hours": 0.0, "m": 0, "n": int(p.get("n", 0)), "moved": 0}
		open[pid] = o
	o.days += 1
	if int(p.get("m", 0)) > int(o.m):
		o.moved += 1
	o.m = int(p.get("m", 0))
	o.hours = float(o.hours) + float(AI.why_far.get(pid, {}).get("project", 0.0))
	if Undertakings.fed(w, defs, pid):
		o.fed += 1
	if id == trace:
		_trace(w, pid, p, o)
	if String(p.k) in ["store", "feast"]:
		for m in Undertakings._hands(w, pid):
			if m.id != w.pc and not Undertakings.step(w, defs, m, Undertakings.works_at(defs, p), Undertakings.look(w, defs, m, pid)).is_empty():
				o.able += 1
				break


func _trace(w: World, pid: String, p: Dictionary, o: Dictionary) -> void:
	var by: Array = Undertakings.works_at(defs, p)
	var can := {}
	for m in Undertakings._hands(w, pid):
		if m.id == w.pc:
			continue
		var got: Array = Undertakings.step(w, defs, m, by, Undertakings.look(w, defs, m, pid))
		var k := "nothing" if got.is_empty() else "%s for %s" % [got[0], got[2]]
		can[k] = int(can.get(k, 0)) + 1
	var have := {}
	for pr in by:
		for i in defs.get_def("processes", String(pr)).get("inputs", []):
			have[String(i.item)] = Places.count_at(w, defs, Places.area(w, pid), String(i.item))
	print("TRACE %s %s day %d, %d/%d, %.0f h: %s; stores %s" % [pid, o.key, o.days, o.m, o.n, o.hours, can, have])


func _close(o: Dictionary, done: bool) -> void:
	var how := "done"
	if not done:
		how = "unfed" if int(o.fed) * 2 < int(o.days) else ("no_hours" if float(o.hours) < 1.0 else "worked")
		out.let_go.append([o.id, o.days, o.fed, o.able, snappedf(o.hours, 0.1), o.m, o.n, o.moved])
	_count(o, how)


func _count(o: Dictionary, how: String) -> void:
	if not out.ends.has(o.id):
		out.ends[o.id] = {}
	out.ends[o.id][how] = int(out.ends[o.id].get(how, 0)) + 1
