extends "res://tools/check_sim098.gd"
## 1.6 (storm_by_nature; systems/drench.gd `drives_in`): how long someone works on in a storm is their nature and their own
## warmth, never their people: the timid go in at once, most once it chills them, the tough when they are cold.
##   godot --headless --path game --script res://tools/check_storm160.gd [-- --only name]

const Needs160 := preload("res://sim/systems/needs.gd")

const LIST := ["by_nature_and_warmth", "whatever_their_people", "a_storm_day_at_home"]


func _initialize() -> void:
	defs = Defs.new()
	defs.load_dir("res://data")
	var args := OS.get_cmdline_user_args()
	var bad := 0
	for n in LIST:
		if args.has("--only") and args[args.find("--only") + 1] != n:
			continue
		var why: String = call(n)
		print("%s %s%s" % ["PASS" if why == "" else "FAIL", n, "" if why == "" else ": " + why])
		bad += 0 if why == "" else 1
	quit(1 if bad else 0)


func _who(w: World, traits: Array, wil: int, dressed: bool):
	var e = _lodger(w, "homestead")
	e.ai["traits"] = traits
	e.attributes["willpower"] = wil
	if dressed:
		for it in ["wool_cloak", "wool_tunic", "fur_hood", "leather_boots"]:
			_give(w, e.inventory, it, 1)
	return e


func by_nature_and_warmth() -> String:
	var w := _world()
	w.time += 30 * Clock.DAY + 11 * Clock.HOUR   # (an autumn day)
	_storm(w)
	var open := Places.area(w, "homestead").get_center()
	var timid = _who(w, ["timid", "steady"], 14, true)
	var warm = _who(w, ["steady", "curious"], 10, true)
	var thin = _who(w, ["steady", "curious"], 10, false)
	var tough = _who(w, ["bold", "steady"], 10, false)
	var strong = _who(w, ["steady", "curious"], 13, false)
	for e in [timid, warm, thin, tough, strong]:
		e.pos = open
		e.needs["warmth"] = 100.0
		print("   %s wil %d feels %.1f out in it" % [e.ai.traits, e.attributes.willpower, Needs160.felt_out(w, defs, e)])
	var got: Array = [timid, warm, thin, tough, strong].map(func(e): return Drench.drives_in(w, defs, e))
	if got != [true, false, true, false, false]:
		return "timid in, warm out, thin in, bold out, strong-willed out: %s" % [got]
	tough.needs["warmth"] = 78.0
	warm.needs["warmth"] = 78.0
	if not Drench.drives_in(w, defs, tough) or not Drench.drives_in(w, defs, warm):
		return "the chilled go in"
	var hut = w.structures.filter(func(s): return String(s.type) == "hut")
	if hut.is_empty():
		return "no hut"
	tough.pos = Vector2i(int(hut[0].pos[0]), int(hut[0].pos[1]))
	tough.needs["warmth"] = 88.0
	if not Drench.drives_in(w, defs, tough):
		return "in out of it, the tough warm up first"
	tough.needs["warmth"] = 97.0
	return "" if not Drench.drives_in(w, defs, tough) else "warmed, the tough go out again"


## The same nature, clothes, and warmth: the same answer, whoever's people they are.
func whatever_their_people() -> String:
	var w := _world()
	w.time += 30 * Clock.DAY + 11 * Clock.HOUR
	_storm(w)
	for t in [["timid", "steady"], ["steady", "curious"], ["bold", "steady"]]:
		var got := {}
		for f in defs.ids("peoples"):
			var e = _who(w, t, 10, true)
			e.people = f
			got[f] = Drench.drives_in(w, defs, e)
		if got.values().any(func(v): return v != got.values()[0]):
			return "%s: %s" % [t, got]
	return ""


## Eight autumn hours of storm at home, everyone in their own clothes: the timid keep in, the others get about, and
## nobody is out in it past being chilled for long.
func a_storm_day_at_home() -> String:
	var w := _world()
	w.time += 30 * Clock.DAY + 8 * Clock.HOUR
	var home: Rect2i = Places.area(w, "homestead")
	w.pc_entity().pos = home.position + Vector2i.ONE
	var who := {}
	for i in 6:
		var t: Array = [["timid", "steady"], ["steady", "curious"], ["bold", "steady"]][i % 3]
		who[_who(w, t, 10, true).id] = String(t[0])
	Places.settle_beds(w, defs, Places.members(w, "homestead"), home)
	Sim.run(w, defs, 30 * Clock.MINUTE)
	_storm(w)
	var out := {"timid": 0, "steady": 0, "bold": 0}
	var steps := 0
	var was := {}
	var lowest := 100.0
	for i in 8 * 12:
		Sim.run(w, defs, 5 * Clock.MINUTE)
		_feed(w.pc_entity())
		for id in who:
			var e = w.entities[id]
			lowest = minf(lowest, float(e.needs.warmth))
			var o: bool = not Drench.roofed(w, defs, e.pos)
			if i >= 6 and o:
				out[who[id]] += 5
			if who[id] == "timid" and o and not was.get(id, true):
				steps += 1
			was[id] = o
	print("   minutes out of doors, two of each over 7.5 hours: %s; the coldest anyone got %.0f" % [out, lowest])
	if out.bold <= out.timid or out.steady <= out.timid:
		return "the others should be about more than the timid"
	if lowest < 60.0:
		return "somebody stayed out till they were %.0f" % lowest
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]
