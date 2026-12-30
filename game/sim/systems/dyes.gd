extends RefCounted
## 1.3 Mercantile: the weavers (docs/MERCANTILE_130_PLAN.md pieces 6 and 7; asks `dyes`, `hangings`,
## `weavers_mercantile`; the designer, 2026-12-25: "Blue, red, and yellow"; "All three in").
##
##  - **Dye plants** (data/items/dyes.json, data/processes/dyes.json, data/crops/dyes.json): woad
##    (blue), madder (red), and weld (yellow). Each grows wild (`gather_woad` and `gather_weld` on the
##    meadows, `dig_madder` at the woods; now and then a seed comes with a round: the process's
##    `finds`) and can be sown (`sow_woad`, ...: a crop with `max_fields` 1, sown only while the
##    household is short of it: Textiles.sow_ok, as flax is). Not food.
##  - **The dye vat** (structure `dye_vat`, station `dye_vat`, a plan weavers know): `dye_<base>_<colour>`
##    turns wool cloth, linen, peasant clothes, or a wool tunic blue, red, or yellow with two of the
##    plant and a water. Dyed cloth sews into dyed clothes (`sew_<colour>_<garment>`). An item's `dye`
##    says its colour. Dyed things are worth more in trade (world.json `material_value`: data only, no
##    change to Trade). Dyed clothes are `fine` (households don't set out to make them, Textiles and
##    Tailoring pass them by: `is_dyed`).
##  - **Worn colours**: what someone wears on the body, dyed, is the colour of their tunic on the map
##    (`tunic_hex`, read by view/pictures.gd: the tunic colour the figure already has). Each dyed piece
##    worn earns a little esteem (`esteem_part`: upper.json `per_dyed` a piece, to `dyed_max`; Standing.esteem).
##  - **Hangings** (item `wall_hanging`, woven at a loom from yarn and one of each dye: `weave_hanging`):
##    hung on a dwelling's wall (`hang`, command `hang {structure}`; the structure's `hung`, carried by
##    the codec), it makes the home more comfortable for whoever sleeps there (Comfort.parts:
##    comfort.json `hanging`, something had, never expected, as paths are). It sells well (its worth).
##  - **Villagers** (the same code paths as the player): a household with a dye vat at home and someone
##    who knows a dyeing recipe keeps PLANT_KEEP of each dye plant by (Priorities' `dyes`: AI goal
##    `gather_dye`, the wild gathering in season: the bubble through AI._gather_by, the hourly tier an
##    hour's work, the day step and tier 3 Chronicle._work). Dyeing a length of each colour and weaving
##    a hanging are home crafts (`villagers_keep` 1: systems/home_crafts.gd), and making to sell
##    (systems/selling.gd) weighs selling dyed cloth and hangings like any craft. Once a day (`day`) a
##    household with a hanging in its stores hangs it on a dwelling of home whose wall is bare.
##  - **The weavers' kind** (weavers_mercantile): what ties it to the weaving village is what it knows
##    and has, as 1.2 tied the smiths to theirs (the smelter's plan, the forge): the weaving theme's
##    buildings list the dye vat (Bent.building_want raises it) and its goods the dyed things and
##    hangings (Bent.goods_mult: they have them to spare); `populate` (at founding, and once on an
##    older world's load) gives each village whose people know the loom the dye vat's plan, the dyeing
##    and hanging recipes, and seed of each plant, so its villagers grow, dye, weave, and sell. Nothing
##    names the kind: a household anywhere that learns the plan and the recipes does the same.
##
## Ties and cost: needs and intents (a household want, an AI goal shared out like any; esteem and
## comfort, tiers 4); bonds (a hanging and colours are what the household shows its neighbours; the
## trade goods weavers sell). Cost: a want worked out with the household's others once a game hour;
## the hanging walk once a day a village; the colour and the esteem term read from the pack's memo
## (Inventory.pack_memo), kept while the pack is the same. No per-frame work. Saved state: `hung` on a
## dwelling and the homestead entity's `dye130` stamp; whole numbers only.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const VAT := "dye_vat"
const HANGING := "wall_hanging"
const HUNG := "hung"            # a dwelling's key: hangings on its wall
const HANG_MOST := 1            # hangings a dwelling's walls take
const GOAL := "gather_dye"
const KEY := "dyes"             # Priorities' want
const SCORE := 0.25             # AI: a chore (as a home craft, 0.26), below raising a building (0.29)
const PLANT_KEEP := 4           # of each dye plant a household with a vat keeps by
const DAY_HOURS := 2.0          # the day step: hours one of a household gives it a day
const STAMP := "dye130"         # the homestead entity's: the weavers given their dyeing, once a world
const SEED_KIT := 6             # seed of each plant given to a weaving village's store
const COLOURS := {"blue": "3d5c9e", "red": "a8323a", "yellow": "cfa43a"}   # the tunic drawn for a colour worn
const NONE := {}
const NO_LIST := []


# --- colours ------------------------------------------------------------------------------------

## An item's dye ("blue", "red", "yellow"; "" for none).
static func colour_of(defs, item: String) -> String:
	return String(defs.get_def("items", item).get("dye", "")) if defs.has("items", item) else ""


## Whether an item was dyed (a dyed cloth or garment; not a dye plant).
static func is_dyed(defs, item: String) -> bool:
	return colour_of(defs, item) != "" and not "dye" in defs.get_def("items", item).get("tags", NO_LIST)


## The dyed pieces `e` wears, by slot: {slot: colour}. Kept on the pack's memo (Inventory.pack_memo:
## the same while the pack and what they chose to wear are), so the esteem read every hour and the
## figure cost nothing more.
static func worn_colours(defs, e) -> Dictionary:
	var memo: Dictionary = Inventory.pack_memo(defs, e)
	var got = memo.get("dyed")
	if got == null:
		got = {}
		var on: Dictionary = Lazy.l("res://sim/systems/needs.gd").worn(defs, e)
		for slot in on:
			if String(slot) == "" or not on[slot] is String:
				continue
			var c := colour_of(defs, String(on[slot]))
			if c != "" and is_dyed(defs, String(on[slot])):
				got[String(slot)] = c
		memo["dyed"] = got
	return got


## The tunic colour (hex, no '#') of what `e` wears on the body, dyed; "" when it isn't.
static func tunic_hex(defs, e) -> String:
	if e == null or e.kind != "person":
		return ""
	var c := String(worn_colours(defs, e).get("body", ""))
	return String(COLOURS.get(c, ""))


## Esteem's part for the dyed clothes `e` wears (Standing.esteem): `per_dyed` a piece, to `dyed_max`.
static func esteem_part(defs, e, c: Dictionary) -> float:
	if defs == null or float(c.get("per_dyed", 0.0)) <= 0.0 or e.kind != "person":
		return 0.0
	return minf(float(c.get("dyed_max", 0.0)), float(c.per_dyed) * float(worn_colours(defs, e).size()))


# --- hangings -----------------------------------------------------------------------------------

static func hung(s) -> int:
	return int(s.get(HUNG, 0)) if s is Dictionary else 0


## Whether `s` is a dwelling of `e`'s household (theirs to hang a thing in).
static func _theirs(world, defs, e, s) -> bool:
	if s == null or not Places.dwelling(defs, s):
		return false
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return false
	return s in Places.in_area(world, home)


## The dwelling of `e`'s household `e` stands in or beside, the one with the barest wall first
## (1.5, underfoot_first: of two as bare, the one stood in); null.
static func dwelling_beside(world, defs, e):
	if e.pos == null:
		return null
	var best = null
	for s in Places.in_area(world, Places.home_area(world, e)):
		if Places.dwelling(defs, s) and Places.touches(defs, s, e.pos) and (best == null or hung(s) < hung(best) or (hung(s) == hung(best) and Places.on(defs, s, e.pos) and not Places.on(defs, best, e.pos))):
			best = s
	return best


## "" if `e` could hang a hanging on `s` now, else why not.
static func hang_refusal(world, defs, e, s, from := NO_LIST) -> String:
	if s == null or not Places.dwelling(defs, s):
		return "There's no home's wall here to hang it on."
	if not _theirs(world, defs, e, s):
		return "That isn't your home to hang it in."
	if e.pos != null and from.is_empty() and not Places.touches(defs, s, e.pos):   # (from the pack: beside it; a household's own turn hangs from its stores)
		return "Go over to the house first."
	if hung(s) >= HANG_MOST:
		return "There's a hanging on that wall already."
	var src: Array = from if not from.is_empty() else e.inventory
	if Inventory.count(src, HANGING) < 1:
		return "You have no wall hanging to hang." if e.id == world.pc else "%s has no wall hanging." % e.name
	return ""


## Command `hang {structure}` (and a household's own, `day`): the hanging out of `from` (their pack)
## onto the wall. It stays an item no longer (the ledger), and counts on the dwelling.
static func hang(world, defs, e, s, from := NO_LIST) -> String:
	var why := hang_refusal(world, defs, e, s, from)
	if why != "":
		return why
	var src: Array = from if not from.is_empty() else e.inventory
	Inventory.take(src, HANGING, 1)
	world.ledger_change(HANGING, -1)
	s[HUNG] = hung(s) + 1
	world.record("hung", [e.id], {"structure": int(s.id), "type": String(s.type)})
	return ""


# --- the household's dye plants -----------------------------------------------------------------

static var _defs_seen = null
static var _plants := []   # [[plant item, its wild gathering], ...], by item


## The dye plants and the gathering that brings each in, from the data.
static func plants(defs) -> Array:
	if is_same(_defs_seen, defs):
		return _plants
	_defs_seen = defs
	_plants = []
	var by := {}
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("kind", "")) != "gather":
			continue
		for o in d.get("outputs", NO_LIST):
			var it := String(o.item)
			if "dye" in defs.get_def("items", it).get("tags", NO_LIST) and not by.has(it):
				by[it] = String(pid)
	var items: Array = by.keys()
	items.sort()
	for it in items:
		_plants.append([String(it), String(by[it])])
	return _plants


## Whether `e` knows a dyeing recipe (Knowledge).
static func dyer(defs, e) -> bool:
	var K = Lazy.l("res://sim/systems/knowledge.gd")
	for pid in defs.ids("processes"):
		if String(pid).begins_with("dye_") and K.can_make(defs, e, String(pid)):
			return true
	return false


static func _count(stacks: Array, folk: Array, item: String) -> int:
	var n := Inventory.count(stacks, item)
	for o in folk:
		n += Inventory.count(o.inventory, item)
	return n


## Priorities' `dyes` for a home: {u, pid, item} for the first dye plant (by item) the household has
## fewer than PLANT_KEEP of whose wild gathering is in season, when a dye vat stands at home and one
## of them (not the player) knows a dyeing recipe; else {}.
static func want(world, defs, home: Rect2i, people: Array, stacks: Array) -> Dictionary:
	if home.size == Vector2i.ZERO or not defs.has("structures", VAT):
		return NONE
	var folk := people.filter(func(o): return o.id != world.pc and not o.ai.has("trader"))
	if folk.is_empty() or Places.station_in(world, defs, home, VAT) == null or not folk.any(func(o): return dyer(defs, o)):
		return NONE
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	for pl in plants(defs):
		var have := _count(stacks, folk, String(pl[0]))
		if have < PLANT_KEEP and Farming.in_season(world, defs, String(pl[1])):
			return {"u": clampf(1.0 - float(have) / float(PLANT_KEEP), 0.0, 1.0), "pid": String(pl[1]), "item": String(pl[0])}
	return NONE


## The AI's job for `e` (every tier): {pid} while the want holds.
static func job(world, defs, e, pri: Dictionary) -> Dictionary:
	if e.id == world.pc or e.in_break or not pri.has(KEY):
		return NONE
	return {"pid": String(pri[KEY].pid), "item": String(pri[KEY].item)}


## The bubble: gathered as any gathering is (AI._gather_by: to the nearest ground, a round, home
## with an armful).
static func act(world, defs, e, j: Dictionary) -> void:
	Lazy.l("res://sim/systems/ai.gd")._gather_by(world, defs, e, String(j.get("pid", "")))


## The hourly tier's arm: an hour's gathering at the nearest ground, home with it.
static func act_away(world, defs, e, j: Dictionary) -> void:
	var pid := String(j.get("pid", ""))
	if pid == "":
		return
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	var tag := String(defs.get_def("processes", pid).get("requires", NONE).get("terrain_tag", ""))
	var spot: Vector2i = AI._nearest_tag_spot(world, defs, e.pos, tag, pid, e) if tag != "" and e.pos != null else Vector2i(-1, -1)
	if spot.x >= 0:
		Tiers._work_hour(world, defs, e, pid, spot)
	var home: Rect2i = Places.home_area(world, e)
	if home.size != Vector2i.ZERO:
		Tiers._deposit(world, defs, e, home)


## The day step and tier 3 (Chronicle's member work): up to DAY_HOURS of the gathering, by the land's
## numbers (Chronicle._work), into the stores. Hours used.
static func member_day(world, defs, e, home: Rect2i, hours: float, into: Array, slots: int, supply: Dictionary, taken: Dictionary) -> float:
	if e.id == world.pc or hours <= 0.0:
		return 0.0
	var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
	var j := job(world, defs, e, pri)
	if j.is_empty():
		return 0.0
	var short: int = PLANT_KEEP - _count(Places.stock(world, defs, home), [e], String(j.item))
	if short <= 0:
		return 0.0
	return Lazy.l("res://sim/systems/chronicle.gd")._work(world, defs, e, String(j.pid), minf(hours, DAY_HOURS), into, slots, supply, taken, home, short)


# --- once a day ---------------------------------------------------------------------------------

## Once a day (live and the day step): each household (never the player's: their hangings are theirs
## to hang) with a hanging in a store at home and a dwelling of home with a bare wall hangs it there,
## through `hang`, by one of them. Whole villages only (a band's camp hangs nothing).
static func day(world, defs) -> int:
	if not defs.has("items", HANGING):
		return 0
	var n := 0
	var pc_home := Places.home_id(world, world.pc_entity()) if world.pc_entity() != null else ""
	for p in world.map.places:
		var hid := String(p.id)
		if hid == pc_home or Places.is_group_home(hid):
			continue
		var home: Rect2i = Places.area(world, hid)
		if home.size == Vector2i.ZERO or Places.count_at(world, defs, home, HANGING) < 1:
			continue
		var by = null
		for o in Places.members(world, hid):
			if o.id != world.pc and o.alive and not o.ai.has("trader") and not o.in_break:
				by = o
				break
		if by == null:
			continue
		for s in Places.in_area(world, home):
			if not Places.dwelling(defs, s) or hung(s) >= HANG_MOST:
				continue
			var st = Places.store_with(world, defs, home, HANGING)
			if st == null or hang(world, defs, by, s, st.storage) != "":
				break
			n += 1
	return n


# --- the weavers ---------------------------------------------------------------------------------

## The weavers' dyeing, once a world (at founding and on an older world's first load, stamp STAMP on
## the homestead entity): each village other than the player's whose people know the loom's plan has
## its best crafter learn the dye vat's plan and every dyeing and hanging recipe, the rest of its
## crafters at crafting 2 or more the dyeing ones (Knowledge, "history"), and SEED_KIT of each dye
## plant's seed in its store (the ledger). The villages given it: [place id, ...].
static func populate(world, defs, _founding := false) -> Array:
	var hs = world.entities.get(world.homestead)
	var out := []
	if hs == null or hs.ai.has(STAMP) or not defs.has("structures", VAT):
		return out
	hs.ai[STAMP] = 1
	var K = Lazy.l("res://sim/systems/knowledge.gd")
	var pc_home := Places.home_id(world, world.pc_entity()) if world.pc_entity() != null else ""
	var recipes := []
	for pid in defs.ids("processes"):
		var ps := String(pid)
		var outs: Array = defs.get_def("processes", ps).get("outputs", NO_LIST)
		var makes := String(outs[0].item) if not outs.is_empty() else ""
		if (ps.begins_with("dye_") or makes == HANGING or (ps.begins_with("sew_") and is_dyed(defs, makes))) and not K.is_default(defs, K.process_key(ps)):
			recipes.append(ps)
	for p in world.map.places:
		var hid := String(p.id)
		if hid == pc_home or Places.is_group_home(hid):
			continue
		var folk: Array = Places.members(world, hid).filter(func(o): return o.id != world.pc and o.alive and not o.ai.has("trader") and not o.ai.has("undead"))
		if folk.is_empty() or not folk.any(func(o): return K.knows(world, defs, o, K.structure_key("loom"))):
			continue
		var best = null
		for o in folk:
			if best == null or float(o.skills.get("crafting", 0.0)) > float(best.skills.get("crafting", 0.0)):
				best = o
		K.learn(world, defs, best, K.structure_key(VAT), "history")
		for o in folk:
			if o == best or float(o.skills.get("crafting", 0.0)) >= 2.0:
				for ps in recipes:
					if o == best or String(ps).begins_with("dye_"):
						K.learn(world, defs, o, K.process_key(String(ps)), "history")
		var st = Places.store(world, defs, best, Places.area(world, hid))
		if st != null:
			for pl in plants(defs):
				var seed := String(pl[0]) + "_seed"   # (the data's names: woad_seed, madder_seed, weld_seed)
				if defs.has("items", seed):
					Inventory.add(st.storage, seed, SEED_KIT)
					world.ledger_change(seed, SEED_KIT)
		out.append(hid)
	return out
