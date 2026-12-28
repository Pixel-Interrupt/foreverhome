extends SceneTree
## The designer's notes on the screen (branch ui072), on the real screen, headless:
##  - doing words: "When someone is casting warding the little pop notification is 'Wardinging'":
##    every process's and every spell's label made a doing word reads right (no "-inging", no
##    "Firebolting"), the floater over someone channelling Warding says "Casting Warding", and the
##    chore board's "is milking" shares the rule ("digging", not "diging")
##  - toasts: "just show the most recent 2 and do a notification history button": two at most up,
##    every one kept (a hundred at most) and listed by the bell beside the status line, newest
##    first, with the game's time
##  - tap again: "the button should look different. Give it a light blue glow": a sheet's sure
##    button, a compact one, a nav button, the menu's Wipe and the new world's Cancel glow while
##    armed and lose it when they fire or go back, giving back whatever style they had
##  - the screen: Zoom a small magnifier in the top bar beside Menu (and in a fight), Realm where
##    Zoom was (over Pack), the Almanac in the village card where Realm was; nothing past the
##    screen's edge, the date unclipped, the menu still fits
##  - take all: a pile's or a store's every stack into the pack by the take command, as much as
##    fits (and it says so), and of someone else's store only what was kept for you
##  - the Arena setup row has no "+1 armoury" chip
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_ui072_check.gd -- [--only name] [--shots /abs/dir]
## Scenarios: ing, toasts, glow, layout, takeall, arena. Prints PASS/FAIL per step, then
## "ALL PASS" or "FAILED n".

const MapView := preload("res://view/map_view.gd")
const DoingWords := preload("res://view/doing_words.gd")
const Chores := preload("res://view/chores.gd")
const Rows := preload("res://view/rows.gd")
const HUD := preload("res://view/hud.gd")
const NewWorldScreen := preload("res://view/new_world_screen.gd")
const ArenaView := preload("res://view/arena_view.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Commands := preload("res://sim/core/commands.gd")
const Theft := preload("res://sim/systems/theft.gd")
const Places := preload("res://sim/systems/places.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Palette := preload("res://view/palette.gd")
const Clock := preload("res://sim/core/clock.gd")

const SCENARIOS := ["ing", "toasts", "glow", "layout", "takeall", "arena"]

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var only := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = String(args[i + 1])
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 400000:
		print("FAIL timed out")
		quit(1)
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
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _going(c: Node) -> bool:
	while c != null:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b) and b.is_visible_in_tree())


func _title() -> String:
	return String(m.sheet._title.text) if m.sheet.get("_title") != null else ""


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(3)
	var w = m.world
	for nid in m.defs.ids("needs"):
		w.pc_entity().needs[nid] = 100.0
	if only != "" and not only in SCENARIOS:
		check("--only names a scenario (%s)" % ", ".join(SCENARIOS), false, only)
	for s in SCENARIOS:
		if only != "" and s != only:
			continue
		print("--- %s" % s)
		await call("_" + s)
		m.sheet.close()
		m.menu.hide()
		m.hud.toast("")
		await _frames(2)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- 1. doing words ------------------------------------------------------------------------------

## A doing word that reads right: ends -ing, never doubled -ing, never a stray -eing.
static func _reads(word: String) -> bool:
	var v := word.to_lower()
	if not v.ends_with("ing") or v.ends_with("inging") and not v in ["bringing", "singing", "slinging", "stinging", "swinging", "ringing", "stringing", "springing"]:
		return false
	if v.ends_with("eing") and not v in ["seeing", "being", "hoeing", "dyeing", "fleeing", "agreeing"]:
		return false
	return true


func _ing() -> void:
	var defs = m.defs
	var bad := []
	var labels := 0
	for id in defs.ids("processes"):
		var label := String(defs.get_def("processes", id).get("label", ""))
		if label == "":
			continue
		labels += 1
		var out: String = MapView._ing(label)
		var first := out.get_slice(" ", 0)
		if not _reads(first) or out.substr(first.length()) != label.substr(label.get_slice(" ", 0).length()) or first[0] != first[0].to_upper():
			bad.append("%s -> %s" % [label, out])
	check("every process's label as a doing word reads right (%d labels)" % labels, bad.is_empty() and labels > 100, str(bad))
	bad = []
	var spells := 0
	for id in defs.ids("spells"):
		spells += 1
		var label := String(defs.get_def("spells", id).get("label", ""))
		var out: String = DoingWords.spell(defs, id)
		var ok := _reads(out.get_slice(" ", 0)) and not out.to_lower().contains("inging")
		if String(defs.get_def("spells", id).get("kind", "")) == "enchant":
			ok = ok and out == "Casting " + label
		if not ok:
			bad.append("%s -> %s" % [label, out])
	check("every spell's label being worked reads right (%d spells)" % spells, bad.is_empty() and spells > 20, str(bad))
	var cases := {"Warding": "Warding", "Dig roots": "Digging roots", "Make a spear": "Making a spear", "Tie a net": "Tying a net",
			"Hoe the rows": "Hoeing the rows", "See to it": "Seeing to it", "Spin wool": "Spinning wool", "Open the gate": "Opening the gate",
			"Bring water": "Bringing water", "Sew a tunic": "Sewing a tunic", "Dry meat": "Drying meat", "Draw water": "Drawing water",
			"Cut poles": "Cutting poles", "Chop wood": "Chopping wood", "Bury the dead": "Burying the dead", "Edit": "Editing", "Knit": "Knitting"}
	bad = []
	for label in cases:
		if DoingWords.of_label(label) != String(cases[label]):
			bad.append("%s -> %s (not %s)" % [label, DoingWords.of_label(label), cases[label]])
	check("the rule's own cases (an -ing word stays, tie/hoe/see, doubling, open/edit)", bad.is_empty(), str(bad))
	var spell_cases := {"warding": "Casting Warding", "warmth_weave": "Casting Warmth-weave", "flame_edge": "Casting Flame edge",
			"tend_land": "Tending the land", "firebolt": "Casting Firebolt"}
	bad = []
	for sp in spell_cases:
		if defs.has("spells", sp) and DoingWords.spell(defs, sp) != String(spell_cases[sp]):
			bad.append("%s -> %s" % [sp, DoingWords.spell(defs, sp)])
	check("spells: an enchantment is cast, a deed is done (Casting Warding, Tending the land)", bad.is_empty(), str(bad))
	# the floater itself: someone channelling Warding
	var w = m.world
	var who = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc and e.tier == 1:
			who = e
			break
	if who != null:
		var was = who.action
		who.action = {"type": "channel", "spell": "warding", "since": w.time, "until": w.time + 3600}
		var said: String = m.map_view._doing_words(who)
		who.action = {"type": "channel", "spell": "tend_land", "since": w.time, "until": w.time + 3600}
		var said2: String = m.map_view._doing_words(who)
		who.action = was
		check("the pop over someone casting Warding: \"%s\" (Tend the land: \"%s\")" % [said, said2], said == "Casting Warding" and said2 == "Tending the land", "%s / %s" % [said, said2])
	# the chore board's words
	var chore := {"Dig roots: 3 ready.": "digging", "Milk the goats: 3 ready.": "milking", "Spin wool": "spinning", "Bury Hale: a grave": "burying",
			"Feed the goats: 2 of 3 hungry.": "feeding", "Shear the sheep: 2 ready.": "shearing", "Cut hay": "cutting it"}
	bad = []
	for t in chore:
		if Chores._doing(t) != String(chore[t]):
			bad.append("%s -> %s" % [t, Chores._doing(t)])
	check("the chore board's \"is digging\" follows the same rule", bad.is_empty(), str(bad))


# --- 2. toasts and the bell ------------------------------------------------------------------

func _toasts() -> void:
	var hud = m.hud
	hud.toast("")
	hud.clear_history()
	var said := ["You have learned Firebolt.", "Foraging: level 12.", "The rain has turned to snow.", "Stored 3 roots.", "The fire in the hut has gone out."]
	for t in said:
		hud.toast(t, Palette.TEXT, 30.0)
	await _frames(3)
	var up: Array = hud.toasts_up()
	check("two toasts up at most, the newest two (%s)" % " / ".join(up), up == [said[3], said[4]] and hud._toast.text == said[4], str(up))
	check("...all five kept for the bell", hud.history.map(func(h): return String(h.text)) == said, str(hud.history.map(func(h): return h.text)))
	var r: Rect2 = hud._toast_panel.get_global_rect()
	var sr: Rect2 = hud.history_button.get_global_rect()
	# 1.2: this check plays the shared world (user://world), and other checks leave it as they find it:
	# on rel120 the player was leading a band on a raid, so the band's orders row (0.79) stood between
	# the toasts and the status line, as it is meant to. The toasts sit just over whichever is on top.
	var under: Rect2 = hud.orders_row.get_global_rect() if hud.orders_row.is_visible_in_tree() else sr
	check("the two sit just over the status line (or the band's orders over it), the bell beside it", r.end.y <= under.position.y + 0.5 and r.end.y >= under.position.y - 30.0 and hud.history_button.is_visible_in_tree(), "%s / %s / %s" % [r, under, sr])
	await _shot("toasts_two")
	hud.toast(said[4], Palette.TEXT, 30.0)   # the same words again at once: one entry
	check("the same words again at once are one entry", hud.history.size() == 5, str(hud.history.size()))
	hud.history_button.pressed.emit()
	await _frames(4)
	var lines: Array = m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("history") and not _going(h))
	var listed: Array = lines.map(func(h): return String(h.get_meta("history")))
	var r2 := said.duplicate()
	r2.reverse()
	check("the bell opens the notifications, newest first (%d)" % listed.size(), _title() == "Notifications" and listed == r2, "%s %s" % [_title(), listed])
	var times: Array = lines.map(func(h): return String(h.get_child(0).text)) if not lines.is_empty() else []
	var clock := "%02d:%02d" % [Clock.hour(m.world.time), Clock.minute(m.world.time)]
	check("...each with the game's time (%s)" % clock, not times.is_empty() and times.all(func(t): return t == clock), str(times))
	var heads: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return not _going(l)).map(func(l): return String(l.text))
	check("...under the day (Today)", heads.any(func(t): return t.to_lower() == "today"), str(heads))
	await _shot("history_sheet")
	m.sheet.close()
	for i in 150:
		hud.toast("Toast %d" % i, Palette.TEXT, 1.0)
	check("a hundred kept, the oldest let go (%d; first %s)" % [hud.history.size(), hud.history[0].text], hud.history.size() == HUD.HISTORY_MOST and String(hud.history[0].text) == "Toast 50", "")
	hud.toast("")
	check("clearing the toasts keeps the history", hud.history.size() == HUD.HISTORY_MOST, "")
	hud.clear_history()
	hud.history_button.pressed.emit()
	await _frames(3)
	check("an empty history says so", _title() == "Notifications" and heads.size() >= 0 and m.sheet._rows.find_children("*", "Label", true, false).any(func(l): return not _going(l) and String(l.text) == "Nothing yet."), "")
	m.sheet.close()


# --- 3. tap again glows ----------------------------------------------------------------------

func _lit(b: Button) -> bool:
	var sb = b.get_theme_stylebox("normal")
	return Rows.glowing(b) and sb is StyleBoxFlat and sb.border_color == Rows.GLOW and sb.shadow_size > 0


func _wait_unarmed(b: Button) -> void:
	await _wait_out(func(): return is_instance_valid(b) and (Rows.armed(b) or Rows.glowing(b)), Rows.SURE_MS)


## Waits while `busy` holds, for at most both `ms` and more of the wall clock (the button reads it)
## and of the frames' clock (the tree's timers run on it: with --fixed-fps it lags the wall's when
## frames are slow, under xvfb or on a loaded machine, and runs ahead when they are quick).
func _wait_out(busy: Callable, ms: int) -> void:
	var wall_until := Time.get_ticks_msec() + ms + 2000
	var frames := 0
	var most := int((ms + 2000) / 1000.0 * 60.0)   # (at --fixed-fps 60)
	while busy.call() and (Time.get_ticks_msec() < wall_until or frames < most) and frames < most * 20:
		await process_frame
		frames += 1


func _glow() -> void:
	var fired := {"a": 0, "c": 0}
	m.sheet.open("A deed")
	var b: Button = m.sheet.sure_action("Do the deed", "", true, func(): fired.a += 1)
	var c: Button = m.sheet.sure_compact({"words": "Take it down", "act": func(): fired.c += 1})
	var nv: Button = m.sheet.nav("Somewhere", "", true, Callable())
	m.sheet.fit()
	await _frames(3)
	check("unarmed, nothing glows", not Rows.glowing(b) and not Rows.glowing(c) and not b.has_theme_stylebox_override("normal"), "")
	b.pressed.emit()
	await _frames(2)
	check("one tap arms it: \"%s\", lit light blue" % b.text, fired.a == 0 and Rows.armed(b) and b.text.ends_with("Tap again") and _lit(b), b.text)
	await _shot("tap_again_glow")
	b.pressed.emit()
	await _frames(2)
	check("the second does it, and the glow goes with its words", fired.a == 1 and not Rows.glowing(b) and not b.has_theme_stylebox_override("normal") and b.text == "Do the deed", b.text)
	c.pressed.emit()
	await _frames(2)
	check("a compact row glows too", fired.c == 0 and Rows.armed(c) and _lit(c), "")
	await _wait_unarmed(c)
	check("...left alone it goes back, unlit", fired.c == 0 and not Rows.armed(c) and not Rows.glowing(c) and not c.has_theme_stylebox_override("normal"), "")
	var parchment = nv.get_theme_stylebox("normal")
	Rows.sure_press(nv, Callable())
	check("a nav button (its own parchment) glows", _lit(nv), "")
	Rows._sure_off(nv)
	check("...and gets its own parchment back", nv.get_theme_stylebox("normal") == parchment and not Rows.glowing(nv), "")
	m.sheet.close()
	# 0.98 (wipe_removed): the menu has no Wipe button to glow any more
	check("the menu has no Wipe button", not "wipe_button" in m.menu, "")
	var nw = NewWorldScreen.new()
	root.add_child(nw)
	nw.build(Vector2.ZERO, m.defs, true)
	nw.set_process(false)   # (no map made behind it: a worker making one when it is freed would crash)
	await _frames(3)
	nw.back()
	check("the new world's Cancel: \"Tap again\", lit", nw._back.text == "Tap again" and _lit(nw._back), nw._back.text)
	await _wait_out(func(): return Rows.glowing(nw._back), NewWorldScreen.CANCEL_ARMED_MS)
	check("...left alone, Cancel again, unlit", nw._back.text == "Cancel" and not Rows.glowing(nw._back), nw._back.text)
	nw.queue_free()
	await _frames(2)


# --- 4. the screen's layout ------------------------------------------------------------------

func _layout() -> void:
	var hud = m.hud
	var vw: float = m.get_viewport().get_visible_rect().size.x
	var top: Rect2 = hud.top_panel.get_global_rect()
	var zr: Rect2 = hud.zoom_button.get_global_rect()
	var menu_b: Button = null
	for b in hud.top_panel.find_children("*", "Button", true, false):
		if String(b.text) == "Menu":
			menu_b = b
	var mr: Rect2 = menu_b.get_global_rect() if menu_b != null else Rect2()
	check("Zoom: a small icon in the top bar, just left of Menu (%s, Menu %s)" % [zr, mr], top.encloses(zr) and zr.size.x <= 48.0 and zr.size.x >= 30.0 and zr.end.x <= mr.position.x   # (1.1 hud_whitespace: a smaller zoom and menu, 32)
			and mr.position.x - zr.end.x <= 12.0 and absf(zr.get_center().y - mr.get_center().y) < 3.0 and String(hud.zoom_button.text) == "", "")
	var zi: int = m.map_view.zoom_index
	hud.zoom_button.pressed.emit()
	check("...and it zooms", m.map_view.zoom_index != zi, "")
	hud.zoom_button.pressed.emit()
	var rr: Rect2 = hud.realm_button.get_global_rect()
	var pr: Rect2 = hud._pack_button.get_global_rect()
	check("Realm where Zoom was: over Pack, as wide (%s / %s)" % [rr, pr], absf(rr.position.x - pr.position.x) < 1.0 and absf(rr.size.x - pr.size.x) < 1.0 and rr.end.y <= pr.position.y + 0.5 and String(hud.realm_button.text) == "Realm", "")
	var past := []
	for c in hud.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and c.get_global_rect().end.x > vw + 0.5:
			past.append("%s %s" % [c.name, c.get_global_rect()])
	check("nothing on the screen ends past its right edge", past.is_empty(), str(past))
	hud.show_clock("Autumn, day 28 · Year 99", "23:59", "-14°C · Snow · The far reaches")
	await _frames(3)
	var f: Font = hud._date.get_theme_font("font")
	var need: float = f.get_string_size(hud._date.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hud._date.get_theme_font_size("font_size")).x
	check("the longest date still fits beside the clock, Zoom and Menu (%.0f of %.0f px)" % [need, hud._date.size.x], need <= hud._date.size.x + 0.5, "")
	m._refresh_hud()
	await _shot("hud_top_and_pad")
	hud.realm_button.pressed.emit()
	await _frames(4)
	check("Realm opens the Realm", m.sheet.visible and _title() == "Realm", _title())
	await _shot("realm_from_pad")
	m.sheet.close()
	m._open_menu()
	await _frames(6)
	var realm_left := false
	var almanac = null
	for b in m.menu.find_children("*", "Button", true, false):
		if not b.is_visible_in_tree():
			continue
		if String(b.text) == "Realm":
			realm_left = true
		if String(b.text) == "Almanac":
			almanac = b
	var home_grid = m.menu._home_card_head.get_parent().get_child(1) if m.menu._home_card_head != null else null
	check("the menu: no Realm; the Almanac in the village card, where Realm was (third)", not realm_left and almanac != null and home_grid != null and almanac.get_parent() == home_grid and almanac.get_index() == 2, "%s" % [almanac.get_parent() if almanac != null else null])
	check("the world's line has the card to itself", m.menu._world_info.get_parent() is VBoxContainer, str(m.menu._world_info.get_parent()))
	var sc: ScrollContainer = m.menu._scroll
	check("the menu still fits the screen", sc.get_child(0).size.y <= sc.size.y + 0.5, "%s > %s" % [sc.get_child(0).size.y, sc.size.y])
	await _shot("menu")
	almanac.pressed.emit()
	await _frames(4)
	check("the Almanac opens from there", m.almanac.visible, "")
	m.almanac.hide()
	m.menu.hide()
	# in a fight
	var w = m.world
	var pc = w.pc_entity()
	var wolf = Animals.spawn_at(w, m.defs, "wolf", pc.pos + Vector2i(3, 0))
	if wolf != null:
		Combat.engage(w, m.defs, wolf, pc)
		var t := 0
		while not hud.in_fight_mode() and t < 60:
			await process_frame
			t += 1
		await _frames(3)
		check("a fight: Zoom stays (0.80: the fight's top row, by Menu), the bell stays, Realm and Pack go", hud.in_fight_mode() and hud.fight_zoom_button.is_visible_in_tree() and hud.history_button.is_visible_in_tree()
				and not hud.realm_button.is_visible_in_tree() and not hud._pack_button.is_visible_in_tree(), "fight %s" % hud.in_fight_mode())
		var fr: Rect2 = hud.hold_button.get_global_rect()
		check("...and the Fight toggle has its row", fr.size.x > vw * 0.8, str(fr))
		await _shot("fight")
		Combat.leave_combat(w, pc)
		Combat.leave_combat(w, wolf)
		wolf.alive = false
		t = 0
		while hud.in_fight_mode() and t < 120:
			await process_frame
			t += 1
		check("after it, Realm and Pack are back", hud.realm_button.is_visible_in_tree() and hud._pack_button.is_visible_in_tree(), "")


# --- 5. take all -----------------------------------------------------------------------------

func _give(e, item: String, qty: int) -> void:
	Inventory.add(e.inventory, item, qty)
	m.world.ledger_change(item, qty)


func _take_all_button():
	for b in _buttons():
		if b.has_meta("take_all"):
			return b
	return null


func _takeall() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	# (the world may be one an earlier run left: whatever the pack holds, a strong back for the first part)
	var strength = pc.attributes.get("strength", 10)
	pc.attributes["strength"] = 60
	# a pile where you stand: put down from the pack
	var light := ["berries", "roots", "poles"]
	var have := light.filter(func(it): return defs.has("items", it))
	for it in have:
		_give(pc, it, 3)
		m._command({"type": "drop", "item": it, "qty": 3})
	var pile = Commands.store_near(w, defs, pc.pos)
	check("a pile to take from (%s)" % [pile.storage.map(func(s): return "%s %d" % [s.item, s.qty]) if pile != null else "none"], pile != null and Commands.is_loose(defs, pile), "")
	if pile == null:
		return
	var on_pile := 0
	var before := {}
	for st in pile.storage:
		on_pile += int(st.qty)
		before[String(st.item)] = Inventory.count(pc.inventory, String(st.item)) + Inventory.count(pile.storage, String(st.item))
	m._pack_tab = "store"
	m._open_pack()
	await _frames(3)
	var ta = _take_all_button()
	check("the pile's sheet has Take all ×%d" % (int(ta.get_meta("take_all")) if ta != null else 0), ta != null and int(ta.get_meta("take_all")) == on_pile and on_pile >= 3 * have.size(), "")
	await _shot("take_all_pile")
	if ta != null:
		ta.pressed.emit()
	await _frames(3)
	var all_in: bool = before.keys().all(func(it): return Inventory.count(pc.inventory, it) == int(before[it]))
	check("...it all comes into the pack, and the pile is gone", all_in and not w.structures.has(pile), "%s" % [pc.inventory])
	var up_now := " / ".join(m.hud.toasts_up())   # (every toast up: a fight's line nearby may come after it)
	check("...said: \"%s\"" % up_now, up_now.contains("Took all"), up_now)
	m.sheet.close()
	for it in have:   # (back out of the pack)
		Inventory.take(pc.inventory, it, 3)
		w.ledger_change(it, -3)
	pc.attributes["strength"] = strength
	# more than the pack can carry: what fits, and it says so
	var heavy := ""
	var fits := 0
	for id in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		if float(d.get("weight", 0.0)) >= 2.0 and not d.has("carry_mult") and not d.has("slot") and not d.has("weapon"):
			fits = Inventory.room_for(defs, pc, id)
			if fits >= 2:
				heavy = id
				break
	if heavy == "":   # (a pack already at its limit: a stronger back, so something fits)
		pc.attributes["strength"] = 60
		for id in defs.ids("items"):
			var d: Dictionary = defs.get_def("items", id)
			if float(d.get("weight", 0.0)) >= 2.0 and not d.has("carry_mult") and not d.has("slot") and not d.has("weapon"):
				fits = Inventory.room_for(defs, pc, id)
				if fits >= 2:
					heavy = id
					break
	check("something heavy the pack has room for some of (%s, %d)" % [heavy, fits], heavy != "", "")
	if heavy == "":
		return
	var many := fits + 4
	_give(pc, heavy, many)
	m._command({"type": "drop", "item": heavy, "qty": many})
	pile = Commands.store_near(w, defs, pc.pos)
	m._pack_tab = "store"
	m._open_pack()
	await _frames(3)
	ta = _take_all_button()
	if ta != null:
		ta.pressed.emit()
	await _frames(3)
	var took := Inventory.count(pc.inventory, heavy)
	check("too much: the pack takes what it can carry (%d of %d %s), the rest stays" % [took, many, heavy], took == fits and pile != null and Inventory.count(pile.storage, heavy) == many - fits and Inventory.weight(defs, pc.inventory) <= Inventory.carry_limit(defs, pc) + 0.001, "")
	up_now = " / ".join(m.hud.toasts_up())
	check("...and says so: \"%s\"" % up_now, up_now.contains("Took %d of %d: the pack is full." % [fits, many]), up_now)
	await _shot("take_all_partial")
	m.sheet.close()
	Inventory.take(pc.inventory, heavy, took)
	w.ledger_change(heavy, -took)
	if pile != null and w.structures.has(pile):
		var left := Inventory.count(pile.storage, heavy)
		Inventory.take(pile.storage, heavy, left)
		w.ledger_change(heavy, -left)
		Commands.clear_empty_piles(w, defs)
	# someone else's store: only what was kept for you
	var theirs = null
	for s in w.structures:
		if s.has("storage") and Places.is_store(defs, s) and not Commands.is_loose(defs, s) and Theft.owner(w, defs, s, pc) != "" and not s.storage.is_empty():
			var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
			var spot: Vector2i = Places.beside(w, defs, s, at)
			if spot != Vector2i(-1, -1):
				var was = pc.pos
				pc.pos = spot
				if Commands.store_near(w, defs, pc.pos) == s:
					theirs = s
					break
				pc.pos = was
	check("someone else's store to try", theirs != null, "")
	if theirs == null:
		return
	var kept_item := "berries" if defs.has("items", "berries") else String(theirs.storage[0].item)
	Inventory.add(theirs.storage, kept_item, 2)
	w.ledger_change(kept_item, 2)
	Theft.keep(theirs, pc, kept_item, 2)
	var mine: int = mini(Theft.kept(theirs, pc, kept_item), Inventory.count(theirs.storage, kept_item))   # (2, or more an earlier run left kept)
	pc.attributes["strength"] = 60   # (room for them, whatever the pack holds)
	var their_count := 0
	for st in theirs.storage:
		their_count += int(st.qty)
	var events: int = w.events.size()
	var in_pack: int = Inventory.count(pc.inventory, kept_item)
	m._pack_tab = "store"
	m._open_pack()
	await _frames(3)
	ta = _take_all_button()
	check("their store: Take all is only what was kept for you (×%d)" % (int(ta.get_meta("take_all")) if ta != null else 0), ta != null and int(ta.get_meta("take_all")) == mine and mine >= 2, "")
	if ta != null:
		ta.pressed.emit()
	await _frames(3)
	var after := 0
	for st in theirs.storage:
		after += int(st.qty)
	var stolen := false
	for i in range(events, w.events.size()):
		if String(w.events[i].kind) == "theft":
			stolen = true
	check("...those come, nothing of theirs, nothing stolen", Inventory.count(pc.inventory, kept_item) == in_pack + mine and after == their_count - mine and not stolen, "%d -> %d, stolen %s" % [their_count, after, stolen])
	m.sheet.close()
	pc.attributes["strength"] = strength


# --- 6. the Arena setup ---------------------------------------------------------------------

func _arena() -> void:
	var src := FileAccess.get_file_as_string("res://view/arena_view.gd")
	check("the Arena's setup row has no armoury count (\"+1 armoury\" went under the switch)", not src.contains("+%d armoury") and not src.contains("_draw_chips("), "")
	m.arena.open_setup()
	await _frames(4)
	if m.sheet.visible:
		var chips := []
		for b in _buttons():
			if b.has_meta("stance_of"):
				for l in b.find_children("*", "Label", true, false):
					chips.append(String(l.text))
		check("...and none shows on the setup's rows (%d words)" % chips.size(), not chips.any(func(t): return t.contains("armoury")), str(chips))
		await _shot("arena_setup")
		m.arena.leave()
		await _frames(4)
