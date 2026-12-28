extends SceneTree
## 1.3 help dreams (sim/systems/help_dreams.gd; view/between_screens.gd HELP): the second twelve topics,
## each met by what the ledger says meets it (an almanac key, an event of the player's in the right part,
## what the player is like this morning, or a screen opened), its page there and true to the game, and
## finding goods coming only after Trading. The settings note on the screen is ui_notes130_check.gd's.
## tests/test_dreams130.py runs it.
##   godot --headless --path game --script res://tools/check_dreams130.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const HelpDreams := preload("res://sim/systems/help_dreams.gd")
const BetweenScreens := preload("res://view/between_screens.gd")
const Pictures := preload("res://view/pictures.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-24T00:00:00Z"
const NEW := ["find_goods", "needs_time", "change_life", "own_village", "waterways", "carrying", "stances", "exploring",
		"companions", "oaksinging", "paths", "chores", "hardy", "social"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["the_new_topics_have_their_pages", "each_met_by_what_meets_it", "only_the_players_part_counts",
			"finding_goods_after_trading", "the_morning_reads", "a_screen_met_survives_a_reload", "the_pages_say_what_is_true",
			"nothing_met_nothing_dreamt"]:
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A fresh world with an empty book and no events: nothing met yet.
func _world() -> World:
	var w := World.new()
	w.found(defs, 5, UTC, true)
	w._defs = defs
	_home(w).ai["almanac"] = {}
	w.events.clear()
	w.time += 3 * Clock.DAY
	return w


func _home(w: World):
	return w.entities.get(w.homestead)


func _meet(w: World, key: String) -> void:
	var book: Dictionary = _home(w).ai.get("almanac", {})
	book[key] = Clock.day(w.time)
	_home(w).ai["almanac"] = book


func _other(w: World):
	var pc = w.pc_entity()
	return w.living_people().filter(func(o): return o.id != pc.id)[0]


## Whatever meets `topic` happens, the player in it.
func _trigger(w: World, topic: String) -> void:
	var pc = w.pc_entity()
	var o = _other(w)
	match topic:
		"find_goods":
			HelpDreams.mark(w, "trading")
			w.time += Clock.DAY * HelpDreams.EVERY_DAYS
			w.record("traded", [pc.id, o.id], {}, true)
		"needs_time":
			w.time -= 3 * Clock.DAY
			for d in HelpDreams.NEEDS_DAYS:
				w.record("hunted", [pc.id, o.id], {}, true)
				w.time += Clock.DAY
			w.time -= Clock.DAY
		"change_life":
			w.time -= (HelpDreams.LOW_DAYS + 1) * Clock.DAY
			w.record("need_stage", [pc.id], {"need": "belonging", "stage": "isolated", "worse": true})
			w.time += (HelpDreams.LOW_DAYS + 1) * Clock.DAY
			for n in pc.needs:
				if not n in ["food", "water", "rest", "warmth"]:
					pc.needs[n] = 5.0
		"hardy":   # (hardened to the cold: as Hardening._shift leaves it)
			pc.modifiers.append({"need": "warmth", "rate_mult": 0.96, "source": "hardening"})
		"social":   # (asked someone what's new: as News.ask records it)
			w.record("asked_news", [pc.id, o.id], {"told": 1})
		"own_village":
			w.record("reply", [o.id, pc.id], {"kind": "declined", "text": "No.", "about": "stay"})
		"waterways":
			w.record("boarded_raft", [pc.id], {"structure": 1, "x": pc.pos.x, "y": pc.pos.y})
		"carrying":
			_meet(w, "item:sumpter_pack")
		"stances":
			w.record("fight_over", [pc.id], {}, true)
		"exploring":
			w.record("pitched_tent", [pc.id], {"type": "tent", "x": pc.pos.x, "y": pc.pos.y, "structure": 1})
		"companions":
			w.record("companion", [999999, pc.id], {"animal": "dog"}, true)
		"oaksinging":
			w.record("learned", [pc.id, o.id], {"skill": "oaksinging"}, true)
		"paths":
			w.record("laid_path", [o.id], {"path": "earth_path", "x": pc.pos.x + 3, "y": pc.pos.y})
		"chores":
			HelpDreams.meet(w, "chores")


func the_new_topics_have_their_pages() -> String:
	for th in NEW:
		if not th in HelpDreams.TOPICS:
			return "%s isn't a topic" % th
		if not BetweenScreens.HELP.has(th):
			return "no page for %s" % th
		var h: Dictionary = BetweenScreens.HELP[th]
		var body := String(h.body)
		if body.length() < 60 or body.contains("(") or body.contains("Menu") or body.contains("→"):
			return "%s's words: %s" % [th, body]
		for d in "0123456789":
			if body.contains(d):
				return "%s's words have a number" % th
		for k in h.pics:
			var key := String(k)
			var tex: Texture2D = Pictures.stat(key.get_slice(":", 1)) if key.begins_with("stat:") else Pictures.of(defs, key)
			if tex == null:
				return "%s's picture %s draws nothing" % [th, key]
	return ""


func each_met_by_what_meets_it() -> String:
	var lines := PackedStringArray()
	for th in NEW:
		var w := _world()
		if HelpDreams.due(w, defs) != "":
			return "(a fresh world dreams of %s)" % HelpDreams.due(w, defs)
		_trigger(w, th)
		var due := HelpDreams.due(w, defs)
		if due != th:
			return "%s should be met and due: %s (met %s)" % [th, due, HelpDreams.met_lately(w, defs).keys()]
		HelpDreams.mark(w, th)
		lines.append(th)
	print("  each met and due: " + ", ".join(lines))
	return ""


func only_the_players_part_counts() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var o = _other(w)
	w.record("told_to_leave", [pc.id, o.id], {"place": "homestead"}, true)   # the player is the head who told them
	w.record("learned", [pc.id, o.id], {"skill": "melee"}, true)
	w.record("learned", [o.id, pc.id], {"skill": "oaksinging"}, true)          # the player taught it
	w.record("tamed_animal", [pc.id, 999], {"animal": "goat"}, true)
	w.record("reply", [o.id, pc.id], {"kind": "agreed", "text": "Yes.", "about": "stay"})
	w.record("fight_over", [o.id], {}, false)
	var met := HelpDreams.met_lately(w, defs)
	for th in ["own_village", "oaksinging", "companions", "stances"]:
		if met.has(th):
			return "%s met by someone else's part, or another skill or kind: %s" % [th, met.keys()]
	w.record("told_to_leave", [o.id, pc.id], {"place": "homestead"}, true)
	w.record("tamed_animal", [pc.id, 998], {"animal": "cat"}, true)
	met = HelpDreams.met_lately(w, defs)
	if not met.has("own_village") or not met.has("companions"):
		return "told to leave, and a cat taken in, meet theirs: %s" % [met.keys()]
	return ""


func finding_goods_after_trading() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var o = _other(w)
	w.record("traded", [pc.id, o.id], {}, true)
	if HelpDreams.due(w, defs) != "trading":
		return "a first trade is Trading's: %s" % HelpDreams.due(w, defs)
	HelpDreams.mark(w, "trading")
	w.time += HelpDreams.EVERY_DAYS * Clock.DAY
	if HelpDreams.due(w, defs) != "":
		return "the trade that met Trading meets finding goods too: %s" % HelpDreams.due(w, defs)
	w.record("trader_at", [o.id], {"place": Places.home_id(w, pc), "home": "far"})
	if HelpDreams.due(w, defs) != "find_goods":
		return "a trader at home, once Trading is shown: %s" % HelpDreams.due(w, defs)
	return ""


func the_morning_reads() -> String:
	# far from home: exploring
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.area(w, Places.home_id(w, pc))
	var far := home.get_center() + Vector2i(HelpDreams.FAR_FROM_HOME + 5, 0)
	if not w.map.in_bounds(far):
		far = home.get_center() - Vector2i(HelpDreams.FAR_FROM_HOME + 5, 0)
	pc.pos = far
	if not HelpDreams.met_lately(w, defs).has("exploring"):
		return "a long way from home is exploring met"
	# a full pack: carrying
	w = _world()
	pc = w.pc_entity()
	var limit: float = Inventory.carry_limit(defs, pc)
	var per := float(defs.get_def("items", "stone").get("weight", 1.0))
	Inventory.add(pc.inventory, "stone", int(ceil(limit / per)))
	if not HelpDreams.met_lately(w, defs).has("carrying"):
		return "a full pack is carrying met"
	# a laden handcart beside water: waterways
	w = _world()
	pc = w.pc_entity()
	var bank := Vector2i(-1, -1)
	for y in range(2, w.map.height - 2):
		for x in range(2, w.map.width - 2):
			if bank.x < 0 and w.map.terrain_at(Vector2i(x, y)) == "stream" and w.map.walkable(Vector2i(x + 1, y)):
				bank = Vector2i(x + 1, y)
	if bank.x < 0:
		return "no water"
	pc.pos = bank
	Inventory.add(pc.inventory, "handcart", 1)
	Inventory.add(pc.inventory, "stone", int(ceil(Inventory.carry_limit(defs, pc) * 0.8 / per)))
	if Inventory.cart_load(defs, pc) <= HelpDreams.HEAVY or not HelpDreams.met_lately(w, defs).has("waterways"):
		return "a laden cart beside water is waterways met (load %.2f)" % Inventory.cart_load(defs, pc)
	# no home: own_village
	w = _world()
	pc = w.pc_entity()
	for b in Social.bonds_of(w, pc.id).duplicate():
		var o = w.entities.get(Social.other(b, pc.id))
		if o != null and o.kind == "place":
			w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache.clear()
	if Places.home_id(w, pc) != "":
		return "the home bond would not go"
	if not HelpDreams.met_lately(w, defs).has("own_village"):
		return "no home is own_village met"
	return ""


func a_screen_met_survives_a_reload() -> String:
	var w := _world()
	HelpDreams.meet(w, "chores")
	var txt := Codec.to_json(Codec.to_dict(w, defs, "1.3"))
	var got: Dictionary = Codec.from_dict(JSON.parse_string(txt), defs)
	var w2 = got.world
	if w2 == null:
		return "reload failed"
	w2._defs = defs
	if HelpDreams.due(w2, defs) != "chores":
		return "the chore board met, after a reload: %s" % HelpDreams.due(w2, defs)
	HelpDreams.mark(w2, "chores")
	HelpDreams.meet(w2, "chores")
	w2.time += HelpDreams.EVERY_DAYS * Clock.DAY
	if HelpDreams.due(w2, defs) == "chores":
		return "shown once, never again"
	w2.time += (HelpDreams.JUST_DAYS + 1) * Clock.DAY
	return ""


func the_pages_say_what_is_true() -> String:
	var want := {
		"own_village": ["roof", "food in a store", "drawn enough", "come and live"],
		"waterways": ["same pace", "handcart", "sumpter pack"],
		"carrying": ["twice", "four times", "half your pace", "fight"],
		"needs_time": ["snares", "fish traps", "well"],
		"change_life": ["another village", "next land"],
		"find_goods": ["News", "Trading", "cheapest"],
		"stances": ["stance", "formation"],
		"exploring": ["tent", "ruins"],
		"companions": ["dog", "cat", "mice"],
		"oaksinging": ["taught", "thornwall", "rest"],
		"paths": ["faster", "as you walk"],
		"chores": ["chore board", "project"],
		"hardy": ["cold", "warmth falls slower", "wear off", "hardened"],
		"social": ["Social", "stranger", "open up", "Chats", "teach", "false rumour", "grows"],
	}
	for th in want:
		var body := String(BetweenScreens.HELP[th].body)
		for k in want[th]:
			if not body.contains(k):
				return "%s's page says %s: '%s'" % [th, k, body]
	var wb := String(BetweenScreens.HELP.waterways.body)
	if wb.contains("heavy pack slows"):
		return "what's on the back alone slows nobody"
	if BetweenScreens.SETTINGS_NOTE != "Tutorial dreams can be disabled in settings":
		return "the designer's words for the note: %s" % BetweenScreens.SETTINGS_NOTE
	if String(BetweenScreens.HELP.hardy.title) != "Adapt to Hard Times":   # 1.3.2 (hard_times_name)
		return "the designer's name for hardening's page: %s" % BetweenScreens.HELP.hardy.title
	return ""


func nothing_met_nothing_dreamt() -> String:
	var w := _world()
	var met := HelpDreams.met_lately(w, defs)
	return "" if met.is_empty() else "a fresh world has met %s" % [met.keys()]
