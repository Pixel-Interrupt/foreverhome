extends SceneTree
## 1.3 (world_report): the world report and the debug day log. The report reads a fixture save and a
## short fresh world and gives every expectation a verdict (scripts/world_report.py, called here for
## the verdicts); a village with its stores emptied and its people hungry goes RED for subsisting;
## the day log writes only when enabled (the screen enables it only in a debug build), rotates, and
## keeps its lines small; the day's turn is cheap on the designer's world (--playtest <world file>,
## else the newest fixture). tests/test_report130.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const Args := preload("res://tools/args.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Gather := preload("res://tools/report_gather.gd")
const DayLog := preload("res://view/day_log.gd")

const FIXTURE := "fixtures/saves/v17_cylinder.json"
const VERDICTS := ["subsist", "beyond", "trade", "raids", "need", "strain", "invariants"]
const LINE_MOST := 900      # bytes a line, at most
const PIECE_MOST_MS := 40.0  # the longest piece of the day's turn on the designer's world, made a piece a look as the phone makes it (1.7)

var defs: Defs
var args := {}
var repo := ""


func _initialize() -> void:
	args = Args.parse()
	repo = ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["the_report_reads_a_fixture_save", "a_short_fresh_world_gets_every_verdict", "a_village_emptied_and_hungry_goes_red",
			"the_day_log_writes_only_when_enabled", "the_day_turn_is_cheap"]:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The verdicts scripts/world_report.py gives a report: {id: {verdict, why}}, or {"error": ...}.
func _verdicts(doc: Dictionary, tag: String) -> Dictionary:
	var path := OS.get_user_data_dir().path_join("report130_%s.json" % tag)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc))
	f.close()
	var out := []
	var code := OS.execute("python3", [repo.path_join("scripts/world_report.py"), path, "--json"], out, true)
	DirAccess.remove_absolute(path)
	var v = JSON.parse_string(out[0] if not out.is_empty() else "")
	if code != 0 or not v is Dictionary:
		return {"error": "world_report.py: %d %s" % [code, out]}
	return v


func _every_verdict(v: Dictionary) -> String:
	if v.has("error"):
		return String(v.error)
	for k in VERDICTS:
		if not v.has(k) or not String(v[k].get("verdict", "")) in ["GREEN", "AMBER", "RED"] or String(v[k].get("why", "")) == "":
			return "no verdict for %s: %s" % [k, v.get(k)]
	return ""


func _say(v: Dictionary) -> void:
	for k in VERDICTS:
		if v.has(k):
			print("    %s %s: %s" % [v[k].verdict, k, v[k].why])


func the_report_reads_a_fixture_save() -> String:
	var r: Dictionary = Gather.read_world(repo.path_join(FIXTURE), defs)
	if r.world == null:
		return "the fixture didn't load: %s" % r.error
	var w = r.world
	var lines: Array = Gather.log_lines(w, defs, {})
	var doc: Dictionary = Gather.report(w, defs, lines, null, {"source": "save", "path": FIXTURE, "log_lines": lines.size()})
	var now: Array = (doc.lines as Array).filter(func(l): return String(l.get("src", "")) == "now")
	if now.size() != DayLog.villages(w).size() + 1:
		return "a now line a village and the player's: %d for %d villages" % [now.size(), DayLog.villages(w).size()]
	for l in now:
		if String(l.p) != "pc" and not (l.has("fd") and l.has("n") and l.has("st") and l.has("bl")):
			return "a village's now line lacks its snapshot: %s" % l
	var v := _verdicts(doc, "fixture")
	_say(v)
	return _every_verdict(v)


func a_short_fresh_world_gets_every_verdict() -> String:
	var chains := Gather.Chains.new()
	var r: Dictionary = Gather.fresh(defs, 3, 2, 0, "", chains)
	var w = r.world
	var lines: Array = r.lines
	var per_day: int = DayLog.villages(w).size() + 1
	var days := {}
	for l in lines:
		days[int(l.d)] = int(days.get(int(l.d), 0)) + 1
	if days.size() != 2:
		return "two days lived, lines for %d days: %s" % [days.size(), days]
	for d in days:
		if int(days[d]) < per_day:
			return "day %d: %d lines, a village each and the player's wanted (%d)" % [d, days[d], per_day]
	var sampled := false
	for l in lines:
		if l.has("ns") or l.has("nc"):
			sampled = true
	if not sampled:
		return "two days and nobody ever tired or hungry? (no hourly samples in the lines)"
	var doc: Dictionary = Gather.report(w, defs, lines, chains, {"source": "fresh", "path": "seed 3, 2 days"})
	var v := _verdicts(doc, "fresh")
	_say(v)
	if v.get("invariants", {}).get("verdict", "") != "GREEN":
		return "a fresh world has invariant problems: %s" % v.get("invariants")
	return _every_verdict(v)


## A village whose stores are emptied of food (through the ledger, so the invariants hold) and whose
## people are weak from hunger: subsisting goes RED.
func a_village_emptied_and_hungry_goes_red() -> String:
	var victim := [""]
	var starve := func(w):
		var best := ""
		var most := 0
		for pid in DayLog.villages(w):
			var n: int = Places.members(w, pid).size()
			if n > most and pid != Places.home_id(w, w.pc_entity()):
				most = n
				best = pid
		victim[0] = best
		_empty(w, best)
	var r: Dictionary = Gather.fresh(defs, 3, 0, 0, "", null, starve)
	var w = r.world
	var pid: String = victim[0]
	if pid == "":
		return "no village to empty"
	var dl := DayLog.new()
	var lines := []
	dl.tick(w, defs)
	var Sim = load("res://sim/sim.gd")
	for h in 48:
		Sim.run(w, defs, Clock.HOUR)
		if h % 12 == 0:
			_empty(w, pid)   # (and kept empty: what they find is eaten or put by out of reach)
		lines.append_array(dl.tick(w, defs))
	var mine: Array = lines.filter(func(l): return String(l.p) == pid)
	if mine.is_empty() or float(mine[0].get("fd", 99)) >= 2.0:
		return "the emptied village's first line: %s" % (mine[0] if not mine.is_empty() else "none")
	var hungry := 0
	for l in mine:
		hungry += int(l.get("nc", {}).get("food", 0))
	if hungry <= 0:
		return "its people weak from hunger, no hungry hours counted: %s" % mine
	var doc: Dictionary = Gather.report(w, defs, lines, null, {"source": "fresh", "path": "seed 3, %s emptied" % pid})
	var v := _verdicts(doc, "bad")
	_say(v)
	if v.has("error"):
		return String(v.error)
	if String(v.subsist.verdict) != "RED":
		return "an emptied, hungry village and subsisting is %s: %s" % [v.subsist.verdict, v.subsist.why]
	if not pid in String(v.subsist.why).to_lower() and not Places.label(w, pid).to_lower() in String(v.subsist.why).to_lower():
		return "the RED should name the village (%s): %s" % [pid, v.subsist.why]
	return _every_verdict(v)


func _empty(w, pid: String) -> void:
	for s in Places.stores(w, defs, Places.area(w, pid)):
		var keep := []
		for st in s.storage:
			if float(defs.get_def("items", String(st.item).get_slice("+", 0)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(String(st.item).get_slice("+", 0), -int(st.qty))
			else:
				keep.append(st)
		s.storage = keep
	for e in Places.members(w, pid):
		e.needs["food"] = minf(float(e.needs.get("food", 100.0)), 30.0)
		var pack := []
		for st in e.inventory:
			if float(defs.get_def("items", String(st.item).get_slice("+", 0)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(String(st.item).get_slice("+", 0), -int(st.qty))
			else:
				pack.append(st)
		e.inventory = pack


## The day log writes nothing while not enabled, a line a village and the player's when it is, small
## ones, and rotates past its size. The screen enables it only in a debug build; the simulation never
## touches it.
func the_day_log_writes_only_when_enabled() -> String:
	var r: Dictionary = Gather.read_world(repo.path_join(FIXTURE), defs)
	var w = r.world
	var dir := "user://report130_daylog"
	for f in [DayLog.FILE, DayLog.PREV]:
		DirAccess.remove_absolute(dir.path_join(f))
	var off := DayLog.new()
	off.dir = dir
	var on := DayLog.new()
	on.dir = dir
	var made := 0
	var t0: int = w.time
	off.tick(w, defs)
	on.tick(w, defs)
	for h in 26:   # (reads only: the clock moved by hand, nothing stepped)
		w.time += Clock.HOUR
		made += off.tick(w, defs).size()
	if made == 0:
		return "a disabled log made no lines to keep (it should still make them for the tools)"
	if FileAccess.file_exists(dir.path_join(DayLog.FILE)):
		return "a disabled day log wrote %s" % dir.path_join(DayLog.FILE)
	w.time = t0
	on.reset()
	on.enabled = true
	on.tick(w, defs)
	for h in 26:
		w.time += Clock.HOUR
		on.tick(w, defs)
	var got: Array = DayLog.read(dir.path_join(DayLog.FILE))
	var want: int = DayLog.villages(w).size() + 1
	if got.size() < want:
		return "an enabled log wrote %d lines, a village each and the player's wanted (%d)" % [got.size(), want]
	var most := 0
	for l in got:
		most = maxi(most, JSON.stringify(l).length())
	print("    %d lines a day, %d bytes a day, the longest %d" % [got.size(), on.last_bytes, most])
	if most > LINE_MOST:
		return "a line of %d bytes (at most %d)" % [most, LINE_MOST]
	on.most = 100   # rotation: past its size the file becomes days.prev.jsonl
	for h in 25:
		w.time += Clock.HOUR
		on.tick(w, defs)
	# a day's village and player lines (the first day's "had" lines list everything already known; later ones only what's new)
	if not FileAccess.file_exists(dir.path_join(DayLog.PREV)) or _not_had(DayLog.read(dir.path_join(DayLog.FILE))) != _not_had(got):
		return "past its size the log didn't rotate to %s" % DayLog.PREV
	for f in [DayLog.FILE, DayLog.PREV]:
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
	var main_src := FileAccess.get_file_as_string("res://view/main.gd")
	if not "_day_log.enabled = DayLog.testing_build()" in main_src or not "if not DayLog.testing_build() or world == null" in main_src:
		return "main.gd must enable the day log only in a testing build"
	# 1.3.2 (day_log_phone): the phone's build is the release engine with the committed kind; the public one writes nothing
	if not DayLog.testing(false, "Playtesting") or DayLog.testing(false, "Public Release") or DayLog.testing(false, ""):
		return "the release engine must keep the log in a Playtesting build, and only there"
	var bad := _sim_mentions("res://sim", ["day_log", "DayLog", "days.jsonl"])
	if bad != "":
		return "the simulation must not know the day log: %s" % bad
	return ""


static func _not_had(lines: Array) -> int:
	var n := 0
	for l in lines:
		if String(l.get("p", "")) != "had":
			n += 1
	return n


func _sim_mentions(dir: String, words: Array) -> String:
	var d := DirAccess.open(dir)
	if d == null:
		return ""
	for f in d.get_files():
		if f.ends_with(".gd"):
			var src := FileAccess.get_file_as_string(dir.path_join(f))
			for wd in words:
				if wd in src:
					return dir.path_join(f)
	for sub in d.get_directories():
		var b := _sim_mentions(dir.path_join(sub), words)
		if b != "":
			return b
	return ""


## The day's turn (the lines made) and an hour's sample, timed on the designer's world. 1.7: a piece a look, as the
## screen has it (`spread`): what the player could feel is the longest piece, and the sum of them is printed.
func the_day_turn_is_cheap() -> String:
	var path := String(args.get("playtest", OS.get_environment("FH_PLAYTEST_WORLD")))
	if path == "" or not FileAccess.file_exists(path):
		path = repo.path_join(FIXTURE)
	var r: Dictionary = Gather.read_world(path, defs)
	if r.world == null:
		return "%s didn't load: %s" % [path, r.error]
	var w = r.world
	var dl := DayLog.new()
	dl.spread = true
	dl.tick(w, defs)
	var samples := []
	var turns := []
	var longest := []
	var bytes := 0
	for d in 3:
		for h in 24:
			w.time += Clock.HOUR
			var t0 := Time.get_ticks_usec()
			dl.tick(w, defs)
			samples.append(Time.get_ticks_usec() - t0)
			if dl._job.is_empty():
				continue
			var most := 0
			var sum := 0
			var got := []
			while not dl._job.is_empty():
				t0 = Time.get_ticks_usec()
				got = dl.tick(w, defs)
				var us := Time.get_ticks_usec() - t0
				most = maxi(most, us)
				sum += us
			if got.is_empty():
				continue
			longest.append(most)
			turns.append(sum)
			bytes = 0
			for l in got:
				bytes += JSON.stringify(l).length() + 1
	if turns.size() != 3:
		return "three days went by and %d were written up" % turns.size()
	longest.sort()
	turns.sort()
	samples.sort()
	var turn_ms: float = turns[turns.size() / 2] / 1000.0
	var piece_ms: float = longest[longest.size() / 2] / 1000.0
	var sample_ms: float = samples[samples.size() / 2] / 1000.0
	print("    %s: a day's turn %.1f ms in all, its longest piece %.1f (medians of %d), an hour's sample %.2f ms, %d bytes a day" % [path.get_file(), turn_ms, piece_ms, turns.size(), sample_ms, bytes])
	if piece_ms > PIECE_MOST_MS:
		return "a piece of the day's turn took %.1f ms (at most %.0f)" % [piece_ms, PIECE_MOST_MS]
	return ""
