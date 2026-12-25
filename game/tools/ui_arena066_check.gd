extends SceneTree
## 0.66: the Arena on the real screen, headless. Menu → Arena, in the You card → the setup sheet (your side, the opponents, the grounds, the sliders) → Start:
## the bout's world on screen, the real one put aside and saved no more → the match runs by itself
## (0.67.1: no more "let it run") to its card (rounds, each person, the winner) → Again: Fight off
## pauses it, on runs it, Flee ends it →
## Leave: the real world back exactly as it was (its save form, its clock, the file on disk), its
## own map view on screen.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_arena066_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review; with
## `--ground home` the shots' bout is on the home ground.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const ArenaView := preload("res://view/arena_view.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var ground := "field"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--ground")
	if i >= 0 and i + 1 < args.size():
		ground = String(args[i + 1])
	var wd := args.find("--world-dir")
	if wd >= 0 and wd + 1 < args.size():
		ArenaView.log_dir = String(args[wd + 1]).path_join("arena_log")   # 0.67.1: the matches' log, beside the check's world
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 30000:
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
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b))


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start) and b.is_visible_in_tree():
			return b
	return null


func _text() -> String:
	var labels: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree())
	return " | ".join(labels.map(func(l): return String(l.text)))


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


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	var real = m.world
	var pc = real.pc_entity()
	if Inventory.count(pc.inventory, "spear") == 0 and shots == "":
		Inventory.add(pc.inventory, "spear", 1)
		real.ledger_change("spear", 1)
	pc.stance = {"intent": "aggressive", "method": pc.stance.get("method", "melee")}
	m._save_now()
	await _frames(2)
	var real_view = m.map_view
	# --- the menu's card
	m._open_menu()
	await _frames(2)
	# 0.99 (menu_no_arena; the designer: "Drop the Arena button from "You" in the main menu"): no Arena
	# on the menu; Faith in its cell. The screen itself is still checked, opened as the button did.
	var arena_buttons: Array = m.menu.find_children("*", "Button", true, false).filter(func(b): return String(b.text).begins_with("Arena"))
	check("Menu: no Arena button", arena_buttons.is_empty() and m.menu.arena_button == null, "%d" % arena_buttons.size())
	check("Menu: Faith in the You card", m.menu.faith_button != null and m.menu.faith_button.is_visible_in_tree() and m.menu.faith_button.get_parent() == m.menu.story_button.get_parent(), "")
	# 0.99 (menu_leave_home): Leave home in the Home card, beside Fights, not in the world's section
	var lh = m.menu.leave_home_button
	var fights_b = m.menu.find_children("*", "Button", true, false).filter(func(b): return String(b.text) == "Fights")
	check("Menu: Leave home is in the Home card", lh != null and not fights_b.is_empty() and lh.get_parent() == fights_b[0].get_parent(), "")
	m.menu.arena_pressed.emit()
	await _frames(3)
	check("the setup sheet opens over the map", m.sheet.visible and not m.menu.visible and String(m.sheet._title.text).begins_with("Arena"), m.sheet._title.text)
	await _shot("arena_setup_top")
	var t := _text()
	check("setup: your side, the opponent, the ground, the speeds", "Your side" in t and "Opponent" in t and "Ground" in t and "Speeds" in t, t.left(300))
	check("setup: you are in it", _buttons().any(func(b): return String(b.text).begins_with(pc.name + " (you)")), "")
	for f in ["Bandit band", "Wolf pack", "Wild boars", "Restless dead", "Band with a caster", "Mirror match"]:
		if _button(f) == null:
			check("setup: " + f, false, "missing")
	for g in ["Open field", "Behind a palisade", "Woods", "Your home", "Bridge over a river"]:
		if _button(g) == null:
			check("setup: " + g, false, "missing")
	# the sliders: the exact value shown, 1.00 marked
	var sliders: Array = m.sheet._rows.find_children("*", "HSlider", true, false).filter(func(s): return not _going(s))
	check("setup: two sliders", sliders.size() == 2, "%d" % sliders.size())
	var atk = sliders.filter(func(s): return s.get_meta("slider_of", "") == "attack_speed")
	if not atk.is_empty():
		atk[0].value = 1.5
		await _frames(1)
		var shown: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return l.get_meta("value_of", "") == "attack_speed")
		check("the slider sets the multiplier and shows it", absf(float(ArenaView.last.tuning.attack_speed) - 1.5) < 1e-6 and not shown.is_empty() and shown[0].text == "×1.50",
				"%s %s" % [ArenaView.last.tuning, shown[0].text if not shown.is_empty() else "-"])
	var minus: Array = _buttons().filter(func(b): return b.text == "−")
	if not minus.is_empty():
		minus[1].pressed.emit()   # charge speed down a notch
		await _frames(1)
		check("−: charge speed 0.95", absf(float(ArenaView.last.tuning.charge_speed) - 0.95) < 1e-6, "%s" % ArenaView.last.tuning)
	_button("Bandit band" if ground != "home" else "Mirror match").pressed.emit()
	await _frames(2)
	_button({"field": "Open field", "home": "Your home"}.get(ground, "Open field")).pressed.emit()
	await _frames(2)
	await _shot("arena_setup")
	var before := _form(real)
	var t0: int = real.time
	var disk0 := _disk()
	# --- start: the bout's world on the screen
	_button("Start the match").pressed.emit()
	await _frames(3)
	var a = m.world
	check("start: the bout's world is on the screen", a != real and not a.arena.is_empty() and m._in_arena() and m.map_view != real_view and not real_view.visible,
			str(a.arena.keys()))
	check("start: the sliders are the bout's tuning, and only the bout's", absf(float(a.tuning.attack_speed) - 1.5) < 1e-6 and absf(float(a.tuning.charge_speed) - 0.95) < 1e-6 and real.tuning.is_empty(),
			"%s / %s" % [a.tuning, real.tuning])
	var fight_seen := false
	var holding_seen := false
	for i in 4000:
		await process_frame
		fight_seen = fight_seen or m.hud.in_fight_mode()
		holding_seen = holding_seen or m.holding
		if i == (12 if ground == "home" else 30):
			await _shot("arena_running")
		if m.arena.done:
			break
	await _frames(3)   # (the card is laid out the frame after: the screen leaves the fight's first)
	check("0.67.1: the match runs by itself from the start, the fight's screen", holding_seen and fight_seen, "holding %s fight %s" % [holding_seen, fight_seen])
	check("the match ends", m.arena.done, "time %d" % (a.time - int(a.arena.start)))
	var s: Dictionary = m.arena.result
	check("the card: rounds, the people, the winner", m.sheet.visible and String(m.sheet._title.text).begins_with("Match 1 · the result") and int(s.get("rounds", 0)) > 0
			and m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("result_of") and not _going(b)).size() == s.people.size()
			and m.sheet._rows.find_children("*", "Label", true, false).any(func(l): return l.has_meta("winner")),
			"%s" % s)
	check("the card: Again, and Back to the setup (0.69.1)", _button("Again") != null and m.sheet.close_button.text == "Back", _text().left(200))
	print("  bout 1: %s, winner '%s', %d rounds, fell %s, broke %s" % [s.why, s.winner, s.rounds, s.fell, s.broke])
	await _shot("arena_results")
	check("nothing was saved while in the Arena", _disk() == disk0 or _disk_since(disk0), "%s / %s" % [disk0, _disk()])
	var disk1 := _disk()
	# --- again, played: the player's own fight
	_button("Again").pressed.emit()
	await _frames(3)
	var b = m.world
	check("Again: a fresh copy", b != a and b != real and int(b.arena.bout) == 2 and b.time == int(b.arena.start), "%s" % b.arena.get("bout"))
	await _frames(10)
	m.hud.hold_button.button_pressed = false   # the Fight toggle: off pauses it
	await _frames(2)
	var t_b: int = b.time
	await _frames(30)
	check("played: Fight off, time waits", b.time == t_b and not m.holding, "%d game s" % (b.time - t_b))
	m.hud.hold_button.button_pressed = true   # the Fight toggle
	await _frames(40)
	check("played: Fight on runs the match", b.time > t_b and m.hud.in_fight_mode(), "%d game s, fight mode %s" % [b.time - t_b, m.hud.in_fight_mode()])
	if shots != "":
		await _frames(60)   # (the pictures: till the sides meet)
	await _shot("arena_play")
	var over_first: bool = m.arena.done   # (the pictures' run may see it won first)
	m._flee()   # (0.80: Flee is on the Stance sheet: its row calls this)
	await _frames(3)
	if not over_first:
		check("Flee ends the bout", m.arena.done and String(m.arena.result.get("why", "")) == "fled" and m.sheet.visible, "%s" % m.arena.result.get("why", ""))
	# --- the menu in the Arena is the Arena's
	m.sheet.close()
	await _frames(2)
	m._open_menu()
	await _frames(2)
	check("Menu in the Arena: the bout's card, not the real menu", not m.menu.visible and m.sheet.visible and String(m.sheet._title.text).ends_with("the result"), "")
	# --- leave (0.69.1: Back to the setup, then its Leave arena)
	m.sheet.dismiss()
	await _frames(2)
	m.sheet.dismiss()
	await _frames(4)
	check("Leave: the real world is back", m.world == real and not m._in_arena() and m.map_view == real_view and real_view.visible, "")
	check("Leave: its clock did not move", real.time == t0, "%d → %d" % [t0, real.time])
	check("Leave: exactly as it was", _form(real) == before, "the save form differs")
	check("Leave: nothing written to its save while away", _disk() == disk1, "%s / %s" % [disk1, _disk()])
	m._save_now()
	await _frames(1)
	check("after: saving works again", _disk() != disk1, "")
	_finish()


## The world on disk changed between the setup and the card only by the save on the way in (the
## real world as it stood, which had no changes to write: so none).
func _disk_since(_was: String) -> bool:
	return false
