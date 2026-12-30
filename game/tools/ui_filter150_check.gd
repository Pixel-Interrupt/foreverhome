extends SceneTree
## 1.5: the filter over Do's tabs, Craft's "Can't do here", and the needs' cards a line a value.
##  - filter: what is typed hides the rows that don't say it, opens the folds that hold one that does, counts
##    them, and hides headings with nothing under them; cleared, the list is as it was; the word goes from tab
##    to tab and is gone when the sheet has been closed; a word nothing says is told so;
##  - craft_cant_here: a craft made at a station you aren't beside is under "Can't do here", saying what it needs,
##    and nowhere else once you are beside it; what is short of paper is a "Can't make yet", not "Can't do now";
##  - need_cards: each need's lines add up to what it settles towards (also poor, disliked, and in danger), dyed
##    clothes say their number, the value stands at the left, green or red.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_filter150_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Sheet := preload("res://view/sheet.gd")
const NeedCards := preload("res://view/need_cards.gd")
const Palette := preload("res://view/palette.gd")
const Work := preload("res://sim/systems/work.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Comfort := preload("res://sim/systems/comfort.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const HANG := "weave_hanging"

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
	Sheet.fill_closed = false   # (closed folds drawn when wanted, as in the game)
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
		return true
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
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


## The rows in sight on the list: every button shown, folds' headers aside.
func _rows() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.has_meta("fold"))


func _words() -> Array:
	return _rows().map(func(b): return String(b.text).get_slice(" · ", 0))


func _heads() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and b.has_meta("fold")).map(func(b): return String(b.text))


func _headings() -> Array:
	return m.sheet._rows.get_children().filter(func(c): return c.has_meta("heading") and c.visible).map(func(c): return String(c.get_meta("heading")))


func _type(t: String) -> void:
	m.sheet._filter.text = t
	m.sheet._filter.text_changed.emit(t)
	await _frames(3)


func _run() -> void:
	await _filter()
	await _cant_here()
	await _quick()
	await _need_cards()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## 1.5 (filter_tabs_quick): as the game draws it (closed folds filled only when wanted), a tab opened with a word
## in the filter draws the rows that say it, and no others in its red folds; what is seen is the same as with
## every row drawn; and typing, clearing, and opening a fold work on from there.
func _quick() -> void:
	var Sheet = load("res://view/sheet.gd")
	var full := {}   # [word, tab] -> the words seen with every row drawn
	var opens := {"craft": m._open_craft, "build": m._open_build_list, "cast": m._open_magic}
	for w in ["axe", "wool", "stone house", "a"]:
		for t in opens:
			var got := []
			var rows := []
			for closed in [true, false]:
				Sheet.fill_closed = closed
				m.sheet.close()
				m._open_craft()
				m.sheet._filter_text = w
				opens[t].call()
				await _frames(4)
				got.append([_words(), _heads(), _headings()])
				rows.append(m.sheet._rows.find_children("*", "Button", true, false).size())
			full[[w, t]] = got[0][0]
			check("filter_tabs_quick: %s with \"%s\" shows the same rows" % [t, w], got[0] == got[1], "%s against %s" % [got[1], got[0]])
			if w == "axe" and t == "craft":
				check("filter_tabs_quick: and draws no others", rows[1] * 3 < rows[0], "%d buttons against %d" % [rows[1], rows[0]])
	m.sheet.close()
	m._open_craft()
	await _frames(4)
	var was := [_words(), _heads(), _headings()]
	m.sheet._filter_text = "axe"
	m._open_craft()
	await _frames(4)
	await _type("wool")
	var wool := _words()
	check("filter_tabs_quick: another word finds what the first left out", not wool.is_empty() and wool == full[["wool", "craft"]], str(wool))
	m.sheet._filter.grab_focus()
	await _frames(4)
	check("filter_tabs_quick: a tap on the filter changes nothing in sight", _words() == wool, str(_words()))
	await _type("")
	check("filter_tabs_quick: cleared, the list is as it was", [_words(), _heads(), _headings()] == was, "%s against %s" % [_heads(), was[1]])
	m.sheet._filter.release_focus()
	m.sheet.close()
	Sheet.fill_closed = true


func _filter() -> void:
	var pc = m.world.pc_entity()
	pc.ai[Knowledge.RECIPES] = pc.ai.get(Knowledge.RECIPES, []) + [HANG]
	m._open_craft()
	await _frames(8)
	var box: LineEdit = m.sheet._filter
	check("filter: over Craft's list", box != null and box.is_visible_in_tree() and box.get_global_rect().end.y <= m.sheet._scroll.get_global_rect().position.y + 1.0, str(box))
	var foot: float = m.sheet._tabbar.get_global_rect().position.y
	var was := [_words(), _heads(), _headings()]
	await _shot("1_craft")
	box.grab_focus()
	await _frames(3)
	check("filter: a tap on it changes nothing in sight", [_words(), _heads(), _headings()] == was, str(_heads()))
	await _type("hangi")
	check("filter: finds a row in a closed fold", _words() == ["Weave wall hanging"], str(_words()))
	check("filter: only its fold is up, open, counting it", _heads() == ["Can't do here (1)"] and _headings().is_empty(), "%s %s" % [_heads(), _headings()])
	await _shot("2_hanging")
	await _type("WALL hang")
	check("filter: every word typed, in any case", _words() == ["Weave wall hanging"], str(_words()))
	await _type("qzx")
	check("filter: nothing matches, and it says so", _words().is_empty() and _heads().is_empty() and m.sheet._rows.get_children().any(func(c): return c.has_meta("sift_note") and c.visible), str(_words()))
	await _type("")
	check("filter: cleared, the list is as it was", [_words(), _heads(), _headings()] == was, "%s against %s" % [_heads(), was[1]])
	await _type("hut")
	m._open_build_list()
	await _frames(8)
	check("filter: the word goes to the next tab", m.sheet._filter.text == "hut" and not _words().is_empty() and _words().all(func(t): return "hut" in String(t).to_lower()), str(_words()))
	check("filter: the tabs stay put", absf(m.sheet._tabbar.get_global_rect().position.y - foot) < 1.0, "%s against %s" % [m.sheet._tabbar.get_global_rect().position.y, foot])
	await _shot("3_build")
	m.sheet.close()
	m._open_build_list()
	await _frames(8)
	check("filter: gone once the sheet has been closed", m.sheet._filter.text == "" and _words().size() > 1, m.sheet._filter.text)
	m.sheet.close()
	m._open_magic()
	await _frames(6)
	check("filter: over Cast", m.sheet._filter != null and m.sheet._filter.is_visible_in_tree())
	m.sheet.close()
	m._open_do()
	await _frames(6)
	check("filter: over Here", m.sheet._filter != null and m.sheet._filter.is_visible_in_tree())
	m.sheet.close()
	m._open_character()
	await _frames(6)
	check("filter: not on a sheet that isn't Do's", m.sheet._filter == null and not m.sheet._pinned.visible)
	m.sheet.close()


func _cant_here() -> void:
	var w = m.world
	var pc = w.pc_entity()
	for item in ["paper", "ink_pot"]:
		Inventory.take(pc.inventory, item, 999)
	pc.ai[Knowledge.RECIPES] = m.defs.listed("processes")
	m._open_craft()
	await _frames(8)
	var heads := _heads()
	check("craft_cant_here: a group for it", heads.any(func(t): return t.begins_with("Can't do here (")), str(heads))
	check("craft_cant_here: short of paper is a Can't make yet", heads.any(func(t): return t.begins_with("Plans: Can't make yet (")) and not heads.any(func(t): return t.begins_with("Can't do now")), str(heads))
	check("craft_cant_here: Write a plan too, and no heading left bare", not "Write a plan" in _words() and not "Plans" in _headings(), "%s %s" % [_words(), _headings()])
	m.sheet._fill_closed()
	var row = m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return String(b.text).begins_with("Weave wall hanging"))
	check("craft_cant_here: once, under it", row.size() == 1 and String(row[0].get_parent().get_meta("header").text).begins_with("Can't do here"), str(row))
	check("craft_cant_here: saying what it needs", row.size() == 1 and "loom" in _all(row[0]), _all(row[0]) if not row.is_empty() else "")
	m.sheet.close()
	var at: Vector2i = pc.pos
	w.add_structure(m.defs, "loom", Vector2i(at.x + 1, at.y))
	m._open_craft()
	await _frames(8)
	m.sheet._fill_closed()
	row = m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return String(b.text).begins_with("Weave wall hanging"))
	check("craft_cant_here: beside a loom it is with the rest", row.size() == 1 and String(row[0].get_parent().get_meta("header").text).begins_with("Crafting: Can't make yet"), str(row))
	m.sheet.close()


func _all(c: Node) -> String:
	var out := String(c.text) if c is Button or c is Label else ""
	for k in c.get_children():
		out += " " + _all(k)
	return out


## What the lines of `text` come to.
func _sum(text: String) -> int:
	var t := 0
	for l in text.split("\n"):
		var v := Sheet.value_of(l)
		if not v.is_empty():
			t += int(v[0])
	return t


func _need_cards() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var others: Array = w.living_people().filter(func(e): return e.kind == "person" and e.id != pc.id)
	for turn in ["as they are", "liked and dressed", "disliked, hurt, and without a bed"]:
		if turn == "liked and dressed":
			for o in others:
				w.opinions[Vector2i(o.id, pc.id)] = 60.0
			pc.skills["smithing"] = 11.0
			for it in ["blue_wool_tunic", "red_wool_cloak"]:
				if m.defs.has("items", it):
					Inventory.add(pc.inventory, it, 1)
			w.time += 60
		elif turn != "as they are":
			for o in others:
				w.opinions[Vector2i(o.id, pc.id)] = -50.0
			pc.hp = 1
			pc.bed = null
			pc.ai["threat_until"] = w.time + 100000
			w.time += 60
		for id in ["safety", "esteem", "comfort", "purpose", "belonging"]:
			var c: Dictionary = m.defs.get_def("needs", id).change
			var parts: Array = {"safety": func(): return NeedCards.safety(w, m.defs, pc, c), "esteem": func(): return NeedCards.esteem(w, m.defs, pc, c),
					"comfort": func(): return NeedCards.comfort_parts(Comfort.parts(w, m.defs, pc, c)), "purpose": func(): return NeedCards.purpose(w, m.defs, pc, c, "x"),
					"belonging": func(): return NeedCards.belonging(w, m.defs, pc, c)}[id].call()
			var want: float = {"safety": func(): return Standing.safety(w, m.defs, pc, c).target, "esteem": func(): return Standing.esteem(w, pc, c).target,
					"comfort": func(): return Comfort.parts(w, m.defs, pc, c).target, "purpose": func(): return Purpose.target(w, m.defs, pc, c),
					"belonging": func(): return Needs.belonging_goal(w, m.defs, pc, id, c)}[id].call()
			var got := clampi(_sum("\n".join(NeedCards.lines(parts))), 0, 100)
			check("need_cards: %s, %s: the lines add up" % [id, turn], got == roundi(want), "%d against %.2f: %s" % [got, want, parts])
		if turn == "liked and dressed":
			var ec: Dictionary = m.defs.get_def("needs", "esteem").change
			var dress := NeedCards.lines(NeedCards.esteem(w, m.defs, pc, ec))
			check("need_cards: dyed clothes say their number", Array(dress).any(func(l): return l.begins_with("+") and l.ends_with(" : the clothes you wear")), str(dress))
	m._open_character()
	await _frames(8)
	var stat = null
	for c in m.sheet._rows.find_children("*", "VBoxContainer", true, false):
		if String(c.get_meta("stat", "")) == "Esteem":
			stat = c
	if stat == null:
		m._open_mood()
		await _frames(8)
		for c in m.sheet._rows.find_children("*", "VBoxContainer", true, false):
			if String(c.get_meta("stat", "")) == "Esteem":
				stat = c
	check("need_cards: Esteem has a row", stat != null)
	if stat == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		stat.gui_input.emit(ev)
	await _frames(6)
	var body: String = m.sheet._detail_body.text
	check("need_cards: settles, its lines, then the mood", body.begins_with("Settles towards ") and body.contains("\n+35 : ") and body.contains("Esteem contributes to mood"), body)
	var drawn: Array = m.sheet._detail_lines.get_children().filter(func(c): return c.has_meta("value_line"))
	check("need_cards: a line a value, in place of the paragraph", drawn.size() == Array(body.split("\n")).filter(func(l): return not Sheet.value_of(l).is_empty()).size() and drawn.size() >= 2 and not m.sheet._detail_body.visible, str(drawn.size()))
	check("need_cards: the value at the left, green or red", drawn.all(func(h): return h.get_child(0).get_global_rect().end.x <= h.get_child(1).get_global_rect().position.x and h.get_child(0).get_theme_color("font_color") == (Palette.GOOD if String(h.get_meta("value_line")).begins_with("+") else Palette.DANGER)))
	await _shot("4_esteem")
	m.sheet.describe("Plain", "Only words.")
	await _frames(3)
	check("need_cards: a card of words is as it was", m.sheet._detail_body.visible and not m.sheet._detail_lines.visible)
	m.sheet.close()
	m._open_need("belonging")
	await _frames(6)
	check("need_cards: Belonging's sheet says its lines", m.sheet._rows.find_children("*", "HBoxContainer", true, false).any(func(h): return h.has_meta("value_line")))
	await _shot("5_belonging")
	m.sheet.close()
