extends SceneTree
## 0.64: enchantments on the screen (systems/enchant.gd). Do → Magic lists Enchant rows for each
## carried thing a known enchantment takes to ("Warmth-weave: Wool cloak · food −30"), greyed with
## why; pressed, the hour's working begins and time runs; the woven cloak's row in the Pack is
## marked, its card says what it does and the days left, the gear sheet counts its warmth and a
## warded piece's armour; the icon is the item's own; the Help page has an Enchantments part from
## the data; a fade is toasted.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_ench064_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const R := preload("res://tools/ui_rows065.gd")
const Enchant := preload("res://sim/systems/enchant.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Help := preload("res://view/help.gd")
const UI := preload("res://view/ui_theme.gd")

var m
var n := 0
var failed := 0
var began := -1
var done := false


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _give(items: Array) -> void:
	var w = m.world
	var pc = w.pc_entity()
	for s in pc.inventory.duplicate():
		w.ledger_change(String(s.item), -int(s.qty))
	pc.inventory.clear()
	for it in items:
		Inventory.add(pc.inventory, it, 1, 0.0, 0)
		w.ledger_change(it, 1)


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


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	if n == 5:
		for id in w.entity_ids():
			if id != w.pc:
				w.entities[id].ai["offered_at"] = w.time
		pc.skills["magic"] = 2.0
		pc.spells = ["firebolt", "hearthglow", "ward", "warding", "warmth_weave"]
		for k in pc.needs:
			pc.needs[k] = 100.0
		_give(["wool_cloak", "hide_cloak", "spear", "axe"])
		m._open_magic()
		var t := _sheet_text()
		check("the Magic tab has an Enchant heading", t.to_lower().contains("enchant"), t.substr(0, 400))
		var b = _button("Warmth-weave: Wool cloak")
		check("a row for the wool cloak, with its price (a red chip) and what it gives (green)", b != null and R.has_chip(b, "food", "−30", "bad") and R.has_chip(b, "", "+4 warmth 30 days", "good") and not b.disabled, "%s" % [R.chips(b) if b != null else t.substr(0, 600)])
		check("its picture is the cloak's", b != null and b.get_meta("icon_of", null) == UI.icon(m.defs, "wool_cloak"), "")
		check("Warding offers the hide cloak", _button("Warding: Hide cloak") != null, t.substr(0, 600))
		check("no row puts a weave on the axe", _button("Warmth-weave: Axe") == null, t.substr(0, 600))
		pc.needs["food"] = 25.0
		m._open_magic()
		R.open_fold(m.sheet, "Can't cast right now")
		var grey = _button("Warmth-weave: Wool cloak")
		check("too hungry, the row is greyed with why, under Can't cast right now", grey != null and grey.disabled and R.fold_of(m.sheet, grey).begins_with("Can't cast right now") and _sheet_text().contains("more than"), _sheet_text().substr(0, 600))
		pc.needs["food"] = 100.0
		m._open_magic()
		b = _button("Warmth-weave: Wool cloak")
		if b != null:
			b.pressed.emit()
		began = w.time
		check("pressed, the working begins", Magic.channeling(pc, "warmth_weave"), "%s" % [pc.action])
		check("the sheet closes and time runs", not m.sheet.visible and m.hud.hold_button.button_pressed, "sheet %s" % m.sheet.visible)
		return false
	if began >= 0 and not done:
		if Magic.channeling(pc) and n < 4000:
			return false
		done = true
		var en := {}
		for s in pc.inventory:
			if String(s.item) == "wool_cloak" and s.has("en"):
				en = s.en
		check("the cloak is woven", not en.is_empty(), "%s" % [pc.inventory])
		if m.hud.hold_button.button_pressed:
			m.hud.hold_button.button_pressed = false
		m._stop_time()
		m._open_pack()
		R.open_fold(m.sheet, "Equipped")   # 0.65: worn, it is under Equipped (closed at first)
		var pt := _sheet_text()
		check("the Pack marks it (worn, under Equipped)", pt.contains("Wool cloak (warmth-woven) · shoulders"), pt.substr(0, 800))
		var words: String = m._item_words("wool_cloak", 0, en)
		check("its card says what it does and the days left", words.contains("+4 warmth while worn") and words.contains("days left"), words.substr(0, 300))
		var g: Array = m._gear_groups(pc, true, true)
		var cloak := {}
		for grp in g:
			for th in grp.get("things", []):
				if String(th.get("title", "")).begins_with("Wool cloak"):
					cloak = th
		check("the gear sheet's cloak is the woven one, warmer", not cloak.is_empty() and String(cloak.title).contains("warmth-woven") and int(cloak.warmth) == 11 + 4, "%s" % [cloak])
		check("and it has the item's own icon", not cloak.is_empty() and cloak.tex == UI.icon(defs, "wool_cloak") and cloak.tex != null, "%s" % [cloak.get("tex")])
		# a warded hide cloak, chosen: its armour shows 2 and the Wears line counts it
		Inventory.take(pc.inventory, "hide_cloak", 1)
		Inventory.add(pc.inventory, "hide_cloak", 1, 0.0, 0, {"id": "warding", "until": w.time + 10 * 86400})
		m._command({"type": "wear", "item": "hide_cloak", "q": 0})
		g = m._gear_groups(pc, true, true)
		var hide := {}
		var wears := ""
		for grp in g:
			if String(grp.get("word", "")).begins_with("Wears"):
				wears = String(grp.word)
			for th in grp.get("things", []):
				if String(th.get("title", "")).begins_with("Hide cloak"):
					hide = th
		check("a warded hide cloak shows armour 2", not hide.is_empty() and int(hide.armour) == 2 and String(hide.body).contains("Armour 2"), "%s" % [hide])
		check("and the Wears line counts it", wears.contains("armour 2"), wears)
		# Help
		var h := Help.text("magic", defs)
		check("Help → Magic has Enchantments from the data", h.contains("[b]Enchantments[/b]") and h.contains("Flame edge") and h.contains("Tireless") and h.contains("the hermit teaches it"), h.substr(h.find("Enchantments"), 600))
		check("with no version in it", not h.contains("0.64") and not h.contains("new in"), "")
		# a fade is toasted
		var e0: int = w.events.size()
		for s in pc.inventory:
			if s.has("en"):
				s.en["until"] = w.time
		Enchant.day(w, defs)
		var faded: Array = w.events.slice(e0).filter(func(ev): return String(ev.kind) == "enchant_faded")
		check("the fades are told", faded.size() == 2, "%s" % [faded])
		var said: String = load("res://view/event_text.gd").told(faded[0], w, defs) if not faded.is_empty() else ""
		check("in plain words", said.contains("the enchantment faded"), said)
		print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
		quit(0 if failed == 0 else 1)
		return true
	return false
