extends SceneTree
## 0.50.3 playtest notes (on 0.50.2), the screen half, through the real screen, headless:
##   1. an animal's step is drawn between its two tiles (no jump), from the sim's step_from;
##   2. a fight the player was in ending turns the Wait toggle off;
##   3. floating words and skill whispers are drawn unshaded (the night doesn't dim them);
##   4. a toast shown while a sheet is open stays on screen, drawn over the sheet, at any height (0.94,
##      the designer: left where it is, in its slot; it was lifted above the sheet's top edge);
##   5. world events are said aloud only for the player and their home: a rot, a fire out and a
##      keep wearing off at Brackenford or the hermitage say nothing; at home (and the pack) they do;
##   6. a need that bites ("exhausted") has its own line: the work's status and its bar still show.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_notes0503_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_ui0503.py runs it.

const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Places := preload("res://sim/systems/places.gd")
const Palette := preload("res://view/palette.gd")

var m
var n := 0
var failed := 0
var step := "start"
var wait_until := 0
var wolf = null
var fight_frames := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_d: float) -> bool:
	n += 1
	if n > 8000:
		check("the check finished in time", false, "step %s" % step)
		_finish()
		return false
	if m.get_script() == null or not m.has_method("_announce_events"):
		check("the game's screen loads", false)
		_finish()
		return false
	if m.world == null or m.hud == null or m._booting:
		return false
	if n < 4 or n < wait_until:
		return false
	var w = m.world
	var pc = w.pc_entity()
	match step:
		"start":
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
			_animal_step()
			_floaters()
			_status_lines()
			_quiet_elsewhere()
			m.hud.toast("")
			m._confirm("Move in?", "A short sheet.", "Yes", func(): pass)   # (a short sheet: there is room above it)
			m.hud.toast("The hut is full.", Palette.HEARTH, 30.0)
			step = "refit"
			wait_until = n + 4
		"refit":
			m.sheet.min_frac = 0.55   # a sheet of middling height: its top above where the toast usually sits
			m.sheet.fit()
			step = "sheet"
			wait_until = n + 4
		"sheet":
			var t: Rect2 = m.hud._toast_panel.get_global_rect()
			var top: float = m.sheet.top_edge()
			check("the sheet's top is above where the toast sits without one (so this means something)", top < m.hud._toast_slot.get_global_rect().end.y, "sheet top %.0f" % top)
			var slot0: Rect2 = m.hud._toast_slot.get_global_rect()
			# 0.98 (the designer: "move it right to the bottom of the screen... don't obscure where we put the
			# close button for sheets"): just above the sheet's Close bar, never over it
			var cb: Rect2 = m.sheet.close_button.get_global_rect()
			check("a toast with a sheet open sits just above the sheet's Close bar, not over it (0.98)", t.end.y <= cb.position.y + 0.5 and cb.position.y - t.end.y < 12.0 and t.size.y > 4.0 and m.hud._toast_panel.z_index > m.sheet.z_index,
					"toast %s, slot %s, Close %s, sheet top %.0f" % [t, slot0, cb, top])
			check("and it is on the screen", t.position.y >= 0.0 and t.position.x >= 0.0)
			m.sheet.min_frac = 1.0
			m.sheet.fit(1.0)   # as tall as a sheet gets (up to the top bar)
			step = "tall"
			wait_until = n + 4
		"tall":
			var t: Rect2 = m.hud._toast_panel.get_global_rect()
			var bar: float = m.hud.top_panel.get_global_rect().end.y
			var top: float = m.sheet.top_edge()
			var slot1: Rect2 = m.hud._toast_slot.get_global_rect()
			var cb1: Rect2 = m.sheet.close_button.get_global_rect()
			check("with the sheet up to the top bar the toast is still just above Close, below the bar, drawn over the sheet",
					t.position.y >= bar - 0.5 and t.end.y <= cb1.position.y + 0.5 and cb1.position.y - t.end.y < 12.0 and m.hud._toast_panel.z_index > m.sheet.z_index,
					"toast %s, bar %.0f, Close %s, sheet top %.0f, slot %s" % [t, bar, cb1, top, slot1])
			m.sheet.close()
			step = "closed"
			wait_until = n + 3
		"closed":
			var t: Rect2 = m.hud._toast_panel.get_global_rect()
			var slot: Rect2 = m.hud._toast_slot.get_global_rect()
			check("with the sheet closed it is back in its place in the bottom block", absf(t.end.y - slot.end.y) < 1.0, "toast %s, slot %s" % [t, slot])
			m.hud.toast("")
			_fight_start()
			step = "fight"
		"fight":
			fight_frames += 1
			if not Combat.in_combat(w, pc) and fight_frames > 1:
				check("the fight ended, and the Wait toggle went off with it", not m.hud.hold_button.button_pressed and not m.holding,
						"toggle %s" % m.hud.hold_button.button_pressed)
				_finish()
			elif fight_frames > 2400:
				check("the fight ended", false, str(pc.combat))
				_finish()
	return false


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _open_near(w, at: Vector2i) -> Vector2i:
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = at + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and w.map.walkable(p) and w.structure_at(p) == null:
					return p
	return at


# --- 1: a step drawn between tiles -------------------------------------------------------------

func _animal_step() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var to := _open_near(w, pc.pos + Vector2i(2, 0))
	var from := to - Vector2i(1, 0)
	var r = Animals.spawn_at(w, m.defs, "rabbit", to)
	r.ai["step_from"] = [from.x, from.y]
	r.ai["step_at"] = w.time - 15
	r.ai["step_pace"] = 30
	m.map_view._sync_people()
	m.map_view.refresh()
	var spr = m.map_view._people.get(r.id)
	var T: float = m.map_view.T
	var mid := (Vector2(from) + Vector2(to)) * 0.5 + Vector2(0.5, 0.5)
	check("an animal half way through its step is drawn half way between the tiles", spr != null and spr.position.distance_to(mid * T) < 1.0,
			"%s, want %s" % [spr.position if spr != null else null, mid * T])
	r.ai["step_at"] = w.time - 40
	m.map_view.refresh()
	check("and on its tile once the step is done", spr != null and spr.position.distance_to((Vector2(to) + Vector2(0.5, 0.5)) * T) < 0.5)
	Animals.remove(w, r)


# --- 3: words over heads, unshaded ---------------------------------------------------------------

func _floaters() -> void:
	var pc = m.world.pc_entity()
	m.map_view.float_text(pc.id, "+3 construction xp", Palette.ON_MAP, true)
	m.map_view.float_text(pc.id, "Construction 4", Palette.GOOD)
	var found := 0
	var unshaded := 0
	for c in m.map_view._people_root.get_children():
		if c is Label and (c.text == "+3 construction xp" or c.text == "Construction 4"):
			found += 1
			if c.material is CanvasItemMaterial and c.material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED:
				unshaded += 1
	check("floating words and skill whispers are drawn unshaded, outside the night's shade", found == 2 and unshaded == 2, "%d of %d" % [unshaded, found])


# --- 6: the status line and a need ---------------------------------------------------------------

func _status_lines() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var was_rest: float = float(pc.needs.rest)
	pc.needs["rest"] = 30.0   # exhausted
	pc.action = {"type": "work", "process": "forage_berries", "progress": 600, "repeat": true, "done": 1}
	m._refresh_hud()
	var status: String = m.hud._status.text
	var warn: String = m.hud._warn.text
	check("foraging while exhausted: the work's line stays", "Forage berries" in status, status)
	check("and the need has its own line", m.hud._warn.visible and "exhausted" in warn, "%s / %s" % [warn, m.hud._warn.visible])
	check("and the bar shows", m.hud._progress.visible)
	pc.action = null
	m._refresh_hud()
	check("idle and exhausted: the need is the status line, once", "exhausted" in m.hud._status.text and not m.hud._warn.visible, "%s / %s" % [m.hud._status.text, m.hud._warn.text])
	pc.needs["rest"] = was_rest
	m._refresh_hud()


# --- 5: other places' noise ----------------------------------------------------------------------

func _said() -> String:
	return m.hud._toast.text


func _event(kind: String, who: Array, data: Dictionary) -> String:
	m.hud.toast("")
	m.world.record(kind, who, data)
	m._announce_events()
	return _said()


func _quiet_elsewhere() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var home: Rect2i = Places.home_area(w, pc)
	var away: Array = Places.stores(w, defs, Places.area(w, "brackenford"))
	var mine: Array = Places.stores(w, defs, home)
	check("there are stores at Brackenford and at home to test with", not away.is_empty() and not mine.is_empty())
	if away.is_empty() or mine.is_empty():
		return
	var said := _event("rotted", [int(away[0].id)], {"item": "milk", "qty": 4})
	check("milk rotting in Brackenford's store says nothing", said == "", said)
	said = _event("rotted", [int(mine[0].id)], {"item": "milk", "qty": 4})
	check("milk rotting in the store at home is said", "rotted" in said, said)
	said = _event("rotted", [pc.id], {"item": "berries", "qty": 2})
	check("and in the player's own pack", "rotted" in said, said)
	var forge = null
	var hearth = null
	for s in w.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if not d.has("burns"):
			continue
		var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if forge == null and Places.area(w, "brackenford").has_point(at):
			forge = s
		if hearth == null and home.has_point(at):
			hearth = s
	if forge != null:
		said = _event("fire_out", [int(forge.id)], {"type": forge.type})
		check("Brackenford's fire going out says nothing", said == "", said)
	if hearth != null:
		said = _event("fire_out", [int(hearth.id)], {"type": hearth.type})
		check("a fire at home going out is said", "gone out" in said, said)
	# a keep wearing off: on a store at the hermitage, then on the pack
	var maud: Array = Places.stores(w, defs, Places.area(w, "hermitage"))
	m.hud.toast("")
	if not maud.is_empty():
		maud[0]["keep_until"] = w.time + 30
		m._keep_watch()
		maud[0]["keep_until"] = 0
		var t0: int = w.time
		w.time = t0 + 60
		m._keep_watch()
		check("Maud's keep spell wearing off on her store says nothing", _said() == "", _said())
		w.time = t0
	pc.keep_until = w.time + 30
	m._keep_watch()
	var t1: int = w.time
	w.time = t1 + 60
	m._keep_watch()
	check("the keep spell on the player's own pack wearing off is said", "pack" in _said(), _said())
	w.time = t1
	pc.keep_until = 0
	m._kept_seen = {}
	# what still matters: a raid on home
	said = _event("raided", [], {"from": Places.home_id(w, pc), "told": true, "nm": "A band", "items": {"roots": 3}})
	check("a raid on home is still said", said != "", said)
	m.hud.toast("")


# --- 2: a fight's end turns Wait off -------------------------------------------------------------

func _fight_start() -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.action = null
	pc.hp = pc.hp_max
	wolf = Animals.spawn_at(w, m.defs, "wolf", _open_near(w, pc.pos + Vector2i(1, 0)))
	wolf.hp = 1
	wolf.hp_max = 1
	pc.stance = {"intent": "aggressive", "method": "melee"}
	Combat.engage(w, m.defs, wolf, pc)
	m._begin()
	check("a fight on, and Wait toggled on to fight it", Combat.in_combat(w, pc) and m.hud.hold_button.button_pressed)
