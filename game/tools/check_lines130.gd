extends SceneTree
## 1.3 (villager_efficiency; the designer: "Do villagers make snares and fish traps to free up their
## time, like they do with fields? Maybe something about not only meeting needs but also doing so
## efficiently?"; of three: "Lines that pay"): a household keeps as many snares and fish traps as are
## worth their checking against what the same time would gather (systems/snares.gd `worth`, `bar`):
##  - on rich ground the line grows past the old fixed two a hunter, one a day, to the ceiling;
##  - on hunted-out ground a set snare no longer worth its checking is taken up into the store;
##  - short of food the bar comes down, so a hungry household sets where a fed one wouldn't.
## tests/test_lines130.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_lines130.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Land := preload("res://sim/systems/land.gd")
const Snares := preload("res://sim/systems/snares.gd")
const HID := "brackenford"

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["a_line_grows_while_it_pays", "a_set_snare_stays_set", "hunger_lowers_the_bar"]:
		if not only.is_empty() and not name in only:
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
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR   # a summer morning
	for o in w.living_people():
		o.skills["hunting"] = 0.0
	var people: Array = Places.members(w, HID).filter(func(o): return o.id != w.pc)
	people[0].skills["hunting"] = 5.0
	var area := Places.area(w, HID)
	for st in Places.stores(w, defs, area):
		for item in ["snare", Snares.FISH]:
			var n := Inventory.count(st.storage, item)
			if n > 0:
				Inventory.take(st.storage, item, n)
				w.ledger_change(item, -n)
	var store = Places.stores(w, defs, area)[0]
	Inventory.add(store.storage, "snare", 10)
	w.ledger_change("snare", 10)
	return w


func _line(w: World) -> Array:
	return Snares.all(w).filter(func(s): return String(s.get("owner", "")) == HID)


func a_line_grows_while_it_pays() -> String:
	var w := _world()
	var sizes := []
	for i in 6:
		Snares._lines(w, defs)
		sizes.append(_line(w).size())
		w.time += Clock.DAY
	print("   the line day by day: %s (the old fixed line: %d)" % [str(sizes), Snares.LINE_EACH])
	if sizes[0] != 1 or sizes[1] != 2:
		return "one set a day: %s" % str(sizes)
	if int(sizes.max()) <= Snares.LINE_EACH:
		return "on rich ground the line never grew past the old two: %s" % str(sizes)
	if int(sizes.max()) > int(Snares.MOST_EACH[Snares.TYPE]):
		return "past the ceiling of %d a hunter: %s" % [int(Snares.MOST_EACH[Snares.TYPE]), str(sizes)]
	return ""


## 1.7 (what_not_to_simulate; the designer: "do all seven along with my three"): where it was set, it stays, however
## poor the ground has got; no more are set there.
func a_set_snare_stays_set() -> String:
	var w := _world()
	for i in 3:
		Snares._lines(w, defs)
		w.time += Clock.DAY
	var line := _line(w)
	if line.size() < 2:
		return "no line to thin: %d" % line.size()
	var s0: Dictionary = line[0]
	var p := Snares.pos_of(s0)
	var cell: int = Land.cell_of(w, defs, p)
	var bar: float = Snares.bar(w, defs, HID, Snares.TYPE)
	var n := 0
	while Snares.worth(w, defs, p, Snares.TYPE) >= bar * 0.5 and n < 400:
		Land.draw(w, defs, Snares.PID, cell, 5.0)
		n += 1
	var thin := Snares.worth(w, defs, p, Snares.TYPE)
	print("   hunted out: worth %.2f a day against a bar of %.2f (after %d draws)" % [thin, bar, n])
	if thin >= bar * 0.6:
		return "couldn't hunt the ground out"
	for i in 4:
		Snares._lines(w, defs)
		w.time += Clock.DAY
	if not s0 in w.structures:
		return "a snare on hunted-out ground was taken up again"
	for s in _line(w):
		if not s in line and Land.cell_of(w, defs, Snares.pos_of(s)) == cell:
			return "another was set on the hunted-out ground"
	return ""


func _empty_larder(w: World) -> void:
	for st in Places.stores(w, defs, Places.area(w, HID)):
		for stack in st.storage.duplicate():
			if float(defs.get_def("items", String(stack.item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				var q := int(stack.qty)
				Inventory.take(st.storage, String(stack.item), q)
				w.ledger_change(String(stack.item), -q)


## A world whose land about home is thinned until its best free site is worth under `v` a day.
func _thinned(v: float) -> World:
	var w := _world()
	var area := Places.area(w, HID)
	var reach := area.grow(Snares.LINE_REACH + 2)
	var cells := []
	for y in range(reach.position.y, reach.end.y, 4):
		for x in range(reach.position.x, reach.end.x, 4):
			var c: int = Land.cell_of(w, defs, Vector2i(x, y))
			if not c in cells:
				cells.append(c)
	var n := 0
	while n < 400:
		var site: Vector2i = Snares._site(w, defs, HID, area, [], Snares.TYPE)
		if site.x < 0 or Snares.worth(w, defs, site, Snares.TYPE) <= v:
			break
		for c in cells:
			Land.draw(w, defs, Snares.PID, c, 0.5)
		n += 1
	return w


func hunger_lowers_the_bar() -> String:
	var w := _world()
	var full: float = float(Snares.CHECK_MINUTES[Snares.TYPE]) * Snares.gather_rate(w, defs)
	_empty_larder(w)
	var hungry: float = Snares.bar(w, defs, HID, Snares.TYPE)
	print("   the bar: %.2f with food to spare, %.2f with none at home" % [full, hungry])
	if absf(hungry - full * Snares.HUNGRY_BAR) > 0.01:
		return "with no food at home the bar is %.2f, not %.0f%% of %.2f" % [hungry, Snares.HUNGRY_BAR * 100.0, full]
	# the land about home thinned so the best site is worth between the two bars
	var mid := (full + hungry) / 2.0
	var a := _thinned(mid)
	_empty_larder(a)
	var b := _thinned(mid)
	var store = Places.stores(b, defs, Places.area(b, HID))[0]
	Inventory.add(store.storage, "dried_meat", 400)
	b.ledger_change("dried_meat", 400)
	var best: Vector2i = Snares._site(a, defs, HID, Places.area(a, HID), [], Snares.TYPE)
	var v := Snares.worth(a, defs, best, Snares.TYPE)
	print("   the best site thinned to %.2f a day" % v)
	if v <= hungry or v >= full:
		return "couldn't thin the best site to between the bars (%.2f, between %.2f and %.2f)" % [v, hungry, full]
	Snares._lines(a, defs)
	Snares._lines(b, defs)
	if _line(a).is_empty():
		return "a hungry household sets no snare where it would pay them"
	if not _line(b).is_empty():
		return "a well-fed household sets a snare that doesn't repay its checking (bar %.2f)" % Snares.bar(b, defs, HID, Snares.TYPE)
	return ""
