extends RefCounted
## Arms (0.42, piece A; playtest: stances "feel a little shallow at the moment but that's
## because there isn't much depth in the weapons"). What someone takes up to fight with, what
## they wear against blows, and what they want to make or take from the store next.
##
## The rules, each one a thing a player can read off the item:
##  - **Hands.** A weapon is one-handed unless its `weapon.hands` is 2 (the bow, the axe). A
##    shield (`block` on an item) is held in the other hand, so it only counts with a
##    one-handed weapon, bare fists or a bolt.
##  - **Armour by slot.** Worn armour adds up, one piece a slot (cloak, head), and the shield's
##    block with it, to ARMOUR_MAX (5 since 0.63; 3 before, as Cairn's cap). A ward is on top (systems/magic.gd). A spell's blow goes through armour (0.63), not a ward.
##  - **Weapon traits** (`weapon.traits`, vocab WEAPON_TRAITS): `stun` (a blow into Strength
##    dazes: the struck lose their next round) and `cleave` (every blow carries on into a
##    second foe within reach, for half). Reach is a melee weapon's `range` above 1: a spear
##    strikes from two tiles, so first at a charge.
##  - **The grip follows the stance.** There is no equip slot (the best carried is what is
##    used, as ever); which is "best" is weighed by the intent's `grip` (data/intents): what a
##    shield, a cleave, a stun and reach are worth to someone fighting that way. Protect takes
##    up the shield and the spear; Aggressive the heaviest blow; Subdue the club.
##  - **Wants** (`want`): the unarmed arm themselves by what they're best at (Stances), the
##    nimble want something to throw or shoot and a bow over a sling once they can make one,
##    a protector a shield; anyone takes a better weapon or an iron cap from the home store.
##    Iron is the smith's to forge (systems/smithing.gd); spare gear goes back to the store
##    (`spare`), so a smith's second cap reaches a housemate.

const Needs := preload("res://sim/systems/needs.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const ARMOUR_MAX := Needs.ARMOUR_MAX
const UNARMED := {"kind": "melee", "damage": "d4", "range": 1}
## What each part of a grip is worth when an intent's data says nothing of it.
const GRIP := {"block": 1.0, "cleave": 0.5, "stun": 0.5, "reach": 0.5, "two_hands": 0.0, "caster": 0.75, "crush": 0.4}   # 0.58: two hands, a held focus; 0.97: crushing, a point of armour ignored
const NONE := {}
const NO_LIST := []
## A better weapon in the store is worth fetching from this much more (grip value).
const UPGRADE_BY := 0.75
const OAK := "res://sim/systems/oaksong.gd"   # 0.95: sung arms


static func avg(dice: String) -> float:
	var d := dice.split("d")
	if d.size() != 2:
		return 2.5
	return float(maxi(1, int(d[0]) if d[0] != "" else 1)) * (float(maxi(1, int(d[1]))) + 1.0) / 2.0


static func hands(w: Dictionary) -> int:
	return int(w.get("hands", 1))


static func has_trait(w: Dictionary, t: String) -> bool:
	return t in w.get("traits", NO_LIST)


## What each part of a grip is worth to someone, by their intent (data: an intent's `grip`).
static func grip_of(defs, e) -> Dictionary:
	var g: Dictionary = defs.get_def("intents", String(e.stance.get("intent", "defensive"))).get("grip", NONE) if e.stance is Dictionary else NONE
	if g.is_empty():
		return GRIP
	var out := GRIP.duplicate()
	for k in g:
		out[k] = float(g[k])
	return out


## 0.65 (playtest, agreed: an Unequip leaves the hand empty while the piece stays carried, until
## something is taken up): what someone has chosen to hold for a `kind` ("melee", "ranged",
## "shield"), kept on `ai.hand` kind -> [item, grade] by the command `wield`: ["", 0] is empty by
## choice (fists for melee, nothing to shoot, no shield); a chosen piece counts while it is
## carried (dropped, sold or put away, the kind goes back to the best carried); [] when nothing
## is chosen (the best carried, as ever). Everyone's rule; villagers never choose, so they arm as before.
static func chosen(e, kind: String) -> Array:
	var h = e.ai.get("hand")
	if not (h is Dictionary) or not h.has(kind):
		return NO_LIST
	var pick: Array = h[kind]
	if String(pick[0]) == "":
		return pick
	for s in e.inventory:
		if String(s.item) == String(pick[0]) and int(s.get("q", 0)) == int(pick[1]):
			return pick
	return NO_LIST


## Whether the hand for `kind` is empty by choice (`chosen` is ["", 0]).
static func bare(e, kind: String) -> bool:
	var pick := chosen(e, kind)
	return not pick.is_empty() and String(pick[0]) == ""


## The shield on their arm: the one chosen (`chosen`), none when it is taken off, else the best
## carried: {"item", "q", "block"}, or {} with none.
static func shield(defs, e) -> Dictionary:
	var pick := chosen(e, "shield")
	if not pick.is_empty():
		if String(pick[0]) == "":
			return NONE
		var mine := {}   # (1.7: the very piece chosen, its grade and its ward with it)
		for s in e.inventory:
			if String(s.item) == String(pick[0]) and int(s.get("q", 0)) == int(pick[1]):
				var on := _shield_of(defs, s)
				if int(on.get("block", 0)) > int(mine.get("block", 0)):
					mine = on
		if not mine.is_empty():
			return mine
	var best := {}
	for s in e.inventory:
		if int(defs.get_def("items", s.item).get("block", 0)) <= 0:
			continue
		var on := _shield_of(defs, s)
		if int(on.block) > int(best.get("block", 0)) or (int(on.block) == int(best.get("block", 0)) and String(on.item) == String(best.item) and int(on.q) > int(best.q)):
			best = on
	return best


## A stack as the shield it would be on the arm: {"item", "q", "block", "en"?}, {} for what isn't one.
static func _shield_of(defs, s: Dictionary) -> Dictionary:
	var b := block_of(defs, String(s.item), int(s.get("q", 0)))
	if b <= 0:
		return NONE
	var out := {"item": String(s.item), "q": int(s.get("q", 0)), "block": b}
	if s.has("en"):   # 0.64: a warded shield (systems/enchant.gd)
		out["block"] = b + Lazy.l("res://sim/systems/enchant.gd").armour(defs, s)
		out["en"] = s.en
	return out


## 1.7 (fine_shields; the designer: "make sure it's both shields and tower shields and any future shields"): what
## a shield of grade `q` turns of every blow: its `block`, and a point more if it is fine. Good and fine ones
## each stop more shots too (`shot_block`). Whatever has a `block` is a shield; 0 for what hasn't.
## (Half a point a grade, and not a whole one: a fine tower shield would reach ARMOUR_MAX nearly by itself.)
## Driven by: what sends anybody for a shield (`want`: the shield-minded, and bands arming); one finer than the one
## on their arm is fetched from home.
## Over-optimised: a fine one is no lighter and wears out as soon, and its maker's good hours went into it.
## Ties and cost: Quality (the grade), Combat (`shot_block`), Trade (a grade's worth). One sum where the block was read.
const GRADES_A_POINT := 2
const GRADE_SHOTS := 1.0 / 3.0   # it stops this share more of the shots a plain one would, a grade

static func block_of(defs, item: String, q := 0) -> int:
	var b := int(defs.get_def("items", item).get("block", 0))
	return b + maxi(0, q) / GRADES_A_POINT if b > 0 else 0


## The chance a shot that would land is taken on it (Combat.shot_block_of).
static func shot_block(defs, item: String, q := 0) -> float:
	return minf(0.9, float(defs.get_def("items", item).get("block_shot", 0.0)) * (1.0 + GRADE_SHOTS * maxi(0, q)))


## How much a weapon is worth in someone's hands, by their grip: its average blow, a grade's
## damage, what its traits and reach are worth to them, and the shield it leaves a hand for.
static func value(w: Dictionary, q: int, grip: Dictionary, block: int) -> float:
	var v := avg(String(w.get("damage", "d4"))) + Needs.GRADE_DAMAGE * q
	for t in w.get("traits", NO_LIST):
		v += float(grip.get(t, 0.0))
	if String(w.get("kind", "melee")) == "melee" and int(w.get("range", 1)) > 1:
		v += float(grip.get("reach", 0.0)) * (int(w.range) - 1)   # 0.58: a tile of reach at a time (the pike's 3 is two)
	v += float(grip.get("crush", 0.0)) * int(w.get("pierce", 0))   # 0.97: crushing (the mace's, the maul's)
	if hands(w) == 1:
		v += float(grip.get("block", 0.0)) * block
	else:
		v += float(grip.get("two_hands", 0.0))   # 0.58: the heft of a two-handed blow, the draw of a bow, to their intent
	return v


## What someone takes up to fight with a kind ("melee", "ranged"): {"item" ("" bare fists),
## "weapon" (the item's weapon block; graded: with `bonus`), "q", "shield" ("" none), "block"}.
## Melee always answers (fists, d4); ranged is {} with nothing to throw or shoot.
static func hand(defs, e, kind: String) -> Dictionary:
	# 0.49 (speed: asked many times a minute for every caster and fighter: Stances, Arms.spare,
	# the weapon in hand): what it reads is the pack and the stance's intent, so the last answer
	# is kept per person and kind with a copy of those, and given again while they are equal (a
	# deep comparison: any change at all, a spoil count included, works it out afresh).
	# 0.65: and what they have chosen to hold (`ai.hand`, `chosen`).
	var intent = e.stance.get("intent", "defensive") if e.stance is Dictionary else null
	var held = e.ai.get("hand")
	var key := [e.get_instance_id(), kind]
	var memo = _hand_memo.get(key)
	if memo != null and is_same(memo[0], defs) and memo[2] == intent and memo[1] == e.inventory and memo[4] == held:
		return memo[3].duplicate()
	var got := _hand(defs, e, kind)
	_hand_memo[key] = [defs, e.inventory.duplicate(true), intent, got, held.duplicate(true) if held is Dictionary else null]
	return got.duplicate()

static var _hand_memo := {}


static func _hand(defs, e, kind: String) -> Dictionary:
	var sh := shield(defs, e)
	var block := int(sh.get("block", 0))
	var g := grip_of(defs, e)
	var best := {}
	var best_v := -INF
	var best_die := 0.0
	var best_reach := 0
	var pick := chosen(e, kind)   # 0.65: an empty hand or a piece chosen (`wield`) is what is held
	if not pick.is_empty():
		if String(pick[0]) == "":
			if kind != "melee":
				return NONE
			best = {"item": "", "weapon": UNARMED, "q": 0}
		else:
			var pd: Dictionary = defs.get_def("items", String(pick[0]))
			if pd.has("weapon") and String(pd.weapon.kind) == kind:
				best = {"item": String(pick[0]), "weapon": pd.weapon, "q": int(pick[1])}
				for s in e.inventory:   # 0.64: the chosen piece's Flame edge, if that stack carries one
					if String(s.item) == String(pick[0]) and int(s.get("q", 0)) == int(pick[1]) and s.has("en"):
						var cedge: String = Lazy.l("res://sim/systems/enchant.gd").blow(defs, s)
						if cedge != "":
							best["edge"] = cedge
						best["en"] = s.en
						break
	if best.is_empty():   # nothing chosen: the best carried by the grip
		# 0.94: a grip weighs weapons against each other, never bare fists against a weapon that
		# hits harder than they do: carried, such a weapon is taken up (fists only by choice, `wield`).
		# (0.93's stone axe, d8 in two hands, lost to fists and a shield under Defensive and Protect:
		# world6's Maud, a longbow and a shield on her, would have met a raid bare-handed.)
		var fist := avg(String(UNARMED.damage))
		var armed := false
		if kind == "melee":
			best = {"item": "", "weapon": UNARMED, "q": 0}
			best_v = value(UNARMED, 0, g, block)
			best_die = fist
			best_reach = 1
			for s in e.inventory:
				var dd: Dictionary = defs.get_def("items", s.item)
				if dd.has("weapon") and String(dd.weapon.kind) == "melee" and avg(String(dd.weapon.damage)) + int(s.get("q", 0)) > fist:
					armed = true
					best_v = -INF
					break
		for s in e.inventory:
			var d: Dictionary = defs.get_def("items", s.item)
			if not d.has("weapon") or String(d.weapon.kind) != kind:
				continue
			var q := int(s.get("q", 0))
			if armed and avg(String(d.weapon.damage)) + q <= fist:
				continue   # (nor a torch over the axe)
			var v := value(d.weapon, q, g, block)
			var die := avg(String(d.weapon.damage)) + q
			var edge := ""
			if s.has("en"):   # 0.64: Flame edge (systems/enchant.gd): its burn counts toward the blow it's worth
				edge = Lazy.l("res://sim/systems/enchant.gd").blow(defs, s)
				if edge != "":
					v += avg(edge)
					die += avg(edge)
			var reach := int(d.weapon.get("range", 1))
			if v > best_v + 1e-9 or (absf(v - best_v) <= 1e-9 and (die > best_die + 1e-9 or (absf(die - best_die) <= 1e-9 and reach > best_reach))):   # 0.95: the further on a tie (the Oaksung longbow over the longbow)
				best = {"item": String(s.item), "weapon": d.weapon, "q": q}
				if edge != "":
					best["edge"] = edge
				if s.has("en"):
					best["en"] = s.en
				best_v = v
				best_die = die
				best_reach = reach
	if best.is_empty():
		return NONE
	var free: bool = hands(best.weapon) == 1
	best["shield"] = String(sh.get("item", "")) if free else ""
	best["block"] = block if free else 0
	if int(best.q) > 0 or best.has("edge"):
		var graded: Dictionary = best.weapon.duplicate()
		if int(best.q) > 0:
			graded["bonus"] = int(best.weapon.get("bonus", 0)) + Needs.GRADE_DAMAGE * int(best.q)   # 0.95: a two-hander's own +1 kept under a grade
		if best.has("edge"):
			graded["edge"] = String(best.edge)   # 0.64: Combat.attack rolls it as a spell's blow
		best["weapon"] = graded
	return best


## The weapon block a method strikes with (`bonus` on a good or fine one), or {} for a
## method whose kind they have nothing for. (A bolt is Magic's: Combat.weapon_of.)
static func weapon(defs, e, kind: String) -> Dictionary:
	return hand(defs, e, kind).get("weapon", NONE)


## Armour against a blow while fighting by `method`: worn armour by slot plus the shield's
## block when that method leaves a hand for it, to ARMOUR_MAX. Animals: their definition's.
static func armour(defs, e, method := "melee") -> int:
	if e.kind == "animal":
		return Needs.carried_armour(defs, e)
	return mini(ARMOUR_MAX, Needs.carried_armour(defs, e) + int(shield_held(defs, e, method).get("block", 0)))


## The shield in the other hand while fighting by `method` ({"item", "block"}, {} when none is
## carried or no hand is free for it): beside a one-handed weapon, or a bolt (thrown with one
## hand), never beside a two-handed axe or a bow. 0.57: the screen reads this too, so what the
## sheet shows in hand is what the blow is taken with (playtest: "the shield icon still shows").
## 0.58: a bolt is thrown with one hand, alone or with an idol; a staff held for it (Casting.held:
## the grip's pick, against the shield) takes both, so never a staff and a shield together.
static func shield_held(defs, e, method := "melee") -> Dictionary:
	var sh := shield(defs, e)
	if sh.is_empty():
		return NONE
	var kind := String(defs.get_def("methods", method).get("needs_weapon_kind", "melee"))
	if kind == "magic":
		var f: Dictionary = Lazy.l("res://sim/systems/casting.gd").held(defs, e)
		return NONE if int(f.get("hands", 1)) == 2 else sh
	var h := hand(defs, e, kind)
	if h.is_empty():
		return sh   # (nothing of the kind to hold: the hands are free)
	return sh if String(h.get("shield", "")) != "" else NONE


# --- words (the screen's badges and the Help read these) -------------------------------------

## A weapon's corner badge: its blow, "d8", "d10+1" (a thumb's corner holds no more; `marks`
## is the rest, for a caption).
static func badge(w: Dictionary, q := 0) -> String:
	return String(w.get("damage", "d4")) + ("+%d" % q if q > 0 else "")


## The short words for what a weapon is besides its blow: ["reach"], ["two-handed", "cleave"],
## ["stun"], ["8 tiles", "two-handed"].
static func marks(w: Dictionary) -> Array:
	var out := []
	if String(w.get("kind", "melee")) == "ranged":
		out.append("%d tiles" % int(w.get("range", 1)))
	elif int(w.get("range", 1)) > 1:
		out.append("reach")
	if hands(w) == 2:
		out.append("two-handed")
	if int(w.get("pierce", 0)) > 0:
		out.append("crushing")
	for t in w.get("traits", NO_LIST):
		out.append(String(t))
	return out


const TRAIT_WORDS := {
	"stun": "a blow into Strength sometimes dazes them for a round",
	"cleave": "every blow carries on into a second foe within reach, for half",
}


## A weapon in words: "d8 a blow; reach 2: strikes first at a charge; one hand, so a shield
## counts".
static func words(w: Dictionary) -> String:
	var parts := PackedStringArray()
	parts.append("%s a blow" % String(w.get("damage", "d4")))
	if String(w.get("kind", "melee")) == "ranged":
		parts.append("up to %d tiles" % int(w.get("range", 1)))
	elif int(w.get("range", 1)) > 1:
		parts.append("reach %d: strikes from %d tiles off, so first at a charge" % [int(w.range), int(w.range)])
	if int(w.get("pierce", 0)) > 0:   # 0.97 (playtest: "why would I use the heartwood mace when the ironwood spear has more damage and reach?")
		parts.append("crushing (each blow ignores %d point%s of armour)" % [int(w.pierce), "" if int(w.pierce) == 1 else "s"])
	for t in w.get("traits", NO_LIST):
		parts.append("%s (%s)" % [String(t), String(TRAIT_WORDS.get(t, ""))])
	parts.append("%s: %s" % [hands_word(w), "no shield with it" if hands(w) == 2 else "a shield counts with it"])
	return "; ".join(parts)


## 1.5 (say_hands; the designer: "Weapon descriptions need to say if they are 1h or 2h"): the one word
## for it, wherever a weapon is described.
static func hands_word(w: Dictionary) -> String:
	return "two-handed" if hands(w) == 2 else "one-handed"


# --- wants: what they make or take next ---------------------------------------------------

## They'd fight better at range than close in: the body and the training (0.41's rule:
## Dexterity + ranged + hunting/2 against Strength + melee + smithing/2), not the weapon.
static func ranged_minded(e) -> bool:
	var S = Lazy.l("res://sim/systems/stances.gd")
	var close: float = float(e.attributes.get("strength", 10)) + float(e.skills.get("melee", 0.0)) + S._work(e, S.WORK_MELEE)
	var far: float = float(e.attributes.get("dexterity", 10)) + float(e.skills.get("ranged", 0.0)) + S._work(e, S.WORK_RANGED)
	return far > close


static var _makes := {}


## The craft that makes an item ("" none). Fixed by the data, so worked out once.
static func process_for(defs, item: String) -> String:
	if not _makes.has(item):
		var found := ""
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.kind) == "craft" and d.outputs.any(func(o): return String(o.item) == item):
				found = pid
				break
		_makes[item] = found
	return _makes[item]


## The craft for an item if they can make it themselves away from a forge (the forge is the
## smith's: Smithing.arms_job): they know the skill, have the level, and every input is in
## the pack or `avail` (a store's stacks) or comes from the land with no tool. Else "".
static func can_make(defs, e, item: String, avail: Array = NO_LIST, season := "") -> String:   # 0.59: `season`, what can be gathered now (none: any season)
	var pid := process_for(defs, item)
	if pid == "":
		return ""
	var d: Dictionary = defs.get_def("processes", pid)
	var req: Dictionary = d.get("requires", NONE)
	if String(req.get("station", "")) == "forge":
		return ""
	var Work = Lazy.l("res://sim/systems/work.gd")
	if req.get("taught", false) and not Work.knows_skill(defs, e, String(d.get("skill", ""))):
		return ""
	if req.has("skill_level") and float(e.skills.get(String(d.get("skill", "")), 0.0)) < float(req.skill_level):
		return ""
	if req.has("lore") and not String(req.lore) in e.ai.get("lore", NO_LIST):   # 0.58: a staff, an idol (the poison's craft is Remedies')
		return ""
	if not Lazy.l("res://sim/systems/knowledge.gd").can_make(defs, e, pid):   # 0.68: a recipe they know
		return ""
	if season != "" and req.has("season") and not season in req.season:   # 0.95: a sung work out of its season (no tree sung in winter)
		return ""
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	for i in d.inputs:
		if Inventory.count(e.inventory, String(i.item)) + Inventory.count(avail, String(i.item)) >= int(i.qty):
			continue
		var gp := _gathered(defs, String(i.item))
		if gp == "" or (season != "" and not _in_season(defs, gp, season)):
			return ""   # 0.59: nor what can't be gathered this season (thatch in winter: a sling wanted all winter, never made)
	return pid


## 0.59: whether a gathering can be done in `season` (its `requires.season`, any when none).
static func _in_season(defs, pid: String, season: String) -> bool:
	var seasons: Array = defs.get_def("processes", pid).get("requires", NONE).get("season", NO_LIST)
	return seasons.is_empty() or season in seasons


static func _gathered(defs, item: String) -> String:
	if _gathered_defs != defs:   # 0.46 (speed): fixed by the data, so asked of it once an item
		_gathered_cache = {}
		_gathered_defs = defs
	var got = _gathered_cache.get(item)
	if got != null:
		return got
	var found := ""
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.kind) == "gather" and not d.get("requires", NONE).has("tool") and not d.get("requires", NONE).has("tool_any") and not d.get("requires", NONE).has("ranged") and d.outputs.any(func(o): return String(o.item) == item):
			found = pid
			break
	_gathered_cache[item] = found
	return found

static var _gathered_defs = null
static var _gathered_cache := {}


## 1.3 (fetch_best): the best grade of `item` among `avail` (0 plain, 1 good, 2 fine): which one to
## take when it is to be used, the one `want` weighed. Every tier takes this one.
static func finest(avail: Array, item: String) -> int:
	var q := 0
	for s in avail:
		if String(s.item) == item and int(s.qty) > 0:
			q = maxi(q, int(s.get("q", 0)))
	return q


## The best weapon of a kind in `avail` by their grip (an item id, "" none), and its value.
static func _best_in(defs, e, avail: Array, kind: String) -> Array:
	var g := grip_of(defs, e)
	var block := int(shield(defs, e).get("block", 0))
	var best := ""
	var best_v := -INF
	for s in avail:
		var d: Dictionary = defs.get_def("items", s.item)
		if not d.has("weapon") or String(d.weapon.kind) != kind or int(s.qty) <= 0:
			continue
		var v := value(d.weapon, int(s.get("q", 0)), g, block)
		if v > best_v + 1e-9:
			best = String(s.item)
			best_v = v
	return [best, best_v]


const RANGED_LADDER := ["oaksung_longbow", "longbow", "bow", "sling"]   # 0.52: best first (0.95: the Oaksung longbow, a tile further and lighter, above the longbow it otherwise matches)


## Something to throw or shoot: a longbow (0.52: crafting 6), a bow (the store's, or made:
## poles and a hide, crafting 3) before a sling; {} when none can be had. 0.58: in the order
## their grip ranks them, with the shield they'd have (`assumed_block`): Aggressive a bow first,
## Defensive and Protect the sling and shield (the ladder's order breaks a tie).
static func _ranged_get(defs, e, avail: Array, season := "") -> Dictionary:
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	for item in ranged_order(defs, e):
		if not defs.has("items", item):
			continue
		if Inventory.count(avail, item) > 0:
			return {"item": item, "pid": ""}
		var pid := can_make(defs, e, item, avail, season)
		if pid != "":
			return {"item": item, "pid": pid}
	return NONE


## 0.58: the ranged weapons by what they're worth in this person's hands (grip, the shield they'd
## have), best first; the ladder's order on a tie.
static func ranged_order(defs, e) -> Array:
	var g := grip_of(defs, e)
	var block := assumed_block(defs, e)
	var rows := []
	for i in RANGED_LADDER.size():
		var item: String = RANGED_LADDER[i]
		if defs.has("items", item):
			rows.append([value(defs.get_def("items", item).weapon, 0, g, block), i, item])
	rows.sort_custom(func(a, b): return a[0] > b[0] + 1e-9 or (absf(a[0] - b[0]) <= 1e-9 and a[1] < b[1]))
	return rows.map(func(r): return r[2])


## 0.58: whether they'd take up a shield: a protector (Protect, or the caring), or an intent that
## values a shield's block as much as Defensive's (1.5).
const SHIELD_MINDED := 1.5

static func shield_minded(defs, e) -> bool:
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	return String(e.stance.get("intent", "")) == "protect" or Traits.has(defs, e, "caring") \
			or float(grip_of(defs, e).get("block", 0.0)) >= SHIELD_MINDED


## The shield's block they have, or would have: a shield-minded person counts the shield's
## (they mean to get one); anyone else only what they carry.
static func assumed_block(defs, e) -> int:
	var b := int(shield(defs, e).get("block", 0))
	if b == 0 and shield_minded(defs, e) and defs.has("items", "shield"):
		b = int(defs.get_def("items", "shield").get("block", 0))
	return b


## 0.58: whether, with a shield, the weapon they'd take up of `kind` is one-handed (weighing
## what they carry as if a shield were on their arm): the shield then has a hand to sit in.
static func one_hand_with_shield(defs, e, kind: String) -> bool:
	var g := grip_of(defs, e)
	var block := int(defs.get_def("items", "shield").get("block", 1)) if defs.has("items", "shield") else 1
	var best_v := -INF
	var best_hands := 1
	if kind == "melee":
		best_v = value(UNARMED, 0, g, block)
	for s in e.inventory:
		var d: Dictionary = defs.get_def("items", s.item)
		if not d.has("weapon") or String(d.weapon.kind) != kind:
			continue
		var v := value(d.weapon, int(s.get("q", 0)), g, block)
		if v > best_v + 1e-9:
			best_v = v
			best_hands = hands(d.weapon)
	return best_v > -INF and best_hands == 1


## The next thing someone wants to fight with or wear, and how: {"item", "pid" (the craft;
## "" = take it from the store), "lesser" (armed already: a lesser want)}; {} for nothing.
## `avail` is their home store's stacks. Never for an item that can't be had.
static func want(defs, e, avail: Array = NO_LIST, season := "") -> Dictionary:   # 0.59: `season` (Clock.season): only what can be made now
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	var melee: bool = not Needs.carried_weapon(defs, e, "melee").is_empty()
	var ranged: bool = not Needs.carried_weapon(defs, e, "ranged").is_empty()
	var far := ranged_minded(e)
	if not melee and not ranged:
		var first: Dictionary = Lazy.l("res://sim/systems/casting.gd").want(defs, e, avail, season)   # 0.58: a caster's staff is a quarterstaff too
		if not first.is_empty() and String(first.item) == "staff":
			first["lesser"] = false
			return first
		if far:   # 0.95: a nimble oaksinger sings a bow first (the Oaksung longbow, when its song is known)
			var sr := _ranged_get(defs, e, avail, season)
			if not sr.is_empty() and String(sr.pid) != "" and defs.get_def("processes", String(sr.pid)).has("sung"):
				sr["lesser"] = false
				return sr
		var sung: Dictionary = Lazy.l(OAK).arm_want(defs, e, avail, season, -INF, false)   # 0.95: an oaksinger sings a weapon from poles first (no iron)
		if not sung.is_empty() and String(_best_in(defs, e, avail, "melee")[0]) == "":
			return sung
		if far:
			var r := _ranged_get(defs, e, avail, season)
			if not r.is_empty():
				r["lesser"] = false
				return r
		var best: Array = _best_in(defs, e, avail, "melee")
		if String(best[0]) != "":
			return {"item": String(best[0]), "pid": "", "lesser": false}
		for item in ["spear", "club"]:
			var pid := can_make(defs, e, item, avail, season)
			if pid != "":
				return {"item": item, "pid": pid, "lesser": false}
		return NONE
	var cap := _head_take(defs, e, avail)   # a moment's fetching: before anything made
	if not cap.is_empty():
		return cap
	var tool := _tool_take(defs, e, avail)   # 0.43: a hunter's knife
	if not tool.is_empty():
		return tool
	if far and not ranged:
		var r := _ranged_get(defs, e, avail, season)
		if not r.is_empty():
			r["lesser"] = true
			return r
	for bow in ranged_order(defs, e):   # 0.52: the longbow first, for a bow-maker's hand; 0.58: by grip (Defensive: the sling, for a shield)
		if far and ranged and Inventory.count(e.inventory, bow) == 0 and defs.has("items", bow) and _better_shot(defs, e, bow):
			# A sling is the start; the nimble go on to a bow once there's a hide for its string
			# (unless their grip would keep the sling: a shield beside it under Protect).
			if Inventory.count(avail, bow) > 0:
				return {"item": bow, "pid": "", "lesser": true}
			var pid := can_make(defs, e, bow, avail, season)
			if pid != "":
				return {"item": bow, "pid": pid, "lesser": true}
	var cw: Dictionary = Lazy.l("res://sim/systems/casting.gd").want(defs, e, avail, season)   # 0.58: a caster's staff or idol
	if not cw.is_empty():
		return cw
	if not far:   # 0.95: an oaksinger sings a better weapon than the one in hand, and bark armour for a bare body
		var nh := hand(defs, e, "melee")
		var nv := value(nh.weapon, int(nh.get("q", 0)), grip_of(defs, e), int(shield(defs, e).get("block", 0))) if not nh.is_empty() else 0.0
		var sw: Dictionary = Lazy.l(OAK).arm_want(defs, e, avail, season, nv + UPGRADE_BY, true)
		if not sw.is_empty():
			return sw
		var sa: Dictionary = Lazy.l(OAK).armour_want(defs, e, avail, season)
		if not sa.is_empty():
			return sa
	var protector := shield_minded(defs, e)   # 0.58: Defensive too (playtest: "defensive to one-hander plus shield")
	if protector and shield(defs, e).is_empty() and defs.has("items", "shield"):
		var method := String(e.stance.get("method", "melee"))
		var kind := "ranged" if method == "ranged" and ranged else "melee"
		if one_hand_with_shield(defs, e, kind):   # a shield wants a free hand: not with a bow or an axe they'd keep to
			if Inventory.count(avail, "shield") > 0:
				return {"item": "shield", "pid": "", "lesser": true}
			var pid := can_make(defs, e, "shield", avail, season)
			if pid != "":
				return {"item": "shield", "pid": pid, "lesser": true}
	# From the store only (iron is the smith's to forge): a better weapon to their grip, and an
	# iron cap for a bare head.
	if not far:
		var now := hand(defs, e, "melee")
		var block := int(shield(defs, e).get("block", 0))
		var now_v := value(now.weapon, int(now.get("q", 0)), grip_of(defs, e), block) if not now.is_empty() else 0.0
		var best: Array = _best_in(defs, e, avail, "melee")
		if String(best[0]) != "" and float(best[1]) >= now_v + UPGRADE_BY:
			return {"item": String(best[0]), "pid": "", "lesser": true}
	var on_arm := shield(defs, e)   # 1.7 (fine_shields): a finer one of the shield they carry
	if not on_arm.is_empty() and not on_arm.has("en") and finest(avail, String(on_arm.item)) > int(on_arm.q):
		return {"item": String(on_arm.item), "pid": "", "lesser": true}
	return NONE


## An iron cap (any head armour) in `avail` for a bare head: {item, pid "", lesser}, or {}.
static func _head_take(defs, e, avail: Array) -> Dictionary:
	if Needs.worn(defs, e).has("head"):
		return NONE
	for s in avail:
		var d: Dictionary = defs.get_def("items", s.item)
		if String(d.get("slot", "")) == "head" and int(d.get("armour", 0)) > 0 and int(s.qty) > 0:
			return {"item": String(s.item), "pid": "", "lesser": true}
	return NONE


## Whether a ranged item would be taken up over what's in hand now, by their grip.
static func _better_shot(defs, e, item: String) -> bool:
	var g := grip_of(defs, e)
	var block := assumed_block(defs, e)   # 0.58: the shield they'd have
	var now := hand(defs, e, "ranged")
	var now_v := value(now.weapon, int(now.get("q", 0)), g, block) if not now.is_empty() else -INF
	return value(defs.get_def("items", item).weapon, 0, g, block) > now_v + 1e-9


## The craft to arm with, "" when there's nothing to make (0.41's `Stances.arm_process`).
static func make_process(defs, e, avail: Array = NO_LIST, season := "") -> String:
	return String(want(defs, e, avail, season).get("pid", ""))


# --- spare gear ---------------------------------------------------------------------------

static var _tools := {}


## Items some process needs carried as a tool (the axe for felling), or goes better with
## (0.43: `aided_by`, the knife at the reeds; `dressing`, the knife at a carcass): kept even
## when unused.
static func _is_tool(defs, item: String) -> bool:
	if _tools.is_empty():
		_tools["-"] = true
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			var t := String(d.get("requires", NONE).get("tool", ""))
			if t != "":
				_tools[t] = true
			for k in d.get("requires", NONE).get("tool_any", NONE):   # 0.54.2: tools in tiers
				_tools[String(k)] = true
			for k in d.get("tools", NONE):
				_tools[String(k)] = true
			var a := String(d.get("aided_by", NONE).get("item", ""))
			if a != "":
				_tools[a] = true
		for id in defs.listed("items"):
			if float(defs.get_def("items", id).get("dressing", 0.0)) > 0.0:
				_tools[String(id)] = true
	return _tools.has(item)


## 0.43: a work tool from the home store for someone whose work it helps and who carries
## none: a knife for a hunter (dressing game), from TOOL_SKILL in the skill of a process it
## aids. Taken, never made (a knife is the smith's). {item, pid "", lesser} or {}.
const TOOL_SKILL := 2.0


static func _tool_take(defs, e, avail: Array) -> Dictionary:
	if avail.is_empty():
		return NONE
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	for at in _aided(defs):   # [the aiding item, the skill], per process in listed order
		var a: String = at[0]
		if float(e.skills.get(at[1], 0.0)) < TOOL_SKILL:
			continue
		if Lazy.l("res://sim/systems/tools.gd").shared(defs, a):
			continue   # 1.3: a net is the household's, fetched when they fish (Tools.fetch) and put back: carried as an aid it went straight back, over and over
		if Inventory.count(e.inventory, a) == 0 and Inventory.count(avail, a) > 0:
			return {"item": a, "pid": "", "lesser": true}
	return NONE


## 0.46 (speed): [aided_by item, skill] for every process that has both, in listed order: fixed
## by the data (_tool_take read every process per person a week).
static var _aided_defs = null
static var _aided_cache := []

static func _aided(defs) -> Array:
	if _aided_defs != defs:
		_aided_cache = []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			var a := String(d.get("aided_by", NONE).get("item", ""))
			if a == "" or String(d.get("skill", "")) == "":
				continue
			_aided_cache.append([a, String(d.skill)])
		_aided_defs = defs
	return _aided_cache


## Gear someone carries and doesn't use: [[item, qty], ...]. In use: the weapon in each hand,
## the shield when a hand is free for it, what is worn in each slot, one of any tool. A
## second spear, a club beside an iron spear, a smith's second cap: back to the store.
static func spare(defs, e) -> Array:
	# 0.49 (speed: twice a think, for the store and the household's spares): like `hand`, kept
	# per person with a copy of the pack and the stance's intent (all it reads), a copy handed out.
	# 0.65: and what they have chosen to hold and wear (`ai.hand`, `ai.wear`).
	var intent = e.stance.get("intent", "defensive") if e.stance is Dictionary else null
	var chose = [e.ai.get("hand"), e.ai.get("wear")]
	var key: int = e.get_instance_id()
	var memo = _spare_memo.get(key)
	if memo != null and is_same(memo[0], defs) and memo[2] == intent and memo[1] == e.inventory and memo[4] == chose:
		return memo[3].duplicate(true)
	var got := _spare(defs, e)
	_spare_memo[key] = [defs, e.inventory.duplicate(true), intent, got, chose.duplicate(true)]
	return got.duplicate(true)

static var _spare_memo := {}


static func _spare(defs, e) -> Array:
	var keep := {}
	var free := false
	for kind in ["melee", "ranged"]:
		var h := hand(defs, e, kind)
		if h.is_empty():
			continue
		if String(h.item) != "":
			keep[String(h.item)] = 1
		free = free or hands(h.weapon) == 1
	var sh := shield(defs, e)
	if free and not sh.is_empty():
		keep[String(sh.item)] = 1
	var on: Dictionary = Needs.worn(defs, e)
	for slot in on:
		if slot != "":
			keep[String(on[slot])] = 1
	var counts := {}
	var order := []
	for s in e.inventory:
		var d: Dictionary = defs.get_def("items", s.item)
		if not (d.has("weapon") or int(d.get("block", 0)) > 0 or int(d.get("armour", 0)) > 0) or d.has("light") or d.has("caster"):
			continue   # (0.43: a torch is carried for its light, never put away as a spare firebrand; 0.58: a staff is a caster's, not a spare quarterstaff)
		if _taken_off(e, d):
			continue   # (0.65: taken off by choice, it stays carried until something is put on)
		if not counts.has(s.item):
			order.append(String(s.item))
		counts[s.item] = int(counts.get(s.item, 0)) + int(s.qty)
	var out := []
	for item in order:
		var k := int(keep.get(item, 0))
		if k == 0 and _is_tool(defs, item):
			k = 1
		if int(counts[item]) > k:
			out.append([item, int(counts[item]) - k])
	return out


## 0.65: whether a piece of gear is of a kind its carrier has taken off by choice: a weapon of a
## kind held empty, a shield with the shield off, clothing of a slot left bare.
static func _taken_off(e, d: Dictionary) -> bool:
	if not (e.ai.has("hand") or e.ai.has("wear")):
		return false
	if d.has("weapon") and bare(e, String(d.weapon.get("kind", ""))):
		return true
	if int(d.get("block", 0)) > 0 and bare(e, "shield"):
		return true
	return String(d.get("slot", "")) != "" and Needs.bare(e, String(d.slot))


## Whether `storage` holds anything to fight with or wear for a blow (a weapon, a shield, armour).
static func _holds_gear(defs, storage: Array) -> bool:
	for s in storage:
		var d: Dictionary = defs.get_def("items", s.item)
		if d.has("weapon") or int(d.get("block", 0)) > 0 or int(d.get("armour", 0)) > 0:
			return true
	return false


## The day step (Chronicle._member_day): what they'd take from the home store, taken (a few
## pieces at most: a weapon, a shield, a cap).
## 0.58: from every store at home (`store` first): the spears are in the armoury now.
static func take_from(world, defs, e, store) -> void:
	if store == null or e.id == world.pc:
		return
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.home_area(world, e)
	var stock: Array = Places.stock_from(world, defs, home, store) if home.size != Vector2i.ZERO else store.storage
	if not _holds_gear(defs, stock):
		return   # (most days a store holds nothing to fight with or wear: weighing what they'd want was most of this)
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	for i in 3:
		var w := want(defs, e, stock)
		if not w.is_empty() and String(w.pid) != "":
			w = _head_take(defs, e, stock)   # something to make first: a cap is still taken
		if w.is_empty() or String(w.pid) != "":
			return
		var q := finest(stock, String(w.item))   # 1.3: the finest at home, not the first store's
		var from = Places.store_with(world, defs, home, String(w.item), null, store, q) if home.size != Vector2i.ZERO else store
		if from == null or Inventory.move(from.storage, e.inventory, String(w.item), 1, q).qty <= 0:
			return
		var twice: int = Inventory.count(e.inventory, String(w.item)) - 1
		if twice > 0 and int(defs.get_def("items", String(w.item)).get("block", 0)) > 0:
			Inventory.move(e.inventory, from.storage, String(w.item), twice)   # 1.7: the plainer shield hung up where the finer one was
		stock = Places.stock_from(world, defs, home, store) if home.size != Vector2i.ZERO else store.storage
