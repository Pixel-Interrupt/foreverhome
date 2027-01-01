extends RefCounted
## Household crafts kept up from the stores (0.61; the player, asked whether villagers should
## stitch the pelts piling up from the snares: "Yes, stitch them").
##
## A craft with `villagers_keep` N in its data (stitch_pelts: 4) is one a household does by
## itself: while every store at home and the packs of its villagers hold the craft's inputs (four
## rabbit pelts) and fewer than N of its first output (hides), one of them who can (the craft's
## skill level, its station at home, its season; never the player, whose hands are theirs) makes
## one, a round at a time. A hide is the household's for whatever wants one (a cloak, a bow, a
## handcart, a sling, a staff): four put by covers the next of them, and past that the pelts are
## trade goods as before. Priorities' "home_craft" (worked out once an hour a home, with the
## rest), so every tier reads one want:
##  - the bubble (AI goal `home_craft`, `act`): the inputs fetched from the stores, to the
##    station or the workshop, the work; the hide goes back by the usual putting away
##    (AI._to_put_away takes a home craft's output, beyond what is held for a craft);
##  - the hourly tier (`act_away`, Tiers.step's arm): an hour's work kept as progress on
##    `t2.hcraft` {pid, h}, the round done at once from the stores when it is due;
##  - the day step and tier 3 (`member_day`, from Chronicle._member_work): rounds within
##    DAY_HOURS, done at once from the stores.
## Every round is Work._complete's (Textiles.do_round): the inputs out and the output in through
## the ledger, the yield by the crafter's hand, the skill grown. Nothing new is saved but the
## hourly tier's progress.
##
## 0.96 (the designer: "Definitely let villagers smelt ore into iron"): smelt_iron is a home craft,
## kept up to `keep_a_head` bars a head (two; at least `villagers_keep`), and make_charcoal
## `feeds` it: charcoal is burned only while a smelt would run but for it (ore at home, iron short,
## someone who can smelt). Both are `not_pc_home` (the player's ore and charcoal are theirs to
## spend). A craft at a station that burns (the forge) has it lit first, preferring a fuel the
## craft doesn't take (firewood, not the smelt's charcoal): the bubble feeds it a log (`_light`),
## the hourly tier and the day step light it as the smith's forging does (`_fire_up`:
## Smithing.light) and keep it at full burn for the round. A craft whose inputs burn waits while
## the household's fuel is pressed (FUEL_PRESSED). The iron goes to the forge's store, where the
## smith's tools and arms (Smithing.job, Tools, Arms) already take it.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const CART := "oxcart"
const HIDE := "hide"   # 1.6 (oxcart_hides): left for a building that waits for it (`hides_due`)
const GOAL := "home_craft"
const SCORE := 0.26        # a chore, as taking a spare thing apart (0.26): with no hide put by, above raising a building (0.29)...
const SCORE_PER_U := 0.06  # ...and below putting away (0.32); u is how far short of the keep
const DAY_HOURS := 3.0     # the day step: hours one of a household gives it a day (0.96: one round always, if the day has the hours: a smelt is three)
const FUEL_PRESSED := 0.5  # 0.96: no fuel into a craft (charcoal burned, or smelted) while the household's fuel want is this short
const NONE := {}
const NO_LIST := []
const OAK := "res://sim/systems/oaksong.gd"
const LOAD_HOURS := 0.5    # 1.3 (charcoal_unattended): the day step's time to load a smelter and set it going


static func _charring():
	return Lazy.l("res://sim/systems/charring.gd")

static var _defs_seen = null
static var _crafts := []   # [pid, output item, keep, keep a head, feeds, not at the player's home, score], by id


## The crafts a household keeps up: [[pid, output, keep, a head, feeds, not_pc_home, score]], by id.
static func crafts(defs) -> Array:
	if is_same(_defs_seen, defs):
		return _crafts
	_defs_seen = defs
	_crafts = []
	var ids: Array = defs.ids("processes").duplicate()
	ids.sort()
	for pid in ids:
		var d: Dictionary = defs.get_def("processes", pid)
		if int(d.get("villagers_keep", 0)) <= 0 or d.get("outputs", NO_LIST).is_empty() or d.get("inputs", NO_LIST).is_empty():
			continue
		_crafts.append([String(pid), String(d.outputs[0].item), int(d.villagers_keep), float(d.get("keep_a_head", 0.0)),
				String(d.get("feeds", "")), bool(d.get("not_pc_home", false)), float(d.get("keep_score", SCORE))])
	return _crafts


## 0.96: how many of a craft's output a household of `n` keeps: its `villagers_keep`, or its
## `keep_a_head` a head when that is more.
static func keep_of(c: Array, n: int) -> int:
	return maxi(int(c[2]), ceili(float(c[3]) * float(n) - 1e-6))


static func _craft(defs, pid: String) -> Array:
	for c in crafts(defs):
		if String(c[0]) == pid:
			return c
	return NO_LIST


## Whether `item` is something a household keeps up by a home craft (a hide): put away when carried.
## 0.96: not a smelt's chain (a craft that feeds another, or is fed): the iron and the charcoal are
## the smith's materials, carried to the next round or put by at the forge (`_put_by` away; the
## forge's store by the usual putting away of materials); taken as kept-at-home things, a smith
## with iron fetched for a tool at the forge was sent to put it away every hour, and the hourly
## tier's putting away (Tiers._deposit) leaves materials in the pack: it never ended.
static func is_kept(defs, item: String) -> bool:
	if "clothing" in defs.get_def("items", item).get("tags", NO_LIST):
		return false   # 1.6 (dye_the_garment): a dyed smock is worn, not a material to put by
	for c in crafts(defs):
		if String(c[1]) == item:
			if bool(defs.get_def("processes", String(c[0])).get("material", false)):
				return false   # 1.2 (steel): a smith's material, as the smelt's iron is
			return String(c[4]) == "" and not crafts(defs).any(func(o): return String(o[4]) == String(c[0]))
	return false


## Priorities' "home_craft" for a home: {pid, item, u, keep} for the first craft (by id) whose inputs
## the stores and the villagers' packs hold, with fewer than its `keep` of the output, and one
## of `people` (not the player) able to do it; else {}.
## 0.96: `out`, the household's other wants so far (its fuel: FUEL_PRESSED); a `feeds` craft only
## while the craft it feeds would run but for it (`_would_run`); a `not_pc_home` one never in the
## player's household.
static func want(world, defs, home: Rect2i, people: Array, stacks: Array, out := NONE) -> Dictionary:
	var list := crafts(defs)
	if list.is_empty() or home.size == Vector2i.ZERO:
		return NONE
	var folk := people.filter(func(o): return o.id != world.pc)
	if folk.is_empty():
		return NONE
	var pc_home := folk.size() < people.size()
	var pressed := float(out.get("fuel", NONE).get("u", 0.0)) >= FUEL_PRESSED
	for c in list:
		var pid := String(c[0])
		var item := String(c[1])
		if pc_home and bool(c[5]):
			continue
		var keep := keep_of(c, people.size())
		var have: int = _count(stacks, folk, item) + _charring().coming(world, defs, home, item)   # 1.3: what a loaded smelter will yet make counts as had
		var stands := String(defs.get_def("processes", pid).get("stands_in_for", ""))
		if stands != "":   # 1.6 (pikau_pack): the lesser pack, by those who have only pelts for one
			have += _count(stacks, folk, String(defs.get_def("processes", stands).outputs[0].item))
			if have < keep and _would_run(world, defs, home, people.size(), folk, stacks, stands, ""):
				continue
		if have >= keep:
			continue
		if (pressed or not _hearths_spare(defs, pid, out.get("fuel", NONE))) and _burns_inputs(defs, pid):
			continue
		var kf := String(defs.get_def("processes", pid).get("kept_for", ""))
		if kf != "" and not folk.any(func(o): return float(o.skills.get(kf, 0.0)) >= 1.0):
			continue   # 0.68: a craft kept only where someone practises its skill (paper and ink: a scribe's household)
		var kat := int(defs.get_def("processes", pid).get("kept_after_trips", 0))
		if kat > 0 and not Lazy.l("res://sim/systems/trip_kit.gd").sent_lately(world, Places.home_id(world, folk[0]), kat):
			continue   # 1.2: kept only by a household that sent a band out lately (sumpter packs: TripKit marks it)
		var ok := true
		for inp in defs.get_def("processes", pid).inputs:
			if _count(stacks, folk, String(inp.item)) < int(inp.qty):
				ok = false
				break
		if ok and bool(defs.get_def("processes", pid).get("material", false)):   # 1.5 (smelter_iron): no steel of the iron a building waits for
			var kept: Dictionary = Lazy.l("res://sim/systems/smithing.gd").kept_for_plans(world, defs, home)
			ok = defs.get_def("processes", pid).inputs.all(func(i): return _count(stacks, folk, String(i.item)) >= int(i.qty) + int(kept.get(String(i.item), 0)))
		if ok and defs.get_def("processes", pid).inputs.any(func(i): return String(i.item) == HIDE):   # 1.6 (oxcart_hides): no belt of the hides a cart waits for
			var due := hides_due(world, defs, home, Places.home_id(world, folk[0]))
			ok = due == 0 or defs.get_def("processes", pid).inputs.all(func(i): return String(i.item) != HIDE or _count(stacks, folk, HIDE) >= int(i.qty) + due)
		var tl := String(defs.get_def("processes", pid).get("requires", NONE).get("tool", ""))
		if ok and tl != "" and _count(stacks, folk, tl) < 1:
			ok = false   # 0.68: its tool at home or carried (a paper frame)
		if not ok:
			continue
		if not folk.any(func(o): return can(world, defs, o, pid, home)):
			continue
		if String(c[4]) != "" and not _would_run(world, defs, home, people.size(), folk, stacks, String(c[4]), item):
			continue
		var out_w := {"pid": pid, "item": item, "u": clampf(1.0 - float(have) / float(keep), 0.0, 1.0), "keep": keep}
		if float(c[6]) != SCORE:
			out_w["score"] = float(c[6])   # 0.96: a smith's smelting is a trade (keep_score)
		return out_w
	return NONE


## 1.6 (oxcart_hides): the hides the plans at home still wait for, left by the household's crafts (as
## Smithing.kept_for_plans leaves the iron), and those of a cart where `pid` has a cow, no cart, and somewhere to
## take one (Haulage.could_use_cart): made into belts as each came in, there were never two.
static func hides_due(world, defs, home: Rect2i, pid := "") -> int:
	var B = Lazy.l("res://sim/systems/building.gd")
	var n := 0
	var cart := false
	for p in world.plans:
		if B.of_home(world, p, home):
			n += int(B.missing(defs, p).get(HIDE, 0))
			cart = cart or String(p.type) == CART
	if pid != "" and not cart and Lazy.l("res://sim/systems/haulage.gd").could_use_cart(world, defs, pid):
		for i in defs.get_def("structures", CART).build.inputs:
			if String(i.item) == HIDE:
				n += int(i.qty)
	return n


## 0.96: whether home craft `fed` would run for the household but for `but` (charcoal for a smelt):
## fewer than its keep of its output, its other inputs at home or carried, one of `folk` able to.
static func _would_run(world, defs, home: Rect2i, n: int, folk: Array, stacks: Array, fed: String, but: String) -> bool:
	var c := _craft(defs, fed)
	if c.is_empty() or _count(stacks, folk, String(c[1])) >= keep_of(c, n):
		return false
	for inp in defs.get_def("processes", fed).inputs:
		if String(inp.item) != but and _count(stacks, folk, String(inp.item)) < int(inp.qty):
			return false
	return folk.any(func(o): return can(world, defs, o, fed, home))


## 1.3 (fire_whole_village: Ardbakk's charcoal burned the wood its hearths wanted, and in spring and
## summer the fuel want never reached FUEL_PRESSED): a craft whose inputs burn runs only on wood beyond
## what the hearths alone want (Priorities' `fuel.hearths`: their days and the winter's share, as a
## torch's wood is held to: Priorities.lamp_wood), so the home fires come first. `fuel` is the
## household's fuel want ({} when its stores and hearths hold all it wants: then always).
static func _hearths_spare(defs, pid: String, fuel: Dictionary) -> bool:
	if fuel.is_empty():
		return true
	var burns := 0
	for inp in defs.get_def("processes", pid).inputs:
		if float(defs.get_def("items", String(inp.item)).get("properties", NONE).get("fuel", 0.0)) > 0.0:
			burns += int(inp.qty)
	return float(fuel.have) >= float(fuel.get("hearths", fuel.want)) + float(burns)


## 0.96: whether any of `pid`'s inputs is a fuel (firewood into charcoal; since 1.3 charcoal is no fuel, so a smelt is not).
static func _burns_inputs(defs, pid: String) -> bool:
	for inp in defs.get_def("processes", pid).inputs:
		if float(defs.get_def("items", String(inp.item)).get("properties", NONE).get("fuel", 0.0)) > 0.0:
			return true
	return false


static func _count(stacks: Array, folk: Array, item: String) -> int:
	var n := Inventory.count(stacks, item)
	for o in folk:
		n += Inventory.count(o.inventory, item)
	return n


## Whether `e` can do `pid` at home: the skill known (a taught one), its level, its station, its season.
static func can(world, defs, e, pid: String, home: Rect2i) -> bool:
	var d: Dictionary = defs.get_def("processes", pid)
	if not Lazy.l("res://sim/systems/work.gd").knows_skill(defs, e, String(d.get("skill", ""))):
		return false
	if d.has("sung") and (Lazy.l(OAK).refusal(world, defs, e, d) != "" or not Lazy.l(OAK).tree_to_hand(world, defs, e, pid)):   # 1.5 (village_lights): a lantern-staff, sung beside a living tree
		return false
	return Lazy.l("res://sim/systems/textiles.gd").can_do(world, defs, e, pid, home)


static func score(pri: Dictionary) -> float:
	var hc: Dictionary = pri.get("home_craft", NONE)
	return float(hc.get("score", SCORE)) + SCORE_PER_U * float(hc.get("u", 0.0))


## 0.96: whether the household's home craft is the smith's (smithing's own, or one feeding it: the
## charcoal for a smelt), done in the day step as the first of the smith's day (Smithing.member_day).
static func smiths(defs, pri: Dictionary) -> bool:
	var pid := String(pri.get("home_craft", NONE).get("pid", ""))
	if pid == "":
		return false
	var c := _craft(defs, pid)
	var p := String(c[4]) if not c.is_empty() and String(c[4]) != "" else pid
	return String(defs.get_def("processes", p).get("skill", "")) == "smithing"


## The AI's job for `e` (every tier), from the household's want: {pid, item} when `e` can do it
## and the stores and `e`'s pack hold its inputs and fewer than its keep of the output; else {}.
static func job(world, defs, e, pri: Dictionary) -> Dictionary:
	if e.id == world.pc or e.in_break or not pri.has("home_craft"):
		return NONE
	var pid := String(pri.home_craft.get("pid", ""))
	var home: Rect2i = Places.home_area(world, e)
	if pid == "" or home.size == Vector2i.ZERO or not can(world, defs, e, pid, home):
		return NONE
	var stacks: Array = Places.stock(world, defs, home)
	var item := String(pri.home_craft.item)
	var keep := int(pri.home_craft.get("keep", 0))   # 0.96: the household's keep, as the want worked it out
	if keep <= 0:
		var c := _craft(defs, pid)
		keep = int(c[2]) if not c.is_empty() else 0
	var Ch = _charring()
	var have: int = Inventory.count(stacks, item) + Inventory.count(e.inventory, item) + Ch.coming(world, defs, home, item)   # (1.3: the smelter's charring counts)
	if have >= keep:
		return NONE
	var oven = Ch.free_oven(world, defs, home, pid)
	if oven != null:   # 1.3 (charcoal_unattended): a smelter standing free is loaded and left to char, not stood over
		var put_in: int = Ch.load_for(world, defs, e, home, oven, keep - have)
		if put_in > 0 or Inventory.count(oven.storage, String(Ch.round_of(defs, pid)[0])) >= int(Ch.round_of(defs, pid)[1]):
			return {"pid": pid, "item": item, "oven": int(oven.id), "load": put_in}
	for inp in defs.get_def("processes", pid).inputs:
		if Inventory.count(stacks, String(inp.item)) + Inventory.count(e.inventory, String(inp.item)) < int(inp.qty):
			return NONE
	var tl := String(defs.get_def("processes", pid).get("requires", NONE).get("tool", ""))
	if tl != "" and Inventory.count(stacks, tl) + Inventory.count(e.inventory, tl) < 1:
		return NONE
	return {"pid": pid, "item": item}


# --- doing it ------------------------------------------------------------------------------------

## The bubble: one step a think. What the round wants from the stores into the pack; then its
## station (a workshop when there's one at home, for a craft without one); then the work.
static func act(world, defs, e, j: Dictionary, goal := GOAL) -> void:   # (1.6: `goal`, whose work it is: systems/longing.gd's too)
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	var home: Rect2i = Places.home_area(world, e)
	var pid := String(j.get("pid", ""))
	if pid == "" or home.size == Vector2i.ZERO:
		return
	if j.has("oven"):   # 1.3 (charcoal_unattended): the smelter loaded and set going
		_charring().act(world, defs, e, home, int(j.oven), int(j.get("load", 0)), goal)
		return
	var d: Dictionary = defs.get_def("processes", pid)
	for inp in d.inputs:
		var short: int = int(inp.qty) - Inventory.count(e.inventory, String(inp.item))
		if short > 0:
			if not AI._fetch_home(world, defs, e, home, null, String(inp.item), short):
				AI._bench(world, e, goal)   # (it was there when the job was chosen: someone took it)
			return
	var tl := String(d.get("requires", NONE).get("tool", ""))
	if tl != "" and Inventory.count(e.inventory, tl) < 1:   # 0.68: its tool from the stores (a paper frame)
		if not AI._fetch_home(world, defs, e, home, null, tl, 1):
			AI._bench(world, e, goal)
		return
	var station := String(d.get("requires", NONE).get("station", ""))
	if station != "":
		var at = Places.station_in(world, defs, home, station)
		if at == null:
			AI._bench(world, e, goal)
			return
		var out := _unlit(defs, at)
		if out and _bring_fuel(world, defs, e, home, at, d, goal):
			return
		if not Places.touches(defs, at, e.pos):
			AI._walk(world, defs, e, AI._beside(world, defs, at, e.pos))
			return
		if out:   # 0.96: the forge lit first (a log on it)
			_light(world, defs, e, home, at, d, goal)
			return
	var why := String(Work.check(world, defs, e, pid).why)
	if why == "":
		if AI.to_workshop(world, defs, e, pid):
			return   # (sewing at the workshop, when there's one at home: quicker and better)
		AI._do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	elif why == Lazy.l(OAK).TREE_WHY:   # 1.5 (village_lights): to the living tree nearest home
		AI._to_tree(world, defs, e)
	else:
		AI._bench(world, e, goal)


## 0.96: a station that burns fuel (a forge, a hearth) and is out.
static func _unlit(defs, at: Dictionary) -> bool:
	var b: Dictionary = defs.get_def("structures", at.type).get("burns", NONE)
	return not b.is_empty() and not bool(b.get("magic", false)) and not Lazy.l("res://sim/systems/fire.gd").lit(at)


## 0.96: the fuels, those `d` doesn't take first (firewood before the smelt's charcoal), by id.
static func _fuels(defs, d: Dictionary) -> Array:
	var takes := {}
	for inp in d.inputs:
		takes[String(inp.item)] = int(inp.qty)
	var spare := []
	var also := []
	for id in defs.ids("items"):
		if float(defs.get_def("items", id).get("properties", NONE).get("fuel", 0.0)) > 0.0:
			(also if takes.has(String(id)) else spare).append(String(id))
	return spare + also


## 1.6.2 (forge_lit_before_work; the designer: "look like they're looking between the forge and either a hut or the
## market stall"): with nothing in the pack or in the station's own store to light it, the fuel is fetched before they
## go to it. (They went to the station first, from there to a store across the yard for a log, and, no longer
## beside the station, back to it with nothing: to and fro for hours.) True when the turn went on it, or there is none.
static func _bring_fuel(world, defs, e, home: Rect2i, at: Dictionary, d: Dictionary, goal: String) -> bool:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var takes := {}
	for inp in d.inputs:
		takes[String(inp.item)] = int(inp.qty)
	var fuels := _fuels(defs, d)
	var only: String = Fire._only(defs, at)
	for id in fuels:
		if Inventory.count(e.inventory, id) > int(takes.get(id, 0)) or (at.has("storage") and Fire._holds_fuel(defs, at, id, only)):   # (a campfire or a lean-to has no store)
			return false
	for id in fuels:
		if AI._fetch_home(world, defs, e, home, null, id, int(takes.get(id, 0)) + 1 - Inventory.count(e.inventory, id)):
			return true
	AI._bench(world, e, goal)
	return true


## 0.96 (the bubble): an out station beside `e` lit, a step a think: a fuel from the pack beyond
## what the craft takes, else from a store of home in reach (the forge's own), else one fetched
## from the stores; benched when home has nothing to burn.
static func _light(world, defs, e, home: Rect2i, at: Dictionary, d: Dictionary, goal := GOAL) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var takes := {}
	for inp in d.inputs:
		takes[String(inp.item)] = int(inp.qty)
	var fuels := _fuels(defs, d)
	for id in fuels:
		if Inventory.count(e.inventory, id) > int(takes.get(id, 0)):
			AI._do(world, defs, e, {"type": "feed_fire", "qty": 1, "fire": int(at.id), "item": id})
			return
	for id in fuels:
		var s = Fire.store_for(world, defs, e, at, id)
		if s != null:
			AI._do(world, defs, e, {"type": "feed_fire", "qty": 1, "fire": int(at.id), "item": id, "from": int(s.id)})
			return
	for id in fuels:
		if AI._fetch_home(world, defs, e, home, null, id, int(takes.get(id, 0)) + 1 - Inventory.count(e.inventory, id)):
			return
	AI._bench(world, e, goal)


## 0.96 (the hourly tier and the day step): the station `d` works at, lit for a round when it burns
## (Smithing.light, as the smith's forging: the pack, the forge's store, then the rest, firewood
## before the craft's own fuel): {} when it needs no fire, the lit structure, or null when there's
## nothing to light it with.
static func _fire_up(world, defs, e, d: Dictionary, home: Rect2i):
	var station := String(d.get("requires", NONE).get("station", ""))
	var at = Places.station_in(world, defs, home, station) if station != "" else null
	if at == null or not defs.get_def("structures", at.type).has("burns") or bool(defs.get_def("structures", at.type).burns.get("magic", false)):
		return NONE
	if not _unlit(defs, at):
		return at
	var takes: Array = d.inputs.map(func(i): return String(i.item))
	if Lazy.l("res://sim/systems/smithing.gd").light(world, defs, e, at, Places.store(world, defs, e, home), takes):
		return at
	return null


## The output made, out of `e`'s pack into the store at home it belongs in (away from the player).
static func _put_by(world, defs, e, home: Rect2i, item: String, keep := 0) -> void:   # (1.6: `keep`, their own of it)
	var n := Inventory.count(e.inventory, item) - keep
	if n > 0:
		Places.put_away_from(world, defs, e, home, e.inventory, item, n)


## The hourly tier's arm for `home_craft`: an hour's work on the round (kept on `t2.hcraft`
## {pid, h}: a round longer than an hour takes several), done at once from the stores when due.
static func act_away(world, defs, e, j: Dictionary) -> void:
	var home: Rect2i = Places.home_area(world, e)
	var pid := String(j.get("pid", ""))
	if pid == "" or home.size == Vector2i.ZERO:
		return
	if j.has("oven"):   # 1.3 (charcoal_unattended): loaded and set going within the hour
		var ov = _charring()._structure(world, int(j.oven))
		if ov != null:
			_charring().load_now(world, defs, e, home, ov, int(j.get("load", 0)))
		e.t2.erase("hcraft")
		return
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	var w: Dictionary = e.t2.get("hcraft", NONE)
	var h: float = (float(w.get("h", 0.0)) if String(w.get("pid", "")) == pid else 0.0) + 1.0
	var need: float = Tex.round_hours(world, defs, e, pid)
	if h >= need:
		var d: Dictionary = defs.get_def("processes", pid)
		var at = _fire_up(world, defs, e, d, home)   # 0.96: the forge lit for the smelt
		var own: int = Inventory.count(e.inventory, String(j.get("item", ""))) if j.has("keep_own") else 0
		if at != null and Tex.do_round(world, defs, e, pid, home):
			h -= need
			if not at.is_empty():
				Lazy.l("res://sim/systems/fire.gd").stoke(world, defs, at, int(need * 3600.0))   # (the round at full burn, as the smith's forging)
			_put_by(world, defs, e, home, String(j.get("item", "")), own)
		else:
			h = 0.0
	if h > 0.0:
		e.t2["hcraft"] = {"pid": pid, "h": _kept_hours(h)}
	else:
		e.t2.erase("hcraft")


## The day step and tier 3 (Chronicle._member_work): rounds within DAY_HOURS (of `hours`) while
## the want holds for `e`, each done at once from the stores, the output put by. Hours used.
static func member_day(world, defs, e, home: Rect2i, hours: float) -> float:
	if e.id == world.pc:
		return 0.0
	var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
	if not pri.has("home_craft"):
		return 0.0
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	var budget := minf(hours, DAY_HOURS)
	var used := 0.0
	var Heat = Lazy.l("res://sim/systems/smelter_heat.gd")   # 1.5 (smelter_heat): fed first, then worked
	if Heat.to_feed(world, defs, e, home, pri) != null and Heat.feed_now(world, defs, e, home):
		used += Heat.FEED_MINUTES / 60.0
	for i in 8:
		var j := job(world, defs, e, pri)
		if j.is_empty():
			break
		if j.has("oven"):   # 1.3 (charcoal_unattended): the smelter loaded and left to char (LOAD_HOURS of the day)
			var ov = _charring()._structure(world, int(j.oven))
			if ov == null or not _charring().load_now(world, defs, e, home, ov, int(j.get("load", 0))):
				break
			used += LOAD_HOURS
			continue
		var need: float = Tex.round_hours(world, defs, e, String(j.pid))
		if used + need > (budget if used > 0.0 else hours) + 1e-6:
			break   # (0.96: the first round whenever the day has the hours: a smelt is three, a little more for a tired smith)
		var at = _fire_up(world, defs, e, defs.get_def("processes", String(j.pid)), home)   # 0.96: the forge lit for the smelt
		if at == null or not Tex.do_round(world, defs, e, String(j.pid), home):
			break
		if not at.is_empty():
			Lazy.l("res://sim/systems/fire.gd").burn_working(world, defs, at, need)   # (the round at full burn, as Smithing._forge_day)
		used += need
		_put_by(world, defs, e, home, String(j.item))
	return used


## 0.80: hours kept in `t2` as a save reads them back (rule 7: a whole number is an int after a
## reload, so 1.0 kept as 1.0 made a saved world differ from the one that went on).
static func _kept_hours(h: float):
	var v := snappedf(h, 0.001)
	return int(v) if v == floorf(v) else v
