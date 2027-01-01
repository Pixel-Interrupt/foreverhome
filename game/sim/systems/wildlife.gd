extends RefCounted
## 0.57: rabbits and deer as a living number on the land (playtest: "Rabbits and deer should breed
## and eat crops, berries, young trees and young berry bushes. Hunt them to zero and you get
## better foraging but no meat. Do zero hunting and they try to eat all your crops. Seems
## realistic.") It must not cost an animal a tick, so the herds are not animals: they are a number
## on each square of the land (Land's squares, `cell` tiles), and the rabbits and deer you meet are
## drawn from it (Animals.spawn_pack thins a pack by the numbers where it would appear).
##
## A kind's square can carry K = `per_tile` x its ground (the walkable tiles on or beside each of
## its `tags`, the map's spot mask: Land.tiles). Left alone it sits at K: nothing is stored for a
## square at K, so the untouched wilds cost nothing. A square's number n is kept only once something
## takes from it, as [hundredths, day] on the homestead entity's `ai.wild` {kind: {cell: [n, day]}};
## read, it is grown on from that day to today, a day at a time (logistic, `grow_per_day`, plus
## `drift_per_day` x K wandering in from round about, so a square hunted empty fills again
## slowly), and forgotten once within a hundredth of K. Whole numbers; no format change.
##
## Taking: each round of a process in a kind's `hunted_by` (snaring small game: every tier, through
## Land.draw) takes `per_round` from the square it was worked in; each one killed in a fight
## (Combat.drops) takes one.
##
## What they do, all continuous in s = n / K (the kinds together, by how much each `eats`):
##  - meat: a round of a `hunted_by` process yields x s of the kind (Land._mult): no rabbits, no meat;
##  - foraging (`forage.processes`: berries, mushrooms, roots): x (1 + forage.most x (1 - s)): hunted
##    out, the berries and the young shoots are left for you;
##  - crops: each growing field takes `crops.per_day` x s x 1000 a day into `crop.grazed` (permille,
##    Farming's harvest x (1 - grazed / 1000)); in a settled place (inside a village's area) x
##    `settled`: people and dogs about;
##  - young plantings (young trees and bushes): a day's chance `plantings.per_day` x s (x `settled`)
##    of being eaten to the ground (Saplings' `planting_died`, why "browsed").
## `Wildlife.day` (the night's strain-and-saplings minute; Sim's old turn; Chronicle.day) does the
## crops and plantings: one pass over the structures a day.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Land := preload("res://sim/systems/land.gd")

const KEY := "wild"
const NONE := {}
const MOST_DAYS := 120   # grown on at most this many days at a read (then it is near K anyway)


static func cfg(defs) -> Dictionary:
	return defs.config.get("wildlife", NONE)


static func _Land():
	return Land


static var _kinds_of = null   # 0.57 (perf057): the definitions `_kinds` was sorted for
static var _kinds: Array = []

static func kinds(defs) -> Array:
	if _kinds_of != defs:   # (sorted once, not every square of every reading: Land._mult asks per square)
		_kinds_of = defs
		var ks: Array = cfg(defs).get("kinds", NONE).keys()
		ks.sort()
		_kinds = ks
	return _kinds


## What a kind's square can carry.
static func carry(world, defs, kind: String, cell: int) -> float:
	var k: Dictionary = cfg(defs).get("kinds", NONE).get(kind, NONE)
	if k.is_empty():
		return 0.0
	var ground := 0
	for tag in k.get("tags", []):
		ground += _Land().tiles(world, defs, String(tag), cell)
	return float(k.per_tile) * float(ground)


static func _book(world) -> Dictionary:
	var home = world.entities.get(world.homestead)
	if home == null:
		return {}
	if not home.ai.has(KEY):
		home.ai[KEY] = {}
	return home.ai[KEY]


## How many of a kind a square has now.
static func number(world, defs, kind: String, cell: int) -> float:
	return _number(world, defs, kind, cell, carry(world, defs, kind, cell))


## `number` with the square's carrying already worked out (`browse` and `share` have it).
static func _number(world, defs, kind: String, cell: int, kk: float) -> float:
	if kk <= 0.0:
		return 0.0
	var home = world.entities.get(world.homestead)
	if home == null:
		return kk
	var got = home.ai.get(KEY, NONE).get(kind, NONE).get(str(cell))
	if got == null:
		return kk
	return _grown(defs, kind, float(got[0]) / 100.0, kk, Clock.day(world.time) - int(got[1]))


static func _grown(defs, kind: String, n: float, kk: float, days: int) -> float:
	var k: Dictionary = cfg(defs).kinds[kind]
	var r := float(k.grow_per_day)
	var drift := float(k.get("drift_per_day", 0.0)) * kk
	for i in mini(days, MOST_DAYS):
		n = minf(kk, n + r * n * (1.0 - n / kk) + drift)
		if n >= kk * 0.99:
			return kk
	return n


static func _put(world, defs, kind: String, cell: int, n: float) -> void:
	var book := _book(world)
	if not book.has(kind):
		book[kind] = {}
	var kk := carry(world, defs, kind, cell)
	if n >= kk * 0.99:
		book[kind].erase(str(cell))
	else:
		book[kind][str(cell)] = [maxi(0, roundi(n * 100.0)), Clock.day(world.time)]
	Land._rev += 1   # (the land's memo of yields reads these)


## `n` of a kind taken from a square (a hunt, a kill). 1.6 (dead_game): by whose village (`home`) and
## whom (`who`), for the tally of what is taken past what breeds back (Restless.took): a beast `seen`
## to fall counts whole, a round's taking for no more than was there.
static func take(world, defs, kind: String, cell: int, n: float, home := "", who := -1, seen := false) -> void:
	if n <= 0.0 or carry(world, defs, kind, cell) <= 0.0:
		return
	var had := number(world, defs, kind, cell)
	_put(world, defs, kind, cell, maxf(0.0, had - n))
	if home != "":
		Lazy.l("res://sim/systems/restless.gd").took(world, defs, home, kind, cell, n if seen else minf(n, had), who)


## The share of a kind a square holds (n / K; 0 where it has no ground for it). 1.6 (game_shuns_scars,
## soot_and_noise): less those keeping away from dug-out ground and a working smelter there. The number
## itself is as it was: they are back when the land is quiet.
static func share(world, defs, kind: String, cell: int) -> float:
	var kk := carry(world, defs, kind, cell)
	return _number(world, defs, kind, cell, kk) / kk * (1.0 - Lazy.l("res://sim/systems/imprint.gd").shuns(world, defs, cell)) if kk > 0.0 else 0.0


## The kinds together, by how much each eats: 1 at their full numbers, 0 hunted out (or no ground).
static func browse(world, defs, cell: int) -> float:
	var num := 0.0
	var den := 0.0
	for kind in kinds(defs):
		var kk := carry(world, defs, kind, cell)
		if kk <= 0.0:
			continue
		var e := float(cfg(defs).kinds[kind].get("eats", 1.0))
		num += e * _number(world, defs, kind, cell, kk) / kk
		den += e
	return num / den if den > 0.0 else 0.0


# --- what they do -------------------------------------------------------------------------

## A gathering's yield on a square x this: meat by how many are left of the kind it hunts;
## foraging the more for fewer of them. 1 for anything else.
static func yield_mult(world, defs, pid: String, cell: int) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 1.0
	for kind in kinds(defs):
		if pid in c.kinds[kind].get("hunted_by", []):
			return share(world, defs, kind, cell)
	if pid in c.get("forage", NONE).get("processes", []):
		return 1.0 + float(c.forage.most) * (1.0 - minf(1.0, browse(world, defs, cell)))
	return 1.0


## A round of `pid` worked on a square (Land.draw): the game snared there is gone.
static func drawn(world, defs, pid: String, cell: int, rounds: float, home := "", who := -1) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	for kind in kinds(defs):
		var k: Dictionary = c.kinds[kind]
		if pid in k.get("hunted_by", []):
			take(world, defs, kind, cell, rounds * float(k.get("per_round", 1.0)), home, who)


## One killed (Combat.drops): one fewer where it fell.
static func killed(world, defs, e, home := "", who := -1) -> void:
	if e == null or e.pos == null or e.ai.has("restless") or not cfg(defs).get("kinds", NONE).has(String(e.animal)):
		return
	take(world, defs, String(e.animal), _Land().cell_of(world, defs, e.pos), 1.0, home, who, true)


## A pack about to be set down at `spot` (Animals.spawn_pack): `n` thinned by the numbers there,
## the fraction by the world's chance (no draw where the land is full, so an untouched world
## runs as before). Returns how many come.
static func thin(world, defs, aid: String, spot: Vector2i, n: int) -> int:
	if n <= 0:
		return n
	var cell: int = _Land().cell_of(world, defs, spot)
	var s := 1.0
	if cfg(defs).get("kinds", NONE).has(aid):
		s = share(world, defs, aid, cell)
	elif not bool(defs.get_def("animals", aid).get("hostile", false)):
		s = 1.0 - Lazy.l("res://sim/systems/imprint.gd").shuns(world, defs, cell)   # 1.6: boar and the like keep off dug ground too (not wolves: they come for people)
	if s >= 1.0:
		return n
	var x := float(n) * s
	var m := int(floor(x))
	if world.rng.randf() < x - float(m):
		m += 1
	return m


## The day: growing crops grazed, young plantings browsed, by the numbers about them.
static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var crop_rate := float(c.get("crops", NONE).get("per_day", 0.0))
	var plant_rate := float(c.get("plantings", NONE).get("per_day", 0.0))
	var season: String = Clock.season(world.time, defs.config.calendar)
	if not season in c.get("seasons", []):
		return
	var gone := []
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", String(s.type))
		var crop = s.get("crop")
		var growing: bool = crop is Dictionary and not crop.is_empty() and String(crop.get("failed", "")) == "" and Farming.stage(defs, s) != "ripe"
		if not growing and (not d.has("grows") or s.has("wild")):   # (0.95: a wild young bush is left to the frost)
			continue
		var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
		var b := browse(world, defs, _Land().cell_of(world, defs, at))
		if b <= 0.0:
			continue
		if not world.map.place_at(at).is_empty():
			b *= float(c.get("settled", 1.0))
		if growing:
			crop["grazed"] = mini(1000, int(crop.get("grazed", 0)) + roundi(1000.0 * crop_rate * b))
		elif d.has("grows"):
			var roll: float = world.rng.randf()
			if roll < plant_rate * b and not _browser_due(world, defs, s, at, roll / (plant_rate * b)):
				gone.append(s)
	for s in gone:
		_browsed(world, s, "")
	if not gone.is_empty():
		world.index_structures(defs)


## A young planting eaten to the ground (`kind`: the beast seen at it, "" for the numbers alone).
static func _browsed(world, s: Dictionary, kind: String) -> void:
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var by: int = int(s.get("by", -1))
	world.structures.erase(s)
	var data := {"type": String(s.type), "x": at.x, "y": at.y, "why": "browsed", "by": by}
	if kind != "":
		data["animal"] = kind
	world.record("planting_died", [by] if world.entities.has(by) else [], data)


# --- 0.94: a browser you can see, and chase off ---------------------------------------------------
# The designer (2026-12-19): "saplings vanish with no animal near. Make a real rabbit or deer come and
# browse, so I can chase it off; walking near it scares it away. The damage happens only if it gets
# to stay and eat." When the day's roll takes a young planting within the player's bubble (`day`,
# the same draw: nothing more is drawn for one that isn't taken), it is not lost then: a browser is
# due (`browsers` on the homestead entity: [{s: the planting, k: rabbit or deer, by the kinds' shares
# of the same roll, at: the time, e: the beast once come}]) at dawn or at dusk (0.94: `plantings.
# browser` at_hour or dusk_hour, one or the other by a hash of the planting and the day, spread
# over over_hours by the roll; a browser keeps awake for it, Slumber.due). At its hour (`browsers_hour`, after the hour's
# spawning) a real one of the kind comes into the world from_tiles off (out of the player's view if
# the ground allows: Animals' own rule for a beast appearing) and makes for it (Animals._think: a
# browser's going, after the prey's bolting). Beside it eats_hours (counted at the hour), the
# planting is eaten to the ground (`planting_died`, why "browsed", with the beast); anyone walking
# near startles it off as any rabbit or deer (Animals._nearest_person: villagers too) and the
# planting is spared, as it is if the beast is killed. Out of the bubble, or late_hours overdue (a
# skip), or with nowhere for it to come from, the planting is lost as before; a beast that can't get
# there in gives_up_hours goes about its business. Event `browser_came` [beast] {type, x, y, by,
# animal} for the player's own (a toast).
# Ties and cost: Wildlife's numbers and its one day's draw (no new draws but the beast's own life);
# Animals' spawning, purge, going and startling; Saplings' plantings. Nothing an hour while the
# list is empty (the usual case); a browser's minute is a path to its planting.
const BROWSERS := "browsers"
const BROWSE := "browse"         # on the beast: the planting's id
const BROWSE_AT := "browse_at"   # and where it stands [x, y]
const NO_LIST := []


static func _bc(defs) -> Dictionary:
	return cfg(defs).get("plantings", NONE).get("browser", NONE)


static func _in_bubble(world, defs, at: Vector2i) -> bool:
	var pc = world.pc_entity()
	return not world.skipping and pc != null and pc.alive and pc.pos != null \
			and Lazy.l("res://sim/systems/combat.gd").dist(at, pc.pos) <= int(defs.config.tiers.bubble_radius)


static func _browser_due(world, defs, s: Dictionary, at: Vector2i, frac: float) -> bool:
	var bc := _bc(defs)
	var home = world.entities.get(world.homestead)
	if bc.is_empty() or home == null or not _in_bubble(world, defs, at):
		return false
	var list: Array = home.ai.get(BROWSERS, [])
	for x in list:
		if int(x.s) == int(s.id):
			return true   # (one is coming already)
	var kind := _kind_by_share(world, defs, _Land().cell_of(world, defs, at), frac)
	if kind == "" or not defs.has("animals", kind):
		return false
	var due: int = world.time - world.time % Clock.DAY + browser_hour(bc, int(s.id), world.time) * Clock.HOUR \
			+ int(floor(fmod(frac * 7.0, 1.0) * float(bc.over_hours) * 60.0)) * Clock.MINUTE
	if due < world.time:
		due += Clock.DAY
	list.append({"s": int(s.id), "k": kind, "at": due, "e": -1})
	home.ai[BROWSERS] = list
	return true


## 0.94 (the designer: "browsers come at dawn or at dusk", so the player is likelier to be about):
## the hour a planting's browser sets out from, at_hour (dawn) or dusk_hour, one or the other by a
## hash of the planting and the day (no draw: the world's rng is as it was).
static func browser_hour(bc: Dictionary, s_id: int, t: int) -> int:
	if bc.has("dusk_hour") and posmod(hash([s_id, t / Clock.DAY, "browser"]), 2) == 1:
		return int(bc.dusk_hour)
	return int(bc.get("at_hour", 6))


## Of the kinds about a square, the one whose share of the eating `frac` (0..1) falls in.
static func _kind_by_share(world, defs, cell: int, frac: float) -> String:
	var parts := []
	var sum := 0.0
	for kind in kinds(defs):
		var kk := carry(world, defs, kind, cell)
		if kk <= 0.0:
			continue
		var v := float(cfg(defs).kinds[kind].get("eats", 1.0)) * _number(world, defs, kind, cell, kk) / kk
		if v > 0.0:
			parts.append([String(kind), v])
			sum += v
	var acc := 0.0
	for pr in parts:
		acc += float(pr[1]) / sum
		if frac < acc:
			return String(pr[0])
	return String(parts[-1][0]) if not parts.is_empty() else ""


## The hour (Sim's, after the animals' spawning; Animals.hour_tick): browsers come, eat, or are gone.
static func browsers_hour(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	var list: Array = home.ai.get(BROWSERS, NO_LIST)
	if list.is_empty():
		return
	var bc := _bc(defs)
	var Animals = Lazy.l("res://sim/systems/animals.gd")
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	var keep := []
	var lost := []
	for x in list:
		var s = null
		for st in world.structures:
			if int(st.id) == int(x.s):
				s = st
				break
		var e = world.entities.get(int(x.e)) if int(x.e) >= 0 else null
		if s == null:   # (grown, died, or dug up meanwhile)
			if e != null:
				e.ai.erase(BROWSE)
				e.ai.erase(BROWSE_AT)
			continue
		var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if int(x.e) < 0:
			if world.time < int(x.at):
				keep.append(x)
				continue
			var spot := Vector2i(-1, -1)
			if world.time - int(x.at) <= int(bc.get("late_hours", 8)) * Clock.HOUR and _in_bubble(world, defs, at):
				spot = _browser_spot(world, defs, at, int(bc.get("from_tiles", 7)))
			if spot.x < 0:
				lost.append([s, String(x.k)])   # (away, a skip, or nowhere for it to come from: as before)
				continue
			var a = Animals.spawn_at(world, defs, String(x.k), spot)
			a.ai[BROWSE] = int(s.id)
			a.ai[BROWSE_AT] = [at.x, at.y]
			x["e"] = int(a.id)
			x["since"] = world.time
			world.record("browser_came", [int(a.id)], {"type": String(s.type), "x": at.x, "y": at.y, "by": int(s.get("by", -1)), "animal": String(x.k)})   # (said to the player for theirs or one about home: main's _mine)
			keep.append(x)
			continue
		if e == null:   # (gone from the story: purged with the player far off, it ate unseen; else it wandered away)
			if not _in_bubble(world, defs, at):
				lost.append([s, String(x.k)])
			continue
		if not e.alive or not e.ai.has(BROWSE):   # killed, or startled off: the planting is spared
			e.ai.erase(BROWSE)
			e.ai.erase(BROWSE_AT)
			continue
		if Combat.dist(e.pos, at) <= 1:
			if not x.has("eat"):
				x["eat"] = world.time
			elif world.time - int(x.eat) >= int(float(bc.get("eats_hours", 2)) * Clock.HOUR):
				lost.append([s, String(x.k)])
				e.ai.erase(BROWSE)
				e.ai.erase(BROWSE_AT)
				continue
		else:
			x.erase("eat")
			if world.time - int(x.get("since", world.time)) >= int(bc.get("gives_up_hours", 10)) * Clock.HOUR:
				e.ai.erase(BROWSE)
				e.ai.erase(BROWSE_AT)
				continue
		keep.append(x)
	if keep.is_empty():
		home.ai.erase(BROWSERS)
	else:
		home.ai[BROWSERS] = keep
	for l in lost:
		_browsed(world, l[0], String(l[1]))
	if not lost.is_empty():
		world.index_structures(defs)


## Where a browser comes in: `n` to n + 4 tiles from `at`, on open ground, out of the player's view
## if any such (Animals.UNSEEN_DX/DY), the nearest first, in a fixed order (no draw). (-1, -1) for none.
static func _browser_spot(world, defs, at: Vector2i, n: int) -> Vector2i:
	var Animals = Lazy.l("res://sim/systems/animals.gd")
	var pc = world.pc_entity()
	var seen_spot := Vector2i(-1, -1)
	for r in range(n, n + 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := at + Vector2i(dx, dy)
				if not world.map.in_bounds(p) or not world.map.walkable(p) or world.structure_at(p) != null:
					continue
				if pc != null and pc.pos != null and absi(p.x - pc.pos.x) <= Animals.UNSEEN_DX and absi(p.y - pc.pos.y) <= Animals.UNSEEN_DY:
					if seen_spot.x < 0:
						seen_spot = p
					continue
				return p
	return seen_spot


## Words for the inspector and the almanac: "Rabbits about: plenty / some / few / none."
static func words(world, defs, p: Vector2i) -> String:
	var cell: int = _Land().cell_of(world, defs, p)
	var bits := PackedStringArray()
	for kind in kinds(defs):
		var kk := carry(world, defs, kind, cell)
		if kk <= 0.0:
			continue
		var s := share(world, defs, kind, cell)
		var w := "plenty" if s >= 0.75 else ("some" if s >= 0.4 else ("few" if s > 0.05 else "none"))
		bits.append("%s %s" % [String(defs.get_def("animals", kind).get("plural", String(defs.get_def("animals", kind).label) + "s")).to_lower(), w])
	return ("Game about: " + ", ".join(bits) + ".") if not bits.is_empty() else ""
