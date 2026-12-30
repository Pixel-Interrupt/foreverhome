extends Control
## A round d-pad for the thumb. Touch and hold anywhere on it to walk that way (four
## directions; a tap on the middle opens the map); roll the thumb across
## it and the direction changes without lifting. `direction` is emitted on the first touch
## and whenever the direction changes; `released` when the thumb lifts.
##
## 0.87 (the designer's pick of six mock-ups, "A: Carved oak round"): an end-grain oak slab with
## growth rings and a bark rim, the arrows carved in as grooves with a lit lip, four iron studs and
## the folded parchment map on a raised boss in the middle. Two baked pictures from
## tools/make_dpad.gd: the pad, and what holding the right arm adds (its groove in ember and a faint
## warm tint on that quarter), turned a quarter at a time for the arm held. Drawn only when it
## changes (a press, a roll, a lift: queue_redraw), two or three texture draws; nothing a frame.

signal direction(dir: Vector2i)
signal released
signal centre_tapped   # 0.15: a tap on the middle opens and closes the map

const Palette := preload("res://view/palette.gd")
const PAD_ART := preload("res://art/pad/FH_pad_oak.png")
const PAD_LIT := preload("res://art/pad/FH_pad_oak_lit.png")
const Assets := preload("res://view/assets.gd")

const SIZE := 150.0
const DEAD := 16.0            # radius of the dead zone, px
const BOSS := 15.0            # the map's boss (the art's), ringed in ember while the middle is pressed

var held := false
var dir := Vector2i.ZERO
var _touch := Vector2.ZERO
var _centre := false   # the press began on the middle and hasn't left it


func _ready() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_touch = event.position
			dir = _dir_at(event.position)
			if dir == Vector2i.ZERO:
				_centre = true  # nothing happens until the thumb lifts (the map) or rolls onto an arm (a walk)
			else:
				held = true
				direction.emit(dir)
		elif _centre:
			_centre = false
			centre_tapped.emit()
		elif held:
			held = false
			dir = Vector2i.ZERO
			released.emit()
		accept_event()
		queue_redraw()
	elif event is InputEventMouseMotion and (held or _centre):
		_touch = event.position
		var d := _dir_at(event.position)
		var was := dir
		var was_centre := _centre
		if _centre and d != Vector2i.ZERO:
			_centre = false
			held = true
			dir = d
			direction.emit(dir)
		elif held and d != dir and d != Vector2i.ZERO:  # rolling back over the middle keeps the last direction
			dir = d
			direction.emit(dir)
		accept_event()
		if dir != was or _centre != was_centre:   # (0.87: the picture changes only with the arm)
			queue_redraw()


## 0.79 (the designer: "occasionally I've had the game keep running even though I wasn't pressing
## the dpad"): the thumb let go of in code, its `released` sent if it was held. A touch whose lift
## would never reach the pad (the pad hidden under it, the app sent to the back, the window losing
## focus, the screen told no finger is down: main `_input`) is let go here, so the walk and the
## clock it holds stop.
func release() -> void:
	var was := held
	held = false
	dir = Vector2i.ZERO
	_centre = false
	queue_redraw()
	if was:
		released.emit()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree():
				release()
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			release()


## Four sectors of 90 degrees, one an arm: up, down, left, right and nothing between
## (0.16, playtest: rolling the thumb round the pad turns a corner, as a Game Boy's pad does;
## the diagonals went, and with them the half-turns a rolling thumb used to pass through).
static func _dir_at(p: Vector2) -> Vector2i:
	var v := p - Vector2(SIZE, SIZE) / 2.0
	if v.length() < DEAD:
		return Vector2i.ZERO
	if absf(v.x) >= absf(v.y):
		return Vector2i(1 if v.x > 0.0 else -1, 0)
	return Vector2i(0, 1 if v.y > 0.0 else -1)


## The quarter turns (clockwise, y down) that bring the right arm's overlay onto `d`'s.
static func turns_for(d: Vector2i) -> int:
	match d:
		Vector2i(0, 1):
			return 1
		Vector2i(-1, 0):
			return 2
		Vector2i(0, -1):
			return 3
	return 0


var _pad: Texture2D = Assets.file("pad:oak", PAD_ART.resource_path)   # 1.4: an artist's, if there is one
var _lit: Texture2D = Assets.file("pad:oak_lit", PAD_LIT.resource_path)

func _draw() -> void:
	draw_texture(_pad, Vector2.ZERO)
	var c := Vector2(SIZE, SIZE) / 2.0
	if held and dir != Vector2i.ZERO:
		# the lit arm: the right arm's ember groove and its quarter's tint, turned about the centre
		draw_set_transform(c, turns_for(dir) * PI / 2.0, Vector2.ONE)
		draw_texture(_lit, -c)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _centre:   # the middle pressed: the boss ringed in ember (the map on a lift)
		draw_arc(c, BOSS + 0.5, 0.0, TAU, 48, Palette.HEARTH, 2.0)
