extends SceneTree
## 1.3's newcomer fixes on the real screen (411 x 888). Scenario names (`newcomer130ui::<name>`) are the
## ledger's proof:
##  - experiment_row_says_its_price: Cast's Experiment row says its likeliest price before the tap, and
##    its held words both outcomes (magic_price_shown);
##  - learning_notice_split: learning a spell is a green line, its price a red one of its own;
##  - far_villages_fold: ten far villages' covenants are one line under the bell, no toast, the list a
##    tap away (personal_news_first);
##  - your_news_first: "You've done it" stays up over the world's toasts and heads Notifications;
##  - chat_near_the_top: Talk's Chat is first to hand, once (talk_chat_near_top; since 1.3's talk_sheet_redo
##    right over the tab bar on every tab, where the thumb is);
##  - chevrons_fit_after_a_redraw: after an anchored redraw (a gift, the About tab again), every nav
##    row's › fits its button (talk_chevrons_scroll);
##  - vision_fight_cleared: clearing the history (a new world, the dream's end) takes the last fight too;
##  - new_world_name_free: a suggested name someone on the map has is swapped for a free one;
##  - rest_offers_until_morning: the Rest sheet offers Sleep until morning in the evening, not at noon;
##  - wait_has_its_word: the Wait button's word is laid out (not a 1 px line) and matches the button
##    (wait_word_check);
##  - banner_draws: the home banner's shapes triangulate wherever the door is (banner_polygon).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_newcomer130_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Palette := preload("res://view/palette.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const NewWorldScreen := preload("res://view/new_world_screen.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var scen := {}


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


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.is_queued_for_deletion())


func _labels() -> Array:
	return m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and not l.is_queued_for_deletion())


func _clear_toasts() -> void:
	m.hud._stack.clear()
	m.hud._show_stack()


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
	_clear_toasts()

	# --- magic's price on the Experiment row, and the learning notice ---
	pc.skills["magic"] = 1.0
	if not pc.spells.has("glimmer"):
		pc.spells.append("glimmer")
	pc.ai.erase("experimented")
	m._open_magic()
	await _frames(6)
	var exp_b = null
	for b in _buttons():
		if String(b.text).begins_with("Experiment") or String(b.get_meta("title", "")) == "Experiment":
			exp_b = b
	check("experiment_row_says_its_price", "Cast has an Experiment row", exp_b != null, str(_buttons().map(func(b): return b.text)))
	if exp_b != null:
		var note := String(exp_b.get_meta("note", ""))
		var price := Magic.experiment_price_short(defs, pc)
		var said := note.begins_with("Likely price: ") and note.contains(price)
		check("experiment_row_says_its_price", "its row says its price: '%s'" % note, said or (exp_b.disabled and note != ""), note)
		check("experiment_row_says_its_price", "a price in words, not numbers", not note.contains("×") and not note.contains("%"), note)
		var held := Magic.experiment_open_words(defs, pc)
		check("experiment_row_says_its_price", "held: both outcomes", held.contains("If it works, ") and held.contains("If it fails, "), held)
		await _shot("newcomer130_experiment")
	m.sheet.close()
	_clear_toasts()
	w.record("learned_spell", [pc.id], {"spell": "firebolt"}, true)
	m._announce_events()
	await _frames(2)
	var stack: Array = m.hud._stack
	var green := stack.filter(func(t): return String(t.text).begins_with("You learned firebolt") and t.colour == Palette.GOOD)
	var red := stack.filter(func(t): return String(t.text).begins_with("Its price: ") and t.colour == Palette.DANGER)
	check("learning_notice_split", "the learning in green", green.size() == 1, str(stack.map(func(t): return [t.text, t.colour])))
	check("learning_notice_split", "its price in red, a line of its own", red.size() == 1 and String(red[0].text).contains("the cold bites you"), str(stack.map(func(t): return t.text)))
	_clear_toasts()
	m.hud.clear_history()

	# --- your news first: an aim done, then ten far villages' covenants and the world's toasts ---
	var home := Places.home_id(w, pc)
	var far := []
	for pl in w.map.places:
		var pid := String(pl.id)
		if pid != home and w.place_ids.has(pid) and not m._near_village(pid):
			far.append(pid)
	check("far_villages_fold", "the world has a far village to hear of", not far.is_empty(), str(w.map.places.map(func(p): return p.id)))
	var head_id := -1
	for e in w.living_people():
		if e.id != pc.id:
			head_id = e.id
			break
	w.record("achieved", [pc.id], {"goal": "build", "skill": "", "tier": 1}, true)
	m._announce_events()
	var covs: Array = Covenant.LIST.keys()
	for k in 10:
		if far.is_empty():
			break
		w.record("covenant_set", [head_id], {"place": String(far[k % far.size()]), "cov": String(covs[k % covs.size()])}, false)
	m._announce_events()
	await _frames(2)
	var up: Array = m.hud.toasts_up()
	check("far_villages_fold", "no covenant toasted", not up.any(func(t): return String(t).contains("covenant")), str(up))
	var folds: Array = m.hud.history.filter(func(h): return String(h.get("fold", "")) == "covenant_set")
	check("far_villages_fold", "one line under the bell", folds.size() == 1, str(folds.size()))
	if folds.size() == 1:
		check("far_villages_fold", "'Ten villages chose their covenants.'", String(folds[0].text) == "Ten villages chose their covenants." and (folds[0].lines as Array).size() == 10, String(folds[0].text))
	check("your_news_first", "'You've done it' toasted", up.any(func(t): return String(t).begins_with("You've done it")), str(up))
	m.hud.about_me = false
	for k in 3:
		m.hud.toast("Somewhere far, something happened %d." % k, Palette.TEXT, 6.0)
	up = m.hud.toasts_up()
	check("your_news_first", "it stays up over the world's toasts", up.any(func(t): return String(t).begins_with("You've done it")), str(up))
	m._open_history()
	await _frames(6)
	var heads: Array = _labels().filter(func(l): return l.text == "About you" or l.text == "Today")
	var first_head: String = heads[0].text if not heads.is_empty() else ""
	check("your_news_first", "Notifications open on 'About you'", first_head == "About you", str(heads.map(func(l): return l.text)))
	var lines: Array = m.sheet._rows.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("history") and c.is_visible_in_tree())
	check("your_news_first", "its first line is the aim", not lines.is_empty() and String(lines[0].get_meta("history")).begins_with("You've done it"), str(lines.map(func(c): return c.get_meta("history"))))
	var fold_b = null
	for c in lines:
		if c is Button and c.has_meta("fold"):
			fold_b = c
	check("far_villages_fold", "the fold is a row to tap", fold_b != null)
	await _shot("newcomer130_notifications")
	if fold_b != null:
		fold_b.pressed.emit()
		await _frames(6)
		var notes: Array = _labels().filter(func(l): return String(l.text).contains("its covenant"))
		check("far_villages_fold", "a tap lists all ten", notes.size() == 10, str(notes.size()))
	m.sheet.close()
	_clear_toasts()

	# --- Talk: Chat near the top; the chevrons after an anchored redraw ---
	var who = null
	var best := 1 << 30
	for e in w.living_people():
		if e.id == pc.id or e.pos == null or e.ai.has("trader"):
			continue
		var d: int = absi(e.pos.x - pc.pos.x) + absi(e.pos.y - pc.pos.y)
		if d < best:
			best = d
			who = e
	check("chat_near_the_top", "someone to talk to", who != null)
	if who != null:
		var spot = null
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var p: Vector2i = who.pos + Vector2i(dx, dy)
				if spot == null and (dx != 0 or dy != 0) and w.map.walkable(p) and w.structure_at(p) == null:
					spot = p
		if spot != null:
			pc.pos = spot
		who.ai.erase("chatted")
		m._open_talk(who)
		await _frames(8)
		# 1.3 (talk_sheet_redo): Chat is over the tab bar on every tab now (the designer's layout A), in the
		# sheet's foot, not the list: first to hand at the foot of the screen, where the thumb is
		var chat_b = null
		var chats := 0
		for b in m.sheet._foot.find_children("*", "Button", true, false) + _buttons():
			if b.is_queued_for_deletion() or not b.is_visible_in_tree():
				continue
			if b.has_meta("talk_chat"):
				chat_b = b
			if String(b.text).begins_with("Chat") or String(b.text).begins_with("Have a chat"):
				chats += 1
		check("chat_near_the_top", "Chat is drawn", chat_b != null, str(_buttons().map(func(b): return b.text).slice(0, 8)))
		if chat_b != null:
			var bar: Rect2 = m.sheet.tab_bar_rect()
			check("chat_near_the_top", "right over the tabs", chat_b.get_global_rect().end.y <= bar.position.y + 0.5 and bar.position.y - chat_b.get_global_rect().end.y <= 12.0, "chat %s bar %s" % [chat_b.get_global_rect(), bar])
			check("chat_near_the_top", "on the first screen", chat_b.get_global_rect().end.y <= m.sheet.close_button.get_global_rect().position.y, str(chat_b.get_global_rect()))
			check("chat_near_the_top", "once only", chats <= 1, str(chats))
		await _shot("newcomer130_talk")
		m.sheet.close()
		# an anchored redraw: a row pressed, the same sheet drawn again at once (as the About tab again does)
		m._open_people()
		await _frames(20)
		var talks: Array = _buttons().filter(func(b): return String(b.text) == "Talk")
		if not talks.is_empty():
			m.sheet._note_press(talks[0])
		m._open_people()
		await _frames(40)
		var bad := []
		var arrows := 0
		for c in m.sheet._rows.find_children("*", "Control", true, false):
			if c.is_queued_for_deletion() or not c.is_visible_in_tree():
				continue
			if c.get_class() == "Control" and c.get_parent() is Button and c.get_script() != null:
				arrows += 1
				var cr: Rect2 = c.get_global_rect()
				var br: Rect2 = c.get_parent().get_global_rect()
				if cr.size.y > br.size.y + 1.0 or absf(cr.get_center().y - br.get_center().y) > 2.0:
					bad.append("%s: › %s in %s" % [String(c.get_parent().text).left(20), cr, br])
		check("chevrons_fit_after_a_redraw", "every › fits its row after the redraw (%d)" % arrows, arrows > 0 and bad.is_empty(), str(bad.slice(0, 3)))
		m.sheet.close()

	# --- the last fight goes with the history ---
	m.hud.fight_lines.append({"text": "A wolf bites you.", "colour": Palette.DANGER})
	m.hud.clear_history()
	check("vision_fight_cleared", "the last fight is cleared with the history", m.hud.fight_lines.is_empty())

	# --- a new world's suggested name, swapped when someone on the map has it ---
	var nw := NewWorldScreen.new()
	root.add_child(nw)
	nw.build(m._insets, defs, true)
	await _frames(4)
	var taken_name := String(nw.choice.get("name", ""))
	if taken_name != "":
		nw._map_seed = nw._mseed()
		nw._map_meta = {"spawn": [10, 10], "places": [{"id": "homestead", "label": "Here", "area": [0, 0, 21, 21]}],
				"people": [{"name": taken_name}]}
		nw._name_touched = false
		nw._name_free()
		check("new_world_name_free", "'%s' lives there: another name suggested" % taken_name, String(nw.choice.name) != taken_name and String(nw.choice.name) != "", String(nw.choice.name))
		nw.choice.name = taken_name
		nw._name_touched = true
		nw._name_free()
		check("new_world_name_free", "a name the player typed is left for them", String(nw.choice.name) == taken_name, String(nw.choice.name))
	else:
		check("new_world_name_free", "a name suggested", false)
	nw.queue_free()

	# --- the Rest sheet's Sleep until morning ---
	var keep_t: int = w.time
	var day0: int = w.time - w.time % Clock.DAY
	pc.needs["rest"] = 50.0
	pc.action = null
	w.time = day0 + 18 * Clock.HOUR + 47 * 60
	m._open_rest()
	await _frames(6)
	var evening: Array = _buttons().map(func(b): return String(b.text))
	check("rest_offers_until_morning", "at 18:47: Sleep until morning", evening.any(func(t): return t.begins_with("Sleep until morning")), str(evening))
	await _shot("newcomer130_rest")
	m.sheet.close()
	w.time = day0 + 12 * Clock.HOUR
	m._open_rest()
	await _frames(6)
	var noon: Array = _buttons().map(func(b): return String(b.text))
	check("rest_offers_until_morning", "at noon: not offered", not noon.any(func(t): return t.begins_with("Sleep until morning")), str(noon))
	m.sheet.close()
	w.time = keep_t

	# --- the Wait button's word ---
	m._refresh_hud()
	await _frames(6)
	var hb: Button = m.hud.hold_button
	var word: Label = hb.get_meta("centre_word") if hb.has_meta("centre_word") else null
	check("wait_has_its_word", "the button has a word under its picture", word != null)
	if word != null:
		var r: Rect2 = word.get_global_rect()
		check("wait_has_its_word", "the word is laid out a line tall (%.0f px)" % r.size.y, r.size.y >= 10.0 and word.is_visible_in_tree(), str(r))
		check("wait_has_its_word", "it reads as the button does ('%s')" % word.text, word.text == hb.text and word.text != "", "%s / %s" % [word.text, hb.text])
		check("wait_has_its_word", "inside the button", hb.get_global_rect().grow(1.0).encloses(r), "%s in %s" % [r, hb.get_global_rect()])
	await _shot("newcomer130_hud")

	# --- the home banner's shapes, wherever the door is ---
	var h := 13.0
	var fails := 0
	var raw_fails := 0
	for k in 400:
		var door := Vector2(37.13 * k + 0.5, 41.7 * k + 0.8)
		var post := door + Vector2(h * 0.55, 0.0)
		var arm := post - Vector2(0.0, h) + Vector2(h * 0.42, 0.0)
		var cw := h * 0.36
		var c := arm + Vector2(0.0, h * 0.2)
		var rr := cw * 0.22
		var roof := PackedVector2Array([c + Vector2(-rr * 1.3, 0.0), c + Vector2(0.0, -rr), c + Vector2(rr * 1.3, 0.0)])   # (as _poly draws it: about its first point)
		var o := roof[0]
		var local := PackedVector2Array()
		for p in roof:
			local.append(p - o)
		if Geometry2D.triangulate_polygon(local).size() != 3:
			fails += 1
		if Geometry2D.triangulate_polygon(roof).size() != 3:
			raw_fails += 1
	print("banner: the roof drawn where it stands failed at %d of 400 doors; about its first point at %d" % [raw_fails, fails])
	check("banner_draws", "drawn about its first point, it triangulates everywhere", fails == 0, str(fails))

	var names := scen.keys()
	names.sort()
	for k in names:
		print("newcomer130ui::%s %s" % [k, "ok" if int(scen[k]) == 0 else "FAILED %d" % int(scen[k])])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
