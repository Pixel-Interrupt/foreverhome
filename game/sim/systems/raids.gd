extends RefCounted
## Raids and rumour (Slice 4, piece R; design 4.2.2 "nature drives the people threat", 4.4
## "pressure readable before it hits").
##
## Rumour: when a settlement's store can't feed its people for a day, word reaches the
## player once a day, if anyone from there is about or the player is there.
##
## Raid: someone hungry for `raids.after_hungry_days` whose home store is empty sets out
## at night for a store that has food (the homestead's: it's the one the player keeps),
## takes a day's worth for themselves and goes home. In the bubble that is a person with
## `hostile` set walking up to the store, and the household's combat rules apply (a
## housemate with a club defends it); away from the player it's an abstract journey an
## hour at a time (`hour_away`), or a transfer in the day step. Either way `raided` goes
## into the homestead's history and the away card.

const BANDS := "res://sim/systems/bands.gd"   # 0.77: bands grow teeth
const CHASE_GROW := 4   # 0.58: tiles round a village's area a beaten raider is chased off within
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Movement := preload("res://sim/systems/movement.gd")   # 0.38 playtest: the road's pace, cart and all
const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const AI := preload("res://sim/systems/ai.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Light := preload("res://sim/systems/light.gd")   # 0.87: raiders go for a store in the dark
const Lazy := preload("res://sim/core/lazy.gd")   # 0.46
const Trade := preload("res://sim/systems/trade.gd")   # slice 5: the price rumour rides the same path
const TIERS := "res://sim/systems/tiers.gd"   # 0.79: the bubble's edge (Tiers.toward)
const SEA := "res://sim/systems/sea.gd"   # 0.77 Viking: a band's raid by longship (the hooks below are marked "0.77 sea")

const GIVE_UP_HOURS := 12.0   # a raid that hasn't reached the store by then turns back
const RESENTMENT := 20.0      # what the robbed think of the raider, per raid
const HOSTILE_WITHIN := 12    # tiles from the store inside which a raider counts as hostile (not on the road)
const WATCH_WITHIN := 6       # someone of the place awake this close to the store sends a raider back
const ODDS_FLOOR := 0.002    # 0.85: a target they can't win against still weighs a little: the starving pick the least bad
const ALONE_LEAST := 0.4     # 0.85: a lone raider's worth at least (Threat.fighter of the unarmed is ~0.6)
const SET_OUT_HOURS := [23, 0, 1, 2]  # raiders leave late, to arrive while households sleep


# --- shared -----------------------------------------------------------------------------

## The nutrition one person needs in a day (from the food need's constant drain).
static func per_day_food(defs) -> float:
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if d.get("satisfied_by", "") == "nutrition" and d.change.driver == "constant":
			return 100.0 / float(d.change.empty_after_hours) * 24.0
	return 12.5


## The store (a structure with storage) inside an area, or null.
static func store_in(world, area: Rect2i) -> Variant:
	var kept = null
	for s in world.structures:
		if not s.has("storage") or not area.has_point(Vector2i(s.pos[0], s.pos[1])):
			continue
		if world._defs != null and not Places.is_store(world._defs, s):
			continue  # a pile on the ground (or a nest: 0.38 playtest) isn't a place's store
		if world._defs != null and not Places.general(world._defs, s):   # (0.58: nor a craft's store, unless there's nothing else)
			if kept == null:
				kept = s   # 0.40: a granary or a cellar only if the place has no other store
			continue
		return s
	return kept


## Living people whose home is the place (the player character included).
static func members(world, place_id: String) -> Array:
	return Places.members(world, place_id).duplicate()   # 0.55 (speed): the roster's (the same people, in id order), not a scan of everyone


# --- rumour -----------------------------------------------------------------------------

## Once a game hour (Sim.step): the desperate decide whether to set out. (0.38: word of
## empty stores is news people carry now: systems/news.gd.)
static func hour(world, defs) -> void:
	if world.skipping:
		return
	if (world.time % Clock.DAY) / Clock.HOUR == 0:
		Lazy.l(SEA).day(world, defs)   # 0.77 sea: bands by the water build a longship now and then
	_set_out(world, defs)


# --- raids: deciding ---------------------------------------------------------------------

## Hungry, nothing at home, nothing in the pack: the state that makes a raider.
static func desperate(world, defs, e) -> bool:
	var cfg: Dictionary = defs.config.raids
	var food := ""
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).get("satisfied_by", "") == "nutrition":
			food = id
	if food == "" or e.needs.get(food, 100.0) >= float(cfg.desperate_below):
		return false
	if AI.food_in(defs, e.inventory) > 0.0:
		return false
	var home := Places.home_area(world, e)   # 0.38: every store at home, not the first
	return store_in(world, home) == null or Places.food_at(world, defs, home) < per_day_food(defs)


## Where to raid: a store in another place with at least `take_days` of food in it.
## 0.85 (the designer: "make sure the weak villages still raid to survive, but do it for survival
## and pick targets they can actually win against"): each such place is weighed by its food (ln,
## so enough beats most) x the odds by the square law, the raiders' worth S (the band's fighters,
## or the raider alone: Threat.fighter) against the place's night strength D (Trouble.night_strength,
## as the clash will decide it): (S²/(S²+D²))². A weak raider still sets out (hunger decides that:
## `desperate`, `dare`), but at the place it can best take food from, not the fullest and best
## defended. {"place": id, "store": s} or {}.
static func target_for(world, defs, e) -> Dictionary:
	var home := Places.home_id(world, e)
	var best := {}
	var least_food := per_day_food(defs) * float(defs.config.raids.take_days)
	var best_v := -1.0
	var s := raiders_worth(world, defs, e)
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	for p in world.map.places:
		if p.id == home:
			continue
		var area := Places.area(world, p.id)
		var rs: Array = Light.raid_store(world, defs, area)   # 0.38: the fullest of its stores (0.87: in the dark, if one is)
		var store: Variant = rs[0]
		if store == null:
			continue
		var food := AI.food_in(defs, store.storage)
		if food < least_food:
			continue
		var dn: float = Trouble.night_strength(world, defs, String(p.id), false)
		var odds := s * s / (s * s + dn * dn) if s > 0.0 else 0.0
		var v := maxf(odds * odds, ODDS_FLOOR) * log(1.0 + food / least_food)
		if bool(rs[1]):
			v *= float(Light.cfg(defs).get("raid_lit", 1.0))   # 0.87: every store lit: raiders shun the light
		if v > best_v:
			best_v = v
			best = {"place": p.id, "store": store}
	var gp := _grudge_place(world, defs, e)   # 0.50: a grudge picks the target, if there's anything there worth the walk
	if gp != "" and gp != home and (best.is_empty() or String(best.place) != gp):
		var area := Places.area(world, gp)
		var store: Variant = Light.raid_store(world, defs, area)[0]   # 0.87: a store in the dark, if there is one
		if store != null and AI.food_in(defs, store.storage) >= per_day_food(defs):
			return {"place": gp, "store": store}
	return best


## 0.85: what a raider brings to a clash: their band's fighters (Threat.fighter, the band out
## together), else themself alone; at least ALONE_LEAST (an unarmed starving peasant still counts).
static func raiders_worth(world, defs, e) -> float:
	var Threat = Lazy.l("res://sim/systems/threat.gd")
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var g = Groups.group_of(world, e)
	var s := 0.0
	if g != null and String(g.kind) == "group":
		for m in Groups.members(world, g):
			if m != null and m.alive:
				s += float(Threat.fighter(world, defs, m))
	if s <= 0.0:
		s = float(Threat.fighter(world, defs, e))
	return maxf(s, ALONE_LEAST)


## The place a raider's grudge points at: their band's (`grudge_place`), else the home of the
## one they hold the hottest grudge against, if it's hot enough to act on. "" if none.
static func _grudge_place(world, defs, e) -> String:
	var g = Lazy.l("res://sim/systems/groups.gd").group_of(world, e)
	if g != null and String(g.ai.get("grudge_place", "")) != "":
		return String(g.ai.grudge_place)
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	for b in Grudges.held_by(world, e):
		if Grudges.heat(b) < float(defs.config.trouble.grudge.act_at):
			break
		var t = world.entities.get(int(b.b))
		if t != null and t.alive:
			var tp: String = Places.home_id(world, t)
			if tp != "" and world.place_ids.has(tp):
				return tp
	return ""


## Every hour: the desperate set out at night (both tiers). The player never does.
static func _set_out(world, defs) -> void:
	if Clock.daylight(world.time, defs.config.calendar) > 0.0 or not ((world.time % Clock.DAY) / Clock.HOUR) in SET_OUT_HOURS:
		return
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		var id: int = e.id
		if e.kind != "person" or not e.alive or id == world.pc or e.ai.has("raid") or e.in_break:
			continue
		var home := Places.home_id(world, e)
		if home == "" or Places.is_group_home(home) or not desperate(world, defs, e):
			if e.ai.has(DESPERATE_SINCE):
				e.ai.erase(DESPERATE_SINCE)
			continue  # (a band's people raid together, at their leader's word: systems/groups.gd)
		if not e.ai.has(DESPERATE_SINCE):
			e.ai[DESPERATE_SINCE] = Clock.day(world.time)
		if _night_draw(world, e) >= dare(world, defs, e, float(Clock.day(world.time) - int(e.ai[DESPERATE_SINCE])) + 1.0):
			continue   # 0.84 (folk): asking, alms and moving come first; a raid only as a last resort
		var t := target_for(world, defs, e)
		if t.is_empty():
			continue
		start(world, defs, e, t)


# --- 0.84 (folk): the desperate, rarer ------------------------------------------------------------
#
# The designer's new land (9,1): twelve hungry villagers from six villages set out on Lindenthorpe in
# two weeks, one by one, and the player killed them all: "it's cosy with teeth, but there aren't many
# teeth if the only teeth are starving peasants". A desperate villager used to set out every night
# they were desperate. Now the night's chance is a function of how hungry and for how long, and of
# their nature, so a hungry household first asks for help (Asks), is given alms (Kindness.alms) or
# moves (Moving), which all run by day; raids with teeth come from strong villages (systems/forays.gd).
#   dare = DARE_MOST x hunger x nerve x ramp(days desperate)
# hunger: 0 at `raids.desperate_below`, 1 at nothing; ramp: 0 for DARE_GRACE days, full DARE_RAMP
# days after; nerve: bold x1.5, timid x0.35, caring x0.6. One draw a night a person, a hash of
# the world's seed, their id and the night (no draw on world.rng); the day step the same by
# `t2.hungry_days`.

const DESPERATE_SINCE := "desperate"   # ai: the day they were first found desperate at a setting-out hour
const DARE_MOST := 0.35
const DARE_GRACE := 2.0
const DARE_RAMP := 4.0
const NERVE := {"bold": 1.5, "timid": 0.35, "caring": 0.6}


## (tools only: the checks of a raid's mechanics set it, so the desperate set out on their first
## night as before 0.84; never set by the game)
static var always_dare := false


## The chance a night that someone desperate for `days` sets out to raid.
## `hunger` (0..1) given: the day step's, where `days` hungry is the measure (its needs are a day's end).
static func dare(world, defs, e, days: float, hunger := -1.0) -> float:
	if always_dare:
		return 1.0
	if hunger >= 0.0:
		return clampf(DARE_MOST * hunger * _nerve(defs, e) * clampf((days - DARE_GRACE) / DARE_RAMP, 0.0, 1.0), 0.0, 1.0)
	var food := 100.0
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).get("satisfied_by", "") == "nutrition":
			food = float(e.needs.get(id, 100.0))
	var below := float(defs.config.raids.desperate_below)
	var h := clampf((below - food) / below, 0.0, 1.0)
	var ramp := clampf((days - DARE_GRACE) / DARE_RAMP, 0.0, 1.0)
	return clampf(DARE_MOST * h * _nerve(defs, e) * ramp, 0.0, 1.0)


static func _nerve(defs, e) -> float:
	var nerve := 1.0
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	for t in NERVE:
		if Traits.has(defs, e, t):
			nerve *= float(NERVE[t])
	return nerve


## A number in [0, 1) for `e` and tonight (the night is the day it began: the small hours count
## with the evening before), the same each hour of it.
static func _night_draw(world, e) -> float:
	var night := Clock.day(world.time - 12 * Clock.HOUR)
	return float(posmod(hash([int(world.world_seed), int(e.id), night, "dare"]), 1000003)) / 1000003.0


## `bold` (a band of three or more, slice 6): not a thief but a raider; engaged, they fight
## rather than run, and someone awake by the store doesn't turn them back.
static func start(world, defs, e, t: Dictionary, bold := false) -> void:
	var spot := Places.beside(world, defs, t.store, e.pos)
	if spot.x < 0:
		return
	e.ai["raid"] = {"stage": "going", "place": t.place, "store": int(t.store.id), "spot": [spot.x, spot.y], "since": world.time,
			"stance": e.stance.duplicate(), "bold": bold}
	if t.has("war"):
		e.ai.raid["war"] = String(t.war)   # 0.84 (folk): a village's war party (systems/forays.gd)
	# A thief, not a fighter: engaged, they run (Combat drives them while in a fight).
	e.stance = {"intent": "defensive" if bold else "flee", "method": String(e.stance.get("method", "melee"))}
	e.ai.erase("scout")   # 1.6
	_up(world, e)   # 0.58 (playtest: the Thornside band "were all asleep next to my granary"): a sleeper sets out awake
	if e.action != null:
		e.action = null
	e.ai["next_think"] = 0
	e.ai["idle_until"] = 0
	Lazy.l("res://sim/systems/poison.gd").arm_raider(world, defs, e)   # 0.46: a raider who knows poisons coats their weapon
	Lazy.l("res://sim/systems/clothes.gd").set_out(world, defs, [e])   # 0.79: armour on for the raid, the outfit back once home
	Lazy.l("res://sim/systems/remedies.gd").kit_up(world, defs, [e])   # 0.89: and a healing draught as kit
	var so := {"place": Places.home_id(world, e), "target": t.place, "bold": bold}
	if t.has("war"):
		so["war"] = 1
	world.record("raid_set_out", [e.id], so)   # (0.39: bold for the words)
	Lazy.l(SEA).set_out(world, defs, e, e.ai.raid)   # 0.77 sea: a band with a longship may go by water (a seat aboard for the first few)


# --- raids: doing --------------------------------------------------------------------------

## Takes up to `take_days` of food from the store into the raider's pack (a move, not a
## change: the ledger is untouched), most perishable first. Returns what was taken.
static func _take(world, defs, store: Dictionary, e) -> Dictionary:
	var want := per_day_food(defs) * float(defs.config.raids.take_days)
	var got := 0.0
	var taken := {}
	var order := []
	for st in store.storage:
		var d: Dictionary = defs.get_def("items", st.item)
		if float(d.get("properties", {}).get("nutrition", 0.0)) > 0.0:
			order.append(st.item)
	order.sort_custom(func(a, b):
		var fa: float = defs.get_def("items", a).get("spoilage", {}).get("fresh_for_hours", 1e9)
		var fb: float = defs.get_def("items", b).get("spoilage", {}).get("fresh_for_hours", 1e9)
		return fa < fb if fa != fb else a < b)
	for item in order:
		if got >= want:
			break
		var per: float = defs.get_def("items", item).properties.nutrition
		var have := Inventory.count(store.storage, item)
		have -= ceili(float(have) * Lazy.l("res://sim/systems/trouble.gd").kept_share(defs, store))   # 0.50: a stout store keeps some from a raider in a hurry
		var n := mini(have, int(ceil((want - got) / per)))
		n = mini(n, Inventory.room_for(defs, e, item))
		if n <= 0:
			continue
		var g := Inventory.take(store.storage, item, n)
		Inventory.give(e.inventory, item, g)
		got += g.qty * per
		taken[item] = taken.get(item, 0) + g.qty
	return taken


static func _robbed(world, defs, e, place: String, taken: Dictionary) -> void:
	var data := {"place": Places.home_id(world, e), "from": place, "taken": taken}
	if e.ai.has("raid") and e.ai.raid.has("war"):
		data["war"] = 1   # 0.84 (folk)
	world.record("raided", [e.id], data, true)
	if e.ai.has("raid") and e.ai.raid.has("war"):
		Lazy.l(BANDS).war_won(world, defs, String(e.ai.raid.war), place)   # 0.87: a head's grudge may raze it
	Lazy.l("res://sim/systems/training.gd").note_raided(world, place)   # 0.52: a raided village wants a training yard
	Lazy.l(BANDS).on_robbed(world, defs, e, place)   # 0.77: a raid won, in the band's memory
	if Lazy.l("res://sim/systems/culture.gd").feuding(world, Places.home_id(world, e), place):
		return   # 0.78: in a rebellion's feud the two villages lose no regard for it
	for o in members(world, place):
		if o != e:
			Social.shift(world, o.id, e.id, -RESENTMENT)


static func _finish(world, e) -> void:
	var raid: Dictionary = e.ai.raid
	if raid.has("stance"):
		e.stance = raid.stance
	e.ai.erase("raid")
	e.hostile = false
	Combat.leave_combat(world, e)
	if e.t2.get("activity", "") == "travel":
		e.t2["activity"] = "idle"


static func _home_spot(world, e) -> Vector2i:
	var home := Places.home_area(world, e)
	if e.bed != null:
		return e.bed
	return home.get_center() if home.size != Vector2i.ZERO else e.pos


## In the bubble: the AI's "raid" goal, each think.
static func act(world, defs, e) -> void:
	var raid: Dictionary = e.ai.raid
	_up(world, e)
	if raid.has("trip") and String(raid.stage) == "going" and Lazy.l("res://sim/systems/orders.gd").raider_razes(world, defs, e, raid):
		return   # 1.3 (band_raze): the band's leader ordered the village razed: a building alight first
	if raid.has("sea") and String(raid.stage) == "going" and Lazy.l(SEA).act(world, defs, e, raid):
		return   # 0.77 sea: to the longship, aboard (the voyage itself is the helm's: Rafts.ai_tick)
	var spot := Vector2i(raid.spot[0], raid.spot[1])
	if raid.stage == "going":
		var hurt: bool = e.hp < e.hp_max or not e.injuries.is_empty()
		if hurt or world.time - int(raid.since) > int(GIVE_UP_HOURS * Clock.HOUR):
			_turn_back(world, e, raid)
			return
		# Hostile only at the store, not on the road through their own village; and someone
		# of the place awake by the store sends them back empty-handed.
		if not e.hostile:   # 0.62: raised, never lowered on the way (their party may have turned them: refresh_hostile)
			e.hostile = Combat.dist(e.pos, spot) <= HOSTILE_WITHIN
		var watcher = _watched(world, spot, String(raid.place), e)
		if e.hostile and watcher != null and not bool(raid.get("bold", false)):  # a bold band presses on (slice 6)
			world.record("raid_foiled", [e.id, watcher.id], {"place": raid.place})
			Lazy.l("res://sim/systems/grudges.gd").on_caught(world, defs, e, watcher, String(raid.place))   # 0.50
			_turn_back(world, e, raid)
			return
		var store: Variant = Commands.store_near(world, defs, e.pos)
		if store != null and int(store.id) == int(raid.store):
			var taken := _take(world, defs, store, e)
			if raid.has("trip"):   # 0.67: one of a band raiding (systems/trip.gd) carries off goods as well as food, as a band's raider away does
				var more: Dictionary = Lazy.l("res://sim/systems/trouble.gd").plunder(world, defs, String(raid.place),
						float(defs.config.trouble.clash.take_per_raider), e.inventory, e)
				for k in more:
					taken[k] = int(taken.get(k, 0)) + int(more[k])
			elif Lazy.l(BANDS).member(world, defs, e) and Lazy.l(BANDS).unwatched(world, defs, String(raid.place), spot):
				taken.merge(Lazy.l(BANDS).take_arms(world, defs, store, e), true)   # 0.77: nobody awake to stop them: arms and coin too
			if not taken.is_empty():
				raid["taken"] = taken   # 0.70: laden, they are still a foe while the place is in reach (laden)
				_robbed(world, defs, e, String(raid.place), taken)
			_turn_back(world, e, raid)
			return
		Commands.apply(world, defs, {"type": "walk_to", "x": spot.x, "y": spot.y, "who": e.id, "ai": true})
	else:
		if Places.home_area(world, e).has_point(e.pos):
			_finish(world, e)
			return
		_chase_off(world, defs, e, raid)
		if _walking_to(e, spot):
			return   # 0.95: already on the way: a fresh route would throw away the step under way (a ford's 200 s, re-planned every think, was never crossed)
		Commands.apply(world, defs, {"type": "walk_to", "x": spot.x, "y": spot.y, "who": e.id, "ai": true})


static func _walking_to(e, spot: Vector2i) -> bool:
	if e.action == null or String(e.action.get("type", "")) != "walk" or e.action.has("dir"):
		return false
	var path: Array = e.action.get("path", [])
	return not path.is_empty() and Vector2i(int(path[-1][0]), int(path[-1][1])) == spot


## 0.45 (the player's day-130 raid: "my housemates do nothing while I get the shit beaten out of
## me"): a raider is hostile from the minute they come within HOSTILE_WITHIN of the store, not
## from their next think. `act` set it only when the AI thought (every half hour on a walk),
## so Idony walked up to the homestead still not hostile; joined to her fellow's fight she beat
## Wren for twenty-five minutes while the household, seeing no raider, went back to bed. Once
## a minute from Sim (before the threats are worked out); raises it for those going (`act` no
## longer lowers it), and a turn back and the raid's end lower it, as before.
static func refresh_hostile(world) -> void:
	var hostile := []
	var raiders := []
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind != "person" or not e.alive or e.tier != 1 or e.pos == null or not e.ai.has("raid"):
			continue
		raiders.append(e)
		var raid: Dictionary = e.ai.raid
		if not e.hostile and String(raid.get("stage", "")) == "going" and Combat.dist(e.pos, Vector2i(int(raid.spot[0]), int(raid.spot[1]))) <= HOSTILE_WITHIN:
			e.hostile = true
		if not e.hostile and laden(world, e):
			e.hostile = true   # 0.70: going off with the place's goods
		if e.hostile:
			hostile.append(e)
	# 0.62 (the player's day-197 raid: Cole and Wilmot, turned back, came to a fellow's side not
	# hostile, and the household counted them its own while they struck the band): a party turns
	# hostile together. Going with the rest, within NEAR of a hostile fellow; or in a fight with one
	# in the bubble, whatever their stage. On the way home and out of a fight, not (as _turn_back).
	for e in raiders:
		var going: bool = String(e.ai.raid.get("stage", "")) == "going"
		if e.hostile:
			if not going and e.combat.is_empty() and not laden(world, e):
				e.hostile = false
			continue
		if not going and e.combat.is_empty():
			continue
		for h in hostile:
			if Combat.one_party(world, e, h) and (not e.combat.is_empty() or Combat.dist(e.pos, h.pos) <= Combat.NEAR):
				e.hostile = true
				break


## 0.58: someone on a raid is on the move: asleep (set out from their bed at the camp, which
## until 0.58 kept the sleep: they travelled asleep and lay down where the road ended, beside the
## store), they wake. A raid is a night's work; they sleep when it's done.
static func _up(world, e) -> void:
	if e.action != null and e.action.type == "sleep" and not e.action.get("forced", false):
		world.record("woke", [e.id], {"reason": "raid", "slept": world.time - int(e.action.get("since", world.time))})
		e.action = null


## 0.58 (playtest: "if the raiders lose the clash they should fuck off, and if they don't fuck off
## we should chase them off"): a raider on the way home still in the village they came to rob,
## with one of its people awake and near, is chased off: once, said (`chased_off`, toasted at
## home), and they go at a run (the flee stance), the household thinking a little better of
## whoever did it. In the bubble; away, the road home is an hour's walk out of it anyway.
static func _chase_off(world, defs, e, raid: Dictionary) -> void:
	if raid.has("chased") or e.pos == null or laden(world, e):
		return   # (0.70: one with the place's goods isn't let go: laden)
	var place := String(raid.get("place", ""))
	if place == "" or not world.place_ids.has(place) or not Places.area(world, place).grow(CHASE_GROW).has_point(e.pos):
		return
	var by = _watched(world, e.pos, place, e)
	if by == null:
		return
	raid["chased"] = 1
	e.stance = {"intent": "flee", "method": String(e.stance.get("method", "melee"))}
	world.record("chased_off", [by.id, e.id], {"place": place})


static func _turn_back(world, e, raid: Dictionary) -> void:
	var home := _home_spot(world, e)
	raid["stage"] = "returning"
	raid["spot"] = [home.x, home.y]
	if laden(world, e):
		return   # 0.70: still a foe, and still in their fight if they were
	e.hostile = false
	Combat.leave_combat(world, e)
	if e.action != null and e.action.type == "walk":
		e.action = null


## 0.70 (the player's day-312 raid: five of the Barrowdown band let their fellows fight alone,
## walked into the homestead mid-fight, took its turnips, were chased off and went home with them;
## "should I just go kill them?"): a raider on the way home with the place's goods, still within
## CHASE_GROW of it, is a foe (hostile, refresh_hostile), not one to chase off: the household
## and the player go for them, and one who falls drops what they took (drop_taken). Empty-handed,
## or out of reach of the place, they are chased off and let go as before.
static func laden(world, e) -> bool:
	if not e.ai.has("raid") or e.pos == null:
		return false
	var raid: Dictionary = e.ai.raid
	var taken: Dictionary = raid.get("taken", {})
	if String(raid.get("stage", "")) != "returning" or taken.is_empty():
		return false
	var place := String(raid.get("place", ""))
	if place == "" or not world.place_ids.has(place) or not Places.area(world, place).grow(CHASE_GROW).has_point(e.pos):
		return false
	for item in taken:
		if Inventory.count(e.inventory, String(item)) > 0:
			return true
	return false


## 0.70: a raider dies (Needs.die) with goods they took on them: those goods go down in a pile
## where they fell, for the robbed to carry home. The rest of the pack is theirs, and goes with them.
static func drop_taken(world, defs, e) -> void:
	if not e.ai.has("raid") or e.pos == null:
		return
	var taken: Dictionary = e.ai.raid.get("taken", {})
	if taken.is_empty():
		return
	var kind := Commands.loose_kind(defs)
	if kind == "":
		return
	var pile = Commands.pile_at(world, defs, e.pos)
	for item in taken:
		var n := mini(int(taken[item]), Inventory.count(e.inventory, String(item)))
		if n <= 0:
			continue
		if pile == null:
			pile = world.add_structure(defs, kind, e.pos)
		Inventory.give(pile.storage, String(item), Inventory.take(e.inventory, String(item), n))
	e.ai.raid.erase("taken")


## Someone of the place, awake and in the bubble, within WATCH_WITHIN of the store; or null.
static func _watched(world, spot: Vector2i, place: String, raider) -> Variant:
	for o in members(world, place):
		if o == raider or o.tier != 1 or o.pos == null or (o.action != null and o.action.type == "sleep"):
			continue
		if Combat.dist(o.pos, spot) <= WATCH_WITHIN:
			return o
	return null


## Away from the player (the settlement tier, Tiers.step): the journey an hour at a time
## along the real path, at walking pace. True when the hour was spent raiding.
static func hour_away(world, defs, e) -> bool:
	if not e.ai.has("raid"):
		return false
	var raid: Dictionary = e.ai.raid
	_up(world, e)   # 0.58: the road is walked awake
	if raid.has("sea") and String(raid.stage) == "going" and Lazy.l(SEA).hour_away(world, defs, e, raid):
		return true   # 0.77 sea: an hour of the voyage, abstract
	var spot := Vector2i(raid.spot[0], raid.spot[1])
	if raid.stage == "going" and world.time - int(raid.since) > int(GIVE_UP_HOURS * Clock.HOUR):
		_turn_back(world, e, raid)
		spot = Vector2i(raid.spot[0], raid.spot[1])
	e.t2["activity"] = "travel"
	var party: Array = party_of(world, e) if raid.stage == "going" else [e]
	if party[0] != e:
		if e.pos != spot:
			return true   # 0.79: a fellow of a band's raid: the party's clock walks them (below)
	else:
		var tiles := Movement.tiles_an_hour(defs, e)   # 0.38 playtest: fewer pushing a loaded handcart
		for o in party:
			tiles = mini(tiles, Movement.tiles_an_hour(defs, o))   # 0.79: at the slowest one's pace
		e.pos = _toward(world, e.pos, spot, tiles, defs)   # 0.79: stopped at the bubble's edge (Tiers.toward)
		if party.size() > 1:
			_with_clock(world, defs, party, e.pos)
		if e.pos != spot:
			return true
	if raid.stage == "going":
		var store: Variant = _store_by_id(world, int(raid.store))
		if store != null and _away_at_store(world, defs, e, raid):
			var taken := _take(world, defs, store, e)
			var Bands = Lazy.l(BANDS)
			if Bands.member(world, defs, e):   # 0.77: a band's raider: arms and coin once nobody is left to stop them
				if (bool(raid.get("bold", false)) and String(raid.get("clash", "")) == "won") or Bands.unwatched(world, defs, String(raid.place)):
					var arms: Dictionary = Bands.take_arms(world, defs, store, e)
					for k in arms:
						taken[k] = int(taken.get(k, 0)) + int(arms[k])
			elif bool(raid.get("bold", false)):   # 0.50: a band's raider carries off goods as well as a day's food
				var more: Dictionary = Lazy.l("res://sim/systems/trouble.gd").plunder(world, defs, String(raid.place),
						float(defs.config.trouble.clash.take_per_raider), e.inventory, e)
				for k in more:
					taken[k] = int(taken.get(k, 0)) + int(more[k])
			if not taken.is_empty():
				_robbed(world, defs, e, String(raid.place), taken)
		if e.alive:
			_turn_back(world, e, raid)
	else:
		_finish(world, e)
	return true


## 0.79 (the designer: Zug's band, four of them, "just kind of appeared one by one in the homestead
## and got insta-popped each time"): a band's raid travels together. Away from the player, the
## raiders of one band out for one place's store, on foot, going, are a party: the lowest id among
## them is its clock, and on that one's hour the whole party steps together, at the pace of the
## slowest, to the clock's tile and the ones beside it (`_with_clock`). The others' own hours spend
## the hour on the road and nothing more, unless the party is already at the store. So they reach
## the bubble's edge in the same minute, are promoted together and come in at full detail, and
## Team and Formations decide the fight as for any party. Worked out afresh each hour from who is
## out (nothing saved): one turned back, fallen or come into the bubble leaves it. Raiders landed
## from a longship (`landed`) make their own party; aboard, the voyage keeps them (Sea.hour_away).
## A thief of a village goes alone, as before. In id order; [e] when alone.
static func party_of(world, e) -> Array:
	var raid: Dictionary = e.ai.raid
	var home := Places.home_id(world, e)
	if home == "" or not (Places.is_group_home(home) or raid.has("war")) or raid.has("sea"):
		return [e]   # (0.84 folk: a village's war party travels together as a band's does)
	var out := []
	for o in Places.members(world, home):
		if o == e:
			out.append(o)
			continue
		if not o.alive or o.tier != 2 or o.pos == null or not o.ai.has("raid"):
			continue
		var r: Dictionary = o.ai.raid
		if String(r.get("stage", "")) == "going" and int(r.get("store", -1)) == int(raid.store) and String(r.get("place", "")) == String(raid.place) and r.has("war") == raid.has("war") \
				and not r.has("sea") and r.has("landed") == raid.has("landed"):
			out.append(o)
	return out if out.has(e) else [e]


## 0.79: the party's fellows set down with its clock: on its tile and the free ones round it (on
## the same side of the bubble's edge, so they come in together), the road their activity.
static func _with_clock(world, defs, party: Array, at: Vector2i) -> void:
	var Tiers = Lazy.l(TIERS)
	var inside: bool = Tiers.in_bubble(world, defs, at)
	var spots := [at]
	for r in [1, 2]:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = at + Vector2i(dx, dy)
				if world.map.walkable(p) and world.structure_at(p) == null and Tiers.in_bubble(world, defs, p) == inside:
					spots.append(p)
	for i in range(1, party.size()):
		party[i].pos = spots[i % spots.size()]
		party[i].t2["activity"] = "travel"


## 0.79: someone on a raid promoted into the bubble (Tiers.promote). Raiders going for the player's
## home, or for the place the player stands in, are told of once a raid, as the first of them comes
## in: `raiders_near` {place, by (the band or village they're from), n, x/y where they came in,
## cx/cy where the player stood}, toasted (view: DANGER, "Raiders from Zug's band, coming from the
## east."). Each of the raid then carries `warned`, so neither the rest of the party nor a fellow
## promoted later says it again.
static func came_in(world, defs, e) -> void:
	if not e.ai.has("raid") or e.pos == null:
		return
	var raid: Dictionary = e.ai.raid
	if String(raid.get("stage", "")) != "going" or raid.has("warned"):
		return
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null or e.id == world.pc:
		return
	var place := String(raid.get("place", ""))
	if place == "" or not world.place_ids.has(place):
		return
	if place != Places.home_id(world, pc) and not Places.area(world, place).grow(CHASE_GROW).has_point(pc.pos):
		return
	var home := Places.home_id(world, e)
	var ids := []
	for o in world.living_people():
		if o.ai.has("raid") and String(o.ai.raid.get("stage", "")) == "going" and int(o.ai.raid.get("store", -1)) == int(raid.store) \
				and String(o.ai.raid.get("place", "")) == place and Places.home_id(world, o) == home:
			o.ai.raid["warned"] = 1
			ids.append(o.id)
	world.record("raiders_near", ids, {"place": place, "by": Places.label(world, home), "n": ids.size(), "x": e.pos.x, "y": e.pos.y,
			"cx": pc.pos.x, "cy": pc.pos.y})


## 0.50: a raider reaches the store with nobody of the player's there to see it (the settlement
## tier). A thief is turned back if the place keeps a watch (`watch.catch`); a bold raider's
## band meets the household by the numbers (Trouble.clash), all of the band out on this raid at
## once, the first to arrive. True if this raider may take what they came for.
static func _away_at_store(world, defs, e, raid: Dictionary) -> bool:
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var place := String(raid.place)
	if raid.has("clash"):
		return String(raid.clash) == "won"
	if not bool(raid.get("bold", false)):
		if Trouble.keeps_watch(world, place) and world.rng.randf() < float(defs.config.trouble.watch.catch):
			var fs: Array = Trouble.defenders(world, defs, place)
			world.record("raid_foiled", [e.id] + ([fs[0][1].id] if not fs.is_empty() else []), {"place": place})
			if not fs.is_empty():
				Lazy.l("res://sim/systems/grudges.gd").on_caught(world, defs, e, fs[0][1], place)
			return false
		return true
	var party := []
	for o in world.living_people():
		if o.ai.has("raid") and int(o.ai.raid.get("store", -1)) == int(raid.store) and String(o.ai.raid.get("stage", "")) == "going" \
				and bool(o.ai.raid.get("bold", false)) and not o.ai.raid.has("clash") and o.tier != 1:
			party.append(o)
	var Threat = Lazy.l("res://sim/systems/threat.gd")
	var rows := party.map(func(o): return {"worth": maxf(0.5, Threat.fighter(world, defs, o)), "e": o})
	var g = Lazy.l("res://sim/systems/groups.gd").group_of(world, e)
	var warned: bool = Trouble.keeps_watch(world, place)
	var res: Dictionary = Trouble.clash(world, defs, place, rows, {"warned": warned, "by": String(g.name) if g != null else e.name,
			"day": Clock.daylight(world.time, defs.config.calendar) > 0.0})   # 0.67: a band striking by day meets everyone awake
	for r in rows:
		r.e.ai.raid["clash"] = "lost" if bool(res.held) else "won"
		if r.has("dead"):
			Needs.die(world, defs, r.e, "wounds", String(r.get("by", "")))
		elif bool(res.held) and r.e != e:
			_turn_back(world, r.e, r.e.ai.raid)   # 0.58: beaten back, the whole party goes home at once, not each when it reaches the store
	if bool(res.held) and g != null and not g.ai.has("story") and bool(Lazy.l("res://sim/systems/groups.gd").kind_of(defs, g).get("camp", false)):
		Lazy.l(BANDS).on_beaten(world, defs, g, place)   # 0.77: beaten back (and they burn)
	return e.alive and not bool(res.held)


static func _store_by_id(world, id: int) -> Variant:
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


## `tiles` steps along the path from `from` to `to`; `to` when it's that close or there's
## no path. 0.62.1: the way planned no further than `Roads.REACH` ahead (systems/roads.gd): an
## hour away from a far gate was a search of the whole map, every hour of the road.
## 0.79: with `defs`, a step from outside the player's bubble stops at its edge (Tiers.toward:
## promoted there, the rest walked in full); without, the plain road (a check's own question).
static func _toward(world, from: Vector2i, to: Vector2i, tiles: int, defs = null) -> Vector2i:
	if defs == null:
		return Lazy.l("res://sim/systems/roads.gd").toward(world.map, from, to, tiles)
	return Lazy.l(TIERS).toward(world, defs, from, to, tiles)


# --- the day step ------------------------------------------------------------------------

## A settlement's day when skipping: its hungry members raid a store that has food, at once.
static func day(world, defs, place: Dictionary, members_today: Array) -> void:
	var pc = world.pc_entity()
	if place.id == Places.home_id(world, pc):
		return
	var after: int = defs.config.raids.after_hungry_days
	for m in members_today:
		if not m.alive or m.id == world.pc or int(m.t2.get("hungry_days", 0)) < after:
			continue
		if _night_draw(world, m) >= dare(world, defs, m, float(int(m.t2.get("hungry_days", 0))), 1.0):
			continue   # 0.84 (folk): a raid as a last resort, as live
		var t := target_for(world, defs, m)
		if t.is_empty():
			return
		var Trouble = Lazy.l("res://sim/systems/trouble.gd")
		if Trouble.keeps_watch(world, String(t.place)) and world.rng.randf() < float(defs.config.trouble.watch.catch):
			world.record("raid_foiled", [m.id], {"place": t.place})   # 0.50: a watch kept turns a thief back
			continue
		var taken := _take(world, defs, t.store, m)
		if taken.is_empty():
			return
		_robbed(world, defs, m, String(t.place), taken)


# --- 0.83.2: a raid seen off, and the village's thanks -------------------------------------------
#
# The designer (day 421: three raiders from three villages set out on Lindenthorpe's store; the
# player and Brida killed all three by the village): "those fights should have improved reputation
# but didn't". Repute's word went round (band_breaker), but nobody there thought any better of them,
# and no `raid_foiled` was told. Now a raider on the way to a store (`ai.raid` stage "going") who is
# killed, subdued, or breaks and flees in a fight (Combat._kill, _subdue, morale) within FOIL_REACH
# of the village (its area grown, or the raid's spot) by someone not of the raid (not on a raid on
# the same store, not of the raider's band) is a raid foiled: `raid_foiled` [raider, by] {place,
# how, g: 1} once per raider (Repute's band_breaker for who:1 and thief for who:0, as before; Nature
# and Culture count it as before), and everyone of the village thinks better of the one who did it
# (`thank`). Everyone's rule: an NPC who sees raiders off is thanked as the player is (parity).

const FOIL_REACH := 20        # tiles about the village's area (or the raid's spot) a raid is seen off within
const THANKS_FIRST := 8.0     # regard, from each of the village, for the first raider seen off...
const THANKS_MORE := 4.0      # ...and each more of the same night's raiders
const THANKS_SAW := 3.0       # more from those who saw it (within SAW_WITHIN of the raider)
const THANKS_CAP := 15.0      # at most this, from each, for one raid (a party in THANKS_HOURS)
const THANKS_HOURS := 12
const SAW_WITHIN := 12


## Combat: `raider` stopped by `by` ("killed", "subdued", "fled"). Records and thanks when it was a raid
## on a village seen off near it; nothing otherwise (a plain fight, a raider far off, one of their own).
static func stopped(world, defs, raider, by, how: String) -> void:
	if raider == null or by == null or raider.kind != "person" or by.kind != "person" or raider == by or not raider.ai.has("raid"):
		return
	var raid: Dictionary = raider.ai.raid
	if String(raid.get("stage", "")) != "going" or raid.has("foiled"):
		return
	var place := String(raid.get("place", ""))
	if place == "" or raider.pos == null:
		return
	if by.ai.has("raid") and int(by.ai.raid.get("store", -1)) == int(raid.get("store", -2)):
		return   # (one of the raid)
	var G = Lazy.l("res://sim/systems/groups.gd")
	var g = G.group_of(world, raider)
	if g != null and G.group_of(world, by) == g:
		return   # (one of the raider's band)
	var near: bool = Places.area(world, place).grow(FOIL_REACH).has_point(raider.pos)
	var sp = raid.get("spot")
	if not near and sp is Array and sp.size() >= 2:
		near = Combat.dist(raider.pos, Vector2i(int(sp[0]), int(sp[1]))) <= FOIL_REACH
	if not near:
		return
	raid["foiled"] = 1
	world.record("raid_foiled", [raider.id, by.id], {"place": place, "how": how, "g": 1}, by.id == world.pc)
	thank(world, defs, place, by, raider.pos)


## Everyone of `place` thinks better of `by` for a raider seen off at `at`: THANKS_FIRST, then THANKS_MORE
## for each more of the raid, THANKS_SAW more for those who saw it, at most THANKS_CAP from each a raid.
## The raid's reckoning is kept on `by` (`ai.thanked` {place: [since, given]}: whole numbers and words).
static func thank(world, defs, place: String, by, at: Vector2i) -> void:
	var th: Dictionary = by.ai.get("thanked", {})
	var was = th.get(place)
	var given := 0.0
	if was is Array and was.size() >= 2 and world.time - int(was[0]) < THANKS_HOURS * Clock.HOUR:
		given = float(was[1])
	else:
		was = [world.time, 0]
	var step: float = THANKS_FIRST if given <= 0.0 else THANKS_MORE
	step = minf(step, THANKS_CAP - given)
	if step <= 0.0:
		return
	for m in Places.members(world, place):
		if m == by or not m.alive:
			continue
		var saw: bool = m.pos != null and Combat.dist(m.pos, at) <= SAW_WITHIN
		Social.shift(world, m.id, by.id, step + (THANKS_SAW if saw and given <= 0.0 else 0.0))   # (a watcher's 3 once a raid: at most CAP + SAW)
	was[1] = int(round(given + step))
	th[place] = was
	by.ai["thanked"] = th
