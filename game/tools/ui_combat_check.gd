extends SceneTree
## The combat screen (slice 3) through the real game screen, headless: a wolf beside the
## character puts a red name on the wolf and the status line says to choose a stance; tapping
## the wolf offers Attack; the fight's screen shows (0.80: no fight bar: the Stance sheet's
## intents, methods and Flee send stance commands and mark what the world says); the health
## chip turns into HP and Strength and opens the health sheet with injuries; a hit flashes
## the sprite and is said (0.80: in the fight log, not a toast); "Ask for treatment" appears for
## someone with medicine; the kill is told in the life story; the fight's screen goes when the
## fight is over; time runs with animals in the world and the save carries them.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_combat_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".
##
## The fight itself is the simulation's (piece B): this check records the events a fight
## produces where it needs them, so it tests the screen whatever the dice say.

const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const LifeStory := preload("res://view/life_story.gd")
const Palette := preload("res://view/palette.gd")

var m
var n := 0
var failed := 0
var t0 := 0
var wolf
var hale


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _person(name: String):
	for id in m.world.entity_ids():
		var e = m.world.entities[id]
		if e.kind == "person" and e.name == name:
			return e
	return null


## A walkable, unbuilt tile `dist` tiles from `from` with nobody within 1.5 tiles of it.
func _free_tile(from: Vector2i, dist: int) -> Vector2i:
	var w = m.world
	for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var p: Vector2i = from + d * dist
		if not w.map.walkable(p) or w.structure_at(p) != null:
			continue
		var clear := true
		for id in w.entity_ids():
			var e = w.entities[id]
			if e.pos != null and e != w.pc_entity() and (Vector2(e.pos) - Vector2(p)).length() <= 1.5:
				clear = false
		if clear:
			return p
	return from + Vector2i(0, dist)


## Every label's and button's text in the sheet, in order.
## The list's rows, a grid's cells counted as rows (1.3, talk_sheet_redo: Talk's asks two to a line).
func _row_items() -> Array:
	var out := []
	for c in m.sheet._rows.get_children():
		if c is GridContainer:
			out.append_array(c.get_children())
		else:
			out.append(c)
	return out


func _sheet_text() -> String:
	var out := PackedStringArray()
	for c in _row_items():
		if c.is_queued_for_deletion():
			continue
		if c is Label or c is Button:
			out.append(c.text)
		else:
			for cc in c.get_children():
				if cc is Label or cc is Button:
					out.append(cc.text)
		if c is Button and c.has_meta("inside"):   # 0.82: a row's lines are inside its button
			out.append(String(c.get_meta("inside")))
	return "\n".join(out)


func _press(text_start: String) -> bool:
	for c in _row_items():
		if c is Button and c.text.begins_with(text_start) and not c.disabled and not c.is_queued_for_deletion():
			c.pressed.emit()
			return true
	return false


## 0.80: said on the screen: a toast up, or a line of the fight log (in a fight it goes there).
func _said(text: String) -> bool:
	if m.hud.toasts_up().any(func(t): return text in String(t)):
		return true
	return m.hud.fight_lines.any(func(l): return text in String(l.text))


func _said_line(text: String) -> Dictionary:
	for i in range(m.hud.fight_lines.size() - 1, -1, -1):
		if text in String(m.hud.fight_lines[i].text):
			return m.hud.fight_lines[i]
	return {}


func _chip() -> Dictionary:
	return m.hud._chips["_body"]


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	var pc = w.pc_entity()
	match n:
		3:
			check("screen built", m.hud != null and m.map_view != null and m.hud.fight_row != null)
			check("the stance data is listed", m.defs.listed("intents").size() >= 2 and m.defs.listed("methods").size() >= 1, "%s / %s" % [m.defs.listed("intents"), m.defs.listed("methods")])
			check("no fight's screen without a fight", not m.hud.in_fight_mode() and not m.hud.fight_row.visible and not Combat.in_combat(w, pc))
			check("the last chip is Mood when unhurt", _chip().name.text == "Mood", _chip().name.text)
			wolf = Animals.spawn_at(w, m.defs, "wolf", _free_tile(pc.pos, 2))
			check("a wolf is spawned beside the character", wolf != null and wolf.kind == "animal" and wolf.hostile and (Vector2(wolf.pos) - Vector2(pc.pos)).length() <= 3.0)
		5:
			check("a hostile only near keeps the map's screen (the pad, to walk away) and Stance", not m.hud.in_fight_mode() and m.hud.pad.is_visible_in_tree() and m.hud._stance_button.is_visible_in_tree(), "")
			check("the wolf has a sprite", m.map_view._people.has(wolf.id))
			check("a hostile's name is red", m.map_view._people.has(wolf.id) and m.map_view._label_colour[wolf.id] == Palette.ON_MAP_DANGER, "%s" % [m.map_view._label_colour.get(wolf.id)])
			check("the status says a wolf is near, and to choose a stance", "wolf" in m.hud._status.text.to_lower() and "Stance" in m.hud._status.text, m.hud._status.text)
			m._on_map_tapped(wolf.pos)
			check("tapping the wolf opens its sheet", m.sheet.visible and m.sheet._title.text == "Wolf", m.sheet._title.text)
			var text := _sheet_text()
			check("the sheet says what it is and offers Attack", "Hostile" in text and "Attack" in text and not "Leave it" in text, text)
			check("Attack starts the fight, aggressive", _press("Attack") and int(pc.combat.get("target", -1)) == wolf.id and pc.stance.intent == "aggressive", "%s %s" % [pc.combat, pc.stance])
			check("starting the fight closes the sheet", not m.sheet.visible)
		7:
			check("a fight shows the fight's screen", m.hud.in_fight_mode() and m.hud.fight_stance_button.is_visible_in_tree(), "")
			check("the hold button says Fight or Pause, the fight running itself (0.70)", m.hud.hold_button.text in ["Fight", "Tap to pause"], m.hud.hold_button.text)
			# 0.65 (phase 2): the status says who (0.80: the log's words until something is said)
			check("the status says who's being fought, and not the stance or HP", "fighting the wolf" in m.hud._status.text.to_lower() and not "aggressive" in m.hud._status.text.to_lower() and not "HP " in m.hud._status.text, m.hud._status.text)
			m.hud.fight_stance_button.pressed.emit()
		8:
			var text := _sheet_text()
			check("the Stance sheet marks the current stance (0.96: one ready-made card)", "● Aggressive melee" in text and text.count("● ") == 1, text.left(300))
			check("a ready-made card sends the stance", _press("Defensive melee") and pc.stance.intent == "defensive" and pc.stance.method == "melee", "%s" % pc.stance)
		9:
			check("the sheet follows the world", "● Defensive melee" in _sheet_text() and not "● Aggressive" in _sheet_text(), _sheet_text().left(300))
			check("another card sends the stance", _press("Defensive ranged") and pc.stance.method == "ranged" and pc.stance.intent == "defensive", "%s" % pc.stance)
		11:
			check("the card is marked", "● Defensive ranged" in _sheet_text() and not "● Defensive melee" in _sheet_text(), _sheet_text().left(300))
			check("Flee (the sheet's first row) sets the intent to flee, and the sheet goes", _press("Flee") and pc.stance.intent == "flee" and not m.sheet.visible, "%s" % pc.stance)
			m._open_stance()
		13:
			check("Flee is marked and no intent is", "● Flee" in _sheet_text() and not "● Defensive" in _sheet_text(), _sheet_text().left(300))
			m.sheet.close()
			check("the chip shows HP and Strength in a fight", _chip().name.text == "HP %d/%d" % [pc.hp, pc.hp_max] and _chip().state.text == "STR %d" % int(pc.attributes.strength), "%s / %s" % [_chip().name.text, _chip().state.text])
			pc.hp = 3
		15:
			check("the chip follows HP", _chip().name.text == "HP 3/%d" % pc.hp_max, _chip().name.text)
			m.hud.need_tapped.emit("_body")
			var text := _sheet_text()
			check("tapping the chip opens the health sheet", m.sheet.visible and m.sheet._title.text == "Health" and "HP 3 of %d" % pc.hp_max in text, "%s: %s" % [m.sheet._title.text, text])
			check("it says nothing ails you, and what helps (0.99: only what applies: HP back by sleep)", "Nothing ails you" in text and "What helps" in text and "sleep brings it back" in text and not "Injuries" in text, text)
			m.sheet.close()
			Injuries.inflict(w, m.defs, pc, "broken_arm")
		17:
			check("an injury is said (in a fight, in the log)", _said("hurt: a broken arm"), "%s" % [m.hud.fight_lines.slice(-3)])
			m.hud.need_tapped.emit("_body")
			var text := _sheet_text()
			check("the health sheet lists the injury, since when, untreated, with its deadline",
					"Broken arm, since" in text and "not treated" in text and "get treated within" in text and "or it lasts" in text and "works and walks at 70%" in text, text)
			m.sheet.close()
			w.record("attacked", [pc.id], {"target": wolf.id, "damage": 4, "to_hp": 4, "to_str": 0, "critical": false, "injury": ""})
		19:
			check("a hit flashes the sprite that took it", m.map_view._flash_until.has(wolf.id) and m.map_view._people[wolf.id].modulate != Color(1, 1, 1, 1), "%s" % m.map_view._people[wolf.id].modulate)
			check("the character's hit is said", _said("Wren hit the wolf for 4."), "%s" % [m.hud.fight_lines.slice(-3)])
			w.record("attacked", [wolf.id], {"target": pc.id, "damage": 3, "to_hp": 3, "to_str": 0, "critical": true, "injury": ""})
		21:
			var hit := _said_line("The wolf hit Wren for 3, a critical blow.")
			check("a hit on the character flashes and is said in red", m.map_view._flash_until.has(pc.id) and not hit.is_empty() and hit.colour == Palette.DANGER, "%s" % [m.hud.fight_lines.slice(-3)])
			hale = _person("Hale")
			hale.pos = _free_tile(pc.pos, 1)
			hale.action = null
			w.opinions[Vector2i(hale.id, pc.id)] = 100.0  # treatment is honoured by opinion (requests.gd)
			hale.skills["medicine"] = 5.0   # (1.7: a broken bone takes a practised healer)
			m._open_talk(hale)
			var text := _sheet_text()
			check("someone with medicine offers treatment", "Ask for treatment" in text, text)
			# Even at regard 100 a request is honoured 97 times in 100 (Social.honour_chance): a
			# refusal is the dice, not a fault, so ask again as a player would (at most 5 times).
			var asked := false
			for _try in 5:
				if pc.injuries.is_empty():
					break
				m._open_talk(hale)
				asked = _press("Ask for treatment") or asked
			check("asking is sent and the injury is treated (in time: it goes)", asked and pc.injuries.is_empty(), "%s" % [pc.injuries])
		23:
			check("treatment is said", _said("Hale treated Wren's broken arm.") or _said("Hale sees to your injuries."), "%s %s" % [m.hud.toasts_up(), m.hud.fight_lines.slice(-3)])
			m._open_talk(hale)  # read next frame: open() frees the old rows at the end of this one
		25:
			check("once treated, treatment isn't offered", not "Ask for treatment" in _sheet_text(), _sheet_text())
			m.sheet.close()
			var story := " ".join(LifeStory.story(w, m.defs, pc.id))
			check("the life story tells of the wound and who treated it", "was wounded: a broken arm (treated by Hale)" in story, story)
			w.record("killed", [pc.id], {"victim": wolf.id, "animal": "wolf"}, true)
			wolf.alive = false
			wolf.died = w.time   # (as Combat would: a carcass lies a day before it's cleared)
			Combat.leave_combat(w, wolf)
			Combat.leave_combat(w, pc)
			m.map_view._flash_until.clear()  # the hit's flash is wall-clock; headless frames are faster than it
		27:
			check("the kill is said", _said("The wolf was slain by Wren."), "%s %s" % [m.hud.toasts_up(), m.hud.fight_lines.slice(-3)])
			check("the life story tells of the kill", "killed a wolf" in " ".join(LifeStory.story(w, m.defs, pc.id)), " ".join(LifeStory.story(w, m.defs, pc.id)))
			check("a dead animal is drawn greyed, its name plain", m.map_view._people[wolf.id].modulate.a < 1.0 and m.map_view._label_colour[wolf.id] == m.map_view.NAME_PLAIN,
					"%s %s" % [m.map_view._people[wolf.id].modulate, m.map_view._label_colour[wolf.id]])
			check("the fight over", not Combat.in_combat(w, pc))
			check("the chip stays HP while hurt", _chip().name.text.begins_with("HP "), _chip().name.text)
		47:
			check("the fight's screen is gone", not m.hud.in_fight_mode() and not m.hud.fight_row.visible and m.hud.pad.is_visible_in_tree())
			check("the hold button says Wait again", m.hud.hold_button.text == "Wait", m.hud.hold_button.text)
			Animals.spawn_at(w, m.defs, "deer", _free_tile(pc.pos, 3))
			for id in w.entity_ids():   # 0.37: an offer's sheet would stop the clock; this is the save's check
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time
			t0 = w.time
			m._on_hold_started()
		112:
			m._on_hold_ended()
			check("time runs with animals in the world", w.time > t0, "time didn't move")
			var deer_drawn := false
			for id in m.map_view._people:
				if w.entities[id].kind == "animal" and w.entities[id].animal == "deer":
					deer_drawn = true
			check("a deer gets a sprite too", deer_drawn)
			m.store.flush()
			var on_disk = JSON.parse_string(FileAccess.get_file_as_string(m.store.dir.path_join("world.json")))
			var saved_wolf := false
			var saved_injury := false
			for e in on_disk.entities:
				if e.kind == "animal" and e.animal == "wolf" and not e.alive:
					saved_wolf = true
				if int(e.id) == pc.id and e.injuries.is_empty() and e.stance.intent == "flee":
					saved_injury = true
			check("the save carries the animals, the injuries and the stance", saved_wolf and saved_injury, "wolf %s, injury and stance %s" % [saved_wolf, saved_injury])
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false
