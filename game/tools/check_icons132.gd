extends SceneTree
## 1.3.2 (ask `tall_icons`): no building's picture makes its button taller than the words' own height does.
##   godot-4.8 --headless --path game --script res://tools/check_icons132.gd

const Defs := preload("res://sim/defs/defs.gd")
var _frames := 0
var _made := []
var _plain: Button


func _initialize() -> void:
	var defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("FAILED: data errors")
		quit(1)
		return
	var Sheet = load("res://view/sheet.gd")
	var Pictures = load("res://view/pictures.gd")
	var box := VBoxContainer.new()
	box.theme = load("res://view/ui_theme.gd").make()
	root.add_child(box)
	for id in defs.ids("structures"):
		var tex = Pictures.of(defs, "structure:" + id)
		if tex == null:
			continue
		var b := Button.new()
		b.text = "Study"
		Sheet.button_icon(b, tex)
		box.add_child(b)
		_made.append([id, b, tex.get_size()])
	_plain = Button.new()
	_plain.text = "Study"
	Sheet.button_icon(_plain, ImageTexture.create_from_image(Image.create(Sheet.BUTTON_ICON, Sheet.BUTTON_ICON, false, Image.FORMAT_RGBA8)))
	box.add_child(_plain)


func _process(_d: float) -> bool:
	_frames += 1
	if _plain == null:
		print("FAILED: the buttons were not made")
		quit(1)
		return true
	if _frames < 3:
		return false
	var most := _plain.get_combined_minimum_size().y
	var bad := []
	for m in _made:
		var h: float = (m[1] as Button).get_combined_minimum_size().y
		if h > most + 0.5:
			bad.append("%s %d px (picture %s)" % [m[0], int(h), m[2]])
	print("  %d buildings' buttons, a square picture's is %d px" % [_made.size(), int(most)])
	print("ALL PASS" if bad.is_empty() and _made.size() > 20 else "FAILED: taller than usual: " + ", ".join(bad))
	quit(0 if bad.is_empty() and _made.size() > 20 else 1)
	return true
