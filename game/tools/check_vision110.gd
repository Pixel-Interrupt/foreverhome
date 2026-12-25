extends SceneTree
## 1.1 (the designer's notes on the vision mockups, 2026-12-24): the singing grove by night at its
## cairn (vision_grove_night), Stonebarrow's watchtower bottom left (vision_stonebarrow_tower),
## Barleyford's hens in a pen of their own up top (vision_barleyford_hens), and the overdue tend drop
## blue, not ember (tend_icon_blue). sim/systems/vision.gd, view/map_fx.gd.
##   godot --headless --path game --script res://tools/check_vision110.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Vision := preload("res://sim/systems/vision.gd")
const MapFx := preload("res://view/map_fx.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-24T00:00:00Z"

var defs
var _real: World


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["the_grove_is_sung_by_night_at_its_cairn", "stonebarrow_keeps_a_tower_bottom_left",
			"barleyfords_hens_are_penned_up_top", "an_overdue_tend_drop_is_blue"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func real() -> World:
	if _real == null:
		_real = World.new()
		_real.found(defs, 7, UTC, true, {"pc": {"name": "Ashlin", "colour": "#3a6ea5", "hair": "2:1", "skin": 3}})
		_real._defs = defs
	return _real


func _of_type(w: World, type: String) -> Array:
	var out := []
	for s in w.structures:
		if String(s.type) == type:
			out.append(s)
	return out


func _p(s) -> Vector2i:
	return Vector2i(int(s.pos[0]), int(s.pos[1])) if s.pos is Array else s.pos


## The bounding box of a scene's buildings (piles, fields, and paths left out): [min, max].
func _village_box(w: World) -> Array:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-1, -1)
	for s in w.structures:
		if String(s.type) in ["pile", "field"]:
			continue
		var q := _p(s)
		lo = Vector2i(mini(lo.x, q.x), mini(lo.y, q.y))
		hi = Vector2i(maxi(hi.x, q.x), maxi(hi.y, q.y))
	return [lo, hi]


func the_grove_is_sung_by_night_at_its_cairn() -> String:
	var sc := Vision.build(defs, real(), "oaksong", UTC)
	if sc.is_empty():
		return "(no oaksong scene)"
	var w: World = sc.world
	var h := Clock.hour(w.time)
	if not (h >= 22 or h < 4):
		return "the grove should be sung by night (it is %02d:00)" % h
	if _of_type(w, "cairn").is_empty():
		return "the grove should have its old cairn"
	if not "night" in Vision.caption("oaksong"):
		return "the caption should say it is night: " + Vision.caption("oaksong")
	return ""


func stonebarrow_keeps_a_tower_bottom_left() -> String:
	var sc := Vision.build(defs, real(), "smiths", UTC)
	if sc.is_empty():
		return "(no smiths scene)"
	var w: World = sc.world
	var towers := _of_type(w, "stone_watchtower")
	if towers.size() < 2:
		return "Stonebarrow should keep two watchtowers (%d)" % towers.size()
	var box := _village_box(w)
	var mid: Vector2i = (box[0] + box[1]) / 2
	for t in towers:
		if _p(t).x < mid.x and _p(t).y > mid.y:
			return ""
	return "one tower should stand bottom left of the town (%s, the town %s to %s)" % [towers.map(func(t): return _p(t)), box[0], box[1]]


func barleyfords_hens_are_penned_up_top() -> String:
	var sc := Vision.build(defs, real(), "farmers", UTC)
	if sc.is_empty():
		return "(no farmers scene)"
	var w: World = sc.world
	var pens := _of_type(w, "pen")
	if pens.size() < 2:
		return "the hens should have a pen of their own (%d pens)" % pens.size()
	pens.sort_custom(func(a, b): return _p(a).y < _p(b).y)
	var top: Vector2i = _p(pens[0])
	var goats := []
	var hens := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "animal" and String(e.animal) == "goat":
			goats.append(e.pos)
		elif e.kind == "animal" and String(e.animal) == "hen":
			hens.append(e.pos)
	if hens.size() < 2:
		return "(the scene's hens: %s)" % [hens]
	var box := _village_box(w)
	for p in hens:
		if maxi(absi(p.x - top.x), absi(p.y - top.y)) > 4:
			return "the hens should be by the top pen (%s), not at %s" % [top, p]
		if p.y > (box[0].y + box[1].y) / 2:
			return "the hens' pen should be up top (%s, the village %s to %s)" % [p, box[0], box[1]]
	for g in goats:
		if maxi(absi(g.x - top.x), absi(g.y - top.y)) <= 2:
			return "the goats should be in the other pen (%s)" % g
	return ""


func an_overdue_tend_drop_is_blue() -> String:
	var c: Color = MapFx.DROP_LATE
	if not (c.b > c.r + 0.3 and c.b > c.g + 0.3):
		return "the overdue drop should be blue, not ember: %s" % c
	var due: Color = MapFx.DROP_WATER
	if c.v >= due.v:
		return "and a deeper blue than the drop when it is due (%s against %s)" % [c, due]
	return ""
