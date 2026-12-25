extends RefCounted
## Waking people (0.45; playtest: "Need a button to wake people up if they're asleep, for bandit
## raids"). Raiders set out to arrive while households sleep (Raids.SET_OUT_HOURS), and a
## sleeper sees nothing (Combat.watch passes them by): only a blow woke them, so a household
## slept through a raid on its own yard. Now:
##
##  - **Wake** (`wake {of}`): beside a sleeper, shake them awake. They wake as tired as they
##    were (the sleep simply ends), a little groggy (`GROGGY_REST` off rest) and put out
##    (`WOKEN_MOOD` for `WOKEN_HOURS`); woken for nothing, they think a little less of whoever
##    did it (`RUDE`); with danger about, they don't mind. For `STAY_UP` they don't go straight
##    back to bed (AI: no sleep option while `ai.roused_until`).
##  - **Rouse the house** (`rouse`): a shout that wakes every sleeper of the caller's household
##    within `ROUSE_WITHIN` (combat.ally_joins_within), each as above.
##  - Woken with danger about (a hostile near, or someone going for one of theirs), they take
##    it in at once (Combat.watch): they face it by their stance, as anyone awake would: the
##    Aggressive and Protect go in, the Defensive stand to, the unarmed and the timid run.
##  - 0.80: someone who collapsed and hasn't slept off the worst (Sleep.out_cold) can't be woken by
##    any of this: not counted among the sleepers, Wake refused ("has collapsed and won't wake yet").
##  - **Parity**: anyone awake who first sees raiders (a hostile person, or anyone going for one of
##    theirs) near home rouses the house (`on_sight`): "Hale is shouting: raiders!" ends the
##    player's night. 0.62 (the player shot a raider at the gate and three slept through the raid):
##    the player shouts too, and so does whoever fights raiders (Combat.engage, either side of it).
##
## Everything is on the entity (`action`, `needs`, `moodlets`, `ai.roused_until`) and the
## event log (`woke {reason: "woken", by, danger}`, `roused {n, danger}`): no format change.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Combat := preload("res://sim/systems/combat.gd")
const SLEEP := "res://sim/systems/sleep.gd"   # 0.80: out cold

const GROGGY_REST := 5.0
const WOKEN_MOOD := -4.0
const WOKEN_HOURS := 4.0
const WOKEN_WHY := "woken in the night"
const RUDE := -4.0
const STAY_UP := 30 * 60


static func asleep(e) -> bool:
	return e != null and e.alive and e.action != null and e.action.type == "sleep"


## Within reach of a hand: a sleeper beside you (or on your tile).
static func beside(by, who) -> bool:
	return by.pos != null and who.pos != null and Combat.dist(by.pos, who.pos) <= 1


## Why `by` can't wake `who` now, or "".
static func refusal(world, by, who) -> String:
	if who == null or who.kind != "person" or not who.alive:
		return "There's nobody to wake."
	if who == by:
		return "You can't wake yourself."
	if not asleep(who):
		return "%s is awake." % who.name
	if world._defs != null and Lazy.l(SLEEP).out_cold(world._defs, who):
		return "%s has collapsed and won't wake yet." % who.name   # 0.80
	if asleep(by):
		return "%s is asleep." % by.name
	if not beside(by, who):
		return "Walk over to %s first." % who.name
	return ""


## Danger about them: a hostile near (not of their side), or someone going for one of theirs.
static func danger(world, defs, e) -> bool:
	if e.pos == null:
		return false
	if not Combat.hostiles_near(world, defs, e, Combat.NEAR).is_empty():
		return true   # (0.62: Combat.against, never one of their own party)
	return not Combat.on_mine(world, e).is_empty()


## Ends `sleeper`'s sleep, `by` having woken them. Returns true if they were woken. `called`
## (0.72.1): woken to join `by`'s band for a fight (Sally.take_on), so not taken amiss either.
static func wake(world, defs, sleeper, by, called := false) -> bool:
	if not asleep(sleeper) or Lazy.l(SLEEP).out_cold(defs, sleeper):
		return false   # (0.80: a collapse isn't shaken off: Sleep.out_cold)
	var why_now := danger(world, defs, sleeper)
	world.record("woke", [sleeper.id], {"reason": "woken", "by": by.id if by != null else -1, "danger": why_now,
			"slept": world.time - int(sleeper.action.since)})
	sleeper.action = null
	Lazy.l("res://sim/systems/tiers.gd").player_woke(world, defs, sleeper)
	var rest := _rest_need(defs)
	if rest != "":
		sleeper.needs[rest] = maxf(0.0, float(sleeper.needs[rest]) - GROGGY_REST)
	Social.add_moodlet(world, sleeper, WOKEN_MOOD, WOKEN_HOURS, WOKEN_WHY)
	if not why_now and not called and by != null and by != sleeper:
		Social.shift(world, sleeper.id, by.id, RUDE)
	sleeper.ai["roused_until"] = world.time + STAY_UP
	sleeper.ai["next_think"] = 0
	sleeper.ai["idle_until"] = 0
	if why_now and sleeper.id != world.pc:
		Combat.watch(world, defs, sleeper, Combat.threats(world))   # they take it in at once, by their stance
	return true


## The sleepers of `by`'s household within ROUSE_WITHIN of them (the player among them).
static func sleepers(world, defs, by) -> Array:
	var out := []
	var home := Places.home_id(world, by)
	if home == "" or by.pos == null:
		return out
	var within := int(defs.config.combat.ally_joins_within)
	for o in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if o == by or o.kind != "person" or o.tier != 1 or not asleep(o) or o.pos == null or Lazy.l(SLEEP).out_cold(defs, o):
			continue
		if Combat.dist(o.pos, by.pos) <= within and Places.home_id(world, o) == home:
			out.append(o)
	return out


## A shout: every sleeper of the household within reach wakes. Returns how many.
static func house(world, defs, by) -> int:
	var list := sleepers(world, defs, by)
	if list.is_empty():
		return 0
	var why_now := danger(world, defs, by)
	world.record("roused", [by.id] + list.map(func(o): return o.id), {"n": list.size(), "danger": why_now}, why_now)
	var Sally = Lazy.l("res://sim/systems/sally.gd")
	var leads: bool = Sally.band_kind(world, by) == "sally" and Sally.fight_on(world, defs, by)
	for o in list:
		# 0.72.1: a band's leader shouting: whoever would come falls in with the band, as asked
		if leads and Sally.take_on_refusal(world, defs, by, o) == "":
			Sally.take_on(world, defs, by, o)
		else:
			wake(world, defs, o, by)
	return list.size()


## Why the player can't rouse the house now, or "".
static func house_refusal(world, defs, by) -> String:
	if asleep(by):
		return "%s is asleep." % by.name
	if Places.home_id(world, by) == "":
		return "%s has no household to wake." % by.name
	if sleepers(world, defs, by).is_empty():
		return "Nobody of the household is asleep within earshot."
	return ""


## Combat.watch: a villager awake has just seen foes near (`near`). Raiders (a hostile person),
## or anyone going for one of theirs, and they shout the house awake. An animal is a matter for
## whoever it comes at.
static func on_sight(world, defs, e, near: Array) -> void:
	if Places.home_id(world, e) == "" or Places.is_group_home(Places.home_id(world, e)):
		return
	for o in near:
		if o.kind == "person" and (o.hostile or int(o.combat.get("target", -1)) >= 0):
			house(world, defs, e)
			return


static func _rest_need(defs) -> String:
	for id in defs.ids("needs"):
		if String(defs.get_def("needs", id).change.get("driver", "")) == "awake":
			return id
	return ""
