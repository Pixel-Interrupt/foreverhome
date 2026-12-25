extends SceneTree
## The brochure site's screenshots (docs: foreverhome-site): a fresh world, never anyone's own, run
## on to an hour of a chosen day and saved to a folder that site_shot.gd then opens.
##   godot --headless --path game --script res://tools/site_world.gd -- --dir DIR --seed 7 --days 3 --hour 19

const Args := preload("res://tools/args.gd")
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Far := preload("res://sim/systems/far.gd")
const Store := preload("res://sim/save/store.gd")
const Places := preload("res://sim/systems/places.gd")


func _initialize() -> void:
	var a := Args.parse()
	var defs := Defs.new()
	defs.load_dir("res://data")
	var w
	if a.has("from"):   # a world made before, its player topped up again (and the clock run on a little)
		w = Store.new(String(a.from)).load_world(defs).world
		w._defs = defs
	else:
		w = World.new()
		w.found(defs, int(a.get("seed", "7")), "2026-01-01T00:00:00Z", true)
		w._defs = defs
		Far.ensure(w, defs)
	var pc = w.pc_entity()
	if a.has("without"):   # a building left out of the picture (the copy only): --without god_temple,shrine
		var drop := String(a.without).split(",")
		w.structures = w.structures.filter(func(st): return not String(st.type) in drop)
		w.index_structures(defs)
	if a.has("revive") and not pc.alive:   # a copy of a map the player has left: they stand in it again, for the picture
		pc.alive = true
		pc.cause = ""
		pc.tier = 1
	if a.has("jump"):   # a copy of a lived-in world: the clock moved on to the season and hour, nothing lived (a picture only)
		var cal: Dictionary = defs.config.calendar
		var t: int = (w.time / Clock.DAY) * Clock.DAY
		while Clock.season(t, cal) != String(a.jump):
			t += Clock.DAY
		w.time = t + int(a.get("hour", "10")) * Clock.HOUR
		if a.has("sky"):
			w.weather["sky"] = String(a.sky)
		for st in w.structures:   # every hearth, fire, and lamp lit, as they would be of an evening
			if st is Dictionary and defs.get_def("structures", String(st.type)).has("burns"):
				st["fuel"] = maxf(float(st.get("fuel", 0.0)), 12.0)
		if String(a.jump) == "winter":   # the harvest the jump skipped: the fields lie bare under the snow
			for st in w.structures:
				if st is Dictionary and st.has("crop"):
					st.erase("crop")
		a["days"] = "0"
		a["hour"] = str(Clock.hour(w.time))
	var until: int = w.time + int(a.get("days", "2")) * Clock.DAY
	for n in pc.needs.keys():
		pc.needs[n] = 100.0
	while w.time < until or Clock.hour(w.time) != int(a.get("hour", "18")):
		Sim.run(w, defs, Clock.HOUR)
		for n in pc.needs.keys():   # content in the pictures: every need met
			pc.needs[n] = 100.0
	if a.has("place"):   # the player set down in the middle of a village, so the camera shows it
		var r: Rect2i = Places.area(w, String(a.place))
		var c := r.position + r.size / 2
		if a.has("homes"):   # among the houses: beside the dwelling nearest the middle
			var best_d := 1 << 30
			for st in Places.in_area(w, r):
				var cap := int(defs.get_def("structures", String(st.type)).get("capacity", 0))
				var sp := Vector2i(int(st.pos[0]), int(st.pos[1]))
				if cap > 0 and (sp - c).length_squared() < best_d:
					best_d = (sp - c).length_squared()
					c = sp + Vector2i(1, 3)
		var best = null
		for d in 12:
			for y in range(c.y - d, c.y + d + 1):
				for x in range(c.x - d, c.x + d + 1):
					var q := Vector2i(x, y) + Vector2i(int(a.get("dx", "0")), int(a.get("dy", "0")))
					if best == null and w.map.walkable(q) and w.structure_at(q) == null:
						best = q
		if best != null:
			pc.pos = best
			pc.action = null
	print("places: ", w.place_ids.keys())
	var dir := String(a.get("dir", "/tmp/site_world"))
	DirAccess.make_dir_recursive_absolute(dir)
	var err = Store.new(dir).save(w, defs, "1.1")
	print("site_world: seed %s, day %d %02d:00, %s at %s -> %s (%s)" % [a.get("seed", "7"), Clock.day(w.time), Clock.hour(w.time), pc.name, pc.pos, dir, error_string(err)])
	quit(0)
