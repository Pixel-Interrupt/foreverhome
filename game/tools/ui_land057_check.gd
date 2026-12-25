extends SceneTree
## 0.57 on the real screen, headless: the Do sheet offers "Tend the field" and "Tend the young
## planting" only while something beside you wants it (and says which field and how often); the map
## marks what wants tending now and a blighted crop (map_fx's marks), and a quickening shows over
## its field; a timber bridge's sheet offers raising it to stone, span and all; Build → Paths says why
## not over the trees. tests/test_land057.py runs it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_land057_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Clock := preload("res://sim/core/clock.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Bridges := preload("res://sim/systems/bridges.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

var m
var n := 0
var failed := 0
var at := Vector2i(-1, -1)
var fields := []
var plant = null


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _open_ground(w, size: int, terrain := "grass") -> Vector2i:
	var pc = w.pc_entity()
	for r in range(2, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				var ok := true
				for y in range(-1, size + 1):
					for x in range(-1, size + 1):
						var q := p + Vector2i(x, y)
						if w.map.terrain_at(q) != terrain or w.structure_at(q) != null or Building.plan_at(w, m.defs, q) != null:
							ok = false
				if ok:
					return p
	return Vector2i(-1, -1)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			w.time = (0 * int(defs.config.calendar.season_days) + 3) * Clock.DAY + 10 * Clock.HOUR   # spring
			at = _open_ground(w, 5)
			check("there's open ground near", at.x >= 0, "none")
			if at.x < 0:
				return false
			var pid := String(Farming.sow_processes(defs)[0])
			var crop_id := String(defs.get_def("processes", pid).plants)
			var every := float(defs.get_def("crops", crop_id).needs_tending_every_days)
			# Two fields: the first wants tending now; the second was tended just now and is blighted.
			for i in 2:
				var f: Dictionary = w.add_structure(defs, "field", at + Vector2i(i * 2, 0), 0.0)
				var ago := (every - 0.5) if i == 0 else 0.0
				f["crop"] = {"id": crop_id, "sown": w.time - int(ago * Clock.DAY), "progress": 3.0, "tended": w.time - int(ago * Clock.DAY), "neglect": 0, "failed": ""}
				fields.append(f)
			fields[1].crop["blight"] = 400
			plant = w.add_structure(defs, "young_bush", at + Vector2i(2, 3), 0.0)
			plant["planted"] = w.time - 3 * Clock.DAY
			plant["by"] = pc.id
			plant["tended"] = w.time   # just tended: nothing to do
			pc.pos = at + Vector2i(3, 2)   # beside the second field and the bush, off the first
			pc.action = null
			m._open_do()
			var t := _sheet_text()
			check("beside a field tended just now, Do has no Tend the field", not "Tend the field" in t, t.substr(0, 600))
			check("beside a planting tended just now, Do has no Tend the young planting", not "Tend the young planting" in t, t.substr(0, 600))
			m.sheet.close()
		8:
			pc.pos = at + Vector2i(1, 2)   # beside both fields and the bush
			plant["tended"] = w.time - 6 * Clock.DAY   # now past its time
			m._open_do()
			var t := _sheet_text()
			check("beside a field that wants it, Do has Tend the field", "Tend the field" in t, t.substr(0, 600))
			check("beside a planting past its time, Do has Tend the young planting", "Tend the young planting" in t, t.substr(0, 600))
			var held: String = load("res://sim/systems/saplings.gd").tend_words(w, defs, pc)   # (the Do tabs are terse: the words are the row's hold)
			check("and says how often", "It wants one every" in held and "past its time" in held, held)
			m.sheet.close()
		10:
			m.map_view._fx._marks_key = []   # (time stands while the sheets are open: the marks are read again)
			var marks: Array = m.map_view._fx._crop_marks()
			var by := {}
			for mk in marks:
				by[Vector2i(int(mk[0].position.x / 16.0), int(mk[0].position.y / 16.0))] = mk
			var f0 = by.get(at)
			var f1 = by.get(at + Vector2i(2, 0))
			var p0 = by.get(at + Vector2i(2, 3))
			check("the field that wants tending is marked", f0 != null and String(f0[1]) == "due", "%s" % [f0])
			check("the field tended just now has no drop", f1 == null or String(f1[1]) == "", "%s" % [f1])
			check("the blighted field shows its blight", f1 != null and int(f1[2]) == 400, "%s" % [f1])
			check("the planting past its time is marked late", p0 != null and String(p0[1]) == "late", "%s" % [p0])
			w.record("quickened", [pc.id], {"spell": "quicken", "field": int(fields[0].id), "crop": String(fields[0].crop.id), "days": 2})
		13:
			check("a quickening shows over its field", not m.map_view._fx._quick.is_empty(), "no motes")
			if not m.map_view._fx._quick.is_empty():
				var r: Rect2 = m.map_view._fx._quick[0].rect
				check("over the field itself", r.position == Vector2(at) * 16.0 and r.size == Vector2(32, 32), "%s" % [r])
		16:
			# A timber bridge's sheet offers raising it to stone, the whole span.
			var cr := _stream(w)
			check("a stream to bridge", not cr.is_empty(), "none")
			if cr.is_empty():
				return false
			pc.ai["plans"] = ["timber_bridge", "stone_bridge"]
			pc.skills["construction"] = 20.0
			var err: String = Bridges.place(w, defs, "timber_bridge", cr[0], pc.id, cr[0] - cr[1])
			check("the bridge is laid", err == "", err)
			for pl in w.plans.duplicate():
				if not defs.get_def("structures", String(pl.type)).has("bridge"):
					continue
				for item in Building.missing(defs, pl):
					var q: int = int(Building.missing(defs, pl)[item])
					pl.delivered[item] = int(pl.delivered.get(item, 0)) + q
					w.ledger_change(String(item), q)
				Building.add_labour(w, defs, pc, pl, int(Building.labour_of(defs, pl) * Clock.HOUR * 4) + 60)
			var s = w.structure_at(cr[0])
			check("it stands", s != null and String(s.type) == "timber_bridge", "%s" % [s])
			if s == null:
				return false
			pc.pos = cr[0] - cr[1]
			m._open_building(s)
			var t := _sheet_text()
			check("its sheet offers raising it to a stone bridge", "Raise to a stone bridge" in t, t.substr(0, 800))
			check("for every section", int(cr[2]) <= 1 or ("Each of its %d sections" % int(cr[2])) in t, t.substr(0, 800))
			m.sheet.close()
		19:
			var wood := _open_ground(w, 1, "forest")
			check("woods near", wood.x >= 0, "none")
			if wood.x < 0:
				return false
			pc.pos = wood
			m._open_build_list()
			var t := _sheet_text()
			var b = _button("Earth path here")
			check("Build → Paths won't lay an earth path over the trees", b != null and b.disabled, "%s" % [b])
			var why: String = load("res://sim/systems/paths.gd").lay_refusal(w, defs, pc, "earth_path", wood)
			check("and says why", "Trees stand here" in why, why)
			var lay = _button("Lay an earth path as I walk")
			check("laying as you walk is still there to turn on", lay != null and not lay.disabled, "%s" % [lay])
			check("one row for the bridge's span in Raise what stands", t.count("Timber bridge → stone bridge") <= 1, t.replace("\n", " | ").substr(0, 600))
			m.sheet.close()
		22:
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


## A run of stream from bank to bank near the player: [first tile, axis, tiles].
func _stream(w) -> Array:
	var pc = w.pc_entity()
	var most: int = int(Bridges.spec(m.defs, "timber_bridge").max_span)
	var best := []
	var best_d := 1 << 30
	for y in range(4, w.map.height - 4):
		for x in range(4, w.map.width - 4):
			var p := Vector2i(x, y)
			if w.map.terrain_at(p) != "stream":
				continue
			var d: int = absi(x - pc.pos.x) + absi(y - pc.pos.y)
			if d >= best_d:
				continue
			for ax in [Vector2i(1, 0), Vector2i(0, 1)]:
				if w.map.terrain_at(p - ax) == "stream" or not w.map.walkable(p - ax) or Bridges.shallow(w, p - ax):
					continue
				var q := p
				var k := 0
				while w.map.terrain_at(q) == "stream" and k <= most:
					q += ax
					k += 1
				if k <= most and w.map.walkable(q) and not Bridges.shallow(w, q) and not Bridges.span(w, m.defs, "timber_bridge", p).has("why"):
					best = [p, ax, k]
					best_d = d
	return best


func _button(prefix: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and String(nd.text).begins_with(prefix) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return "\n".join(out)
