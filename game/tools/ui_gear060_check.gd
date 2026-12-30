extends SceneTree
## 0.60 on the real screen, headless: a gear tile's grade is a glow round its frame (green good,
## blue-violet fine, none plain) and no longer two diamonds; its armour a shield a point along the
## bottom, its warmth a flame about every 3 (rounded, at least one, at most five); a weapon keeps
## its dice in the corner; a tap still gives the exact numbers; a stranger's clothes show no
## flames; the trade table's tiles the same; Help has the key; nothing on the sheet or the HUD
## runs past the screen's edge.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_gear060_check.gd -- --world-dir /abs/dir
## Any world: an empty dir founds one; a player's world.json in it is loaded. With a display
## (xvfb-run -a -s "-screen 0 540x1260x24" godot --path game --resolution 540x1260 --script
## res://tools/ui_gear060_check.gd -- --world-dir /abs/dir --no-new-world --no-title --shots /abs/out)
## it saves the Pack as the world has it (pack_as_is.png) and with the check's gear (pack_gear.png).
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const R := preload("res://tools/ui_rows065.gd")
const Marks := preload("res://view/gear_marks.gd")
const Help := preload("res://view/help.gd")

var m
var n := 0
var failed := 0
var shots := ""
var cap_armour := 1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[args.find("--shots") + 1] if args.find("--shots") >= 0 else ""
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	var w = m.world
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			m._pack_tab = "pack"
			m._open_pack()
		12:
			_shot("pack_as_is")
			m.sheet.close()
			_rules()
			var pc = w.pc_entity()
			for s in pc.inventory.duplicate():
				w.ledger_change(String(s.item), -int(s.qty))
			pc.inventory.clear()
			var cap: Dictionary = m.defs.get_def("items", "iron_cap")
			cap_armour = int(cap.get("armour", 1))
			cap["armour"] = 2   # (no armour-2 piece in the data yet: the cap stands in for one)
			for it in [["quilted_jerkin", 2], ["wool_cloak", 1], ["iron_cap", 0], ["felt_boots", 0], ["wool_mittens", 0], ["peasant_clothes", 0], ["spear", 1], ["shield", 0], ["drop_spindle", 1]]:
				Inventory.add(pc.inventory, it[0], 1, 0.0, it[1])
				w.ledger_change(it[0], 1)
			pc.stance = {"intent": "defensive", "method": "melee"}
			m._pack_tab = "pack"
			m._open_pack()
			R.open_fold(m.sheet, "Equipped")   # 0.65 (phase 2): worn and in hand are the Equipped fold's rows, each its tile
		20:
			_shot("pack_gear")
			_pack()
			_elsewhere()
			m.sheet.close()
			m.defs.get_def("items", "iron_cap")["armour"] = cap_armour
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


## The rule on its own: flames by warmth, shields past what fits.
func _rules() -> void:
	var got := {}
	for v in [0, 1, 3, 4, 5, 9, 10, 11, 16, 40]:
		got[v] = Marks.flames_for(v)
	check("a flame about every 3 warmth, rounded, at least one, at most five",
			got == {0: 0, 1: 1, 3: 1, 4: 1, 5: 2, 9: 3, 10: 3, 11: 4, 16: 5, 40: 5}, "%s" % [got])
	var many := Marks.of({"armour": 7})
	check("more shields than fit: as many as fit and a +n", int(many.shields) == 3 and int(many.more_shields) == 4 and many.plus.size() == 1, "%s" % [many])
	var tile := Rect2(0, 0, 50, 50)
	var outside := []
	for th in [many, Marks.of({"armour": 3, "warmth": 16}), Marks.of({"armour": 1, "warmth": 11}), Marks.of({"warmth": 16}), Marks.of({"armour": 3})]:
		for d in th.marks:
			if not tile.grow(-1.0).encloses(d[1]):
				outside.append(d)
		for pl in th.plus:
			if pl[1].x + Marks.PLUS_W > 50.0:
				outside.append(pl)
	check("every mark (and +n) lies inside the tile's frame", outside.is_empty(), "%s" % [outside])
	check("three shields, armour's most, fit with no +n", int(Marks.of({"armour": 3}).shields) == 3 and int(Marks.of({"armour": 3}).more_shields) == 0, "")
	var plain := Marks.of({"q": 0})
	check("a plain thing with no armour or warmth: no glow, no marks, the corner where it was",
			int(plain.glow) == 0 and int(plain.rows) == 0 and not bool(plain.corner_top), "%s" % [plain])
	var both := Marks.of({"armour": 3, "warmth": 16})
	check("three shields and five flames don't fit side by side: two rows", int(both.rows) == 2, "%s" % [both])
	check("one shield and four flames sit side by side", int(Marks.of({"armour": 1, "warmth": 11}).rows) == 1, "")
	var src: String = load("res://view/sheet.gd").source_code
	var draw := src.substr(src.find("class Thumb extends Button:"))
	draw = draw.substr(0, draw.find("\n## An action:"))
	check("the tile draws no diamonds", draw != "" and not "draw_colored_polygon" in draw and "Marks.GLOW" in draw, draw.substr(0, 200))


func _pack() -> void:
	var tiles := _thumbs()
	var by := {}
	for t in tiles:
		by[String(t.thing.get("title", ""))] = t
	check("the Pack shows the gear as tiles", by.size() >= 6, "%s" % [by.keys()])
	var want := {   # title: [glow, shields, flames]
		"Fine quilted jerkin": [2, 1, 4],   # 0.62: warmth 10 + 2 for fine: 12; 0.88 changed it: armour 1 (leather is the tough one)
		"Good wool cloak": [1, 0, 4],       # 0.62: 11 + 1: 12
		"Iron cap": [0, 2, 0],
		"Felt boots": [0, 0, 1],            # 2: still one
		"Wool mittens": [0, 0, 1],          # 1: one
		"Shield": [0, 1, 0],                # block 1
	}
	# 0.60.1 (playtest: "remove the 'spare' indicator"): what is only carried isn't among what's worn
	# (0.65: it is in Carried, its own tile on its row, Equip beside it)
	check("the peasant clothes under the jerkin aren't worn: in Carried, not Equipped (no Spare group)", by.has("Peasant clothes") and R.fold_of(m.sheet, by["Peasant clothes"]) == "", "%s" % [by.keys()])
	for title in want:
		var t = by.get(title)
		if t == null:
			check("%s has a tile" % title, false, "%s" % [by.keys()])
			continue
		var mk: Dictionary = t.marks()
		check("%s: %s, %d shield(s), %d flame(s)" % [title, ["no glow", "a green glow", "a blue-violet glow"][want[title][0]], want[title][1], want[title][2]],
				int(mk.glow) == want[title][0] and int(mk.shields) == want[title][1] and int(mk.flames) == want[title][2] and int(mk.diamonds) == 0, "%s" % [mk])
		check("%s: no a1 or +10 in the corner" % title, not String(t.thing.get("badge", "")).begins_with("a") and not String(t.thing.get("badge", "")).begins_with("+"), String(t.thing.get("badge", "")))
	var sp = by.get("Good spear")
	check("the good spear glows green and keeps its dice in the corner", sp != null and int(sp.marks().glow) == 1 and String(sp.thing.get("badge", "")).begins_with("d"),
			"%s" % [sp.thing if sp != null else by.keys()])
	var tl = by.get("Good drop spindle")
	check("the good drop spindle, the tool held, glows green", tl != null and int(tl.marks().glow) == 1 and R.fold_of(m.sheet, tl).begins_with("Equipped"), "%s" % [by.keys()])
	var j = by.get("Fine quilted jerkin")
	check("a tap on the jerkin gives the exact numbers", j != null and String(j.thing.get("body", "")).begins_with("Warmth +12, armour 1, fine."), String(j.thing.get("body", "")).substr(0, 120) if j != null else "")
	if j != null:
		j.pressed.emit()
		var page: String = m.sheet._detail_body.text   # (1.5: the item page)
		check("and its page says so", "12 warmth" in page and "1 armour" in page and "Fine: " in page, page.left(300))
	# nothing past the edge: every tile with its glow inside the screen, the HUD and sheet too
	var width: float = root.get_visible_rect().size.x
	var over := ""
	for t in tiles:
		var r: Rect2 = t.get_global_rect().grow(3.0)
		if r.position.x < -0.5 or r.end.x > width + 0.5:
			over = "%s at %.0f..%.0f of %.0f" % [t.thing.get("title", ""), r.position.x, r.end.x, width]
	for root_c in [m.hud, m.sheet]:
		for c in root_c.find_children("*", "Control", true, false):
			if c.is_visible_in_tree() and not c.get_parent() is ScrollContainer and c.get_global_rect().end.x > width + 1.0:
				over = "%s '%s' ends at %.0f of %.0f" % [c.get_class(), c.get("text") if c.get("text") != null else "", c.get_global_rect().end.x, width]
				break
	check("nothing in the HUD or the Pack runs past the right edge", over == "", over)


## Talk (what a stranger wears: no flames; a friend's: flames) and the trade table.
func _elsewhere() -> void:
	var w = m.world
	var who = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if id != w.pc and e.kind == "person" and e.alive:
			who = e
			break
	if who != null:
		Inventory.add(who.inventory, "quilted_jerkin", 1, 0.0, 2)
		w.ledger_change("quilted_jerkin", 1)
		var far := _find(m._gear_groups(who, false, false), "Fine quilted jerkin")
		var near := _find(m._gear_groups(who, false, true), "Fine quilted jerkin")
		check("a stranger's fine jerkin: the blue-violet glow and its one shield, no flames",   # 0.88 changed it: armour 1 (was 2)
				not far.is_empty() and int(Marks.of(far).glow) == 2 and int(Marks.of(far).shields) == 1 and int(Marks.of(far).flames) == 0, "%s" % [far])
		check("a friend's: its flames too", not near.is_empty() and int(Marks.of(near).flames) == 4, "%s" % [near])
	var tr: Dictionary = m._trade_thing(Inventory.key("wool_cloak", 1), 3)
	var tm := Marks.of(tr)
	check("the trade table's good cloak: green, four flames, its ×3 moved to the top", int(tm.glow) == 1 and int(tm.flames) == 4 and bool(tm.corner_top) and String(tr.badge) == "×3", "%s %s" % [tm, tr.get("badge")])
	var all: String = Help.text("pack", m.defs) + Help.text("clothes", m.defs)
	check("Help's Pack page has the key: glows, shields, flames at about 3",
			"green glow" in all and "blue-violet glow" in all and "a [b]shield[/b] for each point of armour" in all and "a [b]flame[/b] for about 3 warmth" in all, "")


func _find(groups: Array, title: String) -> Dictionary:
	for g in groups:
		for t in g.things:
			if String(t.get("title", "")) == title:
				return t
	return {}


func _thumbs() -> Array:
	var out := []
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.has_method("marks") and nd.get("thing") is Dictionary and not nd.is_queued_for_deletion():
			out.append(nd)
		for c in nd.get_children():
			stack.append(c)
	return out


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is RichTextLabel or nd is Button:
			out.append(String(nd.text))
		for c in nd.get_children():
			stack.append(c)
	return "\n".join(out)
