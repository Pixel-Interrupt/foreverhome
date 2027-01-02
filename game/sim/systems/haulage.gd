extends RefCounted
## 1.5 Farming (oxcart_villagers; the designer: oxcarts "slow, so roads become important", and "If you want
## to trade with villages across fords, build a bridge"): a village's trader takes the oxcart when there is
## more to carry than a handcart holds, and builds one when it keeps finding that there is.
##
## Driven by: the round's own reason (systems/rounds.gd: food to sell, a lack to fill), and how much there is
## of it: more to sell, or more food short, than a handcart holds (`load_kg`), to a village a cart can reach
## (Ways.cart). The building is wanted on the same reckoning (`want`), by a village with a grown cow.
## Over-optimised: food sold by the cartload is food not there in winter (Trip.beyond_use keeps the days a
## caravan always kept); the cow gives no milk on a day she pulls; a full cart is slow, and worth robbing.
##
##  - **Setting out** (`take`, from Rounds._set_out): the goods go into the hold (Oxcarts.open, shut) of the
##    village's own cart, standing empty at home. The way is searched for once, there, and kept on the round.
##  - **On the road, near the player** (`foot`, `drive`): the trader leads the cow over, hitches her, boards,
##    and drives the kept way with the player's own rules (Rafts, Oxcarts). They get down to eat, sleep, or
##    fight, climb back up after, and walk the last few steps from where the cart can stand.
##  - **Away from the eyes** (`hour`): the same way, an hour's worth of tiles at a time.
##  - **At once** (a skip, a far tier, an overdue round: Rounds._finish): the hold is dealt out of and the
##    cart put back at home (`put_up`).
##  - **A cart left on the road** (its driver dead, or no way on): somebody goes for it after LEFT_DAYS (`day`).
## State, whole numbers and words: on `ai.round`: `cart` (its id), `cow` (hers), `way` (tile numbers, there or
## back), `leg` ("out", "back"), `off` (1: the cart is left for this leg, the rest on foot), `on` (time before
## which they don't stop for themselves), `ho` (the tile it left home from); on the place entity `cart_left` (the day a stray cart was first missed).
## Ties and cost: Rounds, Oxcarts, Rafts, Ways (its nightly hours say whether a cart can get there), Crossings'
## surplus. One search a round, live only.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Ways := preload("res://sim/systems/ways.gd")
const Cart := preload("res://sim/systems/oxcarts.gd")

const RAFTS := "res://sim/systems/rafts.gd"
const LIVESTOCK := "res://sim/systems/livestock.gd"
const CROSSINGS := "res://sim/systems/crossings.gd"
const AI := "res://sim/systems/ai.gd"
const TIERS := "res://sim/systems/tiers.gd"
const ROUNDS := "res://sim/systems/rounds.gd"
const LOW := 30.0                 # a need under this: they get down and see to it
const PUSH_ON := 3 * Clock.HOUR   # ...and once back up, they go on at least this long
const HITCH_BY := 4 * Clock.HOUR  # the cow not in the shafts this long after setting out: they give up on the cart
const LEFT_DAYS := 3
const HOME_ROOM := 12             # tiles past the village's edge its cart still stands at home
const STAPLE := "barley"
const STATE := ["cart", "cow", "way", "leg", "off", "on", "ho"]
const NO_LIST := []


# --- whose, and where ----------------------------------------------------------------------------

static func on(e) -> bool:
	return e != null and e.ai.has("round") and e.ai.round.has("cart")


## The cart with that id, standing or driven; null when it's gone.
static func by_id(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	for e in world.living_people():
		if Cart.driving(e) and int(e.ai.raft.id) == id:
			return e.ai.raft
	return null


## The carts that are `pid`'s: [[cart, its driver or null]].
static func of_place(world, pid: String) -> Array:
	var out := []
	for s in world.structures:
		if String(s.type) == Cart.TYPE and String(s.get("owner", "")) == pid:
			out.append([s, null])
	for e in world.living_people():
		if Cart.driving(e) and String(e.ai.raft.get("owner", "")) == pid:
			out.append([e.ai.raft, e])
	return out


static func at_home(world, pid: String, s) -> bool:
	return Places.area(world, pid).grow(HOME_ROOM).has_point(Cart.at(s))


## A grown cow of `pid`'s to pull it: the one in its shafts, else the nearest that is free. Null: none.
static func cow_for(world, defs, pid: String, s):
	var a = Cart.ox(world, s) if s != null else null
	if a != null:
		return a
	var L = Lazy.l(LIVESTOCK)
	var best = null
	var bd := 1 << 30
	for c in L.owned(world, pid):
		if String(c.animal) != String(Cart.cfg(defs).draws) or c.pos == null or L.young(world, c) or c.ai.has(Cart.HITCHED) \
				or c.ai.has("led_by") or c.ai.has("driven") or not c.combat.is_empty() or L.hungry(c):
			continue
		var d := 0 if s == null else maxi(absi(c.pos.x - Cart.at(s).x), absi(c.pos.y - Cart.at(s).y))
		if d < bd:
			bd = d
			best = c
	return best


# --- when it is worth it -------------------------------------------------------------------------

## What a round from `pid` has to carry one way or the other, in kg: what it can spare, or, short of
## food, as much of the staple as it is short of.
static func load_kg(world, defs, pid: String) -> float:
	var kg: float = Lazy.l(CROSSINGS).spare_kg(world, defs, pid)
	if not defs.has("items", STAPLE):
		return kg
	var per: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
	var fd: Dictionary = Places.food_days(world, defs, pid, per)
	var short: float = (float(Lazy.l(ROUNDS).food_target(world, defs, pid)) - float(fd.days)) * int(fd.people) * per
	var d: Dictionary = defs.get_def("items", STAPLE)
	return maxf(kg, short / maxf(0.01, float(d.get("properties", {}).get("nutrition", 0.0))) * float(d.weight))


## Something in a store at home that a round can pay with or sell.
static func _more_than_a_handcart(world, defs, pid: String) -> bool:
	return load_kg(world, defs, pid) > float(Lazy.l(CROSSINGS).handcart_kg(defs))


## The building a village wants of it (Buildings.want): {u, type, by} or {}. It has a grown cow and no
## cart, more to carry than a handcart holds, somewhere a cart can get to, and what it is built of in
## store or to be cut about home. 1.6 (oxcart_hides): what nobody can go out and gather (its hides) is in
## store in full first, or the plan would stand waiting and keep the household from building anything else.
static func want(world, defs, pid: String, home: Rect2i, people: Array, u: float) -> Dictionary:
	if people.is_empty() or not cart_due(world, defs, pid):
		return {}
	var d: Dictionary = defs.get_def("structures", Cart.TYPE)
	var Supply = Lazy.l("res://sim/systems/supply.gd")
	var stacks: Array = Places.stock(world, defs, home)
	for i in d.build.inputs:
		if not Supply.can_have(world, defs, home, String(i.item), stacks) \
				or (Inventory.count(stacks, String(i.item)) < int(i.qty) and not _to_be_cut(world, defs, Supply.sources(world, defs, home, String(i.item)))):
			return {}
	var by = people[0]
	for o in people:
		if float(o.skills.get("construction", 0.0)) > float(by.skills.get("construction", 0.0)):
			by = o
	return {"u": u, "type": Cart.TYPE, "by": int(by.id)}


## Whether what `item` is cut from about home will still be there in GATHER_DAYS (reeds are cut spring to
## autumn: a plan laid as winter came in was given up for want of them).
const GATHER_DAYS := 8

static func _to_be_cut(world, defs, sources: Array) -> bool:
	var then := Clock.season(world.time + GATHER_DAYS * Clock.DAY, defs.config.calendar)
	return sources.any(func(pid):
		var ss: Array = defs.get_def("processes", String(pid)).get("requires", {}).get("season", [])
		return ss.is_empty() or then in ss)


## Whether a cart would earn its keep at `pid`, whatever it is made of: a grown cow, no cart yet, more than a
## handcart to carry, and somewhere a cart can get to.
static func cart_due(world, defs, pid: String) -> bool:
	return could_use_cart(world, defs, pid) and _more_than_a_handcart(world, defs, pid)


## A grown cow, no cart, and somewhere to take one: such a village keeps the hides for one by (HomeCrafts.hides_due),
## in a lean month too: a cart planned as the reeds ran out for the winter was given up, and by spring its hides were belts.
static func could_use_cart(world, defs, pid: String) -> bool:
	return defs.has("structures", Cart.TYPE) and _keeps_ox(world, defs, pid) and of_place(world, pid).is_empty() and reaches(world, pid)


## Whether `pid` has a grown cow, free today or not (1.7: a cow hungry for a day let the hides kept for its cart go into
## gloves, and the cart was never built).
static func _keeps_ox(world, defs, pid: String) -> bool:
	var L = Lazy.l(LIVESTOCK)
	return L.owned(world, pid).any(func(c): return String(c.animal) == draws(defs) and not L.young(world, c))


## The kind that pulls a cart ("" with none in the data).
static func draws(defs) -> String:
	return String(Cart.cfg(defs).draws) if defs.has("structures", Cart.TYPE) else ""


## 1.5 (cart_cows): whether `pid` wants a cow to pull a cart, standing or yet to be built: none grown, more
## to carry than a handcart holds, and somewhere a cart can get to.
static func wants_cow(world, defs, pid: String) -> bool:
	return draws(defs) != "" and cow_for(world, defs, pid, null) == null and _more_than_a_handcart(world, defs, pid) and reaches(world, pid)


## Whether a cart can get from `pid` to any village it trades with.
static func reaches(world, pid: String) -> bool:
	var Culture = Lazy.l("res://sim/systems/culture.gd")
	for p in world.map.places:
		var o := String(p.id)
		if o != pid and Ways.cart(world, pid, o) < INF and Ways.between(world, pid, o) <= Lazy.l(ROUNDS).REACH \
				and not Places.members(world, o).is_empty() and not Culture.feuding(world, pid, o):
			return true
	return false


# --- setting out ---------------------------------------------------------------------------------

## The cart for a round from `from` to `spot` at `to`: {cart, cow, way}, {} to go on foot. `way` is empty
## when the round is settled at once.
static func take(world, defs, e, from: String, to: String, spot: Vector2i) -> Dictionary:
	if not defs.has("structures", Cart.TYPE) or Ways.cart(world, from, to) == INF:
		return {}
	for row in of_place(world, from):
		var s = row[0]
		if row[1] != null or not s.get("storage", NO_LIST).is_empty() or not at_home(world, from, s):
			continue
		var cow = cow_for(world, defs, from, s)
		if cow == null or not _more_than_a_handcart(world, defs, from):
			return {}
		var way := []
		if not world.skipping and (e.tier < 3 or to == Places.home_id(world, world.pc_entity())):   # (one from far off, coming to the player, is lifted onto the road)
			for p in Cart.route(world, defs, Cart.at(s), spot):
				way.append(p.y * world.map.width + p.x)
			if way.is_empty():
				return {}
		return {"cart": s, "cow": cow, "way": way}
	return {}


## The round begun with the cart `h` (`take`): what it keeps of it.
static func begin(world, r: Dictionary, h: Dictionary) -> void:
	r["cart"] = int(h.cart.id)
	r["cow"] = int(h.cow.id)
	r["way"] = h.way
	r["leg"] = "out"
	r["ho"] = Cart.at(h.cart).y * world.map.width + Cart.at(h.cart).x


## The hold's goods to hand for a deal or for the stores at home (Oxcarts.open); `shut` after.
static func open(world, defs, e, r: Dictionary) -> Dictionary:
	if not r.has("cart"):
		return {}
	var s = by_id(world, int(r.cart))
	return Cart.open(world, defs, e, s) if s != null and theirs(world, s, e) else {}


static func shut(world, defs, e, o: Dictionary) -> void:
	Cart.shut(world, defs, e, o)


## Still theirs to use (not stolen since, nor somebody else at the reins).
static func theirs(world, s, e) -> bool:
	if Cart.driving(e) and int(e.ai.raft.id) == int(s.id):
		return true
	for o in world.living_people():
		if Cart.driving(o) and int(o.ai.raft.id) == int(s.id):
			return false
	return String(s.get("owner", "")) in ["", Places.home_id(world, e)]


# --- on the road -----------------------------------------------------------------------------------

## Which way this leg runs: turned about once they're done there.
static func _turn(world, r: Dictionary) -> void:
	if String(r.stage) == "back" and String(r.get("leg", "out")) == "out":
		r["leg"] = "back"
		r.way.reverse()
		var ho := _tile(world, int(r.get("ho", 0)))
		if not r.way.is_empty() and r.has("ho") and _tile(world, r.way[-1]) != ho:
			r["way"] = r.way + [int(r.ho)] if (_tile(world, r.way[-1]) - ho).length_squared() == 1 else [int(r.ho)]   # (gone round about on the way: a way home looked for afresh)
		r.erase("off")
		r.erase("on")


static func _tile(world, i) -> Vector2i:
	return Vector2i(int(i) % world.map.width, int(i) / world.map.width)


## The tiles still to go from `at` along the kept way.
static func _ahead(world, r: Dictionary, at: Vector2i) -> Array:
	var here: int = at.y * world.map.width + at.x
	var n := -1
	for i in r.way.size():
		if int(r.way[i]) == here:
			n = i
	if n < 0 and not r.way.is_empty() and (_tile(world, r.way[0]) - at).length_squared() == 1:
		return r.way.map(func(i): return _tile(world, i))   # (the first step: a way doesn't count where it starts)
	return r.way.slice(n + 1).map(func(i): return _tile(world, i)) if n >= 0 else NO_LIST


static func _at_end(world, r: Dictionary, at: Vector2i) -> bool:
	return r.way.is_empty() or _tile(world, r.way[-1]) == at


## A way from here to the leg's end, the kept one no longer good: false with none.
static func _again(world, defs, r: Dictionary, at: Vector2i) -> bool:
	if r.way.is_empty():
		return false
	var way: Array = Cart.route(world, defs, at, _tile(world, r.way[-1]))
	if way.is_empty():
		return false
	var here: int = at.y * world.map.width + at.x
	var n := -1
	for i in r.way.size():
		if int(r.way[i]) == here:
			n = i
	r["way"] = (r.way.slice(0, n) if n > 0 else []) + [here] + way.map(func(p): return p.y * world.map.width + p.x)
	return true


## No way on, or no cow: what they can carry comes with them, and the cart stands where it is.
static func _give_up(world, defs, e) -> void:
	var r: Dictionary = e.ai.round
	var s = by_id(world, int(r.cart))
	if Cart.driving(e):
		Lazy.l(RAFTS).land(world, defs, e)
	if s != null:
		for st in s.storage.duplicate():
			var n: int = mini(int(st.qty), Inventory.room_for(defs, e, String(st.item)))
			if n > 0:
				Inventory.move(s.storage, e.inventory, String(st.item), n, Inventory.grade(st), Cart._en(st), Inventory.plan_of(st))
	for k in STATE:
		r.erase(k)


## Whether somebody on the road has to see to themselves now.
static func _needs_a_stop(world, defs, e) -> bool:
	if not e.combat.is_empty():
		return true
	if world.time < int(e.ai.round.get("on", 0)):
		return false
	for n in ["water", "food", "rest", "warmth"]:
		if float(e.needs.get(n, 100.0)) < LOW:
			return true
	return Clock.daylight(world.time, defs.config.calendar) <= 0.0 and Lazy.l(ROUNDS)._tired(defs, e)


## Rounds.act, on foot near the player: to the cart, the cow into the shafts, and up. False when the rest
## of the leg is walked.
static func foot(world, defs, e) -> bool:
	if not on(e):
		return false
	var r: Dictionary = e.ai.round
	_turn(world, r)
	if int(r.get("off", 0)) == 1:
		return false
	var s = by_id(world, int(r.cart))
	if s == null or not theirs(world, s, e):
		_give_up_lost(r)
		return false
	var Ai = Lazy.l(AI)
	var L = Lazy.l(LIVESTOCK)
	e.ai["next_think"] = world.time + 60
	var cow = Cart.ox(world, s)
	if cow == null:
		cow = world.entities.get(int(r.get("cow", -1)))
		if cow == null or not cow.alive or cow.pos == null or cow.tier != 1 or world.time - int(r.get("set", world.time)) > HITCH_BY and String(r.leg) == "out":
			_give_up(world, defs, e)
			return false
		if Cart.hitch_refusal(world, defs, e, s, cow) == "":
			Cart.hitch(world, defs, e, s, cow)
			return true
		if int(cow.ai.get("led_by", -1)) != int(e.id):   # (up to her first, and onto a rope)
			if L.lead(world, defs, e, cow) is String:
				var by: Vector2i = L.beside_animal(world, defs, cow, e.pos)
				if by.x >= 0 and by != e.pos:
					Ai._walk(world, defs, e, by)
			return true
	if maxi(absi(e.pos.x - Cart.at(s).x), absi(e.pos.y - Cart.at(s).y)) > 1:
		var spot: Vector2i = Places.free_beside(world, Rect2i(Cart.at(s), Vector2i.ONE), e.pos)
		var kept: bool = Ai.kept_from(world, defs, Cart.at(s))   # (asked first: the walk refused forgets it)
		if spot.x < 0 or not Ai._walk(world, defs, e, spot):
			if not kept:
				_give_up(world, defs, e)
				return false
		return true
	if Cart.ox(world, s) != null and Lazy.l(RAFTS).board(world, defs, e, int(s.id)) == "":
		r["on"] = world.time + PUSH_ON
		e.ai["next_think"] = 0
	return true


static func _give_up_lost(r: Dictionary) -> void:
	for k in STATE:
		r.erase(k)


## Rafts.ai_tick, at the reins near the player: true when the minute is the road's.
static func drive(world, defs, e) -> bool:
	if not on(e) or int(e.ai.round.cart) != int(e.ai.raft.get("id", -1)):
		return false
	var r: Dictionary = e.ai.round
	_turn(world, r)
	if _needs_a_stop(world, defs, e):
		return not _down(world, defs, e)
	if e.action != null and String(e.action.type) == "walk" and not e.action.path.is_empty():
		return true
	if _at_end(world, r, e.pos) or String(r.stage) == "staying":
		if _down(world, defs, e):
			r["off"] = 1
		return true
	var ahead := _ahead(world, r, e.pos)
	if ahead.is_empty() or Lazy.l(RAFTS).step_refusal(world, defs, e, e.pos, ahead[0]) != "":
		if not _again(world, defs, r, e.pos):
			_give_up(world, defs, e)
			return true
		ahead = _ahead(world, r, e.pos)
		if ahead.is_empty():
			return true
	e.ai["goal"] = "round"
	e.action = {"type": "walk", "path": ahead.map(func(p): return [p.x, p.y]), "progress": 0}
	return true


## Down off the cart where it can stand; where it can't, a little further on first.
static func _down(world, defs, e) -> bool:
	if Lazy.l(RAFTS).leave(world, defs, e) != "":
		return false
	e.ai["next_think"] = 0
	e.ai["idle_until"] = 0
	return true


## Rounds.hour_away: an hour at the reins, away from the eyes. False when the hour is a walker's.
static func hour(world, defs, e) -> bool:
	if not on(e):
		return false
	var r: Dictionary = e.ai.round
	_turn(world, r)
	if int(r.get("off", 0)) == 1 or String(r.stage) == "staying":
		return false
	var Rafts = Lazy.l(RAFTS)
	if not Cart.driving(e):
		var s = by_id(world, int(r.cart))
		if s == null or not theirs(world, s, e):
			_give_up_lost(r)
			return false
		if Cart.ox(world, s) == null:
			var cow = world.entities.get(int(r.get("cow", -1)))
			if cow == null or not cow.alive or cow.pos == null or cow.ai.has(Cart.HITCHED):
				_give_up(world, defs, e)
				return false
			Cart.hitch_now(world, s, cow)
		e.pos = Cart.at(s)
		if Rafts.board(world, defs, e, int(s.id)) != "":
			return true   # (somebody in the way of it: next hour)
	var left := Clock.HOUR
	var rim: Array = Lazy.l(TIERS)._rim(world, defs, e.pos)
	var ahead := _ahead(world, r, e.pos)
	var again := false
	while not _at_end(world, r, e.pos):
		if ahead.is_empty() or Cart.bar(world, defs, ahead[0]) != "":
			if again or not _again(world, defs, r, e.pos):
				_give_up(world, defs, e)
				return true
			again = true
			ahead = _ahead(world, r, e.pos)
			continue
		var next: Vector2i = ahead.pop_front()
		left -= Cart.step_seconds(world, defs, e, next)
		var was: Vector2i = e.pos
		e.pos = next
		Rafts.moved(world, defs, e, was)
		Lazy.l("res://sim/systems/imprint.gd").hauled(world, defs, e, was, next)   # 1.6 (land_shows_kind)
		if left <= 0 or (not rim.is_empty() and (Vector2(next) - rim[0]).length() <= rim[1]):
			break
	if _at_end(world, r, e.pos):
		if Rafts.leave(world, defs, e) != "":
			Rafts.land(world, defs, e)
		r["off"] = 1
	return true


# --- home -----------------------------------------------------------------------------------------

## The round over: the cart stands at home, and the cow is let out of the shafts to go to her pen.
static func put_up(world, defs, e, r: Dictionary) -> void:
	if not r.has("cart"):
		return
	if Cart.driving(e) and int(e.ai.raft.id) == int(r.cart):
		Lazy.l(RAFTS).land(world, defs, e)
	var s = by_id(world, int(r.cart))
	if s == null or not theirs(world, s, e):
		return
	var home := Places.home_id(world, e)
	var cow = Cart.ox(world, s)
	if r.way.is_empty():   # (settled at once: the days on the road cost her milk all the same)
		cow = world.entities.get(int(r.get("cow", -1))) if cow == null else cow
		if cow != null:
			cow.ai["yielded_day"] = Clock.day(world.time)
	bring_home(world, defs, home, s)
	if cow != null and e.tier == 1 and cow.tier == 1 and e.alive:
		cow.ai["led_by"] = int(e.id)   # (on a rope: Livestock's own job sees her into the pen)
		cow.ai["led_from"] = -1


## A cart of `pid`'s set down at home if it isn't there, empty, its cow out of the shafts.
static func bring_home(world, defs, pid: String, s) -> void:
	var Pacts = Lazy.l("res://sim/systems/pacts.gd")
	for st in s.get("storage", NO_LIST).duplicate():
		var got := Inventory.take(s.storage, String(st.item), int(st.qty))
		if not got.is_empty():
			Pacts._into_stores(world, defs, pid, String(st.item), got)
	if not at_home(world, pid, s):
		var home := Places.area(world, pid)
		var p: Vector2i = Cart.park_near(world, defs, Places.free_beside(world, home, home.get_center()), 2 * HOME_ROOM)
		if p.x >= 0:
			s["pos"] = [p.x, p.y]
			world.index_structures(defs)
	var cow = Cart.ox(world, s)
	Cart.free_ox(world, s)
	if cow != null and cow.tier != 1:
		var L = Lazy.l(LIVESTOCK)
		var pen = L.nearest_pen(world, defs, Places.area(world, pid), Cart.at(s))
		cow.pos = L.pen_tile(world, defs, pen, Cart.at(s)) if pen != null else Cart.at(s)
		Lazy.l("res://sim/systems/pens.gd").forget(world, pid)


## Once a day: a cart standing out on the road with nobody's round to bring it home is fetched, once
## it has been missed LEFT_DAYS, by a household with somebody to send. Never the player's, nor in their sight.
static func day(world, defs) -> void:
	if not defs.has("structures", Cart.TYPE):
		return
	var used := {}
	for e in world.living_people():
		if on(e):
			used[int(e.ai.round.cart)] = true
	var pc = world.pc_entity()
	var mine := Places.home_id(world, pc) if pc != null else ""
	var today: int = Clock.day(world.time)
	for s in world.structures.duplicate():
		if String(s.type) != Cart.TYPE or used.has(int(s.id)):
			continue
		var pid := String(s.get("owner", ""))
		if pid == mine or not world.place_ids.has(pid) or Places.is_group_home(pid):
			continue
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe == null or Places.members(world, pid).is_empty():
			continue
		if at_home(world, pid, s):
			pe.ai.erase("cart_left")
			if not s.get("storage", NO_LIST).is_empty() or Cart.ox(world, s) != null:
				bring_home(world, defs, pid, s)   # (a round given up before it began)
			continue
		if not pe.ai.has("cart_left"):
			pe.ai["cart_left"] = today
		if today - int(pe.ai.cart_left) < LEFT_DAYS or Lazy.l(TIERS).in_bubble(world, defs, Cart.at(s)) \
				or Lazy.l(TIERS).in_bubble(world, defs, Places.area(world, pid).get_center()):
			continue
		var who = Lazy.l(ROUNDS).carrier(world, defs, pid)
		if who == null:
			continue
		bring_home(world, defs, pid, s)
		pe.ai.erase("cart_left")
		world.record("cart_fetched", [who.id], {"place": pid})
