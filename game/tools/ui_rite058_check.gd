extends SceneTree
## 0.58 on the real screen, headless: Tend the land is a spell on the Magic tab for anyone who knows
## magic (even with no spell learned), its price in short; pressed, it runs like work (the Wait
## toggle on, the status line and its bar), the motes are drawn about the caster (dull on strained
## land), and at its end the land eases with its burst and the toast saying the price. Without
## magic the Cast tab is greyed (1.3) and there is no tending anywhere in Do.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_rite058_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Strain := preload("res://sim/systems/strain.gd")
const R := preload("res://tools/ui_rows065.gd")
const Magic := preload("res://sim/systems/magic.gd")

var m
var n := 0
var failed := 0
var place := ""
var began := -1
var drew := false


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _strain(w, strain: float) -> void:
	var pe = w.entities[int(w.place_ids[place])]
	pe.ai["strain"] = int(round(strain * 1000.0))


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	var defs = m.defs
	var hud = m.hud
	var pc = w.pc_entity()
	if n == 5:
		for id in w.entity_ids():
			if id != w.pc:
				w.entities[id].ai["offered_at"] = w.time
		place = Strain.place_of(w, defs, pc)
		check("the player stands in a village's land", place != "", "at %s" % [pc.pos])
		# No magic: the Cast tab greyed, and Do never offers tending.
		pc.skills.erase("magic")
		pc.spells.clear()
		_strain(w, 20.0)
		m._open_do()
		# 1.3 (do_tab_icons): the Cast tab keeps its slot in the bar, greyed until there is magic
		check("without magic the Cast tab is greyed", _button("Cast") != null and _button("Cast").has_meta("tab_greyed"), _sheet_text().substr(0, 300))
		check("nor any Tend the land in Do", not "Tend the land" in _sheet_text(), _sheet_text().substr(0, 400))
		m.sheet.close()
		# Magic known, nothing learned: the spell is there.
		pc.skills["magic"] = 1.0
		for k in pc.needs:
			pc.needs[k] = 100.0
		m._open_magic()
		var t := _sheet_text()
		check("knowing magic, the Cast tab shows", _button("Cast") != null and not _button("Cast").has_meta("tab_greyed"), t.substr(0, 300))
		check("with Tend the land under Cast, though no spell is learned", "cast" in t.to_lower() and "No spells learned yet" in t, t.substr(0, 500))
		var b = _button("Tend the land")
		check("its row says the price, a red chip a need (five, −6 each)", b != null and R.chips(b).filter(func(c): return c[1] == "−6" and c[2] == "bad").size() == 5 and not b.disabled, "%s" % [R.chips(b)])
		check("and its words (held for a long press) say it strains nothing", "no strain" in Magic.effect_words(defs, Strain.TEND), Magic.effect_words(defs, Strain.TEND))
		if b != null:
			b.pressed.emit()
		began = w.time
		check("pressed, the channel begins", Magic.channeling(pc, Strain.TEND), "%s" % [pc.action])
		check("the sheet closes and time runs", not m.sheet.visible and hud.hold_button.button_pressed, "sheet %s hold %s" % [m.sheet.visible, hud.hold_button.button_pressed])
	elif n > 5 and n < 2000 and began >= 0:
		if not drew and m.map_view._fx._tend_sev.has(pc.id):
			drew = true
			check("the motes are drawn about the caster", true)
			check("dull on strained land (the severity is read)", float(m.map_view._fx._tend_sev[pc.id][1]) > 0.0, "%s" % [m.map_view._fx._tend_sev[pc.id]])
			check("the status line says the tending and what's left", String(hud._status.text).begins_with("Tend the land:") and "left" in String(hud._status.text), String(hud._status.text))
			check("and its bar shows", hud._progress.visible, "")
		if began >= 0 and not Magic.channeling(pc) and w.time > began:
			check("the motes were drawn before it ended", drew, "")
			var tended: Array = w.events.filter(func(ev): return String(ev.kind) == "tended_land" and int(ev.who[0]) == pc.id)
			check("at its end the land is tended", not tended.is_empty() and Strain.strain_of(w, place) < 20.0, "strain %.2f" % Strain.strain_of(w, place))
			var burst: bool = m.map_view._fx._bursts.any(func(bb): return String(bb.kind) == "tend")
			check("with its burst", burst, "%s" % [m.map_view._fx._bursts])
			began = -1
			n = 3000
	elif n == 3003:
		check("the toast says the land and the price", "You tend the land" in String(hud._toast.text) and "belonging −6" in String(hud._toast.text), String(hud._toast.text))
		check("the Wait toggle went off with the work done", not hud.hold_button.button_pressed, "")
		print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
		quit(0 if failed == 0 else 1)
	elif n == 2000:
		check("the tending ended within 2000 frames", false, "action %s at %d (began %d)" % [pc.action, w.time, began])
		print("FAILED %d" % failed)
		quit(1)
	return false


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


func _button(prefix: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd is Button and String(nd.text).begins_with(prefix) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null
