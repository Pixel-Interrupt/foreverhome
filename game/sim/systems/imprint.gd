extends RefCounted
## 1.6 (land_shows_kind, soot_and_noise, game_shuns_scars, pits_foul_water; the designer, 2026-12-28:
## "Behaviour in keeping with the village's drive/kind... should reinforce the aesthetic of that kind";
## 2026-12-30, of pits: "1 and 2, skip 3"): what people do on the land marks it. Nothing here asks what
## kind a village is, only what was sung, dug, smelted, grazed, and hauled there, by anyone.
##
##  - **Singing** (`on_song`, from Oaksong.paid, the one path every song's price takes): the rest a song
##    took is remembered by the land it was sung in (a place entity's `ai.sung`), half gone in SUNG_HALF
##    days. `sung` is how sung-over that is, 0..1. Wilding looks a sung place's squares over oftener, and
##    its woods creep up to SUNG_RATE a year, between the huts too, where `leaves` lets them: never on or
##    beside a building, a field, or a pen, nor on a path, the ways the village walks (Paths.network), its
##    green, or a burial ground.
##  - **Digging and smelting** (`_read`): the dug-out tiles standing (Spoil's list) and the smelters that
##    have been burning (`soot` on the structure, `burn` and `day`) weigh on the land's squares about them,
##    less the further off. In those squares game keeps away (`shuns`: Wildlife.share, so snares, the
##    hunt, the packs that come, and every tier's yields alike; a beast walking about turns back:
##    `turns_back`), paths and bare ground stay brown longer (`grime`), and there are fewer fish for the
##    muck off dug ground (`fouls`: Land's yield of water).
##  - **Herding** (`turf`): what the beasts in a pen eat (Pens' units) is so much ground about it grazed
##    short, which young trees can't get into; more beasts than the pen's room and it is bare in patches.
##  - **Trade** (`tread`, `trip`): the road is worn by whoever walks it out of sight as it is in sight, a
##    journey's feet and its load, and the verges of a way much used too: a trail comes to be two and three
##    tiles across. Everyone finds their way alike, so raiders come by it too.
##
## Driven by: nothing of its own. People sing for gear and lights and stumps healed, dig for stone, smelt for
## iron, keep beasts for food and hides, and haul to trade; the ground keeps the mark of it.
## Over-optimised: a village that sings all year is swallowed by its woods, with no room left to build or plough;
## one that digs and smelts has no game or fish within a long walk, and buys its meat; one with more beasts
## than grass stands in bare earth.
##
## State, whole numbers: a place entity's `ai.sung` [tenths of rest, day], `ai.road_feet` {place: pairs of feet
## not yet trodden}; a smelter's `soot` [0..1000, seconds burnt since the day's turn]. The rest is read from
## what is saved already (the spoil list, the pens, the footfall). Ties and cost: Oaksong, Spoil,
## SmelterHeat, Pens, Paths, Land, and Wildlife; the squares' table made again when a tile is dug, or once a
## day; one square more a day looked over a sung village; nothing a tick.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Land := preload("res://sim/systems/land.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SPOIL := "res://sim/systems/spoil.gd"
const PATHS := "res://sim/systems/paths.gd"
const HEAT := "res://sim/systems/smelter_heat.gd"

const SUNG := "sung"
const SUNG_HALF := 60.0      # days a song is half forgotten in (a year)
const SUNG_FULL := 60.0      # rest sung away (six stumps' worth) that is a land sung over in full
const SUNG_RATE := 1.6       # woods about it: the times a year a tile takes a step toward the woods in such a land (x the woods about it)
const SUNG_ROUND := 12       # tiles round the village its songs reach
const GREEN := 3             # ...and those about its middle they leave open

const SOOT := "soot"
const SOOT_DAYS := 4.0       # days of burning that blacken the ground about a smelter in full
const SOOT_KEEP := 960       # per mille of it left each day (half gone in seventeen days cold)
const SOOT_REACH := 3        # tiles it is seen for

const SHUN_REACH := 20       # tiles game keeps off dug-out ground and a working smelter
const SHUN_FULL := 6.0       # dug-out tiles close by that keep off as much as any
const SHUN_MOST := 0.85      # the share of the game that is gone then
const FOUL_REACH := 10       # tiles muck runs from a dug-out tile
const FOUL_FULL := 6.0
const FOUL_MOST := 0.7       # the share of the fish that is gone
const BROWN := 0.75          # how much slower grass comes back over trodden and bare ground there, at most

const TURF_TILES := 4        # tiles of grass a unit of pasture keeps short
const TURF_REACH := 12

const TRIPS := "road_feet"   # (never "trips": the homestead keeps its parties' groups there, trip.gd)
const KG_A_FOOT := 5.0       # hauled, this wears the ground as another pair of feet does
const OX := 150.0            # ...and an oxcart, empty, with its beast, as so much
const VERGE := [0.4, 0.2]    # ...and the share of it that falls on the one side of the way, and the other

const NONE := {}


static func _pe(world, pid: String):
	return world.entities.get(int(world.place_ids[pid])) if world.place_ids.has(pid) else null


# --- singing --------------------------------------------------------------------------------------

## A song of price `rest` sung by `e` where they stand.
static func on_song(world, defs, e, rest: float) -> void:
	if rest <= 0.0:
		return
	var pe = _pe(world, Lazy.l("res://sim/systems/strain.gd").place_of(world, defs, e))
	if pe != null:
		pe.ai[SUNG] = [mini(roundi(2.0 * SUNG_FULL * 10.0), roundi(_rest_sung(world, pe) * 10.0 + rest * 10.0)), Clock.day(world.time)]


static func _rest_sung(world, pe) -> float:
	var s = pe.ai.get(SUNG)
	return 0.0 if s == null else float(s[0]) / 10.0 * pow(0.5, float(Clock.day(world.time) - int(s[1])) / SUNG_HALF)


## How sung-over the land of place `pid` is, 0..1.
static func sung(world, pid: String) -> float:
	var pe = _pe(world, pid)
	return minf(1.0, _rest_sung(world, pe) / SUNG_FULL) if pe != null else 0.0


## The square of place `pid`'s land to look over on `day`, and how many days between its turns: [square, days].
static func sung_square(world, pid: String, cs: int, cols: int, day: int) -> Array:
	var r: Rect2i = Places.area(world, pid).grow(SUNG_ROUND).intersection(Rect2i(0, 0, world.map.width, world.map.height))
	var c0 := r.position / cs
	var n := (r.end - Vector2i.ONE) / cs - c0 + Vector2i.ONE
	var k := day % maxi(1, n.x * n.y)
	return [(c0.y + k / n.x) * cols + c0.x + k % n.x, n.x * n.y]


## Whether sung woods may take `p`, in the lived-in ground of `pid`. `keep`: {} the first time a day, then its ways.
static func leaves(world, defs, pid: String, p: Vector2i, keep: Dictionary) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			if world.built_over(q) or world.structure_at(q) != null:
				return false
	if keep.is_empty():
		keep["w"] = {}
		for q in Lazy.l(PATHS).network(world, defs, pid):
			keep.w[q] = true
		var a: Rect2i = Places.area(world, pid)
		keep["green"] = Rect2i(Lazy.l(PATHS)._hub(world, a, a), Vector2i.ONE).grow(GREEN)
	return not keep.w.has(p) and not (keep.green as Rect2i).has_point(p) \
			and Lazy.l("res://sim/systems/graves.gd").ground_refusal(world, Rect2i(p, Vector2i.ONE)) == ""


# --- digging and smelting --------------------------------------------------------------------------

## A smelter's fire burning for `lit` seconds (SmelterHeat.step).
static func burn(s: Dictionary, lit: int) -> void:
	if lit > 0:
		var v: Array = s.get(SOOT, [0, 0])
		s[SOOT] = [int(v[0]), int(v[1]) + lit]


## Once a day (Wilding.day): the day's smoke settles, and some of the soot washes off.
static func day(world, _defs) -> void:
	for s in world.structures:
		var v = s.get(SOOT)
		if v == null:
			continue
		var now := mini(1000, int(v[0]) * SOOT_KEEP / 1000 + roundi(1000.0 * float(v[1]) / (SOOT_DAYS * Clock.DAY)))
		if now > 0:
			s[SOOT] = [now, 0]
		else:
			s.erase(SOOT)
	_turned += 1
	Land._rev += 1


static var _turned := 0
static var _world := 0        # the world, spoil list, buildings, and day's turn the tables below are of
static var _list = null
static var _built := -1
static var _at := -1
static var _scar := {}        # square -> 0..1, how dug out and smoked over it is
static var _foul := {}        # square -> 0..1, how much muck runs into its water

static func _read(world, defs) -> void:
	var h = world.entities.get(world.homestead)
	var list = h.ai.get("spoil") if h != null else null
	if _at == _turned and _built == world.structures.size() and is_same(_list, list) and _world == world.get_instance_id():
		return
	_world = world.get_instance_id()
	_list = list
	_built = world.structures.size()
	_at = _turned
	_scar = {}
	_foul = {}
	var cs: int = Land.cell_size(defs)
	if list != null:
		for t in Lazy.l(SPOIL).tiles(world):
			_weigh(world, _scar, t[0], cs, SHUN_REACH, 1.0 / SHUN_FULL)
			_weigh(world, _foul, t[0], cs, FOUL_REACH, 1.0 / FOUL_FULL)
	for s in world.structures:
		if s.has(SOOT) and int(s[SOOT][0]) > 0:
			_weigh(world, _scar, Vector2i(int(s.pos[0]), int(s.pos[1])), cs, SHUN_REACH, float(s[SOOT][0]) / 1000.0)
	Land._rev += 1   # (its yields read these)


static func _weigh(world, into: Dictionary, p: Vector2i, cs: int, reach: int, w: float) -> void:
	for cy in range(maxi(0, p.y - reach) / cs, mini(int(world.map.height) - 1, p.y + reach) / cs + 1):
		for cx in range(maxi(0, p.x - reach) / cs, mini(int(world.map.width) - 1, p.x + reach) / cs + 1):
			var dx := maxi(0, maxi(cx * cs - p.x, p.x - (cx * cs + cs - 1)))
			var dy := maxi(0, maxi(cy * cs - p.y, p.y - (cy * cs + cs - 1)))
			var near := 1.0 - float(maxi(dx, dy)) / float(reach + 1)
			if near > 0.0:
				var cell := cy * Land.STRIDE + cx
				into[cell] = minf(1.0, float(into.get(cell, 0.0)) + w * near)


## The share of a square's game that keeps away from it.
static func shuns(world, defs, cell: int) -> float:
	_read(world, defs)
	return SHUN_MOST * float(_scar.get(cell, 0.0)) if not _scar.is_empty() else 0.0


## The share of a square's fish that are gone for the muck in its water.
static func fouls(world, defs, cell: int) -> float:
	_read(world, defs)
	return FOUL_MOST * float(_foul.get(cell, 0.0)) if not _foul.is_empty() else 0.0


## How much slower grass comes back at `p`, 0 (as anywhere) to BROWN.
static func grime(world, defs, p: Vector2i) -> float:
	_read(world, defs)
	return BROWN * float(_scar.get(Land.cell_of(world, defs, p), 0.0)) if not _scar.is_empty() else 0.0


## The squares' table for a loop over many tiles ({} where nothing is dug or smelted).
static func scars(world, defs) -> Dictionary:
	_read(world, defs)
	return _scar


## Whether wild game walking from `from` turns back from `to`: nearer the noise and the dug ground.
static func turns_back(world, defs, from: Vector2i, to: Vector2i) -> bool:
	var a := Land.cell_of(world, defs, from)
	var b := Land.cell_of(world, defs, to)
	return a != b and shuns(world, defs, b) > shuns(world, defs, a) + 0.05


## For the inspector: what the digging and the smelting do to the hunting and the fishing at `p`. "" for nothing much.
static func words(world, defs, p: Vector2i) -> String:
	var cell := Land.cell_of(world, defs, p)
	var out := PackedStringArray()
	if shuns(world, defs, cell) >= 0.15:
		out.append("Game keeps away from the digging and the smoke.")
	if world.map.has_tag(p, "water") and fouls(world, defs, cell) >= 0.15:
		out.append("Muck runs in from the pits, and there are fewer fish.")
	var short := turf_at(world, defs, p)
	if short >= 0.0 and world.map.terrain_at(p) in ["grass", "meadow", "fescue"]:
		out.append("Grazed bare: more beasts here than the pasture feeds." if short >= 0.2 else "Grazed short, so no trees come up.")
	return " ".join(out)


# --- herding ---------------------------------------------------------------------------------------

static var _turf_of := []
static var _turf := []

## The ground grazed short about every pen with beasts in it: [[the pens' box, tiles out from it, the share
## of it bare 0..1], ...].
static func turf(world, defs) -> Array:
	var key := [world.get_instance_id(), Clock.day(world.time), world._pen_rev, _turned]
	if key == _turf_of:
		return _turf
	_turf_of = key
	_turf = []
	var L = Lazy.l("res://sim/systems/livestock.gd")
	var Pens = Lazy.l("res://sim/systems/pens.gd")
	for pl in world.map.places:
		for g in Pens.plan(world, defs, String(pl.id)).groups:
			if int(g.used) <= 0:
				continue
			var box: Rect2i = L._rect(defs, g.structs[0])
			for s in g.structs:
				box = box.merge(L._rect(defs, s))
			var want: int = int(g.used) * TURF_TILES
			var r := 1
			while r < TURF_REACH and box.grow(r).get_area() - box.get_area() < want:
				r += 1
			_turf.append([box, r, clampf(1.0 - float(g.room) / float(g.used), 0.0, 1.0)])
	return _turf


## How grazed `p` is: -1 not at all, else the share of the ground there that is bare (0 for good short turf).
static func turf_at(world, defs, p: Vector2i) -> float:
	for t in turf(world, defs):
		if (t[0] as Rect2i).grow(int(t[1])).has_point(p):
			return float(t[2])
	return -1.0


# --- trade -----------------------------------------------------------------------------------------

static var laden := 1   # the feet of whoever steps next through Tiers.toward (Rounds.hour_away says, a line before it)

## How many pairs of feet `e` treads the ground as: their own, and one more for every KG_A_FOOT they haul.
static func feet(world, defs, e) -> int:
	var kg: float = Inventory.weight(defs, e.inventory)
	var Cart = Lazy.l("res://sim/systems/oxcarts.gd")
	if Cart.driving(e):
		kg += OX + float(Cart.load_kg(defs, e.ai.raft))
	elif e.ai.has("round") and e.ai.round.has("cart"):
		var s = Lazy.l("res://sim/systems/haulage.gd").by_id(world, int(e.ai.round.cart))
		kg += OX + (float(Cart.load_kg(defs, s)) if s != null else 0.0)
	return 1 + int(kg / KG_A_FOOT)


const HANDCART := "handcart"

## A step in sight (Movement.tick, after the footstep everyone leaves): what whoever trades, pushes a
## handcart, or drives an oxcart hauls, the player as anyone. (1.6.2: a pack on the back is no cart: a full sumpter
## pack wore the grass bare on both sides of wherever its wearer walked.)
static func hauled(world, defs, e, from: Vector2i, to: Vector2i) -> void:
	if e.ai.has("round") or e.ai.has("raft") and Lazy.l("res://sim/systems/oxcarts.gd").driving(e) \
			or not e.ai.has("raft") and Inventory.count(e.inventory, HANDCART) > 0:
		var n := feet(world, defs, e) - 1
		if n > 0:
			tread(world, defs, from, [to], 1, n)


## The first `n` tiles of `path`, from `from`, trodden by `by` pairs of feet (0: `laden`): the way, and its verges.
static func tread(world, defs, from: Vector2i, path: Array, n: int, by := 0) -> void:
	if by <= 0:
		by = laden
	laden = 1
	if defs == null:
		return
	var Paths = Lazy.l(PATHS)
	var step: int = Paths.STEP * by
	var a := from
	for i in mini(n, path.size()):
		var p: Vector2i = path[i]
		Paths.trod(world, defs, p, step)
		if by > 1:   # (the same side both ways)
			var side := Vector2i(0, 1) if a.x != p.x else Vector2i(1, 0)
			Paths.trod(world, defs, p + side, int(step * float(VERGE[0])))
			Paths.trod(world, defs, p - side, int(step * float(VERGE[1])))
		a = p


## `e`'s round settled at once (a skip, or far from the player): its way is trodden later (`trip_due`).
static func trip(world, defs, e) -> void:
	var to := String(e.ai.round.to)
	var pe = _pe(world, String(e.ai.round.from))
	if pe == null or not world.place_ids.has(to) or to == String(e.ai.round.from):
		return
	var t: Dictionary = pe.ai.get(TRIPS, {})
	t[to] = int(t.get(to, 0)) + feet(world, defs, e)
	pe.ai[TRIPS] = t


## One pair's journeys trodden, there and back (Ways: a game minute of the small hours, or the day step). False when none wait.
static func trip_due(world, defs) -> bool:
	for pl in world.map.places:
		var pe = _pe(world, String(pl.id))
		if pe == null or not pe.ai.has(TRIPS):
			continue
		var t: Dictionary = pe.ai[TRIPS]
		var ids: Array = t.keys()
		ids.sort()
		var to := String(ids[0])
		var n := int(t[to])
		t.erase(to)
		if t.is_empty():
			pe.ai.erase(TRIPS)
		var Ways = Lazy.l("res://sim/systems/ways.gd")
		var a: Vector2i = Ways._spot(world, defs, String(pl.id))
		var route: Array = Ways.foot_route(world.map, a, Ways._spot(world, defs, to))
		tread(world, defs, a, route, route.size(), 2 * n)
		return true
	return false
