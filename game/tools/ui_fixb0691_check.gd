extends SceneTree
## 0.69.1 (branch fixb0691) on the real screen:
##  - a berry bush grubbed out is drawn as grass at once (the worked-out tile was never repainted:
##    its event names nobody, and the screen only looked at the player's own)
##  - a knife's Equip asks: the tool slot (the weapon in hand stays) or in hand
##  - a body's sheet offers Bury where they lie beside raising a grave
##  - spell scrolls: Do reads one, the Write sheet lists the spells you know with their chance,
##    the Pack shows "Scroll: <spell>"
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_fixb0691_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_fixb0691.py runs it.

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Cal := preload("res://sim/systems/calligraphy.gd")
const Graves := preload("res://sim/systems/graves.gd")
const MapView := preload("res://view/map_view.gd")
const TileArt := preload("res://view/tile_art.gd")
const Work := preload("res://sim/systems/work.gd")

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
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	if shots == "":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _give(w, e, item: String, k: int, plan := "") -> void:
	Inventory.add(e.inventory, item, k, 0.0, 0, Inventory.NO_EN, plan)
	w.ledger_change(item, k)


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


## The sheet's button whose own words, or a label in it, begin with `text`.
func _button(text: String) -> Button:
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd.is_queued_for_deletion() or (nd is CanvasItem and not nd.visible):
			continue
		if nd is Button:
			if String(nd.text).begins_with(text):
				return nd
			for l in nd.find_children("*", "Label", true, false):
				if String(l.text).begins_with(text):
					return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	if is_instance_valid(m.title):
		m.title.queue_free()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
	m._season_due = ""
	m.season_card.visible = false
	await _frames(3)
	await _grub(w, defs, pc)
	await _knife(w, defs, pc)
	await _bury(w, defs, pc)
	await _scrolls(w, defs, pc)
	m.sheet.close()
	_finish()


# --- 10. a grubbed bush drawn as grass ----------------------------------------------------------

func _grub(w, defs, pc) -> void:
	var at := Vector2i(-1, -1)
	for r in range(1, 90):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if at.x >= 0 or (absi(dx) != r and absi(dy) != r):
					continue
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				if w.map.has_tag(p, "berries") and w.map.walkable(p) and w.structure_at(p) == null:
					at = p
		if at.x >= 0:
			break
	check("a berry thicket near home", at.x >= 0)
	if at.x < 0:
		return
	pc.pos = at
	Tiers.update(w, defs)
	m.map_view.centre()
	for i in 30:   # (the chunks about the new spot painted)
		await process_frame
	var c: Dictionary = Work.check(w, defs, pc, "grub_bushes")
	var src: Vector2i = c.source if c.source != null else at
	var lay = m.map_view._chunks.get(Vector2i(src.x / MapView.CHUNK, src.y / MapView.CHUNK))
	check("the bush's tile is painted", lay != null)
	if lay == null:
		return
	var grass: int = w.map.terrain_ids.find("grass")
	var was: int = lay.get_cell_atlas_coords(src).y
	await _shot("01_bush_before")
	check("grubbing begins", m._command({"type": "work", "process": "grub_bushes", "repeat": false}))
	m._command({"type": "wait", "hours": 3})
	await _frames(6)
	var now: int = lay.get_cell_atlas_coords(src).y
	check("the ground is grass in the world", w.map.terrain_at(src) == "grass", w.map.terrain_at(src))
	# 0.91.1: ground grubbed out of a wood (berries too) is drawn as the wood's floor, not plain grass
	var cc: int = TileArt.cleared_coord(m.map_view._paint_plan, defs, src) if m.map_view._is_cleared(src) else -1
	var floor_row: int = (cc >> 16) if cc >= 0 else -1
	check("...and on the screen at once (was terrain %d, now %d; grass %d, the wood's floor %d)" % [was, now, grass, floor_row], (now == grass or now == floor_row) and now != was)
	await _shot("02_bush_grubbed")


# --- 4. the knife's Equip ------------------------------------------------------------------------------

func _knife(w, defs, pc) -> void:
	for st in pc.inventory.duplicate():
		if defs.get_def("items", String(st.item)).has("weapon"):
			var got := Inventory.take(pc.inventory, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(got.qty))
	_give(w, pc, "knife", 1)
	_give(w, pc, "club", 1)
	m._command({"type": "wield", "item": "club", "q": 0})
	m._command({"type": "equip_tool", "item": ""})
	m._open_pack()
	await _frames(4)
	var equip: Button = null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text) == "Equip":
			equip = b
	check("the Pack has Equip for the knife", equip != null)
	m._open_equip_choice("knife", 0)
	await _frames(4)
	var t := _sheet_text()
	check("Equip asks: the tool slot or in hand", _button("As a tool") != null and _button("As a weapon") != null, t.substr(0, 400))
	check("...saying the club stays in hand", t.contains("club stays in hand"), t.substr(0, 400))
	await _shot("03_knife_equip")
	var tool_b := _button("As a tool")
	if tool_b != null:
		tool_b.pressed.emit()
		await _frames(4)
	check("the knife is the tool", Tools.held(defs, pc) == "knife", Tools.held(defs, pc))
	check("...and the club still in hand", String(Arms.hand(defs, pc, "melee").get("item", "")) == "club", str(Arms.hand(defs, pc, "melee")))
	await _shot("04_pack_after")
	m.sheet.close()


# --- 15. bury where they lie -----------------------------------------------------------------------------

func _bury(w, defs, pc) -> void:
	var e = null
	for o in Places.members(w, Places.home_id(w, pc)):
		if o.id != w.pc and o.alive and o.kind == "person":
			e = o
			break
	check("someone of the household", e != null)
	if e == null:
		return
	var q: Vector2i = pc.pos
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.map.walkable(pc.pos + d) and w.structure_at(pc.pos + d) == null:
			q = pc.pos + d
			break
	e.pos = q
	Needs.die(w, defs, e, "wounds")
	await _frames(3)
	m._open_talk(e)
	await _frames(4)
	var t := _sheet_text()
	check("the body's sheet: raise a grave, or bury where they lie", t.contains("Raise a") and t.contains("Bury where they lie"), t.substr(0, 800))
	m.sheet._scroll.scroll_vertical = 100000
	await _shot("05_bury_rows")
	var b := _button("Bury where they lie")
	if b != null:
		b.pressed.emit()
		await _frames(4)
	check("digging begins", pc.action != null and String(pc.action.get("process", "")) == Graves.PLAIN_PROCESS, str(pc.action))
	m._command({"type": "wait", "hours": 2})
	await _frames(6)
	check("the body is gone, no marker", e.pos == null and int(e.ai.get(Graves.UNMARKED, 0)) == 1)
	m.sheet.close()


# --- 12. spell scrolls on the screen ------------------------------------------------------------------------

func _scrolls(w, defs, pc) -> void:
	var known := ""
	var other := ""
	for sp in defs.ids("spells"):
		var d: Dictionary = defs.get_def("spells", sp)
		if not Cal.scroll_spell(defs, sp) or not d.get("requires_spells", []).is_empty() or int(d.get("min_magic", 0)) > 0:
			continue
		if known == "":
			known = String(sp)
		elif other == "":
			other = String(sp)
	check("two plain spells", known != "" and other != "")
	pc.skills["magic"] = 40.0
	pc.skills["calligraphy"] = 40.0
	pc.spells = [known]
	_give(w, pc, "paper", 2)
	_give(w, pc, "ink", 2)
	_give(w, pc, Cal.SCROLL, 1, "spell:" + other)
	m._open_magic()   # (0.91.1: a spell's scroll is read from Cast, where spells are)
	await _frames(4)
	var t := _sheet_text()
	var other_w := Cal.thing_words(defs, "spell:" + other)
	check("Cast: read the scroll", t.contains("Read: " + other_w), t.substr(0, 800))
	m._open_craft()   # (0.83.3: the plans are Craft's)
	await _frames(4)
	t = _sheet_text()
	check("Do: Write a plan (a spell you know is writable)", t.contains("Write a plan"), t.substr(0, 800))
	m.sheet._scroll.scroll_vertical = 100000
	await _shot("06_do_scroll")
	m._open_write(func(): m.sheet.close())
	await _frames(4)
	t = _sheet_text()
	check("the Write sheet: spell scrolls with the chance", t.to_lower().contains("spell scrolls") and t.to_lower().contains(Cal.thing_words(defs, "spell:" + known)) and t.contains("%"), t.substr(0, 800))
	await _shot("07_write_scrolls")
	m._open_pack()
	await _frames(4)
	t = _sheet_text()
	check("the Pack: Scroll: <spell>", t.contains(Cal.label(defs, "spell:" + other) + " ×1"), t.substr(0, 900))
	await _shot("08_pack_scroll")
	m._plan_card("spell:" + other)
	await _frames(4)
	t = _sheet_text()
	check("a scroll's card: its price and that reading uses it up", t.contains("uses it up") and t.contains("price"), t.substr(0, 600))
	await _shot("09_scroll_card")
	check("reading it from Do", m._command({"type": "read", "item": Cal.SCROLL, "plan": "spell:" + other}) and pc.spells.has(other))
