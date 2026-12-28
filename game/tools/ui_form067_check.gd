extends SceneTree
## 0.67 "Bands": formations and the fully automatic fight on the real screen, headless.
##  - The Stance sheet has a Formations tab (six pictures; 1.3: its own tab) while the player heads their
##    village, greyed when someone else does; a tap sets it.
##  - In a fight: the fight's screen (no d-pad), the formation button on the fight's top row (0.80) while
##    the player leads; it opens the six, a tap changes it; a press on the pad, a tap on open ground
##    and a walk asked for by hand move nobody.
##  - Not leading: the player is moved into their place by the formation with nothing pressed but
##    Fight.
##  - Talk: a villager's sheet shows the formation they follow and who leads it.
##  - The Arena's setup has "Your formation"; the bout's player copy fights in it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_form067_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Commands := preload("res://sim/core/commands.gd")
const Formations := preload("res://sim/systems/formations.gd")
const ArenaView := preload("res://view/arena_view.gd")
const Duel := preload("res://tools/duel_lib.gd")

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
	var wd := args.find("--world-dir")
	if wd >= 0 and wd + 1 < args.size():
		ArenaView.log_dir = String(args[wd + 1]).path_join("arena_log")   # 0.67.1: the matches' log, beside the check's world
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


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b))


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start) and b.is_visible_in_tree():
			return b
	return null


func _form_buttons() -> Array:
	return _buttons().filter(func(b): return b.has_meta("formation") and b.is_visible_in_tree())


func _form_button(id: String) -> Button:
	for b in _form_buttons():
		if String(b.get_meta("formation")) == id:
			return b
	return null


func _text() -> String:
	var labels: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree())
	return " | ".join(labels.map(func(l): return String(l.text)))


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## Raiders `gap` tiles north of `at`, going for `who`.
func _raiders(w, at: Vector2i, who, k := 2) -> Array:
	var out := []
	for i in k:
		var r = Duel.person(w, m.defs, "Raider%d" % i, at + Vector2i(i, -9), ["club"], "aggressive", "melee")
		r.hostile = true
		r.hp_max = 200
		r.hp = 200
		r.attributes["strength"] = 200
		out.append(r)
	for r in out:
		Combat.engage(w, m.defs, r, who)
	return out


func _clear(w, list: Array) -> void:
	for r in list:
		Combat.leave_combat(w, r)
		r.alive = false
		r.pos = null
	for id in w.entity_ids():
		Combat.leave_combat(w, w.entities[id])


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var pe = Trouble.place_entity(w, home)
	var mates: Array = Places.members(w, home).filter(func(x): return x != pc)
	mates.sort_custom(func(a, b): return a.id < b.id)
	pe.ai["head"] = pc.id
	for e in mates + [pc]:
		for it in ["spear", "shield"]:
			if Inventory.count(e.inventory, it) == 0:
				Inventory.add(e.inventory, it, 1)
				w.ledger_change(it, 1)
		e.attributes["strength"] = maxi(int(e.attributes.get("strength", 10)), 12)
		e.hp_max = 60
		e.hp = 60
	pc.born = mini(int(pc.born), w.time - 25 * 60 * 86400)   # grown (a fighter, not one of the weak)
	pc.stance = {"intent": "defensive", "method": "melee"}
	m._save_now()
	await _frames(2)
	# --- the Stance sheet: the Formation row while the player heads the village
	check("the player heads their village and leads it", Formations.leads(w, defs, pc), "")
	m._open_stance("formations")   # 1.3 (stance_tabs): the formations are a tab of their own
	await _frames(3)
	check("Stance: a Formations tab with six pictures", _text().contains("How your side stands when it comes to a fight.") and _form_buttons().size() == 6, "%d buttons; %s" % [_form_buttons().size(), _text().left(200)])
	var loose := _form_button("loose")
	check("Stance: Loose until chosen, lit", loose != null and loose.button_pressed, "")
	if shots != "":
		var f = _form_button("shield_wall")
		if f != null:
			m.sheet._scroll.scroll_vertical = int(f.get_global_rect().position.y - 260)
	await _shot("stance_formation_loose")
	var sw := _form_button("shield_wall")
	if sw != null:
		sw.pressed.emit()
	await _frames(3)
	check("a tap sets it", String(pc.ai.get("formation", "")) == "shield_wall", "%s" % pc.ai.get("formation", "-"))
	var sw2 := _form_button("shield_wall")
	check("the sheet lights the chosen one, and says what it is", sw2 != null and sw2.button_pressed and "Those who hold their ground stand side by side" in _text(), _text().right(220))
	if shots != "" and sw2 != null:
		m.sheet._scroll.scroll_vertical = int(sw2.get_global_rect().position.y - 260)
	await _shot("stance_formation_shield_wall")
	m.sheet.close()
	# someone else heads it: no row
	pe.ai["head"] = mates[0].id
	m._open_stance("formations")
	await _frames(3)
	var ft = null
	for b in m.sheet.tab_buttons():
		if String(b.get_meta("tab")) == "formations":
			ft = b
	check("Stance: no formations when someone else leads, the tab greyed", _form_buttons().is_empty() and ft != null and ft.has_meta("tab_greyed"), _text().left(160))
	m.sheet.close()
	pe.ai["head"] = pc.id
	# --- a fight the player leads: out in the wild, the household by them
	var at: Vector2i = Duel.wild_tile(w, pc.pos, 14, 8)
	pc.pos = at
	pc.action = null
	for i in mates.size():
		mates[i].pos = at + Vector2i(i + 1, 0)
		mates[i].action = null
	m.map_view.centre()
	var foes := _raiders(w, at, mates[0])
	m.hud.hold_button.button_pressed = true   # Fight
	var fight_mode := false
	for i in 240:
		await process_frame
		if m.hud.in_fight_mode():
			fight_mode = true
		if fight_mode and i > 40:
			break
	m.hud.hold_button.button_pressed = false
	m._stop_time()
	await _frames(20)
	check("the fight's screen: no d-pad", m.hud.in_fight_mode() and not m.hud.pad.is_visible_in_tree(), "fight %s pad %s" % [m.hud.in_fight_mode(), m.hud.pad.is_visible_in_tree()])
	var fb: Button = m.hud.formation_button   # 0.80: on the fight's top row (it was beside the stance picker)
	check("the formation button on the fight's top row", fb != null and fb.is_visible_in_tree() and not fb.disabled and m.hud._form_pic.key == "shield_wall", "%s" % [fb.visible if fb != null else "-"])
	await _shot("fight_leading")
	# nothing walks the player by hand in a fight
	var p0: Vector2i = pc.pos
	var t0: int = w.time
	m._on_pad(Vector2i(1, 0))
	await _frames(6)
	m._on_pad_released()
	await _frames(3)
	var walked: bool = pc.action != null and pc.action.type == "walk"
	m._on_map_tapped(pc.pos + Vector2i(0, 3))
	await _frames(2)
	m._stop_time()
	check("the pad moves nobody in a fight", not walked and (pc.pos == p0 or w.time != t0), "action %s at %s from %s" % [pc.action, pc.pos, p0])
	check("a walk asked for by hand is refused in a fight", m._apply({"type": "walk_dir", "dx": 0, "dy": 1}) == Commands.IN_A_FIGHT
			and m._apply({"type": "walk_to", "x": pc.pos.x + 3, "y": pc.pos.y}) == Commands.IN_A_FIGHT, "")
	# change it in the fight
	fb.pressed.emit()
	await _frames(3)
	check("the button opens the six", m.sheet.visible and String(m.sheet._title.text).begins_with("Formation") and _form_buttons().size() == 6, m.sheet._title.text)
	await _shot("fight_formation_sheet")
	var wedge := _form_button("wedge")
	if wedge != null:
		wedge.pressed.emit()
	await _frames(20)
	check("a tap changes it and the fight waits", String(pc.ai.get("formation", "")) == "wedge" and not m.sheet.visible and not m.holding, "%s %s %s" % [pc.ai.get("formation", "-"), m.sheet.visible, m.holding])
	check("the button shows the new one", m.hud._form_pic.key == "wedge", m.hud._form_pic.key)
	_clear(w, foes)
	m._refresh_hud()
	await _frames(4)
	# --- not leading: moved into place with nothing pressed but Fight
	pe.ai["head"] = mates[0].id
	mates[0].ai["formation"] = "shield_wall"
	if Inventory.count(pc.inventory, "bow") == 0:
		Inventory.add(pc.inventory, "bow", 1)
		w.ledger_change("bow", 1)
	pc.stance = {"intent": "defensive", "method": "ranged"}
	pc.pos = at + Vector2i(1, -2)   # in front of the others
	mates[0].pos = at + Vector2i(1, 0)
	if mates.size() > 1:
		mates[1].pos = at + Vector2i(2, 0)
	Formations.forget()
	foes = _raiders(w, at + Vector2i(0, -1), mates[0])
	m.hud.hold_button.button_pressed = true
	var reached := -1
	var place := Vector2i(-1, -1)
	for i in 1500:
		await process_frame
		if i % 10 == 0:
			place = Formations.place_of(w, defs, pc)
			if place.x >= 0 and pc.pos == place:
				reached = i
				break
	m.hud.hold_button.button_pressed = false
	m._stop_time()
	await _frames(4)
	print("  not leading: the player's place %s, reached at frame %d (at %s; Hale at %s)" % [place, reached, pc.pos, mates[0].pos])
	check("not leading: the player is moved into their place unasked", reached >= 0, "at %s, place %s" % [pc.pos, place])
	check("not leading: the formation button greyed", m.hud.formation_button.disabled or not m.hud.formation_button.is_visible_in_tree(), "")
	await _shot("fight_following")
	_clear(w, foes)
	await _frames(3)
	# --- Talk: the formation a villager follows
	var mate = mates[mates.size() - 1]
	mate.pos = pc.pos + Vector2i(1, 0)
	m._open_talk(mate, "about")   # (1.3, talk_sheet_redo: whom they follow is on the About tab)
	await _frames(3)
	var rows: Array = m.sheet._rows.find_children("FollowingRow", "", true, false).filter(func(r): return not _going(r))
	var said := ""
	if not rows.is_empty():
		for l in rows[0].find_children("*", "Label", true, false):
			said = String(l.text)
	check("Talk: the formation they follow and who leads it", said == "Shield wall · %s leads" % mates[0].name or (mate == mates[0] and said == "Shield wall · they lead"), said)
	if shots != "" and not rows.is_empty():
		m.sheet._scroll.scroll_vertical = int(rows[0].get_global_rect().position.y - 300)
	await _shot("talk_following")
	m.sheet.close()
	# --- the Arena's setup
	pe.ai["head"] = pc.id
	m.arena.open_setup()
	await _frames(3)
	check("the Arena: Your formation, six pictures", (" | Your formation | " in " | " + _text() + " | ") and _form_buttons().size() == 6, _text().left(200))
	var sk := _form_button("skirmish")
	if sk != null:
		sk.pressed.emit()
	await _frames(3)
	check("the Arena: a tap chooses it", String(ArenaView.last.formation) == "skirmish" and _form_button("skirmish") != null and _form_button("skirmish").button_pressed, "%s" % ArenaView.last.formation)
	if shots != "":
		var b := _form_button("skirmish")
		if b != null:
			m.sheet._scroll.scroll_vertical = int(b.get_global_rect().position.y - 300)
	await _shot("arena_setup_formation")
	_button("Start the match").pressed.emit()
	await _frames(4)
	var a = m.world
	check("the bout: your side in it", a != w and String(a.pc_entity().ai.get("formation", "")) == "skirmish" and Formations.leader_of(a, defs, a.pc_entity()) == a.pc_entity(), "%s" % a.pc_entity().ai.get("formation", "-"))
	m.hud.hold_button.button_pressed = true
	await _frames(90)
	await _shot("arena_bout_formation")
	m.hud.hold_button.button_pressed = false
	m._stop_time()
	m.arena.leave()
	await _frames(4)
	check("left the Arena: the real world back", m.world == w, "")
	_finish()
