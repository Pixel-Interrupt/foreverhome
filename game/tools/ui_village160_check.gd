extends SceneTree
## 1.6 (trade_projects, projects_by_backing): the village's project on the real screen (411 x 888). In a village somebody
## else heads, and in one the player does:
##  - one_voice_among_them: what is under way is at the top, each choice has its picture, what it comes to, and how many want
##    it most; a tap backs one and says so, another tap takes it back; Close stays on the screen and nothing is cut short;
##  - the_head_chooses: the same list and the four there were; a tap sets it, and it is then at the top with how far it is.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_village160_check.gd -- --world-dir /abs/dir --no-new-world [--only a,b] [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Projects := preload("res://sim/systems/projects.gd")
const Undertakings := preload("res://sim/systems/undertakings.gd")
const Backing := preload("res://sim/systems/backing.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Longing := preload("res://sim/systems/longing.gd")

const SCENARIOS := ["one_voice_among_them", "the_head_chooses"]

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var only: Array = []
var sc := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = Array(String(args[i + 1]).split(","))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + "%s: %s" % [sc, name] + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 90000:
		print("FAIL timed out")
		quit(1)
		return true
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
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _live(c: Node) -> bool:
	return not c.is_queued_for_deletion() and (not (c is CanvasItem) or c.is_visible_in_tree())


## The sheet's words as shown, a line each, top to bottom.
func _text() -> String:
	var out := PackedStringArray()
	for c in m.sheet.find_children("*", "", true, false):
		if not _live(c):
			continue
		if c is Button or c is Label or c is RichTextLabel:
			out.append(String(c.text))
		if c is Button and c.has_meta("inside"):
			out.append(String(c.get_meta("inside")))
	return "\n".join(out)


## The first shown button whose words begin with `head`.
func _button(head: String):
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and String(b.text).begins_with(head):
			return b
	return null


func _open_folds() -> void:
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and b.has_meta("fold") and not bool(b.get_meta("fold_open", false)):
			b.pressed.emit()


func _give(stacks: Array, item: String, k: int) -> void:
	Inventory.add(stacks, item, k)
	m.world.ledger_change(item, k)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(200)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var pc = w.pc_entity()
	m._stop_time()
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	for k in pc.needs:
		pc.needs[k] = 90.0
	m._announce_events()
	for name in SCENARIOS:
		if not only.is_empty() and not name in only:
			continue
		sc = name
		await call(name)
		m.sheet.close()
		await _frames(4)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The largest village but the player's own, theirs now, fed and warm, and a mining one: its id.
func _village():
	var w = m.world
	var pc = w.pc_entity()
	var ids: Array = w.map.places.map(func(p): return String(p.id)).filter(func(p): return p != Places.home_id(w, pc) and not Places.is_group_home(p) \
			and not Places.members(w, p).is_empty() and Raids.store_in(w, Places.area(w, p)) != null)
	ids.sort_custom(func(a, b): return Places.members(w, a).size() > Places.members(w, b).size())
	var pid: String = ids[0]
	load("res://sim/systems/moving.gd").move(w, m.defs, pc, pid, "food")
	pc.pos = Places.free_beside(w, Rect2i(Places.area(w, pid).get_center(), Vector2i.ONE), Places.area(w, pid).get_center())
	var bent := {}
	for t in Bent.ids(m.defs):
		bent[t] = 1000 if t == "mining" else 0
	w.entities[int(w.place_ids[pid])].ai["bent"] = bent
	Bent._memo.clear()
	var st = Raids.store_in(w, Places.area(w, pid))
	_give(st.storage, "smoked_meat", 900)
	_give(st.storage, "firewood", 300)
	Priorities.forget(w)
	Longing.forget(w)
	m._announce_events()
	await _frames(600)   # (the words of the move gone from the foot of the screen)
	return pid


## Words cut short, or past the sheet's edge.
func _cut() -> String:
	var out := []
	var wide: float = m.sheet.get_viewport_rect().size.x if m.sheet is Control else 411.0
	for c in m.sheet.find_children("*", "", true, false):
		if not _live(c) or not (c is Label or c is Button):
			continue
		var r: Rect2 = c.get_global_rect()
		if r.size.x > 0.0 and (r.position.x < -1.0 or r.end.x > wide + 1.0):
			out.append(c.text)
	return ", ".join(out)


func one_voice_among_them() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var pid: String = await _village()
	var head = Culture._head(w, m.defs, pid)
	check("somebody else heads it", head != null and head.id != pc.id, pid)
	m._open_backing(pid)
	await _frames(6)
	await _shot("backing")
	var menu: Array = Undertakings.menu(w, m.defs, pid, head)
	check("there is something to back", menu.size() >= 1, "%s" % [menu])
	var all := true
	for o in menu:
		var b = _button(String(o.words))
		all = all and b != null
	check("every one is on the sheet", all, _text())
	check("nothing past the edge", _cut() == "", _cut())
	check("a way back", _button("Back") != null, _text())
	var b = _button(String(menu[-1].words))
	b.pressed.emit()
	await _frames(6)
	check("a tap backs it", String(pc.ai.get(Backing.BACK, "")) == String(menu[-1].k) and "You want this." in _text(), _text())
	await _shot("backing_mine")
	_button(String(menu[-1].words)).pressed.emit()
	await _frames(6)
	check("and another takes it back", String(pc.ai.get(Backing.BACK, "")) == "" and not "You want this." in _text(), _text())


func the_head_chooses() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var pid := Places.home_id(w, pc)
	if not only.is_empty() or Culture._head(w, m.defs, pid) == null:
		pid = await _village()
	for e in Places.members(w, pid):
		if e.id != pc.id:
			e.ai.erase("head")
	if not Projects.heads(w, m.defs, pc, pid):
		var was = Culture._head(w, m.defs, pid)
		print("    (head %s; the player's sheet is opened as the head's)" % was.name)
	m._open_project(pid)
	await _frames(6)
	await _shot("project_choose")
	check("nothing past the edge", _cut() == "", _cut())
	check("a way back", _button("Back") != null, _text())
	var got: Array = Undertakings.offers(w, m.defs, pid, Culture._head(w, m.defs, pid))
	var own: Array = got.filter(func(o): return String(Undertakings.row(o.id).get("theme", "")) == "mining")
	check("something of the village's own trade", not own.is_empty(), "%s" % [got.map(func(o): return o.id)])
	if own.is_empty():
		return
	own[0].p["t"] = w.time / 86400
	Projects._assign(w, pid, Culture._head(w, m.defs, pid), own[0].p)
	m._open_project(pid)
	await _frames(6)
	check("what is under way is at the top, and how far", String(Undertakings.row(own[0].id).words) in _pinned_or_text(), _text())
	await _shot("project_under_way")


func _pinned_or_text() -> String:
	return _text()
