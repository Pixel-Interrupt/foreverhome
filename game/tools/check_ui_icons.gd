extends SceneTree
## Icon rows and compact rows (0.39, piece U; playtest: "icons that I can tap for more info
## rather than a line of text that says 'wearing a reed cloak'"; "a bit less wordy") through
## the real screen, headless: attributes, regard, mood and the standing needs as one row each
## with a bar, what someone is about as chips, the rules behind a tap; the Pack,
## Character, Talk, inspector, Trade, animal and chore-board sheets build their rows on a
## world with gear (no SCRIPT ERROR), a tap on an icon opens its description, counts, damage
## sit in the corners and warmth in flames (0.60), grades are carried, and nothing spills off the sheet.
##   godot --headless --path game --fixed-fps 60 --script res://tools/check_ui_icons.gd -- --world-dir /abs/dir

const Inventory := preload("res://sim/systems/inventory.gd")
const R := preload("res://tools/ui_rows065.gd")
const Chores := preload("res://view/chores.gd")
const Pictures := preload("res://view/pictures.gd")
const UI := preload("res://view/ui_theme.gd")

var m
var n := 0
var failed := 0
var hale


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


func _thumbs() -> Array:   # (0.62: and the rows pinned over the list: the Trade sheet's table)
	return (m.sheet._pinned.find_children("*", "Button", true, false) + m.sheet._rows.find_children("*", "Button", true, false)).filter(func(b): return b.has_meta("thing") and not b.is_queued_for_deletion() and b.is_visible_in_tree())


func _thumb(title_start: String):
	for b in _thumbs():
		if String(b.thing.get("title", "")).begins_with(title_start):
			return b
	return null


## Every label's text in the sheet, however deep.
func _text() -> String:
	var out := PackedStringArray()
	for box in [m.sheet._pinned, m.sheet._rows]:   # (0.62: the pinned rows too)
		for l in box.find_children("*", "Label", true, false):
			out.append(l.text)
		for b in box.find_children("*", "Button", true, false):
			out.append(b.text)
	return "\n".join(out)


## Pictures at the start of lines (Sheet.note with an icon): TextureRects in the sheet.
func _pictures() -> int:
	return (m.sheet._pinned.find_children("*", "TextureRect", true, false) + m.sheet._rows.find_children("*", "TextureRect", true, false)).size()   # (1.3: Talk's portrait is in the pinned header)


## Every icon inside the sheet's panel, at least thumb-sized (44 dp, design 3).
func _layout_ok() -> String:
	var p: Rect2 = m.sheet._panel.get_global_rect()
	for b in _thumbs():
		var r: Rect2 = b.get_global_rect()
		if r.end.x > p.end.x + 0.5 or r.position.x < p.position.x - 0.5:
			return "'%s' at %s outside the panel %s" % [b.thing.title, r, p]
		if r.size.x < 44.0 or r.size.y < 44.0:
			return "'%s' is only %s" % [b.thing.title, r.size]
	return ""


func _gear(e, items: Array) -> void:
	for it in items:
		Inventory.add(e.inventory, it[0], it[1], 0.0, it[2])
		m.world.ledger_change(it[0], it[1])


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	var pc = w.pc_entity()
	match n:
		3:
			for id in w.entity_ids():   # no offers over the sheets
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time
			pc.inventory.clear()
			_gear(pc, [["spear", 1, 1], ["sling", 1, 0], ["peasant_clothes", 1, 0], ["wool_cloak", 1, 0], ["reed_cape", 2, 0], ["roots", 3, 0]])
			m._pack_tab = "pack"
			m._open_pack()
			R.open_fold(m.sheet, "Equipped")   # 0.65 (phase 2): what's in hand and worn is the Equipped fold's rows, each its gear tile
		5:
			var text := _text()
			check("the pack shows what's in hand and worn as icons", _thumbs().size() >= 4, "%d icons" % _thumbs().size())
			check("the Equipped fold says warmth worn, and no Spare group (0.60.1)", "Equipped (" in text and "warmth +" in text and not "SPARE" in text and not "\nSpare\n" in text, text)
			check("the sentences are gone", not "Wearing:" in text and not "In hand: " in text, text)
			var spear = _thumb("Good spear")
			check("the good spear is in hand, its damage in the corner and good (a green glow)", spear != null and String(spear.thing.badge) == "d8+1" and int(spear.thing.q) == 1,
					str(spear.thing) if spear != null else "none")
			var sling = _thumb("Sling")
			check("the sling shows its damage", sling != null and String(sling.thing.badge) == "d4", str(sling.thing) if sling != null else "none")
			var cloak = _thumb("Wool cloak")
			check("the wool cloak is worn, its warmth in flames, one per three (0.60: not +10 in the corner)", cloak != null and String(cloak.thing.badge) == "" and int(cloak.marks().flames) == preload("res://view/gear_marks.gd").flames_for(float(cloak.thing.warmth)), str(cloak.thing) if cloak != null else "none")
			var spare = _thumb("Reed cape")
			check("two reed capes, only carried, are in Carried, not Equipped (0.60.1: no Spare group)", spare != null and R.fold_of(m.sheet, spare) == "" and _text().contains("Reed cape ×2"), str(spare.thing) if spare != null else "none")
			check("every icon has a picture", _thumbs().all(func(b): return b.thing.get("tex") != null), str(_thumbs().map(func(b): return b.thing.title)))
			check("the icons fit the sheet", _layout_ok() == "", _layout_ok())
			check("a tap shows the spear's description", spear != null and _tap(spear, "Good spear"))
		7:
			check("the description says what it does", "d8+1" in m.sheet._detail_body.text and "kg each" in m.sheet._detail_body.text, m.sheet._detail_body.text)
			m._open_character()
		9:
			var text := _text()
			check("the Character sheet shows worn and in hand as icons", _thumb("Good spear") != null and _thumb("Wool cloak") != null, str(_thumbs().map(func(b): return b.thing.title)))
			check("no 'Wearing' sentence on the Character sheet", not "Wearing " in text, text)
			check("the Character sheet's icons fit", _layout_ok() == "", _layout_ok())
			# 0.39, second pass: attributes, HP and the load are one row each, the rules behind a tap.
			var rows := _metas("stat")
			check("each attribute is one row with a bar (0.65: HP the fight strip's bar)", "Strength" in rows and "Dexterity" in rows and "Willpower" in rows and ("HP" in rows or "HP" in _metas("bar_row")) and "Carrying" in rows, str(rows))
			check("the rules paragraph is behind a tap", not "Attributes grow with use" in text and "How attributes grow" in text, text)
			check("who you are is chips", _metas("chip").any(func(t): return t.begins_with("Mood ")), str(_metas("chip")))
			check("a tap on Strength explains it", _tap_meta("stat", "Strength") and "carry" in m.sheet._detail_body.text, m.sheet._detail_body.text)
			check("a tap on the rules line shows them", _tap_more("How attributes grow") and "Attributes grow with use" in m.sheet._detail_body.text, m.sheet._detail_body.text)
			hale = _person("Hale")
			check("the cast is here", hale != null)
			pc.pos = hale.pos + Vector2i(1, 0) if w.map.walkable(hale.pos + Vector2i(1, 0)) else hale.pos + Vector2i(-1, 0)
			hale.action = null
			m._open_talk(hale, "about")   # (1.3, talk_sheet_redo: what they hold and wear is on the About tab)
		11:
			var text := _text()
			var club = _thumb("Club")
			check("the Talk sheet shows what they hold", club != null and String(club.thing.badge) == "d6", str(_thumbs().map(func(b): return b.thing.title)))
			check("and what they wear", _thumbs().any(func(b): return "Worn" in String(b.thing.body)), str(_thumbs().map(func(b): return b.thing.title)))
			check("no 'Wearing' sentence on the Talk sheet", not "Wearing " in text, text)
			check("their picture starts the sheet", _pictures() >= 1, "%d pictures" % _pictures())
			check("the Talk sheet's icons fit", _layout_ok() == "", _layout_ok())
			check("a tap on their club describes it", club != null and _tap(club, "Club"))
			check("regard is a row, not a sentence", "Regard" in _metas("stat") and not "Regard for you:" in text, text)
			check("what they're about is chips", not _metas("chip").is_empty(), text)
			var first_chip: String = _metas("chip")[0] if not _metas("chip").is_empty() else ""
			check("a tap on a chip says it in full", first_chip != "" and _tap_meta("chip", first_chip) and m.sheet._detail_title.text == "Hale", m.sheet._detail_title.text)
		13:
			m._open_mood()
			check("the Mood sheet is a row and chips", "Mood" in _metas("stat") and _metas("chip").any(func(t): return t.begins_with("Start ")), "%s %s" % [_metas("stat"), _metas("chip")])
			check("the standing needs are rows", _metas("stat").size() >= 3, str(_metas("stat")))
			m._open_inspect(hale.pos)
		15:
			check("the inspector shows who is there with their picture and gear", _pictures() >= 1 and _thumb("Club") != null, "%d pictures, %s" % [_pictures(), _thumbs().map(func(b): return b.thing.title)])
			var ground := _ground_tile(pc.pos)
			check("a tile whose ground gives something is near", ground.x >= 0)
			m._open_inspect(ground)
		17:
			var text := _text()
			check("what the ground gives is icons, under how it stands", not _thumbs().is_empty() and ("NOW" in text or "NOT IN SEASON" in text or "PICKED CLEAN" in text), text)
			check("each says its gathering when tapped", _thumbs().all(func(b): return ":" in String(b.thing.body)))
			m._trade = {"of": hale.id, "give": {"roots": 2}, "take": {}}
			m._open_trade(hale)
		19:
			var text := _text()
			var r = _thumb("Roots")
			check("the trade table shows what's on it, counted", "YOU GIVE" in text and r != null and String(r.thing.badge) == "×2", text)
			m._trade = {}
			var kid := -1
			for id in w.entity_ids():
				var e = w.entities[id]
				if e.kind == "animal" and e.alive:
					kid = id
					break
			check("an animal is on the map", kid >= 0)
			if kid >= 0:
				m._tapped_who(w.entities[kid])
		21:
			check("an animal's sheet starts with its picture", _pictures() >= 1, "%d pictures" % _pictures())
			var rows := Chores.rows(w, m.defs, "brackenford")
			var pictured := rows.filter(func(r): return r.size() > 3 and String(r[3]) != "")   # (0.43: a row may carry a chore and no picture)
			check("the chore board names a picture for its animal rows", pictured.any(func(r): return String(r[3]).begins_with("animal:")), str(rows))
			check("every named picture exists", pictured.all(func(r): return Pictures.of(m.defs, String(r[3])) != null), str(pictured.map(func(r): return r[3])))
			m._open_chores("brackenford")
		23:
			check("the chore board's rows start with pictures", _pictures() >= 2, "%d pictures" % _pictures())
			# Performance: a picture is made once and kept.
			check("figures are cached", Pictures.figure(w, m.defs, hale) == Pictures.figure(w, m.defs, hale))
			check("item icons are cached", UI.icon(m.defs, "spear") == UI.icon(m.defs, "spear"))
			check("glyphs are cached", Pictures.of(m.defs, "spell:keep") == Pictures.of(m.defs, "spell:keep"))
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


## The titles of the compact rows ("stat") or chips ("chip") on the sheet.
func _metas(kind: String) -> Array:
	return (m.sheet._pinned.find_children("*", "Control", true, false) + m.sheet._rows.find_children("*", "Control", true, false)).filter(func(c): return c.has_meta(kind) and not c.is_queued_for_deletion() and not c.get_parent().is_queued_for_deletion() and not c.get_parent().get_parent().is_queued_for_deletion()).map(func(c): return String(c.get_meta(kind)))


## A finger down and up on a control (Sheet._tap_to): true when the card opens.
func _press_on(c: Control) -> bool:
	m.sheet._detail.visible = false
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)
	return m.sheet._detail.visible


func _tap_meta(kind: String, title: String) -> bool:
	for c in m.sheet._pinned.find_children("*", "Control", true, false) + m.sheet._rows.find_children("*", "Control", true, false):
		if c.has_meta(kind) and String(c.get_meta(kind)) == title:
			return _press_on(c)
	return false


func _tap_more(start: String) -> bool:
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if l.text.begins_with(start):
			return _press_on(l)
	return false


## Taps an icon; true when the card at the top of the sheet shows its title.
func _tap(b, title: String) -> bool:
	m.sheet._detail.visible = false
	b.pressed.emit()
	return m.sheet._detail.visible and m.sheet._detail_title.text.begins_with(title)


## A tile within 12 of `from` whose terrain some gathering works.
func _ground_tile(from: Vector2i) -> Vector2i:
	var tags := {}
	for pid in m.defs.listed("processes"):
		var d: Dictionary = m.defs.get_def("processes", pid)
		if d.kind == "gather" and d.get("requires", {}).has("terrain_tag"):
			tags[String(d.requires.terrain_tag)] = true
	for r in 12:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t: Vector2i = from + Vector2i(dx, dy)
				if not m.world.map.in_bounds(t) or m.world.structure_at(t) != null or m.map_view.entity_at(t) != null:
					continue
				for tag in m.defs.get_def("terrain", m.world.map.terrain_at(t)).get("tags", []):
					if tags.has(String(tag)):
						return t
	return Vector2i(-1, -1)
