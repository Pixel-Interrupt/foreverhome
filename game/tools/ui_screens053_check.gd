extends SceneTree
## 0.53 (playtest: "trim the News sheet to only show stuff I haven't seen before; at the moment
## most of the time it's just a big page of stuff I already know"), on the real screen,
## headless: the News sheet shows only what someone told you since you last looked, not what
## you saw yourself or what was said aloud as you heard it; everything heard is a row away.
## And (playtest: "when I click on the Brackenford well I can't learn how to make wells") a
## building whose plan you lack offers Study on its own sheet, or says why not yet.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_screens053_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const News := preload("res://sim/systems/news.gd")

var m
var n := 0
var failed := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _who(w, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _ill(w, e) -> Dictionary:
	return {"k": "fell_ill", "p": "", "t": w.time, "a": e.id, "nm": e.name, "s": "fever"}


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	match n:
		5:
			var pc = w.pc_entity()
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			pc.ai["news"] = []
			pc.ai["news_read_at"] = w.time - 60
			var orrin = _who(w, "Orrin")
			var tamsin = _who(w, "Tamsin")
			var bree = _who(w, "Bree")
			var hale = _who(w, "Hale")
			News.learn(w, pc, _ill(w, tamsin), -1)          # seen with your own eyes
			News.learn(w, pc, _ill(w, bree), orrin.id)      # told by Orrin
			News.learn(w, pc, _ill(w, hale), orrin.id)      # told, and said aloud as it was heard
			for it in pc.ai.news:
				if int(it.a) == hale.id:
					it["said"] = 1
			m._open_news("news")
			var t := _sheet_text()
			check("what you were told is there", m.sheet.visible and "Bree" in t, t.substr(0, 400))
			check("what you saw yourself isn't", not "Tamsin" in t, t.substr(0, 400))
			check("what was said aloud isn't", not "Hale" in t, t.substr(0, 400))
			check("there's a row to everything heard", "Everything you've heard (3)" in t, t.substr(0, 400))
			check("it is a nav row", _nav_row("Everything you've heard"), "not styled as nav")
			m.sheet.close()
		8:
			m._open_news("all")
			var t := _sheet_text()
			check("everything lists all three", "Tamsin" in t and "Bree" in t and "Hale" in t and "Only what's new" in t, t.substr(0, 400))
			m.sheet.close()
		11:
			m._open_news("news")
			var t := _sheet_text()
			check("looked at, nothing is new", "Nothing new since you last looked" in t and not "Bree" in t, t.substr(0, 400))
			m.sheet.close()
		14:
			var pc = w.pc_entity()
			var well = null
			for st in w.structures:
				if String(st.type) == "well":
					well = st
			check("the world has a well", well != null, "no well")
			if well == null:
				return false
			pc.skills["construction"] = 2.0
			m._open_building(well)
			# 0.91: a row you can't do yet lives in the sheet's red fold ("Can't do now"): opened, as a player would
			for h in m.sheet._rows.get_children():
				if h is Button and h.has_meta("fold") and not bool(h.get_meta("fold_open", false)):
					h.pressed.emit()
			var t := _sheet_text()
			check("the well's sheet offers Study", "Study the well" in t, t.substr(0, 400))
			check("and says the skill it wants", ("construction %d" % int(m.defs.get_def("structures", "well").build.study_level)) in t, t.substr(0, 400))
			check("which is greyed out", _button("Study the well") != null and _button("Study the well").disabled, "enabled")
			m.sheet.close()
		17:
			var pc = w.pc_entity()
			var well = null
			for st in w.structures:
				if String(st.type) == "well":
					well = st
			pc.skills["construction"] = float(m.defs.get_def("structures", "well").build.study_level) + 1.0
			var spot := Vector2i(int(well.pos[0]), int(well.pos[1]) + 1)
			for dy in range(-2, 4):
				for dx in range(-2, 4):
					var p := Vector2i(int(well.pos[0]) + dx, int(well.pos[1]) + dy)
					if load("res://sim/systems/fire.gd").touches(m.defs, well, p) and w.map.walkable(p):
						spot = p
			pc.pos = spot
			m._open_building(well)
			var b = _button("Study the well")
			check("beside it, with the skill, Study is there to press", b != null and not b.disabled, _sheet_text().substr(0, 400))
			if b != null and not b.disabled:
				b.pressed.emit()
				check("pressing it begins the study", pc.action != null and String(pc.action.type) == "study", "%s" % [pc.action])
		20:
			# Ask what's new of a housemate with nothing to tell: a line, and no News sheet.
			m.sheet.close()
			var pc = w.pc_entity()
			var home := String(load("res://sim/systems/places.gd").home_id(w, pc))
			var mate = null
			var other = null
			for id in w.entity_ids():
				var e = w.entities[id]
				if e.kind != "person" or not e.alive or id == w.pc:
					continue
				if String(load("res://sim/systems/places.gd").home_id(w, e)) == home:
					mate = e if mate == null else mate
				elif other == null:
					other = e
			check("there's a housemate and someone else", mate != null and other != null, "%s %s" % [mate, other])
			if mate == null or other == null:
				return false
			mate.ai["news"] = pc.ai.get("news", []).duplicate(true)   # all they know, you know
			load("res://sim/systems/whereabouts.gd").tell(w, m.defs, mate, 99)   # (1.6: and where every village they know is)
			mate.pos = pc.pos + Vector2i(1, 0)
			m._command({"type": "ask_news", "of": mate.id})
			m._after_asking(mate.id)
			check("nothing new is said in a line", "nothing you hadn't heard" in m.hud._toast.text, m.hud._toast.text)
			check("and no News sheet opens", not m.sheet.visible, _sheet_text().substr(0, 200))
		23:
			# Ask someone who has heard something you haven't: News opens with it.
			var pc = w.pc_entity()
			var orrin = _who(w, "Orrin")
			var teller = null
			for id in w.entity_ids():
				var e = w.entities[id]
				if e.kind == "person" and e.alive and id != w.pc and e != orrin:
					teller = e
					break
			teller.ai["news"] = []
			News.learn(w, teller, _ill(w, orrin), -1)
			teller.pos = pc.pos + Vector2i(1, 0)
			m._command({"type": "ask_news", "of": teller.id})
			m._after_asking(teller.id)
		25:
			var t := _sheet_text()
			check("something new opens News with it", m.sheet.visible and "Orrin" in t and "fallen ill" in t, t.substr(0, 300))
			m.sheet.close()
		27:
			# 0.53: a tap's redraw keeps the tapped row under the finger, rows above it grown or gone.
			m.sheet.close()
			_tapper(3, 5)
		31:
			_press("Tap me")
		37:
			var b = _button("Tap me")
			check("rows above grew: the row tapped stays put", b != null and absf(b.get_global_rect().position.y - _was_y) <= 2.0,
					"%s -> %s" % [_was_y, b.get_global_rect().position.y if b != null else -1.0])
			_press("Tap me")   # now rows above go (5 -> 1)
		43:
			var b = _button("Tap me")
			check("rows above went: the row tapped stays put", b != null and absf(b.get_global_rect().position.y - _was_y) <= 2.0,
					"%s -> %s" % [_was_y, b.get_global_rect().position.y if b != null else -1.0])
			var y0: float = b.get_global_rect().position.y if b != null else 0.0
			m.sheet.close()
			_tapper(2, 2)
		47:
			var b = _button("Tap me")
			check("a sheet opened afresh is laid out as ever (no padding kept)", b != null and _first_row_is_text(), "")
			m.sheet.close()
			# the real thing: Add firewood, again and again, beside a lit fire
			var pc = w.pc_entity()
			var fire = null
			for st in w.structures:
				if String(st.type) == "campfire":
					fire = st
			if fire == null:
				check("a campfire to feed", false, "none")
				return false
			pc.pos = Vector2i(int(fire.pos[0]) + 1, int(fire.pos[1]))
			load("res://sim/systems/inventory.gd").add(pc.inventory, "firewood", 6)
			m._open_do()
		51:
			_press("Add firewood")
		57:
			var b = _button("Add firewood")
			check("Add firewood stays under the finger", b != null and absf(b.get_global_rect().position.y - _was_y) <= 2.0,
					"%s -> %s (%s)" % [_was_y, b.get_global_rect().position.y if b != null else -1.0, _sheet_text().substr(0, 200)])
			_press("Add firewood")
		63:
			var b = _button("Add firewood")
			check("and again", b != null and absf(b.get_global_rect().position.y - _was_y) <= 2.0,
					"%s -> %s" % [_was_y, b.get_global_rect().position.y if b != null else -1.0])
			m.sheet.close()
		66:
			# 0.55 (playtest: "the menu sheet shunts down and I get a bunch of whitespace at the top"):
			# a redraw that loses many rows above the tapped one is laid out afresh, no gap at the top.
			m.sheet.close()
			_tapper_to(7, 1)   # (1.5: a line left to read: with none, the button goes to the foot, the room above it)
		70:
			_press("Tap me")
		76:
			check("a big change above isn't padded at the top", _first_row_is_text(), "a gap at the top of the sheet")
			m.sheet.close()
		78:
			# 0.55 (playtest: "animals sometimes vibrate when I'm not moving"): with time stood still, an
			# animal caught mid-step holds its pose (its hop follows game time, not the wall clock).
			var pc = w.pc_entity()
			var animal = null
			for id in w.entity_ids():
				var e = w.entities[id]
				if e.kind == "animal" and e.alive and e.pos != null and (e.pos - pc.pos).length() < 12:
					animal = e
					break
			if animal == null:
				animal = load("res://sim/systems/animals.gd").spawn_at(w, m.defs, "deer", pc.pos + Vector2i(3, 0))
			animal.action = null
			animal.ai["step_from"] = [animal.pos.x - 1, animal.pos.y]
			animal.ai["step_at"] = w.time - 20
			animal.ai["step_pace"] = 60
			m.map_view.refresh()
			_offs = []
		79, 81, 83, 85, 87:
			var spr = m.map_view._people.get(_vib_id(w))
			if spr != null:
				m.map_view.refresh()
				_offs.append(spr.offset.y)
		89:
			var still := _offs.size() >= 3 and _offs.all(func(o): return absf(o - _offs[0]) < 0.01)
			check("an animal mid-step holds still while time stands still", still, "%s" % [_offs])
		90:
			# 0.57 (playtest: "if I hold down Take in a store I should be able to take all"): a hold
			# on Take takes the whole stack (as much as the pack has room for).
			var Inv = load("res://sim/systems/inventory.gd")
			var Pl = load("res://sim/systems/places.gd")
			var pc = w.pc_entity()
			var store = Pl.store(w, m.defs, pc, Pl.home_area(w, pc))
			check("there is a store at home to take from", store != null)
			if store != null:
				pc.pos = Pl.beside(w, m.defs, store, pc.pos)
				pc.action = null
				Inv.add(store.storage, "stone", 7)
				w.ledger_change("stone", 7)
				var before: int = Inv.count(pc.inventory, "stone")
				var there: int = Inv.count(store.storage, "stone")
				m._take_all("stone", there)
				check("a held Take takes the lot", Inv.count(pc.inventory, "stone") - before == there and Inv.count(store.storage, "stone") == 0,
						"took %d of %d" % [Inv.count(pc.inventory, "stone") - before, there])
		91:
			# 0.58 (playtest: "I need an indicator of what I'm wearing when I'm giving stuff to people"):
			# what's worn is marked on Give and Trade, and giving the only one says so.
			var Inv2 = load("res://sim/systems/inventory.gd")
			var pc = w.pc_entity()
			for it in ["wool_cloak", "reed_cape", "hide_cloak", "wool_cape", "lined_cloak"]:
				var k: int = Inv2.count(pc.inventory, it)
				if k > 0:
					Inv2.take(pc.inventory, it, k)
					w.ledger_change(it, -k)
			Inv2.add(pc.inventory, "wool_cloak", 1)
			w.ledger_change("wool_cloak", 1)
			check("the cloak worn is marked", m._held_mark(pc, "wool_cloak", 0) == " · worn", m._held_mark(pc, "wool_cloak", 0))
			check("giving the only cloak says so", m._gives_last_worn(pc, "wool_cloak", 0, 1).contains("cloak"), m._gives_last_worn(pc, "wool_cloak", 0, 1))
			Inv2.add(pc.inventory, "reed_cape", 1)
			w.ledger_change("reed_cape", 1)
			check("with a spare cape to wear instead, nothing is left bare", m._gives_last_worn(pc, "wool_cloak", 0, 1) == "", m._gives_last_worn(pc, "wool_cloak", 0, 1))
			var other = null
			for id in w.entity_ids():
				var o = w.entities[id]
				if o.kind == "person" and o.alive and o.id != pc.id and o.tier == 1:
					other = o
					break
			if other != null:
				other.pos = pc.pos + Vector2i(1, 0)
				m._open_trade(other)
				var seen := false
				for c in m.sheet.find_children("*", "Label", true, false):
					if String(c.text).contains("Wool cloak") and String(c.text).contains("· worn"):
						seen = true
				for c in m.sheet.find_children("*", "Button", true, false):
					if String(c.text).contains("Wool cloak") and String(c.text).contains("· worn"):
						seen = true
				check("the trade sheet marks the cloak worn", seen, "")
				m.sheet.close()
		92:
			# 0.58 (playtest: "minimap icons for discovered ore deposits... not stone... small icons")
			var deps: Array = m.minimap._ore_deposits()
			check("the minimap knows the map's ore deposits", deps.size() >= 1, "%d" % deps.size())
			var all_ore := true
			for d in deps:
				if not w.map.has_tag(d[0], "ore"):
					all_ore = false
			check("each mark stands on ore, not plain rock", all_ore, "")
		93:
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


var _was_y := 0.0
var _offs: Array = []


func _vib_id(w) -> int:
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "animal" and e.alive and e.ai.has("step_at") and int(e.ai.get("step_pace", 0)) == 60:
			return id
	return -1


## A sheet with `above` lines over one button; pressing it redraws the same sheet with `then`.
func _tapper(above: int, then: int) -> void:
	m.sheet.open("Tapper")
	for i in above:
		m.sheet.note("Line %d of a sheet that changes under the thumb." % i)
	var next: int = 1 if above > then else then
	m.sheet.action("Tap me (%d)" % above, "", true, func(): _tapper(then, next))
	m.sheet.note("A line under it.")
	m.sheet.fit()


## A sheet of `above` lines over one button whose press redraws it with `after` lines above.
func _tapper_to(above: int, after: int) -> void:
	m.sheet.open("Tapper")
	for i in above:
		m.sheet.note("Line %d of a sheet that changes under the thumb." % i)
	m.sheet.action("Tap me (%d)" % above, "", true, func(): _tapper_to(after, after))
	m.sheet.note("A line under it.")
	m.sheet.fit()


func _press(prefix: String) -> void:
	var b = _button(prefix)
	if b == null:
		check("a %s button to press" % prefix, false, _sheet_text().substr(0, 300))
		return
	_was_y = b.get_global_rect().position.y
	b.button_down.emit()
	b.pressed.emit()
	b.button_up.emit()


func _first_row_is_text() -> bool:
	for c in m.sheet._rows.get_children():
		if c.is_queued_for_deletion():
			continue
		return not (c.get_class() == "Control" and c.get_child_count() == 0)
	return false


func _button(prefix: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd is Button and String(nd.text).begins_with(prefix) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _nav_row(prefix: String) -> bool:
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and String(nd.text).begins_with(prefix):
			return nd.has_meta("nav")
		for c in nd.get_children():
			stack.append(c)
	return false


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue   # (pages the sheet keeps for Back)
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
