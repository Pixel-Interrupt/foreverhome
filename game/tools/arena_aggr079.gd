extends SceneTree
## 0.79 (playtest: "I've got everyone set to Aggressive Melee and they don't appear to be being very
## aggressive, they seem to be keeping their distance a bit"): a side of the player's people, every
## one Aggressive Melee (the player too), against the band, in a formation, both sides fought by the
## AI. A line a formation: won / draw / lost; blows struck a fighter of your side, and how many of it
## struck at all; the first-blow spread (seconds from your side's first hand-to-hand blow to the last
## of your fighters' first) and the share who never struck; the minutes a match lasted.
##   godot --headless --path game --script res://tools/arena_aggr079.gd -- --playtest /abs/world.json
##       [--n 20] [--formations shield_wall,wedge,loose] [--side all|N] [--foe band] [--ground field]
##       [--seed0 2000] [--stance aggressive/melee] [--json /abs/out.json]
## Runs on the tree before 0.79's change too (it sets only the setup's stances), for a before/after.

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
	var r := Store.read_world_file(String(args.get("playtest", "")), defs)
	if r.world == null:
		print("FAIL no world: --playtest /abs/world.json")
		quit(1)
		return
	var real = r.world
	var n := int(args.get("n", 20))
	var seed0 := int(args.get("seed0", 2000))
	var forms := String(args.get("formations", "shield_wall,wedge,loose")).split(",")
	var foe := String(args.get("foe", "band"))
	var ground := String(args.get("ground", "field"))
	var st := String(args.get("stance", "aggressive/melee")).split("/")
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	var sd := String(args.get("side", "all"))
	var side: Array = all.slice(0, Arena.SIDE_MOST) if sd == "all" else all.slice(0, int(sd))
	var stances := {}
	for id in side:
		stances[id] = {"intent": st[0], "method": st[1]}
	var rows := []
	print("side %d, %s on %s, %s/%s" % [side.size(), foe, ground, st[0], st[1]])
	print("formation | n | won% | draw% | lost% | foes | min | blows/fighter | struck% | first blow (s) | spread (s) | never% ")
	for k in forms:
		var row := {"formation": k, "n": n, "won": 0.0, "draw": 0.0, "lost": 0.0, "foes": 0.0, "minutes": 0.0,
				"blows": 0.0, "struck": 0.0, "first": 0.0, "spread": 0.0, "never": 0.0, "spreads": []}
		var t0 := Time.get_ticks_msec()
		for i in n:
			var a = Arena.build(real, defs, {"ground": ground, "foe": foe, "side": side, "bout": seed0 + i, "formation": k, "stances": stances})
			for kk in Arena.BOUT_MOST / 60 + 1:
				Sim.run(a, defs, 60)
				if Arena.over(a, defs) != "":
					break
			var s: Dictionary = Arena.summary(a, defs)
			match String(s.winner):
				"you":
					row.won += 1.0
				"foe":
					row.lost += 1.0
				_:
					row.draw += 1.0
			row.foes += float(a.arena.sides.foe.size())
			row.minutes += float(a.time - int(a.arena.start)) / 60.0
			var mine := {}
			for id in a.arena.sides.you:
				mine[int(id)] = true
			var first := {}
			var blows := 0
			for ev in a.events:
				if int(ev.t) < int(a.arena.start) or String(ev.kind) != "attacked" or ev.who.size() < 2:
					continue
				var w := int(ev.who[0])
				if not mine.has(w):
					continue
				blows += 1
				# a hand-to-hand blow landed (shots and bolts aren't the charge)
				if not first.has(w) and not bool(ev.data.get("missed", false)) and String(ev.data.get("method", "melee")) == "melee":
					first[w] = int(ev.t) - int(a.arena.start)
			var m: int = mine.size()
			row.blows += float(blows) / float(m)
			row.struck += 100.0 * float(first.size()) / float(m)
			row.never += 100.0 * float(m - first.size()) / float(m)
			if not first.is_empty():
				var ts: Array = first.values()
				ts.sort()
				row.first += float(ts[0])
				row.spread += float(ts[-1] - ts[0])
				row.spreads.append(int(ts[-1] - ts[0]))
		for kk in ["won", "draw", "lost"]:
			row[kk] = 100.0 * float(row[kk]) / n
		for kk in ["foes", "minutes", "blows", "struck", "never", "first", "spread"]:
			row[kk] = float(row[kk]) / n
		row["secs"] = (Time.get_ticks_msec() - t0) / 1000.0
		rows.append(row)
		print("%s | %d | %.0f | %.0f | %.0f | %.1f | %.1f | %.2f | %.0f | %.0f | %.0f | %.0f   (%.0f s)" % [k, n, row.won, row.draw, row.lost, row.foes, row.minutes,
				row.blows, row.struck, row.first, row.spread, row.never, row.secs])
	var out := String(args.get("json", ""))
	if out != "":
		var fa := FileAccess.open(out, FileAccess.WRITE)
		fa.store_string(JSON.stringify(rows, " "))
	quit(0)
