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
## NPCs (`day`): a village with TEND_LEAST or more it can't see to itself (nobody of it with Medicine)
## draws a healer of a village within TEND_REACH (Medicine TEND_SKILL+, free and well) out on a Tend
## trip to it, on a day's hashed chance TEND_CHANCE (no draw on world.rng): a healer-led band.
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
const TEND_LEAST := 2       # NPCs: a village with this many it can't see to draws a healer
const TEND_REACH := 160     # ...from a village within this many tiles (some three hours' walk)
const TEND_SKILL := 2.0     # ...with this much Medicine
const TEND_CHANCE := 0.3    # ...on a day's chance (a hash)
const NONE := {}
const NO_LIST := []


## The sick and hurt of `place` a healer could still treat, the worst first (nearest the end of its
## window: the window's share left), never the player.
static func patients(world, defs, place: String) -> Array:
	var Disease = Lazy.l(DISEASE)
	var Injuries = Lazy.l(INJURIES)
	var rows := []
	for m in Places.members(world, place):
		if m.id == world.pc or m.kind != "person" or not m.alive or m.ai.has("undead"):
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
			if Injuries.treat(world, defs, h, p, true) == "":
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

## Once a day (Groups.hour at midnight, live): a village with TEND_LEAST it can't see to draws a healer
## of a village within TEND_REACH out on a Tend trip to it, on a hashed chance. How many set out.
static func day(world, defs) -> int:
	if world.skipping or not defs.has("groups", "trip"):
		return 0
	var Trip = Lazy.l(TRIP)
	var d := Clock.day(world.time)
	var n := 0
	var going := {}
	for g in Trip.trips(world):
		if String(Trip.state(g).get("k", "")) == "tend":
			going[String(Trip.state(g).get("to", ""))] = true
	for p in world.map.places:
		var pid := String(p.id)
		if going.has(pid) or not world.place_ids.has(pid):
			continue
		if absi(hash([pid, d, "tend"])) % 1000 >= roundi(TEND_CHANCE * 1000.0):
			continue   # (not today: the cheap test first)
		var folk: Array = Places.members(world, pid)
		if folk.is_empty() or folk.any(func(m): return healer(m) and m.conditions.is_empty()):
			continue   # (they see to their own)
		if patients(world, defs, pid).size() < TEND_LEAST:
			continue
		var h = _healer_for(world, defs, pid)
		if h == null:
			continue
		if Trip.set_trip(world, defs, h, "tend", pid) != "":
			continue
		if Trip.set_out(world, defs, h) != "":
			var tg = Trip.band_of(world, h)
			if tg != null:
				Trip.finish(world, defs, tg, "called_off")
			continue
		going[pid] = true
		n += 1
	return n


## The best healer within TEND_REACH of `pid` who could go: Medicine TEND_SKILL+, grown, well, free,
## not the player, of another village. Null for none.
static func _healer_for(world, defs, pid: String):
	var Groups = Lazy.l(GROUPS)
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var at: Vector2i = Places.area(world, pid).get_center()
	var best = null
	var best_v := 0.0
	for e in world.living_people():
		if e.id == world.pc or e.kind != "person" or not e.alive or e.tier == 3 or float(e.skills.get("medicine", 0.0)) < TEND_SKILL:
			continue
		if e.in_break or e.hostile or not e.conditions.is_empty() or not e.combat.is_empty() or e.pos == null:
			continue
		var home := Places.home_id(world, e)
		if home == "" or home == pid or not world.place_ids.has(home) or Groups.group_of(world, e) != null:
			continue
		var busy := false
		for k in ["sally", "follow", "raid", "calling", "commit", "visit", "trader", "undead", "wandering", "summon"]:
			if e.ai.has(k):
				busy = true
		if busy or not Trouble._grown(world, defs, e):
			continue
		var d := (Vector2(Places.area(world, home).get_center()) - Vector2(at)).length()
		if d > TEND_REACH:
			continue
		var v: float = float(e.skills.get("medicine", 0.0)) / (1.0 + d / 50.0)
		if best == null or v > best_v or (v == best_v and e.id < best.id):
			best = e
			best_v = v
	return best
