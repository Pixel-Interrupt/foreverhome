extends SceneTree
## 0.79 on the real screen: an aim says what it asks and how far along (the designer: "living for 'A
## merchant's fortune' - after I click it, nowhere does it actually say what I have to do and how far
## along I am"). The Character sheet's Purpose row and the Mood sheet's say "100 coin of your own: 37
## so far" for a wealth aim with 37 coin carried; with no aim, the choices say what each would ask.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_aim079_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Purpose := preload("res://sim/systems/purpose.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Sheet := preload("res://view/sheet.gd")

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
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


## The sheet's words; `hidden` takes in folded rows too.
func _sheet_text(hidden := false) -> String:
	var out := PackedStringArray()
	for nd in m.sheet.find_children("*", "", true, false):
		if not hidden and nd is CanvasItem and not nd.is_visible_in_tree():
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(String(nd.text))
	return "\n".join(out)


func _scroll_to(words: String) -> void:
	var sc: Array = [m.sheet._scroll]   # (0.84: the list's own; the card has a scroller of its own above it)
	for nd in m.sheet.find_children("*", "Label", true, false):
		if String(nd.text).to_lower().contains(words.to_lower()) and nd.is_visible_in_tree() and not sc.is_empty():
			sc[0].ensure_control_visible(nd)
			await _frames(4)
			return


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	var had := Inventory.count(pc.inventory, "coin")
	Inventory.add(pc.inventory, "coin", 37 - had)
	w.ledger_change("coin", 37 - had)
	pc.ai["aim"] = {"id": "trade_2", "skill": "social", "since": w.time}
	var want := "100 coin of your own: %d so far" % floori(Purpose.coin_of(w, defs, pc))
	check("the_player_has_their_37", floori(Purpose.coin_of(w, defs, pc)) >= 37, want)
	m._open_character()
	await _frames(10)
	var t := _sheet_text()
	check("the_character_sheet_says_what_it_asks", t.contains(want), t.replace("\n", " | ").substr(maxi(0, t.find("Purpose") - 20), 400))
	m.hud.toast("")
	await _scroll_to(want)
	await _shot("character_aim")
	m.sheet.close()
	await _frames(4)
	m._open_mood()
	await _frames(10)
	t = _sheet_text()
	check("the_mood_sheet_says_it_too", t.contains(want), t.replace("\n", " | ").substr(maxi(0, t.find("Purpose") - 20), 400))
	await _scroll_to(want)
	await _shot("mood_aim")
	m.sheet.close()
	await _frames(4)
	pc.ai.erase("aim")
	Inventory.take(pc.inventory, "coin", 25)   # (12 left: under the first trade aim's 30, so it is a choice)
	w.ledger_change("coin", -25)
	m._open_character()
	await _frames(10)
	t = _sheet_text(true)
	check("a_choice_says_what_it_would_ask", t.contains("30 coin of your own: %d so far" % floori(Purpose.coin_of(w, defs, pc))) and t.contains("Raise a building: none yet"),
			t.replace("\n", " | ").substr(maxi(0, t.find("Choose what") - 20), 900))
	# 0.84 (words; the designer: "3 friends: 2 so far. Three friends."): a row says only what it
	# asks; the data's notes (the dark path's warning) and what it brings are its long-press card
	check("a_choice_says_it_once", not t.contains("Three friends.") and not t.contains("Brings:"),
			t.replace("\n", " | ").substr(maxi(0, t.find("friends") - 60), 300))
	var rows := 0
	var held := 0
	for gid in Purpose.choices(w, defs, pc):
		var label := String(defs.get_def("goals", gid).label)
		for b in m.sheet.find_children("*", "Button", true, false):
			if String(b.text).to_lower() == label.to_lower() and not b.is_queued_for_deletion():   # (the row's words are the goal's, lower case)
				rows += 1
				if b.get_children().any(func(c): return c is Sheet.DogEar):
					held += 1
	check("its_notes_are_held_for", rows > 0 and held == rows and m._purpose_more("friends", "").contains("Three friends.")
			and m._purpose_more("dark_arts", "").contains("wary"), "%d of %d held | %s" % [held, rows, m._purpose_more("dark_arts", "")])
	m.sheet.close()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
