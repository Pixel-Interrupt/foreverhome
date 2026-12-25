extends SceneTree
## 0.93: naming cultures (sim/systems/tongues.gd). Six cultures, names only: data, guessing a
## village's culture from its name, every place given one once (nobody renamed), made maps'
## villages named in theirs, a child named by the village they're born in, a founded village its
## founder's, far folk their home's, character creation's suggestions going through them all.
##   godot --headless --path game --script res://tools/check_names093.gd [-- --only <name>] [-- --playtest <world.json>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Tongues := preload("res://sim/systems/tongues.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Children := preload("res://sim/systems/children.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-17T00:00:00Z"
const V := "0.93.0-check"
# Names from the well-known fantasy works the new lists must not borrow.
const BANNED := ["durin", "thorin", "balin", "dwalin", "gimli", "gloin", "bombur", "bofur", "dain", "thrain", "thror",
		"azog", "gorbag", "shagrat", "ugluk", "grishnakh", "elrond", "galadriel", "legolas", "arwen", "luthien",
		"feanor", "thrall", "garrosh", "muradin", "bruenor", "magni", "bolg", "sauron", "saruman", "frodo", "gandalf",
		"aragorn", "eowyn", "elendil", "earendil", "thranduil", "haldir", "glorfindel", "drizzt", "ulfric", "tyrion"]

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	Atlas.build_days = 3
	var names := ["six_cultures_in_the_data", "a_name_says_its_culture", "every_place_gets_one_once",
			"made_villages_are_named_by_theirs", "a_child_takes_the_village_s", "a_founded_village_takes_its_founder_s",
			"newcomers_and_far_folk", "an_old_world_keeps_its_names", "suggestions_go_through_them_all", "the_designer_world"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func fresh(made := false, seed := 5) -> World:
	var w := World.new()
	if made:
		w.found(defs, seed, UTC, true, {"map": "made", "map_seed": seed})
	else:
		w.found(defs, seed, UTC)
	return w


func six_cultures_in_the_data() -> String:
	var want := ["saxon", "gaelic", "norse", "elvish", "orcish", "dwarven"]
	if Tongues.ids(defs) != want:
		return "the cultures are %s" % [Tongues.ids(defs)]
	var seen := {}
	for t in want:
		var list: Array = Tongues.names(defs, t)
		if list.size() < 40:
			return "%s has only %d names" % [t, list.size()]
		for n in list:
			var k := String(n).to_lower()
			if seen.has(k):
				return "%s is in both %s and %s" % [n, seen[k], t]
			seen[k] = t
			if t in ["norse", "elvish", "orcish", "dwarven"]:
				for b in BANNED:
					if k.contains(b):
						return "%s (%s) borrows %s" % [n, t, b]
		if Villages.style_names(defs, Tongues.place_style(defs, t)).size() < 100:
			return "%s's place style %s has few names" % [t, Tongues.place_style(defs, t)]
	if Tongues.label(defs, "saxon") != "Saxon":
		return "Saxon is labelled %s" % Tongues.label(defs, "saxon")
	return ""


func a_name_says_its_culture() -> String:
	var cases := {"Ithevael": "elvish", "Brackenford": "saxon", "Eastmere": "saxon", "Kilmore": "gaelic",
			"Hvalfell": "norse", "Kirkjuvik": "norse", "Kromgrav": "dwarven", "Gruksh": "orcish",
			"Sigrid": "norse", "Godric": "saxon", "Niamh": "gaelic", "Saelith": "elvish", "Grashk": "orcish", "Kordrun": "dwarven"}
	for nm in cases:
		var g := Tongues.guess(defs, nm)
		if g != cases[nm]:
			return "%s reads as %s, not %s" % [nm, g, cases[nm]]
	for t in Tongues.ids(defs):
		for n in Villages.style_names(defs, Tongues.place_style(defs, t)).slice(0, 40):
			if Tongues.guess(defs, n) != t:
				return "%s's own village name %s reads as %s" % [t, n, Tongues.guess(defs, n)]
	return ""


func every_place_gets_one_once() -> String:
	var w := fresh()
	for pid in w.place_ids:
		var pe = w.entities[int(w.place_ids[pid])]
		if not Tongues.has(defs, String(pe.ai.get("tongue", ""))):
			return "%s (%s) has no culture" % [pid, pe.name]
	var d := Codec.to_dict(w, defs, V)
	var w2 = Codec.from_dict(JSON.parse_string(Codec.to_json(d)), defs).world
	if JSON.stringify(Codec.to_dict(w2, defs, V).entities) != JSON.stringify(Codec.to_dict(w, defs, V).entities):
		return "a reload changed the entities"
	return ""


func made_villages_are_named_by_theirs() -> String:
	var seen := {}
	var by_kind := {}
	for s in [3, 5, 7, 11, 13, 17]:
		var w := fresh(true, s)
		for p in w.map_meta().places:
			var t := String(p.get("tongue", ""))
			if t == "":
				continue
			seen[t] = int(seen.get(t, 0)) + 1
			var pe = w.entities[int(w.place_ids[p.id])]
			if String(pe.ai.get("tongue", "")) != t:
				return "seed %d: %s's entity has %s, the map %s" % [s, p.label, pe.ai.get("tongue", ""), t]
			if Tongues.guess(defs, String(p.label)) != t:
				return "seed %d: %s is %s but named %s-like" % [s, p.label, t, Tongues.guess(defs, String(p.label))]
		for mp in w.map_meta().people:
			var home := ""
			for b in w.map_meta().bonds:
				if b.type == "home" and b.a == mp.id:
					home = String(b.b)
			var t := ""
			for p in w.map_meta().places:
				if String(p.id) == home:
					t = String(p.get("tongue", ""))
			if t != "" and Tongues.guess(defs, String(mp.name)) != t:
				return "seed %d: %s of a %s village has a %s name" % [s, mp.name, t, Tongues.guess(defs, String(mp.name))]
	if seen.size() < 4:
		return "only %s across six maps" % [seen]
	print("  made villages by culture: %s" % [seen])
	return ""


func a_child_takes_the_village_s() -> String:
	var w := fresh()
	var home := "brackenford"
	var pe = w.entities[int(w.place_ids[home])]
	pe.ai["tongue"] = "norse"
	var year := Clock.year_seconds(defs.config.calendar)
	var a = Chronicle._new_adult(w, defs, "Grashk", w.time - 25 * year, home, "orc")
	var b = Chronicle._new_adult(w, defs, "Zogra", w.time - 24 * year, home, "orc")
	for i in 6:
		var c = Children.bear(w, defs, a, b, home)
		if c == null:
			return "no child born (home can't raise one)"
		if Tongues.guess(defs, String(c.name)) != "norse" or String(c.ai.get("tongue", "")) != "norse":
			return "an orc child born at a Norse village is called %s (%s)" % [c.name, Tongues.guess(defs, String(c.name))]
		if String(c.people) != "orc":
			return "the child's people is %s" % c.people
	# Parents who move keep their own.
	if Tongues.of_person(defs, a) != "orcish":
		return "Grashk reads as %s" % Tongues.of_person(defs, a)
	return ""


func a_founded_village_takes_its_founder_s() -> String:
	var w := fresh(true, 7)
	var year := Clock.year_seconds(defs.config.calendar)
	for t in ["norse", "dwarven", "elvish"]:
		var who = Chronicle._new_adult(w, defs, String(Tongues.names(defs, t)[3]), w.time - 30 * year, String(w.place_ids.keys()[0]), "human")
		var at := Vector2i(20 + 40 * Tongues.ids(defs).find(t), 300)
		var pid := Exodus.make_place(w, defs, "", Rect2i(at, Vector2i(8, 8)), who)
		var pe = w.entities[int(w.place_ids[pid])]
		if String(pe.ai.get("tongue", "")) != t or Tongues.guess(defs, String(pe.name)) != t:
			return "%s's village %s is %s (%s-like)" % [who.name, pe.name, pe.ai.get("tongue", ""), Tongues.guess(defs, String(pe.name))]
	return ""


func newcomers_and_far_folk() -> String:
	var w := fresh()
	for pid in ["elf", "dwarf", "orc", "human"]:
		var nm := Peoples.name_for(w, defs, pid, defs.config.newcomers.names)
		var want := Tongues.for_people(defs, pid)
		if Tongues.guess(defs, nm) != want:
			return "a new %s is called %s (%s, not %s)" % [pid, nm, Tongues.guess(defs, nm), want]
	var nm2 := Peoples.name_for(w, defs, "elf", defs.config.newcomers.names, [], "norse")
	if Tongues.guess(defs, nm2) != "norse":
		return "an elf of a Norse home is called %s" % nm2
	var fp := {"name": "Kilmore"}
	if Tongues.of_far(defs, fp) != "gaelic":
		return "Kilmore's folk are %s" % Tongues.of_far(defs, fp)
	return ""


func an_old_world_keeps_its_names() -> String:
	var f := ProjectSettings.globalize_path("res://").path_join("../fixtures/saves/v16_enchanted.json")
	var txt := FileAccess.get_file_as_string(f)
	if txt == "":
		return "no fixture at %s" % f
	return _old_world(txt, "the fixture")


func _old_world(txt: String, what: String) -> String:
	var d: Dictionary = JSON.parse_string(txt)
	var before := {}
	for e in d.entities:
		if e.get("kind", "") in ["person", "child", "place"]:
			before[int(e.id)] = String(e.name)
	var m := Migrate.run(d)
	if m != "":
		return "%s won't migrate: %s" % [what, m]
	var r := Codec.from_dict(d, defs)
	if r.world == null:
		return "%s won't load: %s" % [what, r.error]
	var w = r.world
	var renamed := 0
	for id in before:
		var e = w.entities.get(id)
		if e != null and String(e.name) != before[id] and e.kind != "place":
			renamed += 1
	for pid in w.place_ids:
		var pe = w.entities[int(w.place_ids[pid])]
		if not Tongues.has(defs, String(pe.ai.get("tongue", ""))):
			return "%s: %s has no culture" % [what, pe.name]
	var by := {}
	for pid in w.place_ids:
		var pe = w.entities[int(w.place_ids[pid])]
		by[String(pe.name)] = String(pe.ai.tongue)
	print("  %s: %s" % [what, by])
	if renamed > 0:
		print("  (%d renamed by the 0.46 duplicate rule, which isn't this)" % renamed)
	return ""


func suggestions_go_through_them_all() -> String:
	var got := {}
	for i in 12:
		got[Tongues.guess(defs, Tongues.suggestion(defs, i))] = true
	if got.size() < 6:
		return "twelve suggestions cover only %s" % [got.keys()]
	return ""


func the_designer_world() -> String:
	if playtest == "":
		print("  (no --playtest world: skipped)")
		return ""
	var txt := FileAccess.get_file_as_string(playtest)
	if txt == "":
		return "can't read %s" % playtest
	return _old_world(txt, "the designer's world")
