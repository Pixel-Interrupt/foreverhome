extends SceneTree
## 1.3: the small screen fixes, on the real screen (411 x 888). Scenario names (`small130::<name>`) are
## the asks ledger's proof:
##  - the_wait_toggle_says_tap_to_pause (tap_to_pause): tapped on, the Wait toggle reads "Tap to pause";
##  - steel_is_smelted (smelt_steel_label): making steel is "Smelt steel" on its Craft row and the toggle;
##  - the_load_let_go_is_named (fight_drop_words): a fight with a sumpter pack lets go of the sumpter
##    pack, by name, not "the handcart";
##  - no_draught_under_cant (draught_not_cant): a healing draught that can't be drunk now isn't on Here
##    at all, so Here has nothing and Do opens on Craft;
##  - the_store_tab_reads_storage (store_tab_storage): beside a hut, the Pack's tab for it is Storage,
##    and where the place's things are kept is "Village" (1.3.2);
##  - settings_shows_the_version (version_on_settings): the Settings page ends with the version and
##    "Playtesting" (a public build says "Public Release": tests/test_public_export.py);
##  - inputs_green_and_red (inputs_red_green): Smelt iron and Smelt steel show what they take, green
##    at hand and red short, even with nothing short; Build and a plan's chips come from the same helper;
##  - quality_glows_in_a_chest (chest_quality_glow): a fine piece glows in a chest, a good one in "Put
##    in from your pack", and a fine one in a store's list;
##  - worn_gear_says_so (wear_on_card): a worn axe's card, equipped and carried, says how worn it is in
##    a word and the uses left, with nothing in brackets;
##  - rubble_shows_in_snow (rubble_in_snow): in winter, broken stone and a dug pit stay dark against the
##    snow on the grass beside them (and did not before).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_small130_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Commands := preload("res://sim/core/commands.gd")
const Carts := preload("res://sim/systems/carts.gd")
const Chest := preload("res://sim/systems/chest.gd")
const Tools := preload("res://sim/systems/tools.gd")
const TileArt := preload("res://view/tile_art.gd")
const MenuPanel := preload("res://view/menu_panel.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var scen := {}   # scenario -> failures


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(sc: String, name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + "%s: %s" % [sc, name] + ("" if ok else ": " + why))
	if not scen.has(sc):
		scen[sc] = 0
	if not ok:
		failed += 1
		scen[sc] += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 90000:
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


func _texts() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Control", true, false):
		if c.is_queued_for_deletion() or not c.is_visible_in_tree():
			continue
		if c is Label or c is Button or c is RichTextLabel:
			bits.append(String(c.text))
	return "\n".join(bits)


func _open_folds() -> void:
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.has_meta("fold") and not b.is_queued_for_deletion() and b.is_visible_in_tree() and not bool(b.get_meta("fold_open", false)):
			b.pressed.emit()


## The visible compact row whose words begin with `words`.
func _row(words: String) -> Button:
	for b in m.sheet.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and String(b.text).begins_with(words):
			return b
	return null


## A row's chips: [tone, missing] each.
func _chips(b: Button) -> Array:
	var out := []
	for h in b.find_children("*", "HBoxContainer", true, false):
		if h.has_meta("chip") and h.has_meta("tone"):
			out.append([String(h.get_meta("tone")), String(h.get_meta("missing", ""))])
	return out


func _thumb(item: String, glow := -1):
	for nd in m.sheet.find_children("*", "Button", true, false):
		if nd.is_queued_for_deletion() or not nd.is_visible_in_tree() or not nd.has_method("marks"):
			continue
		if String(nd.thing.get("item", "")) == item and (glow < 0 or int(nd.marks().glow) == glow):
			return nd
	return null


func _hut(w, e):
	if e.bed != null and w.dwelling_at(e.bed) != null:
		return w.dwelling_at(e.bed)
	for s in Places.in_area(w, Places.home_area(w, e)):
		if int(m.defs.get_def("structures", String(s.type)).get("capacity", 0)) > 0:
			return s
	return null


func _give(w, pc, item: String, qty: int, q := 0) -> void:
	Inventory.add(pc.inventory, item, qty, 0.0, q)
	w.ledger_change(item, qty)


func _clear_pack(w, pc) -> void:
	for st in pc.inventory.duplicate():
		w.ledger_change(String(st.item), -int(st.qty))
	pc.inventory.clear()
	pc.ai.erase(Tools.SLOT)


## The first walkable open tile from `start` (by rings) where `ok` holds.
func _spot(w, start: Vector2i, ok: Callable) -> Vector2i:
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := start + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null and ok.call(p):
					return p
	return Vector2i(-1, -1)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(240)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._stop_time()
	pc.action = null
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
	for k in pc.needs:
		pc.needs[k] = 90.0
	m._announce_events()
	var start: Vector2i = pc.pos
	var kept_inv: Array = pc.inventory.duplicate(true)

	# --- tap_to_pause ---
	m.hud.hold_button.button_pressed = true   # (a real tap: the toggle's own signal starts the time)
	await _frames(3)
	m._refresh_hud()
	await _frames(2)
	check("the_wait_toggle_says_tap_to_pause", "tapped on, it reads Tap to pause", String(m.hud.hold_button.text) == "Tap to pause" and m.hud.hold_button.is_visible_in_tree(), String(m.hud.hold_button.text))
	await _shot("small130_tap_to_pause")
	m.hud.hold_button.button_pressed = false
	m._stop_time()
	await _frames(2)
	m._refresh_hud()
	await _frames(2)
	check("the_wait_toggle_says_tap_to_pause", "tapped off, it says what a tap does again (Wait)", String(m.hud.hold_button.text) == "Wait", String(m.hud.hold_button.text))
	pc.action = null

	# --- steel_is_smelted, inputs_green_and_red ---
	_clear_pack(w, pc)
	pc.skills["smithing"] = 35.0
	var forge_at := _spot(w, start, func(p): return w.map.walkable(p + Vector2i(1, 0)) and w.structure_at(p + Vector2i(1, 0)) == null and Commands.store_near(w, defs, p + Vector2i(1, 0)) == null)
	var forge: Dictionary = w.add_structure(defs, "forge", forge_at)
	pc.pos = forge_at + Vector2i(1, 0)
	_give(w, pc, "iron_ore", 2)
	_give(w, pc, "iron", 2)
	m.row_memo = false
	m._open_craft()
	await _frames(6)
	_open_folds()
	await _frames(6)
	var steel := _row("Smelt steel")
	var iron := _row("Smelt iron")
	check("steel_is_smelted", "the Craft row reads Smelt steel", steel != null and _row("Craft steel") == null, _texts().left(900))
	pc.action = {"type": "work", "process": "make_steel", "progress": 0}
	check("steel_is_smelted", "and the toggle's word for it is Smelt", m.hold_verb(pc) == "Smelt", m.hold_verb(pc))
	pc.action = null
	var ic: Array = _chips(iron) if iron != null else []
	var sc: Array = _chips(steel) if steel != null else []
	check("inputs_green_and_red", "Smelt iron: the ore at hand green, the charcoal red", ic.size() == 2 and ic.has(["good", ""]) and ic.has(["bad", "charcoal"]), str(ic))
	check("inputs_green_and_red", "Smelt steel: the iron at hand green, the charcoal red", sc.size() == 2 and sc.has(["good", ""]) and sc.has(["bad", "charcoal"]), str(sc))
	await _shot("small130_smelt_rows")
	m.sheet.close()
	_give(w, pc, "charcoal", 4)
	m._open_craft()
	await _frames(6)
	_open_folds()
	await _frames(6)
	iron = _row("Smelt iron")
	ic = _chips(iron) if iron != null else []
	check("inputs_green_and_red", "with all at hand, Smelt iron still shows what it takes, all green", ic.size() == 2 and ic.all(func(c): return c[0] == "good"), str(ic))
	m.sheet.close()
	for sst in forge.storage:
		w.ledger_change(String(sst.item), -int(sst.qty))
	w.structures.erase(forge)
	w.index_structures(defs)
	pc.pos = start
	var nc: Dictionary = m.need_chip("charcoal", 3, 1)
	var hc: Dictionary = m.need_chip("charcoal", 3, 3)
	check("inputs_green_and_red", "the one helper: red and marked missing when short, green when had", String(nc.tone) == "bad" and String(nc.get("missing", "")) == "charcoal" and String(hc.tone) == "good" and not hc.has("missing"), "%s / %s" % [nc, hc])
	var kept_pos: Vector2i = pc.pos
	pc.pos = _spot(w, start, func(p): return Commands.store_near(w, defs, p) == null)
	var mats: Array = m._material_chips({"charcoal": 3, "iron": 5})   # (4 charcoal and 2 iron carried)
	pc.pos = kept_pos
	check("inputs_green_and_red", "Build's chips are the helper's: what you have green, what you lack red", mats.size() == 2 and mats.any(func(c): return String(c.tone) == "good") and mats.any(func(c): return String(c.tone) == "bad" and String(c.get("missing", "")) == "iron"), str(mats))
	m.row_memo = true

	# --- the_load_let_go_is_named ---
	_clear_pack(w, pc)
	_give(w, pc, "sumpter_pack", 1)
	_give(w, pc, "stone", 6)
	m._announce_events()
	var went: int = Carts.drop_for_fight(w, defs, pc)
	m._announce_events()
	await _frames(2)
	var said: Array = m.hud.toasts_up().filter(func(t): return String(t).contains("to fight"))
	check("the_load_let_go_is_named", "the sumpter pack went down on a pile", went > 0 and Inventory.count(pc.inventory, "sumpter_pack") == 0, "%d went" % went)
	check("the_load_let_go_is_named", "the toast names the sumpter pack, not the handcart", said.size() == 1 and String(said[0]).contains("sumpter pack") and not String(said[0]).contains("handcart"), str(m.hud.toasts_up()))
	await _shot("small130_load_let_go")
	for s in w.structures.duplicate():   # (the pile taken away again)
		if Commands.is_loose(defs, s) and Vector2i(s.pos[0], s.pos[1]) == pc.pos:
			for st in s.storage:
				w.ledger_change(String(st.item), -int(st.qty))
			s.storage.clear()
	pc.ai.erase(Carts.DROPPED)
	_clear_pack(w, pc)

	# --- no_draught_under_cant ---
	_give(w, pc, "healing_draught", 2)
	var bare := _spot(w, start, func(p):
		pc.pos = p
		return not m._here_any())
	check("no_draught_under_cant", "open ground where Here has nothing, a healing draught in the pack", bare.x >= 0 and Inventory.count(pc.inventory, "healing_draught") == 2, "")
	if bare.x >= 0:
		pc.pos = bare
		m._do_last = ""
		m.hud.do_pressed.emit()
		await _frames(6)
		var greyed: Array = m.sheet.tab_buttons().filter(func(b): return b.has_meta("tab_greyed")).map(func(b): return String(b.get_meta("tab")))
		check("no_draught_under_cant", "Do opens on Craft, Here greyed", m.sheet._title.text == "What to make" and greyed.has("here"), "%s / %s" % [m.sheet._title.text, greyed])
		check("no_draught_under_cant", "nothing about the draught on the sheet", not _texts().contains("healing draught"), _texts().left(600))
		var drawn: int = m.sheet.probe(func(): m._here_rows(m._open_do))
		check("no_draught_under_cant", "Here's rows, drawn and thrown away: none", drawn == 0, "%d" % drawn)
		await _shot("small130_no_draught")
		m.sheet.close()
	_clear_pack(w, pc)
	pc.pos = start

	# --- the_store_tab_reads_storage, quality_glows_in_a_chest (a store's list) ---
	var hut = _hut(w, pc)
	check("the_store_tab_reads_storage", "the household has a hut", hut != null, "")
	if hut != null:
		pc.pos = Places.beside(w, defs, hut, pc.pos)
		Inventory.add(hut.storage, "wool_cloak", 1, 0.0, 2)
		w.ledger_change("wool_cloak", 1)
		m._pack_tab = "store"
		m._open_pack()
		await _frames(6)
		var words: Array = m.sheet.tab_buttons().map(func(b): return String(b.text))
		var store_tab: Array = words.filter(func(t): return t == "Storage")
		var name: String = String(defs.get_def("structures", hut.type).label)
		check("the_store_tab_reads_storage", "the tab for the hut reads Storage, not its name", store_tab.size() == 1 and not words.any(func(t): return t.begins_with(name + " (")), str(words))
		check("the_store_tab_reads_storage", "where the place's things are kept is Village (with more than one store)", m._kept_place(hut) == "" or words.has("Village"), str(words))
		check("the_store_tab_reads_storage", "the sheet's title still names the building", m.sheet._title.text.to_lower().contains(name.to_lower()), m.sheet._title.text)
		check("quality_glows_in_a_chest", "a fine cloak in the hut's store glows as fine", _thumb("wool_cloak", 2) != null, _texts().left(600))
		await _shot("small130_store_tab")
		m.sheet.close()
		Inventory.take(hut.storage, "wool_cloak", 1)
		w.ledger_change("wool_cloak", -1)

	# --- quality_glows_in_a_chest: in a chest, and in what could go in ---
	if hut != null:
		var at: Vector2i = Chest.spot_in(w, defs, hut, null)
		var c: Dictionary = w.add_structure(defs, Chest.kind(defs), at)
		c["owner"] = int(pc.id)
		Inventory.add(c.storage, "hide_cloak", 1, 0.0, 2)
		w.ledger_change("hide_cloak", 1)
		_give(w, pc, "wool_cloak", 1, 1)
		pc.pos = at
		m._pack_tab = "chest"
		m._open_pack()
		await _frames(6)
		check("quality_glows_in_a_chest", "the fine hide cloak in the chest glows as fine", _thumb("hide_cloak", 2) != null, _texts().left(600))
		_open_folds()   # (the good cloak is the warmest carried, so it is worn: in the Equipped fold)
		await _frames(6)
		check("quality_glows_in_a_chest", "the good wool cloak in Put in from your pack glows as good", _thumb("wool_cloak", 1) != null, _texts().left(900))
		await _shot("small130_chest_glow")
		m.sheet.close()
		w.structures.erase(c)
		w.ledger_change("hide_cloak", -1)
		w.index_structures(defs)
	_clear_pack(w, pc)
	pc.pos = start

	# --- worn_gear_says_so ---
	_give(w, pc, "axe", 1)
	Tools.equip(defs, pc, "axe")
	Tools.wear(w, defs, pc, "axe", roundi(Tools.life(defs, "axe") * 0.6))
	var st: Dictionary = Tools.in_use(pc.inventory, "axe")
	m._pack_tab = "pack"
	m._open_pack()
	await _frames(4)
	m._item_card("axe", int(st.get("q", 0)), Inventory.en_of(st))
	await _frames(4)
	var card := _texts()
	check("worn_gear_says_so", "equipped: the axe's card says how worn it is", String(pc.ai.get(Tools.SLOT, "")) == "axe" and card.contains("Well worn: about") and card.contains("uses left"), card.left(900))
	await _shot("small130_worn_axe")
	m.sheet.close()
	pc.ai.erase(Tools.SLOT)
	m._open_pack()
	await _frames(4)
	m._item_card("axe", int(st.get("q", 0)), Inventory.en_of(st))
	await _frames(4)
	card = _texts()
	check("worn_gear_says_so", "carried, not equipped: the same", card.contains("Well worn: about"), card.left(900))
	var line: String = Tools.wear_words(defs, "axe", st)
	check("worn_gear_says_so", "in words: nothing in brackets, no 'of N'", not line.contains("(") and not line.contains(" of "), line)
	m.sheet.close()
	_clear_pack(w, pc)

	# --- settings_shows_the_version ---
	m._open_menu()
	await _frames(6)
	var mp = m.menu
	mp.settings_button.pressed.emit()
	await _frames(6)
	var kind := String(ProjectSettings.get_setting(MenuPanel.BUILD_KIND_SETTING, ""))   # ("Public Release" in the public source)
	var want := "%s %s" % [String(ProjectSettings.get_setting("application/config/version", "")), kind]
	var vl: Label = mp.version_label
	check("settings_shows_the_version", "the Settings page says the version and which kind of build it is", kind in ["Playtesting", "Public Release"] and vl != null and vl.is_visible_in_tree() and String(vl.text) == want and MenuPanel.build_words() == want, "%s / %s" % [vl.text if vl != null else "none", want])
	await _shot("small130_settings")
	mp.closed.emit()
	await _frames(2)

	# --- rubble_shows_in_snow ---
	var under: Array = TileArt.TERRAIN["rubble"].v[0].filter(func(l): return not l is String)
	var snow_grass := _lum(TileArt.seasonal(TileArt._terrain_image({"v": [under]}, 0, 0), "winter"), [])
	var rubble := TileArt._terrain_image(TileArt.TERRAIN["rubble"], 0, 0)
	var stones := _marked(rubble)
	var now := _lum(TileArt.seasonal(rubble, "winter"), stones)
	var before := _lum(TileArt.seasonal(_unmarked(rubble), "winter"), stones)
	print("   snow on grass %.2f; the stones in winter %.2f (before 1.3: %.2f)" % [snow_grass, now, before])
	check("rubble_shows_in_snow", "rubble's stones stay dark against the snow", not stones.is_empty() and snow_grass - now > 0.3, "%.2f against %.2f" % [now, snow_grass])
	check("rubble_shows_in_snow", "(and they didn't before)", snow_grass - before < snow_grass - now - 0.15, "before %.2f, now %.2f" % [before, now])
	var pit := TileArt._terrain_image(TileArt.TERRAIN["spoil"], 0, 15)   # (a lone tile: rim, wall, and floor)
	var pit_now := _lum(TileArt.seasonal(pit, "winter"), [])
	var pit_before := _lum(TileArt.seasonal(_unmarked(pit), "winter"), [])
	print("   a pit in winter %.2f (before 1.3: %.2f)" % [pit_now, pit_before])
	check("rubble_shows_in_snow", "a dug pit stays dark against the snow", snow_grass - pit_now > 0.3, "%.2f against %.2f" % [pit_now, snow_grass])
	var summer := TileArt.seasonal(rubble, "summer")
	check("rubble_shows_in_snow", "in summer, nothing changes but the 1/255 alpha mark", summer.get_pixelv(Vector2i(_first(stones))).is_equal_approx(rubble.get_pixelv(Vector2i(_first(stones)))) if not stones.is_empty() else false, "")
	var opaque := true
	var wi := TileArt.seasonal(rubble, "winter")
	for p in stones:
		if wi.get_pixelv(p).a8 != 255:
			opaque = false
	check("rubble_shows_in_snow", "in winter the marked pixels are opaque again", opaque, "")

	pc.inventory.assign(kept_inv)
	var names := scen.keys()
	names.sort()
	for k in names:
		print("small130::%s %s" % [k, "ok" if int(scen[k]) == 0 else "FAILED %d" % int(scen[k])])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The pixels drawn as worked stone (TileArt.WORKED_A).
func _marked(img: Image) -> Array:
	var out := []
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a8 == TileArt.WORKED_A:
				out.append(Vector2i(x, y))
	return out


func _first(a: Array) -> Vector2i:
	return a[0]


## `img` as it was drawn before 1.3: every marked pixel plain opaque.
func _unmarked(img: Image) -> Image:
	var out: Image = img.duplicate()
	for p in _marked(img):
		var c: Color = out.get_pixelv(p)
		c.a = 1.0
		out.set_pixelv(p, c)
	return out


## The mean luminance of `img` (of `at`'s pixels only, when given).
func _lum(img: Image, at: Array) -> float:
	var sum := 0.0
	var k := 0
	if at.is_empty():
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.0:
					sum += c.get_luminance()
					k += 1
	else:
		for p in at:
			sum += img.get_pixelv(p).get_luminance()
			k += 1
	return sum / maxf(1.0, float(k))
