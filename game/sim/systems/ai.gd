extends RefCounted
## Everyone the player doesn't control (and the player character during a mental break)
## decides what to do with a utility AI (design 4.7): each option is scored, the best is
## acted on through the same Commands the player uses. Options: each pressing need (by
## its urgency x ai_weight), sleep at night, promises made to others (helping, teaching),
## keeping the home fire and the home store going, a plan at home to work on, company,
## and idling. During a break only food, water, warmth and sleep count (design 4.3).
##
## It thinks when it has nothing to do, and every THINK_EVERY while busy, so a pressing
## need can pull someone off a job.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
static var _vision = null   # 0.99.1: systems/vision.gd, loaded when a Vision's figure first thinks
const Features := preload("res://sim/core/features.gd")   # 0.79 (costs079): tools only, empty in play
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Priorities := preload("res://sim/systems/priorities.gd")   # 0.37
const Work := preload("res://sim/systems/work.gd")
const Building := preload("res://sim/systems/building.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Social := preload("res://sim/systems/social.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Prof := preload("res://sim/core/prof.gd")   # (tools only: a bool test when off)
const Magic := preload("res://sim/systems/magic.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")   # slice 5: the animals kept at home
const Smithing := preload("res://sim/systems/smithing.gd")     # slice 6: the settlement's axe, made at its forge
const Kindness := preload("res://sim/systems/kindness.gd")   # 0.17: handing food to someone going short; calling on the player
const Preserve := preload("res://sim/systems/preserve.gd")   # 0.28: drying food that won't keep
const PROJECTS := "res://sim/systems/projects.gd"   # 1.0: a village's project (below every chore)
const SURPLUS := "res://sim/systems/surplus.gd"   # 1.0: a household past enough food
const Clothes := preload("res://sim/systems/clothes.gd")   # 0.28: putting on what's warmer in the store (0.79: as they wake, Clothes.wake)
const Offers := preload("res://sim/systems/offers.gd")   # 0.12: coming over with an offer
const Far := preload("res://sim/systems/far.gd")         # slice 7: a trader's round
const Claims := preload("res://sim/systems/claims.gd")   # 0.43: sharing out the work
const Tools := preload("res://sim/systems/tools.gd")   # 0.54.2: tools in tiers; the household's, fetched before the work
const Knowledge := preload("res://sim/systems/knowledge.gd")   # 0.68: what someone knows how to make
const Carts := preload("res://sim/systems/carts.gd")   # 0.65: the household's handcart, taken for a haul and put back
const Drench := preload("res://sim/systems/drench.gd")   # 0.98: storms: caught out, drenched; villagers go in

const THINK_EVERY := 30 * 60
const FUEL_RUN := 8               # firewood a run brings home (0.65: x the cart's carry while pushing one: Carts.armful)
const HEAVY_PACK := 0.75          # a pack past this share of the carry limit is put away (slice 6: felled poles and firewood)
const IDLE_THINK := 10 * 60
const NEAR := 25                  # how far (tiles) they look for food or firewood to gather
const FIRE_LOW_HOURS := 12.0      # feed a fire with less than this left: a night must not run it out
const FIRE_FEED := 8               # firewood a hearth is given at the least (a pack's worth: the stores short, or the woodpile not beside it)
## 0.79 (cheaper warmth; the designer: "fires last longer"): a hearth holds FIRE_HOLDS times what it
## did and takes as much more a top-up, so it is seen to a quarter as often; what it burns a day is
## the same (Fire's burning, firewood's fuel: as they were), so the woodpile's wants are too.
const FIRE_HOLDS := 4
const FIRE_TOP_UP := FIRE_FEED * FIRE_HOLDS
## 1.3 (fire_whole_village): how many of a household see to its low hearths at once (no more than
## there are low ones), and how many go for wood when home has none to put on. The rest get on.
const TENDERS_MOST := 2
const WOOD_RUNNERS := 2
const LAMP_SCORE := 0.21         # 0.50.3: a home's torch low: below the hearth's chore (0.22) and the household's wants
const LAMP_OUT_SCORE := 0.26     # out (0.72.1: was 0.28, and 0.39 at dusk; low priority: below food, water and the hearth, 0.27 and up)
const LAMP_DARK_SCORE := 0.46    # 0.72.1: after dark (the wants are by day), just above going to bed at night (0.45): a torch seen to before turning in; below a pressing need and the hearth's 0.65
const STORE_FIRST_TILES := 12    # 0.50.3: within this of the store holding the food nearest to spoiling, they eat that before the pack's
const HANDS := "res://sim/systems/hands.gd"
const LONGING := "res://sim/systems/longing.gd"
const HANDS_LEAST := 0.24   # 1.6: food for those the gap calls on, over their own wants however many are at it
const STORE_LOW_PORTIONS := 60.0  # nutrition in the home store below which they gather more
## 0.43 (playtest: "Bree got stuck in a loop - arming, taking one thatch, storing one thatch,
## arming"; 42 times in his day-112 world). What a craft's inputs fetched from the store are
## held in the pack for (put_away leaves them be), and the guard against any take put back.
const FETCH_HOLD := 6 * 3600
const CHURN_WINDOW := 2 * 3600    # a take put back whole within this is churn
const CHURN_LIMIT := 2            # churns in a row by one goal before it is set aside
const BENCH_SECONDS := 6 * 3600   # how long a goal that churned is set aside
## Never set aside: needs, sleep, a raid, putting away itself, and the home fire (several
## housemates may fetch wood for one low fire and the late ones put theirs back: a race, not
## a loop, and the fire is how they live through the winter).
const PACK_FOOD := 12.0        # food worth more than this in a pack goes in the store (Tiers._deposit keeps no more)
const NEVER_BENCHED := ["", "satisfy", "sleep", "warm", "raid", "waylay", "escort", "cure", "scout", "put_away", "idle", "tend_fire", "fight_fire", "revenge"]

static var _drink_spots := {}     # map id -> the ground its drink spots are read from (0.55: `_hold_drink_ground`)


const TEXTILES_GOAL := "textiles"   # (Textiles.GOAL)
const TAILORING := "res://sim/systems/tailoring.gd"   # 0.74
const CLOTH_GOALS := [TEXTILES_GOAL, "tailor", "longing"]   # (Textiles.GOAL, Tailoring.GOAL: their makings stay in the pack while at it)
const SALLY := "res://sim/systems/sally.gd"   # 0.66: lead them out
const ORDERS := "res://sim/systems/orders.gd"   # 0.79: band orders
const STRIKE := "res://sim/systems/strike.gd"   # 0.67: a band expected keeps villagers near home, armed
const OAK := "res://sim/systems/oaksong.gd"   # 0.95: a sung work wants a living tree (Oaksong.tree_spot)
const PILES := "res://sim/systems/piles.gd"   # 0.72: piles left lying tidied into the stores, by visitors and the household
const HUNT_CHORE := "res://sim/systems/hunt_chore.gd"   # 0.86: game loose at home hunted
const HUNT_CHORE_GOAL := "hunt_game"
const CARRIED_SUPPLY := 0.1   # 0.86: a plan's material already in the pack: bringing it scores this much more
const SUPPLY := "res://sim/systems/supply.gd"   # 0.86: what a household can bring to a plan (the stone chain)

static var last_think := ["", 0, 0]
const NO_THINK := ["", 0, 0]

static func tick(world, defs, e) -> void:
	var t := tick_begin(world, defs, e)
	if t == null:
		return
	while not think_step(world, defs, t):
		pass
	tick_end(world, defs, e, t)


## 0.74 (speed): a bubble minute's think in three (Sim.Minute takes the think a part at a time,
## `think_step`): the reflexes and whether they think now (null: not this minute)...
static func tick_begin(world, defs, e) -> Think:
	if e.ai.has("undead"):
		Lazy.l("res://sim/systems/undead.gd").tick(world, defs, e)   # 0.31+: a thrall, or the masterless risen
		return null
	if not e.combat.is_empty():
		if e.ai.has("follow"):
			Lazy.l(ORDERS).alarm(world, defs, e)   # 0.79: one of a camp set upon by night shouts the camp awake (systems/orders.gd)
		return null  # a fight (or a hostile close by) has them: Combat acts by their stance
	if e.ai.has("vision") and not e.ai.has("crew"):   # 0.99 (npe_vision_scenes): one of a dream's Vision, doing what the scene has them do (systems/vision.gd)
		# (0.99.1: loaded on its first use, not at start-up: only a Vision's figures reach it, and the
		# dream's screen has it already; Lazy.l would have to warm it at start, check_dream099's cost rule)
		if _vision == null:
			_vision = load("res://sim/systems/vision.gd")
		return _vision.tick(world, defs, e)
	if e.ai.has("raft") or e.ai.has("crew"):   # 0.62: someone the AI drives, aboard a raft: for the nearest bank, and off (systems/rafts.gd; 0.77: the crew ride)
		Lazy.l("res://sim/systems/rafts.gd").ai_tick(world, defs, e)
		return null
	if not e.spells.is_empty():  # magic (slice 4): a reflex cast (warmth, mending), or a bolt as the way to fight
		var want := Magic.reflex(world, defs, e)
		if not want.is_empty():
			_do(world, defs, e, want)
			if String(want.type) == "work" and e.action != null and String(e.action.type) == "work":
				e.ai["next_think"] = world.time + THINK_EVERY   # 0.90: cooking on witchfyre (Magic.fyre_cook): at it until it's done
				return null
	if float(e.skills.get("medicine", 0.0)) >= 1.0:  # sickness (slice 5): a healer sees to someone sick beside them
		var care := Disease.reflex(world, defs, e)
		if not care.is_empty():
			_do(world, defs, e, care)
	if e.ai.has("follow") and Lazy.l(SALLY).follow_tick(world, defs, e):
		return null   # 0.66: out with their leader: keeping near, and in their fight (systems/sally.gd)
	if e.ai.has("sally") and Lazy.l("res://sim/systems/defend.gd").aid_minute(world, defs, e):
		return null   # 0.80: the leader of a band sent to help, under Follow me: with the one they follow (systems/defend.gd)
	if e.ai.has("raid") and Lazy.l("res://sim/systems/march.gd").raid_minute(world, defs, e):
		return null   # 0.80: one of a band's raid party on the road keeps its place in the party (systems/march.gd)
	if e.action != null:
		if e.action.type in ["sleep", "chat", "teach"]:
			return null
		# 0.31: someone out after firewood when night falls in wolf season thinks again at once
		# (a walk already under way would otherwise carry them on into the dark).
		var after_wood: bool = not String(e.ai.get("goal", "")) in OUT_AFTER_DARK + ["satisfy"] and e.action.type in ["walk", "work"]   # 0.35: any errand
		if after_wood and (woods_unsafe(world, defs) or Lazy.l(STRIKE).expected_for(world, e)):   # 0.67: or a band is expected
			var ha := home_area(world, defs, e)
			var path: Array = e.action.get("path", []) if e.action.type == "walk" else []
			var homeward: bool = not path.is_empty() and ha.has_point(Lazy.l("res://sim/systems/roads.gd").dest(e.action))
			if ha.size != Vector2i.ZERO and not ha.has_point(e.pos) and not homeward:
				e.ai["next_think"] = 0
		# 0.98 (storms): caught out on an errand when a storm blows, they think again at once
		# (and go in: `storm_keeps_in`); a walk under a roof already, or to one, goes on
		if e.action.type in ["walk", "work"] and e.tier == 1 and Drench.storming(world) and e.id != world.pc and Drench.drives_in(world, defs, e) \
				and not String(e.ai.get("goal", "")) in OUT_AFTER_DARK + STORM_OUT + ["satisfy"] and not Drench.roofed(world, defs, e.pos):
			var spath: Array = e.action.get("path", []) if e.action.type == "walk" else []
			if spath.is_empty() or not Drench.roofed(world, defs, Lazy.l("res://sim/systems/roads.gd").dest(e.action)):
				e.ai["next_think"] = 0
		if world.time < int(e.ai.get("next_think", 0)):
			return null
	elif world.time < int(e.ai.get("idle_until", 0)) and not e.ai.has("commit"):
		return null  # (a promise is kept promptly: no idling while one stands)
	return think_of(e)


## ...and, the think done, the choice taken up and acted on.
static func tick_end(world, defs, e, t: Think) -> void:
	tick_act(world, defs, e, t)
	tick_tail(world, e, t)


## 0.74: tick_end in two, the choice acted on and then what follows it, so the player's night their
## AI lay them down for (Sleep.owed) can run between, where the `sleep` command used to run it.
static func tick_act(world, defs, e, t: Think) -> void:
	var goal: Dictionary = t.best
	var t0 := Time.get_ticks_usec()
	e.ai["goal"] = goal.name
	Lazy.l("res://sim/systems/undertakings.gd").whose(e, goal)   # 1.6: the village's work, or only their own
	Lazy.l("res://sim/systems/habits.gd").chose(world, e, goal)
	Claims.take(world, e, goal)   # 0.43: the job chosen is theirs (or no claim)
	e.ai["next_think"] = world.time + THINK_EVERY
	var t1 := Time.get_ticks_usec()
	Work.full = -1
	act(world, defs, e, goal)
	if Work.full == int(e.id) and e.action == null and e.id != world.pc:
		make_room(world, defs, e, String(goal.name))
	t.usec += t1 - t0
	t.acted = Time.get_ticks_usec() - t1


## 1.6.2 (nobody_stuck_at_the_pen): they came to do it, and their pack can't take what it gives, so they stood
## there, think after think (by the cows from dawn to dusk, by the well for two hours). What belongs at home goes
## home first; with nothing to put away it is somebody else's for a while, and they think again at once.
static func make_room(world, defs, e, goal: String) -> void:
	if goal in NEVER_BENCHED:
		return
	if _can_put_away(world, defs, e, home_area(world, defs, e)):
		e.ai[CLEAR] = world.time + CLEAR_WITHIN   # (seen through to the store: else, a walk away, the same work calls them back)
		_put_away(world, defs, e)
	elif not benched(world, e, goal):
		_bench(world, e, goal)


const CLEAR := "clear_pack"            # until when they are emptying their pack to make room for work
const CLEAR_WITHIN := 3 * 3600
const CLEAR_SCORE := 0.41              # ...above every chore it makes room for (a harvest 0.40), under a pressing need


static func tick_tail(world, e, t: Think) -> void:
	last_think = [t.best.name, t.usec, t.acted]   # for the profiler: what, choosing, acting (usec)
	# Nothing came of it (or it was instant): look again in a while, not every minute.
	e.ai["idle_until"] = world.time + IDLE_THINK if e.action == null else 0


# --- choosing ----------------------------------------------------------------------------

## 0.74 (speed): a think taken a part at a time, so one villager's think need not be one frame
## (10-50 ms on a loaded dev PC by day, 7-22 ms a person on the phone). `choose` is its parts run
## back to back (`think_step` until done); Sim.step_some (a bubble minute, Sim.Minute) and the
## away hour (Tiers.Hour) take them a part at a time inside that person's own turn, nothing else
## done in between, so every part reads the world just as the whole think would have. The parts
## are the old think's own lines in their old order (`_choose_*`), each scorer where it was; the
## household's wants (Priorities), when this hour's aren't worked out yet, a part at a time just
## before the line that asks for them (`work`, then held for that ask: Priorities.hold).
## What a part leaves for the next is kept on the Think: the options so far, the home, its stores
## and board, the wants.
class Think extends RefCounted:
	var e
	var part := 0            # the next of `_choose_part`'s parts
	var work = null          # Priorities.Work under way (the household's wants, a part at a time)
	var wants = null         # ...worked out, held for the ask at the next part's start
	var options: Array = []
	var broke := false       # in a break as the household's part began (choose's `if not e.in_break`)
	var housed := false      # ...and with a home (its `if home.size != Vector2i.ZERO`)
	var home := Rect2i()
	var store = null
	var stock: Array = []
	var light := false
	var board: Dictionary = {}
	var pri: Dictionary = {}
	var at: Dictionary = {}
	var daytime := false
	var pc := 0              # (tools: the Prof lap)
	var usec := 0            # the think's time so far (the profiler's)
	var acted := 0           # 0.74: its acting's (tick_act)
	var best: Dictionary = {}



static func choose(world, defs, e) -> Dictionary:
	var t := think_of(e)
	while not think_step(world, defs, t):
		pass
	return t.best


static func think_of(e) -> Think:
	var t := Think.new()
	t.e = e
	return t


## The next part of `t`'s think; true once it is done (`t.best`, the choice).
static func think_step(world, defs, t: Think) -> bool:
	var t0 := Time.get_ticks_usec()
	var done := _choose_part(world, defs, t)
	t.usec += Time.get_ticks_usec() - t0
	return done


## Which part comes next (for Sim's estimates of what each takes): the wants' parts as
## Priorities numbers them (100 + its part, as Tiers.Hour's were), the think's 400 + its part.
static func think_part(t: Think) -> int:
	return 100 + t.work.part if t.work != null else 400 + t.part


## 0.79 (costs079): the think's stages Features.off can take away (tools only).
const STAGE_FEATURE := {2: "think crafts", 3: "think crafts", 10: "think calls", 11: "think aim", 12: "think plantings", 13: "think plantings", 14: "think plantings", 15: "think plantings"}

static func _choose_part(world, defs, t: Think) -> bool:
	if t.work != null:   # the household's wants, a part at a time, at their moment (just before the ask)
		if Priorities.work_step(world, defs, t.work):
			t.wants = t.work
			t.work = null
		return false
	var p := t.part
	t.part = p + 1
	if not Features.off.is_empty() and Features.off.has(STAGE_FEATURE.get(p, "")):
		return false   # (0.79 costs079: tools only, a stage of the think taken away for the cost's measure)
	match p:
		0:
			_choose_needs(world, defs, t)
			if t.housed and t.e.id != world.pc:   # (the next part asks for the wants: worked out first, unless they are)
				t.work = Priorities.begin(world, defs, t.e)
		1:
			if t.wants != null:
				Priorities.hold(t.wants)   # (the ask is this part's first line: nothing between)
				t.wants = null
			_choose_wants(world, defs, t)
		2: _choose_crafts(world, defs, t)
		3: _choose_tools(world, defs, t)
		4: _choose_care(world, defs, t)
		5: _choose_preserve(world, defs, t)
		6: _choose_put_away(world, defs, t)
		7: _choose_farm(world, defs, t)
		8: _choose_animals(world, defs, t)
		9: _choose_build(world, defs, t)
		10: _choose_calls(world, defs, t)
		11: _choose_aim(world, defs, t)
		12, 13: _choose_land_ahead(world, defs, t, p - 12)
		14: _choose_land(world, defs, t)
		15: _choose_plantings(world, defs, t)
		_:
			_choose_best(world, defs, t)
			return true
	return false


## The think's first part: the needs, the calls on them (an offer, sleep, a raid, a sally, a
## band, a tithe, the watch, a sickbed, a promise, a friend, kindness, a trader's
## round), and at home the fire, the lamps, the stores and who is on what.
static func _choose_needs(world, defs, t: Think) -> void:
	var e = t.e
	var _pc := Prof.t()   # (tools: the think by part, Prof)
	var options: Array = t.options
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		var u := urgency(d, Needs.stage_of(defs, e, id), e.needs[id]) * float(d.get("ai_weight", 1.0))
		if u <= 0.0:
			if d.change.driver == "exposure" and e.ai.has("thaw"):
				e.ai.erase("thaw")   # 1.3.2 (cold_shelter): warm through again: on with the day
			continue
		match d.change.driver:
			"constant":
				options.append({"name": "satisfy", "need": id, "score": u})
			"awake":
				options.append({"name": "sleep", "score": u})
			"exposure":
				# Getting warm means going to bed by the hearth; once there, there's nothing more
				# to do for it, so a deadly thirst or hunger must win over lying still.
				var there: bool = e.pos == Places.warm_spot(world, defs, e, home_area(world, defs, e))
				options.append({"name": "warm", "score": maxf(0.66, u) if e.ai.has("thaw") else u * (0.5 if there else 1.0)})   # (1.3.2: let in out of the cold, they stay until warm through)
			"from_bonds":
				# 1.0 (belonging_lonely; the designer: "Villagers seek company only once lonely"): only in a
				# stage of the need (u is 0 above it), and then in earnest: COMPANY_LONELY, over a life's aim
				# and the least chores, under the household's wants; COMPANY_ISOLATED among the wants.
				if not e.in_break:
					options.append({"name": "company", "score": COMPANY_ISOLATED if d.stages.find(Needs.stage_of(defs, e, id)) >= 1 else COMPANY_LONELY})
					if benched(world, e, "company"):   # 1.6 (seek_company): nobody here to talk to: somebody a walk away (systems/company.gd)
						var call_on: Dictionary = Lazy.l("res://sim/systems/company.gd").lonely_option(world, defs, e, float(options[-1].score))
						if not call_on.is_empty():
							options.append(call_on)
	_pc = Prof.lap("choose needs", _pc)
	if not e.in_break and e.id != world.pc and Clock.daylight(world.time, defs.config.calendar) > 0.0:
		var offer := Offers.candidate(world, defs, e)   # 0.12: something to offer the player
		if not offer.is_empty():
			options.append({"name": "offer", "score": Offers.score(world, defs, e, offer)})   # 1.5 (teach_less)
	_pc = Prof.lap("choose offer", _pc)
	var rest := _awake_need(defs)
	if rest != "" and Clock.daylight(world.time, defs.config.calendar) == 0.0 and e.needs[rest] < 85.0:
		options.append({"name": "sleep", "score": 0.45})
	if e.ai.has("raid"):
		options.append({"name": "raid", "score": 1.5})
	if not world.fires.is_empty() and e.id != world.pc and e.tier == 1:   # 0.77: a building alight near: everyone turns out (systems/burning.gd)
		var ff: Dictionary = Lazy.l("res://sim/systems/burning.gd").npc_option(world, defs, e)
		if not ff.is_empty():
			options.append(ff)
	if e.id != world.pc and e.tier == 1 and not e.in_break:   # 0.66: a head out against a band they refused, or setting out (systems/sally.gd)
		var sally: Dictionary = Lazy.l(SALLY).npc_option(world, defs, e)
		if not sally.is_empty():
			options.append(sally)
	if e.id != world.pc and e.tier == 1 and not e.in_break:   # 0.87: a revenge band's razer in sight, or followed away from home (systems/bands.gd)
		var rv: Dictionary = Lazy.l("res://sim/systems/bands.gd").revenge_option(world, defs, e)
		if not rv.is_empty():
			options.append(rv)
	if e.id != world.pc and not e.in_break:   # 0.67: one of a band still gathering goes to its leader (systems/trip.gd)
		var muster: Dictionary = Lazy.l("res://sim/systems/trip.gd").muster_option(world, defs, e)
		if not muster.is_empty():
			options.append(muster)
	if e.ai.has("tithe") and e.id != world.pc:   # 0.69: a week's tithe carried to the protector's stores (systems/pacts.gd)
		var tithe: Dictionary = Lazy.l("res://sim/systems/pacts.gd").tithe_option(world, defs, e)
		if not tithe.is_empty():
			options.append(tithe)
	if e.ai.has("round") and e.id != world.pc:   # 0.85: a village's trader on their round (systems/rounds.gd)
		var rnd: Dictionary = Lazy.l("res://sim/systems/rounds.gd").option(world, defs, e)
		if not rnd.is_empty():
			options.append(rnd)
	if e.ai.has("escort") and e.id != world.pc:   # 1.6: hired to guard a load (systems/escort.gd)
		var guard: Dictionary = Lazy.l("res://sim/systems/escort.gd").option(world, e)
		if not guard.is_empty():
			options.append(guard)
	if e.ai.has("cure") and e.id != world.pc:   # 1.7: gone to be healed (systems/cure.gd)
		var cure: Dictionary = Lazy.l("res://sim/systems/cure.gd").option(world, defs, e)
		if not cure.is_empty():
			options.append(cure)
	if e.ai.has("lay") and e.id != world.pc:   # 1.6: a band's, out for a load on the road (systems/waylay.gd)
		var lay: Dictionary = Lazy.l("res://sim/systems/waylay.gd").option(e)
		if not lay.is_empty():
			options.append(lay)
	if e.ai.has("scout") and e.id != world.pc:   # 1.6: a band's, sent to look a village over (systems/scouts.gd)
		var sct: Dictionary = Lazy.l("res://sim/systems/scouts.gd").option(world, defs, e)
		if not sct.is_empty():
			options.append(sct)
	if e.ai.has("homeward") and world.time < int(e.ai.homeward) and not e.in_break:
		options.append({"name": "go_home", "score": Lazy.l(SALLY).HOME_SCORE})   # 0.66: back from a sally
	if e.ai.has("watch") and world.time < int(e.ai.watch) and not e.in_break:
		options.append({"name": "keep_watch", "score": 0.6})   # 0.50: a guard's night by the stores (systems/trouble.gd)
	if Disease.bedridden(defs, e):
		# 0.35 (the player's world: Corbin, bedridden with a chill in a break for rest, lay "warm" by
		# the hearth for six days without sleeping, collapsing every other day, until it killed
		# him): to bed means asleep when tired, not lying awake.
		var tired: bool = rest != "" and e.needs[rest] < 85.0
		# Above a need's first stage (0.35-0.42), below its second (0.55+): too sick to work, not
		# too sick to eat when weak from hunger (Corbin lay starving beside 211 roots).
		options.append({"name": "sleep" if tired else "warm", "score": 0.52 if tired else 0.5})  # too sick to work: to bed by the hearth  # above any need: the raid is their answer to hunger
	_pc = Prof.lap("choose raid,watch,bedridden", _pc)
	t.broke = e.in_break
	if not e.in_break:
		var c = e.ai.get("commit")
		if c != null:
			if (Requests.lesson_over(world, c) if String(c.get("kind", "")) == "teach" else world.time >= int(c.until)):
				_commitment_done(world, defs, e, c)
			else:
				options.append({"name": c.kind, "score": 0.55})
		if e.id != world.pc and Kindness.calling(world, e) and not bool(e.ai.calling.met):
			options.append({"name": "calling", "score": 0.5})  # 0.17: a friend on their way to see the player
		if e.ai.has("seeing") and Clock.daylight(world.time, defs.config.calendar) > 0.0:   # 1.6 (systems/company.gd): on their way to see somebody
			var seeing: Dictionary = Lazy.l("res://sim/systems/company.gd").option(world, defs, e)
			if not seeing.is_empty():
				options.append(seeing)
		if e.id != world.pc and e.tier == 1:
			var kh: Dictionary = Kindness.to_help(world, defs, e)
			if not kh.is_empty():   # 0.17: someone near is going short and they can spare it (1.0, help_by_need: by how badly they need it)
				options.append({"name": "kindness", "score": Kindness.help_score(float(kh.u), Lazy.l("res://sim/systems/wishes.gd").wants_love(defs, e))})
		if e.ai.has("trader"):  # slice 7: a trader's round: on by day, sleep first by night, idling where they stay
			# 0.60: a partner waiting at home notices them come back whatever the trader is doing:
			# a lazy trader's idling (0.05 + LAZY_IDLE x ...) outbids the round's 0.06 while staying,
			# so Far.act (and its _wait_on) never ran and she waited out the whole wait_hours.
			Far._wait_on(world, defs, e)
			options.append({"name": "trader", "score": Far.urge(world, defs, e)})
		var home := home_area(world, defs, e)
		t.home = home
		if home.size != Vector2i.ZERO:
			t.housed = true
			_pc = Prof.lap("choose commit,calling,kindness,trader", _pc)
			var fire = _home_fire(world, defs, home)
			if fire != null and e.ai.has("follow"):
				# 0.83.2: on the band's free time far from home, home's hearth is nobody's to keep (it won
				# out over sleep at 0.65 on a cold night, and AI.act kept them in: tending nothing all night)
				var fg: Rect2i = Lazy.l(ORDERS).free_ground(world, e)
				if fg.size != Vector2i.ZERO and not fg.grow(2).has_point(Vector2i(int(fire.pos[0]), int(fire.pos[1]))):
					fire = null
			if fire != null and Fire.hours_left(defs, fire) < FIRE_LOW_HOURS:
				# 0.37 (playtest: three housemates "ENDLESSLY TOP UP THE GODDAMN CAMPFIRE"): out
				# soon in the cold comes first after survival; nearly out, or cold, soon after;
				# merely low is a chore for one of them, below the household's priorities.
				var left: float = Fire.hours_left(defs, fire)
				var cold: bool = Needs.felt_temperature(world, defs, e) < 16.0 or Clock.season(world.time, defs.config.calendar) == "winter"
				var fs: float = 0.65 if cold and left < 4.0 else (0.4 if cold or left < 4.0 else 0.22)
				# 1.3 (fire_whole_village; playtest: "The entire village is seeing to the fire of one
				# home, seems weird"): the hearths are seen to by as many as there are low ones, up to
				# TENDERS_MOST, and only with wood to put on; with none at home, WOOD_RUNNERS of them
				# go for it at the hearth's urgency (the household's wood run) and the rest get on.
				var hg := _household_goals(world, e)
				if _wood_for_fire(world, defs, e, home, fire):
					var tenders := int(hg.get("tend_fire", 0))
					if tenders < mini(TENDERS_MOST, _low_fires(world, defs, home)) and (fs > 0.22 or tenders == 0):
						options.append({"name": "tend_fire", "score": fs})
				elif int(hg.get("stock_firewood", 0)) < WOOD_RUNNERS and not woods_unsafe(world, defs):
					options.append({"name": "stock_firewood", "score": fs})
			# 0.50.3 (playtest: "villagers aren't refilling standing torches with firewood"): a lamp
			# out or low, a chore below the hearth's (0.22) and every want, for one of them at a
			# time, with wood only the woodpile can spare. 0.72.1: from dusk to dawn, a log a
			# torch a night, while the stores hold the hearths' wood (Places.lamps_to_keep).
			_pc = Prof.lap("choose fire", _pc)
			var lamp = Places.lamp_to_keep(world, defs, home) if e.id != world.pc else null
			if lamp != null and not _someone_at(world, e, home, "tend_lamp") \
					and Priorities.lamp_wood(world, defs, e) and (_lamp_fuel_count(defs, e.inventory, lamp) > 0 or Places.lamp_store(world, defs, e, home, lamp) != null):
				var out_l: bool = float(lamp.get("fuel", 0.0)) <= 0.0
				var lamp_s: float = LAMP_OUT_SCORE if out_l else LAMP_SCORE
				if Clock.daylight(world.time, defs.config.calendar) == 0.0:
					lamp_s = LAMP_DARK_SCORE
					for o in options:
						if String(o.name) == "tend_fire":
							lamp_s = minf(lamp_s, float(o.score) - 0.01)   # the hearth first
				options.append({"name": "tend_lamp", "score": lamp_s})
			# 0.98 (oak_lantern): an oaksinger wakes a glow-lantern of home that would go dark before dawn,
			# as the torches are kept (Oaksong.lantern_to_wake; one of the household at a time)
			# (1.5, village_lights: or a caster with Glimmer or Hearthglow casts into it)
			if (e.skills.has(OAK_SKILL) or not e.spells.is_empty()) and not _someone_at(world, e, home, "wake_lantern") and Lazy.l(LIGHTS).to_wake(world, defs, e, home) != null:
				options.append({"name": "wake_lantern", "score": LAMP_DARK_SCORE if Clock.daylight(world.time, defs.config.calendar) == 0.0 else LAMP_OUT_SCORE})
			_pc = Prof.lap("choose lamp", _pc)
			var store = _home_store(world, defs, e, home)
			var stock: Array = Places.stock_from(world, defs, home, store) if store != null else []   # 0.58: what every store at home holds (the armoury's spears, the forge's iron)
			var light: bool = Clock.daylight(world.time, defs.config.calendar) > 0.0
			var board: Dictionary = Claims.board(world, defs, e)   # 0.43: who is on what (systems/claims.gd)
			# 0.37: the household's priorities (systems/priorities.gd): what the months ahead
			# call for, above the day's chores, scaled by how far short they are.
			_pc = Prof.lap("choose store,board", _pc)
			t.store = store
			t.stock = stock
			t.light = light
			t.board = board
	t.pc = _pc


## The household's wants (Priorities: worked out in the parts before, held for this ask) and the
## options they make: food, fuel, water, a plan's materials, buildings, the Keep, arms.
static func _choose_wants(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var home: Rect2i = t.home
	var store = t.store
	var stock: Array = t.stock
	var light: bool = t.light
	var board: Dictionary = t.board
	if not t.broke:
		if t.housed:
			var pri: Dictionary = Priorities.of(world, defs, e) if e.id != world.pc else {}
			# Shared out: each housemate already at a want makes it count for less to the next
			# (DIVIDE), so a household spreads over food, fuel, water and building, not all
			# of them at the one most pressing.
			_pc = Prof.lap("choose priorities", _pc)
			var at := _household_goals(world, e) if not pri.is_empty() else {}
			# 0.50 (systems/strain.gd): the household knows its land is strained: tend it (by day,
			# shared out like the wants: a second hand at it counts for less)
			_pc = Prof.lap("choose household_goals", _pc)
			var rite_sev: float = Lazy.l("res://sim/systems/strain.gd").rite_wanted(world, defs, e) if light and e.id != world.pc else 0.0
			if rite_sev > 0.0:
				options.append({"name": "rite", "score": RITE_SCORE + RITE_PER_SEVERITY * rite_sev - DIVIDE * int(_household_goals(world, e).get("rite", 0))})
			_pc = Prof.lap("choose rite", _pc)
			# 0.64 (systems/enchant.gd): an enchantment the household wants laid (guarding gear with
			# wolves about, a winter's weave, a tool), by one who knows it; shared out like the wants
			var ench: Dictionary = Lazy.l("res://sim/systems/enchant.gd").job(world, defs, e) if light and not e.spells.is_empty() and e.id != world.pc else {}
			if not ench.is_empty():
				options.append({"name": "enchant", "job": ench, "score": float(ench.score) - DIVIDE * int(_household_goals(world, e).get("enchant", 0))})
			if light and pri.has("food"):   # (1.0, systems/surplus.gd: x how hard the household still works at food, 1 until it is past enough)
				# 1.6 (systems/hands.gd): as many as the gap calls for, the best at it first, and nobody where there is none
				if Lazy.l(HANDS).goes(world, defs, e, pri.food) and Lazy.l(SURPLUS).works_at_food(world, defs, e):   # 1.0 (systems/surplus.gd): past enough, on fewer hours the more there is
					options.append({"name": "gather_food", "score": maxf(HANDS_LEAST, 0.3 + 0.12 * float(pri.food.u) - DIVIDE * int(at.get("gather_food", 0)))})
			elif light and store != null and Places.food_at(world, defs, home_area(world, defs, e)) < STORE_LOW_PORTIONS and Lazy.l(HANDS).to_be_had(world, defs, e):   # 0.38: every store at home
				options.append({"name": "gather_food", "score": 0.3})
			if light and pri.has("fuel"):
				options.append({"name": "stock_firewood", "score": 0.29 + 0.1 * float(pri.fuel.u) - DIVIDE * int(at.get("stock_firewood", 0))})
			if light and pri.has("water"):
				options.append({"name": "stock_water", "item": String(pri.water.item), "score": 0.27 + 0.05 * float(pri.water.u) - DIVIDE * int(at.get("stock_water", 0))})
			if light and pri.has("game") and int(at.get(HUNT_CHORE_GOAL, 0)) == 0 and Lazy.l(HUNT_CHORE).refusal(world, defs, e) == "" and Lazy.l(HUNT_CHORE).still(world, defs, e, home, int(pri.game.target)):
				options.append({"name": HUNT_CHORE_GOAL, "target": int(pri.game.target), "score": Lazy.l(HUNT_CHORE).SCORE})   # 0.86: game loose at home, one hunter (systems/hunt_chore.gd)
			_pc = Prof.lap("choose food,fuel,water", _pc)
			if light and pri.has("plan"):
				# 0.45 (playtest: "Villagers don't seem to bring resources to building plans... just
				# make sure they're capable of doing it"): the first material still short that this
				# one can bring (carried, in any store at home, or to be had from the land in this
				# season with what they carry), and not already in enough hands.
				var spl = Building.get_plan(world, int(pri.plan.plan))
				var miss: Dictionary = Building.missing(defs, spl) if spl != null else {}
				for sitem in pri.plan.get("items", [pri.plan.item]):
					var short: int = int(miss.get(String(sitem), 0))
					var skey := "supply:%d:%s" % [int(pri.plan.plan), String(sitem)]
					if short <= 0 or not can_supply(world, defs, e, String(sitem), home):
						continue
					# 0.86 (the stone chain): some of it already in hand is a short job: brought before another chore
					var carrying: bool = Inventory.count(e.inventory, String(sitem)) > 0
					var in_hand := CARRIED_SUPPLY if carrying else 0.0
					if Claims.full(board, skey, Claims.gather_hours(defs, String(sitem), short), Claims.SUPPLY_HANDS):
						# 0.98 (pole_loop): one supplier a plan and item; another with some in hand
						# brings what they carry, no claim and no more taken (`only_carried`)
						if carrying:
							options.append({"name": "supply_plan", "plan": int(pri.plan.plan), "item": String(sitem), "only_carried": true, "score": 0.3 + 0.1 * float(pri.plan.u) + in_hand - DIVIDE * int(at.get("supply_plan", 0))})
							break
						continue
					options.append({"name": "supply_plan", "plan": int(pri.plan.plan), "item": String(sitem), "score": 0.3 + 0.1 * float(pri.plan.u) + in_hand - DIVIDE * int(at.get("supply_plan", 0)), "claim": skey})
					break
			if light and pri.has("lights") and int(at.get("plan_build", 0)) == 0:   # 1.5 (systems/village_lights.gd)
				options.append({"name": "plan_build", "type": String(pri.lights.type), "score": 0.295})
			if light and pri.has("fields") and int(at.get("plan_build", 0)) == 0:
				options.append({"name": "plan_build", "type": "field", "score": 0.3})
			if light and pri.has("beds") and int(at.get("plan_build", 0)) == 0:
				options.append({"name": "plan_build", "type": String(pri.beds.type), "score": 0.31})
			if light and pri.has("pen") and not pri.has("beds") and int(at.get("plan_build", 0)) == 0:
				options.append({"name": "plan_build", "type": String(pri.pen.type), "score": 0.25 + 0.1 * float(pri.pen.u)})   # 0.57: more room for the animals (systems/pens.gd)
			if light and pri.has("nest") and not pri.has("beds") and int(at.get("plan_build", 0)) == 0:
				options.append({"name": "plan_build", "type": String(pri.nest.type), "score": 0.3})   # 0.38 playtest: a nest beside the pen
			if light and pri.has("building") and int(at.get("plan_build", 0)) == 0 and Lazy.l("res://sim/systems/plans.gd").place_refusal(defs, e, String(pri.building.type)) == "":
				if pri.building.has("on"):   # 0.46: a hut raised to a stone house where it stands (systems/upgrades.gd)
					var raise_s = Lazy.l("res://sim/systems/upgrades.gd").structure(world, int(pri.building.on))
					if Lazy.l("res://sim/systems/upgrades.gd").refusal(world, defs, e, raise_s) == "":
						options.append({"name": "plan_build", "type": String(pri.building.type), "on": int(pri.building.on), "score": Lazy.l("res://sim/systems/upgrades.gd").LAY_SCORE})   # (laying it out is a moment: what follows is the plan's supply and build, as any)
				else:
					options.append({"name": "plan_build", "type": String(pri.building.type), "score": 0.3})   # 0.40: a storehouse, a granary... (systems/buildings.gd): one who knows the plan lays it out
			if pri.has("keep") and Priorities.KEEP in e.spells and Priorities.can_keep(e) and int(at.get("keep_store", 0)) == 0 and not Lazy.l("res://sim/systems/strain.gd").holds_back(world, defs, e):
				options.append({"name": "keep_store", "store": int(pri.keep.get("store", -1)), "score": 0.4})   # a moment's casting that saves the store's food (0.43: the store with food going off)
			options.append_array(Lazy.l("res://sim/systems/doings.gd").options(world, defs, e, light))   # 1.6: the snares to go round, a spell somebody needs
			_pc = Prof.lap("choose plans,keep", _pc)
			var arm_want: Dictionary = Lazy.l("res://sim/systems/arms.gd").want(defs, e, stock, Clock.season(world.time, defs.config.calendar)) if light and pri.has("arms") else {}
			if not arm_want.is_empty() and String(arm_want.get("pid", "")) != "" and not Lazy.l(OAK).tree_to_hand(world, defs, e, String(arm_want.pid)):
				arm_want = {}   # 0.95: a sung weapon with no living tree about home: not a want they can act on (no idling on it)
			if not arm_want.is_empty():
				# 0.41: with the wolves about this very season, a spear comes before winter clothes
				# and the food round (0.40's new wants had pushed it back two days and more).
				var armed: bool = bool(arm_want.lesser)   # 0.41: armed, but nimble with no sling: a lesser want (0.42: or a shield, a bow, the store's better weapon or cap)
				var arm_s: float = 0.24 if armed else (0.41 if Priorities._wolf_season(defs, Clock.season(world.time, defs.config.calendar)) else 0.37)
				if not armed and Lazy.l(STRIKE).expected_for(world, e):
					arm_s = Lazy.l(STRIKE).ARM_SCORE   # 0.67: a band expected: the unarmed take up arms first
				options.append({"name": "arm", "score": arm_s})
			elif light and pri.has("arms"):   # 0.89: armed as they want, a healing draught from the stores to carry (beyond the winter's reserve)
				var dw: String = Lazy.l("res://sim/systems/remedies.gd").draught_want(world, defs, e, stock)
				if dw != "":
					options.append({"name": "arm", "score": 0.24, "take": dw})
			if light and Lazy.l(STRIKE).expected_for(world, e) and Lazy.l(STRIKE).unarmed(defs, e) and Lazy.l(STRIKE).store_weapon(defs, stock) != "":
				options.append({"name": "arm", "score": Lazy.l(STRIKE).TAKE_UP_SCORE, "take": Lazy.l(STRIKE).store_weapon(defs, stock)})   # 0.67: what the stores hold, now
			_pc = Prof.lap("choose arms", _pc)
			t.pri = pri
			t.at = at
	t.pc = _pc


## The household's crafts: clothes, textiles, hides, hemp, writing, fescue, the cart.
static func _choose_crafts(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var light: bool = t.light
	var pri: Dictionary = t.pri
	var at: Dictionary = t.at
	if not t.broke:
		if t.housed:
			if light and wants_clothes(world, defs, e) and clothing_process(defs, e, world) != "":
				# Above gathering food (0.3): a day's work once, and the cold kills faster.
				var cold_months: bool = Clock.season(world.time, defs.config.calendar) in ["autumn", "winter"]
				options.append({"name": "stock_clothes", "score": 0.38 if cold_months else 0.31})   # 0.37: before winter, above the store's wants
			if light and pri.has("clothes"):   # 0.54: spinning, weaving and sewing for the household (systems/textiles.gd)
				var Tex = Lazy.l("res://sim/systems/textiles.gd")
				var cj: Dictionary = Tex.job(world, defs, e, pri)
				if not cj.is_empty():
					options.append({"name": Tex.GOAL, "job": cj, "score": Tex.score(pri) - DIVIDE * int(at.get(Tex.GOAL, 0))})
			if light and pri.has("home_craft"):   # 0.61: pelts in the stores stitched into a hide (systems/home_crafts.gd)
				var HC = Lazy.l("res://sim/systems/home_crafts.gd")
				var hj: Dictionary = HC.job(world, defs, e, pri)
				if not hj.is_empty():
					options.append({"name": HC.GOAL, "job": hj, "score": HC.score(pri) - DIVIDE * int(at.get(HC.GOAL, 0))})
				# 1.5 (smelter_heat): the smelter fed before it runs low, by one of them, while there is smelting to do
				var Heat = Lazy.l("res://sim/systems/smelter_heat.gd")
				var hhome := home_area(world, defs, e)
				if Heat.to_feed(world, defs, e, hhome, pri) != null and not _someone_at(world, e, hhome, Heat.GOAL):
					options.append({"name": Heat.GOAL, "score": HC.score(pri) + Heat.SCORE_OVER})
			if not e.in_break and Lazy.l(TAILORING).has_pending(defs, e):   # 1.6: made for somebody and still in the pack: theirs before anything else is begun
				options.append({"name": Lazy.l(TAILORING).GOAL, "job": Lazy.l(TAILORING).job_for(world, defs, e, {}), "score": Lazy.l(TAILORING).DELIVER})
			elif light and pri.has("garments"):   # 0.74: the better clothes made for the household, the coldest first (systems/tailoring.gd)
				var Tai = Lazy.l(TAILORING)
				var tj: Dictionary = Tai.job(world, defs, e, pri)
				if not tj.is_empty():
					options.append({"name": Tai.GOAL, "job": tj, "score": Tai.score(pri) - DIVIDE * int(at.get(Tai.GOAL, 0))})
			if light and pri.has("hemp"):   # 0.68: hemp laid in the water to ret, or lifted out (systems/hemp.gd)
				var Hemp = Lazy.l("res://sim/systems/hemp.gd")
				var rj: Dictionary = Hemp.job(world, defs, e, pri)
				if not rj.is_empty():
					options.append({"name": Hemp.GOAL, "job": rj, "score": Hemp.score(pri) - DIVIDE * int(at.get(Hemp.GOAL, 0))})
			if light and pri.has("write"):   # 0.68: a scribe writes a plan of what they know (systems/calligraphy.gd)
				var Cal = Lazy.l("res://sim/systems/calligraphy.gd")
				var wj: Dictionary = Cal.job(world, defs, e, pri)
				if not wj.is_empty():
					options.append({"name": Cal.GOAL, "job": wj, "score": Cal.SCORE})
			if light and pri.has("dyes"):   # 1.3: dye plants gathered for a household with a dye vat (systems/dyes.gd)
				var Dy = Lazy.l("res://sim/systems/dyes.gd")
				var dyj: Dictionary = Dy.job(world, defs, e, pri)
				if not dyj.is_empty():
					options.append({"name": Dy.GOAL, "job": dyj, "score": Dy.SCORE - DIVIDE * int(at.get(Dy.GOAL, 0))})
			if light and pri.has("maps"):   # 1.3: the cartographer writes maps and posts them on the watchtower (systems/cartography.gd)
				var Ca = Lazy.l("res://sim/systems/cartography.gd")
				var caj: Dictionary = Ca.job(world, defs, e, pri)
				if not caj.is_empty():
					options.append({"name": Ca.GOAL, "job": caj, "score": Ca.SCORE})
			if light and pri.has("sward"):   # 0.68: fescue sown in the household's pens for the herd's hay (systems/sward.gd)
				var SW = Lazy.l("res://sim/systems/sward.gd")
				var swj: Dictionary = SW.job(world, defs, e, pri)
				if not swj.is_empty():
					options.append({"name": SW.GOAL, "job": swj, "score": SW.score(pri) - DIVIDE * int(at.get(SW.GOAL, 0))})
			if light and pri.has("cart"):   # 0.65: a household that hauls a lot makes its handcart (systems/carts.gd)
				var cj: Dictionary = Carts.job(world, defs, e, pri)
				if not cj.is_empty():
					options.append({"name": Carts.GOAL, "job": cj, "score": Carts.score_for(defs, e, pri) - DIVIDE * int(at.get(Carts.GOAL, 0))})   # 0.80.1: a cart begun keeps its maker
			_pc = Prof.lap("choose clothes,textiles", _pc)
	t.pc = _pc


## Tools the household's work wants, and the smith's iron gear.
static func _choose_tools(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var home: Rect2i = t.home
	var store = t.store
	var light: bool = t.light
	var pri: Dictionary = t.pri
	var at: Dictionary = t.at
	if not t.broke:
		if t.housed:
			var tool_wants = Tools.wants(world, defs, Places.home_id(world, e), Priorities.members(world, Places.home_id(world, e))) if light and pri.has("tools") else []
			var tool_job := Tools.job(world, defs, e, home, store, "need", null, tool_wants) if not tool_wants.is_empty() else ""
			if tool_job != "":
				# Slice 6: a smith with a forge at home makes the settlement's axe, once: below
				# the store's food and fuel, above a plan. 0.54.2 (systems/tools.gd): any tool the
				# household's work wants and it hasn't got (a stone one from the land; the iron
				# one at a forge where the work can't be done without it), shared out.
				options.append({"name": "make_tool", "score": Tools.job_score(defs, tool_job, Tools.score(pri.tools)) - DIVIDE * int(at.get("make_tool", 0))})   # (0.96: a forged one is the smith's trade)
			elif not tool_wants.is_empty() and Tools.job(world, defs, e, home, store, "upgrade", null, tool_wants) != "":
				options.append({"name": "make_tool", "score": Tools.SCORE_UPGRADE})   # 0.54.2: an iron axe or pickaxe for the stone one
			elif light and Smithing.arms_job(world, defs, e, home, store) != "":
				options.append({"name": "smith", "score": 0.3})   # 0.42: iron gear for the household, from the store's iron
			elif not tool_wants.is_empty() and Tools.job(world, defs, e, home, store, "better", null, tool_wants) != "":
				options.append({"name": "make_tool", "score": Tools.SCORE_FORGE})   # 0.54.2: an iron one for the stone one (0.96: the smith's trade, SCORE_FORGE: SCORE_BETTER's 0.2 was never reached in a busy village)
			_pc = Prof.lap("choose tools,smith", _pc)
	t.pc = _pc


## A remedy, a thing taken apart for parts (0.79: warmer clothes from the store are put on as they wake).
static func _choose_care(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var home: Rect2i = t.home
	var store = t.store
	var light: bool = t.light
	if not t.broke:
		if t.housed:
			# (0.28-0.78: `dress`, warmer clothes from the store, was weighed here every think; 0.79,
			# cheaper warmth: they dress for the season once a day as they wake, Clothes.wake)
			if e.id != world.pc:   # 0.46: a dose for a sick or hurt housemate, a remedy to brew for one or for the shelf (systems/remedies.gd)
				var Rem = Lazy.l("res://sim/systems/remedies.gd")
				var rj: Dictionary = Rem.job(world, defs, e)
				if not rj.is_empty() and (light or String(rj.kind) != "brew"):
					var dose_s: float = Rem.SCORE_DOSE
					if String(rj.kind) != "brew" and world.entities.has(int(rj.patient)):   # 1.0 (help_by_need): a dose for one who may die comes before every chore
						dose_s = maxf(dose_s, Kindness.help_score(Lazy.l("res://sim/systems/sight.gd").worst_of(world, defs, world.entities[int(rj.patient)])))
					options.append({"name": "remedy", "job": rj, "score": dose_s if String(rj.kind) != "brew" else (Rem.SCORE_BREW if int(rj.patient) >= 0 else (Rem.SCORE_VIAL if rj.has("vial") else Rem.SCORE_STOCK))})
				var tj: Dictionary = Lazy.l("res://sim/systems/unmake.gd").job(world, defs, e) if light else {}
				if not tj.is_empty():   # 0.46: a spare thing at home taken apart for parts the household is short of (systems/unmake.gd)
					options.append({"name": "take_apart", "job": tj, "score": Lazy.l("res://sim/systems/unmake.gd").SCORE})
			_pc = Prof.lap("choose remedy,take_apart", _pc)
	t.pc = _pc


## Laying by what won't keep.
static func _choose_preserve(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var home: Rect2i = t.home
	var store = t.store
	var light: bool = t.light
	var at: Dictionary = t.at
	if not t.broke:
		if t.housed:
			var pjob: Dictionary = Preserve.job(world, defs, e, home, store)
			if not pjob.is_empty() and (light or float(pjob.press) > 0.0):
				# 0.28: food that won't keep, and a rack to dry it on: just above gathering more (0.3).
				# 0.72.1 (the playtest's save: milk rotting at home while cheese was made of some
				# of it): more pressing as the spare nears turning, by night too, shared out like
				# the wants (a second hand at it adds less).
				var pboost: float = maxf(0.0, Preserve.PRESS_SCORE * float(pjob.press) - DIVIDE * int(at.get("preserve", 0)))
				if Lazy.l(SURPLUS).makes_trade_good(defs, pjob) or Lazy.l(SURPLUS).works_at_food(world, defs, e):   # 1.0 (systems/surplus.gd): past enough, laid by on fewer hours, none at the full surplus; a trade good (cheese) made regardless
					options.append({"name": "preserve", "score": PRESERVE_SCORE + pboost})
			# 0.84 (folk): the day's meals at the home fire (grain into porridge), shared out like the wants
			if light and not Preserve.meal_job(world, defs, e, home, store, e.tier != 1).is_empty():
				options.append({"name": "cook_meal", "score": MEAL_SCORE - DIVIDE * int(at.get("cook_meal", 0))})
			_pc = Prof.lap("choose preserve", _pc)
	t.pc = _pc


## Putting the pack away.
static func _choose_put_away(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var home: Rect2i = t.home
	var store = t.store
	var light: bool = t.light
	if not t.broke:
		if t.housed:
			if e.ai.has(CLEAR):   # 1.6.2 (make_room)
				if world.time < int(e.ai[CLEAR]) and _can_put_away(world, defs, e, home):
					options.append({"name": "put_away", "score": CLEAR_SCORE})
				else:
					e.ai.erase(CLEAR)
			if store != null and ((_food_carried(defs, e) > PACK_FOOD or _fuel_run(world, defs, e) or _heavy(defs, e)) and not Lazy.l("res://sim/systems/practice.gd").fills(world, defs, e) or _spare_gear(defs, e) or _remedies_carried(defs, e) or not Tools.spares(defs, e).is_empty() or _home_made(defs, e) or Carts.due_back(world, defs, e) or Lazy.l("res://sim/systems/cattle.gd").carrying(e) or _spare_lights(defs, e)) and _can_put_away(world, defs, e, home):
				options.append({"name": "put_away", "score": PUT_AWAY_SCORE + PUT_SPOILING * _going_off(world, defs, e)})   # 0.72.1: sooner as what won't keep goes off in the pack
			if light:  # slice 4: the fields at home: harvest a ripe crop (0.4), sow in season (0.33), tend (0.31)
				_pc = Prof.lap("choose put_away", _pc)
	t.pc = _pc


## The fields at home.
static func _choose_farm(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var home: Rect2i = t.home
	var store = t.store
	var light: bool = t.light
	var board: Dictionary = t.board
	if not t.broke:
		if t.housed:
			if light:
				var farm := Farming.next_job(world, defs, e, home, store, board)
				if not farm.is_empty():
					options.append({"name": "farm", "job": farm, "score": farm.score})
	t.pc = _pc


## The animals kept at home.
static func _choose_animals(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var home: Rect2i = t.home
	var store = t.store
	var light: bool = t.light
	var board: Dictionary = t.board
	if not t.broke:
		if t.housed:
			if light:  # slice 5: the animals kept at home: feed a hungry one (0.34), take today's milk and eggs (0.32), hay for winter (0.29)
				var tend := Livestock.next_job(world, defs, e, home, store, board)
				if not tend.is_empty():
					options.append({"name": "tend_animals", "job": tend, "score": tend.score})
	t.pc = _pc


## The household's dead laid to rest, a plan at home to build.
static func _choose_build(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var home: Rect2i = t.home
	var board: Dictionary = t.board
	if not t.broke:
		if t.housed:
			var grave = Lazy.l("res://sim/systems/graves.gd").chore_plan(world, defs, home, board)
			if grave != null:   # 0.45: the household's dead, laid to rest in the burial ground (a chore: systems/graves.gd)
				options.append({"name": "build", "plan": grave.id, "score": Lazy.l("res://sim/systems/graves.gd").BURY_SCORE, "claim": "plan:%d" % int(grave.id)})
			for pl in world.plans:
				# 0.43: a plan with as many hands as its hours left take (a stone house welcomes
				# the household; its last hour takes one) is left to them.
				# Playtest: "if we're building a stone hut that takes 60 hours, everyone should chip
				# in": a long one short of hands pulls harder (Claims.LONG_PULL), above the day's
				# chores and a want not yet pressing, below feeding the animals and a pressing want.
				var bkey := "plan:%d" % int(pl.id)
				var left := Building.hours_left(defs, pl)
				if Building.of_home(world, pl, home) and Building.missing(defs, pl).is_empty() and not Claims.full(board, bkey, left) and not pl.has("proj") \
						and Lazy.l("res://sim/systems/bridges.gd").workable(world, defs, pl) \
						and Building.season_refusal(world, defs, String(pl.type)) == "":   # 0.44: laid for home (a bridge past its edge), and reachable (0.54: a planting in its season)
					options.append({"name": "build", "plan": pl.id, "score": 0.29 + (Claims.LONG_PULL if left > Claims.SHORT_HOURS else 0.0), "claim": bkey})   # 0.37: raising the home, above a chore
					break
			if t.light and e.id != world.pc and not _beaten(world, e, options, Lazy.l(PROJECTS).SCORE):   # 1.0 (systems/projects.gd): the village's project, below every chore (not worked out when an option already beats it: the same choice)
				var pj: Dictionary = Lazy.l(PROJECTS).option(world, defs, e, home, board)
				if not pj.is_empty():
					options.append(pj)
			_pc = Prof.lap("choose farm,animals,graves,build", _pc)
	t.pc = _pc


## A prayer's call, a feast, a chore asked; an employer's task, an employee's, a teacher sought,
## a share of the work.
static func _choose_calls(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var home: Rect2i = t.home
	var store = t.store
	var board: Dictionary = t.board
	if not t.broke:
		if t.housed:
			if e.ai.has("pray_call"):   # 0.60: the day of prayer's call (systems/worship.gd): above the wants and a feast, below a pressing need
				var wo: Dictionary = Lazy.l("res://sim/systems/worship.gd").option(world, defs, e)
				if not wo.is_empty():
					options.append(wo)
			if e.id != world.pc and Lazy.l("res://sim/systems/comfort.gd").due(world, defs, e):
				# 0.39: an evening feast when someone at home wants for more and food is plentiful
				# (systems/comfort.gd): above the household's wants, below a pressing need.
				options.append({"name": "feast", "score": Lazy.l("res://sim/systems/comfort.gd").AI_SCORE})
				if not Lazy.l("res://sim/systems/comfort.gd").household_due(world, defs, Places.home_id(world, e)) and not Lazy.l("res://sim/systems/comfort.gd").holds_own(world, defs, e, Places.home_id(world, e)):   # 1.6: for the company of it
					options[-1].merge({"need": "belonging", "src": "feast_for_company"})
			if e.ai.has("asked"):   # 0.43: a chore the player asked them to see to (systems/chore_list.gd)
				var asked: Dictionary = Lazy.l("res://sim/systems/chore_list.gd").asked_option(world, defs, e, options, home, store, board)
				if not asked.is_empty():
					options.append(asked)
		var daytime: bool = Clock.daylight(world.time, defs.config.calendar) > 0.0
		# An employer gives their (NPC) employees a task each day, if they can pay the wage
		# and still keep their own household's store at its target.
		_pc = Prof.lap("choose feast,asked", _pc)
		if daytime and not e.offers_work.is_empty() and _can_afford_help(world, defs, e):
			for b in Social.bonds_of(world, e.id, "employer"):
				if b.a == e.id and b.b != world.pc and not b.state.has("task") and world.time >= int(b.state.get("next_task", 0)):
					options.append({"name": "assign", "bond": b.id, "score": 0.3})
					break
		# An employee works their task: an obligation, weighed by how they feel about the employer.
		var emp := Requests.employment(world, e)
		if daytime and not emp.is_empty() and emp[0].state.has("task"):
			var keen: float = Social.honour_chance(world, e.id, emp[1].id)
			options.append({"name": "job", "score": 0.2 + 0.25 * keen})
		# 0.37: with nothing pressing, a villager works toward their life's aim (Purpose): a
		# skill to master is practised at what the land near home gives for it.
		if daytime and e.id != world.pc:   # 0.41: an aim of a spell sends them to find a caster
			var seek = Lazy.l("res://sim/systems/traits.gd").teacher_to_seek(world, defs, e)
			if seek != null:
				options.append({"name": "seek_teacher", "target": int(seek.id), "score": 0.5 if e.ai.has("seek_magic") else 0.21})   # (1.3.2: Traits.ERRAND_SCORE once on the way)
			var paid = Lazy.l(SURPLUS).seeking(world, e) if e.ai.has("seek_lesson") else null
			if paid != null:   # 1.0 (systems/surplus.gd): sent by a household past enough to a teacher, the lesson paid from its stores
				options.append({"name": "seek_teacher", "target": int(paid.id), "paid": true, "score": Lazy.l(SURPLUS).seek_score(world, defs, e)})
		_pc = Prof.lap("choose assign,job,seek_teacher", _pc)
		t.daytime = daytime
	t.pc = _pc


## A life's aim or a leaning, drill, the woods cleared, a ford broken up.
static func _choose_aim(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var daytime: bool = t.daytime
	if not t.broke:
		if daytime and e.id != world.pc:
			# 0.50 (systems/share.gd): thought idle at home, or asked to do their share: they find
			# work for the household, above an aim and the lazy's idling. 1.6 (systems/hands.gd,
			# longing.gd): food for the store when the gap calls on them, else their own craft for it,
			# else food if there is any to be had
			var asked: bool = Work.Share.wanted(world, e)
			var called: bool = asked and t.pri.has("food") and Lazy.l(HANDS).goes(world, defs, e, t.pri.food)
			if called and Lazy.l(SURPLUS).works_at_food(world, defs, e):
				options.append({"name": "gather_food", "score": SHARE_SCORE})
			# 1.6 (systems/longing.gd): what they want for themselves
			var own: Dictionary = Lazy.l(LONGING).option(world, defs, e, true, func(s: float) -> bool: return _beaten(world, e, options, s), SHARE_SCORE if asked and not called else 0.0)
			if not own.is_empty() and _set_aside(world, e, own):
				own = {}
			if not own.is_empty():
				options.append(own)
			elif asked and not called and Lazy.l(SURPLUS).works_at_food(world, defs, e) and Lazy.l(HANDS).to_be_had(world, defs, e):
				options.append({"name": "gather_food", "score": SHARE_SCORE})
			_pc = Prof.lap("choose longing", _pc)
			var spare: bool = own.is_empty() or float(own.short) <= 0.0   # (wanting nothing: a spare hour, as before)
			var aim_pid := aim_process(world, defs, e) if spare else ""
			if not spare:
				pass
			elif aim_pid != "":
				options.append({"name": "pursue_aim", "process": aim_pid, "score": 0.2})
			else:   # 0.46 (learning): with no craft to master, a spare hour goes to what they lean to (ai.focus)
				var focus_pid := aim_process(world, defs, e, String(e.ai.get("focus", "")))
				if focus_pid != "":
					options.append({"name": "pursue_aim", "process": focus_pid, "score": FOCUS_SCORE})
			# 0.52 (systems/training.gd): an aim at a fighting skill, a guard while the place keeps a
			# watch, or a leaning that way: drill at the yard or the butts at home
			var drill: Dictionary = Lazy.l("res://sim/systems/training.gd").option(world, defs, e)
			if not drill.is_empty():
				options.append(drill)
			# 0.54 (systems/bent.gd): a village of stone and iron fells and grubs out the woods about home
			var clear: Dictionary = Lazy.l("res://sim/systems/bent.gd").clear_option(world, defs, e)
			if not clear.is_empty():
				options.append(clear)
			# 0.72.1 (systems/fords.gd): a ford by home broken up for the bridge about to replace it
			var ford: Dictionary = Lazy.l("res://sim/systems/fords.gd").option(world, defs, e)
			if not ford.is_empty():
				options.append(ford)
		elif e.id != world.pc and t.housed:   # 1.6: after dark, a craft at home by the fire before idling (sleep and every need come first)
			var eve: Dictionary = Lazy.l(LONGING).option(world, defs, e, false, func(s: float) -> bool: return _beaten(world, e, options, s))
			if not eve.is_empty():
				options.append(eve)
	t.pc = _pc


## 0.74 (speed): the plantings' want, then its site, worked out ahead of the land's part
## (Saplings.ahead: into its memos, as the chore would; a part each).
static func _choose_land_ahead(world, defs, t: Think, part: int) -> void:
	if not t.broke and t.daytime and t.e.id != world.pc:
		Lazy.l("res://sim/systems/saplings.gd").ahead(world, defs, t.e, part)


## Paths laid, plantings made.
static func _choose_land(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var daytime: bool = t.daytime
	if not t.broke:
		if daytime and e.id != world.pc:
			# 0.53 (systems/paths.gd): a low chore, earth paths between the buildings of home
			var lay: Dictionary = Lazy.l("res://sim/systems/paths.gd").chore(world, defs, e)
			if not lay.is_empty():
				options.append(lay)
			# 0.54 (systems/saplings.gd): a low chore, berry bushes when the thickets about home
			# are few, the felled woods about home replanted
			var plant: Dictionary = Lazy.l("res://sim/systems/saplings.gd").chore(world, defs, e)
			if not plant.is_empty():
				options.append(plant)
	t.pc = _pc


## The young plantings tended.
static func _choose_plantings(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	var daytime: bool = t.daytime
	if not t.broke:
		if daytime and e.id != world.pc:
			# 0.54.1: the young plantings of home that want a hand (they wither untended)
			var tend_p: Dictionary = Lazy.l("res://sim/systems/saplings.gd").tend_chore(world, defs, e)
			if not tend_p.is_empty():
				options.append(tend_p)
	t.pc = _pc


## Piles tidied, idling; then the best of the options (`t.best`).
static func _choose_best(world, defs, t: Think) -> void:
	var e = t.e
	var _pc: int = t.pc
	var options: Array = t.options
	if not t.broke:
		# 0.50 (systems/share.gd): the lazy would sooner idle than do what isn't pressing, unless
		# lately asked to do their share
		_pc = Prof.lap("choose aim,drill,clear,lay,plant,tend_planting", _pc)
		# 0.72 (systems/piles.gd; playtest: "As a chore, visitors should tidy piles of stuff left
		# around the homestead"): a visitor's chore, and the household's, at the place's piles;
		# what was picked up carried in before most chores
		var tidy: Dictionary = Lazy.l(PILES).job(world, defs, e) if e.id != world.pc else {}
		var mine: Dictionary = Carts.pick_up_job(world, defs, e)   # 0.95: what they put down for a fight, taken up again
		if not mine.is_empty():
			options.append(mine)
		if not tidy.is_empty():
			options.append({"name": Lazy.l(PILES).GOAL, "job": tidy, "score": float(tidy.score), "claim": String(tidy.get("claim", ""))})
		options.append({"name": "idle", "score": idle_pull(world, defs, e)})
	var best: Dictionary = {"name": "idle", "score": 0.0}
	var bench: Dictionary = e.ai.get("bench", NO_BENCH)
	# 0.45 (systems/rouse.gd): just woken, not straight back to bed (collapse still takes them)
	var roused: bool = int(e.ai.get("roused_until", 0)) > world.time
	if not t.broke and t.housed:
		Lazy.l("res://sim/systems/habits.gd").weigh(world, e, options)   # 1.6 (chore_thresholds): what somebody else at home is quicker to
	for o in options:
		if roused and String(o.name) == "sleep":
			continue
		if o.score > best.score and (bench.is_empty() or not _set_aside(world, e, o)):
			best = o
	t.best = best
	if why_on:
		_note_why(world, defs, t)


const NO_BENCH := {}


## 0.50 (systems/share.gd): what idling is worth to `e`: more the less of a day's work they offer.
static func idle_pull(world, defs, e) -> float:
	return 0.05 + LAZY_IDLE * (1.0 - Work.Share.work_mult(world, defs, e)) if e.id != world.pc else 0.05


## 1.3 (report_reasons; the designer: "How good is our world report at picking up mechanics/systems/
## processes that aren't need-driven?"): each choice's reason, for the debug day log (the view's)
##; the report's tools. Off unless one of them turns it on, and the day log does so only in a debug
## build, so a release build never notes anything. Kept beside the world (`why`, never in it), read
## from the think's own scoring (the needs, the household's wants), never touching world state or
## world.rng: the fingerprints are the same with it on or off (check_report131).
## A reason is "kind:what[:detail]": n need (and its stage), w household want (and its urgency),
## a aim or leaning, o a want of their own and its source (1.6, systems/longing.gd), b a call or bond (an offer, a promise, a round, a raid...), c a chore the home's
## state asks for (the hearth low, a field ripe...), i idle, ? none known.
static var why_on := false
static var why := {}        # person id -> [goal, reason, since (the goal and target taken up), target]
static var why_who := {}    # person id -> {want: hours}: the same by person (1.6, links_happen)
static var why_far := {}    # place id -> {want: hours}: the day step's work by the want it served (Chronicle)

const WHY_WANT := {"gather_food": "food", "stock_firewood": "fuel", "stock_water": "water", "hunt_game": "game",
		"supply_plan": "plan", "keep_store": "keep", "arm": "arms", "make_tool": "tools", "textiles": "clothes",
		"home_craft": "home_craft", "tailor": "garments", "ret_hemp": "hemp", "write_plan": "write", "gather_dye": "dyes",
		"cartographer": "maps", "sow_sward": "sward", "make_cart": "cart"}
const WHY_CHORE := {"tend_fire": "fire", "tend_lamp": "lamp", "wake_lantern": "lamp", "feed_smelter": "smelter", "farm": "farm", "tend_animals": "animals",
		"preserve": "lay_by", "cook_meal": "meals", "put_away": "put_away", "build": "build", "remedy": "care",
		"take_apart": "parts", "tidy_piles": "tidy", "pick_up": "pick_up", "lay_paths": "paths", "plant": "plant",
		"tend_planting": "plantings", "ford": "ford", "smith": "smith", "rite": "strain", "enchant": "enchant", "doing": "doing",
		"stock_clothes": "cold"}
const WHY_AIM := {"pursue_aim": "aim", "drill": "drill", "seek_teacher": "teacher", "clear_land": "bent"}
const WHY_CALL := ["offer", "raid", "waylay", "escort", "cure", "scout", "round", "trader", "tithe", "muster", "sally", "revenge", "fight_fire", "keep_watch",
		"go_home", "calling", "kindness", "feast", "worship", "assign", "job", "help", "teach", "come"]


## The goal's target, for telling two goals of one name apart (a plan, a store, a job's work).
static func why_target(g: Dictionary) -> String:
	for k in ["claim", "plan", "target", "structure", "store", "pile", "type", "item", "process"]:
		if g.has(k):
			return "%s:%s" % [k, str(g[k])]
	var j = g.get("job")
	if j is Dictionary:
		return "job:%s" % str(j.get("pid", j.get("kind", "")))
	return ""


static func _note_why(world, defs, t: Think) -> void:
	var e = t.e
	var g: Dictionary = t.best
	var goal := String(g.get("name", ""))
	var tgt := why_target(g)
	var since: int = world.time
	var was = why.get(e.id)
	if was != null and String(was[0]) == goal and String(was[3]) == tgt:
		since = int(was[2])
	why[e.id] = [goal, why_reason(world, defs, e, g, t.pri), since, tgt]


## The reason behind goal `g` chosen by `e` with the household's wants `pri` (reads only).
static func why_reason(world, defs, e, g: Dictionary, pri: Dictionary) -> String:
	var goal := String(g.get("name", ""))
	match goal:
		"idle", "":
			return "i"
		"satisfy":
			return _why_need(defs, e, String(g.get("need", "")))
		"sleep":
			var rest := _awake_need(defs)
			var r := _why_need(defs, e, rest)
			if r.ends_with(":-"):
				return "n:sick" if Disease.bedridden(defs, e) else "n:%s:night" % rest
			return r
		"warm":
			for id in defs.ids("needs"):
				if String(defs.get_def("needs", id).change.driver) == "exposure":
					var w := _why_need(defs, e, id)
					return "n:sick" if w.ends_with(":-") and Disease.bedridden(defs, e) else w
			return "?"
		"company":
			for id in defs.ids("needs"):
				if String(defs.get_def("needs", id).change.driver) == "from_bonds":
					return _why_need(defs, e, id)
			return "?"
	if g.has("project"):
		return "w:project"
	if g.has("src"):   # 1.6 (systems/longing.gd): what they want for themselves, and what answers it
		return "o:%s:%s" % [String(g.need), String(g.src)]
	if WHY_WANT.has(goal):
		var key: String = WHY_WANT[goal]
		if pri.has(key):
			return "w:%s:%.1f" % [key, float(pri[key].get("u", 0.0))]
		if goal == "gather_food":
			return "w:share" if is_equal_approx(float(g.get("score", 0.0)), SHARE_SCORE) else "w:food:low"
		if goal == "arm":
			return "w:arms:band"   # (a band expected: what the stores hold, taken up)
		return "?:%s" % key
	if goal == "plan_build":
		var ty := String(g.get("type", ""))
		if g.get("mend", false):
			return "c:mend"
		if ty == "field" and pri.has("fields"):
			return "w:fields:%.1f" % float(pri.fields.get("u", 0.0))
		for k in ["beds", "pen", "nest", "building"]:
			if pri.has(k) and String(pri[k].get("type", "")) == ty:
				return "w:%s:%.1f" % [k, float(pri[k].get("u", 0.0))]
		return "?:plan"
	if WHY_CHORE.has(goal):
		return "c:" + String(WHY_CHORE[goal])
	if WHY_AIM.has(goal):
		return ("w:lesson" if g.get("paid", false) else "a:" + String(WHY_AIM[goal]))
	if goal in WHY_CALL:
		return "b:" + goal
	return "?"


static func _why_need(defs, e, id: String) -> String:
	if id == "" or not e.needs.has(id):
		return "?"
	var s: Dictionary = Needs.stage_of(defs, e, id)
	return "n:%s:%s" % [id, String(s.get("id", "-")) if not s.is_empty() else "-"]


## 1.3 (report_reasons): `h` hours of a far member's day (Chronicle's day step) served `want`.
static func far_served(world, e, want: String, h: float) -> void:
	if h <= 0.0:
		return
	var pid: String = Places.home_id(world, e)
	if pid == "":
		pid = "none"
	var d: Dictionary = why_far.get(pid, {})
	d[want] = float(d.get(want, 0.0)) + h
	why_far[pid] = d
	if not why_who.has(e.id):
		why_who[e.id] = {}
	why_who[e.id][want] = float(why_who[e.id].get(want, 0.0)) + h   # (1.6: the hours)


## 1.0 (speed): whether an option already weighed beats `score` and could be chosen (not benched, not
## sleep just after being roused): a later option at `score` could never win then (`_choose_best`).
static func _beaten(world, e, options: Array, score: float) -> bool:
	var bench: Dictionary = e.ai.get("bench", NO_BENCH)
	var roused: bool = int(e.ai.get("roused_until", 0)) > world.time
	for o in options:
		if float(o.score) > score and not (roused and String(o.name) == "sleep") and (bench.is_empty() or not _set_aside(world, e, o)):
			return true
	return false

## 0.43: a goal set aside after it took something and put it straight back (`_churn`).
static func benched(world, e, goal: String) -> bool:
	return world.time < int(e.ai.get("bench", NO_BENCH).get(goal, 0))


## 1.5: an option set aside: its goal, or a plan of its own kind (a field with no room for it doesn't keep a
## storehouse from being laid out).
static func _set_aside(world, e, o: Dictionary) -> bool:
	var g := String(o.name)
	return benched(world, e, g) or (g == "plan_build" and benched(world, e, g + ":" + String(o.get("type", ""))))


static func _bench(world, e, goal: String) -> void:
	if goal in NEVER_BENCHED:
		return
	var b: Dictionary = {}
	var was: Dictionary = e.ai.get("bench", NO_BENCH)
	for g in was:   # (the lapsed go)
		if int(was[g]) > world.time:
			b[g] = int(was[g])
	b[goal] = world.time + BENCH_SECONDS
	e.ai["bench"] = b


## How pressing a need is, 0 (met) to 1.2 (deadly). Food and water are topped up a little
## before they're a problem, as people do.
static func urgency(d: Dictionary, s: Dictionary, level: float) -> float:
	if s.is_empty():
		return 0.15 if d.change.driver == "constant" and level < 70.0 else 0.0
	if s.get("effects", {}).has("kills_after_hours"):
		return 1.2
	return 0.35 + 0.2 * d.stages.find(s)


static func _awake_need(defs) -> String:
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).change.driver == "awake":
			return id
	return ""


# --- acting ------------------------------------------------------------------------------

## 0.35 (the player's world, autumn day 11: Tamsin went out at 01:36, mildly hungry, and was mauled by a
## wolf just past the homestead's edge, then went out again at 03:07 for firewood and was
## killed. The 0.31 rule kept only two firewood paths in). After dark in wolf season, nobody
## with a home leaves its area on an errand: any walk out of it becomes a walk to their warm
## spot. Out already, they come back. Exempt: the goals that are meant to go (raids at night,
## a promise to come, a calling friend, a trader, an offer to the player, a lesson),
## going to sleep or getting warm, and eating or drinking once the need is past its first
## stage (thirst can't wait for dawn).
const OUT_AFTER_DARK := ["sleep", "warm", "come", "raid", "waylay", "escort", "cure", "scout", "calling", "trader", "offer", "teach", "keep_watch", "sally", "go_home", "fight_fire", "revenge"]
static var _keep_in := Rect2i()
static var _keeping_in := false
static var _keep_back := Vector2i(-1, -1)   # 0.79: free time: a walk out of reach goes back here instead of home


static func keeps_in(world, defs, e, goal: Dictionary) -> bool:
	if e.tier != 1 or String(goal.name) in OUT_AFTER_DARK:
		return false
	if not woods_unsafe(world, defs) and not Lazy.l(STRIKE).expected_for(world, e):   # 0.67: a band expected keeps them near home, day or night
		return false
	if _pressing(defs, e, goal):
		return false
	return home_area(world, defs, e).size != Vector2i.ZERO


## Eating or drinking once the need is past its first stage: it can't wait (the keep-ins let it out).
static func _pressing(defs, e, goal: Dictionary) -> bool:
	if String(goal.name) != "satisfy":
		return false
	var st: Dictionary = Needs.stage_of(defs, e, String(goal.need))
	var stages: Array = defs.get_def("needs", String(goal.need)).get("stages", [])
	return not st.is_empty() and not stages.is_empty() and String(st.get("id", "")) != String(stages[0].id)


## 0.98 (storms; the designer: "harsher storms (people go in, drenched warms slower)"): in a storm a
## villager it drives in (1.6: their nature and warmth, Drench.drives_in) with a roof at home (their warm spot under one) keeps under a roof: out of doors they
## go in, and no errand takes them out (`_walk` refuses a destination with no roof over it), unless
## it can't wait: the goals that go out after dark (OUT_AFTER_DARK), STORM_OUT (the fire), and
## eating or drinking past a need's first stage. Not the player (theirs to choose: the warmth sheet
## says what the storm does). Ties and cost: the 0.35 keep-in's way and its shelter (Places.warm_spot);
## a dictionary read a think when there's no storm. (systems/drench.gd)
const STORM_OUT := ["tend_fire", "fight_fire"]
static var _keep_roof := false

static func storm_keeps_in(world, defs, e, goal: Dictionary) -> bool:
	if not Drench.storming(world) or e.tier != 1 or e.id == world.pc or e.pos == null:
		return false
	if String(goal.name) in OUT_AFTER_DARK or String(goal.name) in STORM_OUT or _pressing(defs, e, goal) or not Drench.drives_in(world, defs, e):
		return false
	var home := home_area(world, defs, e)
	if home.size == Vector2i.ZERO:
		return false
	return Drench.roofed(world, defs, _storm_spot(world, defs, e, home))


## Where someone goes in out of a storm: their bed under its roof, else the warm spot that is roofed first.
static func _storm_spot(world, defs, e, home: Rect2i) -> Vector2i:
	if e.bed != null and Drench.roofed(world, defs, e.bed):
		return e.bed
	return Places.warm_spot(world, defs, e, home, true)


static func act(world, defs, e, goal: Dictionary) -> void:
	if e.ai.has("haul") and String(goal.name) != "tidy_piles" and e.id != world.pc:
		Lazy.l(PILES).set_down(world, defs, e)   # 0.72: what a pile gave up goes into the stores before anything else (never pocketed)
	if e.ai.has("follow"):   # 0.79: free time with the band: their own day, kept within call of where it was given (systems/orders.gd)
		var fg: Rect2i = Lazy.l(ORDERS).free_ground(world, e)
		if fg.size != Vector2i.ZERO:
			if Lazy.l(ORDERS).act_free(world, defs, e, goal, fg):
				return
			_keep_in = fg
			_keeping_in = true
			_keep_back = fg.get_center()
			_act(world, defs, e, goal)
			_keeping_in = false
			_keep_back = Vector2i(-1, -1)
			return
	var barred: Rect2i = Lazy.l("res://sim/systems/restless.gd").besieged(world, defs, e)
	if barred.size != Vector2i.ZERO:   # 1.6 (dead_unfinished): the dead at the door: nobody walks out to them on an errand
		_keep_in = barred
		_keeping_in = true
		_keep_back = e.pos
		_act(world, defs, e, goal)
		_keeping_in = false
		_keep_back = Vector2i(-1, -1)
		return
	if storm_keeps_in(world, defs, e, goal):   # 0.98 (storms): in under a roof, and kept there
		if not Drench.roofed(world, defs, e.pos):
			_shelter(world, defs, e, true)
			return
		_keep_roof = true
	if keeps_in(world, defs, e, goal):
		var home := home_area(world, defs, e)
		if away(world, e, home):
			home = _away_ground(world, e)   # 1.3 (neighbour_traders): a day's walk from home, kept where they are, not sent home in the dark
		if not home.has_point(e.pos):
			_shelter(world, defs, e)
			_keep_roof = false
			return
		_keep_in = home
		_keeping_in = true
	if Carts.fetch_step(world, defs, e, goal):   # 0.65: a haul worth the cart: the household's from the store first
		_keeping_in = false
		_keep_roof = false
		return
	if Carts.return_step(world, defs, e, goal):   # 0.65: and a haul done, the cart back in the store first
		_keeping_in = false
		_keep_roof = false
		return
	_act(world, defs, e, goal)
	_keeping_in = false
	if _keep_roof:
		_keep_roof = false
		_storm_hold(world, defs, e)


## 0.99 (playtest: Hulda stepped out to her field and back in, over and over, through a storm): the
## errands that walk by their own command (a field's, and the rest) never asked `_walk`, so the walk
## out went on until the first step outside, when the storm sent them back in, and the next think
## out again. A walk the act left heading out from under the roof is put aside here, after any act:
## they stay in, and think again in a while.
const STORM_WAIT := 20 * 60
static func _storm_hold(world, defs, e) -> void:
	if e.action == null or not e.action is Dictionary or String(e.action.get("type", "")) != "walk":
		return
	if e.action.get("path", []).is_empty() and e.action.get("to") == null:
		return
	if Drench.roofed(world, defs, Lazy.l("res://sim/systems/roads.gd").dest(e.action)):
		return
	e.action = null
	e.ai["next_think"] = world.time + STORM_WAIT


static func _act(world, defs, e, goal: Dictionary) -> void:
	match goal.name:
		"satisfy":
			_satisfy(world, defs, e, goal.need)
		"sleep":
			var far_off := away_spot(world, defs, e)   # 1.3 (neighbour_traders): a day's walk from home, the night where they are
			if far_off.x >= 0:
				var gb: Vector2i = Lazy.l("res://sim/systems/hospitality.gd").guest_bed(world, defs, e)   # (a bed a household left open first)
				if gb.x >= 0:
					far_off = gb
				if e.pos == far_off or not _walk(world, defs, e, far_off):
					_do(world, defs, e, {"type": "sleep"})
				return
			var spot := Places.warm_spot(world, defs, e, home_area(world, defs, e))
			var cot: Vector2i = Lazy.l("res://sim/systems/buildings.gd").sickbed(world, defs, e)   # 0.40: the laid-up sleep in the infirmary
			if cot.x >= 0:
				spot = cot
			var guest: Vector2i = Lazy.l("res://sim/systems/hospitality.gd").guest_bed(world, defs, e) if e.bed == null else Vector2i(-1, -1)
			if guest.x >= 0 and e.pos != guest and _walk(world, defs, e, guest):
				return   # 0.45: a traveller without a bed takes one a household has left open
			if e.bed == null or e.pos == spot:
				var inside = world.dwelling_at(e.pos) if e.pos != null else null
				if _do(world, defs, e, {"type": "sleep"}) != "" and inside != null:
					# 0.49: in a dwelling shut to them (let in until noon, a world from before doors):
					# out of it first, and sleep outside (systems/doors.gd)
					var Doors = Lazy.l("res://sim/systems/doors.gd")
					if Doors.is_shut(world, defs, inside, e):
						_walk(world, defs, e, Places.free_beside(world, Doors.rect(defs, inside), e.pos))
			else:
				_walk(world, defs, e, spot)
		"warm":
			if Lazy.l("res://sim/systems/cold.gd").act(world, defs, e):
				return   # 1.3.2 (cold_shelter): chilled through and away: in to a hearth, or a fire of their own
			var spot := away_spot(world, defs, e)   # 1.3 (neighbour_traders): far from home, an open bed or the nearest fire they may sit by
			if spot.x >= 0:
				var gb: Vector2i = Lazy.l("res://sim/systems/hospitality.gd").guest_bed(world, defs, e)
				if gb.x >= 0:
					spot = gb
				elif world.warmth_at(spot) <= 0.0 or _cold_through(defs, e):
					spot = Vector2i(-1, -1)   # (no fire near, or past chilled, a fire outdoors no longer enough: home after all, as before)
			if spot.x < 0:
				spot = Places.warm_spot(world, defs, e, home_area(world, defs, e))
			var cot: Vector2i = Lazy.l("res://sim/systems/buildings.gd").sickbed(world, defs, e)   # 0.40: and lie there when too sick to work
			if cot.x >= 0:
				spot = cot
			if e.pos != spot and world.map.walkable(spot):
				_walk(world, defs, e, spot)
			else:
				_do(world, defs, e, {"type": "stop"})
				Lazy.l("res://sim/systems/indoors.gd").sit(world, defs, e)   # 1.6 (indoors_together)
		"tend_fire":
			_tend_fire(world, defs, e)
		"tend_lamp":   # 0.50.3
			_tend_lamp(world, defs, e)
		"feed_smelter":   # 1.5 (smelter_heat)
			Lazy.l("res://sim/systems/smelter_heat.gd").act(world, defs, e, home_area(world, defs, e))
		"wake_lantern":   # 0.98 (oak_lantern): beside it, then the waking song (Work's round, its price)
			_wake_lantern(world, defs, e)
		"fight_fire":   # 0.77 (systems/burning.gd)
			Lazy.l("res://sim/systems/burning.gd").act(world, defs, e, goal, Lazy.l("res://sim/systems/ai.gd"))
		"revenge":   # 0.87: set on the razer, or follow them (systems/bands.gd)
			Lazy.l("res://sim/systems/bands.gd").act_revenge(world, defs, e, goal)
		"gather_food":
			_gather(world, defs, e)
		"stock_firewood":
			_stock_firewood(world, defs, e)
		"stock_clothes":
			_stock_clothes(world, defs, e)
		"smith":  # slice 6
			_smith(world, defs, e)
		"make_tool":  # 0.54.2: a tool the household's work wants (systems/tools.gd)
			_smith(world, defs, e, true)
		"raid":
			Raids.act(world, defs, e)
		"put_away":
			_put_away(world, defs, e)
		"farm":
			Farming.act(world, defs, e, goal.job)
		"tend_animals":  # slice 5
			if String(goal.job.kind) == "fodder":
				_stock_fodder(world, defs, e, goal.job)
			else:
				Livestock.act(world, defs, e, goal.job)
		"build":
			_build(world, defs, e, int(goal.plan))
		"help":
			if e.ai.commit.has("process"):   # 0.43: a hand with the player's gathering
				_help_gather(world, defs, e, e.ai.commit)
			else:
				_build(world, defs, e, int(e.ai.commit.get("plan", -1)))
		"teach":
			_teach(world, defs, e)
		"come":  # 0.12: called over: walk to them; the promise is kept beside them
			var c: Dictionary = e.ai.commit
			var who = world.entities.get(int(c["for"]))
			if who == null or not who.alive or who.pos == null:
				e.ai.erase("commit")
			elif (who.pos - e.pos).length() <= 1.5:
				_commitment_done(world, defs, e, c)
			else:
				_walk(world, defs, e, _free_beside(world, Rect2i(who.pos, Vector2i.ONE), e.pos))
		"company":
			_company(world, defs, e)
		"assign":
			for b in world.bonds:
				if b.id == int(goal.bond):
					Requests.assign(world, b, e)
					b.state["next_task"] = world.time + Clock.DAY
					world.record("task_given", [e.id, b.b], {"process": b.state.task.process})
		"job":
			_job(world, defs, e)
		"offer":  # 0.12: walk to the player and make the offer beside them
			var offer := Offers.candidate(world, defs, e)
			var pc = world.pc_entity()
			if offer.is_empty():
				pass
			elif Lazy.l("res://sim/systems/traits.gd").at_door(world, defs, e, pc):   # (1.3.2: or at the walls of the building the player is deep inside of: they stood there for ever)
				Offers.set_out(world, e, offer)   # (0.86: counted, if it wasn't on the way)
				Offers.make(world, defs, e, offer)
			elif Offers.leashed(world, e):   # 1.6: they've followed far enough
				e.ai["next_think"] = 0
			else:
				Offers.set_out(world, e, offer)   # 0.86: one villager a plan, a few a day (Offers.help_free)
				_walk(world, defs, e, Lazy.l("res://sim/systems/traits.gd").door(world, defs, pc, e.pos))
		"preserve":  # 0.28
			_preserve(world, defs, e)
		"cook_meal":  # 0.84 (folk)
			_preserve(world, defs, e, true)
		"remedy":  # 0.46 (systems/remedies.gd)
			_remedy(world, defs, e, goal.job)
		"take_apart":  # 0.46 (systems/unmake.gd)
			_take_apart(world, defs, e, goal.job)
		"stock_water":  # 0.37: the household's priorities
			_stock_water(world, defs, e, String(goal.item))
		"supply_plan":
			_supply_plan(world, defs, e, int(goal.plan), String(goal.item), bool(goal.get("only_carried", false)))
		"plan_build":
			if Priorities.plan(world, defs, e, String(goal.type), int(goal.get("on", -1)), bool(goal.get("mend", false))) != "":   # 0.47: `mend`, a mend asked for (chore board)
				_bench(world, e, "plan_build:" + String(goal.type))   # 1.5 (found by the world report): no room, no plan: on with the day (they stood about, asking again every ten minutes for hours)
		"keep_store":
			_keep_store(world, defs, e, int(goal.get("store", -1)))
		"doing":   # 1.6 (systems/doings.gd): to the snare, or to whoever the spell is for
			Lazy.l("res://sim/systems/doings.gd").act(world, defs, e, goal)
		"rite":   # 0.50: tend the strained land, at the standing stones if the place has them
			_rite(world, defs, e)
		"enchant":   # 0.64: beside the holder, then the hour's working (systems/enchant.gd)
			Lazy.l("res://sim/systems/enchant.gd").act(world, defs, e, goal.job)
		"arm":
			var held: Array = e.inventory.duplicate(true)
			var home_a := home_area(world, defs, e)
			var store_a = _home_store(world, defs, e, home_a)
			if not goal.has("take") or not _fetch_home(world, defs, e, home_a, store_a, String(goal.take), 1, Lazy.l("res://sim/systems/arms.gd").finest(Places.stock_from(world, defs, home_a, store_a), String(goal.take))):
				_arm(world, defs, e)   # (0.67: `take`, a band expected: the stores' weapon now, else as ever)
			if e.action == null and e.inventory == held:
				_bench(world, e, "arm")   # 1.5: nothing to be had for it now
		"pursue_aim":
			_gather_by(world, defs, e, String(goal.process))
		"clear_land":   # 0.54: to the stumps of a felled tree near home, and grub them out (systems/bent.gd)
			Lazy.l("res://sim/systems/bent.gd").act_clear(world, defs, e, goal)
		"ford":   # 0.72.1: a ford's stones broken up, then the bridge laid in its place (systems/fords.gd)
			Lazy.l("res://sim/systems/fords.gd").act(world, defs, e, goal)
		"drill":   # 0.52: to the yard or the butts at home, and an hour's practice (systems/training.gd)
			Lazy.l("res://sim/systems/training.gd").act(world, defs, e, goal)
		"textiles":   # 0.54: a step toward the household's clothes (systems/textiles.gd)
			Lazy.l("res://sim/systems/textiles.gd").act(world, defs, e, goal.job)
		"be_kind":   # 1.6 (long_to_be_loved): over to whoever thinks least of them, with a gift, a lesson, or company (systems/wishes.gd)
			Lazy.l("res://sim/systems/wishes.gd").act(world, defs, e, goal)
		"own_stall":   # 1.6 (own_stall_sells): what they made to sell, over to the village's stall (systems/riches.gd)
			Lazy.l("res://sim/systems/riches.gd").act(world, defs, e, goal)
		"longing":   # 1.6: a craft for what they want for themselves (systems/longing.gd)
			Lazy.l(LONGING).act(world, defs, e, goal)
		"home_craft":   # 0.61: pelts into a hide, from the stores (systems/home_crafts.gd)
			Lazy.l("res://sim/systems/home_crafts.gd").act(world, defs, e, goal.job)
		"tailor":   # 0.74: a step toward the household's better clothes, or one carried to whom it was made for (systems/tailoring.gd)
			Lazy.l(TAILORING).act(world, defs, e, goal.job)
		"sow_sward":   # 0.68: seed to hand, then to the pen and the sowing (systems/sward.gd)
			Lazy.l("res://sim/systems/sward.gd").act(world, defs, e, goal.job)
		"make_cart":   # 0.65: the household's handcart: poles cut, then made at the store (systems/carts.gd)
			Carts.act(world, defs, e, goal.job)
		"ret_hemp":   # 0.68: hemp to the water to ret, or lifted out (systems/hemp.gd)
			Lazy.l("res://sim/systems/hemp.gd").act(world, defs, e, goal.job)
		"write_plan":   # 0.68: a scribe's plan, paper and ink from the stores (systems/calligraphy.gd)
			Lazy.l("res://sim/systems/calligraphy.gd").act(world, defs, e, goal.job)
		"gather_dye":   # 1.3: woad, madder, or weld gathered for the dye vat (systems/dyes.gd)
			Lazy.l("res://sim/systems/dyes.gd").act(world, defs, e, goal.job)
		"cartographer":   # 1.3: a map written, or carried to the watchtower and posted (systems/cartography.gd)
			Lazy.l("res://sim/systems/cartography.gd").act(world, defs, e, goal.job)
		"lay_paths":   # 0.53: to the next tile of home's paths, and a quarter hour laying it (systems/paths.gd)
			Lazy.l("res://sim/systems/paths.gd").act(world, defs, e, goal)
		"plant":   # 0.54: a sapling or cuttings taken, carried home and planted (systems/saplings.gd)
			Lazy.l("res://sim/systems/saplings.gd").act(world, defs, e, goal)
		"tend_planting":   # 0.54.1: to beside a young planting of home, and its tending (systems/saplings.gd)
			Lazy.l("res://sim/systems/saplings.gd").tend_act(world, defs, e, goal)
		"seek_teacher":   # 0.41: to the caster, and a talk (systems/traits.gd)
			var t = world.entities.get(int(goal.target))
			var Seek = Lazy.l("res://sim/systems/traits.gd")
			var there: bool = t != null and t.alive and t.pos != null and Seek.at_door(world, defs, e, t)   # 1.3.2 (seek_teacher_arrives)
			if t == null or not t.alive or t.pos == null:
				_idle(world, defs, e)
			elif bool(goal.get("paid", false)) and there:   # 1.0: beside the teacher, the lesson paid for (systems/surplus.gd)
				if not Lazy.l(SURPLUS).lesson_now(world, defs, e, t, true):
					_idle(world, defs, e)
			elif there and Social.tired_of(world, e, t):
				Seek.visited(world, defs, e, t)   # 0.99 (chat_wears): talked enough today; the visit is made
				_idle(world, defs, e)
			elif there:
				if t.tier != 1:   # away from the player: a talk, as the settlement tier has it
					Social.chatted(world, defs, e.id, t.id)
					Seek.visited(world, defs, e, t)
				elif t.action == null or t.action.type in ["walk", "work"]:
					var until: int = world.time + int(defs.config.person.chat_minutes) * 60
					e.action = {"type": "chat", "with": t.id, "since": world.time, "until": until, "lead": true}
					t.action = {"type": "chat", "with": e.id, "since": world.time, "until": until, "lead": false}
					Seek.visited(world, defs, e, t)
				else:
					_idle(world, defs, e)
			else:
				if not bool(goal.get("paid", false)):
					Seek.set_out(world, e, t)
				if not Seek.walk_there(world, defs, e, t):
					if not bool(goal.get("paid", false)):
						Seek.give_up(world, e)
					_idle(world, defs, e)
		"see_friend":   # 1.6: to somebody they like, and a talk (systems/company.gd)
			Lazy.l("res://sim/systems/company.gd").act(world, defs, e, goal)
		"feast":  # 0.39: to the hearth at home, then the feast (systems/comfort.gd)
			if not Lazy.l("res://sim/systems/comfort.gd").act(world, defs, e):
				_idle(world, defs, e)
		"worship":  # 0.60: to the house of prayer, and standing there till it ends (systems/worship.gd)
			if not Lazy.l("res://sim/systems/worship.gd").act(world, defs, e):
				_idle(world, defs, e)
		"sally":  # 0.66: out to the band with the household, and at them (systems/sally.gd)
			Lazy.l(SALLY).act_lead(world, defs, e, goal)
		"follow":  # 0.66: beside the one leading them out (systems/sally.gd; their minute is AI.tick's)
			if not e.ai.has("follow") or not Lazy.l(SALLY).follow_tick(world, defs, e):
				_idle(world, defs, e)
		"go_home":  # 0.66: back from a sally
			Lazy.l(SALLY).act_home(world, defs, e)
		"muster":  # 0.67: to the leader of the band they joined (systems/trip.gd)
			Lazy.l("res://sim/systems/trip.gd").act_muster(world, defs, e)
		"tithe":  # 0.69: the tithe walked to the protector's stores (systems/pacts.gd)
			Lazy.l("res://sim/systems/pacts.gd").act_tithe(world, defs, e)
		"round":  # 0.85: a village's trader walks to market and home (systems/rounds.gd)
			Lazy.l("res://sim/systems/rounds.gd").act(world, defs, e)
		"escort":  # 1.6: beside the load they guard (systems/escort.gd)
			Lazy.l("res://sim/systems/escort.gd").act(world, defs, e)
		"cure":  # 1.7: to be healed (systems/cure.gd)
			Lazy.l("res://sim/systems/cure.gd").act(world, defs, e)
		"waylay":  # 1.6: out for a load on the road (systems/waylay.gd)
			Lazy.l("res://sim/systems/waylay.gd").act(world, defs, e)
		"scout":  # 1.6: to look a village's stores over, and home (systems/scouts.gd)
			Lazy.l("res://sim/systems/scouts.gd").act(world, defs, e)
		"keep_watch":  # 0.50: stand awake beside the fullest store at home
			var st = Places.fullest_store(world, defs, home_area(world, defs, e))
			if st != null:
				var spot := Places.beside(world, defs, st, e.pos)
				if spot.x >= 0 and maxi(absi(e.pos.x - spot.x), absi(e.pos.y - spot.y)) > 1:
					_walk(world, defs, e, spot)
		"calling":  # 0.17
			if not Kindness.act_calling(world, defs, e):
				_idle(world, defs, e)
		HUNT_CHORE_GOAL:   # 0.86: to the game loose at home, and at it (systems/hunt_chore.gd)
			Lazy.l(HUNT_CHORE).act(world, defs, e, int(goal.get("target", -1)))
		"kindness":  # 0.17
			if not Kindness.act_help(world, defs, e):
				_idle(world, defs, e)
		"trader":  # slice 7: walk to the next store, stay (idling about the place), walk on, leave by the gate
			if not Far.act(world, defs, e):
				_idle(world, defs, e)
		"tidy_piles":  # 0.72: to a pile left lying, and its things carried to the stores (systems/piles.gd)
			Lazy.l(PILES).act(world, defs, e, goal.job)
		"pick_up":  # 0.95: back to what they put down for a fight, and take it up (systems/carts.gd)
			Carts.pick_up_act(world, defs, e, goal)
		_:
			_idle(world, defs, e)


static func _do(world, defs, e, cmd: Dictionary) -> String:
	cmd["who"] = e.id
	cmd["ai"] = true
	var kind := String(cmd.get("type", ""))
	if e.ai.has("tool_fetch"):   # 0.96: a tool set out for is taken up beside its store (Tools.collect)
		Tools.collect(world, defs, e)
	if kind == "work" and Tools.fetch_step(world, defs, e, String(cmd.get("process", ""))):
		return ""   # 0.54.2: a tool that makes it quicker is free in a store near: fetched first
	if kind == "build" and Tools.fetch_step(world, defs, e, Tools.BUILD):
		return ""   # 0.85: a hammer, likewise
	if kind != "take" and kind != "store":
		return Commands.apply(world, defs, cmd)
	var item := String(cmd.get("item", ""))
	var before := Inventory.count(e.inventory, item)
	var why := Commands.apply(world, defs, cmd)
	var moved := Inventory.count(e.inventory, item) - before
	if moved != 0:
		_churn(world, e, item, moved)
	return why


## 0.43, the general guard (any goal, any item): a take is remembered with the goal that
## made it (`ai.took`); the same item put back, as much or more, within CHURN_WINDOW is a
## churn. CHURN_LIMIT of them in a row by one goal sets that goal aside for BENCH_SECONDS
## (`ai.bench`), so nothing takes and returns all day. Whole numbers and words on `ai`: a
## reloaded world goes on the same.
static func _churn(world, e, item: String, moved: int) -> void:
	if moved > 0:
		e.ai["took"] = {"item": item, "qty": moved, "t": world.time, "goal": String(e.ai.get("goal", ""))}
		return
	var tk = e.ai.get("took")
	if not tk is Dictionary or String(tk.item) != item:
		return
	e.ai.erase("took")
	if world.time - int(tk.t) > CHURN_WINDOW or -moved < int(tk.qty):
		return   # (some of it was used: a fire fed, a meal eaten, a craft made)
	var g := String(tk.goal)
	var ch: Dictionary = e.ai.get("churn", NO_BENCH)
	var n: int = (int(ch.get("n", 0)) + 1) if (String(ch.get("goal", "")) == g and world.time - int(ch.get("t", 0)) <= 2 * CHURN_WINDOW) else 1
	if n >= CHURN_LIMIT:
		e.ai.erase("churn")
		_bench(world, e, g)
	else:
		e.ai["churn"] = {"goal": g, "n": n, "t": world.time}


## 0.43 (Bree's loop): a craft's input from the home store, the whole of what's short. Her
## pack was near its limit, so she took one thatch of a sling's two; that made it a heavy
## pack with a material in it, which putting away sent straight back, and so on. Now room
## is made first (what belongs in the store goes in), what is fetched is held for the craft
## (`ai.fetched`: putting away leaves it be for FETCH_HOLD), and with no room to be made the
## goal is set aside rather than a part taken.
static func _fetch(world, defs, e, store, item: String, short: int, q := Inventory.LOWEST) -> void:   # 1.3 (fetch_best): `q`, a grade of it; without, the plainest first
	var n := mini(short, Inventory.count(store.storage, item) if q < 0 else Inventory.count_grade(store.storage, item, q))
	if n <= 0:
		return
	if Inventory.room_for(defs, e, item) < n:
		if _can_put_away(world, defs, e, home_area(world, defs, e)):
			_put_away(world, defs, e)
		elif not _drop_overflow(world, defs, e):
			_bench(world, e, String(e.ai.get("goal", "")))
		return
	var cmd := {"type": "take", "item": item, "qty": n, "at": int(store.id)}
	if q >= 0:
		cmd["q"] = q
	if _do(world, defs, e, cmd) == "":
		var f: Dictionary = e.ai.get("fetched", NO_BENCH)
		var items: Dictionary = f.get("items", NO_BENCH).duplicate() if world.time < int(f.get("until", 0)) else {}
		items[item] = int(items.get(item, 0)) + n
		e.ai["fetched"] = {"until": world.time + FETCH_HOLD, "items": items}


## 0.97 (the designer: "if all the huts/stores are full, drop something on the ground"): at home,
## with no store there able to take what belongs in one, it goes on the ground where they stand (a
## pile: tidied into the stores once there's room, weathering away if there never is). True when
## something was dropped.
static func _drop_overflow(world, defs, e) -> bool:
	var home := home_area(world, defs, e)
	if e.pos == null or home.size == Vector2i.ZERO or not home.grow(2).has_point(e.pos):
		return false
	for st in _to_put_away(world, defs, e):
		if _do(world, defs, e, {"type": "drop", "item": String(st[0]), "qty": int(st[1])}) == "":
			return true
	return false


## 0.58 (everything in its place): `short` of `item` from the store at home that holds it (the
## nearest, `first` if it has some): taken when beside it, else the walk there. True when the
## turn went on it; false when no store at home has any (gather it, then).
static func _fetch_home(world, defs, e, home: Rect2i, first, item: String, short: int, q := Inventory.LOWEST) -> bool:
	var s = Places.store_with(world, defs, home, item, e.pos, first, q)
	if s == null:
		return false
	if Fire.touches(defs, s, e.pos):
		_fetch(world, defs, e, s, item, short, q)
	else:
		_walk(world, defs, e, _beside(world, defs, s, e.pos))
	return true


## 0.98 (pole_loop): `n` of `item` in the pack held for work (a plan's materials) as `_fetch`
## holds a craft's: at least `n` held for FETCH_HOLD from now. Also the hourly tier's.
static func hold(world, e, item: String, n: int) -> void:
	if n <= 0:
		return
	var f: Dictionary = e.ai.get("fetched", NO_BENCH)
	var items: Dictionary = f.get("items", NO_BENCH).duplicate() if world.time < int(f.get("until", 0)) else {}
	if int(items.get(item, 0)) >= n and int(f.get("until", 0)) >= world.time + FETCH_HOLD - 30 * 60:
		return   # (held already, and lately: nothing to write)
	items[item] = maxi(n, int(items.get(item, 0)))
	e.ai["fetched"] = {"until": world.time + FETCH_HOLD, "items": items}


## What of the pack is held for a craft (`_fetch`): item -> qty, while it holds.
static func _held(world, e) -> Dictionary:
	var f: Dictionary = e.ai.get("fetched", NO_BENCH)
	if f.is_empty() or world.time >= int(f.get("until", 0)):
		return NO_BENCH
	return f.get("items", NO_BENCH)


static func _walk(world, defs, e, to: Vector2i) -> bool:
	if _keep_roof and not Drench.roofed(world, defs, to):   # 0.98 (storms): no errand out into the storm
		_keep_roof = false
		_keeping_in = false
		_shelter(world, defs, e, true)
		return false
	if _keeping_in and not _keep_in.has_point(to):   # 0.35: not out of the home area after dark in wolf season
		_keeping_in = false
		if _keep_back.x >= 0:   # 0.79: free time with the band: back toward where it was given
			if e.pos != _keep_back:
				_do(world, defs, e, {"type": "walk_to", "x": _keep_back.x, "y": _keep_back.y})
			return false
		_shelter(world, defs, e)
		return false
	return _do(world, defs, e, {"type": "walk_to", "x": to.x, "y": to.y}) == ""


## Eat or drink what's at hand; else take food from the home store; else go and get it.
static func _satisfy(world, defs, e, need: String) -> void:
	var prop: String = defs.get_def("needs", need).get("satisfied_by", "")
	if _as_guest(world, defs, e, need, prop):
		return
	var home := home_area(world, defs, e)
	if away(world, e, home):
		home = Rect2i()   # 1.3 (neighbour_traders): a day's walk from home, their pack, the stream, or the land near, never home's store or well
	# 0.38: across every store at home, what is for this need and will spoil soonest.
	var keep: Dictionary = Lazy.l("res://sim/systems/livestock.gd").herd_keep(world, defs, Places.home_id(world, e)) if prop == "nutrition" else {}   # 0.87: the herd's grain kept back
	var first: Array = Places.food_first(world, defs, home, prop, keep) if home.size != Vector2i.ZERO else []
	# 0.50.3 (playtest: "make sure 'eat' prioritises the closest to rotten food in both pack and
	# store"): at home (or within STORE_FIRST_TILES of that store), what in a store will spoil
	# before anything in the pack is eaten first; out and about, the pack.
	var to_store := false
	if not first.is_empty() and e.pos != null and (home.has_point(e.pos) or maxi(absi(e.pos.x - int(first[0].pos[0])), absi(e.pos.y - int(first[0].pos[1]))) <= STORE_FIRST_TILES):
		to_store = Places.store_before_pack(defs, first, e.inventory, prop)
		if prop == "nutrition" and _for_the_plate(world, defs, e, home, keep, first):
			return
	if not to_store and _do(world, defs, e, {"type": "satisfy", "need": need}) == "":
		return
	var store = first[0] if not first.is_empty() else null
	if store != null:
		if Fire.touches(defs, store, e.pos):
			var st: Dictionary = first[1]
			_do(world, defs, e, {"type": "take", "item": st.item, "qty": mini(mini(int(st.qty), Lazy.l("res://sim/systems/comfort.gd").fill(world, defs, e, String(st.item)) if prop == "nutrition" else 6), int(first[2]))})   # (0.87: none of the herd's grain past what's free)
			_do(world, defs, e, {"type": "satisfy", "need": need})
		else:
			_walk(world, defs, e, _beside(world, defs, store, e.pos))
		return
	if prop == "hydration":
		var well = home_source(world, defs, home, prop)   # 0.35: a well at home before the stream
		var spot := _beside(world, defs, well, e.pos) if well != null else nearest_drink_spot(world, defs, e.pos)
		if spot.x >= 0:
			_walk(world, defs, e, spot)
		return
	# 0.31 (design 4.3: in a bad spell, survival "by any means... steal food"): with nothing
	# at home, someone in a break goes for another household's store nearby and takes from
	# it. It is theft like the player's (Theft.stolen: seen or found short, the anger, the
	# strained friendships); a hungry villager in their right mind gathers instead.
	if e.in_break and _steal_food(world, defs, e, prop):
		return
	_gather(world, defs, e)


## 1.7.1 (eat_varied): a helping each of what they haven't had lately, from the store at home that has most of it,
## before they sit down to eat (Comfort.table_stop). True while they are on the way there.
static func _for_the_plate(world, defs, e, home: Rect2i, keep: Dictionary, first: Array) -> bool:
	var Comfort = Lazy.l("res://sim/systems/comfort.gd")
	for i in Comfort.TABLE_STOPS:
		var stop: Array = Comfort.table_stop(world, defs, e, home, keep, first)
		if stop.is_empty():
			return false
		if not Fire.touches(defs, stop[0], e.pos):
			return _walk(world, defs, e, _beside(world, defs, stop[0], e.pos))
		var got := false
		for item in stop[1]:
			if _do(world, defs, e, {"type": "take", "item": item, "qty": 1, "at": int(stop[0].id)}) == "":
				got = true
		if not got:
			return false   # (no room for it: they eat what there is)
	return false


## 0.45: a guest at a place that shares its store (or its well) eats and drinks there before
## their own pack or the stream (systems/hospitality.gd). True when that is under way.
static func _as_guest(world, defs, e, need: String, prop: String) -> bool:
	if e.id == world.pc or prop == "":
		return false
	var Host = Lazy.l("res://sim/systems/hospitality.gd")
	var src = Host.store_for(world, defs, e, prop)
	if src == null and prop == "hydration":
		src = Host.well_for(world, defs, e)
	if src == null:
		return false
	if Fire.touches(defs, src, e.pos):
		return _do(world, defs, e, {"type": "satisfy", "need": need}) == ""
	var spot := _beside(world, defs, src, e.pos)
	if spot.x < 0:
		return false
	_walk(world, defs, e, spot)
	return true


## 0.35: a structure in the home area that gives `prop` itself (a well for hydration), or null.
static func home_source(world, defs, home: Rect2i, prop: String):
	if home.size == Vector2i.ZERO:
		return null
	for s in Places.in_area(world, home):   # 0.49: the home's structures, kept (in the world's order: a superset of those inside)
		if home.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) and float(defs.get_def("structures", s.type).get("properties", {}).get(prop, 0.0)) > 0.0:
			return s
	return null


# --- 0.37: the household's priorities, done -----------------------------------------------

const DIVIDE := 0.06
const RITE_SCORE := 0.3           # 0.50: tending the strained land (systems/strain.gd)...
const RITE_PER_SEVERITY := 0.15   # ...more pressing the worse they know it is


## 0.50: the rite, kept beside the home's standing stones if it has them, else anywhere at home
## (0.58: the spell, cast by someone who knows magic).
static func _rite(world, defs, e) -> void:
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	var home := home_area(world, defs, e)
	var home_id := Places.home_id(world, e)
	var sid := String(Strain.cfg(defs).get("shrine", ""))
	for s in world.structures:
		if String(s.type) == sid and Strain.place_at(world, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))) == home_id:
			if not Fire.touches(defs, s, e.pos):
				_walk(world, defs, e, _beside(world, defs, s, e.pos))
				return
			break
	if Strain.place_of(world, defs, e) != home_id:
		if home.size != Vector2i.ZERO:
			_walk(world, defs, e, home.get_center())
		return
	# 0.58: the spell Tend the land (only those who know magic: Strain.rite_wanted), worked standing
	# still a while; one under way goes on (a think while at it doesn't begin it again)
	if Magic.channeling(e, Strain.TEND):
		return
	if Magic.can_cast(world, defs, e, Strain.TEND, e) == "" and Magic.affordable(defs, e, Strain.TEND):
		_do(world, defs, e, {"type": "cast", "spell": Strain.TEND})

## What the rest of `e`'s home is about: goal -> how many (awake, alive, not `e`).
static func _household_goals(world, e) -> Dictionary:
	var out := {}
	var home_id := Places.home_id(world, e)
	for o in Places.members(world, home_id):   # 0.49: the living of the home, in id order (Places.members)
		if o == e or o.kind != "person" or not o.alive or (o.action != null and o.action.type == "sleep"):
			continue
		var g := String(o.ai.get("goal", ""))
		out[g] = int(out.get(g, 0)) + 1
	return out


## 0.50.3: whether someone else of the home is already at `goal`.
static func _someone_at(world, e, _home: Rect2i, goal: String) -> bool:
	for o in Places.members(world, Places.home_id(world, e)):
		if o != e and o.kind == "person" and o.alive and String(o.ai.get("goal", "")) == goal:
			return true
	return false


## Whether someone else of the home is already seeing to its fire.
static func _someone_tending(world, e, home: Rect2i) -> bool:
	var home_id := Places.home_id(world, e)
	for o in Places.members(world, home_id):   # 0.49: the living of the home, in id order (Places.members)
		if o != e and o.kind == "person" and o.alive and String(o.ai.get("goal", "")) == "tend_fire":
			return true
	return false


## 1.3 (fire_whole_village): whether `e` has wood to put on `fire`: in the pack, in the hearth's own
## store, or in any store at home (what _tend_fire takes from). Nothing to burn, nobody stands at it.
static func _wood_for_fire(world, defs, e, home: Rect2i, fire) -> bool:
	if _fuel_count(defs, e.inventory) > 0:
		return true
	if fire != null and fire.has("storage") and _fuel_count(defs, fire.storage) > 0:
		return true
	return Places.fuel_store(world, defs, e, home) != null


## 1.3: the home's fires in use with under FIRE_LOW_HOURS left (how many may be seen to at once).
static func _low_fires(world, defs, home: Rect2i) -> int:
	var n := 0
	for s in Places.fires_in_use(world, defs, home):
		if Fire.hours_left(defs, s) < FIRE_LOW_HOURS:
			n += 1
	return n


## 1.3: the low fire `e` sees to: the fires in use under FIRE_LOW_HOURS, lowest first, one each to
## the household's tenders in id order (so two tenders feed two hearths, not one); the lowest when
## `e` isn't counted among them. Nothing new saved: worked out from the goals as they stand.
static func _fire_to_tend(world, defs, e, home: Rect2i):
	var low := []
	for s in Places.fires_in_use(world, defs, home):
		if Fire.hours_left(defs, s) < FIRE_LOW_HOURS:
			low.append(s)
	if low.size() <= 1:
		return low[0] if not low.is_empty() else _home_fire(world, defs, home)
	low.sort_custom(func(a, b): return Fire.hours_left(defs, a) < Fire.hours_left(defs, b) or (Fire.hours_left(defs, a) == Fire.hours_left(defs, b) and int(a.id) < int(b.id)))
	var rank := 0
	for o in Places.members(world, Places.home_id(world, e)):
		if o == e:
			break
		if o.kind == "person" and o.alive and String(o.ai.get("goal", "")) == "tend_fire":
			rank += 1
	return low[mini(rank, low.size() - 1)]


const WATER_CARRY := 8

## Water for the store: drawn at a well at home, else the nearest water; carried home by the armful.
static func _stock_water(world, defs, e, item: String) -> void:
	var home := home_area(world, defs, e)
	var store = _home_store(world, defs, e, home)
	if store == null or item == "":
		return
	if Inventory.count(e.inventory, item) >= WATER_CARRY:
		var into = Places.water_into(world, defs, e, home, item)   # 0.63: the hut with the least water
		if into == null:
			return
		if Fire.touches(defs, into, e.pos):
			_do(world, defs, e, {"type": "store", "item": item, "qty": Inventory.count(e.inventory, item) - 2, "at": int(into.id)})
		else:
			_walk(world, defs, e, _beside(world, defs, into, e.pos))
		return
	var well = home_source(world, defs, home, "hydration")
	var pid := "draw_water_well" if well != null and defs.has("processes", "draw_water_well") else gather_for(defs, item)
	if pid == "":
		return
	if Work.check(world, defs, e, pid).why == "":
		_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	elif well != null:
		_walk(world, defs, e, _beside(world, defs, well, e.pos))
	else:
		var tag := String(defs.get_def("processes", pid).get("requires", {}).get("terrain_tag", ""))
		var spot := _nearest_tag_spot(world, defs, e.pos, tag, pid, e) if tag != "" else Vector2i(-1, -1)
		if spot.x >= 0:
			_walk(world, defs, e, spot)


const SUPPLY_CARRY := 6

## 0.45: the store at home holding `item` nearest `e` (any store there, not only the one by
## their bed: the player's poles were in the other hut), or null.
static func supply_store(world, defs, e, home: Rect2i, item: String):
	var best = null
	var best_d := INF
	var from: Vector2i = e.pos if e.pos != null else home.get_center()
	for s in Places.stores(world, defs, home):
		if Inventory.count(s.storage, item) <= 0:
			continue
		var d: float = (Vector2(s.pos[0], s.pos[1]) - Vector2(from)).length()
		if d < best_d:
			best = s
			best_d = d
	return best


## 0.45: whether `e` could bring `item` to a plan at all: they carry some, a store at home
## has some, or the land gives it in this season to what they have (a tool, the skill, the
## teaching: everything Work.check asks but where they stand).
## 0.86 (systems/supply.gd): the land gives it only where a source is in reach of home (the hour's
## `Supply.sources`), and by any of its gatherings (rubble as well as rock).
static func can_supply(world, defs, e, item: String, home: Rect2i) -> bool:
	if Inventory.count(e.inventory, item) > 0 or supply_store(world, defs, e, home, item) != null:
		return true
	var pid := supply_gather(world, defs, e, item, home)
	if pid == "":
		return false
	return Inventory.room_for(defs, e, item) >= _per_round(defs, pid, item) or _can_put_away(world, defs, e, home)   # (room for a round, or what to make room with)


## 0.86: the gathering `e` would bring `item` to a plan by: the first of its gatherers with a source
## in reach of home this hour (Supply.sources) that they could do; "" if none.
static func supply_gather(world, defs, e, item: String, home: Rect2i) -> String:
	for pid in Lazy.l(SUPPLY).sources(world, defs, home, item):
		if could_do(world, defs, e, String(pid)):
			return String(pid)
	return ""


## 0.86: where `e` gathers by `pid`: the nearest spot from where they stand, else from home's middle
## (Supply.sources found it from there).
static func supply_spot(world, defs, e, pid: String, home: Rect2i) -> Vector2i:
	var tag := String(defs.get_def("processes", pid).get("requires", {}).get("terrain_tag", ""))
	if tag == "":
		return Vector2i(-1, -1)
	var spot := _nearest_tag_spot(world, defs, e.pos, tag, pid, e)
	if spot.x < 0 and home.size != Vector2i.ZERO:
		spot = _nearest_tag_spot(world, defs, home.get_center(), tag, pid, e)
	return spot


## 0.45: Work.check's requirements of `pid` that walking to the place doesn't meet.
static func could_do(world, defs, e, pid: String) -> bool:
	var d: Dictionary = defs.get_def("processes", pid)
	var req: Dictionary = d.get("requires", {})
	if req.has("season") and not Clock.season(world.time, defs.config.calendar) in req.season:
		return false
	if Tools.needs_tool(defs, d) and not Tools.available(world, defs, e, d):   # 0.54.2: carried, or free in a store at home
		return false
	if req.has("skill_level") and float(e.skills.get(String(d.get("skill", "")), 0.0)) < float(req.skill_level):
		return false
	if bool(req.get("taught", false)) and not Work.knows_skill(defs, e, String(d.get("skill", ""))):
		return false
	if not Knowledge.can_make(defs, e, pid):   # 0.68
		return false
	return true


## What a round of `pid` gives of `item` (at least 1).
static func _per_round(defs, pid: String, item: String) -> int:
	if pid == "":
		return 1
	for o in defs.get_def("processes", pid).get("outputs", []):
		if String(o.item) == item:
			return maxi(1, int(o.qty))
	return 1


## Materials for a building planned at home: from a store at home if one has them, else from
## the land; brought to the plan (the build command delivers them, and works on it).
## 0.45: any store at home (nearest first); what's carried is brought when no more is to be
## had or the pack won't take another round; a pack too full to gather is put away first.
## 0.98 (pole_loop; the designer: "villagers loop fetching/putting back poles for a planned
## raft"): what is carried for the plan is held as a craft's fetched inputs are (`hold`, the 0.43
## guard), so the next think's putting away doesn't send it home (seven housemates each took
## poles from the store and put them back ten minutes later, some three times, before one
## brought them all); and a plan's item has one supplier (Claims.SUPPLY_HANDS: the rest supply
## other items or plans, or bring only what they already carry, `only_carried`).
## Ties and cost: the 0.43 fetch hold (`ai.fetched`, read by putting away and the churn guard)
## and the claims board; a dictionary write when something is taken or carried for a plan.
static func _supply_plan(world, defs, e, plan_id: int, item: String, only_carried := false) -> void:
	var pl = Building.get_plan(world, plan_id)
	if pl == null:
		return
	var need: int = int(Building.missing(defs, pl).get(item, 0))
	if need <= 0:
		return
	var home := home_area(world, defs, e)
	var carried := Inventory.count(e.inventory, item)
	if carried > 0:
		hold(world, e, item, mini(carried, need))
	if only_carried:
		if carried <= 0:
			return
		if Building.beside_plan(defs, pl, e):
			_do(world, defs, e, {"type": "build", "plan": plan_id})
		else:
			var fp0: Array = defs.get_def("structures", pl.type).footprint
			_walk(world, defs, e, Places.free_beside(world, Rect2i(pl.pos[0], pl.pos[1], fp0[0], fp0[1]), e.pos, true))
		return
	var store = supply_store(world, defs, e, home, item)
	var in_store: int = Inventory.count(store.storage, item) if store != null else 0
	var room := Inventory.room_for(defs, e, item)
	var pid := supply_gather(world, defs, e, item, home)   # 0.86: any of its gatherings with a source in reach (systems/supply.gd)
	var gatherable: bool = pid != ""
	var no_more: bool = in_store == 0 and (not gatherable or room < _per_round(defs, pid, item))
	if carried > 0 and (carried >= mini(need, SUPPLY_CARRY * Carts.armful(world, defs, e)) or room <= 0 or no_more):   # (0.65: a cart's armful while pushing one)
		if Building.beside_plan(defs, pl, e):   # 0.63: this plan, whichever else is beside them
			_do(world, defs, e, {"type": "build", "plan": plan_id})
		else:
			var fp: Array = defs.get_def("structures", pl.type).footprint
			_walk(world, defs, e, Places.free_beside(world, Rect2i(pl.pos[0], pl.pos[1], fp[0], fp[1]), e.pos, true))   # 0.44: a bridge's built sections are somewhere to stand
		return
	if in_store > 0 and room > 0:
		if Fire.touches(defs, store, e.pos):
			if _do(world, defs, e, {"type": "take", "item": item, "qty": mini(mini(need - carried, in_store), room), "at": int(store.id)}) == "":
				hold(world, e, item, mini(Inventory.count(e.inventory, item), need))   # 0.98: held for the plan
		else:
			_walk(world, defs, e, _beside(world, defs, store, e.pos))
		return
	if not gatherable:
		return
	if room < _per_round(defs, pid, item):
		_put_away(world, defs, e)   # (Maud stood nine hours by the wood with a full pack)
		return
	if Work.check(world, defs, e, pid).why == "":
		_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	else:
		var spot := supply_spot(world, defs, e, pid, home)
		if spot.x >= 0:
			_walk(world, defs, e, spot)


## Keep cast on the home store (the caster pays from their water, as ever: magic needs balance).
static func _keep_store(world, defs, e, store_id := -1) -> void:
	var store = keep_store_of(world, defs, e, store_id)
	if store == null:
		return
	if Fire.touches(defs, store, e.pos):
		_do(world, defs, e, {"type": "cast", "spell": Priorities.KEEP})
	else:
		_walk(world, defs, e, _beside(world, defs, store, e.pos))


## 0.43: the store Keep is for (Priorities.keep_target), else the home store.
static func keep_store_of(world, defs, e, store_id: int):
	for s in Places.stores(world, defs, home_area(world, defs, e)):
		if int(s.id) == store_id:
			return s
	return _home_store(world, defs, e, home_area(world, defs, e))


## A weapon for someone unarmed before the wolves come: a spear, made at the home fire.
static func _arm(world, defs, e) -> void:
	var home := home_area(world, defs, e)
	var store = _home_store(world, defs, e, home)
	# 0.42 (systems/arms.gd): what they want next; one the home store holds is taken from it.
	# 0.58: any store at home (the armoury), the nearest holding it.
	var stock: Array = Places.stock_from(world, defs, home, store) if store != null else []
	var want: Dictionary = Lazy.l("res://sim/systems/arms.gd").want(defs, e, stock, Clock.season(world.time, defs.config.calendar))
	if want.is_empty():
		return
	if String(want.pid) == "":
		if store == null:
			return
		# 1.3 (fetch_best, playtest: "a bit of a loop of taking a spear out/putting it away"): the
		# finest of it at home, whichever store that is in: `want` weighed that one. (The plainest
		# was taken: no better than their own, so it went back, and they wanted the fine one again.)
		_fetch_home(world, defs, e, home, store, String(want.item), 1, Lazy.l("res://sim/systems/arms.gd").finest(stock, String(want.item)))   # 0.43: room made for it first
		return
	var pid := String(want.pid)   # 0.41: the nimble make a sling
	if not defs.has("processes", pid):
		return
	var d: Dictionary = defs.get_def("processes", pid)
	for i in d.inputs:
		var short: int = int(i.qty) - Inventory.count(e.inventory, i.item)
		if short <= 0:
			continue
		if store != null and _fetch_home(world, defs, e, home, store, String(i.item), short):   # 0.43: all of it, held for the craft (0.58: from any store at home)
			return
		var gpid := gather_for(defs, i.item)
		if gpid != "" and Work.check(world, defs, e, gpid).why == "":
			_do(world, defs, e, {"type": "work", "process": gpid, "repeat": false})
		elif gpid != "":
			var tag := String(defs.get_def("processes", gpid).get("requires", {}).get("terrain_tag", ""))
			var spot := _nearest_tag_spot(world, defs, e.pos, tag, gpid, e) if tag != "" else Vector2i(-1, -1)
			if spot.x >= 0:
				_walk(world, defs, e, spot)
		return
	var aw := String(Work.check(world, defs, e, pid).why)
	if aw == "":
		if to_workshop(world, defs, e, pid):
			return   # 0.57: to the bench first
		_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	elif aw == Lazy.l(OAK).TREE_WHY:   # 0.95: a sung weapon is sung beside a living tree: to the one nearest home first
		_to_tree(world, defs, e)
	else:
		var fire = _home_fire(world, defs, home)
		if fire != null:
			_walk(world, defs, e, _beside(world, defs, fire, e.pos))


## 0.95: to stand beside the living tree nearest home (Oaksong.tree_spot, the rule the hourly tier
## and the day step use), for a sung work; idle when there is none or no way there.
static func _to_tree(world, defs, e) -> void:
	var ts: Vector2i = Lazy.l(OAK).tree_spot(world, defs, Lazy.l(OAK).home_from(world, e))
	if ts.x < 0 or ts == e.pos or not _walk(world, defs, e, ts):
		_idle(world, defs, e)


## 0.57 (playtest: "Villagers don't seem to use the workshop to make anything"): a craft its skill's
## workshop helps (Buildings: `craft_pace`, `craft_levels`, for the skills it `serves`) is made
## beside it, as the player has to stand there for it: in the bubble they made it wherever they
## had fetched what it takes, beside the store, so a workshop across the yard never counted for
## anything they made (away from the player, and in the day step, a workshop at home counts as
## it always did). True when they set off for it (the work waits for their arrival); false when
## there's none at home, they are beside one, the craft has a station of its own (a loom, a
## fire), or no way there.
static func to_workshop(world, defs, e, pid: String) -> bool:
	if e.pos == null or e.tier != 1 or world.skipping or not defs.has("processes", pid):
		return false
	var d: Dictionary = defs.get_def("processes", pid)
	if String(d.get("kind", "")) != "craft" or d.get("requires", NO_BENCH).has("station") or d.get("sings_tree", false):   # (0.95: a sung work, beside its tree)
		return false
	var skill := String(d.get("skill", ""))
	var B = Lazy.l("res://sim/systems/buildings.gd")
	if B.beside(world, defs, e, "craft_pace", skill) > 0.0 or B.beside(world, defs, e, "craft_levels", skill) > 0.0:
		return false
	var best = null
	var best_d := 1 << 30
	for s in B.at_home(world, defs, home_area(world, defs, e), "craft_pace") + B.at_home(world, defs, home_area(world, defs, e), "craft_levels"):
		if not B.serves(defs, s.type, skill):
			continue
		var dd := maxi(absi(int(s.pos[0]) - e.pos.x), absi(int(s.pos[1]) - e.pos.y))
		if dd < best_d:
			best = s
			best_d = dd
	if best == null:
		return false
	var to := _beside(world, defs, best, e.pos)
	if to.x < 0 or to == e.pos:
		return false
	return _walk(world, defs, e, to)


## 0.37: the gathering that practises a villager's life aim (a skill to master), or "": the
## first gathering of that skill in season (Purpose.goal_of: kind skill_level).
## 0.46: or of `skill` (their focus, systems/leanings.gd), when one is given.
const FOCUS_SCORE := 0.12   # a spare hour at what they lean to: below an aim (0.2), above idling

static func aim_process(world, defs, e, skill := "") -> String:
	var sk := skill
	if sk == "":
		var Purpose = Lazy.l("res://sim/systems/purpose.gd")
		var g: Dictionary = Purpose.goal_of(e)
		if g.is_empty() or not defs.has("goals", String(g.get("id", ""))) or not String(defs.get_def("goals", String(g.id)).kind) in ["skill_level", "skill"]:
			return ""
		sk = String(g.get("skill", ""))
	if sk == "":
		return ""
	var season := Clock.season(world.time, defs.config.calendar)
	var can := []
	for pid in _gathers_by(defs, sk):   # 0.49 (speed): the skill's gatherings, worked out once (a scan of every process, twice a think)
		var pd: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = pd.get("requires", {})
		if req.has("season") and not season in req.season:
			continue
		if Tools.needs_tool(defs, pd) and not Tools.available(world, defs, e, pd):   # 0.54.2: a pickaxe carried or free at home
			continue
		can.append(pid)
	return Lazy.l("res://sim/systems/practice.gd").pick(world, defs, e, sk, can)   # 1.6 (full_pack_home): what home can use first


## 0.49: the gathering processes of a skill that need a terrain tag, in the data's order: fixed
## by the definitions.
static var _gathers_of := [null, {}]

static func _gathers_by(defs, sk: String) -> Array:
	if not is_same(_gathers_of[0], defs):
		_gathers_of = [defs, {}]
	var got = _gathers_of[1].get(sk)
	if got == null:
		got = []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("skill", "")) == sk and String(d.kind) == "gather" and d.get("requires", {}).has("terrain_tag") and not d.get("tracks", false):   # (1.1: looking for tracks brings nothing home: no aim's practice)
				got.append(pid)
		_gathers_of[1][sk] = got
	return got


## A gathering where the land gives it: here if it can be done here, else the nearest spot.
## 0.50 (systems/land.gd): the ground at hand is worked hard and better is within the land's
## range: walk there instead (true). Not when the better spot is where they already are.
static func _go_for_better(world, defs, e, pid: String) -> bool:
	var c := Work.check(world, defs, e, pid)
	if c.source == null or not Work.Land.poor(world, defs, pid, c.source):
		return false
	var tag := String(defs.get_def("processes", pid).get("requires", {}).get("terrain_tag", ""))
	var spot := _nearest_tag_spot(world, defs, e.pos, tag, pid, e)
	if spot.x < 0 or (spot - e.pos).length() <= 2.0:
		return false
	return _walk(world, defs, e, spot)


static func _gather_by(world, defs, e, pid: String) -> void:
	if pid == "":
		return
	if not Lazy.l("res://sim/systems/practice.gd").fills(world, defs, e) and (_food_carried(defs, e) > PACK_FOOD or _fuel_count(defs, e.inventory) >= FUEL_RUN * Carts.armful(world, defs, e) or (_heavy(defs, e) and _can_put_away(world, defs, e, home_area(world, defs, e)))):   # (0.50: or an armful of anything gathered)
		_put_away(world, defs, e)
		return
	if Tools.fetch_step(world, defs, e, pid):
		return   # 0.54.2: the household's tool for it from the store first
	if Work.check(world, defs, e, pid).why == "":
		if not _go_for_better(world, defs, e, pid):   # 0.50: worked-out ground at hand, better within reach
			_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
		return
	var tag := String(defs.get_def("processes", pid).get("requires", {}).get("terrain_tag", ""))
	var spot := _nearest_tag_spot(world, defs, e.pos, tag, pid, e) if tag != "" else Vector2i(-1, -1)
	if spot.x >= 0:
		_walk(world, defs, e, spot)


const STEAL_REACH := 30

static func _steal_food(world, defs, e, prop: String) -> bool:
	var Theft = Lazy.l("res://sim/systems/theft.gd")
	var best = null
	var best_d := 1e9
	for st in world.structures:
		if not Places.is_store(defs, st) or not _has_prop(defs, st.storage, prop) or Theft.owner(world, defs, st, e) == "":
			continue
		var d: float = (Vector2(st.pos[0], st.pos[1]) - Vector2(e.pos)).length()
		if d < best_d and d <= STEAL_REACH:
			best = st
			best_d = d
	if best == null:
		return false
	if not Fire.touches(defs, best, e.pos):
		return _walk(world, defs, e, _beside(world, defs, best, e.pos))
	for item in best.storage.duplicate():
		if defs.get_def("items", item.item).get("properties", {}).get(prop, 0.0) > 0.0:
			_do(world, defs, e, {"type": "take", "item": item.item, "qty": mini(int(item.qty), 4), "steal": true, "thief": true})
			break
	_do(world, defs, e, {"type": "satisfy", "need": "food"})
	return true


## Gathers food where it can be found (the nearest place in season, not picked clean).
## Before winter, food that keeps comes first.
static func _gather(world, defs, e) -> void:
	for pid in household_foods(world, defs, e):   # 0.46: not more of what won't keep than home can use
		var d: Dictionary = defs.get_def("processes", pid)
		if d.kind != "gather" or not _makes_food(defs, d):
			continue
		var c := Work.check(world, defs, e, pid)
		if c.why == "":
			# 0.50 (systems/land.gd): worked-out ground at hand, and better within reach: go there
			if c.source != null and Work.Land.poor(world, defs, pid, c.source):
				var better := _nearest_food_spot(world, defs, e)
				if better.x >= 0 and (better - e.pos).length() > 2.0:
					_walk(world, defs, e, better)
					return
			_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
			return
	var spot := _nearest_food_spot(world, defs, e)
	if spot.x >= 0:
		_walk(world, defs, e, spot)
	else:
		Lazy.l("res://sim/systems/catching.gd").nothing(world, e)
		_bench(world, e, "gather_food")   # 1.6 (no_empty_errands): none in reach after all: something else for a while


static func _put_away(world, defs, e) -> void:
	# 0.37: into whichever store at home can take each thing (Places.store_for): a full hut's
	# store left Orrin trying to put his milk away all day while the new hut's stood empty.
	var home := home_area(world, defs, e)
	var todo := _to_put_away(world, defs, e)
	# 0.97 (the designer's world: Hulda and Mabel paced between the root cellar and the hut all
	# day): what goes in a store within reach goes first. With a full pack at the cellar, the first
	# thing listed (firewood, the hut's) sent them to the hut, where cooking sent them back to the
	# cellar, with the meat, roots, and bread that belonged in it still in their packs.
	var here := []
	var rest := []
	for st in todo:
		var s0 = Places.store_for(world, defs, e, home, String(st[0]))
		if s0 == null:
			continue
		(here if Fire.touches(defs, s0, e.pos) else rest).append(st)
	for st in here + rest:
		var s = Places.store_for(world, defs, e, home, String(st[0]))
		if s == null:
			continue
		if not Fire.touches(defs, s, e.pos):
			_walk(world, defs, e, _beside(world, defs, s, e.pos))
			return
		var purse: Dictionary = Lazy.l("res://sim/systems/pouch.gd").take_cmd(world, defs, e, s)   # 0.68: at the store, a pouch for the coin they carry
		if not purse.is_empty():
			_do(world, defs, e, purse)
		var belt: Dictionary = Lazy.l("res://sim/systems/belt.gd").take_cmd(world, defs, e, s)   # 0.92: and a belt for the draught they carry
		if not belt.is_empty():
			_do(world, defs, e, belt)
		_do(world, defs, e, {"type": "store", "item": String(st[0]), "qty": int(st[1]), "at": int(s.id)})   # (0.40: that store, by name: a granary may stand beside the hut)


## What a pack holds that belongs in the store: [[item, qty], ...]: food beyond a little, fuel
## beyond a few logs, and from a laden pack (slice 6: felled timber) its fuel and materials
## (0.50: and whatever a gathering gave, `gathered`: an aim's hay).
static func _to_put_away(world, defs, e) -> Array:
	var out := []
	var heavy := _heavy(defs, e)
	var held: Dictionary = _held(world, e)   # 0.43: a craft's inputs, fetched for it, stay
	if not held.is_empty():
		held = held.duplicate()
	for st0 in e.inventory:
		var st: Dictionary = st0
		if held.has(st.item):
			var keep_n := mini(int(st.qty), int(held[st.item]))
			held[st.item] = int(held[st.item]) - keep_n
			if keep_n >= int(st.qty):
				continue
			st = {"item": st.item, "qty": int(st.qty) - keep_n}
		var d: Dictionary = defs.get_def("items", st.item)
		var props: Dictionary = d.get("properties", {})
		if props.get("nutrition", 0.0) > 0.0:
			var keep := 4 if st.item == e.inventory[0].item else 0
			if st.qty > keep:
				out.append([st.item, st.qty - keep])
		elif props.get("fuel", 0.0) > 0.0 and (st.qty > 4 or heavy):
			out.append([st.item, st.qty - (0 if heavy else 4)])
		elif heavy and ("material" in d.get("tags", []) or gathered(defs, String(st.item))):   # (0.50: and what the land gave: hay)
			out.append([st.item, st.qty])
		elif Lazy.l("res://sim/systems/cattle.gd").goes_home(defs, String(st.item)):   # 0.70: a hide, leather
			out.append([st.item, st.qty])
		elif "herb" in d.get("tags", []) and not e.skills.has("medicine"):   # 0.46: rare berries and woundwort, for the household's healer
			out.append([st.item, st.qty])
		elif d.has("light"):   # 1.6.2: torches made for the household, but the one they may light for themselves
			var ln := int(st.qty) - LIGHTS_KEPT - int(e.ai.get("trip_kit", {}).get(String(st.item), 0))
			if ln > 0:
				out.append([st.item, ln])
		elif d.has("remedy"):   # 0.46: remedies on the household's shelf, where anyone can reach them
			var rn: int = Lazy.l("res://sim/systems/remedies.gd").keep_back(defs, String(st.item), int(st.qty))   # 0.89: one healing draught stays in the pack
			if rn > 0:
				out.append([st.item, rn])
		elif String(st.item) in ["written_plan", "spell_scroll", "written_map"] and not String(e.ai.get("goal", "")) in ["write_plan", "cartographer"] and not e.ai.has("trader"):   # (0.69.1: a scroll too)
			out.append([st.item, st.qty])   # 0.68: a plan written (or bought) goes on the household's shelf (systems/calligraphy.gd)
		elif "retting" in d.get("tags", []) and String(e.ai.get("goal", "")) != "ret_hemp":
			out.append([st.item, st.qty])   # 0.68: hemp lifted from the water, home to be beaten (systems/hemp.gd)
		elif not String(e.ai.get("goal", "")) in CLOTH_GOALS and _kept_home(defs, String(st.item), e):
			out.append([st.item, st.qty])   # 0.61: a hide (stitched from the store's pelts, or off a hunt) for the household's shelf
		elif not String(e.ai.get("goal", "")) in CLOTH_GOALS and Lazy.l("res://sim/systems/textiles.gd").is_textile(defs, String(st.item)):
			# 0.55: wool, yarn, cloth and spare garments carried off the textiles job go home, where
			# a housemate making the cloak can reach them (Wynn kept two lengths of cloth in her pack
			# for good while Corbin spun more).
			var n: int = int(st.qty) - (1 if String(st.item) in Needs.worn(defs, e).values() or Clothes.in_outfit(e, String(st.item)) else 0)   # (0.79: or their seasonal outfit's, under the armour)
			if n > 0:
				out.append([st.item, n])
	if String(e.ai.get("goal", "")) != "longing":   # 1.6: what they made, onto the household's shelf (systems/longing.gd)
		for made in Lazy.l(LONGING).to_shelve(e):
			if not out.any(func(r): return String(r[0]) == String(made[0])):
				out.append(made)
	out.append_array(Lazy.l("res://sim/systems/arms.gd").spare(defs, e))   # 0.42: gear they don't use (a smith's second cap) goes to the store for a housemate
	out.append_array(Tools.spares(defs, e))   # 0.54.2: tools beyond the one held, and one made for the household
	out.append_array(Carts.to_return(world, defs, e))   # 0.65: the household's cart, its haul done, back in a store for a housemate
	var Pouch = Lazy.l("res://sim/systems/pouch.gd")
	if Pouch.worn(defs, e) != "":   # 0.68: the worn pouch and the coin in it are never put away (none worn: the list as it was)
		var kept := []
		for row in out:
			var n: int = Pouch.keep_back(defs, e, String(row[0]), int(row[1]))
			if n > 0:
				kept.append([row[0], n] + (row.slice(2) if row.size() > 2 else []))
		out = kept
	var Belt = Lazy.l("res://sim/systems/belt.gd")
	if Belt.worn(defs, e) != "":   # 0.92: the worn belt and the potions on it are never put away (none worn: the list as it was)
		var kept_b := []
		for row in out:
			var n: int = Belt.keep_back(defs, e, String(row[0]), int(row[1]))
			if n > 0:
				kept_b.append([row[0], n] + (row.slice(2) if row.size() > 2 else []))
		out = kept_b
	if not world._chest_at.is_empty():   # 0.99 (systems/chest.gd): an owner's spare good things wait for their chest, not the household's store
		var Chest = Lazy.l("res://sim/systems/chest.gd")
		var kept_c := []
		for row in out:
			var n: int = Chest.keep_back(world, defs, e, String(row[0]), int(row[1]))
			if n > 0:
				kept_c.append([row[0], n] + (row.slice(2) if row.size() > 2 else []))
		out = kept_c
	return out


const LIGHTS_KEPT := 1   # torches someone keeps in their pack, whoever made them


## 1.6.2: a bundle of torches in the pack, beyond their own. (Since people make things for their own sake,
## somebody made 23 and carried them all: nothing took them home, and a full pack can take no milk.)
static func _spare_lights(defs, e) -> bool:
	for st in e.inventory:
		if int(st.qty) >= SPARE_LIGHTS and defs.get_def("items", String(st.item)).has("light") and int(st.qty) > LIGHTS_KEPT + int(e.ai.get("trip_kit", {}).get(String(st.item), 0)):
			return true
	return false


const SPARE_LIGHTS := 4   # ...taken home for their own sake from this many


## 0.46: carrying remedies (brewed for the shelf, or left over): they go to the store at home.
static func _remedies_carried(defs, e) -> bool:
	return Lazy.l("res://sim/systems/remedies.gd").to_shelf(defs, e)   # 0.89: beyond the healing draught they keep


## 0.61: carrying something the household keeps up by a home craft (a hide: systems/home_crafts.gd).
static func _home_made(defs, e) -> bool:
	var HC = Lazy.l("res://sim/systems/home_crafts.gd")
	for st in e.inventory:
		if HC.is_kept(defs, String(st.item)) and not _is_kit(defs, String(st.item), e):
			return true
	return false


## A home craft's output that goes on the household's shelf: not kit carried for the road. 0.94: a
## tent (the hide tent is kept by households) stays in the pack that carries it, as a belt does:
## put away, a band's people stashed theirs before setting out and camped with none
## (check_orders079). The household's want counts packs, so it is still the household's.
## 1.2: a sumpter pack (a home craft, kept by a household that sends bands out) is kit while drawn for a
## trip (on `ai.trip_kit`, TripKit, gone when the trip ends): then it goes back on the shelf.
static func _kept_home(defs, item: String, e = null) -> bool:
	return Lazy.l("res://sim/systems/home_crafts.gd").is_kept(defs, item) and not _is_kit(defs, item, e)


static func _is_kit(defs, item: String, e = null) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	if "camp" in d.get("tags", []):
		return true
	return e != null and float(d.get("carry_mult", 1.0)) > 1.0 and int(e.ai.get("trip_kit", {}).get(item, 0)) > 0


## 0.42: carrying gear they don't use (Arms.spare).
static func _spare_gear(defs, e) -> bool:
	return not Lazy.l("res://sim/systems/arms.gd").spare(defs, e).is_empty()


const PRESERVE_SCORE := 0.33
const MEAL_SCORE := 0.34   # 0.84 (folk): the day's meals cooked (systems/preserve.gd meal_job): just above laying by
const PUT_AWAY_SCORE := 0.32
## 0.72.1 (the playtest's day-339 save: a milker carried the morning's twenty milk off to a
## day's other work and it rotted in the pack, five times in ten days): putting away rises by up
## to this as food that won't keep (fresh under Preserve.SPOILS_WITHIN) goes off in the pack,
## from a quarter of its life to three quarters (0.42 at most: below a pressing laying-by, so
## the one laying it by keeps what they fetched).
const PUT_SPOILING := 0.1


## 0.72.1: how far the pack's food that won't keep has gone off, of what would be put away
## (more than a snack of it): 0 under a quarter of its life, 1 at three quarters.
static func _going_off(world, defs, e) -> float:
	var worst := 0.0
	for row in _to_put_away(world, defs, e):
		if int(row[1]) <= 4:
			continue
		var sp: Dictionary = defs.get_def("items", String(row[0])).get("spoilage", NO_BENCH)
		if sp.is_empty() or float(sp.fresh_for_hours) > Preserve.SPOILS_WITHIN:
			continue
		for st in e.inventory:
			if st.item == row[0]:
				worst = maxf(worst, float(st.get("spoil", 0.0)) / float(sp.fresh_for_hours))
	return clampf((worst - 0.25) / 0.5, 0.0, 1.0)


## Whether any of that has a store at home to go into.
static func _can_put_away(world, defs, e, home: Rect2i) -> bool:
	for st in _to_put_away(world, defs, e):
		if Places.store_for(world, defs, e, home, String(st[0])) != null:
			return true
	return false


## Drying what won't keep (0.28): the food from the store, to the rack, the work; the dried
## food goes back by the usual putting away.
static func _preserve(world, defs, e, meal := false) -> void:
	var home := home_area(world, defs, e)
	var store = _home_store(world, defs, e, home)
	var j := Preserve.meal_job(world, defs, e, home, store) if meal else Preserve.job(world, defs, e, home, store)   # 0.84 (folk): a meal at the fire, the same way
	var rack = Preserve.station_for(world, defs, home, j) if not j.is_empty() else null   # 0.40: the rack, or the smokehouse
	var anywhere: bool = not j.is_empty() and String(j.station) == Preserve.ANYWHERE   # 0.72.1: churning, wherever they are
	if j.is_empty() or (rack == null and not anywhere):
		return
	for w in [{"item": String(j.item), "qty": int(j.qty)}] + j.get("extra", []):   # (0.40: and a firewood for the smoke)
		if Inventory.count(e.inventory, String(w.item)) < int(w.qty):
			var ps = Places.store_with(world, defs, home, String(w.item), e.pos, store)   # 0.58: the store at home that has it (the cellar's meat, the storehouse's wood)
			if ps == null:
				return
			if Fire.touches(defs, ps, e.pos):
				# 0.72.1: held for the work (ai.fetched), as a craft's inputs are: milk going off
				# made putting away (PUT_SPOILING) send what was fetched for the cheese straight back.
				_fetch(world, defs, e, ps, String(w.item), int(w.qty) * Preserve.BATCHES)
			else:
				_walk(world, defs, e, _beside(world, defs, ps, e.pos))
			return
	if Work.check(world, defs, e, String(j.pid)).why == "":
		_do(world, defs, e, {"type": "work", "process": String(j.pid), "repeat": false})
	elif rack != null:
		_walk(world, defs, e, _beside(world, defs, rack, e.pos))
	elif store != null and not Fire.touches(defs, store, e.pos):
		_walk(world, defs, e, _beside(world, defs, store, e.pos))   # (ANYWHERE: home to the store)


static func _tend_fire(world, defs, e) -> void:
	var home := home_area(world, defs, e)
	var fire = _fire_to_tend(world, defs, e, home)   # 1.3: one low hearth each, not all on the lowest
	if fire == null:
		return
	var fuel := _fuel_count(defs, e.inventory)
	var want := fire_top_up(world, defs, home)
	# 0.79: beside the hearth with its woodpile (the hut's own store) in reach, the top-up goes on
	# straight from it, the pack's first: a few days' wood is never carried.
	var pile = _woodpile(world, defs, e, home, e.pos)
	if Fire.touches(defs, fire, e.pos) and (fuel > 0 or pile != null):
		# 0.37: this fire, by name: "the nearest" fed a new hut next to the campfire that
		# was low, which stayed low, and four weeks of firewood went into the hut.
		var cmd := {"type": "feed_fire", "qty": want if pile != null else mini(fuel, want), "fire": int(fire.id)}
		if pile != null:
			cmd["from"] = int(pile.id)
		_do(world, defs, e, cmd)
		return
	if fuel > 0:
		_walk(world, defs, e, _beside(world, defs, fire, e.pos))
		return
	if fire.has("storage") and _fuel_count(defs, fire.storage) > 0:
		_walk(world, defs, e, _beside(world, defs, fire, e.pos))   # 0.79: the hearth's own store has wood: there, and on from it
		return
	var store = Places.fuel_store(world, defs, e, home)   # 0.50 (firewood): wood in any store at home, the bed's first
	if store != null:
		for st in store.storage:
			if defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0) > 0.0:
				if _make_room(world, defs, e, String(st.item)):
					return   # 0.96: room made first, wherever they stand (the lamp's loop: see _tend_lamp)
				break
		if Fire.touches(defs, store, e.pos):
			for st in store.storage.duplicate():
				if defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0) > 0.0:
					if _make_room(world, defs, e, String(st.item)):
						return   # 0.50 (firewood): no room in the pack for the wood: things away first
					# 0.79: as much of the top-up as the pack has room for (never less than a pack's worth, as before)
					var n: int = maxi(FIRE_FEED, mini(want, Inventory.room_for(defs, e, String(st.item))))
					_do(world, defs, e, {"type": "take", "item": st.item, "qty": mini(st.qty, n)})
					return
		else:
			_walk(world, defs, e, _beside(world, defs, store, e.pos))
		return
	if woods_unsafe(world, defs):
		_shelter(world, defs, e)   # 0.31: not into the woods after dark in wolf season; wood at first light
	elif _make_room(world, defs, e, "chop_firewood", true):
		return
	elif Work.check(world, defs, e, "chop_firewood").why == "":
		_do(world, defs, e, {"type": "work", "process": "chop_firewood", "repeat": false})
	else:
		var spot := _nearest_tag_spot(world, defs, e.pos, "forest", "chop_firewood", e)
		if spot.x >= 0:
			_walk(world, defs, e, spot)


## 0.79: the firewood a hearth at `home` is given when it is seen to: FIRE_TOP_UP, or while the stores
## at home are short, an even share of what they hold among the fires in use (so one hearth never
## takes the wood another needs), and never less than FIRE_FEED (a top-up as it always was).
static func fire_top_up(world, defs, home: Rect2i) -> int:
	var fires: int = maxi(1, Places.fires_in_use(world, defs, home).size())
	return clampi(Priorities.fuel_in(defs, Places.stock(world, defs, home)) / fires, FIRE_FEED, FIRE_TOP_UP)


## 0.79: a store of `e`'s home within reach of `pos` holding firewood (the hut's own, by its hearth), or null.
static func _woodpile(world, defs, e, home: Rect2i, pos: Vector2i):
	for s in Places.fuel_stores(world, defs, e, home):
		if Fire.touches(defs, s, pos):
			return s
	return null


## 0.50.3: a home's standing torch fed: wood from the pack, else a few from a store at home
## (never chopped for it: the woodpile is its own want), then beside the lamp. 0.72.1: a log
## a torch (LAMP_NIGHT; 0.79: four); from the store, that for each torch wanting it tonight.
static func _tend_lamp(world, defs, e) -> void:
	var home := home_area(world, defs, e)
	var lamp = Places.lamp_to_keep(world, defs, home)
	if lamp == null:
		return
	if _lamp_fuel_count(defs, e.inventory, lamp) > 0:
		if Fire.touches(defs, lamp, e.pos):
			_do(world, defs, e, {"type": "feed_fire", "qty": mini(_lamp_fuel_count(defs, e.inventory, lamp), Places.LAMP_NIGHT), "fire": int(lamp.id)})
		else:
			_walk(world, defs, e, _beside(world, defs, lamp, e.pos))
		return
	var store = Places.lamp_store(world, defs, e, home, lamp)   # (0.77: a lantern's charcoal)
	if store == null:
		return
	# 0.96 (playtest: "Mabel stuck in a loop"): a full pack is made room in first, wherever she
	# stands. Making room only beside the woodpile walked her to the store for her poles, and at
	# the next look back to the woodpile, a step each way all night, never putting anything away.
	for st in store.storage:
		if Places.lamp_takes(defs, lamp, String(st.item)):
			if _make_room(world, defs, e, String(st.item)):
				return
			break
	if Fire.touches(defs, store, e.pos):
		for st in store.storage.duplicate():
			if Places.lamp_takes(defs, lamp, String(st.item)):
				var n: int = Places.lamps_to_keep(world, defs, home).filter(func(l): return Places.lamp_takes(defs, l, String(st.item))).size() * Places.LAMP_NIGHT   # (1.5: charcoal for the lanterns, not for the torches too)
				if _make_room(world, defs, e, String(st.item)):
					return
				_do(world, defs, e, {"type": "take", "item": st.item, "qty": clampi(mini(n, Inventory.room_for(defs, e, String(st.item))), 1, int(st.qty))})   # (0.79: four a torch now: what the pack has room for)
				return
	else:
		_walk(world, defs, e, _beside(world, defs, store, e.pos))


## 0.98 (oak_lantern): the home's glow-lantern to wake (Oaksong.lantern_to_wake): walked to, then sung awake.
const OAK_SKILL := "oaksinging"
const LIGHTS := "res://sim/systems/village_lights.gd"   # 1.5

static func _wake_lantern(world, defs, e) -> void:
	var home := home_area(world, defs, e)
	var s = Lazy.l(OAK).lantern_to_wake(world, defs, e, home) if e.skills.has(OAK_SKILL) else null
	var cast: bool = s == null   # 1.5 (village_lights): no song: a light cast into it
	if cast:
		s = Lazy.l(LIGHTS).to_charge(world, defs, e, home)
	if s == null:
		return
	if cast and Fire.touches(defs, s, e.pos):
		_do(world, defs, e, {"type": "charge_lantern", "structure": int(s.id)})
	elif Fire.touches(defs, s, e.pos):
		_do(world, defs, e, {"type": "work", "process": Lazy.l(OAK).WAKE})
	else:
		_walk(world, defs, e, _beside(world, defs, s, e.pos))


## 0.31 (the census, and the player's own world: Hale and Tamsin killed by wolves at night
## while out for firewood, again and again): after dark, in a season when a hunting animal
## is about, nobody heads off into the woods; they keep to their warm spot until light.
static func woods_unsafe(world, defs) -> bool:
	if Clock.daylight(world.time, defs.config.calendar) >= 0.5:
		return false
	var season := Clock.season(world.time, defs.config.calendar)
	for aid in defs.ids("animals"):
		var a: Dictionary = defs.get_def("animals", aid)
		if bool(a.get("hostile", false)) and season in a.get("spawn", {}).get("seasons", []):
			return true
	return false


static func _shelter(world, defs, e, storm := false) -> void:
	var spot := _storm_spot(world, defs, e, home_area(world, defs, e)) if storm else Places.warm_spot(world, defs, e, home_area(world, defs, e))
	if away(world, e, home_area(world, defs, e)):   # 1.3 (neighbour_traders): far from home, the shelter near (a roof first in a storm)
		spot = Places.warm_spot(world, defs, e, Rect2i(), storm, true)
	if spot.x >= 0 and e.pos != spot and world.map.walkable(spot):
		_walk(world, defs, e, spot)


static func _build(world, defs, e, plan_id: int) -> void:
	var pl = Building.get_plan(world, plan_id)
	if pl == null:
		return
	if Building.beside_plan(defs, pl, e):   # 0.63: this plan, whichever else is beside them
		_do(world, defs, e, {"type": "build", "plan": plan_id})
	else:
		var fp: Array = defs.get_def("structures", pl.type).footprint
		_walk(world, defs, e, Places.free_beside(world, Rect2i(pl.pos[0], pl.pos[1], fp[0], fp[1]), e.pos, true))   # 0.44: from a bridge's built sections too


const HELP_HAND_OVER := 4   # 0.43: a helper gathering for someone hands it over this many at a time

## 0.43: helping someone with their gathering: the same work near them, and what it gives
## handed to them by the few (what they can't carry stays with the helper).
static func _help_gather(world, defs, e, c: Dictionary) -> void:
	var to = world.entities.get(int(c["for"]))
	var pid := String(c.process)
	if to == null or not to.alive or to.pos == null or not defs.has("processes", pid):
		e.ai.erase("commit")
		return
	var outs: Array = defs.get_def("processes", pid).get("outputs", [])
	var item := String(outs[0].item) if not outs.is_empty() else ""
	var have: int = Inventory.count(e.inventory, item) if item != "" else 0
	if have > 0 and not bool(c.get("full", false)) and (have >= HELP_HAND_OVER or Inventory.room_for(defs, e, item) <= 0):
		if (to.pos - e.pos).length() <= 1.5:
			var n := mini(have, Inventory.room_for(defs, to, item))
			if n <= 0:
				c["full"] = true   # their pack is full: the rest is kept
				return
			Inventory.move(e.inventory, to.inventory, item, n)
			world.record("handed", [e.id, to.id], {"item": item, "qty": n})
		else:
			_walk(world, defs, e, _free_beside(world, Rect2i(to.pos, Vector2i.ONE), e.pos))
		return
	if Work.check(world, defs, e, pid).why == "":
		if not _go_for_better(world, defs, e, pid):   # 0.50: worked-out ground at hand, better within reach
			_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
		return
	var tag := String(defs.get_def("processes", pid).get("requires", {}).get("terrain_tag", ""))
	var spot := _nearest_tag_spot(world, defs, to.pos, tag, pid) if tag != "" else Vector2i(-1, -1)
	if spot.x >= 0 and spot != e.pos:
		_walk(world, defs, e, spot)


## Teaching: stand next to the student; the "teach" action does the rest (Sim).
static func _teach(world, defs, e) -> void:
	var c: Dictionary = e.ai.commit
	var student = world.entities.get(int(c["for"]))
	if student == null or not student.alive:
		e.ai.erase("commit")
		return
	if (student.pos - e.pos).length() <= 1.5:
		e.action = {"type": "teach", "student": student.id, "skill": c.skill}
	else:
		_walk(world, defs, e, _free_beside(world, Rect2i(student.pos, Vector2i.ONE), e.pos))


## Company: find someone they like nearby who's free, and talk. Not the one they last sought out
## within COMPANY_AGAIN_HOURS (`ai.talked` {w: id, t: when}, whole numbers).
const COMPANY_AGAIN_HOURS := 4
const COMPANY_LONELY := 0.25     # 1.0 (belonging_lonely): lonely, company sought (was u x 0.6: 0.105, idle time only)
const COMPANY_ISOLATED := 0.4    # isolated (was 0.165)

static func _company(world, defs, e) -> void:
	var best = null
	var best_d := 1e9
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		var id: int = o.id
		if o == e or o.kind != "person" or not o.alive or o.in_break or id == world.pc:
			continue
		if o.tier != 1:
			continue  # 0.29 (the soak): someone away in their settlement isn't there to talk to; a chat left on them broke the tiers' invariant
		if o.action != null and o.action.type != "walk":
			continue
		if Social.opinion(world, e.id, id) < 0.0:
			continue
		if int(e.ai.get("talked", {}).get("w", -1)) == id and world.time < int(e.ai.talked.get("t", 0)) + COMPANY_AGAIN_HOURS * 3600:
			continue   # 0.89: not the same one again so soon (a visiting peddler with nobody of his own kept Orrin from his work for days, an hourly chat)
		if Social.tired_of(world, e, o):
			continue   # 0.99 (chat_wears): talked enough with them for today
		var dist: float = (o.pos - e.pos).length()
		if dist < 25.0 and dist < best_d:
			best = o
			best_d = dist
	if best == null:
		_bench(world, e, "company")   # 1.0 (belonging_lonely): nobody to talk to near: on with the day, and look again later
		_idle(world, defs, e)
		return
	if best_d <= 1.5:
		var until: int = world.time + int(defs.config.person.chat_minutes) * 60
		e.action = {"type": "chat", "with": best.id, "since": world.time, "until": until, "lead": true}
		best.action = {"type": "chat", "with": e.id, "since": world.time, "until": until, "lead": false}
		e.ai["talked"] = {"w": best.id, "t": world.time}
	else:
		_walk(world, defs, e, _free_beside(world, Rect2i(best.pos, Vector2i.ONE), e.pos))


## Idle: now and then wander a few steps around home.
static func _idle(world, defs, e) -> void:
	if Lazy.l("res://sim/systems/indoors.gd").sit(world, defs, e):
		return   # 1.6 (indoors_together): under one roof with somebody else idle, they talk, or one teaches the other
	var home := home_area(world, defs, e)
	if home.size == Vector2i.ZERO and e.ai.has("visit"):  # a visitor wanders where they're visiting
		var v: Array = e.ai.visit
		home = Rect2i(v[0], v[1], v[2], v[3])
	if home.size == Vector2i.ZERO or world.rng.randf() > 0.3:
		return
	for i in 6:
		var p := Vector2i(home.position.x + world.rng.randi_range(0, home.size.x - 1), home.position.y + world.rng.randi_range(0, home.size.y - 1))
		if world.map.walkable(p) and world.structure_at(p) == null:
			_walk(world, defs, e, p)
			return


static func _can_afford_help(world, defs, e) -> bool:
	if not Requests._can_pay(world, defs, e, e.offers_work.wage):
		return false
	var home := home_area(world, defs, e)
	var store = _home_store(world, defs, e, home)
	if store == null:
		return true
	var wage_food := food_in(defs, e.offers_work.wage.map(func(w): return {"item": w.item, "qty": int(w.qty)}))
	return Places.food_at(world, defs, home) - wage_food >= winter_targets(world, defs, e, home).food   # 0.38: every store at home


## Working an employer's task: do the process until the task's items are in the pack,
## then take them to the employer.
static func _job(world, defs, e) -> void:
	var emp := Requests.employment(world, e)
	if emp.is_empty() or not emp[0].state.has("task"):
		return
	var task: Dictionary = emp[0].state.task
	var need := Requests.task_items(defs, task)
	var boss = emp[1]
	if Inventory.count(e.inventory, need.item) >= need.qty:
		if (boss.pos - e.pos).length() <= 1.5:
			Requests.hand_over(world, defs, e, boss)
		else:
			_walk(world, defs, e, _free_beside(world, Rect2i(boss.pos, Vector2i.ONE), e.pos))
		return
	if Work.check(world, defs, e, task.process).why == "":
		if to_workshop(world, defs, e, String(task.process)):
			return   # 0.57
		_do(world, defs, e, {"type": "work", "process": task.process, "repeat": false})
		return
	var req: Dictionary = defs.get_def("processes", task.process).get("requires", {})
	if req.has("terrain_tag"):
		var spot := _nearest_tag_spot(world, defs, e.pos, req.terrain_tag, task.process, e)
		if spot.x >= 0:
			_walk(world, defs, e, spot)


## The gathering processes that make food, in the order to try them: as listed, or
## before winter, longest-keeping first.
static func food_processes(world, defs, _e = null) -> Array:
	# 0.46 (speed): both orders are fixed by the data, so each is sorted once (the same sort of
	# the same list: the same order) and a copy handed out.
	if _food_procs_defs != defs:
		_food_procs = {}
		_food_procs_defs = defs
	var prep := preparing(world, defs)
	var got = _food_procs.get(prep)
	if got != null:
		return got.duplicate()
	var out := []
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.kind == "gather" and _makes_food(defs, d):
			out.append(pid)
	if prep:
		# 1.5 (fruit_trees): of what sees the winter out (this season and that one), the most food for the
		# time: apples off the trees they planted, before nuts that would keep longer still
		var out_last: float = 2.0 * 24.0 * float(defs.config.calendar.season_days)
		out.sort_custom(func(a, b):
			var ka := minf(_keeps(defs, a), out_last)
			var kb := minf(_keeps(defs, b), out_last)
			return ka > kb or (ka == kb and ka == out_last and _food_rate(defs, a) > _food_rate(defs, b)))
	else:
		# 0.24 (the census: Eastmere dug roots 138 times and fished 30, and starved beside a
		# mere): the most food for the time first, not whatever is nearest.
		out.sort_custom(func(a, b):
			var fa := _food_rate(defs, a)
			var fb := _food_rate(defs, b)
			return fa > fb or (fa == fb and a < b))
	_food_procs[prep] = out
	return out.duplicate()

static var _food_procs_defs = null
static var _food_procs := {}


## 0.46: the food worth gathering for `e`'s household now: `food_processes`, less any whose
## every food won't keep and is already in store as much as the household can eat or lay by
## (Priorities' `glut`; systems/priorities.gd fresh_room). Without a household, all of them.
static func household_foods(world, defs, e) -> Array:
	var all := food_processes(world, defs, e)
	# 0.91: not snaring without a snare carried or free at home (both tiers; the bubble fetches it). 0.96: not hunting small game without a sling or a bow in hand (Tools.available)
	all = all.filter(func(pid): return not Tools.needs_tool(defs, defs.get_def("processes", pid)) or Tools.available(world, defs, e, defs.get_def("processes", pid)))
	if Places.home_id(world, e) == "":
		return all
	var glut: Array = Priorities.of(world, defs, e).get("glut", [])
	if glut.is_empty():
		return all
	return all.filter(func(pid): return not glutted(defs, pid, glut))


## Whether every food a process yields is in `glut`.
static func glutted(defs, pid: String, glut: Array) -> bool:
	var any := false
	for o in defs.get_def("processes", pid).outputs:
		if float(defs.get_def("items", o.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			if not String(o.item) in glut:
				return false
			any = true
	return any


## 0.60: the most a round of any of `pids` yields in `e`'s hands (Work.yield_mult), 1 at least:
## with the land's best and the bent's, the bound past which nothing further down a list sorted
## by `_food_rate` could beat what is found (a forager forages: their own skill weighs in).
static func best_hand(defs, e, pids: Array) -> float:
	var best := 1.0
	for pid in pids:
		best = maxf(best, Work.yield_mult(defs, e, defs.get_def("processes", pid)))
	return best


## Nutrition a labour-minute of a process, from the data.
static func _food_rate(defs, pid: String) -> float:
	var d: Dictionary = defs.get_def("processes", pid)
	var n := 0.0
	for o in d.outputs:
		n += float(defs.get_def("items", o.item).get("properties", {}).get("nutrition", 0.0)) * float(o.qty)
	return n / maxf(1.0, float(d.labour_minutes))


static func _keeps(defs, pid: String) -> float:
	var best := 0.0
	for o in defs.get_def("processes", pid).outputs:
		best = maxf(best, defs.get_def("items", o.item).get("spoilage", {}).get("fresh_for_hours", 1e6))
	return best


## In the season before winter, people lay in stores (design: depth from surviving the
## seasons). True when the next season is winter.
static func preparing(world, defs) -> bool:
	var cal: Dictionary = defs.config.calendar
	var seasons: Array = cal.seasons
	var i := seasons.find(Clock.season(world.time, cal))
	return i >= 0 and seasons[(i + 1) % seasons.size()] == "winter"


## How much food (nutrition) and fuel the home store should hold: a little normally; before
## winter, enough for everyone at home to eat and keep every home fire lit through it.
static func winter_targets(world, defs, e, home: Rect2i) -> Dictionary:
	if not preparing(world, defs):
		return {"food": STORE_LOW_PORTIONS, "fuel": 0.0}
	var days: float = defs.config.calendar.season_days
	var people := 0
	var home_id := Places.home_id(world, e)
	for o in Places.members(world, home_id):   # 0.49: the living of the home, in id order (Places.members)
		if o.kind == "person" and o.alive:
			people += 1
	var per_day := 0.0
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if d.get("satisfied_by", "") == "nutrition" and d.change.driver == "constant":
			per_day = 100.0 / d.change.empty_after_hours * 24.0
	var burn := 0.0
	for s in world.structures:
		var sd: Dictionary = defs.get_def("structures", s.type)
		if sd.has("burns") and home.has_point(Vector2i(s.pos[0], s.pos[1])):
			burn += float(sd.burns.fuel_per_hour) * 24.0
	return {"food": maxf(STORE_LOW_PORTIONS, people * per_day * days), "fuel": burn * days}


## Before winter: chop firewood and put it in the home store. With an axe (slice 6),
## timber is felled instead: poles and firewood in one go, which a laden pack puts away.
static func _stock_firewood(world, defs, e) -> void:
	if _fuel_count(defs, e.inventory) >= FUEL_RUN * Carts.armful(world, defs, e):   # (0.65: a cart's armful while pushing one)
		_put_away(world, defs, e)
		return
	var pid := "chop_firewood"
	var fd: Dictionary = defs.get_def("processes", Smithing.FELL)
	if Tools.refusal(defs, e, fd) != "" and Tools.available(world, defs, e, fd) and Tools.fetch_step(world, defs, e, Smithing.FELL):
		return   # 0.54.2: the household's axe from the store first
	if Tools.refusal(defs, e, fd) == "" and Work.check(world, defs, e, Smithing.FELL).why == "":
		pid = Smithing.FELL
	if _make_room(world, defs, e, pid, true):
		return   # 0.50 (firewood): a full pack can't take a round of wood: things away first
	if woods_unsafe(world, defs):
		_shelter(world, defs, e)
	elif Work.check(world, defs, e, pid).why == "":
		if not _go_for_better(world, defs, e, pid):   # 0.50
			_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	else:
		var spot := _nearest_tag_spot(world, defs, e.pos, "forest", "chop_firewood", e)
		if spot.x >= 0:
			_walk(world, defs, e, spot)


## Hay for the herd's winter (slice 5): cut at a meadow, carried to the home store by the
## armful (like firewood; _put_away leaves fodder alone, it being neither food nor fuel).
static func _stock_fodder(world, defs, e, job: Dictionary) -> void:
	var store = Places.store_for(world, defs, e, home_area(world, defs, e), String(job.item))   # 0.58: where hay belongs (the storehouse), else a hut with room
	if Inventory.count(e.inventory, String(job.item)) >= Livestock.FODDER_CARRY * Carts.armful(world, defs, e) and store != null:   # (0.65: a cart's armful)
		if Fire.touches(defs, store, e.pos):
			_do(world, defs, e, {"type": "store", "item": String(job.item), "qty": Inventory.count(e.inventory, String(job.item)), "at": int(store.id)})
		else:
			_walk(world, defs, e, _beside(world, defs, store, e.pos))
		return
	var pid := String(job.pid)
	if Work.check(world, defs, e, pid).why == "":
		if not _go_for_better(world, defs, e, pid):   # 0.50
			_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	else:
		var spot := _nearest_tag_spot(world, defs, e.pos, String(job.tag), pid, e)
		if spot.x >= 0:
			_walk(world, defs, e, spot)


## Clothes for winter (Slice 3): someone whose clothing insulates less than
## `person.winter_insulation` wants more, from the season before winter until spring.
static func wants_clothes(world, defs, e) -> bool:
	if not (preparing(world, defs) or Clock.season(world.time, defs.config.calendar) == "winter"):
		return false
	return Needs.carried_property(defs, e, "insulation") < float(defs.config.person.get("winter_insulation", 10.0))


## The warmest clothing they could make from what the land gives: a craft whose output is
## clothing with insulation and whose every input some gathering process yields (hide
## cloaks need a hunt, so they're not it). "" if there's none.
## 0.95 (`world`, given by the sim's callers): a sung work (bark armour) only in its season and with
## a living tree about home (Oaksong.tree_to_hand), so an oaksinger in winter, or far from the
## woods, makes other clothes rather than waiting on a tree they can't have.
static func clothing_process(defs, e, world = null) -> String:
	var best := ""
	var best_ins := 0.0
	for cand in _clothing_crafts(defs):   # [pid, insulation, first output], in listed order
		var ins: float = cand[1]
		if ins > best_ins and not _wears(defs, e, cand[2]) and Knowledge.can_make(defs, e, String(cand[0])) and _art_ok(defs, e, String(cand[0])) \
				and (world == null or Lazy.l(OAK).tree_to_hand(world, defs, e, String(cand[0]))):   # 0.68: one they know
			best_ins = ins
			best = cand[0]
	return best


## 0.95: a craft of a taught art (Oaksinging's bark armour) only for someone taught the art: its
## recipe may be a default one, known to all, while the art itself is not.
static func _art_ok(defs, e, pid: String) -> bool:
	var sk := String(defs.get_def("processes", pid).get("skill", ""))
	if sk == "" or not defs.has("skills", sk) or not bool(defs.get_def("skills", sk).get("taught_gated", false)):
		return true
	return Work.knows_skill(defs, e, sk)


## 0.46 (speed): every craft whose inputs the land gives, with the insulation of the clothing it
## makes: fixed by the data (clothing_process asked every process's inputs, per person per day
## through autumn and winter in a skip).
static var _clothing_defs = null
static var _clothing := []

static func _clothing_crafts(defs) -> Array:
	if _clothing_defs != defs:
		_clothing = []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if d.kind != "craft" or d.inputs.any(func(i): return gather_for(defs, i.item) == ""):
				continue
			var ins := 0.0
			for o in d.outputs:
				var od: Dictionary = defs.get_def("items", o.item)
				if "clothing" in od.get("tags", []):
					ins += float(od.get("properties", {}).get("insulation", 0.0))
			_clothing.append([pid, ins, String(d.outputs[0].item) if not d.outputs.is_empty() else ""])
		_clothing_defs = defs
	return _clothing


static func _wears(defs, e, item: String) -> bool:
	return Inventory.count(e.inventory, item) > 0


## The gathering process that yields an item, or "".
static func gather_for(defs, item: String) -> String:
	if _gather_for_defs != defs:   # 0.46 (speed): fixed by the data, so asked of it once an item
		_gather_for = {}
		_gather_for_defs = defs
	var got = _gather_for.get(item)
	if got != null:
		return got
	var found := ""
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.kind == "gather" and d.outputs.any(func(o): return o.item == item):
			found = pid
			break
	_gather_for[item] = found
	return found

static var _gather_for_defs = null
static var _gather_for := {}


## Make the clothing: gather what's missing from the land, then craft (at a station if
## the craft needs one: the home fire).
## 0.46: a dose to a sick or hurt housemate (carried, else fetched from the store at home),
## or a remedy brewed for them at the home fire from what the household has.
static func _remedy(world, defs, e, j: Dictionary) -> void:
	var p = world.entities.get(int(j.get("patient", -1)))
	if String(j.kind) != "brew" and (p == null or not p.alive or p.pos == null):
		return
	match String(j.kind):
		"dose":
			if (p.pos - e.pos).length() <= 1.5:
				_do(world, defs, e, {"type": "dose", "item": String(j.item), "target": p.id})
			else:
				_walk(world, defs, e, _free_beside(world, Rect2i(p.pos, Vector2i.ONE), e.pos))
		"fetch":
			var fs = null
			for st in world.structures:
				if int(st.id) == int(j.store):
					fs = st
			if fs == null:
				return
			if Fire.touches(defs, fs, e.pos):
				_do(world, defs, e, {"type": "take", "item": String(j.item), "qty": 1, "at": int(fs.id)})
			else:
				_walk(world, defs, e, _beside(world, defs, fs, e.pos))
		"brew":
			var home := home_area(world, defs, e)
			var pid := String(j.pid)
			var d: Dictionary = defs.get_def("processes", pid)
			var stores := Places.stores(world, defs, home)
			for i in d.inputs:
				var short: int = int(i.qty) - Inventory.count(e.inventory, i.item)
				if short <= 0:
					continue
				for s in stores:
					if Inventory.count(s.storage, i.item) > 0:
						if Fire.touches(defs, s, e.pos):
							_fetch(world, defs, e, s, String(i.item), short)
						else:
							_walk(world, defs, e, _beside(world, defs, s, e.pos))
						return
				return
			var fire = Places.station_in(world, defs, home, "fire")
			if fire == null:
				return
			if Work.check(world, defs, e, pid).why == "":
				_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
			elif not Fire.touches(defs, fire, e.pos):
				_walk(world, defs, e, _beside(world, defs, fire, e.pos))
			else:
				_bench(world, e, "remedy")   # (beside it and still can't: the fire is out, or the pack full)


## 0.46: a spare thing taken apart: fetched from the store at home, then beside the station it
## needs (a lit forge), the work.
static func _take_apart(world, defs, e, j: Dictionary) -> void:
	var U = Lazy.l("res://sim/systems/unmake.gd")
	var item := String(j.item)
	if j.has("plan"):   # 0.72: a spare plan copy, taken apart beside the store that holds it
		for st in world.structures:
			if int(st.id) == int(j.get("store", -1)):
				if not Fire.touches(defs, st, e.pos):
					_walk(world, defs, e, _beside(world, defs, st, e.pos))
				elif _do(world, defs, e, {"type": "take_apart", "item": item, "plan": String(j.plan)}) != "":
					_bench(world, e, "take_apart")
				return
		_bench(world, e, "take_apart")
		return
	if Inventory.count(e.inventory, item) == 0:
		for st in world.structures:
			if int(st.id) == int(j.get("store", -1)):
				if Fire.touches(defs, st, e.pos):
					_fetch(world, defs, e, st, item, 1)
				else:
					_walk(world, defs, e, _beside(world, defs, st, e.pos))
				return
		return
	var why: String = U.refusal(world, defs, e, item)
	if why == "":
		_do(world, defs, e, {"type": "take_apart", "item": item})
		return
	var station := String(U.station_of(defs, item))
	var at = Places.station_in(world, defs, home_area(world, defs, e), station) if station != "" else null
	if at != null and not Fire.touches(defs, at, e.pos):
		_walk(world, defs, e, _beside(world, defs, at, e.pos))
	elif at != null and not Fire.lit(at) and _fuel_count(defs, e.inventory) > 0:
		_do(world, defs, e, {"type": "feed_fire", "qty": 1, "fire": at.id})
	else:
		_bench(world, e, "take_apart")


static func _stock_clothes(world, defs, e) -> void:
	var pid := clothing_process(defs, e, world)
	if pid == "":
		return
	var d: Dictionary = defs.get_def("processes", pid)
	for i in d.inputs:
		if Inventory.count(e.inventory, i.item) >= int(i.qty):
			continue
		var gpid := gather_for(defs, i.item)
		if Work.check(world, defs, e, gpid).why == "":
			_do(world, defs, e, {"type": "work", "process": gpid, "repeat": false})
		else:
			var tag: String = defs.get_def("processes", gpid).get("requires", {}).get("terrain_tag", "")
			var spot := _nearest_tag_spot(world, defs, e.pos, tag, gpid, e) if tag != "" else Vector2i(-1, -1)
			if spot.x >= 0:
				_walk(world, defs, e, spot)
		return
	var cw := String(Work.check(world, defs, e, pid).why)
	if cw == "":
		if to_workshop(world, defs, e, pid):
			return   # 0.57
		_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	elif cw == Lazy.l(OAK).TREE_WHY:   # 0.95: bark armour is sung beside a living tree: to the one nearest home first
		_to_tree(world, defs, e)
	elif d.get("requires", {}).has("station"):
		var fire = _home_fire(world, defs, home_area(world, defs, e))
		if fire != null:
			_walk(world, defs, e, _beside(world, defs, fire, e.pos))


## The settlement's axe (slice 6), the way clothes are made: the craft's inputs from the
## pack, else the home store, else the land; the forge lit from the pack or the store; then
## the work at the forge. Which fire is fed is named: a forge beside a hut shares a ring.
## 0.54.2 (`tools`): the household's tools (Tools.job), stone ones by hand anywhere (no forge),
## the one made then put in the store for whoever's work wants it.
static func _smith(world, defs, e, tools := false) -> void:
	var home := home_area(world, defs, e)
	var store = _home_store(world, defs, e, home)
	if store == null:
		return
	if tools and not Tools.spares(defs, e).is_empty():
		_put_away(world, defs, e)   # (the one just made, into the store)
		return
	var pid := ""
	if tools:
		pid = Tools.job(world, defs, e, home, store, "need")
		if pid == "":
			pid = Tools.job(world, defs, e, home, store, "better")
	else:
		pid = Smithing.job(world, defs, e, home, store)   # 0.42: the axe, else the household's iron gear
	if pid == "":
		return
	var d: Dictionary = defs.get_def("processes", pid)
	var forge = null
	if String(d.get("requires", {}).get("station", "")) == Smithing.STATION:
		forge = Smithing.forge_at(world, defs, home)
		if forge == null:
			return
	for i in d.inputs:
		var short: int = int(i.qty) - Inventory.count(e.inventory, i.item)
		if short <= 0:
			continue
		if _fetch_home(world, defs, e, home, store, String(i.item), short):   # 0.43: all of it, held for the craft (0.58: the forge's iron, any store at home)
			return
		var gpid := gather_for(defs, i.item)
		if gpid == "":
			return
		if Work.check(world, defs, e, gpid).why == "":
			_do(world, defs, e, {"type": "work", "process": gpid, "repeat": false})
		else:
			var tag: String = defs.get_def("processes", gpid).get("requires", {}).get("terrain_tag", "")
			var spot := _nearest_tag_spot(world, defs, e.pos, tag, gpid, e) if tag != "" else Vector2i(-1, -1)
			if spot.x >= 0:
				_walk(world, defs, e, spot)
		return
	if forge == null:   # 0.54.2: a tool by hand: the work where they stand
		if Work.check(world, defs, e, pid).why == "":
			if Tools.shared(defs, String(d.outputs[0].item)):
				e.ai[Tools.MADE] = String(d.outputs[0].item)
			_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
		elif _can_put_away(world, defs, e, home):
			_put_away(world, defs, e)
		return
	if not Fire.lit(forge):
		var own: Dictionary = Fire.own_feed(defs, forge, 1) if _fuel_count(defs, e.inventory) == 0 and Fire.touches(defs, forge, e.pos) else {}
		if not own.is_empty():   # 1.3 (fuel_store): the forge's own firewood, straight onto its fire (the player's rule)
			_do(world, defs, e, own)
		elif _fuel_count(defs, e.inventory) == 0:
			var fstore = forge if forge.has("storage") and _fuel_count(defs, forge.storage) > 0 else Places.fuel_store(world, defs, e, home)   # 0.58: the forge's own charcoal, else any store at home with fuel
			if fstore == null:
				_stock_firewood(world, defs, e)  # nothing to burn at home: fetch some
			elif Fire.touches(defs, fstore, e.pos):
				for st in fstore.storage.duplicate():
					if defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0) > 0.0:
						_do(world, defs, e, {"type": "take", "item": st.item, "qty": mini(st.qty, 2), "at": int(fstore.id)})
						break
			else:
				_walk(world, defs, e, _beside(world, defs, fstore, e.pos))
		elif Fire.touches(defs, forge, e.pos):
			_do(world, defs, e, {"type": "feed_fire", "qty": 1, "fire": forge.id})
		else:
			_walk(world, defs, e, _beside(world, defs, forge, e.pos))
		return
	if Work.check(world, defs, e, pid).why == "":
		if Tools.shared(defs, String(d.outputs[0].item)):
			e.ai[Tools.MADE] = String(d.outputs[0].item)   # 0.54.2: the household's, into the store once made
		_do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	else:
		_walk(world, defs, e, _beside(world, defs, forge, e.pos))


## A pack past HEAVY_PACK of the carry limit with fuel or materials in it (slice 6: a
## felled tree is twenty-four kilos of poles and logs). Put away, so the next round fits.
static func _heavy(defs, e) -> bool:
	if Inventory.weight(defs, e.inventory) <= HEAVY_PACK * Inventory.carry_limit(defs, e):
		return false
	for st in e.inventory:
		var d: Dictionary = defs.get_def("items", st.item)
		if d.get("properties", {}).get("fuel", 0.0) > 0.0 or "material" in d.get("tags", []) or gathered(defs, String(st.item)):
			return true
	return false


## 0.50 (firewood): what some gathering gives (the land's yield: hay, reeds, roots...), worked
## out once from the data. Brought home, it is the household's: a laden pack puts it away like
## fuel and materials. Not a drink (water is carried to drink, as a few portions of food are:
## the water round, `stock_water`, stores its own). (Seed 5, live: Hale and Tamsin practised animal handling by
## cutting hay with no herd to feed; nothing put hay away, their packs filled, and from then
## on every take and every round of firewood was refused for want of room. Tamsin froze
## beside a store with 16 firewood in it.)
static var _gathered_of := [null, {}]

static func gathered(defs, item: String) -> bool:
	if not is_same(_gathered_of[0], defs):
		var got := {}
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("kind", "")) == "gather":
				for o in d.get("outputs", []):
					if float(defs.get_def("items", String(o.item)).get("properties", {}).get("hydration", 0.0)) <= 0.0:
						got[String(o.item)] = true
		_gathered_of = [defs, got]
	return _gathered_of[1].has(item)


## 0.50 (firewood): a pack with no room for what comes next (`short`: one `item` to take, or
## a round of process `item`) makes room first, if a store at home can take anything in it:
## returns whether it went to put things away. Fuel's own errands ask it (the fire, the
## woodpile): on a full pack they used to fail quietly, for good.
static func _make_room(world, defs, e, item: String, round := false) -> bool:
	var short: bool = Work.pack_full(defs, e, defs.get_def("processes", item)) if round else Inventory.room_for(defs, e, item) <= 0
	if not short or not _can_put_away(world, defs, e, home_area(world, defs, e)):
		return false
	var before := Inventory.weight(defs, e.inventory)
	var was = e.action
	_put_away(world, defs, e)
	return e.action != was or Inventory.weight(defs, e.inventory) < before


static func _commitment_done(world, defs, e, c: Dictionary) -> void:
	var for_id := int(c["for"])
	if c.has("ask"):   # 0.50: walked over to ask for help (systems/asks.gd): said, not a promise kept
		e.ai.erase("commit")
		return
	if c.has("paid"):   # 1.7 (paid_lesson_says): bought, not given: no thanks owed, and what came of it is said
		Lazy.l(SURPLUS).lesson_ended(world, defs, e, c)
	elif world.entities.has(for_id):
		Social.shift(world, for_id, e.id, 5.0)
		Social.shift(world, e.id, for_id, 2.0)
	world.record("kept_word", [e.id, for_id], {"kind": c.kind})
	e.ai.erase("commit")
	if e.action != null and e.action.type in ["teach", "build"]:
		e.action = null


# --- where things are --------------------------------------------------------------------

static func home_area(world, _defs, e) -> Rect2i:
	return Places.home_area(world, e)


static func _home_store(world, defs, e, home: Rect2i):
	return Places.store(world, defs, e, home)


static func _home_fire(world, defs, home: Rect2i):
	return Places.fire(world, defs, home)


static func _beside(world, defs, s: Dictionary, from: Vector2i) -> Vector2i:
	return Places.beside(world, defs, s, from)


static func _free_beside(world, r: Rect2i, from: Vector2i) -> Vector2i:
	return Places.by_person(world, world._defs, r.position, from)   # 1.6 (come_inside): inside with them, where the door is open


static func nearest_drink_spot(world, defs, from: Vector2i) -> Vector2i:
	if not _drink_spots.has(world.map_id):
		_hold_drink_ground(world, defs)
	# 0.49 (speed: the list is every tile beside water on the map, thousands, and was walked
	# whole for every drink and every hour's water away from the player): the spots by square
	# of DRINK_CELL tiles, searched ring by ring outward from `from`. The answer is the list's
	# own: the nearest (by steps), the earliest in the list among the equally near. A ring r
	# squares out is at least (r - 1) x DRINK_CELL + 1 steps away, so the search stops once that
	# is past the best found. 0.55: a square's spots are found when a search first reaches it
	# (`_drink_square`), not the whole map's at once (1.4 s on a 4x map, in one frame).
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	var best_i := -1
	var c0 := Vector2i(floori(from.x / float(DRINK_CELL)), floori(from.y / float(DRINK_CELL)))
	var reach := maxi(world.map.width, world.map.height) / DRINK_CELL + 2
	var nx: int = (world.map.width + DRINK_CELL - 1) / DRINK_CELL
	var ny: int = (world.map.height + DRINK_CELL - 1) / DRINK_CELL
	for r in reach + 1:
		if r > 0 and float((r - 1) * DRINK_CELL + 1) > best_d:
			break
		for cy in range(c0.y - r, c0.y + r + 1):
			if cy < 0 or cy >= ny:
				continue
			for cx in range(c0.x - r, c0.x + r + 1):
				if r > 0 and absi(cx - c0.x) != r and absi(cy - c0.y) != r:
					continue   # (the ring's edge only)
				if cx < 0 or cx >= nx:
					continue
				# 0.79 (speed): a square whose nearest tile is further than the best found holds nothing
				# nearer, nor as near (a tie needs d == best_d): passed over, its spots unread
				var bx: int = maxi(0, maxi(cx * DRINK_CELL - from.x, from.x - (cx * DRINK_CELL + DRINK_CELL - 1)))
				var by: int = maxi(0, maxi(cy * DRINK_CELL - from.y, from.y - (cy * DRINK_CELL + DRINK_CELL - 1)))
				if float(bx + by) > best_d:
					continue
				for pi in _drink_square(world.map_id, Vector2i(cx, cy)):
					var p: Vector2i = pi[0]
					if not world.map.walkable(p):
						continue   # 0.72.1: the ground as first held: a ford broken up since is water, not a spot to stand
					var d: float = absi(p.x - from.x) + absi(p.y - from.y)
					if d < best_d or (d == best_d and int(pi[1]) < best_i):
						best = p
						best_d = d
						best_i = int(pi[1])
	return best

const DRINK_CELL := 16
static var _drink_cells := {}   # map id -> {square -> [[spot, its place in the list], ...]}


## 0.55: the ground the drink spots are read from, held at the first search on this map (as the
## whole list was made then: shared by every world on the map, the ground's alone): its cells, and
## per terrain whether it can be stood on and whether it can be drunk from.
static func _hold_drink_ground(world, defs) -> void:
	var m = world.map
	var drink := PackedByteArray()
	var walk := PackedByteArray()
	for i in m.terrain_ids.size():
		drink.append(1 if defs.get_def("terrain", m.terrain_ids[i]).get("properties", {}).get("hydration", 0.0) > 0.0 else 0)
		walk.append(1 if m.walkable_by_terrain()[i] else 0)
	_drink_spots[world.map_id] = {"cells": m.cells.duplicate(), "drink": drink, "walk": walk, "w": m.width, "h": m.height}
	_drink_cells[world.map_id] = {}


## 0.55: one square's drink spots, [[spot, place], ...]: the walkable tiles in it beside (or on)
## a drinkable tile. `place` orders them as the whole list did (0.29: each drinkable tile in row
## order, then its neighbours in Work.AROUND's order, a spot listed where first met): the first
## drinkable tile's index x 9 + the neighbour's place in AROUND, the least over every drinkable
## tile that meets it. `all_drink_spots` makes the list itself (the checks compare them).
static func _drink_square(map_id: String, k: Vector2i) -> Array:
	var sq: Dictionary = _drink_cells[map_id]
	var have = sq.get(k)
	if have != null:
		return have
	var g: Dictionary = _drink_spots[map_id]
	var cells: PackedByteArray = g.cells
	var drink: PackedByteArray = g.drink
	var walk: PackedByteArray = g.walk
	var w: int = g.w
	var h: int = g.h
	var x0 := k.x * DRINK_CELL
	var y0 := k.y * DRINK_CELL
	var x1 := mini(w, x0 + DRINK_CELL)   # (exclusive)
	var y1 := mini(h, y0 + DRINK_CELL)
	var first := {}   # spot -> its place
	for qy in range(maxi(0, y0 - 1), mini(h, y1 + 1)):
		for qx in range(maxi(0, x0 - 1), mini(w, x1 + 1)):
			var qi := qy * w + qx
			if drink[cells[qi]] == 0:
				continue
			for j in Work.AROUND.size():
				var off: Vector2i = Work.AROUND[j]
				var px := qx + off.x
				var py := qy + off.y
				if px < x0 or py < y0 or px >= x1 or py >= y1 or walk[cells[py * w + px]] == 0:
					continue
				var p := Vector2i(px, py)
				var place := qi * 9 + j
				if not first.has(p) or place < int(first[p]):
					first[p] = place
	var out := []
	for p in first:
		out.append([p, first[p]])
	sq[k] = out
	return out


## The whole map's drink spots in the list's order (0.29's list; for the checks).
static func all_drink_spots(world, defs) -> Array:
	if not _drink_spots.has(world.map_id):
		_hold_drink_ground(world, defs)
	var g: Dictionary = _drink_spots[world.map_id]
	var cells: PackedByteArray = g.cells
	var seen := {}
	var spots := []
	var w: int = g.w
	for idx in cells.size():
		if g.drink[cells[idx]] == 0:
			continue
		var q := Vector2i(idx % w, idx / w)
		for off in Work.AROUND:
			var p: Vector2i = q + off
			if not seen.has(p) and p.x >= 0 and p.y >= 0 and p.x < w and p.y < int(g.h) and g.walk[cells[p.y * w + p.x]] != 0:
				seen[p] = true
				spots.append(p)
	return spots


const WORTH_THE_WALK := 30.0   # tiles someone will go for the richest food rather than the nearest
const LAZY_IDLE := 0.5         # 0.50: idling's pull on the lazy, x (1 - the share of a day they offer): above the household's lesser wants
const SHARE_SCORE := 0.3       # 0.50: food for the store, for someone their household thinks idle (above the lazy's idling at 0.275)

static func _nearest_food_spot(world, defs, e) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	var keeping := preparing(world, defs)
	var rich := Vector2i(-1, -1)
	var rich_v := -1.0
	var top: float = Work.Land.Years.land_mult(world, defs)   # the most any ground gives this season
	var Bent = Lazy.l("res://sim/systems/bent.gd")   # 0.54: a village given to the woods weighs hunting and fishing up
	var home_id := Places.home_id(world, e)
	top *= Bent.food_work_mult(world, defs, home_id, "hunt_small_game") if defs.has("processes", "hunt_small_game") else 1.0
	var foods := household_foods(world, defs, e)
	top *= best_hand(defs, e, foods)   # 0.60: and the most any of them yields in their hands
	var Catching = Lazy.l("res://sim/systems/catching.gd")   # 1.6 (success_catches): what they have seen others bring home, and where from
	var stirred: bool = not keeping and not Catching.off and Lazy.l(LONGING).fed(world, defs, home_id) >= 1.0
	top *= Catching.most() if stirred else 1.0
	for pid in foods:
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", {})
		if d.kind != "gather" or not _makes_food(defs, d) or not req.has("terrain_tag"):
			continue
		if req.has("season") and not Clock.season(world.time, defs.config.calendar) in req.season:
			continue
		if String(d.get("skill", "")) in ["hunting", "fishing"] and Lazy.l("res://sim/systems/covenant.gd").process_refusal(world, defs, e, pid) != "":
			continue   # 0.84: their village's covenant against hunting (in spring), kept
		if not keeping and rich.x >= 0 and _food_rate(defs, pid) * top <= rich_v:
			break   # 0.50: nothing further down the list could beat it, even on untouched ground
		var p := _nearest_tag_spot(world, defs, Catching.look_from(world, e, pid) if stirred else e.pos, req.terrain_tag, pid, e)
		if p.x >= 0 and (p - e.pos).length() < best_d:
			best = p
			best_d = (p - e.pos).length()
		if keeping and best.x >= 0:
			return best  # the best-keeping food that can be found at all, before anything closer
		if not keeping and p.x >= 0 and ((p - e.pos).length() <= WORTH_THE_WALK or Work.Land.wild(defs, pid)):
			# 0.24: the richest food within a fair walk (the list is richest first); 0.50: richest
			# as the ground now gives it (systems/land.gd), as far off as better ground is
			var v: float = _food_rate(defs, pid) * Work.Land.mult_at(world, defs, pid, p) * Bent.food_work_mult(world, defs, home_id, pid) * Work.yield_mult(defs, e, d) * (Catching.mult(world, e, pid) if stirred else 1.0)   # 0.60: what it gives in their hands
			if v > rich_v:
				rich = p
				rich_v = v
	if rich.x >= 0:
		return rich
	return best


## The nearest walkable tile beside unpicked terrain with a tag, within NEAR tiles.
## Nothing about a search is remembered except what the map itself determines (the
## candidate list): anything that changes decisions must be saved world state, or a
## reloaded world would behave differently.
static func _nearest_tag_spot(world, defs, from: Vector2i, tag: String, pid: String, who = null, reach := Rect2i()) -> Vector2i:   # (1.1: `reach`, a village's for a search with nobody's)
	if who != null and defs != null:   # 0.95: a covenant against felling kept by fetching wood outside the bounds (systems/covenant.gd)
		var Cov = Lazy.l("res://sim/systems/covenant.gd")
		var h: String = Cov.steer(world, defs, who, pid)
		if h != "":
			var out: Vector2i = Cov.outside_spot(world, defs, who, pid, tag, h, from)
			if out.x >= 0 or Cov.keeps(world, defs, who, Cov.act_of_process(defs, pid)):
				return out
	# 1.1 (reach_border, systems/land.gd `reach_rect`): a villager working from home gathers within
	# their village's reach (at least REACH_LEAST tiles from its ground, else its influence border),
	# and anywhere in it: the nearest spot inside it, out past NEAR when the reach goes further
	var holds: bool = defs != null and Work.Land.reach_holds(defs, tag)   # (not mining: Land.reach_holds)
	var bound: Rect2i = Work.Land.reach_of(world, who, from) if holds else Rect2i()
	if who == null and holds and reach.has_point(from):
		bound = reach
	var bounded := bound.size != Vector2i.ZERO
	if defs != null and Lazy.l("res://sim/systems/orchard.gd").is_wild(defs, pid):   # 1.6 (wild_fruit_bears): one tree in a hundred, not the nearest wood
		return Lazy.l("res://sim/systems/orchard.gd").wild_spot(world, defs, from, pid, _bound_radius(bound, from) if bounded else NEAR, bound)
	var spot := _search_tag_spot(world, from, tag, pid, NEAR, "", bound)
	for src in _worked_from(world, tag):   # 0.86: ground worked out to this since the lists were made (quarried rock is rubble)
		var w := _search_tag_spot(world, from, tag, pid, NEAR, String(src), bound)
		if w.x >= 0 and (spot.x < 0 or maxi(absi(w.x - from.x), absi(w.y - from.y)) < maxi(absi(spot.x - from.x), absi(spot.y - from.y))):
			spot = w
	if spot.x < 0 and (pid in FAR_FOR if not bounded else _reaches_past(bound, from, NEAR)):
		spot = _search_tag_spot(world, from, tag, pid, _bound_radius(bound, from) if bounded else FAR_NEAR, "", bound, NEAR)   # (the rings within NEAR were searched just now)
	if spot.x < 0 and bounded and pid in FAR_FOR:
		# 1.3 (fire_whole_village: Ardbakk had cleared every tree in its reach, and with no wood to
		# be had there nobody went for any and its hearths went out): the hearths' wood is worth the
		# 0.31 long walk past the reach when none is left inside it, the reach's rule otherwise kept
		spot = _search_tag_spot(world, from, tag, pid, FAR_NEAR)
	if tag == "rubble" and defs != null:   # 1.5 (ruin_salvage): a ruin with stone in it, when it is nearer (systems/stone.gd)
		var rh := Places.home_id(world, who) if who != null else String(world.map.place_at(from).get("id", ""))
		var rs: Vector2i = Lazy.l("res://sim/systems/stone.gd").ruin_spot(world, defs, from, rh, NEAR, bound)
		if rs.x >= 0 and (spot.x < 0 or maxi(absi(rs.x - from.x), absi(rs.y - from.y)) < maxi(absi(spot.x - from.x), absi(spot.y - from.y))):
			spot = rs
	if spot.x < 0 and tag == "ore" and who != null:   # 0.96: no ore in reach: a deposit their home knows of (systems/prospect.gd)
		spot = Lazy.l("res://sim/systems/prospect.gd").known_spot(world, who, from, pid)
	if defs != null:   # 0.68: fescue sown since the session's ground was held (the spot lists' masks): a pen's hay (systems/sward.gd)
		var fr: Vector2i = Lazy.l("res://sim/systems/orchard.gd").spot_near(world, defs, from, tag, pid, NEAR, bound, who)   # 1.5: fruit trees and thickets grown since
		if fr.x >= 0 and (spot.x < 0 or maxi(absi(fr.x - from.x), absi(fr.y - from.y)) < maxi(absi(spot.x - from.x), absi(spot.y - from.y))):
			spot = fr
		var sw: Vector2i = Lazy.l("res://sim/systems/sward.gd").spot_near(world, defs, from, tag, pid, NEAR)
		if sw.x >= 0 and (spot.x < 0 or maxi(absi(sw.x - from.x), absi(sw.y - from.y)) < maxi(absi(spot.x - from.x), absi(spot.y - from.y))):
			return sw
	# 0.50 (systems/land.gd): the ground at hand worked hard, better ground further off is
	# worth the walk (the land's `range`): the nearest spot of the best square for it.
	if spot.x >= 0 and defs != null and Work.Land.poor(world, defs, pid, spot):
		var here: float = Work.Land.mult_at(world, defs, pid, spot) * Work.Land.travel(defs, Vector2(spot - from).length())
		var g: Vector2i = Work.Land.better_ground(world, defs, pid, from, here, bound)
		if g.x >= 0:
			var there := _search_tag_spot(world, g, tag, pid, Work.Land.cell_size(defs), "", bound)
			if there.x >= 0:
				spot = there
	if bounded and who != null and Work.Land.wild(defs, pid) and (spot.x < 0 or Work.Land.poor(world, defs, pid, spot)):
		# 1.7 (tower_maps_used): none at hand, or worked poor: good ground further out that their watchtower's maps show
		var as_is: float = Work.Land.mult_at(world, defs, pid, spot) * Work.Land.travel(defs, Vector2(spot - from).length()) if spot.x >= 0 else 0.0
		var t: Vector2i = Work.Land.tower_ground(world, defs, Places.home_id(world, who), pid, from, as_is)
		if t.x >= 0:
			var there := _search_tag_spot(world, t, tag, pid, Work.Land.cell_size(defs))
			if there.x >= 0:
				spot = there
	# 0.95 (parity with the player's Green warning): a follower of the Green (`who`) looks past ground
	# worked bare to the best ground about, when it isn't bare too (else, as they must, they work it)
	if who != null and spot.x >= 0 and defs != null and who.ai.has("faith") and Lazy.l("res://sim/systems/gods.gd").bare_at(world, defs, who, pid, spot):
		var gb: Vector2i = Work.Land.better_ground(world, defs, pid, from, 0.0, bound)
		if gb.x >= 0:
			var there := _search_tag_spot(world, gb, tag, pid, Work.Land.cell_size(defs), "", bound)
			if there.x >= 0 and not Lazy.l("res://sim/systems/gods.gd").bare_at(world, defs, who, pid, there):
				spot = there
	return spot


## 0.31 (the player's world: Eastmere, poor in wood, let its fires go out and froze in its huts):
## firewood is worth a long walk when there's none nearer.
const FAR_FOR := ["chop_firewood"]
const FAR_NEAR := 70   # (1.1: also how far a villager's search goes when their village's reach goes past NEAR)


## 1.3 (neighbour_traders; the designer: "more often than not I can never find them"): a villager
## further from home than their widest search (FAR_NEAR tiles past its edge: a trader at another
## village, a carrier on the road) meets their needs where they are. A trader waiting at the
## player's store walked home to their own bed at dusk, 176 tiles, and a thirsty one would have
## gone home to the well. Never the player (their own feet), nor one out with a band (its camp).
static func away(world, e, home: Rect2i) -> bool:
	if e.id == world.pc or e.pos == null or home.size == Vector2i.ZERO or e.ai.has("follow"):
		return false
	var dx := maxi(maxi(home.position.x - e.pos.x, e.pos.x - (home.end.x - 1)), 0)
	var dy := maxi(maxi(home.position.y - e.pos.y, e.pos.y - (home.end.y - 1)), 0)
	return maxi(dx, dy) > FAR_NEAR


## Past the exposure need's first stage (hypothermic or worse).
static func _cold_through(defs, e) -> bool:
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if String(d.change.driver) == "exposure":
			var st: Dictionary = Needs.stage_of(defs, e, id)
			return not st.is_empty() and d.stages.find(st) >= 1
	return false


## Where someone `away` keeps to after dark in wolf season: the village they are at (its ground, or
## within NEAR of it), else the spot they stand on (they stop for the night where they are).
static func _away_ground(world, e) -> Rect2i:
	for p in world.map.places:
		var a := Places.area(world, String(p.id))
		if a.size != Vector2i.ZERO and a.grow(NEAR).has_point(e.pos):
			return a.grow(NEAR)
	return Rect2i(e.pos - Vector2i(2, 2), Vector2i(5, 5))


## 1.3 (neighbour_traders): whether a walk to `to` would be refused by this think's keep-in (after
## dark in wolf season, or a storm's roof): an errand told so waits, it hasn't arrived.
static func kept_from(world, defs, to: Vector2i) -> bool:
	return (_keeping_in and not _keep_in.has_point(to)) or (_keep_roof and not Drench.roofed(world, defs, to))


## ...and where they sleep or warm themselves there: by a lit fire within Places.HOMELESS_REACH not
## shut to them (beside a shut hut's wall, where its hearth still warms), else where they stand.
## (-1, -1) when they are not `away`.
static func away_spot(world, defs, e) -> Vector2i:
	if not away(world, e, home_area(world, defs, e)):
		return Vector2i(-1, -1)
	return Places.warm_spot(world, defs, e, Rect2i(), false, true)   # (as for someone with no home: any lit fire in reach)


## 1.1: the spot list's radius that takes in all of the rect `r` from `from` (to the next ten, at most
## FAR_NEAR): a village's reach is searched with a list no bigger than it needs (they are kept).
static func _bound_radius(r: Rect2i, from: Vector2i) -> int:
	var lc := Vector2i(from.x / 8 * 8 + 4, from.y / 8 * 8 + 4)
	var far := maxi(maxi(absi(r.position.x - lc.x), absi(r.end.x - 1 - lc.x)), maxi(absi(r.position.y - lc.y), absi(r.end.y - 1 - lc.y)))
	return mini(FAR_NEAR, (far + 10) / 10 * 10)


## 1.1: whether the rect `r` reaches further than `radius` tiles from `from` on any side.
static func _reaches_past(r: Rect2i, from: Vector2i, radius: int) -> bool:
	return from.x - r.position.x > radius or r.end.x - 1 - from.x > radius or from.y - r.position.y > radius or r.end.y - 1 - from.y > radius


## The tiles beside terrain with a tag near a point, nearest first: worked out once per
## area (the map doesn't change) and then just checked for picked-clean spots.
static var _candidates := {}


## 0.29: one piece of the searches' groundwork, done ahead of need: a tag's mask, or the
## candidate list for the area someone stands in. The screen calls this while time is
## stopped, so the 20 to 80 ms a first search costs on the phone never lands in a frame
## of walking. Returns whether there was anything to do. Only caches the map decides: a
## world behaves the same with or without it.
## 0.55 (a 4x map: 30 s of it on the dev PC, 1.4 s in its first call, and 70 MB of lists for people
## who never search): near people first, the rest when a search asks. The ground is held as it
## stands at the first call (`Map.hold_ground`: what every mask is read from, as 0.29 built them
## all there and then), the walk and tag masks are made a band of rows a call, and then, for
## the bubble and then everyone within WARM_FAR of the player, nearest first: the drink spots
## about them and each tag's list for the square they stand in. The spot masks and the drink spots are made a square at a time by the
## searches themselves; nothing of the rest of the map is made until something asks.
static var _gather_tags := []
const WARM_TILES := 24000   # a band of mask rows a call: ~ as much work as one list
const WARM_FAR := 200       # tiles from the player: far villages warmed for (lifted when it nears 120)
static var _drink_warm := {}   # map id|square -> true: a drink search made from there

static func prewarm(world, defs) -> bool:
	if _gather_tags.is_empty():
		for pid in defs.ids("processes"):
			var tag := String(defs.get_def("processes", pid).get("requires", {}).get("terrain_tag", ""))
			if tag != "" and not tag in _gather_tags:
				_gather_tags.append(tag)
	var m = world.map
	m.hold_ground()
	if not _drink_spots.has(world.map_id):
		_hold_drink_ground(world, defs)
		return true
	var rows := maxi(1, WARM_TILES / maxi(1, m.width))
	if m.warm_mask("\twalk", rows):
		return true
	if Lazy.l("res://sim/systems/roads.gd").warm(m):   # 0.62.1: the lie of the land, for long walks (systems/roads.gd)
		return true
	for tag in _gather_tags:
		if m.warm_mask(tag, rows):
			return true
	for e in _warm_order(world):
		var dk := "%s|%d,%d" % [world.map_id, e.pos.x / DRINK_CELL, e.pos.y / DRINK_CELL]
		if not _drink_warm.has(dk):
			_drink_warm[dk] = true
			nearest_drink_spot(world, defs, e.pos)
			return true
		for tag in _gather_tags:
			var key := "%s|%s|%d,%d|%d" % [world.map_id, tag, e.pos.x / 8, e.pos.y / 8, NEAR]
			if not _candidates.has(key):
				_candidates[key] = _list_tag_spots(world, Vector2i(e.pos.x / 8 * 8 + 4, e.pos.y / 8 * 8 + 4), tag)
				return true
	# 0.57: the land about every village (Land.zone), a place and a ground a call; then each one's supply
	if Lazy.l("res://sim/systems/land.gd").warm(world, defs):
		return true
	if Lazy.l("res://sim/systems/chronicle.gd").warm_supply(world, defs):   # and what each village's land gives in a day
		return true
	if Lazy.l("res://sim/systems/groups.gd").warm_candidates(world):   # 0.72.1: where a band may camp (a grid row a call)
		return true
	# 0.56: last, the land's sites for a village founded (Exodus.site_candidates: seconds at once on
	# the map four times the size), a band of rows a call
	if Lazy.l("res://sim/systems/exodus.gd").warm_sites(world, defs, maxi(1, rows / 6)):
		return true
	return false


## 0.55: who the groundwork is for, in order: the bubble, then everyone else within WARM_FAR
## of the player, nearest first (ids break ties): the hourly tier and the far villages that
## may be lifted into it. (By distance, not tier: a world just loaded has its far villages in
## the hourly tier until the first minutes run.) Beyond that, a search makes its own.
static func _warm_order(world) -> Array:
	var pc = world.pc_entity()
	var at: Vector2i = pc.pos if pc != null and pc.pos != null else Vector2i.ZERO
	var t1 := []
	var far := []
	for e in world.living_people():   # (the living, in id order)
		if e.kind != "person" or not e.alive or e.pos == null:
			continue
		if e.tier <= 1:
			t1.append(e)
		else:
			var d: int = maxi(absi(e.pos.x - at.x), absi(e.pos.y - at.y))
			if d <= WARM_FAR:
				far.append([d, e.id, e])
	far.sort()
	return t1 + far.map(func(x): return x[2])


## 0.86: `list_tag` (default `tag`): the spot list searched, a tile counting only while it bears `tag`
## now (the lists are the ground as first held: rock quarried since is rubble, and is searched for
## rubble by the rock's list; a stump grubbed since is grass).
## 1.1 (reach_border): `inside` (when not empty), only spots within it.
## `past` (when not 0): the rings nearer than that passed over, a search of them having found nothing.
static func _search_tag_spot(world, from: Vector2i, tag: String, pid: String, radius := NEAR, list_tag := "", inside := Rect2i(), past := 0) -> Vector2i:
	var lt := tag if list_tag == "" else list_tag
	var bounded := inside.size != Vector2i.ZERO
	var key := "%s|%s|%d,%d|%d" % [world.map_id, lt, from.x / 8, from.y / 8, radius]
	if not _candidates.has(key):
		_candidates[key] = _list_tag_spots(world, Vector2i(from.x / 8 * 8 + 4, from.y / 8 * 8 + 4), lt, radius)
	var standing: Array = Work.standing_of(world._defs, pid)   # 0.63: not where felling left it bare (Work.check's rule)
	var m = world.map
	var lc := Vector2i(from.x / 8 * 8 + 4, from.y / 8 * 8 + 4)   # (the list's centre: it runs ring by ring out from there)
	var lim := 1 << 30
	if bounded:   # past the ring that holds the reach's furthest corner, nothing more is inside it
		lim = maxi(maxi(absi(inside.position.x - lc.x), absi(inside.end.x - 1 - lc.x)), maxi(absi(inside.position.y - lc.y), absi(inside.end.y - 1 - lc.y)))
	var list: Array = _candidates[key]
	var dep = world.depleted.get(pid)   # (1.1, speed: Work.depleted's table, looked up once a search)
	var now: int = world.time
	var no_standing := standing.is_empty()
	var i0 := 0
	if past > 0:   # the list runs ring by ring out from its centre: the first entry of ring `past`, by halves
		var hi := list.size()
		while i0 < hi:
			var mid := (i0 + hi) / 2
			var mp: Vector2i = list[mid][0]
			if maxi(absi(mp.x - lc.x), absi(mp.y - lc.y)) < past:
				i0 = mid + 1
			else:
				hi = mid
	for ci in range(i0, list.size()):
		var c: Array = list[ci]
		var p: Vector2i = c[0]
		if bounded and not inside.has_point(p):
			if maxi(absi(p.x - lc.x), absi(p.y - lc.y)) > lim:
				break
			continue
		if world.structure_at(p) != null or not m.walkable(p):   # (0.72.1: the list is the ground as first held: a ford broken up since is water)
			continue
		for q in c[1]:
			if (dep == null or not dep.get(q, 0) > now) and (no_standing or not Work.bare(world, standing, q)) and m.has_tag(q, tag) and not world.built_over(q):   # (Work.depleted, read once: 1.1); (0.91.1: not under a building)
				return p
	return Vector2i(-1, -1)


## 0.95: as _search_tag_spot, but never a spot inside `bounds`, and one outside `prefer` (a village's
## influence) first: the first outside both, else the first outside the bounds. (Covenant.outside_spot)
static func _search_outside(world, from: Vector2i, tag: String, pid: String, radius: int, bounds: Rect2i, prefer: Rect2i, also: Array = []) -> Vector2i:   # (0.96: `also`, neighbours' bounds kept out of too)
	var key := "%s|%s|%d,%d|%d" % [world.map_id, tag, from.x / 8, from.y / 8, radius]
	if not _candidates.has(key):
		_candidates[key] = _list_tag_spots(world, Vector2i(from.x / 8 * 8 + 4, from.y / 8 * 8 + 4), tag, radius)
	var standing: Array = Work.standing_of(world._defs, pid)
	var m = world.map
	var near := Vector2i(-1, -1)
	for c in _candidates[key]:
		var p: Vector2i = c[0]
		if bounds.has_point(p) or (near.x >= 0 and prefer.has_point(p)) or _in_rects(also, p):
			continue
		if world.structure_at(p) != null or not m.walkable(p):
			continue
		for q in c[1]:
			if bounds.has_point(q) or _in_rects(also, q):
				continue
			if not Work.depleted(world, q, pid) and (standing.is_empty() or not Work.bare(world, standing, q)) and m.has_tag(q, tag) and not world.built_over(q):
				if not prefer.has_point(p):
					return p
				near = p
				break
	return near


static func _in_rects(rects: Array, p: Vector2i) -> bool:
	for r in rects:
		if (r as Rect2i).has_point(p):
			return true
	return false


## 0.86: the tags of ground that is worked out to ground bearing `tag` (rubble: rock), from the
## terrain data's `worked_out_to`. Fixed by the data.
static var _worked_from_defs = null
static var _worked_from_tags := {}

static func _worked_from(world, tag: String) -> Array:
	var defs = world._defs
	if defs == null:
		return []
	if _worked_from_defs != defs:
		_worked_from_tags = {}
		_worked_from_defs = defs
		for tid in defs.ids("terrain"):
			var to := String(defs.get_def("terrain", tid).get("worked_out_to", ""))
			if to == "" or not defs.has("terrain", to):
				continue
			var to_tags: Array = defs.get_def("terrain", to).get("tags", [])
			for t in to_tags:
				var list: Array = _worked_from_tags.get(String(t), [])
				for st in defs.get_def("terrain", tid).get("tags", []):
					if not st in to_tags and not st in list:
						list.append(String(st))
				_worked_from_tags[String(t)] = list
	return _worked_from_tags.get(tag, [])


## [[walkable tile, [tagged neighbours]], ...] within NEAR of a point, nearest first (ring by
## ring, each ring in row order). Only each ring's edge is walked: the whole square per ring
## was radius-cubed work, which the day step's supply (radius 60, once per place) felt.
static func _list_tag_spots(world, from: Vector2i, tag: String, radius := NEAR) -> Array:
	var out := []
	var m = world.map
	var mask: PackedByteArray = m.tag_mask(tag)  # a byte per tile: has_tag's string search, nine times a tile, was the cost
	var w: int = m.width
	var h: int = m.height
	# 0.29: plain numbers in the loop (a walkable mask, no vectors until a tile is kept). A
	# first search of an area was 30 to 80 ms on the phone: a dropped frame each time an
	# away villager went for wood somewhere new. The list is the same.
	# only the tiles that will be kept (0.55: the blocks of the mask this search reaches, made now
	# if they aren't yet; the list is the same as the walk mask's)
	var walk: PackedByteArray = m.spot_mask_in(tag, Rect2i(from.x - radius, from.y - radius, radius * 2 + 1, radius * 2 + 1))
	var ox := PackedInt32Array()
	var oy := PackedInt32Array()
	for off in Work.AROUND:
		ox.append(off.x)
		oy.append(off.y)
	var n := ox.size()
	var fx := from.x
	var fy := from.y
	for r in range(0, radius):
		for dy in range(-r, r + 1):
			var y := fy + dy
			if y < 0 or y >= h:
				continue
			var edge: bool = absi(dy) == r
			var dx := -r
			while dx <= r:
				var x := fx + dx
				dx += 1 if edge or r == 0 else 2 * r
				if x < 0 or x >= w or walk[y * w + x] == 0:
					continue
				var tagged := []
				for k in n:
					var qx := x + ox[k]
					var qy := y + oy[k]
					if qx >= 0 and qy >= 0 and qx < w and qy < h and mask[qy * w + qx] != 0:
						tagged.append(Vector2i(qx, qy))
				if not tagged.is_empty():
					out.append([Vector2i(x, y), tagged])
	return out


static func _makes_food(defs, d: Dictionary) -> bool:
	for o in d.outputs:
		if defs.get_def("items", o.item).get("properties", {}).get("nutrition", 0.0) > 0.0:
			return true
	return false


static func _has_prop(defs, stacks: Array, prop: String) -> bool:
	for st in stacks:
		if defs.get_def("items", st.item).get("properties", {}).get(prop, 0.0) > 0.0:
			return true
	return false


static func food_in(defs, stacks: Array) -> float:
	var n := 0.0
	for st in stacks:
		n += float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) * st.qty
	return n


static func _food_carried(defs, e) -> float:
	return food_in(defs, e.inventory)


## 0.65: a run's firewood carried: FUEL_RUN logs, x the cart's carry while pushing one (the
## cart asked only once there are FUEL_RUN: a think asks this of everyone).
static func _fuel_run(world, defs, e) -> bool:
	var n := _fuel_count(defs, e.inventory)
	return n >= FUEL_RUN and n >= FUEL_RUN * Carts.armful(world, defs, e)


## 0.77: what of `stacks` lamp `lamp` burns (a lantern: charcoal only).
static func _lamp_fuel_count(defs, stacks: Array, lamp: Dictionary) -> int:
	var n := 0
	for st in stacks:
		if Places.lamp_takes(defs, lamp, String(st.item)):
			n += st.qty
	return n


static func _fuel_count(defs, stacks: Array) -> int:
	var n := 0
	for st in stacks:
		if defs.get_def("items", st.item).get("properties", {}).get("fuel", 0.0) > 0.0:
			n += st.qty
	return n
