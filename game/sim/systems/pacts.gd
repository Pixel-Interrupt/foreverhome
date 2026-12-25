extends RefCounted
## Pacts and fealty (0.69 "Fealty"; the designer's decisions of 2026-11-29: "Pacts: both kinds, any
## village"; "Tithe: a share of their stores, set at 5-25% when the pact is made. Each week a villager
## carries it to the protector's stores"; "Coercion: yes, with real teeth"; the second round's
## Starting, Ending and Screen). Bonds between villages, kept by their heads:
##   - PROTECTION: `a` protects `b`; `b` pays a tithe (5..25 % of its stores, a week), `a` owes it
##     defence (defend069's petitions, levies and `broke_word`/`kept_word` hold it to that);
##   - ALLIANCE: `a` and `b` stand by each other; no tithe.
## Any village, the player's or not (parity): NPC heads make pacts among themselves by their nature,
## their strength, the threat on them and their regard (`consider`), and the player's village can as
## well be the one protected. ONLY HEADS make and answer them (`Trouble.decider`): the player only
## while they head their village; a pact asked of the player's village while they head it reaches
## them as a petition (kind "pact": Petitions hands it here).
##
## Starting (all four): a head offers protection (with a tithe), an alliance, or asks for
## protection (Talk → Pacts for the player; `consider` for NPCs); a head under threat asks a strong
## neighbour (or one it has heard is strong and fair: Repute's names count in the regard and in the
## weighing); a village saved from a band (help sent to its clash, a band's people killed about it by
## another village's) offers itself out of gratitude (`thanks`); a head demands a tithe by threat
## (`demand`: coercion). Answers are weighed with no draw (`weigh`), with the reason that weighed most.
##
## The tithe (`_due`, weekly from `since`): a share of the protected village's stores (each stack,
## never seed, food only above FOOD_KEEP_DAYS a head) packed by one of its people (a move: the
## ledger unchanged) who carries it to the protector's stores: a real walk in the bubble (AI goal
## `tithe`), an hour's walk at a time away from it (`hour_away`, Tiers), and at once in a skip or if
## the carrier is out of reach of the hours (tier 3) at its time. Paid: `tithe_paid`; the standing
## moves by the rate (light builds regard, heavy resentment; coerced, more). Not carried (the carrier
## dead): `tithe_missed` {why: lost}. Withheld: `tithe_missed` + broken word, and that ends it.
##
## Coercion (`demand`): their head weighs the demander's strength (with its allies) against their
## own and their protector's; yielding makes a coerced pact; either way their head holds a grudge
## (`coerced`), word of it spreads as the demander's name (Repute's `tyrant`), and a refused NPC
## demander with the nerve comes for it (a hot grudge: Grudges acts on it).
##
## Ending (all four, `end`): either side (honestly: a little regard; while the other is under
## threat: a lot); a broken word (`broke_word`: failing to defend twice, or failing to pay) ends it
## with a grudge; revolt (`_revolt_score`: a coerced or over-taxed village, a new head, or one that
## sees its protector weakened throws it off, and with the nerve may raid it: a hot grudge); a
## stronger protector poaches a protected village with better terms (`ask` of a protected village:
## its old pact ends "poached").
##
## State (no format change: whole numbers, words and the contract's `coerced` bool; free-form
## `ai`): the homestead entity's `ai.pacts` [{id, kind, a, b, tithe, since, coerced, next_due,
## standing, broken, how, ah, bh, paid, run}] (`run`: the carrier's id while a tithe is on the road)
## and `ai.pact_n` (the next id), `ai.pact_seen` (the hour's look at the log for gratitude); a
## carrier's `ai.tithe` {p, to, x, y, at, until, g: {item: qty}}; a place entity's `ai.thanks` {p, t}
## and `ai.pact_rest` {place: until}. An older world has none of it, and nothing reads it unless a
## pact is made.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const TROUBLE := "res://sim/systems/trouble.gd"
const TRAITS := "res://sim/systems/traits.gd"
const GRUDGES := "res://sim/systems/grudges.gd"
const PROSPERITY := "res://sim/systems/prosperity.gd"
const PETITIONS := "res://sim/systems/petitions.gd"
const REPUTE := "res://sim/systems/repute.gd"
const AI := "res://sim/systems/ai.gd"
const RAIDS := "res://sim/systems/raids.gd"
const COMBAT := "res://sim/systems/combat.gd"

const KINDS := ["protection", "alliance"]
const ENDINGS := ["honest", "under_threat", "broken", "revolt", "poached"]
const ASKS := ["offer", "ask", "ally", "demand"]   # what one head asks of another (`ask`)
const TITHE_LEAST := 5
const TITHE_MOST := 25
const TITHE_FAIR := 10          # the rate at which a tithe neither builds regard nor resentment
const WEEK := 7 * Clock.DAY
const DUE_HOUR := 8             # a tithe is packed in the morning
const DEADLINE := 3 * Clock.DAY # a carrier not there by then hands it over abstractly, late
const FOOD_KEEP_DAYS := 10.0    # the tithe never takes food below this many days a head
const STANDING_MOST := 100
const ARRIVE_NEAR := 2          # tiles from a store: there
const WALK_LEAST := 10          # tiles an hour: a carrier's pace away from the eyes, however laden
const TITHE_SCORE := 0.5        # the AI goal's pull: above the day's work, below pressing needs
const YES := 1.0                # the will it takes to say yes (`weigh`)
const ASK_REST := 28 * Clock.DAY   # a no from a place stands this long (an NPC asks it nothing again)
const PROPOSE_REST := 7 * Clock.DAY   # an NPC head proposes at most once in this long
const THANKS_DAYS := 14         # a saved village is grateful this long
const THANKS_KILLS := 2         # band people killed about a village by one of another: saved
const SKIP_CONSIDER_DAYS := 28  # in a skip a head thinks about pacts this often (live: weekly)
const DEMAND_GRACE_DAYS := 7    # no tithe is demanded in a new world's first week (playtest: a fresh world's
                                # Brackenford demanded of the hermitage on day 0 and raided it that night)
## What each event does to the pact's standing (b's regard of it) and to the heads' regard.
const KEPT_STANDING := 12
const BROKEN_STANDING := 25
const BROKEN_REGARD := 20.0
const BROKEN_GRUDGE := 40.0
const END_REGARD := {"honest": 5.0, "under_threat": 30.0, "broken": 20.0, "revolt": 25.0, "poached": 10.0}
const END_GRUDGE := {"under_threat": 30.0, "broken": 40.0, "revolt": 45.0, "poached": 15.0}
const COERCED_GRUDGE := 30.0    # their head's grudge at being made to pay
const REFUSED_GRUDGE := 20.0    # ...or at being threatened
const RAID_GRUDGE := 60.0       # a grudge this hot is acted on (Grudges: act_at 50): a raid
const REVOLT_AT := 2.0
const HEARD_ASK := 0.3          # what a head must have heard of another's good name to ask them unthreatened
const REACH_TIMES := 2          # a pact's reach: this many calls for help's (Trouble help.reach)
const NONE := {}
const NO_LIST := []


# --- reading -----------------------------------------------------------------------------------

static func _home(world):
	return world.entities.get(int(world.homestead))


static func cfg(defs) -> Dictionary:
	return defs.config.trouble


## Every pact, oldest first.
static func all(world) -> Array:
	var h = _home(world)
	return h.ai.get("pacts", NO_LIST) if h != null else NO_LIST


static func by_id(world, id: int) -> Dictionary:
	for p in all(world):
		if int(p.id) == id:
			return p
	return NONE


## The pacts a place is in (as either side).
static func of(world, place_id: String) -> Array:
	var out := []
	for p in all(world):
		if String(p.a) == place_id or String(p.b) == place_id:
			out.append(p)
	return out


## The pact between two places (either way round), or {}.
static func between(world, x: String, y: String) -> Dictionary:
	for p in all(world):
		if String(p.a) == x and String(p.b) == y or String(p.a) == y and String(p.b) == x:
			return p
	return NONE


## Who protects the place ("" if nobody).
static func protector_of(world, place_id: String) -> String:
	for p in all(world):
		if String(p.kind) == "protection" and String(p.b) == place_id:
			return String(p.a)
	return ""


## The places the place protects.
static func protected_by(world, place_id: String) -> Array:
	var out := []
	for p in all(world):
		if String(p.kind) == "protection" and String(p.a) == place_id:
			out.append(String(p.b))
	return out


static func allies_of(world, place_id: String) -> Array:
	var out := []
	for p in all(world):
		if String(p.kind) == "alliance":
			if String(p.a) == place_id:
				out.append(String(p.b))
			elif String(p.b) == place_id:
				out.append(String(p.a))
	return out


## The places that owe the place defence: its protector and its allies.
static func defenders_of(world, place_id: String) -> Array:
	var out := []
	var pr := protector_of(world, place_id)
	if pr != "":
		out.append(pr)
	for x in allies_of(world, place_id):
		if not x in out:
			out.append(x)
	return out


## The other side of a pact from `place_id`.
static func other(p: Dictionary, place_id: String) -> String:
	return String(p.b) if String(p.a) == place_id else String(p.a)


## The place's head (Trouble.decider), or null.
static func head_of(world, defs, place_id: String):
	if place_id == "" or not world.place_ids.has(place_id):
		return null
	return Lazy.l(TROUBLE).decider(world, defs, place_id)


static func _head_id(world, defs, place_id: String) -> int:
	var h = head_of(world, defs, place_id)
	return int(h.id) if h != null else -1


## Whether the player heads the place.
static func player_heads(world, defs, place_id: String) -> bool:
	var h = head_of(world, defs, place_id)
	return h != null and int(h.id) == world.pc


## What a place could put up against a band forewarned (Trouble.night_strength: its fighters, walls,
## wards, its head leading).
static func strength(world, defs, place_id: String) -> float:
	if place_id == "" or not world.place_ids.has(place_id):
		return 0.0
	return Lazy.l(TROUBLE).night_strength(world, defs, place_id, true)


## A place's strength with half its defenders' (its protector and allies count, as far as they'd come).
static func strength_with(world, defs, place_id: String) -> float:
	var s := strength(world, defs, place_id)
	for d in defenders_of(world, place_id):
		s += 0.5 * strength(world, defs, d)
	return s


## Whether trouble is on the place now: a call for help standing (Trouble.ask_help's mark), or a band
## of the storyteller's camped against it or raiding (not one leaving, nor a sickness).
static func under_threat(world, place_id: String) -> bool:
	var pe = Lazy.l(TROUBLE).place_entity(world, place_id)
	if pe == null:
		return false
	var tr: Dictionary = pe.ai.get("trouble", NONE)
	if not tr.is_empty() and world.time < int(tr.get("until", 0)):
		return true
	return _bands_on(pe) > 0


static func _bands_on(pe) -> int:
	var n := 0
	for on in pe.ai.get("story", NONE).get("on", NO_LIST):
		if String(on.get("k", "")) != "outbreak" and String(on.get("stage", "")) in ["camped", "raid", "raiding"]:
			n += 1
	return n


## The threats near a place, in few words for the Realm sheet.
static func threats(world, place_id: String) -> Array:
	var out := []
	var pe = Lazy.l(TROUBLE).place_entity(world, place_id)
	if pe == null:
		return out
	var tr: Dictionary = pe.ai.get("trouble", NONE)
	if not tr.is_empty() and world.time < int(tr.get("until", 0)):
		out.append("asking for help")
	var bands := _bands_on(pe)
	if bands > 0:
		out.append("a band camped" if bands == 1 else "%d bands camped" % bands)
	var foes: int = pe.ai.get("story", NONE).get("foes", NO_LIST).size()
	if foes > 0:
		out.append("a band sworn to come back" if foes == 1 else "%d bands sworn to come back" % foes)
	return out


static func _dist(world, x: String, y: String) -> int:
	var cx: Vector2i = Places.area(world, x).get_center()
	var cy: Vector2i = Places.area(world, y).get_center()
	return absi(cx.x - cy.x) + absi(cy.y - cx.y)


## How far a pact's reach runs: twice a call for help's (Trouble's help reach). A head thinks of pacts
## with the villages this near (`consider`); the player may make one with any village, and a far one
## weighs against it (`weigh`'s "far").
static func reach(defs) -> int:
	return REACH_TIMES * int(cfg(defs).help.reach)


static func in_reach(world, defs, x: String, y: String) -> bool:
	return _dist(world, x, y) <= reach(defs)


static func _lived(world, place_id: String) -> bool:
	if place_id == "" or not world.place_ids.has(place_id) or Places.is_group_home(place_id):
		return false
	for m in Places.members(world, place_id):
		if m.kind == "person" and m.alive and not m.ai.has("trader") and not m.ai.has("undead"):
			return true
	return false


# --- making and ending ---------------------------------------------------------------------------

static func _list(world) -> Array:
	var h = _home(world)
	if not h.ai.has("pacts"):
		h.ai["pacts"] = []
	return h.ai.pacts


## Why a pact of `kind` between `a` and `b` can't be made ("" if it can).
static func refusal(world, defs, kind: String, a: String, b: String, tithe: int) -> String:
	if _home(world) == null:
		return "There's nowhere to keep it."
	if not kind in KINDS:
		return "Not a kind of pact."
	if a == b or not _lived(world, a) or not _lived(world, b):
		return "Both sides must be villages with people."
	if kind == "protection" and (tithe < TITHE_LEAST or tithe > TITHE_MOST):
		return "A tithe is %d to %d in the hundred." % [TITHE_LEAST, TITHE_MOST]
	var was := between(world, a, b)
	if not was.is_empty():
		if String(was.kind) == kind and String(was.a) == a:
			return "There is a pact already."
		if String(was.kind) == "protection" and String(was.a) == b:
			return "%s protects %s." % [Places.label(world, b), _mid(world, a)]
	if kind == "protection" and protector_of(world, a) == b:
		return "%s protects %s." % [Places.label(world, b), _mid(world, a)]
	return ""


## The contract's `make`: a pact of `kind` (a protects b, or a and b allies) at `tithe` percent,
## `coerced` if b was made to; `how` is how it came about (offered, asked, grateful, demanded,
## poached...). Ends what it replaces: b's old protector (poached), an alliance between them become a
## protection. Returns the pact, or {} if it can't be made.
static func make(world, defs, kind: String, a: String, b: String, tithe: int, coerced: bool, how: String) -> Dictionary:
	if kind == "alliance":
		tithe = 0
	if refusal(world, defs, kind, a, b, tithe) != "":
		return NONE
	var was := between(world, a, b)
	if not was.is_empty():
		_drop(world, defs, was)   # (an alliance become a protection, or the other way: one pact between two places)
	if kind == "protection":
		var old := protector_of(world, b)
		if old != "" and old != a:
			end(world, defs, between(world, old, b), "poached", b)
	var h = _home(world)
	var id := int(h.ai.get("pact_n", 1))
	h.ai["pact_n"] = id + 1
	var p := {"id": id, "kind": kind, "a": a, "b": b, "tithe": tithe, "since": world.time, "coerced": coerced,
			"next_due": _first_due(world.time) if kind == "protection" else 0, "standing": -20 if coerced else 0, "broken": 0,
			"how": how, "ah": _head_id(world, defs, a), "bh": _head_id(world, defs, b), "paid": 0}
	_list(world).append(p)
	world.record("pact_made", _who(world, defs, a, b), {"pact": id, "kind": kind, "a": a, "b": b, "tithe": tithe,
			"coerced": 1 if coerced else 0, "how": how}, _mine(world, a) or _mine(world, b))
	if coerced:
		var ah = head_of(world, defs, a)
		var bh = head_of(world, defs, b)
		Lazy.l(GRUDGES).hold(world, defs, bh, ah, "coerced", COERCED_GRUDGE)
		for m in Places.members(world, b):   # the whole village resents it a little
			if m.kind == "person" and m.alive and ah != null and m != ah:
				Social.shift(world, m.id, ah.id, -6.0)
	return p


## A week from the morning after it was made, at DUE_HOUR.
static func _first_due(t: int) -> int:
	return (Clock.day(t) + 7) * Clock.DAY + DUE_HOUR * Clock.HOUR


static func _drop(world, defs, p: Dictionary) -> void:
	var l := _list(world)
	l.erase(p)
	var run = world.entities.get(int(p.get("run", -1)))
	if run != null and run.ai.has("tithe"):
		_carry_home(world, defs, run)
	if l.is_empty():
		_home(world).ai.erase("pacts")


## The contract's `end`. `why`: honest, under_threat, broken, revolt or poached; `by_place` the side
## that ended it ("" when it simply ends: a broken word, or a village emptied).
static func end(world, defs, p: Dictionary, why: String, by_place := "") -> void:
	if p.is_empty() or not all(world).has(p):
		return
	if not why in ENDINGS:
		why = "honest"
	_drop(world, defs, p)
	var a := String(p.a)
	var b := String(p.b)
	var ender := by_place if by_place != "" else ""
	var wronged := other(p, ender) if ender != "" else ""
	world.record("pact_ended", _who(world, defs, ender if ender != "" else a, wronged if wronged != "" else b),
			{"pact": int(p.id), "kind": String(p.kind), "a": a, "b": b, "why": why, "by": ender, "tithe": int(p.get("tithe", 0))},
			_mine(world, a) or _mine(world, b))
	if ender == "":
		return
	var eh = head_of(world, defs, ender)
	var wh = head_of(world, defs, wronged)
	if eh == null or wh == null:
		return
	Social.shift(world, wh.id, eh.id, -float(END_REGARD.get(why, 5.0)))
	if END_GRUDGE.has(why):
		Lazy.l(GRUDGES).hold(world, defs, wh, eh, "thrown_off" if why == "revolt" else ("poached" if why == "poached" else "broke_word"), float(END_GRUDGE[why]))


## The contract's `broke_word`: `by_place` failed the pact (`why`: "tithe" (withheld or refused: the
## pact ends at once), "defend" (no help came when called), "levy" (fighters refused), or anything
## else defend069 names). Two broken words end it; a tithe withheld ends it at once. The wronged
## head thinks less of the breaker's and holds it against them; word of it gets about (Repute's
## `faithless`, from `word_broken`).
static func broke_word(world, defs, p: Dictionary, by_place: String, why: String) -> void:
	if p.is_empty() or not all(world).has(p):
		return
	p["broken"] = int(p.get("broken", 0)) + 1
	var wronged := other(p, by_place)
	if by_place == String(p.a) or String(p.kind) == "alliance":
		_stand(p, -BROKEN_STANDING)
	var bh = head_of(world, defs, by_place)
	var wh = head_of(world, defs, wronged)
	world.record("word_broken", ([bh.id] if bh != null else []) + ([wh.id] if wh != null else []),
			{"pact": int(p.id), "by": by_place, "to": wronged, "why": why, "n": int(p.broken), "bh": int(bh.id) if bh != null else -1,
			"wh": int(wh.id) if wh != null else -1}, _mine(world, by_place) or _mine(world, wronged))
	if bh != null and wh != null:
		Social.shift(world, wh.id, bh.id, -BROKEN_REGARD)
	if why == "tithe" or int(p.broken) >= 2:
		end(world, defs, p, "broken")
		if bh != null and wh != null:
			Lazy.l(GRUDGES).hold(world, defs, wh, bh, "broke_word", BROKEN_GRUDGE)


## The contract's `kept_word`: `by_place` kept the pact (came when called, sent its levy).
static func kept_word(world, defs, p: Dictionary, by_place: String) -> void:
	if p.is_empty() or not all(world).has(p):
		return
	var to := other(p, by_place)
	if by_place == String(p.a) or String(p.kind) == "alliance":
		_stand(p, KEPT_STANDING)
	var kh = head_of(world, defs, by_place)
	var th = head_of(world, defs, to)
	if kh != null and th != null:
		Social.shift(world, th.id, kh.id, 8.0)
	world.record("word_kept", ([kh.id] if kh != null else []) + ([th.id] if th != null else []),
			{"pact": int(p.id), "by": by_place, "to": to, "kind": String(p.kind), "kh": int(kh.id) if kh != null else -1,
			"th": int(th.id) if th != null else -1}, _mine(world, by_place) or _mine(world, to))


static func _stand(p: Dictionary, by: int) -> void:
	p["standing"] = clampi(int(p.get("standing", 0)) + by, -STANDING_MOST, STANDING_MOST)


static func _who(world, defs, x: String, y: String) -> Array:
	var out := []
	for pid in [x, y]:
		var h = head_of(world, defs, pid) if pid != "" else null
		if h != null and not int(h.id) in out:
			out.append(int(h.id))
	return out


static func _mine(world, place_id: String) -> bool:
	var pc = world.pc_entity()
	return pc != null and place_id != "" and Places.home_id(world, pc) == place_id


# --- asking and answering ---------------------------------------------------------------------

## What `what` asks, in the pact it would make: [kind, protector, protected] for asker `from` and
## asked `to` ("ask": they protect us; "offer" and "demand": we protect them; "ally").
static func shape(what: String, from: String, to: String) -> Array:
	match what:
		"ask":
			return ["protection", to, from]
		"ally":
			return ["alliance", from, to]
	return ["protection", from, to]


## Why the head `who` can't ask `what` of `to` now ("" if they can).
static func ask_refusal(world, defs, who, what: String, to: String, tithe: int) -> String:
	if who == null or not who.alive:
		return "Nobody to ask."
	var from := Places.home_id(world, who)
	if not what in ASKS:
		return "Not something a head can ask."
	if from == "" or Places.is_group_home(from) or head_of(world, defs, from) != who:
		return "Only the head of a village can make pacts for it."
	if to == "" or to == from or not _lived(world, to):
		return "That isn't a village."
	if head_of(world, defs, to) == null:
		return "Nobody heads %s." % _mid(world, to)
	var cw = Lazy.l("res://sim/systems/culture.gd")   # 0.78: a quarter's pacts are made by the village that took it in
	if cw.quarter_of(world, to) != "":
		return "%s is a quarter of %s now: ask its head." % [Places.label(world, to), Places.label(world, cw.quarter_of(world, to))]
	if what == "demand" and world.time < DEMAND_GRACE_DAYS * Clock.DAY:
		return "Too soon: nobody makes demands of their neighbours in their first week."
	var sh := shape(what, from, to)
	if String(sh[0]) == "protection" and (tithe < TITHE_LEAST or tithe > TITHE_MOST):
		return "A tithe is %d to %d in the hundred." % [TITHE_LEAST, TITHE_MOST]
	var was := between(world, from, to)
	if not was.is_empty() and String(was.kind) == String(sh[0]) and String(was.a) == String(sh[1]):
		return "There is a pact already."
	var r := refusal(world, defs, String(sh[0]), String(sh[1]), String(sh[2]), tithe if String(sh[0]) == "protection" else 0)
	if r != "" and r != "There is a pact already.":
		return r
	return ""


## The answer `to`'s head gives `from`'s to `what` at `tithe`: {yes, why, score, k}. No draw: the
## same world gives the same answer. The reason is the part that weighed most on the side they came
## down on.
static func weigh(world, defs, from: String, to: String, what: String, tithe: int) -> Dictionary:
	var ah = head_of(world, defs, from)
	var th = head_of(world, defs, to)
	var f := {}
	var regard: float = Social.opinion(world, th.id, ah.id) if th != null and ah != null and th.id != world.pc else 0.0
	f["regard"] = regard / 25.0
	var s_from := strength_with(world, defs, from) if what in ["demand", "dues"] else strength(world, defs, from)
	var s_to := strength_with(world, defs, to) if what in ["demand", "dues"] else strength(world, defs, to)
	var nat := 0.0
	var traits := {}
	if th != null:
		for t in ["bold", "timid", "caring", "ambitious", "steady", "lazy"]:
			if Lazy.l(TRAITS).has(defs, th, t):
				traits[t] = true
	var name := _name_of(world, defs, th, ah)
	if name != 0.0:
		f["name"] = name
	if (what == "offer" or what == "demand" or what == "dues") and th != null and ah != null:   # 0.77: they've heard you razed a village (systems/burning.gd)
		var dread: float = Lazy.l("res://sim/systems/burning.gd").dread(world, th, ah.id)
		if dread > 0.0:
			f["dread"] = 1.5 * dread
	match what:
		"offer":   # they protect us: worth it if they are strong, we're in danger, and the tithe is light
			var ratio := s_from / maxf(0.5, s_to)
			f["strength"] = log(maxf(0.05, ratio))
			if under_threat(world, to):
				f["threat"] = 1.5
			nat = (0.8 if traits.has("timid") else 0.0) + (0.2 if traits.has("caring") else 0.0) - (0.8 if traits.has("bold") else 0.0) - (0.6 if traits.has("ambitious") else 0.0)
			f["tithe"] = -float(tithe - TITHE_FAIR) / 5.0   # (a fair tithe weighs nothing; a light one for, a heavy one against)
			var old := protector_of(world, to)
			if old != "" and old != from:   # a protector already: poaching takes better terms, a stronger arm, or a sour old pact
				var op := between(world, old, to)
				f["loyal"] = -1.0 - maxf(0.0, float(op.get("standing", 0))) / 25.0
				f["terms"] = float(int(op.get("tithe", tithe)) - tithe) / 5.0 + 0.8 * log(maxf(0.05, s_from / maxf(0.5, strength(world, defs, old)))) \
						+ maxf(0.0, -float(op.get("standing", 0))) / 25.0
		"ask":   # we'd protect them: worth it for the tithe if we're the stronger and think well of them
			var ratio := s_to / maxf(0.5, s_from)
			f["strength"] = 0.8 * log(maxf(0.05, ratio))
			f["tithe"] = float(tithe) / 10.0
			nat = (0.6 if traits.has("ambitious") else 0.0) + (0.6 if traits.has("caring") else 0.0) + (0.3 if traits.has("bold") else 0.0) \
					- (0.8 if traits.has("timid") else 0.0) - (0.3 if traits.has("lazy") else 0.0)
			var load := protected_by(world, to).size()
			if load > 0:
				f["burden"] = -0.5 * load
		"ally":
			var ratio := s_from / maxf(0.5, s_to)
			f["regard"] = regard / 20.0
			f["strength"] = -0.6 * absf(log(maxf(0.05, ratio)))
			if under_threat(world, to):
				f["threat"] = 0.8
			nat = (0.5 if traits.has("caring") else 0.0) + (0.3 if traits.has("steady") else 0.0) + (0.3 if traits.has("timid") else 0.0)
		"demand", "dues":   # yield to a threat: only to one much the stronger (0.85 dues: once, so less pride in it)
			var ratio := s_from / maxf(0.5, s_to)
			f["strength"] = 1.5 * log(maxf(0.05, ratio))
			f["pride"] = -0.8 if what == "demand" else -0.4
			f["regard"] = regard / 50.0
			f["tithe"] = -float(tithe - TITHE_LEAST) / 8.0
			nat = (1.0 if traits.has("timid") else 0.0) - (1.2 if traits.has("bold") else 0.0) - (0.4 if traits.has("ambitious") else 0.0)
	if nat != 0.0:
		f["nature"] = nat
	if not what in ["demand", "dues"] and Lazy.l("res://sim/systems/gods.gd").shared(th, ah):   # 0.81: heads of one god lean toward agreeing
		f["faith"] = float(Lazy.l("res://sim/systems/gods.gd").cfg(defs).get("pact_lean", 0.0))
	var far := float(_dist(world, from, to)) / float(maxi(1, reach(defs)))
	if far > 0.5:   # (a village far off is little use to stand by, or to stand by you)
		f["far"] = -minf(2.0, far - 0.5)
	if Lazy.l("res://sim/systems/culture.gd").in_reach(world, from, to):   # 0.78: neighbours within one another's border lean toward terms
		f["border"] = Lazy.l("res://sim/systems/culture.gd").PACT_LEAN
	var pe = Lazy.l(TROUBLE).place_entity(world, to)
	var th_ = pe.ai.get("thanks", NONE) if pe != null else NONE
	if what in ["offer", "ally"] and not th_.is_empty() and String(th_.get("p", "")) == from and world.time - int(th_.get("t", 0)) <= THANKS_DAYS * Clock.DAY:
		f["grateful"] = 1.5
	var score := 0.0
	for k in f:
		score += float(f[k])
	var bar := 0.0 if what in ["demand", "dues"] else YES
	var yes := score >= bar
	var best := ""
	var bv := 0.0
	for k in f:
		var v := float(f[k])
		if (yes and v > bv) or (not yes and v < bv):
			bv = v
			best = k
	return {"yes": yes, "score": score, "k": best, "why": _why_words(what, best, yes, traits)}


## Repute: what `listener` has heard of `of` that bears on a pact (a protector, a breaker of bands,
## true to their word; a tyrant, faithless).
static func _name_of(world, defs, listener, of) -> float:
	if listener == null or of == null or listener.id == world.pc:
		return 0.0
	var R = Lazy.l(REPUTE)
	var v := 0.0
	for k in ["protector", "band_breaker", "true_to_word"]:
		v += 0.5 * minf(1.0, R.heard_as(world, listener, of.id, k) / 25.0)
	for k in ["tyrant", "faithless"]:
		v -= 1.0 * minf(1.0, R.heard_as(world, listener, of.id, k) / 30.0)
	return v


static func _why_words(what: String, k: String, yes: bool, traits: Dictionary) -> String:
	match k:
		"regard":
			return "they think well of you" if yes else "they don't think enough of you"
		"strength":
			if what == "demand" or what == "dues":
				return "you're too strong to refuse" if yes else "they don't fear you"
			if what == "ask":
				return "they're the stronger" if yes else "they aren't strong enough to take you on"
			if what == "ally":
				return "you're well matched" if yes else "you're too unequal"
			return "you're strong" if yes else "you aren't strong enough to be worth it"
		"threat":
			return "they're in danger"
		"tithe":
			if what == "ask":
				return "the tithe is worth it" if yes else "the tithe isn't worth it"
			return "the tithe is light" if yes else "the tithe is too heavy"
		"nature":
			if yes:
				return "timid" if traits.has("timid") else ("caring" if traits.has("caring") else ("ambitious" if traits.has("ambitious") else "it suits them"))
			return "too proud" if traits.has("bold") or traits.has("ambitious") else ("too timid" if traits.has("timid") else "not their way")
		"name":
			return "they've heard you keep faith" if yes else "they've heard ill of you"
		"grateful":
			return "you saved them"
		"faith":
			return "you follow the same god" if yes else "you follow the same god, but it wasn't enough"
		"dread":
			return "they've heard what you did to a village"
		"loyal":
			return "they keep faith with their protector"
		"terms":
			return "better terms"
		"burden":
			return "they protect enough already"
		"pride":
			return "too proud"
		"far":
			return "you're too far off"
		"border":
			return "your border reaches theirs"
	return "yes" if yes else "no"


# --- a reeve (0.85) -----------------------------------------------------------------------------

## 0.85 (playtest: "'a reeve from Hearthfold' I never got an option to send a reeve, give village
## leaders that option"): a strong place's reeve asks a village's dues, once (Story's `tribute`: a
## far place's, of the player's village). Now the head of a village on the map may send one too, to
## another village's head: dues of REEVE_SHARE of its stores' worth (Story's own share and least),
## weighed by their head as a demand is (`weigh` "dues": strength against strength, less pride in
## it, no draw). Paid: the goods move store to store (`Story._hand_over`'s plan, coin first: a move,
## the ledger unchanged) into the sender's stores, event `reeve_paid`, and their head thinks a
## little less of the sender. Refused: `reeve_refused`, their head holds a grudge (REFUSED_GRUDGE)
## and the sender may take it up as they please. One reeve to a village in REEVE_REST.
## Ties and cost: Pacts' weigh, refusal and rest, Story's goods and share, Grudges; one command, no
## new state but `ai.reeve` {place: time} on the sender's place entity. Nothing runs unless sent.
const REEVE_REST := 28 * Clock.DAY
const REEVE_REGARD := 4.0

static func dues_of(world, defs, to: String) -> int:
	var St = Lazy.l("res://sim/systems/story.gd")
	return maxi(St.TRIBUTE_LEAST, roundi(Lazy.l(TROUBLE).store_goods(world, defs, to) * St.TRIBUTE_SHARE))


## Why the head `who` can't send a reeve to `to` now ("" if they can).
static func reeve_refusal(world, defs, who, to: String) -> String:
	if who == null or not who.alive:
		return "Nobody to send."
	var from := Places.home_id(world, who)
	if from == "" or Places.is_group_home(from) or head_of(world, defs, from) != who:
		return "Only the head of a village sends a reeve."
	if to == "" or to == from or not _lived(world, to):
		return "That isn't a village."
	if head_of(world, defs, to) == null:
		return "Nobody heads %s to ask." % _mid(world, to)
	var cw = Lazy.l("res://sim/systems/culture.gd")
	if cw.quarter_of(world, to) != "":
		return "%s is a quarter of %s now." % [Places.label(world, to), Places.label(world, cw.quarter_of(world, to))]
	if world.time < DEMAND_GRACE_DAYS * Clock.DAY:
		return "Too soon: nobody asks dues of their neighbours in their first week."
	if not in_reach(world, defs, from, to):
		return "%s is too far off to send to." % Places.label(world, to)
	var pe = Lazy.l(TROUBLE).place_entity(world, from)
	if pe != null and world.time - int(pe.ai.get("reeve", NONE).get(to, -REEVE_REST)) < REEVE_REST:
		return "Your reeve was there lately: not again this month."
	if Lazy.l("res://sim/systems/story.gd").goods_for(world, defs, Places.area(world, to), dues_of(world, defs, to)).is_empty():
		return "%s hasn't the goods to pay dues." % Places.label(world, to)
	return ""


## Sends the reeve; the answer comes back at once (an NPC head's, as `ask`). "" or why not.
static func send_reeve(world, defs, who, to: String) -> String:
	var why := reeve_refusal(world, defs, who, to)
	if why != "":
		return why
	var from := Places.home_id(world, who)
	var th = head_of(world, defs, to)
	var pe = Lazy.l(TROUBLE).place_entity(world, from)
	if pe != null:
		var r: Dictionary = pe.ai.get("reeve", {})
		for k in r.keys():   # (forget the long past: the list stays short)
			if world.time - int(r[k]) >= REEVE_REST:
				r.erase(k)
		r[to] = world.time
		pe.ai["reeve"] = r
	var want := dues_of(world, defs, to)
	var w := weigh(world, defs, from, to, "dues", TITHE_LEAST)
	if th.id == world.pc:
		w = {"yes": false, "why": "", "k": ""}   # (never: the player doesn't head two villages)
	var got := {}
	if bool(w.yes):
		got = _pay_dues(world, defs, to, from, want)
	var yes: bool = not got.is_empty()
	world.record("reeve_paid" if yes else "reeve_refused", [who.id, th.id], {"from": from, "to": to, "want": want, "goods": got, "why": String(w.why), "ah": int(who.id), "th": int(th.id)},
			_mine(world, from) or _mine(world, to))
	if yes:
		Social.shift(world, th.id, who.id, -REEVE_REGARD)
	else:
		Lazy.l(GRUDGES).hold(world, defs, th, who, "coerced", REFUSED_GRUDGE)
	return ""


## The dues out of `to`'s stores into `from`'s (a move: coin first, then food, then the rest).
static func _pay_dues(world, defs, to: String, from: String, want: int) -> Dictionary:
	var St = Lazy.l("res://sim/systems/story.gd")
	var plan: Array = St.goods_for(world, defs, Places.area(world, to), want)
	var out := {}
	if plan.is_empty():
		return out
	var area := Places.area(world, from)
	for row in plan:
		var item := String(row[1])
		var got := Inventory.take(row[0].storage, item, int(row[2]))
		var into = Places.store_for(world, defs, null, area, item)
		if into == null:
			into = Places.fullest_store(world, defs, area)
		if into == null:
			Inventory.give(row[0].storage, item, got)   # (nowhere to put it: left where it was)
			continue
		Inventory.give(into.storage, item, got)
		out[item] = int(out.get(item, 0)) + int(got.qty)
	return out


## A head asks another village's head (the `pact` command, the player's and NPCs' alike). The
## answer: an NPC head's at once (`weigh`): event `pact_answered` {do, yes, why}, and the pact made on
## a yes; the player's (while they head `to`) a petition. "" or why not.
static func ask(world, defs, who, what: String, to: String, tithe: int) -> String:
	var why := ask_refusal(world, defs, who, what, to, tithe)
	if why != "":
		return why
	var from := Places.home_id(world, who)
	var th = head_of(world, defs, to)
	_rest(world, from, to)
	if th.id == world.pc:
		var P = Lazy.l(PETITIONS)
		if not P.pending(world).is_empty():
			return "%s is waiting on another answer." % th.name
		var fpe = Lazy.l(TROUBLE).place_entity(world, from)
		var thanks: bool = fpe != null and String(fpe.ai.get("thanks", NONE).get("p", "")) == to
		P.arrive(world, defs, {"kind": "pact", "k": what, "from": who.id, "nm": who.name, "place": to, "other": from, "tithe": tithe,
				"far_name": Places.label(world, from), "why": "grateful" if thanks else ""})
		return ""
	var w := weigh(world, defs, from, to, what, tithe)
	world.record("pact_answered", [who.id, th.id], {"do": what, "yes": 1 if bool(w.yes) else 0, "why": String(w.why), "from": from, "to": to, "tithe": tithe,
			"ah": int(who.id), "th": int(th.id)},
			_mine(world, from) or _mine(world, to))
	_answered(world, defs, from, to, what, tithe, bool(w.yes))
	return ""


## What comes of an answer (an NPC's, or the player's to a petition).
static func _answered(world, defs, from: String, to: String, what: String, tithe: int, yes: bool) -> void:
	var ah = head_of(world, defs, from)
	var th = head_of(world, defs, to)
	# (word of a demand, yielded to or not, goes round as the demander's name: Repute's `tyrant`, from
	# the `pact_answered` event, as word of a broken pact is `faithless` and a kept one `true_to_word`)
	if yes:
		var sh := shape(what, from, to)
		var how: String = {"offer": "offered", "ask": "asked", "ally": "allied", "demand": "demanded"}.get(what, what)
		var pe = Lazy.l(TROUBLE).place_entity(world, to if what != "ask" else from)
		var th_ = pe.ai.get("thanks", NONE) if pe != null else NONE
		if not th_.is_empty() and String(th_.get("p", "")) == (from if what != "ask" else to):
			how = "grateful"
			pe.ai.erase("thanks")
		if what == "offer" and protector_of(world, to) != "" and protector_of(world, to) != from:
			how = "poached"
		make(world, defs, String(sh[0]), String(sh[1]), String(sh[2]), tithe, what == "demand", how)
		return
	if what == "demand" and th != null and ah != null:
		Lazy.l(GRUDGES).hold(world, defs, th, ah, "coerced", REFUSED_GRUDGE)
		# A refused demander with the nerve, and the strength, comes for it (a hot grudge: Grudges.day acts on it)
		if ah.id != world.pc and (Lazy.l(TRAITS).has(defs, ah, "bold") or Lazy.l(TRAITS).has(defs, ah, "ambitious")) \
				and strength(world, defs, from) >= 1.5 * strength_with(world, defs, to):
			Lazy.l(GRUDGES).hold(world, defs, ah, th, "refused", RAID_GRUDGE)


static func _rest(world, from: String, to: String) -> void:
	var pe = Lazy.l(TROUBLE).place_entity(world, from)
	if pe == null:
		return
	var r: Dictionary = pe.ai.get("pact_rest", {}).duplicate()
	for k in r.keys():
		if int(r[k]) <= world.time:
			r.erase(k)
	r[to] = world.time + ASK_REST
	r["_"] = world.time + PROPOSE_REST
	pe.ai["pact_rest"] = r


static func _resting(world, from: String, to: String) -> bool:
	var pe = Lazy.l(TROUBLE).place_entity(world, from)
	if pe == null:
		return true
	var r: Dictionary = pe.ai.get("pact_rest", NONE)
	return world.time < int(r.get(to, 0))


## The head ends a pact their village is in (the `pact` command's `end`): honestly, or while the other
## is under threat (that costs more); the protected side of a coerced pact throws it off (a revolt).
static func end_by(world, defs, who, pact_id: int) -> String:
	var p := by_id(world, pact_id)
	if p.is_empty():
		return "There's no such pact."
	var home := Places.home_id(world, who)
	if home != String(p.a) and home != String(p.b):
		return "That pact isn't your village's."
	if head_of(world, defs, home) != who:
		return "Only the head of %s can end it." % _mid(world, home)
	var oth := other(p, home)
	var why := "honest"
	if String(p.kind) == "protection" and home == String(p.b) and bool(p.get("coerced", false)):
		why = "revolt"
	elif under_threat(world, oth):
		why = "under_threat"
	end(world, defs, p, why, home)
	return ""


# --- the petition (the player heads the asked village) ---------------------------------------------

static func owns(kind: String) -> bool:
	return kind == "pact"


## A place's name mid-sentence ("the hermitage").
static func _mid(world, id: String) -> String:
	var l := Places.label(world, id)
	return ("the " + l.substr(4)) if l.begins_with("The ") else l


static func options(world, defs, p: Dictionary) -> Array:
	var what := String(p.get("k", ""))
	var from := String(p.get("other", ""))
	var t := int(p.get("tithe", 0))
	var nm := _mid(world, from)
	var Nm := Places.label(world, from)   # (a sentence's start)
	var ok := _lived(world, from)
	var out := []
	match what:
		"ask":
			out.append({"id": "accept", "label": "Take them under your protection", "can": ok,
					"sub": "%s pays %d%% of its stores each week; you owe it defence when it's attacked." % [Nm, t]})
		"offer":
			var old := protector_of(world, String(p.get("place", "")))
			out.append({"id": "accept", "label": "Come under their protection", "can": ok,
					"sub": ("%s defends you; you pay %d%% of the stores each week.%s" % [Nm, t, (" %s's protection ends." % Places.label(world, old)) if old != "" and old != from else ""])})
		"ally":
			out.append({"id": "accept", "label": "Make the alliance", "can": ok, "sub": "Each stands by the other when attacked. No tithe."})
		"demand":
			out.append({"id": "accept", "label": "Pay the tithe", "can": ok, "sub": "%d%% of the stores each week to %s, made to. Nobody will think the better of it." % [t, nm]})
	out.append({"id": "refuse", "label": "Refuse", "can": true, "sub": ("They'll hold it against you, and may come for it." if what == "demand" else "%s will think a little less of you." % Nm)})
	return out


static func words(world, defs, p: Dictionary) -> String:
	var nm := String(p.get("nm", "Someone"))
	var from := _mid(world, String(p.get("other", "")))
	var t := int(p.get("tithe", 0))
	match String(p.get("k", "")):
		"ask":
			if String(p.get("why", "")) == "grateful":
				return "%s of %s comes in thanks for what you did for them: take %s under your protection, for %d%% of its stores a week?" % [nm, from, from, t]
			return "%s, who heads %s, asks for your protection: %d%% of its stores a week, if you'll defend it." % [nm, from, t]
		"offer":
			return "%s, who heads %s, offers your village its protection, for %d%% of your stores a week." % [nm, from, t]
		"ally":
			if String(p.get("why", "")) == "grateful":
				return "%s of %s comes in thanks for what you did for them: an alliance, each to stand by the other?" % [nm, from]
			return "%s, who heads %s, offers an alliance: each to stand by the other." % [nm, from]
		"demand":
			return "%s, who heads %s, demands %d%% of your stores each week, or else." % [nm, from, t]
	return "%s asks something of you." % nm


## The player's answer to the petition (Petitions.answer, or its lapse: a refusal).
static func answered(world, defs, p: Dictionary, choice: String) -> void:
	var from := String(p.get("other", ""))
	var to := String(p.get("place", ""))
	var what := String(p.get("k", ""))
	var yes := choice == "accept"
	var ah = head_of(world, defs, from)
	world.record("pact_answered", ([int(ah.id)] if ah != null else []) + [world.pc], {"do": what, "yes": 1 if yes else 0,
			"why": "" if yes else ("left unanswered" if choice == "lapse" else "refused"), "from": from, "to": to, "tithe": int(p.get("tithe", 0)),
			"ah": int(ah.id) if ah != null else -1, "th": world.pc}, true)
	if not yes and ah != null and what != "demand":
		Social.shift(world, ah.id, world.pc, -4.0)
	if _lived(world, from) and _lived(world, to):
		_answered(world, defs, from, to, what, int(p.get("tithe", 0)), yes)


# --- the tithe ---------------------------------------------------------------------------------

## The goods a week's tithe takes from `b`'s stores at `pct`: [[store, item, qty]] (each stack's share,
## never seed, food only above FOOD_KEEP_DAYS a head).
static func tithe_plan(world, defs, b: String, pct: int) -> Array:
	var out := []
	var per: float = Lazy.l(RAIDS).per_day_food(defs)
	var fd: Dictionary = Places.food_days(world, defs, b, per)
	var spare_food := maxf(0.0, float(fd.food) - FOOD_KEEP_DAYS * per * maxi(1, int(fd.people)))
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	var share := float(pct) / 100.0
	for st in Places.stores(world, defs, Places.area(world, b)):
		for sk in st.storage:
			var item := String(sk.item)
			var d: Dictionary = defs.get_def("items", item)
			if "seed" in d.get("tags", []) or item.ends_with("_seed") or int(sk.qty) <= 0:
				continue
			var n := floori(float(sk.qty) * share)
			var food := float(nut.get(item, 0.0))
			if food > 0.0 and n > 0:
				n = mini(n, floori(spare_food / food))
				spare_food -= n * food
			if n > 0:
				out.append([st, item, n])
	return out


static func _worth(defs, goods: Dictionary) -> int:
	var w := 0.0
	var P = Lazy.l(PROSPERITY)
	for item in goods:
		w += P.worth(defs, item) * int(goods[item])
	return roundi(w)


## Who of `b` carries its tithe: grown, able, home and free; not the head while another can; the
## strongest first (ties by id). Null if nobody.
static func carrier_for(world, defs, b: String):
	var head = head_of(world, defs, b)
	var best = null
	var bk := -1.0
	for m in Places.members(world, b):
		if m.kind != "person" or not m.alive or m.id == world.pc or m.in_break or m.hostile or m.pos == null:
			continue
		if m.ai.has("trader") or m.ai.has("undead") or m.ai.has("raid") or m.ai.has("sally") or m.ai.has("follow") or m.ai.has("abroad") or m.ai.has("tithe"):
			continue
		if not Lazy.l(TROUBLE)._grown(world, defs, m) or not m.combat.is_empty():
			continue
		var k := float(m.attributes.get("strength", 10)) - (100.0 if m == head else 0.0)
		if best == null or k > bk:
			best = m
			bk = k
	return best


## Where a tithe is set down: beside the protector's fullest store (else the middle of its land).
static func drop_at(world, defs, a: String) -> Vector2i:
	var area := Places.area(world, a)
	var st = Places.fullest_store(world, defs, area)
	if st != null:
		return Vector2i(int(st.pos[0]), int(st.pos[1]))
	return area.get_center()


## A tithe falls due: packed and sent (live), or paid at once (`now`: a skip, or nobody to walk it).
static func _due(world, defs, p: Dictionary, now := false) -> void:
	p["next_due"] = int(p.next_due) + WEEK
	if int(p.get("run", -1)) >= 0:
		return   # (last week's still on the road: this week's waits for it)
	var a := String(p.a)
	var b := String(p.b)
	var plan := tithe_plan(world, defs, b, int(p.tithe))
	if plan.is_empty():   # a share of nothing is nothing: paid, and said so
		_paid(world, defs, p, {}, null)
		return
	var c = null if now else carrier_for(world, defs, b)
	var goods := {}
	if c == null:   # (a skip, or nobody fit to walk it: their stores to the protector's, as a caravan's dealings are settled)
		for row in plan:
			var got := Inventory.take(row[0].storage, String(row[1]), int(row[2]))
			_into_stores(world, defs, a, String(row[1]), got)
			goods[String(row[1])] = int(goods.get(String(row[1]), 0)) + int(got.qty)
		_paid(world, defs, p, goods, null)
		return
	for row in plan:
		var got := Inventory.take(row[0].storage, String(row[1]), int(row[2]))
		Inventory.give(c.inventory, String(row[1]), got)
		goods[String(row[1])] = int(goods.get(String(row[1]), 0)) + int(got.qty)
	var to := drop_at(world, defs, a)
	var hours := maxi(1, ceili(float(absi(to.x - c.pos.x) + absi(to.y - c.pos.y)) / float(maxi(WALK_LEAST, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, c)))))
	c.ai["tithe"] = {"p": int(p.id), "to": a, "x": to.x, "y": to.y, "at": world.time + (hours + 2) * Clock.HOUR, "until": world.time + DEADLINE, "g": goods}
	p["run"] = c.id
	world.record("tithe_sent", [c.id], {"pact": int(p.id), "from": b, "to": a, "worth": _worth(defs, goods)}, _mine(world, a) or _mine(world, b))


## Goods into the protector's stores: the first that takes them with room, else the first that takes
## them, else the first store, else its head's pack (a move: the ledger unchanged).
static func _into_stores(world, defs, a: String, item: String, got: Dictionary) -> void:
	if got.is_empty() or int(got.get("qty", 0)) <= 0:
		return
	var stores: Array = Places.stores(world, defs, Places.area(world, a))
	for st in stores:
		if Places.room_for(defs, st, item):
			Inventory.give(st.storage, item, got)
			return
	for st in stores:
		if Places.accepts(defs, st, item):
			Inventory.give(st.storage, item, got)
			return
	if not stores.is_empty():
		Inventory.give(stores[0].storage, item, got)
		return
	var h = head_of(world, defs, a)
	if h != null:
		Inventory.give(h.inventory, item, got)


## The carrier hands it over at the protector's (there, or at its time away from the eyes).
static func deliver(world, defs, e, late := false) -> void:
	var t: Dictionary = e.ai.get("tithe", NONE)
	e.ai.erase("tithe")
	var p := by_id(world, int(t.get("p", -1)))
	var goods := {}
	var a := String(t.get("to", ""))
	var g: Dictionary = t.get("g", NONE)
	for item in g:
		var got := Inventory.take(e.inventory, String(item), int(g[item]))
		if got.is_empty() or int(got.qty) <= 0:
			continue
		goods[String(item)] = int(got.qty)
		if not p.is_empty() and _lived(world, a):
			_into_stores(world, defs, a, String(item), got)
		else:
			Inventory.give(e.inventory, String(item), got)   # (the pact is gone: they carry it home)
	if p.is_empty():
		_carry_home(world, defs, e)
		return
	p.erase("run")
	if late:
		_stand(p, -2)
	_paid(world, defs, p, goods, e)


## A carrier whose pact ended on the road: what they carried goes back into their own stores.
static func _carry_home(world, defs, e) -> void:
	var t: Dictionary = e.ai.get("tithe", NONE)
	e.ai.erase("tithe")
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return
	var g: Dictionary = t.get("g", NONE)
	for item in g:
		var got := Inventory.take(e.inventory, String(item), int(g[item]))
		_into_stores(world, defs, home, String(item), got)


static func _paid(world, defs, p: Dictionary, goods: Dictionary, carrier) -> void:
	p["paid"] = int(p.get("paid", 0)) + 1
	var rate := int(p.tithe)
	var d := roundi(float(TITHE_FAIR - rate) / 2.5) - (2 if bool(p.get("coerced", false)) else 0)
	_stand(p, d)
	var ah = head_of(world, defs, String(p.a))
	var bh = head_of(world, defs, String(p.b))
	if ah != null and bh != null and bh.id != world.pc:
		Social.shift(world, bh.id, ah.id, float(d) * 0.5)
	world.record("tithe_paid", ([carrier.id] if carrier != null else []) + ([ah.id] if ah != null else []),
			{"pact": int(p.id), "from": String(p.b), "to": String(p.a), "worth": _worth(defs, goods), "items": goods, "tithe": rate},
			_mine(world, String(p.a)) or _mine(world, String(p.b)))


static func _missed(world, defs, p: Dictionary, why: String) -> void:
	p.erase("run")
	world.record("tithe_missed", _who(world, defs, String(p.b), String(p.a)), {"pact": int(p.id), "from": String(p.b), "to": String(p.a), "why": why},
			_mine(world, String(p.a)) or _mine(world, String(p.b)))
	if why != "lost":
		broke_word(world, defs, p, String(p.b), "tithe")


## The protected side withholds this week's tithe (a head's choice: the player's, or an NPC's in a
## revolt's place): missed, a broken word, and that ends it.
static func withhold(world, defs, who, pact_id: int) -> String:
	var p := by_id(world, pact_id)
	if p.is_empty() or String(p.kind) != "protection":
		return "There's no tithe to withhold."
	var home := Places.home_id(world, who)
	if home != String(p.b) or head_of(world, defs, home) != who:
		return "Only the head of %s can withhold it." % _mid(world, String(p.b))
	p["next_due"] = int(p.next_due) + WEEK
	_missed(world, defs, p, "withheld")
	return ""


# --- the carrier (AI in the bubble, the hour away from it) ----------------------------------------

## AI.choose: someone carrying a tithe walks it over, by day.
static func tithe_option(world, defs, e) -> Dictionary:
	if not e.ai.has("tithe") or e.in_break or e.id == world.pc:
		return NONE
	if Clock.daylight(world.time, defs.config.calendar) <= 0.0:
		return NONE
	return {"name": "tithe", "score": TITHE_SCORE}


static func act_tithe(world, defs, e) -> void:
	var t: Dictionary = e.ai.get("tithe", NONE)
	if t.is_empty() or e.pos == null:
		return
	var to := Vector2i(int(t.x), int(t.y))
	if _there(world, defs, e, t):
		deliver(world, defs, e)
		return
	var spot: Vector2i = Places.free_beside(world, Rect2i(to, Vector2i.ONE), e.pos)
	Lazy.l(AI)._walk(world, defs, e, spot if spot.x >= 0 else to)
	e.ai["next_think"] = world.time + 10 * 60


static func _there(world, defs, e, t: Dictionary) -> bool:
	var to := Vector2i(int(t.x), int(t.y))
	return maxi(absi(e.pos.x - to.x), absi(e.pos.y - to.y)) <= ARRIVE_NEAR + 1


## Tiers: a carrier away from the eyes walks an hour of the road (day or night: they don't stop on
## it) and hands it over on arrival. True while on the road.
static func hour_away(world, defs, e) -> bool:
	if not e.ai.has("tithe") or e.pos == null:
		return false
	var t: Dictionary = e.ai.tithe
	if e.action != null and e.action.type == "sleep":
		e.action = null
	var to := Vector2i(int(t.x), int(t.y))
	e.pos = Lazy.l(RAIDS)._toward(world, e.pos, to, maxi(WALK_LEAST, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e)), defs)
	e.t2["activity"] = "travel"
	if _there(world, defs, e, t):
		deliver(world, defs, e)
	return true


# --- the hour and the day ----------------------------------------------------------------------

## Once an hour (Sim.step, live): tithes due are sent; carriers past their time (or out of the hours'
## reach) hand over; gratitude is noted from the log; revolts and each head's thoughts at its hour.
static func hour(world, defs) -> void:
	if world.skipping:
		return
	var h = _home(world)
	if h == null:
		return
	_look(world, defs, h)
	var ps: Array = all(world)
	if not ps.is_empty():
		for p in ps.duplicate():
			if not all(world).has(p):
				continue
			if not _lived(world, String(p.a)) or not _lived(world, String(p.b)):
				end(world, defs, p, "honest")
				continue
			var run = world.entities.get(int(p.get("run", -1)))
			if p.has("run") and (run == null or not run.alive or not run.ai.has("tithe")):
				_missed(world, defs, p, "lost")
			elif run != null and run.ai.has("tithe"):
				if world.time >= int(run.ai.tithe.until):
					deliver(world, defs, run, true)
				elif run.tier == 3 and world.time >= int(run.ai.tithe.at):
					deliver(world, defs, run)
			if String(p.kind) == "protection" and int(p.next_due) > 0 and world.time >= int(p.next_due):
				_due(world, defs, p)
	var hr: int = Clock.hour(world.time)
	for pl in world.map.places:
		var pid := String(pl.id)
		if _hour_of(world, pid) == hr:
			_place_day(world, defs, pid, Clock.day(world.time) % 7 == _weekday(world, pid))


## The day step (a skip): tithes due paid at once, revolts weighed, and each head's thoughts every
## SKIP_CONSIDER_DAYS.
static func day_step(world, defs) -> void:
	var h = _home(world)
	if h == null:
		return
	for p in all(world).duplicate():
		if not all(world).has(p):
			continue
		if not _lived(world, String(p.a)) or not _lived(world, String(p.b)):
			end(world, defs, p, "honest")
			continue
		var run = world.entities.get(int(p.get("run", -1)))
		if run != null and run.ai.has("tithe"):
			deliver(world, defs, run)
		if String(p.kind) == "protection" and int(p.next_due) > 0 and world.time + Clock.DAY >= int(p.next_due):
			_due(world, defs, p, true)
	var d: int = Clock.day(world.time)
	for pl in world.map.places:
		var pid := String(pl.id)
		if (d + _weekday(world, pid)) % SKIP_CONSIDER_DAYS == 0:
			_place_day(world, defs, pid, true)


static func _weekday(world, pid: String) -> int:
	return (int(world.place_ids.get(pid, 0)) * 5 + 3) % 7


static func _hour_of(world, pid: String) -> int:
	return 9 + (int(world.place_ids.get(pid, 0)) * 3) % 7   # (by day: 9..15)


## A place's day for its pacts: a revolt weighed, a new head's mind, an NPC protector's second
## thoughts; and its head's thoughts (`consider`: asking under threat or in thanks any day, offering,
## allying and demanding on its weekday).
static func _place_day(world, defs, pid: String, weekday: bool) -> void:
	if not _lived(world, pid):
		return
	for p in of(world, pid).duplicate():
		if String(p.kind) == "protection" and String(p.b) == pid and all(world).has(p):
			_protected_day(world, defs, p)
	if all(world).is_empty() and not weekday and not under_threat(world, pid):
		var pe = Lazy.l(TROUBLE).place_entity(world, pid)
		if pe == null or not pe.ai.has("thanks"):
			return
	consider(world, defs, pid, weekday)


## The protected side's day: a new head reconsiders, and a resented, coerced or over-taxed pact
## with a protector who looks weak is thrown off (and, with the nerve, the protector raided).
static func _protected_day(world, defs, p: Dictionary) -> void:
	var b := String(p.b)
	var bh = head_of(world, defs, b)
	if bh == null or bh.id == world.pc:
		if bh != null:
			p["bh"] = bh.id
		return
	var r := _revolt_score(world, defs, p, bh)
	if r >= REVOLT_AT:
		var a := String(p.a)
		var ah = head_of(world, defs, a)
		end(world, defs, p, "revolt", b)
		var nerve: bool = Lazy.l(TRAITS).has(defs, bh, "bold") or r >= REVOLT_AT + 1.0
		if nerve and ah != null and strength(world, defs, b) >= 0.7 * strength(world, defs, a):
			Lazy.l(GRUDGES).hold(world, defs, bh, ah, "thrown_off", RAID_GRUDGE)   # (they may raid you: a hot grudge is acted on)
		return
	p["bh"] = bh.id
	# An NPC protector that can no longer protect lets it go (honestly, or with them in danger)
	var ah2 = head_of(world, defs, String(p.a))
	if ah2 != null and ah2.id != world.pc and strength(world, defs, String(p.a)) < 0.6 * strength(world, defs, b):
		end(world, defs, p, "under_threat" if under_threat(world, b) else "honest", String(p.a))


## How near `b`'s head is to throwing the pact off: resentment (the standing), coercion, a heavy
## tithe, their strength against the protector's now (weakened, it shows), their nature, a new head,
## and a grudge against the protector's head.
static func _revolt_score(world, defs, p: Dictionary, bh) -> float:
	var a := String(p.a)
	var b := String(p.b)
	var r := -float(p.get("standing", 0)) / 25.0
	if bool(p.get("coerced", false)):
		r += 1.2
	r += float(int(p.get("tithe", 0)) - 15) / 6.0
	r += 1.2 * log(maxf(0.05, strength(world, defs, b) / maxf(0.5, strength(world, defs, a))))
	if Lazy.l(TRAITS).has(defs, bh, "bold"):
		r += 0.8
	if Lazy.l(TRAITS).has(defs, bh, "ambitious"):
		r += 0.5
	if Lazy.l(TRAITS).has(defs, bh, "timid"):
		r -= 0.8
	if int(p.get("bh", -1)) != bh.id:
		r += 0.8   # a new head owes the old one's word nothing
	var ah = head_of(world, defs, a)
	if ah != null:
		var g: Dictionary = Lazy.l(GRUDGES).between(world, bh.id, ah.id)
		if not g.is_empty():
			r += float(g.state.get("h", 0)) / 5000.0
	return r


## An NPC head's thoughts about pacts (the same rules for anyone; the player decides their own):
##  - grateful (saved lately by another village): offers itself to its saviour's protection;
##  - under threat with no protector: asks the best of its neighbours (strength x regard x name);
##  - on its weekday: the strong and ambitious offer protection to a weaker neighbour (or poach one
##    with better terms, or, bold and much the stronger, demand a tithe); the caring and steady offer
##    an alliance to a well-matched neighbour they think well of.
## At most one proposal a PROPOSE_REST, none to a place that said no within ASK_REST. Through
## Commands.apply (`pact`), as the player's are.
static func consider(world, defs, pid: String, weekday: bool) -> void:
	var head = head_of(world, defs, pid)
	if head == null or head.id == world.pc or head.in_break or not head.alive:
		return
	var pe = Lazy.l(TROUBLE).place_entity(world, pid)
	if pe == null or world.time < int(pe.ai.get("pact_rest", NONE).get("_", 0)):
		return
	if Lazy.l("res://sim/systems/culture.gd").quarter_of(world, pid) != "":   # 0.78: a quarter makes no pacts of its own
		return
	var th: Dictionary = pe.ai.get("thanks", NONE)
	if not th.is_empty() and world.time - int(th.get("t", 0)) > THANKS_DAYS * Clock.DAY:
		pe.ai.erase("thanks")
		th = NONE
	var mine := protector_of(world, pid)
	if not th.is_empty() and mine == "":
		var to := String(th.p)
		if _lived(world, to) and not _resting(world, pid, to):
			var near_even := strength(world, defs, pid) >= 0.7 * strength(world, defs, to)
			var t := 0 if near_even else _tithe_for(defs, head, "ask")
			if _propose(world, defs, head, "ally" if near_even else "ask", to, t):
				return
	var near := _neighbours(world, defs, pid)
	if near.is_empty():
		return
	var s_me := strength(world, defs, pid)
	if mine == "" and under_threat(world, pid):
		var best := ""
		var bk := 0.0
		for q in near:
			var s := strength(world, defs, q)
			if s <= s_me * 1.2 or _resting(world, pid, q) or protector_of(world, q) == pid:
				continue
			var qh = head_of(world, defs, q)
			var k := log(s / maxf(0.5, s_me)) + Social.opinion(world, head.id, qh.id) / 25.0 + _name_of(world, defs, head, qh)
			if best == "" or k > bk:
				best = q
				bk = k
		if best != "" and bk > 0.0 and _propose(world, defs, head, "ask", best, _tithe_for(defs, head, "ask")):
			return
	if not weekday:
		return
	if mine == "" and protected_by(world, pid).is_empty():   # having heard someone is strong and fair: asks them, unthreatened
		for q in near:
			var qh = head_of(world, defs, q)
			if _resting(world, pid, q) or not between(world, pid, q).is_empty() or strength(world, defs, q) < 1.5 * maxf(0.5, s_me):
				continue
			if _name_of(world, defs, head, qh) >= HEARD_ASK and _propose(world, defs, head, "ask", q, _tithe_for(defs, head, "ask")):
				return
	var T = Lazy.l(TRAITS)
	var bold: bool = T.has(defs, head, "bold")
	var amb: bool = T.has(defs, head, "ambitious")
	var kind_: bool = T.has(defs, head, "caring") or T.has(defs, head, "steady")
	if (bold or amb) and protector_of(world, pid) == "":
		for q in near:
			if _resting(world, pid, q) or not between(world, pid, q).is_empty():
				continue
			var s := strength(world, defs, q)
			if s_me < 1.5 * maxf(0.5, s):
				continue
			var qh = head_of(world, defs, q)
			var old := protector_of(world, q)
			if bold and amb and s_me >= 2.5 * maxf(0.5, strength_with(world, defs, q)) and Social.opinion(world, head.id, qh.id) < 10.0 and old == "":
				if _propose(world, defs, head, "demand", q, 15):
					return
				continue
			var t := 10
			if old != "":
				var op := between(world, old, q)
				if strength(world, defs, old) >= s_me:
					continue
				t = maxi(TITHE_LEAST, int(op.get("tithe", 10)) - 5)   # better terms
			if _propose(world, defs, head, "offer", q, t):
				return
	if kind_:
		for q in near:
			if _resting(world, pid, q) or not between(world, pid, q).is_empty() or protector_of(world, q) == pid:
				continue
			var qh = head_of(world, defs, q)
			var ratio := strength(world, defs, q) / maxf(0.5, s_me)
			if ratio >= 0.6 and ratio <= 1.7 and Social.opinion(world, head.id, qh.id) >= 20.0:
				if _propose(world, defs, head, "ally", q, 0):
					return


## The villages within reach of `pid` with people and a head, nearest first.
static func _neighbours(world, defs, pid: String) -> Array:
	var out := []
	for pl in world.map.places:
		var q := String(pl.id)
		if q == pid or not _lived(world, q) or not in_reach(world, defs, pid, q):
			continue
		out.append([_dist(world, pid, q), q])
	out.sort_custom(func(x, y): return x[0] < y[0] if x[0] != y[0] else String(x[1]) < String(y[1]))
	return out.map(func(r): return r[1])


static func _tithe_for(defs, head, what: String) -> int:
	var T = Lazy.l(TRAITS)
	if what == "ask":
		return 15 if T.has(defs, head, "timid") else 10
	return 10


static func _propose(world, defs, head, what: String, to: String, tithe: int) -> bool:
	if ask_refusal(world, defs, head, what, to, tithe) != "":
		return false
	return Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "pact", "do": what, "to": to, "tithe": tithe, "who": head.id, "ai": true}) == ""


# --- gratitude: a village saved --------------------------------------------------------------------

## The hour's look at the log (live): help sent to a clash that held, and band people killed about a
## village by someone of another, mark the saved village grateful (`ai.thanks` {p, t}).
static func _look(world, defs, h) -> void:
	var since: int = int(h.ai.get("pact_seen", -1))
	if since < world.time - 2 * Clock.DAY:
		since = world.time - Clock.HOUR
	h.ai["pact_seen"] = world.time
	var start: int = world.events.size()
	while start > 0 and int(world.events[start - 1].t) > since:
		start -= 1
	if start >= world.events.size():
		return
	var helped := {}   # to -> [helpers]
	var held := {}
	var kills := {}    # "saved|by" -> n
	for i in range(start, world.events.size()):
		var ev: Dictionary = world.events[i]
		match String(ev.kind):
			"help_sent":
				var to := String(ev.data.get("to", ""))
				if not helped.has(to):
					helped[to] = []
				helped[to].append(String(ev.data.get("place", "")))
			"clash":
				if bool(ev.data.get("held", false)):
					held[String(ev.data.get("place", ""))] = true
			"killed":
				var R = Lazy.l(REPUTE)
				var killer = world.entities.get(int(ev.who[0])) if not ev.who.is_empty() else null
				if killer == null or killer.kind != "person" or not R._victim(world, defs, ev, "foe", null):
					continue
				var at: String = R.near_place(world, defs, Vector2i(int(ev.data.get("x", -1)), int(ev.data.get("y", -1)))) if ev.data.has("x") else ""
				var by := Places.home_id(world, killer)
				if at == "" or by == "" or by == at or Places.is_group_home(by):
					continue
				kills[at + "|" + by] = int(kills.get(at + "|" + by, 0)) + 1
	for to in helped:
		if held.has(to):
			for by in helped[to]:
				_thank(world, String(to), String(by))
	for k in kills:
		if int(kills[k]) >= THANKS_KILLS:
			_thank(world, String(k).get_slice("|", 0), String(k).get_slice("|", 1))


static func _thank(world, saved: String, by: String) -> void:
	if saved == by or not _lived(world, saved) or not _lived(world, by):
		return
	var pe = Lazy.l(TROUBLE).place_entity(world, saved)
	if pe == null:
		return
	pe.ai["thanks"] = {"p": by, "t": world.time}
	world.record("grateful", [], {"place": saved, "to": by}, _mine(world, saved) or _mine(world, by))
