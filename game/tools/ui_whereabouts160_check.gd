extends SceneTree
## 1.6 (village_whereabouts) on the real screen: a village the player has been told of is on the land map as a faint
## name by a question mark, about where it is; a tap says which way and how far; the legend names the kind; Realm
## and the village's own page say where it is, and say so when nobody has told them; a caravan is offered only the
## places somebody knows the way to, and its flag stands where they were told; seen, the mark goes.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_whereabouts160_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_whereabouts160.py runs it.

const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const News := preload("res://sim/systems/news.gd")
const Whereabouts := preload("res://sim/systems/whereabouts.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Explore := preload("res://sim/systems/explore.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 20000:
		print("FAIL timed out")
		quit(1)
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))



func _said() -> String:
	var out := PackedStringArray()
	for l in m.minimap.legend.find_children("*", "Label", true, false):
		out.append(String(l.text))
	return " ".join(out)


func _tap(at: Vector2) -> String:
	m.minimap._hold_input(true, at, 1)
	m.minimap._hold_input(false, at, 0)
	await _frames(2)
	return m.minimap.told()


## Every word on the open sheet.
func _sheet() -> String:
	var out := PackedStringArray()
	for l in m.sheet.find_children("*", "Label", true, false) + m.sheet.find_children("*", "Button", true, false):
		if l.is_visible_in_tree():
			out.append(String(l.text))
	return " | ".join(out)


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(2)
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	var hearth = w.entities[w.homestead]
	for k in ["tales", "herds_heard", "ways_told"]:
		hearth.ai.erase(k)
	pc.ai["news"] = []
	var home := Places.home_id(w, pc)
	var ids := []
	for p in w.map.places:
		var pid := String(p.id)
		if pid != home and w.place_ids.has(pid) and not Places.members(w, pid).is_empty() and not Whereabouts.seen(w, defs, pid):
			ids.append(pid)
	ids = Whereabouts._by_distance(w, ids, Places.area(w, home).get_center())
	check("villages not yet seen", ids.size() >= 1, "%s" % [ids])
	var pid: String = ids[-1]
	var label := Places.label(w, pid)
	var folk: Array = Places.members(w, home).filter(func(e): return e.id != w.pc and e.kind == "person")
	var teller = folk[0]

	# --- before anybody has said ---
	News.learn(w, pc, {"k": "ways", "p": pid, "s": "farming", "t": w.time, "m": 9, "b": 2}, teller.id)
	m._open_village_known(pid)
	await _frames(4)
	check("not_told: its page says nobody has said where", "Where: Nobody has told you." in _sheet(), _sheet())
	await _shot("01_not_told")
	m.sheet.close()

	# --- told ---
	News.learn(w, pc, Whereabouts.piece(w, pid), teller.id)
	var marks: Array = m.minimap.rumours().filter(func(r): return String(r.k) == "way")
	check("told: one mark", marks.size() == 1 and String(marks[0].p) == pid, "%s" % [marks])
	m.minimap.toggle()
	await _frames(20)
	check("told: the legend names villages", "Villages" in _said(), _said())
	check("told: its name is by the mark", m.minimap.told_names([]).any(func(t): return String(t[0]) == label), "%s" % [m.minimap.told_names([])])
	var words: String = await _tap(m.minimap.to_view(Vector2(int(marks[0].x) + 0.5, int(marks[0].y) + 0.5)))
	print("  " + words)
	check("told: a tap says which way and how far", label in words and (" hour" in words or "close by" in words), words)
	await _shot("02_map")
	m.minimap.toggle()
	m._open_village_known(pid)
	await _frames(4)
	check("told: its page says where", "from what you've been told" in _sheet() or "close by" in _sheet(), _sheet())
	await _shot("03_page")
	m.sheet.close()
	m._open_news("news")
	await _frames(4)
	check("told: it is news", label + " is " in _sheet(), _sheet())
	await _shot("04_news")
	m.sheet.close()

	# --- a caravan ---
	m._open_trip_targets("trade")
	await _frames(4)
	check("caravan: offered the place told of", label in _sheet(), _sheet())
	await _shot("05_caravan")
	m.sheet.close()
	check("caravan: set", m._command({"type": "trip_set", "k": "trade", "to": pid}), "")
	var fl: Array = Trip.flags(w)
	check("caravan: the flag stands where they were told", fl.size() == 1 and int(fl[0].x) == int(marks[0].x) and int(fl[0].y) == int(marks[0].y), "%s %s" % [fl, marks])

	# --- seen ---
	Explore.reveal(w, defs, Places.area(w, pid).get_center(), 8)
	m.minimap.toggle()
	await _frames(20)
	check("seen: the mark goes", not m.minimap.rumours().any(func(r): return String(r.k) == "way"), "")
	await _shot("06_seen")

	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
