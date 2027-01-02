extends SceneTree
## 1.3 (report_reasons, report_parity): the world report's reasons and parity. The AI notes each
## choice's reason only while the debug day log asks it to, and noting it leaves the world byte for
## byte as it was (the fingerprints can't move); every choice has a reason kind; a need or want
## already met, a goal that gets nowhere, and three of a household on one chore are each named in the
## day's line; a far village's day is summed by the want each piece of work served; parity lists what
## the player can do that no villager did, and the allow-list takes the player's own out of it; a
## release build notes nothing. tests/test_report131.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const Args := preload("res://tools/args.gd")
const Clock := preload("res://sim/core/clock.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const AI := preload("res://sim/systems/ai.gd")
const Gather := preload("res://tools/report_gather.gd")
const Why := preload("res://sim/core/why.gd")
const DayLog := preload("res://view/day_log.gd")

const SEED := 3
const LIVE_HOURS := 30
const SKIP_DAYS := 3
const Longing := preload("res://sim/systems/longing.gd")
const KINDS := ["n", "w", "a", "b", "c", "i", "?", "o"]   # (1.6: "o", for themselves: systems/longing.gd)

var defs: Defs
var args := {}
var repo := ""
var on_world = null    # the run with reasons noted (scenarios after the first read it)
var on_lines := []
var on_seeking = null   # 1.6 (links_happen): who went after what they lacked, over the same run
var whole_from := 0    # on_lines from here are whole skipped days (the first skipped day shares its date with the lived one's end)
var off_world = null   # the run without: a scratch world the injected scenarios change by hand


func _initialize() -> void:
	args = Args.parse()
	repo = ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	var only := String(args.get("only", ""))
	for name in ([only] if only != "" else ["noting_reasons_leaves_the_world_as_it_was", "every_choice_carries_a_reason", "a_met_need_or_want_is_named",
			"a_goal_that_gets_nowhere_is_named", "three_on_one_chore_is_a_pile_up", "far_days_are_summed_by_the_want_served",
			"parity_lists_what_no_villager_did", "the_short_are_watched", "what_befell_them_is_counted", "release_builds_note_nothing"]):
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _digest(w) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "x")
	d.erase("saved_at_utc")
	return Codec.to_json(d).sha256_text()


## A fresh world on the data's map: LIVE_HOURS lived, then SKIP_DAYS by the day step. With `noted`,
## a day log ticks over it all (and so turns the AI's notes on); without, nothing reads it and the
## notes stay off. [world, lines].
func _run(noted: bool) -> Array:
	AI.why_on = false
	Why.on = false
	Why.did = {}
	AI.why = {}
	AI.why_far = {}
	var w := World.new()
	w.found(defs, SEED, "2026-12-27T00:00:00Z", true, {})
	w._defs = defs
	var dl := DayLog.new()
	var lines := []
	var seeking = null
	if noted:
		dl.tick(w, defs)
		seeking = Gather.Seeking.new()
		on_seeking = seeking
	for h in LIVE_HOURS:
		Sim.run(w, defs, Clock.HOUR)
		var pc = w.pc_entity()
		if pc.alive:
			for n in defs.ids("needs"):
				pc.needs[n] = maxf(float(pc.needs[n]), 60.0)
			pc.health = 100.0
		if noted:
			lines.append_array(dl.tick(w, defs))
			seeking.hour(w, defs)
	w.pc_entity().action = null
	Skip.begin(w, defs)
	dl.weight_most = 24
	for d in SKIP_DAYS:
		Chronicle.day(w, defs)
		if noted:
			lines.append_array(dl.tick(w, defs))
			if d == 0:
				whole_from = lines.size()
	return [w, lines]


func noting_reasons_leaves_the_world_as_it_was() -> String:
	var off: Array = _run(false)
	if not AI.why.is_empty() or not AI.why_far.is_empty():
		return "nothing turned the notes on, yet %d choices were noted" % AI.why.size()
	var a := _digest(off[0])
	off_world = off[0]
	var on: Array = _run(true)
	if not AI.why_on:
		return "the day log didn't turn the notes on (a debug build)"
	var b := _digest(on[0])
	on_world = on[0]
	on_lines = on[1]
	print("    off %s, on %s; %d choices noted" % [a.substr(0, 16), b.substr(0, 16), AI.why.size()])
	if a != b:
		return "noting reasons changed the world: %s against %s" % [a.substr(0, 16), b.substr(0, 16)]
	if AI.why.is_empty():
		return "a day and more lived, and no choice noted"
	return ""


func every_choice_carries_a_reason() -> String:
	if on_world == null:
		return "no run"
	var kinds := {}
	var unmapped := []
	for id in AI.why:
		var r: Array = AI.why[id]
		var reason := String(r[1])
		var kind := reason.get_slice(":", 0)
		if not kind in KINDS:
			return "a reason of no known kind: %s for %s" % [reason, r[0]]
		if reason == "?":
			unmapped.append(String(r[0]))
		kinds[kind] = int(kinds.get(kind, 0)) + 1
	print("    noted now, by kind: %s" % kinds)
	if not unmapped.is_empty():
		return "goals the reasons don't know (add them to AI's WHY_ lists): %s" % unmapped
	var rk := 0
	var rs := 0
	for l in on_lines:
		if l.has("rk"):
			for k in l.rk:
				rk += int(l.rk[k])
				if not String(k) in KINDS + ["met"]:
					return "a line's reason kind %s" % k
		for k in l.get("rs", {}):
			rs += int(l.rs[k])
	if rk == 0:
		return "no line carries the hours' reasons"
	if rs > rk:
		return "the reasons listed (%d h) are more than the hours sampled (%d h)" % [rs, rk]
	return ""


## Two villagers out of tier 3 who share a home, and someone else not the player [a, b] (or []).
## 1.7 (report_metrics, raids_by_kind): what befalls people is counted by village and by kind.
func what_befell_them_is_counted() -> String:
	var w := World.new()
	w.found(defs, SEED, "2026-12-27T00:00:00Z", true, {})
	var folk: Array = []
	var pid := ""
	for pl in w.map.places:
		folk = Places.members(w, String(pl.id)).filter(func(e): return e.id != w.pc)
		if folk.size() >= 3:
			pid = String(pl.id)
			break
	var other := ""
	for pl in w.map.places:
		if String(pl.id) != pid:
			other = String(pl.id)
	var wolf = null
	for e in w.entities.values():
		if e.kind == "animal":
			wolf = e
			break
	if folk.size() < 3 or wolf == null:
		return "no village of three, or no animal"
	var t0: int = w.time
	w.time += 60
	for i in 2:   # (two bites are one setting upon)
		w.record("attacked", [wolf.id, folk[0].id], {"target": folk[0].id})
	w.record("died", [folk[0].id], {"cause": "wounds"})
	w.record("attacked", [folk[2].id, folk[1].id], {"target": folk[1].id})
	w.record("died", [folk[1].id], {"cause": "wounds"})
	w.record("fell_ill", [folk[2].id], {"disease": "flux"})
	w.record("injured", [folk[2].id], {"injury": "broken_leg"})
	w.record("moved", [folk[2].id], {"from": pid, "to": other})
	w.record("exodus", [folk[1].id, folk[2].id], {"place": pid, "to": other})
	w.record("fire_caught", [], {"place": pid})
	w.record("theft", [folk[2].id], {"place": pid})
	w.record("raided", [folk[2].id], {"place": pid, "from": other, "grudge": true})
	w.record("raided", [folk[2].id], {"place": Places.GROUP_HOME + "9", "from": pid, "greed": 1})
	w.record("raided", [], {"place": "", "from": pid, "told": true})
	w.record("waylaid", [-1], {"from": pid})
	var parts: Dictionary = DayLog.day_events(w, defs, t0, w.time)
	var a: Dictionary = parts.get(pid, {})
	var want := {"aa": 1, "pa": 1, "di": {"animals": 1, "wounds": 1}, "il": {"flux": 1}, "ij": {"broken_leg": 1}, "mo": 3, "fc": 1, "th": 1, "rj": 1, "rv": 2}
	for k in want:
		if a.get(k) != want[k]:
			return "%s: %s, not %s (%s)" % [k, a.get(k), want[k], a]
	if int(parts.get(other, {}).get("mi", 0)) != 3:
		return "three came to the other village: %s" % [parts.get(other)]
	if parts.get("band") != {"ra": 2, "rg": 1, "wl": 1}:
		return "the bands': %s" % [parts.get("band")]
	return ""


func _pair(w) -> Array:
	var by := {}
	for e in w.living_people():
		if e.kind != "person" or e.id == w.pc or int(e.tier) >= 3 or e.ai.has("trader"):
			continue
		var h: String = Places.home_id(w, e)
		if h == "" or Places.is_group_home(h):
			continue
		var l: Array = by.get(h, [])
		l.append(e)
		by[h] = l
	var best := []
	for h in by:
		if (by[h] as Array).size() > best.size():
			best = by[h]
	return best


func _fresh_log(w) -> DayLog:
	var dl := DayLog.new()
	AI.why_on = true
	AI.why = {}
	dl._from = w.time
	dl._ev_t = w.time
	return dl


func a_met_need_or_want_is_named() -> String:
	if off_world == null:
		return "no run"
	var w = off_world
	var folk := _pair(w)
	if folk.size() < 2:
		return "no household of two out of tier 3"
	w.skipping = false
	var dl := _fresh_log(w)
	var a = folk[0]
	var b = folk[1]
	var home: String = Places.home_id(w, a)
	a.ai["goal"] = "satisfy"
	a.needs["food"] = 100.0
	AI.why[a.id] = ["satisfy", "n:food:hungry", w.time, ""]
	var pri: Dictionary = Priorities.of(w, defs, b)
	var goal := ""
	var key := ""
	for g in AI.WHY_WANT:
		if not pri.has(AI.WHY_WANT[g]):
			goal = g
			key = AI.WHY_WANT[g]
			break
	if goal == "":
		return "the household wants everything at once: %s" % pri.keys()
	b.ai["goal"] = goal
	AI.why[b.id] = [goal, "w:%s:0.5" % key, w.time, ""]
	dl.sample(w, defs, 1)
	var t: Dictionary = dl.tally.get(home, {})
	print("    %s: met %s; rm %s" % [home, t.get("rk", {}).get("met", 0), t.get("rm", {})])
	if int(t.get("rm", {}).get("satisfy", 0)) < 1:
		return "eating while full wasn't named as met: %s" % t
	if int(t.get("rm", {}).get(goal, 0)) < 1:
		return "%s for a want (%s) the household no longer has wasn't named: %s" % [goal, key, t]
	# and a need still felt is not met
	dl.tally = {}
	a.needs["food"] = 10.0
	dl.sample(w, defs, 1)
	t = dl.tally.get(home, {})
	if int(t.get("rm", {}).get("satisfy", 0)) != 0 or int(t.get("rk", {}).get("n", 0)) < 1:
		return "eating while starving was named as met: %s" % t
	return ""


func a_goal_that_gets_nowhere_is_named() -> String:
	if off_world == null:
		return "no run"
	var w = off_world
	var folk := _pair(w)
	if folk.size() < 2:
		return "no household of two out of tier 3"
	w.skipping = false
	var dl := _fresh_log(w)
	var a = folk[0]
	var b = folk[1]
	var home: String = Places.home_id(w, a)
	var t0: int = w.time
	a.ai["goal"] = "tend_fire"
	AI.why[a.id] = ["tend_fire", "c:fire", t0, ""]
	b.ai["goal"] = "gather_food"
	AI.why[b.id] = ["gather_food", "w:food:0.5", t0, ""]
	b.inventory.append({"item": "firewood", "qty": 0, "spoil": 0.0})   # (b's pack changes each hour: something to show)
	var st: Dictionary = b.inventory[b.inventory.size() - 1]
	for h in 5:
		w.time += Clock.HOUR
		st.qty = int(st.qty) + 1
		dl.sample(w, defs, 1)
	b.inventory.erase(st)
	var gs: Dictionary = dl.tally.get(home, {}).get("gs", {})
	print("    %s held 5 h: gs %s" % [home, gs])
	if int(gs.get("tend_fire", 0)) < 2:
		return "a fire tended 5 hours with nothing to show for it wasn't named: %s" % gs
	if gs.has("gather_food"):
		return "food gathered into the pack every hour was named as getting nowhere: %s" % gs
	# an event of theirs is something to show
	dl = _fresh_log(w)
	t0 = w.time
	AI.why[a.id] = ["tend_fire", "c:fire", t0, ""]
	for h in 5:
		w.time += Clock.HOUR
		w.record("fed_fire", [a.id], {"fire": -1, "hours": 1.0, "lit": false})
		dl.sample(w, defs, 1)
	gs = dl.tally.get(home, {}).get("gs", {})
	if gs.has("tend_fire"):
		return "a fire fed every hour was named as getting nowhere: %s" % gs
	return ""


func three_on_one_chore_is_a_pile_up() -> String:
	if off_world == null:
		return "no run"
	var w = off_world
	w.skipping = false
	var folk := _pair(w)
	if folk.size() < 3:   # (lift a household's people to tier 2 for the look: reads only)
		for e in w.living_people():
			if e.kind == "person" and e.id != w.pc and int(e.tier) >= 3:
				var h: String = Places.home_id(w, e)
				if h != "" and Places.members(w, h).size() >= 3:
					for o in Places.members(w, h):
						o.tier = 2
					break
		folk = _pair(w)
	if folk.size() < 3:
		return "no household of three"
	var home: String = Places.home_id(w, folk[0])
	var dl := _fresh_log(w)
	for i in 3:
		folk[i].ai["goal"] = "tend_fire"
		AI.why[folk[i].id] = ["tend_fire", "c:fire", w.time, ""]
	for i in range(3, folk.size()):
		folk[i].ai["goal"] = "idle"
		AI.why[folk[i].id] = ["idle", "i", w.time, ""]
	dl.sample(w, defs, 1)
	var wp: Dictionary = dl.tally.get(home, {}).get("wp", {})
	print("    %s, three at the hearth: wp %s" % [home, wp])
	if int(wp.get("tend_fire", 0)) < 1:
		return "three of a household at one hearth wasn't named: %s" % wp
	dl = _fresh_log(w)
	folk[2].ai["goal"] = "idle"
	AI.why[folk[2].id] = ["idle", "i", w.time, ""]
	AI.why[folk[0].id] = ["tend_fire", "c:fire", w.time, ""]
	AI.why[folk[1].id] = ["tend_fire", "c:fire", w.time, ""]
	dl.sample(w, defs, 1)
	wp = dl.tally.get(home, {}).get("wp", {})
	if wp.has("tend_fire"):
		return "two at the hearth were named as a pile-up: %s" % wp
	# three at one hearth, each a different target, is not one target
	dl = _fresh_log(w)
	for i in 3:
		folk[i].ai["goal"] = "build"
		AI.why[folk[i].id] = ["build", "c:build", w.time, "claim:plan:%d" % (900 + i)]
	dl.sample(w, defs, 1)
	wp = dl.tally.get(home, {}).get("wp", {})
	if wp.has("build"):
		return "three at three different plans were named as a pile-up: %s" % wp
	return ""


const FAR_WANTS := ["meals", "fuel", "lay_by", "clothes", "fodder", "fields", "strain", "enchant", "smith", "plan", "ford", "hides",
		"hemp", "writing", "dyes", "maps", "cart", "sell", "food", "plantings", "plant", "sward", "paths", "cloth", "garments",
		"clear", "project", "aim", "idle"]


func far_days_are_summed_by_the_want_served() -> String:
	if on_world == null:
		return "no run"
	var w = on_world
	var per_day: float = float(defs.config.chronicle.work_hours_per_day)
	var n := 0
	var wants := {}
	for i in on_lines.size():
		var l: Dictionary = on_lines[i]
		if not l.has("fw"):
			continue
		n += 1
		var sum := 0.0
		for k in l.fw:
			if not String(k) in FAR_WANTS and not (String(k).begins_with("own:") and not Longing.source(String(k).get_slice(":", 2)).is_empty()):
				return "a far day's want of no known kind: %s" % k
			sum += float(l.fw[k])
			wants[k] = true
		var people := maxi(1, int(l.get("n", 1)))
		# (a garment or a meal begun with the day's last minutes is finished: up to a round of it over, each)
		if i >= whole_from and sum > (per_day + 2.0) * people * maxi(1, int(l.get("s", 1))) + 0.5:
			return "%s's day %d of %d people summed to %.1f work hours (at most %.0f a head): %s" % [l.p, l.d, people, sum, per_day, l.fw]
	print("    %d village-days with a far day's summary; wants seen: %s" % [n, wants.keys()])
	if n < DayLog.villages(w).size():
		return "the skipped days gave only %d village-days a summary" % n
	if not wants.has("food") and not wants.has("fuel"):
		return "no far day spent on food or fuel: %s" % wants.keys()
	return ""


func parity_lists_what_no_villager_did() -> String:
	if on_world == null:
		return "no run"
	var w = on_world
	var par: Dictionary = Gather.parity(w, defs, on_lines)
	var procs: int = int(par.universe.get("make", 0)) + int(par.universe.get("tend", 0)) + int(par.universe.get("sing", 0)) + int(par.universe.get("do", 0))
	if procs != defs.ids("processes").size() or int(par.universe.get("cast", 0)) != defs.ids("spells").size():
		return "the universe isn't the data's: %s" % par.universe
	var done := {}
	for ev in w.events:
		if String(ev.kind) == "made" and not ev.who.is_empty() and int(ev.who[0]) != w.pc:
			done[String(ev.data.get("process", ""))] = true
	for c in par.missing:
		for id in par.missing[c]:
			if done.has(id):
				return "%s was made by a villager yet listed as never done" % id
	print("    %s of %s done by villagers; missing %d, never done %d" % [par.villagers, par.universe, _count(par.missing), _count(par.never)])
	# what villagers had is in the lines, and every missing thing is either never done or never had the chance, with why
	var had_lines := on_lines.filter(func(l): return String(l.get("p", "")) == "had")
	if not had_lines.any(func(l): return l.has("it")) or not had_lines.any(func(l): return l.has("sk")) or not had_lines.any(func(l): return l.has("se")):
		return "no 'had' lines with items and skills: %s" % [had_lines.slice(0, 1)]
	for l in had_lines:
		if DayLog._entries(l) > DayLog.HAD_CHUNK:
			return "a 'had' line is over its chunk: %d entries" % DayLog._entries(l)
	for c in par.missing:
		if c == "cast":
			continue
		for id in par.missing[c]:
			var inn: bool = id in par.never[c]
			var why := String(par.no_chance[c].get(id, ""))
			if inn == (why != ""):
				return "%s (%s) must be in exactly one list, with a why for never had the chance" % [id, c]
	if int(par.spells.never) != (par.missing.cast as Array).size() or par.no_chance.has("cast") or par.never.has("cast"):
		return "the spells must be one line, not items: %s" % par.spells
	var x := ""
	for id in par.never.get("make", []):
		x = String(id)
		break
	if x == "":
		return "no craft a villager could have done and didn't in a day and a half?"
	# take away an input of it and it is one nobody had the chance at, saying which
	var inputs: Array = defs.get_def("processes", x).get("inputs", [])
	if not inputs.is_empty():
		var had := {}
		for k in DayLog.HAD_KEYS:
			had[k] = {}
		for l in had_lines:
			Gather._had_add(had, l)
		Gather._had_add(had, DayLog.had_now(w, defs))
		had.it.erase(String(inputs[0].item))
		var why := Gather.chance_lacked(w, defs, "make", x, had, {})
		if not why.begins_with("no villager had"):
			return "%s without its %s should say nobody had it, says '%s'" % [x, inputs[0].item, why]
	# the work tally: a villager's process counts, the player's doesn't, and the day's line takes it
	var someone0 := -1
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc:
			someone0 = e.id
			break
	var was_on := Why.on
	Why.on = true
	Why.did = {}
	Why.by(w, w.pc_entity(), x)
	if not Why.did.is_empty():
		return "the player's own work went into the tally"
	Why.by(w, w.entities[someone0], x)
	if not Why.did.has("pr:" + x):
		return "a villager's %s didn't go into the tally" % x
	var tl := DayLog.new()
	tl._from = w.time
	var pl: Dictionary = tl.parity_line(w, defs, w.time, w.time, 0)
	if not x in pl.get("pr", []) or not Why.did.is_empty():
		return "the day's parity line didn't take the tally: %s" % pl
	Why.on = was_on
	var n: int = w.events.size()
	w.record("made", [w.pc], {"process": x, "made": {}})
	par = Gather.parity(w, defs, on_lines)
	if not x in par.pc_only or not x in par.missing.make:
		return "%s done by the player alone isn't marked so: %s" % [x, par.pc_only]
	var someone := -1
	for e in w.living_people():
		if e.kind == "person" and e.id != w.pc:
			someone = e.id
			break
	w.record("made", [someone], {"process": x, "made": {}})
	par = Gather.parity(w, defs, on_lines)
	if x in par.missing.make or x in par.pc_only:
		return "%s done by a villager is still listed" % x
	# events that stand for a process: a crop sown, an animal tamed, a fish trap set, a ruin searched
	var stands := [["sowed", {"crop": "barley", "field": -1}, "sow_barley"], ["tamed_animal", {"animal": "goat"}, "tame_goat"],
			["snare_set", {"x": 0, "y": 0, "trap": "fish_trap"}, "set_fish_trap"], ["snare_collected", {"got": 0, "was": 0}, "collect_snare"],
			["searched_ruin", {"what": "nothing"}, "search_ruin"], ["slaughtered", {"animal": "pig"}, "slaughter_pig"]]
	for st in stands:
		w.record(String(st[0]), [someone, -1], st[1])
	par = Gather.parity(w, defs, on_lines)
	for st in stands:
		for c in par.missing:
			if String(st[2]) in par.missing[c]:
				return "a villager's %s should stand for %s, still listed" % [st[0], st[2]]
	w.events.resize(n)
	# the allow-list (scripts/expectations.json) takes the player's own out of it, and few is AMBER
	par = Gather.parity(w, defs, on_lines)
	var exp: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(repo.path_join("scripts/expectations.json")))
	var doc := {"source": "test", "day": 3, "year_days": 60, "villages": {}, "lines": [], "chains": {}, "invariants": {"count": 0, "first": []}, "parity": par}
	var allow := {}
	for c in par.missing:
		for id in par.missing[c]:
			allow[id] = "a test"
	allow["spells"] = "a test"   # (the spells' one line)
	exp.parity.allow = allow
	var v := _verdict(doc, exp)
	if String(v.get("parity", {}).get("verdict", "")) != "GREEN":
		return "everything allowed, and parity is %s" % v.get("parity")
	allow.erase(x)   # (x is never done: it counts)
	v = _verdict(doc, exp)
	if String(v.get("parity", {}).get("verdict", "")) != "AMBER" or not x in String(v.parity.why):
		return "one left, and parity is %s" % v.get("parity")
	exp.parity.allow = {}
	v = _verdict(doc, exp)
	if String(v.get("parity", {}).get("verdict", "")) != ("RED" if _count(par.never) > 5 else "AMBER"):
		return "nothing allowed, %d never done, and parity is %s" % [_count(par.never), v.get("parity")]
	print("    %s" % v.parity.why.substr(0, 200))
	return ""


func _count(m: Dictionary) -> int:
	var n := 0
	for c in m:
		n += (m[c] as Array).size()
	return n


func _verdict(doc: Dictionary, exp: Dictionary) -> Dictionary:
	var dir := OS.get_user_data_dir()
	var dp := dir.path_join("report131_doc.json")
	var ep := dir.path_join("report131_exp.json")
	for pair in [[dp, doc], [ep, exp]]:
		var f := FileAccess.open(pair[0], FileAccess.WRITE)
		f.store_string(JSON.stringify(pair[1]))
		f.close()
	var out := []
	var code := OS.execute("python3", [repo.path_join("scripts/world_report.py"), dp, "--json", "--expectations", ep], out, true)
	DirAccess.remove_absolute(dp)
	DirAccess.remove_absolute(ep)
	var v = JSON.parse_string(out[0] if not out.is_empty() else "")
	if code != 0 or not v is Dictionary:
		return {"error": "world_report.py: %d %s" % [code, out]}
	return v


## 1.6 (links_happen): people left dry and lonely, a lived day on: those who went short are counted, with what they did
## about it, and the sums add up. (That counting leaves the world as it was: the first scenario's run has it on.)
func the_short_are_watched() -> String:
	var w := World.new()
	w.found(defs, SEED, "2026-12-27T00:00:00Z", true, {})
	w._defs = defs
	var seeking := Gather.Seeking.new()
	for h in 42:
		if Clock.hour(w.time) == 9:   # (a morning)
			for e in w.living_people():
				if e.id != w.pc:
					e.needs["water"] = 20.0
					e.needs["belonging"] = 10.0
					e._stages.clear()
		Sim.run(w, defs, Clock.HOUR)
		seeking.hour(w, defs)
	var got: Dictionary = seeking.result()
	print("   ", got)
	for k in got.by:
		var r: Dictionary = got.by[k]
		if r.went > r.short or r.had > r.went or r.had_idle > r.short - r.went or (r.went > 0) != (not r.how.is_empty()):
			return "%s doesn't add up: %s" % [k, r]
	var dry: Dictionary = got.by.get("water.empty_after_hours", {})
	if dry.is_empty() or int(dry.went) == 0:
		return "nobody dry went for water: %s" % [got]
	return "" if got.by.keys().any(func(k): return String(k).begins_with("belonging.")) else "the lonely weren't counted: %s" % [got]


func release_builds_note_nothing() -> String:
	var ai := FileAccess.get_file_as_string("res://sim/systems/ai.gd")
	if not "static var why_on := false" in ai or not "\tif why_on:\n\t\t_note_why(world, defs, t)" in ai:
		return "AI must note reasons only behind why_on, off by default"
	var ch := FileAccess.get_file_as_string("res://sim/systems/chronicle.gd")
	if not "if AI.why_on and h > 0.0:" in ch:
		return "the day step must sum its wants only while AI.why_on"
	var dl := FileAccess.get_file_as_string("res://view/day_log.gd")
	if not "AI.why_on = reasons and testing_build()" in dl or not "Why.on = AI.why_on" in dl:
		return "the day log must turn the notes on only in a testing build"
	var wy := FileAccess.get_file_as_string("res://sim/core/why.gd")
	if not "static var on := false" in wy:
		return "the work tally must be off by default"
	var bad := _sim_sets_why("res://sim")
	if bad != "":
		return "the simulation must never turn its own notes on: %s" % bad
	return ""


func _sim_sets_why(dir: String) -> String:
	var d := DirAccess.open(dir)
	if d == null:
		return ""
	for f in d.get_files():
		if f.ends_with(".gd"):
			var src := FileAccess.get_file_as_string(dir.path_join(f))
			if "why_on = true" in src or "why_on=true" in src or "Why.on =" in src or "Why.did[" in src:
				return dir.path_join(f)
			# every tally call sits behind the switch, on the line before
			var ls := src.split("\n")
			for i in ls.size():
				if ("Why.by(" in ls[i] or "Why.done(" in ls[i]) and not "if Why.on" in ls[i] and (i == 0 or not "if Why.on" in ls[i - 1]) and (i < 2 or not "if Why.on" in ls[i - 2]):
					return "%s:%d" % [dir.path_join(f), i + 1]
	for sub in d.get_directories():
		var b := _sim_sets_why(dir.path_join(sub))
		if b != "":
			return b
	return ""
