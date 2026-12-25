extends RefCounted
## 0.50: abundance decays (playtest: "50 days of food for a million people and what I do is
## inconsequential"). Big stores draw mice and damp. Once a day (Sim's day change, and the day
## step of a skip), for every store with food in it (a hut's, a storehouse, a granary, a cellar,
## a pile on the ground; not a nest), as a continuous function of how much is kept, how long and
## how (config `vermin`, data/config/plague.json):
##
## * **The draw**: what its home keeps beyond need. With D days of food a head in all its stores,
##   E = D - `free_days` draws E / (E + `half_at_days`) of the mice it could
##   (a store at no home: its own food, for one).
## * **The mice** (`mice` on the store, per mille, carried by the codec): they go toward
##   1000 x the draw x the store's own `vermin` (data: a hut 1, a storehouse 0.8, a stone house 0.7,
##   a cellar 0.5, a stone storehouse 0.4, a granary 0.3, a stone granary 0.1, a pile 1.5) x the
##   season (`season`: they come in for autumn and winter) x the cats at home (each grown kept
##   cat: x(1 - its `mouser`)), `rise` of the way up a day, `fall` of the way down. So a store
##   kept full for a long time fills with mice; one eaten down each spring clears.
## * **The loss**: each food stack loses `loss` x mice/1000 x the store's `vermin` of itself a day
##   (whole ones, the rest a chance by world.rng), through the ledger; event `vermin` per home a
##   day {place, lost {item: qty}}. A store held by a Keep spell loses nothing that day.
## * **A stray cat comes** to a home that keeps none, a day's chance `cat_comes` x its worst
##   store's mice/1000: nobody's (Feral's kind of animal, its ground the home's edge), and gone
##   after `cat_leaves_days` if nobody takes it in (Livestock.claim_strays for villagers; the
##   player tames it, `tame_cat`). Event `cat_came` {place}.
##
## A small homestead hardly notices; a village that hoards eventually gets bitten. What to do:
## eat it down, keep less than a long way ahead, build a granary or stone stores, keep a cat.

const Clock := preload("res://sim/core/clock.gd")
const Prof := preload("res://sim/core/prof.gd")   # (tools only: a bool test when off)
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const CAT := "cat"
const NONE := {}


## How open a store is to the mice: its `vermin` (1 if the data says nothing; 0 for no storage).
static func openness(defs, s: Dictionary) -> float:
	var st: Dictionary = defs.get_def("structures", s.type).get("storage", NONE)
	if st.is_empty() or bool(defs.get_def("structures", s.type).get("nest", false)):
		return 0.0
	return float(st.get("vermin", 1.0))


## Food a store holds for the mice (nutrition, seed counted as a portion each).
static func food_in(defs, s: Dictionary) -> float:
	var per: Dictionary = Places.item_property(defs, "nutrition")
	var n := 0.0
	for st in s.get("storage", []):
		n += float(per.get(st.item, 0.0)) * int(st.qty) if float(per.get(st.item, 0.0)) > 0.0 else (float(st.qty) if _seed(defs, String(st.item)) else 0.0)
	return n


static func _seed(defs, item: String) -> bool:
	return "seed" in defs.get_def("items", item).get("tags", [])


static func _eaten(defs, item: String) -> bool:
	return float(Places.item_property(defs, "nutrition").get(item, 0.0)) > 0.0 or _seed(defs, item)


## x on the mice's growth from the grown cats kept at a home (1 with none).
static func cats_mult(world, defs, place_id: String) -> float:
	var m := 1.0
	if place_id == "" or not world.place_ids.has(place_id):
		return m
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	for a in Livestock.owned(world, place_id):
		var mouser := float(Livestock.block(defs, a).get("mouser", 0.0))
		if mouser > 0.0 and a.alive and not Livestock.young(world, a):
			m *= 1.0 - mouser
	return m


## What a store draws now: the mice it is heading for (per mille). `days`: the days of food a
## head its home keeps; what is beyond `free_days` of it draws: over / (over + half_at_days)).
static func target(world, defs, s: Dictionary, cats: float, days: float) -> float:
	var cfg: Dictionary = defs.config.vermin
	var over: float = maxf(0.0, days - float(cfg.free_days))   # 0.50: what is kept beyond need (a season or so a head draws none)
	var draw: float = over / (over + float(cfg.half_at_days)) if over > 0.0 else 0.0
	var season := Clock.season(world.time, defs.config.calendar)
	return clampf(1000.0 * draw * openness(defs, s) * float(cfg.season.get(season, 1.0)) * cats, 0.0, 1000.0)


## A day's loss a store is suffering, as a share of its food (for the screen).
static func loss_share(defs, s: Dictionary) -> float:
	return float(defs.config.vermin.loss) * float(s.get("mice", 0)) / 1000.0 * openness(defs, s)


static func day(world, defs) -> void:
	var cfg: Dictionary = defs.config.vermin
	var pt := Prof.t()
	var place_of := {}   # store id -> the map place it is at (by area, the first), for the cats and the event
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own stores only)
	for p in world.map.places:
		for s in Places.in_area(world, p.area):
			if s.has("storage") and not place_of.has(int(s.id)):
				place_of[int(s.id)] = String(p.id)
	pt = Prof.lap("vermin place_of", pt)
	var cats := {}
	var lost := {}       # place -> {item: qty}
	var worst := {}      # place -> the most mice in a store there
	var per_day: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
	var days := {}       # place -> the days of food a head in all its stores (the draw goes by what's kept beyond need)
	for s in world.structures:
		if s.has("storage") and place_of.has(int(s.id)) and Night.mine_place(String(place_of[int(s.id)])) and openness(defs, s) > 0.0:
			var pid: String = place_of[int(s.id)]
			days[pid] = float(days.get(pid, 0.0)) + food_in(defs, s)
	for pid in days.keys():
		days[pid] = float(days[pid]) / (per_day * float(maxi(1, Places.members(world, pid).size())))
	pt = Prof.lap("vermin days", pt)
	for s in world.structures:
		if not s.has("storage") or openness(defs, s) <= 0.0:
			continue
		var pid: String = place_of.get(int(s.id), "")
		if not Night.mine_place(pid):
			continue
		if not cats.has(pid):
			cats[pid] = cats_mult(world, defs, pid)
		var mice := float(s.get("mice", 0))
		var t := target(world, defs, s, float(cats[pid]), float(days[pid]) if pid != "" else food_in(defs, s) / per_day)
		mice += (t - mice) * (float(cfg.rise) if t > mice else float(cfg.fall))
		var m := clampi(roundi(mice), 0, 1000)
		if m == 0:
			s.erase("mice")
		else:
			s["mice"] = m
		if pid != "":
			worst[pid] = maxi(int(worst.get(pid, 0)), m)
		if m == 0 or world.time < int(s.get("keep_until", 0)):
			continue
		var share := loss_share(defs, s)
		var i: int = s.storage.size() - 1
		while i >= 0:
			var st: Dictionary = s.storage[i]
			if _eaten(defs, String(st.item)):
				var want: float = float(st.qty) * share
				var n := int(floor(want))
				if world.rng.randf() < want - float(n):
					n += 1
				n = mini(n, int(st.qty))
				if n > 0:
					st.qty = int(st.qty) - n
					world.ledger_change(String(st.item), -n)
					var key := pid if pid != "" else "s:%d" % int(s.id)
					if not lost.has(key):
						lost[key] = {}
					lost[key][st.item] = int(lost[key].get(st.item, 0)) + n
					if int(st.qty) <= 0:
						s.storage.remove_at(i)
			i -= 1
	pt = Prof.lap("vermin stores", pt)
	var keys := lost.keys()
	keys.sort()
	for k in keys:
		world.record("vermin", [], {"place": k, "lost": lost[k]}, false)
	_cats(world, defs, worst, cats)
	pt = Prof.lap("vermin cats", pt)


## A stray cat comes to a home whose stores are thick with mice; one nobody has taken in goes.
static func _cats(world, defs, worst: Dictionary, cats: Dictionary) -> void:
	if not defs.has("animals", CAT):
		return
	var cfg: Dictionary = defs.config.vermin
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	var Animals = Lazy.l("res://sim/systems/animals.gd")
	var strays := {}
	for id in world.entity_ids():
		var a = world.entities[id]
		if a.kind == "animal" and a.alive and a.ai.has("stray_at"):
			if int(a.owner) >= 0 or not a.ai.has("range"):
				a.ai.erase("stray_at")   # taken in (Livestock._lead_away leaves an owner)
				a.ai.erase("stray_until")
				continue
			if world.time >= int(a.ai.get("stray_until", 0)):
				world.record("cat_left", [a.id], {"place": String(a.ai.stray_at)}, false)
				Animals.remove(world, a)
				continue
			strays[String(a.ai.stray_at)] = true
	var places: Array = worst.keys()
	places.sort()
	for pid in places:
		if strays.has(pid) or float(cats.get(pid, 1.0)) < 1.0 or int(worst[pid]) <= 0:
			continue
		if not Livestock._lived_in(world, pid):
			continue
		if world.rng.randf() >= float(cfg.cat_comes) * float(worst[pid]) / 1000.0:
			continue
		var area: Rect2i = Places.area(world, pid)
		var spot: Vector2i = Livestock._open_tile(world, area)
		if spot.x < 0:
			continue
		var Feral = Lazy.l("res://sim/systems/feral.gd")
		var c = Feral._feral_at(world, defs, CAT, spot, spot, -1)
		c.name = "Stray cat"
		c.ai["stray_at"] = pid
		c.ai["stray_until"] = world.time + int(cfg.cat_leaves_days) * Clock.DAY
		world.record("cat_came", [c.id], {"place": pid}, pid == Places.home_id(world, world.pc_entity()))
