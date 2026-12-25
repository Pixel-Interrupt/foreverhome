extends SceneTree
## 0.70: a feral herd asleep and huddled at night, and one's sheet, for the player's look.
##   xvfb-run -a -s "-screen 0 411x888x24" godot --path game --rendering-driver opengl3 --resolution 411x888
##       --script res://tools/shots070.gd -- --no-title --world-dir /abs/dir --shots /abs/out
const Args := preload("res://tools/args.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Clock := preload("res://sim/core/clock.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Slumber := preload("res://sim/systems/slumber.gd")
const Sim := preload("res://sim/sim.gd")

var m
var n := 0
var started := false
var shots := ""


func _initialize() -> void:
	shots = String(Args.parse().get("shots", ""))
	DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _process(_d: float) -> bool:
	n += 1
	if n > 40000:
		quit(1)
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	await _frames(10)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	await _frames(20)
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._stop_time()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	# the nearest herd
	var herd: Array = []
	var best := 1 << 30
	for kind in Feral.herds(w).keys():
		for h in Feral.herds(w)[kind].values():
			var dd := Combat.dist(h[0].pos, pc.pos)
			if dd < best:
				best = dd
				herd = h
	# a mild summer evening, then the night falls
	var cal: Dictionary = defs.config.calendar
	var year := Clock.year(w.time, cal)
	w.time = (year * Clock.year_days(cal) + int(cal.season_days) + 3) * Clock.DAY + 20 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	Weather.update(w, defs)
	pc.action = null
	pc.combat = {}
	pc.pos = herd[0].pos + Vector2i(0, 4)
	for i in 6:
		if w.map.walkable(pc.pos) and w.structure_at(pc.pos) == null:
			break
		pc.pos += Vector2i(1, 0)
	Tiers.update(w, defs)
	for a in herd:
		a.ai.erase("woke")
	Sim.run(w, defs, 3 * Clock.HOUR)
	for idn in defs.ids("needs"):
		pc.needs[idn] = 100.0
	print("herd of %d %s, asleep %d" % [herd.size(), herd[0].animal, herd.filter(func(a): return Slumber.asleep(a)).size()])
	var mid := Vector2i.ZERO
	for a in herd:
		mid += a.pos
	mid = mid / herd.size()
	pc.pos = mid + Vector2i(0, 3)   # (set down, not walked: it wakes nobody)
	for i in 6:
		if w.map.walkable(pc.pos) and w.structure_at(pc.pos) == null:
			break
		pc.pos += Vector2i(1, 0)
	m._season_seen = Clock.season(w.time, cal)   # (no "Summer has arrived" card over the shot)
	m._season_due = ""
	await _frames(4)
	m.season_card.visible = false
	await _shot("herd_night")
	m._open_animal(herd[0])
	await _shot("feral_sheet_asleep")
	m.sheet.close()
	quit(0)
