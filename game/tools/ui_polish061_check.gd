extends SceneTree
## 0.61: polish from the player's phone playtests of 0.60 (their latest world: world12), on the
## real screen, headless:
##  1. a dwelling's hearth glows close round its door (MapView._light_place: under a campfire's
##     ring, about four tiles), so night reads as night; campfires, torches and lanterns as before.
##  2. snow only while the air is below freezing (Weather.sky: a wet day's rain is snow below
##     snow_below_c, rain above): a day saved as snow at 10 °C reads rain on the status line,
##     and a year of days never snows above it nor rains below it.
##  3. a hunt whose quarry runs out of reach says so ("The rabbit got away.": event got_away,
##     a toast and a floater), and the fight's end doesn't talk over it.
##  4. Hunt names what this animal gives (its drops) and the ranged weapon carried.
##  5. holding the pad into water (or rock) runs no time and says "Can't go that way", also when
##     a walk reaches the water's edge under a held thumb.
##  7. a Craft row for gear says what it makes at a glance (a cloak's warmth and armour, a weapon's
##     die) and how it stands against what is worn or in hand, green, red or muted; its card too.
##  6. the Build tab's "Raise what stands" rows say where each stands from you, nearest first;
##     holding a row far down the list keeps the list where it was, and so does putting the card away.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_polish061_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Places := preload("res://sim/systems/places.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const MapView := preload("res://view/map_view.gd")
const UI := preload("res://view/ui_theme.gd")
const Sheet := preload("res://view/sheet.gd")
const Palette := preload("res://view/palette.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _run() -> void:
	if m.sheet.visible:
		m.sheet.close()
	if "--only-6" in OS.get_cmdline_user_args():
		await _long_press()
		await _craft_gear()
		print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
		quit(0 if failed == 0 else 1)
		return
	_hearth_light()
	_snow_sim()
	await _snow_screen()
	_got_away_sim()
	_got_away_screen()
	_hunt_words()
	await _water()
	await _raise_rows()
	await _long_press()
	await _craft_gear()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- 1 ----------------------------------------------------------------------------------------

func _hearth_light() -> void:
	var defs = m.defs
	var camp: float = MapView._light_place({"pos": [0, 0]}, {"footprint": [1, 1]})[1]
	var bad := []
	for id in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if d.has("burns") and int(d.get("capacity", 0)) > 0:
			var sc: float = MapView._light_place({"pos": [0, 0]}, d)[1]
			var reach_tiles: float = 48.0 * sc / float(MapView.T)
			if sc > camp or reach_tiles > 4.0:
				bad.append("%s %.2f (%.1f tiles)" % [id, sc, reach_tiles])
	check("1: a dwelling's hearth glows under a campfire's ring, within four tiles", bad.is_empty(), ", ".join(bad))
	check("1: campfires, torches and lanterns as they were", is_equal_approx(camp, 1.6) and is_equal_approx(MapView._light_place({"pos": [0, 0]}, {"footprint": [1, 1], "lamp": true})[1], 2.6), "campfire %.2f" % camp)
	var drawn := 0
	var wrong := 0
	for pair in m.map_view._lights:
		var d: Dictionary = defs.get_def("structures", String(pair[0].type))
		if int(d.get("capacity", 0)) > 0:
			drawn += 1
			if not is_equal_approx(pair[1].texture_scale, MapView.HEARTH_LIGHT):
				wrong += 1
	check("1: the drawn hearth lights are the soft ones (%d)" % drawn, wrong == 0, "%d of %d wider" % [wrong, drawn])


# --- 2 ----------------------------------------------------------------------------------------

func _snow_sim() -> void:
	var defs = m.defs
	var w := World.new()
	w.found(defs, 11, "2026-01-01T00:00:00Z", false)
	w._defs = defs
	var below := float(defs.config.climate.weather.snow_below_c)
	var bad := ""
	var snow := 0
	var rain := 0
	var hours := [3, 9, 14, 20]
	for day in 2 * Clock.year_days(defs.config.calendar):
		for h in hours:
			w.time = (day + 1) * Clock.DAY + h * Clock.HOUR
			Weather.update(w, defs)
			var air := Weather.air_temp(w, defs, w.time)
			var sky := Weather.sky(w, defs)
			if sky == "snow":
				snow += 1
				if air >= below:
					bad = "snow at %.1f °C (day %d %02d:00)" % [air, day, h]
			elif sky == "rain":
				rain += 1
				if air < below:
					bad = "rain at %.1f °C (day %d %02d:00)" % [air, day, h]
	check("2: two years: snow only below %.0f °C, rain only above (%d snowy, %d rainy hours seen)" % [below, snow, rain], bad == "" and snow > 0 and rain > 0, bad)


func _snow_screen() -> void:
	var w = m.world
	var defs = m.defs
	var kept: Dictionary = w.weather.duplicate()
	var kept_t: int = w.time
	# an early spring afternoon (the playtest: snow at 9-12 °C), the day saved as snow (as 0.60 rolled it)
	var cal: Dictionary = defs.config.calendar
	var year_start: int = (Clock.day(w.time) / Clock.year_days(cal)) * Clock.year_days(cal)
	w.time = (year_start + Clock.year_days(cal) + 1) * Clock.DAY + 14 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": -2.0, "sky": "snow", "dry": 0}
	var air := Weather.air_temp(w, defs, w.time)
	await _frames(4)
	var line: String = m.hud._place.text
	check("2: a day saved as snow at %.0f °C reads rain (%s)" % [air, line], air > 1.0 and Weather.sky(w, defs) == "rain" and "Rain" in line and not "Snow" in line, "sky %s" % Weather.sky(w, defs))
	w.weather["offset"] = -30.0
	air = Weather.air_temp(w, defs, w.time)
	await _frames(4)
	line = m.hud._place.text
	check("2: the same day at %.0f °C snows (%s), and says it turned" % [air, line], Weather.sky(w, defs) == "snow" and "Snow" in line and m.hud._toast.text == "The rain has turned to snow.", "sky %s, toast '%s'" % [Weather.sky(w, defs), m.hud._toast.text])
	w.weather = kept
	w.time = kept_t
	await _frames(4)


# --- 3 ----------------------------------------------------------------------------------------

## A world of no villagers in high summer, the player in the open with nothing wild about.
func _open_world() -> World:
	var defs = m.defs
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", false)
	w._defs = defs
	w.time = (int(defs.config.calendar.season_days) + 1) * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	w.pc_entity().pos = Vector2i(120, 170)
	Tiers.update(w, defs)
	_clear_wild(w)
	return w


func _clear_wild(w) -> void:
	for id in w.entity_ids().duplicate():
		var e = w.entities.get(id)
		if e != null and e.kind == "animal":
			Animals.remove(w, e)


func _got_away_sim() -> void:
	var defs = m.defs
	for weapon in ["", "bow"]:
		var w := _open_world()
		var pc = w.pc_entity()
		if weapon != "":
			Inventory.add(pc.inventory, weapon, 1)
			w.ledger_change(weapon, 1)
		Commands.apply(w, defs, {"type": "stance", "intent": "aggressive", "method": "ranged" if weapon != "" else "melee"})
		var a = Animals.spawn_at(w, defs, "rabbit", pc.pos + Vector2i(6, 0))
		var err: String = Commands.apply(w, defs, {"type": "attack", "target": a.id})
		var n0: int = w.events.size()
		for i in 600:
			Sim.step(w, defs)
			if pc.combat.is_empty() and (a.combat.is_empty() or not a.alive):
				break
		var said := false
		for k in range(n0, w.events.size()):
			var ev: Dictionary = w.events[k]
			if ev.kind == "got_away" and ev.who == [pc.id, a.id]:
				said = true
		var label := "with a bow" if weapon != "" else "bare-handed"
		if not a.alive:
			print("  (%s: the rabbit fell, no escape to say)" % label)
			continue
		check("3: %s, the rabbit outran the hunt and it is said (got_away)" % label, err == "" and pc.combat.is_empty() and said, "err '%s', combat %s, said %s" % [err, pc.combat, said])


## A walkable free tile from `lo` to `hi` tiles (Chebyshev) from `at`, nearest first.
func _free_at(w, at: Vector2i, lo: int, hi: int) -> Vector2i:
	for r in range(lo, hi + 1):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = at + Vector2i(dx, dy)
				if w.map.walkable(p) and w.structure_at(p) == null and w.dwelling_at(p) == null:
					return p
	return Vector2i(-1, -1)


func _got_away_screen() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var far := _free_at(w, pc.pos, Combat.NEAR + 2, Combat.NEAR + 20)
	var near := _free_at(w, pc.pos, 2, 4)
	if far.x < 0 or near.x < 0:
		check("3: room about the player for a rabbit", false, "none")
		return
	m._announce_events()
	var a = Animals.spawn_at(w, defs, "rabbit", near)
	Combat.engage(w, defs, pc, a)
	pc.combat["fought"] = true   # (a shot loosed: the fight's end is fight_over)
	a.pos = far                  # out of reach
	var n0: int = w.events.size()
	for i in 6:
		Sim.step(w, defs)
		if pc.combat.is_empty():
			break
	var kinds := []
	for k in range(n0, w.events.size()):
		if pc.id in w.events[k].who:
			kinds.append(w.events[k].kind)
	m._announce_events()
	check("3: on the screen: \"The rabbit got away.\" (%s)" % ", ".join(PackedStringArray(kinds)), "got_away" in kinds and m.hud._toast.text == "The rabbit got away.", "toast '%s'" % m.hud._toast.text)
	Animals.remove(w, a)
	Combat.leave_combat(w, pc)


# --- 4 ----------------------------------------------------------------------------------------

func _hunt_words() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var kept: Array = pc.inventory.duplicate(true)
	var d: Dictionary = defs.get_def("animals", "rabbit")
	var ok := true
	var said := []
	for weapon in ["longbow", "bow", "sling", ""]:
		pc.inventory = kept.filter(func(s): return String(defs.get_def("items", String(s.item)).get("weapon", {}).get("kind", "")) != "ranged")
		if weapon != "":
			Inventory.add(pc.inventory, weapon, 1)
		var words: String = m._hunt_words(pc, d)
		said.append(words)
		var want := ("your %s helps" % String(defs.get_def("items", weapon).label).to_lower()) if weapon != "" else "a ranged weapon helps"
		if not want in words or "hide" in words or ("a sling helps" in words and weapon != "sling") or not "rabbit pelt" in words or not "raw meat" in words:
			ok = false
	pc.inventory = kept
	check("4: a rabbit's Hunt names its meat and pelt and the bow carried", ok, " | ".join(PackedStringArray(said)))
	# on its sheet
	var spot := Vector2i(-1, -1)
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if spot.x < 0 and w.map.walkable(pc.pos + dir * 3) and w.structure_at(pc.pos + dir * 3) == null:
			spot = pc.pos + dir * 3
	if spot.x < 0:
		return
	var a = Animals.spawn_at(w, defs, "rabbit", spot)
	m._open_animal(a)
	var shown := _label_with("It will run")
	check("4: the rabbit's sheet says it (%s)" % shown, shown == m._hunt_words(pc, d), "")
	m.sheet.close()
	Animals.remove(w, a)


func _label_with(part: String) -> String:
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label and part in String(nd.text) and not nd.is_queued_for_deletion():
			return String(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return ""


# --- 5 ----------------------------------------------------------------------------------------

## A standing tile `k` steps (1 or 2) from water or rock that way, the steps between walkable.
func _shore(kind: String, k: int) -> Array:
	var w = m.world
	var from: Vector2i = w.pc_entity().pos
	for r in range(1, 80):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = from + Vector2i(dx, dy)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var ok := true
					for i in k:
						var q: Vector2i = p + d * i
						if not w.map.walkable(q) or w.structure_at(q) != null or w.dwelling_at(q) != null:
							ok = false
					var wall: Vector2i = p + d * k
					if ok and w.map.in_bounds(wall) and not w.map.walkable(wall) and w.map.terrain_at(wall) == kind:
						return [p, d]
	return []


func _water() -> void:
	var w = m.world
	var pc = w.pc_entity()
	for kind in ["stream", "rock"]:
		for k in [1, 2]:
			var c := _shore(kind, k)
			if c.is_empty():
				print("  (no %s in reach to walk into)" % kind)
				continue
			if m.sheet.visible:
				m.sheet.close()
			pc.pos = c[0]
			pc.action = null
			m.hud.toast("", Palette.TEXT, 0.1)
			m._on_pad(c[1])
			var t0: int = w.time
			for i in 120:   # the step (if any) is walked, then the thumb pushes at the edge
				await process_frame
				if pc.pos == c[0] + c[1] * (k - 1) and m._pushing_at_nothing(pc):
					break
			await _frames(3)
			var t1: int = w.time
			var toast: String = m.hud._toast.text
			await _frames(40)
			var label := "%s, %s" % [kind, "pressed at the edge" if k == 1 else "walked up to it"]
			check("5: into the %s: no time runs while pushing (%d s), \"Can't go that way\" said" % [label, w.time - t1],
					w.time == t1 and m._pushing_at_nothing(pc) and m.hud._status.text == "Can't go that way." and toast == "Can't go that way.",
					"walked %d s first, status '%s', toast '%s', action %s" % [t1 - t0, m.hud._status.text, toast, pc.action])
			m._on_pad_released()
			await _frames(3)


# --- 6 ----------------------------------------------------------------------------------------

func _raise_buttons() -> Array:
	var out := []
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and " → " in String(nd.text) and not nd.is_queued_for_deletion():
			out.append(nd)
		for i in range(nd.get_child_count() - 1, -1, -1):
			stack.append(nd.get_child(i))
	return out


func _tiles_said(title: String) -> int:
	var at := title.get_slice(" · ", 1)
	if at == "here":
		return 0
	if at == "beside you":
		return 1
	if at.contains(" tiles "):
		return int(at.get_slice(" ", 0))
	return -1


func _raise_rows() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var home: Rect2i = Places.home_area(w, pc)
	if home.size == Vector2i.ZERO:
		check("6: the player has a home", false, "none")
		return
	var raisable: Array = Places.in_area(w, home).filter(func(s): return Upgrades.target(defs, String(s.type)) != "" and not s.has("span"))
	var by_type := {}
	for s in raisable:
		by_type[String(s.type)] = int(by_type.get(String(s.type), 0)) + 1
	m._open_build_list()
	await _frames(3)
	var bs := _raise_buttons()
	var titles := bs.map(func(b): return String(b.text))
	var placed := titles.all(func(t): return _tiles_said(t) >= 0)
	var sorted := true   # nearest first within each group the sheet puts them in (0.72: a stone watchtower is raised under its own purpose, defence)
	for i in range(1, titles.size()):
		# (0.82: a row that can't be done yet waits at its group's foot, in the same container now that
		# why is inside its button: those are a group of their own, nearest first too)
		if bs[i].get_parent() == bs[i - 1].get_parent() and bs[i].disabled == bs[i - 1].disabled and _tiles_said(titles[i]) < _tiles_said(titles[i - 1]):
			sorted = false
	print("  raise rows: %s" % [titles])
	check("6a: each raise row says where it stands from you (%d rows)" % titles.size(), not titles.is_empty() and placed, "%s" % [titles])
	check("6a: nearest first", sorted, "%s" % [titles])
	var twins := 0
	for t in by_type:
		twins += 1 if int(by_type[t]) > 1 else 0
	if twins > 0:
		var seen := {}
		for t in titles:
			seen[t] = true
		check("6a: rows of the same kind told apart (%d kinds with more than one)" % twins, seen.size() > titles.size() - titles.size() / 2, "%s" % [titles])


func _long_press() -> void:
	if not m.sheet.visible:
		m._open_build_list()
		await _frames(3)
	for b in m.sheet.find_children("*", "Button", true, false):   # 0.82: Paths and Raise what stands are folds: open, as the list was
		if b.has_meta("fold") and not bool(b.get_meta("fold_open", false)) and not b.is_queued_for_deletion():
			b.pressed.emit()
	await _frames(3)
	var sc: ScrollContainer = m.sheet._scroll
	var bar := sc.get_v_scroll_bar()
	await _frames(2)
	if bar.max_value - sc.size.y < 40.0:
		print("  (the Build tab doesn't scroll at this size: %d of %d)" % [sc.size.y, bar.max_value])
		check("6b: the Build tab scrolls", false, "too short to test")
		return
	sc.scroll_vertical = int(bar.max_value)
	await _frames(3)
	# (1.5: the list ends in rows greyed; down there, but with a row that can be pressed at the foot of the view)
	var last := 0.0
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not b.disabled and b.is_visible_in_tree() and b.get_children().any(func(c): return c is Sheet.DogEar):
			last = maxf(last, b.get_global_rect().end.y)
	sc.scroll_vertical = int(minf(bar.max_value, sc.scroll_vertical + last + 20.0 - sc.get_global_rect().end.y))
	await _frames(3)
	var at := sc.scroll_vertical
	# a row with more to say (the folded corner), in sight in the lower part of the list
	var view := sc.get_global_rect()
	var held: Button = null
	var stack: Array = [m.sheet._rows]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and not nd.disabled and nd.get_children().any(func(c): return c is Sheet.DogEar):
			var r: Rect2 = nd.get_global_rect()
			if view.encloses(r) and (held == null or r.position.y > held.get_global_rect().position.y):
				held = nd
		for c in nd.get_children():
			stack.append(c)
	if held == null:
		check("6b: a row to hold in sight at the foot of the Build tab", false, "none")
		return
	var text := held.text
	var p: Vector2 = held.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p
	down.global_position = p
	root.push_input(down, true)
	await create_timer((UI.LONG_MS + 150) / 1000.0).timeout
	var up := down.duplicate()
	up.pressed = false
	root.push_input(up, true)
	await _frames(4)
	var card: bool = m.sheet._detail.visible
	# 0.87: the card is the whole sheet while it is up, the list hidden behind it, unmoved (it used to stay in sight under the card)
	var in_sight: bool = is_instance_valid(held) and not sc.is_visible_in_tree() and m.sheet._card_scroll == at
	check("6b: holding '%s' shows its card and the list waits where it was (%d, was %d)" % [text, m.sheet._card_scroll, at], card and m.sheet._card_scroll > 0 and in_sight and m.sheet._detail_title.text == text,
			"card %s, row in sight %s" % [card, in_sight])
	var kept: int = m.sheet._card_scroll
	# the card tapped away: the list keeps its place
	var cp: Vector2 = m.sheet._detail.get_global_rect().get_center()
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = cp
	tap.global_position = cp
	root.push_input(tap, true)
	var tup := tap.duplicate()
	tup.pressed = false
	root.push_input(tup, true)
	await _frames(6)
	check("6b: the card put away, the list is still down there (%d)" % sc.scroll_vertical, not m.sheet._detail.visible and sc.scroll_vertical >= mini(kept, 40) and sc.scroll_vertical > 0, "card %s, scroll %d" % [m.sheet._detail.visible, sc.scroll_vertical])
	m.sheet.close()


# --- 7 ----------------------------------------------------------------------------------------

## The line under a row's title (the label beside its button), or "" when none.
func _gist_of(label: String) -> Array:
	var stack: Array = [m.sheet._rows]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and String(nd.text).begins_with(label) and not nd.is_queued_for_deletion():
			var box = nd.get_parent()
			if box is VBoxContainer and box != m.sheet._rows and box.get_child_count() > 1 and box.get_child(1) is Label:
				return [String(box.get_child(1).text), box.get_child(1).get_theme_color("font_color")]
			return ["", Color.BLACK]
		for c in nd.get_children():
			stack.append(c)
	return ["", Color.BLACK]


## 0.65: a compact work row's chips, [stat, number, arrow] each, found by its process's row words.
func _chips_of(pid: String) -> Array:
	var words: String = m._row_words(String(m.defs.get_def("processes", pid).label))
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.has_meta("compact") and String(b.text).begins_with(words + " · ") and not b.is_queued_for_deletion():
			var out := []
			for h in b.find_children("*", "HBoxContainer", true, false):
				if h.has_meta("chip"):
					out.append([String(h.get_meta("stat", "")), String(h.get_meta("chip")), String(h.get_meta("mark", ""))])
			return out
	return []


func _craft_gear() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var kept: Array = pc.inventory.duplicate(true)
	# wearing a hide cloak (warmth 9, armour 1; 0.62), holding a sling
	pc.inventory = kept.filter(func(st): return String(defs.get_def("items", String(st.item)).get("slot", "")) != "cloak" and String(defs.get_def("items", String(st.item)).get("weapon", {}).get("kind", "")) != "ranged")
	Inventory.add(pc.inventory, "hide_cloak", 1)
	Inventory.add(pc.inventory, "sling", 1)
	if m.sheet.visible:
		m.sheet.close()
	m.sheet.open("What to make")
	m._do_tabs("craft")
	m._work_rows([["line_a_cloak", ""], ["sew_wool_cloak", "Needs a loom beside you."], ["sew_hide_cloak", ""], ["make_bow", ""]])
	m.sheet.fit()
	await _frames(3)
	# 0.65: the stats are chips on the row, an arrow on each against what is worn or held
	var lined := _chips_of("line_a_cloak")
	var wool := _chips_of("sew_wool_cloak")
	var same := _chips_of("sew_hide_cloak")
	var bow := _chips_of("make_bow")
	print("  rows: %s | %s | %s | %s" % [lined, wool, same, bow])
	check("7: a lined cloak's row: warmth 12, warmer (up) but less armour (0, down) than the hide cloak worn", ["warmth", "12", "up"] in lined and ["armour", "0", "down"] in lined, str(lined))
	check("7: a wool cloak's row (can't make yet): warmth 11 up, armour 0 down", ["warmth", "11", "up"] in wool and ["armour", "0", "down"] in wool, str(wool))
	check("7: a hide cloak's row: warmth 9, armour 1, no arrows (the same as worn)", ["warmth", "9", ""] in same and ["armour", "1", ""] in same, str(same))
	check("7: a bow's row: ranged 8, d6 harder than the sling in hand (up), two hands", ["ranged", "8", ""] in bow and ["damage", "d6", "up"] in bow and bow.any(func(c): return c[0] == "two_handed"), str(bow))
	var card: String = m._item_words("lined_cloak")
	check("7: the lined cloak's card says how it stands", "Against what you have now: warmer but less armour than your hide cloak" in card, card.right(200))
	m.sheet.close()
	pc.inventory = kept
