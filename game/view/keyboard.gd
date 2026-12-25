extends RefCounted
## 0.64 (playtest: "Keyboard obscures name when typing cat name"): the phone's on-screen
## keyboard, in the screen's own units. Android draws it over the bottom of the window and tells
## Godot its height in the window's pixels; a sheet over the foot of the screen (the cat's name,
## a village's) sat under it. Whatever has a line to type in lifts itself by this much while the
## line has the focus: the sheets (view/sheet.gd), the new world's pages, Help.
##
## the dev PC has no keyboard: a tool sets `fake` to a height (screen units) and every screen acts as
## if one were up while a line has the focus (tools/ui_small064_check.gd).

static var fake := -1.0


## How much of the bottom of the screen the keyboard covers now (0 with none up), in the
## viewport's units (411 x 888 or so on the phone, whatever the window's pixels).
static func height(vp: Viewport) -> float:
	if fake >= 0.0:
		return fake
	if vp == null or not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return 0.0
	var kh := float(DisplayServer.virtual_keyboard_get_height())
	var win := float(DisplayServer.window_get_size().y)
	if kh <= 0.0 or win <= 0.0:
		return 0.0
	return kh * vp.get_visible_rect().size.y / win


## Whether a line to type in has the focus under `owner` (the sheet's panel, a screen).
static func typing_in(owner: Control) -> Control:
	if owner == null or not owner.is_visible_in_tree():
		return null
	var f := owner.get_viewport().gui_get_focus_owner()
	if f != null and (f is LineEdit or f is TextEdit) and owner.is_ancestor_of(f):
		return f
	return null
