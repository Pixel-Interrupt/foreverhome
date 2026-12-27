extends RefCounted
## Defending pact partners, and levies (0.69 "Fealty"; the designer's decisions: "Defending: SEND
## FIGHTERS OR GO YOURSELF. A petition arrives. 'Send fighters': chosen villagers walk there and
## count in the clash. 'I'll come': you travel there; arrive in time and it's a live fight. Late or
## absent = a broken word." and "Levies: YES, BOTH WAYS. Protected villages owe fighters when the
## protector is attacked; refusing breaks their word. Allies already help each other.").
##
## The pacts are pact069's (`sim/systems/pacts.gd`, read and kept through its API). This file is what
## happens when a place with pacts is threatened:
##  - **The call** (`refused`, from Story when a band's demand is refused or lapses: Strike.plan has
##    just fixed the hour it strikes, so the call carries the warning time): every place that owes
##    the threatened place help is called on (`owed`): its protector ("protector"), its allies
##    ("ally"), and the places it protects ("levy": they owe their protector fighters). One call
##    each (`ai.defend` on the homestead entity), to that place's head (`Trouble.decider`). A band
##    paid off is no call: nobody is attacked. The hungry who steal by night (Raids) are theft, with
##    no warning, and call nobody.
##  - **The answer**: Send fighters / I'll come / Refuse (command `defend {call, choice, ids}`, anyone's:
##    parity). The player answers when they are the head of the called place, by a petition (kind
##    "defend": the card with who is attacked, by whom, how far, how many could go and the time
##    left; the picker for who goes). An NPC head answers at once by their nature, their regard for
##    the threatened head, the duty of the pact, the odds and whether they could get there in time
##    (`will`), with one draw of noise; a head who comes leads their people out.
##  - **The march**: those sent are a band of trip.gd's (kind "defend": `Trip` hands its arriving,
##    waiting and settling to this file), led by the best of them, walking there (the bubble's
##    walk, or an hour at a time away, `Movement.tiles_an_hour`). There they wait by the stores and
##    fight when the band strikes: in the bubble the leader goes for raiders within ENGAGE tiles and
##    the rest join (Sally.on_engage); away, `Trouble.clash` counts them with the place's own
##    (`helpers`, at their fighting worth: they can fall).
##  - **The word**: refusing is a word broken at once (`Pacts.broke_word`, why "levy" for a levy,
##    else "defend"; `defend_failed` {why: "refused"}). Then `struck`, when the band strikes (Story's
##    live raid and told raid): a call whose people are there (the player in person if they said
##    they'd come) is a word kept (`Pacts.kept_word`; event `defend_kept`, Repute's protector);
##    anything else (no answer, on the road, the player elsewhere) is a word broken (why "absent"
##    or "late"). A band broken by day or gone before it strikes: those who came kept their word,
##    nobody else broke theirs (`_close`, "stood down").
##  - **"I'll come"**: the player walks there. Arriving (within PC_NEAR of the place) while the band
##    is still to strike, a band only told of is made people (`Story.make_real`): the fight is live,
##    with whoever else came.
##  - **In a skip** nobody walks: a head's answer counts at once if the place is within a day's walk
##    (`v`), and the clash counts them.
##
## State, whole numbers and words (no format change): the homestead entity's `ai.defend` [{id, p
## (attacked), on (the band's id there), nm, n, t, at (strike time, 0 until known), d (called),
## k (protector/ally/levy), pact, ans (""/send/come/refuse/lapse), hd, ids, tg (the trip band),
## there, pc (the player said they'd come), pct (and is there), res (""/kept/broken/stood), why,
## wait}], `ai.defend_n`; the trip band's `ai.trip.call`. Absent when there is none.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Social := preload("res://sim/systems/social.gd")

const LINK := "res://sim/systems/pacts.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const STORY := "res://sim/systems/story.gd"
const TRIP := "res://sim/systems/trip.gd"
const SALLY := "res://sim/systems/sally.gd"
const GROUPS := "res://sim/systems/groups.gd"
const TRAITS := "res://sim/systems/traits.gd"
const COMBAT := "res://sim/systems/combat.gd"
const AI_PATH := "res://sim/systems/ai.gd"

const KIND := "defend"          # the petition's kind
const CHOICES := ["send", "come", "refuse"]
const ARRIVE := 8               # tiles from the place's stores: a band sent is there (Trip.ARRIVE)
const PC_NEAR := 6              # the player within the place's area grown by this is there
const ENGAGE := 10              # tiles: a defenders' leader goes for raiders this near
## The will to answer (`will`): the pact's duty, regard for the threatened head, nature, the odds.
const DUTY := {"protector": 0.9, "levy": 0.7, "ally": 0.6}
const NATURE := {"bold": 0.6, "caring": 0.5, "steady": 0.4, "ambitious": 0.2, "timid": -0.9, "lazy": -0.4}
const REGARD_PER := 25.0
const ODDS_W := 0.5
const LATE_PER := 4.0           # each hour they'd be late weighs 1 / this against going
const THREAT_HOME := 3.0        # a band against their own place: they keep their people home
const NOISE := 0.35
const SHARE_LEAST := 0.25       # a head sends this share of who could go...
const SHARE_PER := 0.2          # ...and this much more for each point of will...
const SHARE_MOST := 0.7         # ...to this
const COME_WILL := 1.5          # a head goes in person above this will (the bold sooner)
const WALK_SLACK := 1.2         # roads wind: the walk is this much longer than the straight line
const PETITION_HOURS := 24      # a call before the strike is known waits this long for an answer
const NONE := {}
const NO_LIST := []


# --- the list -----------------------------------------------------------------------------------

static func _home(world):
	return world.entities.get(world.homestead)


static func calls(world) -> Array:
	var h = _home(world)
	return h.ai.get("defend", NO_LIST) if h != null else NO_LIST


static func by_id(world, id: int) -> Dictionary:
	for c in calls(world):
		if int(c.id) == id:
			return c
	return NONE


static func calls_for(world, place: String, on_id: int) -> Array:
	return calls(world).filter(func(c): return String(c.p) == place and int(c.on) == on_id)


static func _add(world, c: Dictionary) -> void:
	var h = _home(world)
	if not h.ai.has("defend"):
		h.ai["defend"] = []
	h.ai.defend.append(c)


static func _drop(world, c: Dictionary) -> void:
	var h = _home(world)
	if h == null or not h.ai.has("defend"):
		return
	h.ai.defend.erase(c)
	if h.ai.defend.is_empty():
		h.ai.erase("defend")


static func owns(kind: String) -> bool:
	return kind == KIND


# --- who owes help ------------------------------------------------------------------------------------

## The places that owe `place` help: [{d, k, pact}] (protector, allies, and the places it protects:
## the levy), each once, in the pacts' order.
static func owed(world, place: String) -> Array:
	var out := []
	var seen := {}
	for p in Lazy.l(LINK).of(world, place):
		var d := ""
		var k := ""
		if String(p.kind) == "protection":
			if String(p.b) == place:
				d = String(p.a)
				k = "protector"
			elif String(p.a) == place:
				d = String(p.b)
				k = "levy"
		elif String(p.kind) == "alliance":
			d = String(p.b) if String(p.a) == place else String(p.a)
			k = "ally"
		if d == "" or d == place or seen.has(d) or not world.place_ids.has(d):
			continue
		seen[d] = true
		out.append({"d": d, "k": k, "pact": int(p.id)})
	return out


static func _pact(world, c: Dictionary) -> Dictionary:
	var L = Lazy.l(LINK)
	var p: Dictionary = L.by_id(world, int(c.pact))
	if p.is_empty():
		p = L.between(world, String(c.p), String(c.d))
	return p


# --- the call ------------------------------------------------------------------------------------------

## A band is coming for `place` (`on`, the band under way): every place that owes it help is called
## on, once. Nothing at all without pacts.
static func threatened(world, defs, place: String, on: Dictionary) -> void:
	var owe := owed(world, place)
	if owe.is_empty():
		return
	for o in owe:
		var dup := false
		for c in calls_for(world, place, int(on.id)):
			if String(c.d) == String(o.d):
				dup = true
		if dup:
			continue
		var h = _home(world)
		var n: int = int(h.ai.get("defend_n", 0)) + 1
		h.ai["defend_n"] = n
		var c := {"id": n, "p": place, "on": int(on.id), "nm": _band_name(world, on), "n": int(on.get("n", 0)), "t": world.time,
				"at": int(on.get("strike", 0)), "d": String(o.d), "k": String(o.k), "pact": int(o.pact), "ans": "", "hd": -1, "ids": [],
				"tg": -1, "there": 0, "pc": 0, "pct": 0, "res": ""}
		_add(world, c)
		var them = Lazy.l(TROUBLE).decider(world, defs, place)
		world.record("defend_called", [them.id] if them != null else [], {"call": n, "p": place, "d": String(o.d), "k": String(o.k),
				"nm": String(c.nm), "n": int(c.n)}, _mine(world, c))
		_put(world, defs, c)


## Story: the band's demand refused (or lapsed): when it strikes is known now (Strike.plan), and the
## call goes out.
static func refused(world, defs, place: String, on: Dictionary) -> void:
	threatened(world, defs, place, on)


static func _band_name(world, on: Dictionary) -> String:
	if on.has("nm"):
		return String(on.nm)
	var g = world.entities.get(int(on.get("g", -1)))
	return String(g.name) if g != null else "a band"


static func _mine(world, c: Dictionary) -> bool:
	var T = Lazy.l(TROUBLE)
	return T._mine(world, String(c.p)) or T._mine(world, String(c.d))


## The call goes to the called place's head: the player by a petition, anyone else answers now.
static func _put(world, defs, c: Dictionary) -> void:
	var head = Lazy.l(TROUBLE).decider(world, defs, String(c.d))
	if head == null:
		c.ans = "lapse"
		return
	if head.id == world.pc and not world.skipping:
		deliver(world, defs, c)
		return
	var pick := npc_choice(world, defs, c, head)
	Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "defend", "call": int(c.id), "choice": String(pick.choice),
			"ids": pick.ids, "who": head.id, "ai": true})


## The player's petition (one waits at a time: a busy player hears of it the next hour).
static func deliver(world, defs, c: Dictionary) -> bool:
	var pc = world.pc_entity()
	if pc == null or pc.ai.has("petition"):
		c["wait"] = 1
		return false
	c.erase("wait")
	var them = Lazy.l(TROUBLE).decider(world, defs, String(c.p))
	var hours := PETITION_HOURS
	if int(c.at) > world.time:
		hours = maxi(1, ceili(float(int(c.at) - world.time) / Clock.HOUR))
	Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, {"kind": KIND, "from": them.id if them != null else -1,
			"nm": them.name if them != null else Places.label(world, String(c.p)), "call": int(c.id), "place": String(c.d), "hours": hours,
			"group": String(c.nm), "far_name": Places.label(world, String(c.p))})
	return true


# --- who could go, and how far ------------------------------------------------------------------------------

## Whether `e` could be sent now: grown, able to fight, well, free (not of a band, out, or in a fight).
static func able(world, defs, e) -> bool:
	if e == null or not e.alive or e.kind != "person" or e.id == world.pc or e.hostile:
		return false
	if e.ai.has("undead") or e.ai.has("trader") or e.in_break or not e.combat.is_empty():
		return false
	if e.ai.has("raid") or e.ai.has("follow") or e.ai.has("sally") or e.ai.has("abroad"):
		return false
	if Lazy.l(GROUPS).group_of(world, e) != null:
		return false
	if Lazy.l("res://sim/systems/disease.gd").bedridden(defs, e) or Lazy.l(SALLY).badly_hurt(e):
		return false
	return Lazy.l(TROUBLE)._grown(world, defs, e) and Threat.fighter(world, defs, e) > 0.0


## Those of `place` who could be sent, best fighters first (ties by id).
static func sendable(world, defs, place: String) -> Array:
	var out := []
	for p in Lazy.l(TROUBLE).fighters(world, defs, place):
		if able(world, defs, p[1]):
			out.append(p[1])
	return out


## Where those sent wait: beside the attacked place's fullest store (else its middle).
static func spot(world, defs, place: String) -> Vector2i:
	var area := Places.area(world, place)
	var store = Places.fullest_store(world, defs, area)
	if store != null:
		var at := Places.beside(world, defs, store, area.get_center())
		if at.x >= 0:
			return at
	var c: Vector2i = Places.free_beside(world, Rect2i(area.get_center(), Vector2i.ONE), area.get_center())
	return c if c.x >= 0 else area.get_center()


## Hours' walk from `from` to `to` (places): the four-way line (0.91.1: across plus down) x WALK_SLACK at the pace of the
## slowest of `people` (Movement.tiles_an_hour: the pace off the map's eyes, burden and cart and all),
## else an unladen walker's.
static func hours_away(world, defs, from: String, to: String, people: Array = NO_LIST) -> int:
	var a := Places.area(world, from).get_center()
	var b := spot(world, defs, to)
	var per: float = 3600.0 / maxf(1.0, float(defs.config.clock.get("tile_walk_seconds", 60)))
	if not people.is_empty():
		var M = Lazy.l("res://sim/systems/movement.gd")
		per = INF
		for e in people:
			per = minf(per, float(M.tiles_an_hour(defs, e)))
	return maxi(1, ceili(float(absi(a.x - b.x) + absi(a.y - b.y)) * WALK_SLACK / maxf(1.0, per)))   # 0.91.1: a four-way walk's tiles


## Hours until the band strikes (-1 while it isn't known: camped, the demand to come).
static func hours_left(world, c: Dictionary) -> int:
	if int(c.get("at", 0)) <= 0:
		return -1
	return maxi(0, (int(c.at) - world.time) / Clock.HOUR)


# --- an NPC head's answer (the player's options, weighed) -----------------------------------------------------

## How willing `head` is to answer the call (above 0: they go). No draw (`npc_choice` adds the noise).
static func will(world, defs, c: Dictionary, head, spare: Array) -> float:
	if spare.is_empty():
		return -99.0
	var T = Lazy.l(TROUBLE)
	var w: float = float(DUTY.get(String(c.k), 0.5))
	var them = T.decider(world, defs, String(c.p))
	if them != null and them != head:
		w += Social.opinion(world, head.id, them.id) / REGARD_PER
	var Traits = Lazy.l(TRAITS)
	for t in NATURE:
		if Traits.has(defs, head, t):
			w += float(NATURE[t])
	var band := maxf(0.5, float(c.n) * T.RAIDER_WORTH)
	var ours := 0.0
	for e in spare.slice(0, maxi(1, ceili(spare.size() * 0.5))):
		ours += Threat.fighter(world, defs, e)
	w += ODDS_W * log(maxf(0.05, (T.night_strength(world, defs, String(c.p), true) + ours) / band))
	var left := hours_left(world, c)
	if left >= 0:
		var late := hours_away(world, defs, String(c.d), String(c.p), spare.slice(0, maxi(1, ceili(spare.size() * 0.5)))) - left
		if late > 0:
			w -= float(late) / LATE_PER
	if Lazy.l("res://sim/systems/strike.gd").expected(world, String(c.d)):
		w -= THREAT_HOME
	var pact := _pact(world, c)
	w += float(pact.get("standing", 0)) / 100.0
	var CW = Lazy.l("res://sim/systems/culture.gd")   # 0.78: a neighbour within the other's border answers a levy more readily
	if CW.in_reach(world, String(c.d), String(c.p)):
		w += CW.LEVY_LEAN
	var G = Lazy.l("res://sim/systems/gods.gd")   # 0.81: a head of the same god answers more readily
	if G.shared(head, them):
		w += float(G.cfg(defs).get("levy_lean", 0.0))
	return w


## What an NPC head answers: {choice, ids}. One draw on world.rng (the noise).
static func npc_choice(world, defs, c: Dictionary, head) -> Dictionary:
	var spare := sendable(world, defs, String(c.d)).filter(func(e): return e != head)
	var w := will(world, defs, c, head, spare)
	if w <= -99.0:
		return {"choice": "refuse", "ids": [], "will": w}
	w += (world.rng.randf() * 2.0 - 1.0) * NOISE
	if w <= 0.0:
		return {"choice": "refuse", "ids": [], "will": w}
	var Traits = Lazy.l(TRAITS)
	var k: int = clampi(ceili(spare.size() * clampf(SHARE_LEAST + SHARE_PER * w, SHARE_LEAST, SHARE_MOST)), 1, spare.size())
	var ids: Array = spare.slice(0, k).map(func(e): return int(e.id))
	var comes: bool = able(world, defs, head) and not Traits.has(defs, head, "timid") and (Traits.has(defs, head, "bold") or w > COME_WILL)
	return {"choice": "come" if comes else "send", "ids": ids, "will": w}


## The head's own picks for "send" (the petition's default): the best half of who could go.
static func default_picks(world, defs, c: Dictionary) -> Array:
	var spare := sendable(world, defs, String(c.d))
	return spare.slice(0, maxi(1, ceili(spare.size() * 0.5))).map(func(e): return int(e.id)) if not spare.is_empty() else []


# --- the answer (command `defend`) ------------------------------------------------------------------------------

## Why `who` can't answer call `c` with `choice` and `ids` ("" if they can).
static func refusal(world, defs, who, c: Dictionary, choice: String, ids: Array) -> String:
	if c.is_empty() or String(c.res) != "":
		return "That call has passed."
	if String(c.ans) != "":
		return "It has been answered."
	if who == null or Lazy.l(TROUBLE).decider(world, defs, String(c.d)) != who:
		return "Only the head of %s answers for it." % _mid(Places.label(world, String(c.d)))
	if not choice in CHOICES:
		return "Send fighters, come yourself, or refuse?"
	if choice == "refuse":
		return ""
	var can := {}
	for e in sendable(world, defs, String(c.d)):
		can[int(e.id)] = true
	for id in ids:
		if not can.has(int(id)) or int(id) == who.id:
			var e = world.entities.get(int(id))
			return "%s can't go." % (e.name if e != null else "They")
	if choice == "send" and ids.is_empty():
		return "Pick who goes."
	if choice == "come" and who.id != world.pc and not able(world, defs, who):
		return "%s can't go." % who.name
	if choice == "come" and who.id == world.pc and not who.combat.is_empty():
		return "Not in the middle of a fight."
	return ""


## Command `defend {call, choice, ids}`: the called place's head answers. "" or why not.
static func answer(world, defs, who, call_id: int, choice: String, ids: Array) -> String:
	var c := by_id(world, call_id)
	var clean := []
	for id in ids:
		if (id is int or id is float) and not int(id) in clean:
			clean.append(int(id))
	var why := refusal(world, defs, who, c, choice, clean)
	if why != "":
		return why
	var pc = world.pc_entity()
	if who.id == world.pc:
		var pet: Dictionary = pc.ai.get("petition", NONE)
		if String(pet.get("kind", "")) == KIND and int(pet.get("call", -1)) == call_id:   # (answered by the picker: the card comes down)
			pc.ai.erase("petition")
			world.record("petition_answered", [world.pc], {"kind": KIND, "choice": choice})
	c.ans = choice
	c.hd = who.id
	var people := []
	for id in clean:
		people.append(world.entities[id])
	if choice == "come":
		if who.id == world.pc:
			c.pc = 1
			people.sort_custom(func(a, b):
				var fa: float = Threat.fighter(world, defs, a)
				var fb: float = Threat.fighter(world, defs, b)
				return fa > fb if fa != fb else a.id < b.id)
		else:
			people.push_front(who)
	elif choice == "send":
		people.sort_custom(func(a, b):
			var fa: float = Threat.fighter(world, defs, a)
			var fb: float = Threat.fighter(world, defs, b)
			return fa > fb if fa != fb else a.id < b.id)
	c.ids = people.map(func(e): return int(e.id))
	var who_ids: Array = [who.id]
	for id in c.ids:
		if not int(id) in who_ids:
			who_ids.append(int(id))
	world.record("defend_answered", who_ids, {"call": call_id, "p": String(c.p), "d": String(c.d), "k": String(c.k), "choice": choice,
			"n": c.ids.size(), "nm": String(c.nm), "h": hours_away(world, defs, String(c.d), String(c.p), people)}, _mine(world, c))
	if choice == "refuse":
		c.res = "broken"
		c["why"] = "refused"
		_failed(world, defs, c, who)
		return ""
	if not people.is_empty():
		_march(world, defs, c, people)
	return ""


## The petition's own answers (Petitions.answer, which has taken the card down and said so; a
## lapse: no answer, judged at the strike as absent): "send" with the head's own picks.
static func answered(world, defs, p: Dictionary, choice: String) -> void:
	var c := by_id(world, int(p.get("call", -1)))
	if c.is_empty() or String(c.ans) != "":
		return
	if choice == "lapse":
		c.ans = "lapse"
		return
	var ids: Array = default_picks(world, defs, c) if choice == "send" else []
	if answer(world, defs, world.pc_entity(), int(c.id), choice, ids) != "":
		c.ans = "lapse"


## The petition's rows (the card draws its own; these are the plain sheet's and the checks').
static func options(world, defs, p: Dictionary) -> Array:
	var c := by_id(world, int(p.get("call", -1)))
	if c.is_empty() or String(c.res) != "":
		return [{"id": "refuse", "label": "Let it go", "sub": "It has passed.", "can": true}]
	var can := sendable(world, defs, String(c.d))
	var n := can.size()
	var h := hours_away(world, defs, String(c.d), String(c.p), can.slice(0, maxi(1, ceili(n * 0.5))) if n > 0 else NO_LIST)
	return [
		{"id": "send", "label": "Send fighters", "can": n > 0, "sub": ("%d could go. About %dh's walk." % [n, h]) if n > 0 else "Nobody here could go."},
		{"id": "come", "label": "I'll come", "can": true, "sub": "About %dh's walk. Be there before they strike." % h},
		{"id": "refuse", "label": "Refuse the levy" if String(c.k) == "levy" else "Stay out of it", "can": true,
				"sub": "Your word is broken: %s will hold it against you." % _mid(Places.label(world, String(c.p)))},
	]


static func words(world, defs, p: Dictionary) -> String:
	var c := by_id(world, int(p.get("call", -1)))
	if c.is_empty():
		return "Word came of trouble, and it has passed."
	var nm := String(p.get("nm", "Someone"))
	var at := _mid(Places.label(world, String(c.p)))
	var band := "%s, %d strong" % [String(c.nm), int(c.n)]
	var lead := ""
	match String(c.k):
		"levy":
			lead = "%s of %s calls the levy: they refused %s, and you owe your protector fighters." % [nm, at, band]
		"protector":
			lead = "%s of %s, under your protection, sends word: they refused %s, who are coming for them." % [nm, at, band]
		_:
			lead = "%s of %s, your ally, sends word: they refused %s, who are coming for them." % [nm, at, band]
	var left := hours_left(world, c)
	return lead + (" They strike in about %dh." % left if left >= 0 else " They could strike any time now.")


## A place's name mid-sentence: "the hermitage", not "The hermitage".
static func _mid(label: String) -> String:
	return ("the " + label.substr(4)) if label.begins_with("The ") else label


# --- the march ---------------------------------------------------------------------------------------------------

## Those going set out together: a band of trip.gd's (kind "defend") led by the first. In a skip
## nobody walks: within a day's walk they count as there.
static func _march(world, defs, c: Dictionary, people: Array) -> void:
	if world.skipping:
		c.there = 1 if hours_away(world, defs, String(c.d), String(c.p)) <= 24 else 0
		c["v"] = 1
		return
	var Trip = Lazy.l(TRIP)
	var Groups = Lazy.l(GROUPS)
	for e in people:   # (the call wakes them)
		if e.action != null and e.action.type == "sleep":
			e.action = null
	var leader = people[0]
	var fs: Array = people.slice(1)
	var at := spot(world, defs, String(c.p))
	var g = Groups._new_group(world, defs, "trip", "%s's band" % leader.name, null)
	Groups._bind(world, defs, leader, g, true)
	for f in fs:
		Groups._bind(world, defs, f, g, false)
	var tr := {"k": KIND, "to": String(c.p), "nm": Places.label(world, String(c.p)), "x": at.x, "y": at.y, "set": world.time, "stage": "set",
			"p": String(c.d), "call": int(c.id)}
	if Lazy.l(TROUBLE)._mine(world, String(c.d)):
		tr["by_pc"] = 1
	g.ai["trip"] = tr
	Trip._index(world, g, true)
	for f in fs:   # (away from the player's eyes, they gather to the leader at once)
		if f.tier != 1 and leader.pos != null:
			f.pos = Trip._beside(world, leader.pos, f.pos if f.pos != null else leader.pos)
	var err: String = Lazy.l(SALLY).start(world, defs, leader, {"k": "trip", "tk": KIND, "g": int(g.id), "x": at.x, "y": at.y,
			"nm": String(tr.nm), "p": String(c.d)}, fs)
	if err != "":
		Trip.finish(world, defs, g, "called_off")
		return
	tr["stage"] = "out"
	tr["out"] = world.time
	tr["n"] = fs.size()
	Lazy.l("res://sim/systems/trip_kit.gd").pack(world, defs, tr, [leader] + fs)   # 1.2 (band_provisions): food and water for the road, as every band setting out
	var si = Trip.leave_stand_in(world, defs, leader, g, fs, -1)
	c.tg = int(g.id)
	var who: Array = [leader.id]
	who.append_array(fs.map(func(f): return int(f.id)))
	world.record("trip_out", who, {"k": KIND, "nm": String(tr.nm), "n": fs.size(), "to": String(c.p), "si": si.id if si != null else -1,
			"place": String(c.d)}, _mine(world, c))


## Trip: the band sent is there (in the bubble, or by the hour away).
static func arrived(world, defs, g) -> void:
	var c := by_id(world, int(g.ai.get("trip", NONE).get("call", -1)))
	if c.is_empty() or int(c.there) == 1:
		return
	c.there = 1
	var Trip = Lazy.l(TRIP)
	var l = Trip.leader(world, g)
	var who: Array = [l.id] if l != null else []
	for m in Trip.people(world, g):
		if not int(m.id) in who:
			who.append(int(m.id))
	world.record("defend_there", who, {"call": int(c.id), "p": String(c.p), "d": String(c.d), "n": who.size()}, _mine(world, c))


## Trip: whether the band sent is still wanted there (the call open, the band not gone).
static func wanted(world, g) -> bool:
	var c := by_id(world, int(g.ai.get("trip", NONE).get("call", -1)))
	return not c.is_empty() and not c.has("closed")


## Trip: what came of a defence, for the trip's end.
static func outcome(world, g) -> String:
	var c := by_id(world, int(g.ai.get("trip", NONE).get("call", -1)))
	return String(c.get("res", "")) if not c.is_empty() and String(c.get("res", "")) != "" else "stood"


## Trip: the band sent is over (home again, or broken up): it no longer stands there.
static func trip_over(world, g) -> void:
	if world.skipping:
		return
	var c := by_id(world, int(g.ai.get("trip", NONE).get("call", -1)))
	if not c.is_empty() and int(c.tg) == int(g.id):
		c.there = 0
		c.tg = -1


## Trip, in the bubble: a raider of the band within ENGAGE of `from`, nearest first, or null.
static func foe_near(world, defs, g, from: Vector2i):
	var c := by_id(world, int(g.ai.get("trip", NONE).get("call", -1)))
	if c.is_empty():
		return null
	var Story = Lazy.l(STORY)
	var on: Dictionary = Story._on(world, String(c.p), int(c.on))
	if on.is_empty():
		return null
	var C = Lazy.l(COMBAT)
	var best = null
	var bd := ENGAGE + 1
	for m in Story._alive_members(world, on):
		if m.tier != 1 or m.pos == null or not (m.hostile or m.ai.has("raid")):
			continue
		var d: int = C.dist(m.pos, from)
		if d < bd:
			bd = d
			best = m
	return best


# --- the strike, and the word -------------------------------------------------------------------------------------

## Trouble.clash: those sent who stand at `place` now, [[worth, e]] (they fight, and can fall).
static func helpers(world, defs, place: String) -> Array:
	var out := []
	var l := calls(world)
	if l.is_empty():
		return out
	var seen := {}
	for c in l:
		if String(c.p) != place or int(c.there) != 1 or c.has("closed"):
			continue
		var g = world.entities.get(int(c.tg))
		var away := Rect2i()   # 0.80: under Follow me, those led off well away from the place don't stand in its fight
		if g != null and g.alive and aid_commander(world, g) != null:
			away = Places.area(world, place).grow(FOLLOW_AWAY)
		for id in c.ids:
			var e = world.entities.get(int(id))
			if e == null or not e.alive or seen.has(int(id)) or Places.home_id(world, e) == place:
				continue
			if away.size != Vector2i.ZERO and e.pos != null and not away.has_point(e.pos):
				continue
			seen[int(id)] = true
			out.append([Threat.fighter(world, defs, e), e])
	return out


## Trouble._help: a place called on by `place` sends by its answer to the call, not by the old asking.
static func called_from(world, place: String, from: String) -> bool:
	for c in calls(world):
		if String(c.p) == place and String(c.d) == from:
			return true
	return false


## Whether the player stands at the place now.
static func pc_at(world, place: String) -> bool:
	var pc = world.pc_entity()
	return pc != null and pc.alive and pc.pos != null and Places.area(world, place).grow(PC_NEAR).has_point(pc.pos)


## Story: the band strikes `place` (its live raid, or a told band's clash). Every open call is judged.
static func struck(world, defs, place: String, on: Dictionary) -> void:
	for c in calls_for(world, place, int(on.id)):
		if String(c.res) == "":
			_judge(world, defs, c)


static func _came(world, c: Dictionary) -> bool:
	if int(c.pc) == 1:
		return int(c.pct) == 1 or pc_at(world, String(c.p))
	return int(c.there) == 1 and String(c.ans) in ["send", "come"]


static func _judge(world, defs, c: Dictionary) -> void:
	_unpetition(world, c)
	if _came(world, c):
		c.res = "kept"
		_kept(world, defs, c, _pact(world, c))
		return
	c.res = "broken"
	var ans := String(c.ans)
	c["why"] = "refused" if ans == "refuse" else ("late" if ans in ["send", "come"] else "absent")
	var hd = world.entities.get(int(c.hd)) if int(c.hd) >= 0 else Lazy.l(TROUBLE).decider(world, defs, String(c.d))
	_failed(world, defs, c, hd)


## A word broken: the event (Repute's faithless) and the pact's own count (`Pacts.broke_word`: why
## "levy" for a levy refused or not sent, else "defend"; two end the pact).
static func _failed(world, defs, c: Dictionary, hd) -> void:
	world.record("defend_failed", [hd.id] if hd != null else [], {"call": int(c.id), "p": String(c.p), "d": String(c.d), "k": String(c.k),
			"why": String(c.why), "nm": String(c.nm)}, _mine(world, c))
	var pact := _pact(world, c)
	if not pact.is_empty():
		Lazy.l(LINK).broke_word(world, defs, pact, String(c.d), "levy" if String(c.k) == "levy" else "defend")


static func _kept(world, defs, c: Dictionary, pact: Dictionary) -> void:
	var who := []
	if int(c.pc) == 1 and _came(world, c):
		who.append(world.pc)
	for id in c.ids:
		var e = world.entities.get(int(id))
		if e != null and e.alive and int(c.there) == 1 and not int(id) in who:
			who.append(int(id))
	world.record("defend_kept", who, {"call": int(c.id), "p": String(c.p), "d": String(c.d), "k": String(c.k), "n": who.size(),
			"nm": String(c.nm)}, _mine(world, c))
	if not pact.is_empty():
		Lazy.l(LINK).kept_word(world, defs, pact, String(c.d))


## The band is over at the place (paid, broken by day, gone, its raid done): the calls close. Those
## who came before it struck kept their word; nobody else broke theirs ("stood down"). The band sent
## goes home.
static func _close(world, defs, c: Dictionary) -> void:
	if c.has("closed"):
		return
	c["closed"] = 1
	if String(c.res) == "":
		if _came(world, c):
			c.res = "kept"
			_kept(world, defs, c, _pact(world, c))
		else:
			c.res = "stood"
			if String(c.ans) in ["send", "come"] or int(c.pc) == 1:
				world.record("defend_stood", [], {"call": int(c.id), "p": String(c.p), "d": String(c.d), "nm": String(c.nm)}, _mine(world, c))
	_unpetition(world, c)
	var g = world.entities.get(int(c.tg))
	var Trip = Lazy.l(TRIP)
	if Trip.is_trip(g) and g.alive:
		Trip.finish(world, defs, g, "released" if c.has("sh") else String(c.res))   # 0.80: sent home by those they came to help
	_drop(world, c)


## The player's card for this call comes down unanswered (the band struck, or is gone).
static func _unpetition(world, c: Dictionary) -> void:
	var pc = world.pc_entity()
	var pet: Dictionary = pc.ai.get("petition", NONE) if pc != null else NONE
	if String(pet.get("kind", "")) == KIND and int(pet.get("call", -1)) == int(c.id):
		pc.ai.erase("petition")
		if String(c.ans) == "":
			c.ans = "lapse"


## Story, at a band's end (and the hour's look, in case): the calls for it close.
static func band_over(world, defs, place: String, on: Dictionary) -> void:
	for c in calls_for(world, place, int(on.id)):
		_close(world, defs, c)


# --- the clock -------------------------------------------------------------------------------------------------------

## Story's hour: a petition waiting for the player comes; a call whose band is gone or leaving closes.
static func hour(world, defs) -> void:
	var l := calls(world)
	if l.is_empty():
		return
	var Story = Lazy.l(STORY)
	for c in l.duplicate():
		var on: Dictionary = Story._on(world, String(c.p), int(c.on))
		if on.is_empty() or String(on.get("stage", "")) == "leaving":
			_close(world, defs, c)
			continue
		if int(c.get("wait", 0)) == 1 and String(c.ans) == "":
			var head = Lazy.l(TROUBLE).decider(world, defs, String(c.d))
			if head != null and head.id == world.pc:
				deliver(world, defs, c)
			else:
				c.erase("wait")
				_put(world, defs, c)


## A game minute (Sim.step): the player who said they'd come, arriving in time. A band only told of
## is made people then, so the fight is live.
static func minute(world, defs) -> void:
	var l := calls(world)
	if l.is_empty():
		return
	for c in l:
		if int(c.pc) != 1 or int(c.pct) == 1 or String(c.res) != "" or not pc_at(world, String(c.p)):
			continue
		c.pct = 1
		world.record("defend_there", [world.pc], {"call": int(c.id), "p": String(c.p), "d": String(c.d), "n": 1, "pc": 1}, true)
		var Story = Lazy.l(STORY)
		var on: Dictionary = Story._on(world, String(c.p), int(c.on))
		if not on.is_empty() and bool(on.get("told", false)) and String(on.get("stage", "")) in ["camped", "raid"]:
			Story.make_real(world, defs, String(c.p), on)


# --- 0.80: orders to those sent ---------------------------------------------------------------------------------------
# The designer (day 409, two villages sent fighters against the Wolfscar band): "there was no way for me to
# lead those bands out, just my own. Maybe if someone sends people to aid me I should be able to give them
# orders? Follow me, defend the homestead, go home, that sort of thing."
#
# A band sent to stand with a place (the march above, a trip band of kind "defend") takes orders, while it
# is there, from anyone who lives at that place (parity: the player as anyone; command `order {o, band}`):
#   - **follow** (Follow me): they keep with the one who gave it, in the column of their own band (March),
#     come out with them, fight their fights (Sally.on_engage) and take their place in their side's
#     formation (Formations.leader_of: that one leads them now); they heed that one's band order (Orders.heed:
#     Wait, Make camp, Free time keep them by the spot; Feed yourselves has them eat and gather near).
#   - **defend** (Defend <place>): what they came for, and the order they arrive under: they wait by the
#     stores and fight when the band strikes (`foe_near`).
#   - **home** (Go home): they go home. Their word was kept if they had come (they stood with them and were
#     let go: `defend_kept`, the pact's `kept_word`), never broken; the trip ends "released". Sent home while
#     the band is still to strike, each of them thinks SENT_BACK the less of the one who sent them back
#     (they marched all that way for nothing); once it has struck, nothing.
# An NPC head (`npc_lead`) keeps it simple: going out against the band (a sally), the aid defending there
# follows them; back, they defend again.
#
# State, words and whole numbers on the trip band's `ai.trip` (no format change): `ao` "follow" (absent:
# defend), `ab` the one they follow. Nothing runs without a call.

const AID_ORDERS := ["follow", "defend", "home"]   # vocabulary: the screen's too
const SENT_BACK := -2.0     # regard lost by each of those sent home before the band strikes, for the one who sent them
const FOLLOW_AWAY := 16     # under Follow me, those further than this from the place's area don't count in its clash off the eyes


## The bands sent to stand with `place` now there, in call order (trip groups).
static func aid_bands(world, place: String) -> Array:
	var out := []
	for c in calls(world):
		if String(c.p) != place or int(c.there) != 1 or c.has("closed"):
			continue
		var g = world.entities.get(int(c.tg))
		if Lazy.l(TRIP).is_trip(g) and g.alive and String(Lazy.l(TRIP).state(g).get("stage", "")) == "there":
			out.append(g)
	return out


## Those of the aid bands at `who`'s place `who` could give orders to (trip groups).
static func aid_for(world, who) -> Array:
	if who == null or not who.alive or calls(world).is_empty():
		return NO_LIST
	var home := Places.home_id(world, who)
	return aid_bands(world, home) if home != "" else NO_LIST


## The aid band `e` is of (leading or following), or null.
static func aid_band_of(world, e):
	var Trip = Lazy.l(TRIP)
	var g = Trip.band_of(world, e)
	return g if g != null and g.alive and String(Trip.state(g).get("k", "")) == KIND else null


## Who `lead` (the leader of a band sent to help) follows under Follow me, or null: alive, on the map,
## still of the place they came to.
static func commander_of(world, lead):
	if lead == null or not lead.ai.has("sally"):
		return null
	var s: Dictionary = lead.ai.sally
	if String(s.get("tk", "")) != KIND:
		return null
	var g = world.entities.get(int(s.get("g", -1)))
	if g == null or not g.alive:
		return null
	var tr: Dictionary = g.ai.get("trip", NONE)
	if String(tr.get("ao", "")) != "follow" or String(tr.get("stage", "")) != "there":
		return null
	var c = world.entities.get(int(tr.get("ab", -1)))
	if c == null or not c.alive or c.kind != "person" or c.pos == null or c == lead or Places.home_id(world, c) != String(tr.get("to", "")):
		return null
	return c


## Who `e` follows as one of a band sent to help, under Follow me (its leader, or one of its followers), or null.
static func commander_for(world, e):
	if e == null:
		return null
	if e.ai.has("sally"):
		return commander_of(world, e)
	if e.ai.has("follow"):
		return commander_of(world, world.entities.get(int(e.ai.follow.get("l", -1))))
	return null


## The order an aid band is under: "follow" (and whom: `aid_commander`) or "defend".
static func aid_word(world, g) -> String:
	var l = Lazy.l(TRIP).leader(world, g)
	return "follow" if commander_of(world, l) != null else "defend"


static func aid_commander(world, g):
	return commander_of(world, Lazy.l(TRIP).leader(world, g))


## March: everyone of the aid bands following `head` (each band's leader, then its followers).
static func aid_column(world, head) -> Array:
	var l := calls(world)
	if l.is_empty():
		return NO_LIST
	var out := []
	for c in l:
		var g = world.entities.get(int(c.tg))
		if g == null or not g.alive:
			continue
		var lead = Lazy.l(TRIP).leader(world, g)
		if commander_of(world, lead) != head:
			continue
		out.append(lead)
		out.append_array(Lazy.l("res://sim/systems/orders.gd").following(world, lead))
	return out


## Why `who` can't give the aid band `gid` order `k` now ("" if they can).
static func aid_refusal(world, defs, who, gid: int, k: String) -> String:
	if not k in AID_ORDERS:
		return "There's no such order."
	var Trip = Lazy.l(TRIP)
	var g = world.entities.get(gid)
	if not Trip.is_trip(g) or not g.alive or String(Trip.state(g).get("k", "")) != KIND:
		return "They aren't here to help."
	var tr: Dictionary = Trip.state(g)
	var c := by_id(world, int(tr.get("call", -1)))
	if c.is_empty() or c.has("closed"):
		return "Their stay is over."
	var you: bool = who != null and who.id == world.pc
	if who == null or not who.alive or who.kind != "person":
		return "Nobody to give it."
	if Places.home_id(world, who) != String(tr.get("to", "")):
		return "They came to help %s: only its people give them orders." % Places.label(world, String(tr.get("to", "")))
	if who.in_break:
		return "Not in your right mind." if you else "%s isn't in their right mind." % who.name
	if String(tr.get("stage", "")) != "there":
		return "They're still on the road."
	var l = Trip.leader(world, g)
	if l == null or not l.alive or not l.ai.has("sally"):
		return "Nobody leads them."
	var cmd = commander_of(world, l)
	if (k == "follow" and cmd == who) or (k == "defend" and cmd == null):
		return "They're doing that already."
	if k == "follow":
		if who.pos == null or l.pos == null or Lazy.l(COMBAT).dist(who.pos, l.pos) > Lazy.l(SALLY).CALL_REACH:
			return "Too far off: go to them first." if you else "Too far off."
	return ""


## Command `order {o, band}` (`who` gives it): the aid band `gid` under order `k` from now. "" or why not.
static func aid_order(world, defs, who, gid: int, k: String) -> String:
	var why := aid_refusal(world, defs, who, gid, k)
	if why != "":
		return why
	var Trip = Lazy.l(TRIP)
	var g = world.entities[gid]
	var tr: Dictionary = Trip.state(g)
	var c := by_id(world, int(tr.get("call", -1)))
	var l = Trip.leader(world, g)
	var fs: Array = Lazy.l("res://sim/systems/orders.gd").following(world, l)
	var them: Array = [l]
	them.append_array(fs)
	var ids: Array = [who.id]
	ids.append_array(them.map(func(p): return int(p.id)))
	var data := {"o": k, "n": them.size(), "p": String(tr.get("to", "")), "d": String(tr.get("p", "")), "call": int(c.id)}
	if k == "home":
		var past: bool = String(c.get("res", "")) != ""
		data["past"] = 1 if past else 0
		world.record("aid_order", ids, data, _mine(world, c))
		if not past:
			for p in them:
				Social.shift(world, p.id, who.id, SENT_BACK)
		c["sh"] = who.id
		_close(world, defs, c)
		return ""
	if k == "follow":
		tr["ao"] = "follow"
		tr["ab"] = who.id
	else:
		tr.erase("ao")
		tr.erase("ab")
	var Rouse = Lazy.l("res://sim/systems/rouse.gd")
	for p in them:   # (a new order: whatever they were about, they turn to it; following, sleepers are called up)
		if k == "follow" and Rouse.asleep(p):
			Rouse.wake(world, defs, p, who, true)
		p.ai["next_think"] = 0
		p.ai["idle_until"] = 0
		if p.combat.is_empty() and p.action != null and String(p.action.type) in ["walk", "work"]:
			p.action = null
	Lazy.l("res://sim/systems/formations.gd").forget()   # (who leads them in a fight)
	world.record("aid_order", ids, data, _mine(world, c))
	return ""


## AI.tick_begin: the leader of a band sent to help, under Follow me, a minute at a time (as a
## follower's: Sally.follow_tick). True when it took the minute; false: their own think (defending).
static func aid_minute(world, defs, e) -> bool:
	if e.id == world.pc or String(e.ai.sally.get("tk", "")) != KIND:
		return false
	var cmd = commander_of(world, e)
	if cmd == null or e.tier != 1 or e.pos == null or e.in_break or (e.action != null and String(e.action.type) == "sleep"):
		return false
	if Lazy.l(TRIP).follower_minute(world, defs, e, cmd, e.ai.sally):
		return true   # (eat from the pack; sleep when the one they follow does)
	e.ai["goal"] = "follow"
	var C = Lazy.l(COMBAT)
	var foe = world.entities.get(int(cmd.combat.get("target", -1))) if not cmd.combat.is_empty() else null
	if foe != null and foe.alive and foe.pos != null and C.dist(e.pos, foe.pos) <= C.NEAR:
		Lazy.l(SALLY).join(world, defs, e, cmd, foe)
		return true
	var Orders = Lazy.l("res://sim/systems/orders.gd")
	if cmd.ai.has("order") and Orders.heed(world, defs, e, cmd) == Orders.TOOK:
		return true
	if Lazy.l("res://sim/systems/march.gd").walk(world, defs, e, cmd):
		return true
	if C.dist(e.pos, cmd.pos) > Lazy.l(SALLY).FOLLOW_NEAR:   # (no place of their own to be had: beside them)
		var to: Vector2i = Places.free_beside(world, Rect2i(cmd.pos, Vector2i.ONE), e.pos)
		Lazy.l(AI_PATH)._walk(world, defs, e, to if to.x >= 0 else cmd.pos)
	return true


## Trip's hour away, the leader of a band sent to help under Follow me: an hour's walk toward the one
## they follow (the bubble's edge holds it: Raids._toward). True if it was that.
static func aid_hour(world, defs, e) -> bool:
	var cmd = commander_of(world, e)
	if cmd == null or e.pos == null:
		return false
	var Trip = Lazy.l(TRIP)
	var to: Vector2i = Trip._beside(world, cmd.pos, e.pos)
	e.pos = Lazy.l("res://sim/systems/raids.gd")._toward(world, e.pos, to, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e), defs)
	e.t2["activity"] = "travel"
	return true


## Sally.start / end, an NPC (not the player) going out against a band, and back: the aid defending
## their place follows them out; back, those following them defend again (through the command: parity).
static func npc_lead(world, defs, leader, out: bool) -> void:
	if leader == null or leader.id == world.pc or calls(world).is_empty():
		return
	var Commands = Lazy.l("res://sim/core/commands.gd")
	for g in aid_bands(world, Places.home_id(world, leader)):
		var cmd = aid_commander(world, g)
		if out and cmd == null:
			Commands.apply(world, defs, {"type": "order", "o": "follow", "band": int(g.id), "who": leader.id, "ai": true})
		elif not out and cmd == leader:
			Commands.apply(world, defs, {"type": "order", "o": "defend", "band": int(g.id), "who": leader.id, "ai": true})
