extends SceneTree
## 1.6 (builders_build, dye_for_esteem, long_to_be_loved, second_craft, varied_table, hangings_wanted,
## paths_for_comfort, pave_the_village; systems/wishes.gd): a made world left alone, its skipped years and then a
## few days as played (the player idle at home): who went after what for themselves, by its source, and what it
## cost: hungry village-days (a village under a day's food a head), deaths, villages emptied, and the time a day
## took. One JSON line, "WISH {...}". With `off`, the world without systems/wishes.gd (its `off`).
##   godot-4.8 --headless --path game --script res://tools/census_wishes160.gd -- SEED DAYS LIVE_DAYS [on|off]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Dyes := preload("res://sim/systems/dyes.gd")
const Longing := preload("res://sim/systems/longing.gd")
const AI := preload("res://sim/systems/ai.gd")
const DAWN := "2026-12-31T00:00:00Z"
const WISHES := "res://sim/systems/wishes.gd"

var defs: Defs
var who := {}      # source -> {person id: true}, over the skipped days
var hours := {}    # source -> hours
var went := {}     # the day's AI.why_who: who went after what
var live_who := {} # ...and in the days played


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	defs = Defs.new()
	if a.size() < 3 or not defs.load_dir("res://data"):
		print("give SEED DAYS LIVE_DAYS [on|off]\n" + "\n".join(defs.errors))
		quit(1)
		return
	if a.size() > 3 and a[3] == "off" and ResourceLoader.exists(WISHES):
		load(WISHES).off = true
	var w := World.new()
	w.found(defs, int(a[0]), DAWN, true, {"map": "made"})
	w._defs = defs
	AI.why_on = true
	var aims0 := _aims(w)
	var lived := {}
	for p in w.map.places:
		if not Places.members(w, String(p.id)).is_empty():
			lived[String(p.id)] = true
	var out := {"seed": int(a[0]), "mode": a[3] if a.size() > 3 else "on", "people0": w.living_people().size(), "hungry": 0, "village_days": 0, "deaths": 0, "food_deaths": 0, "events": {}}
	var per: float = Raids.per_day_food(defs)
	Skip.begin(w, defs)
	var t0 := Time.get_ticks_usec()
	var spent := 0
	var aims_seen := {}
	for day in int(a[1]):
		var last: int = w.events_purged + w.events.size()
		t0 = Time.get_ticks_usec()
		Chronicle.day(w, defs)
		spent += Time.get_ticks_usec() - t0
		_far()
		_events(w, last, out)
		for k in _aims(w):
			aims_seen[k] = true
		for p in w.map.places:
			var folk: int = Places.members(w, String(p.id)).size()
			if folk == 0:
				continue
			out.village_days += 1
			if float(Places.food_days(w, defs, String(p.id), per).days) < 1.0:
				out.hungry += 1
	out["ms_day"] = snappedf(float(spent) / 1000.0 / maxf(1.0, float(a[1])), 0.1)
	_state(w, out, lived)
	Skip.finish(w, defs, int(a[1]), Places.home_id(w, w.pc_entity()))
	if int(a[2]) > 0:
		var last: int = w.events_purged + w.events.size()
		var ev := {"events": {}, "deaths": 0, "food_deaths": 0}
		for h in int(a[2]) * 24:
			var pc = w.pc_entity()
			for k in pc.needs:
				pc.needs[k] = 90.0
			for q in 4:
				Sim.run(w, defs, Clock.HOUR / 4)
				for id in AI.why:
					var e = w.entities.get(id)
					var r: Array = AI.why[id]
					if e == null or not e.alive or String(r[0]) != String(e.ai.get("goal", "")) or not String(r[1]).begins_with("o:"):
						continue
					_mark(live_who, String(r[1]).substr(2).replace(":", "."), id)
		_far()
		_events(w, last, ev)
		out["live"] = _count(live_who)
		out["live_events"] = ev.events
	out["who"] = _count(who)
	var hs := {}
	for k in hours:
		hs[k] = snappedf(hours[k], 0.1)
	out["hours"] = hs
	out["aims0"] = aims0
	out["aims_seen"] = aims_seen.keys()
	print("WISH " + JSON.stringify(out))
	quit()


func _mark(d: Dictionary, k: String, id: int) -> void:
	if not d.has(k):
		d[k] = {}
	d[k][id] = true


func _count(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = d[k].size()
	return out


func _far() -> void:
	went = AI.why_who
	for id in AI.why_who:
		for want in AI.why_who[id]:
			if String(want).begins_with("own:"):
				_mark(who, String(want).substr(4).replace(":", "."), id)
	for pid in AI.why_far:
		for want in AI.why_far[pid]:
			var k := String(want).substr(4).replace(":", ".") if String(want).begins_with("own:") else "(all else)"
			hours[k] = float(hours.get(k, 0.0)) + float(AI.why_far[pid][want])
	AI.why_who = {}
	AI.why_far = {}


func _events(w: World, last: int, out: Dictionary) -> void:
	for ev in w.events.slice(maxi(0, last - w.events_purged)):
		var k := String(ev.kind)
		if k == "died":
			var who_id: int = int(ev.who[0]) if not ev.who.is_empty() else -1
			var e = w.entities.get(who_id)
			if e != null and e.kind == "person":
				out.deaths += 1
				if String(ev.data.get("cause", "")) in ["food", "hunger", "starvation"]:
					out.food_deaths += 1
		elif k == "round_set" and String(ev.data.get("why", "")) == "wish":
			var what := "wish:" + String(ev.data.get("item", ""))
			out.events[what] = int(out.events.get(what, 0)) + 1
		elif k == "round_dealt" and ev.data.has("wish"):
			var got := "bought:" + String(ev.data.wish)
			out.events[got] = int(out.events.get(got, 0)) + 1
		elif k == "made" and not ev.who.is_empty() and _wished(String(ev.data.get("process", ""))) != "":   # a hanging or dyed clothes made, and what for
			var srcs: Array = went.get(int(ev.who[0]), {}).keys().filter(func(x): return String(x).get_slice(":", 2) in ["order", "asked", "hanging", "dye"])
			var key := "made:%s:%s" % [_wished(String(ev.data.process)), String(srcs[0]).get_slice(":", 2) if not srcs.is_empty() else "else"]
			out.events[key] = int(out.events.get(key, 0)) + 1
		elif k == "made" and String(ev.data.get("process", "")).contains("ore") and not ev.who.is_empty():   # a smith at the rock
			var m = w.entities.get(int(ev.who[0]))
			if m != null and m.kind == "person" and String(m.ai.get("longing", {}).get("at", "")) != "" and String(defs.get_def("processes", String(m.ai.get("longing", {}).get("at", ""))).get("skill", "")) == "smithing":
				out.events["smith_digs"] = int(out.events.get("smith_digs", 0)) + 1
		elif k in ["hung", "mended", "built", "taught", "gift", "gave", "lesson", "learned", "round_set", "asked_for", "dressed", "achieved", "laid_path"]:
			out.events[k] = int(out.events.get(k, 0)) + 1


func _wished(pid: String) -> String:
	if pid == "weave_hanging":
		return "hanging"
	var d: Dictionary = defs.get_def("processes", pid) if pid != "" and defs.has("processes", pid) else {}
	if String(d.get("kind", "")) != "craft" or d.outputs.is_empty():
		return ""
	var item := String(d.outputs[0].item)
	return "dyed" if Dyes.is_dyed(defs, item) and String(defs.get_def("items", item).get("slot", "")) != "" else ""


## The life goals held, {goal: how many}.
func _aims(w: World) -> Dictionary:
	var out := {}
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc:
			var id := String(e.ai.get("aim", {}).get("id", ""))
			if id == "master_craft":
				id += ":" + String(e.ai.aim.get("skill", ""))
			if id != "":
				out[id] = int(out.get(id, 0)) + 1
	return out


func _state(w: World, out: Dictionary, lived: Dictionary) -> void:
	var gone := 0
	var vats := 0
	var hung := 0
	var dwellings := 0
	for pid in lived:
		if Places.members(w, pid).is_empty():
			gone += 1
	for s in w.structures:
		if String(s.type) == "dye_vat":
			vats += 1
		if Places.dwelling(defs, s):
			dwellings += 1
			hung += int(int(s.get("hung", 0)) > 0)
	var stone := 0
	var laid := 0
	for i in w.paths:
		var k := String(w.paths[i])
		stone += int(k == "stone_path")
		laid += int(k in ["earth_path", "forest_path"])
	var dyed := 0
	var needs := {}
	var n := 0
	for e in w.living_people():
		if e.kind != "person" or e.id == w.pc:
			continue
		n += 1
		dyed += int(not Dyes.worn_colours(defs, e).is_empty())
		for k in Longing.NEEDS:
			needs[k] = float(needs.get(k, 0.0)) + float(e.needs.get(k, 0.0))
	for k in needs:
		needs[k] = snappedf(needs[k] / maxf(1.0, n), 0.1)
	out.merge({"people": n, "emptied": gone, "villages": lived.size(), "vats": vats, "hung": hung, "dwellings": dwellings, "stone": stone, "laid": laid, "dyed": dyed, "needs": needs, "aims": _aims(w)})
