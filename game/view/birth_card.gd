extends RefCounted
## 0.84 (sim/systems/children.gd): the card for a child born to the player. The sim marks the
## newborn (`pc.ai.newborn`); `watch` opens this over nothing else, once. Modal (the 0.72 card rule):
## time stops, a tap outside does nothing; it closes by naming them. Few words (0.82): the baby's
## picture, who they were born to, a name line filled with the name they were given, "Suggest
## another" (no chance in the world spent on it), "Name them <name>", and "Keep <name>".
## A birth at home that isn't the player's own child is a toast (main._mine), not this card.

const Children := preload("res://sim/systems/children.gd")
const Places := preload("res://sim/systems/places.gd")
const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Pictures := preload("res://view/pictures.gd")

var m   # view/main.gd
var k := 0          # how many times "Suggest another" has been pressed
var shown := -1     # the child last shown (so it opens once)
var edit: LineEdit = null
var name_button: Button = null
var child_id := -1


func _init(main) -> void:
	m = main


## The newborn waiting to be named, or null.
func newborn():
	var pc = m.world.pc_entity()
	if pc == null or not pc.ai.has("newborn"):
		return null
	var e = m.world.entities.get(int(pc.ai.newborn))
	if not Children.is_child(e) or not e.alive:
		pc.ai.erase("newborn")   # (gone before the card came up)
		return null
	return e


## From the screen's HUD refresh: a child of yours was born, and nothing else is up.
func watch() -> void:
	var e = newborn()
	if e == null or int(e.id) == shown or m.sheet.visible or m._sleeping or m.hud.in_fight_mode():
		return
	shown = int(e.id)
	open.call_deferred()


func open() -> void:
	var world = m.world
	var defs = m.defs
	var e = newborn()
	if e == null:
		return
	child_id = int(e.id)
	k = 0
	m._stop_time()
	m.sheet.open("A child is born")
	var pc = world.pc_entity()
	var other := ""
	for pid in Children.parents_of(e):
		if pid != pc.id and world.entities.has(pid):
			other = String(world.entities[pid].name)
	var home := Places.home_id(world, e)
	m.sheet.note(("To you and %s" % other) if other != "" else "Yours", Palette.TEXT, Pictures.figure(world, defs, e))
	m.sheet.chip_line([{"icon": Pictures.stat("people"), "text": Places.label(world, home), "id": "home"},
			{"icon": Pictures.stat("newcomer"), "text": "Baby", "id": "stage"}])
	edit = LineEdit.new()
	edit.text = String(e.name)
	edit.placeholder_text = "Their name"
	edit.max_length = 20
	edit.custom_minimum_size = Vector2(0, 44)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_size_override("font_size", UI.px(15))
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		edit.add_theme_stylebox_override(state, field)
	edit.add_theme_color_override("font_color", Palette.TEXT)
	edit.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	edit.add_theme_color_override("caret_color", Palette.HEARTH)
	var line := HBoxContainer.new()   # the name, and Suggest another beside it (half the row)
	line.add_theme_constant_override("separation", 6)
	line.add_child(edit)
	var another := UI.button("Suggest another", func():
		var kid = m.world.entities.get(child_id)
		if kid == null:
			return
		k += 1
		edit.text = Children.suggest(m.world, m.defs, kid, k)
		_relabel())
	another.custom_minimum_size.x = 150
	line.add_child(another)
	m.sheet.add(line)
	name_button = m.sheet.action(_name_words(), "", true, func(): _name())
	edit.text_changed.connect(func(_t): _relabel())
	edit.text_submitted.connect(func(_t): _keyboard_down())
	_relabel()
	m.sheet.back_to("Keep %s" % String(e.name), func(): _keep(), false)   # (modal: a tap outside does nothing; closing is the answer)
	m.sheet.fit()


func _name_words() -> String:
	var n := Children.clean_name(edit.text) if edit != null else ""
	return ("Name them %s" % n) if n != "" else "Name them"


func _relabel() -> void:
	if name_button != null and is_instance_valid(name_button):
		name_button.text = _name_words()


func _keyboard_down() -> void:
	if edit != null and is_instance_valid(edit):
		edit.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()


func _name() -> void:
	_keyboard_down()
	var raw := edit.text if edit != null else ""
	if m._command({"type": "name_child", "child": child_id, "name": raw}):
		var kid = m.world.entities.get(child_id)
		m.sheet.close()
		if kid != null:
			m.hud.toast("Welcome, %s." % String(kid.name), Palette.GOOD, 5.0)
		m.map_view.refresh_names([child_id])


func _keep() -> void:
	_keyboard_down()
	var kid = m.world.entities.get(child_id)
	if kid != null:
		m._command({"type": "name_child", "child": child_id, "name": String(kid.name)})
	m.sheet.close()
