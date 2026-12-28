extends RefCounted
## Textiles (0.54; playtest: "Same with wool - let's add sheep I guess?" and "same with peasant
## clothes. Add cotton as a crop? Spinning wheel type building? Loom? Up to you.").
##
## The chain is data (data/processes/textiles.json, the sheep's product, the flax crop):
##   sheep, shorn in summer -> wool -(drop spindle)-> yarn -(loom)-> wool cloth -> wool cloak
##   flax, sown and pulled  -> flax -(drop spindle)-> linen thread -(loom)-> linen -> peasant clothes
## The spindle is whittled from a pole (crafting 1) and the loom is a plan-gated building, so
## nothing in the chain needs its own product. Sewing wants no tool and no building.
##
## **Villagers** (needs and intents; the same rules in every tier): a household wants clothes
## (`want`, Priorities' "clothes") when one of them (not the player: theirs to choose) wears less
## in a slot than a garment the chain makes, more than the stores hold to put on, or, with a loom
## at home, while it has fewer than SHELF of a garment put by. What they do toward it is `step`:
## for the garment, the process that makes it if its inputs (and its tool) are to hand and they
## can (the process's skill level, its station at home), else the same for whatever is short,
## down the chain to the fibre (wool or flax: shorn or harvested, never gathered) or to a
## gathered material (a pole for a spindle). In the bubble (`act`, AI goal "textiles") they
## fetch from the stores, go to the loom, and work; away (`act_away`, the hourly tier) and in the
## day step and tier 3 (`member_day`) a round at a time is done at once from the stores, and
## what is made goes back into them (Clothes.dress puts it on whoever it warms). Shearing is the
## sheep's "yield" (Livestock: in season, once a year), so villages with a flock shear in summer
## as they milk. Flax is sown on one field at most, only while the household is short of it
## (`sow_ok`, from Farming). A household that has spun more than it can weave, and knows the
## loom's plan, raises one (`loom_want`). Eastmere leans to it because it has what it takes: the
## flock, flax seed, a loom and weavers who know it; nothing names it.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const GOAL := "textiles"
const SCORE := 0.22          # AI: a want, below the larder's and the woodpile's when they press...
const SCORE_PER_U := 0.14    # ...above them in autumn with someone going cold for want of a cloak
const SHELF_U := 0.3         # a want only for the shelf counts for this share of the season's urgency
const SHELF := 1             # garments a household with a loom keeps put by (Unmake keeps SPARE_KEEP: never more)
const DAY_HOURS := 3.0       # the day step: hours one of a household spends at it a day
const DEPTH := 6
const LOOM_SPUN := 3         # spun (yarn or thread) waiting at home with no loom: one is wanted
const URGENCY := {"spring": 0.3, "summer": 0.5, "autumn": 1.0, "winter": 0.8}
const NONE := {}
const NO_LIST := []


# --- the chain, from the data -----------------------------------------------------------------

static var _defs_seen = null
static var _is_tex := {}       # item -> whether it is a textile (`is_textile`), for these definitions
static var _maker := {}        # item -> the craft that makes it ("" none)
static var _fibres := {}       # item -> true: a livestock product or a crop's yield (not seed)
static var _garments := []     # clothing items whose making reaches a fibre: [item, slot, warmth], warmest first


static func _learn(defs) -> void:
	if is_same(_defs_seen, defs):
		return
	_defs_seen = defs
	_is_tex = {}
	_maker = {}
	_fibres = {}
	_garments = []
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("kind", "")) != "craft" or d.has("animal_work") or d.has("plants") or d.has("crop_work") or d.get("inputs", NO_LIST).is_empty():
			continue
		for o in d.get("outputs", NO_LIST):
			if not _maker.has(String(o.item)):
				_maker[String(o.item)] = String(pid)
	for kind in defs.ids("animals"):
		var p: Dictionary = defs.get_def("animals", kind).get("livestock", NONE).get("product", NONE)
		if not p.is_empty():
			_fibres[String(p.item)] = true
	for cid in defs.ids("crops"):
		var cd: Dictionary = defs.get_def("crops", cid)
		for y in cd.get("yields", NO_LIST):
			if String(y.item) != String(cd.seed):
				_fibres[String(y.item)] = true
	for item in defs.ids("items"):
		var idf: Dictionary = defs.get_def("items", item)
		if not "clothing" in idf.get("tags", NO_LIST) or String(idf.get("slot", "")) == "":
			continue
		if bool(idf.get("fine", false)):
			continue   # 0.57: worn if they have it, but no household sets out to make it (the better clothes)
		if _reaches_fibre(defs, item, 0):
			_garments.append([item, String(idf.slot), _warmth(defs, item)])
	_garments.sort_custom(func(a, b): return a[2] > b[2] or (a[2] == b[2] and String(a[0]) < String(b[0])))


static func _reaches_fibre(defs, item: String, depth: int) -> bool:
	var pid: String = _maker.get(item, "")
	if pid == "" or depth > DEPTH:
		return false
	for inp in defs.get_def("processes", pid).inputs:
		if _fibres.has(String(inp.item)) or _reaches_fibre(defs, String(inp.item), depth + 1):
			return true
	return false


static func maker(defs, item: String) -> String:
	_learn(defs)
	return String(_maker.get(item, ""))


## The garments the chain makes ([item, slot, warmth], warmest first).
static func garments(defs) -> Array:
	_learn(defs)
	return _garments


static func is_fibre(defs, item: String) -> bool:
	_learn(defs)
	return _fibres.has(item)


## Whether an item belongs to the chain (a fibre, something made from one on the way to a
## garment, the spindle): what a textile worker puts away when done.
static func is_textile(defs, item: String) -> bool:
	_learn(defs)
	var known = _is_tex.get(item)   # 0.55: asked every think (AI._to_put_away): kept a definition set
	if known != null:
		return known
	var yes := false
	if _fibres.has(item) and "material" in defs.get_def("items", item).get("tags", NO_LIST):
		yes = true
	else:
		for g in _garments:
			if _on_path(defs, String(g[0]), item, 0):
				yes = true
				break
	_is_tex[item] = yes
	return yes


static func _on_path(defs, goal: String, item: String, depth: int) -> bool:
	if goal == item:
		return true
	var pid: String = _maker.get(goal, "")
	if pid == "" or depth > DEPTH:
		return false
	var d: Dictionary = defs.get_def("processes", pid)
	var tool := String(d.get("requires", NONE).get("tool", ""))
	if tool == item:
		return true
	for inp in d.inputs:
		if _on_path(defs, String(inp.item), item, depth + 1):
			return true
	return false


static func _warmth(defs, item: String) -> float:
	var p: Dictionary = defs.get_def("items", item).get("properties", NONE)
	return float(p.get("insulation", 0.0)) + float(p.get("weatherproofing", 0.0)) * 0.5


# --- the household's want ----------------------------------------------------------------------

## The living of a home Priorities counts, less the player.
static func _villagers(world, people: Array) -> Array:
	return people.filter(func(o): return o.id != world.pc)


## {u, items: [garment ids, most wanted first], short: {item: n}} or {} (Priorities' "clothes").
static func want(world, defs, home_id: String, people: Array) -> Dictionary:
	if home_id == "" or Places.is_group_home(home_id) or garments(defs).is_empty():
		return NONE
	var home: Rect2i = Places.area(world, home_id)
	var folk := _villagers(world, people)
	if folk.is_empty():
		return NONE
	var stock: Array = Places.stock(world, defs, home)
	var loom: bool = _station(world, defs, home) != null
	var short := {}
	var items := []
	var cold_short := false   # someone of them goes without (not only the shelf)
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	for g in garments(defs):
		var item := String(g[0])
		var slot := String(g[1])
		var warm: float = g[2]
		var cold := 0
		for o in folk:
			var on := String(Needs.worn(defs, o).get(slot, ""))
			if on == "" or _warmth(defs, on) < warm:
				cold += 1
		var put_by := 0   # in the stores, at least as warm in that slot: to be put on
		for st in stock:
			var sd: Dictionary = defs.get_def("items", st.item)
			if String(sd.get("slot", "")) == slot and _warmth(defs, String(st.item)) >= warm:
				put_by += int(st.qty)
		var n := maxi(0, cold - put_by)
		cold_short = cold_short or n > 0
		if loom:
			n = maxi(n, SHELF - Inventory.count(stock, item))
		if n > 0:
			short[item] = n
			items.append(item)
	if items.is_empty():
		return NONE
	# only a want they could work toward now (someone of them has a step)
	var any := false
	var base := _counts(stock)
	for o in folk:
		if not job_for(world, defs, o, items, base).is_empty():
			any = true
			break
	if not any:
		return NONE
	var u: float = float(URGENCY.get(Clock.season(world.time, defs.config.calendar), 0.5)) * (1.0 if cold_short else SHELF_U)
	return {"u": u, "items": items, "short": short}


# --- what one of them would do -----------------------------------------------------------------

## The household's things as counts: every store at home and `e`'s pack.
static func _have(world, defs, e, home: Rect2i, base = null) -> Dictionary:
	var have: Dictionary = base.duplicate() if base != null else _counts(Places.stock(world, defs, home))
	for st in e.inventory:
		have[st.item] = int(have.get(st.item, 0)) + int(st.qty)
	return have


static func _counts(stacks: Array) -> Dictionary:
	var out := {}
	for st in stacks:
		out[st.item] = int(out.get(st.item, 0)) + int(st.qty)
	return out


static func _station(world, defs, home: Rect2i):
	return Places.station_in(world, defs, home, "loom")


## Whether `e` can do `pid` at home: its skill level, and its station there (a loom).
static func can_do(world, defs, e, pid: String, home: Rect2i) -> bool:
	var d: Dictionary = defs.get_def("processes", pid)
	var req: Dictionary = d.get("requires", NONE)
	if not Lazy.l("res://sim/systems/knowledge.gd").can_make(defs, e, pid):   # 0.68: a recipe they know
		return false
	if req.has("skill_level") and float(e.skills.get(String(d.get("skill", "")), 0.0)) < float(req.skill_level):
		return false
	if req.has("station"):
		var st = Places.station_in(world, defs, home, String(req.station))
		if st == null or (st.has("char") and not st.char.has("idle")):   # 1.3 (charcoal_unattended): a smelter charring smelts nothing
			return false
	if req.has("season") and not Clock.season(world.time, defs.config.calendar) in req.season:
		return false
	return true


## The next process `e` would do toward `item`: the one that makes it, or (what it needs being
## short) the same for that, down the chain. A gathering for a gathered material; "" if blocked.
static func step(world, defs, e, item: String, have: Dictionary, home: Rect2i, depth := 0) -> String:
	if depth > DEPTH:
		return ""
	var pid := maker(defs, item)
	if pid == "":
		if is_fibre(defs, item):
			return ""   # (shorn or harvested: not something to go and get)
		return Lazy.l("res://sim/systems/ai.gd").gather_for(defs, item)
	if not Lazy.l("res://sim/systems/knowledge.gd").can_make(defs, e, pid):
		return ""   # 0.68: nothing gathered toward a thing they don't know how to make
	var d: Dictionary = defs.get_def("processes", pid)
	for inp in d.inputs:   # (what it's made of first: no spindle is whittled with no wool or flax to spin)
		if int(have.get(String(inp.item), 0)) < int(inp.qty):
			return step(world, defs, e, String(inp.item), have, home, depth + 1)
	var tool := String(d.get("requires", NONE).get("tool", ""))
	if tool != "" and int(have.get(tool, 0)) <= 0:
		return step(world, defs, e, tool, have, home, depth + 1)
	return pid if can_do(world, defs, e, pid, home) else ""


## {pid, item, gather: bool} for the first garment of `items` `e` has a step toward, or {}.
static func job_for(world, defs, e, items: Array, base = null) -> Dictionary:
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return NONE
	var have := _have(world, defs, e, home, base)
	for item in items:
		var pid := step(world, defs, e, String(item), have, home)
		if pid != "":
			return {"pid": pid, "item": String(item), "gather": String(defs.get_def("processes", pid).kind) == "gather"}
	return NONE


## The AI's job for `e` (both tiers), from the household's want: {} when there's none.
static func job(world, defs, e, pri: Dictionary) -> Dictionary:
	if e.id == world.pc or e.in_break or not pri.has("clothes"):
		return NONE
	return job_for(world, defs, e, pri.clothes.get("items", NO_LIST))


static func score(pri: Dictionary) -> float:
	return SCORE + SCORE_PER_U * float(pri.get("clothes", NONE).get("u", 0.0))


# --- doing it ------------------------------------------------------------------------------------

## The bubble: one step a think. Gather what's gathered; else what the process wants from the
## stores into the pack (its tool too); then to its station; then the work. What is finished
## and isn't theirs to wear goes into a store at home first.
static func act(world, defs, e, j: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	var home: Rect2i = Places.home_area(world, e)
	var pid := String(j.get("pid", ""))
	if pid == "":
		return
	if _put_by(world, defs, e, home, String(j.get("item", "")), true):
		return
	var d: Dictionary = defs.get_def("processes", pid)
	if bool(j.get("gather", false)):
		if Work.check(world, defs, e, pid).why == "":
			AI._do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
			return
		var tag := String(d.get("requires", NONE).get("terrain_tag", ""))
		var spot: Vector2i = AI._nearest_tag_spot(world, defs, e.pos, tag, pid, e) if tag != "" else Vector2i(-1, -1)
		if spot.x >= 0:
			AI._walk(world, defs, e, spot)
		else:
			AI._bench(world, e, GOAL)
		return
	var wants := []   # [item, qty] the pack lacks
	var tool := String(d.get("requires", NONE).get("tool", ""))
	if tool != "" and Inventory.count(e.inventory, tool) == 0:
		wants.append([tool, 1])
	for inp in d.inputs:
		var short: int = int(inp.qty) - Inventory.count(e.inventory, String(inp.item))
		if short > 0:
			wants.append([String(inp.item), short])
	for w in wants:
		for s in Places.stores(world, defs, home):
			if Inventory.count(s.storage, String(w[0])) > 0:
				if Places.touches(defs, s, e.pos):
					AI._fetch(world, defs, e, s, String(w[0]), int(w[1]))
				else:
					AI._walk(world, defs, e, AI._beside(world, defs, s, e.pos))
				return
		AI._bench(world, e, GOAL)   # (it was there when the job was chosen: someone took it)
		return
	var station := String(d.get("requires", NONE).get("station", ""))
	if station != "":
		var at = Places.station_in(world, defs, home, station)
		if at == null:
			AI._bench(world, e, GOAL)
			return
		if not Places.touches(defs, at, e.pos):
			AI._walk(world, defs, e, AI._beside(world, defs, at, e.pos))
			return
	if Work.check(world, defs, e, pid).why == "":
		if AI.to_workshop(world, defs, e, pid):
			return   # 0.57: spinning and sewing at the workshop, when there's one at home
		AI._do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	else:
		AI._bench(world, e, GOAL)


## What `e` carries of the chain that isn't on the way to `goal` (the garment they're at: its
## yarn, cloth and spindle stay in the pack) and they don't wear (a garment made for a housemate,
## the finished one too): into a store at home. In the bubble, a walk to the store and a `store`;
## away (`goal` ""), at once. Whether anything was (or is being) put by.
static func _put_by(world, defs, e, home: Rect2i, goal: String, bubble: bool) -> bool:
	_learn(defs)
	var keep := {}
	if goal != "":
		for st in e.inventory:
			if String(st.item) != goal and _on_path(defs, goal, String(st.item), 0):
				keep[String(st.item)] = true
	var worn: Dictionary = Lazy.l("res://sim/systems/needs.gd").worn(defs, e)
	for st in e.inventory.duplicate():
		var item := String(st.item)
		if keep.has(item) or not is_textile(defs, item):
			continue
		var n: int = int(st.qty)
		if item in worn.values():
			n -= 1   # (the one they wear stays on)
		if n <= 0:
			continue
		var into = Places.store_for(world, defs, e, home, item)
		if into == null:
			continue
		if not bubble:
			Inventory.move(e.inventory, into.storage, item, n)
			continue
		var AI = Lazy.l("res://sim/systems/ai.gd")
		if Places.touches(defs, into, e.pos):
			AI._do(world, defs, e, {"type": "store", "item": item, "qty": n, "at": int(into.id)})
		else:
			AI._walk(world, defs, e, AI._beside(world, defs, into, e.pos))
		return true
	return false


## One round of `pid` done at once away from the player: its tool and its inputs from the stores
## into the pack, then the work as the bubble's completes it (Work._complete: yields, grades,
## the ledger, skill). Whether it was done. A gathering is the caller's.
static func do_round(world, defs, e, pid: String, home: Rect2i) -> bool:
	var d: Dictionary = defs.get_def("processes", pid)
	if d.is_empty() or not can_do(world, defs, e, pid, home):
		return false
	var stores: Array = Places.stores(world, defs, home)
	var need := []
	var tool := String(d.get("requires", NONE).get("tool", ""))
	if tool != "":
		need.append([tool, 1])
	for inp in d.inputs:
		need.append([String(inp.item), int(inp.qty)])
	for nd in need:
		var have := Inventory.count(e.inventory, String(nd[0]))
		for s in stores:
			have += Inventory.count(s.storage, String(nd[0]))
		if have < int(nd[1]):
			return false
	for nd in need:
		var short: int = int(nd[1]) - Inventory.count(e.inventory, String(nd[0]))
		for s in stores:
			if short <= 0:
				break
			short -= int(Inventory.move(s.storage, e.inventory, String(nd[0]), short).qty)
	Lazy.l("res://sim/systems/work.gd")._complete(world, defs, e, pid, null)
	return true


## Hours one round of `pid` takes `e` (their pace; a workshop at home quicker).
static func round_hours(world, defs, e, pid: String) -> float:
	var d: Dictionary = defs.get_def("processes", pid)
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var h: float = float(d.labour_minutes) / 60.0 / maxf(Needs.work_capacity(defs, e), 0.05)
	return h / maxf(1.0, Lazy.l("res://sim/systems/buildings.gd").beside(world, defs, e, "craft_pace", String(d.get("skill", ""))))


## The hourly tier's arm for "textiles": an hour's work toward the step (kept as progress on
## `t2.cloth` {pid, h}: a round longer than an hour takes several), the round done at once from
## the stores when it is due; a gathering an hour at the nearest spot; what is made put by.
static func act_away(world, defs, e, j: Dictionary) -> void:
	var home: Rect2i = Places.home_area(world, e)
	var pid := String(j.get("pid", ""))
	if pid == "" or home.size == Vector2i.ZERO:
		return
	if bool(j.get("gather", false)):
		var AI = Lazy.l("res://sim/systems/ai.gd")
		var tag := String(defs.get_def("processes", pid).get("requires", NONE).get("terrain_tag", ""))
		var spot: Vector2i = AI._nearest_tag_spot(world, defs, e.pos, tag, pid, e) if tag != "" else Vector2i(-1, -1)
		if spot.x >= 0:
			Lazy.l("res://sim/systems/tiers.gd")._work_hour(world, defs, e, pid, spot)
		_put_by(world, defs, e, home, "", false)
		return
	var w: Dictionary = e.t2.get("cloth", NONE)
	var h: float = (float(w.get("h", 0.0)) if String(w.get("pid", "")) == pid else 0.0) + 1.0
	var need := round_hours(world, defs, e, pid)
	if h >= need:
		if do_round(world, defs, e, pid, home):
			h -= need
		else:
			h = 0.0
	e.t2["cloth"] = {"pid": pid, "h": _kept_hours(h)}
	_put_by(world, defs, e, home, "", false)


## The day step and tier 3 (Chronicle._member_work): up to DAY_HOURS (of `hours`) of rounds
## toward the household's want, a step at a time; a gathered material from the day's land
## (Chronicle._work, the supply shared with the household). Hours used.
static func member_day(world, defs, e, home: Rect2i, hours: float, supply: Dictionary, taken: Dictionary) -> float:
	if e.id == world.pc:
		return 0.0
	var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
	if not pri.has("clothes"):
		return 0.0
	var Chronicle = Lazy.l("res://sim/systems/chronicle.gd")
	var budget := minf(hours, DAY_HOURS)
	var used := 0.0
	for i in 12:
		if used >= budget:
			break
		var j := job(world, defs, e, pri)
		if j.is_empty():
			break
		var pid := String(j.pid)
		if bool(j.gather):
			if not supply.has(pid) or not Chronicle._in_season(world, defs, pid):
				break
			var g: float = Chronicle._work(world, defs, e, pid, budget - used, e.inventory, 1 << 30, supply, taken)
			if g <= 0.0:
				break
			used += g
			continue
		var need := round_hours(world, defs, e, pid)
		if used + need > budget + 1e-6 and used > 0.0:
			break
		if not do_round(world, defs, e, pid, home):
			break
		used += need
	_put_by(world, defs, e, home, "", false)
	return used


# --- flax in the fields, a loom at home ---------------------------------------------------------

## Farming: whether `e`'s household would sow `crop_id` now. A crop with `max_fields` (flax) is
## grown on at most that many of the home's fields at once, and only while the household holds
## less of its first yield than a harvest brings in; any other crop, always.
static func sow_ok(world, defs, e, crop_id: String) -> bool:
	var cd: Dictionary = defs.get_def("crops", crop_id)
	var most := int(cd.get("max_fields", 0))
	if most <= 0:
		return true
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return false
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	# food first: with fewer than two fields, or the larder short for the season (Priorities'
	# food want), not while a food crop could be sown now from the household's seed, in any store
	# at home: whoever thinks first may stand by a store without it)
	var stock: Array = Places.stock(world, defs, home)
	var fed: bool = Farming.fields_in(world, defs, home).size() >= 2 and not Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e).has("food")
	for spid in ([] if fed else Farming.sow_processes(defs)):
		var sd: Dictionary = defs.get_def("processes", spid)
		if int(defs.get_def("crops", String(sd.plants)).get("max_fields", 0)) > 0 or not Farming.in_season(world, defs, spid):
			continue
		if sd.inputs.all(func(i): return Inventory.count(stock, String(i.item)) + Inventory.count(e.inventory, String(i.item)) >= int(i.qty)):
			return false
	var n := 0
	for f in Farming.fields_in(world, defs, home):
		var c: Dictionary = Farming.crop_of(f)
		if String(c.get("id", "")) == crop_id and String(c.get("failed", "")) == "":
			n += 1
	if n >= most:
		return false
	var ys: Array = cd.get("yields", NO_LIST)
	if ys.is_empty():
		return true
	var item := String(ys[0].item)
	return Inventory.count(Places.stock(world, defs, home), item) + Inventory.count(e.inventory, item) < int(ys[0].qty)


## Priorities' "building" (and the day step's plan): a household with spun yarn or thread
## waiting (LOOM_SPUN or more) and no loom, where one of them (not the player) knows its plan and
## has the skill to lay it out: {u, type, by} or {}.
static func loom_want(world, defs, home_id: String, people: Array) -> Dictionary:
	if home_id == "" or Places.is_group_home(home_id) or not defs.has("structures", "loom"):
		return NONE
	var home: Rect2i = Places.area(world, home_id)
	if _station(world, defs, home) != null:
		return NONE
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	var by = null
	for o in _villagers(world, people):
		if Plans.place_refusal(defs, o, "loom") == "":
			by = o
			break
	if by == null:
		return NONE
	var stock: Array = Places.stock(world, defs, home)
	var spun := 0
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("requires", NONE).get("station", "")) == "loom":
			for inp in d.inputs:
				spun += Inventory.count(stock, String(inp.item))
	if spun < LOOM_SPUN:
		return NONE
	return {"u": 0.35, "type": "loom", "by": by.id}


# --- words ----------------------------------------------------------------------------------------

## The chore board's line for the want ("Clothes to make: a wool cloak, peasant clothes").
static func want_words(defs, w: Dictionary) -> String:
	var names := []
	for item in w.get("items", NO_LIST):
		names.append(String(defs.get_def("items", String(item)).get("label", item)).to_lower())
	return "Clothes to make: %s (spinning, weaving, sewing)" % ", ".join(names) if not names.is_empty() else "Clothes to make"


## 0.80: hours kept in `t2` as a save reads them back (rule 7: a whole number is an int after a
## reload, so 1.0 kept as 1.0 made a saved world differ from the one that went on).
static func _kept_hours(h: float):
	var v := snappedf(h, 0.001)
	return int(v) if v == floorf(v) else v
