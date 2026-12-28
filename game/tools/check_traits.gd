extends SceneTree
## Personality (0.41, sim/systems/traits.gd): two lasting traits each, and what they drive:
## stances, life aims, which spell first, seeking a caster, slings for the nimble.
## tests/test_traits.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Traits := preload("res://sim/systems/traits.gd")
const Stances := preload("res://sim/systems/stances.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["everyone_has_two_lasting_traits", "map_folk_have_theirs", "traits_lean_the_life_aims", "the_bold_learn_a_bolt_first_the_caring_a_ward",
			"an_aim_of_a_spell_sends_them_to_a_caster", "they_get_there_away_from_the_player", "they_get_there_with_the_player_near", "a_teacher_deep_in_a_hut_is_called_on_at_the_door", "the_nimble_make_a_sling", "traits_survive_a_save"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 10 * Clock.HOUR
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func everyone_has_two_lasting_traits() -> String:
	var w := _world()
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or id == w.pc:   # (0.54.2: the player's are earned from play: check_traits0542)
			continue
		var t: Array = Traits.of(defs, e)
		if t.size() != 2 or t[0] == t[1]:
			return "%s: %s" % [e.name, t]
		if ("bold" in t) and ("timid" in t):
			return "%s is bold and timid" % e.name
		if Traits.of(defs, e) != t:
			return "the same each time"
	return ""


func map_folk_have_theirs() -> String:
	var w := _world()
	return "" if Traits.of(defs, _who(w, "Orrin")) == ["bold", "ambitious"] and Traits.of(defs, _who(w, "Bree")) == ["curious", "caring"] else "Orrin %s, Bree %s" % [Traits.of(defs, _who(w, "Orrin")), Traits.of(defs, _who(w, "Bree"))]


func traits_lean_the_life_aims() -> String:
	var w := _world()
	var bree = _who(w, "Bree")   # curious
	var aldith = _who(w, "Aldith")  # caring, steady
	if Traits.goal_mult(defs, bree, "magic") <= Traits.goal_mult(defs, aldith, "magic"):
		return "the curious want a spell more"
	return "" if Traits.goal_mult(defs, aldith, "family") > 1.5 else "the caring want family"


func the_bold_learn_a_bolt_first_the_caring_a_ward() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var hale = _who(w, "Hale")
	var spells := ["glimmer", "ward", "firebolt", "mend"]
	if Fellowship._by_nature(defs, orrin, spells)[0] != "firebolt":
		return "bold: a bolt first: %s" % [Fellowship._by_nature(defs, orrin, spells)]
	var c: Array = Fellowship._by_nature(defs, hale, spells)
	return "" if c[0] in ["ward", "mend"] else "caring: a ward or mending first: %s" % [c]


func an_aim_of_a_spell_sends_them_to_a_caster() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	var maud = _who(w, "Maud")
	Purpose.take_up(w, defs, bree, "magic")
	var t = Traits.teacher_to_seek(w, defs, bree)
	if t == null or t.id != maud.id:
		return "Bree goes to Maud: %s" % [t.name if t != null else null]
	Traits.visited(w, defs, bree, maud)
	if Traits.teacher_to_seek(w, defs, bree) != null:
		return "not again for a couple of days"
	w.time += 3 * Clock.DAY
	Fellowship.affinity(bree.id, maud.id)
	load("res://sim/systems/social.gd").form(w, "friend", bree.id, maud.id)
	w.opinions[Vector2i(bree.id, maud.id)] = 60.0
	return "" if Traits.teacher_to_seek(w, defs, bree) == null else "a trusted friend who can teach: the lessons do the rest"


## 1.3.2 (seek_teacher_arrives; the designer: Ottrek "sat there on "off to learn a spell" and didn't seem to be
## doing anything"): whoever sets out gets there, in either tier, however far, and is not left standing.
func they_get_there_away_from_the_player() -> String:
	return _gets_there(false)


func they_get_there_with_the_player_near() -> String:
	return _gets_there(true)


func _gets_there(near: bool) -> String:
	var w := _world()
	w.time = 2 * Clock.DAY + 7 * Clock.HOUR
	var bree = _who(w, "Bree")
	var maud = _who(w, "Maud")
	Purpose.take_up(w, defs, bree, "magic")
	Traits.set_out(w, bree, maud)   # (once they have: a new village has more pressing wants than an aim)
	if near:
		w.pc_entity().pos = load("res://sim/systems/places.gd").free_beside(w, Rect2i(bree.pos, Vector2i.ONE), bree.pos)
	var far: int = int((Vector2(maud.pos) - Vector2(bree.pos)).length())
	for h in 20:
		for id in w.entity_ids():   # (nobody's needs or offers are what is looked at)
			var o = w.entities[id]
			if o.kind == "person" and o.alive:
				o.ai["offered_at"] = 1 << 40
				for n in defs.ids("needs"):
					o.needs[n] = 95.0
		load("res://sim/sim.gd").run(w, defs, Clock.HOUR)
		for ev in w.events:
			if ev.kind == "sought_teacher" and ev.who[0] == bree.id:
				print("  (%s: %d tiles, there in hour %d)" % ["near" if near else "away", far, h])
				return "" if not bree.ai.has(Traits.ERRAND) else "there, the errand is over"
	return "Bree should reach Maud, %d tiles off, in a day (at %s, Maud at %s, %s)" % [far, bree.pos, maud.pos, bree.ai.get("goal", {})]


func a_teacher_deep_in_a_hut_is_called_on_at_the_door() -> String:
	var w := _world()
	var Places = load("res://sim/systems/places.gd")
	var bree = _who(w, "Bree")
	var maud = _who(w, "Maud")
	for s in w.structures:
		var fp: Array = defs.get_def("structures", s.type).footprint
		if fp[0] < 3 or fp[1] < 3 or int(defs.get_def("structures", s.type).get("capacity", 0)) <= 0:
			continue
		maud.pos = Vector2i(s.pos[0] + 1, s.pos[1] + 1)
		if Places.free_beside(w, Rect2i(maud.pos, Vector2i.ONE), bree.pos).x >= 0:
			continue
		var at: Vector2i = Traits.door(w, defs, maud, bree.pos)
		if at.x < 0 or w.structure_at(at) != null:
			return "a place to stand outside the walls: %s" % at
		if Traits.at_door(w, defs, bree, maud):
			return "not at the door from across the map"
		bree.pos = at
		return "" if Traits.at_door(w, defs, bree, maud) else "at the walls she can call on her"
	return "a hut with a middle to stand in"


func the_nimble_make_a_sling() -> String:
	var w := _world()
	var bree = _who(w, "Bree")   # Dexterity 12
	var orrin = _who(w, "Orrin")   # Strength 13
	if Stances.arm_process(defs, bree) != "make_sling":
		return "nimble Bree makes a sling"
	if Stances.arm_process(defs, orrin) != "make_spear":
		return "strong Orrin a spear"
	bree.inventory.append({"item": "spear", "qty": 1})
	w.ledger_change("spear", 1)
	return "" if Stances.needs_arms(defs, bree) else "a spear isn't her way: she still wants a sling"


func traits_survive_a_save() -> String:
	var w := _world()
	var e = _who(w, "Wynn")
	var before: Array = Traits.of(defs, e)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var e2 = null
	for id in r.world.entity_ids():
		if r.world.entities[id].name == "Wynn":
			e2 = r.world.entities[id]
	return "" if Traits.of(defs, e2) == before else "%s -> %s" % [before, Traits.of(defs, e2)]
