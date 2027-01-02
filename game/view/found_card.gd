extends RefCounted
## 0.83 Strike Out (sim/systems/strikeout.gd): the card that asks whether the place you sleep could be
## a village of your own. Raised once a game day as you wake there (the sim sets `ai.strike.up`;
## `watch` opens it over nothing else), and from the Realm sheet's "Found a village here" row while
## the spot qualifies. Modal: time stops, a tap outside does nothing; it closes by an answer.
## The name: a line to type in, filled with a suggestion (no chance in the world spent on it),
## "Suggest another", "Found <name>" (a second tap founds it) and "Not yet" (asked again in a week).

const Strikeout := preload("res://sim/systems/strikeout.gd")
const Places := preload("res://sim/systems/places.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Pictures := preload("res://view/pictures.gd")

const PARTS := ["people", "buildings", "wealth", "food", "fields"]

var m   # view/main.gd
var k := 0          # how many times "Suggest another" has been pressed
var shown := -1     # the day whose asking was last shown (so it opens once)
var edit: LineEdit = null
var found_button: Button = null
var leave: Label = null      # "You leave X; you head <name>."
var from_words := ""         # the village left ("" for none)


func _init(main) -> void:
	m = main


## From the screen's HUD refresh: the sim asked, and nothing else is up.
func watch() -> void:
	var pc = m.world.pc_entity()
	if pc == null or not Strikeout.asking(pc):
		return
	var day := int(Strikeout.state(pc).get("a", -1))
	if day == shown or m.sheet.visible or m._sleeping or m.hud.in_fight_mode():
		return
	shown = day
	open.call_deferred(false)


## The card. `from_realm`: opened from the Realm row (Close goes back there; nothing is put off).
func open(from_realm := false) -> void:
	var world = m.world
	var defs = m.defs
	var pc = world.pc_entity()
	if pc == null:
		return
	var r: Dictionary = Strikeout.reckon(world, defs, pc)
	m._stop_time()
	m.sheet.open("A village here?")
	m.sheet.half()   # 1.5 (sheet_two_sizes)
	var why: String = Strikeout.refusal(world, defs, pc, r)
	var suits: String = Strikeout.suits(world, defs, r.at)   # 0.93: what kind of village the spot suits (a hint: the choice is free)
	if why != "":
		m.sheet.note(why, Palette.DANGER)
		if suits != "" and Strikeout.place_refusal(world, defs, pc, r.at, r.rect) == "":
			m.sheet.note(suits, Palette.MUTED)
		m.sheet.back_to("Back", func(): m._open_realm() if from_realm else m.sheet.close())
		m.sheet.fit()
		return
	var home := Places.home_id(world, pc)
	# 0.82's rules: numbers and pictures, not sentences; the how goes to Help ("Founding a village")
	m.sheet.bar_row(Pictures.stat("people"), "Draw", float(r.draw), float(Strikeout.FOUND_DRAW), Palette.GOOD)
	m.sheet.chip_line(_part_chips(defs, r.parts))
	if suits != "":
		m.sheet.note(suits, Palette.MUTED)
	leave = UI.label("", 13, Palette.MUTED)
	leave.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	from_words = Places.mid(world, home) if home != "" and world.place_ids.has(home) and not Places.is_group_home(home) else ""
	m.sheet.add(leave)
	edit = LineEdit.new()
	edit.text = Strikeout.suggest(world, defs, pc, k)
	edit.placeholder_text = "A name for it"
	edit.max_length = Villages.NAME_MAX
	edit.custom_minimum_size = Vector2(0, 44)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_size_override("font_size", UI.px(15))
	dress(edit)
	var line := HBoxContainer.new()   # the name, and Suggest another beside it (half the row)
	line.add_theme_constant_override("separation", 6)
	line.add_child(edit)
	var another := UI.button("Suggest another", func():
		k += 1
		edit.text = Strikeout.suggest(world, defs, pc, k)
		_relabel())
	another.custom_minimum_size.x = 150
	line.add_child(another)
	m.sheet.add(line)
	found_button = m.sheet.sure_action(_found_words(), "", true, func(): _found())
	edit.text_changed.connect(func(_t): _relabel())
	edit.text_submitted.connect(func(_t): _keyboard_down())
	_relabel()
	if from_realm:
		m.sheet.action("Not yet", "", true, func(): _not_yet())
		m.sheet.back_to("Back to Realm", func():
			_keyboard_down()
			m._open_realm(), false)
	else:
		m.sheet.back_to("Not yet", func(): _not_yet(), false)   # (modal: a tap outside does nothing; closing is the answer)
	m.sheet.fit()


## The line a name is typed in, as paper.
static func dress(edit_line: LineEdit) -> void:
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		edit_line.add_theme_stylebox_override(state, field)
	edit_line.add_theme_color_override("font_color", Palette.TEXT)
	edit_line.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	edit_line.add_theme_color_override("caret_color", Palette.HEARTH)


func _found_words() -> String:
	var n := Villages.clean_name(edit.text) if edit != null else ""
	return ("Found %s" % n) if n != "" else "Found it"


func _relabel() -> void:
	if found_button != null and is_instance_valid(found_button) and not found_button.has_meta("sure_was"):
		found_button.text = _found_words()
	if leave != null and is_instance_valid(leave):
		var n := Villages.clean_name(edit.text) if edit != null else ""
		var head := "you head %s." % n if n != "" else "you head it."
		leave.text = ("You leave %s; %s" % [from_words, head]) if from_words != "" else "Y" + head.substr(1)


func _keyboard_down() -> void:
	if edit != null and is_instance_valid(edit):
		edit.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()


func _found() -> void:
	_keyboard_down()
	var raw := edit.text if edit != null else ""
	if m._command({"type": "found_village", "name": raw}):
		var pc = m.world.pc_entity()
		var home := Places.home_id(m.world, pc)
		m.sheet.close()
		m.hud.toast("%s stands. You head it." % Places.label(m.world, home), Palette.GOOD, 7.0)
		k = 0


func _not_yet() -> void:
	_keyboard_down()
	m._command({"type": "found_village", "not_yet": true})
	m.sheet.close()


## The five parts of the draw that count, as icon + number chips: people, kinds of building, wealth,
## food, fields (a part that rounds to nothing is left out).
static func _part_chips(defs, parts: Array) -> Array:
	var pics := [Pictures.stat("people"), Pictures.of(defs, "structure:hut"), Pictures.of(defs, "item:coin"),
			Pictures.stat("food"), Pictures.of(defs, "item:barley")]
	var out := []
	for i in parts.size():
		var v := roundi(float(parts[i]))
		if v > 0:
			out.append({"icon": pics[i], "text": str(v), "id": PARTS[i]})
	return out


## The Realm sheet's row, while the spot would make a village (none otherwise).
func realm_row() -> void:
	var world = m.world
	var pc = world.pc_entity()
	if pc == null:
		return
	var r: Dictionary = Strikeout.reckon(world, m.defs, pc)
	if Strikeout.place_refusal(world, m.defs, pc, r.at, r.rect) != "":
		return   # (at home, by a village, never slept out: nothing to say here)
	# 0.83.3: out where a village could be, the row shows how near the spot is; short, it opens the
	# card with what is missing, in plain words (Strikeout.start_refusal)
	var why: String = Strikeout.start_refusal(r)
	if why == "":
		why = Strikeout.head_refusal(world, r)   # 0.85: someone else would head it: theirs to found
	m.sheet.heading("Striking out")
	# 1.5 (realm_already_village; the designer, in the middle of their village: "A village here? Not yet"):
	# the spot is where you last slept, and "here" is where you stand
	var stands: String = Strikeout.village_at(world, pc.pos)
	if stands != "":
		m.sheet.note("%s already stands here. A new village needs ground outside every border." % Places.label(world, stands), Palette.MUTED)
		return
	m.sheet.nav("Found a village here" if why == "" else "A village here? Not yet", "Draw %d/%d" % [int(r.draw), Strikeout.FOUND_DRAW], true, func(): open(true), why, Pictures.stat("people"))
