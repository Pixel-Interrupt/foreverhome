extends SceneTree
## The history screens (M6) through the real screen, headless: the obituaries' empty state,
## then a death and its obituary with a life story, the player character's story from the
## menu, the homestead's history, and "Their story" from the talk sheet.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_history_check.gd -- --world-dir /abs/dir

const Needs := preload("res://sim/systems/needs.gd")

var m
var n := 0
var failed := 0
var hale
var lately_before := 0



## 0.97: the start village is joined like anywhere else (it was founded before): the words its
## event is told in, in the story and the history.
func _start() -> String:
	return "taken in at %s" % _home_name()


## 0.51: the first place's name in this world (it is named at founding).
func _home_name() -> String:
	var n := String(m.world.entities[m.world.homestead].name)
	return ("the" + n.substr(3)) if n.begins_with("The ") else n

func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _person(name: String):
	for id in m.world.entity_ids():
		var e = m.world.entities[id]
		if e.kind == "person" and e.name == name:
			return e
	return null


## Every visible label's and button's text in the sheet, in order (0.82: folds and headings
## nest their words, so the whole tree is read).
func _sheet_text() -> String:
	var out := PackedStringArray()
	_texts(m.sheet._rows, out)
	return "\n".join(out)


func _texts(nd: Node, out: PackedStringArray) -> void:
	for c in nd.get_children():
		if (c is Label or c is Button) and c.is_visible_in_tree():
			out.append(c.text)
		_texts(c, out)


func _press(text_start: String) -> bool:
	for c in m.sheet._rows.find_children("*", "Button", true, false):
		if c.is_visible_in_tree() and c.text.begins_with(text_start) and not c.disabled:
			c.pressed.emit()
			return true
	return false


## Nothing clipped: the sheet's panel sits inside the viewport, and every label wraps
## (no label wider than the panel).
func _layout_ok() -> String:
	var view: Vector2 = m.sheet.get_viewport_rect().size
	var p: Control = m.sheet._panel
	var r: Rect2 = p.get_global_rect()
	if r.position.y < 0.0 or r.end.y > view.y + 0.5 or r.end.x > view.x + 0.5:
		return "panel %s outside the %s viewport" % [r, view]
	for c in m.sheet._rows.get_children():
		if c is Label and (c.autowrap_mode == TextServer.AUTOWRAP_OFF or c.size.x > p.size.x):
			return "label '%s' doesn't wrap or overflows (%s > %s)" % [c.text.substr(0, 30), c.size.x, p.size.x]
		if c is Button and c.custom_minimum_size.y < 44.0:
			return "button '%s' is only %s px tall" % [c.text, c.custom_minimum_size.y]
	return ""


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	var pc = w.pc_entity()
	match n:
		3:
			hale = _person("Hale")
			check("the cast is here", hale != null)
			m._open_menu()
			check("the story button names the player character", m.menu.story_button.text == "%s's story" % pc.name, m.menu.story_button.text)
			m.menu.obituaries_pressed.emit()
			check("Obituaries opens the sheet over the menu", m.sheet.visible and m.menu.visible and m.sheet.get_index() > m.menu.get_index())
			check("the empty state is gentle", "No one has died" in _sheet_text(), _sheet_text())
			m.sheet.close()
			# A life worth telling, then a death from thirst.
			w.record("learned", [hale.id, pc.id], {"skill": "cooking"}, true)
			w.record("made", [hale.id], {"process": "forage_berries", "made": {"berries": 7}})
			w.record("built", [hale.id], {"structure": 0, "type": "drying_rack"}, true)
			w.record("kept_word", [hale.id, pc.id], {"kind": "help"})
			w.record("break_started", [hale.id], {"why": "cold and hungry", "need": "warmth", "hours": 4})
			w.record("break_ended", [hale.id], {"hours": 4.5})
			hale.needs["water"] = 0.0
			Needs.die(w, m.defs, hale)
			check("dying writes an obituary and the history", w.obituaries.size() == 1 and w.homestead_history[-1].kind == "died")
			m.menu.obituaries_pressed.emit()
		5:
			var text := _sheet_text()
			check("the obituary names the dead", m.sheet._title.text == "Obituaries" and "Hale" in text, text)
			check("the obituary's button gives the cause (0.82: the story on a tap)", "thirst" in text and not "learned cooking" in text, text)
			check("a tap opens the obituary", _press("Hale"))
		6:
			var text := _sheet_text()
			check("the obituary gives the lifespan", "years" in text, text)
			check("the life story tells of their deeds", "learned cooking from Wren" in text and "built a drying rack" in text and "7 berries" in text, text)
			check("the life story tells of their ties and trials", "friend" in text and "kept their word" in text and "broke down once" in text, text)
			check("the life story ends with the death", "Hale died of thirst" in text and "aged" in text, text)
			check("the obituary fits the screen", _layout_ok() == "", _layout_ok())
			m.sheet.close()
			m.menu.story_pressed.emit()
		7:
			var text := _sheet_text()
			check("the player character's story opens", m.sheet._title.text == "%s's story" % pc.name, m.sheet._title.text)
			check("it starts with the arrival", "came to a strange land" in text and _start() in text, text)   # (0.97: the start village is joined, not founded)
			lately_before = text.count(_start())
			check("it lists recent events, folded (0.82)", "Lately" in text and _press("Lately"), text)
		8:
			var text := _sheet_text()
			check("Lately opens to the recent events", text.count(_start()) > lately_before, text)
			check("the story fits the screen", _layout_ok() == "", _layout_ok())
			m.sheet.close()
			m.menu.history_pressed.emit()
		9:
			var text := _sheet_text()
			check("the history opens", m.sheet._title.text.begins_with("History"), m.sheet._title.text)
			check("it is newest first", text.find("Hale died of thirst") >= 0 and text.find("Hale died of thirst") < text.find(_start()), text)
			check("it keeps only the main points (0.82: no lessons, no buildings)", not "learned cooking" in text and not "drying rack" in text, text)
			check("the history fits the screen", _layout_ok() == "", _layout_ok())
			m.sheet.close()
			m.menu.closed.emit()
			m._open_talk(hale, "about")   # (1.3, talk_sheet_redo: Their story is on the About tab)
			check("the talk sheet offers their story", _press("Their story"), _sheet_text())
		11:
			var text := _sheet_text()
			check("Their story opens the person's story", m.sheet._title.text == "Hale's story" and "Hale died of thirst" in text, m.sheet._title.text)
			check("it fits the screen", _layout_ok() == "", _layout_ok())
			m.sheet.close()
			m._open_talk(_person("Tamsin"), "about")
			check("the living get a story too", _press("Their story"))
		13:
			var text := _sheet_text()
			check("a living person's story says they are still here", "Tamsin is still here" in text, text)
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false
