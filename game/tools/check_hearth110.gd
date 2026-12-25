extends SceneTree
## 1.1 cook_shut_hut (the designer: "No cooking meat (or other work) at a hut's hearth the player
## isn't allowed into"): Work.shut_hearth. A dwelling's station serves only someone its door is
## open to (Doors.door), the player and villagers alike; the Do list still offers the row, with
## the reason. tests/test_hearth110.py runs it.
##   godot --headless --path game --script res://tools/check_hearth110.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Social := preload("res://sim/systems/social.gd")
const Work := preload("res://sim/systems/work.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Tiers := preload("res://sim/systems/tiers.gd")

const BREE_HUT := Vector2i(206, 113)

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["the_player_cant_cook_at_a_strangers_hearth", "the_do_list_offers_it_with_the_reason",
			"regard_opens_the_hearth", "a_villager_from_elsewhere_cant_either", "its_own_people_can",
			"a_campfire_beside_it_still_serves"]:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A fresh world on a spring morning, Brackenford's people thinking nothing of the player, Bree's
## hut fire lit, and `who` (the player unless named) standing west of its door with raw meat.
func _world(who := "") -> Array:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.passer = {"place": "brackenford", "settled": true}
	w.far = {}
	w.time = 3 * Clock.DAY + 10 * Clock.HOUR
	var pc := w.pc_entity()
	for m in Doors.members(w, "brackenford"):
		w.opinions[Vector2i(m.id, pc.id)] = 0.0
		for b in Social.bonds_between(w, m.id, pc.id):
			Social.end(w, b, "a check")
	var hut := _hut(w)
	hut["fuel"] = 12.0
	var e = pc if who == "" else _who(w, who)
	var r := Doors.rect(defs, hut)
	e.pos = Vector2i(r.position.x - 1, r.position.y + r.size.y / 2)
	e.action = null
	Inventory.add(e.inventory, "raw_meat", 2)
	Tiers.update(w, defs)
	return [w, e, hut]


func _hut(w: World) -> Dictionary:
	for s in w.structures:
		if Doors.is_dwelling(defs, s) and s.pos[0] == BREE_HUT.x and s.pos[1] == BREE_HUT.y:
			return s
	return {}


func _who(w: World, name: String):
	for e in w.living_people():
		if e.name == name:
			return e
	return null


func _why(w: World, e) -> String:
	return String(Work.check(w, defs, e, "cook_meat").why)


func the_player_cant_cook_at_a_strangers_hearth() -> String:
	var got := _world()
	var w: World = got[0]
	if not Doors.is_shut(w, defs, got[2], got[1]):
		return "the door isn't shut to the player (the scene)"
	if Fire.lit_near(w, defs, got[1].pos) != got[2]:
		return "the hut's hearth isn't the fire beside them (the scene)"
	var why := _why(w, got[1])
	if not why.begins_with("Not your hearth"):
		return "cooking at Bree's hut: \"%s\"" % why
	if not why.contains("hut"):
		return "the reason doesn't name the hut: \"%s\"" % why
	return ""


func the_do_list_offers_it_with_the_reason() -> String:
	var got := _world()
	if not Work.placed(got[0], defs, got[1], "cook_meat"):
		return "cooking isn't offered beside the hut at all (the row should show, with why)"
	return ""


func regard_opens_the_hearth() -> String:
	var got := _world()
	var w: World = got[0]
	for m in Doors.members(w, "brackenford"):
		w.opinions[Vector2i(m.id, got[1].id)] = 50.0
	var why := _why(w, got[1])
	return "" if why == "" else "thought well of, still refused: \"%s\"" % why


func a_villager_from_elsewhere_cant_either() -> String:
	var got := _world("Hale")
	var w: World = got[0]
	var hale = got[1]
	if hale == null:
		return "no Hale"
	for m in Doors.members(w, "brackenford"):
		w.opinions[Vector2i(m.id, hale.id)] = 0.0
		for b in Social.bonds_between(w, m.id, hale.id):
			Social.end(w, b, "a check")
	if not Doors.is_shut(w, defs, got[2], hale):
		return "the door isn't shut to Hale (the scene)"
	var why := _why(w, hale)
	return "" if why.begins_with("Not your hearth") else "Hale at Bree's hearth: \"%s\"" % why


func its_own_people_can() -> String:
	var got := _world("Bree")
	if got[1] == null:
		return "no Bree"
	var why := _why(got[0], got[1])
	return "" if why == "" else "Bree at her own hearth: \"%s\"" % why


func a_campfire_beside_it_still_serves() -> String:
	var got := _world()
	var w: World = got[0]
	var e = got[1]
	var fire: Dictionary = w.add_structure(defs, "campfire", e.pos + Vector2i(-1, 0), 6.0)
	if fire.is_empty():
		return "no campfire (the scene)"
	var why := _why(w, e)
	return "" if why == "" else "a lit campfire beside them, still refused: \"%s\"" % why
