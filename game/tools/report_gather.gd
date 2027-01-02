extends RefCounted
## 1.3 (world_report): the world report's gathering, shared by tools/world_report.gd (the command)
## and tools/check_report130.gd. It reads a world three ways (a pulled phone folder: world.json and
## the daily lines; a save; a fresh world simulated live and/or skipped) into one JSON document of
## facts: the daily lines (view/day_log.gd's, the phone's own, else made again from the event log the
## world keeps, plus "now" lines read off the world as it stands), how far traded goods travel
## (`Chains`), and the invariant problems. scripts/world_report.py holds them to
## scripts/expectations.json. A tool: it reads the world and never changes the simulation's rules
## (a fresh run keeps the player fed, as the census tools do, so the world goes on round them).

const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Store := preload("res://sim/save/store.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const DayLog := preload("res://view/day_log.gd")
const Mercantile := preload("res://sim/systems/mercantile.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const AI := preload("res://sim/systems/ai.gd")
const TAG_REACH := 40   # tiles round a village's area its people go for a terrain's work

const LOT_DAYS := 30   # a traded lot is forgotten after this long (eaten, used, or mixed in)
const LOTS_MOST := 8   # lots remembered per village and item


## How far goods travel along the road: every deal moves lots of goods from one village to another
## (systems/rounds.gd's round_dealt: `sold` from the round's village to the one it went to, `bought`
## back; far traders' trader_dealt). A lot that arrives remembers where it began and how many hands
## it has passed through; when its village later sells that item on, the most-travelled lots go
## first, one hop further. Hop 1 is a village's own goods sold; 2 and more is trade passed along.
class Chains:
	var lots := {}        # village -> item -> [[origin, hops, qty, t]]
	var by_hops := {}     # hops -> units delivered
	var units := 0
	var deals := 0
	var far_in := 0
	var dist_n := 0
	var dist_sum := 0.0
	var dist_max := 0.0
	var routes := {}      # "a>b" -> deals
	var mids := {}        # village -> centre

	func feed(world, ev: Dictionary) -> void:
		var k := String(ev.kind)
		var data: Dictionary = ev.data
		if k == "round_dealt":
			var a := String(data.get("from", ""))
			var b := String(data.get("to", ""))
			deals += 1
			var r := a + ">" + b
			routes[r] = int(routes.get(r, 0)) + 1
			_move(world, a, b, data.get("sold", {}), int(ev.t))
			_move(world, b, a, data.get("bought", {}), int(ev.t))
		elif k == "trader_dealt":
			deals += 1
			var v := String(data.get("place", ""))
			var far := "far:" + String(data.get("home", "?"))
			_move(world, far, v, data.get("sold", {}), int(ev.t))
			_move(world, v, far, data.get("bought", {}), int(ev.t))

	func _mid(world, pid: String):
		if mids.has(pid):
			return mids[pid]
		var m = null
		if world.place_ids.has(pid):
			m = Vector2(Places.area(world, pid).get_center())
		mids[pid] = m
		return m

	func _move(world, from: String, to: String, items, t: int) -> void:
		if not items is Dictionary or from == "" or to == "":
			return
		for key in items:
			var it := String(key).get_slice("+", 0)
			var q := int(items[key])
			if q <= 0:
				continue
			var src: Array = lots.get(from, {}).get(it, [])
			var keep := []
			for lot in src:
				if t - int(lot[3]) <= LOT_DAYS * Clock.DAY and int(lot[2]) > 0:
					keep.append(lot)
			keep.sort_custom(func(x, y): return int(x[1]) > int(y[1]))
			for lot in keep:
				if q <= 0:
					break
				var n := mini(q, int(lot[2]))
				_deliver(world, to, it, String(lot[0]), int(lot[1]) + 1, n, t)
				lot[2] = int(lot[2]) - n
				q -= n
			if q > 0:
				_deliver(world, to, it, from, 1, q, t)
				if from.begins_with("far:"):
					far_in += q
			if lots.has(from):
				lots[from][it] = keep.filter(func(lot): return int(lot[2]) > 0)

	func _deliver(world, to: String, it: String, origin: String, hops: int, n: int, t: int) -> void:
		by_hops[hops] = int(by_hops.get(hops, 0)) + n
		units += n
		var a = _mid(world, origin)
		var b = _mid(world, to)
		if a != null and b != null and origin != to:
			var dd: float = (a as Vector2).distance_to(b)
			dist_n += n
			dist_sum += dd * n
			dist_max = maxf(dist_max, dd)
		if to.begins_with("far:"):
			return   # (gone off the map)
		var per: Dictionary = lots.get(to, {})
		var at: Array = per.get(it, [])
		for lot in at:
			if String(lot[0]) == origin and int(lot[1]) == hops:
				lot[2] = int(lot[2]) + n
				lot[3] = t
				per[it] = at
				lots[to] = per
				return
		at.append([origin, hops, n, t])
		if at.size() > LOTS_MOST:
			at.sort_custom(func(x, y): return int(x[3]) > int(y[3]))
			at.resize(LOTS_MOST)
		per[it] = at
		lots[to] = per

	func result() -> Dictionary:
		var passed := 0
		var most := 0
		var bh := {}
		for h in by_hops:
			bh[str(h)] = int(by_hops[h])
			if int(h) >= 2:
				passed += int(by_hops[h])
			most = maxi(most, int(h))
		var rs := routes.keys()
		rs.sort_custom(func(x, y): return int(routes[x]) > int(routes[y]))
		var top := {}
		for i in mini(8, rs.size()):
			top[rs[i]] = int(routes[rs[i]])
		return {"deals": deals, "units": units, "by_hops": bh, "passed": passed, "max_hops": most, "far_in": far_in,
				"dist_mean": roundi(dist_sum / dist_n) if dist_n > 0 else 0, "dist_max": roundi(dist_max), "routes": top}


## 1.6 (links_happen; the designer: "Missing links between needs and behaviour - yes do all of those things,
## absolutely, and make sure we're testing this stuff in world report"): over the days lived hour by hour, who went
## short (a need of theirs low enough to bother them some hour of the day, and a source of it lacking), who of them did something that goes after it that day, what they did, and how many
## had it by the day's end, those who went after it beside those who didn't. What counts as going after it is
## scripts/expectations.json's (`seeking` -> `acts`: a goal's name; "r:" and the start of the AI's reason; "e:" and an
## event they were in). A person's day counts once a source. Building counts for a bed or a roof whatever they built,
## so "went after it" is the most it can be; none at all is certain. Reads only.
class Seeking:
	const BODY := ["food", "water", "rest", "warmth"]
	var acts := {}
	var days := 0
	var folk := 0         # person-days watched
	var by := {}          # source -> {short, went, had (of those who went), had_idle, how {act: person-days}}
	var _day := -1
	var _short := {}      # person -> {source: true}
	var _low := {}        # person -> {need: true}: in a stage at some hour of the day
	var _did := {}        # person -> {goal, "r:reason", or "e:event": true}
	var _ev := 0

	func _init() -> void:
		var path := ProjectSettings.globalize_path("res://").path_join("../scripts/expectations.json")
		var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if d is Dictionary:
			acts = d.get("seeking", {}).get("acts", {})
		AI.why_on = true

	func _folk(world) -> Array:
		return world.living_people().filter(func(e): return e.id != world.pc and Places.home_id(world, e) != "" and not Places.is_group_home(Places.home_id(world, e)))

	func _lacks(world, defs, e) -> Dictionary:
		var out: Dictionary = load("res://tools/report_gather.gd").lacks(world, defs, e)   # (an inner class can't see it)
		for n in BODY:
			if e.needs.has(n):
				out["%s.%s" % [n, "loss_per_degree_hour" if n == "warmth" else "empty_after_hours"]] = _stage(defs, e, n)
		return out

	func _stage(defs, e, n: String) -> bool:
		return not (Lazy.l("res://sim/systems/needs.gd").stage_of(defs, e, n) as Dictionary).is_empty()

	## Once a game hour while days are lived.
	func hour(world, defs) -> void:
		if Clock.day(world.time) != _day:
			if _day >= 0:
				_close(world, defs)
			_day = Clock.day(world.time)
			_did = {}
			_short = {}
			_low = {}
			_ev = world.time
			for e in _folk(world):
				var l := _lacks(world, defs, e)
				_short[e.id] = {}
				for k in l:
					if l[k]:
						_short[e.id][k] = true
		for e in _folk(world):
			if not _short.has(e.id):
				continue
			for n in e.needs:
				if not _stage(defs, e, n):
					continue
				var low: Dictionary = _low.get(e.id, {})
				low[n] = true
				_low[e.id] = low
				if n in BODY:   # (the body's needs come and go within the day)
					_short[e.id]["%s.%s" % [n, "loss_per_degree_hour" if n == "warmth" else "empty_after_hours"]] = true
			var y = AI.why.get(e.id)
			var g := String(e.ai.get("goal", "")) if y == null else String(y[0])
			if g != "":
				var did: Dictionary = _did.get(e.id, {})
				did[g] = true
				if y != null:
					did["r:" + String(y[1])] = true
				_did[e.id] = did
		var i: int = world.events.size() - 1
		while i >= 0 and int(world.events[i].t) > _ev:
			for id in world.events[i].who:
				if _did.has(int(id)):
					_did[int(id)]["e:" + String(world.events[i].kind)] = true
			i -= 1
		_ev = world.time

	func _close(world, defs) -> void:
		days += 1
		folk += _did.size()
		for id in _short:
			var e = world.entities.get(id)
			if e == null or not e.alive or not _did.has(id):
				continue   # (nobody saw their day: too far off for goals)
			var now := _lacks(world, defs, e)
			for k in _short[id]:
				if not acts.has(k) or not _low.get(id, {}).has(String(k).get_slice(".", 0)):
					continue
				var r: Dictionary = by.get(k, {"short": 0, "went": 0, "had": 0, "had_idle": 0, "how": {}})
				by[k] = r
				r.short += 1
				var how := []
				for a in acts[k]:
					for d in _did[id]:
						if String(d) == String(a) or (String(a).begins_with("r:") and String(d).begins_with(String(a))):
							how.append(String(a))
							break
				var has: bool = not bool(now.get(k, true))
				if how.is_empty():
					r.had_idle += int(has)
				else:
					r.went += 1
					r.had += int(has)
					for a in how:
						r.how[a] = int(r.how.get(a, 0)) + 1

	func result() -> Dictionary:
		return {"days": days, "folk": folk, "by": by}


## The daily lines in a pulled folder (days.prev.jsonl then days.jsonl, also under logs/), only
## those of the world `seed` (a trial or a new world writes its own).
static func pulled_lines(dir: String, seed: int) -> Array:
	var out := []
	for sub in ["", "logs"]:
		for f in [DayLog.PREV, DayLog.FILE]:
			var path := dir.path_join(sub).path_join(f) if sub != "" else dir.path_join(f)
			for l in DayLog.read(path):
				if int(l.get("w", -1)) == seed:
					out.append(l)
	return out


## Lines made again from the event log for the days it still holds (not their snapshots: what the
## log can't tell is left out), for days no phone line covers.
static func log_lines(world, defs, covered: Dictionary) -> Array:
	var out := []
	if world.events.is_empty():
		return out
	var first := Clock.day(int(world.events[0].t)) + 1   # (the first day may be cut short by the purge)
	var today := Clock.day(world.time)
	for d in range(first, today):
		if covered.has(d):
			continue
		var parts := DayLog.day_events(world, defs, d * Clock.DAY - 1, (d + 1) * Clock.DAY - 1)
		for pid in DayLog.villages(world):
			var l := {"v": 1, "w": int(world.world_seed), "d": d, "s": 1, "p": pid, "src": "log"}
			l.merge(parts.get(pid, {}))
			out.append(l)
		if parts.has("band"):
			var bl := {"v": 1, "w": int(world.world_seed), "d": d, "s": 1, "p": "bands", "src": "log"}
			bl.merge(parts.band)
			out.append(bl)
	return out


## The world as it stands, as lines (one look: today's events so far and a single sample of needs).
static func now_lines(world, defs) -> Array:
	var dl := DayLog.new()
	dl.sample(world, defs, 1)
	var today := Clock.day(world.time)
	var out: Array = dl.lines(world, defs, today * Clock.DAY - 1, world.time, today, 0)
	for l in out:
		l["src"] = "now"
	return out


## A fresh world: founded on `seed` (`map` "made": a new world's own map, as the phone makes;
## "" the data's map), `days` lived hour by hour, then `years` skipped (the day step). The day log
## runs over it all; `on_line` (optional) gets each day's lines.
static func fresh(defs, seed: int, days: int, years: int, map := "made", chains: Chains = null, mutate := Callable(), seeking: Seeking = null, then := 0) -> Dictionary:
	var w := World.new()
	w.found(defs, seed, "2026-12-27T00:00:00Z", true, {"map": map} if map != "" else {})
	w._defs = defs
	if mutate.is_valid():
		mutate.call(w)
	var dl := DayLog.new()
	var lines := []
	var seen: int = w.time
	var t0 := Time.get_ticks_msec()
	var day_usec := []
	dl.tick(w, defs)
	for d in days:
		var pc = w.pc_entity()
		for h in 24:
			for mi in 60:   # (1.5, report_loops: a look a game minute, as the screen has)
				Sim.run(w, defs, 60)
				dl.watch(w, defs)
			if pc.alive:
				for n in defs.ids("needs"):
					pc.needs[n] = maxf(float(pc.needs[n]), 60.0)
				pc.health = 100.0
			var got: Array = dl.tick(w, defs)
			if not got.is_empty():
				lines.append_array(got)
				day_usec.append(dl.last_usec)
			if seeking != null:
				seeking.hour(w, defs)
			seen = _feed(w, chains, seen)
	if years > 0:
		w.pc_entity().action = null
		Skip.begin(w, defs)
		dl.weight_most = 24
		for d in years * Clock.year_days(defs.config.calendar):
			Chronicle.day(w, defs)
			var got2: Array = dl.tick(w, defs)
			lines.append_array(got2)
			seen = _feed(w, chains, seen)
		if then > 0:
			Skip.finish(w, defs, years)
	if then > 0:   # 1.6 (links_happen): and lived hour by hour again, after the years
		lines.append_array(live(w, defs, then, seeking))
	return {"world": w, "lines": lines, "secs": (Time.get_ticks_msec() - t0) / 1000.0, "day_usec": day_usec}


## 1.3 (report_reasons): a loaded world lived `days` days hour by hour with the day log (the player
## kept fed, as `fresh` does); the lines made.
static func live(w, defs, days: int, seeking: Seeking = null) -> Array:
	var dl := DayLog.new()
	var lines := []
	dl.tick(w, defs)
	for d in days:
		var pc = w.pc_entity()
		for h in 24:
			for mi in 60:   # (1.5, report_loops: a look a game minute, as the screen has)
				Sim.run(w, defs, 60)
				dl.watch(w, defs)
			if pc != null and pc.alive:
				for n in defs.ids("needs"):
					pc.needs[n] = maxf(float(pc.needs[n]), 60.0)
				pc.health = 100.0
			lines.append_array(dl.tick(w, defs))
			if seeking != null:
				seeking.hour(w, defs)
	return lines


static func _feed(w, chains: Chains, since: int) -> int:
	if chains != null:
		var i: int = w.events.size() - 1
		while i >= 0 and int(w.events[i].t) > since:
			i -= 1
		for j in range(i + 1, w.events.size()):
			var ev: Dictionary = w.events[j]
			if ev.kind == "round_dealt" or ev.kind == "trader_dealt":
				chains.feed(w, ev)
	return w.time


## 1.3 (report_parity; the designer: "there should be very few things in the world the villagers don't
## do themselves"): everything the player can make, build, cast, sing, or do, from the data, against
## what anyone not the player was seen to do: the day log's parity lines (the phone's, or a fresh
## run's), the event log the world still keeps, and what stands in the villages (not the player's
## home). {universe {cat: n}, villagers {cat: n}, missing {cat: [id]}, pc_only [id], labels {id: label}}.
## Categories: make (a craft), tend (animal work), sing (a sung work), do (gathering and the rest),
## build (a structure with a build), cast (a spell). scripts/world_report.py holds it to the
## allow-list in scripts/expectations.json.
static func parity(world, defs, lines: Array) -> Dictionary:
	var uni := {}   # cat -> [id]
	var cat_of := {}   # "pr:id" -> cat
	for id in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", id)
		var c := "do"
		if d.has("sung") or d.has("sings_tree") or d.has("sings_wall"):
			c = "sing"
		elif d.has("animal_work"):
			c = "tend"
		elif String(d.get("kind", "")) == "craft":
			c = "make"
		cat_of["pr:" + id] = c
		_push(uni, c, id)
	for id in defs.ids("structures"):
		if defs.get_def("structures", id).has("build"):
			cat_of["bu:" + id] = "build"
			_push(uni, "build", id)
	for id in defs.ids("spells"):
		cat_of["sp:" + id] = "cast"
		_push(uni, "cast", id)
	var did := {}   # "pr:id" -> true, anyone not the player
	var pc_did := {}
	for l in lines:
		if String(l.get("p", "")) == "parity":
			for k in ["pr", "bu", "sp"]:
				for id in l.get(k, []):
					did[k + ":" + String(id)] = true
	for ev in world.events:
		if ev.who.is_empty() or not DayLog.PARITY_DID.has(String(ev.kind)):
			continue
		var key: String = DayLog.did_key(ev, defs)
		if key == "":
			continue
		if int(ev.who[0]) == world.pc:
			pc_did[key] = true
		elif String(ev.kind) != "fed_itself" or DayLog._not_pcs(world, ev):
			did[key] = true
	# the old `made` events folded into one a person (World.purge_events): an item only one process makes
	var makers := {}
	for id in defs.ids("processes"):
		for o in defs.get_def("processes", id).get("outputs", []):
			var l: Array = makers.get(String(o.item), [])
			l.append(String(id))
			makers[String(o.item)] = l
	for ev in world.events:
		if String(ev.kind) == "made" and String(ev.data.get("process", "")) == "folded" and not ev.who.is_empty() and int(ev.who[0]) != world.pc:
			for it in ev.data.get("made", {}):
				if (makers.get(String(it), []) as Array).size() == 1:
					did["pr:" + String(makers[String(it)][0])] = true
	var pc = world.pc_entity()
	var pc_home := Places.home_id(world, pc) if pc != null else ""
	for pid in DayLog.villages(world):
		if pid == pc_home:
			continue
		for st in Places.in_area(world, Places.area(world, pid)):
			did["bu:" + String(st.type)] = true
	var missing := {}
	var done := {}
	var labels := {}
	for c in uni:
		var miss := []
		var n := 0
		for id in uni[c]:
			var key: String = ("bu:" if c == "build" else ("sp:" if c == "cast" else "pr:")) + String(id)
			if did.has(key):
				n += 1
			else:
				miss.append(String(id))
				var kind := "structures" if c == "build" else ("spells" if c == "cast" else "processes")
				labels[String(id)] = String(defs.get_def(kind, String(id)).get("label", id))
		miss.sort()
		missing[c] = miss
		done[c] = n
	# 1.3: which of those villagers never had the chance at (no inputs, skill, recipe, plan, station,
	# season, ground, or animal in the run), and why; only the rest count against parity
	var had := {}
	for k in DayLog.HAD_KEYS:
		had[k] = {}
	for l in lines:
		if String(l.get("p", "")) == "had":
			_had_add(had, l)
	_had_add(had, DayLog.had_now(world, defs))
	var never := {}
	var no_chance := {}
	var tags := {}
	for c in missing:
		if c == "cast":
			continue
		var nv := []
		var nc := {}
		for id in missing[c]:
			var why := chance_lacked(world, defs, c, String(id), had, tags)
			if why == "":
				nv.append(id)
			else:
				nc[id] = why
		never[c] = nv
		no_chance[c] = nc
	var known := []
	for id in missing.get("cast", []):
		if had.spl.has(String(id)):
			known.append(id)
	var spells := {"never": (missing.get("cast", []) as Array).size(), "of": counts_of(uni, "cast"), "known": known}
	var pc_only := []
	for key in pc_did:
		if not did.has(key) and cat_of.has(key):
			pc_only.append(String(key).get_slice(":", 1))
	pc_only.sort()
	var counts := {}
	for c in uni:
		counts[c] = (uni[c] as Array).size()
	return {"universe": counts, "villagers": done, "missing": missing, "never": never, "no_chance": no_chance,
			"spells": spells, "pc_only": pc_only, "labels": labels}


static func counts_of(uni: Dictionary, c: String) -> int:
	return (uni.get(c, []) as Array).size()


static func _had_add(had: Dictionary, l: Dictionary) -> void:
	for k in DayLog.HAD_KEYS:
		if not l.has(k):
			continue
		if k == "sk":
			for sk in l.sk:
				had.sk[String(sk)] = maxi(int(had.sk.get(String(sk), -1)), int(l.sk[sk]))
		else:
			for id in l[k]:
				had[k][String(id)] = 1


## Why no villager had the chance to do `id` (category `c`) in the run, "" if someone did.
static func chance_lacked(world, defs, c: String, id: String, had: Dictionary, tags: Dictionary) -> String:
	if c == "build":
		var b: Dictionary = defs.get_def("structures", id).build
		if bool(b.get("plan", false)) and not had.kn.has(Knowledge.structure_key(id)):
			return "no villager knew the plan"
		var bsk := String(b.get("skill", ""))
		if int(b.get("min_level", 0)) > int(had.sk.get(bsk, 0)):
			return "needs %s %d (best %d)" % [bsk, int(b.min_level), int(had.sk.get(bsk, 0))]
		return _inputs_lacked(defs, b.get("inputs", []), had)
	var d: Dictionary = defs.get_def("processes", id)
	var key := Knowledge.process_key(id)
	if Knowledge.is_recipe(defs, key) and not Knowledge.is_default(defs, key) and not had.kn.has(key):
		return "no villager knew the recipe"
	var req: Dictionary = d.get("requires", {})
	var skill := String(d.get("skill", ""))
	if req.has("lore") and not had.lo.has(String(req.lore)):
		return "no villager had the lore"
	if bool(req.get("taught", false)) and not had.sk.has(skill):
		return "no villager was taught %s" % skill
	var lv = req.get("skill_level", {})
	if not lv is Dictionary:
		lv = {skill: lv}   # (a number: the process's own skill)
	for sk in lv:
		if int(had.sk.get(String(sk), 0)) < int(lv[sk]):
			return "needs %s %d (best %d)" % [String(sk), int(lv[sk]), int(had.sk.get(String(sk), 0))]
	if req.has("station") and not had.st.has(String(req.station)) and not (req.has("also_station") and had.st.has(String(req.also_station))):
		if not tags.has("station:" + String(req.station)):   # (a ruin or a cairn stands out on the land, not in a village)
			tags["station:" + String(req.station)] = _station_near_villages(world, defs, String(req.station))
		if not tags["station:" + String(req.station)]:
			return "no %s in or near any village" % String(req.station).replace("_", " ")
	if req.has("season"):
		var any := false
		for se in req.season:
			any = any or had.se.has(String(se))
		if not any:
			return "out of season all run"
	for tk in ["terrain_tag", "terrain"]:
		if req.has(tk):
			var tag := String(req[tk])
			if not tags.has(tag):
				tags[tag] = _tag_near_villages(world, tag)
			if not tags[tag]:
				return "no %s ground near a village" % tag
	if req.has("tool") and not had.it.has(String(req.tool)):
		return "no villager had a %s" % String(req.tool).replace("_", " ")
	if req.has("tool_any"):
		var t := false
		for it in req.tool_any:
			t = t or had.it.has(String(it))
		if not t:
			return "no villager had the tool"
	var aw = d.get("animal_work")
	if aw is Dictionary:
		var kind := String(aw.get("animal", ""))
		if String(aw.get("work", "")) == "tame":
			if not had.fe.has(kind):
				return "no stray or feral %s" % kind
		elif not had.an.has(kind):
			return "no village kept a %s" % kind
	return _inputs_lacked(defs, d.get("inputs", []), had)


static func _inputs_lacked(defs, inputs: Array, had: Dictionary) -> String:
	for inp in inputs:
		var it := String(inp.item)
		if not had.it.has(it):
			return "no villager had %s" % String(defs.get_def("items", it).get("label", it)).to_lower()
	return ""


static func _station_near_villages(world, defs, tag: String) -> bool:
	var areas := []
	for pid in DayLog.villages(world):
		areas.append(Places.area(world, pid).grow(TAG_REACH))
	for s in world.structures:
		if tag in defs.get_def("structures", String(s.type)).get("station_tags", []):
			for a in areas:
				if a.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
					return true
	return false


static func _tag_near_villages(world, tag: String) -> bool:
	for pid in DayLog.villages(world):
		if Chronicle.tag_tiles_in(world, Places.area(world, pid).grow(TAG_REACH), tag) > 0:
			return true
	return false


static func _push(d: Dictionary, k: String, v) -> void:
	var l: Array = d.get(k, [])
	l.append(v)
	d[k] = l


## The report's facts for a world and its lines.
static func report(world, defs, lines: Array, chains: Chains, source: Dictionary, seeking: Seeking = null) -> Dictionary:
	if chains == null:   # (a save or a pull: what the event log still holds)
		chains = Chains.new()
		for ev in world.events:
			if ev.kind == "round_dealt" or ev.kind == "trader_dealt":
				chains.feed(world, ev)
	var all := lines.duplicate()
	all.append_array(now_lines(world, defs))
	var villages := {}
	for pid in DayLog.villages(world):
		var c: Vector2i = Places.area(world, pid).get_center()
		villages[pid] = {"label": Places.label(world, pid), "x": c.x, "y": c.y}
	var t0 := Time.get_ticks_usec()
	var probs: PackedStringArray = Invariants.check(world, defs)
	var inv_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var first := []
	for i in mini(12, probs.size()):
		first.append(probs[i])
	var out := source.duplicate()
	out.merge({"v": 1, "seed": int(world.world_seed), "day": Clock.day(world.time), "year_days": Clock.year_days(defs.config.calendar),
			"villages": villages, "lines": all, "chains": chains.result(), "markets": markets(world, defs),
			"invariants": {"count": probs.size(), "first": first, "ms": snappedf(inv_ms, 0.1)},
			"parity": parity(world, defs, lines), "links": links(world, defs), "metric_words": DayLog.METRIC_WORDS})
	if seeking != null and seeking.days > 0:
		out["seeking"] = seeking.result()
	return out


## 1.5 (report_links; the designer: "what other missing links between needs and items/behaviour are
## there?", then "add that as a check to our world report"): what each need is fed by (every key of its
## `change` in the data) and every kind of life goal, and how many villagers go without each now.
## scripts/expectations.json `links` says who seeks each; one it doesn't name is a source nobody
## has thought about. {sources: {"need.key": villagers without it, or -1: not counted}, goals: {kind:
## villagers whose aim it is}, people}. Reads only.
static func links(world, defs) -> Dictionary:
	var sources := {}
	for id in defs.ids("needs"):
		for k in defs.get_def("needs", id).change:
			sources["%s.%s" % [id, k]] = -1
	var goals := {}
	for id in defs.ids("goals"):
		goals[String(defs.get_def("goals", id).kind)] = 0
	var people := 0
	for e in world.living_people():
		var home := Places.home_id(world, e)
		if e.id == world.pc or e.kind != "person" or home == "" or Places.is_group_home(home):
			continue
		people += 1
		var g: Dictionary = e.ai.get("aim", {})
		if defs.has("goals", String(g.get("id", ""))):
			goals[String(defs.get_def("goals", String(g.id)).kind)] += 1
		var without := lacks(world, defs, e)
		for k in without:
			if sources.has(k):
				sources[k] = maxi(0, int(sources[k])) + (1 if without[k] else 0)
	return {"sources": sources, "goals": goals, "people": people}


## What of a need's sources `e`, of a village, goes without now: {"need.key": true or false}.
static func lacks(world, defs, e) -> Dictionary:
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var Standing = Lazy.l("res://sim/systems/standing.gd")
	var Comfort = Lazy.l("res://sim/systems/comfort.gd")
	var Pets = Lazy.l("res://sim/systems/pets.gd")
	var home := Places.home_id(world, e)
	var c: Dictionary = defs.get_def("needs", "belonging").change
	var without := {}
	without["belonging.per_pet"] = not Pets.has_fed_pet(world, defs, e)
	without["belonging.per_shared_view"] = float(e.ai.get("fit", 0)) <= 0.0
	without["belonging.per_shared_land"] = float(e.ai.get("land_fit", 0)) <= 0.0
	without["belonging.per_bond"] = not world.bond_index().get(e.id, []).any(func(b) -> bool:
		var o = world.entities.get(b.b if b.a == e.id else b.a)
		return o != null and o.alive and o.kind == "person" and world.opinions.get(Vector2i(e.id, o.id), 0.0) >= c.opinion_at_least)
	var had: Array = Needs.together_parts(world, defs, e, c).map(func(part) -> String: return String(part[0]))
	for pair in [["home", "per_housemate"], ["work", "per_work"], ["talk", "per_chat"], ["feast", "per_feast"]]:
		without["belonging." + pair[1]] = not had.has(pair[0])
	var safe: Dictionary = Standing.safety(world, defs, e, defs.get_def("needs", "safety").change)
	for pair in [["shelter", "shelter"], ["fire", "fire"], ["walls", "security_per_point"], ["health", "health"]]:
		without["safety." + pair[1]] = not safe.has(pair[0])
	without["safety.light"] = int(Standing._place_facts(world, defs, home)[3]) == 0
	var est: Dictionary = Standing.esteem(world, e, defs.get_def("needs", "esteem").change)
	without["esteem.per_regard"] = float(est.avg) <= 0.0
	without["esteem.per_admirer"] = int(est.admirers) == 0
	without["esteem.per_dyed"] = float(est.dress) <= 0.0
	var com: Dictionary = Comfort.parts(world, defs, e, defs.get_def("needs", "comfort").change)
	for k in ["bed", "roof", "clothes", "variety", "feast"]:   # (expected at their home's standing, and lacking)
		without["comfort." + k] = float(com.get(k, 0.0)) < 0.0
	for k in ["paths", "hanging"]:   # (had, never expected)
		without["comfort." + k] = not com.have.has(k)
	return without


## 1.3.2 (day_log_phone; the designer: "its market day in ardbakk and I can't see anyone visiting"): each
## village with a stall, its market days so far in the event log (from the day the stall went up, today
## left out: it isn't over), and those that somebody from elsewhere came to: village -> {days, met, near}
## (near: how many other lived-in villages are within a round's reach).
static func markets(world, defs) -> Dictionary:
	var out := {}
	if world.events.is_empty():
		return out
	var today: int = Clock.day(world.time)
	for pid in DayLog.villages(world):
		if not Mercantile.holds_market(world, defs, pid):
			continue
		var stall = Lazy.l("res://sim/systems/buildings.gd").market(world, defs, pid)
		var first: int = Clock.day(int(world.events[0].t)) + 1
		var came := {}
		for ev in world.events:
			var k := String(ev.kind)
			var d: Dictionary = ev.data
			if k == "built" and stall != null and int(d.get("structure", -1)) == int(stall.id):
				first = maxi(first, Clock.day(int(ev.t)) + 1)
			elif (k == "round_dealt" or k == "round_called") and String(d.get("to", "")) == pid:
				came[Clock.day(int(ev.t))] = true
			elif (k == "trader_at" or k == "trader_dealt") and String(d.get("place", "")) == pid:
				came[Clock.day(int(ev.t))] = true
		var n := 0
		var met := 0
		for day in range(first, today):
			if Mercantile.is_market_day(world, defs, pid, day):
				n += 1
				met += 1 if came.has(day) else 0
		var near := 0
		var mid := Vector2(Places.area(world, pid).get_center())
		for o in DayLog.villages(world):
			if o != pid and not Places.members(world, o).is_empty() and Vector2(Places.area(world, o).get_center()).distance_to(mid) <= Rounds.REACH:
				near += 1
		out[pid] = {"days": n, "met": met, "near": near}
	return out


## Reads a world file (a save or a pull's world.json): {world, error}.
static func read_world(path: String, defs) -> Dictionary:
	var r: Dictionary = Store.read_world_file(path, defs)
	if r.world != null:
		r.world._defs = defs
	return r
