extends Control
## 0.67: a formation as a picture (the designer: "six pictures showing who goes where"): the foe a
## row of red marks along the top, the side below laid out by the simulation's own places
## (Formations.local_places) for a sample side: three who hold their ground (dark-wood squares,
## shields), two who go in hard (ember points toward the foe), a caster (a violet diamond), two
## archers (leaf rounds) and someone to keep (a small faded round). A skirmisher's place to fall back
## to is a hollow round; Loose is everyone where they happen to stand. `grid` lays the six out as
## buttons to choose from (the Stance sheet, the fight's own sheet, the Arena's setup).

const Formations := preload("res://sim/systems/formations.gd")
const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const PlainNotes := preload("res://view/plain_notes.gd")

const SAMPLE := ["guard", "guard", "guard", "attack", "attack", "caster", "ranged", "ranged", "weak"]
## Loose: where they happen to stand (row, col), the same every time.
const SCATTER := [Vector2i(0, -2), Vector2i(-1, 1), Vector2i(1, 3), Vector2i(1, -1), Vector2i(0, 2), Vector2i(-2, -1), Vector2i(-1, -3), Vector2i(-2, 2), Vector2i(-3, 0)]

var defs = null
var key := "loose"
var lit := false


func _init(p_defs = null, p_key := "loose") -> void:
	defs = p_defs
	key = p_key
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(64, 64)


func set_key(k: String, on := false) -> void:
	if k != key or on != lit:
		key = k
		lit = on
		queue_redraw()


static func colour(role: String) -> Color:
	match role:
		"guard":
			return Palette.BUTTON_BORDER
		"attack":
			return Palette.HEARTH
		"caster":
			return Palette.CASTER
		"ranged":
			return Palette.GOOD
	return Palette.MUTED


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if r.size.x < 8 or r.size.y < 8:
		return
	var spots := []   # [Vector2i(row, col), role, hollow]
	var d: Dictionary = defs.get_def("formations", key) if defs != null and defs.has("formations", key) else {}
	if d.is_empty() or d.get("places", {}).is_empty():
		for i in SAMPLE.size():
			spots.append([SCATTER[i], SAMPLE[i], false])
	else:
		var lp: Dictionary = Formations.local_places(d, SAMPLE)
		for i in SAMPLE.size():
			if lp.at[i] != Formations.NO_PLACE:
				spots.append([lp.at[i], SAMPLE[i], false])
		for i in lp.falls:
			spots.append([lp.falls[i], SAMPLE[i], true])
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-(1 << 20), -(1 << 20))
	for s in spots:
		lo = Vector2i(mini(lo.x, s[0].x), mini(lo.y, s[0].y))
		hi = Vector2i(maxi(hi.x, s[0].x), maxi(hi.y, s[0].y))
	var rows := hi.x - lo.x + 1
	var cols := maxi(7, hi.y - lo.y + 1)
	var top := r.size.y * 0.2   # the foe's band
	var cell := minf((r.size.x - 6.0) / float(cols), (r.size.y - top - 4.0) / float(maxi(rows, 4)))
	var mid_col := (float(lo.y) + float(hi.y)) / 2.0
	# the foe: red marks along the top
	for k in 5:
		var fx := r.size.x * (0.2 + 0.15 * k)
		var fy := top * 0.5
		var q := maxf(2.0, cell * 0.3)
		draw_line(Vector2(fx - q, fy - q), Vector2(fx + q, fy + q), Palette.DANGER, 2.0)
		draw_line(Vector2(fx - q, fy + q), Vector2(fx + q, fy - q), Palette.DANGER, 2.0)
	var first_row := float(hi.x)
	for s in spots:
		var p := Vector2(r.size.x / 2.0 + (float(s[0].y) - mid_col) * cell, top + 2.0 + (first_row - float(s[0].x) + 0.5) * cell)
		_mark(p, maxf(2.0, cell * 0.36), String(s[1]), bool(s[2]))


func _mark(p: Vector2, h: float, role: String, hollow: bool) -> void:
	var c := colour(role)
	if hollow:
		draw_arc(p, h, 0.0, TAU, 12, c, 1.5)
		return
	match role:
		"guard":
			draw_rect(Rect2(p - Vector2(h, h), Vector2(h, h) * 2.0), c)
		"attack":
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -h * 1.2), p + Vector2(h, h), p + Vector2(-h, h)]), c)
		"caster":
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -h * 1.15), p + Vector2(h, 0), p + Vector2(0, h * 1.15), p + Vector2(-h, 0)]), c)
		"ranged":
			draw_circle(p, h, c)
		_:
			draw_circle(p, h * 0.7, c)


## The six as buttons, three a row, the chosen one lit: a picture and its name; a tap chooses
## (`pick` gets the formation's id). Under them the chosen one's words.
static func grid(p_defs, current: String, pick: Callable) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	box.add_child(g)
	for id in p_defs.listed("formations"):
		var fid: String = id
		var on := fid == current
		var b := Button.new()
		b.name = "Formation_" + fid
		b.toggle_mode = true
		b.set_pressed_no_signal(on)
		b.focus_mode = Control.FOCUS_NONE
		b.text = ""
		b.tooltip_text = String(p_defs.get_def("formations", fid).label)
		b.set_meta("formation", fid)
		b.custom_minimum_size = Vector2(0, 92)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): pick.call(fid))
		var lit_box := StyleBoxFlat.new()   # chosen: parchment with an ember edge (the marks keep their colours)
		lit_box.bg_color = Palette.PANEL
		lit_box.border_color = Palette.HEARTH
		lit_box.set_border_width_all(3)
		lit_box.set_corner_radius_all(4)
		for st in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, lit_box)
		var inner := VBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 4
		inner.offset_right = -4
		inner.offset_top = 3
		inner.offset_bottom = -2
		inner.add_theme_constant_override("separation", 0)
		var pic = load("res://view/formation_pic.gd").new(p_defs, fid)
		pic.lit = on
		pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pic.custom_minimum_size = Vector2(40, 52)
		inner.add_child(pic)
		var l := UI.label(String(p_defs.get_def("formations", fid).label), 12, Palette.HEARTH if on else Palette.TEXT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(l)
		b.add_child(inner)
		g.add_child(b)
	if p_defs.has("formations", current):
		var say := UI.label(PlainNotes.of(String(p_defs.get_def("formations", current).get("notes", ""))), 13, Palette.MUTED)
		say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		say.name = "FormationWords"
		box.add_child(say)
	return box


## The legend: a mark and a word for each role.
static func legend() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 10)
	for pair in [["guard", "hold"], ["attack", "go in"], ["caster", "magic"], ["ranged", "bow"], ["weak", "kept safe"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		var m := _Swatch.new()
		m.role = String(pair[0])
		row.add_child(m)
		var w := UI.label(String(pair[1]), 12, Palette.MUTED)
		w.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(w)
		f.add_child(row)
	return f


class _Swatch extends Control:
	var role := "guard"

	func _init() -> void:
		custom_minimum_size = Vector2(12, 12)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Color = load("res://view/formation_pic.gd").colour(role)
		var p := size / 2.0
		var h := 4.5
		match role:
			"guard":
				draw_rect(Rect2(p - Vector2(h, h), Vector2(h, h) * 2.0), c)
			"attack":
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -h * 1.2), p + Vector2(h, h), p + Vector2(-h, h)]), c)
			"caster":
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -h * 1.15), p + Vector2(h, 0), p + Vector2(0, h * 1.15), p + Vector2(-h, 0)]), c)
			"ranged":
				draw_circle(p, h, c)
			_:
				draw_circle(p, h * 0.7, c)
