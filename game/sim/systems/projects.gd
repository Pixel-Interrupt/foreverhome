extends RefCounted
## 1.0: a village's project (ask `village_projects`; the designer: "A village's head picks the weakest
## part of its draw as the village's project once needs and chores are covered (more food laid by, a
## new kind of building, goods to sell for coin, a band to a ruin), and villagers work it below
## chores; a project can send a band: wealth weakest, a band to a ruin or a trading caravan; a skill
## lacking (a building it can't make, a craft nobody knows), a band to seek a teacher (any skill, not
## only the three emergencies)").
##
##  - **Picking** (`day`, from Culture.day once its draw is kept: live at the Night's culture job, and
##    in a skip): each lived village whose head (Trouble.decider) finds needs and chores covered (no
##    food, fuel, water, beds, fields, arms, or plan want in Priorities, and nobody sick or hurt to
##    tend: Tend.patients) takes the weakest of four parts of its draw (Culture's `f`, each over its
##    ceiling: kinds of building, wealth, food, plantings; people and roads aren't a household's to
##    work at) that it can work at, the next weakest when it can't. A project stands HOLD_DAYS at
##    least, and is changed after that only for a part weaker by SWITCH or more, or once done.
##    The player's village picks its own while a villager heads it (its villagers work it; no band is
##    ever sent from it: its bands are the player's); when the player heads it, the player chooses
##    (command `set_project`, from the chore board), and none is picked for them.
##  - **The kinds** (`ai.proj.k` on the place entity):
##      `food` "more food laid by": food days a head raised by FOOD_STEP_DAYS (to the food part's
##        ceiling), worked as gathering food (AI gather_food; the day step's food round), not tapered
##        by Surplus while it stands (Surplus.taper);
##      `build` "a new kind of building": the first of BUILD_KINDS the village lacks (none standing or
##        planned) that someone of it can lay out (Plans.place_refusal), laid as the project's plan
##        (`proj` on the plan): its materials brought and its labour put in as any plan's, but at
##        SCORE; it isn't the household's one plan (Priorities.home_plan, Supply.plan_to_work,
##        Chronicle.standing_plan pass it over), so a bed or a field wanted meanwhile is laid beside it;
##      `plant` "more ground planted": a field laid the same way;
##      `wealth` "goods to sell for coin": every BAND_REST_DAYS a band to the nearest ruin within reach
##        (ExploreTrip.send, live), else a trading caravan of its own people (Rounds.send), else a
##        band to seek a craft nobody of it knows (Surplus.lacks);
##      `seek` (kinds weakest, and no lacking kind can be laid): a band to seek a teacher of what
##        blocks the first lacking kind (its plan, or the building skill it wants), or of a craft
##        nobody knows: Seek.start_npc (a real band) or Seek.settle_far (tier 3, a skip), every
##        BAND_REST_DAYS, one of the village's out at a time. Seek now takes any skill (an ungated one
##        learned to Seek.GOAL_LEVEL) or a building's plan.
##  - **Working it** (`option` for the AI, both live tiers; `member_day` for the day step and tier 3):
##    SCORE, between a life's aim (0.2) and the least chore (a lamp's 0.21), so every chore and want
##    comes first. Nothing new in the act: the option is an existing goal (gather_food, supply_plan,
##    build).
##  - **1.6.2** (food_project_gives_way; the designer's village, 57 days of food a head and a project for 73: 71
##    daytime hours went on food and an hour and a half on anyone's own wants): a food project pulls as hard as
##    the household is short of plenty (`pull`, Surplus's own measure: all of it under `enough_days` a head, more
##    in a hard year's wake, none once the surplus is full). Between, its score runs from SCORE down to LAID_BY,
##    so what people want for themselves (Longing, 0.125 to 0.207) and a life's aim come before it by as much as
##    they are short of them; the day step gives it that share of the spare hours, and what is left at the end.
##    Driven by: Food (the household's, in days laid by) against Purpose, Esteem, and Comfort.
##    Over-optimised: a village that only ever lays by food has full stores and an unhappy, idle-handed people.
##  - **1.6** (trade_projects, projects_by_backing): beside these four, a village has projects of its own
##    trade (systems/undertakings.gd, which picks, measures, and ends them all: "14/40"), chosen by who
##    is behind them (systems/backing.gd). `pick` and `covered` here are 1.5's way, for tools with those off.
## State (whole numbers and words, no format change): the place entity's `ai.proj` {k, x, t (the day
## set), n (food days a head wanted), p (the draw part), b (the day a band was last sent)}; `proj` on a
## project's plan (carried by the codec). Event `project_set` {place, k, x}.
## Ties and cost: CLAUDE.md "1.0: villagers' help, company, and projects". A pass over the map's places
## once a day (the head's wants, already cached for the hour; the draw already kept); a think reads one
## dictionary, and for a build project the plan's missing materials (as the plan wants' own option).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")

const CULTURE := "res://sim/systems/culture.gd"
const PRIORITIES := "res://sim/systems/priorities.gd"
const BUILDING := "res://sim/systems/building.gd"
const PLANS := "res://sim/systems/plans.gd"
const SEEK := "res://sim/systems/seek.gd"
const ROUNDS := "res://sim/systems/rounds.gd"
const EXPLORE_TRIP := "res://sim/systems/explore_trip.gd"
const SURPLUS := "res://sim/systems/surplus.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const BENT := "res://sim/systems/bent.gd"
const RAIDS := "res://sim/systems/raids.gd"
const UNDERTAKINGS := "res://sim/systems/undertakings.gd"   # 1.6 (trade_projects): the projects of a village's own trade, and how the head weighs them

const KEY := "proj"
const SCORE := 0.205               # below every chore (a lamp 0.21, a hearth 0.22, the wants 0.24 up), above a life's aim (0.2)
const HOLD_DAYS := 5               # a project stands this long before another part may take its place
const SWITCH := 0.1                # ...and then only for a part this much weaker (a share of its ceiling)
const FOOD_STEP_DAYS := 10.0       # a food project lays by this many more days a head
const BAND_REST_DAYS := 15         # a village sends a project's band at most this often
const PARTS := {1: "build", 2: "wealth", 3: "food", 4: "plant"}   # Culture.FACTORS' index -> the kind
const COVERED_BY := ["food", "fuel", "water", "beds", "fields", "arms", "plan"]   # Priorities' wants that are chores
const FIELD := "field"
const FIELDS_OVER := 2             # a plant project digs to this many fields past what the household works
## The kinds a village raises for "a new kind of building", the likeliest useful and cheapest first.
const BUILD_KINDS := ["drying_rack", "smokehouse", "root_cellar", "storehouse", "workshop", "well", "loom", "forge",
		"granary", "infirmary", "armoury", "training_yard", "archery_butts", "market_stall", "quarry", "watchtower", "mint"]
const CHOOSE := ["food", "build", "plant", "none"]   # what the player may set as their village's project
const LAID_BY := 0.13              # 1.6.2 (food_project_gives_way): a food project's score once the stores hold all the household could want: above idling (0.05), a spare hour's practice (0.12), and the least of anyone's own wants (Longing.LOW)
const NONE := {}


static func _pe(world, pid: String):
	if pid == "" or not world.place_ids.has(pid):
		return null
	return world.entities.get(int(world.place_ids[pid]))


## The project of `pid` ({} for none).
static func of(world, pid: String) -> Dictionary:
	var pe = _pe(world, pid)
	return pe.ai.get(KEY, NONE) if pe != null else NONE


## The project of `e`'s home.
static func of_e(world, e) -> Dictionary:
	return of(world, Places.home_id(world, e)) if e != null else NONE


static func _pc_home(world) -> String:
	var pc = world.pc_entity()
	return Places.home_id(world, pc) if pc != null and pc.alive else ""


# --- the head's day ------------------------------------------------------------------------------

## Once a day (Culture.day, after the draw is kept): each lived village's project picked, kept, or
## changed, and its band sent when one is due.
## `only`: that village's alone (1.7: the night takes a village a minute, Night.BY_PLACE).
static func day(world, defs, only := "") -> void:
	if world.map == null:
		return
	var Culture = Lazy.l(CULTURE)
	var pc_home := _pc_home(world)
	for pl in world.map.places:
		var pid := String(pl.id)
		if only != "" and pid != only:
			continue
		var pe = _pe(world, pid)
		if pe == null or Places.is_group_home(pid):
			continue
		if not Culture._lived(world, pid):
			if pe.ai.has(KEY):
				pe.ai.erase(KEY)
			continue
		var head = Culture._head(world, defs, pid)
		if head == null:
			continue
		if head.id == world.pc:
			_keep_chosen(world, defs, pid)   # (the player's choice stands: kept current, never picked for them)
			lay(world, defs, pid)
			continue
		if not Lazy.l(UNDERTAKINGS).off:
			Lazy.l(UNDERTAKINGS).pick(world, defs, pid, head)   # 1.6: from what the village is about, and all it is short of
		elif covered(world, defs, pid, head):
			pick(world, defs, pid, head)
		lay(world, defs, pid)   # (a build's or a field's plan, when none stands)
		var p := of(world, pid)
		if not p.is_empty() and pid != pc_home:
			_band(world, defs, pid, head, p)


## Whether `pid`'s needs and chores are covered, as its head sees them: no chore want in Priorities and
## nobody to tend.
static func covered(world, defs, pid: String, head) -> bool:
	var pri: Dictionary = Lazy.l(PRIORITIES).of(world, defs, head)
	for k in COVERED_BY:
		if pri.has(k):
			return false
	return Lazy.l("res://sim/systems/tend.gd").patients(world, defs, pid).is_empty()


## The draw's parts a project may work at, weakest first: [[index, share of its ceiling]].
static func weakest(world, pid: String) -> Array:
	var Culture = Lazy.l(CULTURE)
	var f: Array = Culture.state(world, pid).get("f", [])
	var out := []
	for i in PARTS:
		if i < f.size():
			var share: float = float(f[i]) / float(Culture.MOSTS[i])
			if share < 0.999:
				out.append([i, share])
	out.sort_custom(func(a, b): return float(a[1]) < float(b[1]) if float(a[1]) != float(b[1]) else int(a[0]) < int(b[0]))
	return out


## The head picks (or keeps) the project: the weakest part it can work at; the one standing kept
## HOLD_DAYS, then while no workable part is weaker by SWITCH, and while not done.
static func pick(world, defs, pid: String, head) -> void:
	var pe = _pe(world, pid)
	var cur: Dictionary = pe.ai.get(KEY, NONE)
	var today: int = Clock.day(world.time)
	var parts := weakest(world, pid)
	var cur_share := 2.0
	for pt in parts:
		if not cur.is_empty() and int(pt[0]) == int(cur.get("p", -1)):
			cur_share = float(pt[1])
	var live := not cur.is_empty() and not done(world, defs, pid, cur) and cur_share < 1.5
	if live and today - int(cur.get("t", today)) < HOLD_DAYS:
		return
	for pt in parts:
		if live and float(pt[1]) > cur_share - SWITCH:
			return   # (nothing weaker enough: the project stands)
		var p := make(world, defs, pid, head, int(pt[0]))
		if p.is_empty():
			continue
		if live and String(p.k) == String(cur.k) and String(p.get("x", "")) == String(cur.get("x", "")):
			return
		p["t"] = today
		if cur.has("b"):
			p["b"] = int(cur.b)
		_assign(world, pid, head, p)
		return
	if not live and not cur.is_empty():
		pe.ai.erase(KEY)


static func _assign(world, pid: String, by, p: Dictionary) -> void:
	var pe = _pe(world, pid)
	pe.ai[KEY] = p
	world.record("project_set", [by.id] if by != null else [], {"place": pid, "k": String(p.k), "x": String(p.get("id", p.get("x", "")))}, pid == _pc_home(world))


## A project for part `i` of `pid`'s draw that the village can work at, or {}.
static func make(world, defs, pid: String, head, i: int) -> Dictionary:
	var kind := String(PARTS.get(i, ""))
	match kind:
		"food":
			var days: float = _food_days(world, defs, pid)
			var most: float = float(Lazy.l(CULTURE).FOOD_MOST) * float(Lazy.l(CULTURE).FOOD_DAYS_PER_POINT)
			return {"k": "food", "p": i, "n": roundi(minf(most, days + FOOD_STEP_DAYS))}
		"plant":
			if _field_room(world, defs, pid) and Lazy.l(PLANS).place_refusal(defs, head, FIELD) == "" and not Lazy.l(BENT).against(world, defs, pid, FIELD):
				return {"k": "plant", "p": i, "x": FIELD}
		"build":
			var lack := lacking(world, defs, pid)
			for type in lack:
				if maker(world, defs, pid, type) != null:
					return {"k": "build", "p": i, "x": type}
			if pid == _pc_home(world):
				return NONE   # (the player's village sends no band: its seeking is the player's)
			for type in lack:
				var key := blocker(world, defs, pid, type)
				if key != "":
					return {"k": "seek", "p": i, "x": key}
			var craft := craft_to_seek(world, defs, pid)
			if craft != "":
				return {"k": "seek", "p": i, "x": craft}
		"wealth":
			if pid != _pc_home(world):
				return {"k": "wealth", "p": i}
	return NONE


## Whether a project is done: the food laid by, the kind of building standing, a field dug (its plan
## gone), a seek's skill brought home.
static func done(world, defs, pid: String, p: Dictionary) -> bool:
	match String(p.get("k", "")):
		"food":
			return _food_days(world, defs, pid) >= float(p.get("n", 0))
		"build":
			return _stands(world, pid, String(p.get("x", "")))   # 1.6: (a plan laid was called done, and another project taken up over it)
		"plant":
			return int(p.get("laid", 0)) == 1 and plan_of(world, pid) == null
		"wealth":   # 1.6: whoever was sent for it is home again (it had no end: let go after BAND_REST_DAYS, to nobody's credit)
			return int(p.get("b", -1)) >= int(p.get("t", 0)) and Clock.day(world.time) > int(p.b) and not _band_out(world, pid)
		"seek":
			var key := String(p.get("x", ""))
			return Lazy.l(PRIORITIES).members(world, pid).any(func(m): return Lazy.l(SEEK).knows(world, defs, m, key))
	return Lazy.l(UNDERTAKINGS).done(world, pid, p) if p.has("k") else false


## Whether `pid` would work another field: fewer than the household works (Priorities.fields_wanted)
## + FIELDS_OVER. (Plantings past that are its saplings' and woods', Saplings' own.)
static func _field_room(world, defs, pid: String) -> bool:
	var folk: Array = Lazy.l(PRIORITIES).members(world, pid)
	var want: int = Lazy.l(PRIORITIES).fields_wanted(world, defs, folk, pid) + FIELDS_OVER
	return Lazy.l("res://sim/systems/farming.gd").fields_in(world, defs, Places.area(world, pid)).size() < want


static func _food_days(world, defs, pid: String) -> float:
	return float(Places.food_days(world, defs, pid, float(Lazy.l(RAIDS).per_day_food(defs))).days)


## 1.6.2 (food_project_gives_way): how hard `pid`'s project pulls, 0 to 1: more food laid by, as the household is
## short of plenty (Surplus); any other, in full.
static func pull(world, defs, pid: String, p: Dictionary) -> float:
	if String(p.get("k", "")) != "food":
		return 1.0
	return 1.0 - float(Lazy.l(SURPLUS).reckon(world, defs, pid).get("s", 0.0))


## The day step: the spare hours `e` has left after their own wants and practice, to a food project that gave way to
## them. The hours used.
static func last_hours(world, defs, e, hours: float, d) -> float:
	if hours <= 0.0 or e.id == world.pc:
		return 0.0
	var pid := Places.home_id(world, e)
	var p := of(world, pid)
	if String(p.get("k", "")) != "food" or pull(world, defs, pid, p) >= 1.0 or _food_days(world, defs, pid) >= float(p.get("n", 0)):
		return 0.0
	e.ai[Lazy.l(UNDERTAKINGS).FOR_ALL] = 1
	var used: float = Lazy.l("res://sim/systems/chronicle.gd").food_round(world, defs, d, hours)
	e.ai.erase(Lazy.l(UNDERTAKINGS).FOR_ALL)
	return used


## The kinds of BUILD_KINDS `pid` lacks (none standing, none planned), not against its ways, in order.
static func lacking(world, defs, pid: String) -> Array:
	var out := []
	for type in BUILD_KINDS:
		if defs.has("structures", type) and not _has_kind(world, defs, pid, type) and not Lazy.l(BENT).against(world, defs, pid, type):
			out.append(type)
	return out


static func _stands(world, pid: String, type: String) -> bool:
	for s in Places.in_area(world, Places.area(world, pid)):
		if String(s.type) == type:
			return true
	return false


static func _has_kind(world, defs, pid: String, type: String) -> bool:
	var area := Places.area(world, pid)
	if _stands(world, pid, type):
		return true
	var B = Lazy.l(BUILDING)
	for pl in world.plans:
		if String(pl.type) == type and B.of_home(world, pl, area):
			return true
	return false


## Who of `pid` could lay out `type` (knows its plan, has the skill), or null.
static func maker(world, defs, pid: String, type: String):
	for m in Lazy.l(PRIORITIES).members(world, pid):
		if m.id != world.pc and Lazy.l(PLANS).place_refusal(defs, m, type) == "":
			return m
	return null


## What a band would seek so `pid` could lay out `type`: its plan when nobody knows it, else the
## building skill when nobody has the level (and Seek's goal reaches it); only when someone of
## another village teaches it. "" for nothing.
static func blocker(world, defs, pid: String, type: String) -> String:
	var Seek = Lazy.l(SEEK)
	var b: Dictionary = defs.get_def("structures", type).get("build", NONE)
	var folk: Array = Lazy.l(PRIORITIES).members(world, pid)
	var key := ""
	if bool(b.get("plan", false)) and not folk.any(func(m): return Seek.knows(world, defs, m, Seek.PLAN_KEY + type)):
		key = Seek.PLAN_KEY + type
	else:
		var sk := String(b.get("skill", ""))
		if sk == "" or float(b.get("min_level", 0)) > Seek.GOAL_LEVEL or folk.any(func(m): return float(m.skills.get(sk, 0.0)) >= float(b.get("min_level", 0))):
			return ""
		key = sk
	return key if not Seek.teachers(world, defs, key, pid).is_empty() else ""


## A craft nobody of `pid` knows (Surplus.lacks) that someone elsewhere teaches, or "".
static func craft_to_seek(world, defs, pid: String) -> String:
	var Seek = Lazy.l(SEEK)
	for sk in Lazy.l(SURPLUS).lacks(world, defs, pid):
		if not Seek.teachers(world, defs, String(sk), pid).is_empty():
			return String(sk)
	return ""


## The player's village headed by the player: their choice kept current (a build's kind re-chosen when
## it stands; done food raised again).
static func _keep_chosen(world, defs, pid: String) -> void:
	var p := of(world, pid)
	if not p.is_empty() and p.has("id") and not Lazy.l(UNDERTAKINGS).off:   # 1.6: one of its own trade: counted, and over once it's done
		Lazy.l(UNDERTAKINGS).keep(world, defs, pid, world.pc_entity())
		return
	if p.is_empty() or not done(world, defs, pid, p):
		return
	var pc = world.pc_entity()
	var again := chosen(world, defs, pc, String(p.k))
	var pe = _pe(world, pid)
	if again.is_empty():
		pe.ai.erase(KEY)
	else:
		again["t"] = Clock.day(world.time)
		pe.ai[KEY] = again


# --- the band ----------------------------------------------------------------------------------

## A project's band, every BAND_REST_DAYS, one at a time: wealth a ruin band (live) or a caravan, else a
## seeker of a craft; seek a seeker of its key. Never from the player's village.
static func _band(world, defs, pid: String, head, p: Dictionary) -> void:
	var k := String(p.get("k", ""))
	if not k in ["wealth", "seek"]:
		return
	var today: int = Clock.day(world.time)
	if p.has("b") and today - int(p.b) < BAND_REST_DAYS:
		return
	if _band_out(world, pid):
		return
	var sent := false
	if k == "wealth":
		if not world.skipping and head.tier != 3 and Lazy.l(EXPLORE_TRIP).send(world, defs, head) == "":
			sent = true
		elif Lazy.l(ROUNDS).send(world, defs, pid):
			sent = true
		else:
			var craft := craft_to_seek(world, defs, pid)
			sent = craft != "" and _seeker(world, defs, pid, craft)
	else:
		sent = _seeker(world, defs, pid, String(p.get("x", "")))
	if sent:
		p["b"] = today


static func _seeker(world, defs, pid: String, key: String) -> bool:
	var Seek = Lazy.l(SEEK)
	var l = Seek.seeker_of(world, defs, pid)
	if l == null or key == "":
		return false
	if world.skipping or l.tier == 3:
		return Seek.settle_far(world, defs, l, key)
	return Seek.start_npc(world, defs, l, key)


## Whether one of `pid`'s people is out on a band or a round already.
static func _band_out(world, pid: String) -> bool:
	for m in Places.members(world, pid):
		if m.ai.has("sally") or m.ai.has("seek_far") or m.ai.has("round") or m.ai.has("escort") or m.ai.has("cure"):
			return true
	return false


# --- working it ----------------------------------------------------------------------------------

## The project's own plan at `pid` (a build's or a field's), or null.
static func plan_of(world, pid: String):
	var area := Places.area(world, pid)
	if area.size == Vector2i.ZERO:
		return null
	var B = Lazy.l(BUILDING)
	for pl in world.plans:
		if pl.has(KEY) and B.of_home(world, pl, area):
			return pl
	return null


## Whether a plan is a village project's (passed over as the household's one plan).
static func is_project_plan(pl) -> bool:
	return pl is Dictionary and pl.has(KEY)


## The project's plan laid if it is a build or a field and none stands: by whoever can lay it out.
## Live at the day's turn (from `day`'s pick and from the day's work); "" or why not.
static func lay(world, defs, pid: String) -> String:
	var p := of(world, pid)
	if not String(p.get("k", "")) in ["build", "plant", "raise"] or plan_of(world, pid) != null:
		return "nothing to lay"
	if int(p.get("laid", 0)) == 1:
		return "laid"
	if String(p.k) == "raise":
		return Lazy.l(UNDERTAKINGS).lay(world, defs, pid, p)
	var type := String(p.get("x", ""))
	var by = maker(world, defs, pid, type)
	if by == null:
		var pc = world.pc_entity()
		if pid == _pc_home(world) and Lazy.l(PLANS).place_refusal(defs, pc, type) == "":
			by = pc
	if by == null:
		return "nobody can"
	var area := Places.area(world, pid)
	var at: Vector2i = Lazy.l(PRIORITIES).site_for(world, defs, area, type)
	if at.x < 0:
		return "no room"
	var why: String = Lazy.l(BUILDING).place(world, defs, type, at, by.id)
	if why != "":
		return why
	world.plans[-1][KEY] = 1
	if String(p.k) == "plant":
		p["laid"] = 1
	return ""


## The AI's option for `e` (not the player): the project's work at SCORE, or {} for none. Food: gather
## it while short of the project's days. A plan: the first material `e` can bring that nobody has in
## hand for it, else its labour.
static func option(world, defs, e, home: Rect2i, board: Dictionary) -> Dictionary:
	var pid := Places.home_id(world, e)
	var p := of(world, pid)
	if p.is_empty():
		return NONE
	var U = Lazy.l(UNDERTAKINGS)
	match String(p.get("k", "")):
		"food":
			if _food_days(world, defs, pid) < float(p.get("n", 0)):
				return {"name": "gather_food", "score": lerpf(LAID_BY, SCORE, pull(world, defs, pid, p)), "project": 1}
		"build", "plant", "raise":
			var pl = plan_of(world, pid)
			if pl == null or not (U.off or U.fed(world, defs, pid)):
				return NONE
			var B = Lazy.l(BUILDING)
			var AI = Lazy.l("res://sim/systems/ai.gd")
			var Claims = Lazy.l("res://sim/systems/claims.gd")
			var miss: Dictionary = B.missing(defs, pl)
			if miss.is_empty():
				var bkey := "plan:%d" % int(pl.id)
				if B.season_refusal(world, defs, String(pl.type)) == "" and not Claims.full(board, bkey, B.hours_left(defs, pl)):
					return {"name": "build", "plan": int(pl.id), "score": SCORE, "claim": bkey, "project": 1}
				return NONE
			var items: Array = miss.keys()
			items.sort()
			for item in items:
				var skey := "supply:%d:%s" % [int(pl.id), String(item)]
				if Claims.full(board, skey, Claims.gather_hours(defs, String(item), int(miss[item])), Claims.SUPPLY_HANDS):
					continue
				if AI.can_supply(world, defs, e, String(item), home):
					return {"name": "supply_plan", "plan": int(pl.id), "item": String(item), "score": SCORE, "claim": skey, "project": 1}
			return NONE
	return U.option(world, defs, e, pid, p, SCORE)


## The day step's and tier 3's share of the project, a member's spare hours (Chronicle._member_day's
## last part, after every chore): a build's plan worked (Chronicle._build), or food gathered while short
## (Chronicle's food round). The hours used.
static func member_day(world, defs, e, hours: float, d) -> float:
	e.ai[Lazy.l(UNDERTAKINGS).FOR_ALL] = 1   # 1.6: work the village asked for is work others value (Longing.gave)
	var used := _member_day(world, defs, e, hours, d)
	e.ai.erase(Lazy.l(UNDERTAKINGS).FOR_ALL)
	return used


static func _member_day(world, defs, e, hours: float, d) -> float:
	if hours <= 0.0 or e.id == world.pc:
		return 0.0
	var pid := Places.home_id(world, e)
	var p := of(world, pid)
	if p.is_empty():
		return 0.0
	var Chronicle = Lazy.l("res://sim/systems/chronicle.gd")
	match String(p.get("k", "")):
		"food":
			if _food_days(world, defs, pid) < float(p.get("n", 0)):
				return Chronicle.food_round(world, defs, d, hours * pull(world, defs, pid, p))
		"build", "plant", "raise":
			if not (Lazy.l(UNDERTAKINGS).off or Lazy.l(UNDERTAKINGS).fed(world, defs, pid)):
				return 0.0
			if plan_of(world, pid) == null:
				lay(world, defs, pid)
			var pl = plan_of(world, pid)
			if pl != null:
				return Chronicle._build(world, defs, e, pl, hours, d.supply, d.taken)
			return 0.0
	return Lazy.l(UNDERTAKINGS).member_day(world, defs, e, pid, p, hours, d)


# --- the player's village -------------------------------------------------------------------------

## What the player heading `e`'s village would set for `k` ("food", "build", "plant"): {} when it can't.
static func chosen(world, defs, e, k: String) -> Dictionary:
	var pid := Places.home_id(world, e)
	match k:
		"food":
			return make(world, defs, pid, e, 3)
		"plant":
			return {"k": "plant", "p": 4, "x": FIELD} if _field_room(world, defs, pid) and (Lazy.l(PLANS).place_refusal(defs, e, FIELD) == "" or maker(world, defs, pid, FIELD) != null) else NONE
		"build":
			for type in lacking(world, defs, pid):
				if maker(world, defs, pid, type) != null or Lazy.l(PLANS).place_refusal(defs, e, type) == "":
					return {"k": "build", "p": 1, "x": type}
	if Lazy.l(UNDERTAKINGS).row(k).is_empty():
		return NONE
	for o in Lazy.l(UNDERTAKINGS).offers(world, defs, pid, e):   # 1.6: one of the village's own trade, if anybody could begin on it now
		if String(o.id) == k:
			return o.p
	return NONE


## Whether `e` heads `pid`, their own village (so sets its project).
static func heads(world, defs, e, pid: String) -> bool:
	if e == null or pid == "" or Places.home_id(world, e) != pid or not world.place_ids.has(pid) or Places.is_group_home(pid):
		return false
	var head = Lazy.l(CULTURE)._head(world, defs, pid)
	return head != null and head.id == e.id


## Why the player can't set `k` as their village's project ("" if they can).
static func refusal(world, defs, e, k: String) -> String:
	if not k in CHOOSE and Lazy.l(UNDERTAKINGS).row(k).is_empty():
		return "That's no project."
	var pid := Places.home_id(world, e)
	if pid == "" or not world.place_ids.has(pid) or Places.is_group_home(pid):
		return "You have no village of your own."
	var head = Lazy.l(CULTURE)._head(world, defs, pid)
	if head == null or head.id != e.id:
		return "Only the head of the village sets its project."
	if k == "none":
		return "" if not of(world, pid).is_empty() else "There's no project to drop."
	if chosen(world, defs, e, k).is_empty():
		return {"food": "The stores are as full as they'll be.", "plant": "There are fields enough to work.",
				"build": "Nobody here knows how to raise anything new."}.get(k, "Not now.")
	return ""


## Command `set_project {k}`: the player, heading their village, sets (or drops) its project.
static func set_by(world, defs, e, k: String) -> String:
	var why := refusal(world, defs, e, k)
	if why != "":
		return why
	var pid := Places.home_id(world, e)
	if k == "none":
		Lazy.l(UNDERTAKINGS).drop(world, defs, pid, e)
		return ""
	var p := chosen(world, defs, e, k)
	p["t"] = Clock.day(world.time)
	if not of(world, pid).is_empty():
		Lazy.l(UNDERTAKINGS).drop(world, defs, pid, e)
	_assign(world, pid, e, p)
	return ""


## The project in the player's words: "Laying more food by." "Raising a granary." ... ("" for none).
static func words(world, defs, pid: String) -> String:
	var p := of(world, pid)
	if p.has("id"):
		return Lazy.l(UNDERTAKINGS).words(world, defs, pid, p)
	match String(p.get("k", "")):
		"food":
			return "Laying more food by."
		"build":
			return "Raising %s." % _a(String(defs.get_def("structures", String(p.get("x", ""))).get("label", "something new")).to_lower())
		"plant":
			return "Digging another field."
		"wealth":
			return "Building up wealth: sending bands to ruins and goods to market."
		"seek":
			var key := String(p.get("x", ""))
			var Seek = Lazy.l(SEEK)
			if Seek.is_plan(key):
				return "Sending someone to learn how to build %s." % _a(String(defs.get_def("structures", Seek.plan_of(key)).get("label", "something new")).to_lower())
			return "Sending someone to learn %s." % String(defs.get_def("skills", key).get("label", "a craft")).to_lower()
	return ""


static func _a(w: String) -> String:
	return ("an " if w.left(1) in ["a", "e", "i", "o", "u"] else "a ") + w
