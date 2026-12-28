extends SceneTree
## 0.98 on the real screen:
##  1. legacy_story: a person's story (the character's story, Talk → Their story) and an opened
##     obituary open with "Their mark": a villager who healed tells it, the player likewise;
##  2. obit_search: Menu → Obituaries has a search box; typing part of a name leaves only those dead,
##     a name nobody had says so, clearing it brings them all back, the "Only your characters" filter
##     still narrows (and keeps the search); an opened obituary shows the family: partners, children;
##  3. song_credit: as a song starts, its title, artist, and licence show at the map's top left, under
##     the top bar, and fade after a few seconds; every track has all three;
##  4. wipe_removed: the menu has no "Wipe world (debug)".
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_story098_check.gd -- --world-dir /abs/dir --no-new-world

const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Children := preload("res://sim/systems/children.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const FoldStyle := preload("res://view/fold_style.gd")
const HistoryScreens := preload("res://view/history_screens.gd")
const Sound := preload("res://view/sound.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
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


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			bits.append("[%s]" % b.text)
	return " | ".join(bits)


func _folds() -> Array:
	return m.sheet._rows.find_children("*", "VBoxContainer", true, false).filter(func(c): return c.has_meta("obituary"))


func _shown() -> Array:
	return _folds().filter(func(f): return f.visible).map(func(f): return String(f.get_meta("name", "")))


func _people(w) -> Array:
	var out := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc:
			out.append(e)
	return out


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	m._announce_events()

	# --- 4. no wipe on the menu ---
	m._open_menu()
	await _frames(6)
	var wipes: Array = m.menu.find_children("*", "Button", true, false).filter(func(b): return String(b.text).to_lower().contains("wipe"))
	check("4: the menu has no Wipe world button", wipes.is_empty() and not "wipe_button" in m.menu, str(wipes.map(func(b): return b.text)))
	m.menu.hide()

	# --- 1. their mark ---
	var folk := _people(w)
	if folk.size() < 3:
		check("enough people", false, "%d" % folk.size())
		_end()
		return
	var healer = folk[0]
	var a = folk[1]
	var b = folk[2]
	healer.skills["medicine"] = 3.0
	pc.skills["medicine"] = 3.0
	var inj := ""
	for id in defs.ids("injuries"):
		if float(defs.get_def("injuries", id).get("treat_within_hours", 0.0)) > 0.0:
			inj = id
			break
	for pt in [a, b]:
		pt.pos = healer.pos + Vector2i(1, 0)
		Injuries.inflict(w, defs, pt, inj)
		Injuries.treat(w, defs, healer, pt)
	a.pos = pc.pos + Vector2i(1, 0)
	Injuries.inflict(w, defs, a, inj)
	Injuries.treat(w, defs, pc, a)
	m._open_story(healer.id)
	await _frames(4)
	var t := _sheet_text()
	check("1: a villager's story opens with Their mark", t.contains("Their mark") and t.contains("Healed 2 people"), t.left(400))
	m._open_story(pc.id)
	await _frames(4)
	t = _sheet_text()
	check("1: the player's story, by the same rule", t.contains("Their mark") and t.contains("Healed %s" % a.name), t.left(400))
	m.sheet.close()

	# --- 2. obituaries: search and family ---
	w.bonds.append({"id": w.new_id(), "type": "partner", "a": a.id, "b": b.id, "since": w.time, "state": {}})
	w.touch_bonds()
	w.time += Clock.DAY
	var child = Children.bear(w, defs, a, b, _home(w, a))
	w.time += Clock.DAY
	Needs.die(w, defs, a, "old_age")
	w.time += Clock.HOUR
	Needs.die(w, defs, healer, "old_age")
	m._announce_events()
	await _frames(3)
	m.sheet.close()
	HistoryScreens.only_yours = false
	HistoryScreens.query = ""
	m.menu.obituaries_pressed.emit()
	await _frames(4)
	var box: LineEdit = HistoryScreens.search
	check("2: Obituaries has a search box", box != null and is_instance_valid(box) and box.is_visible_in_tree() and box.has_meta("obit_search"), str(box))
	var all := _shown()
	check("2: both dead are listed", all.has(a.name) and all.has(healer.name), str(all))
	var part: String = a.name.substr(0, 3).to_lower()
	box.text = part
	box.text_changed.emit(part)
	await _frames(2)
	var got := _shown()
	check("2: part of a name leaves only those it fits", got.has(a.name) and got.all(func(nm): return nm.to_lower().contains(part)), "%s for '%s'" % [got, part])
	box.text = "zzqx"
	box.text_changed.emit("zzqx")
	await _frames(2)
	var none: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return l.has_meta("obit_none"))
	check("2: a name nobody had says so", _shown().is_empty() and not none.is_empty() and none[0].visible, str(_shown()))
	box.text = ""
	box.text_changed.emit("")
	await _frames(2)
	check("2: cleared, they are all back", _shown().size() == all.size(), str(_shown()))
	box.text = part
	box.text_changed.emit(part)
	var filt: Array = m.sheet._rows.find_children("*", "Button", true, false).filter(func(x): return x.has_meta("obit_filter"))
	filt[0].pressed.emit()
	await _frames(4)
	check("2: the filter still narrows to your characters, the search kept", HistoryScreens.only_yours and _shown().is_empty() and HistoryScreens.search.text == part, "%s '%s'" % [_shown(), HistoryScreens.search.text])
	filt = m.sheet._rows.find_children("*", "Button", true, false).filter(func(x): return x.has_meta("obit_filter"))
	filt[0].pressed.emit()
	await _frames(4)
	HistoryScreens.search.text = ""
	HistoryScreens.search.text_changed.emit("")
	await _frames(2)
	var fa = _folds().filter(func(f): return String(f.get_meta("name", "")) == a.name)
	if not fa.is_empty():
		FoldStyle.header(fa[0]).pressed.emit()
		await _frames(4)
		var fam: Array = fa[0].find_children("*", "Label", true, false).filter(func(l): return l.has_meta("family"))
		var ft: String = fam[0].text if not fam.is_empty() else ""
		var kin_kids: Array = load("res://sim/systems/kin.gd").children(w, a.id)
		check("2: and their family: partners and child", ft.contains(b.name) and not kin_kids.is_empty() and ft.contains(String(kin_kids[0].name)), "%s (child %s, kin %s, pending %d)" % [ft, child, kin_kids, w.pending.size()])
	else:
		check("2: the obituary is there to open", false, str(_shown()))
	var fh = _folds().filter(func(f): return String(f.get_meta("name", "")) == healer.name)
	if not fh.is_empty():
		FoldStyle.header(fh[0]).pressed.emit()
		await _frames(4)
		var body2 := " | ".join(fh[0].find_children("*", "Label", true, false).map(func(l): return l.text))
		check("1: the healer's obituary tells their mark", body2.contains("Healed 2 people"), body2.left(400))
	m.sheet.close()
	HistoryScreens.query = ""

	# --- 3. the song's credit ---
	var missing := []
	for mood in Sound.POOLS:
		for tr in Sound.POOLS[mood]:
			var c: Array = Sound.TRACKS.get(tr, [])
			if c.size() < 3 or c.any(func(x): return String(x) == ""):
				missing.append(tr)
	check("3: every track has a title, artist, and licence", missing.is_empty(), str(missing))
	var snd = Sound._it
	if snd == null:
		check("3: a Sound is up", false, "none")
	else:
		snd.music_on = true
		snd._mood = "day"
		snd._fading = 0.0
		snd._start_track()
		await _frames(3)
		var tr := Sound.now_playing()
		var cr: Array = Sound.TRACKS.get(tr, ["?", "?", "?"])
		var lab: Label = m.hud.song
		check("3: as a song starts its credit shows", lab.visible and lab.text.contains(String(cr[0])) and lab.text.contains(String(cr[1])) and lab.text.contains(String(cr[2])), "'%s' for %s" % [lab.text, tr])
		var r: Rect2 = lab.get_global_rect()
		var bar: Rect2 = m.hud.top_panel.get_global_rect()
		check("3: at the top left, under the top bar", r.position.x < 40.0 and r.position.y >= bar.end.y - 1.0 and r.position.y < bar.end.y + 30.0, "%s, bar %s" % [r, bar])
		check("3: small", lab.get_theme_font_size("font_size") <= 16, str(lab.get_theme_font_size("font_size")))
		m.hud._song_at = Time.get_ticks_msec() / 1000.0 - (m.hud.SONG_SHOW_S + 0.5 * m.hud.SONG_FADE_S)
		m.hud._song_step()   # (there and then: on a busy machine two frames can outlast the fade)
		check("3: fading after a few seconds", lab.visible and lab.modulate.a < 0.9, "a %.2f" % lab.modulate.a)
		m.hud._song_at -= m.hud.SONG_FADE_S
		await _frames(2)
		check("3: then gone", not lab.visible, "")
		m.hud._song_at += 2.0 * m.hud.SONG_SHOW_S
		m._open_menu()
		await _frames(3)
		check("3: not over the menu or a sheet", not lab.visible or not m.hud.covered(), "")
		m.menu.hide()
	_end()


func _home(w, e) -> String:
	return load("res://sim/systems/places.gd").home_id(w, e)


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
