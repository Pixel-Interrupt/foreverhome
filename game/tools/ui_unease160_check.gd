extends SceneTree
## 1.6 (strangers_unease, band_scouting) on the real screen:
##  1. seen prying in another village, the player is told so by whoever asks (what they were seen at, in that person's words), and
##     told to leave, why and for how long;
##  2. a stranger who won't stop, in the village the player heads: a card named for it, with Tell them to leave and Let it go;
##  3. a band's page says how to judge when they will come, and near its camp says it; too close for too long, the
##     warning, then the fight.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_unease160_check.gd -- --world-dir /abs/dir --no-new-world
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.

const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Unease := preload("res://sim/systems/unease.gd")
const Scouts := preload("res://sim/systems/scouts.gd")
const Expel := preload("res://sim/systems/expel.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Duel := preload("res://tools/duel_lib.gd")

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
	if n > 40000:
		print("FAIL timed out")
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
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


## Nothing of the sheet's ends past the screen's right edge.
func _fits() -> String:
	var wide: float = root.get_visible_rect().size.x
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Control and nd.is_visible_in_tree() and (nd is Label or nd is Button):
			var r: Rect2 = nd.get_global_rect()
			if r.end.x > wide + 1.0:
				return "%s ends at %.0f" % [nd.name, r.end.x]
		for c in nd.get_children():
			stack.append(c)
	return ""


func _band(w, defs, from: String, k: int):
	var at: Vector2i = Places.area(w, from).get_center()
	var party := []
	for i in k:
		var e = Duel.person(w, defs, ["Hrolf", "Sigrun", "Ulfar", "Brand", "Eydis", "Torvi"][i % 6], at, ["club"] if i % 2 == 0 else [], "aggressive", "melee", {"strength": 13})
		e.ai["wandering"] = {"since": w.time, "from": from}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	return Groups.group_of(w, party[0])


func _toasts() -> String:
	return " | ".join(m.hud.history.map(func(h): return String(h.text)))


func _shown() -> void:
	m._announce_events()
	await _frames(6)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(60)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	var home := Places.home_id(w, pc)
	var other := ""
	for p in w.map.places:
		if String(p.id) != home and w.place_ids.has(String(p.id)) and Places.members(w, String(p.id)).size() > 1 and other == "":
			other = String(p.id)
	var by = Places.members(w, other)[0]
	await _shown()

	# --- 1. the player, prying ---
	for what in ["study", "magic", "store"]:
		w.record("asked_business", [by.id, pc.id], {"place": other, "why": what}, true)
		await _shown()
		check("1: asked your business over the %s" % what, _toasts().contains(String(m.ASKED_BUSINESS[what])) and _toasts().contains(by.name + ":"), _toasts().right(300))
	await _shot("1_asked")
	Unease.tell(w, defs, pc, other, "study", by)
	await _shown()
	var t := _toasts()
	check("1: told to leave, for a few days", t.contains("Stay away for a few days.") and t.contains("uneasy"), t.right(300))
	check("1: and not for magic, or a covenant", not t.contains("covenant") and not t.contains("casting"), t.right(400))
	await _shot("1_told")
	pc.ai.erase(Bent.UNWELCOME)

	# --- 2. a stranger in your village ---
	pc.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	w.entities[int(w.place_ids[home])].ai["head"] = pc.id
	var x = Chronicle._new_adult(w, defs, "Mabel", w.time - 30 * Clock.year_seconds(defs.config.calendar), other)
	x.tier = 1
	x.pos = pc.pos + Vector2i(2, 0)
	m.sheet.close()
	Expel.ask(w, defs, x, home, {"pry": "store", "lives": false})
	await _shown()
	if not m.sheet.visible:
		m._open_petition()
		await _frames(6)
	t = _sheet_text()
	check("2: a card for the head", String(m.sheet._name).begins_with("A stranger in ") and t.contains("hanging about the stores"), "%s / %s" % [m.sheet._name, t.left(300)])
	check("2: both answers", t.contains("Tell them to leave") and t.contains("Let it go") and t.contains("%d days" % Unease.BARRED_DAYS), t.left(500))
	check("2: it fits", _fits() == "", _fits())
	await _shot("2_card")
	if m._command({"type": "petition", "choice": "tell"}):
		m.sheet.close()
	await _shown()
	check("2: told by you", _toasts().contains("You told Mabel to leave") and Bent.banned_from(w, x, home), _toasts().right(300))

	# --- 3. a band's camp ---
	var g = _band(w, defs, home, 4)
	check("3: a band camps", g != null)
	if g != null:
		var folk := Groups.members(w, g)
		for e in folk:
			e.pos = Vector2i(g.pos)
			e.tier = 2
		var was: Vector2i = pc.pos
		m._open_roving(g.id)
		await _frames(8)
		t = _sheet_text()
		check("3: from afar, how to find out", t.contains("From near their camp you could judge"), t.left(500))
		check("3: it fits", _fits() == "", _fits())
		await _shot("3_afar")
		m.sheet.close()
		pc.pos = Vector2i(g.pos) + Vector2i(Scouts.LOOK - 3, 0)
		m._open_roving(g.id)
		await _frames(8)
		t = _sheet_text()
		check("3: near, when they'll come", t.contains(Scouts.about_when(Scouts.food_days(w, defs, g))) and t.contains("go robbing"), t.left(500))
		await _shot("3_near")
		m.sheet.close()
		w.record("camp_warned", [folk[0].id, pc.id], {"nm": String(g.name)}, true)
		w.record("camp_set_on", [folk[0].id, pc.id], {"nm": String(g.name)}, true)
		await _shown()
		check("3: warned off, and then not", _toasts().contains("That's close enough") and _toasts().contains("had enough of you watching"), _toasts().right(300))
		pc.pos = was
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
