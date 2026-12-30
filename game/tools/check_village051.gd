extends SceneTree
## 0.51: the homestead is a village (sim/systems/villages.gd). A new world's first place has a
## name of its own; any village the player lives in can be renamed; an older world is named on
## load, once; a world can be founded into another village, and the player living there gets
## what a homestead player got (the chore board, the head's petitions, the away card, Need you's
## "Home", a skip that follows their home); an heir may come from any household the player was
## bound to. tests/test_village051.py runs it.
##   godot --headless --path game --script res://tools/check_village051.gd -- --fixtures /abs/fixtures/saves [--export /abs/day6132.json]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Succession := preload("res://sim/systems/succession.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Story := preload("res://sim/systems/story.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Fights := preload("res://sim/systems/fights.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const EventText := preload("res://view/event_text.gd")
const AwaySummary := preload("res://view/away_summary.gd")
const SkipStory := preload("res://view/skip_story.gd")
const SightText := preload("res://view/sight_text.gd")
const Chores := preload("res://view/chores.gd")
const LifeStory := preload("res://view/life_story.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-21T00:00:00Z"

var defs: Defs
var fixtures := ""
var export_path := ""


func _initialize() -> void:
	var args := Args.parse()
	fixtures = args.get("fixtures", "")
	export_path = args.get("export", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["a_new_world_names_its_first_place", "a_name_can_be_chosen_at_founding", "a_world_founded_into_brackenford",
			"brackenford_plays_a_day", "brackenford_the_away_card", "brackenford_the_head_decides",
			"brackenford_a_skip_follows_home", "renaming", "renaming_survives_a_reload", "an_old_world_is_named_once_on_load",
			"an_heir_from_another_household", "a_newcomer_comes_to_the_lines_village", "founding_an_empty_village"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7, opts := {}, with_people := true) -> World:
	var w := World.new()
	var o: Dictionary = opts.duplicate()
	if not o.has("founds"):
		o["founds"] = true   # (0.97: these scenarios were written for a start the player founds)
	w.found(defs, p_seed, UTC, with_people, o)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _brackenford(p_seed := 7) -> World:
	return _world(p_seed, {"start_place": "brackenford"})


func _events(list: Array, kind: String) -> Array:
	return list.filter(func(ev): return ev.kind == kind)


# --- names ------------------------------------------------------------------------------

func a_new_world_names_its_first_place() -> String:
	var w := _world()
	var pe = w.entities[w.homestead]
	var n := String(pe.name)
	if n.to_lower() == "the homestead" or n == "":
		return "the first place should have a name of its own, not '%s'" % n
	var cfg: Dictionary = defs.config.start.village_names
	if not cfg.heads.any(func(h): return n.begins_with(String(h)) and cfg.tails.has(n.substr(String(h).length()))):
		return "%s should be a head and a tail from start.village_names" % n
	if int(pe.ai.get(Villages.NAMED, 0)) != 1:
		return "the place should be marked named"
	if Places.label(w, "homestead") != n or String(w.map.place_at(w.map.spawn).get("label", "")) != n:
		return "every place-namer should say %s: %s, %s" % [n, Places.label(w, "homestead"), w.map.place_at(w.map.spawn).get("label", "")]
	var founded := _events(w.homestead_history, "founded")
	if founded.size() != 1 or String(founded[0].data.name) != n or not EventText.sentence(founded[0], w, defs).contains(n):
		return "the founding should name it: %s" % [founded]
	var again := _world()
	if String(again.entities[again.homestead].name) != n:
		return "the same seed should give the same name (%s, %s)" % [n, again.entities[again.homestead].name]
	var names := {}
	for s in [1, 2, 3, 4, 5, 6, 8, 9]:
		var ws := _world(s)
		names[String(ws.entities[ws.homestead].name)] = true
	print("  seed 7: %s; eight more seeds: %s" % [n, ", ".join(names.keys())])
	if names.size() < 3:
		return "names should vary by seed: %s" % [names.keys()]
	for k in names:
		if Villages.name_clash(w, defs, String(k), "homestead") != "":
			return "%s clashes with another place" % k
	return ""


func a_name_can_be_chosen_at_founding() -> String:
	var w := _world(7, {"village_name": "  hollow mere "})
	if String(w.entities[w.homestead].name) != "Hollow Mere" or Places.label(w, "homestead") != "Hollow Mere":
		return "village_name should name it (tidied): '%s'" % w.entities[w.homestead].name
	for bad in ["x", "Brackenford", "Harrowgate", "Ash4"]:
		var b := _world(7, {"village_name": bad})
		var n := String(b.entities[b.homestead].name)
		if n == bad or n.to_lower() == "the homestead":
			return "'%s' isn't a name it can have: got %s" % [bad, n]
	return ""


# --- a world founded into Brackenford ---------------------------------------------------------

func a_world_founded_into_brackenford() -> String:
	var w := _brackenford()
	var pc := w.pc_entity()
	if Places.home_id(w, pc) != "brackenford":
		return "the player should live in Brackenford: %s" % Places.home_id(w, pc)
	if not Places.area(w, "brackenford").has_point(pc.pos) or not w.map.walkable(pc.pos) or w.structure_at(pc.pos) != null:
		return "the player should stand in the open in Brackenford: %s" % pc.pos
	if String(w.entities[w.homestead].name).to_lower() == "the homestead":
		return "the homestead should still be named, as any unnamed place"
	if _events(w.homestead_history, "founded").size() != 0 or _events(w.homestead_history, "joined").size() != 1:
		return "joining a village is no founding: %s" % [w.homestead_history.map(func(e): return e.kind)]
	if Succession.home_since(w, pc.id) == Succession.NO_HOME:
		return "the player's home bond should be there from the start"
	var d = Trouble.decider(w, defs, "brackenford")
	if d == null or d.id == pc.id:
		return "Brackenford's head should be one of its own, not a newcomer: %s" % (d.name if d != null else "nobody")
	if Story.home_place(w) != "brackenford" or Fights._pc_home(w) != "brackenford" or Villages.line_home(w) != "brackenford":
		return "the storyteller, the fights and the line should call Brackenford home"
	var hale = _who(w, "Hale")
	if Places.home_id(w, hale) != "homestead":
		return "Hale still lives at the homestead"
	if SightText.group_head(w, {"home": "brackenford", "cases": []}, pc) != "Home":
		return "Need you should head Brackenford's cases Home"
	# the doors of home are open
	for s in w.structures:
		if Places.area(w, "brackenford").has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) and int(defs.get_def("structures", s.type).get("capacity", 0)) > 0:
			var dd: Dictionary = Doors.door(w, defs, s, pc)
			if not bool(dd.get("open", false)):
				return "a Brackenford hut should be open to one who lives there: %s" % [dd]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func brackenford_plays_a_day() -> String:
	var w := _brackenford()
	var pc := w.pc_entity()
	Sim.run(w, defs, Clock.DAY)
	if not pc.alive:
		return "the player died in a day: %s" % pc.cause
	if pc.bed == null or not Places.home_area(w, pc).has_point(pc.bed):
		return "the player should have been given a bed at home in Brackenford: %s" % [pc.bed]
	var rows: Array = Chores.rows(w, defs, "brackenford")
	if rows.is_empty():
		return "Brackenford's chore board should have rows"
	if Villages.may_rename(w, pc, "homestead"):
		return "the player may not rename the homestead"
	var bpe = w.entities[int(w.place_ids["brackenford"])]   # 0.96: only its head renames a village
	var head_was = bpe.ai.get("head")
	bpe.ai["head"] = pc.id
	if not Villages.may_rename(w, pc, "brackenford"):
		return "heading Brackenford, the player may rename it"
	if head_was == null:
		bpe.ai.erase("head")
	else:
		bpe.ai["head"] = head_was
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return "%s" % [p]
	# and what a homestead player gets from the household: the chores they can put to a housemate
	var asks := rows.filter(func(r): return r.size() > 4 and String(r[4]) != "")
	print("  a day in Brackenford: %d chore rows, %d to ask a housemate; bed %s" % [rows.size(), asks.size(), pc.bed])
	return ""


func brackenford_the_away_card() -> String:
	var w := _brackenford()
	var pc := w.pc_entity()
	var since := w.time
	var hermit := Places.area(w, "hermitage")
	pc.pos = Villages.arrival_spot(w, "hermitage") if hermit.size != Vector2i.ZERO else pc.pos
	Sim.run(w, defs, 10 * Clock.HOUR)
	pc.pos = Villages.arrival_spot(w, "brackenford")
	var lines: PackedStringArray = AwaySummary.lines(w, defs, since)
	var text := "\n".join(lines)
	for chore in ["ate ", "kept the fire", "brought in", "Fine now", "The fire went out", "kept to themselves"]:   # 1.5 (home_again_short)
		if text.contains(chore):
			return "the away card tells of a chore (%s): %s" % [chore, text]
	if text.contains("Hale") or text.contains("Tamsin"):
		return "the away card is Brackenford's, not the homestead's: %s" % text
	if not text.contains("The stores have food"):
		return "the away card should count home's stores: %s" % text
	return ""


func brackenford_the_head_decides() -> String:
	var w := _brackenford()
	var pc := w.pc_entity()
	if Trouble.player_decides(w, defs, "brackenford"):
		return "a newcomer shouldn't head Brackenford"
	var pe = w.entities[int(w.place_ids["brackenford"])]
	pe.ai["head"] = pc.id
	if not Trouble.player_decides(w, defs, "brackenford"):
		return "heading Brackenford, the player decides for it"
	if Trouble.player_decides(w, defs, "homestead"):
		return "nor for the homestead, where they don't live"
	return ""


func brackenford_a_skip_follows_home() -> String:
	var w := _brackenford()
	var wren := w.pc_entity()
	Skip.begin(w, defs)
	var story := SkipStory.new()
	story.start(w, defs)
	if story.home != "brackenford":
		return "the skip's story should be Brackenford's: %s" % story.home
	var n := 0
	for e in w.living_people():
		if Places.home_id(w, e) == "brackenford":
			n += 1
	if int(story.tally.people) != n:
		return "the tally should count Brackenford's people: %d, %d" % [story.tally.people, n]
	Skip.run(w, defs, 20)
	story.pump(w, defs)
	Skip.finish(w, defs, 0)
	var pc := w.pc_entity()
	if pc == wren or not Places.area(w, "brackenford").has_point(pc.pos):
		return "after the skip the stranger should come to Brackenford: %s" % pc.pos
	return ""


# --- renaming -------------------------------------------------------------------------------

func renaming() -> String:
	var w := _world()
	var was := String(w.entities[w.homestead].name)
	# 0.96 (the designer: "the player could rename a village without being its head"): its head names it
	var hpe = w.entities[w.homestead]
	var housemate = null
	for id in w.entity_ids():
		var x = w.entities[id]
		if id != w.pc and x.kind == "person" and x.alive and Places.home_id(w, x) == "homestead":
			housemate = x
			break
	if housemate != null:
		hpe.ai["head"] = housemate.id
		if Commands.apply(w, defs, {"type": "rename_place", "place": "homestead", "name": "Oakby"}) == "":
			return "the player renamed the homestead while %s heads it" % housemate.name
	hpe.ai["head"] = w.pc
	for bad in [["x", "letters"], ["Brackenford", "already"], ["Harrowgate", "beyond"], ["Ash4", "letters"], [was, "already"]]:
		var why := Commands.apply(w, defs, {"type": "rename_place", "place": "homestead", "name": bad[0]})
		if not why.contains(String(bad[1])):
			return "'%s' should be refused (%s): '%s'" % [bad[0], bad[1], why]
	var orrin = _who(w, "Orrin")
	if Villages.rename(w, defs, orrin, "homestead", "Oakby") == "":
		return "Orrin isn't of the homestead: he can't rename it"
	if Commands.apply(w, defs, {"type": "rename_place", "place": "brackenford", "name": "Oakby"}) == "":
		return "the player can't rename Brackenford, where they don't live"
	w.entities[int(w.place_ids["brackenford"])].ai["head"] = orrin.id
	if Villages.rename(w, defs, orrin, "brackenford", "Oakby") != "" or Places.label(w, "brackenford") != "Oakby":
		return "Orrin, heading Brackenford, may rename it (parity): %s" % Places.label(w, "brackenford")
	var err := Commands.apply(w, defs, {"type": "rename_place", "place": "homestead", "name": "  ashford "})
	if err != "":
		return err
	if String(w.entities[w.homestead].name) != "Ashford" or Places.label(w, "homestead") != "Ashford" or String(w.map.place_at(w.map.spawn).label) != "Ashford":
		return "every place-namer should say Ashford"
	var ev := _events(w.events, "renamed")   # (0.82: a renaming is the event log's, not the history's)
	if ev.size() != 2 or String(ev[1].data.from) != was or String(ev[1].data.to) != "Ashford":
		return "the renamings should be in the history: %s" % [ev]
	var said := EventText.sentence(ev[1], w, defs)
	if not said.contains("Ashford") or not said.contains(was):
		return "the history says what it was and is: %s" % said
	var founded := EventText.sentence(_events(w.homestead_history, "founded")[0], w, defs)
	if not founded.contains("Ashford"):
		return "the founding is told by the name now: %s" % founded
	if not "\n".join(LifeStory.story(w, defs, w.pc)).contains("Ashford"):
		return "the player's story should say Ashford: %s" % "\n".join(LifeStory.story(w, defs, w.pc))
	print("  %s -> Ashford: \"%s\"" % [was, said])
	return ""


func renaming_survives_a_reload() -> String:
	var w := _world()
	w.entities[w.homestead].ai["head"] = w.pc   # (0.96: the head names it)
	Commands.apply(w, defs, {"type": "rename_place", "place": "homestead", "name": "Ashford"})
	var r := Codec.from_dict(Codec.to_dict(w, defs, "0.51.0"), defs)
	if r.error != "":
		return r.error
	var w2 = r.world
	if String(w2.entities[w2.homestead].name) != "Ashford" or Places.label(w2, "homestead") != "Ashford":
		return "the name should be kept: %s" % w2.entities[w2.homestead].name
	if not _events(w2.events, "place_named").is_empty():
		return "a named world isn't named again on load"
	return ""


func an_old_world_is_named_once_on_load() -> String:
	if fixtures == "":
		return "no --fixtures"
	var path := fixtures.path_join("v14_peoples.json")
	var r := Store.read_world_file(path, defs)
	if String(r.get("error", "")) != "" or r.get("world") == null:
		return "the fixture didn't load: %s" % r.get("error", "")
	var w = r.world
	var n := String(w.entities[w.homestead].name)
	if n.to_lower() == "the homestead" or Places.label(w, "homestead") != n:
		return "an older world's homestead should be named on load: %s" % n
	var named := _events(w.events, "place_named")   # (0.82: the event log's, not the history's)
	if named.size() != 1 or not EventText.sentence(named[0], w, defs).contains(n):
		return "the naming should be in the history, once: %s" % [named]
	var again = Store.read_world_file(path, defs).world
	if String(again.entities[again.homestead].name) != n:
		return "the same old world should get the same name"
	var w2 = Codec.from_dict(Codec.to_dict(w, defs, "0.51.0"), defs).world
	if String(w2.entities[w2.homestead].name) != n or _events(w2.events, "place_named").size() != 1:
		return "named once: a reload keeps the name and says nothing more"
	print("  v14: \"%s\"" % EventText.sentence(named[0], w, defs))
	if export_path != "" and FileAccess.file_exists(export_path):
		var ex: Dictionary = Store.read_world_file(export_path, defs)
		if ex.get("world") != null:
			var aw = ex.world
			var an := String(aw.entities[aw.homestead].name)
			print("  the player's world: the homestead is %s now; %s lives %s" % [an, aw.pc_entity().name, Places.label(aw, Places.home_id(aw, aw.pc_entity())) if Places.home_id(aw, aw.pc_entity()) != "" else "nowhere"])
			if an.to_lower() == "the homestead":
				return "The player's world should be named on load"
	return ""


# --- heirs ----------------------------------------------------------------------------------

func _kill_pc(w: World) -> void:
	var pc := w.pc_entity()
	pc.needs["water"] = 0.0
	pc.health = 0.5
	Sim.run(w, defs, Clock.HOUR)


func an_heir_from_another_household() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	Social.form(w, "friend", w.pc, orrin.id)
	_kill_pc(w)
	var names: Array = Succession.heirs(w, defs).map(func(e): return e.name)
	if names != ["Hale", "Tamsin", "Orrin", "Bree"]:
		return "the dead's own household first, then their friend's: %s" % [names]
	var err := Commands.apply(w, defs, {"type": "succeed", "heir": bree.id})
	if err != "":
		return err
	if w.pc != bree.id or Places.home_id(w, bree) != "brackenford":
		return "Bree, of Brackenford, takes over and lives on there"
	if Story.home_place(w) != "brackenford" or Villages.line_home(w) != "brackenford":
		return "the player's home is Brackenford now"
	# a world founded into Brackenford: its people first, then the household of the friend at the
	# homestead (Hale, and Tamsin who lives with him); nobody of Eastmere, which Wren has no tie to
	var b := _brackenford()
	_kill_pc(b)
	names = Succession.heirs(b, defs).map(func(e): return e.name)
	if names != ["Orrin", "Bree", "Hale", "Tamsin"]:
		return "Brackenford first, then Hale's household (a friend's): %s" % [names]
	# a tie to Eastmere brings its household in, after those
	var c := _brackenford()
	Social.form(c, "partner", c.pc, _who(c, "Wynn").id)
	_kill_pc(c)
	names = Succession.heirs(c, defs).map(func(e): return e.name)
	if names.size() != 7 or names.slice(0, 2) != ["Orrin", "Bree"] or not "Wynn" in names or not "Corbin" in names:
		return "a partner's household, Eastmere, may give an heir too: %s" % [names]
	return ""


func a_newcomer_comes_to_the_lines_village() -> String:
	var w := _brackenford()
	var err := Commands.apply(w, defs, {"type": "new_character"})
	if err != "":
		return err
	var pc := w.pc_entity()
	if not Places.area(w, "brackenford").has_point(pc.pos) or Places.home_id(w, pc) != "":
		return "a stranger comes to Brackenford, the line's home, with no place yet: %s" % pc.pos
	if Villages.line_home(w) != "brackenford":
		return "the line's home is the old character's while the new one has none"
	var d := _world()
	Commands.apply(d, defs, {"type": "new_character"})
	if d.pc_entity().pos != d.map.spawn:
		return "at the homestead, the stranger comes to the map's spawn as before"
	return ""


func founding_an_empty_village() -> String:
	var w := _world(5, {"start_place": "eastmere", "village_name": "Reedholt"}, false)
	var pc := w.pc_entity()
	if Places.home_id(w, pc) != "eastmere":
		return "the player should live at Eastmere"
	if Places.label(w, "eastmere") != "Reedholt":
		return "the start place takes the chosen name: %s" % Places.label(w, "eastmere")
	var founded := _events(w.homestead_history, "founded")
	if founded.size() != 1 or int(founded[0].who[1]) != int(w.place_ids["eastmere"]):
		return "a village nobody lives in is founded: %s" % [founded]
	var d = Trouble.decider(w, defs, "eastmere")
	if d == null or d.id != pc.id:
		return "its founder heads it"
	return ""
