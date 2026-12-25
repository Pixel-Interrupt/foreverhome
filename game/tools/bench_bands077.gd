extends SceneTree
## 0.77: what far bands cost (sim/systems/bands.gd). A world (the player's export by default, or
## `--world <file>`) with bands planted at the places farthest from the homestead, run `--hours` game
## hours with the player standing at home, three ways in turn: far bands a day at a time (tier 3,
## the feature), an hour at a time (tier 2, as before: `Bands.far_daily` false), and with bands' new
## decisions off (`Bands.off`). Prints ms a game hour (mean, worst) and the tiers of the bands' people.
##   godot --headless --path game --script res://tools/bench_bands077.gd -- [--world FILE] [--hours 24] [--bands 3] [--size 5]

const Defs := preload("res://sim/defs/defs.gd")
const Sim := preload("res://sim/sim.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")
const AI := preload("res://sim/systems/ai.gd")
const Bands := preload("res://sim/systems/bands.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Duel := preload("res://tools/duel_lib.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var which := String(args.get("world", "playtest"))
	var hours := int(args.get("hours", "24"))
	var nb := int(args.get("bands", "3"))
	var size := int(args.get("size", "5"))
	Lazy.warm()
	for mode in String(args.get("modes", "daily,hourly,off")).split(","):
		var w = Walk.world(defs, which)
		if w == null:
			print("no world")
			quit(1)
			return
		w._defs = defs
		while AI.prewarm(w, defs):
			pass
		var planted := _plant(w, nb, size)
		Bands.far_daily = mode == "daily"
		Bands.off = mode == "off"
		Sim.run(w, defs, 600)   # (the tiers' first look)
		var per := []
		var t_all := Time.get_ticks_usec()
		for h in hours:
			var t0 := Time.get_ticks_usec()
			Sim.run(w, defs, 3600)
			per.append((Time.get_ticks_usec() - t0) / 1000.0)
		var total := (Time.get_ticks_usec() - t_all) / 1000.0
		var tiers := {}
		var alive := 0
		for g in planted:
			for e in Groups.members(w, g):
				tiers[e.tier] = int(tiers.get(e.tier, 0)) + 1
				alive += 1
		per.sort()
		print("MODE %s: %d game hours %.0f ms, mean %.1f ms an hour, median %.1f, worst %.1f; bands' people %d by tier %s; bands now %d" % [
				mode, hours, total, total / hours, per[per.size() / 2], per[-1], alive, tiers, Bands.bands(w, defs).size()])
	Bands.far_daily = true
	Bands.off = false
	quit(0)


## Bands of `size` at the `n` lived-in places farthest from the player, each with ten days' food.
func _plant(w, n: int, size: int) -> Array:
	var pc = w.pc_entity()
	var places := []
	for p in w.map.places:
		var pid := String(p.id)
		if Places.members(w, pid).is_empty() or pid == Places.home_id(w, pc):
			continue
		places.append([(Vector2(Places.area(w, pid).get_center()) - Vector2(pc.pos)).length(), pid])
	places.sort_custom(func(a, b): return a[0] > b[0])
	var out := []
	for row in places.slice(0, n):
		var at: Vector2i = Places.area(w, String(row[1])).get_center()
		var party := []
		for i in size:
			var e = Duel.person(w, defs, "Bandit%d" % w.new_id(), at, ["club", "dried_meat", "dried_meat", "dried_meat", "dried_meat", "dried_meat", "dried_meat"], "aggressive", "melee", {"strength": 12})
			e.ai["wandering"] = {"since": w.time, "from": String(row[1])}
			party.append(e)
		if Groups.found_band(w, defs, party):
			var g = Groups.group_of(w, party[0])
			out.append(g)
			print("  planted %s (%d) at %s, %.0f tiles from the player" % [g.name, size, g.pos, (Vector2(g.pos) - Vector2(pc.pos)).length()])
	return out
