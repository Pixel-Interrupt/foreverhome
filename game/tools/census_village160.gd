extends SceneTree
## 1.6 (trade_projects, villagers_do_more, projects_by_backing, chore_thresholds, success_catches): a made world
## left alone, its skipped years and then a few days as played (the player idle at home): what each village's
## project was and whether it was of its own trade, what villagers did of what the player can (building kinds,
## plants for dye, snares, spells), who did the most of each chore season by season, and what it cost: hungry
## village-days, deaths, villages emptied, and the time a day took. One JSON line, "VILL {...}". `off` turns off
## every piece; or name those to turn off ("off:projects,more,backing,chores,catches").
##   godot-4.8 --headless --path game --script res://tools/census_village160.gd -- SEED DAYS LIVE_DAYS [on|off|off:a,b]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Projects := preload("res://sim/systems/projects.gd")
const Longing := preload("res://sim/systems/longing.gd")
const Bent := preload("res://sim/systems/bent.gd")
const AI := preload("res://sim/systems/ai.gd")
const Why := preload("res://sim/core/why.gd")
const DayLog := preload("res://view/day_log.gd")
const DAWN := "2026-12-31T00:00:00Z"
## The pieces, each a script with a static `off`.
const PIECES := {"projects": "res://sim/systems/undertakings.gd", "more": "res://sim/systems/doings.gd", "backing": "res://sim/systems/backing.gd",
		"chores": "res://sim/systems/habits.gd", "catches": "res://sim/systems/catching.gd"}
const CHORES := ["fuel", "food", "fields", "fodder", "lay_by", "hides", "smith", "cloth", "plantings", "meals"]
const FED := 6.0          # days of food a head that count a village as fed
const GROWN_LEAST := 6    # (chores: a village of so many grown people)

var defs: Defs
var out := {}
var sums := {}            # place -> chore -> person -> hours, this season
var last_most := {}       # place -> chore -> person, last season
var fed_days := {}        # place -> [days fed, days], this season


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	defs = Defs.new()
	if a.size() < 3 or not defs.load_dir("res://data"):
		print("give SEED DAYS LIVE_DAYS [on|off|off:a,b]\n" + "\n".join(defs.errors))
		quit(1)
		return
	var mode := String(a[3]) if a.size() > 3 else "on"
	for k in PIECES:
		if (mode == "off" or (mode.begins_with("off:") and k in mode.substr(4).split(","))) and ResourceLoader.exists(PIECES[k]):
			load(PIECES[k]).off = true
	var w := World.new()
	w.found(defs, int(a[0]), DAWN, true, {"map": "made"})
	w._defs = defs
	AI.why_on = true
	Why.on = true
	var lived := {}
	for p in w.map.places:
		if not Places.members(w, String(p.id)).is_empty():
			lived[String(p.id)] = true
	out = {"seed": int(a[0]), "mode": mode, "people0": w.living_people().size(), "villages": lived.size(), "hungry": 0, "village_days": 0, "deaths": 0,
			"food_deaths": 0, "causes": {}, "ev": {}, "no_fuel": 0, "did": {}, "live_did": {}, "proj": {}, "own_villages": 0, "village_kinds": {}, "set": {}, "done": {}, "doers": [0, 0], "same": {}, "wants": {}, "live_wants": {}, "live_proj": {}}
	var stood := {}
	for s in w.structures:
		stood[int(s.id)] = true
	var per: float = Raids.per_day_food(defs)
	Skip.begin(w, defs)
	var spent := 0
	var season := Clock.season(w.time, defs.config.calendar)
	for day in int(a[1]):
		var last: int = w.events_purged + w.events.size()
		var t0 := Time.get_ticks_usec()
		Chronicle.day(w, defs)
		spent += Time.get_ticks_usec() - t0
		_events(w, last, "did")
		for p in w.map.places:
			var pid := String(p.id)
			var folk: int = Places.members(w, pid).size()
			if folk == 0:
				continue
			out.village_days += 1
			var fd := float(Places.food_days(w, defs, pid, per).days)
			if fd < 1.0:
				out.hungry += 1
			if Chronicle._fuel_days(defs, Places.stock(w, defs, Places.area(w, pid)), Places.fires_in_use(w, defs, Places.area(w, pid))) < 1.0:
				out.no_fuel += 1
			_project(w, pid, "proj", fd)
			var f: Array = fed_days.get(pid, [0, 0])
			fed_days[pid] = [f[0] + int(fd >= FED), f[1] + 1]
		_doers(w)
		var now := Clock.season(w.time, defs.config.calendar)
		if now != season:
			season = now
			_season(w)
	out["ms_day"] = snappedf(float(spent) / 1000.0 / maxf(1.0, float(a[1])), 0.1)
	var gone := 0
	for pid in lived:
		if Places.members(w, pid).is_empty():
			gone += 1
	out["emptied"] = gone
	var types := {}
	for s in w.structures:
		if not stood.has(int(s.id)):
			types[String(s.type)] = int(types.get(String(s.type), 0)) + 1
	out["stands"] = types
	var needs := {}
	var n := 0
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc:
			n += 1
			for k in Longing.NEEDS:
				needs[k] = float(needs.get(k, 0.0)) + float(e.needs.get(k, 0.0))
	for k in needs:
		needs[k] = snappedf(needs[k] / maxf(1.0, n), 0.1)
	out["needs"] = needs
	out["people"] = n
	Skip.finish(w, defs, int(a[1]), Places.home_id(w, w.pc_entity()))
	if int(a[2]) > 0:
		_live(w, int(a[2]))
	var owns := {}
	for pid in out.village_kinds:
		if int(out.village_kinds[pid].get("own", 0)) > 0:
			owns[pid] = true
	out["own_villages"] = owns.size()
	if int(a[2]) > 0 and mode == "on":
		_thinks(w)
	print("VILL " + JSON.stringify(out))
	quit()


## What a think in the bubble costs with every piece, with none, and with each left out: the same people at the same
## moment, each going first in turn, so what the first warms helps none more than another. The mean of each in
## microseconds: `think` {"on", "off", and the pieces}.
func _thinks(w: World) -> void:
	var ways: Array = ["on", "off"] + PIECES.keys()
	var spent := {}
	for x in ways:
		spent[x] = 0
	var n := 0
	for q in 48:
		Sim.run(w, defs, Clock.HOUR / 2)
		for e in w.bubble():
			if e.kind != "person" or not e.alive or e.id == w.pc or String(e.ai.get("goal", "")) == "sleep":
				continue
			n += 1
			AI.choose(w, defs, e)   # (once uncounted: the hour's own reckonings are nobody's)
			for i in ways.size():
				var x: String = ways[(i + n) % ways.size()]
				for k in PIECES:
					load(PIECES[k]).off = x == "off" or x == k
				var t0 := Time.get_ticks_usec()
				AI.choose(w, defs, e)
				spent[x] += Time.get_ticks_usec() - t0
			for k in PIECES:
				load(PIECES[k]).off = false
	out["thinks"] = n
	out["think"] = {}
	for x in ways:
		out.think[x] = snappedf(float(spent[x]) / maxi(1, n), 0.1)


func _live(w: World, days: int) -> void:
	var last: int = w.events_purged + w.events.size()
	var who := {}
	var t := 0
	for h in days * 24:
		var pc = w.pc_entity()
		for k in pc.needs:
			pc.needs[k] = 90.0
		for q in 4:
			var t0 := Time.get_ticks_usec()
			Sim.run(w, defs, Clock.HOUR / 4)
			t += Time.get_ticks_usec() - t0
			for id in AI.why:
				var e = w.entities.get(id)
				if e == null or not e.alive:
					continue
				var r: Array = AI.why[id]
				if String(r[0]) != String(e.ai.get("goal", "")):
					continue
				var k := String(r[1])
				if not who.has(k):
					who[k] = {}
				who[k][id] = true
	_events(w, last, "live_did")
	for k in who:
		if String(k).begins_with("o:") or String(k).contains("project"):
			out.live_wants[k] = who[k].size()
	for p in w.map.places:
		if not Places.members(w, String(p.id)).is_empty():
			_project(w, String(p.id), "live_proj", 0.0)
	out["live_ms_day"] = snappedf(float(t) / 1000.0 / days, 0.1)


## What was done since event `last`, by anyone but the player, how often.
func _events(w: World, last: int, into: String) -> void:
	var got: Dictionary = out[into]
	for ev in w.events.slice(maxi(0, last - w.events_purged)):
		var k := String(ev.kind)
		out.ev[k] = int(out.ev.get(k, 0)) + 1
		if k == "died":
			var e = w.entities.get(int(ev.who[0]) if not ev.who.is_empty() else -1)
			if e != null and e.kind == "person":
				out.deaths += 1
				var why := String(ev.data.get("cause", "?"))
				out.causes[why] = int(out.causes.get(why, 0)) + 1
				if String(ev.data.get("cause", "")) in ["food", "hunger", "starvation"]:
					out.food_deaths += 1
		elif k == "project_set":
			var what := "%s:%s" % [ev.data.get("k", ""), ev.data.get("x", "")]
			out.set[what] = int(out.set.get(what, 0)) + 1
		elif k == "project_done":
			var what := "%s:%s" % [ev.data.get("k", ""), ev.data.get("x", "")]
			out.done[what] = int(out.done.get(what, 0)) + 1
		elif not ev.who.is_empty() and int(ev.who[0]) != w.pc and DayLog.PARITY_DID.has(k):
			var key: String = DayLog.did_key(ev, defs)
			if key != "":
				got[key] = int(got.get(key, 0)) + 1
	for key in Why.did:   # (gathering in the day step leaves no event: the days somebody did it)
		if not got.has(key) or String(key).contains("gather") or String(key).contains("dig_madder"):
			got[key] = int(got.get(key, 0)) + 1
	Why.did = {}


## The village's project today: by kind, and whether of its own trade (systems/undertakings.gd).
func _project(w: World, pid: String, into: String, fd: float) -> void:
	var p: Dictionary = Projects.of(w, pid)
	var k := String(p.get("k", "none"))
	if p.has("id"):
		k = String(p.id)
	out[into][k] = int(out[into].get(k, 0)) + 1
	if fd >= FED:
		out[into]["fed:" + k] = int(out[into].get("fed:" + k, 0)) + 1
	if not out.village_kinds.has(pid):
		out.village_kinds[pid] = {"way": Bent.top(w, defs, pid, 1), "own": 0, "days": 0}
	out.village_kinds[pid].days += 1
	if ResourceLoader.exists(PIECES.projects) and load(PIECES.projects).is_own(w, defs, pid, p):
		out.village_kinds[pid].own += 1


## The day's chores by who did them, and the wants they served.
func _doers(w: World) -> void:
	for id in AI.why_who:
		var e = w.entities.get(id)
		if e == null:
			continue
		var pid := Places.home_id(w, e)
		for want in AI.why_who[id]:
			if String(want) in CHORES:
				if not sums.has(pid):
					sums[pid] = {}
				if not sums[pid].has(want):
					sums[pid][want] = {}
				sums[pid][want][id] = float(sums[pid][want].get(id, 0.0)) + float(AI.why_who[id][want])
	for pid in AI.why_far:
		for want in AI.why_far[pid]:
			out.wants[want] = snappedf(float(out.wants.get(want, 0.0)) + float(AI.why_far[pid][want]), 0.1)
	AI.why_who = {}
	AI.why_far = {}


## The season over: whether whoever did the most of a chore did the most of it the season before, in fed villages
## of GROWN_LEAST grown people.
func _season(w: World) -> void:
	var most := {}
	for pid in sums:
		var f: Array = fed_days.get(pid, [0, 1])
		var grown: int = Places.members(w, pid).filter(func(o): return Longing.moved(w, defs, o) or o.id == w.pc).size()
		if grown < GROWN_LEAST or float(f[0]) < 0.5 * float(f[1]):
			continue
		most[pid] = {}
		for want in sums[pid]:
			var best := -1
			for id in sums[pid][want]:
				if best < 0 or float(sums[pid][want][id]) > float(sums[pid][want][best]):
					best = id
			most[pid][want] = best
			if last_most.get(pid, {}).has(want) and w.entities.get(int(last_most[pid][want])) != null and w.entities[int(last_most[pid][want])].alive:
				var same: Array = out.same.get(want, [0, 0])
				var yes := int(int(last_most[pid][want]) == best)
				out.same[want] = [same[0] + yes, same[1] + 1]
				out.doers = [out.doers[0] + yes, out.doers[1] + 1]
	last_most = most
	sums = {}
	fed_days = {}
