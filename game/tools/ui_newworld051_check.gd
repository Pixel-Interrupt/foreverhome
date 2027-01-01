extends SceneTree
## 0.51 on the real screen, headless: with no world saved the new-world flow opens over the
## game (nothing saved meanwhile); choosing the seed, the village, where to start, a name, a
## people, a look and an aim, then Begin, founds that world, saves it and plays it. A wipe goes
## through the flow too: cancelled, a world as it comes is founded and saved; begun with what
## it suggests, that world. `--expect-world` (a second run on the same folder): a world is
## saved, so the flow never opens.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_newworld051_check.gd -- --world-dir /abs/dir --new-world [--expect-world]
## (--new-world asks the game for the flow: headless runs found as before without it.)
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Store := preload("res://sim/save/store.gd")
const TileArt := preload("res://view/tile_art.gd")
const Peoples := preload("res://sim/systems/peoples.gd")

var m
var n := 0
var failed := 0
var dir := ""
var expect_world := false
var _shot := PackedByteArray()
var _old_world = null
var _sweep_was := Vector2.ZERO
var _waits := 0   # 0.51.1: frames spent waiting on a world being founded (on a worker thread)
var _pick := ""        # 0.56: a village of the seed's own map, chosen as the start
var _pick_label := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	dir = args[args.find("--world-dir") + 1] if args.find("--world-dir") >= 0 else ""
	expect_world = "--expect-world" in args
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _saved():
	return Store.new(dir).load_world(m.defs).world


func _text(nd: Node) -> String:
	var out := PackedStringArray()
	var stack: Array = [nd]
	while not stack.is_empty():
		var x = stack.pop_back()
		if x is Label or x is Button or x is RichTextLabel or x is LineEdit:
			out.append(x.text)
		for c in x.get_children():
			stack.append(c)
	return " ".join(out)


func _type(key: String, text: String) -> void:
	var f: LineEdit = m.new_world.fields[key]
	f.text = text
	f.text_changed.emit(text)


func _img(tex: Texture2D) -> PackedByteArray:
	return tex.get_image().get_data() if tex != null else PackedByteArray()


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null:
		return false
	var nw = m.new_world
	if expect_world:
		if n == 8:
			check("a saved world opens with no flow", nw == null and not m._saves_held and not m._new_world_due, "flow %s held %s" % [nw, m._saves_held])
			check("it is the world that was begun", m.world.world_seed == 4242 and m.world.pc_entity().name == "Ysoldwyn", "%d %s" % [m.world.world_seed, m.world.pc_entity().name])
			check("the player is drawn in their look", _img(m.map_view._pc.texture) == _img(TileArt.player(m.defs.get_def("peoples", "elf"), m.world.pc_entity().ai.look)), "sprite differs")
			_finish()
		return false
	# 0.51.1: Begin founds the world on a worker thread: frames 14 and 26 wait for it (bounded).
	if (n == 14 or n == 26) and nw != null and nw.founding:
		_waits += 1
		if _waits % 2 == 0:
			check("the founding bar moves while it works", nw._sweep != null and nw._sweep.position != _sweep_was, str(nw._sweep.position if nw._sweep != null else null))
		_sweep_was = nw._sweep.position if nw._sweep != null else Vector2.ZERO
		if _waits < 3600:
			n -= 1
			return false
	match n:
		4:
			check("no world saved: the flow opens over the game", nw != null and nw.visible and nw.page == 0, "flow %s" % nw)
			if nw == null:
				_finish()
				return false
			check("nothing is saved while it's open", m._saves_held and _saved() == null, "held %s" % m._saves_held)
			m._command({"type": "advance", "seconds": 60})
			check("not even after a command", _saved() == null, "a world was saved")
			var t := _text(nw)
			check("page one: the seed, the name, where to start", "SEED" in t.to_upper() and "VILLAGE" in t.to_upper() and "WHERE YOU START" in t, t.substr(0, 300))
			var seed0: String = nw.fields.seed.text
			check("a seed is shown", seed0.is_valid_int(), seed0)
			nw.tap("do:new_seed")
			check("New seed gives another", nw.fields.seed.text != seed0 and int(nw.choice.seed) == int(nw.fields.seed.text), "%s -> %s" % [seed0, nw.fields.seed.text])
			_type("seed", "4242")
			check("a typed seed is the seed", int(nw.choice.seed) == 4242, str(nw.choice.seed))
			check("a typed seed starts on its own land, not the last seed's", String(nw.choice.cell) == nw.default_cell(4242), "%s, not %s" % [nw.choice.cell, nw.default_cell(4242)])
			# 0.56: the seed's map is made on a worker thread once the seed stands still; until then
			# only the homestead is listed (every made map has one)
			check("until the land is made, the homestead is the start", not nw.map_ready() and nw._choices.has("start:homestead") and nw._choices.keys().filter(func(k): return String(k).begins_with("start:")).size() == 1, str(nw._choices.keys()))
			nw.make_map_now()
			check("no field renames the village you join (it keeps its own name)", not nw.fields.has("village") and not nw._choices.has("do:suggest_village"), str(nw.fields.keys()))
			var places := []
			for p in nw._meta().places:
				places.append(String(p.id))
			check("the seed's own land: twelve places", places.size() == 12 and "homestead" in places and "hermitage" in places, str(places))
			var listed := places.filter(func(p): return nw._choices.has("start:" + p))
			check("every map village with a household is a start", listed.size() == places.size(), "%s of %s" % [listed, places])
			check("the default start is chosen", String(nw.choice.start_place) == "homestead", String(nw.choice.start_place))
			_pick = String(places[2])
			_pick_label = String(nw._meta().places[2].label)
			nw.tap("start:" + _pick)
			check("another start can be chosen, and the village keeps its name", String(nw.choice.start_place) == _pick and String(nw.choice.village_name) == _pick_label, "%s %s" % [nw.choice.start_place, nw.choice.village_name])
			# The keyboard: a field with focus loses it on Done.
			nw.fields.seed.grab_focus()
			nw.fields.seed.text_submitted.emit("4242")
			check("Done puts the keyboard away", m.get_viewport().gui_get_focus_owner() == null, str(m.get_viewport().gui_get_focus_owner()))
			nw.next()
			check("Next goes to the character", nw.page == 1, str(nw.page))
		5:
			var t := _text(nw)
			check("page two: a name and a people", "NAME" in t and "YOUR PEOPLE" in t, t.substr(0, 200))
			check("a name is suggested", String(nw.fields.name.text) != "", "")
			for pid in m.defs.ids("peoples"):
				check("%s is offered, with what it means" % pid, nw._choices.has("people:" + pid) and (Peoples.words(m.defs, pid).is_empty() or Peoples.words(m.defs, pid)[0] in t), pid)
			nw.tap("people:elf")
			var TG = preload("res://sim/systems/tongues.gd")   # 0.93: names come from every culture in turn, whatever the people
			var cultures := {}
			for i in 6:
				nw._choices["do:suggest_name"].call()
				cultures[TG.guess(m.defs, String(nw.fields.name.text))] = true
			check("six suggestions go through the six cultures", cultures.size() == 6, str(cultures.keys()))
			var cast0 := String(nw._meta().people[0].name)
			_type("name", cast0)
			check("a name already on the map is refused", nw._next.disabled and cast0 in nw.problem(), nw.problem())
			_type("name", "Ysoldwyn")
			check("a free name can go on", not nw._next.disabled, nw.problem())
			nw.next()
		6:
			check("page three: the look", nw.page == 2 and nw._preview != null and nw._preview.texture != null, str(nw.page))
			_shot = _img(nw._preview.texture)
			nw.tap("tunic:8a4f4a")
			var after := _img(nw._preview.texture)
			check("the figure shows the shirt as it's chosen", after != _shot, "unchanged")
			check("every cut of hair is offered", TileArt.PLAYER_CUTS.all(func(c): return nw._choices.has("cut:" + String(c[0]))), "")
			nw.tap("cut:braids")   # (0.99: two braids; "plaits" is folded into it)
			check("the cut changes the figure", _img(nw._preview.texture) != after, "unchanged")
			var hair0 := String(m.defs.get_def("peoples", "elf").hair[0])
			check("an elf's hair comes in an elf's colours", nw._choices.has("shade:" + hair0) and not nw._choices.has("shade:red"), str(nw._choices.keys()))
			# 1.2.1 (skin_all_peoples): an elf's own skin first, and chosen, then every other skin too
			check("an elf's skin is theirs first, and every skin is offered", nw._choices.has("skin:%d" % nw.OWN_SKIN) and int(nw.choice.skin) == nw.OWN_SKIN
				and nw._choices.has("skin:0") and nw._choices.has("skin:%d" % (TileArt.skin_count() - 1)), "%s %s" % [nw.choice.skin, nw._choices.keys()])
			nw.tap("shade:" + String(m.defs.get_def("peoples", "elf").hair[1]))
			nw.tap("shade:" + hair0)
			check("the figure is the map's", _img(nw._preview.texture) == _img(TileArt.player(m.defs.get_def("peoples", "elf"), {"tunic": "8a4f4a", "hair": "braids:" + hair0, "eyes": String(nw.choice.eyes)})), "differs")   # (1.2.1: the elf's own skin writes none)
			nw.next()
			# 1.6 (pick_your_traits): none, one, or two, never two opposites, a third refused, a tap puts one back
			check("then what they're like: every trait, none picked", nw.pages[nw.page] == "nature" and m.defs.config.traits.all(func(d): return nw._choices.has("trait:" + String(d.id))) and nw.choice.traits.is_empty(), str(nw.pages[nw.page]))
			check("each says what it does for you", "hermit's life" in _text(nw) and "Never with Timid" in _text(nw), _text(nw).left(400))
			nw.tap("trait:caring")
			nw.tap("trait:solitary")
			check("a trait takes its opposite's place", nw.choice.traits == ["solitary"], str(nw.choice.traits))
			nw.tap("trait:curious")
			nw.tap("trait:bold")
			check("a third is refused, and it says so", nw.choice.traits == ["solitary", "curious"] and "two already" in _text(nw), str(nw.choice.traits))
			nw.tap("trait:curious")
			check("a tap puts one back", nw.choice.traits == ["solitary"], str(nw.choice.traits))
			nw.next()
		7:
			var t := _text(nw)
			for gid in m.defs.ids("goals"):   # (0.99: a path's first step only; tools/ui_npe099_check.gd holds the rest)
				if load("res://sim/systems/aims.gd").tier(m.defs, String(gid)) <= 1:
					check("the aim %s is offered" % gid, nw._choices.has("aim:" + gid) and String(m.defs.get_def("goals", gid).label) in t, gid)
			nw.tap("aim:master_craft")
			check("mastering a craft asks which", nw._choices.has("skill:smithing"), "")
			nw.tap("skill:smithing")
			check("a craft is chosen", String(nw.choice.aim_skill) == "smithing", String(nw.choice.aim_skill))
			nw.tap("aim:magic")
			check("an aim is chosen", String(nw.choice.aim) == "magic" and not nw._choices.has("skill:smithing"), String(nw.choice.aim))
			nw.next()
			# 0.96: a god (or none) at creation (tools/ui_char096_check.gd holds the page itself)
			check("then their god", nw.pages[nw.page] == "god" and nw._choices.has("god:") and nw._choices.has("god:quiet"), str(nw.pages[nw.page]))
			nw.tap("god:quiet")
			nw.next()
		8:
			var t := _text(nw)
			check("the summary says it all", nw.page == 6 and "Solitary, for life" in t and "The Quiet" in t and "4242" in t and _pick_label in t and "Ysoldwyn" in t and "An elf" in t and "Learn the old ways" in t and "Begin" in t, t.substr(0, 400))
			nw.tap("goto:you")
			check("a line of it goes back to its page", nw.page == 1 and nw.fields.name.text == "Ysoldwyn", str(nw.page))
			for i in 5:
				nw.next()
			check("and forward again to the summary", nw.page == 6, str(nw.page))
			nw.next()
			check("Begin says it's founding", nw.founding and nw._next.disabled and nw._sweep != null, nw._next.text)
		14:
			check("Begin closes the flow", nw == null, str(nw))
			var w = m.world
			var pc = w.pc_entity()
			check("the world is the seed's", w.world_seed == 4242, str(w.world_seed))
			check("on the seed's own map", w.map_id == "made1_%d" % load("res://sim/systems/atlas.gd").cell_seed(4242, String(w.cell)) and String(w.cell) != "" and not w.map_made.is_empty() and w.place_ids.has(_pick), "%s %s" % [w.map_id, w.place_ids.keys()])
			check("the player is who was chosen", pc.name == "Ysoldwyn" and String(pc.people) == "elf", "%s %s" % [pc.name, pc.people])
			var hair0 := String(m.defs.get_def("peoples", "elf").hair[0])
			check("their look is kept", String(pc.ai.get("look", {}).get("tunic", "")) == "8a4f4a" and String(pc.ai.look.get("hair", "")) == "braids:" + hair0, str(pc.ai.get("look", {})))
			check("their aim is taken up", String(pc.ai.get("aim", {}).get("id", "")) == "magic", str(pc.ai.get("aim", {})))
			check("their trait is theirs", load("res://sim/systems/traits.gd").of(m.defs, pc) == ["solitary"], str(pc.ai.get("traits", [])))
			check("their god is taken up", String(pc.ai.get("faith", {}).get("g", "")) == "quiet", str(pc.ai.get("faith", {})))
			check("an elf's build", int(pc.attributes.dexterity) == 12 and int(pc.attributes.strength) == 9, str(pc.attributes))
			check("the map draws them so", _img(m.map_view._pc.texture) == _img(TileArt.player(m.defs.get_def("peoples", "elf"), pc.ai.look)), "sprite differs")
			var saved = _saved()
			check("the world is saved", not m._saves_held and saved != null and saved.world_seed == 4242 and saved.pc_entity().name == "Ysoldwyn", "saved %s" % saved)
			check("and it plays", m._command({"type": "advance", "seconds": 300}) and m.world.time > 0, "")
			# 0.51.1 (the player's new world was 26 days on, its player dead of thirst, when it was
			# first seen): the old world's frames had asked to run on to its own time, and the
			# new world was caught up to it. Here (after the wipe) the old world is far on.
			# A wipe goes through the flow.
			_old_world = m.world
			m._wipe()
			m._wipe()
			nw = m.new_world
			check("a wipe opens the flow, which can be cancelled", nw != null and nw.can_cancel and nw._back.visible and nw._back.text == "Cancel", str(nw))
			check("the old world is moved aside and nothing is saved over it", m._saves_held and _saved() == null and m._wiped_to != "", "held %s" % m._saves_held)
			m._command({"type": "advance", "seconds": 60})
			check("not even after a command", _saved() == null, "")
			m.world.time += 40 * 86400   # the old world far on (its clock only), its frames run to there
			m._run_to = m.world.time
			nw.back()
			check("Cancel asks twice", m.new_world != null and nw._back.text == "Tap again", nw._back.text)
			nw.back()
		20:
			check("cancelled, the flow closes", nw == null, str(nw))
			var saved = _saved()
			check("a cancelled flow's world starts at the start, not run on to the old one's time", m.world.time < 2 * 3600 * 24 and m.world.pc_entity().alive, "time %d" % m.world.time)
			check("a world as it comes is founded and saved", m.world != _old_world and saved != null and saved.pc_entity().name == String(m.defs.config.start.pc_name) and not m._saves_held, "%s" % saved)
			_old_world = m.world
			m._wipe()
			m._wipe()
			m.world.time += 40 * 86400   # the old world far on (its clock only), its frames run to there
			m._run_to = m.world.time
			nw = m.new_world
			for i in nw.pages.size() - 1:   # (every page, then Ready)
				nw.next()
			_shot = String(nw.choice.name).to_utf8_buffer()
			nw.next()
		26:
			var saved = _saved()
			var suggested := _shot.get_string_from_utf8()
			check("a begun world starts at the start, not run on to the old one's time", m.world.time < 2 * 3600 * 24 and m.world.pc_entity().alive and m._run_to <= m.world.time, "time %d run_to %d" % [m.world.time, m._run_to])
			check("Begin with what it suggests founds that", nw == null and m.world != _old_world and m.world.pc_entity().name == suggested and saved != null and saved.pc_entity().name == suggested, "%s / %s" % [m.world.pc_entity().name, suggested])
			# Leave the world the first run began, for --expect-world.
			var st := Store.new(dir)
			st.wipe()
			var w2 = load("res://sim/state/world.gd").new()
			w2.found(m.defs, 4242, "2026-01-01T00:00:00Z", true, {"pc": {"name": "Ysoldwyn", "people": "elf", "colour": "#8a4f4a", "hair": "plaits:" + String(m.defs.get_def("peoples", "elf").hair[0]), "skin": 1}})
			check("the second run's world saves", st.save(w2, m.defs, "check") == OK, "")
			_finish()
	return false
