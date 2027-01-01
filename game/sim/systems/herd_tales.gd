extends RefCounted
## 1.6 (rumour_herds; the designer: "Could we do rumours for herds as well?"): word of the feral herds.
## The people of a village know of the feral cows, sheep, goats, and pigs that run in the land about it
## (those within Explore.RUMOUR_WITHIN, as far as they know its ruins; the nearest A_PLACE), seen when
## one of them last passed that way: each herd every SEEN_EVERY days a village. It is news (kind `herd`:
## the kind `s`, how many `n`, where its ground was `x` `y`, when it was seen `t`), one piece a herd, and
## travels by every road news takes. It is always true, and it ages: a herd wolves have moved, or that
## someone has tamed, is told of where it was until somebody sees otherwise.
##
## The player: a herd they have been told of is noted on the homestead (`ai.herds_heard`: [id, x, y,
## kind, count, when it was seen] each, whole numbers and words), and the land map marks it. Once the
## ground has come into view the mark goes; if no such beast is in sight, they are told whether the herd
## is still about or has moved on (`herd_gone`). Older word of a herd than the player's own look is let pass (`ai.herds_out`), and
## fresher word marks where it is now. Word too old to pass on is no longer marked.
##
## Driven by: the want of beasts (milk, wool, meat, hides, and a cow for a cart), the player's and
## anyone's who would tame them.
## Over-optimised: following every rumour empties the wild herds, and what is penned must be fed.
## Ties and cost: news and how it travels, Explore's sight and the land map's marks, Feral's herds. Once
## a day, a look at the few herds there are for each village; after a step, a look at a list of a few.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const NEWS := "res://sim/systems/news.gd"
const EXPLORE := "res://sim/systems/explore.gd"
const FERAL := "res://sim/systems/feral.gd"

const HEARD := "herds_heard"
const OUT := "herds_out"         # {herd id: when its ground was last seen by the player}
const A_PLACE := 2               # herds a village knows of, the nearest
const SEEN_EVERY := 3            # days between one village's sightings of the same herd
const NEAR := 8                  # tiles: a herd keeping to ground this near the spot is still about
const NONE := {}
const NO_LIST := []


## The kinds told of: every feral kind but the birds (nobody brings word of a few hens).
static func kinds(defs) -> Array:
	return Lazy.l(FERAL).kinds(defs).filter(func(k): return not "bird" in defs.get_def("animals", k).get("tags", NO_LIST))


## A herd's piece of news, as seen now.
static func piece(world, kind: String, hid: int, herd: Array) -> Dictionary:
	var at: Vector2i = Lazy.l(FERAL).centre(herd[0])
	return {"k": "herd", "id": "herd|%d" % hid, "p": Lazy.l(NEWS)._nearest_place(world, at), "t": world.time, "s": kind, "n": herd.size(), "x": at.x, "y": at.y}


## Once a day (News.day, by way of Tales.rumours): each village's people learn of the herds seen lately.
static func rumours(world, defs) -> void:
	var News = Lazy.l(NEWS)
	var all: Dictionary = Lazy.l(FERAL).herds(world)
	var list := []
	for kind in kinds(defs):
		for hid in all.get(kind, NONE):
			list.append(piece(world, kind, int(hid), all[kind][hid]))
	if list.is_empty():
		return
	var within: float = Lazy.l(EXPLORE).RUMOUR_WITHIN
	var today := Clock.day(world.time)
	for p in world.map.places:
		var people: Array = News._members(world, String(p.id))
		if people.is_empty():
			continue
		var c: Vector2i = p.area.position + p.area.size / 2
		var near := []
		for it in list:
			var d := (Vector2i(int(it.x), int(it.y)) - c).length()
			if d <= within:
				near.append([d, it])
		near.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and String(a[1].id) < String(b[1].id)))
		for i in mini(near.size(), A_PLACE):
			var it: Dictionary = near[i][1]
			if (today + absi(("%s|%s" % [p.id, it.id]).hash())) % SEEN_EVERY != 0:
				continue
			for e in people:
				News.learn(world, e, it)


## 1.6 (stray_walks_off): one of the player's own has strayed: marked where it was going, as a herd told of is.
static func strayed(world, defs, a) -> void:
	if String(a.animal) in Lazy.l(FERAL).kinds(defs):   # (a hen of theirs too; not a cat, which goes no further than the home's edge)
		var hid := int(a.ai.get("herd", a.id))
		heard(world, piece(world, String(a.animal), hid, Lazy.l(FERAL).herds(world).get(a.animal, NONE).get(hid, [a])))


## The player has been told of a herd (News.learn): noted, unless they have looked there since.
static func heard(world, it: Dictionary) -> void:
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	var id := String(it.id)
	if int(home.ai.get(OUT, NONE).get(id, -1)) >= int(it.t):
		return
	var list: Array = home.ai.get(HEARD, NO_LIST).filter(func(r): return String(r[0]) != id or int(r[5]) > int(it.t))
	if not list.any(func(r): return String(r[0]) == id):
		list.append([id, int(it.x), int(it.y), String(it.s), int(it.n), int(it.t)])
	home.ai[HEARD] = list


## The herds told of and not yet looked for: [id, x, y, kind, count, when seen] each.
static func unseen(world) -> Array:
	var home = world.entities.get(world.homestead)
	var list: Array = home.ai.get(HEARD, NO_LIST) if home != null else NO_LIST
	return list.filter(func(r): return _fresh(world, r)) if not list.is_empty() else list


static func _fresh(world, r: Array) -> bool:
	return Lazy.l(NEWS).fresh(world, {"k": "herd", "t": int(r[5])})


## After a step (Explore.look): the mark of a herd whose ground is in view goes.
static func look(world, defs, pc) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or home.ai.get(HEARD, NO_LIST).is_empty():
		return
	var view: Rect2i = Lazy.l(EXPLORE).view_tiles(pc.pos)
	var keep := []
	for r in home.ai[HEARD]:
		if not _fresh(world, r):
			continue
		var at := Vector2i(int(r[1]), int(r[2]))
		if not view.has_point(at):
			keep.append(r)
			continue
		var out: Dictionary = home.ai.get(OUT, NONE).duplicate()
		for id in out.keys():
			if not _fresh(world, [id, 0, 0, "", 0, out[id]]):
				out.erase(id)
		out[String(r[0])] = world.time
		home.ai[OUT] = out
		pc.ai["news"] = pc.ai.get("news", []).filter(func(it): return String(it.get("id", "")) != String(r[0]))
		var there := _there(world, String(r[3]), at, view)
		if there < 2:
			world.record("herd_gone", [pc.id], {"animal": String(r[3]), "x": at.x, "y": at.y, "near": there})
	home.ai[HEARD] = keep


## 2 with a beast of the kind in view, 1 with a herd of it keeping to this ground but out of sight, else 0.
static func _there(world, kind: String, at: Vector2i, view: Rect2i) -> int:
	var Feral = Lazy.l(FERAL)
	var out := 0
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind != "animal" or not e.alive or String(e.animal) != kind or e.pos == null or not Feral.is_feral(e):
			continue
		if view.has_point(e.pos):
			return 2
		var c: Vector2i = Feral.centre(e)
		if maxi(absi(c.x - at.x), absi(c.y - at.y)) <= NEAR:
			out = 1
	return out
