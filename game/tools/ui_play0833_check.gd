extends SceneTree
## 0.83.3 on the real screen (the designer's playtest notes of 2026-12-11):
##  - no row's words or chips leave their button: the Cast list, the Stance sheet, Craft, Talk, and a
##    sheet of made-up heavy rows (a sub that wraps three lines, a spell's nine chips);
##  - the grounds' names over what is built, "<Village> Border" on the solid line and "<Village>
##    Influence" on the dotted line of its reach;
##  - the need arrows hold what they show (a reading that comes and goes never shows), food steady;
##  - "Ask to live at <place>" (not "Ask to stay at"), done only on a second tap; "Could I stay the
##    night?" a single tap still;
##  - the band's orders in one fold, the order in force in its words, what can't be ordered last;
##  - plans in ink under Craft, not Here;
##  - a shrine's sheet heads with its god's sign and name; a sign glows over it on the map;
##  - crows on a field take off when someone comes within a tile, and come back later.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_play0833_check.gd -- --world-dir DIR --no-new-world [--shots DIR]

const Magic := preload("res://sim/systems/magic.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Clock := preload("res://sim/core/clock.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Social := preload("res://sim/systems/social.gd")
const Commands := preload("res://sim/core/commands.gd")
const Orders := preload("res://sim/systems/orders.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Cal := preload("res://sim/systems/calligraphy.gd")
const Rows := preload("res://view/rows.gd")
const MapFx := preload("res://view/map_fx.gd")
const Main := preload("res://view/main.gd")
const Pictures := preload("res://view/pictures.gd")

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
	if n > 60000:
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


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b) and b.is_visible_in_tree())


func _sheet_text() -> String:
	var out := PackedStringArray()
	for c in m.sheet._rows.find_children("*", "", true, false):
		if _going(c):
			continue
		if c is Label or c is Button:
			out.append(c.text)
	return "\n".join(out)


func _open_folds() -> void:
	for b in _buttons():
		if b.has_meta("fold") and not bool(b.get_meta("fold_open", false)):
			b.pressed.emit()
			await _frames(1)
	await _frames(6)


## Every row on the sheet: nothing drawn in it ends outside it, its face needs no more height than
## it has, and no unclipped one-line label is wider than itself. "" when all fit.
func _overflow() -> String:
	var bad := []
	for b in _buttons():
		var r: Rect2 = b.get_global_rect()
		for c in b.find_children("*", "Control", true, false):
			if not c.is_visible_in_tree() or c.size.x <= 0.0:
				continue
			var cr: Rect2 = c.get_global_rect()
			if cr.end.y > r.end.y + 1.0 or cr.end.x > r.end.x + 1.0 or cr.position.y < r.position.y - 1.0:
				bad.append("%s: %s%s ends at (%.0f, %.0f), the row at (%.0f, %.0f)" % [String(b.text).left(40), c.get_class(), (" '%s'" % c.text.left(20)) if c is Label else "", cr.end.x, cr.end.y, r.end.x, r.end.y])
				break
			if c is Label and not c.clip_text and c.autowrap_mode == TextServer.AUTOWRAP_OFF and c.text != "":
				var wide: float = c.get_theme_font("font").get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x
				if wide > c.size.x + 1.0:
					bad.append("%s: '%s' is %.0f wide in %.0f" % [String(b.text).left(40), c.text.left(20), wide, c.size.x])
					break
		for face in b.get_children():
			if face is Container and face.visible and face.get_combined_minimum_size().y > b.size.y + 1.0:
				bad.append("%s: its face needs %.0f, the row is %.0f" % [String(b.text).left(40), face.get_combined_minimum_size().y, b.size.y])
	return "; ".join(bad)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(10)
	if m.sheet.visible:
		m.sheet.close()
	if m.season_card.visible:
		m.season_card.hide()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for k in defs.ids("needs"):
		pc.needs[k] = 100.0
	await _fit(w, defs, pc)
	await _borders(w, defs, pc)
	_trend()
	await _live_here(w, defs, pc)
	await _orders(w, defs, pc)
	await _plans(w, defs, pc)
	await _shrine(w, defs, pc)
	await _crows(w, defs, pc)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- 1: nothing leaves its button ------------------------------------------------------------------

func _fit(w, defs, pc) -> void:
	pc.skills["magic"] = 12.0
	for sp in defs.ids("spells"):
		var sd: Dictionary = defs.get_def("spells", sp)
		if not bool(sd.get("requires_art", false)) and not sp in pc.spells:
			Magic.learn(w, defs, pc, sp)
	m._open_magic()
	await _frames(8)
	await _open_folds()
	var cast := _buttons().size()
	check("the Cast list: every spell's row", cast >= 10, "%d rows" % cast)
	var o := _overflow()
	check("the Cast list: no row's words or chips leave it", o == "", o)
	await _shot("play0833_cast")
	m._open_stance()
	await _frames(8)
	o = _overflow()
	check("the Stance sheet: no row's lines run off its foot", o == "", o)
	await _shot("play0833_stance")
	m._open_craft()
	await _frames(8)
	await _open_folds()
	o = _overflow()
	check("Craft: no row's words leave it", o == "", o)
	# heavy rows made up for the purpose: a sub that wraps, a gist and a why; nine chips, some words
	m.sheet.open("Heavy rows")
	var long_sub := "Close on the most dangerous enemy and never give ground. Risk above half steadies the nerve, a bonus on the morale roll."
	m.sheet.next_gist = "A gist line that is long enough to wrap onto a second line on a narrow phone, as some do."
	m.sheet.action("Aggressive, with a long title that will not fit on the line at all", long_sub, true, func(): pass)
	m.sheet.action("Greyed, with a reason", long_sub, false, func(): pass)
	var chips := []
	for word in ["−11", "+1 armour 3 tiles", "−11/hr", "Wide bulwark", "Steadfast", "Deep glow", "×12", "4hr", "Long light"]:
		chips.append({"id": "rest", "text": word})
	m.sheet.compact({"icon": Pictures.of(defs, "spell:ward"), "words": "Bulwark", "time": "45min", "chips": chips, "sub": long_sub, "act": func(): pass})
	m.sheet.compact({"icon": Pictures.of(defs, "spell:ward"), "words": "Bulwark held back", "chips": chips, "enabled": false, "sub": long_sub, "act": func(): pass})
	m.sheet.fit()
	await _frames(10)
	o = _overflow()
	check("made-up heavy rows: nothing leaves its button", o == "", o)
	var tall := 0.0
	for b in _buttons():
		if String(b.text).begins_with("Bulwark"):
			tall = maxf(tall, b.size.y)
	check("...nine chips wrap, and their row grows to them", tall > Rows.THREE_LINE_H, "%.0f" % tall)
	await _shot("play0833_heavy")
	m.sheet.close()
	await _frames(4)


# --- 2, 3: the grounds' names ----------------------------------------------------------------------

func _borders(w, defs, pc) -> void:
	var mv = m.map_view
	var home := Places.home_id(w, pc)
	var pe = w.entities[w.place_ids[home]]
	if not pe.ai.has(Culture.KEY):
		pe.ai[Culture.KEY] = {}
	pe.ai[Culture.KEY]["r"] = 6   # (a reach, so the home has a dotted line too)
	Culture.touch()   # (0.96: the shown border is kept until a reach changes: say it has)
	var a: Rect2i = Places.area(w, home)
	var was: Vector2i = pc.pos
	pc.pos = Vector2i(a.get_center().x, a.position.y + 2)   # (near the top edge: both lines in sight)
	Tiers.update(w, defs)
	m._refresh_hud()
	await _frames(20)
	mv._refresh_home_line()
	mv._home_line.queue_redraw()
	mv._area_names.queue_redraw()
	await _frames(6)
	var label := Places.label(w, home)
	var texts: Array = mv.area_labels.map(func(x): return String(x.text))
	check("the ground's line reads \"%s Border\"" % label, texts.has(label + " Border"), str(texts))
	check("its dotted reach reads \"%s Influence\"" % label, texts.has(label + " Influence"), str(texts))
	check("no name is the bare village's any more", not texts.has(label), str(texts))
	check("the names are drawn over what is built (a layer after it)", mv._area_names.get_index() > mv._built.get_index() and mv._area_names.z_index >= mv._built.z_index,
			"%d %d" % [mv._area_names.get_index(), mv._built.get_index()])
	check("...and under the people", mv._area_names.get_index() < mv._people_root.get_index(), "")
	await _shot("play0833_borders")
	pc.pos = was
	pe.ai[Culture.KEY].erase("r")
	Tiers.update(w, defs)
	m._refresh_hud()
	await _frames(10)


# --- 4: the need arrows hold --------------------------------------------------------------------

func _trend() -> void:
	check("food and water are steady, as rest is", Main.TREND_STEADY.has("food") and Main.TREND_STEADY.has("water"), str(Main.TREND_STEADY))
	var held := []
	var shown := []
	var t := 1000
	for k in 12:   # a reading that comes and goes each game minute
		shown.append(Main._trend_held(held, -1 if k % 2 == 0 else 0, t))
		t += 60
	check("a reading that comes and goes never shows: the arrow stays", shown.all(func(x): return x == -1), str(shown))
	var s2 := []
	for k in 6:   # then it rises and stays up
		s2.append(Main._trend_held(held, 1, t))
		t += 60
	check("a reading that stands TREND_HOLD shows", s2[0] == -1 and s2[-1] == 1, str(s2))


# --- 5: Ask to live at, a second tap ------------------------------------------------------------

func _live_here(w, defs, pc) -> void:
	var home := Places.home_id(w, pc)
	var away := ""
	for pid in w.place_ids:
		if String(pid) != home and not Places.members(w, String(pid)).is_empty() and not String(pid).begins_with("group"):
			away = String(pid)
			break
	check("a village of others to ask", away != "")
	if away == "":
		return
	var them = Chronicle._new_adult(w, defs, "Tamsa", w.time - 30 * Clock.year_seconds(defs.config.calendar), away)
	them.ai["offered_at"] = 1 << 40
	Social.shift(w, them.id, pc.id, 60.0 - Social.opinion(w, them.id, pc.id))
	Tiers.update(w, defs)
	if them.tier != 1:
		Tiers.promote(w, defs, them)
	them.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	them.action = null
	m._open_talk(them)
	await _frames(8)
	var row: Button = null
	var night: Button = null
	for b in _buttons():
		if String(b.text).begins_with("Ask to live at"):
			row = b
		if String(b.text).begins_with("Could I stay the night"):
			night = b
	check("Talk: \"Ask to live at %s\"" % Places.mid(w, away), row != null and String(row.text) == "Ask to live at %s" % Places.mid(w, away), _sheet_text().left(600))
	check("...no \"Ask to stay at\"", not _sheet_text().contains("Ask to stay at"), "")
	if night != null:
		check("\"Could I stay the night?\" is a single tap still", not night.has_meta("sure"), "")
	if row == null:
		return
	check("it wants a second tap", row.has_meta("sure"), "")
	var events: int = w.events.size()
	row.pressed.emit()
	await _frames(3)
	check("the first tap only arms it", Rows.armed(row) and w.events.size() == events and Places.home_id(w, pc) == home, "%s %d %d" % [Rows.armed(row), w.events.size(), events])
	check("...and it says so", String(row.text).ends_with("Tap again"), String(row.text))
	await _shot("play0833_live_here")
	row.pressed.emit()
	await _frames(4)
	var asked := false
	for i in range(events, w.events.size()):
		if String(w.events[i].kind) == "reply":
			asked = true
	check("the second tap asks", asked, "%d -> %d" % [events, w.events.size()])
	if Places.home_id(w, pc) != home:   # (a yes: put the player back home for what follows)
		for b in Social.bonds_of(w, pc.id, "home"):
			Social.end(w, b, "moved")
		Social.form(w, "home", pc.id, w.place_ids[home])
	them.alive = false
	if m.sheet.visible:
		m.sheet.close()
	await _frames(4)


# --- 6: the band's orders in a fold -------------------------------------------------------------

func _orders(w, defs, pc) -> void:
	var home := Places.home_id(w, pc)
	var band := []
	for nm in ["Rue", "Saul"]:
		var e = Chronicle._new_adult(w, defs, nm, w.time - 28 * Clock.year_seconds(defs.config.calendar), home)
		e.ai["traits"] = ["bold", "steady"]
		e.ai["offered_at"] = 1 << 40
		Social.shift(w, e.id, pc.id, 60.0 - Social.opinion(w, e.id, pc.id))
		Inventory.add(e.inventory, "tent", 1)
		w.ledger_change("tent", 1)
		band.append(e)
	Tiers.update(w, defs)
	for e in band:
		if e.tier != 1:
			Tiers.promote(w, defs, e)
		e.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		e.action = null
	# (1.2: each step's answer kept for the message. A run on rel120 failed here once with "Set what
	# you're going to do first." and four runs after could not repeat it: the screen founds a world on
	# a fresh random seed each run, so a world where the trip isn't set says why next time)
	var said := ["trip_set: " + Commands.apply(w, defs, {"type": "trip_set", "k": "patrol", "to": "home"})]
	for e in band:
		said.append("ask_join %s: %s" % [e.name, Commands.apply(w, defs, {"type": "ask_join", "of": e.id})])
	var err: String = Commands.apply(w, defs, {"type": "set_out"})
	check("out with a band", err == "" and Orders.following(w, pc).size() == 2, "%s (%s; world seed %d, the player %s at %s, sally %s)" % [err, "; ".join(said), int(w.world_seed), pc.name, pc.pos, pc.ai.has("sally")])
	m._open_band()
	await _frames(8)
	var fold: Button = null
	for b in _buttons():
		if b.has_meta("fold") and String(b.text).begins_with("Orders · "):
			fold = b
	check("the orders are one fold, the order in force in its words", fold != null and String(fold.text) == "Orders · Follow me", _sheet_text().left(500))
	if fold == null:
		return
	var box: Control = fold.get_parent().get_child(fold.get_index() + 1)
	var shut_rows := _buttons().filter(func(b): return String(b.text) in ["Make camp here", "Break camp", "Free time", "Wait here"])
	check("...collapsed: no order row shows until it is opened", shut_rows.is_empty() and not box.visible, str(shut_rows.map(func(b): return b.text)))
	await _shot("play0833_orders_shut")
	fold.pressed.emit()
	await _frames(6)
	var order := []
	for b in box.find_children("*", "Button", true, false):
		if b.has_meta("compact"):
			order.append([String(b.text), not b.disabled])
	var shown_n: int = Orders.ORDERS.size() - (0 if Orders.raiding(m.world, m.world.pc_entity()) else 1)   # 1.3 (band_raze): burning is only a raiding band's order
	check("open: all the orders in it", order.size() == shown_n, str(order))   # 0.84: seven (Take to the boats)
	check("...the order in force first", not order.is_empty() and order[0][0] == "Follow me", str(order))
	var first_cant := order.size()
	for i in order.size():
		if not order[i][1]:
			first_cant = i
			break
	check("...what can't be ordered now at the foot", order.slice(first_cant).all(func(x): return not x[1]) and first_cant < order.size(), str(order))
	await _shot("play0833_orders_open")
	Commands.apply(w, defs, {"type": "recall"})
	for e in band:
		e.alive = false
	m.sheet.close()
	await _frames(4)


# --- 7: plans under Craft -----------------------------------------------------------------------

func _plans(w, defs, pc) -> void:
	pc.skills["calligraphy"] = 20.0
	Inventory.add(pc.inventory, "paper", 2)
	w.ledger_change("paper", 2)
	Inventory.add(pc.inventory, "ink", 2)
	w.ledger_change("ink", 2)
	Inventory.add(pc.inventory, Cal.ITEM, 1, 0.0, 0, Inventory.NO_EN, "structure:forge")
	w.ledger_change(Cal.ITEM, 1)
	m._open_build_list()   # (1.5, written_plans_tabs: a building's plan is read under Build)
	await _frames(8)
	var t := _sheet_text()
	check("Build: a plan to read", t.contains("Read: " + Cal.thing_words(defs, "structure:forge")), t.left(600))
	m._open_craft()
	await _frames(8)
	t = _sheet_text()
	check("Craft: Write a plan", t.contains("Write a plan"), t.left(600))
	m.sheet._scroll.scroll_vertical = 100000
	await _shot("play0833_craft_plans")
	m._open_do()
	await _frames(8)
	t = _sheet_text()
	check("Here: no plans any more", not t.contains("Write a plan") and not t.contains("Read: "), t.left(600))
	m.sheet.close()
	await _frames(4)


# --- 9: the shrine's god ------------------------------------------------------------------------

func _shrine(w, defs, pc) -> void:
	var at := Vector2i(-1, -1)
	for r in range(2, 8):
		for p in [pc.pos + Vector2i(r, -1), pc.pos + Vector2i(-r, -1), pc.pos + Vector2i(0, -r)]:
			if w.map.walkable(p) and w.structure_at(p) == null:
				at = p
				break
		if at.x >= 0:
			break
	check("room for a shrine near", at.x >= 0)
	if at.x < 0:
		return
	var s = w.add_structure(defs, "god_shrine", at)
	s["god"] = "sower"
	m.map_view.draw_built()
	await _frames(10)
	m._open_building(s)
	await _frames(8)
	var head: Control = null
	for c in m.sheet._rows.find_children("*", "HBoxContainer", true, false):
		if c.has_meta("god_header"):
			head = c
	check("the shrine's sheet heads with its god", head != null and String(head.get_meta("god_header")) == "sower", _sheet_text().left(300))
	if head != null:
		var pic: TextureRect = null
		var name_l: Label = null
		for c in head.find_children("*", "", true, false):
			if c is TextureRect:
				pic = c
			if c is Label and c.has_meta("god_name"):
				name_l = c
		check("...its card, big", pic != null and pic.texture != null and pic.size.x >= 56.0 and pic.size.y >= 80.0, "%s" % [pic.size if pic != null else null])   # 0.84.1: the god's card (56 x 80), was its 68 px sign
		check("...and its name", name_l != null and name_l.text == "The Sower", name_l.text if name_l != null else "")
		check("...at the top of the sheet", m.sheet._rows.get_child(0) == head or head.get_index() == 0, "%d" % head.get_index())
	await _shot("play0833_shrine_sheet")
	m.sheet.close()
	await _frames(10)
	check("a sign glows over the shrine on the map", int(m.map_view._fx.shrine_signs_drawn) >= 1, "%d" % int(m.map_view._fx.shrine_signs_drawn))
	await _shot("play0833_shrine_map")


# --- 8: the crows -------------------------------------------------------------------------------

func _crows(w, defs, pc) -> void:
	var cal: Dictionary = defs.config.calendar
	if Clock.season(w.time, cal) == "summer":
		w.time += Clock.DAY * 30   # (crows keep off the fields in summer)
	var guard := 0
	while Clock.daylight(w.time, cal) <= 0.7 and guard < 200:
		w.time += 600
		guard += 1
	var field = null
	for st in w.structures:
		if String(st.type) == "field" and MapFx._hash(int(st.pos[0]), int(st.pos[1])) % 3 != 0:
			field = st
			break
	check("a field with crows on it", field != null and Clock.season(w.time, cal) != "summer")
	if field == null:
		return
	var fx = m.map_view._fx
	var key: int = int(field.id) * 4
	var near := Vector2i(int(field.pos[0]) + 1, int(field.pos[1]) - 3)
	pc.pos = near
	Tiers.update(w, defs)
	m._refresh_hud()
	await _frames(40)
	check("crows on the ground while nobody is near", not fx.crow_off(key), "")
	pc.pos = Vector2i(int(field.pos[0]) + 1, int(field.pos[1]) + 1)   # (within a tile of every crow's spot)
	m._refresh_hud()
	await _frames(30)
	check("someone within a tile: the crows take off", fx.crow_off(key) and fx.crows_taken_off >= 1, "%d" % fx.crows_taken_off)
	await _frames(20)
	await _shot("play0833_crows")
	pc.pos = near
	m._refresh_hud()
	fx._crow_off[key][2] = fx._t - 1.0   # (as if its time away were up)
	await _frames(int(MapFx.CROW_FLY * 60.0) + 30)   # (its take-off flown first)
	check("...and come back once nobody is near", fx._crow_off.has(key) and bool(fx._crow_off[key][3]), str(fx._crow_off.get(key)))
	await _frames(int(MapFx.CROW_FLY * 60.0) + 30)
	check("...landed again", not fx.crow_off(key), str(fx._crow_off.get(key)))
