extends SceneTree
## 1.1 Hunting & Foraging, pieces 5, 6, and 7 (docs/HUNTING_FORAGING_110.md):
##  - hf_pelts: rabbit pelts make a fur hood (the head slot) and a pelt cloak, warm winter clothes
##    made with no loom; a household sews them for its own from the pelts in its stores (Tailoring),
##    and whoever it warms puts it on; the player makes them the same way.
##  - hf_nuts: hazelnuts gathered in the standing woods in autumn, a food that keeps through the
##    winter; villagers lay them by first before winter (AI.food_processes), and the land feels it.
##  - hf_share_kill: a deer's or a boar's meat brought home to the household's store warms the
##    housemates toward the hunter, once a day (systems/kill_share.gd); villagers too, and the
##    memory of the kill survives a save.
## tests/test_forage110.py runs it.
##   godot --headless --path game --script res://tools/check_forage110.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const EventText := preload("res://view/event_text.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Tailoring := preload("res://sim/systems/tailoring.gd")
const UTC := "2026-01-01T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["pelt_clothes_in_the_data", "the_player_sews_pelts_without_a_loom", "a_household_sews_pelts_for_its_own",
			"hazelnuts_in_the_autumn_woods", "hazelnuts_keep_through_winter", "villagers_lay_nuts_by_before_winter",
			"big_game_brought_home_warms_the_household", "a_kill_a_full_pack_cant_hold_is_left_on_the_ground", "a_villager_shares_their_kill", "the_kill_is_remembered_across_a_save"]:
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
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	return w


func _to_day(w: World, day: int, hour := 8) -> void:
	var yd := Clock.year_days(defs.config.calendar)
	var target: int = (Clock.day(w.time) / yd) * yd + day
	if target * Clock.DAY + hour * Clock.HOUR < w.time:
		target += yd
	w.time = target * Clock.DAY + hour * Clock.HOUR


func _season_day(season: String) -> int:
	return int(defs.config.calendar.seasons.find(season)) * int(defs.config.calendar.season_days)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _stock(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _warmth(item: String) -> float:
	return Needs._warmth(defs, item)


# --- hf_pelts -----------------------------------------------------------------------------------

func pelt_clothes_in_the_data() -> String:
	for item in ["fur_hood", "pelt_cloak"]:
		if not defs.has("items", item):
			return "no %s" % item
	var hood: Dictionary = defs.get_def("items", "fur_hood")
	var cloak: Dictionary = defs.get_def("items", "pelt_cloak")
	if String(hood.get("slot", "")) != "head" or _warmth("fur_hood") <= 0.0:
		return "the fur hood should be worn on the head and warm: %s, %.1f" % [hood.get("slot", ""), _warmth("fur_hood")]
	if String(cloak.get("slot", "")) != "cloak":
		return "the pelt cloak goes in the cloak slot"
	if _warmth("pelt_cloak") <= _warmth("hide_cloak"):
		return "a pelt cloak (%.1f) should be warmer than a hide cloak (%.1f)" % [_warmth("pelt_cloak"), _warmth("hide_cloak")]
	if int(cloak.get("armour", 0)) >= int(defs.get_def("items", "hide_cloak").get("armour", 0)):
		return "the hide cloak should keep the armour the pelt cloak lacks"
	for pair in [["sew_fur_hood", "fur_hood"], ["sew_pelt_cloak", "pelt_cloak"]]:
		if not defs.has("processes", pair[0]):
			return "no %s" % pair[0]
		var p: Dictionary = defs.get_def("processes", pair[0])
		if String(p.outputs[0].item) != pair[1] or p.inputs.size() != 1 or String(p.inputs[0].item) != "rabbit_pelt":
			return "%s should sew rabbit pelts into a %s" % [pair[0], pair[1]]
		if p.get("requires", {}).has("station") or String(p.get("recipe", "")) != "default":
			return "%s needs no loom and is known to all" % pair[0]
	return ""


## The player, with pelts and no loom, can sew both (parity: what villagers make, the player makes).
func the_player_sews_pelts_without_a_loom() -> String:
	if not defs.has("processes", "sew_pelt_cloak"):
		return "no sew_pelt_cloak"
	var w := _world()
	var pc = w.pc_entity()
	_stock(w, pc.inventory, "rabbit_pelt", 9)
	for pid in ["sew_fur_hood", "sew_pelt_cloak"]:
		var why := String(Work.check(w, defs, pc, pid).why)
		if why != "":
			return "%s refused: %s" % [pid, why]
	Work._complete(w, defs, pc, "sew_fur_hood", null)
	Work._complete(w, defs, pc, "sew_pelt_cloak", null)
	if Inventory.count(pc.inventory, "fur_hood") != 1 or Inventory.count(pc.inventory, "pelt_cloak") != 1:
		return "made %d hoods, %d cloaks" % [Inventory.count(pc.inventory, "fur_hood"), Inventory.count(pc.inventory, "pelt_cloak")]
	var worn: Dictionary = Needs.worn(defs, pc)
	if String(worn.get("head", "")) != "fur_hood":
		return "the hood isn't worn: %s" % worn
	return ""


## A household with pelts put by and nobody warm on the head goes into autumn: its Tailoring want
## names the pelt clothes, a villager sews them in the day's work, and the one it warms wears it.
func a_household_sews_pelts_for_its_own() -> String:
	var got := Tailoring.garments(defs).map(func(g): return String(g[0]))
	for item in ["fur_hood", "pelt_cloak"]:
		if not item in got:
			return "%s isn't one of the garments a household makes: %s" % [item, got]
	var w := _world()
	_to_day(w, _season_day("autumn") + 2, 7)
	var home: Rect2i = Places.area(w, "homestead")
	var store = Places.stores(w, defs, home)[0]
	_stock(w, store.storage, "rabbit_pelt", 15)
	_stock(w, store.storage, "dried_berries", 400)
	_stock(w, store.storage, "firewood", 120)
	var folk: Array = Priorities.members(w, "homestead").filter(func(o): return o.id != w.pc)
	if folk.is_empty():
		return "nobody at the homestead but the player"
	for o in folk:
		for item in ["iron_cap", "fur_hood"]:
			Inventory.take(o.inventory, item, 99)
	w.time += Clock.HOUR   # (a fresh hour: the wants worked out afresh)
	var pri: Dictionary = Priorities.of(w, defs, folk[0])
	if not pri.has("garments"):
		return "no garments want with pelts at home in autumn: %s" % [pri.keys()]
	var items: Array = pri.garments.get("items", [])
	if not "fur_hood" in items:
		return "the want doesn't name the fur hood: %s" % [items]
	var before := Inventory.count(store.storage, "rabbit_pelt")
	for day in 3:
		for o in folk:
			Tailoring.member_day(w, defs, o, home, 8.0, {}, {})
		w.time += Clock.DAY
	var hooded := folk.filter(func(o): return String(Needs.worn(defs, o).get("head", "")) == "fur_hood")
	if hooded.is_empty():
		return "nobody of the household wears a fur hood after three days (pelts %d -> %d)" % [before, Inventory.count(store.storage, "rabbit_pelt")]
	var made := w.events.filter(func(ev): return ev.kind == "made" and String(ev.data.get("process", "")) in ["sew_fur_hood", "sew_pelt_cloak"])
	if made.is_empty():
		return "no sewing recorded"
	if Inventory.count(store.storage, "rabbit_pelt") >= before:
		return "the pelts weren't used"
	return ""


# --- hf_nuts ------------------------------------------------------------------------------------

## A walkable tile beside forest (standing), within `r` of the homestead.
func _by_the_woods(w: World) -> Vector2i:
	var mid: Vector2i = Places.area(w, "homestead").get_center()
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := mid + Vector2i(dx, dy)
				if not w.map.walkable(p) or w.map.has_tag(p, "forest") or w.structure_at(p) != null:
					continue
				for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if w.map.has_tag(p + off, "forest"):
						return p
	return Vector2i(-1, -1)


func hazelnuts_in_the_autumn_woods() -> String:
	if not defs.has("processes", "gather_hazelnuts") or not defs.has("items", "hazelnuts"):
		return "no hazelnuts"
	var p: Dictionary = defs.get_def("processes", "gather_hazelnuts")
	if String(p.kind) != "gather" or String(p.requires.get("terrain_tag", "")) != "forest" or p.requires.get("season", []) != ["autumn"]:
		return "gathered in the woods, in autumn only: %s" % [p.requires]
	var w := _world()
	var pc = w.pc_entity()
	var at := _by_the_woods(w)
	if at.x < 0:
		return "no woods near the homestead"
	pc.pos = at
	_to_day(w, _season_day("summer") + 3, 10)
	if String(Work.check(w, defs, pc, "gather_hazelnuts").why) == "":
		return "gathered in summer"
	_to_day(w, _season_day("autumn") + 3, 10)
	var c: Dictionary = Work.check(w, defs, pc, "gather_hazelnuts")
	if String(c.why) != "":
		return "refused in autumn beside the woods: %s" % c.why
	Work._complete(w, defs, pc, "gather_hazelnuts", c.source)
	if Inventory.count(pc.inventory, "hazelnuts") <= 0:
		return "a round gave no hazelnuts"
	if not defs.config.margin.land.half_take.has("gather_hazelnuts") or not "forest" in defs.config.margin.land.tags:
		return "the land doesn't feel the nutting (margin half_take)"
	return ""


func hazelnuts_keep_through_winter() -> String:
	if not defs.has("items", "hazelnuts"):
		return "no hazelnuts"
	var d: Dictionary = defs.get_def("items", "hazelnuts")
	if float(d.get("properties", {}).get("nutrition", 0.0)) <= 0.0 or not "food" in d.get("tags", []):
		return "hazelnuts should be food"
	var two_seasons := 2.0 * float(defs.config.calendar.season_days) * 24.0
	var keeps := float(d.get("spoilage", {}).get("fresh_for_hours", 0.0))
	if keeps < two_seasons:
		return "they keep %.0f h: not from autumn through winter (%.0f h)" % [keeps, two_seasons]
	if bool(d.get("must_cook", false)):
		return "eaten as they are"
	return ""


## Before winter, villagers gather what keeps first: the hazelnuts come ahead of berries, mushrooms,
## and roots in a household's foods.
func villagers_lay_nuts_by_before_winter() -> String:
	if not defs.has("processes", "gather_hazelnuts"):
		return "no gather_hazelnuts"
	var w := _world()
	_to_day(w, _season_day("autumn") + 2, 8)
	var hale = _who(w, "Hale")
	if hale == null:
		return "no Hale"
	var foods: Array = AI.household_foods(w, defs, hale)
	var i := foods.find("gather_hazelnuts")
	if i < 0:
		return "hazelnuts aren't among the household's foods in autumn: %s" % [foods]
	for other in ["forage_berries", "forage_mushrooms", "dig_roots"]:
		var j := foods.find(other)
		if j >= 0 and j < i:
			return "%s comes before hazelnuts before winter: %s" % [other, foods]
	return ""


# --- hf_share_kill ------------------------------------------------------------------------------

## A free tile touching `s`.
func _beside(w: World, s) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	for y in range(int(s.pos[1]) - 1, int(s.pos[1]) + int(fp[1]) + 1):
		for x in range(int(s.pos[0]) - 1, int(s.pos[0]) + int(fp[0]) + 1):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and w.structure_at(p) == null and Places.touches(defs, s, p):
				return p
	return Vector2i(-1, -1)


## `kind` killed by `hunter` (Combat.drops, as any kill), the beast set down a few tiles off.
func _kill(w: World, hunter, kind: String) -> void:
	var at := _by_the_woods(w)
	var beast = Animals.spawn_at(w, defs, kind, at)
	beast.alive = false
	Combat.drops(w, defs, beast, hunter)
	w.entities.erase(beast.id)


## 1.1 (kill_meat_ground; the designer: "Not getting any raw meat from killing feral pigs"): what
## a full pack can't hold of a kill goes on the ground in a pile where it fell (it was lost), the
## ledger kept, and the hunt's words say so.
func a_kill_a_full_pack_cant_hold_is_left_on_the_ground() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var room := Inventory.room_for(defs, pc, "raw_meat")
	if room > 0:
		Inventory.add(pc.inventory, "raw_meat", room)
		w.ledger_change("raw_meat", room)
	if Inventory.room_for(defs, pc, "raw_meat") > 0:
		return "(the pack should be full: room for %d meat)" % Inventory.room_for(defs, pc, "raw_meat")
	var at := _by_the_woods(w)
	var beast = Animals.spawn_at(w, defs, "boar", at)
	beast.alive = false
	Combat.drops(w, defs, beast, pc)
	w.entities.erase(beast.id)
	var pile = Commands.pile_at(w, defs, at)
	if pile == null or Inventory.count(pile.storage, "raw_meat") <= 0:
		return "the boar's meat should lie in a pile where it fell: %s" % [pile]
	var evs := w.events.filter(func(ev): return ev.kind == "hunted")
	if evs.is_empty() or not evs[-1].data.has("ground"):
		return "the hunt records what was left: %s" % [evs]
	var words := EventText.told(evs[-1], w, defs)
	if not words.contains("left on the ground"):
		return "the words say it was left: %s" % words
	print("   \"%s\"" % words)
	return Array(Invariants.check(w, defs)).filter(func(p): return "ledger" in String(p) or "raw_meat" in String(p)).reduce(func(a, p): return a + String(p) + "; ", "")


## The home store, the player beside it, and the housemates (not the player).
func _homestead(w: World) -> Array:
	var home: Rect2i = Places.area(w, "homestead")
	var store = Places.stores(w, defs, home)[0]
	var pc = w.pc_entity()
	pc.pos = _beside(w, store)
	var mates: Array = Places.members(w, "homestead").filter(func(m): return m.alive and m.id != pc.id)
	return [store, mates]


func _regard(w: World, mates: Array, of_id: int) -> Array:
	return mates.map(func(m): return snappedf(Social.opinion(w, m.id, of_id), 0.01))


func _store_meat(w: World, store, who = null) -> String:
	var e = who if who != null else w.pc_entity()
	var cmd := {"type": "store", "item": "raw_meat", "qty": Inventory.count(e.inventory, "raw_meat"), "at": int(store.id)}
	if who != null:
		cmd["who"] = int(who.id)
	return Commands.apply(w, defs, cmd)


func big_game_brought_home_warms_the_household() -> String:
	if not bool(defs.get_def("animals", "deer").get("big_game", false)) or not bool(defs.get_def("animals", "boar").get("big_game", false)):
		return "the deer and the boar should be big game"
	if bool(defs.get_def("animals", "rabbit").get("big_game", false)) or bool(defs.get_def("animals", "wolf").get("big_game", false)):
		return "a rabbit or a wolf is no big game"
	var w := _world()
	_to_day(w, _season_day("summer") + 2, 9)
	var hs := _homestead(w)
	var store = hs[0]
	var mates: Array = hs[1]
	var pc = w.pc_entity()
	if mates.is_empty():
		return "the player lives alone"
	# a rabbit's meat: nothing (the control)
	var r0 := _regard(w, mates, pc.id)
	_kill(w, pc, "rabbit")
	var why := _store_meat(w, store)
	if why != "":
		return "storing the rabbit: %s" % why
	if _regard(w, mates, pc.id) != r0:
		return "a rabbit's meat warmed them: %s -> %s" % [r0, _regard(w, mates, pc.id)]
	# a deer's meat: each housemate warms
	_kill(w, pc, "deer")
	if Inventory.count(pc.inventory, "raw_meat") <= 0:
		return "the deer gave no meat"
	why = _store_meat(w, store)
	if why != "":
		return "storing the deer: %s" % why
	var r1 := _regard(w, mates, pc.id)
	for i in mates.size():
		if float(r1[i]) <= float(r0[i]):
			return "%s didn't warm to the hunter: %s -> %s" % [mates[i].name, r0, r1]
	if not w.events.any(func(ev): return ev.kind == "shared_kill" and int(ev.who[0]) == pc.id):
		return "no shared_kill event (the floater and the toast read it)"
	# a boar the same day: once a day
	_kill(w, pc, "boar")
	_store_meat(w, store)
	if _regard(w, mates, pc.id) != r1:
		return "a second kill the same day warmed them again: %s -> %s" % [r1, _regard(w, mates, pc.id)]
	# the next day, a deer kept two days before it is brought home: no longer the kill's
	w.time += Clock.DAY
	_kill(w, pc, "deer")
	w.time += 2 * Clock.DAY
	_store_meat(w, store)
	if _regard(w, mates, pc.id) != r1:
		return "meat two days old counted as the kill: %s -> %s" % [r1, _regard(w, mates, pc.id)]
	# and a fresh one on a new day: warms again
	_kill(w, pc, "deer")
	_store_meat(w, store)
	var r2 := _regard(w, mates, pc.id)
	for i in mates.size():
		if float(r2[i]) <= float(r1[i]):
			return "a new day's kill didn't warm %s: %s -> %s" % [mates[i].name, r1, r2]
	return ""


## Parity: a villager's kill, put away by the hourly tier's own putting away, warms their housemates
## (the player among them) toward them; in the bubble through the same store command.
func a_villager_shares_their_kill() -> String:
	var w := _world()
	_to_day(w, _season_day("summer") + 2, 9)
	var hs := _homestead(w)
	var store = hs[0]
	var hale = _who(w, "Hale")
	if hale == null:
		return "no Hale"
	var others: Array = Places.members(w, "homestead").filter(func(m): return m.alive and m.id != hale.id)
	var r0 := _regard(w, others, hale.id)
	_kill(w, hale, "boar")
	Tiers._deposit(w, defs, hale, Places.area(w, "homestead"))
	var r1 := _regard(w, others, hale.id)
	for i in others.size():
		if float(r1[i]) <= float(r0[i]):
			return "%s didn't warm to Hale's boar put away by the hourly tier: %s -> %s" % [others[i].name, r0, r1]
	# a housemate in the bubble, the store command
	var tamsin = _who(w, "Tamsin")
	if tamsin == null:
		return "no Tamsin"
	tamsin.pos = _beside(w, store)
	var mates: Array = Places.members(w, "homestead").filter(func(m): return m.alive and m.id != tamsin.id)
	var t0 := _regard(w, mates, tamsin.id)
	_kill(w, tamsin, "deer")
	var why := _store_meat(w, store, tamsin)
	if why != "":
		return "Tamsin storing: %s" % why
	var t1 := _regard(w, mates, tamsin.id)
	for i in mates.size():
		if float(t1[i]) <= float(t0[i]):
			return "%s didn't warm to Tamsin's deer: %s -> %s" % [mates[i].name, t0, t1]
	return ""


func the_kill_is_remembered_across_a_save() -> String:
	var w := _world()
	_to_day(w, _season_day("summer") + 2, 9)
	var pc = w.pc_entity()
	_homestead(w)
	_kill(w, pc, "deer")
	if not pc.ai.has("kill"):
		return "the kill isn't remembered (ai.kill)"
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	w2._defs = defs
	var hs := _homestead(w2)
	var pc2 = w2.pc_entity()
	if pc2.ai.get("kill") != pc.ai.get("kill"):
		return "ai.kill changed in the save: %s -> %s" % [pc.ai.get("kill"), pc2.ai.get("kill")]
	var r0 := _regard(w2, hs[1], pc2.id)
	_store_meat(w2, hs[0])
	if _regard(w2, hs[1], pc2.id) == r0:
		return "the reloaded kill didn't warm them"
	var r3: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w2, defs, "t"))), defs)
	var w3: World = r3.world
	if w3.pc_entity().ai.get("shared_kill") != pc2.ai.get("shared_kill") or typeof(w3.pc_entity().ai.get("shared_kill")) != TYPE_INT:
		return "the day stamp didn't come back a whole number: %s" % [w3.pc_entity().ai.get("shared_kill")]
	return ""
