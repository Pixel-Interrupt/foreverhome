extends Control
## 1.1 (family_tree; the designer: "The family sheet as a family tree (for Brida: Yara and Briony, and
## Yara and Briony's child)"): one person's kin drawn as a small tree, a row a generation: grandparents
## and parents above, the person in the middle with their brothers and sisters to the left and their
## partners to the right, children and grandchildren below. Each name in the colour it has on the map
## (MapView.name_colour, outlined as there), the dead on a shaded card with "died at N", and a tap on
## anyone opens their story. A row wider than the sheet wraps onto a second line, centred, so the tree
## always fits the phone's width; lines join each generation to the next.
## Ties and cost: Kin's reads (the very lists the sheet always showed), MapView's name colours, the
## sheet's rows; laid out by hand when the sheet's width changes, drawn once (a few lines), nothing a
## frame. View only.

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")

const CARD := Vector2(84, 40)    # a person's card
const GAP := 6.0                 # between cards on a line, and between a row's lines
const GEN_GAP := 22.0            # between generations (the joining lines run in it)
const LINE := Color("7d6548")    # faded ink

## gens: [[generation (-2..2), [{id, name, sub, colour, dead, me, partner, sibling}...]]...], top to
## bottom, empty generations left out. `open` is called with a person's id when their card is tapped.
var gens: Array = []
var open: Callable
var cards: Array = []   # [{node: Button, gen, entry, line, col}] in the order laid out (the check reads it)
var _laid_w := -1.0


func setup(p_gens: Array, p_open: Callable) -> void:
	gens = p_gens
	open = p_open
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for g in gens:
		for r in g[1]:
			cards.append({"node": _card(r), "gen": int(g[0]), "entry": r, "line": 0, "col": 0})
	resized.connect(_layout)
	_layout()


func _card(r: Dictionary) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # (the sheet scrolls on a drag across it)
	b.size = CARD
	b.clip_contents = true
	var sb := StyleBoxFlat.new()
	sb.bg_color = Palette.PANEL_HI if bool(r.get("dead", false)) else Palette.PANEL
	sb.border_color = Palette.HEARTH if bool(r.get("me", false)) else Palette.BORDER
	sb.set_border_width_all(3 if bool(r.get("me", false)) else 1)
	sb.set_corner_radius_all(4)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, sb)
	var name := Label.new()
	name.text = String(r.get("name", ""))
	name.add_theme_font_size_override("font_size", UI.px(13))
	name.add_theme_color_override("font_color", r.get("colour", Palette.ON_MAP))
	name.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	name.add_theme_constant_override("outline_size", 4)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.clip_text = true
	name.position = Vector2(3, 2)
	name.size = Vector2(CARD.x - 6, 20)
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(name)
	var sub := Label.new()
	sub.text = String(r.get("sub", ""))
	sub.add_theme_font_size_override("font_size", UI.px(10))
	sub.add_theme_color_override("font_color", Palette.MUTED if bool(r.get("dead", false)) else Palette.NOTE)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.clip_text = true
	sub.position = Vector2(3, 21)
	sub.size = Vector2(CARD.x - 6, 16)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(sub)
	b.set_meta("name", name.text)
	var id := int(r.get("id", -1))
	if id >= 0 and open.is_valid():
		b.pressed.connect(func(): open.call(id))
	else:
		b.disabled = true   # (a child still growing up away: nobody to open)
	add_child(b)
	return b


## Cards placed: each generation a row, wrapped onto lines of as many cards as fit, each line centred.
func _layout() -> void:
	var w: float = size.x
	if w < CARD.x or absf(w - _laid_w) < 0.5:
		return
	_laid_w = w
	var per: int = maxi(1, int((w + GAP) / (CARD.x + GAP)))
	var y := 0.0
	var gi := 0
	for g in gens:
		var mine: Array = cards.filter(func(c): return c.gen == int(g[0]))
		if int(g[0]) == 0 and mine.size() > per:   # (wrapped: the person and their partners stay on the first line, under the parents' bar; the rest of the brothers and sisters go on below)
			var sibs: Array = mine.filter(func(c): return bool(c.entry.get("sibling", false)))
			var rest: Array = mine.filter(func(c): return not bool(c.entry.get("sibling", false)))
			var first: int = clampi(per - rest.size(), 0, sibs.size())
			mine = sibs.slice(0, first) + rest + sibs.slice(first)
		var lines: int = ceili(float(mine.size()) / float(per))
		for k in mine.size():
			var line: int = k / per
			var on_line: int = mini(per, mine.size() - line * per)
			var col: int = k - line * per
			var x0: float = (w - (on_line * CARD.x + (on_line - 1) * GAP)) * 0.5
			mine[k].line = line
			mine[k].col = col
			mine[k].node.position = Vector2(roundf(x0 + col * (CARD.x + GAP)), y + line * (CARD.y + GAP))
		y += lines * CARD.y + (lines - 1) * GAP
		gi += 1
		if gi < gens.size():
			y += GEN_GAP
	custom_minimum_size.y = y
	queue_redraw()


func _of(gen: int) -> Array:
	return cards.filter(func(c): return c.gen == gen)


func _rect(c: Dictionary) -> Rect2:
	return Rect2(c.node.position, CARD)


## The lines: each generation joined to the one under it (a bar over the lower row's first line, a drop
## to each card on it), the person's partners linked beside them.
func _draw() -> void:
	if _laid_w < 0.0:
		return
	var present: Array = gens.map(func(g): return int(g[0]))
	for i in range(present.size() - 1):
		var up: Array = _of(present[i])
		var down: Array = _of(present[i + 1]).filter(func(c): return c.line == 0)
		if present[i + 1] == 0:   # (parents to the person and their brothers and sisters, not partners)
			down = down.filter(func(c): return not bool(c.entry.get("partner", false)))
		if up.is_empty() or down.is_empty():
			continue
		var from_x: float
		var from_y: float
		if present[i] == 0:   # from between the person and their partner, when one stands beside them
			var me: Array = up.filter(func(c): return bool(c.entry.get("me", false)))
			var r := _rect(me[0]) if not me.is_empty() else _rect(up[0])
			from_x = r.get_center().x
			from_y = r.end.y
			var beside: Array = up.filter(func(c): return bool(c.entry.get("partner", false)) and not bool(c.entry.get("past", false)) and not me.is_empty() and c.line == me[0].line)
			if not beside.is_empty():
				from_x = (r.end.x + _rect(beside[0]).position.x) * 0.5
				from_y = r.get_center().y
		else:
			var last: Array = up.filter(func(c): return c.line == up[up.size() - 1].line)
			from_x = (_rect(last[0]).position.x + _rect(last[last.size() - 1]).end.x) * 0.5
			from_y = _rect(last[0]).end.y
		var bar_y: float = _rect(down[0]).position.y - GEN_GAP * 0.5
		var lo := from_x
		var hi := from_x
		for c in down:
			lo = minf(lo, _rect(c).get_center().x)
			hi = maxf(hi, _rect(c).get_center().x)
		draw_line(Vector2(from_x, from_y), Vector2(from_x, bar_y), LINE, 2.0)
		draw_line(Vector2(lo, bar_y), Vector2(hi, bar_y), LINE, 2.0)
		for c in down:
			draw_line(Vector2(_rect(c).get_center().x, bar_y), Vector2(_rect(c).get_center().x, _rect(c).position.y), LINE, 2.0)
	var row0 := _of(0)
	var me0: Array = row0.filter(func(c): return bool(c.entry.get("me", false)))
	if not me0.is_empty():
		var mr := _rect(me0[0])
		for c in row0:
			if bool(c.entry.get("partner", false)) and c.line == me0[0].line:
				var pr := _rect(c)
				var y := mr.get_center().y
				if bool(c.entry.get("past", false)):   # (a partner of before: one faint line)
					draw_line(Vector2(mr.end.x, y + 8), Vector2(pr.position.x, y + 8), LINE, 1.0)
				else:
					draw_line(Vector2(mr.end.x, y - 2), Vector2(pr.position.x, y - 2), Palette.HEARTH, 2.0)
					draw_line(Vector2(mr.end.x, y + 2), Vector2(pr.position.x, y + 2), Palette.HEARTH, 2.0)
