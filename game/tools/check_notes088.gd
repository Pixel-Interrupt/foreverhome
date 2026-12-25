extends SceneTree
## 0.88 playtest notes (2026-12-13), the lead's fixes: an overloaded trader can still trade (a load
## off their pack makes room for what comes back), and an omen close by is "overhead", not "to the
## here". tests/test_notes088.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const AimText := preload("res://view/aim_text.gd")
const Codec := preload("res://sim/save/codec.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["an_overloaded_trader_still_trades", "an_omen_close_by_is_overhead", "old_preserves_keep_their_share"]:
		if only.size() > 0 and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	return w


## (playtest: "Kester the trader from hearthfold turned up overloaded and I can't trade with them at
## all, whatever I do it says they can't take all that")
func an_overloaded_trader_still_trades() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var t = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id:
			t = e
			break
	if t == null:
		return "nobody but the player"
	t.pos = Vector2i(int(pc.pos.x) + 60, int(pc.pos.y) + 40)   # out in the open, away from any store of theirs
	if Trade.at_home(w, t):
		return "the trader stands at home: the check wants them on the road"
	t.inventory.clear()
	var lim := Inventory.carry_limit(defs, t)
	var stone_w := float(defs.get_def("items", "stone").weight)
	Inventory.add(t.inventory, "stone", int(ceil((lim + 6.0) / stone_w)))   # over what they can carry
	var berry_w := float(defs.get_def("items", "berries").weight)
	var give := {"berries": 1}
	if not Trade._destinations(w, defs, t, give).is_empty():
		return "overloaded, they took more with nothing leaving the pack"
	var k := int(ceil(berry_w / stone_w))
	if Trade._destinations(w, defs, t, give, false, {"stone": k}).is_empty():
		return "a stone off their pack for a berry: still 'can't take all that'"
	var before := Inventory.weight(defs, t.inventory)
	if Trade._destinations(w, defs, t, {"berries": int(ceil((stone_w * k + 5.0) / berry_w))}, false, {"stone": k}).size() > 0 and before > lim:
		return "they took a load that left them heavier than before, over their limit"
	return ""


## (playtest: "'A hawk circles over to the here where Briony is' maybe make that circles overhead")
func an_omen_close_by_is_overhead() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var near := {"kind": "omen", "data": {"sign": "hawk", "what": "person", "name": "Briony", "x": int(pc.pos.x) + 1, "y": int(pc.pos.y)}}
	var t := AimText.omen(w, near)
	if t.find("the here") >= 0 or t.find("overhead") < 0 or t.find("Briony") < 0:
		return "close by: '%s'" % t
	var far := {"kind": "omen", "data": {"sign": "hawk", "what": "person", "name": "Briony", "x": int(pc.pos.x) + 20, "y": int(pc.pos.y)}}
	t = AimText.omen(w, far)
	if t.find("to the east") < 0:
		return "twenty tiles east: '%s'" % t
	for what in ["cache", "site", "village", "land", "almanac"]:
		t = AimText.omen(w, {"kind": "omen", "data": {"sign": "glint", "what": what, "x": int(pc.pos.x), "y": int(pc.pos.y)}})
		if t.find("the here") >= 0:
			return "%s close by: '%s'" % [what, t]
	return ""


## A smoked fish half-way through the old keeping time (2880 h) is half-way through the new (720 h)
## after an old save loads; a 0.88 save is left alone.
func old_preserves_keep_their_share() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.inventory.clear()
	Inventory.add(pc.inventory, "smoked_fish", 3, 1440.0)
	Inventory.add(pc.inventory, "salted_meat", 2, 900.0)
	var old := Codec.to_dict(w, defs, "0.87.0")
	old.erase("keep088")   # (as an 0.87 build wrote it)
	var r = Codec.from_dict(JSON.parse_string(JSON.stringify(old)), defs)
	if r.world == null:
		return "the old save didn't load: %s" % r.error
	var got := {}
	for st in r.world.pc_entity().inventory:
		got[String(st.item)] = float(st.spoil)
	if absf(float(got.get("smoked_fish", -1.0)) - 360.0) > 0.5 or absf(float(got.get("salted_meat", -1.0)) - 225.0) > 0.5:
		return "after an 0.87 save: %s (want smoked fish 360, salted meat 225)" % [got]
	r = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(r.world, defs, "0.87.0"))), defs)
	for st in r.world.pc_entity().inventory:
		if String(st.item) == "smoked_fish" and absf(float(st.spoil) - 360.0) > 0.5:
			return "a second save moved it again: %s" % st.spoil
	return ""
