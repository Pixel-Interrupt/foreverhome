extends SceneTree
## 0.62.1: an icon for every item (playtest: "make sure all items have unique icons - chest
## pieces and cloaks currently share icons and it's confusing af"). Every item names an icon of
## its own; each loads as the screen loads it (UI.icon: the imported texture); no two look alike,
## pixel for pixel and on a coarse 17 x 17 grid of the 34 x 34 picture, so a recolour too faint to
## see on a phone fails as surely as a copy; and the icons folder holds nothing no item uses.
## tests/test_icons0621.py runs it. Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_icons0621.gd

const Defs := preload("res://sim/defs/defs.gd")
const UI := preload("res://view/ui_theme.gd")

## Cells of the 17 x 17 grid that must differ between any two icons (out of 289). Before 0.62.1
## the pack's yellow and orange potion bottles differed in none and cooked fish and its paled
## recolour (dried fish) in 6; now the nearest pair, the fire and the hearthglow idols (one
## figure, a red flame and an amber sun), differ in 12.
const MIN_CELLS := 10

var defs: Defs
var failed := 0


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	for name in ["every_item_has_an_icon_of_its_own", "every_icon_loads", "no_two_icons_look_alike", "the_folder_holds_only_item_icons"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func every_item_has_an_icon_of_its_own() -> String:
	var by_icon := {}
	var bad := PackedStringArray()
	for id: String in defs.ids("items"):
		var icon := String(defs.get_def("items", id).get("icon", ""))
		if icon == "":
			bad.append(id + " has no icon")
			continue
		if by_icon.has(icon):
			bad.append("%s shares %s with %s" % [id, icon, by_icon[icon]])
		by_icon[icon] = id
	return "; ".join(bad)


func every_icon_loads() -> String:
	var bad := PackedStringArray()
	for id: String in defs.ids("items"):
		var tex: Texture2D = UI.icon(defs, id)
		if tex == null or tex.get_image() == null:
			bad.append("%s (%s)" % [id, defs.get_def("items", id).get("icon", "")])
	return "" if bad.is_empty() else "no texture: " + ", ".join(bad)


func _grid(img: Image) -> PackedColorArray:   # the picture as 17 x 17 cells, each the mean of its 2 x 2
	var im: Image = img.duplicate()
	im.convert(Image.FORMAT_RGBA8)
	if im.get_size() != Vector2i(34, 34):
		im.resize(34, 34, Image.INTERPOLATE_NEAREST)
	var out := PackedColorArray()
	for y in 17:
		for x in 17:
			var c := Color(0, 0, 0, 0)
			for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var p := im.get_pixel(x * 2 + d.x, y * 2 + d.y)
				c += Color(p.r * p.a, p.g * p.a, p.b * p.a, p.a)   # over nothing: what isn't drawn counts as dark
			out.append(c / 4.0)
	return out


func no_two_icons_look_alike() -> String:
	var ids: Array = defs.ids("items")
	var data := []
	var grids := []
	for id: String in ids:
		var tex: Texture2D = UI.icon(defs, id)
		if tex == null:
			return "%s: no texture (every_icon_loads)" % id
		var im := tex.get_image()
		im.convert(Image.FORMAT_RGBA8)
		data.append(im.get_data())
		grids.append(_grid(im))
	var bad := PackedStringArray()
	var closest := [999, "", ""]
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if data[i] == data[j]:
				bad.append("%s and %s are the same picture" % [ids[i], ids[j]])
				continue
			var a: PackedColorArray = grids[i]
			var b: PackedColorArray = grids[j]
			var n := 0
			for k in a.size():
				var ca := a[k]
				var cb := b[k]
				if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.3 or absf(ca.a - cb.a) > 0.5:
					n += 1
			if n < closest[0]:
				closest = [n, ids[i], ids[j]]
			if n < MIN_CELLS:
				bad.append("%s and %s differ in %d cells of 289" % [ids[i], ids[j], n])
	print("  closest pair: %s and %s, %d cells of 289 differ" % [closest[1], closest[2], closest[0]])
	return "; ".join(bad)


func the_folder_holds_only_item_icons() -> String:
	var used := {}
	for id: String in defs.ids("items"):
		used[String(defs.get_def("items", id).get("icon", ""))] = true
	var stray := PackedStringArray()
	for f in DirAccess.get_files_at("res://art/icons"):
		if f.ends_with(".png") and not used.has(f.get_basename()):
			stray.append(f)
	return "" if stray.is_empty() else "no item uses " + ", ".join(stray)
