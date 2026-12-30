extends Control
## The title: ansimuz's "Country Side" (CC0, see CREDITS.md) drifting in layers behind the
## name: far hills and cloud, a pine wood, the old tree and the meadow's edge. A tap
## anywhere goes on to the homestead. The art is used as drawn; the drift, the crop of the
## tree and ground from the pack's tileset, and the dusk that creeps in at the right edge
## of the sky are presentation.

signal dismissed

const _SoundScript := preload("res://view/sound.gd")   # 1.0 (title_music)
const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Assets := preload("res://view/assets.gd")
const Trial := preload("res://sim/save/trial.gd")   # 0.98 (npe_switch): a trial start offers the way back

const SCENE_H := 224.0
const TREE := Rect2i(44, 8, 120, 104)    # in the tileset
const GROUND := Rect2i(32, 116, 80, 44)

var _back: Texture2D
var _forest: Texture2D
var _tree: Texture2D
var _ground: Texture2D
var _t := 0.0
var _prompt: Label
var _leaving := false
## 0.49: shown by the loading screen while the game loads behind it (view/boot.gd): a tap
## before it is ready only says so (`waiting`), and the loading screen dismisses the title
## once the game is up.
var hold := false
var waiting := false
## 1.1 (startup_bar): how far the game behind has loaded, 0..1, set by the loading screen each frame
## (view/boot.gd `_track_bar`); -1 for no bar (a title shown again, or main's own). The bar eases
## toward it, never back; once full it fades away (BAR_FADE_S).
var loading := -1.0
var bar_shown := 0.0      # where the bar is drawn now (tools read it)
var bar_alpha := 1.0
const BAR_EASE := 0.9     # of the bar a second, at most, while loading (2.5 once full)
const BAR_FADE_S := 0.4
signal tapped
## 0.98 (npe_switch): while a trial start is played (the real world kept aside), a line says so and a
## button goes back to it (two taps: the title's any-tap is "continue"); main connects `back_pressed`.
signal back_pressed
var back_button: Button
var _trial_line: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_back = Assets.scene("res://art/title/country-platform-back.png")
	_forest = Assets.scene("res://art/title/country-platform-forest.png")
	var sheet: Image = Assets.scene("res://art/title/country-platform-tileset.png").get_image()
	_tree = ImageTexture.create_from_image(sheet.get_region(TREE))
	_ground = ImageTexture.create_from_image(sheet.get_region(GROUND))
	var name_label := _label("Foreverhome", 46, Palette.ON_MAP, 0.13, 700)
	name_label.add_theme_constant_override("outline_size", 12)
	var sub := _label("The village will outlive you.", 16, Palette.ON_MAP, 0.13, 600)   # 0.46: the player, "like a threat"
	sub.offset_top += 62
	_prompt = _label("Tap anywhere to continue", 17, Palette.ON_MAP, 0.60, 600)
	_prompt_style()
	if Trial.active(Trial.world_dir_of_args()):
		_trial_line = _label("A trial start: your own world is kept safe.", 14, Palette.ON_MAP, 0.68, 600)
		back_button = Button.new()
		back_button.text = "Back to my world"
		back_button.theme = UI.make()
		back_button.anchor_left = 0.5
		back_button.anchor_right = 0.5
		back_button.anchor_top = 0.74
		back_button.anchor_bottom = 0.74
		back_button.offset_left = -110
		back_button.offset_right = 110
		back_button.offset_bottom = 52
		back_button.visible = not hold
		back_button.pressed.connect(_back_tapped)
		add_child(back_button)


var _back_armed := 0


func _back_tapped() -> void:
	var now := Time.get_ticks_msec()
	if _back_armed > 0 and now - _back_armed < 3000:
		_back_armed = 0
		back_pressed.emit()
		return
	_back_armed = now
	back_button.text = "Back to my world? Tap again"


func _label(text: String, size: int, colour: Color, at: float, weight: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UI.font(weight))
	l.add_theme_font_size_override("font_size", UI.px(size))
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	l.add_theme_constant_override("outline_size", 6)
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = at
	l.anchor_bottom = at
	add_child(l)
	return l


func _process(delta: float) -> void:
	_t += delta
	if back_button != null:
		back_button.visible = not hold and not _leaving
		if _back_armed > 0 and Time.get_ticks_msec() - _back_armed >= 3000:
			_back_armed = 0
			back_button.text = "Back to my world"
	if _prompt_ready != (not hold):
		_prompt_style()
	_prompt.modulate.a = (0.85 + 0.15 * cos(_t * 2.6)) if _prompt_ready else 1.0
	if loading >= 0.0 and bar_alpha > 0.0:
		bar_shown = move_toward(bar_shown, maxf(bar_shown, loading), delta * (2.5 if loading >= 1.0 else BAR_EASE))
		if bar_shown >= 1.0:
			bar_alpha = maxf(0.0, bar_alpha - delta / BAR_FADE_S)
	queue_redraw()


## 1.1: the loading bar: whether it is on the screen, for the checks.
func bar_visible() -> bool:
	return loading >= 0.0 and bar_alpha > 0.0


## The scene is 224 px tall: scaled by a whole number to fill the height, standing on the
## bottom edge. Each layer tiles sideways and drifts at its own pace.
func _draw() -> void:
	var s := maxf(1.0, ceilf(size.y / SCENE_H))
	_tile(_back, 1.5, s, 0.0)
	_tile(_forest, 5.0, s, 0.0)
	# The old tree stands alone: one to a screen and a half, on the meadow.
	var gh := _ground.get_height() * s
	var span := maxf(size.x * 1.5, _tree.get_width() * s * 2.0)
	# It starts in the middle of the screen (0.20, playtest: the first seconds were bare meadow
	# while it drifted in from off the right edge) and drifts off left; the next follows.
	var tx := (size.x - _tree.get_width() * s) * 0.5 - fposmod(_t * 14.0 * s, span)
	for k in [0, 1, 2]:
		draw_texture_rect(_tree, Rect2(roundf(tx + k * span), size.y - gh * 0.72 - _tree.get_height() * s, _tree.get_width() * s, _tree.get_height() * s), false)
	_tile(_ground, 14.0, s, 0.0)
	if bar_visible():   # 1.1: under the prompt, in the title's parchment and ember
		var bw := roundf(minf(size.x * 0.6, 280.0))
		var r := Rect2(roundf((size.x - bw) * 0.5), roundf(size.y * 0.645), bw, 10.0)
		draw_rect(r.grow(2.0), Color(Palette.OUTLINE, bar_alpha))
		draw_rect(r, Color(Palette.PANEL_HI, bar_alpha))
		draw_rect(Rect2(r.position, Vector2(roundf(r.size.x * clampf(bar_shown, 0.0, 1.0)), r.size.y)), Color(Palette.HEARTH, bar_alpha))
	# The art's credit, drawn rather than laid out: one line, at the bottom, whatever the screen.
	var f := UI.font(400)
	var text := "Art: “Country Side” by ansimuz (CC0)"
	var fs := UI.px(12)
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2(roundf((size.x - tw) * 0.5), size.y - 14.0)
	draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Palette.OUTLINE)
	draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Palette.ON_MAP)
	# 1.0 (title_music; the designer: "the music should be credited down the bottom the same way the
	# art is"): the song playing, on a line above the art's
	var song := music_line()
	if song != "":
		var sw := f.get_string_size(song, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var sat := Vector2(roundf((size.x - sw) * 0.5), at.y - fs - 6.0)
		draw_string_outline(f, sat, song, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Palette.OUTLINE)
		draw_string(f, sat, song, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Palette.ON_MAP)


## 1.0: "Music: “Town Theme RPG” by cynicmusic (CC0)" while a song plays, else "".
static func music_line() -> String:
	var c: Array = _SoundScript.TRACKS.get(_SoundScript.now_playing(), [])
	return "Music: “%s” by %s (%s)" % [c[0], c[1], c[2]] if c.size() >= 3 else ""


func _tile(tex: Texture2D, speed: float, s: float, lift: float) -> void:
	var w := tex.get_width() * s
	var h := tex.get_height() * s
	var x := -fposmod(_t * speed * s, w)
	while x < size.x:
		draw_texture_rect(tex, Rect2(roundf(x), size.y - h - lift, w, h), false)
		x += w


## 1.1 (tap_to_continue; the designer: "tap anywhere to continue on the first loading screen needs to
## be more attention grabbing, having both tap to continue and loading in the same colour can make it
## confusing"; mockup D chosen): while the game loads behind the title, only a small faded line says
## so; once it is ready (the loading bar full and fading), the prompt comes up in green, larger.
var _prompt_ready := false


func _prompt_style() -> void:
	_prompt_ready = not hold
	if _prompt_ready:
		_prompt.text = "Tap anywhere to continue"
		_prompt.add_theme_color_override("font_color", Palette.ON_MAP_GOOD)
		_prompt.add_theme_font_size_override("font_size", UI.px(21))
		_prompt.add_theme_constant_override("outline_size", 9)
	else:
		_prompt.text = "Getting the world ready..." if waiting else "Loading the world"
		_prompt.add_theme_color_override("font_color", Color(Palette.ON_MAP, 0.75))
		_prompt.add_theme_font_size_override("font_size", UI.px(14))
		_prompt.add_theme_constant_override("outline_size", 6)


## The prompt as the player sees it now (for the checks): its words, and whether it is the ready one.
func prompt_state() -> Array:
	return [_prompt.text, _prompt_ready]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		accept_event()
		if hold:
			waiting = true
			_prompt_style()
			tapped.emit()
			return
		dismiss()


func dismiss() -> void:
	if _leaving:
		return
	_leaving = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func():
		dismissed.emit()
		queue_free())
