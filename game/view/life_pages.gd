extends Control
## 0.94 (the designer, after Yara died gloriously: "something that walks through the character's
## history etc, and then something that says 'the village will outlive you, make a new char' and
## sends you back to the main menu"). When the player's character dies, after the death itself, a
## calm screen over the darkened map: a parchment card a page at a time, a tap to go on.
##   1. the death: who, how, when, and at what age (the old death screen's words);
##   2. their life in its parts as the obituary tells it (view/life_story.gd `sections`: how it
##      began, what they lived for, ties, learning, work, hard times, fights, deeds, the end), a
##      page a part, `MOST_LINES` sentences at most a page;
##   3. what they knew: their best skills and the spells they carried;
##   4. the closing card: "The village will outlive you." and the village that goes on.
## The last tap emits `finished` (main takes the player back to the title: view/main.gd
## `_life_looked_back`). Nothing is simulated or changed here; the pages are read once, on opening.
## Cards are modal: the whole screen takes the taps.

signal finished

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const SeasonFrame := preload("res://view/season_frame.gd")
const LifeStory := preload("res://view/life_story.gd")
const EventText := preload("res://view/event_text.gd")
const Clock := preload("res://sim/core/clock.gd")
const Words := preload("res://sim/core/words.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Places := preload("res://sim/systems/places.gd")

const CLOSING := "The village will outlive you."
const MOST_LINES := 5
const TOP_SKILLS := 4
const SKILL_FROM := 5.0    # a skill counts as theirs from this level
const MOMENT := 1.2       # seconds the death is left to land before the card comes up
const TAP_REST_MS := 450   # a tap this soon after a page turns does nothing (a stray double tap)

var pages: Array = []   # [title, text]
var page := 0
var _card: PanelContainer
var _title: Label
var _text: Label
var _foot: Label
var _shade: ColorRect
var _turned_ms := 0


## The pages of `id`'s life, the closing card last: [[title, text], ...].
static func pages_of(world, defs, id: int) -> Array:
	var out := []
	var e = world.entities.get(id)
	if e == null:
		return [["", CLOSING]]
	var cal: Dictionary = defs.config.calendar
	var age: int = (int(e.died) - int(e.born)) / Clock.year_seconds(cal)
	out.append([String(e.name), "%s has died.\n\n%s\n%s, at %d." % [e.name, EventText.death_cause(e.cause, defs, EventText.obituary_of(world, id)), Clock.describe(int(e.died), cal), age]])
	for sec in LifeStory.sections(world, defs, id):
		var lines: PackedStringArray = sec[1]
		if lines.is_empty():
			continue
		out.append([String(sec[0]), " ".join(lines.slice(0, MOST_LINES))])
	var knew := knew_words(world, defs, e)
	if knew != "":
		out.append(["What they knew", knew])
	var home := Villages.line_home(world)
	var goes_on := ("%s goes on." % Places.label(world, home)) if home != "" else "The land goes on."
	out.append(["", "%s\n\n%s" % [CLOSING, goes_on]])
	return out


## "Smithing 34, herbcraft 12, and melee 9. Spells: Keep, and Firebolt." or "".
static func knew_words(world, defs, e) -> String:
	var best := []
	for sk in e.skills:
		if defs.has("skills", String(sk)) and float(e.skills[sk]) >= SKILL_FROM:
			best.append([-float(e.skills[sk]), String(sk)])
	best.sort()
	var bits := []
	for b in best.slice(0, TOP_SKILLS):
		bits.append("%s %d" % [String(defs.get_def("skills", b[1]).get("label", b[1])), int(-b[0])])
	var spells := []
	for s in e.spells:
		if defs.has("spells", String(s)):
			spells.append(String(defs.get_def("spells", String(s)).get("label", s)))
	var out := PackedStringArray()
	if not bits.is_empty():
		var said := Words.and_list(bits)
		out.append(said.left(1).to_upper() + said.substr(1) + ".")
	if not spells.is_empty():
		out.append("Spells: %s." % Words.and_list(spells))
	return " ".join(out)


func open(world, defs, id: int) -> void:
	pages = pages_of(world, defs, id)
	page = 0
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_shade = ColorRect.new()
	_shade.color = Color(0.03, 0.02, 0.02, 0.72)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := UI.frame(Palette.PANEL)
	bg.set_content_margin_all(22)
	_card.add_theme_stylebox_override("panel", bg)
	_card.anchor_left = 0.08
	_card.anchor_right = 0.92
	_card.anchor_top = 0.22
	_card.anchor_bottom = 0.22
	_card.grow_vertical = Control.GROW_DIRECTION_END
	add_child(_card)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 14)
	_card.add_child(box)
	_title = UI.label("", 20, Palette.HEARTH)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", UI.font(700))
	box.add_child(_title)
	_text = UI.label("", 16, Palette.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_text)
	_foot = UI.label("", 13, Palette.MUTED)
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_foot)
	SeasonFrame.dress(_card)
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_interval(MOMENT)   # the death itself first: the map as it fell, a breath, then the card
	tw.tween_property(self, "modulate:a", 1.0, 0.6)
	_show()
	_turned_ms = Time.get_ticks_msec() + int(MOMENT * 1000.0)


func _show() -> void:
	var p: Array = pages[page]
	_title.text = String(p[0])
	_title.visible = String(p[0]) != ""
	_text.text = String(p[1])
	var last := page == pages.size() - 1
	_text.add_theme_font_size_override("font_size", UI.px(19 if last else 16))
	_foot.text = "Tap to go back to the title" if last else "Tap to go on · %d of %d" % [page + 1, pages.size()]
	_turned_ms = Time.get_ticks_msec()


## The next page, or past the last, `finished`. (Tools call it as a tap.)
func next() -> void:
	if page < pages.size() - 1:
		page += 1
		_show()
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		accept_event()
		if Time.get_ticks_msec() - _turned_ms >= TAP_REST_MS:
			next()
