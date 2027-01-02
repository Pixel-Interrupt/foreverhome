extends RefCounted
## 0.62: rafts (the player: "rafts. A building that can move on water, hold one person (and their
## gear), and move one tile onto land. Isn't an item for inventory. Can be used by anyone. Can only
## be built one tile away from water. My thinking is - I can use the waterways as trade routes.")
##
##  - **Built** like any building (`raft` in data/structures/travel.json: 8 poles, 4 thatch, 3 hours
##    of construction, no plan), on open ground or the shallows (reeds, a ford) within the data's
##    `raft.reach` (1) tiles of water (`placement_refusal`, from `Building.placement_problem`).
##  - **Water** is any tile whose terrain is tagged `water`: the stream and the meres (which nobody
##    can walk on), the reeds and the fords (which they can). Walkers' routes are unchanged: water
##    stays unwalkable to anyone not aboard.
##  - **Boarding** (command `board {raft?}`): anyone in or beside a raft, arms free, out of a fight.
##    The raft is lifted out of `world.structures` while it is ridden and carried whole on the rider
##    as `ai.raft` (a structure dict, whole numbers and words, as a grave being carried is
##    `ai.carrying`: no format change), and the rider stands on its tile. One person a raft: while
##    it is ridden nobody else can reach it; what they carry comes with them (the pack as it is).
##  - **Going** (`walk_dir` aboard, and `walk_to` for routes): a step goes onto water with nothing
##    built on it (`floatable`: a bridge's deck is too low to pass under, another raft is in the
##    way), or, from the water, one tile up onto open dry ground (`beachable`): beached. From a
##    beached raft a step back onto the water floats it; a step on over land leaves the raft where
##    it is and walks on (the d-pad steps off by itself). Diagonals need both corners open water.
##    Pace: `raft.move_cost` (0.8) x `clock.tile_walk_seconds` a tile (a path's pace), x sqrt 2 on a
##    diagonal, slower only by the rider's own capacity (a cart's load and a limp don't slow a
##    raft). There is no current: up or down stream is the same (the map has no notion of flow).
##    Routes are found on a grid of their own (water open, land solid; `route`), the destination
##    opened if it is a beach, built things on the water closed for the one search.
##  - **Stepping off** (command `leave_raft`): on land, where the raft lies; on the water, onto the
##    first open bank beside (north, east, south, west, then the corners), the raft moored where it
##    floats. Either way it is back in `world.structures` at that tile (`index_structures`), drawn
##    there, and anyone may take it next: rafts are nobody's once left (no theft rule applies to
##    structures standing in the open, and none is added), though one standing in a village where
##    others live can't be taken down by an outsider (Dismantle's rule, as any building's).
##  - **Forced ashore** (`land`): someone aboard who leaves the bubble (Tiers.demote), dies
##    (Needs.die), is caught up in a fight's steps (Combat), or is in the world when the years are
##    skipped is set on the nearest open ground, the raft left on the water where they were.
##  - **Villagers**: anyone may board by the same command (parity), but villagers don't set out to:
##    one aboard whom the AI drives (an NPC, or the player in a bad spell) poles for the nearest
##    bank and steps off (`ai_tick`). Routing villagers' errands by water was left out.
##
## The invariants allow a rider's tile to be water (`Invariants`); the save carries `ai.raft`.
##
## 0.77 Viking: boats. A raft is one kind of boat; the longship and the coracle are others, on this
## same engine (data/structures/travel.json, each with a `raft` block):
##  - **Crew** (`raft.crew`, 1 if absent): whoever boards takes the helm and carries the boat as
##    `ai.raft`, as before. The helm may take up to crew - 1 more aboard (command `take_aboard {of}`,
##    someone beside them: a housemate or one of their band who agrees, `seat_refusal`): each is
##    marked `ai.crew` = the helm's id and listed in the boat's `crew` (ids, only while ridden),
##    stands on the helm's tile and is carried with it a step at a time (`moved`, from
##    Movement.tick: per tile stepped, nothing a frame). The crew don't walk or think aboard
##    (AI.tick_begin hands them to `crew_tick`); they step off with the helm, or on their own word
##    (`leave_raft`), or are put ashore (`put_ashore {of}`). `aboard` is true for the crew too.
##  - **A hold** (the boat's `storage`, a longship's): Store and Take aboard reach it (`hold`); it
##    goes where the boat goes and is counted with the items (Invariants).
##  - **A heading** (`raft.steers`, a longship's; command `set_heading {dx, dy}`): a walk with
##    `sail` [hx, hy, mx, my] (the heading, the last step's direction) one step long, and each
##    time a step lands Movement.tick asks `sail_on` for the next: of the three directions ahead
##    (within 45 degrees of the heading), the open water whose direction lies nearest the heading;
##    only if none, the two square to it (never straight back the way it came). Two as near as
##    each other with land between them are a fork it can't choose between: it stops. It stops too at a dead end, where the way on would leave the map (off the map stays
##    shut until there is somewhere to go), or when something is in the way. Never a step back
##    against the heading, so a voyage can't go round in circles. It holds to the water: a
##    heading never runs the boat up a bank. Under bridges and over fords as any boat goes. Why it
##    stopped is kept on the helm (`ai.sail_end`) for the screen.
##
## 0.82 (the designer: "I want the longship to be bigger - the one that can take three people. Make
## it three tiles long and pivot around the center tile. the other two tiles clip through
## everything, only the center tile actually has to go through the water. then people stand one on
## each tile."): a boat that carries three (`long`) is **drawn** three tiles long, lying along its
## facing, about its centre tile. The centre is still the boat's one place in the simulation: it
## alone must be on the water and is checked against bridges, banks and other boats; the bow and
## stern tiles (`hull_tiles`) are pictures only and pass over anything. Nothing about collision,
## routing, placement or the footprint changes. The facing (`face` [dx, dy], whole numbers, on the
## boat's dict: carried with `ai.raft` while ridden, left on the structure when moored; codec
## `STRUCTURE_KEYS`) is the direction of the boat's last step, set in `moved` per tile stepped; a
## boat from before it has none and lies east-west (`face_of`). The crew still stand on the helm's
## tile: the map draws them on the bow and the stern.

const Lazy := preload("res://sim/core/lazy.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")

const KEY := "raft"
const LAP := "lap"              # 1.0.2: on a companion's ai, its keeper's id while it rides aboard in their lap (`lap_on`)
const LAP_REACH := 6            # 1.0.2: tiles from its keeper a companion comes aboard from (at heel, or about them)
const CREW := "crew"            # 0.77: on a crew member's ai, the helm's id; on a ridden boat, the crew's ids
const RIDES := "rides"          # 1.7: on somebody asked aboard, when they have ridden along long enough (`_rides_on`)
const RIDE_ALONG := 4 * 3600    # ...this long after they were asked
const RIDER_EATS := 55.0        # 1.7: a rider this hungry or thirsty eats and drinks as they go (as one of a band out: Trip.follower_minute)
const RIDER_BEARS := 25.0       # ...and this far gone, with nothing aboard for it, they want off
const FACE := "face"            # 0.82: on a long boat's dict, the way it lies: [dx, dy], the direction of its last step
const LONG_CREW := 3            # 0.82: a boat that carries this many is three tiles long (drawn: `hull_tiles`)
const FACE_DEFAULT := Vector2i(1, 0)   # 0.82: a long boat with no facing yet (built, or from an older save) lies east-west
const SEAT_REGARD := 0.0        # 0.77: a housemate or band-mate comes aboard at the helm's asking if they think at least this of them
const BAND_REACH := 6           # 0.83.1: tiles from the helm a band member following them comes aboard from (`band_aboard`)
const STAY_ORDERS := ["camp", "wait", "free"]   # 0.83.1: band orders under which the band stays ashore
const DIRS8_SQUARE_FIRST := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
const DIRS8 := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
const ASHORE := "\u0001ashore"   # step_refusal: a step on over land from a beached raft (the caller steps off)
const AGROUND := "The raft is aground here. Let go, and press again to step off and walk on."   # 0.63: walk_dir with stay_aboard
const NONE := {}
const Cart := preload("res://sim/systems/oxcarts.gd")   # 1.5: the one that goes over land
const DIAGONAL := 1.41421356
const LANDING_SEARCH := 4000    # water tiles looked at, at most, for the nearest bank (the AI's)
const GROUND_SEARCH := 40       # tiles out, at most, for open ground to be set down on


static func is_raft(defs, s) -> bool:
	return s != null and defs.get_def("structures", String(s.type)).has("raft")


## 0.77: at the helm or one of the crew.
static func aboard(e) -> bool:
	return e != null and (e.ai.has(KEY) or e.ai.has(CREW))


## 0.77: at the helm (carrying the boat).
static func at_helm(e) -> bool:
	return e != null and e.ai.has(KEY)


## The raft someone is at the helm of (a structure dict), or null.
static func raft_of(e):
	return e.ai.get(KEY) if at_helm(e) else null


## 0.77: whoever is at the helm of the boat `e` is aboard (themself at the helm), or null.
static func helm_of(world, e):
	if e == null:
		return null
	if e.ai.has(KEY):
		return e
	if e.ai.has(CREW):
		var h = world.entities.get(int(e.ai[CREW]))
		return h if h != null and h.ai.has(KEY) else null
	return null


## 0.77: the boat `e` is aboard (the helm's), or null.
static func boat_of(world, e):
	var h = helm_of(world, e)
	return h.ai[KEY] if h != null else null


## 0.77: how many it carries, the helm included.
static func capacity(defs, s) -> int:
	return int(cfg(defs, String(s.type)).get("crew", 1)) if s != null else 0


## 0.77: the crew aboard a ridden boat (ids, the helm not counted).
static func crew_ids(s) -> Array:
	return s.get(CREW, []) if s != null else []


## 0.77: "raft", "longship", "coracle": the boat's own word.
static func word(defs, s) -> String:
	return String(defs.get_def("structures", String(s.type)).get("label", "raft")).to_lower() if s != null else "raft"


## 0.77: the hold of the boat `e` is aboard (its storage list's structure), or null.
static func hold(world, e):
	var b = boat_of(world, e)
	return b if b != null and b.has("storage") else null


static func cfg(defs, type: String) -> Dictionary:
	return defs.get_def("structures", type).get("raft", NONE)


## 0.82: a boat three tiles long (one that carries three: the longship).
static func long(defs, s) -> bool:
	return s != null and capacity(defs, s) >= LONG_CREW


## Drawn over three tiles, its middle the one tile it is on: a long boat, and 1.5 (oxcart_long) an oxcart.
static func drawn_long(defs, s) -> bool:
	return long(defs, s) or Cart.is_cart(s)


## 0.82: the way a boat lies (its last step's direction), east-west if it has none yet. 0.84
## (boats): north, south, east or west only (`square`): a facing saved on a diagonal before lies
## along its east-west part.
static func face_of(s) -> Vector2i:
	var f = s.get(FACE) if s != null else null
	if f is Array and f.size() == 2:
		var v := Vector2i(int(f[0]), int(f[1]))
		if v != Vector2i.ZERO and absi(v.x) <= 1 and absi(v.y) <= 1:
			return v if v.x == 0 or v.y == 0 else Vector2i(v.x, 0)
	return FACE_DEFAULT


## 0.84 (boats; the designer: "Drop the diagonal facings: N/S/E/W only (diagonals break too
## often)"): the square way a boat lies after a step `d` from lying `was`: `d` itself if it is
## square; on a diagonal, whichever of its two square parts is nearer the way it lay (so a boat
## working down a stair of corner steps keeps its line), the east-west part on a tie.
static func square(d: Vector2i, was: Vector2i) -> Vector2i:
	if d == Vector2i.ZERO:
		return was
	if d.x == 0 or d.y == 0:
		return d
	var ew := Vector2i(d.x, 0)
	var ns := Vector2i(0, d.y)
	return ns if ns.x * was.x + ns.y * was.y > ew.x * was.x + ew.y * was.y else ew


## 0.82: the tiles a boat is drawn over, [centre, bow, stern] (a long boat; one-tile boats just
## [centre]). Only the centre is the boat's place; the other two are its picture's. The centre is
## where it is moored, or `at` (a ridden boat's is its helm's tile: its `pos` is where it was boarded).
static func hull_tiles(defs, s, at := Vector2i(-1, -1)) -> Array:
	var c := at if at.x >= 0 else Vector2i(int(s.pos[0]), int(s.pos[1]))
	if not drawn_long(defs, s):
		return [c]
	var f := face_of(s)
	return [c, c + f, c - f]


## 0.82: a moored long boat whose bow or stern is drawn over `p` (one of the 8 tiles round it
## stands at its centre), or null: so a tap there finds the boat. A tap's worth of looking.
static func hull_over(world, defs, p: Vector2i):
	for d: Vector2i in DIRS8:
		var s = world.structure_at(p - d)
		if s != null and drawn_long(defs, s) and face_of(s) in [d, -d]:
			return s
	return null


static func water(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.has_tag(p, "water")


## Open water a raft may be taken onto: water, nothing built on it (no other raft, no jetty), or
## under a bridge (0.63: a river is a road; a bridge across it no longer cuts it in two).
static func floatable(world, p: Vector2i) -> bool:
	return water(world, p) and (world.structure_at(p) == null or world.bridge_at(p))


## 0.63: water under a bridge: a raft passes under it, but is never left there (the bridge stands
## on the tile: a raft moored under it would be a second thing built there).
static func under_bridge(world, p: Vector2i) -> bool:
	return water(world, p) and world.bridge_at(p)


## Open dry ground a raft may be run up onto: walkable, not water, nothing built or planned on it.
static func beachable(world, defs, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.walkable(p) and not world.map.has_tag(p, "water") \
			and world.structure_at(p) == null and not world.bridge_at(p) \
			and Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, p) == null


# --- building one -----------------------------------------------------------------------------------

## Why a raft can't be built at `p` ("" if it can): beyond Building's own rules (open ground, the
## shallows count), within `reach` tiles of water.
static func placement_refusal(world, defs, type: String, p: Vector2i) -> String:
	if type == Cart.TYPE:   # 1.5: on ground it can be driven from
		return Cart.bar(world, defs, p)
	var reach := int(cfg(defs, type).get("reach", 1))
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			if water(world, p + Vector2i(dx, dy)):
				return ""
	return "A raft is built at the water's edge: on the bank or in the shallows, beside the water."


# --- aboard -----------------------------------------------------------------------------------------

## Why `e` can't board raft `s` ("" if they can).
static func board_refusal(world, defs, e, s) -> String:
	if aboard(e):
		return "You're aboard already."
	if s == null or not is_raft(defs, s):
		return "There's no raft here."
	if e.pos == null or not _by(s, e.pos):
		return "Stand beside the %s first." % word(defs, s)
	if e.action != null and String(e.action.type) == "sleep":
		return "%s is asleep." % e.name
	if e.ai.has("carrying"):
		return "Your arms are full: set down what you carry first."
	if not e.combat.is_empty():
		return "Not in the middle of a fight."
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	for o in world.living_people():
		if o.id != e.id and o.kind == "person" and o.pos == at:
			return "%s is standing on it." % o.name
	if Cart.is_cart(s) and Cart.ox(world, s) == null:   # 1.5
		return "It wants a cow to pull it: lead one of yours to the cart and hitch her."
	return ""


## Whether `pos` is on `s` or beside it (1.6, cart_beside: an oxcart by its whole length).
static func _by(s, pos: Vector2i) -> bool:
	return Cart.beside(s, pos) if Cart.is_cart(s) else Rect2i(int(s.pos[0]), int(s.pos[1]), 1, 1).grow(1).has_point(pos)


## The rafts `e` stands on or beside, nearest first (then by id).
static func beside(world, defs, e) -> Array:
	var out := []
	if e.pos == null:
		return out
	for s in world.structures:
		if is_raft(defs, s) and _by(s, e.pos):
			out.append(s)
	out.sort_custom(func(a, b):
		var da := absi(int(a.pos[0]) - e.pos.x) + absi(int(a.pos[1]) - e.pos.y)
		var db := absi(int(b.pos[0]) - e.pos.x) + absi(int(b.pos[1]) - e.pos.y)
		return da < db if da != db else int(a.id) < int(b.id))
	return out


# --- 0.88: whose a boat is ----------------------------------------------------------------------------
# (playtest: "If I try to take someone else's longship or other water craft and they see it, they
# should become hostile or at least dislike me very much... Will let you decide on the details of
# 'whose' longship it is.")
#  - A boat is its builder's household's: `owner` on its dict (a home id: a village, a band's camp
#    "group:<id>", or "bed:<id>" for someone with no home), set when it is built (Building, Sea).
#  - A boat with no owner (built before, or its owner's people all gone) is the village it lies in or
#    beside (Hospitality.place_of) while anyone lives there; anywhere else it is nobody's: free.
#  - Boarding a free boat makes it the boarder's household's (`claim`). Taking someone else's is
#    theft (Theft.boat_taken): refused unless the command says `steal`; once taken it is the thief's
#    household's, and those it was taken from (`taken_from`) may take it back as their own.
#  - Your own household's boat, or a free one, boards as it always did.
# Both keys ride on the boat's dict (moored: the codec's structure keys; ridden: `ai.raft`), words
# only: no format change. Ties and cost: Hospitality.place_of, Places.members (the kept roster); a
# few lookups when someone boards or the Travel row is drawn, nothing per tick.

const OWNER := "owner"
const TAKEN := "taken_from"


## The living people a boat's owner stands for: a home's members, or the one of "bed:<id>".
static func keepers(world, owner: String) -> Array:
	if owner == "":
		return []
	if owner.begins_with("bed:"):
		var o = world.entities.get(int(owner.substr(4)))
		return [o] if o != null and o.alive and o.kind == "person" else []
	return Places.members(world, owner).filter(func(m): return m.kind == "person" and m.alive and not m.ai.has("undead"))


## Whose a boat is now ("" for nobody's): its owner while any of them live, else the village it lies
## in or beside while anyone lives there.
static func holder(world, defs, s) -> String:
	if s == null:
		return ""
	var o := String(s.get(OWNER, ""))
	if o != "" and not keepers(world, o).is_empty():
		return o
	var p: String = Lazy.l("res://sim/systems/hospitality.gd").place_of(world, s)
	return p if p != "" and not keepers(world, p).is_empty() else ""


## The home `e` counts as their own for boats: their home id, or "bed:<id>" with none.
static func home_of(world, e) -> String:
	var h := Places.home_id(world, e)
	return h if h != "" else "bed:%d" % int(e.id)


## Whose a boat is as far as `e` is concerned: "" when it is free to them (nobody's, their own
## household's, or theirs to take back), else the owner's home id.
static func owner_for(world, defs, s, e) -> String:
	var o := holder(world, defs, s)
	if o == "" or e == null:
		return ""
	var mine := home_of(world, e)
	if o == mine or o == _own(e) or String(s.get(TAKEN, "")) == mine:
		return ""
	return o


## 1.1 (longship_own_steal; the designer: "warning for stealing my own longship"): "bed:<id>", the
## owner a boat gets when its boarder has no home on that map (away on another land), is still that
## person's own once they have a home again: their longship wasn't theirs back at Isolation.
static func _own(e) -> String:
	return "bed:%d" % int(e.id)


## "Brackenford", "the Hollowoak band", "Bree": a boat's owner in words.
static func owner_words(world, owner: String) -> String:
	if owner.begins_with("bed:"):
		var o = world.entities.get(int(owner.substr(4)))
		return String(o.name) if o != null else "someone"
	return Places.mid(world, owner)


## The words refusing a boat that isn't `e`'s ("" if it is free to them).
static func theirs_refusal(world, defs, e, s) -> String:
	var o := owner_for(world, defs, s, e)
	if o == "":
		return ""
	return "That %s belongs to %s. Taking it would be stealing." % [word(defs, s), owner_words(world, o)]


## The `board` command: onto raft `sid` (or the nearest beside them). 0.88: a boat that isn't theirs
## (`owner_for`, as `for_e` sees it: a band boarding the boats near its leader asks as the leader) is
## refused unless `steal`; taken, it is theft (Theft.boat_taken) and the thief's household's after.
static func board(world, defs, e, sid := -1, steal := false, for_e = null) -> String:
	var s = null
	for r in beside(world, defs, e):
		if sid < 0 or int(r.id) == sid:
			s = r
			break
	if s == null and sid >= 0:
		for r in world.structures:
			if int(r.id) == sid:
				s = r
	var why := board_refusal(world, defs, e, s)
	if why != "":
		return why
	var theirs := owner_for(world, defs, s, for_e if for_e != null else e)
	if theirs != "" and not steal:
		return theirs_refusal(world, defs, for_e if for_e != null else e, s)
	var robbed: Array = keepers(world, theirs) if theirs != "" else []
	world.structures.erase(s)
	world.index_structures(defs)
	s.erase(CREW)
	e.ai[KEY] = s
	e.pos = Vector2i(int(s.pos[0]), int(s.pos[1]))
	if Cart.is_cart(s) and Cart.ox(world, s) != null:
		Cart.ox(world, s).ai[Cart.DRIVER] = int(e.id)
	e.action = null
	world.record("boarded_raft", [e.id], {"structure": int(s.id), "x": e.pos.x, "y": e.pos.y})
	lap_on(world, e)
	if theirs != "":
		s[TAKEN] = theirs
		s[OWNER] = home_of(world, e)
		Lazy.l("res://sim/systems/theft.gd").boat_taken(world, defs, e, s, theirs, robbed)
		if Cart.is_cart(s):   # 1.5: the cow in the shafts goes with it
			Cart.taken(world, e, s)
	elif holder(world, defs, s) == "" or String(s.get(TAKEN, "")) == home_of(world, for_e if for_e != null else e) \
			or String(s.get(OWNER, "")) == _own(for_e if for_e != null else e):   # (1.1: their own from a homeless stretch: their household's again)
		s[OWNER] = home_of(world, for_e if for_e != null else e)   # a free boat boarded is the boarder's household's (a band's, its leader's); one taken back is theirs again
		s.erase(TAKEN)
	return ""


# --- 0.77: the crew ---------------------------------------------------------------------------------

## Why `o` can't come aboard the boat `h` is at the helm of ("" if they can). `asked`: at the
## helm's asking (a housemate or band-mate who thinks well enough of them); otherwise they chose to
## (a raider taking their place in their band's longship).
static func seat_refusal(world, defs, h, o, asked := true) -> String:
	if not at_helm(h):
		return "You're not at the helm of a boat."
	var s: Dictionary = h.ai[KEY]
	if o == null or o == h or o.kind != "person" or not o.alive:
		return "There's nobody to take aboard."
	if aboard(o):
		return "%s is aboard already." % o.name
	if crew_ids(s).size() + 1 >= capacity(defs, s):
		return "The %s carries %d: there's no room for %s." % [word(defs, s), capacity(defs, s), o.name] if capacity(defs, s) > 1 \
				else "The %s carries one." % word(defs, s)
	if o.pos == null or h.pos == null or maxi(absi(o.pos.x - h.pos.x), absi(o.pos.y - h.pos.y)) > 1:
		return "%s would have to be beside you." % o.name
	if o.tier != 1 or o.id == world.pc:
		return "%s can't come aboard." % o.name
	if o.action != null and String(o.action.type) == "sleep":
		return "%s is asleep." % o.name
	if not o.combat.is_empty() or (o.hostile and not _crew_of(o, h)):
		return "Not in the middle of a fight."
	if o.ai.has("carrying"):
		return "%s's arms are full." % o.name
	if not asked:
		return ""
	if o.in_break or o.ai.has("raid"):
		return "%s has other things on their mind." % o.name
	var Places = Lazy.l("res://sim/systems/places.gd")
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var home: String = Places.home_id(world, h)
	var g = Groups.group_of(world, h)
	var og = Groups.group_of(world, o)
	if not ((home != "" and Places.home_id(world, o) == home) or (g != null and og != null and int(g.id) == int(og.id))):
		return "Only your household or your band will come aboard with you."
	if Lazy.l("res://sim/systems/social.gd").opinion(world, o.id, h.id) < SEAT_REGARD:
		return "%s won't %s with you." % [o.name, "ride" if Cart.is_cart(s) else "sail"]
	return ""


## 0.91.1: a raider whose voyage this helm sails (`raid.sea.helm`): hostile as their party is
## once one of them nears the place (Raids.refresh_hostile), which is no fight to keep them off
## their own longship (four-way walking brought the crew to the boat after the party turned).
static func _crew_of(o, h) -> bool:
	return o.ai.has("raid") and int(o.ai.raid.get("sea", {}).get("helm", -1)) == int(h.id)


## The `take_aboard` command (and a raider taking their place, `asked` false): `o` aboard the
## helm's boat, on the helm's tile, their walk or work let go.
static func seat(world, defs, h, o, asked := true) -> String:
	var why := seat_refusal(world, defs, h, o, asked)
	if why != "":
		return why
	_seat_now(world, h, o)
	if asked:
		o.ai[RIDES] = world.time + RIDE_ALONG
	return ""


static func _seat_now(world, h, o) -> void:
	var s: Dictionary = h.ai[KEY]
	if not s.has(CREW):
		s[CREW] = []
	s[CREW].append(o.id)
	o.ai[CREW] = h.id
	o.pos = h.pos
	o.action = null
	world.record("came_aboard", [o.id, h.id], {"structure": int(s.id)})
	lap_on(world, o)


## 0.83.1 (the designer: "if someone's in my band and I get on a longship, they should get on the
## longship. If I get off the longship, they should get off the longship. Can't viking if people
## don't get on the longship."): the player's band comes aboard with them. Those who can (`band_crew`),
## nearest first, seated to the boat's capacity; the rest keep following on the shore. They agreed to
## follow, so no asking and no regard. The ones seated.
static func band_aboard(world, defs, h) -> Array:
	var out := []
	if not at_helm(h):
		return out
	var s: Dictionary = h.ai[KEY]
	for o in band_crew(world, defs, h):
		if crew_ids(s).size() + 1 >= capacity(defs, s):
			break
		_seat_now(world, h, o)
		out.append(o)
	return out


## 0.83.1: who of the band `h` leads would come aboard with them now, nearest first (then by id):
## following them (of the band they lead, or out with them), within BAND_REACH, in the bubble,
## awake, alive, not in a fight or a break, not aboard, arms free. None while the band is told to
## camp, wait or take free time (they stay).
static func band_crew(world, defs, h) -> Array:
	var out := []
	if h == null or h.pos == null:
		return out
	var Orders = Lazy.l("res://sim/systems/orders.gd")
	if h.ai.has("sally") and Orders.word(h) in STAY_ORDERS:
		return out
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var cands: Array = Orders.following(world, h) if h.ai.has("sally") else []
	var g = Groups.group_of(world, h)
	if g != null and Groups.leader_id(g) == h.id:
		for m in Groups.members(world, g):
			if not cands.has(m):
				cands.append(m)
	for o in cands:
		if o == h or o.kind != "person" or not o.alive or o.pos == null or o.tier != 1 or o.id == world.pc:
			continue
		if aboard(o) or o.in_break or o.hostile or not o.combat.is_empty() or o.ai.has("carrying"):
			continue
		if o.action != null and String(o.action.type) == "sleep":
			continue
		if maxi(absi(o.pos.x - h.pos.x), absi(o.pos.y - h.pos.y)) > BAND_REACH:
			continue
		out.append(o)
	out.sort_custom(func(a, b):
		var da := maxi(absi(a.pos.x - h.pos.x), absi(a.pos.y - h.pos.y))
		var db := maxi(absi(b.pos.x - h.pos.x), absi(b.pos.y - h.pos.y))
		return da < db if da != db else a.id < b.id)
	return out


## A step of the helm landed (from `from`): the crew are carried with it (per tile stepped); 0.82:
## a long boat now lies the way it stepped.
static func moved(world, defs, h, from: Vector2i) -> void:
	var s = h.ai.get(KEY)
	if s == null:
		return
	var cart: bool = Cart.is_cart(s)
	if cart:
		Cart.moved(world, h)
	if h.pos != null and h.pos != from and (cart or long(defs, s)):
		var d := square(Vector2i(signi(h.pos.x - from.x), signi(h.pos.y - from.y)), face_of(s))   # 0.84: square ways only
		if face_of(s) != d or not s.has(FACE):
			s[FACE] = [d.x, d.y]
	_lap_follow(world, h)
	if not s.has(CREW):
		return
	for cid in s[CREW]:
		var o = world.entities.get(int(cid))
		if o != null:
			o.pos = h.pos
			_lap_follow(world, o)


## One of the crew off: out of the boat's list, set on `at` (the helm's tile, the bank, or the
## nearest ground when forced).
static func _crew_off(world, h, o, at: Vector2i) -> void:
	o.ai.erase(CREW)
	o.ai.erase(RIDES)
	if h != null and h.ai.has(KEY):
		var s: Dictionary = h.ai[KEY]
		s[CREW] = crew_ids(s).filter(func(i): return int(i) != o.id)
		if s[CREW].is_empty():
			s.erase(CREW)
	if at.x >= 0:
		o.pos = at
	o.action = null
	o.ai["next_think"] = 0
	o.ai["idle_until"] = 0
	lap_off(world, o)


## Everyone of the crew off with the helm (onto `at`, else the nearest ground to it). 0.83.1: the
## player's crew each onto a free tile beside it where there is one (`_off_beside`), not all on one.
static func _all_off(world, h, at: Vector2i) -> void:
	var s = h.ai.get(KEY)
	if s == null:
		return
	var taken := [at]
	for cid in crew_ids(s).duplicate():
		var o = world.entities.get(int(cid))
		if o == null:
			continue
		var spot := at
		if spot.x < 0 or not world.map.walkable(spot):
			spot = nearest_ground(world, h.pos)
		elif h.id == world.pc:
			spot = _off_beside(world, spot, taken)
			taken.append(spot)
		_crew_off(world, h, o, spot)
		world.record("left_raft", [o.id], {"x": o.pos.x, "y": o.pos.y})
	s.erase(CREW)


## 0.83.1: a dry open tile beside `at` (N, E, S, W, then the corners) not in `taken` and nobody
## standing there; `at` itself if none.
static func _off_beside(world, at: Vector2i, taken: Array) -> Vector2i:
	for d in DIRS8_SQUARE_FIRST:
		var p: Vector2i = at + d
		if p in taken or not world.map.walkable(p) or world.map.has_tag(p, "water") or world.structure_at(p) != null:
			continue
		if world.living_people().any(func(o): return o.pos == p and o.kind == "person"):
			continue
		return p
	return at


## The `put_ashore {of}` command: the helm lets one of the crew off where they could step off.
static func put_ashore(world, defs, h, o) -> String:
	if not at_helm(h) or o == null or not o.ai.has(CREW) or int(o.ai[CREW]) != h.id:
		return "They're not aboard with you."
	var why := leave_refusal(world, defs, h)
	if why != "":
		return why
	_crew_off(world, h, o, leave_spot(world, defs, h))
	world.record("left_raft", [o.id], {"x": o.pos.x, "y": o.pos.y})
	return ""


## AI.tick_begin, for one of the crew: they ride. Aboard a boat that is gone (never seen), ashore.
static func crew_tick(world, defs, e) -> void:
	var h = helm_of(world, e)
	if h == null or not h.alive or not crew_ids(h.ai[KEY]).has(e.id):
		land(world, defs, e)
		return
	if e.pos != h.pos:
		e.pos = h.pos
	_rider_minute(world, defs, h, e)


## 1.7 (riders_get_off; the designer: "My guard wanted to leave but was trapped on the oxcart until I let them off - NPCs
## should be able to get off the oxcart on their own if they want. Make that a rule for transportation"): a rider eats and
## drinks from their pack and the hold as they go, and steps off by themselves once they have no reason to ride, or a hunger,
## thirst, or weariness nothing aboard will see to, as soon as there is ground to step onto. Nobody does it mid-water.
## Driven by: the rider's own needs, and whom they follow. Over-optimised: nothing to gain by it; a helm who keeps people
## aboard past their needs loses them at the next bank.
static func _rider_minute(world, defs, h, e) -> void:
	if e.id == world.pc or e.ai.has("vision") or e.ai.has("raid") or not e.combat.is_empty() or not h.combat.is_empty() \
			or (e.action != null and String(e.action.type) == "sleep"):
		return
	var wants := false
	for need in ["water", "food"]:
		if e.needs.has(need) and float(e.needs[need]) < RIDER_EATS:
			if Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "satisfy", "need": need, "who": e.id, "ai": true}) != "" and float(e.needs[need]) < RIDER_BEARS:
				wants = true
	if float(e.needs.get("rest", 100.0)) < RIDER_BEARS:
		wants = true
	if not wants and _rides_on(world, h, e):
		return
	var at := _step_down(world, defs, h)
	if at.x < 0:
		return
	_crew_off(world, h, e, at)
	world.record("left_raft", [e.id], {"x": e.pos.x, "y": e.pos.y, "own": 1, "from": int(h.id)}, h.id == world.pc)


## Whether `e` has reason to go on riding with `h`: of their band or following them, or asked aboard within the last
## RIDE_ALONG (asked again, they stay on).
static func _rides_on(world, h, e) -> bool:
	if int(e.ai.get("follow", NONE).get("l", -1)) == h.id:
		return true
	var g = Lazy.l("res://sim/systems/groups.gd").group_of(world, e)
	if g != null and g == Lazy.l("res://sim/systems/groups.gd").group_of(world, h):
		return true
	return world.time < int(e.ai.get(RIDES, 0))


## Ground somebody could step down onto beside what `h` has the helm of; (-1, -1) for none.
static func _step_down(world, defs, h) -> Vector2i:
	if h.pos == null or under_bridge(world, h.pos):
		return Vector2i(-1, -1)
	if Cart.driving(h) or not water(world, h.pos):
		var p := _off_beside(world, h.pos, [h.pos])
		return p if p != h.pos else Vector2i(-1, -1)
	return leave_spot(world, defs, h)


## Where `e` would stand stepping off: where they are on land; else the first open bank beside
## them (N, E, S, W, then the corners) that no shut door keeps them from; (-1, -1) for none.
static func leave_spot(world, defs, e) -> Vector2i:
	if e.pos == null:
		return Vector2i(-1, -1)
	if Cart.driving(e):
		return e.pos if Cart.parkable(world, defs, e.pos) else Vector2i(-1, -1)
	if not water(world, e.pos):
		return e.pos
	var Doors = Lazy.l("res://sim/systems/doors.gd")
	for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var p: Vector2i = e.pos + d
		if world.map.walkable(p) and not world.map.has_tag(p, "water") and world.structure_at(p) == null and Doors.step_refusal(world, defs, e, e.pos, p) == "":
			return p
	for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var p: Vector2i = e.pos + d   # the shallows will do (reeds, a ford): walkable, and not built on
		if world.map.walkable(p) and world.structure_at(p) == null and Doors.step_refusal(world, defs, e, e.pos, p) == "":
			return p
	return Vector2i(-1, -1)


## Why `e` can't step off the raft here ("" if they can).
static func leave_refusal(world, defs, e) -> String:
	if not aboard(e):
		return "You're not on a raft."
	if not at_helm(e):   # 0.77: one of the crew steps off where the helm could
		var h = helm_of(world, e)
		return "" if h == null else leave_refusal(world, defs, h)
	if e.action != null and String(e.action.type) == "sleep":
		return "%s is asleep." % e.name
	if Cart.driving(e):   # 1.5
		return "" if leave_spot(world, defs, e).x >= 0 else "The cart can't be left here: drive on to open ground first."
	if e.pos != null and under_bridge(world, e.pos):   # 0.63
		return "Not under the bridge: pole out from under it first."
	if leave_spot(world, defs, e).x < 0:
		return "There's no bank to step onto here: pole the raft to the shore first."
	return ""


## The `leave_raft` command: off the raft, which stays where it is.
static func leave(world, defs, e) -> String:
	var why := leave_refusal(world, defs, e)
	if why != "":
		return why
	if not at_helm(e):   # 0.77: one of the crew, off onto the bank beside; the boat sails on
		var h = helm_of(world, e)
		_crew_off(world, h, e, leave_spot(world, defs, h) if h != null else nearest_ground(world, e.pos))
		world.record("left_raft", [e.id], {"x": e.pos.x, "y": e.pos.y})
		return ""
	var spot := leave_spot(world, defs, e)
	_all_off(world, e, spot)
	_set_down(world, defs, e, e.pos)
	e.pos = spot
	e.action = null
	world.record("left_raft", [e.id], {"x": e.pos.x, "y": e.pos.y})
	lap_off(world, e)
	return ""


## Forced ashore (out of the bubble, dead, a fight's step, the years skipped): the raft is left
## where they are and they are set on the nearest open ground. Nothing if they aren't aboard.
static func land(world, defs, e) -> void:
	if e != null and e.ai.has(CREW) and not e.ai.has(KEY):   # 0.77: one of the crew, set ashore; the boat goes on
		var h = helm_of(world, e)
		var p: Vector2i = nearest_ground(world, e.pos) if e.pos != null and not world.map.walkable(e.pos) else (e.pos if e.pos != null else Vector2i(-1, -1))
		_crew_off(world, h, e, p)
		return
	if not aboard(e) or e.pos == null:
		if aboard(e):
			_all_off(world, e, Vector2i(-1, -1))
			e.ai.erase(KEY)   # (no place on the map: the raft is lost with them; never seen)
			lap_off(world, e)
		return
	var at: Vector2i = e.pos
	_all_off(world, e, nearest_ground(world, at) if not world.map.walkable(at) else at)
	if Cart.driving(e):   # 1.5: on the nearest ground it can stand on
		var park: Vector2i = Cart.park_near(world, defs, at, GROUND_SEARCH)
		_set_down(world, defs, e, park if park.x >= 0 else at)
	elif under_bridge(world, at):   # 0.63: never left under a bridge: on the nearest open water beside it
		var free := _open_water_near(world, at)
		if free.x < 0:
			e.ai.erase(KEY)   # (nowhere on the water to leave it: lost; never seen)
		else:
			_set_down(world, defs, e, free)
	else:
		_set_down(world, defs, e, at)
	if not world.map.walkable(at):
		var p := nearest_ground(world, at)
		if p.x >= 0:
			e.pos = p
	if e.action != null and String(e.action.type) == "walk":
		e.action = null
	lap_off(world, e)


# --- 1.0.2: a companion rides in its keeper's lap ---------------------------------------------------
## The designer: "please make sure my companion dog gets on board longships, rafts, and coracles when I
## do - they don't need their own spot, they can sit on my lap. Make sure they eat from the ship stores
## if they get hungry." Whoever boards (at the helm or seated as crew), their companion within
## LAP_REACH tiles comes aboard with them: `ai.lap` = the keeper's id (a whole number: the save carries
## it), on the keeper's tile, carried with them a step at a time (`moved`), taking no seat (the boat's
## crew list and its capacity are people only). It steps off with them, wherever they step off or are
## put ashore (`lap_off`). Aboard, its minute is `lap_tick` (from Animals._think): it stays put, and
## hungry, it eats one of what it eats from the boat's or the cart's hold, else (1.6, lap_eats_pack) from its
## keeper's pack, through the ledger, as it eats from a store at home (Pets._to_larder). Parity: anyone's companion, the player's or a
## villager's. Ties and cost: the companion bond, the crew's carrying, the hold; a bond lookup per
## boarding, per step of a boat, and per minute of a companion aboard. No draw on world.rng.
static func lap_on(world, p) -> void:
	if p == null or p.pos == null:
		return
	var a = Lazy.l("res://sim/systems/companion.gd").companion_of(world, p)
	if a == null or a.pos == null or a.tier != 1 or a.hostile or not a.combat.is_empty() or a.ai.has(LAP):
		return
	if maxi(absi(a.pos.x - p.pos.x), absi(a.pos.y - p.pos.y)) > LAP_REACH:
		return
	a.ai[LAP] = int(p.id)
	a.pos = p.pos
	a.ai.erase("seek")
	a.ai.erase("larder")
	a.ai.erase("trail")


## `p`'s companion, if it rides in their lap, off it: on their tile where that is dry ground, else the
## nearest open ground to it.
static func lap_off(world, p) -> void:
	if p == null:
		return
	var a = Lazy.l("res://sim/systems/companion.gd").companion_of(world, p)
	if a == null or int(a.ai.get(LAP, -1)) != int(p.id):
		return
	a.ai.erase(LAP)
	_lap_ashore(world, a, p.pos)


static func _lap_ashore(world, a, at) -> void:
	var spot = at if at != null else a.pos
	if spot == null:
		return
	if not world.map.walkable(spot):
		var g := nearest_ground(world, spot)
		if g.x >= 0:
			spot = g
	a.pos = spot


static func _lap_follow(world, p) -> void:
	var a = Lazy.l("res://sim/systems/companion.gd").companion_of(world, p)
	if a != null and int(a.ai.get(LAP, -1)) == int(p.id):
		a.pos = p.pos


## Whether `a` rides in someone's lap aboard now (a keeper aboard, alive): the invariants' and the
## map's question.
static func in_lap(world, a) -> bool:
	if a == null or not a.ai.has(LAP):
		return false
	var k = world.entities.get(int(a.ai[LAP]))
	return k != null and k.alive and aboard(k)


## A companion's minute aboard (Animals._think, after its hunger): true while it rides. Its keeper
## ashore or gone (never seen: they step off through `lap_off`), it is off the lap, on dry ground.
static func lap_tick(world, defs, e) -> bool:
	if not e.ai.has(LAP):
		return false
	var k = world.entities.get(int(e.ai[LAP]))
	if k == null or not k.alive or not aboard(k) or k.pos == null:
		e.ai.erase(LAP)
		_lap_ashore(world, e, e.pos)
		return false
	e.pos = k.pos
	var Pets = Lazy.l("res://sim/systems/pets.gd")
	if not Pets.hungry(defs, e):
		return true
	var s = boat_of(world, k)
	var Inv = Lazy.l("res://sim/systems/inventory.gd")
	var eats: Array = Lazy.l("res://sim/systems/companion.gd").tames(defs, e).get("eats", [])
	for from in [s.get("storage", []) if s != null else [], k.inventory]:   # the hold first; 1.6 (lap_eats_pack): then its keeper's pack
		var at := eats.find_custom(func(i): return Inv.count(from, String(i)) > 0)
		if at >= 0:
			var it := String(eats[at])
			world.ledger_change(it, -int(Inv.take(from, it, 1).qty))
			e.ai["fed_at"] = world.time
			e.ai["fed_day"] = Lazy.l("res://sim/core/clock.gd").day(world.time)
			e.needs["food"] = 100.0
			e.ai.erase("pet_called")
			world.record("fed_itself", [e.id], {"animal": e.animal, "item": it, "hold": 1})
			break
	return true


## Everyone aboard set ashore (before the years are skipped).
static func land_all(world, defs) -> void:
	for id in world.entity_ids():
		var e = world.entities[id]
		if at_helm(e):
			land(world, defs, e)
	for id in world.entity_ids():   # 0.77: (any of a crew left over: never seen)
		if world.entities[id].ai.has(CREW):
			land(world, defs, world.entities[id])


static func _set_down(world, defs, e, at: Vector2i) -> void:
	var s: Dictionary = e.ai[KEY]
	e.ai.erase(KEY)
	s.erase(CREW)
	s["pos"] = [at.x, at.y]
	if Cart.is_cart(s) and Cart.ox(world, s) != null:
		Cart.ox(world, s).ai.erase(Cart.DRIVER)
		Cart.ox(world, s).pos = at
	world.structures.append(s)
	world.index_structures(defs)


## 0.63: the nearest open water with nothing over it (no bridge), ring by ring, or (-1, -1).
static func _open_water_near(world, from: Vector2i) -> Vector2i:
	for r in range(1, GROUND_SEARCH + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if water(world, p) and world.structure_at(p) == null:
					return p
	return Vector2i(-1, -1)


## The nearest walkable tile with nothing built on it, ring by ring, or (-1, -1).
static func nearest_ground(world, from: Vector2i) -> Vector2i:
	for r in range(1, GROUND_SEARCH + 1):
		var best := Vector2i(-1, -1)
		var best_d := 1e9
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if world.map.walkable(p) and world.structure_at(p) == null:
					var d := Vector2(dx, dy).length()
					if d < best_d:
						best = p
						best_d = d
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


# --- going ------------------------------------------------------------------------------------------

## Why a raft can't go from `from` to the neighbouring `to` ("" if it can; ASHORE for a step on
## over land from a beached raft, which steps off).
static func step_refusal(world, defs, e, from: Vector2i, to: Vector2i) -> String:
	if Cart.driving(e):
		return Cart.step_refusal(world, defs, e, from, to)
	if not world.map.in_bounds(to):
		return "That's beyond the edge of the land."
	if from.x != to.x and from.y != to.y:
		if not (floatable(world, Vector2i(to.x, from.y)) and floatable(world, Vector2i(from.x, to.y))):
			return "The raft can't cut across that corner."
	if floatable(world, to):
		return _rider_at(world, e, to)
	if water(world, to):
		return "%s is in the way on the water." % _thing_at(world, defs, to)
	if not water(world, from):
		if world.map.walkable(to):
			return ASHORE
		return "The raft goes no further onto land."
	if beachable(world, defs, to):
		return _rider_at(world, e, to)
	if not world.map.walkable(to):
		return "The raft can't land there: the bank is too steep or overgrown."
	return "%s is in the way: the raft can't come ashore there." % _thing_at(world, defs, to)


## "The field", "A plan", "The bridge": what stands on `p`, for a refusal's words.
static func _thing_at(world, defs, p: Vector2i) -> String:
	var s = world.structure_at(p)
	if s != null:
		return "The %s" % String(defs.get_def("structures", String(s.type)).label).to_lower()
	if world.bridge_at(p):
		return "The bridge"
	var pl = Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, p)
	if pl != null:
		return "A plan for a %s" % String(defs.get_def("structures", String(pl.type)).label).to_lower()
	return "Something"


## "" unless someone else is aboard a raft on `p` (two rafts never share a tile). 0.84 (boats): but
## a leader whose band is taken to the boats sails through its boats (they keep near it, and in a
## channel one boat wide the leader would never get past them).
static func _rider_at(world, e, p: Vector2i) -> String:
	for o in world.living_people():
		if o.id != e.id and o.pos == p and aboard(o) and not _of_convoy(world, e, o):
			return "%s's raft is there." % o.name
	return ""


static func _of_convoy(world, e, o) -> bool:
	if not e.ai.has("order") or String(e.ai.order.get("o", "")) != "board":
		return false
	var Orders = Lazy.l("res://sim/systems/orders.gd")
	var h = helm_of(world, o)
	return h != null and Orders.leader_for(world, h) == e


## Game seconds for the raft's step from `from` to `to`.
static func step_seconds(world, defs, e, from: Vector2i, to: Vector2i) -> int:
	if Cart.driving(e):
		return Cart.step_seconds(world, defs, e, to)
	var r = raft_of(e)
	var mc := float(cfg(defs, String(r.type)).get("move_cost", 1.0)) if r != null else 1.0
	var s: float = float(defs.config.clock.tile_walk_seconds) * mc
	if from.x != to.x and from.y != to.y:
		s *= DIAGONAL
	return maxi(1, roundi(s / maxf(Needs.capacity(defs, e), 0.05)))


## A route for the raft from where `e` is to `to`: [Vector2i] not counting the start, [] if none.
static func route(world, defs, e, to: Vector2i) -> Array:
	if Cart.driving(e):
		return Cart.route(world, defs, e.pos, to)
	return route_from(world, defs, e.pos, to)


## 0.77: the same from any tile (a band's longship where it lies, for its raid: systems/sea.gd).
static func route_from(world, defs, from: Vector2i, to: Vector2i) -> Array:
	if from == to or not world.map.in_bounds(to) or not world.map.in_bounds(from):
		return []
	if not (floatable(world, to) or (water(world, from) and beachable(world, defs, to)) or (beachable(world, defs, to) and _beside_water(world, to))):
		return []
	var g := _grid(world.map)
	var changed := []   # [point, was solid]
	for p: Vector2i in _built_on_water(world):
		if p != from and not g.is_point_solid(p):
			g.set_point_solid(p, true)
			changed.append([p, false])
	for p: Vector2i in [from, to]:
		if g.is_point_solid(p) and (p == from or beachable(world, defs, p)):
			g.set_point_solid(p, false)
			changed.append([p, true])
	var path: Array = g.get_id_path(from, to)
	for c in changed:
		g.set_point_solid(c[0], c[1])
	if path.is_empty():
		return []
	path.remove_at(0)
	# a route may cross land only at its two ends: the beach it leaves and the one it makes for
	for i in range(0, path.size() - 1):
		if not water(world, path[i]):
			return []
	return path


static func _beside_water(world, p: Vector2i) -> bool:
	for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		if water(world, p + d):
			return true
	return false


## The water tiles something stands on (rafts moored; 0.63: not bridges, which a raft passes
## under): closed to a raft's route.
static func _built_on_water(world) -> Array:
	var out := []
	for p: Vector2i in world._structure_at:
		if water(world, p) and not world.bridge_at(p):
			out.append(p)
	return out


## The rafts' route grid for a map: its water open, its land solid; one kept (the world's map).
static var _grid_key := []
static var _grid_kept: AStarGrid2D = null

static func _grid(map) -> AStarGrid2D:
	var key := [map.get_instance_id(), map.worked_sig]
	if _grid_kept != null and _grid_key == key:
		return _grid_kept
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, map.width, map.height)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER   # 0.91.1: four ways, as walking (Pathing.build)
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.update()
	var wet := []
	for i in map.terrain_ids.size():
		wet.append("water" in map._tags[i])
	var cells: PackedByteArray = map.cells
	var w: int = map.width
	for y in map.height:   # a run of a row at a time, as Pathing.build fills its grid
		var row: int = y * w
		var x := 0
		while x < w:
			var t: int = cells[row + x]
			var x0 := x
			x += 1
			while x < w and cells[row + x] == t:
				x += 1
			if not wet[t]:
				g.fill_solid_region(Rect2i(x0, y, x - x0, 1), true)
	_grid_key = key
	_grid_kept = g
	return g


## The `walk_to` command aboard: a route over the water (and a tile up a bank at its end).
static func walk_to(world, defs, e, to: Vector2i) -> String:
	if not at_helm(e):
		return "You're aboard: the helm steers."   # 0.77
	var path := route(world, defs, e, to)
	if path.is_empty():
		return "The cart can't get there: woods, rock, water, and fords stop it." if Cart.driving(e) else "The %s can't get there: it keeps to the water, and a tile up the bank." % word(defs, e.ai[KEY])
	var steps := []
	for p: Vector2i in path:
		steps.append([p.x, p.y])
	e.action = {"type": "walk", "path": steps, "progress": 0}
	return ""


# --- villagers -----------------------------------------------------------------------------------

## Someone aboard whom the AI drives: off at once if they can, else poling for the nearest bank.
static func ai_tick(world, defs, e) -> void:
	if e.ai.has(CREW) and not e.ai.has(KEY):   # 0.77: one of the crew rides
		crew_tick(world, defs, e)
		return
	if e.ai.has("raid") and e.ai.raid.has("sea"):   # 0.77: a raider at the helm of their band's longship (systems/sea.gd)
		Lazy.l("res://sim/systems/sea.gd").helm_tick(world, defs, e)
		return
	if Cart.driving(e) and Lazy.l("res://sim/systems/haulage.gd").drive(world, defs, e):   # 1.5: a village's trader at the reins
		return
	if e.ai.has("follow") and convoy_tick(world, defs, e):   # 0.84: one of a band taken to the boats, following the leader's
		return
	if e.action != null and String(e.action.type) in ["walk", "sleep"] and not (String(e.action.type) == "walk" and e.action.path.is_empty()):
		return
	if leave_refusal(world, defs, e) == "":
		leave(world, defs, e)
		e.ai["next_think"] = 0
		e.ai["idle_until"] = 0
		return
	var to := nearest_landing(world, defs, e)
	if to.x < 0 or walk_to(world, defs, e, to) != "":
		land(world, defs, e)   # nowhere to pole to (never seen): set ashore


## 0.84 (boats; the designer: "a band order that sends members to board the boats near the player,
## and the boarders follow the player's boat"): a helm following a leader whose band is under Take to
## the boats (Orders `board`). True when it took the minute; false to step ashore as ever (no such
## order, or the leader has stepped off since they were seen aboard: `ai.convoy`).
##  - its crew still on the way (Orders.crew_coming), for CREW_WAIT at most since the order: it waits;
##  - the leader not aboard yet (never seen so) and within BOAT_REACH x 2: it waits for them;
##  - the leader aboard: it keeps near their boat, over the water (`walk_to`, a route found again only
##    when the leader has moved off from where it was making for: at most one a minute), holding
##    still within CONVOY_NEAR of them. Out of reach (no route), it waits where it is.
const CONVOY_NEAR := 2
static func convoy_tick(world, defs, e) -> bool:
	var Orders = Lazy.l("res://sim/systems/orders.gd")
	var l = Orders.leader_for(world, e)
	if l == null or Orders.word(l) != "board" or l.pos == null or e.pos == null:
		e.ai.erase("convoy")
		return false
	var C = Lazy.l("res://sim/systems/combat.gd")
	var o: Dictionary = Orders.of(l)
	if not aboard(l):
		if e.ai.has("convoy") or C.dist(e.pos, l.pos) > Orders.BOAT_REACH * 2:
			e.ai.erase("convoy")
			return false   # (stepped off, or gone on without the boats: ashore, and follow)
		_hold(e)
		return true
	var s: Dictionary = e.ai[KEY]
	if world.time - int(o.get("t", 0)) < Orders.CREW_WAIT and Orders.crew_coming(world, l, int(s.get("id", -1))):
		_hold(e)
		return true
	e.ai["convoy"] = 1
	var g := _going(l)
	var ahead: bool = (e.pos.x - l.pos.x) * g.x + (e.pos.y - l.pos.y) * g.y > 0
	if C.dist(e.pos, l.pos) <= CONVOY_NEAR and not ahead:
		_hold(e)
		return true
	var a = e.action
	if a != null and String(a.type) == "walk" and not a.get("path", []).is_empty():
		var last: Array = a.path[-1]
		if C.dist(Vector2i(int(last[0]), int(last[1])), l.pos) <= CONVOY_NEAR:
			return true   # (on the way to them already)
	var to := _water_by(world, e, l.pos, _going(l))
	if to.x < 0 or walk_to(world, defs, e, to) != "":
		_hold(e)
	return true


static func _hold(e) -> void:
	if e.action != null and String(e.action.type) == "walk":
		e.action = null


## 0.84: the way the leader's boat is going: its heading while it sails one, else the way it lies.
static func _going(l) -> Vector2i:
	var a = l.action
	if a != null and String(a.get("type", "")) == "walk" and a.get("sail") is Array:
		return Vector2i(signi(int(a.sail[0])), signi(int(a.sail[1])))
	return face_of(l.ai.get(KEY))


## 0.84: open water within CONVOY_NEAR of `at` that no other boat is on and that isn't ahead of the
## leader's way `going` (never in its path), nearest `e` (then the first in ring order), or (-1, -1).
static func _water_by(world, e, at: Vector2i, going := Vector2i.ZERO) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for dy in range(-CONVOY_NEAR, CONVOY_NEAR + 1):
		for dx in range(-CONVOY_NEAR, CONVOY_NEAR + 1):
			var p := at + Vector2i(dx, dy)
			if p == at or dx * going.x + dy * going.y > 0 or not floatable(world, p) or under_bridge(world, p) or _rider_at(world, e, p) != "":
				continue
			var d := absi(p.x - e.pos.x) + absi(p.y - e.pos.y)
			if d < best_d:
				best = p
				best_d = d
	return best


## The nearest open bank a raft at `e.pos` can be beached on, by a search over the water.
static func nearest_landing(world, defs, e) -> Vector2i:
	var seen := {e.pos: true}
	var frontier := [e.pos]
	var n := 0
	while not frontier.is_empty() and n < LANDING_SEARCH:
		var next := []
		for p: Vector2i in frontier:
			n += 1
			for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
				var q: Vector2i = p + d
				if seen.has(q):
					continue
				seen[q] = true
				if beachable(world, defs, q):
					return q
				if floatable(world, q):
					next.append(q)
		frontier = next
	return Vector2i(-1, -1)


# --- 0.77: a heading --------------------------------------------------------------------------------

## Why `e` can't set the boat on a heading ("" if they can).
static func heading_refusal(world, defs, e) -> String:
	if not at_helm(e):
		return "You'd have to be aboard a longship or a coracle, at the helm." if not aboard(e) else "The helm steers."
	if not bool(cfg(defs, String(e.ai[KEY].type)).get("steers", false)):
		return "A %s holds no heading: pole it with the pad." % word(defs, e.ai[KEY])
	if e.action != null and String(e.action.type) == "sleep":
		return "%s is asleep." % e.name
	if not e.combat.is_empty():
		return "Not in the middle of a fight."
	return ""


## The `set_heading {dx, dy}` command: off along the water that way. "" when under way, else why
## not (the first step: the heading leads nowhere from here).
static func set_heading(world, defs, e, dir: Vector2i) -> String:
	var why := heading_refusal(world, defs, e)
	if why != "":
		return why
	if dir == Vector2i.ZERO:
		return "Which way?"
	e.ai.erase("sail_end")
	var a := {"type": "walk", "path": [], "progress": 0, "sail": [dir.x, dir.y, dir.x, dir.y]}
	e.action = a
	if not sail_on(world, defs, e, a):
		e.action = null
		var said := end_words(String(e.ai.get("sail_end", "")), word(defs, e.ai[KEY]))
		e.ai.erase("sail_end")
		return said
	return ""


## Movement.tick, a step of a voyage landed (or the first): the next tile onto `a.path`, true; or
## the voyage is over, why kept on `ai.sail_end`, false. Per tile stepped.
static func sail_on(world, defs, e, a: Dictionary) -> bool:
	var got: Array = next_on_heading(world, defs, e, a)
	if got[0] != "":
		e.ai["sail_end"] = String(got[0])
		world.record("voyage_ended", [e.id], {"why": String(got[0]), "x": e.pos.x, "y": e.pos.y})
		return false
	var d: Vector2i = got[2]
	a.path = [[got[1].x, got[1].y]]
	a.sail[2] = d.x
	a.sail[3] = d.y
	return true


## The next tile on the heading from where `e` is: ["", tile, direction], or [why, ...] (why one of
## "fork", "edge", "end"). First the three directions ahead (within 45 degrees of the heading);
## only if none of them is open water, the two square to it, never back the way the last step
## came. Every step gains ground along the heading or runs square to it without turning back, so
## a voyage can't go round in circles. Two as near the heading as each other are one stretch of
## water if they touch (side by side, or corner to corner with the far corner water too: wide
## water, either will do), else a fork.
static func next_on_heading(world, defs, e, a: Dictionary) -> Array:
	var h := Vector2i(int(a.sail[0]), int(a.sail[1]))
	var m := Vector2i(int(a.sail[2]), int(a.sail[3]))
	var hn := Vector2(h).normalized()
	var p: Vector2i = e.pos
	var ahead := []
	var square := []
	for d: Vector2i in DIRS8:
		var dt: int = d.x * h.x + d.y * h.y
		if dt > 0:
			ahead.append(d)
		elif dt == 0 and d != -m:
			square.append(d)
	for ring in [ahead, square]:
		var best := []
		for d: Vector2i in ring:
			var q: Vector2i = p + d
			var sc := Vector2(d).normalized().dot(hn)
			if not world.map.in_bounds(q):
				best.append([sc, q, d, true])   # the water runs on off the map: no further (until there is somewhere to go)
				continue
			if not floatable(world, q) or step_refusal(world, defs, e, p, q) != "":
				continue
			best.append([sc, q, d, false])
		if best.is_empty():
			continue
		best.sort_custom(func(x, y): return x[0] > y[0] if x[0] != y[0] else Vector2(x[2]).dot(Vector2(m)) > Vector2(y[2]).dot(Vector2(m)))
		if bool(best[0][3]):
			return ["edge", p, m]
		if _forks(world, p, best):
			# 0.84 (boats): a dead-end nub of one tile is no way at all: asked only where it would
			# otherwise stop at a fork (so the tile straight ahead at a shore is still taken)
			var on := best.filter(func(b): return bool(b[3]) or _deep(world, p, b[1]))   # (0.96: a branch two tiles deep is no way either)
			if not on.is_empty() and on.size() < best.size():
				best = on
				if bool(best[0][3]):
					return ["edge", p, m]
			if _forks(world, p, best):
				return ["fork", p, m]   # two ways as near the heading as each other, and not one water: no telling which
		return ["", best[0][1], best[0][2]]
	return ["end", p, m]


## Two ways (sorted, best first) as near the heading as each other, and not one water.
static func _forks(world, p: Vector2i, best: Array) -> bool:
	if best.size() < 2 or float(best[1][0]) < float(best[0][0]) - 0.01 or bool(best[1][3]):
		return false
	var q0: Vector2i = best[0][1]
	var q1: Vector2i = best[1][1]
	var gap := Vector2i(absi(q0.x - q1.x), absi(q0.y - q1.y))
	return not (maxi(gap.x, gap.y) <= 1 and (mini(gap.x, gap.y) == 0 or water(world, q0 + q1 - p)))   # side by side, or corner to corner with water at the far corner


## 0.84 (boats; the designer: "A river-following boat sometimes stops at a 'fork' that is only a
## single side tile of water sticking out. Treat a dead-end one-tile nub as not a fork."): whether
## the water at `q` (beside `p`) goes on anywhere `p` couldn't step to itself: a tile square to it,
## open water (or off the map's edge), two steps or more from `p`. A boat going to `q` and on gets
## somewhere only through such a tile (a corner step from `q` needs both its corners open, and one
## of those is such a tile), so without one `q` is a nub: a single tile of water sticking out.
static func _leads_on(world, p: Vector2i, q: Vector2i) -> bool:
	for d: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var r: Vector2i = q + d
		if maxi(absi(r.x - p.x), absi(r.y - p.y)) < 2:
			continue
		if not world.map.in_bounds(r) or floatable(world, r):
			return true
	return false


## 0.96 (the designer: "a fork only 2 tiles deep is ignored; 3+ deep stops and asks the player"):
## whether the water at `q` (beside `p`) runs on at least FORK_DEPTH tiles from `p`: a walk over
## open water from `q`, square steps (as a boat goes round a corner), never back beside `p`, within
## FORK_DEPTH of `p`, reaching a tile FORK_DEPTH away (or the map's edge). Two tiles out and no
## further is a bay, not a way. At most (2 x FORK_DEPTH + 1) squared tiles looked at, only where a
## voyage would otherwise stop at a fork.
const FORK_DEPTH := 3

static func _deep(world, p: Vector2i, q: Vector2i) -> bool:
	var seen := {q: true}
	var st := [q]
	while not st.is_empty():
		var c: Vector2i = st.pop_back()
		for d: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var r: Vector2i = c + d
			if seen.has(r):
				continue
			seen[r] = true
			var far := maxi(absi(r.x - p.x), absi(r.y - p.y))
			if far < 2 or far > FORK_DEPTH:
				continue
			if not world.map.in_bounds(r):
				return true
			if not floatable(world, r):
				continue
			if far >= FORK_DEPTH:
				return true
			st.append(r)
	return false


## Why a voyage stopped, in words.
static func end_words(why: String, boat := "longship") -> String:
	match why:
		"fork":
			return "The water forks here; the %s waits for you to choose." % boat
		"edge":
			return "The water runs on off the edge of the map: no further that way."
		"blocked":
			return "Something is in the way on the water: the %s stops." % boat
		"end":
			return "The water goes no further that way: the %s stops." % boat
	return "The %s stops." % boat


## "north-east" for a heading.
static func heading_words(dx: int, dy: int) -> String:
	var ns := "north" if dy < 0 else ("south" if dy > 0 else "")
	var ew := "east" if dx > 0 else ("west" if dx < 0 else "")
	return ns + ("-" if ns != "" and ew != "" else "") + ew
