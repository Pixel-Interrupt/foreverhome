extends SceneTree
## 0.60 the day of prayer on the real screen, headless (view/main.gd): a village of faith's chore
## board says when it keeps its day and how many came; Do at a shrine of your god (0.87: the chapel
## taken out) offers Pray, and praying is
## an hour's quiet that keeps the player in the faith; the Belonging sheet says so; Help has the
## page; "Villages and their ways" names the faithful.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_pious060_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_pious060.py runs it.

const Bent := preload("res://sim/systems/bent.gd")
const Worship := preload("res://sim/systems/worship.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Help := preload("res://view/help.gd")

var m
var n := 0
var failed := 0
var stage := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _set_bent(w, pid: String, th: String, share: float) -> void:
	var out := {}
	for t in Bent.ids(m.defs):
		out[t] = share if t == th else (1.0 - share) / float(Bent.ids(m.defs).size() - 1)
	w.entities[int(w.place_ids[pid])].ai[Bent.KEY] = Bent._thousandths(out)
	Bent._rev += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 6000:
		check("the screen came up and the prayer ended in time", false, "stage %d" % stage)
		_finish()
		return false
	if m.world == null or m.hud == null or m._booting or n < 5:
		return false
	if stage == 0:
		_checks()
		stage = 1
		return false
	if stage == 1:
		if m._sleeping:
			return false
		_after_prayer()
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
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	Bent.day(w, defs)
	_set_bent(w, home, "pious", 0.4)
	var at := Priorities.site_for(w, defs, Places.area(w, home), "god_shrine")
	var ch: Dictionary = w.add_structure(defs, "god_shrine", at)
	ch["god"] = "green"
	preload("res://sim/systems/gods.gd").set_god(w, defs, pc, "green")
	w.entities[int(w.place_ids[home])].ai[Worship.LAST] = {"d": int(w.time / 86400) - 2, "n": 5, "h": 1}
	m._open_chores(home)
	var t := _sheet_text()
	check("the board names the faithful", "the faithful" in t, t.substr(0, 400))
	check("and when the day of prayer is", "day of prayer at the Green's shrine, every 7 days" in t and "5 came last time (2 days ago)" in t, t.substr(0, 700))
	m.sheet.close()
	pc.pos = Places.beside(w, defs, ch, pc.pos)
	m._open_do()
	t = _sheet_text()
	check("Do at the shrine offers Pray", "Pray · 1 hour" in t, t.substr(0, 600))
	m.sheet.close()
	m._on_sleep({"type": "pray", "hours": 1.0})
	check("praying begins (the quiet hour)", m._sleeping, "")


func _after_prayer() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	check("the prayer is kept", Worship.kept(w, defs, pc) > 0.3 and int(pc.ai.get(Worship.PRAYED, -1)) >= 0, str(pc.ai.get(Worship.KEY)))
	m._open_need("belonging")
	var t := _sheet_text()
	check("the Belonging sheet says so", "You kept the day of prayer lately: +" in t, t.substr(0, 900))
	m.sheet.close()
	pc.pos = Places.area(w, Places.home_id(w, pc)).get_center() + Vector2i(30, 30)
	m._open_do()
	t = _sheet_text()
	check("away from a shrine, no Pray", not "Pray · 1 hour" in t, "%s near %s: %s" % [pc.pos, Worship.house_near(w, defs, pc.pos), t.substr(0, 600)])
	m.sheet.close()
	var page: String = Help.text("faith", defs)
	check("Help has the page", "day of prayer" in page and "shrine" in page and not "chapel" in page and "devout" in page, page.substr(0, 300))
	check("and the ways name the faithful", "the faithful (keeping a day of prayer)" in Help.text("villages", defs), "")


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd.is_queued_for_deletion():
			continue   # (a sheet closed this frame leaves its rows until the frame ends)
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
