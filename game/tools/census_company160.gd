extends SceneTree
## 1.6 (docs/BELONGING_160_PLAN.md): company, in made worlds left alone: villages that emptied, small homes that
## grew by asking somebody in, hungry village-days, deaths, the lonely and what they did about it, and how the
## solitary who live alone fare. One line of JSON a world, for scripts to compare.
##   godot --headless --path game --script res://tools/census_company160.gd -- --seeds 1,2,3 [--days 120] [--off] [--again N] [--part table|no_goals]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Needs := preload("res://sim/systems/needs.gd")
const AI := preload("res://sim/systems/ai.gd")
const Company := preload("res://sim/systems/company.gd")
const Longing := preload("res://sim/systems/longing.gd")
const Traits := preload("res://sim/systems/traits.gd")

const WITHIN := 5        # days in which the newly lonely should have done something
const EASED_BY := 10     # ...and days after it in which to look for the good of it
const SMALL := 3

var again := 0


func _initialize() -> void:
	var args := {}
	var raw := OS.get_cmdline_user_args()
	for i in raw.size():
		if raw[i].begins_with("--"):
			args[raw[i].trim_prefix("--")] = raw[i + 1] if i + 1 < raw.size() and not raw[i + 1].begins_with("--") else "1"
	Company.off = args.has("off")
	Company.part = String(args.get("part", ""))
	again = int(args.get("again", "0"))
	var defs := Defs.new()
	defs.load_dir("res://data")
	AI.why_on = true
	for s in String(args.get("seeds", "1")).split(","):
		print("COMPANY ", JSON.stringify(_one(defs, int(s), int(args.get("days", "120")))))
	quit()


func _one(defs, p_seed: int, days: int) -> Dictionary:
	var w := World.new()
	w.found(defs, p_seed, "2026-12-31T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	w.pc_entity().action = null
	for i in again:   # (the same made world, other dice)
		w.rng.randf()
	Skip.begin(w, defs)
	AI.why_who = {}
	AI.why_far = {}
	var out := {"seed": p_seed, "off": Company.off, "part": Company.part, "hungry": 0, "died": 0, "starved": 0, "emptied": 0, "grew": 0, "moves": {}, "src": {}, "lonely": 0, "acted": 0, "eased": 0,
			"lonely_days": 0, "short_days": 0, "kept": {}, "causes": {}, "slain_in": {}, "slain": {}, "slain_by": {}, "band_days": 0, "joined": {}, "left": {}, "fights": {}, "isolated_days": 0, "person_days": 0, "sol_alone": [0, 0.0], "alone": [0, 0.0]}
	var sizes0 := _sizes(w)
	var lonely := {}       # id -> whether lonely the day before
	var spells := []       # {id, at, level, acted (day, -1), eased}
	var open := {}         # id -> its spell still being watched
	var seen: int = w.time
	var small := {}
	for d in days:
		var homes := {}
		for e in w.living_people():
			homes[e.id] = Places.home_id(w, e)
			out.band_days += int(Places.is_group_home(String(homes[e.id])))
		for pid in _sizes(w):
			small[pid] = _sizes(w)[pid]
		Chronicle.day(w, defs)
		var i: int = w.events.size() - 1
		while i >= 0 and int(w.events[i].t) > seen:
			var ev: Dictionary = w.events[i]
			i -= 1
			match String(ev.kind):
				"raided", "clash", "waylaid", "brawl", "set_upon", "went_after", "sally", "mauled", "help_sent", "grudge_formed", "far_band", "band_demand", "turned_to", "took_road":
					var how := String(ev.kind)
					if how == "raided":
						for q in ["war", "led", "told", "grudge", "band"]:
							if ev.data.has(q):
								how += " " + q
								break
					out.fights[how] = int(out.fights.get(how, 0)) + 1
				"band_recruited", "joined_group", "band_formed", "band_joined", "left_group":
					out.joined[String(ev.kind)] = int(out.joined.get(String(ev.kind), 0)) + 1
				"left":
					var before := "?"
					for j in range(i, maxi(-1, i - 12), -1):   # (what put them out: the last thing said of them that hour)
						if int(w.events[j].t) == int(ev.t) and w.events[j].who.has(int(ev.who[0])) and String(w.events[j].kind) in ["turned_out", "driven_out", "took_road", "razed", "left_home", "band_recruited", "duel_begun", "moved"]:
							before = String(w.events[j].kind)
							break
					before += " (home of %d)" % int(small.get(String(ev.data.place), 0))
					out.left[before] = int(out.left.get(before, 0)) + 1
				"moved":
					var why := String(ev.data.why)
					out.moves[why] = int(out.moves.get(why, 0)) + 1
					if why in ["asked", "asked_mate"] and int(small.get(String(ev.data.to), 0)) <= SMALL:
						out.grew += 1
				"died":
					out.died += 1
					out.causes[String(ev.data.get("cause", ""))] = int(out.causes.get(String(ev.data.get("cause", "")), 0)) + 1
					if String(ev.data.get("cause", "")) == "wounds":
						var near := _just_before(w, i, int(ev.who[0]))
						out.slain_in[near] = int(out.slain_in.get(near, 0)) + 1
						var h := String(homes.get(int(ev.who[0]), "?"))
						var what := "band" if ev.data.has("band") or Places.is_group_home(h) else ("village of %d" % int(small.get(h, 0)) if h != "" and h != "?" else "no home")
						if Places.members(w, h).size() == 0 and what.begins_with("village"):
							what += ", the last"
						out.slain[what] = int(out.slain.get(what, 0)) + 1
						for ob in w.obituaries:
							if int(ob.id) == int(ev.who[0]):
								var by := "said" if String(ob.get("by_name", "")) != "" else "unsaid"
								out.slain_by[by] = int(out.slain_by.get(by, 0)) + 1
					out.starved += int(String(ev.data.get("cause", "")) in ["food", "water"])
		seen = w.time
		var did := {}
		for id in AI.why_who:
			for want in AI.why_who[id]:
				var p := String(want).split(":")
				if p[0] == "own" and (p[1] == "belonging" or p[2] == "goal_company"):
					out.src[p[2]] = int(out.src.get(p[2], 0)) + 1
					did[id] = true
		AI.why_who = {}
		AI.why_far = {}
		for e in w.living_people():
			var home := Places.home_id(w, e)
			if e.id == w.pc or e.kind != "person" or home == "" or Places.is_group_home(home) or e.ai.has("trader") or e.ai.has("undead"):
				continue
			var lvl := float(e.needs.get("belonging", 100.0))
			var st := String(Needs.stage_of(defs, e, "belonging").get("id", ""))
			out.person_days += 1
			out.lonely_days += int(st != "")
			out.short_days += int(Longing.short_of(defs, e, "belonging") > 0.0)
			out.isolated_days += int(st == "isolated")
			if Needs.housemates(w, e) == 0:
				var k: String = "sol_alone" if "solitary" in Traits.of(defs, e) else "alone"
				out[k][0] += 1
				out[k][1] += lvl
			if st != "" and lonely.has(e.id) and not lonely[e.id] and not open.has(e.id):
				open[e.id] = {"at": d, "lvl": lvl, "acted": -1, "eased": false}
				spells.append(open[e.id])
			lonely[e.id] = st != ""
			if open.has(e.id):
				var s: Dictionary = open[e.id]
				if int(s.acted) < 0 and did.has(e.id) and d - int(s.at) <= WITHIN:
					s.acted = d
				if (int(s.acted) >= 0 and (st == "" or lvl > float(s.lvl) + 3.0)):
					s.eased = true
				if int(s.acted) < 0 and d - int(s.at) <= WITHIN:   # (what kept them from it, by the day)
					var kept := _kept(w, defs, e)
					out.kept[kept] = int(out.kept.get(kept, 0)) + 1
				if d - int(s.at) > WITHIN + (EASED_BY if int(s.acted) >= 0 else 0) or s.eased:
					open.erase(e.id)
		for pid in _lived(w):
			var n: int = Places.members(w, pid).size()
			if Places.food_at(w, defs, Places.area(w, pid)) < n * Raids.per_day_food(defs):
				out.hungry += 1
	var after := _sizes(w)
	out.emptied = sizes0.keys().filter(func(p): return not after.has(p)).size()
	out["emptied_small"] = sizes0.keys().filter(func(p): return not after.has(p) and int(sizes0[p]) <= SMALL).size()
	for s in spells:
		if int(s.at) < days - WITHIN - EASED_BY:
			out.lonely += 1
			out.acted += int(int(s.acted) >= 0)
			out.eased += int(int(s.acted) >= 0 and s.eased)
	out["sizes0"] = sizes0.values()
	out["sizes1"] = after.values()
	out.sizes0.sort()
	out.sizes1.sort()
	var lv := []
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc and w.place_ids.has(Places.home_id(w, e)):
			lv.append(roundi(float(e.needs.get("belonging", 100.0))))
	lv.sort()
	out["levels"] = [lv[lv.size() / 10], lv[lv.size() / 4], lv[lv.size() / 2], lv[lv.size() * 3 / 4]] if not lv.is_empty() else []
	out["people"] = lv.size()
	for k in ["sol_alone", "alone"]:
		out[k] = [out[k][0], snappedf(out[k][1] / maxf(1.0, out[k][0]), 0.1)]
	return out


## What the event log has just before somebody's death that names them, or else the last thing before it.
func _just_before(w, i: int, id: int) -> String:
	var last := ""
	for j in range(i, maxi(-1, i - 60), -1):
		var k := String(w.events[j].kind)
		if last == "":
			last = k
		if w.events[j].who.has(id) and not k in ["chatted", "went_to_see", "learned", "practised"]:
			return k
	return "?" + last


func _kept(w, defs, e) -> String:
	var hid := Places.home_id(w, e)
	if e.in_break:
		return "in a break"
	if not Longing.free_to(w, defs, e):
		return "home short of food"
	if Places.members(w, hid).any(func(o): return o != e and o.kind == "person" and not o.in_break and not Company._out(w, o) and o.id != w.pc):
		return "hours, with somebody at home"
	if Clock.day(w.time) - int(e.ai.get(Company.SEEN, -9)) < Company.REST_DAYS:
		return "called lately"
	var c := {"light": true, "home": Places.home_area(w, e), "hid": hid}
	if Company._folk(w, defs, e, c).is_empty():
		return "nobody to call on"
	return "hours: %d" % int(Company._best_way(w, defs, e, {"light": true}).get("hours", 0))


func _sizes(w) -> Dictionary:
	var out := {}
	for pid in _lived(w):
		out[pid] = Places.members(w, pid).size()
	return out


func _lived(w) -> Array:
	return w.map.places.filter(func(p): return not Places.members(w, String(p.id)).is_empty()).map(func(p): return String(p.id))
