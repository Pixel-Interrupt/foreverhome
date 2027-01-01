extends SceneTree
## 0.98 (npe_switch) on the real screen: "Try as a new player" and "Back to my world".
##  1. A first launch founds the real world (the new-world screens, Begin); the menu offers "Try as a
##     new player" and not "Back to my world".
##  2. Try: a confirm card says the world is kept safe; yes, the game starts again with no world on
##     disk, the new-world screens open as on a first launch, nothing is saved meanwhile, the real
##     world's folder is kept whole aside, and the screen's session memories are gone.
##  3. The trial's world is begun (its own seed) and saved to the world folder; the menu now shows
##     "Back to my world"; the title, shown in a trial, says so and goes back with two taps; a trial's
##     Begin again sheet (the end of a life) offers it too.
##  4. Back: the trial goes to trials/1 with its logs, the real world comes back byte for byte and
##     opens as it was (seed, character, save number); no trial any more.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_npe098_check.gd -- --world-dir /abs/dir/world --new-world

const Trial := preload("res://sim/save/trial.gd")
const TitleScreen := preload("res://view/title_screen.gd")
const Sheet := preload("res://view/sheet.gd")

var m
var n := 0
var failed := 0
var started := false
var dir := ""
var _next = null
var _sums_at_switch := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	dir = ProjectSettings.globalize_path(args[args.find("--world-dir") + 1])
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
	if started or not is_instance_valid(m) or m.world == null or m.hud == null or n < 4:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _sums(d: String, rel := "") -> Dictionary:
	var out := {}
	var da := DirAccess.open(d.path_join(rel))
	if da == null:
		return out
	for f in da.get_files():
		out[rel.path_join(f)] = FileAccess.get_md5(d.path_join(rel).path_join(f))
	for sub in da.get_directories():
		out.merge(_sums(d, rel.path_join(sub)))
	return out


func _button(node: Node, words: String) -> Button:
	for b in node.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and b.is_visible_in_tree() and String(b.text).begins_with(words):
			return b
	return null


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	return " | ".join(bits)


## Begins the world on the new-world screens with what they suggest, waiting out the founding.
func _begin_new_world() -> void:
	var nw = m.new_world
	for i in nw.pages.size() - 1:
		nw.next()
	nw.next()   # Begin
	for i in 36000:
		if m.new_world == null:
			break
		await process_frame
	await _frames(3)
	if m.sheet.visible:
		m.sheet.close()   # the dream's offer: "No, wake now"


## Presses `words` on the sheet and waits for the game that takes this one's place.
func _switch(words: String) -> void:
	_next = null
	m.restarted.connect(func(nx):
		_next = nx
		_sums_at_switch = _sums(dir), CONNECT_ONE_SHOT)
	var b := _button(m.sheet, words)
	check("the card's %s button" % words, b != null, _sheet_text())
	if b == null:
		return
	b.pressed.emit()
	for i in 600:
		if _next != null:
			break
		await process_frame
	m = _next
	for i in 600:
		if is_instance_valid(m) and m.world != null and m.hud != null and not m._booting:
			break
		await process_frame
	await _frames(4)


func _run() -> void:
	var base := Trial.base_of(dir)
	# --- 1. a first launch: the real world ---
	check("1: a first launch opens the new-world screens", m.new_world != null and m._saves_held and not m.trial, "nw %s held %s" % [m.new_world, m._saves_held])
	await _begin_new_world()
	var real_seed: int = m.world.world_seed
	var real_name: String = m.world.pc_entity().name
	m._command({"type": "advance", "seconds": 600})
	m._save_now()
	m.store.flush()
	var real_seq: int = m.world.save_seq
	var real := _sums(dir)
	check("1: the real world is saved", Trial.has_world(dir) and real.size() >= 2 and not m._saves_held, str(real.keys()))
	m._open_menu()
	check("1: the menu offers Try as a new player, not Back", m.menu.try_button.is_visible_in_tree() and not m.menu.back_button.visible, "")
	# --- 2. try ---
	Sheet._open_folds["test|fold"] = true
	m._confirm_try()
	var t := _sheet_text()
	check("2: the confirm card says the world is kept safe and how to come back", m.sheet.visible and "kept safe, unchanged" in t and "Back to my world" in t and not m.menu.visible, t)
	var old = m
	await _switch("Start fresh")
	check("2: the game started again", is_instance_valid(m) and m != old and not is_instance_valid(old), str(m))
	check("2: nothing of the world left in the world folder", _sums_at_switch.is_empty(), str(_sums_at_switch.keys()))
	var kept := _sums(base.path_join(Trial.KEPT))
	check("2: the real world's folder kept whole aside", kept == real, "%s vs %s" % [kept.keys(), real.keys()])
	check("2: a trial, opening as a first launch does", m.trial and m.new_world != null and m._saves_held, "trial %s nw %s held %s" % [m.trial, m.new_world, m._saves_held])
	check("2: nothing saved while the screens are up", not Trial.has_world(dir), str(_sums(dir).keys()))
	check("2: the screen's session memories gone", Sheet._open_folds.is_empty(), str(Sheet._open_folds))
	# --- 3. the trial ---
	await _begin_new_world()
	check("3: the trial's world is begun and saved in the world folder", Trial.has_world(dir) and m.world.world_seed != real_seed and _sums(base.path_join(Trial.KEPT)) == real, "seed %d" % m.world.world_seed)
	m._open_menu()
	check("3: the menu shows Back to my world", m.menu.back_button.is_visible_in_tree() and m.menu.try_button.is_visible_in_tree(), "")
	m.menu.hide()
	var title = TitleScreen.new()
	root.add_child(title)
	await _frames(2)
	var heard := [0]
	title.back_pressed.connect(func(): heard[0] += 1)
	check("3: the title says it is a trial and offers the way back", title.back_button != null and title.back_button.visible and "your own world is kept safe" in title._trial_line.text, "")
	if title.back_button != null:
		title.back_button.pressed.emit()
		check("3: one tap only arms it", heard[0] == 0 and "Tap again" in title.back_button.text, title.back_button.text)
		title.back_button.pressed.emit()
		check("3: the second tap goes back", heard[0] == 1, str(heard[0]))
	title.queue_free()
	m._open_begin_again()
	check("3: a trial's Begin again offers Back to my world", _button(m.sheet, "Back to my world") != null, _sheet_text())
	m.sheet.close()
	m._dream().offer()
	check("3: the dream is offered in a trial as on a first start", m.sheet.visible and String(m.sheet.close_button.text) == "No, wake now", "")
	m.sheet.close()
	# --- 4. back ---
	m._confirm_back()
	await _switch("Go back")
	check("4: the real world came back byte for byte", _sums_at_switch == real, "%s vs %s" % [_sums_at_switch, real])
	check("4: and opens as it was", not m.trial and m.world.world_seed == real_seed and m.world.pc_entity().name == real_name and m.world.save_seq == real_seq, "%d %s %d" % [m.world.world_seed, m.world.pc_entity().name, m.world.save_seq])
	check("4: no trial and nothing kept aside", not Trial.active(dir) and not Trial.pending(dir) and not DirAccess.dir_exists_absolute(base.path_join(Trial.KEPT)), "")
	check("4: the trial is kept in trials/1 with its world and logs", Trial.has_world(base.path_join("trials/1/world")) and DirAccess.dir_exists_absolute(base.path_join("trials/1/logs")) and FileAccess.file_exists(base.path_join("trials/1/trial.json")), str(_sums(base.path_join("trials")).keys()))
	m._open_menu()
	check("4: the menu shows no way back", not m.menu.back_button.visible, "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
