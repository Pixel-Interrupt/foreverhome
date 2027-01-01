extends Control
## How things work (playtest, 2026-11-12: "a Help screen like 4hex's, topic by topic, on
## theme, no scrolls"): the game's own panels and colours. A row of groups, the group's
## topics as chips, and the page beneath, read from view/help.gd.

signal closed

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Help := preload("res://view/help.gd")
const Keyboard := preload("res://view/keyboard.gd")   # 0.64


var defs
var _groups_row: HFlowContainer
var _topics_row: HFlowContainer
var _topics_head: Label   # 0.99: "Topics" over the chips
var _page: RichTextLabel
var _page_scroll: ScrollContainer
var _page_title: Label
var _group := 0
var _topic := ""
var _group_buttons := []
var _topic_buttons := {}
var _search: LineEdit
var _query := ""
var _margin: MarginContainer
var _insets := Vector2.ZERO
var _kb_lift := 0.0


## 0.64 (playtest: "Keyboard obscures name when typing cat name", and every line typed in): while
## the search has the focus the page stands on the keyboard's top, so the topics it finds show.
func _process(_delta: float) -> void:
	var lift: float = Keyboard.height(get_viewport()) if Keyboard.typing_in(self) != null else 0.0
	if absf(lift - _kb_lift) < 0.5:
		return
	_kb_lift = lift
	_margin.add_theme_constant_override("margin_bottom", int(12 + maxf(_insets.y, lift)))


func build(insets: Vector2, p_defs) -> void:
	defs = p_defs
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make()
	var bg := ColorRect.new()
	bg.color = Palette.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", int(12 + insets.x))
	margin.add_theme_constant_override("margin_bottom", int(12 + insets.y))
	add_child(margin)
	_margin = margin
	_insets = insets
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var head := HBoxContainer.new()
	var title := UI.label("How things work", 24, Palette.HEARTH)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UI.button("Close", func():
		_search.release_focus()   # 0.25: the keyboard goes with the screen (a keyboard left up can leave Android's view shifted)
		DisplayServer.virtual_keyboard_hide()
		closed.emit(), 88))
	box.add_child(head)
	# 0.23 (playtest: "Help needs a search function like 4hex"): type a word; the topics that
	# mention it are listed, and the word is marked on the page.
	_search = LineEdit.new()
	_search.placeholder_text = "Search: seed, friend, forge…"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0, 44)
	_search.add_theme_font_size_override("font_size", UI.px(15))
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		_search.add_theme_stylebox_override(state, field)
	_search.add_theme_color_override("font_color", Palette.TEXT)
	_search.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	_search.add_theme_color_override("caret_color", Palette.HEARTH)
	_search.add_theme_color_override("clear_button_color", Palette.MUTED)
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(func(_t): _search.release_focus())
	box.add_child(_search)
	_groups_row = HFlowContainer.new()
	_groups_row.add_theme_constant_override("h_separation", 6)
	_groups_row.add_theme_constant_override("v_separation", 6)
	box.add_child(_groups_row)
	# 0.99 (help_tabs_reorg; the designer: "put a section break between the top tabs... and the subtabs...
	# and make the main tabs full caps or a different colour"): the sections in capitals, bold, in the
	# accent colour; a rule under them; then "Topics" and the topic chips, smaller.
	for i in Help.GROUPS.size():
		var b := UI.button(String(Help.GROUPS[i][0]).to_upper(), func(): _show_group(i))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_font_size_override("font_size", UI.px(14))
		b.add_theme_font_override("font", UI.font(700))
		for st in ["font_color", "font_hover_color", "font_focus_color"]:
			b.add_theme_color_override(st, Palette.HEARTH)
		b.set_meta("help_section", String(Help.GROUPS[i][0]))
		_groups_row.add_child(b)
		_group_buttons.append(b)
	var rule := ColorRect.new()
	rule.color = Palette.MUTED
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.set_meta("help_rule", true)
	box.add_child(rule)
	_topics_head = UI.label("Topics", 13, Palette.MUTED)
	box.add_child(_topics_head)
	_topics_row = HFlowContainer.new()
	_topics_row.add_theme_constant_override("h_separation", 6)
	_topics_row.add_theme_constant_override("v_separation", 6)
	box.add_child(_topics_row)
	_page_title = UI.label("", 18, Palette.HEARTH)
	_page = RichTextLabel.new()
	_page.bbcode_enabled = true
	_page.fit_content = true     # as tall as its text: the ScrollContainer around it scrolls by touch
	_page.scroll_active = false
	_page.mouse_filter = Control.MOUSE_FILTER_PASS
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_font_size_override("normal_font_size", UI.px(15))
	_page.add_theme_font_size_override("bold_font_size", UI.px(15))
	_page.add_theme_color_override("default_color", Palette.TEXT)
	var page_box := VBoxContainer.new()
	page_box.add_theme_constant_override("separation", 6)
	page_box.add_child(_page_title)
	_page_scroll = ScrollContainer.new()
	_page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.steady_scroll(_page_scroll)
	_page_scroll.scroll_deadzone = 12
	_page_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_scroll.add_child(_page)
	page_box.add_child(_page_scroll)
	page_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(UI.panel("", page_box, true))
	hide()


func open(topic := "") -> void:
	show()
	_query = ""
	_search.text = ""
	_groups_row.show()
	_topics_head.text = "Topics"
	if topic != "":
		for i in Help.GROUPS.size():
			if topic in Help.GROUPS[i][1]:
				_show_group(i, topic)
				return
	_show_group(0)


## The topics that mention what's typed (in the title or the page), as chips; the first is
## shown. Under two letters the groups come back.
func _on_search(text: String) -> void:
	_query = text.strip_edges().to_lower()
	if _query.length() < 2:
		_query = ""
		_groups_row.show()
		_topics_head.text = "Topics"
		_show_group(_group, _topic)
		return
	_groups_row.hide()
	_topics_head.text = "Topics that mention it"
	for c in _topics_row.get_children():
		c.queue_free()
	_topic_buttons.clear()
	var found := []
	for g in Help.GROUPS:
		for k in g[1]:
			var title := String(Help.TITLES.get(k, k))
			var n := _plain(Help.text(k, defs)).to_lower().count(_query) + (3 if title.to_lower().contains(_query) else 0)
			if n > 0:
				found.append([n, k])
	found.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and String(a[1]) < String(b[1])))
	if found.is_empty():
		_page_title.text = "Nothing about “%s”" % text.strip_edges()
		_page.text = "Try a shorter word, or one of the topics above once the search is cleared."
		return
	for f in found:
		var k: String = f[1]
		var b := UI.button("%s (%d)" % [Help.TITLES.get(k, k), int(f[0])], func(): _show_topic(k))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 36)
		b.add_theme_font_size_override("font_size", UI.px(13))
		_topics_row.add_child(b)
		_topic_buttons[k] = b
	_show_topic(String(found[0][1]))


## A page's words without its [b] and the like.
static func _plain(bb: String) -> String:
	var out := ""
	var depth := 0
	for ch in bb:
		if ch == "[":
			depth += 1
		elif ch == "]" and depth > 0:
			depth -= 1
		elif depth == 0:
			out += ch
	return out


## The page with every match of the query marked (outside the tags).
func _marked(bb: String) -> String:
	if _query == "":
		return bb
	var out := ""
	var low := bb.to_lower()
	var i := 0
	var depth := 0
	while i < bb.length():
		var ch := bb[i]
		if ch == "[":
			depth += 1
		elif ch == "]" and depth > 0:
			depth -= 1
		elif depth == 0 and low.substr(i, _query.length()) == _query:
			out += "[bgcolor=#%s][color=#%s]%s[/color][/bgcolor]" % [Palette.HEARTH.to_html(false), Palette.PANEL.to_html(false), bb.substr(i, _query.length())]
			i += _query.length()
			continue
		out += ch
		i += 1
	return out


func _show_group(i: int, topic := "") -> void:
	_group = i
	for j in _group_buttons.size():
		_group_buttons[j].set_pressed_no_signal(j == i)
	for c in _topics_row.get_children():
		c.queue_free()
	_topic_buttons.clear()
	var topics: Array = Help.GROUPS[i][1]
	for k in topics:
		var b := UI.button(Help.TITLES.get(k, k), func(): _show_topic(k))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 36)
		b.add_theme_font_size_override("font_size", UI.px(13))
		_topics_row.add_child(b)
		_topic_buttons[k] = b
	_show_topic(topic if topic != "" else String(topics[0]))


func _show_topic(k: String) -> void:
	_topic = k
	for key in _topic_buttons:
		_topic_buttons[key].set_pressed_no_signal(key == k)
	_page_title.text = Help.TITLES.get(k, k)
	_page.text = _marked(Help.text(k, defs))
	_page_scroll.scroll_vertical = 0
