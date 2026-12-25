extends SceneTree
## 0.60 (playtest: "Something weird happening with crafting. 0 remaining but it just keeps going"):
## the status line's "N done, M remaining" (main._rounds_left) counts what every store of yours
## beside you holds, as Work.check and Work._complete draw on it (0.58): on his day-190 world Yara
## sewed wool capes at the workshop with 81 wool cloth in her pack and the linen thread (42) on
## the loom beside her; the count read only the first store (the workshop) and said 0.
##  1. a fresh world: a workshop and a loom at home, the player between them, wool cloth in the
##     pack, linen thread split over both: remaining is what Work would draw, and the Do row says
##     the same.
##  2. whatever world is loaded (the player's as world.json): if the player is at a craft, remaining
##     agrees with the stores beside them.
##  3. an offered lesson, accepted from the offer sheet, starts at once: time runs (playtest:
##     "for tamsin's lesson, you need to tap the dpad once before the lesson starts").
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_craft060_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")

var m
var n := 0
var failed := 0


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	if n == 5:
		_as_loaded()
		_two_stores()
		_offered_lesson()
	if n == 8:
		check("3: accepting an offered lesson starts time", m.hud.hold_button.button_pressed, "the hold button is off")
		print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
		quit(0 if failed == 0 else 1)
	return false


## What `e` could draw for `pid`'s rounds: the pack and every store of theirs beside them.
func _drawable(w, defs, e, pid: String) -> int:
	var d: Dictionary = defs.get_def("processes", pid)
	var shelves: Array = Work.home_stores_beside(w, defs, e)
	var least := -1
	for inp in d.inputs:
		var have := Inventory.count(e.inventory, inp.item)
		for sh in shelves:
			have += Inventory.count(sh.storage, inp.item)
		var can: int = have / int(inp.qty)
		least = can if least < 0 else mini(least, can)
	return least


func _as_loaded() -> void:
	var w = m.world
	var pc = w.pc_entity()
	if pc.action == null or pc.action.type != "work" or String(m.defs.get_def("processes", pc.action.process).get("kind", "")) != "craft":
		print("(2: the player isn't at a craft in this world: skipped)")
		return
	var pid := String(pc.action.process)
	var got: int = m._rounds_left(pc, pid)
	var want := _drawable(w, m.defs, pc, pid)
	check("2: at %s, remaining counts every store beside (%d)" % [pid, want], got == want, "said %d" % got)


func _two_stores() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	var shop := _build(w, defs, "workshop")
	if shop.is_empty():
		check("1: room at home for a workshop", false, "none")
		return
	# the player just below the workshop's first tile, a loom beside them and not the workshop
	var fp: Array = defs.get_def("structures", "workshop").footprint
	var at := Vector2i(shop.pos[0], shop.pos[1] + int(fp[1]))
	var loom := {}
	for off in [Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1)]:   # (a loom is two wide: never over the player)
		var p: Vector2i = at + off
		if _clear(w, defs, "loom", p):
			loom = w.add_structure(defs, "loom", p)
			break
	if loom.is_empty() or not w.map.walkable(at) or w.structure_at(at) != null:
		check("1: room for the player between a workshop and a loom", false, "at %s shop %s loom %s walk %s on %s" % [at, shop.pos, loom.get("pos"), w.map.walkable(at), w.structure_at(at)])
		return
	pc.pos = at
	var shelves: Array = Work.home_stores_beside(w, defs, pc)
	check("1: both are the player's stores beside them", shelves.size() >= 2 and shop in shelves and loom in shelves, "%d shelves" % shelves.size())
	pc.skills["crafting"] = maxf(3.0, float(pc.skills.get("crafting", 0.0)))
	load("res://sim/systems/knowledge.gd")._add(pc, "process:sew_wool_cape")   # 0.68: known (systems/knowledge.gd)
	for it in ["wool_cloth", "linen_thread"]:
		Inventory.take(pc.inventory, it, Inventory.count(pc.inventory, it))
	_give(w, pc.inventory, "wool_cloth", 9)
	_give(w, shop.storage, "linen_thread", 2)
	_give(w, loom.storage, "linen_thread", 3)
	var why: String = Work.check(w, defs, pc, "sew_wool_cape").why
	check("1: sewing a cape is open to them", why == "", why)
	var got: int = m._rounds_left(pc, "sew_wool_cape")
	check("1: remaining counts the loom's thread too (5, not 2)", got == 5, "said %d" % got)
	Inventory.take(shop.storage, "linen_thread", 2)
	got = m._rounds_left(pc, "sew_wool_cape")
	check("1: the thread only on the loom: 3, not 0", got == 3 and Work.check(w, defs, pc, "sew_wool_cape").why == "", "said %d" % got)


func _offered_lesson() -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.action = null
	var teacher = null
	for e in w.living_people():
		if e.id != w.pc and e.kind == "person":
			teacher = e
			break
	if teacher == null:
		check("3: someone to teach", false, "nobody")
		return
	if m.sheet.visible:
		m.sheet.close()
	m.hud.hold_button.button_pressed = false
	pc.ai["offer"] = {"what": "teach", "skill": "farming", "from": teacher.id, "t": w.time, "until": w.time + 3600}
	m._open_offer()
	var accept = _button("Accept")
	check("3: the offer sheet has Accept", accept != null, "")
	if accept != null:
		accept.pressed.emit()
	check("3: the teacher has promised a lesson", String(teacher.ai.get("commit", {}).get("kind", "")) == "teach", "%s" % [teacher.ai.get("commit", {})])


func _button(text: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and String(nd.text) == text and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _clear(w, defs, type: String, at: Vector2i) -> bool:
	var fp: Array = defs.get_def("structures", type).footprint
	for dy in range(int(fp[1])):
		for dx in range(int(fp[0])):
			var p := at + Vector2i(dx, dy)
			if not w.map.walkable(p) or w.structure_at(p) != null:
				return false
	return true


## A free spot at home for `type`, with a free ring about it, and it built there.
func _build(w, defs, type: String) -> Dictionary:
	var home: Rect2i = Places.area(w, "homestead")
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1]) - 2):
		for x in range(home.position.x, home.end.x - int(fp[0])):
			var ok := true
			for dy in range(-1, int(fp[1]) + 3):
				for dx in range(-2, int(fp[0]) + 2):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok:
				return w.add_structure(defs, type, Vector2i(x, y))
	return {}


func _give(w, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty, 0.0)
	w.ledger_change(item, qty)
