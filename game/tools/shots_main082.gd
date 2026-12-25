extends SceneTree
## 0.82 UI overhaul, the main screens: review pictures for the designer. Opens each screen the
## overhaul touches on whatever world is in --world-dir (the designer's, copied there) and saves
## a PNG of it, a page at a time down a long sheet, with every fold opened on a second pass.
## Nothing is asserted (that is ui_main082_check.gd); run it on the base for "before" and on the
## branch for "after":
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/shots_main082.gd -- --world-dir /abs/dir --no-new-world --shots /abs/out --prefix before

var m
var n := 0
var started := false
var shots := ""
var prefix := "shot"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
	i = args.find("--prefix")
	if i >= 0 and i + 1 < args.size():
		prefix = String(args[i + 1])
	DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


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


func _save(name: String) -> void:
	await _frames(4)
	var path := shots.path_join("%s_%s.png" % [prefix, name])
	root.get_texture().get_image().save_png(path)
	print("SHOT " + path)


## The sheet a page at a time (at most `pages`), then with every fold in it opened.
func _sheet(name: String, pages := 3, folds := true) -> void:
	await _pages(name, pages)
	if not folds:
		return
	var opened := 0
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not b.is_visible_in_tree():
			continue
		var closed_fold: bool = String(b.text).begins_with("+  ") or (b.has_meta("fold") and not bool(b.get_meta("fold_open", b.get_parent().get_meta("open", false))))
		if closed_fold:
			b.pressed.emit()
			opened += 1
			await _frames(1)
	if opened > 0:
		await _frames(3)
		await _pages(name + "_open", pages + 1)


func _pages(name: String, pages: int) -> void:
	var sc: ScrollContainer = m.sheet._scroll
	sc.scroll_vertical = 0
	await _frames(3)
	var step := maxf(200.0, sc.size.y - 60.0)
	var most := int(sc.get_v_scroll_bar().max_value - sc.size.y)
	for p in pages:
		sc.scroll_vertical = int(p * step)
		await _save(name if p == 0 else "%s_%d" % [name, p + 1])
		if p * step >= most:
			break


func _run() -> void:
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(6)
	if m.season_card.visible:
		m.season_card.hide()
	for c in ["away_card", "year_card"]:
		var card = m.get(c)
		if card != null and card is CanvasItem and card.visible:
			card.hide()
	await _save("map")
	m._open_menu()
	await _save("menu")
	var sc: ScrollContainer = m.menu._scroll
	sc.scroll_vertical = 10000
	await _save("menu_end")
	m.menu.hide()
	m._open_do()
	await _sheet("do_here", 2)
	m._open_craft()
	await _sheet("craft", 3)
	m._open_build_list()
	await _sheet("build", 3)
	var pc = m.world.pc_entity()
	if not pc.spells.is_empty():
		m._open_magic()
		await _sheet("cast", 3)
	m._open_rest()
	await _sheet("rest", 1, false)
	m._open_character()
	await _sheet("character", 5)
	m._open_skills()
	await _sheet("skills", 4)
	m._open_news("news")
	await _sheet("news", 3)
	m._open_news("prices")
	await _sheet("prices", 2, false)
	m._open_realm()
	await _sheet("realm", 4)
	m._open_band()
	await _sheet("band", 2)
	# someone of the household to talk to
	var Places = load("res://sim/systems/places.gd")
	var home: String = Places.home_id(m.world, pc)
	for id in m.world.entity_ids():
		var e = m.world.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id and home != "" and Places.home_id(m.world, e) == home:
			m._open_talk(e)
			await _sheet("talk", 3)
			break
	m._open_pack()
	await _sheet("pack", 2)
	m.sheet.close()
	print("ALL PASS")
	quit(0)
