extends RefCounted
## Villagers' stances (0.41; playtest: "Villagers need to use stances, and I need to be able to
## see what stance they have set. I also need to be able to ask them to change it to
## something else, but they can decline if they don't like me enough, or if it doesn't fit
## with what they're capable of doing... villagers choose stances to fit who they are and
## what they're capable of.").
##
## A villager's stance is their own choice (`preferred`), re-weighed once a day (`day`) and
## whenever their spells or gear change it (Magic.reflex asks): the METHOD they're best at —
## melee from Strength, melee skill and the weapon in hand; ranged from Dexterity, ranged
## skill and a sling (none: no ranged); magic from Willpower, magic skill and the best bolt
## known (none: no magic) — and an INTENT from who they are: the frail run, a ward makes a
## protector, the strong with people to look after protect them, the strong and steady go in
## hard, everyone else holds their ground.
##
## The player can ask anyone to fight differently (`ask`). They refuse what they can't do
## ("I've no sling"), a method well below their best ("That's not how I fight"), going in
## hard without the nerve for it, or anything if they don't think well enough of the asker.
## What they agree to stands (`ai.stance_asked`) until they can't do it any more or think
## badly of the asker; then it's back to their own choice. The player's stance is the
## player's (the Stance sheet), never touched here.

const Needs := preload("res://sim/systems/needs.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const ASK_REGARD := 25.0      # what they must think of you to fight as you ask
const APT_SHARE := 0.8        # a method under this share of their best "isn't how I fight"
const STRONG := 12            # Strength (or melee reach) for going in hard / protecting
const NERVE := 10             # Willpower for going in hard
const FRAIL := 7              # Strength at or under this, untrained and unarmed: they run
const ABLE := 13.0            # a method score from here is a real fighter (an ordinary villager with a spear)
const NONE := {}


## 0.45 (playtest: "I can talk to bandits to see how they fight. Should only be able to see that
## for people I'm friends with"): how someone fights, and their nature, are known to a friend or
## a partner of theirs (the bonds friendship is made of here), not to anyone else.
static func known(world, by, who) -> bool:
	if by == null or who == null or who.kind != "person" or who == by:
		return false
	return not Social.bonds_between(world, by.id, who.id, "friend").is_empty() \
			or not Social.bonds_between(world, by.id, who.id, "partner").is_empty()


static func _attr(e, a: String) -> int:
	return int(e.attributes.get(a, 10))


static func _avg(dice: String) -> float:
	var d := dice.split("d")
	if d.size() != 2:
		return 2.5
	return float(maxi(1, int(d[0]) if d[0] != "" else 1)) * (float(int(d[1])) + 1.0) / 2.0


## How well they'd fight with each method: a score, or -1 for one they can't use at all.
static func method_scores(defs, e) -> Dictionary:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var out := {}
	var mw := Needs.carried_weapon(defs, e, "melee")
	out["melee"] = float(_attr(e, "strength")) + float(e.skills.get("melee", 0.0)) + _work(e, WORK_MELEE) + (_avg(String(mw.weapon.damage)) if not mw.is_empty() else 2.5)
	var rw := Needs.carried_weapon(defs, e, "ranged")
	out["ranged"] = (float(_attr(e, "dexterity")) + float(e.skills.get("ranged", 0.0)) + _work(e, WORK_RANGED) + _avg(String(rw.weapon.damage))) if not rw.is_empty() else -1.0
	var b: Dictionary = Magic.best_bolt(defs, e)
	out["magic"] = (float(_attr(e, "willpower")) + float(e.skills.get("magic", 0.0)) + _avg(String(b.effect.damage))) if not b.is_empty() else -1.0
	return out


## The work that shapes a fighter (0.41): years at the forge or hauling timber make a
## close-quarters fighter of you; hunting a good eye. A share of those skills, capped.
const WORK_MELEE := {"smithing": 0.5}   # (construction counted too at first: everyone builds, and every villager came out a brawler)
const WORK_RANGED := {"hunting": 0.5}
const WORK_CAP := 6.0


static func _work(e, table: Dictionary) -> float:
	var n := 0.0
	for sk in table:
		n += float(e.skills.get(sk, 0.0)) * float(table[sk])
	return minf(WORK_CAP, n)


## (0.41: a person's nature is their traits now: systems/traits.gd.)


static func best_method(defs, e) -> String:
	return _best_of(method_scores(defs, e))


## 0.46: the best method of a set of scores (best_method's rule, for a caller that has them).
static func _best_of(s: Dictionary) -> String:
	var best := "melee"
	for m in ["ranged", "magic"]:   # ties go to melee, then ranged
		if float(s[m]) > float(s[best]):
			best = m
	return best


## Someone has people to look after: a partner, or a household of more than themselves.
static func _has_dependents(world, e) -> bool:
	if not Social.bonds_of(world, e.id, "partner").is_empty():
		return true
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return false
	for o in Places.members(world, home):   # 0.49: the living of the home (Places.members)
		if o != e and o.kind == "person" and o.alive:
			return true
	return false


static func _knows_ward(defs, e) -> bool:
	return Lazy.l("res://sim/systems/magic.gd").spell_with(defs, e, "ward") != ""


static func nerve(e) -> bool:
	return _attr(e, "willpower") >= NERVE or _attr(e, "strength") >= STRONG


static func frail(defs, e) -> bool:
	return _attr(e, "strength") <= FRAIL and float(e.skills.get("melee", 0.0)) < 1.0 and Needs.carried_weapon(defs, e, "melee").is_empty() \
			and Needs.carried_weapon(defs, e, "ranged").is_empty() and Lazy.l("res://sim/systems/magic.gd").best_bolt(defs, e).is_empty()


## The stance they'd choose: {intent, method, why}.
static func preferred(world, defs, e, words := true) -> Dictionary:
	# 0.46 (speed: asked every minute for every caster, Magic.reflex): the scores worked out once
	# (they were twice), and the household looked at only when it decides (the same answers).
	var s := method_scores(defs, e)
	var method := _best_of(s)
	var able: bool = float(s[method]) >= ABLE   # a real fighter with what they fight with
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	var intent := "defensive"
	var why := ""
	if frail(defs, e):
		intent = "flee"
		why = "no fighter: they run"
	elif _knows_ward(defs, e):
		intent = "protect"
		why = "a ward for whoever is hurt"
	elif Traits.has(defs, e, "timid"):
		intent = "defensive" if able else "flee"
		why = "timid: they keep out of harm's way" if able else "timid: they run"
	elif able and Traits.has(defs, e, "caring") and _has_dependents(world, e):
		intent = "protect"
		why = "caring: they stand by their own"
	elif able and Traits.has(defs, e, "bold") and nerve(e):
		intent = "aggressive"
		why = "bold: they go in hard"
	else:
		why = "they hold their ground"
	if not words:
		return {"intent": intent, "method": method}   # 0.47 (speed: wanted, every minute for every caster, reads only these)
	var how := {"melee": "strong at close quarters" if _attr(e, "strength") >= STRONG or _work(e, WORK_MELEE) >= 2.0 else "best at close quarters", "ranged": "a good eye with the sling", "magic": "a bolt is their best blow"}
	return {"intent": intent, "method": method, "why": "%s; %s" % [how.get(method, ""), why]}


## Why `target` won't fight as asked ("" if they will), in their own words.
static func refusal(world, defs, asker, target, intent: String, method: String) -> String:
	if not defs.has("intents", intent) or not defs.has("methods", method):
		return "There's no such way to fight."
	if target.id == world.pc:
		return "That's yours to choose."
	var s := method_scores(defs, target)
	if float(s.get(method, -1.0)) < 0.0:
		return "%s: \"I've no sling.\"" % target.name if method == "ranged" else ("%s: \"I know no bolt.\"" % target.name if method == "magic" else "%s can't fight like that." % target.name)
	var best := best_method(defs, target)
	if method != best and float(s[method]) < APT_SHARE * float(s[best]):
		return "%s: \"That's not how I fight. I'm better with %s.\"" % [target.name, String(defs.get_def("methods", best).get("label", best)).to_lower()]
	if intent == "aggressive" and not nerve(target):
		return "%s: \"I haven't the stomach for it.\"" % target.name
	var regard := Social.opinion(world, target.id, asker.id)
	if regard < ASK_REGARD:
		return "%s won't take your word on how to fight (regard %d; needs %d)." % [target.name, roundi(regard), int(ASK_REGARD)]
	return ""


## The player asks: agreed, the stance is theirs until they can't or think badly of the asker.
static func ask(world, defs, asker, target, intent: String, method: String) -> String:
	var why := refusal(world, defs, asker, target, intent, method)
	if why != "":
		world.record("reply", [target.id, asker.id], {"kind": "declined", "text": why})
		return ""
	target.stance = {"intent": intent, "method": method}
	target.ai["stance_asked"] = {"by": asker.id, "at": world.time}
	world.record("stance_changed", [target.id, asker.id], {"intent": intent, "method": method, "asked": true})
	world.record("reply", [target.id, asker.id], {"kind": "agreed", "text": "%s will fight %s, %s." % [target.name,
			String(defs.get_def("intents", intent).label).to_lower(), String(defs.get_def("methods", method).label).to_lower()]})
	return ""


## What they'll fight with now: an asked-for stance while it holds, else their own. {} if
## nothing should change (in a fight, the player, or already so).
static func wanted(world, defs, e) -> Dictionary:
	if e.id == world.pc or e.kind != "person" or not e.alive or e.ai.has("undead") or (e.combat is Dictionary and not e.combat.is_empty()):
		return NONE
	var asked: Dictionary = e.ai.get("stance_asked", NONE)
	if not asked.is_empty():
		var by = world.entities.get(int(asked.get("by", -1)))
		var s := method_scores(defs, e)
		if by != null and by.alive and Social.opinion(world, e.id, by.id) >= 0.0 and float(s.get(String(e.stance.get("method", "melee")), -1.0)) >= 0.0:
			return NONE   # it stands
		e.ai.erase("stance_asked")
	var p := preferred(world, defs, e, false)
	if String(p.intent) == String(e.stance.get("intent", "")) and String(p.method) == String(e.stance.get("method", "")):
		return NONE
	return {"intent": String(p.intent), "method": String(p.method)}


## Once a day (Sim's life day): everyone but the player settles on how they'd fight.
static func day(world, defs) -> void:
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own only)
	for id in world.entity_ids():
		var e = world.entities[id]
		if not Night.mine(e):
			continue
		var w := wanted(world, defs, e)
		if not w.is_empty():
			e.stance = {"intent": w.intent, "method": w.method}


## 0.41 (playtest: "nimble villagers should be making slings"): what someone arming makes.
## 0.42: the want is Arms.want's (systems/arms.gd): a sling or, with crafting 3 and a hide, a
## bow for the nimble; a spear (or a club) for the rest; a shield for a protector; and from
## the home store (`avail`, its stacks) a better weapon or an iron cap. "" = nothing to make
## (it may be one to take: Arms.want says).
static func arm_process(defs, e, avail: Array = []) -> String:
	return Lazy.l("res://sim/systems/arms.gd").make_process(defs, e, avail)


## Wants arming: nothing to fight with, nimble with nothing to throw, or (0.42) a lesser want
## that can be had from `avail` or made (Arms.want).
static func needs_arms(defs, e, avail: Array = [], season := "") -> bool:   # 0.59: `season`, only what can be had now
	return not Lazy.l("res://sim/systems/arms.gd").want(defs, e, avail, season).is_empty()
