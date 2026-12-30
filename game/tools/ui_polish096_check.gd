extends SceneTree
## 0.96, the designer's 12-17 notes on the real screen:
##  - News has Healers, Smiths, Teachers, and Traders buttons, each with a picture; a tap lists who you
##    have word of (a housemate who heals is there), a second tap goes back to the news;
##  - a craft short of something shows every input: the short ones red, the ones at hand green;
##  - the hold button says the work (Hunt, Build), going or left to carry on;
##  - a beast's death sounds as a beast's; no footsteps aboard a boat;
##  - "Your name in green" colours the name from the start;
##  - the Cast tab's Mend reads "Mend" in full;
##  - tales heard are marked on the minimap without trouble.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_polish096_check.gd -- --world-dir DIR [--shots DIR]

const Sheet := preload("res://view/sheet.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Tales := preload("res://sim/systems/tales.gd")
const UI := preload("res://view/ui_theme.gd")
const Palette := preload("res://view/palette.gd")
const ScreenSettings := preload("res://view/screen_settings.gd")
const Main := preload("res://view/main.gd")
const Building := preload("res://sim/systems/building.gd")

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
	if n > 60000:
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


func _nodes(cls: String) -> Array:
	return m.sheet._rows.find_children("*", cls, true, false).filter(func(b): return not _going(b) and b.is_visible_in_tree())


func _meta(key: String) -> Array:
	return _nodes("Control").filter(func(b): return b.has_meta(key))


func _fits(name: String) -> void:
	var w: float = root.get_visible_rect().size.x
	var over := _nodes("Button").filter(func(b): return b.get_global_rect().end.x > w + 1.0)
	check(name + ": nothing past the right edge", over.is_empty(), str(over.map(func(b): return [b.text, b.get_global_rect().end.x])))


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(10)
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 10 * 86400
	for k in defs.ids("needs"):
		pc.needs[k] = 100.0
	# --- News filters
	var home := Places.home_id(w, pc)
	var mate = null
	for o in Places.members(w, home):
		if o.id != pc.id:
			mate = o
			break
	if mate != null:
		mate.skills["medicine"] = 9.0
	m._news_find = ""
	m._open_news("news")
	await _frames(6)
	var finds := _meta("news_find")
	# 1.3 (do_tab_icons): Trading left the filters to be a tab; the tabs are the bar at the sheet's foot
	check("News has three filter buttons", finds.size() == 3, str(finds.map(func(b): return b.get_meta("news_find"))))
	check("...each with a picture", finds.all(func(b): return b.icon != null or b.has_meta("icon_of")), str(finds.map(func(b): return [b.get_meta("news_find"), b.icon != null, b.has_meta("icon_of")])))
	_fits("News with its filters")
	var tabs: Array = m.sheet.tab_buttons().filter(func(b): return b.has_meta("news_tab"))
	var np: Array = tabs.filter(func(b): return String(b.get_meta("news_tab")) in ["news", "prices"])   # (the ledger's news_tab_icons names this one)
	check("News and Prices tabs: two, each with a picture", np.size() == 2 and np.all(func(b): return b.icon != null or b.has_meta("icon_of")), str(np.map(func(b): return [b.get_meta("news_tab"), b.icon != null])))
	check("...and Trading between them, with its picture (1.3)", tabs.size() == 3 and tabs.all(func(b): return b.icon != null or b.has_meta("icon_of")), str(tabs.map(func(b): return [b.get_meta("news_tab"), b.icon != null])))
	check("...the one showing lit", tabs.filter(func(b): return b.button_pressed).map(func(b): return String(b.get_meta("news_tab"))) == ["news"], str(tabs.map(func(b): return [b.get_meta("news_tab"), b.button_pressed])))
	await _shot("polish096_news")
	var heal = finds.filter(func(b): return String(b.get_meta("news_find")) == "healers")
	if not heal.is_empty():
		heal[0].pressed.emit()
		await _frames(6)
		var found := _meta("found")
		check("Healers lists the housemate who heals", mate == null or found.any(func(r): return int(r.get_meta("found")) == mate.id), str(found.map(func(r): return r.get_meta("found"))))
		check("...and the button is lit", _meta("news_find").any(func(b): return String(b.get_meta("news_find")) == "healers" and String(b.text).begins_with("● ")), str(_meta("news_find").map(func(b): return b.text)))
		_fits("News · Healers")
		await _shot("polish096_healers")
		var again = _meta("news_find").filter(func(b): return String(b.get_meta("news_find")) == "healers")
		again[0].pressed.emit()
		await _frames(6)
		check("a second tap goes back to the news", _meta("found").is_empty() and m._news_find == "", "%d found rows, filter %s" % [_meta("found").size(), m._news_find])
	m.sheet.close()
	await _frames(4)
	# --- missing and had
	var d: Dictionary = defs.get_def("processes", "make_handcart")
	for st in pc.inventory.duplicate():
		w.ledger_change(String(st.item), -int(st.qty))
	pc.inventory.clear()
	var first := String(d.inputs[0].item)
	Inventory.add(pc.inventory, first, int(d.inputs[0].qty))
	w.ledger_change(first, int(d.inputs[0].qty))
	m.row_memo = false
	var chips: Array = m._missing_chips(pc, d)
	check("short of something: every input shown", chips.size() == d.inputs.size(), str(chips))
	check("...the one at hand green, the rest red", chips.size() == d.inputs.size() and String(chips[0].tone) == "good" and chips.slice(1).all(func(c): return String(c.tone) == "bad"), str(chips.map(func(c): return c.tone)))
	for inp in d.inputs.slice(1):
		Inventory.add(pc.inventory, String(inp.item), int(inp.qty))
		w.ledger_change(String(inp.item), int(inp.qty))
	check("nothing short: no input chips", m._missing_chips(pc, d).is_empty(), str(m._missing_chips(pc, d)))
	m.row_memo = true
	# --- 0.99 (campfire_here_stale): a plan laid beside you is on Here at once, no step or tick between
	var t_plan: int = w.time
	var spot := Vector2i(-1, -1)
	for dxy in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var q: Vector2i = pc.pos + dxy
		if w.map.walkable(q) and w.structure_at(q) == null and Building.placement_problem(w, defs, "campfire", q) == "":
			spot = q
			break
	if spot.x >= 0:
		var plans_before: int = w.plans.size()
		m._here_any()   # (the answer kept before the plan is laid)
		var placed: bool = m._command({"type": "place_plan", "structure": "campfire", "x": spot.x, "y": spot.y})
		check("a campfire planned beside you is on Here at once", placed and w.plans.size() > plans_before and w.time == t_plan and m._here_any() and Building.plans_near(w, defs, pc).any(func(pl): return String(pl.type) == "campfire"), "placed %s, plans %d -> %d" % [placed, plans_before, w.plans.size()])
		for pl in w.plans.duplicate():
			if String(pl.type) == "campfire" and Vector2i(pl.pos[0], pl.pos[1]) == spot:
				w.plans.erase(pl)
	else:
		check("a campfire planned beside you is on Here at once", false, "no free tile beside the player")
	# --- the hold button says the work
	pc.action = {"type": "work", "process": "hunt_small_game", "progress": 0, "repeat": true}
	check("the hold verb of hunting is Hunt", m.hold_verb(pc) == "Hunt", m.hold_verb(pc))
	m._refresh_hud()
	await _frames(2)
	check("the hold button reads Hunt, left to carry on", String(m.hud.hold_button.text) == "Hunt", m.hud.hold_button.text)
	# 0.99 (wait_button_words; the designer: "the off toggle should just be Pause"): running, it says Pause
	m.hud.hold_button.set_pressed_no_signal(true)
	m._refresh_hud()
	await _frames(2)
	check("running, the hold button says Pause", String(m.hud.hold_button.text) == "Tap to pause", m.hud.hold_button.text)
	m.hud.hold_button.set_pressed_no_signal(false)
	m._refresh_hud()
	await _frames(2)
	pc.action = {"type": "work", "process": "make_handcart", "progress": 0}
	check("a Make is Craft", m.hold_verb(pc) == "Craft", m.hold_verb(pc))
	pc.action = null
	m._refresh_hud()
	await _frames(2)
	check("with nothing on, it is Wait", String(m.hud.hold_button.text) == "Wait", m.hud.hold_button.text)
	# --- sounds
	check("a wolf's death sounds as a beast's", Main.kill_sound({"kind": "killed", "who": [pc.id, 999999], "data": {"animal": "wolf"}}, w) == "death_animal")
	check("a person's as a person's", Main.kill_sound({"kind": "killed", "who": [pc.id, mate.id if mate != null else pc.id], "data": {"animal": ""}}, w) == "death")
	check("footsteps on foot", Main.steps_heard(pc))
	pc.ai["raft"] = {"id": -1, "face": [1, 0]}
	check("no footsteps aboard", not Main.steps_heard(pc))
	pc.ai.erase("raft")
	# --- 0.99 (belonging_isolated; the designer: belonging "isolat" should be isolated): a need's word
	# that won't fit beside its name takes the name's room, whole
	var nd_was: Dictionary = pc.needs.duplicate()
	for k in {"belonging": 5.0, "food": 20.0, "water": 15.0, "warmth": 20.0}:
		pc.needs[k] = {"belonging": 5.0, "food": 20.0, "water": 15.0, "warmth": 20.0}[k]
	m._refresh_hud()
	await _frames(6)
	var cut := []
	for id in m.hud._chips:
		var st: Label = m.hud._chips[id].state
		var ft: Font = st.get_theme_font("font")
		var tw: float = ft.get_string_size(st.text, HORIZONTAL_ALIGNMENT_LEFT, -1, st.get_theme_font_size("font_size")).x
		if st.visible and tw > st.size.x + 0.5:
			cut.append("%s '%s' %.0f > %.0f" % [id, st.text, tw, st.size.x])
	var iso: Label = m.hud._chips["belonging"].state
	check("a need's word reads whole on the bar (Isolated, Weak from hunger)", cut.is_empty() and iso.text == "Isolated", str(cut))
	for k in nd_was:
		pc.needs[k] = nd_was[k]
	m._refresh_hud()
	await _frames(3)
	check("...and the need's name is back once the word fits", (m.hud._chips["belonging"].state.get_meta("name_label") as Label).visible)
	# --- 0.99 (stance_hollow_cast): the Stance sheet's "Bolts paid by", only for one who knows the art
	var said := func() -> String:
		return " | ".join(_nodes("Button").map(func(x): return String(x.text)))
	m._open_stance()
	await _frames(6)
	var without: String = said.call()
	m.sheet.close()
	pc.skills["magic"] = maxf(1.0, float(pc.skills.get("magic", 0.0)))
	var knew_art: bool = pc.spells.has("dark_art")
	if not knew_art:
		pc.spells.append("dark_art")
	m._open_stance()
	await _frames(6)
	var with_art: String = said.call()
	var rows_ok: bool = with_art.contains("● Me only") and with_art.contains("Foes only") and with_art.contains("Foes first, then me") and with_art.contains("Foes first, then anyone")
	check("Stance: who pays for bolts, offered to one who knows the hollow art (Me only lit)", rows_ok and not without.contains("Foes only"), with_art.substr(0, 400))
	for x in _nodes("Button"):
		if String(x.text) == "Foes only":
			x.pressed.emit()
			break
	await _frames(6)
	check("Stance: Foes only chosen, and lit", String(pc.ai.get("hollow_pay", "")) == "foes" and String(said.call()).contains("● Foes only"), str(pc.ai.get("hollow_pay", "")))
	m._command({"type": "hollow_pay", "mode": "me"})
	if not knew_art:
		pc.spells.erase("dark_art")
	m.sheet.close()
	await _frames(3)
	# --- 0.99 (the designer: "two lit glow lamps, but only one looks lit"): a lamp stands in front of the
	# faint ghost of a planting planned on the tile behind it (the ghost was drawn over its globe)
	var lamp_at := Vector2i(-1, -1)
	for dx in range(-6, 7):
		var q: Vector2i = pc.pos + Vector2i(dx, 3)
		if w.map.walkable(q) and w.map.walkable(q + Vector2i(0, -1)) and w.structure_at(q) == null and w.structure_at(q + Vector2i(0, -1)) == null:
			lamp_at = q
			break
	if lamp_at.x >= 0:
		var lamp: Dictionary = w.add_structure(defs, "glow_lantern", lamp_at, 5.0)
		var ghost := {"id": w.new_id(), "type": "young_tree", "pos": [lamp_at.x, lamp_at.y - 1], "delivered": {}, "labour": 0.0, "by": pc.id}
		w.plans.append(ghost)
		m.map_view.draw_built()
		await _frames(2)
		var st = m.map_view._built_drawn
		var lamp_spr = st.sprite_of.get(lamp.id)
		var ghost_spr = null
		for row in st.plan_sprites:
			if int(row[0].id) == int(ghost.id):
				ghost_spr = row[2]
		check("a lamp is drawn in front of a planting's ghost behind it", lamp_spr != null and ghost_spr != null and lamp_spr.get_index() > ghost_spr.get_index(),
				"lamp %s ghost %s" % [lamp_spr.get_index() if lamp_spr != null else -1, ghost_spr.get_index() if ghost_spr != null else -1])
		w.plans.erase(ghost)
		w.structures.erase(lamp)
		w.index_structures(defs)
		m.map_view.draw_built()
	else:
		check("a lamp is drawn in front of a planting's ghost behind it", false, "no room for the lamp")
	# --- 0.99 (health_which_remedy; the designer: "TELL ME WHICH REMEDY HELPS ME"): the Health sheet
	# names the remedies for the sickness you have, and from which stage they work
	pc.conditions.append({"id": "cough", "since": w.time, "stage": 0, "stage_since": w.time, "treated": false})
	m._open_health()
	await _frames(3)
	var hb := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		hb.append(c.text)
	var ht := " | ".join(hb)
	check("Health: the remedies for your cough named, from hacking on", ht.contains("Next, hacking (") and ht.contains("• Remedies: fever draught") and ht.contains("fever draught") and ht.contains("berry cordial"), ht.substr(ht.find("What helps"), 900))
	check("Health: what helps right now is treatment before it turns, not bed rest or remedies", ht.contains("Right now (coughing):") and ht.contains("• Get treated before it turns to hacking") and ht.contains("Bed rest and remedies won't help yet") and ht.contains("Keep apart from the others"), ht.substr(ht.find("What helps"), 900))
	check("keep_apart_says_what_it_does", ht.contains("Go about as you like, and pass it on a fifth as often at home. Your mood suffers."), ht.substr(0, 900))   # 1.5 (keep_apart_words)
	check("treated_still_spreads: untreated", ht.contains("Others can catch a cough from you."), ht.substr(0, 900))
	pc.conditions[-1]["treated"] = true
	m._open_health()
	await _frames(3)
	var tb := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if not c.is_queued_for_deletion():
			tb.append(c.text)
	var tt := " | ".join(tb)
	check("treated_still_spreads", tt.contains("Others can still catch a cough from you until it's gone, about half as easily now it's treated.")
			and tt.contains("Treated: it won't get worse, and is gone in 3 days.") and tt.contains("A cough: treated. Nothing more to do but wait."), tt.substr(0, 900))
	pc.conditions[-1]["treated"] = false
	m._open_health()
	await _frames(3)
	check("Health: nothing about injuries or HP you don't have", not ht.contains("Injuries") and not ht.contains("HP: sleep"), ht)
	pc.conditions.clear()
	m.sheet.close()
	await _frames(2)
	# --- your name in green
	var was: bool = ScreenSettings.is_pc_green()
	ScreenSettings.is_pc_green()
	ScreenSettings.pc_green = true
	check("Your name in green: the name is green", m.map_view.name_colour(pc) == Palette.ON_MAP_PC, str(m.map_view.name_colour(pc)))
	# 0.99 (name_red_attack; the designer: "My name turns from green to red when I attack, it shouldn't.
	# Check friendly NPCs don't turn red either"): with a target, your own name and a friend's aren't red
	var danger: Color = Palette.on_map(Palette.DANGER)
	var c_was: Dictionary = pc.combat
	pc.combat = {"target": mate.id if mate != null else 999999}
	check("attacking, your own name isn't red", m.map_view.name_colour(pc) != danger, str(m.map_view.name_colour(pc)))
	pc.combat = c_was
	if mate != null:
		var mc: Dictionary = mate.combat
		mate.combat = {"target": 999999}
		check("a housemate fighting isn't red", m.map_view.name_colour(mate) != danger, str(m.map_view.name_colour(mate)))
		mate.combat = mc
	ScreenSettings.pc_green = was
	# --- Mend in full
	Magic.learn(w, defs, pc, "mend")
	pc.hp = maxi(1, int(pc.hp_max) - 3)   # (someone to mend: Mend is a row you can tap, not folded away)
	if mate != null and w.map.walkable(pc.pos + Vector2i(1, 0)):
		mate.pos = pc.pos + Vector2i(1, 0)
		mate.hp = maxi(1, int(mate.hp_max) - 3)
	m._open_magic()
	await _frames(8)
	var words := _meta("words").filter(func(l): return l is Label and String(l.text).begins_with("Mend"))
	var full := false
	for l in words:
		var need: float = UI.font(600).get_string_size(String(l.text), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(15)).x
		full = full or l.size.x + 1.0 >= minf(need, 72.0)
	check("the Cast tab's Mend reads in full", full, str(words.map(func(l): return [l.text, l.size.x])))
	await _shot("polish096_cast")
	m.sheet.close()
	await _frames(4)
	# --- a tale on the minimap
	var home_e = w.entities[w.homestead]
	home_e.ai[Tales.KEY] = [[pc.pos.x + 20, pc.pos.y, "ore", 1, ""], [pc.pos.x, pc.pos.y + 20, "site", 1, "hunters_lodge"]]
	m.minimap.toggle()
	await _frames(10)
	check("tales on the minimap: drawn without trouble", Tales.unseen(w).size() == 2)
	await _shot("polish096_minimap")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
