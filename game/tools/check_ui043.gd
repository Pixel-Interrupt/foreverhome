extends SceneTree
## 0.43 screens (the player's playtest notes), driven through the real screen, headless:
##   1. a tap on a pack row's words (or picture) opens the thing's card: name, picture, notes
##      and what it is as food, weapon, clothing and tool (the axe fells timber); the row's
##      button still stores or drops one;
##   2. a talk the player began turns the Wait toggle off when it ends (one someone else
##      began doesn't);
##   3. a ruin's last find stays readable: "Stopped: picked over" goes under it, not over it;
##   4. the warmth sheet lists a hearthglow, the player's own or a neighbour's, with its
##      degrees, matching what felt_temperature counts;
##   7. a field that ripens while it's being tended offers Harvest when the tending ends;
##      and a harvest refused for a full pack is on Now as a row to make room (his day-100
##      export: 53 turnips carried, the ripe field missing from Now);
##   Do tabs: rows are their titles (what they say is in the held card), what can't be done
##   comes after what can (the Magic tab's order), and rows carry pictures (a spear's
##   craft the spear, a spell its glyph, a building its look).
##   godot --headless --path game --fixed-fps 60 --script res://tools/check_ui043.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Social := preload("res://sim/systems/social.gd")
const Pictures := preload("res://view/pictures.gd")
const UI := preload("res://view/ui_theme.gd")
const Sheet := preload("res://view/sheet.gd")

var m
var n := 0
var failed := 0
var step := "start"
var wait_until := 0
var field: Dictionary
var hale = null


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true   # 0.99 (nature_jitter): a crop ripens on its exact day here
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- the sheet, as a thumb finds it -------------------------------------------------------

## The sheet's live rows (open() frees the old ones a frame late: skip those).
func _live(nodes: Array) -> Array:
	return nodes.filter(func(c): return not c.is_queued_for_deletion() and _in_live_tree(c))


func _in_live_tree(c: Node) -> bool:
	var p := c
	while p != null and p != m.sheet:   # (1.3, talk_sheet_redo: the pinned header and the foot are the sheet's too)
		if p.is_queued_for_deletion():
			return false
		p = p.get_parent()
	return p != null


func _buttons() -> Array:   # (1.3, talk_sheet_redo: and the rows under the list: Talk's Chat over the tabs)
	return _live(m.sheet._rows.find_children("*", "Button", true, false) + m.sheet._foot.find_children("*", "Button", true, false))


func _button(text_start: String) -> Button:
	for b in _buttons():
		if b.text.begins_with(text_start):
			return b
	return null


func _labels() -> Array:   # (0.65: not the words drawn on a compact row's own button)
	return _live(m.sheet._rows.find_children("*", "Label", true, false) + m.sheet._pinned.find_children("*", "Label", true, false)).filter(func(l): return not _on_button(l))   # (1.3: and the pinned header)


func _on_button(c: Node) -> bool:
	var p := c.get_parent()
	while p != null and p != m.sheet._rows:
		if p is Button:
			return true
		p = p.get_parent()
	return false


## A tap on a control as the finger gives it: down, then up where it went down.
func _tap(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		c.gui_input.emit(ev)


func _same_picture(a: Texture2D, b: Texture2D) -> bool:
	if a == null or b == null:
		return false
	return a == b or a.get_image().get_data() == b.get_image().get_data()


func _row_label(text_start: String) -> Label:
	for l in _labels():
		if l.text.begins_with(text_start) and l.get_parent() is HBoxContainer:
			return l
	return null


# --- the steps ------------------------------------------------------------------------------

func _process(_d: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	if n < 3 or n < wait_until:
		return false
	var w = m.world
	var pc = w.pc_entity()
	match step:
		"start":
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time + 30 * Clock.DAY
			for id in w.entity_ids():
				var e = w.entities[id]
				if id != w.pc and e.kind == "person" and e.alive and e.tier == 1:
					hale = e
					break
			_pack_card()
			step = "pack2"
			wait_until = n + 2
		"pack2":
			_pack_card_after()
			_warmth()
			_ruin_toast()
			_walk_in_ruins()
			_talk_start()
			step = "talk"
		"talk":
			if pc.action == null:
				check("a talk the player began ends, and the Wait toggle goes off with it", not m.hud.hold_button.button_pressed and not m.holding,
						"toggle %s" % m.hud.hold_button.button_pressed)
				_their_talk_start()
				step = "their_talk"
			elif n > 3000:
				check("the talk ended", false, str(pc.action))
				step = "ripen"
		"their_talk":
			if pc.action == null:
				check("a talk someone else began leaves the player's Wait running", m.hud.hold_button.button_pressed, "toggle went off")
				m._stop_time()
				_ripen_start()
				step = "ripen"
			elif n > 6000:
				check("their talk ended", false, str(pc.action))
				m._stop_time()
				_ripen_start()
				step = "ripen"
		"ripen":
			if pc.action == null:
				_ripen_after()
				step = "do"
				wait_until = n + 2
			elif n > 9000:
				check("the tending ended", false, str(pc.action))
				finish()
		"do":
			_do_tabs()
			step = "magic"
			wait_until = n + 2
		"magic":
			_magic_order()
			finish()
	return false


# --- 1: the pack's cards ----------------------------------------------------------------------

var _drops_before := 0

func _pack_card() -> void:
	var w = m.world
	var pc = w.pc_entity()
	for item in ["axe", "wool_cloak", "berries", "spear"]:   # (0.65 phase 2: two axes, one in hand and one in Carried, where the Drop row is)
		Inventory.add(pc.inventory, item, 3 if item == "berries" else (2 if item == "axe" else 1))
		w.ledger_change(item, 3 if item == "berries" else (2 if item == "axe" else 1))
	pc.pos = w.map.spawn + Vector2i(0, 12)   # away from the hut's store: rows say Drop
	while not w.map.walkable(pc.pos):
		pc.pos += Vector2i(1, 0)
	m._pack_tab = "pack"
	m._open_pack()


func _pack_card_after() -> void:
	var pc = m.world.pc_entity()
	var l := _row_label("Iron axe ×")
	check("the pack has a row for the axe (the one carried, not the one in hand)", l != null)
	if l == null:
		return
	_tap(l)
	var body: String = m.sheet._detail_body.text
	check("a tap on the axe's name opens its card", m.sheet._detail.visible and m.sheet._detail_title.text == "Iron axe", m.sheet._detail_title.text)
	check("the card shows the axe's picture", m.sheet._detail.find_children("*", "TextureRect", true, false).any(func(t): return t.is_visible_in_tree() and t.texture != null))   # (1.5: the item page's, at its head)
	var notes := String(m.defs.get_def("items", "axe").get("notes", ""))
	check("the card has the item's notes", notes != "" and notes in body, body)
	check("and says what it is as a weapon (damage, hands)", "weapon" in body.to_lower() and "d10" in body and "two-handed" in body, body)
	check("and as a tool: the jobs it opens (fell timber)", "As a tool" in body and "fell timber" in body.to_lower(), body)
	m.sheet._detail.visible = false
	var row: HBoxContainer = l.get_parent()
	_tap(row.get_child(0))
	check("a tap on the row's picture opens the card too", m.sheet._detail.visible and m.sheet._detail_title.text == "Iron axe")
	var cloak: String = m._item_words("wool_cloak")
	var cw := int(m.defs.get_def("items", "wool_cloak").properties.insulation)   # (0.62: 11, from the data)
	check("clothing says its warmth", ("As clothing: warmth +%d (%d°C)" % [cw, cw]) in cloak, cloak)
	var berries: String = m._item_words("berries")
	check("food says how much it feeds and how long it keeps", "As food: nourishes" in berries and "keeps about" in berries, berries)
	var spear: String = m._item_words("spear")
	check("a weapon says its damage and reach", "As a weapon: d8" in spear, spear)
	var drop: Button = null
	for b in row.find_children("*", "Button", false, false):
		drop = b
	var had := Inventory.count(pc.inventory, "axe")
	drop.pressed.emit()
	check("the row's button still does its own thing (drops one)", Inventory.count(pc.inventory, "axe") == had - 1, "%d -> %d" % [had, Inventory.count(pc.inventory, "axe")])
	m.sheet.close()


# --- 4: hearthglow in the warmth sheet --------------------------------------------------------

func _warmth() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var bare := Needs.felt_temperature(w, m.defs, pc)
	pc.glow = {"spell": "hearthglow", "until": w.time + 2 * Clock.HOUR}
	var glowing := Needs.felt_temperature(w, m.defs, pc)
	var g := Needs.glow_warmth(w, m.defs, pc)
	check("glow_warmth says what felt_temperature counts for one's own glow", is_equal_approx(glowing - bare, float(g.c)) and float(g.c) > 0.0 and int(g.by) == pc.id, "%s vs %s" % [glowing - bare, g])
	m._open_need("warmth")
	var text := " ".join(_labels().map(func(l): return l.text))
	check("the warmth sheet lists your hearthglow and its degrees", "Hearthglow: +%d°C, your own" % roundi(float(g.c)) in text, text)
	pc.glow = {}
	if hale != null:
		var home_pos = hale.pos
		hale.pos = pc.pos + Vector2i(1, 0)
		hale.glow = {"spell": "hearthglow", "until": w.time + Clock.HOUR}
		Needs._glow_at = [-1, -1, []]   # (the glowing list is worked out once a moment)
		var near := Needs.felt_temperature(w, m.defs, pc)
		var g2 := Needs.glow_warmth(w, m.defs, pc)
		check("and a neighbour's glow the same way", is_equal_approx(near - bare, float(g2.c)) and int(g2.by) == hale.id, "%s vs %s" % [near - bare, g2])
		m._open_need("warmth")
		text = " ".join(_labels().map(func(l): return l.text))
		check("the warmth sheet lists a neighbour's hearthglow as theirs", ("Hearthglow: +%d°C, %s's" % [roundi(float(g2.c)), hale.name]) in text, text)
		hale.glow = {}
		Needs._glow_at = [-1, -1, []]
		hale.pos = home_pos
	m.sheet.close()


# --- 3: the ruin's find and the stop ---------------------------------------------------------

func _ruin_toast() -> void:
	var w = m.world
	var pc = w.pc_entity()
	m._announce_events()
	w.record("searched_ruin", [pc.id], {"what": "coin"})
	w.record("made", [pc.id], {"process": "search_ruin", "made": {"coin": 4}})
	w.record("work_stopped", [pc.id], {"process": "search_ruin", "done": 3, "why": "Picked over: there's nothing left to find here."})
	m._announce_events()
	var t: String = m.hud._toast.text
	check("a ruin's find is still there when the search stops", t.begins_with("Old coin") and "Picked over" in t and "+4 coin" in t, t)
	m.hud.toast("")


# --- ruins a hut's size, searched from inside or beside -----------------------------------

func _walk_in_ruins() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var Ruins = load("res://sim/systems/ruins.gd")
	var TileArt = load("res://view/tile_art.gd")
	var small := []
	var sites := []
	for id in m.defs.listed("structures"):
		var d: Dictionary = m.defs.get_def("structures", id)
		if d.has("finds"):
			sites.append(id)
			if d.footprint != m.defs.get_def("structures", "hut").footprint:
				small.append(id)
			var tex: Texture2D = TileArt.structure(d)
			if tex == null or tex.get_size() != Vector2(d.footprint[0], d.footprint[1]) * TileArt.TILE:
				small.append(id + " (art)")
	check("every ruin and site is a hut's size, drawn to it (%d)" % sites.size(), small.is_empty() and sites.size() >= 8, str(small))
	var placed: Array = w.structures.filter(func(s): return m.defs.get_def("structures", s.type).has("finds"))
	check("the world has its ruins and sites (%d)" % placed.size(), placed.size() >= 12)
	var bad := []
	var keep = pc.pos
	for s in placed:
		var fp: Array = m.defs.get_def("structures", s.type).footprint
		for dy in fp[1]:
			for dx in fp[0]:
				var p := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
				if not w.map.walkable(p):
					bad.append("%s %s not walkable" % [s.type, p])
		pc.pos = Vector2i(s.pos[0] + 1, s.pos[1] + 1)
		if Ruins.beside(w, m.defs, pc) != s or Ruins.refusal(w, m.defs, pc) != "":
			bad.append("%s: not searchable from inside" % s.type)
		pc.pos = Vector2i(s.pos[0] + int(fp[0]), s.pos[1] + 1)
		if Ruins.beside(w, m.defs, pc) != s:
			bad.append("%s: not searchable from beside" % s.type)
		pc.pos = Vector2i(s.pos[0] + int(fp[0]) + 1, s.pos[1] + 1)
		if Ruins.beside(w, m.defs, pc) == s:
			bad.append("%s: searchable from two tiles off" % s.type)
	pc.pos = keep
	check("each can be walked into, and searched from inside or beside it", bad.is_empty(), str(bad))


# --- 2: a talk ends the Wait toggle ---------------------------------------------------------

func _talk_start() -> void:
	var w = m.world
	var pc = w.pc_entity()
	if hale == null:
		check("someone to talk to", false)
		return
	hale.pos = pc.pos + Vector2i(1, 0)
	hale.action = null
	Social.shift(w, hale.id, pc.id, 60.0)
	m._open_talk(hale)
	var b := _button("Chat for a while")
	check("Talk offers a chat", b != null and not b.disabled, str(_buttons().map(func(x): return x.text)))
	if b != null:
		b.pressed.emit()
	check("a chat agreed to starts time at once", pc.action != null and pc.action.type == "chat" and m.hud.hold_button.button_pressed,
			"%s, toggle %s" % [pc.action, m.hud.hold_button.button_pressed])


func _their_talk_start() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var until: int = w.time + 10 * 60
	hale.pos = pc.pos + Vector2i(1, 0)
	hale.action = {"type": "chat", "with": pc.id, "since": w.time, "until": until, "lead": true}
	pc.action = {"type": "chat", "with": hale.id, "since": w.time, "until": until, "lead": false}
	m._begin()


# --- 7: ripe in the middle of tending -------------------------------------------------------

func _ripen_start() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var pos: Vector2i = w.map.spawn + Vector2i(0, 3)
	field = w.add_structure(m.defs, "field", pos)
	field["crop"] = {"id": "turnip", "sown": w.time - 14 * Clock.DAY, "progress": 14.5, "tended": w.time - 2 * Clock.DAY, "neglect": 0, "failed": ""}
	pc.pos = Vector2i(field.pos[0] + 2, field.pos[1])
	pc.action = null
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0
	# Half an hour before the homestead's crops turn in the night (0.55: each place's day is at
	# its own minutes of the small hours, `Night.minute_of`): the crop ripens half way through
	# the hour's tending. (The clock is put on, not run, so the night is begun by hand.)
	var Night = load("res://sim/systems/night.gd")
	var place := String(Night.structure_keys(w).get(int(field.id), Night.REST))
	w.time += (Clock.DAY - w.time % Clock.DAY) + Night.minute_of(w, place) * 60 - 30 * 60
	# 0.57: tending is offered only once it is due (from a day before neglect counts), so the crop
	# was last tended most of its interval before this minute, not two days before.
	var every := float(m.defs.get_def("crops", "turnip").get("needs_tending_every_days", 5.0))
	field.crop["tended"] = w.time - int((every - 0.5) * Clock.DAY)
	Night.begin(w)
	m._open_do()
	var b := _button("Tend the field")
	check("Here offers tending the field", b != null and not b.disabled)
	check("and not Harvest (not ripe yet: greyed on Here, if there)", _button("Harvest") == null or _button("Harvest").disabled)
	if b != null:
		b.pressed.emit()
	check("tending starts time", pc.action != null and pc.action.process == "tend_field" and m.hud.hold_button.button_pressed, str(pc.action))


func _ripen_after() -> void:
	var w = m.world
	var pc = w.pc_entity()
	check("the field ripened during the tending", Farming_ripe(), str(field.get("crop", {})))
	check("the tending's end turned the Wait toggle off", not m.hud.hold_button.button_pressed)
	m._open_do()
	var h := _button("Harvest")
	check("Here offers Harvest the moment the tending ends", h != null and not h.disabled and h.text.begins_with("Harvest ·"), str(_buttons().map(func(x): return x.text)))
	# The same field with the pack too full for the harvest (their export: 53 turnips carried).
	Inventory.add(pc.inventory, "stone", 200)
	w.ledger_change("stone", 200)
	m._open_do()
	var full := _button("Harvest")   # 0.96: a full pack doesn't stop a harvest (what won't fit goes on a pile)
	check("a harvest the pack can't take is still offered: the rest goes on a pile", full != null and not full.disabled and full.text.begins_with("Harvest ·") and not full.text.contains("too full"), str(_buttons().map(func(x): return x.text)))
	Inventory.take(pc.inventory, "stone", 200)
	w.ledger_change("stone", -200)
	m.sheet.close()


func Farming_ripe() -> bool:
	var crop: Dictionary = field.get("crop", {})
	return not crop.is_empty() and float(crop.progress) >= float(m.defs.get_def("crops", "turnip").grow_days)


# --- the Do tabs: titles only, can't-do last, pictures ------------------------------------

func _do_tabs() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var fire: Dictionary = w.structures.filter(func(s): return s.type == "campfire")[0]
	pc.pos = Vector2i(int(fire.pos[0]) + 1, int(fire.pos[1]))
	fire["fuel"] = 10.0
	Inventory.add(pc.inventory, "poles", 2)
	w.ledger_change("poles", 2)
	m._open_craft()
	# 0.61 (playtest: "I have no idea what's good and what's just chewing through mats"): a row for
	# gear carries one line of what it gives (view/gear_words.gd); nothing else is under a title.
	# 0.65: the gear's stats are chips on the row itself; nothing but a why is under a title.
	var subs := _labels().filter(func(l): return l.text != l.text.to_upper() and not l.has_meta("heading") and not l.has_meta("why"))   # (0.82: headings are ink, in case; 0.62.1: a greyed row says why, one line)
	check("Craft's rows are titles only (their stats are chips on the row)", subs.is_empty(), str(subs.map(func(l): return l.text)))
	var spear_pid := ""
	for pid in m.defs.listed("processes"):
		var d: Dictionary = m.defs.get_def("processes", pid)
		if d.outputs.size() == 1 and String(d.outputs[0].item) == "spear":
			spear_pid = pid
	var sb := _button(m._row_words(String(m.defs.get_def("processes", spear_pid).label))) if spear_pid != "" else null
	check("the spear's row carries the spear", sb != null and _same_picture(sb.get_meta("icon_of", null), UI.icon(m.defs, "spear")), "no row" if sb == null else "other picture")
	check("and is marked as holdable", sb != null and sb.get_children().any(func(c): return c is Sheet.DogEar))
	var bs := _buttons()
	var first_cant := -1
	var last_can := -1
	for i in bs.size():
		var b: Button = bs[i]
		if b.has_meta("icon_of") and b.disabled and first_cant < 0 and _in_fold(b) == false:
			first_cant = i
		if b.has_meta("icon_of") and not b.disabled and _in_fold(b) == false:
			last_can = i
	check("on Craft, what can be made comes before what can't (outside the folds)", first_cant < 0 or first_cant > last_can, "%d vs %d" % [first_cant, last_can])
	# a greyed row: a tap shows why
	var greyed: Button = null
	for b in bs:
		if b.disabled and b.has_meta("icon_of"):
			greyed = b
			break
	if greyed != null:
		greyed.get_parent().visible = true
		_tap(greyed)
		check("a tap on a greyed row shows why in the card", m.sheet._detail.visible and m.sheet._detail_title.text == greyed.text and m.sheet._detail_body.text != "", m.sheet._detail_title.text)
	m._open_do()
	subs = _labels().filter(func(l): return l.text != l.text.to_upper() and not l.has_meta("heading") and not l.has_meta("why"))
	check("Here's rows are titles only", subs.is_empty(), str(subs.map(func(l): return l.text)))
	var fb := _button("Add firewood")
	check("the fire's row carries firewood", fb != null and _same_picture(fb.get_meta("icon_of", null), UI.icon(m.defs, "firewood")))
	m._open_build_list()
	var hut := _button(String(m.defs.get_def("structures", "hut").label) + " · ")   # (0.65: the compact row, "Hut · 60hr", not "Hut → stone house")
	check("a building's row carries its look", hut != null and _same_picture(hut.get_meta("icon_of", null), Pictures.of(m.defs, "structure:hut")))
	# Not a Do sheet: the Talk sheet keeps its words under each row.
	if hale != null:
		hale.pos = pc.pos + Vector2i(0, 1)
		m._open_talk(hale)
		check("other sheets keep their words (Talk)", _labels().any(func(l): return l.text != l.text.to_upper() and l.text.length() > 20))
	m.sheet.close()


func _in_fold(b: Control) -> bool:
	var p := b.get_parent()
	if p is VBoxContainer and p.get_parent() == m.sheet._rows and p.get_children().any(func(c): return c is Label):
		return false   # (0.62.1: a row and its why/gist lines, together)
	return p != m.sheet._rows


# --- the Magic tab's order ------------------------------------------------------------------

func _magic_order() -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.spells = ["firebolt", "glimmer", "hearthglow", "keep", "knit", "mend", "ward"]
	pc.skills["magic"] = 3.0
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.injuries = []
	pc.hp = pc.hp_max
	m._open_magic()
	var rows := _buttons().filter(func(b): return not _in_fold(b) and b.toggle_mode == false).map(func(b): return [b.text.get_slice(" · ", 0), not b.disabled])
	var names := rows.map(func(r): return r[0])
	var expect := []
	var cant := []
	for sp in Magic.known_utility(m.defs, pc):
		var label := String(m.defs.get_def("spells", sp).label)
		if Magic.can_cast(w, m.defs, pc, sp, pc) == "":
			expect.append(label)
		else:
			cant.append(label)
	expect.append("Experiment")
	print("  magic rows: ", rows)
	check("the Cast tab: spells that can be cast, then Experiment (%s)" % ", ".join(expect), names.slice(0, expect.size()) == expect, "%s, expected %s" % [names, expect])
	# 0.65 (phase 2): what can't be cast now is folded at the end, "Can't cast right now", as Craft's "Can't make yet"
	var folded := _buttons().filter(func(b): return _in_fold(b) and b.disabled).map(func(b): return b.text.get_slice(" · ", 0))
	var fold_b := _fold_head("Can't cast right now")
	check("then those that can't, under Can't cast right now (%s)" % ", ".join(cant), fold_b != null and cant.all(func(c): return c in folded) and fold_b.get_index() == m.sheet._rows.get_child_count() - 2,
			"%s; fold %s" % [folded, fold_b.text if fold_b != null else "none"])
	check("knit and mend can't be cast here (unhurt), so they come last", "Knit" in cant and "Mend" in cant, str(cant))
	check("no The way on fold (0.65)", _fold_head("The way on") == null and _fold_head("The way on", true) == null, "")
	var hg := _button("Hearthglow")
	check("a spell's row carries its glyph", hg != null and _same_picture(hg.get_meta("icon_of", null), Pictures.of(m.defs, "spell:hearthglow")))
	var subs := _labels().filter(func(l): return l.text != l.text.to_upper() and not l.has_meta("heading") and _in_rows_top(l) and not l.text.ends_with("›") and not l.has_meta("why"))
	check("Magic's rows are titles only (status lines and › lines aside)", subs.all(func(l): return l.text.ends_with("left.")), str(subs.map(func(l): return l.text)))


func _in_rows_top(l: Control) -> bool:
	return l.get_parent() == m.sheet._rows


## A gear row's line (GearWords.line): lower case, what it is then what it gives, " · " between
## ("melee · d6 · one hand", "cloak · warmth 12 · rainproof").
func _gear_line(t: String) -> bool:
	return t != "" and t.left(1) == t.left(1).to_lower() and t.left(1) != t.left(1).to_upper()


## 0.82: a fold's header (Sheet.begin_fold): the fold look and an arrow, its words without "+" / "−".
func _fold_head(start: String, open := false) -> Button:
	for b in _buttons():
		if b.has_meta("fold") and bool(b.get_meta("fold_open", false)) == open and String(b.text).begins_with(start):
			return b
	return null
