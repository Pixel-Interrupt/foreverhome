extends SceneTree
## 1.1, two asks about skills (tests/test_skills110.py runs it).
##
## social_minigame (the designer: "A practice minigame for Social (it has none)"):
## - social_has_a_practice_game: Social has a game (view/minigames.gd `talk`), so the lesson's
##   Practise offers it (main shows Practise for any skill `Minigames.has_game` knows) and the dream
##   no longer passes Social over for a lesson; a chat still counts as practising in a Social lesson.
##   The game itself is played through in check_minigames; the button on the real screen in
##   ui_skills110_check.
##
## every_skill_practicable (the designer: "Every skill has at least one thing a beginner can do with it
## to practise and be useful: medicine a default recipe (berry cordial), smithing brings smelting iron
## with it, and so on for every skill"):
## - every_skill_has_a_beginners_thing: every skill in the data has a beginner's thing (`BEGINNER`;
##   a new skill fails until it is given one). For a skill practised by a process: the process is that
##   skill's, a fresh player who knows only what everyone knows can do it (Knowledge.can_make), at a
##   beginner's level (0, or 1 just taught for a taught skill: Sim.lesson sets 1), no lore; its inputs
##   are at hand (each made by a gathering or a recipe everyone knows, or in the village's stores from
##   the start); and done once at the right spot, in season, it makes its outputs and the skill grows.
##   For the skills with no process: a chat (social), working out a spell by a fire (magic), and a
##   blow at a deer with a club or a sling, both made by everyone (melee, ranged).
## - a_taught_healer_brews_a_cordial / a_taught_smith_smelts_iron / a_new_scribe_makes_ink: the three
##   that had nothing before, named for the ledger.
##   godot --headless --path game --script res://tools/check_skills110.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Work := preload("res://sim/systems/work.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Dreaming := preload("res://sim/systems/dreaming.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Minigames := preload("res://view/minigames.gd")

## skill -> its beginner's thing. `pid`: the process; `at`: where it is done ("tag:<terrain tag>", a
## lit "campfire" or "forge", or a "field"); `season`: the season's index it is done in (0 spring,
## 1 summer); `give`: what the beginner carries (at hand: checked). `way`: the skills with no process.
const BEGINNER := {
	"foraging": {"pid": "forage_berries", "at": "tag:berries", "season": 1},
	"cooking": {"pid": "cook_fish", "at": "campfire", "give": {"raw_fish": 1}},
	"forestry": {"pid": "chop_firewood", "at": "tag:forest"},
	"mining": {"pid": "quarry_stone", "at": "tag:rock"},
	"fishing": {"pid": "catch_fish", "at": "tag:water", "season": 1},
	"construction": {"way": "build"},
	"crafting": {"pid": "make_club", "give": {"poles": 1}},
	"hunting": {"pid": "set_snare", "at": "on:meadow", "season": 1, "give": {"snare": 1}},
	"farming": {"pid": "sow_barley", "at": "field", "season": 0, "give": {"barley_seed": 4}},
	"animal_handling": {"way": "milk"},
	"medicine": {"pid": "brew_berry_cordial", "at": "campfire", "give": {"berries": 4, "water": 1}},
	"smithing": {"pid": "smelt_iron", "at": "forge", "give": {"iron_ore": 2, "charcoal": 2}},
	"calligraphy": {"pid": "make_ink", "at": "campfire", "give": {"berries": 4}},
	"oaksinging": {"pid": "sing_stump", "at": "stump", "season": 1},
	"social": {"way": "chat"},
	"magic": {"way": "experiment"},
	"melee": {"way": "blow", "weapon": "club", "maker": "make_club", "method": "melee", "near": 1},
	"ranged": {"way": "blow", "weapon": "sling", "maker": "make_sling", "method": "ranged", "near": 3},
}

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["social_has_a_practice_game", "every_skill_has_a_beginners_thing",
			"a_taught_healer_brews_a_cordial", "a_taught_smith_smelts_iron", "a_new_scribe_makes_ink"]:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _season(w: World, index: int, day_in := 2, hour := 10) -> void:
	var cal: Dictionary = defs.config.calendar
	w.time = (index * int(cal.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _give(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


## Runs time, keeping the player well (their needs aren't what's checked).
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		pc.health = 100.0
		seconds -= s


## Empties a pack through the ledger.
func _empty(w: World, e) -> void:
	for st in e.inventory:
		w.ledger_change(String(st.item), -int(st.qty))
	e.inventory.clear()


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


## The player as a beginner in `sk`: knowing only what everyone knows, at 0 in the skill (1 in a
## taught one, as a lesson leaves it), the pack empty.
func _beginner(w: World, sk: String):
	var pc = w.pc_entity()
	pc.ai.erase(Knowledge.RECIPES)
	_empty(w, pc)
	pc.action = null
	var taught: bool = bool(defs.get_def("skills", sk).get("taught_gated", false))
	if taught:
		pc.skills[sk] = 1.0
	else:
		pc.skills.erase(sk)
	pc.learning.erase(sk)
	return pc


## A free tile within `r` of `from` that `ok` accepts, nearest first (by rings).
func _find(w: World, from: Vector2i, r: int, ok: Callable) -> Vector2i:
	for d in r:
		for dx in range(-d, d + 1):
			for dy in [-d, d] if absi(dx) != d else range(-d, d + 1):
				var p := from + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null and ok.call(p):
					return p
	return Vector2i(-1, -1)


func _beside_tag(w: World, tag: String) -> Vector2i:
	return _find(w, w.map.spawn, 160, func(p: Vector2i) -> bool:
		for o in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if w.map.in_bounds(p + o) and w.map.has_tag(p + o, tag):
				return true
		return false)


## An item is at hand for a beginner: made by a gathering, or a recipe everyone knows, that isn't
## of a taught skill; or kept in the player's village's stores from the start.
func _at_hand(w: World, pc, item: String) -> bool:
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if bool(d.get("requires", {}).get("taught", false)) or d.get("requires", {}).has("lore"):
			continue
		if not Knowledge.can_make(defs, pc, String(pid)):
			continue
		for o in d.get("outputs", []):
			if String(o.item) == item:
				return true
	var home: Rect2i = Places.area(w, "homestead").grow(4)
	for s in w.structures:
		if s.has("storage") and home.has_point(Vector2i(s.pos[0], s.pos[1])) and Inventory.count(s.storage, item) > 0:
			return true
	return false


## Does the beginner's thing for a process skill. "" when it works, else why not.
func _do_process(sk: String, b: Dictionary) -> String:
	var pid := String(b.pid)
	var d: Dictionary = defs.get_def("processes", pid)
	if d.is_empty():
		return "no process %s" % pid
	if String(d.get("skill", "")) != sk:
		return "%s practises %s, not %s" % [pid, d.get("skill", "nothing"), sk]
	var w := _world()
	_season(w, int(b.get("season", 1)))
	var pc = _beginner(w, sk)
	var level := float(pc.skills.get(sk, 0.0))
	if not Knowledge.can_make(defs, pc, pid):
		return "a beginner doesn't know how to %s (a recipe to be learned)" % String(d.label).to_lower()
	var req: Dictionary = d.get("requires", {})
	if req.has("lore"):
		return "%s needs a lore" % pid
	if float(req.get("skill_level", 0.0)) > level:
		return "%s needs %s %s; a beginner has %s" % [pid, sk, req.skill_level, level]
	var give: Dictionary = b.get("give", {})
	for it in give:
		if not _at_hand(w, pc, String(it)):
			return "%s isn't at hand for a beginner" % it
	# the spot
	var at := String(b.get("at", ""))
	var spot: Vector2i = w.map.spawn
	if at.begins_with("tag:"):
		spot = _beside_tag(w, at.substr(4))
	elif at.begins_with("on:"):
		spot = _find(w, w.map.spawn, 160, func(p: Vector2i) -> bool: return w.map.has_tag(p, at.substr(3)))
	elif at == "campfire" or at == "forge" or at == "field":
		var fp: Array = defs.get_def("structures", at).get("footprint", [1, 1])
		var where := _find(w, w.map.spawn + Vector2i(4, 4), 40, func(p: Vector2i) -> bool:
			for x in int(fp[0]) + 2:
				for y in int(fp[1]) + 2:
					var q := p + Vector2i(x - 1, y - 1)
					if not w.map.walkable(q) or w.structure_at(q) != null:
						return false
			return true)
		var s := w.add_structure(defs, at, where, 24.0)
		if at == "field":
			s["crop"] = {}
		spot = Places.beside(w, defs, s, where)
	elif at == "stump":   # (oaksinging: a stump where a tree was felled)
		var tree := _beside_tag(w, "forest")
		pc.pos = tree
		_give(w, pc.inventory, "axe", 1)
		var cut := Commands.apply(w, defs, {"type": "work", "process": "fell_timber", "repeat": false})
		if cut != "":
			return "felling a tree for its stump: %s" % cut
		_run(w, Work.labour_seconds(defs, pc, "fell_timber") + Clock.MINUTE)
		_empty(w, pc)
		spot = pc.pos
	if spot.x < 0:
		return "no spot for %s near the start" % pid
	pc.pos = spot
	pc.action = null
	Tiers.update(w, defs)
	for it in give:
		_give(w, pc.inventory, String(it), int(give[it]))
	var why: String = Work.check(w, defs, pc, pid).why
	if why != "":
		return "a beginner at %s can't %s: %s" % [at if at != "" else "the start", String(d.label).to_lower(), why]
	var before := {}
	for o in d.get("outputs", []):
		before[String(o.item)] = Inventory.count(pc.inventory, String(o.item))
	var err := Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false})
	if err != "":
		return "%s: %s" % [pid, err]
	_run(w, Work.labour_seconds(defs, pc, pid) + 2 * Clock.MINUTE)
	var made := false
	for o in d.get("outputs", []):
		made = made or Inventory.count(pc.inventory, String(o.item)) > int(before[String(o.item)])
		for st in w.structures:   # (a full pack, or work that lays it down: a pile at their feet)
			if st.has("storage") and Vector2i(st.pos[0], st.pos[1]).distance_to(pc.pos) <= 1.5 and Inventory.count(st.storage, String(o.item)) > 0:
				made = true
	if d.get("outputs", []).is_empty():   # sowing, singing: the work's own mark
		made = w.events.any(func(ev): return pc.id in ev.who and ev.kind in ["made", "sowed", "sown", "planted", "sang", "worked"]) or float(pc.skills.get(sk, 0.0)) > level
	if not made:
		return "%s made nothing: %s" % [pid, pc.inventory]
	if float(pc.skills.get(sk, 0.0)) <= level:
		return "%s taught a beginner no %s (%s)" % [pid, sk, pc.skills.get(sk, 0.0)]
	return _problems(w)


func _do_way(sk: String, b: Dictionary) -> String:
	var w := _world()
	_season(w, 1, 2, 10)
	var pc = _beginner(w, sk)
	var level := float(pc.skills.get(sk, 0.0))
	match String(b.way):
		"chat":
			var o = null
			for e in w.living_people():
				if e != pc and e.kind == "person" and e.pos != null and e.tier == 1:
					o = e
					break
			if o == null:
				return "nobody to chat with"
			pc.pos = _find(w, o.pos, 6, func(_p): return true)
			o.action = null
			Tiers.update(w, defs)
			var err := Commands.apply(w, defs, {"type": "ask", "of": o.id, "request": "chat"})
			if err != "":
				return "a chat: %s" % err
			_run(w, Clock.HOUR)
		"build":   # 1.6: chopping wood is forestry's: a torch stood up, from a pole and thatch
			_give(w, pc.inventory, "poles", 1)
			_give(w, pc.inventory, "thatch", 2)
			var at := _find(w, pc.pos + Vector2i(1, 0), 10, func(p: Vector2i) -> bool: return w.structure_at(p) == null)
			pc.pos = _find(w, at + Vector2i(1, 0), 3, func(p: Vector2i) -> bool: return p != at and w.structure_at(p) == null)
			var err := Commands.apply(w, defs, {"type": "place_plan", "structure": "standing_torch", "x": at.x, "y": at.y})
			if err == "":
				err = Commands.apply(w, defs, {"type": "build"})
			if err != "":
				return "a torch stood up: %s" % err
			_run(w, 2 * Clock.HOUR)
		"milk":   # 1.6: cutting hay is farming's: one of the goats at home, milked
			var goat = null
			for id in w.entity_ids():
				var a = w.entities[id]
				if a.kind == "animal" and a.alive and String(a.animal) == "goat" and a.pos != null and Places.home_id(w, a) == Places.home_id(w, pc):
					goat = a
					break
			if goat == null:
				goat = load("res://sim/systems/livestock.gd").keep(w, defs, "goat", Places.home_id(w, pc), _find(w, pc.pos + Vector2i(2, 0), 6, func(_p): return true))
			pc.pos = _find(w, goat.pos + Vector2i(1, 0), 3, func(_p): return true)
			goat.needs["food"] = 100.0
			var err := Commands.apply(w, defs, {"type": "work", "process": "milk_goat", "repeat": false})
			if err != "":
				return "milking: %s" % err
			var by: Vector2i = goat.pos
			for i in 40:   # (a loose goat, held there)
				_run(w, Clock.MINUTE)
				goat.pos = by
				goat.action = null
		"experiment":
			var fire := w.add_structure(defs, "campfire", _find(w, w.map.spawn + Vector2i(4, 4), 40, func(p): return true), 24.0)
			pc.pos = Places.beside(w, defs, fire, Vector2i(fire.pos[0], fire.pos[1]))
			pc.spells.clear()
			Tiers.update(w, defs)
			var why := Magic.experiment_open_refusal(w, defs, pc)
			if why != "":
				return "someone just taught magic can't work out a spell by a fire: %s" % why
			var err := Commands.apply(w, defs, {"type": "experiment"})
			if err != "":
				return "experiment: %s" % err
			_run(w, 5 * Clock.HOUR)
		"blow":
			if not Knowledge.can_make(defs, pc, String(b.maker)) or String(defs.get_def("processes", String(b.maker)).get("recipe", "")) != "default":
				return "a %s isn't something everyone can make" % b.weapon
			pc.pos = _find(w, Vector2i(120, 170), 10, func(_p): return true)
			Tiers.update(w, defs)
			_give(w, pc.inventory, String(b.weapon), 1)
			pc.hp_max = 40
			pc.hp = 40
			var deer = Animals.spawn_at(w, defs, "deer", _find(w, pc.pos + Vector2i(int(b.near), 0), 3, func(_p): return true))
			Commands.apply(w, defs, {"type": "stance", "intent": "aggressive", "method": String(b.method)})
			var err := Commands.apply(w, defs, {"type": "attack", "target": deer.id})
			if err != "":
				return "attack: %s" % err
			for i in 240:
				Sim.step(w, defs)
				if float(pc.skills.get(sk, 0.0)) > level:
					break
	if float(pc.skills.get(sk, 0.0)) <= level:
		return "a beginner's %s taught no %s" % [b.way, sk]
	return _problems(w)


# --- scenarios ---------------------------------------------------------------------------------

func social_has_a_practice_game() -> String:
	if not Minigames.has_game("social") or Minigames.game_name("social") == "":
		return "Social has no practice game, so a Social lesson offers no Practise"
	if not Sim.chatting_counts("social"):
		return "a chat should still count as practising in a Social lesson"
	# the dream's folk may offer a Social lesson now (it was passed over for having no game)
	var w := _world()
	var pc = w.pc_entity()
	var o = null
	for e in w.living_people():
		if e != pc and e.kind == "person":
			o = e
			break
	o.skills = {"social": 12.0}
	pc.skills["social"] = 0.0
	if Dreaming.lesson_for(defs, o, pc, []) != "social":
		return "someone good at talking should be able to offer a Social lesson in the dream (offers %s)" % Dreaming.lesson_for(defs, o, pc, [])
	return ""


func every_skill_has_a_beginners_thing() -> String:
	var out := []
	for sk in defs.listed("skills"):
		if not BEGINNER.has(sk):
			out.append("%s: no beginner's thing listed" % sk)
			continue
		var b: Dictionary = BEGINNER[sk]
		var msg := _do_way(sk, b) if b.has("way") else _do_process(sk, b)
		print("  %s: %s%s" % [sk, b.get("pid", b.get("way", "")), "" if msg == "" else " -- " + msg])
		if msg != "":
			out.append("%s: %s" % [sk, msg])
	return "; ".join(out)


func a_taught_healer_brews_a_cordial() -> String:
	return _do_process("medicine", BEGINNER.medicine)


func a_taught_smith_smelts_iron() -> String:
	return _do_process("smithing", BEGINNER.smithing)


func a_new_scribe_makes_ink() -> String:
	return _do_process("calligraphy", BEGINNER.calligraphy)
