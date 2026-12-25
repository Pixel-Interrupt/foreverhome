extends SceneTree
## 0.69 on the real screen (sim/systems/defend.gd; main.gd `_open_defend_card`, `_open_defend_pick`,
## `_open_defend_refuse`): an ally refuses a band and the player, heading home, gets the call to
## arms: the card says who is attacked, by whom, how many could go, the walk and the time left;
## Send fighters opens the picker (pictures and numbers), a tap picks or drops someone, Send sets
## them out (toasted, the card down). A levy owed: Refuse the levy asks again first ("Leave it" goes
## back to the card), and refusing breaks the word. I'll come closes the card with where to be.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_defend069_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## `--shots` (under xvfb-run at 411x888): pictures for the review. Prints PASS/FAIL per step, then
## "ALL PASS" or "FAILED n".

const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Story := preload("res://sim/systems/story.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Social := preload("res://sim/systems/social.gd")
const Defend := preload("res://sim/systems/defend.gd")
const Link := preload("res://sim/systems/pacts.gd")
const Sure := preload("res://view/rows.gd")   # (the second tap: Sure.armed)
const Trip := preload("res://sim/systems/trip.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Rows := preload("res://tools/ui_rows065.gd")   # 0.82: a row's chips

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


func _button(start: String) -> Button:
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not _going(b) and String(b.text).begins_with(start) and b.is_visible_in_tree():
			return b
	return null


func _text() -> String:
	var labels: Array = m.sheet.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree())
	return " | ".join(labels.map(func(l): return String(l.text)))


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A band told of at `place`, refused by its own head (timid): the calls go out. The band's `on`.
func _refused(w, defs, place: String) -> Dictionary:
	var sts: Array = Places.stores(w, defs, Places.area(w, place))
	if not sts.is_empty():
		Inventory.add(sts[0].storage, "coin", 200)
		w.ledger_change("coin", 200)
	Prosperity._memo = {}
	Trouble.decider(w, defs, place).ai["traits"] = ["timid", "curious"]
	if not Story._fire_greedy(w, defs, place, "greedy", {"n": 3}):
		return {}
	var on: Dictionary = {}
	for o in Story.state(w, place).get("on", []):
		on = o
	on["nature"] = ["steady", "curious"]
	var s := Story.state(w, place)
	for it in s.next.duplicate():
		if String(it.do) == "petition" and int(it.p.get("on", -1)) == int(on.id):
			s.next.erase(it)
			it.p["place"] = place
			Story.answered(w, defs, it.p, "refuse")
	return on


## Villages other than home with a head, the most people first.
func _villages(w, defs) -> Array:
	var home := Places.home_id(w, w.pc_entity())
	var out := []
	for p in w.map.places:
		var pid := String(p.id)
		if pid != home and not Places.is_group_home(pid) and Trouble.decider(w, defs, pid) != null:
			out.append(pid)
	out.sort_custom(func(a, b): return Places.members(w, a).size() > Places.members(w, b).size())
	return out


func _run() -> void:
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m._close_new_world()
	var w = m.world
	var defs = m.defs
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = 1 << 40
	await _frames(2)
	var pc = w.pc_entity()
	load("res://sim/systems/trouble.gd").place_entity(w, load("res://sim/systems/places.gd").home_id(w, pc)).ai["head"] = pc.id   # 0.97: a new world's start village chooses its own head; these steps are the head's
	var home := Places.home_id(w, pc)
	var vs := _villages(w, defs)
	print("  (home %s; villages %s)" % [home, vs])
	check("the player heads home", Trouble.decider(w, defs, home) == pc)
	check("two villages with heads", vs.size() >= 2, str(vs))
	if failed > 0:
		_finish()
		return
	var ally: String = vs[0]
	var lord: String = vs[1]
	var third: String = vs[2] if vs.size() > 2 else vs[0]
	# --- an ally's call: the card ----------------------------------------------------------------
	Link.make(w, defs, "alliance", home, ally, 0, false, "check")
	var on := _refused(w, defs, ally)
	check("a band refused at the ally's", not on.is_empty() and String(on.get("stage", "")) == "raid")
	var pet: Dictionary = pc.ai.get("petition", {})
	check("the call comes to the player", String(pet.get("kind", "")) == "defend", str(pet))
	m._open_petition()
	await _frames(4)
	var title := String(m.sheet._title.text)
	check("the card: a call to arms", title.begins_with("A call to arms") and title.contains(Places.label(w, ally)), title)
	var t := _text()
	# 0.82 (the designer: "Use icons + numbers, not sentences"): how many come and the walk there are
	# chips on the Attacked row (people, an hourglass "6h"), no longer "3 of them; 6h's walk" in words
	var cta: Dictionary = Defend.by_id(w, int(pet.get("call", -1)))
	var hit: Button = null   # (the Attacked row: "<village> · the <name> band")
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not _going(b) and String(b.text).contains("band") and b.is_visible_in_tree():
			hit = b
			break
	var chips := Rows.chips(hit)
	check("who, by whom, how many, the walk", hit != null and String(hit.text).contains("band") and t.contains("could go") and t.contains("Your ally")
			and chips.any(func(c): return c[0] == "people" and c[1] == str(int(cta.get("n", -1))))
			and chips.any(func(c): return c[0] == "time" and String(c[1]).ends_with("h")), "%s %s | %s" % [hit.text if hit != null else "no row", chips, t])
	check("its answers", _button("Send fighters") != null and _button("I'll come") != null and _button("Stay out of it") != null)
	if failed > 0:
		_finish()
		return
	await _shot("card")
	# --- the picker -------------------------------------------------------------------------------
	var c: Dictionary = Defend.by_id(w, int(pet.get("call", -1)))
	var can: Array = Defend.sendable(w, defs, home)
	check("someone at home could go", not can.is_empty(), str(can.size()))
	_button("Send fighters").pressed.emit()
	await _frames(4)
	check("the picker", String(m.sheet._title.text).begins_with("Send fighters"), String(m.sheet._title.text))
	var picked0: int = m._defend_picks.size()
	var first = can[0]
	var row := _button("✓ " + first.name) if first.id in m._defend_picks else _button(first.name)
	check("a row a fighter", row != null, _text())
	if row != null:
		row.pressed.emit()
		await _frames(4)
	check("a tap picks or drops them", m._defend_picks.size() != picked0, str(m._defend_picks))
	if m._defend_picks.is_empty():
		_button(first.name).pressed.emit()
		await _frames(4)
	await _shot("picker")
	var send := _button("Send ")
	check("Send N", send != null and not send.disabled, _text())
	if send != null:
		send.pressed.emit()
		await _frames(2)
		check("Send N asks again first (Tap again)", String(c.ans) == "" and Sure.armed(send), str(c))
		send.pressed.emit()
		await _frames(6)
	check("sent: the card is down, they're out", not pc.ai.has("petition") and String(c.ans) == "send" and Trip.is_trip(w.entities.get(int(c.tg))), str(c))
	check("said on the screen", m.hud._toast.text.contains("set out"), m.hud._toast.text)
	await _shot("sent")
	m.sheet.close()
	await _frames(2)
	# --- a levy owed: refusing asks twice --------------------------------------------------------
	Link.make(w, defs, "protection", lord, home, 10, false, "check")
	var on2 := _refused(w, defs, lord)
	pet = pc.ai.get("petition", {})
	var c2: Dictionary = Defend.by_id(w, int(pet.get("call", -1)))
	check("the levy's call", String(c2.get("k", "")) == "levy", str(c2))
	m._open_petition()
	await _frames(4)
	check("the levy's card", _button("Refuse the levy") != null and _text().contains("levy"), _text())
	_button("Refuse the levy").pressed.emit()
	await _frames(4)
	check("asked again first", String(m.sheet._title.text) == "Refuse the levy?" and _text().contains("broken"), String(m.sheet._title.text) + " " + _text())
	await _shot("refuse_levy")
	var leave := _button("Leave it")
	check("Leave it first", leave != null)
	if leave != null:
		leave.pressed.emit()
		await _frames(4)
	check("back to the card, nothing broken", String(m.sheet._title.text).begins_with("A call to arms") and String(c2.ans) == "", String(m.sheet._title.text))
	_button("Refuse the levy").pressed.emit()
	await _frames(4)
	var yes := _button("Refuse")
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not _going(b) and String(b.text) == "Refuse" and b.is_visible_in_tree():
			yes = b
	if yes != null:
		yes.pressed.emit()
		await _frames(2)
		check("Refuse asks again too (Tap again)", String(c2.ans) == "" and Sure.armed(yes), str(c2))
		yes.pressed.emit()
		await _frames(4)
	var pact: Dictionary = Link.between(w, lord, home)
	check("refused: the word broken", String(c2.res) == "broken" and int(pact.get("broken", 0)) == 1, str(c2) + " " + str(pact))
	check("said: word broken", m.hud._toast.text.contains("word broken"), m.hud._toast.text)
	m.sheet.close()
	await _frames(2)
	# --- I'll come ----------------------------------------------------------------------------------
	if third != ally:
		Link.make(w, defs, "alliance", home, third, 0, false, "check")
	if true:
		var on3 := _refused(w, defs, third)
		pet = pc.ai.get("petition", {})
		var c3: Dictionary = Defend.by_id(w, int(pet.get("call", -1)))
		if not c3.is_empty():
			m._open_petition()
			await _frames(4)
			var come := _button("I'll come")
			come.pressed.emit()
			await _frames(2)
			check("I'll come asks again first (Tap again)", int(c3.get("pc", 0)) == 0 and Sure.armed(come), str(c3))
			come.pressed.emit()
			await _frames(4)
			check("I'll come: the card down, where to be", not m.sheet.visible and int(c3.pc) == 1 and m.hud._toast.text.contains("get to"), m.hud._toast.text)
			await _shot("ill_come")
		else:
			check("the hermitage's call", false, str(pet))
	_finish()
