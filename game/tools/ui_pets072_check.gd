extends SceneTree
## 0.72: a starving pet calls on you, on the real screen (sim/systems/pets.gd, main.gd
## `_open_pet_call`; playtest: "if it's starving get it to meow at you in a talk dialogue with some
## 'maybe it's hungry' text"):
##  - a starving cat beside the player opens a talk sheet: "The cat meows at you, over and over.",
##    "Maybe they're hungry.", Feed it (from the pack) and Not now; it opens once
##  - Feed it feeds it (its hunger gone, the fish out of the pack, the call answered, the sheet shut)
##  - a dog's sheet has its own words; closed without an answer it isn't opened again, and the
##    status line keeps it ("Tap them to feed them."); its own sheet has Feed them, which feeds it
##  - not over another sheet: a call raised while one is open waits for it to close
##  - the almanac's cat page says it comes to you when it's hungry
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_pets072_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Palette := preload("res://view/palette.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Pets := preload("res://sim/systems/pets.gd")
const Clock := preload("res://sim/core/clock.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 20000:
		print("FAIL timed out")
		quit(1)
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _going(c: Node) -> bool:
	while c != null:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if _going(nd):
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


func _button(label: String) -> Button:
	for b in m.sheet.find_children("*", "Button", true, false):
		if not _going(b) and b.is_visible_in_tree() and String(b.text).begins_with(label):
			return b
	return null


func _open(w, at: Vector2i) -> Vector2i:
	var p := at
	for i in 40:
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
		p += Vector2i(1, 0) if i % 2 == 0 else Vector2i(0, 1)
	return p


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(3)
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 400 * Clock.DAY   # (no offers over the sheets)
	m.sheet.close()
	if m.season_card.visible:
		m.season_card.hide()
	for nid in defs.ids("needs"):
		pc.needs[nid] = 100.0
	pc.action = null
	var area := Places.area(w, Places.home_id(w, pc))
	pc.pos = _open(w, area.get_center())
	await _frames(2)

	# --- a cat ---
	var cat := Livestock.keep(w, defs, "cat", Places.home_id(w, pc), _open(w, pc.pos + Vector2i(1, 0)))
	cat.needs["food"] = 8.0
	Inventory.add(pc.inventory, "dried_fish", 2)
	w.ledger_change("dried_fish", 2)
	Tiers.update(w, defs)
	Pets.tick(w, defs, cat, 2)
	check("beside the player, starving, the cat calls", not Pets.pending(w, defs).is_empty(), str(pc.ai.get("pet_call", {})))
	await _frames(7)
	var t := _sheet_text()
	check("a talk sheet opens", m.sheet.visible, "")
	check("\"The cat meows at you, over and over.\"", t.contains("The cat meows at you, over and over."), t.substr(0, 400))
	check("\"Maybe they're hungry.\"", t.contains("Maybe they're hungry."), t.substr(0, 400))
	var feed := _button("Feed them")
	check("Feed it, from the pack", feed != null and not feed.disabled and t.contains("dried fish from your pack"), t.substr(0, 400))
	check("Not now", _button("Not now") != null, t.substr(0, 400))
	if feed != null:
		feed.pressed.emit()
	await _frames(3)
	check("Feed it feeds it", not Pets.hungry(defs, cat) and Inventory.count(pc.inventory, "dried_fish") == 1, "food %.0f" % float(cat.needs.food))
	check("the call is answered and the sheet shut", not pc.ai.has("pet_call") and not m.sheet.visible, "")
	await _frames(7)
	check("and it isn't opened again", not m.sheet.visible, _sheet_text().substr(0, 200))

	# --- a dog ---
	var dog = load("res://sim/systems/animals.gd").spawn_at(w, defs, "dog", _open(w, pc.pos + Vector2i(0, 1)))
	check("a stray dog's name isn't blue", m.map_view.name_colour(dog) != Palette.ON_MAP_PET, "")
	Inventory.add(pc.inventory, "dried_meat", 6)
	w.ledger_change("dried_meat", 6)
	for k in 6:
		Companion.feed(w, defs, pc, dog)
		dog.ai["fed_at"] = w.time - Companion.FEED_REST
	check("(the dog follows the player)", Companion.keeper(w, dog) == pc, "")
	# 0.99 (pet_names_blue; the designer: "Show companion pets (dogs, cats) names in blue, not white")
	check("a kept cat's and a companion dog's names are blue", m.map_view.name_colour(cat) == Palette.ON_MAP_PET and m.map_view.name_colour(dog) == Palette.ON_MAP_PET, "%s %s" % [m.map_view.name_colour(cat), m.map_view.name_colour(dog)])
	dog.needs["food"] = 8.0
	dog.pos = _open(w, pc.pos + Vector2i(0, 1))
	# A call raised over an open sheet waits for it.
	m._open_animal(cat)
	await _frames(2)
	Pets.tick(w, defs, dog, 2)
	await _frames(7)
	check("a call waits while another sheet is open", m.sheet.visible and not _sheet_text().contains("whines"), _sheet_text().substr(0, 200))
	m.sheet.close()
	for i in 90:   # (the sheet slides away first)
		await process_frame
		if m.sheet.visible and _sheet_text().contains("whines"):
			break
	t = _sheet_text()
	check("then the dog's sheet: \"The dog whines and barks at you, over and over.\"", m.sheet.visible and t.contains("The dog whines and barks at you, over and over."), t.substr(0, 400))
	check("its Feed them from the pack (dried meat)", _button("Feed them") != null and t.contains("from your pack"), t.substr(0, 400))
	m.sheet.close()   # put by without an answer
	await _frames(6)
	check("closed without an answer, it isn't opened again", not m.sheet.visible, _sheet_text().substr(0, 200))
	var status: String = m.hud._status.text
	check("the status line keeps it", status.contains("whines and barks") and status.contains("Tap them to feed them."), status)
	m._open_animal(dog)
	await _frames(2)
	var row := _button("Feed them")
	check("the dog's own sheet has Feed them", row != null and not row.disabled, _sheet_text().substr(0, 400))
	if row != null:
		row.pressed.emit()
	await _frames(3)
	check("which feeds it", not Pets.hungry(defs, dog) and int(dog.ai.get("fed_day", -1)) == Clock.day(w.time), "food %.0f" % float(dog.needs.food))
	m.sheet.close()
	await _frames(3)
	check("and the call is gone from the status line", not String(m.hud._status.text).contains("Tap them to feed them."), m.hud._status.text)

	# --- the almanac ---
	var page: String = m._almanac_words("animal:cat")
	check("the almanac's cat page: it comes to you when it's hungry", page.contains("comes to you") and page.contains("meows at you"), page)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
