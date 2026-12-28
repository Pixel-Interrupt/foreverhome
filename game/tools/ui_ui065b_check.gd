extends SceneTree
## 0.65: the UI overhaul, phase 2 (playtest: "Our UI is A) very verbose. Wordy. B) lots of
## screen-wide buttons. I'm keen to use more visual indicators... so any indicators and text can be
## alongside the buttons rather than below it"), on the real screen, headless:
##  - Cast: a spell's row is [picture] "Hearthglow" [food]−20 (red) "Warmth +12°C 4hr" (green);
##    Ward's [rest]−15 "Absorb 2 damage 6 rounds"; what can't be cast now is under "Can't cast right
##    now" (closed at first), nothing greyed outside it; the aura held is a row with Drop beside it,
##    and Drop lets it go; an enchanting is [the cloak] "Warmth-weave: Wool cloak" "1hr" [food]−30
##    "+4 warmth 30 days";
##  - Pack: Equipped (closed at first) and Carried (always open); nothing worn or in hand is in Carried;
##    Unequip takes the cloak off (the place bare) and keeps it carried, where Equip wears it again;
##    a weapon likewise (the hand empty); gear is drawn as the gear strip draws it;
##  - a fight hides the top bar but Menu and the strip, the d-pad and the Do row, keeps the stance
##    picker and Flee, and the status says only who; it all comes back when the fight ends;
##  - the converted sheets: a plan's row compact with × to cancel; the fire's row with its hours;
##    Rest's rows with the rest they give back (green); the Food sheet's bar; Skills' rule behind a
##    tap; News' prices as chips.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_ui065b_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Building := preload("res://sim/systems/building.gd")
const Pictures := preload("res://view/pictures.gd")
const UI := preload("res://view/ui_theme.gd")
const R := preload("res://tools/ui_rows065.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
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
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b))


func _button(start: String, visible_only := false) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start) and (not visible_only or b.is_visible_in_tree()):
			return b
	return null


func _labels() -> Array:
	return m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree())


func _text() -> String:
	return " | ".join(_labels().map(func(l): return String(l.text)) + _buttons().filter(func(b): return b.is_visible_in_tree()).map(func(b): return String(b.text)))


func _fold_open(word: String) -> bool:
	for b in _buttons():
		if b.has_meta("fold") and String(b.text).begins_with(word):
			return bool(b.get_meta("fold_open", false))
	return false


func _give(item: String, k := 1, q := 0) -> void:
	var w = m.world
	Inventory.add(w.pc_entity().inventory, item, k, 0.0, q)
	w.ledger_change(item, k)


func _run() -> void:
	await _frames(4)
	var w = m.world
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time
	pc.action = null
	m._stop_time()
	await _cast(w, pc)
	await _pack(w, pc)
	await _fight(w, pc)
	await _sheets(w, pc)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- Cast ---------------------------------------------------------------------------------------

func _cast(w, pc) -> void:
	var defs = m.defs
	pc.skills["magic"] = 4.0
	for sp in ["hearthglow", "ward", "knit", "bulwark", "warmth_weave"]:
		if not Magic.knows(pc, sp):
			Magic.learn(w, defs, pc, sp)
	for k in pc.needs:
		pc.needs[k] = 100.0
	pc.hp = pc.hp_max
	pc.injuries = []
	_give("wool_cloak")
	m._open_magic()
	await _frames(3)
	var hg := _button("Hearthglow")
	check("Cast: Hearthglow's row has its picture", hg != null and hg.get_meta("icon_of", null) == Pictures.of(defs, "spell:hearthglow"), "")
	check("Cast: Hearthglow costs [food]−20, red", R.has_chip(hg, "food", "−20", "bad"), "%s" % [R.chips(hg)])
	check("Cast: and gives Warmth +12°C 4hr, green", R.has_chip(hg, "", "Warmth +12°C 4hr", "good"), "%s" % [R.chips(hg)])
	check("Cast: the row is its name, no price in words", hg != null and String(hg.text) == "Hearthglow", hg.text if hg != null else "")
	var wd := _button("Ward")
	check("Cast: Ward costs [rest]−15 and Absorbs 2 damage 6 rounds", R.has_chip(wd, "rest", "−15", "bad") and R.has_chip(wd, "", "Absorb 2 damage 6 rounds", "good"), "%s" % [R.chips(wd)])
	var fold := _fold_head("Can't cast right now")
	check("Cast: what can't be cast now is folded, closed at first", fold != null and not _fold_open("Can't cast right now"), _text().substr(0, 400))
	var kn := _button("Knit")
	check("Cast: Knit (nobody to knit) is in the fold, greyed", kn != null and kn.disabled and R.fold_of(m.sheet, kn).begins_with("Can't cast right now"), "%s" % [R.fold_of(m.sheet, kn) if kn != null else "no row"])
	var greyed_outside := _buttons().filter(func(b): return b.disabled and b.has_meta("compact") and R.fold_of(m.sheet, b) == "")
	check("Cast: no greyed row outside a fold", greyed_outside.is_empty(), "%s" % [greyed_outside.map(func(b): return b.text)])
	var en := _button("Warmth-weave: Wool cloak")
	check("Cast: the enchanting's row: the cloak's picture, its hour", en != null and en.get_meta("icon_of", null) == UI.icon(defs, "wool_cloak") and String(en.text).ends_with("· 1hr"), en.text if en != null else _text().substr(0, 400))
	check("Cast: [food]−30 red, +4 warmth 30 days green", R.has_chip(en, "food", "−30", "bad") and R.has_chip(en, "", "+4 warmth 30 days", "good"), "%s" % [R.chips(en)])
	var bw := _button("Bulwark")
	check("Cast: an aura's row has its price an hour too", R.has_chip(bw, "rest", "−10/hr", "bad") and R.has_chip(bw, "", "+1 armour 3 tiles", "good"), "%s" % [R.chips(bw)])
	if bw != null:
		bw.pressed.emit()
	await _frames(3)
	check("Cast: tapped, the aura is held", Magic.aura_of(pc) == "bulwark", "%s" % [pc.ai.get("aura")])
	m._open_magic()
	await _frames(3)
	var held := _button("Holding Bulwark")
	var drop = R.side_of(held)
	check("Cast: the aura held is a row, with Drop beside it", held != null and drop != null and String(drop.text) == "Drop", _text().substr(0, 400))
	if drop != null:
		drop.pressed.emit()
	await _frames(3)
	check("Cast: Drop lets it go", Magic.aura_of(pc) == "", "%s" % [pc.ai.get("aura")])
	m.sheet.close()


# --- Pack ---------------------------------------------------------------------------------------

func _pack(w, pc) -> void:
	var defs = m.defs
	for st in pc.inventory.duplicate():
		var d: Dictionary = defs.get_def("items", String(st.item))
		if "clothing" in d.get("tags", []) or d.has("weapon") or int(d.get("block", 0)) > 0:
			Inventory.take(pc.inventory, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(st.qty))
	pc.ai.erase("wear")
	pc.ai.erase("hand")
	_give("hide_cloak")
	_give("spear")
	_give("turnip", 3)
	m._pack_tab = "pack"
	m._open_pack()
	await _frames(3)
	check("Pack: an Equipped fold, closed at first", _fold_head("Equipped") != null, _text().substr(0, 300))
	check("Pack: Carried, open (a heading, its rows in no fold)", _labels().any(func(l): return String(l.text).begins_with("Carried") and l.has_meta("heading")) and _carried_row("Turnip") != null, _text().substr(0, 300))
	check("Pack: the worn cloak isn't in Carried", _carried_row("Hide cloak") == null and String(Needs.worn(defs, pc).get("cloak", "")) == "hide_cloak", _text().substr(0, 400))
	check("Pack: nor the spear in hand", _carried_row("Spear") == null and String(Arms.hand(defs, pc, "melee").get("item", "")) == "spear", _text().substr(0, 400))
	check("Pack: what is only carried is (turnips)", _carried_row("Turnip") != null, _text().substr(0, 400))
	R.open_fold(m.sheet, "Equipped")
	await _frames(2)
	var row := _equipped_row("Hide cloak")
	check("Pack: under Equipped, the cloak, Unequip at its end", not row.is_empty() and String(row[1].text) == "Unequip", _text().substr(0, 400))
	check("Pack: drawn as the gear strip draws it (a thumb with its armour mark)", not row.is_empty() and row[2] != null and int(row[2].thing.get("armour", 0)) >= 1, "")
	if not row.is_empty():
		row[1].pressed.emit()
	await _frames(3)
	check("Pack: Unequip leaves the cloak carried", Inventory.count(pc.inventory, "hide_cloak") == 1, "%s" % [pc.inventory])
	check("Pack: and the place bare", not Needs.worn(defs, pc).has("cloak") and Needs.carried_armour(defs, pc) == 0, "%s" % [Needs.worn(defs, pc)])
	var c = _carried_row("Hide cloak")
	var eq = _extra_of(c)
	check("Pack: it is in Carried now, with Equip", c != null and eq != null and String(eq.text) == "Equip", _text().substr(0, 400))
	if eq != null:
		eq.pressed.emit()
	await _frames(3)
	check("Pack: Equip wears it again", String(Needs.worn(defs, pc).get("cloak", "")) == "hide_cloak", "%s" % [Needs.worn(defs, pc)])
	R.open_fold(m.sheet, "Equipped")
	var sp := _equipped_row("Spear")
	if not sp.is_empty():
		sp[1].pressed.emit()
	await _frames(3)
	check("Pack: Unequip the spear: the hand empty, the spear carried", String(Arms.hand(defs, pc, "melee").get("item", "")) == "" and Inventory.count(pc.inventory, "spear") == 1, "%s" % [Arms.hand(defs, pc, "melee")])
	var sc = _extra_of(_carried_row("Spear"))
	if sc != null:
		sc.pressed.emit()
	await _frames(3)
	check("Pack: Equip holds it again", String(Arms.hand(defs, pc, "melee").get("item", "")) == "spear", "%s" % [Arms.hand(defs, pc, "melee")])
	var t = _carried_row("Turnip")
	check("Pack: Store/Drop is still the row's own button", t != null and String(t.get_child(t.get_child_count() - 1).text) in ["Store", "Drop"], "")
	m.sheet.close()


## A row (HBox) of the Carried fold whose words begin so, else null.
func _carried_row(words: String):
	for h in m.sheet._rows.find_children("*", "HBoxContainer", true, false):
		if _going(h) or not h.is_visible_in_tree():
			continue
		for l in h.get_children():
			if l is Label and String(l.text).begins_with(words) and R.fold_of(m.sheet, l) == "":
				return h
	return null


## [words, its Unequip button, its thumb] of an Equipped row whose words begin so, else [].
func _equipped_row(words: String) -> Array:
	for h in m.sheet._rows.find_children("*", "HBoxContainer", true, false):
		if _going(h) or R.fold_of(m.sheet, h.get_child(h.get_child_count() - 1)).begins_with("Equipped") == false:
			continue
		var l = null
		var thumb = null
		for c in h.get_children():
			if c is Label and String(c.text).begins_with(words):
				l = c
			if c.has_method("marks"):
				thumb = c
		var b = h.get_child(h.get_child_count() - 1)
		if l != null and b is Button:
			return [String(l.text), b, thumb]
	return []


func _extra_of(h):
	if h == null:
		return null
	for c in h.get_children():
		if c is Button and c.has_meta("extra"):
			return c
	return null


# --- the fight ----------------------------------------------------------------------------------

func _fight(w, pc) -> void:
	var hud = m.hud
	pc.spells = ["firebolt", "mend"]
	pc.needs["warmth"] = 64.0
	var wolf = Animals.spawn_at(w, m.defs, "wolf", pc.pos + Vector2i(3, 0))
	Combat.engage(w, m.defs, wolf, pc)
	await _frames(4)
	check("Fight: the fight's screen is on", hud.in_fight_mode(), "")
	check("Fight: the top bar's date and clock are hidden, the needs moved down (0.80)", hud._needs_grid.get_parent() == hud.stats_panel and not hud._time.is_visible_in_tree() and not hud._date.is_visible_in_tree(), "")
	check("Fight: Menu stays, on the fight's row of icons (0.80)", hud.fight_menu_button.is_visible_in_tree(), "")
	var pics: Array = hud.stats_panel.find_children("*", "TextureRect", true, false).filter(func(t): return t.is_visible_in_tree() and t.texture != null)
	check("Fight: the stats bar's HP and needs have their pictures", pics.size() >= 6, "%d pictures" % pics.size())
	check("Fight: the d-pad is hidden", not hud.pad.is_visible_in_tree(), "")
	var do_b = _hud_button("Do")
	check("Fight: the Do row and Stance and Pack are hidden", do_b != null and not do_b.is_visible_in_tree() and not hud._stance_button.is_visible_in_tree() and not hud._pack_button.is_visible_in_tree(), "")
	check("Fight: Stance shows, on the fight's row (0.80: its sheet has Flee)", hud.fight_stance_button.is_visible_in_tree(), "")
	check("Fight: the status says who, not the stance or HP again", String(hud._status.text).begins_with("Fighting the wolf") and not "HP" in String(hud._status.text), String(hud._status.text))
	Combat.leave_combat(w, pc)
	Combat.leave_combat(w, wolf)
	wolf.pos = pc.pos + Vector2i(30, 0)
	await _frames(8)
	check("Fight: over, the top bar, the pad and the Do row are back", not hud.in_fight_mode() and hud._needs_grid.is_visible_in_tree() and hud.pad.is_visible_in_tree() and do_b != null and do_b.is_visible_in_tree(), "fight mode %s" % hud.in_fight_mode())
	check("Fight: and the fight's row and stats bar have gone", not hud.fight_row.is_visible_in_tree() and not hud.stats_panel.is_visible_in_tree() and _menu() != null and _menu().is_visible_in_tree(), "")


func _menu():
	for b in m.hud.top_panel.find_children("*", "Button", true, false):
		if String(b.text) == "Menu":
			return b
	return null


func _hud_button(words: String):
	for b in m.hud.find_children("*", "Button", true, false):
		if String(b.text) == words:
			return b
	return null


# --- the other sheets ---------------------------------------------------------------------------

func _sheets(w, pc) -> void:
	var defs = m.defs
	for k in pc.needs:
		pc.needs[k] = 100.0
	pc.needs["rest"] = 45.0
	m._open_rest()
	await _frames(2)
	var relax := _button("Relax for an hour")
	check("Rest: Relax gives rest back, a green chip", relax != null and R.chips(relax).any(func(c): return c[0] == "rest" and c[2] == "good" and String(c[1]).begins_with("+")), "%s" % [R.chips(relax)])
	var sleep := _button("Sleep til rested")
	check("Rest: Sleep til rested gives the rest to 100 (+55)", R.has_chip(sleep, "rest", "+55", "good"), "%s" % [R.chips(sleep)])
	m._open_need("food")
	await _frames(2)
	check("Food: the sheet opens on the need's bar and number", m.sheet._rows.find_children("*", "HBoxContainer", true, false).any(func(h): return h.has_meta("bar_row") and not _going(h)), _text().substr(0, 300))
	m._open_skills()
	await _frames(2)
	# 0.99 (skills_no_how): no "How skills grow" row and no paragraph: Help has the rule
	check("Skills: no rule on the page (Help has it)", not _labels().any(func(l): return String(l.text).begins_with("How skills grow") or String(l.text).begins_with("Skills grow by doing")), _text().substr(0, 300))
	# a plan beside you, and a fire
	var at: Vector2i = pc.pos
	var why: String = m._apply({"type": "place_plan", "structure": "nest", "x": at.x + 1, "y": at.y})
	m._open_do()
	await _frames(3)
	var plan := _button("Work on nest")
	check("Here: a plan's row is compact, 'Work on nest' and its time", why == "" and plan != null and plan.has_meta("compact") and String(plan.text).contains("· "), "%s / %s" % [why, _text().substr(0, 300)])
	var cancel = R.side_of(plan)
	check("Here: × at its end cancels it", cancel != null and String(cancel.text) == "×", "")
	if cancel != null:
		var before: int = w.plans.size()
		cancel.pressed.emit()
		await _frames(2)
		check("Here: and does", w.plans.size() == before - 1, "%d plans" % w.plans.size())
	m.sheet.close()


## 0.82: a fold's header (Sheet.begin_fold): the fold look and an arrow, its words without "+" / "−".
func _fold_head(start: String, open := false) -> Button:
	for b in _buttons():
		if b.has_meta("fold") and bool(b.get_meta("fold_open", false)) == open and String(b.text).begins_with(start):
			return b
	return null
