extends RefCounted
## Simulation tiers (design 4.2.1, M5). Tier 1, the bubble: everyone within
## tiers.bubble_radius of the player character, simulated in full (positions, routes,
## 5 s ticks). Tier 2, the settlement: people with a home who are further away, simulated
## an hour at a time without walking: the same needs, breaks and AI choices (AI.choose),
## resolved in place. Stores, fires, plans, inventories and bonds are the same concrete
## state in both tiers; only positions and in-progress actions are abstract, which keeps
## moving between tiers small and checkable (Invariants, when world.checks is on).
##
## Also here: the passer-by, an ephemeral stranger in a settlement who is forgotten when
## the player leaves, unless a bond or a strong opinion makes them persistent.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Breaks := preload("res://sim/systems/breaks.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const AI := preload("res://sim/systems/ai.gd")
const Work := preload("res://sim/systems/work.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Commands := preload("res://sim/core/commands.gd")
const Entity := preload("res://sim/state/entity.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")   # slice 5: kept animals move between tiers with their place
const Smithing := preload("res://sim/systems/smithing.gd")     # slice 6: the settlement's axe, made at its forge
const Kindness := preload("res://sim/systems/kindness.gd")   # 0.17: a caller travels an hour at a time
const Far := preload("res://sim/systems/far.gd")         # slice 7: a trader from beyond the map: tiered by distance alone, on the road an hour at a time

const STEP := 3600   # the settlement tier's step, game seconds


## Once a game minute: moves people between tiers, and comes and goes the passer-by.
static func update(world, defs) -> void:
	var pc = world.pc_entity()
	if pc == null or pc.pos == null:
		return   # 0.47: a dead player buried (Graves.rest) has no place on the map, so no bubble to measure from; everyone stays as they are
	Lazy.l("res://sim/systems/tier3.gd").update(world, defs, pc)   # 0.49: far villages in and out of tier 3 first
	var r: float = defs.config.tiers.bubble_radius
	var h: float = defs.config.tiers.hysteresis
	if closed_in(world, defs, pc):   # 0.46: the player asleep, nothing about: the bubble closes in
		r = float(defs.config.tiers.get("asleep_radius", r))
		h = 0.0
	# 0.72.1 (speed): the entities whose tier could change now (_to_check), in id order; should an
	# animal out of the bubble be moved while the moves are made, every entity after the last one
	# looked at is looked at, as before.
	var all: Array = world.entity_ids()
	var ids: Array = _to_check(world, defs, pc)
	var full := false
	var moves0 := Entity.away_moves
	var i := 0
	while i < ids.size():
		var id = ids[i]
		i += 1
		if not full and Entity.away_moves != moves0:
			ids = all.filter(func(x): return int(x) >= int(id))
			full = true
			i = 0
			continue
		_tier_one(world, defs, pc, id, r, h)
	_passer_by(world, defs)


## One entity's verdict (Tiers.update's loop, as it always was).
static func _tier_one(world, defs, pc, id, r: float, h: float) -> void:
	var e = world.entities.get(id)
	if e == null:
		return
	if e.alive and (Livestock.is_kept(e) or (e.kind == "animal" and e.persistent and e.ai.has("range"))):  # livestock (slice 5): tiered by distance like the people of its place (0.48: and feral herds)
		if e.pos == null or e.tier == 3:
			return   # (0.49: tier 3 comes and goes with its place, above)
		var da: float = (Vector2(e.pos) - Vector2(pc.pos)).length()
		if e.tier == 1 and da > r + h:
			demote_animal(world, defs, e)
		elif e.tier == 2 and da <= r:
			promote_animal(world, defs, e)
		return
	if e.kind != "person" or id == world.pc or not e.alive or e.tier == 3:
		return   # (0.49: tier 3 comes and goes with its place, above)
	if Far.is_trader(e):  # slice 7: no home, but a road: away from the player they travel in the settlement tier
		Far.retier(world, defs, e, pc)
		return
	if Places.home_id(world, e) == "":
		return  # nowhere to be when away: stays in the bubble (the passer-by)
	if e.pos == null:
		# 0.46: seen once in a loaded full suite (check_slice's winter), not reproduced alone:
		# someone living, with a home, and no place on the map. Set them down at home rather
		# than let the tiers' distance fail for everyone after them.
		var at_home: Rect2i = Places.area(world, Places.home_id(world, e))
		if at_home.size == Vector2i.ZERO:
			return
		e.pos = at_home.get_center()
	var d: float = (Vector2(e.pos) - Vector2(pc.pos)).length()
	if e.tier == 1 and d > r + h:
		demote(world, defs, e)
	elif e.tier == 2 and d <= r and not e.ai.has("abroad"):   # (0.67: beyond a gate with a caravan: off the map, whoever stands by the gate)
		promote(world, defs, e)


## 0.72.1 (speed; the phone in the woods: ~210 animals, nearly all away, looked at every game
## minute): an animal out of the bubble (tier 2 or 3) far past the bubble's reach can't come into
## it this minute, whether it is kept, feral or wild; nor can anything that is neither a person
## nor an animal, nor the dead. So the list to look at is everyone living, the bubble's animals,
## and the animals away within FAR_SLACK + 1 of its reach, made with the player at `at`. It holds
## while no entity comes or goes (entity_ids), nobody's tier changes (Entity.tier_rev), no animal
## away is moved (Entity.away_moves) and the player is within FAR_SLACK of `at`: an animal more
## than reach + FAR_SLACK + 1 from `at` is then more than reach + 1 from the player.
const FAR_SLACK := 12.0

static func _to_check(world, defs, pc) -> Array:
	var ids: Array = world.entity_ids()
	var reach: float = maxf(float(defs.config.tiers.bubble_radius), float(defs.config.tiers.get("asleep_radius", 0.0)))
	var c: Dictionary = world._tier_check
	if not c.is_empty() and is_same(c.ids, ids) and int(c.tier) == Entity.tier_rev and int(c.moves) == Entity.away_moves \
			and is_same(c.defs, defs) and (Vector2(pc.pos) - Vector2(c.at)).length() <= FAR_SLACK:
		return c.check
	var check := []
	var out_of: float = reach + FAR_SLACK + 1.0
	for id in ids:
		var e = world.entities[id]
		if e.kind == "person":
			if e.alive:
				check.append(id)
		elif e.kind == "animal" and e.pos != null and (e.tier == 1 or (e.tier == 2 and (Vector2(e.pos) - Vector2(pc.pos)).length() <= out_of)):
			check.append(id)
	world._tier_check = {"ids": ids, "tier": Entity.tier_rev, "moves": Entity.away_moves, "defs": defs, "at": pc.pos, "check": check}
	return check


## 0.46 (playtest: "Sleep took a good.. twelve seconds on the phone... it'll be because we have heaps
## of villagers now"): while the player sleeps the bubble closes in to `tiers.asleep_radius`
## (0: the sleeper alone), so the night near them runs as the settlement tier runs everywhere
## else, an hour at a time (63 people: a night ~7x faster on the dev PC). Not while there is danger
## within the bubble's usual reach: a hostile (a wolf, a raider at the store), a raid on its way
## (`ai.raid`) or a fight; then everyone near comes back into the bubble, so a raid at night
## still plays out in full (Rouse.on_sight: the one awake who sees raiders wakes the house).
## On waking the bubble opens again at the next minute and promotion puts each where what they
## were doing puts them (in bed, by the fire). Nothing saved: it follows the player's sleep.
## 0.46.1 (playtest: "whenever i rest, when i wake, none of the villagers are visible until I
## move and then they all appear at once"): the bubble that closed in while the player slept
## opens again the moment they wake, not at the next game minute (time stands still on waking,
## so that minute only came with the first step).
static func player_woke(world, defs, e) -> void:
	if e != null and e.id == world.pc and defs.config.tiers.has("asleep_radius"):
		update(world, defs)


static func closed_in(world, defs, pc) -> bool:
	if pc == null or not pc.alive or pc.pos == null or pc.action == null or String(pc.action.type) != "sleep":
		return false
	if not defs.config.tiers.has("asleep_radius"):
		return false
	var r: float = float(defs.config.tiers.bubble_radius) + float(defs.config.tiers.hysteresis)
	for id in world.entity_ids():
		var o = world.entities[id]
		if not o.alive or o.pos == null or o == pc:
			continue
		if not (o.hostile or not o.combat.is_empty() or (o.kind == "person" and o.ai.has("raid"))):
			continue
		if (Vector2(o.pos) - Vector2(pc.pos)).length() <= r:
			return false
	return true


## A kept animal leaving the bubble: out of any fight, where it stands (a penned one is
## remembered as penned, so promotion puts it back in the pen).
static func demote_animal(world, defs, e) -> void:
	world._defs = defs
	var before := _snapshot(world) if world.checks else {}
	Combat.leave_combat(world, e)
	e.action = null
	e.t2 = {"penned": Livestock.penned_now(world, defs, e)}   # (0.68: never a cat)
	e.tier = 2
	_verify(world, defs, before, "demoting the " + e.name.to_lower())


## A kept animal coming back into the bubble: in its pen if it was penned, else where the
## hours left it.
static func promote_animal(world, defs, e) -> void:
	var before := _snapshot(world) if world.checks else {}
	e.pos = Livestock.placement(world, defs, e)
	e.tier = 1
	_verify(world, defs, before, "promoting the " + e.name.to_lower())


## Leaving the bubble: a walk ends at its destination, work in progress is kept as time
## toward its next round, a chat ends; sleep goes on.
static func demote(world, defs, e) -> void:
	world._defs = defs
	var before := _snapshot(world) if world.checks else {}
	Combat.leave_combat(world, e)  # a fight doesn't follow them out of the bubble
	if not Lazy.l("res://sim/systems/haulage.gd").on(e):   # (1.5: a trader's oxcart is driven on, Haulage.hour)
		Lazy.l("res://sim/systems/rafts.gd").land(world, defs, e)   # 0.62: set ashore, the raft left on the water (systems/rafts.gd)
	if e.ai.has("haul") and e.id != world.pc:
		Lazy.l("res://sim/systems/piles.gd").set_down(world, defs, e)   # 0.72: a pile's things carried in at once (the hours have no carrying)
	var a = e.action
	e.t2 = {"activity": e.ai.get("goal", "idle")}
	if a != null:
		match a.type:
			"walk":
				if not a.path.is_empty():
					var dest: Vector2i = Lazy.l("res://sim/systems/roads.gd").dest(a)   # 0.62.1: a stage's walk ends where the way does
					# 0.45 (playtest: "corwen glitched into the homestead, appearing and disappearing"):
					# someone walking toward the player who drops out of the bubble (the player walked
					# off, or a promotion had put them far away) used to be set down at the walk's end,
					# beside the player: promoted the next minute, demoted again, a flicker a minute.
					# A walk that ends back inside the bubble stops where they are.
					if not _ends_in_bubble(world, defs, e, dest):
						e.pos = dest
				e.action = null
			"work":
				e.t2["work"] = {"process": a.process, "progress": float(a.progress)}
				e.action = null
			"chat":
				var o = world.entities.get(int(a.with))
				if o != null and o.action != null and o.action.type == "chat" and int(o.action.with) == e.id:
					o.action = null
				e.action = null
			"sleep":
				e.t2.activity = "sleep"
			_:
				e.action = null
	e.tier = 2
	_verify(world, defs, before, "demoting " + e.name)


## Coming back into the bubble: placed where what they were doing puts them, on open
## ground; then the full simulation carries on.
static func promote(world, defs, e) -> void:
	var before := _snapshot(world) if world.checks else {}
	e.pos = placement(world, defs, e)
	if e.action != null and e.action.type != "sleep":
		e.action = null
	e.tier = 1
	e.ai["next_think"] = 0
	e.ai["idle_until"] = 0
	if e.ai.has("raid"):
		Raids.came_in(world, defs, e)   # 0.79: raiders for home come into sight: said once a raid
	_verify(world, defs, before, "promoting " + e.name)


## Whether a demotion (by distance) would set someone down back inside the bubble:
## they are beyond the demotion distance, the place is within the promotion one.
static func _ends_in_bubble(world, defs, e, at: Vector2i) -> bool:
	var pc = world.pc_entity()
	if pc == null or pc.pos == null:
		return false
	var r: float = defs.config.tiers.bubble_radius
	var h: float = defs.config.tiers.hysteresis
	return (Vector2(e.pos) - Vector2(pc.pos)).length() > r + h and (Vector2(at) - Vector2(pc.pos)).length() <= r


## Where a promoted person is set down: by what they were doing (`_placement`), but never
## outside the bubble. 0.45: a friend calling on the player was promoted as they came near
## and put back in their bed in Brackenford, 150 tiles off (their activity was "calling",
## which nothing placed), demoted the next minute, and so on: "appearing and disappearing".
## Anyone coming into the bubble is where the hours have brought them, so a spot their
## activity names that lies outside it gives way to that.
static func placement(world, defs, e) -> Vector2i:
	if e.pos != null and e.ai.get("raft") is Dictionary and String(e.ai.raft.get("type", "")) == "oxcart":   # 1.5: at the reins, on the road
		return e.pos
	var at := _placement(world, defs, e)
	var pc = world.pc_entity()
	if pc == null or pc.pos == null or e.pos == null or pc.id == e.id:
		return at
	var r: float = defs.config.tiers.bubble_radius
	if (Vector2(at) - Vector2(pc.pos)).length() <= r or (Vector2(e.pos) - Vector2(pc.pos)).length() > r:
		return at
	if world.map.walkable(e.pos):
		return e.pos
	var near := Places.free_beside(world, Rect2i(e.pos, Vector2i.ONE), e.pos)
	return near if near.x >= 0 else at


## 0.79 (the designer: "They just kind of appeared one by one in the homestead and got
## insta-popped each time. No notifications or anything, just a fight."): an hour away is a
## jump of a whole hour's road (`Movement.tiles_an_hour`, ~120 tiles on open ground), so the
## step that crossed the bubble's edge set a raider down on the store, and the next minute's
## `update` promoted them there. An abstract step from outside the bubble stops at the first
## tile of its way inside it (within `bubble_radius` of the player: where `update` promotes),
## and the rest of the road is walked at full detail. The path is the one `Roads.toward` takes,
## tile for tile, so a step that never comes near the player is exactly what it was. Raiders,
## far traders, callers, a band's leader and mustering members, tithes and teacher-seekers all
## step with this (`Raids._toward`).
static func toward(world, defs, from: Vector2i, to: Vector2i, tiles: int) -> Vector2i:
	if from == to:
		return to
	var path: Array = Lazy.l("res://sim/systems/roads.gd").stage(world.map, from, to)
	if path.is_empty():
		return edge(world, defs, from, to if world.map.walkable(to) else from)
	var n := mini(tiles, path.size())
	var rim := _rim(world, defs, from)
	if not rim.is_empty():
		for i in n:
			if (Vector2(path[i]) - rim[0]).length() <= rim[1]:
				n = i + 1
				break
	Lazy.l("res://sim/systems/imprint.gd").tread(world, defs, from, path, n)   # 1.6 (land_shows_kind): the way worn as it is in sight
	return path[n - 1]


## 0.79: the bubble a step from `from` must stop at: [the player's position, bubble_radius], or
## [] when there is none to stop at (no player on the map, `from` already inside it, or a skip).
static func _rim(world, defs, from: Vector2i) -> Array:
	if defs == null or world.skipping:
		return []   # (a skip has no bubble to walk into: it runs as it did)
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null:
		return []
	var r: float = float(defs.config.tiers.bubble_radius)
	var c := Vector2(pc.pos)
	if (Vector2(from) - c).length() <= r:
		return []
	return [c, r]


## 0.79: whether `p` lies within the bubble's promotion distance of the player.
static func in_bubble(world, defs, p: Vector2i) -> bool:
	var pc = world.pc_entity()
	return pc != null and pc.pos != null and (Vector2(p) - Vector2(pc.pos)).length() <= float(defs.config.tiers.bubble_radius)


## 0.79: a jump with no road to it (a camp moved, a recruit joining one): from `from` outside the
## bubble to `at` inside it ends instead on the first walkable tile of the straight line between
## them inside the bubble. `at` when it doesn't cross in.
static func edge(world, defs, from: Vector2i, at: Vector2i) -> Vector2i:
	var rim := _rim(world, defs, from)
	if rim.is_empty() or (Vector2(at) - rim[0]).length() > rim[1]:
		return at
	var steps: int = maxi(absi(at.x - from.x), absi(at.y - from.y))
	for i in range(1, steps + 1):
		var p := Vector2i((Vector2(from).lerp(Vector2(at), float(i) / float(steps))).round())
		if (Vector2(p) - rim[0]).length() <= rim[1] and world.map.walkable(p):
			return p
	return at


## 0.79: someone set down at `to` by a jump (Groups.relocate, Bands.take_in): from away, into the
## bubble, they arrive at its edge on the road there instead (`edge`), on their way (activity
## "travel", which promotion keeps them at), and walk the rest. In the bubble already, as before.
static func arrive(world, defs, e, to: Vector2i) -> void:
	if e.tier == 1 or e.pos == null or e.id == world.pc:
		e.pos = to
		return
	var at := edge(world, defs, e.pos, to)
	if at != to:
		e.t2["activity"] = "travel"
	e.pos = at


static func _placement(world, defs, e) -> Vector2i:
	world._defs = defs
	var home := Places.home_area(world, e)
	var anchor := _anchor(world, e, home)
	var act: String = e.t2.get("activity", "")
	var want := anchor
	if (e.ai.has("follow") or e.ai.has("abroad")) and e.pos != null:
		want = e.pos   # 0.67: out with a band (asleep beside its leader too), or back from beyond a gate: where the hours left them
	elif e.action != null and e.action.type == "sleep" and e.bed != null:
		want = e.bed
	elif act == "tend_fire":
		var f = Places.fire(world, defs, home)
		if f != null:
			want = Places.beside(world, defs, f, anchor)
	elif act == "travel":
		want = e.pos  # a raider on the road: where the hours have brought them
	elif e.t2.has("spot"):
		want = Vector2i(e.t2.spot[0], e.t2.spot[1])
	elif act == "drink":
		want = AI.nearest_drink_spot(world, defs, anchor)
	if world.map.walkable(want):
		return want
	var near := Places.free_beside(world, Rect2i(want, Vector2i.ONE), want)
	return near if near.x >= 0 else world.map.spawn


## Where someone is when nothing else says: the warmest spot to sleep (their bed, or by a
## lit hearth if their own is out), else the middle of home.
static func _anchor(world, e, home: Rect2i) -> Vector2i:
	if e.bed != null:
		return Places.warm_spot(world, _defs_of(world), e, home)
	if home.size != Vector2i.ZERO:
		return home.get_center()
	return e.pos


## Tiers' helpers get no defs handle in _anchor's callers; the world keeps one for them.
static func _defs_of(world):
	return world._defs


# --- the settlement tier's hour ----------------------------------------------------------

static var choose_usec := 0   # how long the last step's AI.choose took (for the profiler)

static func step(world, defs, e) -> void:
	if step_needs(world, defs, e):
		step_think(world, defs, e)


## 0.72.1 (speed): the hour's step in two (Sim.step_some takes them in a frame each when it must,
## and the household's wants between, Hour): its needs, breaks, the roads and sleep first; true
## when the hour's choice follows (`step_think`), at their anchor.
static func step_needs(world, defs, e) -> bool:
	world._defs = defs
	choose_usec = 0
	if e.ai.has("undead"):
		return false   # 0.31+: a thrall away from the player keeps where it is (it follows its master in the bubble)
	Needs.tick(world, defs, e, STEP)
	if not e.alive:
		return false
	Combat.rest_tick(world, defs, e, STEP)
	Breaks.tick(world, defs, e, STEP)
	if Lazy.l("res://sim/systems/cold.gd").hour(world, defs, e):   # 1.3.2 (cold_shelter): chilled through on the road: a hearth, or a fire of their own, first
		return false
	if Raids.hour_away(world, defs, e):  # on the road to or from a raid: nothing else this hour
		return false
	if Kindness.hour_away(world, defs, e):  # 0.17: a friend on the road to call on the player
		return false
	if e.ai.has("seek_lesson") and Lazy.l("res://sim/systems/surplus.gd").hour_away(world, defs, e):  # 1.0: sent by the household for a lesson, on the road to the teacher
		return false
	if e.ai.has("seek_magic") and Lazy.l("res://sim/systems/traits.gd").hour_away(world, defs, e):  # 1.3.2: on the way to whoever could teach them a spell
		return false
	if e.ai.has("seeing") and Lazy.l("res://sim/systems/company.gd").hour_away(world, defs, e):  # 1.6: on the way to see somebody
		return false
	if (e.ai.has("follow") or e.ai.has("sally")) and Lazy.l("res://sim/systems/orders.gd").hour_away(world, defs, e):  # 0.79: a band under orders (camp, wait, free time, feeding themselves)
		return false
	if Lazy.l("res://sim/systems/trip.gd").hour_away(world, defs, e):  # 0.67: out with a band, beyond a gate, or on the way to its leader
		return false
	if e.ai.has("tithe") and Lazy.l("res://sim/systems/pacts.gd").hour_away(world, defs, e):  # 0.69: a tithe on the road to the protector's
		return false
	if e.ai.has("round") and Lazy.l("res://sim/systems/rounds.gd").hour_away(world, defs, e):  # 0.85: a village's trader on the road
		return false
	if e.ai.has("escort") and Lazy.l("res://sim/systems/escort.gd").hour_away(world, defs, e):  # 1.6: guarding a load on the road
		return false
	if e.ai.has("cure") and Lazy.l("res://sim/systems/cure.gd").hour_away(world, defs, e):  # 1.7: on the way to be healed, or lying there
		return false
	if e.ai.has("lay") and Lazy.l("res://sim/systems/waylay.gd").hour_away(world, defs, e):  # 1.6: a band's, out for a load on the road
		return false
	if e.ai.has("scout") and Lazy.l("res://sim/systems/scouts.gd").hour_away(world, defs, e):  # 1.6: a band's, on the way to look a village over
		return false
	Sleep.collapse_if_spent(world, defs, e)
	if e.action != null and e.action.type == "sleep":
		Sleep.maybe_wake(world, defs, e)
		if e.action != null:
			e.t2.activity = "sleep"
			e.pos = _anchor(world, e, Places.home_area(world, e))
			return false
	if e.ai.has("trader"):
		Lazy.l("res://sim/systems/piles.gd").visitor_hour(world, defs, e)   # 0.72: a trader staying at a stop tidies its piles by day (a guest's chore)
	if Far.hour_away(world, defs, e):  # slice 7: a trader on their round: the road, a stay, the road home
		return false
	e.pos = _anchor(world, e, Places.home_area(world, e))
	e.t2.erase("spot")
	return true


## 0.72.1 (speed): an away hour's step a part at a time (Sim.step_some, between frames, nothing
## else done in between): the needs (`step_needs`); then the choice, a part at a time (0.74:
## AI.Think, the household's wants among its parts, at their moment in it); then its doing
## (`step_do`). The same step as `step`, taken in pieces.
class Hour extends RefCounted:
	var e
	var part := 0    # 0 the needs, 1 the choice (a part at a time), 2 its doing
	var think = null  # AI.Think
	var goal := {}


static func hour_of(e) -> Hour:
	var h := Hour.new()
	h.e = e
	return h


## True once the hour's step is done.
static func hour_step(world, defs, h: Hour) -> bool:
	match h.part:
		0:
			if not step_needs(world, defs, h.e):
				return true
			h.think = AI.think_of(h.e)
			h.part = 1
			return false
		1:
			if AI.think_step(world, defs, h.think):
				h.goal = h.think.best
				choose_usec = h.think.usec
				h.part = 2
			return false
	step_do(world, defs, h.e, h.goal)
	return true


## Which part comes next (for Sim's estimates of what each takes): the choice's as AI.think_part
## numbers them; the needs 0, the doing 2.
static func hour_part(h: Hour) -> int:
	return AI.think_part(h.think) if h.part == 1 else h.part


## 0.72.1: the hour's choice and its doing (after `step_needs`).
static func step_think(world, defs, e) -> void:
	step_do(world, defs, e, step_choose(world, defs, e))


## 0.72.1: the hour's choice (`step_think`'s first half)...
static func step_choose(world, defs, e) -> Dictionary:
	var t_choose := Time.get_ticks_usec()
	var goal: Dictionary = AI.choose(world, defs, e)
	choose_usec = Time.get_ticks_usec() - t_choose
	return goal


## ...and its doing.
static func step_do(world, defs, e, goal: Dictionary) -> void:
	var home := Places.home_area(world, e)
	e.ai["goal"] = goal.name
	Lazy.l("res://sim/systems/undertakings.gd").whose(e, goal)   # 1.6: as in the bubble, the village's work or only their own
	Lazy.l("res://sim/systems/habits.gd").chose(world, e, goal, 1.0)
	AI.Claims.take(world, e, goal)   # 0.43: the hour's job is theirs: housemates stepping later this hour see it
	e.t2.activity = goal.name
	AI.Carts.hour(world, defs, e, goal)   # 0.65: the household's cart taken for a haul worth it, or put back (systems/carts.gd)
	Lazy.l("res://sim/systems/trip_kit.gd").put_back_away(world, defs, e, home)   # 1.2: a sumpter pack back on the shelf after its trip
	match goal.name:
		"satisfy":
			_satisfy(world, defs, e, goal.need, home)
		"sleep":
			if e.bed == null:   # 0.45: a traveller takes a bed a household has left open (systems/hospitality.gd)
				var gb: Vector2i = Lazy.l("res://sim/systems/hospitality.gd").guest_bed(world, defs, e)
				if gb.x >= 0:
					e.pos = gb
			Sleep.start(world, e, false)
			e.t2.activity = "sleep"
		"warm", "idle":   # at their anchor: in bed, under the roof
			Lazy.l("res://sim/systems/indoors.gd").hour(world, defs, e)   # 1.6 (indoors_together): with whoever else sits there
		"go_home":
			e.ai.erase("homeward")   # 0.66: back from a sally: at their anchor, home (systems/sally.gd)
			if Places.home_area(world, e).size == Vector2i.ZERO and Lazy.l("res://sim/systems/atlas.gd").away_home(world, e) != "":
				e.ai["homeward"] = world.time   # (Atlas.cross_home clears it)
				Lazy.l("res://sim/systems/atlas.gd").cross_home(world, defs, e)   # 0.83.3: out of sight, a home on another map: they go over
		"muster":
			pass   # 0.67: (the hour's walk to the band's leader is Trip.hour_away's, above)
		"tend_fire":
			_tend_fire(world, defs, e, home)
		"tend_lamp":   # 0.50.3: a few firewood from a store at home onto the torch
			_tend_lamp(world, defs, e, home)
		"feed_smelter":   # 1.5 (smelter_heat)
			Lazy.l("res://sim/systems/smelter_heat.gd").feed_now(world, defs, e, home)
		"wake_lantern":   # 0.98 (oak_lantern): the home's glow-lantern sung awake, at once (systems/oaksong.gd)
			Lazy.l("res://sim/systems/village_lights.gd").wake_away(world, defs, e, home)   # (1.5: or a light cast into it)
		"gather_food":
			_gather(world, defs, e, home)
		"stock_firewood":
			var spot := AI._nearest_tag_spot(world, defs, e.pos, "forest", "chop_firewood", e)
			if spot.x >= 0:
				_work_hour(world, defs, e, "chop_firewood", spot)
			_deposit(world, defs, e, home)
		"preserve":  # 0.28: an hour at the rack: a round dried, from the store into the store
			var pstore = Places.store(world, defs, e, home)
			var pj: Dictionary = Lazy.l("res://sim/systems/preserve.gd").job(world, defs, e, home, pstore)
			if not pj.is_empty():
				Lazy.l("res://sim/systems/preserve.gd").dry(world, defs, e, pstore, pj, 1)
		"cook_meal":   # 0.84 (folk): the household's meals for the day, an hour at the hearth (systems/preserve.gd)
			var mstore = Places.store(world, defs, e, home)
			var P = Lazy.l("res://sim/systems/preserve.gd")
			var mj: Dictionary = P.meal_job(world, defs, e, home, mstore, true)
			if not mj.is_empty():
				P.cook_meals(world, defs, e, mstore, mj, mini(int(mj.rounds), maxi(1, int(60.0 / maxf(1.0, float(mj.minutes))))))
		"put_away":
			_deposit(world, defs, e, home)
		"stock_clothes":
			_clothes_hour(world, defs, e)
		"smith":  # slice 6: the settlement's axe, an hour at a time: inputs from the store (poles from the land), the forge lit, the work
			_smith_hour(world, defs, e, home)
		"make_tool":  # 0.54.2: a tool the household's work wants (systems/tools.gd): stone by hand, iron at the forge
			_smith_hour(world, defs, e, home, true)
		"farm":  # slice 4: an hour at the field (the seed fetched from the store), the harvest put away
			var spot := Farming.tier2_spot(world, defs, e, goal.job, home)
			if spot.x >= 0:
				_work_hour(world, defs, e, String(goal.job.pid), spot)
				_deposit(world, defs, e, home)
		"tend_animals":  # slice 5: the herd fed or milked at once; hay cut an hour at a time at a meadow and put away
			if String(goal.job.kind) == "fodder":
				var spot := AI._nearest_tag_spot(world, defs, e.pos, String(goal.job.tag), String(goal.job.pid), e)
				if spot.x >= 0:
					_work_hour(world, defs, e, String(goal.job.pid), spot)
				Livestock.deposit_fodder(world, defs, e, home)
			else:
				Livestock.tier2_tend(world, defs, e, goal.job, home)
		"build":
			_labour(world, defs, e, int(goal.plan))
		"help":
			if e.ai.commit.has("plan"):   # (0.43: a hand with someone's gathering is a thing of the bubble)
				_labour(world, defs, e, int(e.ai.commit.plan))
		"company":
			_company(world, defs, e)
		"assign":
			for b in world.bonds:
				if b.id == int(goal.bond):
					Requests.assign(world, b, e)
					b.state["next_task"] = world.time + Clock.DAY
					world.record("task_given", [e.id, b.b], {"process": b.state.task.process})
		"job":
			_job(world, defs, e)
		"stock_water":   # 0.37: the household's priorities, an hour at a time
			_water_hour(world, defs, e, String(goal.item), home)
		"supply_plan":
			_supply_hour(world, defs, e, int(goal.plan), String(goal.item), home)
		"hunt_game":   # 0.86: game loose at home: the hour's hunt (systems/hunt_chore.gd)
			Lazy.l("res://sim/systems/hunt_chore.gd").hour(world, defs, e, int(goal.get("target", -1)))
		"plan_build":
			if AI.Priorities.plan(world, defs, e, String(goal.type), int(goal.get("on", -1)), bool(goal.get("mend", false))) != "":
				AI._bench(world, e, "plan_build:" + String(goal.type))   # (1.5: as AI.act)   # 0.46: `on`, an upgrade (0.47: `mend`, a mend)
		"keep_store":
			var kstore = AI.keep_store_of(world, defs, e, int(goal.get("store", -1)))   # 0.43: the store with food going off
			if kstore != null:
				e.pos = AI._beside(world, defs, kstore, e.pos)
				_do(world, defs, e, {"type": "cast", "spell": AI.Priorities.KEEP})
		"rite":   # 0.50: tending the strained land at home (systems/strain.gd; 0.58: the spell, cast whole in the hour)
			Lazy.l("res://sim/systems/strain.gd").tend_now(world, defs, e)
		"enchant":   # 0.64: an enchantment laid, whole in the hour (systems/enchant.gd)
			Lazy.l("res://sim/systems/enchant.gd").now(world, defs, e, goal.job)
		"arm":
			var held: Array = e.inventory.duplicate(true)
			var stood = e.pos
			_arm_hour(world, defs, e, home)
			if e.action == null and e.pos == stood and e.inventory == held:
				AI._bench(world, e, "arm")   # (1.5: as AI.act)
		"remedy":   # 0.46: a dose given, or a remedy brewed at the home fire (systems/remedies.gd)
			Lazy.l("res://sim/systems/remedies.gd").act_away(world, defs, e, goal.job)
		"take_apart":   # 0.46: a spare thing taken apart for its parts (systems/unmake.gd)
			Lazy.l("res://sim/systems/unmake.gd").act_away(world, defs, e, goal.job)
		"feast":   # 0.39: by the hearth at home, and the feast (systems/comfort.gd)
			Lazy.l("res://sim/systems/comfort.gd").act_away(world, defs, e)
		"worship":   # 0.60: the hour at the house of prayer (systems/worship.gd)
			Lazy.l("res://sim/systems/worship.gd").act_away(world, defs, e)
		"see_friend":   # 1.6: they set out to see somebody, and keep to it hour by hour (systems/company.gd)
			Lazy.l("res://sim/systems/company.gd").act_away(world, defs, e, goal)
		"seek_teacher":   # 0.41: an hour's walk toward the caster; beside them, a talk
			var st = world.entities.get(int(goal.target))
			if st != null and st.alive and st.pos != null:
				if bool(goal.get("paid", false)):   # 1.0: a lesson paid for (systems/surplus.gd)
					Lazy.l("res://sim/systems/surplus.gd").hour_away(world, defs, e)
				else:   # 1.3.2: they set out, and keep to it hour by hour (Traits.hour_away, from step_needs)
					Lazy.l("res://sim/systems/traits.gd").set_out(world, e, st)
					Lazy.l("res://sim/systems/traits.gd").hour_away(world, defs, e)
		"textiles":   # 0.54: an hour's spinning, weaving or sewing from the stores at home (systems/textiles.gd)
			Lazy.l("res://sim/systems/textiles.gd").act_away(world, defs, e, goal.job)
		"be_kind":   # 1.6 (long_to_be_loved; systems/wishes.gd)
			Lazy.l("res://sim/systems/wishes.gd").act_away(world, defs, e, goal)
		"own_stall":   # 1.6 (own_stall_sells; systems/riches.gd)
			Lazy.l("res://sim/systems/riches.gd").act_away(world, defs, e, goal)
		"longing":   # 1.6: an hour at a craft for what they want for themselves, or fetching what it lacks (systems/longing.gd)
			if bool(goal.job.gather):
				var ltag := String(defs.get_def("processes", String(goal.job.pid)).get("requires", {}).get("terrain_tag", ""))
				var lspot := AI._nearest_tag_spot(world, defs, e.pos, ltag, String(goal.job.pid), e) if ltag != "" else Vector2i(-1, -1)
				if lspot.x >= 0:
					_work_hour(world, defs, e, String(goal.job.pid), lspot)
				else:
					AI._bench(world, e, "longing")
				_deposit(world, defs, e, home)
			else:
				Lazy.l("res://sim/systems/longing.gd").act_away(world, defs, e, goal)
		"home_craft":   # 0.61: an hour stitching pelts into a hide from the stores (systems/home_crafts.gd)
			Lazy.l("res://sim/systems/home_crafts.gd").act_away(world, defs, e, goal.job)
		"tailor":   # 0.74: an hour toward the household's better clothes, from the stores (systems/tailoring.gd)
			Lazy.l("res://sim/systems/tailoring.gd").act_away(world, defs, e, goal.job)
		"ret_hemp":   # 0.68: hemp laid in the water near home, or lifted out, at once (systems/hemp.gd)
			Lazy.l("res://sim/systems/hemp.gd").act_away(world, defs, e, goal.job)
		"write_plan":   # 0.68: an hour of a scribe's writing (systems/calligraphy.gd)
			Lazy.l("res://sim/systems/calligraphy.gd").act_away(world, defs, e, goal.job)
		"gather_dye":   # 1.3: an hour gathering a dye plant (systems/dyes.gd)
			Lazy.l("res://sim/systems/dyes.gd").act_away(world, defs, e, goal.job)
		"cartographer":   # 1.3: a map written and posted at once (systems/cartography.gd)
			Lazy.l("res://sim/systems/cartography.gd").act_away(world, defs, e, goal.job)
		"sow_sward":   # 0.68: an hour sowing fescue in the pens, seed from the pack, the stores or the land (systems/sward.gd)
			Lazy.l("res://sim/systems/sward.gd").act_away(world, defs, e, goal.job)
		"make_cart":   # 0.65: an hour cutting poles for the handcart, or making it from the stores (systems/carts.gd)
			AI.Carts.act_away(world, defs, e, goal.job)
		"lay_paths":   # 0.53: an hour laying earth paths between the buildings of home (systems/paths.gd)
			if goal.has("own"):   # 1.6 (pave_the_village): in stone, because they want it (systems/wishes.gd)
				Lazy.l("res://sim/systems/wishes.gd").pave(world, defs, e, Lazy.l("res://sim/systems/paths.gd").HOUR_TILES)
			else:
				Lazy.l("res://sim/systems/paths.gd").hour_away(world, defs, e)
		"pick_up":   # 0.95: what they put down for a fight, taken up again at once (systems/carts.gd)
			AI.Carts.pick_up_now(world, defs, e)
		"tidy_piles":   # 0.72: an hour carrying the piles left lying at the place into its stores (systems/piles.gd)
			Lazy.l("res://sim/systems/piles.gd").act_away(world, defs, e, goal.job)
		"plant":   # 0.54: an hour taking a sapling or cuttings about home and planting it (systems/saplings.gd)
			Lazy.l("res://sim/systems/saplings.gd").hour_away(world, defs, e)
		"tend_planting":   # 0.54.1: an hour tending the young plantings of home (systems/saplings.gd)
			Lazy.l("res://sim/systems/saplings.gd").tend_hour(world, defs, e)
		"drill":   # 0.52: an hour beside the yard or the butts at home (systems/training.gd)
			var dspot: Vector2i = Lazy.l("res://sim/systems/training.gd").spot(world, defs, e, goal)
			if dspot.x >= 0:
				_work_hour(world, defs, e, String(goal.process), dspot)
		"clear_land":   # 0.54: an hour felling or grubbing out the woods about home (systems/bent.gd)
			Lazy.l("res://sim/systems/bent.gd").clear_hour(world, defs, e)
		"ford":   # 0.72.1: an hour breaking up a ford's stones, or the bridge laid in its place (systems/fords.gd)
			Lazy.l("res://sim/systems/fords.gd").hour(world, defs, e)
		"pursue_aim":   # 0.37: a life's aim, practised an hour at a time; what it gives goes home
			var apid := String(goal.process)
			var atag := String(defs.get_def("processes", apid).get("requires", {}).get("terrain_tag", ""))
			var aspot := AI._nearest_tag_spot(world, defs, e.pos, atag, apid, e) if atag != "" else Vector2i(-1, -1)
			if aspot.x >= 0:
				_work_hour(world, defs, e, apid, aspot)
			_deposit(world, defs, e, home)
		_:
			pass


static func _do(world, defs, e, cmd: Dictionary) -> String:
	cmd["who"] = e.id
	cmd["ai"] = true
	return Commands.apply(world, defs, cmd)


## Food from the pack, else from the home store, else gathered; water from the stream
## (both homes are beside one: the hour is the trip).
static func _satisfy(world, defs, e, need: String, home: Rect2i) -> void:
	var prop: String = defs.get_def("needs", need).get("satisfied_by", "")
	if e.id != world.pc and prop != "":   # 0.45: a guest eats and drinks where a household shares (as AI._as_guest)
		var Host = Lazy.l("res://sim/systems/hospitality.gd")
		var shared = Host.store_for(world, defs, e, prop)
		if shared == null and prop == "hydration":
			shared = Host.well_for(world, defs, e)
		if shared != null:
			var by := Places.beside(world, defs, shared, e.pos)
			if by.x >= 0:
				e.pos = by
				if _do(world, defs, e, {"type": "satisfy", "need": need}) == "":
					return
	# 0.50.3: what in a store at home will spoil before anything in the pack is eaten first
	# (the hour is the trip, as for water); else the pack, as before.
	var keep: Dictionary = Lazy.l("res://sim/systems/livestock.gd").herd_keep(world, defs, Places.home_id(world, e)) if prop == "nutrition" else {}   # 0.87: the herd's grain kept back
	var soonest: Array = Places.food_first(world, defs, home, prop, keep) if prop != "" and home.size != Vector2i.ZERO else []
	if prop == "nutrition" and home.size != Vector2i.ZERO:
		# 0.63 (the far band: hunted meat lay raw in their packs while they starved): what must be
		# cooked is cooked at the home fire first, as the day step's band does (Groups._person_day)
		for hf in Places.fires_in_use(world, defs, home):
			if Fire.lit(hf):
				Lazy.l("res://sim/systems/preserve.gd").cook_pack(world, defs, e)
				break
	if prop == "nutrition" and home.size != Vector2i.ZERO:   # 1.7.1 (eat_varied): as AI._for_the_plate, the hour the trip
		var Comfort = Lazy.l("res://sim/systems/comfort.gd")
		for i in Comfort.TABLE_STOPS:
			var stop: Array = Comfort.table_stop(world, defs, e, home, keep, soonest)
			if stop.is_empty():
				break
			for item in stop[1]:
				Inventory.give(e.inventory, item, Inventory.take(stop[0].storage, item, 1))
	if Places.store_before_pack(defs, soonest, e.inventory, prop):
		var sst: Dictionary = soonest[1]
		Inventory.give(e.inventory, sst.item, Inventory.take(soonest[0].storage, sst.item, mini(mini(int(sst.qty), Lazy.l("res://sim/systems/comfort.gd").fill(world, defs, e, String(sst.item)) if prop == "nutrition" else 6), int(soonest[2]))))
	if _do(world, defs, e, {"type": "satisfy", "need": need}) == "":
		return
	if prop == "hydration":
		var well = AI.home_source(world, defs, home, prop)   # 0.35: a well at home
		e.pos = AI._beside(world, defs, well, e.pos) if well != null else AI.nearest_drink_spot(world, defs, e.pos)
		e.t2.activity = "drink"
		_do(world, defs, e, {"type": "satisfy", "need": need})
		return
	var first: Array = Places.food_first(world, defs, home, prop, keep)   # 0.38: every store at home, the soonest to spoil first
	if not first.is_empty():
		var st: Dictionary = first[1]
		var got := Inventory.take(first[0].storage, st.item, mini(mini(int(st.qty), 6), int(first[2])))
		Inventory.give(e.inventory, st.item, got)
		if _do(world, defs, e, {"type": "satisfy", "need": need}) == "":
			return
	_gather(world, defs, e, home)


## 0.50.3: a home's standing torch, an hour: wood from the pack or a store at home (none
## chopped for it), then fed. 0.72.1: a log each to every torch wanting its night's, as the
## pack and the store allow.
static func _tend_lamp(world, defs, e, home: Rect2i) -> void:
	var want: Array = Places.lamps_to_keep(world, defs, home)
	if want.is_empty():
		return
	for lamp in want:   # (0.77: each lamp its own fuel: a lantern takes charcoal only)
		var have := 0
		for st in e.inventory:
			if Places.lamp_takes(defs, lamp, String(st.item)):
				have += int(st.qty)
		var store = Places.lamp_store(world, defs, e, home, lamp) if have < Places.LAMP_NIGHT else null
		if store != null:
			for st in store.storage.duplicate():
				if have < Places.LAMP_NIGHT and Places.lamp_takes(defs, lamp, String(st.item)):
					var got := Inventory.take(store.storage, st.item, mini(st.qty, Places.LAMP_NIGHT - have))
					Inventory.give(e.inventory, st.item, got)
					have += int(got.qty)
		if have <= 0:
			continue
		e.pos = Places.beside(world, defs, lamp, e.pos)
		_do(world, defs, e, {"type": "feed_fire", "qty": mini(have, Places.LAMP_NIGHT), "fire": int(lamp.id)})


static func _tend_fire(world, defs, e, home: Rect2i) -> void:
	var f = AI._fire_to_tend(world, defs, e, home)   # 1.3: one low hearth each, as the bubble
	if f == null:
		return
	var store = Places.fuel_store(world, defs, e, home)   # 0.50 (firewood): wood in any store at home, the bed's first
	var want: int = AI.fire_top_up(world, defs, home)   # 0.79: a few days' wood a top-up (AI.FIRE_TOP_UP), an even share while short
	if _fuel(defs, e.inventory) < want and store != null:
		for st in store.storage.duplicate():
			if defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0) > 0.0:
				var got := Inventory.take(store.storage, st.item, mini(st.qty, want - _fuel(defs, e.inventory)))
				Inventory.give(e.inventory, st.item, got)
				break
	if _fuel(defs, e.inventory) > 0:
		e.pos = Places.beside(world, defs, f, e.pos)
		_do(world, defs, e, {"type": "feed_fire", "qty": want, "fire": int(f.id)})   # 0.37: this fire, by name
		return
	var spot := AI._nearest_tag_spot(world, defs, e.pos, "forest", "chop_firewood", e)
	if spot.x >= 0:
		_work_hour(world, defs, e, "chop_firewood", spot)
		_deposit(world, defs, e, home)


static func _gather(world, defs, e, home: Rect2i) -> void:
	var best_pid := ""
	var best_spot := Vector2i(-1, -1)
	var best_d := 1e9
	var cal: Dictionary = defs.config.calendar
	var keeping := AI.preparing(world, defs)
	var rich_v := -1.0
	var top: float = Work.Land.Years.land_mult(world, defs)
	var Bent = Lazy.l("res://sim/systems/bent.gd")   # 0.54: a village given to the woods weighs hunting and fishing up
	var home_id := Places.home_id(world, e)
	top *= Bent.food_work_mult(world, defs, home_id, "hunt_small_game") if defs.has("processes", "hunt_small_game") else 1.0
	var foods: Array = AI.household_foods(world, defs, e)
	top *= AI.best_hand(defs, e, foods)   # 0.60: as the bubble: their own hand at each weighs in
	var Catching = Lazy.l("res://sim/systems/catching.gd")   # 1.6 (success_catches)
	var stirred: bool = not keeping and not Catching.off and Lazy.l("res://sim/systems/longing.gd").fed(world, defs, home_id) >= 1.0
	top *= Catching.most() if stirred else 1.0
	for pid in foods:   # 0.46: not more of what won't keep than home can use
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", {})
		if not req.has("terrain_tag"):
			continue
		if req.has("season") and not Clock.season(world.time, cal) in req.season:
			continue
		if not keeping and rich_v >= 0.0 and AI._food_rate(defs, pid) * top <= rich_v:
			break   # 0.50: nothing further down could beat it, even on untouched ground
		var spot := AI._nearest_tag_spot(world, defs, e.pos, req.terrain_tag, pid, e)
		if spot.x >= 0 and (spot - e.pos).length() < best_d and rich_v < 0.0:
			best_pid = pid
			best_spot = spot
			best_d = (spot - e.pos).length()
		if keeping and best_pid != "":
			break  # before winter: the best-keeping food that can be found
		if not keeping and spot.x >= 0 and ((spot - e.pos).length() <= AI.WORTH_THE_WALK or Work.Land.wild(defs, pid)):
			# 0.24: as in the bubble: the richest food within a fair walk (the list is richest
			# first); 0.50: richest as the ground now gives it (systems/land.gd)
			var v: float = AI._food_rate(defs, pid) * Work.Land.mult_at(world, defs, pid, spot) * Bent.food_work_mult(world, defs, home_id, pid) * Work.yield_mult(defs, e, d) * (Catching.mult(world, e, pid) if stirred else 1.0)   # 0.60
			if v > rich_v:
				rich_v = v
				best_pid = pid
				best_spot = spot
	if best_pid != "":
		_work_hour(world, defs, e, best_pid, best_spot)
		_deposit(world, defs, e, home)
		Catching.home_day(world, e, best_pid, 1, Work.Land.mult_at(world, defs, best_pid, best_spot), Catching.AN_HOUR)


## An hour of a process at a spot: progress accrues (x capacity); each finished round is
## completed exactly as in the bubble (inputs, outputs, skill, the spot picked clean).
## Winter clothes, an hour at a time: gather what the craft needs, then make it at once.
static func _clothes_hour(world, defs, e) -> void:
	var pid := AI.clothing_process(defs, e, world)
	if pid == "":
		return
	var d: Dictionary = defs.get_def("processes", pid)
	for i in d.inputs:
		if Inventory.count(e.inventory, i.item) >= int(i.qty):
			continue
		var gpid := AI.gather_for(defs, i.item)
		var tag: String = defs.get_def("processes", gpid).get("requires", {}).get("terrain_tag", "")
		var spot := AI._nearest_tag_spot(world, defs, e.pos, tag, gpid, e) if tag != "" else Vector2i(-1, -1)
		if spot.x >= 0:
			_work_hour(world, defs, e, gpid, spot)
		return
	if d.get("sings_tree", false):   # 0.95: bark armour, sung beside the living tree nearest home, which it takes (the bubble's rule)
		var Oak = Lazy.l("res://sim/systems/oaksong.gd")
		var ts: Vector2i = Oak.tree_spot(world, defs, Oak.home_from(world, e))
		if ts.x < 0:
			return
		e.pos = ts
		e.t2["spot"] = [ts.x, ts.y]
		var c := Work.check(world, defs, e, pid)
		if c.why == "":
			Work._complete(world, defs, e, pid, c.source)
		return
	Work._complete(world, defs, e, pid, null)


## The settlement's axe (slice 6), like winter clothes: what the craft needs comes from the
## store, else an hour's gathering; the forge is lit from the pack or the store (by name:
## a forge beside a hut shares a ring); then the work, at once.
static func _smith_hour(world, defs, e, home: Rect2i, tools := false) -> void:
	var store = Places.store(world, defs, e, home)
	if store == null:
		return
	var pid := ""
	if tools:   # 0.54.2
		pid = Smithing.Tools.job(world, defs, e, home, store, "need")
		if pid == "":
			pid = Smithing.Tools.job(world, defs, e, home, store, "better")
	else:
		pid = Smithing.job(world, defs, e, home, store)   # 0.42: the axe, else the household's iron gear
	if pid == "":
		return
	var d: Dictionary = defs.get_def("processes", pid)
	var forge = null
	if String(d.get("requires", {}).get("station", "")) == Smithing.STATION:
		forge = Smithing.forge_at(world, defs, home)
		if forge == null:
			return
	for i in d.inputs:
		var short: int = int(i.qty) - Inventory.count(e.inventory, i.item)
		if short <= 0:
			continue
		Places.fetch_at(world, defs, home, i.item, short, e.inventory, store)   # 0.58: the forge's iron, from any store at home
		if Inventory.count(e.inventory, i.item) >= int(i.qty):
			continue
		var gpid := AI.gather_for(defs, i.item)
		var tag: String = defs.get_def("processes", gpid).get("requires", {}).get("terrain_tag", "") if gpid != "" else ""
		var spot := AI._nearest_tag_spot(world, defs, e.pos, tag, gpid, e) if tag != "" else Vector2i(-1, -1)
		if spot.x >= 0:
			_work_hour(world, defs, e, gpid, spot)
		return
	if forge == null:   # 0.54.2: a tool by hand, where they are; then into the store for the household
		if Work.check(world, defs, e, pid).why == "":
			Work._complete(world, defs, e, pid, null)
			Smithing.Tools.put_by(world, defs, e, String(d.outputs[0].item))
		return
	e.pos = Places.beside(world, defs, forge, e.pos)
	if not Fire.lit(forge):
		var own: Dictionary = Fire.own_feed(defs, forge, 1) if _fuel(defs, e.inventory) == 0 else {}
		if own.is_empty() or _do(world, defs, e, own) != "":   # 1.3 (fuel_store): the forge's own firewood first, straight onto its fire
			if _fuel(defs, e.inventory) == 0:
				var fs = forge if forge.has("storage") and _fuel(defs, forge.storage) > 0 else Places.fuel_store(world, defs, e, home)   # 0.58: the forge's charcoal, else any store at home
				for st in (fs.storage.duplicate() if fs != null else []):
					if defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0) > 0.0:
						var got := Inventory.take(fs.storage, st.item, 1)
						Inventory.give(e.inventory, st.item, got)
						break
			if _fuel(defs, e.inventory) == 0 or _do(world, defs, e, {"type": "feed_fire", "qty": 1, "fire": forge.id}) != "":
				return
	if Work.check(world, defs, e, pid).why == "":
		Fire.stoke(world, defs, forge, Work.labour_seconds(defs, e, pid, world))   # 0.91.1: the round's labour at full burn (banked after)
		Work._complete(world, defs, e, pid, null)
		Smithing.Tools.put_by(world, defs, e, String(d.outputs[0].item))   # 0.54.2: a forged tool is the household's
		for sp in Lazy.l("res://sim/systems/arms.gd").spare(defs, e):   # 0.42: what isn't the smith's own goes to the store (0.58: the one it belongs in)
			var sin = Places.store_for(world, defs, e, home, String(sp[0]))
			Inventory.move(e.inventory, (sin if sin != null else store).storage, String(sp[0]), int(sp[1]))


static func _work_hour(world, defs, e, pid: String, spot: Vector2i, from_home := true) -> void:
	Smithing.Tools.fetch(world, defs, e, defs.get_def("processes", pid))   # 0.54.2: the household's tool for it, from the store
	Smithing.Tools.take_up(defs, e, defs.get_def("processes", pid))
	e.pos = spot
	e.t2["spot"] = [spot.x, spot.y]
	var w: Dictionary = e.t2.get("work", {})
	if w.get("process", "") != pid:
		w = {"process": pid, "progress": 0.0}
	var walk := 1.0   # 0.50 (systems/land.gd): ground far from home costs the walk there and back, as in the bubble
	if Work.Land.wild(defs, pid) and from_home:   # (0.79: a band foraging on the road works where it is: no walk from home)
		var harea := Places.home_area(world, e)
		if harea.size.x > 0:
			walk = Work.Land.travel(defs, Vector2(spot - harea.get_center()).length())
	w.progress = float(w.progress) + STEP * Needs.work_capacity(defs, e) * walk   # 0.50.3: tired, slower
	var labour: float = defs.get_def("processes", pid).labour_minutes * 60.0 * Work.aided(defs, e, defs.get_def("processes", pid), "labour_mult") \
			* AI.Carts.labour_mult(world, defs, e, defs.get_def("processes", pid))   # 0.43: a knife at the reeds; 0.65: fewer runs home pushing a cart
	while w.progress >= labour:
		var c := Work.check(world, defs, e, pid)
		if c.why != "":
			w.progress = minf(float(w.progress), labour)   # 0.63: refused hours don't bank rounds for later
			break
		Work._complete(world, defs, e, pid, c.source)
		w.progress -= labour
	e.t2["work"] = w


## Puts what they've gathered into the home store, keeping a little food in the pack.
static func _deposit(world, defs, e, home: Rect2i) -> void:
	var store = Places.store(world, defs, e, home)
	if store == null:
		return
	var slots: int = defs.get_def("structures", store.type).storage.slots
	var kept := 0
	var fed := 0.0   # what those are worth to eat
	var emp := Requests.employment(world, e)
	var task_item: String = Requests.task_items(defs, emp[0].state.task).item if not emp.is_empty() and emp[0].state.has("task") else ""
	# 0.50 (firewood): a laden pack also puts away what the land gave and materials, as the
	# bubble's does (AI._to_put_away): hay cut for an aim with no herd silted packs for good
	var heavy: bool = AI._heavy(defs, e)
	var held: Dictionary = AI._held(world, e)
	for st in e.inventory.duplicate():
		var props: Dictionary = defs.get_def("items", st.item).get("properties", {})
		var goods: bool = heavy and ("material" in defs.get_def("items", st.item).get("tags", []) or AI.gathered(defs, String(st.item)))
		if st.item == task_item or (props.get("nutrition", 0.0) <= 0.0 and props.get("fuel", 0.0) <= 0.0 and not goods and not "herb" in defs.get_def("items", st.item).get("tags", []) and not defs.get_def("items", st.item).has("remedy")):   # (0.46: and herbs for the household's healer, and remedies for the shelf)
			continue
		var keep := 0
		if props.get("nutrition", 0.0) > 0.0 and kept < 4:
			# 1.7 (found by the world report): and no more than a pack is thought to want (AI.PACK_FOOD), or what is kept
			# is itself a reason to put the pack away, and four raw fish were put away, and away, for days
			keep = clampi(floori((AI.PACK_FOOD - fed) / float(props.nutrition)), 0, mini(int(st.qty), 4 - kept))
			fed += keep * float(props.nutrition)
			kept += keep
		var n: int = st.qty - keep
		if defs.get_def("items", st.item).has("remedy"):
			n = Lazy.l("res://sim/systems/remedies.gd").keep_back(defs, String(st.item), n)   # 0.89: one healing draught stays in the pack
		n = Lazy.l("res://sim/systems/pouch.gd").keep_back(defs, e, String(st.item), n)   # 0.68: never the coin in a worn pouch (none worn: as it was)
		n = Lazy.l("res://sim/systems/belt.gd").keep_back(defs, e, String(st.item), n)   # 0.92: nor the belt's potions
		if not held.is_empty():
			n = mini(n, int(st.qty) - int(held.get(String(st.item), 0)))   # 0.98 (pole_loop): what is held for a plan or a craft stays, as the bubble's putting away leaves it
		var into = Places.store_for(world, defs, e, home, st.item)   # 0.37: any store at home with room
		if n <= 0 or into == null:
			continue
		var got := Inventory.take(e.inventory, st.item, n)
		Inventory.give(into.storage, st.item, got)
		Lazy.l("res://sim/systems/kill_share.gd").stored(world, defs, e, into, String(st.item), int(got.qty))   # 1.1 (hf_share_kill): big game brought home
	for sp in Lazy.l("res://sim/systems/arms.gd").spare(defs, e):   # 0.42: gear they don't use, for a housemate
		var gin = Places.store_for(world, defs, e, home, String(sp[0]))
		if gin != null:
			Inventory.move(e.inventory, gin.storage, String(sp[0]), int(sp[1]))
	# 1.2 (found by check_smelt096): the rest of what the bubble's putting away lists (AI._to_put_away:
	# a kept home craft's output such as iron, a written plan, cloth, a tool for the household). The
	# AI chose "put_away" for it, this hour put none of it away, and the next hour chose the same: a
	# smith carrying the iron fetched for a hoe put it away, and away, for days and forged nothing.
	for row in AI._to_put_away(world, defs, e):
		var item := String(row[0])
		if row.size() > 2 or item == task_item:
			continue   # (the cart is Carts.hour's; the task's item is the employer's)
		if float(defs.get_def("items", item).get("carry_mult", 1.0)) > 1.0:
			continue   # (anything that carries loads is Carts.hour's to put back: its put-away row can be a plain [item, n], so check_cart065's firewood cart went in the store after the first hour)
		var p2: Dictionary = defs.get_def("items", item).get("properties", {})
		if float(p2.get("nutrition", 0.0)) > 0.0 or float(p2.get("fuel", 0.0)) > 0.0:
			continue   # (food and fuel: the lines above, with their own keeping back)
		var n2: int = mini(int(row[1]), Inventory.count(e.inventory, item))
		if n2 <= 0 or Places.store_for(world, defs, e, home, item) == null:
			continue
		if Smithing.Tools.shared(defs, item):
			for k in n2:
				Smithing.Tools.put_by(world, defs, e, item)   # (the household's tool: the slot and the maker's mark go with it)
			continue
		Inventory.move(e.inventory, Places.store_for(world, defs, e, home, item).storage, item, n2)


## 0.37: water drawn for the store (at a well at home, else the stream) and put away.
static func _water_hour(world, defs, e, item: String, home: Rect2i) -> void:
	var store = Places.store(world, defs, e, home)
	if store == null or item == "":
		return
	var well = AI.home_source(world, defs, home, "hydration")
	var pid := "draw_water_well" if well != null and defs.has("processes", "draw_water_well") else AI.gather_for(defs, item)
	if pid == "":
		return
	var spot: Vector2i = AI._beside(world, defs, well, e.pos) if well != null else AI.nearest_drink_spot(world, defs, e.pos)
	if spot.x < 0:
		return
	_work_hour(world, defs, e, pid, spot)
	var n: int = Inventory.count(e.inventory, item) - 2
	var into = Places.water_into(world, defs, e, home, item)   # 0.63: the hut with the least water
	if n > 0 and into != null:
		Inventory.give(into.storage, item, Inventory.take(e.inventory, item, n))


## 0.37: a building's materials: out of the store if it has them, else gathered, then brought.
static func _supply_hour(world, defs, e, plan_id: int, item: String, home: Rect2i) -> void:
	var plan = Building.get_plan(world, plan_id)
	if plan == null:
		return
	var need: int = int(Building.missing(defs, plan).get(item, 0))
	if need <= 0:
		return
	var store = AI.supply_store(world, defs, e, home, item)   # 0.45: any store at home that has it
	var carry: int = AI.SUPPLY_CARRY * AI.Carts.armful(world, defs, e)   # 0.65: a cart's armful while pushing one
	if store != null and Inventory.room_for(defs, e, item) > 0:
		var n: int = mini(mini(need, Inventory.count(store.storage, item)), Inventory.room_for(defs, e, item))
		n = AI.Carts.hour_load(world, defs, e, item, n)   # 0.65: what a cart's pace brings in the hour
		Inventory.give(e.inventory, item, Inventory.take(store.storage, item, n))
	elif Inventory.count(e.inventory, item) < mini(need, carry) and Inventory.room_for(defs, e, item) > 0:
		var pid := AI.supply_gather(world, defs, e, item, home)   # 0.86: any gathering of it with a source in reach (rubble too: systems/supply.gd)
		var spot := AI.supply_spot(world, defs, e, pid, home) if pid != "" else Vector2i(-1, -1)
		if spot.x >= 0:
			_work_hour(world, defs, e, pid, spot)
		if Inventory.count(e.inventory, item) < mini(need, carry):
			AI.hold(world, e, item, mini(Inventory.count(e.inventory, item), need))   # 0.98 (pole_loop): kept for the plan, not put away next hour
			return
	var fp: Array = defs.get_def("structures", plan.type).footprint
	var by_plan := Places.free_beside(world, Rect2i(plan.pos[0], plan.pos[1], fp[0], fp[1]), e.pos, true)   # 0.44: a bridge's built sections are somewhere to stand
	if by_plan.x >= 0:
		e.pos = by_plan
	Building.deliver(world, defs, e, plan)


## 0.37: a spear for the unarmed before the wolves: a pole (the store's, else cut), then the work at the home fire.
static func _arm_hour(world, defs, e, home: Rect2i) -> void:
	Lazy.l("res://sim/systems/remedies.gd").take_draught(world, defs, e, home)   # 0.89: a healing draught to carry, as the bubble's arm fetches one
	var store = Places.store(world, defs, e, home)
	# 0.42 (systems/arms.gd): what they want next; one the home store holds is taken at once.
	# 0.58: any store at home (the armoury's).
	var stock: Array = Places.stock_from(world, defs, home, store) if store != null else []
	var want: Dictionary = Lazy.l("res://sim/systems/arms.gd").want(defs, e, stock, Clock.season(world.time, defs.config.calendar))
	if want.is_empty():
		return
	if String(want.pid) == "":
		if store != null:
			Places.fetch_at(world, defs, home, String(want.item), 1, e.inventory, store, Lazy.l("res://sim/systems/arms.gd").finest(stock, String(want.item)))   # 1.3: the finest at home, not the first store's
		return
	var pid := String(want.pid)   # 0.41: the nimble make a sling
	if not defs.has("processes", pid):
		return
	for i in defs.get_def("processes", pid).inputs:
		var short: int = int(i.qty) - Inventory.count(e.inventory, i.item)
		if short <= 0:
			continue
		if store != null and Places.count_at(world, defs, home, i.item) >= short:   # 0.58: every store at home
			Places.fetch_at(world, defs, home, i.item, short, e.inventory, store)
			continue
		var gpid := AI.gather_for(defs, i.item)
		var tag := String(defs.get_def("processes", gpid).get("requires", {}).get("terrain_tag", "")) if gpid != "" else ""
		var spot := AI._nearest_tag_spot(world, defs, e.pos, tag, gpid, e) if tag != "" else Vector2i(-1, -1)
		if spot.x >= 0:
			_work_hour(world, defs, e, gpid, spot)
		return
	if defs.get_def("processes", pid).get("sings_tree", false):   # 0.95: a sung weapon, the hour beside the living tree nearest home (the bubble's rule)
		var Oak = Lazy.l("res://sim/systems/oaksong.gd")
		var ts: Vector2i = Oak.tree_spot(world, defs, Oak.home_from(world, e))
		if ts.x >= 0:
			_work_hour(world, defs, e, pid, ts)
		return
	var fire = Places.fire(world, defs, home)
	if fire != null:
		_work_hour(world, defs, e, pid, AI._beside(world, defs, fire, e.pos))


static func _labour(world, defs, e, plan_id: int) -> void:
	var plan = Building.get_plan(world, plan_id)
	if plan == null:
		return
	var fp: Array = defs.get_def("structures", plan.type).footprint
	var by_plan := Places.free_beside(world, Rect2i(plan.pos[0], plan.pos[1], fp[0], fp[1]), e.pos, true)   # 0.44: a bridge's built sections are somewhere to stand
	if by_plan.x >= 0:
		e.pos = by_plan
	Lazy.l("res://sim/systems/tools.gd").fetch(world, defs, e, Lazy.l("res://sim/systems/tools.gd").BUILD_D)   # 0.85: the household's hammer
	Building.add_labour(world, defs, e, plan, STEP)


## An hour's company with another settlement member who's free this hour.
static func _company(world, defs, e) -> void:
	var home := Places.home_id(world, e)
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o == e or o.kind != "person" or not o.alive or o.tier != 2 or Places.home_id(world, o) != home:
			continue
		if o.action != null or o.t2.get("chatted_at", -1) == world.time:
			continue
		if Social.opinion(world, e.id, o.id) < 0.0 or Social.tired_of(world, e, o):   # (0.99: talked enough today)
			continue
		Social.chatted(world, defs, e.id, o.id)
		e.t2["chatted_at"] = world.time
		o.t2["chatted_at"] = world.time
		return
	AI._bench(world, e, "company")   # 1.0 (belonging_lonely): nobody free at home this hour: on with the day, and look again later


## An hour on an employer's task; handed over (in the settlement, no walking) when done.
static func _job(world, defs, e) -> void:
	var emp := Requests.employment(world, e)
	if emp.is_empty() or not emp[0].state.has("task"):
		return
	var task: Dictionary = emp[0].state.task
	var need := Requests.task_items(defs, task)
	if Inventory.count(e.inventory, need.item) < need.qty:
		var req: Dictionary = defs.get_def("processes", task.process).get("requires", {})
		var spot: Vector2i = AI._nearest_tag_spot(world, defs, e.pos, req.get("terrain_tag", ""), task.process, e) if req.has("terrain_tag") else e.pos
		if spot.x >= 0:
			_work_hour(world, defs, e, task.process, spot)
	if Inventory.count(e.inventory, need.item) >= need.qty:
		Requests.hand_over(world, defs, e, emp[1])


static func _fuel(defs, stacks: Array) -> int:
	var n := 0
	for st in stacks:
		if defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0) > 0.0:
			n += st.qty
	return n


# --- the passer-by ---------------------------------------------------------------------

## While the player is in the passers-by place, a stranger is there; when the player
## leaves, the stranger goes too, unless they've become someone (a bond with the player
## or an opinion past +/-20 either way), in which case they settle there for good.
const SETTLE_FROM_HOUR := 20   # a stranger at an empty village moves in at nightfall...
const SETTLE_UNTIL_HOUR := 6   # ...(or before dawn), rather than sleep in the field


static func _passer_by(world, defs) -> void:
	var cfg: Dictionary = world.map_meta().get("passers_by", {})
	if cfg.is_empty():
		return
	var pc = world.pc_entity()
	var area := Places.area(world, cfg.place)
	var here: bool = area.has_point(pc.pos)
	var p = world.entities.get(int(world.passer.get("id", -1)))
	if world.passer.has("settled"):  # 0.38 playtest: this visit's stranger stayed (Newcomer.settle_empty)
		if not here:
			world.passer = {}
		return
	if here and p == null and cfg.has("seasons") and not Clock.season(world.time, defs.config.calendar) in cfg.seasons:
		return
	if here and p == null:
		_spawn_passer(world, defs, cfg, area)
		p = world.entities.get(int(world.passer.get("id", -1)))
	# 0.38 playtest ("if a stranger gets to a village and noone lives there, they
	# should probably just move in rather than sleeping in the field"): a passer-by in a place
	# nobody lives in, with a bed standing free, settles there at once. Always, not only the
	# cold and hungry: a roof, a store and a hearth to themselves beat any field, and a place
	# that can't keep them is for Moving to weigh later, as for anyone.
	# They move in when they'd otherwise bed down in the field (dusk to dawn, or asleep), or
	# once the player has gone: not the moment they arrive, so a player at the empty village
	# has the day there (its stores and strays are nobody's until someone lives there).
	var hour := Clock.hour(world.time)
	var bedtime: bool = hour >= SETTLE_FROM_HOUR or hour < SETTLE_UNTIL_HOUR or (p != null and p.action != null and p.action.type == "sleep")
	if p != null and p.alive and (bedtime or not here) and Lazy.l("res://sim/systems/newcomer.gd").stands_empty(world, defs, String(cfg.place)):
		Lazy.l("res://sim/systems/newcomer.gd").settle_empty(world, defs, p, String(cfg.place))
		return
	if here and p != null:
		return
	if not here and p != null:
		var known: bool = not Social.bonds_between(world, p.id, pc.id).is_empty() \
				or absf(Social.opinion(world, p.id, pc.id)) >= 20.0 or absf(Social.opinion(world, pc.id, p.id)) >= 20.0
		if known:
			p.persistent = true
			Social.form(world, "home", p.id, world.place_ids[cfg.place])
			world.record("settled", [p.id], {"place": cfg.place}, true)
		else:
			for s in p.inventory:
				world.ledger_change(s.item, -int(s.qty))
			for k in world.opinions.keys():
				if k.x == p.id or k.y == p.id:
					world.opinions.erase(k)
			for b in Social.bonds_of(world, p.id):
				world.bonds.erase(b)
				world.touch_bonds()
			world._home_cache = {}
			world.entities.erase(p.id)
			world._ids_cache = []
			world.record("passed_on", [], {"name": p.name})
		world.passer = {}


static func _spawn_passer(world, defs, cfg: Dictionary, area: Rect2i) -> void:
	var e := Entity.new()
	e.id = world.new_id()
	e.kind = "person"
	e.persistent = false
	var Peoples = Lazy.l("res://sim/systems/peoples.gd")
	var people: String = Peoples.pick(world, defs)   # format 14: a traveller may be of any people
	var own: Array = defs.get_def("peoples", people).get("names", []) if people != "" else []
	e.name = Lazy.l("res://sim/systems/newcomer.gd")._unused_name(world, cfg.names) if own.is_empty() else Peoples.name_for(world, defs, people, cfg.names)   # 0.45: not a living person's name (one draw, as before)
	e.born = world.time - world.rng.randi_range(18, 60) * Clock.year_seconds(defs.config.calendar)
	e.colour = cfg.get("colour", "")
	for n in defs.ids("needs"):
		e.needs[n] = world.rng.randf_range(60.0, 100.0)
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	for sk in cfg.get("skills", {}):
		e.skills[sk] = float(cfg.skills[sk])
	for s in cfg.get("kit", []):
		e.inventory.append({"item": s.item, "qty": int(s.qty), "spoil": 0.0})
		world.ledger_change(s.item, int(s.qty))
	e.ai["visit"] = [area.position.x, area.position.y, area.size.x, area.size.y]
	for i in 20:
		var p := Vector2i(area.position.x + world.rng.randi_range(0, area.size.x - 1), area.position.y + world.rng.randi_range(0, area.size.y - 1))
		if world.map.walkable(p) and world.structure_at(p) == null:
			e.pos = p
			break
	if e.pos == null:
		e.pos = area.get_center()
	Peoples.become(defs, e, people)
	world.add(e)
	world.passer = {"id": e.id, "place": cfg.place}
	world.record("passing_through", [e.id], {"place": cfg.place})


# --- checks ------------------------------------------------------------------------------

static func _snapshot(world) -> Dictionary:
	return {"items": Invariants.count_items(world), "people": world.entities.size()}


static func _verify(world, defs, before: Dictionary, what: String) -> void:
	if before.is_empty():
		return
	var problems := Invariants.check(world, defs)
	if Invariants.count_items(world) != before.items or world.entities.size() != before.people:
		problems.append("moving between tiers changed the world's items or people")
	if not problems.is_empty():
		world.record("invariant_failed", [], {"while": what, "problems": Array(problems)})
		push_error("Invariant failed while %s: %s" % [what, "; ".join(problems)])
