extends SceneTree
## 1.3 (world_report): the world report's facts, as JSON, for scripts/world_report.py to hold to
## scripts/expectations.json (GREEN, AMBER, or RED a line). Reads any of:
##   --pull DIR    a pulled phone folder (build/logs/phone/pull-*/): world.json and days*.jsonl
##   --save FILE   a save or an exported world
##   --fresh       a new world: --seed S (5), --days N lived hour by hour (0), --years Y skipped (0),
##                 --then N lived hour by hour after them (0), --map made|data (made: a new world's own map, as on the phone)
## --out FILE writes the JSON there (else it is printed between REPORT-JSON markers).
## --bench times the day log's day's turn on the world (a pull or a save): --bench-days N (3).
## --live N (a pull or a save): then lives N days on it hour by hour with the day log (the player kept
## fed, as a fresh run), so the AI's reasons (report_reasons) and what villagers do (report_parity)
## are seen on that world too. The world is a copy in memory: nothing is saved.
## A save or a pull without daily lines is read from its event log (the last few weeks: made,
## built, traded, raided, born, died) and as it stands now.
##   godot-4.8 --headless --path game --script res://tools/world_report.gd -- --pull ../build/logs/phone/pull-X --out /tmp/r.json
##   scripts/report_pull.sh and scripts/report_fresh.sh run it and the renderer.

const Defs := preload("res://sim/defs/defs.gd")
const Args := preload("res://tools/args.gd")
const Gather := preload("res://tools/report_gather.gd")
const DayLog := preload("res://view/day_log.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	var doc := {}
	var seeking := Gather.Seeking.new()   # 1.6 (links_happen)
	if args.has("fresh"):
		var chains := Gather.Chains.new()
		var seed := int(args.get("seed", "5"))
		var days := int(args.get("days", "0"))
		var years := int(args.get("years", "0"))
		var map := String(args.get("map", "made"))
		var then := int(args.get("then", "0"))
		var r: Dictionary = Gather.fresh(defs, seed, days, years, "" if map == "data" else map, chains, Callable(), seeking, then)
		doc = Gather.report(r.world, defs, r.lines, chains, {"source": "fresh", "path": "seed %d, %d days lived, %d years skipped" % [seed, days, years] + (", then %d days lived" % then if then > 0 else ""),
				"secs": snappedf(float(r.secs), 0.1), "day_ms": _ms(r.day_usec)}, seeking)
	else:
		var path := ""
		var lines := []
		var src := ""
		if args.has("pull"):
			src = "pull"
			path = String(args.pull).path_join("world.json")
		elif args.has("save"):
			src = "save"
			path = String(args.save)
		else:
			print("give --pull DIR, --save FILE, or --fresh")
			quit(2)
			return
		var r: Dictionary = Gather.read_world(path, defs)
		if r.world == null:
			print("could not read %s: %s" % [path, r.error])
			quit(1)
			return
		var w = r.world
		if src == "pull":
			lines = Gather.pulled_lines(String(args.pull), int(w.world_seed))
		var covered := {}
		for l in lines:
			for k in maxi(1, int(l.get("s", 1))):
				covered[int(l.d) - k] = true
				covered[int(l.d)] = true
		var from_log: Array = Gather.log_lines(w, defs, covered)
		lines.append_array(from_log)
		var phone := lines.size() - from_log.size()
		var lived := []
		if args.has("live"):
			lived = Gather.live(w, defs, int(args.get("live", "1")), seeking)
			lines.append_array(lived)
		doc = Gather.report(w, defs, lines, null, {"source": src, "path": path + ("" if lived.is_empty() else ", then %s days lived" % args.live),
				"phone_lines": phone, "log_lines": from_log.size(), "lived_lines": lived.size()}, seeking)
		if args.has("bench"):   # (after the report: it runs the world on)
			doc["bench"] = _bench(w, defs, int(args.get("bench-days", "3")))
	var text := JSON.stringify(doc)
	if args.has("out"):
		var f := FileAccess.open(String(args.out), FileAccess.WRITE)
		f.store_string(text)
		f.close()
		print("REPORT written to %s (%d lines, %d bytes)" % [args.out, (doc.lines as Array).size(), text.length()])
	else:
		print("REPORT-JSON-BEGIN")
		print(text)
		print("REPORT-JSON-END")
	quit(0)


static func _ms(usecs: Array) -> Dictionary:
	if usecs.is_empty():
		return {}
	var most := 0
	var sum := 0
	for u in usecs:
		most = maxi(most, int(u))
		sum += int(u)
	return {"mean": snappedf(sum / 1000.0 / usecs.size(), 0.01), "most": snappedf(most / 1000.0, 0.01), "n": usecs.size()}


## The day log on this world, live: `days` days hour by hour, each day's turn (lines made, not
## written) and each hourly sample timed. The world is a copy in memory: nothing is saved.
static func _bench(w, defs, days: int) -> Dictionary:
	var dl := DayLog.new()
	dl.tick(w, defs)
	var turns := []
	var samples := []
	var bytes := 0
	var n := 0
	for d in days:
		for h in 24:
			for mi in 60:   # (1.5, report_loops: a look a game minute, as the screen has)
				Sim.run(w, defs, 60)
				dl.watch(w, defs)
			var t0 := Time.get_ticks_usec()
			var got: Array = dl.tick(w, defs)
			var us := Time.get_ticks_usec() - t0
			if got.is_empty():
				samples.append(us)
			else:
				turns.append(us)
				n = got.size()
				bytes = 0
				for l in got:
					bytes += JSON.stringify(l).length() + 1
	return {"turn_ms": _ms(turns), "sample_ms": _ms(samples), "lines": n, "bytes_a_day": bytes}
