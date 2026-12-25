extends RefCounted
## Members prepare for the band's type (0.92; the designer: "Members prepare for the band's type: food
## for explore, weapons and armour for patrol, etc."). As a band sets out (Trip.set_out, after
## Sally.start has put armour on and a draught in the pack: Clothes.arm_up, Remedies.kit_up), each
## villager of it at home draws kit from the stores there by what the trip is (`pack`):
##  - **Food for the days out**, every kind: the walk there and back at their own pace plus the time
##    there (`STAY_HOURS`), a day's eating a day (Raids.per_day_food), less the food they carry; never
##    more than `MOST_DAYS` (Trip.MOST_DAYS). A trip under `FOOD_FROM_HOURS` takes none. Beyond a gate
##    only the road to it (abroad the far place puts them up). What keeps longest is taken first.
##  - **Fighting trips** (raid, patrol): what they'd fight with from the stores (Arms.want, from the
##    store only: a better weapon, a shield, a cap; two pieces at most), as the weekly gear look does.
##  - **Gathering trips**: the tool each of the trip's works can't be done without or goes quicker
##    with (Tools.helping: a snare for the hunt, a rod for the fishing, a knife), one each, and for
##    the hunt a bow or a sling when they carry nothing to shoot with (Arms.ranged_order).
##  - **Overnight** (0.94, the designer's parity audit): a trip of `OVERNIGHT_HOURS` or more, or beyond
##    a gate, and not one that presses on through the night (`NO_TENT`), takes a tent from home for
##    anyone carrying none: the band's camp at nightfall (Orders' npc_choice) pitches what they carry.
##  - **Explore**: food, and a light for the dark of a ruin (the first `light` item in the stores).
## The caps (a band never strips a village bare): food leaves `KEEP_DAYS` days a head for whoever
## stays at home; a weapon is taken only while one more stays in the stores for home (the head's,
## or whoever is left: `_weapons_in` > 1), unless nobody stays. The player's household draws by the
## same rule; the player's own pack is theirs to fill (as every kit rule has it). 0.92.1: the player
## is offered the same draw, never given it (`offer`, `take`: the Band sheet's "Take kit from home").
## What each drew is kept on them as `ai.trip_kit` {item: n} (whole numbers; Band Status shows it),
## gone with the trip (Trip.on_end). The goods are a move, the ledger untouched; they come home in
## the pack and are put away as anything is, or are eaten, broken or lost on the way.
## Cost: once per member as the band sets out (a read of the home's stores). No world.rng.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const KEY := "trip_kit"
const KEEP_DAYS := 7.0            # food left at home a head for those staying
const MOST_DAYS := 4.0            # never packs for longer than a trip may be out (Trip.MOST_DAYS)
const FOOD_FROM_HOURS := 6.0      # a trip shorter than this takes no food
const STAY_HOURS := {"raid": 4.0, "trade": 2.0, "hunt": 4.0, "forage": 4.0, "fish": 4.0, "patrol": 2.0, "explore": 3.0, "prospect": 3.0}
const FIGHTS := ["raid", "patrol"]
const OVERNIGHT_HOURS := 12.0     # 0.94: a trip this long (or beyond a gate) sleeps out: a tent from home
const NO_TENT := ["raid", "defend"]   # those press on through the night (Orders.NPC_PRESS_ON)
const TENT := "tent"
const NONE := {}
const NO_LIST := []


## The hours a trip of kind `k` to (x, y) takes `e`: there and back at their pace and the stay
## (a far one: only to the gate).
static func hours_out(world, defs, e, k: String, at: Vector2i, far: bool) -> float:
	if e == null or e.pos == null or at.x < 0:
		return 0.0
	var tph: float = maxf(1.0, float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e)))
	var d := float(Lazy.l("res://sim/systems/combat.gd").dist(e.pos, at))
	return (d / tph) * (1.0 if far else 2.0) + (0.0 if far else float(STAY_HOURS.get(k, 2.0)))


## Each villager of `people` (the band setting out: the leader first) draws their kit for trip `tr`.
## (0.92.1: never the player: theirs is offered, `take`.)
static func pack(world, defs, tr: Dictionary, people: Array) -> void:
	var going := {}
	for m in people:
		if m != null:
			going[int(m.id)] = true
	for e in people:
		if e == null or e.id == world.pc:
			continue
		var got := draw(world, defs, tr, e, going)
		if not got.is_empty():
			e.ai[KEY] = got


## One person's draw for trip `tr` (`going` the ids of the band), the goods moved into their pack:
## what they took ({} nothing). The rule above, the same for a villager and the player.
static func draw(world, defs, tr: Dictionary, e, going: Dictionary) -> Dictionary:
	var got := {}
	if e == null or not e.alive or e.kind != "person" or not world.arena.is_empty():
		return got
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return got
	var area: Rect2i = Places.area(world, home)
	if e.pos == null or not Places.on_outskirts(world, area, e.pos):
		return got   # (only from home: someone already out takes nothing)
	var k := String(tr.get("k", ""))
	var at := Vector2i(int(tr.get("x", -1)), int(tr.get("y", -1)))
	var staying := 0
	for o in Places.members(world, home):
		if not going.has(int(o.id)):
			staying += 1
	_food(world, defs, e, area, staying, hours_out(world, defs, e, k, at, tr.has("far")), got)
	if k in FIGHTS:
		_arms(world, defs, e, area, staying, got)
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	if Trip.gathers(k):
		_tools(world, defs, e, area, Trip.GATHERS.get(k, NO_LIST), got)
		if k == "hunt":
			_bow(world, defs, e, area, staying, got)
	if k == "explore":
		_light(world, defs, e, area, got)
	if k == "prospect":   # 0.96: a pickaxe, to dig at a find (systems/prospect.gd)
		_tools(world, defs, e, area, ["mine_ore"], got, true)
	_tent(world, defs, e, area, k, hours_out(world, defs, e, k, at, tr.has("far")), tr.has("far"), got)
	return got


# --- 0.92.1: the player's kit, offered (the designer: "kit for the player is offered, never automatic")
# The Band sheet has a row "Take kit from home" while the player's band gathers, and once it is out
# while they are still at home: what the same rule would draw for them (`offer`), taken with one tap
# (command take_kit, `take`). Once, kept on them as a villager's is (`ai.trip_kit`), gone with the trip.

## Why the player can't take kit now ("" they can).
static func refusal(world, defs, e) -> String:
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	var g = Trip.band_of(world, e)
	if g == null:
		return "You have no band."
	var stage := String(Trip.state(g).get("stage", ""))
	if not stage in ["set", "out"]:
		return "The band is away."
	if e.ai.has(KEY):
		return "You took your kit."
	if not world.arena.is_empty():
		return "Not in the arena."
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return "No stores at home."
	if e.pos == null or not Places.on_outskirts(world, Places.area(world, home), e.pos):
		return "Away from home."
	return ""


## What `take` would draw for `e` now ({} nothing to spare, or not now): the draw run and put back.
static func offer(world, defs, e) -> Dictionary:
	if refusal(world, defs, e) != "":
		return NONE
	var area: Rect2i = Places.area(world, Places.home_id(world, e))
	var kept := []
	for s in Places.stores(world, defs, area):
		kept.append([s, s.storage.duplicate(true)])
	var inv: Array = e.inventory.duplicate(true)
	var got := _draw_for(world, defs, e)
	for k in kept:   # (put back in place: the same arrays, whoever holds them)
		k[0].storage.clear()
		k[0].storage.append_array(k[1])
	e.inventory.clear()
	e.inventory.append_array(inv)
	return got


## The player takes their kit for the band's trip: "" done (the goods in their pack), else why not.
static func take(world, defs, e) -> String:
	var why := refusal(world, defs, e)
	if why != "":
		return why
	var got := _draw_for(world, defs, e)
	if got.is_empty():
		return "Home has nothing to spare for the trip."
	e.ai[KEY] = got
	return ""


static func _draw_for(world, defs, e) -> Dictionary:
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	var g = Trip.band_of(world, e)
	var going := {}
	for m in Trip.people(world, g):
		going[int(m.id)] = true
	going[int(e.id)] = true
	return draw(world, defs, Trip.state(g), e, going)


## What `e` drew for the trip ({} none).
static func of(e) -> Dictionary:
	return e.ai.get(KEY, NONE) if e != null else NONE


static func _take(world, defs, e, area: Rect2i, item: String, n: int, got: Dictionary) -> int:
	n = mini(n, Inventory.room_for(defs, e, item))
	if n <= 0:
		return 0
	var t: int = Places.fetch_at(world, defs, area, item, n, e.inventory, null, Inventory.BEST)
	if t > 0:
		got[item] = int(got.get(item, 0)) + t
	return t


## Food for the days out, the longest-keeping first, never below KEEP_DAYS a head for those staying.
static func _food(world, defs, e, area: Rect2i, staying: int, hours: float, got: Dictionary) -> void:
	if hours < FOOD_FROM_HOURS:
		return
	var per_day: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
	var need: float = per_day * minf(MOST_DAYS, hours / 24.0)
	for st in e.inventory:
		need -= float(defs.get_def("items", String(st.item)).get("properties", NONE).get("nutrition", 0.0)) * int(st.qty)
	if need <= 0.0:
		return
	var spare: float = Places.food_at(world, defs, area) - float(staying) * per_day * KEEP_DAYS
	if spare <= 0.0:
		return
	var foods := []
	for st in Places.stock(world, defs, area):
		var d: Dictionary = defs.get_def("items", String(st.item))
		var nut := float(d.get("properties", NONE).get("nutrition", 0.0))
		if nut <= 0.0 or String(st.item) in foods or "seed" in d.get("tags", NO_LIST) or String(st.item).ends_with("_seed"):
			continue
		foods.append(String(st.item))
	foods.sort_custom(func(a, b):
		var ka := _keeps(defs, a)
		var kb := _keeps(defs, b)
		return ka > kb if ka != kb else a < b)
	for item in foods:
		if need <= 0.0 or spare <= 0.0:
			break
		var nut := float(defs.get_def("items", item).properties.nutrition)
		var n := int(ceil(minf(need, spare) / nut))
		var t := _take(world, defs, e, area, item, n, got)
		need -= t * nut
		spare -= t * nut


## How long an item keeps (hours; never spoiling: a great many).
static func _keeps(defs, item: String) -> float:
	var sp = defs.get_def("items", item).get("spoilage", null)
	if not sp is Dictionary:
		return 1.0e9
	return float(sp.get("fresh_for_hours", 1.0e9))


## How many weapons the stores at home hold.
static func _weapons_in(stacks: Array, defs) -> int:
	var n := 0
	for st in stacks:
		if defs.get_def("items", String(st.item)).has("weapon"):
			n += int(st.qty)
	return n


## A fighting trip: what they'd fight with or wear from the stores (Arms.want from the store), two
## pieces at most; a weapon only while another stays for home.
static func _arms(world, defs, e, area: Rect2i, staying: int, got: Dictionary) -> void:
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	for i in 2:
		var stock: Array = Places.stock(world, defs, area)
		var w: Dictionary = Arms.want(defs, e, stock)
		if w.is_empty() or String(w.get("pid", "")) != "":
			return
		var item := String(w.item)
		if defs.get_def("items", item).has("weapon") and staying > 0 and _weapons_in(stock, defs) <= 1:
			return   # (the last weapon stays for home)
		if _take(world, defs, e, area, item, 1, got) <= 0:
			return


## A gathering trip: for each of its works, the best tool for it in the stores that they don't carry
## one of (needed or quicker).
static func _tools(world, defs, e, area: Rect2i, pids: Array, got: Dictionary, needed := false) -> void:   # (0.96: `needed`, the tools it can't be done without)
	var Tools = Lazy.l("res://sim/systems/tools.gd")
	for pid in pids:
		if not defs.has("processes", String(pid)):
			continue
		var d: Dictionary = defs.get_def("processes", String(pid))
		var help: Dictionary = Tools._of(defs, d)[0] if needed else Tools.helping(defs, d)
		if help.is_empty():
			continue
		var carried := false
		for item in help:
			if Inventory.count(e.inventory, String(item)) > 0:
				carried = true
		if carried:
			continue
		var stock: Array = Places.stock(world, defs, area)
		var best := ""
		for item in help:
			if Inventory.count(stock, String(item)) > 0 and (best == "" or Tools.rank(defs, d, String(item)) < Tools.rank(defs, d, best) or (Tools.rank(defs, d, String(item)) == Tools.rank(defs, d, best) and String(item) < best)):   # (1.1: by a catch's time: a net for its bigger catch)
				best = String(item)
		if best != "":
			_take(world, defs, e, area, best, 1, got)


## The hunt: a bow or a sling when they carry nothing to shoot with (the last weapon stays home).
static func _bow(world, defs, e, area: Rect2i, staying: int, got: Dictionary) -> void:
	if not Lazy.l("res://sim/systems/needs.gd").carried_weapon(defs, e, "ranged").is_empty():
		return
	var stock: Array = Places.stock(world, defs, area)
	if staying > 0 and _weapons_in(stock, defs) <= 1:
		return
	for item in Lazy.l("res://sim/systems/arms.gd").ranged_order(defs, e):
		if Inventory.count(stock, String(item)) > 0:
			_take(world, defs, e, area, String(item), 1, got)
			return


## Explore: a light for the dark (a torch or a lantern), when they carry none.
static func _light(world, defs, e, area: Rect2i, got: Dictionary) -> void:
	for st in e.inventory:
		if defs.get_def("items", String(st.item)).has("light"):
			return
	var stock: Array = Places.stock(world, defs, area)
	var ids: Array = []
	for st in stock:
		if defs.get_def("items", String(st.item)).has("light") and not String(st.item) in ids:
			ids.append(String(st.item))
	ids.sort()
	if not ids.is_empty():
		_take(world, defs, e, area, String(ids[0]), 1, got)


## 0.94: a tent for a night out, if home's stores hold one and they carry none.
static func _tent(world, defs, e, area: Rect2i, k: String, hours: float, far: bool, got: Dictionary) -> void:
	if k in NO_TENT or (hours < OVERNIGHT_HOURS and not far) or not defs.has("items", TENT):
		return
	if Inventory.count(e.inventory, TENT) > 0:
		return
	_take(world, defs, e, area, TENT, 1, got)
