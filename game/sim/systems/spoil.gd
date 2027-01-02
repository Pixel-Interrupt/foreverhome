extends RefCounted
## 1.2 Industrial, piece 1 (ground_wreck; the designer, 2026-12-21: "Industrial villages can mine extra
## stone by wrecking the ground, leaving it unusable for anything else"; 2026-12-24: it "heals slowly
## over decades").
##
##  - **Digging it out** (data: `dig_out_ground`, kind "take" so nothing that seeks a gathering goes
##    for it): Do -> "Dig the ground out" (offered with a pickaxe on you) beside or on grass, meadow, or rock (terrain tag `dig`), a
##    day's hard work (eight hours, a pickaxe quicker) for 14 stone (a quarry round's 4, three and a
##    half times over) and, at a quarter of the spots (most beside ore), now and then ore
##    (`finds`); 1.3 (charcoal_seams; the designer: "a chance of getting charcoal seams when you dig
##    up the land, about equal with iron ore"): at another quarter of the spots (its own hash), as
##    often, a seam of coal, which is charcoal (what the smelt burns; told "from a seam of coal").
##    Driven by nothing new: a mining village digs for its stone want, and the coal feeds its smelt
##    (HomeCrafts: charcoal at home is had, so nobody chars wood for it). Over-optimised: every
##    tile dug for it is spoil and strains the land (below). The source tile becomes **spoil** (`clears_to`, Work.work_out, kept in the homestead
##    entity's `ai.worked` as all worked ground is): walkable, slow going, no tag anything gathers by,
##    no building on it (Building.placement_problem; 1.3, pit_allows: camp things, `makeshift`, may
##    stand there) and nothing growing on it (Wilding passes it over). Never under a path, a plan, a
##    grave, or a building (`refusal`).
##  - **One pit** (1.3, pit_look and pit_slow): spoil tiles side by side are drawn as one pit
##    (TileArt's "pit" blob family: each piece picked from its eight neighbours when the terrain is
##    planned), and a tile with any neighbour not spoil is the pit's edge, slower going
##    (`edge_move_cost` in the data) than its floor (`move_cost`): Map._edge, kept per tile as the
##    ground changes, read by Map.move_cost for everyone (Movement, the route grid). Ties and cost:
##    needs and intents (the walk every errand pays), the land's balance (a wrecked land is hard going);
##    a 3x3 recount when a tile is dug or heals, one lookup a step, nothing a frame.
##  - **The land's strain** (systems/strain.gd, magic's balance): a tile dug out adds WRECK_STRAIN at
##    once to the land it lies in, and every spoil tile adds SPOIL_STRAIN_DAY a day while it lasts, so
##    a village that wrecks its ground strains its land as one that leans on magic does (crops slow and
##    sour, the dead grow restless), and tending the land or letting it rest answers it the same way.
##  - **Healing** (`day`): each spoil tile greens back to grass HEAL_YEARS to HEAL_YEARS + HEAL_SPREAD
##    years after it was dug (a hash of the tile: no draw), wherever it lies.
##  - **Industrial villages** (`village_day`): once a day, a village keen to clear its land (Bent's
##    `clears`, stone and iron's) that is short of stone (under STONE_LOW at home), not of the
##    player's household, and with nobody of it in the bubble, digs out a tile on WRECK_CHANCE of
##    days (a hash), at most one every WRECK_REST days: the nearest rock (else grass or meadow) within
##    WRECK_REACH of its area and outside it, by its best builder, the round by the numbers
##    (Work.yield_of, Work.finds), the stone and ore into its stores. Parity both ways: the player
##    digs it out by the same process.
##
##    1.5 (rubble_runs_out): any village not against it digs too when a plan of its waits on stone and
##    there is none left to quarry or pick in its reach (`short_of_stone`).
##
##  - **Holding back** (1.3, century_strain; the century run: an industrial village dug its land past
##    what it bears, decades of spoil kept it soured, the dead walked and its people died): a
##    village weighs its want to dig by what it knows of the land it would dig in (`wary`, 0..1;
##    its own, as a rule): the most any of its grown folk knows the land to bear
##    (Strain.known_strain: a reader reads it from the first, word carried, soured land anyone
##    sees), or the strain the spoil standing in that land will hold it at, in plain sight
##    (`coming`), as a share of the strain at which the land is first felt (`felt_from`). Its
##    chance a day is WRECK_CHANCE x (1 - wary): continuous, no switch; a land at rest with a pit
##    or two digs as before, a land near the felt line hardly at all. Driven by:
##    the stone want and the village's keenness to clear (as before), weighed by the land's balance.
##    Over-optimised: a village that digs past what its land bears still gets the restless dead;
##    now it sees it coming and eases off. Tending the land (the rite, from rite_from) carries
##    eight or nine spoil tiles' daily strain (rite_restores 1.5 a day and more for a mage,
##    against 0.2 a tile), twice that beside standing stones; past that only rest (the spoil
##    greening back) answers it.
##
##  - **Magic fails by it** (1.5, scarred_land_costs; the designer, 2026-12-27: "Scarring land by digging it
##    up should cause magic and oaksinging to fail nearby, proportionally. There needs to be a downside to
##    strip mining the map"): `scarred` is how dug up the ground within SCAR_REACH tiles of a spot is, 0..1,
##    each spoil tile weighing less the further off; a spell cast or a song sung there fails up to SCAR_FAILS
##    of the time, in proportion (Strain.on_cast; Oaksong.falters): its price paid, nothing done. Tending the
##    land never fails: it is the answer. The same for everyone. Driven by: the stone want still digs; a
##    village holds off by the share of its grown folk who cast or sing (`chance`), and a caster by a badly
##    scarred home casts only for need (Strain.holds_back). Over-optimised: ground stripped for its stone
##    loses its healers', keepers', and oaksingers' work about it for twenty years and more.
##
## State, whole numbers and words only: the homestead entity's `ai.spoil` ["x,y,day", ...] (the day
## each tile was dug); a place entity's `ai.wreck_d` (the day it last dug). Ties and cost: the worked
## ground list, the land's strain, Bent's clearing keenness, Places' stores; one pass a day over the
## spoil list (tens of tiles at most) and a hash a village; nothing a tick.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SPOIL := "spoil"
const PROCESS := "dig_out_ground"
const KEY := "spoil"             # the homestead entity's ai: ["x,y,day", ...]
const LAST := "wreck_d"          # a place entity's ai: the day it last dug out ground
const WRECK_STRAIN := 4.0        # strain at once for a tile dug (a cast's price x per_drain is ~0.5-2)
const SPOIL_STRAIN_DAY := 0.2    # strain a day for each spoil tile standing (rest_per_day heals 0.5)
const HEAL_YEARS := 20           # spoil greens back this many years after it was dug...
const HEAL_SPREAD := 20          # ...and up to this many more (by the tile)
const WRECK_KEEN := 0.25         # Bent.clears at least this: a village that digs out ground
const STONE_LOW := 30            # ...while it has fewer stone than this at home
const WRECK_CHANCE := 0.3        # ...on this share of days (a hash of the place and the day)
const WRECK_REST := 4            # ...at most one tile every this many days
const WRECK_REACH := 12          # tiles out from its area it looks for ground to dig
const SCAR_REACH := 8            # 1.5: tiles about a spot whose dug-out ground troubles magic there
const SCAR_FULL := 12.0          # ...so many tiles of it close by: as bad as it gets
const SCAR_FAILS := 0.5          # ...and then this share of spells and songs fail
const NO_LIST := []


static func _home(world):
	return world.entities.get(world.homestead)


## The spoil tiles standing: [[Vector2i, day dug], ...].
static func tiles(world) -> Array:
	var out := []
	var h = _home(world)
	if h == null:
		return out
	for r in h.ai.get(KEY, NO_LIST):
		var b := String(r).split(",")
		if b.size() == 3:
			out.append([Vector2i(int(b[0]), int(b[1])), int(b[2])])
	return out


## Why `source` can't be dug out ("" if it can): a path, a plan, a grave, or a building on it. `worn_too`: a path only
## worn by feet may be.
static func refusal(world, defs, source: Vector2i, worn_too := false) -> String:
	if world.built_over(source) or world.structure_at(source) != null:
		return "Something stands there."
	var Paths = Lazy.l("res://sim/systems/paths.gd")
	var kind := String(Paths.at(world, source))
	if (kind != "" and not (worn_too and Paths.worn(defs, kind))) or world.map.terrain_at(source) in ["path", "village_ground"]:
		return "Not on a path."
	if Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, source) != null:
		return "Something is laid out there."
	if Lazy.l("res://sim/systems/graves.gd").ground_refusal(world, Rect2i(source, Vector2i.ONE)) != "":
		return "Not on the burial ground."
	return ""


## 1.7.1 (dig_worn_path; the designer: "dig out the ground doesn't work on paths. partially worn ground counts as a
## path"): what somebody standing at `e.pos` digs out, [the tile, why not ("" when it can be)]: the ground underfoot,
## or else the first beside them that may be. A path feet wore is no more than bare ground, and is dug like it; a laid
## path underfoot is taken up first. (A village picking its own ground keeps off both: `refusal`.)
static func site(world, defs, e, around: Array, tag: String) -> Array:
	var Paths = Lazy.l("res://sim/systems/paths.gd")
	var here := String(Paths.at(world, e.pos))
	if here != "" and not Paths.worn(defs, here):
		return [null, "Take up the %s first: Build, under Paths." % Paths.label(defs, here).to_lower()]
	var why := ""
	for off: Vector2i in around:
		var p: Vector2i = e.pos + off
		if not world.map.has_tag(p, tag) or Lazy.l("res://sim/systems/work.gd").depleted(world, p, PROCESS):
			continue
		var no := refusal(world, defs, p, true)
		if no == "":
			return [p, ""]
		if why == "":
			why = no
	return [null, why if why != "" else "Nothing to dig here."]


## From Work.work_out, a tile turned to spoil: kept with the day it was dug, and the land strained.
static func on_worked(world, defs, p: Vector2i) -> void:
	Lazy.l("res://sim/systems/paths.gd").unwear(world, defs, p)   # 1.7.1 (dig_worn_path)
	var h = _home(world)
	if h != null:
		var list: Array = h.ai.get(KEY, []).duplicate()
		list.append("%d,%d,%d" % [p.x, p.y, Clock.day(world.time)])
		h.ai[KEY] = list
	Lazy.l("res://sim/systems/land.gd")._rev += 1   # 1.6 (game_shuns_scars, pits_foul_water): the land's yields there are poorer from now
	_strain(world, defs, p, WRECK_STRAIN)


static func _strain(world, defs, p: Vector2i, amount: float) -> void:
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	if Strain.cfg(defs).is_empty():
		return
	var place: String = Strain.place_at(world, defs, p)
	if place != "":
		Strain._add(world, place, amount)


## The year a tile dug on `day` greens back (a hash of the tile), in days.
static func heal_day(defs, p: Vector2i, day: int) -> int:
	var yd := Clock.year_days(defs.config.calendar)
	var h := absi((p.x * 73856093) ^ (p.y * 19349663)) % (HEAL_SPREAD * yd + 1)
	return day + HEAL_YEARS * yd + h


## Once a day (Wilding.day's callers: live, the day step, the tools' day turn): spoil heals when its
## time comes, every spoil tile strains its land, and industrial villages dig.
static func day(world, defs) -> void:
	if not defs.has("terrain", SPOIL) or world.map == null:
		return
	var h = _home(world)
	if h != null and h.ai.has(KEY):
		var today := Clock.day(world.time)
		var keep := []
		var by_place := {}
		var Strain = Lazy.l("res://sim/systems/strain.gd")
		for t in tiles(world):
			var p: Vector2i = t[0]
			if world.map.terrain_at(p) != SPOIL:
				continue   # (built over by something else since: no longer spoil)
			if today >= heal_day(defs, p, int(t[1])):
				Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, "grass")
				continue
			keep.append("%d,%d,%d" % [p.x, p.y, int(t[1])])
			var place: String = Strain.place_at(world, defs, p)
			if place != "":
				by_place[place] = int(by_place.get(place, 0)) + 1
		if keep.is_empty():
			h.ai.erase(KEY)
		else:
			h.ai[KEY] = keep
		if not Strain.cfg(defs).is_empty():
			var places: Array = by_place.keys()
			places.sort()
			for place in places:
				Strain._add(world, String(place), SPOIL_STRAIN_DAY * float(by_place[place]))
	village_day(world, defs)


# --- industrial villages ---------------------------------------------------------------------------

static func _pe(world, pid: String):
	if pid == "" or Places.is_group_home(pid) or not world.place_ids.has(pid):
		return null
	return world.entities.get(int(world.place_ids[pid]))


## Whether village `pid` digs out ground today (the cheap tests first).
static func digs_today(world, defs, pid: String, folk: Array) -> bool:
	var today := Clock.day(world.time)
	var roll := absi(hash([pid, today, PROCESS])) % 1000
	if roll >= roundi(WRECK_CHANCE * 1000.0):
		return false
	var pe = _pe(world, pid)
	var rest := WRECK_REST
	var head: float = Lazy.l("res://sim/systems/buildings.gd").pit_head_of(world, defs, pid, WRECK_REACH)
	if head > 1.0:   # 1.3 (pit_head): a quarry works at its pit: a tile every 3 days, not 4
		rest = maxi(1, roundi(float(WRECK_REST) / head))
	if pe == null or today - int(pe.ai.get(LAST, -WRECK_REST)) < rest:
		return false
	if folk.is_empty() or folk.any(func(o): return o.id == world.pc or int(o.tier) == 1):
		return false
	var keen: float = Lazy.l("res://sim/systems/bent.gd").clears(world, defs, pid)
	if keen < WRECK_KEEN and not (keen >= 0.0 and short_of_stone(world, defs, pid)):   # 1.5: or any village not against it, when it is the only stone left
		return false
	if Inventory.count(Places.stock(world, defs, Places.area(world, pid)), "stone") >= STONE_LOW:
		return false
	if roll >= roundi(WRECK_CHANCE * (1.0 - wary(world, defs, pid, folk)) * (1.0 - _who_cast(defs, folk)) * 1000.0):
		return false   # 1.7 (speed): not by its own land's count; the ground to dig, and whose else it is, needn't be looked for
	return roll < roundi(chance(world, defs, pid, folk) * 1000.0)   # 1.3: weighed by what it knows of its land


## 1.5 (rubble_runs_out: "if you want more stone - you have to dig the land up"): whether a plan or a
## mend at village `pid` is short of stone with none in its stores and no rock, rubble, or ruin left in
## its reach (Supply.sources). Driven by the plan's want; the trader is sent for it too (Rounds), and a
## village whose ways are against clearing the land (Bent.clears below 0) goes without.
static func short_of_stone(world, defs, pid: String) -> bool:
	var home: Rect2i = Places.area(world, pid)
	var B = Lazy.l("res://sim/systems/building.gd")
	var wants := false
	for pl in world.plans:
		if int(B.missing(defs, pl).get("stone", 0)) > 0 and B.of_home(world, pl, home):
			wants = true
			break
	return wants and not Lazy.l("res://sim/systems/supply.gd").stone_to_hand(world, defs, home, Places.stock(world, defs, home))


## 1.3 (century_strain): village `pid`'s chance a day of digging out ground, when it wants to:
## WRECK_CHANCE x (1 - wary) for its own land and every other the tile it would dig lies in reach of
## (1.6: a pit on a neighbour's side, or on nobody's, is taken in when a village grows over it, and its
## strain with it). The wariest counts.
static func chance(world, defs, pid: String, folk: Array) -> float:
	var held := wary(world, defs, pid, folk)
	var p := site_for(world, defs, pid)
	if p.x >= 0:
		for pl in world.map.places:
			if held < 1.0 and String(pl.id) != pid and _in_reach(world, defs, String(pl.id), p):
				held = maxf(held, wary(world, defs, String(pl.id), folk))
	return WRECK_CHANCE * (1.0 - held) * (1.0 - _who_cast(defs, folk))   # (1.5: those whose magic it would spoil speak against it)


## 1.6: whether a tile's strain is a place's or may come to be: within the land's reach of its area, or on
## ground its homes may yet grow over (Places.grow_areas), whoever's land it counts as today.
static func _in_reach(world, defs, pid: String, p: Vector2i) -> bool:
	for r in _reach_rects(world, defs, pid):
		if r.has_point(p):
			return true
	return false


## The ground `_in_reach` asks about: [the land's reach, what its homes may grow over], [] for a place with no
## ground. Found once for many tiles.
static func _reach_rects(world, defs, pid: String) -> Array:
	var area: Rect2i = Places.area(world, pid)
	if area.size == Vector2i.ZERO:
		return []
	var out := [area.grow(int(Lazy.l("res://sim/systems/strain.gd").cfg(defs).get("reach", 0)))]
	for pl in world.map.places:
		if String(pl.id) == pid:
			out.append((pl.get("base", area) as Rect2i).grow(Places.GROW_LOOK))
			break
	return out


## 1.5: the share of a village's folk who cast or sing (know a spell, or Oaksinging).
static func _who_cast(_defs, folk: Array) -> float:
	if folk.is_empty():
		return 0.0
	return float(folk.filter(func(o): return not o.spells.is_empty() or o.skills.has("oaksinging")).size()) / float(folk.size())


# --- 1.5 (scarred_land_costs): magic by dug-out ground ---------------------------------------------------

static var _scar_list = null
static var _scar_pts := []

## How scarred the ground about `pos` is, 0..1 (see the header). The spoil list is read once per change of it.
static func scarred(world, pos) -> float:
	var h = _home(world)
	if h == null or pos == null:
		return 0.0
	var list = h.ai.get(KEY)
	if list == null or list.is_empty():
		return 0.0
	if not is_same(list, _scar_list):
		_scar_list = list
		_scar_pts = tiles(world).map(func(t): return t[0])
	var sum := 0.0
	for p: Vector2i in _scar_pts:
		var dx := absi(p.x - pos.x)
		var dy := absi(p.y - pos.y)
		if dx <= SCAR_REACH and dy <= SCAR_REACH:
			sum += maxf(0.0, 1.0 - sqrt(float(dx * dx + dy * dy)) / float(SCAR_REACH + 1))
	return minf(1.0, sum / SCAR_FULL)


## The chance a spell or a song fails at `pos` for the dug-out ground about it.
static func fails(world, pos) -> float:
	return SCAR_FAILS * scarred(world, pos)


## "Dug-out ground close by: about 1 in 8 spells fails here, and Oaksinging the same." ("" where none is near enough to matter)
static func scar_words(world, pos) -> String:
	var f := fails(world, pos)
	return "" if f < 0.01 else "Dug-out ground close by: about 1 in %d spells fails here, and Oaksinging the same." % maxi(2, roundi(1.0 / f))


## 1.3: how far a village (of `folk`) holds back from wrecking more ground in the land of place
## `pid`, 0..1: the most any of its grown folk knows that land to bear (Strain.known_strain), or the
## strain the spoil standing in it will hold it at (`coming`), as a share of felt_from. 0 with the
## land at rest and no spoil to speak of, and in nobody's land (the wilds heal themselves).
static func wary(world, defs, pid: String, folk: Array) -> float:
	if pid == "":
		return 0.0
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	var c: Dictionary = Strain.cfg(defs)
	if c.is_empty() or float(c.get("felt_from", 0.0)) <= 0.0:
		return 0.0
	var known := coming(world, defs, pid)
	if Strain.strain_of(world, pid) > 0.0:
		var Children = Lazy.l("res://sim/systems/children.gd")
		for o in folk:
			if o.alive and o.id != world.pc and o.kind == "person" and not Children.is_child(o):
				known = maxf(known, Strain.known_strain(world, defs, o, pid))
	return clampf(known / float(c.felt_from), 0.0, 1.0)


## 1.3: the strain the spoil standing in `pid`'s land will hold it at, by itself (what the land's
## healing settles at against SPOIL_STRAIN_DAY a tile: (a day's strain - rest_per_day) / (1 - the
## day's halving), the halving quicker with standing stones there). The pits are in plain sight: 1.6,
## every one about its homes, a neighbour's too, for its land may take them in as it grows.
static func coming(world, defs, pid: String) -> float:
	var h = _home(world)
	if h == null or not h.ai.has(KEY):
		return 0.0
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	var c: Dictionary = Strain.cfg(defs)
	var n := 0
	var ground := _reach_rects(world, defs, pid)
	for t in tiles(world):
		if ground.any(func(r): return r.has_point(t[0])):
			n += 1
	var a_day := SPOIL_STRAIN_DAY * float(n) - float(c.get("rest_per_day", 0.0))
	if a_day <= 0.0:
		return 0.0
	var half := float(c.get("half_life_days", 8.0))
	if Strain.has_shrine(world, defs, pid):
		half /= float(c.get("shrine_recovery_mult", 1.0))
	return a_day / (1.0 - pow(0.5, 1.0 / half))


## The tile village `pid` would dig: the nearest rock within WRECK_REACH of its area and outside it,
## else the nearest grass or meadow there; (-1, -1) with none.
static func site_for(world, defs, pid: String) -> Vector2i:
	var area: Rect2i = Places.area(world, pid)
	if area.size == Vector2i.ZERO:
		return Vector2i(-1, -1)
	var soft := Vector2i(-1, -1)
	var kind := PackedByteArray()   # 1.7 (speed): each terrain's, 0 not to be dug, 1 soft, 2 rock: read a tile off the map as it is now
	for t in world.map.terrain_ids:
		var tags: Array = defs.get_def("terrain", String(t)).get("tags", [])
		kind.append((2 if "rock" in tags else 1) if "dig" in tags else 0)
	var cells: PackedByteArray = world.map.cells
	var w: int = world.map.width
	for r in range(1, WRECK_REACH + 1):
		var ring := area.grow(r)
		for y in range(ring.position.y, ring.end.y):
			for x in range(ring.position.x, ring.end.x):
				if x != ring.position.x and x != ring.end.x - 1 and y != ring.position.y and y != ring.end.y - 1:
					continue
				var p := Vector2i(x, y)
				if not world.map.in_bounds(p):
					continue
				var k: int = kind[cells[y * w + x]]
				if k == 0 or (k == 1 and soft.x >= 0) or refusal(world, defs, p) != "":
					continue
				if k == 2:
					return p
				soft = p
	return soft


## The village's best miner, grown, alive, at home (not out with a band), or null.
static func digger_of(world, defs, folk: Array):
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	var best = null
	for o in folk:
		if not o.alive or o.id == world.pc or o.in_break or o.ai.has("undead") or Trip.out_with_band(world, o):
			continue
		if Lazy.l("res://sim/systems/children.gd").is_child(o):
			continue
		if best == null or float(o.skills.get("mining", 0.0)) > float(best.skills.get("mining", 0.0)):
			best = o
	return best


## Once a day: each industrial village short of stone may dig out a tile. Returns how many dug.
static func village_day(world, defs) -> int:
	if not defs.has("processes", PROCESS):
		return 0
	var n := 0
	var by_home: Dictionary = Places.roster(world).by_home
	var homes: Array = by_home.keys()
	homes.sort()
	for pid in homes:
		var folk: Array = by_home[pid]
		if String(pid) == "" or not digs_today(world, defs, String(pid), folk):
			continue
		if dig(world, defs, String(pid), folk):
			n += 1
	return n


## Village `pid` digs out a tile by the numbers: the stone and any ore into its stores. True if it did.
static func dig(world, defs, pid: String, folk: Array) -> bool:
	var e = digger_of(world, defs, folk)
	if e == null:
		return false
	var p := site_for(world, defs, pid)
	if p.x < 0:
		return false
	var Work = Lazy.l("res://sim/systems/work.gd")
	var d: Dictionary = defs.get_def("processes", PROCESS)
	var home: Rect2i = Places.area(world, pid)
	var got := []
	for o in d.outputs:
		Inventory.add(got, String(o.item), int(Work.yield_of(world, defs, e, d, float(o.qty))))
	var made := {}
	var found := []
	Work.finds(world, defs, e, d, p, found, made)
	for st in got:
		world.ledger_change(String(st.item), int(st.qty))
	for st in got + found:
		var item := String(st.item)
		var q := int(st.qty)
		if q > 0 and not Places.put_at(world, defs, e, home, item, q):
			Inventory.add(e.inventory, item, q)
		made[item] = int(made.get(item, 0)) + (q if not found.has(st) else 0)
	Work.work_out(world, defs, p, SPOIL)
	Work.grow_skill(defs, e, String(d.get("skill", "")), float(d.labour_minutes) / 60.0)
	var pe = _pe(world, pid)
	if pe != null:
		pe.ai[LAST] = Clock.day(world.time)
	world.record("made", [e.id], {"process": PROCESS, "made": made, "x": p.x, "y": p.y}, false)
	return true
