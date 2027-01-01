extends RefCounted
## 0.96: snares set on the map (the designer's decisions of 2026-12-19: "set snares... on a woodland
## or meadow tile, working the 3x3 around it while you're away; ONE catch, then it is sprung until
## collected and reset"; "making one costs a pole AND a rope"; "active hunting needs a ranged weapon
## in hand... no ranged weapon = snares only"; villagers "set a line of snares in the morning and
## check it daily").
##
## A snare (the item: Craft, a pole and a rope) is set (process `set_snare`, Do → Set a snare) on
## the woodland or meadow underfoot: a structure `snare_trap` with `by` (who set it) and `owner`
## (their household's place id, "" for none). Set, it works the 3x3 about it: once a day (the day
## pass, `day`: Night's day jobs, Chronicle.day in a skip, Sim._day_turn for the tools) it catches a
## rabbit with chance DAY_CHANCE x the ground (`ground`: W_CENTRE for its own tile, W_ROUND for each
## of the eight round it, where the ground is woodland or meadow) x the game the land has there
## (`game_at`: Land's pressure for hunt_small_game and the rabbits Wildlife counts, the year's
## abundance). Only in the small game's seasons. A catch is drawn from the Land as a round of
## hunt_small_game is (`Land.draw`: dense lines empty a wood, and the rabbits with it).
## One catch and it is sprung (`sprung` "rabbit", `snared` the time it was caught) until someone of
## its household collects it (`collect_snare`: the catch and the snare into the pack) or sets it
## again (`reset_snare`: the catch into the pack). Left lying, each day from the next a fox takes it
## (FOX_DAY: `sprung` "fox"), and at SPOIL_DAYS it has spoiled ("spoiled"). A catch now and then
## tears the snare and gets away (the item's `breaks_in_use` x BREAK_MULT: "broke"): collected, a
## broken snare gives nothing back. A live rabbit (the browsers, the meadow rabbits) stepping on a set
## snare's 3x3 may walk into it (`stepped`, from Animals._take_step: STEP_CENTRE on its tile,
## STEP_ROUND beside it): the beast is gone and the snare holds it.
## The catch: MEAT raw meat (a knife dresses it, Work.dressed), and a rabbit pelt by the collector's
## skill (hunt_small_game's `finds`).
##
## 1.6 (hides_about): an ordinary hunter's rabbit gives a pelt now and then (hunt_small_game's find).
## Villages set hardly any snares for want of a pole and a rope in store, which nobody fetched for the
## purpose. A household short of hides and pelts (`short_of_hides`: for a belt, a purse, a cart) has its
## hunter cut the pole and the reeds on the round, from the land about home and drawn on it, for a line
## of LINE_EACH; longer ones still wait on what the stores hold.
##
## Villagers (parity; needs and intents: the household's food): a household with someone practised
## at hunting (LINE_LEVEL) keeps a line of LINE_EACH snares a hunter, LINE_MOST at most (`_lines`,
## the same day pass, before the day's catch: they check it in the morning). The line's catches go
## into the home's store, sprung snares are set again, broken ones are gone; short of its line, the
## household sets one from its stores or a hunter's pack, or makes one there and then from a pole and
## a rope (or three bundles of reeds twisted into one) from its stores, one a day; sites on woodland
## or meadow about home (`_site`). Out of season the line is taken up into the store. A household
## keeping a covenant against hunting sets none. Rolls are hashes of the world's seed, the snare and
## the day (`_roll`), never world.rng, so a reload goes on the same and nothing else's draws move.
## Ties and cost: Land's game pressure and the Wildlife rabbits, the structures (drawn, saved, the
## inspector), Work's process end, Places' stores, Covenant, Animals' step. A pass over the snares
## once a day (a dictionary of them kept per structures index), a few dozen per land; a step of a
## rabbit pays one dictionary read per tile of its 3x3 while any snare stands; nothing a tick.

const Lazy := preload("res://sim/core/lazy.gd")
const Why := preload("res://sim/core/why.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Land := preload("res://sim/systems/land.gd")
const GRAVES := "res://sim/systems/graves.gd"

const TYPE := "snare_trap"        # the structure
const ITEM := "snare"             # the item set
const PID := "hunt_small_game"    # the Land's game it draws on (and the pelt's find)
const KIND := "rabbit"
const MEAT_ITEM := "raw_meat"
const MEAT := 2
const TAGS := ["forest", "meadow"]   # woodland (thicket too) and meadow
const STANDING := ["fell_timber", "cut_poles", "chop_firewood"]   # 0.96: works that leave a stump (no game there till it grows back)
const SEASONS := ["spring", "summer", "autumn"]
const DAY_CHANCE := 0.4      # a catch a day on whole ground with the land's full game (a rabbit in 2.5 days)
const W_CENTRE := 0.4        # its own tile's share of the ground
const W_ROUND := 0.075       # ...each of the eight round it (0.4 + 8 x 0.075 = 1)
const STEP_CENTRE := 0.35    # a live rabbit stepping onto its tile is caught this often
const STEP_ROUND := 0.08     # ...onto one of the eight round it
const FOX_DAY := 0.25        # a catch lying since an earlier day: a fox takes it, each day's chance
const SPOIL_DAYS := 3        # ...and it has spoiled this many days on
const BREAK_MULT := 2.5      # a catch tears the snare: the item's breaks_in_use x this (0.04: one in ten)
const LINE_LEVEL := 2.0      # villagers: someone of the household this practised at hunting keeps a line (1.6: it was 1, which everyone has now)
const LINE_EACH := 2         # snares a hunter
const LOOK_AGAIN := 4        # 1.6: days before a household that found no place worth a trap looks round for one again
const NO_PLACE := "no_snare" # ...on its place's `ai`, by the trap's type: the day until which it doesn't
const LINE_MOST := 4         # ...a household at most
const LINE_REACH := 12       # tiles round home's area its snares are set within
const LINE_GAP := 2          # tiles between a household's snares at least (their 3x3s apart)
const REEDS := "thatch"      # three bundles twist into a rope (twist_reed_rope)
const REEDS_A_ROPE := 3
const ROPE := "rope"
const POLE := "poles"
const SALT_CATCH := 9601
const SALT_FOX := 9602
const SALT_BREAK := 9603
const SALT_STEP := 9604
const SALT_SITE := 9605
const SNARED := "snared"    # on a live rabbit that walked into one (Animals.purge takes it away)
const NONE := {}
const NO_LIST := []
static var NO_HAND := []   # (the catch between the line and the stores: always emptied at once)

## 1.1 (hf_fish_traps; the designer: "build a fish trap at the water's edge; it fills like a snare
## and villagers see to yours on their morning round"): a second kind of trap on the snares' own
## rules. A fish trap (the item: Craft, two poles and a rope) is set on the bank beside open water
## (`ground_ok`: walkable, not a ford, with stream or mere among the eight about it) and works the
## water about it (`ground`: W_WATER for each open-water tile round it, all of it from four).
## The catch is the land's fish (`game_at`: Land's pressure for catch_fish, the year's abundance),
## its kind's `n` raw fish, at its kind's `chance` a day; a catch lying is taken by an otter (`thief`, the
## fox's roll) and spoils as a snare's does; it breaks as a snare does. No live beast walks into
## one. Villagers keep TRAPS_EACH a fisher (TRAPS_MOST a household) where there is water about
## home, made like the line's snares; the player's sprung ones are seen to on the morning round.
## Every rule below takes the kind from the structure's type (`kind_of`); the snare's numbers are
## as they were. Saved as the snares are (`sprung` "fish" or "otter", `snared`): no format change.
## 1.3 (fish_trap_water; the designer: "a fish trap set from land goes into the nearest free water tile
## beside you"): set from the bank, the trap goes into the water beside it (`water_spot`: the four sides
## first, then the corners; a tile that leaves boats a way past first: three or more of its four sides
## open water), and a trap in the water works the water about it and its own tile (`ground`). Villagers'
## traps go in the same way, but only where boats still get past. A trap standing on a bank from an old
## save works as it did.
## Ties and cost: everything the snares tie to, the water's Land pressure; the day pass gains the
## traps (a hash roll each) and, for a household short of its traps, a bank search only where the
## land about home has fish (`Tools._supply`, cached per place).
const FISH := "fish_trap"
const W_WATER := 0.25          # each open-water tile about a fish trap's bank (1.3: its own tile too, set in the water)
const SIDES := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]   # 1.3: the four sides first
const WAY_PAST := 3            # 1.3: open water on this many of a tile's four sides leaves boats a way past a trap there
const NO_TILE := Vector2i(-1, -1)
const TRAPS_EACH := 1          # fish traps a fisher keeps (before 1.3's lines that pay: unused now)
const TRAPS_MOST := 2          # ...a household at most (likewise)
## 1.3 (villager_efficiency; the designer: "Do villagers make snares and fish traps to free up their
## time, like they do with fields? ... not only meeting needs but also doing so efficiently"; of three:
## "Lines that pay"): a household's line is as long as its traps are worth their checking. A trap is
## worth a day what it is likely to catch there (`worth`: its day's chance on that ground and that
## land's game, times the catch's nutrition); its checking costs CHECK_MINUTES a day, priced at what
## those minutes would gather instead (`gather_rate`: the richest food gathering in season, at the
## year's abundance). Short of food the bar comes down (`bar`: HUNGRY_BAR of it with none at home,
## all of it from PAYS_FULL_DAYS a head), so a hungry household sets more; on hunted-out ground a
## trap's worth falls, and one set that is worth under TAKE_UP of the bar is taken up into the store.
## One more a day where the best free site pays, to MOST_EACH a hunter and MOST a household (a
## ceiling for the land's sake, seldom reached: the game thins under a dense line first).
## Driven by: hunger, and the hours an hour's gathering would cost instead: more traps while they feed the
## household better than its hands would. Over-optimised: a long line thins the game under it, for every
## household and predator that lives by it, and the traps stop paying.
## Ties and cost: Land's game (`game_at`), Years, Places' food days, the day pass's line as it was;
## a pure read of each set trap's worth once a day, and the site search only on a day one may go up.
const CHECK_MINUTES := {"snare_trap": 20.0, "fish_trap": 25.0}
const PAYS_FULL_DAYS := 10.0
const HUNGRY_BAR := 0.5
const PELTS_PID := "stitch_pelts"   # 1.6 (hides_about): what a household keeps of hides, and how many pelts make one
const TAKE_UP := 0.6
const MOST_EACH := {"snare_trap": 4, "fish_trap": 2}
const MOST := {"snare_trap": 8, "fish_trap": 4}
const KINDS := {
	"snare_trap": {"item": "snare", "pid": "hunt_small_game", "catch": "raw_meat", "n": 2, "holds": "rabbit", "thief": "fox", "chance": 0.4, "poles": 1},
	"fish_trap": {"item": "fish_trap", "pid": "catch_fish", "catch": "raw_fish", "n": 3, "holds": "fish", "thief": "otter", "chance": 0.35, "poles": 2},
}


## The kind of trap a structure is ({} for anything else): KINDS' row.
static func kind_of(s: Dictionary) -> Dictionary:
	return KINDS.get(String(s.get("type", "")), NONE)


static func is_trap(s: Dictionary) -> bool:
	return KINDS.has(String(s.get("type", "")))

## Tools only (never read by the simulation): what the day passes did, summed.
static var tally := {}


# --- the snares standing ---------------------------------------------------------------------

static var _ix_key := []
static var _ix := {}   # tile -> the snare there

static func _index(world) -> Dictionary:
	var k := [world.get_instance_id(), world.structures_gen, world.structures.size()]
	if k != _ix_key:
		_ix_key = k
		_ix = {}
		for s in world.structures:
			if KINDS.has(String(s.type)):   # (1.1: the fish traps with the snares)
				_ix[Vector2i(int(s.pos[0]), int(s.pos[1]))] = s
	return _ix


## The snares standing (1.1: `t` another kind of trap, or "" for every trap of every kind).
static func all(world, t := TYPE) -> Array:
	var v: Array = _index(world).values()
	return v if t == "" else v.filter(func(s): return String(s.type) == t)


static func at(world, p: Vector2i):
	return _index(world).get(p)


static func pos_of(s: Dictionary) -> Vector2i:
	return Vector2i(int(s.pos[0]), int(s.pos[1]))


## "set" (working), "rabbit" (holds a catch), "fox", "spoiled" (sprung, the catch lost), "broke".
## 1.1: a fish trap's catch is "fish", and an otter's "otter".
static func state(s: Dictionary) -> String:
	return String(s.get("sprung", "set"))


static func holds(s: Dictionary) -> bool:
	var st := state(s)
	return st == "rabbit" or st == "fish"


## Whether a snare is `e`'s to collect or set again: theirs, or their household's.
static func mine(world, e, s: Dictionary) -> bool:
	if int(s.get("by", -1)) == int(e.id):
		return true
	var hid: String = Lazy.l("res://sim/systems/places.gd").home_id(world, e)
	return hid != "" and String(s.get("owner", "")) == hid


## The snare of `e`'s beside them (the 3x3 about them) for `kind`: "collect" any (one holding a
## catch first), "reset" one sprung and not broken (one holding a catch first). null for none.
## 1.1: of the trap type `t` (a fish trap's work sees only fish traps).
static func beside(world, e, kind: String, t := TYPE):
	if e == null or e.pos == null:
		return null
	var ix := _index(world)
	if ix.is_empty():
		return null
	var best = null
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var s = ix.get(e.pos + Vector2i(dx, dy))
			if s == null or String(s.type) != t or not mine(world, e, s):
				continue
			var st := state(s)
			if kind == "reset" and (st == "set" or st == "broke"):
				continue
			if best == null or (st == "rabbit" and not holds(best)):
				best = s
	return best


## Whether ground at `p` is woodland or meadow a snare could be set on (walkable, nothing built over it).
## 0.96 (designer: "if you cut down the trees, the game leaves; it returns when the tree grows back"):
## woodland whose trees are felled (a stump: hunt_small_game's `standing` works) has no game.
static func ground_ok(world, p: Vector2i, t := TYPE) -> bool:
	if not world.map.in_bounds(p) or not world.map.walkable(p) or world.built_over(p):
		return false
	if t == FISH:
		return _bank(world, p) > 0
	if world.map.has_tag(p, "meadow"):
		return true
	if world.map.has_tag(p, "forest"):
		return not stumped(world, p)
	return false


## 0.96: a tree tile felled (a stump left by felling, cutting poles, or firewood) and not yet grown back.
static func stumped(world, p: Vector2i) -> bool:
	for sp in STANDING:
		var d = world.depleted.get(sp)
		if d != null and int(d.get(p, 0)) > world.time:
			return true
	return false


## The 3x3's ground about `p`, 0..1: W_CENTRE for its own tile, W_ROUND for each of the eight round
## it, where the ground is woodland or meadow.
static func ground(world, p: Vector2i, t := TYPE) -> float:
	if t == FISH:   # 1.1: the open water about the bank
		if _open(world, p):   # 1.3: a trap in the water: its own tile and the open water about it
			return clampf(W_WATER * (1 + _bank(world, p)), 0.0, 1.0)
		return clampf(W_WATER * _bank(world, p), 0.0, 1.0) if ground_ok(world, p, t) else 0.0
	var g := 0.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if ground_ok(world, p + Vector2i(dx, dy)):
				g += W_CENTRE if dx == 0 and dy == 0 else W_ROUND
	return g


## 1.3: open water at `p` (water no one walks on: stream, mere).
static func _open(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.has_tag(p, "water") and not world.map.walkable(p)


## 1.3 (fish_trap_water): the free open-water tile beside `p` a fish trap set from there goes into: the
## four sides first, then the corners, nothing standing on it; one that leaves boats a way past first
## (WAY_PAST), else (unless `way_past_only`, the villagers' rule) any. (-1, -1) for none.
static func water_spot(world, p: Vector2i, way_past_only := false) -> Vector2i:
	var other := NO_TILE
	for d in SIDES:
		var q: Vector2i = p + d
		if not _open(world, q) or world.structure_at(q) != null or world.bridge_at(q):
			continue
		var n := 0
		for k in 4:
			if _open(world, q + SIDES[k]):
				n += 1
		if n >= WAY_PAST:
			return q
		if other.x < 0:
			other = q
	return NO_TILE if way_past_only else other


## 1.1: open-water tiles (water no one walks on: stream, mere) among the eight about `p`; 0 on a ford.
static func _bank(world, p: Vector2i) -> int:
	if world.map.has_tag(p, "ford"):
		return 0
	var n := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			if (dx != 0 or dy != 0) and world.map.in_bounds(q) and world.map.has_tag(q, "water") and not world.map.walkable(q):
				n += 1
	return n


## The game the land has about `p` against untouched ground in an ordinary year: Land's pressure
## for hunt_small_game (with the rabbits Wildlife counts there); a square with no woods of its own,
## the rabbits alone at the year's abundance. 0.99 (snare_where_game; the designer: "make sure
## villagers aren't setting snares in the middle of nowhere and are putting them where small game
## actually are"): x how much of the square is rabbit ground (`habitat`), so a patch of meadow in open
## grass, at its full numbers, has fewer rabbits than a whole wood at its: the siting and the catch both.
static func game_at(world, defs, p: Vector2i, t := TYPE) -> float:
	var cell: int = Land.cell_of(world, defs, p)
	if t == FISH:   # 1.1: the land's fish there (its pressure for catch_fish), else the year's
		var fp := String(KINDS[FISH].pid)
		var fs: Array = Land.spec(defs, fp)
		if not fs.is_empty() and Land.tiles(world, defs, String(fs[0]), cell) > 0:
			return Land.mult_cell(world, defs, fp, cell)
		return Land.Years.land_mult(world, defs)
	var sp: Array = Land.spec(defs, PID)
	if sp.is_empty():
		return 1.0
	var Wildlife = Lazy.l("res://sim/systems/wildlife.gd")
	var hab := habitat(world, defs, cell)
	if Land.tiles(world, defs, String(sp[0]), cell) > 0:
		return Land.mult_cell(world, defs, PID, cell) * hab
	return Land.Years.land_mult(world, defs) * Wildlife.share(world, defs, KIND, cell) * hab


## The share of square `cell` that is rabbit ground (Wildlife's ground for the kind over the square's
## tiles), 0..1: a whole wood or meadow 1, a patch of it in open grass less.
static func habitat(world, defs, cell: int) -> float:
	var Wildlife = Lazy.l("res://sim/systems/wildlife.gd")
	var k: Dictionary = Wildlife.cfg(defs).get("kinds", NONE).get(KIND, NONE)
	if k.is_empty() or float(k.get("per_tile", 0.0)) <= 0.0:
		return 1.0
	var cs := Land.cell_size(defs)
	return clampf(Wildlife.carry(world, defs, KIND, cell) / (float(k.per_tile) * cs * cs), 0.0, 1.0)


## A set snare's chance of a catch today (0 out of season).
static func day_chance(world, defs, s: Dictionary) -> float:
	if not Clock.season(world.time, defs.config.calendar) in SEASONS:
		return 0.0
	var p := pos_of(s)
	var t := String(s.type)
	return float(KINDS.get(t, KINDS[TYPE]).chance) * ground(world, p, t) * game_at(world, defs, p, t)


## A roll in 0..1 for snare `id` on `day` (`salt` keeps the steps apart): a hash, not a draw.
static func _roll(world, id: int, day: int, salt: int) -> float:
	var h: int = (id * 73856093) ^ (day * 83492791) ^ (salt * 19349663) ^ (int(world.world_seed) * 2654435761)
	h = absi(h ^ (h >> 13) ^ (h >> 29)) % 1000003
	return float(h) / 1000003.0


static func _bump(k: String, n := 1, t := TYPE) -> void:
	if t == FISH:
		k = "fish_" + k   # (1.1: the fish traps counted apart: "fish_caught", "fish_made"...)
	tally[k] = int(tally.get(k, 0)) + n


# --- the work: set, collect, set again ------------------------------------------------------------

## Why `e` can't do the snare work `kind` now ("" if they can). 1.1: `t` the trap's type (a fish trap).
static func refusal(world, defs, e, kind: String, t := TYPE) -> String:
	var item := String(KINDS.get(t, KINDS[TYPE]).item)
	var fish := t == FISH
	match kind:
		"set":
			if Inventory.count(e.inventory, item) <= 0:
				return "Needs a fish trap in the pack." if fish else "Needs a snare in the pack (Craft: a pole and a rope)."
			if e.pos == null or not ground_ok(world, e.pos, t):
				return "Set it from the bank, beside open water." if fish else "Set it on woodland or meadow: stand where the game runs."
			if fish:   # 1.3: it goes into the water beside you
				if water_spot(world, e.pos).x < 0:
					return "There's no free water beside you to set it in."
			elif world.structure_at(e.pos) != null:
				return "Something stands here already: set it on open ground beside."
			else:   # 1.6: as for anything built there
				return Lazy.l(GRAVES).ground_refusal(world, Rect2i(e.pos, Vector2i.ONE))
		"collect":
			if beside(world, e, "collect", t) == null:
				return "No fish trap of yours beside you." if fish else "No snare of yours beside you."
		"reset":
			if beside(world, e, "reset", t) == null:
				return "No sprung fish trap of yours beside you." if fish else "No sprung snare of yours beside you."
	return ""


## Whether Do should offer the work at all (Work.placed): setting while a snare is carried, the
## rest beside a snare of theirs that wants it.
static func offered(world, e, kind: String, t := TYPE) -> bool:
	match kind:
		"set":
			return Inventory.count(e.inventory, String(KINDS.get(t, KINDS[TYPE]).item)) > 0
		"collect":
			return beside(world, e, "collect", t) != null
		"reset":
			return beside(world, e, "reset", t) != null
	return false


## The end of a round of snare work (Work._complete). Records its own event (1.1: with `trap` for
## a fish trap's, so the words can say which).
static func work(world, defs, e, kind: String, t := TYPE) -> void:
	var tag := {"trap": t} if t != TYPE else NONE
	match kind:
		"set":
			var at: Vector2i = e.pos if t != FISH else water_spot(world, e.pos)   # 1.3: a fish trap into the water beside them
			if at.x < 0:
				return
			var s := put(world, defs, e, at, t)
			if not s.is_empty():
				world.record("snare_set", [e.id], _with({"x": at.x, "y": at.y}, tag))
		"collect":
			var s = beside(world, e, "collect", t)
			if s == null:
				return
			var was := state(s)
			var got := take_catch(world, defs, e, s, e.inventory)
			if was != "broke":
				var item := String(kind_of(s).item)
				Inventory.add(e.inventory, item, 1)
				world.ledger_change(item, 1)
			_remove(world, defs, s)
			world.record("snare_collected", [e.id], _with({"got": got, "was": was}, tag))
		"reset":
			var s = beside(world, e, "reset", t)
			if s == null:
				return
			var was := state(s)
			var got := take_catch(world, defs, e, s, e.inventory)
			world.record("snare_reset", [e.id], _with({"got": got, "was": was}, tag))


static func _with(d: Dictionary, more: Dictionary) -> Dictionary:
	for k in more:
		d[k] = more[k]
	return d


## A snare from `e`'s pack set at `p`: the structure, theirs and their household's. {} if they carry none.
static func put(world, defs, e, p: Vector2i, t := TYPE) -> Dictionary:
	var item := String(KINDS.get(t, KINDS[TYPE]).item)
	if Inventory.count(e.inventory, item) <= 0:
		return NONE
	Inventory.take(e.inventory, item, 1)
	world.ledger_change(item, -1)
	return _raise(world, defs, p, int(e.id), Lazy.l("res://sim/systems/places.gd").home_id(world, e), t)


static func _raise(world, defs, p: Vector2i, by: int, owner: String, t := TYPE) -> Dictionary:
	var s: Dictionary = world.add_structure(defs, t, p)
	s["by"] = by
	if owner != "":
		s["owner"] = owner
	return s


static func _remove(world, defs, s: Dictionary) -> void:
	world.structures.erase(s)
	world.index_structures(defs)


## What a sprung snare holds, into `into` (through the ledger), the snare set again (a broken one
## stays broken: collected, it is gone). Returns {item: n} taken.
static func take_catch(world, defs, e, s: Dictionary, into: Array) -> Dictionary:
	var got := {}
	if holds(s):
		var Work = Lazy.l("res://sim/systems/work.gd")
		var k: Dictionary = kind_of(s)
		var what := String(k.get("catch", MEAT_ITEM))
		var n: int = int(k.get("n", MEAT))
		if what == MEAT_ITEM and e != null:
			n = Work.dressed(world, defs, e, n)   # (meat is dressed by a knife; fish come as they are)
		Inventory.add(into, what, n)
		world.ledger_change(what, n)
		got[what] = n
		var pid := String(k.get("pid", PID))
		if e != null and defs.has("processes", pid):
			Work.finds(world, defs, e, defs.get_def("processes", pid), pos_of(s), into, got)   # a pelt, by the collector's skill (a fish trap's work has no finds)
	if state(s) != "broke":
		s.erase("sprung")
		s.erase("snared")
	return got


## A snare springs on a rabbit now (the day's roll, or a live one walking into it): it may tear it.
static func _catch(world, defs, s: Dictionary, salt_day: int) -> void:
	var p := pos_of(s)
	var k: Dictionary = kind_of(s) if is_trap(s) else KINDS[TYPE]
	Land.draw(world, defs, String(k.pid), Land.cell_of(world, defs, p), 1.0, String(s.get("owner", "")), int(s.get("by", -1)))   # (Wildlife.drawn: the rabbits there fewer; 1.1: the fish, for a fish trap)
	var br := float(defs.get_def("items", String(k.item)).get("breaks_in_use", 0.0)) * BREAK_MULT
	if br > 0.0 and _roll(world, int(s.id), salt_day, SALT_BREAK) < br:
		s["sprung"] = "broke"
		_bump("broke", 1, String(s.type))
	else:
		s["sprung"] = String(k.holds)
		_bump("caught", 1, String(s.type))
	s["snared"] = world.time


# --- the day ------------------------------------------------------------------------------------

## Once a day: the catches lying in sprung snares go to a fox or spoil; the households check their
## lines (`_lines`); then every set snare's roll for the day. The day pass of every tier.
static func day(world, defs) -> void:
	if not defs.has("structures", TYPE):
		return
	var d: int = Clock.day(world.time)
	_lines(world, defs)   # (the villagers see to theirs first thing: a fox has only what is left out)
	var list := all(world, "")
	for s in list:
		if not holds(s):
			continue
		var age: int = d - Clock.day(int(s.get("snared", world.time)))
		if age >= SPOIL_DAYS:
			s["sprung"] = "spoiled"
			_bump("spoiled", 1, String(s.type))
		elif age >= 1 and _roll(world, int(s.id), d, SALT_FOX) < FOX_DAY:
			s["sprung"] = String(kind_of(s).get("thief", "fox"))   # (1.1: an otter at a fish trap)
			_bump("fox", 1, String(s.type))
	var season_ok: bool = Clock.season(world.time, defs.config.calendar) in SEASONS
	if not season_ok:
		return
	for s in list:
		if state(s) != "set":
			continue
		if _roll(world, int(s.id), d, SALT_CATCH) < day_chance(world, defs, s):
			_catch(world, defs, s, d)


## A live rabbit has stepped to `e.pos` (Animals._take_step): a set snare whose 3x3 that is may
## have it. One dictionary read per tile of the 3x3 while any snare stands.
static func stepped(world, defs, e) -> void:
	if defs == null or String(e.animal) != KIND or int(e.owner) >= 0 or not e.alive:
		return
	var ix := _index(world)
	if ix.is_empty():
		return
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var s = ix.get(e.pos + Vector2i(dx, dy))
			if s == null or state(s) != "set" or String(s.type) != TYPE:   # (1.1: no rabbit walks into a fish trap)
				continue
			var chance := STEP_CENTRE if dx == 0 and dy == 0 else STEP_ROUND
			if _roll(world, int(s.id) * 31 + int(e.id), world.time / 60, SALT_STEP) >= chance:
				continue
			_catch(world, defs, s, world.time / 60)
			Lazy.l("res://sim/systems/wildlife.gd").killed(world, defs, e, String(s.get("owner", "")), int(s.get("by", -1)))   # one fewer where it was taken
			world.record("snare_caught", [], {"x": int(s.pos[0]), "y": int(s.pos[1]), "by": int(s.get("by", -1)), "owner": String(s.get("owner", "")), "broke": state(s) == "broke"})
			# The beast is the snare's now: it goes at the hour's purge (Animals.purge, SNARED), not in
			# the middle of the turn that moved it; till then it lies still in the snare.
			e.ai.erase("trail")
			e.ai[SNARED] = int(s.id)
			e.pos = pos_of(s)
			e.alive = false
			e.died = world.time
			return


# --- villagers' lines -----------------------------------------------------------------------------

## Each household's line, checked in the morning: catches into the home's store, sprung ones set
## again, broken ones gone, the line made up to its length (`_line_of`) one new snare a day.
static func _lines(world, defs) -> void:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var by_owner := {}
	var players := {}   # 1.0.1: the player's own, by household: sprung ones near home seen to too
	for s in all(world, ""):
		var o := String(s.get("owner", ""))
		if o == "":
			continue
		var into: Dictionary = players if int(s.get("by", -1)) == int(world.pc) else by_owner
		if not into.has(o):
			into[o] = []
		into[o].append(s)
	var season_ok: bool = Clock.season(world.time, defs.config.calendar) in SEASONS
	var by_home: Dictionary = Places.roster(world).by_home
	var homes: Array = by_home.keys()
	for o in by_owner:
		if not o in homes:
			homes.append(o)
	homes.sort()
	for hid in homes:
		var h := String(hid)
		if h == "" or Places.is_group_home(h):
			continue
		var hunters := _hunters(world, defs, by_home.get(h, NO_LIST))
		var line: Array = by_owner.get(h, NO_LIST)
		if hunters.is_empty() and line.is_empty():
			continue
		var area: Rect2i = Places.area(world, h)
		var keeper = hunters[0] if not hunters.is_empty() else null
		var store = _store(world, defs, keeper, area, h)
		var changed := _see_to_players(world, defs, players.get(h, NO_LIST), keeper, area, store)
		# 1.6 (villagers_do_more): in the bubble they go round it themselves today, and what is left tomorrow is seen to here
		var walks: bool = Lazy.l("res://sim/systems/doings.gd").walks_line(world, keeper, line)
		var bars := {}
		for s in (NO_LIST if walks else line.duplicate()):
			var st := state(s)
			if st == "set" and season_ok and keeper != null:
				var t0 := String(s.type)
				if not bars.has(t0):
					bars[t0] = bar(world, defs, h, t0)
				if store == null or worth(world, defs, pos_of(s), t0) >= float(bars[t0]) * TAKE_UP:
					continue
				var into0 = _taker(world, defs, keeper, area, store, String(kind_of(s).item))   # 1.3 (villager_efficiency): no longer worth its checking: taken up
				if into0 == null:
					continue
				Inventory.add(into0.storage, String(kind_of(s).item), 1)
				world.ledger_change(String(kind_of(s).item), 1)
				world.structures.erase(s)
				line.erase(s)
				changed = true
				_bump("taken_up", 1, t0)
				_did(world, keeper, "collect_", t0)
				continue
			if keeper == null or store == null:
				continue   # (nobody to see to it: it lies as it is)
			var got := take_catch(world, defs, keeper, s, NO_HAND)
			if not got.is_empty():
				_put_by(world, defs, keeper, area, store)
				_bump("collected", 1, String(s.type))
				_bump("meat", int(got.get(MEAT_ITEM, 0)) + int(got.get("raw_fish", 0)), String(s.type))
			if st != "broke" and season_ok:
				_did(world, keeper, "reset_", String(s.type))
			if st == "broke" or not season_ok:
				if st != "broke":
					_did(world, keeper, "collect_", String(s.type))
					var item := String(kind_of(s).item)   # (1.1: a fish trap goes back as a fish trap)
					var into = _taker(world, defs, keeper, area, store, item)   # (0.96: a store that takes a snare: never a root cellar)
					if into == null:
						continue   # (nowhere at home takes it: it stands until there is)
					Inventory.add(into.storage, item, 1)   # out of season: taken up into the store
					world.ledger_change(item, 1)
				world.structures.erase(s)
				line.erase(s)
				changed = true
		if changed:
			world.index_structures(defs)
		if not season_ok or keeper == null or store == null:
			continue
		_make_up(world, defs, h, hunters, keeper, area, store, line, TYPE, mini(int(MOST[TYPE]), int(MOST_EACH[TYPE]) * hunters.size()))   # 1.3: as long as it pays
		if defs.has("structures", FISH):   # 1.1: and fish traps where there is water about home
			_make_up(world, defs, h, hunters, keeper, area, store, line, FISH, mini(int(MOST[FISH]), int(MOST_EACH[FISH]) * hunters.size()))


## 1.3 (villager_efficiency): what a trap of type `t` set at `p` is likely to catch a day, in
## nutrition (0 out of season).
static func worth(world, defs, p: Vector2i, t := TYPE) -> float:
	if p.x < 0 or not Clock.season(world.time, defs.config.calendar) in SEASONS:
		return 0.0
	var k: Dictionary = KINDS.get(t, KINDS[TYPE])
	var n := float(defs.get_def("items", String(k.catch)).get("properties", NONE).get("nutrition", 0.0)) * float(k.n)
	return float(k.chance) * ground(world, p, t) * game_at(world, defs, p, t) * n


## 1.3: the nutrition a minute's gathering of food brings now: the richest food gathering
## in season (its outputs' nutrition over its labour), at the year's abundance.
static func gather_rate(world, defs) -> float:
	var season: String = Clock.season(world.time, defs.config.calendar)
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var best := 0.0
	var trees: Dictionary = Lazy.l("res://sim/systems/orchard.gd").cfg(defs).picks   # (1.5: a fruit tree's one crop a year is no measure of an hour's gathering)
	for pid in AI.food_processes(world, defs):
		if trees.has(pid):
			continue
		var d: Dictionary = defs.get_def("processes", pid)
		var ss: Array = d.get("requires", NONE).get("season", NO_LIST)
		if not ss.is_empty() and not season in ss:
			continue
		best = maxf(best, AI._food_rate(defs, pid))
	return best * Land.Years.land_mult(world, defs)


## 1.3: what a trap of type `t` must be worth a day to household `h` to repay its checking: the
## checking's minutes at the gathering rate, less when the household is short of food.
static func bar(world, defs, h: String, t := TYPE) -> float:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var per_day: float = Lazy.l("res://sim/systems/priorities.gd")._per_day(defs, "nutrition")
	var days := float(Places.food_days(world, defs, h, per_day).days)
	var m := lerpf(HUNGRY_BAR, 1.0, clampf(days / PAYS_FULL_DAYS, 0.0, 1.0))
	return float(CHECK_MINUTES.get(t, 20.0)) * gather_rate(world, defs) * m


## 1.6 (hides_about): whether household `h` has fewer hides in its stores, four pelts to a hide, than a
## household keeps by it (the pelts' stitching, HomeCrafts).
static func short_of_hides(world, defs, area: Rect2i) -> bool:
	var d: Dictionary = defs.get_def("processes", PELTS_PID) if defs.has("processes", PELTS_PID) else NONE
	if d.is_empty():
		return false
	var stock: Array = Lazy.l("res://sim/systems/places.gd").stock(world, defs, area)
	return Inventory.count(stock, String(d.outputs[0].item)) + Inventory.count(stock, String(d.inputs[0].item)) / int(d.inputs[0].qty) < int(d.get("villagers_keep", 0))


## One more trap of type `t` for household `h`'s line, if it has fewer than `want` of them: a site
## first, then one from the stores or a hunter's pack, or made there and then.
static func _make_up(world, defs, h: String, hunters: Array, keeper, area: Rect2i, store, line: Array, t: String, want: int) -> void:
	var mine := line.filter(func(s): return String(s.type) == t)
	if mine.size() >= want:
		return
	if t == FISH and int(Lazy.l("res://sim/systems/tools.gd")._supply(world, defs, h).get(String(KINDS[FISH].pid), 0)) <= 0:
		return   # (no fish about home: no bank to search for)
	var cut: bool = t == TYPE and mine.size() < LINE_EACH and short_of_hides(world, defs, area)   # 1.6 (hides_about)
	var pe = world.entities.get(int(world.place_ids.get(h, -1)))
	var today: int = Clock.day(world.time)
	if pe != null and today < int(pe.ai.get(NO_PLACE, NONE).get(t, 0)):
		return   # (1.6: twelve tiles about home looked over by every household every morning, and most to no end)
	if not _snare_to_hand(world, defs, hunters, area, t, cut):
		return   # 0.99.1 (Broadwold's catch-up: ten households with nothing to make one of searched for a site every day, ~300 ms on a Pi): asked first, as nothing comes of the site without one
	var site := _site(world, defs, h, area, mine, t)
	if site.x < 0 or worth(world, defs, water_spot(world, site, true) if t == FISH else site, t) < bar(world, defs, h, t):
		if pe != null:
			if not pe.ai.has(NO_PLACE):
				pe.ai[NO_PLACE] = {}
			pe.ai[NO_PLACE][t] = today + LOOK_AGAIN
		return   # 1.3 (villager_efficiency): the best free site wouldn't repay its checking
	if not _snare_for(world, defs, hunters, area, store, t, h if cut else ""):
		return
	if t == FISH:
		site = water_spot(world, site, true)   # 1.3: into the water off the bank, where boats still get past
	_raise(world, defs, site, int(keeper.id), h, t)
	_bump("set", 1, t)
	_did(world, keeper, "set_", t)


## 1.6: the morning's round records no events: the world report's word of what was done (core/why.gd).
static func _did(world, keeper, what: String, t: String) -> void:
	if Why.on:
		Why.by(world, keeper, what + ("fish_trap" if t == FISH else "snare"))


## 1.0.1 (playtest: "do villagers clear my snares as chores? it would be nice if they did"): the
## household's hunter also sees to the player's snares that have sprung within PLAYERS_REACH of
## home on the morning round: the catch into the stores, the snare set again (a broken one cleared
## away). A set one is left where it is, in season or not: it is the player's to take up. Event
## `snare_seen_to` [keeper, player] {got, was}. Whether a structure went.
const PLAYERS_REACH := 24

static func _see_to_players(world, defs, mine: Array, keeper, area: Rect2i, store) -> bool:
	if mine.is_empty() or keeper == null or store == null:
		return false
	var gone := false
	var reach := area.grow(PLAYERS_REACH)
	for s in mine:
		var st := state(s)
		if st == "set" or not reach.has_point(pos_of(s)):
			continue
		var got := take_catch(world, defs, keeper, s, NO_HAND)
		if not got.is_empty():
			_put_by(world, defs, keeper, area, store)
		if st == "broke":
			world.structures.erase(s)
			gone = true
		world.record("snare_seen_to", [keeper.id, world.pc], _with({"got": got, "was": st}, {"trap": FISH} if String(s.type) == FISH else NONE))
	return gone


## The household's hunters: alive, not the player, practised at hunting, not keeping a covenant
## against it today, in id order.
static func _hunters(world, defs, people: Array) -> Array:
	var out := []
	var Covenant = Lazy.l("res://sim/systems/covenant.gd")
	for o in people:
		if o.id == world.pc or not o.alive or o.kind != "person" or bool(o.ai.get("undead", false)):
			continue
		if float(o.skills.get("hunting", 0.0)) < LINE_LEVEL:
			continue
		if Covenant.process_refusal(world, defs, o, "set_snare") != "":
			continue
		out.append(o)
	return out


## The catch taken out of a villager's line (`take_catch` into NO_HAND) put away: each thing in a
## store at home that takes it (the meat's store, a pelt where pelts go), else the line's store.
static func _put_by(world, defs, keeper, area: Rect2i, store) -> void:
	var Places = Lazy.l("res://sim/systems/places.gd")
	for st in NO_HAND:
		var to = _taker(world, defs, keeper, area, store, String(st.item))
		Inventory.add(to.storage if to != null else keeper.inventory, String(st.item), int(st.qty))   # (0.96: nowhere takes it: the keeper carries it)
	NO_HAND.clear()


## 0.96 (invariants: "the root cellar holds snare, which it doesn't take"): a store at home that takes
## `item` (Places.store_for), else the line's store if it takes it, else null.
static func _taker(world, defs, keeper, area: Rect2i, store, item: String):
	var Places = Lazy.l("res://sim/systems/places.gd")
	var to = Places.store_for(world, defs, keeper, area, item)
	if to != null:
		return to
	return store if store != null and Places.accepts(defs, store, item) else null


static func _store(world, defs, keeper, area: Rect2i, hid: String):
	var Places = Lazy.l("res://sim/systems/places.gd")
	if keeper != null:
		var s = Places.store_for(world, defs, keeper, area, MEAT_ITEM)
		if s != null:
			return s
	var list: Array = Places.stores(world, defs, area)
	return list[0] if not list.is_empty() else null


## A snare for the line: one from the stores at home, else one a hunter carries, else made there and
## then from a pole and a rope (or three bundles of reeds twisted into one) from the stores, as the
## player makes one. True if there is one to set (taken out of the ledger with what made it).
## Whether `_snare_for` would find or make one (the same tests, nothing taken).
## 1.6: `cut`, what of it isn't in the stores can be cut about home.
static func _snare_to_hand(world, defs, hunters: Array, area: Rect2i, t := TYPE, cut := false) -> bool:
	var item := String(KINDS.get(t, KINDS[TYPE]).item)
	var stores: Array = Lazy.l("res://sim/systems/places.gd").stores(world, defs, area)
	for st in stores:
		if Inventory.count(st.storage, item) > 0:
			return true
	for o in hunters:
		if Inventory.count(o.inventory, item) > 0:
			return true
	var Supply = Lazy.l("res://sim/systems/supply.gd")
	return (_holding(stores, POLE, int(KINDS.get(t, KINDS[TYPE]).poles)) != null or (cut and not Supply.sources(world, defs, area, POLE).is_empty())) \
			and (_holding(stores, ROPE, 1) != null or _holding(stores, REEDS, REEDS_A_ROPE) != null or (cut and not Supply.sources(world, defs, area, REEDS).is_empty()))


## 1.6 (hides_about): `cut_for`, the household whose hunter cuts what the stores lack ("": nobody does).
static func _snare_for(world, defs, hunters: Array, area: Rect2i, store, t := TYPE, cut_for := "") -> bool:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var item := String(KINDS.get(t, KINDS[TYPE]).item)
	var poles := int(KINDS.get(t, KINDS[TYPE]).poles)   # (1.1: a fish trap takes two)
	var stores: Array = Places.stores(world, defs, area)
	for st in stores:
		if Inventory.count(st.storage, item) > 0:
			Inventory.take(st.storage, item, 1)
			world.ledger_change(item, -1)
			return true
	for o in hunters:
		if Inventory.count(o.inventory, item) > 0:
			Inventory.take(o.inventory, item, 1)
			world.ledger_change(item, -1)
			return true
	var pole = _holding(stores, POLE, poles)
	var rope = _holding(stores, ROPE, 1)
	var reeds = null if rope != null else _holding(stores, REEDS, REEDS_A_ROPE)
	if (pole == null or (rope == null and reeds == null)) and (cut_for == "" or not _snare_to_hand(world, defs, hunters, area, t, true)):
		return false
	if pole != null:
		Inventory.take(pole.storage, POLE, poles)
		world.ledger_change(POLE, -poles)
	else:
		_cut(world, defs, cut_for, area, POLE, poles)
	if rope != null:
		Inventory.take(rope.storage, ROPE, 1)
		world.ledger_change(ROPE, -1)
	elif reeds != null:
		Inventory.take(reeds.storage, REEDS, REEDS_A_ROPE)
		world.ledger_change(REEDS, -REEDS_A_ROPE)
	else:
		_cut(world, defs, cut_for, area, REEDS, REEDS_A_ROPE)
	_bump("made", 1, t)
	return true


static func _holding(stores: Array, item: String, n: int):
	for st in stores:
		if Inventory.count(st.storage, item) >= n:
			return st
	return null


## Where the household sets its next snare: woodland or meadow about home (within LINE_REACH of its
## area, outside it), nothing standing there, LINE_GAP from its other snares, the most game first
## (its ground x the land's game, a hash breaking ties so households differ). (-1, -1) for none.
static func _site(world, defs, hid: String, area: Rect2i, line: Array, t := TYPE) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_v := 0.0
	var reach := area.grow(LINE_REACH)
	var step := 1 if t == FISH else 2   # (1.1: a bank is a thin line: every tile)
	var d: int = Clock.day(world.time)
	var game := {}
	for y in range(reach.position.y, reach.end.y, step):
		for x in range(reach.position.x, reach.end.x, step):
			var p := Vector2i(x, y)
			if area.has_point(p) or not ground_ok(world, p, t) or world.structure_at(p) != null or not world.map.place_at(p).is_empty():
				continue
			if t == FISH and water_spot(world, p, true).x < 0:
				continue   # 1.3: no water off this bank a trap could go into and leave boats a way past
			var near := false
			for s in line:
				var q := pos_of(s)
				if maxi(absi(q.x - p.x), absi(q.y - p.y)) <= LINE_GAP:
					near = true
					break
			if near:
				continue
			var cell: int = Land.cell_of(world, defs, p)
			if not game.has(cell):
				game[cell] = game_at(world, defs, p, t)
			var v: float = ground(world, p, t) * float(game[cell]) * (1.0 + 0.2 * _roll(world, p.y * 4096 + p.x, d, SALT_SITE))
			if v > best_v + 1e-9 and (t == FISH or Lazy.l(GRAVES).ground_in(world, Rect2i(p, Vector2i.ONE)) == ""):   # 1.6: never on ground kept for the dead, or marked out for them (one there stopped a finished move)
				best_v = v
				best = p
	return best


# --- words ------------------------------------------------------------------------------------------

## The inspector's words for a snare: what it holds, and whose (`place_name`: the owning
## household's place as the screen names it, for a snare that isn't the player's).
static func words(world, defs, s: Dictionary, place_name := "") -> String:
	var st := state(s)
	var what := ""
	match st:
		"set":
			what = "set, nothing in it yet"
		"rabbit", "fish":
			var age: int = Clock.day(world.time) - Clock.day(int(s.get("snared", world.time)))
			var when := "today" if age <= 0 else ("yesterday" if age == 1 else "%d days ago" % age)
			if st == "fish":   # 1.1: a fish trap
				what = "holding fish caught %s: empty it before an otter does, or they spoil" % when
			else:
				what = "sprung on a rabbit %s: collect it before a fox does, or it spoils" % when
		"fox":
			what = "sprung, and a fox has had what it caught"
		"otter":
			what = "an otter has had what it caught"
		"spoiled":
			what = "sprung, and what it caught has spoiled"
		"broke":
			what = "broken: the fish got free" if String(s.get("type", "")) == FISH else "broken: a rabbit tore free"
	var pc = world.pc_entity()
	var whose := ""
	if pc != null and int(s.get("by", -1)) == int(pc.id):
		whose = "yours"
	elif pc != null and mine(world, pc, s):
		whose = "your household's"
	elif place_name != "":
		whose = "%s's" % place_name
	return "%s%s" % [what, (" (%s)" % whose) if whose != "" else ""]


## 1.6 (hides_about): `n` of `item` cut on the round and used there and then: the land about home gives
## it, as any gathering of it does (Land.draw_abstract).
static func _cut(world, defs, h: String, area: Rect2i, item: String, n: int) -> void:
	var pid := String(Lazy.l("res://sim/systems/supply.gd").sources(world, defs, area, item)[0])
	for o in defs.get_def("processes", pid).outputs:
		if String(o.item) == item:
			Land.draw_abstract(world, defs, h, pid, float(n) / float(o.qty))
