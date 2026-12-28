extends SceneTree
## 0.54 themed villages on the real screen, headless (view/main.gd `_ways_note`, `_open_declare`,
## the Talk sheet): a village's chore board names its ways and why; the head of a village may say
## what it is about, and the board then says so; the Talk sheet names a villager's village's ways
## and (for a friend) whether they share them; a village against magic warns a caster.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_themes054_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_themes054.py runs it.

const Bent := preload("res://sim/systems/bent.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

var m
var n := 0
var failed := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _who(w, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _set_bent(w, pid: String, th: String, share: float) -> void:
	var out := {}
	for t in Bent.ids(m.defs):
		out[t] = share if t == th else (1.0 - share) / float(Bent.ids(m.defs).size() - 1)
	w.entities[int(w.place_ids[pid])].ai[Bent.KEY] = Bent._thousandths(out)
	Bent._rev += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 4000:
		check("the screen came up in time", false)
		_finish()
		return false
	if m.world == null or m.hud == null or m._booting or n < 5:
		return false
	_checks()
	_finish()
	return false


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _checks() -> void:
	var w = m.world
	var defs = m.defs
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
	Bent.day(w, defs)
	_set_bent(w, "brackenford", "mercantile", 0.4)
	m._open_chores("brackenford")
	var t := _sheet_text()
	check("Brackenford's board names its ways", "Its ways · Brackenford: traders" in t, t.substr(0, 400))
	check("and why: who heads it", "who heads it" in t, t.substr(0, 400))
	check("nobody but its head is offered to say what it's about", not "Say what Brackenford is about" in t, "")
	m.sheet.close()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	w.entities[w.place_ids[home]].ai["head"] = int(pc.id)
	w.entities[w.place_ids[home]].ai[Bent.LEAD] = int(pc.id)   # (and whose view leads it, as a head chosen at the day's turn would be)
	# (0.97: a new world's start is joined, not founded: the player is made its head here, as one chosen)
	m._open_chores(home)
	t = _sheet_text()
	var nm: String = m._cap(m.Villages.name_of(w, home))
	check("your own board offers its head the say", ("Say what %s is about" % nm) in t, t.substr(0, 500))
	m._open_declare(home)
	t = _sheet_text()
	check("the say lists the ways", "We are farmers" in t and "We are fighters" in t and "We are haters of magic" in t, t.substr(0, 400))
	m._command({"type": "declare_bent", "theme": "farming"})
	check("declaring is kept", Bent.declared(w, home) == "farming", Bent.declared(w, home))
	m._open_chores(home)
	t = _sheet_text()
	check("the board says what you said", "said it is for living off the land" in t, t.substr(0, 500))
	m.sheet.close()
	# the Talk sheet: their village's ways; a friend's fit
	var orrin = _who(w, "Orrin")
	w.opinions[Vector2i(orrin.id, pc.id)] = 60.0
	orrin.ai[Bent.FIT] = -60
	m._open_talk(orrin, "about")   # (1.3, talk_sheet_redo: their village's ways are on the About tab)
	t = _sheet_text()
	check("Talk names their village's ways", "Brackenford: traders" in t, t.substr(0, 400))
	check("a friend's fit shows", "At odds with its ways" in t, t.substr(0, 600))
	m.sheet.close()
	# what folk say, on the board and the Talk sheet
	orrin.ai[Bent.SAY] = {"g": "l:woods:more", "gn": 12, "gs": 0}
	_who(w, "Bree").ai[Bent.SAY] = {"g": "l:woods:more", "gn": 9, "gs": 0, "c": "v:mercantile:more", "cn": 8, "cs": 0}
	m._open_chores("brackenford")
	t = _sheet_text()
	check("the board says what folk say, grouped", "what folk say" in t.to_lower() and "miss the trees" in t and "Orrin" in t and "Bree" in t, t.substr(0, 700))
	check("contentments too", "like a place that knows a bargain" in t or "likes a place that knows a bargain" in t, t.substr(0, 700))
	m.sheet.close()
	m._open_talk(orrin, "about")   # (1.3, talk_sheet_redo: their village's ways are on the About tab)
	t = _sheet_text()
	check("Talk says their grumble", "Orrin misses the trees." in t, t.substr(0, 700))
	m.sheet.close()
	# the Belonging sheet says why
	pc.ai[Bent.FIT] = -40
	pc.ai[Bent.LAND_FIT] = -60
	Bent.day(w, defs)
	pc.ai[Bent.LAND_FIT] = -60
	m._open_need("belonging")
	t = _sheet_text()
	check("the Belonging sheet has the village's ways and the land", "ways" in t and "(" in t, t.substr(0, 700))
	m.sheet.close()
	# a village against magic warns a caster
	_set_bent(w, "brackenford", "anti_magic", 0.4)
	pc.spells.append("hearthglow")
	m._open_chores("brackenford")
	t = _sheet_text()
	check("a village against magic warns a caster", "no time for magic here" in t and "haters of magic" in t, t.substr(0, 500))
	m.sheet.close()


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
