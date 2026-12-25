extends SceneTree
## 0.79 band orders on the real screen (411 x 888): the quick row over the status line while you
## lead a band out (six buttons, the order in force lit, gone in a fight), a tap on Camp giving the
## order (toast, the status line), the orders on Menu → Your band and on Do → Here, and Help's words.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_orders079_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Orders := preload("res://sim/systems/orders.gd")
const Commands := preload("res://sim/core/commands.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const Help := preload("res://view/help.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Palette := preload("res://view/palette.gd")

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
	if m.season_card.visible:
		m.season_card.hide()
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _text_of(top) -> String:
	var out := PackedStringArray()
	var stack: Array = [top]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


## Nothing of `top`'s ends past the screen's right edge.
func _fits(top) -> String:
	var wide: float = root.get_visible_rect().size.x
	var stack: Array = [top]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Control and nd.is_visible_in_tree() and (nd is Label or nd is Button):
			var r: Rect2 = nd.get_global_rect()
			if r.end.x > wide + 1.0:
				return "%s ends at %.0f" % [nd.name, r.end.x]
		for c in nd.get_children():
			stack.append(c)
	return ""


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(240)
	if m.sheet.visible:
		m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	# Two of home with tents, asked to come on a patrol round home, and out.
	var band := []
	for nm in ["Rue", "Saul"]:
		var e = Chronicle._new_adult(w, defs, nm, w.time - 28 * Clock.year_seconds(defs.config.calendar), home)
		e.ai["traits"] = ["bold", "steady"]
		e.ai["offered_at"] = 1 << 40
		Social.shift(w, e.id, pc.id, 60.0 - Social.opinion(w, e.id, pc.id))
		Inventory.add(e.inventory, "tent", 1)
		w.ledger_change("tent", 1)
		band.append(e)
	Tiers.update(w, defs)
	for e in band:
		if e.tier != 1:
			Tiers.promote(w, defs, e)
		var spot: Vector2i = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		e.pos = spot
		e.action = null
	var err := Commands.apply(w, defs, {"type": "trip_set", "k": "patrol", "to": "home"})
	for e in band:
		Commands.apply(w, defs, {"type": "ask_join", "of": e.id})
	err = Commands.apply(w, defs, {"type": "set_out"})
	check("out_with_a_band", err == "" and pc.ai.has("sally") and Orders.following(w, pc).size() == 2, err + " %s %s" % [Orders.following(w, pc).size(), band.map(func(e): return [e.name, e.pos, e.tier, e.ai.get("asked_join", {})])])
	m._refresh_hud()
	await _frames(10)
	var row = m.hud.orders_row
	check("the_quick_row_shows", row.visible, "")
	check("six_orders", row.get_child_count() == 6, "%d" % row.get_child_count())
	check("the_row_reads", _text_of(row).contains("Camp") and _text_of(row).contains("Break") and _text_of(row).contains("Feed"), _text_of(row))
	check("the_row_fits", _fits(m.hud) == "", _fits(m.hud))
	var follow_b: Button = m.hud._order_buttons["follow"]
	check("follow_is_lit", follow_b.get_theme_color("font_color") == Palette.HEARTH, "")
	check("break_is_greyed_with_no_camp", m.hud._order_buttons["break"].disabled, "")
	await _shot("orders_row")
	# Tap Camp.
	m.hud._order_buttons["camp"].pressed.emit()
	await _frames(5)
	m._refresh_hud()
	await _frames(5)
	check("camp_is_given", Orders.word(pc) == "camp", Orders.word(pc))
	check("camp_is_lit", m.hud._order_buttons["camp"].get_theme_color("font_color") == Palette.HEARTH, "")
	var said: bool = m.hud.history.any(func(h): return String(h.text).begins_with("Make camp here"))
	check("a_toast_says_so", said, "%s" % [m.hud.history.map(func(h): return h.text)])
	check("the_status_says_so", m.hud._status.text.begins_with("Make camp here"), m.hud._status.text)
	await _shot("orders_camp")
	# Menu → Your band.
	m._refresh_menu()
	check("menu_says_your_band", m.menu.lead_button.visible and m.menu.lead_button.text == "Your band", m.menu.lead_button.text)
	m._open_lead()
	await _frames(10)
	var t := _text_of(m.sheet)
	var missing := ["Your band", "Orders", "Make camp here", "Break camp", "Free time", "Follow me", "Feed yourselves", "Wait here"].filter(func(x): return not t.to_lower().contains(x.to_lower()))
	check("lead_sheet_has_orders", missing.is_empty(), "missing %s in %s" % [missing, t.left(300)])
	check("lead_sheet_marks_now", t.contains("now"), t.left(500))
	check("lead_sheet_fits", _fits(m.sheet) == "", _fits(m.sheet))
	await _shot("lead_orders")
	m.sheet.close()
	await _frames(5)
	# Do → Here.
	m._open_do()
	await _frames(10)
	t = _text_of(m.sheet)
	check("do_here_has_orders", t.contains("Wait here") and t.contains("Go home"), t.left(500))
	check("do_here_fits", _fits(m.sheet) == "", _fits(m.sheet))
	await _shot("do_here_orders")
	m.sheet.close()
	await _frames(5)
	# A fight hides the row; it comes back after.
	m.hud.set_fight_mode(true)   # (the screen puts it back by the fight's state: checked at once)
	check("gone_in_a_fight", not row.visible, "")
	m.hud.set_fight_mode(false)
	await _frames(3)
	check("back_after_the_fight", row.visible, "")
	# Help.
	var h := Help.text("bands", defs)
	check("help_explains_orders", h.contains("Make camp here") and h.contains("Feed yourselves") and h.contains("Free time until called") and h.contains("keeps watch"), h.right(400))
	# Called off: the row goes.
	m._command({"type": "recall"})
	m._refresh_hud()
	await _frames(5)
	check("called_off_the_row_goes", not row.visible and not pc.ai.has("order"), "")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
