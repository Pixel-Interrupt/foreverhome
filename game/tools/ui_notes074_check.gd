extends SceneTree
## 0.74, the playtest notes on the real screen:
##  - "Would be good to have a toggle on the minimap for the realm stuff (borders and pacts) as they
##    can obscure map features": a switch under the land map hides the villages' grounds, the pact
##    lines and the flags of help said yes to; shown by default; the choice kept in the settings;
##  - "Notifications in red should be significant or bad, not just 'you turned on path building as
##    you walk'": turning laying as you walk on says so in ink, not ember or red;
##  - "Autumn notification interrupted and reset my road progress (which is like 4 hours)": the season's
##    card coming up while a tile is being cleared and laid as you walk, or laid here, keeps what was
##    done; Build (the toggle) carries it on to the end;
##  - the one-off "Lay an earth path here" on a tree says it fells and grubs first.
##   godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_notes074_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## tests/test_ui_notes074.py runs it (under xvfb-run where installed).

const Paths := preload("res://sim/systems/paths.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Flags := preload("res://sim/systems/flags.gd")
const Clock := preload("res://sim/core/clock.gd")
const Minimap := preload("res://view/minimap.gd")
const Palette := preload("res://view/palette.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var scratch := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--world-dir")
	if i >= 0 and i + 1 < args.size():
		scratch = String(args[i + 1])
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


func _until(cond: Callable, most: int) -> bool:
	for i in most:
		if cond.call():
			return true
		await process_frame
	return cond.call()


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


func _button(start: String) -> Button:
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not _going(b) and String(b.text).begins_with(start) and b.is_visible_in_tree():
			return b
	return null


## 0.82: Build's Paths is a fold: opened (by its button, as a thumb would) if it is shut.
func _open_paths() -> void:
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not _going(b) and b.has_meta("fold") and String(b.text).begins_with("Paths") and not bool(b.get_meta("fold_open", false)):
			b.pressed.emit()
			await _frames(4)
			return


## A hold on the row (the Build tab is terse: what a row says is in the card a hold shows).
func _held(b: Button) -> String:
	if b == null:
		return ""
	b.toggle_mode = true
	b.set_pressed_no_signal(true)
	b.button_down.emit()
	await _frames(40)
	if is_instance_valid(b):
		b.set_pressed_no_signal(false)
		b.toggle_mode = false
		b.set_meta("long_fired", false)   # (the tap after it is a tap)
	return String(m.sheet._detail_body.text) if m.sheet._detail.visible else ""


func _text() -> String:
	var labels: Array = m.sheet.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree())
	return " | ".join(labels.map(func(l): return String(l.text)))


## The colour of the newest toast with these words, or null.
func _toast_colour(words: String):
	for i in range(m.hud._stack.size() - 1, -1, -1):
		if String(m.hud._stack[i].text).contains(words):
			return m.hud._stack[i].colour
	return null


## A grass tile beside a forest tile (outside every place), nearest the player: [grass, forest].
func _edge(w, from: Vector2i) -> Array:
	var best := []
	var best_d := 1 << 30
	for y in range(maxi(2, from.y - 80), mini(w.map.height - 3, from.y + 80)):
		for x in range(maxi(2, from.x - 80), mini(w.map.width - 3, from.x + 80)):
			var at := Vector2i(x, y)
			var dd: int = absi(x - from.x) + absi(y - from.y)
			if dd >= best_d or w.map.terrain_at(at) != "forest" or w.structure_at(at) != null or not w.map.place_at(at).is_empty():
				continue
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var g: Vector2i = at + d
				if w.map.terrain_at(g) == "grass" and w.structure_at(g) == null and w.map.place_at(g).is_empty() and w.dwelling_at(g) == null:
					best = [g, at]
					best_d = dd
					break
	return best


func _calm(w) -> void:
	var pc = w.pc_entity()
	for id in w.entity_ids():   # (no offers while the clock runs: an offer stops it)
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	pc.ai.erase("offer")
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._stop_time()
	_calm(w)
	await _frames(5)

	# --- 1: the realm's overlay on the land map, on and off, and kept
	Minimap.settings_path = scratch.path_join("settings.cfg") if scratch != "" else "user://notes074_settings.cfg"
	var mm = m.minimap
	mm.load_realm()
	check("the realm is shown by default", mm.realm_shown and mm.realm_switch != null and mm.realm_switch.button_pressed)
	mm.toggle()
	await _frames(6)
	mm.set_zoom(6.0)   # (close enough for the grounds to show in the shots)
	await _frames(6)
	var fill_on: int = int(mm.ground_drawn.fill)
	var pacts_on: int = mm.pacts_drawn
	print("  shown: %d grounds, %d pact lines" % [fill_on, pacts_on])
	check("shown, the villages' grounds are drawn", fill_on > 0, "%s" % [mm.ground_drawn])
	await _shot("realm_shown")
	mm.realm_switch.button_pressed = true
	mm.realm_switch.button_pressed = false   # (a tap: toggled emits)
	await _frames(6)
	check("switched off, no grounds and no pact lines", int(mm.ground_drawn.fill) == 0 and int(mm.ground_drawn.line) == 0 and mm.pacts_drawn == 0, "%s %d" % [mm.ground_drawn, mm.pacts_drawn])
	await _shot("realm_hidden")
	var asked_at: Vector2i = pc.pos + Vector2i(3, 0)
	mm._asked = [{"id": Flags.ASKED_ID, "x": asked_at.x, "y": asked_at.y, "note": "Help build", "t": w.time, "ask": 1}]
	var tap: Vector2 = mm.flag_foot(mm._asked[0]) - Vector2(0.0, 4.0)
	check("switched off, a help flag isn't there to tap", mm.flag_at(tap) == -1, "%d" % mm.flag_at(tap))
	mm.realm_shown = true
	check("switched on, it is", mm.flag_at(tap) == Flags.ASKED_ID, "%d" % mm.flag_at(tap))
	mm.realm_shown = false
	var cfg := ConfigFile.new()
	cfg.load(Minimap.settings_path)
	check("the choice is kept in the settings", cfg.get_value("map", "realm", true) == false)
	mm.realm_shown = true
	mm.load_realm()
	check("and read back", not mm.realm_shown and not mm.realm_switch.button_pressed)
	mm.set_realm(true)
	await _frames(4)
	check("on again, the grounds are back", int(mm.ground_drawn.fill) == fill_on, "%s" % [mm.ground_drawn])
	mm.toggle()
	await _frames(3)

	# --- the woods' edge near the player, an axe in hand
	var e := _edge(w, pc.pos)
	check("a woods' edge to lay into", not e.is_empty())
	if e.is_empty():
		_end()
		return
	var from: Vector2i = e[0]
	var tree: Vector2i = e[1]
	var d: Vector2i = tree - from
	pc.pos = from
	pc.action = null
	Inventory.add(pc.inventory, "axe", 1)
	w.ledger_change("axe", 1)
	m.map_view.centre()
	await _frames(10)

	# --- 2: the pave toggle's toast is ink, not red
	m._open_build_list()
	await _frames(4)
	await _open_paths()
	var row := _button("Lay an earth path as I walk")
	check("the Build tab has laying as you walk", row != null, _text())
	if row != null:
		row.pressed.emit()
		await _frames(4)
	var col = _toast_colour("as you walk")
	check("turning it on says so in ink", col != null and col != Palette.HEARTH and col != Palette.DANGER, "%s %s" % [col, m.hud.toasts_up()])
	check("and it is on", String(pc.ai.get("pave", "")) == "earth_path")
	m.sheet.close()
	await _frames(3)
	await _shot("pave_toast")

	# --- 3: the season's card while the tile is cleared and laid as you walk
	m._on_pad(d)
	var on_it := await _until(func(): return pc.pos == tree and pc.action != null and pc.action.has("lay"), 2400)
	m._on_pad_released()   # (a tap: the step, and the tile's work, finish by themselves)
	check("the step into the woods waits on its clearing", on_it and pc.action.has("clear"), "%s %s" % [pc.pos, pc.action])
	var whole: int = int(pc.action.get("lay_whole", 0))
	var going := await _until(func(): return pc.action != null and pc.action.has("lay") and int(pc.action.lay_left) * 10 < whole * 8, 6000)
	check("the clearing gets under way", going, "%s" % [pc.action])
	m._season_due = "autumn"   # (as the clock passing into autumn sets it)
	await _until(func(): return m.season_card.visible, 30)
	await _frames(10)
	check("the season's card comes up", m.season_card.visible)
	var left_then: int = int(pc.action.get("lay_left", -1)) if pc.action != null else -1
	await _frames(30)
	await _shot("season_card_over_the_clearing")
	check("under the card the tile's work is kept", pc.action != null and pc.action.type == "walk" and pc.action.has("lay") and int(pc.action.lay_left) == left_then and left_then > 0,
			"%s (left %d)" % [pc.action, left_then])
	m.season_card._button.pressed.emit()
	await _frames(10)
	check("still kept once the card is gone", pc.action != null and pc.action.has("lay") and int(pc.action.lay_left) == left_then, "%s" % [pc.action])
	m._refresh_hud()
	check("the status says to tap Build", String(m.hud._status.text).contains("Tap Build to carry on"), m.hud._status.text)
	check("the toggle says Build", String(m.hud.hold_button.text).begins_with("Build"), m.hud.hold_button.text)
	await _shot("after_the_card")
	m.hud.hold_button.button_pressed = true
	var laid := await _until(func(): return Paths.at(w, tree) == "earth_path", 20000)
	check("Build carries it on: the tree felled and the path laid", laid and not w.map.has_tag(tree, "forest"), "%s on %s (%s)" % [Paths.at(w, tree), w.map.terrain_at(tree), pc.action])
	var stopped := await _until(func(): return not m.hud.hold_button.button_pressed, 300)
	check("and the toggle goes off with the tile done", stopped)
	await _frames(5)
	m._stop_time()
	m._command({"type": "pave", "path": ""})
	_calm(w)
	await _frames(5)

	# --- 4 and 3: the one-off on a tree, and the card over it
	for st in pc.inventory.duplicate():   # (the first tree's timber and roots: room for the next's)
		if String(st.item) != "axe":
			Inventory.take(pc.inventory, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(st.qty))
	var e2 := _edge(w, pc.pos)
	var tree2: Vector2i = e2[1]
	pc.pos = tree2
	pc.action = null
	m.map_view.centre()
	await _frames(6)
	m._open_build_list()
	await _frames(4)
	await _open_paths()
	var here := _button("Earth path here")
	var words: String = await _held(here)
	check("Lay here on a tree says it fells and grubs first", here != null and not here.disabled and words.contains("Fell timber and grub out stumps first"), words)
	await _shot("lay_here_on_a_tree")
	if here != null:
		here.pressed.emit()
	await _frames(4)
	check("the one-off starts with the clearing", pc.action != null and pc.action.type == "lay_path" and pc.action.has("clear"), "%s" % [pc.action])
	var part := await _until(func(): return pc.action != null and int(pc.action.progress) * 3 > int(pc.action.get("clear_s", 1)), 6000)
	check("under way", part)
	await _shot("clearing_the_way")
	m._season_due = "winter"
	await _until(func(): return m.season_card.visible, 30)
	await _frames(10)
	var had: int = int(pc.action.progress) if pc.action != null else -1
	await _frames(30)
	check("under the card the one-off keeps its progress", pc.action != null and int(pc.action.progress) == had and had > 0, "%s had %d" % [pc.action, had])
	m.season_card._button.pressed.emit()
	await _frames(5)
	m._open_build_list()   # Build → the same row again carries on
	await _frames(4)
	await _open_paths()
	var again := _button("Earth path here")
	var said: String = await _held(again)
	check("the row says it carries on", said.contains("carry on where you left off"), said)
	if again != null:
		again.pressed.emit()
	await _frames(4)
	check("laying here again keeps what was done", pc.action != null and int(pc.action.progress) >= had, "%s had %d" % [pc.action, had])
	var done := await _until(func(): return Paths.at(w, tree2) == "earth_path", 20000)
	check("and it is laid", done, "%s %s" % [Paths.at(w, tree2), pc.action])
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
