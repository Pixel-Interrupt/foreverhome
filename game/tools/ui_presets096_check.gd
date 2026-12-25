extends SceneTree
## 0.96: the ready-made stance cards on the real screen (view/stance_cards.gd preset_rows, main's FleeRow):
##  - the Stance sheet has a ready-made card for each intent and method, and Flee; no intent or method rows;
##  - exactly one card is lit: the custom card in use, else the ready-made one that is the stance;
##  - a tap on a ready-made card fights by it and puts a custom card by; a hold shows its settings, fixed;
##  - a Magic card's words carry the bolt, and a New card made from it is a Magic card;
##  - nothing runs off the right of a 411-wide screen.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_presets096_check.gd -- --world-dir DIR --no-new-world [--shots DIR]

const Sheet := preload("res://view/sheet.gd")
const Cards := preload("res://sim/systems/cards.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const ArenaView := preload("res://view/arena_view.gd")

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
	i = args.find("--world-dir")
	var wd := String(args[i + 1]) if i >= 0 and i + 1 < args.size() else OS.get_user_data_dir()
	var log_dir := wd.path_join("arena_log_check096")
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


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b) and b.is_visible_in_tree())


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start) or String(b.text).begins_with("● " + start):
			return b
	return null


func _meta(key: String) -> Array:
	return _buttons().filter(func(b): return b.has_meta(key))


## Nothing in the sheet ends past the screen's right edge.
func _fits(name: String) -> void:
	var w: float = root.get_visible_rect().size.x
	var over := _buttons().filter(func(b): return b.get_global_rect().end.x > w + 1.0)
	check(name + ": nothing past the right edge", over.is_empty(), str(over.map(func(b): return [b.text, b.get_global_rect().end.x])))


func _lit() -> Array:
	return _buttons().filter(func(b): return String(b.text).begins_with("● "))


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(10)
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for it in ["longbow", "axe"]:
		Inventory.add(pc.inventory, it, 1)
		w.ledger_change(it, 1)
	for sp in ["mend", "firebolt"]:
		Magic.learn(w, defs, pc, sp)
	for k in defs.ids("needs"):
		pc.needs[k] = 100.0
	m._command({"type": "stance", "intent": "defensive", "method": "melee"})
	m._open_stance()
	await _frames(8)
	var presets := _meta("preset")
	check("the Stance sheet has a ready-made card for each preset, and Flee", presets.size() == Cards.PRESETS.size() + 1, "%d" % presets.size())
	var names := presets.map(func(b): return String(b.text).trim_prefix("● "))
	check("...named as the designer's: Aggressive melee, Protective ranged, Flee", names.has("Aggressive melee") and names.has("Protective ranged") and names.has("Defensive magic") and names.has("Flee"), str(names))
	var bare := _buttons().map(func(b): return String(b.text).trim_prefix("● ")).filter(func(t): return t in ["Aggressive", "Defensive", "Protect", "Subdue", "Melee", "Ranged", "Magic"])
	check("no intent or method rows left", bare.is_empty(), str(bare))
	check("exactly one lit, the stance", _lit().size() == 1 and String(_lit()[0].text) == "● Defensive melee", str(_lit().map(func(b): return b.text)))
	check("the title names the card", String(m.sheet._title.text) == "Stance · Defensive melee", m.sheet._title.text)
	_fits("the Stance sheet")
	await _shot("presets096_sheet")
	# a custom card in use: it alone is lit
	var mine := {"name": "Battle mage", "react": [{"when": "ally_hurt", "do": "mend"}], "close": "stand", "near": {"use": "firebolt"}, "else": "ranged"}
	check("keep a card and fight by it", m._command({"type": "card_save", "slot": -1, "card": mine}) and m._command({"type": "card_use", "slot": 0}))
	m._open_stance()
	await _frames(8)
	check("the designer's case: a custom card in use, no ready-made card lit with it", _lit().size() == 1 and _lit()[0].has_meta("card"), str(_lit().map(func(b): return b.text)))
	# a tap on a ready-made card: it fights by it, the custom card put by
	var ar := _button("Aggressive ranged")
	if ar != null:
		ar.emit_signal("pressed")
	await _frames(8)
	check("a tap on a ready-made card fights by it", String(pc.stance.intent) == "aggressive" and String(pc.stance.method) == "ranged" and not pc.ai.has("card"), "%s %s" % [pc.stance, pc.ai.get("card")])
	check("...and it alone is lit", _lit().size() == 1 and String(_lit()[0].text) == "● Aggressive ranged", str(_lit().map(func(b): return b.text)))
	# a hold: the card's settings, fixed; no way to change it
	var more: String = m._cards().preset_more("protect", "ranged")
	check("a hold shows its settings and that it's fixed", more.contains("guard the most hurt") and more.contains("Far sling or bow") and more.contains("can't be changed or removed"), more)
	var held := _button("Protective ranged")
	check("...the row can be held (it wears the corner)", held != null and held.get_children().any(func(c): return c is Sheet.DogEar), "")
	# Magic: the bolt is in its words, and a New card from it fights by magic
	var mc: Dictionary = m._cards().preset_card("aggressive", "magic")
	check("a Magic card's words carry the bolt", String(mc.near.use) == "firebolt" and Cards.derive(Cards.sanitize(defs, mc)) == {"intent": "aggressive", "method": "magic"}, str(mc))
	check("written out, each ready-made card stands for its own stance (not Subdue: no card fights to knock out)", Cards.PRESETS.filter(func(p): return String(p[0]) != "subdue").all(func(p): return Cards.derive(Cards.sanitize(defs, m._cards().preset_card(String(p[0]), String(p[1])))) == {"intent": String(p[0]), "method": String(p[1])}), "")
	m._command({"type": "stance", "intent": "aggressive", "method": "magic"})
	m._cards().back = func(): m._open_stance()
	m._cards().edit(-1)
	await _frames(6)
	check("a New card starts as the ready-made card you fight by (Magic too)", Cards.derive(m._cards().draft) == {"intent": "aggressive", "method": "magic"}, str(m._cards().draft))
	# Flee: lit alone
	m._command({"type": "flee"})
	m._open_stance()
	await _frames(8)
	check("Flee lit alone", _lit().size() == 1 and String(_lit()[0].name) == "FleeRow", str(_lit().map(func(b): return b.text)))
	await _shot("presets096_flee")
	m.sheet.close()
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
