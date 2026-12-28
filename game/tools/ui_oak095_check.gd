extends SceneTree
## 0.95 on the real screen, headless: Oaksinging's songs are rows under Do → Cast for one who knows
## it (no magic needed): "Sing the stump green" beside a stump, each sung work with its rest as a red
## chip; what can't be sung now waits in the red fold at the foot; none of them is under Here or
## Craft. Without the skill the Cast tab is greyed (1.3) and no song is anywhere. A song pressed runs like work.
## The Oaksung longbow, its song learned, is a row at Oaksinging 4 (its rest a red chip) while the
## Oaksung Glaive waits in the fold; each has its own icon, and on a figure the glaive is drawn as a
## pole with a curved blade standing above the head, the longbow in the glaive's colours.
## 0.95 (the designer, 2026-12-20): a sung work is sung beside a living tree, no poles: its recipe
## says "beside a living tree", its held card that the tree becomes a sapling to tend, and away from
## any tree it waits in the red fold saying it needs one.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_oak095_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const R := preload("res://tools/ui_rows065.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Clock := preload("res://sim/core/clock.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const GearArt := preload("res://view/gear_art.gd")
const UI := preload("res://view/ui_theme.gd")

var m
var n := 0
var failed := 0
var held_at := -1   # the frame the spear's row was held down (its card read LONG frames on)
var held = null
const LONG := 40


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	if held_at > 0:
		return _after_hold() if n == held_at + LONG else false
	if n != 5:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	w.time = 2 * Clock.DAY + 9 * Clock.HOUR
	pc.skills.erase("magic")
	pc.spells.clear()
	pc.skills.erase(Oaksong.SKILL)
	var p := _stump(w, pc.pos)
	pc.pos = p
	m._open_do()
	# 1.3 (do_tab_icons): the tab keeps its slot, greyed, and a tap says why
	check("without Oaksinging the Cast tab is greyed", _button("Cast") != null and _button("Cast").has_meta("tab_greyed"), _sheet_text().substr(0, 300))
	check("nor any song in Do", not "Sing" in _sheet_text(), _sheet_text().substr(0, 300))
	m.sheet.close()
	pc.skills[Oaksong.SKILL] = 2.0
	for k in pc.needs:
		pc.needs[k] = 100.0
	m._open_magic()
	var t := _sheet_text()
	check("knowing Oaksinging, the Cast tab shows", _button("Cast") != null and not _button("Cast").has_meta("tab_greyed"), t.substr(0, 300))
	check("under an Oaksinging heading", "Oaksinging" in t, t.substr(0, 500))
	check("with no 'no spells learned' card for one without magic", not "No spells learned yet" in t, t.substr(0, 300))
	var st = _button("Sing the stump green")
	check("the stump song is a row, its rest a red chip, with an icon", st != null and not st.disabled and R.chips(st).any(func(c): return c[1] == "−10" and c[2] == "bad") and _has_icon(st), "%s" % [R.chips(st) if st != null else null])
	var sp = _button("Sing ironwood spear")
	check("an ironwood spear at level 2, its rest −15", sp != null and not sp.disabled and R.chips(sp).any(func(c): return c[1] == "−15" and c[2] == "bad"), "%s" % [R.chips(sp) if sp != null else _sheet_text().substr(0, 600)])
	var gs = _button("Sing Oaksung Glaive")
	check("the glaive waits in the red fold (Oaksinging 6)", gs == null or gs.disabled, "%s" % [gs])
	check("a red fold holds what can't be sung", _has_fold("Can't"), t.substr(0, 600))
	m.sheet.close()
	pc.skills[Oaksong.SKILL] = 4.0
	pc.inventory.append({"item": "hide", "qty": 1, "spoil": 0.0})
	Knowledge.learn(w, defs, pc, "process:sing_oaksung_longbow", "taught")
	Knowledge.learn(w, defs, pc, "process:sing_oaksung_glaive", "taught")
	m._open_magic()
	var lb = _button("Sing Oaksung longbow")
	check("the Oaksung longbow at level 4, its rest −20, with an icon", lb != null and not lb.disabled and R.chips(lb).any(func(c): return c[1] == "−20" and c[2] == "bad") and _has_icon(lb), "%s" % [R.chips(lb) if lb != null else _sheet_text().substr(0, 800)])
	gs = _button("Sing Oaksung Glaive")
	check("the glaive, known, still waits in the red fold (Oaksinging 6)", gs != null and gs.disabled, "%s" % [gs if gs != null else _sheet_text().substr(0, 800)])
	m.sheet.close()
	pc.skills[Oaksong.SKILL] = 2.0
	_looks(defs)
	m._open_craft()
	check("no song under Craft", not "Sing " in _sheet_text(), _sheet_text().substr(0, 600))
	m.sheet.close()
	m._open_do()
	check("nor under Here", not "Sing the stump" in _sheet_text(), _sheet_text().substr(0, 600))
	m.sheet.close()
	m._open_magic()
	st = _button("Sing the stump green")
	if st != null:
		st.pressed.emit()
	check("pressed, the song begins like work", pc.action != null and String(pc.action.get("process", "")) == Oaksong.STUMP, "%s" % [pc.action])
	# 0.95: the sung works beside a living tree, no poles
	m.sheet.close()
	pc.action = null
	var rl: String = m._recipe_line(defs.get_def("processes", "sing_ironwood_spear"))
	check("the spear's recipe: beside a living tree, no poles", rl.contains("beside a living tree") and not rl.contains("pole"), rl)
	var bl: String = m._recipe_line(defs.get_def("processes", "sing_oaksung_longbow"))
	check("the longbow's recipe: a hide, beside a living tree", bl.contains("hide") and bl.contains("beside a living tree") and not bl.contains("pole"), bl)
	m._open_magic()
	held = _button("Sing ironwood spear")
	check("beside a living tree, empty-handed, the spear can be sung", held != null and not held.disabled, "%s" % [held])
	if held == null:
		return _finish()
	held.toggle_mode = true
	held.set_pressed_no_signal(true)
	held.button_down.emit()
	held_at = n
	return false


## The spear row's held card; then, away from every tree, the row in the red fold saying why.
func _after_hold() -> bool:
	var body := String(m.sheet._detail_body.text) if m.sheet._detail.visible else ""
	if is_instance_valid(held):
		held.set_pressed_no_signal(false)
		held.toggle_mode = false
		held.set_meta("long_fired", false)
	check("held, the card says the tree becomes a sapling to tend", body.contains("sapling to tend") and body.contains("beside a living tree"), body.substr(0, 400))
	m.sheet.close()
	var w = m.world
	var pc = w.pc_entity()
	pc.pos = _treeless(w, pc.pos)
	m._open_magic()
	var sp = _button("Sing ironwood spear")
	check("with no tree beside, the spear waits in the red fold", sp != null and sp.disabled and _has_fold("Can't"), "%s" % [sp])
	R.open_fold(m.sheet, "Can't")
	check("saying it needs a living tree", _sheet_text().contains("living tree"), _sheet_text().substr(0, 800))
	return _finish()


func _finish() -> bool:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
	return true


func _treeless(w, from: Vector2i) -> Vector2i:
	for r in range(0, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := from + Vector2i(dx, dy)
				if w.map.in_bounds(q) and w.map.walkable(q) and w.structure_at(q) == null and Oaksong.tree_beside(w, m.defs, q) == null:
					return q
	return from


## The glaive's and the Oaksung longbow's icons and looks.
func _looks(defs) -> void:
	for it in ["oaksung_glaive", "oaksung_longbow"]:
		var tex = UI.icon(defs, it)
		check("%s has its own icon" % it, tex != null and String(defs.get_def("items", it).icon) == "FH_" + it and ResourceLoader.exists("res://art/icons/FH_%s.png" % it), "%s" % [tex])
	var g := GearArt.look_of(defs, "oaksung_glaive")
	check("the glaive's look is a glaive", String(g.get("shape", "")) == "glaive", "%s" % [g])
	var on := Image.create(GearArt.W, GearArt.H, false, Image.FORMAT_RGBA8)
	GearArt._lay(on, Image.create(GearArt.W, GearArt.H, false, Image.FORMAT_RGBA8), g)
	var above := 0
	var shaft := 0
	for y in GearArt.H:
		for x in GearArt.W:
			if on.get_pixel(x, y).a > 0.5:
				if y < GearArt.RISE:
					above += 1
				else:
					shaft += 1
	check("drawn as a pole with a blade above the head", above >= 4 and shaft >= 12, "%d above, %d below" % [above, shaft])
	var b := GearArt.look_of(defs, "oaksung_longbow")
	check("the Oaksung longbow is the longbow's shape in the glaive's colour", String(b.get("shape", "")) == "longbow" and b.colour != null and g.colour != null and (b.colour as Color).is_equal_approx(g.colour), "%s / %s" % [b, g])


func _stump(w, from: Vector2i) -> Vector2i:
	for r in range(1, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := from + Vector2i(dx, dy)
				if w.map.in_bounds(q) and w.map.has_tag(q, "forest") and w.map.walkable(q) and w.structure_at(q) == null and not w.built_over(q) and not Oaksong.tree_beside(w, m.defs, q) in [null, q]:   # (0.95: a living tree beside it too, for the sung works)
					if not w.depleted.has("fell_timber"):
						w.depleted["fell_timber"] = {}
					w.depleted["fell_timber"][q] = w.time + 30 * Clock.DAY
					return q
	return from


func _has_fold(prefix: String) -> bool:
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and bool(nd.get_meta("fold_cant", false)) and String(nd.text).contains(prefix):
			return true
		for c in nd.get_children():
			stack.append(c)
	return false


func _has_icon(b) -> bool:
	var stack: Array = [b]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is TextureRect and nd.texture != null:
			return true
		for c in nd.get_children():
			stack.append(c)
	return false


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return "\n".join(out)


func _button(prefix: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and String(nd.text).begins_with(prefix) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null
