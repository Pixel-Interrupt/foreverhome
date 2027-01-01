extends SceneTree
## 1.6 (docs/ASKS.md, "making and wearing"), the simulation's half, a scenario or more an ask:
##  - dyes_by_colour: what is known is a colour (Knowledge's `known_as`; systems/dyes.gd); an older world's
##    eighteen recipes, lessons, and written plans are their colours; villagers learn, teach, and use it.
##  - fewer_free_extras: one garment, weapon, or tool a round (Quality.piece), batches as before, and a
##    material kept half as often.
##  - pikau_pack: a small pack of rabbit pelts: carries less than a sumpter pack and slows less, made by anyone,
##    set down for a fight, taken on trips and made by villagers with only pelts, and drawn on the back.
## tests/test_making160.py runs it (with the screens, game/tools/ui_making160_check.gd).
##   godot --headless --path game --script res://tools/check_making160.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Carts := preload("res://sim/systems/carts.gd")
const Trip := preload("res://sim/systems/trip.gd")
const TripKit := preload("res://sim/systems/trip_kit.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Social := preload("res://sim/systems/social.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Dyes := preload("res://sim/systems/dyes.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Dress := preload("res://view/dress.gd")
const GearArt := preload("res://view/gear_art.gd")
const TileArt := preload("res://view/tile_art.gd")
const EventText := preload("res://view/event_text.gd")

const HUES := ["blue", "red", "yellow"]
const BASES := ["peasant_clothes", "wool_tunic", "wool_cloak", "wool_cape", "lined_cloak", "quilted_jerkin", "wool_mittens", "felt_boots"]
const WAS := ["wool_cloth", "linen", "peasant_clothes", "wool_tunic"]   # what took dye before dye_the_garment
const SEWN := ["peasant_clothes", "wool_tunic"]

var defs: Defs

const SCENARIOS := [
	"blue_dyes_anything_and_sewing_is_the_garments", "anything_of_wool_or_linen_takes_dye", "old_dyed_cloth_is_cloth_and_its_dye", "an_old_world_keeps_every_colour", "an_old_plan_is_its_colour",
	"villagers_learn_teach_and_use_a_colour", "nothing_dyed_is_lost",
	"one_round_one_piece", "a_batch_still_comes_out_larger", "a_piece_or_a_batch_by_the_data", "a_material_is_kept_half_as_often",
	"a_pikau_carries_less_and_slows_less", "anyone_sews_a_pikau_from_pelts", "a_pikau_is_set_down_for_a_fight",
	"villagers_with_only_pelts_make_and_wear_pikaus", "a_pikau_is_seen_on_the_back",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in SCENARIOS:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _take_all(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		Inventory.take(stacks, item, n)
		w.ledger_change(item, -n)


## Everything in `stacks` gone, through the ledger (or only what `keep` says no to).
func _empty(w: World, stacks: Array, drop := Callable()) -> void:
	for st in stacks.duplicate():
		if drop.is_valid() and not drop.call(st):
			continue
		var n := Inventory.count(stacks, String(st.item))
		if n > 0:
			Inventory.take(stacks, String(st.item), n)
			w.ledger_change(String(st.item), -n)


func _keep_well(people: Array) -> void:
	for e in people:
		if e == null or not e.alive:
			continue
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		e.health = 100.0


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String, since := 0) -> Array:
	var out := []
	for i in range(since, w.events.size()):
		if String(w.events[i].kind) == kind:
			out.append(w.events[i])
	return out


func _person(w: World, name: String, place: String, skills := {}):
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = ["bold", "curious"]
	for sk in skills:
		e.skills[sk] = float(skills[sk])
	Social.shift(w, e.id, w.pc, 60.0 - Social.opinion(w, e.id, w.pc))
	e.ai["offered_at"] = 1 << 40
	return e


func _place_at(w: World, at: Vector2i, people: Array) -> void:
	for e in people:
		var spot: Vector2i = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		e.pos = spot if spot.x >= 0 else at
		e.action = null
		e.combat = {}
		if e.tier == 3:
			e.tier = 2
	Tiers.update(w, defs)
	for e in people:
		if e.tier != 1 and e.id != w.pc:
			Tiers.promote(w, defs, e)
		if e.id != w.pc:
			e.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		e.action = null


func _home_store(w: World):
	return Places.stores(w, defs, Places.area(w, "homestead"))[0]


## Told `e` one thing, as a lesson's last hour does.
func _learns(w: World, e, pid: String) -> void:
	Knowledge.learn(w, defs, e, "process:" + pid, "taught")


func _forgets(e) -> void:
	e.ai.erase("recipes")


# --- dyes_by_colour ----------------------------------------------------------------------------

func blue_dyes_anything_and_sewing_is_the_garments() -> String:
	var dyeing := Knowledge.learnable(defs).filter(func(k): return String(k).begins_with("process:dye_"))
	print("   to learn: %s" % [dyeing.map(func(k): return Knowledge.label(defs, k))])
	if dyeing.size() != 3:
		return "three colours to learn: %s" % [dyeing]
	var w := _world()
	var e = _person(w, "Isa", "homestead", {"crafting": 12})
	_forgets(e)
	_learns(w, e, "dye_wool_tunic_blue")
	for b in BASES:
		if not Knowledge.can_make(defs, e, "dye_%s_blue" % b):
			return "knowing blue dyes %s blue" % b
		if Knowledge.can_make(defs, e, "dye_%s_red" % b):
			return "knowing blue doesn't dye %s red" % b
	if Knowledge.can_make(defs, e, "sew_wool_tunic"):
		return "knowing blue sews nothing"
	return _problems(w)


## 1.6 (dye_the_garment; the designer: "I can't dye wool cloaks for some reason, anything made of wool or linen
## should be able to be dyed, including things like padded jerkins that have either linen or wool components"):
## every garment sewn or felted from wool or linen takes each colour, and nothing else does: no cloth, no hide.
func anything_of_wool_or_linen_takes_dye() -> String:
	var soft := ["wool", "yarn", "wool_cloth", "linen", "linen_thread"]
	var into := {}   # garment -> its colours
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(pid).begins_with("dye_"):
			into[Quality.made_over(defs, d)] = int(into.get(Quality.made_over(defs, d), 0)) + 1
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("kind", "")) != "craft" or d.get("outputs", []).is_empty():
			continue
		var it := String(d.outputs[0].item)
		if not "clothing" in defs.get_def("items", it).get("tags", []) or Dyes.is_dyed(defs, it):
			continue
		var of_it: bool = d.inputs.any(func(i): return String(i.get("item", "")) in soft)
		if of_it and int(into.get(it, 0)) != 3:
			return "%s is of wool or linen and takes %d colours" % [it, int(into.get(it, 0))]
	print("   takes dye: %s" % [into.keys()])
	for it in into:
		if not it in BASES:
			return "%s takes dye" % it
	# at the vat: the very cloak, as fine as it was, and one of them
	var w := _world()
	var pc := w.pc_entity()
	_empty(w, pc.inventory)
	pc.skills["crafting"] = 12.0
	_learns(w, pc, "dye_peasant_clothes_red")
	var vat: Dictionary = w.add_structure(defs, "dye_vat", Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos))
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(int(vat.pos[0]), int(vat.pos[1])), Vector2i.ONE), pc.pos)
	for b in BASES:
		_empty(w, pc.inventory)
		Inventory.add(pc.inventory, b, 1, 0.0, 2)
		w.ledger_change(b, 1)
		_give(w, pc.inventory, "madder", 2)
		_give(w, pc.inventory, "water", 1)
		var why := String(Work.check(w, defs, pc, "dye_%s_red" % b).why)
		if why != "":
			return "dyeing %s: %s" % [b, why]
		Work._complete(w, defs, pc, "dye_%s_red" % b, null)
		var got: Array = pc.inventory.filter(func(s): return String(s.item) == "red_" + b)
		if got.size() != 1 or int(got[0].qty) != 1 or int(got[0].get("q", 0)) != 2 or Inventory.count(pc.inventory, b) != 0:
			return "a fine %s dyed is one fine red one: %s" % [b, pc.inventory]
	return _problems(w)


## A world with dyed cloth in it, at hand, in a store, and worn in what was sewn of it: loaded, the cloth is
## plain, the plants that dyed it are back beside it, the dyed clothes are as they were, and the ledger is right. Once.
func old_dyed_cloth_is_cloth_and_its_dye() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var st = _home_store(w)
	_empty(w, pc.inventory)
	_empty(w, st.storage)
	_give(w, pc.inventory, "blue_wool_tunic", 1)
	_give(w, pc.inventory, "wool_cloth", 1)
	_give(w, st.storage, "linen", 2)
	var d: Dictionary = JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t")))
	d.erase("dyed160")
	for e in d.entities:
		if int(e.id) == w.pc:
			e.inventory.append({"item": "blue_wool_cloth", "qty": 3, "spoil": 0.0})
			e["action"] = {"type": "work", "process": "dye_linen_blue", "progress": 100}
	for s in d.structures:
		if int(s.id) == int(st.id):
			s.storage.append({"item": "red_linen", "qty": 2, "spoil": 0.0})
			s.storage.append({"item": "yellow_linen", "qty": 1, "spoil": 0.0})
	d.ledger["blue_wool_cloth"] = 3
	d.ledger["red_linen"] = 2
	d.ledger["yellow_linen"] = 1
	var w2: World = Codec.from_dict(d, defs).world
	var p2 = w2.pc_entity()
	var s2 = _home_store(w2)
	print("   in the pack: %s; in the store: %s" % [p2.inventory, s2.storage])
	for row in [[p2.inventory, "wool_cloth", 4], [p2.inventory, "woad", 6], [p2.inventory, "blue_wool_tunic", 1],
			[s2.storage, "linen", 5], [s2.storage, "madder", 4], [s2.storage, "weld", 2]]:
		if Inventory.count(row[0], row[1]) != row[2]:
			return "%d %s, not %d" % [Inventory.count(row[0], row[1]), row[1], row[2]]
	if p2.inventory.filter(func(s): return String(s.item) == "wool_cloth").size() != 1:
		return "the wool cloth is one stack: %s" % [p2.inventory]
	if p2.action != null and String(p2.action.get("process", "")) != "":
		return "still at a craft that is gone: %s" % [p2.action]
	var one := JSON.stringify(Codec.to_dict(w2, defs, "t").ledger)
	if JSON.stringify(Codec.to_dict(Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w2, defs, "t"))), defs).world, defs, "t").ledger) != one:
		return "a second load gave more back"
	return _problems(w2)


## A world from before: a person a recipe of the old eighteen, one half taught, one who took a garment apart, plans
## of them carried and in a store. Loaded, everyone can still do what they could, and knows the whole colour; once.
func an_old_world_keeps_every_colour() -> String:
	var w := _world()
	var who := {}   # name -> the old recipe they knew
	for c in HUES:
		for b in WAS:
			who["Dyer %s %s" % [b, c]] = "dye_%s_%s" % [b, c]
		for g in SEWN:
			who["Sewer %s %s" % [g, c]] = "sew_%s_%s" % [c, g]
	for n in who:
		var e = _person(w, n, "homestead", {"crafting": 5})
		e.ai["recipes"] = [String(who[n])]
	var half = _person(w, "Half", "homestead", {"crafting": 5})
	half.ai["recipes"] = ["make_sling"]
	half.learning["process:dye_linen_red"] = 1.5
	half.learning["process:dye_wool_tunic_red"] = 1.0
	half.ai["apart_tries"] = {"process:sew_blue_wool_tunic": 2, "process:dye_peasant_clothes_blue": 1, "process:make_sling": 1}
	Inventory.add(half.inventory, "written_plan", 1, 0.0, 0, Inventory.NO_EN, "process:sew_yellow_peasant_clothes")
	w.ledger_change("written_plan", 1)
	var st = _home_store(w)
	st.storage.append({"item": "written_plan", "qty": 2, "spoil": 0.0, "plan": "process:dye_linen_yellow"})
	w.ledger_change("written_plan", 2)
	var d: Dictionary = JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t")))
	for e in d.entities:
		if int(e.id) == w.homestead:
			e.ai.erase("dyed160")
	var w2: World = Codec.from_dict(d, defs).world
	var names := {}
	for id in w2.entity_ids():
		names[String(w2.entities[id].name)] = w2.entities[id]
	for n in who:
		var e = names[n]
		var old := String(who[n])
		var hue: String = HUES.filter(func(c): return old.contains(c))[0]
		if not Knowledge.can_make(defs, e, old.replace("sew_%s_" % hue, "sew_").replace("wool_cloth", "wool_tunic").replace("linen", "wool_tunic")):
			return "%s knew %s and can't do it any more: %s" % [n, old, e.ai.get("recipes")]
		for b in BASES:
			if not Knowledge.can_make(defs, e, "dye_%s_%s" % [b, hue]):
				return "%s knew %s and doesn't know %s: %s" % [n, old, hue, e.ai.get("recipes")]
		for r in e.ai.get("recipes", []):
			if defs.get_def("processes", String(r)).has("known_as"):
				return "%s still carries %s" % [n, r]
		for c in HUES:
			if c != hue and Knowledge.can_make(defs, e, "dye_wool_cloak_" + c):
				return "%s learned %s from nowhere" % [n, c]
	var h2 = names["Half"]
	print("   half taught: %s; tries %s; can %s" % [h2.learning, h2.ai.get("apart_tries"), h2.ai.recipes])
	if absf(Knowledge.lesson_progress(h2, "process:dye_peasant_clothes_red") * Knowledge.LESSON_HOURS - 2.5) > 0.001:
		return "two red lessons' hours are hours on red: %s" % [h2.learning]
	if int(h2.ai.apart_tries.get("process:dye_peasant_clothes_blue", 0)) != 3 or int(h2.ai.apart_tries.get("process:make_sling", 0)) != 1 or not "make_sling" in h2.ai.recipes:
		return "the tries are of the colour: %s" % [h2.ai.apart_tries]
	var yellow := "process:dye_peasant_clothes_yellow"
	if Inventory.count_plan(h2.inventory, "written_plan", yellow) != 1 or Inventory.count_plan(_home_store(w2).storage, "written_plan", yellow) != 2:
		return "the plans are of yellow: %s, %s" % [h2.inventory, _home_store(w2).storage]
	# once: a second load changes nothing
	var one: Dictionary = Codec.to_dict(w2, defs, "t")
	one.saved_at_utc = ""   # (the hour on the wall: the second save may be a second later)
	var a := JSON.stringify(one)
	var two: Dictionary = Codec.to_dict(Codec.from_dict(JSON.parse_string(a), defs).world, defs, "t")
	two.saved_at_utc = ""
	var b := JSON.stringify(two)
	if a != b:
		var i := 0
		while a[i] == b[i]:
			i += 1
		return "a second load changed the world: ...%s | ...%s" % [a.substr(maxi(0, i - 160), 260), b.substr(maxi(0, i - 160), 260)]
	return _problems(w2)


## A plan with an old key (told of in the log, or come from somewhere the load didn't reach) is the colour's: its
## name, its worth, what it teaches, and what is asked of a teacher.
func an_old_plan_is_its_colour() -> String:
	var w := _world()
	var blue := "process:dye_peasant_clothes_blue"
	for old in ["process:dye_linen_blue", "process:sew_blue_wool_tunic", "process:dye_wool_cloth_blue"]:
		print("   %s: %s, worth %.1f" % [old, Calligraphy.label(defs, old), Calligraphy.worth(defs, old)])
		if Calligraphy.label(defs, old) != "Plan: blue dye" or absf(Calligraphy.worth(defs, old) - Calligraphy.worth(defs, blue)) > 0.001:
			return "%s sells as blue: %s, %.1f against %.1f" % [old, Calligraphy.label(defs, old), Calligraphy.worth(defs, old), Calligraphy.worth(defs, blue)]
		var e = _person(w, "Reader " + old.right(9), "homestead", {"crafting": 5})
		_forgets(e)
		Inventory.add(e.inventory, "written_plan", 1, 0.0, 0, Inventory.NO_EN, old)
		w.ledger_change("written_plan", 1)
		if Calligraphy.value_to(w, defs, e, old) <= 0.0:
			return "%s is worth something to who can't dye" % old
		var why := Calligraphy.read(w, defs, e, old)
		if why != "" or not Knowledge.can_make(defs, e, "dye_wool_tunic_blue") or Knowledge.can_make(defs, e, "dye_wool_tunic_red"):
			return "reading %s teaches blue: '%s', %s" % [old, why, e.ai.get("recipes")]
	var said := EventText.told({"kind": "learned_recipe", "who": [w.pc], "t": w.time, "data": {"key": "process:dye_linen_red", "how": "read"}}, w, defs)
	print("   %s; %s" % [said, Calligraphy.written(defs, "process:dye_linen_red")])
	if not said.contains("red dye"):
		return "the log's old lesson says red dye: %s" % said
	return _problems(w)


## One lesson in one colour, given by a villager to another, and the learner dyes clothes at home.
func villagers_learn_teach_and_use_a_colour() -> String:
	var w := _world()
	var t = _person(w, "Teach", "homestead", {"crafting": 8})
	var s = _person(w, "Pupil", "homestead", {"crafting": 5})
	for id in w.entity_ids():
		if w.entities[id].kind == "person":
			_forgets(w.entities[id])
	_learns(w, t, "dye_peasant_clothes_red")
	var keys := Knowledge.teachable(defs, t, s).filter(func(k): return String(k).begins_with("process:"))
	if keys != ["process:dye_peasant_clothes_red"]:
		return "one thing to teach: %s" % [keys]
	var lessons := 0
	while lessons < 5 and not Dyes.knows_colour(defs, s, "red"):
		Fellowship.give(w, defs, t, s, {"plan": keys[0]}, 2.0)
		lessons += 1
	print("   %d lessons; %s" % [lessons, EventText.told(_events(w, "learned_recipe")[-1], w, defs)])
	for b in BASES:
		if not Knowledge.can_make(defs, s, "dye_%s_red" % b):
			return "taught red, they dye %s red" % b
	_forgets(t)
	var area: Rect2i = Places.area(w, "homestead")
	w.add_structure(defs, "dye_vat", Places.free_beside(w, area, area.get_center()))
	var st = _home_store(w)
	for pair in [["peasant_clothes", 2], ["water", 6], ["madder", 6]]:
		_give(w, st.storage, String(pair[0]), int(pair[1]))
	var before := 0
	for day in 6:
		w.time += Clock.DAY
		HomeCrafts.member_day(w, defs, s, area, 8.0)
	for it in ["red_peasant_clothes"]:
		var n := Places.count_at(w, defs, area, it) + Inventory.count(s.inventory, it)
		print("   made at home: %s %d" % [it, n])
		before += int(n > 0)
	if before != 1:
		return "from one lesson, clothes are dyed at home"
	return _problems(w)


## Every dyed thing there was is there, with its picture, worth more than plain, and worn for esteem.
func nothing_dyed_is_lost() -> String:
	var made := 0
	for c in HUES:
		for b in BASES:
			var it := "%s_%s" % [c, b]
			if not defs.has("items", it) or not defs.has("processes", "dye_%s_%s" % [b, c]):
				return "%s is gone" % it
			if not FileAccess.file_exists("res://art/icons/%s.png" % String(defs.get_def("items", it).get("icon", ""))):
				return "%s has no picture" % it
			if Trade.base_worth(defs, it) <= Trade.base_worth(defs, b) or not Dyes.is_dyed(defs, it):
				return "%s is worth more than plain" % it
			made += 1
	var w := _world()
	var pc := w.pc_entity()
	_empty(w, pc.inventory)
	_give(w, pc.inventory, "red_wool_tunic", 1)
	if Dyes.worn_colours(defs, pc) != {"body": "red"} or Dyes.esteem_part(defs, pc, {"per_dyed": 2.0, "dyed_max": 6.0}) != 2.0:
		return "a red tunic worn shows, and is thought well of"
	print("   %d dyed things" % made)
	return ""


# --- fewer_free_extras -------------------------------------------------------------------------

## Whether it is a master's hands, a villager's or the player's, or a day's rounds at once: one a round.
func one_round_one_piece() -> String:
	var w := _world()
	var v = _person(w, "Master", "homestead", {"crafting": 60, "smithing": 60})
	var pc := w.pc_entity()
	pc.skills["crafting"] = 60.0
	pc.skills["smithing"] = 60.0
	for e in [v, pc]:
		for pid in ["make_spear", "sew_hide_cloak", "forge_axe", "make_sumpter_pack", "sew_wool_tunic", "make_shield", "make_tent"]:
			var d: Dictionary = defs.get_def("processes", pid)
			for k in 60:
				if Work._yield(w, defs, e, d, 1) != 1:
					return "%s, a master's hands: more than one from a round" % pid
			if Work._yield(w, defs, e, d, 3) != 3:
				return "three rounds of %s are three" % pid
	# through a round itself: the inputs in, one out, and the finer for the skill
	var grades := 0
	for k in 20:
		_empty(w, v.inventory)
		for i in defs.get_def("processes", "sew_hide_cloak").inputs:
			_give(w, v.inventory, String(i.item), int(i.qty))
		Work._complete(w, defs, v, "sew_hide_cloak", null)
		if Inventory.count(v.inventory, "hide_cloak") != 1:
			return "a round made %d hide cloaks" % Inventory.count(v.inventory, "hide_cloak")
		grades += int(v.inventory.any(func(s): return int(s.get("q", 0)) > 0))
	print("   20 hide cloaks by a master, %d of them good or fine" % grades)
	if grades < 5:
		return "skill makes finer ones"
	return _problems(w)


func a_batch_still_comes_out_larger() -> String:
	var w := _world()
	var v = _person(w, "Master", "homestead", {"crafting": 60, "cooking": 60})
	for pid in ["make_torches", "make_charcoal", "twist_hemp_rope", "spin_wool", "cook_meat"]:
		if not defs.has("processes", pid):
			return "(no %s)" % pid
		var d: Dictionary = defs.get_def("processes", pid)
		v.skills[String(d.skill)] = 60.0
		var q := int(d.outputs[0].qty)
		var sum := 0
		for k in 200:
			sum += Work._yield(w, defs, v, d, q)
		print("   %s: %d a round by the recipe, %.2f by a master" % [pid, q, sum / 200.0])
		if sum <= int(200 * q * 1.1):
			return "%s comes out larger from a master" % pid
	return ""


## Every craft falls on one side by its data: nothing worn, wielded, or worked with in batches; nothing eaten, burned, or
## spun as a piece.
func a_piece_or_a_batch_by_the_data() -> String:
	var pieces := []
	var batches := []
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("kind", "")) != "craft" or d.outputs.is_empty() or d.has("animal_work") or d.has("crop_work"):
			continue
		var it := String(d.outputs[0].item)
		var id: Dictionary = defs.get_def("items", it)
		var one := Quality.makes_piece(defs, d)
		(pieces if one else batches).append(it)
		var gear: bool = String(id.get("slot", "")) != "" or (id.has("weapon") and not id.has("light")) or int(id.get("block", 0)) > 0 or float(id.get("carry_mult", 1.0)) > 1.0
		if gear and not one:
			return "%s is a thing one makes one of" % it
		if one and (float(id.get("properties", {}).get("nutrition", 0.0)) > 0.0 or id.has("remedy") or float(id.get("properties", {}).get("fuel", 0.0)) > 0.0):
			return "%s is made by the batch" % it
	for it in ["torch", "charcoal", "rope", "yarn", "iron", "linen_thread", "dried_meat"]:
		if Quality.piece(defs, it):
			return "%s is a batch" % it
	for it in ["knife", "tent", "hide_purse", "pikau", "wall_hanging", "drop_spindle", "blue_wool_tunic"]:
		if not Quality.piece(defs, it):
			return "%s is a piece" % it
	print("   pieces: %s\n   batches: %s" % [", ".join(pieces), ", ".join(batches)])
	return ""


func a_material_is_kept_half_as_often() -> String:
	var w := _world()
	var v = _person(w, "Hand", "homestead", {"crafting": 20})
	var d: Dictionary = defs.get_def("processes", "sew_hide_cloak")
	var kept := 0
	var rounds := 3000
	for k in rounds:
		var pack := []
		for i in d.inputs:
			Inventory.add(pack, String(i.item), int(i.qty))
		v.ai.erase("saved_run")
		if Quality.spend_inputs(w, defs, v, d, pack) != "":
			kept += 1
	var words := " ".join(Quality.skill_lines(defs, "crafting", 20.0))
	print("   crafting 20: %.1f%% of rounds; '%s'" % [100.0 * kept / rounds, words])
	if absf(Quality.chance_saved(20.0) - 0.2) > 0.0001 or float(kept) / rounds > 0.23:
		return "one round in five at 20, not two: %.3f (%d of %d)" % [Quality.chance_saved(20.0), kept, rounds]
	if not words.contains("a 20% chance a round to save one (1% a level)"):
		return "the Skills sheet says so: %s" % words
	return ""


# --- pikau_pack --------------------------------------------------------------------------------

func a_pikau_carries_less_and_slows_less() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_empty(w, pc.inventory)
	var got := {}
	for p in ["", "pikau", "sumpter_pack"]:
		_empty(w, pc.inventory)
		if p != "":
			_give(w, pc.inventory, p, 1)
		if Inventory.carrier(defs, pc.inventory) != p:
			return "%s is what carries: %s" % [p, Inventory.carrier(defs, pc.inventory)]
		var limit: float = Inventory.carry_limit(defs, pc)
		while Inventory.weight(defs, pc.inventory) + 0.2 <= limit:
			_give(w, pc.inventory, "rabbit_pelt", 1)
		got[p] = [limit, Inventory.pace_mult(defs, pc)]
	print("   back %.1f; pikau %.1f, full x%.2f; sumpter pack %.1f, full x%.2f" % [got[""][0], got.pikau[0], got.pikau[1], got.sumpter_pack[0], got.sumpter_pack[1]])
	if not (got[""][0] < got.pikau[0] and got.pikau[0] < got.sumpter_pack[0]):
		return "more than a back, less than a sumpter pack"
	if not (got.pikau[1] > 1.0 and got.pikau[1] < got.sumpter_pack[1]):
		return "full, it slows less than a full sumpter pack"
	var note := String(defs.get_def("items", "pikau").notes)
	if not note.contains("te reo Māori"):
		return "its page says whose word it is: %s" % note
	return _problems(w)


## Someone with no craft and nothing learned, and pelts alone.
func anyone_sews_a_pikau_from_pelts() -> String:
	var d: Dictionary = defs.get_def("processes", "make_pikau")
	if d.inputs.map(func(i): return String(i.item)) != ["rabbit_pelt"]:
		return "rabbit pelts alone: %s" % [d.inputs]
	var w := _world()
	var pc := w.pc_entity()
	pc.skills.erase("crafting")
	_forgets(pc)
	_empty(w, pc.inventory)
	_give(w, pc.inventory, "rabbit_pelt", int(d.inputs[0].qty))
	var why := _go(w, {"type": "work", "process": "make_pikau", "repeat": false})
	if why != "":
		return "anyone can: %s" % why
	Work._complete(w, defs, pc, "make_pikau", null)
	if Inventory.count(pc.inventory, "pikau") != 1:
		return "a pikau made: %s" % [pc.inventory]
	return _problems(w)


func a_pikau_is_set_down_for_a_fight() -> String:
	var w := _world()
	var v = _person(w, "Rook", "homestead")
	_place_at(w, w.pc_entity().pos + Vector2i(6, 0), [v])
	_empty(w, v.inventory)
	_give(w, v.inventory, "pikau", 1)
	_give(w, v.inventory, "stone", 9)
	var n: int = Carts.drop_for_fight(w, defs, v)
	var ev: Array = _events(w, "dropped_for_fight")
	if n <= 0 or Inventory.count(v.inventory, "pikau") != 0 or ev.is_empty():
		return "the pikau goes down for a fight: %d, %s" % [n, v.inventory]
	var said := EventText.told(ev[-1], w, defs)
	print("   %s" % said)
	if not said.contains("pikau"):
		return "the words name it: %s" % said
	Carts.pick_up_now(w, defs, v)
	if Inventory.count(v.inventory, "pikau") != 1 or Inventory.count(v.inventory, "stone") != 9:
		return "taken back up after: %s" % [v.inventory]
	return _problems(w)


## A household that sends bands out, with pelts and no hides: they sew pikaus, two of them, and the next band wears them out and puts them
## back. With poles and hides for a sumpter pack they make that instead.
func villagers_with_only_pelts_make_and_wear_pikaus() -> String:
	var w := _world()
	var folk := []
	for n in ["Ash", "Bryn", "Cole"]:
		folk.append(_person(w, n, "homestead", {"foraging": 5, "crafting": 6}))
	var area: Rect2i = Places.area(w, "homestead")
	var st = _home_store(w)
	for s in Places.stores(w, defs, area):
		for it in ["hide", "poles", "sumpter_pack", "handcart", "rabbit_pelt"]:
			_take_all(w, s.storage, it)
	for e in Places.members(w, "homestead"):
		if e.id != w.pc:
			_empty(w, e.inventory)
	_give(w, st.storage, "rabbit_pelt", 20)
	var people: Array = Places.members(w, "homestead")
	var want := func() -> String: return String(HomeCrafts.want(w, defs, area, people, Places.stock(w, defs, area)).get("pid", ""))
	if want.call() == "make_pikau":
		return "a household that sends nobody out makes no packs"
	TripKit._mark(w, "homestead")
	if want.call() != "make_pikau":
		return "with only pelts they sew a pikau: %s" % want.call()
	_give(w, st.storage, "poles", 3)
	_give(w, st.storage, "hide", 2)
	if want.call() == "make_pikau":
		return "with the poles and hides they make a sumpter pack instead"
	_take_all(w, st.storage, "hide")
	_take_all(w, st.storage, "poles")
	_give(w, st.storage, "sumpter_pack", 2)
	if want.call() == "make_pikau":
		return "with two sumpter packs on the shelf nobody sews a pikau too"
	_take_all(w, st.storage, "sumpter_pack")
	for day in 4:
		w.time += Clock.DAY
		HomeCrafts.member_day(w, defs, folk[day % 3], area, 8.0)
	var made := Places.count_at(w, defs, area, "pikau")
	for e in folk:
		made += Inventory.count(e.inventory, "pikau")
		if Inventory.count(e.inventory, "pikau") > 0:
			TripKit.put_back_away(w, defs, e, area)
	print("   pikaus made by the household: %d; %d in store" % [made, Places.count_at(w, defs, area, "pikau")])
	if made != 2 or Places.count_at(w, defs, area, "pikau") != 2:
		return "two kept: %d" % made
	_place_at(w, area.get_center(), folk)
	_give(w, st.storage, "dried_berries", 400)
	_give(w, st.storage, "water", 60)
	if Trip.set_trip(w, defs, folk[0], "forage", "woods") != "":
		return "(a foraging trip can't be set: %s)" % Trip.set_refusal(w, defs, folk[0], "forage", "woods")
	var g = Trip.band_of(w, folk[0])
	for e in folk.slice(1):
		Trip.add_member(w, defs, g, e)
	var why: String = Trip.set_out(w, defs, folk[0])
	if why != "":
		return "the band sets out: %s" % why
	var worn := folk.filter(func(e): return Inventory.carrier(defs, e.inventory) == "pikau")
	if worn.size() != 2 or worn.any(func(e): return absf(Inventory.carry_limit(defs, e) - 1.5 * Carts.back(defs, e)) > 0.01):
		return "two of them wear one, and carry half as much again: %d" % worn.size()
	Trip.finish(w, defs, g, "foraged", {"got": {}})
	for e in worn:
		Tiers.step_do(w, defs, e, {"name": "idle"})
	if Places.count_at(w, defs, area, "pikau") != 2:
		return "home again, the packs go back on the shelf: %d" % Places.count_at(w, defs, area, "pikau")
	return _problems(w)


func a_pikau_is_seen_on_the_back() -> String:
	var w := _world()
	var v = _person(w, "Rook", "homestead")
	_empty(w, v.inventory)
	var build := func(inner): return TileArt.villager_image(int(v.id), {}, false, "", inner)
	var bare: Dictionary = Dress.of(w, defs, v)
	var was := Dress.sig(w, v)
	var a: Image = GearArt.dressed(defs, "t|" + String(bare.key), bare.parts, build).get_image()
	_give(w, v.inventory, "pikau", 1)
	var on: Dictionary = Dress.of(w, defs, v)
	print("   %s" % [on.parts])
	if Dress.sig(w, v) == was or not on.parts.any(func(p): return p[0] == "back" and p[1] == "pikau"):
		return "a pikau worn is part of how they look: %s" % [on.parts]
	var b: Image = GearArt.dressed(defs, "t|" + String(on.key), on.parts, build).get_image()
	var diff := 0
	for y in b.get_height():
		for x in b.get_width():
			diff += int(a.get_pixel(x, y) != b.get_pixel(x, y))
	if diff < 20:
		return "it is drawn: %d pixels" % diff
	_give(w, v.inventory, "handcart", 1)
	if Dress.of(w, defs, v).parts.any(func(p): return p[1] in ["pikau", "handcart"]):
		return "pushing a cart, the pack isn't what carries"
	return ""
