extends SceneTree
## 0.60 (small fixes from the lead's 0.59.0 playtest), on the real screen, headless, on any world
## (an empty dir founds one; a copy of a played world as world.json too):
##  1. the season card's year is the top bar's year (Clock.year, no "+ 1").
##  2. Need you's "How you come to know" ends with one chevron.
##  3. "The hermitage" reads "the hermitage" mid-sentence (Talk rows, services, a goat's refusal,
##     a door), and stays "The hermitage" as a label.
##  4. another household's plan can't be cancelled (no row, and the command refuses it); one the
##     player laid there, or one at home, can.
##  5. names on the map are drawn over every sprite (z), still unshaded by the night.
##  6. the Trade sheet's row stays under the finger after the first + (the table's pictures
##     appearing above it).
##  7. the away card merges repeated deeds ("finished 2 drying racks").
##  5b. names stay on the map's canvas (under every HUD and sheet layer) and are hidden where
##     they would show in the HUD's gaps (over the Do button).
##  8. the Talk sheet's Next chip: nothing while asleep, and no "has something to ask" once the
##     offer is answered.
## 10. the folded map's zoom label is wholly visible, left of the − button.
## 11. a lesson's xp whispers: one a skill at most every 1.5 s, the gains summed.
## 12. the hunger hint says what Eat would find, else where food is at home.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_fix060_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Clock := preload("res://sim/core/clock.gd")
const R := preload("res://tools/ui_rows065.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Services := preload("res://sim/systems/services.gd")
const AwaySummary := preload("res://view/away_summary.gd")

var m
var n := 0
var failed := 0
var trade_y := -1.0
var trade_key := ""
var trade_who = null


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	var w = m.world
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			_year()
		8:
			if m.season_card.visible:
				m.season_card.hide()
			_chevron()
			_away()
			_next_chip()
			_names_z()
			_hermitage()
		10:
			_plans()
		14:
			_trade_open()
		20:
			_trade_tap()
		30:
			_trade_after()
			m.minimap.toggle()
		32:
			m.minimap.zoom_by(4.0)
		34:
			_zoom_label()
			m.minimap.toggle()
			_xp_whispers()
			_names_band_setup()
		38:
			_names_band()
			_eat_hint()
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _who(name: String):
	var w = m.world
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.name == name:
			return e
	return null


func _of_place(place: String):
	var all: Array = Places.members(m.world, place)
	for e in all:
		if e.id != m.world.pc and e.alive:
			return e
	return null


func _beside(b) -> void:
	var w = m.world
	var pc = w.pc_entity()
	b.action = null
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.map.walkable(b.pos + d) and w.structure_at(b.pos + d) == null:
			pc.pos = b.pos + d
			break
	pc.action = null


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ¶ ".join(out)


## Each "The hermitage" in `t` that follows a word mid-sentence ("at The hermitage").
func _mid_capitals(t: String, label: String) -> Array:
	var out := []
	var at := t.find(label)
	while at >= 0:
		var before := t.substr(maxi(0, at - 12), mini(at, 12))
		var tail := before.strip_edges(false, true)
		if before.ends_with(" ") and tail != "" and not tail[tail.length() - 1] in ".:!?¶\"(·":   # (after " · " it is a heading)
			out.append(t.substr(maxi(0, at - 20), 20 + label.length()))
		at = t.find(label, at + 1)
	return out


# --- 1 -------------------------------------------------------------------------------------------

func _year() -> void:
	var w = m.world
	var cal: Dictionary = m.defs.config.calendar
	var year_days := Clock.year_days(cal)
	var y := Clock.year(w.time, cal)
	w.time = y * year_days * Clock.DAY + 63 * Clock.MINUTE   # the first day of next year's spring, 01:03
	m._season_seen = "winter"
	m._season_watch()
	var sub: String = m.season_card._sub.text
	var bar: String = m._date_words()
	var want := "Year %d" % Clock.year(w.time, cal)
	check("1: the season card shows (%s)" % m.season_card._title.text, m.season_card.visible and "Spring" in String(m.season_card._title.text), "")
	check("1: the card's year is the top bar's (%s / %s)" % [sub, bar], sub.begins_with(want + " ") and bar.ends_with(want), "want %s" % want)


# --- 2 -------------------------------------------------------------------------------------------

func _chevron() -> void:
	m._open_need_you()
	var t := _sheet_text()
	var i := t.find("How you come to know")
	var line := t.substr(i, t.find("¶", i) - i if t.find("¶", i) > i else 40) if i >= 0 else ""
	check("2: Need you says how you come to know", i >= 0, t.substr(0, 300))
	check("2: with one chevron (%s)" % line.strip_edges(), line.count("›") == 1, line)
	m.sheet.close()


# --- 3 -------------------------------------------------------------------------------------------

func _hermitage() -> void:
	var w = m.world
	var defs = m.defs
	if not w.place_ids.has("hermitage"):
		check("3: (no hermitage in this world)", true)
		return
	check("3: its label is \"The hermitage\", mid-sentence \"the hermitage\"", Places.label(w, "hermitage") == "The hermitage" and _pl().mid(w, "hermitage") == "the hermitage",
			"%s / %s" % [Places.label(w, "hermitage"), _pl().mid(w, "hermitage")])
	check("3: a name without \"The\" is as it was", _pl().mid(w, "brackenford") == Places.label(w, "brackenford"), _pl().mid(w, "brackenford"))
	var maud = _of_place("hermitage")
	if maud == null:
		check("3: (nobody lives at the hermitage)", true)
		return
	var pc = w.pc_entity()
	Social.shift(w, maud.id, pc.id, 40.0 - Social.opinion(w, maud.id, pc.id))
	_beside(maud)
	var rows := Requests.options(w, defs, pc, maud)
	var texts := rows.map(func(r): return String(r[1]))
	var stay := texts.filter(func(s): return s.begins_with("Ask to live at"))
	check("3: Talk: \"Ask to live at the hermitage\"", stay.size() == 1 and stay[0] == "Ask to live at the hermitage", "%s" % [texts])
	m._open_talk(maud)
	var t := _sheet_text()
	m.sheet.close()
	m._open_services(maud.id)
	t += " ¶ " + _sheet_text()
	m.sheet.close()
	var bad := _mid_capitals(t, "The hermitage")
	check("3: Talk and services never say \"The hermitage\" mid-sentence", bad.is_empty(), "%s" % [bad])
	check("3: services: \"... says what the hermitage needs now\"", "says what the hermitage needs now" in t or not "needs now" in t, t.substr(0, 400))
	var hut = null
	for s in w.structures:
		if int(defs.get_def("structures", s.type).get("capacity", 0)) > 0 and String(_hosp_place(s)) == "hermitage":
			hut = s
			break
	if hut != null:
		var words := Doors.whose_words(w, defs, hut)
		check("3: a door: \"%s\"" % words, not words.begins_with("The hermitage"), words)
	var why := Services.nothing_words(w, "smith", "hermitage")
	check("3: a sentence that starts with it keeps the capital (%s)" % why.substr(0, 30), why.begins_with("The hermitage"), why)


## (looked up when called: the checks run against code from before these fixes too)
func _pl():
	return load("res://sim/systems/places.gd")


func _bu():
	return load("res://sim/systems/building.gd")


func _hosp_place(s) -> String:
	return String(load("res://sim/systems/hospitality.gd").place_of(m.world, s))


# --- 4 -------------------------------------------------------------------------------------------

func _plans() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var place := "hermitage" if w.place_ids.has("hermitage") and not Places.members(w, "hermitage").is_empty() else "brackenford"
	if Places.home_id(w, pc) == place or Places.members(w, place).is_empty():
		check("4: (no other village to try)", true)
		return
	var site := _site(Places.area(w, place), "drying_rack")
	if site == Vector2i(-1, -1):
		check("4: (no ground for a plan at %s)" % place, true)
		return
	var n0: int = w.plans.size()
	var why: String = Building.place(w, defs, "drying_rack", site)   # theirs: laid by nobody the player knows
	var pl = w.plans[-1] if w.plans.size() > n0 else null
	check("4: a plan of %s's laid" % place, why == "" and pl != null, why)
	if pl == null:
		return
	pc.pos = site + Vector2i(0, -1) if w.map.walkable(site + Vector2i(0, -1)) else site + Vector2i(-1, 0)
	pc.action = null
	m._open_do()
	var t := _sheet_text()
	var theirs = _work_on("Work on drying rack")   # 0.65 (phase 2): a compact row a plan, × at its end to cancel it
	check("4: Do → Here shows their plan", theirs != null, t.substr(0, 300))
	check("4: and no cancel (×) on it", theirs != null and R.side_of(theirs) == null, t.substr(0, 600))
	m.sheet.close()
	var err: String = m._apply({"type": "cancel_plan", "plan": int(pl.id)})
	check("4: the command refuses it (%s)" % err, err != "" and Building.get_plan(w, int(pl.id)) != null, err)
	w.plans.erase(pl)
	# One the player laid there is theirs to cancel.
	var e2: String = m._apply({"type": "place_plan", "structure": "drying_rack", "x": site.x, "y": site.y})
	if e2 == "":
		var mine = w.plans[-1]
		m._open_do()
		t = _sheet_text()
		var wo = _work_on("Work on drying rack")
		var x = R.side_of(wo)
		var lines: Array = m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("compact_line") and not h.is_queued_for_deletion()).map(func(h): return String(h.get_meta("compact_line")))
		m.sheet.close()
		check("4: a plan the player laid there offers Cancel (×)", x != null and String(x.text) == "×", "row %s, lines %s, refusal '%s'" % [wo.text if wo != null else "none", lines, Building.cancel_refusal(w, pc, mine)])
		var e3: String = m._apply({"type": "cancel_plan", "plan": int(mine.id)})
		check("4: and cancels", e3 == "" and Building.get_plan(w, int(mine.id)) == null, e3)
	else:
		check("4: (the player can't lay a drying rack here: %s)" % e2, true)
	# One at the player's own home is theirs too, whoever laid it.
	var home := Places.home_id(w, pc)
	if home != "":
		var hs := _site(Places.area(w, home), "drying_rack")
		if hs != Vector2i(-1, -1) and Building.place(w, defs, "drying_rack", hs) == "":
			var ours = w.plans[-1]
			check("4: a plan at home may be cancelled", _bu().cancel_refusal(w, pc, ours) == "", _bu().cancel_refusal(w, pc, ours))
			w.plans.erase(ours)


func _site(area: Rect2i, type: String) -> Vector2i:
	var w = m.world
	for y in range(area.position.y + 1, area.end.y - 2):
		for x in range(area.position.x + 1, area.end.x - 2):
			var p := Vector2i(x, y)
			if Building.placement_problem(w, m.defs, type, p) == "" and w.map.walkable(p + Vector2i(0, -1)) and w.structure_at(p + Vector2i(0, -1)) == null \
					and Building.plan_at(w, m.defs, p + Vector2i(0, -1)) == null:
				return p
	return Vector2i(-1, -1)


# --- 5 -------------------------------------------------------------------------------------------

func _z(c: CanvasItem) -> int:
	var z := 0
	var nd: Node = c
	while nd is CanvasItem:
		z += (nd as CanvasItem).z_index
		if not (nd as CanvasItem).z_as_relative:
			break
		nd = nd.get_parent()
	return z


func _names_z() -> void:
	var mv = m.map_view
	var top_sprite: int = -1000000
	var parts: Array = [mv._pc]
	for id in mv._people:
		parts.append(mv._people[id])
	for c in mv._built.get_children():
		if c is Sprite2D:
			parts.append(c)
	for s in parts:
		top_sprite = maxi(top_sprite, _z(s))
	var low_name: int = 1000000
	var labels: Array = mv._labels.values()
	labels.append(mv._pc_label)
	for l in labels:
		low_name = mini(low_name, _z(l))
	check("5: every name is drawn over every sprite (names z %d, sprites up to z %d; %d names, %d sprites)" % [low_name, top_sprite, labels.size(), parts.size()],
			low_name > top_sprite, "")
	var lit := labels.filter(func(l): return not (l.material is CanvasItemMaterial and l.material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED))
	check("5: and still not dimmed by the night (unshaded, as before)", lit.is_empty(), "%d shaded" % lit.size())


# --- 6 -------------------------------------------------------------------------------------------

func _trade_open() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var who = _who("Orrin")
	if who == null:
		for e in w.living_people():
			if e.id != w.pc and e.kind == "person" and not e.hostile and Places.home_id(w, e) != Places.home_id(w, pc):
				who = e
				break
	trade_who = who
	for item in ["turnip", "thatch", "berries", "poles", "roots", "firewood"]:
		if m.defs.has("items", item):
			Inventory.add(pc.inventory, item, 6)
			w.ledger_change(item, 6)
	_beside(who)
	m._trade = {}
	m._open_trade(who)


func _plus_rows() -> Array:
	var out := []
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_queued_for_deletion() or not b.is_visible_in_tree() or String(b.text) != "+":
			continue
		var key := ""
		for c in b.get_parent().get_children():
			if c is Label and not c.has_meta("count"):   # (0.62: the count between − and + is a label of its own)
				key = String(c.text).get_slice(" ×", 0) + "|+"
		out.append([key, b])
	return out


func _trade_tap() -> void:
	var rows := _plus_rows()
	check("6: the Trade sheet lists rows with + (%d)" % rows.size(), rows.size() >= 3, "")
	if rows.size() < 3:
		return
	var seen: Rect2 = m.sheet._scroll.get_global_rect()
	rows = rows.filter(func(r): return seen.encloses(r[1].get_global_rect()))   # (on the screen: a thumb can reach it)
	check("6: and %d of them on the screen" % rows.size(), rows.size() >= 2, "")
	if rows.size() < 2:
		return
	var pick = rows[mini(2, rows.size() - 1)]   # a row with others above it
	for r in rows:
		if String(r[0]).begins_with("Turnip"):
			pick = r
			break
	trade_key = String(pick[0])
	var b: Button = pick[1]
	trade_y = b.get_global_rect().position.y
	b.button_down.emit()
	b.pressed.emit()


func _trade_after() -> void:
	if trade_key == "":
		return
	var t := _sheet_text()
	check("6: the + put it on the table (the pictures above the rows)", "you give" in t.to_lower(), t.substr(0, 300))
	var now := -1.0
	for r in _plus_rows():   # (0.62: a thing on both sides of the table is two rows: the one nearest where it was)
		if String(r[0]) == trade_key and (now < 0.0 or absf(r[1].get_global_rect().position.y - trade_y) < absf(now - trade_y)):
			now = r[1].get_global_rect().position.y
	check("6: the row tapped (%s) is still under the finger: y %.0f -> %.0f" % [trade_key, trade_y, now], now >= 0.0 and absf(now - trade_y) <= 2.0, "")
	m.sheet.close()
	m._trade = {}


# --- 7 -------------------------------------------------------------------------------------------

func _away() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var mate = null
	for e in Places.members(w, home):
		if e.id != w.pc:
			mate = e
			break
	if mate == null or home == "":
		check("7: (no housemate)", true)
		return
	var since: int = w.time
	w.record("built", [mate.id], {"type": "drying_rack"})
	w.record("built", [mate.id], {"type": "drying_rack"})
	w.record("built", [mate.id], {"type": "campfire"} if m.defs.has("structures", "campfire") else {"type": "drying_rack"})
	var lines := "\n".join(AwaySummary.lines(w, m.defs, since))
	check("7: repeated deeds are merged (\"finished 2 drying racks\")", "finished 2 drying racks" in lines or "finished 3 drying racks" in lines, lines)
	check("7: and not said twice", not "finished the drying rack, finished the drying rack" in lines, lines)


# --- 8 -------------------------------------------------------------------------------------------

func _chips(e) -> Array:
	return m._insight(e, 50.0).map(func(r): return String(r[2]))


func _next_chip() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var e = null
	for o in w.living_people():
		if o.id != w.pc and o.kind == "person" and not o.hostile and o.pos != null:
			e = o
			break
	if e == null:
		check("8: (nobody to look at)", true)
		return
	var was_action = e.action
	e.ai["goal"] = "offer"
	e.ai["offered_at"] = w.time   # made, and answered (no offer stands)
	pc.ai.erase("offer")
	var c := _chips(e)
	check("8: an offer answered: no \"Next: has something to ask\"", not c.any(func(s): return "has something to ask" in s), "%s" % [c])
	pc.ai["offer"] = {"from": e.id, "what": "teach", "t": w.time, "until": w.time + 3600}
	c = _chips(e)
	check("8: an offer made and not yet answered: it still shows", c.any(func(s): return "has something to ask" in s), "%s" % [c])
	pc.ai.erase("offer")
	e.ai["goal"] = "sleep"
	e.action = {"type": "sleep", "until": w.time + 6 * 3600}
	c = _chips(e)
	check("8: asleep: \"Asleep\" and no Next chip", c.any(func(s): return s == "Asleep") and not c.any(func(s): return s.begins_with("Next:")), "%s" % [c])
	e.action = was_action
	e.ai.erase("goal")


# --- 10 ------------------------------------------------------------------------------------------

func _zoom_label() -> void:
	var mm = m.minimap
	var l: Label = mm._zoom_label
	var minus = null
	for c in l.get_parent().get_children():
		if c is Button and String(c.text) == "−":
			minus = c
	var lr: Rect2 = l.get_global_rect()
	var text_w: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	check("10: the folded map's zoom says %s" % l.text, l.text == "×4", l.text)
	check("10: its box is as wide as its words (%.0f for %.0f) and ends before the − (%.0f / %.0f)" % [lr.size.x, text_w, lr.end.x, minus.get_global_rect().position.x if minus else -1.0],
			minus != null and lr.size.x + 0.5 >= text_w and lr.end.x <= minus.get_global_rect().position.x + 0.5 and l.get_line_count() == 1, "")


# --- 5b ------------------------------------------------------------------------------------------

var band_who = null
var band_dy := -1

func _names_band_setup() -> void:
	var w = m.world
	var pc = w.pc_entity()
	for e in w.living_people():
		if e.id != w.pc and e.kind == "person" and not e.hostile and e.pos != null and e.tier == 1:
			band_who = e
			break
	if band_who == null:
		return
	band_who.action = null
	band_dy = -1
	var mv = m.map_view
	var band: Vector2 = m.hud.map_band()
	var ct: Transform2D = mv.get_canvas_transform()
	# the first tile below the player whose name (over the head) would reach into the bottom block
	for dy in range(1, 40):
		var top_y: float = (ct * ((Vector2(pc.pos + Vector2i(0, dy)) + Vector2(0.5, 0.5)) * mv.T + Vector2(0, mv.LABEL_TOP))).y
		if top_y + 2.0 > band.y:
			band_dy = dy
			break
	if band_dy > 0:
		band_who.pos = pc.pos + Vector2i(0, band_dy)
		for o in w.living_people():   # (nobody else near them to take the line)
			if o != band_who and o.id != w.pc and o.pos != null and (o.pos - band_who.pos).length() < 6.0:
				o.pos = pc.pos + Vector2i(30, 30)
		mv._laid_frame = -100


func _names_band() -> void:
	var mv = m.map_view
	var l: Label = mv._labels.values()[0]
	check("5b: names are on the map's canvas (layer 0)", l.get_canvas_layer_node() == null, "")
	var layers := []
	for c in m.get_children():
		if c is CanvasLayer:
			layers.append(c.layer)
	check("5b: every HUD, sheet and card layer is over it (%s)" % [layers], not layers.is_empty() and layers.all(func(x): return x >= 1)
			and m.sheet.get_canvas_layer_node() != null and m.hud.get_canvas_layer_node() != null, "")
	if band_who == null or band_dy < 0:
		check("5b: (nobody to stand at the HUD's edge)", true)
		return
	var bl: Label = mv._labels.get(band_who.id)
	var band: Vector2 = m.hud.map_band()
	check("5b: the map band is under the top bar and over the bottom block (%s)" % [band], band.x > 0.0 and band.y < m.get_viewport().get_visible_rect().size.y and band.y > band.x, "")
	check("5b: a name that would show over the bottom block (%s, %d below) is hidden there" % [band_who.name, band_dy],
			bl != null and bl.visible and bl.self_modulate.a == 0.0 and mv.names_clipped >= 1, "visible %s alpha %.1f clipped %d" % [bl.visible if bl else false, bl.self_modulate.a if bl else -1.0, mv.names_clipped])
	band_who.pos = m.world.pc_entity().pos + Vector2i(2, 0)
	mv._laid_frame = -100
	mv.refresh()
	check("5b: and shows again on the open map", bl.visible and bl.self_modulate.a == 1.0, "visible %s alpha %.1f" % [bl.visible, bl.self_modulate.a])


# --- 11 ------------------------------------------------------------------------------------------

func _xp_whispers() -> void:
	var pc = m.world.pc_entity()
	var sk := "farming" if pc.skills.has("farming") else String(pc.skills.keys()[0])
	m._skill_floaters()   # (counting from now)
	var root: Node = m.map_view._people_root
	var before := _whispers(root)
	for i in 10:   # a lesson's drip, ten hundredths and more in one breath
		pc.skills[sk] = float(pc.skills[sk]) + 0.015
		m._skill_floaters()
	var said := _whispers(root) - before
	check("11: ten gains in a moment: one whisper (%d)" % said, said == 1, "")
	m._xp_said_at[sk] = Time.get_ticks_msec() - 2000
	pc.skills[sk] = float(pc.skills[sk]) + 0.015
	m._skill_floaters()
	var texts := []
	for c in root.get_children():
		if c is Label and String(c.text).ends_with(" xp") and not c.is_queued_for_deletion():
			texts.append(String(c.text))
	check("11: the next, after the wait, sums what came between (%s)" % [texts], _whispers(root) - before == 2 and texts.any(func(t): return t.begins_with("+15 ")), "")


func _whispers(root: Node) -> int:
	var k := 0
	for c in root.get_children():
		if c is Label and String(c.text).ends_with(" xp"):
			k += 1
	return k


# --- 12 ------------------------------------------------------------------------------------------

func _eat_hint() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var kept: Array = pc.inventory.duplicate(true)
	pc.inventory = pc.inventory.filter(func(st): return float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) <= 0.0)
	pc.pos = pc.pos + Vector2i(0, 0)
	m._eat_memo = ["", null]
	var h: String = m._eat_hint()
	var home := Places.home_id(w, pc)
	var has_food := false
	if home != "":
		for st in Places.stock(w, defs, Places.area(w, home)):
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				has_food = true
	check("12: nothing to eat carried: it says where food is (%s)" % h, ("at home has food" in h or "Tap Eat: the store beside you" in h) if has_food else "none in the stores at home" in h, "")
	Inventory.add(pc.inventory, "berries", 3)
	m._eat_memo = ["", null]
	h = m._eat_hint()
	check("12: carrying some: Tap Eat (%s)" % h, h.begins_with("Tap Eat: you carry"), "")
	pc.inventory = kept


## 0.65: the compact row of a plan beside you whose words begin so.
func _work_on(words: String):
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and not _going(b):
			return b
	return null


func _going(c: Node) -> bool:   # (it, or a row it is in, on its way out with the last drawing)
	while c != null and c != m.sheet._rows:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false
