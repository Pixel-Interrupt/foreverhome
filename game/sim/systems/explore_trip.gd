extends RefCounted
## 0.92 (the designer, "Explore band"): a trip of kind `explore` (systems/trip.gd: its doing is here,
## so the trip file's own code stays as it was). The band goes to a ruin or a site of the wilds (the
## map's structures with `finds`, not picked over) and searches it, as anyone does (process
## `search_ruin`, systems/ruins.gd): coin, gear, plans, scrolls, a guardian woken, a hurt. Or it goes
## on through a gate to a far land (as a far caravan does: `_through_the_gate`) and comes back with
## what it learned of that land: its villages and their people, the land marked scouted on the world
## map (`atlas.line.scouted`), and on first going there its villages already on the player's map
## (systems/lands.gd `enter`); and with what it turned up in the old places there (a search each).
##
## Where to: the player goes to the sites they have seen or heard of (Explore), and the lands beyond
## every gate; a villager's band to the sites within NPC_REACH of home (no gate: a village's band
## stays on its map). 1.7 (explore_rumours): and, for both, to the ruins they have been told of that
## aren't there (`tale_rows`), which nothing tells apart from the rest until they get there.
##
## In sight, the band walks to the ruin and searches it until it is picked over or HOURS have gone,
## and fights what it wakes (watched). Away, it is settled by the numbers: a search each, a woken
## guardian fought off then and there, the one who woke it wounded (Ruins.search_in `away`).
##
## Villages send them (`hour`): once a day, at NPC_HOUR, each village's head with the nature for it
## (curious, ambitious) and a site within reach may, on a roll made of the day and their id (no draw
## from `world.rng`, so the world's sequence is untouched), set an exploring trip and take up to
## NPC_MOST of their own along who would come (Trip.answer). Ties and cost: a day's walk of the
## village heads, at one hour of the day; the trip itself is the trip machinery.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")

const TRIP := "res://sim/systems/trip.gd"
const RUINS := "res://sim/systems/ruins.gd"
const EXPLORE := "res://sim/systems/explore.gd"
const TALES := "res://sim/systems/tales.gd"
const FAR := "res://sim/systems/far.gd"
const COMBAT := "res://sim/systems/combat.gd"
const COMMANDS := "res://sim/core/commands.gd"
const AI := "res://sim/systems/ai.gd"
const TRAITS := "res://sim/systems/traits.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const SALLY := "res://sim/systems/sally.gd"
const LANDS := "res://sim/systems/lands.gd"
const GROUPS := "res://sim/systems/groups.gd"

const SEARCH := "search_ruin"
const HOURS := 8             # the longest a band in sight searches before it heads home (1.2: 4 -> 8, band_disband_told)
const SIGHT := 12            # tiles round the site the player's band brings back on the map
const NPC_REACH := 60        # tiles from home a village's band goes exploring
const NPC_HOUR := 8          # the hour of the day a head may send one
const NPC_CHANCE := 25       # in 1000, a day, for a head with the nature for it (x2 curious, x1.5 ambitious)
const NPC_MOST := 3          # who a head takes along at most
const FAR_SITE := "ruin"     # what a band beyond a gate searches: the old places of that land, as a ruin here
const NONE := {}
const NO_LIST := []


# --- where to -------------------------------------------------------------------------------------

## The sites not picked over that `e` could explore, those only heard of marked `rumour` (1.7), then (the player) the
## lands beyond the gates.
static func targets(world, defs, e) -> Array:
	var out := []
	var C = Lazy.l(COMBAT)
	var Ruins = Lazy.l(RUINS)
	var Explore = Lazy.l(EXPLORE)
	var pc: bool = e.id == world.pc
	var heard: Array = []
	if pc:
		var h = world.entities.get(world.homestead)
		heard = h.ai.get("sites_heard", NO_LIST) if h != null else NO_LIST
	var home := Places.home_area(world, e)
	var from: Vector2i = home.get_center() if home.size != Vector2i.ZERO else e.pos
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if not d.has("finds") or bool(d.get("fallen", false)):
			continue
		if Ruins.picked_over(defs, s) and not (pc and int(s.id) in heard and not Explore.site_seen(world, defs, s)):
			continue   # (1.7: one only heard of stays on the list, as the player can't know)
		var c: Vector2i = Explore.centre(defs, s)
		var unseen: bool = pc and not Explore.site_seen(world, defs, s)
		if pc:
			if unseen and not (int(s.id) in heard):
				continue
		elif C.dist(from, c) > NPC_REACH:
			continue
		var fp: Array = d.footprint
		var at: Vector2i = Places.free_beside(world, Rect2i(Vector2i(int(s.pos[0]), int(s.pos[1])), Vector2i(int(fp[0]), int(fp[1]))), e.pos)
		if at.x < 0:
			continue
		var row := {"to": "ruin:%d" % int(s.id), "nm": String(d.get("label", "a ruin")).to_lower(), "x": at.x, "y": at.y, "d": C.dist(e.pos, at), "st": String(s.type)}
		if unseen:
			row["rumour"] = 1
		else:
			row["left"] = int(d.get("searches", 1)) - int(s.get("searched", 0))
		out.append(row)
	out.append_array(tale_rows(world, defs, e))
	if pc:
		var Far = Lazy.l(FAR)
		for fp in world.far.get("places", NO_LIST):
			var gate: Vector2i = Far.gate_pos(world, defs, String(fp.gate))
			if gate.x < 0:
				continue
			out.append({"to": "far:%d" % int(fp.id), "nm": String(fp.name), "x": gate.x, "y": gate.y, "d": C.dist(e.pos, gate), "days": int(fp.days), "far": int(fp.id)})
	return out


## 1.7 (explore_rumours; the designer: "Rumours of ruins can be easily disproved because if I do band > explore it
## shows me which ruins are legit. We should probably show rumours on band band > explore and allow exploration of
## rumours"): the ruins that aren't there, as those told of them know them: the player's from Tales' list, a
## villager's from their own news, in reach as the true ones are. A row is the very row of a true one not yet seen
## (`rumour`), its id aside ("tale:x,y"), which no screen says. Found out by going: `nothing`.
## Driven by: what sends anybody exploring (the curious and the ambitious, and the player's own wish), at what they
## have been told. Over-optimised: days out for nothing. Ties and cost: News, Tales, Maps; a look through one
## person's news as they choose.
static func tale_rows(world, defs, e) -> Array:
	var spots := []   # [x, y, site type]
	if e.id == world.pc:
		for r in Lazy.l(TALES).unseen(world):
			if String(r[2]) == "site":
				spots.append([int(r[0]), int(r[1]), String(r[4]) if r.size() > 4 else ""])
	else:
		var home := Places.home_area(world, e)
		var from: Vector2i = home.get_center() if home.size != Vector2i.ZERO else e.pos
		for it in e.ai.get("news", NO_LIST):
			if String(it.get("k", "")) == "site" and int(it.get("f", 0)) == 1 and Lazy.l("res://sim/systems/news.gd").fresh(world, it) \
					and Lazy.l(COMBAT).dist(from, Vector2i(int(it.x), int(it.y))) <= NPC_REACH:
				spots.append([int(it.x), int(it.y), String(it.get("s", ""))])
	var out := []
	for sp in spots:
		var d: Dictionary = defs.get_def("structures", String(sp[2]))
		var fp: Array = d.get("footprint", [3, 3])
		var at: Vector2i = Places.free_beside(world, Rect2i(Vector2i(int(sp[0]), int(sp[1])), Vector2i(int(fp[0]), int(fp[1]))), e.pos)
		if at.x < 0:
			at = Vector2i(int(sp[0]), int(sp[1]))
		out.append({"to": "tale:%d,%d" % [int(sp[0]), int(sp[1])], "nm": String(d.get("label", "ruin")).to_lower(), "x": at.x, "y": at.y,
				"d": Lazy.l(COMBAT).dist(e.pos, at), "st": String(sp[2]), "rumour": 1})
	return out


## The spot of a false tale a trip is to, or (-1, -1).
static func tale_of(tr: Dictionary) -> Vector2i:
	var b := String(tr.get("to", "")).trim_prefix("tale:").split(",")
	return Vector2i(int(b[0]), int(b[1])) if String(tr.get("to", "")).begins_with("tale:") and b.size() == 2 else Vector2i(-1, -1)


## Whether the player's band is out to look into the tale `r` ([x, y, ...], Tales' list).
static func sent_to(world, pc, r: Array) -> bool:
	var g = Lazy.l(TRIP).band_of(world, pc)
	if g == null or not Lazy.l(TRIP).is_trip(g):
		return false
	var tr: Dictionary = Lazy.l(TRIP).state(g)
	return String(tr.get("stage", "")) in ["out", "there"] and tale_of(tr) == Vector2i(int(r[0]), int(r[1]))


## There, and it isn't: the ground about it seen, the tale ended for the band and their village, the trip over.
static func nothing(world, defs, g, l, away := false) -> void:
	var tr: Dictionary = g.ai.trip
	var at := tale_of(tr)
	var mine := _mine(world, g, l)
	if mine:
		Lazy.l(EXPLORE).reveal(world, defs, at, SIGHT)
	var home := String(tr.get("p", ""))
	var folk: Array = Places.members(world, home).duplicate() if home != "" and world.place_ids.has(home) else []
	for m in Lazy.l(TRIP).people(world, g) + ([l] if l != null else []):
		if not m in folk:
			folk.append(m)
	Lazy.l(TALES).looked_into(world, defs, folk, at, "site", false)
	Lazy.l(TRIP).finish(world, defs, g, "nothing", {"x": at.x, "y": at.y}.merged({"away": 1} if away else {}))


static func ruin_of(world, tr: Dictionary):
	var to := String(tr.get("to", ""))
	if not to.begins_with("ruin:"):
		return null
	var id := int(to.trim_prefix("ruin:"))
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


## Whether the player hears of what the band found: theirs, or their village's.
static func _mine(world, g, l) -> bool:
	var tr: Dictionary = g.ai.trip
	if (l != null and l.id == world.pc) or int(tr.get("by_pc", 0)) == 1:
		return true
	var pc = world.pc_entity()
	return pc != null and String(tr.get("p", "")) != "" and String(tr.get("p", "")) == Places.home_id(world, pc)


# --- in sight -------------------------------------------------------------------------------------

static func arrive(world, defs, g, leader, fs: Array) -> void:
	var tr: Dictionary = g.ai.trip
	if tale_of(tr).x >= 0:
		nothing(world, defs, g, leader)
		return
	world.record("trip_there", [leader.id] + fs.map(func(f): return int(f.id)), {"k": "explore", "nm": String(tr.nm), "n": fs.size()}, leader.id == world.pc)


## The band's minute at the site (Trip._there): over when it is picked over, or HOURS have gone (and
## nobody is in a fight). True while it goes on.
static func there(world, defs, g, leader, since: int) -> bool:
	var Trip = Lazy.l(TRIP)
	var r = ruin_of(world, g.ai.trip)
	var done: bool = r == null or Lazy.l(RUINS).picked_over(defs, r) or since >= HOURS * Clock.HOUR
	if not done:
		return true
	for m in Trip.people(world, g):
		if not m.combat.is_empty():
			return true
	_learned(world, defs, g, leader, r)
	Trip.finish(world, defs, g, "searched", {"got": _found(world, g, int(g.ai.trip.get("at", 0)))})
	return false


## One of the band at the site: searching it, or walking up beside it first. True when it took the minute.
static func search_minute(world, defs, e, leader, g) -> bool:
	if not e.combat.is_empty():
		return true
	if e.id == world.pc:
		return false   # (the player searches as they choose: Do → Search the ruin)
	var Ruins = Lazy.l(RUINS)
	var r = ruin_of(world, g.ai.trip)
	if r == null or Ruins.picked_over(defs, r):
		return false
	if e.action != null and e.action.type == "work":
		if String(e.action.get("process", "")) == SEARCH:
			return true
		e.action = null
	if e.action != null and e.action.type == "walk":
		return true
	if Ruins.beside(world, defs, e) == r:
		if Lazy.l(COMMANDS).apply(world, defs, {"type": "work", "process": SEARCH, "repeat": true, "who": e.id, "ai": true}) == "":
			return true
		return false
	var fp: Array = defs.get_def("structures", r.type).footprint
	var spot: Vector2i = Places.free_beside(world, Rect2i(Vector2i(int(r.pos[0]), int(r.pos[1])), Vector2i(int(fp[0]), int(fp[1]))), e.pos)
	if spot.x < 0:
		return false
	Lazy.l(AI)._walk(world, defs, e, spot)
	return true


## What the band took out of the site since `since`: {item: n}, and "hurt" for every wound.
static func _found(world, g, since: int) -> Dictionary:
	var Trip = Lazy.l(TRIP)
	var ids := {}
	for m in Trip.people(world, g):
		ids[int(m.id)] = true
	var got := {}
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < since:
			break
		if ev.who.is_empty() or not ids.has(int(ev.who[0])):
			continue
		if String(ev.kind) == "made" and String(ev.data.get("process", "")) == SEARCH:
			Trip._add_to(got, ev.data.get("made", NONE))
		elif String(ev.kind) == "searched_ruin" and ev.data.has("injury"):
			got["hurt"] = int(got.get("hurt", 0)) + 1
	return got


## The land round the site on the player's map, when it was theirs or their village's band.
static func _learned(world, defs, g, l, r) -> void:
	if r == null or not _mine(world, g, l):
		return
	var Explore = Lazy.l(EXPLORE)
	Explore.reveal(world, defs, Explore.centre(defs, r), SIGHT)


# --- away -----------------------------------------------------------------------------------------

## Trip.resolve_away: a search each, by the numbers, while there is anything left to find.
static func resolve_away(world, defs, g, band: Array) -> void:
	Lazy.l("res://sim/systems/maps.gd").been(world, band, Vector2i(int(g.ai.trip.get("x", 0)), int(g.ai.trip.get("y", 0))))   # 1.7
	if tale_of(g.ai.trip).x >= 0:
		nothing(world, defs, g, Lazy.l(TRIP).leader(world, g), true)
		return
	var Ruins = Lazy.l(RUINS)
	var Trip = Lazy.l(TRIP)
	var r = ruin_of(world, g.ai.trip)
	var got := {}
	if r != null:
		for m in band:
			if not m.alive or Ruins.picked_over(defs, r):
				continue
			var hurts: int = m.injuries.size()
			Trip._add_to(got, Ruins.search_in(world, defs, m, r, true))
			if m.injuries.size() > hurts:
				got["hurt"] = int(got.get("hurt", 0)) + 1
	_learned(world, defs, g, Trip.leader(world, g), r)
	Trip.finish(world, defs, g, "searched", {"got": got, "away": 1})


## Back through the gate (Trip._back_from_far, or a skip that settles it now): a search each in the old
## places of that land; the land scouted; those who went set down at the gate, homeward.
static func back_from_far(world, defs, g, band: Array) -> void:
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = g.ai.trip
	var fp: Variant = Lazy.l(FAR).place_by_id(world, int(tr.get("far", -1)))
	var got := {}
	var site := {"type": FAR_SITE, "id": -1, "searched": 0, "pos": [0, 0]}
	var gate := Vector2i(int(tr.x), int(tr.y))
	var back := []
	for m in band:
		if m.alive and defs.has("structures", FAR_SITE):
			site["searched"] = 0
			var hurts: int = m.injuries.size()
			Trip._add_to(got, Lazy.l(RUINS).search_in(world, defs, m, site, true))
			if m.injuries.size() > hurts:
				got["hurt"] = int(got.get("hurt", 0)) + 1
		if m.ai.has("abroad"):
			m.ai.erase("abroad")
			if m.alive:
				var spot: Vector2i = gate if world.map.walkable(gate) else Places.free_beside(world, Rect2i(gate, Vector2i.ONE), gate)
				if spot.x >= 0:
					m.pos = spot
				m.ai["homeward"] = world.time + Lazy.l(SALLY).HOME_HOURS * Clock.HOUR
				m.t2["activity"] = "travel"
				back.append(int(m.id))
	var data := {"got": got}
	if fp != null:
		data.merge(scout(world, fp))
	if not back.is_empty():
		world.record("caravan_back", back, {"far": int(tr.get("far", -1)), "nm": String(tr.nm), "k": "explore", "got": got, "place": String(tr.get("p", "")),
				"villages": int(data.get("villages", 0)), "people": int(data.get("people", 0))},
				back.any(func(id): return Places.home_id(world, world.entities[id]) == Places.home_id(world, world.pc_entity())))
	Trip.finish(world, defs, g, "explored_far", data)


## A far land scouted: marked on the far place (`scouted`, the day) and, on the cylinder, on the
## player's line (`scouted` {map key: day}: the world map shows it; Lands.enter lays its villages on
## the player's map the first time they go there). What was learned: {land, villages, people}.
static func scout(world, fp: Dictionary) -> Dictionary:
	var day: int = world.time / Clock.DAY
	fp["scouted"] = day
	var out := {"land": String(fp.name), "villages": 1, "people": int(fp.get("people", 0))}
	var nk := String(fp.get("map", ""))
	if nk != "" and world.atlas.get("maps", NONE).has(nk):
		var m: Dictionary = world.atlas.maps[nk]
		var vs: Array = m.get("villages", NO_LIST)
		var folk := 0
		for v in vs:
			folk += int(v.get("people", 0))
		out["land"] = String(m.get("name", fp.name))
		out["villages"] = vs.size()
		out["people"] = folk
		var ln: Dictionary = Lazy.l(LANDS).line(world)
		if not ln.get("scouted") is Dictionary:
			ln["scouted"] = {}
		ln.scouted[nk] = day
	return out


static func scouted(world, key: String) -> bool:
	var ln = world.atlas.get("line")
	return ln is Dictionary and ln.get("scouted", NONE) is Dictionary and ln.scouted.has(key)


# --- villages send them -----------------------------------------------------------------------------

## Trip.hour: at NPC_HOUR, once a day, a head may send an exploring band (not in a skip, not in winter).
static func hour(world, defs) -> void:
	if world.skipping or Clock.hour(world.time) != NPC_HOUR or not defs.has("groups", "trip"):
		return
	if Clock.season(world.time, defs.config.calendar) == "winter":
		return
	var day: int = world.time / Clock.DAY
	var Trouble = Lazy.l(TROUBLE)
	var Traits = Lazy.l(TRAITS)
	var pc = world.pc_entity()
	var pc_home := Places.home_id(world, pc) if pc != null else ""
	for p in world.map.places:
		var pid := String(p.id)
		if pid == pc_home:
			continue   # (the player's own village: theirs to send)
		var head = Trouble.decider(world, defs, pid)
		if head == null or not head.alive or head.id == world.pc or head.kind != "person":
			continue
		var chance := 0.0
		if Traits.has(defs, head, "curious"):
			chance += NPC_CHANCE * 2.0
		if Traits.has(defs, head, "ambitious"):
			chance += NPC_CHANCE * 1.5
		if chance <= 0.0 or posmod(day * 7919 + int(head.id) * 104729, 1000) >= int(chance):
			continue
		send(world, defs, head)


## `head` sets an exploring trip to the nearest site in reach and sets out with whoever of home would
## come (up to NPC_MOST). "" or why not.
static func send(world, defs, head) -> String:
	var Trip = Lazy.l(TRIP)
	if Lazy.l(GROUPS).group_of(world, head) != null or head.ai.has("sally") or not head.combat.is_empty() or head.pos == null or head.in_break:
		return "busy"
	if head.tier != 1 and head.action != null and head.action.type == "sleep":
		head.action = null
	var ts: Array = targets(world, defs, head).filter(func(t): return not t.has("far"))   # (1.7: a ruin near home, or one they've been told of that may not be there)
	if ts.is_empty():
		return "nowhere"
	ts.sort_custom(func(a, b): return int(a.d) < int(b.d) if int(a.d) != int(b.d) else String(a.to) < String(b.to))
	var why: String = Trip.set_trip(world, defs, head, "explore", String(ts[0].to))
	if why != "":
		return why
	var g = Trip.band_of(world, head)
	var took := 0
	for m in Places.members(world, Places.home_id(world, head)):
		if took >= NPC_MOST:
			break
		if m == head or m.id == world.pc:
			continue
		var ans: Dictionary = Trip.answer(world, defs, head, m)
		if bool(ans.yes):
			Trip.add_member(world, defs, g, m)
			took += 1
	if head.action != null and head.action.type == "sleep":
		head.action = null
	why = Trip.set_out(world, defs, head)
	if why != "":
		Trip.finish(world, defs, g, "called_off")
	return why
