extends SceneTree
## 0.49 (the phone's slow frames): what one villager's think costs, part by part, on the player's
## world. Loads the world as bench_snap047 does, walks `--warm` game hours (caches filled, a
## session under way), then for every living person times the option scorers AI.choose calls
## (`--reps` each) and AI.choose itself, and Needs.tick for a minute. Nothing it measures is
## kept: the world is thrown away. Tools only.
##   godot --headless --path game --script res://tools/bench_think049.gd -- [--world playtest|fresh|FILE] [--warm 0.5] [--reps 5] [--deep]
## 0.58: --deep reports AI.choose's own parts (its Prof laps) over every choose timed.

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Args := preload("res://tools/args.gd")
const AI := preload("res://sim/systems/ai.gd")
const Land := preload("res://sim/systems/land.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Claims := preload("res://sim/systems/claims.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Codec := preload("res://sim/save/codec.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Prof := preload("res://sim/core/prof.gd")

var defs: Defs
var acc := {}
var calls := {}


func _time(name: String, reps: int, f: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	for r in reps:
		f.call()
	acc[name] = int(acc.get(name, 0)) + Time.get_ticks_usec() - t0
	calls[name] = int(calls.get(name, 0)) + reps


## 1.1: the food search as the player's (no reach), for the comparison.
func _food_free(w, e) -> void:
	var was: int = w.pc
	w.pc = e.id
	AI._nearest_food_spot(w, defs, e)
	w.pc = was


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Lazy.warm()
	var args := Args.parse()
	var w = Walk.world(defs, String(args.get("world", "playtest")))
	if w == null:
		print("no world")
		quit(1)
		return
	while AI.prewarm(w, defs):
		pass
	var route: Array = Walk.route(w, "loop")
	Walk.walk(w, defs, route, int(float(args.get("warm", "0.5")) * 720))
	var reps := int(args.get("reps", "5"))
	print(Walk.census(w))
	Prof.on = args.has("deep")   # 0.58: the think by part (AI.choose's Prof laps)
	Prof.acc.clear()
	Prof.calls.clear()
	var spread := []   # [usec a choose, name, tier] per person
	for e in w.living_people():
		if e.kind != "person" or not e.alive or e.id == w.pc:
			continue
		var tier := "t%d" % e.tier
		var home: Rect2i = AI.home_area(w, defs, e)
		var store = AI._home_store(w, defs, e, home)
		var board: Dictionary = Claims.board(w, defs, e)
		var tc := Time.get_ticks_usec()
		_time(tier + " choose", reps, func(): AI.choose(w, defs, e))
		spread.append([(Time.get_ticks_usec() - tc) / reps, e.name, tier])
		_time(tier + " needs.tick", reps, func(): Needs.tick(w, defs, e, Needs.EVERY))
		_time("board", reps, func(): Claims.board(w, defs, e))
		_time("home_area", reps, func(): AI.home_area(w, defs, e))
		_time("nearest_drink_spot", reps, func(): AI.nearest_drink_spot(w, defs, e.pos if e.pos != null else Vector2i.ZERO))
		_time("home_source", reps, func(): AI.home_source(w, defs, home, "hydration"))
		_time("home_store", reps, func(): AI._home_store(w, defs, e, home))
		if home.size == Vector2i.ZERO:
			continue
		_time("home_fire", reps, func(): AI._home_fire(w, defs, home))
		_time("felt_temperature", reps, func(): Needs.felt_temperature(w, defs, e))
		_time("someone_tending", reps, func(): AI._someone_tending(w, e, home))
		_time("priorities.of", reps, func(): Priorities.of(w, defs, e))
		_time("household_goals", reps, func(): AI._household_goals(w, e))
		_time("food_at", reps, func(): Places.food_at(w, defs, home))
		_time("remedies.job", reps, func(): Lazy.l("res://sim/systems/remedies.gd").job(w, defs, e))
		_time("unmake.job", reps, func(): Lazy.l("res://sim/systems/unmake.gd").job(w, defs, e))
		_time("preserve.job", reps, func(): Preserve.job(w, defs, e, home, store))
		_time("farming.next_job", reps, func(): Farming.next_job(w, defs, e, home, store, board))
		_time("livestock.next_job", reps, func(): Livestock.next_job(w, defs, e, home, store, board))
		_time("graves.chore_plan", reps, func(): Lazy.l("res://sim/systems/graves.gd").chore_plan(w, defs, home, board))
		_time("comfort.due", reps, func(): Lazy.l("res://sim/systems/comfort.gd").due(w, defs, e))
		_time("kindness.to_help", reps, func(): Kindness.to_help(w, defs, e))
		_time("sub fields_in", reps, func(): Farming.fields_in(w, defs, home))
		_time("sub _farming", reps, func(): Farming._farming(w))
		_time("sub free_bed", reps, func(): Places.free_bed(w, defs, home))
		_time("sub fires_in_use", reps, func(): Places.fires_in_use(w, defs, home))
		_time("sub arms.spare", reps, func(): Lazy.l("res://sim/systems/arms.gd").spare(defs, e))
		_time("sub stances.wanted", reps, func(): Lazy.l("res://sim/systems/stances.gd").wanted(w, defs, e))
		_time("sub magic.reflex", reps, func(): Lazy.l("res://sim/systems/magic.gd").reflex(w, defs, e) if not e.spells.is_empty() else null)
		_time("sub disease.reflex", reps, func(): Lazy.l("res://sim/systems/disease.gd").reflex(w, defs, e) if float(e.skills.get("medicine", 0.0)) >= 1.0 else null)
		_time("sub remedies.stocked", reps, func(): Lazy.l("res://sim/systems/remedies.gd").stocked(w, defs, Places.home_id(w, e), e))
		_time("sub livestock.owned", reps, func(): Livestock.owned(w, Places.home_id(w, e)))
		_time("sub living loop", reps, func():
			var n := 0
			for o in w.living_people():
				if Places.home_id(w, o) == "x":
					n += 1)
		_time("sub job_of loop", reps, func():
			for o in w.living_people():
				Claims.job_of(w, defs, o))
		_time("sub bond_of", reps, func(): Lazy.l("res://sim/systems/groups.gd").bond_of(w, e.id))
		_time("sub capacity", reps, func(): Needs.capacity(defs, e))
		_time("sub mood", reps, func(): Needs.mood(defs, e))
		_time("sub safety", reps, func(): Lazy.l("res://sim/systems/standing.gd").safety(w, defs, e, defs.get_def("needs", "safety").change))
		_time("sub esteem", reps, func(): Lazy.l("res://sim/systems/standing.gd").esteem(w, e, defs.get_def("needs", "esteem").change))
		_time("sub belonging_goal", reps, func(): Needs.belonging_goal(w, defs, e, "belonging", defs.get_def("needs", "belonging").change))
		_time("sub purpose.target", reps, func(): Lazy.l("res://sim/systems/purpose.gd").target(w, defs, e, defs.get_def("needs", "purpose").change))
		_time("sub comfort.target", reps, func(): Lazy.l("res://sim/systems/comfort.gd").target(w, defs, e, defs.get_def("needs", "comfort").change))
		_time("sub breaks.tick0", reps, func(): Lazy.l("res://sim/systems/breaks.gd").tick(w, defs, e, 0) if false else null)
		_time("sub collapse_if_spent", reps, func(): Lazy.l("res://sim/systems/sleep.gd").collapse_if_spent(w, defs, e))
		_time("employment", reps, func(): Requests.employment(w, e))
		_time("teacher_to_seek", reps, func(): Lazy.l("res://sim/systems/traits.gd").teacher_to_seek(w, defs, e))
		_time("aim_process", reps, func(): AI.aim_process(w, defs, e))
		_time("aim_process focus", reps, func(): AI.aim_process(w, defs, e, String(e.ai.get("focus", ""))))
		_time("put_away tests", reps, func(): AI._food_carried(defs, e) > 12.0 or AI._fuel_count(defs, e.inventory) >= 8 or AI._heavy(defs, e) or AI._spare_gear(defs, e) or AI._remedies_carried(defs, e))
		_time("can_put_away", reps, func(): AI._can_put_away(w, defs, e, home))
		_time("wants_clothes", reps, func(): AI.wants_clothes(w, defs, e))
		_time("offers.candidate", reps, func(): Lazy.l("res://sim/systems/offers.gd").candidate(w, defs, e))
		_time("smith.wants_tool", reps, func(): Lazy.l("res://sim/systems/smithing.gd").wants_tool(w, defs, e, home, store, "axe"))
		_time("smith.arms_job", reps, func(): Lazy.l("res://sim/systems/smithing.gd").arms_job(w, defs, e, home, store))
		_time("training.option", reps, func(): Lazy.l("res://sim/systems/training.gd").option(w, defs, e))   # 0.79: the aim's part
		_time("bent.clear_option", reps, func(): Lazy.l("res://sim/systems/bent.gd").clear_option(w, defs, e))
		_time("fords.option", reps, func(): Lazy.l("res://sim/systems/fords.gd").option(w, defs, e))
		_time("saplings.ahead0", reps, func(): Lazy.l("res://sim/systems/saplings.gd").ahead(w, defs, e, 0))
		_time("saplings.ahead1", reps, func(): Lazy.l("res://sim/systems/saplings.gd").ahead(w, defs, e, 1))
		_time("paths.chore", reps, func(): Lazy.l("res://sim/systems/paths.gd").chore(w, defs, e))
		_time("saplings.chore", reps, func(): Lazy.l("res://sim/systems/saplings.gd").chore(w, defs, e))
		_time("saplings.tend_chore", reps, func(): Lazy.l("res://sim/systems/saplings.gd").tend_chore(w, defs, e))
		_time("gather firewood spot", reps, func(): AI._nearest_tag_spot(w, defs, e.pos, "forest", "chop_firewood", e) if e.pos != null else null)   # 1.1 (reach_border): the gathering searches
		_time("gather food spot", reps, func(): AI._nearest_food_spot(w, defs, e) if e.pos != null else null)
		_time("sub gather food spot, free", reps, func(): _food_free(w, e) if e.pos != null else null)
		_time("sub reach_of", reps, func(): Land.reach_of(w, e, e.pos) if e.pos != null else null)
		_time("clothes.better_in", reps, func(): Lazy.l("res://sim/systems/clothes.gd").better_in(defs, e, store) if store != null else null)
	spread.sort()
	var us := spread.map(func(x): return int(x[0]))
	print("CHOOSE per person: median %.1f ms, p90 %.1f, max %.1f (%s), n %d" % [us[us.size() / 2] / 1000.0, us[int(us.size() * 0.9)] / 1000.0, us[-1] / 1000.0, spread[-1][1], us.size()])
	for sp in spread.slice(maxi(0, spread.size() - 10)):   # 0.58: the dearest thinks, by whom
		print("  THINK %-12s %s %.1f ms" % [sp[1], sp[2], int(sp[0]) / 1000.0])
	var t0 := Time.get_ticks_usec()
	var snap: Dictionary = Codec.to_dict(w, defs, "x", true)
	print("snapshot %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	if Prof.on:
		Prof.on = false
		Prof.report(60)
	var ks: Array = acc.keys()
	ks.sort_custom(func(a, b): return int(acc[a]) > int(acc[b]))
	for k in ks:
		print("  %-26s %8.1f ms %6d calls %8.1f us" % [k, acc[k] / 1000.0, calls[k], float(acc[k]) / calls[k]])
	quit(0)
