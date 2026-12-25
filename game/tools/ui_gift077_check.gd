extends SceneTree
## Playtest: "in 'give to someone', put stuff I'm wearing in a collapsed group so I don't have to
## scroll to get to stuff I actually want to give away." The give sheet lists spare things first
## and folds what you'd have to take off or put down under one closed button.
##   godot --path game --fixed-fps 60 --script res://tools/ui_gift077_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Kindness := preload("res://sim/systems/kindness.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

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


func _texts(node, out: Array) -> void:
	if node is Button or node is Label:
		if node.is_visible_in_tree():
			out.append(String(node.text))
	for c in node.get_children():
		_texts(c, out)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var who = null
	for e in w.living_people():
		if e.id != pc.id:
			who = e
			break
	check("someone_to_give_to", who != null)
	if who == null:
		_end()
		return
	who.pos = pc.pos + Vector2i(1, 0)
	pc.inventory.clear()
	# one cloak (worn: the only one), and two spears and a club (the spare club given freely; one
	# spear is held as the weapon, so a spear gift would put down what you hold only if it's the last)
	Inventory.add(pc.inventory, "hide_cloak", 1)
	Inventory.add(pc.inventory, "club", 2)
	var gifts: Array = Kindness.gifts(w, defs, pc, who)
	var worn := []
	var spare := []
	for g in gifts:
		(worn if m._gives_last_worn(pc, String(g[0]), int(g[3]), 1) != "" else spare).append(String(g[0]))
	print("gifts worn %s spare %s" % [worn, spare])
	check("a_worn_and_a_spare", not worn.is_empty() and not spare.is_empty(), "worn %s spare %s" % [worn, spare])
	await _frames(240)   # a fresh world's cards come and go first
	for c in m.get_children():
		if c.has_method("dismiss"):
			c.dismiss()
	m._stop_time()
	m._open_gifts(who)
	await _frames(2)
	var t := []
	_texts(m.sheet, t)
	var fold_i := -1
	for i in t.size():
		if String(t[i]).contains("What you're wearing or holding"):
			fold_i = i
	var head = null   # (0.82: a fold's header wears an arrow, not "+": it is closed while not "fold_open")
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.has_meta("fold") and String(b.text).contains("What you're wearing or holding"):
			head = b
	check("the_fold_is_there_and_closed", fold_i >= 0 and head != null and not bool(head.get_meta("fold_open", true)), str(t))
	var seen_worn := false
	for s in t:
		if String(s).begins_with("Give ") and String(s).to_lower().contains("cloak"):
			seen_worn = true
	check("the_worn_cloak_is_tucked_away", not seen_worn, str(t))
	var seen_spare := false
	for s in t:
		if String(s).begins_with("Give ") and String(s).to_lower().contains("club"):
			seen_spare = true
	check("the_spare_club_shows", seen_spare, str(t))
	await _shot("gift_fold_closed")
	# 0.84 (folk; the designer's pull: a worn fine hide cloak was offered as an ordinary gift because a
	# spare plain cloak was in the pack): the worn one is folded away whatever spares are carried
	m.sheet.close()
	pc.inventory.clear()
	Inventory.add(pc.inventory, "hide_cloak", 1, 0.0, 2)   # fine: the one worn (Needs.worn takes the best of the slot)
	Inventory.add(pc.inventory, "hide_cloak", 1)   # a plain spare beside it
	Inventory.add(pc.inventory, "club", 2)
	var fine_worn: bool = m._held_mark(pc, "hide_cloak", 2) == " · worn"
	check("the_fine_cloak_is_worn_with_a_spare_beside_it", fine_worn and m._gives_last_worn(pc, "hide_cloak", 2, 1) == "", str(pc.inventory))
	m._open_gifts(who)
	await _frames(2)
	t = []
	_texts(m.sheet, t)
	var fine_seen := false
	var plain_seen := false
	for s in t:
		if String(s).begins_with("Give ") and String(s).to_lower().contains("cloak"):
			if String(s).contains("· worn"):
				fine_seen = true
			else:
				plain_seen = true
	check("the_worn_fine_cloak_is_folded_though_a_spare_is_carried", not fine_seen, str(t))
	check("the_spare_plain_cloak_shows", plain_seen, str(t))
	var folded := false
	for s in t:
		if String(s).contains("What you're wearing or holding"):
			folded = true
	check("the_fold_names_it", folded, str(t))
	# the trade sheet folds it the same way
	m.sheet.close()
	m._open_trade(who)
	await _frames(2)
	t = []
	_texts(m.sheet, t)
	var tr_fold := false
	var tr_worn_seen := false
	for s in t:
		if String(s).contains("What you're wearing or holding"):
			tr_fold = true
		if String(s).to_lower().contains("cloak") and String(s).contains("· worn"):
			tr_worn_seen = true
	check("the_trade_sheet_folds_what_you_wear", tr_fold and not tr_worn_seen, str(t))
	m.sheet.close()
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
