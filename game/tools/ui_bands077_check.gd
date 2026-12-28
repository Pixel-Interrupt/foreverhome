extends SceneTree
## 0.77, bands grow teeth, on the real screen (411 x 888): a band of the map's tribute petition (its
## name, numbers and history with home), Realm's row per band, and a band's sheet.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_bands077_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Bands := preload("res://sim/systems/bands.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Story := preload("res://sim/systems/story.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Duel := preload("res://tools/duel_lib.gd")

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


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


## Nothing of the sheet's ends past the screen's right edge.
func _fits() -> String:
	var wide: float = root.get_visible_rect().size.x
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Control and nd.is_visible_in_tree() and (nd is Label or nd is Button):
			var r: Rect2 = nd.get_global_rect()
			if r.end.x > wide + 1.0:
				return "%s ends at %.0f" % [nd.name, r.end.x]
		for c in nd.get_children():
			stack.append(c)
	return ""


func _band(w, defs, from: String, k: int):
	var at: Vector2i = Places.area(w, from).get_center()
	var party := []
	for i in k:
		var e = Duel.person(w, defs, ["Hrolf", "Sigrun", "Ulfar", "Brand", "Eydis", "Torvi"][i % 6], at, ["club"] if i % 2 == 0 else [], "aggressive", "melee", {"strength": 13})
		e.ai["wandering"] = {"since": w.time, "from": from}
		party.append(e)
	if not Groups.found_band(w, defs, party):
		return null
	return Groups.group_of(w, party[0])


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	load("res://sim/systems/trouble.gd").place_entity(w, load("res://sim/systems/places.gd").home_id(w, pc)).ai["head"] = pc.id   # 0.97: a new world's start village chooses its own head; these steps are the head's
	var home := Places.home_id(w, pc)
	# two bands: one with a history at home, one far off
	var a = _band(w, defs, home, 5)
	var b = _band(w, defs, "eastmere", 4)
	check("two_bands_camp", a != null and b != null)
	if a == null or b == null:
		_end()
		return
	Bands.note(w, defs, a, home, "raid")
	Bands.note(w, defs, a, home, "won")
	Bands.note(w, defs, a, home, "refused", true)
	var other := ""
	for p in w.map.places:
		if String(p.id) != home and other == "":
			other = String(p.id)
	Bands.note(w, defs, a, other, "paid")
	Groups.leader(w, a).ai["renown"] = 12
	# the band's demand at home, as the player gets it
	var st = Places.stores(w, defs, Places.area(w, home))[0]
	Inventory.add(st.storage, "coin", 200)
	w.ledger_change("coin", 200)
	Prosperity._memo = {}
	Bands.demand(w, defs, a, home)
	var it := {}
	for x in Story.state(w, home).next:
		if String(x.do) == "band":
			it = x
	check("the_band_is_on_its_way", not it.is_empty())
	if not it.is_empty():
		Story.state(w, home).next.erase(it)
		Story._run_due(w, defs, home, it)
	var pet := {}
	for x in Story.state(w, home).next:
		if String(x.do) == "petition" and x.p.has("rb"):
			pet = x
	check("its_demand_comes", not pet.is_empty())
	if not pet.is_empty():
		Story.state(w, home).next.erase(pet)
		w.time = int(pet.at)
		Story._present(w, defs, home, pet.p.duplicate(true))
	m._refresh_hud()
	await _frames(10)
	m._open_petition()
	await _frames(10)
	var t := _sheet_text()
	check("the_petition_names_the_band", t.contains(String(a.name)), t.left(300))
	check("the_petition_says_what_they_did_here", t.contains("raided you once") and t.contains("refused once"), t.left(400))
	check("the_petition_fits", _fits() == "", _fits())
	await _shot("band_petition")
	m.sheet.close()
	await _frames(5)
	m._open_realm("elsewhere")   # (1.3 realm_tabs: the bands are elsewhere)
	await _frames(10)
	t = _sheet_text()
	check("realm_has_a_row_per_band", t.to_lower().contains("bands") and t.to_lower().contains(String(a.name).to_lower()) and t.to_lower().contains(String(b.name).to_lower()), t.left(400))
	# 0.82 (the designer: "Text and info go INSIDE the button"): the dealings with home are the row's
	# second line, after where its camp is ("North of home · has raided you once ...")
	check("realm_row_says_the_history_with_home", t.contains("· has raided you once"), t.left(600))
	check("the_realm_fits", _fits() == "", _fits())
	await _shot("realm_bands")
	m._open_roving(a.id)
	await _frames(10)
	t = _sheet_text()
	check("the_band_sheet_names_its_leader", t.contains("Led by " + Groups.leader(w, a).name) and t.contains("well known"), t.left(400))
	check("the_band_sheet_says_what_you_did", t.contains("You have refused them once"), t.left(600))
	check("the_band_sheet_lists_its_dealings", t.contains(Places.label(w, other)) and t.contains("Been paid once"), t.left(800))
	check("the_band_sheet_fits", _fits() == "", _fits())
	await _shot("band_sheet")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
