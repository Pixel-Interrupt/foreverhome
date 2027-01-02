extends RefCounted
## The world's heartbeat. Time moves in fixed ticks of TICK game seconds, so the same
## commands always produce the same world however the time was chopped up: holding the
## button for a second, or a headless run asking for an hour, step identically.
##
## Each tick: the day's weather; once a game minute, fires burn and food spoils; then each
## living person in id order: once a game minute their needs (which can kill, make someone
## collapse asleep, or wake them), and every tick what they're doing (walking, working,
## building).

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Entity := preload("res://sim/state/entity.gd")   # 0.72.1: tier_rev (a step between minutes walks the bubble)
const Movement := preload("res://sim/systems/movement.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Clock := preload("res://sim/core/clock.gd")
const Work := preload("res://sim/systems/work.gd")
const Building := preload("res://sim/systems/building.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Breaks := preload("res://sim/systems/breaks.gd")
const Body := preload("res://sim/systems/body.gd")
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const AI := preload("res://sim/systems/ai.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Hardening := preload("res://sim/systems/hardening.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Dark := preload("res://sim/systems/dark.gd")         # slice 6: suspicion from patterns of being drained, once a day
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")   # slice 5: kept animals away with their place, and their day change
const Groups := preload("res://sim/systems/groups.gd")   # slice 6: bands' leaders decide at night; membership at midnight
const Far := preload("res://sim/systems/far.gd")         # slice 7: the wider world's day; a trader's arrival and far rumour by the hour
const Kindness := preload("res://sim/systems/kindness.gd")   # 0.17: a friend calls

## Game seconds per tick. At the design's clock rate (5 game minutes per real second)
## that is 60 ticks a real second: one per frame.
const TICK := 5
const NO_THREATS := []

## Kept for callers: sleep now lives in systems/sleep.gd.
static func start_sleep(world, e, forced: bool) -> void:
	Sleep.start(world, e, forced)


## Runs the world forward `seconds` (a multiple of TICK). When no one in the bubble is
## doing something that moves every tick (walking, working, building, talking, teaching),
## the ticks before the next game minute would change nothing, so they're skipped: the
## result is identical, and idle time and sleep run many times faster.
static func run(world, defs, seconds: int) -> void:
	var end: int = world.time + seconds
	while world.time < end:
		skip_idle(world, end)
		step(world, defs)


## The ticks before the next game minute (or `end`) skipped when nobody in the bubble would
## use them (the next step is then the one at the minute). 0.46: also the player's sleep.
static func skip_idle(world, end: int) -> void:
	if not _anyone_ticking(world):
		var to_minute: int = Needs.EVERY - world.time % Needs.EVERY
		var skip: int = mini(to_minute, end - world.time) - TICK
		if skip > 0:
			world.time += skip


const TICKING := ["walk", "work", "build", "chat", "teach", "unmake", "lay_path", "pitch", "tutor"]   # (0.46: taking a thing apart; 0.53: laying a path; 0.62: a tent; 0.82: the player teaching)
const _ACT_LAP := {"walk": "act walk", "work": "act work", "build": "act build", "chat": "act chat", "teach": "act teach",
		"experiment": "act experiment", "study": "act study", "write": "act write", "unmake": "act unmake", "sleep": "act sleep", "relax": "act relax", "lay_path": "act lay_path", "channel": "act channel"}   # (0.47: the profiler's names, made once)


## Anyone walking, working, building, talking or teaching, and anyone in a fight (rounds
## are shorter than a minute; animals only move by the tick while fighting). 0.50.3: an
## animal's steps of a minute's going (Animals.going) don't keep the ticks: skipped, they are
## all taken at the next minute's start (Animals.catch_up), where a ticked run has them too, so
## a skip changes nothing. Only one going within STEPS_SEEN of the player keeps the ticks
## (the screen may run two ticks a frame), so each step it could see is taken on its tick.
const STEPS_SEEN := 20

static func _anyone_ticking(world) -> bool:
	var pc = world.pc_entity()
	var at = pc.pos if pc != null and pc.alive else null
	for e in world.bubble():   # 0.72.1 (speed: asked every frame's step; the bubble's entities are the tier-1 ones)
		if not e.alive or e.tier != 1:
			continue
		if not e.combat.is_empty():
			return true
		if e.kind == "person":
			if e.action != null and e.action.type in TICKING:
				return true
		if at != null and e.pos != null and Animals.going(e) and absi(e.pos.x - at.x) <= STEPS_SEEN and absi(e.pos.y - at.y) <= STEPS_SEEN:
			return true
	return false


## 0.31 (the design review: births, old age and offspring coming home ran only in a skip,
## and villagers never befriended or taught each other). Once a day in live play, as the
## day step does it.
static func _life_day(world, defs) -> void:
	var lt := Time.get_ticks_usec() if profiling else 0
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	var Chronicle = Lazy.l("res://sim/systems/chronicle.gd")
	Fellowship.day(world, defs)
	if profiling: lt = _lap("day life Fellowship.day", lt)
	Fellowship.births(world, defs)
	Lazy.l("res://sim/systems/children.gd").day(world, defs)   # 0.84: the children at home
	if profiling: lt = _lap("day life Fellowship.births", lt)
	_old_age(world, defs)
	Chronicle._arrivals(world, defs)
	Chronicle.settlers(world, defs)   # 0.50.1: an empty village draws settlers (as in the day step)
	if profiling: lt = _lap("day life Chronicle._arrivals", lt)
	_beds_day(world, defs)
	if profiling: lt = _lap("day life beds, tidy", lt)
	Lazy.l("res://sim/systems/body.gd").day(world, defs)   # attributes grow with use, wither, age
	if profiling: lt = _lap("day life body.day", lt)
	Lazy.l("res://sim/systems/companion.gd").day(world, defs)   # a companion not fed today thinks less of you
	if profiling: lt = _lap("day life companion.day", lt)
	Lazy.l("res://sim/systems/cartography.gd").day(world, defs)   # 1.3: each village with a watchtower marks its cartographer (Maps.day lets them roam) and shares its posted maps
	Lazy.l("res://sim/systems/purpose.gd").day(world, defs)   # life goals taken up and reached
	if profiling: lt = _lap("day life purpose.day", lt)
	Lazy.l("res://sim/systems/gods.gd").day(world, defs)   # 0.81: faith, offerings, answered prayers
	Lazy.l("res://sim/systems/parity.gd").day(world, defs)   # 0.94: villagers experiment and poison by the player's rules
	Lazy.l("res://sim/systems/chest.gd").day(world, defs)   # 0.99: personal chests made, filled, passed on, and robbed
	Lazy.l("res://sim/systems/hollow.gd").day(world, defs)   # 0.86: the hollow mark, and coming round to it
	if profiling: lt = _lap("day life gods.day", lt)
	Lazy.l("res://sim/systems/undead.gd").day(world, defs)   # thralls draw on their masters; the masterless turn
	if profiling: lt = _lap("day life undead.day", lt)
	Lazy.l("res://sim/systems/news.gd").day(world, defs)   # 0.38: each place knows its own prices and store
	if profiling: lt = _lap("day life news.day", lt)
	Lazy.l("res://sim/systems/stances.gd").day(world, defs)   # 0.41: villagers fight as suits them (or as they agreed)
	Lazy.l("res://sim/systems/casting.gd").day(world, defs)   # 0.58: casters read a staff-maker's writing, imbue their staff or idol
	Lazy.l("res://sim/systems/calligraphy.gd").day(world, defs)   # 0.68: a household reads a plan of something none of them knows
	Lazy.l("res://sim/systems/dyes.gd").day(world, defs)   # 1.3: a household hangs a wall hanging from its stores on a bare wall
	if profiling: lt = _lap("day life stances.day", lt)
	Lazy.l("res://sim/systems/magic.gd").day(world, defs)   # 0.42: a quickening of a home field by casters away from the player
	if profiling: lt = _lap("day life magic.day", lt)
	Lazy.l("res://sim/systems/graves.gd").day(world, defs)   # 0.45: households see to their dead
	if profiling: lt = _lap("day life graves.day", lt)
	Lazy.l("res://sim/systems/wear.gd").day(world, defs)   # 0.47: buildings wear, fall, and households lay their mending
	if profiling: lt = _lap("day life wear.day", lt)
	Lazy.l("res://sim/systems/grudges.gd").day(world, defs)   # 0.50: grudges cool, or are acted on
	Lazy.l("res://sim/systems/forays.gd").day(world, defs)   # 0.84 (folk): strong villages send war parties
	if profiling: lt = _lap("day life grudges.day", lt)


static func _old_age(world, defs) -> void:
	var Chronicle = Lazy.l("res://sim/systems/chronicle.gd")
	for e in world.living_people().duplicate():   # 0.46: the living, in id order (World.living_people)
		if e.kind == "person" and e.alive and not e.ai.has("trader") and Chronicle._dies_of_old_age(world, defs, e):
			Combat.leave_combat(world, e)


static func _beds_day(world, defs) -> void:
	var Night = Lazy.l("res://sim/systems/night.gd")
	for place in world.map.places:   # 0.37: the bedless take a free bed at home
		if not Night.mine_place(String(place.id)):
			continue   # 0.55: (the night's parts: a place's in its own)
		var mem: Array = Lazy.l("res://sim/systems/places.gd").members(world, String(place.id)).duplicate()   # 0.55: the roster's (the same people, in id order), not a scan of everyone a place
		Lazy.l("res://sim/systems/places.gd").settle_beds(world, defs, mem, place.area)
		if mem.any(func(p): return p.id != world.pc):   # 0.40: a household puts its grain in the granary, its milk in the cellar
			Lazy.l("res://sim/systems/buildings.gd").tidy(world, defs, place.area)
			if mem.all(func(p): return p.tier == 3 or p.id == world.pc):   # 0.72: far off (tier 3 has no hours): the day's piles carried in (systems/piles.gd)
				Lazy.l("res://sim/systems/piles.gd").sweep(world, defs, String(place.id), mem)
			Lazy.l("res://sim/systems/farming.gd").keep_seed(world, defs, place.area, mem)   # 0.46: seed beyond a reserve is grain, or let go


## 0.55: the live day's turn as it was before the night spread it (Sim.step_begin at 00:00
## until 0.54), all at once, in the old order: for the tools. Live play spreads it (night.gd).
static func _day_turn(world, defs) -> void:
	Work.purge_regrown(world)
	Work.Land.day(world, defs)
	Social.drift(world, defs)
	Dark.day(world, defs)
	Requests.check_overdue(world, defs)
	Kindness.day(world, defs)
	Lazy.l("res://sim/systems/theft.gd").day(world, defs)
	Injuries.day(world, defs)
	if Clock.day(world.time) % 10 == 0:
		world.purge_events()
	Disease.day(world, defs)
	Lazy.l("res://sim/systems/vermin.gd").day(world, defs)
	Hardening.day(world, defs)
	Farming.day(world, defs)
	Lazy.l("res://sim/systems/saplings.gd").day(world, defs)
	Lazy.l("res://sim/systems/wilding.gd").day(world, defs)   # 0.95: the woods creep, the abandoned goes back
	Lazy.l("res://sim/systems/snares.gd").day(world, defs)   # 0.96: the snares' catch, the villagers' lines
	Lazy.l("res://sim/systems/piles.gd").weather(world, defs)   # 0.96: what lies in a pile weathers (not iron or stone)
	Lazy.l("res://sim/systems/sward.gd").day(world, defs)   # 0.68: fescue sown in pens comes up and spreads in its pen
	Lazy.l("res://sim/systems/wildlife.gd").day(world, defs)   # 0.57: the rabbits and deer at the crops and young plantings
	Lazy.l("res://sim/systems/hemp.gd").day(world, defs)   # 0.68: hemp in the water rets, or rots
	Lazy.l("res://sim/systems/strain.gd").day(world, defs)
	Lazy.l("res://sim/systems/hollow.gd").land_day(world, defs)   # 0.86: the land's taint fades; game drifts off it
	Lazy.l("res://sim/systems/supply.gd").day(world, defs)   # 0.86: plans waiting on what can't be had marked, given up after days
	Lazy.l("res://sim/systems/enchant.gd").day(world, defs)   # 0.64: enchantments whose time is up fade
	Livestock.day_change(world, defs)
	Far.day(world, defs, false)
	_life_day(world, defs)
	Lazy.l("res://sim/systems/settling.gd").day(world, defs)   # 0.56 (Night's minute 12)
	Lazy.l("res://sim/systems/culture.gd").day(world, defs)   # 0.78 (Night's minute 13)
	Lazy.l("res://sim/systems/nature.gd").day(world, defs)
	Work.Share.day(world, defs)


## A profiler for the slow-frame log and the tools (off unless `profiling`): PROF[name] +=
## microseconds. The screen reads and clears it for frames that ran long.
static var profiling := false
static var PROF := {}
static func _lap(name: String, t0: int) -> int:
	var now := Time.get_ticks_usec()
	if profiling:
		PROF[name] = int(PROF.get(name, 0)) + now - t0
	return now


## 0.47 (speed): one person's think or hour, lapped under `kind` ("ai", "tier2"), and named
## (who, what) only when it took NAMED_USEC or more. The screen keeps the profiler on all the
## time for its slow-frame log, and a name made for every turn was a good part of the
## simulation's own time.
## 0.79 (costs079: what each feature costs): the lap always goes to "kind what" in PROF (the goal,
## the think's stage, the away hour's activity: what tools/feature_map079.json and the phone's
## per-second line read), and a turn that took NAMED_USEC or more is named in NAMED as well (the
## slow-frame log's "who"). The names no longer split PROF's sums.
const NAMED_USEC := 2000
static var NAMED := {}

static func _lap_turn(kind: String, t0: int, e, what: String, extra := "") -> int:
	var now := Time.get_ticks_usec()
	var key: String = kind if what == "" else kind + " " + what
	PROF[key] = int(PROF.get(key, 0)) + now - t0
	if now - t0 >= NAMED_USEC:
		var name := "%s %s %s%s" % [kind, e.name, what, extra]
		NAMED[name] = int(NAMED.get(name, 0)) + now - t0
	return now


## 0.79 (costs079): a think's part named by what it weighs (AI._choose_part's stages; 100+ the
## household's wants, Priorities), for the profiler's laps: "think farm", "tier2 think wants".
const THINK_STAGES := ["needs", "wants", "crafts", "tools", "care", "preserve", "put away", "farm", "animals",
		"build", "calls", "aim", "plantings ahead", "site ahead", "land", "plantings", "best"]
static var _think_laps := {}

static func think_lap(k: int) -> String:
	var s = _think_laps.get(k)
	if s == null:
		s = "household wants" if k >= 100 and k < 400 else (THINK_STAGES[k - 400] if k >= 400 and k - 400 < THINK_STAGES.size() else "part %d" % k)
		_think_laps[k] = s
	return s


## 0.79 (costs079): the animals' laps by what they are: wild (spawned game and hunters), feral
## herds, kept (livestock, pets).
static func _animal_lap(e) -> String:
	if int(e.owner) >= 0:
		return "animals kept"
	return "animals feral" if e.ai.has("herd") else "animals wild"


static func step(world, defs) -> void:
	step_some(world, defs, step_begin(world, defs))


## 0.46 (playtest: "Bit laggy with this many people in the homestead"): a step, begun. On the
## minute's stroke the bubble's people all think at once (with 17 there that frame took ~150
## ms on the dev PC, the other eleven ~2), so the screen can run a step's turns a slice a frame:
## `step_begin` moves the clock and does the world-wide work (the day's turn, fires, the tiers,
## the hour), then `step_some` takes each entity's turn in id order and can stop between two
## and go on next frame. The same world as `step`, which is the two run straight through.
class Step extends RefCounted:
	var ids: Array = []      # entity_ids() as the step began (as the loop always read it); 0.72.1: between minutes, the bubble's
	var i := 0               # the next to take their turn
	var full := true         # 0.72.1: `ids` is every entity (false: the bubble's only, World.bubble_ids)
	var rev := 0             # 0.72.1: Entity.tier_rev as the bubble's list was taken
	var all: Array = []      # 0.72.1: entity_ids() as the step began (the bubble's steps: for _widen)
	var minute := false
	var hour := false
	var threats: Array = []
	var pt := 0              # the profiler's lap
	var phase := 0           # 0.72.1: the minute's world-wide part to take next (Sim._phase), 0 once they are done
	var mid = null           # 0.72.1: a long turn begun and not yet done (Tiers.Hour, Tier3.Turn: `_go_on`)
	var sub := 0             # 0.72.1: how far a part taken in pieces has got (_phase: the animals', the herds')
	var left: Array = []     # 0.72.1: the herds still to take (_phase 7: Feral.hour_herds)


## True when the step's turns are all taken (`budget_usec` -1: all of them now).
## 0.72.1: `frame_usec`, the frame's whole slice (the screen's): a turn that is long (someone
## away, their hour; a far village's day) is taken a part at a time (`_go_on`), and a part (or the
## start of a far village's day: est_t3) is left for the next frame when this one has used
## DEFER_AFTER_USEC of it already and the part, as such parts have lately taken (est_part), would
## take it past the slice. Only where frames break changes: the turns are the same, in the same
## order, and nothing changes the world between a step's frames.
const DEFER_AFTER_USEC := 1000
static var est_t3 := 0

static func _defer(budget_usec: int, frame_usec: int, t0: int, est: int) -> bool:
	if budget_usec < 0 or frame_usec <= 0 or est <= 0:
		return false
	var used: int = frame_usec - budget_usec + (Time.get_ticks_usec() - t0)
	return used >= DEFER_AFTER_USEC and used + est > frame_usec


static func step_some(world, defs, st: Step, budget_usec := -1, frame_usec := -1) -> bool:
	var t0 := Time.get_ticks_usec()
	if profiling:
		st.pt = t0   # 0.72.1: a step taken up again in a later frame: its first lap was charged the frames between (the phone's log had "needs 85 ms")
	while st.phase > 0:   # 0.72.1: the minute's world-wide parts first (_phase)
		var p: int = st.phase * 4 + mini(st.sub, 3)   # (a part in pieces: each piece its own estimate)
		if est_phase.size() < (LAST_PHASE + 1) * 4:
			est_phase.resize((LAST_PHASE + 1) * 4)
			est_phase.fill(0)
		if _defer(budget_usec, frame_usec, t0, int(est_phase[p])):
			return false
		var tp := Time.get_ticks_usec()
		_phase(world, defs, st)
		var t1 := Time.get_ticks_usec()
		est_phase[p] = (int(est_phase[p]) + t1 - tp) / 2
		if budget_usec >= 0 and t1 - t0 >= budget_usec:
			return false
	while true:
		if st.mid != null:   # 0.72.1: a long turn taken a part at a time, nothing else done in between
			if not _go_on(world, defs, st, budget_usec, frame_usec, t0):
				return false
			if budget_usec >= 0 and st.i < st.ids.size() and Time.get_ticks_usec() - t0 >= budget_usec:
				return false
			continue
		if st.i >= st.ids.size():
			break
		if not st.full and Entity.tier_rev != st.rev:
			_widen(world, st)   # 0.72.1: someone's tier changed mid-step: the rest of everyone, as the loop had them
			continue
		var id = st.ids[st.i]
		st.i += 1
		# 0.47 (speed: 147 entities in the player's world, most with nothing to do most ticks): those
		# whose turn would do nothing, seen as `_turn` would see them now, are passed over here.
		var e = world.entities.get(id)
		if e == null:
			continue
		if e.kind == "person":
			if e.alive:
				if e.tier == 3:
					if not (st.minute and Lazy.l("res://sim/systems/tier3.gd").has_turn(world, e)):
						continue   # 0.49: far, a day at a time (systems/tier3.gd): a turn only at their minute of the day, or coming out of it
					if _defer(budget_usec, frame_usec, t0, est_t3):
						st.i -= 1
						return false
					if profiling: st.pt = _lap("step loop minute", st.pt)
					var tt := Time.get_ticks_usec()
					st.mid = Lazy.l("res://sim/systems/tier3.gd").turn_begin(world, defs, e)   # 0.72.1: their day, in parts (or out of tier 3 at once)
					var t_end := Time.get_ticks_usec()
					est_t3 = (est_t3 + t_end - tt) / 2
					if st.mid == null and profiling: st.pt = _lap("tier3", st.pt)
					if budget_usec >= 0 and st.i < st.ids.size() and t_end - t0 >= budget_usec:
						return false
					continue
				if e.tier == 2 and not (st.minute and (world.time - (id * 7 % 60) * 60) % Tiers.STEP == 0):
					continue   # away, and not their minute of the hour
			elif e.combat.is_empty():
				continue   # the dead, out of any fight
		elif e.kind == "animal":
			if not e.alive:
				if not e.ai.has(Animals.BURY):
					continue   # dead (0.91.1: but a kill its hunter buries has its turn: Animals.bury_kill)
			elif e.tier == 3 or (e.tier == 2 and (not st.hour or int(e.owner) < 0)):   # (0.49: tier 3, its place's day)
				continue   # dead, or kept away with their place between its hours (0.48: a feral one away has no turn: its day is Feral.day)
			elif e.tier == 1 and not st.minute and e.combat.is_empty() and not Animals.going(e):
				continue   # 0.48: in the bubble between minutes, out of a fight: its turn would do nothing (more game about, more turns passed over)
		else:
			continue   # places, groups: no turn
		var away: bool = e.kind == "person" and e.alive and e.tier == 2   # (their minute of the hour: a long turn)
		if away:   # 0.72.1: the hour's step in parts (Tiers.Hour), from the next frame's start if this one hasn't room for its first
			if _defer(budget_usec, frame_usec, t0, int(est_part.get(0, 0))):
				st.i -= 1
				return false
			if profiling: st.pt = _lap("step loop minute", st.pt)
			st.mid = Tiers.hour_of(e)
			continue
		if st.minute and e.kind == "person" and e.alive:   # 0.74: a bubble minute in parts (Minute: its think a part at a time)
			if _defer(budget_usec, frame_usec, t0, int(est_part.get(500, 0))):
				st.i -= 1
				return false
			if profiling: st.pt = _lap("step loop minute", st.pt)
			st.mid = minute_of(e)
			continue
		if profiling: st.pt = _lap("step loop minute" if st.minute else "step loop", st.pt)   # 0.72.1: the passing over, not the next turn's (0.79: a minute's walks all who have turns; a tick's, the bubble)
		_turn(world, defs, st, id)
		var t1 := Time.get_ticks_usec()
		if budget_usec >= 0 and st.i < st.ids.size() and t1 - t0 >= budget_usec:
			return false
	return true


## 0.72.1 (speed): what each part of a long turn has lately taken (an hour's step, a member's day,
## a household's wants: Tiers.hour_part, Tier3.turn_part), for `_defer`.
static var est_part := {}


## The long turn begun (`st.mid`) taken on, a part at a time, while the frame has room for the
## next (`_defer`, as the minute's parts); true once it is done.
static func _go_on(world, defs, st: Step, budget_usec: int, frame_usec: int, t0: int) -> bool:
	var m = st.mid
	var bubble: bool = m is Minute   # 0.74: a bubble minute (its laps are its parts')
	var t3: bool = not (m is Tiers.Hour) and not bubble
	while true:
		var k: int = minute_part(m) if bubble else (Lazy.l("res://sim/systems/tier3.gd").turn_part(m) if t3 else Tiers.hour_part(m))
		if _defer(budget_usec, frame_usec, t0, int(est_part.get(k, 0))):
			return false
		var tp := Time.get_ticks_usec()
		var done: bool = minute_step(world, defs, st, m) if bubble else (Lazy.l("res://sim/systems/tier3.gd").turn_step(world, defs, m) if t3 else Tiers.hour_step(world, defs, m))
		var t1 := Time.get_ticks_usec()
		est_part[k] = (int(est_part.get(k, 0)) + t1 - tp) / 2
		if profiling and not done and not bubble:
			st.pt = _lap_turn("tier3 part" if t3 else "tier2", st.pt, m.e, "" if t3 else ("needs" if k == 0 else "think " + think_lap(k)))   # 0.74: a long turn's parts named when long (the slow frame's log said nothing); 0.79: an away hour's by what it weighs
		if done:
			st.mid = null
			if profiling and not bubble:
				if t3:
					st.pt = _lap("tier3", st.pt)
				else:
					PROF["t2 choose"] = int(PROF.get("t2 choose", 0)) + Tiers.choose_usec
					st.pt = _lap_turn("tier2", st.pt, m.e, String(m.e.t2.get("activity", "?")))
			return true
		if budget_usec >= 0 and t1 - t0 >= budget_usec:
			return false
	return true


## 0.72.1 (speed): between minutes only the bubble can have a turn (a tier-2 or tier-3 person's,
## a kept animal's away and a far village's turns all fall on a minute; the dead and the animals
## between minutes only in the bubble or a fight), so a step between minutes walks the bubble's
## list (World.bubble_ids), not all ~340 entities. Should anyone's tier change while it runs, the
## rest of the step goes on over every entity after the last one taken, exactly as it would have.
static func _widen(world, st: Step) -> void:
	var last: int = int(st.ids[st.i - 1]) if st.i > 0 else -1
	var rest := []
	for id in st.all:
		if int(id) > last:
			rest.append(id)
	st.ids = rest
	st.i = 0
	st.full = true


static func step_begin(world, defs) -> Step:
	world.time += TICK
	var pt := Time.get_ticks_usec() if profiling else 0
	var day_before: int = world.weather.get("day", -1)
	Weather.update(world, defs)
	if profiling: pt = _lap("weather", pt)   # (0.72.1: each part its own lap, so the phone's log says what it was)
	var Night = Lazy.l("res://sim/systems/night.gd")
	if world.weather.day != day_before and not Night.SPREAD:
		_day_turn(world, defs)   # (the turn as it was until 0.54, all at once: a benchmark's baseline)
	elif world.weather.day != day_before:   # (0.46: lapped part by part when profiling)
		# 0.55 (speed for a bigger world): only what turns with the day turns at 00:00; the rest of
		# the day's turn is spread over the small hours, each place's part at its own minute
		# (systems/night.gd). `_day_turn` is the whole of it at once (the tools).
		Work.purge_regrown(world)
		if profiling: pt = _lap("day Work.purge_regrown", pt)
		Requests.check_overdue(world, defs)
		if profiling: pt = _lap("day Requests.check_overdue", pt)
		Kindness.day(world, defs)  # 0.17: maybe a friend from elsewhere calls today
		if profiling: pt = _lap("day Kindness.day", pt)
		if Clock.day(world.time) % 10 == 0:
			world.purge_events()  # slice 6: the log keeps a season and a half of the small stuff
		if profiling: pt = _lap("day purge", pt)
		Lazy.l("res://sim/systems/nature.gd").day(world, defs)   # 0.54.2: the player's steady run, skill milestones, the tally's fading (systems/nature.gd)
		if profiling: pt = _lap("day nature", pt)
		Lazy.l("res://sim/systems/night.gd").begin(world)
		# 0.39: the storyteller's day (live only). 0.50: each place's at its own hour (Story.hour), not all at the day's turn
	var minute: bool = world.time % Needs.EVERY == 0
	var hour: bool = world.time % Tiers.STEP == 0
	var st := Step.new()
	st.minute = minute
	st.hour = hour
	st.pt = pt
	if minute:
		st.phase = 1   # 0.72.1: the minute's world-wide parts are the step's first, taken a part at a time (step_some)
	else:
		st.threats = NO_THREATS
		if profiling: st.pt = _lap("threats", st.pt)
		st.ids = world.bubble_ids()   # 0.72.1 (see _widen)
		st.all = world.entity_ids()
		st.full = false
		st.rev = Entity.tier_rev
	return st


## 0.72.1 (speed; the phone: an hour's turn was one frame of ~50 ms on a loaded dev PC, the hour's
## parts of the world one after another in step_begin): a minute's world-wide parts, as
## step_begin ran them, in the same order, one part a call (step_some takes them before the
## turns, and may end a frame between two). The last makes the minute's threats and the list of
## who takes a turn; `st.phase` is then 0. Nothing else touches the world between the parts.
const LAST_PHASE := 20
## 0.84 (dream): the hour's phases not run in the tutorial dream: wild beasts spawned (6), raids (8),
## groups and bands (10), trips (11), the far places' traders (12), petitions and the storyteller's
## bands (15), pacts (16), the restless dead and asks (17).
const DREAM_STILL := [6, 8, 10, 11, 12, 15, 16, 17]
static var est_phase: Array = []   # what each part has lately taken (usec), for step_some's `frame_usec`

static func _phase(world, defs, st: Step) -> void:
	var Night = Lazy.l("res://sim/systems/night.gd")
	var p: int = st.phase
	st.phase = p + 1
	if p in DREAM_STILL and not world.dreaming.is_empty():
		return   # 0.84 (dream): the hour's trouble isn't run in the tutorial dream (sim/systems/dreaming.gd)
	match p:
		1:
			Animals.catch_up(world)   # 0.50.3: steps of the last minute's going that skipped ticks passed over
			if profiling: st.pt = _lap("catch_up", st.pt)
			# 0.29: two of the day's jobs had their own minute just after midnight, so the day's turn
			# wasn't one long frame on the phone; 0.55: all of it has (systems/night.gd: alms 00:10,
			# the bents 00:15, moving 00:20, exodus 00:30, paths 00:40 as before, the rest about them,
			# then each place's part from 01:00).
			if Night.SPREAD:
				Night.minute(world, defs)
				if profiling: st.pt = _lap("night", st.pt)
			else:
				Night.old_minute(world, defs)
			if Clock.hour(world.time) == 7:   # (Rounds.SET_HOUR)
				Lazy.l("res://sim/systems/rounds.gd").minute(world, defs)   # 1.7: a village's carrier sets out, each at its minute
			Lazy.l("res://sim/systems/ways.gd").minute(world, defs)   # 1.5: one way between two villages measured, in the small hours
			if profiling: st.pt = _lap("ways", st.pt)
		2:
			Fire.tick(world, defs, Needs.EVERY)
			if not world.fires.is_empty():   # 0.77: buildings alight (systems/burning.gd): nothing at all while none is
				Lazy.l("res://sim/systems/burning.gd").tick(world, defs, Needs.EVERY)
			if profiling: st.pt = _lap("fire", st.pt)
			if world.time % Spoilage.EVERY == 0:
				Spoilage.tick(world, defs, Spoilage.EVERY)
				if profiling: st.pt = _lap("spoilage", st.pt)
		3:
			Tiers.update(world, defs)
			if profiling: st.pt = _lap("tiers.update", st.pt)
		4:
			Lazy.l("res://sim/systems/tier3.gd").minute(world, defs)   # 0.49: a far village's day, at its minute
			if profiling: st.pt = _lap("tier3 day", st.pt)
		5:
			Lazy.l("res://sim/systems/asks.gd").minute(world, defs)   # 0.50: the morning's asking, a household at its minute
			if profiling: st.pt = _lap("asks", st.pt)   # (0.79: the three laps apart)
			Lazy.l("res://sim/systems/services.gd").minute(world, defs)   # 0.59: villagers serving their neighbours, a place at its minute
			if profiling: st.pt = _lap("services", st.pt)
			Lazy.l("res://sim/systems/worship.gd").minute(world, defs)   # 0.60: a village's day of prayer, its call and its gathering at its minutes
			if profiling: st.pt = _lap("worship", st.pt)
			Lazy.l("res://sim/systems/trip.gd").minute(world, defs)   # 0.67: a band's leader in the bubble: arrived, the doing there, the end
			Lazy.l("res://sim/systems/defend.gd").minute(world, defs)   # 0.69: the player who said they'd come, arriving
			if profiling: st.pt = _lap("trip, defend", st.pt)
			Lazy.l("res://sim/systems/children.gd").minute(world, defs)  # 0.84: the children near the player: carried, at play, in bed
			if profiling: st.pt = _lap("children", st.pt)
			Lazy.l("res://sim/systems/covenant.gd").minute(world, defs)  # 0.84 (covenants): a head challenged to a fight to the death, settled
			Lazy.l("res://sim/systems/carts.gd").player_minute(world, defs)  # 0.95: the player's handcart and load taken back up after a fight
			if profiling: st.pt = _lap("covenant", st.pt)
			Lazy.l("res://sim/systems/explore.gd").look(world, defs)  # 0.40: the map fills in as the player walks
			if profiling: st.pt = _lap("explore", st.pt)
			if not world.dreaming.is_empty():
				Lazy.l("res://sim/systems/dreaming.gd").minute(world, defs)   # 0.84 (dream): the tutorial's walk, seen
			if not world.arena.is_empty():
				Lazy.l("res://sim/systems/arena.gd").minute(world, defs)   # 0.67.1: an Arena match is fought out (nobody left standing about)
			if world.time % ALMANAC_EVERY == 0:
				Lazy.l("res://sim/systems/almanac.gd").look(world, defs)  # 0.28: what the player has come across goes in the almanac
				Lazy.l("res://sim/systems/purpose.gd").reached_now(world, defs)  # 1.3 (personal_news_first): the player's aim done as it is reached
				if profiling: st.pt = _lap("almanac", st.pt)
			if not st.hour:
				st.phase = LAST_PHASE
		6:   # 0.72.1: in three (Animals.hour_tick's), a frame's worth at a time
			st.sub += 1
			match st.sub:
				1:
					Animals.purge(world, defs)
					if profiling: st.pt = _lap("hour animals purge", st.pt)
				2:
					Animals.spawn_ahead(world, defs)
					if profiling: st.pt = _lap("hour animals threat", st.pt)
				_:
					Animals.spawn_tick(world, defs)
					Lazy.l("res://sim/systems/wildlife.gd").browsers_hour(world, defs)   # 0.94: rabbits and deer come to the young plantings (as Animals.hour_tick)
					if profiling: st.pt = _lap("hour animals", st.pt)
					st.sub = 0
			if st.sub > 0:
				st.phase = p
		7:   # 0.72.1: a herd at a time (Feral.hour's)
			var Feral = Lazy.l("res://sim/systems/feral.gd")
			if st.sub == 0:
				st.sub = 1
				st.left = Feral.hour_herds(world, defs)   # 0.70: herds out of sight huddle and sleep by the hour
			if not st.left.is_empty():
				Feral.hour_herd(world, defs, st.left)
			if st.left.is_empty():
				st.sub = 0
			else:
				st.phase = p
			if profiling: st.pt = _lap("hour feral", st.pt)
		8:
			Raids.hour(world, defs)
			if profiling: st.pt = _lap("hour raids", st.pt)
		9:
			Offers.hour(world, defs)  # 0.12: offers lapse; the player's promise is kept or broken
			if profiling: st.pt = _lap("hour offers", st.pt)   # (0.79: apart)
			Lazy.l("res://sim/systems/omens.gd").hour(world, defs)  # 0.76: an omen, at most one a day (a hash's hour)
			if profiling: st.pt = _lap("hour omens", st.pt)
			Lazy.l("res://sim/systems/pets.gd").hour(world, defs)  # 0.72: a hungry pet's call that went by
			if profiling: st.pt = _lap("hour pets", st.pt)
			Lazy.l("res://sim/systems/parity.gd").hour(world, defs)  # 0.94: a poisoning in the player's sight, at its hour
			if profiling: st.pt = _lap("hour parity", st.pt)
			Lazy.l("res://sim/systems/chore_list.gd").player_hour(world, defs)  # 0.95: the player's chore done or a day old

		10:
			Groups.hour(world, defs)  # slice 6: groups and leaders, both tiers
			if profiling: st.pt = _lap("hour groups", st.pt)
		11:
			Lazy.l("res://sim/systems/trip.gd").hour(world, defs)  # 0.67: bands for a trip: never led out, back from beyond a gate, the stand-in's word
			if profiling: st.pt = _lap("hour trip", st.pt)
		12:
			Far.hour(world, defs)  # slice 7: a trader who is due arrives at their gate
			if profiling: st.pt = _lap("hour far", st.pt)
		13:
			Lazy.l("res://sim/systems/news.gd").hour(world, defs)  # 0.38: word gets around
			if profiling: st.pt = _lap("hour news", st.pt)
		14:
			Livestock.brood(world, defs, 1)  # 0.38 playtest: hens sit on the eggs in the nests; chicks hatch
			if profiling: st.pt = _lap("hour brood", st.pt)
		15:
			Lazy.l("res://sim/systems/story.gd").hour(world, defs)  # 0.39: petitions, and the storyteller's bands
			if profiling: st.pt = _lap("hour story", st.pt)
		16:
			Lazy.l("res://sim/systems/pacts.gd").hour(world, defs)  # 0.69: pacts: tithes due and carried, revolts, heads' thoughts
			Lazy.l("res://sim/systems/rounds.gd").hour(world, defs, true)  # 0.85: villages' own traders set out; late rounds settled
			if profiling: st.pt = _lap("hour pacts", st.pt)
		17:
			Lazy.l("res://sim/systems/strain.gd").hour(world, defs)  # 0.50: the restless dead go back into the ground at dawn
			if profiling: st.pt = _lap("hour strain", st.pt)   # (0.79: apart)
			Lazy.l("res://sim/systems/asks.gd").hour(world, defs)  # 0.50: people ask whoever could help; the player's pledges
			if profiling: st.pt = _lap("hour asks", st.pt)
		18:
			Lazy.l("res://sim/systems/bent.gd").hour(world, defs)  # 0.54: someone a village has banned, found in it by day, is set upon
			Lazy.l("res://sim/systems/unease.gd").hour(world, defs)  # 1.6: strangers prying, and what the village does about it
			Lazy.l("res://sim/systems/scouts.gd").hour(world, defs)  # 1.6: a band looks before it robs, and may be looked at
			if profiling: st.pt = _lap("hour bent", st.pt)
		19:
			Lazy.l("res://sim/systems/nature.gd").hour(world, defs)  # 0.54.2: what the player did this hour, toward their nature
			if profiling: st.pt = _lap("hour nature", st.pt)
		LAST_PHASE:
			# Hostiles about, or a fight on: worked out once a minute, so a quiet world costs nothing.
			Raids.refresh_hostile(world)   # 0.45: a raider near the store is hostile at once, not at their next think
			st.threats = Combat.threats(world)
			if profiling: st.pt = _lap("threats", st.pt)
			st.ids = world.turn_ids(int(world.time / 60 % 60), st.hour)   # 0.72.1 (see _widen)
			st.all = world.entity_ids()
			st.full = false
			st.rev = Entity.tier_rev
			st.phase = 0


## One entity's part of a step (as the step's loop had it).
static func _turn(world, defs, st: Step, id) -> void:
	var minute: bool = st.minute
	var hour: bool = st.hour
	var e = world.entities.get(id)
	if e == null:
		return  # removed by something earlier in this pass (the list is the pass's)
	if e.tier == 3:
		if e.kind == "person" and e.alive:
			Lazy.l("res://sim/systems/tier3.gd").turn(world, defs, e)   # 0.49: their day, or out of tier 3
			if profiling: st.pt = _lap("tier3", st.pt)
		return
	if e.kind == "animal":
		if e.alive:
			if e.tier == 2:  # livestock away with its place (slice 5): an hour at a time, nothing else
				if hour:
					Livestock.hour(world, defs, e)
					if profiling: st.pt = _lap("livestock.hour", st.pt)
				return
			if minute:
				Animals.ai_tick(world, defs, e)
			elif Animals.going(e):
				Animals.step_tick(world, e)   # 0.50.3: the next step of the minute's going
			Combat.tick(world, defs, e)
			if profiling: st.pt = _lap(_animal_lap(e), st.pt)   # (0.79: wild, feral, kept)
		elif e.ai.has(Animals.BURY):
			Animals.bury_kill(world, defs, e)   # 0.91.1: its hunter buries it at once (marked at the kill)
		return
	if e.kind != "person" or not e.alive:
		# Someone who died of something other than the fight they were in (cold while running
		# from a wolf; sickness) is out of it: found by check_slice once the map had a third village.
		if e.kind == "person" and not e.combat.is_empty():
			Combat.leave_combat(world, e)
		return
	if e.tier == 2:  # away in their settlement: an hour at a time
		# 0.29: each at their own minute of the hour. All of them on the stroke of the hour
		# was one 46 ms frame on the phone (measured); spread out it is a few ms a minute.
		# Still one step each per hour, and a minute boundary is never skipped.
		if minute and (world.time - (id * 7 % 60) * 60) % Tiers.STEP == 0:
			Tiers.step(world, defs, e)
			if profiling:
				PROF["t2 choose"] = int(PROF.get("t2 choose", 0)) + Tiers.choose_usec
				st.pt = _lap_turn("tier2", st.pt, e, String(e.t2.get("activity", "?")))
		return
	if minute:   # 0.74: the minute's parts (Minute), back to back
		var m := minute_of(e)
		while not minute_step(world, defs, st, m):
			pass
		return
	elif Animals.going(e):
		Animals.step_tick(world, e)   # 0.50.3: the risen dead's next step of the minute (Undead.tick)
	_turn_rest(world, defs, st, e)


## 0.74 (speed): a bubble person's minute a part at a time (Sim.step_some, between frames, nothing
## else done in between, as Tiers.Hour): the needs and what comes before the think; the think, a
## part at a time (AI.Think); the choice acted on (AI.tick_end); then the tick's fight and doing
## (`_turn_rest`). `_turn` takes the same parts back to back.
class Minute extends RefCounted:
	var e
	var part := 0       # 0 the needs, 1 the think, 2 its acting, 3 the fight and the doing; 0.74: 4 the player's night, 5 the acting's end
	var think = null    # AI.Think
	var night := -1     # 0.74: the time the player's night runs to (Sleep.owed)


## 0.74: the player's night their AI lay them down for, run a slice a part (Minute part 4).
const NIGHT_PART_USEC := 4000


## 0.74: whether `st` is paused in the player's night (the screen shows it as a night: main.gd).
static func in_night(st) -> bool:
	return st != null and st.mid is Minute and st.mid.part == 4


static func minute_of(e) -> Minute:
	var m := Minute.new()
	m.e = e
	return m


## Which part comes next (for `_defer`'s estimates): the think's as AI.think_part numbers them,
## the others 500 + the part.
static func minute_part(m: Minute) -> int:
	return AI.think_part(m.think) if m.part == 1 else 500 + m.part


## The next part of `m`'s minute: true once it is done.
static func minute_step(world, defs, st: Step, m: Minute) -> bool:
	var e = m.e
	match m.part:
		0:
			Needs.tick(world, defs, e, Needs.EVERY)
			if profiling: st.pt = _lap("needs", st.pt)
			Body.minute(world, defs, e)   # 0.31+: carrying, rough ground, pushing on: everyday use of the attributes
			if profiling: st.pt = _lap("body", st.pt)   # (0.79: apart from the needs)
			if not e.alive:
				Combat.leave_combat(world, e)  # died of a need mid-fight: the fight is over for them
				return true
			Breaks.tick(world, defs, e, Needs.EVERY)
			Sleep.collapse_if_spent(world, defs, e)
			if e.action != null and e.action.type == "sleep":
				Sleep.maybe_wake(world, defs, e)
			if profiling: st.pt = _lap("breaks, sleep", st.pt)   # (0.79: "minute misc" in three, in the same order)
			Combat.rest_tick(world, defs, e, Needs.EVERY)
			if not e.conditions.is_empty() and world.time % Clock.HOUR < Needs.EVERY:
				Disease.abed_hour(world, defs, e)   # 0.95: the sick's hours abed today (Disease.break_chance)
			Magic.tick(world, defs, e)
			if profiling: st.pt = _lap("magic tick", st.pt)
			if not st.threats.is_empty():
				Combat.watch(world, defs, e, st.threats)
			if profiling: st.pt = _lap("combat watch", st.pt)
			m.part = 3
			if e.id == world.pc and not e.in_break and e.ai.has("follow"):
				Lazy.l("res://sim/systems/sally.gd").pc_minute(world, defs, e)   # 0.98: out with a housemate's sally, at their side
			if e.id != world.pc or e.in_break:
				m.think = AI.tick_begin(world, defs, e)
				if m.think != null:
					m.part = 1
				elif profiling:
					st.pt = _lap_turn("ai", st.pt, e, "gate")
			return false
		1:
			var k: int = AI.think_part(m.think) if profiling else 0
			if AI.think_step(world, defs, m.think):
				m.part = 2
			if profiling: st.pt = _lap_turn("think", st.pt, e, think_lap(k))
			return false
		2:
			Sleep.owing = Sleep.in_parts and e.id == world.pc   # 0.74: the player's night, if their AI lies them down, is owed (Sleep.owed)
			AI.tick_act(world, defs, e, m.think)
			Sleep.owing = false
			if Sleep.owed >= 0:
				m.night = Sleep.owed
				Sleep.owed = -1
				m.part = 4
				if profiling: st.pt = _lap_turn("ai", st.pt, e, "sleep")
				return false
			_acted(world, st, m)
			return false
		4:
			if Lazy.l("res://sim/core/commands.gd").rest_some(world, defs, e, m.night, NIGHT_PART_USEC):
				m.part = 5
			if profiling: st.pt = _lap("night owed", st.pt)
			return false
		5:
			_acted(world, st, m)
			return false
	_turn_rest(world, defs, st, e)
	return true


## The end of a minute's acting part (AI.tick_tail), and on to the fight and the doing.
static func _acted(world, st: Step, m: Minute) -> void:
	AI.tick_tail(world, m.e, m.think)
	if profiling:
		var lt: Array = AI.last_think
		var slow: bool = int(lt[1]) + int(lt[2]) >= NAMED_USEC
		st.pt = _lap_turn("ai", st.pt, m.e, String(lt[0]), " choose %.0f act %.0f" % [lt[1] / 1000.0, lt[2] / 1000.0] if slow else "")
		AI.last_think = AI.NO_THINK
	m.part = 3


## A bubble turn's tick after its minute: the fight, then what they are doing.
static func _turn_rest(world, defs, st: Step, e) -> void:
	Combat.tick(world, defs, e)
	if profiling: st.pt = _lap("combat", st.pt)
	if e.action == null:
		return
	match e.action.type:
		"walk":
			Movement.tick(world, defs, e, TICK)
		"work":
			Work.tick(world, defs, e, TICK)
		"build":
			Building.tick(world, defs, e, TICK)
		"chat":
			_chat_tick(world, defs, e)
		"teach":
			_teach_tick(world, defs, e)
		"tutor":  # 0.82: the player teaching, offered and taken (systems/tutor.gd)
			Lazy.l("res://sim/systems/tutor.gd").tick(world, defs, e, TICK)
		"experiment":  # magic2: working a spell out alone; the roll at its end
			Magic.experiment_tick(world, defs, e)
		"channel":  # 0.58: a spell worked standing still (Tend the land); paid and taken at its end
			Magic.channel_tick(world, defs, e)
		"study":  # 0.35: working a building's plan out by looking
			Lazy.l("res://sim/systems/plans.gd").study_tick(world, defs, e)
		"force_chest":  # 0.99: breaking a chest open (systems/chest.gd)
			Lazy.l("res://sim/systems/chest.gd").force_tick(world, defs, e)
		"write":  # 0.68: a plan being written (systems/calligraphy.gd); the roll at its end
			Lazy.l("res://sim/systems/calligraphy.gd").tick(world, defs, e)
		"unmake":  # 0.46: taking a made thing apart (systems/unmake.gd)
			Lazy.l("res://sim/systems/unmake.gd").tick(world, defs, e)
		"pitch":  # 0.62: a tent pitched or struck (systems/tents.gd)
			Lazy.l("res://sim/systems/tents.gd").tick(world, defs, e)
		"lay_path":  # 0.53: a tile of path laid where they stand (systems/paths.gd)
			Lazy.l("res://sim/systems/paths.gd").tick(world, defs, e, TICK)
	if profiling: st.pt = _lap(_ACT_LAP.get(e.action.type, "act") if e.action != null else "act done", st.pt)


## A chat ends at its time; the one who started it records it (once, for both).
static func _chat_tick(world, defs, e) -> void:
	if world.time < int(e.action.until):
		return
	if e.action.get("lead", false) and world.entities.has(int(e.action.with)):
		if e.action.has("teach"):   # 1.6 (indoors_together)
			Lazy.l("res://sim/systems/indoors.gd").over(world, defs, e)
		Social.chatted(world, defs, e.id, int(e.action.with))
	e.action = null


## Teaching: while the student stands next to the teacher (not walking, working or
## asleep), the hours go toward their skill: a taught-gated skill unlocks at the skill's
## teaching_hours_to_unlock; any other grows three times as fast as learning by doing.
const ALMANAC_EVERY := 600     # game seconds between looks (every minute cost the long checks a third more time)
const LESSON_BY_DOING := 1.5     # a lesson's hours count this much while the student practises the skill

static func _teach_tick(world, defs, e) -> void:
	var student = world.entities.get(int(e.action.student))
	var c = e.ai.get("commit")
	if student == null or not student.alive or c == null or Requests.lesson_over(world, c):
		e.action = null
		return
	if c.get("kind", "") != "teach" or c.get("skill", "") != e.action.skill or int(c["for"]) != student.id:
		e.action = null  # the promise changed under the lesson (asked to teach something else)
		e.ai["next_think"] = 0
		e.ai["idle_until"] = 0
		return
	# 0.28 (playtest: "two people can teach me simultaneously, which shouldn't happen"): one
	# lesson at a time. The one promised last goes on (its promise runs latest; a tie goes to
	# the higher id); the other teacher stops, and their promise is let go without blame.
	for oid in world.entity_ids():
		var o = world.entities[oid]
		if o == e or o.kind != "person" or not o.alive or o.action == null or o.action.type != "teach" or int(o.action.student) != student.id:
			continue
		var oc = o.ai.get("commit")
		if oc == null or oc.get("kind", "") != "teach":
			continue
		if int(oc.until) > int(c.until) or (int(oc.until) == int(c.until) and o.id > e.id):
			e.action = null
			e.ai.erase("commit")
			e.ai["next_think"] = 0
			e.ai["idle_until"] = 0
			world.record("lesson_gave_way", [e.id, student.id, o.id], {"skill": e.ai.get("goal", ""), "to": String(o.action.skill)})
			return
	if (student.pos - e.pos).length() > 1.5:
		e.action = null  # the AI walks back over, now
		e.ai["next_think"] = 0
		e.ai["idle_until"] = 0
		return
	if int(c.get("learnt", 0)) == 1:
		return   # 0.69.1: learned in a round: they stand by to its end (Requests.lesson_over then)
	var sk: String = e.action.skill
	# Teaching by doing: the lesson counts while the student stands with the teacher, or is
	# busy at the very skill being taught (foraging with the teacher alongside).
	var practising := false
	if student.action != null and student.action.type == "chat":
		practising = chatting_counts(sk)   # 1.1: a chat with anyone is a Social lesson's practice
	elif student.action != null:
		var doing := ""
		if student.action.type == "work":
			doing = defs.get_def("processes", student.action.process).get("skill", "")
		elif student.action.type == "build":
			doing = "construction"
		if doing != sk:
			return
		practising = true
	# 0.23 (playtest): a lesson taken with your hands on the work counts for more than one
	# taken standing by.
	if c.has("left"):   # 0.40: the promise is hours of teaching; only these count it down
		c["left"] = int(c.left) - TICK
		c["until"] = world.time + maxi(0, int(c.left))   # (the screen's bar reads until)
	lesson(world, defs, e, student, c, float(TICK) / Clock.HOUR * (LESSON_BY_DOING if practising else 1.0) * Requests.LESSON_PACE)   # (1.0: half the time, as much taught)


## 1.1 (social_lesson_chat; the designer, 2026-12-23: "in a Social lesson, talking to someone counts as
## practising it"): a chat (anyone's: with the teacher, or anyone beside them) is the doing of a Social
## lesson, as foraging is of a Foraging one, so the lesson counts LESSON_BY_DOING while the student
## chats. In any other lesson a chat is standing by, as before. A chat with the teacher in a Social
## lesson leaves the teacher teaching (Requests.ask "chat", `keeps_teaching`), so the lesson runs on.
## Ties and cost: Social's chats (Social.chatted, Social.practised), lessons by doing, Tutor's lessons
## (the student's chat with the player teaching Social counts the same); a string compare a lesson tick.
const CHAT_SKILL := "social"

static func chatting_counts(sk: String) -> bool:
	return sk == CHAT_SKILL


## 1.1 (lesson_xp_tune; the designer, 2026-12-23: lessons may give too much, "five or six levels from
## the minigames"). Measured by tools/check_small110.gd lesson_levels_are_tuned: a fresh world, a
## teacher thinking 50 of the player beside them, a promised lesson of Requests.PROMISE_HOURS (two game
## hours at LESSON_PACE), four practice rounds played perfectly, one each half hour as the screen runs
## them, standing by the rest; against it, the hours of doing the work, or drilling at the yard or the
## butts (Work.grow_skill: 0.1 a level an hour, x the gathering curve's quick start), for the same levels.
## Before: melee 1, 6.3 levels (1.3 of them standing by; each round was 4 lesson-hours x 3 = 12 hours of
## doing), the same at melee 20 and 50; foraging 1, 13.6 levels; foraging 20, 3.9: thirty-odd hours of
## doing in two. Now a lesson-hour is LESSON_XP hours of doing at a lesson's own pace (Work.taught_mult:
## no beginner's boost, fading as the student's level rises, never below an hour of doing), and a
## practice round's hours count PRACTICE_LEVELS toward a level (all of them still go toward unlocking a
## taught skill, a spell, or a plan). After: melee 1, 2.1 levels (1.2 standing by: 10x doing); melee 20,
## 1.1 (5x); melee 50, 0.8 (3.6x); foraging 1, 2.6 (3.6x: doing is quick at first); foraging 20, 1.1 (8x).
## Ties and cost: Work.grow_skill (aptitude, leanings, aims, thriving still apply), Training's yard and
## butts (x1.5), the practice games' rounds; a multiply a lesson tick.
const LESSON_XP := 3.0          # a lesson-hour is this many hours of doing (at Work.taught_mult)
const PRACTICE_LEVELS := 0.2    # the share of a practice round's hours that counts toward a level


## `hours` of a lesson reach the student: toward a spell, toward a taught-gated skill's
## unlocking, or (a skill they have) as practice at three times the pace of doing.
static func lesson(world, defs, e, student, c: Dictionary, hours: float, level_share := 1.0) -> void:
	var sk: String = e.action.skill
	var spell: String = String(c.get("spell", ""))
	if String(c.get("plan", "")) != "":  # 0.35: a building plan, as a spell is taught
		if Lazy.l("res://sim/systems/plans.gd").lesson_tick(world, defs, e, student, String(c.plan), hours):
			_lesson_done(world, defs, e, c)
		return
	if spell != "":  # a spell lesson (magic, slice 4): the hours beside the teacher, then it's theirs
		if Magic.lesson_tick(world, defs, e, student, spell, hours):
			_lesson_done(world, defs, e, c)
		return
	var d: Dictionary = defs.get_def("skills", sk)
	if d.get("taught_gated", false) and not student.skills.has(sk):
		student.learning[sk] = student.learning.get(sk, 0.0) + hours * Lazy.l("res://sim/systems/leanings.gd").mult(student, sk)   # 0.46: a leaning
		if student.learning[sk] >= d.teaching_hours_to_unlock:
			student.skills[sk] = 1.0
			student.learning.erase(sk)
			var won := {"skill": sk}
			Lazy.l("res://sim/systems/gratitude.gd").learned(world, defs, student, e.id, "skill:" + sk, won)   # 1.6 (teaching_regard)
			world.record("learned", [student.id, e.id], won, true)
	else:   # 0.52: a lesson in melee by a training yard (ranged by the butts) counts for more (systems/training.gd)
		Work.grow_skill(defs, student, sk, hours * LESSON_XP * level_share * Lazy.l("res://sim/systems/training.gd").lesson_mult(world, defs, student, sk), true)   # 1.1: at a lesson's pace (Work.taught_mult)


## 0.69.1 (playtest: "villagers teaching him wander off during minigames. They should stay beside
## him as when Wait is on"): a spell or a plan learned in a practice round ended the lesson there
## and then, so the teacher walked off through the round's half hour, while the game's own screen
## was still up. Learned in a round, the lesson is spent (`left` 0, `learnt` 1: whole numbers) and
## the teacher stands by to the round's end (`round_until`); then the promise is kept as before.
static func _lesson_done(world, defs, e, c: Dictionary) -> void:
	if world.time < int(c.get("round_until", 0)):
		c["left"] = 0
		c["learnt"] = 1
		return
	e.action = null
	AI._commitment_done(world, defs, e, c)


## 0.25 (playtest: "learning skills I can't do is boring. Maybe a minigame to make it faster"):
## a round of practice under a teacher's eye, played on the screen. `score` (0..1, how well
## it went) x PRACTICE_HOURS of the lesson land at once. The student must be beside a
## teacher who is teaching them, and not busy. Returns {"ok", "why", "hours", "skill"}.
const PRACTICE_HOURS := 2.0
## 0.51.2 (playtest: "trainers walk off while I'm doing the minigame, they should stay"): a
## round is the teacher's half hour (the view runs it once it is played). A round begun
## keeps the lesson on to its end, even past the promised hours (Requests.lesson_over).
const PRACTICE_SECONDS := 30 * 60

const PRACTICE_PLEASES := 0.75       # a round this good pleases the teacher
const PRACTICE_REGARD := 1.0
const PRACTICE_REGARD_A_DAY := 3

static func practise(world, defs, student, score: float) -> Dictionary:
	var teacher = null
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind == "person" and e.alive and e.action != null and e.action.type == "teach" and int(e.action.student) == student.id:
			teacher = e
			break
	if teacher == null:
		return {"ok": false, "why": "Nobody is teaching %s." % student.name}
	if (student.pos - teacher.pos).length() > 1.5:
		return {"ok": false, "why": "Stand beside %s." % teacher.name}
	if student.action != null:
		return {"ok": false, "why": "%s is busy." % student.name}
	var c = teacher.ai.get("commit")
	if c == null or c.get("kind", "") != "teach" or Requests.lesson_over(world, c) or int(c.get("learnt", 0)) == 1:   # (0.51.2: spent; 0.69.1: learned)
		return {"ok": false, "why": "The lesson is over."}
	# 0.30 (playtest: tie the practice games to the bond). A teacher who thinks well of the
	# student gives more in a round (x0.75 at no regard to x1.25 at 100), and a round done
	# well pleases them: +PRACTICE_REGARD, at most PRACTICE_REGARD_A_DAY times a day each.
	var regard: float = Social.opinion(world, teacher.id, student.id)
	var mult: float = 0.75 + 0.5 * clampf(regard / 100.0, 0.0, 1.0)
	var hours: float = PRACTICE_HOURS * clampf(score, 0.0, 1.0) * mult * Requests.LESSON_PACE   # (1.0: a lesson half as long teaches as much)
	var sk: String = teacher.action.skill
	c["round_until"] = world.time + PRACTICE_SECONDS   # 0.51.2: the teacher stays the round out
	if hours > 0.0:
		lesson(world, defs, teacher, student, c, hours, PRACTICE_LEVELS)   # 1.1: a level's share of the round (lesson_xp_tune)
	var pleased := 0.0
	if clampf(score, 0.0, 1.0) >= PRACTICE_PLEASES:
		var day: int = Clock.day(world.time)
		var seen: Dictionary = teacher.ai.get("pleased", {})
		var mine: Array = seen.get(str(student.id), [day, 0])
		if int(mine[0]) != day:
			mine = [day, 0]
		if int(mine[1]) < PRACTICE_REGARD_A_DAY:
			mine[1] = int(mine[1]) + 1
			seen[str(student.id)] = mine
			teacher.ai["pleased"] = seen
			pleased = PRACTICE_REGARD
			Social.shift(world, teacher.id, student.id, pleased)
	world.record("practised", [student.id, teacher.id], {"skill": sk, "hours": hours, "pleased": pleased})
	return {"ok": true, "why": "", "hours": hours, "skill": sk, "mult": mult, "pleased": pleased}
