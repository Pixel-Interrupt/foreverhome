extends SceneTree
## 0.88 (playtest: "If I'm standing on the storehouse but adjacent to the hut, and I hit pack, I get
## the hut store. I should get the storehouse store"): Commands.store_near gives the store you stand
## on before one beside you; standing beside two and on neither, the first in the world's order.
## tests/test_store088.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["the_store_underfoot_comes_first"]:
		if only.size() > 0 and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func the_store_underfoot_comes_first() -> String:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	var hut = null
	for s in w.structures:
		if String(s.type) == "hut" and s.has("storage"):
			hut = s
			break
	if hut == null:
		return "no hut with a store in a fresh world"
	var hfp: Array = defs.get_def("structures", "hut").footprint
	var at := Vector2i(int(hut.pos[0]) + int(hfp[0]), int(hut.pos[1]))   # just east of the hut, touching it
	var house: Dictionary = w.add_structure(defs, "storehouse", at)
	if not house.has("storage"):
		return "a storehouse has no store"
	var got = Commands.store_near(w, defs, at)
	if got == null or int(got.id) != int(house.id):
		return "on the storehouse beside the hut, got %s" % (String(got.type) if got != null else "nothing")
	var inside := Vector2i(int(hut.pos[0]), int(hut.pos[1]))
	got = Commands.store_near(w, defs, inside)
	if got == null or int(got.id) != int(hut.id):
		return "in the hut, got %s" % (String(got.type) if got != null else "nothing")
	var sfp: Array = defs.get_def("structures", "storehouse").footprint
	var above := at + Vector2i(0, -1)   # beside both, on neither (if no other store is there)
	if not Rect2i(int(hut.pos[0]), int(hut.pos[1]), int(hfp[0]), int(hfp[1])).has_point(above) and sfp.size() == 2:
		got = Commands.store_near(w, defs, above)
		if got == null or int(got.id) != int(hut.id):
			return "beside both, the first in the world's order should win: got %s" % (String(got.type) if got != null else "nothing")
	return ""
