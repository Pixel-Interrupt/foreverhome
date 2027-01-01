extends SceneTree
## 0.59 (small fixes from the lead's 0.58.0 playtest on the player's phone), on the real screen,
## headless, on any world (an empty dir founds one; the player's day-172 world8 as world.json too):
##  1. names on the map don't run together: a crowd stood about the player (three side by side,
##     two on one tile, one on the player, one below them) shows no two names on one line, none
##     over the player's figure, the player's own name while someone stands on them, a "+n" for
##     any left out; a floater fades the name it rises across; the folded map's village names
##     keep apart; and what a layout costs.
##  2. a far place's band warning only for a refugee, not someone from there who lives here now.
##  3. counts read right ("1 berry", "10 turnips", "1 barley", "1 pole") in the eat toast,
##     recipes and Help.
##  4. a nap's waking has words.
##  5. the thirst hint says what's carried or where water is (never a waterskin).
##  6. Put away names only stores there are.
##  7. the Pack's weapons in hand under their own captions (Melee, Ranged).
##  8. no sling wanted in winter with no thatch to be had (Arms.can_make by season).
##  9. the Do sheet's tabs stay put: from the first frame, after a taller sheet, on another tab.
## 10. Zoom stays in a fight (0.72: an icon in the top bar, beside Menu), and zooms.
## 11. the folded map zooms: + and −, bounded, a pinch (two touch streams), a drag, a double tap.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_fix059_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Help := preload("res://view/help.gd")
const Minimap := preload("res://view/minimap.gd")
const UI := preload("res://view/ui_theme.gd")
const Places := preload("res://sim/systems/places.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")

var m
var n := 0
var failed := 0
var tab_y := []
var wolf


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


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
			_names()
		8:
			_words()
		10:
			m._open_pack()   # a taller sheet first: the Do sheet must not open at its height
		14:
			m._open_do()
		15:
			tab_y.append(_tab_y("Craft"))   # as the first frame drew it
		20:
			tab_y.append(_tab_y("Craft"))
			var b = _tab("Craft")
			if b != null:
				b.pressed.emit()
		26:
			tab_y.append(_tab_y("Craft"))
			m.sheet.close()
		28:
			w.pc_entity().ai["was_at"] = [w.pc_entity().pos.x, w.pc_entity().pos.y]
			w.pc_entity().pos = _bare(w, w.pc_entity().pos)   # out on open grass, where Here has little: the tabs where they were
			m._open_do()
		34:
			tab_y.append(_tab_y("Craft"))
			var ok := tab_y.size() == 4 and tab_y.all(func(y): return y >= 0.0 and absf(y - float(tab_y[0])) <= 1.5)
			check("9: the Do sheet's tabs stay put (first frame, settled, another tab, another opening on open grass)", ok, "%s" % [tab_y])
			m.sheet.close()
			var was: Array = w.pc_entity().ai["was_at"]
			w.pc_entity().pos = Vector2i(int(was[0]), int(was[1]))
			w.pc_entity().ai.erase("was_at")
			m.minimap.toggle()   # 11
		38:
			_minimap()
			m.minimap.toggle()
			var pc = w.pc_entity()
			wolf = Animals.spawn_at(w, m.defs, "wolf", pc.pos + Vector2i(3, 0))   # 10
			Combat.engage(w, m.defs, wolf, pc)
		44:
			var hud = m.hud
			check("10: a fight puts the screen in its fight mode", hud.in_fight_mode(), "")
			# 0.80: the fight's own row of icons has Zoom (the map's row, with its Zoom, is hidden in a fight)
			var zb: Button = hud.fight_zoom_button
			check("10: Zoom stays in a fight (Pack and the pad go)", zb.is_visible_in_tree() and not hud._pack_button.visible and not hud.pad.visible, "")
			var zr: Rect2 = zb.get_global_rect()
			var tr: Rect2 = hud.top_panel.get_global_rect()
			# 0.72 (playtest: "move 'Zoom' to the top menu somewhere (make it a small icon like the
			# minimap is)"): in the top bar beside Menu (0.80: the fight's row: Menu, Zoom, Formation, Stance)
			check("10: up in the top bar beside Menu", tr.encloses(zr) and zr.position.x >= hud.fight_menu_button.get_global_rect().end.x - 1.0,
					"zoom %s top %s" % [zr, tr])
			var zi: int = m.map_view.zoom_index
			zb.pressed.emit()
			check("10: and it zooms", m.map_view.zoom_index != zi, "")
			zb.pressed.emit()
			Combat.leave_combat(w, w.pc_entity())
			Combat.leave_combat(w, wolf)
		48:
			check("10: after the fight Pack is back", m.hud._pack_button.is_visible_in_tree() and m.hud.zoom_button.is_visible_in_tree(), "")
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


# --- 1. names ------------------------------------------------------------------------------------

func _names() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var mv = m.map_view
	var p: Vector2i = pc.pos
	# Everyone stood about the player on open ground near them (the map is walkable or not:
	# the view doesn't mind, nothing runs).
	var spots := [p + Vector2i(-4, -2), p + Vector2i(-4, -1),                 # one over another (the floater)
			p + Vector2i(1, 0), p + Vector2i(2, 0), p + Vector2i(3, 0),           # three side by side
			p,                                                                    # one on the player
			p + Vector2i(0, 3), p + Vector2i(0, 3),                               # two on one tile
			p + Vector2i(0, 1)]                                                   # one just below them
	var people := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if id != w.pc and e.kind == "person" and e.alive and e.pos != null and not e.hostile:
			people.append(e)
	people.sort_custom(func(a, b): return int(a.tier) < int(b.tier) or (a.tier == b.tier and a.id < b.id))
	var used := []
	for i in mini(spots.size(), people.size()):
		var e = people[i]
		e.pos = spots[i]
		e.tier = 1
		e.action = null
		used.append(e)
	check("1: a crowd of %d stood about the player" % used.size(), used.size() >= 7, "%d people" % people.size())
	mv.look_all()   # 0.80.1: set down at once, not walked in (0.79.3 looks at the hidden by turns while the clock runs)
	mv.refresh()
	mv._laid_frame = -100   # (both refreshes in one frame: the second would wait out LAYOUT_EVERY)
	mv.refresh()
	var rects := []
	var shown := 0
	var left_out := 0
	var more := 0
	for e in used:
		var l: Label = mv._labels.get(e.id)
		var spr: Sprite2D = mv._people.get(e.id)
		if l == null or spr == null:
			continue
		if l.visible:
			shown += 1
			rects.append([e.name, _name_rect(mv, spr, l)])
		else:
			left_out += 1
		more += int(mv._label_more.get(e.id, 0))
	if mv._pc_label.visible:
		rects.append([pc.name + " (you)", _name_rect(mv, mv._pc, mv._pc_label)])
	var clash := []
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if (rects[i][1] as Rect2).grow(-0.5).intersects(rects[j][1]):
				clash.append("%s/%s" % [rects[i][0], rects[j][0]])
	check("1: no two names on one line (%d shown, %d left out)" % [shown, left_out], clash.is_empty(), "%s" % [clash])
	var body := Rect2(mv._pc.position + Vector2(-6, -11), Vector2(12, 16))
	var over := rects.filter(func(r): return not String(r[0]).ends_with("(you)") and (r[1] as Rect2).grow(-0.5).intersects(body)).map(func(r): return r[0])
	check("1: no name over the player's figure", over.is_empty(), "%s" % [over])
	check("1: someone on the player: the player's own name shows", mv._pc_label.visible and mv._pc_label.text == pc.name, "visible %s" % mv._pc_label.visible)
	var all_out := 0
	var all_more := 0
	for id in mv._labels:
		if mv._label_on.get(id, false) and mv._people[id].visible:
			all_out += 0 if mv._labels[id].visible else 1
			all_more += int(mv._label_more.get(id, 0))
	if all_more != all_out:
		for id in mv._labels:
			if mv._label_on.get(id, false) and mv._people[id].visible:
				print("    %s vis=%s row=%s more=%s pos=%s" % [w.entities[id].name, mv._labels[id].visible, mv._label_row.get(id), mv._label_more.get(id), mv._people[id].position])
	if all_more != all_out:
		for id in mv._label_row:
			if int(mv._label_row[id]) == -1:
				var ee = w.entities.get(id)
				print("    out: %s kind=%s tier=%s spritevis=%s row2=%s" % [ee.name if ee else id, ee.kind if ee else "", ee.tier if ee else "", mv._people[id].visible if mv._people.has(id) else "-", mv._sprite_list.filter(func(r): return r[0] == id).map(func(r): return r[2])])
	check("1: every name left out is counted beside one shown (\"+n\")", all_more == all_out, "left out %d, counted %d" % [all_out, all_more])
	if left_out > 0:
		var plus := used.filter(func(e): return int(mv._label_more.get(e.id, 0)) > 0)
		check("1: and the count is in the name", not plus.is_empty() and " +" in String(mv._labels[plus[0].id].text), "")
	# Laid out again only when someone moves: a second refresh with nobody moved isn't a layout.
	var laid: int = mv.labels_laid
	mv.refresh()
	check("1: nothing moved, no new layout", mv.labels_laid == laid, "%d -> %d" % [laid, mv.labels_laid])
	# The floater over the lower of the two at (-4,-1) rises across the upper one's name.
	if used.size() >= 2:
		var upper = used[0]
		var lower = used[1]
		mv.float_text(lower.id, "Seeing to the animals")
		for k in mv.FADE_EVERY:   # (looked at every few frames)
			mv._fade_under_floaters()
		mv.refresh()
		var faded: float = mv._labels[upper.id].modulate.a
		var tw = mv._labels[upper.id].get_meta("fade_tw") if mv._labels[upper.id].has_meta("fade_tw") else null
		# 0.85: the name eases to FADED (a tween), so it is marked faded and on its way down
		# 1.6 (floaters_clear_names): it starts above the names when it can, and then there is nothing to fade
		check("1: a floater misses the name above, or fades it", _floater_clear(mv, upper) \
				or (mv._faded.has(upper.id) and (faded <= mv.FADED + 0.01 or (tw != null and tw.is_valid()))), "alpha %.2f, faded %s (upper shown %s)" % [faded, mv._faded.has(upper.id), mv._labels[upper.id].visible])
		check("1: the floater starts clear of its own name", _floater_clear(mv, lower), "")
	# The cost: the crowd laid out afresh, many times over.
	var Prof = load("res://sim/core/prof.gd")
	Prof.on = true
	var t0 := Time.get_ticks_usec()
	for k in 200:
		mv._layout_labels()
	var us := (Time.get_ticks_usec() - t0) / 200.0
	print("  layout of %d names: %.1f us each (the dev PC)" % [mv._layout_n, us])
	Prof.report(8)
	Prof.on = false
	mv._layout_labels(123, mv._layout_n)
	t0 = Time.get_ticks_usec()
	for k in 200:
		mv._layout_labels(123, mv._layout_n)
	print("  unchanged frame: %.1f us each" % [(Time.get_ticks_usec() - t0) / 200.0])
	# The folded map: every village's name on its own ground.
	var places: Array = w.map.places
	var f := UI.font(600)
	var fs := UI.px(11)
	var size := Vector2(380, 330)
	var s := size.x / float(w.map.width)
	var laid_names: Array = Minimap.place_names(places, s, size, f, fs)
	var boxes := []
	for nm in laid_names:
		var wd := f.get_string_size(String(nm[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(nm[2])).x
		boxes.append([String(nm[0]), Rect2(nm[1].x - 1.0, nm[1].y - nm[2] * 0.8, wd + 2.0, nm[2])])
	var mclash := []
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			if boxes[i][1].intersects(boxes[j][1]):
				mclash.append("%s/%s" % [boxes[i][0], boxes[j][0]])
	check("1: the folded map's %d village names keep apart" % boxes.size(), mclash.is_empty(), "%s" % [mclash])
	# Two places side by side whose names would run together (Brackenford and Eastmere's case).
	var two := [{"label": "Brackenford", "area": Rect2i(200, 100, 12, 10)}, {"label": "Eastmere", "area": Rect2i(214, 100, 10, 10)}]
	var lt: Array = Minimap.place_names(two, s, size, f, fs)
	var a := Rect2(lt[0][1].x, lt[0][1].y - lt[0][2] * 0.8, f.get_string_size("Brackenford", HORIZONTAL_ALIGNMENT_LEFT, -1, int(lt[0][2])).x, lt[0][2])
	var b := Rect2(lt[1][1].x, lt[1][1].y - lt[1][2] * 0.8, f.get_string_size("Eastmere", HORIZONTAL_ALIGNMENT_LEFT, -1, int(lt[1][2])).x, lt[1][2])
	check("1: neighbouring villages' names don't run together", not a.intersects(b), "%s %s" % [a, b])


func _name_rect(mv, spr: Node2D, l: Label) -> Rect2:
	var wd: float = mv._text_width(l, l.text)
	return Rect2(spr.position.x - wd * 0.5, spr.position.y + l.position.y * spr.scale.y, wd, mv.LABEL_H)


func _floater_clear(mv, e) -> bool:
	var spr: Sprite2D = mv._people[e.id]
	var l: Label = mv._labels[e.id]
	var top: float = spr.position.y + l.position.y
	for f in mv._floats:
		if is_instance_valid(f) and absf(f.position.x + 40.0 - spr.position.x) < 1.0:
			return f.position.y + 11.0 <= top + 0.5
	return false


# --- 2 to 8: words ---------------------------------------------------------------------------------

func _words() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	# 2. far folk
	var others := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if id != w.pc and e.kind == "person" and e.alive:
			others.append(e)
	var settled = others[0]
	settled.ai["from_far"] = "Marrowdale"
	settled.ai.erase("wandering")
	var note: String = m._far_note(settled)
	check("2: someone from far away who lives here isn't a raider's warning", note != "" and not "raid" in note and "Marrowdale" in note, note)
	var refugee = others[1]
	refugee.ai["from_far"] = "Marrowdale"
	refugee.ai["wandering"] = {"since": w.time, "from": "far:1"}
	note = m._far_note(refugee)
	check("2: a refugee on the road still is", "driven out by hunger" in note and "raid" in note, note)
	refugee.ai.erase("wandering")
	refugee.ai.erase("from_far")
	settled.ai.erase("from_far")
	if w.entities.has(1129) and String(w.entities[1129].name) == "Brida":   # the player's world8
		check("2: Brida (world8) reads as from Marrowdale, no warning", not "raid" in m._far_note(w.entities[1129]), m._far_note(w.entities[1129]))
	# 3. counts
	var want := {["berries", 1]: "1 berry", ["berries", 4]: "4 berries", ["turnip", 10]: "10 turnips", ["turnip", 1]: "1 turnip",
			["barley", 1]: "1 barley", ["barley", 10]: "10 barley", ["poles", 1]: "1 pole", ["poles", 3]: "3 poles", ["hay", 3]: "3 hay",
			["torch", 2]: "2 torches", ["knife", 2]: "2 knives", ["staff_firebolt", 2]: "2 firebolt staves", ["coin", 19]: "19 coin",
			["felt_boots", 1]: "1 pair of felt boots", ["spear", 2]: "2 spears", ["egg", 1]: "1 egg"}
	var wrong := []
	for k in want:
		var got: String = defs.count_words(k[0], k[1])
		if got != want[k]:
			wrong.append("%s -> %s" % [want[k], got])
	check("3: an item's name for a number of it", wrong.is_empty(), "%s" % [wrong])
	w.record("satisfied", [pc.id], {"need": "food", "used": {"berries": 1}})
	var ate: String = m._had_words("nutrition")
	check("3: \"eats 1 berry from the pack\"", "eats 1 berry from the pack" in ate, ate)
	w.record("satisfied", [pc.id], {"need": "food", "used": {"turnip": 10, "barley": 1}, "from_store": {"turnip": 10, "barley": 1}, "store": "stone_granary"})
	ate = m._had_words("nutrition")
	check("3: \"eats 10 turnips, 1 barley from the stone granary's store\"", "eats 10 turnips, 1 barley from the stone granary's store" in ate, ate)
	var help := ""
	for k in Help.TITLES:
		help += Help.text(String(k), defs)
	check("3: Help: a drop spindle is whittled from 1 pole", "whittled from 1 pole " in help or "whittled from 1 pole (" in help, "")
	var ones := []
	for id in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		if d.has("one") and ("1 " + String(d.label).to_lower() + " ") in help:
			ones.append("1 " + String(d.label).to_lower())
	check("3: Help says no \"1 berries\"-like count", ones.is_empty(), "%s" % [ones])
	if defs.has("processes", "make_spindle"):
		var line: String = m._recipe_line(defs.get_def("processes", "make_spindle"))
		check("3: the recipe line reads \"1 pole\"", line.begins_with("1 pole"), line)
	# 4. a nap's waking
	w.record("woke", [pc.id], {"reason": "nap", "slept": 7200})
	var woke: String = m._woke_message()
	check("4: \"woke from a nap at HH:MM.\"", woke.begins_with("%s woke from a nap at " % pc.name) and woke.ends_with(".") and not ": ." in woke, woke)
	w.record("woke", [pc.id], {"reason": "nap", "slept": 7200})
	# 5. the thirst hint
	var kept: Array = pc.inventory.duplicate(true)
	pc.inventory = pc.inventory.filter(func(st): return float(defs.get_def("items", st.item).get("properties", {}).get("hydration", 0.0)) <= 0.0)
	var was = pc.pos
	pc.pos = _dry_spot(w, defs, pc.pos)
	m._drink_memo = ["", null]
	var hint: String = m._hint("water") if defs.has("needs", "water") else m._drink_hint()
	check("5: carrying nothing to drink, away from water: says so, and where water is", "Nothing to drink carried" in hint and not "waterskin" in hint, hint)
	Inventory.add(pc.inventory, "water", 2)
	m._drink_memo = ["", null]
	hint = m._drink_hint()
	check("5: carrying water: says so", "you carry 2 water" in hint, hint)
	pc.inventory = kept
	pc.pos = was
	m._drink_memo = ["", null]
	# 6. Put away names only the stores at home there are
	for it in ["iron", "spear", "berries", "firewood"]:
		Inventory.add(pc.inventory, it, 2)
	var rows: Array = Buildings.put_away_list(defs, pc)
	var pre: String = m._put_away_preview(pc, rows)
	var kinds := {}
	for st in w.structures:
		kinds[String(defs.get_def("structures", st.type).get("label", "")).to_lower()] = true
	var named := []
	for bit in pre.trim_prefix(" (").trim_suffix(")").split("; ", false):
		var lab := String(bit).get_slice(":", 0).trim_prefix("the ")
		if not kinds.has(lab):
			named.append(lab)
	check("6: Put away names only stores there are (%s)" % pre.strip_edges(), named.is_empty() and not ("armoury" in pre and not kinds.has("armoury")), "%s" % [named])
	for it in ["iron", "spear", "berries", "firewood"]:
		Inventory.take(pc.inventory, it, 2)
	# 7. In hand: melee and ranged under their own words
	var keep_stance = pc.stance.duplicate()
	for it in ["axe", "longbow"]:
		Inventory.add(pc.inventory, it, 1)
	pc.stance = {"intent": "aggressive", "method": "melee"}
	var g: Array = m._gear_groups(pc, true, true)
	var melee := g.filter(func(x): return String(x.word).begins_with("Melee"))
	var ranged := g.filter(func(x): return String(x.word).begins_with("Ranged"))
	check("7: the axe under Melee, the longbow under Ranged", not melee.is_empty() and not ranged.is_empty()
			and melee[0].things.any(func(t): return "axe" in String(t.title).to_lower()) and ranged[0].things.any(func(t): return "bow" in String(t.title).to_lower()),
			"%s" % [g.map(func(x): return [x.word, x.things.map(func(t): return t.get("title", ""))])])
	check("7: each caption has only its own weapon's marks", ranged.is_empty() or not "cleave" in String(ranged[0].word).to_lower(), "%s" % [g.map(func(x): return x.word)])
	pc.stance = keep_stance
	for it in ["axe", "longbow"]:
		Inventory.take(pc.inventory, it, 1)
	# 8. a sling in winter, with no thatch
	var maker = others[2]
	var kept_inv: Array = maker.inventory.duplicate(true)
	maker.inventory = maker.inventory.filter(func(st): return String(st.item) != "thatch")
	check("8: no sling to make in winter with no thatch to be had", Arms.can_make(defs, maker, "sling", [], "winter") == "", "")
	check("8: in summer there is (the reeds give thatch)", Arms.can_make(defs, maker, "sling", [], "summer") == "make_sling", "")
	check("8: with thatch in the store, in winter too", Arms.can_make(defs, maker, "sling", [{"item": "thatch", "qty": 2, "spoil": 0.0}], "winter") == "make_sling", "")
	maker.inventory = kept_inv


## A tile with no water within a step (a few tiles off if need be).
func _dry_spot(w, defs, from: Vector2i) -> Vector2i:
	for r in range(0, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := from + Vector2i(dx, dy)
				var wet := false
				for yy in range(-1, 2):
					for xx in range(-1, 2):
						var q := p + Vector2i(xx, yy)
						if not w.map.in_bounds(q):
							continue
						if float(defs.get_def("terrain", w.map.terrain_at(q)).get("properties", {}).get("hydration", 0.0)) > 0.0:
							wet = true
						var ws = w.structure_at(q)
						if ws != null and float(defs.get_def("structures", ws.type).get("properties", {}).get("hydration", 0.0)) > 0.0:
							wet = true
				if not wet and w.map.in_bounds(p) and w.structure_at(p) == null:
					return p
	return from


# --- 11: the minimap's zoom ----------------------------------------------------------------------------

func _minimap() -> void:
	var mm = m.minimap
	var pc = m.world.pc_entity()
	var vs: Vector2 = mm._view.size
	check("11: the map opens on the whole land, centred on the player", absf(mm.zoom - 1.0) < 0.01 and Rect2(Vector2.ZERO, vs).has_point(mm.to_view(Vector2(pc.pos) + Vector2(0.5, 0.5))), "zoom %.2f view %s" % [mm.zoom, vs])
	mm.zoom_by(4.0)
	var at: Vector2 = mm.to_view(Vector2(pc.pos) + Vector2(0.5, 0.5))
	check("11: + four times: the player still in view", absf(mm.zoom - 4.0) < 0.01 and Rect2(Vector2.ZERO, vs).has_point(at), "zoom %.2f player at %s of %s" % [mm.zoom, at, vs])
	check("11: a tile is four times as wide", absf(mm.scale_px() - 4.0 * vs.x / m.world.map.width) < 0.01, "")
	var names: Array = mm.place_names(m.world.map.places, mm.scale_px(), vs, UI.font(600), UI.px(11), mm.origin())
	check("11: zoomed, only the places in view are named, inside it", names.all(func(nm): return nm[1].x >= 0.0 and nm[1].x <= vs.x and nm[1].y >= 0.0 and nm[1].y <= vs.y + 1.0), "%s" % [names])
	mm.set_zoom(1.0)
	mm.zoom_by(100.0)
	check("11: bounded: in to %d times" % int(mm.MAX_ZOOM), absf(mm.zoom - mm.MAX_ZOOM) < 0.01, "%.2f" % mm.zoom)
	mm.zoom_by(0.0001)
	check("11: out to the whole map", absf(mm.zoom - 1.0) < 0.01 and mm.origin().length() < 0.01, "zoom %.2f origin %s" % [mm.zoom, mm.origin()])
	# A pinch, as Android sends it: two touch streams.
	var a := vs * Vector2(0.4, 0.5)
	var b := vs * Vector2(0.6, 0.5)
	var mid := (a + b) * 0.5
	var tile_mid: Vector2 = mm.to_tile(mid)
	mm._view_input(_touch(0, a, true))
	mm._view_input(_touch(1, b, true))
	mm._view_input(_drag(1, b + Vector2(vs.x * 0.2, 0), Vector2(vs.x * 0.2, 0)))
	mm._view_input(_drag(0, a - Vector2(vs.x * 0.2, 0), -Vector2(vs.x * 0.2, 0)))
	check("11: pinching apart zooms in (fingers three times as far apart)", absf(mm.zoom - 3.0) < 0.05, "%.2f" % mm.zoom)
	check("11: the tile under the fingers stays under them", mm.to_view(tile_mid).distance_to(mid) < 2.0, "%s vs %s" % [mm.to_view(tile_mid), mid])
	mm._view_input(_touch(1, b, false))
	var c0: Vector2 = mm.centre
	mm._view_input(_drag(0, a + Vector2(30, 20), Vector2(30, 20)))
	check("11: one finger drags the map about", mm.centre.distance_to(c0 - Vector2(30, 20) / mm.scale_px()) < 0.01 or mm.centre != c0, "%s -> %s" % [c0, mm.centre])
	mm._view_input(_touch(0, a, false))
	var dt := _touch(0, mid, true)
	dt.double_tap = true
	var z0: float = mm.zoom
	mm._view_input(dt)
	mm._view_input(_touch(0, mid, false))
	check("11: a double tap zooms in", mm.zoom > z0 + 0.5 or absf(mm.zoom - mm.MAX_ZOOM) < 0.01, "%.2f -> %.2f" % [z0, mm.zoom])
	mm.set_zoom(1.0)


func _touch(i: int, at: Vector2, down: bool) -> InputEventScreenTouch:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = at
	t.pressed = down
	return t


func _drag(i: int, at: Vector2, rel: Vector2) -> InputEventScreenDrag:
	var d := InputEventScreenDrag.new()
	d.index = i
	d.position = at
	d.relative = rel
	return d


# --- 9 ---------------------------------------------------------------------------------------------

func _tab(text: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd is Button and String(nd.text) == text and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _tab_y(text: String) -> float:
	var b = _tab(text)
	return b.get_global_rect().position.y if b != null else -1.0


func _bare(w, from: Vector2i) -> Vector2i:
	for r in range(8, 60, 4):
		for dx in range(-r, r + 1, 4):
			for dy in [-r, r]:
				var p := from + Vector2i(dx, dy)
				if not w.map.in_bounds(p) or String(w.map.terrain_at(p)) != "grass":
					continue
				var clear := true
				for s in w.structures:
					if (Vector2(int(s.pos[0]), int(s.pos[1])) - Vector2(p)).length() < 7.0:
						clear = false
						break
				if clear:
					return p
	return from

