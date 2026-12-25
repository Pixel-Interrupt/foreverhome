extends SceneTree
## 0.67.1: how even the Arena's matches are (playtest: "Opponents need more balance... I still
## one-shot boars"). Many headless matches, both sides fought by the AI as in a real fight (the
## player too: 0.67's fight is automatic), for each side (the player alone, the best three, the
## whole household) against each opponent kind, on one ground. A line a matchup: matches, your
## side's wins / draws / losses, the opponents fielded, minutes, who fell on each side, damage.
##   godot --headless --path game --script res://tools/arena_balance0671.gd -- --playtest /abs/world16.json
##       [--n 40] [--foes band,caster,wolves,boar,dead,mirror] [--sides 1,3,all] [--ground field] [--json /abs/out.json]
## Runs on older trees too (0.66's Arena.autopilot is used where it exists, as its let-it-run did),
## for a before/after.

const Defs := preload("res://sim/defs/defs.gd")
const Store := preload("res://sim/save/store.gd")
const Sim := preload("res://sim/sim.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var path := String(args.get("playtest", ""))
	var r := Store.read_world_file(path, defs) if path != "" else {"world": null}
	if r.world == null:
		print("FAIL no world: --playtest /abs/world.json")
		quit(1)
		return
	var real = r.world
	var n := int(args.get("n", 40))
	var foes := String(args.get("foes", "band,caster,wolves,boar,dead,mirror")).split(",")
	var sides := String(args.get("sides", "1,3,all")).split(",")
	var ground := String(args.get("ground", "field"))
	var even := {}   # `--even 2.5`: every kind matched at that (a sweep to find EVEN)
	if args.has("even"):
		for k in ["band", "caster", "wolves", "boar", "dead"]:
			even[k] = float(args.even)
	if args.has("even_scale"):   # `--even_scale 1.5`: every kind at that many times its EVEN (the side's size counted)
		even["scale"] = float(args.even_scale)
	var pilot := _has(Arena, "autopilot")
	var inst = Arena.new()
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	var rows := []
	print("side | foe | n | won% | draw% | lost% | foes | min | yours fell | theirs fell | dealt | taken")
	for sd in sides:
		var side: Array = all.duplicate() if sd == "all" else all.slice(0, int(sd))
		for f in foes:
			var t0 := Time.get_ticks_msec()
			var won := 0
			var lost := 0
			var draw := 0
			var foe_n := 0.0
			var mins := 0.0
			var you_fell := 0.0
			var foe_fell := 0.0
			var dealt := 0.0
			var taken := 0.0
			var how := {"gear": 0.0, "skill": 0.0, "fierce": 0.0, "bigger": 0.0, "ratio": 0.0}
			for i in n:
				var a = Arena.build(real, defs, {"ground": ground, "foe": f, "side": side, "bout": 1000 + i, "even": even})
				var why := ""
				for k in Arena.BOUT_MOST / 60 + 1:
					if pilot:
						inst.call("autopilot", a, defs)
					Sim.run(a, defs, 60)
					why = Arena.over(a, defs)
					if why != "":
						break
				var s: Dictionary = Arena.summary(a, defs)
				var mt: Dictionary = a.arena.get("matching", {})
				for k in how:
					how[k] += float(mt.get(k, 0.0))
				match String(s.winner):
					"you":
						won += 1
					"foe":
						lost += 1
					_:
						draw += 1
				foe_n += float(a.arena.sides.foe.size())
				mins += float(a.time - int(a.arena.start)) / 60.0
				for p in s.people:
					if p.side == "you":
						you_fell += 1.0 if p.fell else 0.0
						dealt += float(p.dealt)
						taken += float(p.taken)
					else:
						foe_fell += 1.0 if p.fell else 0.0
			var row := {"side": sd, "foe": f, "n": n, "won": 100.0 * won / n, "draw": 100.0 * draw / n, "lost": 100.0 * lost / n,
					"foes": foe_n / n, "minutes": mins / n, "you_fell": you_fell / n, "foe_fell": foe_fell / n,
					"dealt": dealt / n, "taken": taken / n, "secs": (Time.get_ticks_msec() - t0) / 1000.0}
			for k in how:
				row[k] = how[k] / n
			rows.append(row)
			print("%s | %s | %d | %.0f | %.0f | %.0f | %.1f | %.1f | %.2f | %.2f | %.0f | %.0f   (%.0f s; gear %.1f skill +%.0f fierce %.1f bigger %.1f ratio %.2f)" % [sd, f, n, row.won, row.draw, row.lost,
					row.foes, row.minutes, row.you_fell, row.foe_fell, row.dealt, row.taken, row.secs, row.gear, row.skill, row.fierce, row.bigger, row.ratio])
	var out := String(args.get("json", ""))
	if out != "":
		var fa := FileAccess.open(out, FileAccess.WRITE)
		fa.store_string(JSON.stringify(rows, " "))
	quit(0)


static func _has(script: Script, method: String) -> bool:
	for m in script.get_script_method_list():
		if String(m.name) == method:
			return true
	return false
