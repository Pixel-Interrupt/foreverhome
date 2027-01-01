extends RefCounted
## 1.5 (oxcart; the designer: "Make a building (like a raft), attach a cow to it, board it like a raft,
## and you can direct it over land like a raft. It's slow, so roads become important"; "Woods and rock
## should stop it completely - and let's also prevent oxcarts from crossing fords"): a cart on the same
## engine as the boats (systems/rafts.gd: built, boarded, `ai.raft` while driven, a hold, an owner, a
## seat beside the driver), with the land for its water.
##
##  - **The cow** (`raft.draws`): a grown one of the household's, brought to the cart, is hitched to it
##    (command `hitch {cart, animal}`): the cart's `ox` its id, its `ai.hitched` the cart's. It stands
##    where the cart does and goes where it goes. While hitched it isn't milked, sold, culled, led, or
##    penned; a day it pulls gives no milk. Standing, it grazes in season where there is grass; else it
##    eats its feed from the cart's hold, or from home's stores when at home. Hungry, it pulls at half
##    the pace. `unhitch {cart}` leaves it on a rope to whoever did it.
##  - **Where** (`bar`): Ways.cart_bar's ground: not woods (a road laid through them is a road), rock,
##    pits, water, or fords; bridges bear it; and nothing built but a gate.
##  - **Pace** (`step_seconds`): Ways.cart_cost's (a road 1 to a walker's 0.8, open ground 2), x up to
##    FULL_SLOW with the hold full (`raft.carries` kg), x HUNGRY_SLOW behind a hungry cow. Not the driver's.
##  - **Its hold** is at hand for a trade within AT_HAND of it, for whoever's it is, both sides of the
##    table (`open`, `shut`): the goods come into the pack for the deal and go back after it.
## Driven by: the household's wants for goods it hasn't (Haulage weighs a load worth the cart's trip) and,
## for the player, their own choice of load; the cow's hunger is her own need.
## Over-optimised: a cow in the shafts gives no milk and eats what is hauled for her, a full cart is slow,
## and one that lives by it wants its roads and bridges kept up.
## Ties and cost: Rafts, Ways, Livestock, Trade; a route's grid is made for the one search.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const Ways := preload("res://sim/systems/ways.gd")

const RAFTS := "res://sim/systems/rafts.gd"
const LIVESTOCK := "res://sim/systems/livestock.gd"
const TYPE := "oxcart"
const OX := "ox"                 # on the cart: the cow's id
const HITCHED := "hitched"       # ai of the cow: the cart's id
const DRIVER := "driver"         # ai of the cow: who drives the cart now
const HITCH_NEAR := 2            # tiles from the cart the cow has to be
const FULL_SLOW := 1.5
const HUNGRY_SLOW := 2.0
const AT_HAND := 8               # tiles from the cart its owner deals out of its hold
const PARK_SEARCH := 12          # tiles out open ground is looked for, to leave it on
const ROOM := 48                 # tiles round the two ends a way is looked for in
const NONE := {}
const BAR_WORDS := {"ford": "The cart can't cross a ford: it wants a bridge.", "water": "The cart can't go into the water: it wants a bridge.",
		"woods": "The cart can't get through the woods: it wants a road.", "rock": "The cart can't get over rock.", "wall": "There's a wall in the way."}


static func is_cart(s) -> bool:
	return s is Dictionary and String(s.get("type", "")) == TYPE


static func driving(e) -> bool:
	return e != null and is_cart(e.ai.get("raft"))


static func cfg(defs) -> Dictionary:
	return defs.get_def("structures", TYPE).raft if defs.has("structures", TYPE) else NONE


static func at(s) -> Vector2i:
	return Vector2i(int(s.pos[0]), int(s.pos[1]))


## 1.6 (cart_beside; the designer: "Putting things into the oxcart storage only seems to work if you stand on top
## of it"): whether `pos` is on or beside the cart as it is drawn, three tiles long: the wagon on the tile behind
## its own, its shafts on the tile ahead.
static func beside(s, pos) -> bool:
	if s == null or pos == null:
		return false
	var f: Vector2i = Lazy.l(RAFTS).face_of(s)
	var a := at(s)
	return Rect2i(a - f.abs(), Vector2i.ONE + f.abs() * 2).grow(1).has_point(pos)


# --- the cow -------------------------------------------------------------------------------------

## The cow hitched to `s`, or null.
static func ox(world, s):
	var a = world.entities.get(int(s.get(OX, -1))) if s != null else null
	return a if a != null and a.alive and a.ai.has(HITCHED) and int(a.ai[HITCHED]) == int(s.id) else null


## The cart a cow is hitched to and where it is now: [cart, Vector2i, driver or null], [] when it's gone.
static func cart_of(world, a) -> Array:
	var id := int(a.ai.get(HITCHED, -1))
	var d = world.entities.get(int(a.ai.get(DRIVER, -1)))
	if driving(d) and int(d.ai.raft.id) == id:
		return [d.ai.raft, d.pos, d]
	for s in world.structures:
		if int(s.id) == id:
			return [s, at(s), null]
	return []


static func hitch_refusal(world, defs, e, s, a) -> String:
	if not is_cart(s) or not beside(s, e.pos):
		return "Stand beside the cart first."
	if ox(world, s) != null:
		return "There's a cow hitched to it already."
	var L = Lazy.l(LIVESTOCK)
	var kind := String(cfg(defs).draws)
	if a == null or a.kind != "animal" or not a.alive or a.animal != kind or not L.is_kept(a) or L.place_of(world, a) != Places.home_id(world, e):
		return "It takes a cow of yours to pull it."
	if L.young(world, a):
		return "She's too young to pull a cart."
	if a.ai.has(HITCHED):
		return "She's pulling another cart."
	if not a.combat.is_empty() or a.pos == null or maxi(absi(at(s).x - a.pos.x), absi(at(s).y - a.pos.y)) > HITCH_NEAR:
		return "Lead a cow to the cart first."
	return ""


## The cow of `e`'s household to hitch to `s`: the nearest that can be, else null.
static func hitchable(world, defs, e, s):
	var home := Places.home_id(world, e)
	if home == "":
		return null
	var best = null
	var bd := 1 << 30
	for a in Lazy.l(LIVESTOCK).owned(world, home):
		if a.pos != null and hitch_refusal(world, defs, e, s, a) == "":
			var d := maxi(absi(at(s).x - a.pos.x), absi(at(s).y - a.pos.y))
			if d < bd:
				bd = d
				best = a
	return best


static func hitch(world, defs, e, s, a) -> String:
	var why := hitch_refusal(world, defs, e, s, a)
	if why != "":
		return why
	hitch_now(world, s, a)
	world.record("hitched", [e.id, a.id], {"structure": int(s.id)})
	return ""


static func hitch_now(world, s, a) -> void:
	s[OX] = int(a.id)
	a.ai[HITCHED] = int(s.id)
	for k in ["led_by", "led_from", "led", "crowd", "sitting"]:
		a.ai.erase(k)
	a.pos = at(s)
	Lazy.l("res://sim/systems/pens.gd").forget(world, Lazy.l(LIVESTOCK).place_of(world, a))


static func unhitch(world, _defs, e, s) -> String:
	if not is_cart(s) or not beside(s, e.pos):
		return "Stand beside the cart first."
	var a = ox(world, s)
	if a == null:
		return "There's no cow hitched to it."
	if Lazy.l(LIVESTOCK).place_of(world, a) != Places.home_id(world, e):
		return "She isn't yours to unhitch."
	free_ox(world, s)
	a.ai["led_by"] = int(e.id)
	a.ai["led_from"] = -1
	world.record("unhitched", [e.id, a.id], {"structure": int(s.id)})
	return ""


static func free_ox(world, s) -> void:
	var a = ox(world, s)
	s.erase(OX)
	if a != null:
		a.ai.erase(HITCHED)
		a.ai.erase(DRIVER)


## A cart stolen with a cow in the shafts: she is the thief's household's now, if they have a home to
## keep her at.
static func taken(world, e, s) -> void:
	var a = ox(world, s)
	var home := Places.home_id(world, e)
	if a != null and world.place_ids.has(home):
		a.owner = int(world.place_ids[home])


## A hitched cow's place, kept to the cart's (Livestock's minute and day): false when it is hitched to
## nothing any more, and loose.
static func keep(world, a) -> bool:
	if not a.ai.has(HITCHED):
		return false
	var c := cart_of(world, a)
	if c.is_empty() or int(c[0].get(OX, -1)) != int(a.id):
		a.ai.erase(HITCHED)
		a.ai.erase(DRIVER)
		return false
	if c[1] != null:
		a.pos = c[1]
	return true


## The way a hitched cow faces: the cart's.
static func heading(world, a) -> Vector2i:
	var c := cart_of(world, a)
	return Lazy.l(RAFTS).face_of(c[0]) if not c.is_empty() else Vector2i.ZERO


## Whether a hitched cow has grass where it stands: the cart at rest, on open grass or beside it.
static func grass(world, a) -> bool:
	var c := cart_of(world, a)
	if c.is_empty() or c[1] == null or (c[2] != null and c[2].action != null and String(c[2].action.type) == "walk"):
		return false
	for d in [Vector2i.ZERO, Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var p: Vector2i = c[1] + d
		if world.map.in_bounds(p) and world.map.terrain_at(p) in ["grass", "meadow"]:
			return true
	return false


## What a hitched cow eats from: the hold, and home's stores while the cart is at home.
static func larders(world, defs, a, home: Rect2i) -> Array:
	var c := cart_of(world, a)
	var out := []
	if not c.is_empty():
		out.append(c[0].get("storage", []))
		if c[1] != null and home.grow(AT_HAND).has_point(c[1]):
			out.append_array(Lazy.l(LIVESTOCK).feed_sources(world, defs, home))
	return out


## 1.5 (harnessed_strays): until 1.5.4 a cow in the shafts away from home was taken for a loose one at the
## day's turn, and one in four was lost. Each lost so, by the log (hitched, never unhitched, then strayed;
## or a cart still holding a strayed cow's id), is given back, once (`back` on the event): in its cart's
## shafts, else beside the cart, else at home. [[place, the new cow's id], ...].
static func give_back(world, defs) -> Array:
	var out := []
	if not defs.has("structures", TYPE):
		return out
	var in_shafts := {}   # the cow's id -> the cart's
	var carts := {}       # a cart's id -> it
	var here := {}        # ...and where it is
	for s in world.structures:
		if is_cart(s):
			carts[int(s.id)] = s
			here[int(s.id)] = at(s)
	for id in world.entity_ids():
		var d = world.entities[id]
		if driving(d) and d.pos != null:
			carts[int(d.ai.raft.id)] = d.ai.raft
			here[int(d.ai.raft.id)] = d.pos
	for cid in carts:
		if carts[cid].has(OX):
			in_shafts[int(carts[cid][OX])] = cid
	var L = Lazy.l(LIVESTOCK)
	for ev in world.events:
		var kind := String(ev.kind)
		if kind == "hitched":
			in_shafts[int(ev.who[1])] = int(ev.data.get("structure", -1))
		elif kind == "unhitched":
			in_shafts.erase(int(ev.who[1]))
		elif kind == "strayed" and not ev.who.is_empty() and in_shafts.has(int(ev.who[0])) and not ev.data.has("back") and not world.entities.has(int(ev.who[0])):
			var place := String(ev.data.get("place", ""))
			if not world.place_ids.has(place):
				continue
			var cid: int = int(in_shafts[int(ev.who[0])])
			var spot: Vector2i = here.get(cid, Places.area(world, place).get_center())
			var a = L.keep(world, defs, String(ev.data.animal), place, spot)
			if String(ev.data.get("nm", "")) != "":
				a.name = String(ev.data.nm)
				a.ai["named"] = 1
			if carts.has(cid) and ox(world, carts[cid]) == null:
				hitch_now(world, carts[cid], a)
				a.pos = spot
				var d = world.entities.get(_driver_of(world, cid))
				if d != null:
					a.ai[DRIVER] = int(d.id)
			elif not carts.has(cid):
				var pen = L.nearest_pen(world, defs, Places.area(world, place), spot)
				if pen != null:
					a.pos = L.pen_tile(world, defs, pen, spot)
			ev.data["back"] = 1
			out.append([place, int(a.id)])
	return out


static func _driver_of(world, cid: int) -> int:
	for id in world.entity_ids():
		var d = world.entities[id]
		if driving(d) and int(d.ai.raft.id) == cid:
			return id
	return -1


# --- where it goes -------------------------------------------------------------------------------

## What stops the cart at `p`, in words ("" nothing does).
static func bar(world, defs, p: Vector2i) -> String:
	if not world.map.in_bounds(p):
		return "That's beyond the edge of the land."
	var b := Ways.cart_bar(world, p)
	if b != "":
		return BAR_WORDS[b]
	if _built(world, p):
		return "The %s is in the way of the cart." % String(defs.get_def("structures", String(world.structure_at(p).type)).label).to_lower()
	return ""


static func _built(world, p: Vector2i) -> bool:
	return world.structure_at(p) != null and not world.bridge_at(p) and world.gate_at(p) == null


## Whether it can be left standing at `p`: nothing built or planned there, and not on a bridge.
static func parkable(world, defs, p: Vector2i) -> bool:
	return bar(world, defs, p) == "" and world.structure_at(p) == null and not world.bridge_at(p) \
			and Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, p) == null


static func park_near(world, defs, p: Vector2i, reach := PARK_SEARCH) -> Vector2i:
	for r in range(0, reach + 1):
		for dy in range(-r, r + 1):
			for dx in ([-r, r] if absi(dy) < r and r > 0 else range(-r, r + 1)):
				if parkable(world, defs, p + Vector2i(dx, dy)):
					return p + Vector2i(dx, dy)
	return Vector2i(-1, -1)


static func step_refusal(world, defs, e, from: Vector2i, to: Vector2i) -> String:
	if ox(world, e.ai.raft) == null:
		return "There's no cow to pull it."
	if from.x != to.x and from.y != to.y:
		return "The cart can't turn that sharply."
	var why := bar(world, defs, to)
	if why != "":
		return why
	return Lazy.l("res://sim/systems/doors.gd").step_refusal(world, defs, e, from, to)


static func load_kg(defs, s) -> float:
	return Inventory.weight(defs, s.get("storage", []))


## How much slower than empty behind a fed cow.
static func slow(world, defs, s) -> float:
	var m := 1.0 + (FULL_SLOW - 1.0) * clampf(load_kg(defs, s) / float(cfg(defs).carries), 0.0, 1.0)
	var a = ox(world, s)
	return m * (HUNGRY_SLOW if a != null and Lazy.l(LIVESTOCK).hungry(a) else 1.0)


static func step_seconds(world, defs, e, to: Vector2i) -> int:
	return maxi(1, roundi(float(defs.config.clock.tile_walk_seconds) * Ways.cart_cost(world, to) * slow(world, defs, e.ai.raft)))


## A step landed: the cow with it, and no milk today.
static func moved(world, h) -> void:
	var a = ox(world, h.ai.raft)
	if a != null:
		a.pos = h.pos
		a.ai["yielded_day"] = Clock.day(world.time)


## The way from `from` to the nearest ground to `to` it can be left on: [Vector2i] not counting the
## start; [] with none.
static func route(world, defs, from: Vector2i, to: Vector2i) -> Array:
	var end := park_near(world, defs, to)
	if end.x < 0 or end == from:
		return []
	var g := Ways.cart_grid(world, Rect2i(from, Vector2i.ONE).merge(Rect2i(end, Vector2i.ONE)).grow(ROOM))
	for p: Vector2i in world._structure_at:
		if g.is_in_boundsv(p) and _built(world, p):
			g.set_point_solid(p, true)
	if not g.is_in_boundsv(from):
		return []
	g.set_point_solid(from, false)
	var path: Array = g.get_id_path(from, end)
	if not path.is_empty():
		path.remove_at(0)
	return path


# --- the hold ------------------------------------------------------------------------------------

## How many more of `item` the hold can bear.
static func room(defs, s, item: String) -> int:
	var w := float(defs.get_def("items", item).get("weight", 0.0))
	var left: float = float(cfg(defs).carries) - load_kg(defs, s)
	return 1 << 20 if w <= 0.0 else maxi(0, int((left + 1e-6) / w))


## The cart `e` could deal out of: the one they drive, else their household's own within AT_HAND.
static func at_hand(world, defs, e):
	if driving(e):
		return e.ai.raft
	if e.pos == null or not defs.has("structures", TYPE):
		return null
	var h := ""
	for s in world.structures:
		if String(s.type) != TYPE or maxi(absi(at(s).x - e.pos.x), absi(at(s).y - e.pos.y)) > AT_HAND:
			continue
		if h == "":
			h = Lazy.l(RAFTS).home_of(world, e)
		if String(s.get("owner", "")) == h:
			return s
	return null


## The hold's goods into the pack for a deal, and the cart's room added to what `e` can carry
## (Inventory.extra) until `shut`. What to hand back to it; {} with no cart at hand.
static func open(world, defs, e, s = null) -> Dictionary:
	if s == null:
		s = at_hand(world, defs, e)
	if s == null or Inventory.extra.has(int(e.id)):
		return NONE
	var had := {}
	for st in e.inventory:
		var k := Inventory.stack_key(st)
		had[k] = int(had.get(k, 0)) + int(st.qty)
	Inventory.extra[int(e.id)] = float(cfg(defs).carries)
	for st in s.storage.duplicate():
		Inventory.move(s.storage, e.inventory, String(st.item), int(st.qty), Inventory.grade(st), _en(st), Inventory.plan_of(st))
	return {"cart": s, "had": had}


## After it: what `e` carried before stays with them, coin too; the rest goes into the hold while it
## has room for it.
static func shut(world, defs, e, o: Dictionary) -> void:
	if o.is_empty():
		return
	Inventory.extra.erase(int(e.id))
	var s: Dictionary = o.cart
	var slots := int(defs.get_def("structures", TYPE).storage.slots)
	var left: Dictionary = o.had.duplicate()
	for st in e.inventory.duplicate():
		var k := Inventory.stack_key(st)
		var n := int(st.qty) - int(left.get(k, 0))
		left[k] = maxi(0, int(left.get(k, 0)) - int(st.qty))
		if n <= 0 or "coin" in defs.get_def("items", String(st.item)).get("tags", []):
			continue
		if Inventory.count(s.storage, String(st.item)) == 0 and s.storage.size() >= slots:
			continue
		n = mini(n, room(defs, s, String(st.item)))
		if n > 0:
			Inventory.move(e.inventory, s.storage, String(st.item), n, Inventory.grade(st), _en(st), Inventory.plan_of(st))


## The same for looking only (the trade sheet): a copy of the pack with the hold's goods in it stands
## in for the pack until `unpeek` puts the real one back.
static func peek(world, defs, e) -> Dictionary:
	var s = at_hand(world, defs, e)
	if s == null or Inventory.extra.has(int(e.id)):
		return NONE
	var was: Array = e.inventory
	var both: Array = was.duplicate(true)
	for st in s.storage:
		Inventory.add(both, String(st.item), int(st.qty), float(st.spoil), Inventory.grade(st), Inventory.en_of(st), Inventory.plan_of(st))
	e.inventory = both
	Inventory.extra[int(e.id)] = float(cfg(defs).carries)
	return {"was": was}


static func unpeek(e, o: Dictionary) -> void:
	if o.has("was"):
		e.inventory = o.was
		Inventory.extra.erase(int(e.id))


## The enchantment filter that names exactly this stack's (Inventory.en_matches).
static func _en(st: Dictionary) -> Variant:
	return String(Inventory.en_of(st).get("id", ""))
