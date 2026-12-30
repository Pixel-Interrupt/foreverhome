extends SceneTree
## 1.5: the small approved changes, on the real screen (411 x 888). Scenario names
## (`ui_small150::<name>`) are the asks ledger's proof:
##  - posts_over_the_wall (wall_end_caps): lookouts and turrets at a run's ends, on a corner, along it, and
##    either side of a gate are each drawn after every wall they touch, whichever way it runs, a planned
##    one's ghost too; and Build lists them;
##  - gates_side_on (gate_side_on): one gate to build; in a wall running north and south it is drawn side
##    on, its door standing open and the ground under it clear of the wall or post to the south, on open
##    ground, on the wall's own tile, and two side by side; in an east-west wall it faces us as before;
##  - plans_read_from_their_tab (written_plans_tabs): a building's written plan is read under Build, a
##    recipe's under Craft, a spell's under Cast (which opens for someone without magic, saying why not
##    yet), each on its own tab and no other;
##  - underfoot_first_in_sheets (underfoot_first): standing on your chest with another's beside you, the
##    chest tab and Here open yours, and Here's rows over what stands about you begin with what you stand on;
##  - hands_said_everywhere (say_hands): every weapon says "one-handed" or "two-handed", as its data has it, in
##    its notes, its card (the Pack's, the stores', the trade sheet's, and the Almanac's are one), and its Craft row's
##    card, and never "one hand" or "two hands";
##  - title_and_step_on_the_sheet (appr_title_grows, step_says_what): the Character sheet and a villager's Talk
##    sheet show the grown title, a road's reached title in its place; the step chip names its road, whole
##    at a phone's width, for every road;
##  - purposes_in_plain_words (purpose_words): "Master construction", no level after it, and the level in
##    what it asks;
##  - every_purpose_has_its_picture (purpose_icons): every purpose in the data has a picture, never one guessed
##    from its words, on the Character sheet, in the dream, and on a new world's page; a later step has its road's;
##  - a_toast_stays_under_a_card (toast_stays): with a toast up, a lesson offer or a request opening leaves it
##    where it was, still up, clear of the card and its buttons; so does one said as the card opens;
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_small150_check.gd -- --world-dir /abs/dir --no-new-world [--only a,b] [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Chest := preload("res://sim/systems/chest.gd")
const Arms := preload("res://sim/systems/arms.gd")
const GearWords := preload("res://view/gear_words.gd")
const PlainNotes := preload("res://view/plain_notes.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Aims := preload("res://sim/systems/aims.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const AimText := preload("res://view/aim_text.gd")
const Pictures := preload("res://view/pictures.gd")
const Sheet := preload("res://view/sheet.gd")
const NewWorld := preload("res://view/new_world_screen.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")

const SCENARIOS := ["posts_over_the_wall", "gates_side_on", "plans_read_from_their_tab", "underfoot_first_in_sheets", "hands_said_everywhere",
		"title_and_step_on_the_sheet", "purposes_in_plain_words", "every_purpose_has_its_picture", "a_toast_stays_under_a_card"]

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var only: Array = []
var sc := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = Array(String(args[i + 1]).split(","))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + "%s: %s" % [sc, name] + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 90000:
		print("FAIL timed out")
		quit(1)
		return true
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
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _live(c: Node) -> bool:
	return not c.is_queued_for_deletion() and (not (c is CanvasItem) or c.is_visible_in_tree())


## The sheet's words as shown, a line each, top to bottom.
func _text() -> String:
	var out := PackedStringArray()
	for c in m.sheet.find_children("*", "", true, false):
		if not _live(c):
			continue
		if c is Button or c is Label or c is RichTextLabel:
			out.append(String(c.text))
		if c is Button and c.has_meta("inside"):
			out.append(String(c.get_meta("inside")))
	return "\n".join(out)


## The first shown button whose words begin with `head`.
func _button(head: String):
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and String(b.text).begins_with(head):
			return b
	return null


func _open_folds() -> void:
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and b.has_meta("fold") and not bool(b.get_meta("fold_open", false)):
			b.pressed.emit()


func _give(stacks: Array, item: String, k: int) -> void:
	Inventory.add(stacks, item, k)
	m.world.ledger_change(item, k)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(200)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var pc = w.pc_entity()
	m._stop_time()
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	for k in pc.needs:
		pc.needs[k] = 90.0
	m._announce_events()
	for name in SCENARIOS:
		if not only.is_empty() and not name in only:
			continue
		sc = name
		await call(name)
		m.sheet.close()
		await _frames(4)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- wall_end_caps ------------------------------------------------------------------------------------

## Open ground `size` about the player: its top-left.
func _open_box(size: Vector2i) -> Vector2i:
	var w = m.world
	for r in range(3, 90):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var o: Vector2i = w.pc_entity().pos + Vector2i(dx, dy)
				var ok := true
				for y in size.y:
					for x in size.x:
						var p := o + Vector2i(x, y)
						if ok and (not w.map.in_bounds(p) or not w.map.terrain_at(p) in ["grass", "meadow"] or w.structure_at(p) != null):
							ok = false
				if ok:
					return o
	return Vector2i(-1, -1)


## Where in the drawing order the picture of structure `s` comes.
func _at(s: Dictionary) -> int:
	return m.map_view._built_drawn.sprite_of[s.id].get_index()


## The last drawn of the walls standing on the tile `p` (-1: none).
func _last_wall(walls: Array, p: Vector2i) -> int:
	var last := -1
	for s in walls:
		var fp: Array = m.defs.get_def("structures", String(s.type)).footprint
		if Rect2i(s.pos[0], s.pos[1], fp[0], fp[1]).has_point(p):
			last = maxi(last, _at(s))
	return last


func posts_over_the_wall() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	var size := Vector2i(14, 9)
	for kind in [["palisade", "wooden_gate", "palisade_post"], ["stone_wall", "stone_gate", "stone_turret"]]:
		var o := _open_box(size + Vector2i(0, 2))
		check("open ground for the %s" % kind[0], o.x >= 0)
		if o.x < 0:
			return
		o.y += 2
		var walls := []
		for x in [0, 3, 6]:
			walls.append(w.add_structure(m.defs, kind[0], o + Vector2i(x, 0), 0.0))
		walls.append(w.add_structure(m.defs, kind[0] + "_ns", o + Vector2i(0, 1), 0.0))
		w.add_structure(m.defs, kind[1], o + Vector2i(5, 0), 0.0)
		var posts := []
		for p in [Vector2i(0, 3), Vector2i(9, 0), Vector2i(0, 0), Vector2i(2, 0), Vector2i(4, 0), Vector2i(6, 0)]:   # an end, one past the end, the corner, along it, and by the gate
			check("a %s may go at %s" % [kind[2], p], Building.placement_problem(w, m.defs, kind[2], o + p) == "", Building.placement_problem(w, m.defs, kind[2], o + p))
			posts.append(w.add_structure(m.defs, kind[2], o + p, 0.0))
		# a run away from us: a post, the wall, a gate, the wall with a post on it, and a post at its foot (walls_back_to_front)
		var c := o + Vector2i(12, 0)
		var run := [w.add_structure(m.defs, kind[2], c, 0.0), w.add_structure(m.defs, kind[0] + "_ns", c + Vector2i(0, 1), 0.0),
				w.add_structure(m.defs, kind[1], c + Vector2i(0, 4), 0.0), w.add_structure(m.defs, kind[0] + "_ns", c + Vector2i(0, 5), 0.0),
				w.add_structure(m.defs, kind[2], c + Vector2i(0, 8), 0.0)]
		var on_it: Dictionary = w.add_structure(m.defs, kind[2], c + Vector2i(0, 6), 0.0)
		check("a plan on the wall", Building.place(w, m.defs, kind[2], o + Vector2i(7, 0), w.pc) == "")
		var spot := o + Vector2i(7, 4)
		pc.pos = spot
		m._hud_due = true
		await _frames(30)
		m.map_view.draw_built()
		await _frames(4)
		for s in posts:
			var p := Vector2i(s.pos[0], s.pos[1])
			var last := _last_wall(walls, p)
			if last < 0:
				continue   # (past a wall's end, on open ground)
			check("the %s at %s is over the wall it stands on" % [kind[2], p - o], last >= 0 and _at(s) > last, "%d, the walls to %d" % [_at(s), last])
		var order := run.map(func(s): return _at(s))
		var sorted := order.duplicate()
		sorted.sort()
		check("the %s run is drawn from the far end to the near one" % kind[0], order == sorted, "%s" % [order])
		var over = m.map_view._built_drawn.sprite_of[on_it.id]
		check("the wall nearer than a %s on it covers its foot" % kind[2], _at(on_it) > _at(run[3]) and _at(on_it) < _at(run[4]) and over.get_child_count() == 1 and int(over.get_child(0).region_rect.size.y) == 32, "%s" % [over.get_children()])
		check("the nearer post is before the one behind it", _at(posts[0]) > _at(posts[2]))
		var ghost = null
		for row in m.map_view._built_drawn.plan_sprites:
			if String(row[0].type) == kind[2]:
				ghost = row[2]
		check("its plan's ghost is over the wall", ghost != null and ghost.get_index() > _last_wall(walls, o + Vector2i(7, 0)))
		await _shot("wall_%s" % kind[0])
		w.plans.pop_back()
		pc.pos = was
	_give(pc.inventory, "poles", 6)
	_give(pc.inventory, "stone", 8)
	m._open_build_list()
	await _frames(6)
	_open_folds()
	await _frames(6)
	check("Build lists them", _button("Wooden lookout") != null and _button("Stone turret") != null, _text().left(500))


# --- gate_side_on -------------------------------------------------------------------------------------

const TileArt := preload("res://view/tile_art.gd")


## The rows of the gate's own tile at `p` that structure `s`'s picture leaves clear, of the first 12.
func _clear_over(s: Dictionary, p: Vector2i) -> int:
	var spr: Sprite2D = m.map_view._built_drawn.sprite_of[s.id]
	var img: Image = spr.texture.get_image()
	var top := p * 16 - Vector2i(spr.position)
	for y in 12:
		for x in 16:
			var q := top + Vector2i(x, y)
			if Rect2i(Vector2i.ZERO, img.get_size()).has_point(q) and img.get_pixelv(q).a > 0.0:
				return y
	return 12


func gates_side_on() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	for kind in [["palisade", "wooden_gate", "palisade_post"], ["stone_wall", "stone_gate", "stone_turret"], ["thornwall", "thorn_gate", ""]]:
		var o := _open_box(Vector2i(14, 13))
		check("open ground for the %s" % kind[0], o.x >= 0)
		if o.x < 0:
			return
		o.y += 2
		var ns: String = kind[0] + "_ns"
		var long: bool = m.defs.has("structures", ns)
		var gd: Dictionary = m.defs.get_def("structures", kind[1])
		var near := []   # [what stands south of a gate, or under it, the gate's tile]
		var wall := func(p: Vector2i):   # three tiles of it, running south
			if long:
				return w.add_structure(m.defs, ns, p, 0.0)
			var first = null
			for i in 3:
				var one: Dictionary = w.add_structure(m.defs, kind[0], p + Vector2i(0, i), 0.0)
				first = one if first == null else first
			return first
		# in the wall's line, on open ground
		wall.call(o)
		var g1 := o + Vector2i(0, 3)
		var gate: Dictionary = w.add_structure(m.defs, kind[1], g1, 0.0)
		near.append([wall.call(o + Vector2i(0, 4)), g1])
		# two side by side
		wall.call(o + Vector2i(3, 0))
		var two := [w.add_structure(m.defs, kind[1], o + Vector2i(3, 3), 0.0), w.add_structure(m.defs, kind[1], o + Vector2i(3, 4), 0.0)]
		near.append([wall.call(o + Vector2i(3, 5)), o + Vector2i(3, 4)])
		if long:
			# on the wall's own middle tile, and before a post
			var under: Dictionary = wall.call(o + Vector2i(11, 0))
			w.add_structure(m.defs, kind[1], o + Vector2i(11, 1), 0.0)
			near.append([under, o + Vector2i(11, 1)])
			w.add_structure(m.defs, kind[1], o + Vector2i(11, 3), 0.0)
			near.append([w.add_structure(m.defs, kind[2], o + Vector2i(11, 4), 0.0), o + Vector2i(11, 3)])
		# east and west, as before
		var facing: Dictionary = {}
		if long:
			w.add_structure(m.defs, kind[0], o + Vector2i(6, 7), 0.0)
			facing = w.add_structure(m.defs, kind[1], o + Vector2i(9, 7), 0.0)
			w.add_structure(m.defs, kind[0], o + Vector2i(10, 7), 0.0)
		else:
			w.add_structure(m.defs, kind[0], o + Vector2i(8, 7), 0.0)
			facing = w.add_structure(m.defs, kind[1], o + Vector2i(9, 7), 0.0)
			w.add_structure(m.defs, kind[0], o + Vector2i(10, 7), 0.0)
		# one planned (a thorn gate is sung, never planned)
		var planned: bool = gd.has("build")
		wall.call(o + Vector2i(13, 0))
		if planned:
			w.plans.append({"id": -77, "type": kind[1], "pos": [o.x + 13, o.y + 3], "labour": 0.0, "materials": {}})
		pc.pos = o + Vector2i(7, 4)
		m._hud_due = true
		await _frames(30)
		m.map_view.draw_built()
		await _frames(4)
		var of: Dictionary = m.map_view._built_drawn.sprite_of
		var snow: bool = m.map_view._built_drawn.winter
		check("the %s is drawn side on" % kind[1], of[gate.id].texture == TileArt.gate_ns(gd, true, true, snow), "%s" % of[gate.id].texture.get_size())
		check("two %ss are one wide one" % kind[1], of[two[0].id].texture == TileArt.gate_ns(gd, true, false, snow) and of[two[1].id].texture == TileArt.gate_ns(gd, false, true, snow))
		check("the %s in an east-west wall faces us" % kind[1], of[facing.id].texture.get_size() == TileArt.structure(gd).get_size())
		for row in near:
			check("the way through the %s at %s is clear of the %s" % [kind[1], row[1] - o, row[0].type], _clear_over(row[0], row[1]) == 12, "%d of 12 rows" % _clear_over(row[0], row[1]))
		var ghost = null
		for row in m.map_view._built_drawn.plan_sprites:
			if int(row[0].id) == -77:
				ghost = row[2]
		check("a planned %s is side on too" % kind[1], not planned or ghost != null and ghost.texture == TileArt.gate_ns(gd))
		m.map_view.set_ghost(kind[1], o + Vector2i(13, 3), true)
		check("and so is the place being picked for one", m.map_view._ghost.texture == TileArt.gate_ns(gd))
		m.map_view._ghost.visible = false
		m.map_view._ghost_frame.points = PackedVector2Array()
		await _shot("gate_%s" % kind[0])
		if planned:
			w.plans.pop_back()
		pc.pos = was


# --- written_plans_tabs -------------------------------------------------------------------------------

func plans_read_from_their_tab() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var keys := {"build": "structure:forge", "craft": "", "magic": ""}
	for pid in m.defs.ids("processes"):
		if keys.craft == "" and Calligraphy.valid_key(m.defs, "process:" + String(pid)) and not Calligraphy.knows(w, m.defs, pc, "process:" + String(pid)):
			keys.craft = "process:" + String(pid)
	for sp in m.defs.ids("spells"):
		if keys.magic == "" and Calligraphy.valid_key(m.defs, "spell:" + String(sp)):
			keys.magic = "spell:" + String(sp)
	check("a plan of each kind", keys.craft != "" and keys.magic != "", str(keys))
	pc.skills.erase("magic")
	pc.skills.erase("oaksinging")
	pc.spells = []
	check("no Cast before a scroll", not m._has_cast_tab(pc))
	for t in keys:
		var item: String = Calligraphy.item_for(keys[t])
		Inventory.add(pc.inventory, item, 1, 0.0, 0, Inventory.NO_EN, keys[t])
		w.ledger_change(item, 1)
	for t in ["craft", "build", "magic"]:
		{"craft": m._open_craft, "build": m._open_build_list, "magic": m._open_magic}[t].call()
		await _frames(6)
		_open_folds()
		await _frames(6)
		for k in keys:
			var words := "Read: %s" % Calligraphy.thing_words(m.defs, keys[k])
			check("%s %s \"%s\"" % [t, "has" if k == t else "hasn't", words], (_button(words) != null) == (k == t), _text().left(700))
		await _shot("plans_%s" % t)
	m._open_build_list()
	await _frames(6)
	var b = _button("Read: ")
	b.pressed.emit()
	await _frames(6)
	check("read, and still on Build", Calligraphy.knows(w, m.defs, pc, keys.build) and m._do_last == "build" and _button("Read: ") == null, m._do_last)


# --- underfoot_first ----------------------------------------------------------------------------------

func underfoot_first_in_sheets() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var other = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != pc.id and other == null:
			other = e
	var o := _open_box(Vector2i(5, 5))
	pc.pos = o + Vector2i(2, 2)
	var theirs: Dictionary = w.add_structure(m.defs, "chest", pc.pos + Vector2i(1, 0), 0.0)
	theirs["owner"] = other.id
	var mine: Dictionary = w.add_structure(m.defs, "chest", pc.pos, 0.0)
	mine["owner"] = pc.id
	w.index_structures(m.defs)
	_give(mine.storage, "poles", 3)
	m._pack_tab = "chest"
	m._open_pack()
	await _frames(6)
	check("the chest tab is your chest's", _text().contains("Your chest") and not _text().contains("%s's chest" % other.name), _text().left(300))
	m._pack_tab = "pack"
	m._open_do()
	await _frames(6)
	check("so is Here's row", _button("Your chest") != null and _button("%s's chest" % other.name) == null, _text().left(500))
	check("what is beside you, what you stand on first", int(m._beside_first(pc)[0].id) == int(mine.id) and m._beside_first(pc).size() >= 2)
	pc.pos += Vector2i(1, 0)   # onto theirs
	m._open_do()
	await _frames(6)
	check("on theirs, theirs", _button("%s's chest" % other.name) != null, _text().left(500))
	w.structures.erase(theirs)
	w.structures.erase(mine)
	w.index_structures(m.defs)


# --- say_hands ----------------------------------------------------------------------------------------

func hands_said_everywhere() -> void:
	var pc = m.world.pc_entity()
	var bad := PackedStringArray()
	var weapons := 0
	var loose := RegEx.create_from_string("(?i)\\b(one|two|both) hands?\\b")
	for id in m.defs.ids("items"):
		var d: Dictionary = m.defs.get_def("items", id)
		if not d.has("weapon"):
			continue
		weapons += 1
		var want := "two-handed" if int(d.weapon.get("hands", 1)) == 2 else "one-handed"
		for row in [["notes", PlainNotes.of(String(d.notes))], ["card", m._item_words(id)], ["Almanac", m._almanac_words("item:" + String(id))], ["Craft", GearWords.sentence(m.defs, pc, id)]]:
			if not String(row[1]).to_lower().contains(want) or loose.search(String(row[1])) != null or String(row[1]).to_lower().contains("one-handed" if want == "two-handed" else "two-handed"):
				bad.append("%s %s: %s" % [id, row[0], String(row[1]).left(160)])
	check("each of %d weapons says which" % weapons, weapons > 20 and bad.is_empty(), "\n".join(bad.slice(0, 6)))
	_give(pc.inventory, "club", 1)
	m._pack_tab = "pack"
	m._open_pack()
	m._item_card("club")
	await _frames(6)
	check("the Pack's card for a club", String(m.sheet._detail_body.text).contains("one-handed"), m.sheet._detail_body.text)
	await _shot("hands_club")


# --- appr_title_grows, step_says_what -----------------------------------------------------------------

## The chip on the sheet that says `words`, or null.
func _chip(words: String):
	for c in m.sheet.find_children("*", "", true, false):
		if _live(c) and (c is Button or c is Label) and String(c.text) == words:
			return c
	return null


func title_and_step_on_the_sheet() -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.ai[Apprentice.KEY] = "smithing"
	pc.ai.erase("achieved")
	for row in [[10.0, "Apprentice smith"], [55.0, "Smith"], [80.0, "Master smith"]]:
		pc.skills["smithing"] = row[0]
		m._open_character()
		await _frames(6)
		check("at %d, %s" % [int(row[0]), row[1]], _chip(row[1]) != null, _text().left(400))
	var other = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != pc.id and e.pos != null and Aims.title(m.defs, e) == "" and other == null:
			other = e
	other.ai[Apprentice.KEY] = "farming"
	other.skills["farming"] = 60.0
	m.sheet.open("About")
	m._talk_about(other, 50.0, true)
	await _frames(6)
	check("a villager's grows too", _chip("Farmer") != null, _text().left(400))
	for gid in m.defs.ids("goals"):
		if Aims.tiers_of(m.defs, gid) < 2 or (Aims.tier(m.defs, gid) > 1 and gid != "forge_2"):   # (a later step's words are as long as its road's first)
			continue
		pc.ai["aim"] = {"id": gid, "skill": "smithing", "since": w.time}
		pc.needs["purpose"] = 50.0
		m._open_character()
		await _frames(3)
		var words: String = AimText.step_words(m.defs, gid, pc)
		var road := String(m.defs.get_def("goals", Aims.road_of(m.defs, gid, pc)).label)
		var c = _chip(words)
		var whole := false
		if c != null:
			var r: Rect2 = c.get_global_rect()
			whole = r.position.x >= 0.0 and r.end.x <= root.get_visible_rect().size.x + 0.5 and c.size.x + 0.5 >= c.get_minimum_size().x
			var f: Font = c.get_theme_font("font")
			whole = whole and c.size.x + 0.5 >= f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x
		check("\"%s\", whole" % words, words.begins_with(road + ": Step ") and whole, str(c))
		if gid == "forge":
			m.sheet._scroll.ensure_control_visible(c)
			await _shot("step_chip")
	check("the asked words", AimText.step_words(m.defs, "forge", pc) == "Work stone and iron: Step 1 of 3", AimText.step_words(m.defs, "forge", pc))
	pc.ai["achieved"] = [{"id": "forge", "t": w.time, "skill": "smithing"}]
	pc.ai.erase("aim")
	m._open_character()
	await _frames(6)
	check("a road's title wins", _chip(Aims.title(m.defs, pc)) != null and _chip("Master smith") == null, _text().left(400))
	pc.ai.erase("achieved")


# --- purpose_words, purpose_icons ----------------------------------------------------------------------

func purposes_in_plain_words() -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.ai.erase("aim")
	pc.ai.erase("achieved")
	pc.skills = {"construction": 40.0}
	m._open_character()
	await _frames(6)
	_open_folds()
	await _frames(6)
	var b = _button("Master construction")
	check("Master construction", b != null and String(b.text) == "Master construction", _text().left(900))
	check("no level in brackets", not _text().contains("(level"), "")
	var asks: String = AimText.asks(w, m.defs, pc, {"id": "master_craft", "skill": "construction"})
	check("what it asks says the level", asks.contains("50") and _text().contains(asks), asks)


## Every shown button's picture by the purpose it starts with.
func _pic_of(words: String):
	var b = _button(words)
	return b.get_meta("icon_of", null) if b != null else null


func every_purpose_has_its_picture() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var bad := PackedStringArray()
	var kinds := {}
	for gid in m.defs.ids("goals"):
		var p: Texture2D = Pictures.purpose(m.defs, gid, "cooking", null, "green")
		if p == null or p == Pictures.stat("do") or p == Pictures.stat("skills") or not Pictures.PURPOSES.has(Aims.road_of(m.defs, gid)):
			bad.append(gid)
		elif Aims.tier(m.defs, gid) == 1:
			kinds[p] = kinds.get(p, []) + [gid]
		elif p != Pictures.purpose(m.defs, Aims.road_of(m.defs, gid), "cooking", null, "green"):
			bad.append("%s hasn't its road's" % gid)
		if Pictures.purpose(m.defs, gid) == null:
			bad.append("%s, with no skill nor god" % gid)
	check("every purpose has one", bad.is_empty(), ", ".join(bad))
	check("no two roads share one", kinds.values().all(func(l): return l.size() == 1), str(kinds.values()))
	pc.skills = {"construction": 40.0}
	pc.ai.erase("aim")
	pc.ai.erase("achieved")
	for where in ["sheet", "dream"]:
		if where == "sheet":
			m._open_character()
			await _frames(6)
			_open_folds()
		else:
			m._dream().open_aims()
		await _frames(6)
		var wrong := PackedStringArray()
		var shown := 0
		for gid in Purpose.choices(w, m.defs, pc):
			var g := {"id": gid, "skill": "construction" if String(m.defs.get_def("goals", gid).kind) == "skill_level" else ""}
			var words: String = m._cap(m._goal_words(g))
			shown += 1
			if _pic_of(words) == null or _pic_of(words) != Pictures.purpose(m.defs, gid, String(g.skill), pc, m.Gods.of(pc)):
				wrong.append(words)
		check("the %s shows them (%d)" % [where, shown], shown > 10 and wrong.is_empty(), ", ".join(wrong))
		if where == "sheet":
			var first = _button("Master construction")
			m.sheet._scroll.ensure_control_visible(first)
			m.sheet._scroll.scroll_vertical += 500
			await _shot("purposes_sheet")
			m.sheet._scroll.scroll_vertical += 600
			await _shot("purposes_sheet_2")
		else:
			await _shot("purposes_dream")
			m.sheet._scroll.scroll_vertical = 10000
			await _shot("purposes_dream_2")
	m.sheet.close()
	var nw := NewWorld.new()
	var over := CanvasLayer.new()
	over.layer = 100
	root.add_child(over)
	over.add_child(nw)
	nw.build(Vector2.ZERO, m.defs)
	await _frames(10)
	nw.show_page(nw.pages.find("aim"))
	await _frames(6)
	var without := PackedStringArray()
	for gid in m.defs.ids("goals"):
		if Aims.tier(m.defs, gid) > 1:
			continue
		var c = nw._cards.get("aim:" + String(gid))
		var tr: Array = c.find_children("*", "TextureRect", true, false) if c != null else []
		if tr.is_empty() or tr[0].texture == null:
			without.append(gid)
	check("so does a new world's page", without.is_empty(), ", ".join(without))
	await _shot("purposes_new_world")
	nw._scroll.scroll_vertical = 700
	await _shot("purposes_new_world_2")
	over.queue_free()


# --- toast_stays --------------------------------------------------------------------------------------

func a_toast_stays_under_a_card() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var other = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != pc.id and e.pos != null and e.skills.size() > 0 and other == null:
			other = e
	pc.skills.erase("hunting")
	other.skills["hunting"] = 30.0
	for row in [["a lesson offer", "offer", "Offered before the card."], ["a request", "petition", "A toast of two lines, long enough that it wraps on a phone, up before the card."]]:
		m.sheet.close()
		m.hud.toast("")
		await _frames(6)
		m.hud.toast(row[2], Color.BLACK, 20.0)
		await _frames(6)
		var was: Rect2 = m.hud._toast_panel.get_global_rect()
		if row[1] == "offer":
			pc.ai["offer"] = {"what": "teach", "from": other.id, "skill": "hunting", "until": w.time + 86400}
			m._open_offer()
		else:
			pc.ai["petition"] = {"what": "food", "from": other.id, "item": "berries", "qty": 2, "until": w.time + 86400}
			m._open_petition()
		await _frames(1)
		var moved := 0.0
		for k in 20:
			await process_frame
			moved = maxf(moved, m.hud._toast_panel.get_global_rect().position.distance_to(was.position))
		check("%s is up" % row[0], m.sheet.visible and m.sheet.centred, _text().left(200))
		var now: Rect2 = m.hud._toast_panel.get_global_rect()
		check("%s leaves the toast where it was" % row[0], moved < 0.5 and String(row[2]) in str(m.hud.toasts_up()) and m.hud._toast_panel.is_visible_in_tree(), "%s, was %s; %s" % [now, was, m.hud.toasts_up()])
		check("%s is clear of it" % row[0], not m.sheet._panel.get_global_rect().intersects(now), "%s and %s" % [m.sheet._panel.get_global_rect(), now])
		await _shot("toast_%s" % row[1])
		m.hud.toast("Said while it is up.", Color.BLACK, 5.0)   # (the answer to a tap on the card)
		await _frames(6)
		check("%s: an answer to a tap is off its Close" % row[0], not m.hud._toast_panel.get_global_rect().intersects(m.sheet.close_button.get_global_rect()), str(m.hud._toast_panel.get_global_rect()))
		m.sheet.close()
		pc.ai.erase("offer")
		pc.ai.erase("petition")
		await _frames(6)
	m.hud.toast("")
