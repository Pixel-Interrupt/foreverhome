extends SceneTree
## 1.2 bands on the real screen (411 x 888; asks band_disband_told, travel_pack):
##  1. a band with the player in it, its hunt done, asks: the petition sheet is titled "Your band",
##     says what it got, and offers Home together, Stay on, and Go on;
##  2. asked while the player sleeps it does not open; it opens once they are awake;
##  3. Home together (two taps, as every petition) ends the trip and closes the sheet;
##  4. a sumpter pack's card says it is worn on the back, and its icon is its own.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_bands120_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Rows := preload("res://view/rows.gd")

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
	if n > 90000:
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


func _texts(node: Node) -> String:
	var bits := PackedStringArray()
	for c in node.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	return " | ".join(bits)


func _button(words: String) -> Button:
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and (b.text.begins_with(words) or _texts(b).begins_with(words)):
			return b
	return null


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(240)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	# a hunt with two of the household, out and done
	var two := []
	for nm in ["Hob", "Iska"]:
		var e = Chronicle._new_adult(w, defs, nm, w.time - 28 * Clock.year_seconds(defs.config.calendar), Places.home_id(w, pc))
		e.ai["traits"] = ["bold", "curious"]
		e.skills["hunting"] = 6.0
		Social.shift(w, e.id, w.pc, 60.0 - Social.opinion(w, e.id, w.pc))
		e.ai["offered_at"] = 1 << 40
		var spot: Vector2i = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		e.pos = spot
		two.append(e)
	Tiers.update(w, defs)
	var woods: Array = load("res://sim/systems/trip.gd").targets(w, defs, pc, "hunt")   # (the woods nearby, or the deep woods where none are: 1.7)
	var why: String = Commands.apply(w, defs, {"type": "trip_set", "k": "hunt", "to": String(woods[0].to) if not woods.is_empty() else "woods"})
	for e in two:
		e.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
		Commands.apply(w, defs, {"type": "ask_join", "of": e.id})
	if why == "":
		why = Commands.apply(w, defs, {"type": "set_out"})
	var g = Trip.band_of(w, pc)
	check("0: the hunt sets out", why == "" and g != null, why)
	if g == null:
		_end()
		return
	var tr: Dictionary = Trip.state(g)
	tr["stage"] = "there"
	tr["at"] = w.time - (Trip.stay_hours("hunt") + 1) * Clock.HOUR
	# --- 2. asleep: nothing opens ---
	m._sleeping = true
	Sally.check(w, defs, pc)
	check("1: the band waits and asks", g.alive and String(Petitions.pending(w).get("kind", "")) == "trip_end", str(Petitions.pending(w)))
	m._open_petition()
	await _frames(6)
	check("2: asleep, the question doesn't open", not m.sheet.visible, "")
	m._sleeping = false
	m._open_petition()
	await _frames(8)
	# --- 1. the sheet ---
	var t := _texts(m.sheet)
	print("  %s" % t)
	check("1: the sheet is up", m.sheet.visible, "")
	check("1: titled Your band", t.contains("Your band · "), t)
	check("1: says the band is done", t.contains("The band is done at"), t)
	for o in Petitions.options(w, defs, Petitions.pending(w)):   # (Go on only where there is other ground: shown greyed or not, as any answer that can't be)
		check("1: offers %s" % o.label, not bool(o.can) or _button(String(o.label)) != null, t)
	for words in ["Home together", "Stay on"]:
		check("1: offers %s" % words, _button(words) != null, t)
	await _shot("bands120_petition")
	# --- 3. Home together ---
	var home := _button("Home together")
	if home != null:
		for i in 600:   # (a centred card holds taps a moment after it opens, so a stray tap doesn't answer it)
			if not home.is_blocking_signals():
				break
			await process_frame
		home.pressed.emit()
		await _frames(2)
		if not Rows.armed(home):   # (a slow frame on a loaded machine outlasted the second tap's window: arm it again)
			home.pressed.emit()
		home.pressed.emit()
		await _frames(8)
	check("3: home together ends the trip", not g.alive and Trip.band_of(w, pc) == null, str(Trip.state(g)))
	check("3: the sheet closes", not m.sheet.visible, "")
	check("3: nothing left to answer", Petitions.pending(w).is_empty(), str(Petitions.pending(w)))
	# --- 4. the pack's card ---
	Inventory.add(pc.inventory, "sumpter_pack", 1)
	w.ledger_change("sumpter_pack", 1)
	var words: String = m._item_words("sumpter_pack")
	print("  %s" % words)
	check("4: the card says it goes on your back", words.contains("On your back"), words)
	var icon = load("res://art/icons/FH_sumpter_pack.png")
	check("4: its own icon", icon != null and icon.get_width() > 0, "")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
