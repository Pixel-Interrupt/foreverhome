extends SceneTree
## 0.54.2 the herd's feed on the real screen: the store sheet and the Food sheet's "At home" say
## the animals' days beside the people's ("And about ... of hay for the 3 goats..."), the chore
## board has "The animals' feed" with the winter's want, and the season card's "Your animals" is
## the board's very line (view/feed_words.gd).
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_feed0542_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_feed0542.py runs it.

const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Places := preload("res://sim/systems/places.gd")
const Commands := preload("res://sim/core/commands.gd")
const FeedWords := preload("res://view/feed_words.gd")

var m
var n := 0
var failed := 0
var stage := 0
var wait := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet._rows.find_children("*", "Label", true, false):
		if not c.is_queued_for_deletion():
			bits.append(c.text)
	return "\n".join(bits)


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _process(_d: float) -> bool:
	n += 1
	if n > 6000:
		check("the screen came up and the checks ran in time", false, "stage %d" % stage)
		_finish()
		return false
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 4:
		return false
	if wait > 0:
		wait -= 1
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	match stage:
		0:
			m._stop_time()
			var sd := int(defs.config.calendar.season_days)
			w.time = (2 * sd + 1) * Clock.DAY + 10 * Clock.HOUR   # autumn day 2
			w.weather = {"day": Clock.day(w.time), "offset": 0.0}
			m._season_seen = "autumn"
			m._season_due = ""
			for id in w.entity_ids():
				w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
			var area := Places.area(w, home)
			for k in [["goat", 3], ["hen", 4]]:
				for i in int(k[1]):
					Livestock.keep(w, defs, String(k[0]), home, Livestock.herd_spot(w, defs, home, area.get_center()), 1)
			var store: Dictionary = Places.stores(w, defs, area)[0]
			for item in ["hay", "barley", "barley_seed", "oats"]:   # 0.70: oats feed goats and hens too
				var have := Inventory.count(store.storage, item)
				if have > 0:
					Inventory.take(store.storage, item, have)
					w.ledger_change(item, -have)
			Inventory.add(store.storage, "hay", 20)
			Inventory.add(store.storage, "barley", 40)
			w.ledger_change("hay", 20)
			w.ledger_change("barley", 40)
			# the player beside that store
			var at := Vector2i(-1, -1)
			for dy in range(-3, 5):
				for dx in range(-3, 5):
					var p := Vector2i(int(store.pos[0]) + dx, int(store.pos[1]) + dy)
					if at.x < 0 and w.map.walkable(p) and Commands.store_near(w, defs, p) == store:
						at = p
			check("a tile beside the home's store", at.x >= 0)
			pc.pos = at
			m.map_view.refresh()
			m._pack_tab = "store"
			m._open_pack()
			stage = 1
			wait = 10
		1:
			var text := _sheet_text()
			var days: String = FeedWords.days(w, defs, home)[0]
			# 0.66.1 (playtest: "<food>: 88 days for <people>x7. Rinse and repeat"): chips, the animals' the same way
			var chips: Array = m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("chip") and not h.is_queued_for_deletion())
			check("the store sheet has the food days as chips", chips.any(func(h): return String(h.get_meta("stat", "")) == "food") and chips.any(func(h): return String(h.get_meta("stat", "")) == "people"), str(chips.map(func(h): return h.get_meta("chip"))))
			check("and the animals' beside them: [goat]×3 grazing (%s)" % days, days.contains("the 3 goats") and days.contains("grazing") and chips.any(func(h): return String(h.get_meta("chip")) == "×3") and chips.any(func(h): return String(h.get_meta("chip")) == "grazing"), str(chips.map(func(h): return h.get_meta("chip"))))
			m.sheet.close()
			m._open_chores(home)
			stage = 2
			wait = 10
		2:
			var text := _sheet_text()
			var line: String = FeedWords.winter(w, defs, home)[0]
			check("the chore board has the animals' feed", text.to_lower().contains("the animals' feed") and text.contains("At home: "), text)
			# 0.57 (barley counted once): of the 40 barley, the hens' figure has what their winter wants
			check("and the winter's want, short of hay", line == "For winter: goats want about 45 hay or oats (have 20: bring in 25 more); hens about 30 barley, seed, or oats (have 30: enough)." and text.contains(line), line + "\n" + text)
			var herd: String = m._herd_words("autumn", "winter")
			check("the season card's Your animals is the board's line", herd == line, herd)
			var card: Array = m._season_words("autumn").filter(func(r): return String(r[0]) == "Your animals")
			check("and the season card shows it", not card.is_empty() and String(card[0][1]) == line, str(card))
			Inventory.add(pc.inventory, "hay", 5)
			w.ledger_change("hay", 5)
			check("what the player carries is said after it", String(m._herd_words("autumn", "winter")) == line + " You carry 5 hay besides.", m._herd_words("autumn", "winter"))
			m.sheet.close()
			m._open_need("food")
			stage = 3
			wait = 10
		3:
			var text := _sheet_text()
			var fchips: Array = m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("chip") and not h.is_queued_for_deletion()).map(func(h): return String(h.get_meta("chip")))
			check("the Food sheet's At home line, and the animals' after it as chips (0.66.1)", text.contains("At home: food for about") and "grazing" in fchips and "×3" in fchips, text + " " + str(fchips))
			m.sheet.close()
			_finish()
	return false
