extends RefCounted
## 0.92: Tend, a healer's trip (the designer's decision 2: "go to a village, treat its sick, paid in
## goods/regard"). One more trip kind for any band (trip.gd KINDS): its places are the villages with
## someone sick or hurt a healer could still treat (`targets`); there for TEND_HOURS, the band's healers
## (Medicine 1+, not the player: the player treats by hand, Talk → Treat, as a caravan's player trades
## by hand) each see to TEND_EACH of the village's sick and hurt, the worst first, by the very treating
## anyone does (Injuries.treat, a dose in hand used: 0.89), thanked as any healing is
## (Injuries.thank_healer). At the end the village pays for every one the band treated while there, the
## player's own treating counted too: regard from the household and, with what it can spare, goods
## (Services.pay, the healer's service's own payment) and the name for it (Services.served: Repute's
## healer). Away from the player the same at once (`resolve_away`).
##
## NPCs, 1.7 (healers_sent_out; the designer: "a place that sends out healers to heal sick people they hear of"):
##  - one who **hears** (`day`) of sick or hurt people in a village within TEND_REACH whom nobody there has the skill for
##    (`beyond`) goes, when it matters enough to them (`want`: they live for healing, want to be thought well of, or
##    their home is short of food and there is pay in it) for the walk it is. Not while their own have need of them.
##  - one who is **asked** (`sent_for`, from Asks) and says yes sets out the same way, and is there when they have walked it.
## No chance sends anybody anywhere.
##
## Driven by: the healer's Purpose, Esteem, and hunger at home. Over-optimised: a healer on the road heals nobody at home,
## farms nothing, and carries home what they catch.
##
## State: none of its own (the trip's `ai.trip` on the band, `at` when there). Ties and cost: CLAUDE.md
## "0.92 (the permanent band)".

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")

const TRIP := "res://sim/systems/trip.gd"
const GROUPS := "res://sim/systems/groups.gd"
const DISEASE := "res://sim/systems/disease.gd"
const INJURIES := "res://sim/systems/injuries.gd"
const SERVICES := "res://sim/systems/services.gd"

const TEND_HOURS := 3       # at the village
const TEND_EACH := 4        # patients a healer of the band sees to there
const TEND_PAY := 0.25      # Services.pay's weight a patient treated (regard x the household, goods by what it can spare)
const TEND_PAY_MOST := 1.5
const TEND_REACH := 160     # NPCs: to a village within this many tiles (some three hours' walk)
const TEND_SKILL := 2.0     # ...with this much Medicine
const WANT_LEAST := 0.25    # how much they want to, at all
const LIVES_FOR := 0.8      # ...one who lives for healing, or for looking after people
const CARING := 0.3         # ...and more of one who is caring; a lazy one less
const DAY_WORTH := 1.0      # a day on the road is worth this much wanting, x who is there to heal
const ASKED_MOST := 24.0    # hours' walk: further, one asked can't
const NONE := {}
const NO_LIST := []


## The sick and hurt of `place` a healer could still treat, the worst first (nearest the end of its
## window: the window's share left), never the player.
static func patients(world, defs, place: String) -> Array:
	var Disease = Lazy.l(DISEASE)
	var Injuries = Lazy.l(INJURIES)
	var rows := []
	for m in Places.members(world, place):
		if m.id == world.pc or m.kind != "person" or not m.alive or m.ai.has("undead") or m.ai.has("cure"):   # (1.7: gone to be healed elsewhere)
			continue
		var cases: Array = Disease.treatable(world, defs, m)
		var hurt: Array = Injuries.treatable(world, defs, m)
		if cases.is_empty() and hurt.is_empty():
			continue
		var since := 0
		for c in cases:
			since = maxi(since, world.time - int(c.since))
		for i in hurt:
			since = maxi(since, world.time - int(i.since))
		rows.append([m, since])
	rows.sort_custom(func(a, b): return int(a[1]) > int(b[1]) if int(a[1]) != int(b[1]) else a[0].id < b[0].id)
	return rows.map(func(r): return r[0])


## Trip.targets for `tend`: each village (not `e`'s home) with someone to treat: {to, nm, x, y, d, n}.
static func targets(world, defs, e) -> Array:
	var out := []
	var home := Places.home_id(world, e)
	var C = Lazy.l("res://sim/systems/combat.gd")
	for p in world.map.places:
		var pid := String(p.id)
		if pid == home or not world.place_ids.has(pid) or Places.members(world, pid).is_empty():
			continue
		var n := patients(world, defs, pid).size()
		if n == 0:
			continue
		var area := Places.area(world, pid)
		var at: Vector2i = Places.free_beside(world, Rect2i(area.get_center(), Vector2i.ONE), e.pos)
		if at.x < 0:
			continue
		out.append({"to": pid, "nm": Places.label(world, pid), "x": at.x, "y": at.y, "d": C.dist(e.pos, at), "n": n})
	return out


## A healer of the band: Medicine 1+ (Injuries.treat's own rule).
static func healer(e) -> bool:
	return e != null and e.alive and float(e.skills.get("medicine", 0.0)) >= 1.0


## Trip._there for `tend`: true while it goes on; over after TEND_HOURS.
static func there(world, defs, g, leader) -> bool:
	var tr: Dictionary = Lazy.l(TRIP).state(g)
	if world.time - int(tr.get("at", world.time)) >= TEND_HOURS * Clock.HOUR:
		done(world, defs, g, false)
		return false
	return true


## The band's healers treat, the village pays for everyone the band treated since it came, the trip ends.
static func done(world, defs, g, away: bool) -> void:
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = Trip.state(g)
	var place := String(tr.get("to", ""))
	var since := int(tr.get("at", world.time))
	var band: Array = Lazy.l(GROUPS).members(world, g)
	var Injuries = Lazy.l(INJURIES)
	var queue := patients(world, defs, place)
	for h in band:
		if h.id == world.pc or not healer(h):
			continue
		var seen := 0
		for p in queue.duplicate():
			if seen >= TEND_EACH:
				break
			if Injuries.treat(world, defs, h, p, true) == "":   # (1.7: what's past this one's skill stays in the queue for the next)
				Injuries.thank_healer(world, defs, h, p)
				queue.erase(p)
				seen += 1
	var ids := {}
	for b in band:
		ids[int(b.id)] = true
	var by := {}   # healer id -> patients treated here since the band came
	var healed := {}
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < since:
			break
		if String(ev.kind) != "treated" or ev.who.size() < 2 or not ids.has(int(ev.who[1])):
			continue
		var pt = world.entities.get(int(ev.who[0]))
		if pt == null or Places.home_id(world, pt) != place or healed.has(int(pt.id)):
			continue
		healed[int(pt.id)] = true
		by[int(ev.who[1])] = int(by.get(int(ev.who[1]), 0)) + 1
	var got := {}
	var Services = Lazy.l(SERVICES)
	for hid in by:
		var h = world.entities.get(int(hid))
		if h == null or not h.alive:
			continue
		var paid: Dictionary = Services.pay(world, defs, h, place, -1, minf(TEND_PAY_MOST, TEND_PAY * float(by[hid])), true)
		for item in paid:
			got[item] = int(got.get(item, 0)) + int(paid[item])
		Services.served(world, h, place, "healer")
	var data := {"healed": healed.size(), "got": got}
	if away:
		data["away"] = 1
	Trip.finish(world, defs, g, "tended" if not healed.is_empty() else "untended", data)


## Trip.resolve_away for `tend`: there and done at once.
static func resolve_away(world, defs, g) -> void:
	var tr: Dictionary = Lazy.l(TRIP).state(g)
	tr["stage"] = "there"
	tr["at"] = world.time
	done(world, defs, g, true)


# --- NPCs: a healer-led band ------------------------------------------------------------------------

## Those of `patients` nobody of the village itself has the skill for.
static func beyond(world, defs, pid: String) -> Array:
	var folk: Array = Places.members(world, pid).filter(func(m): return healer(m) and not Lazy.l(DISEASE).bedridden(defs, m))
	return patients(world, defs, pid).filter(func(p): return not folk.any(func(m): return m != p and can(world, defs, m, p)))


## Whether `h` has the skill for anything that ails `p`, in time.
static func can(world, defs, h, p) -> bool:
	return not Lazy.l(DISEASE).treatable_by(world, defs, h, p).is_empty() or not Lazy.l(INJURIES).treatable_by(world, defs, h, p).is_empty()


## Once a day (Bands.day, live): whoever has heard of sick people nobody is treating, and cares to, goes. How many set out.
static func day(world, defs) -> int:
	if world.skipping or not defs.has("groups", "trip"):
		return 0
	var n := 0
	var going := _going(world)
	for p in world.map.places:
		var pid := String(p.id)
		if going.has(pid) or not world.place_ids.has(pid):
			continue
		var sick := beyond(world, defs, pid)
		if sick.is_empty():
			continue
		var h = _healer_for(world, defs, pid, sick)
		if h != null and send(world, defs, h, pid):
			going[pid] = true
			n += 1
	return n


static func _going(world) -> Dictionary:
	var Trip = Lazy.l(TRIP)
	var out := {}
	for g in Trip.trips(world):
		if String(Trip.state(g).get("k", "")) == "tend":
			out[String(Trip.state(g).get("to", ""))] = true
	return out


## `h` sets out for `pid` now. Whether they could.
static func send(world, defs, h, pid: String) -> bool:
	var Trip = Lazy.l(TRIP)
	if Trip.set_trip(world, defs, h, "tend", pid) != "":
		return false
	if Trip.set_out(world, defs, h) != "":
		var tg = Trip.band_of(world, h)
		if tg != null:
			Trip.finish(world, defs, tg, "called_off")
		return false
	return true


## Asked by a household of `pid` (Asks) and willing: on their way, or there is one already. Whether the sick there can count on it.
static func sent_for(world, defs, h, pid: String) -> bool:
	if _going(world).has(pid):
		return true
	return _free(world, defs, h) and hours_to(world, defs, h, pid) <= ASKED_MOST and send(world, defs, h, pid)


static func hours_to(world, defs, h, pid: String) -> float:
	var d := (Vector2(Places.home_area(world, h).get_center()) - Vector2(Places.area(world, pid).get_center())).length()
	return d * 1.3 / maxf(1.0, float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, h)))


## Whether healing, or looking after people, is what `h` lives for.
static func lives_for(h) -> bool:
	var aim: Dictionary = Lazy.l("res://sim/systems/purpose.gd").goal_of(h)
	return String(aim.get("skill", "")) == "medicine" or String(aim.get("id", "")).begins_with("care") or String(aim.get("id", "")).begins_with("healer")


## How much `h` wants to go and heal people, 0..1.
static func want(world, defs, h) -> float:
	var w: Array = Lazy.l("res://sim/systems/escort.gd").want(world, defs, h)   # (the pay, or to be thought well of)
	var v := float(w[1]) if String(w[0]) != "practice" else 0.0
	if lives_for(h):
		v = maxf(v, LIVES_FOR)
	for t in Lazy.l("res://sim/systems/traits.gd").of(defs, h):
		v += {"caring": CARING, "lazy": -CARING}.get(String(t), 0.0)
	return clampf(v, 0.0, 1.0)


## Whether `h` or a housemate has had word of sick people at `pid` (News), or cares for one of `sick`.
static func heard(world, h, pid: String, sick: Array) -> bool:
	var News = Lazy.l("res://sim/systems/news.gd")
	var Social = Lazy.l("res://sim/systems/social.gd")
	for m in Places.members(world, Places.home_id(world, h)):
		if not m.alive:
			continue
		for it in m.ai.get("news", NO_LIST):
			if String(it.get("k", "")) == "fell_ill" and String(it.get("p", "")) == pid and News.fresh(world, it):
				return true
	return sick.any(func(p): return not Social.bonds_between(world, h.id, p.id).is_empty())


## Whoever within TEND_REACH wants most to go to the `sick` of `pid`, for the walk it is: null when nobody does.
static func _healer_for(world, defs, pid: String, sick: Array):
	var at: Vector2i = Places.area(world, pid).get_center()
	var best = null
	var best_v := 0.0
	for e in world.living_people():
		if float(e.skills.get("medicine", 0.0)) < TEND_SKILL or not _free(world, defs, e) or Places.home_id(world, e) == pid:
			continue
		if (Vector2(Places.home_area(world, e).get_center()) - Vector2(at)).length() > TEND_REACH:
			continue
		var n: int = sick.filter(func(p): return can(world, defs, e, p)).size()
		if n == 0 or not heard(world, e, pid, sick):
			continue
		if patients(world, defs, Places.home_id(world, e)).any(func(p): return p != e and can(world, defs, e, p)):
			continue   # (their own first)
		var w := want(world, defs, e)
		var v := w * float(mini(n, TEND_EACH)) - DAY_WORTH * 2.0 * hours_to(world, defs, e, pid) / 24.0
		if w < WANT_LEAST or v <= 0.0:
			continue
		if best == null or v > best_v or (v == best_v and e.id < best.id):
			best = e
			best_v = v
	return best


## Grown, well, at home, and on nothing else.
static func _free(world, defs, e) -> bool:
	if e.id == world.pc or e.kind != "person" or not e.alive or e.tier == 3 or e.in_break or e.hostile or not e.conditions.is_empty() or not e.combat.is_empty() or e.pos == null:
		return false
	var home := Places.home_id(world, e)
	if home == "" or not world.place_ids.has(home) or Places.is_group_home(home) or Lazy.l(GROUPS).group_of(world, e) != null:
		return false
	return not Lazy.l("res://sim/systems/surplus.gd").BUSY.any(func(k): return e.ai.has(k)) and Lazy.l("res://sim/systems/trouble.gd")._grown(world, defs, e)
