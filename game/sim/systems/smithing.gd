extends RefCounted
## Smithing and tools (Slice 6, piece S; design 4.5: smithing is taught-gated). The content
## is data: rock and ore terrain (quarried and mined from), stone, ore, charcoal, iron, the
## axe, the knife and the iron spear (data/items/metal.json), the forge (a station that
## burns, data/structures/forge.json) and the processes (data/processes/smithing.json;
## the forge work asks `requires.taught`). This file is what the AI, the settlement tier
## and the day step share: whether a settlement's smith should make its axe, and the day
## step's smithing. The axe's point is `fell_timber` (poles and firewood in one go), which
## needs it. Tools wear (1.2: Tools.wear), so a settlement wants another when one breaks; short of food
## (Smithing.food_short: under SHORT_DAYS a head), its own forging waits but for a tool its work needs.

const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")
const Quality := preload("res://sim/systems/quality.gd")
const NONE := {}
const Arms := preload("res://sim/systems/arms.gd")   # 0.42: the household's iron gear (arms_job)
const Tools := preload("res://sim/systems/tools.gd")   # 0.54.2: tools in tiers; the household's (Tools.job)
const Lazy := preload("res://sim/core/lazy.gd")   # 0.60
const HCraft := preload("res://sim/systems/home_crafts.gd")   # 1.2: the smith's smelting waits while food is short

const SKILL := "smithing"
const STATION := "forge"
const AXE := "axe"
const FELL := "fell_timber"
const FUEL_DAYS_SHORT := 3.0   # the day step fells timber (with an axe) while the store holds less than this


## The forge standing in an area (a structure declaring the "forge" station), or null.
static func forge_at(world, defs, home: Rect2i):
	return Places.station_in(world, defs, home, STATION)   # 0.45/0.46 (speed): the home's structures, kept


## The craft that makes a tool, or "". Fixed by the data, so worked out once per tool: the
## day step asks for every member of a settlement with a forge, every day.
static var _tool_process := {}


static func tool_process(defs, tool: String) -> String:
	if not _tool_process.has(tool):
		var found := ""
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if d.kind == "craft" and d.outputs.any(func(o): return o.item == tool):
				found = pid
				break
		_tool_process[tool] = found
	return _tool_process[tool]


## Whether a settlement member should make the tool: there's a forge at home, they know the
## craft's skill (taught, for a gated one), nobody living there carries one and the store
## holds none, and every input is in their pack or the store or comes from the land (poles
## do; iron doesn't: it is in the store, or smelted by hand). One per settlement.
## `household` (0.46, the day step): the settlement's members today, in id order, instead of
## a scan of everyone for those of the same home (the same people, while the members' day runs).
## 0.54.2: the household's tools in general (Tools.job): whether `e`'s next tool job for the
## household makes `tool` (the axe: forged where there's a forge and iron, else a stone one).
static func wants_tool(world, defs, e, home: Rect2i, store, tool: String, household = null) -> bool:
	var pid := Tools.job(world, defs, e, home, store, "need", _members(world, e, household))
	return pid != "" and pid == tool_process(defs, tool)


static func _members(world, e, household):
	if household == null:
		return null
	var hid := Places.home_id(world, e)
	return household.filter(func(o): return o.kind == "person" and o.alive and Places.home_id(world, o) == hid and not o.ai.has("undead") and not o.ai.has("trader"))


## Everyone, or the household the day step hands in (filtered the same way by the callers).
static func _household(world, _home_id: String, household) -> Array:
	if household != null:
		return household
	var out := []
	for id in world.entity_ids():
		out.append(world.entities[id])
	return out


## 0.42 (piece A, systems/arms.gd): with the settlement's axe made, a smith with iron at home
## forges what the household lacks, one piece at a time: an iron weapon for a close fighter
## whose best blow is under a d10 (an axe for one who goes in hard, the Aggressive; else an
## iron spear, which a shield goes with), then an iron cap for each bare head. Never at the
## player's home (that iron is the player's to spend). The piece lands in the smith's pack:
## worn or wielded if it's the smith's own want, else spare, and spare gear goes back to the
## store (Arms.spare) where the one who wants it takes it (Arms.want). "" = nothing to forge.
static func arms_job(world, defs, e, home: Rect2i, store, household = null) -> String:
	if store == null or not Work.knows_skill(defs, e, SKILL) or forge_at(world, defs, home) == null:
		return ""
	var home_id := Places.home_id(world, e)
	if home_id == "" or (world.pc_entity() != null and Places.home_id(world, world.pc_entity()) == home_id):
		return ""
	if Places.count_at(world, defs, home, "iron") + Inventory.count(e.inventory, "iron") <= 0:   # 0.58: every store at home (the forge keeps the iron)
		return ""
	var stock: Array = Places.stock_from(world, defs, home, store)   # 0.58: what's to hand: every store at home, and the smith's spare
	var have: Array = stock.duplicate()
	for sp in Arms.spare(defs, e):
		have.append({"item": String(sp[0]), "qty": int(sp[1]), "spoil": 0.0})
	var people := []
	for o in _household(world, home_id, household):
		if o.kind == "person" and o.alive and o.id != world.pc and not o.ai.has("undead") and Places.home_id(world, o) == home_id:
			people.append(o)
	# 0.46 (speed: 1.2 ms a smith on a gear day, in a crowded skip): whether each piece can be
	# made at all is the same for everyone, so it is asked first, once a piece; and what is to
	# hand (a heavy weapon) once. Every test is a reading, so asking them in another order
	# picks the same first person and piece.
	var makes := {}
	var kept := kept_for_plans(world, defs, home)
	for item in FORGED_ARMS + ["iron_cap"]:
		var pid := tool_process(defs, item) if defs.has("items", item) else ""
		if pid != "" and float(e.skills.get(SKILL, 0.0)) < float(defs.get_def("processes", pid).get("requires", {}).get("skill_level", 0.0)):
			pid = ""   # 0.58: a greatsword wants smithing 5
		if pid != "" and not Lazy.l("res://sim/systems/knowledge.gd").can_make(defs, e, pid):
			pid = ""   # 0.68: nor one they don't know how to make
		makes[item] = pid if pid != "" and _inputs_to_hand(defs, e, stock, pid, kept) else ""
		if pid != "" and makes[item] == "":
			var part := _part_to_make(defs, e, stock, pid)   # 0.58: a pike's haft, made by hand first
			if part != "":
				makes[item] = part
	if FORGED_ARMS.all(func(it): return makes[it] == "") and makes.iron_cap == "":
		return ""
	var heavy = null
	for want in ["weapon", "cap"]:
		if want == "weapon" and FORGED_ARMS.all(func(it): return makes[it] == ""):
			continue
		if want == "cap" and (makes.iron_cap == "" or Inventory.count(have, "iron_cap") > 0):
			continue
		for o in people:
			var item := ""
			if want == "weapon":
				# 0.58 (playtest: "aggressive to two-handers, defensive to one-hander plus shield"): the
				# piece their grip values most among what can be forged (0.42: an axe for the
				# Aggressive, else an iron spear; now a greatsword or a pike too, a maul for Subdue)
				item = _by_grip(defs, o, makes)
				if item == "":
					continue
				if heavy == null:
					heavy = _has_heavy(defs, have)
				if heavy:
					continue   # one is to hand already: theirs to take
				if Arms.ranged_minded(o) or Arms.avg(String(Needs.carried_weapon(defs, o, "melee").get("weapon", {}).get("damage", "d4"))) >= Arms.avg("d10"):
					continue
			elif not Needs.worn(defs, o).has("head"):
				item = "iron_cap"
			if item == "":
				continue
			return makes[item]
	return ""


## 0.42 (speed: weighing the household's gear every day for every smith and member made a
## crowded century's skip a quarter slower): in the day step, gear is seen to once a week a
## person, on a day of their own (from their id: the same after a reload).
static func gear_day(world, e) -> bool:
	return (world.time / 86400 + int(e.id)) % 7 == 0


## A d10 melee weapon (0.58: or one that hits as hard: a pike, a greatsword) among `stacks`.
static func _has_heavy(defs, stacks: Array) -> bool:
	for s in stacks:
		var w: Dictionary = defs.get_def("items", s.item).get("weapon", {})
		if String(w.get("kind", "")) == "melee" and Arms.avg(String(w.get("damage", "d4"))) >= Arms.avg("d10") and int(s.qty) > 0:
			return true
	return false


## 0.58: the iron weapons a smith forges for the household, in the order a tie goes.
const FORGED_ARMS := ["axe", "iron_spear", "greatsword", "pike", "maul", "steel_axe"]   # (1.2: the steel axe, a master smith's)


## The forged weapon `o`'s grip values most (with the shield they'd have) of those `makes` can
## make now ("" none).
static func _by_grip(defs, o, makes: Dictionary) -> String:
	var g: Dictionary = Arms.grip_of(defs, o)
	var block: int = Arms.assumed_block(defs, o)
	var best := ""
	var best_v := -INF
	for item in FORGED_ARMS:
		if String(makes.get(item, "")) == "" or not defs.has("items", item):
			continue
		var v: float = Arms.value(defs.get_def("items", item).weapon, 0, g, block)
		if v > best_v + 1e-9:
			best = item
			best_v = v
	return best


## 0.58: a forge piece whose only missing input is something made by hand (a pike haft): that
## craft, when the smith could make it now (Arms.can_make), else "".
static func _part_to_make(defs, e, stock: Array, pid: String) -> String:   # (0.58 store058: every store at home)
	var part := ""
	for i in defs.get_def("processes", pid).inputs:
		if Inventory.count(e.inventory, i.item) + Inventory.count(stock, i.item) >= int(i.qty) or gather_for(defs, i.item) != "":
			continue
		if part != "" or String(i.item) == "iron":
			return ""
		part = String(i.item)
	return Arms.can_make(defs, e, part, stock) if part != "" else ""


## Every input in the pack or the store, or from the land with no tool (as wants_tool).
## 0.58: `stock`, the stacks of every store at home (Places.stock_from), not the bed's alone:
## the forge keeps the iron and the charcoal now.
## 1.5 (smelter_iron): `kept`, what is left alone for the household's buildings (kept_for_plans).
static func _inputs_to_hand(defs, e, stock: Array, pid: String, kept := NONE) -> bool:
	for i in defs.get_def("processes", pid).inputs:
		if Inventory.count(e.inventory, i.item) + Inventory.count(stock, i.item) < int(i.qty) + int(kept.get(String(i.item), 0)) and gather_for(defs, i.item) == "":
			return false
	return true


## 1.5 (smelter_iron; a smith made an axe of every bit of iron as it came, and the smelter waiting for its
## last two stood unbuilt for weeks, with nothing else begun): {item: how many} the plans at home still
## want of metal, for the smith to leave. Not when the household is short of food (what it can sell comes
## first), and never asked for a tool the work can't be done without (Tools.job).
static func kept_for_plans(world, defs, home: Rect2i) -> Dictionary:
	var out := {}
	var B = Lazy.l("res://sim/systems/building.gd")
	for p in world.plans:
		if not B.of_home(world, p, home):
			continue
		var miss: Dictionary = B.missing(defs, p)
		for item in miss:
			if "metal" in defs.get_def("items", String(item)).get("tags", []):
				out[String(item)] = int(out.get(String(item), 0)) + int(miss[item])
	var pl: Dictionary = world.map.place_at(home.get_center())
	var HC = Lazy.l("res://sim/systems/home_crafts.gd")
	var hides: int = HC.hides_due(world, defs, home, String(pl.get("id", "")))   # 1.6 (oxcart_hides): and a cart's hides are no gloves to sell
	if hides > 0:
		out[HC.HIDE] = hides
	if out.is_empty():
		return NONE
	return NONE if food_short(world, defs, String(pl.get("id", "")), {}) else out


## What the smith should forge now: the settlement's axe, else the household's iron gear
## (arms_job), else "".
## 0.54.2: the household's tools first (Tools.job "need": the axe, a pickaxe, a hoe, a sickle it
## hasn't got; "upgrade": an iron axe or pickaxe for a stone one), then iron gear, then iron
## hoes and sickles for stone ones ("better").
static func job(world, defs, e, home: Rect2i, store) -> String:
	var tj := Tools.job(world, defs, e, home, store, "need")
	if tj != "":
		return tj
	tj = Tools.job(world, defs, e, home, store, "upgrade")
	if tj != "":
		return tj
	var aj := arms_job(world, defs, e, home, store)
	if aj != "":
		return aj
	return Tools.job(world, defs, e, home, store, "better")


## The gathering process that yields an item with no tool, or "" (as AI.gather_for, which
## this file can't preload: ai.gd preloads this one).
static func gather_for(defs, item: String) -> String:
	if _gather_for_defs != defs:   # 0.46 (speed): fixed by the data, so asked of it once an item
		_gather_for = {}
		_gather_for_defs = defs
	var got = _gather_for.get(item)
	if got != null:
		return got
	var found := ""
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.kind == "gather" and not Tools.needs_tool(defs, d) and d.outputs.any(func(o): return o.item == item):
			found = pid
			break
	_gather_for[item] = found
	return found

static var _gather_for_defs = null
static var _gather_for := {}


## Lights a forge for a session's work with one fuel item from the pack, else the store
## (as the day step feeds a hearth). False if there's nothing to burn.
## 0.58: the pack, then the forge's own store (its charcoal), then `store`, then every other
## store at home (the woodpile in the storehouse).
## 0.96: `last`, fuels tried only when nothing else will light it (a smelt's charcoal: a log first).
static func light(world, defs, e, forge: Dictionary, store, last: Array = []) -> bool:
	var home: Rect2i = Places.home_area(world, e)
	var lists := [e.inventory]
	if forge.has("storage"):
		lists.append(forge.storage)
	for s in (Places.take_order(world, defs, home, store) if home.size != Vector2i.ZERO else ([store] if store != null else [])):
		if s != forge:
			lists.append(s.storage)
	var ids: Array = defs.ids("items")
	if not last.is_empty():
		ids = ids.filter(func(i): return not String(i) in last) + ids.filter(func(i): return String(i) in last)
	for id in ids:
		var per: float = defs.get_def("items", id).get("properties", {}).get("fuel", 0.0)
		if per <= 0.0:
			continue
		for stacks in lists:
			if Inventory.take(stacks, id, 1).qty > 0:
				world.ledger_change(id, -1)
				forge.fuel = forge.get("fuel", 0.0) + per
				world.rewarm(defs, [forge])  # a lit fire warms: the warmth index changes (0.79: only about it, World.rewarm)
				return true
	return false


# --- the day step ----------------------------------------------------------------------

## A member's smithing for the day (Chronicle._member_day calls this once, after the
## fields): with a forge at home, the smith makes the settlement's axe from the store's
## iron (poles from the store, else the land; a fuel item from the store lights the forge);
## then, carrying an axe, fells timber into the store while its fuel is short, capped by
## the land's daily supply like any gathering. Returns the hours used.
static func member_day(world, defs, e, home: Rect2i, store, hours: float, supply: Dictionary, taken: Dictionary, ctx: Dictionary) -> float:
	var for_food := float(ctx.get("for_food", 0.0))   # 1.6: hours hunger keeps back (Chronicle), open to the tool that feeds them
	if store == null or hours + for_food <= 0.0:
		return 0.0
	var used := 0.0
	var household = ctx.get("members")
	# 0.85 (speed: 2.5 ms a member-day in a crowded century): the household's tool wants worked out
	# once for this member's asks (as a think's), not once an ask: nothing changes between them
	# (arms_job only reads), and Tools.job's own early answers ("" for the player, no store, no
	# village home) come before it reads them.
	var mem = _members(world, e, household)
	var hid := Places.home_id(world, e)
	var known = null
	if e.id != world.pc and hid != "" and not Places.is_group_home(hid):
		known = Tools.wants(world, defs, hid, mem if mem != null else Lazy.l("res://sim/systems/priorities.gd").members(world, hid))
	# 1.2 (sell_to_eat; found by the industry census: a smiths' village of three smelted and forged
	# spears every day on 2-4 days of food a head, until its people left it for food): short of food,
	# the household's own smithing waits for a fed day. Only a tool its work can't be done without is
	# made, and the fuel felled; the hours go to food, where making to sell is weighed against the land.
	if e.id != world.pc and food_short(world, defs, hid, ctx):
		if HCraft.smiths(defs, Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)):
			ctx["hcraft_idle"] = true   # (the smelting too: the home crafts' turn later in the day passes)
		var npid := Tools.job(world, defs, e, home, store, "needed", mem, known)
		# 1.6 (hungry_fishers): and one that brings the food in quicker, a net or a rod, on the once-a-week
		# gear day: a hungry household by the water never made one, so it went on fishing by hand
		if npid == "" and gear_day(world, e):
			npid = Tools.job(world, defs, e, home, store, "food", mem, known)
		if npid != "":
			used += _forge_day(world, defs, e, home, store, npid, hours + for_food, supply, taken)
			Tools.put_by(world, defs, e, String(defs.get_def("processes", npid).outputs[0].item))
		return used + _fell_day(world, defs, e, home, store, hours - used, supply, taken, ctx)
	if hours <= 0.0:
		return used
	# (the speed-ups, a hoe or a sickle, wait for a gear day below: a once-a-week errand, as the
	# bubble weighs them below the day's food, not ahead of every member's day)
	# 0.96: the household's ore smelted first (and the charcoal burned for it), the smith's own
	# home craft (systems/home_crafts.gd), so the iron is there for the tools below; the home crafts'
	# turn later in the day then passes (`hcraft_idle`)
	if e.id != world.pc and not ctx.get("hcraft_idle", false):
		var HC = Lazy.l("res://sim/systems/home_crafts.gd")
		var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
		if HC.smiths(defs, pri):
			var hu: float = HC.member_day(world, defs, e, home, hours - used)
			if hu > 0.0:
				ctx["hcraft_idle"] = true
				used += hu
	var tpid := Tools.job(world, defs, e, home, store, "needed", mem, known)
	if tpid == "":
		tpid = Tools.job(world, defs, e, home, store, "upgrade", mem, known)   # an iron axe or pickaxe for a stone one
	if tpid != "" and hours - used > 0.0:   # 0.54.2: a tool the household's work wants (the axe at the forge, a stone pickaxe by hand...)
		var tu := _forge_day(world, defs, e, home, store, tpid, hours - used, supply, taken)   # (0.96: what the smelting left)
		used += tu
		Tools.put_by(world, defs, e, String(defs.get_def("processes", tpid).outputs[0].item))
	# 0.91: a quick tool (a snare by hand) no longer takes the whole gear day: the gear has what is left of it
	if gear_day(world, e) and hours - used > 0.0:
		var apid := arms_job(world, defs, e, home, store, household)   # 0.42: the household's iron gear, a piece at a time
		if apid != "":
			used += _forge_day(world, defs, e, home, store, apid, hours - used, supply, taken)
			for sp in Arms.spare(defs, e):   # what isn't the smith's own goes to the store (0.58: the one it belongs in: the armoury)
				var into = Places.store_for(world, defs, e, home, String(sp[0]))
				Inventory.move(e.inventory, (into if into != null else store).storage, String(sp[0]), int(sp[1]))
		elif tpid == "":
			var bpid := Tools.job(world, defs, e, home, store, "quicker", mem, known)   # 0.54.2: a hoe, a sickle
			if bpid == "":
				bpid = Tools.job(world, defs, e, home, store, "better", mem, known)   # iron for stone
			if bpid != "":
				used += _forge_day(world, defs, e, home, store, bpid, hours - used, supply, taken)
				Tools.put_by(world, defs, e, String(defs.get_def("processes", bpid).outputs[0].item))
	return used + _fell_day(world, defs, e, home, store, hours - used, supply, taken, ctx)


## 1.2: a gathering that yields `item` with a tool `e` carries or fetches from the stores (Tools.fetch),
## in the day's supply and in season, or "".
static func _gather_with_tool(world, defs, e, item: String, supply: Dictionary) -> String:
	for gpid in Lazy.l("res://sim/systems/selling.gd")._gatherers(defs, item):
		var gd: Dictionary = defs.get_def("processes", gpid)
		if not supply.has(gpid) or not _in_season(world, defs, gpid):
			continue
		if Tools.refusal(defs, e, gd) != "":
			Tools.fetch(world, defs, e, gd)
		if Tools.refusal(defs, e, gd) == "":
			return gpid
	return ""


## Carrying an axe, timber felled into the store while its fuel is short. The hours used.
static func _fell_day(world, defs, e, home: Rect2i, store, hours: float, supply: Dictionary, taken: Dictionary, ctx: Dictionary) -> float:
	var fd: Dictionary = defs.get_def("processes", FELL)
	if hours <= 0.0 or float(ctx.get("fuel_days", 1e9)) >= FUEL_DAYS_SHORT or not supply.has(FELL) or not _in_season(world, defs, FELL):
		return 0.0
	if Tools.refusal(defs, e, fd) != "":
		Tools.fetch(world, defs, e, fd)   # 0.54.2: the household's axe, from the store
	if Tools.refusal(defs, e, fd) != "":
		return 0.0
	return _rounds(world, defs, e, FELL, hours, store.storage, int(ctx.get("slots", 0)), supply, taken, true, home)


## 1.2 (sell_to_eat): whether the household at `hid` holds under SHORT_DAYS of food a head (Rounds'
## "short"), read once for the household's day (kept on its `ctx`).
const SHORT_DAYS := 6.0

static func food_short(world, defs, hid: String, ctx: Dictionary) -> bool:
	if hid == "" or Places.is_group_home(hid):
		return false
	if ctx.has("food_short"):
		return bool(ctx.food_short)
	var per: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
	var v: bool = float(Places.food_days(world, defs, hid, per).days) < SHORT_DAYS
	ctx["food_short"] = v
	return v


## 0.54.2: also a tool by hand (no station: no forge lit).
static func _forge_day(world, defs, e, home: Rect2i, store, pid: String, hours: float, supply: Dictionary, taken: Dictionary, tools_ok := false) -> float:
	var d: Dictionary = defs.get_def("processes", pid)
	var at_forge := String(d.get("requires", {}).get("station", "")) == STATION
	var used := 0.0
	var ready := true
	for i in d.inputs:
		var short: int = int(i.qty) - Inventory.count(e.inventory, i.item)
		if short > 0:
			var got := Places.take_at(world, defs, home, i.item, short, store)  # the store first (0.58: then every store at home: the forge's iron)
			if got.qty > 0:
				Inventory.give(e.inventory, i.item, got)
				short -= got.qty
		if short > 0 and used < hours:  # then the land, as a hut's materials are gathered
			var gpid := gather_for(defs, i.item)
			if gpid == "" and tools_ok:
				gpid = _gather_with_tool(world, defs, e, String(i.item), supply)   # 1.2 (sell_to_eat): ore dug with the household's pickaxe
			if gpid != "" and supply.has(gpid) and _in_season(world, defs, gpid):
				var sub := supply.duplicate()
				sub[gpid] = mini(supply.get(gpid, 1 << 30), taken.get(gpid, 0) + short)
				used += _rounds(world, defs, e, gpid, hours - used, e.inventory, 1 << 30, sub, taken, false)
		if Inventory.count(e.inventory, i.item) < int(i.qty):
			ready = false
	var labour: float = d.labour_minutes / 60.0 / maxf(Needs.work_capacity(defs, e), 0.05)
	if not ready or used + labour > hours:
		return used
	var forge = forge_at(world, defs, home) if at_forge else null
	if at_forge and (forge == null or (not Fire.lit(forge) and not light(world, defs, e, forge, store))):
		return used  # nothing to burn today
	var over_q: int = Quality.over_grade(defs, d, e.inventory)   # 1.3.2: a thing made over comes out no plainer
	var saved := Quality.spend_inputs(world, defs, e, d, e.inventory)  # 0.30: as Work._complete
	var made := {}
	var grades := {}
	var mix := {}
	for o in d.outputs:
		var n := Work._yield(world, defs, e, d, int(o.qty))
		var q := Quality.add_made(world, defs, e, d, e.inventory, o.item, n, mix, over_q)
		if q > 0:
			grades[o.item] = q
		world.ledger_change(o.item, n)
		made[o.item] = n
	Work.grow_skill(defs, e, d.get("skill", ""), labour)
	Lazy.l("res://sim/systems/longing.gd").made(world, defs, e, pid, labour)   # 1.6
	world.record("made", [e.id], Work.made_data(pid, made, grades, saved, mix))
	if forge != null:
		Fire.burn_working(world, defs, forge, labour)   # 0.91.1: the round at full burn (the day's burn was banked)
	return used + labour


## Whole rounds of a gathering process (yield by skill, skill growing), capped by the
## land's daily supply, into `into` (a store's stacks or a pack): what Chronicle._work does,
## which this file can't preload (chronicle.gd preloads this one). Returns the hours used.
## 0.58: `home` given, what's made goes into the store at home it belongs in (Places.put_at),
## `into` only when none has room.
static func _rounds(world, defs, e, pid: String, hours: float, into: Array, slots: int, supply: Dictionary, taken: Dictionary, record: bool, home := Rect2i()) -> float:
	var d: Dictionary = defs.get_def("processes", pid)
	Tools.fetch(world, defs, e, d)   # 0.54.2: the household's tool for it, from the store
	Tools.take_up(defs, e, d)
	var per_round: float = d.labour_minutes * Work.aided(defs, e, d, "labour_mult") / 60.0 / maxf(Needs.work_capacity(defs, e), 0.05)   # 0.54.2: the tool's pace
	var rounds := int(floor(hours / per_round))
	var C = Lazy.l("res://sim/systems/chronicle.gd")   # 0.60: the land's supply in rounds, a want in items (Chronicle.rounds_allowed)
	rounds = C.rounds_allowed(world, defs, e, d, pid, rounds, supply, taken, 1.0)
	if rounds <= 0:
		return 0.0
	C.took_rounds(d, pid, rounds, taken)
	var made := {}
	for o in d.outputs:
		var n: int = Work._yield(world, defs, e, d, int(o.qty) * rounds)
		if home.size == Vector2i.ZERO or not Places.put_at(world, defs, e, home, String(o.item), n):
			if Inventory.count(into, o.item) == 0 and into.size() >= slots:
				continue  # no room: the day's work is wasted
			Inventory.add(into, o.item, n)
		world.ledger_change(o.item, n)
		taken[pid] = taken.get(pid, 0) + n
		made[o.item] = n
	Tools.wear_out(world, defs, e, d, rounds)   # 1.2 (tools_wear): the axe wears with the day's felling
	Work.grow_skill(defs, e, d.get("skill", ""), per_round * rounds)
	if record and not made.is_empty():
		world.record("made", [e.id], {"process": pid, "made": made})
	return per_round * rounds


static func _in_season(world, defs, pid: String) -> bool:
	var req: Dictionary = defs.get_def("processes", pid).get("requires", {})
	return not req.has("season") or Clock.season(world.time, defs.config.calendar) in req.season
