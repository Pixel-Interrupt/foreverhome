extends RefCounted
## 1.6 (defenders_wait_alive; the designer, 2026-12-31: "a bunch of people just... standing there
## creepily"): a band sent to defend a village (systems/defend.gd), there and waiting for the strike, waits like people.
##
##  - **The watch** (`on_watch`): about a third of them, WATCH_HOURS at a time and then the next (the night is one
##    turn, and they sleep after it), walk up and down the side of the village nearest the band they came to face.
##  - **The rest** do what they are shortest of (`_wishes`): Belonging, a talk with somebody free; Warmth or Comfort,
##    a while by a lit fire; Purpose, a hand with the village: a building that has its materials, else firewood and food
##    gathered close by, put in the village's own stores. Something other than they did last, if there is anything else.
##  - The leader does the same, but never the watch.
##  - The strike, a fight, Follow me, night, hunger, and thirst come first, as before: this fills only idle minutes.
##
## Driven by: Safety (the watch: a band is camped there), and each one's own Belonging, Warmth, Comfort, and Purpose.
## Over-optimised: help that stays for long eats nothing of its host's, but its own village is short of its hands.
## Ties and cost: Defend's calls, Story's band, Social's chats, AI._build, Seek's work, Pacts._into_stores; a look round when
## one of a waiting band has nothing in hand; away, a talk an hour and a day's hand a day (`hour`). State: `ai.stand`
## {d: what they do, u: until when, h: {item: how many of it were their own}}.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const DEFEND := "res://sim/systems/defend.gd"
const TRIP := "res://sim/systems/trip.gd"
const AI_PATH := "res://sim/systems/ai.gd"
const COMBAT := "res://sim/systems/combat.gd"
const SEEK := "res://sim/systems/seek.gd"
const STORY := "res://sim/systems/story.gd"
const COMMANDS := "res://sim/core/commands.gd"
const KEY := "stand"
const NONE := {}
const WATCH_HOURS := 3
const BEAT := 4              # tiles either way a watcher walks, a step along every BEAT_MINUTES
const BEAT_MINUTES := 12
const NEAR := 14             # tiles: who they'd cross to for a talk
const FIRE_MINUTES := 45
const HAND_HOURS := 2         # a turn of lending a hand
const HAND_AT := 10          # away: the hour of the day they lend it
const SPENT := 40.0          # rest: under this they sleep, watch or no watch
const LOAD := 6              # what they gather goes to the stores this many at a time

static var off := false   # tools: the before


## Who stands where, {person id: the place they defend}: everyone of a band sent, there, its call open.
static func defenders(world) -> Dictionary:
	var out := {}
	for c in Lazy.l(DEFEND).calls(world):
		if int(c.get("there", 0)) == 1 and not c.has("closed"):
			for id in c.ids:
				var e = world.entities.get(int(id))
				if e != null and e.alive and (e.ai.has("sally") or e.ai.has("follow")):
					out[int(id)] = String(c.p)
	return out


## A minute of one of a defending band that is there (Trip.follower_minute, Trip.act_lead). True when it was used.
static func minute(world, defs, e, leader, g) -> bool:
	if off or e.id == world.pc or leader.id == world.pc or e.tier != 1 or e.pos == null or e.in_break:
		return false
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = Trip.state(g)
	var place := String(tr.get("to", ""))
	if place == "" or not world.place_ids.has(place) or Lazy.l(DEFEND).commander_of(world, leader) != null:
		return false
	if not e.combat.is_empty() or not leader.combat.is_empty() or _striking(world, tr):   # to the leader, whatever they were at
		if e.action != null and not String(e.action.type) in ["walk", "sleep"]:
			e.action = null
		e.ai.erase(KEY)
		return false
	if e.action != null:
		return String(e.action.type) != "walk" or not (e.action.get("path", []) as Array).is_empty()
	var watch: bool = e != leader and on_watch(world, Trip._following(world, leader), e)
	if float(e.needs.get("rest", 100.0)) < SPENT and Lazy.l(COMMANDS).apply(world, defs, {"type": "sleep", "who": e.id, "ai": true}) == "":
		return true
	var s: Dictionary = e.ai.get(KEY, {})
	var last := String(s.get("d", ""))
	var on: bool = world.time < int(s.get("u", 0)) and not watch
	if _carry_in(world, defs, e, place, s, LOAD if on and last == "hand" else 1):
		return true
	if watch:
		var post := _post(world, e, place, tr)
		if post.x >= 0:
			_turn_to(world, e, "watch", 0)
			if e.pos != post:
				Lazy.l(AI_PATH)._walk(world, defs, e, post)
			return true
	if on and last == "fire":
		return true
	if on and last == "hand" and _hand(world, defs, e, place):
		return true
	var wishes := _wishes(e)
	wishes.erase(last)
	wishes.append(last)   # (a change first)
	for d in wishes:
		var did := false
		match d:
			"talk":
				did = _talk(world, defs, e)
			"fire":
				did = _fire(world, defs, e, place)
			"hand":
				did = _hand(world, defs, e, place)
		if did:
			return true
	return false


## Whether `e` stays up while the leader sleeps: the watch, or a strike under way.
static func awake(world, e, leader, g) -> bool:
	if leader.action == null or String(leader.action.type) != "sleep":
		return true
	return _striking(world, Lazy.l(TRIP).state(g)) or on_watch(world, Lazy.l(TRIP)._following(world, leader), e)


## The band has come for the village: everyone to their leader.
static func _striking(world, tr: Dictionary) -> bool:
	var c: Dictionary = Lazy.l(DEFEND).by_id(world, int(tr.get("call", -1)))
	return not c.is_empty() and String(Lazy.l(STORY)._on(world, String(c.p), int(c.on)).get("stage", "")) == "raiding"


## What they turn to: `d`, for `minutes` from now if it wasn't that already. What was their own of a harvest is kept.
static func _turn_to(world, e, d: String, minutes: int) -> void:
	var s: Dictionary = e.ai.get(KEY, {})
	if String(s.get("d", "")) != d or world.time >= int(s.get("u", 0)):
		s["d"] = d
		s["u"] = world.time + minutes * 60
	e.ai[KEY] = s


## The same by the hour, out of sight (Trip._leader_hour, hour_away): a talk with one of the band, and
## once a day a hand with the village's gathering (Seek._work_away), its harvest in their stores.
static func hour(world, defs, e, g) -> void:
	if off or e.id == world.pc or e.tier != 2 or e.pos == null or e.in_break or (e.action != null and String(e.action.type) == "sleep"):
		return
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = Trip.state(g)
	var leader = Trip.leader(world, g)
	var place := String(tr.get("to", ""))
	if leader == null or leader.id == world.pc or not world.place_ids.has(place):
		return
	var band: Array = Trip._following(world, leader)
	var watch: bool = e != leader and on_watch(world, band, e)
	e.t2["activity"] = "visit"
	if watch:
		return
	if (world.time / Clock.HOUR) % 24 == HAND_AT:
		var items: Array = Lazy.l(SEEK)._work_items(defs)
		var had := items.map(func(i): return Inventory.count(e.inventory, i))
		Lazy.l(SEEK)._work_away(world, defs, e, place)
		for i in items.size():
			_store(world, defs, e, place, String(items[i]), Inventory.count(e.inventory, items[i]) - int(had[i]))
		return
	if e.t2.get("chatted_at", -1) == world.time:
		return
	for o in [leader] + band:
		if o == e or o.id == world.pc or o.tier != 2 or o.in_break or (o.action != null and String(o.action.type) == "sleep") or o.t2.get("chatted_at", -1) == world.time \
				or Social.opinion(world, e.id, o.id) < 0.0 or Social.opinion(world, o.id, e.id) < 0.0 or Social.tired_of(world, e, o) or Social.tired_of(world, o, e):
			continue
		e.t2["chatted_at"] = world.time
		o.t2["chatted_at"] = world.time
		Social.chatted(world, defs, e.id, o.id)
		return


## Whether `e` has the watch now: a third of `band` (one at least), the next ones each turn.
static func on_watch(world, band: Array, e) -> bool:
	var ids := band.filter(func(m): return m.id != world.pc).map(func(m): return int(m.id))
	ids.sort()
	var i := ids.find(int(e.id))
	if i < 0:
		return false
	var want := maxi(1, roundi(ids.size() / 3.0))
	return posmod(i - _turn(world.time) * want, maxi(2, ids.size())) < want   # (one follower alone: every other turn)


## The watch's turns, counted: WATCH_HOURS each from six in the morning to nine at night, and the night one.
static func _turn(t: int) -> int:
	var h: int = t / Clock.HOUR - 6
	return floori(h / 24.0) * 6 + mini(posmod(h, 24) / WATCH_HOURS, 5)


## Where a watcher walks now: the edge of the village nearest the band, up and down it. (-1, -1) while nobody knows where it is.
static func _post(world, e, place: String, tr: Dictionary) -> Vector2i:
	var none := Vector2i(-1, -1)
	var c: Dictionary = Lazy.l(DEFEND).by_id(world, int(tr.get("call", -1)))
	if c.is_empty():
		return none
	var Story = Lazy.l(STORY)
	var sum := Vector2i.ZERO
	var n := 0
	for m in Story._alive_members(world, Story._on(world, String(c.p), int(c.on))):
		if m.pos != null:
			sum += m.pos
			n += 1
	if n == 0:
		return none
	var foe := sum / n
	var area := Places.area(world, place)
	var p := Vector2i(clampi(foe.x, area.position.x, area.end.x - 1), clampi(foe.y, area.position.y, area.end.y - 1))
	var beat: int = posmod(world.time / (BEAT_MINUTES * 60) + e.id * 3, BEAT * 4)
	var step := beat - BEAT if beat <= BEAT * 2 else BEAT * 3 - beat
	var along := Vector2i(0, 1) if absi(foe.x - area.get_center().x) - area.size.x / 2 > absi(foe.y - area.get_center().y) - area.size.y / 2 else Vector2i(1, 0)
	return Places.free_beside(world, Rect2i(p + along * step, Vector2i.ONE), e.pos)


## What they'd do, what they are shortest of first.
static func _wishes(e) -> Array:
	var rows := [
		[100.0 - float(e.needs.get("purpose", 100.0)), "hand"],
		[100.0 - float(e.needs.get("belonging", 100.0)), "talk"],
		[100.0 - minf(float(e.needs.get("warmth", 100.0)), float(e.needs.get("comfort", 100.0))), "fire"],
	]
	rows.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	return rows.map(func(r): return r[1])


## Whether `o` has a minute for a talk: idle, or one of the band lending a hand (never the one on watch).
static func _spares(o) -> bool:
	if String(o.ai.get("goal", "")) in ["follow", "sally"]:
		return not String(o.ai.get(KEY, NONE).get("d", "watch")) in ["watch", "talk"] and (o.action == null or String(o.action.type) in ["walk", "work", "build"])
	return o.action == null and String(o.ai.get("goal", "")) in ["", "idle", "company"]


static func _talk(world, defs, e) -> bool:
	var best = null
	var bd := NEAR + 1
	for o in world.bubble():
		if o == e or o.kind != "person" or not o.alive or o.id == world.pc or o.pos == null or not _spares(o) or o.in_break or o.hostile \
				or not o.combat.is_empty() or o.ai.has("commit") or o.ai.has("undead"):
			continue
		var d: int = Lazy.l(COMBAT).dist(o.pos, e.pos)
		if d < bd and Social.opinion(world, e.id, o.id) >= 0.0 and Social.opinion(world, o.id, e.id) >= 0.0 \
				and not Social.tired_of(world, e, o) and not Social.tired_of(world, o, e):
			best = o
			bd = d
	if best == null:
		return false
	_turn_to(world, e, "talk", 0)
	if bd > 1:
		Lazy.l(AI_PATH)._walk(world, defs, e, Places.free_beside(world, Rect2i(best.pos, Vector2i.ONE), e.pos))
		return e.action != null
	var until: int = world.time + int(defs.config.person.chat_minutes) * 60
	e.action = {"type": "chat", "with": best.id, "since": world.time, "until": until, "lead": true}
	best.action = {"type": "chat", "with": e.id, "since": world.time, "until": until, "lead": false}
	if best.ai.has("follow") or best.ai.has("sally"):
		_turn_to(world, best, "talk", 0)
	return true


static func _fire(world, defs, e, place: String) -> bool:
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var best = null
	var bd := 1 << 30
	var area := Places.area(world, place)
	for s in world.structures:
		if not defs.get_def("structures", s.type).has("burns") or not Fire.lit(s) or Places.indoors_at(world, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))) != null:
			continue
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		var d: int = Lazy.l(COMBAT).dist(p, e.pos)
		if area.has_point(p) and d < bd:
			best = s
			bd = d
	if best == null:
		return false
	if not Fire.touches(defs, best, e.pos):
		Lazy.l(AI_PATH)._walk(world, defs, e, Places.beside(world, defs, best, e.pos))
		if e.action == null:
			return false
	_turn_to(world, e, "fire", FIRE_MINUTES)
	return true


static func _hand(world, defs, e, place: String) -> bool:
	var Building = Lazy.l("res://sim/systems/building.gd")
	var AI = Lazy.l(AI_PATH)
	var area := Places.area(world, place)
	for pl in world.plans:
		var p := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
		if area.has_point(p) and Building.missing(defs, pl).is_empty():
			AI._build(world, defs, e, int(pl.id))
			if e.action != null:
				_turn_to(world, e, "hand", HAND_HOURS * 60)
				return true
	var Seek = Lazy.l(SEEK)
	for pid in Seek.WORK:
		if not defs.has("processes", pid) or not AI.could_do(world, defs, e, pid):
			continue
		var had := {}
		for o in defs.get_def("processes", pid).outputs:
			had[String(o.item)] = Inventory.count(e.inventory, String(o.item))
		had.merge(e.ai.get(KEY, NONE).get("h", NONE), true)   # (what they came with, not what they've gathered since)
		var ok: bool = Lazy.l(COMMANDS).apply(world, defs, {"type": "work", "process": pid, "repeat": false, "who": e.id, "ai": true}) == ""
		if not ok:
			var spot: Vector2i = AI._nearest_tag_spot(world, defs, e.pos, String(defs.get_def("processes", pid).get("requires", NONE).get("terrain_tag", "forest")), pid)
			if spot.x >= 0 and spot != e.pos and area.grow(int(Seek.WORK_NEAR)).has_point(spot):
				AI._walk(world, defs, e, spot)
				ok = e.action != null
		if ok:
			_turn_to(world, e, "hand", HAND_HOURS * 60)
			e.ai[KEY]["h"] = had
			return true
	return false


## What they gathered for the village, once there are `least` of it, into its stores.
static func _carry_in(world, defs, e, place: String, s: Dictionary, least: int) -> bool:
	if not s.has("h"):
		return false
	var n := 0
	for item in s.h:
		n += maxi(0, Inventory.count(e.inventory, String(item)) - int(s.h[item]))
	if n < least:
		if least == 1:
			s.erase("h")
		return false
	var store = Places.fullest_store(world, defs, Places.area(world, place))
	if store == null:
		s.erase("h")
		return false
	if not Lazy.l("res://sim/systems/fire.gd").touches(defs, store, e.pos):
		Lazy.l(AI_PATH)._walk(world, defs, e, Places.beside(world, defs, store, e.pos))
		return e.action != null
	for item in s.h:
		_store(world, defs, e, place, String(item), Inventory.count(e.inventory, String(item)) - int(s.h[item]))
	s.erase("h")
	return true


static func _store(world, defs, e, place: String, item: String, n: int) -> void:
	if n <= 0:
		return
	Lazy.l("res://sim/systems/pacts.gd")._into_stores(world, defs, place, item, Inventory.take(e.inventory, item, n))
	world.record("stored", [e.id], {"item": item, "qty": n})
