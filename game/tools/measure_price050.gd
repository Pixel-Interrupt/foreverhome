extends SceneTree
## 0.50 (magic's price): how much casting a world does, and where, and what it leaves on the
## land. Live play for --days (the player kept fed and rested at home, as tools/census.gd keeps
## them: the player's own casting is the player's, not the sim's), then optionally a skip of
## --years. Prints casts by the caster's home and spell, per day, and the land's strain
## (systems/strain.gd) per place at every --every days and at each year of the skip.
##   godot --headless --path game --script res://tools/measure_price050.gd -- \
##       [--world fresh|/abs/export.json] [--seed 5] [--days 60] [--years 0] [--every 15] [--pc-casts N]
## --pc-casts N: the player casts Keep (else Glimmer, Hearthglow) N times a day at home, where they
## can afford it, to stand for a player who leans on magic. --strain homestead:40,brackenford:20
## starts those places' land strained.
## 1.3 (century_strain): --check-world builds check_price050's century world (seed 7, Brackenford
## settled, six graves at Brackenford, day 3 06:00); every strain line also prints, per place, the
## spoil tiles standing, the tiles dug since the last line, and the casts since the last line.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Store := preload("res://sim/save/store.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var w
var seen := 0
var purged := 0
var casts := {}      # home -> spell -> n
var by_day := {}     # home -> [n per day]
var day_casts := {}  # home -> n today
var effects := {}    # what strain did: kind -> n (cast_awry, soured crops and animals, restless nights, deaths, rites, stones)
var t_start := 0
var digs := {}        # 1.3: place -> tiles dug since the last strain line
var line_casts := {}  # 1.3: place cast in -> casts since the last strain line


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	var which := String(args.get("world", "fresh"))
	if args.has("check-world"):
		preload("res://sim/core/nature.gd").even = true
		w = World.new()
		w.found(defs, 7, "2026-01-01T00:00:00Z")
		w._defs = defs
		w.passer = {"place": "brackenford", "settled": true}
		w.time = 3 * Clock.DAY + 6 * Clock.HOUR
		_graves("brackenford", 6)
	elif which == "fresh":
		w = World.new()
		w.found(defs, int(args.get("seed", "5")), "2026-11-19T00:00:00Z")
	else:
		var r: Dictionary = Store.read_world_file(which, defs)
		if r.world == null:
			print("can't read %s: %s" % [which, r.error])
			quit(1)
			return
		w = r.world
		w._defs = defs
	var days := int(args.get("days", "60"))
	var years := int(args.get("years", "0"))
	var every := int(args.get("every", "15"))
	var pc_casts := int(args.get("pc-casts", "0"))
	if args.has("strain"):   # --strain homestead:40,brackenford:20: a land strained to start with
		for part in String(args.strain).split(","):
			var kv := part.split(":")
			if kv.size() == 2 and w.place_ids.has(kv[0]):
				w.entities[int(w.place_ids[kv[0]])].ai["strain"] = int(float(kv[1]) * 1000.0)
	if args.has("bench"):   # what strain costs: the day's turn with every place strained, a think's question, a cast's draw
		_bench()
		quit(0)
		return
	seen = w.events.size()
	purged = w.events_purged
	t_start = w.time
	var pc = w.pc_entity()
	print("MEASURE %s: day %d, %d alive; casters by home: %s" % [which, w.time / Clock.DAY, _alive(), _casters()])
	_strain_line("start")
	var t0 := Time.get_ticks_msec()
	for day in days:
		day_casts = {}
		for h in 24:
			if pc_casts > 0 and h >= 8 and h < 8 + pc_casts and pc.alive:
				_pc_cast(pc)
			Sim.run(w, defs, Clock.HOUR)
			if pc.alive:
				for n in defs.ids("needs"):
					pc.needs[n] = 100.0
				pc.health = 100.0
			_tally(false)
		for home in day_casts:
			if not by_day.has(home):
				by_day[home] = []
			by_day[home].append(int(day_casts[home]))
		if (day + 1) % every == 0 or day + 1 == days:
			print("-- live day %d (%.0f s): casts %s" % [day + 1, (Time.get_ticks_msec() - t0) / 1000.0, casts])
			_strain_line("live day %d" % (day + 1))
	if days > 0:
		print("LIVE %d days: casts by home and spell %s" % [days, casts])
		for home in by_day:
			var a: Array = by_day[home]
			var tot := 0
			var most := 0
			for n in a:
				tot += n
				most = maxi(most, n)
			print("  %s: %d casts in %d days (%.2f a day; days with any: %d; most in a day %d)" % [home, tot, days, float(tot) / days, a.size(), most])
	if years > 0:
		casts = {}
		Skip.begin(w, defs)
		var yd: int = Clock.year_days(defs.config.calendar)
		var ts := Time.get_ticks_msec()
		for y in years:
			Skip.run(w, defs, yd)
			_tally(true)
			_strain_line("skip year %d (%d alive, %.0f s)" % [y + 1, _alive(), (Time.get_ticks_msec() - ts) / 1000.0])
		Skip.finish(w, defs, years)
		print("SKIP %d years: casts %s" % [years, casts])
	quit(0)


func _bench() -> void:
	var Strain = load("res://sim/systems/strain.gd")
	var c: Dictionary = defs.config.balance
	var at := float(c.felt_from) + 0.3 * (float(c.full_at) - float(c.felt_from))
	var people: Array = w.living_people().filter(func(e): return e.kind == "person")
	var t0 := Time.get_ticks_usec()
	for i in 100:
		for pl in w.map.places:
			w.entities[int(w.place_ids[pl.id])].ai["strain"] = int(at * 1000.0)
		Strain.day(w, defs)
	var day_us := (Time.get_ticks_usec() - t0) / 100.0
	t0 = Time.get_ticks_usec()
	var n := 0
	for i in 20:
		for e in people:
			Strain.rite_wanted(w, defs, e)
			Strain.holds_back(w, defs, e)
			n += 1
	var think_us := float(Time.get_ticks_usec() - t0) / n
	for pl in w.map.places:
		w.entities[int(w.place_ids[pl.id])].ai.erase("strain")
	t0 = Time.get_ticks_usec()
	for i in 20:
		for e in people:
			Strain.rite_wanted(w, defs, e)
			Strain.holds_back(w, defs, e)
	var calm_us := float(Time.get_ticks_usec() - t0) / n
	t0 = Time.get_ticks_usec()
	for i in 100:
		Strain.day(w, defs)
	print("BENCH unstrained: Strain.day %.3f ms; rite_wanted + holds_back %.1f us a person" % [(Time.get_ticks_usec() - t0) / 100000.0, calm_us])
	var pc = w.pc_entity()
	t0 = Time.get_ticks_usec()
	for i in 1000:
		Strain.on_cast(w, defs, pc, "glimmer")
	var cast_us := (Time.get_ticks_usec() - t0) / 1000.0
	print("BENCH %d alive: Strain.day with every place strained %.2f ms; rite_wanted + holds_back %.1f us a person; on_cast %.1f us" % [people.size(), day_us / 1000.0, think_us, cast_us])


func _pc_cast(pc) -> void:
	for spell in ["keep", "glimmer", "hearthglow"]:
		if spell in pc.spells:
			var r := Commands.apply(w, defs, {"type": "cast", "spell": spell})
			if r == "":
				return


func _alive() -> int:
	return w.living_people().filter(func(e): return e.kind == "person" and e.alive).size()


func _casters() -> Dictionary:
	var out := {}
	for e in w.living_people():
		if e.kind == "person" and e.alive and not e.spells.is_empty():
			var h := Places.home_id(w, e)
			out[h] = int(out.get(h, 0)) + 1
	return out


var last_t := -1

func _tally(_skip: bool) -> void:
	_tally_events()
	last_t = w.time


func _tally_events() -> void:
	var after_purge := false
	if w.events_purged != purged:
		seen = maxi(0, seen - (w.events_purged - purged))
		purged = w.events_purged
		after_purge = true
	# (a purge keeps some old events at the front, so after one the index alone would count them
	# again: then only what happened since the last look counts)
	while seen < w.events.size():
		var ev: Dictionary = w.events[seen]
		seen += 1
		if after_purge and int(ev.t) < last_t:
			continue
		var k := String(ev.kind)
		if k in ["cast_awry", "livestock_soured", "tended_land", "restless_dead", "planned", "died"] or (k == "crop_failed" and String(ev.data.get("why", "")) == "soured") or (k == "drained" and bool(ev.data.get("land", false))):
			var key := k
			if k == "planned":
				if String(ev.data.get("type", "")) != "shrine":
					continue
				key = "shrine_planned"
			if k == "died":
				if String(ev.data.get("cause", "")) != "restless_dead":
					continue
				key = "killed_by_dead"
			if k == "restless_dead":
				key = "restless_nights"
			effects[key] = int(effects.get(key, 0)) + 1
		if k == "made" and String(ev.data.get("process", "")) == "dig_out_ground":
			var pl := String(load("res://sim/systems/strain.gd").place_at(w, defs, Vector2i(int(ev.data.get("x", 0)), int(ev.data.get("y", 0)))))
			digs[pl] = int(digs.get(pl, 0)) + 1
		if k != "cast":
			continue
		var who = w.entities.get(int(ev.who[0]))
		var home := Places.home_id(w, who) if who != null else "?"
		if home == "":
			home = "(none)"
		var sp := String(ev.data.get("spell", ""))
		if not casts.has(home):
			casts[home] = {}
		casts[home][sp] = int(casts[home].get(sp, 0)) + 1
		var cpl := String(load("res://sim/systems/strain.gd").place_of(w, defs, who)) if who != null else "?"
		line_casts[cpl] = int(line_casts.get(cpl, 0)) + 1
		day_casts[home] = int(day_casts.get(home, 0)) + 1


func _strain_line(label: String) -> void:
	if not ResourceLoader.exists("res://sim/systems/strain.gd"):
		return
	var Strain = load("res://sim/systems/strain.gd")
	print("STRAIN %s: %s; effects so far %s" % [label, Strain.summary(w, defs), effects])
	var spoil := {}
	for t in load("res://sim/systems/spoil.gd").tiles(w):
		var pl := String(Strain.place_at(w, defs, t[0]))
		spoil[pl] = int(spoil.get(pl, 0)) + 1
	var alive := {}
	for pl in w.map.places:
		alive[pl.id] = Places.members(w, String(pl.id)).filter(func(o): return o.kind == "person" and o.alive).size()
	print("  SPOIL standing %s; dug since %s; casts since (where cast) %s; alive %s" % [spoil, digs, line_casts, alive])
	digs = {}
	line_casts = {}


func _graves(place: String, n: int) -> void:
	var Strain = load("res://sim/systems/strain.gd")
	var Entity = load("res://sim/state/entity.gd")
	var area: Rect2i = Places.area(w, place)
	var at := Vector2i(area.end.x + 2, area.position.y)
	var kind := "grave_mound" if defs.has("structures", "grave_mound") else ""
	for id in defs.ids("structures"):
		if kind == "" and bool(defs.get_def("structures", id).get("grave", false)):
			kind = id
	var made := 0
	var y := 0
	while made < n and y < 20:
		for x in 6:
			var p := at + Vector2i(x, y)
			if made < n and w.map.walkable(p) and w.structure_at(p) == null and Strain.place_at(w, defs, p) == place:
				var dead = Entity.new()
				dead.id = w.new_id()
				dead.kind = "person"
				dead.name = "Old %d" % made
				dead.alive = false
				dead.born = 0
				w.add(dead)
				var g: Dictionary = w.add_structure(defs, kind, p)
				g["of"] = dead.id
				dead.ai["grave"] = int(g.id)
				made += 1
		y += 1
