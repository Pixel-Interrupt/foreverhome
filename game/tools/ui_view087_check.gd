extends SceneTree
## 0.87 (view) on the real screen:
##  - the d-pad: the carved oak round baked by tools/make_dpad.gd, its lit arm turned a quarter at a
##    time onto the arm held; the quadrants, dead zone and signals as they were;
##  - the Stance picture (the knight in the hawk) on the HUD's Stance button and the fight's;
##  - the handcart's chips on the Pack: how full in ink, then [pace] what it takes off in red, only
##    while it does;
##  - a long-press card is the whole sheet: the same panel, the title, tabs, list and Close hidden, a
##    bigger ember "Tap to close" bar, and the sheet back as it was when it goes;
##  - "Tap it again to plan..." after the first tap only;
##  - a batch run's tally: items made done, inputs left remaining; a plain craft's still sensible;
##  - the stone fishing rod tied with rope; the Gaelic names and village style.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_view087_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## (headless too, without the pictures). Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".
## tests/test_ui_view087.py runs it.

const Inventory := preload("res://sim/systems/inventory.gd")
const Building := preload("res://sim/systems/building.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const DPad := preload("res://view/dpad.gd")
const Rows := preload("res://view/rows.gd")
const Sheet := preload("res://view/sheet.gd")
const UI := preload("res://view/ui_theme.gd")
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


func _can_shoot() -> bool:
	return shots != "" and DisplayServer.get_name() != "headless"


func _shot(name: String) -> void:
	if not _can_shoot():
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
	print("shot " + shots.path_join(name + ".png"))


## The screen's pixels in `r` (the screen as drawn now), or null without a screen.
func _grab(r: Rect2) -> Image:
	if not _can_shoot():
		return null
	var img: Image = root.get_texture().get_image()
	return img.get_region(Rect2i(r).intersection(Rect2i(Vector2i.ZERO, img.get_size())))


func _press(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	root.push_input(ev, true)


func _move(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(ev, true)


func _give(w, pc, item: String, qty: int) -> void:
	Inventory.add(pc.inventory, item, qty)
	w.ledger_change(item, qty)


## Open ground for `type` near `near` (and a tile clear round it), or (-1, -1).
func _site(w, type: String, near: Vector2i, within := 8) -> Vector2i:
	var fp: Array = m.defs.get_def("structures", type).footprint
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(near.y - within, near.y + within):
		for x in range(near.x - within, near.x + within):
			var at := Vector2i(x, y)
			if Building.placement_problem(w, m.defs, type, at) != "":
				continue
			var clear := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := at + Vector2i(dx, dy)
					if w.structure_at(p) != null or not w.map.walkable(p):
						clear = false
			var d: int = (at - near).length_squared()
			if clear and d < best_d:
				best = at
				best_d = d
	return best


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(4)
	var pc = m.world.pc_entity()
	pc.action = null
	_data()
	await _pad()
	await _stance()
	await _cart()
	await _card()
	await _placing()
	await _tally()
	_end()


# --- the stone rod, the names -------------------------------------------------------------------------

func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _data() -> void:
	var rod: Dictionary = m.defs.get_def("processes", "make_stone_rod")
	var ins: Array = rod.get("inputs", []).map(func(x): return String(x.item))
	check("the stone fishing rod is tied with rope, not linen thread", "rope" in ins and not ("linen_thread" in ins), str(ins))
	var rope_by: Dictionary = m.defs.get_def("processes", "twist_reed_rope")
	check("...rope twisted from reeds by hand (twist_reed_rope makes rope)", rope_by.outputs.any(func(o): return String(o.item) == "rope"), "")
	var world_cfg: Dictionary = _json("res://data/config/world.json")
	var names: Array = world_cfg.newcomers.names
	var want := ["Bruidge", "Cathal", "Aed", "Ailill", "Conaing", "Cuiline", "Maeldúin"]
	var gone := ["Colin", "Toby", "Meg", "Hazel", "Fern", "Rose", "Gwen"]
	check("the newcomers' names have the Gaelic ones asked for", want.all(func(x): return x in names), str(want.filter(func(x): return not (x in names))))
	check("...and none of the modern ones", not gone.any(func(x): return x in names), str(gone.filter(func(x): return x in names)))
	var peoples: Variant = _json("res://data/peoples/peoples.json")
	var in_all := true
	for p in (peoples.peoples if peoples is Dictionary and peoples.has("peoples") else []):
		if p.has("names") and not ("Cathal" in p.names):
			in_all = false
	check("...for any people (Cathal among every people's names)", in_all, "")
	var styles: Dictionary = world_cfg.start.village_names.styles
	check("a Gaelic style of village names (heads and tails)", styles.has("gaelic") and not styles.gaelic.heads.is_empty() and not styles.gaelic.tails.is_empty(), "")


# --- the d-pad ----------------------------------------------------------------------------------------

func _centroid(img: Image) -> Vector2:
	var sum := Vector2.ZERO
	var k := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				sum += Vector2(x, y)
				k += 1
	return sum / maxf(1.0, k) - Vector2(img.get_size()) / 2.0


func _pad() -> void:
	var pad: DPad = m.hud.pad
	check("the pad is the carved oak round (150 px, baked)", DPad.PAD_ART.get_size() == Vector2(150, 150) and DPad.PAD_LIT.get_size() == Vector2(150, 150)
			and DPad.PAD_ART.resource_path.ends_with("FH_pad_oak.png") and pad.custom_minimum_size == Vector2(DPad.SIZE, DPad.SIZE), "")
	var c := Vector2(DPad.SIZE, DPad.SIZE) / 2.0
	var cases := [[c, Vector2i.ZERO], [c + Vector2(DPad.DEAD - 1.0, 0), Vector2i.ZERO], [c + Vector2(60, 0), Vector2i(1, 0)], [c + Vector2(0, 60), Vector2i(0, 1)],
			[c + Vector2(-60, 0), Vector2i(-1, 0)], [c + Vector2(0, -60), Vector2i(0, -1)], [c + Vector2(50, 40), Vector2i(1, 0)], [c + Vector2(40, 50), Vector2i(0, 1)]]
	var wrong := []
	for t in cases:
		if DPad._dir_at(t[0]) != t[1]:
			wrong.append(str(t))
	check("the quadrants and the dead zone are as they were", wrong.is_empty(), ", ".join(PackedStringArray(wrong)))
	# the lit arm is the right one's, and a quarter turn clockwise (y down) per turns_for lands it on the arm held
	var lit: Image = DPad.PAD_LIT.get_image()
	lit.decompress()
	var bad := []
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
		var img: Image = lit.duplicate()
		for k in DPad.turns_for(d):
			img.rotate_90(CLOCKWISE)
		var at := _centroid(img).normalized()
		if at.dot(Vector2(d)) < 0.9:
			bad.append("%s -> %s" % [d, at])
	check("the lit overlay turned for each arm sits on that arm", bad.is_empty(), ", ".join(PackedStringArray(bad)))
	# by touch: the signals as before
	var got := []
	var ups := [0]
	var taps := [0]
	var on_dir := func(d): got.append(d)
	var on_up := func(): ups[0] += 1
	var on_tap := func(): taps[0] += 1
	pad.direction.connect(on_dir)
	pad.released.connect(on_up)
	pad.centre_tapped.connect(on_tap)
	var g: Rect2 = pad.get_global_rect()
	var mid: Vector2 = g.get_center()
	var frames := {}
	frames["idle"] = _grab(g)
	_press(mid + Vector2(55, 0), true)
	await _frames(3)
	check("a press on the right arm walks right and lights it", pad.held and pad.dir == Vector2i(1, 0) and got == [Vector2i(1, 0)], "held %s dir %s got %s" % [pad.held, pad.dir, got])
	frames["right"] = _grab(g)
	for step in [[Vector2(0, 55), "down"], [Vector2(-55, 0), "left"], [Vector2(0, -55), "up"]]:
		_move(mid + step[0])
		await _frames(3)
		frames[step[1]] = _grab(g)
	check("rolling the thumb turns the corners (down, left, up)", got == [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)] and pad.dir == Vector2i(0, -1), str(got))
	_press(mid + Vector2(0, -55), false)
	await _frames(3)
	check("lifting the thumb lets go (released once)", not pad.held and pad.dir == Vector2i.ZERO and ups[0] == 1, "held %s ups %d" % [pad.held, ups[0]])
	_press(mid, true)
	await _frames(2)
	check("a press on the middle waits for the lift (no walk)", pad._centre and not pad.held and got.size() == 4, "")
	frames["centre"] = _grab(g)
	_press(mid, false)
	await _frames(3)
	check("...and the lift opens the map (centre_tapped)", taps[0] == 1 and not pad._centre, "taps %d" % taps[0])
	if m.minimap != null and m.minimap.visible:
		m.minimap.toggle()   # (put the map away again)
		await _frames(3)
	pad.direction.disconnect(on_dir)
	pad.released.disconnect(on_up)
	pad.centre_tapped.disconnect(on_tap)
	m.world.pc_entity().action = null
	if _can_shoot() and frames.idle != null:
		if frames.idle is Image and frames.right is Image:
			check("on the screen, holding the right arm changes its pixels", frames.idle.get_data() != frames.right.get_data(), "")
		var names := ["idle", "right", "down", "left", "up", "centre"]
		var w: int = frames.idle.get_width()
		var h: int = frames.idle.get_height()
		var strip := Image.create(w * names.size() * 2 + 8 * (names.size() - 1), h * 2, false, Image.FORMAT_RGBA8)
		strip.fill(Color(0.1, 0.1, 0.1))
		for i in names.size():
			var f: Image = frames[names[i]]
			f.convert(Image.FORMAT_RGBA8)
			f.resize(w * 2, h * 2, Image.INTERPOLATE_NEAREST)
			strip.blit_rect(f, Rect2i(0, 0, w * 2, h * 2), Vector2i(i * (w * 2 + 8), 0))
		strip.save_png(shots.path_join("view087_dpad.png"))
		print("shot " + shots.path_join("view087_dpad.png"))


# --- the Stance picture ---------------------------------------------------------------------------------

func _stance() -> void:
	var b: Button = m.hud._stance_button
	check("the HUD's Stance button wears the knight in the hawk", b.icon != null and b.icon.resource_path.ends_with("FH_stat_stance.png") and String(b.get_meta("map_icon", "")) == "FH_stat_stance.png",
			str(b.icon.resource_path if b.icon != null else "none"))
	var f: Button = m.hud.fight_stance_button
	var pic: TextureRect = null
	for ch in f.get_children():
		if ch is TextureRect:
			pic = ch
	check("...and so does the fight's Stance button", String(f.get_meta("picture", "")) == "FH_stat_stance.png" and pic != null and pic.texture == b.icon, str(f.get_meta("picture", "")))
	var img: Image = load("res://art/stats/FH_stat_stance.png").get_image()
	check("the stance icon is a 34 px stat picture", img.get_size() == Vector2i(34, 34), str(img.get_size()))
	if _can_shoot():
		var r: Rect2 = b.get_global_rect()
		var cut := _grab(r.grow(4.0))
		if cut != null:
			cut.resize(cut.get_width() * 3, cut.get_height() * 3, Image.INTERPOLATE_NEAREST)
			cut.save_png(shots.path_join("view087_stance_button.png"))
			print("shot " + shots.path_join("view087_stance_button.png"))


# --- the handcart's chips ---------------------------------------------------------------------------------

func _chips() -> Array:
	var out := []
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is HBoxContainer and nd.has_meta("chip") and nd.is_visible_in_tree():
			out.append(nd)
		for ch in nd.get_children():
			stack.push_front(ch)
	return out


## The cart's chips on the Pack as shown: [the cart chip, the pace chip or null].
func _cart_line() -> Array:
	m._open_pack()
	await _frames(6)
	var cart = null
	var pace = null
	for ch in _chips():
		var pic: TextureRect = null
		for k in ch.get_children():
			if k is TextureRect:
				pic = k
		if pic != null and pic.texture != null and pic.texture.resource_path.get_file().contains("handcart") and String(ch.get_meta("chip")).ends_with("%"):
			cart = ch
			var after: int = ch.get_index() + 1
			var row = ch.get_parent()
			if after < row.get_child_count():
				var nx = row.get_child(after)
				if nx.has_meta("stat") and String(nx.get_meta("stat")) == "pace":
					pace = nx
	return [cart, pace]


func _cart() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var kept: Array = pc.inventory.duplicate(true)
	for st in pc.inventory:   # (an empty cart: nothing else carried)
		w.ledger_change(String(st.item), -int(st.qty))
	pc.inventory = []
	_give(w, pc, "handcart", 1)
	var line: Array = await _cart_line()
	var cart = line[0]
	check("an empty cart: [cart] 0%% in ink, no pace chip", cart != null and String(cart.get_meta("tone")) == "plain" and String(cart.get_meta("chip")) == "%d%%" % roundi(maxf(0.0, Inventory.cart_load(defs, pc)) * 100.0)
			and line[1] == null, "cart %s, pace %s" % [cart.get_meta("chip") if cart != null else "none", line[1] != null])
	m.sheet.close()
	await _frames(2)
	var k := 0
	while Inventory.cart_load(defs, pc) < 0.4 and k < 400:
		_give(w, pc, "stone", 5)
		k += 1
	var slow := 100 - roundi(100.0 / Inventory.pace_mult(defs, pc))
	line = await _cart_line()
	cart = line[0]
	var pace = line[1]
	check("a loaded cart (%d%%): its load in ink first" % roundi(Inventory.cart_load(defs, pc) * 100.0), cart != null and String(cart.get_meta("tone")) == "plain"
			and String(cart.get_meta("chip")) == "%d%%" % roundi(Inventory.cart_load(defs, pc) * 100.0), str(cart.get_meta("chip") if cart != null else "none"))
	var pace_pic := false
	if pace != null:
		for ch in pace.get_children():
			if ch is TextureRect and ch.texture != null and ch.texture.resource_path.ends_with("FH_stat_pace.png"):
				pace_pic = true
	check("...then [pace] −%d%% in red" % slow, slow > 0 and pace != null and String(pace.get_meta("tone")) == "bad" and String(pace.get_meta("chip")) == "%s%d%%" % [Rows.MINUS, slow] and pace_pic,
			"pace %s" % (str(pace.get_meta("chip")) + " " + str(pace.get_meta("tone")) if pace != null else "none"))
	if cart != null:
		await _frames(2)
		var r: Rect2 = cart.get_parent().get_global_rect()
		var cut := _grab(r.grow(4.0))
		if cut != null:
			cut.resize(cut.get_width() * 2, cut.get_height() * 2, Image.INTERPOLATE_NEAREST)
			cut.save_png(shots.path_join("view087_cart_chips.png"))
			print("shot " + shots.path_join("view087_cart_chips.png"))
	m.sheet.close()
	await _frames(2)
	for st in pc.inventory:
		w.ledger_change(String(st.item), -int(st.qty))
	pc.inventory = kept
	for st in pc.inventory:
		w.ledger_change(String(st.item), int(st.qty))


# --- the long-press card is the sheet ----------------------------------------------------------------------

func _held_row() -> Button:
	var sc: ScrollContainer = m.sheet._scroll
	var view := sc.get_global_rect()
	var held: Button = null
	var stack: Array = [m.sheet._rows]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and not nd.disabled and nd.is_visible_in_tree() and nd.get_children().any(func(c): return c is Sheet.DogEar):
			var r: Rect2 = nd.get_global_rect()
			if view.encloses(r) and (held == null or r.position.y > held.get_global_rect().position.y):
				held = nd
		for c in nd.get_children():
			stack.append(c)
	return held


func _card() -> void:
	m._open_build_list()   # (the Build tab: its rows have more to say, and Do's tabs over them)
	await _frames(8)
	for b in m.sheet.find_children("*", "Button", true, false):   # (its folds open, as polish061 has them)
		if b.has_meta("fold") and not bool(b.get_meta("fold_open", false)) and not b.is_queued_for_deletion():
			b.pressed.emit()
	await _frames(4)
	var sh = m.sheet
	var sc: ScrollContainer = sh._scroll
	var bar := sc.get_v_scroll_bar()
	if bar.max_value - sc.size.y > 60.0:
		sc.scroll_vertical = 40
		await _frames(3)
	var panel0: Rect2 = sh._panel.get_global_rect()
	var box0: Rect2 = sh._box.get_global_rect()
	var at: int = sc.scroll_vertical
	var tabs: Array = sh.find_children("*", "Button", true, false).filter(func(b): return b.toggle_mode and String(b.text) in ["Craft", "Build"] and b.is_visible_in_tree())
	check("the Build sheet shows its tabs, title and Close", not tabs.is_empty() and sh._title.is_visible_in_tree() and sh.close_button.is_visible_in_tree(), "%d tabs" % tabs.size())
	var held := _held_row()
	while held == null and sc.scroll_vertical + sc.size.y < bar.max_value - 1.0:   # (1.7.1: in some worlds nothing in the first sheetful can be built: further down)
		sc.scroll_vertical += int(sc.size.y * 0.6)
		await _frames(3)
		held = _held_row()
		at = sc.scroll_vertical
	if held == null:
		check("a row with more to say on Build", false, "none")
		sh.close()
		return
	var text := held.text
	var p: Vector2 = held.get_global_rect().get_center()
	_press(p, true)
	await create_timer((UI.LONG_MS + 150) / 1000.0).timeout
	_press(p, false)
	await _frames(6)
	var card: Rect2 = sh._detail.get_global_rect()
	check("holding '%s' shows its card" % text, sh._detail.visible, "")
	check("the sheet keeps its size and place (no resize, no shunt)", sh._panel.get_global_rect().position.distance_to(panel0.position) <= 1.0 and absf(sh._panel.get_global_rect().size.y - panel0.size.y) <= 1.0,
			"%s, was %s" % [sh._panel.get_global_rect(), panel0])
	check("the card covers the whole sheet", card.position.y <= box0.position.y + 1.0 and card.end.y >= box0.end.y - 2.0 and card.size.x >= box0.size.x - 2.0, "card %s, sheet %s" % [card, box0])
	var shown_tabs: Array = tabs.filter(func(b): return is_instance_valid(b) and b.is_visible_in_tree())
	check("...the tabs, the title, the list and Close hidden", shown_tabs.is_empty() and not sh._title.is_visible_in_tree() and not sc.is_visible_in_tree() and not sh.close_button.is_visible_in_tree(),
			"tabs %d, title %s, list %s, close %s" % [shown_tabs.size(), sh._title.is_visible_in_tree(), sc.is_visible_in_tree(), sh.close_button.is_visible_in_tree()])
	var bar_box: PanelContainer = sh._detail_close
	var words: Label = null
	for ch in bar_box.get_children():
		if ch is Label:
			words = ch
	var sb = bar_box.get_theme_stylebox("panel")
	check("\"Tap to close\" is a bar of its own colour, bigger than the words", bar_box.is_visible_in_tree() and bar_box.size.y >= Sheet.CARD_CLOSE_H - 1.0 and words != null and String(words.text) == "Tap to close"
			and words.get_theme_font_size("font_size") > sh._detail_body.get_theme_font_size("font_size") and sb is StyleBoxFlat and sb.bg_color.is_equal_approx(Palette.HEARTH)
			and bar_box.get_global_rect().end.y <= box0.end.y + 2.0, "bar %s, words %s" % [bar_box.size, words.text if words != null else "none"])
	await _shot("view087_help_card")
	# a tap on the bar puts it away: the sheet as it was
	_press(bar_box.get_global_rect().get_center(), true)
	_press(bar_box.get_global_rect().get_center(), false)
	await _frames(6)
	var back_tabs: Array = tabs.filter(func(b): return is_instance_valid(b) and b.is_visible_in_tree())
	check("put away, the sheet is back as it was", not sh._detail.visible and back_tabs.size() == tabs.size() and sh._title.is_visible_in_tree() and sc.is_visible_in_tree() and sh.close_button.is_visible_in_tree()
			and sh._panel.get_global_rect().is_equal_approx(panel0) and sc.scroll_vertical == at, "card %s, tabs %d of %d, panel %s was %s, scroll %d was %d" % [sh._detail.visible, back_tabs.size(), tabs.size(),
			sh._panel.get_global_rect(), panel0, sc.scroll_vertical, at])
	# a card over a card, then put away by a tap outside: still the sheet as it was
	sh.describe("One", "First words.")
	await _frames(3)
	sh.describe("Two", "Second words.")
	await _frames(3)
	check("a second card keeps the sheet's size", sh._detail.visible and absf(sh._panel.get_global_rect().size.y - panel0.size.y) <= 1.0 and sh._detail_title.text == "Two", str(sh._panel.get_global_rect()))
	sh._detail.visible = false
	await _frames(4)
	check("...and its going puts everything back", sh._title.is_visible_in_tree() and sc.is_visible_in_tree() and sh.close_button.is_visible_in_tree() and sc.scroll_vertical == at, "scroll %d" % sc.scroll_vertical)
	sh.close()
	await _frames(3)


# --- placing: "Tap it again" only after the first tap -------------------------------------------------------

func _says(start: String) -> bool:
	return m.hud._stack.any(func(t): return String(t.get("text", "")).contains(start))


func _placing() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var type := "standing_torch"
	var d: Dictionary = m.defs.get_def("structures", type)
	var at := _site(w, type, pc.pos, 6)
	if at.x < 0:
		check("open ground for a torch", false, "none")
		return
	m._stop_placing()
	m._placing = type
	m.hud.toast("Tap where the %s should stand (its top-left corner). You can move it before you confirm." % String(d.label).to_lower(), Palette.TEXT, 8.0, m.PLACING_TOAST)
	check("choosing it: no \"Tap it again\" yet", not _says("Tap it again"), "")
	var plans0: int = w.plans.size()
	m._on_map_tapped(at)
	await _frames(2)
	check("the first tap: \"Tap it again to plan the ...\" (and not \"Tap where\" as well)", _says("Tap it again to plan the") and not _says("Tap where"), str(m.hud._stack.map(func(t): return t.text)))
	m._on_map_tapped(at)
	await _frames(2)
	check("the second tap plans it and the prompt goes", w.plans.size() == plans0 + 1 and not _says("Tap it again") and not _says("Tap where") and m._placing == "",
			"plans %d -> %d, toasts %s" % [plans0, w.plans.size(), m.hud._stack.map(func(t): return t.text)])
	# a sheet opened mid-placing cancels it, prompt and all
	m._placing = type
	m._on_map_tapped(_site(w, type, pc.pos + Vector2i(3, 3), 6))
	await _frames(2)
	m._stop_placing()
	check("cancelled, the prompt goes too", not _says("Tap it again"), "")
	m.hud.toast("")


# --- the tally ------------------------------------------------------------------------------------------

## Steps the world until `rounds` "made" events of the player's work have been told (or the run ends),
## the screen reading them as it goes; the items each made.
func _run_rounds(rounds: int, item: String) -> Array:
	var w = m.world
	var pc = w.pc_entity()
	var made := []
	var seen: int = w.events.size()
	for i in 6000:
		Sim.step(w, m.defs)
		if w.events.size() != seen:
			for k in range(seen, w.events.size()):
				var ev: Dictionary = w.events[k]
				if ev.kind == "made" and pc.id in ev.who:
					made.append(int(ev.data.get("made", {}).get(item, 0)))
			seen = w.events.size()
			m._announce_events()
		if made.size() >= rounds or pc.action == null:
			break
	m._refresh_hud()
	return made


func _tally_of(text: String) -> Array:
	var re := RegEx.new()
	re.compile("(\\d+)[^,.]* (?:made|gathered|caught|done), (\\d+) [a-z ]+ left")   # 1.3 (work_status_words): "22 cooked meat made, 16 raw meat left"
	var r := re.search(text)
	return [int(r.get_string(1)), int(r.get_string(2))] if r != null else []


func _tally() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for nd in pc.needs:
		pc.needs[nd] = 100.0
	var spot := _site(w, "campfire", pc.pos, 6)
	if spot.x < 0:
		check("ground for a fire", false, "none")
		return
	var fire: Dictionary = w.add_structure(defs, "campfire", spot, 48.0)
	_give(w, pc, "raw_meat", 16)
	pc.pos = spot + Vector2i(1, 0) if w.map.walkable(spot + Vector2i(1, 0)) and w.structure_at(spot + Vector2i(1, 0)) == null else spot + Vector2i(0, 1)
	var err: String = Commands.apply(w, defs, {"type": "work", "process": "cook_meat", "repeat": true})
	check("cooking meat by the fire begins", err == "" and pc.action != null and pc.action.type == "work", err)
	if err != "":
		return
	var made := _run_rounds(2, "cooked_meat")
	var items := 0
	for x in made:
		items += x
	var shelves: Array = Work.home_stores_beside(w, defs, pc)
	var raw: int = Inventory.count(pc.inventory, "raw_meat")
	for s in shelves:
		raw += Inventory.count(s.storage, "raw_meat")
	var t := _tally_of(String(m.hud._status.text))
	print("  status: %s (rounds %s)" % [m.hud._status.text, made])
	check("a batch: \"done\" is the meat cooked (%d items in %d rounds), \"remaining\" the raw meat left (%d)" % [items, made.size(), raw],
			made.size() >= 2 and items > made.size() and t == [items, raw], "tally %s" % str(t))
	pc.action = null
	m._refresh_hud()
	# a plain craft (three thatch a rope): done is ropes made, remaining the rounds the thatch allows
	_give(w, pc, "thatch", 9)
	err = Commands.apply(w, defs, {"type": "work", "process": "twist_reed_rope", "repeat": true})
	if err != "":
		check("twisting rope begins", false, err)
	else:
		made = _run_rounds(1, "rope")
		var thatch: int = Inventory.count(pc.inventory, "thatch")
		for s in Work.home_stores_beside(w, defs, pc):
			thatch += Inventory.count(s.storage, "thatch")
		var ropes := 0
		for x in made:
			ropes += x
		t = _tally_of(String(m.hud._status.text))
		print("  status: %s" % m.hud._status.text)
		check("a plain craft: %d rope done, %d remaining (rounds of three thatch)" % [ropes, thatch / 3], made.size() == 1 and t == [maxi(1, ropes), thatch / 3], "tally %s" % str(t))
		check("1.3: a plain craft says made, and runs left", String(m.hud._status.text).contains(" made, %d run" % (thatch / 3)), m.hud._status.text)
	pc.action = null
	m._refresh_hud()
	# 1.3 (work_status_words; the designer: "mining ore: 20 ore gathered, 4 nodes left"): a gathering
	# says what it has gathered, and what is left of the ground beside you, named for it
	var qreq: Dictionary = defs.get_def("processes", "quarry_stone").requires
	var qat := Vector2i(-1, -1)
	for r in range(1, 220):
		for dy in range(-r, r + 1):
			for dx in [-r, r] if absi(dy) != r else range(-r, r + 1):
				var t0: Vector2i = pc.pos + Vector2i(dx, dy)
				if qat.x >= 0 or not w.map.in_bounds(t0) or not w.map.walkable(t0) or w.structure_at(t0) != null:
					continue
				var rocks := 0
				for off in Work.AROUND:
					if Work.source_ok(w, qreq, t0 + off, "quarry_stone"):
						rocks += 1
				if rocks >= 3:   # (rock left after the first round, so the work goes on)
					qat = t0
		if qat.x >= 0:
			break
	if qat.x < 0:
		check("rock to quarry", false, "none on the map")
	else:
		pc.pos = qat
		err = Commands.apply(w, defs, {"type": "work", "process": "quarry_stone", "repeat": true})
		if err != "":
			check("quarrying begins", false, err)
		else:
			made = _run_rounds(1, "stone")
			var stone := 0
			for x in made:
				stone += x
			var st := String(m.hud._status.text)
			print("  status: %s (%d rows on the screen)" % [st, m.hud._status.get_line_count()])
			var nodes: int = m._rounds_left(pc, "quarry_stone", true)
			check("1.3: a gathering: \"%d stone gathered, %d nodes left\"" % [stone, nodes], made.size() == 1 and stone > 0 and nodes >= 0
					and st.contains("%d stone gathered, %d %s left" % [stone, nodes, "node" if nodes == 1 else "nodes"]), st)
	pc.action = null
	fire["fuel"] = 0.0
	m._refresh_hud()
