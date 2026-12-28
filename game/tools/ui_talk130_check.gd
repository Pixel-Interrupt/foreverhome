extends SceneTree
## 1.3 (talk_sheet_redo): a villager's Talk sheet in the layout the designer picked (mockup A), on the real
## screen (411 x 888). From the foot up: Close; the tabs About, Ask, Kindness, and Family, Ask first; Chat,
## full width, right over the tabs on every tab; the tab's own rows; and the
## header (portrait, who they are, anything wrong with them, "Thinks of you: N") at the top on every tab.
## Scenario names (`talk130::<name>`) are the ledger's proof:
##  - four_tabs_ask_first: the tabs, in order, Ask lit when the sheet opens, a picture by each;
##  - chat_over_the_tabs: Chat directly over the tab bar on every tab, in the same place;
##  - close_at_the_foot: Close is the last thing on the sheet, full width, under the tab bar;
##  - one_height: the sheet is the same height on all four tabs;
##  - spare_room_in_between (1.3.1): Kindness's buttons sit down against Chat with the empty room over them;
##    About and Family, for reading, start right under the header;
##  - full_screen (1.3.1): the sheet reaches up to the top bar on every tab;
##  - a_tab_starts_at_its_top (1.3.1): a tab tapped shows its first row, however far the last was scrolled;
##  - asks_one_to_a_line (1.3.1): every ask is a full-width row, no taller than two lines of words need;
##  - asks_in_order (1.3.1): Trade, what's new, lessons, the rest, and Attack last;
##  - cant_ask_last (1.3.1): what can't be asked now is folded under everything else;
##  - every_button_pictured: every button that can be tapped, on every tab, has a picture;
##  - nothing_dropped: every line and action of the old sheet is on some tab (header, About's lines, What
##    they need, Chat, the asks, Call over, Wake, Rouse, the gifts, the family, the story).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_talk130_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Sheet := preload("res://view/sheet.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var scen := {}
const TABS := ["about", "ask", "kindness", "family"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(sc: String, name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + "%s: %s" % [sc, name] + ("" if ok else ": " + why))
	if not scen.has(sc):
		scen[sc] = 0
	if not ok:
		failed += 1
		scen[sc] += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 90000:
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


func _tab_ids() -> Array:
	return m.sheet.tab_buttons().map(func(b): return String(b.get_meta("tab")))


func _tab(id: String) -> Button:
	for b in m.sheet.tab_buttons():
		if String(b.get_meta("tab")) == id:
			return b
	return null


func _lit() -> String:
	for b in m.sheet.tab_buttons():
		if b.button_pressed:
			return String(b.get_meta("tab"))
	return ""


func _live(c: Node) -> bool:
	return not c.is_queued_for_deletion() and (not (c is CanvasItem) or c.visible)


func _chat() -> Button:
	for b in m.sheet._foot.find_children("*", "Button", true, false):
		if _live(b) and b.has_meta("talk_chat"):
			return b
	return null


## Every button and label of the sheet's parts (header, list with its folds opened or not, the foot), by text.
func _texts() -> Array:
	var out := []
	for part in [m.sheet._pinned, m.sheet._rows, m.sheet._foot]:
		for c in part.find_children("*", "", true, false):
			if c.is_queued_for_deletion():
				continue
			if c is Button or c is Label:
				out.append(String(c.text))
			if c is Button and c.has_meta("inside"):
				out.append(String(c.get_meta("inside")))
	return out


## The buttons that can be tapped on the sheet as shown (not folds' headers, tabs, or Close).
func _tappable() -> Array:
	var out := []
	for part in [m.sheet._pinned, m.sheet._rows, m.sheet._foot]:
		for b in part.find_children("*", "Button", true, false):
			if b.is_queued_for_deletion() or not b.is_visible_in_tree() or b.disabled or b.has_meta("fold"):
				continue
			out.append(b)
	return out


## Of `cells`, those whose name doesn't fit where it is drawn (cut short with "...").
func _cut_titles(cells: Array) -> Array:
	var out := []
	for c in cells:
		if not c.has_meta("inside"):   # (its own text, on one line)
			var room: float = c.size.x - 24.0 - (Sheet.BUTTON_ICON + 6 if c.icon != null else 0)
			if c.get_theme_font("font").get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x > room:
				out.append(c.text)
		for l in c.find_children("*", "Label", true, false):
			if not l.has_meta("inside_title"):
				continue
			var fs: int = l.get_theme_font_size("font_size")
			var wide: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if wide > l.size.x + 0.5 and (l.autowrap_mode == TextServer.AUTOWRAP_OFF or Sheet.label_height(l, l.size.x) > l.size.y + 1.0):
				out.append(l.text)
	return out


## The list's visible rows' span on the screen (top of the first, foot of the last), packed or not.
func _rows_span() -> Array:
	var top := INF
	var bottom := -INF
	for c in m.sheet._rows.get_children():
		if not _live(c) or not (c is Control):
			continue
		var r: Rect2 = c.get_global_rect()
		top = minf(top, r.position.y)
		bottom = maxf(bottom, r.end.y)
	return [top, bottom]


## A button's picture: its own (icon_of, the row's icon), a piece of gear's thumb (it is the picture), or,
## for a row's small button at its end (a kinsman's Story), the picture at the row's start. A card of the
## family tree is the tree's own drawing of a person by name, not a button of the sheet's: left out.
func _pictured(b: Button) -> bool:
	if b.has_meta("icon_of") and b.get_meta("icon_of") is Texture2D:
		return true
	if b.icon != null or b.has_meta("thing"):
		return true
	var p := b.get_parent()
	if p != null and p.get_script() != null and String(p.get_script().resource_path).ends_with("family_tree.gd"):
		return true
	if p is HBoxContainer and p.get_child_count() > 0 and p.get_child(0) is TextureRect:
		return true
	return false


func _what(b: Button) -> String:
	return "%s [%s; %s; in %s]" % [b.text, b.get_class(), str(b.get_meta_list()), b.get_parent().get_class()]


func _open(who, tab := "") -> void:
	m._open_talk(m.world.entities[who.id], tab)
	await _frames(10)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(240)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._stop_time()
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	for k in pc.needs:
		pc.needs[k] = 90.0
	m._announce_events()
	# someone to talk to: a villager with kin known, nearest first
	var who = null
	var best := 1 << 30
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or not e.alive or id == w.pc or e.pos == null or e.ai.has("trader") or e.tier != 1:
			continue
		var d: int = absi(e.pos.x - pc.pos.x) + absi(e.pos.y - pc.pos.y) + (0 if m._kin_known(int(id)) else 100000)
		if d < best:
			best = d
			who = e
	check("four_tabs_ask_first", "a villager to talk to", who != null)
	if who == null:
		_end()
		return
	print("talking to %s (kin known: %s)" % [who.name, m._kin_known(int(who.id))])
	var spot = null
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var p: Vector2i = who.pos + Vector2i(dx, dy)
			if spot == null and (dx != 0 or dy != 0) and w.map.walkable(p) and w.structure_at(p) == null:
				spot = p
	if spot != null:
		pc.pos = spot
	who.ai.erase("chatted")
	Social.shift(w, who.id, pc.id, 45.0 - Social.opinion(w, who.id, pc.id))   # (a friend's knowledge of them: how they fight)
	for item in ["club", "reed_cape", "hide_cloak", "spear", "torch", "sling"]:
		if defs.has("items", item):
			Inventory.add(pc.inventory, item, 1)
	check("four_tabs_ask_first", "something %s would take as a gift" % who.name, not Kindness.gifts(w, defs, pc, who).is_empty())

	# --- four tabs, Ask first ---
	await _open(who)
	check("four_tabs_ask_first", "the tabs in order: %s" % str(_tab_ids()), _tab_ids() == TABS)
	check("four_tabs_ask_first", "Ask lit when the sheet opens", _lit() == "ask", _lit())
	check("four_tabs_ask_first", "a picture by every tab", m.sheet.tab_buttons().all(func(b): return b.icon != null), "")
	check("four_tabs_ask_first", "no tab greyed for this villager", m.sheet.tab_buttons().all(func(b): return not b.has_meta("tab_greyed")), str(m.sheet.tab_buttons().filter(func(b): return b.has_meta("tab_greyed")).map(func(b): return b.text)))
	await _shot("talk130_ask")

	# --- each tab in turn ---
	var heights := {}
	var tops := {}
	var chats := {}
	var spans := {}
	var texts := []
	var scroll_r := {}
	var room := {}
	var pictured_bad := []
	for id in TABS:
		var tb := _tab(id)
		if tb == null:
			continue
		tb.pressed.emit()
		await _frames(10)
		check("four_tabs_ask_first", "%s: lit after its tab is tapped" % id, _lit() == id, _lit())
		check("four_tabs_ask_first", "%s: the same tabs" % id, _tab_ids() == TABS, str(_tab_ids()))
		await _shot("talk130_" + id)
		var panel: Rect2 = m.sheet._panel.get_global_rect()
		heights[id] = panel.size.y
		tops[id] = panel.position.y - m.sheet.top_bar.get_global_rect().end.y
		check("a_tab_starts_at_its_top", "%s: at its top (%d)" % [id, m.sheet._scroll.scroll_vertical], m.sheet._scroll.scroll_vertical == 0)
		var bar: Rect2 = m.sheet.tab_bar_rect()
		var close: Rect2 = m.sheet.close_button.get_global_rect()
		var cb := _chat()
		check("chat_over_the_tabs", "%s: Chat is there" % id, cb != null and cb.is_visible_in_tree(), "")
		if cb != null:
			var cr: Rect2 = cb.get_global_rect()
			chats[id] = cr
			check("chat_over_the_tabs", "%s: Chat directly over the tabs (gap %.0f px)" % [id, bar.position.y - cr.end.y], cr.end.y <= bar.position.y + 0.5 and bar.position.y - cr.end.y <= 12.0, "chat %s bar %s" % [cr, bar])
			check("chat_over_the_tabs", "%s: Chat full width (as wide as Close)" % id, absf(cr.position.x - close.position.x) <= 2.0 and absf(cr.end.x - close.end.x) <= 2.0, "chat %s close %s" % [cr, close])
			check("chat_over_the_tabs", "%s: Chat under the list" % id, m.sheet._scroll.get_global_rect().end.y <= cr.position.y + 0.5, "")
		check("close_at_the_foot", "%s: Close under the tabs" % id, bar.end.y <= close.position.y + 0.5 and close.position.y - bar.end.y <= 12.0, "bar %s close %s" % [bar, close])
		var lowest := 0.0
		for part in m.sheet._box.get_children():
			if part is Control and part.visible and part != m.sheet.close_button:
				lowest = maxf(lowest, part.get_global_rect().end.y)
		check("close_at_the_foot", "%s: Close the last thing on the sheet" % id, close.position.y >= lowest - 0.5 and m.sheet._box.get_child(m.sheet._box.get_child_count() - 1) == m.sheet.close_button, "close %s lowest %.0f" % [close, lowest])
		check("close_at_the_foot", "%s: Close full width" % id, close.size.x >= panel.size.x - 40.0, "close %s panel %s" % [close, panel])
		check("close_at_the_foot", "%s: Close at the foot of the screen" % id, close.end.y >= root.get_visible_rect().size.y - 60.0, str(close))
		check("one_height", "%s: the header on this tab too" % id, m.sheet._pinned.visible and m.sheet._pinned.find_children("*", "Label", true, false).any(func(l): return _live(l) and String(l.text).begins_with("Thinks of you")), "")
		spans[id] = _rows_span()
		scroll_r[id] = m.sheet._scroll.get_global_rect()
		var content_h: float = m.sheet._rows.get_combined_minimum_size().y
		spans[id].append(content_h)
		# the spare room, measured now, as the tab first shows (judged below, for the shortest): the folds
		# are opened next, and a fold stays open when the tab is drawn again
		var room_in := []
		for c in m.sheet._rows.find_children("*", "Control", true, false):
			if _live(c) and c.is_visible_in_tree() and c.get_global_rect().end.y <= float(spans[id][0]) - 0.5 and c.get_global_rect().position.y >= scroll_r[id].position.y:
				room_in.append(c.get_class())
		room[id] = {"pinned_end": m.sheet._pinned.get_global_rect().end.y, "chat_y": cb.get_global_rect().position.y if cb != null else INF, "in_room": room_in}
		texts.append_array(_texts())
		for b in _tappable():
			if not _pictured(b):
				pictured_bad.append("%s: %s" % [id, _what(b)])
		# open every fold, so what is folded counts as on the tab
		for f in m.sheet._rows.find_children("*", "Button", true, false):
			if f.has_meta("fold") and _live(f):
				f.pressed.emit()
		await _frames(4)
		texts.append_array(_texts())
		for b in _tappable():
			if not _pictured(b):
				pictured_bad.append("%s (folded): %s" % [id, _what(b)])
		if id == "ask":
			var kids: Array = m.sheet._rows.get_children().filter(func(c): return _live(c))
			var asks: Array = kids.filter(func(c): return c is Button and not c.has_meta("fold"))
			var full: float = m.sheet._scroll.get_global_rect().size.x
			check("asks_one_to_a_line", "%d asks, every one the list's width" % asks.size(), asks.size() >= 3 and asks.all(func(c): return c.size.x >= full * 0.9), str(asks.map(func(c): return [c.text, c.size.x])) + " of %.0f" % full)
			check("asks_one_to_a_line", "none taller than a usual row", asks.all(func(c): return c.size.y <= 60.0), str(asks.map(func(c): return [c.text, c.size.y])))
			var short := _cut_titles(asks)
			check("asks_one_to_a_line", "every ask's name is there whole (the chance of a yes with it)", short.is_empty(), str(short))
			var names: Array = asks.map(func(c): return String(c.text))
			var at := func(head: String) -> int:
				for k in names.size():
					if String(names[k]).begins_with(head):
						return k
				return -1
			check("asks_in_order", "Trade first, then what's new: %s" % str(names), at.call("Trade") == 0 and at.call("Ask what's new") == 1)
			check("asks_in_order", "Attack the last of them", at.call("Attack ") == names.size() - 1, str(names))
			var folds: Array = kids.filter(func(c): return c is Button and c.has_meta("fold"))
			var last_fold = folds.back() if not folds.is_empty() else null
			check("cant_ask_last", "what can't be asked now is folded last of all", last_fold != null and String(last_fold.text).begins_with("Can't ask now") and asks.all(func(c): return c.get_index() < last_fold.get_index()), str(kids.map(func(c): return c.get("text"))))
			# scrolled down here, another tab still opens at its top
			m.sheet._scroll.scroll_vertical = 100000
			await _frames(2)
			print("Ask scrolled to %d" % m.sheet._scroll.scroll_vertical)
	# --- one height ---
	var hs: Array = heights.values()
	check("one_height", "the same height on every tab: %s" % str(heights), hs.size() == 4 and hs.all(func(h): return absf(h - hs[0]) <= 1.0))
	for id in tops:
		check("full_screen", "%s: up to the top bar (gap %.0f px)" % [id, tops[id]], float(tops[id]) >= -0.5 and float(tops[id]) <= 10.0)
	var crs: Array = chats.values()
	check("chat_over_the_tabs", "Chat in the same place on every tab", crs.size() == 4 and crs.all(func(r): return r.is_equal_approx(crs[0])), str(chats))
	# --- where the spare room goes ---
	for id in spans:
		var sp: Array = spans[id]
		var sr: Rect2 = scroll_r[id]
		var rm: Dictionary = room[id]
		var spare: float = sr.size.y - float(sp[2])
		print("%s: rows %.0f..%.0f in a list %.0f..%.0f" % [id, sp[0], sp[1], sr.position.y, sr.end.y])
		if id in ["about", "family"]:
			check("spare_room_in_between", "%s: starts under the header" % id, absf(float(sp[0]) - sr.position.y) <= 2.0, "rows from %.0f, list from %.0f" % [sp[0], sr.position.y])
		elif spare > 20.0:
			# (1.3.2, talk_pinned_line: the line over the pinned Chat stands in the gap)
			check("spare_room_in_between", "%s: down against Chat (gap %.0f px)" % [id, float(rm.chat_y) - float(sp[1])], absf(sr.end.y - float(sp[1])) <= 2.0 and float(rm.chat_y) - float(sp[1]) <= 20.0, "rows to %.0f, list to %.0f" % [sp[1], sr.end.y])
			check("spare_room_in_between", "%s: the spare room is empty parchment" % id, (rm.in_room as Array).is_empty(), str(rm.in_room))
	check("spare_room_in_between", "Kindness has room to spare", spans.has("kindness") and float(spans["kindness"][2]) < scroll_r["kindness"].size.y - 20.0, "")
	# --- every button pictured ---
	check("every_button_pictured", "every button that can be tapped has a picture", pictured_bad.is_empty(), str(pictured_bad))

	# --- Call over, Wake, Rouse, and the unwell note: further off, asleep, hurt ---
	var hp_was: int = who.hp
	who.hp = maxi(1, who.hp_max / 4)
	pc.pos = who.pos + Vector2i(6, 0) if w.map.walkable(who.pos + Vector2i(6, 0)) else who.pos + Vector2i(0, 6)
	await _open(who, "ask")
	texts.append_array(_texts())
	var unwell: Array = m.sheet._pinned.find_children("*", "Label", true, false).filter(func(l): return _live(l) and l.has_meta("talk_unwell"))
	check("nothing_dropped", "what's wrong with them in the header, in red", not unwell.is_empty() and unwell[0].get_theme_color("font_color").is_equal_approx(m.Palette.DANGER), "")
	var call_b: Array = _tappable().filter(func(b): return String(b.text).begins_with("Call %s over" % who.name))
	check("nothing_dropped", "Call over on the Ask tab, further off", not call_b.is_empty(), "")
	var chat_far: Button = _chat()
	check("chat_over_the_tabs", "further off, Chat is greyed in its place (not folded away)", chat_far != null and chat_far.disabled and chat_far.is_visible_in_tree(), "")
	await _shot("talk130_far")
	who.hp = hp_was
	if spot != null:
		pc.pos = spot
	var act_was = who.action
	who.action = {"type": "sleep", "start": w.time}
	await _open(who, "ask")
	texts.append_array(_texts())
	var wake_b: Array = _texts().filter(func(t): return String(t).begins_with("Wake %s" % who.name))
	check("nothing_dropped", "Wake on the Ask tab, asleep", not wake_b.is_empty(), "")
	who.action = act_was

	# --- nothing dropped ---
	var all := "\n".join(PackedStringArray(texts))
	var want := ["Thinks of you", "About %s" % who.name, "What they need", "Their story", "As %s looks now" % who.name, "Ask what's new",
			"Give ", "Attack %s" % who.name, "Can't ask now", "Chat", "Call %s over" % who.name, "Wake %s" % who.name]
	if who.kind == "person" and m._knows_how_they_fight(who):
		want.append("Fights: ")
	if m._kin_known(int(who.id)):
		want.append("Everyone, with ages and homes")
	for t in want:
		check("nothing_dropped", "on some tab: \"%s\"" % t, all.find(t) >= 0, "")
	var note_line: String = m._talk_note(who, Social.opinion(w, who.id, pc.id))
	check("nothing_dropped", "who they are under their name: \"%s\"" % note_line, all.find(note_line) >= 0, "")
	# the asks the old sheet listed (Requests.options): each on the Ask tab, Chat over the tabs
	await _open(who, "ask")
	for f in m.sheet._rows.find_children("*", "Button", true, false):
		if f.has_meta("fold") and _live(f) and not f.has_meta("fold_open"):
			f.pressed.emit()
	await _frames(4)
	var ask_all := "\n".join(PackedStringArray(_texts()))
	for o in load("res://sim/systems/requests.gd").options(w, defs, pc, who):
		check("nothing_dropped", "the ask \"%s\" is on the sheet" % String(o[1]), ask_all.find(String(o[1])) >= 0, "")
	m.sheet.close()
	_end()


func _end() -> void:
	for sc in scen:
		print("SCENARIO %s: %s" % [sc, "PASS" if int(scen[sc]) == 0 else "FAIL (%d)" % int(scen[sc])])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
