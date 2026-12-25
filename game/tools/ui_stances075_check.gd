extends SceneTree
## 0.75 Custom Stances on the real screen (view/stance_cards.gd; 0.80: the Stance sheet in a fight, no fight bar):
##  - the Stance sheet lists your cards (a tap fights by one) and opens the cards sheet;
##  - the editor has a row a slot, top to bottom (opener x2, reactions x3, the close, beside, near,
##    far, the otherwise), and its pickers set them; "Keep this card" keeps it;
##  - in a fight the Stance sheet (the fight's top row) shows the card in use, a tap switches cards,
##    and a tap on a method is a preset again;
##  - the Arena's sheet for you lists your cards for the match;
##  - nothing runs off the right of a 411-wide screen.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_stances075_check.gd -- --world-dir DIR --no-new-world [--shots DIR]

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
	var log_dir := wd.path_join("arena_log_check075")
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
	for sp in ["mend", "bulwark", "firebolt", "ward"]:
		Magic.learn(w, defs, pc, sp)
	for k in defs.ids("needs"):
		pc.needs[k] = 100.0
	# --- the Stance sheet, no cards yet
	m._open_stance()
	await _frames(8)
	check("the Stance sheet has Make and change cards", _button("Make and change cards") != null)
	check("...and no card rows yet", _meta("card").is_empty())
	await _shot("stance075_sheet_empty")
	# --- the designer's two cards, kept by the commands the screen sends
	var mage := {"name": "Battle mage", "open": [{"use": "bulwark"}], "react": [{"when": "ally_hurt", "do": "mend"}], "close": "stand",
			"beside": {"use": "melee"}, "near": {"use": "firebolt", "g": 25}, "far": {"use": "ranged"}, "else": "ranged"}
	var healer := {"name": "Field healer", "open": [{"use": "bulwark"}], "react": [{"when": "ally_hurt", "do": "mend"}, {"when": "ally_unwarded", "do": "ward", "reach": 1}],
			"close": "keep", "else": "ranged"}
	check("keep two cards", m._command({"type": "card_save", "slot": -1, "card": mage}) and m._command({"type": "card_save", "slot": -1, "card": healer}))
	m._open_stance()
	await _frames(8)
	var rows := _meta("card")
	check("the Stance sheet lists both cards", rows.size() == 2, "%d" % rows.size())
	if rows.size() == 2:
		rows[1].emit_signal("pressed")
		await _frames(8)
		check("a tap on a card fights by it", int(pc.ai.get("card", -1)) == 1 and String(pc.stance.intent) == "defensive", "%s %s" % [pc.ai.get("card"), pc.stance])
	_fits("the Stance sheet")
	await _shot("stance075_sheet_cards")
	# --- the cards sheet and the editor
	m._cards().back = func(): m._open_stance()
	m._cards().open_list()
	await _frames(8)
	check("the cards sheet lists both and New card", _meta("card").size() == 2 and _button("New card") != null)
	await _shot("stance075_cards")
	m._cards().edit(0)
	await _frames(8)
	var slots := _meta("slot").map(func(b): return String(b.get_meta("slot")))
	check("the editor has a row a slot, in order", slots == ["open0", "open1", "react0", "react1", "react2", "close", "beside", "near", "far", "else"], str(slots))
	var near: Button = _meta("slot").filter(func(b): return String(b.get_meta("slot")) == "near")[0] if slots.has("near") else null
	check("near shows its spell and its guard in plain words", near != null and String(near.text).find("Firebolt") >= 0, near.text if near != null else "")
	check("no tile numbers on the editor", not _buttons().any(func(b): return String(b.text).find("tiles") >= 0))
	_fits("the editor")
	await _shot("stance075_editor_top")
	m.sheet._scroll.scroll_vertical = 100000
	await _shot("stance075_editor_bottom")
	# a reaction's picker: the trigger and the action, the reach for a heal, the guard
	m._cards()._pick_reaction(1)
	await _frames(8)
	check("the reaction picker offers every trigger", Cards.TRIGGERS.all(func(t): return _button(m._cards().TRIGGER_WORDS[t]) != null))
	check("...and an empty reaction shows no actions", _button("Go for the foe") == null)
	var hurt_b := _button("An ally is hurt")
	if hurt_b != null:
		hurt_b.emit_signal("pressed")
		await _frames(8)
	var ward_b := _button("Ward")
	check("...and the actions", ward_b != null and _button("Mend") != null and _button("Go for the foe") != null)
	var mend_b := _button("Mend")
	if mend_b != null:
		mend_b.emit_signal("pressed")
		await _frames(8)
	check("a heal defaults to go to them", int(m._cards().draft.react[1].reach) == 0 and _button("Go to them") != null and _button("Only if in reach") != null)
	check("a spell has its rest guard", _button("Stop below 25 rest") != null)
	_fits("the reaction picker")
	await _shot("stance075_reaction")
	var g50 := _button("Stop below 50 rest")
	if g50 != null:
		g50.emit_signal("pressed")
		await _frames(6)
	check("the guard is set", int(m._cards().draft.react[1].g) == 50)
	m._cards()._pick_band("near")
	await _frames(8)
	check("the near picker: hand to hand, sling or bow, and the bolts", _button("Hand to hand") != null and _button("Sling or bow") != null and _button("Firebolt") != null)
	_fits("the distance picker")
	await _shot("stance075_near")
	m._cards().open_editor()
	await _frames(6)
	var keep := _button("Keep this card")
	if keep != null:
		keep.emit_signal("pressed")
		await _frames(8)
	var kept: Dictionary = Cards.cards(pc)[0]
	check("Keep this card keeps the change", String(kept.react[1].when) == "ally_hurt" and String(kept.react[1].do) == "mend" and int(kept.react[1].g) == 50, str(kept.react))
	m.sheet.close()
	await _frames(4)
	# --- a fight (0.80: no fight bar): Stance on the fight's top row opens the sheet with the cards, the
	# one in use marked; a tap switches; a method tap is a preset again
	Commands_use(0)
	var wolf = Animals.spawn_at(w, defs, "wolf", pc.pos + Vector2i(4, 0))
	if wolf != null:
		wolf.hp_max = 400
		wolf.hp = 400
		Combat.engage(w, defs, wolf, pc)
	m._stop_time()
	await _frames(30)
	check("a fight: its screen, Stance on its top row", m.hud.in_fight_mode() and m.hud.fight_stance_button.is_visible_in_tree(), "")
	m.hud.fight_stance_button.emit_signal("pressed")
	await _frames(8)
	var on_card := _button("Battle mage")
	check("in a fight the Stance sheet shows the card in use", String(m.sheet._title.text) == "Stance · Battle mage" and on_card != null and String(on_card.text).begins_with("● "),
			"'%s' %s" % [m.sheet._title.text, on_card.text if on_card != null else "-"])
	check("...both cards, and Flee", _meta("card").size() == 2 and _button("Flee") != null)
	_fits("the Stance sheet in a fight")
	await _shot("stance075_fight_stance")
	var other: Button = _meta("card").filter(func(b): return int(b.get_meta("card")) == 1)[0]
	other.emit_signal("pressed")
	await _frames(10)
	check("a tap switches the card mid-fight", int(pc.ai.get("card", -1)) == 1 and String(m.sheet._title.text) == "Stance · Field healer", "%s '%s'" % [pc.ai.get("card"), m.sheet._title.text])
	var melee := _button("Defensive melee")   # 0.96: a ready-made card (the method rows are gone)
	if melee != null:
		melee.emit_signal("pressed")
	await _frames(10)
	check("a method tap is a preset again", not pc.ai.has("card") and not String(m.sheet._title.text).contains("Field healer"), "'%s'" % m.sheet._title.text)
	await _shot("stance075_fight_preset")
	if wolf != null:
		Combat.leave_combat(w, wolf)
		Combat.leave_combat(w, pc)
		wolf.alive = false
	m.sheet.close()
	await _frames(20)
	# --- the Arena: your cards for the match
	ArenaView.last.stances = {}
	m.arena.open_setup()
	await _frames(6)
	m.arena.open_stance_for(pc.id)
	await _frames(8)
	var arows := _meta("card")
	check("the Arena's sheet for you lists your cards", arows.size() == 2, "%d" % arows.size())
	if arows.size() == 2:
		arows[0].emit_signal("pressed")
		await _frames(8)
		check("...and a tap fights the match by one", int(ArenaView.last.stances.get(pc.id, {}).get("card", -1)) == 0, str(ArenaView.last.stances))
		var lit := _buttons().filter(func(b): return b.find_children("*", "Label", true, false).any(func(l): return String(l.text) == "✓ chosen"))
		check("...lit alone: no intent or method lit with it", lit.size() == 1 and lit[0].has_meta("card"), str(lit.map(func(b): return b.text)))
	_fits("the Arena's sheet")
	await _shot("stance075_arena")
	m.sheet.close()
	_end()


func Commands_use(i: int) -> void:
	m._command({"type": "card_use", "slot": i})


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
