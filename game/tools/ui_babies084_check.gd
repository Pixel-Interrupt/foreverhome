extends SceneTree
## 0.84 children at home on the real screen (411 x 888; view/birth_card.gd, sim/systems/children.gd):
##   1. A child born to the player: the card comes up by itself, modal (a tap outside leaves it up),
##      its name line filled with the name they were given; Suggest another beside it, half the row.
##   2. Suggest another gives another name; typing one relabels "Name them <name>"; it names them.
##   3. A child born at home to others: a toast, no card.
##   4. A tap on a child opens their sheet (stage, age, parents), no asking rows.
## Nothing visible runs past the right edge. Screenshots to --shots.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_babies084_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Children := preload("res://sim/systems/children.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")

const PHONE_W := 411.0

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
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and b.is_visible_in_tree():
			return b
	return null


func _edit() -> LineEdit:
	var got: Array = m.sheet.find_children("*", "LineEdit", true, false).filter(func(c): return c.is_visible_in_tree())
	return got[0] if not got.is_empty() else null


## Every chip's words on the open sheet (Rows.chip's meta).
func _chips() -> Array:
	return m.sheet.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("chip") and h.is_visible_in_tree()).map(func(h): return String(h.get_meta("chip")))


func _child_care(texts: Array) -> String:
	for t in texts:
		if String(t).begins_with("Safe from harm"):
			return t
	return "(none)"


func _title() -> String:
	return m.sheet._title.text if m.sheet.visible else "(closed)"


func _over(top: Node) -> String:
	for c in top.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not (c is ScrollBar) and c.get_global_rect().end.x > PHONE_W + 1.0:
			return "%s '%s' ends at %.0f" % [c.get_class(), String(c.get("text")) if c.get("text") != null else "", c.get_global_rect().end.x]
	return ""


func _run() -> void:
	var w = m.world
	var defs = m.defs
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(3)
	if m.season_card.visible:
		m.season_card.hide()
	if m.sheet.visible:
		m.sheet.close()
	var pc = w.pc_entity()
	var home: String = Places.home_id(w, pc)
	var others: Array = Places.members(w, home).filter(func(o): return o.id != pc.id)
	if others.size() < 2:
		check("two others at home", false, str(others.size()))
		_end()
		return
	var mate = others[0]
	pc.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	mate.born = pc.born
	if Fellowship.partner_of(w, pc) == null:
		Social.form(w, "partner", pc.id, mate.id, {}, true)
	# --- 1. the player's child: the card ---
	var kid = Children.bear(w, defs, pc, mate, home)
	check("1: a child is born at home", kid != null and Children.is_child(kid))
	if kid == null:
		_end()
		return
	m.map_view.refresh()
	m._refresh_hud()
	await _frames(8)
	check("1: the card comes up by itself", _title() == "A child is born", _title())
	var edit := _edit()
	check("1: a name line, filled with their name", edit != null and edit.text == String(kid.name), str(edit.text if edit != null else null))
	check("1: nothing runs past the right edge", _over(m.sheet) == "", _over(m.sheet))
	var sa = _button("Suggest another")
	check("1: Suggest another beside the name, half the row or less", sa != null and edit != null and sa.get_parent() == edit.get_parent() and sa.size.x <= PHONE_W / 2.0, str(sa.size.x if sa != null else -1))
	var texts: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return String(l.text))
	check("1: few words", not texts.any(func(t): return t.length() > 60), "%s" % [texts])
	await _shot("birth_card")
	m.sheet._dim_tapped()
	await _frames(3)
	check("1: modal: a tap outside leaves it up", _title() == "A child is born", _title())
	# --- 2. suggest, type, name ---
	var first := edit.text
	if sa != null:
		sa.pressed.emit()
		await _frames(3)
	check("2: another name", edit.text != first and edit.text != "", "%s -> %s" % [first, edit.text])
	check("2: Name them <the suggestion>", m.sheet.close_button.text == "Name them " + edit.text, edit.text)
	# 1.7 (baby_one_button; the designer: "We only need one button ... Remove 'keep sigra'")
	check("2: one button names them, at the foot, and there's no Keep", m.sheet.close_button.text == "Name them " + edit.text and _button("Keep ") == null, m.sheet.close_button.text)
	edit.text = ""
	edit.text_changed.emit("")
	check("2: with nothing typed it's the name they were given", m.sheet.close_button.text == "Name them " + String(kid.name), m.sheet.close_button.text)
	edit.text = "  wenna  "
	edit.text_changed.emit(edit.text)
	await _frames(2)
	var nb = m.sheet.close_button if m.sheet.close_button.text == "Name them Wenna" else null
	check("2: typing relabels it, tidied", nb != null)
	if nb != null:
		nb.pressed.emit()
		await _frames(4)
	check("2: named", String(kid.name) == "Wenna" and not pc.ai.has("newborn"), String(kid.name))
	check("2: the card closed", not m.sheet.visible, _title())
	m._refresh_hud()
	await _frames(5)
	check("2: it doesn't come back up", not m.sheet.visible, _title())
	# --- 3. someone else's child at home: a toast ---
	var b = others[1]
	var k2 = Children.bear(w, defs, mate, b, home)
	m._announce_events()
	m._refresh_hud()
	await _frames(6)
	check("3: no card for someone else's child", not m.sheet.visible and not pc.ai.has("newborn"), _title())
	var up: Array = m.hud.toasts_up()
	check("3: a toast says so", k2 != null and up.any(func(t): return String(k2.name) in str(t) and "born" in str(t)), "%s" % [up])
	# --- 4. a child's sheet ---
	m._tapped_who(kid)
	await _frames(4)
	check("4: a tap on a child opens their sheet", _title() == "Wenna", _title())
	texts = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return String(l.text))
	check("4: their stage and age", texts.any(func(t): return t.begins_with("Baby · 0")), "%s" % [texts])
	# (playtest: "make sure when you tap a baby or child it's obvious to the player they're immortal
	# and require no upkeep other than a bed until they're 18")
	var chips := _chips()
	var come := int(defs.config.chronicle.come_of_age_years)
	check("4: chips: their bed, safe to %d, the years left" % come, (chips.has("Bed") or chips.has("No bed")) and chips.has("Safe to %d" % come) and chips.any(func(c): return c.ends_with("yrs") or c.ends_with("yr")), "%s" % [chips])
	var care := texts.find(_child_care(texts))
	check("4: near the top, safe from harm and needing only a bed", care >= 0 and care <= 6 and texts[care].begins_with("Safe from harm until %d · needs only a bed" % come), "%s" % [texts])
	var bed_ok: bool = (kid.bed != null) == chips.has("Bed")
	check("4: the bed chip says whether they have one", bed_ok, "%s bed %s" % [chips, kid.bed])
	check("4: no asking rows", _button("Ask") == null and _button("Chat") == null and _button("Trade") == null)
	check("4: nothing runs past the right edge", _over(m.sheet) == "", _over(m.sheet))
	await _shot("child_sheet")
	m.sheet.close()

	# --- 5. on the map: drawn small, at home (playtest: "babies stay in homes") ---
	Sim.run(w, defs, 180)
	m.map_view.refresh()
	await _frames(6)
	var spr = m.map_view._people.get(kid.id)
	check("5: the baby is drawn, small", spr != null and spr.visible and spr.scale.x < 0.6, "%s" % [[spr.visible, spr.scale] if spr != null else null])
	check("5: at their bed at home", kid.bed != null and kid.pos == kid.bed and w.dwelling_at(kid.pos) != null, "%s bed %s" % [kid.pos, kid.bed])
	if spr != null and kid.pos != null:
		var want := (Vector2(kid.pos) + Vector2(0.5, 0.5)) * float(m.map_view.T)
		check("5: drawn where they lie", spr.position.distance_to(want) < 2.0, "%s against %s" % [spr.position, want])
	m._open_inspect(kid.pos)   # the long press: the inspector, or Who? where several stand together
	await _frames(4)
	check("5: the inspector or Who? shows they are safe to %d" % come, _chips().has("Safe to %d" % come), "%s %s" % [_title(), _chips()])
	await _shot("baby_inspected")
	m.sheet.close()
	await _shot("baby_on_map")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
