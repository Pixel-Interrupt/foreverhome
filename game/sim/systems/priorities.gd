extends RefCounted
## Household priorities (0.37; the player, watching three housemates feed one campfire all day:
## "Needs > Intent is working well, we just need longer-term priorities... leave meaningless
## chores until those are addressed. NPCs need to be contributing to long-term food storage,
## water storage, building, seeding, harvesting, drying").
##
## For a home (the people of one place), what the months ahead call for, each as a want the
## AI weighs against its needs and chores (AI.choose):
##  - food: the store against a winter's eating, more of it asked for as the year turns
##    (`winter_share`, by the day), from a standing few days (`climb`); food that won't keep counts for little;
##  - fuel: the same few days for the hearths, and the winter's burning as the year turns;
##  - water: a couple of days' drinking in the store;
##  - fields: seed in the store that no field at home could take, in a sowing season or in
##    the last FIELD_LEAD_DAYS before one (0.43: not all winter): dig another field (people x
##    FIELDS_A_HEAD at most);
##  - beds: no bed free for a couple who could have a child, or every bed taken: raise a
##    house (a stone house when someone at home knows how and has the skill, else a hut);
##  - plan: a building planned at home still short of its materials: fetch or gather them;
##  - keep: food in a store starting to go off (it would rot before the spell wore off, at the
##    days' warmth), more of it than the household will eat first and more than Keep's own
##    food price (0.43: never for fresh or dried food), nothing keeping it, and someone at home
##    who knows Keep and can bear its price;
##  - arms: in a season wolves are about, someone at home with no weapon makes a spear;
##  - lore (Fellowship): what only one of them knows, taught on while they can;
##  - sward (0.68, systems/sward.gd): hay ground short for the herd's winter: fescue sown in the pens;
##  - game (0.86, systems/hunt_chore.gd): a wild beast loose on the home's ground, to hunt.
## Worked out once a game hour for a home (`cached`): the same world gives the same answer.

const Clock := preload("res://sim/core/clock.gd")
const Features := preload("res://sim/core/features.gd")   # 0.79 (costs079): tools only, empty in play
const Prof := preload("res://sim/core/prof.gd")   # (tools only: a bool test when off)
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Layout := preload("res://sim/systems/layout.gd")   # 0.85: where a village builds

const LASTING_HOURS := 24.0 * 30.0   # food that keeps a month counts in full; what spoils sooner, a quarter
const STANDING_DAYS := 6.0           # 1.6: of food and of fires in store, whatever the season (Rounds.SHORT_DAYS: with less, a home is short)
const FUEL_DAYS := 2.0               # of fires, over and above the winter's own
const WATER_DAYS := 2.0
const WATER_LOW_HUT := 4             # 0.63: a dwelling's store at home with less water than this is topped up...
const WATER_LOW_U := 0.2             # ...as a mild want
const FIELDS_A_HEAD := 2
const FIELD := "field"
const KEEP := "keep"
const KEEP_WATER_ABOVE := 70.0       # a caster pays Keep's price only with water and food (0.40) above this
const KEEP_SAVES_OVER := 1.0         # 0.43: Keep is cast only to save more food than this many times its food price
const KEEP_WARMTH_SAMPLES := 6       # the days' warmth ahead, read every four hours (spoilage follows it)
const FIELD_LEAD_DAYS := 3           # 0.43: fields are dug this many days before their sowing season, not sooner


## Whether a caster can spare Keep's price now: water and (0.40) food both above KEEP_WATER_ABOVE.
static func can_keep(e) -> bool:
	return float(e.needs.get("water", 0.0)) > KEEP_WATER_ABOVE and float(e.needs.get("food", 0.0)) > KEEP_WATER_ABOVE

## 1.6 (food_target_smooth): the share of a winter's food and fuel wanted in store at `t`: from
## nothing as winter ends, up by the same step every day of spring, summer, and autumn, to all of it as
## winter begins; through winter, what is left of it. (It was a flat share a season, 0.25, 0.6, and 1:
## a dozen days' food more wanted overnight as autumn came, and the whole village sent for it.)
static func winter_share(t: int, cal: Dictionary) -> float:
	var days: int = int(cal.season_days)
	var seasons: int = cal.seasons.size()
	var year: int = days * seasons
	var since: int = posmod(Clock.day(t) - (cal.seasons.find("winter") + 1) * days, year)   # days since winter ended
	var climb: int = year - days
	if since < climb:
		return float(since + 1) / float(climb)
	return maxf(0.0, float(year - 1 - since) / float(days))


## What a home wants in store now of what it wants by winter (`winter`): a `standing` stock whatever the season, and
## evenly up from that with `share` (`winter_share`, more with word of hard times); through winter, evenly down to it
## again, for spring's first lean weeks. Food and fires both (in the same measure: nutrition, or logs).
## (Climbing from nothing, spring asked for a few meals and two days' fires, and a home with that much counted itself
## comfortable: lights went up in its first days, near three times as many as in 1.5, and each burned a log a night.)
static func climb(share: float, winter: float, standing: float) -> float:
	return standing + maxf(0.0, winter - standing) * share


static var _cache := {}


## The home's wants: {"food": {have, want, u}, "fuel": ..., "water": ..., "fields": {u, seed},
## "beds": {u, type}, "nest": {u, type}, "plan": {u, plan, item}, "keep": {u}, "arms": {u},
## "tools": {u, tool, kind} (0.54.2)} (only those wanted).
## `u` is 0..1, how far short (and how soon it matters).
static func of(world, defs, e) -> Dictionary:
	var home_id := Places.home_id(world, e)
	if home_id == "" or Places.is_group_home(home_id) or Features.off.has("household wants"):
		return {}
	var hour: int = world.time / Clock.HOUR
	var key := "%d|%s|%d" % [world.get_instance_id(), home_id, hour]
	if _cache.has(key):
		return _cache[key]
	if _cache.size() > 64:
		# 0.38: never drop this hour's entries (a world's hour must see one answer per home:
		# clearing mid-hour made a reloaded world plan differently from the one it was saved
		# from, by whatever else had filled the cache before). Past hours go; a cache that is
		# all this hour (many worlds at once, in tests) is let grow, up to a hard cap.
		# 0.91.1: and only this world's past hours (or anything two days behind): another world's
		# entries for an hour it is still in stay (a world loaded beside the one it was saved from,
		# run after it, lost its hour's wants to the first world's next hour and planned differently)
		var me := "%d|" % world.get_instance_id()
		for k in _cache.keys():
			var kh := int(String(k).get_slice("|", 2))
			if kh < hour - 48 or (kh < hour and String(k).begins_with(me)):
				_cache.erase(k)
		if _cache.size() > 4096:
			_cache.clear()
	var out: Dictionary
	if key == _held_key:   # 0.72.1: worked out a part at a time just before, nothing changed since (`hold`)
		out = _held
		drop()
		if check_held:
			held_used += 1
			if _work_out(world, defs, home_id) != out:
				held_differed += 1
				push_error("Priorities: the held wants of %s differ from those worked out now" % home_id)
	else:
		out = _work_out(world, defs, home_id)
	_cache[key] = out
	return out


## 1.3 (report_reasons; the debug day log): the home's wants as already worked out this hour (else
## the hour before), or null when neither is: a read of the cache only, never working them out (so
## the log can't change what the cache holds, or when).
static func peek(world, home_id: String):
	var hour: int = world.time / Clock.HOUR
	for h in [hour, hour - 1]:
		var key := "%d|%s|%d" % [world.get_instance_id(), home_id, h]
		if _cache.has(key):
			return _cache[key]
	return null


## 0.72.1 (speed): a household's wants, worked out ahead of the call that wants them, at the same
## moment as far as anything they read goes (Sim.step_some: in a turn, between its frames, with
## nothing done in between). `begin` gives the work (null when this hour's are already worked
## out, or there is no household); `work_step` takes it a part at a time; `hold` keeps the answer
## for `of`'s next call for that home this hour, the first of the turn's that calls it; `drop`,
## at the end of the part, lets go of it if no call came (it is then as if never worked out).
static var _held_key := ""
static var _held: Dictionary = {}
static var check_held := false   # (tools: `of` also works the held answer out again, and says if it differs)
static var held_used := 0
static var held_differed := 0


static func begin(world, defs, e) -> Work:
	var home_id := Places.home_id(world, e)
	if home_id == "" or Places.is_group_home(home_id) or Features.off.has("household wants"):
		return null
	var key := "%d|%s|%d" % [world.get_instance_id(), home_id, world.time / Clock.HOUR]
	if _cache.has(key):
		return null
	var w := Work.new()
	w.home_id = home_id
	w.key = key
	return w


static func hold(w: Work) -> void:
	_held_key = w.key
	_held = w.out


static func drop() -> void:
	_held_key = ""
	_held = {}


## 0.99: a save lets go of `world`'s wants for the hour (Codec.to_dict, the sliced snapshot). A world
## loaded from the save works its hour's wants out afresh, from the world as saved; the one saved
## from now does the same, so the two go on alike (it used to hold the wants worked out earlier in
## the hour, before the stores changed: a reloaded world chose other work for the rest of it).
static func forget(world) -> void:
	drop()
	Lazy.l("res://sim/systems/surplus.gd").forget(world)   # 1.0: the surplus's hour too (systems/surplus.gd)
	Lazy.l("res://sim/systems/hands.gd").forget(world)   # 1.6: and who gathers, and what they want for themselves
	Lazy.l("res://sim/systems/longing.gd").forget(world)
	var me := "%d|" % world.get_instance_id()
	for k in _cache.keys():
		if String(k).begins_with(me):
			_cache.erase(k)


static func members(world, home_id: String) -> Array:
	var out := []
	for o in Places.members(world, home_id):   # 0.49: the living of the home, in id order (Places.members)
		if o.kind == "person" and o.alive and not o.ai.has("undead") and not o.ai.has("trader"):
			out.append(o)
	return out


## The share of a winter's food wanted by now, more of it with hard times heard of; and whether there is
## word of a threat near home: [share, warned].
static func _asked(world, people: Array, cal: Dictionary) -> Array:
	var share: float = winter_share(world.time, cal)
	var News = Lazy.l("res://sim/systems/news.gd")
	var dread := 1.0
	var warned := false
	for o in people:
		if not o.ai.get("news", []).is_empty():
			dread = maxf(dread, News.dread(world, o))
			warned = warned or News.threat_near(world, o)
	if dread > 1.0:
		share = minf(1.0, share * News.DREAD_SHARE)   # hard times heard of: put more by
	return [share, warned]


## The food `n` people of `home_id` want in store by winter, in nutrition.
static func winter_food(world, defs, home_id: String, n: float) -> float:
	var put_by: float = 1.0 + maxf(0.0, Lazy.l("res://sim/systems/bent.gd").effect(world, defs, home_id, "store"))   # 0.54: farmers lay by more, traders a surplus to trade
	return n * _per_day(defs, "nutrition") * float(defs.config.calendar.season_days) * Lazy.l("res://sim/systems/years.gd").store_mult(world, defs) * put_by   # 0.50: more put by when a lean season is foretold


## The food they want in store now, with `share` of the climb to winter behind them (`climb`).
static func _food_want(world, defs, home_id: String, n: float, share: float) -> float:
	return climb(share, winter_food(world, defs, home_id, n), n * _per_day(defs, "nutrition") * STANDING_DAYS)


## The days of fires a home wants wood in store for now, with `share` of the climb behind it.
static func fire_days(share: float, cal: Dictionary) -> float:
	return climb(share, FUEL_DAYS + float(cal.season_days), STANDING_DAYS)


## 1.6 (systems/longing.gd): the same two figures of the food want, {have, want}, whether or not any is
## wanted (`of` says only what is short).
static func larder(world, defs, home_id: String) -> Dictionary:
	var people := members(world, home_id)
	var home: Rect2i = Places.area(world, home_id)
	return {"have": lasting_food(defs, Places.stock(world, defs, home), Places.stores(world, defs, home)),
			"want": _food_want(world, defs, home_id, float(people.size()), _asked(world, people, defs.config.calendar)[0])}


## 1.7 (village_stutter): the light a home wants put up, "" for none, without the rest of its wants: whether there
## is anything in the dark first, then only what comes before it (VillageLights.PRESSING, and water).
static func light_wanted(world, defs, home_id: String) -> String:
	var known = _cache.get("%d|%s|%d" % [world.get_instance_id(), home_id, world.time / Clock.HOUR])
	if known != null:
		return String(known.get("lights", {}).get("type", ""))
	if home_id == "" or Places.is_group_home(home_id) or Features.off.has("household wants"):
		return ""
	var people := members(world, home_id)
	if people.is_empty():
		return ""
	var home: Rect2i = Places.area(world, home_id)
	var L = Lazy.l("res://sim/systems/village_lights.gd")
	var got: Dictionary = L.want(world, defs, home_id, home, people, Places.stock(world, defs, home), {})
	if String(got.get("type", "")) == "":
		return ""
	var w := Work.new()
	w.home_id = home_id
	for p in LIGHT_PARTS:
		if p == 4 and Lazy.l("res://sim/systems/supply.gd").plan_to_work(world, defs, home, w.stacks) != null:
			break   # (beds aren't asked for while something is planned)
		w.part = p
		if work_step(world, defs, w):
			break
	return String(L.want(world, defs, home_id, home, people, w.stacks, w.out).get("type", ""))


const LIGHT_PARTS := [0, 2, 4]   # of `work_step`: food, fuel and water, beds


static func _work_out(world, defs, home_id: String) -> Dictionary:
	var w := Work.new()
	w.home_id = home_id
	while not work_step(world, defs, w):
		pass
	return w.out


## 0.72.1 (speed): a household's wants worked out a part at a time (`work_step`), so the 20-25 ms
## of a household's first think in an hour can be taken over several frames (Sim.step_some, at a
## turn's own moment: `begin`, `hold`). Its parts, run back to back, are `_work_out`.
class Work extends RefCounted:
	var home_id := ""
	var key := ""            # the cache's key (`begin`)
	var part := 0            # the next part (work_step)
	var out := {}
	var people: Array = []
	var home := Rect2i()
	var store = null
	var cal: Dictionary = {}
	var season := ""
	var days := 0.0
	var share := 0.0
	var warned := false
	var n := 0.0
	var stacks: Array = []
	var per_day := 0.0
	var Bent = null


const LAST_PART := 13


## The next part of the wants of `w`'s home: true once they are all worked out (`w.out`).
static func work_step(world, defs, w: Work) -> bool:
	var p := w.part
	w.part = p + 1
	var out: Dictionary = w.out
	var people: Array = w.people
	var home_id: String = w.home_id
	var home: Rect2i = w.home
	var _pp := Prof.t()
	match p:
		0:
			people = members(world, home_id)
			w.people = people
			if people.is_empty():
				return true
			home = Places.area(world, home_id)
			w.home = home
			w.store = Places.store(world, defs, people[0], home)
			var cal: Dictionary = defs.config.calendar
			w.cal = cal
			var season := Clock.season(world.time, cal)
			w.season = season
			var days := float(cal.season_days)
			w.days = days
			var asked := _asked(world, people, cal)
			var share: float = asked[0]
			var warned: bool = asked[1]   # 0.38: word of a band, wolves or a raid near home
			w.share = share
			w.warned = warned
			_pp = Prof.lap("pri news", _pp)
			var n := float(people.size())
			w.n = n
			var stacks: Array = Places.stock(world, defs, home)   # every store at home
			w.stacks = stacks
			# Food: a winter's eating, by the season's share; perishables count for a quarter.
			var per_day := _per_day(defs, "nutrition")
			w.per_day = per_day
			var Bent = Lazy.l("res://sim/systems/bent.gd")
			w.Bent = Bent
			var food_want := _food_want(world, defs, home_id, n, share)
			var food_have := lasting_food(defs, stacks, Places.stores(world, defs, home))
			if food_want > 0.0 and food_have < food_want:
				out["food"] = {"have": food_have, "want": food_want, "u": clampf(1.0 - food_have / food_want, 0.0, 1.0) * maxf(0.4, share)}
			_pp = Prof.lap("pri food", _pp)
		1:
			var glut := _glut(world, defs, home, people.size(), w.stacks)
			if not glut.is_empty():
				out["glut"] = glut   # 0.46: food that won't keep, as much in store as the household can eat or lay by
			_pp = Prof.lap("pri glut", _pp)
			var game: Dictionary = Lazy.l("res://sim/systems/hunt_chore.gd").want(world, defs, home)
			if not game.is_empty():
				out["game"] = game   # 0.86: game loose at home, to hunt before it eats the crops (systems/hunt_chore.gd)
			_pp = Prof.lap("pri game", _pp)
		2:
			var share: float = w.share
			# Fuel: a few days always, and the winter's share.
			var hearths := burn_per_day(world, defs, home)
			var burn := hearths + Places.lamps_burn_per_day(world, defs, home)   # 0.50.3: the standing torches kept lit too (0.72.1: a log a night each)
			if burn > 0.0:
				var fires := fire_days(share, defs.config.calendar)
				var fuel_want := burn * fires
				var fuel_have := float(fuel_in(defs, w.stacks)) + held_in_hearths(world, defs, home)   # 0.79: the hearths hold a few days' wood now
				if fuel_have < fuel_want:
					out["fuel"] = {"have": fuel_have, "want": fuel_want, "u": clampf(1.0 - fuel_have / fuel_want, 0.0, 1.0) * maxf(0.5, share),
						"hearths": hearths * fires}   # 0.72.1: what the hearths alone want (lamp_wood)
			_pp = Prof.lap("pri fuel", _pp)
			# Water: a couple of days in the store (a well at home, or the stream).
			var water_item := _water_item(defs)
			if water_item != "" and w.store != null:
				var n: float = w.n
				var hyd: float = float(defs.get_def("items", water_item).properties.hydration)
				var want_n: float = n * _per_day(defs, "hydration") * WATER_DAYS / maxf(1.0, hyd)
				var have_n := float(Inventory.count(w.stacks, water_item))
				if have_n < want_n:
					out["water"] = {"have": have_n, "want": want_n, "item": water_item, "u": clampf(1.0 - have_n / want_n, 0.0, 1.0)}
				elif Places.water_short(world, defs, home, water_item, WATER_LOW_HUT) != null:
					# 0.63 (finding 25: ~46 water in two huts, 3 in the one by the granary): enough at home,
					# but a dwelling's store has run low; what is drawn goes there (Places.water_into)
					out["water"] = {"have": have_n, "want": want_n, "item": water_item, "u": WATER_LOW_U}
			_pp = Prof.lap("pri water", _pp)
		3:
			# Plans first (what's begun gets finished), then new ones (one plan at a time).
			# 0.86 (systems/supply.gd): the first plan whose materials can all be had (a waiting one stands
			# aside: the day step's 0.46 rule), and of it only what can be had (a store at home, or the land
			# in reach): nobody sets out for stone there is none of
			var Supply = Lazy.l("res://sim/systems/supply.gd")
			var plan = Supply.plan_to_work(world, defs, home, w.stacks)
			if plan != null:
				var Building = Lazy.l("res://sim/systems/building.gd")
				var missing: Dictionary = Building.missing(defs, plan)
				var items: Array = missing.keys().filter(func(it): return Supply.can_have(world, defs, home, String(it), w.stacks))
				if not items.is_empty():
					items.sort()
					out["plan"] = {"plan": int(plan.id), "item": String(items[0]), "items": items, "u": 0.7}   # 0.45: each one short, for whoever can bring it
				w.part = 8   # (no new building while one is planned)
				_pp = Prof.lap("pri upgrades/plan", _pp)
			else:
				var f := _field_want(world, defs, home, people, w.stacks, home_id)
				if not f.is_empty():
					out["fields"] = f
				_pp = Prof.lap("pri fields", _pp)
		4:
			var b := _bed_want(world, defs, home, people, home_id)
			if not b.is_empty():
				out["beds"] = b
			_pp = Prof.lap("pri beds", _pp)
		5:
			var Bent = w.Bent
			var pw: Dictionary = Lazy.l("res://sim/systems/pens.gd").want(world, defs, home_id, home)
			if not pw.is_empty():
				out["pen"] = pw   # 0.57: a pen over its room built onto, or one for a second kind (systems/pens.gd)
			_pp = Prof.lap("pri pens", _pp)
			var nest: String = Lazy.l("res://sim/systems/livestock.gd").nest_wanted(world, defs, home_id, home)
			if nest != "":
				out["nest"] = {"u": 0.4, "type": nest}   # 0.38 playtest: hens and a pen, and nowhere to hatch their eggs
			_pp = Prof.lap("pri nest", _pp)
			# 0.50 (systems/strain.gd): the land known strained and no standing stones: raise them
			if not out.has("beds") and not out.has("nest"):
				var sw: Dictionary = Lazy.l("res://sim/systems/strain.gd").shrine_want(world, defs, home_id, people)
				if not sw.is_empty() and not Bent.against(world, defs, home_id, String(sw.get("type", ""))):   # (0.54: never in a village against magic)
					out["building"] = sw
			_pp = Prof.lap("pri shrine", _pp)
			if not out.has("beds") and not out.has("nest") and not out.has("building"):   # 0.81 (systems/gods.gd): a shrine for a god followed at home, or raised a level
				var gw: Dictionary = Lazy.l("res://sim/systems/gods.gd").shrine_want(world, defs, home_id, people)
				if not gw.is_empty():
					out["building"] = gw
			_pp = Prof.lap("pri gods", _pp)
			# 0.54 (systems/textiles.gd): yarn or thread spun and nothing to weave it on: a loom
			if not out.has("beds") and not out.has("nest") and not out.has("building"):
				var lw: Dictionary = Lazy.l("res://sim/systems/textiles.gd").loom_want(world, defs, home_id, people)
				if not lw.is_empty():
					out["building"] = lw
			_pp = Prof.lap("pri loom", _pp)
		6:
			var Bent = w.Bent
			# 0.40: a building whose plan one of them knows and the home needs (systems/buildings.gd):
			# a storehouse when the stores are full, a granary when the crops pile up, a cellar, ...
			if not out.has("beds") and not out.has("nest") and not out.has("building") and (people.any(func(o): return not o.ai.get("plans", []).is_empty()) or not Bent.strengths(world, defs, home_id).is_empty()):   # (0.54: or its ways call for something that needs no plan)
				var bw: Dictionary = Lazy.l("res://sim/systems/buildings.gd").want(world, defs, home_id, home, people, w.warned)
				if not bw.is_empty():
					out["building"] = bw
			_pp = Prof.lap("pri buildings", _pp)
		7:
			# 0.46: else one of its buildings raised to its better kind (a hut to a stone house), when
			# the home is fed and prosperous or the roof falls short of what they've come to expect
			# (systems/upgrades.gd): {u, type, by, on}
			if not out.has("beds") and not out.has("nest") and not out.has("building"):
				var uw: Dictionary = Lazy.l("res://sim/systems/upgrades.gd").want(world, defs, home_id, home, people)
				if not uw.is_empty():
					out["building"] = uw
			# 1.0 (systems/surplus.gd): past enough, the station an aim at home works at and the village lacks
			if not out.has("beds") and not out.has("nest") and not out.has("building"):
				var stw: Dictionary = Lazy.l("res://sim/systems/surplus.gd").station_want(world, defs, home_id, home, people)
				if stw.has("type"):
					out["building"] = stw
			if not out.has("beds") and not out.has("nest") and not out.has("building"):   # 1.6 (systems/doings.gd): a stone gate, a temple
				var dw: Dictionary = Lazy.l("res://sim/systems/doings.gd").raise_want(world, defs, home_id, home, people)
				if not dw.is_empty():
					out["building"] = dw
			_pp = Prof.lap("pri upgrades/plan", _pp)
		8:
			var Bent = w.Bent
			# 1.5 (systems/village_lights.gd): a comfortable home's stores, pens, and huts lit at night, whatever
			# else is planned (a torch is half an hour's work); `craft`, the lantern or lantern-staff it wants
			# made first (the household's home craft, while nothing it keeps up is short)
			var lit_w: Dictionary = Lazy.l("res://sim/systems/village_lights.gd").want(world, defs, home_id, home, people, w.stacks, out)
			if lit_w.has("craft"):
				out["home_craft"] = lit_w.craft
			elif not lit_w.is_empty():
				out["lights"] = lit_w
			_pp = Prof.lap("pri lights", _pp)
			# Keep: food starting to go off, worth more than the spell's food, and a caster at home.
			if w.store != null and people.any(func(o): return KEEP in o.spells and can_keep(o) and not Lazy.l("res://sim/systems/strain.gd").holds_back(world, defs, o)):   # (0.50: not on land they know is strained; 0.54: nor in a village against magic)
				var kt := keep_target(world, defs, home, people.size(), w.per_day, 1.0 + maxf(0.0, Bent.effect(world, defs, home_id, "keep")))
				if not kt.is_empty():
					out["keep"] = {"u": 0.6, "store": int(kt.store), "saves": float(kt.saves)}
			_pp = Prof.lap("pri keep", _pp)
			# 0.54 (systems/textiles.gd): clothes the chain makes, for one of them wearing less, or for the shelf
			var cw: Dictionary = Lazy.l("res://sim/systems/textiles.gd").want(world, defs, home_id, people)
			if not cw.is_empty():
				out["clothes"] = cw
			_pp = Prof.lap("pri clothes", _pp)
		9:
			# 0.54.2 (systems/tools.gd): a tool the household's work wants and it hasn't got (a pickaxe
			# for its smith, an axe for its forge, a hoe and a sickle for its fields), or an iron one for stone
			var tw: Dictionary = Lazy.l("res://sim/systems/tools.gd").want(world, defs, home_id, people)
			if not tw.is_empty():
				out["tools"] = tw
			_pp = Prof.lap("pri tools", _pp)
			# 0.61 (systems/home_crafts.gd): a craft the household keeps up from its stores (pelts into hides)
			var hw: Dictionary = Lazy.l("res://sim/systems/home_crafts.gd").want(world, defs, home, people, w.stacks, out)   # (0.96: `out`, the fuel's want so far)
			if not hw.is_empty():
				out["home_craft"] = hw
			_pp = Prof.lap("pri home_craft", _pp)
		10:
			# 0.68 (systems/hemp.gd, systems/calligraphy.gd): hemp to lay in the water or lift out; a plan for a scribe to write
			var hempw: Dictionary = Lazy.l("res://sim/systems/hemp.gd").want(world, defs, home, people, w.stacks)
			if not hempw.is_empty():
				out["hemp"] = hempw
			_pp = Prof.lap("pri hemp", _pp)
		11:
			var ww: Dictionary = Lazy.l("res://sim/systems/calligraphy.gd").want(world, defs, home, people, w.stacks)
			if not ww.is_empty():
				out["write"] = ww
			_pp = Prof.lap("pri write", _pp)
			# 1.3 (systems/dyes.gd, systems/cartography.gd): dye plants for the vat; maps for the watchtower
			var dyw: Dictionary = Lazy.l("res://sim/systems/dyes.gd").want(world, defs, home, people, w.stacks)
			if not dyw.is_empty():
				out["dyes"] = dyw
			var mw: Dictionary = Lazy.l("res://sim/systems/cartography.gd").want(world, defs, home, people, w.stacks)
			if not mw.is_empty():
				out["maps"] = mw
			_pp = Prof.lap("pri dyes maps", _pp)
		12:
			# 0.68 (systems/sward.gd): a herd that eats hay all winter, too little put by and too little hay
			# ground about home: fescue sown in the household's pens
			var sw: Dictionary = Lazy.l("res://sim/systems/sward.gd").want(world, defs, home_id, home, people, w.stacks)
			if not sw.is_empty():
				out["sward"] = sw
			_pp = Prof.lap("pri sward", _pp)
			# 0.65 (systems/carts.gd): a household with a lot to haul and no handcart: one made, or bought
			var kw: Dictionary = Lazy.l("res://sim/systems/carts.gd").want(world, defs, home_id, home, people, w.stacks, out)
			if not kw.is_empty():
				out["cart"] = kw
				if String(kw.get("kind", "")) == "make" and out.has("home_craft"):
					_leave_for_cart(world, defs, people, w.stacks, out)
			_pp = Prof.lap("pri cart", _pp)
			# 0.74 (systems/tailoring.gd): the better clothes for the household, winter's first, the
			# coldest first; never while food or fuel presses (it reads `out`'s food and fuel)
			var gw: Dictionary = Lazy.l("res://sim/systems/tailoring.gd").want(world, defs, home_id, people, w.stacks, out)
			if not gw.is_empty():
				out["garments"] = gw
			_pp = Prof.lap("pri garments", _pp)
		LAST_PART:
			var season: String = w.season
			var Bent = w.Bent
			# Arms: wolves about this season (or the next), someone unarmed; 0.54: all year in a village given to arms.
			if w.warned or _wolf_season(defs, season) or _wolf_season(defs, _next_season(w.cal, season)) or Bent.effect(world, defs, home_id, "arms") >= 0.5 \
					or Lazy.l("res://sim/systems/strike.gd").expected(world, home_id):   # 0.67: a band expected
				var Needs = Lazy.l("res://sim/systems/needs.gd")
				for o in people:
					if o.id != world.pc and (Lazy.l("res://sim/systems/stances.gd").needs_arms(defs, o, w.stacks if w.store != null else [], season) \
							or Lazy.l("res://sim/systems/remedies.gd").draught_want(world, defs, o, w.stacks if w.store != null else []) != ""):   # 0.89: or a healing draught to take with them   # (0.58: every store at home: the armoury's spears)   # 0.41: the unarmed, and the nimble without a sling (0.42: and the lesser wants, Arms.want)
						out["arms"] = {"u": 0.6}
						break
			_pp = Prof.lap("pri arms", _pp)
			return true
	return false


# --- what's in the store ---------------------------------------------------------------

## 0.40: with the stores given, food keeps as long as its store lets it (a granary's turnips
## and a cellar's roots count in full: what they're for).
## (`in_stores`: the stores `stacks` came from, every stack of them: then read store by store.)
static func lasting_food(defs, stacks: Array, in_stores := []) -> float:
	if in_stores.is_empty():
		return _lasting(defs, stacks, 1.0)
	var v := 0.0
	for s in in_stores:
		v += _lasting(defs, s.storage, clampf(float(defs.get_def("structures", s.type).get("storage", {}).get("spoilage_mult", 1.0)), 0.05, 1.0))
	return v


static func _lasting(defs, stacks: Array, mult: float) -> float:
	var v := 0.0
	for st in stacks:
		var d: Dictionary = defs.get_def("items", st.item)
		var nut := float(d.get("properties", {}).get("nutrition", 0.0))
		if nut <= 0.0:
			continue
		var keeps: float = float(d.get("spoilage", {}).get("fresh_for_hours", 1e9)) / (mult if mult < 1.0 else 1.0)
		v += nut * int(st.qty) * (1.0 if keeps >= LASTING_HOURS else 0.25)
	return v


## 0.43 (playtest: "Constantly spamming Keep is going to cause issues during winter now it has a
## food cost... only cast it if there's food starting to go off; if everything is fresh or dried
## then don't bother"): the store at home where Keep would save the most food, {"store" (its
## id), "saves" (nutrition)}, or {} when it isn't worth its price. Food starting to go off is
## what would rot before the spell wore off at the coming days' warmth (Spoilage's own rule:
## the temperature curve x the store's spoilage_mult), so nothing in a frozen winter, nothing
## fresh enough to outlast it, and never what keeps LASTING_HOURS or more (dried food, grain).
## It saves only what the household can eat (soonest to spoil first, as they do) in the hours
## it holds the store that would otherwise rot: worth it when that is more than KEEP_SAVES_OVER x
## the spell's food price.
static func keep_target(world, defs, home: Rect2i, people_n: int, per_day: float, readily := 1.0) -> Dictionary:   # 0.54: `readily`, a casting village casts for this much less saved
	if not defs.has("spells", KEEP):
		return {}
	var sd: Dictionary = defs.get_def("spells", KEEP)
	var hours := float(sd.get("effect", {}).get("hours", 0.0))
	var warmth := 0.0
	var Spoilage = Lazy.l("res://sim/systems/spoilage.gd")
	var Weather = Lazy.l("res://sim/systems/weather.gd")
	for i in KEEP_WARMTH_SAMPLES:
		warmth += Spoilage.temperature_mult(defs, Weather._air_temp(world, defs, world.time + i * 4 * Clock.HOUR))
	warmth /= float(KEEP_WARMTH_SAMPLES)
	if hours <= 0.0 or warmth <= 0.0:
		return {}
	var eat_an_hour := float(people_n) * per_day / 24.0
	var best := {}
	for s in Places.stores(world, defs, home):
		if int(s.get("keep_until", 0)) > world.time:
			continue
		var rate: float = warmth * float(defs.get_def("structures", s.type).get("storage", {}).get("spoilage_mult", 1.0))
		if rate <= 0.0:
			continue
		var risk := []   # [hours left, nutrition]
		for st in s.storage:
			var d: Dictionary = defs.get_def("items", st.item)
			var nut := float(d.get("properties", {}).get("nutrition", 0.0))
			var fresh := float(d.get("spoilage", {}).get("fresh_for_hours", 0.0))
			if nut <= 0.0 or fresh <= 0.0 or fresh >= LASTING_HOURS:
				continue
			var left: float = (fresh - float(st.get("spoil", 0.0))) / rate
			if left <= hours:
				risk.append([left, nut * int(st.qty)])
		if risk.is_empty():
			continue
		risk.sort_custom(func(a, b): return a[0] < b[0])
		# Keep only buys time: what it saves is what can be eaten in the hours it holds the
		# store that would otherwise have rotted first.
		var saves := _eaten_by(risk, eat_an_hour, hours) - _eaten_by(risk, eat_an_hour, 0.0)
		if saves > float(best.get("saves", 0.0)):
			best = {"store": int(s.id), "saves": saves}
	if best.is_empty() or float(best.saves) <= KEEP_SAVES_OVER * keep_food_price(defs) / maxf(1.0, readily):
		return {}
	return best


## How much of `risk` ([hours left, nutrition], soonest first) a household eating `an_hour`
## gets through before each turns, with `extra` hours more on every one.
static func _eaten_by(risk: Array, an_hour: float, extra: float) -> float:
	var eaten := 0.0
	for r in risk:
		eaten += minf(float(r[1]), maxf(0.0, an_hour * (float(r[0]) + extra) - eaten))
	return eaten


## Keep's price in food (need points: a portion's nutrition is what it gives the need).
static func keep_food_price(defs) -> float:
	var cc: Dictionary = defs.get_def("spells", KEEP).get("cast_cost", {})
	var food := ""
	for id in defs.ids("needs"):
		if String(defs.get_def("needs", id).get("satisfied_by", "")) == "nutrition":
			food = id
	var v := float(cc.get("drain", 0.0)) if String(cc.get("need", "")) == food else 0.0
	for x in cc.get("also", []):
		if String(x.get("need", "")) == food:
			v += float(x.get("drain", 0.0))
	return v


static func perishable_food(defs, stacks: Array) -> float:
	var v := 0.0
	for st in stacks:
		var d: Dictionary = defs.get_def("items", st.item)
		var keeps: float = float(d.get("spoilage", {}).get("fresh_for_hours", 1e9))
		if keeps < LASTING_HOURS:
			v += float(d.get("properties", {}).get("nutrition", 0.0)) * int(st.qty)
	return v


## 0.46 (the player, ten days after a century's skip: "a thousand fish rotted"): food that won't
## keep (fresh for under LASTING_HOURS) is worth gathering only while the household can eat it
## or lay it by first. A household eats what spoils soonest first, so a food's room is the
## eating of everyone at home over half the days it keeps from now (keep_days: the season's
## warmth, then the next's; FRESH_DAYS at least), FRESH_LAY_DAYS
## more of one a rack or a smokehouse at home can dry or smoke this season (a stack of fish is
## one stack, its age the average of its catches: held at more than about two days' eating it
## all turns at once, so the rest is better left in the water), less the food in
## the home's stores that spoils no later than it (fish don't wait on the turnips). Items of it
## there's room for (1 << 30 for food that keeps). The day step, the bubble and the hourly tier
## all ask it (AI.household_foods, Chronicle._fresh_rooms).
const FRESH_DAYS := 1.0
const FRESH_LAY_DAYS := 1.0

static func fresh_room(world, defs, home: Rect2i, people: int, item: String, stacks: Array, m1 := NAN, foods = null) -> int:
	var d: Dictionary = defs.get_def("items", item)
	var per: float = float(d.get("properties", {}).get("nutrition", 0.0))
	var keeps: float = float(d.get("spoilage", {}).get("fresh_for_hours", 1e9))
	if per <= 0.0 or keeps >= LASTING_HOURS:
		return 1 << 30
	var days := maxf(FRESH_DAYS, keep_days(world, defs, keeps, m1) / 2.0) + (FRESH_LAY_DAYS if home.size != Vector2i.ZERO and layable(world, defs, home, item) else 0.0)
	var eat := float(maxi(1, people)) * _per_day(defs, "nutrition")
	var room := eat * days - (_sooner_food(defs, stacks, keeps, item, eat) if foods == null else _sooner_of(foods, keeps, item, eat))
	return maxi(0, int(floor(room / per)))


## Days a food fresh for `hours` keeps from now: at today's warmth to the season's end, then at
## the next season's (Spoilage's curve). Roots dug in autumn keep through the winter's frost, so
## a household lays them in; fish caught in summer keep a day and a half.
static func keep_days(world, defs, hours: float, m1 := NAN) -> float:
	var Spoilage = Lazy.l("res://sim/systems/spoilage.gd")
	var cal: Dictionary = defs.config.calendar
	if is_nan(m1):
		m1 = Spoilage.day_mult(world, defs)   # (0.47: a caller asking for several foods passes it, worked out once)
	var left := float(int(cal.season_days) - Clock.day_of_season(world.time, cal) + 1)
	if m1 > 0.0 and 24.0 * m1 * left >= hours:
		return hours / (24.0 * m1)
	var span: Array = Lazy.l("res://sim/systems/climate.gd").temperature(world, defs).get(_next_season(cal, Clock.season(world.time, cal)), [10, 10])
	var m2: float = Spoilage.temperature_mult(defs, (float(span[0]) + float(span[1])) / 2.0)
	if m2 <= 0.0:
		return 1e6
	return left + (hours - 24.0 * m1 * left) / (24.0 * m2)


## Nutrition in `stacks` of `item` and of food that keeps no longer than `hours`; of each other
## food only what `eat` a day gets through before it spoils (what will rot first eats nothing).
static func _sooner_food(defs, stacks: Array, hours: float, item := "", eat := 1e9) -> float:
	var by := {}
	for st in stacks:
		var d: Dictionary = defs.get_def("items", st.item)
		if float(d.get("spoilage", {}).get("fresh_for_hours", 1e9)) <= hours:
			by[st.item] = float(by.get(st.item, 0.0)) + float(d.get("properties", {}).get("nutrition", 0.0)) * int(st.qty)
	var v := 0.0
	for it in by:
		var n: float = by[it]
		if it != item:
			n = minf(n, eat * float(defs.get_def("items", it).spoilage.fresh_for_hours) / 24.0)
		v += n
	return v


## 0.47 (speed): `stacks`' food as [item, fresh_for_hours, nutrition in all], in the order the
## items first appear, summed in the stacks' order: what _sooner_food gathers, gathered once for
## the several foods _glut asks about.
static func _food_rows(defs, stacks: Array) -> Array:
	var at := {}
	var rows := []
	for st in stacks:
		var d: Dictionary = defs.get_def("items", st.item)
		var row = at.get(st.item)
		if row == null:
			row = [st.item, float(d.get("spoilage", {}).get("fresh_for_hours", 1e9)), 0.0]
			at[st.item] = row
			rows.append(row)
		row[2] = float(row[2]) + float(d.get("properties", {}).get("nutrition", 0.0)) * int(st.qty)
	return rows


## _sooner_food from _food_rows (the same sum, in the same order).
static func _sooner_of(rows: Array, hours: float, item: String, eat: float) -> float:
	var v := 0.0
	for r in rows:
		if float(r[1]) > hours:
			continue
		var n: float = r[2]
		if r[0] != item:
			n = minf(n, eat * float(r[1]) / 24.0)
		v += n
	return v


## The perishable foods there's no room for at home now (fresh_room 0).
static var _perishables := []
static var _perishables_defs = null

static func _glut(world, defs, home: Rect2i, people: int, stacks: Array) -> Array:
	if _perishables_defs != defs:
		_perishables_defs = defs
		_perishables = []
		for id in defs.ids("items"):
			if perishable(defs, String(id)):
				_perishables.append(String(id))
	var out := []
	# 0.47 (speed: this was a third of a home's hour of priorities): today's warmth, read off the
	# weather's day curve, is the same for every food asked about here, so it is read once.
	var m1: float = Lazy.l("res://sim/systems/spoilage.gd").day_mult(world, defs) if not _perishables.is_empty() else NAN
	var foods := _food_rows(defs, stacks) if not _perishables.is_empty() else []
	for item in _perishables:
		if fresh_room(world, defs, home, people, item, stacks, m1, foods) <= 0:
			out.append(item)
	return out


## Whether an item is food that won't keep (fresh for under LASTING_HOURS).
static func perishable(defs, item: String) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	return float(d.get("properties", {}).get("nutrition", 0.0)) > 0.0 and float(d.get("spoilage", {}).get("fresh_for_hours", 1e9)) < LASTING_HOURS


## Whether a rack or a smokehouse at home could lay `item` by this season (Preserve's recipes).
static func layable(world, defs, home: Rect2i, item: String) -> bool:
	var Preserve = Lazy.l("res://sim/systems/preserve.gd")
	var season := Clock.season(world.time, defs.config.calendar)
	for r in Preserve.recipes(defs):
		if String(r.item) != item or String(r.station) == Preserve.COOK:
			continue   # (0.57: cooking at the hearth lays nothing by: cooked meat keeps two days)
		var when: Array = defs.get_def("processes", String(r.pid)).get("requires", {}).get("season", [])
		if (when.is_empty() or season in when) and (String(r.station) == Preserve.ANYWHERE or Preserve.station_at(world, defs, home, String(r.station)) != null):   # (0.72.1: butter wants no station)
			return true
	return false


## 0.50.3: whether the household's woodpile can spare wood for its lamps, so a torch never
## takes what a hearth will need. `e` is one of the household. 0.72.1: the stores hold what
## the hearths alone want (their days and the winter's share) and `logs` more (the torches'
## night); it was every want met, lamps counted, and in autumn that was never (the day-339
## save: 261 firewood against 285 wanted, 82 of it the hearths').
static func lamp_wood(world, defs, e, logs := 1) -> bool:
	var f = of(world, defs, e).get("fuel")
	return f == null or float(f.have) >= float(f.get("hearths", f.want)) + float(logs)


static func fuel_in(defs, stacks: Array) -> int:
	var c := 0
	for st in stacks:
		if float(defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0)) > 0.0:
			c += int(st.qty)
	return c


## 0.79 (cheaper warmth: a hearth takes a few days' wood at a time, AI.FIRE_TOP_UP): the firewood the
## home's fires in use hold beyond the half day they always keep (AI.FIRE_LOW_HOURS), counted with the
## stores' as the household's, so what is put on the fire is not chopped again: the woodpile and the
## hearths together come to what they did. In logs (firewood's fuel).
const HEARTH_KEEPS_HOURS := 12.0   # as AI.FIRE_LOW_HOURS

static func held_in_hearths(world, defs, home: Rect2i) -> float:
	var held := 0.0
	for s in Places.fires_in_use(world, defs, home):
		var per: float = float(defs.get_def("structures", s.type).burns.fuel_per_hour)
		held += maxf(0.0, float(s.get("fuel", 0.0)) - per * HEARTH_KEEPS_HOURS)
	return held / maxf(0.0001, float(defs.get_def("items", "firewood").get("properties", {}).get("fuel", 1.0))) if defs.has("items", "firewood") else held


## 1.3 (charcoal_unattended): what the home's hearths alone want in store now, as the fuel want's
## `hearths` reckons it (their days and the season's share of the winter), without word of hard times:
## for Charring.spare when the household isn't short (no fuel want to read it from).
static func hearths_want(world, defs, home: Rect2i) -> float:
	var cal: Dictionary = defs.config.calendar
	return burn_per_day(world, defs, home) * fire_days(winter_share(world.time, cal), cal)


## What the home's fires in use burn in a day (the hearths people sleep by; not a forge,
## nor a yard fire nobody needs: Places.fires_in_use). (0.50.3: the fuel want adds the lamps'.)
static func burn_per_day(world, defs, home: Rect2i) -> float:
	var burn := 0.0
	for s in Places.fires_in_use(world, defs, home):
		burn += float(defs.get_def("structures", s.type).burns.fuel_per_hour) * 24.0
	return burn


static func _per_day(defs, prop: String) -> float:
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if String(d.get("satisfied_by", "")) == prop and String(d.change.driver) == "constant":
			return 100.0 / float(d.change.empty_after_hours) * 24.0
	return 0.0


static func _water_item(defs) -> String:
	var best := ""
	var best_v := 0.0
	for id in defs.listed("items"):
		var p: Dictionary = defs.get_def("items", id).get("properties", {})
		if float(p.get("nutrition", 0.0)) <= 0.0 and float(p.get("hydration", 0.0)) > best_v:
			best = id
			best_v = float(p.hydration)
	return best


# --- building out ------------------------------------------------------------------------

## The building plan standing in the home area (the first), or null. 0.44: or laid for the
## home past its edge (a bridge), and only one that can be worked now (a bridge's sections
## from the bank outward: Bridges.workable).
static func home_plan(world, defs, home: Rect2i):
	var Building = Lazy.l("res://sim/systems/building.gd")
	var Bridges = Lazy.l("res://sim/systems/bridges.gd")
	for pl in world.plans:   # 0.47: a mend first (systems/wear.gd): what stands is kept up before anything new
		if pl.has("mend") and Building.of_home(world, pl, home):
			return pl
	for pl in world.plans:
		if Building.of_home(world, pl, home) and Bridges.workable(world, defs, pl) and not pl.has("proj") \
				and not defs.get_def("structures", String(pl.type)).has("grows"):   # 0.54: a planting is its planter's (systems/saplings.gd), not the household's one plan (1.0: nor the village's project, systems/projects.gd)
			return pl
	return null


## 0.46 (the player, after a century: "a thousand barley seed in the hut store... I have a sneaking
## suspicion they're about to build about 400 fields"): how many fields a household works, by
## its mouths and its hands, never by its seed: FIELDS_A_HEAD for each of them, no more than
## FIELDS_A_WORKER for each of WORK_FROM_YEARS or more (small children don't dig), and FIELDS_MOST at the very most.
## A household of three wants six, as before; sixteen want 24, not 32 and climbing.
const FIELDS_A_WORKER := 2
const FIELDS_MOST := 24
const WORK_FROM_YEARS := 14.0       # old enough to work a field (Wren starts at 17)
const YEAR_OF_FOOD := 1.0            # years of lasting food in store past which no field is dug

static func fields_wanted(world, defs, people: Array, home_id := "") -> int:
	var grown := WORK_FROM_YEARS
	var year_s := float(Clock.year_seconds(defs.config.calendar))
	var workers := 0
	for o in people:
		var age := float(world.time - int(o.born)) / year_s
		if age >= grown:
			workers += 1
	if home_id == "" and not people.is_empty():
		home_id = Places.home_id(world, people[0])
	var m: float = 1.0 + maxf(0.0, Lazy.l("res://sim/systems/bent.gd").effect(world, defs, home_id, "fields"))   # 0.54: farmers dig more a head
	return mini(FIELDS_MOST, mini(roundi(people.size() * FIELDS_A_HEAD * m), roundi(maxi(1, workers) * FIELDS_A_WORKER * m)))


## Seed the store holds beyond what the empty fields at home can take, when sowing is now or
## next: another field. {} if not.
static func _field_want(world, defs, home: Rect2i, people: Array, stacks: Array, home_id := "") -> Dictionary:
	if not defs.has("structures", FIELD):
		return {}
	var cal: Dictionary = defs.config.calendar
	var season := Clock.season(world.time, cal)
	# 0.43 (playtest: "Housemates all of a sudden started building fields in winter, when we can't
	# grow anything"): next season's sowing counted all through this one, so all winter. Now a
	# sowing season, or its last FIELD_LEAD_DAYS days before one: digging is 8 hours, and a field
	# dug in deep winter only stands empty (and the hours are wanted for firewood and food).
	var left := int(cal.season_days) - Clock.day_of_season(world.time, cal) + 1   # days of this season left, today too
	var soon := [season, _next_season(cal, season) if left <= FIELD_LEAD_DAYS else season]
	var fields := 0
	var empty := 0
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	for s in world.structures:
		if s.type == FIELD and Places.on_outskirts(world, home, Vector2i(s.pos[0], s.pos[1])):   # 0.45: as Farming.fields_in
			fields += 1
			if Farming.crop_of(s).is_empty():
				empty += 1
	if fields >= fields_wanted(world, defs, people, home_id):
		return {}
	# 0.46: a household with a year's lasting food in store digs no more (what it eats, not
	# what seed it holds, is what fields are for).
	if lasting_food(defs, stacks, Places.stores(world, defs, home)) >= float(people.size()) * _per_day(defs, "nutrition") * YEAR_OF_FOOD * float(cal.season_days) * float(cal.seasons.size()):
		return {}
	var spare_seed := 0
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if not d.has("plants"):
			continue
		var when: Array = d.get("requires", {}).get("season", [])
		if not when.is_empty() and not (soon[0] in when or soon[1] in when):
			continue
		var ash := float(defs.get_def("crops", String(d.plants)).get("hollow", 0.0))   # 0.86: an ash crop's seed wants a field only in grey ground
		if ash > 0.0 and (home_id == "" or Lazy.l("res://sim/systems/hollow.gd").sev(world, defs, home_id) < ash):
			continue
		var most := int(defs.get_def("crops", String(d.plants)).get("max_fields", 0))   # 0.54: flax wants a field at most
		for inp in d.inputs:
			var have := Inventory.count(stacks, inp.item)
			spare_seed += mini(maxi(0, have / maxi(1, int(inp.qty))), most if most > 0 else 1 << 20)
	if spare_seed <= empty:
		return {}
	return {"u": 0.5, "seed": spare_seed}


## A bed for a child (a couple at home, of an age, with no bed free), or every bed taken.
static func _bed_want(world, defs, home: Rect2i, people: Array, home_id := "") -> Dictionary:
	var beds := 0
	for s in world.structures:
		if home.has_point(Vector2i(s.pos[0], s.pos[1])):
			beds += int(defs.get_def("structures", s.type).get("capacity", 0))
	var free: int = beds - people.size() - (Lazy.l("res://sim/systems/children.gd").of_home(world, home_id).size() if home_id != "" else 0)   # 0.84: the children at home hold beds too
	if free > 0:
		return {}   # (a free bed is room enough: a couple's child takes it) (0.58: asked before the couples, which it never read)
	var couple := false
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	for o in people:
		for p in Fellowship.partners_of(world, o):   # 0.85: any of their partners
			if p in people and Fellowship.of_an_age(world, defs, o, p):
				couple = true
	var type := "hut"
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	for o in people:
		if defs.has("structures", "stone_house") and Plans.place_refusal(defs, o, "stone_house") == "" \
				and not Lazy.l("res://sim/systems/bent.gd").against(world, defs, home_id, "stone_house"):   # 0.54: a hunting village builds in wood
			type = "stone_house"
	return {"u": 0.6 if couple else 0.45, "type": type}


## Where a new building of `type` could go at home: open ground in the home area (nearest
## the middle, a tile clear of anything else), or (-1, -1).
## 0.85 (systems/layout.gd; the designer: "villagers build only around a village's edge, never in
## the middle"): the village's own ground takes buildings (it used to keep every footprint a tile
## off it, so only the edge was left); a field still keeps off it (farmland lies round the green).
## Roads keep a tile clear either side and a laid path is never built over. Candidates are ranked by
## `Layout.cost`: the middle, the building's group near (food by food, industry by industry...), a
## hashed jitter and now and then an outlier.
## 0.47 (speed: this was 170 ms on the dev PC an hour, a household with no room left asking again
## each hour): the tiles under plans and the fields' places are listed once a call, not once a
## tile (Building.placement_problem's plan_at walked every plan for every tile looked at); the
## same tiles are tried in the same order with the same tests, so the same site comes out.
## A bridge, or a type that can't be built, goes the old way (placement_problem).
static func site_for(world, defs, home: Rect2i, type: String) -> Vector2i:
	var d: Dictionary = defs.get_def("structures", type)
	if not d.get("works_on", []).is_empty():   # 0.83.3: a quarry goes on the stone it works, or nowhere
		return _stone_site(world, defs, home, type)
	if d.is_empty() or not d.has("build") or d.has("bridge") or home.size.x <= 0 or home.size.y <= 0:
		return _site_for_slow(world, defs, home, type)
	if bool(d.get("lamp", false)):   # 1.5: a light by what stands in the dark
		return Lazy.l("res://sim/systems/village_lights.gd").site(world, defs, home, type)
	var fp: Array = d.footprint
	var fw := int(fp[0])
	var fh := int(fp[1])
	var mid := home.get_center()
	var meet := meet_mid(world, home)   # 0.96: the green stays where it was laid (Places.base_area), however the area grows
	var area := home
	home = _ground_for(world, home, type)   # 0.85: fields reach past the edge (farmland round the green)
	var planned := {}   # every tile a plan stands on (Building.plan_at != null)
	for pl in world.plans:
		var pfp: Array = defs.get_def("structures", pl.type).footprint
		for dy in int(pfp[1]):
			for dx in int(pfp[0]):
				planned[Vector2i(int(pl.pos[0]) + dx, int(pl.pos[1]) + dy)] = true
	# Over the home area (every tile any test below reads lies in it): tiles a building can't
	# stand on (placement_problem: not open ground, built or planned on) and tiles that keep a
	# building off (clear: built or planned on, a path, village ground), as sums from the
	# corner, so a footprint or its margin is counted in four reads.
	var w := home.size.x
	var h := home.size.y
	var bad := PackedInt32Array()
	var blocked := PackedInt32Array()
	var wood := PackedInt32Array()   # 0.91.1: tiles with trees or bushes to clear first (Building.tile_clearing)
	bad.resize((w + 1) * (h + 1))
	blocked.resize((w + 1) * (h + 1))
	var clear_of: Array = d.build.get("clear_of", [])   # 0.57: placement_problem's test too (a field not on woods, stumps or bushes)
	var B = Lazy.l("res://sim/systems/building.gd")
	var clears: bool = clear_of.is_empty() and world.takes_ground(d)
	if clears:
		wood.resize((w + 1) * (h + 1))
	var keep_off := _keep_off(type)
	var laid: Array = Lazy.l("res://sim/systems/paths.gd").cfg(defs).laid
	var wood_tiles := wood_cost(world, defs, mid)   # 0.93: a woods village keeps its trees
	for y in h:
		for x in w:
			var p := home.position + Vector2i(x, y)
			var taken: bool = world.structure_at(p) != null or planned.has(p)
			var uncleared: bool = not clear_of.is_empty() and clear_of.any(func(t): return world.map.has_tag(p, String(t)))
			var i := (y + 1) * (w + 1) + x + 1
			var up := y * (w + 1) + x + 1
			bad[i] = (1 if taken or uncleared or not world.map.walkable(p) or _on_laid(world, p, laid) else 0) + bad[i - 1] + bad[up] - bad[up - 1]
			blocked[i] = (1 if taken or world.map.terrain_at(p) in keep_off or _meeting(world, p, meet) else 0) + blocked[i - 1] + blocked[up] - blocked[up - 1]
			if clears:
				wood[i] = (0 if B.tile_clearing(world, defs, p).is_empty() else 1) + wood[i - 1] + wood[up] - wood[up - 1]
	# Fields go beside fields: the fields within 3 of a spot, counted the same way over the area
	# grown by 3 (no field further out is within 3 of anywhere in it).
	var near := PackedInt32Array()
	var g := home.grow(3)
	var fields: Dictionary = Layout.fields_about(world, defs, area) if type == FIELD else {}   # 1.5 (plant_style)
	if type == FIELD:
		near.resize((g.size.x + 1) * (g.size.y + 1))
		var at_field := {}
		for s in world.structures:
			if s.type == FIELD:
				var fpos := Vector2i(int(s.pos[0]), int(s.pos[1]))
				if g.has_point(fpos):
					at_field[fpos] = int(at_field.get(fpos, 0)) + 1
		for y in g.size.y:
			for x in g.size.x:
				var i := (y + 1) * (g.size.x + 1) + x + 1
				var up := y * (g.size.x + 1) + x + 1
				near[i] = int(at_field.get(g.position + Vector2i(x, y), 0)) + near[i - 1] + near[up] - near[up - 1]
	# 0.70 (systems/soil.gd): a household holding a paddy crop's seed with no paddy at home digs
	# its next field on the bank (water touching it), when there is one within its ground.
	var wet := PackedInt32Array()
	if type == FIELD and Lazy.l("res://sim/systems/soil.gd").wants_paddy(world, defs, area):
		wet.resize((g.size.x + 1) * (g.size.y + 1))
		for y in g.size.y:
			for x in g.size.x:
				var i := (y + 1) * (g.size.x + 1) + x + 1
				var up := y * (g.size.x + 1) + x + 1
				var p := g.position + Vector2i(x, y)
				wet[i] = (1 if world.map.in_bounds(p) and world.map.has_tag(p, "water") else 0) + wet[i - 1] + wet[up] - wet[up - 1]
	var sc: Dictionary = Layout.scorer(world, defs, home, type)   # 0.85: the groups near, the jitter
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(home.position.y + 1, home.end.y - fh):
		for x in range(home.position.x + 1, home.end.x - fw):
			var lx := x - home.position.x
			var ly := y - home.position.y
			if _rect_sum(bad, w, lx, ly, lx + fw, ly + fh) > 0:
				continue   # placement_problem: not open ground, or something there already
			if _rect_sum(blocked, w, lx - 1, ly - 1, lx + fw + 1, ly + fh + 1) > 0:
				continue   # not a tile clear of everything else
			var dist: int = Layout.cost(sc, x, y, fw, fh, mid)
			if clears:
				dist += _rect_sum(wood, w, lx, ly, lx + fw, ly + fh) * wood_tiles   # 0.91.1: open ground before woods to fell
			if type == FIELD:
				var gx := x - g.position.x
				var gy := y - g.position.y
				dist += Layout.field_cost(fields, x, y, fw, fh, _rect_sum(near, g.size.x, gx - 3, gy - 3, gx + 4, gy + 4))
				if not wet.is_empty() and _rect_sum(wet, g.size.x, gx - 1, gy - 1, gx + fw + 1, gy + fh + 1) > 0:
					dist -= 1000   # (a paddy wins outright)
			if dist < best_d:
				best_d = dist
				best = Vector2i(x, y)
	return best


## 0.91.1: a tile of trees or bushes under a site counts as this many tiles further from the
## middle: a household builds on open ground when there is some, and in the woods when not.
const WOOD_TILES := 4
## 0.93 (cute villages; the designer: "hunters don't clear forest"): x(1 + this x the village's
## woods theme, Bent's "hunting" strength 0..2): a hunters' village builds in the clearings it
## has, further out, and fells only where there is no open ground left at all.
const WOODS_KEEP := 4.0
## 0.93: the meeting place (the green's middle: the fire, feasts, prayer days) is kept: no
## building on village ground within this ellipse of the area's middle (x, y radii).
const MEET_KEEP := Vector2(4.5, 3.5)


## 0.93: what a tile of woods under a site costs a household of the place about `mid`.
static func wood_cost(world, defs, mid: Vector2i) -> int:
	var pl: Dictionary = world.map.place_at(mid) if world.map.in_bounds(mid) else {}
	if pl.is_empty():
		return WOOD_TILES
	var hunt: float = Lazy.l("res://sim/systems/bent.gd").strength(world, defs, String(pl.id), "hunting")
	return roundi(WOOD_TILES * (1.0 + WOODS_KEEP * hunt))


## 0.96 (check_vil093): the meeting place's middle for a home area: the middle of the place's
## founding area (`Places.base_area`), not of the area as grown, which drifts as the village builds
## on one side (a pen and a god's sticks went up on a green that had "moved").
static func meet_mid(world, home: Rect2i) -> Vector2i:
	for pl in world.map.places:
		if pl.area == home or (pl.area as Rect2i).has_point(home.get_center()) and (pl.get("base", pl.area) as Rect2i).has_point(home.get_center()):
			return (pl.get("base", pl.area) as Rect2i).get_center()
	return home.get_center()


## 0.93: village ground at the meeting place (kept clear of buildings).
static func _meeting(world, p: Vector2i, mid: Vector2i) -> bool:
	var dx := float(p.x - mid.x) / MEET_KEEP.x
	var dy := float(p.y - mid.y) / MEET_KEEP.y
	return dx * dx + dy * dy <= 1.0 and world.map.terrain_at(p) == "village_ground"


## 0.85: the ground a building keeps a tile clear of (with its footprint): the roads; a field
## the village's own ground too.
static func _keep_off(type: String) -> Array:
	return ["path", "village_ground", "apple_tree", "plum_tree"] if type == FIELD else ["path", "apple_tree", "plum_tree"]   # (1.5: nor on an orchard)


## 0.85: the ground searched for a site: the home area; a field's reaches FIELD_OUT past it (kept to
## the map): the village's own ground is not for fields, so they lie round it, and the area grows
## over them (Places.grow_areas). Their plans there are the home's (Places.on_outskirts).
const FIELD_OUT := 4

static func _ground_for(world, home: Rect2i, type: String) -> Rect2i:
	if type != FIELD:
		return home
	return home.grow(FIELD_OUT).intersection(Rect2i(0, 0, world.map.width, world.map.height))


## 0.85: a laid path (Paths: the earth or stone path a household lays) on a tile: never built over.
static func _on_laid(world, p: Vector2i, laid: Array) -> bool:
	if world.paths.is_empty():
		return false
	var k := String(world.paths.get(p.y * world.map.width + p.x, "")) if world.map.in_bounds(p) else ""
	return k != "" and k in laid


## The count in [x0, x1) x [y0, y1) of a corner-sum grid `w` wide (site_for).
static func _rect_sum(sums: PackedInt32Array, w: int, x0: int, y0: int, x1: int, y1: int) -> int:
	var r := w + 1
	return sums[y1 * r + x1] - sums[y0 * r + x1] - sums[y1 * r + x0] + sums[y0 * r + x0]


## 0.83.3: a building that works the stone (a quarry) where it can stand with a tile of its ground on
## the stone (Building.placement_problem), within the home's area or its outskirts (the household's
## plans reach so far: Places.OUTSKIRTS), the nearest the middle; (-1, -1) if there's none.
static var _stone_memo := {}   # (a day's answer a home: the search is a few thousand tiles; a ways-want asks it often)

static func _stone_site(world, defs, home: Rect2i, type: String) -> Vector2i:
	var key := "%d|%s|%s|%d|%d" % [world.get_instance_id(), type, home, Clock.day(world.time), int(world.structures_gen)]
	if _stone_memo.has(key):
		return _stone_memo[key]
	if _stone_memo.size() > 64:
		_stone_memo = {}
	var at := _stone_search(world, defs, home, type)
	_stone_memo[key] = at
	return at


static func _stone_search(world, defs, home: Rect2i, type: String) -> Vector2i:
	var Building = Lazy.l("res://sim/systems/building.gd")
	var d: Dictionary = defs.get_def("structures", type)
	var fp: Array = d.footprint
	# 1.3 (pit_head): dug-out ground lets a quarry stand there, but it is no reason for a village to
	# raise one: they look for the stone (found by the suite: Eastmere raised a quarry by its pits
	# instead of weaving)
	var tags: Array = d.get("works_on", []).filter(func(t): return String(t) != "spoil")
	var mid := home.get_center()
	var look := home.grow(Places.OUTSKIRTS - 1)
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(look.position.y, look.end.y - int(fp[1]) + 1):
		for x in range(look.position.x, look.end.x - int(fp[0]) + 1):
			var at := Vector2i(x, y)
			var d2: int = absi(x - mid.x) + absi(y - mid.y)
			if d2 >= best_d:
				continue
			var stone := false
			for dy in int(fp[1]):
				for dx in int(fp[0]):
					var p := at + Vector2i(dx, dy)
					if world.map.in_bounds(p) and tags.any(func(t): return world.map.has_tag(p, String(t))):
						stone = true
			if stone and Building.placement_problem(world, defs, type, at) == "":
				best_d = d2
				best = at
	return best


## site_for as it was (bridges, and types that can't be built).
static func _site_for_slow(world, defs, home: Rect2i, type: String) -> Vector2i:
	var lie: Dictionary = Layout.fields_about(world, defs, home) if type == FIELD else {}
	var Building = Lazy.l("res://sim/systems/building.gd")
	var fp: Array = defs.get_def("structures", type).footprint
	var mid := home.get_center()
	var meet := meet_mid(world, home)   # 0.96: the green stays where it was laid (Places.base_area), however the area grows
	var paddy_wanted: bool = type == FIELD and Lazy.l("res://sim/systems/soil.gd").wants_paddy(world, defs, home)
	if defs.get_def("structures", type).has("build") and not defs.get_def("structures", type).has("bridge"):
		home = _ground_for(world, home, type)   # 0.85 (as site_for)
	var keep_off := _keep_off(type)
	var laid: Array = Lazy.l("res://sim/systems/paths.gd").cfg(defs).laid
	var sc: Dictionary = Layout.scorer(world, defs, home, type) if defs.get_def("structures", type).has("build") else {}
	var dd: Dictionary = defs.get_def("structures", type)
	var wooded: bool = dd.has("build") and not dd.has("bridge") and dd.get("works_on", []).is_empty() and dd.build.get("clear_of", []).is_empty() and world.takes_ground(dd)
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(home.position.y + 1, home.end.y - int(fp[1])):
		for x in range(home.position.x + 1, home.end.x - int(fp[0])):
			var at := Vector2i(x, y)
			if Building.placement_problem(world, defs, type, at) != "":
				continue
			var clear := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := at + Vector2i(dx, dy)
					if world.structure_at(p) != null or Building.plan_at(world, defs, p) != null or world.map.terrain_at(p) in keep_off or _meeting(world, p, meet):
						clear = false
					if dx >= 0 and dy >= 0 and dx < int(fp[0]) and dy < int(fp[1]) and _on_laid(world, p, laid):
						clear = false
			if not clear:
				continue
			var d: int = absi(x - mid.x) + absi(y - mid.y) if sc.is_empty() else Layout.cost(sc, x, y, int(fp[0]), int(fp[1]), mid)
			if wooded:
				d += int(Building.ground_work(world, defs, type, at).tiles) * wood_cost(world, defs, mid)   # 0.91.1 (as site_for); 0.93 woods kept
			if type == FIELD:
				var fields := 0   # fields go beside fields
				for s in world.structures:
					if s.type == FIELD and absi(int(s.pos[0]) - x) <= 3 and absi(int(s.pos[1]) - y) <= 3:
						fields += 1
				d += Layout.field_cost(lie, x, y, int(fp[0]), int(fp[1]), fields)   # 1.5
				if paddy_wanted:   # 0.70: a paddy wins outright (water touching it, as site_for)
					var wet := false
					for dy in range(-1, int(fp[1]) + 1):
						for dx in range(-1, int(fp[0]) + 1):
							var p := at + Vector2i(dx, dy)
							if world.map.in_bounds(p) and world.map.has_tag(p, "water"):
								wet = true
					if wet:
						d -= 1000
			if d < best_d:
				best_d = d
				best = at
	return best


## Plans a building at home for `e` (the beds or the fields want). "" or why not.
static func plan(world, defs, e, type: String, on := -1, mend := false) -> String:
	if mend:   # 0.47: a mend laid over what stands (systems/wear.gd), whatever else is planned
		var Wear = Lazy.l("res://sim/systems/wear.gd")
		return Wear.lay_mend(world, defs, e, Wear.structure(world, on))
	var home: Rect2i = Places.area(world, Places.home_id(world, e))
	var lamp := bool(defs.get_def("structures", type).get("lamp", false))   # 1.5 (village_lights): beside whatever else is planned, one at a time
	if home.size == Vector2i.ZERO or (Lazy.l("res://sim/systems/village_lights.gd").planned(world, defs, home) if lamp else home_plan(world, defs, home) != null):
		return "nothing to plan"
	if on >= 0:   # 0.46: raised over the building that stands there (systems/upgrades.gd)
		var Upgrades = Lazy.l("res://sim/systems/upgrades.gd")
		var s = Upgrades.structure(world, on)
		if s == null or Upgrades.target(defs, String(s.type)) != type:
			return "nothing to raise"
		return Upgrades.place(world, defs, e, s)
	var unplanned: String = Lazy.l("res://sim/systems/plans.gd").place_refusal(defs, e, type)
	if unplanned != "":   # 0.52 (playtest: "make sure the buildings aren't buildable without examining or teaching or plans"): the player's rule, for everyone
		return unplanned
	if e.id != world.pc and Lazy.l("res://sim/systems/bent.gd").against(world, defs, Places.home_id(world, e), type):
		return "against its ways"   # 0.54 (systems/bent.gd): anyone can build anything; a village never raises what is against its ways
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	var at := Vector2i(-1, -1)
	if defs.get_def("structures", type).has("bridge"):   # 0.44: where the river by home wants crossing
		at = Lazy.l("res://sim/systems/bridges.gd").site(world, defs, type, home)
	elif Livestock.is_pen(defs, {"type": type}):   # 0.57: onto the crowded pen, or apart for a second kind (systems/pens.gd)
		var pw: Dictionary = Lazy.l("res://sim/systems/pens.gd").want(world, defs, Places.home_id(world, e), home)
		if not pw.is_empty():
			at = Vector2i(int(pw.at[0]), int(pw.at[1]))
	elif defs.get_def("structures", type).get("effects", {}).has("trench"):   # 1.6: before a wall that stands, or nowhere
		var ds: Dictionary = Lazy.l("res://sim/systems/trench.gd").site(world, defs, home)
		if ds.is_empty():
			return "no wall to dig before"
		type = String(ds.type)
		at = ds.at
	elif float(defs.get_def("structures", type).get("effects", {}).get("defence", 0.0)) > 0.0:
		# 0.85 (systems/layout.gd; the designer: "put them where roads leave the village, since bandits
		# come along the roads"): across a road leaving home, the way trouble last came first; the
		# kind turned to lie across it. No road left to wall: anywhere at home, as before.
		var ws: Dictionary = Layout.wall_site(world, defs, home, type, Places.members(world, Places.home_id(world, e)))
		if ws.has("type"):
			type = String(ws.type)
			at = ws.at
		else:
			at = site_for(world, defs, home, type)
	else:
		at = Livestock.nest_site(world, defs, home, type, Places.home_id(world, e)) if bool(defs.get_def("structures", type).get("nest", false)) else site_for(world, defs, home, type)
	if at.x < 0 and not defs.get_def("structures", type).get("works_on", []).is_empty():
		return "no stone near"   # 0.83.3: a quarry wants the stone, not room (no ruin cleared for it)
	if at.x < 0:
		# 0.47: no room at home: a ruin there is cleared for it first (systems/wear.gd)
		return "" if Lazy.l("res://sim/systems/wear.gd").clear_for(world, defs, e, home) == "" else "no room"
	return Lazy.l("res://sim/systems/building.gd").place(world, defs, type, at, e.id)


# --- seasons -----------------------------------------------------------------------------

static func _next_season(cal: Dictionary, season: String) -> String:
	var seasons: Array = cal.seasons
	return seasons[(seasons.find(season) + 1) % seasons.size()]


static func _wolf_season(defs, season: String) -> bool:
	for aid in defs.ids("animals"):
		var a: Dictionary = defs.get_def("animals", aid)
		if bool(a.get("hostile", false)) and season in a.get("spawn", {}).get("seasons", []):
			return true
	return false


## 0.94: a home craft (a hide tent, kept on the shelf) never takes what the handcart the household
## means to make wants: the hide tent's two hides were the cart's (check_cart065: the tent was made,
## then no cart). The shelf can wait; the hauling can't.
static func _leave_for_cart(world, defs, people: Array, stacks: Array, out: Dictionary) -> void:
	var Carts = Lazy.l("res://sim/systems/carts.gd")
	var HC = Lazy.l("res://sim/systems/home_crafts.gd")
	var cp := String(Carts.pid(defs))
	var hp := String(out.home_craft.get("pid", ""))
	if cp == "" or hp == "":
		return
	var need := {}
	for inp in defs.get_def("processes", cp).inputs:
		need[String(inp.item)] = int(need.get(String(inp.item), 0)) + int(inp.qty)
	var folk := people.filter(func(o): return o.id != world.pc)
	for inp in defs.get_def("processes", hp).inputs:
		var it := String(inp.item)
		if need.has(it) and HC._count(stacks, folk, it) - int(need[it]) < int(inp.qty):
			out.erase("home_craft")
			return

