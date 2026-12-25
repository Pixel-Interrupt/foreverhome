extends SceneTree
## 1.1 family_tree on the screen (view/family_tree.gd): a family built in a fresh world (two parents,
## one of them dead, a brother or sister, a partner, a child, and a grandchild) opens as a tree: a row a
## generation (parents above the person, the brother or sister and the partner beside them, the child
## below, the grandchild below that), every card inside the screen's 411 px, the names in their map
## colours, the dead parent marked, and a tap on a name opens that person's story.
## tests/test_ui_family110.py runs it.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_family110_check.gd -- --world-dir /abs/dir --no-new-world --no-title [--shots DIR]

const Social := preload("res://sim/systems/social.gd")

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
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 60000:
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


func _tree():
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd.get_script() != null and String(nd.get_script().resource_path).ends_with("family_tree.gd") and nd.is_visible_in_tree():
			return nd
		stack.append_array(nd.get_children())
	return null


func _card(tree, who) -> Dictionary:
	for c in tree.cards:
		if int(c.entry.get("id", -1)) == int(who.id):
			return c
	return {}


func _run() -> void:
	await _frames(10)
	var w = m.world
	var people: Array = w.living_people().filter(func(e): return e.id != w.pc)
	if people.size() < 7:
		check("seven villagers to make a family of", false, "%d" % people.size())
		print("FAILED %d" % failed)
		quit(1)
		return
	var me = people[0]
	var ma = people[1]
	var pa = people[2]
	var sib = people[3]
	var mate = people[4]
	var kid = people[5]
	var grandkid = people[6]
	var chosen := [me, ma, pa, sib, mate, kid, grandkid].map(func(e): return int(e.id))
	for b in w.bonds.duplicate():   # (only the family made here)
		if String(b.type) in ["parent", "partner"] and (int(b.a) in chosen or int(b.b) in chosen):
			Social.end(w, b, "a check")
	for p in [ma, pa]:
		Social.form(w, "parent", p.id, me.id, {}, true)
		Social.form(w, "parent", p.id, sib.id, {}, true)
	Social.form(w, "partner", me.id, mate.id, {}, true)
	Social.form(w, "parent", me.id, kid.id, {}, true)
	Social.form(w, "parent", mate.id, kid.id, {}, true)
	Social.form(w, "parent", kid.id, grandkid.id, {}, true)
	pa.alive = false   # (the father dead: marked plainly; the view only reads it)
	pa.died = w.time
	m._open_family(me.id)
	await _frames(6)
	var tree = _tree()
	check("the family sheet shows a tree", tree != null, "no FamilyTree on the sheet")
	if tree == null:
		print("FAILED %d" % failed)
		quit(1)
		return
	var cm := _card(tree, me)
	var cma := _card(tree, ma)
	var cpa := _card(tree, pa)
	var csib := _card(tree, sib)
	var cmate := _card(tree, mate)
	var ckid := _card(tree, kid)
	var cgk := _card(tree, grandkid)
	var all_there: bool = not (cm.is_empty() or cma.is_empty() or cpa.is_empty() or csib.is_empty() or cmate.is_empty() or ckid.is_empty() or cgk.is_empty())
	check("everyone has a card", all_there, "%d cards" % tree.cards.size())
	if not all_there:
		print("FAILED %d" % failed)
		quit(1)
		return
	var y := func(c): return (c.node as Control).get_global_rect().position.y
	check("rows by generation: parents above, the person, the child, the grandchild below",
			y.call(cma) == y.call(cpa) and y.call(cma) < y.call(cm) and y.call(cm) < y.call(ckid) and y.call(ckid) < y.call(cgk),
			"parents %s %s, me %s, child %s, grandchild %s" % [y.call(cma), y.call(cpa), y.call(cm), y.call(ckid), y.call(cgk)])
	check("the brother or sister and the partner beside the person, on their row", y.call(csib) == y.call(cm) and y.call(cmate) == y.call(cm),
			"sibling %s partner %s me %s" % [y.call(csib), y.call(cmate), y.call(cm)])
	var xs := func(c): return (c.node as Control).get_global_rect()
	check("...the brother or sister to the left, the partner to the right", xs.call(csib).position.x < xs.call(cm).position.x and xs.call(cmate).position.x > xs.call(cm).position.x, "")
	var right: float = root.get_visible_rect().size.x
	var out := []
	for c in tree.cards:
		var r: Rect2 = (c.node as Control).get_global_rect()
		if r.position.x < -0.5 or r.end.x > right + 0.5:
			out.append("%s %s" % [c.entry.name, r])
	check("every card inside the screen's width", out.is_empty(), str(out))
	check("the dead father marked plainly", String(cpa.entry.sub).begins_with("died"), String(cpa.entry.sub))
	check("names in their map colours", (cm.node.get_child(0) as Label).get_theme_color("font_color") == m.map_view.name_colour(me), "")
	await _shot("family110_tree")
	# a big family wraps rather than running off the side: eight brothers and sisters
	for e in w.living_people().filter(func(o): return not int(o.id) in chosen and o.id != w.pc).slice(0, 8):
		for p in [ma, pa]:
			Social.form(w, "parent", p.id, e.id, {}, true)
	m._open_family(me.id)
	await _frames(6)
	tree = _tree()
	out = []
	for c in tree.cards:
		var r: Rect2 = (c.node as Control).get_global_rect()
		if r.position.x < -0.5 or r.end.x > right + 0.5:
			out.append("%s %s" % [c.entry.name, r])
	check("a big row wraps inside the screen's width", out.is_empty() and tree.cards.filter(func(c): return c.gen == 0 and c.line > 0).size() > 0, str(out))
	check("...the person and their partner kept on its first line, under the parents' bar", int(_card(tree, me).line) == 0 and int(_card(tree, mate).line) == 0,
			"me line %d, partner line %d" % [int(_card(tree, me).line), int(_card(tree, mate).line)])
	await _shot("family110_wrapped")
	# a tap on a name opens their story
	var ck2 := _card(tree, kid)
	(ck2.node as Button).pressed.emit()
	await _frames(4)
	check("a tap on a name opens their story", String(m.sheet._title.text).contains(kid.name), m.sheet._title.text)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
