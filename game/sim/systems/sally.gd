extends RefCounted
## Lead them out (0.66; playtest: "when a band turns up... they go 'gimme money' and i say no... is
## there a way for me to lead my villagers out and attack them preemptively?"). A leader and those
## of their household who will come go out to a target together, keep together on the way, fight
## when the leader fights, and go home when it is over or called off.
##
## The piece is a leader and followers going to a target and fighting there; a band whose demand
## was refused is its first target (`lead_band`), and anything else can be one (`start` takes any
## `target` with a kind `k` and a spot `x`, `y`: 0.67's levies are meant to be one more kind).
##   - who comes (`why_not`, `followers_for`): the leader's household, in the bubble and within
##     CALL_REACH of them, grown and not old (Threat.fighter's rule for fighting at home), able
##     (not laid up, not in a break, awake, not already in a fight), not badly hurt (HP under
##     HURT_HP of their most, or HURT_WOUNDS Strength lost to wounds), and not of a mind to run
##     (their intent isn't Flee).
##   - keeping together (`follow_tick`, from AI.tick each minute): a follower walks to beside the
##     leader whenever they are more than FOLLOW_NEAR tiles off; a follower within Combat.NEAR of
##     the leader's fight joins it (on the leader's foe).
##   - the fight (`on_engage`, from Combat.engage): when the leader or one of theirs starts a fight,
##     or is set upon, the rest come to their side (Protect for those whose intent wouldn't close,
##     `answering` the friend: Combat._call_allies' way, without its draws).
##   - the end (`check`, `end`): the leader calls it off (command `recall`), or nobody of them has
##     been in a fight for QUIET_SECONDS after the fighting began, or the target is gone, or the
##     leader falls, leaves the bubble, or MOST_HOURS pass. Followers go home (`ai.homeward`: AI
##     goal `go_home`). Event `sally_over` {outcome}.
##   - an NPC head (`npc_option`, AI goal `sally`; `away` where the player can't see): one who refused a
##     band's demand weighs going out by the odds and their nature (`will`), and goes when the odds
##     are good for them: the bold sooner, the timid only far ahead. Away from the player's eyes, and
##     in a skip, it is settled by the numbers by day (`clash_by_day`, Trouble.clash's rates).
##   - a band beaten or scattered by day (`band_broken`, read by Story's hour) doesn't raid that night.
##
## State, whole numbers and words only (no format change: `ai` is free-form): the leader's `ai.sally`
## {k, p (place), on (the band's id there), g (its group), x, y (the target), t (since), f
## (followers' ids), n (how many set out), o (odds, percent), fought (1 once a blow), quiet (when
## the fighting stopped)}; a follower's `ai.follow` {l (leader), t}; after, `ai.homeward` (until
## when); the band's `on` gets `sally` (the leader's id), `fought` and `sallied`. No draw on
## world.rng but the away clash's.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Threat := preload("res://sim/systems/threat.gd")

const COMBAT := "res://sim/systems/combat.gd"
const STORY := "res://sim/systems/story.gd"
const AI := "res://sim/systems/ai.gd"
const ORDERS := "res://sim/systems/orders.gd"   # 0.79: band orders
const MARCH := "res://sim/systems/march.gd"   # 0.80: a band's loose marching order
const DEFEND := "res://sim/systems/defend.gd"   # 0.80: orders to a band sent to help
const TRIP := "res://sim/systems/trip.gd"   # 0.67: the leader's own trips (raid, caravan, hunt, patrol): target kind "trip"

const FOLLOW_NEAR := 2          # tiles: a follower keeps this close to the leader
const CALL_REACH := 24          # tiles: who hears the call to come
const MOST_HOURS := 8           # a sally out longer than this is over
const QUIET_SECONDS := 180      # nobody of them in a fight this long after the fighting began: it's over
const HURT_HP := 0.5            # under this share of their most HP: badly hurt
const HURT_WOUNDS := 2          # or this much Strength lost to wounds
const HOME_HOURS := 6           # how long the walk home is their goal
const ENGAGE_AT := 5            # tiles: an NPC leader goes for the nearest of the band this near
const LEAD_SCORE := 0.9         # an NPC leader's sally under way: above the day's work and wants
const NPC_SCORE := 0.58         # setting out: above the wants, below a pressing need and the watch
const HOME_SCORE := 0.6         # the walk home
# The will to go out (`will`): the odds' log by `decide.odds` (1.6), less WILL_BAR, plus nature. A
# plain head goes at about 1.9 to 1 by fighting strength, a bold one at 1.4, a timid one at 3.4.
const WILL_BAR := 1.0
const NATURE := {"bold": 0.5, "timid": -0.95, "ambitious": 0.2, "caring": -0.1}

const NONE := {}
const NO_LIST := []


# --- who comes ---------------------------------------------------------------------------------

## Why `e` won't come with `leader` ("" if they will): a few words, for the card. `woken`: asked
## while asleep, they would be woken by the asking (0.72.1: `take_on`), so sleep is no bar.
static func why_not(world, defs, e, leader, woken := false) -> String:
	if e == null or e == leader or e.kind != "person" or not e.alive or e.ai.has("undead") or e.ai.has("trader"):
		return "not of the household"
	var home := Places.home_id(world, leader)
	if home == "" or Places.home_id(world, e) != home:
		return "not of the household"
	if e.id == world.pc:
		return "goes their own way"   # (the player's character is never volunteered)
	if Threat.fighter(world, defs, e) <= 0.0:
		var years := float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))
		return "a child" if years < float(defs.config.chronicle.get("come_of_age_years", 18)) else "too old"
	if e.tier != 1 or e.pos == null or leader.pos == null or Lazy.l(COMBAT).dist(e.pos, leader.pos) > CALL_REACH:
		return "too far off"
	if e.in_break:
		return "not in their right mind"
	if Lazy.l("res://sim/systems/disease.gd").bedridden(defs, e):
		return "laid up"
	if badly_hurt(e):
		return "badly hurt"
	if String(e.stance.get("intent", "defensive")) == "flee":
		return "would run"
	if e.action != null and e.action.type == "sleep" and not woken:
		return "asleep"
	if not e.combat.is_empty():
		return "in a fight"
	var f: Dictionary = e.ai.get("follow", NONE)
	if not f.is_empty() and int(f.get("l", -1)) != leader.id:
		return "with someone else"
	return ""


static func badly_hurt(e) -> bool:
	return (int(e.hp_max) > 0 and float(e.hp) < float(e.hp_max) * HURT_HP) or int(e.wounds) >= HURT_WOUNDS


## Those who would come with `leader` now, in id order.
static func followers_for(world, defs, leader) -> Array:
	var out := []
	var home := Places.home_id(world, leader)
	if home == "":
		return out
	for m in Places.members(world, home):
		if why_not(world, defs, m, leader) == "":
			out.append(m)
	return out


## Those of the household who stay, each [person, why], for the card (the far off and the leader left out).
static func who_stays(world, defs, leader) -> Array:
	var out := []
	var home := Places.home_id(world, leader)
	if home == "":
		return out
	for m in Places.members(world, home):
		var why := why_not(world, defs, m, leader)
		if why != "" and why != "not of the household" and why != "too far off" and why != "goes their own way":
			out.append([m, why])
	return out


# --- the odds ------------------------------------------------------------------------------------

## What people count for in a fight (Threat.fighter: the weapon they'd fight with, their armour).
static func strength(world, defs, people: Array) -> float:
	var s := 0.0
	for p in people:
		s += Threat.fighter(world, defs, p)
	return s


## A band's strength: its living people's, or for a band told of, its numbers (Trouble.RAIDER_WORTH).
static func band_strength(world, defs, on: Dictionary) -> float:
	if bool(on.get("told", false)):
		return float(on.get("alive", on.get("n", 0))) * Lazy.l("res://sim/systems/trouble.gd").RAIDER_WORTH
	return strength(world, defs, Lazy.l(STORY)._alive_members(world, on))


## The odds of winning (Lanchester's square, as Trouble.clash): 0..1.
static func odds(ours: float, theirs: float) -> float:
	if theirs <= 0.0:
		return 1.0
	if ours <= 0.0:
		return 0.0
	return ours * ours / (ours * ours + theirs * theirs)


## How much `head` wants to go out at those odds (> 0: they go).
static func will(defs, head, ours: float, theirs: float) -> float:
	var w := float(defs.config.trouble.decide.odds) * log(maxf(0.05, ours / maxf(0.05, theirs))) - WILL_BAR
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	for t in NATURE:
		if Traits.has(defs, head, t):
			w += float(NATURE[t])
	return w


# --- the band whose demand was refused ---------------------------------------------------------

## The band at `e`'s home whose demand was refused, still to come (stage raid or raiding) and with
## people of its own; {} if none. `on_id` >= 0 asks for that one.
static func refused_band(world, e, on_id := -1) -> Dictionary:
	if e == null:
		return NONE
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return NONE
	var pe = world.entities.get(int(world.place_ids.get(home, -1)))
	if pe == null or not pe.ai.has("story"):
		return NONE
	for on in pe.ai.story.get("on", NO_LIST):
		if on_id >= 0 and int(on.id) != on_id:
			continue
		if String(on.get("stage", "")) in ["raid", "raiding"] and on.has("refused_by") and on.has("g") \
				and not Lazy.l(STORY)._alive_members(world, on).is_empty():
			return on
	return NONE


## The band of the leader's home that `who` belongs to, if its demand was refused; {}.
static func band_of(world, leader, who) -> Dictionary:
	var on := refused_band(world, leader)
	return on if not on.is_empty() and on.get("members", NO_LIST).has(int(who.id)) else NONE


## Where the band is: its camp, else the nearest of its people to `from`.
static func band_spot(world, on: Dictionary, from = null) -> Vector2i:
	var g = world.entities.get(int(on.get("g", -1)))
	var best := Vector2i(-1, -1)
	var bd := 1 << 30
	for m in Lazy.l(STORY)._alive_members(world, on):
		if m.pos != null and from != null:
			var d: int = Lazy.l(COMBAT).dist(m.pos, from)
			if d < bd:
				bd = d
				best = m.pos
	if best.x >= 0:
		return best
	return g.pos if g != null and g.pos != null else Vector2i(-1, -1)


# --- setting out, and the end ------------------------------------------------------------------

## Whoever leads (`leader`'s own sally), or null.
static func leading(e) -> Dictionary:
	return e.ai.get("sally", NONE) if e != null else NONE


## The leader `e` follows, or null.
static func leader_of(world, e):
	if e == null or not e.ai.has("follow"):
		return null
	var l = world.entities.get(int(e.ai.follow.get("l", -1)))
	return l if l != null and l.alive and l.ai.has("sally") else null


## Why `leader` can't lead them out against the refused band ("" if they can).
static func lead_refusal(world, defs, leader, on: Dictionary) -> String:
	if leader.ai.has("sally"):
		return "You're already out with them: Go home first." if leader.id == world.pc else "%s is already out." % leader.name
	if on.is_empty():
		return "There's no band to go out against."
	if leader.pos == null or leader.tier != 1:
		return "Too far off."
	if not leader.combat.is_empty():
		return "Not in the middle of a fight."
	return ""


## Command `lead_out` (cmd.who leads): out against the refused band, with whoever will come.
static func lead_band(world, defs, leader, on_id := -1) -> String:
	var on := refused_band(world, leader, on_id)
	var why := lead_refusal(world, defs, leader, on)
	if why != "":
		return why
	var at := band_spot(world, on, leader.pos)
	var fs := followers_for(world, defs, leader)
	var g = world.entities.get(int(on.get("g", -1)))
	var target := {"k": "band", "p": String(on.get("place", Places.home_id(world, leader))), "on": int(on.id), "g": int(on.get("g", -1)),
			"x": at.x, "y": at.y, "nm": String(g.name) if g != null else ""}
	var o := odds(strength(world, defs, [leader] + fs), band_strength(world, defs, on))
	target["o"] = roundi(o * 100.0)
	var err := start(world, defs, leader, target, fs)
	if err == "":
		on["sally"] = leader.id
		on["sallied"] = 1
	return err


## The reusable piece: `leader` and `followers` go out to `target` ({k, x, y, ...}: anything else
## is kept on the leader's `ai.sally`). Records `sally`. "" or why not.
static func start(world, defs, leader, target: Dictionary, followers: Array) -> String:
	if leader.ai.has("sally"):
		return "%s is already out." % leader.name
	var s := target.duplicate(true)
	s["t"] = world.time
	s["f"] = followers.map(func(f): return int(f.id))
	s["n"] = followers.size()
	s["fought"] = 0
	leader.ai["sally"] = s
	for f in followers:
		f.ai["follow"] = {"l": leader.id, "t": world.time}
		f.ai.erase("homeward")
		f.ai["next_think"] = 0
		f.ai["idle_until"] = 0
		if f.action != null and f.action.type == "work":
			world.record("work_stopped", [f.id], {"process": f.action.process, "done": f.action.done, "why": "Went out with %s." % leader.name})
			f.action = null
		elif f.action != null and f.action.type != "sleep":
			f.action = null
	var tk := String(s.get("tk", ""))
	Lazy.l("res://sim/systems/remedies.gd").kit_up(world, defs, [leader] + followers)   # 0.89: a healing draught each as kit, a salve for the band
	if String(s.get("k", "")) != "trip":
		Lazy.l("res://sim/systems/trip_kit.gd").provision(world, defs, [leader] + followers)   # 1.2 (band_provisions): a day's food and water each from home (a trip draws its own: TripKit.pack)
	if String(s.get("k", "")) != "trip" or tk in Lazy.l(TRIP).FIGHTS or tk == "defend":
		Lazy.l("res://sim/systems/clothes.gd").set_out(world, defs, [leader] + followers)   # 0.79: armour on to go out and fight; the outfit back once home
	if String(s.get("k", "")) == "trip":
		return ""   # 0.67: a trip's setting out is its own word (systems/trip.gd: trip_out)
	Lazy.l(DEFEND).npc_lead(world, defs, leader, true)   # 0.80: an NPC going out takes the aid defending their place with them
	invite(world, defs, leader)   # 0.98: the player of the household, near, is asked along
	var who: Array = [leader.id]
	who.append_array(s.f)
	world.record("sally", who, {"place": String(s.get("p", "")), "k": String(s.get("k", "")), "nm": String(s.get("nm", "")),
			"n": followers.size(), "o": int(s.get("o", -1))}, _mine(world, leader, s))
	return ""


## Over: followers go home; for a band, what came of it. `why`: recalled, fought, gone, fell, long, away.
static func end(world, defs, leader, why: String) -> void:
	var s: Dictionary = leader.ai.get("sally", NONE)
	if s.is_empty():
		return
	leader.ai.erase("sally")
	leader.ai.erase("stand")   # 1.6 (systems/stand_by.gd)
	Lazy.l(ORDERS).on_end(world, defs, leader)   # 0.79: the band's camp taken down with it, the order gone
	var ours: Array = [leader]
	for id in s.get("f", NO_LIST):
		var f = world.entities.get(int(id))
		if f == null:
			continue
		ours.append(f)
		if f.ai.has("follow") and int(f.ai.follow.get("l", -1)) == leader.id:
			release(world, f, why == "recalled")
	if String(s.get("k", "")) == "trip":   # 0.67: what came of a trip is the trip's (systems/trip.gd)
		var tg = world.entities.get(int(s.get("g", -1)))
		if tg != null:
			Lazy.l(TRIP).on_end(world, defs, tg, why)
		return
	Lazy.l(DEFEND).npc_lead(world, defs, leader, false)   # 0.80: ...and back, they defend again
	var outcome := why
	var data := {"place": String(s.get("p", "")), "k": String(s.get("k", "")), "nm": String(s.get("nm", "")), "n": int(s.get("n", 0)), "why": why}
	if String(s.get("k", "")) == "band":
		var Story = Lazy.l(STORY)
		var on: Dictionary = Story._on(world, String(s.p), int(s.get("on", -1)))
		if not on.is_empty():
			on.erase("sally")
		var broke := band_broken(world, on, int(s.t)) if not on.is_empty() else ""
		if broke != "":
			outcome = broke
		elif why == "recalled" and int(s.get("fought", 0)) == 0:
			outcome = "called_off"
		elif int(s.get("fought", 0)) == 1:
			outcome = "held"
		if broke in ["beaten", "scattered"] and not on.is_empty():
			Story.broken_by_day(world, defs, String(s.p), on, broke)
		var lost := 0
		for o in ours:
			if not o.alive and int(o.died) >= int(s.t):
				lost += 1
		data["lost"] = lost
		data["dead"] = _band_dead(world, on) if not on.is_empty() else 0
	data["outcome"] = outcome
	var who: Array = [leader.id]
	who.append_array(s.get("f", NO_LIST))
	world.record("sally_over", who, data, _mine(world, leader, s))


## A follower let go: home they go (unless asked by the player to stand down where they are: still home).
static func release(world, f, _recalled := false) -> void:
	f.ai.erase("follow")
	f.ai.erase("stand")   # 1.6 (systems/stand_by.gd)
	if f.id == world.pc:
		return   # 0.98: the player goes their own way after (no walk home is set for them)
	if f.alive:
		f.ai["homeward"] = world.time + HOME_HOURS * Clock.HOUR
		f.ai["next_think"] = 0
		f.ai["idle_until"] = 0
		if f.combat.is_empty() and f.action != null and f.action.type == "walk":
			f.action = null


# --- one more for the band (0.72.1) ---------------------------------------------------------------
# Playtest: "'Help me with what I'm doing' should let me ask people to join my band - I had to send my
# band home, wake people up, and re-band just to get the people who were sleeping during a raid to
# come out and fight." A leader with a band takes one more on where they stand, without breaking it
# up: a sally under way (its household rule, `why_not`), or a trip's band gathering or out on the map
# (its answer, `Trip.answer`: regard, nature, fit). Asked (Requests' `help`, by anyone: parity), they
# are of the band at once, follow the leader and take their place in its formation. A sleeper of the
# leader's household may be asked while a fight is on (`fight_on`): the asking wakes them (not taken
# amiss) and they come, in one step. Rousing the house as a band's leader does the same for each
# sleeper it wakes who would come (Rouse.house). No draw: the band's own rules decide, as at setting
# out (an honour roll would turn a housemate away from the fight at the door half the time).

const WONT_FOLLOW := -10.0      # thinking this little of the leader, they won't be taken on

## The band `leader` leads that one more could join: "sally" (out, not a trip), "trip" (a trip's band,
## gathering or out on the map), or "" (none, or a trip's band beyond the map).
static func band_kind(world, leader) -> String:
	if leader == null or not leader.alive:
		return ""
	var s: Dictionary = leader.ai.get("sally", NONE)
	if not s.is_empty() and String(s.get("k", "")) != "trip":
		return "sally"
	var Trip = Lazy.l(TRIP)
	if not Trip.leads(world, leader):
		return ""
	var st := String(Trip.state(Trip.band_of(world, leader)).get("stage", ""))
	if st == "set" or (st in ["out", "there"] and not s.is_empty()):
		return "trip"
	return ""


## Whether `leader`'s band is about a fight now: a sally (out against a band), a trip that is a fight
## (a raid, a patrol, standing with a pact partner), or their home expecting a band or under attack.
static func fight_on(world, defs, leader) -> bool:
	var kind := band_kind(world, leader)
	if kind == "sally":
		return true
	if kind == "trip":
		var Trip = Lazy.l(TRIP)
		var k := String(Trip.state(Trip.band_of(world, leader)).get("k", ""))
		if k in Trip.FIGHTS or k == "defend":
			return true
	var home := Places.home_id(world, leader)
	if home != "" and not Places.is_group_home(home) and Lazy.l("res://sim/systems/strike.gd").expected(world, home):
		return true
	return leader.pos != null and Lazy.l("res://sim/systems/rouse.gd").danger(world, defs, leader)


## Why `leader` can't take `e` on now ("" if they can be asked: for a trip the answer may still be no).
## Whether `e` is of `leader`'s band already: following them out, or of the trip's band (`kind`: band_kind's).
static func in_band_of(world, leader, e, kind := "?") -> bool:
	if leader == null or e == null or e == leader:
		return false
	if int(e.ai.get("follow", NONE).get("l", -1)) == leader.id:
		return true
	if kind == "?":
		kind = band_kind(world, leader)
	return kind == "trip" and Lazy.l(TRIP).band_of(world, e) == Lazy.l(TRIP).band_of(world, leader)


static func take_on_refusal(world, defs, leader, e) -> String:
	var kind := band_kind(world, leader)
	if kind == "":
		return "You have no band out to take them on." if leader != null and leader.id == world.pc else "no band"
	if e == null or e == leader or e.kind != "person" or not e.alive:
		return "There's nobody to take on."
	if in_band_of(world, leader, e, kind):
		return "%s is with you already." % e.name
	var asleep: bool = e.action != null and e.action.type == "sleep"
	if asleep:
		var home := Places.home_id(world, leader)
		if home == "" or Places.home_id(world, e) != home:
			return "%s is asleep." % e.name
		if not fight_on(world, defs, leader):
			return "%s is asleep, and there's no fight on to wake them for." % e.name
	if Lazy.l("res://sim/systems/social.gd").opinion(world, e.id, leader.id) < WONT_FOLLOW:
		return "%s won't follow %s." % [e.name, "you" if leader.id == world.pc else leader.name]
	if kind == "sally":
		var why := why_not(world, defs, e, leader, true)
		return "" if why == "" else "%s: %s." % [e.name, _cap(why)]
	var Trip = Lazy.l(TRIP)
	var g = Trip.band_of(world, leader)
	if Trip._camp(defs, g):
		return "Ask %s to join the band itself." % e.name   # (0.92: a permanent band's trip takes only its own)
	var hard: String = Trip._cannot(world, defs, leader, e, g, String(Trip.state(g).get("k", "")))
	if hard != "":
		return "%s: %s." % [e.name, _cap(hard)]
	if leader.ai.has("sally"):   # out: within call of the leader, as at setting out
		var why: String = Trip.why_not(world, defs, e, leader)
		if why != "":
			return "%s: %s." % [e.name, _cap(why)]
	var a: Dictionary = e.ai.get("asked_join", NONE)
	if int(a.get("g", -1)) == int(g.id) and world.time - int(a.get("t", 0)) < Trip.ASK_REST:
		return "%s said no today." % e.name
	return ""


## `leader` takes `e` on (asked: Requests' `help`): {yes, why}. A trip's band asks its answer first
## (a no is kept as Trip.ask's is); a sleeper is woken only once they'd come.
static func take_on(world, defs, leader, e) -> Dictionary:
	var no := take_on_refusal(world, defs, leader, e)
	if no != "":
		return {"yes": false, "why": no, "hard": true}
	var kind := band_kind(world, leader)
	var Trip = Lazy.l(TRIP)
	var why := "one of yours"
	if kind == "trip":
		var g = Trip.band_of(world, leader)
		var ans: Dictionary = Trip.answer(world, defs, leader, e)
		world.record("trip_asked", [leader.id, e.id], {"k": String(Trip.state(g).get("k", "")), "yes": 1 if bool(ans.yes) else 0, "why": String(ans.why)}, false)
		if not bool(ans.yes):
			e.ai["asked_join"] = {"g": int(g.id), "t": world.time}
			return {"yes": false, "why": String(ans.why)}
		why = String(ans.why)
	var woke := false
	if e.action != null and e.action.type == "sleep":
		woke = Lazy.l("res://sim/systems/rouse.gd").wake(world, defs, e, leader, true)
	if kind == "trip":
		Trip.add_member(world, defs, Trip.band_of(world, leader), e)
	if leader.ai.has("sally"):
		_fall_in(world, leader, e)
	Lazy.l("res://sim/systems/formations.gd").forget()   # (who leads them, and the band's places, afresh)
	return {"yes": true, "why": why, "woke": woke}


## `e` follows `leader`'s sally from now (as `start` sets its followers going).
static func _fall_in(world, leader, e) -> void:
	var s: Dictionary = leader.ai.sally
	var f: Array = s.get("f", [])
	if not int(e.id) in f:
		f.append(int(e.id))
	s["f"] = f
	s["n"] = int(s.get("n", 0)) + 1
	e.ai["follow"] = {"l": leader.id, "t": world.time}
	e.ai.erase("homeward")
	e.ai["next_think"] = 0
	e.ai["idle_until"] = 0
	if e.action != null and e.action.type == "work":
		world.record("work_stopped", [e.id], {"process": e.action.process, "done": e.action.done, "why": "Went out with %s." % leader.name})
		e.action = null
	elif e.action != null and e.action.type != "sleep":
		e.action = null


## An NPC leader's sally takes on whoever of the household would come now and isn't with them yet
## (woken since, back from an errand): the player's asking, done by the leader's own look (parity).
static func take_on_late(world, defs, leader) -> void:
	if band_kind(world, leader) != "sally" or leader.id == world.pc:
		return
	var f: Array = leader.ai.sally.get("f", NO_LIST)
	for m in followers_for(world, defs, leader):
		if not int(m.id) in f and not m.ai.has("follow"):
			take_on(world, defs, leader, m)


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


## Whether it's over; ends it if so. True while it goes on.
static func check(world, defs, leader) -> bool:
	var s: Dictionary = leader.ai.get("sally", NONE)
	if s.is_empty():
		return false
	if not leader.alive:
		end(world, defs, leader, "fell")
		return false
	if String(s.get("k", "")) == "trip":   # 0.67: a trip has its own reach and end (days, not hours; away too)
		return Lazy.l(TRIP).check(world, defs, leader)
	if leader.tier != 1 or leader.pos == null:
		end(world, defs, leader, "away")
		return false
	if world.time - int(s.t) > MOST_HOURS * Clock.HOUR:
		end(world, defs, leader, "long")
		return false
	if String(s.get("k", "")) == "band":
		var on: Dictionary = Lazy.l(STORY)._on(world, String(s.p), int(s.get("on", -1)))
		if on.is_empty() or Lazy.l(STORY)._alive_members(world, on).is_empty():
			end(world, defs, leader, "gone")
			return false
	if int(s.get("fought", 0)) == 1:
		var any: bool = not leader.combat.is_empty()
		for id in s.get("f", NO_LIST):
			var f = world.entities.get(int(id))
			if f != null and f.alive and f.tier == 1 and not f.combat.is_empty() and f.ai.has("follow"):
				any = true
				break
		if any:
			s.erase("quiet")
		elif not s.has("quiet"):
			s["quiet"] = world.time
		elif world.time - int(s.quiet) >= QUIET_SECONDS:
			end(world, defs, leader, "fought")
			return false
	return true


static func _mine(world, leader, s: Dictionary) -> bool:
	var pc = world.pc_entity()
	return leader.id == world.pc or (pc != null and String(s.get("p", "")) != "" and Places.home_id(world, pc) == String(s.get("p", "")))


# --- on the way ---------------------------------------------------------------------------------

## A follower's minute (AI.tick, out of a fight): keep near the leader, join the leader's fight.
## True while they follow (the AI's own think waits).
static func follow_tick(world, defs, e) -> bool:
	var leader = world.entities.get(int(e.ai.follow.get("l", -1)))
	if leader == null or not leader.alive or not leader.ai.has("sally") or not (int(e.id) in leader.ai.sally.get("f", NO_LIST)):
		if leader != null and leader.ai.has("sally"):
			end(world, defs, leader, "fell" if not leader.alive else "away")
		release(world, e)
		return false
	if not check(world, defs, leader):
		return false
	if e.tier != 1 or e.pos == null or e.in_break or (e.action != null and e.action.type == "sleep"):
		return false
	if _helping(world, e, leader):
		return false   # 0.83.2: a hand promised (Talk → Help me with...): their own think keeps it, then the band's order
	if leader.ai.has("order"):   # 0.79: the band's order (camp, wait, free time, feeding themselves: systems/orders.gd)
		var r: int = Lazy.l(ORDERS).follower_minute(world, defs, e, leader)
		if r == 1:
			return true
		if r == 2:
			return false   # (free time: their own think, kept near: AI.act)
	if String(leader.ai.sally.get("k", "")) == "trip" and Lazy.l(TRIP).follower_minute(world, defs, e, leader, leader.ai.sally):
		return true   # 0.67: a long trip's sleep, food and the doing there (systems/trip.gd)
	if not e.ai.has("follow"):
		return false
	e.ai["goal"] = "follow"
	var C = Lazy.l(COMBAT)
	var M = Lazy.l(MARCH)
	var head = M.head_of(world, leader)   # 0.80: a band sent to help, under Follow me, marches with the one it follows (systems/defend.gd)
	for l in ([leader] if head == leader else [leader, head]):
		var foe = world.entities.get(int(l.combat.get("target", -1))) if not l.combat.is_empty() else null
		if foe != null and foe.alive and foe.pos != null and C.dist(e.pos, foe.pos) <= C.NEAR:
			join(world, defs, e, l, foe)
			return true
	if head != leader and head.ai.has("order") and Lazy.l(ORDERS).heed(world, defs, e, head) == Lazy.l(ORDERS).TOOK:
		return true   # (the band order of the one they follow: waiting by the camp, feeding themselves)
	if M.walk(world, defs, e, head):
		return true   # 0.80: their own place in the band's loose marching order (systems/march.gd)
	leader = head
	var Roads = Lazy.l("res://sim/systems/roads.gd")
	var d: int = C.dist(e.pos, leader.pos)
	# Where to: beside the leader, or, while the leader walks a route, beside where it ends (so they
	# go together, side by side, rather than a minute behind on the trail)
	var aim: Vector2i = leader.pos
	var la = leader.action
	if la != null and la.type == "walk" and not la.get("path", NO_LIST).is_empty() and not la.has("dir"):
		aim = Roads.dest(la)
	if d <= FOLLOW_NEAR and aim == leader.pos:
		if e.action != null and e.action.type == "walk":
			e.action = null
		return true
	var going := Vector2i(-1, -1)
	if e.action != null and e.action.type == "walk" and not e.action.path.is_empty():
		going = Roads.dest(e.action)
	if going.x >= 0 and C.dist(going, aim) <= FOLLOW_NEAR - 1:
		return true   # on the way to beside them already
	var to: Vector2i = Places.free_beside(world, Rect2i(aim, Vector2i.ONE), e.pos)
	if to.x < 0:
		to = aim
	if Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "walk_to", "x": to.x, "y": to.y, "who": e.id, "ai": true}) != "":
		e.action = null
	return true


## 0.83.2 (the designer, camped with the band: "Help me with the drying rack" was never offered to
## one of the band): one of the band who has promised a hand (Requests' `help` commit, still due) keeps
## it through their own think (AI: the commit's goal, the plan or the gathering) while the leader is
## within call and not fighting; otherwise they follow, and take it up again once back within call.
static func _helping(world, e, leader) -> bool:
	var c = e.ai.get("commit")
	if not c is Dictionary or String(c.get("kind", "")) != "help":
		return false
	if world.time >= int(c.get("until", 0)):
		# its hours up: the word kept and the building put down, as AI.choose would (the band's order
		# runs before any think, and under Make camp a build under way is the camp's own: TOOK)
		Lazy.l("res://sim/systems/ai.gd")._commitment_done(world, null, e, c)
		return false
	return leader.combat.is_empty() and leader.pos != null and Lazy.l(COMBAT).dist(e.pos, leader.pos) <= CALL_REACH


## An NPC leader's sally under way (AI goal `sally`): out to the band, and at it.
static func act_lead(world, defs, e, goal: Dictionary) -> void:
	if String(e.ai.get("sally", NONE).get("k", "")) == "trip":
		Lazy.l(TRIP).act_lead(world, defs, e)   # 0.67: to the trip's target, and its doing there
		return
	if not e.ai.has("sally"):
		if lead_band(world, defs, e, int(goal.get("on", -1))) != "":
			return
	if not check(world, defs, e):
		return
	take_on_late(world, defs, e)   # 0.72.1: anyone of the household who'd come now falls in
	var s: Dictionary = e.ai.sally
	var C = Lazy.l(COMBAT)
	if String(s.get("k", "")) == "band":
		var on: Dictionary = Lazy.l(STORY)._on(world, String(s.p), int(s.on))
		var near = null
		var bd := 1 << 30
		for m in Lazy.l(STORY)._alive_members(world, on):
			if m.pos != null and m.tier == 1:
				var d: int = C.dist(m.pos, e.pos)
				if d < bd:
					bd = d
					near = m
		if near == null:
			end(world, defs, e, "away")
			return
		if bd <= ENGAGE_AT:
			C.engage(world, defs, e, near)
			return
		s["x"] = near.pos.x
		s["y"] = near.pos.y
	var to := Vector2i(int(s.get("x", -1)), int(s.get("y", -1)))
	if to.x < 0:
		end(world, defs, e, "gone")
		return
	var spot: Vector2i = Places.free_beside(world, Rect2i(to, Vector2i.ONE), e.pos)
	Lazy.l(AI)._walk(world, defs, e, spot if spot.x >= 0 else to)
	e.ai["next_think"] = world.time + 2 * 60   # (a look every couple of minutes on the way)


## Released, homeward (AI goal `go_home`): to the warm spot at home; there, done.
static func act_home(world, defs, e) -> void:
	var home := Places.home_area(world, e)
	if home.size == Vector2i.ZERO and e.pos != null:   # 0.83.3: a home on another map: to the edge toward it, and over (Atlas.cross_home)
		var Atlas = Lazy.l("res://sim/systems/atlas.gd")
		var k: String = Atlas.away_home(world, e)
		if k != "":
			var edge: Vector2i = Atlas.edge_toward(world, k, e.pos)
			if edge.x < 0 or maxi(absi(e.pos.x - edge.x), absi(e.pos.y - edge.y)) <= 2 or not Lazy.l(AI)._walk(world, defs, e, edge):
				Atlas.cross_home(world, defs, e)   # (there, or no way there: they go)
			else:
				e.ai["homeward"] = world.time + HOME_HOURS * Clock.HOUR   # (the walk to the edge may be longer than a walk home)
			return
	if home.size == Vector2i.ZERO or home.has_point(e.pos):
		e.ai.erase("homeward")
		return
	var spot: Vector2i = Places.warm_spot(world, defs, e, home)
	if not home.has_point(spot):
		spot = home.get_center()
	Lazy.l(AI)._walk(world, defs, e, spot)


# --- the fight ----------------------------------------------------------------------------------

## Combat.engage, a fresh fight between people: those led out fight when one of theirs does.
static func on_engage(world, defs, a, b) -> void:
	for pair in [[a, b], [b, a]]:
		var friend = pair[0]
		var foe = pair[1]
		var lead = friend if friend.ai.has("sally") else leader_of(world, friend)
		if lead != null:
			var s: Dictionary = lead.ai.sally
			s["fought"] = 1
			s.erase("quiet")
			var band := _band_on(world, foe)
			if not band.is_empty():
				band["fought"] = 1
			for p in [lead] + s.get("f", NO_LIST).map(func(id): return world.entities.get(int(id))):
				if p == null or p == friend or p == foe or not p.alive or p.tier != 1 or p.pos == null or p.id == world.pc:
					continue
				if p != lead and leader_of(world, p) != lead:
					continue
				if Lazy.l(COMBAT).dist(p.pos, friend.pos) <= Lazy.l(COMBAT).NEAR:
					join(world, defs, p, friend, foe)
	for x in [a, b]:   # a band's people in a fight by day: the band's hour asks what came of it
		var band := _band_on(world, x)
		if not band.is_empty():
			band["fought"] = 1
	if not Lazy.l(DEFEND).calls(world).is_empty():
		_aid_engage(world, defs, a, b)


## 0.80: a fight of someone with a band sent to help under Follow me (the one they follow, one of that
## one's band, or one of the aid): the whole column within NEAR comes to it, as a band led out does.
static func _aid_engage(world, defs, a, b) -> void:
	var D = Lazy.l(DEFEND)
	var C = Lazy.l(COMBAT)
	for pair in [[a, b], [b, a]]:
		var friend = pair[0]
		var foe = pair[1]
		if friend.kind != "person":
			continue
		var head = D.commander_for(world, friend)
		if head == null:
			var lead = friend if friend.ai.has("sally") else leader_of(world, friend)
			head = lead if lead != null else friend
		var them: Array = D.aid_column(world, head)
		if them.is_empty():
			continue
		for p in [head] + them + Lazy.l(ORDERS).following(world, head):
			if p == null or p == friend or p == foe or not p.alive or p.tier != 1 or p.pos == null or p.id == world.pc:
				continue
			if C.dist(p.pos, friend.pos) <= C.NEAR:
				join(world, defs, p, friend, foe)


## `p` comes to `friend`'s side against `foe` (as Combat._call_allies, without the draws).
static func join(world, defs, p, friend, foe) -> void:
	var C = Lazy.l(COMBAT)
	if p.combat.has("target") or not foe.alive or foe.pos == null:
		return
	C._wake(world, p)
	C._stop(world, p)
	if not C._closes(defs, p):
		if not p.combat.has("was"):
			p.combat["was"] = p.stance.intent
		p.stance.intent = "protect"
	p.combat.erase("flight")
	p.combat.erase("hold")
	C._set_target(world, p, foe)
	if not p.combat.has("next"):
		C._enter(world, p)
	p.combat["answering"] = friend.id
	world.record("ally_joined", [p.id, friend.id], {"for": friend.id, "sally": 1}, friend.id == world.pc)


## The storyteller's band `e` is one of ({} if none): by their group's `story`.
static func _band_on(world, e) -> Dictionary:
	if e == null or e.kind != "person":
		return NONE
	var g = Lazy.l("res://sim/systems/groups.gd").group_of(world, e)
	if g == null or not g.ai.has("story"):
		return NONE
	return Lazy.l(STORY)._on(world, String(g.ai.get("story_place", "")), int(g.ai.story))


# --- what came of it ------------------------------------------------------------------------------

## What fighting since `since` did to a band of people: "beaten" (half or more of them dead, or all),
## "scattered" (half or more dead or broken and run, or its leader dead), "bloodied" (some, but it
## holds: it may still come), "held" (none), "" (no fight). Only once one of them fought (`fought`).
static func band_broken(world, on: Dictionary, since := -1) -> String:
	if on.is_empty() or bool(on.get("told", false)):
		return ""
	var members: Array = on.get("members", NO_LIST)
	if members.is_empty():
		return ""
	var alive: Array = Lazy.l(STORY)._alive_members(world, on)
	if alive.is_empty():
		return "beaten"
	if int(on.get("fought", 0)) != 1:
		return ""
	var dead: int = members.size() - alive.size()
	if dead * 2 >= members.size():
		return "beaten"
	var from: int = since if since >= 0 else int(on.get("since", 0))
	var broke := {}
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < from:
			break
		if String(ev.kind) in ["fled", "subdued"] and not ev.who.is_empty():
			var id: int = int(ev.who[0] if String(ev.kind) == "fled" else ev.who[ev.who.size() - 1])
			if members.has(id):
				broke[id] = true
	var lead = world.entities.get(int(on.get("lead", -1)))
	if (dead + broke.size()) * 2 >= members.size() or (lead != null and not lead.alive):
		return "scattered"
	return "bloodied" if dead + broke.size() > 0 else "held"


static func _band_dead(world, on: Dictionary) -> int:
	if bool(on.get("told", false)):
		return int(on.get("n", 0)) - int(on.get("alive", on.get("n", 0)))
	return on.get("members", NO_LIST).size() - Lazy.l(STORY)._alive_members(world, on).size()


# --- NPC heads ----------------------------------------------------------------------------------

## AI.choose: an NPC head in the bubble with a band whose demand they refused weighs going out
## (by day, once a band). {} or the option.
static func npc_option(world, defs, e) -> Dictionary:
	if e.ai.has("sally"):
		return {"name": "sally", "score": LEAD_SCORE}
	if e.id == world.pc or e.tier != 1 or e.in_break or Clock.daylight(world.time, defs.config.calendar) <= 0.0:
		return NONE
	var home := Places.home_id(world, e)
	var pe = world.entities.get(int(world.place_ids.get(home, -1))) if home != "" else null
	if pe == null or not pe.ai.has("story") or pe.ai.story.get("on", NO_LIST).is_empty():
		return NONE
	for on in pe.ai.story.on:
		if int(on.get("refused_by", -1)) != e.id or String(on.get("stage", "")) != "raid" or on.has("sallied") or not on.has("g"):
			continue
		var band: Array = Lazy.l(STORY)._alive_members(world, on)
		if band.is_empty() or not band.any(func(m): return m.tier == 1):
			continue
		var ours := strength(world, defs, [e] + followers_for(world, defs, e))
		if will(defs, e, ours, band_strength(world, defs, on)) > 0.0:
			return {"name": "sally", "on": int(on.id), "score": NPC_SCORE}
	return NONE


## Story's hour, a band refused by an NPC head where the player can't see it (a band told of, or
## none of its people in the bubble), by day, once: the head weighs going out, and if
## they go it is settled by the numbers (`clash_by_day`). True if they went.
static func away(world, defs, place: String, on: Dictionary) -> bool:
	if on.has("sallied") or not on.has("refused_by") or int(on.refused_by) == world.pc:
		return false
	var head = world.entities.get(int(on.refused_by))
	if head == null or not head.alive or Places.home_id(world, head) != place or head.in_break:
		return false
	var told: bool = bool(on.get("told", false))
	var band: Array = [] if told else Lazy.l(STORY)._alive_members(world, on)
	if not told and (band.is_empty() or band.any(func(m): return m.tier == 1)):
		return false   # (its people in the bubble: the head's AI goal, with people; else the numbers, even from a head in sight)
	on["sallied"] = 1
	var ours := []
	for p in Lazy.l("res://sim/systems/trouble.gd").fighters(world, defs, place):
		var m = p[1]
		if m.id == world.pc:
			continue   # 0.98 (the designer: "why no invite to the Sally?"): the player was listed in a fight they never saw: never by the numbers
		if m == head or _away_able(m):
			ours.append(m)
	if not ours.has(head):
		return false
	if will(defs, head, strength(world, defs, ours), band_strength(world, defs, on)) <= 0.0:
		return false
	var rows := []
	if told:
		for i in int(on.get("alive", on.n)):
			rows.append({"worth": Lazy.l("res://sim/systems/trouble.gd").RAIDER_WORTH, "e": null})
	else:
		for m in band:
			rows.append({"worth": Threat.fighter(world, defs, m), "e": m})
	var res := clash_by_day(world, defs, place, head, ours, rows)
	var dead := 0
	for r in rows:
		if r.has("dead"):
			dead += 1
	var n: int = rows.size()
	var outcome := ("beaten" if dead * 2 >= n else "scattered") if bool(res.won) else ("bloodied" if dead > 0 else "held")
	var Story = Lazy.l(STORY)
	if told:
		on["alive"] = n - dead
		on["lead_dead"] = 1 if rows[0].has("dead") else 0
	if bool(res.won):
		Story.broken_by_day(world, defs, place, on, outcome)
	var who: Array = [head.id]
	for m in ours:
		if m != head:
			who.append(int(m.id))
	world.record("sally_over", who, {"place": place, "k": "band", "nm": String(on.get("nm", "")) if told else _group_name(world, on),
			"n": ours.size() - 1, "why": "away", "outcome": outcome, "lost": res.our_dead.size(), "dead": dead, "away": 1},
			Lazy.l("res://sim/systems/trouble.gd")._mine(world, place))
	return true


static func _away_able(m) -> bool:
	return not m.in_break and String(m.stance.get("intent", "defensive")) != "flee" and not badly_hurt(m)


static func _group_name(world, on: Dictionary) -> String:
	var g = world.entities.get(int(on.get("g", -1)))
	return String(g.name) if g != null else ""


## A fight by day at a band's camp, by the numbers (Trouble.clash's rates, all at full: no walls, no
## sleepers): `head` leading `ours` (people) against `rows` ({worth, e}). Marks fallen rows `dead`
## (a band's person dies); ours fall or are hurt as a clash's defenders. {won, ours, our_dead, our_hurt}.
static func clash_by_day(world, defs, place: String, head, ours: Array, rows: Array) -> Dictionary:
	var c: Dictionary = defs.config.trouble.clash
	var dn := strength(world, defs, ours) * (1.0 + float(c.lead))
	var br := 0.0
	for r in rows:
		br += float(r.worth)
	var out := {"won": true, "ours": ours, "our_dead": [], "our_hurt": []}
	if br <= 0.0:
		return out
	var x := br / (dn + br)
	out.won = world.rng.randf() < odds(dn, br)
	var standing: Array = ours.duplicate()
	for r in rows:
		if standing.is_empty():
			break
		var roll: float = world.rng.randf()
		var hit_dead: bool = roll < float(c.def_death) * x * (0.5 if out.won else 1.0)
		var hit_hurt: bool = not hit_dead and roll < (float(c.def_death) + float(c.def_hurt)) * x
		if not hit_dead and not hit_hurt:
			continue
		var v = standing[world.rng.randi_range(0, standing.size() - 1)]
		if hit_dead:
			standing.erase(v)
			out.our_hurt.erase(v)
			out.our_dead.append(v)
		elif not out.our_hurt.has(v):
			out.our_hurt.append(v)
	for r in rows:
		if world.rng.randf() < float(c.raid_death) * (1.0 - x) * (1.4 if out.won else 0.6):
			r["dead"] = true
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var Injuries = Lazy.l("res://sim/systems/injuries.gd")
	for v in out.our_hurt:
		var inj: String = Injuries.random_new(world, defs, v)
		if inj != "":
			Injuries.inflict(world, defs, v, inj)
		v.hp = mini(int(v.hp), 1)
	for v in out.our_dead:
		Lazy.l(COMBAT).leave_combat(world, v)
		Needs.die(world, defs, v, "wounds", String(Places.mid(world, place)))   # 1.2 (wounds_by): the band they went against
	for r in rows:
		if r.has("dead") and r.get("e") != null and r.e.alive:
			Lazy.l(COMBAT).leave_combat(world, r.e)
			Needs.die(world, defs, r.e, "wounds", ("%s's people" % head.name) if head != null else "")
	return out


# --- asked along (0.98) ---------------------------------------------------------------------------
# The designer (playtest, a raid on their village beaten by a housemate's sally): "did the watchtower
# warn? why no invite to the Sally?" The save showed the sally settled by the numbers with the player
# listed among those who went, never asked or shown it. Now: a sally set out by someone of the player's
# household, the player near (within CALL_REACH, awake, free), asks them along (`pc.ai.sally_invite`
# {l, t, until}, event `sally_invite`, a card on the screen); away from the player's eyes it never lists
# them (`away`). Going (`answer_invite`, the `sally_join` command), the player falls in as any follower
# does (`_fall_in`: the leader's `f`, `ai.follow`), and each minute is walked to the leader's side and
# into the leader's fight (`pc_minute`, the followers' own `follow_tick`), unless the player is busy
# with something of their own (a d-pad walk, work, a lesson): fights are watched, the going is automatic.
# Ties and cost: the sally's own followers' rules and walk (follow_tick, join); one card; a dictionary on
# the player's `ai` while asked or out. No draw on world.rng.
const INVITE_MINUTES := 30   # the card stands this long, then the sally goes without them


## Asks the player along on `leader`'s sally, if the player is of the household and near enough.
static func invite(world, defs, leader) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or leader.id == world.pc or pc.ai.has("sally") or pc.ai.has("follow"):
		return
	var home := Places.home_id(world, leader)
	if home == "" or Places.home_id(world, pc) != home or pc.tier != 1 or pc.pos == null or leader.pos == null:
		return
	if Lazy.l(COMBAT).dist(pc.pos, leader.pos) > CALL_REACH or pc.in_break or not pc.combat.is_empty():
		return
	if pc.action != null and pc.action.type == "sleep":
		return
	pc.ai["sally_invite"] = {"l": leader.id, "t": world.time, "until": world.time + INVITE_MINUTES * 60}
	world.record("sally_invite", [leader.id, pc.id], {"nm": String(leader.ai.sally.get("nm", "")), "n": int(leader.ai.sally.get("n", 0))}, true)


## The invite still standing, or {} (the leader out still, the card not run out).
static func invite_of(world) -> Dictionary:
	var pc = world.pc_entity()
	var inv: Dictionary = pc.ai.get("sally_invite", NONE) if pc != null else NONE
	if inv.is_empty():
		return NONE
	var leader = world.entities.get(int(inv.get("l", -1)))
	if world.time > int(inv.get("until", 0)) or leader == null or not leader.alive or not leader.ai.has("sally"):
		pc.ai.erase("sally_invite")
		return NONE
	return inv


## The player's answer: "go" (falls in with the leader) or "stay". "" or why not.
static func answer_invite(world, defs, choice: String) -> String:
	var pc = world.pc_entity()
	var inv := invite_of(world)
	if inv.is_empty():
		return "Nobody is asking you along now."
	pc.ai.erase("sally_invite")
	if choice != "go":
		return ""
	var leader = world.entities.get(int(inv.l))
	_fall_in(world, leader, pc)
	world.record("sally_joined", [pc.id, leader.id], {}, false)
	return ""


## The player's minute out with a housemate's sally: at the leader's side and into the leader's fight,
## as a follower is (follow_tick), unless doing something of their own just now.
static func pc_minute(world, defs, pc) -> void:
	var a = pc.action
	if not pc.combat.is_empty() or (a != null and not (a.type == "walk" and not a.has("dir"))):
		return   # (a fight under way, the player's own d-pad walk, work, a lesson: theirs)
	follow_tick(world, defs, pc)
	pc.ai.erase("goal")   # (follow_tick names the AI's goal; the player has none)

