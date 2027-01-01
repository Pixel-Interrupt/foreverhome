extends SceneTree
## 0.51: a new world's choices reach the world (World.found's `opts.pc`: `_apply_pc_opts`), and
## nothing else changes: no opts founds the world as before, and the seed alone decides the
## world whoever is chosen. tests/test_newworld051.py runs it (with ui_newworld051_check.gd).
##   godot --headless --path game --script res://tools/check_newworld051.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const SkillSplit := preload("res://sim/systems/skill_split.gd")

const UTC := "2026-01-01T00:00:00Z"
const ELF := {"name": "Ysolde", "people": "elf", "colour": "#8A4F4A", "hair": "plaits:#e8dca0", "skin": 2, "aim": {"id": "magic"}}

var defs: Defs
const DEFAULT := [
	"no_opts_founds_as_before", "the_player_is_who_was_chosen", "a_people_is_theirs_alone",
	"a_craft_to_master", "what_isnt_known_is_left_as_it_comes", "the_seed_decides_the_world",
	"the_choice_is_saved", "the_world_runs_and_holds", "names_are_cleaned",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var names: Array = DEFAULT.duplicate()
	if only.size() > 0 and only[0] == "--only":
		names = only.slice(1)
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(seed := 7, opts := {}, with_people := true) -> World:
	var w := World.new()
	if opts.is_empty():
		w.found(defs, seed, UTC, with_people)
	else:
		w.found(defs, seed, UTC, with_people, opts)
	w._defs = defs
	return w


func _text(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "check")
	d.erase("saved_at_utc")   # (the wall clock: two foundings on a loaded machine can straddle a second)
	return Codec.to_json(d)


# --- the checks ------------------------------------------------------------------------------

func no_opts_founds_as_before() -> String:
	var a := World.new()
	a.found(defs, 11, UTC)
	var b := _world(11, {})
	var c := World.new()
	c.found(defs, 11, UTC, true, {"pc": {}, "start_place": "", "village_name": ""})
	if _text(a) != _text(b) or _text(a) != _text(c):
		return "a world founded with empty opts differs from one founded without"
	var pc := a.pc_entity()
	if pc.name != String(defs.config.start.pc_name) or pc.ai.has("look") or pc.ai.has("aim") or String(pc.colour) != "":
		return "the default player changed: %s %s" % [pc.name, pc.ai]
	return ""


func the_player_is_who_was_chosen() -> String:
	var w := _world(7, {"pc": ELF})
	var pc := w.pc_entity()
	if pc.name != "Ysolde":
		return "name %s" % pc.name
	if String(pc.people) != "elf":
		return "people %s" % pc.people
	var look: Dictionary = pc.ai.get("look", {})
	if String(look.get("tunic", "")) != "8a4f4a" or String(look.get("hair", "")) != "plaits:#e8dca0" or int(look.get("skin", -1)) != 2:
		return "look %s" % [look]
	if String(pc.colour) != "#8a4f4a":
		return "colour %s" % pc.colour
	var aim: Dictionary = Purpose.goal_of(pc)
	if String(aim.get("id", "")) != "magic" or int(aim.get("since", -1)) != w.time:
		return "aim %s" % [aim]
	var set := false
	for ev in w.events:
		if ev.kind == "goal_set" and pc.id in ev.who and String(ev.data.goal) == "magic":
			set = true
	if not set:
		return "no goal_set event, as set_goal records"
	# The founding story still names them.
	for ev in w.events:
		if ev.kind == "founded" and not pc.id in ev.who:
			return "the founding doesn't name the player"
	return ""


## An elf is made one through Peoples.become on the start's own build: the default people's
## offsets are not left over, nor counted twice.
func a_people_is_theirs_alone() -> String:
	var start: Dictionary = defs.config.start
	for pid in defs.ids("peoples"):
		var w := _world(7, {"pc": {"people": pid}})
		var pc := w.pc_entity()
		var d: Dictionary = defs.get_def("peoples", pid)
		if String(pc.people) != pid:
			return "%s: people %s" % [pid, pc.people]
		for a in ["strength", "dexterity", "willpower"]:
			var want := maxi(1, 10 + int(d.get("attributes", {}).get(a, 0)))
			if int(pc.attributes[a]) != want:
				return "%s: %s %d, want %d" % [pid, a, int(pc.attributes[a]), want]
		for sk in defs.ids("skills"):
			var want := float(start.skills.get(sk, 0.0)) + float(d.get("skills", {}).get(sk, 0.0))
			if SkillSplit.EVERYONES.has(sk) and want == 0.0:   # 1.6: everyone has the gathering skills, at least at the start of them
				want = SkillSplit.LEAST
				for from in SkillSplit.EVERYONES[sk]:
					want = maxf(want, float(start.skills.get(from, 0.0)) + float(d.get("skills", {}).get(from, 0.0)))
			if absf(float(pc.skills.get(sk, 0.0)) - want) > 1e-6:
				return "%s: %s %.2f, want %.2f" % [pid, sk, float(pc.skills.get(sk, 0.0)), want]
		var hp := int(defs.config.combat.base_hp) + int(d.get("hp", 0))
		if pc.hp_max != hp or pc.hp != hp:
			return "%s: hp %d/%d, want %d" % [pid, pc.hp, pc.hp_max, hp]
		var people_mods := pc.modifiers.filter(func(m): return String(m.get("source", "")).begins_with(Peoples.SOURCE))
		var want_mods := 0
		for n in d.get("need_rates", {}):
			if float(d.need_rates[n]) != 1.0:
				want_mods += 1
		if people_mods.size() != want_mods:
			return "%s: %d people modifiers, want %d" % [pid, people_mods.size(), want_mods]
		# The same as anyone of that people made the ordinary way (become once on a fresh build).
		var other := _world(7)
		var fresh := other.pc_entity()
		fresh.attributes = {"strength": 10, "dexterity": 10, "willpower": 10}
		fresh.skills = {}
		for sk in start.skills:
			fresh.skills[sk] = float(start.skills[sk])
		fresh.hp_max = 0
		fresh.people = ""
		fresh.modifiers = []
		Peoples.become(defs, fresh, pid)
		SkillSplit.give(defs, fresh)   # 1.6: with the gathering skills everyone has
		if fresh.attributes != pc.attributes or fresh.skills != pc.skills or fresh.hp_max != pc.hp_max or fresh.modifiers != pc.modifiers:
			return "%s: not as Peoples.become makes one" % pid
	return ""


func a_craft_to_master() -> String:
	var w := _world(7, {"pc": {"aim": {"id": "master_craft"}}})
	var aim: Dictionary = Purpose.goal_of(w.pc_entity())
	if String(aim.get("id", "")) != "master_craft" or String(aim.get("skill", "")) != Purpose.best_skill(w.pc_entity()):
		return "no skill named: %s (best %s)" % [aim, Purpose.best_skill(w.pc_entity())]
	w = _world(7, {"pc": {"aim": {"id": "master_craft", "skill": "smithing"}}})
	aim = Purpose.goal_of(w.pc_entity())
	if String(aim.get("skill", "")) != "smithing":
		return "smithing chosen: %s" % [aim]
	w = _world(7, {"pc": {"aim": "friends"}})
	aim = Purpose.goal_of(w.pc_entity())
	if String(aim.get("id", "")) != "friends" or String(aim.get("skill", "")) != "":
		return "a goal by id alone: %s" % [aim]
	# Taken up like the Character sheet's choice: progress reads it, and it can be changed after.
	if Purpose.progress(w, defs, w.pc_entity(), aim) < 0.0:
		return "no progress for it"
	var err := Commands.apply(w, defs, {"type": "set_goal", "goal": "partner"})
	if err != "" or String(Purpose.goal_of(w.pc_entity()).get("id", "")) != "partner":
		return "set_goal after: %s" % err
	return ""


func what_isnt_known_is_left_as_it_comes() -> String:
	var w := _world(7, {"pc": {"name": " \t ", "people": "wyvern", "colour": "not a colour", "aim": {"id": "fly"}, "hair": ""}})
	var pc := w.pc_entity()
	if pc.name != String(defs.config.start.pc_name):
		return "name %s" % pc.name
	if String(pc.people) != Peoples.default_id(defs):
		return "people %s" % pc.people
	if pc.ai.has("aim") or pc.ai.has("look") or String(pc.colour) != "":
		return "kept %s / %s" % [pc.ai, pc.colour]
	return ""


## Whoever is chosen, the seed alone decides the world: the same draws, the same places, the
## same people and the world beyond.
func the_seed_decides_the_world() -> String:
	var a := _world(23)
	var b := _world(23, {"pc": ELF})
	# (merged with 0.51's villages: starting elsewhere, or naming the start, changes those places
	# and the household that takes you in, but never the world's draws or the world beyond)
	var b2 := _world(23, {"pc": ELF, "start_place": "brackenford", "village_name": "Thornwick"})
	if a.rng.state != b2.rng.state or JSON.stringify(a.far) != JSON.stringify(b2.far):
		return "where you start drew on the world's rng, or moved the world beyond"
	if a.world_seed != 23 or b.world_seed != 23:
		return "seed %d / %d" % [a.world_seed, b.world_seed]
	if a.rng.state != b.rng.state:
		return "the choice drew on the world's rng"
	if a.next_id != b.next_id or JSON.stringify(a.far) != JSON.stringify(b.far) or JSON.stringify(a.structures) != JSON.stringify(b.structures):
		return "the places or the world beyond differ"
	var da: Dictionary = Codec.to_dict(a, defs, "check")
	var db: Dictionary = Codec.to_dict(b, defs, "check")
	var ea: Array = da.entities.filter(func(e): return int(e.id) != a.pc)
	var eb: Array = db.entities.filter(func(e): return int(e.id) != b.pc)
	if JSON.stringify(ea) != JSON.stringify(eb):
		return "someone other than the player differs"
	var c := _world(24, {"pc": ELF})
	if c.rng.state == b.rng.state:
		return "another seed is the same world"
	return ""


func the_choice_is_saved() -> String:
	var w := _world(7, {"pc": ELF})
	var back: Dictionary = Codec.from_dict(JSON.parse_string(_text(w)), defs)
	if back.world == null:
		return "didn't load: %s" % back.error
	var pc = back.world.pc_entity()
	if pc.name != "Ysolde" or String(pc.people) != "elf" or String(pc.colour) != "#8a4f4a":
		return "loaded as %s %s %s" % [pc.name, pc.people, pc.colour]
	if JSON.stringify(pc.ai.get("look", {})) != JSON.stringify(w.pc_entity().ai.look) or String(Purpose.goal_of(pc).get("id", "")) != "magic":
		return "look or aim lost: %s" % [pc.ai]
	if _text(back.world) != _text(w):
		return "a reload is not the same world"
	var dir := OS.get_user_data_dir().path_join("check_newworld051")
	var store := Store.new(dir)
	if store.save(w, defs, "check") != OK:
		return "couldn't save"
	var r: Dictionary = Store.new(dir).load_world(defs)
	if r.world == null or r.world.pc_entity().name != "Ysolde" or r.world.world_seed != 7:
		return "the saved file: %s" % r.get("fatal", "")
	return ""


func the_world_runs_and_holds() -> String:
	var w := _world(7, {"pc": ELF})
	w.checks = true
	var bad := Invariants.check(w, defs)
	if not bad.is_empty():
		return "at founding: %s" % "; ".join(bad)
	for i in 6:
		var err := Commands.apply(w, defs, {"type": "advance", "seconds": Clock.HOUR})
		if err != "":
			return "advance: %s" % err
	bad = Invariants.check(w, defs)
	if not bad.is_empty():
		return "after six hours: %s" % "; ".join(bad)
	if not w.pc_entity().alive or w.pc_entity().name != "Ysolde":
		return "the player after six hours: %s" % w.pc_entity().name
	return ""


func names_are_cleaned() -> String:
	var cases := {"  Ann  ": "Ann", "A\tB": "AB", "Mary   Ann": "Mary Ann", "": "", "   ": "",
		"Abcdefghijklmnopqrstuvwxyz": "Abcdefghijklmnopqrst"}
	for k in cases:
		if World.clean_name(k) != cases[k]:
			return "%s -> %s" % [JSON.stringify(k), World.clean_name(k)]
	var w := _world(7, {"pc": {"name": "  Ysolde\n of the Fen  "}})
	if w.pc_entity().name != "Ysolde of the Fen":
		return "founded as %s" % JSON.stringify(w.pc_entity().name)
	return ""
