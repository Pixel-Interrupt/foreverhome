extends SceneTree
## 0.65: pictures for spells, stats and needs (playtest: "let's find better icons for the spells.
## Those are thin and hard to see, and all look very similar"). Every spell in the data has a
## picture of its own (art/spells, drawn by tools/make_ui_icons.gd) and `Pictures.of` shows it;
## no two spell pictures look alike, nor two stat pictures (check_icons0621's coarse grid: a
## recolour too faint for a phone fails as surely as a copy); every stat and need the rows ask
## for has one; and a spell with no picture (a new one) still gets a bold one of its own type.
## tests/test_spell_icons065.py runs it. Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_spell_icons065.gd

const Defs := preload("res://sim/defs/defs.gd")
const Pictures := preload("res://view/pictures.gd")
const MakeIcons := preload("res://tools/make_ui_icons.gd")

## Cells of the 17 x 17 grid that must differ between any two pictures of one set (as icons0621).
const MIN_CELLS := 10
## What the rows ask for (the lead's list): every one must exist.
const STAT_IDS := ["melee", "ranged", "damage", "two_handed", "armour", "warmth", "time", "range", "block", "tool", "light", "reach",
		"food", "water", "rest", "need_warmth", "belonging", "comfort", "safety", "esteem", "purpose", "mood", "hp"]
## Every effect type and kind the fallback draws a sign for, and one it doesn't know.
const FALLBACK_TYPES := ["bolt", "ward", "warmth", "mend", "knit", "keep", "light", "quicken", "calm", "sight", "art", "raise", "tend",
		"aura", "enchant", "dispel", "something_new"]

var defs: Defs
var failed := 0


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	for name in ["every_spell_has_its_picture", "no_two_spell_pictures_look_alike", "every_stat_has_its_picture",
			"no_two_stat_pictures_look_alike", "a_spell_without_a_picture_gets_one", "the_tool_draws_what_the_check_asks"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func every_spell_has_its_picture() -> String:
	var bad := PackedStringArray()
	for id: String in defs.ids("spells"):
		var path := "res://art/spells/FH_spell_%s.png" % id
		if not ResourceLoader.exists(path):
			bad.append(id + ": no " + path)
			continue
		var tex: Texture2D = Pictures.of(defs, "spell:" + id)
		if tex == null or tex.get_image() == null or tex.resource_path != path:
			bad.append(id + ": Pictures.of doesn't show its picture")
		elif Pictures.of(defs, "spell:" + id) != tex:
			bad.append(id + ": not cached")
	return "; ".join(bad)


func _pngs(dir: String) -> Dictionary:   # name -> the imported picture's image
	var out := {}
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".png"):
			var tex: Texture2D = load(dir.path_join(f))
			out[f.get_basename()] = tex.get_image() if tex != null else null
	return out


func no_two_spell_pictures_look_alike() -> String:
	return _unlike(_pngs("res://art/spells"))


func every_stat_has_its_picture() -> String:
	var bad := PackedStringArray()
	for id: String in STAT_IDS:
		var tex: Texture2D = Pictures.stat(id)
		if tex == null or tex.get_image() == null:
			bad.append(id)
		elif tex.get_image().get_size() != Vector2i(34, 34):
			bad.append(id + " is not 34 x 34")
	if Pictures.stat("no_such_stat") != null:
		bad.append("an unknown stat should have no picture")
	return "" if bad.is_empty() else "missing: " + ", ".join(bad)


func no_two_stat_pictures_look_alike() -> String:
	return _unlike(_pngs("res://art/stats"))


func a_spell_without_a_picture_gets_one() -> String:
	var bad := PackedStringArray()
	var unknown: Texture2D = Pictures.of(defs, "spell:no_such_spell")
	if unknown == null or unknown.get_image() == null or unknown.get_image().get_size() != Vector2i(34, 34):
		bad.append("an unknown spell id has no 34 x 34 picture")
	elif Pictures.of(defs, "spell:no_such_spell") != unknown:
		bad.append("an unknown spell's picture isn't cached")
	if Pictures.spell_fallback(null, "x") == null:
		bad.append("no picture without definitions")
	var spells: Dictionary = defs.by_kind["spells"]
	var images := {}
	for t: String in FALLBACK_TYPES:   # a new spell of each type: kept out of the cache's way by its own id
		var id := "check065_" + t
		spells[id] = {"id": id, "label": t, "kind": "utility", "effect": {"type": t}}
		var tex: Texture2D = Pictures.spell_fallback(defs, id)
		spells.erase(id)
		if tex == null or tex.get_image() == null:
			bad.append(t + ": no picture")
			continue
		var im := tex.get_image()
		var drawn := 0
		for y in 34:
			for x in 34:
				if im.get_pixel(x, y).a > 0.0:
					drawn += 1
		if drawn < 600:   # a bold disc, not a thin ring
			bad.append("%s: only %d pixels drawn" % [t, drawn])
		images[t] = im
	images.erase("something_new")   # the plain star: it may look like nothing in particular
	var alike := _unlike(images, 6)   # one disc, one colour scheme: told apart by the sign alone
	if alike != "":
		bad.append(alike)
	return "; ".join(bad)


func the_tool_draws_what_the_check_asks() -> String:
	var bad := PackedStringArray()
	for id: String in STAT_IDS:
		if not MakeIcons.STATS.has(id):
			bad.append("stat " + id)
	for id: String in defs.ids("spells"):
		if not MakeIcons.SPELL_ICONS.has(id):
			bad.append("spell " + id)
	return "" if bad.is_empty() else "make_ui_icons.gd doesn't draw " + ", ".join(bad)


# --- check_icons0621's likeness ------------------------------------------------------------------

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


func _unlike(images: Dictionary, least := MIN_CELLS) -> String:
	var names: Array = images.keys()
	names.sort()
	var grids := []
	var data := []
	for n: String in names:
		if images[n] == null:
			return n + ": doesn't load"
		var im: Image = images[n].duplicate()
		im.convert(Image.FORMAT_RGBA8)
		data.append(im.get_data())
		grids.append(_grid(im))
	var bad := PackedStringArray()
	var closest := [999, "", ""]
	for i in names.size():
		for j in range(i + 1, names.size()):
			if data[i] == data[j]:
				bad.append("%s and %s are the same picture" % [names[i], names[j]])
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
				closest = [n, names[i], names[j]]
			if n < least:
				bad.append("%s and %s differ in %d cells of 289" % [names[i], names[j], n])
	print("  closest pair: %s and %s, %d cells of 289 differ" % [closest[1], closest[2], closest[0]])
	return "; ".join(bad)
