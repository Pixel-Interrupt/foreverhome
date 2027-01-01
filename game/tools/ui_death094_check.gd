extends SceneTree
## 0.94 (the death flow and starting again) on the real screen:
##  1. the character dies: after a moment the life pages are up (modal, the whole screen), the death
##     first, the closing card "The village will outlive you." last; a reload before they are done
##     brings them back;
##  2. tapped through: the dead are marked looked back on, saved, and the title is up; a reload then
##     goes to the death panel and, once the title is gone, Begin again;
##  3. Begin again: Make a new character first (an icon), the lives to take up (heirs) after it; Menu
##     leaves it with the death panel behind; Back from the creation's first page comes back to it;
##  4. Make a new character (2026-12-19: "When I created Yara I picked name, appearance, race etc"):
##     1.2.1: where first, on the world grid (no seed; the lands not yet made washed pale), the land
##     they're on and one of its villages; then the first character's pages: a name of a naming
##     culture, another each Suggest another, then typed; another people; a shirt and a haircut; an
##     aim; Ready (with where they begin), Begin: the newcomer is the player there, named, of the
##     people, dressed, and living for what was chosen; Menu → New character opens Begin again for a
##     living character (Not now);
##  5. a second death, through the pages and the title again, to a land not yet made picked on the
##     grid and a village of it: the crossing screen; the village made out to be gone, the new land's
##     villages on the 0.94 picker (nothing saved yet; Back reads the land back and brings the pages
##     back as left); Begin again, and the newcomer as made is the player on that land, at home in the
##     village picked on the pages, saved there.
##  6. (2026-12-19) a failed experiment's attribute point, owed back, comes back at the day's turn
##     after the season: the toast says so, and Help says it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_death094_check.gd -- --world-dir /abs/dir --no-new-world --made-map

const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Tongues := preload("res://sim/systems/tongues.gd")
const Store := preload("res://sim/save/store.gd")
const LifePages := preload("res://view/life_pages.gd")
const Succession := preload("res://sim/systems/succession.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	Atlas.build_days = 3   # (a land's first month is a minute or more on the dev PC)
	Atlas.catch_up_most = 5
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 120000:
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


func _button(words: String) -> Button:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if not nd.is_queued_for_deletion() and nd.is_visible_in_tree() and String(nd.text).begins_with(words):
			return nd
	return null


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet._rows.find_children("*", "Label", true, false):
		bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		bits.append("[%s]%s" % [b.text, "" if b.is_visible_in_tree() else " (hidden)"])
	return " | ".join(bits)


func _all_names() -> Dictionary:
	var out := {}
	for t in Tongues.ids(m.defs):
		for nm in Tongues.names(m.defs, t):
			out[String(nm)] = true
	return out


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(60)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	check("0: a world of many lands", Atlas.on(m.world), "")
	await _death_and_pages("1")
	await _begin_again_sheet()
	await _arrive_here()
	await _alive_menu()
	await _death_and_pages("5")
	await _new_land()
	await _point_back()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The character dies; the pages; a reload while they are up; tapped through to the title; a reload
## at the title; the title gone: Begin again.
func _death_and_pages(tag: String) -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.action = null
	Needs.die(w, m.defs, pc, "wounds")
	m._show_death()
	await _frames(10)
	var lp = m._life_pages
	check(tag + ": the life pages are up", is_instance_valid(lp), "")
	if not is_instance_valid(lp):
		return
	check(tag + ": they take the whole screen's taps", lp.mouse_filter == Control.MOUSE_FILTER_STOP and lp.get_global_rect().size.x >= m.get_viewport().get_visible_rect().size.x - 1.0, "")
	check(tag + ": the death first", String(lp.pages[0][1]).begins_with("%s has died." % pc.name), str(lp.pages[0]))
	check(tag + ": the closing card last", String(lp.pages[-1][1]).begins_with(LifePages.CLOSING), str(lp.pages[-1]))
	check(tag + ": a few pages of their life between", lp.pages.size() >= 3, "%d pages" % lp.pages.size())
	check(tag + ": the death panel isn't up over them", not m.hud._death.visible, "")
	if tag == "1":
		# a reload before they are done: the pages again (once)
		m.dirty = true
		m._save_now()
		m.store.flush()
		var r: Dictionary = Store.new(m.store.dir).load_world(m.defs)
		check(tag + ": saved dead, not yet looked back on", r.world != null and not r.world.pc_entity().alive and not r.world.pc_entity().ai.has("mourned"), "")
		lp.get_parent().queue_free()
		m._life_pages = null
		m._replace_world(r.world)
		await _frames(10)
		lp = m._life_pages
		check(tag + ": reloaded mid-way, the pages are up again", is_instance_valid(lp) and lp.page == 0, "")
		if not is_instance_valid(lp):
			return
	var card: Control = lp._card
	await _frames(90)
	var vr: Rect2 = m.get_viewport().get_visible_rect()
	check(tag + ": the card is on the screen", vr.encloses(card.get_global_rect()), "%s in %s" % [card.get_global_rect(), vr])
	var pages: int = lp.pages.size()
	for i in pages:
		lp.next()
		await _frames(2)
	await _frames(40)
	pc = m.world.pc_entity()
	check(tag + ": looked back on: marked", pc.ai.has("mourned"), "")
	check(tag + ": the title is up", is_instance_valid(m.title), "")
	m.store.flush()
	var r2: Dictionary = Store.new(m.store.dir).load_world(m.defs)
	check(tag + ": saved as looked back on", r2.world != null and r2.world.pc_entity().ai.has("mourned"), "")
	if tag == "1" and r2.world != null:
		m._replace_world(r2.world)   # a reload at the title: no pages, the death panel, Begin again after the title
		await _frames(10)
		check(tag + ": reloaded at the title, no pages again", not is_instance_valid(m._life_pages), "")
		check(tag + ": Begin again waits for the title", m._begin_due and not m.sheet.visible, "")
	if is_instance_valid(m.title):
		m.title.dismiss()
	await _frames(40)
	check(tag + ": past the title, Begin again", m.sheet.visible and m.sheet._name == m.BEGIN_TITLE, _sheet_text())


## The creation pages (the new-world screen in character mode) as a player would go through them:
## the name suggested and suggested again, then typed; another people; another shirt and hair; an
## aim; Ready. Returns what was chosen.
## 1.2.1 (new_land_world_grid): the pages begin with where: land `cell` on the world grid ("" the
## live one), then the village `place` ("" the first listed), then who they are and the rest.
func _create(tag: String, nm: String, cell := "", place := "", want_hook := Callable()) -> Dictionary:
	var made := {}
	var b := _button("Make a new character")
	check(tag + ": Make a new character, first, with an icon", b != null and b.icon != null and _first_action() == b, _sheet_text())
	if b == null:
		return made
	b.pressed.emit()
	await _frames(12)
	var c = m._creating
	check(tag + ": the creation pages are up, where first", is_instance_valid(c) and c.character and c.pages == c.WHERE_PAGES and c.pages[c.page] == "where", "")
	if not is_instance_valid(c):
		return made
	check(tag + ": no seed to set, the world grid there", not c.fields.has("seed") and c.world_pick != null and c.world_pick.mark_made and c.world_pick.show_all, "")
	check(tag + ": the land they're on picked first", String(c.choice.cell) == String(m.world.cell), String(c.choice.cell))
	check(tag + ": only the lands not yet made washed", c.world_pick.washed.all(func(k): return not Atlas.built(m.world.atlas, k)) and not c.world_pick.washed.has(String(m.world.cell)), str(c.world_pick.washed))
	if cell != "":
		c.pick_where(cell)
		await _frames(3)
		check(tag + ": %s picked on the grid" % cell, String(c.choice.cell) == cell and c.pages[c.page] == "where", String(c.choice.cell))
	var starts: Array = c.where_starts()
	check(tag + ": where they start: the land's villages", not starts.is_empty() and starts.all(func(st): return c._cards.has("start:" + String(st.id))), str(starts.map(func(st): return st.id)))
	var at := place if place != "" else (String(starts[0].id) if not starts.is_empty() else "")
	check(tag + ": a village tapped", c.tap("start:" + at) and String(c.choice.start_place) == at, at)
	c.next()
	await _frames(4)
	check(tag + ": then who they are", c.pages[c.page] == "you", c.pages[c.page])
	var names := _all_names()
	var seen := {String(c.choice.name): true}
	check(tag + ": a name suggested from a naming culture", names.has(String(c.choice.name)), String(c.choice.name))
	for i in 3:
		c.tap("do:suggest_name")
		await _frames(2)
		seen[String(c.choice.name)] = true
	check(tag + ": Suggest another, another name each tap", seen.size() == 4 and seen.keys().all(func(k): return names.has(k)), str(seen.keys()))
	c.fields.name.text = nm
	c.fields.name.text_changed.emit(nm)
	var other := ""
	for pid in m.defs.ids("peoples"):
		if String(pid) != String(c.choice.people) and other == "":
			other = String(pid)
	check(tag + ": another people to choose", other != "" and c.tap("people:" + other), "")
	c.next()
	await _frames(4)
	check(tag + ": how they look", c.pages[c.page] == "look", c.pages[c.page])
	var tunic := ""
	for key in c._choices:
		if String(key).begins_with("tunic:") and String(key).substr(6) != String(c.choice.tunic) and tunic == "":
			tunic = String(key).substr(6)
	c.tap("tunic:" + tunic)
	var cut := ""
	for key in c._choices:
		if String(key).begins_with("cut:") and String(key).substr(4) != String(c.choice.cut) and cut == "":
			cut = String(key).substr(4)
	c.tap("cut:" + cut)
	c.next()
	await _frames(4)
	check(tag + ": what they're like", c.pages[c.page] == "nature" and c.tap("trait:steady"), c.pages[c.page])   # 1.6 (pick_your_traits)
	c.next()
	await _frames(4)
	check(tag + ": what they live for", c.pages[c.page] == "aim", c.pages[c.page])
	var aim := ""
	for gid in m.defs.ids("goals"):
		if String(m.defs.get_def("goals", gid).kind) != "skill_level" and aim == "" and c.Aims.tier(m.defs, String(gid)) <= 1:   # (0.99: only a path's first step is offered)
			aim = String(gid)
	c.tap("aim:" + aim)
	await _frames(2)
	c.next()
	await _frames(4)
	# 0.96: a god (or none) is a step of creation now (tools/ui_char096_check.gd holds the page itself)
	check(tag + ": their god", c.pages[c.page] == "god", c.pages[c.page])
	c.tap("god:mender")
	await _frames(2)
	c.next()
	await _frames(4)
	check(tag + ": ready, with where they begin, and Begin", c.pages[c.page] == "ready" and c._cards.has("goto:where") and String(c._next.text) == "Begin", c._next.text)
	made = {"name": nm, "people": other, "tunic": tunic, "cut": cut, "aim": aim, "cell": String(c.choice.cell), "place": at}
	c.next()
	if want_hook.is_valid():
		want_hook.call()
	await _frames(10)
	check(tag + ": the pages gone", not is_instance_valid(m._creating), "")
	return made


func _first_action() -> Button:
	for nd in m.sheet._rows.find_children("*", "Button", true, false):
		if nd.is_visible_in_tree():
			return nd
	return null


## The newcomer is the player, as made.
func _as_made(tag: String, made: Dictionary) -> void:
	var pc = m.world.pc_entity()
	check(tag + ": the newcomer is the player, named", pc.name == made.get("name", "") and pc.alive, pc.name)
	check(tag + ": of the people chosen", String(pc.people) == made.get("people", ""), String(pc.people))
	var look: Dictionary = pc.ai.get("look", {})
	check(tag + ": dressed and their hair cut as chosen", String(look.get("tunic", "")) == String(made.get("tunic", "")).trim_prefix("#").to_lower() and String(look.get("hair", "")).begins_with(String(made.get("cut", "")) + ":"), str(look))
	check(tag + ": living for what was chosen", String(pc.ai.get("aim", {}).get("id", "")) == made.get("aim", ""), str(pc.ai.get("aim")))


func _begin_again_sheet() -> void:
	check("3: Make a new character comes first", _first_action() != null and String(_first_action().text).begins_with("Make a new character"), _sheet_text())
	var heirs: Array = Succession.heirs(m.world, m.defs)
	if not heirs.is_empty():
		check("3: then the lives to take up", _button(String(heirs[0].name)) != null, _sheet_text())
	m.sheet.dismiss()   # Menu
	await _frames(6)
	check("3: Menu: the menu, the death panel behind", m.menu.visible and m.hud._death.visible and not m.sheet.visible, "")
	m.menu.hide()
	m.hud.new_character_pressed.emit()   # the death panel's Begin again
	await _frames(6)
	check("3: the panel's Begin again opens it again", m.sheet._name == m.BEGIN_TITLE, _sheet_text())
	_button("Make a new character").pressed.emit()
	await _frames(10)
	var c = m._creating
	if is_instance_valid(c):
		c.back()   # Back from the first page: Begin again
		await _frames(10)
	check("3: Back from the creation's first page, Begin again", not is_instance_valid(m._creating) and m.sheet._name == m.BEGIN_TITLE, _sheet_text())


func _arrive_here() -> void:
	var made := await _create("4", "Ysella")   # (0.99: not a name anyone on the maps has: the page refuses one that lives here)
	if made.is_empty():
		return
	var place := String(made.place)
	var label := Places.label(m.world, place)
	check("4: someone new", m.world.pc_entity().name == "Ysella", m.world.pc_entity().name)
	_as_made("4", made)
	check("4: at home in %s, as picked on the page" % label, Places.home_id(m.world, m.world.pc_entity()) == place, Places.home_id(m.world, m.world.pc_entity()))
	check("4: the death panel gone", not m.hud._death.visible, "")
	check("4: \"Dream first?\" offered the newcomer", m.sheet.visible and m.sheet._name == "Dream first?", m.sheet._name)
	m.sheet.close()
	await _frames(4)


func _alive_menu() -> void:
	m.menu.new_character_pressed.emit()
	await _frames(6)
	check("4: Menu → New character: Begin again for the living", m.sheet._name == m.BEGIN_TITLE and _button("Not now") != null and _button("Make a new character") != null, _sheet_text())
	m.sheet.dismiss()
	await _frames(4)
	check("4: Not now leaves things be", not m.sheet.visible and m.world.pc_entity().name == "Ysella", "")


func _new_land() -> void:
	# 1.2.1 (new_land_world_grid): the land and the village picked on the pages' first; the first time
	# the village is made out to be gone (the 0.94 picker then, and its Back), the second it stands
	var k := ""
	for kk in m.NewLand.lands(m.world):
		if k == "" and not Atlas.built(m.world.atlas, String(kk)):
			k = String(kk)
	var land := Atlas.map_name(m.world.atlas, k)
	var wanted := ""
	for v in m.world.atlas.maps[k].get("villages", []):
		if wanted == "" and int(v.get("gone", 0)) == 0:
			wanted = String(v.name)
	var from := String(m.world.cell)
	var made := await _create("5", "Corran", k, "name:" + wanted, func(): m._land_want = "no such village")
	if made.is_empty():
		return
	check("5: the crossing screen", m.crossing_screen.visible and m._cross.has("new"), "")
	if not await _to_the_pick():
		return
	# 0.94 (the designer, 2026-12-19): the same village picker, of the new land's villages, when the one picked isn't there
	var nw = m._cross.pick.world
	var cards: Array = m.StartCards.cards(nw, m.defs)
	check("5: the new land's villages to pick from", m.sheet._name == "Where in %s" % land and cards.size() >= 2
		and cards.all(func(c): return _button(String(c.name)) != null), _sheet_text())
	check("5: over the crossing picture", m.crossing_screen.visible and not m.map_view.visible, "")
	check("5: nobody settled yet", Places.home_id(nw, nw.pc_entity()) == "" and not nw.events.any(func(ev): return ev.kind == "arrived"), "")
	var saved: Dictionary = m.store.load_world(m.defs)
	check("5: nothing saved while picking (closed now, the game comes back as before)", saved.world != null and String(saved.world.cell) == from
		and not saved.world.pc_entity().alive, str(saved.world.cell) if saved.world != null else "")
	m.sheet.dismiss()   # Back
	await _frames(12)
	var c = m._creating
	check("5: Back: the pages again, as they were left, the land as it was", is_instance_valid(c) and c.pages[c.page] == "where" and String(c.choice.cell) == k
		and String(c.choice.name) == "Corran" and String(c.choice.start_place) == "name:" + wanted and m._cross.is_empty() and String(m.world.cell) == from
		and not m.world.pc_entity().alive and not m.crossing_screen.visible, "%s %s" % [m.world.cell, c.choice if is_instance_valid(c) else {}])
	if not is_instance_valid(c):
		return
	for i in c.pages.size() - 1:
		c.next()
		await _frames(3)
	c.next()   # Begin
	await _frames(4)
	for i in 60000:
		if m._cross.is_empty():
			break
		await process_frame
	await _frames(10)
	var pc = m.world.pc_entity()
	check("5: on %s" % land, String(m.world.cell) == k and m._cross.is_empty(), String(m.world.cell))
	_as_made("5", made)
	var home := Places.home_id(m.world, pc)
	check("5: at home in %s, picked on the pages" % wanted, home != "" and m.Villages.name_of(m.world, home) == wanted and Atlas.home_key(m.world) == k, home)
	check("5: the crossing screen gone, the map back", not m.crossing_screen.visible and m.map_view.visible, "")
	saved = m.store.load_world(m.defs)
	check("5: saved there", saved.world != null and String(saved.world.cell) == k and saved.world.pc == pc.id, "")
	check("5: \"Dream first?\" offered", m.sheet.visible and m.sheet._name == "Dream first?", m.sheet._name)
	m.sheet.close()
	await _frames(4)


## The new land made on the worker, then its village picker up (false, checked, if it failed).
func _to_the_pick() -> bool:
	for i in 60000:
		if m._cross.is_empty() or m._cross.has("pick"):
			break
		await process_frame
	await _frames(6)
	check("5: the land made, its villages up", m._cross.has("pick"), _sheet_text())
	return m._cross.has("pick")


## 6. A failed experiment's point back after the season (Magic.wear_off from Hardening.day).
func _point_back() -> void:
	var p = m.world.pc_entity()
	var s0 := int(p.attributes.get("strength", 10))
	p.attributes["strength"] = s0 - 1
	p.ai["spent"] = {"strength": 1}
	p.ai["spent_back"] = [{"s": "knit", "a": "strength", "by": 1, "until": m.world.time}]
	m.hud.toast("")
	load("res://sim/systems/hardening.gd").day(m.world, m.defs)
	m._announce_events()
	await _frames(4)
	var up: Array = m.hud.toasts_up()
	check("6: the point back, toasted", int(p.attributes.strength) == s0 and up.any(func(x): return String(x).contains("1 Strength back")), str(up))
	var help: String = load("res://view/help.gd").text("magic", m.defs)
	check("6: Help: a failed attempt's point comes back", help.contains("an attribute point it took comes back"), "")
