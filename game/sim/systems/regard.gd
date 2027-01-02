extends RefCounted
## 1.6 (regard_why, kindness_ideas; the designer, playing 1.5: "In the talk screen you should be able to
## see why someone likes or dislikes you. What's the plan for this?" and "The top of the kindness screen
## (since it's empty space) should give suggestions on how to make this person like you more"): what one
## person's regard of another is made of, and what would raise it now.
##
## `parts` is the one account of a regard. It keeps nothing: it reads what already moves it, and its
## parts always add up to the regard itself.
##  - Where a regard left alone comes to rest (Bent.rest_parts, Social.drift's own sum): what they think
##    of your village's ways, how yours sit with theirs, and the woods your village has cleared.
##  - What was done, from the event log with the points each deed gave (DEEDS below: gifts, favours,
##    chats, work for their household, healing, thefts, blows, words kept and broken...), as each system
##    gives them.
##  - What holds it up: a friend's floor and a housemate's (Social.drift), what they had only heard of you
##    (Repute), and a grudge's ceiling (Grudges.day).
##  - A regard fades (Social.drift), and the log forgets after World.KEEP_DAYS. So the deeds may come to
##    more than the regard: the oldest have faded first, and are counted for what is left of them. Where
##    they come to less, the rest is `other`: real, and never given a reason (the sheet says nothing of it).
##
## `ideas` is what the player could do for someone's regard now, each with the points it would really
## give (the same functions the deeds use), so what would do nothing is never among them: a chat with
## someone tired of talking, a gift they would refuse, a hand past the day's cap.
##
## Driven by: regard as it already stands (Social.opinion), the need of belonging and the wants of the
## other's village (Priorities, ChoreList), which are what the suggestions answer.
## Over-optimised: nothing here moves a regard; a player who follows every suggestion meets the same
## caps as before (a chat's thinning, a gift's memory, the day's cap on a hand lent).
## Ties and cost: read only when a Talk sheet is open or its number is held; one pass over the event log
## (a month and a half of it) and a few memoised fits. Nothing saved, nothing hourly.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const NONE := {}

const LEAST := 1.0          # a reason (or a suggestion) worth less than this isn't worth saying
const HANDS_ON := 4.0       # hours of building a suggestion counts on: an afternoon's
const SHORT_WANTS := [["water", "water"], ["food", "food"], ["fuel", "firewood"]]   # Priorities' want -> Kindness.chore_of's word


# --- what a regard is made of -------------------------------------------------------------------

## What `who`'s regard of `of` is made of: [{k, v, ...}], the biggest first, adding up to the regard.
## `k` "other" is what has no reason to show. Deeds of one kind are one part: `n` how many, `ev` the one
## that counts for most, `t` when the latest was.
static func parts(world, defs, who, of) -> Array:
	var now: float = Social.opinion(world, who.id, of.id)
	var home := {who.id: _home_entity(world, who.id), of.id: _home_entity(world, of.id)}
	for id in home.keys():
		if home[id] == null:
			home.erase(id)
	var rest: Dictionary = Lazy.l("res://sim/systems/bent.gd").rest_parts(world, defs, who.id, of.id, home, {})
	var resting := []
	for k in ["theirs", "yours", "woods"]:
		if absf(float(rest[k])) > 0.0:
			resting.append({"k": k, "v": float(rest[k])})
	var done := deeds(world, defs, who, of)   # oldest first
	var left: float = now - _sum(resting) - _sum(done)
	# What has faded: the oldest first, and then the pull of the two villages' ways, not yet all felt.
	left = _fade(done, left)
	left = _shrink(resting, left)
	var held := []
	for h in _holds(world, defs, who, of, now, maxf(0.0, _sum(resting))):
		if absf(left) < 0.001 or signf(float(h.v)) != signf(left):
			continue
		var v: float = signf(left) * minf(absf(left), absf(float(h.v)))
		h["v"] = v
		held.append(h)
		left -= v
	var by_kind := {}
	for d in done:
		if absf(float(d.v)) < 0.001:
			continue
		var key: String = "%s%s" % [d.k, "+" if float(d.v) > 0.0 else "-"]
		if not by_kind.has(key):
			by_kind[key] = {"k": d.k, "v": 0.0, "n": 0, "ev": d.ev, "best": 0.0, "t": int(d.ev.t)}
		var g: Dictionary = by_kind[key]
		g.v += float(d.v)
		g.n += 1
		g.t = maxi(int(g.t), int(d.ev.t))
		if absf(float(d.v)) >= float(g.best):
			g.best = absf(float(d.v))
			g.ev = d.ev
	var out: Array = resting.filter(func(p): return absf(float(p.v)) >= 0.001) + held + by_kind.values()
	if absf(left) >= 0.001:
		out.append({"k": "other", "v": left})
	out.sort_custom(func(a, b): return absf(float(a.v)) > absf(float(b.v)) or (absf(float(a.v)) == absf(float(b.v)) and String(a.k) < String(b.k)))
	return out


## The parts worth saying, the biggest first: at most `most`, none under LEAST, never "other".
static func reasons(world, defs, who, of, most := 3) -> Array:
	var out := []
	for p in parts(world, defs, who, of):
		if String(p.k) != "other" and absf(float(p.v)) >= LEAST and out.size() < most:
			out.append(p)
	return out


static func _sum(list: Array) -> float:
	var s := 0.0
	for p in list:
		s += float(p.v)
	return s


## Takes `left` out of the parts pulling the other way, the oldest first; what is still left over.
static func _fade(done: Array, left: float) -> float:
	for d in done:
		if absf(left) < 0.001:
			return 0.0
		if signf(float(d.v)) == signf(left) or float(d.v) == 0.0:
			continue
		var by: float = signf(left) * minf(absf(left), absf(float(d.v)))
		d.v = float(d.v) + by
		left -= by
	return left


## The same of the resting parts, all of them alike.
static func _shrink(resting: Array, left: float) -> float:
	var against := 0.0
	for p in resting:
		if signf(float(p.v)) != signf(left):
			against += absf(float(p.v))
	if against < 0.001 or absf(left) < 0.001:
		return left
	var share: float = minf(1.0, absf(left) / against)
	for p in resting:
		if signf(float(p.v)) != signf(left):
			p.v = float(p.v) * (1.0 - share)
	return left - signf(left) * against * share


## The place (or band) entity someone belongs to, as Social.drift finds it (null: none).
static func _home_entity(world, id: int):
	for b in world.bond_index().get(id, []):
		if int(b.a) != id or String(b.type) == "friend":
			continue
		var o = world.entities.get(int(b.b))
		if o != null and (o.kind == "place" or o.kind == "group"):
			return int(b.b)
	return null


## What holds a regard where it is beside what was done: [{k, v}], the most it can account for each.
static func _holds(world, defs, who, of, now: float, rest: float) -> Array:
	var out := []
	var grudge: Dictionary = Lazy.l("res://sim/systems/grudges.gd").between(world, who.id, of.id)
	if not grudge.is_empty():
		out.append({"k": "grudge", "v": -100.0})
	if now > 0.0:
		if not Social.bonds_between(world, who.id, of.id, "partner").is_empty():
			out.append({"k": "partner", "v": 100.0})
		if not Social.bonds_between(world, who.id, of.id, "parent").is_empty():
			out.append({"k": "family", "v": 100.0})
		if not Social.bonds_between(world, who.id, of.id, "friend").is_empty():
			out.append({"k": "friend", "v": maxf(0.0, Social.FRIEND_FLOOR - rest)})
		elif Places.home_id(world, who) != "" and Places.home_id(world, who) == Places.home_id(world, of):
			out.append({"k": "home", "v": maxf(0.0, Social.HOME_FLOOR - rest)})
	var Repute = Lazy.l("res://sim/systems/repute.gd")
	if not Repute.cfg(defs).is_empty():
		var hs = who.ai.get(Repute.HS, NONE)
		var most := float(Repute.cfg(defs).first_most)
		var v: float = float(hs.get(str(of.id), 0)) / 10.0 if hs.has(str(of.id)) else clampf(Repute.hearsay(world, defs, who, of.id), -most, most)
		if v != 0.0:
			out.append({"k": "heard", "v": v, "deed": _heard_most(world, defs, who, of, signf(v))})
	return out


## The name of `of`'s that counts for most with `who`, of those pulling `way` ("" none).
static func _heard_most(world, defs, who, of, way: float) -> String:
	var Repute = Lazy.l("res://sim/systems/repute.gd")
	var best := ""
	var most := 0.0
	for it in who.ai.get("news", []):
		if String(it.k) == Repute.KIND and int(it.get("a", -1)) == of.id:
			var v: float = Repute.value(world, defs, who, String(it.s), Repute.piece_n(world, it)) * way
			if v > most:
				most = v
				best = String(it.s)
	return best


# --- what was done ------------------------------------------------------------------------------

## Everything in the log `of` did that moved `who`'s regard of them: [{k, v, ev}], the oldest first.
static func deeds(world, defs, who, of) -> Array:
	var out := []
	var home := Places.home_id(world, who)
	var chat := Social.chat_gain(world, defs, who, of, 1.0)
	var hands := {}   # day -> the points of hands lent that day so far (Kindness.HAND_DAY_CAP)
	for ev in world.events:
		if not DEEDS.has(ev.kind) or ev.who.is_empty():
			continue
		var d: Dictionary = _deed(world, defs, ev, who.id, of.id, home, chat, hands)
		if not d.is_empty() and float(d.v) != 0.0:
			d["ev"] = ev
			out.append(d)
	return out


const DEEDS := {"gift": 1, "favour": 1, "chatted": 1, "lent_a_hand": 1, "built": 1, "healer_thanked": 1, "theft": 1, "boat_taken": 1,
	"assaulted": 1, "raided": 1, "raid_foiled": 1, "kept_word": 1, "promise_broken": 1, "pledge_kept": 1, "pledge_broken": 1, "help_answered": 1,
	"taught": 1, "learned": 1, "learned_recipe": 1, "learned_spell": 1, "practised": 1, "obligation_broken": 1, "witnessed_dark": 1, "traded": 1, "visit": 1, "went_to_see": 1, "hosted": 1, "feast": 1, "shared_kill": 1}


## One event as {k, v} for `who`'s regard of `of`, or {}: the points are the giving systems' own.
static func _deed(world, defs, ev: Dictionary, who: int, of: int, home: String, chat: float, hands: Dictionary) -> Dictionary:
	var by := int(ev.who[0])
	var to: int = int(ev.who[1]) if ev.who.size() > 1 else -1
	var d: Dictionary = ev.data
	var theirs: bool = home != "" and String(d.get("place", "")) == home   # (done to, or for, their household)
	match String(ev.kind):
		"gift":
			if by == of and to == who:
				return {"k": "gift", "v": float(d.get("warmth", 0.0))}
		"favour":
			if by == of and to == who:
				return {"k": "favour", "v": float(d.get("warmth", 0.0))}
		"chatted":
			if (by == of and to == who) or (by == who and to == of):
				return {"k": "chat", "v": chat * Social.chat_weight_of(int(d.get("n", 1)) - 1)}
		"lent_a_hand":
			if by == of and theirs and bool(d.get("thanked", false)):
				var K = Lazy.l("res://sim/systems/kindness.gd")
				var day := Clock.day(int(ev.t))
				var v: float = minf(K.HAND_HARVEST if String(d.get("work", "")) == "harvest" else K.HAND_TEND, K.HAND_DAY_CAP - float(hands.get(day, 0.0)))
				hands[day] = float(hands.get(day, 0.0)) + v
				return {"k": "hand", "v": v}
		"built":
			if of == world.pc and theirs and int(d.get("pc", 0)) > 0:
				return {"k": "built", "v": float(d.pc)}
		"healer_thanked":
			var I = Lazy.l("res://sim/systems/injuries.gd")
			if to == of and by == who:
				return {"k": "healed", "v": I.THANKS_PATIENT}
			if to == of and theirs:
				return {"k": "healed_kin", "v": I.THANKS_HOUSEHOLD}
		"theft", "boat_taken":
			if by != of or not theirs:
				return NONE
			var T = Lazy.l("res://sim/systems/theft.gd")
			var anger: float = T.boat_anger(defs, String(d.type)) if String(ev.kind) == "boat_taken" else T._anger(defs, d.get("items", NONE))
			if ev.who.slice(1).has(who):
				return {"k": "theft", "v": -anger}
			if bool(d.get("seen", false)):
				return {"k": "theft", "v": -anger * T.HEARD_SHARE}
			if d.get("suspected", false):
				return {"k": "suspect", "v": -anger * T.SUSPECT_SHARE}
		"assaulted":
			if by != of:
				return NONE
			var C = Lazy.l("res://sim/systems/combat.gd")
			if to == who:
				return {"k": "blow", "v": -float(C.ASSAULT_VICTIM)}
			if theirs:
				return {"k": "blow_kin", "v": -float(C.ASSAULT_HOUSEHOLD)}
			if ev.who.slice(2).has(who):
				return {"k": "blow_seen", "v": -float(C.ASSAULT_WITNESS)}
		"raided":
			if by == of and home != "" and String(d.get("from", "")) == home:
				return {"k": "raid", "v": -float(Lazy.l("res://sim/systems/raids.gd").RESENTMENT)}
		"raid_foiled":
			if to == of and theirs:
				return {"k": "foiled", "v": float(Lazy.l("res://sim/systems/raids.gd").THANKS_FIRST)}
		"kept_word":
			if by == of and to == who:
				return {"k": "kept", "v": 5.0}
		"promise_broken":
			if by == of and to == who:
				return {"k": "broke", "v": -5.0}
		"pledge_kept", "pledge_broken":
			if by != of or not (to == who or theirs):
				return NONE
			var A = Lazy.l("res://sim/systems/asks.gd")
			var svc: Dictionary = Lazy.l("res://sim/systems/services.gd").cfg(defs) if d.has("svc") else NONE
			if String(ev.kind) == "pledge_kept":
				return {"k": "kept", "v": float(svc.get("regard_asked", A.WARM_KEPT)) if to == who else float(svc.get("regard_house", A.WARM_KEPT_HOUSE))}
			return {"k": "broke", "v": -(float(svc.get("broken_asked", A.COLD_BROKEN)) if to == who else float(svc.get("broken_house", A.COLD_HOUSE)))}
		"help_answered":
			if by != of or not (to == who or theirs):
				return NONE
			var A2 = Lazy.l("res://sim/systems/asks.gd")
			var choice := String(d.get("choice", ""))
			if to != who:
				return {"k": "unanswered", "v": -A2.COLD_HOUSE} if choice == "lapse" else NONE
			match choice:
				"go":
					return {"k": "helped", "v": A2.WARM_YES}
				"little":
					return {"k": "helped", "v": A2.WARM_KEPT * 0.5}
				"no":
					return {"k": "refused", "v": -A2.COLD_NO}
				"lapse":
					return {"k": "unanswered", "v": -A2.COLD_LAPSE}
				"passed":
					return NONE
			return {"k": "helped", "v": A2.WARM_KEPT}
		"taught":
			if by == of and to == who:
				return {"k": "taught", "v": 1.0}
		"learned", "learned_recipe", "learned_spell":   # 1.6 (systems/gratitude.gd): something they didn't know, and what it was worth to them
			if by == who and to == of:
				return {"k": "learned", "v": float(d.get("w", 0))}
		"practised":
			if to == who and by == of:
				return {"k": "lesson", "v": float(d.get("pleased", 0.0))}
		"obligation_broken":
			if by == of and to == who and defs.has("bonds", String(d.get("type", ""))):
				return {"k": "broke", "v": float(defs.get_def("bonds", String(d.type)).get("on_broken_obligation", NONE).get("wronged_opinion", -10.0))}
		"witnessed_dark":
			if by == who and to == of:
				return {"k": "dark", "v": float(Lazy.l("res://sim/systems/dark.gd").WITNESS_OPINION)}
		"traded":
			if (by == of and to == who) or (by == who and to == of):
				return {"k": "traded", "v": float(defs.config.trade.trade_opinion)}
		"visit", "went_to_see":   # (1.6: a villager's call on another)
			if (by == who and to == of) or (by == of and to == who):
				return {"k": "visit", "v": float(Lazy.l("res://sim/systems/kindness.gd").CALL_WARMTH)}
		"hosted":
			if by == who and to == of:
				var H = Lazy.l("res://sim/systems/hospitality.gd")
				return {"k": "hosted", "v": float({"bed": H.BED_REGARD, "food": H.FOOD_REGARD, "water": H.WATER_REGARD}.get(String(d.get("what", "")), 0.0))}
		"feast":
			if ev.who.has(who) and ev.who.has(of):
				return {"k": "feast", "v": float(Lazy.l("res://sim/systems/comfort.gd").FEAST_REGARD)}
		"shared_kill":
			if by == of and home != "" and home == Places.home_id(world, world.entities.get(of)):
				return {"k": "meat", "v": float(Lazy.l("res://sim/systems/kill_share.gd").WARMTH)}
	return NONE


# --- what would raise it now ----------------------------------------------------------------------

## What `pc` could do for `who`'s regard now, the most use first: [{k, v, ...}], `v` the points it would
## really give, none under LEAST. `have` is false where the player would have to fetch something first.
## `skip` (item, grade) -> bool: a gift they wouldn't part with (worn, or in hand).
static func ideas(world, defs, pc, who, skip := Callable()) -> Array:
	var out := []
	if who == null or not who.alive or who.kind != "person" or who.id == pc.id:
		return out
	var K = Lazy.l("res://sim/systems/kindness.gd")
	var A = Lazy.l("res://sim/systems/asks.gd")
	var awake: bool = who.action == null or String(who.action.type) != "sleep"
	var home := Places.home_id(world, who)
	var mine := Places.home_id(world, pc)
	var abroad: bool = home != "" and home != mine
	if int(pc.ai.get("petition", NONE).get("from", -1)) == who.id:
		out.append({"k": "asked", "v": A.WARM_YES + A.WARM_KEPT, "have": true})
	if int(pc.ai.get("pledge", NONE).get("for", -1)) == who.id:
		out.append({"k": "pledged", "v": A.WARM_KEPT, "have": true})
	if abroad and float(pc.skills.get("medicine", 0.0)) >= 1.0 and (not Lazy.l("res://sim/systems/injuries.gd").treatable_by(world, defs, pc, who).is_empty()
			or not Lazy.l("res://sim/systems/disease.gd").treatable_by(world, defs, pc, who).is_empty()):
		out.append({"k": "treat", "v": Lazy.l("res://sim/systems/injuries.gd").THANKS_PATIENT, "have": true})
	for f in K.favours(world, defs, pc, who):
		out.append({"k": "favour", "v": K.favour_warmth(world, defs, pc, who, String(f.id)), "id": String(f.id), "have": String(f.why) == ""})
	if awake and Social.opinion(world, who.id, pc.id) >= K.GIFT_REFUSED_BELOW:
		var best := []
		for g in K.gifts(world, defs, pc, who):
			if (best.is_empty() or float(g[2]) > float(best[2])) and not (skip.is_valid() and bool(skip.call(String(g[0]), int(g[3])))):
				best = g
		if not best.is_empty():
			out.append({"k": "gift", "v": float(best[2]), "item": String(best[0]), "q": int(best[3]), "have": true})
	if awake:
		out.append({"k": "chat", "v": Social.chat_gain(world, defs, who, pc, Social.chat_weight_of(Social.chats_between(world, who, pc))), "have": true})
	if abroad and not Places.is_group_home(home) and world.place_ids.has(home):
		_hands_wanted(world, defs, pc, who, home, K, out)
	out = out.filter(func(i): return float(i.v) >= LEAST)
	for i in out.size():
		out[i]["i"] = i
	out.sort_custom(func(a, b): return float(a.v) > float(b.v) or (float(a.v) == float(b.v) and (a.have and not b.have or (a.have == b.have and int(a.i) < int(b.i)))))
	return out


## The hands their village wants: something raised there, what it is short of, and a chore nobody is on,
## within what is left of the day's cap on work for a household (Kindness.lent_a_hand).
static func _hands_wanted(world, defs, _pc, who, home: String, K, out: Array) -> void:
	var Building = Lazy.l("res://sim/systems/building.gd")
	for pl in world.plans:
		if String(world.map.place_at(Vector2i(pl.pos[0], pl.pos[1])).get("id", "")) != home or not Building.missing(defs, pl).is_empty():
			continue
		var h: float = minf(HANDS_ON, Building.hours_left(defs, pl))
		out.append({"k": "build", "v": K.built_regard(h * Clock.HOUR, 0.0), "type": String(pl.type), "have": true, "place": home})
		break
	var given = who.ai.get("helped", NONE).get(str(_pc.id))
	var room: float = K.HAND_DAY_CAP - (float(given[1]) if given is Array and int(given[0]) == Clock.day(world.time) else 0.0)
	var hand: float = minf(K.HAND_TEND, room)
	var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, who)
	var short := []
	for w in SHORT_WANTS:
		if pri.has(w[0]) and float(pri[w[0]].get("u", 0.0)) > 0.0:
			short.append([float(pri[w[0]].u), w[1]])
	short.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	if not short.is_empty():
		out.append({"k": "short", "v": hand, "what": short[0][1], "have": false, "place": home})
	var ChoreList = Lazy.l("res://sim/systems/chore_list.gd")
	for c in ChoreList.now(world, defs, home):
		if String(c.id) == "fire" and ChoreList.on_it(world, defs, home, c).is_empty():
			out.append({"k": "fire", "v": hand, "have": false, "place": home})
			break
	for c in ChoreList.now(world, defs, home):
		if String(c.id).begins_with("harvest") and ChoreList.on_it(world, defs, home, c).is_empty():
			out.append({"k": "harvest", "v": minf(K.HAND_HARVEST, room), "have": true, "place": home})
			break
