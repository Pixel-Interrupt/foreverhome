extends SceneTree
## 0.84 (art): the forge's three mockups and the elf-grown glow lamp, in view/tile_art.gd.
##  - the forge draws as it did until the designer's pick is wired in (FORGE_LOOK "");
##  - each of FORGE_LOOKS A, B and C composes at the forge's footprint and rise, is its own
##    picture, differs lit and out, smokes from a chimney inside its picture, and is what the forge
##    becomes when FORGE_LOOK names it (the one-line change);
##  - the glow-lantern is the grown lamp now, a tile above its footprint, lit and spent apart, the
##    globe bright when lit and its light the data's still.
##   godot --headless --path game --script res://tools/check_art084.gd
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_art084.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const TileArt := preload("res://view/tile_art.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_forge_is_as_it_was_till_picked", "each_option_composes_at_the_forge_s_size", "the_options_are_three_pictures",
			"the_pick_is_one_constant", "the_glow_lamp_art_loads", "the_glow_lamp_is_lit_and_spent", "the_lamp_s_light_is_kept"]:
		TileArt._cache.clear()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _forge() -> Dictionary:
	return defs.get_def("structures", "forge")


func the_forge_is_as_it_was_till_picked() -> String:
	if TileArt.FORGE_LOOK != "":
		return ""   # (wired in: the_pick_is_one_constant holds what it draws)
	var now := TileArt.structure(_forge(), true).get_image().get_data()
	if now != TileArt.look_image(TileArt.STRUCTURES.forge, true, true).get_data():
		return "with FORGE_LOOK \"\" the forge isn't STRUCTURES.forge"
	return ""


func each_option_composes_at_the_forge_s_size() -> String:
	var fp: Array = _forge().footprint
	for k in ["A", "B", "C"]:
		if not TileArt.FORGE_LOOKS.has(k):
			return "no option %s" % k
		var r: Dictionary = TileArt.FORGE_LOOKS[k]
		if int(r.size[0]) != int(fp[0]) or int(r.size[1]) != int(fp[1]):
			return "%s is composed for %s, the forge stands on %s" % [k, r.size, fp]
		for p in r.all + r.get("lit", []) + r.get("unlit", []):
			if p[0] is String and p[0] == "draw" and not TileArt.DRAWN.has(String(p[2])):
				return "%s draws %s, which isn't in DRAWN" % [k, p[2]]
		var lit := TileArt.look_image(r, true, true)
		var out := TileArt.look_image(r, false, true)
		var want := Vector2i(int(fp[0]), int(fp[1]) + int(r.get("rise", 0))) * TileArt.TILE
		if lit.get_size() != want or lit.is_invisible():
			return "%s is drawn %s (want %s), or as nothing" % [k, lit.get_size(), want]
		if lit.get_data() == out.get_data():
			return "%s looks the same lit and out" % k
		var c: Vector2i = r.get("chimney", Vector2i(-1, -1))
		if not Rect2i(Vector2i.ZERO, want).has_point(c) or lit.get_pixelv(c).a == 0.0 and lit.get_pixelv(c + Vector2i(0, 1)).a == 0.0:
			return "%s's smoke would leave from %s, off its chimney" % [k, c]
	return ""


func the_options_are_three_pictures() -> String:
	var seen := {hash(TileArt.look_image(TileArt.STRUCTURES.forge, true, true).get_data()): "the forge now"}
	for k in ["A", "B", "C"]:
		var hsh := hash(TileArt.look_image(TileArt.FORGE_LOOKS[k], true, true).get_data())
		if seen.has(hsh):
			return "%s looks just like %s" % [k, seen[hsh]]
		seen[hsh] = k
	return ""


## What `FORGE_LOOK := "B"` would draw: `_structure_look` takes the forge's look from FORGE_LOOKS by
## that constant, so a look of theirs given as the table's is what the map would get.
func the_pick_is_one_constant() -> String:
	var src := FileAccess.get_file_as_string("res://view/tile_art.gd")
	if src.count("\nconst FORGE_LOOK := ") != 1:
		return "FORGE_LOOK isn't one constant line"
	if not src.contains("r = FORGE_LOOKS.get(FORGE_LOOK, r)"):
		return "_structure_look doesn't take the forge's look from FORGE_LOOK"
	if TileArt.FORGE_LOOK != "":
		var r: Dictionary = TileArt.FORGE_LOOKS.get(TileArt.FORGE_LOOK, {})
		if TileArt.structure(_forge(), true).get_image().get_data() != TileArt.look_image(r, true, true).get_data():
			return "FORGE_LOOK %s isn't what the forge draws" % TileArt.FORGE_LOOK
		if TileArt.rise(_forge()) != int(r.get("rise", 0)) or TileArt.chimney(_forge()) != Vector2(r.chimney.x, r.chimney.y - int(r.get("rise", 0)) * 16):
			return "the forge's rise or chimney aren't the pick's"
	return ""


func _lamp() -> Dictionary:
	return defs.get_def("structures", "glow_lantern")


func the_glow_lamp_art_loads() -> String:
	var r: Dictionary = TileArt.STRUCTURES.glow_lantern
	if r.lit != [["draw", Vector2i.ZERO, "glow_lamp_lit"]] or r.unlit != [["draw", Vector2i.ZERO, "glow_lamp"]]:
		return "the glow-lantern isn't drawn as the grown lamp: %s / %s" % [r.lit, r.unlit]
	for name in ["glow_lamp", "glow_lamp_lit"]:
		if not TileArt.DRAWN.has(name):
			return "%s isn't in DRAWN" % name
	var want := Vector2i(16, 16 * (1 + TileArt.rise(_lamp())))
	if TileArt.rise(_lamp()) != 1:
		return "the lamp should stand a tile above its footprint (rise %d)" % TileArt.rise(_lamp())
	for lit in [true, false]:
		var tex := TileArt.structure(_lamp(), lit)
		if tex == null or Vector2i(tex.get_size()) != want or tex.get_image().is_invisible():
			return "the lamp (%s) is drawn %s, want %s" % [lit, tex.get_size() if tex != null else null, want]
	return ""


## Bright, warm pixels (the globe alight) in the upper half only when lit; living wood (browns) and
## a leaf's green in both.
func the_glow_lamp_is_lit_and_spent() -> String:
	var lit := TileArt.structure(_lamp(), true).get_image()
	var out := TileArt.structure(_lamp(), false).get_image()
	if lit.get_data() == out.get_data():
		return "lit and spent look the same"
	var counts := []
	for img in [lit, out]:
		var bright := 0
		var wood := 0
		var leaf := 0
		for y in img.get_height():
			for x in img.get_width():
				var c: Color = img.get_pixel(x, y)
				if c.a < 0.9:
					continue
				if c.v > 0.9 and c.r > c.b and y < 16:
					bright += 1
				if c.r > c.b and c.v < 0.5 and c.s > 0.3:
					wood += 1
				if c.g > c.r and c.g > c.b and c.s > 0.3:
					leaf += 1
		counts.append([bright, wood, leaf])
	if int(counts[0][0]) < 12 or int(counts[1][0]) > 0:
		return "the globe should be bright only when lit (bright pixels lit %d, spent %d)" % [counts[0][0], counts[1][0]]
	for c in counts:
		if int(c[1]) < 20 or int(c[2]) < 2:
			return "the lamp should be living wood with a leaf on it (wood %d, leaf %d)" % [c[1], c[2]]
	return ""


func the_lamp_s_light_is_kept() -> String:
	var d := _lamp()
	if not bool(d.get("lamp", false)) or float(d.get("light_scale", 0.0)) != 3.0 or not d.has("burns"):
		return "the glow-lantern's light in the data changed: %s" % d
	return ""
