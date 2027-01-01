extends SceneTree
## 0.98 (npe_switch) the way the phone starts: from the loading screen (view/boot.tscn), with its
## title. A first launch founds the real world; "Try as a new player" starts the game again from the
## loading screen: the title says it is a trial and offers the way back, and past it the new-world
## screens open as on a first launch; a trial world is begun; the title's "Back to my world" (two
## taps) starts the game again on the real world, byte for byte, and its title offers no way back.
## Needs a display (xvfb-run): the title is not made headless.
##   xvfb-run -a godot --path game --fixed-fps 60 --script res://tools/ui_npe098_boot_check.gd -- --world-dir /abs/dir/world

const Trial := preload("res://sim/save/trial.gd")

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
	root.add_child(load("res://view/boot.tscn").instantiate())


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 90000:
		print("FAIL timed out")
		quit(1)
	if not started:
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


## The game the loading screen made, once it is up behind its title.
func _game() -> Node:
	for i in 20000:
		for c in root.get_children():
			if c.has_method("_switch_trial") and not c.is_queued_for_deletion() and c.world != null and c.hud != null and not c._booting:
				return c
		await process_frame
	return null


func _past_title() -> void:
	for i in 20000:
		if is_instance_valid(m.title) and not m.title.hold:
			break
		await process_frame
	if is_instance_valid(m.title):
		m.title.dismiss()
	for i in 600:
		if m.new_world != null or not is_instance_valid(m.title):
			break
		await process_frame
	await _frames(4)


func _begin_new_world() -> void:
	for i in 600:
		if m.new_world != null:
			break
		await process_frame
	var nw = m.new_world
	if nw == null:
		return
	for i in nw.pages.size() - 1:
		nw.next()
	nw.next()
	for i in 36000:
		if m.new_world == null:
			break
		await process_frame
	await _frames(3)
	if m.sheet.visible:
		m.sheet.close()


func _watch_restart() -> void:
	_next = null
	m.restarted.connect(func(nx):
		_next = nx
		_sums_at_switch = _sums(dir), CONNECT_ONE_SHOT)


func _run() -> void:
	var base := Trial.base_of(dir)
	m = await _game()
	check("1: the loading screen started the game", m != null and m._from_boot, str(m))
	if m == null:
		quit(1)
		return
	await _past_title()
	check("1: a first launch opens the new-world screens after the title", m.new_world != null and not m.trial, str(m.new_world))
	await _begin_new_world()
	m._save_now()
	m.store.flush()
	var real := _sums(dir)
	var real_seed: int = m.world.world_seed
	check("1: the real world is saved", Trial.has_world(dir), str(real.keys()))
	_watch_restart()
	m._switch_trial("begin")
	await _frames(2)
	check("2: started again from the loading screen", _next != null and _next.get_script() != null and String(_next.get_script().resource_path).ends_with("boot.gd") and current_scene == _next, str(_next))
	m = await _game()
	check("2: a trial, with nothing in the world folder", m != null and m.trial and _sums_at_switch.is_empty() and _sums(base.path_join(Trial.KEPT)) == real, "")
	for i in 20000:
		if is_instance_valid(m.title) and not m.title.hold:
			break
		await process_frame
	await _frames(2)
	check("2: the title says it is a trial and offers the way back", is_instance_valid(m.title) and m.title.back_button != null and m.title.back_button.is_visible_in_tree(), "")
	await _past_title()
	check("2: past it, the new-world screens open as on a first launch", m.new_world != null and m._saves_held, str(m.new_world))
	await _begin_new_world()
	check("3: the trial's world begun and saved", Trial.has_world(dir) and m.world.world_seed != real_seed, "")
	m._show_title_again()
	await _frames(3)
	_watch_restart()
	var b: Button = m.title.back_button if is_instance_valid(m.title) else null
	check("3: the title shown again in a trial offers the way back", b != null and b.is_visible_in_tree(), "")
	if b != null:
		b.pressed.emit()
		await _frames(2)
		b.pressed.emit()
	for i in 600:
		if _next != null:
			break
		await process_frame
	check("4: the title's second tap went back", _next != null and _sums_at_switch == real, "%s" % [_sums_at_switch.keys()])
	m = await _game()
	check("4: the real world opens as it was", m != null and not m.trial and m.world.world_seed == real_seed, "")
	for i in 20000:
		if is_instance_valid(m.title) and not m.title.hold:
			break
		await process_frame
	check("4: its title offers no way back", is_instance_valid(m.title) and m.title.back_button == null, "")
	check("4: the trial is in trials/1", Trial.has_world(base.path_join("trials/1/world")) and not Trial.active(dir), "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
