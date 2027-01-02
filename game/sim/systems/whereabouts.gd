extends RefCounted
## 1.6 (village_whereabouts; the designer: "I think the knowledge of where villages are needs to propagate"):
## where the villages are is something people know and pass on, as they do the ruins.
##
## Who knows the way (`knows_way`): a grown person knows their own village, the A_NEIGHBOUR nearest to it,
## the ones it trades with regularly, and (1.7) those on its watchtower's maps; anyone knows the places they have been to or been told of (`ai.ways`: place
## ids, sorted). A trader off the road knows them all. Been to: a round's carrier, a band, and somebody who has
## moved away. Told: a chat or a deal passes one place each way, and a household shares them of an evening.
##
## The player: a place is known once its middle has been seen (Explore), or once somebody has said where it is.
## That is news (kind `way`: the place `p`, about where `x` `y`), told when they ask what's new (one at least,
## whoever they ask), in talk, and by housemates of an evening. It is kept on the homestead (`ai.ways_told`: "cell|place" ->
## [x, y, when told]) and marked on the land map until the place is seen. What they are told is only about right
## (`about`): out by an eighth of the way there, between OUT_LEAST and OUT_MOST tiles, the same whoever says it.
## A band of the player's can be sent only where they, a housemate, or one of the band knows the way
## (`reachable`), and a housemate who does tells them as it is set (`told_for`).
##
## A villager's own trips and rounds don't ask this yet: they go to neighbours, whom they know.
##
## Driven by: the wants that take people out of their village (goods, food, company, a teacher), and
## belonging: it passes in ordinary talk.
## Over-optimised: asking everybody gets the player a whole map of names, each only about right; the going is
## still to be done, and what a village is like must be learned there.
## Ties and cost: News (the telling), Explore (the seeing), Trip and Seek (where a band may go), Known's book,
## and Mercantile's partners. A chat between two villages looks at a dozen places; nothing runs by the hour.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const NEWS := "res://sim/systems/news.gd"
const EXPLORE := "res://sim/systems/explore.gd"

const KIND := "way"
const WAYS := "ways"             # on a person: the places been to or told of
const TOLD := "ways_told"        # on the homestead: what the player has been told
const A_NEIGHBOUR := 2           # the villages nearest one's own a grown person knows
const OUT_SHARE := 8             # told of, a place is out by 1 in this many of the way there
const OUT_LEAST := 4
const OUT_MOST := 14             # (tiles: near enough that walking there finds it)
const NONE := {}
const NO_LIST := []

static var off := false          # the older checks' worlds: every place known, as before 1.6


# --- what somebody knows --------------------------------------------------------------------------

## The places `e` knows the way to, nearest to their own first, their own left out.
static func ways_of(world, e) -> Array:
	var home := Places.home_id(world, e)
	var got := {}
	for pid in e.ai.get(WAYS, NO_LIST):
		got[String(pid)] = true
	if e.ai.has("trader"):
		for p in world.map.places:
			got[String(p.id)] = true
	elif not Lazy.l("res://sim/systems/children.gd").is_child(e):
		for pid in neighbours(world, home):
			got[pid] = true
	got.erase(home)
	var out := got.keys().filter(func(pid): return world.place_ids.has(pid))
	return _by_distance(world, out, Places.area(world, home).get_center() if world.place_ids.has(home) else e.pos)


static func knows_way(world, e, pid: String) -> bool:
	var home := Places.home_id(world, e)
	if pid == home or pid in e.ai.get(WAYS, NO_LIST):
		return true
	return e.ai.has("trader") or (not Lazy.l("res://sim/systems/children.gd").is_child(e) and pid in neighbours(world, home))


## What everyone grown in a village knows: the nearest lived-in others, and those it trades with. Kept for the moment
## (an evening's chats ask it of the same few villages hundreds of times over).
static var _near_at := []
static var _near := {}

static func neighbours(world, home: String) -> Array:
	var at := [world.get_instance_id(), int(world.time), world.place_ids.size()]
	if at != _near_at:
		_near_at = at
		_near = {}
	if not _near.has(home):
		_near[home] = _neighbours(world, home)
	return _near[home]


static func _neighbours(world, home: String) -> Array:
	if home == "" or not world.place_ids.has(home):
		return []
	var others := []
	for p in world.map.places:
		var pid := String(p.id)
		if pid != home and world.place_ids.has(pid) and not Places.members(world, pid).is_empty():
			others.append(pid)
	var out := _by_distance(world, others, Places.area(world, home).get_center()).slice(0, A_NEIGHBOUR)
	for pid in Lazy.l("res://sim/systems/mercantile.gd").partners_of(world, home):
		if world.place_ids.has(String(pid)) and not String(pid) in out:
			out.append(String(pid))
	var on_tower: Dictionary = Lazy.l("res://sim/systems/cartography.gd").shown(world, world._defs, home).get("places", NONE)
	for pid in on_tower:   # 1.7 (tower_maps_used): and those on their watchtower's maps
		if not String(pid) in out:
			out.append(String(pid))
	return out


static func _by_distance(world, ids: Array, from) -> Array:
	var rows := []
	for pid in ids:
		rows.append([(Places.area(world, pid).get_center() - from).length_squared() if from != null else 0, String(pid)])
	rows.sort()
	return rows.map(func(r): return r[1])


## `e` has been to `pid`, or been told of it. True if they didn't know.
static func learned(world, e, pid: String) -> bool:
	if e == null or e.kind != "person" or not world.place_ids.has(pid) or knows_way(world, e, pid):
		return false
	var l: Array = e.ai.get(WAYS, NO_LIST).duplicate()
	l.append(pid)
	l.sort()
	e.ai[WAYS] = l
	return true


## People have come to `pid` (a round's carrier, a band).
static func been(world, people: Array, pid: String) -> void:
	for e in people:
		if e.id != world.pc:   # (the player's own eyes: Explore)
			learned(world, e, pid)


## A chat between two villagers: one place each way, the nearest to the teller's home the other doesn't know.
static func chatted(world, a, b) -> void:
	if a.id == world.pc or b.id == world.pc:
		return
	var same := Places.home_id(world, a) == Places.home_id(world, b)
	for pair in [[a, b], [b, a]]:
		if same and not pair[0].ai.has(WAYS):
			continue   # (all they know their neighbour knows too)
		var knows := ways_of(world, pair[1])
		for pid in ways_of(world, pair[0]):
			if not pid in knows and learned(world, pair[1], pid):
				break


## A household's evening: what one has been to or been told of, all know.
static func shared(world, people: Array) -> void:
	var all := {}
	for e in people:
		if e.id != world.pc:
			for pid in e.ai.get(WAYS, NO_LIST):
				all[String(pid)] = true
	for pid in all:
		been(world, people, pid)


# --- what the player knows ------------------------------------------------------------------------

static func _book(world) -> Dictionary:
	var home = world.entities.get(world.homestead)
	return home.ai.get(TOLD, NONE) if home != null else NONE


static func _key(world, pid: String) -> String:
	return "%s|%s" % [world.cell, pid]


static func seen(world, defs, pid: String) -> bool:
	return Lazy.l(EXPLORE).seen(world, defs, Places.area(world, pid).get_center())


## Whether the player knows where `pid` is: theirs, seen, or told of. (A far place is known by its road.)
static func known(world, defs, pid: String) -> bool:
	if off or not world.place_ids.has(pid):
		return true
	return _book(world).has(_key(world, pid)) or seen(world, defs, pid) or pid == Places.home_id(world, world.pc_entity())


## Where the player takes `pid` to be: `exact` (its middle, if not given) once seen, else about where.
static func spot(world, defs, pid: String, exact := Vector2i(-1, -1)) -> Vector2i:
	if off or not world.place_ids.has(pid) or seen(world, defs, pid) or pid == Places.home_id(world, world.pc_entity()):
		return exact if exact.x >= 0 or not world.place_ids.has(pid) else Places.area(world, pid).get_center()
	var t: Array = _book(world).get(_key(world, pid), NO_LIST)
	return Vector2i(int(t[0]), int(t[1])) if t.size() >= 2 else about(world, pid)


## About where `pid` is, as people say it: the same every time.
static func about(world, pid: String) -> Vector2i:
	var c: Vector2i = Places.area(world, pid).get_center()
	var from: Vector2i = Lazy.l(NEWS)._home_spot(world, world.pc_entity())
	var out := clampi(int((c - from).length()) / OUT_SHARE, OUT_LEAST, OUT_MOST) if from.x >= 0 else OUT_MOST
	var turn := float(absi(("%d|%s" % [int(world.world_seed), pid]).hash()) % 360)
	var at := c + Vector2i((Vector2.from_angle(deg_to_rad(turn)) * out).round())
	return Vector2i(clampi(at.x, 0, world.map.width - 1), clampi(at.y, 0, world.map.height - 1))


static func piece(world, pid: String) -> Dictionary:
	var at := about(world, pid)
	return {"k": KIND, "p": pid, "t": world.time, "x": at.x, "y": at.y}


## The player has been told (News.learn).
static func heard(world, it: Dictionary) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or _book(world).has(_key(world, String(it.p))):
		return
	var b: Dictionary = _book(world).duplicate()
	b[_key(world, String(it.p))] = [int(it.x), int(it.y), int(world.time)]
	home.ai[TOLD] = b


## The places `from` could tell the player of, nearest to the teller's own first.
static func untold(world, defs, from) -> Array:
	if off or from == null or from.kind != "person" or from.id == world.pc:
		return []
	var out := ways_of(world, from)
	var home := Places.home_id(world, from)
	if world.place_ids.has(home):
		out.push_front(home)   # (met on the road, they can say where they are from)
	return out.filter(func(pid): return not known(world, defs, pid))


## `from` tells the player where up to `most` of them are. The number told.
static func tell(world, defs, from, most: int) -> int:
	var n := 0
	for pid in untold(world, defs, from):
		if n >= most:
			break
		if Lazy.l(NEWS).learn(world, world.pc_entity(), piece(world, pid), from.id):
			n += 1
	return n


## The places told of and not yet seen: [{p, x, y, t}], for the land map.
static func unseen(world, defs) -> Array:
	var out := []
	var b := _book(world)
	for p in world.map.places:
		var t: Array = b.get(_key(world, String(p.id)), NO_LIST)
		if t.size() >= 3 and not seen(world, defs, String(p.id)):
			out.append({"p": String(p.id), "x": int(t[0]), "y": int(t[1]), "t": int(t[2])})
	return out


# --- sending a band -------------------------------------------------------------------------------

## The places a band of `e`'s can be sent to: {place id: true}. For the player, those they, a housemate, or one of the
## band know the way to; for anyone else, everywhere.
static func reachable(world, defs, e) -> Dictionary:
	var out := {}
	var mine: bool = not off and e.id == world.pc
	for p in world.map.places:
		if not mine or known(world, defs, String(p.id)):
			out[String(p.id)] = true
	if mine:
		for m in _company(world, e):
			for pid in ways_of(world, m):
				out[pid] = true
	return out


## A band of the player's is to go to `pid`: somebody who knows the way says where it is, if they don't know.
static func told_for(world, defs, e, pid: String) -> void:
	if off or e.id != world.pc or known(world, defs, pid):
		return
	for m in _company(world, e):
		if knows_way(world, m, pid):
			Lazy.l(NEWS).learn(world, e, piece(world, pid), m.id)
			return


static func _company(world, e) -> Array:
	var out: Array = Lazy.l("res://sim/systems/seek.gd").home_folk(world, e).filter(func(m): return m.id != e.id and m.kind == "person")
	var g = Lazy.l("res://sim/systems/groups.gd").group_of(world, e)
	if g != null:
		for m in Lazy.l("res://sim/systems/groups.gd").members(world, g):
			if m.id != e.id and not m in out:
				out.append(m)
	return out
