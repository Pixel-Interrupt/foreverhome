extends SceneTree
## 0.68: the Arena's win table by how your side is led (playtest: "I got my ass kicked twice by
## bandits, switched Yara to defensive magic and we dominated"). Many headless matches, both sides
## fought by the AI (the player too), for each side (alone, the best three, the whole household)
## against each opponent kind, with the player Aggressive or Defensive (their own method kept), on
## each ground, in one formation. A line a cell: won / draw / lost, opponents fielded, minutes, who
## fell each side, damage each side took, blows landed by them, the minute of their first blow.
##   godot --headless --path game --script res://tools/arena_balance068.gd -- --playtest /abs/world17.json
##       [--n 20] [--foes band,caster] [--sides 1,3,all] [--grounds field,palisade]
##       [--leads aggressive,defensive] [--formation shield_wall] [--json /abs/out.json] [--seed0 1000]
## Runs on 0.67.1's tree too (the lead's intent is set on the player's copy after it is built, the
## same on both), for a before/after.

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
	var n := int(args.get("n", 20))
	var seed0 := int(args.get("seed0", 1000))
	var foes := String(args.get("foes", "band,caster")).split(",")
	var sides := String(args.get("sides", "1,3,all")).split(",")
	var grounds := String(args.get("grounds", "field,palisade")).split(",")
	var leads := String(args.get("leads", "aggressive,defensive")).split(",")
	var formation := String(args.get("formation", "shield_wall"))
	var aura := String(args.get("aura", ""))   # the player's copy holds this aura from the start (learned for the match if need be)
	if args.has("bolt_cost"):   # what-if: firebolt's price a cast (warmth), for this run only
		defs.get_def("spells", "firebolt").cast_cost["drain"] = float(args.bolt_cost)
	var Magic = load("res://sim/systems/magic.gd")
	var all: Array = Arena.fighters(real, defs).map(func(e): return e.id)
	if args.has("matching_only"):   # `--matching_only 0.8,1.0,1.2`: what a band is made of at each EVEN, no matches
		for sd in sides:
			var side: Array = all.duplicate() if sd == "all" else all.slice(0, int(sd))
			for x in String(args.matching_only).split(","):
				var a = Arena.build(real, defs, {"ground": "field", "foe": String(foes[0]), "side": side, "bout": seed0, "formation": formation,
						"even": {"band": float(x), "caster": float(x)}})
				print("%s v %s at %s: %s" % [sd, foes[0], x, JSON.stringify(a.arena.matching)])
		quit(0)
		return
	var rows := []
	print("side | foe | ground | lead | n | won% | draw% | lost% | foes | min | yours fell | theirs fell | yours took | theirs took | their landed | their first blow (min)")
	for sd in sides:
		var side: Array = all.duplicate() if sd == "all" else all.slice(0, int(sd))
		for f in foes:
			for g in grounds:
				for ld in leads:
					var t0 := Time.get_ticks_msec()
					var row := {"side": sd, "foe": f, "ground": g, "lead": ld, "n": n, "won": 0.0, "draw": 0.0, "lost": 0.0, "foes": 0.0, "minutes": 0.0,
							"you_fell": 0.0, "foe_fell": 0.0, "you_took": 0.0, "foe_took": 0.0, "foe_landed": 0.0, "first_foe_blow": 0.0, "no_foe_blow": 0, "breaks": [], "won_breaks": [], "lost_breaks": []}
					for i in n:
						var setup := {"ground": g, "foe": f, "side": side, "bout": seed0 + i, "formation": formation}
						if args.has("even_scale"):
							setup["even"] = {"scale": float(args.even_scale)}
						if args.has("even"):   # every band kind matched at that ratio (a sweep to find EVEN)
							setup["even"] = {"band": float(args.even), "caster": float(args.even)}
						var a = Arena.build(real, defs, setup)
						var pc = a.pc_entity()
						pc.stance = {"intent": ld, "method": String(pc.stance.get("method", "melee"))}
						if aura != "":
							if not pc.spells.has(aura):
								pc.spells.append(aura)
							pc.skills["magic"] = maxf(float(pc.skills.get("magic", 0.0)), float(defs.get_def("spells", aura).get("min_magic", 0)))
							var err: String = Magic.cast(a, defs, pc, aura, pc)
							if err != "" and i == 0:
								print("  (aura refused: %s)" % err)
						var why := ""
						for k in Arena.BOUT_MOST / 60 + 1:
							Sim.run(a, defs, 60)
							why = Arena.over(a, defs)
							if why != "":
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
						var foe_ids := {}
						for id in a.arena.sides.foe:
							foe_ids[int(id)] = true
						for p in s.people:
							if p.side == "you":
								row.you_fell += 1.0 if p.fell else 0.0
								row.you_took += float(p.taken)
							else:
								row.foe_fell += 1.0 if p.fell else 0.0
								row.foe_took += float(p.taken)
								row.foe_landed += float(p.landed)
						var first := -1
						var broke := 0
						for ev in a.events:
							if int(ev.t) >= int(a.arena.start) and String(ev.kind) == "morale_broke" and ev.who.size() > 0 and foe_ids.has(int(ev.who[0])):
								broke += 1
						row.breaks.append(broke)
						if String(s.winner) == "you":
							row.won_breaks.append(broke)
						elif String(s.winner) == "foe":
							row.lost_breaks.append(broke)
						for ev in a.events:
							if int(ev.t) >= int(a.arena.start) and String(ev.kind) == "attacked" and ev.who.size() > 0 and foe_ids.has(int(ev.who[0])) and int(ev.data.get("damage", 0)) > 0:
								first = int(ev.t) - int(a.arena.start)
								break
						if first >= 0:
							row.first_foe_blow += float(first) / 60.0
						else:
							row.no_foe_blow += 1
					var hit: int = n - int(row.no_foe_blow)
					for k in ["won", "draw", "lost"]:
						row[k] = 100.0 * float(row[k]) / n
					for k in ["foes", "minutes", "you_fell", "foe_fell", "you_took", "foe_took", "foe_landed"]:
						row[k] = float(row[k]) / n
					row.first_foe_blow = float(row.first_foe_blow) / maxf(1.0, float(hit))
					row["secs"] = (Time.get_ticks_msec() - t0) / 1000.0
					var br: Array = row.breaks
					var mean := 0.0
					for b in br:
						mean += float(b)
					mean /= maxf(1.0, float(br.size()))
					var spread := 0.0
					for b in br:
						spread += (float(b) - mean) * (float(b) - mean)
					spread = sqrt(spread / maxf(1.0, float(br.size())))
					row["breaks_mean"] = mean
					row["breaks_sd"] = spread
					row["won_breaks_mean"] = _mean(row.won_breaks)
					row["lost_breaks_mean"] = _mean(row.lost_breaks)
					rows.append(row)
					print("%s | %s | %s | %s | %d | %.0f | %.0f | %.0f | %.1f | %.1f | %.2f | %.2f | %.0f | %.0f | %.1f | %.1f | breaks %.1f±%.1f (won %.1f, lost %.1f)   (%.0f s)" % [sd, f, g, ld, n, row.won, row.draw, row.lost,
							row.foes, row.minutes, row.you_fell, row.foe_fell, row.you_took, row.foe_took, row.foe_landed, row.first_foe_blow,
							row.breaks_mean, row.breaks_sd, row.won_breaks_mean, row.lost_breaks_mean, row.secs])
	var out := String(args.get("json", ""))
	if out != "":
		var fa := FileAccess.open(out, FileAccess.WRITE)
		fa.store_string(JSON.stringify(rows, " "))
	quit(0)


static func _mean(a: Array) -> float:
	var t := 0.0
	for x in a:
		t += float(x)
	return t / maxf(1.0, float(a.size()))
