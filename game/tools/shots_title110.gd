extends SceneTree
## 1.1 (tap_to_continue; the designer: "tap anywhere to continue on the first loading screen needs to
## be more attention grabbing, having both tap to continue and loading in the same colour can make it
## confusing. Maybe tap to continue is a green or blue? Maybe do some mockups"): the title as it
## stands and three styles of its prompt, each while the game loads behind it and once it is ready.
## The styles are put on the title's own prompt from here: nothing in the game changes for a mockup.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 1080x2334 \
##       --script res://tools/shots_title110.gd -- --out <dir>

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const TitleScript := preload("res://view/title_screen.gd")

const STYLES := ["now", "green", "pill", "after"]
const STATES := ["loading", "ready"]

var out := ""
var jobs: Array = []
var title = null
var frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--out")
	out = args[i + 1] if i >= 0 and i + 1 < args.size() else "user://"
	for s in STYLES:
		for st in STATES:
			jobs.append([s, st])
	_next()


func _next() -> void:
	if title != null:
		title.queue_free()
		title = null
	if jobs.is_empty():
		quit(0)
		return
	var j: Array = jobs.pop_front()
	title = TitleScript.new()
	title.set_meta("job", j)
	root.add_child(title)
	title.loading = 0.45 if j[1] == "loading" else -1.0
	_style(title, String(j[0]), String(j[1]))
	frames = 0


## The prompt's style. "now": as it stands. "green": leaf green, larger, a stronger pulse. "pill": sky
## blue on a dark wood pill, as a button. "after": no prompt while it loads (the bar says "Loading the
## world", small, in faded parchment), then the prompt in green once the game is ready.
func _style(t, style: String, state: String) -> void:
	var p: Label = t._prompt
	match style:
		"green":
			p.add_theme_color_override("font_color", Palette.ON_MAP_GOOD)
			p.add_theme_font_size_override("font_size", UI.px(21))
			p.add_theme_constant_override("outline_size", 9)
		"pill":
			p.add_theme_color_override("font_color", Palette.ON_MAP_HOME)
			p.add_theme_font_size_override("font_size", UI.px(20))
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(Palette.OUTLINE, 0.78)
			sb.border_color = Palette.ON_MAP_HOME
			sb.set_border_width_all(3)
			sb.set_corner_radius_all(40)
			sb.content_margin_left = 36
			sb.content_margin_right = 36
			sb.content_margin_top = 14
			sb.content_margin_bottom = 14
			p.add_theme_stylebox_override("normal", sb)
			p.anchor_left = 0.5
			p.anchor_right = 0.5
			var w: float = p.get_theme_font("font").get_string_size(p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(20)).x + 72.0
			p.offset_left = -w * 0.5
			p.offset_right = w * 0.5
			p.offset_top = -44
			p.offset_bottom = -44
		"after":
			if state == "loading":
				p.text = "Loading the world"
				p.add_theme_color_override("font_color", Color(Palette.ON_MAP, 0.75))
				p.add_theme_font_size_override("font_size", UI.px(14))
			else:
				p.add_theme_color_override("font_color", Palette.ON_MAP_GOOD)
				p.add_theme_font_size_override("font_size", UI.px(21))
				p.add_theme_constant_override("outline_size", 9)


func _process(_delta: float) -> bool:
	if title == null:
		return false
	frames += 1
	if frames == 36:   # the pulse held at its brightest, so every style is seen at full strength
		title.set_process(false)
		title._prompt.modulate.a = 1.0
	if frames == 40:
		var j: Array = title.get_meta("job")
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(out.path_join("title_%s_%s.png" % [j[0], j[1]]))
		_next()
	return false
