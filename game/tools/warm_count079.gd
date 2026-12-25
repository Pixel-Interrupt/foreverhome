extends SceneTree
## 0.79 (warm079): how often warmth's errands come round, on a world file: the world run on to
## --start-at (13:00), then --hours of game time a tick at a time (as the screen runs it, Wait on),
## counting the fires fed (`fed_fire`, by whom: the player apart), the lamps seen to, dressing
## (`dressed`: for warmth, and armour on), and each villager's goal as it turns to tend_fire,
## tend_lamp, dress, stock_firewood or warm. Runs on any build from 0.78 on (it reads only events
## and `ai.goal`), so the same file counts a base and a branch.
##   godot --headless --path game --script res://tools/warm_count079.gd -- --world FILE [--hours 24] [--start-at 13:00]

const Defs := preload("res://sim/defs/defs.gd")
const Sim := preload("res://sim/sim.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Args := preload("res://tools/args.gd")

const GOALS := ["tend_fire", "tend_lamp", "dress", "stock_firewood", "warm"]


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var w = Walk.world(defs, String(args.get("world", "")), 5, true)
	if w == null:
		print("no world: --world FILE")
		quit(1)
		return
	var bits := String(args.get("start-at", "13:00")).split(":")
	var to := int(bits[0]) * 3600 + int(bits[1]) * 60
	var ahead: int = (to - w.time % 86400 + 86400) % 86400
	ahead -= ahead % Sim.TICK
	var e_pre: int = w.events.size()
	Sim.run(w, defs, ahead)
	if args.has("list"):
		for i in range(e_pre, w.events.size()):
			var pev: Dictionary = w.events[i]
			if String(pev.kind) == "dressed":
				var pw = w.entities.get(int(pev.who[0]))
				print("  (before 13:00) dressed: %s at %d:%02d %s" % [pw.name if pw != null else "?", int(pev.t) % 86400 / 3600, int(pev.t) % 3600 / 60, pev.data])
	var hours := float(args.get("hours", "24"))
	var ticks := int(hours * 3600.0 / Sim.TICK)
	var goals := {}
	var turned := {}
	for g in GOALS:
		turned[g] = 0
	var e0: int = w.events.size()
	var t0: int = w.time
	var c0 := Time.get_ticks_usec()
	for i in ticks:
		Sim.skip_idle(w, w.time + Sim.TICK)   # (as the screen runs a tick: feature_costs079's `_play`)
		Sim.step_some(w, defs, Sim.step_begin(w, defs))
		if w.events.size() < e0:
			e0 = 0   # (a purge: counted from the start of the list)
		for e in w.living_people():
			if e.id == w.pc:
				continue
			var g := String(e.ai.get("goal", ""))
			if g != String(goals.get(e.id, "")) and turned.has(g):
				turned[g] += 1
			goals[e.id] = g
	var fed := 0
	var fed_logs := 0.0
	var lamps := 0
	var dressed := 0
	var armed := 0
	var lamp_kinds := {}
	for s in w.structures:
		if bool(defs.get_def("structures", s.type).get("lamp", false)):
			lamp_kinds[int(s.id)] = true
	for i in range(e0, w.events.size()):
		var ev: Dictionary = w.events[i]
		if int(ev.t) < t0:
			continue
		match String(ev.kind):
			"sally":
				if args.has("list"):
					print("  sally %s by %s at %d:%02d" % [ev.data, ev.who, int(ev.t) % 86400 / 3600, int(ev.t) % 3600 / 60])
			"engaged", "fight_over", "demand_refused", "decided", "raided", "attacked", "killed", "dreaded", "assaulted":
				if args.has("list"):
					print("  %s %s at %d:%02d" % [ev.kind, ev.who, int(ev.t) % 86400 / 3600, int(ev.t) % 3600 / 60])
			"fed_fire":
				if int(ev.who[0]) == w.pc:
					continue
				if lamp_kinds.has(int(ev.data.get("fire", -1))):
					lamps += 1
				else:
					fed += 1
			"dressed":
				if bool(ev.data.get("armour", false)):
					armed += 1
					if args.has("list"):
						var who = w.entities.get(int(ev.who[0]))
						print("  armour on: %s at %d:%02d %s (%s)" % [who.name if who != null else "?", int(ev.t) % 86400 / 3600, int(ev.t) % 3600 / 60, ev.data.get("items", []), ", ".join(who.ai.keys().filter(func(k): return k in ["sally", "follow", "raid", "abroad", "homeward", "armed_up", "trip"])) if who != null else ""])
				else:
					dressed += 1
					if args.has("list"):
						var dw = w.entities.get(int(ev.who[0]))
						print("  dressed: %s at %d:%02d %s" % [dw.name if dw != null else "?", int(ev.t) % 86400 / 3600, int(ev.t) % 3600 / 60, ev.data.get("items", [])])
	print("warm_count079 %s: %.1f game hours from %s, %d alive, %.0f s wall" % [String(args.get("world", "")).get_file(), hours, String(args.get("start-at", "13:00")), w.living_people().size(), (Time.get_ticks_usec() - c0) / 1e6])
	print("  fires fed %d, lamps fed %d, dressed %d, armour on %d" % [fed, lamps, dressed, armed])
	var parts := []
	for g in GOALS:
		parts.append("%s %d" % [g, turned[g]])
	print("  goals taken up: " + ", ".join(parts))
	quit(0)
