extends SceneTree
## 0.84 (folk): a new land's first season, counted. Loads the designer's pulls (9,1 live, its atlas and
## home map), moves the clock on (`--shift`, so the land is founded in the season the designer's 9,1
## was: the last day of summer), crosses west onto a land never built, and lives `--days` days there:
## by the day step (as a frozen land is caught up), or `--live` with the player standing in the
## village with the most food (as the designer did at Lindenthorpe).
##   godot --headless --path game --script res://tools/measure_folk084.gd -- [--pulls DIR] [--shift 44]
##       [--days 60] [--live] [--every 10] [--dir west|east]
## Prints people and food a head by village at founding, at arrival and every `--every` days; then
## deaths by cause, hunger person-days, raids set out (desperate thieves / organised: bold, war
## parties, bands) and raids that took something, for the founding days and the days after.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Places := preload("res://sim/systems/places.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const GRAINS := ["barley", "oats", "rye"]

const V := "0.84.0-measure"

var defs: Defs
var every := 10
var hunger := {"hungry": 0, "starving": 0}
var _founding := {}


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	every = maxi(1, int(args.get("every", 10)))
	var days := int(args.get("days", 60))
	var live := args.has("live")
	var found := _pulls(String(args.get("pulls", "")))
	if found.is_empty():
		print("the designer's pulls aren't here")
		quit(1)
		return
	var dir := ProjectSettings.globalize_path("user://measure_folk084")
	_rm(dir)
	var st := Store.new(dir)
	var home := args.has("home")   # the home map (maps/0_1.json) itself, lived `--days` by the day step
	_copy(String(found[1 if home else 0]).path_join("maps/0_1.json" if home else "world.json"), dir.path_join("world.json"))
	_copy(String(found[1]).path_join("atlas.json"), dir.path_join("atlas.json"))
	_copy(String(found[1]).path_join("maps/0_1.json"), dir.path_join("maps/0_1.json"))
	var l := st.load_world(defs)
	if l.world == null:
		print("didn't load: %s" % l.fatal)
		quit(1)
		return
	var w: World = l.world
	if home:
		_home_run(w, days)
		return
	var shift := int(args.get("shift", 44))
	w.time += shift * Clock.DAY
	var way := Atlas.WEST if String(args.get("dir", "west")) == "west" else Atlas.EAST
	var to := Atlas.neighbour(w.atlas, String(w.cell), way)
	print("from %s on day %d (%s); building %s (%s), founded %d days back" % [w.cell, Clock.day(w.time) + 1, _season(w), to, String(w.atlas.maps[to].name), Atlas.build_days])
	var ws := Atlas.wishes(defs, w.atlas, to)
	var vs: Array = w.atlas.maps[to].villages
	for i in vs.size():
		print("  wish %s %s: summary %d people, food %d -> folk %d, food x%.2f" % [vs[i].name, vs[i].kind, int(vs[i].people), int(vs[i].food), int(ws[i].folk), float(ws[i].food)])
	_edge(w, way)
	Atlas.watch = _watch
	World.tapping = true
	World.tapped = {}
	Preserve.counting = true
	Preserve.cooked = {}
	var t0 := Time.get_ticks_msec()
	var r := Atlas.cross(st, w, defs, way, V)
	Atlas.watch = Callable()
	if String(r.get("error", "")) != "":
		print("crossing: %s" % r.error)
		quit(1)
		return
	print("CROSSING %d ms" % (Time.get_ticks_msec() - t0))
	var w2: World = r.world
	_tally(w2, 0, "FOUNDING DAYS", _founding)
	_grain(w2, 0, "FOUNDING DAYS")
	_counts(w2, "ARRIVAL (day %d, %s)" % [Clock.day(w2.time) + 1, _season(w2)])
	var since := w2.events.size()
	var purged0 := int(w2.events_purged)
	hunger = {"hungry": 0, "starving": 0}
	World.tapped = {}
	Preserve.cooked = {}
	var t1 := Time.get_ticks_msec()
	if live:
		var best := ""
		var most := -1.0
		for p in w2.map.places:
			var f := Places.food_at(w2, defs, Places.area(w2, String(p.id)))
			if f > most:
				most = f
				best = String(p.id)
		w2.pc_entity().pos = Atlas.open_near(w2, Places.area(w2, best).get_center())
		w2.pc_entity().action = null
		print("live: the player stands in %s" % Villages.name_of(w2, best))
		for d in days:
			Sim.run(w2, defs, Clock.DAY)
			_hunger(w2)
			if (d + 1) % every == 0:
				_counts(w2, "  +%d days (%d s)" % [d + 1, (Time.get_ticks_msec() - t1) / 1000], true)
	else:
		var from := int(w2.time)
		Atlas.catch_up_begin(w2, defs)
		for d in days:
			Chronicle.day(w2, defs)
			_hunger(w2)
			if (d + 1) % every == 0:
				_counts(w2, "  +%d days" % (d + 1), true)
		Atlas.catch_up_end(w2, defs, from + days * Clock.DAY, from, days)
	print("%d days %s: %d ms" % [days, "live" if live else "by the day step", Time.get_ticks_msec() - t1])
	_counts(w2, "AFTER %d DAYS" % days)
	var after := {}
	_tally(w2, since - (int(w2.events_purged) - purged0), "AFTER ARRIVAL", after)
	_grain(w2, since - (int(w2.events_purged) - purged0), "AFTER ARRIVAL")
	print("hunger person-days after arrival: hungry (food < 70) %d, starving (food < 30) %d" % [int(hunger.hungry), int(hunger.starving)])
	quit(0)


## The home map's villages over `days` by the day step: food days a head, hunger, grain cooked.
func _home_run(w, days: int) -> void:
	_counts(w, "HOME %s day %d (%s)" % [w.cell, Clock.day(w.time) + 1, _season(w)])
	var since: int = w.events.size()
	var purged0 := int(w.events_purged)
	World.tapping = true
	World.tapped = {}
	Preserve.counting = true
	Preserve.cooked = {}
	var from := int(w.time)
	var t1 := Time.get_ticks_msec()
	Atlas.catch_up_begin(w, defs)
	for d in days:
		Chronicle.day(w, defs)
		_hunger(w)
		if (d + 1) % every == 0:
			_counts(w, "  +%d days" % (d + 1))
	Atlas.catch_up_end(w, defs, from + days * Clock.DAY, from, days)
	print("%d days by the day step: %d ms" % [days, Time.get_ticks_msec() - t1])
	var t := {}
	_tally(w, since - (int(w.events_purged) - purged0), "HOME %d DAYS" % days, t)
	_grain(w, since - (int(w.events_purged) - purged0), "HOME")
	print("hunger person-days: hungry (food < 70) %d, starving (food < 30) %d" % [int(hunger.hungry), int(hunger.starving)])
	quit(0)


func _watch(w, stage: String, day: int) -> void:
	if stage == "begin":
		_counts(w, "FOUNDED (day %d, %s)" % [Clock.day(w.time) + 1, _season(w)])
		return
	if stage == "catch_up":
		_hunger_into(w, _founding)
		if day % every == 0:
			_counts(w, "  founding day %d" % day, true)


func _hunger(w) -> void:
	_hunger_into(w, hunger)


func _hunger_into(w, into: Dictionary) -> void:
	for e in w.living_people():
		if e.kind != "person" or e.id == w.pc:
			continue
		var f := float(e.needs.get("food", 100.0))
		if f < 70.0:
			into["hungry"] = int(into.get("hungry", 0)) + 1
		if f < 30.0:
			into["starving"] = int(into.get("starving", 0)) + 1


func _season(w) -> String:
	return Clock.season(int(w.time), defs.config.calendar)


func _counts(w, head: String, short := false) -> void:
	var per_day: float = Chronicle._per_person_day(defs)
	var ids: Array = w.made_kinds.keys()
	if ids.is_empty():   # (the home map: its own places)
		for p in w.map.places:
			ids.append(String(p.id))
	ids.sort()
	var parts := PackedStringArray()
	var total := 0
	for p in ids:
		if not w.place_ids.has(String(p)):
			continue
		var fd: Dictionary = Places.food_days(w, defs, String(p), per_day)
		total += int(fd.people)
		parts.append(("%s %d" % [Villages.name_of(w, String(p)), fd.people]) + ("" if short else " (%.0f d)" % float(fd.days)))
	print("%s: %d in villages, %d living: %s" % [head, total, w.living_people().size(), ", ".join(parts)])


## Deaths by cause, raids set out (desperate / organised) and raids through, from event `from` on.
func _tally(w, from: int, what: String, hung: Dictionary) -> void:
	var t := {}
	for i in range(maxi(0, from), w.events.size()):
		var ev = w.events[i]
		var k := ""
		match String(ev.kind):
			"died":
				k = "died:" + String(ev.data.get("cause", "?"))
			"raid_set_out":
				k = "set_out:" + ("war" if ev.data.has("war") else ("bold" if bool(ev.data.get("bold", false)) else "desperate"))
			"raided":
				k = "raided:" + ("war" if ev.data.has("war") else ("band" if ev.data.has("band") or ev.data.has("led") else ("grudge" if ev.data.has("grudge") else "thief")))
			"war_party", "clash", "raid_foiled", "alms", "moved", "asked_help", "band_formed", "exodus":
				k = String(ev.kind)
		if k != "":
			t[k] = int(t.get(k, 0)) + 1
	var dead := 0
	for k in t:
		if String(k).begins_with("died:"):
			dead += int(t[k])
	var keys := t.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s %d" % [k, int(t[k])])
	print("%s: %d dead; %s; hungry person-days %d, starving %d" % [what, dead, ", ".join(parts), int(hung.get("hungry", 0)), int(hung.get("starving", 0))])


func _edge(w, way: Vector2i) -> void:
	var pc = w.pc_entity()
	var x: int = 0 if way == Atlas.WEST else int(w.map.width) - 1
	var at := Vector2i(x, w.map.height / 3)
	for i in 400:
		for s in [1, -1]:
			var p: Vector2i = at + Vector2i(0, 1) * i * s
			if p.y >= 0 and p.y < w.map.height and w.map.walkable(p) and w.structure_at(p) == null:
				pc.pos = p
				pc.action = null
				return


func _pulls(base: String) -> Array:
	if base == "":
		var here := ProjectSettings.globalize_path("res://").get_base_dir()
		for up in 6:
			var p := here.path_join("build/logs/phone")
			if DirAccess.dir_exists_absolute(p):
				base = p
				break
			here = here.get_base_dir()
	if base == "" or not DirAccess.dir_exists_absolute(base):
		return []
	var dirs := Array(DirAccess.get_directories_at(base))
	dirs.sort()
	var live := ""
	var maps := ""
	for i in range(dirs.size() - 1, -1, -1):
		var d := base.path_join(dirs[i])
		if maps == "" and FileAccess.file_exists(d.path_join("maps/0_1.json")) and FileAccess.file_exists(d.path_join("atlas.json")):
			maps = d
		if maps != "" and live == "" and FileAccess.file_exists(d.path_join("world.json")) and d == maps:
			live = d
	return [] if live == "" or maps == "" else [live, maps]


func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	DirAccess.copy_absolute(from, to)


func _rm(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	for sub in DirAccess.get_directories_at(d):
		_rm(d.path_join(sub))


## Grain out of the ledger: into meals (Preserve's count), rotted (the log), the rest eaten as it is.
func _grain(w, from: int, what: String) -> void:
	var rotted := {}
	for i in range(maxi(0, from), w.events.size()):
		var ev = w.events[i]
		if String(ev.kind) == "rotted" and String(ev.data.get("item", "")) in GRAINS:
			rotted[ev.data.item] = int(rotted.get(ev.data.item, 0)) + int(ev.data.get("qty", 0))
	var parts := PackedStringArray()
	for g in GRAINS:
		var out := int(World.tapped.get(g, 0))
		var c := int(Preserve.cooked.get(g, 0))
		var r := int(rotted.get(g, 0))
		if out > 0:
			parts.append("%s: %d out, %d cooked, %d rotted, %d eaten raw" % [g, out, c, r, maxi(0, out - c - r)])
	print("GRAIN %s: %s" % [what, ", ".join(parts) if not parts.is_empty() else "none used"])
