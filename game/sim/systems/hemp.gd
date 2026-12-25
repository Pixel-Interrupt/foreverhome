extends RefCounted
## Hemp: retting in water (0.68; the designer's round D: "PAPER: HEMP, a new crop. Sown in
## spring, cut in late summer, retted in water, beaten to pulp, formed on a frame. Its fibre also
## makes rope").
##
## The crop, the beating, the forming and the rope are data (crops.json `hemp`,
## data/processes/hemp.json: `sow_hemp`, `beat_hemp`, `form_paper`, `break_hemp`, rope). What
## takes days is the retting, here:
##  - Laying (command `ret {qty}`): hemp stalks from the pack laid in an open water tile beside
##    you (a stream or a mere first, else reeds or a ford: `water_beside`), weighted down: a
##    `hemp_soak` structure on that tile (`soak`, `loose`: nobody's store, gone when empty),
##    `laid` (when) and `by` (whose) on it, the stalks in its storage (a move, no ledger).
##  - Retting (`settle`, at the day's turn and whenever it is lifted): `RET_DAYS` by the season it
##    went in (warm water rets quicker), then the stalks are retted hemp (through the ledger);
##    ROT_DAYS more and it has rotted away (the ledger; event `hemp_rotted`, the soak gone).
##  - Lifting (command `lift_hemp {structure}`): beside it, all of it into the pack (retted or,
##    taken out early, stalks still); the soak goes.
##  - Villagers (every tier): a household with BATCH stalks or more at home and nothing in the
##    water lays them at the water nearest home (`water_for`, within WATER_WITHIN); a soak of
##    theirs that has retted is lifted and brought home (AI goal `ret_hemp`: the bubble walks and
##    acts through Commands; the hourly tier and the day step do it at once). Beating, forming
##    and ink are home crafts (`villagers_keep`, `kept_for: calligraphy`).

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const SOAK := "hemp_soak"
const STALKS := "hemp_stalks"
const RETTED := "retted_hemp"
const RET_DAYS := {"spring": 5, "summer": 4, "autumn": 6, "winter": 10}
const ROT_DAYS := 8
const MOST := 40               # a soak holds one stack of stalks
const BATCH := 6               # villagers lay no fewer than this
const GOAL := "ret_hemp"
const SCORE := 0.3             # days in the water: above raising a building (0.29), below putting away (0.32)
const WATER_WITHIN := 40
const NONE := {}
const NO_LIST := []


static func is_soak(defs, s: Dictionary) -> bool:
	return bool(defs.get_def("structures", String(s.get("type", ""))).get("soak", false))


static func days_for(world, defs, laid: int) -> int:
	return int(RET_DAYS.get(Clock.season(laid, defs.config.calendar), 5))


static func ready_at(world, defs, s: Dictionary) -> int:
	return int(s.get("laid", world.time)) + days_for(world, defs, int(s.get("laid", world.time))) * Clock.DAY


static func rots_at(world, defs, s: Dictionary) -> int:
	return ready_at(world, defs, s) + ROT_DAYS * Clock.DAY


static func soaks(world, defs) -> Array:
	return world.structures.filter(func(s): return is_soak(defs, s))


## An open water tile beside `pos` with nothing on it: still water first (a stream, a mere), then
## the walkable kinds (reeds, a ford). (-1, -1) if none.
static func water_beside(world, defs, pos: Vector2i) -> Vector2i:
	var walkable := Vector2i(-1, -1)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var p := pos + Vector2i(dx, dy)
			if (dx == 0 and dy == 0) or not world.map.in_bounds(p) or not world.map.has_tag(p, "water"):
				continue
			if world.structure_at(p) != null:
				continue
			if not world.map.walkable(p):
				return p
			if walkable.x < 0:
				walkable = p
	return walkable


## The soaks touching `pos` (beside or under).
static func soaks_beside(world, defs, pos: Vector2i) -> Array:
	var out := []
	for s in world.structures:
		if is_soak(defs, s) and absi(int(s.pos[0]) - pos.x) <= 1 and absi(int(s.pos[1]) - pos.y) <= 1:
			out.append(s)
	return out


static func lay_refusal(world, defs, e, qty: int) -> String:
	if e.pos == null:
		return "Nowhere to lay it."
	if Inventory.count(e.inventory, STALKS) < 1:
		return "You have no hemp stalks to ret."
	if qty < 1:
		return "How many?"
	if Lazy.l("res://sim/systems/rafts.gd").aboard(e):
		return "Not from the raft: step off it first."
	if water_beside(world, defs, e.pos).x < 0:
		return "Stand beside open water: a stream, a pond or the reeds."
	if e.action != null and e.action.type == "sleep":
		return "%s is asleep." % e.name
	return ""


## Command `ret {qty}`: up to `qty` (MOST at most) stalks laid in the water beside `e`.
static func lay(world, defs, e, qty: int) -> String:
	var why := lay_refusal(world, defs, e, qty)
	if why != "":
		return why
	var n := mini(mini(qty, MOST), Inventory.count(e.inventory, STALKS))
	var at := water_beside(world, defs, e.pos)
	var s: Dictionary = world.add_structure(defs, SOAK, at)
	s["laid"] = world.time
	s["by"] = int(e.id)
	Inventory.move(e.inventory, s.storage, STALKS, n)
	world.record("hemp_laid", [e.id], {"n": n, "x": at.x, "y": at.y, "days": days_for(world, defs, world.time)})
	return ""


## A soak's stalks retted at their time, or rotted away past it (the ledger). True if it is gone.
static func settle(world, defs, s: Dictionary) -> bool:
	var n_st := Inventory.count(s.storage, STALKS)
	if n_st > 0 and world.time >= ready_at(world, defs, s):
		var got := Inventory.take(s.storage, STALKS, n_st)
		world.ledger_change(STALKS, -int(got.qty))
		Inventory.add(s.storage, RETTED, int(got.qty))
		world.ledger_change(RETTED, int(got.qty))
	var n_r := Inventory.count(s.storage, RETTED)
	if world.time >= rots_at(world, defs, s):
		for st in s.storage.duplicate():
			world.ledger_change(String(st.item), -int(st.qty))
		s.storage.clear()
		if n_r > 0:
			world.record("hemp_rotted", [int(s.get("by", -1))] if world.entities.has(int(s.get("by", -1))) else [], {"n": n_r, "x": int(s.pos[0]), "y": int(s.pos[1])})
		world.structures.erase(s)
		world.index_structures(defs)
		return true
	return false


## At the day's turn (live and the day step): every soak settled.
static func day(world, defs) -> void:
	for s in soaks(world, defs):
		settle(world, defs, s)


static func lift_refusal(world, defs, e, s) -> String:
	if s == null or not is_soak(defs, s):
		return "There's no hemp in the water here."
	if e.pos == null or absi(int(s.pos[0]) - e.pos.x) > 1 or absi(int(s.pos[1]) - e.pos.y) > 1:
		return "Stand beside it."
	if e.action != null and e.action.type == "sleep":
		return "%s is asleep." % e.name
	return ""


## Command `lift_hemp {structure}`: everything in the soak into `e`'s pack; the soak goes.
static func lift(world, defs, e, sid: int) -> String:
	var s = null
	for st in world.structures:
		if int(st.id) == sid:
			s = st
	var why := lift_refusal(world, defs, e, s)
	if why != "":
		return why
	if settle(world, defs, s):
		return "It has rotted away in the water."
	var n_r := Inventory.count(s.storage, RETTED)
	var n_s := Inventory.count(s.storage, STALKS)
	for item in [RETTED, STALKS]:
		Inventory.move(s.storage, e.inventory, item, Inventory.count(s.storage, item))
	Lazy.l("res://sim/core/commands.gd").clear_empty_piles(world, defs)
	world.record("hemp_lifted", [e.id], {"retted": n_r, "stalks": n_s})
	return ""


## The words for a soak: how long until it is retted, or that it is ready, and when it rots.
static func state(world, defs, s: Dictionary) -> Dictionary:
	var retted: bool = Inventory.count(s.storage, RETTED) > 0 or world.time >= ready_at(world, defs, s)
	var n := Inventory.count(s.storage, RETTED) + Inventory.count(s.storage, STALKS)
	return {"n": n, "ready": retted, "hours": maxi(0, (ready_at(world, defs, s) - world.time) / Clock.HOUR),
			"rots_hours": maxi(0, (rots_at(world, defs, s) - world.time) / Clock.HOUR), "by": int(s.get("by", -1))}


# --- villagers ------------------------------------------------------------------------------------

static var _water := {}   # "<map id>|<home rect>" -> the water tile used for retting (map-derived)

## The open water nearest the middle of `home` (within WATER_WITHIN), and a walkable tile beside
## it: [water, bank], or [] if none. Map-derived, kept.
static func water_for(world, defs, home: Rect2i) -> Array:
	var key := "%s|%s" % [world.map_id, str(home)]
	if _water.has(key):
		return _water[key]
	var c := home.position + home.size / 2
	var out := []
	for r in range(1, WATER_WITHIN + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := c + Vector2i(dx, dy)
				if not world.map.in_bounds(p) or not world.map.has_tag(p, "water"):
					continue
				for b in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
					var bank: Vector2i = p + b
					if world.map.in_bounds(bank) and world.map.walkable(bank) and not world.map.has_tag(bank, "water"):
						out = [p, bank]
						break
				if not out.is_empty():
					break
			if not out.is_empty():
				break
		if not out.is_empty():
			break
	_water[key] = out
	return out


static func _theirs(world, s: Dictionary, folk_ids: Dictionary) -> bool:
	return folk_ids.has(int(s.get("by", -1)))


## Priorities' "hemp" for a home: {u, lift: soak id} for a soak of theirs that has retted (or will
## have by now), else {u, lay: n} with BATCH or more stalks at home and in packs and nothing of
## theirs in the water; else {}.
static func want(world, defs, home: Rect2i, people: Array, stacks: Array) -> Dictionary:
	if home.size == Vector2i.ZERO or not defs.has("structures", SOAK):
		return NONE
	var folk := people.filter(func(o): return o.id != world.pc)
	if folk.is_empty():
		return NONE
	var ids := {}
	for o in people:
		ids[int(o.id)] = true
	var in_water := false
	for s in soaks(world, defs):
		if not _theirs(world, s, ids):
			continue
		in_water = true
		if Inventory.count(s.storage, RETTED) > 0 or world.time >= ready_at(world, defs, s):
			return {"u": 0.6, "lift": int(s.id)}
	if in_water:
		return NONE
	var n := Inventory.count(stacks, STALKS)
	for o in folk:
		n += Inventory.count(o.inventory, STALKS)
	if n < BATCH or water_for(world, defs, home).is_empty():
		return NONE
	return {"u": clampf(float(n) / float(MOST), 0.2, 1.0), "lay": mini(n, MOST)}


static func score(pri: Dictionary) -> float:
	return SCORE + 0.05 * float(pri.get("hemp", NONE).get("u", 0.0))


## The AI's job for `e` (not the player), from the household's want.
static func job(world, defs, e, pri: Dictionary) -> Dictionary:
	if e.id == world.pc or e.in_break or not pri.has("hemp"):
		return NONE
	return pri.hemp


## The bubble: to the water (or the soak), and the laying or lifting through Commands.
static func act(world, defs, e, j: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var home: Rect2i = Places.home_area(world, e)
	if j.has("lift"):
		var s = null
		for st in world.structures:
			if int(st.id) == int(j.lift):
				s = st
		if s == null:
			AI._bench(world, e, GOAL)
			return
		var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if absi(at.x - e.pos.x) > 1 or absi(at.y - e.pos.y) > 1:
			var bank := Places.free_beside(world, Rect2i(at, Vector2i.ONE), e.pos)
			if bank.x < 0 or not AI._walk(world, defs, e, bank):
				AI._bench(world, e, GOAL)
			return
		if AI._do(world, defs, e, {"type": "lift_hemp", "structure": int(s.id)}) != "":
			AI._bench(world, e, GOAL)
		return
	var n := int(j.get("lay", 0))
	if Inventory.count(e.inventory, STALKS) < mini(n, BATCH):
		if not AI._fetch_home(world, defs, e, home, null, STALKS, n - Inventory.count(e.inventory, STALKS)):
			AI._bench(world, e, GOAL)
		return
	if water_beside(world, defs, e.pos).x < 0:
		var w := water_for(world, defs, home)
		if w.is_empty() or not AI._walk(world, defs, e, w[1]):
			AI._bench(world, e, GOAL)
		return
	if AI._do(world, defs, e, {"type": "ret", "qty": Inventory.count(e.inventory, STALKS)}) != "":
		AI._bench(world, e, GOAL)


## Away (the hourly tier, the day step, tier 3): the laying or the lifting at once, from and to
## the stores at home. Hours used (1, or 0 for nothing done).
static func do_away(world, defs, e, j: Dictionary) -> float:
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return 0.0
	if j.has("lift"):
		for s in world.structures.duplicate():
			if int(s.id) == int(j.lift) and is_soak(defs, s):
				if settle(world, defs, s):
					return 1.0
				for item in [RETTED, STALKS]:
					var n := Inventory.count(s.storage, item)
					if n > 0:
						var into = Places.store_for(world, defs, e, home, item)
						Inventory.move(s.storage, (into.storage if into != null else e.inventory), item, n)
				Lazy.l("res://sim/core/commands.gd").clear_empty_piles(world, defs)
				world.record("hemp_lifted", [e.id], {"retted": 1})
				return 1.0
		return 0.0
	var w := water_for(world, defs, home)
	if w.is_empty() or world.structure_at(w[0]) != null:
		return 0.0
	var want_n := int(j.get("lay", 0))
	var mine := Inventory.take(e.inventory, STALKS, want_n)
	var more := Places.take_at(world, defs, home, STALKS, want_n - int(mine.qty))
	var n := int(mine.qty) + int(more.qty)
	if n <= 0:
		return 0.0
	var s: Dictionary = world.add_structure(defs, SOAK, w[0])
	s["laid"] = world.time
	s["by"] = int(e.id)
	Inventory.give(s.storage, STALKS, mine)
	Inventory.give(s.storage, STALKS, more)
	world.record("hemp_laid", [e.id], {"n": n, "x": int(w[0].x), "y": int(w[0].y), "days": days_for(world, defs, world.time)})
	return 1.0


static func act_away(world, defs, e, j: Dictionary) -> void:
	do_away(world, defs, e, j)


## The day step (Chronicle._member_work): one laying or lifting a day for the household.
static func member_day(world, defs, e, home: Rect2i, hours: float) -> float:
	if hours < 1.0 or e.id == world.pc:
		return 0.0
	var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
	var j := job(world, defs, e, pri)
	if j.is_empty():
		return 0.0
	return do_away(world, defs, e, j)
