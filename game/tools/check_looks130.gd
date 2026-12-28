extends SceneTree
## 1.3's looks picked by the designer from mockups:
##  - smelter_frame ("Smelter building art looks a bit weird, it needs a wooden frame around the front
##    or something maybe a few mockups"; of three: "C: bloomery"): the smelter is a round stone stack
##    through a timber shed's roof (TileArt.STRUCTURES.smelter, drawn "smelter_c"), a tile taller than
##    its footprint like the forge, the furnace mouth glowing when lit and grey when cold.
## (The pits' look, pit_scar, is check_pits130's.)
## tests/test_looks130.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_looks130.gd [-- <name> ...]

const TileArt := preload("res://view/tile_art.gd")


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["the_smelter_is_the_bloomery"]:
		if not only.is_empty() and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func the_smelter_is_the_bloomery() -> String:
	var look: Dictionary = TileArt.STRUCTURES.get("smelter", {})
	if look.is_empty():
		return "no smelter look"
	var drawn := false
	for part in look.get("all", []):
		if part is Array and part.size() >= 3 and String(part[0]) == "draw" and String(part[2]) == "smelter_c":
			drawn = true
	if not drawn:
		return "the smelter isn't drawn as the bloomery (smelter_c): %s" % str(look.get("all", []))
	if int(look.get("rise", 0)) != 1:
		return "the bloomery rises a tile above its footprint (rise %d)" % int(look.get("rise", 0))
	var lit := TileArt.look_image(look, true, false)
	var cold := TileArt.look_image(look, false, false)
	if lit == null or lit.is_invisible():
		return "the smelter draws nothing"
	if lit.get_height() < 16 * (int(look.size[1]) + 1):
		return "the picture is %d px tall, not a tile above its 2 x 2 footprint" % lit.get_height()
	if lit.get_data() == cold.get_data():
		return "lit and cold look the same: the furnace mouth should glow"
	print("   the smelter: %d x %d px" % [lit.get_width(), lit.get_height()])
	return ""
