extends Control
## 0.79 Here Be Dragons: the loading screen between maps (sim/systems/atlas.gd `cross`). No road and
## no journey card: you walk off the edge, this shows while the map you left is frozen and the next
## is made live (built in full the first time, from its summary; caught up a day at a time if you
## have been there before), then you are at the matching edge of the next map. It shows where you
## are going on the world, what is being done, a bar and, once there is a fair measure of the pace,
## the time left. main.gd runs the crossing on a worker thread and feeds `progress` from it.
## 0.84 (the designer: "Make the 'generating new map' screen more interesting. scroll through some
## anzimus art or something. Use some art we haven't seen before"): over it a strip of Luis Zuno's
## (ansimuz) landscapes not shown anywhere else in the game (`art/lands/`, CREDITS.md), each panned
## slowly across and crossfaded into the next, its credit under it (`ArtStrip`). One picture is loaded
## at a time, two only while one fades into the next; nothing is drawn while the screen is hidden.

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Assets := preload("res://view/assets.gd")
const WorldGrid := preload("res://view/world_grid.gd")

const ETA_AFTER_S := 4.0
const ART := [   # [picture, credit]: landscapes by ansimuz shown nowhere else (art/lands/LICENSE-ansimuz.txt)
	["res://art/lands/town-at-dusk.png", "“Gothicvania Town” · Luis Zuno (ansimuz) · CC0"],
	["res://art/lands/magic-cliffs.png", "“Magic Cliffs” · Luis Zuno (ansimuz) · CC-BY 3.0"],
	["res://art/lands/mountain-dusk.png", "“Mountain at Dusk” · Luis Zuno (ansimuz) · CC0"],
]
const ART_H := 150          # the strip's height (UI.px)
const PIECE_S := 18.0       # seconds a picture is panned across before the next fades in
const FADE_S := 2.5         # seconds of the crossfade
static var _first_piece := 0   # the next crossing begins with the next picture


## The strip: one picture at the strip's height, panned from its left edge to its right over PIECE_S,
## then the next fades in over it from its own left edge. `piece` and `credit` for the checks.
class ArtStrip extends Control:
	var piece := -1
	var credit: Label
	var shown: Array = []      # the pictures drawn this showing, in order (indices into ART)
	var _tex: Texture2D = null
	var _next: Texture2D = null
	var _t := 0.0              # seconds into this picture
	var _fade := -1.0          # seconds into a crossfade, else -1

	func _init() -> void:
		clip_contents = true
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func start(first: int) -> void:
		shown = []
		_show(first)
		_next = null
		_fade = -1.0
		set_process(true)

	func stop() -> void:
		set_process(false)
		_tex = null
		_next = null

	func _show(i: int) -> void:
		piece = posmod(i, ART.size())
		_tex = Assets.scene(String(ART[piece][0]))
		_t = 0.0
		shown.append(piece)
		if credit != null:
			credit.text = String(ART[piece][1])

	func _process(delta: float) -> void:
		_t += delta
		if _fade >= 0.0:
			_fade += delta
			if _fade >= FADE_S:
				_fade = -1.0
				_show(piece + 1)   # (the cache's own: `_next` holds it until here)
				_t = FADE_S   # (it has been panning since it began to fade in)
				_next = null   # (the old picture let go with `_tex`: one in memory again)
		elif _t >= PIECE_S:
			_fade = 0.0
			_next = Assets.scene(String(ART[posmod(piece + 1, ART.size())][0]))
		queue_redraw()

	func _wide(t: Texture2D) -> float:
		return t.get_width() * size.y / maxf(1.0, t.get_height())

	func _x(t: Texture2D, secs: float) -> float:
		var travel := maxf(0.0, _wide(t) - size.x)
		return -travel * clampf(secs / (PIECE_S + FADE_S), 0.0, 1.0)

	func _draw() -> void:
		if _tex == null or size.y <= 0.0:
			return
		draw_texture_rect(_tex, Rect2(Vector2(_x(_tex, _t), 0), Vector2(_wide(_tex), size.y)), false)
		if _next != null and _fade >= 0.0:
			var a := clampf(_fade / FADE_S, 0.0, 1.0)
			draw_texture_rect(_next, Rect2(Vector2(_x(_next, _fade), 0), Vector2(_wide(_next), size.y)), false, Color(1, 1, 1, a))

var grid: WorldGrid
var _head: Label
var _stage: Label
var _eta: Label
var _bar: ProgressBar
var _note: Label
var _began_ms := 0
var _cu_began_ms := 0
var _stage_was := ""
var land := ""                  # the land being gone to
var art: ArtStrip               # 0.84: ansimuz's landscapes
var stage_words := ""           # what the screen says now (the checks read it)


func build(insets: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Palette.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", int(60 + insets.x))
	margin.add_theme_constant_override("margin_bottom", int(20 + insets.y))
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)
	_head = UI.label("", 26, Palette.HEARTH)
	_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_head)
	var art_box := VBoxContainer.new()
	art_box.add_theme_constant_override("separation", 2)
	art = ArtStrip.new()
	art.custom_minimum_size = Vector2(0, UI.px(ART_H))
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_box.add_child(art)
	art.credit = UI.label("", 11, Palette.MUTED)
	art.credit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	art.credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	art_box.add_child(art.credit)
	box.add_child(art_box)
	grid = WorldGrid.new()
	grid.custom_minimum_size = Vector2(UI.px(220), 0)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(UI.panel("The world", grid))
	_stage = UI.label("", 17, Palette.TEXT)
	_stage.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_stage)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 8)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Palette.HEARTH
	_bar.add_theme_stylebox_override("fill", fill)
	var track := StyleBoxFlat.new()
	track.bg_color = Palette.BORDER
	_bar.add_theme_stylebox_override("background", track)
	box.add_child(_bar)
	_eta = UI.label("", 13, Palette.MUTED)
	box.add_child(_eta)
	_note = UI.label("", 14, Palette.MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_note)
	hide()


## Opens for a crossing from the live map toward `to` (`dir_words` east, west, north, south).
func begin(atlas: Dictionary, from: String, to_key: String, home: String, dir_words: String, first_time: bool, with_n: int, lived := "last year") -> void:
	land = String(atlas.get("maps", {}).get(to_key, {}).get("name", ""))
	_head.text = "Going %s to %s" % [dir_words, land] if land != "" else "Going %s" % dir_words
	grid.show_atlas(atlas, from, home, to_key)
	_bar.max_value = 1
	_bar.value = 0
	_eta.text = ""
	var who := "" if with_n <= 0 else (" %d of yours come with you." % with_n if with_n > 1 else " One of yours comes with you.")
	_note.text = ("You have never been this way: the land is being made, and its %s lived, so it has fields, graves, and stories of its own. Once only." % lived if first_time
			else "You have been here before. Everything there has gone on as it would have, and you'll hear what happened.") \
			+ " The land you leave stays just as it is until you come back." + who
	_began_ms = Time.get_ticks_msec()
	_cu_began_ms = 0
	_stage_was = ""
	progress("freeze", 0, 1)
	art.start(_first_piece)
	_first_piece = posmod(_first_piece + 1, ART.size())
	show()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() and art != null:
		art.stop()   # (the pictures let go once the crossing is done)


## From the worker's word: the stage and how far into it.
func progress(stage: String, done: int, total: int) -> void:
	match stage:
		"freeze":
			stage_words = "Leaving everything here as it is..."
		"build":
			stage_words = "Making the land: its rivers, woods, and villages..."
		"catch_up":
			stage_words = "Its days go by: day %d of %d." % [done, total]
		"arrive":
			stage_words = "Arriving..."
		_:
			stage_words = stage
	_stage.text = stage_words
	if stage == "catch_up":
		if _stage_was != "catch_up":
			_cu_began_ms = Time.get_ticks_msec()
		_bar.max_value = maxi(1, total)
		_bar.value = done
		var s := (Time.get_ticks_msec() - _cu_began_ms) / 1000.0
		if s >= ETA_AFTER_S and done > 0 and done < total:
			var left := s / done * (total - done)
			_eta.text = "About %s left." % (("%d minutes" % ceili(left / 60.0)) if left >= 90.0 else ("%d seconds" % maxi(5, roundi(left / 5.0) * 5)))
		elif done >= total:
			_eta.text = ""
	else:
		_bar.max_value = 1
		_bar.value = 1 if stage == "arrive" else 0
	_stage_was = stage
