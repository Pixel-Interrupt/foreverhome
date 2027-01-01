extends RefCounted
## Tailoring (0.74; the designer, 2026-12-05: "Villagers should make clothes"). The better clothes
## of wool and linen (the items marked `fine`: wool tunic, quilted jerkin, wool cape, lined cloak,
## felt boots, mittens) were worn when someone had them, but no household set out to make them:
## Textiles' want passes them by. Now a household makes them for its own people.
## 1.1 (hf_pelts): the fur hood and the pelt cloak (also `fine`) are made the same way, from the
## rabbit pelts in the stores: a garment counts when its making reaches wool or flax (a fibre) or
## what the land's animals give (`_game`: drops and finds), never gone out for.
##
## **The want** (`want`, Priorities' "garments", worked out each hour with the rest): for each of
## the household (not the player: theirs to choose, as Textiles), each slot where a better garment
## is warmer than what they wear, in this order:
##  - winter needs first, from the season before winter until spring: every slot (boots and
##    mittens too), the coldest of them first (the least warmth worn), each one's biggest gain
##    first. The want is worked out again every hour, so once the coldest is warmer the next
##    coldest comes first: the household is warmed in turn;
##  - then, any time of year, everyday upgrades: the body and the cloak for whoever still wears
##    a plain piece there (peasant clothes, a reed cape, a wool or hide cloak) or nothing.
## Within a slot the warmest garment comes first, a lesser one when that can't be made. A piece
## already put by in the stores that would do is left to the dress goal (Clothes.dress), not made
## again; and a slot's better garments the household holds (worn, carried or put by) never go past
## one each and SPARE more. Nothing while food or fuel is pressing (Priorities' food or fuel want at
## PRESS_U or more): those come first.
##
## **The work** is Textiles' chain (`Textiles.step`): the garment's craft when its makings are to
## hand and they can (the recipe known, the skill's level, the loom for weaving), else the same for
## what is short, down to spinning the raw wool or flax: never gathered, never sown for (a field of
## flax is Textiles' own), and nothing whose making would touch a crop's seed or the animals' fodder
## (`_reserved`). Hides come from the stores (a hunt's, or pelts stitched: HomeCrafts). What they
## wear is never an input (a cloak lined is another cloak, not the one on their back). In the bubble
## (AI goal "tailor", `act`): the makings fetched, to the loom or the workshop, a round; away (the
## hourly tier, `act_away`) an hour's progress, the round at once when due; the day step and tier
## 3 (`member_day`, after the food round) up to DAY_HOURS of rounds for one of the household a day.
##
## **Who gets it**: whoever it was made for. The maker keeps it if it was theirs; else away from the
## player it goes to the stores and the one it was made for dresses from them at once (Clothes.dress:
## what they had goes back); in the bubble the maker carries it to them (`ai.tailored` until then).

const HIDE := "hide"
const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const GOAL := "tailor"
const KEY := "garments"         # Priorities' want
const PENDING := "tailored"     # ai key: [item, for id, how many of it the maker had before]: made, to hand over
const SCORE := 0.21             # AI: above idle pursuits (pursue_aim 0.2)...
const DELIVER := 0.45          # 1.6: ...but a garment made for somebody is carried to them before any everyday work (once an evening's spinning beside them came first, then bed, and they went cold)
const SCORE_PER_U := 0.025      # ...below arms at their least (0.24), water (0.27), the woodpile (0.29) and the larder (0.3)
const URGENCY := {"autumn": 1.0, "winter": 0.8}   # the winter needs
const EVERYDAY_U := 0.3         # an everyday upgrade, any season
const EVERYDAY_SLOTS := ["body", "cloak"]
const SPARE := 1                # better garments of a slot the household holds: one each, and this many more at most
const PRESS_U := 0.5            # food or fuel wanted this badly (Priorities' u): no tailoring
const DAY_HOURS := 3.0          # the day step: hours one of a household gives it a day
const NONE := {}
const NO_LIST := []


# --- the garments, from the data -----------------------------------------------------------------

static var _defs_seen = null
static var _fine := []          # [item, slot, warmth], warmest first: `fine` clothing the chain makes
static var _fine_ids := {}      # item -> slot
static var _pids := []          # the crafts that make them


static func _learn(defs) -> void:
	if is_same(_defs_seen, defs):
		return
	_defs_seen = defs
	_fine = []
	_fine_ids = {}
	_pids = []
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	Tex._learn(defs)
	var reserved := _reserved(defs)
	var game := _game(defs)
	for item in defs.ids("items"):
		var idf: Dictionary = defs.get_def("items", item)
		if not bool(idf.get("fine", false)) or not "clothing" in idf.get("tags", NO_LIST) or String(idf.get("slot", "")) == "" or idf.has("dye"):   # (1.3: dyed clothes are dyed at the vat and sold, not sewn for warmth: systems/dyes.gd)
			continue
		if not (Tex._reaches_fibre(defs, item, 0) or _reaches_game(defs, item, game, 0)) or _touches(defs, item, reserved, 0):
			continue
		_fine.append([item, String(idf.slot), Tex._warmth(defs, item)])
		_fine_ids[item] = String(idf.slot)
		_pids.append(Tex.maker(defs, item))
	_fine.sort_custom(func(a, b): return a[2] > b[2] or (a[2] == b[2] and String(a[0]) < String(b[0])))


## 1.1 (hf_pelts): what the land's animals give a hunter: every animal's `drops` and every
## gathering's `finds` (a rabbit's pelt, a deer's hide). Never gone out for (Textiles.step finds no
## gathering that yields them): a garment made of them is made from what the stores already hold.
static func _game(defs) -> Dictionary:
	var out := {}
	for kind in defs.ids("animals"):
		for s in defs.get_def("animals", kind).get("drops", NO_LIST):
			out[String(s.item)] = true
	for pid in defs.listed("processes"):
		for f in defs.get_def("processes", pid).get("finds", NO_LIST):
			out[String(f.item)] = true
	return out


## 1.1 (hf_pelts): whether `item`'s making reaches something of `game` (the fur hood and the pelt
## cloak: rabbit pelts), as Textiles._reaches_fibre does for wool and flax.
static func _reaches_game(defs, item: String, game: Dictionary, depth: int) -> bool:
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	var pid: String = Tex.maker(defs, item)
	if pid == "" or depth > 6:
		return false
	for inp in defs.get_def("processes", pid).inputs:
		if game.has(String(inp.item)) or _reaches_game(defs, String(inp.item), game, depth + 1):
			return true
	return false


## The seed and fodder reserves: every crop's seed, and what the animals are fed.
static func _reserved(defs) -> Dictionary:
	var out := {}
	for cid in defs.ids("crops"):
		out[String(defs.get_def("crops", cid).get("seed", ""))] = true
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var aw = d.get("animal_work")
		if aw is Dictionary and String(aw.get("work", "")) == "feed":
			for inp in d.get("inputs", NO_LIST):
				out[String(inp.item)] = true
	out.erase("")
	return out


## Whether making `item` would take anything of `reserved`, anywhere down its chain.
static func _touches(defs, item: String, reserved: Dictionary, depth: int) -> bool:
	if reserved.has(item):
		return true
	var pid: String = Lazy.l("res://sim/systems/textiles.gd").maker(defs, item)
	if pid == "" or depth > 6:
		return false
	for inp in defs.get_def("processes", pid).inputs:
		if _touches(defs, String(inp.item), reserved, depth + 1):
			return true
	return false


## [item, slot, warmth] of the better garments, warmest first.
static func garments(defs) -> Array:
	_learn(defs)
	return _fine


static func is_fine(defs, item: String) -> bool:
	_learn(defs)
	return _fine_ids.has(item)


## Whether `e` knows how to make any of them (the cheap test before asking for a step).
static func _could(defs, e) -> bool:
	_learn(defs)
	var K = Lazy.l("res://sim/systems/knowledge.gd")
	for pid in _pids:
		if K.can_make(defs, e, pid):
			return true
	return false


static func _warmth(defs, item: String) -> float:
	return Lazy.l("res://sim/systems/textiles.gd")._warmth(defs, item)


static func _slot(defs, item: String) -> String:
	var d: Dictionary = defs.get_def("items", item)
	return String(d.get("slot", "")) if "clothing" in d.get("tags", NO_LIST) else ""


# --- the household's want -------------------------------------------------------------------------

## {u, winter: bool, orders: [[person id, slot, [items, warmest first]]], items: [garment ids]} or {}.
## `pri` is the household's wants so far (food and fuel come first).
static func want(world, defs, home_id: String, people: Array, stacks: Array, pri: Dictionary) -> Dictionary:
	if home_id == "" or Places.is_group_home(home_id) or garments(defs).is_empty():
		return NONE
	if float(pri.get("food", NONE).get("u", 0.0)) >= PRESS_U or float(pri.get("fuel", NONE).get("u", 0.0)) >= PRESS_U:
		return NONE
	var folk := people.filter(func(o): return o.id != world.pc)
	var makers := folk.filter(func(o): return _could(defs, o))
	if makers.is_empty():
		return NONE
	var cal: Dictionary = defs.config.calendar
	var season := Clock.season(world.time, cal)
	var winter: bool = season == "winter" or Lazy.l("res://sim/systems/ai.gd").preparing(world, defs)
	var orders := orders_for(world, defs, folk, stacks, winter)
	var pending := false
	for o in makers:
		if has_pending(defs, o):
			pending = true
			break
	if orders.is_empty() and not pending:
		return NONE
	var w := {"u": float(URGENCY.get(season, EVERYDAY_U)) if winter else EVERYDAY_U, "winter": winter, "orders": orders}
	var any := pending
	if not any:
		var base := _counts(stacks)
		for o in makers:
			if not job_for(world, defs, o, w, base).is_empty():
				any = true
				break
	if not any:
		return NONE
	var items := []
	for row in orders:
		for item in row[2]:
			if not item in items:
				items.append(item)
	w["items"] = items
	return w


static func _pending_of(ai: Dictionary):
	var p = ai.get(PENDING)
	return p if p is Array and p.size() >= 3 else null


## Whether `e` carries a garment they made for someone else, still to hand over.
static func has_pending(defs, e) -> bool:
	var p = _pending_of(e.ai)
	if p == null:
		return false
	return Inventory.count(e.inventory, String(p[0])) > int(p[2])   # (else the round never finished, or it went another way: `_hand_over` lets it go)


## The orders, most wanted first: [person id, slot, [items warmest first]].
static func orders_for(world, defs, folk: Array, stacks: Array, winter: bool) -> Array:
	_learn(defs)
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var worn := {}    # id -> {slot: [item, warmth]}
	var total := {}   # id -> the warmth they wear
	var held := {}    # slot -> better garments held by the household
	var taken := {}   # "id|slot": a garment of theirs on the way from a maker's hands
	for o in folk:
		var on: Dictionary = Needs.worn(defs, o)
		var ws := {}
		var t := 0.0
		for slot in on:
			if String(slot) == "":
				continue
			var wm := _warmth(defs, String(on[slot]))
			ws[slot] = [String(on[slot]), wm]
			t += wm
		worn[o.id] = ws
		total[o.id] = t
		for st in o.inventory:
			if _fine_ids.has(st.item):
				held[_fine_ids[st.item]] = int(held.get(_fine_ids[st.item], 0)) + int(st.qty)
		var p = _pending_of(o.ai)
		if p != null and has_pending(defs, o):
			taken["%d|%s" % [int(p[1]), String(_fine_ids.get(String(p[0]), ""))]] = true
	var spare := {}   # slot -> [warmth of each piece put by], warmest first
	for st in stacks:
		var slot := _slot(defs, String(st.item))
		if slot == "":
			continue
		if _fine_ids.has(st.item):
			held[slot] = int(held.get(slot, 0)) + int(st.qty)
		var lst: Array = spare.get(slot, [])
		for i in mini(int(st.qty), 32):
			lst.append(_warmth(defs, String(st.item)))
		spare[slot] = lst
	for slot in spare:
		spare[slot].sort()
		spare[slot].reverse()
	var cap := folk.size() + SPARE
	var by := folk.duplicate()
	by.sort_custom(func(a, b): return float(total[a.id]) < float(total[b.id]) or (float(total[a.id]) == float(total[b.id]) and int(a.id) < int(b.id)))
	var out := []   # person by person, coldest first: their rows, the biggest gain first
	var slots := []
	for g in _fine:
		if not String(g[1]) in slots:
			slots.append(String(g[1]))
	for o in by:
		var rows := []
		for slot in slots:
			var has = worn[o.id].get(slot)
			var w0: float = float(has[1]) if has != null else 0.0
			if not winter and (not slot in EVERYDAY_SLOTS or (has != null and _fine_ids.has(String(has[0])))):
				continue   # out of winter: only the body and the cloak, and only out of the plain clothes
			if taken.has("%d|%s" % [int(o.id), slot]) or int(held.get(slot, 0)) >= cap:
				continue
			var items := []
			for g in _fine:
				if String(g[1]) == slot and float(g[2]) > w0:
					items.append(String(g[0]))
			if items.is_empty():
				continue
			var put_by: Array = spare.get(slot, NO_LIST)
			if not put_by.is_empty() and float(put_by[0]) > w0:
				put_by.pop_front()   # (one in the stores would do: the dress goal's)
				continue
			rows.append([int(o.id), slot, items, _warmth(defs, items[0]) - w0])
		rows.sort_custom(func(a, b): return float(a[3]) > float(b[3]) or (float(a[3]) == float(b[3]) and String(a[1]) < String(b[1])))
		for row in rows:
			out.append(row.slice(0, 3))
	return out


# --- what one of them would do ----------------------------------------------------------------------

static func _counts(stacks: Array) -> Dictionary:
	var out := {}
	for st in stacks:
		out[st.item] = int(out.get(st.item, 0)) + int(st.qty)
	return out


## The household's things as counts (the stores, `base`, and `e`'s pack), less what `e` wears.
static func _have(world, defs, e, home: Rect2i, base = null) -> Dictionary:
	var have: Dictionary = base.duplicate() if base != null else _counts(Places.stock(world, defs, home))
	for st in e.inventory:
		have[st.item] = int(have.get(st.item, 0)) + int(st.qty)
	for slot in _worn(defs, e):
		var item := String(_worn(defs, e)[slot])
		if slot != "" and have.has(item):
			have[item] = int(have[item]) - 1
	return have


static func _worn(defs, e) -> Dictionary:
	return Lazy.l("res://sim/systems/needs.gd").worn(defs, e)


## {pid, item, for, gather} toward the first order `e` has a step for; {deliver: true, item, for}
## when they carry one made for someone else; or {}.
static func job_for(world, defs, e, w: Dictionary, base = null) -> Dictionary:
	if has_pending(defs, e):
		var p = _pending_of(e.ai)
		return {"deliver": true, "item": String(p[0]), "for": int(p[1])}
	if not _could(defs, e):
		return NONE
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return NONE
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	var have := _have(world, defs, e, home, base)
	if int(have.get(HIDE, 0)) > 0:   # 1.6 (oxcart_hides): a cart's hides are no boots: there's wool, linen, and any hide past those
		have[HIDE] = maxi(0, int(have[HIDE]) - int(Lazy.l("res://sim/systems/smithing.gd").kept_for_plans(world, defs, home).get(HIDE, 0)))
	for row in w.get("orders", NO_LIST):
		for item in row[2]:
			var pid: String = Tex.step(world, defs, e, String(item), have, home)
			if pid != "":
				return {"pid": pid, "item": String(item), "for": int(row[0]), "gather": String(defs.get_def("processes", pid).kind) == "gather"}
	return NONE


## The AI's job for `e` (every tier), from the household's want: {} when there's none.
static func job(world, defs, e, pri: Dictionary) -> Dictionary:
	if e.id == world.pc or e.in_break or not pri.has(KEY):
		return NONE
	return job_for(world, defs, e, pri[KEY])


static func score(pri: Dictionary) -> float:
	return SCORE + SCORE_PER_U * float(pri.get(KEY, NONE).get("u", 0.0))


# --- doing it ---------------------------------------------------------------------------------------

## What a round of `pid` wants in the pack: [item, qty], its tool first; an input they wear counts
## one more (the one on their back stays there).
static func _needs(defs, e, pid: String) -> Array:
	var d: Dictionary = defs.get_def("processes", pid)
	var out := []
	var tool := String(d.get("requires", NONE).get("tool", ""))
	if tool != "":
		out.append([tool, 1])
	var on: Array = _worn(defs, e).values()
	for inp in d.inputs:
		out.append([String(inp.item), int(inp.qty) + (1 if String(inp.item) in on else 0)])
	return out


## The bubble: one step a think. A garment made for someone else is carried to them first; else as
## Textiles.act: gather (a pole for a spindle), the makings from the stores, to the loom or the
## workshop, the round.
static func act(world, defs, e, j: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	var home: Rect2i = Places.home_area(world, e)
	if bool(j.get("deliver", false)):
		_hand_over(world, defs, e, home, true)
		return
	var pid := String(j.get("pid", ""))
	if pid == "":
		return
	if Tex._put_by(world, defs, e, home, String(j.get("item", "")), true):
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
	for nd in _needs(defs, e, pid):
		var short: int = int(nd[1]) - Inventory.count(e.inventory, String(nd[0]))
		if short <= 0:
			continue
		for s in Places.stores(world, defs, home):
			if Inventory.count(s.storage, String(nd[0])) > 0:
				if Places.touches(defs, s, e.pos):
					AI._fetch(world, defs, e, s, String(nd[0]), short)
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
			return   # (sewing at the workshop when there's one at home)
		_mark(defs, e, pid, j)
		AI._do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	else:
		AI._bench(world, e, GOAL)


## Before the garment's own round in the bubble: whom it is for, if not the maker (`ai.tailored`).
static func _mark(defs, e, pid: String, j: Dictionary) -> void:
	var item := String(j.get("item", ""))
	if int(j.get("for", -1)) == int(e.id) or Lazy.l("res://sim/systems/textiles.gd").maker(defs, item) != pid:
		return
	e.ai[PENDING] = [item, int(j.get("for", -1)), Inventory.count(e.inventory, item)]


## A garment `e` made for someone else goes to them. In the bubble, with them at home and in it
## too, walked over and handed to them (true while walking); else into a store at home, and they
## dress from it at once. Whether anything is (still) under way.
static func _hand_over(world, defs, e, home: Rect2i, bubble: bool) -> bool:
	if not has_pending(defs, e):
		e.ai.erase(PENDING)
		return false
	var p = _pending_of(e.ai)
	var item := String(p[0])
	var o = world.entities.get(int(p[1]))
	var ok: bool = o != null and o.alive and o.kind == "person" and Places.home_id(world, o) == Places.home_id(world, e)
	if bubble and ok and o.tier == 1 and o.pos != null and e.pos != null and Places.on_outskirts(world, home, o.pos):
		if (o.pos - e.pos).length() > 1.5:
			var spot := Places.by_person(world, defs, o.pos, e.pos, e)   # 1.6 (come_inside)
			if spot.x >= 0 and Lazy.l("res://sim/systems/ai.gd")._walk(world, defs, e, spot):
				return true
		else:
			Inventory.move(e.inventory, o.inventory, item, 1, Inventory.BEST)
			e.ai.erase(PENDING)
			world.record("made_for", [e.id, o.id], {"item": item})
			return false
	var into = Places.store_for(world, defs, e, home, item)
	e.ai.erase(PENDING)
	if into == null:
		if ok and not bubble:   # (no room at home: theirs all the same)
			Inventory.move(e.inventory, o.inventory, item, 1, Inventory.BEST)
			world.record("made_for", [e.id, o.id], {"item": item})
		return false
	Inventory.move(e.inventory, into.storage, item, 1, Inventory.BEST)
	if ok:
		world.record("made_for", [e.id, o.id], {"item": item})
		Lazy.l("res://sim/systems/clothes.gd").dress(world, defs, o, into)
	return false


## One round of `pid` at once away from the player (Textiles.do_round, but what they wear stays
## on): the makings from the stores into the pack, then Work._complete. Whether it was done.
static func do_round(world, defs, e, pid: String, home: Rect2i) -> bool:
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	if not defs.has("processes", pid) or not Tex.can_do(world, defs, e, pid, home):
		return false
	var stores: Array = Places.stores(world, defs, home)
	var need := _needs(defs, e, pid)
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


## Away: a round done, and if it made the garment for someone else, theirs at once.
static func _round_away(world, defs, e, j: Dictionary, home: Rect2i) -> bool:
	var pid := String(j.pid)
	_mark(defs, e, pid, j)
	if not do_round(world, defs, e, pid, home):
		e.ai.erase(PENDING)
		return false
	_hand_over(world, defs, e, home, false)
	return true


## The hourly tier's arm for "tailor": an hour toward the step (progress on `t2.tailor` {pid, h}),
## the round at once from the stores when due; a pole gathered an hour; what's made handed over,
## the rest of the chain put by.
static func act_away(world, defs, e, j: Dictionary) -> void:
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	if bool(j.get("deliver", false)):
		_hand_over(world, defs, e, home, false)
		return
	var pid := String(j.get("pid", ""))
	if pid == "":
		return
	if bool(j.get("gather", false)):
		Tex.act_away(world, defs, e, j)   # (a pole for a spindle: the gathering is the same)
		return
	var w: Dictionary = e.t2.get("tailor", NONE)
	var h: float = (float(w.get("h", 0.0)) if String(w.get("pid", "")) == pid else 0.0) + 1.0
	var need: float = Tex.round_hours(world, defs, e, pid)
	if h >= need:
		if _round_away(world, defs, e, j, home):
			h -= need
		else:
			h = 0.0
	e.t2["tailor"] = {"pid": pid, "h": _kept_hours(h)}
	Tex._put_by(world, defs, e, home, "", false)


## The day step and tier 3 (Chronicle._member_work, after the food round and the textiles): up to
## DAY_HOURS (of `hours`) of rounds toward the household's want, a step at a time. Hours used.
static func member_day(world, defs, e, home: Rect2i, hours: float, supply: Dictionary, taken: Dictionary) -> float:
	if e.id == world.pc:
		return 0.0
	var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
	if not pri.has(KEY):
		return 0.0
	return make_day(world, defs, e, home, hours, supply, taken, pri[KEY])


## A day's rounds at the orders of `w`, for up to `hours` (DAY_HOURS at most). 1.6: also what someone
## makes for their own back (systems/longing.gd). Hours used.
static func make_day(world, defs, e, home: Rect2i, hours: float, supply: Dictionary, taken: Dictionary, w: Dictionary) -> float:
	var own: bool = w.has("own")
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	var Chronicle = Lazy.l("res://sim/systems/chronicle.gd")
	var budget := minf(hours, DAY_HOURS)
	var used := 0.0
	for i in 12:
		if used >= budget:
			break
		var j := job_for(world, defs, e, w)
		if j.is_empty():
			break
		if bool(j.get("deliver", false)):
			_hand_over(world, defs, e, home, false)
			continue
		var pid := String(j.pid)
		if bool(j.gather):
			if not supply.has(pid) or not Chronicle._in_season(world, defs, pid):
				break
			var g: float = Chronicle._work(world, defs, e, pid, budget - used, e.inventory, 1 << 30, supply, taken)
			if g <= 0.0:
				break
			used += g
			continue
		var need: float = Tex.round_hours(world, defs, e, pid)
		if used + need > budget + 1e-6 and used > 0.0:
			break
		if not _round_away(world, defs, e, j, home):
			break
		used += need
		if Tex.maker(defs, String(j.item)) == pid:   # (a garment made: the hour's want is out of date, so the orders afresh)
			var folk: Array = Lazy.l("res://sim/systems/priorities.gd").members(world, Places.home_id(world, e)).filter(func(o): return o.id != world.pc) if not own else [e]
			w = w.duplicate()
			w["orders"] = orders_for(world, defs, folk, Places.stock(world, defs, home), bool(w.get("winter", false)))
	Tex._put_by(world, defs, e, home, "", false)
	return used


# --- words --------------------------------------------------------------------------------------------

## The chore board's line ("Better clothes to make: felt boots, a quilted jerkin").
static func want_words(defs, w: Dictionary) -> String:
	var names := []
	for item in w.get("items", NO_LIST):
		names.append(String(defs.get_def("items", String(item)).get("label", item)).to_lower())
	if names.is_empty():
		return "Better clothes to make"
	return ("Winter clothes to make: %s" if bool(w.get("winter", false)) else "Better clothes to make: %s") % ", ".join(names.slice(0, 3))


## 0.80: hours kept in `t2` as a save reads them back (rule 7: a whole number is an int after a
## reload, so 1.0 kept as 1.0 made a saved world differ from the one that went on).
static func _kept_hours(h: float):
	var v := snappedf(h, 0.001)
	return int(v) if v == floorf(v) else v
