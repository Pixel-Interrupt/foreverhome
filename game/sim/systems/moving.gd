extends RefCounted
## People move (0.28, playtest: "let's have people organically join the homestead if it's
## substantially better than where they live, with respect to their needs. And let's have
## people leave the homestead if their needs aren't being met BUT take into account bond
## with the homestead/bond with the PC. Basically make sure people move around a bit. It
## can be rare").
##
## Once a day each settled person weighs where they live against the other settlements:
##  - how a place provides (`provision`, 0..1): days of food a head in its store, a bed for
##    them, a fire with fuel;
##  - what holds them where they are (`ties`): what they think of the people they live
##    with, how long they've lived there, and, at the player's home, what they think of the
##    player (a friend of the player's is held hardest);
##  - what draws them elsewhere (`pull`): a friend who lives there, and what they think of
##    its people.
## When somewhere else beats home by BETTER_BY and has a bed and food to spare, they move
## with chance MOVE_CHANCE a day; having moved, they stay put for SETTLE_DAYS. So it is
## rare, and it has a reason that is said (`moved` carries it).
##
## 1.5 (partners_move_together): someone who lives with their partner goes with them or hardly at
## all. Where the partner would sooner go along than stay behind, and there are beds for both, the
## partner holds nobody back and they move together (`go`); else the partner is the strongest tie.
##
## Not the player, a band's people, a trader, someone on a promise or a raid. Runs live
## (Sim.step's day change) and in the day step (Chronicle.day).

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")

const BETTER_BY := 0.3          # how much better somewhere else must be, ties and all
const MOVE_CHANCE := 0.12       # a day, while that holds
const SETTLE_DAYS := 20
const FOOD_DAYS_FULL := 10.0    # days of food a head that count as plenty
const W_FOOD := 0.6
const W_BED := 0.25
const W_FIRE := 0.15
const TIE_PEOPLE := 0.3         # at most, from regard for those lived with (at +100)
const TIE_YEARS := 0.05         # a year lived there, to TIE_YEARS_MAX
const TIE_YEARS_MAX := 0.2
const TIE_PLAYER := 0.35        # at most, from regard for the player, at the player's home
const TIE_PLAYER_FRIEND := 0.2  # more, for a friend of the player's
const TIE_TRADE := 0.3          # 1.2 (sell_to_eat): its caravans brought food home within TRADE_DAYS: they see the food coming (the floor: a village fed by selling doesn't empty for food)
const TRADE_DAYS := 15
const PULL_FRIEND := 0.15       # a friend lives there
const PULL_PEOPLE := 0.15       # at most, from regard for its people
const TIE_PARTNER := 0.4        # 1.5 (partners_move_together): a partner they live with: more than a full store and nothing else
const PULL_PARTNER := 0.4       # ...or one who lives there
const COMPANY := "res://sim/systems/company.gd"   # 1.6 (seek_company): and the lonely go to people they like (`draw`)


## How well a place would provide for one more (or for `e`, who lives there): 0..1, and why
## it falls short: {"score", "food_days", "bed", "fire"}.
static func provision(world, defs, place_id: String, e, lives_there: bool, seen := {}) -> Dictionary:
	var at: Dictionary = _place(world, defs, place_id, seen)
	var heads: int = at.people.size() + (0 if lives_there else 1)
	var food_days: float = float(at.food) / (float(at.per_day) * maxi(1, heads))
	var bed: bool = (e.bed != null and at.area.has_point(e.bed)) if lives_there else bool(at.free_bed)
	var fire: bool = at.fire
	var score: float = W_FOOD * clampf(food_days / FOOD_DAYS_FULL, 0.0, 1.0) + (W_BED if bed else 0.0) + (W_FIRE if fire else 0.0)
	return {"score": score, "food_days": food_days, "bed": bed, "fire": fire}


## What `provision`, `ties` and `pull` need to know of a place, worked out once and kept in
## `seen` (one day's weighing asks it of every place for every person: without this the
## day step spent a third of its time here). `day` empties `seen` when someone moves.
static func _place(world, defs, place_id: String, seen: Dictionary) -> Dictionary:
	if seen.has(place_id):
		return seen[place_id]
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var area := Places.area(world, place_id)
	var store = Raids.store_in(world, area)
	var fire := false
	for s in Places.in_area(world, area):   # 0.45 (speed): the home's structures, kept
		if defs.get_def("structures", s.type).has("burns") and float(s.get("fuel", 0.0)) > 0.0:
			fire = true
			break
	var at := {
		"area": area,
		"people": Raids.members(world, place_id).filter(func(m): return m.alive),
		"food": Places.food_at(world, defs, area) if store != null else 0.0,   # 0.38: every store at home
		"per_day": Raids.per_day_food(defs),
		"free_bed": Places.free_bed(world, defs, area).x >= 0,
		"fire": fire,
	}
	seen[place_id] = at
	return at


static func _regard_for(world, e, people: Array) -> float:
	var total := 0.0
	var n := 0
	for m in people:
		if m.id != e.id and m.alive:
			total += Social.opinion(world, e.id, m.id)
			n += 1
	return total / float(n) if n > 0 else 0.0


## What holds `e` where they live.
static func ties(world, e, home_id: String, seen := {}) -> float:
	var t: float = TIE_PEOPLE * clampf(_regard_for(world, e, _place(world, world._defs, home_id, seen).people) / 100.0, 0.0, 1.0)
	for b in Social.bonds_of(world, e.id, "home"):
		var years: float = float(world.time - int(b.since)) / float(Clock.year_seconds(world._defs.config.calendar)) if world._defs != null else 0.0
		t += minf(TIE_YEARS_MAX, TIE_YEARS * maxf(0.0, years))
	var pc = world.pc_entity()
	if pc != null and pc.alive and Places.home_id(world, pc) == home_id:
		t += TIE_PLAYER * clampf(Social.opinion(world, e.id, pc.id) / 100.0, 0.0, 1.0)
		if not Social.bonds_between(world, e.id, pc.id, "friend").is_empty():
			t += TIE_PLAYER_FRIEND
	if partners_in(world, e, home_id).size() > 0:   # 1.5
		t += TIE_PARTNER
	if world._defs != null:   # 0.54 (systems/bent.gd): sharing home's ways holds them; being at odds with them loosens it
		t += Lazy.l("res://sim/systems/bent.gd").moving_term(world, world._defs, e, home_id)
	t += Lazy.l("res://sim/systems/culture.gd").pull(world, home_id)   # 0.78: a village with draw holds its people...
	var he = world.entities.get(int(world.place_ids.get(home_id, -1)))
	if he != null and he.ai.has("fed_at") and Clock.day(world.time) - int(he.ai.fed_at) <= TRADE_DAYS:
		t += TIE_TRADE
	return t


## What draws `e` to a place they don't live in.
static func pull(world, e, place_id: String, seen := {}) -> float:
	var people: Array = _place(world, world._defs, place_id, seen).people
	var p: float = PULL_PEOPLE * clampf(_regard_for(world, e, people) / 100.0, 0.0, 1.0)
	for m in people:
		if m.alive and not Social.bonds_between(world, e.id, m.id, "friend").is_empty():
			p += PULL_FRIEND
			break
	if partners_in(world, e, place_id).size() > 0:   # 1.5
		p += PULL_PARTNER
	if world._defs != null:   # 0.54: a village that thinks as they do draws them; one at odds with them pushes away
		p += Lazy.l("res://sim/systems/bent.gd").moving_term(world, world._defs, e, place_id)
	p += Lazy.l("res://sim/systems/culture.gd").pull(world, place_id)   # 0.78: ...and draws others to it
	return p


## 1.5: `e`'s living partners whose home is `place_id`.
static func partners_in(world, e, place_id: String) -> Array:
	var out := []
	for b in Social.bonds_of(world, e.id, "partner"):
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and o.alive and Places.home_id(world, o) == place_id:
			out.append(o)
	return out


## 1.5: whether every partner `e` lives with would go along to `to`: free to, not turned from it, a
## bed there for each, and no worse off with `e` there than without them here. True with no partner.
static func all_follow(world, defs, e, to: String, seen := {}) -> bool:
	var home := Places.home_id(world, e)
	var mates := partners_in(world, e, home)
	if mates.is_empty():
		return true
	if Places.free_beds(world, defs, Places.area(world, to)) < 1 + mates.size():
		return false
	var there: Dictionary = _place(world, defs, to, seen)
	var Hollow = Lazy.l("res://sim/systems/hollow.gd")
	for m in mates:
		if not _settled(world, m) or Lazy.l("res://sim/systems/welcome.gd").turned_from(world, m, to) \
				or Lazy.l("res://sim/systems/repute.gd").shunned_at(world, defs, m, to, there.people):
			return false
		var stay: float = float(provision(world, defs, home, m, true, seen).score) + ties(world, m, home, seen) - TIE_PARTNER
		var leave: float = float(provision(world, defs, to, m, false, seen).score) + pull(world, m, to, seen) + PULL_PARTNER \
				+ Lazy.l("res://sim/systems/comfort.gd").restless(defs, m) + Hollow.move_push(world, defs, m, home) - Hollow.move_push(world, defs, m, to)
		if leave < stay:
			return false
	return true


## 1.5: `e` moves, and the partners they live with go along where they would (`all_follow`). (1.6: `by`: who asked them.)
static func go(world, defs, e, to: String, why: String, by := -1) -> void:
	var mates := partners_in(world, e, Places.home_id(world, e)) if all_follow(world, defs, e, to) else []
	move(world, defs, e, to, why, -1, by)
	for m in mates:
		move(world, defs, m, to, "partner", e.id)


static func _settled(world, e) -> bool:
	if e.kind != "person" or not e.alive or e.id == world.pc or e.in_break:
		return false
	for k in ["trader", "raid", "commit", "calling", "wandering"]:
		if e.ai.has(k):
			return false
	var home := Places.home_id(world, e)
	return home != "" and not Places.is_group_home(home) and world.place_ids.has(home)


## Where `e` would rather live, if anywhere: {"to", "gain", "why"} or {}.
static func better_place(world, defs, e, seen := {}) -> Dictionary:
	world._defs = defs
	var home := Places.home_id(world, e)
	var here: Dictionary = provision(world, defs, home, e, true, seen)
	var stay := -1.0  # worked out only when somewhere could beat home (ties are never negative)
	var best := {}
	var restless: float = Lazy.l("res://sim/systems/comfort.gd").restless(defs, e)   # 0.39: wanting for more at home loosens it
	var Hollow = Lazy.l("res://sim/systems/hollow.gd")
	var hollowed: float = Hollow.move_push(world, defs, e, home)   # 0.86: the unwilling leave hollowed land
	restless += hollowed
	var with_mate: bool = partners_in(world, e, home).size() > 0   # 1.5
	var missing: float = Lazy.l(COMPANY).misses(world, defs, e)   # 1.6: how lonely they are
	var by_home: float = Lazy.l(COMPANY).draw(world, e, _place(world, defs, home, seen).people, missing)
	var mate_away: float = PULL_PARTNER if not with_mate and not Social.bonds_of(world, e.id, "partner").is_empty() else 0.0
	for p in world.map.places:
		var pid := String(p.id)
		if pid == home or not world.place_ids.has(pid) or Lazy.l("res://sim/systems/salt.gd").barred(world, pid):   # (0.77: razed and salted)
			continue
		var at: Dictionary = _place(world, defs, pid, seen)
		if not at.has("as_new"):
			at["as_new"] = provision(world, defs, pid, e, false, seen)  # the same for anyone who doesn't live there
		var there: Dictionary = at.as_new
		# Somewhere to go to: a bed, a few days' food with them in it, and someone living there.
		if not bool(there.bed) or float(there.food_days) < 3.0 or _place(world, defs, pid, seen).people.is_empty():
			continue
		if Lazy.l("res://sim/systems/welcome.gd").turned_from(world, e, pid):
			continue   # 0.96: its head turned them away lately
		if Lazy.l("res://sim/systems/repute.gd").shunned_at(world, defs, e, pid, _place(world, defs, pid, seen).people):
			continue   # 0.59: a village that has heard ill of them won't have them
		var Bent = Lazy.l("res://sim/systems/bent.gd")
		if float(there.score) + PULL_FRIEND + PULL_PEOPLE + 2.0 * Bent.moving_most(defs) + Lazy.l("res://sim/systems/culture.gd").PULL_MOST + mate_away + missing * Lazy.l(COMPANY).DRAW - float(here.score) + restless < BETTER_BY:
			continue  # not even with a friend there, no ties here and the best fit (0.54) there and the worst here
		if stay < 0.0:
			stay = float(here.score) + ties(world, e, home, seen)
			if with_mate:
				stay -= TIE_PARTNER   # (put back below, unless they'd go together)
		var gain: float = float(there.score) + pull(world, e, pid, seen) - stay + restless - Hollow.move_push(world, defs, e, pid)
		var for_company: float = Lazy.l(COMPANY).draw(world, e, at.people, missing) - by_home if missing > 0.0 else 0.0
		gain += for_company
		if with_mate and gain >= BETTER_BY and gain < BETTER_BY + TIE_PARTNER and not all_follow(world, defs, e, pid, seen):
			continue
		if gain >= BETTER_BY and gain > float(best.get("gain", 0.0)):
			var why := "food" if float(here.food_days) < float(there.food_days) * 0.5 else ("bed" if not bool(here.bed) else ("fire" if not bool(here.fire) else "people"))
			if hollowed > 0.0 and gain - hollowed < BETTER_BY:
				why = "hollow"   # 0.86: it was the land going grey about home that tipped it
			elif for_company > 0.0 and gain - for_company < BETTER_BY:
				why = "company"   # 1.6: it was the people there
			elif why == "people" and restless - hollowed > 0.0 and gain - restless + hollowed < BETTER_BY:
				why = "comfort"   # 0.39: it was wanting for more that tipped it
			elif why == "people" and Bent.moving_term(world, defs, e, pid) - Bent.moving_term(world, defs, e, home) > 0.0 \
					and gain - (Bent.moving_term(world, defs, e, pid) - Bent.moving_term(world, defs, e, home)) < BETTER_BY:
				why = "view"   # 0.54: it was the way they think there that tipped it
			best = {"to": pid, "gain": gain, "why": why}
	return best


## 1.6 (seek_company): what `e` would gain by living at `pid`, as `better_place` weighs it; far under nothing
## when they couldn't or wouldn't go there at all.
static func gain_at(world, defs, e, pid: String) -> float:
	world._defs = defs
	var home := Places.home_id(world, e)
	var seen := {}
	var there: Dictionary = provision(world, defs, pid, e, false, seen)
	var people: Array = _place(world, defs, pid, seen).people
	if pid == home or not bool(there.bed) or float(there.food_days) < 3.0 or Lazy.l("res://sim/systems/salt.gd").barred(world, pid) \
			or Lazy.l("res://sim/systems/welcome.gd").turned_from(world, e, pid) or Lazy.l("res://sim/systems/repute.gd").shunned_at(world, defs, e, pid, people):
		return -INF
	var Hollow = Lazy.l("res://sim/systems/hollow.gd")
	var stay: float = float(provision(world, defs, home, e, true, seen).score) + ties(world, e, home, seen)
	if not partners_in(world, e, home).is_empty():
		if not all_follow(world, defs, e, pid, seen):
			return -INF
		stay -= TIE_PARTNER
	var missing: float = Lazy.l(COMPANY).misses(world, defs, e)
	return float(there.score) + pull(world, e, pid, seen) - stay + float(Lazy.l("res://sim/systems/comfort.gd").restless(defs, e)) \
			+ Hollow.move_push(world, defs, e, home) - Hollow.move_push(world, defs, e, pid) \
			+ Lazy.l(COMPANY).draw(world, e, people, missing) - Lazy.l(COMPANY).draw(world, e, _place(world, defs, home, seen).people, missing)


## Once a day: anyone with somewhere better to be may go there.
static func day(world, defs) -> void:
	world._defs = defs
	var scale := 1.0   # 0.32+: weighed every third day while skipping, the chance scaled to match
	if world.skipping:
		if Clock.day(world.time) % 3 != 0:
			return
		scale = 3.0
	var seen := {}
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts: a part's own people weigh moving
	for id in world.entity_ids():
		var e = world.entities[id]
		if not _settled(world, e) or not Night.mine(e):
			continue
		if world.time - int(e.ai.get("moved_at", -SETTLE_DAYS * Clock.DAY)) < SETTLE_DAYS * Clock.DAY:
			continue
		if e.ai.has("faith") and e.ai.has("aim"):   # 0.81: a life lived for their god, nobody of it at home (a hash, no draw)
			var to: String = Lazy.l("res://sim/systems/gods.gd").move_to(world, defs, e, seen)
			if to != "" and all_follow(world, defs, e, to, seen) and Lazy.l("res://sim/systems/welcome.gd").may_move(world, defs, e, to, "faith"):
				go(world, defs, e, to, "faith")
				seen.clear()
				continue
		# 0.45 (speed: weighing every place for everyone was most of this, and nearly all of them
		# then failed the roll): the roll first, then where they'd go. The same chance.
		if world.rng.randf() >= minf(0.95, MOVE_CHANCE * scale):
			continue
		var b := better_place(world, defs, e, seen)
		if b.is_empty():
			continue
		if not Lazy.l("res://sim/systems/welcome.gd").may_move(world, defs, e, String(b.to), String(b.why)):   # 0.96: the head of where they'd go says yes first (systems/welcome.gd)
			continue
		go(world, defs, e, String(b.to), String(b.why))
		if String(b.why) == "company":
			Lazy.l(COMPANY).moved_for(world, e)
		seen.clear()  # the places are not as they were


## `e` goes to live at a place: the home bond, a bed there, and where they stand.
## (1.5: `with`: the partner they go along with, for the telling.)
static func move(world, defs, e, to: String, why: String, with := -1, by := -1) -> void:
	var from := Places.home_id(world, e)
	for b in Social.bonds_of(world, e.id, "home"):
		Social.end(world, b, "moved")
	Social.form(world, "home", e.id, world.place_ids[to])
	var area := Places.area(world, to)
	var bed := Places.free_bed(world, defs, area, e)
	e.bed = bed if bed.x >= 0 else null
	for k in ["goal", "next_think", "idle_until"]:
		e.ai.erase(k)
	e.ai["moved_at"] = world.time
	if e.tier >= 2:   # (0.49: or tier 3: the tiers' next update decides which, at the new home)
		e.pos = area.get_center()
		e.action = null
	var data := {"from": from, "to": to, "why": why}
	if with >= 0:
		data["with"] = with
	if by >= 0:
		data["by"] = by
	world.record("moved", [e.id], data, true)
