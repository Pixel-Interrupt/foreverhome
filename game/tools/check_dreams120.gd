extends SceneTree
## 1.2 help dreams (sim/systems/help_dreams.gd): what the player has just met, read on waking, gives one
## help page a night now and then, each shown once for the line; the state survives a reload and a
## crossing; every topic has its page. tests/test_dreams120.py runs it (ui_dreams120_check.gd the screen).
##   godot --headless --path game --script res://tools/check_dreams120.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Almanac := preload("res://sim/systems/almanac.gd")
const Places := preload("res://sim/systems/places.gd")
const Lands := preload("res://sim/systems/lands.gd")
const HelpDreams := preload("res://sim/systems/help_dreams.gd")
const BetweenScreens := preload("res://view/between_screens.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-24T00:00:00Z"

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["nothing_met_nothing_dreamt", "a_page_for_what_was_just_met", "each_once_and_not_two_nights_running",
			"long_ago_is_not_dreamt", "bands_trading_and_raids_by_what_happened", "a_reload_goes_on_the_same",
			"carried_across_lands", "every_topic_has_its_page", "the_tutorial_pages"]:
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


func _meet(w: World, key: String, days_ago := 0) -> void:
	var book: Dictionary = _home(w).ai.get("almanac", {})
	book[key] = Clock.day(w.time) - days_ago
	_home(w).ai["almanac"] = book


func _next_day(w: World) -> void:
	w.time += Clock.DAY


func nothing_met_nothing_dreamt() -> String:
	var w := _world()
	var due := HelpDreams.due(w, defs)
	return "" if due == "" else "nothing met, but due: %s" % due


func a_page_for_what_was_just_met() -> String:
	var w := _world()
	_meet(w, "crop:barley", 2)
	_meet(w, "disease:chill", 0)
	var due := HelpDreams.due(w, defs)
	if due != "sickness":
		return "the most lately met (a chill today, over barley two days ago) should come first: %s" % due
	return ""


func each_once_and_not_two_nights_running() -> String:
	var w := _world()
	_meet(w, "disease:chill")
	if HelpDreams.due(w, defs) != "sickness":
		return "(sickness not due)"
	HelpDreams.mark(w, "sickness")
	if HelpDreams.due(w, defs) != "":
		return "a second page the same morning"
	_next_day(w)
	_meet(w, "injury:bruised_ribs" if defs.has("injuries", "bruised_ribs") else "injury:" + String(defs.ids("injuries")[0]))
	if HelpDreams.due(w, defs) != "":
		return "a page two nights running"
	_next_day(w)
	if HelpDreams.due(w, defs) != "wounds":
		return "the night after, the wound's page: %s" % HelpDreams.due(w, defs)
	HelpDreams.mark(w, "wounds")
	for i in 3:
		_next_day(w)
	_meet(w, "disease:fever")
	if HelpDreams.due(w, defs) != "":
		return "sickness shown again: %s" % HelpDreams.due(w, defs)
	if HelpDreams.shown(w).size() != 2:
		return "shown: %s" % HelpDreams.shown(w)
	return ""


func long_ago_is_not_dreamt() -> String:
	var w := _world()
	_meet(w, "crop:barley", HelpDreams.JUST_DAYS + 1)
	if HelpDreams.due(w, defs) != "":
		return "barley met long ago is dreamt of: %s" % HelpDreams.due(w, defs)
	_meet(w, "animal:wolf", HelpDreams.JUST_DAYS)
	return "" if HelpDreams.due(w, defs) == "wolves" else "wolves met within the week: %s" % HelpDreams.due(w, defs)


func bands_trading_and_raids_by_what_happened() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	# a band camped far off is not met
	w.record("band_formed", [], {"x": (pc.pos.x + 200) % w.map.width, "y": pc.pos.y}, false)
	if HelpDreams.met_lately(w, defs).has("bands"):
		return "a band far off counts as met"
	w.time += Clock.HOUR
	w.record("band_formed", [], {"x": pc.pos.x + 10, "y": pc.pos.y}, false)
	if HelpDreams.due(w, defs) != "bands":
		return "a band camped near: %s" % HelpDreams.due(w, defs)
	w.time += Clock.HOUR
	w.record("clash", [], {"place": home, "held": true, "def_dead": 0, "raid_dead": 0, "by": "a band"}, true)
	if HelpDreams.due(w, defs) != "raids":
		return "a raid on home, the latest: %s" % HelpDreams.due(w, defs)
	w.time += Clock.HOUR
	var other = w.living_people().filter(func(o): return o.id != pc.id)[0]
	w.record("traded", [pc.id, other.id], {}, false)
	if HelpDreams.due(w, defs) != "trading":
		return "a trade of the player's, the latest: %s" % HelpDreams.due(w, defs)
	return ""


func a_reload_goes_on_the_same() -> String:
	var w := _world()
	_meet(w, "disease:chill")
	HelpDreams.mark(w, "sickness")
	_next_day(w)
	_meet(w, "animal:wolf")
	var before := HelpDreams.due(w, defs)
	var txt := Codec.to_json(Codec.to_dict(w, defs, "1.2"))
	var got: Dictionary = Codec.from_dict(JSON.parse_string(txt), defs)
	var w2 = got.world
	if w2 == null:
		return "reload failed: %s" % got.error
	w2._defs = defs
	if HelpDreams.shown(w2) != HelpDreams.shown(w) or int(HelpDreams.state(w2).get("last", -9)) != int(HelpDreams.state(w).get("last", -8)):
		return "the shown pages changed on a reload: %s -> %s" % [HelpDreams.state(w), HelpDreams.state(w2)]
	if HelpDreams.due(w2, defs) != before:
		return "due before %s, after a reload %s" % [before, HelpDreams.due(w2, defs)]
	_next_day(w2)
	if HelpDreams.due(w2, defs) != "wolves":
		return "the next night after a reload: %s" % HelpDreams.due(w2, defs)
	return ""


func carried_across_lands() -> String:
	var w := _world()
	_meet(w, "disease:chill")
	HelpDreams.mark(w, "sickness")
	var was := HelpDreams.state(w).duplicate(true)
	Lands.leave(w)
	_home(w).ai.erase(HelpDreams.KEY)   # (the next land's homestead knows nothing of it)
	Lands.enter(w, defs, true)
	if HelpDreams.state(w) != was:
		return "the pages shown didn't come across: %s -> %s" % [was, HelpDreams.state(w)]
	return ""


func every_topic_has_its_page() -> String:
	for th in HelpDreams.TOPICS:
		if not BetweenScreens.HELP.has(th):
			return "no page for %s" % th
		var h: Dictionary = BetweenScreens.HELP[th]
		var body := String(h.body)
		if body.length() < 60 or body.contains("(") or body.contains("Menu") or body.contains("→"):
			return "%s's words: %s" % [th, body]
		for d in "0123456789":
			if body.contains(d):
				return "%s's words have a number" % th
	for th in BetweenScreens.HELP:
		if not th in HelpDreams.TOPICS and not th in BetweenScreens.ALWAYS:   # (1.3: first_day, shown once by the game, is in no rotation)
			return "a page with no topic: %s" % th
	return ""


func the_tutorial_pages() -> String:
	var scenes := BetweenScreens.PAGES.map(func(p): return String(p.scene))
	if scenes.find("magic") < 0 or scenes.find("magic") >= scenes.size() - 1:
		return "no magic page before the dream: %s" % [scenes]
	if scenes.find("more") != scenes.size() - 2:
		return "finding out more should be second to last: %s" % [scenes]
	var more := String(BetweenScreens.PAGES[scenes.find("more")].body)
	for w in ["dream", "Almanac", "Help", "Hold"]:
		if not more.contains(w):
			return "finding out more doesn't speak of %s" % w
	var magic := String(BetweenScreens.PAGES[scenes.find("magic")].body)
	if not (magic.contains("needs") and magic.contains("land")):
		return "the magic page should say magic draws on your needs and the land"
	return ""
