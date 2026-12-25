extends SceneTree
## 0.96 on the real screen, headless: snares. Standing on woodland with a snare in the pack, Do →
## Here has "Set a snare" with an icon; pressed, it runs like work and leaves a snare on the map,
## drawn set. Beside it, sprung on a rabbit: "Reset the snare" and "Collect the snare" rows, each with
## an icon, and the map draws the catch. The inspector says what it holds, and whose. Without a sling
## or a bow, Hunt small game waits in the red fold saying why; with a sling it can be done. Help's
## Gathering page tells of snares and the sling or bow; a squirrel may scamper on the map's woods.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_snare096_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Snares := preload("res://sim/systems/snares.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Help := preload("res://view/help.gd")
const TileArt := preload("res://view/tile_art.gd")
const R := preload("res://tools/ui_rows065.gd")

var m
var n := 0
var failed := 0
var spot := Vector2i(-1, -1)


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	if n == 5:
		_first()
	elif n == 400:
		_second()
		return _finish()
	return false


func _first() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	w.time = (int(defs.config.calendar.season_days) + 2) * Clock.DAY + 10 * Clock.HOUR   # a summer morning
	for k in pc.needs:
		pc.needs[k] = 100.0
	spot = _woods(w, pc.pos)
	pc.pos = spot
	for it in ["sling", "bow", "longbow", "oaksung_longbow", "snare"]:
		var c := Inventory.count(pc.inventory, it)
		if c > 0:
			Inventory.take(pc.inventory, it, c)
			w.ledger_change(it, -c)
	Inventory.add(pc.inventory, "snare", 1)
	w.ledger_change("snare", 1)
	m._open_do()
	var b = _button("Set a snare")
	check("on woodland with a snare: a Set a snare row with an icon", b != null and not b.disabled and _has_icon(b), _sheet_text().substr(0, 600))
	var h = _button("Hunt small game")
	check("no sling or bow: Hunt small game waits in the red fold", h == null or h.disabled, "%s" % [h])
	R.open_fold(m.sheet, "Can't")
	check("saying it needs a sling or a bow in hand", _sheet_text().contains("sling or a bow"), _sheet_text().substr(0, 900))
	m.sheet.close()
	m._open_do()
	b = _button("Set a snare")
	if b != null:
		b.pressed.emit()
	check("pressed, setting runs like work", pc.action != null and String(pc.action.get("process", "")) == "set_snare", "%s" % [pc.action])


func _second() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var s = Snares.at(w, spot)
	if s == null and pc.action != null:   # (not done by itself in these frames: finished by the sim)
		var Work = load("res://sim/systems/work.gd")
		pc.action = null
		Work._complete(w, defs, pc, "set_snare", null)
		s = Snares.at(w, spot)
	check("a snare stands where they stood, out of the pack", s != null and Inventory.count(pc.inventory, "snare") == 0, "%s" % [s])
	if s == null:
		return
	m.map_view.draw_built()
	var spr = _sprite_of(s)
	check("drawn set on the map", spr != null and spr.texture == TileArt.snare("set"), "%s" % [spr])
	var sig: Array = m.map_view._sig_of(s)
	s["sprung"] = "rabbit"
	s["snared"] = w.time
	check("sprung, the map's signature changes (so it is drawn again)", m.map_view._sig_of(s) != sig, "%s" % [sig])
	m.map_view.draw_built()
	spr = _sprite_of(s)
	check("drawn with the rabbit in it", spr != null and spr.texture == TileArt.snare("rabbit"), "%s" % [spr])
	pc.pos = _beside(w, spot)
	m._open_do()
	var rs = _button("Reset the snare")
	var co = _button("Collect the snare")
	check("beside it, sprung: Reset and Collect rows, each with an icon", rs != null and co != null and not rs.disabled and not co.disabled and _has_icon(rs) and _has_icon(co), _sheet_text().substr(0, 600))
	check("not Set a snare (none in the pack)", _button("Set a snare") == null or _button("Set a snare").disabled, _sheet_text().substr(0, 300))
	m.sheet.close()
	m._open_inspect(spot)
	var t := _sheet_text()
	check("the inspector says what it holds, and whose", t.contains("sprung on a rabbit") and t.contains("yours"), t.substr(0, 600))
	m.sheet.close()
	var help: String = Help.text("gathering", defs)
	check("Help: snares and the sling or bow", help.contains("Set a snare") and help.contains("sling or a bow") and help.contains("pole and a rope"), help.substr(0, 300))
	Inventory.add(pc.inventory, "sling", 1)
	w.ledger_change("sling", 1)
	m._open_do()
	var h = _button("Hunt small game")
	check("with a sling, Hunt small game can be done where the woods are", h == null or not h.disabled, "%s" % [h])
	m.sheet.close()
	_squirrels(w, defs)


## Squirrels on the woods (view only): some over a stretch of the living clock, a few at a time,
## none where small game is picked clean, none in winter; what they cost a frame (the picking: the
## drawing is a few rectangles for each one showing).
func _squirrels(w, defs) -> void:
	var fx = m.map_view._fx
	var c: Vector2i = spot
	var x0 := c.x - 14
	var x1 := c.x + 14
	var y0 := c.y - 30
	var y1 := c.y + 30
	var seen := 0
	var most := 0
	var keep: float = fx._lt
	var tiles := {}
	for i in 600:
		fx._lt = keep + float(i) * 0.25
		var at: Array = fx.squirrels_at(x0, x1, y0, y1)
		seen += at.size()
		most = maxi(most, at.size())
		for q in at:
			tiles[Vector2i(q[0], q[1])] = true
	check("squirrels scamper now and then on the woods in view, a few at a time", seen > 0 and most <= 6, "%d seen over 150 s, %d at most" % [seen, most])
	var trees := 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if w.map.in_bounds(Vector2i(x, y)) and w.map.terrain_at(Vector2i(x, y)) == "forest":
				trees += 1
	check("not on every tree", tiles.size() * 4 < maxi(trees, 1), "%d of %d tree tiles" % [tiles.size(), trees])
	if not tiles.is_empty():
		var q: Vector2i = tiles.keys()[0]
		if not w.depleted.has("hunt_small_game"):
			w.depleted["hunt_small_game"] = {}
		w.depleted["hunt_small_game"][q] = w.time + Clock.DAY
		var again := false
		for i in 600:
			fx._lt = keep + float(i) * 0.25
			for a in fx.squirrels_at(q.x, q.x, q.y, q.y):
				again = true
		w.depleted["hunt_small_game"].erase(q)
		check("none where the small game is picked clean", not again, "%s" % q)
	var t: int = w.time
	w.time += 2 * int(defs.config.calendar.season_days) * Clock.DAY
	while Clock.season(w.time, defs.config.calendar) != "winter":
		w.time += Clock.DAY
	var winter := 0
	for i in 200:
		fx._lt = keep + float(i) * 0.25
		winter += fx.squirrels_at(x0, x1, y0, y1).size()
	w.time = t
	check("none in winter", winter == 0, "%d" % winter)
	var t0 := Time.get_ticks_usec()
	for i in 1000:
		fx._lt = keep + float(i) * 0.016
		fx.squirrels_at(x0, x1, y0, y1)
	var us := float(Time.get_ticks_usec() - t0) / 1000.0
	fx._lt = keep
	print("  (squirrels: %.1f us a frame to pick for a %d x %d view)" % [us, x1 - x0 + 1, y1 - y0 + 1])
	check("picking them costs well under 0.1 ms a frame", us < 50.0, "%.1f us" % us)


func _finish() -> bool:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
	return true


func _woods(w, from: Vector2i) -> Vector2i:
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := from + Vector2i(dx, dy)
				if w.map.in_bounds(q) and w.map.terrain_at(q) == "forest" and w.map.walkable(q) and w.structure_at(q) == null and not w.built_over(q) and Snares.ground(w, q) > 0.99 and _beside(w, q) != q:
					return q
	return from


func _beside(w, p: Vector2i) -> Vector2i:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q: Vector2i = p + d
		if w.map.walkable(q) and w.structure_at(q) == null:
			return q
	return p


func _sprite_of(s):
	var stack: Array = [m.map_view]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Sprite2D and nd.texture != null and nd.texture == TileArt.snare(String(s.get("sprung", "set"))):
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _has_icon(b) -> bool:
	var stack: Array = [b]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is TextureRect and nd.texture != null:
			return true
		for c in nd.get_children():
			stack.append(c)
	return false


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


func _button(prefix: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and String(nd.text).begins_with(prefix) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null
