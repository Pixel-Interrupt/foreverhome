extends RefCounted
## 1.7 (bandits_take_animals): bandits on the road take an animal being driven to market, as they take what is in a cart
## (Waylay), and it goes with them. Until now they weighed a drover's pack and let the cow walk by.
##
##  - **With a load** (`of_party`): the one a drover has on the rope (Droving), and any the player leads or walks home.
##  - **What it's worth to them** (`worth`): its meat and hide, by how hungry the camp is and how much its leader wants,
##    as Waylay values any goods; but it walks, so nobody has to carry it. Nobody outruns them with one on a rope.
##  - **Taken** (`take`): one each at most. It is the band's from then on (`owner` the band), and no more its village's:
##    near the player one of them leads it off on a rope, elsewhere it is at their camp.
##  - **At the camp** (`tick`, `hour`) it keeps about the fire, and eats what grass there is. They eat it once the camp is
##    down to EAT_UNDER days of food, or it goes hungry itself (`day`). A band that breaks up leaves it: it goes wild, to
##    be tamed again by whoever finds it (`loose`). A village's own party brings it home with them, and it is the
##    village's from then on (`brought_home`).
##  - **What a village stands to lose** (`at_risk`): what it is worth to them counts in the load when they reckon whether
##    to hire guards (Escort), and in how tempting the road is (Waylay.sent).
##
## Driven by: the robbers' hunger and greed; the drover's nature and the odds; the village's fear for its herd.
## Over-optimised: a herd sold on down one road is the richest thing on it, so bands come to watch it; and a band that
## lives by it has meat once, and a road nobody drives a beast down again.
## Ties and cost: Waylay, Droving, Escort, Livestock, Feral. A band's animals are a look in the herds already listed; a
## minute near the player is a step or a wander, as any animal's. Nothing new is saved but whose it is.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Clock := preload("res://sim/core/clock.gd")
const LIVESTOCK := "res://sim/systems/livestock.gd"
const DROVING := "res://sim/systems/droving.gd"
const WAYLAY := "res://sim/systems/waylay.gd"
const GROUPS := "res://sim/systems/groups.gd"
const TRADE := "res://sim/systems/trade.gd"

const WITH := 12              # tiles: near enough to be with whoever leads it (Livestock.LEAD_MOST)
const ABOUT := 5              # tiles round the camp's middle it keeps to
const EAT_UNDER := 2.0        # days of food a head at the camp


# --- on the road -------------------------------------------------------------------------------------

## The animals with `party` (Waylay.beside), in id order.
static func of_party(world, party: Array) -> Array:
	var out := []
	for p in party:
		if p.pos == null:
			continue
		if p.ai.has("round"):
			var a = Lazy.l(DROVING).animal_of(world, p)
			if a != null and (world.skipping or p.tier == 3 or (a.ai.has("driven") and _near(a.pos, p.pos))):
				out.append(a)
		elif p.id == world.pc:
			for a in Lazy.l(LIVESTOCK).owned(world, Places.home_id(world, p)):
				if (int(a.ai.get("led_by", -1)) == p.id or int(a.ai.get("led", -1)) == p.id) and a.pos != null and _near(a.pos, p.pos):
					out.append(a)
	return out


static func _near(a: Vector2i, b: Vector2i) -> bool:
	return maxi(absi(a.x - b.x), absi(a.y - b.y)) <= WITH


## What `beasts` are worth to a camp `h` hungry and wanting goods `w` (Waylay.worth): what they'd make of them.
static func worth(defs, beasts: Array, h: float, w: float) -> float:
	var W = Lazy.l(WAYLAY)
	var out := 0.0
	for a in beasts:
		for s in defs.get_def("animals", a.animal).get("drops", []):
			out += int(s.qty) * float(Lazy.l(TRADE).base_worth(defs, String(s.item))) * (maxf(float(W.FOOD_WORTH) * h, w) if W._is_food(defs, String(s.item)) else w)
	return out


## ...and to anyone, in the same worth as a load of goods (Waylay.worth_of).
static func value(defs, beasts: Array) -> float:
	var out := 0.0
	for a in beasts:
		out += float(Lazy.l(TRADE).animal_worth(null, defs, null, String(a.animal)))
	return out


## What `pid` has on the road with `e`, by what it is worth at home.
static func at_risk(world, defs, pid: String, e) -> float:
	var a = Lazy.l(DROVING).animal_of(world, e)
	var folk: Array = Places.members(world, pid)
	return 0.0 if a == null or folk.is_empty() else float(Lazy.l(TRADE).animal_worth(world, defs, folk[0], String(a.animal)))


## {kind: n} of `beasts`.
static func counted(beasts: Array) -> Dictionary:
	var out := {}
	for a in beasts:
		out[String(a.animal)] = int(out.get(String(a.animal), 0)) + 1
	return out


## The gang goes off with `beasts`, one each at most. Those taken.
static func take(world, defs, g, gang: Array, beasts: Array) -> Array:
	var got := beasts.slice(0, gang.size())
	for i in got.size():
		_to_band(world, defs, g, gang[i], got[i])
	return got


static func _to_band(world, defs, g, m, a) -> void:
	var L = Lazy.l(LIVESTOCK)
	if a.tier == 3:
		Lazy.l("res://sim/systems/tier3.gd").lift_one(world, defs, a)
	var by = Lazy.l(DROVING).drover(world, a)
	if by != null:
		by.ai.round.erase("drove")
	Lazy.l("res://sim/systems/pens.gd").forget(world, L.place_of(world, a))
	Lazy.l("res://sim/systems/combat.gd").leave_combat(world, a)
	var keep := {}
	for k in ["yielded_day", "grown_at", "named"]:   # (as Livestock._lead_away)
		if a.ai.has(k):
			keep[k] = a.ai[k]
	a.ai = keep
	a.t2 = {}
	a.action = null
	a.owner = int(g.id)
	if a.tier == 1 and m.tier == 1:
		a.ai["led_by"] = int(m.id)
		a.ai["led_from"] = -1
	elif g.pos != null:
		a.pos = _by_the_camp(world, g)


static func _by_the_camp(world, g) -> Vector2i:
	var p := Places.free_beside(world, Lazy.l(GROUPS).camp_rect(g), g.pos)
	return p if p.x >= 0 else g.pos


# --- the band's ------------------------------------------------------------------------------------------

## The living band that has `a`, or null.
static func band_with(world, a):
	var g = world.entities.get(int(a.owner)) if int(a.owner) >= 0 else null
	return g if g != null and g.kind == "group" and g.alive and g.pos != null else null


## Livestock.ai_tick, off the rope: about the camp. False: it is no band's. (A band gone without a word leaves it loose.)
static func tick(world, defs, a, tiles: int) -> bool:
	var g = band_with(world, a)
	if g == null:
		return _gone(world, defs, a)
	if maxi(absi(a.pos.x - g.pos.x), absi(a.pos.y - g.pos.y)) > ABOUT:
		Lazy.l(LIVESTOCK)._toward(world, a, g.pos, tiles, ABOUT - 1)
	else:
		Lazy.l("res://sim/systems/animals.gd")._wander(world, a, tiles)
	return true


## On the rope near the player: at the camp it is let off it. True when it was.
static func arrived(world, a) -> bool:
	var g = band_with(world, a)
	if g == null or maxi(absi(a.pos.x - g.pos.x), absi(a.pos.y - g.pos.y)) > ABOUT:
		return false
	a.ai.erase("led_by")
	a.ai.erase("led_from")
	return true


## Livestock.hour, away from the player: it is where the camp is.
static func hour(world, defs, a) -> void:
	var g = band_with(world, a)
	if g == null:
		_gone(world, defs, a)
	elif maxi(absi(a.pos.x - g.pos.x), absi(a.pos.y - g.pos.y)) > ABOUT * 2:
		a.ai.erase("led_by")
		a.ai.erase("led_from")
		a.pos = _by_the_camp(world, g)


static func _gone(world, defs, a) -> bool:
	var o = world.entities.get(int(a.owner)) if int(a.owner) >= 0 else null
	if o == null or o.kind != "group":
		return false
	Lazy.l("res://sim/systems/feral.gd").wander_off(world, defs, a, "")
	return true


## Bands.day, live and in a skip: one is eaten when the camp is short of food, or it is going hungry.
static func day(world, defs, g, people: Array) -> void:
	var L = Lazy.l(LIVESTOCK)
	for a in _remains(world, g):   # (as Livestock.day, of a village's)
		if world.time - int(a.died) >= Clock.DAY:
			Lazy.l("res://sim/systems/animals.gd").remove(world, a)
	var herd: Array = L.kept_by(world, int(g.id))
	if herd.is_empty():
		return
	var short: bool = float(Lazy.l("res://sim/systems/scouts.gd").food_days(world, defs, g)) < EAT_UNDER
	for a in herd:
		if not short and not L.hungry(a):
			continue
		var by = null   # whoever has the most room for what it makes, at the camp, and not in the player's sight
		var room := -1.0
		for m in people:
			var r: float = Inventory.carry_limit(defs, m) - Inventory.weight(defs, m.inventory)
			if m.alive and m.id != world.pc and m.combat.is_empty() and not m.in_break and r > room:
				by = m
				room = r
		if by != null:
			L.slaughter(world, defs, by, a)
		return   # (one a day)


## Trip.on_end, a village's party over: what they took is their village's, as in a raid. Nobody left there, it goes wild.
static func brought_home(world, defs, g, pid: String) -> void:
	var L = Lazy.l(LIVESTOCK)
	_leave_remains(world, g)
	var herd: Array = L.kept_by(world, int(g.id))
	if herd.is_empty():
		return
	if not world.place_ids.has(pid) or Places.is_group_home(pid) or Places.members(world, pid).is_empty():
		loose(world, defs, g)
		return
	for a in herd:
		L._lead_away(world, a, pid, defs)
		if a.tier != 1:   # (in sight it walks there by itself)
			var c := Places.area(world, pid)
			var p := Places.free_beside(world, c, c.get_center())
			a.pos = p if p.x >= 0 else c.get_center()


## Groups.disband: what the band had goes wild from the camp.
static func loose(world, defs, g) -> void:
	_leave_remains(world, g)
	for a in Lazy.l(LIVESTOCK).kept_by(world, int(g.id)):
		Lazy.l("res://sim/systems/feral.gd").wander_off(world, defs, a, "")


## What is left of any beast of theirs that died or was eaten.
static func _remains(world, g) -> Array:
	return world.entity_ids().map(func(id): return world.entities[id]).filter(func(a): return a.kind == "animal" and not a.alive and int(a.owner) == int(g.id))


## ...nobody's once the band is over: it goes as any kill's does (Animals.purge).
static func _leave_remains(world, g) -> void:
	for a in _remains(world, g):
		a.owner = -1
		a.persistent = false
