extends SceneTree
## 1.2 Industrial (docs/INDUSTRIAL_120_PLAN.md), the smiths' side:
##  - tools_wear: tools and weapons wear out, stone soonest, then iron, steel last (Tools.wear_out,
##    Tools.hammer_wear, Combat._weapon_wear); a household without its tool wants another.
##  - steel: a smith of 30 (1.3 steel_level_30; 20 in 1.2) makes steel from iron and charcoal; steel tools and weapons are one grade
##    better than iron, and smiths keep and forge them.
##  - smelter: a stone smiths' building that smelts two blooms a round where a forge smelts one.
##  - ground_wreck: Do -> Dig the ground out: stone, now and then ore, and spoil that heals in
##    decades and strains the land (systems/spoil.gd); industrial villages do it too.
##  - new_seams: a new ore or silver seam shows on a rock hill now and then, and word goes round.
## tests/test_industry120.py runs it.
##   godot --headless --path game --script res://tools/check_industry120.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Building := preload("res://sim/systems/building.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const EventText := preload("res://view/event_text.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Spoil := preload("res://sim/systems/spoil.gd")
const Seams := preload("res://sim/systems/seams.gd")
const Tales := preload("res://sim/systems/tales.gd")
const Prospect := preload("res://sim/systems/prospect.gd")
const Mint := preload("res://sim/systems/mint.gd")
const News := preload("res://sim/systems/news.gd")
const Selling := preload("res://sim/systems/selling.gd")
const AI := preload("res://sim/systems/ai.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Parties := preload("res://sim/systems/parties.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Social := preload("res://sim/systems/social.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Skip := preload("res://sim/systems/skip.gd")
const AWAY := Vector2i(2, 2)
const UTC := "2026-01-01T00:00:00Z"

var defs: Defs

const SCENARIOS := [
	"tools_wear_stone_soonest_then_iron", "a_household_wants_the_tool_that_broke", "weapons_wear_on_blows_landed",
	"hammers_wear_with_building", "wear_goes_on_the_same_after_a_reload",
	"steel_is_a_grade_past_iron", "only_a_master_smith_makes_steel", "a_master_smiths_village_makes_steel_tools",
	"a_smelter_smelts_two_blooms_a_round", "a_smiths_village_raises_and_works_a_smelter",
	"the_player_digs_the_ground_out", "spoil_heals_over_decades", "a_mining_village_digs_out_ground",
	"wrecked_ground_goes_on_the_same_after_a_reload",
	"a_new_seam_turns_up_in_a_rock_hill", "seams_turn_up_now_and_then", "a_seam_goes_on_the_same_after_a_reload",
	"making_to_sell_is_weighed_against_the_land", "a_household_makes_to_sell_on_stripped_land",
	"a_short_village_sends_its_caravan_to_whoever_pays_most", "the_caravan_brings_food_home_for_goods",
	"selling_goes_on_the_same_after_a_reload",
	"a_short_smith_feeds_before_forging", "the_selling_drive_brings_food_home",
	"only_who_knows_the_craft_makes_it_and_it_goes_where_it_belongs",
	"a_short_smiths_village_sends_a_party_on_its_own",
	"a_village_without_a_forge_sends_for_a_tool", "a_clash_wears_the_fighters_arms",
	"a_village_fed_by_its_caravans_holds_its_people",
	"a_smiths_village_sends_a_work_party", "a_village_short_of_ore_sends_one_on_its_own", "a_work_party_by_the_numbers_fills_the_stores",
	"the_player_leads_or_joins_a_work_party", "a_work_party_goes_on_the_same_after_a_reload",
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


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _stock(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _take(w: World, stacks: Array, item: String, n := 1 << 20) -> void:
	var had := Inventory.count(stacks, item)
	if had <= 0:
		return
	Inventory.take(stacks, item, mini(n, had))
	w.ledger_change(item, -mini(n, had))


func _p(item: String) -> float:
	return float(defs.get_def("items", item).get("breaks_in_use", 0.0))


func _reload(w: World) -> World:
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func _ledger_problems(w: World) -> String:
	return Array(Invariants.check(w, defs)).filter(func(p): return "ledger" in String(p)).reduce(func(a, p): return a + String(p) + "; ", "")


# --- tools_wear ---------------------------------------------------------------------------------

## Every working tool and weapon wears, stone soonest and iron after it; a round with the tool
## breaks it at about its rate, and a round worked with none wears nothing.
func tools_wear_stone_soonest_then_iron() -> String:
	for pair in [["stone_axe", "axe"], ["stone_pickaxe", "pickaxe"], ["stone_hoe", "hoe"], ["stone_sickle", "sickle"], ["stone_hammer", "hammer"], ["spear", "iron_spear"]]:
		if _p(pair[0]) <= 0.0 or _p(pair[1]) <= 0.0:
			return "%s and %s should both wear: %s, %s" % [pair[0], pair[1], _p(pair[0]), _p(pair[1])]
		if _p(pair[0]) <= _p(pair[1]):
			return "stone %s should wear sooner than iron %s" % [pair[0], pair[1]]
	for item in ["knife", "greatsword", "pike", "maul", "club"]:
		if _p(item) <= 0.0:
			return "%s should wear" % item
	var w := _world()
	var pc = w.pc_entity()
	var d: Dictionary = defs.get_def("processes", "tend_field")
	var broke := {}
	for item in ["stone_hoe", "hoe"]:
		broke[item] = 0
		for i in 3000:
			if Inventory.count(pc.inventory, item) <= 0:
				_stock(w, pc.inventory, item, 1)
			if Tools.wear_out(w, defs, pc, d) == item:
				broke[item] += 1
		_take(w, pc.inventory, item)
	print("   in 3000 rounds of tending: %d stone hoes broke, %d iron" % [broke.stone_hoe, broke.hoe])
	var want := 3000.0 * _p("stone_hoe")   # (1.2 retune: 0.03 a use, about 90; a season of steady use)
	if float(broke.stone_hoe) < want * 0.5 or float(broke.stone_hoe) > want * 2.0:
		return "stone hoes broke %d times in 3000 rounds (about %.0f expected)" % [broke.stone_hoe, want]
	if int(broke.hoe) <= 0 or int(broke.hoe) * 2 >= int(broke.stone_hoe):
		return "iron hoes broke %d times against stone's %d" % [broke.hoe, broke.stone_hoe]
	if Tools.wear_out(w, defs, pc, d) != "":
		return "a round with no hoe wore something"
	if not w.events.any(func(ev): return ev.kind == "tool_broke" and String(ev.data.get("item", "")) == "stone_hoe"):
		return "no tool_broke event (the red toast reads it)"
	var words := EventText.told(w.events.filter(func(ev): return ev.kind == "tool_broke")[-1], w, defs)
	print("   \"%s\"" % words)
	return _ledger_problems(w)


## A household that loses its only hammer to wear wants another (the smith's buyer).
func a_household_wants_the_tool_that_broke() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	if hale == null:
		return "no Hale"
	var hid := Places.home_id(w, hale)
	var people: Array = Priorities.members(w, hid)
	var home: Rect2i = Places.area(w, hid)
	for o in people:
		for fam in Tools.families(defs):
			for k in fam.order:
				_take(w, o.inventory, String(k))
		o.skills["construction"] = maxf(float(o.skills.get("construction", 0.0)), Tools.CONSTRUCTION_LEVEL + 1.0)
	for st in Places.stores(w, defs, home):
		for fam in Tools.families(defs):
			for k in fam.order:
				_take(w, st.storage, String(k))
	_stock(w, hale.inventory, "stone_hammer", 1)
	var fam_h := Tools.family_of(defs, "hammer")
	if Tools.wants(w, defs, hid, people).any(func(x): return is_same(x.fam, fam_h) and String(x.kind) == "missing"):
		return "the household wants a hammer while it has one"
	var keep := _p("stone_hammer")
	defs.get_def("items", "stone_hammer")["breaks_in_use"] = 1.0
	Tools.hammer_wear(w, defs, hale, 3600)
	defs.get_def("items", "stone_hammer")["breaks_in_use"] = keep
	if Inventory.count(hale.inventory, "stone_hammer") > 0:
		return "the hammer didn't break"
	if not Tools.wants(w, defs, hid, people).any(func(x): return is_same(x.fam, fam_h) and String(x.kind) == "missing"):
		return "with its hammer broken the household doesn't want one: %s" % [Tools.wants(w, defs, hid, people).map(func(x): return [x.fam.id, x.kind])]
	return ""


## A blow landed wears the weapon in hand; a weapon that breaks leaves the pack and the ledger.
func weapons_wear_on_blows_landed() -> String:
	var w := _world()
	var pc = w.pc_entity()
	for s in pc.inventory.duplicate():
		if defs.get_def("items", String(s.item)).has("weapon"):
			_take(w, pc.inventory, String(s.item))
	_stock(w, pc.inventory, "knife", 1)
	var at: Vector2i = pc.pos + Vector2i(1, 0)
	var beast = Animals.spawn_at(w, defs, "boar", at)
	var keep := _p("knife")
	defs.get_def("items", "knife")["breaks_in_use"] = 1.0
	var out: Dictionary = Combat.attack(w, defs, pc, beast)
	defs.get_def("items", "knife")["breaks_in_use"] = keep
	if bool(out.get("missed", false)):
		return "the blow at a boar beside them missed: %s" % [out]
	if Inventory.count(pc.inventory, "knife") > 0:
		return "a knife sure to wear didn't break on the blow"
	if not w.events.any(func(ev): return ev.kind == "tool_broke" and String(ev.data.get("item", "")) == "knife"):
		return "no tool_broke for the knife"
	return _ledger_problems(w)


## Building labour wears the hammer held: an hour of it is one use, the part-hour kept to the next.
func hammers_wear_with_building() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_stock(w, pc.inventory, "hammer", 1)
	var keep := _p("hammer")
	defs.get_def("items", "hammer")["breaks_in_use"] = 1.0
	Tools.hammer_wear(w, defs, pc, 1800)
	var after_half := Inventory.count(pc.inventory, "hammer")
	var kept := int(pc.ai.get(Tools.HAMMER_WEAR, -1))
	Tools.hammer_wear(w, defs, pc, 1800)
	defs.get_def("items", "hammer")["breaks_in_use"] = keep
	if after_half != 1 or kept != 1800:
		return "half an hour wore it (%d left, %d s kept)" % [after_half, kept]
	if Inventory.count(pc.inventory, "hammer") != 0:
		return "a whole hour with a hammer sure to wear didn't break it"
	if pc.ai.has(Tools.HAMMER_WEAR):
		return "the hour should be spent: %s" % pc.ai.get(Tools.HAMMER_WEAR)
	return _ledger_problems(w)


## A part-hour of hammering survives a save as a whole number, and the world goes on the same.
func wear_goes_on_the_same_after_a_reload() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_stock(w, pc.inventory, "stone_hammer", 1)
	_stock(w, pc.inventory, "stone_hoe", 1)
	Tools.hammer_wear(w, defs, pc, 2500)
	var w2 := _reload(w)
	var pc2 = w2.pc_entity()
	if typeof(pc2.ai.get(Tools.HAMMER_WEAR)) != TYPE_INT or int(pc2.ai.get(Tools.HAMMER_WEAR)) != 2500:
		return "the part-hour came back as %s" % [pc2.ai.get(Tools.HAMMER_WEAR)]
	var d: Dictionary = defs.get_def("processes", "tend_field")
	var a := []
	var b := []
	for i in 400:
		a.append(Tools.wear_out(w, defs, pc, d))
		b.append(Tools.wear_out(w2, defs, pc2, d))
		if Inventory.count(pc.inventory, "stone_hoe") <= 0:
			_stock(w, pc.inventory, "stone_hoe", 1)
		if Inventory.count(pc2.inventory, "stone_hoe") <= 0:
			_stock(w2, pc2.inventory, "stone_hoe", 1)
	if a != b:
		return "the reloaded world wore differently"
	return ""


# --- steel --------------------------------------------------------------------------------------

func _made(w: World, pid: String, since: int, by := "") -> int:
	var n := 0
	for ev in w.events:
		if ev.kind == "made" and int(ev.t) >= since and String(ev.data.get("process", "")) == pid \
				and (by == "" or Places.home_id(w, w.entities.get(int(ev.who[0]))) == by):
			n += 1
	return n


func _clear(w: World, home: Rect2i, item: String, folk := []) -> void:
	for st in Places.stores(w, defs, home):
		_take(w, st.storage, item)
	for o in folk:
		_take(w, o.inventory, item)


func _count_home(w: World, home: Rect2i, item: String, folk: Array) -> int:
	var n := Inventory.count(Places.stock(w, defs, home), item)
	for o in folk:
		n += Inventory.count(o.inventory, item)
	return n


## Steel tools work quicker than iron and wear slower; the steel axe and knife hit one harder, as a
## grade does; the steel is a master smith's, at the forge, from iron and charcoal.
func steel_is_a_grade_past_iron() -> String:
	for pair in [["pickaxe", "steel_pickaxe"], ["hoe", "steel_hoe"], ["sickle", "steel_sickle"], ["hammer", "steel_hammer"], ["axe", "steel_axe"], ["knife", "steel_knife"]]:
		if not defs.has("items", pair[1]):
			return "no %s" % pair[1]
		if _p(pair[1]) <= 0.0 or _p(pair[1]) >= _p(pair[0]):
			return "%s should outlast %s: %s against %s" % [pair[1], pair[0], _p(pair[1]), _p(pair[0])]
		var pid := Smithing.tool_process(defs, pair[1])
		if pid == "":
			return "nothing forges %s" % pair[1]
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.requires.get("station", "")) != "forge" or float(d.requires.get("skill_level", 0.0)) < 30.0 or not d.inputs.any(func(i): return String(i.item) == "steel"):
			return "%s should be forged from steel by a master smith: %s" % [pid, d.requires]
	for pair in [["axe", "steel_axe"], ["knife", "steel_knife"]]:
		var wi: Dictionary = defs.get_def("items", pair[0]).weapon
		var ws: Dictionary = defs.get_def("items", pair[1]).weapon
		if int(ws.get("bonus", 0)) != int(wi.get("bonus", 0)) + 1 or String(ws.damage) != String(wi.damage):
			return "%s should hit one harder than %s" % [pair[1], pair[0]]
	for fam in Tools.families(defs):
		for k in fam.order:
			var sk := "steel_" + String(k)
			if fam.items.has(sk) and float(fam.items[sk]) >= float(fam.items[k]):
				return "%s is no quicker than %s" % [sk, k]
		if fam.items.has("pickaxe") and String(fam.id) != "steel_pickaxe":
			return "the pickaxes' best should be steel: %s" % fam.id
	var ms: Dictionary = defs.get_def("processes", "make_steel")
	if ms.is_empty() or String(ms.requires.get("station", "")) != "forge" or float(ms.requires.get("skill_level", 0.0)) != 30.0:
		return "make_steel: a forge and smithing 30: %s" % [ms.get("requires", {})]
	var ins: Array = ms.inputs.map(func(i): return String(i.item))
	if not "iron" in ins or not "charcoal" in ins:
		return "steel is made from iron and charcoal: %s" % [ins]
	return ""


## Only a smith of 30 can make steel, villager and player alike (parity).
func only_a_master_smith_makes_steel() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "brackenford")
	var orrin = _who(w, "Orrin")
	if orrin == null or Smithing.forge_at(w, defs, home) == null:
		return "Brackenford should have Orrin and a forge"
	orrin.skills["smithing"] = 25.0
	if HomeCrafts.can(w, defs, orrin, "make_steel", home):
		return "a smith of 25 could make steel"
	orrin.skills["smithing"] = 30.0
	if not HomeCrafts.can(w, defs, orrin, "make_steel", home):
		return "a smith of 30 couldn't make steel"
	var pc = w.pc_entity()
	var forge = Smithing.forge_at(w, defs, home)
	pc.pos = Vector2i(int(forge.pos[0]) - 1, int(forge.pos[1]))
	forge["fuel"] = 10.0
	_stock(w, pc.inventory, "iron", 2)
	_stock(w, pc.inventory, "charcoal", 2)
	pc.skills["smithing"] = 25.0
	var why25 := String(Work.check(w, defs, pc, "make_steel").why)
	pc.skills["smithing"] = 30.0
	var why30 := String(Work.check(w, defs, pc, "make_steel").why)
	if why25 == "" or why30 != "":
		return "the player at the forge: at 25 \"%s\", at 30 \"%s\"" % [why25, why30]
	print("   at 25: \"%s\"" % why25)
	Work._complete(w, defs, pc, "make_steel", null)
	if Inventory.count(pc.inventory, "steel") != 1:
		return "the player's round made no steel"
	return _ledger_problems(w)


## Brackenford with a master smith, iron, charcoal, and poles, and iron tools at home: over days
## away it keeps steel (a home craft) and forges steel tools for the iron ones.
func a_master_smiths_village_makes_steel_tools() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "brackenford")
	var folk: Array = Places.members(w, "brackenford")
	var orrin = _who(w, "Orrin")
	orrin.skills["smithing"] = 32.0   # (1.3, steel_level_30: past steel's smithing 30)
	orrin.skills["construction"] = maxf(float(orrin.skills.get("construction", 0.0)), 6.0)
	for it in ["iron", "iron_ore", "charcoal", "steel"]:
		_clear(w, home, it, folk)
	var store = Places.store(w, defs, orrin, home)
	for fam in Tools.families(defs):
		for k in fam.order:
			_clear(w, home, String(k), folk)
	_stock(w, store.storage, "hoe", 1)
	_stock(w, store.storage, "hammer", 1)
	_stock(w, store.storage, "iron", 10)
	_stock(w, store.storage, "charcoal", 10)
	_stock(w, store.storage, "poles", 10)
	_stock(w, store.storage, "dried_berries", 400)
	_stock(w, store.storage, "firewood", 80)
	_stock(w, store.storage, "water", 20)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	var t0 := w.time
	w.skipping = true
	var tchance = defs.config.far.trader.chance_per_day
	defs.config.far.trader.chance_per_day = 0.0
	for d in 8:
		Chronicle.run_days(w, defs, 1)
	defs.config.far.trader.chance_per_day = tchance
	var steel := _made(w, "make_steel", t0)
	var tools := {}
	for pid in ["forge_steel_hoe", "forge_steel_hammer", "forge_steel_pickaxe", "forge_steel_sickle", "forge_steel_axe"]:
		if _made(w, pid, t0) > 0:
			tools[pid] = _made(w, pid, t0)
	print("   eight days: %d steel made, steel tools forged %s, steel at home %d" % [steel, tools, _count_home(w, home, "steel", folk)])
	if steel < 1:
		return "no steel made in eight days (home craft want %s)" % [Priorities.of(w, defs, orrin).get("home_craft")]
	if tools.is_empty():
		return "no steel tool forged for the iron ones (tools want %s)" % [Priorities.of(w, defs, orrin).get("tools")]
	return _ledger_problems(w)


# --- the smelter --------------------------------------------------------------------------------

## A free spot for a 2x2 building in `home` (or about it), else (-1, -1).
func _site(w: World, home: Rect2i, type: String) -> Vector2i:
	var r := home.grow(6)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if Building.placement_problem(w, defs, type, Vector2i(x, y)) == "":
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _beside(w: World, s) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	for y in range(int(s.pos[1]) - 1, int(s.pos[1]) + int(fp[1]) + 1):
		for x in range(int(s.pos[0]) - 1, int(s.pos[0]) + int(fp[0]) + 1):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and w.structure_at(p) == null and Places.touches(defs, s, p):
				return p
	return Vector2i(-1, -1)


## The smelter's round: twice a forge's smelt for the same labour, at a lit smelter; the player
## works it the same (parity).
func a_smelter_smelts_two_blooms_a_round() -> String:
	var a: Dictionary = defs.get_def("processes", "smelt_iron")
	var b: Dictionary = defs.get_def("processes", "smelt_blooms")
	if b.is_empty() or String(b.requires.get("station", "")) != "smelter":
		return "no smelt at a smelter"
	if int(b.labour_minutes) != int(a.labour_minutes) or int(b.outputs[0].qty) != 2 * int(a.outputs[0].qty):
		return "a smelter round should be a forge round's labour for twice the iron"
	var sd: Dictionary = defs.get_def("structures", "smelter")
	if sd.is_empty() or not sd.has("burns") or not bool(sd.build.get("plan", false)) or not sd.build.inputs.any(func(i): return String(i.item) == "stone"):
		return "the smelter is a stone building, burned, its plan learned"
	var w := _world()
	var home: Rect2i = Places.area(w, "brackenford")
	var at := _site(w, home, "smelter")
	if at.x < 0:
		return "no room for a smelter at Brackenford"
	var sm: Dictionary = w.add_structure(defs, "smelter", at, 6.0)
	w.index_structures(defs)
	var pc = w.pc_entity()
	pc.pos = _beside(w, sm)
	pc.skills["smithing"] = 10.0   # (a round's yield at the full: 0.75 + 0.025 a level)
	_stock(w, pc.inventory, "iron_ore", 4)
	_stock(w, pc.inventory, "charcoal", 4)
	var why := String(Work.check(w, defs, pc, "smelt_blooms").why)
	if why != "":
		return "the player at a lit smelter: %s" % why
	Work._complete(w, defs, pc, "smelt_blooms", null)
	if Inventory.count(pc.inventory, "iron") != 2:
		return "a smelter round gave %d iron" % Inventory.count(pc.inventory, "iron")
	return _ledger_problems(w)


## Brackenford with a smith who knows the smelter's plan, ore at home, and stone: it wants a smelter;
## with one standing, its smith smelts there, two blooms a round, before the forge.
func a_smiths_village_raises_and_works_a_smelter() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "brackenford")
	var folk: Array = Places.members(w, "brackenford")
	var orrin = _who(w, "Orrin")
	orrin.skills["smithing"] = 8.0
	orrin.skills["construction"] = maxf(float(orrin.skills.get("construction", 0.0)), 6.0)
	for it in ["iron", "iron_ore", "charcoal"]:
		_clear(w, home, it, folk)
	var store = Places.store(w, defs, orrin, home)
	_stock(w, store.storage, "iron_ore", 16)
	_stock(w, store.storage, "stone", 60)
	_stock(w, store.storage, "poles", 10)
	_stock(w, store.storage, "dried_berries", 400)
	_stock(w, store.storage, "firewood", 80)
	_stock(w, store.storage, "water", 20)
	var people: Array = Priorities.members(w, "brackenford")
	for p in folk:   # (Orrin is taught the plan in the made map since 1.2: forget it for the before)
		p.ai["plans"] = Array(p.ai.get("plans", [])).filter(func(t): return t != "smelter")
	var before: Dictionary = Buildings.want(w, defs, "brackenford", home, people, false)
	if String(before.get("type", "")) == "smelter":
		return "a smelter wanted by a village that knows no plan for it"
	Plans.learn(w, defs, orrin, "smelter", "taught")
	var want: Dictionary = Buildings.want(w, defs, "brackenford", home, people, false)
	print("   with the plan known, the building want: %s" % [want])
	if String(want.get("type", "")) != "smelter":
		return "a smith with ore and the plan doesn't want a smelter: %s" % [want]
	var at := _site(w, home, "smelter")
	if at.x < 0:
		return "no room for a smelter"
	w.add_structure(defs, "smelter", at, 0.0)
	w.index_structures(defs)
	_stock(w, store.storage, "charcoal", 8)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	var t0 := w.time
	w.skipping = true
	var tchance = defs.config.far.trader.chance_per_day
	defs.config.far.trader.chance_per_day = 0.0
	for d in 5:
		Chronicle.run_days(w, defs, 1)
	defs.config.far.trader.chance_per_day = tchance
	var blooms := _made(w, "smelt_blooms", t0)
	var forge := _made(w, "smelt_iron", t0)
	print("   five days: %d smelter rounds, %d forge smelts, iron at home %d" % [blooms, forge, _count_home(w, home, "iron", folk)])
	if blooms < 1:
		return "the smith never smelted at the smelter (home craft %s)" % [Priorities.of(w, defs, orrin).get("home_craft")]
	if forge > blooms:
		return "the forge smelted more than the smelter"
	return _ledger_problems(w)


# --- ground_wreck -------------------------------------------------------------------------------

## A walkable tile beside a `tag` tile that can be dug (in `r`), with that tile: [stand, dig].
func _dig_spot(w: World, r: Rect2i, tag: String) -> Array:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if not w.map.in_bounds(p) or not w.map.has_tag(p, tag) or not w.map.has_tag(p, "dig") or Spoil.refusal(w, defs, p) != "":
				continue
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = p + off
				if w.map.walkable(q) and w.structure_at(q) == null and not w.map.has_tag(q, "dig"):
					return [q, p]
	return []


func _strain_of(w: World, pid: String) -> int:
	var pe = w.entities.get(int(w.place_ids.get(pid, -1)))
	return int(pe.ai.get("strain", 0)) if pe != null else 0


## Do -> Dig the ground out beside rock: a day's work, several quarry rounds' stone, the tile spoil
## (nothing built, grown, or gathered there), the land about strained; never on a path.
func the_player_digs_the_ground_out() -> String:
	var d: Dictionary = defs.get_def("processes", "dig_out_ground")
	var q: Dictionary = defs.get_def("processes", "quarry_stone")
	if int(d.labour_minutes) < 360 or int(d.outputs[0].qty) < 3 * int(q.outputs[0].qty):
		return "a day's digging should give several quarry rounds' stone"
	var w := _world()
	var home: Rect2i = Places.area(w, "brackenford")
	var spot := _dig_spot(w, home.grow(16), "rock")
	if spot.is_empty():
		return "no rock to dig about Brackenford"
	var pc = w.pc_entity()
	pc.pos = spot[0]
	pc.skills["construction"] = 4.0
	var place: String = Strain.place_at(w, defs, spot[1])
	var s0 := _strain_of(w, place)
	# (Do offers it only with a pickaxe on you, so open ground doesn't fill Do: Work.placed)
	var kept := []
	for t in d.tools.keys():
		var n := Inventory.count(pc.inventory, t)
		if n > 0:
			kept.append([t, Inventory.take(pc.inventory, t, n)])
	if Work.options(w, defs, pc).any(func(o): return String(o[0]) == "dig_out_ground"):
		return "Dig the ground out is offered with no pickaxe on you"
	for k in kept:
		Inventory.give(pc.inventory, k[0], k[1])
	if kept.is_empty():
		_stock(w, pc.inventory, "pickaxe", 1)
	if not Work.options(w, defs, pc).any(func(o): return String(o[0]) == "dig_out_ground"):
		return "Dig the ground out isn't offered with a pickaxe on you"
	var c := Work.check(w, defs, pc, "dig_out_ground")
	if String(c.why) != "":
		return "the player can't dig out rock: %s" % c.why
	if c.source != spot[1]:
		print("   (dug at %s, not %s)" % [c.source, spot[1]])
	var at: Vector2i = c.source
	Work._complete(w, defs, pc, "dig_out_ground", at)
	var stone := Inventory.count(pc.inventory, "stone")
	print("   dug out %s: %d stone, %d ore; strain at %s %d -> %d" % [at, Inventory.count(pc.inventory, "stone"), Inventory.count(pc.inventory, "iron_ore"), place, s0, _strain_of(w, Strain.place_at(w, defs, at))])
	if w.map.terrain_at(at) != "spoil":
		return "the dug tile is %s, not spoil" % w.map.terrain_at(at)
	if stone < 8:
		return "a day's digging gave %d stone" % stone
	if place != "" and _strain_of(w, place) <= s0:
		return "the land wasn't strained by the digging"
	if Spoil.tiles(w).size() != 1:
		return "the spoil wasn't kept: %s" % [Spoil.tiles(w)]
	if not "dug-out" in Building.placement_problem(w, defs, "hut", at):   # 1.3 (pit_allows): a building never; a torch may (check_pits130)
		return "a hut can be built on spoil: %s" % Building.placement_problem(w, defs, "hut", at)
	for pid in defs.ids("processes"):
		var tag := String(defs.get_def("processes", pid).get("requires", {}).get("terrain_tag", ""))
		if tag != "" and w.map.has_tag(at, tag):
			return "%s can be done on spoil" % pid
	# never on a path
	var path := Vector2i(-1, -1)
	for y in range(home.position.y - 10, home.end.y + 10):
		for x in range(home.position.x - 10, home.end.x + 10):
			if w.map.terrain_at(Vector2i(x, y)) == "path":
				path = Vector2i(x, y)
				break
		if path.x >= 0:
			break
	if path.x >= 0 and Spoil.refusal(w, defs, path) == "":
		return "a path could be dug out"
	return _ledger_problems(w)


## Spoil greens back to grass in its twenties or thirties of years, by the tile, and not before.
func spoil_heals_over_decades() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "brackenford")
	var spot := _dig_spot(w, home.grow(16), "rock")
	Work.work_out(w, defs, spot[1], "spoil")
	var yd := Clock.year_days(defs.config.calendar)
	var day0 := Clock.day(w.time)
	var heal := Spoil.heal_day(defs, spot[1], day0)
	print("   dug on day %d, heals on day %d (%.1f years)" % [day0, heal, float(heal - day0) / yd])
	if heal - day0 < Spoil.HEAL_YEARS * yd or heal - day0 > (Spoil.HEAL_YEARS + Spoil.HEAL_SPREAD) * yd:
		return "heals outside twenty to forty years"
	w.time = (heal - 1) * Clock.DAY + 3600
	Spoil.day(w, defs)
	if w.map.terrain_at(spot[1]) != "spoil":
		return "healed a day early"
	w.time = heal * Clock.DAY + 3600
	Spoil.day(w, defs)
	if w.map.terrain_at(spot[1]) != "grass" or not Spoil.tiles(w).is_empty():
		return "not healed to grass on its day: %s" % w.map.terrain_at(spot[1])
	return ""


## A village keen to clear its land and short of stone digs out ground about it (not in its area),
## the stone into its stores, now and then over the days, resting between; spoil strains its land.
func a_mining_village_digs_out_ground() -> String:
	var w := _world()
	var best := ""
	var keen := 0.0
	var mix := {}
	var others: Array = Bent.ids(defs).filter(func(t): return t != "mining")
	for th in Bent.ids(defs):
		mix[th] = 0.6 if th == "mining" else 0.4 / float(others.size())
	var bpe = w.entities[int(w.place_ids["eastmere"])]
	bpe.ai[Bent.KEY] = Bent._thousandths(mix)   # Eastmere turned to stone and iron
	Bent._rev += 1
	for pl in w.map.places:
		var c: float = Bent.clears(w, defs, String(pl.id))
		if c > keen:
			keen = c
			best = String(pl.id)
	print("   keenest to clear: %s (%.2f)" % [best, keen])
	if keen < Spoil.WRECK_KEEN:
		return "no village keen enough to dig out ground (best %s %.2f)" % [best, keen]
	var home: Rect2i = Places.area(w, best)
	var folk: Array = Places.members(w, best)
	_clear(w, home, "stone", folk)
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	var s0 := _count_home(w, home, "stone", folk)
	var dug := 0
	for i in 40:
		w.time += Clock.DAY
		dug += Spoil.village_day(w, defs)
	var tiles := Spoil.tiles(w)
	var stone := _count_home(w, home, "stone", folk)
	print("   40 days: %d tiles dug, stone at home %d -> %d, strain %d" % [dug, s0, stone, _strain_of(w, best)])
	if dug < 2 or dug > 40 / Spoil.WRECK_REST + 1:
		return "dug %d tiles in 40 days" % dug
	for t in tiles:
		if home.has_point(t[0]):
			return "dug inside the village"
	if stone <= s0:
		return "the stone didn't reach its stores"
	if _strain_of(w, best) <= 0:
		return "the village's land wasn't strained"
	# the player's household never digs
	var pid := Places.home_id(w, w.pc_entity())
	if Spoil.digs_today(w, defs, pid, Places.members(w, pid)):
		return "the player's household digs on its own"
	return _ledger_problems(w)


func wrecked_ground_goes_on_the_same_after_a_reload() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, "brackenford")
	var spot := _dig_spot(w, home.grow(16), "rock")
	var pc = w.pc_entity()
	pc.pos = spot[0]
	Work._complete(w, defs, pc, "dig_out_ground", spot[1])
	var w2 := _reload(w)
	if w2.map.terrain_at(spot[1]) != "spoil" or Spoil.tiles(w2) != Spoil.tiles(w):
		return "the spoil didn't come back on load"
	for x in [w, w2]:
		for i in 6:
			x.time += Clock.DAY
			Spoil.day(x, defs)
	if Spoil.tiles(w2) != Spoil.tiles(w) or _strain_of(w, "brackenford") != _strain_of(w2, "brackenford"):
		return "the two went different ways: %d v %d" % [_strain_of(w, "brackenford"), _strain_of(w2, "brackenford")]
	return ""


# --- new_seams ----------------------------------------------------------------------------------

## The first season from `from` whose seam would be silver (`silver`) or iron, with a site.
func _season_of(w: World, silver: bool, from := 0) -> int:
	for s in range(from, from + 400):
		if Seams.site_for(w, s).x < 0:
			continue
		var sv: bool = Seams._h(w, s, "kind") % 1000 < roundi(Seams.SILVER_SHARE * 1000.0)
		if sv == silver:
			return s
	return -1


## An iron seam struck: ore in a hill far from the villages, the nearest village's people carrying a
## true tale of it that their prospectors would chase; a silver seam joins the veins villages dig.
func a_new_seam_turns_up_in_a_rock_hill() -> String:
	var w := _world()
	var s := _season_of(w, false)
	if s < 0:
		return "no season with an iron seam's site"
	var at := Seams.strike(w, defs, s)
	var near: String = News._nearest_place(w, at)
	print("   iron seam at %s (season %d), word at %s; %d tiles" % [at, s, near, Seams.struck(w).size()])
	if w.map.terrain_at(at) != "ore_outcrop":
		return "the seam is %s" % w.map.terrain_at(at)
	for pl in w.map.places:
		if (pl.area as Rect2i).grow(Seams.CLEAR - 1).has_point(at):
			return "a seam struck in %s" % pl.id
	if not Tales.deposits(w, defs).any(func(q): return Combat.dist(q, at) <= 2):
		return "the seam isn't among the map's deposits"
	var folk: Array = News._members(w, near)
	if folk.is_empty():
		return "nobody at %s" % near
	var tale := false
	for it in Prospect.tales_of(w, defs, folk[0]):
		tale = tale or (int(it.x) == at.x and int(it.y) == at.y)
	if not tale:
		return "%s's people carry no tale of it to chase" % near
	var s2 := _season_of(w, true)
	if s2 < 0:
		return "no season with a silver seam"
	var v0 := Mint.veins(w).size()
	var at2 := Seams.strike(w, defs, s2)
	print("   silver seam at %s (season %d); veins %d -> %d" % [at2, s2, v0, Mint.veins(w).size()])
	if w.map.terrain_at(at2) != "silver_vein" or Mint.veins(w).size() <= v0:
		return "the silver seam isn't a vein villages dig"
	var heard := false
	for e in News._members(w, News._nearest_place(w, at2)):
		for it in e.ai.get("news", []):
			heard = heard or String(it.k) == "seam"
	if not heard:
		return "nobody heard of the silver"
	return ""


## The season's roll, by a hash: none on a world's first look; over forty seasons, some seams.
func seams_turn_up_now_and_then() -> String:
	var w := _world()
	var sd := int(defs.config.calendar.season_days)
	if Seams.day(w, defs).x >= 0:
		return "a seam on the world's first look"
	var n := 0
	for i in 40:
		w.time += sd * Clock.DAY
		if Seams.day(w, defs).x >= 0:
			n += 1
		if Seams.day(w, defs).x >= 0:
			return "two rolls in one season"
	print("   forty seasons: %d seams" % n)
	if n < 3 or n > 24:
		return "%d seams in forty seasons" % n
	return ""


func a_seam_goes_on_the_same_after_a_reload() -> String:
	var w := _world()
	var at := Seams.strike(w, defs, _season_of(w, false))
	var w2 := _reload(w)
	if w2.map.terrain_at(at) != "ore_outcrop" or Seams.struck(w2) != Seams.struck(w):
		return "the seam didn't come back on load"
	var sd := int(defs.config.calendar.season_days)
	var a := []
	for x in [w, w2]:
		var got := []
		for i in 12:
			x.time += sd * Clock.DAY
			got.append(Seams.day(x, defs))
		a.append(got)
	if a[0] != a[1]:
		return "the two went different ways"
	return ""


# --- sell_to_eat and village_caravans ------------------------------------------------------------

## A made map's smithing village (a forge at home) and its nearest market in reach: [w, smiths, other].
func _smiths_world(p_seed := 5) -> Array:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"map": "made"})
	w._defs = defs
	w.checks = true
	var ms: Array = Rounds.markets(w, defs)
	for m in ms:
		if Smithing.forge_at(w, defs, Places.area(w, String(m.id))) == null:
			continue
		var best := ""
		var bd := INF
		for o in ms:
			var d: float = (o.mid as Vector2).distance_to(m.mid)
			if o.id != m.id and d < bd and d <= Rounds.REACH:
				bd = d
				best = String(o.id)
		if best != "":
			return [w, String(m.id), best]
	return [w, "", ""]


func _put(w: World, pid: String, item: String, n: int) -> void:
	var area := Places.area(w, pid)
	var st = Places.store_for(w, defs, Places.members(w, pid)[0], area, item)
	if st == null:
		st = Raids.store_in(w, area)
	_stock(w, st.storage, item, n)


func _empty_food(w: World, pid: String) -> void:
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage.duplicate():
			if float(defs.get_def("items", sk.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(sk.item, -int(sk.qty))
				st.storage.erase(sk)


## The smith of a village made a master: smithing 30, steel's recipes and the forge's.
func _master(w: World, pid: String):
	var best = null
	for o in Places.members(w, pid):
		if best == null or float(o.skills.get("smithing", 0.0)) > float(best.skills.get("smithing", 0.0)):
			best = o
	best.skills["smithing"] = 30.0
	return best


## The weighing: with no food on the land about home (stripped), a smith's household makes to sell;
## when the land gives more than the craft would buy, it gathers. The appraisal is once a day, kept.
func making_to_sell_is_weighed_against_the_land() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[2]
	if a == "":
		return "no smithing village with a market in reach"
	var e = _master(w, a)
	_put(w, a, "steel", 12)
	_put(w, a, "iron", 12)
	_put(w, a, "poles", 20)
	_put(w, a, "dried_berries", 40 * Places.members(w, a).size())
	_put(w, b, "barley", 400 * maxi(2, Places.members(w, b).size()))
	var home: Rect2i = Places.area(w, a)
	var best: Dictionary = Selling.best_for(w, defs, e, home, a)
	print("   %s's master smith: best to sell %s at %.1f nutrition an hour, to %s" % [a, best.get("p", "-"), float(best.get("r", 0.0)), best.get("to", "-")])
	if best.is_empty() or String(best.to) != b:
		return "no craft worth selling to %s" % b
	var stripped := Selling.choice(w, defs, e, home, [])
	if stripped == "":
		return "on stripped land the smith still wouldn't make to sell"
	var foods: Array = AI.food_processes(w, defs, e)
	var g := Selling.land_rate(w, defs, e, a, foods)
	print("   the land's best about %s: %.1f nutrition an hour; with it the choice is '%s'" % [a, g, Selling.choice(w, defs, e, home, foods)])
	# (1.5: fruit is worth only what stands to be picked: an orchard, for land that gives more than the forge)
	var set_out := 0
	var about: Rect2i = home.grow(4)
	for y in range(about.position.y, about.end.y):
		for x in range(about.position.x, about.end.x):
			if set_out < 10 and w.map.in_bounds(Vector2i(x, y)) and w.map.terrain_at(Vector2i(x, y)) == "grass" and w.structure_at(Vector2i(x, y)) == null:
				Work.work_out(w, defs, Vector2i(x, y), "apple_tree")
				set_out += 1
	var rich := ""
	for pid in foods:
		if AI._food_rate(defs, pid) * 60.0 > float(best.r) * Selling.EDGE:
			rich = pid
			break
	if rich != "" and Selling.choice(w, defs, e, home, [rich]) != "":
		return "land giving %s (%.1f an hour) still lost to selling" % [rich, AI._food_rate(defs, rich) * 60.0]
	var pe = w.entities[int(w.place_ids[a])]
	if int(pe.ai.sell.d) != Clock.day(w.time) or String(pe.ai.sell.p) != String(best.p):
		return "the appraisal wasn't kept for the day: %s" % [pe.ai.get("sell")]
	return ""


## Through the day step: a smith's household on stripped land (nothing to gather) spends its food hours
## at the forge, and the goods wait in its stores for its caravan.
func a_household_makes_to_sell_on_stripped_land() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[2]
	var e = _master(w, a)
	_put(w, a, "steel", 12)
	_put(w, a, "poles", 20)
	_put(w, a, "charcoal", 20)
	_empty_food(w, a)
	var nut := float(defs.get_def("items", "dried_berries").properties.nutrition)
	_put(w, a, "dried_berries", int(5.0 * Raids.per_day_food(defs) / nut) * Places.members(w, a).size())   # five days a head
	_put(w, b, "barley", 400 * maxi(2, Places.members(w, b).size()))
	var home: Rect2i = Places.area(w, a)
	var store = Raids.store_in(w, home)
	var C = Chronicle
	var d = C.day_of(e, home, store, Places.fires_in_use(w, defs, home), {}, {}, null, {"foods": [], "members": Places.members(w, a)})
	var t0 := w.time
	print("   food days %.1f; the choice '%s'" % [float(Places.food_days(w, defs, a, Raids.per_day_food(defs)).days), Selling.choice(w, defs, e, home, [])])
	var used: float = Selling.member_day(w, defs, d, 8.0)
	var made := 0
	for ev in w.events:
		if int(ev.t) >= t0 and String(ev.kind) == "made" and String(ev.data.get("process", "")) == String(w.entities[int(w.place_ids[a])].ai.sell.p):
			made += 1
	var sp := String(w.entities[int(w.place_ids[a])].ai.sell.p)
	var item := String(defs.get_def("processes", sp).outputs[0].item)
	print("   %.1f h at the forge, %d rounds of %s; %d in the stores now" % [used, made, sp, Places.count_at(w, defs, home, item)])
	if used <= 0.0 or made < 1:
		return "the smith didn't make to sell"
	return _ledger_problems(w)


## The household's craft for market (its appraisal, worked out by whoever came first) is made only by
## a member who knows it: a housemate without the recipe or the skill gathers (found by check_know068:
## wound salves made by one who never learned them). What is made goes into a store at home that takes it
## and has room; with none, it stays in the pack and no more is made (found by check_learn046: a stone
## granary held paper frames, put in the day's store whatever it took).
func only_who_knows_the_craft_makes_it_and_it_goes_where_it_belongs() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[2]
	if a == "":
		return "no smithing village with a market in reach"
	var e = _master(w, a)
	_put(w, a, "steel", 12)
	_put(w, a, "poles", 20)
	_put(w, a, "charcoal", 20)
	_empty_food(w, a)
	var nut := float(defs.get_def("items", "dried_berries").properties.nutrition)
	_put(w, a, "dried_berries", int(5.0 * Raids.per_day_food(defs) / nut) * Places.members(w, a).size())
	_put(w, b, "barley", 400 * maxi(2, Places.members(w, b).size()))
	var home: Rect2i = Places.area(w, a)
	var sp := Selling.choice(w, defs, e, home, [])
	if sp == "":
		return "the master smith on stripped land wouldn't make to sell"
	var other = null
	for o in Places.members(w, a):
		if o.id != e.id and o.id != w.pc:
			other = o
			break
	if other == null:
		return "%s has nobody but its smith" % a
	other.skills.erase(String(defs.get_def("processes", sp).get("skill", "")))
	other.ai.get("recipes", []).erase(sp)
	var theirs := Selling.choice(w, defs, other, home, [])
	if theirs != "":
		return "%s, who can't make it, makes the household's %s to sell" % [other.name, theirs]
	# every store at home full of other things, and the day's store one that doesn't take the goods
	var item := String(defs.get_def("processes", sp).outputs[0].item)
	for st in Places.stores(w, defs, home):
		_take(w, st.storage, item)
		var slots := int(defs.get_def("structures", st.type).storage.slots)
		for id in defs.ids("items"):
			if st.storage.size() >= slots:
				break
			if id != item and Places.accepts(defs, st, id) and Inventory.count(st.storage, id) == 0:
				_stock(w, st.storage, id, 1)
	if Places.store_for(w, defs, e, home, item) != null:
		return "a store at home still has room for %s" % item
	var granary := {"type": "stone_granary", "storage": [], "pos": [0, 0]}
	if Places.accepts(defs, granary, item):
		return "a stone granary takes %s" % item
	var d = Chronicle.day_of(e, home, granary, Places.fires_in_use(w, defs, home), {}, {}, null, {"foods": [], "members": Places.members(w, a)})
	var before := Inventory.count(e.inventory, item)
	var used: float = Selling.member_day(w, defs, d, 8.0)
	print("   %s: %.1f h; %s in the pack %d -> %d, the granary holds %s" % [sp, used, item, before, Inventory.count(e.inventory, item), granary.storage])
	if not granary.storage.is_empty():
		return "the granary was given %s" % [granary.storage]
	if used > 0.0 and Inventory.count(e.inventory, item) <= before:
		return "what was made went nowhere"
	return _ledger_problems(w)


## The caravan's choice: of two markets with food to spare, the one that would pay the most food for
## what the short village carries, not the nearest.
func a_short_village_sends_its_caravan_to_whoever_pays_most() -> String:
	var m := {"id": "a", "mid": Vector2(0, 0), "n": 3, "days": 1.0, "target": 10.0, "short_nut": 300.0}
	var near := {"id": "near", "mid": Vector2(20, 0), "n": 3, "days": 30.0, "keep": 8.0, "pays": 40.0}
	var far := {"id": "far", "mid": Vector2(90, 0), "n": 3, "days": 30.0, "keep": 8.0, "pays": 300.0}
	var to := Rounds.target(m, "buy", [m, near, far])
	if to != "far":
		return "went to %s, not the one paying most" % to
	# the real reading: a smiths' village with steel tools to spare, short of food
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[2]
	_empty_food(w, a)
	_put(w, a, "steel_pickaxe", 6)
	_put(w, a, "steel_axe", 4)
	_put(w, b, "barley", 400 * maxi(2, Places.members(w, b).size()))
	var ms: Array = Rounds.markets(w, defs)
	var mine: Dictionary = {}
	for x in ms:
		if String(x.id) == a:
			mine = x
	Rounds.pays(w, defs, mine, ms)
	var got := {}
	for x in ms:
		if x.has("pays"):
			got[String(x.id)] = roundi(float(x.pays))
	print("   %s short by %d nutrition; what each would pay in food: %s" % [a, roundi(float(mine.short_nut)), got])
	if int(got.get(b, 0)) <= 0:
		return "%s, with food to spare, would pay nothing for steel" % b
	if Rounds.target(mine, "buy", ms) == "":
		return "nowhere to go"
	return ""


## The round itself: steel tools out, food home, nothing made or lost.
func the_caravan_brings_food_home_for_goods() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[2]
	_empty_food(w, a)
	_put(w, a, "steel_pickaxe", 6)
	_put(w, a, "steel_axe", 4)
	_put(w, b, "barley", 400 * maxi(2, Places.members(w, b).size()))
	var c = Rounds.carrier(w, defs, a)
	if c == null or not Rounds._set_out(w, defs, c, a, b, "buy"):
		return "no caravan set out"
	Rounds._finish(w, defs, c)
	var food := 0.0
	for st in Places.stock(w, defs, Places.area(w, a)):
		food += float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) * int(st.qty)
	print("   home with %.0f nutrition of food; steel pickaxes left %d; %s holds %d" % [food, Places.count_at(w, defs, Places.area(w, a), "steel_pickaxe"), b, Places.count_at(w, defs, Places.area(w, b), "steel_pickaxe")])
	if food <= 0.0:
		return "no food came home"
	return _ledger_problems(w)


func selling_goes_on_the_same_after_a_reload() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[2]
	var e = _master(w, a)
	_put(w, a, "steel", 12)
	_put(w, a, "poles", 20)
	_put(w, b, "barley", 400 * maxi(2, Places.members(w, b).size()))
	var home: Rect2i = Places.area(w, a)
	Selling.appraise(w, defs, e, home, a)
	var w2 := _reload(w)
	var k1 = w.entities[int(w.place_ids[a])].ai.get("sell")
	var k2 = w2.entities[int(w2.place_ids[a])].ai.get("sell")
	if str(k1) != str(k2):
		return "the appraisal changed on load: %s v %s" % [k1, k2]
	var e2 = w2.entities[e.id]
	if Selling.choice(w, defs, e, home, []) != Selling.choice(w2, defs, e2, home, []):
		return "the choice changed on load"
	return ""


## 1.2 (found by the industry census: a smiths' village of three smelted and forged spears every day on
## 2-4 days of food a head, until its people left it for food). Short of food, the household's own
## smithing waits (only a tool its work can't be done without); fed, the same smith smelts and forges.
func a_short_smith_feeds_before_forging() -> String:
	var res := []
	for days in [2.0, 30.0]:
		var r := _smiths_world()
		var w: World = r[0]
		var a: String = r[1]
		var e = _master(w, a)
		_put(w, a, "iron_ore", 8)
		_put(w, a, "charcoal", 8)
		_put(w, a, "iron", 6)
		_put(w, a, "poles", 10)
		_empty_food(w, a)
		var nut := float(defs.get_def("items", "dried_berries").properties.nutrition)
		_put(w, a, "dried_berries", int(days * Raids.per_day_food(defs) / nut) * Places.members(w, a).size())
		var home: Rect2i = Places.area(w, a)
		var store = Raids.store_in(w, home)
		var ctx := {"members": Places.members(w, a), "fuel_days": 1e9, "slots": 20}
		var t0 := w.time
		var used: float = Smithing.member_day(w, defs, e, home, store, 8.0, {}, {}, ctx)
		var made := []
		for ev in w.events:
			if int(ev.t) >= t0 and String(ev.kind) == "made" and int(ev.who[0]) == int(e.id):
				made.append(String(ev.data.get("process", "")))
		print("   %.0f days of food a head: %.1f h at the smith's own work %s; short %s" % [days, used, made, ctx.get("food_short")])
		res.append([used, made, bool(ctx.get("food_short", false))])
	if not bool(res[0][2]) or bool(res[1][2]):
		return "short of food not read: %s" % [res]
	for pid in res[0][1]:   # (a tool the work can't be done without may still be made: nothing else)
		var out := String(defs.get_def("processes", pid).outputs[0].item) if not defs.get_def("processes", pid).get("outputs", []).is_empty() else ""
		if pid.begins_with("smelt_") or (out != "" and not "tool" in defs.get_def("items", out).get("tags", [])):
			return "short of food, the smith still did %s" % pid
	if float(res[1][0]) <= float(res[0][0]):
		return "fed, the smith did no more (%.1f h) than short (%.1f h)" % [float(res[1][0]), float(res[0][0])]
	return ""


## The selling drive end to end, on stripped land: the smith's household, five days of food a head, makes
## forged tools to sell rather than gather (and its own axe doesn't count against the goods waiting);
## the pile sends the caravan out even fed (wares before "sell"), the wares packed first and kept in
## the pack; the neighbour gives food for them and the food comes home.
func the_selling_drive_brings_food_home() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[2]
	var e = _master(w, a)
	e.skills["smithing"] = 8.0
	_put(w, a, "iron", 12)
	_put(w, a, "poles", 20)
	_put(w, a, "charcoal", 20)
	_empty_food(w, a)
	var nut := float(defs.get_def("items", "dried_berries").properties.nutrition)
	_put(w, a, "dried_berries", int(5.0 * Raids.per_day_food(defs) / nut) * Places.members(w, a).size())
	_put(w, b, "barley", 400 * maxi(2, Places.members(w, b).size()))
	var home: Rect2i = Places.area(w, a)
	var best: Dictionary = Selling.best_for(w, defs, e, home, a)
	print("   on stripped land the best to sell: %s at %.1f food an hour, to %s" % [best.get("p", "-"), float(best.get("r", 0.0)), best.get("to", "-")])
	if best.is_empty() or not String(best.p).begins_with("forge_"):
		return "no forged good was the craft for market: %s" % [best]
	var store = Raids.store_in(w, home)
	var d = Chronicle.day_of(e, home, store, Places.fires_in_use(w, defs, home), {}, {}, null, {"foods": [], "members": Places.members(w, a)})
	var used: float = Selling.member_day(w, defs, d, 8.0)
	var item := String(defs.get_def("processes", String(best.p)).outputs[0].item)
	var heads := Places.members(w, a).size()
	print("   %.1f h at the forge; %d %s at home, %d of them waiting to be sold" % [used, Places.count_at(w, defs, home, item), item, Selling.waiting(w, defs, home, item, heads)])
	if used <= 0.0:
		return "the smith didn't make to sell"
	# the pile, made up to the most it makes ahead, and the household fed: out to market all the same
	_put(w, a, item, Selling.STOCK_MOST + heads - Places.count_at(w, defs, home, item))
	_put(w, a, "dried_berries", int(25.0 * Raids.per_day_food(defs) / nut) * heads)
	var m := {}
	for x in Rounds.markets(w, defs):
		if String(x.id) == a:
			m = x
	if not bool(m.get("wares", false)) or Rounds.reason(m) != "buy":
		return "a fed village with its wares piled didn't go to market: wares %s, reason '%s'" % [m.get("wares", false), Rounds.reason(m)]
	var c = Rounds.carrier(w, defs, a)
	if c == null or not Rounds._set_out(w, defs, c, a, b, "buy"):
		return "no caravan set out"
	var packed := Inventory.count(c.inventory, item)
	var food0 := Places.food_at(w, defs, home)
	Rounds._finish(w, defs, c)
	var food1 := Places.food_at(w, defs, home)
	print("   the caravan packed %d %s; home with %.0f more food; %s holds %d" % [packed, item, food1 - food0, b, Places.count_at(w, defs, Places.area(w, b), item)])
	if packed < Selling.STOCK_MOST / 2:
		return "the wares didn't go: %d packed" % packed
	if food1 <= food0:
		return "no food came home for the wares"
	return _ledger_problems(w)


# --- work_parties --------------------------------------------------------------------------------

## A made map's smithing village out of ore, knowing a deposit within a party's reach: [w, pid, deposit].
func _party_world() -> Array:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var area: Rect2i = Places.area(w, a)
	for st in Places.stores(w, defs, area):
		_take(w, st.storage, "iron_ore")
	var c := area.get_center()
	var best := Vector2i(-1, -1)
	for q in Tales.deposits(w, defs):
		if Combat.dist(c, q) <= Parties.REACH and (best.x < 0 or Combat.dist(c, q) < Combat.dist(c, best)):
			best = q
	if best.x >= 0:
		Prospect.learn_deposit(w, a, best)
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	return [w, a, best]


func _haul(stacks: Array) -> int:
	return Inventory.count(stacks, "stone") + Inventory.count(stacks, "iron_ore") + Inventory.count(stacks, "silver_ore")


## Out of ore with a deposit known: a party of three to five sets out for it, pickaxes and a cart drawn;
## at the ground (worked off the screen) it digs a day and a night and comes home laden.
func a_smiths_village_sends_a_work_party() -> String:
	var r := _party_world()
	var w: World = r[0]
	var a: String = r[1]
	if r[2].x < 0:
		return "no ore within a party's reach of %s" % a
	if Parties.want_of(w, defs, a, Places.area(w, a)) != "ore":
		return "a smithing village out of ore wants '%s'" % Parties.want_of(w, defs, a, Places.area(w, a))
	_put(w, a, "handcart", 1)
	_put(w, a, "pickaxe", 3)
	var party := Parties.party_of(w, defs, a)
	print("   %s's party: %s" % [a, party.map(func(m): return "%s (tier %d)" % [m.name, m.tier])])
	if party.size() < Parties.MIN_FOLK or party.size() > Parties.MOST:
		return "a party of %d" % party.size()
	for m in party:
		if m.tier == 3:
			Tier3.lift_one(w, defs, m)
	var to := ""
	for t in Parties.targets(w, defs, party[0]):
		if String(t.what) == "ore":
			to = String(t.to)
	if to == "" or not Parties.start(w, defs, party, to):
		return "no party set out (to '%s')" % to
	var g = Trip.band_of(w, party[0])
	var tr: Dictionary = Trip.state(g)
	var carts := party.filter(func(m): return Inventory.count(m.inventory, "handcart") > 0).size()
	print("   out to %s: %d of the band, %d with a cart" % [tr.nm, Trip.people(w, g).size(), carts])
	if String(tr.stage) != "out" or Trip.people(w, g).size() < Parties.MIN_FOLK:
		return "the party didn't go out together: %s" % tr.stage
	var before := 0
	for m in party:
		before += _haul(m.inventory)
	Trip.resolve_away(w, defs, g, true)
	var after := 0
	for m in party:
		after += _haul(m.inventory)
	var over := w.events.filter(func(ev): return String(ev.kind) == "trip_over" and String(ev.data.get("k", "")) == "quarry")
	print("   home laden: %d stone and ore more in their packs; %s" % [after - before, over.map(func(ev): return ev.data.get("got"))])
	if over.is_empty() or after - before < 10:
		return "the party came home with %d" % (after - before)
	return _ledger_problems(w)


## 1.2 (found by the industry census: no work party went in any run). A smiths' village out of ore,
## with no deposit told of (its own outcrop needs no prospector, so it never became one "known"),
## skipped day by day: it sends a party of its own to the nearest ore, its pickaxe fetched from the
## stores, and the ore comes home. Nothing here drives Parties: only the day step runs.
func a_short_smiths_village_sends_a_party_on_its_own() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var area: Rect2i = Places.area(w, a)
	for st in Places.stores(w, defs, area):
		_take(w, st.storage, "iron_ore")
	for m in Places.members(w, a):
		_take(w, m.inventory, "iron_ore")
	if not Prospect.known(w, a).is_empty():
		return "the village knew a deposit already: %s" % [Prospect.known(w, a)]
	_put(w, a, "pickaxe", 3)
	var nut := float(defs.get_def("items", "dried_berries").properties.nutrition)
	_put(w, a, "dried_berries", int(30.0 * Raids.per_day_food(defs) / nut) * Places.members(w, a).size())
	w.pc_entity().pos = AWAY
	var ev0 := w.events.size()
	Skip.begin(w, defs)
	var went := -1
	for d in 40:
		Chronicle.day(w, defs)
		for i in range(ev0, w.events.size()):
			var ev = w.events[i]
			if String(ev.kind) == "trip_over" and String(ev.data.get("k", "")) == "quarry" and String(ev.data.get("place", "")) == a:
				went = d
				print("   day %d: %s's work party home from %s with %s" % [d, a, ev.data.get("nm", ""), ev.data.get("got", {})])
				break
		ev0 = w.events.size()
		if went >= 0:
			break
	if went < 0:
		return "no work party went from %s in 40 skipped days (want '%s', party %d)" % [a, Parties.want_of(w, defs, a, area), Parties.party_of(w, defs, a).size()]
	var ore := Places.count_at(w, defs, area, "iron_ore")
	print("   ore at home now %d" % ore)
	if ore < 20:
		return "the party brought only %d ore home" % ore
	return _ledger_problems(w)


## 1.2 (sell_to_eat; the coordinator: "a smiths' village emptying out when its land thins is a failure
## of the design... it should not die out because selling can't feed it"). Found by the census: on thinned
## land the caravans brought a fifth of the food home, and still the last two left "for food" between
## rounds, when the stores ran low against a neighbour's. A village whose caravan brought food home within
## Moving.TRADE_DAYS holds its people (Moving.ties: TIE_TRADE): with its stores low and a full neighbour,
## a member would go; with food lately come home by its caravans, they stay.
func a_village_fed_by_its_caravans_holds_its_people() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[2]
	var Moving = load("res://sim/systems/moving.gd")
	_empty_food(w, a)
	var nut := float(defs.get_def("items", "dried_berries").properties.nutrition)
	_put(w, a, "dried_berries", int(2.0 * Raids.per_day_food(defs) / nut) * Places.members(w, a).size())   # two days a head
	_put(w, b, "barley", 400)
	var pe = w.entities[int(w.place_ids[a])]
	pe.ai.erase("fed_at")
	var goes := 0
	for m in Places.members(w, a):
		var bp: Dictionary = Moving.better_place(w, defs, m, {})
		goes += 1 if not bp.is_empty() else 0
	pe.ai["fed_at"] = Clock.day(w.time)
	var stays := 0
	for m in Places.members(w, a):
		stays += 1 if Moving.better_place(w, defs, m, {}).is_empty() else 0
	print("   %s on two days of food: %d would leave; with its caravan home with food today, %d of %d stay" % [a, goes, stays, Places.members(w, a).size()])
	if goes == 0:
		return "nobody would leave a village on two days of food (the case doesn't test the tie)"
	if stays < Places.members(w, a).size():
		return "the caravan's food didn't hold them"
	pe.ai["fed_at"] = Clock.day(w.time) - Moving.TRADE_DAYS - 1
	if Moving.better_place(w, defs, Places.members(w, a)[0], {}).is_empty() and goes == Places.members(w, a).size():
		return "the tie held past TRADE_DAYS"
	return ""


## 1.2 (tools_wear; the plan: "so smiths always have buyers"). A village with no forge whose axes are
## gone wants a forged tool nobody of it can make (the plainest its work wants better than it holds) (Rounds.tool_want); its round goes to the smiths'
## village with axes to spare beyond one a head (`spare_of` "tool"), even past the ordinary reach,
## pays in food, and brings the axe home. Stone tools any household makes are never sent for.
func a_village_without_a_forge_sends_for_a_tool() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	var b: String = r[2]
	var ab: Rect2i = Places.area(w, b)
	if Smithing.forge_at(w, defs, ab) != null:
		return "the neighbour %s has a forge" % b
	for it in ["axe", "stone_axe", "steel_axe"]:
		for st in Places.stores(w, defs, ab):
			_take(w, st.storage, it)
		for m in Places.members(w, b):
			_take(w, m.inventory, it)
	_put(w, b, "barley", 300)
	var tw := Rounds.tool_want(w, defs, b)
	print("   %s, no axe and no forge, would send for: '%s'" % [b, tw])
	if tw == "" or tw.begins_with("stone_"):
		return "no forged tool wanted (got '%s')" % tw
	_put(w, a, tw, 14)   # (the smiths have them to spare)
	var ms: Array = Rounds.markets(w, defs)
	var m := {}
	for o in ms:
		if String(o.id) == b:
			m = o
	var want: Dictionary = Rounds.want_of(w, defs, m)
	if String(want.get("k", "")) != "tool":
		return "the village's want was %s, not a tool" % [want]
	m["want"] = want
	Rounds._spares(w, defs, ms, "tool", want)
	var to := Rounds.target(m, "tool", ms)
	print("   want %s; the round goes to %s" % [want, to])
	if to != a:
		return "the round went to '%s', not the smiths at %s" % [to, a]
	var c = Rounds.carrier(w, defs, b)
	if c == null or not Rounds._set_out(w, defs, c, b, a, "tool", {}, want):
		return "no round set out"
	var before := Places.count_at(w, defs, ab, String(want.item)) + Inventory.count(c.inventory, String(want.item))
	Rounds._finish(w, defs, c)
	var after := Places.count_at(w, defs, ab, String(want.item)) + Inventory.count(c.inventory, String(want.item))
	print("   home with %d %s more" % [after - before, want.item])
	if after <= before:
		return "the tool didn't come home"
	return _ledger_problems(w)


## 1.2 (tools_wear; the coordinator: "weapons and shields wear in fights"). A fight decided by the numbers
## (Trouble.clash, the skip's and the far tier's) wears each defender's weapon and shield by
## `clash.blows` uses, as a live fight's blows would: the clubs and shields are worn, and some break.
func a_clash_wears_the_fighters_arms() -> String:
	var r := _smiths_world()
	var w: World = r[0]
	var a: String = r[1]
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	var folk: Array = Places.members(w, a)
	for m in folk:
		_stock(w, m.inventory, "club", 1)
		_stock(w, m.inventory, "shield", 1)
	var raiders := []
	for i in 3:
		raiders.append({"worth": 4.0, "e": null, "nm": "a raider"})
	var Trouble = load("res://sim/systems/trouble.gd")
	var broke0 := w.events.filter(func(ev): return String(ev.kind) == "tool_broke").size()
	var uses := 0
	for k in 20:
		Tools.tally = {}
		w.skipping = true
		Trouble.clash(w, defs, a, raiders.duplicate(true))
		w.skipping = false
		for it in Tools.tally:
			if not String(it).begins_with("u:"):
				uses += int(Tools.tally[it])
		for m in Places.members(w, a):   # (armed again for the next)
			if Inventory.count(m.inventory, "club") == 0:
				_stock(w, m.inventory, "club", 1)
			if Inventory.count(m.inventory, "shield") == 0:
				_stock(w, m.inventory, "shield", 1)
	Tools.tally = null
	var broke := w.events.filter(func(ev): return String(ev.kind) == "tool_broke").size() - broke0
	print("   20 clashes at %s: %d uses worn on clubs and shields, %d broke" % [a, uses, broke])
	if uses <= 0 or broke <= 0:
		return "the clashes wore nothing (%d uses, %d broke)" % [uses, broke]
	return ""


## In a skip: the party works the ground by the numbers and the haul goes straight into the stores.
func a_work_party_by_the_numbers_fills_the_stores() -> String:
	var r := _party_world()
	var w: World = r[0]
	var a: String = r[1]
	var area: Rect2i = Places.area(w, a)
	_put(w, a, "pickaxe", 3)
	var party := Parties.party_of(w, defs, a)
	var ore0 := Places.count_at(w, defs, area, "iron_ore")
	var to := ""
	for t in Parties.targets(w, defs, party[0]):
		if String(t.what) == "ore":
			to = String(t.to)
	if not Parties.settle_now(w, defs, party, to):
		return "not settled"
	var ore := Places.count_at(w, defs, area, "iron_ore")
	print("   ore at home %d -> %d" % [ore0, ore])
	if ore <= ore0:
		return "no ore reached the stores"
	return _ledger_problems(w)


## Parity: the player sets a work party for the nearest rock as any band is set, and may join a
## village's party beside its leader; what they dig counts for it.
func the_player_leads_or_joins_a_work_party() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var ts: Array = Trip.targets(w, defs, pc, "quarry")
	if ts.is_empty():
		return "nowhere for the player's work party"
	var why := Trip.set_trip(w, defs, pc, "quarry", String(ts[0].to))
	if why != "":
		return "the player can't set a work party: %s" % why
	Trip.finish(w, defs, Trip.band_of(w, pc), "called_off")
	var r := _party_world()
	var w2: World = r[0]
	var a: String = r[1]
	_put(w2, a, "pickaxe", 3)
	var party := Parties.party_of(w2, defs, a)
	for m in party:
		if m.tier == 3:
			Tier3.lift_one(w2, defs, m)
	var to := ""
	for t in Parties.targets(w2, defs, party[0]):
		to = String(t.to)
	if not Parties.start(w2, defs, party, to):
		return "no party"
	var l = party[0]
	var pc2 = w2.pc_entity()
	pc2.pos = Places.free_beside(w2, Rect2i(l.pos, Vector2i.ONE), l.pos)
	Social.shift(w2, l.id, pc2.id, 10.0)
	var jw := Commands.apply(w2, defs, {"type": "join_party", "of": l.id})
	if jw != "":
		return "the player can't join: %s" % jw
	var g = Trip.band_of(w2, l)
	if Trip.band_of(w2, pc2) != g:
		return "the player isn't of the party"
	Trip.resolve_away(w2, defs, g, true)
	if Trip.band_of(w2, pc2) != null:
		return "the player is still of a party that's over"
	var errs := Array(Invariants.check(w2, defs))
	return "" if errs.is_empty() else "invariants: %s" % [errs.slice(0, 3)]


func a_work_party_goes_on_the_same_after_a_reload() -> String:
	var r := _party_world()
	var w: World = r[0]
	var a: String = r[1]
	_put(w, a, "pickaxe", 3)
	var party := Parties.party_of(w, defs, a)
	for m in party:
		if m.tier == 3:
			Tier3.lift_one(w, defs, m)
	var to := ""
	for t in Parties.targets(w, defs, party[0]):
		to = String(t.to)
	if not Parties.start(w, defs, party, to):
		return "no party"
	var w2 := _reload(w)
	var g1 = Trip.band_of(w, party[0])
	var g2 = Trip.band_of(w2, w2.entities[party[0].id])
	if g2 == null or str(Trip.state(g1)) != str(Trip.state(g2)):
		return "the party changed on load"
	return ""


## The village's own choice: out of ore, with a deposit known, some day soon (a hashed chance a day,
## a rest between) it sends three to five; one at a time.
func a_village_short_of_ore_sends_one_on_its_own() -> String:
	var r := _party_world()
	var w: World = r[0]
	var a: String = r[1]
	if r[2].x < 0:
		return "no ore within a party's reach of %s" % a
	_put(w, a, "pickaxe", 3)
	var sent = null
	var days := 0
	for i in 60:
		var l = Parties.npc_day(w, defs)
		if l != null and Places.home_id(w, l) == a:
			sent = l
			break
		w.time += Clock.DAY
		days += 1
	if sent == null:
		return "%s sent no party in 60 days" % a
	var g = Trip.band_of(w, sent)
	var n: int = Trip.people(w, g).size() if g != null else -1
	print("   day %d: %s leads %d out to %s" % [days, sent.name, n, Trip.state(g).get("nm", "?") if g != null else "?"])
	if g == null or n < Parties.MIN_FOLK or n > Parties.MOST:
		return "a party of %d" % n
	if Parties.npc_day(w, defs) != null and Parties.out_from(w, a) and Trip.trips(w).filter(func(t): return String(Trip.state(t).get("p", "")) == a).size() > 1:
		return "a second party while one is out"
	return _ledger_problems(w)
