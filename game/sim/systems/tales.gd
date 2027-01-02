extends RefCounted
## Tall tales (0.96; playtest: "false rumours (ruin not there) and ore deposit rumours, less
## reliable (goldrush)").
##
## Once a day (Explore.rumours, from News.day) each village with people may have a tale going
## round, one a season, decided by a hash of the village and the season (no draw on world.rng):
##   a false site  FALSE_SITE_CHANCE: word of a ruin where there is none, told in the very words
##                 of a true site's news (kind `site`, `f` 1 on the piece, which nobody's words read)
##   ore           ORE_CHANCE: word of ore to be had (kind `ore`). ORE_TRUE of these are true (a
##                 deposit of ore outcrops within ORE_WITHIN of the village); the rest point at
##                 ground with no ore near it (`f` 1)
## The village's people learn it like any news, so it travels by every road news takes, true or not.
## Nobody can tell a false tale from a true one until someone goes and looks, unless they are good with
## people: 1.3 (social_information; the designer: "maybe high social skill can filter out false rumours
## and you get a toast saying so?"), whoever is told a false tale sees through it by a chance rising
## evenly with Social (`sees_through`: none at Social 0, SEE_THROUGH_BEST at the best; a hash of the
## tale and the hearer, no draw on world.rng). Seen through, they don't take it in, so they don't
## pass it on or go looking for it (a villager's prospector likewise); the player is told
## (`tale_seen_through`, toasted), and it is never noted or marked, and is remembered as found out
## (OUT). A true tale is never seen through.
##
## 1.7 (maps_stop_rumours; the designer: "Villagers don't pass me rumours if they can already see on the map that
## it isn't there?"): nor does anybody take in a false one about ground they know (`disproved`): in their village's
## daily reach, on its watchtower's maps, in squares of their own seen, or looked over by somebody they have heard
## found nothing. It is dropped by all who carried it when a map that shows the ground is posted, when they have been
## there, or when they hear it was looked into (`forget_disproved`). The player the same, by the land they have seen.
## Driven by: what each of them knows; nothing decides it but that. Over-optimised: paper, ink, and a mapper's days;
## and a village that knows all its land has no tales left to send anybody out on. Ties and cost: Maps' squares,
## Cartography (`shown`), News; one look for each false tale as it is told, and at each who lives by the tower a day.
##
## The player: a tale they carry is noted on the homestead's `ai.tales` ([x, y, kind, false] each),
## so the minimap marks it as it marks a site heard of. Once its spot has been seen (Explore's grid),
## a false one is found out: event `tale_false` (toasted), the tale dropped from the player's news;
## a true one simply leaves the list (the site or the ore is there to be seen; 0.96: a true ore tale's
## deposit is known to the player's home from then, Prospect.learn_deposit). Checked only after a
## step (Explore.look) and only while the list has anything in it.
##
## Ties and cost: built on news (pieces, travel, STANDING kinds) and Explore's grid and minimap
## marks; no new state but the list and two piece kinds; a hash a village a day.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

## 0.97 (the designer: "a lot of 'no sign of a ruin here' toasts despite being in the middle of the
## village"): a false tale found out is remembered on the homestead's `ai.tales_out` ("x,y,kind", the
## last OUT_MOST): villagers kept retelling it, it was noted again, its spot was seen already, and it
## was found out (and toasted) again at every telling, wherever the player stood.
const OUT := "tales_out"
const OUT_MOST := 64
const FALSE_SITE_CHANCE := 0.3
const ORE_CHANCE := 0.45
const ORE_TRUE := 0.35
const ORE_WITHIN := 160          # tiles: a true ore tale is of a deposit this near the village
const NEAR_MIN := 35             # a false tale's spot: this far from the village...
const NEAR_MAX := 95             # ...at most
const CLEAR_OF_SITES := 12       # a false site's spot is no nearer a real site than this
const CLEAR_OF_ORE := 10         # a false ore tale's spot has no ore within this
const TRIES := 12
const SEE_THROUGH_BEST := 0.6   # 1.3 (social_information): the chance a false tale is seen through when told, at the best Social (Social.knack 1); none at Social 0, evenly between
const FALSE_TYPES := ["ruin", "abandoned_farmstead", "hunters_lodge", "fallen_watchtower", "healers_hut", "cave"]
const KEY := "tales"

static var _ore_memo := {}


static func _season(world, defs) -> int:
	return Clock.day(world.time) / maxi(1, int(defs.config.calendar.season_days))


static func _hash(world, defs, place_id: String, what: String) -> int:
	return absi(("%s|%d|%s" % [place_id, _season(world, defs), what]).hash()) % 10000


## The ore deposits of the map: the middle tile of each run of ore-tagged ground (8-connected).
static func deposits(world, defs) -> Array:
	var map = world.map
	var key := "%s:%d:%d:%s" % [map.id, map.width, map.height, str(map.get("worked_sig")) if map.get("worked_sig") != null else ""]
	if _ore_memo.get("key", "") == key:
		return _ore_memo.list
	var kinds := PackedByteArray()
	for i in map.terrain_ids.size():
		kinds.append(1 if "ore" in defs.get_def("terrain", String(map.terrain_ids[i])).get("tags", []) else 0)
	var cells: PackedByteArray = map.cells
	var taken := {}
	var out := []
	for i in cells.size():
		if kinds[cells[i]] == 0 or taken.has(i):
			continue
		var run := []
		var todo := [i]
		taken[i] = true
		while not todo.is_empty():
			var j: int = todo.pop_back()
			var p := Vector2i(j % map.width, j / map.width)
			run.append(p)
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var q := p + Vector2i(dx, dy)
					if (dx != 0 or dy != 0) and map.in_bounds(q):
						var k: int = q.y * map.width + q.x
						if not taken.has(k) and kinds[cells[k]] != 0:
							taken[k] = true
							todo.append(k)
		run.sort()
		out.append(run[run.size() / 2])
	_ore_memo = {"key": key, "list": out}
	return out


## A spot for a false tale: walkable ground NEAR_MIN..NEAR_MAX from `c`, clear as `clear` says.
static func _spot(world, defs, c: Vector2i, seed_h: int, clear: Callable) -> Vector2i:
	for i in TRIES:
		var h := absi(("%d|%d" % [seed_h, i]).hash())
		var ang := float(h % 3600) / 3600.0 * TAU
		var d := NEAR_MIN + (h / 3600) % (NEAR_MAX - NEAR_MIN + 1)
		var p := c + Vector2i(roundi(cos(ang) * d), roundi(sin(ang) * d))
		if world.map.in_bounds(p) and world.map.walkable(p) and world.map.place_at(p).is_empty() and world.structure_at(p) == null and clear.call(p):
			return p
	return Vector2i(-1, -1)


## Today's tales (Explore.rumours): each village with people learns its tales of the season.
static func rumours(world, defs) -> void:
	Lazy.l("res://sim/systems/herd_tales.gd").rumours(world, defs)   # 1.6: and word of the feral herds
	var News = Lazy.l("res://sim/systems/news.gd")
	var Explore = Lazy.l("res://sim/systems/explore.gd")
	var site_at := []
	for s in Explore.sites(world, defs):
		site_at.append(Explore.centre(defs, s))
	var types := FALSE_TYPES.filter(func(t): return defs.has("structures", t))
	for k in world.map.places.size():
		if not Explore.told_tonight(world, k):
			continue
		var p: Dictionary = world.map.places[k]
		var id := String(p.id)
		var people: Array = News._members(world, id)
		if people.is_empty():
			continue
		var c: Vector2i = p.area.position + p.area.size / 2
		for it in tales_of(world, defs, id, c, site_at, types):
			for e in people:
				News.learn(world, e, it)


## The tales going round a village this season (zero, one, or two pieces). Pure: the same day
## gives the same pieces.
static func tales_of(world, defs, id: String, c: Vector2i, site_at: Array, types: Array) -> Array:
	var out := []
	var News = Lazy.l("res://sim/systems/news.gd")
	if not types.is_empty() and _hash(world, defs, id, "site") < int(FALSE_SITE_CHANCE * 10000):
		var h := _hash(world, defs, id, "site_at")
		var p := _spot(world, defs, c, h, func(q): return site_at.all(func(s): return (s - q).length() > CLEAR_OF_SITES))
		if p.x >= 0:
			out.append({"k": "site", "p": News._nearest_place(world, p), "t": world.time, "s": String(types[h % types.size()]), "x": p.x, "y": p.y, "f": 1})
	if _hash(world, defs, id, "ore") < int(ORE_CHANCE * 10000):
		var ore := deposits(world, defs)
		var near := ore.filter(func(q): return (q - c).length() <= ORE_WITHIN)
		var p := Vector2i(-1, -1)
		var false_one := true
		if not near.is_empty() and _hash(world, defs, id, "ore_true") < int(ORE_TRUE * 10000):
			p = near[_hash(world, defs, id, "ore_which") % near.size()]
			false_one = false
		else:
			p = _spot(world, defs, c, _hash(world, defs, id, "ore_at"), func(q): return ore.all(func(o): return (o - q).length() > CLEAR_OF_ORE))
		if p.x >= 0:
			var it := {"k": "ore", "p": News._nearest_place(world, p), "t": world.time, "x": p.x, "y": p.y}
			if false_one:
				it["f"] = 1
			out.append(it)
	return out


## After a step (Explore.look): the tales the player carries are noted; those whose spot has been
## seen are found true or false.
static func note(world, defs, pc) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or pc == null:
		return
	var list: Array = home.ai.get(KEY, [])
	var changed := false
	for it in pc.ai.get("news", []):
		var k := String(it.get("k", ""))
		if not (k == "ore" or (k == "site" and int(it.get("f", 0)) == 1)):
			continue
		var x := int(it.get("x", -1))
		var y := int(it.get("y", -1))
		if list.any(func(r): return int(r[0]) == x and int(r[1]) == y):
			continue
		if (home.ai.get(OUT, []) as Array).has("%d,%d,%s" % [x, y, k]):
			continue   # 0.97: found out already: retold, it isn't found out again (dropped from the news below)
		var Explore = Lazy.l("res://sim/systems/explore.gd")
		if Explore.seen(world, defs, Vector2i(x, y)) and k == "ore":
			continue   # ore you've seen the ground of already: nothing to wonder at
		list.append([x, y, k, int(it.get("f", 0)), String(it.get("s", ""))])
		changed = true
	var out: Array = home.ai.get(OUT, [])
	if not out.is_empty():
		var news: Array = pc.ai.get("news", [])
		var kept := news.filter(func(it): return not out.has("%d,%d,%s" % [int(it.get("x", -1)), int(it.get("y", -1)), String(it.get("k", ""))]))
		if kept.size() != news.size():
			pc.ai["news"] = kept
	if list.is_empty():
		return
	var Explore = Lazy.l("res://sim/systems/explore.gd")
	var keep := []
	for r in list:
		var at := Vector2i(int(r[0]), int(r[1]))
		if not Explore.seen(world, defs, at):
			keep.append(r)
			continue
		changed = true
		if int(r[3]) == 1:
			_found_out(world, defs, pc, r, not Lazy.l("res://sim/systems/explore_trip.gd").sent_to(world, pc, r))   # (1.7: their band is on its way to look: what it finds is told once, as it gets there)
		elif String(r[2]) == "ore":   # 0.96: a true one seen: home knows the deposit, so housemates can dig it (systems/prospect.gd)
			var Prospect = Lazy.l("res://sim/systems/prospect.gd")
			var ore: Vector2i = Prospect.ore_near(world, at)
			if ore.x >= 0:
				Prospect.learn_deposit(world, Lazy.l("res://sim/systems/places.gd").home_id(world, pc), ore)
	if changed:
		home.ai[KEY] = keep


## 1.7: whether what `e` knows says there is nothing where the false tale `it` has it. Never true of a true tale.
static func disproved(world, defs, e, it: Dictionary) -> bool:
	var k := String(it.get("k", ""))
	if int(it.get("f", 0)) != 1 or not k in ["site", "ore"]:
		return false
	var p := Vector2i(int(it.get("x", -1)), int(it.get("y", -1)))
	if e.id == world.pc:
		return Lazy.l("res://sim/systems/explore.gd").seen(world, defs, p)
	var M = Lazy.l("res://sim/systems/maps.gd")
	var home: String = Lazy.l("res://sim/systems/places.gd").home_id(world, e)
	if home != "":
		if Lazy.l("res://sim/systems/land.gd").reach_rect(world, home).has_point(p):
			return true
		var m: Dictionary = Lazy.l("res://sim/systems/cartography.gd").shown(world, defs, home)
		if not m.is_empty() and M.has_bit(m.bits, M.square_of(world.map, p)):
			return true
	if e.ai.has("seen16") and M.seen(world, defs, e, p):
		return true
	return e.ai.get("news", NO_OUT).any(func(n): return String(n.get("k", "")) == "trip" and String(n.get("s", "")) == "nothing" and int(n.get("x", -1)) == p.x and int(n.get("y", -1)) == p.y)


## 1.7: a villager's news without the false tales they know better than now. How many went.
static func forget_disproved(world, defs, e) -> int:
	var news: Array = e.ai.get("news", NO_OUT)
	if e.id == world.pc or not news.any(func(it): return int(it.get("f", 0)) == 1 and String(it.get("k", "")) in ["site", "ore"]):
		return 0
	var kept := news.filter(func(it): return not disproved(world, defs, e, it))
	if kept.size() != news.size():
		e.ai["news"] = kept
	return news.size() - kept.size()


## 1.7 (explore_rumours): a false tale of kind `k` at `at` looked into, nothing there: gone from the news of `folk`,
## and off the player's list and map when they are one of them (`told`: an event of its own says so to them).
static func looked_into(world, defs, folk: Array, at: Vector2i, k: String, told := true) -> void:
	for m in folk:
		if m.id == world.pc:
			drop_noted(world, at, k)
			_found_out(world, defs, m, [at.x, at.y, k, 1, ""], told)
			continue
		var news: Array = m.ai.get("news", NO_OUT)
		var kept := news.filter(func(it): return not (String(it.get("k", "")) == k and int(it.get("x", -1)) == at.x and int(it.get("y", -1)) == at.y))
		if kept.size() != news.size():
			m.ai["news"] = kept


static func drop_noted(world, at: Vector2i, k: String) -> void:
	var home = world.entities.get(world.homestead)
	if home != null and home.ai.has(KEY):
		home.ai[KEY] = home.ai[KEY].filter(func(r): return not (int(r[0]) == at.x and int(r[1]) == at.y and String(r[2]) == k))


## 1.3 (social_information): the chance `e` sees through a false tale when told it.
static func see_through_chance(defs, e) -> float:
	return SEE_THROUGH_BEST * Lazy.l("res://sim/systems/social.gd").knack(defs, e)


## Whether a false tale `it` ("site" or "ore" with `f` 1), new to `e`, is seen through as they are told
## it by `by` (-1: it's going round their own village). Only News.learn asks, and only of a false tale
## new to them. The player: one found out or seen through already is not taken in again, without a
## word; one seen through now is recorded (`tale_seen_through`, toasted) and remembered in OUT. A
## hash of the tale and the hearer decides it, so the same tale told again gets the same answer
## (until their Social grows). Cost: a hash, for a false tale new to its hearer.
static func sees_through(world, defs, e, it: Dictionary, by: int) -> bool:
	var k := String(it.get("k", ""))
	var x := int(it.get("x", -1))
	var y := int(it.get("y", -1))
	var home = world.entities.get(world.homestead) if e.id == world.pc else null
	if home != null and (home.ai.get(OUT, NO_OUT) as Array).has("%d,%d,%s" % [x, y, k]):
		return true   # (found out already: Tales.note would drop it at the next step anyway)
	var chance := see_through_chance(defs, e)
	if chance <= 0.0:
		return false
	if absi(("%s|%d|see" % [String(it.get("id", "%s|%d|%d" % [k, x, y])), e.id]).hash()) % 10000 >= int(chance * 10000.0):
		return false
	if home != null:
		var what := "ore" if k == "ore" else String(defs.get_def("structures", String(it.get("s", ""))).get("told_as", "an old ruin")) if defs.has("structures", String(it.get("s", ""))) else "an old ruin"
		world.record("tale_seen_through", [e.id, by] if by >= 0 else [e.id], {"what": what, "x": x, "y": y})
		var out: Array = home.ai.get(OUT, NO_OUT).duplicate()
		out.append("%d,%d,%s" % [x, y, k])
		home.ai[OUT] = out.slice(maxi(0, out.size() - OUT_MOST))
	return true


const NO_OUT := []


## The tales noted and not yet looked into ([x, y, kind, false, site type]).
static func unseen(world) -> Array:
	var home = world.entities.get(world.homestead)
	return home.ai.get(KEY, []) if home != null else []


static func _found_out(world, defs, pc, r: Array, told := true) -> void:
	var what := "ore" if String(r[2]) == "ore" else String(defs.get_def("structures", String(r[4])).get("told_as", "an old ruin")) if defs.has("structures", String(r[4])) else "an old ruin"
	if told:
		world.record("tale_false", [pc.id], {"what": what, "x": int(r[0]), "y": int(r[1])})
	var home = world.entities.get(world.homestead)
	if home != null:   # 0.97: remembered, so the tale retold isn't found out (and toasted) again and again
		var out: Array = home.ai.get(OUT, []).duplicate()
		var gone := "%d,%d,%s" % [int(r[0]), int(r[1]), String(r[2])]
		if not out.has(gone):
			out.append(gone)
		home.ai[OUT] = out.slice(maxi(0, out.size() - OUT_MOST))
	var news: Array = pc.ai.get("news", [])
	pc.ai["news"] = news.filter(func(it): return not (int(it.get("x", -2)) == int(r[0]) and int(it.get("y", -2)) == int(r[1]) and String(it.get("k", "")) == String(r[2])))
