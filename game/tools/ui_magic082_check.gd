extends SceneTree
## 0.82 on the real screen (sim/systems/magic.gd's spellcraft, sim/systems/tutor.gd): the modifiers
## grown in a spell on its Cast and Bolts rows; a bolt's cooldown on its row and on the Stance sheet in
## a fight; Talk's "Offer to teach" fold, listing what they lack and never "already"; the toast for a
## spell of yours grown; Help's pages.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_magic082_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Magic := preload("res://sim/systems/magic.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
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


func _mods(pc, spell: String, ids: Array) -> void:
	var list: Array = m.defs.get_def("spells", spell).modifiers
	var mask := 0
	for i in list.size():
		if String(list[i].id) in ids:
			mask |= 1 << i
	var sm: Dictionary = pc.ai.get(Magic.MODS, {})
	sm[spell] = mask
	pc.ai[Magic.MODS] = sm


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	pc.skills["magic"] = 6.0
	for sp in ["hearthglow", "firebolt", "glimmer", "frost_shard"]:
		if not Magic.knows(pc, sp):
			Magic.learn(w, defs, pc, sp)
	for nd in defs.ids("needs"):
		pc.needs[nd] = 100.0
	_mods(pc, "hearthglow", ["long_glow"])
	_mods(pc, "firebolt", ["smoulder", "kindling"])
	# Do → Magic: the rows carry what has grown.
	m._open_magic()
	await _frames(10)
	var t: String = _sheet_text(true)
	check("cast_row_shows_its_modifier", t.contains("Long glow"), t.replace("\n", " | ").substr(0, 900))
	check("bolt_row_shows_its_modifiers", t.contains("Smoulder") and t.contains("Kindling"), t.replace("\n", " | ").substr(0, 1200))
	check("no_xp_shown", not t.to_lower().contains(" xp"), "")
	check("unmodded_rows_plain", not t.contains("Deep frost") and not t.contains("Wide glimmer"), "")
	await _shot("magic_rows")
	m.sheet.close()
	await _frames(4)
	# In a fight: the bolt cooling, on its row and on the Stance sheet.
	pc.stance = {"intent": "defensive", "method": "magic"}
	Magic.set_cool(pc, "firebolt", 5)
	m._open_magic()
	await _frames(10)
	t = _sheet_text(true)
	# 0.82 (the designer: icons and numbers): the bolt's row carries an hourglass chip with the rounds left
	var cooling: Array = m.sheet.find_children("*", "HBoxContainer", true, false).filter(func(h): return String(h.get_meta("stat", "")) == "time" and String(h.get_meta("chip", "")) == "5" and h.is_visible_in_tree())
	check("bolt_row_says_ready_in", not cooling.is_empty(), t.replace("\n", " | ").substr(0, 1200))
	m.sheet.close()
	await _frames(4)
	m._open_stance()
	await _frames(10)
	t = _sheet_text(true)
	check("stance_says_gathering", t.contains("firebolt ready in 5 rounds"), t.replace("\n", " | ").substr(0, 1500))
	await _shot("stance_cooling")
	m.sheet.close()
	await _frames(4)
	Magic.cool(pc, 99)
	# Talk: the offer fold.
	var other = null
	for e in w.living_people():
		if e.id != pc.id and e.kind == "person" and not e.skills.has("magic") and not e.ai.has("undead"):
			other = e
			break
	if other == null:
		check("someone_to_offer", false, "nobody without magic")
	else:
		other.pos = pc.pos + Vector2i(1, 0)
		other.action = null
		w.opinions[Vector2i(other.id, pc.id)] = 90.0
		var offers: Array = Tutor.options(w, defs, pc, other)
		m._open_talk(other)
		await _frames(10)
		var shown: String = _sheet_text(false)
		var all: String = _sheet_text(true)
		check("the_fold_is_there", shown.contains("Offer to teach (%d)" % offers.size()), shown.replace("\n", " | ").substr(0, 1500))
		check("the_fold_starts_closed", not shown.contains("the craft of magic"), "")   # (0.92.1: magic's own words)
		check("the_fold_lists_magic", all.contains("Teach %s the craft of magic" % other.name), all.replace("\n", " | ").substr(0, 2000))
		check("never_already_knows", not all.to_lower().contains("already knows"), "")
		await _shot("talk_offer_fold")
		# open it
		for b in m.sheet.find_children("*", "Button", true, false):
			if String(b.text).contains("Offer to teach ("):
				b.pressed.emit()
				break
		await _frames(8)
		shown = _sheet_text(false)
		check("the_fold_opens", shown.contains("Teach %s the craft of magic" % other.name), shown.replace("\n", " | ").substr(0, 1500))
		await _shot("talk_offer_fold_open")
		m.sheet.close()
		await _frames(4)
	# A toast when one of your spells grows.
	pc.ai.erase(Magic.MODS)
	pc.ai.erase(Magic.XP)
	m._announce_events()
	for i in Magic.threshold(defs, 1):
		Magic.gain(w, defs, pc, "glimmer")
	m._announce_events()
	await _frames(4)
	var ts := _toasts()
	check("growth_toasted", ts.contains("Your glimmer has grown"), ts)
	await _shot("grew_toast")
	# Help.
	var h: String = Help.text("magic", defs)
	check("help_magic_grows", h.contains("Spells grow with use") and h.contains("Cooldowns") and not h.contains("0.82"), h.substr(maxi(0, h.find("grow") - 100), 400))
	var ht: String = Help.text("teaching", defs)
	check("help_offering_to_teach", ht.contains("Offering to teach") and not ht.contains("0.82"), "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
