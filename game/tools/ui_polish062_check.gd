extends SceneTree
## 0.62: polish from the player's playtest of 0.61 (their world: export205, day 205), on the real
## screen, headless (the simulation's half: tools/check_polish062.gd):
##  1. Talk's list of people gives each a tiny regard bar; their own sheet's Regard row says the
##     number beside its bar, "Thinks of you: 25", so it can't be read as an age.
##  2. the Trade sheet's verdict, the table and Offer stay above the lists as they scroll.
##  3. a tap on a Trade row moves no row, not for a frame (no words on a row change, nothing above
##     the rows changes); holding + puts the whole stack on the table, holding − takes it off.
##  4. Need you lists only what the player could do something about, its count counts only those,
##     and the rest are one muted line; the map's marks are the same people.
##  5. the status line keeps its rows for the whole of a task as the time left counts down.
##  6. a toast about someone of another place says where they're from: "Noll of Brackenford".
##  7. the offer sheet warns before the third refusal running; the refusal says they'll stop.
##  8. the Build tab has the palisade both ways; a palisade is drawn tall and dark, not the pen.
##  9. felt boots have an icon of their own.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_polish062_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Remedies := preload("res://sim/systems/remedies.gd")
const Offers := preload("res://sim/systems/offers.gd")
const EventText := preload("res://view/event_text.gd")
const TileArt := preload("res://view/tile_art.gd")
const UI := preload("res://view/ui_theme.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _run() -> void:
	if m.sheet.visible:
		m.sheet.close()
	for id in m.world.entity_ids():   # (no offers over the sheets)
		if id != m.world.pc:
			m.world.entities[id].ai["offered_at"] = m.world.time
	await _regard()
	await _trade()
	await _need_you()
	await _status_rows()
	_whose()
	await _offer_rest()
	await _palisades()
	_felt_boots()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -----------------------------------------------------------------------------------

func _living(pred: Callable) -> Array:
	return m.world.living_people().filter(func(e): return e.kind == "person" and e.id != m.world.pc and not e.hostile and not e.ai.has("undead") and pred.call(e))


## Someone set down beside the player (or the player beside them), in the bubble, standing still.
func _beside(e) -> void:
	var w = m.world
	var pc = w.pc_entity()
	e.action = null
	pc.action = null
	var spots := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for open_ground in [true, false]:   # (the player may be in a hut: then beside them in it)
		for d in spots:
			if w.map.walkable(pc.pos + d) and (not open_ground or w.structure_at(pc.pos + d) == null):
				e.pos = pc.pos + d
				return
	e.tier = 1


func _all_text(node: Node) -> String:
	var out := PackedStringArray()
	var stack: Array = [node]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return "\n".join(out)


func _tap(c: Control, hold_ms := 0) -> void:
	var p: Vector2 = c.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p
	down.global_position = p
	root.push_input(down, true)
	if hold_ms > 0:
		await create_timer(hold_ms / 1000.0).timeout
	else:
		await process_frame
	var up := down.duplicate()
	up.pressed = false
	root.push_input(up, true)


## A static function of a script by name, or null when it has none (the checks run on older code
## too, to show each fails there).
func _static(script: Script, name: String, args: Array):
	for f in script.get_script_method_list():
		if String(f.name) == name:
			return script.callv(name, args)
	return null


func _told(ev: Dictionary) -> String:
	var t = _static(EventText, "told", [ev, m.world, m.defs])
	return String(t) if t != null else EventText.sentence(ev, m.world, m.defs)


# --- 1 -----------------------------------------------------------------------------------------

func _regard() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var near := _living(func(e): return e.pos != null)
	if near.is_empty():
		check("1: someone to talk to", false, "nobody alive")
		return
	var who = near[0]
	_beside(who)
	m._open_people()
	await _frames(3)
	var bars: Array = m.sheet._rows.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("regard_bar") and not c.is_queued_for_deletion())
	var rows: Array = m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return b.text == "Talk" and not b.is_queued_for_deletion())
	var want := Social.opinion(w, who.id, pc.id) / 100.0
	var theirs := bars.any(func(b): return is_equal_approx(float(b.get_meta("regard_bar")), want))
	check("1: each person on Talk has a tiny regard bar (%d rows, %d bars)" % [rows.size(), bars.size()], not rows.is_empty() and bars.size() == rows.size() and theirs, "regard %.2f" % want)
	if not bars.is_empty():
		check("1: and it is tiny (%s)" % bars[0].size, bars[0].size.y <= 16.0 and bars[0].size.x <= 120.0, "")
	m._open_talk(who)
	await _frames(3)
	var said := "Thinks of you: %d" % roundi(Social.opinion(w, who.id, pc.id))
	var rows_text := ""
	var found := false
	for c in m.sheet._pinned.find_children("*", "Control", true, false) + m.sheet._rows.find_children("*", "Control", true, false):   # (1.3, talk_sheet_redo: the regard bar is in the pinned header)
		if c.has_meta("stat") and String(c.get_meta("stat")) == "Regard" and not c.is_queued_for_deletion():
			rows_text = _all_text(c)
			var h = c.get_child(0)
			found = h is HBoxContainer and h.get_child(0) is Label and String(h.get_child(0).text) == said
	check("1: their sheet says '%s' beside the bar" % said, found, "the row reads '%s'" % rows_text.replace("\n", " | "))
	m.sheet.close()


# --- 2, 3 --------------------------------------------------------------------------------------

func _trade_partner():
	var w = m.world
	var home := Places.home_id(w, w.pc_entity())
	var them := _living(func(e): return e.pos != null and Places.home_id(w, e) != home and Places.home_id(w, e) != "" and not Places.is_group_home(Places.home_id(w, e)))
	return them[0] if not them.is_empty() else null


func _plus_rows() -> Array:
	var out := []
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_queued_for_deletion() or not b.is_visible_in_tree() or String(b.text) != "+":
			continue
		for c in b.get_parent().get_children():
			if c is Label and String(c.text) != "" and not c.has_meta("count"):
				out.append([String(c.text).get_slice(" ×", 0), b, c])
				break
	return out


func _in_sight() -> Array:
	var view: Rect2 = m.sheet._scroll.get_global_rect()
	return _plus_rows().filter(func(r): return view.encloses(r[1].get_global_rect()))


func _row(key: String) -> Array:   # (the one in sight first: both lists may have a thing)
	for r in _in_sight() + _plus_rows():
		if r[0] == key:
			return r
	return []


func _trade() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var who = _trade_partner()
	if who == null:
		check("2: someone of another place to trade with", false, "none")
		return
	for item in ["turnip", "thatch", "berries", "poles", "roots", "firewood", "stone", "dried_berries", "hide", "rabbit_pelt", "yarn", "wool"]:
		if m.defs.has("items", item):
			Inventory.add(pc.inventory, item, 7)
			w.ledger_change(item, 7)
	_beside(who)
	m._trade = {}
	m._open_trade(who)
	await _frames(4)
	var sc: ScrollContainer = m.sheet._scroll
	var bar := sc.get_v_scroll_bar()
	sc.scroll_vertical = int(bar.max_value)
	await _frames(3)
	var pinned = m.sheet.get("_pinned")
	var verdict := "Nothing on the table yet."
	var top := pinned != null and _all_text(pinned).contains(verdict) and _all_text(pinned).contains("Offer")
	var shown := false
	if pinned != null:
		for l in pinned.find_children("*", "Label", true, false):
			if String(l.text) == verdict and l.is_visible_in_tree():
				var r: Rect2 = l.get_global_rect()
				shown = r.position.y >= 0.0 and r.end.y <= sc.get_global_rect().position.y + 1.0
	check("2: scrolled to the foot of the lists (%d of %d), the verdict and Offer stand above them" % [sc.scroll_vertical, bar.max_value], sc.scroll_vertical > 0 and top and shown, "pinned: '%s'" % (_all_text(pinned).replace("\n", " | ") if pinned != null else "none"))
	# 3: taps on rows in sight, one after another: no row moves, not for a frame, and none is hidden
	var rows := _in_sight()
	if rows.size() < 3:
		check("3: rows with + in sight", false, "%d" % rows.size())
		return
	var keys: Array = rows.map(func(r): return String(r[0]))
	var worst := 0.0
	var worst_at := ""
	var others := 0.0
	var hidden := ""
	var pin_h: float = pinned.size.y if pinned != null else 0.0
	var pin_moved := 0.0
	for k in 4:
		var r: Array = _row(String(keys[k % keys.size()]))
		if r.is_empty() or r[1].disabled:
			continue
		var key: String = r[0]
		var before := []
		for o in _plus_rows():
			before.append(o[1].get_global_rect().position.y)
		var y0: float = r[1].get_global_rect().position.y
		await _tap(r[1])
		var trace := []
		for f in 10:
			await process_frame
			if pinned != null:
				pin_moved = maxf(pin_moved, absf(pinned.size.y - pin_h))
			var now := _row(key)
			if now.is_empty():
				trace.append("-")
				continue
			trace.append("%d/%d/%d" % [now[1].get_global_rect().position.y, sc.scroll_vertical, sc.get_global_rect().position.y])
			var d := absf(now[1].get_global_rect().position.y - y0)
			if d > worst:
				worst = d
				worst_at = "%s, frame %d" % [key, f]
			if f == 9 and not sc.get_global_rect().grow(1.0).encloses(now[1].get_global_rect()):
				hidden = key
		if OS.has_environment("FH_DEBUG062"):
			print("  tap %s at %d: %s; table %s" % [key, y0, trace, m._trade.get("give", {})])
		var after := _plus_rows()   # (the same rows in the same order: the lists never reorder on a tap)
		for i in mini(after.size(), before.size()):
			others = maxf(others, absf(after[i][1].get_global_rect().position.y - float(before[i])))
	check("3: four taps on + rows: the row tapped never moves (worst %.0f px: %s)" % [worst, worst_at], worst <= 1.0, "")
	check("3: nor does any other row (worst %.0f px), nor the rows over the list (%.0f px)" % [others, pin_moved], others <= 1.0 and pin_moved <= 1.0, "")
	check("3: and the row tapped is still in sight", hidden == "", hidden)
	# held: the whole stack, then none of it
	var mine := _plus_rows().filter(func(x): return not x[1].disabled and m.sheet._rows.get_children().find(x[1].get_parent()) < m.sheet._rows.get_children().find(_ask_heading()))
	if not mine.is_empty():
		sc.ensure_control_visible(mine[0][1].get_parent())
		await _frames(3)
	var fresh := _in_sight().filter(func(x): return not x[1].disabled and m.sheet._rows.get_children().find(x[1].get_parent()) < m.sheet._rows.get_children().find(_ask_heading()))
	if fresh.is_empty():
		check("3: a row of yours in sight to hold", false, "none")
		return
	var r: Array = fresh[0]
	var have := int(String(r[2].text).get_slice("×", 1).get_slice(" ", 0))
	await _tap(r[1], UI.LONG_MS + 200)
	await _frames(6)
	var table: Dictionary = m._trade.get("give", {})
	var put := 0
	for k in table:
		if _cap_words(k) == String(r[0]):
			put = int(table[k])
	check("3: holding + puts the whole stack on the table (%s: %d of %d)" % [r[0], put, have], put == have and have > 1, "%s" % [table])
	var minus: Button = null
	var again := _row(String(r[0]))
	if not again.is_empty():
		for c in again[1].get_parent().get_children():
			if c is Button and c.text == "−":
				minus = c
	var held := minus != null
	if held:
		await _tap(minus, UI.LONG_MS + 200)
		await _frames(6)
	var left := 0
	for k in m._trade.get("give", {}):
		if _cap_words(k) == String(r[0]):
			left = int(m._trade.give[k])
	check("3: holding − takes it all back (%d left)" % left, held and left == 0, "")
	m.sheet.close()
	m._trade = {}


## The "You ask" heading (rows after it are theirs).
func _ask_heading() -> Control:
	for c in m.sheet._rows.get_children():
		var words := String(c.get_meta("heading")) if c.has_meta("heading") and c.get_meta("heading") is String else (String(c.text) if c is Label else "")   # (0.82: a heading is a box, its words in meta)
		if words.begins_with("You ask") and not c.is_queued_for_deletion():
			return c
	return null


func _cap_words(k: String) -> String:
	return m._cap(load("res://sim/systems/trade.gd").key_words(m.defs, k))


# --- 4 -----------------------------------------------------------------------------------------

func _need_you() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var mates := _living(func(e): return home != "" and Places.home_id(w, e) == home and e.conditions.is_empty())
	if mates.is_empty():
		mates = _living(func(e): return e.pos != null and e.conditions.is_empty())
	if mates.is_empty():
		check("4: someone to fall ill", false, "nobody")
		return
	var sick = mates[0]
	_beside(sick)
	# nothing to give them: no medicine, no remedy carried or at home
	var kept_skill = pc.skills.get("medicine", null)
	pc.skills.erase("medicine")
	var kept_pack: Array = pc.inventory.duplicate(true)
	pc.inventory = pc.inventory.filter(func(st): return not Remedies.is_remedy(defs, String(st.item)))
	var stash := []
	for s in (Places.stores(w, defs, Places.home_area(w, pc)) if home != "" else []):
		var keep: Array = s.storage.filter(func(st): return Remedies.is_remedy(defs, String(st.item)))
		if not keep.is_empty():
			stash.append([s, keep])
			s.storage = s.storage.filter(func(st): return not Remedies.is_remedy(defs, String(st.item)))
	Disease.fall_ill(w, defs, sick, "fever")
	m._open_need_you()
	await _frames(3)
	var reading: Array = m._sight_reading(true)
	var theirs := reading.filter(func(c): return int(c.get("who", -1)) == sick.id)
	var t := _all_text(m.sheet)
	var unhelped := theirs.filter(func(c): return float(c.get("can", 0.0)) < Sight.ABLE)
	check("4: %s's fever, with no medicine and nothing to give: not listed (%d cases of theirs, %d you can't help)" % [sick.name, theirs.size(), unhelped.size()],
			not theirs.is_empty() and not unhelped.is_empty() and not t.contains(sick.name + ":"), t.substr(0, 400).replace("\n", " | "))
	var muted := t.contains("poorly or short, but there's nothing you could do")
	check("4: they're one muted line", muted, t.substr(0, 400).replace("\n", " | "))
	var counted := 0
	for g in Sight.top(reading.filter(func(c): return float(c.get("can", 0.0)) >= Sight.ABLE)):
		counted += g.cases.size()
	check("4: the tab counts only what you could do (%d, of %d cases known)" % [m._sight_count(), reading.size()], m._sight_count() == counted, t.substr(0, 200))
	m._sight_marked_at = -1
	m._sight_marks()
	check("4: and no + over their name on the map", not m.map_view.need_marks.has(sick.id), "%s" % [m.map_view.need_marks])
	m.sheet.close()
	# with medicine they are yours to treat: listed, counted, marked
	pc.skills["medicine"] = 5.0
	m._open_need_you()
	await _frames(3)
	t = _all_text(m.sheet)
	m._sight_marked_at = -1
	m._sight_marks()
	check("4: knowing medicine, %s is listed, counted and marked" % sick.name, t.contains(sick.name + ":") and m._sight_count() >= 1 and t.contains("Need you (") and m.map_view.need_marks.has(sick.id), t.substr(0, 300).replace("\n", " | "))
	m.sheet.close()
	sick.conditions.clear()
	if kept_skill == null:
		pc.skills.erase("medicine")
	else:
		pc.skills["medicine"] = kept_skill
	pc.inventory = kept_pack
	for p in stash:
		p[0].storage.append_array(p[1])
	m._sight_cache = []


# --- 5 -----------------------------------------------------------------------------------------

func _status_rows() -> void:
	var kept_size: Vector2i = root.size
	root.size = Vector2i(411, 888)   # (the phone's width, as the screen lays it out: the headless window is wider)
	await _frames(4)
	var hud = m.hud
	var task_arg: bool = hud.get_method_argument_count("show_status") >= 6
	var flips := []
	var tried := 0
	for id in m.defs.listed("structures"):
		var label := String(m.defs.get_def("structures", id).label).to_lower()
		for tail in [" Tap Build to carry on.", ""]:
			var heights := {}
			for mins in range(185, 0, -1):
				var text := "Building the %s: %s of work left.%s" % [label, m._duration(mins), tail]
				if task_arg:
					hud.show_status(text, "Build", 0.5, "", 2, "build|%s" % id)
				else:
					hud.show_status(text, "Build", 0.5)
				var box: Control = hud._status.get_parent()
				heights[roundi(box.get_combined_minimum_size().y)] = true
			tried += 1
			if heights.size() > 1:
				flips.append("%s%s %s" % [label, " (tap)" if tail != "" else "", heights.keys()])
	check("5: the building line keeps one shape from 3 h to a minute left (%d lines tried, %d changed)" % [tried, flips.size()], flips.is_empty(), ", ".join(flips.slice(0, 4)))
	var t := ""
	if task_arg:
		hud.show_status("Waiting. Time passes.", "Wait", -1.0, "", 2, "")
		t = hud._status.text
	check("5: another task takes its own shape", t == "Waiting. Time passes.", t)
	root.size = kept_size
	await _frames(4)


# --- 6 -----------------------------------------------------------------------------------------

func _whose() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var far := _living(func(e):
		var h := Places.home_id(w, e)
		return h != "" and h != home and not Places.is_group_home(h))
	if far.is_empty():
		check("6: someone of another place", false, "none")
		return
	var noll = far[0]
	var place := Places.label(w, Places.home_id(w, noll))
	m.hud.toast("", Color.WHITE, 0.1)
	w.record("demand_refused", [noll.id], {"group": -1, "kind": "band", "lapsed": false, "place": Places.home_id(w, noll)}, false)
	m._announce_events()
	var said: String = m.hud._toast.text
	check("6: a band's demand refused at another place: '%s'" % said, said.begins_with("%s of %s refused the band's demand" % [noll.name, place]), "")
	var told := _told({"kind": "offer_declined", "who": [pc.id, noll.id], "data": {}})
	check("6: and anywhere a toast names them ('%s')" % told, told.contains("%s of %s's offer" % [noll.name, place]), "")
	var mates := _living(func(e): return home != "" and Places.home_id(w, e) == home)
	if not mates.is_empty():
		var own := _told({"kind": "offer_declined", "who": [pc.id, mates[0].id], "data": {}})
		check("6: not for your own household ('%s')" % own, not own.contains(" of "), "")
	var both := _told({"kind": "fell_ill", "who": [noll.id], "data": {"disease": "fever", "place": Places.home_id(w, noll)}})
	check("6: nor twice, nor where the place is said ('%s')" % both, both.count(place) <= 1, "")


# --- 7 -----------------------------------------------------------------------------------------

func _offer_rest() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var friends := _living(func(e): return e.pos != null)
	if friends.is_empty():
		return
	var e = friends[0]
	var skill := ""
	for sk in m.defs.listed("skills"):
		skill = sk
		break
	var o := {"what": "teach", "skill": skill}
	for k in 2:
		pc.ai.erase("offer")
		Offers.make(w, m.defs, e, o)
		m._command({"type": "answer", "accept": false})
	pc.ai.erase("offer")
	Offers.make(w, m.defs, e, o)
	m.sheet.close()
	m._open_offer()
	await _frames(3)
	var t := _all_text(m.sheet)
	check("7: before the third refusal running, the offer sheet says they'll stop", t.contains("Decline it again and %s will stop offering it" % e.name), t.substr(0, 300).replace("\n", " | "))
	var decline: Button = null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.text == "Decline":
			decline = b
	if decline != null:
		decline.pressed.emit()
	await _frames(2)
	check("7: declined, '%s'" % m.hud._toast.text, m.hud._toast.text == "%s won't offer that again for a while." % e.name and bool(_static(Offers, "resting", [w, e, "teach:" + skill])), "")
	pc.ai.erase("offer")


# --- 8 -----------------------------------------------------------------------------------------

func _palisades() -> void:
	var defs = m.defs
	m.sheet._open_folds["Plan a building|plans:short"] = true   # (0.65: without the materials, they're under Not enough materials)
	m._open_build_list()
	await _frames(3)
	var t := _all_text(m.sheet)
	check("8: the Build tab has the palisade both ways", t.contains("Palisade · east-west") and t.contains("Palisade · north-south"), t.substr(0, 600).replace("\n", " | "))
	m.sheet.close()
	var looks := {}
	for id in ["palisade", "palisade_ns", "pen"]:
		if not defs.has("structures", id):
			continue
		var img: Image = TileArt.structure(defs.get_def("structures", id)).get_image()
		img.convert(Image.FORMAT_RGBA8)
		var lum := 0.0
		var k := 0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.5:
					lum += c.get_luminance()
					k += 1
		looks[id] = [lum / maxf(1.0, k), img.get_size()]
	var dark: bool = looks.has("palisade") and looks.has("pen") and float(looks.palisade[0]) < float(looks.pen[0]) - 0.15
	var tall: bool = looks.has("palisade") and int(looks.palisade[1].y) > 16
	check("8: a palisade is darker than a pen and stands taller than its footprint (%s)" % [looks], dark and tall, "")
	check("8: north-south, drawn on its footprint (%s)" % [looks.get("palisade_ns", ["-", "-"])[1]], looks.has("palisade_ns") and looks.palisade_ns[1] == Vector2i(16, 64), "")


# --- 9 -----------------------------------------------------------------------------------------

func _felt_boots() -> void:
	var d: Dictionary = m.defs.get_def("items", "felt_boots")
	var boots: Texture2D = UI.icon(m.defs, "felt_boots")
	var hide: Texture2D = UI.icon(m.defs, "hide")
	check("9: felt boots have their own icon (%s)" % d.get("icon", ""), String(d.get("icon", "")) == "FH_felt_boots" and boots != null and hide != null and boots.get_image().get_data() != hide.get_image().get_data(), "")
