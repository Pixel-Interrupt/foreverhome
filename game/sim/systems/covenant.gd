extends RefCounted
## 0.84 (covenants): a village's covenant, leaving a village, and challenging its head.
##
## **Covenants.** Each way of life a village may lean to (Bent's themes) has a few covenants:
## prohibitions in keeping with it ("Here, no one fells a living tree."). A village's head keeps
## ONE for it, picked by their own view (Bent.lead_view: the bent they declared, else their own
## mix): the theme they lean to most, and among its covenants one by a hash of the head (no draw).
## A new head picks again (Bent.day's turn: `day`); a covenant the player set as head stands while
## they head it, and the player may set any (PC parity: `set_covenant`). The screen never names the
## theme behind one: only its words. State: the place entity's `ai.cov` {id, by} (no format bump).
##
## Breaking one is an act seen where it is done (`act`, from the few places those acts are chosen:
## Work's round of a process, Magic.pay, a sleep begun, Combat.engage, a morale break or a run from
## a fight, Theft.stolen, Social.broke, a plan of standing stones), like Bent.on_cast: each of the
## village's people awake within SEE tiles (away from the player: the household, if it is theirs)
## thinks SEEN_REGARD less of them; the TOLD_AT'th time inside FORGET_DAYS they are told to leave
## (Bent's UNWELCOME, marked `cov`: a stranger banned, one living there given Bent's leave_days),
## and again after that driven out (Bent.drive_out). Villagers mostly keep their own covenant:
## `keeps` (a hash a person a day, KEEP; a misfit less) is asked where they choose the act (Work's
## check of a process for villagers, the clearing chore, a caster holding back), not by any scan.
##
## **Leaving.** Anyone may leave their village (`leave`: homeless; Moving, Exodus and the wanderers'
## rules take it from there). Villagers do, rarely, by temper: one who thinks badly of the head or
## fits the village badly, a hash a person a day (`_npc_day`).
##
## **Challenging the head.** Anyone grown of a village may challenge its head (`challenge`). The
## test is the village's strongest way (`test_of`): carers, the faithful, traders and haters of
## magic a test of wisdom (its grown people side with whichever they think better of: regard, a
## little Social, a hashed doubt each); the woods, farmers, miners and casters a test of skill (the
## way's skill, effective level + its attribute + a d20, hashed); fighters a fight to the death
## (the player: a real fight, `DUEL` on both, nobody else joins, no morale; villagers away: worked
## out from their fighting worth, the loser dies). Won: the challenger heads it (`ai.head`). Lost:
## the village thinks LOSE_REGARD less of them, the head HEAD_REGARD less (or their life). A
## challenger rests REST_DAYS. Villagers challenge rarely, the bold and ambitious who think little
## of their head (never the player as head to a fight). Event `challenged`, kept in the history.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")

const KEY := "cov"                 # a place entity's ai: {id, by}
const BROKE := "cov_broke"         # a person's ai: {p, n, t}: the covenant broken lately, how often
const DUEL := "duel"               # a person's ai: {of, by, p, t}: a challenge fought to the death
const CHALLENGED := "challenged"   # a person's ai: the day they last challenged a head

const BOUNDS := 6                  # tiles round a village's area that are within its bounds
const SEE := 10                    # tiles: a breaking seen by those of the village this near
const SEEN_REGARD := 10.0          # each who saw it thinks this much less of the one who broke it
const TOLD_AT := 3                 # the time broken (inside FORGET_DAYS) at which they are told to go
const FORGET_DAYS := 40
const KEEP := 0.92                 # a villager's chance a day to keep their own village's covenant
const KEEP_MISFIT := 0.6           # ...one who doesn't fit its ways (fit below MISFIT)
const MISFIT := -0.2
const LEAVE_DAYS := 3              # (Bent's hostile.leave_days / banished_days when its config has none)
const BANISHED_DAYS := 60

const REST_DAYS := 30              # between one's challenges
const LOSE_REGARD := 6.0           # a lost challenge: each grown villager thinks this much less of them
const HEAD_REGARD := 15.0          # ...and the head this much
const INCUMBENT := 5.0             # a test of wisdom: the head's standing for being the head
const DOUBT := 8                   # ...a voter's hashed doubt, -DOUBT..DOUBT
const DUEL_MOST := 2 * Clock.HOUR  # a fight to the death still unsettled after this is settled by wounds
const CHALLENGE_RATE := 0.004      # a villager's chance a day, at temper 1, thinking nothing of the head
const CHALLENGE_MOST := 0.03
const CHALLENGE_REGARD := 10.0     # a villager thinking this well of the head never challenges them
const LEAVE_RATE := 0.004          # a villager's chance a day to leave, at push 1 and temper 1
const LEAVE_REGARD := -30.0        # the head thought this little of starts a push to leave
const LEAVE_FIT := -0.3            # ...or fitting the village this badly

const CHALLENGE_TEMPER := {"bold": 1.0, "ambitious": 0.8}
const LEAVE_TEMPER := {"bold": 1.5, "ambitious": 1.2, "curious": 1.0, "steady": 0.5, "caring": 0.4, "timid": 0.3}

## The covenants: theme (Bent's), the act that breaks it, a season it holds in (else always), words.
const LIST := {
	"no_felling": {"theme": "hunting", "act": "fell", "words": "no one fells a living tree"},
	"no_grubbing": {"theme": "hunting", "act": "grub", "words": "no one grubs out the roots of a tree"},
	"spring_hunt": {"theme": "hunting", "act": "hunt", "season": "spring", "words": "no one hunts in spring, while the young are small"},
	"winter_roof": {"theme": "hearth", "act": "sleep_out", "season": "winter", "words": "no one sleeps outside in winter"},
	"no_blows": {"theme": "hearth", "act": "blade", "words": "no one raises a hand against a neighbour"},
	"no_turning": {"theme": "hearth", "act": "turn_away", "words": "no one sick is turned away"},   # 1.7 (healers_open_doors): kept where somebody can heal (systems/cure.gd)
	"no_casting": {"theme": "anti_magic", "act": "cast", "words": "no one casts within the bounds"},
	"no_stones": {"theme": "anti_magic", "act": "stones", "words": "no standing stones are raised"},
	"no_iron": {"theme": "magic", "act": "smith", "words": "no iron is worked within the bounds"},
	"no_dark": {"theme": "magic", "act": "dark", "words": "no one works the hollow art"},
	"holy_ground": {"theme": "pious", "act": "blade", "words": "no blood is shed within the bounds"},
	"true_word": {"theme": "pious", "act": "word", "words": "a word given is a word kept"},
	"no_running": {"theme": "warlike", "act": "flee", "words": "no one runs from a fight"},
	"oath": {"theme": "warlike", "act": "word", "words": "an oath sworn is an oath kept"},
	"bargain": {"theme": "mercantile", "act": "word", "words": "a bargain struck is a bargain kept"},
	"no_theft": {"theme": "mercantile", "act": "steal", "words": "no one takes what isn't theirs"},
	"debts": {"theme": "mining", "act": "word", "words": "a debt owed is a debt paid"},
	"made_things": {"theme": "mining", "act": "steal", "words": "no one takes what another has made"},
	"spring_beasts": {"theme": "farming", "act": "slaughter", "season": "spring", "words": "no beast is slaughtered in spring"},
	"stores": {"theme": "farming", "act": "steal", "words": "no one takes from another's store"},
	# 1.2 (kind_themes): fishers', herders', and weavers' ways have covenants of their own
	"spawning": {"theme": "fishing", "act": "hunt", "season": "spring", "words": "nothing is fished or hunted in spring, while the young are small"},
	"catch": {"theme": "fishing", "act": "steal", "words": "no one takes another's catch"},
	"at_foot": {"theme": "herding", "act": "slaughter", "season": "spring", "words": "no beast is killed while its young are at foot"},
	"beast_given": {"theme": "herding", "act": "word", "words": "a beast promised is a beast given"},
	"thread": {"theme": "weaving", "act": "word", "words": "a word given is a thread that holds"},
	"cloth": {"theme": "weaving", "act": "steal", "words": "no one takes what another has spun or woven"},
	# 0.86 (sim/systems/hollow.gd): not a prohibition but a keeping, chosen by a head come round to
	# the hollow art (no way's theme: `pick` never draws it by lean); nothing breaks it
	"hollow_way": {"theme": "hollow", "act": "", "words": "the old ways are kept, and the willing give a little to the hollow art"},
}
const ORDER := ["no_felling", "no_grubbing", "spring_hunt", "winter_roof", "no_blows", "no_turning", "no_casting", "no_stones",
		"no_iron", "no_dark", "holy_ground", "true_word", "no_running", "oath", "bargain", "no_theft", "debts",
		"made_things", "spring_beasts", "stores", "spawning", "catch", "at_foot", "beast_given", "thread", "cloth", "hollow_way"]

## The test a village's head is challenged by, by its strongest way.
const TESTS := {"hearth": "wisdom", "pious": "wisdom", "mercantile": "wisdom", "anti_magic": "wisdom",
		"hunting": "skill", "farming": "skill", "mining": "skill", "magic": "skill", "warlike": "fight",
		"fishing": "skill", "herding": "skill", "weaving": "skill"}
const TEST_SKILL := {"hunting": "hunting", "farming": "farming", "mining": "mining", "magic": "magic",
		"fishing": "fishing", "herding": "animal_handling", "weaving": "crafting"}

const NONE := {}
static var _proc_act := {}
static var _proc_defs = null


# --- what a village keeps ---------------------------------------------------------------------

static func _pe(world, pid: String):
	return world.entities.get(int(world.place_ids.get(pid, -1)))


## A village's covenant id, "" for none.
static func of(world, pid: String) -> String:
	var pe = _pe(world, pid)
	if pe == null:
		return ""
	var c = pe.ai.get(KEY)
	return String(c.get("id", "")) if c is Dictionary and LIST.has(String(c.get("id", ""))) else ""


## "Here, no one fells a living tree." for a covenant id ("" for none).
static func line(cid: String) -> String:
	if not LIST.has(cid):
		return ""
	var w := String(LIST[cid].words)
	return "Here, " + w + "."


## A village's covenant in words ("" if it keeps none).
static func words(world, pid: String) -> String:
	return line(of(world, pid))


## Who set a village's covenant (an entity, or null).
static func set_by(world, pid: String):
	var pe = _pe(world, pid)
	var c = pe.ai.get(KEY) if pe != null else null
	return world.entities.get(int(c.get("by", -1))) if c is Dictionary else null


static func _in_season(world, defs, c: Dictionary) -> bool:
	return not c.has("season") or Clock.season(world.time, defs.config.calendar) == String(c.season)


## The covenant a head would pick: their view's strongest theme that has covenants, one of its by
## a hash of the head. "" with no view to go by.
static func pick(world, defs, pid: String, head) -> String:
	var hw: String = Lazy.l("res://sim/systems/hollow.gd").head_covenant(defs, head)   # 0.86: a head come round to the hollow art keeps its way
	if hw != "":
		return hw
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var v: Dictionary = Bent.lead_view(world, defs, pid, head) if head != null else {}
	if v.is_empty():
		v = Bent.shares(world, pid)
	var best := ""
	var best_v := -1.0
	for th in Bent.ids(defs):
		if float(v.get(th, 0.0)) > best_v and not of_theme(th).is_empty():
			best_v = float(v.get(th, 0.0))
			best = th
	if best == "" or best_v <= 0.0:
		return ""
	var opts := of_theme(best)
	if best == "hearth":   # 1.7 (healers_open_doors): a head who heals turns nobody sick away; where nobody can, it isn't theirs to promise
		if head != null and _heals(defs, head):
			return "no_turning"
		if not Places.members(world, pid).any(func(m): return m.kind == "person" and m.alive and _heals(defs, m)):
			opts.erase("no_turning")
	return String(opts[posmod(hash([int(world.world_seed), int(head.id) if head != null else -1, best, "cov"]), opts.size())])


## Whether `e` can treat what takes a practised healer.
static func _heals(defs, e) -> bool:
	return float(e.skills.get("medicine", 0.0)) >= float(Lazy.l("res://sim/systems/disease.gd").level_for(defs.get_def("diseases", "fever")))


## What a head comes round to, whatever they chose before: the hollow art's way, or (1.7) a healer's, whose people care most for looking after others. "" for neither.
static func _comes_to(world, defs, pid: String, head) -> String:
	var hw: String = Lazy.l("res://sim/systems/hollow.gd").head_covenant(defs, head)
	if hw != "" or not _heals(defs, head):
		return hw
	return "no_turning" if pick(world, defs, pid, head) == "no_turning" else ""


## A theme's covenants, in ORDER.
static func of_theme(th: String) -> Array:
	return ORDER.filter(func(c): return String(LIST[c].theme) == th)


## Once a day (Bent.day, every path): a head without one, or a new head, picks; villagers may leave
## or challenge their head. The player's covenant as head stands.
static func day(world, defs) -> void:
	if Lazy.l("res://sim/systems/bent.gd").cfg(defs).is_empty():
		return
	var Night = Lazy.l("res://sim/systems/night.gd")
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	for place in world.map.places:
		var pid := String(place.id)
		if not Night.mine_place(pid) or Places.is_group_home(pid):
			continue
		var pe = _pe(world, pid)
		if pe == null:
			continue
		var people := _people(world, pid)
		if people.is_empty():
			continue
		var head = Trouble.decider(world, defs, pid)
		if head == null or Places.home_id(world, head) != pid:
			continue
		if Trouble.away_head(world, defs, pid, head) != null:   # 1.0 (designer: "Decisions, not settings"): standing in, the covenant and the doors wait for the head
			_npc_day(world, defs, pid, people, head)
			continue
		if Trouble.maybe_step_down(world, defs, pid, head):   # 0.85: a head may stand down, rarely, by how they stand
			head = Trouble.decider(world, defs, pid)
		var cur = pe.ai.get(KEY)
		var had := String(cur.get("id", "")) if cur is Dictionary else ""
		var hw: String = _comes_to(world, defs, pid, head) if head.id != world.pc else ""
		if head.id != world.pc and (not cur is Dictionary or int(cur.get("by", -1)) != head.id or (hw != "" and had != hw)):
			var c := pick(world, defs, pid, head)
			if c != "":
				pe.ai[KEY] = {"id": c, "by": head.id}
				if c != had:
					world.record("covenant_set", [head.id], {"place": pid, "cov": c}, false)
		if head.id != world.pc:
			Lazy.l("res://sim/systems/hospitality.gd").head_day(world, defs, pid, head)   # 0.88: the head opens or shuts the village to travellers
		_npc_day(world, defs, pid, people, head)


static func _people(world, pid: String) -> Array:
	return Places.members(world, pid).filter(func(m): return m.kind == "person" and m.alive and not m.ai.has("undead") and not m.ai.has("trader"))


## The `set_covenant` command: the head of a village (the player as anyone) sets its covenant; ""
## lets it go (none kept).
static func set_refusal(world, defs, e, cid: String) -> String:
	var h := Places.home_id(world, e)
	if h == "" or Places.is_group_home(h) or not world.place_ids.has(h):
		return "You'd need a village to speak for."
	if Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, h) != e:
		return "Only whoever heads %s sets what it keeps." % Places.mid(world, h)
	var standin: String = Lazy.l("res://sim/systems/trouble.gd").setting_refusal(world, defs, h, e, "The covenant")   # 1.0: a stand-in decides, but sets nothing
	if standin != "":
		return standin
	if cid != "" and not LIST.has(cid):
		return "There's no such covenant."
	return ""


static func set_covenant(world, defs, e, cid: String) -> String:
	var why := set_refusal(world, defs, e, cid)
	if why != "":
		return why
	var h := Places.home_id(world, e)
	var pe = _pe(world, h)
	if cid == "":
		pe.ai[KEY] = {"id": "", "by": e.id}
	else:
		pe.ai[KEY] = {"id": cid, "by": e.id}
	world.record("covenant_set", [e.id], {"place": h, "cov": cid}, false)
	return ""


# --- breaking it ----------------------------------------------------------------------------------

## The village whose bounds `pos` is within (its area grown by BOUNDS; inside an area first), or "".
static func bounds_at(world, pos) -> String:
	if pos == null:
		return ""
	var near := ""
	for pl in world.map.places:
		var a: Rect2i = pl.area
		if a.has_point(pos):
			return String(pl.id)
		if near == "" and a.grow(BOUNDS).has_point(pos):
			near = String(pl.id)
	return near


## The act a process is, for covenants ("" for none): felling, grubbing out, hunting, slaughter,
## smithing. Worked out once for the data.
static func act_of_process(defs, pid: String) -> String:
	if not is_same(_proc_defs, defs):
		_proc_defs = defs
		_proc_act = {}
	var got = _proc_act.get(pid)
	if got != null:
		return got
	var d: Dictionary = defs.get_def("processes", pid)
	var a := ""
	if pid in FELLING:   # 0.95: cutting firewood and poles leaves a stump too: felling, to the covenant
		a = "fell"
	elif pid == "grub_stumps":
		a = "grub"
	elif d.get("animal_work") is Dictionary and String(d.animal_work.get("work", "")) == "slaughter":
		a = "slaughter"
	elif String(d.get("skill", "")) in ["hunting", "fishing"] and String(d.get("kind", "")) == "gather":
		a = "hunt"
	elif String(d.get("skill", "")) == "smithing" or pid in ORES:   # (1.6: ore trains mining; a village that keeps no iron still digs none)
		a = "smith"
	_proc_act[pid] = a
	return a


## Work's round of a process done (Work._complete).
static func on_work(world, defs, e, pid: String) -> void:
	var a := act_of_process(defs, pid)
	if a != "":
		act(world, defs, e, a)


## A spell paid for (Magic.pay): casting; a dark one (another's life drawn on, or an art's) also.
static func on_cast(world, defs, e, dark: bool) -> void:
	act(world, defs, e, "cast")
	if dark:
		act(world, defs, e, "dark")


## A sleep begun (Commands' sleep): outside a dwelling, it is sleeping out.
static func on_sleep(world, defs, e) -> void:
	if e.pos != null and world.dwelling_at(e.pos) == null:
		act(world, defs, e, "sleep_out")


## `e` did `a` (at `pos`, else where they stand, else at home): within the bounds of a village whose
## covenant that breaks (in its season), those of it who saw think less of them, and one who keeps
## breaking it is told to go, then driven out.
static func act(world, defs, e, a: String, pos = null) -> void:
	if e == null or e.kind != "person" or not e.alive or world.skipping or not world.arena.is_empty():
		return
	var at = pos if pos != null else e.pos
	var pid := bounds_at(world, at) if at != null else Places.home_id(world, e)
	if pid == "" or not world.place_ids.has(pid):
		return
	var cid := of(world, pid)
	if cid == "":
		return
	var c: Dictionary = LIST[cid]
	if String(c.act) != a or not _in_season(world, defs, c):
		return
	var lives: bool = Places.home_id(world, e) == pid
	var seen := []
	for o in _people(world, pid):
		if o == e:
			continue
		if e.tier == 1 and e.pos != null:
			if o.tier != 1 or o.pos == null or (o.action != null and o.action.type == "sleep") or o.in_break:
				continue
			if maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y)) > SEE:
				continue
		elif not lives:
			continue
		seen.append(o)
	if seen.is_empty():
		return
	for o in seen:
		Social.shift(world, o.id, e.id, -SEEN_REGARD)
	var pc = world.pc_entity()
	var mine: bool = e.id == world.pc or (pc != null and Places.home_id(world, pc) == pid)
	world.record("covenant_broken", [e.id] + seen.map(func(o): return o.id), {"place": pid, "cov": cid}, false)
	var b: Dictionary = e.ai.get(BROKE, {})
	if String(b.get("p", "")) != pid or world.time - int(b.get("t", 0)) > FORGET_DAYS * Clock.DAY:
		b = {"p": pid, "n": 0}
	b["n"] = int(b.get("n", 0)) + 1
	b["t"] = world.time
	e.ai[BROKE] = b
	if Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, pid) == e or int(b.n) < TOLD_AT:
		return   # (the head answers to nobody for it but the regard)
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var Expel = Lazy.l("res://sim/systems/expel.gd")
	var u: Dictionary = e.ai.get(Bent.UNWELCOME, {})
	if String(u.get("p", "")) != pid:
		u = {}
	if u.is_empty():
		if Expel.player_decides(world, defs, pid, e):   # 0.96: the player heads it: theirs to say (a card), never said for them
			Expel.ask(world, defs, e, pid, {"cov": cid, "lives": lives, "n": int(b.n)})
			return
		tell(world, defs, e, pid, cid, Expel.teller(world, defs, pid, e, seen), lives, mine)
	elif not u.has("out"):
		u["cov"] = 1
		Bent.drive_out(world, defs, e, pid, Expel.teller(world, defs, pid, e, seen))


## `e` is told to leave `pid` (by `by`) for breaking its covenant `cid` once too often: Bent's
## UNWELCOME marked `cov` (one living there given leave_days, a stranger banned). 0.96: split out
## of `act` so the player's card (systems/expel.gd) tells them the same way.
static func tell(world, defs, e, pid: String, cid: String, by, lives: bool, mine: bool) -> void:
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var hc: Dictionary = Bent.cfg(defs).get("hostile", NONE)
	var u := {"p": pid, "n": 1, "t": world.time, "cov": 1}
	if lives:
		u["until"] = world.time + int(hc.get("leave_days", LEAVE_DAYS)) * Clock.DAY
	else:
		u["out"] = 1
		u["until"] = world.time + int(hc.get("banished_days", BANISHED_DAYS)) * Clock.DAY
	e.ai[Bent.UNWELCOME] = u
	world.record("told_to_leave", [by.id if by != null else -1, e.id], {"place": pid, "cov": cid, "lives": lives}, mine)


## Whether a villager keeps their village's covenant against `a` today (asked where the act is
## chosen). Never the player: theirs to choose.
static func keeps(world, defs, e, a: String) -> bool:
	if e == null or e.kind != "person" or e.id == world.pc:
		return false
	var pid := Places.home_id(world, e)
	if pid == "" or not world.place_ids.has(pid):
		return false
	var cid := of(world, pid)
	if cid == "" or String(LIST[cid].act) != a or not _in_season(world, defs, LIST[cid]):
		return false
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var p := KEEP if Bent.fit_home(e) >= MISFIT else KEEP_MISFIT
	return _draw(world, [int(e.id), Clock.day(world.time), a, "keep"]) < p


## Work.check's word for a villager who keeps their covenant against a process ("" otherwise).
## 0.95: felling and grubbing out are kept by going outside the bounds for it: refused only within
## them (where the covenant breaks), and only while wood lies outside (none at all: today's
## `keeps` draw decides whether they break it).
static func process_refusal(world, defs, e, pid: String) -> String:
	if e == null or e.id == world.pc:
		return ""
	var a := act_of_process(defs, pid)
	if a == "":
		return ""
	if a in OUTSIDE_ACTS:
		var h := steer(world, defs, e, pid)
		if h == "" or e.pos == null or not bounds_rect(world, h).has_point(e.pos):
			return ""
		if not keeps(world, defs, e, a):
			var tag := String(defs.get_def("processes", pid).get("requires", {}).get("terrain_tag", ""))
			if tag == "" or outside_spot(world, defs, e, pid, tag, h).x < 0:
				return ""   # no wood outside at all, and not keeping it today: they break it
		return "Not within the bounds: they keep its covenant, and fetch it from outside."
	if not keeps(world, defs, e, a):
		return ""
	return "Not done where they live: they keep its covenant."


# --- 0.95: keeping a felling covenant by going elsewhere ------------------------------------------
## The designer: "obvs we need firewood and poles but take it from outside our border, ideally
## outside our influence entirely." A villager of a village whose covenant is against felling (or
## grubbing out) fetches wood outside its bounds, outside its influence where woods lie in reach.

const ORES := ["mine_ore", "mine_silver"]
const FELLING := ["fell_timber", "chop_firewood", "cut_poles"]
const OUTSIDE_ACTS := ["fell", "grub"]
const OUTSIDE_REACH := 70   # tiles searched for wood outside (AI.FAR_NEAR: the long walk for firewood)

## A village's bounds (its area grown by BOUNDS).
static func bounds_rect(world, pid: String) -> Rect2i:
	for pl in world.map.places:
		if String(pl.id) == pid:
			return (pl.area as Rect2i).grow(BOUNDS)
	return Rect2i()


## The village whose bounds `e` keeps `pid` out of ("" for none): a villager (never the player) whose
## home's covenant is against the act (in season), unless a misfit not keeping it today.
static func steer(world, defs, e, pid: String) -> String:
	if e == null or e.kind != "person" or e.id == world.pc:
		return ""
	var a := act_of_process(defs, pid)
	if not a in OUTSIDE_ACTS:
		return ""
	var h := Places.home_id(world, e)
	if h == "" or not world.place_ids.has(h):
		return ""
	var cid := of(world, h)
	if cid == "" or String(LIST[cid].act) != a or not _in_season(world, defs, LIST[cid]):
		return ""
	if Lazy.l("res://sim/systems/bent.gd").fit_home(e) < MISFIT and not keeps(world, defs, e, a):
		return ""
	return h


## 0.96 (the designer: villagers of a felling-covenant village "also keep out of neighbouring villages'
## bounds that have a felling covenant"): the bounds of every other village under a covenant against
## the same act (in season) whose bounds lie within OUTSIDE_REACH of `h`'s, as rectangles. A neighbour
## without such a covenant is fair ground, as before; nobody of a village without one is steered.
static func neighbours_kept(world, defs, h: String, act: String) -> Array:
	var out := []
	var reach := bounds_rect(world, h).grow(OUTSIDE_REACH)
	for pl in world.map.places:
		var q := String(pl.id)
		if q == h or not world.place_ids.has(q):
			continue
		var cid := of(world, q)
		if cid == "" or String(LIST[cid].act) != act or not _in_season(world, defs, LIST[cid]):
			continue
		var r := bounds_rect(world, q)
		if r.intersects(reach):
			out.append(r)
	return out


## The nearest spot to gather `pid` from outside village `h`'s bounds, outside its influence first;
## from where `e` stands, else from home. (-1, -1) for none within OUTSIDE_REACH.
static func outside_spot(world, defs, e, pid: String, tag: String, h: String, from = null) -> Vector2i:
	var at: Vector2i = from if from != null else (e.pos if e.pos != null else bounds_rect(world, h).get_center())
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var b := bounds_rect(world, h)
	var inf: Rect2i = Lazy.l("res://sim/systems/culture.gd").border(world, h).grow(BOUNDS)
	return AI._search_outside(world, at, tag, pid, OUTSIDE_REACH, b, inf, neighbours_kept(world, defs, h, act_of_process(defs, pid)))


static func _draw(world, key: Array) -> float:
	return float(posmod(hash([int(world.world_seed)] + key), 1000003)) / 1000003.0


# --- leaving ----------------------------------------------------------------------------------

static func leave_refusal(world, _defs, e) -> String:
	var h := Places.home_id(world, e) if e != null else ""
	if h == "" or Places.is_group_home(h) or not world.place_ids.has(h):
		return "You have no village to leave."
	if not e.combat.is_empty():
		return "Not in the middle of a fight."
	return ""


## `e` leaves their village: homeless (a villager wanders, as anyone who leaves does).
static func leave(world, defs, e) -> String:
	var why := leave_refusal(world, defs, e)
	if why != "":
		return why
	var h := Places.home_id(world, e)
	if e.id == world.pc:
		for b in Social.bonds_of(world, e.id, "home"):
			Social.end(world, b, "left_home")
		e.bed = null
		world._home_cache = {}
		if world.atlas.has("home"):
			world.atlas["home"] = ""
		world.record("left_home", [e.id], {"place": h}, true)
	else:
		Lazy.l("res://sim/systems/groups.gd").leave(world, e, h)
	return ""


# --- challenging the head ---------------------------------------------------------------------------

static func _grown(world, defs, e) -> bool:
	return Lazy.l("res://sim/systems/trouble.gd")._grown(world, defs, e)


## The test a village's head is challenged by: {kind: wisdom|skill|fight, skill, theme}.
static func test_of(world, defs, pid: String) -> Dictionary:
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var st: Dictionary = Bent.strengths(world, defs, pid)
	var best := ""
	var best_v := 0.0
	for th in Bent.ids(defs):
		if float(st.get(th, 0.0)) > best_v:
			best_v = float(st.get(th, 0.0))
			best = th
	var kind := String(TESTS.get(best, "wisdom"))
	return {"kind": kind, "skill": String(TEST_SKILL.get(best, "")) if kind == "skill" else "", "theme": best}


## The test in words: "a test of wisdom", "a test of skill at hunting", "a fight to the death".
static func test_words(defs, t: Dictionary) -> String:
	match String(t.get("kind", "")):
		"skill":
			var sk := String(t.get("skill", ""))
			return "a test of skill at %s" % String(defs.get_def("skills", sk).get("label", sk)).to_lower()
		"fight":
			return "a fight to the death"
	return "a test of wisdom"


## What the test is, a sentence for the confirm card.
static func test_how(defs, t: Dictionary, head_name: String) -> String:
	match String(t.get("kind", "")):
		"skill":
			return "Here the better hand wins: you and %s each show your %s, and the better of you heads the village." % [head_name, String(defs.get_def("skills", String(t.skill)).get("label", t.skill)).to_lower()]
		"fight":
			return "Here it is settled by arms: you and %s fight until one of you is dead. Nobody else joins in, and neither of you may run." % head_name
	return "Here it is settled by the village: its grown folk stand with whichever of you they think better of, and the one with more behind them heads it."


static func challenge_refusal(world, defs, e, head, walk := true) -> String:
	var h := Places.home_id(world, e) if e != null else ""
	if h == "" or Places.is_group_home(h) or not world.place_ids.has(h):
		return "You'd need a village to challenge for."
	if head == null or not head.alive or head.kind != "person":
		return "There's nobody to challenge."
	if head == e:
		return "You head it already."
	var pe = _pe(world, h)
	if Places.home_id(world, head) != h or pe == null or int(pe.ai.get("head", -1)) != head.id \
			or Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, h) != head:
		return "%s doesn't head %s." % [head.name, Places.mid(world, h)]
	if not _grown(world, defs, e):
		return "Not until you're grown."
	if e.in_break or not e.combat.is_empty() or not head.combat.is_empty():
		return "Not now."
	if in_duel(world, e) or in_duel(world, head):
		return "Not now."
	var last := int(e.ai.get(CHALLENGED, -REST_DAYS * 2))
	if Clock.day(world.time) - last < REST_DAYS:
		return "You challenged them lately: give it %d days." % (REST_DAYS - (Clock.day(world.time) - last))
	if walk and e.tier == 1 and head.tier == 1 and e.pos != null and head.pos != null and Vector2(e.pos - head.pos).length() > 1.5:
		return "Walk over first."
	return ""


## `e` challenges `head`: the test by the village's ways, settled at once, or (a fight in the bubble)
## begun. "" or why not.
static func challenge(world, defs, e, head, walk := true) -> String:
	var why := challenge_refusal(world, defs, e, head, walk)
	if why != "":
		return why
	var pid := Places.home_id(world, e)
	e.ai[CHALLENGED] = Clock.day(world.time)
	var t := test_of(world, defs, pid)
	match String(t.kind):
		"wisdom":
			var r := _wisdom(world, defs, pid, e, head)
			_settle(world, defs, pid, e, head, t, bool(r.won), r)
		"skill":
			var r := _skill(world, defs, String(t.skill), e, head)
			_settle(world, defs, pid, e, head, t, bool(r.won), r)
		"fight":
			if e.tier == 1 and head.tier == 1 and e.pos != null and head.pos != null:
				_begin_duel(world, defs, pid, e, head)
			else:
				var won := _fight_away(world, defs, e, head)
				var loser = head if won else e
				_settle(world, defs, pid, e, head, t, won, {})
				Lazy.l("res://sim/systems/needs.gd").die(world, defs, loser, "wounds", String((e if won else head).name))   # 1.2 (wounds_by)
	return ""


## A test of wisdom: each grown villager (not the two) stands with whichever they think better of
## (the head INCUMBENT ahead, half a point a level of Social between them, a doubt each).
static func _wisdom(world, defs, pid: String, a, h) -> Dictionary:
	var pro := 0
	var con := 0
	var social := 0.5 * (float(a.skills.get("social", 0.0)) - float(h.skills.get("social", 0.0)))
	var d := Clock.day(world.time)
	for o in _people(world, pid):
		if o == a or o == h or not _grown(world, defs, o):
			continue
		var doubt := posmod(hash([int(world.world_seed), int(o.id), int(a.id), d, "wis"]), 2 * DOUBT + 1) - DOUBT
		var lean := Social.opinion(world, o.id, a.id) - Social.opinion(world, o.id, h.id) - INCUMBENT + social + float(doubt)
		if lean > 0.0:
			pro += 1
		else:
			con += 1
	if pro + con == 0:
		var doubt := posmod(hash([int(world.world_seed), int(a.id), d, "wis"]), 2 * DOUBT + 1) - DOUBT
		return {"won": social + float(doubt) > INCUMBENT, "for": 0, "against": 0}
	return {"won": pro > con, "for": pro, "against": con}


## A test of skill: the skill's effective level + half the attribute's difference from 10 + a d20.
static func _skill(world, defs, skill: String, a, h) -> Dictionary:
	var sa := _show(world, defs, skill, a)
	var sh := _show(world, defs, skill, h)
	return {"won": sa > sh, "mine": sa, "theirs": sh}


static func _show(world, defs, skill: String, e) -> int:
	var Work = Lazy.l("res://sim/systems/work.gd")
	var attr := String(defs.get_def("skills", skill).get("attribute", ""))
	var lv: float = Work.effective_level(defs, float(e.skills.get(skill, 0.0)))
	var d20 := 1 + posmod(hash([int(world.world_seed), int(e.id), Clock.day(world.time), skill, "show"]), 20)
	return roundi(lv + 0.5 * (float(e.attributes.get(attr, 10)) - 10.0)) + d20


## A fight to the death away from the player: each one's fighting worth, a hashed swing each.
static func _fight_away(world, defs, a, h) -> bool:
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	var d := Clock.day(world.time)
	var wa: float = Combat.threat_of(defs, a, world) * (0.6 + 0.8 * _draw(world, [int(a.id), d, "duel"]))
	var wh: float = Combat.threat_of(defs, h, world) * (0.6 + 0.8 * _draw(world, [int(h.id), d, "duel"]))
	return wa > wh


static func _settle(world, defs, pid: String, a, h, t: Dictionary, won: bool, r: Dictionary) -> void:
	var data := {"place": pid, "test": String(t.kind), "won": won}
	if String(t.get("skill", "")) != "":
		data["skill"] = String(t.skill)
	for k in ["for", "against", "mine", "theirs", "yielded"]:
		if r.has(k):
			data[k] = r[k]
	world.record("challenged", [a.id, h.id], data, true)
	var pe = _pe(world, pid)
	if won:
		if pe != null:
			pe.ai["head"] = a.id
		return
	for o in _people(world, pid):
		if o != a and _grown(world, defs, o):
			Social.shift(world, o.id, a.id, -(HEAD_REGARD if o == h else LOSE_REGARD))


# --- a fight to the death, in the bubble ----------------------------------------------------------

static func _begin_duel(world, defs, pid: String, a, h) -> void:
	var d := {"of": h.id, "by": a.id, "p": pid, "t": world.time}
	a.ai[DUEL] = d
	h.ai[DUEL] = {"of": a.id, "by": a.id, "p": pid, "t": world.time}
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	Combat.engage(world, defs, a, h)
	Combat.engage(world, defs, h, a)
	world.record("duel_begun", [a.id, h.id], {"place": pid}, false)


## Whether `e` is in a fight to the death now (the other alive, not over long).
static func in_duel(world, e) -> bool:
	if e == null:
		return false
	var d = e.ai.get(DUEL)
	if not d is Dictionary:
		return false
	var o = world.entities.get(int(d.get("of", -1)))
	return o != null and o.alive and world.time - int(d.get("t", 0)) < DUEL_MOST


## Whether `a` and `b` are fighting each other to the death (nobody else's fight: Combat).
static func pair(world, a, b) -> bool:
	return a != null and b != null and in_duel(world, a) and int(a.ai[DUEL].get("of", -1)) == b.id


## Once a game minute (Sim.step): a fight to the death settled. Nothing unless someone is in one.
static func minute(world, defs) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.ai.has(DUEL):
		return
	var d: Dictionary = pc.ai[DUEL]
	var o = world.entities.get(int(d.get("of", -1)))
	var a = world.entities.get(int(d.get("by", -1)))
	var h = o if a == pc else pc
	if o == null or a == null:
		pc.ai.erase(DUEL)
		return
	var pid := String(d.get("p", ""))
	var t := {"kind": "fight"}
	var won := false
	var yielded := false
	if not o.alive or not pc.alive:
		won = h != null and not h.alive
	elif (pc.combat.is_empty() and o.combat.is_empty()) or world.time - int(d.get("t", 0)) >= DUEL_MOST:
		yielded = true   # both out of it (one ran, or neither would close): one who ran, else the worse hurt, yields
		if String(pc.stance.get("intent", "")) == "flee":
			won = a != pc
		else:
			won = _left(defs, a) > _left(defs, h)
	else:
		return
	pc.ai.erase(DUEL)
	o.ai.erase(DUEL)
	_settle(world, defs, pid, a, h, t, won, {"yielded": 1} if yielded else {})


static func _left(defs, e) -> float:
	var s := float(e.attributes.get("strength", 10))
	return float(e.hp) / float(maxi(1, e.hp_max)) + s / 10.0


# --- villagers' own -----------------------------------------------------------------------------

static func _temper(defs, e, table: Dictionary, none: float) -> float:
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var m := 1.0
	var any := false
	for tr in table:
		if Traits.has(defs, e, tr):
			m *= float(table[tr])
			any = true
	return m if any else none


## A village's people at the day's turn: one may challenge the head (rarely, the bold and ambitious
## who think little of them); one who thinks badly of the head, or fits the village badly, may leave.
## A stale fight-to-the-death mark is cleared.
static func _npc_day(world, defs, pid: String, people: Array, head) -> void:
	var day := Clock.day(world.time)
	var best = null
	var best_w := 0.0
	for m in people:
		if m.ai.has(DUEL) and not in_duel(world, m):
			m.ai.erase(DUEL)
		if m == head or m.id == world.pc or m.in_break or not _grown(world, defs, m):
			continue
		var r := Social.opinion(world, m.id, head.id)
		var push := maxf(0.0, (LEAVE_REGARD - r) / 40.0) + maxf(0.0, (LEAVE_FIT - _fit(m)) / 0.4)
		if push > 0.0 and m.combat.is_empty():
			if _draw(world, [int(m.id), day, "leave"]) < LEAVE_RATE * push * _temper(defs, m, LEAVE_TEMPER, 1.0):
				leave(world, defs, m)
				continue
		if r >= CHALLENGE_REGARD or day - int(m.ai.get(CHALLENGED, -REST_DAYS * 2)) < REST_DAYS:
			continue
		var w := _temper(defs, m, CHALLENGE_TEMPER, 0.0) * (1.0 + maxf(0.0, -r) / 25.0)
		if w > best_w:
			best_w = w
			best = m
	if best == null or not head.alive or Places.home_id(world, best) != pid:
		return
	if _draw(world, [pid, day, "challenge"]) >= minf(CHALLENGE_MOST, CHALLENGE_RATE * best_w):
		return
	if String(test_of(world, defs, pid).kind) == "fight" and (head.id == world.pc or head.tier == 1 or best.tier == 1):
		return   # (never the player to a fight they didn't choose; one in sight waits for a day out of it)
	challenge(world, defs, best, head, false)


static func _fit(e) -> float:
	return float(e.ai.get("fit", 0)) / 100.0


const INFLUENCE_SCORE := 0.5   # the day step: a square inside the village's influence counts half (outside first)

## The day step and tier 3 (Land._ground): for a village whose covenant is against `pid`'s act (in
## season), [the zone less its squares within the bounds, [whether each lies in its influence]];
## [] when it keeps none, or no square lies outside (then the whole zone, as before).
static func kept_squares(world, defs, pid: String, proc: String, z: Array, c: int) -> Array:
	var a := act_of_process(defs, proc)
	if not a in OUTSIDE_ACTS or not world.place_ids.has(pid):
		return []
	var cid := of(world, pid)
	if cid == "" or String(LIST[cid].act) != a or not _in_season(world, defs, LIST[cid]):
		return []
	var b := bounds_rect(world, pid)
	var inf: Rect2i = Lazy.l("res://sim/systems/culture.gd").border(world, pid).grow(BOUNDS)
	var others := neighbours_kept(world, defs, pid, a)   # 0.96: a neighbour's bounds under the same covenant too
	var n: int = Lazy.l("res://sim/systems/land.gd").STRIDE
	var out := []
	var ins := []
	for it in z:
		var cell: int = it[0]
		var mid := Vector2i((cell % n) * c + c / 2, (cell / n) * c + c / 2)
		if b.has_point(mid) or others.any(func(r): return (r as Rect2i).has_point(mid)):
			continue
		out.append(it)
		ins.append(inf.has_point(mid))
	if out.is_empty():
		return []
	return [out, ins]
