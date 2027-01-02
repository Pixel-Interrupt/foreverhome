extends RefCounted
## The day of prayer (0.60, the religion release; playtest: "join the church, pray once a week,
## be among people who worship the same god"). Config `worship` (data/config/worship.json says
## what each number does); the theme it serves is `pious` (data/config/themes.json).
##
## Every village keeps one day in `week_days` (its own, from its id). On it, at `from_hour` and
## its own minute, the call goes out (`_call`): each of its people would come with a chance of
## `attend_lean` x their own lean to faith + `attend_village` x the village's `worship` effect
## (a hash of who and which week decides, never world.rng: no other dice move). Those free and
## near the player walk to the house of prayer (any structure with a `worship` effect: 0.87, the
## chapel taken out, the village's best god shrine; without one, the middle of the village) and stand there (AI goal `worship`); away
## from the player the hour is theirs (Tiers' arm). When it ends (`_gather`, `minutes` later):
## who is there kept it: in the bubble whoever stands within `reach` of the house, awake and
## out of a fight (the player as anyone, of any village); away, those who were called; in tier
## 3, those who would come. In the day step the household keeps it on its day (`day_step`).
##
## 1.7 (prayer_by_god; the designer waited at the call and nobody came, half the village following the Anvil): whoever
## keeps a god of their own is called too, whatever they think of faith as a way of life, with no hash about it. How
## hard the call pulls is their devotion (`pull`: `god_pull` + `god_pull_favour` x favour, from below a chore to above
## every one): the lukewarm come when there's little else to do, the devout leave their work for it, and nobody comes
## starving. They go first of all to a shrine of their own god (`house_for`: the best the village has), else where the
## rest gather; each gathering is kept by those who are at it.
##
## Driven by: devotion (favour with their god: offerings, prayers, and taboos kept) against the day's work and needs;
## and, for the rest, the lean to faith as a way of life, theirs and the village's.
## Over-optimised: a village where everybody is devout loses an hour and a half of everyone's work on its day; one with a
## shrine to every god prays in small handfuls, each worth less for the company it lacks.
## Ties and cost: Gods (favour, shrines), the AI's scores, belonging, regard. One look at a village's buildings a week.
##
## What keeping it does (`keep`, the one place it is written):
##  - `ai.worship` {d, v, n, w}: the day, its worth in hundredths (the house's `worship` or
##    `open_air`, x the keeping itself and the company: `company_share` x others / (others +
##    `company`)), quarters kept toward the aim, the week. `kept(e)` reads it, full for
##    `fresh_days` then fading over `fade_days`: a continuous function of when and how;
##  - belonging x the need's `per_worship` (Needs.belonging_target): it needs no friendships;
##  - regard `regard` each way between those who kept it together (bonds);
##  - a tie to home (Bent.moving_term: `tie`) and an easing of the wish to leave (Bent.misfit:
##    `hold`), and `view` of it toward faith in their own view (Bent.view_arr's aims);
##  - the aim to keep the faith (Purpose, kind `worship`: `n` quarters);
##  - the player's nature (deeds `worshipped`, `prayed`), and word of it (repute `devout`,
##    from the `worshipped` event).
## The player may also pray alone at a shrine of their own god any day (`pray`, once a day; 0.87:
## was a chapel): worth `alone`.
## Nothing runs at night: the call and the gathering are by day, a place at a minute, and only
## on its day; the day step's is once a week a household.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

const KEY := "worship"        # a person's ai: {d: day kept, v: hundredths, n: quarters kept, w: week}
const CALL := "pray_call"     # a person's ai while called: {p: place, x, y, until}
const LAST := "worship_last"  # a place entity's ai: {d: day, n: how many kept it, h: 1 at a house of prayer}
const PRAYED := "prayed_day"  # a person's ai: the day they last prayed alone
const SCORE := 0.46           # the AI's goal: above the household's wants and a feast, below a pressing need
const GODS := "res://sim/systems/gods.gd"
const PRESSING := 30.0        # a need below this keeps them from it (where no hour is lived)
const NONE := {}

static var off := false       # tools: the before


static func cfg(defs) -> Dictionary:
	if off or defs.config.get("themes", NONE).is_empty():
		return NONE   # (no ways, no faith to keep: a tool's themes off turns the day of prayer off too)
	return defs.config.get("worship", NONE)


## A place's own number from its id (the asks' hash with its own salt).
static var _hashes := {}

static func _hash(pid: String) -> int:
	var got = _hashes.get(pid)
	if got != null:
		return got
	var h := 0
	var s := "pray:" + pid
	for i in s.length():
		h = (h * 31 + s.unicode_at(i)) % 9973
	if _hashes.size() > 256:
		_hashes.clear()
	_hashes[pid] = h
	return h


## Whether today is a place's day of prayer.
static func is_day(world, defs, pid: String, day := -1) -> bool:
	var c := cfg(defs)
	if c.is_empty():
		return false
	var d := Clock.day(world.time) if day < 0 else day
	return (d + _hash(pid)) % int(c.week_days) == 0


## Days until a place's next day of prayer (0: today).
static func days_to(world, defs, pid: String) -> int:
	var c := cfg(defs)
	if c.is_empty():
		return -1
	var wk := int(c.week_days)
	return (wk - (Clock.day(world.time) + _hash(pid)) % wk) % wk


## The minute of the day (since midnight) a place's call goes out.
static func call_minute(defs, pid: String) -> int:
	var c := cfg(defs)
	return int(c.from_hour) * 60 + (_hash(pid) / 7) % (int(c.spread_minutes) + 1)


# --- who leans to it ---------------------------------------------------------------------------

static var _ti_defs = null
static var _ti := -1

## The theme's index in Bent.ids (-1 without it).
static func theme_index(defs) -> int:
	if not is_same(_ti_defs, defs):
		var c := cfg(defs)
		_ti = Lazy.l("res://sim/systems/bent.gd").ids(defs).find(String(c.get("theme", ""))) if not c.is_empty() else -1
		_ti_defs = defs
	return _ti


## How far someone's own view leans to faith, 0..2 (as a theme's strength: share x n - 1).
static func lean(defs, e) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	var v = e.ai.get("view")
	if not v is Dictionary:
		return 0.0
	var n := float(Lazy.l("res://sim/systems/bent.gd").ids(defs).size())
	return clampf(float(v.get(String(c.theme), 0)) / 1000.0 * n - 1.0, 0.0, 2.0)


## The chance `e` comes to a gathering of `pid`'s.
static func chance(world, defs, e, pid: String) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	return clampf(float(c.attend_lean) * lean(defs, e) + float(c.attend_village) * maxf(0.0, Bent.effect(world, defs, pid, "worship")),
			0.0, float(c.attend_most))


## Whether `e` would come this week (a hash of who and which week: no draw).
static func would_come(world, defs, e, pid: String) -> bool:
	var p := chance(world, defs, e, pid)
	if p <= 0.0:
		return false
	var c := cfg(defs)
	var week: int = Clock.day(world.time) / int(c.week_days)
	var h: int = absi(int(e.id) * 2654435761 + week * 40503 + 977) % 10007
	return float(h) / 10007.0 < p


## 1.7: how hard the call pulls on `e` by their own god, a goal's score (0: they follow none).
static func pull(defs, e) -> float:
	var c := cfg(defs)
	var Gods = Lazy.l(GODS)
	if c.is_empty() or Gods.of(e) == "":
		return 0.0
	return float(c.get("god_pull", 0.0)) + float(c.get("god_pull_favour", 0.0)) * clampf(Gods.favour(e) / 100.0, 0.0, 1.0)


## ...and whether it is enough by itself, where nobody's day is lived by the hour (far off, or in a skip): above the
## day's work, and nothing pressing.
static func would_leave_work(defs, e) -> bool:
	return pull(defs, e) > float(cfg(defs).get("day_work", 1.0)) and float(e.needs.get("food", 100.0)) > PRESSING and float(e.needs.get("rest", 100.0)) > PRESSING


## Free to answer the call: alive, at home, not busy with something that holds them.
static func _free(world, defs, e) -> bool:
	if e.kind != "person" or not e.alive or e.id == world.pc or e.in_break or not e.combat.is_empty() or e.hostile:
		return false
	for k in ["undead", "trader", "raid", "calling", "commit", "visit", "wandering"]:
		if e.ai.has(k):
			return false
	if Lazy.l("res://sim/systems/disease.gd").bedridden(defs, e):
		return false
	return true


# --- the house of prayer -----------------------------------------------------------------------

## The house of prayer at a place: [structure or null, its worth, the rect to stand by].
static func house(world, defs, pid: String) -> Array:
	var c := cfg(defs)
	var area := Places.area(world, pid)
	var best = null
	var bw := 0.0
	for s in Places.in_area(world, area):
		var w := float(defs.get_def("structures", s.type).get("effects", NONE).get("worship", 0.0))
		if w > bw:
			bw = w
			best = s
	if best != null:
		var fp: Array = defs.get_def("structures", best.type).footprint
		return [best, bw, Rect2i(int(best.pos[0]), int(best.pos[1]), int(fp[0]), int(fp[1]))]
	return [null, float(c.get("open_air", 0.6)), Rect2i(area.get_center(), Vector2i.ONE)]


## 1.7: where `e` would pray at a place: the best shrine there of their own god, else where the rest gather (`all`:
## `house`'s). `seen` keeps what was found for the others of their god.
static func house_for(world, defs, pid: String, e, all: Array, seen := {}) -> Array:
	var g: String = Lazy.l(GODS).of(e)
	if g == "" or (all[0] != null and String(all[0].get("god", "")) == g):
		return all
	if not seen.has(g):
		var best := all
		var bw := 0.0
		for s in Places.in_area(world, Places.area(world, pid)):
			if String(s.get("god", "")) != g:
				continue
			var d: Dictionary = defs.get_def("structures", s.type)
			var w := float(d.get("effects", NONE).get("worship", 0.0))
			if w > bw:
				bw = w
				best = [s, w, Rect2i(int(s.pos[0]), int(s.pos[1]), int(d.footprint[0]), int(d.footprint[1]))]
		seen[g] = best
	return seen[g]


## `folk`, each with where they pray (`house_for`), in handfuls: [[the house, its people]], in the order met. Shrines
## within `reach` of each other are one gathering, at the better.
static func _handfuls(world, defs, pid: String, folk: Array) -> Array:
	var all := house(world, defs, pid)
	var seen := {}
	var out := []
	for e in folk:
		var h := house_for(world, defs, pid, e, all, seen)
		var at = null
		for o in out:
			if o[0][2] == h[2] or o[0][2].grow(int(cfg(defs).reach)).intersects(h[2]):
				at = o
		if at == null:
			at = [h, []]
			out.append(at)
		elif float(h[1]) > float(at[0][1]):
			at[0] = h
		at[1].append(e)
	return out


## A house of prayer `pos` touches or stands within `reach` of, anywhere ({} for none): the
## structure, for a prayer alone.
static func house_near(world, defs, pos: Vector2i, reach := 1):
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if float(d.get("effects", NONE).get("worship", 0.0)) <= 0.0:
			continue
		var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(d.footprint[0]), int(d.footprint[1])).grow(reach)
		if r.has_point(pos):
			return s
	return null


static func _near(r: Rect2i, pos, reach: int) -> bool:
	return pos != null and r.grow(reach).has_point(pos)


# --- live: the call and the gathering ------------------------------------------------------------

## Once a game minute (Sim.step, live only): by day, a place whose day of prayer it is calls its
## people at its minute, and the gathering ends `minutes` later. Outside the window, an hour test.
static func minute(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty() or world.skipping:
		return
	var m: int = (world.time % Clock.DAY) / 60
	var from: int = int(c.from_hour) * 60
	if m < from or m > from + int(c.spread_minutes) + int(c.minutes):
		return
	for p in world.map.places:
		var pid := String(p.id)
		if not world.place_ids.has(pid) or not is_day(world, defs, pid):
			continue
		var at := call_minute(defs, pid)
		if m == at:
			_call(world, defs, pid)
		elif m == at + int(c.minutes):
			_gather(world, defs, pid)


## The call: each of its free people who would come this week, near the player or away (tier 1
## and 2), is marked; the AI takes them there (tier 1) or spends the hour on it (tier 2).
static func _call(world, defs, pid: String) -> void:
	var c := cfg(defs)
	var all := house(world, defs, pid)
	var seen := {}
	var bound := []   # [[a house, how many are called to it, whether the player's god's]]
	var pc = world.entities.get(world.pc)
	var until: int = world.time + int(c.minutes) * 60
	for e in Places.members(world, pid):
		if e.tier > 2 or not _free(world, defs, e):
			continue
		var leans: bool = would_come(world, defs, e, pid)
		if not leans and pull(defs, e) <= 0.0:
			continue
		var h := house_for(world, defs, pid, e, all, seen)
		var r: Rect2i = h[2]
		var at = null
		for b in bound:
			if b[0][2] == r:
				at = b
		if at == null:
			at = [h, 0, pc != null and h[0] != null and String(h[0].get("god", "")) == Lazy.l(GODS).of(pc)]
			bound.append(at)
		at[1] += 1
		e.ai[CALL] = {"p": pid, "x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y, "until": until}
		if not leans:
			e.ai[CALL]["god"] = 1   # 1.7: it pulls as hard as they are devoted (`option`)
		if e.tier == 1 and e.action == null:
			e.ai["next_think"] = mini(int(e.ai.get("next_think", 0)), world.time)   # (they heard it: standing about, they think again now)
	# 1.3 (prayer_call; playtest: "I've never heard any kind of call to prayer - no toasts, no popups,
	# anything"): the call goes out to the player too, when it is their own village's and they're up
	# (the screen toasts it, main.gd "prayer_called"). Nothing else reads it: no draw, no state.
	# 1.7: only when somebody is called, and where: to those of their own god if any are, else where most are.
	if bound.is_empty():
		return
	var to: Array = bound[0]
	for b in bound:
		if (b[2] and not to[2]) or (b[2] == to[2] and b[1] > to[1]):
			to = b
	if pc != null and pc.alive and not world.skipping and Places.home_id(world, pc) == pid and not _asleep(pc):
		world.record("prayer_called", [pc.id], {"place": pid, "until": until, "s": int(to[0][0].id) if to[0][0] != null else -1, "n": to[1]})


## The gathering's end: who is there keeps it together.
static func _gather(world, defs, pid: String) -> void:
	var c := cfg(defs)
	var reach := int(c.reach)
	var present := []
	for e in Places.members(world, pid):
		if e.kind != "person" or not e.alive or e.id == world.pc:
			continue
		var called = e.ai.get(CALL)
		var mine: bool = called is Dictionary and String(called.get("p", "")) == pid
		if mine:
			e.ai.erase(CALL)
		if e.tier == 1:
			if mine and _near(_rect(called), e.pos, reach) and not _asleep(e) and e.combat.is_empty():
				present.append(e)
		elif e.tier == 2:
			if mine and (not called.has("god") or called.has("went")):
				present.append(e)
		elif _free(world, defs, e) and (would_come(world, defs, e, pid) or would_leave_work(defs, e)):   # tier 3: a day at a time; they come as they would
			present.append(e)
	if present.is_empty():
		return   # (nobody of the village came: no gathering, not even for a player standing there; at a shrine they may pray alone)
	var pc = world.pc_entity()
	var by = null   # 1.7: the gathering the player is at (at two: the nearer their own god)
	var lots := _handfuls(world, defs, pid, present)
	if pc != null and pc.alive and pc.tier == 1 and not _asleep(pc) and pc.combat.is_empty():
		for o in lots:
			if _near(o[0][2], pc.pos, reach) and (by == null or (o[0][0] != null and String(o[0][0].get("god", "")) == Lazy.l(GODS).of(pc))):
				by = o
	if by != null:
		by[1].append(pc)
	_keep_all(world, defs, pid, lots)


static func _keep_all(world, defs, pid: String, lots: Array) -> void:
	for o in lots:
		keep(world, defs, pid, o[1], float(o[0][1]), o[0][0] != null)


static func _asleep(e) -> bool:
	return e.action != null and String(e.action.type) == "sleep"


## Those present kept the day together at `pid`: each one's keeping, the regard between them,
## the place's last, the event (and the player's nature).
static func keep(world, defs, pid: String, present: Array, worth: float, at_house: bool) -> void:
	var c := cfg(defs)
	var n := present.size()
	var others := float(n - 1)
	var cs := float(c.company_share)
	var v := worth * (1.0 - cs + cs * others / (others + float(c.company)))
	var day := Clock.day(world.time)
	for e in present:
		_credit(world, defs, e, v, int(c.per_gathering))
	var warm := present.slice(0, int(c.regard_people))
	var rg := float(c.regard)
	if rg > 0.0 and warm.size() > 1:
		for a in warm:
			for b in warm:
				if a != b:
					Social.shift(world, a.id, b.id, rg)
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	if pe != null:
		var was: Dictionary = pe.ai.get(LAST, NONE)
		pe.ai[LAST] = {"d": day, "n": n + (int(was.get("n", 0)) if int(was.get("d", -1)) == day else 0), "h": 1 if at_house else 0}   # (1.7: all the day's gatherings)
	var ids := present.map(func(e): return e.id)
	ids.sort()
	var pc = world.pc_entity()
	var theirs: bool = pc != null and (ids.has(pc.id) or Places.home_id(world, pc) == pid)
	world.record("worshipped", ids, {"place": pid, "n": n, "house": 1 if at_house else 0}, theirs)
	if pc != null and ids.has(pc.id):
		Lazy.l("res://sim/systems/nature.gd").add(world, defs, pc, "worshipped")


## One keeping written: worth `v` (0..), `q` quarters toward the aim. A keeping worth less than
## what they still have of the last (faded) leaves that standing; quarters always count.
static func _credit(world, defs, e, v: float, q: int) -> void:
	var was: Dictionary = e.ai.get(KEY, {})
	var now := kept(world, defs, e)
	var day := Clock.day(world.time)
	var rec := {"d": int(was.get("d", day)), "v": int(was.get("v", 0)), "n": int(was.get("n", 0)) + q, "w": day / int(cfg(defs).week_days)}
	if v >= now:
		rec.d = day
		rec.v = roundi(100.0 * v)
	e.ai[KEY] = rec
	Lazy.l("res://sim/systems/gods.gd").prayed(defs, e)   # 0.81: prayer is favour with your god


## Someone's keeping of the day of prayer now, 0.. (1 a full gathering at a temple): its worth,
## full for fresh_days after, then fading over fade_days.
static func kept(world, defs, e) -> float:
	var k = e.ai.get(KEY)
	if not k is Dictionary:
		return 0.0
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	var age := float(world.time - int(k.get("d", 0)) * Clock.DAY) / float(Clock.DAY) - 1.0   # (days since that day ended)
	var f := clampf(1.0 - (age - float(c.fresh_days)) / float(c.fade_days), 0.0, 1.0)
	return float(k.get("v", 0)) / 100.0 * f


## Belonging from it (Needs.belonging_target): per_worship x their keeping.
static func belonging(world, defs, e, need_c: Dictionary) -> float:
	var per := float(need_c.get("per_worship", 0.0))
	if per <= 0.0 or not e.ai.has(KEY):
		return 0.0
	return per * minf(1.0, kept(world, defs, e))


## Quarters of the day of prayer kept (the aim's progress).
static func quarters(e) -> int:
	var k = e.ai.get(KEY)
	return int(k.get("n", 0)) if k is Dictionary else 0


# --- the AI: answering the call --------------------------------------------------------------------

## The AI's option while called (tiers 1 and 2): {name, score} or {}.
static func option(world, defs, e) -> Dictionary:
	var k = e.ai.get(CALL)
	if not k is Dictionary:
		return NONE
	if world.time >= int(k.get("until", 0)):
		e.ai.erase(CALL)
		return NONE
	return {"name": "worship", "score": pull(defs, e) if k.has("god") else SCORE}


static func _rect(k: Dictionary) -> Rect2i:
	return Rect2i(int(k.x), int(k.y), int(k.get("w", 1)), int(k.get("h", 1)))


## Tier 1: to the house of prayer, then standing there quietly until it ends (no action: a think
## again in a while chooses it again).
static func act(world, defs, e) -> bool:
	var k = e.ai.get(CALL)
	if not k is Dictionary or e.pos == null:
		return false
	var r := _rect(k)
	var reach := int(cfg(defs).get("reach", 6))
	if _near(r, e.pos, maxi(1, reach - 2)):
		return true   # standing there quietly: no action, so they look again in a while (AI.IDLE_THINK) and stay
	var to: Vector2i = Places.free_beside(world, r.grow(1), e.pos)
	if to.x < 0:
		to = Places.free_beside(world, r, e.pos)
	if to.x < 0:
		return false
	return Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "walk_to", "x": to.x, "y": to.y, "who": e.id, "ai": true}) == ""


## Tier 2: the hour goes to it, at the house of prayer.
static func act_away(world, defs, e) -> void:
	var k = e.ai.get(CALL)
	if not k is Dictionary:
		return
	var to: Vector2i = Places.free_beside(world, _rect(k).grow(1), e.pos if e.pos != null else _rect(k).position)
	if to.x >= 0:
		e.pos = to
	k["went"] = 1


# --- the day step ----------------------------------------------------------------------------------

## The day step (Chronicle._settlement_day): on its day, the household's free who would come keep
## it together, at its house of prayer or without one.
static func day_step(world, defs, place: Dictionary, members: Array) -> void:
	var c := cfg(defs)
	var pid := String(place.id)
	if c.is_empty() or members.is_empty() or not is_day(world, defs, pid):
		return
	var present := []
	for e in members:
		if _free(world, defs, e) and (would_come(world, defs, e, pid) or would_leave_work(defs, e)):
			present.append(e)
	if present.is_empty():
		return
	_keep_all(world, defs, pid, _handfuls(world, defs, pid, present))


# --- the player: a prayer alone ------------------------------------------------------------------

## 0.87 (the chapel taken out): a shrine of `e`'s own god beside `pos` (null for none).
static func own_shrine_near(world, defs, e, pos):
	var Gods = Lazy.l("res://sim/systems/gods.gd")
	var g: String = Gods.of(e)
	if g == "" or pos == null:
		return null
	for s in world.structures:
		if String(s.get("god", "")) != g:
			continue
		var d: Dictionary = defs.get_def("structures", s.type)
		if int(d.get("god_shrine", 0)) > 0 and Rect2i(int(s.pos[0]), int(s.pos[1]), int(d.footprint[0]), int(d.footprint[1])).grow(1).has_point(pos):
			return s
	return null


## Why `e` can't pray here now ("" if they can): beside a shrine of their own god (0.87: the
## chapel taken out), awake, once a day.
static func pray_refusal(world, defs, e) -> String:
	var c := cfg(defs)
	if c.is_empty():
		return "There's nowhere to pray here."
	var Gods = Lazy.l("res://sim/systems/gods.gd")
	var g: String = Gods.of(e)
	if g == "":
		return "You follow no god. Choose one on your Character sheet, then pray at their shrine."
	if own_shrine_near(world, defs, e, e.pos) == null:
		var other = Gods.shrine_near(world, defs, e.pos) if e.pos != null else null
		if other != null:
			return "This shrine is %s's; you pray at a shrine of %s." % [Gods.name_of(defs, String(other.god)), Gods.name_of(defs, g)]
		return "You'd need to be at a shrine of %s to pray." % Gods.name_of(defs, g)
	if not e.combat.is_empty():
		return "Not in the middle of a fight."
	if int(e.ai.get(PRAYED, -1)) == Clock.day(world.time):
		return "You've prayed here today."
	return ""


## The `pray` command: an hour sitting quietly in prayer (a relax action); kept as a prayer alone.
static func pray(world, defs, e, begin := false) -> String:
	var why := pray_refusal(world, defs, e)
	if why != "":
		return why
	var c := cfg(defs)
	e.ai[PRAYED] = Clock.day(world.time)
	_credit(world, defs, e, float(c.alone), int(c.per_prayer))
	var s = own_shrine_near(world, defs, e, e.pos)
	var pid := String(world.map.place_at(Vector2i(int(s.pos[0]), int(s.pos[1]))).get("id", "")) if s != null else ""
	world.record("prayed", [e.id], {"place": pid, "g": String(s.get("god", "")) if s != null else ""}, e.id == world.pc)
	if e.id == world.pc:
		Lazy.l("res://sim/systems/nature.gd").add(world, defs, e, "prayed")
	e.action = {"type": "relax", "since": world.time, "until": world.time + int(float(c.pray_hours) * Clock.HOUR), "worship": 1}
	if not begin:
		Lazy.l("res://sim/core/commands.gd").rest_some(world, defs, e, int(e.action.until))
	return ""


# --- the chapel taken down (0.87) -------------------------------------------------------------------

const RETIRED := ["chapel"]

## 0.87 (the designer: "Remove the chapel. Delete the building from my save."): on load
## (Codec.from_dict, before anything is read) an older world loses every chapel, every plan for
## one (and any mend, rebuild or raising laid on one), the ruin of a burned one's memory of being
## one (it can't be raised again), and anyone's work on such a plan. What had been brought to
## those plans leaves the ledger (returned, as retire079's, for Codec to discard). The day of
## prayer then gathers at the village's best god shrine, else on the green. Nothing a tick: a pass
## over the saved structures and plans once a load, nothing left to do once done.
static func retire_chapels(d: Dictionary) -> Dictionary:
	var gone := {}
	var ids := {}
	if d.get("structures") is Array:
		for i in range(d.structures.size() - 1, -1, -1):
			var s = d.structures[i]
			if not s is Dictionary:
				continue
			if String(s.get("type", "")) in RETIRED:
				ids[int(s.get("id", -1))] = true
				d.structures.remove_at(i)
			elif String(s.get("was", "")) in RETIRED:
				s.erase("was")   # (a burned chapel's ruin: rubble, never raised again)
				s.erase("burned")
	var plans := {}
	if d.get("plans") is Array:
		for i in range(d.plans.size() - 1, -1, -1):
			var pl = d.plans[i]
			if not pl is Dictionary:
				continue
			if String(pl.get("type", "")) in RETIRED or ids.has(int(pl.get("on", -2))):
				plans[int(pl.get("id", -1))] = true
				var dl = pl.get("delivered", {})
				if dl is Dictionary:
					for item in dl:
						gone[String(item)] = int(gone.get(String(item), 0)) + int(dl[item])
				d.plans.remove_at(i)
	if not plans.is_empty() and d.get("entities") is Array:
		for e in d.entities:
			var a = e.get("action") if e is Dictionary else null
			if a is Dictionary and String(a.get("type", "")) == "build" and plans.has(int(a.get("plan", -1))):
				e["action"] = null
			var ai = e.get("ai") if e is Dictionary else null
			if ai is Dictionary and ai.get("claim") is Dictionary and String(ai.claim.get("k", "")).begins_with("plan:") \
					and plans.has(String(ai.claim.k).substr(5).to_int()):
				ai.erase("claim")
	return gone


# --- words ---------------------------------------------------------------------------------------

## 1.3 (prayer_call): where `pid` gathers to pray, "at the Anvil's shrine" or "on the green". 1.7: `s`, the structure they were called to (-1: the green).
static func where_words(world, defs, pid: String, s := -2) -> String:
	var h := house(world, defs, pid)
	if s != -2:
		h = [null]
		for o in world.structures:
			if s >= 0 and int(o.id) == s:
				h = [o]
	if h[0] == null:
		return "on the green"
	return "at " + String(Lazy.l("res://sim/systems/gods.gd").shrine_words(defs, h[0])) if h[0].has("god") else "at the %s" % String(defs.get_def("structures", h[0].type).label).to_lower()


## The village's day of prayer, for the chore board: "" when nobody there leans to it, or follows a god.
static func place_words(world, defs, pid: String) -> String:
	var c := cfg(defs)
	if c.is_empty():
		return ""
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	var last = pe.ai.get(LAST) if pe != null else null
	var h := house(world, defs, pid)
	var where := "on the green (they have no shrine)"
	if h[0] != null:
		where = "at " + String(Lazy.l("res://sim/systems/gods.gd").shrine_words(defs, h[0])) if h[0].has("god") else "at the %s" % String(defs.get_def("structures", h[0].type).label).to_lower()
	var dt := days_to(world, defs, pid)
	var when := "today" if dt == 0 else ("tomorrow" if dt == 1 else "in %d days" % dt)
	if last is Dictionary:
		var ago: int = Clock.day(world.time) - int(last.d)
		return "They keep a day of prayer %s, every %d days; the next %s. %d came last time (%s)." % [where, int(c.week_days), when, int(last.n),
				"today" if ago == 0 else ("yesterday" if ago == 1 else "%d days ago" % ago)]
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	if Bent.effect(world, defs, pid, "worship") <= 0.0 and not Places.members(world, pid).any(func(e): return Lazy.l(GODS).of(e) != ""):
		return ""
	return "They keep a day of prayer %s, every %d days; the next %s." % [where, int(c.week_days), when]


## Your own keeping, for the Mood and Character sheets ("" for none).
static func own_words(world, defs, e) -> String:
	var k := kept(world, defs, e)
	if k <= 0.0:
		return ""
	var pts := belonging(world, defs, e, _belonging_cfg(defs))
	return "You kept the day of prayer lately: +%d belonging." % roundi(pts)


static func _belonging_cfg(defs) -> Dictionary:
	for id in defs.ids("needs"):
		var ch: Dictionary = defs.get_def("needs", id).change
		if String(ch.driver) == "from_bonds":
			return ch
	return NONE
