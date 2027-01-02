extends SceneTree
## 0.69.1's small fixes (branch fixa0691) on the real screen, headless:
##  - Trade: each side's load after the table (kg / what they can carry) is pinned with the verdict
##    and Offer, red when the trade would leave them over it
##  - the Arena: a person's stance sheet shows the gear of the match (what the stance fights with
##    bright, the rest in hand faded), and a stance changed shows its weapon taken up, as their copy
##    has it; one way about: Back on every page of it, "Leave arena" only on the setup (a tap outside
##    the setup does nothing; outside a page, it goes back)
##  - a person's sheets (Talk, a hold on the map, Who?, your Character sheet) show the workings on
##    them and their gear, what makes them sparkle
##  - an offer waiting (one that came in your sleep) heads Talk; the Menu has no offer button
##  - a consequential button takes a second tap (a petition's answer, taking a building down)
##  - no toast over a lesson's game: it waits, and shows when the game closes
##  - calligraphy's game on parchment, in ink (magic's keeps its night sky)
##  - the camera: the character in the middle of the map between the bars, at the land's edges too
##    (black past them), the top and bottom rows in sight
##  - the rain is drawn wherever the screen shows land, the camera gliding or not
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_fixa0691_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Arena := preload("res://sim/systems/arena.gd")
const ArenaView := preload("res://view/arena_view.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Places := preload("res://sim/systems/places.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Rows := preload("res://view/rows.gd")
const Sheet := preload("res://view/sheet.gd")
const MapFx := preload("res://view/map_fx.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--world-dir")
	var wd := String(args[i + 1]) if i >= 0 and i + 1 < args.size() else OS.get_user_data_dir()
	var log_dir := wd.path_join("arena_log_checkfixa0691")
	DirAccess.make_dir_recursive_absolute(log_dir)
	ArenaView.log_dir = log_dir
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
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b) and b.is_visible_in_tree())


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start):
			return b
	return null


func _texts(where: Node = null) -> Array:
	var at: Node = where if where != null else m.sheet._rows
	return at.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree()).map(func(l): return String(l.text))


func _thumbs() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b) and b.get("thing") is Dictionary).map(func(b): return b.thing)


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A walkable empty tile within `r` of `at` (not `at` itself), or (-1, -1).
func _free_near(w, at: Vector2i, r := 3) -> Vector2i:
	for d in range(1, r + 1):
		for dy in range(-d, d + 1):
			for dx in range(-d, d + 1):
				var p := at + Vector2i(dx, dy)
				if p != at and w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null and m.map_view.entity_at(p) == null:
					return p
	return Vector2i(-1, -1)


func _someone(w) -> Variant:
	var pc = w.pc_entity()
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e != pc and e.pos != null and e.tier == 1:
			return e
	return null


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(3)
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for nid in defs.ids("needs"):
		pc.needs[nid] = 100.0
	var who = _someone(w)
	if who == null:
		check("someone about to try things on", false, "")
		_finish()
		return
	var beside := _free_near(w, pc.pos, 2)
	who.pos = beside
	who.action = null
	m.map_view.refresh()
	await _frames(2)

	# --- 1. Trade: the loads pinned ---------------------------------------------------------------
	m._trade = {}
	m._open_trade(who)
	await _frames(3)
	var pinned: Array = m.sheet._pinned.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("stat") and String(h.get_meta("stat")) == "load" and not _going(h))
	var said: Array = pinned.map(func(h): return String(h.get_meta("chip")))
	check("Trade: both loads pinned with Offer (%s)" % ", ".join(said), pinned.size() == 2 and said[0].begins_with("You ") and said[1].begins_with(String(who.name)), str(said))
	var heavy := ""
	for id in defs.ids("items"):
		if float(defs.get_def("items", id).get("weight", 0.0)) >= 2.0 and not defs.get_def("items", id).has("carry_mult"):
			heavy = id
			break
	var many := int(ceil(Inventory.carry_limit(defs, pc) / float(defs.get_def("items", heavy).weight))) + 2
	Inventory.add(who.inventory, heavy, many)
	w.ledger_change(heavy, many)
	m._trade = {"of": who.id, "give": {}, "take": {heavy: many}}
	m._open_trade(who)
	await _frames(3)
	pinned = m.sheet._pinned.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("stat") and String(h.get_meta("stat")) == "load" and not _going(h))
	said = pinned.map(func(h): return String(h.get_meta("chip")))
	var tones: Array = pinned.map(func(h): return String(h.get_meta("tone")))
	check("...asking for more than you can carry: yours red, before you offer (%s)" % ", ".join(said), said.size() == 2 and said[0].ends_with("!") and tones[0] == "bad" and tones[1] != "bad", "%s %s" % [said, tones])
	await _shot("trade_loads")
	Inventory.take(who.inventory, heavy, many)
	w.ledger_change(heavy, -many)
	m._trade = {}
	m.sheet.close()

	# --- 5. what makes them sparkle ---------------------------------------------------------------
	var en_item := ""
	for id in defs.ids("items"):
		if defs.get_def("items", id).has("weapon") and not defs.get_def("items", id).has("light"):
			en_item = id
			break
	var en_spell := ""
	var aura := ""
	for sp in defs.ids("spells"):
		var fx: Dictionary = defs.get_def("spells", sp).get("effect", {})
		if load("res://sim/systems/enchant.gd").is_enchant(defs, sp) and String(load("res://sim/systems/enchant.gd").effect(defs, sp).get("on", "")) == "weapon" and en_spell == "":
			en_spell = sp
		if String(fx.get("type", "")) == "aura" and aura == "":
			aura = sp
	Inventory.add(who.inventory, en_item, 1)
	w.ledger_change(en_item, 1)
	for st in who.inventory:
		if String(st.item) == en_item and not st.has("en"):
			st["en"] = {"id": en_spell, "until": w.time + 5 * 86400}
			break
	who.ai["aura"] = {"spell": aura, "since": w.time, "h": 0}
	pc.ai["ward"] = {"spell": "ward", "until": w.time + 60, "by": pc.id}
	m._open_talk(who, "about")   # (1.3, talk_sheet_redo: what makes them sparkle is on the About tab)
	await _frames(3)
	var th: Array = _thumbs().filter(func(t): return t.has("spell"))
	var sp_on: Array = th.map(func(t): return String(t.spell))
	check("Talk: the workings on them as pictures (%s)" % ", ".join(sp_on), sp_on.has(en_spell) and sp_on.has(aura) and _texts().has("MAGIC"), str(sp_on))
	await _shot("talk_magic")
	m.sheet.close()
	m._open_inspect(who.pos)
	await _frames(3)
	sp_on = _thumbs().filter(func(t): return t.has("spell")).map(func(t): return String(t.spell))
	check("a hold on them shows the same (%s)" % ", ".join(sp_on), sp_on.has(en_spell) and sp_on.has(aura), str(sp_on))
	m.sheet.close()
	var third_tile = who.pos
	var second = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e != pc and e != who and e.pos != null:
			second = e
			break
	if second != null:
		second.pos = third_tile
		second.action = null
		m.map_view.refresh()
		await _frames(2)
		m._open_which(who)
		await _frames(3)
		var chips: Array = m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("stat") and String(h.get_meta("stat")).begins_with("magic:") and not _going(h))
		check("Who?: their row carries the pictures (%d)" % chips.size(), chips.size() >= 2, "")
		await _shot("who_magic")
		m.sheet.close()
		second.pos = _free_near(w, pc.pos, 4)
	m._open_character()
	await _frames(3)
	sp_on = _thumbs().filter(func(t): return t.has("spell")).map(func(t): return String(t.spell))
	check("your Character sheet: the ward on you (%s)" % ", ".join(sp_on), sp_on.has("ward"), str(sp_on))
	m.sheet.close()
	pc.ai.erase("ward")
	who.ai.erase("aura")

	# --- 7. an offer waits in Talk ------------------------------------------------------------------
	var sk := ""
	for s in defs.listed("skills"):
		sk = s
		break
	pc.ai["offer"] = {"what": "teach", "skill": sk, "from": who.id, "t": w.time, "until": w.time + 3600}
	m._refresh_menu()
	check("the Menu has no offer button", m.menu.get("offer_button") == null, "")
	m._open_people()
	await _frames(3)
	var rows: Array = _buttons().filter(func(b): return b.has_meta("offer_row"))
	check("Talk: the offer heads it", rows.size() == 1 and String(rows[0].text).begins_with(who.name + " has an offer"), str(rows.map(func(b): return b.text)))
	await _shot("talk_offer")
	if not rows.is_empty():
		rows[0].pressed.emit()
		await _frames(3)
	check("...a tap opens it to answer", m.sheet.visible and m.sheet._title.text == "%s has an offer" % who.name and _button("Accept") != null, m.sheet._title.text)
	pc.ai.erase("offer")
	m.sheet.close()

	# --- 19. a second tap -----------------------------------------------------------------------------
	var home := Places.home_id(w, pc)
	pc.ai["petition"] = {"kind": "plea", "far": -1, "far_name": "Marrowdale", "food": 1.0, "nm": "A stranger", "from": -1, "place": home, "t": w.time, "until": w.time + 6 * 3600}
	m._open_petition()
	await _frames(3)
	var refuse := _button("Turn them away")
	check("a petition's answers each wait for a second tap", refuse != null and refuse.has_meta("sure"), "")
	if refuse != null:
		refuse.pressed.emit()
		await _frames(2)
		check("...one tap: nothing decided, it asks (%s)" % refuse.text, pc.ai.has("petition") and String(refuse.text).ends_with("? Tap again") and m.sheet.visible, refuse.text)
		await _shot("sure_petition")
		if not Rows.armed(refuse):   # (a slow picture on a loaded machine outlasted SURE_MS: arm it again)
			refuse.pressed.emit()
		refuse.pressed.emit()
		await _frames(2)
		check("...the second decides it", not pc.ai.has("petition"), "")
	pc.ai.erase("petition")
	m.sheet.close()
	var kind := ""
	for sid in defs.ids("structures"):
		var sd: Dictionary = defs.get_def("structures", sid)
		if sd.has("build") and sd.footprint == [1, 1] and not sd.get("grave", false) and not sd.get("loose", false) and not sd.has("tent") and not sd.has("bridge") and not sd.has("demolish_hours"):
			kind = sid
			break
	var spot := _free_near(w, pc.pos, 3)
	var s: Dictionary = w.add_structure(defs, kind, spot)
	m._open_dismantle(int(s.id))
	await _frames(3)
	var down := _button("Take it down")
	if down != null:
		down.pressed.emit()
		await _frames(2)
		check("taking a building down: one tap asks", w.structures.has(s) and String(down.text).begins_with("Take it down? Tap again"), down.text)
		var until := Time.get_ticks_msec() + Rows.SURE_MS + 600   # (the wall clock's 3 s, as the button reads it)
		# 0.72: and the frames' 3 s, which its reset timer runs on: with --fixed-fps that clock lags
		# the wall's when frames are slow (a loaded machine), so wait out both, the reset seen or not
		# (1.7: three times over: a timer that came early by the wall's clock waits out the rest by the frames')
		var frames := 0
		while (Time.get_ticks_msec() < until or frames < 216 * 3) and String(down.text) != "Take it down" and frames < 216 * 20:
			await _frames(1)
			frames += 1
		check("...left alone, it goes back to its words", String(down.text) == "Take it down" and not Rows.armed(down), down.text)
		down.pressed.emit()
		down.pressed.emit()
		await _frames(2)
		check("...two taps take it down", not w.structures.has(s), "")
	else:
		check("the dismantle sheet has Take it down", false, kind)
	m.sheet.close()

	# --- 13. no toast over a lesson's game ------------------------------------------------------------
	m.hud.toast("A toast to wait", Palette_TEXT(), 2.0)
	m.minigames.open("magic", "Someone")
	await _frames(3)
	check("over a lesson's game no toast shows", not m.hud._toast_panel.visible, "")
	await get_root().get_tree().create_timer(2.4).timeout
	check("...and it waits, its time held", m.hud.toasts_up().has("A toast to wait"), str(m.hud.toasts_up()))
	await _shot("minigame_magic")
	m.minigames.close()
	await _frames(3)
	check("...shown once the game closes", m.hud._toast_panel.visible and m.hud.toasts_up().has("A toast to wait"), "")
	m.hud.toast("")

	# --- 14. calligraphy on parchment ---------------------------------------------------------------
	m.minigames.open("calligraphy", "Someone")
	await _frames(4)
	var board = m.minigames._board
	check("calligraphy's game is on parchment", String(board.opts.get("scene", "")) == "parchment" and board._scene() == "parchment", str(board.opts))
	board.waiting = false   # (0.99.1: past "Tap to start", to see the page itself)
	board.queue_redraw()
	await _frames(3)
	var img: Image = board.get_viewport().get_texture().get_image() if shots != "" else null
	await _shot("minigame_calligraphy")
	if img != null:
		var r: Rect2 = board.get_global_rect()
		var c: Color = img.get_pixelv(Vector2i(r.position + Vector2(30, 60)))
		check("...the page is parchment, not a night sky (%s)" % c.to_html(false), c.r > 0.75 and c.g > 0.65 and c.b > 0.5, c.to_html(false))
	m.minigames.close()
	m.minigames.open("magic", "Someone")
	await _frames(2)
	check("magic's keeps its night sky", m.minigames._board._scene() == "", "")
	m.minigames.close()
	await _frames(2)

	# --- 18. the camera -------------------------------------------------------------------------------
	var keep_pos: Vector2i = pc.pos
	var band: Vector2 = m.hud.map_band()
	for spot2 in [["top", Vector2i(keep_pos.x, 0)], ["bottom", Vector2i(keep_pos.x, w.map.height - 1)], ["left", Vector2i(0, keep_pos.y)], ["corner", Vector2i(w.map.width - 1, 0)]]:
		pc.pos = spot2[1]
		pc.action = null
		m._hud_due = true
		await _frames(4)
		m.map_view.centre()
		m.map_view._camera.reset_smoothing()   # (a jump across the land: no glide to wait out)
		await _frames(4)
		var at: Vector2 = m.map_view._pc.get_global_transform_with_canvas().origin
		var vw: float = root.get_visible_rect().size.x
		var mid := (band.x + band.y) * 0.5
		check("the character in the middle at the %s edge (%.0f, %.0f; the band's middle %.0f)" % [spot2[0], at.x, at.y, mid],
				absf(at.y - mid) <= 20.0 and absf(at.x - vw * 0.5) <= 20.0 and at.y > band.x + 16.0 and at.y < band.y - 16.0, "%s band %s" % [at, band])
		await _shot("camera_" + String(spot2[0]))
	pc.pos = keep_pos
	m.map_view.centre()
	await _frames(3)
	check("past the land's edge is black", m.map_view._beyond != null and m.map_view._beyond.get_index() < m.map_view._terrain.get_index(), "")

	# --- 22. the rain, while the camera glides ---------------------------------------------------------
	w.weather["sky"] = "storm"
	var fx = m.map_view._fx
	var ok_rain := true
	var why_rain := ""
	m._on_pad(Vector2i(1, 0))
	for k in 60:
		await process_frame
		var cam: Camera2D = m.map_view._camera
		var half: Vector2 = root.get_visible_rect().size / cam.zoom * 0.5
		var seen := Rect2(cam.get_screen_center_position() - half, half * 2.0).intersection(Rect2(Vector2.ZERO, Vector2(w.map.width, w.map.height) * 16.0))
		var v: Vector4i = fx._view_now()
		var drawn: Rect2 = fx.sky_rect(Rect2(Vector2(v.x, v.z) * 16.0, Vector2(v.y - v.x + 1, v.w - v.z + 1) * 16.0))
		var ahead: Rect2 = Rect2(cam.position - half, half * 2.0).intersection(Rect2(Vector2.ZERO, Vector2(w.map.width, w.map.height) * 16.0))
		if not drawn.encloses(seen) or not drawn.encloses(ahead):
			ok_rain = false
			why_rain = "frame %d: drawn %s, seen %s, ahead %s" % [k, drawn, seen, ahead]
		if k == 30:
			await _shot("rain_walking")
	m._on_pad_released()
	check("walking, the rain covers the screen and where the camera is headed", ok_rain, why_rain)
	w.weather["sky"] = "fair"
	await _frames(10)

	# --- 2 and 3. the Arena ---------------------------------------------------------------------------
	await _arena(w, defs, pc)
	_finish()


static func Palette_TEXT() -> Color:
	return Color("3a2718")


func _arena(real, defs, pc) -> void:
	var other = null
	for e in Arena.fighters(real, defs):
		if e != pc:
			other = e
			break
	if other == null:
		check("someone to fight beside you", false, "")
		return
	if not Arena.usable(defs, other, "ranged"):
		Inventory.add(other.inventory, "bow", 1)
		real.ledger_change("bow", 1)
	if Inventory.count(other.inventory, "spear") == 0:
		Inventory.add(other.inventory, "spear", 1)
		real.ledger_change("spear", 1)
	ArenaView.last["stances"] = {}
	ArenaView.last["draws"] = {}
	m.arena.open_setup()
	await _frames(3)
	check("the setup is the root: its button is Leave arena", m.sheet.close_button.text == ArenaView.LEAVE, m.sheet.close_button.text)
	if not ArenaView.last.side.has(other.id):
		ArenaView.last.side.append(other.id)
	m.sheet._dim_tapped()
	await _frames(2)
	check("...a tap outside it does nothing", m.sheet.visible and m.sheet._title.text == "Arena · setup", "")
	m.arena._choose_stance(other.id, "aggressive", "ranged")
	await _frames(3)
	var t := _texts()
	check("a person's stance sheet: the gear of the match", t.has("Gear this match"), str(t.slice(0, 10)))
	var used: Array = _thumbs().filter(func(x): return bool(x.get("used", false))).map(func(x): return String(x.get("item", "")))
	var faded: Array = _thumbs().filter(func(x): return bool(x.get("dim", false))).map(func(x): return String(x.get("item", "")))
	var kit = Arena.preview(defs, other, ArenaView.last.stances[other.id], m.arena.draws_of(real, defs, other.id), false)
	var bow := String(load("res://sim/systems/arms.gd").hand(defs, kit, "ranged").get("item", ""))
	check("...Ranged: the %s bright, the hand weapons faded (%s; faded %s)" % [bow, used, faded], used.has(bow) and not faded.has(bow) and not faded.is_empty(), "")
	await _shot("arena_gear_ranged")
	check("...its button is Back", m.sheet.close_button.text == "Back", m.sheet.close_button.text)
	m.arena._choose_stance(other.id, "aggressive", "melee")
	await _frames(3)
	used = _thumbs().filter(func(x): return bool(x.get("used", false))).map(func(x): return String(x.get("item", "")))
	faded = _thumbs().filter(func(x): return bool(x.get("dim", false))).map(func(x): return String(x.get("item", "")))
	kit = Arena.preview(defs, other, ArenaView.last.stances[other.id], m.arena.draws_of(real, defs, other.id), false)
	var melee := String(load("res://sim/systems/arms.gd").hand(defs, kit, "melee").get("item", ""))
	check("...Melee: the switch shows, the %s bright and the bow faded (%s; faded %s)" % [melee, used, faded], used.has(melee) and faded.has(bow), "")
	await _shot("arena_gear_melee")
	m.sheet.dismiss()
	await _frames(3)
	check("Back from a stance: the setup, not the map", m.sheet.visible and m.sheet._title.text == "Arena · setup", m.sheet._title.text if m.sheet.visible else "closed")
	m.arena.open_stance_for(other.id)
	await _frames(2)
	m.sheet._dim_tapped()
	await _frames(3)
	check("...and a tap outside it goes back too", m.sheet.visible and m.sheet._title.text == "Arena · setup", m.sheet._title.text if m.sheet.visible else "closed")
	ArenaView.last.ground = "field"
	ArenaView.last.foe = "band"
	m.arena.start()
	await _frames(3)
	var a = m.world
	var copy = null
	for id in a.arena.sides.you:
		if int(a.arena.real.get(int(id), -1)) == other.id:
			copy = a.entities[int(id)]
	var arms = load("res://sim/systems/arms.gd")
	check("the copy fights with what the sheet showed (%s)" % melee, copy != null and String(arms.hand(defs, copy, "melee").get("item", "")) == melee and String(copy.stance.method) == "melee", "")
	m.arena.open_pause()
	await _frames(2)
	check("the match's menu: Back", m.sheet.close_button.text == "Back", m.sheet.close_button.text)
	m.sheet.dismiss()
	await _frames(2)
	check("...back to the fight, running", not m.sheet.visible and m.holding, "")
	for k in 600:
		await process_frame
		if m.arena.done:
			break
	if not m.arena.done:
		a.arena["ended"] = "time"
		m.arena.finish()
	await _frames(6)
	check("the result: Back", m.sheet.visible and m.sheet._title.text.ends_with("the result") and m.sheet.close_button.text == "Back", m.sheet._title.text if m.sheet.visible else "closed")
	await _shot("arena_result")
	var pid := int(m.arena.result.get("people", [{}])[0].get("id", -1))
	m.arena.open_person(pid)
	await _frames(3)
	check("a person's match: Back", m.sheet.close_button.text == "Back", "")
	m.sheet.dismiss()
	await _frames(3)
	check("...to the result", m.sheet.visible and m.sheet._title.text.ends_with("the result"), m.sheet._title.text if m.sheet.visible else "closed")
	m.sheet._dim_tapped()
	await _frames(3)
	check("the result's Back: the setup, the Arena still open", m.sheet.visible and m.sheet._title.text == "Arena · setup" and m.arena.active(), m.sheet._title.text if m.sheet.visible else "closed")
	check("...whose button leaves", m.sheet.close_button.text == ArenaView.LEAVE, m.sheet.close_button.text)
	await _shot("arena_setup_after")
	m.sheet.dismiss()
	await _frames(4)
	check("Leave arena: home, as it was", not m.arena.active() and m.world == real and not m.sheet.visible, "")
