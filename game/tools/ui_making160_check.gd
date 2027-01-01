extends SceneTree
## 1.6: making and wearing, on the real screen (411 x 888). Scenario names (`ui_making160::<name>`) are the asks
## ledger's proof, with game/tools/check_making160.gd's:
##  - the_vat_has_a_row_a_colour (dyes_by_colour): Craft beside a dye vat lists the colours you know, a row each with
##    the plant and the water, and a tap opens what goes in, and Back; the ones you don't know wait in their fold; a
##    dyed garment is listed once its cloth is at hand; the work starts from the page;
##  - three_colours_among_the_recipes: the Recipes tab has a line a colour, no dyed garment, and no dyeing a thing at a time;
##  - somebody_teaches_a_colour: one row a colour to ask a teacher for, and what it is good for on a hold;
##  - the_skills_say_the_new_chances (fewer_free_extras): nothing promises a second garment, weapon, or tool; what is kept is
##    1% a level; and Help says which is which;
##  - a_pikau_on_the_sheets (pikau_pack): its row in Craft, the Transport slot, its page, and the figure wearing it.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_making160_check.gd -- --world-dir /abs/dir --no-new-world [--only a,b] [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Work := preload("res://sim/systems/work.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Social := preload("res://sim/systems/social.gd")
const Help := preload("res://view/help.gd")
const Requests := preload("res://sim/systems/requests.gd")

const SCENARIOS := ["the_vat_has_a_row_a_colour", "three_colours_among_the_recipes", "somebody_teaches_a_colour",
		"the_skills_say_the_new_chances", "a_pikau_on_the_sheets"]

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



## Somebody grown of another village (`home` false) or yours, awake and beside the player, thinking `regard` of them.
func _beside(regard: float, home := false):
	var w = m.world
	var pc = w.pc_entity()
	pc.ai.erase("chw")   # (nobody has talked with them today)
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or not e.alive or id == pc.id or e.pos == null or e.ai.has("trader") or String(Places.home_id(w, e)) == "" \
				or (Places.home_id(w, e) == Places.home_id(w, pc)) != home:
			continue
		e.pos = pc.pos + Vector2i(1, 0)
		e.action = null
		e.ai["idle_until"] = w.time + 86400
		e.ai.erase("chw")
		w.opinions[Vector2i(e.id, pc.id)] = regard
		return e
	return null


func _tap(c: Control) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = c.size / 2.0
	ev.global_position = c.get_global_rect().get_center()
	c.gui_input.emit(ev)
	ev = ev.duplicate()
	ev.pressed = false
	c.gui_input.emit(ev)


func _heads() -> Array:
	return m.sheet.find_children("*", "Button", true, false).filter(func(b): return _live(b)).map(func(b): return String(b.text))


## A vat beside the player, and only these recipes known.
func _at_the_vat(known: Array) -> void:
	var w = m.world
	var pc = w.pc_entity()
	if not Work.stations_here(w, m.defs, pc.pos).has("dye_vat"):
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			if w.structure_at(pc.pos + d) == null and w.map.walkable(pc.pos + d):
				w.add_structure(m.defs, "dye_vat", pc.pos + d)
				break
	pc.ai["recipes"] = known
	pc.skills["crafting"] = 12.0
	pc.inventory = []


# --- dyes_by_colour -----------------------------------------------------------------------------------

func the_vat_has_a_row_a_colour() -> void:
	var w = m.world
	var pc = w.pc_entity()
	_at_the_vat(["dye_peasant_clothes_blue", "dye_peasant_clothes_red", "sew_wool_tunic"])
	for pair in [["woad", 4], ["water", 3], ["madder", 1], ["wool_cloak", 1], ["felt_boots", 1]]:
		_give(pc.inventory, String(pair[0]), int(pair[1]))
	m._open_craft()
	await _frames(6)
	await _shot("craft_vat")
	var heads := _heads()
	check("a row a colour you know", heads.filter(func(t): return String(t).begins_with("Dye ")) == ["Dye blue", "Dye red"], str(heads))
	check("no dyed tunic to sew", not heads.any(func(t): return String(t).contains("tunic") and String(t).to_lower().contains("blue")), str(heads))
	_open_folds()
	await _frames(6)
	await _shot("craft_vat_folds")
	heads = _heads()
	check("the one you don't know waits in its fold", heads.count("Dye yellow") == 1 and heads.filter(func(t): return String(t).begins_with("Dye ")).size() == 3, str(heads))
	_button("Dye blue").pressed.emit()
	await _frames(6)
	await _shot("dye_blue")
	_open_folds()
	await _frames(6)
	await _shot("dye_blue_all")
	heads = _heads()
	var on := ["Peasant clothes", "Wool tunic", "Wool cloak", "Wool cape", "Lined cloak", "Quilted jerkin", "Wool mittens", "Felt boots"]
	check("what goes in, a row each", on.all(func(t): return _button(t) != null), str(heads))
	check("what you have can be done, what you haven't can't", not _button("Wool cloak").disabled and not _button("Felt boots").disabled and _button("Wool tunic").disabled, str(heads))
	_button("Back").pressed.emit()
	await _frames(6)
	check("and back to Craft", _button("Dye red") != null, str(_heads()))
	_button("Dye blue").pressed.emit()
	await _frames(6)
	_button("Felt boots").pressed.emit()
	await _frames(6)
	check("the work starts from there", pc.action != null and String(pc.action.get("process", "")) == "dye_felt_boots_blue", str(pc.action))
	m._stop_time()
	m._command({"type": "stop"})


func three_colours_among_the_recipes() -> void:
	_at_the_vat(["dye_peasant_clothes_blue"])
	m._open_recipes()
	await _frames(4)
	_open_folds()
	await _frames(8)
	var t := _text()
	check("a line a colour", ["Dye blue", "Dye red", "Dye yellow"].all(func(c): return t.count(c + "\n") == 1), t.left(3000))
	check("and no line a dyed thing", not "Blue wool" in t and not "Red felt" in t and not "Yellow peasant" in t, t.left(3000))
	for l in m.sheet.find_children("*", "", true, false):
		if _live(l) and (l is Label or l is Button or l is RichTextLabel) and String(l.text).begins_with("Dye blue"):
			m.sheet._scroll.ensure_control_visible(l)
	await _shot("recipes")


func somebody_teaches_a_colour() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var who = _beside(70.0)
	_at_the_vat([])
	who.ai["recipes"] = ["dye_peasant_clothes_blue", "dye_peasant_clothes_yellow"]
	var asks: Array = Requests.options(w, m.defs, pc, who).filter(func(o): return String(o[0]).begins_with("teach_recipe:"))
	if asks.is_empty():
		Social.form(w, "friend", who.id, pc.id)
		asks = Requests.options(w, m.defs, pc, who).filter(func(o): return String(o[0]).begins_with("teach_recipe:"))
	check("a row a colour", asks.map(func(o): return String(o[1])) == ["Ask how to make blue dye", "Ask how to make yellow dye"], str(asks))
	m._open_talk(who, "ask")
	await _frames(6)
	_open_folds()
	await _frames(6)
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and "blue dye" in String(b.text):
			m.sheet._scroll.ensure_control_visible(b)
	await _shot("teach")
	check("on the sheet", _text().count("blue dye") == 1, _text())
	var more := String(m._request_more("teach_recipe:dye_peasant_clothes_blue"))
	check("a hold says what it is good for", "wool mittens, and felt boots blue" in more, more)


# --- fewer_free_extras --------------------------------------------------------------------------------

func the_skills_say_the_new_chances() -> void:
	var pc = m.world.pc_entity()
	pc.skills["crafting"] = 12.0
	pc.skills["smithing"] = 12.0
	var ahead: PackedStringArray = m._skill_ahead("crafting", 12.0)
	print("   ahead: %s" % [ahead])
	var bad := []
	for sk in m.defs.listed("skills"):
		for lv in [0.0, 5.0, 12.0, 30.0]:
			for line in m._skill_ahead(sk, lv):
				for id in m.defs.ids("items"):
					if Quality.piece(m.defs, id) and String(line).to_lower().contains(String(m.defs.get_def("items", id).label).to_lower() + " "):
						bad.append("%s: %s" % [sk, line])
	check("no second garment, weapon, or tool to come", bad.is_empty(), str(bad))
	m._open_skills()
	await _frames(6)
	await _shot("skills")
	for c in m.sheet.find_children("*", "TextureRect", true, false):
		if _live(c) and String(c.get_meta("skill_icon", "")) == "crafting":
			_tap(c.get_parent().get_parent().get_parent())
			break
	await _frames(8)
	check("what is kept is 1% a level", "a 12% chance a round to save one (1% a level)" in _text(), _text().left(2500))
	await _shot("skills_crafting")
	check("and the uses say a colour once", _text().contains("dye blue, dye red, dye yellow") and not "dye felt" in _text() and not "dye wool" in _text(), _text().left(2500))
	var clothes := ""
	clothes = Help.text("clothes", m.defs)
	check("Help says which comes out larger", "made one at a time" in clothes, clothes.left(300))


# --- pikau_pack ---------------------------------------------------------------------------------------

func a_pikau_on_the_sheets() -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.inventory = []
	pc.ai["recipes"] = []
	_give(pc.inventory, "rabbit_pelt", 6)
	m._open_craft()
	await _frames(6)
	var b = _button("Sew pikau pack")
	check("a row in Craft, ready with six pelts", b != null and not b.disabled, str(_heads()))
	await _shot("craft_pikau")
	m.sheet.close()
	await _frames(20)
	await _shot("map_bare")
	pc.inventory = []
	_give(pc.inventory, "pikau", 1)
	_give(pc.inventory, "stone", 6)
	m._open_pack()
	await _frames(6)
	_open_folds()
	await _frames(6)
	await _shot("pack")
	check("in the Pack", "Pikau pack" in _text(), _text().left(1500))
	m._item_page("pikau")
	await _frames(6)
	var t := _text()
	await _shot("item_page")
	check("its page says what it does and whose word it is", "1.5" in t and "te reo Māori" in t and not "[" in t, t)
	m._open_character()
	await _frames(6)
	await _shot("character")
	m.sheet.close()
	await _frames(60)
	await _shot("map_pikau")
	check("drawn on whoever wears it", preload("res://view/dress.gd").of(w, m.defs, pc).parts.any(func(p): return p[1] == "pikau"))
