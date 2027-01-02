extends RefCounted
## Being asked (0.50; playtest: "as the PC I need some challenges, threats, etc... make sure it
## scales nicely"). People who need what their own household can't give ask someone who could:
## a household with a sick member and no healer at home sends to a healer they know; a household
## going short asks one with food to spare that thinks well of them; a village a long way off
## sends someone. Whom they ask follows from who is able (`Sight.able`, the same test the
## player's own reading uses), from bonds and regard (the asker's for them), from nearness, and
## from standing (what everyone thinks of the helper on the whole), so a respected, skilled player
## is asked more as their standing grows, with no switch for it. The player is one of the people
## who can be asked, and NPCs are asked the same way (parity): an NPC asked says yes by the honour
## chance (their regard for the asker) and helps at once, off the map, as households already care
## for their own (`Disease._care`).
##
## The player is asked through a petition (petitions.gd, kind "help"): a choice that waits, like
## the storyteller's. Saying yes is a pledge (`pc.ai.pledge`), kept by doing it (treating them,
## a dose, mending), broken by letting it run out. Refusing costs a little regard; ignoring it
## costs more; and if someone who asked dies, or the household goes on short after you let them
## down, the household remembers (`pc.ai.let_down`, bonds tested).
##
## Standing obligations come the same way: a quarrel between two people is brought to someone
## both of them think well of, the most respected first; an orphaned child still growing up is
## taken in by the most respected household that will. Both by standing, not by date.
##
## Bounded: asks reach the player through a small budget (PER_DAY, at most BUDGET_MOST, one at a
## time, REST between), so a crowded century brings a few that matter, never a queue. The rest go
## to whoever else could help. Live only (not in the day step or a skip): once a day at ASK_HOUR,
## and pledges checked hourly. No draw on world.rng unless someone has something to ask today.
##
## State: the homestead entity's `ai.asks` {b (hundredths), at, asked {key: time}, n}; the
## player's `ai.pledge` and `ai.let_down`; pending children's `foster`. Whole numbers only.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const CHILDREN := "res://sim/systems/children.gd"   # 0.84: the children at home

const KIND := "help"
const ASK_HOUR := 9
const PER_DAY := 0.6             # asks a day the player can be brought...
const BUDGET_MOST := 2.0         # ...saved up to this many
const COST := 1.0                # an ask
const COST_DEADLY := 0.5         # an ask for someone who may die: it gets through more easily
const REST_HOURS := 16           # between asks to the player
const ASKABLE := ["sick", "hurt", "wounded", "hungry", "thirsty", "short_food"]
const NPC_HOWS := ["treat", "food", "water"]   # what an NPC does off the map (a dose too: "dose:")
const REACH := 200               # tiles between homes: further than this, only those with a bond
const DISLIKE := -10.0           # nobody asks someone they think this little of
const AGAIN_DAYS := 2            # the same need is not brought again for this long
const CHANCE_LEAST := 0.25       # a day's chance a household asks: urgency, between these
const CHANCE_MOST := 0.9
const HOURS_HEAL := 18           # a petition for healing waits this long
const HOURS_FOOD := 24
const HOURS_STANDING := 36
const PLEDGE_HOURS := 24         # a "yes, I'll come" is kept within this
const SETTLE_HOURS := 48
const PARCEL_DAYS := 3.0         # food a household going short is sent: days a head...
const PARCEL_SHARE := 0.25       # ...no more than this of the giver's
const WARM_YES := 2.0            # what the asker thinks of a yes
const WARM_KEPT := 6.0           # of a pledge kept or help given
const WARM_KEPT_HOUSE := 2.0     # each of the household
const COLD_NO := 3.0             # a no
const COLD_LAPSE := 5.0          # no answer at all
const COLD_BROKEN := 8.0         # a yes not kept
const COLD_HOUSE := 2.0          # each of the household, for a lapse or a broken pledge
const LET_DOWN_DAYS := 10        # someone who asked and was let down, dying within this...
const LET_DOWN_DIED := 12.0      # ...their household thinks this much less of you
const LET_DOWN_MOST := 6
const QUARREL_AT := -20.0        # two who think this little of each other have a quarrel
const MADE_UP_AT := -10.0        # 0.72: both think better than this of each other: it has settled itself (not mere drift past QUARREL_AT)
const QUARREL_CHANCE := 0.3      # a day that it is brought to someone
const QUARREL_REST_DAYS := 20
const MEDIATOR_REGARD := 10.0    # both must think this well of whoever settles it
const SETTLED := 12.0            # what settling it does, each way
const ORPHAN_CHANCE := 0.5
const FOSTER_WARMTH := 30.0
const STANDING_PER := 40.0       # standing: x(1 + others' average regard / this)

static var off := false          # older checks and benchmarks that want the world without asks
static var last_usec := 0        # what the last turn of asking cost (tools: sight050_days)
static var worst_usec := 0       # the costliest minute of asking since a tool last cleared it


# --- state -----------------------------------------------------------------------------------------

static func state(world) -> Dictionary:
	var home = world.entities.get(world.homestead)
	if home == null:
		return {}
	if not home.ai.has("asks"):
		home.ai["asks"] = {"b": roundi(COST * 100.0), "at": -REST_HOURS * Clock.HOUR, "asked": {}, "n": 0}
	return home.ai.asks


static func owns(kind: String) -> bool:
	return kind == KIND


# --- the hour and the day ----------------------------------------------------------------------------

## Once a game hour (Sim.step, live only): pledges kept or broken, the let-down remembered.
static func hour(world, defs) -> void:
	if off or world.skipping:
		return
	var pc = world.pc_entity()
	if pc == null:
		return
	var p: Dictionary = pc.ai.get("petition", {})
	if owns(String(p.get("kind", ""))):
		Lazy.l("res://sim/systems/petitions.gd").hour(world, defs)   # (the storyteller's hour does it too: twice is harmless)
	if pc.alive:
		_pledge_hour(world, defs, pc)
		_let_down_hour(world, defs, pc)


## Once a game minute (Sim.step, live only): in the hour from ASK_HOUR, the morning's turn on the
## hour (the budget; quarrels and orphans), then each household at its own minute (minute_of),
## so the asking is spread over the hour rather than one long frame.
static func minute(world, defs) -> void:
	if off or world.skipping or Clock.hour(world.time) != ASK_HOUR:
		return
	var m := Clock.minute(world.time)
	var s := state(world)
	if s.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	if m == 0:
		morning(world, defs, s)
	for p in world.map.places:
		if minute_of(String(p.id)) == m and world.place_ids.has(String(p.id)):
			household(world, defs, s, String(p.id))
	last_usec = Time.get_ticks_usec() - t0
	worst_usec = maxi(worst_usec, last_usec)


## A household's minute of the asking hour: 1..59, from its id (no draw).
static func minute_of(pid: String) -> int:
	var h := 0
	for i in pid.length():
		h = (h * 31 + pid.unicode_at(i)) % 9973
	return 1 + h % 59


## The day's asks all at once (checks and tools): the morning's turn, then every household.
static func day(world, defs) -> void:
	var s := state(world)
	if s.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	morning(world, defs, s)
	for p in world.map.places:
		if world.place_ids.has(String(p.id)):
			household(world, defs, s, String(p.id))
	last_usec = Time.get_ticks_usec() - t0


## The morning's turn: the player's budget grows, old asks are forgotten, a quarrel or an orphan
## may be brought to someone.
static func morning(world, defs, s: Dictionary) -> void:
	s.b = mini(roundi(BUDGET_MOST * 100.0), int(s.b) + roundi(PER_DAY * 100.0))
	_forget(world, s)
	Sight.memo = {}
	_quarrels(world, defs, s)
	_orphans(world, defs, s)
	Sight.memo = null
	Lazy.l("res://sim/systems/repute.gd").morning(world, defs)   # 0.59: a village short of hands sends to a helper it has heard of


## One household: its most urgent askable need that nobody of it could meet may be asked of
## someone who could.
static func household(world, defs, s: Dictionary, pid: String) -> void:
	var members: Array = Sight._members(world, pid)
	if members.is_empty() or Places.is_group_home(pid):
		return
	Sight.memo = {}   # (what each home has, counted once for this household's asking)
	var pick := {}
	for c in Sight.household_cases(world, defs, pid, members):   # the most urgent need the household can't meet itself
		if not String(c.k) in ASKABLE or int(c.who) == world.pc or s.asked.has(_key(c)):   # (the player sees to themself)
			continue
		if int(c.who) >= 0 and world.entities.has(int(c.who)) and world.entities[int(c.who)].ai.has("cure"):
			continue   # 1.7: gone to be healed (systems/cure.gd)
		if _can_itself(world, defs, members, c):
			continue
		if pick.is_empty() or float(c.u) > float(pick.u):
			pick = c
	var asker = _asker(world, members, pick) if not pick.is_empty() else null
	var cands := candidates(world, defs, asker, pick) if asker != null else []
	if not cands.is_empty() and world.rng.randf() < clampf(float(pick.u), CHANCE_LEAST, CHANCE_MOST):
		s.asked[_key(pick)] = world.time
		_ask(world, defs, s, asker, pick, cands)
	Sight.memo = null


static func _key(c: Dictionary) -> String:
	return "%s|%d|%s" % [String(c.k), int(c.who), String(c.home)]


static func _forget(world, s: Dictionary) -> void:
	for k in s.asked.keys():
		var rest: int = QUARREL_REST_DAYS if String(k).begins_with("q|") else AGAIN_DAYS
		if world.time - int(s.asked[k]) >= rest * Clock.DAY:
			s.asked.erase(k)


## Whether someone of the household (not the one in need) could see to it.
## The same answer as asking `Sight.able` of each of them, worked out from what the household has
## as a whole (`_household_has`, once a household): someone else of it who can treat, mend or knit,
## a remedy for them in another's pack or the stores at home, food or water carried or to spare.
static func _can_itself(world, defs, members: Array, c: Dictionary) -> bool:
	var k := String(c.k)
	if k == "short_food":
		return false
	var who := int(c.who)
	var h: Dictionary = _household_has(world, defs, members)
	var others := func(ids: Array) -> bool: return ids.any(func(id): return id != who)
	match k:
		"sick", "hurt", "wounded":
			if int(c.get("treatable", 0)) == 1 and k != "wounded" and others.call(h.treat if int(c.get("med", 1)) <= 1 else h.treat.filter(func(id): return Sight.can_treat(world.entities.get(id), int(c.med)))):
				return true
			if k != "sick" and (others.call(h.mend) or (k == "hurt" and int(c.get("treatable", 0)) == 0 and others.call(h.knit))):
				return true
			var e = world.entities.get(who)
			if e != null:
				var Remedies = Lazy.l("res://sim/systems/remedies.gd")
				for item in Remedies.ranked(defs):
					var held: Array = h.rem.get(item, [])
					if (h.home_rem.has(item) or others.call(held)) and Remedies.refusal(world, defs, e, item) == "":
						return true
			return false
		"hungry", "thirsty":
			var prop := "food" if k == "hungry" else "water"
			return bool(h["spare_" + prop]) or others.call(h[prop])
	for m in members:   # (anything else: ask each, as the reading does)
		if m.id != who and float(Sight.able(world, defs, m, c).can) >= Sight.ABLE:
			return true
	return false


## What a household's people have between them, for `_can_itself`: ids of those not in a bad
## spell who can treat, mend, knit; remedies by who carries them, and in the stores; who carries
## 2+ of food or drink; whether home has either to spare (Sight._home_spare).
static func _household_has(world, defs, members: Array) -> Dictionary:
	var key := "has|%d" % (members[0].id if not members.is_empty() else -1)
	if Sight.memo != null and Sight.memo.has(key):
		return Sight.memo[key]
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var Remedies = Lazy.l("res://sim/systems/remedies.gd")
	var h := {"treat": [], "mend": [], "knit": [], "rem": {}, "food": [], "water": [], "home_rem": {}, "spare_food": false, "spare_water": false}
	var home := ""
	for m in members:
		if not m.alive or m.in_break:
			continue
		home = Places.home_id(world, m)
		if Sight.can_treat(m):
			h.treat.append(m.id)
		if Magic.spell_with(defs, m, "mend") != "":
			h.mend.append(m.id)
		if Magic.spell_with(defs, m, "knit") != "":
			h.knit.append(m.id)
		for st in m.inventory:
			if Remedies.is_remedy(defs, String(st.item)):
				if not h.rem.has(String(st.item)):
					h.rem[String(st.item)] = []
				h.rem[String(st.item)].append(m.id)
		if Sight._carried(defs, m, "nutrition") >= 2:
			h.food.append(m.id)
		if Sight._carried(defs, m, "hydration") >= 2:
			h.water.append(m.id)
	if home != "":
		h.home_rem = Sight._home_remedies(world, defs, home)
		var one = members[0]
		h.spare_food = Sight._home_spare(world, defs, one, "nutrition")
		h.spare_water = Sight._home_spare(world, defs, one, "hydration")
	if Sight.memo != null:
		Sight.memo[key] = h
	return h


## Who of the household goes to ask: kin of the one in need first, else the first of the others,
## else (alone) the one in need. Never the player (the player's own needs are theirs to see to).
static func _asker(world, members: Array, c: Dictionary):
	var who := int(c.who)
	var first = null
	for m in members:
		if m.id == who or m.id == world.pc or m.in_break:
			continue
		if who >= 0 and not Social.bonds_between(world, m.id, who).is_empty():
			return m
		if first == null:
			first = m
	if first != null:
		return first
	var e = world.entities.get(who)
	return e if e != null and e.alive and e.id != world.pc else null


## Everyone who could help with `c`, with the weight `asker` gives them: [[person, weight, how]],
## in id order. Able (`Sight.able`), not of the household, not a band's or a stranger passing,
## not disliked, near enough (or bound to them), weighed by can x trust x nearness x standing.
static func candidates(world, defs, asker, c: Dictionary) -> Array:
	var own: bool = Sight.memo == null
	if own:
		Sight.memo = {}   # (a home's food and remedies counted once for all its people)
	var out := _candidates(world, defs, asker, c)
	if own:
		Sight.memo = null
	return out


static func _candidates(world, defs, asker, c: Dictionary) -> Array:
	var out := []
	var home := String(c.home)
	var at: Vector2i = Places.area(world, home).get_center()
	var idx: Dictionary = _standing_index(world, defs)
	var Repute = Lazy.l("res://sim/systems/repute.gd")   # 0.59: a name heard of reaches further, and weighs more
	var known_for: String = Repute.deed_for_case(String(c.k))
	var far_from: float = Repute.seek_from(defs)
	for o in world.living_people():
		if o.kind != "person" or not o.alive or o.hostile or o.in_break or o.ai.has("undead") or o.ai.has("trader") or o.id == int(c.who):
			continue
		var oh := Places.home_id(world, o)
		if oh == home or (oh != "" and Places.is_group_home(oh)) or (oh == "" and o.id != world.pc):
			continue
		var a := Sight.able(world, defs, o, c)
		if float(a.can) < Sight.ABLE:
			continue
		if o.id != world.pc and not (String(a.how) in NPC_HOWS or String(a.how).begins_with("dose:")):
			continue   # (a spell is cast beside someone: an NPC off the map can't)
		var regard: float = Social.opinion(world, asker.id, o.id)
		if regard <= DISLIKE:
			continue
		var bond: bool = not Social.bonds_between(world, asker.id, o.id).is_empty() or (int(c.who) >= 0 and not Social.bonds_between(world, int(c.who), o.id).is_empty())
		var d: int = Sight._dist(at, Sight.where(world, o))
		var fame: float = Repute.heard_as(world, asker, o.id, known_for) if known_for != "" else 0.0
		if d > REACH and not bond and fame < far_from:
			continue
		var trust: float = clampf(1.0 + regard / 25.0, 0.2, 4.0) + (1.0 if bond else 0.0)
		var near: float = 1.0 / (1.0 + float(d) / 50.0)
		var row: Array = idx.get(o.id, [0.0, 0])
		var avg: float = float(row[0]) / float(row[1]) if int(row[1]) > 0 else 0.0
		var standing: float = clampf(1.0 + avg / STANDING_PER, 0.5, 3.0)
		out.append([o, float(a.can) * trust * near * standing * (1.0 + fame / 100.0), String(a.how)])
	return out


## Others' regard for each person: {id: [sum, count]} (Standing's index: exact and kept).
static func _standing_index(world, defs) -> Dictionary:
	var Standing = Lazy.l("res://sim/systems/standing.gd")
	var cfg: Dictionary = _esteem_cfg(defs)
	return Standing._regard_index(world, float(cfg.get("respect_at", 30.0)))


static func _esteem_cfg(defs) -> Dictionary:
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if String(d.get("change", {}).get("driver", "")) == "from_regard":
			return d.change
	return {}


## Draws whom to ask by weight; the player only when they can be asked now (else the next).
static func _ask(world, defs, s: Dictionary, asker, c: Dictionary, cands: Array) -> void:
	var pool := cands.duplicate()
	while not pool.is_empty():
		var total := 0.0
		for r in pool:
			total += float(r[1])
		var roll: float = world.rng.randf() * total
		var got: Array = pool[pool.size() - 1]
		for r in pool:
			roll -= float(r[1])
			if roll < 0.0:
				got = r
				break
		var helper = got[0]
		if helper.id == world.pc:
			if player_free(world, s, float(c.u) >= 0.95 or int(c.get("deadly", 0)) == 1):
				_ask_player(world, defs, s, asker, c)
				return
			pool.erase(got)
			continue
		_npc_answer(world, defs, asker, helper, c, String(got[2]))
		return


## Whether an ask can reach the player now: free of another petition and pledge, awake to the
## world, the budget has it, and long enough since the last.
static func player_free(world, s: Dictionary, deadly := false) -> bool:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.in_break or pc.ai.has("petition") or pc.ai.has("pledge"):
		return false
	var cost: float = COST_DEADLY if deadly else COST
	return int(s.b) >= roundi(cost * 100.0) and world.time - int(s.at) >= REST_HOURS * Clock.HOUR


static func _ask_player(world, defs, s: Dictionary, asker, c: Dictionary) -> void:
	var deadly: bool = float(c.u) >= 0.95 or int(c.get("deadly", 0)) == 1
	s.b = maxi(0, int(s.b) - roundi((COST_DEADLY if deadly else COST) * 100.0))
	s.at = world.time
	s.n = int(s.get("n", 0)) + 1
	var p := {"kind": KIND, "need": String(c.k), "from": asker.id, "nm": asker.name, "who": int(c.who), "place": String(c.home),
			"what": String(c.get("what", "")), "deadly": 1 if deadly else 0,
			"hours": HOURS_FOOD if String(c.k) in ["short_food", "hungry", "thirsty"] else HOURS_HEAL}
	if String(c.k) == "short_food":
		p["want"] = roundi(_parcel_want(world, defs, String(c.home)))
	if Lazy.l("res://sim/systems/repute.gd").seek(world, defs, asker, c, p):
		return   # 0.59: from beyond sight, by your name: they walk over to ask in person (repute.gd)
	if Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, p):
		_walk_over(world, asker)


## An asker in sight walks over to say it (the `come` promise the AI already keeps).
static func _walk_over(world, asker) -> void:
	var pc = world.pc_entity()
	if asker.tier != 1 or asker.pos == null or pc.pos == null or asker.ai.has("commit") or asker.in_break:
		return
	if maxi(absi(asker.pos.x - pc.pos.x), absi(asker.pos.y - pc.pos.y)) > 30:
		return
	asker.ai["commit"] = {"kind": "come", "for": pc.id, "ask": 1, "since": world.time, "until": world.time + 2 * Clock.HOUR}
	Lazy.l("res://sim/systems/claims.gd").touched(asker)   # 0.55: Claims.contenders
	asker.ai["next_think"] = 0
	asker.ai["idle_until"] = 0


# --- an NPC asked -------------------------------------------------------------------------------------

## An NPC asked says yes by the honour chance (their regard for the asker) and helps at once.
static func _npc_answer(world, defs, asker, helper, c: Dictionary, how: String) -> void:
	var yes: bool = world.rng.randf() < Social.honour_chance(world, helper.id, asker.id)
	var data := {"k": String(c.k), "place": String(c.home), "for": int(c.who), "yes": 1 if yes else 0, "how": how}
	if yes and how == "treat" and not world.skipping and helper.tier != 3:   # 1.7 (healers_sent_out): they walk there, and treat them when they come
		if Lazy.l("res://sim/systems/tend.gd").sent_for(world, defs, helper, String(c.home)):
			data["coming"] = 1
			world.record("asked_help", [asker.id, helper.id], data, helper.id == world.pc or asker.id == world.pc)
			Social.shift(world, asker.id, helper.id, WARM_KEPT)
			return
		data["could"] = 0
		yes = false
		data["yes"] = 0
	elif yes and not help(world, defs, helper, c, how):
		data["yes"] = 0
		data["could"] = 0
		yes = false
	world.record("asked_help", [asker.id, helper.id], data, helper.id == world.pc or asker.id == world.pc)
	if yes:
		Social.shift(world, asker.id, helper.id, WARM_KEPT)
		if how == "treat" or how.begins_with("dose:"):
			_served_healing(world, helper, String(c.k), String(c.home))
	else:
		Social.shift(world, asker.id, helper.id, -COLD_NO)


## `helper` does `how` for case `c` off the map (an NPC answering, or the player sending help back
## with the one who asked). Whether it was done.
static func help(world, defs, helper, c: Dictionary, how: String) -> bool:
	var e = world.entities.get(int(c.get("who", -1)))
	if how == "treat":
		if e == null or not e.alive:
			return false
		var why := Injuries.treat(world, defs, helper, e, true)
		if why == "":
			Injuries.thank_healer(world, defs, helper, e)
		return why == ""
	if how.begins_with("dose:"):
		return e != null and e.alive and _give_dose(world, defs, helper, e, how.substr(5))
	if how == "food" or how == "water":
		var prop := "nutrition" if how == "food" else "hydration"
		if String(c.k) == "short_food":
			return not send_food(world, defs, helper, String(c.home), _parcel_want(world, defs, String(c.home))).is_empty()
		if e == null or not e.alive:
			return false
		return not _food_to(world, defs, helper, e.inventory, Lazy.l("res://sim/systems/raids.gd").per_day_food(defs) if prop == "nutrition" else 100.0, prop).is_empty()
	return false


static func _give_dose(world, defs, helper, e, item: String) -> bool:
	var Remedies = Lazy.l("res://sim/systems/remedies.gd")
	if Remedies.refusal(world, defs, e, item) != "":
		return false
	var src: Array = helper.inventory
	if Inventory.count(src, item) <= 0:
		src = []
		var home := Places.home_id(world, helper)
		if home != "" and not Places.is_group_home(home):
			for s in Places.stores(world, defs, Places.area(world, home)):
				if Inventory.count(s.storage, item) > 0:
					src = s.storage
					break
	if src.is_empty():
		return false
	var got := Inventory.take(src, item, 1, Inventory.BEST)
	world.ledger_change(item, -int(got.qty))
	Remedies.apply(world, defs, e, item, int(got.parts[0][0]) if not got.parts.is_empty() else 0, helper)
	return true


## Food to a household going short: days a head for those there, no more than a share of what the
## giver's home holds. Into a store at their home (else the first of them). {item: qty}.
static func send_food(world, defs, giver, to_home: String, want: float) -> Dictionary:
	var members: Array = Sight._members(world, to_home)
	if members.is_empty():
		return {}
	var home := Places.home_id(world, giver)
	var have: float = Places.food_at(world, defs, Places.area(world, home)) if home != "" and not Places.is_group_home(home) else 0.0
	want = minf(want, maxf(have * PARCEL_SHARE, Sight._food_in(defs, giver.inventory)))
	var sent := {}
	var area := Places.area(world, to_home)
	for src in _sources(world, defs, giver):
		for st in src.duplicate():
			if want <= 0.0:
				break
			var v: float = float(Places.item_property(defs, "nutrition").get(st.item, 0.0))
			if v <= 0.0 or _seed(defs, String(st.item)):
				continue
			var into = Places.store_for(world, defs, members[0], area, String(st.item))
			var to: Array = into.storage if into != null else members[0].inventory
			var n: int = mini(int(st.qty), int(ceil(want / v)))
			var got: Dictionary = Inventory.move(src, to, String(st.item), n)
			if int(got.qty) > 0:
				sent[String(st.item)] = int(sent.get(String(st.item), 0)) + int(got.qty)
				want -= v * int(got.qty)
	if not sent.is_empty():
		for m in members:
			Social.shift(world, m.id, giver.id, WARM_KEPT_HOUSE)
		world.record("sent_food", [giver.id], {"to": to_home, "items": sent}, giver.id == world.pc)
	return sent


## A day's food (or a drink) handed to someone: into `to`. {item: qty}.
static func _food_to(world, defs, giver, to: Array, want: float, prop: String) -> Dictionary:
	var sent := {}
	var per: Dictionary = Places.item_property(defs, prop)
	for src in _sources(world, defs, giver):
		for st in src.duplicate():
			if want <= 0.0:
				break
			var v: float = float(per.get(st.item, 0.0))
			if v <= 0.0 or _seed(defs, String(st.item)):
				continue
			var got: Dictionary = Inventory.move(src, to, String(st.item), mini(int(st.qty), int(ceil(want / v))))
			sent[String(st.item)] = int(sent.get(String(st.item), 0)) + int(got.qty)
			want -= v * int(got.qty)
	return sent


## Where `giver` gives from: their pack, then every store at home.
static func _sources(world, defs, giver) -> Array:
	var out := [giver.inventory]
	var home := Places.home_id(world, giver)
	if home != "" and not Places.is_group_home(home):
		for s in Places.stores(world, defs, Places.area(world, home)):
			out.append(s.storage)
	return out


static func _seed(defs, item: String) -> bool:
	return "seed" in defs.get_def("items", item).get("tags", []) or item.ends_with("_seed")


static func _parcel_want(world, defs, home: String) -> float:
	return PARCEL_DAYS * Lazy.l("res://sim/systems/raids.gd").per_day_food(defs) * maxi(1, Sight._members(world, home).size())


# --- the player's answer --------------------------------------------------------------------------------

## 0.72 (playtest: "I got someone asking me for help, but they were already past needing it, and my
## only option was to decline and lose rep. Seems a bit broken"): why an ask has gone stale, "" while
## it still stands. The one in need over it or dead, the stores there filled again or nobody left,
## the quarrel made up or one of the two dead, the child taken in, the one who asked dead. A stale
## ask lapses by itself with nothing owed either way: checked on the hour (Petitions.hour), as it
## would arrive (Petitions.arrive, so one carried over by someone walking is not brought), and as it
## is shown (`options`: the one answer is "All right"). NPCs asked answer at once (`_npc_answer`), so
## theirs can't go stale; `help` does nothing for someone no longer there.
static func stale(world, defs, p: Dictionary) -> String:
	var need := String(p.get("need", ""))
	var asker = world.entities.get(int(p.get("from", -1)))
	if int(p.get("from", -1)) >= 0 and (asker == null or not asker.alive):
		return "%s has died." % String(p.get("nm", "The one who asked"))
	match need:
		"sick", "hurt", "wounded", "hungry", "thirsty":
			var e = world.entities.get(int(p.get("who", -1)))
			if e == null or not e.alive:
				return "%s has died." % (e.name if e != null else "The one in need")
			if _case_now(world, defs, p).is_empty():
				return "%s is past needing it." % e.name
		"short_food":
			if Sight._members(world, String(p.get("place", ""))).is_empty():
				return "Nobody is left at %s." % _place(world, String(p.get("place", "")))
			if _case_now(world, defs, p).is_empty():
				return "The stores at %s have filled again." % _place(world, String(p.get("place", "")))
		"quarrel":
			for k in ["a", "b"]:
				var q = world.entities.get(int(p.get(k, -1)))
				if q == null or not q.alive:
					return "%s has died." % (q.name if q != null else "One of them")
			if Social.opinion(world, int(p.a), int(p.b)) > MADE_UP_AT and Social.opinion(world, int(p.b), int(p.a)) > MADE_UP_AT:
				return "They've made it up between themselves."
		"orphan":
			var child = null
			var Children = Lazy.l(CHILDREN)
			for ch in Children.growing(world):   # 0.84: a child at home (an entity), or a record raised away
				if _child_key(ch) in String(p.get("ck", "")).split(",") and Children.foster_of(ch).is_empty():   # 0.99: any of them still to raise
					child = ch
			if child == null or not Children.foster_of(child).is_empty():
				return "%s has been taken in." % String(p.get("child", "The child"))
	return ""


## The answers open to the player: [{id, label, sub, can}].
static func options(world, defs, p: Dictionary) -> Array:
	var pc = world.pc_entity()
	var out := []
	var passed := stale(world, defs, p)
	if passed != "":   # 0.72: never only a "no" that costs, for an ask already past
		return [{"id": "passed", "label": "All right", "can": true, "sub": passed + " Nothing owed either way."}]
	var e = world.entities.get(int(p.get("who", -1)))
	var nm: String = e.name if e != null else "them"
	match String(p.get("need", "")):
		"sick", "hurt", "wounded":
			var c := _case_now(world, defs, p)
			var a := Sight.able(world, defs, pc, c) if not c.is_empty() else {"can": 0.0, "how": ""}
			var can: bool = float(a.can) >= Sight.ABLE
			out.append({"id": "go", "label": "I'll come", "can": can and not c.is_empty(),
					"sub": ("Go to %s within a day and %s. A flag marks where." % [nm, _how_words(defs, String(a.how))]) if can and not c.is_empty()
					else ("%s is past needing it." % nm if c.is_empty() else "You'd need medicine, a remedy or a mending spell.")})
			var carried := _carried_dose(world, defs, pc, e)
			if carried != "":
				out.append({"id": "send:" + carried, "label": "Send %s back with them" % _label(defs, carried).to_lower(), "can": true,
						"sub": "It goes with %s now, and does what it can." % String(p.get("nm", "them"))})
			out.append({"id": "no", "label": "Not this time", "can": true, "sub": "%s will think a little less of you." % String(p.get("nm", "They"))})
		"hungry", "thirsty":
			var prop := "nutrition" if String(p.need) == "hungry" else "hydration"
			var have: float = 0.0
			for src in _sources(world, defs, pc):
				have += Sight._food_in(defs, src, prop)
			out.append({"id": "give", "label": "Give %s" % ("food" if prop == "nutrition" else "something to drink"), "can": have > 0.0 and e != null and e.alive,
					"sub": ("A day's %s for %s, from your pack and stores." % ["food" if prop == "nutrition" else "drink", nm]) if have > 0.0 else "You have nothing to give."})
			out.append({"id": "no", "label": "Not this time", "can": true, "sub": "%s will think a little less of you." % String(p.get("nm", "They"))})
		"short_food":
			var want := float(p.get("want", 0))
			var home := Places.home_id(world, pc)
			var have: float = Sight._food_in(defs, pc.inventory) + (Places.food_at(world, defs, Places.area(world, home)) if home != "" and not Places.is_group_home(home) else 0.0)
			var per: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
			out.append({"id": "give", "label": "Send food", "can": have >= want * 0.5,
					"sub": ("About %d days' food for one, to %s's stores." % [roundi(minf(want, have) / per), _place(world, String(p.place))]) if have >= want * 0.5 else "Your stores don't hold enough to spare."})
			out.append({"id": "little", "label": "Send a little", "can": have >= want * 0.25, "sub": "About %d days' food for one." % roundi(want * 0.5 / per)})
			out.append({"id": "no", "label": "We can't spare it", "can": true, "sub": "%s will think less of you." % Places.label(world, String(p.place))})
		"quarrel":
			var a = world.entities.get(int(p.get("a", -1)))
			var b = world.entities.get(int(p.get("b", -1)))
			var ok: bool = a != null and b != null and a.alive and b.alive
			out.append({"id": "go", "label": "I'll talk to them", "can": ok,
					"sub": ("Talk with %s and with %s within two days: they'll think better of each other, and of you." % [a.name, b.name]) if ok else "It has settled itself."})
			out.append({"id": "no", "label": "Leave them to it", "can": true, "sub": "%s will think a little less of you." % String(p.get("nm", "They"))})
		"orphan":
			var home := Places.home_id(world, pc)
			out.append({"id": "take", "label": "Take them in", "can": home != "" and world.place_ids.has(home),
					"sub": ("%s grow up in your household." if int(p.get("n", 1)) > 1 else "%s grows up in your household, and comes home grown.") % String(p.get("child", "The child"))})
			out.append({"id": "no", "label": "We can't", "can": true, "sub": "%s will ask elsewhere." % String(p.get("nm", "They"))})
	return out


## What came of the player's answer (or "lapse").
static func answered(world, defs, p: Dictionary, choice: String) -> void:
	var pc = world.pc_entity()
	var asker = world.entities.get(int(p.get("from", -1)))
	var aid: int = asker.id if asker != null else -1
	var data := {"need": String(p.get("need", "")), "place": String(p.get("place", "")), "for": int(p.get("who", -1)), "choice": choice}
	if choice in ["no", "lapse", "passed"] and stale(world, defs, p) != "":
		choice = "passed"   # 0.72: an ask already past costs nothing, however it is let go
		data["choice"] = choice
	match choice:
		"go":
			if aid >= 0:
				Social.shift(world, aid, pc.id, WARM_YES)
			var hrs: int = SETTLE_HOURS if String(p.need) == "quarrel" else PLEDGE_HOURS
			var pl := {"kind": String(p.need), "for": aid, "who": int(p.get("who", -1)), "place": String(p.get("place", "")), "t": world.time, "until": world.time + hrs * Clock.HOUR}
			if String(p.need) == "quarrel":
				pl["a"] = int(p.a)
				pl["b"] = int(p.b)
			pc.ai["pledge"] = pl
		"give", "little":
			var got := {}
			if String(p.need) == "short_food":
				var want := float(p.get("want", 0)) * (0.5 if choice == "little" else 1.0)
				got = send_food(world, defs, pc, String(p.place), want)
			else:
				var e = world.entities.get(int(p.get("who", -1)))
				if e != null and e.alive:
					var prop := "nutrition" if String(p.need) == "hungry" else "hydration"
					got = _food_to(world, defs, pc, e.inventory, Lazy.l("res://sim/systems/raids.gd").per_day_food(defs) if prop == "nutrition" else 100.0, prop)
			data["items"] = got
			if aid >= 0 and not got.is_empty():
				Social.shift(world, aid, pc.id, WARM_KEPT * (0.5 if choice == "little" else 1.0))
		"take":
			var home := Places.home_id(world, pc)
			var Children = Lazy.l(CHILDREN)
			var keys := String(p.get("ck", "")).split(",")
			for child in Children.growing(world):
				if _child_key(child) in keys:
					var foster := [pc.id]
					for m in Sight._members(world, home):
						if m.id != pc.id:
							foster.append(m.id)
					Children.take_in(world, defs, child, home, foster)   # 0.84: the child comes to live with you
			if aid >= 0:
				Social.shift(world, aid, pc.id, WARM_KEPT)
		"no", "lapse":
			if String(p.get("need", "")) == "orphan":   # 0.99: asked elsewhere now (Children._orphaned passes the player's household over)
				var no_keys := String(p.get("ck", "")).split(",")
				for child in Lazy.l(CHILDREN).growing(world):
					if _child_key(child) in no_keys:
						Lazy.l(CHILDREN).mark_no_pc(child)
			if aid >= 0:
				Social.shift(world, aid, pc.id, -(COLD_LAPSE if choice == "lapse" else COLD_NO))
			if choice == "lapse":
				for m in Sight._members(world, String(p.get("place", ""))):
					if m.id != aid:
						Social.shift(world, m.id, pc.id, -COLD_HOUSE)
			if String(p.get("need", "")) in ASKABLE:
				_remember_let_down(world, pc, p)
				_after_no(world, defs, p)
		_:
			if choice.begins_with("send:"):
				var e = world.entities.get(int(p.get("who", -1)))
				var ok: bool = e != null and e.alive and Inventory.count(pc.inventory, choice.substr(5)) > 0 and Lazy.l("res://sim/systems/remedies.gd").refusal(world, defs, e, choice.substr(5)) == ""
				if ok:
					var got := Inventory.take(pc.inventory, choice.substr(5), 1, Inventory.BEST)
					world.ledger_change(choice.substr(5), -int(got.qty))
					Lazy.l("res://sim/systems/remedies.gd").apply(world, defs, e, choice.substr(5), int(got.parts[0][0]) if not got.parts.is_empty() else 0, pc)
					if aid >= 0:
						Social.shift(world, aid, pc.id, WARM_KEPT)
	world.record("help_answered", [pc.id, aid], data, true)


## After the player said no (or nothing), the household asks whoever else could help.
static func _after_no(world, defs, p: Dictionary) -> void:
	var asker = world.entities.get(int(p.get("from", -1)))
	var c := _case_now(world, defs, p)
	if asker == null or not asker.alive or c.is_empty():
		return
	var cands: Array = candidates(world, defs, asker, c).filter(func(r): return r[0].id != world.pc)
	if cands.is_empty():
		return
	var total := 0.0
	for r in cands:
		total += float(r[1])
	var roll: float = world.rng.randf() * total
	for r in cands:
		roll -= float(r[1])
		if roll < 0.0:
			_npc_answer(world, defs, asker, r[0], c, String(r[2]))
			return
	_npc_answer(world, defs, asker, cands[-1][0], c, String(cands[-1][2]))


## The case a petition is about, as it stands now ({} if it has passed).
static func _case_now(world, defs, p: Dictionary) -> Dictionary:
	var need := String(p.get("need", ""))
	if need == "short_food":
		for c in Sight.place_cases(world, defs, String(p.place), Sight._members(world, String(p.place))):
			if String(c.k) == "short_food":
				return c
		return {}
	var e = world.entities.get(int(p.get("who", -1)))
	if e == null or not e.alive:
		return {}
	var best := {}
	for c in Sight.person_cases(world, defs, e):
		if String(c.k) == need or (need in ["hurt", "wounded"] and String(c.k) in ["hurt", "wounded"]):
			if best.is_empty() or float(c.u) > float(best.u):
				best = c
	return best


# --- pledges and the let-down --------------------------------------------------------------------------

static func _pledge_hour(world, defs, pc) -> void:
	var pl: Dictionary = pc.ai.get("pledge", {})
	if pl.is_empty():
		return
	if pl.has("svc"):   # 0.59: a service offered (systems/services.gd) is kept by its own work
		Lazy.l("res://sim/systems/gods.gd").warn_word(world, defs, pc, pl, "pledge")   # 0.95: the Anvil's warning, four hours before
		Lazy.l("res://sim/systems/services.gd").pledge_hour(world, defs, pc, pl)
		return
	var kept := _pledge_kept(world, defs, pl)
	var aid := int(pl.get("for", -1))
	if kept:
		pc.ai.erase("pledge")
		if world.entities.has(aid):
			Social.shift(world, aid, pc.id, WARM_KEPT)
		for m in Sight._members(world, String(pl.get("place", ""))):
			if m.id != aid:
				Social.shift(world, m.id, pc.id, WARM_KEPT_HOUSE)
		if String(pl.kind) == "quarrel":
			for pair in [[int(pl.a), int(pl.b)], [int(pl.b), int(pl.a)]]:
				Social.shift(world, pair[0], pair[1], SETTLED)
				Social.shift(world, pair[0], pc.id, WARM_KEPT_HOUSE)
		world.record("pledge_kept", [pc.id, aid], {"kind": String(pl.kind), "for": int(pl.get("who", -1))}, true)
		_served_healing(world, pc, String(pl.kind), String(pl.get("place", "")))
		return
	var passed: bool = String(pl.kind) != "quarrel" and _case_now(world, defs, {"need": String(pl.kind), "who": int(pl.get("who", -1)), "place": String(pl.get("place", ""))}).is_empty() and _alive(world, int(pl.get("who", -1)))
	if passed:
		pc.ai.erase("pledge")   # they came through before you got there: nothing owed either way
		world.record("pledge_released", [pc.id, aid], {"kind": String(pl.kind), "for": int(pl.get("who", -1))})
		return
	Lazy.l("res://sim/systems/gods.gd").warn_word(world, defs, pc, pl, "pledge")   # 0.95: the Anvil's warning, four hours before
	if world.time >= int(pl.until) or (String(pl.kind) != "quarrel" and not _alive(world, int(pl.get("who", -1)))):
		pc.ai.erase("pledge")
		if world.entities.has(aid):
			Social.shift(world, aid, pc.id, -COLD_BROKEN)
		for m in Sight._members(world, String(pl.get("place", ""))):
			if m.id != aid:
				Social.shift(world, m.id, pc.id, -COLD_HOUSE)
		world.record("pledge_broken", [pc.id, aid], {"kind": String(pl.kind), "for": int(pl.get("who", -1))}, true)
		_remember_let_down(world, pc, {"who": int(pl.get("who", -1)), "place": String(pl.get("place", "")), "need": String(pl.kind), "from": aid})
		_test_bonds(world, defs, pc, aid)


static func _alive(world, id: int) -> bool:
	var e = world.entities.get(id)
	return e != null and e.alive


## Whether the player has done what they pledged since they pledged it.
static func _pledge_kept(world, defs, pl: Dictionary) -> bool:
	var since := int(pl.get("t", 0))
	var who := int(pl.get("who", -1))
	var pc := int(world.pc)
	var talked := {}
	var i: int = world.events.size() - 1
	while i >= 0 and int(world.events[i].t) >= since:
		var ev: Dictionary = world.events[i]
		i -= 1
		var k := String(ev.kind)
		if String(pl.kind) == "quarrel":
			if k == "chatted" and ev.who.has(pc):
				for id in ev.who:
					talked[int(id)] = true
			continue
		if k in ["treated", "dosed"] and not ev.who.is_empty() and int(ev.who[0]) == who and int(ev.data.get("by", -1)) == pc:
			return true
		if k == "knitted" and ev.who.has(who) and ev.who.has(pc):
			return true
		if k == "cast" and ev.who.has(pc) and int(ev.data.get("target", -1)) == who \
				and String(defs.get_def("spells", String(ev.data.get("spell", ""))).get("effect", {}).get("type", "")) in ["mend", "knit", "calm", "warmth"]:
			return true
		if k == "favour" and ev.who.size() > 1 and int(ev.who[0]) == pc and int(ev.who[1]) == who:
			return true
	if String(pl.kind) == "quarrel":
		return talked.has(int(pl.a)) and talked.has(int(pl.b))
	return false


static func _remember_let_down(world, pc, p: Dictionary) -> void:
	var who := int(p.get("who", -1))
	var place := String(p.get("place", ""))
	if who < 0 and place == "":
		return
	var l: Array = pc.ai.get("let_down", [])
	l.append({"who": who, "place": place, "t": world.time, "k": String(p.get("need", "")), "n": Sight._members(world, place).size()})
	while l.size() > LET_DOWN_MOST:
		l.pop_front()
	pc.ai["let_down"] = l


## Someone who asked and was let down dying within LET_DOWN_DAYS, or a household let down
## losing one of its own (dead, or gone for a better place): the household remembers.
static func _let_down_hour(world, defs, pc) -> void:
	var l: Array = pc.ai.get("let_down", [])
	if l.is_empty():
		return
	var keep := []
	for it in l:
		var who := int(it.get("who", -1))
		var members: Array = Sight._members(world, String(it.place))
		var e = world.entities.get(who)
		var died: bool = who >= 0 and (e == null or not e.alive)
		var lost: bool = who < 0 and members.size() < int(it.get("n", 0))
		if died or lost:
			for m in members:
				Social.shift(world, m.id, pc.id, -LET_DOWN_DIED * (1.0 if died else 0.5))
				_test_bonds(world, defs, pc, m.id)
			world.record("let_down_died" if died else "let_down_lost", [pc.id, who], {"place": String(it.place), "k": String(it.k)}, true)
		elif world.time - int(it.t) < LET_DOWN_DAYS * Clock.DAY:
			keep.append(it)
	if keep.is_empty():
		pc.ai.erase("let_down")
	else:
		pc.ai["let_down"] = keep


static func _test_bonds(world, defs, pc, other: int) -> void:
	if other < 0:
		return
	for b in Social.bonds_between(world, pc.id, other):
		Social.check_breaks(world, defs, b)


# --- standing obligations ------------------------------------------------------------------------------

## A quarrel (two who think little of each other) is brought to someone both think well of: the
## most respected likeliest. A villager settles it by the honour chance; the player is asked.
static func _quarrels(world, defs, s: Dictionary) -> void:
	# the first pair by id (the lower id first) who think QUARREL_AT or less of each other: read
	# from the opinions that low (few), not every pair of the living
	var best := Vector2i(-1, -1)
	for k in world.opinions:
		if float(world.opinions[k]) > QUARREL_AT or k.x >= k.y or k.x == world.pc or k.y == world.pc:
			continue
		if Social.opinion(world, k.y, k.x) > QUARREL_AT or s.asked.has("q|%d|%d" % [k.x, k.y]):
			continue
		if best.x >= 0 and (k.x > best.x or (k.x == best.x and k.y > best.y)):
			continue
		var ea = world.entities.get(k.x)
		var eb = world.entities.get(k.y)
		if ea == null or eb == null or ea.kind != "person" or eb.kind != "person" or not ea.alive or not eb.alive or ea.hostile or eb.hostile or ea.ai.has("undead") or eb.ai.has("undead"):
			continue
		best = k
	if best.x < 0:
		return
	var a = world.entities[best.x]
	var b = world.entities[best.y]
	var idx: Dictionary = _standing_index(world, defs)
	var cands := []
	for o in world.living_people():
		if o.kind != "person" or not o.alive or o == a or o == b or o.hostile or o.in_break or o.ai.has("undead") or o.ai.has("trader"):
			continue
		var ra: float = Social.opinion(world, a.id, o.id)
		var rb: float = Social.opinion(world, b.id, o.id)
		if ra < MEDIATOR_REGARD or rb < MEDIATOR_REGARD:
			continue
		var row: Array = idx.get(o.id, [0.0, 0])
		var avg: float = float(row[0]) / float(row[1]) if int(row[1]) > 0 else 0.0
		cands.append([o, (ra + rb) * clampf(1.0 + avg / STANDING_PER, 0.5, 3.0)])
	if cands.is_empty():
		return
	if world.rng.randf() >= QUARREL_CHANCE:
		return
	s.asked["q|%d|%d" % [a.id, b.id]] = world.time
	var pick: Array = _draw(world, cands)
	var m = pick[0]
	if m.id == world.pc:
		if player_free(world, s):
			s.b = maxi(0, int(s.b) - roundi(COST * 100.0))
			s.at = world.time
			Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, {"kind": KIND, "need": "quarrel", "from": a.id, "nm": a.name, "a": a.id, "b": b.id,
					"who": b.id, "place": Places.home_id(world, a), "hours": HOURS_STANDING})
		return
	var yes: bool = world.rng.randf() < Social.honour_chance(world, m.id, a.id)
	if yes:
		Social.shift(world, a.id, b.id, SETTLED)
		Social.shift(world, b.id, a.id, SETTLED)
		Social.shift(world, a.id, m.id, WARM_KEPT_HOUSE)
		Social.shift(world, b.id, m.id, WARM_KEPT_HOUSE)
	world.record("mediated", [m.id, a.id, b.id], {"yes": 1 if yes else 0})


static func _draw(world, cands: Array) -> Array:
	var total := 0.0
	for r in cands:
		total += float(r[1])
	var roll: float = world.rng.randf() * total
	for r in cands:
		roll -= float(r[1])
		if roll < 0.0:
			return r
	return cands[-1]


static func _child_key(child) -> String:
	var Children = Lazy.l(CHILDREN)
	return "%s|%d" % [Children.name_of(child), Children.born_of(child)]


## A child still growing up whose parents are all dead and whose home has nobody left: the most
## respected household (by its people's standing) is asked to raise them.
static func _orphans(world, defs, s: Dictionary) -> void:
	var child = null
	var Children = Lazy.l(CHILDREN)
	for ch in Children.growing(world):   # 0.84: the children at home (entities) and any record raised away
		if not Children.foster_of(ch).is_empty() or s.asked.has("o|" + _child_key(ch)):
			continue
		var parents_gone := true
		for pid in Children.parents_of(ch):
			if _alive(world, int(pid)):
				parents_gone = false
		if parents_gone and Sight._members(world, Children.home_of(world, ch)).is_empty():
			child = ch
			break
	if child == null:
		return
	var idx: Dictionary = _standing_index(world, defs)
	var cands := []
	for p in world.map.places:
		var pid := String(p.id)
		if not world.place_ids.has(pid) or pid == Children.home_of(world, child):
			continue
		var members: Array = Sight._members(world, pid)
		if members.is_empty():
			continue
		var sum := 0.0
		for m in members:
			var row: Array = idx.get(m.id, [0.0, 0])
			sum += float(row[0]) / float(row[1]) if int(row[1]) > 0 else 0.0
		cands.append([members[0], clampf(1.0 + sum / members.size() / STANDING_PER, 0.2, 3.0), pid, members])
	if cands.is_empty():
		return
	if world.rng.randf() >= ORPHAN_CHANCE:
		return
	var kids := _alone_with(world, child)   # 0.99 (playtest: Muirgel went to Sedgeham and Jowan to the player's): siblings together
	var pc = world.pc_entity()
	if Children.said_no_pc(child):
		cands = cands.filter(func(r): return String(r[2]) != Places.home_id(world, pc))
		if cands.is_empty():
			return
	var pick: Array = _draw(world, cands)
	if String(pick[2]) == Places.home_id(world, pc):
		ask_player_orphans(world, defs, kids)   # (not free to be asked now: a later morning asks again)
		return
	for ch in kids:
		s.asked["o|" + _child_key(ch)] = world.time
	var head = pick[0]
	var warmth := 0.5   # the household's warmth for the late parents (the honour chance), else even
	for pid in Children.parents_of(child):
		warmth = maxf(warmth, Social.honour_chance(world, head.id, int(pid)))
	var yes: bool = world.rng.randf() < warmth
	if yes:
		var foster := []
		for m in pick[3]:
			foster.append(m.id)
		for ch in kids:
			Children.take_in(world, defs, ch, String(pick[2]), foster)   # 0.84: a child at home moves in with them
	world.record("fostered", [head.id], {"child": _names(kids), "place": String(pick[2]), "yes": 1 if yes else 0})


## 0.99: `child` and the other children alone at the same home with no parent living (brothers and
## sisters, or any left together): raised together.
static func _alone_with(world, child) -> Array:
	var Children = Lazy.l(CHILDREN)
	var home: String = Children.home_of(world, child)
	var out := [child]
	for ch in Children.growing(world):
		if ch == child or Children.home_of(world, ch) != home or not Children.foster_of(ch).is_empty():
			continue
		var gone := true
		for pid in Children.parents_of(ch):
			if _alive(world, int(pid)):
				gone = false
		if gone:
			out.append(ch)
	return out


static func _names(kids: Array) -> String:
	var Children = Lazy.l(CHILDREN)
	return Lazy.l("res://sim/core/words.gd").and_list(PackedStringArray(kids.map(func(c): return Children.name_of(c))))


## 0.99: the player's household asked to raise `kids` (they go nowhere else meanwhile: Children._orphaned
## waits on the answer). True when asked now; false when the player isn't free to be asked (or is
## asked about them already): asked another morning.
static func ask_player_orphans(world, defs, kids: Array) -> bool:
	var pc = world.pc_entity()
	if pc == null or kids.is_empty():
		return false
	var p = pc.ai.get("petition")
	if p is Dictionary and String(p.get("need", "")) == "orphan":
		return false
	var s: Dictionary = state(world)
	if s.is_empty() or not player_free(world, s):
		return false
	s.b = maxi(0, int(s.b) - roundi(COST * 100.0))
	s.at = world.time
	for ch in kids:
		s.asked["o|" + _child_key(ch)] = world.time
	var elder = _elder(world, defs)
	Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, {"kind": KIND, "need": "orphan", "from": elder.id if elder != null else -1,
			"nm": elder.name if elder != null else "A neighbour", "child": _names(kids), "n": kids.size(),
			"ck": ",".join(PackedStringArray(kids.map(func(c): return _child_key(c)))),
			"place": Places.home_id(world, pc), "hours": HOURS_STANDING})
	return true


## Whoever brings an orphan's need: the most respected of those not of the player's home.
static func _elder(world, defs):
	var idx: Dictionary = _standing_index(world, defs)
	var pc = world.pc_entity()
	var home := Places.home_id(world, pc)
	var best = null
	var best_v := -INF
	for o in world.living_people():
		if o.kind != "person" or not o.alive or o.id == pc.id or Places.home_id(world, o) == home or o.hostile:
			continue
		var row: Array = idx.get(o.id, [0.0, 0])
		var v: float = float(row[0]) / float(row[1]) if int(row[1]) > 0 else 0.0
		if v > best_v:
			best_v = v
			best = o
	return best


## A grown child who was fostered comes home thinking well of those who raised them (Chronicle).
static func fostered(world, child: Dictionary, e) -> void:
	for fid in child.get("foster", []):
		if _alive(world, int(fid)):
			Social.shift(world, int(fid), e.id, FOSTER_WARMTH)
			Social.shift(world, e.id, int(fid), FOSTER_WARMTH)


# --- words -----------------------------------------------------------------------------------------------

static func words(world, defs, p: Dictionary) -> String:
	var nm := String(p.get("nm", "Someone"))
	var e = world.entities.get(int(p.get("who", -1)))
	var who: String = e.name if e != null else "someone"
	var place := _place(world, String(p.get("place", "")))
	var from_far := ""
	var asker = world.entities.get(int(p.get("from", -1)))
	if asker != null and world.pc_entity().pos != null and Sight._dist(Sight.where(world, asker), world.pc_entity().pos) > 40:
		from_far = " Word came from %s." % place
	match String(p.get("need", "")):
		"sick":
			var d: Dictionary = defs.get_def("diseases", String(p.get("what", "")))
			var what := String(d.get("label", "sickness")).to_lower()
			if e != null and asker != null and e.id == asker.id:
				return "%s is sick with %s and asks if you'd come.%s" % [nm, what, from_far]
			return "%s asks your help: %s is sick with %s%s.%s" % [nm, who, what, " and may not live" if int(p.get("deadly", 0)) == 1 else "", from_far]
		"hurt", "wounded":
			return "%s asks your help: %s hurt and nobody at %s can see to it.%s" % [nm, (who + " is") if who != nm else "they are", place, from_far]   # 0.91: never "they is"
		"hungry", "thirsty":
			return "%s asks if you could spare %s for %s.%s" % [nm, "something to eat" if String(p.need) == "hungry" else "something to drink", who if who != nm else "them", from_far]
		"short_food":
			return "%s of %s asks for food: the stores there are nearly empty.%s" % [nm, place, from_far]
		"quarrel":
			var b = world.entities.get(int(p.get("b", -1)))
			return "%s and %s have fallen out badly. %s asks if you'd talk to them both: they'd listen to you." % [nm, b.name if b != null else "someone", nm]
		"orphan":
			if int(p.get("n", 1)) > 1:
				return "%s have lost their parents, and nobody is left at their home. %s asks if your household would raise them." % [String(p.get("child", "The children")), nm]
			return "%s's parents are dead and nobody is left at their home. %s asks if your household would raise them." % [String(p.get("child", "A child")), nm]
	return "%s asks for your help." % nm


## 0.59: a healing given to another village when asked is a service (systems/services.gd's
## `served`, the event reputation reads), the player's pledge kept or a villager sent for.
static func _served_healing(world, by, need: String, place: String) -> void:
	if by == null or not need in ["sick", "hurt", "wounded"] or place == "" or not world.place_ids.has(place) or place == Places.home_id(world, by):
		return
	Lazy.l("res://sim/systems/services.gd").served(world, by, place, "healer")


static func pledge_words(world, defs, pl: Dictionary) -> String:
	if pl.has("svc"):   # 0.59: a service offered
		return Lazy.l("res://sim/systems/services.gd").pledge_words(world, defs, pl)
	var e = world.entities.get(int(pl.get("who", -1)))
	var left: int = maxi(0, (int(pl.get("until", 0)) - world.time) / Clock.HOUR)
	match String(pl.get("kind", "")):
		"quarrel":
			var a = world.entities.get(int(pl.get("a", -1)))
			var b = world.entities.get(int(pl.get("b", -1)))
			return "You said you'd talk with %s and %s (%d hours left)." % [a.name if a != null else "them", b.name if b != null else "them", left]
	return "You said you'd see to %s at %s (%d hours left)." % [e.name if e != null else "them", _place(world, String(pl.get("place", ""))), left]


static func _how_words(defs, how: String) -> String:
	if how.begins_with("dose:"):
		return "give them %s" % _label(defs, how.substr(5)).to_lower()
	match how:
		"treat":
			return "treat them"
		"mend":
			return "mend them"
		"knit":
			return "knit what has set"
	return "see to them"


static func _label(defs, item: String) -> String:
	return String(defs.get_def("items", item).get("label", item))


static func _place(world, id: String) -> String:
	if id == "" or not world.place_ids.has(id):
		return "home"
	return Places.mid(world, id)   # (mid-sentence: "to the hermitage's stores")


static func _carried_dose(world, defs, pc, e) -> String:
	if e == null or not e.alive:
		return ""
	var Remedies = Lazy.l("res://sim/systems/remedies.gd")
	for item in Remedies.ranked(defs):
		if Inventory.count(pc.inventory, item) > 0 and Remedies.refusal(world, defs, e, item) == "":
			return item
	return ""
