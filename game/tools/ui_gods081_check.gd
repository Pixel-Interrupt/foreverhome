extends SceneTree
## 0.81 on the real screen (sim/systems/gods.gd): the Character sheet's Faith rows (no god, the
## choice of six, then the god chosen with its favour and taboo); Do's Offer row at a shrine of
## your god; Build lists the stick shrine (not the shrine or temple, raised from what stands); Talk
## shows whom someone follows; the chore board says who follows whom; toasts for an answered prayer
## and a broken taboo; Help's page.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_gods081_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Gods := preload("res://sim/systems/gods.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Help := preload("res://view/help.gd")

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


func _toasts() -> String:
	return " | ".join(m.hud.history.map(func(h): return String(h.text)))


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	pc.ai.erase(Gods.KEY)
	# The Character sheet: no god, and the choice.
	m._open_character()
	await _frames(10)
	var t: String = _sheet_text(true)
	check("faith_heading", t.to_lower().contains("faith") and t.contains("You follow no god"), t.substr(0, 300))
	var all_six := true
	for g in Gods.ids(defs):
		all_six = all_six and t.contains("Follow " + Gods.label(defs, g))
	check("six_to_choose_from", all_six, t.replace("\n", " | ").substr(maxi(0, t.to_lower().find("faith")), 700))
	await _shot("character_no_god")
	m.sheet.close()
	await _frames(4)
	check("choosing_the_green", m._command({"type": "set_god", "god": "green"}) and Gods.of(pc) == "green", Gods.of(pc))
	await _frames(4)
	m._announce_events()
	m._open_character()
	await _frames(10)
	t = _sheet_text(true)
	check("the_green_shown", t.contains("The Green") and t.contains("Favour 0") and t.contains("working the land bare") and t.contains("Follow no god"), t.replace("\n", " | ").substr(maxi(0, t.to_lower().find("faith")), 600))
	await _shot("character_green")
	m.sheet.close()
	await _frames(4)
	# Do: an Offer row at a shrine of the Green.
	var home := Places.home_id(w, pc)
	var at := Priorities.site_for(w, defs, Places.area(w, home), "god_shrine")
	var s: Dictionary = w.add_structure(defs, "god_shrine", at)
	s["god"] = "green"
	pc.pos = Vector2i(at.x, at.y + 1)
	pc.action = null
	Inventory.add(pc.inventory, "berries", 4)
	w.ledger_change("berries", 4)
	m.map_view.refresh()
	m._open_do()
	await _frames(10)
	t = _sheet_text(true)
	check("do_offers_at_the_shrine", t.to_lower().contains("the green's shrine") and t.contains("Offer berries"), t.replace("\n", " | ").substr(0, 900))
	await _shot("do_offer")
	m.sheet.close()
	await _frames(4)
	check("the_offering_made", m._command({"type": "offer"}) and Gods.favour(pc) == int(Gods.cfg(defs).per_offering[1]), "favour %d" % Gods.favour(pc))
	m._announce_events()
	await _frames(4)
	check("the_offering_toasted", _toasts().contains("You offer berries to the Green"), _toasts())
	# Build: the stick shrine is listed; the shrine and temple are not laid fresh.
	m._open_build_list()
	await _frames(10)
	t = _sheet_text(true)
	check("build_lists_sticks", t.contains("Stick shrine"), t.replace("\n", " | ").substr(0, 900))
	check("build_lists_no_temple", not t.contains("Temple"), "")
	m.sheet.close()
	await _frames(4)
	# Talk: whom they follow.
	var other = null
	for e in w.living_people():
		if e.id != pc.id and e.kind == "person" and e.ai.has(Gods.KEY):
			other = e
			break
	if other != null:
		m._open_talk(other, "about")   # (1.3, talk_sheet_redo: their worship is on the About tab)
		await _frames(10)
		t = _sheet_text(true)
		var word := Gods.label(defs, Gods.of(other)) if Gods.of(other) != "" else "No god"
		check("talk_shows_their_faith", t.contains(word), "%s: %s" % [word, t.replace("\n", " | ").substr(0, 600)])
		await _shot("talk_faith")
		m.sheet.close()
		await _frames(4)
	else:
		check("talk_shows_their_faith", false, "nobody to talk to")
	# The chore board: who follows whom.
	m._open_chores(home)
	await _frames(10)
	t = _sheet_text(true)
	check("the_chore_board_says_who_follows_whom", t.contains("Faith: "), t.replace("\n", " | ").substr(0, 900))
	await _shot("chores_faith")
	m.sheet.close()
	await _frames(4)
	# Toasts: an answered prayer, a taboo broken.
	pc.ai[Gods.KEY]["f"] = 100
	Gods._answer(w, defs, pc, "green")
	Gods.broke(w, defs, pc, "bare")
	m._announce_events()
	await _frames(4)
	var ts := _toasts()
	check("an_answer_toasted", ts.contains("Your prayer to the Green is answered"), ts)
	check("a_taboo_toasted", ts.contains("You broke the Green's taboo"), ts)
	await _shot("toasts")
	# Help.
	var h: String = Help.text("gods", defs)
	check("help_has_the_gods", h.contains("The Sower") and h.contains("The Mender") and h.contains("Taboo") and not h.contains("0.81"), h.substr(0, 300))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
