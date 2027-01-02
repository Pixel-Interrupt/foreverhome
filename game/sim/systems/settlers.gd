extends RefCounted
## 1.7 (strike_out_band; the designer: "Grab an oxcart, some basic supplies, invite the villagers you want to come with
## you, and go and start a village somewhere else... Feel free to teleport kids around the map to their parents, kids
## are already a bit magical, but I should have to invite my partner to a band to start the new village"): a band that
## strikes out. Strike Out (strikeout.gd) makes a village of ground you have lived on, and a permanent band
## (camp_band.gd) one of its camp: both alone or from the wild, over weeks. This is the same founding, prepared at home.
##
## THE PLAN
##  1. **Gathered** as any trip's band (trip.gd, kind "settle"): it has no place to go to, only new land. Everyone is
##     asked, the player's own partner too; nobody comes along because somebody else did.
##  2. **Their answer** (`answer`) is to leaving home for good, by what is there already: with their partner or parent
##     in the band, CampBand.kin_answer (the pull of them, less what holds them where they live); else CampBand.answer
##     (regard for who asks, how unhappy they are, their nature, the ties at home). A young child ties nobody who would
##     have the child with them after.
##  3. **Supplies**: everyone draws a few days' food, and a tent, from home (trip_kit.gd), and the village is founded
##     out of an oxcart: the household's own, in reach, FOOD_DAYS of food in its hold for everyone there. That stands
##     where the other two ask for a draw: these have brought what those have built. On the way the band eats from it.
##  4. **Walked** wherever the player leads (the cart wants open ground, roads, and bridges), MOST_DAYS at most.
##  5. **Founded** (`found`, the command `settle_found {name}`) on ground Strike Out would allow, with room for a hut and
##     a camp: Exodus's place and founders' camp (the first hut a plan to be built), the player its head. Everyone with
##     the player lives there from then on; the cart, its cow, and the beasts on the ground are the village's; the food
##     in the hold, then the rest, goes into the camp's store while that has room. The old village chooses a new head.
##  6. **Young children** turn up beside their parents there and then (Children._follow): one with a parent still at the
##     old home stays with that parent, so a partner who said no keeps them.
##  A player's village is not given up for want of a hut, as the villagers' are: it ends only when nobody lives there.
##
## Driven by: each one's own regard, discontent, nature, and ties. Villagers strike out for their own wants through
## Exodus (crowded, hungry, no bed) and as bands that settle; those keen to go offer to come (Trip.volunteer_offer).
## Over-optimised: who goes is lost to the old village with their skills, and it may keep your children; the food has to
## be spared from its stores first, and a new village starts with a fire, a few days' food, and no roof.
## Ties and cost: Trip, CampBand, Strike Out, Exodus, Children, Oxcarts. Nothing while nobody is striking out. The site
## is looked over (one square of Exodus's size) only for an open sheet and the founding. No draw on world.rng. Nothing
## new is saved: the trip is words and whole numbers as any trip's.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Cart := preload("res://sim/systems/oxcarts.gd")

const TRIP := "res://sim/systems/trip.gd"
const STRIKE := "res://sim/systems/strikeout.gd"
const EXODUS := "res://sim/systems/exodus.gd"
const CAMP_BAND := "res://sim/systems/camp_band.gd"
const CHILDREN := "res://sim/systems/children.gd"
const KIND := "settle"
const TO := "wild"
const WHERE_TO := "new land"
const MOST_DAYS := 10          # out on the map this long at most
const FOOD_DAYS := 3.0         # in the hold, for each of them (Strike Out's BAND_FOOD_DAYS: what settles a band)
const NONE := {}


## Trip.targets: the one row, nowhere in particular. None for a permanent band's leader, who founds at the camp.
static func targets(world, defs, e) -> Array:
	if Lazy.l(TRIP)._camp(defs, Lazy.l("res://sim/systems/groups.gd").group_of(world, e)):
		return []
	return [{"to": TO, "nm": WHERE_TO, "x": int(e.pos.x), "y": int(e.pos.y), "d": 0}]


static func is_settling(g) -> bool:
	return g != null and String(Lazy.l(TRIP).state(g).get("k", "")) == KIND


# --- who comes -----------------------------------------------------------------------------------

## What `e` says to leaving home with `lead`'s band `g`, for good: {yes, why, score}. No draw.
static func answer(world, defs, lead, e, g) -> Dictionary:
	var a := _weighed(world, defs, lead, e, g)
	if not a.yes and a.why == "too timid for the road" and not Lazy.l("res://sim/systems/traits.gd").has(defs, e, "timid"):
		a.why = "too set in their ways"   # (the steady and the lazy hang back as well)
	return a


static func _weighed(world, defs, lead, e, g) -> Dictionary:
	var CB = Lazy.l(CAMP_BAND)
	var band: Array = Lazy.l(TRIP).people(world, g)
	for m in band:
		if e in CB.kin_of(world, defs, m):
			var k: Dictionary = CB.kin_answer(world, defs, e, m, lead)
			return {"yes": bool(k.yes), "why": String(k.why), "score": snappedf(CB.ASK_BAR + float(k.will), 0.001)}
	var a: Dictionary = CB.answer(world, defs, lead, e)
	var out := {"yes": bool(a.yes), "why": String(a.why), "score": float(a.score)}
	if not out.yes and float(a.score) + CB.YOUNG_CHILD >= CB.ASK_BAR and _brings_theirs(world, e, band):
		out = {"yes": true, "why": "their children would come too", "score": snappedf(float(a.score) + CB.YOUNG_CHILD, 0.001)}
	return out


## Whether `e` has young children, and would have every one of them along, going with `band`.
static func _brings_theirs(world, e, band: Array) -> bool:
	var c := children(world, band + [e], e)
	return not c.come.is_empty() and c.stay.is_empty()


## The young children of `people` (or of `only`, one of them): who would turn up where they found a village, and who
## stays with a parent at the old home. {come, stay}. The rule is Children._follow's.
static func children(world, people: Array, only = null) -> Dictionary:
	var out := {"come": [], "stay": []}
	var Children = Lazy.l(CHILDREN)
	for ch in Children.all(world):
		var ps: Array = Children.parents_of(ch)
		if not (int(only.id) in ps if only != null else people.any(func(p): return int(p.id) in ps)):
			continue
		var home := Places.home_id(world, ch)
		var kept := ps.any(func(id):
			var p = world.entities.get(id)
			return p != null and p.alive and p.kind == "person" and not p in people and Places.home_id(world, p) == home)
		out["stay" if kept else "come"].append(ch)
	return out


# --- the cart --------------------------------------------------------------------------------------

## Everyone there with `lead` now: who would found it.
static func party(world, lead) -> Array:
	return [lead] + Lazy.l(TRIP)._following(world, lead)


## The food in the cart's hold, and what `heads` want in it, in days of one person's eating: [have, want].
static func food(defs, cart, heads: int) -> Array:
	var n := 0.0
	if cart != null:
		var per: Dictionary = Places.item_property(defs, "nutrition")
		for st in cart.get("storage", []):
			n += float(per.get(String(st.item), 0.0)) * int(st.qty)
	return [n / maxf(1.0, float(Lazy.l("res://sim/systems/raids.gd").per_day_food(defs))), FOOD_DAYS * heads]


## Out with a settling band and by its cart: the cart, its hold to eat and drink from (Commands "satisfy"). Null for anyone else.
static func larder(world, defs, e):
	var lead = e if e.ai.has("sally") else world.entities.get(int(e.ai.get("follow", NONE).get("l", -1)))
	if lead == null or String(lead.ai.get("sally", NONE).get("tk", "")) != KIND:
		return null
	var cart = Cart.at_hand(world, defs, lead)
	if cart == null or e.pos == null:
		return null
	var at: Vector2i = lead.pos if Cart.driving(lead) else Cart.at(cart)
	return cart if maxi(absi(at.x - e.pos.x), absi(at.y - e.pos.y)) <= Cart.AT_HAND else null


# --- where -----------------------------------------------------------------------------------------

## The ground about `at`: {rect, hut: where the first one is planned, why: "" if a village can be founded on it}.
static func site(world, defs, at: Vector2i) -> Dictionary:
	var Exodus = Lazy.l(EXODUS)
	var sc: Dictionary = Exodus.cfg(defs).site
	var rect := Rect2i(at, Vector2i.ONE).grow(int(sc.size) / 2).intersection(Rect2i(0, 0, int(world.map.width), int(world.map.height)))
	var out := {"rect": rect, "hut": Vector2i(-1, -1), "why": Lazy.l(STRIKE).site_refusal(world, defs, rect)}
	if out.why != "":
		return out
	var hut: Vector2i = Exodus._open_spot(world, defs, rect, String(sc.home), Rect2i(at, Vector2i.ONE).grow(2))
	out.hut = hut
	if hut.x >= 0:
		var fp: Array = defs.get_def("structures", String(sc.home)).footprint
		if Exodus._open_spot(world, defs, rect, String(sc.camp), Rect2i(hut, Vector2i(int(fp[0]), int(fp[1]))).grow(1)).x >= 0:
			out.why = Lazy.l("res://sim/systems/building.gd").placement_problem(world, defs, String(sc.home), hut)
			return out
	out.why = "No room here for a hut and a camp."
	return out


## Why `pc` can't found a village here now ("" if they can).
static func refusal(world, defs, pc, s := NONE) -> String:
	var Trip = Lazy.l(TRIP)
	var g = Trip.band_of(world, pc)
	if not is_settling(g) or not Trip.leads(world, pc):
		return "You lead no band to found one with."
	if String(Trip.state(g).get("stage", "")) != "out" or not pc.ai.has("sally"):
		return "Set out first."
	if world.skipping or pc.pos == null or not pc.combat.is_empty():
		return "Not in the middle of a fight."
	if s.is_empty():
		s = site(world, defs, pc.pos)
	if String(s.why) != "":
		return String(s.why)
	var cart = Cart.at_hand(world, defs, pc)
	if cart == null:
		return "Bring your oxcart here first."
	var f := food(defs, cart, party(world, pc).size())
	if float(f[0]) < float(f[1]):
		return "Food in the oxcart: %d of %d days." % [floori(float(f[0])), ceili(float(f[1]))]
	return ""


# --- founding ----------------------------------------------------------------------------------------

## The command `settle_found {name}`: the new village's id, or why not.
static func found(world, defs, pc, raw: String) -> String:
	var why := refusal(world, defs, pc)
	if why == "":
		why = Lazy.l(STRIKE).name_refusal(world, defs, raw)
	if why != "":
		return why
	world._defs = defs
	if Cart.driving(pc):   # (off the seat: the cart takes a tile of the ground)
		Lazy.l("res://sim/systems/rafts.gd").land(world, defs, pc)
	var s := site(world, defs, pc.pos)
	why = refusal(world, defs, pc, s)
	if why != "":
		return why
	var Trip = Lazy.l(TRIP)
	var Exodus = Lazy.l(EXODUS)
	var Strike = Lazy.l(STRIKE)
	var people := party(world, pc)
	var from := Places.home_id(world, pc)
	if Places.is_group_home(from) or not world.place_ids.has(from):
		from = ""
	var cart = Cart.at_hand(world, defs, pc)
	var kids: Array = children(world, people).come
	Trip.finish(world, defs, Trip.band_of(world, pc), "settled")
	var pid: String = Exodus.make_place(world, defs, from, s.rect, pc, Lazy.l("res://sim/systems/villages.gd").clean_name(raw))
	var pe = world.entities[int(world.place_ids[pid])]
	Exodus.make_camp(world, defs, pid, s.rect, s.hut, pc, people.size() + kids.size())
	if pe.ai.has(Exodus.FOUNDING):
		pe.ai[Exodus.FOUNDING].erase("t")   # (no clock on a player's: see the plan above)
	var who := []
	for e in people:
		Strike._settle(world, defs, e, pid, s.rect, Vector2i(-1, -1))
		e.ai.erase("homeward")
		e.ai["next_think"] = 0
		who.append(int(e.id))
	cart["owner"] = pid
	var ox = Cart.ox(world, cart)
	if ox != null:
		ox.owner = pe.id
	_unload(world, defs, cart, int(pe.ai.get(Exodus.FOUNDING, NONE).get("camp", -1)))
	Strike.bring_herd(world, pid, from)
	for ch in kids:
		Lazy.l(CHILDREN)._follow(world, defs, ch)
	if from != "":
		Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, from)
	Strike._open(world, defs, pid)
	world.record("founded_village", who, {"place": pid, "name": String(pe.name), "from": from, "cart": 1,
			"draw": int(pe.ai[Lazy.l("res://sim/systems/culture.gd").KEY].d), "kids": kids.map(func(c): return int(c.id))}, true)
	return pid


## The hold into the founders' camp, food first, while the camp's store has room for more kinds of thing.
static func _unload(world, defs, cart, camp_id: int) -> void:
	var camp = null
	for st in world.structures:
		if int(st.id) == camp_id:
			camp = st
	if camp == null or not camp.has("storage"):
		return
	var slots := int(defs.get_def("structures", String(camp.type)).storage.slots)
	var per: Dictionary = Places.item_property(defs, "nutrition")
	for eaten in [true, false]:
		for st in cart.storage.duplicate():
			if (float(per.get(String(st.item), 0.0)) > 0.0) != eaten or (Inventory.count(camp.storage, String(st.item)) == 0 and camp.storage.size() >= slots):
				continue
			Inventory.move(cart.storage, camp.storage, String(st.item), int(st.qty), Inventory.grade(st), Cart._en(st), Inventory.plan_of(st))


## Names to suggest for it (no draw on world.rng).
static func suggest(world, defs, pc, k := 0) -> String:
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	return Villages.suggest_name(world, defs, absi(hash([int(pc.pos.x), int(pc.pos.y), int(world.world_seed)])) + k * 97, Villages.peoples_of([pc], defs),
			Lazy.l("res://sim/systems/tongues.gd").of_folk(defs, [pc]))
