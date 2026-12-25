extends SceneTree
## 0.82 UI overhaul, the history-type screens, on the real screen (411 x 888):
##   1. History keeps only the main points: an older world's other entries are taken out once on
##      load (and a reload does it once), nothing else is written there from now on, and the
##      screen shows the kept ones under a heading a year (no lessons, buildings, harvests, wolves).
##   2. Obituaries: a fold a person, its header the name, age at death, cause and village or band;
##      the life story is built only when it is opened.
##   3. Fights: a fold each, closed, its header the summary ("Orrin and Brida against a wolf");
##      who did what only when opened.
##   4. Almanac: a search box narrows the grid to what has been found and answers it; cleared, the
##      whole group again.
##   5. Changelog: the menu's button and the screen are called that; each release a fold, the
##      newest open, the rest closed; a tap opens one.
##   6. A person's story in parts, a heading each; Lately folded.
## Every screen: nothing visible runs past the right edge; a fold looks unlike a button.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_history082_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const History := preload("res://sim/systems/history.gd")
const Codec := preload("res://sim/save/codec.gd")
const FoldStyle := preload("res://view/fold_style.gd")
const HistoryScreens := preload("res://view/history_screens.gd")
const Changelog := preload("res://view/changelog.gd")
const Almanac := preload("res://sim/systems/almanac.gd")
const Palette := preload("res://view/palette.gd")

const PHONE_W := 411.0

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
	if n > 40000:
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
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


## Every visible label's and button's words under `top`, in order.
func _text(top: Node) -> String:
	var out := PackedStringArray()
	_texts(top, out)
	return "\n".join(out)


func _texts(nd: Node, out: PackedStringArray) -> void:
	for c in nd.get_children():
		if (c is Label or c is Button) and c.is_visible_in_tree():
			out.append(c.text)
		_texts(c, out)


func _folds(top: Node) -> Array:
	return top.find_children("*", "VBoxContainer", true, false).filter(func(c): return c.has_meta("header") and c.is_visible_in_tree())


## Something visible running past the phone's right edge, or "".
func _over(top: Node) -> String:
	for c in top.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not (c is ScrollBar) and c.get_global_rect().end.x > PHONE_W + 1.0:
			return "%s '%s' ends at %.0f" % [c.get_class(), String(c.get("text")) if c.get("text") != null else "", c.get_global_rect().end.x]
	return ""


## A fold's header doesn't look like an ordinary button: not honeyed wood, ink words (not faded).
func _fold_look(f: Control) -> String:
	var b := FoldStyle.header(f)
	var sb = b.get_theme_stylebox("normal")
	if not sb is StyleBoxFlat or (sb as StyleBoxFlat).bg_color.is_equal_approx(Palette.BUTTON) or (sb as StyleBoxFlat).bg_color.is_equal_approx(Palette.PANEL):
		return "the fold's header is drawn like a button"
	if b.get_theme_color("font_color") != Palette.TEXT:
		return "the fold's words are not ink"
	if b.get_child_count() == 0 or not b.get_child(0) is FoldStyle.Arrow:
		return "no arrow"
	return ""


func _person(w, name: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.name == name:
			return e
	return null


func _run() -> void:
	var w = m.world
	var defs = m.defs
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(3)
	if m.season_card.visible:
		m.season_card.hide()
	var pc = w.pc_entity()
	# two of the player's household, and two of another village
	var Places = load("res://sim/systems/places.gd")
	var home: String = Places.home_id(w, pc)
	var by_home := {}
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or not e.alive or e.id == pc.id:
			continue
		var h: String = Places.home_id(w, e)
		if h != "" and not Places.is_group_home(h):
			if not by_home.has(h):
				by_home[h] = []
			by_home[h].append(e)
	var ours: Array = by_home.get(home, [])
	var away := ""
	for h in by_home:
		if h != home and (away == "" or by_home[h].size() > by_home[away].size()):
			away = h
	var theirs: Array = by_home.get(away, [])
	var hale = ours[0] if ours.size() > 0 else null
	var tamsin = ours[1] if ours.size() > 1 else null
	var orrin = theirs[0] if theirs.size() > 0 else null
	var bree = theirs[1] if theirs.size() > 1 else null
	if hale == null or tamsin == null or orrin == null or bree == null:
		check("the cast is here", false, "home %s: %d of ours, %d of %s" % [home, ours.size(), theirs.size(), away])
		_end()
		return

	# --- 1. history: only the main points ---
	var hs = w.entities[w.homestead]
	check("1: a world founded now is marked (nothing to trim)", int(hs.ai.get(History.MARK, 0)) == 1)
	var before: int = w.homestead_history.size()
	w.record("learned", [hale.id, pc.id], {"skill": "cooking"}, true)
	w.record("built", [hale.id], {"structure": 0, "type": "drying_rack"}, true)
	w.record("harvested", [hale.id], {"crop": "turnip", "field": 905, "made": {"turnip": 40}, "neglect": 0}, true)
	w.record("born", [orrin.id, bree.id], {"name": "Elsewhere", "place": away}, true)
	check("1: nothing but the main points is written from now on", w.homestead_history.size() == before,
			"%s" % [w.homestead_history.slice(before).map(func(ev): return ev.kind)])
	check("1: ...though the event log has them all", w.events.slice(-4).map(func(ev): return ev.kind) == ["learned", "built", "harvested", "born"])
	w.record("born", [hale.id, tamsin.id], {"name": "Ours", "place": home}, true)
	Social.form(w, "partner", hale.id, tamsin.id)
	w.record("moved", [bree.id], {"from": away, "to": home, "why": "comfort"}, true)
	var big := {"place": home, "start": w.time, "end": w.time + 60, "names": {str(pc.id): pc.name, str(orrin.id): orrin.name, str(bree.id): bree.name},
			"beasts": {}, "sides": [[pc.id], [orrin.id, bree.id]], "lines": [["struck", pc.id, orrin.id, "melee", 2]]}
	w.record("fight", [pc.id, orrin.id, bree.id], big, true)
	var kinds: Array = w.homestead_history.slice(before).map(func(ev): return ev.kind)
	check("1: births at home, partners, comings and big fights are kept", kinds == ["born", "bond_formed", "moved", "fight"], "%s" % [kinds])
	# an older world: everything it wrote, then a load
	var old: Array = w.homestead_history.duplicate(true)
	for ev in [{"t": w.time, "kind": "built", "who": [hale.id], "data": {"type": "hut"}},
			{"t": w.time, "kind": "bond_formed", "who": [hale.id, bree.id], "data": {"type": "friend"}},
			{"t": w.time, "kind": "fight", "who": [pc.id, 9999], "data": {"start": w.time, "names": {str(pc.id): pc.name}, "beasts": {"9999": "wolf"}, "sides": [[pc.id], [9999]], "lines": []}},
			{"t": w.time, "kind": "traded", "who": [pc.id, orrin.id], "data": {"give": {}, "take": {}}}]:
		w.homestead_history.append(ev)
	var kept_n: int = old.size()
	hs.ai.erase(History.MARK)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "0.82.0"), defs)
	var w2 = r.world
	var k2: Array = w2.homestead_history.map(func(ev): return ev.kind) if w2 != null else []
	check("1: an older world's history is trimmed on load, the main points kept", w2 != null and w2.homestead_history.size() == kept_n
			and not k2.has("built") and not k2.has("traded") and k2.count("fight") == 1, "%s" % [k2])
	check("1: and marked, so it is done once", w2 != null and int(w2.entities[w2.homestead].ai.get(History.MARK, 0)) == 1)
	var ev2: int = w2.events.size() if w2 != null else 0
	check("1: the event log loses nothing", w2 != null and ev2 == w.events.size(), "%d / %d" % [ev2, w.events.size()])
	w.homestead_history = old
	hs.ai[History.MARK] = 1
	m._open_menu()
	await _frames(2)
	m.menu.history_pressed.emit()
	await _frames(4)
	var t: String = _text(m.sheet._rows)
	var headings: Array = m.sheet._rows.find_children("*", "VBoxContainer", true, false).filter(func(c): return c.has_meta("heading"))
	check("1: the history shows the kept points", t.contains("child was born to %s" % hale.name) and t.contains("partners") and t.contains("A fight: ") and t.contains(bree.name), t.left(500))
	check("1: and not the rest", not t.contains("cooking") and not t.contains("drying rack") and not t.contains("turnip") and not t.contains("Elsewhere"), t.left(500))
	check("1: under a heading a year", headings.size() >= 1 and String(headings[0].get_meta("heading")).begins_with("Year "), "%d headings" % headings.size())
	check("1: nothing past the right edge", _over(m.sheet) == "", _over(m.sheet))
	await _shot("history")
	m.sheet.close()
	await _frames(2)

	# --- 2. obituaries ---
	var gone := [hale.name, bree.name]
	hale.needs["water"] = 0.0
	Needs.die(w, defs, hale)
	Needs.die(w, defs, bree, "wounds")
	m.menu.obituaries_pressed.emit()
	await _frames(4)
	var folds := _folds(m.sheet._rows)
	check("2: a fold a person", folds.size() == w.obituaries.size(), "%d folds, %d dead" % [folds.size(), w.obituaries.size()])
	if folds.size() >= 2:
		var head_b: String = FoldStyle.header(folds[0]).text
		var head_h: String = FoldStyle.header(folds[1]).text
		var age_h: int = (w.time - hale.born) / load("res://sim/core/clock.gd").year_seconds(defs.config.calendar)
		check("2: newest first, the name and the age at death in the button", head_b.begins_with(bree.name + " · ") and head_h.begins_with("%s · %d" % [hale.name, age_h]), "%s / %s" % [head_b, head_h])
		check("2: the cause in the button", head_h.contains("thirst") and head_b.contains("wounds"), "%s / %s" % [head_b, head_h])
		var home_word := String(Places.label(w, home))
		check("2: the village they were of in the button", head_h.contains(home_word), "%s (%s)" % [head_h, home_word])
		check("2: closed, and the story not yet made", folds.all(func(f): return not FoldStyle.is_open(f) and FoldStyle.body(f).get_child_count() == 0))
		check("2: a fold doesn't look like a button", _fold_look(folds[1]) == "", _fold_look(folds[1]))
		await _shot("obituaries")
		FoldStyle.header(folds[1]).pressed.emit()
		await _frames(3)
		var body_t := _text(FoldStyle.body(folds[1]))
		check("2: a tap opens it and tells the life", FoldStyle.is_open(folds[1]) and body_t.contains("years") and body_t.contains("%s died of thirst" % hale.name), body_t.left(300))
		check("2: only that one was made", FoldStyle.body(folds[0]).get_child_count() == 0)
		check("2: nothing past the right edge", _over(m.sheet) == "", _over(m.sheet))
		await _shot("obituary_open")
	m.sheet.close()
	await _frames(2)

	# --- 3. fights ---
	var wolf_fight := {"place": home, "start": w.time + 5, "end": w.time + 60, "names": {str(orrin.id): orrin.name, str(tamsin.id): tamsin.name},
			"beasts": {"9998": "wolf"}, "sides": [[orrin.id, tamsin.id], [9998]], "lines": [["struck", orrin.id, 9998, "melee", 2], ["killed", tamsin.id, 9998, "melee"]]}
	w.time += 120
	w.record("fight", [orrin.id, tamsin.id, 9998], wolf_fight, true)
	m.menu.fights_pressed.emit()
	await _frames(4)
	folds = _folds(m.sheet._rows)
	var heads: Array = folds.map(func(f): return String(FoldStyle.header(f).text))
	check("3: a fold a fight, newest first, its summary in the button", folds.size() >= 2 and heads[0].begins_with("%s and %s against a wolf" % [orrin.name, tamsin.name]), "%s" % [heads])
	check("3: all closed, nothing told yet", folds.all(func(f): return not FoldStyle.is_open(f) and FoldStyle.body(f).get_child_count() == 0))
	check("3: nothing past the right edge", _over(m.sheet) == "", _over(m.sheet))
	await _shot("fights")
	if not folds.is_empty():
		FoldStyle.header(folds[0]).pressed.emit()
		await _frames(3)
		var ft := _text(FoldStyle.body(folds[0]))
		check("3: a tap tells who did what", ft.contains(tamsin.name) and ft.contains("wolf"), ft.left(300))
		await _shot("fight_open")
	m.sheet.close()
	await _frames(2)
	# 0.99 (fights_fold_scroll; the designer: "When I expand a Fight group in the Fights sheet, it scrolls
	# down a bit so I have to scroll up to read the fight"): a sheet full to the top bar, a fight
	# opened partway down: its header stays where the thumb left it
	for k in 24:
		var more := wolf_fight.duplicate(true)
		more.start = w.time + 5
		more.end = w.time + 60
		w.time += 600
		w.record("fight", [orrin.id, tamsin.id, 9998], more, true)
	m.menu.fights_pressed.emit()
	await _frames(6)
	folds = _folds(m.sheet._rows)
	if folds.size() > 8:
		var f6 = folds[6]
		var hb: Button = FoldStyle.header(f6)
		m.sheet._scroll.scroll_vertical = maxi(0, int(f6.position.y) - int(m.sheet._scroll.size.y * 0.4))
		await _frames(4)
		var y0: float = hb.get_global_rect().position.y
		hb.pressed.emit()
		var worst := 0.0
		for k in 8:
			await _frames(1)
			worst = maxf(worst, absf(hb.get_global_rect().position.y - y0))
		check("3: a fight opened partway down a full sheet stays where it was", worst <= 1.0, "moved %.0f px" % worst)
	else:
		check("3: a fight opened partway down a full sheet stays where it was", false, "%d folds" % folds.size())
	m.sheet.close()
	await _frames(2)

	# --- 4. almanac ---
	if not Almanac.known(w).keys().any(func(k): return String(k).begins_with("item:")):
		Almanac.note(w, ["item:" + String(defs.ids("items")[0])])
	var known := Almanac.known(w)
	var item_key := ""
	for k in known:
		if String(k).begins_with("item:"):
			item_key = String(k)
			break
	m.menu.almanac_pressed.emit()
	await _frames(3)
	var al = m.almanac
	var all_n: int = al.shown.size()
	var word := String(al.label(item_key)).to_lower().left(4) if item_key != "" else "zz"
	al._search.text = word
	al._search.text_changed.emit(word)
	await _frames(2)
	var found: Array = al.shown
	check("4: there is a search box", al._search != null and al._search.is_visible_in_tree())
	check("4: a search narrows the grid to what's been found", not found.is_empty() and found.size() < all_n and found.all(func(k): return known.has(k)), "%d of %d for '%s'" % [found.size(), all_n, word])
	check("4: ...each answering it", found.all(func(k): return String(al.label(k)).to_lower().contains(word) or String(al._said.get(k, "")).contains(word)), "%s" % [found])
	check("4: and the search finds what was asked", found.has(item_key), "%s not in %s" % [item_key, found])
	check("4: nothing past the right edge", _over(al) == "", _over(al))
	await _shot("almanac_search")
	al._search.text = ""
	al._search.text_changed.emit("")
	await _frames(2)
	check("4: cleared, the whole group again", al.shown.size() == all_n, "%d / %d" % [al.shown.size(), all_n])
	al.closed.emit()
	await _frames(2)

	# --- 5. changelog ---
	var b = null
	for c in m.menu.find_children("*", "Button", true, false):
		if c.is_visible_in_tree() and String(c.text) == "Changelog":
			b = c
	check("5: the menu's button is called Changelog", b != null)
	if b != null:
		b.pressed.emit()
	await _frames(4)
	var cs = m.changes_screen
	check("5: the screen is called Changelog", _text(cs).begins_with("Changelog"), _text(cs).left(60))
	var rel: Array = Changelog.RELEASES
	var newest = cs.folds.get(String(rel[0].version))
	var older = cs.folds.get(String(rel[1].version))
	check("5: the newest is open with its bullets", newest != null and FoldStyle.is_open(newest) and FoldStyle.body(newest).get_child_count() == rel[0].bullets.size())
	check("5: the older are closed", rel.slice(1).all(func(r): return not FoldStyle.is_open(cs.folds[String(r.version)])))
	check("5: a fold doesn't look like a button", older != null and _fold_look(older) == "", _fold_look(older) if older != null else "")
	check("5: nothing past the right edge", _over(cs) == "", _over(cs))
	await _shot("changelog")
	if older != null:
		FoldStyle.header(older).pressed.emit()
		await _frames(3)
		check("5: a tap opens an older one", FoldStyle.is_open(older) and FoldStyle.body(older).get_child_count() == rel[1].bullets.size())
	cs.closed.emit()
	await _frames(2)

	# --- 6. the player's story in parts ---
	m.menu.story_pressed.emit()
	await _frames(4)
	var secs: Array = m.sheet._rows.find_children("*", "VBoxContainer", true, false).filter(func(c): return c.has_meta("heading")).map(func(c): return String(c.get_meta("heading")))
	check("6: the story is in parts, a heading each", secs.size() >= 2 and secs[0] == "How it began" and secs.has("Now"), "%s" % [secs])
	var lately := _folds(m.sheet._rows).filter(func(f): return String(FoldStyle.header(f).text).begins_with("Lately"))
	check("6: Lately is a fold, closed", lately.size() == 1 and not FoldStyle.is_open(lately[0]))
	var hd: Label = null
	for c in m.sheet._rows.find_children("*", "Label", true, false):
		if c.is_visible_in_tree() and c.text == "How it began":
			hd = c
	check("6: a heading is the normal size, ink, a line under it", hd != null and hd.get_theme_font_size("font_size") >= load("res://view/ui_theme.gd").px(13) and hd.get_theme_color("font_color") == Palette.TEXT
			and hd.get_parent().get_child_count() == 2 and hd.get_parent().get_child(1) is ColorRect)
	check("6: nothing past the right edge", _over(m.sheet) == "", _over(m.sheet))
	await _shot("story")
	m.sheet.close()
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
