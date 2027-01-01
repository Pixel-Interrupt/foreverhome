extends RefCounted
## The wider world (Slice 7, piece W; design 4.2.1 Tier 3, 4.2.2, 4.4): settlements beyond
## the map's edges, simulated a day at a time in aggregate. No entities: a far place is a
## Dictionary in `world.far.places` (all whole numbers and words, so a save carries it
## exactly): its people, the land's capacity, a food store (hundredths of a person-day),
## the hard season it is in, how long it has gone hungry. It is founded once per world
## from `world.rng` and the lists in data/config/far.json.
##
## A far place's day (`day`, from Sim.step's day change and from Chronicle.day): at the turn
## of a season one roll for a hard one (blight, drought, frost, a hard winter: data); the
## harvest of those the land can employ, less what everyone eats; people who leave after
## days of hunger (some come down the road as migrants) and who come in plenty.
##
## What reaches the map:
##  - Traders: a person, ephemeral like the passer-by, who arrives at a gate (map.json
##    `gates`, else the map's edge by the road) with what their home makes and coin, calls
##    at the settlements nearest the gate and then the player's home, stays a day at each
##    and goes back the way they came. Their memory is `e.ai.trader`. In the bubble the AI
##    walks them (`act`); away from the player they travel an hour at a time (`hour_away`);
##    in the day step the whole visit happens at once with no entity (`_visit_abstract`).
##    Reaching a settlement (never the player's home: that trade is the player's to make)
##    they deal with its store by worth (`_deal`): each side's worth of a thing is
##    Trade.value, the trader's being their *home's* (`worth`). What they carry enters the
##    ledger when they come onto the map and leaves it when they go.
##  - Migrants: someone who gives up on a hungry far place may arrive at a settlement with
##    a bed and food to spare (Chronicle's newcomer), named for where they came from.
##  - Rumour: a far place's hard season, empty store or abandonment is told once, while a
##    traveller from there is on the map or one came within `rumour_days`.
##  - Trouble (0.19): a place hungry long enough sends a band up its road (`_maybe_band`).

const FAR_APART := 150.0   # 1.6: tiles from a village within which a far band has it to itself
const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const BUILDINGS := "res://sim/systems/buildings.gd"   # 0.86: the market stall traders stand by
const MERC := "res://sim/systems/mercantile.gd"   # 1.3: market day, trading partners
const CONSIGN := "res://sim/systems/consign.gd"   # 1.3: goods left with a stall keeper to sell
const Commands := preload("res://sim/core/commands.gd")
const Entity := preload("res://sim/state/entity.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Movement := preload("res://sim/systems/movement.gd")   # 0.38 playtest: the road's pace, cart and all
const Trade := preload("res://sim/systems/trade.gd")
const Raids := preload("res://sim/systems/raids.gd")
const AI := preload("res://sim/systems/ai.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Peoples := preload("res://sim/systems/peoples.gd")   # format 14: each far place has a people of its own (`folk`)

const PLAN := "written_plan"   # 0.68: a written plan (systems/calligraphy.gd)
const MAP := "written_map"      # 1.5: a map of the land seen (systems/maps.gd)
const SCROLL := "spell_scroll"  # 0.69.1: a spell in writing: traders don't carry them (the stack's spell isn't a loop's item)
const ROAD := "path"          # the terrain a map without gates is searched for
const UNIT := 100             # a far store counts food in hundredths of a person-day
const NEAR := 1.5
const EDGE_TRIES := 48        # edge tiles tried, nearest the road first, for one that can be walked from

static var _gates := {}       # map id -> {gate id: Vector2i} (map-derived, so shared)
static var _base := {}        # item -> its plentiful worth (fixed by the data); "" -> the coin item's id
static var _base_defs = null
static var _cond_ids := []    # hard seasons' ids, in order


# --- founding ------------------------------------------------------------------------------

## Founds the far places if this world has none yet (a new world on its first hour, an
## older one on its first hour after loading). Once per world.
static func ensure(world, defs) -> void:
	if world.far.has("places"):
		return
	var cfg: Dictionary = defs.config.far
	var names: Array = cfg.names.duplicate()
	var kinds: Array = cfg.kinds.keys()
	kinds.sort()
	var gate_ids: Array = cfg.gates
	var n: int = mini(world.rng.randi_range(int(cfg.count[0]), int(cfg.count[1])), names.size())
	var places := []
	var pool := []
	for i in n:
		var name: String = names.pop_at(world.rng.randi_range(0, names.size() - 1))
		if pool.is_empty():
			pool = kinds.duplicate()  # every kind once before any twice
		var kind: String = pool.pop_at(world.rng.randi_range(0, pool.size() - 1))
		# The first places are one beyond each gate; the rest fall where they fall.
		var gate: String = gate_ids[i] if i < gate_ids.size() else gate_ids[world.rng.randi_range(0, gate_ids.size() - 1)]
		var people: int = world.rng.randi_range(int(cfg.people[0]), int(cfg.people[1]))
		var food_days: int = world.rng.randi_range(int(cfg.start_food_days[0]), int(cfg.start_food_days[1]))
		var harsh: int = int(round(world.rng.randf_range(float(cfg.harshness[0]), float(cfg.harshness[1])) * 1000.0))
		places.append({"id": i + 1, "name": name, "kind": kind, "gate": gate,
				"days": world.rng.randi_range(int(cfg.distance_days[0]), int(cfg.distance_days[1])),
				"size": people, "people": people, "food": people * food_days * UNIT, "harsh": harsh,
				"season": -1, "cond": "", "cond_at": 0, "hungry": 0, "hungry_at": 0, "empty_at": -1,
				"traveller": -1, "told": "", "told_at": -2 * Clock.DAY})
	world.far = {"v": 1, "founded": world.time, "places": places, "trader": {}, "due": {}}
	if String(world.cell) != "":
		# 0.80: a map of the cylinder founding its far places late (a world from before far places,
		# on its first hour) ties them to the villages beyond its gates now, as Migrate and
		# Atlas.ensure tie theirs; untied, a load without atlas.json tied them (a reload changed
		# the world) and a load with one never did (traders from nowhere real).
		Lazy.l("res://sim/systems/atlas.gd").tie_far(world)


static func place_by_id(world, id: int) -> Variant:
	for p in world.far.get("places", []):
		if int(p.id) == id:
			return p
	return null


## Days of food per person in a far place's store.
static func food_days(p: Dictionary) -> float:
	return float(p.food) / float(UNIT * maxi(1, int(p.people)))


# --- the day ---------------------------------------------------------------------------------

## A day in the wider world. `abstract` (the day step): a trader who would come, or is on
## the map, makes the whole visit at once.
static func day(world, defs, abstract: bool) -> void:
	ensure(world, defs)
	var cfg: Dictionary = defs.config.far
	var cal: Dictionary = defs.config.calendar
	var far: Dictionary = world.far
	var season: String = Clock.season(world.time, cal)
	var season_no: int = Clock.day(world.time) / int(cal.season_days)
	if abstract:
		_settle(world, defs)
	var busy: bool = not far.trader.is_empty() or not far.due.is_empty()
	var t: Dictionary = cfg.trader
	var plenty: int = int(cfg.plenty_days) * UNIT
	for p in far.places:
		Peoples.folk(world, defs, p)   # format 14: its own people, drawn once (a far world founded before the peoples: now)
		_place_day(world, defs, cfg, p, season, season_no)
		if busy or int(p.people) <= 0:
			continue
		var chance: float = float(t.chance_per_day) * float(t.by_season.get(season, 1.0)) * 6.0 / (4.0 + float(p.days))
		if int(p.food) >= int(p.people) * plenty:
			chance *= float(t.surplus_mult)
		chance *= 1.0 + float(standing(world, p)) / STANDING_DOUBLES   # 0.30: they come more often where they are well met
		chance *= Lazy.l("res://sim/systems/settling.gd").trader_mult(world, defs, p)   # 0.56: and oftener where someone's partner lives
		chance *= Lazy.l("res://sim/systems/culture.gd").trader_mult(world)   # 0.78: and oftener to a home with draw
		if world.rng.randf() >= chance:
			continue
		busy = true
		if abstract:
			_visit_abstract(world, defs, p)
		else:
			far.due = {"from": int(p.id), "at": (Clock.day(world.time) + _market_wait(world, defs, p)) * Clock.DAY + int(t.arrive_hour) * Clock.HOUR}   # 1.3: on a market day near the gate, when one is soon


## 1.3 (market day, systems/mercantile.gd): a trader due waits up to MARKET_WAIT days for a market
## among the villages by its gate (the days to the first; 0 with none soon).
static func _market_wait(world, defs, p: Dictionary) -> int:
	var M = Lazy.l(MERC)
	if M.off:
		return 0
	var best := -1
	var n := 0
	for place_id in _by_distance(world, gate_pos(world, defs, String(p.gate))):
		if n >= MARKET_STOPS:
			break
		if Raids.members(world, place_id).size() < 2:
			continue
		n += 1
		var dd: int = M.days_to_market(world, defs, String(place_id))
		if dd >= 0 and dd <= M.MARKET_WAIT and (best < 0 or dd < best):
			best = dd
	return maxi(0, best)


static func _place_day(world, defs, cfg: Dictionary, p: Dictionary, season: String, season_no: int) -> void:
	if int(p.people) <= 0:  # abandoned: settled again in time, by a few
		if int(p.get("gone", 0)) > 0:
			return   # 0.79: it is a real village on the next map, razed, salted or emptied there (Atlas.sync_far): nobody comes back to it from here
		if world.time - int(p.empty_at) >= int(cfg.resettle_after_days) * Clock.DAY:
			p.people = maxi(3, int(p.size) / 4)
			p.food = int(p.people) * int(cfg.start_food_days[0]) * UNIT
			p.hungry = 0
			p.season = season_no
		return
	if int(p.season) != season_no:  # the turn of a season: its weather, for the whole of it
		p.season = season_no
		p.cond = ""
		for cid in _conditions(defs):
			var c: Dictionary = cfg.conditions[cid]
			if c.season == season and world.rng.randf() < float(c.chance) + int(p.harsh) / 1000.0:
				p.cond = cid
				p.cond_at = world.time
				break
	var yield_per: float = float(cfg.harvest.get(season, 1.0)) * float(cfg.kinds[p.kind].harvest)
	if p.cond != "":
		yield_per *= float(cfg.conditions[p.cond].harvest)
	p.food = int(p.food) + int(mini(int(p.people), int(p.size)) * yield_per * UNIT) - int(p.people) * UNIT
	if int(p.food) < 0:
		p.food = 0
		if int(p.hungry) == 0:
			p.hungry_at = world.time
		p.hungry = int(p.hungry) + 1
	else:
		p.hungry = 0
		p.food = mini(int(p.food), int(p.people) * int(cfg.store_days) * UNIT)
	_maybe_band(world, defs, cfg, p)
	if int(p.hungry) >= int(cfg.hungry_days_before_leaving):
		if world.rng.randf() < float(cfg.leave_chance_per_day):
			p.people = int(p.people) - 1
			if world.rng.randf() < float(cfg.migrant_share) * Lazy.l("res://sim/systems/exodus.gd").slow(world, defs):   # 0.53: fewer come as the world nears its ceiling
				_migrant(world, defs, p)
			if int(p.people) <= 0:
				p.empty_at = world.time
				p.cond = ""
				p.hungry = 0
	elif int(p.food) >= int(p.people) * int(cfg.plenty_days) * UNIT and int(p.people) * 2 < int(p.size) * 3:
		if world.rng.randf() < float(cfg.grow_chance_per_day):
			p.people = int(p.people) + 1


# --- trouble: a band from a starving place (0.19) ---------------------------------------------

## A far place hungry for `band.hungry_days` may lose several people at once: they come up
## its road together and camp near the gate as a band (Groups: gather, hunt, raid when
## hungry, break up, or be brought in by someone their leader thinks well of). One far
## band on the map at a time (1.6: for the greedy, one to a village: `_worked`); a place sends one at most every `band.rest_days`. Not during
## the century skip (the day step has bands enough of its own).
static func _maybe_band(world, defs, cfg: Dictionary, p: Dictionary) -> void:
	var b: Dictionary = cfg.get("band", {})
	var Outlaws = Lazy.l("res://sim/systems/outlaws.gd")
	var rich: Dictionary = Outlaws.far_mark(world, defs, p) if not b.is_empty() and int(p.people) >= int(b.min_people) else {}   # 1.5: or the greedy of it, by word of riches here
	if b.is_empty() or int(p.people) < int(b.min_people) or (rich.is_empty() and (world.skipping or int(p.hungry) < int(b.hungry_days))):
		return
	if world.time - int(p.get("band_at", -1000000000)) < int(b.rest_days) * Clock.DAY:
		return
	if _worked(world, rich) or not Lazy.l("res://sim/systems/bands.gd").room(world, defs) or (rich.is_empty() and world.rng.randf() >= float(b.chance_per_day) * Lazy.l("res://sim/systems/exodus.gd").slow(world, defs)):   # 0.53: and as the world nears its ceiling
		return
	var n: int = world.rng.randi_range(int(b.size[0]), int(b.size[1]))
	var Threat = Lazy.l("res://sim/systems/threat.gd")   # 0.46: the hungry of a far place come in numbers to match the strong home they've heard of
	n = mini(Threat.scaled(n, Threat.mult(world, defs, Threat.near_player(world)), Threat.BAND_MOST), int(p.people) - 1)
	var gate := gate_pos(world, defs, String(p.gate))
	if n < 2 or gate.x < 0:
		return
	p["band_at"] = world.time
	p.people = int(p.people) - n
	p.traveller = world.time
	var ncfg: Dictionary = defs.config.newcomers
	var party := []
	for i in n:
		var born: int = world.time - world.rng.randi_range(int(ncfg.age_years[0]), int(ncfg.age_years[1]) + 15) * Clock.year_seconds(defs.config.calendar)
		var folk := Peoples.for_far(world, defs, p)   # format 14: mostly the place's own people
		party.append(_refugee(world, defs, p, Peoples.name_for(world, defs, folk, ncfg.names, [], Lazy.l("res://sim/systems/tongues.gd").of_far(defs, p)), born, gate, float(b.arrive_food) if rich.is_empty() else 100.0, folk))
	var ids := party.map(func(e): return e.id)
	var fd := {"from": int(p.id), "from_name": p.name, "gate": p.gate, "count": n}
	if not rich.is_empty():
		fd["why"] = "greed"
		Outlaws.far_party(world, defs, p, party, rich)
	world.record("far_band", ids, fd, true)
	Groups.found_band(world, defs, party)  # (with nowhere to camp they wander, and band or move on as leavers do)
	var g = Groups.group_of(world, party[0])
	if g != null:
		g.ai["far"] = int(p.id)


## Someone come onto the map from a far place with nowhere to live: a wanderer at the gate,
## hungry, with the road kit a newcomer has.
static func _refugee(world, defs, p: Dictionary, name: String, born: int, at: Vector2i, food: float, folk := "") -> Entity:
	var cfg: Dictionary = defs.config.newcomers
	var e := Entity.new()
	e.id = world.new_id()
	e.kind = "person"
	e.name = name
	e.born = born
	e.colour = cfg.get("colour", "")
	e.tier = 2
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	var hunger := Trade.need_for(defs, "nutrition")
	if hunger != "":
		e.needs[hunger] = food
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	for sk in cfg.get("skills", {}):
		e.skills[sk] = float(cfg.skills[sk])
	for st in cfg.get("kit", []):
		e.inventory.append({"item": st.item, "qty": int(st.qty), "spoil": 0.0})
		world.ledger_change(st.item, int(st.qty))
	Newcomer.dress_for_season(world, defs, e)   # 0.45: off the road in the cold, with a cloak
	Peoples.become(defs, e, folk if folk != "" else Peoples.default_id(defs))
	e.pos = at
	world.add(e)
	e.ai["wandering"] = {"since": world.time, "from": "far:%d" % int(p.id)}
	e.ai["from_far"] = String(p.name)
	return e


## Whether a band from beyond the map keeps the next at home: the starving come one band at a time; the greedy (`rich`,
## Outlaws.far_mark; 1.6) stay away only from what another far band is already working, camped within FAR_APART of it.
static func _worked(world, rich: Dictionary) -> bool:
	if rich.is_empty():
		return not far_bands(world).is_empty()
	var at := Vector2(Places.area(world, String(rich.place)).get_center())
	return far_bands(world).any(func(g): return g.pos == null or Vector2(g.pos).distance_to(at) < FAR_APART)


## The bands on the map that came from beyond it.
static func far_bands(world) -> Array:
	return Groups.groups(world).filter(func(g): return g.ai.has("far"))


static func _conditions(defs) -> Array:
	if _cond_ids.is_empty():
		_cond_ids = defs.config.far.conditions.keys()
		_cond_ids.sort()
	return _cond_ids


# --- migrants --------------------------------------------------------------------------------

## Someone who has given up on a hungry far place comes down the road: to the settlement
## nearest their gate that has a free bed and a month's food for one more (Chronicle's
## rule for a newcomer). With nowhere to take them in, they went another way.
static func _migrant(world, defs, p: Dictionary) -> void:
	var gate := gate_pos(world, defs, String(p.gate))
	var per_day := Raids.per_day_food(defs)
	for place_id in Lazy.l("res://sim/systems/culture.gd").by_draw(world, _by_distance(world, gate)):   # 0.78: the village with most draw first, then the nearest
		var area := Places.area(world, place_id)
		var store: Variant = Raids.store_in(world, area)
		if store == null:
			continue
		var people: int = Raids.members(world, place_id).size()
		if people == 0 or Places.food_at(world, defs, area) < per_day * (people + 1) * 30.0:   # 0.38: all its stores
			continue
		if Places.free_bed(world, defs, area).x < 0:
			continue
		# The road adds to a village; it doesn't swell it (0.16 balance: far migrants were
		# doubling a century's people, and its length): no more once a place has
		# `migrant_place_cap` people, and one a season at most per place.
		if people >= int(defs.config.far.get("migrant_place_cap", 6)):
			continue
		var settled: Dictionary = world.far.get("settled", {})
		if world.time - int(settled.get(place_id, -1000000000)) < int(defs.config.far.get("migrant_rest_days", 60)) * Clock.DAY:
			continue
		settled[place_id] = world.time
		world.far["settled"] = settled
		var cfg: Dictionary = defs.config.newcomers
		var born: int = world.time - world.rng.randi_range(int(cfg.age_years[0]), int(cfg.age_years[1]) + 20) * Clock.year_seconds(defs.config.calendar)
		var folk := Peoples.for_far(world, defs, p)   # format 14: mostly the place's own people
		var e = Chronicle._new_adult(world, defs, Peoples.name_for(world, defs, folk, cfg.names, [], Lazy.l("res://sim/systems/tongues.gd").of_far(defs, p)), born, place_id, folk)
		p.traveller = world.time
		world.record("joined", [e.id], {"place": place_id, "from": int(p.id), "from_name": p.name, "gate": p.gate}, true)
		return


## The map's places, nearest a tile first (by the middle of their area, then by id).
static func _by_distance(world, from: Vector2i) -> Array:
	var rows := []
	for pl in world.map.places:
		var c: Vector2i = pl.area.get_center()
		rows.append([(c - from).length_squared(), String(pl.id)])
	rows.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var out := []
	for r in rows:
		out.append(r[1])
	return out


# --- gates -----------------------------------------------------------------------------------

## Where a gate is on the map: map.json's `gates` if it has them; else the edge tile by the
## road (a `path` tile on that edge, else the edge at the row or column of the path tile
## furthest that way), the nearest one that can be walked from.
static func gate_pos(world, defs, gate_id: String) -> Vector2i:
	if not _gates.has(world.map_id):
		_gates[world.map_id] = {}
	var known: Dictionary = _gates[world.map_id]
	if known.has(gate_id):
		return known[gate_id]
	var pos := Vector2i(-1, -1)
	for g in world.map_meta().get("gates", []):
		if String(g.id) == gate_id:
			pos = Vector2i(int(g.pos[0]), int(g.pos[1]))
	if pos.x < 0 or not world.map.walkable(pos):
		pos = _edge_gate(world, gate_id)
	known[gate_id] = pos
	return pos


static func _edge_gate(world, gate_id: String) -> Vector2i:
	var map = world.map
	var w: int = map.width
	var h: int = map.height
	var along_x: bool = gate_id in ["south", "north"]   # the edge runs along x
	var fixed: int = 0 if gate_id in ["west", "north"] else ((h - 1) if along_x else (w - 1))
	var length: int = w if along_x else h
	# A road tile on the edge itself, else the road tile furthest that way anywhere.
	var want := -1
	for i in length:
		if map.terrain_at(Vector2i(i, fixed) if along_x else Vector2i(fixed, i)) == ROAD:
			want = i
			break
	if want < 0:
		var best := 0
		for y in h:
			for x in w:
				if map.terrain_at(Vector2i(x, y)) != ROAD:
					continue
				var depth: int = y if along_x else x
				if gate_id in ["west", "north"]:
					depth = -depth
				if want < 0 or depth > best:
					best = depth
					want = x if along_x else y
	if want < 0:
		want = length / 2
	var tries := 0
	for off in length:
		for side in [1, -1]:
			if off == 0 and side == -1:
				continue
			var i: int = want + off * side
			if i < 0 or i >= length:
				continue
			var p := Vector2i(i, fixed) if along_x else Vector2i(fixed, i)
			if not map.walkable(p):
				continue
			if p == map.spawn or not Pathing.find(map, p, map.spawn).is_empty():
				return p
			tries += 1
			if tries >= EDGE_TRIES:
				return map.spawn
	return map.spawn


# --- worth -----------------------------------------------------------------------------------

## What one of `item` is worth to the people of a far place: its plentiful worth, dearer
## the emptier their store if it is food, cheaper if they make it, dearer if they want it.
static func worth(defs, p: Dictionary, item: String) -> float:
	if _base_defs != defs:
		_base_defs = defs
		_base = {}
	if not _base.has(item):
		_base[item] = Trade.base_worth(defs, item)
	var v: float = _base[item]
	var d: Dictionary = defs.get_def("items", item)
	if Trade.COIN_TAG in d.get("tags", Trade.NO_TAGS):
		return v
	var t: Dictionary = defs.config.far.trader
	var kind: Dictionary = defs.config.far.kinds[p.kind]
	if float(d.get("properties", Trade.NONE).get("nutrition", 0.0)) > 0.0:
		v *= Trade.of_days(defs, food_days(p))   # (0.71: the one scarcity rule, the glut past plenty too)
	if item in kind.wants:
		v *= float(t.wanted_worth)
	else:
		for g in kind.makes:
			if g.item == item:
				v *= float(t.made_worth)
				break
	return v


## What a far place thinks of the player's homestead (0.30), a whole number: what its last
## trader went home thinking (`regard` on the place, set in `_depart`), and ten more for
## each friend of the player's on the map who came from there. It is the regard its next
## trader arrives with, and at STANDING_DOUBLES its traders come twice as often.
const STANDING_DOUBLES := 50.0
const STANDING_MOST := 60
const STANDING_FRIEND := 10
static func standing(world, p: Dictionary) -> int:
	var s: int = int(p.get("regard", 0))
	var pc = world.pc_entity()
	if pc != null:
		for b in Social.bonds_of(world, pc.id, "friend"):
			var o = world.entities.get(Social.other(b, pc.id))
			if o != null and o.alive and String(o.ai.get("from_far", "")) == String(p.name):
				s += STANDING_FRIEND
	return clampi(s, 0, STANDING_MOST)


## Trade.value for a trader: their home's worth of it, not their own hunger's.
static func trader_worth(world, defs, e, item: String) -> float:
	var p: Variant = place_by_id(world, int(e.ai.trader.from))
	if Trade.COIN_TAG in defs.get_def("items", item).get("tags", Trade.NO_TAGS):
		return Trade.coin_worth(world, defs)   # 0.97: coin is worth what it is on the land, to them too
	return Trade.base_worth(defs, item) if p == null else worth(defs, p, item)


static func _coin(defs) -> String:
	if _base_defs != defs:
		_base_defs = defs
		_base = {}
	if not _base.has(""):
		_base[""] = ""
		for id in defs.ids("items"):
			if Trade.COIN_TAG in defs.get_def("items", id).get("tags", Trade.NO_TAGS):
				_base[""] = id
				break
	return _base[""]


## 0.71 (systems/pricing.gd): how many of a lot, from the first, the buyer still thinks each worth
## `margin` x the seller's worth of it (`buyer`, `seller`: each unit's worth to them, in order).
static func _worth_while(buyer: Array, seller: Array, margin: float) -> int:
	var n := 0
	while n < buyer.size() and n < seller.size() and float(buyer[n]) >= float(seller[n]) * margin:
		n += 1
	return n


## 0.71: `_price` for the first `n` of a lot priced unit by unit: each side's mean worth of them.
static func _lot_price(n: int, seller: Array, buyer: Array, coin_value: float) -> int:
	if n <= 0:
		return -1
	var s := 0.0
	var b := 0.0
	for i in mini(n, mini(seller.size(), buyer.size())):
		s += float(seller[i])
		b += float(buyer[i])
	return _price(n, s / n, b / n, coin_value)


## Whole coin for `n` of something between what the seller would take and the buyer would
## give (each their worth), nearest the middle; -1 when there is no such price.
static func _price(n: int, seller: float, buyer: float, coin_value: float) -> int:
	var lo: int = maxi(1, int(ceil(n * seller / coin_value - 1e-9)))
	var hi: int = int(floor(n * buyer / coin_value + 1e-9))
	if n <= 0 or lo > hi:
		return -1
	return clampi(int(round(n * (seller + buyer) / 2.0 / coin_value)), lo, hi)


# --- a trader's pack -------------------------------------------------------------------------

## What a trader sets out with: {"stacks": [...], "kit": {item: qty}}: the road kit, some
## of each thing home makes (no food from a hungry place), and coin (more from a hungry
## place: they have come to buy).
static func _pack(world, defs, p: Dictionary) -> Dictionary:
	var t: Dictionary = defs.config.far.trader
	var kind: Dictionary = defs.config.far.kinds[p.kind]
	var stacks := []
	var kit := {}
	for s in t.kit:
		Inventory.add(stacks, s.item, int(s.qty))
		kit[s.item] = int(kit.get(s.item, 0)) + int(s.qty)
	var hungry: bool = int(p.hungry) > 0
	var real: Dictionary = p.get("goods", {})
	if not real.is_empty():
		# 0.85 (the designer: "traders come from other villages that are real"): a far place that
		# stands for a built village carries what that village had to spare (its summary's `goods`,
		# Atlas.spare_goods), a share of each; what goes on the road comes off its goods, and what
		# comes back unsold or bought goes on them (`_carry_home`).
		var keys := real.keys()
		keys.sort()
		for item in keys:
			if not defs.has("items", String(item)):
				continue
			var share: float = world.rng.randf_range(0.6, 1.0)
			if hungry and float(defs.get_def("items", String(item)).get("properties", Trade.NONE).get("nutrition", 0.0)) > 0.0:
				continue
			var n := mini(REAL_MOST, int(int(real[item]) * share * REAL_SHARE))
			if n <= 0:
				continue
			Inventory.add(stacks, String(item), n)
			real[item] = int(real[item]) - n
			if int(real[item]) <= 0:
				real.erase(item)
	for g in (kind.makes if real.is_empty() and not p.has("goods") else []):
		var share: float = world.rng.randf_range(0.6, 1.0)
		if hungry and float(defs.get_def("items", g.item).get("properties", Trade.NONE).get("nutrition", 0.0)) > 0.0:
			continue
		var as_plan: Array = Lazy.l("res://sim/systems/calligraphy.gd").normal(defs, String(g.item))   # 0.68: an old writing in the data is a plan in ink of that building
		Inventory.add(stacks, String(as_plan[0]), maxi(1, int(int(g.qty) * share)), 0.0, 0, Inventory.NO_EN, String(as_plan[1]))
	for r in t.get("remedies", []):   # 0.89: a few doses for the villages with nobody to brew (no draw: the same every trader)
		if defs.has("items", String(r.item)):
			Inventory.add(stacks, String(r.item), int(r.qty))
	var coin: int = world.rng.randi_range(int(kind.coin[0]), int(kind.coin[1])) * (2 if hungry else 1)
	# 0.85 (the world's economy): a trader's coin is their home's own, from its purse (`purse`), and
	# what they bring back goes into it (`_carry_home`): coin crosses the gate both ways and is never
	# made or lost there. A purse grown from the map's buying sends more to buy with.
	var purse := purse(defs, p)
	coin = mini(purse, coin + purse / PURSE_SPEND)
	p.coin = purse - coin
	if coin > 0 and _coin(defs) != "":
		Inventory.add(stacks, _coin(defs), coin)
	return {"stacks": stacks, "kit": kit}


## 0.95 (playtest: "traders turn up overloaded"): what a far trader sets out with (a real village's
## goods, 60 of each, or its kind's `makes`) was never weighed: Ida came with 340 kg on a 120 kg cart.
## The trade goods (not the road kit, coin, or remedies) are cut to what the carry limit leaves, all of
## them by one share and then the heaviest a unit at a time; what stays behind goes back on the far
## place's goods (a real village's). Returns how many units were left behind.
static func shed_to_limit(defs, e, kit: Dictionary, p: Dictionary = {}) -> int:
	var limit := Inventory.carry_limit(defs, e)
	var total := Inventory.weight(defs, e.inventory)
	if total <= limit + 0.001:
		return 0
	var keep := {}   # what is never shed: the kit and the purse's coin, remedies
	for k in kit:
		keep[k] = int(kit[k])
	var goods := []   # [stack, unit weight] of what may be shed
	var goods_w := 0.0
	for st in e.inventory:
		var w := float(defs.get_def("items", st.item).get("weight", 0.0))
		if w <= 0.0 or st.item == _coin(defs) or defs.get_def("items", st.item).has("remedy"):
			continue
		var spare := int(st.qty) - int(keep.get(st.item, 0))
		keep[st.item] = maxi(0, int(keep.get(st.item, 0)) - int(st.qty))
		if spare > 0:
			goods.append([st, w, spare])
			goods_w += w * spare
	if goods.is_empty():
		return 0
	var room := maxf(0.0, limit - (total - goods_w))
	var share := room / goods_w
	var left := {}
	for g in goods:
		var cut: int = int(g[2]) - int(floor(int(g[2]) * share))
		if cut > 0:
			g[0].qty = int(g[0].qty) - cut
			g[2] = int(g[2]) - cut
			left[g[0].item] = int(left.get(g[0].item, 0)) + cut
			total -= cut * float(g[1])
	goods.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	for g in goods:
		while total > limit + 0.001 and int(g[2]) > 0:
			g[0].qty = int(g[0].qty) - 1
			g[2] = int(g[2]) - 1
			left[g[0].item] = int(left.get(g[0].item, 0)) + 1
			total -= float(g[1])
	var n := 0
	for item in left:
		n += int(left[item])
		if p.has("goods") and not (p.goods is Array):
			p.goods[item] = int(p.goods.get(item, 0)) + int(left[item])
	e.inventory = e.inventory.filter(func(st): return int(st.qty) > 0)
	return n


## 0.95: a trader who came overloaded before the fix leaves the excess behind on load (back on
## their place's goods, out of the ledger). Idempotent: a trader within the limit sheds nothing.
static func shed_on_load(world, defs) -> int:
	var n := 0
	for e in world.entities.values():
		if e.kind != "person" or not e.alive or not e.ai.has("trader"):
			continue
		var before := {}
		for st in e.inventory:
			before[st.item] = int(before.get(st.item, 0)) + int(st.qty)
		var p := {}
		for q in world.far.get("places", []):
			if int(q.id) == int(e.ai.trader.get("from", -1)):
				p = q
		var k := shed_to_limit(defs, e, e.ai.trader.get("kit", {}), p)
		if k > 0:
			for item in before:
				world.ledger_change(item, Inventory.count(e.inventory, item) - int(before[item]))
		n += k
	return n


const REAL_SHARE := 0.5   # 0.85: a trader from a real village carries this share of each of its goods (x 0.6..1)
const REAL_MOST := 60     # ...and no more than this of any one
const GOODS_MOST := 12    # ...and its goods keep this many kinds at most (the least worth go)
const PURSE_START := 3   # 0.85: a far place's purse begins at this many traders' worth of coin (its kind's)
const PURSE_SPEND := 4   # ...and a trader takes a share this big of it beyond their roll (1/4)
const PURSE_MOST := 400  # ...and holds no more than this (beyond it, the country's own spending)


## 0.85: a far place's coin (whole number on the place, `coin`), begun from its kind the first time
## it is asked (no draw: a hash of its id), so older worlds take it up as they go.
static func purse(defs, p: Dictionary) -> int:
	if not p.has("coin"):
		var kind: Dictionary = defs.config.far.kinds.get(String(p.get("kind", "")), {})
		var r: Array = kind.get("coin", [4, 10])
		var lo := int(r[0])
		var hi := int(r[1])
		p["coin"] = (lo + (int(p.get("id", 0)) * 7919) % maxi(1, hi - lo + 1)) * PURSE_START
	return int(p.coin)


## Where a trader from a gate calls: the settlements (a store, and at least two people: a
## hermit is no market) nearest the gate, `stops` of them, then the player's home if it
## isn't one of those.
## 1.3 (systems/mercantile.gd): with `p` (the trader's far place), a village among the nearest
## `MARKET_STOPS` to the gate holding its market today, or a trading partner of that far place, is
## called at first (the nearest of the rest after it, `stops` in all).
const MARKET_STOPS := 4

static func _stops(world, defs, gate: Vector2i, p: Dictionary = {}) -> Array:
	var out := []
	var most: int = int(defs.config.far.trader.stops)
	var open := []
	for place_id in _by_distance(world, gate):
		if open.size() >= (MARKET_STOPS if not p.is_empty() else most):
			break
		if Raids.store_in(world, Places.area(world, place_id)) != null and Raids.members(world, place_id).size() >= 2 \
				and not Lazy.l("res://sim/systems/salt.gd").struck(world, place_id):   # (0.77: a razed village is struck off the roads)
			open.append(place_id)
	if not p.is_empty() and not Lazy.l(MERC).off:
		var M = Lazy.l(MERC)
		var first := []
		for place_id in open:
			if M.is_market_day(world, defs, String(place_id)) or M.partners(world, String(place_id), "far:%d" % int(p.get("id", -1))):
				first.append(place_id)
		for place_id in first + open:
			if out.size() < most and not place_id in out:
				out.append(place_id)
	else:
		out = open.slice(0, most)
	var home := _pc_home(world)
	if home != "" and not home in out and Raids.store_in(world, Places.area(world, home)) != null:
		out.append(home)
	return out


static func _pc_home(world) -> String:
	var home := Places.home_id(world, world.pc_entity())
	return "" if Places.is_group_home(home) else home


# --- dealing with a settlement's store -------------------------------------------------------

## A trader's dealings with a settlement, by worth: they buy what their home values more
## than the place does (food only above `keep_food_days` of it; never fuel or seed; half
## of anything else; as far as their coin and their back go), then sell what the place
## values more than their home does (up to half of each thing, for up to half the place's
## coin). Each price is whole coin between the two worths. A move of items: the ledger is
## untouched. Returns {sold, bought} ({} if nothing moved).
static func _deal(world, defs, pack: Array, kit: Dictionary, limit: float, p: Dictionary, place_id: String) -> Dictionary:
	Trade.memo = {}  # the place's prices as they stand when the dealing begins (and worked out once)
	var res := _deal_at(world, defs, pack, kit, limit, p, place_id)
	Trade.memo = null
	return res


## 0.67: `worth_fn` (item -> worth) values for the trader instead of a far place's `worth` (a caravan's
## carrier, valuing by their own needs: systems/trip.gd); `p` is then unread.
## 0.71: `carrier` (with worth_fn: the caravan's carrier) has their side priced as a lot too, by the
## same rule as the village's (systems/pricing.gd): villager to villager, one rule.
## 0.88 (systems/rounds.gd): `keep_days` (>= 0) is what a village dealt with keeps of food in days a
## head (a neighbour's round: its season's target; else the trader's `keep_food_days`), and `allow`
## {item: most} lets it part with fuel or seed it can spare to a round that is after them; `only`,
## when valid, is what such a round buys (what it was sent for). A round's deal spends only the coin
## it was given: the carrier's own (`kit`) stays theirs.
## 1.3 (systems/mercantile.gd): `from_place` is where the visitor comes from ("" worked out: the
## carrier's home, else the far place "far:<id>"): on market day at `place_id`, and between trading
## partners, the margin narrows (Mercantile.margin). `sell_all` (a carry's second leg) sells every unit
## the village would take, not half. Goods left with the place's stall keeper are offered last
## (systems/consign.gd).
static func _deal_at(world, defs, pack: Array, kit: Dictionary, limit: float, p: Dictionary, place_id: String, worth_fn := Callable(), carrier = null, keep_days := -1.0, allow: Dictionary = {}, only := Callable(), from_place := "", sell_all := false) -> Dictionary:
	var Pricing = Lazy.l("res://sim/systems/pricing.gd")   # 0.71: a lot priced unit by unit
	var store: Variant = Raids.store_in(world, Places.area(world, place_id))   # (its coin is here; 0.38: food spare judged on all its stores, below)
	var people: Array = Raids.members(world, place_id)
	var coin := _coin(defs)
	if store == null or people.is_empty() or coin == "":
		return {}
	var rep = people[0]
	var t: Dictionary = defs.config.far.trader
	var cv: float = Lazy.l("res://sim/systems/trade.gd").coin_worth(world, defs)   # 0.97: less as coin is struck
	if from_place == "":
		from_place = Places.home_id(world, carrier) if carrier != null else ("far:%d" % int(p.id) if p.has("id") else "")
	var margin: float = Lazy.l(MERC).margin(world, defs, place_id, float(t.margin), from_place)
	var home: Rect2i = Places.area(world, place_id)
	var all: Array = Places.stock_from(world, defs, home, store)   # 0.58: every store at the place (its coin may be in the storehouse, its tools too)
	var sold := {}
	var bought := {}
	# First what they buy (the place is paid in coin it can then spend).
	# 0.38: what the village can spare is judged on all its stores (the buying is from this one)
	var food_spare: float = minf(AI.food_in(defs, all), Places.food_at(world, defs, home) - people.size() * Raids.per_day_food(defs) * (keep_days if keep_days >= 0.0 else float(t.keep_food_days)))
	var items := []
	for st in all:
		if not st.item in items:  # 0.30: two grades of one thing are two stacks
			items.append(st.item)
	items.sort()
	for item in items:
		if item == coin or item == PLAN or item == SCROLL:   # (0.68: plans are dealt by what they teach, below; 0.69.1: scrolls not at all)
			continue
		var d: Dictionary = defs.get_def("items", item)
		var props: Dictionary = d.get("properties", Trade.NONE)
		if (float(props.get("fuel", 0.0)) > 0.0 or "seed" in d.get("tags", Trade.NO_TAGS)) and not allow.has(item):
			continue
		if only.is_valid() and not bool(only.call(item)):
			continue
		var n: int = Places.count_at(world, defs, home, item)
		var nut: float = float(props.get("nutrition", 0.0))
		if nut > 0.0:
			n = mini(n, int(food_spare / nut))
		else:
			n /= 2
		if allow.has(item):
			n = mini(n, int(allow[item]))
		var w: float = float(d.get("weight", 0.0))
		if w > 0.0:
			n = mini(n, int((limit - Inventory.weight(defs, pack)) / w))
		var purse: int = Inventory.count(pack, coin) - (int(kit.get(coin, 0)) if keep_days >= 0.0 else 0)   # (0.88: a round's own coin only)
		if n <= 0 or purse <= 0:
			continue  # (before any valuing: most of a store is food its people need)
		var tv: float = float(worth_fn.call(item)) if worth_fn.is_valid() else worth(defs, p, item)
		# 0.71 (systems/pricing.gd): unit by unit, the village's worth of each it parts with (dearer as
		# its stock falls, cheap while it is glut that would rot) and the trader's of each it takes
		# (what is left of it; food that would turn on the road home at the floor); bought while each
		# is worth the trader's margin
		var vu: Array = Pricing.lot(world, defs, rep, item, n, false, [all]).units
		var tu: Array = Pricing.lot(world, defs, carrier, item, n, true, [all]).units if carrier != null \
				else Pricing.carried(defs, item, n, [all], tv, 24.0 * float(p.get("days", 0)) if not worth_fn.is_valid() else 0.0)
		n = _worth_while(tu, vu, margin)
		if n <= 0:
			continue
		var pay := _lot_price(n, vu, tu, cv)
		while pay < 0 and n > 1:   # (0.71: the two sides' means move apart with the lot: fewer may make a whole coin)
			n -= 1
			pay = _lot_price(n, vu, tu, cv)
		if pay > purse:
			n = n * purse / pay
			pay = _lot_price(n, vu, tu, cv)
			while n > 0 and pay > purse:   # 0.85: a lot cut to the purse is dearer a unit (its first units are): cut again until it fits
				n = mini(n - 1, n * purse / maxi(1, pay))
				pay = _lot_price(n, vu, tu, cv)
		if n <= 0 or pay < 0 or pay > purse:
			continue
		Places.fetch_at(world, defs, home, item, n, pack, store)
		_move(pack, _into(world, defs, rep, home, store, coin).storage, coin, pay)
		food_spare -= n * nut
		bought[item] = n
	# Then what they sell: for no more than half the coin the place now has.
	var budget: int = (Places.count_at(world, defs, home, coin) + 1) / 2
	items = []
	for st in pack:
		if not st.item in items:
			items.append(st.item)
	items.sort()
	for item in items:
		var have: int = Inventory.count(pack, item) - int(kit.get(item, 0))
		var purse: int = budget
		if item == coin or item == PLAN or item == SCROLL or have <= 0 or purse <= 0 or bought.has(item):
			continue
		var tv: float = float(worth_fn.call(item)) if worth_fn.is_valid() else worth(defs, p, item)
		var into = Places.store_for(world, defs, rep, home, item)   # 0.58: the store it belongs in, with room
		if into == null:   # (0.40: a place whose only store is a granary)
			continue
		# 0.71 (systems/pricing.gd): the village's worth of each it would take, falling as its stores
		# fill (and food past what it could eat before it turns, at the floor); sold while each is
		# worth the trader's margin to it
		var vu: Array = Pricing.lot(world, defs, rep, item, have, true, [pack]).units
		var tu: Array = Pricing.lot(world, defs, carrier, item, have, false, [pack]).units if carrier != null else Pricing.carried(defs, item, have, [pack], tv, 0.0)
		var n: int = mini(have if sell_all else (have + 1) / 2, _worth_while(vu, tu, margin))
		if n <= 0:
			continue
		var pay := _lot_price(n, tu, vu, cv)
		while pay < 0 and n < have and float(vu[n]) >= float(tu[n]) * margin:   # 0.50.3: a coin is worth 8 now: a cheap thing is sold by enough of it to make a whole coin
			n += 1
			pay = _lot_price(n, tu, vu, cv)
		if pay > purse:
			n = n * purse / pay
			pay = _lot_price(n, tu, vu, cv)
			while n > 0 and pay > purse:   # 0.85: as above
				n = mini(n - 1, n * purse / maxi(1, pay))
				pay = _lot_price(n, tu, vu, cv)
		if n <= 0 or pay < 0 or pay > purse:
			continue
		_move(pack, into.storage, item, n)
		Places.fetch_at(world, defs, home, coin, pay, pack, store)
		budget -= pay
		sold[item] = n
	# 0.68 (systems/calligraphy.gd): plans, by what each teaches: bought where they were written, sold where nobody knows the thing
	var pw := Callable()
	if worth_fn.is_valid():
		pw = func(key: String) -> float: return float(worth_fn.call(Inventory.key(PLAN, 0, Inventory.NO_EN, key)))
	var pd: Dictionary = Lazy.l("res://sim/systems/calligraphy.gd").trader_deal(world, defs, pack, place_id, store, rep, coin, margin, cv, pw)
	for key in pd.bought:
		bought[Inventory.key(PLAN, 0, Inventory.NO_EN, key)] = int(pd.bought[key])
	for key in pd.sold:
		sold[Inventory.key(PLAN, 0, Inventory.NO_EN, key)] = int(pd.sold[key])
	# 1.3 (systems/consign.gd): what others left with the stall keeper to sell, by the visitor's worth
	if not only.is_valid():
		var cs: Dictionary = _buy_left(world, defs, pack, kit, limit, p, place_id, worth_fn, carrier, keep_days >= 0.0, margin, cv, _into(world, defs, rep, home, store, coin))
		for key in cs:
			bought[key] = int(bought.get(key, 0)) + int(cs[key])
	if sold.is_empty() and bought.is_empty():
		return {}
	return {"sold": sold, "bought": bought}


## 1.3 (systems/consign.gd): a visitor buys what was left with `place_id`'s stall keeper, valuing it as `_deal_at` has them
## value things; `own_coin`: the coin in their kit stays theirs; `into`, the store the keeper's share goes to. {key: n}.
static func _buy_left(world, defs, pack: Array, kit: Dictionary, limit: float, p: Dictionary, place_id: String, worth_fn: Callable, carrier, own_coin: bool, margin: float, cv: float, into) -> Dictionary:
	var Pricing = Lazy.l("res://sim/systems/pricing.gd")
	var coin := _coin(defs)
	var road: float = 24.0 * float(p.get("days", 0)) if not worth_fn.is_valid() and carrier == null else 0.0
	var units_fn := func(key: String, n: int) -> Array:
		if carrier != null:
			return Pricing.lot(world, defs, carrier, key, n, true, [[]]).units
		var tv0 := 0.0
		if worth_fn.is_valid():
			tv0 = float(worth_fn.call(key))
		elif key.contains("#"):   # 1.5 (leave_writings): by what is written on it
			tv0 = Lazy.l("res://sim/systems/calligraphy.gd").worth_in(world, defs, Inventory.key_plan(key))
		else:   # (1.5: and by its grade: a fine thing was asked for as fine and valued as plain, so it never sold)
			tv0 = worth(defs, p, Inventory.key_item(key)) * float(Lazy.l("res://sim/systems/quality.gd").worth_mult(Inventory.key_grade(key)))
		return Pricing.carried(defs, Inventory.key_item(key), n, [[]], tv0, road)
	var purse_fn := func() -> int: return Inventory.count(pack, coin) - (int(kit.get(coin, 0)) if own_coin else 0)
	return Lazy.l(CONSIGN).sell(world, defs, place_id, pack, limit, units_fn, purse_fn, margin, cv, into)


## 1.6 (own_stall_sells; the designer: "Can I leave goods at my villages stall for traders from other villages to buy?"): `e`, who called
## at the player's village and has waited for the player to deal with them, buys at its stall what was left there to
## sell, as they turn to go: whoever is there to sell their own keeps all the coin, and the keeper has the rest.
static func at_players_stall(world, defs, e, kit: Dictionary, from_place: String) -> void:
	var pid := _pc_home(world)
	var store: Variant = Raids.store_in(world, Places.area(world, pid)) if pid != "" else null
	if store == null or _coin(defs) == "" or not Lazy.l(CONSIGN).holds(world, defs, pid):
		return
	var p: Variant = place_by_id(world, int(e.ai.trader.from)) if e.ai.has("trader") else null
	var cv: float = Lazy.l("res://sim/systems/trade.gd").coin_worth(world, defs)
	var margin: float = Lazy.l(MERC).margin(world, defs, pid, float(defs.config.far.trader.margin), from_place)
	_buy_left(world, defs, e.inventory, kit, Inventory.carry_limit(defs, e), p if p != null else {}, pid, Callable(), null if p != null else e, p == null, margin, cv,
			_into(world, defs, Places.members(world, pid)[0], Places.area(world, pid), store, _coin(defs)))


## 0.58: where coin (or anything) paid to a place goes: the store it belongs in, else `store` (1.6: if it takes it: Places.lay_in).
static func _into(world, defs, e, home: Rect2i, store, item: String):
	var s = Places.lay_in(world, defs, e, home, item, store)
	return s if s != null else store


static func _move(from: Array, to: Array, item: String, n: int) -> void:
	var got := Inventory.take(from, item, n)
	if int(got.qty) > 0:
		Inventory.give(to, item, got)


## What a trader takes home counts there: the food they bought fills the far store.
static func _carry_home(defs, p: Dictionary, pack: Array, kit: Dictionary) -> void:
	var coin := _coin(defs)
	if coin != "":   # 0.85: the coin they carry goes back into their home's purse
		p["coin"] = mini(PURSE_MOST, purse(defs, p) + maxi(0, Inventory.count(pack, coin) - int(kit.get(coin, 0))))
	if p.has("goods"):   # 0.85: and a real village's goods take back what wasn't sold and what was bought (not food: that's its store)
		var g: Dictionary = p.goods
		for st in pack:
			var item := String(st.item)
			var n: int = int(st.qty) - int(kit.get(item, 0))
			if n <= 0 or item == coin or item == PLAN or item == SCROLL or item == MAP or float(defs.get_def("items", item).get("properties", Trade.NONE).get("nutrition", 0.0)) > 0.0:   # (1.5: nor a map: `goods` holds no writing, so it came back blank)
				continue
			g[item] = int(g.get(item, 0)) + n
		if g.size() > GOODS_MOST:
			var rows := []
			for item in g:
				rows.append([Trade.base_worth(defs, item) * int(g[item]), item])
			rows.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
			for r in rows.slice(GOODS_MOST):
				g.erase(r[1])
	var per_day := Raids.per_day_food(defs)
	var nutrition := 0.0
	for st in pack:
		var n: int = int(st.qty) - int(kit.get(st.item, 0))
		if n > 0:
			nutrition += n * float(defs.get_def("items", st.item).get("properties", Trade.NONE).get("nutrition", 0.0))
	if nutrition > 0.0 and int(p.people) > 0:
		p.food = mini(int(p.food) + int(nutrition / per_day * UNIT), int(p.people) * int(defs.config.far.store_days) * UNIT)


# --- the day step: a visit at once -----------------------------------------------------------

## A whole visit with nobody watching: the pack comes onto the map (into the ledger), deals
## at each settlement it would call at (not the player's home), and goes home again.
static func _visit_abstract(world, defs, p: Dictionary) -> void:
	var stops := _stops(world, defs, gate_pos(world, defs, String(p.gate)), p)
	if stops.is_empty():
		return
	var pk := _pack(world, defs, p)
	var porter := Entity.new()   # 0.95: an abstract trader carries no more than a real one (Strength 10)
	porter.attributes = {"strength": 10}
	porter.inventory = pk.stacks
	shed_to_limit(defs, porter, pk.kit, p)
	var stacks: Array = porter.inventory
	for st in stacks:
		world.ledger_change(st.item, int(st.qty))
	p.traveller = world.time
	var limit: float = float(defs.config.person.carry_weight) * Inventory.carry_mult(defs, stacks)   # 0.35: the handcart in the kit
	var home := _pc_home(world)
	var dealt := []
	for place_id in stops:
		if place_id == home:
			continue
		var res := _deal(world, defs, stacks, pk.kit, limit, p, place_id)
		if not res.is_empty():
			dealt.append({"place": place_id, "sold": res.sold, "bought": res.bought})
			Lazy.l(MERC).dealt(world, defs, place_id, "far:%d" % int(p.id))   # 1.3: a far trader's call is a deal between the two
	_carry_home(defs, p, stacks, pk.kit)
	for place_id in stops:
		Lazy.l("res://sim/systems/outlaws.gd").far_word(world, defs, p, place_id)   # 1.5: and word of how rich, and how well guarded, each was
	for st in stacks:
		world.ledger_change(st.item, -int(st.qty))
	Lazy.l("res://sim/systems/settling.gd").visited_abstract(world, p)   # 0.56: a partner who lives there came with it
	world.record("trader_came", [], {"from": int(p.id), "home": p.name, "gate": p.gate, "passed": true, "dealt": dealt})


## The day step with a trader due or on the map: the rest of their visit happens at once.
static func _settle(world, defs) -> void:
	var far: Dictionary = world.far
	if not far.due.is_empty():
		var p: Variant = place_by_id(world, int(far.due.from))
		far.due = {}
		if p != null and int(p.people) > 0:
			_visit_abstract(world, defs, p)
	if far.trader.is_empty():
		return
	var e = world.entities.get(int(far.trader.id))
	if e == null or not e.alive:
		far.trader = {}
		return
	var tr: Dictionary = e.ai.trader
	var p: Variant = place_by_id(world, int(tr.from))
	var first: int = int(tr.at) + (1 if tr.stage == "staying" else 0)
	if p != null and tr.stage in ["going", "staying"]:
		var home := _pc_home(world)
		for i in range(first, tr.stops.size()):
			if String(tr.stops[i]) != home:
				_dealt(world, e, p, String(tr.stops[i]), _deal(world, defs, e.inventory, tr.kit, Inventory.carry_limit(defs, e), p, String(tr.stops[i])))
	_depart(world, defs, e)


# --- a trader on the map ---------------------------------------------------------------------

static func is_trader(e) -> bool:
	return e.kind == "person" and e.ai.has("trader")


## The trader now on the map (alive), or null.
static func trader(world) -> Variant:
	var tr: Dictionary = world.far.get("trader", {})
	if tr.is_empty():
		return null
	var e = world.entities.get(int(tr.id))
	return e if e != null and e.alive and e.ai.has("trader") else null


## Once a game hour (Sim.step): the far places are founded; a trader who is due arrives;
## word from far places is heard.
static func hour(world, defs) -> void:
	ensure(world, defs)
	if world.skipping:
		return
	var far: Dictionary = world.far
	if not far.due.is_empty() and world.time >= int(far.due.at):
		var p: Variant = place_by_id(world, int(far.due.from))
		far.due = {}
		if p != null and int(p.people) > 0:
			_arrive(world, defs, p)
	if not far.trader.is_empty() and trader(world) == null:
		far.trader = {}  # died on the road
	# (0.38: word from far places travels with traders and migrants: systems/news.gd)


## A trader steps onto the map at their gate, with their pack (into the ledger).
static func _arrive(world, defs, p: Dictionary) -> void:
	var gate := gate_pos(world, defs, String(p.gate))
	var stops := _stops(world, defs, gate, p)
	if stops.is_empty() or not world.map.walkable(gate):
		return
	var t: Dictionary = defs.config.far.trader
	var Settling = Lazy.l("res://sim/systems/settling.gd")
	var back = Settling.comes_back(world, p)   # 0.56: someone's partner who lives there is the one who comes
	var e: Entity = back if back != null else Entity.new()
	var folk := ""
	if back == null:
		e.id = world.new_id()
		e.kind = "person"
		e.persistent = false
		folk = Peoples.for_far(world, defs, p)   # format 14: mostly the place's own people
		var own: Array = Lazy.l("res://sim/systems/tongues.gd").names(defs, Lazy.l("res://sim/systems/tongues.gd").of_far(defs, p))   # 0.93: their home's culture
		e.name = Newcomer._unused_name(world, t.names if own.is_empty() else own)
		e.born = world.time - world.rng.randi_range(22, 55) * Clock.year_seconds(defs.config.calendar)
		e.colour = t.get("colour", "")
		for n in defs.ids("needs"):
			e.needs[n] = 100.0
		for a in ["strength", "dexterity", "willpower"]:
			e.attributes[a] = 10
		for sk in t.skills:
			e.skills[sk] = float(t.skills[sk])
	var pk := _pack(world, defs, p)
	e.inventory = pk.stacks
	e.pos = gate
	var pc = world.pc_entity()
	var near: bool = pc.pos != null and (Vector2(pc.pos) - Vector2(gate)).length() <= float(defs.config.tiers.bubble_radius)
	e.tier = 1 if near else 2
	if not near:
		e.t2 = {"activity": "travel"}
	e.ai["trader"] = {"from": int(p.id), "home": p.name, "gate": p.gate, "stops": stops, "at": -1, "stage": "going", "until": 0,
			"spot": [gate.x, gate.y], "kit": pk.kit}
	world._defs = defs
	if back == null:
		Peoples.become(defs, e, folk)
		world.add(e)
	else:
		Settling.revive(world, defs, e, gate, p)   # alive again at the gate, their regard their own
	shed_to_limit(defs, e, pk.kit, p)   # 0.95: never more than they can carry (strength as their people have it)
	for st in e.inventory:
		world.ledger_change(st.item, int(st.qty))
	world.far.trader = {"id": e.id, "from": int(p.id)}
	p.traveller = world.time
	# 0.30 (playtest: who comes and how generous they are follows the bonds): the trader arrives
	# thinking of the player what their place has come to think (see `standing`), so the
	# price they give (trade's own rule: by regard) is the place's, not a stranger's.
	var known := standing(world, p) if back == null else 0
	if known > 0 and pc != null and pc.alive:
		Social.shift(world, e.id, pc.id, float(known))
	_move_on(world, defs, e)
	world.record("trader_came", [e.id], {"from": int(p.id), "home": p.name, "gate": p.gate, "name": e.name, "standing": known, "back": 1 if back != null else 0})


## On to the next settlement that still has a store, or back to the gate.
static func _move_on(world, defs, e) -> void:
	var tr: Dictionary = e.ai.trader
	if String(tr.stage) == "staying" and int(tr.at) >= 0 and int(tr.at) < tr.stops.size() and String(tr.stops[int(tr.at)]) == _pc_home(world):
		at_players_stall(world, defs, e, tr.kit, "far:%d" % int(tr.from))   # 1.6 (own_stall_sells)
	e.ai.erase("visit")
	e.ai["next_think"] = 0
	e.ai["idle_until"] = 0
	while true:
		tr.at = int(tr.at) + 1
		if int(tr.at) >= tr.stops.size():
			var gate := gate_pos(world, defs, String(tr.gate))
			tr.stage = "leaving"
			tr.spot = [gate.x, gate.y]
			return
		var store: Variant = Raids.store_in(world, Places.area(world, String(tr.stops[int(tr.at)])))
		if store == null:
			continue
		var spot: Vector2i = Lazy.l(BUILDINGS).market_spot(world, defs, String(tr.stops[int(tr.at)]), e.pos)   # 0.86: to the market stall, where there is one
		if spot.x < 0:
			spot = Places.beside(world, defs, store, e.pos)
		if spot.x < 0:
			continue
		tr.stage = "going"
		tr.spot = [spot.x, spot.y]
		return


## At the end of a leg: at a settlement they deal with its store (not the player's: that
## is the player's to do) and stay; at the gate they are gone (removed by `retier`, outside
## the tick's pass over everyone).
static func _reach(world, defs, e) -> void:
	var tr: Dictionary = e.ai.trader
	if tr.stage == "leaving":
		tr.stage = "gone"
		e.action = null if e.action != null and e.action.type == "walk" else e.action
		return
	var place_id := String(tr.stops[int(tr.at)])
	var area := Places.area(world, place_id)
	tr.stage = "staying"
	tr.until = world.time + int(defs.config.far.trader.stay_hours) * Clock.HOUR
	var ground: Array = Lazy.l(BUILDINGS).market_ground(world, defs, place_id)   # 0.86: the stay passed about the market stall
	e.ai["visit"] = ground if not ground.is_empty() else [area.position.x, area.position.y, area.size.x, area.size.y]
	world.record("trader_at", [e.id], {"place": place_id, "home": tr.home})
	# 0.57 (playtest: Brida "returning to my homestead when I was a day's walk away and by the time I
	# got home she wasn't there"): at a partner's home the trader waits for them, up to
	# `partners.wait_hours`, and stays `stay_after_hours` once they are there (`_wait_on`).
	var mate = _partner_at(world, e, place_id)
	if mate != null:
		var pc: Dictionary = defs.config.get("partners", {})
		tr.until = maxi(int(tr.until), world.time + int(pc.get("wait_hours", 0)) * Clock.HOUR)
		tr["waits"] = int(mate.id)
		world.record("partner_waits", [e.id, mate.id], {"place": place_id, "home": tr.home, "until": int(tr.until)})
	var p: Variant = place_by_id(world, int(tr.from))
	if p != null and place_id != _pc_home(world):
		_dealt(world, e, p, place_id, _deal(world, defs, e.inventory, tr.kit, Inventory.carry_limit(defs, e), p, place_id))


## 0.57: the trader's partner who lives at `place_id`, if any.
static func _partner_at(world, e, place_id: String):
	for b in Social.bonds_of(world, e.id, "partner"):
		var o = world.entities.get(int(b.b) if int(b.a) == e.id else int(b.a))
		if o != null and o.alive and Places.home_id(world, o) == place_id:
			return o
	return null


## 0.57: a trader waiting at a partner's home: once the partner is home (on the map within the
## place's area, or away from the player's sight in tier 2 or 3, where they are at home), the
## wait gives way to a stay of `stay_after_hours` with them; a partner gone, the usual stay.
static func _wait_on(world, defs, e) -> void:
	var tr: Dictionary = e.ai.trader
	if not tr.has("waits") or tr.stage != "staying":
		return
	var mate = world.entities.get(int(tr.waits))
	var stay: int = maxi(int(defs.config.far.trader.stay_hours), int(defs.config.get("partners", {}).get("stay_after_hours", 0))) * Clock.HOUR
	if mate == null or not mate.alive:
		tr.erase("waits")
		tr.until = mini(int(tr.until), world.time + int(defs.config.far.trader.stay_hours) * Clock.HOUR)
		return
	var place_id := String(tr.stops[int(tr.at)]) if int(tr.at) >= 0 and int(tr.at) < tr.stops.size() else ""
	var home: bool = mate.tier >= 2 and mate.id != world.pc
	if not home and mate.pos != null and place_id != "":
		home = Places.area(world, place_id).grow(4).has_point(mate.pos)
	if home:
		tr.erase("waits")
		tr.until = mini(int(tr.until), world.time + stay)
		world.record("partner_met", [e.id, mate.id], {"place": place_id, "until": int(tr.until)})


static func _dealt(world, e, p: Dictionary, place_id: String, res: Dictionary) -> void:
	Lazy.l("res://sim/systems/outlaws.gd").far_word(world, world._defs, p, place_id)   # 1.5: word of its riches goes home with them
	if not res.is_empty():
		world.record("trader_dealt", [e.id], {"place": place_id, "home": p.name, "sold": res.sold, "bought": res.bought})
		Lazy.l(MERC).dealt(world, world._defs, place_id, "far:%d" % int(p.id))   # 1.3: a far trader's call is a deal between the two


## The trader leaves the world: what they carry leaves the ledger (the food they bought
## counts at home), and they are forgotten, as a passer-by is.
static func _depart(world, defs, e) -> void:
	var tr: Dictionary = e.ai.trader
	var p: Variant = place_by_id(world, int(tr.from))
	if p != null:
		_carry_home(defs, p, e.inventory, tr.kit)
		# 0.30: and word of how they were met: what this trader came to think of the player
		# (the chats, the favours, the gifts, the fair dealing) is what the place thinks now.
		var pc = world.pc_entity()
		if pc != null and pc.alive:
			p["regard"] = clampi(roundi(Social.opinion(world, e.id, pc.id)), -STANDING_MOST, STANDING_MOST)
	Combat.leave_combat(world, e)
	for s in e.inventory:
		world.ledger_change(s.item, -int(s.qty))
	if int(world.far.get("trader", {}).get("id", -1)) == e.id:
		world.far.trader = {}   # (0.56: one going home after failing to settle is not the trader on the road)
	var Settling = Lazy.l("res://sim/systems/settling.gd")
	if p != null and Settling.keeps(world, e):
		# 0.56: a partner left on the map: they go home beyond it and are kept (not forgotten),
		# their bonds and regard with them; their place's next trader is them (Settling).
		world.record("trader_left", [e.id], {"name": e.name, "from": int(tr.from), "home": tr.home, "gate": tr.gate, "kept": 1})
		Settling.go_abroad(world, defs, e, p)
		return
	for k in world.opinions.keys():
		if k.x == e.id or k.y == e.id:
			world.opinions.erase(k)
	for b in world.bonds.duplicate():
		if int(b.a) == e.id or int(b.b) == e.id:
			world.bonds.erase(b)
			world.touch_bonds()
	world._home_cache = {}
	world.entities.erase(e.id)
	world._ids_cache = []
	world.record("trader_left", [], {"name": e.name, "from": int(tr.from), "home": tr.home, "gate": tr.gate})


## Once a game minute (Tiers.update): a trader has no home to be away in, so their tier is
## the distance to the player alone; away, they keep their place on the road. And a trader
## who has reached their gate goes.
static func retier(world, defs, e, pc) -> void:
	if e.ai.trader.stage == "gone":
		_depart(world, defs, e)
		return
	if e.pos == null or pc.pos == null:
		return
	var d: float = (Vector2(e.pos) - Vector2(pc.pos)).length()
	var r: float = defs.config.tiers.bubble_radius
	if e.tier == 1 and d > r + float(defs.config.tiers.hysteresis):
		Combat.leave_combat(world, e)
		if e.action != null and e.action.type != "sleep":
			e.action = null
		e.t2 = {"activity": "sleep" if e.action != null else "travel"}
		e.tier = 2
	elif e.tier == 2 and d <= r:
		e.tier = 1
		e.ai["next_think"] = 0
		e.ai["idle_until"] = 0


const COLD_STOP := 40.0   # 0.50: warmth below which a trader away stops at a fire by day


## How much the AI wants to get on with the round (AI.choose): by day it is their business,
## above chores and below a pressing need; by night sleep comes first; while staying
## somewhere it only just beats idling (and `act` then lets them idle about the place).
static func urge(world, defs, e) -> float:
	var tr: Dictionary = e.ai.trader
	if tr.stage == "staying" and world.time < int(tr.until):
		return 0.06
	return 0.5 if Clock.daylight(world.time, defs.config.calendar) > 0.0 else 0.3


## In the bubble (the AI's "trader" goal). False when there's nothing to do but pass the
## time where they are staying.
static func act(world, defs, e) -> bool:
	var tr: Dictionary = e.ai.trader
	if tr.stage == "staying":
		_wait_on(world, defs, e)
		if world.time < int(tr.until):
			return false
		_move_on(world, defs, e)
	if tr.stage == "gone":
		return true
	var spot := Vector2i(int(tr.spot[0]), int(tr.spot[1]))
	if (Vector2(spot) - Vector2(e.pos)).length() <= NEAR:
		_reach(world, defs, e)
		return true
	if Commands.apply(world, defs, {"type": "walk_to", "x": spot.x, "y": spot.y, "who": e.id, "ai": true}) != "":
		_reach(world, defs, e)  # no way there: as good as arrived (the round must go on)
	return true


## Away from the player (Tiers.step): the road an hour at a time, as a raider's journey is;
## food from the pack and water from the streams by the road; asleep at night where they
## are. True when `e` is a trader (the hour is theirs).
static func hour_away(world, defs, e) -> bool:
	if not e.ai.has("trader"):
		return false
	var tr: Dictionary = e.ai.trader
	var Host = Lazy.l("res://sim/systems/hospitality.gd")   # 0.45: a household's open doors, an hour at a time
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if d.change.driver != "constant" or float(e.needs[id]) >= 60.0:
			continue
		var prop := String(d.get("satisfied_by", ""))
		var shared = Host.store_for(world, defs, e, prop)
		if shared == null and prop == "hydration":
			shared = Host.well_for(world, defs, e)
		if shared != null:
			var by := Places.beside(world, defs, shared, e.pos)
			if by.x >= 0:
				e.pos = by
				if Commands.apply(world, defs, {"type": "satisfy", "need": id, "who": e.id, "ai": true}) == "":
					continue
		if prop == "hydration":
			e.needs[id] = 100.0
		else:
			Commands.apply(world, defs, {"type": "satisfy", "need": id, "who": e.id, "ai": true})
	if tr.stage == "gone":
		return true
	var rest := AI._awake_need(defs)
	if rest != "" and Clock.daylight(world.time, defs.config.calendar) == 0.0 and float(e.needs[rest]) < 85.0:
		var bed: Vector2i = Host.guest_bed(world, defs, e)   # 0.45: a bed a household left open, if they're stopping there
		if bed.x < 0:
			bed = _fireside(world, defs, e)   # 0.50: else by a lit fire not shut to them (a winter night on the road kills)
		if bed.x >= 0:
			e.pos = bed
		Sleep.start(world, e, false)
		e.t2["activity"] = "sleep"
		return true
	if float(e.needs.get("warmth", 100.0)) < COLD_STOP:   # 0.50: freezing by day, they stop at a fire to warm through
		var fire := _fireside(world, defs, e)
		if fire.x >= 0:
			e.pos = fire
			e.t2["activity"] = "warm"
			return true
	e.t2["activity"] = "travel"
	if tr.stage == "staying":
		_wait_on(world, defs, e)
		if world.time >= int(tr.until):
			_move_on(world, defs, e)
		return true
	var spot := Vector2i(int(tr.spot[0]), int(tr.spot[1]))
	var tiles := Movement.tiles_an_hour(defs, e)   # 0.38 playtest: fewer pushing a loaded handcart
	e.pos = Raids._toward(world, e.pos, spot, tiles, defs)
	if e.pos == spot:
		_reach(world, defs, e)
	return true


## 0.50 (the margin's colder lean winters froze a trader on the road): a lit fire within
## Places.HOMELESS_REACH of where they are, not in a hut shut to them, else (-1, -1).
static func _fireside(world, defs, e) -> Vector2i:
	if e.bed != null:
		return Vector2i(-1, -1)
	var at := Places.warm_spot(world, defs, e, Rect2i())   # (its own spot when no fire is lit in reach: that is none)
	return at if world.warmth_at(at) > 0.0 else Vector2i(-1, -1)
