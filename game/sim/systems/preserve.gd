extends RefCounted
## Laying food by (0.28). The census found every store at nothing by the end of each winter:
## villagers gathered food that spoils in a day or two and never dried any, though the
## drying rack and its recipes were there (only the player used them). Now someone at home
## with a rack and perishable food in the store dries it: fish, meat, berries, mushrooms.
##
## Which recipes: every craft at a "drying" station whose one input spoils within
## SPOILS_WITHIN hours and whose output keeps longer (read from the data; a new one needs
## no code). Three ways, as everything a villager does:
##  - in the bubble (AI goal "preserve"): fetch the food from the store, walk to the rack,
##    work the recipe, and the usual put_away takes it back;
##  - an hour at a time away from the player (Tiers), and in the day step (Chronicle):
##    `dry`, the rounds done on the spot from the store into the store.
## A place the map gives a rack gains it on load if it has none (`populate_map`), as the
## fields and pens were gained.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const STATION := "drying"
## 0.40: the smokehouse's station: its recipes come first where there is one (they smoke in any
## season; 0.88: smoked no longer keeps longer than dried, the designer's realistic keeping times), and may burn a non-food input (a firewood a batch).
const STATIONS := ["smoking", "drying"]
## 0.57 (playtest: "I shouldn't be able to eat raw meat"): what nobody eats as it is (`must_cook`)
## is cooked at a lit fire at home when it can't be laid by: after the smokehouse and the rack
## (spring is too wet to dry anything), so a hunter's meat isn't lost while it can't be eaten.
const COOK := "fire"
## 0.72.1 (the playtest's day-339 save: 512 milk rotted in a year, the hermitage's cellar
## 169 at once): a laying-by recipe with no station (churning butter) is done wherever
## they are, so a home without a rack still turns its milk into something that keeps. After
## the rack (cheese keeps four months, butter three weeks), before the hearth.
const ANYWHERE := ""
const RANKED := ["smoking", "drying", ANYWHERE, "fire"]
const SPOILS_WITHIN := 100.0    # hours: an input fresher-lived than this is worth drying
const BATCHES := 2              # rounds' worth fetched from the store at a time (live)
## 0.72.1: laid by in time. The spare (beyond what the household will drink) is pressing when
## the hours before the soonest of it turns, less the work of laying it all by, fall under
## PRESS_WINDOW (spoil hours): `press` 0..1 on the job, and a pressing job comes before any
## other. The AI's preserve (0.33) rises by up to PRESS_SCORE with it, and is done by night too.
const PRESS_WINDOW := 18.0
const PRESS_SCORE := 0.11       # (0.44 at most: above feeding a hungry beast, below a deadly need or the night's sleep)
## 0.72.1 (playtest: milk rotting while the cheese was made from the rest): a drink that won't
## keep (milk) is drunk from the stores before the stream, so what the household will drink
## before it turns is kept back from laying by: its thirst for those hours, x DRINK_SHARE
## (most of it is met at the well, the stream or the water in store: kept low, as milk kept
## back and not drunk rots, and too little kept back only means water drunk instead).
const DRINK_SHARE := 0.25
const DAY_HOURS := 24.0         # the day step's pressing: what would turn before the next day's turn

static var _recipes := []       # [{pid, item, qty, out, minutes, station, extra}], fixed by the data
static var _recipes_defs = null


## The laying-by recipes, from the data: one food input that won't keep, an output that keeps
## longer, at a drying (or, 0.40, smoking) station; `extra` the other inputs (firewood).
static func recipes(defs) -> Array:
	if _recipes_defs != defs:
		_recipes_defs = defs
		_recipes = []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			var station := String(d.get("requires", {}).get("station", ""))
			if d.inputs.is_empty() or d.outputs.is_empty():
				continue
			if station == COOK:   # 0.57: cooking what must be cooked, one input, into something eaten as it is
				var cin: Dictionary = d.inputs[0]
				var cout := String(d.outputs[0].item)
				if d.inputs.size() == 1 and bool(defs.get_def("items", cin.item).get("must_cook", false)) and not bool(defs.get_def("items", cout).get("must_cook", false)):
					_recipes.append({"pid": pid, "item": String(cin.item), "qty": int(cin.qty), "out": cout, "minutes": float(d.labour_minutes),
							"station": COOK, "extra": []})
				continue
			if station == ANYWHERE:   # 0.72.1: a food that won't keep made into one that does, with no station (butter)
				var ain: Dictionary = d.inputs[0]
				var aout := String(d.outputs[0].item)
				var aout_d: Dictionary = defs.get_def("items", aout)
				var afresh: float = float(defs.get_def("items", ain.item).get("spoilage", {}).get("fresh_for_hours", 1e9))
				var akeeps: float = float(aout_d.get("spoilage", {}).get("fresh_for_hours", 1e9))
				var aextra := []   # 0.87: and a non-food to it (salt: meat and fish salted)
				for i in range(1, d.inputs.size()):
					if float(defs.get_def("items", d.inputs[i].item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
						aextra = [null]
						break
					aextra.append({"item": String(d.inputs[i].item), "qty": int(d.inputs[i].qty)})
				if String(d.get("kind", "")) == "craft" and not null in aextra and afresh <= SPOILS_WITHIN and akeeps > afresh \
						and float(aout_d.get("properties", {}).get("nutrition", 0.0)) > 0.0 and not bool(aout_d.get("must_cook", false)):
					_recipes.append({"pid": pid, "item": String(ain.item), "qty": int(ain.qty), "out": aout, "minutes": float(d.labour_minutes),
							"station": ANYWHERE, "extra": aextra})
				continue
			if not station in STATIONS:
				continue
			if station == STATION and d.inputs.size() != 1:
				continue
			var inp: Dictionary = d.inputs[0]
			var extra := []
			var two_foods := false
			for i in range(1, d.inputs.size()):
				var x: Dictionary = d.inputs[i]
				if float(defs.get_def("items", x.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
					two_foods = true   # (not a laying-by recipe)
				extra.append({"item": String(x.item), "qty": int(x.qty)})
			if two_foods:
				continue
			var fresh: float = float(defs.get_def("items", inp.item).get("spoilage", {}).get("fresh_for_hours", 1e9))
			var keeps: float = float(defs.get_def("items", d.outputs[0].item).get("spoilage", {}).get("fresh_for_hours", 1e9))
			if fresh <= SPOILS_WITHIN and keeps > fresh:
				_recipes.append({"pid": pid, "item": String(inp.item), "qty": int(inp.qty), "out": String(d.outputs[0].item), "minutes": float(d.labour_minutes),
						"station": station, "extra": extra})
	return _recipes


## The drying rack in a home, or null.
static func rack_at(world, defs, home: Rect2i):
	return station_at(world, defs, home, STATION)


## 0.40: a station of a tag in a home (a rack, a smokehouse), or null. 0.57: a "fire" is a lit
## one (a hearth or a campfire with fuel), as cooking wants. 0.72.1: ANYWHERE needs none: null
## (`job` and Priorities.layable count it as there).
static func station_at(world, defs, home: Rect2i, tag: String):
	if tag == ANYWHERE:
		return null
	if tag == COOK:
		for s in Places.in_area(world, home):
			if float(s.get("fuel", 0.0)) > 0.0 and COOK in defs.get_def("structures", s.type).get("station_tags", Places.NO_TAGS):
				return s
		return null
	return Places.station_in(world, defs, home, tag)   # 0.45/0.46 (speed): the home's structures, kept


## 0.40: where a job is done (the rack or the smokehouse at home), or null.
static func station_for(world, defs, home: Rect2i, j: Dictionary):
	return station_at(world, defs, home, String(j.get("station", STATION)))


## What `e` could dry now: {"pid", "item", "qty", "rounds"} for the recipe with the most
## rounds' worth of its input between their pack and the store, or {}.
## 0.40: a smokehouse's recipe before a rack's (STATIONS' order), then the most rounds.
## 0.72.1: rounds of the spare only (less what the household will drink: `reserve`); `left`
## (spoil hours before the soonest of the input turns), `hours` (the work of every round) and
## `press` (PRESS_WINDOW) on the job; a pressing job before any that isn't, the most pressing
## first. A recipe with no station (ANYWHERE) can be done at any home.
static func job(world, defs, e, home: Rect2i, store) -> Dictionary:
	if store == null or home.size == Vector2i.ZERO:
		return {}
	var have_station := {}
	var any := false
	for tag in RANKED:
		have_station[tag] = tag == ANYWHERE or station_at(world, defs, home, tag) != null
		any = any or bool(have_station[tag])
	if not any:
		return {}
	var best := {}
	var season: String = Lazy.l("res://sim/core/clock.gd").season(world.time, defs.config.calendar)
	var held := {}   # 0.46 (speed): pack and store counted once, not twice a recipe
	var soonest := {}   # 0.72.1: item -> the least spoil hours left of any of it held
	for stacks in [e.inventory, Places.stock_from(world, defs, home, store)]:   # 0.58: every store at home (the cellar's meat)
		for st in stacks:
			held[st.item] = int(held.get(st.item, 0)) + int(st.qty)
			if st.has("spoil"):
				var lft: float = Places.spoil_left(defs, st)
				if lft < float(soonest.get(st.item, INF)):
					soonest[st.item] = lft
	for r in recipes(defs):
		if not bool(have_station[String(r.station)]):
			continue
		var part := false   # 0.93: a batch recipe (salting) may take a short last round of what would spoil
		if int(held.get(r.item, 0)) < int(r.qty):
			var pd: Dictionary = defs.get_def("processes", String(r.pid))
			if int(held.get(r.item, 0)) <= 0 or not pd.has("batch") or bool(pd.get("full_batch", false)) or float(soonest.get(r.item, INF)) > PRESS_WINDOW:   # (0.95: salting is a full batch or none, as the player's)
				continue
			part = true
		if not Lazy.l("res://sim/systems/knowledge.gd").can_make(defs, e, String(r.pid)):
			continue   # 0.68: one they know
		var when: Array = defs.get_def("processes", String(r.pid)).get("requires", {}).get("season", [])
		if not when.is_empty() and not season in when:
			continue   # 0.35 (playtest: "I couldn't dry food but it looked like others could"): villagers keep the seasons too
		var left: float = float(soonest.get(r.item, INF))
		var have: int = int(held.get(r.item, 0)) - reserve(world, defs, e, String(r.item), left)
		var rounds: int = have / int(r.qty)
		var qty := int(r.qty)
		if part:
			rounds = 1 if have > 0 else 0
			qty = have
		for x in r.extra:
			rounds = mini(rounds, int(held.get(x.item, 0)) / int(x.qty))
		if rounds <= 0:
			continue
		var rank: int = RANKED.find(String(r.station))
		var hours: float = float(rounds) * float(r.minutes) / 60.0
		var press: float = 0.0 if left == INF else clampf(1.0 - (left - hours) / PRESS_WINDOW, 0.0, 1.0)
		var better: bool = best.is_empty()
		if not better:
			var bp: float = float(best.press)
			if (press > 0.0) != (bp > 0.0):
				better = press > 0.0
			elif press != bp:
				better = press > bp
			else:
				better = rank < int(best.rank) or (rank == int(best.rank) and rounds > int(best.rounds))
		if better:
			best = {"pid": r.pid, "item": r.item, "qty": qty, "rounds": rounds, "out": r.out, "minutes": r.minutes,
					"station": r.station, "extra": r.extra, "rank": rank, "left": left, "hours": hours, "press": press}
	var sj := _salt_job(world, defs, e, home, held, soonest, season, best)
	return sj if not sj.is_empty() else best


## 0.87 (salt cures meat and fish; the audit: salt's only use was salting razed ground): when meat or
## fish waits to be laid by that nothing at home can take today but a salting recipe would, save
## for the salt (`held` has none), a round of the recipe that makes salt (boil_salt: water and
## firewood at a lit fire), if they know it and hold what it takes. Only when nothing more pressing
## is to be laid by. {} otherwise. Ties and cost: needs and intents (food laid by for the lean
## months) through the household's own preserving; read from the data (any recipe whose output is
## a salting recipe's extra), a few dict reads a job asked for, only with such food in hand.
static func _salt_job(world, defs, e, home: Rect2i, held: Dictionary, soonest: Dictionary, season: String, best: Dictionary) -> Dictionary:
	var know = Lazy.l("res://sim/systems/knowledge.gd")
	for r in recipes(defs):
		if String(r.station) != ANYWHERE or r.extra.is_empty() or (not best.is_empty() and String(best.item) == String(r.item) and int(best.rank) <= RANKED.find(ANYWHERE)):
			continue   # (a rack, a smokehouse or the salting itself has it already)
		var lacks := ""
		for x in r.extra:
			if int(held.get(x.item, 0)) < int(x.qty):
				lacks = String(x.item)
		if lacks == "" or int(held.get(r.item, 0)) < int(r.qty) or not know.can_make(defs, e, String(r.pid)):
			continue
		var left: float = float(soonest.get(r.item, INF))
		for pid in _makers(defs, lacks):
			var d: Dictionary = defs.get_def("processes", pid)
			var st := String(d.get("requires", {}).get("station", ANYWHERE))
			if (st != ANYWHERE and station_at(world, defs, home, st) == null) or not know.can_make(defs, e, pid):
				continue
			var ok := true
			for inp in d.inputs:
				if int(held.get(inp.item, 0)) < int(inp.qty):
					ok = false
			if not ok:
				continue
			var hours := float(d.labour_minutes) / 60.0 + float(r.minutes) / 60.0
			var press: float = 0.0 if left == INF else clampf(1.0 - (left - hours) / PRESS_WINDOW, 0.0, 1.0)
			if not best.is_empty() and (float(best.press) > press or (float(best.press) == press and int(best.rank) < RANKED.find(ANYWHERE))):
				return {}   # (something more pressing, or as pressing and kept better: a rack, a smokehouse; never mere cooking)
			var extra := []
			for i in range(1, d.inputs.size()):
				extra.append({"item": String(d.inputs[i].item), "qty": int(d.inputs[i].qty)})
			return {"pid": pid, "item": String(d.inputs[0].item), "qty": int(d.inputs[0].qty), "rounds": 1, "out": lacks, "minutes": float(d.labour_minutes),
					"station": st, "extra": extra, "rank": RANKED.find(st), "left": left, "hours": float(d.labour_minutes) / 60.0, "press": press, "for": String(r.item)}
	return {}


## The processes whose output is `item` (salt: boil_salt), from the data.
static var _makers_defs = null
static var _makers_of := {}

static func _makers(defs, item: String) -> Array:
	if _makers_defs != defs:
		_makers_defs = defs
		_makers_of = {}
	if not _makers_of.has(item):
		var out := []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("kind", "")) == "craft" and not d.inputs.is_empty() and d.outputs.size() == 1 and String(d.outputs[0].item) == item:
				out.append(pid)
		_makers_of[item] = out
	return _makers_of[item]


## 0.72.1: how many of `item` the household of `e` will drink as it is in the next `hours`
## (spoil hours: until the soonest of it turns), kept back from laying by. Only a drink (an
## item mostly for hydration: milk) is kept back; food is laid by as ever (the stores are
## eaten soonest-to-spoil first, the dried food with the rest).
static func reserve(world, defs, e, item: String, hours: float) -> int:
	if hours == INF or hours <= 0.0:
		return 0
	var v: float = Places.food_value(defs, item, "hydration")
	if v <= 0.0 or not Places.mostly_for(defs, item, "hydration"):
		return 0
	var thirst := _thirst_per_hour(defs)
	if thirst <= 0.0:
		return 0
	var hid := Places.home_id(world, e)
	var n: int = maxi(1, Places.members(world, hid).size() if hid != "" else 1)
	var fresh: float = float(defs.get_def("items", item).get("spoilage", {}).get("fresh_for_hours", hours))
	return int(ceil(float(n) * thirst * minf(hours, fresh) * DRINK_SHARE / v))


static var _thirst := -1.0
static var _thirst_defs = null

## Hydration a person drinks an hour (the needs met by hydration that run down on their own).
static func _thirst_per_hour(defs) -> float:
	if _thirst_defs != defs:
		_thirst_defs = defs
		_thirst = 0.0
		for nid in defs.ids("needs"):
			var nd: Dictionary = defs.get_def("needs", nid)
			var ch: Dictionary = nd.get("change", {})
			if String(nd.get("satisfied_by", "")) == "hydration" and String(ch.get("driver", "")) == "constant" and float(ch.get("empty_after_hours", 0.0)) > 0.0:
				_thirst += 100.0 / float(ch.empty_after_hours)
	return _thirst


## 0.72.1: whether a job's spare would turn before the next day's turn (the day step and tier
## 3 live a day at a time: the morning's milk is laid by that day or lost).
static func pressing_today(j: Dictionary) -> bool:
	return not j.is_empty() and float(j.get("left", INF)) - float(j.get("hours", 0.0)) < DAY_HOURS


## Up to `rounds` of a recipe done at once, from the store into the store (what the store
## has no slot for stays in the pack). Returns the rounds done.
## 0.58: from every store at home (`store` first) into the one the dried food belongs in
## (Places.store_for: a cellar, else a hut): the cellar's meat was out of the rack's reach.
static func dry(world, defs, e, store, j: Dictionary, rounds: int) -> int:
	var Work = Lazy.l("res://sim/systems/work.gd")
	var home: Rect2i = Places.home_area(world, e)
	var done := 0
	var wants: Array = [{"item": String(j.item), "qty": int(j.qty)}] + j.get("extra", [])
	for i in rounds:
		var enough := true
		for w in wants:
			var short: int = int(w.qty) - Inventory.count(e.inventory, String(w.item))
			if short > 0 and Places.count_at(world, defs, home, String(w.item)) < short:
				enough = false
		if not enough:
			break
		for w in wants:
			var short: int = int(w.qty) - Inventory.count(e.inventory, String(w.item))
			if short > 0:
				Places.fetch_at(world, defs, home, String(w.item), short, e.inventory, store)
		Work._complete(world, defs, e, String(j.pid), null)
		done += 1
		var out := String(j.out)
		var n: int = Inventory.count(e.inventory, out)
		if n > 0:
			Places.put_away_from(world, defs, e, home, e.inventory, out, n)
	return done


## 0.57: what must be cooked in `e`'s pack cooked at the fire they are at (a band's camp, the
## day step's hearth): every round the pack holds, a few at most. Returns the rounds done.
## 0.72.1: twelve (meat and fish are cooked one at a time now: the same twelve as six pairs).
static func cook_pack(world, defs, e, most := 12) -> int:
	var Work = Lazy.l("res://sim/systems/work.gd")
	var done := 0
	for r in recipes(defs):
		if String(r.station) != COOK:
			continue
		while done < most and Inventory.count(e.inventory, String(r.item)) >= int(r.qty):
			Work._complete(world, defs, e, String(r.pid), null)
			done += 1
	return done


## The day step's share (Chronicle._member_day): as many rounds as the hours left allow, a
## few at most. Returns the hours it took.
static func member_day(world, defs, e, home: Rect2i, store, hours: float) -> float:
	return day_rounds(world, defs, e, store, job(world, defs, e, home, store), hours, DAY_MOST)


const DAY_MOST := 6   # rounds a member's day lays by of what isn't pressing


## 0.72.1: up to `most` rounds of the job `j` in the hours a member's day has (Chronicle: the
## pressing first, every round it takes; then the rest, a few). Returns the hours it took.
static func day_rounds(world, defs, e, store, j: Dictionary, hours: float, most: int) -> float:
	if j.is_empty():
		return 0.0
	var per: float = float(j.minutes) / 60.0
	var rounds: int = mini(mini(int(j.rounds), most), int(hours / per))
	return float(dry(world, defs, e, store, j, rounds)) * per if rounds > 0 else 0.0


## A place the map gives a drying rack gains it on load if none stands there (and it wasn't
## taken down on purpose).
static func populate_map(world, defs) -> void:
	var meta: Dictionary = world.map_meta()
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	var Dismantle = Lazy.l("res://sim/systems/dismantle.gd")
	var has := {}
	for s in world.structures:
		if STATION in defs.get_def("structures", s.type).get("station_tags", []):
			has[String(world.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))] = true
	var added := 0
	for ms in meta.structures:
		if not STATION in defs.get_def("structures", ms.type).get("station_tags", []):
			continue
		var pos := Vector2i(ms.pos[0], ms.pos[1])
		var pl: Dictionary = world.map.place_at(pos)
		if pl.is_empty() or not world.place_ids.has(pl.id) or has.has(String(pl.id)):
			continue
		if not Livestock._footprint_free(world, defs, ms.type, pos) or Dismantle.was_taken_down(world, ms.type, pos):
			continue
		world.add_structure(defs, ms.type, pos, 0.0, false)
		has[String(pl.id)] = true
		added += 1
	if added > 0:
		world.index_structures(defs)


# --- 0.84 (folk): meals ------------------------------------------------------------------------
#
# The coordinator's note: villagers never cooked porridge or any meal of several inputs. Barley
# eaten as it is gives 2 a grain; four barley and a water cooked give two porridge of 10 each:
# 2.5x the food. A household with a lit fire or hearth at home now cooks enough of its grain (and
# any meal recipe, read from the data: a "fire" craft whose output is a `meal` food worth more than
# the food that goes in) for the day's eating, never more than it eats before the meal spoils
# (porridge keeps 24 h). One of them a day: in the bubble the AI goal `cook_meal` (fetch, the
# fire, the work, as `preserve`), an hour of it away (Tiers.step), and in the day step and tier 3
# before the day's eating (`Chronicle._day_part`), the rounds done on the spot from the store
# into the store. Water: what the stores hold, else drawn at the well or the stream at home (away
# from the player only: in the bubble the household's water want keeps the store stocked).

const MEAL_TAG := "meal"
const MEAL_MOST := 6            # rounds cooked at once at most (a household's day)
const WATER_REACH := 30         # tiles from home to the stream that water for cooking is drawn at

static var _meals := []
static var _meals_defs = null
static var _water_near := {}    # "<map id>|<home rect>" -> a stream or well within reach (the land doesn't move)
static var cooked := {}         # (tools only, while `counting`) input item -> how many went into meals
static var counting := false


## The meal recipes, from the data, the most food gained a round first.
static func meal_recipes(defs) -> Array:
	if _meals_defs != defs:
		_meals_defs = defs
		_meals = []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("requires", {}).get("station", "")) != COOK or String(d.get("kind", "")) != "craft" or d.inputs.is_empty() or d.outputs.is_empty():
				continue
			if d.get("requires", {}).has("taught") or d.get("requires", {}).has("skill_level"):
				continue
			if d.inputs.size() < 2:
				continue   # (a meal of the larder: grain and water, and the like; one thing cooked as it is, a fish or an egg, is no meal made)
			var out := String(d.outputs[0].item)
			var od: Dictionary = defs.get_def("items", out)
			var onut := float(od.get("properties", {}).get("nutrition", 0.0))
			if onut <= 0.0 or bool(od.get("must_cook", false)) or not MEAL_TAG in od.get("tags", []):
				continue
			var food_in := 0.0
			var main := ""
			var main_qty := 0
			var extra := []
			var ok := true
			for x in d.inputs:
				var xd: Dictionary = defs.get_def("items", String(x.item))
				var xn := float(xd.get("properties", {}).get("nutrition", 0.0))
				if bool(xd.get("must_cook", false)) or "raw" in xd.get("tags", []):
					ok = false   # (meat and fish: the one-input cooking above, and drying)
				if xn > 0.0:
					food_in += xn * int(x.qty)
					if main == "":
						main = String(x.item)
						main_qty = int(x.qty)
						continue
				elif String(x.item) != _water(defs):
					ok = false   # (salt, charcoal, firewood: not a meal of the larder)
				extra.append({"item": String(x.item), "qty": int(x.qty)})
			var made := onut * int(d.outputs[0].qty)
			if not ok or main == "" or made <= food_in:
				continue
			_meals.append({"pid": pid, "item": main, "qty": main_qty, "out": out, "out_qty": int(d.outputs[0].qty), "nut": onut,
					"minutes": float(d.labour_minutes), "station": COOK, "extra": extra, "gain": made - food_in,
					"keeps": float(od.get("spoilage", {}).get("fresh_for_hours", 1e9))})
		_meals.sort_custom(func(a, b): return float(a.gain) > float(b.gain) if float(a.gain) != float(b.gain) else String(a.pid) < String(b.pid))
	return _meals


static func _water(defs) -> String:
	return "water" if defs.has("items", "water") else ""


## Whether water for cooking can be drawn at home: a well there, or a stream within WATER_REACH.
static func water_at_home(world, defs, home: Rect2i) -> bool:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if AI.home_source(world, defs, home, "hydration") != null:
		return true
	var k := "%s|%s" % [str(world.map.id), str(home)]
	if not _water_near.has(k):
		var at: Vector2i = AI.nearest_drink_spot(world, defs, home.get_center())
		_water_near[k] = at.x >= 0 and (at - home.get_center()).length() <= float(WATER_REACH)
	return bool(_water_near[k])


## What `e` would cook for the household's day: the job's form (`dry` and `day_rounds` do it), {}
## when the household has the day's meals, no lit fire at home, or nothing to cook them from.
## `draw`: water short in the stores may be drawn (away from the player). `j.draw` how much.
static func meal_job(world, defs, e, home: Rect2i, store, draw := false) -> Dictionary:
	if store == null or home.size == Vector2i.ZERO or e.id == world.pc:
		return {}
	var recipes := meal_recipes(defs)
	if recipes.is_empty() or station_at(world, defs, home, COOK) == null:
		return {}
	var hid := Places.home_id(world, e)
	var n: int = maxi(1, Places.members(world, hid).size() if hid != "" else 1)
	var per_day: float = Lazy.l("res://sim/systems/priorities.gd")._per_day(defs, "nutrition")
	var held := {}
	var meal_food := 0.0
	for stacks in [e.inventory, Places.stock_from(world, defs, home, store)]:
		for st in stacks:
			held[st.item] = int(held.get(st.item, 0)) + int(st.qty)
	for r in recipes:
		meal_food += float(r.nut) * int(held.get(String(r.out), 0))
	var keep: Dictionary = Lazy.l("res://sim/systems/livestock.gd").herd_keep(world, defs, hid)   # 0.87: no meal of the herd's grain
	for item in keep:
		if held.has(item):
			held[item] = maxi(0, int(held[item]) - int(keep[item]))
	var water := _water(defs)
	var can_draw: bool = draw and water != "" and water_at_home(world, defs, home)
	var know = Lazy.l("res://sim/systems/knowledge.gd")
	for r in recipes:
		var want: float = float(n) * per_day * minf(1.0, float(r.keeps) / 24.0) - meal_food
		if want <= 0.0:
			return {}
		if int(held.get(String(r.item), 0)) < int(r.qty) or not know.can_make(defs, e, String(r.pid)):
			continue
		var rounds: int = mini(MEAL_MOST, ceili(want / (float(r.nut) * int(r.out_qty))))
		rounds = mini(rounds, int(held.get(String(r.item), 0)) / int(r.qty))
		var short := 0
		for x in r.extra:
			var have: int = int(held.get(String(x.item), 0)) / int(x.qty)
			if String(x.item) == water and can_draw:
				short = maxi(0, rounds * int(x.qty) - int(held.get(String(x.item), 0)))
			else:
				rounds = mini(rounds, have)
		if rounds <= 0:
			continue
		return {"pid": r.pid, "item": r.item, "qty": int(r.qty), "rounds": rounds, "out": r.out, "minutes": r.minutes, "station": COOK,
				"extra": r.extra, "rank": RANKED.find(COOK), "left": INF, "hours": float(rounds) * float(r.minutes) / 60.0, "press": 0.0,
				"meal": true, "draw": short}
	return {}


## Up to `rounds` of a meal job cooked at once, from the stores into the stores (water drawn first
## where the job may: through the ledger, as `draw_water` would). Returns the rounds done.
static func cook_meals(world, defs, e, store, j: Dictionary, rounds: int) -> int:
	rounds = mini(rounds, int(j.get("rounds", rounds)))   # (never past the day's want)
	if j.is_empty() or rounds <= 0:
		return 0
	var water := _water(defs)
	var draw: int = mini(int(j.get("draw", 0)), rounds * 2)
	if draw > 0 and water != "":
		Inventory.add(e.inventory, water, draw)
		world.ledger_change(water, draw)
	var done := dry(world, defs, e, store, j, rounds)
	if counting and done > 0:
		cooked[String(j.item)] = int(cooked.get(String(j.item), 0)) + done * int(j.qty)
	var left: int = Inventory.count(e.inventory, water) if draw > 0 else 0
	if left > 0:
		Places.put_away_from(world, defs, e, Places.home_area(world, e), e.inventory, water, left)
	return done


## The day step's and tier 3's cooking (Chronicle, before the day's eating): one of the household
## a day. Returns the hours it took.
static func meal_day(world, defs, e, home: Rect2i, store) -> float:
	var j := meal_job(world, defs, e, home, store, true)
	if j.is_empty():
		return 0.0
	return float(cook_meals(world, defs, e, store, j, int(j.rounds))) * float(j.minutes) / 60.0
