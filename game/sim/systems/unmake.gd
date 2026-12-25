extends RefCounted
## Taking things apart (0.46; playtest: "deconstruct a crafted item, get some of its original
## components back. Most original components are lost. Recover more original components with
## higher crafting skill. Deconstructing things that required smithing needs smithing, etc.").
##
## What can be: a made thing that is used rather than used up (a weapon, armour, a shield,
## clothing, a tool, a cart, a lantern: not food, a torch, a remedy, or a material like iron)
## that some craft makes, one at a time, from inputs: its **making** process (`making`). The
## making's skill is the one used: smithing for forged things, crafting for the rest.
##
##  - **Who**: anyone who could learn the making's skill by doing; a taught-gated skill (smithing)
##    only once taught. The making's level (a handcart's crafting 8) is not asked: pulling a
##    thing apart is easier than making it.
##  - **Where**: beside the making's station, unless that is a plain fire (a spear's point was
##    hardened in one; it comes apart anywhere). A forge must be lit: the iron is drawn off hot.
##  - **What comes back**: each input, x its share of the round's outputs, x `share`: BASE
##    (a quarter) at skill 0, PER_LEVEL more a level of the skill (effective, as yields read it),
##    to CAP (65%, at 20); a good or fine thing gives PER_GRADE more a grade. Whole units, the
##    fraction by `world.rng`. The rest is lost. Back into the pack (what won't fit onto the
##    home store's shelf beside, as a craft does).
##  - **How long**: LABOUR_SHARE of the making's time (at least MIN_MINUTES), at the making's
##    pace (capacity, the skill's attribute); and it is practice of the skill for that long.
##  - Action `unmake` {item, since, until} (Sim ticks it; walking off or anything else ends it
##    with nothing lost); the thing is taken (plainest first: from the pack, else the home store
##    beside) only when it is done. Event `took_apart` {item, q, got}. Ledger: -1 thing, +each part.
##
## **Villagers** (`household_day`, once a day away from the player and in the day step): a
## household with more than SPARE_KEEP of one such thing in its stores (a third spear put away
## as spare: Arms.spare) takes one apart when some part of it is short at home (fewer than
## WANT_BELOW in the stores: iron, hide, thatch...), by the member with the most of the skill
## who knows it, at the station at home if one is needed. Never the player's household (their
## things are theirs to keep or not).
##
## **Writing** (0.72; playtest: "Give the ability to take apart plans for a SMALL chance of getting
## the paper back and a ZERO chance of getting the ink back"): a written plan or a spell scroll (an
## item with `apart` in its data: [{item, chance}]) comes apart by its key (`take_apart {item, plan}`):
## anyone, anywhere, from the pack or a store of their own beside them, one at a time, in
## MIN_MINUTES at their pace; each part comes back by its own chance (`world.rng`; a plan's paper 15%,
## its ink never). Ledger: -1 plan, +what came back; event `took_apart` {item, plan, got}. Nothing
## learned from it. Villagers (every tier, the same `pick`): a household with more than SPARE_KEEP
## copies of one plan that one of them already knows (none will read it; one is kept to sell) takes
## one apart when paper is short at home (fewer than WANT_BELOW) and someone there writes
## (calligraphy ≥ PAPER_WRITER). Never the player's household.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const BASE := 0.25
const PER_LEVEL := 0.02
const CAP := 0.65
const PER_GRADE := 0.05
const LABOUR_SHARE := 0.25
const MIN_MINUTES := 10
const SPARE_KEEP := 2
const WANT_BELOW := 4
const SCORE := 0.26              # AI goal `take_apart`: a chore, below gathering food (0.3), above a life's aim (0.2)
const NONE := {}
const NO_LIST := []
## 0.69.1: taking apart is practice of the making's skill (crafting for most things, as before) and,
## when that is another (smithing), crafting too for CRAFTING_SHARE of the time.
const CRAFTING := "crafting"
const CRAFTING_SHARE := 0.5
const CALLIGRAPHY := "res://sim/systems/calligraphy.gd"   # 0.72: plans and scrolls (looked up)
const PAPER := "paper"
const PAPER_WRITER := 1.0        # 0.72: paper is wanted at a home where someone has this much calligraphy


# --- what can be taken apart ---------------------------------------------------------------

## Used rather than used up: a weapon (not a torch), armour, a shield, slotted clothing, a tool,
## a cart, a lantern. Not food, drink or a remedy.
static func _kept_thing(d: Dictionary) -> bool:
	if d.has("remedy") or float(d.get("properties", NONE).get("nutrition", 0.0)) > 0.0 or float(d.get("properties", NONE).get("hydration", 0.0)) > 0.0:
		return false
	if d.has("light") and bool(d.light.get("consumed", false)):
		return false
	return d.has("weapon") or d.has("light") or int(d.get("armour", 0)) > 0 or int(d.get("block", 0)) > 0 \
			or String(d.get("slot", "")) != "" or float(d.get("carry_mult", 1.0)) > 1.0 or "tool" in d.get("tags", NO_LIST)


static var _making_defs = null
static var _making := {}

## The process that makes `item` (a craft with inputs, one of it a round): "" if none.
static func making(defs, item: String) -> String:
	if _making_defs != defs:
		_making = {}
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("kind", "")) != "craft" or d.get("inputs", NO_LIST).is_empty() or d.has("animal_work") or d.has("plants"):
				continue
			for o in d.get("outputs", NO_LIST):
				var it := String(o.item)
				if not _making.has(it) and _kept_thing(defs.get_def("items", it)):
					_making[it] = String(pid)
		_making_defs = defs
	return String(_making.get(item, ""))


static func can_be(defs, item: String) -> bool:
	return making(defs, item) != ""


## The share of each input that comes back for `e` taking apart one of grade `q`.
static func share(defs, e, item: String, q := 0) -> float:
	var d: Dictionary = defs.get_def("processes", making(defs, item))
	var eff: float = Lazy.l("res://sim/systems/work.gd").effective_level(defs, float(e.skills.get(String(d.get("skill", "")), 0.0)))
	return minf(CAP, BASE + PER_LEVEL * eff) + PER_GRADE * maxi(0, q)


## [[input item, how many come back on average], ...] for one thing.
static func returns(defs, e, item: String, q := 0) -> Array:
	var pid := making(defs, item)
	if pid == "":
		return []
	var d: Dictionary = defs.get_def("processes", pid)
	var per := 1
	for o in d.outputs:
		if String(o.item) == item:
			per = maxi(1, int(o.qty))
	var sh := share(defs, e, item, q)
	var out := []
	for inp in d.inputs:
		out.append([String(inp.item), float(inp.qty) / per * sh])
	return out


## Minutes of work to take one apart (before pace).
static func minutes(defs, item: String) -> int:
	var pid := making(defs, item)
	if pid == "":
		return 0
	return maxi(MIN_MINUTES, roundi(float(defs.get_def("processes", pid).labour_minutes) * LABOUR_SHARE))


static func skill_of(defs, item: String) -> String:
	var pid := making(defs, item)
	return "" if pid == "" else String(defs.get_def("processes", pid).get("skill", ""))


## The station taking it apart needs ("" for none: a plain fire is not needed).
static func station_of(defs, item: String) -> String:
	var pid := making(defs, item)
	if pid == "":
		return ""
	var st := String(defs.get_def("processes", pid).get("requires", NONE).get("station", ""))
	return "" if st == "fire" else st


# --- 0.72: writing taken apart ------------------------------------------------------------------

## What `item` gives back taken apart when its data says so: [{item, chance}] (a written plan's paper).
static func apart_of(defs, item: String) -> Array:
	return defs.get_def("items", item).get("apart", NO_LIST) if defs.has("items", item) else NO_LIST


## A plan or a scroll that comes apart by its key (`apart` in its data).
static func is_writing(defs, item: String) -> bool:
	return Lazy.l(CALLIGRAPHY).is_writing(item) and not apart_of(defs, item).is_empty()


## A store of `e`'s own beside them holding a copy of `key`, or null.
static func _plan_shelf(world, defs, e, item: String, key: String):
	for st in Lazy.l("res://sim/systems/work.gd").home_stores_beside(world, defs, e):
		if Inventory.count_plan(st.storage, item, key) > 0:
			return st
	return null


## "" when `e` can take a copy of `key` apart where they stand, else why not.
static func writing_refusal(world, defs, e, item: String, key: String) -> String:
	if not is_writing(defs, item):
		return "That can't be taken apart."
	if key == "":
		return "Which one?"
	var C = Lazy.l(CALLIGRAPHY)
	if Inventory.count_plan(e.inventory, item, key) <= 0 and _plan_shelf(world, defs, e, item, key) == null:
		return "%s has no %s." % [e.name, String(C.label(defs, key)).to_lower()]
	if not e.combat.is_empty():
		return "Not in the middle of a fight."
	return ""


## Game seconds taking one plan apart takes `e` now (MIN_MINUTES at their pace).
static func writing_seconds(defs, e) -> int:
	var pace: float = Lazy.l("res://sim/systems/needs.gd").work_capacity(defs, e)
	return maxi(60, roundi(MIN_MINUTES * 60.0 / maxf(pace, 0.05)))


## The odds of each part coming back, for the screen: [[item, chance], ...] (a chance of 0 too).
static func writing_returns(defs, item: String) -> Array:
	var out := []
	for part in apart_of(defs, item):
		out.append([String(part.item), float(part.chance)])
	return out


## One copy of `key` from `from` taken apart by `e`: each part into `into` by its chance (`world.rng`,
## drawn only for a chance above 0), the ledger kept, event `took_apart`. {item: n} of what came back.
static func complete_writing(world, defs, e, item: String, key: String, from: Array, into: Array) -> Dictionary:
	if int(Inventory.take(from, item, 1, Inventory.LOWEST, null, key).qty) <= 0:
		return {}
	world.ledger_change(item, -1)
	var back := {}
	for part in apart_of(defs, item):
		var p := float(part.chance)
		if p > 0.0 and world.rng.randf() < p:
			Inventory.add(into, String(part.item), 1)
			world.ledger_change(String(part.item), 1)
			back[String(part.item)] = int(back.get(String(part.item), 0)) + 1
	world.record("took_apart", [e.id], {"item": item, "plan": key, "got": back})
	return back


# --- the player's (and anyone's) taking apart ----------------------------------------------------

## The home store beside `e` (Work.home_store_beside) that holds one, or null.
static func _shelf(world, defs, e, item: String):
	var shelf = Lazy.l("res://sim/systems/work.gd").home_store_beside(world, defs, e)
	return shelf if shelf != null and Inventory.count(shelf.storage, item) > 0 else null


## "" when `e` can take one `item` apart where they stand, else why not.
static func refusal(world, defs, e, item: String) -> String:
	if not defs.has("items", item):
		return "unknown item \"%s\"" % item
	var label := String(defs.get_def("items", item).label).to_lower()
	if not can_be(defs, item):
		return "A %s can't be taken apart for anything." % label
	if Inventory.count(e.inventory, item) <= 0 and _shelf(world, defs, e, item) == null:
		return "%s has no %s." % [e.name, label]
	var skill := skill_of(defs, item)
	var Work = Lazy.l("res://sim/systems/work.gd")
	if not Work.knows_skill(defs, e, skill):
		return "Needs to be taught %s first: what %s made, only %s can take apart." % [String(defs.get_def("skills", skill).label).to_lower(), String(defs.get_def("skills", skill).label).to_lower(), String(defs.get_def("skills", skill).label).to_lower()]
	var st := station_of(defs, item)
	if st != "":
		var found := false
		var unlit := false
		for s in world.structures:
			var sd: Dictionary = defs.get_def("structures", s.type)
			if st in sd.get("station_tags", NO_LIST) and e.pos != null and Lazy.l("res://sim/systems/fire.gd").touches(defs, s, e.pos):
				if sd.has("burns") and not Lazy.l("res://sim/systems/fire.gd").lit(s):
					unlit = true
				else:
					found = true
					break
		if not found:
			return "The %s is out: light it first." % Work._station_words(defs, st) if unlit else "Taken apart beside %s." % Work._a(Work._station_words(defs, st))
	return ""


## Game seconds taking one apart takes `e` now.
static func seconds(defs, e, item: String) -> int:
	var Body = Lazy.l("res://sim/systems/body.gd")
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var pace: float = Needs.work_capacity(defs, e) * Body.speed(defs, e, skill_of(defs, item))
	return maxi(60, roundi(minutes(defs, item) * 60.0 / maxf(pace, 0.05)))


## Starts taking one apart. "" when begun. 0.72: a plan or scroll by its key (`plan`).
static func begin(world, defs, e, item: String, plan := "") -> String:
	if is_writing(defs, item) or plan != "":
		var wy := writing_refusal(world, defs, e, item, plan)
		if wy != "":
			return wy
		e.action = {"type": "unmake", "item": item, "plan": plan, "since": world.time, "until": world.time + writing_seconds(defs, e)}
		return ""
	var why := refusal(world, defs, e, item)
	if why != "":
		return why
	e.action = {"type": "unmake", "item": item, "since": world.time, "until": world.time + seconds(defs, e, item)}
	return ""


## Each step (Sim): at its end, the thing comes apart.
static func tick(world, defs, e) -> void:
	var a: Dictionary = e.action
	if world.time < int(a.get("until", 0)):
		return
	var item := String(a.get("item", ""))
	if a.has("plan"):   # 0.72: a plan or scroll, one copy (never on through the stack: each is worth more whole)
		var key := String(a.plan)
		var wy := writing_refusal(world, defs, e, item, key)
		e.action = null
		if wy != "":
			world.record("work_stopped", [e.id], {"process": "", "done": 0, "why": wy})
			return
		var src: Array = e.inventory if Inventory.count_plan(e.inventory, item, key) > 0 else _plan_shelf(world, defs, e, item, key).storage
		complete_writing(world, defs, e, item, key, src, e.inventory if src == e.inventory else src)
		return
	var why := refusal(world, defs, e, item)
	if why != "":
		world.record("work_stopped", [e.id], {"process": making(defs, item), "done": 0, "why": why})
		e.action = null
		return
	e.action = null
	var from: Array = e.inventory if Inventory.count(e.inventory, item) > 0 else _shelf(world, defs, e, item).storage
	var shelf = Lazy.l("res://sim/systems/work.gd").home_store_beside(world, defs, e)
	complete(world, defs, e, item, from, e.inventory, shelf.storage if shelf != null else null)
	# 0.68.1 (the designer: "taking apart a whole stack"): it goes on through the stack, one after
	# another as a craft's rounds do, until none is left (never what is worn or in hand) or it can't
	if bool(a.get("repeat", true)) and more(world, defs, e, item) and refusal(world, defs, e, item) == "":
		begin(world, defs, e, item)


## 0.68.1: whether another `item` is there to take apart after this one: the pack's beyond what is
## worn or in hand (the last jerkin worn stays on), else the home store beside.
static func more(world, defs, e, item: String) -> bool:
	var keep := 0
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	var on: Dictionary = Needs.worn(defs, e)
	for slot in on:
		if slot != "" and String(on[slot]) == item:
			keep += 1
	for kind in ["melee", "ranged"]:
		if String(Arms.hand(defs, e, kind).get("item", "")) == item:
			keep += 1
	if String(Arms.shield(defs, e).get("item", "")) == item:
		keep += 1
	if Inventory.count(e.inventory, item) > keep:
		return true
	return Inventory.count(e.inventory, item) == 0 and _shelf(world, defs, e, item) != null


## One `item` from `from` taken apart by `e`: its parts into `into` (what won't fit `e`'s pack
## onto `spill`, if given), the ledger kept, the skill practised, event `took_apart`.
## Returns {item: n} of what came back.
static func complete(world, defs, e, item: String, from: Array, into: Array, spill = null) -> Dictionary:
	var got := Inventory.take(from, item, 1)
	if int(got.qty) <= 0:
		return {}
	world.ledger_change(item, -1)
	var q: int = int(got.parts[0][0]) if not got.parts.is_empty() else 0
	var back := {}
	for r in returns(defs, e, item, q):
		var x: float = r[1]
		var n := int(floor(x))
		if world.rng.randf() < x - n:
			n += 1
		if n <= 0:
			continue
		Inventory.add(into, String(r[0]), n)
		world.ledger_change(String(r[0]), n)
		back[String(r[0])] = int(back.get(String(r[0]), 0)) + n
	if spill != null and into == e.inventory:
		var limit: float = Inventory.carry_limit(defs, e)
		for k in back:
			while Inventory.weight(defs, e.inventory) > limit + 1e-6 and Inventory.count(e.inventory, k) > 0:
				if int(Inventory.move(e.inventory, spill, k, 1).qty) <= 0:
					break
	Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, skill_of(defs, item), minutes(defs, item) / 60.0)
	if skill_of(defs, item) != CRAFTING:   # 0.69.1 (playtest: "deconstructing gives a little crafting XP"): a forged thing's too
		Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, CRAFTING, minutes(defs, item) / 60.0 * CRAFTING_SHARE)
	var data := {"item": item, "got": back}
	if q > 0:
		data["q"] = q
	world.record("took_apart", [e.id], data)
	# 0.68 (round E: "taking an item apart gives a chance to learn how it's made"): 10% + 1% a level
	# of the making's skill (to 40%), a little likelier with each try (systems/knowledge.gd)
	Lazy.l("res://sim/systems/knowledge.gd").try_apart(world, defs, e, "process:" + making(defs, item), skill_of(defs, item))
	return back


static func progress(world, e) -> float:
	var a = e.action
	if a == null or String(a.get("type", "")) != "unmake":
		return -1.0
	return clampf(float(world.time - int(a.since)) / maxf(1.0, float(int(a.until) - int(a.since))), 0.0, 1.0)


# --- villagers ---------------------------------------------------------------------------------

## The household's spare thing whose parts are wanted, and who of `workers` would take it apart:
## {item, store (a structure; null when carried), who} or {}. More than SPARE_KEEP of it in
## the stores at home (and, for one worker, as a spare in their own pack: Arms.spare), some
## input short at home (fewer than WANT_BELOW), the station at home if one is needed, and a
## worker who knows the making's skill (the one with most of it).
static func pick(world, defs, area: Rect2i, workers: Array, home := "") -> Dictionary:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var stores: Array = Places.stores(world, defs, area)
	if stores.is_empty():
		return NONE
	var counts := {}
	var have := {}
	making(defs, "")   # (0.49, speed: the table of what can be taken apart, read here directly: can_be is making's != "")
	var mk: Dictionary = _making
	for s in stores:
		for st in s.storage:
			have[st.item] = int(have.get(st.item, 0)) + int(st.qty)
			if String(mk.get(String(st.item), "")) != "":
				counts[st.item] = int(counts.get(st.item, 0)) + int(st.qty)
	var carried := {}
	if workers.size() == 1:
		for sp in Lazy.l("res://sim/systems/arms.gd").spare(defs, workers[0]):
			if can_be(defs, String(sp[0])):
				carried[sp[0]] = int(sp[1])
				counts[sp[0]] = int(counts.get(sp[0], 0)) + int(sp[1])
	if counts.is_empty():
		return _pick_writing(world, defs, stores, have, workers, home)
	var keys := counts.keys()
	keys.sort()
	var Work = Lazy.l("res://sim/systems/work.gd")
	for item in keys:
		if int(counts[item]) <= SPARE_KEEP:
			continue
		var wanted := false
		for inp in defs.get_def("processes", making(defs, item)).inputs:
			if int(have.get(inp.item, 0)) < WANT_BELOW:
				wanted = true
		if not wanted:
			continue
		var st := station_of(defs, item)
		if st != "" and Places.station_in(world, defs, area, st) == null:
			continue
		var skill := skill_of(defs, item)
		var who = null
		for m in workers:
			if Work.knows_skill(defs, m, skill) and (who == null or float(m.skills.get(skill, 0.0)) > float(who.skills.get(skill, 0.0))):
				who = m
		if who == null:
			continue
		if carried.has(item):
			return {"item": String(item), "store": null, "who": who}
		for s in stores:
			if Inventory.count(s.storage, item) > 0:
				return {"item": String(item), "store": s, "who": who}
	return _pick_writing(world, defs, stores, have, workers, home)


## 0.72: a plan the household has copies to spare of: more than SPARE_KEEP copies in its stores of
## something one of them knows already, while paper is short at home (fewer than WANT_BELOW) and
## someone of the household writes. {item, plan, store, who} (who: the best at calligraphy of
## `workers`) or {}.
static func _pick_writing(world, defs, stores: Array, have: Dictionary, workers: Array, home: String) -> Dictionary:
	if workers.is_empty() or int(have.get(PAPER, 0)) >= WANT_BELOW:
		return NONE
	var C = Lazy.l(CALLIGRAPHY)
	var C_ITEM: String = C.ITEM
	if int(have.get(C_ITEM, 0)) <= SPARE_KEEP or not is_writing(defs, C_ITEM):
		return NONE
	var folk: Array = Lazy.l("res://sim/systems/places.gd").members(world, home) if home != "" else workers
	if not folk.any(func(o): return float(o.skills.get(C.SKILL, 0.0)) >= PAPER_WRITER):
		return NONE
	var copies := {}
	for st in stores:
		for stk in st.storage:
			if String(stk.item) == C_ITEM:
				var k := Inventory.plan_of(stk)
				copies[k] = int(copies.get(k, 0)) + int(stk.qty)
	var keys := copies.keys()
	keys.sort()
	for key in keys:
		if int(copies[key]) <= SPARE_KEEP or String(key) == "" or not folk.any(func(o): return C.knows(world, defs, o, String(key))):
			continue
		var who = null
		for m in workers:
			if who == null or float(m.skills.get(C.SKILL, 0.0)) > float(who.skills.get(C.SKILL, 0.0)):
				who = m
		for st in stores:
			if Inventory.count_plan(st.storage, C_ITEM, String(key)) > 0:
				return {"item": C_ITEM, "plan": String(key), "store": st, "who": who}
	return NONE


## Whether a household may take its things apart (never the player's: theirs to keep or not).
static func _theirs(world, home: String) -> bool:
	var pc = world.pc_entity()
	return home != "" and not Lazy.l("res://sim/systems/places.gd").is_group_home(home) and (pc == null or Lazy.l("res://sim/systems/places.gd").home_id(world, pc) != home)


## AI goal `take_apart` (both tiers): {item, store id (-1: carried)} or {}.
static func job(world, defs, e) -> Dictionary:
	if e.id == world.pc:
		return NONE
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: String = Places.home_id(world, e)
	if not _theirs(world, home):
		return NONE
	var p := pick(world, defs, Places.area(world, home), [e], home)
	if p.is_empty():
		return NONE
	var j := {"item": String(p.item), "store": int(p.store.id) if p.store != null else -1}
	if p.has("plan"):
		j["plan"] = String(p.plan)   # 0.72: a spare plan copy
	return j


## Away from the player (the hourly tier's arm): taken apart at once, from the store into it
## (or from the pack, into it).
static func act_away(world, defs, e, j: Dictionary) -> void:
	var item := String(j.get("item", ""))
	if j.has("plan"):   # 0.72: a spare plan copy, from the store into it
		for s in world.structures:
			if int(s.id) == int(j.get("store", -1)) and Inventory.count_plan(s.storage, item, String(j.plan)) > 0:
				complete_writing(world, defs, e, item, String(j.plan), s.storage, s.storage)
				return
		return
	if int(j.get("store", -1)) < 0:
		if Inventory.count(e.inventory, item) > 0:
			complete(world, defs, e, item, e.inventory, e.inventory)
		return
	for s in world.structures:
		if int(s.id) == int(j.store) and Inventory.count(s.storage, item) > 0:
			_shelve(world, defs, e, s, complete(world, defs, e, item, s.storage, s.storage))
			return


## The day step (Chronicle._settlement_day): one spare thing taken apart a day by the household,
## if its parts are wanted. Returns the item taken apart, or "".
static func household_day(world, defs, place: Dictionary, members: Array) -> String:
	if members.is_empty() or not _theirs(world, String(place.id)):
		return ""
	var p := pick(world, defs, place.area, members, String(place.id))
	if p.is_empty() or p.store == null:
		return ""
	if p.has("plan"):   # 0.72: a spare plan copy
		complete_writing(world, defs, p.who, String(p.item), String(p.plan), p.store.storage, p.store.storage)
		return String(p.item)
	_shelve(world, defs, p.who, p.store, complete(world, defs, p.who, String(p.item), p.store.storage, p.store.storage))
	return String(p.item)


## 0.87 (found by check_decay047: a stone hoe kept in Brackenford's granary, which takes field tools,
## was taken apart there and left its stone in a granary that takes no stone): parts the store they
## came back into doesn't take move to a store at home that does (Places.store_for), else into the
## worker's pack. A move: the ledger stands.
static func _shelve(world, defs, e, store: Dictionary, back: Dictionary) -> void:
	var Places = Lazy.l("res://sim/systems/places.gd")
	for k in back:
		if Places.accepts(defs, store, String(k)):
			continue
		var n := Inventory.count(store.storage, String(k))
		if n <= 0:
			continue
		var to = Places.store_for(world, defs, e, Places.home_area(world, e), String(k))
		Inventory.move(store.storage, to.storage if to != null else e.inventory, String(k), n)
