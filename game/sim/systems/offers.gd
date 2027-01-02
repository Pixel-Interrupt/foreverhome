extends RefCounted
## Offers (0.12, playtest: "it would be good if other characters interacted with me"). Someone
## who thinks well of the player comes over with an offer: a lesson in a skill they know
## better, a few hours' help with the plan the player is standing by, or a hand with a
## plan of their own ("Tamsin wants your help with the hut"). The player accepts or
## declines from a sheet; declining costs a little regard, accepting earns some. An
## accepted lesson or help is the same promise as if the player had asked (no roll: the
## offer was theirs); an accepted "hand with mine" is the player's promise, kept by
## working on that plan within a day, broken otherwise.
##
## One offer at a time (pc.ai.offer); an offerer waits COOLDOWN before another; an offer
## lapses after EXPIRES unanswered. All of it in ai (free-form, saved).
##
## 0.62 (playtest: "If I decline someone teaching me something three times in a row they should
## stop offering incessantly"): the same offer (a lesson in one skill; a hand with a plan; a hand
## with theirs) declined DECLINED_ROW times in a row by the player, counting back through the
## event log, puts that offer to rest with that person for REST (`ai.offer_rest` key -> until,
## whole game seconds). Accepting it, or the player asking them for that lesson, wakes it again.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")
const Claims := preload("res://sim/systems/claims.gd")   # 0.43: who is on what

const COOLDOWN := Clock.DAY
const EXPIRES := Clock.HOUR
const NEAR := 10
const OPINION_AT_LEAST := 20.0
## 0.69.1 (playtest: "villagers offering lessons need much higher regard: the constant 'wanna learn
## foraging/calligraphy?' breaks immersion for a broody dark magician. The bar for accepting the
## player's ask stays as it is"): a lesson is offered unasked only by someone who thinks the world
## of the player (the close, 60: a friend begins at 30). Asking stays a friend's (Requests).
const TEACH_OFFER_AT_LEAST := 60.0
const DECLINE_COST := 3.0
const ACCEPT_WARMTH := 2.0
const PROMISE_HOURS := 24.0
const DECLINED_ROW := 3          # 0.62: declines in a row of the same offer before it is put to rest
const REST := 30 * Clock.DAY     # ...for this long (or until accepted, or asked for)
## 1.0.1 (playtest: offers came mid-lesson, and one straight after another): once an offer is
## answered or lapses, nobody brings another for QUIET; nor while the player is in a lesson,
## taught or teaching (`player_busy`).
const QUIET := 3 * Clock.HOUR


## 1.5 (teach_less; the designer: "villagers are a bit too enthusiastic about teaching the player stuff.
## Dial that down a bit across the board (make it less likely to occur) and then make it dependent on
## personality"): how much `e` wants to come over with an offer, against the day's other wants (AI's
## `offer` goal). A hand, or a hand wanted, as ever: SCORE. A lesson nobody asked for is wanted less: once
## they have come over (`offered_at`) the wish is next to nothing, and climbs back to what it was over
## TEACH_DAYS, sooner or later by their nature (TEACH_BY) and by how short they are of company and regard,
## which is what a lesson given brings them. The strongest want of the day wins, so a wish held a little
## under the chores for good would never be acted on at all: hence days, not a lower ceiling. It was once a
## day for anyone; now about every two or three for a caring one, four for most, and a week for a timid or
## a lazy one. Asking for a lesson (Requests), and villagers teaching each other (Fellowship), are untouched.
const SCORE := 0.34
const TEACH_DAYS := 4.0
const TEACH_BY := {"caring": 1.6, "curious": 1.15, "ambitious": 0.9, "timid": 0.6, "lazy": 0.6, "solitary": 0.6}

## Days until `e`'s wish to teach unasked is whole again.
static func teach_wait(defs, e) -> float:
	var keen := 1.0
	for t in Lazy.l("res://sim/systems/traits.gd").of(defs, e):
		keen *= float(TEACH_BY.get(String(t), 1.0))
	var short: float = 1.0 - clampf(minf(float(e.needs.get("belonging", 100.0)), float(e.needs.get("esteem", 100.0))) / 100.0, 0.0, 1.0)
	return TEACH_DAYS / (keen * (0.75 + 0.6 * short))


static func score(world, defs, e, offer: Dictionary) -> float:
	if String(offer.get("what", "")) != "teach" or not e.ai.has("offered_at"):
		return SCORE
	return SCORE * clampf(float(world.time - int(e.ai.offered_at)) / (teach_wait(defs, e) * Clock.DAY), 0.0, 1.0)


## Everything `e` could offer the player right now (0.43: listed, for the checks).
static func candidates(world, defs, e) -> Array:
	var pc = world.pc_entity()
	if not pc.alive or pc.in_break or pc.tier != 1 or e.pos == null or pc.pos == null or e.id == world.pc:
		return []
	if not world.dreaming.is_empty():
		return []   # 0.84 (dream): in the tutorial dream the dreamer does the asking; nobody comes over with offers
	if pc.ai.has("offer") or world.time < int(e.ai.get("offered_at", -COOLDOWN)) + COOLDOWN:
		return []
	if maxi(absi(e.pos.x - pc.pos.x), absi(e.pos.y - pc.pos.y)) > NEAR:
		return []
	var ease: float = Lazy.l("res://sim/systems/aims.gd").offer_ease(world)   # 0.76: the universe conspires: help offered more readily
	if Social.opinion(world, e.id, pc.id) < OPINION_AT_LEAST - ease or e.ai.has("commit"):
		return []
	if player_busy(world, pc) or bringer(world, e) != null:
		return []
	var options := []
	var join: Dictionary = Lazy.l("res://sim/systems/trip.gd").volunteer_offer(world, defs, e)   # 0.67: keen to come with the player's band
	if not join.is_empty():
		options.append(join)
	if Requests._has_request(world, defs, e, pc, "teach_skill") and Social.opinion(world, e.id, pc.id) >= TEACH_OFFER_AT_LEAST - ease:
		for sk in defs.listed("skills"):
			if Requests._can_teach(defs, e, pc, sk) and not resting(world, e, "teach:" + sk):
				options.append({"what": "teach", "skill": sk})
	# 0.99 (asked_to_teach): a friend asks the player to teach them a skill they want (Fellowship.asks_pc)
	var learn: Dictionary = Lazy.l("res://sim/systems/fellowship.gd").asks_pc(world, defs, e, pc)
	if not learn.is_empty() and not resting(world, e, key_of(learn)) and _tutor_why(world, defs, pc, e, String(learn.key)) == "":
		options.append(learn)
	# 0.43 (playtest: "they ALL offer to help... offering to help to do something they're already
	# doing just means I need to click 'accept' four times"): help is offered only with a job
	# the player is on and the offerer isn't, that more hands would shorten (longer than one
	# person's short job, short of the hands it takes: systems/claims.gd), and one household
	# makes one such offer at a time.
	var offering := household_offering(world, e)
	if not offering and Requests._has_request(world, defs, e, pc, "help_with_task") and not resting(world, e, "help"):
		var pl = Building.plan_near(world, defs, pc)
		if pl != null and Building.missing(defs, pl).is_empty() and worth_a_hand(world, defs, e, pl) and help_free(world, e, pl):
			options.append({"what": "help", "plan": int(pl.id)})
	var home := Places.home_area(world, e)
	if not offering and not pc.ai.has("promise") and not resting(world, e, "help_me"):
		# 0.45 (playtest: "'Bree wants your help with the field' bro which field there are like
		# fifteen now... Also help with what? Tending? Sowing? Building? Bree is sowing but I
		# can't help because she has the only seeds left"): what they are at now first (a plan
		# they're building or supplying, or a round of field work wanting another pair of hands
		# on a field beside theirs), then a plan of theirs; each only when the player could
		# actually help (the materials, the seed: AI.can_supply), and named in the offer.
		var mine := _their_job(world, defs, e, pc, home)
		if not mine.is_empty():
			options.append(mine)
		else:
			for pl in world.plans:
				if Building.of_home(world, pl, home) and Building.hours_left(defs, pl) > 0.0 and not _promised(pc, int(pl.id)) \
						and Claims.job_of(world, defs, pc) != "plan:%d" % int(pl.id) and could_help(world, defs, pc, pl):   # (0.43: not one the player is at already)
					options.append({"what": "help_me", "plan": int(pl.id)})
					break
	return options


## 0.45: whether the player could help with a plan now: it wants only work, or the player
## could bring a material it is short of (carried, in a store at home, or from the land).
static func could_help(world, defs, pc, pl: Dictionary) -> bool:
	var miss: Dictionary = Building.missing(defs, pl)
	if miss.is_empty():
		return true
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var home := Places.home_area(world, pc)
	for item in miss:
		if AI.can_supply(world, defs, pc, String(item), home):
			return true
	return false


## 0.45: what `e` is at that the player could lend a hand with, as an offer, or {}.
static func _their_job(world, defs, e, pc, home: Rect2i) -> Dictionary:
	var job := Claims.job_of(world, defs, e)
	if job.begins_with("plan:") or job.begins_with("supply:"):
		var pl = Building.get_plan(world, int(job.get_slice(":", 1)))
		if pl != null and Building.hours_left(defs, pl) > 0.0 and Claims.job_of(world, defs, pc) != "plan:%d" % int(pl.id) and could_help(world, defs, pc, pl):
			return {"what": "help_me", "plan": int(pl.id)}
		return {}
	if job.begins_with("field:"):
		var Farming = Lazy.l("res://sim/systems/farming.gd")
		var theirs = _structure(world, int(job.get_slice(":", 1)))
		if theirs == null:
			return {}
		var work := field_work(world, defs, theirs)
		if work == "":
			return {}
		var best = null
		var best_d := INF
		for f in Farming.fields_in(world, defs, home):
			if f == theirs or field_work(world, defs, f) != work or not Claims.holders(world, defs, "field:%d" % int(f.id)).is_empty():
				continue
			var d := (Vector2(int(f.pos[0]), int(f.pos[1])) - Vector2(int(theirs.pos[0]), int(theirs.pos[1]))).length()
			if d < best_d:
				best = f
				best_d = d
		if best == null:
			return {}
		var offer := {"what": "help_me", "field": int(best.id), "work": work}
		if work == "sow":
			var seed := _seed_for_player(world, defs, e, pc, home)
			if seed.is_empty():
				return {}   # no seed the player could have: Bree asks for something else, or nothing
			if seed.has("share"):
				offer["share"] = seed.share
		return offer
	return {}


## 0.45: the work a field wants now: "sow" (bare or dead, in a sowing season), "harvest",
## "tend" (due), "clear" (0.46: a dead crop out of a sowing season), or "".
static func field_work(world, defs, f: Dictionary) -> String:
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var crop: Dictionary = Farming.crop_of(f)
	var dead: bool = not crop.is_empty() and String(crop.get("failed", "")) != ""
	if crop.is_empty() or dead:
		for pid in Farming.sow_processes(defs):
			if Farming.in_season(world, defs, pid):
				return "sow"
		return "clear" if dead else ""
	if defs.get_def("crops", String(crop.id)).is_empty():
		return ""
	if Farming.is_ripe(defs, crop):
		return "harvest"
	return "tend" if Farming.tending_due(world, defs, crop) else ""


## 0.45: seed the player could sow with: {} if none; {ok} from their pack or a store at home;
## {share: {item: qty}} when only `e` carries it and has enough for two sowings (half goes to
## the player on accepting).
static func _seed_for_player(world, defs, e, pc, home: Rect2i) -> Dictionary:
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	var stock: Array = Places.stock(world, defs, home)
	for pid in Farming.sow_processes(defs):
		if not Farming.in_season(world, defs, pid):
			continue
		var inputs: Array = defs.get_def("processes", pid).inputs
		if inputs.all(func(i): return Inventory.count(pc.inventory, i.item) + Inventory.count(stock, i.item) >= int(i.qty)):
			return {"ok": true}
	for pid in Farming.sow_processes(defs):
		if not Farming.in_season(world, defs, pid):
			continue
		var inputs: Array = defs.get_def("processes", pid).inputs
		if inputs.all(func(i): return Inventory.count(e.inventory, i.item) >= 2 * int(i.qty)):
			var share := {}
			for i in inputs:
				share[String(i.item)] = int(i.qty)
			return {"share": share}
	return {}


static func _structure(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


## What `e` could offer the player right now, one of `candidates` by `world.rng`, or {}.
## 1.0.1: the player answered an offer within QUIET, or is in a lesson (being taught, a teacher
## on the way to them, or teaching someone): no offer is brought now.
static func player_busy(world, pc) -> bool:
	if world.time < int(pc.ai.get("offer_quiet", 0)):
		return true
	if pc.action != null and String(pc.action.get("type", "")) == "tutor":
		return true
	return Lazy.l("res://sim/systems/dreaming.gd").teacher_of(world) != null


## 1.0.1: an offer answered or lapsed: the next waits QUIET.
static func _quiet(world, pc) -> void:
	pc.ai["offer_quiet"] = world.time + QUIET


## 1.6 (ask_leash; the designer: "wendra has something to ask and is following us forever, that behaviour should
## leash"): someone on their way over to ask, called at each step of it. Once they've come LEASH tiles from where they
## set out, or been CHASE at it, the player keeps walking on and it can wait: true, and nobody asks for QUIET (or the
## next neighbour would take up the following). `ai.asking` {x, y, t (set out), l (last at it)}: a gap of CHASE is a new try.
const LEASH := 14
const CHASE := 30 * Clock.MINUTE

static func leashed(world, e) -> bool:
	var a: Dictionary = e.ai.get("asking", {})
	if a.is_empty() or world.time - int(a.l) > CHASE:
		e.ai["asking"] = {"x": e.pos.x, "y": e.pos.y, "t": world.time, "l": world.time}
		return false
	a["l"] = world.time
	if world.time - int(a.t) <= CHASE and maxi(absi(e.pos.x - int(a.x)), absi(e.pos.y - int(a.y))) <= LEASH:
		return false
	e.ai.erase("asking")
	_quiet(world, world.pc_entity())
	return true


## 1.3.2 (playtest: "everyone's in a pile": five came at once, each to ask a hand with the one granary):
## whoever else near is already bringing the player an offer. One at a time: the others get on with
## their day, as someone would who sees a neighbour already at the door.
static func bringer(world, e):
	for o in world.living_people():
		if o != e and o.id != world.pc and o.tier == 1 and String(o.ai.get("goal", "")) == "offer":
			return o
	return null


static func candidate(world, defs, e) -> Dictionary:
	var options := candidates(world, defs, e)
	if options.is_empty():
		return {}
	if String(options[0].get("what", "")) == "join":
		return options[0]   # 0.67: keen to come with the band before it sets out: that first (no draw)
	var rather: Array = options.filter(func(o): return String(o.get("what", "")) != "teach")   # 1.5 (teach_less): a hand, or a hand wanted, before a lesson nobody asked for
	if not rather.is_empty():
		options = rather
	return options[world.rng.randi_range(0, options.size() - 1)]


const HELP_REST := Clock.DAY   # 0.43: a household's help offer stands this long before another of them makes one

## 0.86 (playtest: four pens planned, and the whole village came over to ask to help build them): one
## household at a time was the only bar, and every willing villager chose to come at once (each walk
## began before any offer was made). Now an offer of a hand with the player's plan is one villager's
## a plan (`offer_by` on the plan, set as they set out: whole numbers), and HELP_VISITS a day at most
## (`pc.ai.help_visits` {d, n}). Ties and cost: the offers' own rule; a look at the plan and a stamp.
const HELP_VISITS := 2

static func help_free(world, e, pl: Dictionary) -> bool:
	var by := int(pl.get("offer_by", -1))
	if by >= 0 and by != e.id:
		return false   # (one villager a plan)
	if by == e.id:
		return true    # (theirs already: on their way)
	var hv: Dictionary = world.pc_entity().ai.get("help_visits", {})
	return int(hv.get("d", -1)) != Clock.day(world.time) or int(hv.get("n", 0)) < HELP_VISITS


## 0.86: `e` sets out to offer a hand with the player's plan: the plan is theirs to offer, and a visit
## of the day's is counted.
static func set_out(world, e, offer: Dictionary) -> void:
	if String(offer.get("what", "")) != "help":
		return
	var pl = Building.get_plan(world, int(offer.get("plan", -1)))
	if pl == null or int(pl.get("offer_by", -1)) == e.id:
		return
	pl["offer_by"] = int(e.id)
	var pc = world.pc_entity()
	var today := Clock.day(world.time)
	var hv: Dictionary = pc.ai.get("help_visits", {})
	pc.ai["help_visits"] = {"d": today, "n": (int(hv.get("n", 0)) if int(hv.get("d", -1)) == today else 0) + 1}


## 0.43: whether a help offer to the player from `e` would mean something: the plan has more
## than a short job's hours left, `e` isn't on it, and it lacks hands (the player's count).
static func worth_a_hand(world, defs, e, pl: Dictionary) -> bool:
	var hours := Building.hours_left(defs, pl)
	var k := "plan:%d" % int(pl.id)
	if hours <= Claims.SHORT_HOURS or Claims.job_of(world, defs, e) == k:
		return false
	return not Claims.full(Claims.board(world, defs, e), k, hours)


## 0.43: whether someone of `e`'s household has a help offer out to the player, made within
## HELP_REST, or is keeping a promise to help them: then `e` doesn't make another.
static func household_offering(world, e) -> bool:
	var home := Places.home_id(world, e)
	if home == "":
		return false
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o == e or o.kind != "person" or not o.alive or Places.home_id(world, o) != home:
			continue
		if world.time < int(o.ai.get("offered_help", -HELP_REST)) + HELP_REST:
			return true
		var c = o.ai.get("commit")
		if c is Dictionary and String(c.get("kind", "")) == "help" and int(c.get("for", -1)) == world.pc:
			return true
	return false


## 0.62: the offer's kind, as declines are counted: "teach:<skill>", "help" or "help_me"; 0.99:
## "learn:<skill>" (a friend asking to be taught).
static func key_of(o: Dictionary) -> String:
	var what := String(o.get("what", ""))
	return (what + ":" + String(o.get("skill", ""))) if what in ["teach", "learn"] else what


## 0.99 (asked_to_teach): why the player couldn't give `e` the lesson `key` now ("" if they could):
## Tutor's own rule (TEACH_LEVEL, the student still lacking it, said no today, asleep or busy).
static func _tutor_why(world, defs, pc, e, key: String) -> String:
	var Tutor = Lazy.l("res://sim/systems/tutor.gd")
	var sk := key.substr(key.find(":") + 1)
	if not defs.has("skills", sk):
		return "No such skill."
	var lv: String = Tutor.level_why(defs, pc, sk)
	if lv != "":
		return lv
	if key.begins_with(Tutor.IMPROVE) and float(pc.skills.get(sk, 0.0)) <= float(e.skills.get(sk, 0.0)):
		return "They know it as well as you now."
	if key.begins_with("skill:") and not Tutor._lacks_skill(defs, e, sk):
		return "They've learned it."
	return Tutor._why(world, defs, pc, e, key, Requests._availability(pc, e))


## 0.62: whether `e` has put that offer to rest (declined DECLINED_ROW times in a row, within REST).
static func resting(world, e, k: String) -> bool:
	var rest = e.ai.get("offer_rest")
	return rest is Dictionary and world.time < int(rest.get(k, -1))


## 0.62: the offer is wanted again (accepted, or asked for): `e` may make it whenever it fits.
static func wake(e, k: String) -> void:
	var rest = e.ai.get("offer_rest")
	if not rest is Dictionary or not rest.has(k):
		return
	rest.erase(k)
	if rest.is_empty():
		e.ai.erase("offer_rest")


## 0.62: how many times in a row the player (`pc_id`) has declined that offer from `from_id`, read
## back through the event log: each answer is paired with the offer before it (its `offered` names
## the skill; a decline before 0.62 doesn't), counting declines of this kind until one was taken.
## Lapsed offers and offers of other kinds pass. Read when an offer is answered: not every tick.
static func declined_row(world, pc_id: int, from_id: int, k: String) -> int:
	var n := 0
	var answer := ""
	var i: int = world.events.size() - 1
	while i >= 0:
		var ev: Dictionary = world.events[i]
		i -= 1
		var kind := String(ev.kind)
		if not kind.begins_with("offer"):
			continue
		var who: Array = ev.get("who", [])
		if who.size() < 2:
			continue
		if kind == "offered":
			if int(who[0]) != from_id or int(who[1]) != pc_id:
				continue
			if key_of(ev.data) == k:
				if answer == "declined":
					n += 1
				elif answer == "accepted":
					return n
			answer = ""
		elif int(who[0]) == pc_id and int(who[1]) == from_id:
			answer = {"offer_declined": "declined", "offer_accepted": "accepted"}.get(kind, "")
	return n


static func _promised(pc, plan_id: int) -> bool:
	var p: Dictionary = pc.ai.get("promise", {})
	return int(p.get("plan", -1)) == plan_id


## `e`, beside the player, makes the offer.
static func make(world, defs, e, offer: Dictionary) -> void:
	var pc = world.pc_entity()
	var o := offer.duplicate()
	o["from"] = e.id
	o["t"] = world.time
	o["until"] = world.time + EXPIRES
	pc.ai["offer"] = o
	e.ai.erase("asking")
	e.ai["offered_at"] = world.time
	if String(o.what) in ["help", "help_me"]:
		e.ai["offered_help"] = world.time   # 0.43: one help offer a household at a time (household_offering)
	world.record("offered", [e.id, pc.id], {"what": o.what, "skill": o.get("skill", ""), "plan": o.get("plan", -1)})
	if String(o.what) == "learn":   # 0.99: a friend asking to be taught: whose village needs it, for the words
		o["place"] = Places.home_id(world, e)
	# 1.7 (no_lessons_toggle; the designer: "auto reject doesn't avoid the rep penalty"): turned down for the player,
	# at the same cost and with the same rest after three, as a tap on Decline is
	if String(o.what) == "teach" and pc.ai.has("no_lessons") and not Lazy.l("res://sim/systems/dreaming.gd").active(world):
		answer(world, defs, false, true)


## 0.72 (playtest: "I got someone asking me for help, but they were already past needing it, and my
## only option was to decline and lose rep"): why an offer has gone stale ("" while it stands): the
## one who made it dead, the plan a hand was offered or wanted with built or given up, the field's
## work done by someone else. A stale offer lapses by itself, and turning it down costs nothing.
static func stale(world, defs, o: Dictionary) -> String:
	var from = world.entities.get(int(o.get("from", -1)))
	if from == null or not from.alive:
		return "They're gone."
	match String(o.get("what", "")):
		"learn":   # 0.99: they've learned it, or the player can't teach it now
			var why := _tutor_why(world, defs, world.pc_entity(), from, String(o.get("key", "")))
			return "" if why == "" or why.begins_with(from.name) else why
		"help", "help_me":
			if o.has("field"):
				var f = _structure(world, int(o.field))
				if f == null:
					return "The field is gone."
				if field_work(world, defs, f) != String(o.get("work", "")):
					return "That work is done."
				return ""
			var pl = _plan(world, int(o.get("plan", -1)))
			if pl == null or Building.hours_left(defs, pl) <= 0.0:
				return "It's done."
	return ""


## The player's answer (the `answer` command). "" or why not.
static func answer(world, defs, accept: bool, auto := false) -> String:   # (1.7: `auto`, turned down for the player by their own switch)
	var pc = world.pc_entity()
	if not pc.ai.has("offer"):
		return "There's no offer to answer."
	var o: Dictionary = pc.ai.offer
	pc.ai.erase("offer")
	_quiet(world, pc)
	var from = world.entities.get(int(o.from))
	if from == null or not from.alive:
		return ""
	if stale(world, defs, o) != "":   # 0.72: nothing left to help with: it lapses, nothing owed
		world.record("offer_lapsed", [pc.id, from.id], {"what": o.what, "passed": 1})
		return ""
	if not accept:
		if String(o.what) == "join":
			Lazy.l("res://sim/systems/trip.gd").offer_answered(world, defs, from, o, false)   # 0.67: not asked again for this band
		Social.shift(world, from.id, pc.id, -DECLINE_COST)
		var k := key_of(o)
		var row := declined_row(world, pc.id, from.id, k) + 1   # (this one too: it is recorded below)
		var data := {"what": o.what, "skill": String(o.get("skill", ""))}
		if auto:
			data["auto"] = 1   # (the screen says so: nobody tapped)
		if row >= DECLINED_ROW:
			var rest: Dictionary = from.ai.get("offer_rest", {})
			rest[k] = world.time + REST
			from.ai["offer_rest"] = rest
			data["rest"] = 1
		world.record("offer_declined", [pc.id, from.id], data)
		return ""
	Social.shift(world, from.id, pc.id, ACCEPT_WARMTH)
	wake(from, key_of(o))
	match String(o.what):
		"join":   # 0.67: one more for the player's band (systems/trip.gd)
			Lazy.l("res://sim/systems/trip.gd").offer_answered(world, defs, from, o, true)
		"learn":   # 0.99 (asked_to_teach): the lesson the player would have offered, begun (no roll: they asked)
			Lazy.l("res://sim/systems/tutor.gd")._begin(world, defs, pc, from, String(o.key))
			world.record("offer_accepted", [pc.id, from.id], {"what": o.what, "skill": o.get("skill", ""), "plan": -1})
			return ""
		"teach":
			from.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": o.skill, "since": world.time, "until": world.time + Requests.lesson_seconds(Requests.PROMISE_HOURS), "left": Requests.lesson_seconds(Requests.PROMISE_HOURS), "of": Requests.lesson_seconds(Requests.PROMISE_HOURS)}
			Claims.touched(from)   # 0.55: Claims.contenders
			if from.action != null and from.action.type != "sleep":
				from.action = null
		"help":
			from.ai["commit"] = {"kind": "help", "for": pc.id, "plan": int(o.plan), "since": world.time, "until": world.time + int(Requests.PROMISE_HOURS * Clock.HOUR)}
			Claims.touched(from)   # 0.55: Claims.contenders
			if from.action != null and from.action.type != "sleep":
				from.action = null
		"help_me":
			if o.has("field"):   # 0.45: a round of work on a field beside theirs
				pc.ai["promise"] = {"kind": "help", "for": from.id, "field": int(o.field), "work": String(o.get("work", "")), "since": world.time,
						"until": world.time + int(PROMISE_HOURS * Clock.HOUR)}
				var share: Dictionary = o.get("share", {})
				var keys: Array = share.keys()
				keys.sort()
				for item in keys:   # the seed they hand over to sow it with
					Lazy.l("res://sim/systems/inventory.gd").move(from.inventory, pc.inventory, String(item), int(share[item]))
				if not share.is_empty():
					world.record("favour", [from.id, pc.id], {"what": "seed", "items": share})
			else:
				var pl = _plan(world, int(o.plan))
				pc.ai["promise"] = {"kind": "help", "for": from.id, "plan": int(o.plan), "since": world.time,
						"until": world.time + int(PROMISE_HOURS * Clock.HOUR), "labour_at": float(pl.labour) if pl != null else 0.0,
						"delivered_at": _delivered(pl)}   # 0.45: bringing its materials keeps the word too
	from.ai["next_think"] = 0
	from.ai["idle_until"] = 0
	world.record("offer_accepted", [pc.id, from.id], {"what": o.what, "skill": o.get("skill", ""), "plan": o.get("plan", -1)})
	return ""


## 0.45: whether the player's promise to help has been kept: their labour on the plan or its
## materials brought by them (0.63: theirs, not anyone's), or the work done on the field (sown,
## tended, harvested or cleared by them since the promise).
static func kept(world, defs, pc, p: Dictionary) -> bool:
	if p.has("field"):   # (0.63: a field gone without the player's work there lapses: `lapsed`)
		var since := int(p.get("since", 0))
		var i: int = world.events.size() - 1
		while i >= 0 and int(world.events[i].t) >= since:
			var ev: Dictionary = world.events[i]
			if String(ev.kind) in ["sowed", "tended", "harvested", "field_cleared"] and int(ev.data.get("field", -1)) == int(p.field) and ev.who.has(pc.id):
				return true
			i -= 1
		return false
	# 0.63 (finding 20: kept the moment Tamsin finished the planting, before the player had done
	# a thing): only the player's own hand counts, their hours on it or what they brought for it
	# (`worked`, from Building.add_labour and deliver), the plan finished by them included. Finished
	# by someone else with no hand of the player's in it, the promise lapses (`lapsed`).
	return int(p.get("worked", 0)) > 0 or int(p.get("brought", 0)) > 0


## 0.63: the plan promised a hand is gone (built or given up) without the player's: nothing kept,
## nothing broken.
static func lapsed(world, defs, p: Dictionary) -> bool:
	var gone: bool = _structure(world, int(p.field)) == null if p.has("field") else _plan(world, int(p.get("plan", -1))) == null
	if not gone and p.has("field") and _field_done_by_others(world, p):
		gone = true   # 0.99 (field_promise_lapses; the designer: Mabel asked for a hand tending, tended it herself, and the flag stayed)
	return gone and not kept(world, defs, world.pc_entity(), p)


const FIELD_WORK_EVENT := {"sow": "sowed", "tend": "tended", "harvest": "harvested", "clear": "field_cleared"}

## 0.99: the field work promised was done since the promise by someone other than the player.
static func _field_done_by_others(world, p: Dictionary) -> bool:
	var kind := String(FIELD_WORK_EVENT.get(String(p.get("work", "")), ""))
	if kind == "":
		return false
	var since := int(p.get("since", 0))
	var pc_id: int = world.pc
	var i: int = world.events.size() - 1
	while i >= 0 and int(world.events[i].t) >= since:
		var ev: Dictionary = world.events[i]
		if String(ev.kind) == kind and int(ev.data.get("field", -1)) == int(p.field) and not ev.who.has(pc_id):
			return true
		i -= 1
	return false


## 0.99.1: what the plan promised a hand with is short of, when it can't be worked on (labour waits
## for every material) and the player could bring none of it now (carried, at home, or from the land
## in season: `could_help`); else []. Never for a field's work.
static func stuck(world, defs, pc, p: Dictionary) -> Array:
	if p.has("field"):
		return []
	var pl = _plan(world, int(p.get("plan", -1)))
	if pl == null or could_help(world, defs, pc, pl):
		return []
	var keys: Array = Building.missing(defs, pl).keys()
	keys.sort()
	return keys


## 0.63: the player's own work toward the plan they promised a hand with: seconds of labour, things
## brought (whole numbers on the promise).
static func worked(pc, plan: Dictionary, seconds: int, items: int) -> void:
	var p: Dictionary = pc.ai.get("promise", {})
	if p.is_empty() or p.has("field") or int(p.get("plan", -1)) != int(plan.id):
		return
	if seconds > 0:
		p["worked"] = int(p.get("worked", 0)) + seconds
	if items > 0:
		p["brought"] = int(p.get("brought", 0)) + items


static func _delivered(pl) -> int:
	if pl == null:
		return 0
	var n := 0
	for k in pl.delivered:
		n += int(pl.delivered[k])
	return n


## 0.45: where the player has promised to help: the plan's or the field's rectangle, or an
## empty one. The map plants a flag in its middle; the chore board and Do say so.
static func promise_rect(world, defs, pc) -> Rect2i:
	var p: Dictionary = pc.ai.get("promise", {})
	if p.is_empty():
		return Rect2i()
	var s = _structure(world, int(p.field)) if p.has("field") else _plan(world, int(p.get("plan", -1)))
	if s == null:
		return Rect2i()
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))


## 0.45: the job and the place, in words: "sowing Field 3 (west of home)", "digging the new
## field west of home", "building the granary north-west of home".
static func job_words(world, defs, o: Dictionary) -> String:
	var from = world.entities.get(int(o.get("for", o.get("from", -1))))
	var home := Places.home_area(world, from) if from != null else Rect2i()
	if o.has("field"):
		var f = _structure(world, int(o.field))
		var verb: String = {"sow": "sowing", "tend": "tending", "harvest": "harvesting", "clear": "clearing"}.get(String(o.get("work", "")), "working")
		return "%s %s" % [verb, field_name(world, defs, f, home) if f != null else "a field"]
	var pl = _plan(world, int(o.get("plan", -1)))
	if pl == null:
		return "their plan"
	var d: Dictionary = defs.get_def("structures", pl.type)
	var where := Places.bearing_words(home, Vector2i(int(pl.pos[0]), int(pl.pos[1])))
	if Lazy.l("res://sim/systems/farming.gd").is_field(defs, {"type": pl.type}):
		return "digging the new field%s" % where
	if pl.has("mend"):   # 0.64 (playtest: "Maud just asked for my help building a drying rack that already exists"): a mend (systems/wear.gd) is a repair
		return "mending the %s%s" % [String(d.label).to_lower(), where]
	return "building the %s%s" % [String(d.label).to_lower(), where]


## 0.45: "Field 3 (west of home)": numbered as the chore board numbers them (the order of
## Farming.fields_in), with its bearing from the middle of home.
static func field_name(world, defs, f: Dictionary, home: Rect2i) -> String:
	var fields: Array = Lazy.l("res://sim/systems/farming.gd").fields_in(world, defs, home)
	var n := fields.find(f)
	var where := Places.bearing_words(home, Vector2i(int(f.pos[0]), int(f.pos[1])))
	if n < 0 or fields.size() <= 1:
		return "the field" + where
	return ("Field %d (%s)" % [n + 1, where.strip_edges()]) if where != "" else "Field %d" % (n + 1)


static func _plan(world, id: int):
	for pl in world.plans:
		if int(pl.id) == id:
			return pl
	return null


## Once an hour (Sim.step): offers lapse; the player's promise is kept or broken.
static func hour(world, defs) -> void:
	var pc = world.pc_entity()
	if pc.ai.has("offer") and (world.time >= int(pc.ai.offer.until) or stale(world, defs, pc.ai.offer) != ""):   # (0.72: or its need has passed)
		var o: Dictionary = pc.ai.offer
		pc.ai.erase("offer")
		_quiet(world, pc)
		var data := {"what": o.what}
		if world.time < int(o.until):
			data["passed"] = 1
		world.record("offer_lapsed", [pc.id, int(o.from)], data)
	if pc.ai.has("promise"):
		var p: Dictionary = pc.ai.promise
		var for_id := int(p["for"])
		if lapsed(world, defs, p):
			pc.ai.erase("promise")
			world.record("promise_lapsed", [pc.id, for_id], {"kind": "help"})
		elif kept(world, defs, pc, p):
			pc.ai.erase("promise")
			if world.entities.has(for_id):
				Social.shift(world, for_id, pc.id, 5.0)
			world.record("kept_word", [pc.id, for_id], {"kind": "help"}, true)
		elif not stuck(world, defs, pc, p).is_empty():
			# 0.99.1 (the designer: "asked to build smokehouse, needs thatch, thatch doesnt grow in
			# winter, broke word"): a plan nobody can work on (short of a material) that the player
			# can no longer bring anything to: the promise lapses, nothing owed
			var short := stuck(world, defs, pc, p)
			var pl = _plan(world, int(p.get("plan", -1)))
			pc.ai.erase("promise")
			world.record("promise_lapsed", [pc.id, for_id], {"kind": "help", "plan": int(p.get("plan", -1)), "type": String(pl.type) if pl != null else "", "short": ",".join(short)})
		elif world.time >= int(p.until):
			pc.ai.erase("promise")
			if world.entities.has(for_id):
				Social.shift(world, for_id, pc.id, -5.0)
			world.record("promise_broken", [pc.id, for_id], {"kind": "help"}, true)
		else:
			Lazy.l("res://sim/systems/gods.gd").warn_word(world, defs, pc, p, "promise")   # 0.95: the Anvil's warning, four hours before
	Lazy.l("res://sim/systems/gods.gd").warn_task(world, defs, pc)   # 0.95: and before an employer's task is due


## The offer in words: "Hale offers to teach you medicine."
static func words(world, defs, o: Dictionary) -> String:
	var from = world.entities.get(int(o.get("from", -1)))
	var name: String = from.name if from != null else "Someone"
	match String(o.get("what", "")):
		"join":   # 0.67
			var g = world.entities.get(int(o.get("g", -1)))
			return "%s asks to come along on %s: %s." % [name, Lazy.l("res://sim/systems/trip.gd").yours_words(g.ai.get("trip", {}) if g != null else {}), String(o.get("why", "keen"))]
		"teach":
			return "%s offers to teach you %s." % [name, defs.get_def("skills", String(o.skill)).label.to_lower()]
		"learn":   # 0.99 (asked_to_teach)
			var sk_w := String(defs.get_def("skills", String(o.get("skill", ""))).get("label", "a skill")).to_lower()
			var where := String(o.get("place", ""))
			var place_w: String = Places.label(world, where) if where != "" else "Their village"
			var why_w: String = {"sick": "%s has sick and no healer" % place_w, "none": "%s has no smith" % place_w}.get(String(o.get("why", "")), "it suits them")
			return "%s asks you to teach them %s%s: %s." % [name, "more " if String(o.get("key", "")).begins_with("improve:") else "", sk_w, why_w]
		"help":
			var pl = _plan(world, int(o.plan))
			return "%s offers a few hours' help %s the %s." % [name, "mending" if pl != null and pl.has("mend") else "with", defs.get_def("structures", pl.type).label.to_lower() if pl != null else "plan"]   # 0.64: a mend says so
		"help_me":
			# 0.45: the job and the place ("Bree wants your help sowing: Field 3 (west of home)").
			var kept_by := "doing that work there" if o.has("field") else "working on it or bringing what it lacks"
			var share: Dictionary = o.get("share", {})
			var seed := ""
			if not share.is_empty():
				var bits := []
				for item in share:
					bits.append(defs.count_words(String(item), int(share[item])))
				seed = " %s hands you %s to sow it with." % [name, ", ".join(bits)]
			return "%s wants your help %s: a day's promise, kept by %s. A flag marks the place.%s" % [name, job_words(world, defs, {"for": o.get("from", -1), "field": o.field, "work": o.get("work", "")} if o.has("field") else {"for": o.get("from", -1), "plan": o.get("plan", -1)}), kept_by, seed]
	return "%s has an offer." % name
