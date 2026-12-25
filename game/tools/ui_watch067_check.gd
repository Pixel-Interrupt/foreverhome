extends SceneTree
## 0.67 on the real screen (sim/systems/strike.gd, flags.gd; view/minimap.gd, map_view.gd): a band's
## demand says "The village will post a watch" and so does its card once refused; a hold on the
## minimap opens a note box that stands above the phone's keyboard (0.64's lift; the dev PC has none:
## `Keyboard.fake`), Place flag puts the pennant on the minimap and on the big map with its note; the
## world saved and loaded shows it on both again; a tap on the flag reads it, and Remove takes it away.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_watch067_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## `--shots` (under xvfb-run at 411x888): pictures for the review. Prints PASS/FAIL per step, then
## "ALL PASS" or "FAILED n".

const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Story := preload("res://sim/systems/story.gd")
const Flags := preload("res://sim/systems/flags.gd")
const Codec := preload("res://sim/save/codec.gd")
const Keyboard := preload("res://view/keyboard.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")

const KB := 420.0   # a phone keyboard's height in screen units (411 x 888 portrait), about

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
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


func _text() -> String:
	var labels: Array = m.sheet.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree())
	return " | ".join(labels.map(func(l): return String(l.text)))


func _edit() -> LineEdit:
	for e in m.sheet.find_children("*", "LineEdit", true, false):
		if not _going(e) and e.is_visible_in_tree():
			return e
	return null


func _touch(at: Vector2, down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = down
	ev.position = at
	m.minimap._view_input(ev)


## Holds a finger on the minimap at view point `at` until the flag's sheet opens (real time: the
## hold is LONG_MS of the wall clock), at most `frames` frames.
func _hold(at: Vector2, frames := 600) -> bool:
	_touch(at, true)
	for i in frames:
		await process_frame
		if m.sheet.visible and String(m.sheet._title.text).begins_with("A flag"):
			_touch(at, false)
			return true
	_touch(at, false)
	return false


func _finish() -> void:
	Keyboard.fake = -1.0
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _run() -> void:
	m._new_world_due = false   # (the world the check made is the one played: no new world's pages over it)
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m._close_new_world()   # (run with --no-new-world it never opens)
	var w = m.world
	var defs = m.defs
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = 1 << 40   # (no offers over the sheets)
	var vh: float = m.get_viewport().get_visible_rect().size.y
	await _frames(2)
	# --- the warning ------------------------------------------------------------------------------
	var st = Places.stores(w, defs, Places.area(w, "homestead"))[0]
	Inventory.add(st.storage, "coin", 300)
	w.ledger_change("coin", 300)
	Prosperity._memo = {}
	# (0.97: a world begins by joining a village, so its head is a villager, who would answer the
	# band. This check is about the player's answer: the player heads it, as a founder does)
	var hpe = load("res://sim/systems/trouble.gd").place_entity(w, "homestead")
	if hpe != null:
		hpe.ai["head"] = w.pc
	check("the player heads the village", Places.head_of(w, defs, "homestead") != null and int(Places.head_of(w, defs, "homestead").id) == int(w.pc))
	check("a band comes", Story._fire_greedy(w, defs, "homestead", "greedy", {"n": 3}))
	var pc = w.pc_entity()
	for i in 40:
		if pc.ai.has("petition"):
			if String(pc.ai.petition.get("kind", "")) == "greedy":
				break
			# (the world's seed is random: on some worlds a neighbour's head brings an offer of
			# protection first, with a band on the way. Not this check's: refused, as Talk would)
			m._command({"type": "petition", "choice": "refuse"})
			pc.ai.erase("petition")
		Sim.run(w, defs, Clock.HOUR)
		for nid in defs.ids("needs"):
			pc.needs[nid] = 100.0
	check("the band's demand is the petition", String(pc.ai.get("petition", {}).get("kind", "")) == "greedy", str(pc.ai.get("petition", {})))
	m._open_petition()
	await _frames(3)
	var refuse := _button("Refuse")
	var t := _text()
	check("the demand's Refuse says the village will post a watch", t.contains("The village will post a watch") and not t.contains("in the night"), t.substr(0, 300))
	await _shot("demand_watch")
	if refuse != null:
		refuse.pressed.emit()
		refuse.pressed.emit()   # (0.69.1: a second tap decides it)
	await _frames(4)
	t = _text()
	check("refused, the band's card: the village will post a watch", m.sheet.visible and t.contains("The village will post a watch") and not t.contains("tonight"), t.substr(0, 300))
	await _shot("band_card_watch")
	m.sheet.close()
	await _frames(2)
	# --- a flag from the minimap --------------------------------------------------------------------
	m.minimap.toggle()
	await _frames(4)
	m.minimap.set_zoom(4.0)
	await _frames(3)
	var tile: Vector2i = pc.pos + Vector2i(2, -2)
	var at: Vector2 = m.minimap.to_view(Vector2(tile) + Vector2(0.5, 0.5))
	var quick_tap := func():
		_touch(at, true)
		_touch(at, false)
	quick_tap.call()
	await _frames(3)
	check("a tap where there is no flag opens nothing", not m.sheet.visible and m.minimap.visible)
	var held: bool = await _hold(at)
	check("a hold on the minimap opens the flag's note box", held, "sheet %s '%s'" % [m.sheet.visible, m.sheet._title.text])
	check("the minimap steps aside while it's up", not m.minimap.visible)
	var edit := _edit()
	check("the note box has a line to type in", edit != null)
	Keyboard.fake = KB
	if edit != null:
		edit.grab_focus()
	await _frames(8)
	if edit != null:
		check("the note's line stands above the keyboard", edit.get_global_rect().end.y <= vh - KB + 1.0 and edit.get_global_rect().position.y >= 0.0,
				"%s, the keyboard from %.0f" % [str(edit.get_global_rect()), vh - KB])
		check("the sheet's foot on the keyboard's top", m.sheet._panel.get_global_rect().end.y <= vh - KB + 1.0, "%.0f" % m.sheet._panel.get_global_rect().end.y)
		edit.text = "Left raft here"
	await _shot("flag_note_keyboard")
	var place := _button("Place flag")
	check("Place flag", place != null)
	if place != null:
		place.pressed.emit()
	Keyboard.fake = -1.0
	await _frames(4)
	var fl: Array = Flags.all(m.world)
	check("placed: one flag with its note where held", fl.size() == 1 and String(fl[0].note) == "Left raft here" and Vector2i(int(fl[0].x), int(fl[0].y)) == tile, str(fl))
	check("the minimap is back, as it was", m.minimap.visible and absf(m.minimap.zoom - 4.0) < 0.01)
	check("the minimap knows the flag where it is", not fl.is_empty() and m.minimap.flag_at(at - Vector2(0.0, 4.0)) == int(fl[0].id))
	await _shot("minimap_flag")
	m.minimap.toggle()
	await _frames(4)
	check("the big map draws it with its note", m.map_view._flags_sig.contains("Left raft here"))
	await _shot("map_pennant")
	# --- saved and loaded ---------------------------------------------------------------------------
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(m.world, defs, "t"))), defs)
	check("the world saves and loads", r.world != null)
	if r.world == null:
		_finish()
		return
	m._replace_world(r.world)
	await _frames(6)
	check("loaded: the big map draws the flag again", m.map_view._flags_sig.contains("Left raft here") and Flags.all(m.world).size() == 1)
	m.minimap.toggle()
	await _frames(4)
	m.minimap.set_zoom(4.0)
	await _frames(3)
	at = m.minimap.to_view(Vector2(tile) + Vector2(0.5, 0.5))
	var id: int = int(Flags.all(m.world)[0].id)
	check("loaded: the minimap has it too", m.minimap.flag_at(at - Vector2(0.0, 4.0)) == id)
	# --- read and taken away -----------------------------------------------------------------------
	_touch(at - Vector2(0.0, 4.0), true)
	_touch(at - Vector2(0.0, 4.0), false)
	await _frames(4)
	t = _text()
	check("a tap on the flag reads it", m.sheet.visible and String(m.sheet._title.text).contains("Left raft here"), "'%s' %s" % [m.sheet._title.text, t.substr(0, 200)])
	await _shot("flag_card")
	var rm := _button("Remove flag")
	check("Remove flag", rm != null)
	if rm != null:
		rm.pressed.emit()
	await _frames(4)
	check("taken away: no flag, on either map", Flags.all(m.world).is_empty() and not m.map_view._flags_sig.contains("Left raft here") and m.minimap.flag_at(at) == -1)
	check("and the minimap is back", m.minimap.visible)
	await _shot("flag_removed")
	_finish()
