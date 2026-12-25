extends SceneTree
## 0.67.1: the Arena playtest's fixes on the real screen, headless.
##  - the setup: each person's In/Out is a switch; flipping it (by a real tap) leaves the sheet's
##    height, scroll and place exactly as they were (no bounce); 0.68: a tap on the row opens their
##    stance instead of flipping them; no "Let it run", no speeds; no "bout" on any Arena screen or
##    in Help's page
##  - a match starts at once on every ground against every opponent: the Fight toggle on, the
##    player in the fight, time running, a blow within a few game minutes; the view framed wide
##    enough to see everyone
##  - a drag pans the map off; Centre brings it back
##  - the card: a row each of icons and numbers (damage dealt, taken; no "dealt"/"taken"); a tap
##    opens what that person did; back
##  - every match is one line of the log (ArenaLog), and nothing else is written; Leave: the real
##    world as it was
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_arena0671_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review (with
## the player's world copied in as the world dir's world.json). `--quick`: two grounds only.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Arena := preload("res://sim/systems/arena.gd")
const ArenaView := preload("res://view/arena_view.gd")
const ArenaLog := preload("res://sim/save/arena_log.gd")
const Help := preload("res://view/help.gd")
const EventText := preload("res://view/event_text.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var quick := false
var log_dir := ""
var finished := 0   # matches written so far


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	quick = args.has("--quick")
	i = args.find("--world-dir")
	var wd := String(args[i + 1]) if i >= 0 and i + 1 < args.size() else OS.get_user_data_dir()
	log_dir = wd.path_join("arena_log_check")
	DirAccess.make_dir_recursive_absolute(log_dir)
	for f in DirAccess.get_files_at(log_dir):
		DirAccess.remove_absolute(log_dir.path_join(f))
	ArenaView.log_dir = log_dir
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 200000:
		print("FAIL timed out")
		quit(1)
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


## 0.80: the newest line of the fight's log holding `words` ("" if none): on the fight's screen
## a fight's events are its log's lines, not toasts (main._announce_combat).
func _logged(words: String) -> String:
	for i in range(m.hud.fight_lines.size() - 1, -1, -1):
		var t := String(m.hud.fight_lines[i].text)
		if words in t:
			return t
	return ""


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
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b))


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start) and b.is_visible_in_tree():
			return b
	return null


func _text() -> String:
	var labels: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree())
	var words: Array = labels.map(func(l): return String(l.text))
	words.append(String(m.sheet._title.text))
	for b in _buttons():
		if b.is_visible_in_tree() and not b.has_meta("switch"):
			words.append(String(b.text))
	return " | ".join(words)


func _form(w) -> String:
	var d := Codec.to_dict(w, m.defs, "check")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true)


func _disk() -> String:
	var dir: String = m.store.dir
	var out := []
	for f in [Store.MAIN, Store.PREV, Store.TMP]:
		var p := dir.path_join(f)
		out.append("%s:%d:%d" % [f, FileAccess.get_modified_time(p) if FileAccess.file_exists(p) else -1, FileAccess.get_file_as_string(p).length() if FileAccess.file_exists(p) else -1])
	return " ".join(out)


func _lines() -> int:
	return ArenaLog.read(log_dir.path_join(ArenaLog.FILE)).size()


func _no_bout(where: String, text: String) -> void:
	var re := RegEx.new()
	re.compile("(?i)\\bbouts?\\b")
	var hit := re.search(text)
	check(where + ": no \"bout\" on the screen", hit == null, text.substr(maxi(0, hit.get_start() - 60), 160) if hit != null else "")


## The sheet's place, as the player sees it: its list's height, scroll, and the panel's top.
func _place() -> Array:
	return [roundi(m.sheet._scroll.size.y), int(m.sheet._scroll.scroll_vertical), roundi(m.sheet._panel.get_global_rect().position.y)]


## A tap at a control's middle, through the viewport as a finger's would come.
func _tap(c: Control) -> void:
	var at: Vector2 = c.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		root.push_input(ev, true)
		await process_frame


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	var real = m.world
	var pc = real.pc_entity()
	m._save_now()
	await _frames(2)
	var before := _form(real)
	var t0: int = real.time
	var disk0 := _disk()
	# --- the setup
	m.arena.open_setup()
	await _frames(6)
	var t := _text()
	_no_bout("setup", t)
	check("setup: no Let it run, no speeds to run it at", _button("Let it run") == null and _buttons().filter(func(b): return b.has_meta("speed")).is_empty()
			and not ("let it run" in t.to_lower()), t.left(200))
	check("setup: Start the match", _button("Start the match") != null, "")
	var switches: Array = _buttons().filter(func(b): return b.has_meta("switch") and b.has_meta("side_of"))
	var fighters: Array = Arena.fighters(real, m.defs)
	check("setup: a switch for each who can fight (%d)" % fighters.size(), switches.size() == fighters.size(), "%d switches" % switches.size())
	var mine: Array = switches.filter(func(s): return int(s.get_meta("side_of")) == pc.id)
	check("setup: yours is on and can't be turned off", not mine.is_empty() and mine[0].button_pressed and mine[0].disabled, "")
	await _shot("arena0671_setup")
	var others: Array = switches.filter(func(s): return int(s.get_meta("side_of")) != pc.id)
	if not others.is_empty():
		var sw: Button = others[-1]
		var id := int(sw.get_meta("side_of"))
		# bring it a little way down the screen, as a thumb finds it, and let the sheet settle
		m.sheet._scroll.scroll_vertical = maxi(0, int(sw.get_global_rect().position.y - m.sheet._scroll.get_global_rect().position.y) - 120)
		await _frames(8)
		var was_in: bool = ArenaView.last.side.has(id)
		var p0 := _place()
		await _tap(sw)
		var moved := []
		for k in 20:
			await process_frame
			if _place() != p0:
				moved.append(_place())
		check("a tap on a switch flips it (%s)" % ("in → out" if was_in else "out → in"), ArenaView.last.side.has(id) != was_in and sw.button_pressed != was_in and is_instance_valid(sw) and not _going(sw), str(ArenaView.last.side))
		check("...and the sheet doesn't bounce: its height, scroll and place as they were", moved.is_empty() and _place() == p0, "%s then %s" % [p0, moved])
		await _shot("arena0671_switch_flipped")
		# 0.68 (playtest: "tapping their name toggles them in and out, which duplicates the actual
		# toggle"): a tap on the row opens their stance for the match; the switch alone flips them
		var row: Button = sw.get_parent().get_child(0)
		var side_was: Array = ArenaView.last.side.duplicate()
		row.pressed.emit()
		await _frames(4)
		check("a tap on the row opens their stance (no longer flips them)", ArenaView.last.side == side_was and String(m.sheet._title.text).begins_with("Arena · "), "%s → %s, %s" % [side_was, ArenaView.last.side, m.sheet._title.text])
		m.arena.open_setup()
		await _frames(4)
	# --- every ground against every opponent: the match starts at once
	var grounds: Array = ["field", "home"] if quick else Arena.GROUNDS
	for g in grounds:
		for f in Arena.FOES:
			ArenaView.last.ground = g
			ArenaView.last.foe = f
			m.arena.start()
			await _frames(3)
			var a = m.world
			var apc = a.pc_entity()
			var running: bool = m.holding and m.hud.hold_button.button_pressed
			var in_it: bool = not apc.combat.is_empty()
			var ta: int = a.time
			var blow := false
			for k in 900:
				await process_frame
				if a.events.any(func(ev): return String(ev.kind) == "attacked"):
					blow = true
					break
				if m.arena.done:
					break
			var cam: Camera2D = m.map_view._camera
			var seen := Rect2(cam.get_screen_center_position() - m.map_view.get_viewport_rect().size / cam.zoom * 0.5, m.map_view.get_viewport_rect().size / cam.zoom)
			var all_in := true
			if g == "field":
				for id in a.arena.sides.you + a.arena.sides.foe:
					var e = a.entities[int(id)]
					if e.alive and e.pos != null and not seen.has_point((Vector2(e.pos) + Vector2(0.5, 0.5)) * 16.0):
						all_in = false
			check("%s on %s: starts at once (Fight on, you in the fight, time running, a blow in %d s)" % [f, g, a.time - ta],
					running and in_it and a.time > ta and blow, "holding %s, in it %s, %d s, blow %s" % [running, in_it, a.time - ta, blow])
			if g == "field":
				var small: bool = m.map_view.get_viewport_rect().size.x < 600.0   # (a phone's width: the closest zoom can't show both sides)
				check("%s on the field: framed to see both sides (x%.2f)" % [f, cam.zoom.x], all_in and (cam.zoom.x < 2.0 - 1e-3 or not small), "zoom %.2f, all in %s" % [cam.zoom.x, all_in])
			if g == "field" and f == "band":
				await _shot("arena0671_match_start")
			if not m.arena.done:
				a.arena["ended"] = "time"
				m.arena.finish()
			await _frames(3)
			finished += 1
	check("every match is one line of the log (%d)" % finished, _lines() == finished, "%d lines" % _lines())
	# --- a whole match, its view, its card
	ArenaView.last.ground = "field"
	ArenaView.last.foe = "band"
	m.arena.start()
	await _frames(40)
	var b = m.world
	await _shot("arena0671_match")
	var mv = m.map_view
	var cam_at: Vector2 = mv._camera.position
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(200, 300)
	mv._unhandled_input(press)
	for k in 6:
		var mo := InputEventMouseMotion.new()
		mo.position = Vector2(200 + 20 * (k + 1), 300 + 8 * (k + 1))
		mo.relative = Vector2(20, 8)
		mv._unhandled_input(mo)
		await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = Vector2(320, 348)
	mv._unhandled_input(up)
	await _frames(4)
	check("a drag pans the map off the fight", mv.panned and not mv.framing and mv._camera.position.distance_to(cam_at) > 30.0, "panned %s, moved %.0f" % [mv.panned, mv._camera.position.distance_to(cam_at)])
	check("...and Centre shows", m.arena.centre_button != null and m.arena.centre_button.visible, "")
	await _shot("arena0671_panned")
	if m.arena.centre_button != null:
		m.arena.centre_button.pressed.emit()
	await _frames(4)
	check("Centre frames the fight again", not mv.panned and mv.framing and not m.arena.centre_button.visible, "")
	# the pause sheet
	m._open_menu()
	await _frames(3)
	var pt := _text()
	_no_bout("Menu in a match", pt)
	check("Menu in a match: no Let it run; End the match", not ("let it run" in pt.to_lower()) and _button("End the match") != null, pt.left(200))
	m.sheet.close()
	m.arena._run_on()
	await _frames(20)
	# a death made sure of, mid-match: the foe nearest you brought down by you while the rest fight on
	var ev_seen: int = b.events.size()
	var foes_up: Array = b.arena.sides.foe.map(func(id): return b.entities[int(id)]).filter(func(e): return e.alive and e.pos != null)
	if foes_up.size() >= 2 and b.pc_entity().alive:
		foes_up.sort_custom(func(x, y): return Combat.dist(x.pos, b.pc_entity().pos) < Combat.dist(y.pos, b.pc_entity().pos))
		Combat._kill(b, m.defs, b.pc_entity(), foes_up[0])
	var fallen := {}        # id -> hidden while the fight went on about them (each looked at the frame after)
	var slain_toast := ""
	var slain_says := ""
	for k in 30000:
		await process_frame
		while ev_seen < b.events.size():
			var ev: Dictionary = b.events[ev_seen]
			ev_seen += 1
			if String(ev.kind) == "killed" and ev.who.size() > 1:
				var vid := int(ev.who[1])
				var spr = m.map_view._people.get(vid)
				if not fallen.has(vid) and spr != null and m.map_view.fight_near(b.entities[vid].pos):
					fallen[vid] = not spr.visible
				if slain_says == "":
					slain_says = EventText.told(ev, b, m.defs)
		if "slain by" in String(m.hud._toast.text):
			slain_toast = String(m.hud._toast.text)
		if slain_toast == "":   # 0.80: on the fight's screen a death is the fight log's line, not a toast
			slain_toast = _logged("slain by")
		if m.arena.done:
			break
	await _frames(3)
	finished += 1
	var killer_ok := true
	for ev in b.events.filter(func(x): return String(x.kind) == "killed" and x.who.size() > 1):
		var want := "%s was slain by %s." % [EventText._cap(EventText.who_words(b, int(ev.who[1]))), EventText.slayer_words(b, int(ev.who[0]))]
		if EventText.sentence(ev, b, m.defs) != want:   # (told adds "of the band" where the reader may not place them)
			killer_ok = false
	check("in a match the fallen aren't drawn while the fight goes on (%d looked at)" % fallen.size(), not fallen.is_empty() and fallen.values().all(func(h): return h), str(fallen))
	check("...a death says \"<name> was slain by <who struck the last blow>\", toasted or (0.80) in the fight's log", slain_says != "" and killer_ok and slain_toast != "", "%s / %s" % [slain_says, slain_toast])
	print("  " + slain_says)
	await _frames(4)
	var shown_after := 0
	var cam2: Camera2D = m.map_view._camera
	var view2 := Rect2(cam2.get_screen_center_position() - m.map_view.get_viewport_rect().size / cam2.zoom * 0.5, m.map_view.get_viewport_rect().size / cam2.zoom).grow(-8)
	var hidden_after := []
	for vid in fallen:
		var e = b.entities[int(vid)]
		if view2.has_point((Vector2(e.pos) + Vector2(0.5, 0.5)) * 16.0):
			if m.map_view._people[vid].visible:
				shown_after += 1
			else:
				hidden_after.append(e.name)
	check("...and once the match is over, the fallen in sight lie where they fell, named", hidden_after.is_empty(), "still hidden: %s" % [hidden_after])
	var s: Dictionary = m.arena.result
	check("the match ran to its end by itself", m.arena.done, "time %d" % (b.time - int(b.arena.start)))
	var ct := _text()
	_no_bout("the card", ct)
	var rows: Array = _buttons().filter(func(x): return x.has_meta("result_of"))
	var stats := {}
	for r in rows:
		for c in r.find_children("*", "HBoxContainer", true, false):
			if c.has_meta("stat"):
				stats[String(c.get_meta("stat"))] = true
	check("the card: a row each, damage dealt and taken as icons and numbers", rows.size() == s.people.size() and stats.has("damage") and stats.has("hurt")
			and not (" dealt" in ct) and not (" taken" in ct), "%d rows, %s; %s" % [rows.size(), stats.keys(), ct.left(160)])
	print("  match: %s, winner '%s', %d rounds" % [s.why, s.winner, s.rounds])
	await _shot("arena0671_results")
	if not rows.is_empty():
		var who: Dictionary = s.people[0]
		rows[0].pressed.emit()
		await _frames(4)
		var pt2 := _text()
		check("a row opens what they did", String(m.sheet._title.text).ends_with(String(who.name)) and "struck" in pt2 and "landed" in pt2, pt2.left(200))
		_no_bout("a person's sheet", pt2)
		await _shot("arena0671_person")
		m.sheet.dismiss()   # (0.69.1: Back, under the sheet)
		await _frames(4)
		check("...and back to the card", String(m.sheet._title.text).ends_with("the result"), m.sheet._title.text)
	check("the log has every match, each whole", _lines() == finished and ArenaLog.read(log_dir.path_join(ArenaLog.FILE)).all(func(r): return r.has("events") and r.has("fighters") and r.has("outcome")),
			"%d lines, %d matches" % [_lines(), finished])
	# Help
	var page := Help.text("arena", m.defs)
	_no_bout("Help's Arena page", page)
	check("Help's Arena page: no Let it run; the log and the matching are told", not ("let it run" in page.to_lower()) and "log" in page and "matched" in page, page.left(160))
	# --- leave (0.69.1: from the setup, the Arena's root)
	m.arena.open_setup()
	await _frames(2)
	m.sheet.dismiss()
	await _frames(4)
	check("Leave: the real world is back, its clock unmoved", m.world == real and real.time == t0, "%d → %d" % [t0, real.time])
	check("Leave: exactly as it was", _form(real) == before, "the save form differs")
	check("Leave: nothing written to its save while away (only the Arena's log)", _disk() == disk0, "%s / %s" % [disk0, _disk()])
	check("the log folder holds the log alone", DirAccess.get_files_at(log_dir).size() == 1, "%s" % [DirAccess.get_files_at(log_dir)])
	await _real_fight(real)
	_finish()


## 0.67.1, the real world (after the Arena's checks, so nothing above is moved by it): two wolves
## on the player; one is brought down while the other fights on: it isn't drawn, "The wolf slain by
## <you>." is toasted; the fight over, it lies there, named.
func _real_fight(real) -> void:
	m.sheet.close()
	var pc = real.pc_entity()
	var spots := []
	for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 2), Vector2i(-2, -2)]:
		if real.map.walkable(pc.pos + d) and real.structure_at(pc.pos + d) == null:
			spots.append(pc.pos + d)
	if spots.size() < 2:
		check("the real world: room for two wolves by the player", false, "")
		return
	var wolves := []
	for i in 2:
		var w := Animals.spawn_at(real, m.defs, "wolf", spots[i])
		w.hostile = true
		w.ai["pack"] = 99
		wolves.append(w)
	m.map_view.refresh()
	await _frames(3)
	for w in wolves:
		Combat.engage(real, m.defs, w, pc)
	Combat.engage(real, m.defs, pc, wolves[0])
	await _frames(2)
	m._seen_events = real.events.size()
	Combat._kill(real, m.defs, pc, wolves[0])
	var toast := ""
	for k in 8:
		await process_frame
		if "slain by" in String(m.hud._toast.text):
			toast = String(m.hud._toast.text)
		if toast == "":
			toast = _logged("slain by")
	var spr = m.map_view._people.get(wolves[0].id)
	var want := "The wolf was slain by %s." % EventText.mid_name(pc.name)
	check("the real world: a wolf brought down while the other fights on isn't drawn", spr != null and not spr.visible and not wolves[0].alive and not wolves[1].combat.is_empty(), "visible %s" % [spr.visible if spr != null else "-"])
	check("the real world: \"%s\" toasted or (0.80) in the fight's log" % want, toast.begins_with(want), toast)
	await _shot("arena0671_world_slain")
	for id in real.entity_ids():
		Combat.leave_combat(real, real.entities[id])
	await _frames(4)
	check("the real world: the fight over, the wolf lies where it fell", spr != null and spr.visible, "")
	await _shot("arena0671_world_after")
