extends SceneTree
## 1.6.2 (steady_scroll; the designer, 1 January 2027: "Hit take all on the adjacent pile without moving,
## freeze, crash to home screen"): a list whose scroll bar comes and goes changes width with it, and a line that
## only just fits flips between one line and two, for ever, within one frame. It was the pile's list,
## opened when the how-many sheet's Take was tapped: that sheet's rows are in the list till the frame's end, and
## its line was a few pixels short of the list's width. Here sheets of every height open over it: with the list
## as it was (the check must see it go round), and as it is (it must settle). A list going round is stopped here,
## where the game would freeze.
##   godot --path game --rendering-driver opengl3 --resolution 411x959 --script res://tools/ui_steady160_check.gd -- --world-dir /abs/dir --no-new-world --no-title --world-seed 7
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const UI := preload("res://view/ui_theme.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const MOST := 60        # layouts in one frame that are a sheet settling, not going round

var m
var n := 0
var going := false
var failed := 0
var moves := 0
var worst := 0
var stuck := false


func _initialize() -> void:
	RenderingServer.render_loop_enabled = false   # (only the layout is asked about: many times the speed)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if not going and m.world != null and m.sheet != null and n > 30:
		going = true
		_run()
	return n > 20000


func _frames(k: int) -> void:
	for i in k:
		await process_frame
		moves = 0


## Each time the list is laid out again: past MOST in a frame it is going round, and is stopped.
func _moved(sc: ScrollContainer) -> void:
	moves += 1
	worst = maxi(worst, moves)
	if moves > MOST and not stuck:
		stuck = true
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE


func _steadies(sc: ScrollContainer) -> Array:
	return sc.get_v_scroll_bar().visibility_changed.get_connections().filter(func(c): return String(c.callable.get_method()) == "_bar_seen")


func _line() -> Label:
	return m.sheet.find_children("*", "Label", true, false).filter(func(l): return l.text.begins_with("Of ") and l.is_visible_in_tree()).back()


## The pile's own list opened over the how-many sheet, as its Take does, some pixels taller each time (from
## below the height where the bar comes to past it): how many times it went round.
func _sweep(list: ScrollContainer, most: int) -> int:
	var times := 0
	worst = 0
	for more in range(-12, 30, 3):
		m._open_quantity("firewood", most, "Take", -1, 9)
		await _frames(4)
		stuck = false
		m._open_pack()
		for c in list.get_child(0).get_children():
			if c is HFlowContainer:
				c.visible = false   # (the filter, which a pile of wood and stone alone may not have)
			elif c.has_meta("share"):
				c.custom_minimum_size.y += more
		await _frames(3)
		if stuck:
			times += 1
	return times


func _run() -> void:
	await _frames(20)
	# every list of the game's own holds its bar's room when it must
	var lists := root.find_children("*", "ScrollContainer", true, false).filter(func(s): return s.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED)
	var loose := lists.filter(func(s): return _steadies(s).is_empty())
	check("every list on the screen is a steady one (%d)" % lists.size(), lists.size() >= 3 and loose.is_empty(), "%s" % [loose.map(func(s): return str(m.get_path_to(s)))])
	# a pile of stone and firewood at your feet
	var wd = m.world
	for it in [["stone", 10], ["firewood", 23]]:
		Inventory.add(wd.pc_entity().inventory, it[0], it[1])
		wd.ledger_change(it[0], it[1])
		m._command({"type": "drop", "item": it[0], "qty": it[1]})
	m._pack_tab = "store"
	# a count whose line fits the list, but not beside its bar
	var list: ScrollContainer = m.sheet._scroll
	list.get_child(0).resized.connect(_moved.bind(list))
	var bar: float = list.get_v_scroll_bar().get_combined_minimum_size().x
	var most := 0
	for k in range(10, 1000):
		m._open_quantity("firewood", k, "Take", -1, 9)
		await _frames(2)
		var l := _line()
		var w: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		if w > list.size.x - bar + 1.0 and w < list.size.x - 1.0:
			most = k
			break
	check("there is a count whose line only just fits (%d)" % most, most > 0)
	var held: Callable = _steadies(list)[0].callable
	list.get_v_scroll_bar().visibility_changed.disconnect(held)
	var bare: int = await _sweep(list, most)
	check("without the fix it goes round, so this check can see it (%d times)" % bare, bare > 0, "it never did")
	list.get_v_scroll_bar().visibility_changed.connect(held)
	var now: int = await _sweep(list, most)
	check("with it, it always settles (%d layouts in a frame at most)" % worst, now == 0 and worst > 0, "%d went round" % now)
	await _frames(5)
	m._open_pack()
	await _frames(10)
	m._open_quantity("firewood", most, "Take", -1, 9)
	await _frames(20)
	check("...and a sheet that fits has no bar, and its whole width", not list.get_v_scroll_bar().visible and list.get_child(0).size.x > list.size.x - 1.0, "mode %d, %s in %s" % [list.vertical_scroll_mode, list.get_child(0).size, list.size])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
