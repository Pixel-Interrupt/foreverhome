extends SceneTree
## 0.91.1 on the real screen (the designer's playtest notes on 0.91, the screen half), on the
## designer's world when it is to hand (build/logs/phone/pull-1 above the checkout, or
## `--pulls <dir>` holding it: Yara, day 588), else on a fresh one:
##  1. feeding a fire from Do redraws the sheet in place: never hidden for a frame, the button under
##     the thumb, the scroll kept, tap after tap ("the sheet flickers up and down");
##  2. grubbed-out ground is drawn as the wood's floor (TileArt.CLEARED), not plain grass, and stays
##     so when the terrain is planned again;
##  3. Follow the trail lights the trail's first tile on your turn, and only then;
##  4. a spell's scroll is read from Cast (Do → Magic), not Craft;
##  5. the Pack tab says how many days of food you carry, for you;
##  6. walking reveals what the main map shows at its widest (a box), not a disc of 12;
##  7. the minimap paints paths and what is built since the map was made;
##  8. treating a cough through the screen (Talk → Treat; on the designer's world, Hamon), Treat on
##     Who needs you, and a lasting injury no longer turns a treated cough into "Nothing can be done";
##  9. a lasting injury leaves the top bar's chip on Mood (and a tap on it opens Mood).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_screen0911_check.gd -- --world-dir DIR --no-new-world [--pulls DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Commands := preload("res://sim/core/commands.gd")
const Work := preload("res://sim/systems/work.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")
const Magic := preload("res://sim/systems/magic.gd")
const TileArt := preload("res://view/tile_art.gd")
const Minigames := preload("res://view/minigames.gd")
const Minimap := preload("res://view/minimap.gd")
const Clock := preload("res://sim/core/clock.gd")

const PULL := "pull-1"

var m
var n := 0
var failed := 0
var started := false
var on_pull := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := ""
	var i := args.find("--world-dir")
	if i >= 0 and i + 1 < args.size():
		dir = String(args[i + 1])
	var pulls := ""
	i = args.find("--pulls")
	if i >= 0 and i + 1 < args.size():
		pulls = String(args[i + 1])
	if dir != "":
		on_pull = _copy_pull(pulls, dir)
	print("world: %s" % ("the designer's (%s)" % PULL if on_pull else "a fresh one"))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


## The designer's world copied into the world folder (nothing is written beside their files).
func _copy_pull(pulls: String, to: String) -> bool:
	var dirs := []
	if pulls != "":
		dirs.append(pulls.path_join(PULL))
	var here := ProjectSettings.globalize_path("res://").path_join("..")
	for up in ["", "..", "../..", "../../..", "../../../.."]:
		dirs.append(here.path_join(up).path_join("build/logs/phone").path_join(PULL))
	for d in dirs:
		if not FileAccess.file_exists(String(d).path_join("world.json")):
			continue
		DirAccess.make_dir_recursive_absolute(to.path_join("maps"))
		for f in ["world.json", "atlas.json"]:
			if FileAccess.file_exists(String(d).path_join(f)):
				DirAccess.copy_absolute(String(d).path_join(f), to.path_join(f))
		var md := DirAccess.open(String(d).path_join("maps"))
		if md != null:
			for f in md.get_files():
				DirAccess.copy_absolute(String(d).path_join("maps").path_join(f), to.path_join("maps").path_join(f))
		return true
	return false


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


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
	for j in k:
		await process_frame


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b) and b.is_visible_in_tree())


func _button(prefix: String):
	for b in _buttons():
		if String(b.text).begins_with(prefix):
			return b
	return null


## Every button on the sheet, hidden in a fold or not ("" text skipped).
func _all_button_texts() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b)).map(func(b): return String(b.text))


func _sheet_text() -> String:
	var out := PackedStringArray()
	for c in m.sheet._rows.find_children("*", "", true, false):
		if _going(c):
			continue
		if c is Label or c is Button:
			out.append(c.text)
	return "\n".join(out)


func _press(b) -> void:
	b.button_down.emit()
	b.pressed.emit()
	b.button_up.emit()


func _open_folds() -> void:
	for b in _buttons():
		if b.has_meta("fold") and not bool(b.get_meta("fold_open", false)):
			b.pressed.emit()
			await _frames(1)
	await _frames(6)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(10)
	if m.sheet.visible:
		m.sheet.close()
	if m.season_card.visible:
		m.season_card.hide()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for k in defs.ids("needs"):
		pc.needs[k] = 100.0
	await _mood_chip(w, defs, pc)   # (first: the player as the world left them)
	await _treat(w, defs, pc)
	await _late(w, defs, pc)
	await _fire(w, defs, pc)
	await _cleared(w, defs, pc)
	_trail()
	await _scrolls(w, defs, pc)
	await _pack_food(w, defs, pc)
	_explore(w, defs, pc)
	await _minimap(w, defs, pc)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- 9: a lasting injury leaves the chip on Mood ------------------------------------------------------

func _mood_chip(w, defs, pc) -> void:
	if on_pull:
		var lasting: bool = pc.injuries.any(func(inj): return String(inj.id) == "limp" and bool(inj.get("treated", false)))
		check("the designer's Yara carries a treated, lasting limp", lasting, str(pc.injuries))
	else:
		pc.injuries = [{"id": "limp", "since": maxi(0, w.time - 40 * 3600), "treated": true}]
	pc.hp = pc.hp_max
	pc.attributes["strength"] = m.STR_MAX
	pc.conditions = []
	m._refresh_hud()
	await _frames(4)
	var chip: String = m.hud._chips["_body"].name.text
	check("a lasting limp alone: the top bar's chip is Mood", chip == "Mood", "the chip reads '%s'" % chip)
	m._open_need("_body")
	await _frames(4)
	check("...and a tap on it opens Mood, not Health", m.sheet.visible and not String(m.sheet._title.text).begins_with("Health"), m.sheet._title.text)
	m.sheet.close()
	var was_hp: int = pc.hp
	pc.hp = maxi(1, pc.hp_max - 3)
	m._refresh_hud()
	await _frames(2)
	check("hurt (the guard down), the chip is HP again", String(m.hud._chips["_body"].name.text).begins_with("HP"), m.hud._chips["_body"].name.text)
	pc.hp = was_hp
	m._refresh_hud()
	await _frames(2)


# --- 8b: too late to treat (playtest, 0.91.0: asked to help Hamon, then no Treat button) ------------------------

func _late(w, defs, pc) -> void:
	var who = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id and e.tier == 1 and e.pos != null and not e.hostile and Places_home(w, e) != "":
			who = e
			break
	if who == null:
		check("someone to fall ill", false, "nobody in the bubble")
		return
	_beside(w, defs, pc, who)
	who.conditions = []
	who.injuries = []
	Disease.fall_ill(w, defs, who, "cough")
	var mult: float = maxf(Disease.treat_mult(w, defs, who), Disease.treat_mult(w, defs, pc))
	var days: float = float(defs.get_def("diseases", "cough").treat_within_days)
	who.conditions[0]["since"] = w.time - int(days * 1.1 * mult * Clock.DAY)   # past the plain window, inside a dose's
	for item in ["berry_cordial", "egg_posset", "fever_draught"]:
		Inventory.take(pc.inventory, item, 99)
	m._open_talk(who, "about")   # (1.3, talk_sheet_redo: Treat is under What they need, on the About tab)
	await _frames(6)
	await _open_folds()
	var b = _button("Treat %s" % who.name)
	check("too late: Talk still shows Treat %s, greyed" % who.name, b != null and b.disabled, _sheet_text().left(600))
	check("...saying it's too late and what still helps", _sheet_text().contains("Too late to treat"), _sheet_text().left(600))
	m.sheet.close()
	Inventory.add(pc.inventory, "berry_cordial", 1)
	check("a cordial in the pack: in time again (Disease.treatable_by)", not Disease.treatable_by(w, defs, pc, who).is_empty(), str(who.conditions))
	m._open_talk(who, "about")   # (1.3, talk_sheet_redo: Treat is under What they need, on the About tab)
	await _frames(6)
	await _open_folds()
	b = _button("Treat %s" % who.name)
	check("...and Treat %s can be done" % who.name, b != null and not b.disabled, _sheet_text().left(600))
	if b != null:
		_press(b)
		await _frames(6)
	check("...pressing it treats the cough, the cordial used", who.conditions.all(func(c): return bool(c.get("treated", false))) and Inventory.count(pc.inventory, "berry_cordial") == 0, str(who.conditions))
	m.sheet.close()


# --- 8: treating a cough ----------------------------------------------------------------------------

func _person_named(w, prefix: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and String(e.name).begins_with(prefix):
			return e
	return null


func _beside(w, defs, pc, who) -> void:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.map.walkable(who.pos + d):
			pc.pos = who.pos + d
			break
	Tiers.update(w, defs)


func _treat(w, defs, pc) -> void:
	pc.skills["medicine"] = maxf(float(pc.skills.get("medicine", 0.0)), 9.55)
	var hamon = _person_named(w, "Hamon") if on_pull else null
	if on_pull:
		check("the designer's Hamon has a stage-0 cough", hamon != null and hamon.conditions.any(func(c): return String(c.id) == "cough" and not bool(c.get("treated", false))),
				str(hamon.conditions) if hamon != null else "no Hamon")
	var who = hamon
	if who == null:   # a fresh world: someone else, coughing
		for id in w.entity_ids():
			var e = w.entities[id]
			if e.kind == "person" and e.alive and e.id != pc.id and e.pos != null and Places_home(w, e) != "":
				who = e
				break
		Disease.fall_ill(w, defs, who, "cough")
	_beside(w, defs, pc, who)
	await _frames(4)
	m._open_talk(who, "about")   # (1.3, talk_sheet_redo: Treat is under What they need, on the About tab)
	await _frames(6)
	await _open_folds()
	var b = _button("Treat %s" % who.name)
	check("Talk → Treat %s, beside them, can be done" % who.name, b != null and not b.disabled, _sheet_text().left(600))
	if b != null:
		_press(b)
		await _frames(6)
	check("...and pressing it treats the cough", who.conditions.all(func(c): return bool(c.get("treated", false))), str(who.conditions))
	m.sheet.close()
	# Who needs you: Treat on the coughing one's row
	var other = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id and e.id != who.id and e.tier == 1 and e.pos != null and e.conditions.is_empty() \
				and (e.pos - pc.pos).length() < 12 and not e.hostile:
			other = e
			break
	check("someone else in sight to fall ill", other != null, "")
	if other != null:
		other.conditions = []
		Disease.fall_ill(w, defs, other, "cough")
		_beside(w, defs, pc, other)
		await _frames(4)
		m._open_need_you()
		await _frames(8)
		var tb = _button("Treat %s" % other.name)
		check("Who needs you: a Treat row for %s, beside them" % other.name, tb != null and not tb.disabled, _sheet_text().left(800))
		if tb != null:
			_press(tb)
			await _frames(6)
		check("...and it treats them", other.conditions.all(func(c): return bool(c.get("treated", false))), str(other.conditions))
		# further off: held back in the sheet's red fold, never greyed in the open
		Disease.fall_ill(w, defs, other, "flux")
		var far: Vector2i = other.pos + Vector2i(5, 0)
		pc.pos = far if w.map.walkable(far) else other.pos + Vector2i(0, 5)
		Tiers.update(w, defs)
		m._open_need_you()
		await _frames(8)
		var open_b = _button("Treat %s" % other.name)
		check("...further off it isn't a greyed row in the open", open_b == null or not open_b.disabled, "")
		check("...but is on the sheet (the Can't do now fold)", _all_button_texts().any(func(t): return t.begins_with("Treat %s" % other.name)) or _sheet_text().contains("Treat %s" % other.name),
				str(_all_button_texts()))
		m.sheet.close()
		other.conditions = []
	# a lasting injury and a cough: the cough is treated, and said to be
	var keep_inj: Array = pc.injuries.duplicate(true)
	pc.injuries = [{"id": "limp", "since": maxi(0, w.time - 40 * 3600), "treated": true}]
	pc.conditions = []
	Disease.fall_ill(w, defs, pc, "cough")
	var err: String = Commands.apply(w, defs, {"type": "treat", "target": pc.id})
	check("treating yourself with a lasting limp: the cough is treated, no \"Nothing can be done\"", err == "" and pc.conditions.all(func(c): return bool(c.get("treated", false))), "'%s' %s" % [err, str(pc.conditions)])
	pc.conditions = []
	pc.injuries = keep_inj
	m._refresh_hud()


func Places_home(w, e) -> String:
	return String(load("res://sim/systems/places.gd").home_id(w, e))


# --- 1: feeding the fire ----------------------------------------------------------------------------

func _fire(w, defs, pc) -> void:
	var fire = null
	var best := 1 << 30
	for st in w.structures:
		var d: Dictionary = defs.get_def("structures", String(st.type))
		if d.has("burns") and not bool(d.burns.get("magic", false)) and String(d.burns.get("fuel", "")) == "" and not d.has("raft"):
			var dd: int = absi(int(st.pos[0]) - pc.pos.x) + absi(int(st.pos[1]) - pc.pos.y)
			if String(st.type) in ["forge", "campfire", "hut"] and dd < best:
				best = dd
				fire = st
	check("a fire to feed", fire != null, "")
	if fire == null:
		return
	var fd: Dictionary = defs.get_def("structures", String(fire.type))
	var spot := Vector2i(int(fire.pos[0]) + int(fd.footprint[0]), int(fire.pos[1]))
	for d in [Vector2i(int(fd.footprint[0]), 0), Vector2i(-1, 0), Vector2i(0, int(fd.footprint[1])), Vector2i(0, -1)]:
		var q: Vector2i = Vector2i(int(fire.pos[0]), int(fire.pos[1])) + d
		if w.map.walkable(q) and w.structure_at(q) == null:
			spot = q
			break
	pc.pos = spot
	pc.action = null
	Tiers.update(w, defs)
	Inventory.add(pc.inventory, "firewood", 12)
	m._open_do()
	await _frames(12)
	var b = _button("Add firewood")
	check("Do → %s: an Add firewood row" % String(fd.label), b != null, _sheet_text().left(500))
	if b == null:
		m.sheet.close()
		return
	# the row brought to the sheet's middle, scrolled as far as the list allows (the forge's rows sat
	# well down the designer's Do), so a sheet opened afresh at the top would show
	var sc = m.sheet._scroll
	sc.scroll_vertical += int(b.get_global_rect().get_center().y - sc.get_global_rect().get_center().y)
	await _frames(4)
	print("  (Do scrolled to %d of %d)" % [sc.scroll_vertical, int(sc.get_v_scroll_bar().max_value - sc.get_v_scroll_bar().page)])
	for k in 3:
		b = _button("Add firewood")
		if b == null:
			check("tap %d: the row is still there" % (k + 1), false, "")
			break
		var y0: float = b.get_global_rect().position.y
		var s0: int = m.sheet._scroll.scroll_vertical
		var fuel0 := float(fire.get("fuel", 0.0))
		_press(b)
		var hidden := 0 if m.sheet.visible else 1   # (0.88's reopening hid it there and then, for a frame)
		var moved := 0.0
		var jumped := 0
		for f in 12:
			await process_frame
			if not m.sheet.visible:
				hidden += 1
			jumped = maxi(jumped, absi(m.sheet._scroll.scroll_vertical - s0))
			var bb = _button("Add firewood")
			if bb != null and f >= 1:
				moved = maxf(moved, absf(bb.get_global_rect().position.y - y0))
		check("tap %d: the sheet is never hidden while it redraws" % (k + 1), hidden == 0, "hidden %d frames of 12" % hidden)
		var b2 = _button("Add firewood")
		check("tap %d: the row stays under the thumb" % (k + 1), b2 != null and absf(b2.get_global_rect().position.y - y0) <= 2.0 and moved <= 2.0,
				"%.0f -> %.0f (moved up to %.0f)" % [y0, b2.get_global_rect().position.y if b2 != null else -1.0, moved])
		check("tap %d: the scroll is kept, frame by frame" % (k + 1), absi(m.sheet._scroll.scroll_vertical - s0) <= 2 and jumped <= 2,
				"%d -> %d (off by up to %d on the way)" % [s0, m.sheet._scroll.scroll_vertical, jumped])
		check("tap %d: a log went on" % (k + 1), float(fire.get("fuel", 0.0)) > fuel0, "%s -> %s" % [fuel0, fire.get("fuel", 0.0)])
		await _frames(30)   # (past the anchor's window: the next tap is a fresh one, as a thumb's would be)
	m.sheet.close()
	await _frames(4)


# --- 2: grubbed ground ------------------------------------------------------------------------------

func _cleared(w, defs, pc) -> void:
	var mv = m.map_view
	# The nearest wood anywhere on the map (a fresh world, as CI's always is, may have none within
	# a few rings of the player; the designer's pull did).
	var p := Vector2i(-1, -1)
	var best := 1 << 30
	for y in w.map.height:
		for x in w.map.width:
			var q := Vector2i(x, y)
			var dd: int = (q - pc.pos).length_squared()
			if dd >= best or dd < 4:
				continue
			if w.map.has_tag(q, "forest") and w.structure_at(q) == null and not TileArt.has_banks(defs, w.map.terrain_at(q)):
				p = q
				best = dd
	check("woods near the player to grub out", p.x >= 0, "")
	if p.x < 0:
		return
	Work.work_out(w, defs, p, "grass")
	mv.repaint_tile(p)   # (what the screen does on the `worked_out` event)
	await _frames(2)
	var want: int = TileArt.cleared_coord(mv._paint_plan, defs, p)
	var at: int = mv._paint_plan.coords[p.y * w.map.width + p.x]
	var plain: int = (TileArt.variant(p.x, p.y) & (TileArt.VARIANTS - 1)) | (w.map.cells[p.y * w.map.width + p.x] << 16)
	check("the atlas holds the wood's floor without its trees (two looks)", want >= 0 and mv._paint_plan.tile_set.get_meta("extra", []).filter(func(e): return int(e[0]) == TileArt.CLEARED_T).size() == 2, str(want))
	check("a tile grubbed out is drawn as the wood's floor, not plain grass", want >= 0 and at == want and at != plain, "at %d, the floor %d, grass %d" % [at, want, plain])
	var lay = mv._chunks.get(Vector2i(p.x / mv.CHUNK, p.y / mv.CHUNK))
	if lay != null:
		var cell: Vector2i = lay.get_cell_atlas_coords(p)
		check("...on the painted chunk too", cell == Vector2i(want & 0xffff, want >> 16), str(cell))
	mv.draw_terrain()
	await _frames(2)
	check("...and after the terrain is planned again (a load)", int(mv._paint_plan.coords[p.y * w.map.width + p.x]) == TileArt.cleared_coord(mv._paint_plan, defs, p), "")
	var img: Image = mv._tile_set.get_meta("img")
	var c := TileArt.cleared_coord(mv._paint_plan, defs, p)
	var floor_px := img.get_region(Rect2i((c & 0xffff) * TileArt.TILE, (c >> 16) * TileArt.TILE, TileArt.TILE, TileArt.TILE))
	var grass_px := img.get_region(Rect2i((plain & 0xffff) * TileArt.TILE, (plain >> 16) * TileArt.TILE, TileArt.TILE, TileArt.TILE))
	check("...its picture is the floor's, not the grass's", floor_px.get_data() != grass_px.get_data(), "")


# --- 3: the trail's first tile ----------------------------------------------------------------------

func _trail() -> void:
	var b := Minigames.Board.new()
	root.add_child(b)
	b.size = Vector2(360, 420)
	var opts: Dictionary = Minigames.GAMES["hunting"]
	b.start(String(opts.game), opts)
	check("Follow the trail: no tile lit while the tracks are shown", b.trail_start() == -1, str(b.trail_start()))
	b._showing = false
	check("...on your turn, the trail's first tile is lit", b.trail_start() == int(b._trail[0]), "%d, the trail %s" % [b.trail_start(), str(b._trail)])
	b._step(int(b._trail[0]))
	check("...and no longer once you've stepped on it", b.trail_start() == -1, str(b.trail_start()))
	b.queue_free()


# --- 4: scrolls under Cast --------------------------------------------------------------------------

func _scrolls(w, defs, pc) -> void:
	pc.skills["magic"] = maxf(float(pc.skills.get("magic", 0.0)), 30.0)
	var key := ""
	for sp in defs.ids("spells"):
		var k := "spell:" + String(sp)
		if Calligraphy.valid_key(defs, k) and not Magic.knows(pc, sp) and Calligraphy.read_refusal(defs, pc, k) == "":
			key = k
			if sp == "flame_edge":
				break
	check("a spell to carry a scroll of", key != "", "")
	if key == "":
		return
	Inventory.add(pc.inventory, Calligraphy.item_for(key), 1, 0.0, 0, {}, key)
	var words := "Read: %s" % Calligraphy.thing_words(defs, key)
	m._open_magic()
	await _frames(8)
	await _open_folds()
	var b = _button(words)
	check("Cast: \"%s\"" % words, b != null and not b.disabled, _sheet_text().left(600))
	m._open_craft()
	await _frames(8)
	await _open_folds()
	check("...and not on Craft any more", not _all_button_texts().any(func(t): return t.begins_with(words)), str(_all_button_texts()))
	m._open_magic()
	await _frames(8)
	await _open_folds()
	b = _button(words)
	if b != null:
		_press(b)
		await _frames(6)
	check("...reading it there learns the spell", Magic.knows(pc, Calligraphy.id_of(key)), "")
	m.sheet.close()


# --- 5: food days in the pack -----------------------------------------------------------------------

func _pack_food(w, defs, pc) -> void:
	m._pack_tab = "pack"
	Inventory.add(pc.inventory, "dried_meat", 20)
	m._open_pack()
	await _frames(8)
	var t := _sheet_text()
	var days: float = load("res://sim/systems/ai.gd").food_in(defs, pc.inventory) / load("res://sim/systems/raids.gd").per_day_food(defs)
	var want := "%d day%s" % [int(days), "" if int(days) == 1 else "s"]
	check("Pack: [food] %s for you" % want, t.contains(want) and t.contains("for you"), t.left(500))
	m.sheet.close()


# --- 6: the explored map is the main map's view -----------------------------------------------------

func _explore(w, defs, pc) -> void:
	var screen_view = Explore.view_reach
	Explore.view_reach = null   # 0.92.1: the screen now says what it shows at its zoom (ui_v0921_check); this is the box with no screen
	_explore_box(w, defs, pc)
	Explore.view_reach = screen_view


func _explore_box(w, defs, pc) -> void:
	var b := Explore.grid(w, defs)
	var cw := Explore.cells_w(w.map)
	var ch := Explore.cells_h(w.map)
	var at := Vector2i(-1, -1)
	for y in range(40, w.map.height - 40, 6):   # ground nobody has seen, with room about it
		for x in range(40, w.map.width - 40, 6):
			var q: Vector2i = Vector2i(x, y)
			if not w.map.walkable(q):
				continue
			var clear := true
			for d in [Vector2i(0, 0), Vector2i(0, 22), Vector2i(0, -22), Vector2i(18, 0), Vector2i(-18, 0)]:
				if Explore.seen_in(b, w.map, q + d):
					clear = false
					break
			if clear:
				at = q
				break
		if at.x >= 0:
			break
	check("unseen ground to walk onto", at.x >= 0, "")
	if at.x < 0:
		return
	pc.pos = at
	Explore.look(w, defs)
	var g := Explore.grid(w, defs)
	var vy: int = Explore.VIEW_Y - 1
	var vx: int = Explore.VIEW_X - 1
	check("seen: the main map's height at its widest, %d tiles above and below" % vy, Explore.seen_in(g, w.map, at + Vector2i(0, vy)) and Explore.seen_in(g, w.map, at - Vector2i(0, vy)), "")
	check("seen: its width, %d tiles either side" % vx, Explore.seen_in(g, w.map, at + Vector2i(vx, 0)) and Explore.seen_in(g, w.map, at - Vector2i(vx, 0)), "")
	check("seen: the view's corners (a box, as the screen is)", Explore.seen_in(g, w.map, at + Vector2i(vx, vy)) and Explore.seen_in(g, w.map, at - Vector2i(vx, vy)), "")
	check("not seen: past the view's side", not Explore.seen_in(g, w.map, at + Vector2i(Explore.VIEW_X + 3, 0)), "")
	var mv = m.map_view
	var band: Vector2 = m.hud.map_band()
	var tiles_high: float = (band.y - band.x) / (TileArt.TILE * float(mv.ZOOMS[mv.ZOOMS.size() - 1]))
	var tiles_wide: float = m.hud.get_viewport_rect().size.x / (TileArt.TILE * float(mv.ZOOMS[mv.ZOOMS.size() - 1]))
	check("the box matches this screen's map at its widest zoom (%.0f x %.0f tiles)" % [tiles_wide, tiles_high],
			absf(Explore.VIEW_X * 2.0 - tiles_wide) <= 3.0 and Explore.VIEW_Y * 2.0 >= tiles_high - 3.0, "box %d x %d" % [Explore.VIEW_X * 2, Explore.VIEW_Y * 2])


# --- 7: the minimap shows what is built -------------------------------------------------------------

func _minimap(w, defs, pc) -> void:
	var mm = m.minimap
	# a path laid since the picture was made, and a building
	var p := Vector2i(-1, -1)
	for r in range(3, 40):
		var q: Vector2i = pc.pos + Vector2i(r, 2)
		if w.map.in_bounds(q) and w.map.walkable(q) and not w.paths.has(q.y * w.map.width + q.x) and w.structure_at(q) == null and String(w.map.terrain_at(q)) != "path":
			p = q
			break
	check("open ground to lay a path on", p.x >= 0, "")
	if p.x < 0:
		return
	w.paths[p.y * w.map.width + p.x] = "earth_path"
	w.paths_rev += 1
	if not mm.visible:
		mm.toggle()
	await _frames(20)
	var img: Image = mm._tex.get_image()
	var pathc: Color = img.get_pixel(p.x, p.y)
	check("the minimap shows a path laid since it was drawn", pathc.is_equal_approx(Color(Minimap.BY_ID["path"]).linear_to_srgb().srgb_to_linear()) or _near(pathc, Minimap.BY_ID["path"]), "pixel %s" % pathc.to_html())
	var built = null
	for st in w.structures:
		var d: Dictionary = defs.get_def("structures", String(st.type))
		if int(d.get("capacity", 0)) > 0 and d.has("build"):
			built = st
			break
	if built != null:
		var bc: Color = img.get_pixel(int(built.pos[0]), int(built.pos[1]))
		check("...and a dwelling's footprint, built", _near(bc, Minimap.BUILT), "pixel %s" % bc.to_html())
	if on_pull:
		var founded: Array = w.map.places.filter(func(pl): return bool(pl.get("founded", false)))
		var any_built := false
		for pl in founded:
			var a: Rect2i = pl.area
			for st in w.structures:
				if a.has_point(Vector2i(int(st.pos[0]), int(st.pos[1]))) and _near(img.get_pixel(int(st.pos[0]), int(st.pos[1])), Minimap.BUILT):
					any_built = true
					break
		check("the designer's founded village (%s) is drawn built, not empty" % (founded[0].label if not founded.is_empty() else "-"), any_built, "")
	check("the painting counted paths and buildings", int(mm.built_drawn.paths) >= 1 and int(mm.built_drawn.built) >= 1, str(mm.built_drawn))
	w.paths.erase(p.y * w.map.width + p.x)
	w.paths_rev += 1
	mm.toggle()


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.02 and absf(a.g - b.g) < 0.02 and absf(a.b - b.b) < 0.02
