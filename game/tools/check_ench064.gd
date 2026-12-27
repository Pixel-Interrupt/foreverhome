extends SceneTree
## 0.64: enchantments (systems/enchant.gd; playtest: "counterspells, auras, enchantments, all sorts
## of cool shit like that"). tests/test_ench064.py runs it.
##   godot --headless --path game --script res://tools/check_ench064.gd [-- --only <name> ...]
##   ... -- --measure [--days N]   what villagers lay over a stretch, and what it does to the land
##   ... -- --fixture /abs/v16.json   writes the format-16 fixture (an enchanted pack and store)

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Enchant := preload("res://sim/systems/enchant.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Work := preload("res://sim/systems/work.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Places := preload("res://sim/systems/places.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const AI := preload("res://sim/systems/ai.gd")
const Codec := preload("res://sim/save/codec.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Store := preload("res://sim/save/store.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Social := preload("res://sim/systems/social.gd")

const WEAVE := "warmth_weave"
const WARD := "warding"
const FLAME := "flame_edge"
const TIRE := "tireless"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if "--measure" in args:
		_measure(int(args[args.find("--days") + 1]) if "--days" in args else 60)
		quit(0)
		return
	if "--fixture" in args:
		quit(_fixture(args[args.find("--fixture") + 1]))
		return
	var failed := 0
	var names := [
			"the_four_are_data", "what_each_takes_to", "stacks_keep_it",
			"the_player_lays_warmth_weave", "the_price_and_the_land", "awry_on_strained_land_is_paid_for_nothing",
			"warding_counts_to_the_cap", "a_warded_shield", "flame_edge_goes_through_armour", "tireless_is_quicker",
			"refused_when_it_should_be", "walking_away_loses_it",
			"it_fades_and_is_told", "dispel_ends_it", "a_save_keeps_it", "a_reload_mid_working_carries_on", "the_fixture_loads",
			"worth_more_while_it_holds", "trade_moves_the_enchanted_one", "a_gift_means_more",
			"maud_teaches_two", "an_older_world_gains_them", "two_are_found_in_ruins",
			"a_villager_weaves_in_autumn", "once_per_thing_and_once_a_day", "they_hold_back_on_strained_land",
			"fighters_gear_in_wolf_season", "the_axe", "away_and_in_the_day_step"]
	for name in names:
		if args.size() > 0 and args[0] == "--only" and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

func _world(day := 3, hour := 10) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}
	w.time = day * Clock.DAY + hour * Clock.HOUR
	return w


func _person(w, name: String):
	for e in w.living_people():
		if e.name == name:
			return e
	return null


func _fill(e) -> void:
	for n in e.needs:
		e.needs[n] = 100.0


func _events(w, kind: String, from := 0) -> Array:
	return w.events.slice(from).filter(func(ev): return String(ev.kind) == kind)


## The player, knowing magic and the four enchantments (and what they build on), needs full.
func _mage(w):
	var pc = w.pc_entity()
	pc.skills["magic"] = 2.0
	for sp in ["hearthglow", "ward", "firebolt", WEAVE, WARD, FLAME, TIRE]:
		if not pc.spells.has(sp):
			pc.spells.append(sp)
	pc.spells.sort()
	_fill(pc)
	return pc


func _give(w, e, item: String, n := 1, q := 0) -> void:
	Inventory.add(e.inventory, item, n, 0.0, q)
	w.ledger_change(item, n)


func _strip(w, e) -> void:
	for s in e.inventory.duplicate():
		w.ledger_change(String(s.item), -int(s.qty))
	e.inventory.clear()


func _cmd(w, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _run(w, seconds: int) -> void:
	Sim.run(w, defs, seconds)


## Lays `spell` on `item` for the player through the command and the hour; "" or why not.
func _lay(w, pc, spell: String, item: String, q := 0) -> String:
	var why := _cmd(w, {"type": "cast", "spell": spell, "item": item, "q": q})
	if why != "":
		return why
	if not Magic.channeling(pc):
		return "no working began"
	var t := 0
	while Magic.channeling(pc) and t < 2 * Clock.HOUR:
		_run(w, 5 * Clock.MINUTE)
		t += 5 * Clock.MINUTE
	return "" if not Magic.channeling(pc) else "the working never ended"


func _beside(w, p: Vector2i) -> Vector2i:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.map.walkable(p + d):
			return p + d
	return p


func _en(e, item: String) -> Dictionary:
	for s in e.inventory:
		if String(s.item) == item and s.has("en"):
			return s.en
	return {}


func _bad(w) -> String:
	var bad = Invariants.check(w, defs)
	return "" if bad.is_empty() else "invariants: %s" % [Array(bad).slice(0, 3)]


func _reload(w):
	var r: Dictionary = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "x"))), defs)
	if r.world != null:
		r.world._defs = defs
		r.world.checks = true
	return r.world


# --- the data --------------------------------------------------------------------------------

func the_four_are_data() -> String:
	var ids := Enchant.ids(defs)
	if ids != [FLAME, TIRE, WARD, WEAVE]:
		return "the enchantments: %s" % [ids]
	var want := {WEAVE: ["clothing", "food", "insulation"], WARD: ["armour", "rest", "armour"], FLAME: ["weapon", "warmth", "blow"], TIRE: ["tool", "water", "work_pace"]}
	for sp in want:
		var d: Dictionary = defs.get_def("spells", sp)
		var fx: Dictionary = d.effect
		if d.kind != "enchant" or String(fx.on) != want[sp][0] or String(d.cast_cost.need) != want[sp][1] or not fx.has(want[sp][2]):
			return "%s: %s" % [sp, d]
		if int(fx.minutes) < 45 or int(fx.minutes) > 90 or float(fx.days) < 20.0:
			return "%s: an hour's working that lasts weeks: %s" % [sp, fx]
		if float(fx.get("lasting_strain", 0.0)) <= 0.0:
			return "%s strains the land no more than a cast" % sp
		if Magic.known_utility(defs, _mage(_world())).has(sp):
			return "%s is listed among the casts" % sp
	if String(defs.get_def("spells", FLAME).effect.blow) != "d4" or int(defs.get_def("spells", WARD).effect.armour) != 1 \
			or float(defs.get_def("spells", WEAVE).effect.insulation) != 4.0 or absf(float(defs.get_def("spells", TIRE).effect.work_pace) - 0.15) > 1e-9:
		return "the numbers moved from the design without a note"
	return ""


func what_each_takes_to() -> String:
	var cases := [[WEAVE, "wool_cloak", true], [WEAVE, "peasant_clothes", true], [WEAVE, "shield", false], [WEAVE, "axe", false],
			[WARD, "hide_cloak", true], [WARD, "wool_cloak", true], [WARD, "iron_cap", true], [WARD, "shield", true], [WARD, "quilted_jerkin", true],
			[WARD, "peasant_clothes", false], [WARD, "spear", false],
			[FLAME, "spear", true], [FLAME, "axe", true], [FLAME, "longbow", true], [FLAME, "hide_cloak", false], [FLAME, "idol", false],
			[TIRE, "axe", true], [TIRE, "knife", true], [TIRE, "pickaxe", true], [TIRE, "spear", false], [TIRE, "wool_cloak", false]]
	for c in cases:
		if not defs.has("items", String(c[1])):
			return "no item %s" % c[1]
		if (Enchant.fits(defs, String(c[0]), String(c[1])) == "") != bool(c[2]):
			return "%s on %s: %s" % [c[0], c[1], Enchant.fits(defs, String(c[0]), String(c[1]))]
	return ""


func stacks_keep_it() -> String:
	var en := {"id": WARD, "until": 1000 * Clock.DAY}
	var a := []
	Inventory.add(a, "hide_cloak", 2)
	Inventory.add(a, "hide_cloak", 1, 0.0, 0, en)
	Inventory.add(a, "hide_cloak", 1, 0.0, 0, {"id": WARD, "until": 999 * Clock.DAY})
	Inventory.add(a, "hide_cloak", 1, 0.0, 0, en)
	if a.size() != 3 or Inventory.count_exact(a, "hide_cloak", 0, en) != 2 or Inventory.count(a, "hide_cloak") != 5:
		return "merging: %s" % [a]
	var got := Inventory.take(a, "hide_cloak", 2)
	if int(got.qty) != 2 or got.parts.any(func(p): return not p[3].is_empty()):
		return "a plain take took an enchanted one first: %s" % [got]
	var b := []
	Inventory.give(b, "hide_cloak", Inventory.take(a, "hide_cloak", 3))
	if Inventory.count_exact(b, "hide_cloak", 0, en) != 2 or Inventory.count_exact(b, "hide_cloak", 0, {"id": WARD, "until": 999 * Clock.DAY}) != 1:
		return "a move lost it: %s" % [b]
	var c := []
	Inventory.move(b, c, "hide_cloak", 1, Inventory.LOWEST, WARD)
	if Inventory.count(c, "hide_cloak") != 1 or Inventory.en_of(c[0]).is_empty():
		return "a move by enchantment: %s" % [c]
	var k := Inventory.key("hide_cloak", 1, en)
	if Inventory.key_item(k) != "hide_cloak" or Inventory.key_grade(k) != 1 or not Inventory.same_en(Inventory.key_en(k), en) or Inventory.key("x", 0) != "x":
		return "the trade key: %s" % k
	var plain := Inventory.key("spear", 2)
	if Inventory.key_item(plain) != "spear" or Inventory.key_grade(plain) != 2 or not Inventory.key_en(plain).is_empty():
		return "a graded key: %s" % plain
	return ""


# --- laying one --------------------------------------------------------------------------------

func the_player_lays_warmth_weave() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "wool_cloak")
	var warm0 := Needs.carried_property(defs, pc, "insulation")
	var t0 := w.time
	var why := _lay(w, pc, WEAVE, "wool_cloak")
	if why != "":
		return why
	var took := w.time - t0
	if took < 55 * Clock.MINUTE or took > 70 * Clock.MINUTE:
		return "the working took %d min" % (took / 60)
	var en := _en(pc, "wool_cloak")
	if en.is_empty():
		return "nothing marked: %s" % [pc.inventory]
	if int(en.until) % Clock.DAY != 0 or int(en.until) - t0 > 30 * Clock.DAY or int(en.until) - t0 < 29 * Clock.DAY:
		return "it lasts until %d (from %d)" % [int(en.until), t0]
	var warm1 := Needs.carried_property(defs, pc, "insulation")
	if absf(warm1 - warm0 - 4.0) > 1e-6:
		return "warmth %s -> %s" % [warm0, warm1]
	if _events(w, "enchanted").size() != 1:
		return "events: %s" % [_events(w, "enchanted")]
	# with a plain one beside it, the woven one is worn (the warmer)
	_give(w, pc, "wool_cloak")
	if not Needs.worn_stacks(defs, pc).cloak.has("en") or absf(Needs.carried_property(defs, pc, "insulation") - warm1) > 1e-6:
		return "the plain cloak is worn over the woven one"
	return _bad(w)


func the_price_and_the_land() -> String:
	var w := _world()
	var pc = _mage(w)
	_give(w, pc, "axe")
	var place := Strain.place_of(w, defs, pc)
	var before := Strain.strain_of(w, place)
	var water0 := float(pc.needs.water)
	if _lay(w, pc, TIRE, "axe") != "":
		return "not laid"
	var paid := water0 - float(pc.needs.water)
	# an hour's thirst on top of the price; the price itself, 30, is the cast event's
	var cast: Array = _events(w, "cast").filter(func(ev): return String(ev.data.spell) == TIRE)
	if cast.size() != 1 or absf(float(cast[0].data.drain) - 30.0) > 1e-6 or paid < 30.0:
		return "the price: %s (water down %s)" % [cast, paid]
	var strained := Strain.strain_of(w, place) - before
	var a_cast := 30.0 * float(defs.config.balance.per_drain)
	if place == "" or absf(strained - 2.0 * a_cast) > 0.002:
		return "the land took %s (a cast's %s, twice for a working that lasts)" % [strained, a_cast]
	return _bad(w)


func awry_on_strained_land_is_paid_for_nothing() -> String:
	var w := _world()
	var pc = _mage(w)
	_give(w, pc, "axe")
	var place := Strain.place_of(w, defs, pc)
	var pe = w.entities[int(w.place_ids[place])]
	var c: Dictionary = defs.config.balance
	var awry := 0
	var laid := 0
	for i in 40:
		pe.ai["strain"] = int(round(float(c.full_at) * 1000.0))
		_fill(pc)
		pc.ai.erase("enchanted")
		for s in pc.inventory:
			s.erase("en")
		var e0 := w.events.size()
		if Enchant.lay(w, defs, pc, TIRE, "axe", 0, pc):
			laid += 1
		elif not _events(w, "cast_awry", e0).is_empty():
			awry += 1
	if awry < 8 or laid < 8:
		return "at full strain, %d of 40 went awry and %d took (half should)" % [awry, laid]
	return ""


func warding_counts_to_the_cap() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "hide_cloak")
	var a0 := Needs.carried_armour(defs, pc)
	if _lay(w, pc, WARD, "hide_cloak") != "":
		return "not laid"
	var a1 := Needs.carried_armour(defs, pc)
	if a1 != a0 + 1:
		return "armour %d -> %d" % [a0, a1]
	for it in ["iron_cap", "quilted_jerkin", "shield"]:
		_give(w, pc, it)
	pc.stance = {"intent": "defensive", "method": "melee"}
	_give(w, pc, "spear")
	var all: int = Arms.armour(defs, pc, "melee")
	if all != Needs.ARMOUR_MAX:
		return "cap + jerkin + warded cloak + shield: %d (the most is %d)" % [all, Needs.ARMOUR_MAX]
	return _bad(w)


func a_warded_shield() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "shield")
	var b0 := int(Arms.shield(defs, pc).block)
	if _lay(w, pc, WARD, "shield") != "":
		return "not laid"
	var sh := Arms.shield(defs, pc)
	if int(sh.block) != b0 + 1 or not sh.has("en"):
		return "the shield: %s (was %d)" % [sh, b0]
	return ""


## 1.2 (tools_wear): a blow wears the club (breaks_in_use 0.03), so 200 blows broke it before the
## spell could be laid ("not laid"): the club holds here, as the board does in check_combat095.
func flame_edge_goes_through_armour() -> String:
	var cd: Dictionary = defs.get_def("items", "club")
	var br = cd.get("breaks_in_use", 0.0)
	cd["breaks_in_use"] = 0.0
	var msg := _flame_edge_goes_through_armour()
	cd["breaks_in_use"] = br
	return msg


func _flame_edge_goes_through_armour() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "club")
	pc.stance = {"intent": "aggressive", "method": "melee"}
	var foe = _person(w, "Orrin")
	_strip(w, foe)
	for it in ["iron_cap", "leather_jerkin", "hide_cloak", "shield"]:   # 0.88 changed it: leather (2) for quilted (now 1), still the cap's 5
		_give(w, foe, it)
	foe.stance = {"intent": "defensive", "method": "melee"}
	if Combat.armour_of(defs, foe, w) != Needs.ARMOUR_MAX:
		return "the foe's armour %d" % Combat.armour_of(defs, foe, w)
	var plain := _blows(w, pc, foe, 200)
	if _lay(w, pc, FLAME, "club") != "":
		return "not laid"
	if not Arms.weapon(defs, pc, "melee").has("edge"):
		return "the club in hand has no edge: %s" % [Arms.weapon(defs, pc, "melee")]
	var lit := _blows(w, pc, foe, 200)
	# d4's mean is 2.5, and armour doesn't take it
	if lit - plain < 2.0 or lit - plain > 3.0:
		return "a blow on armour 5: %.2f plain, %.2f flame-edged" % [plain, lit]
	# a ward turns some of the burn
	foe.ai["ward"] = {"spell": "ward", "until": w.time + 3600, "by": pc.id}
	var warded := _blows(w, pc, foe, 200)
	foe.ai.erase("ward")
	if warded >= lit - 0.5:
		return "a ward turned none of it: %.2f against %.2f" % [warded, lit]
	var ev: Array = _events(w, "attacked").filter(func(x): return x.data.has("edge"))
	if ev.is_empty():
		return "no blow told its burn"
	return ""


func _blows(w, a, t, n: int) -> float:
	var sum := 0
	for i in n:
		t.hp = int(t.hp_max)
		t.attributes["strength"] = 10
		t.wounds = 0
		t.injuries = []
		sum += int(Combat.attack(w, defs, a, t).damage)
	a.combat = {}
	t.combat = {}
	return float(sum) / float(n)


func tireless_is_quicker() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "axe")
	var pid := "fell_timber"
	var s0 := Work.labour_seconds(defs, pc, pid)
	if _lay(w, pc, TIRE, "axe") != "":
		return "not laid"
	_fill(pc)
	var s1 := Work.labour_seconds(defs, pc, pid)
	if absf(float(s1) / float(s0) - 0.85) > 0.01:
		return "felling %d s -> %d s" % [s0, s1]
	return ""


func refused_when_it_should_be() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "wool_cloak")
	var cases := []
	cases.append([_cmd(w, {"type": "cast", "spell": WEAVE, "item": "peasant_clothes"}), "isn't carrying"])
	cases.append([_cmd(w, {"type": "cast", "spell": WEAVE, "item": "axe"}), "takes only to something worn"])
	cases.append([_cmd(w, {"type": "cast", "spell": FLAME, "item": "wool_cloak"}), "takes only to a weapon"])
	var maud = _person(w, "Maud")
	cases.append([_cmd(w, {"type": "cast", "spell": WEAVE, "item": "wool_cloak", "holder": maud.id}), "own household"])
	pc.needs["food"] = 20.0
	cases.append([_cmd(w, {"type": "cast", "spell": WEAVE, "item": "wool_cloak"}), "more than"])
	_fill(pc)
	pc.spells.erase(TIRE)
	_give(w, pc, "axe")
	cases.append([_cmd(w, {"type": "cast", "spell": TIRE, "item": "axe"}), "doesn't know"])
	cases.append([Magic.can_cast(w, defs, pc, WEAVE, pc), "Enchant"])
	for c in cases:
		if not String(c[0]).contains(String(c[1])):
			return "wanted '%s', got '%s'" % [c[1], c[0]]
	if _lay(w, pc, WEAVE, "wool_cloak") != "":
		return "not laid"
	var again := _cmd(w, {"type": "cast", "spell": WEAVE, "item": "wool_cloak"})
	if not again.contains("enchanted already"):
		return "a second weave: %s" % again
	if pc.action != null:
		return "a refused working left an action"
	return ""


func walking_away_loses_it() -> String:
	var w := _world()
	var pc = _mage(w)
	_give(w, pc, "axe")
	var water := float(pc.needs.water)
	if _cmd(w, {"type": "cast", "spell": TIRE, "item": "axe"}) != "":
		return "not begun"
	_run(w, 10 * Clock.MINUTE)
	_cmd(w, {"type": "walk_to", "x": pc.pos.x + 3, "y": pc.pos.y})
	_run(w, 2 * Clock.HOUR)
	if not _en(pc, "axe").is_empty() or not _events(w, "enchanted").is_empty() or not _events(w, "cast").filter(func(ev): return String(ev.data.spell) == TIRE).is_empty():
		return "laid or paid after walking off"
	if water - float(pc.needs.water) > 15.0:
		return "the price was taken: water %s -> %s" % [water, pc.needs.water]
	return ""


# --- lasting, fading, Dispel, saves ------------------------------------------------------------

func it_fades_and_is_told() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "wool_cloak", 2)
	if _lay(w, pc, WEAVE, "wool_cloak") != "":
		return "not laid"
	var until := int(_en(pc, "wool_cloak").until)
	w.time = until - Clock.HOUR
	Enchant.day(w, defs)
	if _en(pc, "wool_cloak").is_empty():
		return "faded an hour early"
	w.time = until + 5 * Clock.MINUTE
	var e0 := w.events.size()
	Enchant.day(w, defs)
	if not _en(pc, "wool_cloak").is_empty() or pc.inventory.size() != 1 or int(pc.inventory[0].qty) != 2:
		return "after its time: %s" % [pc.inventory]
	var told := _events(w, "enchant_faded", e0)
	if told.size() != 1 or String(told[0].data.why) != "faded" or int(told[0].who[0]) != pc.id:
		return "told: %s" % [told]
	# in a store too, and in the live day's turn
	var w2 := _world()
	var hut = Places.store(w2, defs, w2.pc_entity(), Places.home_area(w2, w2.pc_entity()))
	Inventory.add(hut.storage, "wool_cloak", 1, 0.0, 0, {"id": WEAVE, "until": (Clock.day(w2.time) + 1) * Clock.DAY})
	w2.ledger_change("wool_cloak", 1)
	_run(w2, Clock.DAY)
	for s in hut.storage:
		if s.has("en"):
			return "a store's lasted past its day's turn"
	return _bad(w2)


func dispel_ends_it() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "wool_cloak")
	_give(w, pc, "axe")
	if _lay(w, pc, WEAVE, "wool_cloak") != "":
		return "not laid"
	_fill(pc)
	pc.ai.erase("enchanted")
	if _lay(w, pc, TIRE, "axe") != "":
		return "axe not laid"
	if Enchant.carried(pc).size() != 2:
		return "carried: %s" % [Enchant.carried(pc)]
	var maud = _person(w, "Maud")
	var e0 := w.events.size()
	var ended := Enchant.dispel(w, defs, pc, "axe", maud.id)
	if ended != [["axe", TIRE]] or not _en(pc, "axe").is_empty() or _en(pc, "wool_cloak").is_empty():
		return "one item: %s, %s" % [ended, pc.inventory]
	var told := _events(w, "enchant_faded", e0)
	if told.size() != 1 or String(told[0].data.why) != "dispelled" or int(told[0].data.by) != maud.id or not maud.id in told[0].who:
		return "told: %s" % [told]
	if Enchant.dispel(w, defs, pc).size() != 1 or not Enchant.carried(pc).is_empty():
		return "the rest"
	var hut = Places.store(w, defs, pc, Places.home_area(w, pc))
	Inventory.add(hut.storage, "axe", 1, 0.0, 0, {"id": TIRE, "until": w.time + Clock.DAY * 3})
	w.ledger_change("axe", 1)
	if Enchant.dispel(w, defs, hut).size() != 1 or hut.storage.any(func(s): return s.has("en")):
		return "a store's"
	return _bad(w)


func a_save_keeps_it() -> String:
	var w := _world()
	var pc = _mage(w)
	_give(w, pc, "wool_cloak")
	if _lay(w, pc, WEAVE, "wool_cloak") != "":
		return "not laid"
	var hut = Places.store(w, defs, pc, Places.home_area(w, pc))
	var en := {"id": WARD, "until": 40 * Clock.DAY}
	Inventory.add(hut.storage, "shield", 1, 0.0, 1, en)
	w.ledger_change("shield", 1)
	var mine := _en(pc, "wool_cloak")
	var r = _reload(w)
	if r == null:
		return "didn't load"
	if not Inventory.same_en(_en(r.pc_entity(), "wool_cloak"), mine) or not _en(r.pc_entity(), "wool_cloak").until is int:
		return "the pack's: %s" % [r.pc_entity().inventory]
	var found := false
	for st in r.structures:
		if int(st.id) == int(hut.id):
			found = Inventory.count_exact(st.get("storage", []), "shield", 1, en) == 1
	if not found:
		return "the store's shield lost its warding"
	var d: Dictionary = Codec.to_dict(w, defs, "x")
	if int(d.format_version) != Migrate.LATEST or Migrate.LATEST < 16:   # (0.79: the format moved on to 17)
		return "format %s" % d.format_version
	# a spell gone from the data: the thing is kept, plain
	var raw: Dictionary = JSON.parse_string(JSON.stringify(d))
	for e in raw.entities:
		for s in e.inventory:
			if s.has("en"):
				s.en.id = "no_such_spell"
	var r2: Dictionary = Codec.from_dict(raw, defs)
	if r2.world == null or Inventory.count(r2.world.pc_entity().inventory, "wool_cloak") != 1 or not Enchant.carried(r2.world.pc_entity()).is_empty():
		return "an unknown enchantment"
	return ""


func a_reload_mid_working_carries_on() -> String:
	var w := _world()
	var pc = _mage(w)
	_give(w, pc, "axe")
	if _cmd(w, {"type": "cast", "spell": TIRE, "item": "axe"}) != "":
		return "not begun"
	_run(w, 20 * Clock.MINUTE)
	var r = _reload(w)
	_run(w, Clock.HOUR)
	_run(r, Clock.HOUR)
	var a := _en(w.pc_entity(), "axe")
	var b := _en(r.pc_entity(), "axe")
	if a.is_empty() or not Inventory.same_en(a, b):
		return "%s vs %s" % [a, b]
	return ""


func the_fixture_loads() -> String:
	var path := ProjectSettings.globalize_path("res://").path_join("../fixtures/saves/v16_enchanted.json")
	if not FileAccess.file_exists(path):
		return "no fixture at %s" % path
	var r := Store.read_world_file(path, defs)
	if r.get("world") == null:
		return "didn't load: %s" % [r]
	var w = r.world
	var on_pc := Enchant.carried(w.pc_entity())
	var stored := 0
	for st in w.structures:
		for s in st.get("storage", []):
			stored += 1 if s.has("en") else 0
	if on_pc.size() < 2 or stored < 1:
		return "the fixture's enchantments: pack %s, stores %d" % [on_pc, stored]
	return ""


func _fixture(path: String) -> int:
	var w := _world(32, 10)
	var pc = _mage(w)
	_give(w, pc, "wool_cloak")
	_give(w, pc, "axe")
	_lay(w, pc, WEAVE, "wool_cloak")
	_fill(pc)
	pc.ai.erase("enchanted")
	_lay(w, pc, TIRE, "axe")
	var hut = Places.store(w, defs, pc, Places.home_area(w, pc))
	Inventory.add(hut.storage, "shield", 1, 0.0, 0, {"id": WARD, "until": Enchant.until_from(w, defs, WARD)})
	w.ledger_change("shield", 1)
	var d: Dictionary = Codec.to_dict(w, defs, "0.64.0")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(Codec.to_json(d, " "))
	f.close()
	print("wrote %s (format %d): %d in the pack" % [path, int(d.format_version), Enchant.carried(pc).size()])
	return 0


# --- worth -------------------------------------------------------------------------------------

func worth_more_while_it_holds() -> String:
	var w := _world()
	var t = _person(w, "Orrin")
	var en := {"id": WARD, "until": Enchant.until_from(w, defs, WARD)}
	var base := Trade.value(w, defs, t, "hide_cloak")
	var full := Trade.value(w, defs, t, Inventory.key("hide_cloak", 0, en))
	if absf(full / base - 1.3) > 0.01:
		return "fresh: x%.3f" % (full / base)
	var span := int(Enchant.days(defs, WARD) * Clock.DAY)
	var at := []
	for share in [0.6, 0.5, 0.25, 0.0]:
		w.time = int(en.until) - int(span * share)
		at.append(Trade.value(w, defs, t, Inventory.key("hide_cloak", 0, en)) / Trade.value(w, defs, t, "hide_cloak"))
	if absf(at[0] - 1.3) > 0.01 or absf(at[1] - 1.3) > 0.01 or absf(at[2] - 1.15) > 0.01 or absf(at[3] - 1.0) > 0.01:
		return "x by time left (0.6, 0.5, 0.25, 0): %s" % [at]
	if not Trade.key_words(defs, Inventory.key("hide_cloak", 0, en)).begins_with("warded"):
		return "the words: %s" % Trade.key_words(defs, Inventory.key("hide_cloak", 0, en))
	return ""


func trade_moves_the_enchanted_one() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "hide_cloak", 2)
	if _lay(w, pc, WARD, "hide_cloak") != "":
		return "not laid"
	var orrin = _person(w, "Orrin")
	pc.pos = _beside(w, orrin.pos)
	Tiers.update(w, defs)
	if orrin.tier != 1:
		return "Orrin isn't in the bubble"
	Social.shift(w, orrin.id, pc.id, 60.0)
	var en := _en(pc, "hide_cloak")
	var key := Inventory.key("hide_cloak", 0, en)
	var listed := Trade.on_offer(w, defs, pc).map(func(x): return String(x.item))
	if not key in listed or not "hide_cloak" in listed:
		return "on offer: %s" % [listed]
	var why := Trade.offer(w, defs, pc, orrin, {key: 1}, {})
	if why != "":
		return why
	var reply: Array = _events(w, "reply")
	if reply.is_empty() or String(reply[-1].data.kind) != "agreed":
		return "not agreed: %s" % [reply]
	if not _en(pc, "hide_cloak").is_empty() or Inventory.count(pc.inventory, "hide_cloak") != 1:
		return "the asker kept the warded one: %s" % [pc.inventory]
	var theirs := false
	for src in Trade.sources(w, defs, orrin):
		theirs = theirs or Inventory.count_exact(src, "hide_cloak", 0, en) == 1
	if not theirs:
		return "Orrin hasn't got it warded"
	if Trade.count_key(pc.inventory, "hide_cloak") != 1:
		return "a plain key counts %d" % Trade.count_key(pc.inventory, "hide_cloak")
	return _bad(w)


func a_gift_means_more() -> String:
	var w := _world()
	var pc = _mage(w)
	_strip(w, pc)
	_give(w, pc, "spear", 2)
	if _lay(w, pc, FLAME, "spear") != "":
		return "not laid"
	var hale = _person(w, "Hale")
	var gifts := Kindness.gifts(w, defs, pc, hale)
	var plain := -1.0
	var lit := -1.0
	for g in gifts:
		if String(g[0]) == "spear":
			if g[4].is_empty():
				plain = float(g[2])
			else:
				lit = float(g[2])
	if plain <= 0.0 or lit <= plain:
		return "gift warmth plain %s, flame-edged %s" % [plain, lit]
	hale.pos = pc.pos + Vector2i(1, 0)
	if _cmd(w, {"type": "gift", "of": hale.id, "item": "spear", "en": FLAME}) != "":
		return "the gift was refused"
	if _en(hale, "spear").is_empty() or not _en(pc, "spear").is_empty():
		return "the plain spear went"
	return _bad(w)


# --- learning ----------------------------------------------------------------------------------

func maud_teaches_two() -> String:
	var w := _world()
	var maud = _person(w, "Maud")
	if not maud.spells.has(WEAVE) or not maud.spells.has(WARD) or maud.spells.has(FLAME) or maud.spells.has(TIRE):
		return "Maud's spells: %s" % [maud.spells]
	var pc = w.pc_entity()
	pc.skills["magic"] = 1.0
	pc.spells = ["hearthglow"]
	if not WEAVE in Magic.teachable(defs, maud, pc) or Magic.can_learn(defs, pc, WEAVE) != "":
		return "Warmth-weave can't be taught: %s" % Magic.can_learn(defs, pc, WEAVE)
	if Magic.can_learn(defs, pc, WARD) == "":
		return "Warding taught to someone without Ward"
	return ""


func an_older_world_gains_them() -> String:
	var w := _world()
	var d: Dictionary = JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "x")))
	for e in d.entities:
		if String(e.get("name", "")) == "Maud":
			e.spells = e.spells.filter(func(s): return not String(s) in [WEAVE, WARD])
	var r: Dictionary = Codec.from_dict(d, defs)
	var maud = _person(r.world, "Maud")
	if not maud.spells.has(WEAVE) or not maud.spells.has(WARD):
		return "Maud on load: %s" % [maud.spells]
	return ""


func two_are_found_in_ruins() -> String:
	var where := {}
	for sid in defs.ids("structures"):
		for f in defs.get_def("structures", sid).get("finds", []):
			if String(f.get("what", "")) == "spell":
				for sp in f.get("spells", []):
					where[String(sp)] = where.get(String(sp), []) + [sid]
	if not where.has(FLAME) or not where.has(TIRE):
		return "found where: %s" % [where]
	return ""


# --- villagers ---------------------------------------------------------------------------------

## Hale (homestead), knowing magic and `spells`, needs full, in the bubble beside the player.
func _caster(w, spells: Array):
	var hale = _person(w, "Hale")
	_stock(w, hale)
	hale.skills["magic"] = 2.0
	for sp in spells:
		if not hale.spells.has(sp):
			hale.spells.append(sp)
	hale.spells.sort()
	_fill(hale)
	return hale


## A home laid in for the winter (food, firewood, water): nothing more pressing than the working.
func _stock(w, e) -> void:
	var hut = Places.store(w, defs, e, Places.home_area(w, e))
	for it in [["dried_berries", 400], ["firewood", 120], ["water", 60], ["dried_meat", 100]]:
		Inventory.add(hut.storage, String(it[0]), int(it[1]))
		w.ledger_change(String(it[0]), int(it[1]))


func a_villager_weaves_in_autumn() -> String:
	var w := _world(31, 9)   # autumn day 2
	var hale = _caster(w, ["hearthglow", WEAVE])
	_give(w, hale, "wool_cloak")
	var j := Enchant.job(w, defs, hale)
	if j.is_empty() or String(j.spell) != WEAVE or int(j.holder) != hale.id:
		return "the job: %s" % [j]
	var summer := _world(20, 9)
	var h2 = _caster(summer, ["hearthglow", WEAVE])
	_give(summer, h2, "wool_cloak")
	if not Enchant.job(summer, defs, h2).is_empty():
		return "weaving in summer"
	var e0 := w.events.size()
	for i in 24:
		_fill(hale)
		_run(w, Clock.HOUR)
		if not _events(w, "enchanted", e0).is_empty():
			break
	var done := _events(w, "enchanted", e0)
	if done.is_empty() or int(done[0].who[0]) != hale.id:
		return "Hale never wove in a day (goal %s)" % hale.ai.get("goal", "")
	if Enchant.carried(hale).is_empty():
		return "nothing on Hale's clothes: %s" % [hale.inventory]
	return _bad(w)


func once_per_thing_and_once_a_day() -> String:
	var w := _world(31, 9)
	var hale = _caster(w, ["hearthglow", WEAVE])
	_strip(w, hale)
	_give(w, hale, "wool_cloak")
	_give(w, hale, "peasant_clothes")
	var j := Enchant.job(w, defs, hale)
	if not Enchant.now(w, defs, hale, j):
		return "not laid"
	if not Enchant.job(w, defs, hale).is_empty():
		return "a second the same day"
	w.time += Clock.DAY
	_fill(hale)
	var j2 := Enchant.job(w, defs, hale)
	if j2.is_empty() or Inventory.count_exact(hale.inventory, String(j2.item), int(j2.q), {}) <= 0:
		return "the next day: %s" % [j2]
	Enchant.now(w, defs, hale, j2)
	w.time += Clock.DAY
	_fill(hale)
	if not Enchant.job(w, defs, hale).is_empty():
		return "laid again on what's enchanted: %s" % [Enchant.job(w, defs, hale)]
	# short of food (under the weak stage after the price): not
	hale.needs["food"] = 45.0
	for s in hale.inventory:
		s.erase("en")
	if not Enchant.job(w, defs, hale).is_empty():
		return "laid at food 45"
	return ""


func they_hold_back_on_strained_land() -> String:
	var w := _world(31, 9)
	var hale = _caster(w, ["hearthglow", WEAVE])
	_give(w, hale, "wool_cloak")
	var place := Places.home_id(w, hale)
	var pe = w.entities[int(w.place_ids[place])]
	var c: Dictionary = defs.config.balance
	pe.ai["strain"] = int(round((float(c.felt_from) + 0.5 * (float(c.full_at) - float(c.felt_from))) * 1000.0))
	hale.skills["magic"] = 3.0   # a reader of the land
	if not Strain.holds_back(w, defs, hale):
		return "Hale doesn't know the land strained"
	if not Enchant.job(w, defs, hale).is_empty():
		return "laid on strained land"
	return ""


func fighters_gear_in_wolf_season() -> String:
	var w := _world(18, 9)   # summer, autumn next: wolves due
	var hale = _caster(w, ["ward", WARD, "firebolt", FLAME])
	var tamsin = _person(w, "Tamsin")
	_strip(w, tamsin)
	_give(w, tamsin, "hide_cloak")
	_give(w, tamsin, "spear")
	tamsin.stance = {"intent": "defensive", "method": "melee"}
	_strip(w, hale)
	hale.stance = {"intent": "flee", "method": "melee"}
	var j := Enchant.job(w, defs, hale)
	if j.is_empty() or int(j.holder) != tamsin.id or not String(j.spell) in [WARD, FLAME]:
		return "the job: %s" % [j]
	# laid in the bubble: Hale walks beside Tamsin and works it
	var e0 := w.events.size()
	for i in 30:
		_fill(hale)
		_run(w, Clock.HOUR)
		if not _events(w, "enchanted", e0).is_empty():
			break
	var done := _events(w, "enchanted", e0)
	if done.is_empty() or not String(done[0].data.spell) in [WARD, FLAME]:
		return "nothing laid on a fighter's gear: %s (goal %s)" % [done, hale.ai.get("goal", "")]
	var holder = w.entities[int(done[0].data.get("holder", hale.id))]
	if Places.home_id(w, holder) != Places.home_id(w, hale) or String(holder.stance.get("intent", "")) == "flee":
		return "laid on %s's gear (%s)" % [holder.name, holder.stance]
	# spring, no word of a threat: nothing
	var w2 := _world(3, 9)
	var h2 = _caster(w2, ["ward", WARD])
	var t2 = _person(w2, "Tamsin")
	_give(w2, t2, "hide_cloak")
	if not Enchant.job(w2, defs, h2).is_empty():
		return "warding in spring with nothing near: %s" % [Enchant.job(w2, defs, h2)]
	t2.ai["threat_until"] = w2.time + Clock.DAY
	if Enchant.job(w2, defs, h2).is_empty():
		return "word of a threat near and no warding"
	return _bad(w)


func the_axe() -> String:
	var w := _world(3, 9)
	var hale = _caster(w, [TIRE])
	var tamsin = _person(w, "Tamsin")
	_strip(w, hale)
	_strip(w, tamsin)
	_give(w, tamsin, "axe")
	tamsin.ai["tool"] = "axe"
	var j := Enchant.job(w, defs, hale)
	if j.is_empty() or String(j.item) != "axe" or int(j.holder) != tamsin.id:
		return "the job: %s" % [j]
	return ""


func away_and_in_the_day_step() -> String:
	# tier 2's hour: the arm casts it whole
	var w := _world(31, 9)
	var hale = _caster(w, ["hearthglow", WEAVE])
	_give(w, hale, "wool_cloak")
	if Enchant.job(w, defs, hale).is_empty():
		return "no job away"
	hale.tier = 2
	hale.action = null
	for i in 12:
		_fill(hale)
		Tiers.step(w, defs, hale)
		w.time += Clock.HOUR
		if not Enchant.carried(hale).is_empty():
			break
	if Enchant.carried(hale).is_empty():
		return "nothing laid in 12 hours away (goal %s, job %s, opts %s)" % [hale.ai.get("goal", ""), Enchant.job(w, defs, hale), AI.choose(w, defs, hale)]
	# the day step: a member's day gives an hour to it
	var w2 := _world(31, 0)
	var h2 = _caster(w2, ["hearthglow", WEAVE])
	_give(w2, h2, "wool_cloak")
	var used := Enchant.member_day(w2, defs, h2, 10.0)
	if absf(used - 1.0) > 1e-6 or Enchant.carried(h2).is_empty():
		return "the day step: %s h, %s" % [used, Enchant.carried(h2)]
	# and a skip lays and fades them
	var w3 := _world(30, 0)
	var h3 = _caster(w3, ["hearthglow", WEAVE])
	var laid := 0
	var faded := 0
	for d in 40:
		_fill(h3)
		var e0 := w3.events.size()
		Chronicle.day(w3, defs)
		laid += _events(w3, "enchanted", e0).size()
		faded += _events(w3, "enchant_faded", e0).size()
	if laid < 1 or faded < 1:
		return "a 40-day skip: %d laid, %d faded" % [laid, faded]
	return ""


# --- measuring (not a check) ---------------------------------------------------------------------

## A world where the homestead's Hale and Brackenford's Bree know all four, from late summer: what
## they lay, live, and what it does to the land at home.
func _measure(days: int) -> void:
	var w := _world(25, 6)
	w.checks = false
	for name in ["Hale", "Bree", "Maud"]:
		var e = _person(w, name)
		e.skills["magic"] = maxf(2.0, float(e.skills.get("magic", 0.0)))
		for sp in ["hearthglow", "ward", "firebolt", WEAVE, WARD, FLAME, TIRE]:
			if not e.spells.has(sp):
				e.spells.append(sp)
		e.spells.sort()
	var by := {}
	var peak := {}
	var e0 := w.events.size()
	for d in days:
		_run(w, Clock.DAY)
		for place in ["homestead", "brackenford", "hermitage"]:
			peak[place] = maxf(float(peak.get(place, 0.0)), Strain.strain_of(w, place))
	for ev in _events(w, "enchanted", e0):
		var k := "%s %s %s" % [w.entities[int(ev.who[0])].name, ev.data.spell, ev.data.item]
		by[k] = int(by.get(k, 0)) + 1
	print("measure: %d days live from late summer" % days)
	var ks: Array = by.keys()
	ks.sort()
	for k in ks:
		print("  %s x%d" % [k, by[k]])
	print("  faded: %d" % _events(w, "enchant_faded", e0).size())
	print("  strain peak: %s; severity at home now %.2f" % [peak, Strain.severity(w, defs, "homestead")])
