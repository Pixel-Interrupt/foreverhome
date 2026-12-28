extends SceneTree
## 0.68 on the real screen (CLAUDE.md "## 0.68 gear"): the Pack's Equipped shows every slot, an
## empty one a greyed outline whose card says what goes there and how it is made; a coin pouch is
## a row of its own with the coin it holds, the rest of the coin under Carried; a villager's sheet
## shows the empty places too; several toasts at once all stay up (a level-up no longer hides
## "learned a spell"); the fire's row says "Add firewood" (1.3: charcoal is no fire's fuel) with their pictures; holding a craft
## row names the tool and its pace; a plan's materials go green when carried.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##     --script res://tools/ui_gear068_check.gd -- --world-dir /abs/dir [--shots /abs/dir]
## (headless works too, without the pictures). Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")   # 0.68: spinning is a learned craft
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Pouch := preload("res://sim/systems/pouch.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const SlotArt := preload("res://view/slot_art.gd")
const UI := preload("res://view/ui_theme.gd")
const Sheet := preload("res://view/sheet.gd")
const Palette := preload("res://view/palette.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var playtest := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--playtest")   # a world to play it on (world17): copied into the world dir first
	var wd := args.find("--world-dir")
	if i >= 0 and i + 1 < args.size() and wd >= 0 and wd + 1 < args.size():
		DirAccess.make_dir_recursive_absolute(String(args[wd + 1]))
		DirAccess.copy_absolute(String(args[i + 1]), String(args[wd + 1]).path_join("world.json"))
		playtest = true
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


## The sheet scrolled to its foot (the Pack's Carried), then the picture.
func _shot_carried(name: String) -> void:
	m.sheet._scroll.scroll_vertical = 1 << 20
	await _frames(3)
	await _shot(name)


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _live(list: Array) -> Array:
	return list.filter(func(c): return not _going(c))


func _buttons() -> Array:
	return _live(m.sheet._rows.find_children("*", "Button", true, false))


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start):
			return b
	return null


func _labels() -> Array:
	return _live(m.sheet._rows.find_children("*", "Label", true, false)).map(func(l): return String(l.text))


func _thumbs() -> Array:
	return _live(m.sheet._rows.find_children("*", "", true, false)).filter(func(c): return c is Sheet.Thumb)


func _chips(b: Button) -> Array:   # [text, tone] of a compact row's chips
	var out := []
	for h in b.find_children("*", "HBoxContainer", true, false):
		if h.has_meta("chip"):
			out.append([String(h.get_meta("chip")), String(h.get_meta("tone", ""))])
	return out


func _tap(c: Control, hold_ms := 0) -> void:
	var p: Vector2 = c.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p
	down.global_position = p
	root.push_input(down, true)
	if hold_ms > 0:
		await create_timer(hold_ms / 1000.0).timeout
	else:
		await process_frame
	var up := down.duplicate()
	up.pressed = false
	root.push_input(up, true)


func _give(item: String, qty: int) -> void:
	Inventory.add(m.world.pc_entity().inventory, item, qty)
	m.world.ledger_change(item, qty)


func _set_coin(n: int) -> void:
	var pc = m.world.pc_entity()
	var have := Inventory.count(pc.inventory, "coin")
	if have > n:
		Inventory.take(pc.inventory, "coin", have - n)
		m.world.ledger_change("coin", -(have - n))
	elif n > have:
		_give("coin", n - have)


func _take_all(item: String) -> void:
	var pc = m.world.pc_entity()
	var have := Inventory.count(pc.inventory, item)
	if have > 0:
		Inventory.take(pc.inventory, item, have)
		m.world.ledger_change(item, -have)


## The Pack's Carried rows' words (the labels after its heading).
func _carried() -> Array:
	var all := _labels()
	var i := -1
	for k in all.size():
		if String(all[k]) == "Carried" or String(all[k]).begins_with("Carried ("):   # (1.3.2: with the count)
			i = k
	return all.slice(i + 1) if i >= 0 else []


## The chips' words on the row whose words begin `start`.
func _row_chips(start: String) -> Array:
	for l in _live(m.sheet._rows.find_children("*", "Label", true, false)):
		if String(l.text).begins_with(start):
			var row: Node = l.get_parent()
			return row.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("chip")).map(func(h): return String(h.get_meta("chip")))
	return []


func _open_equipped() -> void:
	m._open_pack()
	await _frames(2)
	var fold := _fold_head("Equipped")
	if fold != null:
		fold.pressed.emit()
	await _frames(3)


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._new_world_due = false   # (a fresh world dir: no setup screen over the world it has made)
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):   # (a fresh world dir: the setup screen stands over the world)
		m.new_world.queue_free()
		m.new_world = null
	await _frames(2)
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
	m.hud.toast("")
	if playtest:   # the playtest world: its cat, let out of the pen, and the Pack as it is
		for id in w.entity_ids():
			var c = w.entities[id]
			if c.kind == "animal" and c.alive and String(c.animal) == "cat" and c.pos != null and c.tier == 1:
				check("%s is out of the pen at %s" % [c.name, c.pos], Livestock.pen_at(w, defs, c.pos) == null, str(c.pos))
				var keep = pc.pos
				pc.pos = Places.free_beside(w, Rect2i(c.pos, Vector2i.ONE), c.pos)
				m.map_view.refresh()
				await _shot("gear068_world17_cat")
				pc.pos = keep
				m.map_view.refresh()
	# --- the Pack: every slot, the empty ones outlined -------------------------------------------
	_give("coin", 30)
	await _open_equipped()
	var words := " | ".join(_labels())
	var slots: Array = SlotArt.slots(defs)
	var missing := []
	for slot in slots:
		var role := SlotArt.role(slot)
		if not (words.contains("· " + role) or words.contains("Empty · " + role)):
			missing.append(role)
	check("Equipped shows every slot (%s)" % ", ".join(slots), missing.is_empty(), "missing %s in %s" % [str(missing), words])
	var empty := _thumbs().filter(func(t): return t.thing.has("empty"))
	check("each empty slot is an outlined picture (%d)" % empty.size(), not empty.is_empty() and empty.all(func(t): return t.thing.get("tex") != null), str(empty.map(func(t): return t.thing.get("empty"))))
	check("no pouch: the coin is under Carried", words.contains("Coin"), words)
	await _shot("gear068_pack_slots")
	var feet := empty.filter(func(t): return String(t.thing.empty) == "feet")
	if feet.is_empty():
		feet = empty   # (a world whose feet are shod: any empty place)
	if not feet.is_empty():
		var slot := String(feet[0].thing.empty)
		var first := String(SlotArt.goes_in(defs, slot)[0])
		feet[0].pressed.emit()
		await _frames(3)
		var body := String(m.sheet._detail_body.text)
		check("holding an empty slot (%s) says what goes there and how it's made" % slot, m.sheet._detail.visible and body.contains("Goes here")
				and body.contains(String(defs.get_def("items", first).label)), body)
		await _shot("gear068_empty_slot_card")
	else:
		check("an empty slot to hold", false, words)
	m.sheet.close()
	await _frames(2)
	# --- a pouch (the designer: "make sure coin pouches don't live in 'Carried'") ----------------------
	var coin_before := Inventory.count(pc.inventory, "coin")
	_set_coin(43)
	_give("hide_purse", 1)
	await _open_equipped()
	words = " | ".join(_labels())
	var carried := _carried()
	print("  43 coin and a hide purse: Carried %s" % str(carried))
	check("43 of 60: Equipped's pouch slot is the purse with [coin] 43/60", words.contains("Hide purse · pouch") and _row_chips("Hide purse · pouch").has("43/60"), "%s / %s" % [words, _row_chips("Hide purse · pouch")])
	check("43 of 60: Carried has no coin row and no pouch row", not carried.any(func(t): return t.begins_with("Coin") or t.contains("purse") or t.contains("pouch")), str(carried))
	await _shot("gear068_pouch_43")
	m.sheet.close()
	await _frames(2)
	_set_coin(80)
	await _open_equipped()
	carried = _carried()
	print("  80 coin and the purse: Carried %s" % str(carried))
	check("80 coin and a 60 purse: Equipped says 60/60", _row_chips("Hide purse · pouch").has("60/60"), str(_row_chips("Hide purse · pouch")))
	check("80 coin and a 60 purse: Carried shows 20 coin, and no purse", carried.any(func(t): return t.begins_with("Coin ×20")) and not carried.any(func(t): return t.contains("purse")), str(carried))
	await _shot("gear068_pouch_80")
	await _shot_carried("gear068_pouch_80_carried")
	m.sheet.close()
	await _frames(2)
	_give("hide_purse", 1)   # a spare: an ordinary carried thing
	await _open_equipped()
	carried = _carried()
	check("a second purse, not worn, is under Carried as anything is", carried.any(func(t): return t.begins_with("Hide purse ×1")), str(carried))
	await _shot("gear068_pouch_spare")
	await _shot_carried("gear068_pouch_spare_carried")
	m.sheet.close()
	await _frames(2)
	var pw = null   # the Trade sheet's own side: the coin with what of it is in the pouch, the purse worn
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc and e.tier == 1 and e.pos != null:
			pw = e
			break
	if pw != null:
		pw.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		m.map_view.refresh()
		m._open_trade(pw)
		await _frames(3)
		var tl := " | ".join(_labels() + _buttons().map(func(b): return String(b.text)))
		check("the Trade sheet: coin with what's in the pouch, the purse worn", tl.contains("Coin ×80") and tl.contains("60 in the pouch") and tl.contains("Hide purse ×2 · worn"), tl)
		await _shot("gear068_trade_pouch")
		m.sheet.close()
		await _frames(2)
	_take_all("hide_purse")   # no pouch: the coin row as it always was
	await _open_equipped()
	carried = _carried()
	check("no pouch: Carried's coin row as before (Coin ×80)", carried.any(func(t): return t.begins_with("Coin ×80")), str(carried))
	await _shot("gear068_no_pouch")
	await _shot_carried("gear068_no_pouch_carried")
	m.sheet.close()
	await _frames(2)
	_set_coin(coin_before)
	_give("hide_purse", 1)
	_give("coin", 50)
	# --- a villager's sheet shows the empty places ------------------------------------------------
	var hale = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc and e.tier == 1:
			hale = e
			break
	if hale != null:
		m._open_talk(hale, "about")   # (1.3, talk_sheet_redo: their gear is on the About tab)
		await _frames(3)
		var ghosts := _thumbs().filter(func(t): return t.thing.has("empty"))
		check("%s's sheet shows their empty places (%d)" % [hale.name, ghosts.size()], not ghosts.is_empty() and ghosts.any(func(t): return String(t.thing.empty) == "pouch"), str(ghosts.map(func(t): return t.thing.get("empty"))))
		await _shot("gear068_villager_slots")
		m.sheet.close()
		await _frames(2)
	# --- toasts stack ----------------------------------------------------------------------------
	m.hud.toast("")   # (each up 30 s: a loaded machine's frames can take seconds; what's held is that none hides another)
	m.hud.toast("You have learned Firebolt.", Palette.GOOD, 30.0)
	m.hud.toast("Foraging: level 12.", Palette.GOOD, 30.0, "level")
	m.hud.toast("Hunting: level 4.", Palette.GOOD, 30.0, "level")
	m.hud.toast("The rain has turned to snow.", Palette.TEXT, 30.0)
	m.hud.toast("Stored 3 roots.", Palette.TEXT, 30.0)
	await _frames(3)
	var up: Array = m.hud.toasts_up()
	var all_up := " / ".join(up)
	# 0.72 (playtest: "it now takes up a lot of real estate. Maybe just show the most recent 2 and do
	# a notification history button"): the two newest up; every one is in the bell's list (1.3,
	# personal_news_first: the player's own levels stay up before the world's weather)
	var kept := " / ".join(m.hud.history.map(func(h): return String(h.text)))
	check("the two newest toasts stay up, every one kept for the bell (%d lines: %s)" % [up.size(), all_up.replace("\n", " + ")],
			up.size() == 2 and all_up.contains("Hunting: level 4") and not all_up.contains("snow") and all_up.contains("Stored 3 roots") and kept.contains("learned Firebolt") and kept.contains("Foraging: level 12") and kept.contains("Hunting: level 4"), all_up)
	m.hud.toast("")
	m.hud.toast("Foraging: level 12.", Palette.GOOD, 30.0, "level")
	m.hud.toast("Hunting: level 4.", Palette.GOOD, 30.0, "level")
	await _frames(2)
	up = m.hud.toasts_up()
	all_up = " / ".join(up)
	check("the level-ups share one toast", up.filter(func(t): return t.contains("level")).size() == 1, all_up)
	m.hud.toast("You have learned Firebolt.", Palette.GOOD, 30.0)
	m.hud.toast("Stored 3 roots.", Palette.TEXT, 30.0)
	await _frames(2)
	check("the newest is the bottom line (what was read before)", m.hud._toast.text == "Stored 3 roots.", m.hud._toast.text)
	var r: Rect2 = m.hud._toast_panel.get_global_rect()
	check("the stack is on the screen", r.position.y >= 0.0 and r.end.y <= m.get_viewport().get_visible_rect().size.y, str(r))
	await _shot("gear068_toasts")
	m.hud.toast("")
	# --- the fire's fuel -------------------------------------------------------------------------
	var fire = null
	for s in w.structures:
		if defs.get_def("structures", s.type).has("burns") and Places.area(w, Places.home_id(w, pc)).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			fire = s
			break
	if fire != null:
		pc.pos = Places.free_beside(w, Rect2i(Vector2i(int(fire.pos[0]), int(fire.pos[1])), Vector2i(defs.get_def("structures", fire.type).footprint[0], defs.get_def("structures", fire.type).footprint[1])), pc.pos)
		m.map_view.refresh()
		_give("charcoal", 2)
		_give("firewood", 3)
		m._open_do()
		await _frames(3)
		var add := _button("Add firewood")   # 1.3: firewood is a fire's one fuel (ui_realm085_check)
		check("the fire's row names the fuel it takes: '%s'" % (add.text if add != null else ""), add != null and _button("Add charcoal") == null, str(_buttons().map(func(b): return b.text)))
		await _shot("gear068_add_firewood")
		m.sheet.close()
		await _frames(2)
	else:
		check("a fire at home", false)
	# --- a craft row's card names its tool --------------------------------------------------------
	_give("wool", 4)
	_give("drop_spindle", 1)
	Knowledge.learn(m.world, m.defs, m.world.pc_entity(), "process:spin_wool", "taught")   # (0.68: a recipe to be learned)
	m._open_craft()
	await _frames(3)
	var spin := _button("Spin")
	if spin != null:
		m.sheet._scroll.ensure_control_visible(spin)
		await _frames(3)
		print("  spin at %s, disabled %s, sheet '%s', detail up %s" % [spin.get_global_rect(), spin.disabled, m.sheet._title.text, m.sheet._detail.visible])
		await _tap(spin, UI.LONG_MS + 200)
		await _frames(2)
		var hit = m.get_viewport().gui_get_hovered_control() if m.get_viewport().has_method("gui_get_hovered_control") else null
		print("  after the hold: detail '%s', hovered %s" % [m.sheet._detail_title.text, hit])
		var card := String(m.sheet._detail_body.text)
		check("holding Spin wool names the drop spindle", m.sheet._detail.visible and card.contains("Tools (one needed): drop spindle") and card.contains("Yours: drop spindle"),
				"%s / %s on '%s' at %s" % [m.sheet._detail_title.text, card, m.sheet._title.text, spin.get_global_rect()])
		await _shot("gear068_tool_card")
	else:
		check("a Spin row on Craft", false, str(_buttons().map(func(b): return b.text)))
	m.sheet.close()
	await _frames(2)
	# --- a plan's materials go green --------------------------------------------------------------
	var spot := Vector2i(-1, -1)
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			if spot.x < 0 and Building.placement_problem(w, defs, "nest", pc.pos + Vector2i(dx, dy)) == "":
				spot = pc.pos + Vector2i(dx, dy)
	if spot.x >= 0:
		Building.place(w, defs, "nest", spot, pc.id)
		pc.pos = Places.free_beside(w, Rect2i(spot, Vector2i.ONE), spot)
		m.map_view.refresh()
		var had := Inventory.count(pc.inventory, "thatch")
		if had > 0:
			Inventory.take(pc.inventory, "thatch", had)
			w.ledger_change("thatch", -had)
		m._open_do()
		await _frames(3)
		var row := _button("Work on nest")
		var before := _chips(row) if row != null else []
		m.sheet.close()
		_give("thatch", 5)
		m._open_do()
		await _frames(3)
		row = _button("Work on nest")
		var after := _chips(row) if row != null else []
		check("Work on it: red with none carried, green carried (%s -> %s)" % [before, after],
				before.any(func(c): return c[1] == "bad") and not after.is_empty() and after.all(func(c): return c[1] == "good"), "")
		await _shot("gear068_plan_green")
		m.sheet.close()
	else:
		check("somewhere to lay a nest", false)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## 0.82: a fold's header (Sheet.begin_fold): the fold look and an arrow, its words without "+" / "−".
func _fold_head(start: String, open := false) -> Button:
	for b in _buttons():
		if b.has_meta("fold") and bool(b.get_meta("fold_open", false)) == open and String(b.text).begins_with(start):
			return b
	return null
