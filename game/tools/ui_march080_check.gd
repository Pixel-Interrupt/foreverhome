extends SceneTree
## 0.80 orders to a band sent to help, on the real screen (411 x 888): Talk on one of them shows
## "Sent from <place>" with Follow me / Defend <home> / Go home (Defend lit: what they came for), the
## rows fit; a tap on Follow me gives the order (lit after, a toast); Menu → Your band lists them; Go
## home sends them off (the sheet closes, the trip ends "released"); Help's words.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_march080_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Defend := preload("res://sim/systems/defend.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Places := preload("res://sim/systems/places.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Help := preload("res://view/help.gd")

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
	if m.season_card.visible:
		m.season_card.hide()
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _text_of(top) -> String:
	var out := PackedStringArray()
	var stack: Array = [top]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


func _button(top, begins: String) -> Button:
	var stack: Array = [top]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and nd.is_visible_in_tree() and String(nd.text).begins_with(begins):
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _fits(top) -> String:
	var wide: float = root.get_visible_rect().size.x
	var stack: Array = [top]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Control and nd.is_visible_in_tree() and (nd is Label or nd is Button):
			var r: Rect2 = nd.get_global_rect()
			if r.end.x > wide + 1.0:
				return "%s ends at %.0f" % [nd.name, r.end.x]
		for c in nd.get_children():
			stack.append(c)
	return ""


## A call for help at home answered by Brackenford: two of theirs marched and there (as Defend's
## march leaves them, then arrived), stood beside the player.
func _aid(w, defs) -> Variant:
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var h = Defend._home(w)
	var id: int = int(h.ai.get("defend_n", 0)) + 1
	h.ai["defend_n"] = id
	var from := ""   # (the village nearest home with two to send: the screen's world may be any map)
	var people: Array = []
	var best := 1 << 30
	var by_home: Dictionary = Places.roster(w).by_home
	for hk in by_home.keys():
		var pid := String(hk)
		if pid == home or Places.is_group_home(pid) or Places.area(w, pid).size == Vector2i.ZERO:
			continue
		var them: Array = Defend.sendable(w, defs, pid)
		if them.size() < 2:
			them = by_home[hk].filter(func(e): return e.alive and e.id != w.pc and e.combat.is_empty() and not e.hostile)
		if them.size() < 2:
			continue
		var d: int = (Places.area(w, pid).get_center() - pc.pos).length_squared()
		if d < best:
			best = d
			from = pid
			people = them.slice(0, 2)
	print("  (sent from %s: %s)" % [from, people.map(func(e): return e.name)])
	if people.size() < 2:
		return null
	var c := {"id": id, "p": home, "on": -1, "nm": "the check's band", "n": 3, "t": w.time, "at": w.time + 30 * 3600, "d": from,
			"k": "ally", "pact": -1, "ans": "send", "hd": -1, "ids": people.map(func(e): return int(e.id)), "tg": -1, "there": 0, "pc": 0, "pct": 0, "res": ""}
	Defend._add(w, c)
	Defend._march(w, defs, c, people)
	var g = w.entities.get(int(c.tg))
	if g == null:
		print("  (no band marched: %s)" % [c])
		return null
	for e in people:
		if e.tier != 1:
			Tiers.promote(w, defs, e)
		e.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		e.action = null
	Trip.state(g)["stage"] = "there"
	Defend.arrived(w, defs, g)
	return g


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(240)
	if m.sheet.visible:
		m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var g = _aid(w, defs)
	check("aid_arrives", g != null and Defend.aid_for(w, pc).has(g), "%s" % [g])
	if g == null:
		_end()
		return
	var one = Trip.leader(w, g)
	m._refresh_hud()
	await _frames(5)
	# Talk on one of them.
	m._open_talk(one, "about")   # (1.3, talk_sheet_redo: orders to those sent are on the About tab)
	await _frames(10)
	var t := _text_of(m.sheet)
	var from_nm: String = Places.label(w, String(Trip.state(g).get("p", "")))
	check("talk_shows_where_from", t.to_lower().contains(("Sent from " + from_nm).to_lower()), from_nm + ": " + t.right(400))
	var missing := ["Follow me", "Defend", "Go home"].filter(func(x): return not t.contains(x))
	check("talk_has_three_orders", missing.is_empty(), "missing %s in %s" % [missing, t.left(500)])
	check("defend_is_lit", t.contains("now"), t.left(500))
	check("talk_fits", _fits(m.sheet) == "", _fits(m.sheet))
	await _shot("aid_talk")
	var fb := _button(m.sheet, "Follow me")
	check("follow_button", fb != null and not fb.disabled, "")
	if fb != null:
		fb.pressed.emit()
		await _frames(10)
	check("follow_given", Defend.aid_word(w, g) == "follow" and Defend.aid_commander(w, g) == pc, Defend.aid_word(w, g))
	check("a_toast_says_so", m.hud.history.any(func(h): return String(h.text).begins_with("Follow me")), "%s" % [m.hud.history.map(func(h): return h.text)])
	m.sheet.close()
	await _frames(5)
	# Menu → Your band.
	m._refresh_menu()
	check("menu_says_your_band", m.menu.lead_button.visible and m.menu.lead_button.text == "Your band", m.menu.lead_button.text)
	m._open_lead()
	await _frames(10)
	t = _text_of(m.sheet)
	check("your_band_lists_them", t.to_lower().contains(("Sent from " + from_nm).to_lower()) and t.contains("Go home"), t.right(400))
	check("your_band_fits", _fits(m.sheet) == "", _fits(m.sheet))
	await _shot("aid_your_band")
	var hb := _button(m.sheet, "Go home")
	check("home_button", hb != null and not hb.disabled, "")
	if hb != null:
		hb.pressed.emit()
		await _frames(10)
	check("sent_home", not (Trip.is_trip(g) and g.alive) and Defend.aid_for(w, pc).is_empty(), "%s" % [Trip.state(g)])
	check("sheet_closes", not m.sheet.visible, "")
	var over: Array = w.events.filter(func(ev): return ev.kind == "trip_over")
	check("released", not over.is_empty() and String(over[-1].data.get("outcome", "")) == "released", "%s" % [over.map(func(ev): return ev.data)])
	# Help.
	var h := Help.text("pacts", defs)
	check("help_explains", h.contains("Follow me") and h.contains("Go home") and Help.text("bands", defs).contains("On the march"), h.right(300))
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
