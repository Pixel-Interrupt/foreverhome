extends SceneTree
## 0.74 (the phone's log: "PERF frame 4930 ms ... sim 4814.3 (1 ticks, hour, day)", "ai Yara sleep ...
## act 4809"): the player in a mental break, their own AI lay them down, and the `sleep` command ran
## the whole night inside that minute's acting, in one frame. Now the night is owed (Sleep.owed) and
## the minute runs it a slice a part (Sim.Minute part 4), then the rest of its acting (part 5). The
## world must come out exactly as the old jump left it: each scenario runs the same world three ways
## and compares the digests of the saved worlds:
##   old    Sleep.in_parts false: the night in one go inside the command, as before 0.74;
##   whole  Sim.run: the minute's parts back to back;
##   split  the screen's way: Sim.step_begin, then Sim.step_some a part a call (every part its own
##          frame), the night a NIGHT_PART_USEC slice a call.
## And it checks the night was really owed and sliced (the step seen paused in it many times), and
## that the player fell asleep and woke.
## tests/test_sleep074.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one; `--playtest <world file>` for the player's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Breaks := preload("res://sim/systems/breaks.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Commands := preload("res://sim/core/commands.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Args := preload("res://tools/args.gd")

const HOURS := 16

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var names := ["fresh_break_night", "fresh_break_exhausted", "menu_sleep_unchanged", "on_the_playtest_world"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A world to sleep in: a fresh one, or the player's from `path`; run on to `hour` (o'clock), then
## the player tired to `rest` and in a break (their AI decides, and lies them down).
func _world(path: String, hour: int, rest: float):
	var w
	if path == "":
		w = World.new()
		w.found(defs, 11, "2026-11-19T00:00:00Z")
	else:
		w = Walk.world(defs, path, 5, true)
		if w == null:
			return null
	var to: int = (w.time / Clock.DAY) * Clock.DAY + hour * Clock.HOUR
	if to <= w.time:
		to += Clock.DAY
	Sleep.in_parts = true
	while w.time < to:   # (no break yet: the same whichever way)
		Sim.run(w, defs, mini(Clock.HOUR, to - w.time))
	var pc = w.pc_entity()
	pc.action = null
	pc.needs["rest"] = rest
	pc.ai.erase("idle_until")
	pc.ai["next_think"] = 0
	Breaks.start(w, defs, pc, 0.0)
	return w


## `w` run on HOURS, one of the three ways; {digest, paused (steps seen paused in the night), slept, woke}.
func _run(w, how: String) -> Dictionary:
	var end: int = w.time + HOURS * Clock.HOUR
	var paused := 0
	var e0: int = w.events.size()
	Sleep.in_parts = how != "old"
	if how == "split":
		while w.time < end:
			Sim.skip_idle(w, end)
			var st = Sim.step_begin(w, defs)
			while not Sim.step_some(w, defs, st, 0, 1):
				if Sim.in_night(st):
					paused += 1
	else:
		Sim.run(w, defs, end - w.time)
	Sleep.in_parts = true
	var slept := false
	var woke := false
	for i in range(e0, w.events.size()):
		var ev: Dictionary = w.events[i]
		if int(w.pc) in ev.get("who", []):
			slept = slept or ev.kind == "fell_asleep"
			woke = woke or (slept and ev.kind == "woke")
	return {"digest": Walk.digest(w, defs), "paused": paused, "slept": slept, "woke": woke, "t": w.time}


## The three ways from the same start (the world made afresh each time).
func _three(path: String, hour: int, rest: float) -> String:
	var got := {}
	for how in ["old", "whole", "split"]:
		var w = _world(path, hour, rest)
		if w == null:
			return "no world"
		got[how] = _run(w, how)
		print("  %s: %s, paused in the night %d times, slept %s, woke %s" % [how, String(got[how].digest).substr(0, 16), got[how].paused, got[how].slept, got[how].woke])
	if not got.old.slept or not got.old.woke:
		return "the player didn't sleep the night through the old way (slept %s, woke %s): no night to compare" % [got.old.slept, got.old.woke]
	if got.whole.digest != got.old.digest:
		return "run whole: %s, the old jump: %s" % [got.whole.digest, got.old.digest]
	if got.split.digest != got.old.digest:
		return "split a part a frame: %s, the old jump: %s" % [got.split.digest, got.old.digest]
	if int(got.split.paused) < 10:
		return "the night wasn't owed and sliced (paused in it %d times)" % got.split.paused
	return ""


## Evening in a fresh world, tired (60): the break's AI picks sleep, the night is owed.
func fresh_break_night() -> String:
	return _three("", 21, 60.0)


## Mid-afternoon, exhausted (30): the AI sleeps by day.
func fresh_break_exhausted() -> String:
	return _three("", 15, 30.0)


## The sleep the player chooses (the menu's command, run to night_limit) is untouched: the same
## with in_parts on and off.
func menu_sleep_unchanged() -> String:
	var d := []
	for on in [false, true]:
		var w := World.new()
		w.found(defs, 11, "2026-11-19T00:00:00Z")
		Sim.run(w, defs, 20 * Clock.HOUR)
		w.pc_entity().needs["rest"] = 50.0
		Sleep.in_parts = on
		var why := Commands.apply(w, defs, {"type": "sleep"})
		Sleep.in_parts = true
		if why != "":
			return "sleep refused: " + why
		d.append(Walk.digest(w, defs))
	return "" if d[0] == d[1] else "the menu's sleep differs: %s / %s" % d


## The designer's world (the pull with the 4.9 s frame), the player tired at 21:00 and in a break.
func on_the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (skipped: no --playtest world)")
		return ""
	return _three(playtest, 21, 60.0)
