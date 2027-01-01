extends SceneTree
## 1.6: what the sheets say and what you see on the map, on the real screen (411 x 888). Scenario names
## (`ui_small160::<name>`) are the asks ledger's proof:
##  - the_number_says_why (regard_why): a tap or a hold on what someone thinks of you gives two or three
##    reasons, the biggest first, off the real deeds; nothing between you, it says so;
##  - kindness_says_what_would_help (kindness_ideas): two or three lines at the top of Kindness, over the spare
##    room, with the gifts at the bottom by the hand; the one done is gone from it; the tab opens with nothing to give;
##  - every_gift_fits_its_button (gift_words_fit): what a gift would mean is whole on a half-width button, for
##    every item in the game that can be given, at every grade; and as laid out on the sheet;
##  - one_picture_of_them (one_portrait): one small picture on every tab, none in About; a tap on it opens the
##    large one with what they wear, and Back goes back to the tab;
##  - rest_says_when_you_wake (sleep_when_wake): both long sleeps say when you'd wake, as Sleep.would_wake has it;
##  - your_village_among_the_borders (home_in_borders): Elsewhere's borders begin with yours;
##  - a_village_is_short_of (village_short_of): its own page has the line, and none when nothing is known;
##  - a_smelter_glows_and_burns (smelter_glow): charring it glows, worked it burns, idle neither;
##  - experiments_glow_blue (experiment_glow): round the player at it, and a villager;
##  - floating_words_miss_the_names (floaters_clear_names): words that rise start over a name in their way, and
##    no name fades; hemmed in on all sides they start where they did and the names fade.
##  - an_animals_sheet_has_one_way_out (animal_sheet_close): a companion's sheet has Close and no "Leave it";
##  - cleared_rubble_looks_like_its_field (rubble_ground): on the map, ground rubble was cleared from is drawn as
##    plain grass, not a wood's floor, at once and when the map is painted afresh.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_small160_check.gd -- --world-dir /abs/dir --no-new-world [--only a,b] [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const Regard := preload("res://sim/systems/regard.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Social := preload("res://sim/systems/social.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Known := preload("res://sim/systems/known.gd")
const News := preload("res://sim/systems/news.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Rows := preload("res://view/rows.gd")
const UI := preload("res://view/ui_theme.gd")
const RegardText := preload("res://view/regard_text.gd")

const SCENARIOS := ["the_number_says_why", "kindness_says_what_would_help", "every_gift_fits_its_button", "one_picture_of_them",
		"rest_says_when_you_wake", "your_village_among_the_borders", "a_village_is_short_of", "a_smelter_glows_and_burns",
		"experiments_glow_blue", "floating_words_miss_the_names", "an_animals_sheet_has_one_way_out", "cleared_rubble_looks_like_its_field"]

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var only: Array = []
var sc := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = Array(String(args[i + 1]).split(","))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + "%s: %s" % [sc, name] + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 90000:
		print("FAIL timed out")
		quit(1)
		return true
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _live(c: Node) -> bool:
	return not c.is_queued_for_deletion() and (not (c is CanvasItem) or c.is_visible_in_tree())


## The sheet's words as shown, a line each, top to bottom.
func _text() -> String:
	var out := PackedStringArray()
	for c in m.sheet.find_children("*", "", true, false):
		if not _live(c):
			continue
		if c is Button or c is Label or c is RichTextLabel:
			out.append(String(c.text))
		if c is Button and c.has_meta("inside"):
			out.append(String(c.get_meta("inside")))
	return "\n".join(out)


## The first shown button whose words begin with `head`.
func _button(head: String):
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and String(b.text).begins_with(head):
			return b
	return null


func _open_folds() -> void:
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and b.has_meta("fold") and not bool(b.get_meta("fold_open", false)):
			b.pressed.emit()


func _give(stacks: Array, item: String, k: int) -> void:
	Inventory.add(stacks, item, k)
	m.world.ledger_change(item, k)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(200)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var pc = w.pc_entity()
	m._stop_time()
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	for k in pc.needs:
		pc.needs[k] = 90.0
	m._announce_events()
	for name in SCENARIOS:
		if not only.is_empty() and not name in only:
			continue
		sc = name
		await call(name)
		m.sheet.close()
		await _frames(4)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)



## Somebody grown of another village (`home` false) or yours, awake and beside the player, thinking `regard` of them.
func _beside(regard: float, home := false):
	var w = m.world
	var pc = w.pc_entity()
	pc.ai.erase("chw")   # (nobody has talked with them today)
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or not e.alive or id == pc.id or e.pos == null or e.ai.has("trader") or String(Places.home_id(w, e)) == "" \
				or (Places.home_id(w, e) == Places.home_id(w, pc)) != home:
			continue
		e.pos = pc.pos + Vector2i(1, 0)
		e.action = null
		e.ai["idle_until"] = w.time + 86400
		e.ai.erase("chw")
		w.opinions[Vector2i(e.id, pc.id)] = regard
		return e
	return null


## The rows the player would read under the title, over the spare room; and by the hand.
func _pinned() -> String:
	var out := PackedStringArray()
	for l in m.sheet._pinned.find_children("*", "Label", true, false):
		if _live(l):
			out.append(l.text)
	return "\n".join(out)


# --- regard_why ---------------------------------------------------------------------------------------

func the_number_says_why() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var who = _beside(0.0)
	w.opinions[Vector2i(who.id, pc.id)] = 0.0
	m._open_talk(who, "talk")
	await _frames(4)
	var card := await _why()
	var known: Array = RegardText.reasons(w, m.defs, who, pc)
	check("nothing between you is said, or only their ways and yours", (known.is_empty() and "Nothing much has passed" in card) or (not known.is_empty() and String(known[0]) in card), card)
	await _shot("regard_none")
	_give(pc.inventory, "wool_cloak", 1)
	m._command({"type": "gift", "of": who.id, "item": "wool_cloak", "q": 0, "en": {}})
	Social.chatted(w, m.defs, pc.id, who.id)
	Social.chatted(w, m.defs, pc.id, who.id)
	m._open_talk(who, "talk")
	await _frames(4)
	card = await _why()
	known = RegardText.reasons(w, m.defs, who, pc)
	check("two or three reasons, the biggest first, and the gift among them", known.size() >= 2 and known.size() <= 3 and "You gave them a wool cloak." in card, "%s | %s" % [known, card])
	var at := -1
	var ordered := true
	for r in known:
		var i := card.find(String(r))
		ordered = ordered and i > at
		at = i
	check("a line each, in order", ordered, card)
	check("no long words about chats and favours", not "cold shoulder" in card, card)
	await _shot("regard_why")


## Taps the number in the header; the card's words.
func _why() -> String:
	for c in m.sheet._pinned.find_children("*", "", true, false):
		if c.has_meta("stat") and String(c.get_meta("stat")) == "Regard":
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = true
			ev.position = c.get_global_rect().get_center()
			ev.global_position = ev.position
			c.gui_input.emit(ev)
			ev = ev.duplicate()
			ev.pressed = false
			c.gui_input.emit(ev)
			await _frames(6)
			return _text()
	return "(no number)"


# --- kindness_ideas -----------------------------------------------------------------------------------

func kindness_says_what_would_help() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var who = _beside(5.0)
	pc.inventory = pc.inventory.filter(func(s): return not Kindness.giftable(m.defs, String(s.item)))
	m._open_talk(who, "kindness")
	await _frames(6)
	check("the tab opens with nothing to give", String(m._talk_tab) == "kindness", String(m._talk_tab))
	check("and says so", "You carry nothing to give" in _text(), _text().right(300))
	await _shot("kindness_bare")
	_give(pc.inventory, "wool_cloak", 2)
	_give(pc.inventory, "bow", 2)
	_give(pc.inventory, "handaxe", 2)
	_give(pc.inventory, "hide_boots", 2)
	m._open_talk(who, "kindness")
	await _frames(6)
	var list: Array = RegardText.ideas(w, m.defs, pc, who, func(i, q): return m._worn_or_held(pc, i, q))
	var top := _pinned()
	check("two or three lines", list.size() >= 2 and list.size() <= 3, str(list))
	var at := -1
	var ok := true
	for i in list:
		var f := top.find(String(i.text))
		ok = ok and f > at
		at = f
	check("under their name, the most use first", ok, "%s | %s" % [list, top])
	var a: Control = m.sheet._pinned
	var give = null
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and String(b.text).begins_with("Give ") and give == null:
			give = b
	check("the gifts are under the spare room", give != null and give.get_global_rect().position.y > a.get_global_rect().end.y + 40.0, "%s, %s" % [a.get_global_rect(), give.get_global_rect() if give != null else "no gift"])
	await _shot("kindness")
	for k in 6:
		Social.chatted(w, m.defs, pc.id, who.id)
	var again: Array = RegardText.ideas(w, m.defs, pc, who, func(i, q): return m._worn_or_held(pc, i, q)).filter(func(i): return i.k == "chat")
	check("no chat when they have had enough of talking", again.is_empty(), str(again))


# --- gift_words_fit -----------------------------------------------------------------------------------

func every_gift_fits_its_button() -> void:
	var pc = m.world.pc_entity()
	var who = _beside(5.0)
	_give(pc.inventory, "wool_cloak", 1)
	_give(pc.inventory, "steel_pickaxe", 2)
	_give(pc.inventory, "yellow_peasant_clothes", 2)
	_give(pc.inventory, "iron_fishing_rod", 2)
	m._open_talk(who, "kindness")
	await _frames(6)
	var widths := []
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and String(b.text).begins_with("Give "):
			for l in b.find_children("*", "Label", true, false):
				if l.has_meta("note"):
					widths.append(l.size.x)
					check("whole on the sheet: %s" % b.text, l.text in ["A meaningful gift", "A small gift", "Hardly a gift"] and _wide(l) <= l.size.x, "%s: %.0f in %.0f" % [l.text, _wide(l), l.size.x])
	await _shot("gifts")
	check("some gifts were laid out", widths.size() >= 4, str(widths))
	var room: float = widths.min() if not widths.is_empty() else 0.0
	var bad := PackedStringArray()
	var n_items := 0
	for id in m.defs.ids("items"):
		if not Kindness.giftable(m.defs, id):
			continue
		n_items += 1
		for q in Quality.WORDS.size():
			var words := RegardText.gift_words(Kindness.warmth_of(m.world, m.defs, pc, who, id, q))
			if UI.font(400).get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(12)).x > room:
				bad.append("%s: %s" % [id, words])
	check("and for every item that can be given (%d)" % n_items, bad.is_empty() and n_items > 40, ", ".join(bad))


func _wide(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


# --- one_portrait -------------------------------------------------------------------------------------

func _pictures() -> Array:
	return m.sheet.find_children("*", "TextureRect", true, false).filter(func(t): return _live(t) and t.has_meta("portrait"))


func one_picture_of_them() -> void:
	var who = _beside(40.0)
	for tab in ["talk", "kindness", "ask", "trade", "about"]:
		m._open_talk(who, tab)
		await _frames(4)
		if String(m._talk_tab) != tab:
			continue
		check("one picture on %s" % tab, _pictures().size() == 1, str(_pictures().size()))
	await _shot("about")
	var small: Vector2 = _pictures()[0].size
	var b = _pictures()[0].get_parent()
	check("a button a thumb can find", b is Button and b.size.x >= 44.0 and b.size.y >= 44.0, str(b))
	b.pressed.emit()
	await _frames(6)
	var big: Array = _pictures()
	check("the large one, from a tap", big.size() == 1 and big[0].size.y > small.y * 1.8, "%s, small %s" % [big.map(func(t): return t.size), small])
	await _shot("portrait_large")
	var back = _button("Back")
	check("and back", back != null)
	if back != null:
		back.pressed.emit()
		await _frames(4)
		check("to the tab it came from", String(m._talk_tab) == "about" and who.name in _text() and _pictures()[0].get_parent() is Button, String(m._talk_tab))


# --- sleep_when_wake ----------------------------------------------------------------------------------

func rest_says_when_you_wake() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var day: int = w.time - w.time % 86400
	w.time = day + 21 * 3600
	pc.needs.rest = 20.0
	m._open_rest()
	await _frames(4)
	for row in [["Sleep til rested", false], ["Sleep until morning", true]]:
		var b = _button(row[0])
		var wake: Dictionary = Sleep.would_wake(w, m.defs, pc, row[1])
		var said := String(b.get_meta("note", "")) if b != null else ""
		check("%s says when you'd wake" % row[0], said.begins_with("You'd wake about ") and said.contains(m._wake_words(wake).substr(17, 5)), "%s; %s" % [said, wake])
	await _shot("rest_exhausted")
	pc.needs.rest = 60.0   # (less tired: rested before the morning, so the two differ)
	m._open_rest()
	await _frames(4)
	check("less tired, the two wake at different times", String(_button("Sleep til rested").get_meta("note", "")) != String(_button("Sleep until morning").get_meta("note", "")), _text())
	check("and not the short rests", _button("Nap") == null or not String(_button("Nap").get_meta("note", "")).begins_with("You'd wake"))
	await _shot("rest")


# --- home_in_borders ----------------------------------------------------------------------------------

func your_village_among_the_borders() -> void:
	var w = m.world
	var home := Places.home_id(w, w.pc_entity())
	m._open_realm("elsewhere")
	await _frames(6)
	var stats := []
	for c in m.sheet._rows.find_children("*", "", true, false):
		if _live(c) and c.has_meta("stat"):
			stats.append(String(c.get_meta("stat")))
	check("yours first, then the rest", stats.size() >= 2 and String(stats[0]) == Places.label(w, home) and stats.count(stats[0]) == 1, "%s, home %s" % [stats, Places.label(w, home)])
	check("without what would raise it (that is on your own page)", not "To raise it" in _text())
	await _shot("borders")


# --- village_short_of ---------------------------------------------------------------------------------

func a_village_is_short_of() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var pid := Places.home_id(w, _beside(0.0))
	pc.ai["news"] = []
	m._open_village_known(pid)
	await _frames(4)
	check("nothing known, no line", not "Short of" in _text(), _text())
	m.sheet.close()
	News.learn(w, pc, {"k": "prices", "p": pid, "t": w.time - 2 * 86400, "w": {"hide": roundi(float(Trade.base_worth(m.defs, "hide")) * 30.0)}, "f": 10})
	News.learn(w, pc, {"k": "store_empty", "p": pid, "t": w.time})
	m._open_village_known(pid)
	await _frames(4)
	check("what it is short of, and how long ago", "Food (today) and hides (2d ago)" in _text(), _text())
	check("and not that food is fairly priced in the same breath", not "Food: Fair" in _text() and not "Food: Cheap" in _text(), _text())
	await _shot("village_short_of")


# --- the map ------------------------------------------------------------------------------------------

func _open_box(size: Vector2i) -> Vector2i:
	var w = m.world
	for r in range(0, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var o: Vector2i = w.pc_entity().pos + Vector2i(dx, dy)
				var ok := true
				for y in size.y:
					for x in size.x:
						var p := o + Vector2i(x, y)
						if ok and (not w.map.in_bounds(p) or not w.map.terrain_at(p) in ["grass", "meadow"] or w.structure_at(p) != null):
							ok = false
				if ok:
					return o
	return Vector2i(-1, -1)


## The mean colour of the screen round `at` (map pixels), `r` map pixels each way.
func _colour(at: Vector2, r: float) -> Color:
	var img := root.get_texture().get_image()
	var c: Vector2 = m.map_view.get_global_transform_with_canvas() * at
	var k: float = m.map_view.get_global_transform_with_canvas().get_scale().x
	var sum := Vector3.ZERO
	var n_px := 0
	for y in range(int(c.y - r * k), int(c.y + r * k)):
		for x in range(int(c.x - r * k), int(c.x + r * k)):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				var p := img.get_pixel(x, y)
				sum += Vector3(p.r, p.g, p.b)
				n_px += 1
	sum /= maxf(1.0, n_px)
	return Color(sum.x, sum.y, sum.z)


func a_smelter_glows_and_burns() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	var o := _open_box(Vector2i(6, 6))
	var s = w.add_structure(m.defs, "smelter", o + Vector2i(2, 1), 0.0)
	pc.pos = o + Vector2i(0, 5)
	pc.action = null
	var who = _beside(0.0)
	who.pos = o + Vector2i(5, 5)
	var mouth := Vector2(o + Vector2i(2, 1)) * 16.0 + Vector2(16, 20)
	var day: int = w.time - w.time % 86400
	for hour in [12, 23]:
		w.time = day + hour * 3600
		var tag := "day" if hour == 12 else "night"
		s.erase("char")
		who.action = null
		who.pos = o + Vector2i(5, 5)
		m.map_view.refresh()
		await _frames(40)
		var fx = m.map_view._fx
		check("idle by %s: nothing" % tag, not fx.smelters_drawn.has(int(s.id)), str(fx.smelters_drawn))
		var idle := _colour(mouth, 6.0)
		await _shot("smelter_idle_" + tag)
		s["char"] = {"t": 0, "n": 0, "by": pc.id}
		await _frames(40)
		check("charring by %s: it glows" % tag, fx.smelters_drawn.get(int(s.id), "") == "glow", str(fx.smelters_drawn))
		var glow := _colour(mouth, 6.0)
		check("and is seen to", glow.r > idle.r + 0.05, "%s, idle %s" % [glow, idle])
		await _shot("smelter_glow_" + tag)
		s.erase("char")
		who.pos = o + Vector2i(2, 3)
		who.action = {"type": "work", "process": _smelt(), "left": 9999, "labour_s": 9999}
		await _frames(40)
		check("worked by %s: it burns" % tag, fx.smelters_drawn.get(int(s.id), "") == "burn", str(fx.smelters_drawn))
		var burn := _colour(mouth, 6.0)
		check("and is seen to, more than charring", burn.r + burn.g > idle.r + idle.g + 0.1, "%s, idle %s" % [burn, idle])
		await _shot("smelter_burn_" + tag)
	who.action = null
	pc.pos = was
	w.time = day + 12 * 3600
	m.map_view.refresh()


func _smelt() -> String:
	for id in m.defs.ids("processes"):
		var p: Dictionary = m.defs.get_def("processes", id)
		if String(p.get("requires", {}).get("station_tag", p.get("requires", {}).get("station", ""))) == "smelter":
			return id
	return "smelt_iron"


func experiments_glow_blue() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	var o := _open_box(Vector2i(7, 7))
	pc.pos = o + Vector2i(2, 3)
	var who = _beside(0.0)
	who.pos = o + Vector2i(5, 3)
	var day: int = w.time - w.time % 86400
	var fx = m.map_view._fx
	for hour in [12, 23]:
		w.time = day + hour * 3600
		var tag := "day" if hour == 12 else "night"
		pc.action = null
		who.action = null
		m.map_view.refresh()
		await _frames(40)
		check("nobody at it by %s, nothing" % tag, fx.experiments_drawn.is_empty(), str(fx.experiments_drawn))
		var at := (Vector2(pc.pos) + Vector2(0.5, 0.5)) * 16.0
		var before := _colour(at, 14.0)
		for e in [pc, who]:
			e.action = {"type": "experiment", "spell": "glimmer"}
			e.ai["experiment"] = {"spell": "glimmer", "since": w.time, "until": w.time + 4 * 3600, "pct": 10}
		await _frames(40)
		check("round the player and the villager by %s" % tag, pc.id in fx.experiments_drawn and who.id in fx.experiments_drawn, str(fx.experiments_drawn))
		var after := _colour(at, 14.0)
		check("and it is blue", after.b - after.r > before.b - before.r + 0.03, "%s, before %s" % [after, before])
		await _shot("experiment_" + tag)
	for e in [pc, who]:
		e.action = null
		e.ai.erase("experiment")
	pc.pos = was
	w.time = day + 12 * 3600
	m.map_view.refresh()


# --- floaters_clear_names -----------------------------------------------------------------------------

func floating_words_miss_the_names() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var mv = m.map_view
	var was: Vector2i = pc.pos
	var o := _open_box(Vector2i(9, 9))
	pc.pos = o + Vector2i(4, 6)
	var folk := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != pc.id and e.pos != null and folk.size() < 12:
			folk.append(e)
		elif e.kind in ["person", "animal", "child"] and id != pc.id and e.pos != null and (e.pos - pc.pos).length() < 14.0:
			e.pos = o + Vector2i(-30, 0) if w.map.in_bounds(o + Vector2i(-30, 0)) else o + Vector2i(30, 0)
	for i in folk.size():
		folk[i].action = null
		folk[i].pos = o + (Vector2i(4, 5) if i == 0 else Vector2i(30, 0))   # one stood up the screen, their name in the way
	m.map_view.refresh()
	await _frames(30)
	var crossed := 0
	for k in 4:   # the player's own words, and the villager's
		mv.float_text(pc.id if k % 2 == 0 else folk[0].id, "Found firewood")
		await _frames(1)
		for f in 100:
			await process_frame
			if not mv._faded.is_empty():
				crossed += 1
		await _frames(30)
	check("no name fades where there is a way round", crossed == 0, "%d frames with a name faded" % crossed)
	mv.float_text(pc.id, "Found firewood")
	await _shot("floater")
	await _frames(140)
	for i in folk.size():   # a wall of names up the screen
		folk[i].pos = o + Vector2i(4, 5 - i)
	m.map_view.refresh()
	await _frames(30)
	mv.float_text(pc.id, "Found firewood")
	var l: Label = mv._floats[-1]
	var faded := false
	var from := l.position.y
	for f in 60:
		await process_frame
		faded = faded or not mv._faded.is_empty()
	check("hemmed in, it starts where it did and the names fade", faded and from >= mv._pc.position.y - 31.0, "from %.0f, faded %s" % [from - mv._pc.position.y, faded])
	await _shot("floater_crowd")
	pc.pos = was
	m.map_view.refresh()


func an_animals_sheet_has_one_way_out() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var Companion = load("res://sim/systems/companion.gd")
	var dog = load("res://sim/systems/animals.gd").spawn_at(w, m.defs, "dog", _open_box(Vector2i(3, 3)) + Vector2i(1, 1))
	pc.pos = dog.pos + Vector2i(-1, 0)
	for k in 6:
		Companion.eat(w, m.defs, pc, dog, "dried_meat")
	m._open_animal(dog)
	await _frames(6)
	check("your dog's sheet is headed Dog", m.sheet.visible and String(m.sheet._title.text) == "Dog", String(m.sheet._title.text))
	check("no \"Leave it\", and Close is there", _button("Leave it") == null and m.sheet.close_button.is_visible_in_tree(), _text().substr(0, 300))
	await _shot("dog")


func cleared_rubble_looks_like_its_field() -> void:
	var w = m.world
	var mv = m.map_view
	var at := _open_box(Vector2i(7, 7)) + Vector2i(3, 3)
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			w.map.set_terrain(at + Vector2i(dx, dy), "grass")
	var Work = load("res://sim/systems/work.gd")
	Work.work_out(w, m.defs, at, "rubble")
	check("rubble isn't drawn as cleared wood", not mv._is_cleared(at))
	Work.work_out(w, m.defs, at)
	check("picked clean it is grass", w.map.terrain_at(at) == "grass", w.map.terrain_at(at))
	check("and drawn as grass", not mv._is_cleared(at) and not at in mv._cleared_tiles())
