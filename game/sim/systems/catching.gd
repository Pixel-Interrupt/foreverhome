extends RefCounted
## Success catches (1.6, success_catches; the designer: "from ants and bees: simple rules each, complex
## together"). Somebody seen coming home loaded makes others keener on the same work and the same spot;
## somebody coming home with nothing cools them.
##
## - What each has seen is their own (`ai.caught`): in the bubble it is whoever stands within SEE tiles as a
##   load goes into the store, the player's load too; away from the player, the whole village (kept on it, and what somebody goes by
##   until they have seen for themselves).
## - It fades by FADE a day.
## - Of the foods they might go for, one they are keen on counts for up to SWAY more, and one that let
##   somebody down up to SWAY less (`mult`): a second-best patch nearly as good is worth following a
##   neighbour to, a poor one never is. In the bubble they make for the spot the load came from.
## - And a village's project by whose hands it would be done: seeing ore come in makes a village keener on
##   ore (Backing.likes).
## So a good patch has a rush on it, the rush strips it, the late come home with nothing, and it is let be.
##
## Not for the hungry: with little in store at home, everybody goes for the best food there is.
##
## Driven by: what people see with their own eyes; the household's want of food (Priorities, Hands).
## Over-optimised: everybody follows the first good load, and strips the patch in a few days: the ground
## under it is worked out (Land), and the rest of the land about home goes unwatched.
## Ties and cost: the foods' own ranking (Chronicle.rank_by_land, AI._nearest_food_spot, Tiers._gather), Land,
## and the store. A few sums a food round. State, whole numbers: `ai.caught`
## {process: hundredths, less than nothing when it let them down}, `ai.caught_at` {process: [x, y]}, `ai.caught_d`, the day it last faded;
## `ai.load_home`, [process, x, y, rounds], what somebody is bringing home.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const SEEN := "caught"
const SEEN_AT := "caught_at"
const SEEN_DAY := "caught_d"
const LOAD := "load_home"
const FADE := 0.8
const SWAY := 0.15          # the most a food is worth more, or less, for what they have seen
const LOADED := 25          # hundredths keener for a full load seen
const EMPTY := 30           # ...and cooler for one come home with nothing
const FULL_ROUNDS := 4.0    # rounds of picking that make a load
const AN_HOUR := 0.25      # the hourly tier: an hour's part of a round
const GOOD := 0.6           # the day step: the ground giving this share of its best, a good load
const POOR := 0.3           # ...and this little, next to nothing
const SEE := 10
const SPOT_REACH := 40      # tiles somebody will go to the spot itself
const NONE := {}

static var off := false     # (for tools: everybody weighs the land for themselves)


## What `pid` counts for to `e`, for what they have seen: 1 - SWAY to 1 + SWAY.
static func mult(world, e, pid: String) -> float:
	var ai := _of(world, e)
	if off or not ai.has(SEEN) or not ai[SEEN].has(pid):
		return 1.0
	return 1.0 + SWAY * float(ai[SEEN][pid]) / 100.0 * pow(FADE, maxi(0, Clock.day(world.time) - int(ai.get(SEEN_DAY, 0))))


## What somebody has seen: their own, or while they have seen nothing themselves, the talk of the village.
static func _of(world, e) -> Dictionary:
	if e == null:
		return NONE
	if e.tier == 1 and e.ai.has(SEEN):
		return e.ai
	var hid: String = Places.home_id(world, e)
	return world.entities[int(world.place_ids[hid])].ai if hid != "" and world.place_ids.has(hid) else NONE


## The most `mult` could come to (for a search that stops when nothing further could beat what it has).
static func most() -> float:
	return 1.0 if off else 1.0 + SWAY


## `o` (or, away from the player, a village) has seen somebody come home from `pid`, `by` hundredths the keener (or cooler) for it; `at`, the spot.
static func saw(world, o, pid: String, by: int, at = null) -> void:
	var today: int = Clock.day(world.time)
	var seen := {}
	var days: int = maxi(0, today - int(o.ai.get(SEEN_DAY, today)))
	for k in o.ai.get(SEEN, NONE):
		var v := int(float(o.ai[SEEN][k]) * pow(FADE, days))
		if v != 0:
			seen[k] = v
	seen[pid] = clampi(int(seen.get(pid, 0)) + by, -100, 100)
	o.ai[SEEN] = seen
	o.ai[SEEN_DAY] = today
	var spots := {}
	for k in o.ai.get(SEEN_AT, NONE):
		if int(seen.get(k, 0)) > 0 and k != pid:
			spots[k] = o.ai[SEEN_AT][k]
	if at != null and by > 0:
		spots[pid] = [int(at.x), int(at.y)]
	if spots.is_empty():
		o.ai.erase(SEEN_AT)
	else:
		o.ai[SEEN_AT] = spots


# --- the day step --------------------------------------------------------------------------------

## `e`'s food round at `pid` is over (Chronicle.food_round): `n` brought home, off ground giving `land` of its best (`share`: the
## hourly tier's, an hour of the round).
static func home_day(world, e, pid: String, n: int, land: float, share := 1.0) -> void:
	if off:
		return
	var by := LOADED if n > 0 and land >= GOOD else (-EMPTY if n <= 0 or land < POOR else 0)
	if by == 0:
		return
	var hid: String = Places.home_id(world, e)
	if hid != "" and world.place_ids.has(hid):
		saw(world, world.entities[int(world.place_ids[hid])], pid, roundi(by * share))


# --- the bubble ----------------------------------------------------------------------------------

## A round of `pid` picked at `source` (Work, wild ground): it is on its way home.
static func gathered(_world, e, pid: String, source) -> void:
	if off or source == null:
		return
	var l: Array = e.ai.get(LOAD, [])
	e.ai[LOAD] = [pid, int(source.x), int(source.y), (int(l[3]) if not l.is_empty() and String(l[0]) == pid else 0) + 1]


## `e` has put something in a store: those about see the load.
static func put_away(world, e) -> void:
	if off or not e.ai.has(LOAD) or e.pos == null:
		return
	var l: Array = e.ai[LOAD]
	e.ai.erase(LOAD)
	var by := roundi(LOADED * minf(1.0, float(l[3]) / FULL_ROUNDS))
	for o in world.bubble():
		if o.kind == "person" and o.alive and o.id != world.pc and o.pos != null and maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y)) <= SEE \
				and not (o.action is Dictionary and String(o.action.get("type", "")) == "sleep"):
			saw(world, o, String(l[0]), by, Vector2i(int(l[1]), int(l[2])))


## `e` went for food and there was none to be had: what they were keen on is gone cold, for them and whoever they tell at home.
static func nothing(world, e) -> void:
	if off or not e.ai.has(SEEN):
		return
	for pid in e.ai[SEEN].keys():
		if int(e.ai.get(SEEN, NONE).get(pid, 0)) > 0:
			for o in Places.members(world, Places.home_id(world, e)):
				if o.tier == 1 and o.id != world.pc and o.kind == "person" and o.alive:
					saw(world, o, String(pid), -EMPTY)


## Where `e` starts to look for `pid`: the spot a load was seen come from, if it is in reach, else where they stand.
static func look_from(world, e, pid: String) -> Vector2i:
	if off or not e.ai.has(SEEN_AT) or not e.ai[SEEN_AT].has(pid) or mult(world, e, pid) <= 1.0:
		return e.pos
	var at := Vector2i(int(e.ai[SEEN_AT][pid][0]), int(e.ai[SEEN_AT][pid][1]))
	return at if maxi(absi(at.x - e.pos.x), absi(at.y - e.pos.y)) <= SPOT_REACH else e.pos
