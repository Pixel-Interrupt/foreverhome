extends SceneTree
## 0.80 on the real screen: the fight's screen redone (the designer, 2026-12-06: "no teammate panel,
## no target panel, no spell bar"; you set a stance, everything else is automatic, and you watch).
##  - The top bar is one row of icons: Menu, Zoom, Formation, Stance, in that order. No fight bar:
##    no intent, method, card or Flee button anywhere on the screen.
##  - Along the bottom, stacked: the fight log with the bell beside it; the map's own needs bar (the
##    very widget, moved down), the screen's width, two rows, its last chip HP and STR; Fight/Pause
##    at the very bottom.
##  - Nothing runs past the right edge.
##  - The Stance sheet has Flee (red, first), the intents, the methods and the cards; Flee from it runs.
##  - The log holds only the four kinds of line (what you do, what's done to you, an ally slain and by
##    whom, a foe slain and by whom), and they don't toast; the bell opens the log's history.
##  - Floaters in a fight are only the big ones (kills, crits, flight, a formation's moments).
##  - Fight/Pause pauses the fight and runs it again.
##  - Out of the fight the map's screen is back, the needs bar at the top again.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_fight080_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const EventText := preload("res://view/event_text.gd")
const FightLog := preload("res://view/fight_log.gd")
const Palette := preload("res://view/palette.gd")
const StanceCards := preload("res://view/stance_cards.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 40000:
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


## Frames of the fight going on, the player kept on their feet (the wolf is sturdy and the fight long).
func _fight_frames(k: int) -> void:
	var pc = m.world.pc_entity()
	for i in k:
		await process_frame
		if pc.hp < pc.hp_max / 2:
			pc.hp = pc.hp_max
			pc.attributes["strength"] = maxi(int(pc.attributes.get("strength", 10)), 8)


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(3)
	var path := shots.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("SHOT " + path)


func _over_right() -> String:
	var width: float = root.get_visible_rect().size.x
	for c in m.hud.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and c.get_global_rect().end.x > width + 1.0:
			return "%s '%s' ends at %.0f of %.0f" % [c.get_class(), c.get("text") if c.get("text") != null else "", c.get_global_rect().end.x, width]
	return ""


func _sheet_text() -> String:
	var out := PackedStringArray()
	for nd in m.sheet.find_children("*", "", true, false):
		if nd is CanvasItem and not nd.is_visible_in_tree():
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(String(nd.text))
	return "\n".join(out)


## Every Button showing on the HUD, by its words.
func _hud_buttons() -> Array:
	var out := []
	for b in m.hud.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			out.append(String(b.text))
	return out


## The lowest visible thing of the HUD's bottom block.
func _lowest() -> Control:
	var best: Control = null
	for c in m.hud._bottom.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and c.size.y > 0.0 and (best == null or c.get_global_rect().end.y > best.get_global_rect().end.y + 0.5):
			best = c
	return best


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var hud = m.hud
	var mv = m.map_view
	var pc = w.pc_entity()
	load("res://sim/systems/trouble.gd").place_entity(w, load("res://sim/systems/places.gd").home_id(w, pc)).ai["head"] = pc.id   # 0.97: a new world's start village chooses its own head; the check was written for a head
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offer cards over the fight)
	pc.action = null
	pc.stance = {"intent": "defensive", "method": "melee"}
	await _frames(5)
	check("off a fight: the map's top row, the needs bar up top", not hud.in_fight_mode() and not hud.fight_row.is_visible_in_tree()
			and hud._map_row.is_visible_in_tree() and hud._needs_grid.get_parent() == hud._top_box and not hud.stats_panel.visible, "")

	# --- a fight: a sturdy wolf, so it lasts ---------------------------------------------------
	pc.hp_max = 30
	pc.hp = 30
	var wolf = Animals.spawn_at(w, defs, "wolf", pc.pos + Vector2i(2, 0))
	wolf.hp_max = 900
	wolf.hp = 900
	Combat.engage(w, defs, wolf, pc)
	await _frames(12)
	check("a fight puts the screen in its fight mode", hud.in_fight_mode(), "combat %s" % [pc.combat])
	hud.toast("")

	# Layout: the top row
	var row: Array = [hud.fight_menu_button, hud.fight_zoom_button, hud.formation_button, hud.fight_stance_button]
	var shown := row.all(func(b): return b.is_visible_in_tree())
	var ys := row.map(func(b): return b.get_global_rect().position.y)
	var xs := row.map(func(b): return b.get_global_rect().position.x)
	check("top: one row of icons, Menu, Zoom, Formation, Stance", shown and absf(ys[0] - ys[3]) < 1.0 and xs[0] < xs[1] and xs[1] < xs[2] and xs[2] < xs[3]
			and row.all(func(b): return String(b.text) == ""), "shown %s ys %s xs %s" % [shown, ys, xs])
	check("top: the map's row (date, time, Menu, Zoom) hidden, the needs bar gone from it", not hud._map_row.is_visible_in_tree() and hud._needs_grid.get_parent() != hud._top_box, "")
	check("top: nothing else in the top bar", hud.top_panel.get_global_rect().end.y <= hud.fight_row.get_global_rect().end.y + 40.0,
			"top bar ends %.0f, row %.0f" % [hud.top_panel.get_global_rect().end.y, hud.fight_row.get_global_rect().end.y])
	var words := _hud_buttons()
	var bar_words := ["Flee", "Cards", "Rouse the house"]
	for kind in ["intents", "methods"]:
		for id in defs.listed(kind):
			bar_words.append(String(defs.get_def(kind, id).get("label", id)))
	var stray := words.filter(func(t): return bar_words.has(t))
	check("no fight bar: no intent, method, card or Flee button on the screen", stray.is_empty(), "%s" % [stray])

	# Layout: the bottom, stacked
	var log_r: Rect2 = hud._log_box.get_global_rect()
	var bell_r: Rect2 = hud.history_button.get_global_rect()
	var stats_r: Rect2 = hud.stats_panel.get_global_rect()
	var hold_r: Rect2 = hud.hold_button.get_global_rect()
	var width: float = root.get_visible_rect().size.x
	check("bottom: the log with the bell beside it, in one row", hud._log_box.is_visible_in_tree() and hud.history_button.is_visible_in_tree()
			and bell_r.position.x >= log_r.end.x - 1.0 and log_r.position.y < bell_r.end.y and bell_r.position.y < log_r.end.y, "log %s bell %s" % [log_r, bell_r])
	check("bottom: the status line gives way to the log", not hud._status_stack.is_visible_in_tree(), "")
	check("bottom: the stats bar under the log, Fight/Pause under that", hud.stats_panel.is_visible_in_tree() and stats_r.position.y >= maxf(log_r.end.y, bell_r.end.y) - 1.0
			and hold_r.position.y >= stats_r.end.y - 1.0, "log %s stats %s hold %s" % [log_r, stats_r, hold_r])
	check("bottom: Fight/Pause at the very bottom", absf(_lowest().get_global_rect().end.y - hold_r.end.y) < 1.0, "lowest %s, hold %s" % [_lowest(), hold_r])
	check("bottom: Fight/Pause wide and tall", hold_r.size.x >= width - 40.0 and hold_r.size.y >= hud.FIGHT_BUTTON_H - 1.0, "%s" % hold_r)
	check("stats: the map's own needs bar, moved (one widget, not a second)", hud._needs_grid.get_parent() == hud.stats_panel
			and hud.find_children("*", "GridContainer", true, false).filter(func(g): return g.is_visible_in_tree()).size() == 1, "")
	check("stats: the screen's width", stats_r.size.x >= width - 40.0, "%s of %.0f" % [stats_r, width])
	var chip_ys := {}
	var chips := 0
	for c in hud._needs_grid.get_children():
		if c.is_visible_in_tree():
			chips += 1
			chip_ys[roundi(c.get_global_rect().position.y)] = true
	check("stats: two rows high", chip_ys.size() == 2, "%d chips on %d rows" % [chips, chip_ys.size()])
	var body: String = hud._chips["_body"].name.text
	var body_state: String = hud._chips["_body"].state.text
	check("stats: HP and STR on its last chip", body.begins_with("HP %d/%d" % [pc.hp, pc.hp_max]) and body_state.begins_with("STR"), "%s / %s" % [body, body_state])
	var sl: Label = hud._chips["_body"].state
	var sw: float = sl.get_theme_font("font").get_string_size(sl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sl.get_theme_font_size("font_size")).x
	check("stats: the STR word fits its chip, not cut", sw <= sl.size.x + 0.5, "'%s' %.0f in %.0f" % [sl.text, sw, sl.size.x])
	var over := _over_right()
	check("nothing runs past the right edge", over == "", over)

	# --- the screen mid-fight, in a picture (its own lines in the log) --------------------------
	await _fight_frames(150)
	pc.hp = 21   # (a fight's HP, not a full bar; and the fight doesn't end the player)
	await _shot("fight080_screen")

	# --- the log: only the four kinds -------------------------------------------------------
	var hale = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id and Combat.same_side(w, e, pc):
			hale = e
			break
	check("there is someone of the player's side to tell of", hale != null, "")
	for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		if w.map.walkable(pc.pos + d):   # (beside the player: in sight, so what they do is told or not by its kind alone)
			hale.pos = pc.pos + d
			break
	hale.action = null
	m._stop_time()
	m._fight_paused = true   # (the fight waits while the lines are laid: none of its own come between)
	await _frames(4)
	var e0: int = w.events.size()
	var t0: int = hud.fight_lines.size()
	var toasts0: Array = hud.toasts_up()
	w.record("attacked", [pc.id, wolf.id], {"target": wolf.id, "damage": 3, "method": "melee"}, false)                     # mine
	w.record("attacked", [wolf.id, pc.id], {"target": pc.id, "damage": 4, "method": "melee"}, false)                      # at me
	w.record("killed", [wolf.id, hale.id], {"victim": hale.id, "animal": ""}, false)                                        # an ally slain
	w.record("killed", [hale.id, wolf.id], {"victim": wolf.id, "animal": wolf.animal}, false)                               # a foe slain
	w.record("injured", [pc.id], {"injury": "scar"}, false)                                                                 # at me
	w.record("attacked", [hale.id, wolf.id], {"target": wolf.id, "damage": 5, "method": "melee"}, false)                  # not said
	w.record("morale_broke", [wolf.id], {"animal": wolf.animal}, false)                                                    # not said
	w.record("ally_joined", [hale.id, pc.id], {"for": pc.id}, false)                                                        # not said (theirs)
	w.record("rallied", [hale.id], {"intent": "defensive"}, false)                                                         # not said
	await _frames(4)
	var lines: Array = hud.fight_lines.slice(t0).map(func(l): return String(l.text))
	var evs: Array = w.events.slice(e0).filter(func(ev): return ev.kind in m.COMBAT_EVENTS)
	var want := []
	var dropped := []
	for ev in evs:
		var k := FightLog.kind(w, pc, ev)
		(want if k != "" else dropped).append(EventText.told(ev, w, defs))
	check("the sorting: the five said, the four not, by their kinds", want.size() >= 5 and dropped.size() >= 4, "want %s dropped %s" % [want, dropped])
	var kinds := {}
	for ev in evs:
		kinds[FightLog.kind(w, pc, ev)] = true
	check("all four kinds are there", kinds.has(FightLog.MINE) and kinds.has(FightLog.AT_ME) and kinds.has(FightLog.ALLY_SLAIN) and kinds.has(FightLog.FOE_SLAIN), "%s" % [kinds.keys()])
	var extra := lines.filter(func(l): return not want.has(l))
	var missing := want.filter(func(l): return not lines.has(l))
	check("the log holds only the four kinds of line", extra.is_empty() and missing.is_empty(), "extra %s missing %s" % [extra, missing])
	check("what isn't said isn't in it: a housemate's blow, a wolf's nerve", dropped.all(func(l): return not lines.has(l)), "%s" % [dropped])
	var toasted: Array = hud.toasts_up().filter(func(t): return not toasts0.has(t))
	check("fight lines don't toast", toasted.filter(func(t): return want.has(t) or dropped.has(t)).is_empty(), "%s" % [toasted])
	var shown_log: Array = hud.log_shown()
	check("the log row shows the last two lines", shown_log[1] == lines[lines.size() - 1] and shown_log[0] == lines[lines.size() - 2], "%s" % [shown_log])

	# --- what floats: only the big moments ----------------------------------------------------
	var f0: int = mv.floated.size()
	var h0: int = mv.floats_hushed
	w.record("attacked", [pc.id, wolf.id], {"target": wolf.id, "damage": 3, "method": "melee"}, false)                         # -3: hushed
	w.record("attacked", [pc.id, wolf.id], {"target": wolf.id, "damage": 9, "critical": true, "method": "melee"}, false)      # Crit! -9
	w.record("engaged", [wolf.id, pc.id], {}, false)                                                                          # Attacks!: hushed
	w.record("covered", [pc.id, pc.id], {"for": pc.id}, false)                                                                # Covers: hushed
	w.record("gave_ground", [wolf.id], {"from": pc.id}, false)                                                                # hushed
	w.record("holds_line", [pc.id], {}, false)                                                                                # Holding the line
	w.record("went_in", [wolf.id], {}, false)                                                                                 # Charges!
	w.record("fled", [wolf.id], {"animal": wolf.animal}, false)                                                               # Runs!
	w.record("killed", [pc.id, wolf.id], {"victim": wolf.id, "animal": wolf.animal}, false)                                    # Slays the wolf
	await _frames(4)
	var floated: Array = mv.floated.slice(f0)
	var big := floated.filter(func(t): return t.begins_with("Crit!") or t == "Holding the line" or t == "Charges!" or t == "Runs!" or t.begins_with("Slays"))
	check("in a fight only the big moments float", floated.size() == big.size() and big.size() == 5, "%s" % [floated])
	check("the rest are kept from floating", mv.floats_hushed - h0 >= 4, "%d hushed" % (mv.floats_hushed - h0))
	await _frames(30)
	check("nothing else floated in the fight meanwhile (no intents, no xp)", mv.floated.slice(f0 + floated.size()).all(func(t): return t.begins_with("Crit!") or t == "Holding the line" or t == "Charges!" or t == "Runs!" or t == "Got away" or t == "Panics" or t.begins_with("Slays")),
			"%s" % [mv.floated.slice(f0 + floated.size())])

	# --- Fight/Pause ------------------------------------------------------------------------
	m._fight_paused = false
	if not hud.hold_button.button_pressed:
		hud.hold_button.button_pressed = true
	await _fight_frames(20)
	var t_run: int = w.time
	await _fight_frames(30)
	check("the fight runs by itself, the button says Pause", hud.hold_button.button_pressed and hud.hold_button.text == "Tap to pause" and w.time > t_run, "%s, %d s" % [hud.hold_button.text, w.time - t_run])
	pc.hp = maxi(pc.hp, 15)
	hud.hold_button.button_pressed = false   # (a tap: emits toggled)
	await _frames(6)
	var t_paused: int = w.time
	await _fight_frames(40)
	check("tapped, it pauses: the button says Fight and the clock stands", not hud.hold_button.button_pressed and hud.hold_button.text == "Fight" and w.time == t_paused and hud.in_fight_mode(),
			"%s, %d s" % [hud.hold_button.text, w.time - t_paused])
	hud.hold_button.button_pressed = true
	await _fight_frames(30)
	check("tapped again, the fight goes on", hud.hold_button.button_pressed and hud.hold_button.text == "Tap to pause" and w.time > t_paused, "%s" % hud.hold_button.text)

	# --- the bell: the log's history ----------------------------------------------------------
	hud.history_button.pressed.emit()
	await _frames(8)
	var st := _sheet_text()
	check("the bell in a fight opens the log's history", m.sheet.visible and st.contains("Fight log") and want.all(func(l): return st.contains(l)), st.left(400))
	m.sheet.close()
	await _frames(6)

	# --- the Stance sheet --------------------------------------------------------------------
	hud.fight_stance_button.pressed.emit()
	await _frames(10)
	st = _sheet_text()
	var lacks := []   # 0.96: the ready-made cards stand in for the intent and method rows
	for p in StanceCards.Cards.PRESETS:
		if not st.contains(StanceCards.preset_name(String(p[0]), String(p[1]))):
			lacks.append(p)
	check("Stance: the sheet opens, the fight waits", m.sheet.visible and st.contains("Stance ·") and not hud.hold_button.button_pressed, st.left(120))
	check("Stance: every ready-made card", lacks.is_empty(), "%s" % [lacks])
	check("Stance: the cards", st.to_lower().contains("your cards") and st.contains("Make and change cards"), "")
	var flee_b: Button = null
	for b in m.sheet.find_children("FleeRow*", "Button", true, false):   # (a reopened sheet's new row is FleeRow2 while the old one waits to be freed)
		flee_b = b
	# 0.83.2: a row with lines inside wears its colour on its title label (Sheet.tint), not the button's font
	var flee_c: Color = Color.BLACK
	if flee_b != null:
		flee_c = flee_b.get_theme_color("font_color")
		for l in flee_b.find_children("*", "Label", true, false):
			if l.has_meta("inside_title"):
				flee_c = l.get_theme_color("font_color")
	# 0.91: red only for bad or can't do; Flee is an ordinary choice, in ink
	check("Stance: Flee, in ink, first", flee_b != null and flee_b.is_visible_in_tree() and flee_c != Palette.DANGER, "%s" % flee_c)
	await _shot("fight080_stance")
	m.sheet.close()
	await _frames(4)
	var leads: bool = m._my_formation(pc) != ""
	check("Formation: the icon is lit while you lead, greyed while you lead nobody", hud.formation_button.disabled == not leads, "leads %s" % leads)
	hud.formation_button.pressed.emit()
	await _frames(8)
	check("Formation: a tap opens the six while you lead (nothing while you don't)", m.sheet.visible == leads and (not leads or _sheet_text().contains("Formation ·")), _sheet_text().left(80))
	m.sheet.close()
	await _frames(8)
	hud.fight_stance_button.pressed.emit()
	await _frames(12)
	flee_b = null
	for b in m.sheet.find_children("FleeRow*", "Button", true, false):   # (a reopened sheet's new row is FleeRow2 while the old one waits to be freed)
		if not b.is_queued_for_deletion():
			flee_b = b
	check("Flee: there to tap", flee_b != null, _sheet_text().left(200))
	if flee_b != null:
		flee_b.pressed.emit()
	await _frames(10)
	check("Flee: the stance is Flee, the sheet goes and time runs, to run", String(pc.stance.get("intent", "")) == "flee" and not m.sheet.visible and hud.hold_button.button_pressed,
			"%s, sheet %s, running %s" % [pc.stance, m.sheet.visible, hud.hold_button.button_pressed])

	# --- the fight over ------------------------------------------------------------------------
	m._stop_time()
	pc.stance = {"intent": "defensive", "method": "melee"}
	Combat.leave_combat(w, pc)
	Combat.leave_combat(w, wolf)
	wolf.pos = pc.pos + Vector2i(30, 0)
	wolf.hostile = false
	await _frames(12)
	check("over: the map's screen is back, the needs bar up top", not hud.in_fight_mode() and hud._map_row.is_visible_in_tree() and not hud.fight_row.is_visible_in_tree()
			and hud._needs_grid.get_parent() == hud._top_box and hud._needs_grid.is_visible_in_tree() and not hud.stats_panel.visible and hud.pad.is_visible_in_tree(), "")
	check("over: the status line is back and floaters with it", hud._status_stack.is_visible_in_tree() and not hud._log_box.is_visible_in_tree() and not mv.hush, "")
	hud.history_button.pressed.emit()
	await _frames(8)
	st = _sheet_text()
	check("over: Notifications, the last fight a tap away", st.contains("Notifications") and st.contains("The last fight"), st.left(200))
	m.sheet.close()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
