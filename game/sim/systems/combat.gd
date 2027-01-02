extends RefCounted
## Combat (design 4.8) on Cairn's chassis (Yochai Gal, CC-BY-SA 4.0: CREDITS.md), adapted:
## blows in hand always hit (0.54.2: shots, a bow's or a bolt's, can miss: hit_chance); the roll is for damage, less the target's armour; damage comes off
## HP first and then Strength; at Strength 0 the entity dies. A hit that takes Strength is
## a critical, and may leave a lasting injury (systems/injuries.gd). Morale is a Willpower
## save (d20 at or under WIL); failing it means fleeing.
##
## Stance-driven (design 4.8): every person has an intent (target priority, risk, retreat
## threshold) and a method (reach, weapon kind), both data. Every combat.round_seconds a
## combatant acts by its stance: picks a target, closes or holds, strikes when in reach,
## runs when its intent or its HP says so. Animals act by their definition instead.
##
## Everything that affects a decision is on the entity (e.combat, e.stance, e.ai), so a
## fight replayed from a save is the same fight. e.combat, while it is not empty:
##   target       the entity it is attacking (absent when holding or fleeing)
##   engaged_by   ids of those attacking it
##   next         game time of its next round
##   move         seconds banked toward its next step (closing or fleeing), reset when it strikes
##   side_start   the most fighters its side has had in this fight (for the morale ratio)
##   morale_checked, bled   this fight's morale checks already made (0.66: first_loss, the first loss's)
##   panic        a failed morale check: intent is flee until the fight is over
##   was          the intent to go back to afterwards (panic, or an ally called to protect)
##   flight       running without a target (unarmed people, broken or hunted animals)
##   hold         holding ground, watching a hostile that hasn't come close yet
##   fought       a blow was struck: the end is recorded as fight_over
##   used         0.43: the method of their last blow (a change is said once: took_up)
##   gave_ground  0.43: Defensive below its threshold has stepped back (said once a fight)
##   dazed_at     0.43: when a stunning blow last dazed them (no second daze straight after)
##   strike_at    0.43: the earliest their next blow can fall (combat.strike_seconds after the last)
##   subdued      0.43: beaten under Subdue and let go (a beast that had already broken and run counts)
##   waited, pressing   0.44 (systems/team.gd): rounds an Aggressive has held for an ally against a group; going in now
##   guard        0.44: the ally a Protect is watching over
##   covered      0.44: the allies they've stepped in front of this fight (each said once)
##   hurt_by, hurt_at   0.50.3: a beast's last hurt, by whom and when (`charges_when_hurt`: _angry_at)
##   charging, charged  0.50.3: a beast going for whoever hurt it (at a run); its charge said once a fight
##   cornered     0.50.3: an at_bay beast turned on whoever drove it into a corner (their id)
##   fought_with  0.72.2: the people it has gone for or been gone for by this fight (ids): their
##                party and household are the other side for the rest of it (same_side)

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Magic := preload("res://sim/systems/magic.gd")   # bolts (slice 4): a spell as a ranged weapon; magic.gd never calls back
const Groups := preload("res://sim/systems/groups.gd")  # groups (slice 6): a group's people defend each other through their bond
const Arms := preload("res://sim/systems/arms.gd")      # 0.42: the hand (a shield beside a one-handed weapon), armour by slot, stun and cleave
const Light := preload("res://sim/systems/light.gd")    # 0.87: lit ground at night is a refuge from beasts
const Cover := preload("res://sim/systems/cover.gd")    # 0.66: a palisade is cover in a live fight (shots miss more, no blow across, no climbing it from outside)
const SLEEP := "res://sim/systems/sleep.gd"   # 0.80: out cold (looked up: it reaches Needs)
const SLUMBER := "res://sim/systems/slumber.gd"   # 0.70: wild and feral beasts sleep (looked up: it reaches back here)
const RESTLESS := "res://sim/systems/restless.gd"   # 1.6: the restless dead
const COVENANT := "res://sim/systems/covenant.gd"   # 0.84: covenants, and a head challenged to a fight to the death
const HERDS := "res://sim/systems/herds.gd"       # 0.70: herds flee or stand; wolves choose (preloads this file: looked up)
const TEAM := "res://sim/systems/team.gd"               # 0.44: fighting together (team.gd preloads this file: looked up, not preloaded)
const FORMATIONS := "res://sim/systems/formations.gd"   # 0.67: a side in its leader's formation (preloads this file: looked up)
const LIVESTOCK := "res://sim/systems/livestock.gd"     # 0.72: a household's animals (preloads this file: looked up)
const COMPANION := "res://sim/systems/companion.gd"
const THREAT := "res://sim/systems/threat.gd"
const SALLY := "res://sim/systems/sally.gd"
const DARK := "res://sim/systems/dark.gd"   # 0.99: the hollow art in a fight (stance_hollow_cast)
const ANIMALS := "res://sim/systems/animals.gd"   # 0.99: a wounded beast is slower
const REMEDIES := "res://sim/systems/remedies.gd"   # 0.89: a healing draught drunk in a fight
const BELT := "res://sim/systems/belt.gd"   # 0.92: the potion belt
const CARDS := "res://sim/systems/cards.gd"   # 0.75: the player's stance cards (cards.gd preloads this file: looked up)

## Tiles: a hostile this close means a fight is on (the screen's bar, the AI's attention).
const NEAR := 12
## 0.70 (playtest: "fights are still a weird combination of wait and fight, like I have to click
## wait sometimes to start fighting"): how far off the player's side may be fighting and still be
## the player's fight. Their own fight goes on, and they are drawn back into it, while their side's
## does within this; at NEAR (the raid on the homestead, day 312) it ended twice with the band still
## in the yard and the clock stopped.
const PC_SIDE := 20
## A defensive character strikes whoever comes this close; further off they only watch.
const REACH_OUT := 2
## Unarmed counts as a melee weapon of d4 (COMBAT_PLAN).
const UNARMED := {"kind": "melee", "damage": "d4", "range": 1}
## Each attack counts as ten minutes' practice of melee or ranged.
const PRACTICE_HOURS := 1.0 / 6.0
const STEPS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
## 0.91.1 (designer: "villagers four way. animals etc too"): the ways anyone steps, north, south,
## east and west (STEPS' first four). STEPS stays for what lies beside someone (reach, a spot).
const WAYS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const NONE := {}
const NO_LIST := []
static var _riposting := false   # 0.95: the blow under way is a riposte (_strike marks its event)


# --- queries ------------------------------------------------------------------------------

## Chebyshev distance: a diagonal neighbour is 1 away, as it is for melee reach.
static func dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## 0.91.1: how far a four-way step leaves `a` from `b`, for greedy steppers choosing among WAYS:
## the longer side first (x4), then the walk (so a step along either side toward `b` is nearer,
## and the longer side is taken first: a stair, not an L).
static func way_dist(a: Vector2i, b: Vector2i) -> int:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return maxi(dx, dy) * 4 + dx + dy


static func in_combat(_world, e) -> bool:
	return not e.combat.is_empty()


## 0.62 (the player's day-197 raid: two of the Ashcombe band, turned back and not hostile, came to
## a fellow's side and struck their own): one party, one side whatever their flags say. Two
## raiders out for the same place (a band's raid, Raids.start), or two of one band (the camp's
## home: `group:<id>`), raiding or not. Never the player's village (a village home).
static func one_party(world, a, b) -> bool:
	if a == b or a.kind != "person" or b.kind != "person":
		return false
	if _raiding_together(a, b):
		return true
	var home := Places.home_id(world, a)
	return home != "" and Places.is_group_home(home) and Places.home_id(world, b) == home


## 0.62: o is against e: hostile to e's side (o flagged, e not) or going for e, and never one of
## e's own party. The one foe rule: hostiles_near, pressed and watch read it.
static func against(world, e, o) -> bool:
	if o == e or not ((o.hostile and not e.hostile and not raid_kin(world, e, o)) or int(o.combat.get("target", -1)) == e.id):
		return false
	return not one_party(world, e, o)


## 0.83.2: whether `o` is hostile to `viewer` (the map's red name, the stance's foe): `against`'s one
## rule, named for the screen.
static func hostile_to(world, viewer, o) -> bool:
	return viewer != null and o != null and o.alive and against(world, viewer, o)


## 0.83.2 (the designer: "why would Drogo show red if he was on a raid? Surely he wouldn't be hostile
## because he's from my village?"): a raider's flag is against the village raided and whoever stands
## with it, not against their own: one of the raider's own village (a map place, not a band's camp:
## one_party has those), or of the raider's band out, is no foe of theirs for it. Going for them
## (`target`) is another matter, and still makes them one.
static func raid_kin(world, e, o) -> bool:
	if not o.ai.has("raid") or e.kind != "person" or o.kind != "person":
		return false
	var home := Places.home_id(world, o)
	if home != "" and not Places.is_group_home(home) and home != String(o.ai.raid.get("place", "")) and own_village(world, e) == home:
		return true
	if (e.ai.has("follow") or e.ai.has("sally")) and (o.ai.has("follow") or o.ai.has("sally")):
		var Orders = Lazy.l("res://sim/systems/orders.gd")
		var l = Orders.band_leader(world, e)
		return l != null and l == Orders.band_leader(world, o)
	return false


## The village `e` belongs to: their home; for the player with none of their own (out on the road, a
## newcomer still unhoused: the designer's Yara on day 421), the line's village (Villages.line_home).
static func own_village(world, e) -> String:
	var h: String = Places.home_id(world, e)
	if h == "" and e.id == world.pc:
		h = Lazy.l("res://sim/systems/villages.gd").line_home(world)
	return h


## 0.62: a and b fight on one side: one party, else the same flag (people with people: callers
## ask the kind and whether one is going for the other). The one ally rule: the side's morale,
## Team's allies and foes, a ward, threat_to_ally, no walking through a foe.
## 0.72.2 (playtest: a band at its camp, set upon by the player's household, none of them flagged:
## the band's Protect fighters stood guard over the household's archers, "covered" them, and its
## Aggressive waited on them as friends, while those archers shot the band down): with the same
## flag, two are not of one side while either is going for the other or for one of the other's
## own (their party, or their household).
static func same_side(world, a, b) -> bool:
	if one_party(world, a, b):
		return true
	return a.hostile == b.hostile and not _goes_for_theirs(world, a, b) and not _goes_for_theirs(world, b, a)


## 0.72.2: a is going for b, or for one of b's own (b's party: a band's people, raiders together; or
## b's household), or has gone for or been gone for by one of them this fight (`fought_with`: a
## moment between foes, a target down and the next not yet chosen, doesn't make friends of them).
static func _goes_for_theirs(world, a, b) -> bool:
	if a.kind != "person" or b.kind != "person" or a.combat.is_empty():
		return false
	var ids: Array = a.combat.get("fought_with", NO_LIST)
	if a.combat.has("target") and not ids.has(int(a.combat.target)):
		ids = ids + [int(a.combat.target)]
	if ids.is_empty():
		return false
	var home := Places.home_id(world, b)
	for id in ids:
		var t = world.entities.get(int(id))
		if t == null or t == a or t.kind != "person":
			continue
		if t == b or one_party(world, t, b) or (home != "" and Places.home_id(world, t) == home):
			return true
	return false


## Living hostile entities within `radius` of e (hostile to its side), plus anyone targeting e.
static func hostiles_near(world, defs, e, radius := NEAR) -> Array:
	var out := []
	if e.pos == null:
		return out
	for o in world.bubble():   # 0.79 (speed: the screen asks 20 times a second): the bubble's, in id order (the tier-1 of everyone)
		if o == e or not o.alive or o.pos == null or o.tier != 1:
			continue
		if dist(o.pos, e.pos) > radius:
			continue
		if against(world, e, o) and not (o.ai.has("restless") and Lazy.l(RESTLESS).kept_out(world, defs, e, o)):   # 0.62: never one of their own party
			out.append(o)
	return out


## 0.45: one of e's own: a housemate (a map place or a band's camp), a friend or a partner:
## those whose fight e's is too. Not e themself.
static func is_mine(world, e, t) -> bool:
	if t == e or t.kind != "person" or e.kind != "person":
		return false
	var home := Places.home_id(world, e)
	if home != "" and Places.home_id(world, t) == home:
		return true
	for b in Social.bonds_between(world, e.id, t.id):
		if b.type == "friend" or b.type == "partner":
			return true
	return false


## 0.45 (the player's day-130 raid): those within `radius` of e going for one of e's own (is_mine),
## who aren't e's own themselves: a fight isn't over while someone is still beating one of
## yours, raider or not (Idony wasn't flagged hostile, and the household's fight ended with
## Cole's death while she went on at Wren for twenty-five minutes).
static func on_mine(world, e, radius := NEAR) -> Array:
	var out := []
	if e.pos == null or e.kind != "person":
		return out
	for o in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if o == e or o.kind != "person" or not o.alive or o.pos == null or o.tier != 1 or not o.combat.has("target"):
			continue   # (a beast on one of theirs is hostile, and seen as that)
		if dist(o.pos, e.pos) > radius:
			continue
		var t = world.entities.get(int(o.combat.target))
		if t == null or t == e or not t.alive or not is_mine(world, e, t) or is_mine(world, e, o) or one_party(world, e, o):
			continue
		out.append(o)
	return out


## 0.72 (playtest: "A boar wandered onto the homestead, I attacked it and Orrin stood next to me and
## did nothing, he probably should have helped"): the wild beasts within `radius` of e (PC_SIDE: the
## reach of the player's side fight, the same for everyone) in a fight with one of e's own at or near
## e's home (its area and outskirts: Places.on_outskirts): going for e, one of theirs or an animal the
## household keeps; or one of theirs (not e: their own fight is theirs already) going for a beast that
## fights back (it turns at bay, charges when hurt, is hostile, or has turned on someone). Before, a
## beast counted only while it was hostile and going for one of theirs: a boar isn't hostile, and in
## the yard it runs (it gives up on anyone in a settlement: _prune), so a housemate fighting one was
## nobody else's fight. Someone's kept animal or companion is never one; a hunted rabbit or deer is
## the hunter's own; a beast nobody is fighting is left alone; away from home, as before.
## `pool`: the entities to look among (Combat.watch hands it the minute's threats), else everyone.
## `with_self`: e's own fight with a beast at home counts too (their round: a boar driven to run in
## the yard is chased off the home's ground, not let go at the first step, as the player would).
static func beast_on_mine(world, defs, e, radius := PC_SIDE, pool = null, with_self := false) -> Array:
	var out := []
	if e.pos == null or e.kind != "person" or not e.alive:
		return out
	var home := Places.home_id(world, e)
	if home == "":
		return out
	var area := Places.area(world, home)
	if area.size == Vector2i.ZERO:
		return out
	for o in (pool if pool != null else world.entity_ids().map(func(id): return world.entities[id])):
		if o.kind != "animal" or o.combat.is_empty() or not o.alive or o.pos == null or o.tier != 1 or dist(o.pos, e.pos) > radius:
			continue
		if _beast_fights_mine(world, defs, e, o, home, area, with_self):
			out.append(o)
	return out


static func _beast_fights_mine(world, defs, e, o, home: String, area: Rect2i, with_self := false) -> bool:
	if int(o.owner) >= 0 or not Places.on_outskirts(world, area, o.pos):
		return false
	var t = world.entities.get(int(o.combat.get("target", -1)))
	if t != null and not t.alive:
		t = null
	if t != null:
		if t == e or is_mine(world, e, t):
			return Lazy.l(COMPANION).keeper(world, o) == null
		if t.kind == "animal" and int(t.owner) >= 0 and Lazy.l(LIVESTOCK).place_of(world, t) == home:
			return Lazy.l(COMPANION).keeper(world, o) == null
	var fights_back: bool = o.hostile or t != null
	if not fights_back and defs != null:
		var d: Dictionary = defs.get_def("animals", o.animal)
		fights_back = bool(d.get("at_bay", false)) or bool(d.get("charges_when_hurt", false))
	if not fights_back:
		return false
	for x_id in o.combat.get("engaged_by", NO_LIST):
		var x = world.entities.get(int(x_id))
		if x != null and x.alive and int(x.combat.get("target", -1)) == o.id and ((x == e and with_self) or is_mine(world, e, x)):
			return Lazy.l(COMPANION).keeper(world, o) == null
	return false


## 0.72: whether e takes up a beast fight of the household's (beast_on_mine) by themself: a grown
## fighter (Threat.fighter: not a child; the old for less, but they count), in their right mind, not
## laid up or badly hurt (Sally's rule for those led out), and not on Flee. The player decides for themself.
static func takes_up_beasts(world, defs, e) -> bool:
	return fit_to_fight(world, defs, e)


## 0.72.2: fit to be called into a fight at all (the same test as takes_up_beasts, Sally's for those
## led out): grown, in their right mind, not laid up, not badly hurt, not on Flee. Someone who isn't
## is never asked to come to a friend's side, so never one who broke their word by staying out.
static func fit_to_fight(world, defs, e) -> bool:
	if e.in_break or String(e.stance.get("intent", "")) == "flee" or Lazy.l(SALLY).badly_hurt(e):
		return false
	if Lazy.l("res://sim/systems/disease.gd").bedridden(defs, e):
		return false
	if Lazy.l(SLEEP).out_cold(defs, e):
		return false   # 0.80: collapsed: lying where they fell, nobody's to call
	return Lazy.l(THREAT).fighter(world, defs, e) > 0.0


## Everyone who could start or be in a fight right now: living hostiles in the bubble and
## anyone already fighting. Worked out once a minute by Sim; empty means nothing to watch.
static func threats(world) -> Array:
	var out := []
	for o in world.bubble():   # 0.72.1 (speed): only the bubble can be a threat (tier 1), in id order as before
		if o.alive and o.pos != null and o.tier == 1 and (o.hostile or not o.combat.is_empty()):
			out.append(o)
	return out


## 0.62.1 (the player's day-235 raid: the household fought the Redbank band four tiles from her for
## fourteen minutes and she stood there): the fight of e's side within sight. Those within NEAR of e,
## in the bubble and in a fight, who fight e's side: anyone going for e or one of e's own (on_mine's
## rule); a hostile person (a raider, the restless dead) going for, or fought by, a person of e's
## side; a hostile beast going for e or one of e's own; 0.72: a wild beast in a fight with one of e's
## own at or near home (beast_on_mine). A beast minding its own business, or one a hunter is after
## away from home, is no fight of the side's. `first`: stop at the first (a yes or no). Read by
## `watch` and `join` for the player, and by the screen (the Fight toggle, the slowed clock).
static func side_fight(world, e, first := false) -> Array:
	var out := []
	if e.pos == null or e.kind != "person" or not e.alive:
		return out
	var radius := PC_SIDE if e.id == world.pc else NEAR
	for o in world.bubble():   # 0.72.1 (speed): the bubble's, in id order (the screen asks every frame)
		if o == e or not o.alive or o.pos == null or o.tier != 1 or o.combat.is_empty():
			continue
		if dist(o.pos, e.pos) > radius or one_party(world, e, o):
			continue
		if _fights_side(world, e, o):
			out.append(o)
			if first:
				break
	return out


static func _fights_side(world, e, o) -> bool:
	var t = world.entities.get(int(o.combat.get("target", -1)))
	if t != null and not t.alive:
		t = null
	var on_mine_now: bool = t != null and (t == e or is_mine(world, e, t))
	if o.kind != "person":
		if o.hostile and on_mine_now:
			return true
		var home := Places.home_id(world, e)   # 0.72: a beast fought at home (beast_on_mine)
		return home != "" and _beast_fights_mine(world, world._defs, e, o, home, Places.area(world, home))
	if on_mine_now:
		return t == e or not is_mine(world, e, o)
	if not (o.hostile and not e.hostile):
		return false
	if t != null and t.kind == "person" and same_side(world, t, e):
		return true
	for x_id in o.combat.get("engaged_by", NO_LIST):
		var x = world.entities.get(int(x_id))
		if x != null and x.alive and x != o and x.kind == "person" and same_side(world, x, e):
			return true
	return false


## 0.62.1: e joins the fight of their side within sight (the player's Fight toggle: the `join_fight`
## command; villagers come to it by `watch`): the foe the stance picks (Combat's own choice; the
## nearest for a stance that picks none), and the fight is theirs until their side's is over
## (`watching`). On Flee they run from it. "" or why not.
static func join(world, defs, e) -> String:
	if not e.combat.is_empty():
		return ""   # in it already
	var foes := side_fight(world, e)
	if foes.is_empty():
		return "There's no fight here."
	if String(e.stance.get("intent", "")) == "flee":
		_stop(world, e)
		e.combat = {"next": world.time, "move": 0, "flight": true, "watching": true}
		return ""
	var t = _choose_target(world, defs, e, foes)
	if t == null:
		t = _nearest(e, foes)
	engage(world, defs, e, t)
	if not e.combat.is_empty():
		e.combat["watching"] = true
	return ""


## An attribute as it stands, injuries counted (Combat's saves use this).
static func attr(defs, e, name: String) -> int:
	return int(e.attributes.get(name, 10)) + Injuries.attr_delta(defs, e, name)


static func set_stance(world, defs, e, intent: String, method: String) -> String:
	if not defs.has("intents", intent):
		return "unknown intent \"%s\"" % intent
	if not defs.has("methods", method):
		return "unknown method \"%s\"" % method
	if e.combat.get("panic", false):
		if intent != "flee":
			# 0.45: choosing to stand is a try at steadying (Combat.rally), once its minute has come.
			if world.time < int(e.combat.get("rally_at", 0)):
				return "%s is panicking and can't think straight yet." % e.name
			e.combat["was"] = intent
			e.stance.method = method
			if not rally(world, defs, e):
				return "%s tries to steady, and can't. Again in a minute." % e.name
			return ""
		e.stance = {"intent": intent, "method": method}   # a method changed while running: the panic's `was` stands
		return ""
	if not e.combat.is_empty() and String(e.stance.get("method", "")) != method:
		e.combat["chose"] = true   # 0.75: the next change of weapon is the player's choice, said plainly (_note_method)
	e.stance = {"intent": intent, "method": method}
	e.combat.erase("was")  # a stance chosen now isn't undone when the fight ends
	return ""


## The method they'll actually use: their chosen one, or its fallback when it can't be used
## this round (no sling: melee). Unarmed is melee, so there is always one. Magic's "gear" is
## a bolt spell known (slice 4); a neighbour too spent to pay for one falls back too. 0.43:
## the chain is the data's (magic -> ranged -> melee), and a method whose data says it doesn't
## work `in_melee` (a sling, a bow) gives way while a foe is at arm's length (`pressed`: there's
## no loosing an arrow at someone swinging an axe at you). Without `world` nothing presses.
static func effective_method(world, defs, e) -> String:
	return blow_method(world, defs, e)[0]


## [method, why]: why is "" for the stance's own method, else why the stance's own method
## gave way: "spent" (a bolt known, none payable), "none" (nothing of its kind carried or
## known), "pressed" (a foe at arm's length and the method doesn't work in melee).
## 0.75: `own`, the method to start the chain from (a card's slot, Cards.blow); "" the stance's.
static func blow_method(world, defs, e, own := "") -> Array:
	var m: String = own if own != "" else (e.stance.get("method", "melee") if e.stance is Dictionary else "melee")
	var why := ""
	for i in 4:  # fallbacks are a short chain; the data is checked for dangling ones, not loops
		var d: Dictionary = defs.get_def("methods", m)
		if d.is_empty():
			return ["melee", why]
		var no := _gives_way(world, defs, e, m)
		if no == "":
			return [m, why]
		if why == "":
			why = no   # the first reason is the one to say: too spent, nothing to shoot, pressed
		if d.fallback == "" or d.fallback == m:
			return ["melee", why]
		m = d.fallback
	return ["melee", why]


## Why method `m` can't be used this round ("" when it can): "spent", "none" or "pressed".
static func _gives_way(world, defs, e, m: String) -> String:
	var d: Dictionary = defs.get_def("methods", m)
	var kind: String = d.get("needs_weapon_kind", "melee")
	var no := ""
	if kind == "magic":
		if not Magic.bolt_ready(defs, e, world != null and e.id != world.pc):
			no = "none" if Magic.best_bolt(defs, e).is_empty() else "spent"
		elif Magic.bolts_cooling(defs, e, world != null and e.id != world.pc):
			no = "cooling"   # 0.82: every bolt they could pay for is still gathering
		elif _beyond_bolt(world, defs, e):
			no = "beyond"
		elif world != null and _no_foe_to_draw(world, defs, e):
			no = "no_foe"   # 0.99: Foes only, and no foe within the hollow art's reach to pay for it
	elif kind != "melee" and Needs.carried_weapon(defs, e, kind).is_empty():
		no = "none"
	if no == "" and not bool(d.get("in_melee", true)) and pressed(world, e):
		no = "pressed"
	return no


## 0.99 (stance_hollow_cast): "Foes only" and nobody against them within the art's reach who could pay.
static func _no_foe_to_draw(world, defs, e) -> bool:
	if Lazy.l(DARK).fight_pay(defs, e) != "foes":
		return false
	var c: Dictionary = e.combat if e.combat is Dictionary else NONE
	var t = world.entities.get(int(c.get("target", -1))) if not c.is_empty() else null
	var bolt := String(Magic.bolt_weapon(defs, e).get("spell", ""))
	return bolt != "" and Lazy.l(DARK).fight_payer(world, defs, e, t, bolt) is bool


## Who pays for a bolt `attacker` looses at `target`: null the caster, else whom the art draws on.
static func _bolt_payer(world, defs, attacker, target, spell: String):
	var p = Lazy.l(DARK).fight_payer(world, defs, attacker, target, spell)
	return null if p is bool else p


## 0.58 (the player, Aggressive · Magic with a longbow, raiders 9-12 tiles off: "I didn't move into
## range after I pressed fight so I didn't do anything"): the foe they are after (their target,
## else the nearest who means them harm) is past the bolt's reach and within a carried ranged
## weapon's, so they shoot it as they close, and cast once it is within the bolt's reach. The
## distance at the moment decides; nothing is kept (a foe walking in turns it back to the bolt).
static func _beyond_bolt(world, defs, e) -> bool:
	if world == null or e.pos == null or e.kind != "person":
		return false
	var rw := Needs.carried_weapon(defs, e, "ranged")
	if rw.is_empty():
		return false
	var c: Dictionary = e.combat if e.combat is Dictionary else NONE
	if c.is_empty():
		return false   # (out of a fight there's no foe to be out of reach of)
	# The nearest of their target and the foes about: nobody within the bolt's reach, and someone
	# within the bow's (the round then shoots whoever that is: `_person_round`).
	var d := 1 << 30
	var t = world.entities.get(int(c.get("target", -1)))
	if t != null and t.alive and t.pos != null:
		d = dist(t.pos, e.pos)
	var n = _nearest(e, hostiles_near(world, defs, e))
	if n != null and n.pos != null:
		d = mini(d, dist(n.pos, e.pos))
	var bolt := maxi(1, int(floor(int(Magic.bolt_weapon(defs, e).get("range", 1)) * Injuries.ranged_mult(defs, e))))
	if d <= bolt:
		return false
	var shot := maxi(1, int(floor(int(rw.weapon.get("range", 1)) * Injuries.ranged_mult(defs, e))))
	return d <= shot


## The stance's method and its fallbacks in order (magic, ranged, melee).
static func _chain(defs, own: String) -> Array:
	var out := [own]
	var m := own
	for i in 4:
		var fb := String(defs.get_def("methods", m).get("fallback", ""))
		if fb == "" or fb == m or out.has(fb):
			break
		out.append(fb)
		m = fb
	if not out.has("melee"):
		out.append("melee")
	return out


## 0.43: someone who means them harm is at arm's length (a hostile, or anyone going for
## them), not running and not beaten: shooting is out, it's hand to hand.
static func pressed(world, e) -> bool:
	if world == null or e.pos == null:
		return false
	for o in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone)
		if o == e or not o.alive or o.pos == null or o.tier != 1 or dist(o.pos, e.pos) > 1:
			continue
		if not against(world, e, o):
			continue
		if o.combat.get("flight", false) or o.combat.get("panic", false) or _beaten(o):
			continue
		if o.kind == "person" and o.action != null and o.action.type == "sleep":
			continue   # 0.80: lying collapsed beside them presses nobody
		return true
	return false


## The weapon definition's "weapon" part (or UNARMED) a person would strike with.
static func weapon_of(defs, e, method: String) -> Dictionary:
	if e.kind == "animal":
		var d: Dictionary = defs.get_def("animals", e.animal)
		var bite := {"kind": "melee", "damage": d.get("damage", "d4"), "range": 1}
		if e.ai.has("fierce"):
			bite["bonus"] = int(e.ai.fierce)   # 0.67.1: an Arena beast matched to a strong side bites harder (Arena._beasts)
		return bite
	var kind: String = defs.get_def("methods", method).get("needs_weapon_kind", "melee")
	if kind == "magic":  # the best bolt spell known, as a weapon {kind, damage, range, spell}
		var b := Magic.bolt_weapon(defs, e)
		return b if not b.is_empty() else UNARMED
	# 0.42: the weapon their grip takes up (Arms.hand: by the intent's `grip`, a shield
	# beside a one-handed weapon counting); 0.30: a good or fine one has `bonus` damage.
	var w := Arms.weapon(defs, e, kind)
	return w if not w.is_empty() else UNARMED


## How far they can strike with a method: the weapon's reach (a lost eye halves a ranged
## one, and a bolt is a ranged blow).
static func reach(defs, e, method: String) -> int:
	var w := weapon_of(defs, e, method)
	var r := int(w.get("range", 1))
	if w.get("kind", "melee") in ["ranged", "magic"]:
		r = maxi(1, int(floor(r * Injuries.ranged_mult(defs, e))))
	return r


## Expected damage a round, for "most dangerous".
static func threat_of(defs, e, world = null) -> float:
	if e.kind == "animal":
		return _avg(defs.get_def("animals", e.animal).get("damage", "d4"))
	var m := effective_method(world, defs, e)
	var w := weapon_of(defs, e, m)
	return _avg(w.get("damage", "d4")) + int(w.get("bonus", 0)) + _skill_bonus(defs, e, m)


## 0.50.3: a shot at an animal counts this share of the hunting skill with ranged (a hunter
## knows where the beast will be; Stances.WORK_RANGED weighs hunting the same for a sling).
## Before, hunting added nothing to any blow: the player's hunting 5, ranged 0 shot as a beginner.
const HUNT_SHARE := 0.5

static func _skill_bonus(defs, e, method: String, target = null) -> int:   # 0.35: the effective level (Work.effective_level)
	var level := float(e.skills.get(_skill_for(method), 0.0))
	if method == "ranged" and target != null and target.kind == "animal":
		level += HUNT_SHARE * float(e.skills.get("hunting", 0.0))
	return int(floor(Work.effective_level(defs, level) / 4.0))


## 0.54.2 (playtest: "I'm one-shotting every rabbit I come across with hunting 6 and ranged 0...
## it's with a longbow but that should affect how hard I hit, not how often"; then "add the same
## to hit roll for offensive magic so firebolt is less of a flamethrower"): a shot can miss. A
## shot is a blow by a ranged weapon (sling, bow, longbow) or a bolt (any combat spell thrown in
## a fight, past arm's length); a blow in hand (stone fist's too), and every spell that isn't a
## bolt, still always lands (Cairn).
## The chance, one number from `hit_chance`, clamped to AIM_LEAST..AIM_MOST:
##   AIM_BASE
##   + AIM_PER_LEVEL x the effective level of the shot's skill (ranged; magic for a bolt), with
##     HUNT_SHARE of hunting at an animal (a hunter's eye reads the beast, bow or bolt alike)
##   + AIM_PER_ATTR x (Dexterity - 10) for a bow or sling, (Willpower - 10) for a bolt
##   - AIM_PER_TILE x the tiles beyond AIM_CLOSE (point-blank), out to the reach
##   - the target's evasion: an animal's `evade` (data: small and quick prey high, big beasts
##     low), plus AIM_COMING when it is coming straight at the shooter (0.54.2, the player on his
##     boar: head-on and fast is hard to stop, not easy: a charging boar, a wolf closing); a person AIM_PERSON (dodging), AIM_RUNNING more while running (a moving
##     target), nothing asleep or beaten.
## The weapon sets the damage only: a longbow hits harder than a bow, not more often.
const AIM_BASE := 0.665
const AIM_PER_LEVEL := 0.03
const AIM_PER_ATTR := 0.015
const AIM_CLOSE := 2
const AIM_PER_TILE := 0.04
const AIM_COMING := 0.1   # 0.54.2: harder (it was 0.15 easier)
const AIM_PERSON := 0.05
const AIM_RUNNING := 0.1
const AIM_LEAST := 0.08
const AIM_MOST := 0.95


## Whether a blow by this weapon (weapon_of's form) is a shot that rolls to hit: a ranged
## weapon or a bolt with a reach past arm's length. A bolt of reach 1 (stone fist) is a blow in
## hand, thrown from beside the foe as a club is swung, and lands as one does.
static func is_shot(weapon: Dictionary) -> bool:
	var kind := String(weapon.get("kind", "melee"))
	return kind == "ranged" or (kind == "magic" and int(weapon.get("range", 1)) > 1)


## The chance a shot by `shooter` at `target` lands (1.0 for a blow that always lands: a blow
## in hand, a beast's bite). `dist` -1: where they stand now. `method` "": the one they'd use.
static func hit_chance(world, defs, shooter, target, dist_tiles := -1, method := "") -> float:
	if shooter.kind != "person":
		return 1.0
	if method == "":
		method = effective_method(world, defs, shooter)
	var weapon := weapon_of(defs, shooter, method)
	if not is_shot(weapon):
		return 1.0
	var magic: bool = String(weapon.kind) == "magic"
	var level := float(shooter.skills.get("magic" if magic else "ranged", 0.0))
	if target != null and target.kind == "animal":
		level += HUNT_SHARE * float(shooter.skills.get("hunting", 0.0))
	var p := AIM_BASE + AIM_PER_LEVEL * Work.effective_level(defs, level)
	p += AIM_PER_ATTR * float(attr(defs, shooter, "willpower" if magic else "dexterity") - 10)
	var d := dist_tiles
	if d < 0:
		d = dist(shooter.pos, target.pos) if shooter.pos != null and target != null and target.pos != null else AIM_CLOSE
	p -= AIM_PER_TILE * float(maxi(0, d - AIM_CLOSE))
	p -= evasion(world, defs, shooter, target)
	if world != null and shooter.pos != null and target != null and target.pos != null:
		p -= Cover.shot_cover(world, defs, shooter.pos, target.pos)   # 0.66: on or behind a palisade, shot at from outside it
	return clampf(p, AIM_LEAST, AIM_MOST)


## How hard `target` is to hit for `shooter` (hit_chance's target term).
static func evasion(world, defs, shooter, target) -> float:
	if target == null:
		return 0.0
	if target.kind == "animal":
		var ev := float(defs.get_def("animals", target.animal).get("evade", 0.0))
		var c: Dictionary = target.combat
		if world != null and Lazy.l(SLUMBER).dozy(world, target):
			return minf(ev, 0.0) - Lazy.l(SLUMBER).DOZY_EASE   # 0.70: asleep, or caught so a round ago: it doesn't dodge
		if not c.is_empty() and int(c.get("target", -1)) == shooter.id and not c.get("flight", false):
			ev += AIM_COMING   # coming straight at them: a charge, a wolf closing (0.54.2: harder to stop, not easier)
		return ev
	if (target.action != null and String(target.action.get("type", "")) == "sleep") or _beaten(target):
		return 0.0
	if climbing(target):   # 0.77: halfway up a wall: no dodging, no shield
		return -CLIMB_EASE
	var ev := AIM_PERSON
	var c: Dictionary = target.combat
	var intent := String(target.stance.get("intent", "")) if target.stance is Dictionary else ""
	if c.get("flight", false) or c.get("panic", false) or (not c.is_empty() and intent == "flee"):
		ev += AIM_RUNNING
	return ev


## 0.95 (the designer: "a shield blocks a shot outright with a chance before armour"): an arrow or a
## sling-stone that would land is taken on the shield with its `block_shot` chance (a round shield
## 0.15, a tower shield 0.30), only while it is carried with a hand free for it (the rule of its
## armour: Arms.shield_held), and never a spell's bolt. One rule: 0.69.1's `shot_cover` (a tower
## shield made shots at its holder miss 0.15 more) is folded into this and gone, so a tower shield
## is not counted twice. A blocked shot does nothing more, and may crack the board (`breaks_in_use`:
## _shield_wear). 0 for a beast, a bolt, or no shield in hand.
static var block_off := false   # (tools: the sims' "without blocks" rows)

static func shot_block_of(world, defs, target, weapon: Dictionary = UNARMED) -> float:
	if block_off or target == null or target.kind != "person" or String(weapon.get("kind", "ranged")) == "magic":
		return 0.0
	if climbing(target) or _beaten(target) or (target.action != null and String(target.action.get("type", "")) == "sleep"):
		return 0.0   # (halfway up a wall, beaten, or asleep: no shield raised)
	var sh: Dictionary = Arms.shield(defs, target)
	if sh.is_empty():
		return 0.0
	var p: float = Arms.shot_block(defs, String(sh.item), int(sh.get("q", 0)))   # 1.7: more of them, a finer one
	if p <= 0.0:
		return 0.0
	var method: String = effective_method(world, defs, target) if world != null else String(target.stance.get("method", "melee"))
	if Arms.shield_held(defs, target, method).is_empty():
		return 0.0
	return p


## 0.95 (the designer: parry and riposte, "yep, exactly as you've described"): the chance `e` parries
## a blow in hand from `a` with `weapon`. Only a person fighting with a melee weapon in hand (not
## fists, not a bow or a bolt), at the foe they are facing (their target), not dazed, beaten,
## climbing, asleep or running, at most once a round (`pa`, when they last parried). The chance: PARRY_EVEN at an
## even skill, PARRY_PER_LEVEL more (or less) for each effective level of melee over (or under) the
## striker's, PARRY_DEFENSIVE more fighting Defensive (holding ground is what it is for), within
## 0..PARRY_MOST. Beasts never parry, and a beast's bite or gore is never parried (kept simple: a
## blade can't turn a wolf's weight); a spell's blow (a stone fist) neither. Nothing is drawn when it is 0.
const PARRY_EVEN := 0.10
const PARRY_PER_LEVEL := 0.01
const PARRY_DEFENSIVE := 0.08
const PARRY_MOST := 0.30
static var parry_off := false   # (tools: the sims' "without parry" rows)

static func parry_chance(world, defs, e, a, weapon: Dictionary = UNARMED) -> float:
	if parry_off or e == null or a == null or e.kind != "person" or a.kind != "person" or not e.alive:
		return 0.0
	if String(weapon.get("kind", "melee")) != "melee":
		return 0.0
	var c: Dictionary = e.combat
	if c.is_empty() or int(c.get("target", -1)) != a.id or c.get("panic", false) or c.get("flight", false):
		return 0.0
	if _beaten(e) or climbing(e) or (e.action != null and String(e.action.get("type", "")) == "sleep"):
		return 0.0
	var round_s := int(defs.config.combat.round_seconds)
	if world.time - int(c.get("pa", -(1 << 30))) < round_s or world.time - int(c.get("dazed_at", -(1 << 30))) < round_s:
		return 0.0
	var m := effective_method(world, defs, e)
	if String(defs.get_def("methods", m).get("needs_weapon_kind", "melee")) != "melee":
		return 0.0   # (a bow or a bolt in hand)
	if String(Arms.hand(defs, e, "melee").get("item", "")) == "":
		return 0.0   # (bare fists)
	var gap := Work.effective_level(defs, float(e.skills.get("melee", 0.0))) - Work.effective_level(defs, float(a.skills.get("melee", 0.0)))
	var p := PARRY_EVEN + PARRY_PER_LEVEL * gap
	if String(e.stance.get("intent", "")) == "defensive":
		p += PARRY_DEFENSIVE
	return clampf(p, 0.0, PARRY_MOST)


## Whether `e` strikes back after a parry: only fighting Aggressive, or of a bold temper.
static func ripostes(defs, e) -> bool:
	return String(e.stance.get("intent", "")) == "aggressive" or Lazy.l("res://sim/systems/traits.gd").has(defs, e, "bold")


## The skill a method practises and adds to the roll: ranged, magic (a bolt), else melee.
static func _skill_for(method: String) -> String:
	return method if method in ["ranged", "magic"] else "melee"


static func _avg(dice: String) -> float:
	var n := 1
	var sides := 4
	var parts := dice.split("d")
	if parts.size() == 2:
		n = maxi(1, parts[0].to_int()) if parts[0] != "" else 1
		sides = maxi(1, parts[1].to_int())
	return n * (sides + 1) / 2.0


## Rolls dice like "d6" or "2d8" on the world's RNG.
static func roll(world, dice: String) -> int:
	var n := 1
	var sides := 4
	var parts := dice.split("d")
	if parts.size() == 2:
		n = maxi(1, parts[0].to_int()) if parts[0] != "" else 1
		sides = maxi(1, parts[1].to_int())
	var total := 0
	for i in n:
		total += world.rng.randi_range(1, sides)
	return total


# --- starting and ending ------------------------------------------------------------------

## 0.99 (playtest: "Caireann turns up, Verity attacks Caireann to drive her out of the village, Fintan
## attacks Verity, I protect Verity... most players will just be confused"): why one person goes for
## another, read off the moment (so whatever starts a fight, the reason is the same): `why` on the
## `engaged` event, "drive_out" (their village has banned the other; `place`), "raid" (the other is
## raiding a village; `place`), or "defend" (the other is already fighting someone, `ally`, who isn't
## the attacker). People only. Ties and cost: Bent's ban, the raid state, the combat target; a few
## dictionary reads a fight begun, for the screen's toasts.
static func why_engaged(world, attacker, target, ed: Dictionary) -> void:
	if attacker.kind != "person" or target.kind != "person":
		return
	if Lazy.l("res://sim/systems/bent.gd").driving_out(world, attacker, target):
		ed["why"] = "drive_out"
		ed["place"] = Places.home_id(world, attacker)
		return
	var r = target.ai.get("raid")
	if r is Dictionary and String(r.get("place", "")) != "":
		ed["why"] = "raid"
		ed["place"] = String(r.place)
		return
	var other := int(target.combat.get("target", -1))
	var ally = world.entities.get(other)
	if other != attacker.id and ally != null and ally.alive and ally.kind == "person":
		ed["why"] = "defend"
		ed["ally"] = other


## `attacker` starts a fight with `target`: both are in combat from now. A sleeping target
## wakes; a person's allies may come (friends by their word, housemates by chance).
static func engage(world, defs, attacker, target) -> void:
	if attacker == target or not attacker.alive or not target.alive or attacker.pos == null or target.pos == null:
		return
	var was_in: bool = not attacker.combat.is_empty()
	var fresh: bool = not attacker.combat.has("target")
	var unprovoked_now: bool = fresh and unprovoked(world, attacker, target)   # (before the targets are set)
	_set_target(world, attacker, target)
	if not was_in:
		_enter(world, attacker)
	attacker.combat.erase("flight")
	attacker.combat.erase("hold")
	attacker.combat.erase("watching")   # 0.62.1: a fight of their own choosing, not only their side's
	_stop(world, attacker)
	var new_to_it: bool = not target.combat.has("next")
	if new_to_it:
		_enter(world, target)
	_wake(world, target)
	if not (_going_home(target) and dist(attacker.pos, target.pos) > STALE_REACH):
		_stop(world, target)   # 0.95: a raider walking home isn't stopped by a blow from out of reach (a defender charging and giving ground every few minutes held two at a ford for half a day)
	if target.kind == "animal" and new_to_it:
		Lazy.l(SLUMBER).caught(world, defs, target)   # 0.70: a sleeping beast wakes a round late, a sitting target
	if not fresh:
		return  # a change of target, not a new fight
	if target.kind == "animal":
		Lazy.l(HERDS).alarm(world, defs, target, attacker)   # 0.70: its herd roused: the ones that stand come, the rest run
	var ed := {"target": target.id, "animal": attacker.animal, "victim_animal": target.animal}
	why_engaged(world, attacker, target, ed)
	world.record("engaged", [attacker.id, target.id], ed)
	# 0.62 (the player shot a raider at the gate and the house slept on): whoever fights raiders at
	# home shouts the house awake, the player as anyone (Rouse.on_sight: raiders only, never a beast).
	var Rouse = Lazy.l("res://sim/systems/rouse.gd")
	for pair in [[attacker, target], [target, attacker]]:
		if pair[0].kind == "person" and not pair[0].hostile and not Rouse.asleep(pair[0]):
			Rouse.on_sight(world, defs, pair[0], [pair[1]])
	if attacker.kind == "person" and target.kind == "person":
		Social.shift(world, target.id, attacker.id, -ASSAULT_VICTIM)  # an assault isn't forgotten
		if unprovoked_now:
			_assault(world, defs, attacker, target)
			Lazy.l(COVENANT).act(world, defs, attacker, "blade")   # 0.84: a covenant against raising a hand within the bounds
	elif attacker.kind == "person" and target.kind == "animal" and int(target.owner) < 0 and not target.hostile:
		Lazy.l(COVENANT).act(world, defs, attacker, "hunt")   # 0.84: a covenant against hunting in spring
	if target.kind == "person" and not Lazy.l(COVENANT).pair(world, attacker, target):   # (0.84: a fight to the death is nobody else's)
		_call_allies(world, defs, attacker, target)
		if attacker.kind == "person":
			Lazy.l("res://sim/systems/sally.gd").on_engage(world, defs, attacker, target)   # 0.66: those led out fight when one of theirs does


## Clears targets both ways and puts the stance back if the fight changed it.
static func leave_combat(world, e) -> void:
	var c: Dictionary = e.combat
	if c.is_empty():
		return
	for x_id in c.get("engaged_by", NO_LIST):
		var x = world.entities.get(int(x_id))
		if x != null and int(x.combat.get("target", -1)) == e.id:
			x.combat.erase("target")
	_drop_target(world, e)
	if c.has("was") and e.kind == "person":
		e.stance.intent = c.was
	e.combat = {}
	if e.kind == "person":
		e.ai.erase("unwove_at")   # 0.64
		if e.id != world.pc and e.ai.has("aura"):
			Magic.drop_aura(world, null, e, "fight_over")   # 0.64: a villager holds an aura only in a fight
	# 0.56: the arm isn't rested by a fight ending: a blow struck within strike_seconds of the
	# end still holds back the first of the next fight (`ARM_AT` on ai, taken up by `_enter`).
	# A fight ended and another begun (the next rabbit tapped, a second foe coming on) gave
	# a blow 15 s after the last, inside the 20 s a blow takes (check_stance056).
	if int(c.get("strike_at", 0)) > world.time:
		e.ai[ARM_AT] = int(c.strike_at)
	if e.kind == "person":
		e.ai["next_think"] = 0
		e.ai["idle_until"] = 0
	# 0.43: the last one out of a fight writes it down (systems/fights.gd). 0.66: however they
	# leave it, not only by its end (Combat._end): a wolf that broke and ran was still "at it"
	# when the household's fight ended, and was then gone from the map (Animals.purge) or out of
	# the bubble with nobody left to write it; a beast that killed and fed left it the same way.
	if c.get("fought", false):
		Lazy.l("res://sim/systems/fights.gd").ended(world, e)


const ARM_AT := "arm_at"   # 0.56: ai: when the arm of a fight just ended is ready again (leave_combat)

static func _enter(world, e) -> void:
	e.combat["next"] = world.time
	e.combat["move"] = 0
	if e.ai.has(ARM_AT):
		if int(e.ai[ARM_AT]) > world.time:
			e.combat["strike_at"] = maxi(int(e.combat.get("strike_at", 0)), int(e.ai[ARM_AT]))
		e.ai.erase(ARM_AT)
	_began(world, e)


## 0.67: someone has come into a fight: a leader who hasn't set a formation chooses one for it
## (Formations.on_enter: `combat.form`). Not for a fight already under way in a save from before.
static func _began(world, e) -> void:
	if e.kind == "person":
		if world._defs != null and world.arena.is_empty():
			Lazy.l("res://sim/systems/carts.gd").drop_for_fight(world, world._defs, e)   # 0.94: the cart down to fight
		Lazy.l(FORMATIONS).on_enter(world, world._defs, e)
		if e.id != world.pc and world.arena.is_empty():   # 0.68.1: armour on as a fight starts
			Lazy.l("res://sim/systems/clothes.gd").arm_up(world, world._defs, e)


static func _set_target(world, e, target) -> void:
	if int(e.combat.get("target", -1)) == target.id:
		return
	_drop_target(world, e)
	e.combat["target"] = target.id
	var eb: Array = target.combat.get("engaged_by", [])
	if not eb.has(e.id):
		eb.append(e.id)
	target.combat["engaged_by"] = eb
	if e.kind == "person" and target.kind == "person":
		_fought_with(e, target)
		_fought_with(target, e)


## 0.72.2: a and b are at odds for the rest of the fight (`fought_with`, a short list).
const FOUGHT_WITH_MOST := 12

static func _fought_with(a, b) -> void:
	var fw: Array = a.combat.get("fought_with", [])
	if fw.has(b.id):
		return
	fw.append(b.id)
	if fw.size() > FOUGHT_WITH_MOST:
		fw.pop_front()
	a.combat["fought_with"] = fw


static func _drop_target(world, e) -> void:
	if not e.combat.has("target"):
		return
	var t = world.entities.get(int(e.combat.target))
	if t != null and t.combat.has("engaged_by"):
		t.combat.engaged_by.erase(e.id)
	e.combat.erase("target")


## Whatever they were doing stops; the player's own d-pad walk is theirs to keep.
static func _stop(world, e) -> void:
	if e.action == null:
		return
	if e.id == world.pc and e.action.type == "walk" and e.action.has("dir"):
		return
	if e.action.type == "sleep":
		return  # _wake handles sleep
	if e.action.type == "work":
		world.record("work_stopped", [e.id], {"process": e.action.process, "done": e.action.done, "why": "A fight."})
	e.action = null


static func _wake(world, e) -> void:
	if e.action != null and e.action.type == "sleep":
		if world._defs != null and Lazy.l(SLEEP).out_cold(world._defs, e):
			return   # 0.80: a collapse isn't undone by the fight around them (Sleep.out_cold)
		world.record("woke", [e.id], {"reason": "fight", "slept": world.time - int(e.action.since)})
		e.action = null


## When a person is attacked: anyone obliged to defend them (a bond with
## defend_from_aggressor) within combat.ally_joins_within comes by Social.honour, and failing
## to is a broken obligation; housemates always come (0.72.2, the designer: "Housemates should
## always come, no reason for it to be a 50% roll"; it was half the time). The player's
## character is never volunteered. Allies who wouldn't close fight with intent Protect until the
## fight is over (0.72.2: one whose stance closes keeps it, as for those led out: Sally.join; one of
## the party who wouldn't goes Aggressive, at the foe with their fellow).
## 0.72.2 (playtest: "last fight was weird, half the band didn't participate"): one party (a band's
## people, raiders out together) is set upon together: a fellow within reach comes, with no roll on
## regard and so no broken word (it was a coin flip on a leader met that morning, and the half who
## lost it stood by for an hour while the rest were shot down beside them); so does anyone already in
## the fight (standing to: it was a second roll, and a "broken word" from someone fighting). Only
## those who can answer are asked: out of reach, unfit to fight (fit_to_fight), already on a foe of
## their own, or broken and running, nobody is called and nobody has broken their word.
static func _call_allies(world, defs, attacker, target, chain := true) -> void:
	var within: int = int(defs.config.combat.ally_joins_within)
	var target_home := Places.home_id(world, target)
	for p in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if p == target or p == attacker or p.kind != "person" or not p.alive or p.tier != 1 or p.pos == null:
			continue
		if p.id == world.pc or p.in_break or int(p.ai.get("no_fight_until", 0)) > world.time:
			continue
		if dist(p.pos, target.pos) > within or p.combat.has("target"):
			continue
		if int(target.combat.get("target", -1)) == p.id:
			continue   # 1.0 (the designer's test: Odo, under Skuli's bolts, was called to Skuli's side by the chain and cut down by the housemate defending him): whoever is being attacked never comes to the attacker's side
		if p.combat.get("panic", false) or not fit_to_fight(world, defs, p):
			continue   # 0.72.2: broken and running (panic, Flee), or unfit: not asked. (`flight` alone, unarmed
			# and keeping clear of a fight that isn't theirs yet, is no bar: called, they come, as ever.)
		# Who is bound to come: one of the party, a housemate (0.72.2: one of the home, as one of the
		# party, before any bond: a friend who lives with them comes as a housemate), a bond that carries
		# the obligation, the group's (slice 6: a member by their loyalty to the leader, a leader by what
		# they think of the one attacked).
		var party := one_party(world, p, target)
		var bond := {}
		var toward := -1
		var by := ""
		if not party and target_home != "" and Places.home_id(world, p) == target_home:
			by = "home"
		if not party and by == "":
			for b in Social.bonds_between(world, p.id, target.id):
				if _obliged(defs, b, p.id, "defend_from_aggressor"):
					bond = b
					by = "bond"
					break
			if by == "":
				var gd := Groups.defence(world, defs, p.id, target.id)
				if not gd.is_empty():
					bond = gd.bond
					toward = int(gd.toward)
					by = "group"
			if by == "":
				continue
		# 0.72.2: one of the party, a housemate, or someone bound who is in the fight already (standing
		# to beside them), comes without a roll: there is no word to break by staying out of a fight
		# they are in. A friend from elsewhere comes by their regard, as ever.
		var joins := true
		if not party and by != "home" and p.combat.is_empty():
			match by:
				"bond":
					joins = Social.honour(world, defs, bond, p.id, "defend_from_aggressor")
				"group":
					joins = Social.honour(world, defs, bond, p.id, "defend_from_aggressor", toward)
		if not joins:
			p.ai["no_fight_until"] = world.time + Clock.HOUR
			continue
		_wake(world, p)
		_stop(world, p)
		if not _closes(defs, p):
			if not p.combat.has("was"):
				p.combat["was"] = p.stance.intent
			# 0.72.2: one of the party goes at the foe with their fellow (a band set upon fights as a
			# band: Protect beside a leader who holds left a raid standing six tiles off an archer while
			# it was shot down); one bound by a bond or a roof comes to guard (Protect), as ever.
			p.stance.intent = "aggressive" if party else "protect"
		p.combat.erase("flight")
		p.combat.erase("hold")
		_party_up(world, p, target)   # 0.62: to a fellow raider's side, a raider with them
		_set_target(world, p, attacker)
		if not p.combat.has("next"):
			_enter(world, p)
		p.combat["answering"] = target.id   # 0.62: the friend's fight is theirs (answering)
		if not p.hostile:   # 0.62: and coming to it, they shout the house awake (Rouse.on_sight: raiders only)
			Lazy.l("res://sim/systems/rouse.gd").on_sight(world, defs, p, [attacker])
		world.record("ally_joined", [p.id, target.id], {"for": target.id}, target.id == world.pc)
		# 0.45 (the player's day-130 raid): coming to a friend's side is an attack on the one they go
		# for, and that one's own people are called in turn, as for any assault. Idony, coming to
		# Cole's side, went for Wren with no `engage` of her own, so Wren's household was never
		# called. One link of the chain: those called now don't call others.
		if chain and attacker.kind == "person":
			_call_allies(world, defs, p, attacker, false)
	# 0.31: a companion animal goes for whoever attacks its person (systems/companion.gd).
	var Companion = Lazy.l("res://sim/systems/companion.gd")
	var dog = Companion.companion_of(world, target)
	if dog != null and dog != attacker and dog.pos != null and dist(dog.pos, target.pos) <= within and not dog.combat.has("target") \
			and not Lazy.l("res://sim/systems/rafts.gd").in_lap(world, dog):   # (1.0.2: not from a lap aboard: it would step out onto the water)
		engage(world, defs, dog, attacker)
		world.record("ally_joined", [dog.id, target.id], {"for": target.id}, target.id == world.pc)


# --- an unprovoked attack (0.50.3) --------------------------------------------------------

## 0.50.3 (playtest: "how do I start a fight with a person?"): what setting on someone costs,
## the same for anyone who does it. The one attacked thinks ASSAULT_VICTIM less of the
## attacker (any fight between people, as before); when it was unprovoked, their household
## ASSAULT_HOUSEHOLD less and anyone else close enough to see it (Social.witnesses, awake)
## ASSAULT_WITNESS less, and the attacker's bonds with all of them are tested at once (a
## friendship can end, as a theft seen). Event `assaulted` (the player's history) carries it
## into the news. Allies come by _call_allies and a death's kin grudges are Grudges.on_killed's,
## as for any fight. NPCs only ever engage people who are hostile or on one of theirs (watch),
## so in play this is the player's; the rule doesn't ask who.
const ASSAULT_VICTIM := 30.0
const ASSAULT_HOUSEHOLD := 20.0
const ASSAULT_WITNESS := 15.0


## 0.66: a combat tuning knob, a multiplier (1.0 = as the data has it): the Arena's sliders set
## `world.tuning[key]` on the Arena's own world (never saved, never the real one); everywhere else
## it is `config.combat.tuning[key]`, else 1.0. Keys: "attack_speed" (higher: strikes and shots come
## sooner), "charge_speed" (higher: a charge covers more ground a round).
static func tune(world, defs, key: String) -> float:
	if world != null and world.tuning.has(key):
		return float(world.tuning[key])
	return float(defs.config.combat.get("tuning", {}).get(key, 1.0))


## Neither is flagged hostile (raiders at the store, the restless dead: their own reckoning),
## the target isn't out on a raid, and isn't already going for the attacker or one of theirs.
static func unprovoked(world, attacker, target) -> bool:
	if attacker == null or target == null or attacker.kind != "person" or target.kind != "person" or attacker.hostile or target.hostile or target.ai.has("restless"):
		return false
	if target.ai.has("raid") or Lazy.l("res://sim/systems/bent.gd").driving_out(world, attacker, target):   # (0.54: or one the attacker's village has driven out)
		return false
	if Lazy.l(COVENANT).pair(world, attacker, target):   # 0.84: a head challenged to a fight to the death
		return false
	if Lazy.l("res://sim/systems/theft.gd").caught_boat_thief(world, attacker, target):   # 0.88: seen taking their boat
		return false
	if Lazy.l("res://sim/systems/story.gd").refused_band_member(world, attacker, target):   # 0.64: a band whose demand on your home you refused is coming for you
		return false
	var tt = world.entities.get(int(target.combat.get("target", -1)))
	return tt == null or not (tt == attacker or is_mine(world, attacker, tt))


## What attacking `target` would cost `attacker` now: {unprovoked, victim, household_by,
## witness_by (how much less each thinks), household, witnesses, allies (who may come to the
## target's side: their bonds and housemates within reach)}. The Talk sheet's second tap reads it.
static func assault_costs(world, defs, attacker, target) -> Dictionary:
	var out := {"unprovoked": unprovoked(world, attacker, target), "victim": ASSAULT_VICTIM, "household_by": ASSAULT_HOUSEHOLD,
			"witness_by": ASSAULT_WITNESS, "household": [], "witnesses": [], "allies": []}
	var home := Places.home_id(world, target)
	if home != "":
		for m in Places.members(world, home):
			if m != target and m != attacker:
				out.household.append(m)
	var Rouse = Lazy.l("res://sim/systems/rouse.gd")
	for w in Social.witnesses(world, attacker.id, target.id):
		if out.household.has(w) or w.hostile or w.in_break or Rouse.asleep(w):
			continue
		out.witnesses.append(w)
	var within := int(defs.config.combat.ally_joins_within)
	for p in world.living_people():   # (as _call_allies asks, without its draws)
		if p == target or p == attacker or p.id == world.pc or p.tier != 1 or p.pos == null or target.pos == null or p.in_break or dist(p.pos, target.pos) > within:
			continue
		var bound: bool = home != "" and Places.home_id(world, p) == home
		for b in Social.bonds_between(world, p.id, target.id):
			bound = bound or _obliged(defs, b, p.id, "defend_from_aggressor")
		if bound or not Groups.defence(world, defs, p.id, target.id).is_empty():
			out.allies.append(p)
	return out


## 0.62: who `e` came to the side of (an answered call, `answering`), while that one is alive in
## the bubble and not of the other side; else null. Their foes are e's: e's round counts them,
## and a target within NEAR of the friend is kept however far it is from e.
static func answering(world, e):
	var c: Dictionary = e.combat if e.combat is Dictionary else NONE
	if not c.has("answering"):
		return null
	var f = world.entities.get(int(c.answering))
	if f == null or not f.alive or f.pos == null or f.tier != 1 or f == e or not same_side(world, f, e):
		return null
	return f


## 0.62: a raid party turns hostile together. Two of one party in one fight (one coming to the
## other's side): if either is hostile, every raider of the two is (Raids.refresh_hostile does the
## rest of the party within NEAR, once a minute). A band's people at camp, not raiding, keep their flag.
static func _party_up(world, a, b) -> void:
	if not one_party(world, a, b) or not (a.hostile or b.hostile):
		return
	for x in [a, b]:
		if x.ai.has("raid"):
			x.hostile = true


static func _assault(world, defs, attacker, target) -> void:
	var cost := assault_costs(world, defs, attacker, target)
	var tested := [target]
	for m in cost.household:
		Social.shift(world, m.id, attacker.id, -ASSAULT_HOUSEHOLD)
		tested.append(m)
	for w in cost.witnesses:
		Social.shift(world, w.id, attacker.id, -ASSAULT_WITNESS)
		tested.append(w)
	for o in tested:
		for b in Social.bonds_between(world, attacker.id, o.id):
			if world.bonds.has(b):
				Social.check_breaks(world, defs, b)
	var place := Places.home_id(world, target)
	if Places.is_group_home(place):
		place = ""
	var seen: Array = cost.witnesses.map(func(w): return w.id)
	world.record("assaulted", [attacker.id, target.id] + seen, {"place": place, "seen": seen.size(), "x": target.pos.x, "y": target.pos.y},
			attacker.id == world.pc or target.id == world.pc)


## Whether `who`'s role in the bond carries the obligation.
static func _obliged(defs, bond: Dictionary, who: int, action: String) -> bool:
	var d: Dictionary = defs.get_def("bonds", bond.type)
	var roles: Array = d.roles.keys()
	if roles.is_empty():
		return false
	var role: String = roles[0] if d.symmetric or bond.a == who else roles[roles.size() - 1]
	for ob in d.roles[role].get("obligations", NO_LIST):
		if ob.action == action:
			return true
	return false


# --- watching (once a minute, from Sim) ---------------------------------------------------

## A person not in a fight sees a hostile within NEAR: the player's character acts only if
## their stance closes (aggressive, protect, subdue) or a hostile is almost on them; other
## people run if unarmed, close if their stance does, and otherwise stop and hold ground.
static func watch(world, defs, e, threats: Array) -> void:
	if not e.combat.is_empty() or e.pos == null or e.ai.has("restless"):   # (1.6: the restless go for whom they came for: Restless.minute)
		return
	if e.action != null and e.action.type == "sleep":
		return
	# 0.84: a head challenged to a fight to the death (the player's only): nobody else's fight, so its
	# two are nobody's foes and nobody's to go to the help of
	var duel_pc = world.pc_entity()
	var duel_on: bool = duel_pc != null and duel_pc.ai.has("duel") and e != duel_pc and not Lazy.l(COVENANT).in_duel(world, e)
	if duel_on:
		threats = threats.filter(func(o): return not Lazy.l(COVENANT).in_duel(world, o))
	var near := []
	for o in threats:
		if o != e and o.alive and o.pos != null and dist(o.pos, e.pos) <= NEAR and against(world, e, o) and not (o.ai.has("restless") and Lazy.l(RESTLESS).kept_out(world, defs, e, o)):
			near.append(o)   # (0.39's exemption for a fellow raider is one_party's now, everywhere: against)
	if e.id != world.pc and int(e.ai.get("no_fight_until", 0)) <= world.time:
		# 0.45: someone going for one of theirs (a housemate, a friend) is theirs to face too,
		# hostile or not: by their stance, as for any foe (one who turned down the call stays out).
		for o in on_mine(world, e):
			if not near.has(o):
				near.append(o)   # (on_mine never lists one of their own party)
		# 0.72 (playtest: Orrin stood beside the player fighting a boar in the yard and did nothing): a
		# beast one of theirs is fighting at home is theirs to face too, by their stance, for a grown
		# fighter fit to (takes_up_beasts).
		var beasts := beast_on_mine(world, defs, e, PC_SIDE, threats)
		if not beasts.is_empty() and takes_up_beasts(world, defs, e):
			for o in beasts:
				if not near.has(o):
					near.append(o)
	if duel_on:
		near = near.filter(func(o): return not Lazy.l(COVENANT).in_duel(world, o))
	var pc_fight := []
	if e.id == world.pc and not e.in_break:
		# 0.62.1 (the player's day-235 raid): the fight of the player's side within sight is theirs,
		# as for a villager (the people in it, and a beast on them or one of theirs).
		pc_fight = side_fight(world, e)
		for o in pc_fight:
			if not near.has(o):
				near.append(o)
	if near.is_empty():
		if _aids(e) and not e.in_break and (e.id == world.pc or int(e.ai.get("no_fight_until", 0)) <= world.time):
			_defensive_engage(world, defs, e, near, threats)   # 0.83.2: a friend set upon near by, though no foe of theirs is
		return
	if not e.hostile:
		Lazy.l("res://sim/systems/rouse.gd").on_sight(world, defs, e, near)   # 0.45: raiders at home: wake the house (0.62: the player too)
	var closes := _closes(defs, e)
	if e.id == world.pc and not e.in_break:
		if closes:
			var t = _choose_target(world, defs, e, near)
			if t != null:
				engage(world, defs, e, t)
		elif e.stance.intent != "flee":
			if not pc_fight.is_empty():
				# 0.62.1: their side fighting within sight, the player stands to as a villager of the
				# stance does (Tamsin, Defensive with a sling, shot all fight): holding ground,
				# striking what is in reach, until the side's fight is over (`watching`).
				# 0.83.2: Defensive goes to a friend set upon within AID_REACH first, or strikes a foe in reach.
				if String(e.stance.get("intent", "defensive")) == "defensive" and _defensive_engage(world, defs, e, near, threats):
					return
				_stop(world, e)
				e.combat = {"next": world.time, "move": 0, "hold": true, "watching": true}
				_began(world, e)
				return
			# Holding ground: the player strikes what comes at them (something already
			# attacking, within reach), not every hostile that wanders past. Attacking a
			# wolf that's minding its own business is a tap on it (balance, 2026-11-12).
			# 0.83.2 (the designer: a raider at the store five tiles off, the player Defensive with a
			# bow, and nothing happened): Defensive strikes a foe within its weapon's reach where it
			# stands (a raider, one going for you: `defensive_foe`), and goes to the help of a friend
			# within AID_REACH set upon (`aid_target`); a beast minding its own business is still left be.
			if _defensive_engage(world, defs, e, near, threats):
				return
			var t = _nearest(e, near)
			if t != null and dist(t.pos, e.pos) <= REACH_OUT and t.combat.has("target"):
				engage(world, defs, e, t)
		return
	if not armed(defs, e) and not closes:
		_stop(world, e)
		e.combat = {"next": world.time, "move": 0, "flight": true}
		return
	if closes:
		var t = _choose_target(world, defs, e, near)
		if t != null:
			engage(world, defs, e, t)
		return
	if String(e.stance.get("intent", "defensive")) == "defensive" and _defensive_engage(world, defs, e, near, threats):
		return   # 0.83.2: a friend within AID_REACH set upon, or a foe already within reach
	_stop(world, e)
	e.combat = {"next": world.time, "move": 0, "hold": true}
	_began(world, e)


## Two raiders out for the same place's store (a band's raid; Raids.start).
# --- 0.83.2: Defensive strikes what it can reach, and goes to a friend's help ---------------------
#
# The designer (day 421: Drogo at Lindenthorpe's store five tiles off, the player Defensive with a bow,
# and nothing happened): "Defensive now also attacks hostiles within its weapon's reach without moving
# toward them", and "if someone is attacking a friendly within 6 tiles, go help them by attacking the
# hostile". Everyone's rule (NPCs held their ground and struck what was in reach already: what is new
# for them is the friend's help). A foe here is one hostile to them (against: never one of their own
# village out raiding elsewhere, raid_kin), a person, or a beast going for someone (a wolf minding its
# own business is still let be: the 2026-11-12 balance). The friend: one of theirs (is_mine: a
# housemate, friend or partner) or of their band out. Helping, they may close on the attacker (as
# Protect does for its ward), `aid` in their fight while that one is still on a friend within reach.

const AID_REACH := 6   # tiles: a friend set upon this near is gone to the help of

## Whether `f` is one `e` goes to the help of: one of theirs, or of their band out.
static func friendly(world, e, f) -> bool:
	if f == null or f == e or f.kind != "person" or not f.alive:
		return false
	if is_mine(world, e, f):
		return true
	if Lazy.l("res://sim/systems/escort.gd").together(world, e, f):   # 1.6: a load and its guards
		return true
	if (e.ai.has("follow") or e.ai.has("sally")) and (f.ai.has("follow") or f.ai.has("sally")):
		var Orders = Lazy.l("res://sim/systems/orders.gd")
		var l = Orders.band_leader(world, e)
		return l != null and l == Orders.band_leader(world, f)
	return false


## Of `pool`, the nearest to `e` going for a friend of e's within AID_REACH of e, or null.
static func aid_target(world, e, pool: Array):
	var best = null
	var best_d := 1 << 30
	for o in pool:
		if o == e or not o.alive or o.pos == null or not o.combat.has("target"):
			continue
		var f = world.entities.get(int(o.combat.target))
		if f == null or f == e or f.pos == null or dist(f.pos, e.pos) > AID_REACH or not friendly(world, e, f):
			continue
		if one_party(world, e, o) or friendly(world, e, o):
			continue
		var d := dist(o.pos, e.pos)
		if d < best_d or (d == best_d and int(o.id) < int(best.id)):
			best = o
			best_d = d
	return best


## Of `near` (foes of e's), the nearest within the reach of e's weapon where e stands (melee beside,
## a bow or a bolt in range and not walled off): a person, or a beast going for someone. Or null.
static func defensive_foe(world, defs, e, near: Array):
	if near.is_empty():
		return null
	var method: String = String(blow_method(world, defs, e)[0])
	if method == "":
		method = "melee"
	var range := reach(defs, e, method)
	var best = null
	var best_d := 1 << 30
	for o in near:
		if o == e or not o.alive or o.pos == null:
			continue
		if o.kind != "person" and not o.combat.has("target"):
			continue   # (a beast minding its own business)
		var d := dist(o.pos, e.pos)
		if d > _reach_for(defs, e, method, o, range) or walled(world, defs, e, o, method):
			continue
		if d < best_d or (d == best_d and int(o.id) < int(best.id)):
			best = o
			best_d = d
	return best


## 0.83.2: Defensive goes to the help of a friend set upon within AID_REACH. 1.3 (protect_aids; the
## designer: "let's make the cheap optional extension about protect"): Protect does too (a beast that
## turned on a friend out in the woods, where no foe of their own is near: before, only Defensive went).
static func _aids(e) -> bool:
	var intent := String(e.stance.get("intent", "defensive"))
	return intent == "defensive" or intent == "protect"


## watch's Defensive: a friend's attacker within AID_REACH engaged (`aid`), else a foe in reach. True
## when it started a fight.
static func _defensive_engage(world, defs, e, near: Array, threats: Array) -> bool:
	if not armed(defs, e) and e.id != world.pc:
		return false
	var a = aid_target(world, e, threats)
	if a != null:
		engage(world, defs, e, a)
		if not e.combat.is_empty():
			e.combat["aid"] = int(a.id)
			if e.id == world.pc:
				e.combat["watching"] = true   # (the side's fight, not one of their own: over when it is)
		return true
	if e.id != world.pc:
		return false   # (a villager's hold already strikes whatever comes within reach: engaging it changed how the foe answered)
	var t = defensive_foe(world, defs, e, near)
	if t != null:
		engage(world, defs, e, t)
		return true
	return false


static func _raiding_together(a, b) -> bool:
	return a.ai.has("raid") and b.ai.has("raid") and String(a.ai.raid.get("place", "")) == String(b.ai.raid.get("place", ""))


static func _closes(defs, e) -> bool:
	var word: String = defs.get_def("intents", e.stance.get("intent", "defensive")).get("target", "approaching")
	return word != "approaching" and word != "none"


static func armed(defs, e) -> bool:
	return not Needs.carried_weapon(defs, e, "melee").is_empty() or not Needs.carried_weapon(defs, e, "ranged").is_empty() \
			or Magic.bolt_ready(defs, e, true)  # a bolt they can pay for is a weapon too


# --- the round ----------------------------------------------------------------------------

## Every Sim tick for everyone in the bubble; does nothing unless they're in a fight and a
## round is due (combat.round_seconds since the last).
static func tick(world, defs, e) -> void:
	var c: Dictionary = e.combat
	if c.is_empty() or not e.alive:
		return
	if world.time < int(c.get("next", 0)):
		return
	c["next"] = world.time + int(defs.config.combat.round_seconds)
	if e.ai.has(Magic.COOL):
		Magic.cool(e, 1)   # 0.82: a round off each spell cooling
	if c.has("burn") and world.time > int(c.burn.get("t", -1)):
		Magic.burn_round(world, defs, e)   # 0.82: a modifier's burn, a round at a time (from the round after the bolt)
		if not e.alive or e.combat.is_empty():
			return
	_prune(world, defs, e)
	if e.kind == "animal":
		_animal_round(world, defs, e)
	elif e.action != null and e.action.type == "sleep":
		_down_round(world, defs, e)   # 0.80: collapsed where they stood: no turn
	else:
		_person_round(world, defs, e)
		_held_too_long(world, e)


## 0.80 (the designer's day-409 fight: rest went to collapse, `collapsed` was recorded, and the player
## went on casting two wards and two firebolts and made a kill before the fight ended; asked, "drop
## on the spot"): someone asleep in a fight (a collapse: Sleep.collapse_if_spent mid-fight; nothing
## else leaves a sleeper in one, a blow wakes the merely sleeping, Combat._wake) takes no turn: no
## blow, cast, step, morale or stance action, the player as anyone. They stay in it as a target:
## foes may still strike them (no dodge: `evasion`), and their side covers them (Team.exposure: lying
## there is the most exposed of all). Their part of the fight ends, as anyone's does, once nobody is
## at them and no foe is near (the player: and their side's fight is over in sight); the sleep goes on.
static func _down_round(world, defs, e) -> void:
	var c: Dictionary = e.combat
	c["move"] = 0
	c.erase("hold")
	c.erase("held_since")
	if c.has("engaged_by") or not hostiles_near(world, defs, e).is_empty() or not on_mine(world, e).is_empty():
		return
	if e.id == world.pc and not side_fight(world, e, true).is_empty():
		return
	_end(world, e)


## 0.46.1 (the seed-5 census: two raiders stood in sight of the homestead for two days,
## holding their ground with nobody coming at them, and died of thirst): a fight that is only
## holding (standing to, waiting for a friend) with no blow either way for HOLD_GIVE_UP ends,
## and the AI takes over again (a raid gone on too long turns back; the thirsty drink). Not the
## player: their stance and the fight bar are theirs to decide.
const HOLD_GIVE_UP := 900

static func _held_too_long(world, e) -> void:
	var c: Dictionary = e.combat
	if c.is_empty() or e.id == world.pc or not e.alive:
		return
	if not c.get("hold", false):
		c.erase("held_since")
		return
	if not c.has("held_since"):
		c["held_since"] = world.time
	elif world.time - int(c.held_since) >= HOLD_GIVE_UP:
		_end(world, e)


## Where a wild animal won't follow (balance, 2026-11-12: a winter pack had killed a whole
## village in the open, and a second one the homestead's yard with the fires out): a person
## inside a settlement's area, inside a structure with `security`, within a lit fire's
## warmth, or in company (SAFE_COMPANY others within SAFE_COMPANY_TILES). Wolves don't hunt
## such a person and give up on one who reaches it; people run for such a spot. Wolves are
## the danger of the woods: go armed, or not alone.
const SAFE_COMPANY := 2
const SAFE_COMPANY_TILES := 3
const SAFE_LOOK := 12


## 0.46: `pack`, the size of the hunter's pack (Animals.spawn_pack marks a pack of more than
## three): company is safety only when there's one of them for every PACK_PER_COMPANION wolves
## (SAFE_COMPANY at least), so a pack of eight hunts three in the woods; a small one never did.
const PACK_PER_COMPANION := 2

static func safe_from_animals(world, defs, e, pack := 0) -> bool:
	if e.kind != "person" or e.pos == null:
		return false
	if tile_is_refuge(world, defs, e.pos):
		return true
	# A settlement (people, smoke, noise): wild animals hunt in the wild, not in the yard.
	for p in world.map.places:
		if Places.area(world, p.id).has_point(e.pos):
			return true
	var company := 0
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o != e and o.kind == "person" and o.alive and o.pos != null and o.tier == 1 and dist(o.pos, e.pos) <= SAFE_COMPANY_TILES:
			company += 1
	return company >= maxi(SAFE_COMPANY, pack / PACK_PER_COMPANION)


## A kept animal (livestock, slice 5) where a wild one won't follow: inside its pen (a
## structure with `security`), or by a lit fire like a person. A goat loose in the open,
## inside a settlement or not, is prey: wolves take livestock (design 4.2.2).
static func safe_livestock(world, defs, e) -> bool:
	return e.kind == "animal" and int(e.owner) >= 0 and e.pos != null and tile_is_refuge(world, defs, e.pos)


## A tile with walls (a structure giving `security`) or a lit fire's warmth. 0.87: or lit ground
## at night (systems/light.gd: a lamp, a hearth's door, a torch carried): wolves shun the light.
static func tile_is_refuge(world, defs, p: Vector2i) -> bool:
	if world.warmth_at(p) > 0.0:
		return true
	if Light.dark_lit(world, defs, p):
		return true
	var s = world.structure_at(p)
	return s != null and float(defs.get_def("structures", s.type).get("properties", {}).get("security", 0.0)) > 0.0


static func _in_a_place(world, p: Vector2i) -> bool:
	for pl in world.map.places:
		if Places.area(world, pl.id).has_point(p):
			return true
	return false


## The first step of the way to the nearest refuge tile within SAFE_LOOK, or (-1, -1).
static func refuge_step_tile(world, defs, e) -> Vector2i:
	var here: Vector2i = e.pos
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for dy in range(-SAFE_LOOK, SAFE_LOOK + 1):
		for dx in range(-SAFE_LOOK, SAFE_LOOK + 1):
			var p := here + Vector2i(dx, dy)
			if p == here or not world.map.in_bounds(p) or not world.map.walkable(p) or not (tile_is_refuge(world, defs, p) or _in_a_place(world, p)):
				continue
			var dd := absi(dx) + absi(dy)   # 0.91.1: steps four ways (by the corner-wise nearest, a run re-aimed each step went along the edge for ever)
			if dd < best_d:
				best = p
				best_d = dd
	if best.x < 0:
		return best
	var path := Pathing.find(world.map, here, best)
	return path[0] if not path.is_empty() else Vector2i(-1, -1)


## Forgets attackers who have stopped and a target that is dead, gone or out of reach
## (NEAR for people; an animal's sight: it gives up the chase, as it does on a person who
## has reached a refuge).
static func _prune(world, defs, e) -> void:
	var c: Dictionary = e.combat
	var keep := []
	for x_id in c.get("engaged_by", NO_LIST):
		var x = world.entities.get(int(x_id))
		if x != null and x.alive and x.tier == 1 and int(x.combat.get("target", -1)) == e.id:
			if stale_pair(e, x):
				x.combat.erase("target")   # 0.94: a raider going home, held by a stand-off
				continue
			keep.append(int(x_id))
	if keep.is_empty():
		c.erase("engaged_by")
	else:
		c["engaged_by"] = keep
	var friend = answering(world, e)
	if friend == null:
		c.erase("answering")
	if c.has("target"):
		var t = world.entities.get(int(c.target))
		var limit := NEAR
		if e.kind == "animal":
			limit = int(defs.get_def("animals", e.animal).sight)
		if not world.arena.is_empty():
			limit = world.map.width + world.map.height   # 0.67.1: in the Arena the whole ground is the fight (a boar's sight is 6, the sides start 11 apart)
		var kept: bool = t != null and t.alive and t.pos != null and t.tier == 1 and (dist(t.pos, e.pos) <= limit \
				or (friend != null and dist(t.pos, friend.pos) <= NEAR) \
				or (e.kind == "person" and t.kind == "animal" and dist(t.pos, e.pos) <= PC_SIDE and beast_on_mine(world, defs, e, PC_SIDE, [t]).has(t)))   # 0.62: the fight they came to is theirs (0.72: a beast one of theirs is at, at home, within the side's reach)
		if kept and stale_pair(e, t):
			_drop_target(world, e)   # 0.94: a stand-off with a raider going home is over
		elif kept and one_party(world, e, t):
			_drop_target(world, e)   # 0.62: never one of their own party (a fight saved from before)
		elif not kept:
			if e.id == world.pc and t != null and t.alive and t.kind == "animal" and not t.hostile:
				# 0.61 (playtest: a hunted rabbit ran out of reach and the hunt just ended): the
				# player's quarry got away. Words only: the fight ends as it always did.
				world.record("got_away", [e.id, t.id], {"animal": t.animal})
			_drop_target(world, e)
		elif e.kind == "animal" and world.arena.is_empty() and not e.ai.has("restless") and (safe_from_animals(world, defs, t, int(e.ai.get("pack", 0))) or safe_livestock(world, defs, t)):   # (0.67.1: an Arena's beasts come into the yard: the match is the fight)
			_drop_target(world, e)
			e.ai["gave_up_until"] = world.time + Clock.HOUR  # not worth the walls and the fire
			# And it runs: a wolf that stood in the yard was struck by whoever it had chased, bit
			# back, and the fight never ended (0.12 balance: two villagers died at home that way).
			e.ai["fled_until"] = world.time + Clock.HOUR
			e.combat["flight"] = true
			driven_off(e)


## 0.94 (playtest: a raider turning home stood for hours at a ford, `engaged_by` a defender
## holding ground 15 tiles off): a pair is stale when one of them is a raider going home and the
## other, holding ground, is beyond arm's length (`STALE_REACH`). Neither is fighting the other:
## the fight's hold on both is let go, and the raider walks home. A blow struck again starts a
## fight afresh, as any does.
const STALE_REACH := 2

static func stale_pair(a, b) -> bool:
	if a == null or b == null or a.pos == null or b.pos == null or dist(a.pos, b.pos) <= STALE_REACH:
		return false
	return (_going_home(a) and b.combat.get("hold", false)) or (_going_home(b) and a.combat.get("hold", false))


static func _going_home(e) -> bool:
	return e.kind == "person" and e.ai.get("raid", {}) is Dictionary and String(e.ai.get("raid", {}).get("stage", "")) == "returning"


static func _person_round(world, defs, e) -> void:
	var c: Dictionary = e.combat
	if c.has("climb"):   # 0.77: on the way up a wall: nothing else this round
		_climb_round(world, defs, e)
		return
	if e.ai.has("undead"):
		Lazy.l("res://sim/systems/undead.gd").goes_in(world, e)   # 1.5: the risen with no master close and strike
	var intent: Dictionary = defs.get_def("intents", e.stance.get("intent", "defensive"))
	var hostiles := hostiles_near(world, defs, e)
	var candidates := hostiles.duplicate()
	for o in on_mine(world, e):   # 0.45: whoever is still on one of theirs
		if not candidates.has(o):
			candidates.append(o)
	var beasts := beast_on_mine(world, defs, e, PC_SIDE, null, true)   # 0.72: a beast one of theirs (or they) is still at, at home
	for o in beasts:
		if not candidates.has(o):
			candidates.append(o)
	var friend = answering(world, e)
	if friend != null:
		# 0.62 (the player's raid: Hale and Tamsin came from their beds, the band beyond NEAR of them,
		# and their fight ended at once): who came to a friend's side fights the friend's foes.
		for o in hostiles_near(world, defs, friend):
			if o != e and not candidates.has(o) and not one_party(world, e, o) and not is_mine(world, e, o):
				candidates.append(o)
	if e.ai.has("restless"):   # 1.6: nobody through a shut door, unless they are at blows already
		candidates = candidates.filter(func(x): return int(x.combat.get("target", -1)) == e.id or not Lazy.l(RESTLESS).shut_off(world, defs, e, x))
		var mark = Lazy.l(RESTLESS).mark(world, defs, e, candidates)
		if mark != null:
			_set_target(world, e, mark)
			candidates = [mark]
	if c.has("target"):
		var t = world.entities[int(c.target)]
		if not candidates.has(t):
			candidates.append(t)
	if e.id == world.pc and candidates.is_empty():
		# 0.70: nobody near, but their side still fighting within sight: its foes are the player's
		# (the stance decides whether they close on them or hold), and the fight is the side's now.
		candidates = side_fight(world, e)
		if not candidates.is_empty():
			c["watching"] = true
	if c.get("watching", false):
		# 0.62.1: the player in their side's fight (watch, the Fight toggle): over when the side's is
		# (nobody of it fighting within sight, nobody on them); a beast minding its own business is
		# none of it.
		if not c.has("engaged_by") and side_fight(world, e, true).is_empty():
			_end(world, e)
			return
		candidates = candidates.filter(func(x): return x.kind == "person" or x.combat.has("target") or beasts.has(x))
	if bool(intent.get("nonlethal", false)):
		candidates = candidates.filter(func(x): return not _beaten(x))  # a subdued foe is left alone
		if c.has("target") and _beaten(world.entities[int(c.target)]):
			_drop_target(world, e)
	if candidates.is_empty():
		_end(world, e)
		return
	if c.has("engaged_by"):
		c.erase("flight")  # cornered: they turn and act by their stance
	_side_morale(world, defs, e)
	if c.get("panic", false) and not c.has("rally_at"):
		c["rally_at"] = world.time + RALLY_SECONDS   # a panic from before 0.45 (or set by hand): its minute starts now
	elif c.get("panic", false) and world.time >= int(c.rally_at):
		if rally(world, defs, e):
			intent = defs.get_def("intents", e.stance.get("intent", "defensive"))
	Lazy.l(BELT).fight_start(world, defs, e)   # 0.92 (systems/belt.gd): the first round counts the belt's draughts and coats the blade from a vial on it
	var belt_drank: bool = Lazy.l(BELT).drink(world, defs, e)   # 0.92: a draught from the belt is the quick hand: the round goes on
	if not belt_drank and Lazy.l(REMEDIES).drink_in_fight(world, defs, e):
		# 0.89 (designer: "the player does nothing but watch"): hurt below half their HP and carrying a
		# healing draught, anyone drinks it as their round, the player as a villager, card or preset.
		c["move"] = 0
		return
	if Magic.fight_cast(world, defs, e, intent):   # 0.42 (M): Calm turns the beasts away before anything else (Subdue + Magic; a villager who knows it)
		c["move"] = 0
		return
	# 0.75 (systems/cards.gd): the player's own stance card, read top to bottom: its opener and its
	# reactions come first (not in a panic or a rout: those aren't chosen). Everyone else (and the
	# player on a preset) has no card here: the preset path below, as it always was.
	var card: Dictionary = NONE if not e.ai.has("card") else Lazy.l(CARDS).of(world, e)
	if card.is_empty() and c.has("cm"):
		c.erase("cm")   # a card put by in the fight: its round's method and bolt go with it
		c.erase("bolt")
	if not card.is_empty() and not c.get("panic", false) and not c.get("flight", false) \
			and Lazy.l(CARDS).first_slots(world, defs, e, card, candidates, hostiles):
		return
	var frac: float = float(e.hp) / maxf(1.0, float(e.hp_max))
	var low: bool = frac < float(intent.retreat_below_hp) - 1e-9
	# 0.43 (playtest): an intent whose `retreat` is "step_back" (Defensive) gives ground at low HP
	# still striking, face to the foe, rather than turning to run; panic and Flee still run.
	var stepping: bool = low and String(intent.get("retreat", "run")) == "step_back"
	if not card.is_empty() and not stepping and Lazy.l(CARDS).keeps_off(world, e, card, hostiles):
		stepping = true   # 0.75: Keep distance: a foe close, so they give ground still striking
	var fleeing: bool = intent.target == "none" or c.get("panic", false) or c.get("flight", false) \
			or (low and not stepping)
	if fleeing:
		if hostiles.is_empty():
			_end(world, e)
		else:
			_flee_step(world, defs, e, hostiles)
		return
	# 0.64: a villager who knows an aura raises it, once a fight; one who knows Lay to rest lays the
	# undead about them down. Each is the round, as a ward is.
	if Magic.aura_reflex(world, defs, e) or Magic.rest_reflex(world, defs, e):
		c["move"] = 0
		return
	# magic2 (design 4.8's Protect + Magic cell): an intent that casts a ward under method
	# magic wards the friend under attack before it throws anything; else on to the bolt.
	# (0.79, the designer's Healer card: "I keep just spamming Ward and Firebolt". A card's stance is only
	# derived for the grip and the formation's place: the preset's wards aren't the card's to cast.)
	if card.is_empty() and String(e.stance.get("method", "")) == "magic" and String(intent.get("magic_casts", "")) == "ward" and _ward_round(world, defs, e, candidates):
		c["move"] = 0
		return
	if e.kind == "person" and e.ai.has("faith") and Lazy.l("res://sim/systems/gods.gd").of(e) == "shield":
		# 0.94 (playtest: "Broke taboo, striking someone who has yielded. How do I not do this"): fights
		# are watched, so a follower of the Shield, the player as anyone, never strikes a person whose
		# nerve has broken (the taboo Gods.struck reads). Only such foes left: the fight is over for them.
		var unyielded := candidates.filter(func(x): return not (x.kind == "person" and x.combat.get("panic", false)))
		if unyielded.size() != candidates.size():
			if unyielded.is_empty():
				_end(world, e)
				return
			candidates = unyielded
			if c.has("target") and not unyielded.has(world.entities.get(int(c.target))):
				_drop_target(world, e)
	if e.id != world.pc and bool(defs.config.combat.get("let_the_broken_go", false)) and not Lazy.l(TEAM).allies(world, e).is_empty():
		# 0.66 (playtest: nerve should get to matter, fights ending before everyone is dead): with
		# friends about, a foe whose nerve has broken and is running is let go, unless still at arm's
		# length; once every foe left is running, the fight is over for them (0.44's rule for those
		# holding ground, now for those who close too).
		var standing := candidates.filter(func(x): return x.pos != null and (not (x.combat.get("flight", false) or x.combat.get("panic", false)) or dist(x.pos, e.pos) <= 1 \
				or beasts.has(x)))   # (0.72: a beast they or one of theirs are at, at home, isn't let go: a boar runs in the yard, and is chased off the home's ground)
		if standing.is_empty():
			if c.get("fought", false):
				_end(world, e)
				return
		else:
			candidates = standing
			if c.has("target") and not standing.has(world.entities[int(c.target)]):
				_drop_target(world, e)
	var bm: Array = blow_method(world, defs, e) if card.is_empty() else Lazy.l(CARDS).blow(world, defs, e, card, candidates)
	var method: String = bm[0]
	if String(bm[1]) == "cooling" and method == "melee" and card.is_empty() and not pressed(world, e) and not stepping:
		# 0.82: between bolts, with nothing to shoot, a caster holds where they are rather than closing
		# bare-handed (a foe at arm's length is fought hand to hand, as ever)
		c["hold"] = true
		c["move"] = 0
		return
	if method == "":
		Lazy.l(CARDS).otherwise(world, defs, e, String(bm[1]), candidates, hostiles, stepping)   # 0.75: the card's Otherwise: wait, or guard
		return
	_note_method(world, defs, e, method, String(bm[1]), String(bm[1]) == "card")
	if pressed(world, e) and method != String(e.stance.get("method", "melee")):
		# 0.43: pressed hand to hand, the foe at arm's length is the one to fight (not the one
		# across the clearing they were shooting at).
		var close := candidates.filter(func(x): return x.pos != null and dist(x.pos, e.pos) <= 1)
		if not close.is_empty():
			candidates = close
			if c.has("target") and not close.has(world.entities[int(c.target)]):
				_drop_target(world, e)
	var range := reach(defs, e, method)
	if e.action == null and _cover_round(world, defs, e, intent, candidates, method, range):
		return   # 0.66: a shooter whose side holds a palisade takes a place on it or behind it
	# 0.68: a side on the attack, shot at, gathers out of reach and goes in together (Team.assault_round)
	if e.action == null and Lazy.l(TEAM).assault_round(world, defs, e, intent, candidates, method, range, stepping):
		return
	# 0.67: in their side's formation (systems/formations.gd), they take and keep their place in it:
	# the player too, whoever leads. Loose, or no leader in the fight: nothing here applies.
	if e.action == null and card.is_empty() and Lazy.l(FORMATIONS).round(world, defs, e, intent, candidates, method, range, stepping):   # (0.75: a card wins over the formation)
		return
	# 0.44: with allies about, the group's ways first (systems/team.gd): a shooter steps behind a
	# friend, Protect stands before its charge, Aggressive waits for an ally against a group,
	# Defensive steps up to a friend in trouble. Alone, nothing there applies: as before.
	if e.action == null and Lazy.l(TEAM).round(world, defs, e, intent, candidates, method, range, stepping):
		return
	if intent.target == "approaching" and not stepping and e.action == null and String(e.stance.get("intent", "")) == "defensive":
		# 0.83.2: a friend within AID_REACH set upon: to their help, closing on the one at them
		var a = aid_target(world, e, candidates + on_mine(world, e, AID_REACH + 2))
		if a == null and c.has("aid"):
			c.erase("aid")
		if a != null:
			c["aid"] = int(a.id)
			_set_target(world, e, a)
			c.erase("hold")
			var ar := _reach_for(defs, e, method, a, range)
			if _in_reach(world, defs, e, a, method, ar):
				c["move"] = 0
				_blow(world, defs, e, a, method)
			elif _step_toward(world, defs, e, a.pos, ar, not is_shot(weapon_of(defs, e, method))) and _in_reach(world, defs, e, a, method, ar):
				_blow(world, defs, e, a, method)
			return
	if intent.target == "approaching" or stepping:
		# Hold ground: strike whatever has come within reach; a target chosen by hand is kept
		# while it is within reach (0.43: else the nearest that is: never idle with a foe in reach).
		var t = world.entities[int(c.target)] if c.has("target") else _nearest(e, candidates)
		if t != null and dist(t.pos, e.pos) > _reach_for(defs, e, method, t, range):
			var near = _nearest(e, candidates)
			if near != null and dist(near.pos, e.pos) <= _reach_for(defs, e, method, near, range):
				t = near
		if t != null and e.id != world.pc:
			# 0.44: of the foes in reach, the one the side is on (focus), with allies about.
			var Team = Lazy.l(TEAM)
			var ctx: Dictionary = Team.context(world, defs, e)
			if not ctx.is_empty():
				var in_reach := candidates.filter(func(x): return x.pos != null and dist(x.pos, e.pos) <= _reach_for(defs, e, method, x, range))
				var pick = Team.pick_in_reach(defs, e, in_reach, ctx)
				if pick != null:
					t = pick
		if t == null:
			_end(world, e)
			return
		if e.id != world.pc and c.get("fought", false) and dist(t.pos, e.pos) > _reach_for(defs, e, method, t, range) \
				and candidates.all(func(x): return x.combat.is_empty() or x.combat.get("flight", false) or x.combat.get("panic", false)) \
				and not Lazy.l(TEAM).allies(world, e).is_empty():
			# 0.44: with friends about, blows struck, and every foe left about broken off (run, or
			# standing out of it): the fight is over for them. (A raider who panicked and stood five tiles
			# off kept a household holding its ground for good.)
			_end(world, e)
			return
		if dist(t.pos, e.pos) <= _reach_for(defs, e, method, t, range):
			_set_target(world, e, t)
			if not stepping:
				c["move"] = 0
			c.erase("hold")
			_blow(world, defs, e, t, method)
		else:
			var nearest = null if stepping or e.action != null else _shot_by(world, defs, e, candidates)
			if nearest != null:
				Lazy.l(TEAM)._go_for(world, defs, e, nearest, method, range)
				return
			c["hold"] = true
		if stepping and e.alive and not e.combat.is_empty():
			_give_ground(world, defs, e, hostiles if not hostiles.is_empty() else candidates)
		return
	var target = _choose_target(world, defs, e, candidates)
	if target == null:
		_end(world, e)
		return
	if String(bm[1]) == "beyond" and dist(target.pos, e.pos) > range:
		# 0.58: shooting because no bolt can reach: the one to choose is among those the bow can
		# (the stance's own choice of them), rather than walking at one it can't while the others close.
		var shootable := candidates.filter(func(x): return x.pos != null and dist(x.pos, e.pos) <= range)
		var in_reach = _choose_target(world, defs, e, shootable) if not shootable.is_empty() else null
		if in_reach != null:
			target = in_reach
	_set_target(world, e, target)
	c.erase("hold")
	range = _reach_for(defs, e, method, target, range)
	if _in_reach(world, defs, e, target, method, range):
		# 0.58: shooting only because the bolt can't reach yet, they keep closing as they shoot (the
		# round's move at their own pace), so the bolt is thrown once it can reach.
		var closing: bool = String(bm[1]) == "beyond" and e.action == null
		if not closing:
			c["move"] = 0
		_blow(world, defs, e, target, method)
		if closing and e.alive and not e.combat.is_empty() and target.pos != null:
			_step_toward(world, defs, e, target.pos, reach(defs, e, "magic"))
		return
	if e.action != null:
		return  # walking by hand (the d-pad): the character goes where the player says
	# Close in; a step that brings the target within reach is followed by the blow (Cairn:
	# move and act in a round), so a faster pursuer catches what runs.
	if _step_toward(world, defs, e, target.pos, range, not is_shot(weapon_of(defs, e, method))) and _in_reach(world, defs, e, target, method, range):
		_blow(world, defs, e, target, method)


## 0.66 (playtest: "ranged NPCs take places on palisades"): a shooter (not the player: their
## place is theirs to choose) whose side holds a stretch of palisade near by (Cover.post_for: one
## whose outer side the foe is on and they aren't) goes to a place on it or just behind it, out of
## the foe's shot, shooting as the arm allows on the way; there, they shoot whoever is in reach and
## hold while nobody is, rather than walking out to close. Not when pressed hand to hand, nor
## fleeing (that came before), nor with no foe off at a distance. True if that was the round.
const COVER_LOOK := 6

static func _cover_round(world, defs, e, intent: Dictionary, candidates: Array, method: String, range: int) -> bool:
	if e.kind != "person" or e.id == world.pc or not Cover.any(world, defs) or String(intent.get("target", "")) == "none":
		return false
	if not is_shot(weapon_of(defs, e, method)) or pressed(world, e):
		return false
	var f = _nearest(e, candidates.filter(func(x): return x.pos != null))
	if f == null or dist(f.pos, e.pos) <= 1:
		return false
	var c: Dictionary = e.combat
	var in_reach := candidates.filter(func(x): return x.pos != null and dist(x.pos, e.pos) <= range)
	if Cover.shot_cover(world, defs, f.pos, e.pos) > 0.0:
		if in_reach.is_empty():
			c["hold"] = true   # in their place: let them come
			c["move"] = 0
			return true
		var t = _choose_target(world, defs, e, in_reach)
		if t == null:
			t = _nearest(e, in_reach)
		_set_target(world, e, t)
		c.erase("hold")
		c["move"] = 0
		_blow(world, defs, e, t, method)
		return true
	var post := Cover.post_for(world, defs, e, f.pos, range, COVER_LOOK)
	if post.x < 0:
		return false
	if not in_reach.is_empty():
		var t = _choose_target(world, defs, e, in_reach)
		if t == null:
			t = _nearest(e, in_reach)
		_set_target(world, e, t)
		_blow(world, defs, e, t, method)
	c.erase("hold")
	_step_toward(world, defs, e, post, 0)
	return true


## 0.43 (playtest: "that bandit fight was over in like 2 real time seconds. What if we cut
## everyone's attack speed in half but left movement speed the same?"): a blow, if the
## fighter's arm is ready (`strike_at`): people and beasts strike once every
## combat.strike_seconds (20), while rounds (deciding, closing, giving ground, running) stay
## every round_seconds (10). Fewer shots before a charger closes; fights last longer. True if
## the blow was struck. A melee weapon's reach is spent only by a blow it struck.
static func _blow(world, defs, e, t, method := "") -> bool:
	if world.time < int(e.combat.get("strike_at", 0)):
		return false
	if walled(world, defs, e, t, method):
		return false   # 0.66: a palisade between: no blow across it (they go round: _step_toward)
	if method != "":
		_reach_used(defs, e, method, t)
	var shot: bool = e.kind == "person" and is_shot(weapon_of(defs, e, method if method != "" else effective_method(world, defs, e)))
	e.combat["strike_at"] = world.time + strike_seconds(defs, world, shot, e)
	attack(world, defs, e, t)
	return true


## 0.66 (the Arena release; playtest: fights over too soon for fighting together and nerve to
## matter, and ranged mowing everyone down): the seconds between one blow and the next, a blow in
## hand (`combat.strike_seconds`) or a shot loosed, a bolt thrown (`combat.shot_seconds`: the
## reload, the draw, the gathering of a bolt), over the `attack_speed` knob (Combat.tune: the
## Arena's slider; 1.0 as the data has it). Never under a round.
## 0.72: `e`, the one striking: past old age, slower a year at a time (systems/elders.gd).
static func strike_seconds(defs, world = null, shot := false, e = null) -> int:
	var c: Dictionary = defs.config.combat
	var base := float(c.get("strike_seconds", c.round_seconds))
	if shot:
		base = float(c.get("shot_seconds", base))
	if e != null and world != null and e.kind == "person":
		base *= Lazy.l("res://sim/systems/elders.gd").slow(world, defs, e)
	return maxi(int(c.round_seconds), roundi(base / maxf(0.1, tune(world, defs, "attack_speed"))))


## 0.66: a blow in hand at `t` that a palisade stands across (systems/cover.gd): a shot or a bolt
## goes over (and may miss more: hit_chance); a blade, a bite or a gore must go round.
static func walled(world, defs, e, t, method := "") -> bool:
	if t == null or t.pos == null or e.pos == null or not Cover.any(world, defs):
		return false
	if e.kind == "person" and is_shot(weapon_of(defs, e, method if method != "" else effective_method(world, defs, e))):
		return false
	return Cover.melee_blocked(world, defs, e.pos, t.pos)


## Within `range` of `t` and nothing between that stops the blow (0.66: a palisade for a blow in hand).
static func _in_reach(world, defs, e, t, method: String, range: int) -> bool:
	return t != null and t.pos != null and dist(t.pos, e.pos) <= range and not walled(world, defs, e, t, method)


## 1.6 (hunt_with_the_sling; found building the dream's first hunt: with a sling in the pack and the stance
## at melee, Hunt chased the rabbit bare-handed, and nobody outruns one): how `e` goes after prey that
## runs: with what they carry to shoot, if their stance is a blow in hand; else their own way.
static func hunt_method(defs, e) -> String:
	var own := String(e.stance.get("method", "melee"))
	if String(defs.get_def("methods", own).get("needs_weapon_kind", "melee")) == "melee" and defs.has("methods", "ranged") \
			and String(Arms.hand(defs, e, "ranged").get("item", "")) != "":
		return "ranged"
	return own


## 0.43: the method of this round's blow against the last one's: a change is said once
## (`took_up`: "Too spent for a bolt: Wren takes up the sling", "With the wolf at arm's
## length, Bree draws the spear", "Clear again, Bree takes up the sling"), not every round.
## The stance's own method on the first round says nothing.
static func _note_method(world, defs, e, method: String, why: String, card := false) -> void:
	var c: Dictionary = e.combat
	var own := String(e.stance.get("method", "melee"))
	var was := String(c.get("used", own))
	c["used"] = method
	if c.has("chose"):
		c.erase("chose")
		card = true   # a method or card chosen mid-fight: "Wren draws the axe.", not "Clear again"
	if was == method:
		return
	# 0.75: a card's distance slots change the weapon by the foe's distance, and a stance or card
	# chosen in the fight changes it by choice: said plainly ("takes up the longbow"), with no
	# chain to explain it (`card`).
	# 0.56: the reason is the step from the last blow's method to this one's, not the stance's
	# first (the player's fight: drawing the axe with Simkin at arm's length was said "Too spent for
	# a bolt", and taking up the longbow again once clear the same). Further down the chain: what
	# made the links between give way, at arm's length first; back up it: clear again.
	var chain := _chain(defs, own) if not card else NO_LIST
	var i_was := chain.find(was)
	var i_now := chain.find(method)
	if card:
		why = ""
	elif i_was >= 0 and i_now >= 0 and method != own:
		if i_now < i_was:
			why = "clear"
		else:
			var first := ""
			for i in range(i_was, i_now):
				var no := _gives_way(world, defs, e, String(chain[i]))
				if no == "pressed":
					first = no
					break
				if first == "" and no != "":
					first = no
			if first != "":
				why = first
	var kind := String(defs.get_def("methods", method).get("needs_weapon_kind", "melee"))
	var item := ""
	var spell := ""
	if kind == "magic":
		spell = String(Magic.bolt_weapon(defs, e).get("spell", ""))
	else:
		item = String(Arms.hand(defs, e, kind).get("item", ""))
	var near = null
	if why == "pressed":
		for o in hostiles_near(world, defs, e, 1):
			near = o
			break
	world.record("took_up", [e.id], {"method": method, "from": was, "why": why if (method != own or card) else "clear",
			"item": item, "spell": spell, "foe": near.id if near != null else -1}, false)


## 1.5 (defensive_shot_at; the designer: "even in defensive stance it should have attacked me once i started
## slinging it, surely?"; "charges the shooter or the nearest hostile - otherwise people will get shot from behind a
## shield wall and try to walk through it"): one holding their ground and shot at from where they can't strike back
## goes for the nearest foe still in the fight, the shooter or whoever stands before them. Null in cover (a palisade between, a roof, a fire), where they hold; and
## when their side is the fewer, where running out one at a time is worse.
static func _shot_by(world, defs, e, candidates: Array):
	var at := candidates.filter(func(x): return x.kind == "person" and x.pos != null and int(x.combat.get("target", -1)) == e.id \
			and dist(x.pos, e.pos) <= NEAR and Lazy.l(TEAM).in_fire(world, defs, e, [x]) and Cover.shot_cover(world, defs, x.pos, e.pos) <= 0.0)
	if at.is_empty() or tile_is_refuge(world, defs, e.pos):
		return null
	if not Lazy.l(TEAM).allies(world, e).is_empty() and not Lazy.l(TEAM).outnumber(world, e, true):
		return null
	return _nearest(e, candidates.filter(func(x): return x.pos != null and x.alive and (x.kind == "person" or x.combat.has("target")) and Lazy.l(TEAM).able(x)))


## 0.43 (playtest: Defensive "steps back while still striking, never turning its back"): a
## step away from the nearest foe as the fighter's pace allows, toward walls, a fire or a
## settlement when one is near and the way there doesn't lead past the foe. No Dexterity
## check and no turned back (that is running: Flee, panic), so no free blows; the round's
## blow has been struck first, and the bank keeps filling while they strike.
static func _give_ground(world, defs, e, foes: Array) -> void:
	var c: Dictionary = e.combat
	if e.action != null or foes.is_empty():
		return  # the player's own d-pad walk is theirs
	var nearest = _nearest(e, foes)
	if nearest == null or nearest.pos == null:
		return
	if not c.get("gave_ground", false):
		c["gave_ground"] = true
		world.record("gave_ground", [e.id], {"from": nearest.id}, false)
	c["move"] = int(c.get("move", 0)) + int(defs.config.combat.round_seconds)
	if float(c.move) < _pace(defs, e):
		return
	var here: Vector2i = e.pos
	# 0.44: toward their side, behind a friend if one will do (Team.fall_back_tile); with nobody
	# to fall back on, toward a refuge or away as before.
	var next: Vector2i = Lazy.l(TEAM).fall_back_tile(world, defs, e, nearest.pos)
	if next.x < 0:
		next = refuge_step_tile(world, defs, e)
		if next.x >= 0 and (dist(next, nearest.pos) < dist(here, nearest.pos) or next == nearest.pos):
			next = Vector2i(-1, -1)   # the refuge lies past the foe: back away from it instead
	if next.x < 0:
		next = flee_step_tile(world, e, nearest.pos)
	if next.x < 0:
		return   # nowhere to give: they stand and fight
	var cost := _step_cost(world, defs, e, here, next)
	if int(c.move) >= cost:
		c["move"] = int(c.move) - cost
		_stepped(world, defs, e, next)
		# Nor free rounds for them: whoever was at their side follows the step at once (it
		# is ground given, not a lead), so a fight drifts toward safety and is fought the same.
		for f in foes:
			if f.alive and f.pos != null and not f.combat.is_empty() and dist(f.pos, here) <= 1:
				f.combat["move"] = maxi(int(f.combat.get("move", 0)), int(ceil(maxf(_step_cost(world, defs, f, f.pos, here), _pace(defs, f)) / _charge(defs, f, world))))


## 0.42 (Arms): a melee weapon's reach past arm's length (a spear's 2) is the first blow at a
## charge: each foe can be struck from out there once a fight; after that, arm's length.
static func _reach_for(defs, e, method: String, t, range: int) -> int:
	if range <= 1 or t == null or String(weapon_of(defs, e, method).get("kind", "melee")) != "melee":
		return range
	return 1 if int(t.id) in e.combat.get("reached", NO_LIST) else range


static func _reach_used(defs, e, method: String, t) -> void:
	if t.pos == null or e.pos == null or dist(t.pos, e.pos) <= 1 or String(weapon_of(defs, e, method).get("kind", "melee")) != "melee":
		return
	var r: Array = e.combat.get("reached", [])
	if not r.has(int(t.id)):
		r.append(int(t.id))
	e.combat["reached"] = r


## A ward on whoever of the caster's side a foe is going for (the caster too), within the
## ward's reach and not warded yet, the most hurt first (HP + Strength, then id). A
## neighbour pays only above the weak stage (Magic.affordable); the player's stance as its default
## guard allows (0.80: Magic.spared; it had no check at all, and warded on into a collapse).
## True when a ward was cast: that is the round.
static func _ward_round(world, defs, e, foes: Array) -> bool:
	var spell := Magic.spell_with(defs, e, "ward")
	if spell == "" or not (Magic.affordable(defs, e, spell) if e.id != world.pc else Magic.spared(defs, e, spell)):
		return false   # (0.80: the player's ward was paid with no guard at all: wards into a collapse)
	var best = null
	var best_key := []
	for x in foes:
		var a = world.entities.get(int(x.combat.get("target", -1)))
		if a == null or a.kind != "person" or not a.alive or a.tier != 1 or a.pos == null or not same_side(world, a, e):
			continue
		if Magic.can_cast(world, defs, e, spell, a) != "":
			continue  # out of reach, or warded already
		var key := [float(int(a.hp) + int(a.attributes.get("strength", 10))), float(a.id)]
		if best == null or _less(key, best_key):
			best = a
			best_key = key
	if best == null:
		return false
	return Magic.cast(world, defs, e, spell, best) == ""


static func _animal_round(world, defs, e) -> void:
	var c: Dictionary = e.combat
	var d: Dictionary = defs.get_def("animals", e.animal)
	var sight := int(d.sight)
	if e.hostile:
		_side_morale(world, defs, e)
		if not c.get("flight", false) and not c.get("mobbed", false) and Lazy.l(HERDS).mobbed(world, e) >= Lazy.l(HERDS).MOBBED_BY:
			c["mobbed"] = true   # 0.70: set upon by a herd that stands: its nerve, once a fight
			morale_check(world, defs, e)   # (broken, it runs this round: flight)
	if not c.get("flight", false) and int(e.owner) < 0 and _at_bay(world, e) == null and Magic.dreaded(world, defs, e):
		# 0.64: a wild beast within a foe's Dread, not at bay, won't close: it turns away
		_drop_target(world, e)
		c.erase("charging")
		c.erase("cornered")
		c["flight"] = true
		e.ai["fled_until"] = world.time + 2 * Clock.HOUR
		driven_off(e)
		world.record("dreaded", [e.id], {"animal": e.animal}, false)
	var at_bay := bool(d.get("at_bay", false))
	if not e.hostile and (at_bay or bool(d.get("charges_when_hurt", false))):
		# 0.48: a boar brought to bay turns on whoever is at it. 0.50.3: while its nerve holds; broken
		# (morale_check: flight), it tries to break away like anything else that runs (a hunter at
		# arm's length with bare hands had pinned it there to the death, theirs or its).
		var run_through := run_through_seconds(defs, world)
		var through: bool = world.time - int(c.get("gored_at", -run_through)) < run_through   # (0.50.3: a charge carries it on past)
		var foe = _at_bay(world, e) if at_bay and not c.get("flight", false) and not through else null
		if foe != null:
			_set_target(world, e, foe)
			c["move"] = 0
			_blow(world, defs, e, foe)
			return
		foe = _angry_at(world, defs, e, d) if not through else null   # 0.50.3: hurt, it goes for whoever hurt it
		if foe == null and c.has("cornered") and not through:   # 0.50.3: turned at bay, it keeps at whoever cornered it while they're after it
			var x = world.entities.get(int(c.cornered))
			if x != null and x.alive and x.pos != null and x.tier == 1 and int(x.combat.get("target", -1)) == e.id and dist(x.pos, e.pos) <= int(d.sight):
				foe = x
			else:
				c.erase("cornered")
		if foe == null and not through and not c.get("flight", false):
			foe = Lazy.l(HERDS).defended_against(world, defs, e)   # 0.70: standing for its herd
		if foe != null:
			_charge_at(world, defs, e, foe)
			return
		c.erase("charging")
		if c.has("target"):
			_drop_target(world, e)   # broke away: running again
	if not e.hostile or c.get("flight", false):
		var from = _nearest_danger(world, e, sight, defs)
		if from == null:
			_end(world, e)
			return
		# 0.50.3: at bay with nowhere left to run, it turns on whoever is after it.
		if at_bay and not e.hostile and from.kind == "person" and int(from.combat.get("target", -1)) == e.id \
				and dist(from.pos, e.pos) > 1 and flee_step_tile(world, e, from.pos).x < 0:
			c["cornered"] = from.id
			_charge_at(world, defs, e, from)
			return
		_flee_step(world, defs, e, [from])
		return
	if not c.has("target"):
		var attackers := []
		for x_id in c.get("engaged_by", NO_LIST):
			attackers.append(world.entities[int(x_id)])
		if attackers.is_empty():
			_end(world, e)  # lost its prey: gives up
			return
		_set_target(world, e, _nearest(e, attackers))
	var t = world.entities[int(c.target)]
	if _in_reach(world, defs, e, t, "", 1):
		c["move"] = 0
		_blow(world, defs, e, t)
	elif _step_toward(world, defs, e, t.pos, 1, true) and _in_reach(world, defs, e, t, "", 1):
		_blow(world, defs, e, t)  # closed and bit in the one round


## 0.48: the nearest of those attacking a beast at bay that stands beside it, or null.
static func _at_bay(world, e):
	var best = null
	for x_id in e.combat.get("engaged_by", NO_LIST):
		var x = world.entities.get(int(x_id))
		if x == null or not x.alive or x.pos == null or int(x.combat.get("target", -1)) != e.id or dist(x.pos, e.pos) > 1:
			continue
		if best == null or x.id < best.id:
			best = x
	return best


## 0.50.3 (playtest: a boar shot from range "died before it had a chance to move"): a beast
## whose data says `charges_when_hurt` goes for whoever hurt it, at a run, while it is angry:
## ANGER_SECONDS from the last blow that hurt it (so someone who stops and runs is let go
## once it's had its minute), and while they are within ALERT_SIGHTS of its sight (it looks
## hard for who did it: further than it startles, so stalking it is no harder). Not once its
## nerve has broken (it runs), nor at someone it won't follow (a settlement, walls, a fire).
const ANGER_SECONDS := 60
const ALERT_SIGHTS := 1.5
## A charge that gores runs on past: for this long the beast neither turns at bay nor charges
## (it runs, and the one it gored gets their shots), then a fresh hurt brings it round again.
## Brought to bay by someone at its side without a charge (`at_bay`), it stands and fights.
## 0.54.2: 30 -> 40, with shots that miss: the gored hunter's time to shoot between charges
## (the boar's toughness kept; check_hunt0503's trials: a beginner archer from 4 tiles died 38%
## of hunts before the misses, 47% with them at 30, 22% at 40).
const RUN_THROUGH_SECONDS := 40
## 0.66: two shots' time (RUN_THROUGH_SECONDS was two of 0.43's 20 s): the gored hunter's shots
## between charges keep pace with the cadence (and the Arena's attack_speed slider).
const RUN_THROUGH_SHOTS := 2

static func run_through_seconds(defs, world = null) -> int:
	return RUN_THROUGH_SHOTS * strike_seconds(defs, world, true)

static func _angry_at(world, defs, e, d: Dictionary):
	var c: Dictionary = e.combat
	if not bool(d.get("charges_when_hurt", false)) or c.get("flight", false) or not c.has("hurt_by"):
		return null
	if world.time - int(c.get("hurt_at", 0)) > ANGER_SECONDS:
		return null
	var x = world.entities.get(int(c.hurt_by))
	if x == null or not x.alive or x.pos == null or x.tier != 1 or dist(x.pos, e.pos) > int(ceil(float(d.sight) * ALERT_SIGHTS)):
		return null
	if safe_from_animals(world, defs, x) or safe_livestock(world, defs, x):
		return null
	return x


## The charge: a step at a run toward `foe` (Combat._charge: combat.charge_mult, as people
## close), and the gore if that brings it alongside. Said once a fight (`charged`).
static func _charge_at(world, defs, e, foe) -> void:
	var c: Dictionary = e.combat
	if not c.get("charging", false):
		c["charging"] = true
		if not c.get("charged", false):
			c["charged"] = true
			world.record("charged", [e.id, foe.id], {"animal": e.animal})
	_set_target(world, e, foe)
	if foe.combat.is_empty():
		_enter(world, foe)   # whoever it comes for is in the fight (they may have stepped out of it)
	var struck := false
	var stepped := false
	if _in_reach(world, defs, e, foe, "", 1):
		c["move"] = 0
		struck = _blow(world, defs, e, foe)
	elif _step_toward(world, defs, e, foe.pos, 1, true):
		stepped = true
		if _in_reach(world, defs, e, foe, "", 1):
			struck = _blow(world, defs, e, foe)
	if struck and e.alive and foe.pos != null:
		# The charge carries it on past (RUN_THROUGH_SECONDS: no turning at bay, no charging),
		# the first step at once; hurt again after that, it wheels and comes back. 0.54: at once
		# only if it was already alongside: one that closed this round runs on from the next
		# (a step in and a step past in the one round was two tiles: check_animals0503)
		c["gored_at"] = world.time
		c.erase("charging")
		_drop_target(world, e)
		if not stepped:
			_step_away(world, defs, e, foe.pos, true)


## What an animal runs from: whoever is attacking it, else the nearest person within sight.
static func _nearest_danger(world, e, sight: int, defs = null):
	var best = null
	var best_d := 1 << 30
	for o in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if o == e or not o.alive or o.pos == null or o.tier != 1:
			continue
		var after_me: bool = int(o.combat.get("target", -1)) == e.id
		var hunter: bool = o.kind == "animal" and not e.hostile and o.hostile and defs != null and Lazy.l(HERDS).hunting(defs, o)   # 0.70: prey runs from a hunting beast it sees
		if not after_me and ((o.kind != "person" and not hunter) or dist(o.pos, e.pos) > sight):
			continue
		var dd := dist(o.pos, e.pos)
		if dd < best_d:
			best = o
			best_d = dd
	return best


static func _end(world, e) -> void:
	var fought: bool = e.combat.get("fought", false)
	if e.id == world.pc and e.kind == "person" and String(e.stance.get("intent", "")) == "flee" and not e.combat.get("panic", false):
		world.record("ran_from_fight", [e.id], {})   # 0.54.2: the player chose to run (a panic is `morale_broke` and `fled`): systems/nature.gd
		if world._defs != null:
			Lazy.l(COVENANT).act(world, world._defs, e, "flee")   # 0.84: a covenant against running from a fight
	if fought:
		world.record("fight_over", [e.id], {}, e.id == world.pc)
	leave_combat(world, e)   # (0.43: the last one out writes the fight down: leave_combat does, 0.66)


# --- targets ------------------------------------------------------------------------------

## The target the stance's word picks among the candidates (ties by distance, then id).
static func _choose_target(world, defs, e, candidates: Array):
	var word: String = defs.get_def("intents", e.stance.get("intent", "defensive")).get("target", "approaching")
	if word == "none" or candidates.is_empty():
		return null
	var best = null
	var best_key := []
	# 0.44: with allies about, the side's focus (Team.focus_bonus: the one on the
	# most exposed of them, the one they're on) or, for Subdue, a foe of one's own (spread).
	var Team = Lazy.l(TEAM)
	var ctx: Dictionary = Team.context(world, defs, e) if candidates.size() > 1 else {}
	var spread: bool = not ctx.is_empty() and Team.focus_of(defs, e) == "spread"
	var caster: bool = word == "most_vulnerable" and e.kind == "person" and is_spell_blow(weapon_of(defs, e, effective_method(world, defs, e)))
	for x in candidates:
		var key := []
		match word:
			"most_dangerous":
				key = [-(threat_of(defs, x, world) + Team.focus_bonus(defs, e, x, ctx))]
			"most_vulnerable":
				key = [float(x.hp + (0 if caster else armour_of(defs, x, world))) - Team.focus_bonus(defs, e, x, ctx)]   # (0.63: a bolt goes through armour)
			"weakest":
				key = [float(int(x.attributes.get("strength", 10)) + x.hp)]
				if spread:
					key.push_front(float(int(ctx.on.get(x.id, 0))))
			"threat_to_ally":
				var ally_hurt := 1e9
				var tid := int(x.combat.get("target", -1))
				if tid >= 0 and tid != e.id and world.entities.has(tid):
					var a = world.entities[tid]
					if a.kind == "person" and same_side(world, a, e):
						ally_hurt = float(a.hp + int(a.attributes.get("strength", 10)))
				key = [ally_hurt, -threat_of(defs, x, world)]
			_:
				key = []
		key.append(float(dist(x.pos, e.pos)))
		key.append(float(x.id))
		if best == null or _less(key, best_key):
			best = x
			best_key = key
	return best


static func _less(a: Array, b: Array) -> bool:
	for i in mini(a.size(), b.size()):
		if a[i] < b[i]:
			return true
		if a[i] > b[i]:
			return false
	return a.size() < b.size()


static func _nearest(e, list: Array):
	var best = null
	var best_d := 1 << 30
	for x in list:
		var dd := dist(x.pos, e.pos)
		if dd < best_d or (dd == best_d and x.id < best.id):
			best = x
			best_d = dd
	return best


# --- moving (one step at the walker's pace; seconds bank up between rounds) ---------------

static func _step_cost(world, defs, e, from: Vector2i, to: Vector2i) -> int:
	if e.kind == "animal":
		return Movement.step_seconds(world, defs, from, to, 1.0, float(defs.get_def("animals", e.animal).walk_seconds) * Lazy.l(ANIMALS).wound_slow(e))   # (0.99: slower wounded)
	return Movement.step_seconds(world, defs, from, to, Movement.walk_capacity(defs, e) * Movement.Peoples.walk_mult(world, defs, e, to))


static func _pace(defs, e) -> float:
	if e.kind == "animal":
		return float(defs.get_def("animals", e.animal).walk_seconds) * Lazy.l(ANIMALS).wound_slow(e)   # (0.99: slower wounded)
	return float(defs.config.clock.tile_walk_seconds) / maxf(0.05, Movement.walk_capacity(defs, e))


## 0.43: people close at a run (combat.charge_mult times their walking pace; animals'
## walk_seconds is already their pace). Before, someone walked in at a tile a minute, six
## rounds, and whoever outranged them decided the fight (a sling killed a spearman closing
## from 3 tiles 9 or 10 times in 10). Backing off and running away stay at walking pace.
## 0.66 (playtest: "charges much faster: 2-3 tiles a round; a boar from 8 tiles allows 1-2
## shots"): a beast's charge is `combat.beast_charge_mult` times its walk (a boar's 20 s a tile
## at 5: 4 s, two and a half tiles a round), and both over the `charge_speed` knob (Combat.tune).
static func _charge(defs, e, world = null) -> float:
	var c: Dictionary = defs.config.combat
	if e.kind == "animal":   # 0.50.3: a beast's charge (`charging`, Combat._charge_at) is at a run too
		if not e.combat.get("charging", false):
			return 1.0
		return maxf(1.0, float(c.get("beast_charge_mult", c.get("charge_mult", 1.0))) * tune(world, defs, "charge_speed"))
	return maxf(1.0, float(c.get("charge_mult", 1.0)) * tune(world, defs, "charge_speed"))


## 0.66: a person running from a fight (Flee, a broken nerve, too hurt to stand) runs at
## `combat.flee_mult` times their walking pace (1, a walk, when left out: as 0.43 had it), so a
## side whose nerve breaks can get away from a charge rather than be cut down to the last; a
## Defensive giving ground still steps back at a walk, face to the foe. Beasts run at their walk.
static func _flight(defs, e) -> float:
	if e.kind != "person":
		return 1.0
	return maxf(1.0, float(defs.config.combat.get("flee_mult", 1.0)))


## Steps toward a position as far as the time banked allows (0.66: several a round at a fast
## charge; before, one at most), until within `within` tiles of it; true if a step was taken.
## `melee`: they mean to strike what stands at `to`, so being within reach across a palisade
## (systems/cover.gd) isn't there yet: the way goes round it, and a fighter on its outer side
## never steps up onto it.
static func _step_toward(world, defs, e, to: Vector2i, within := 1, melee := false) -> bool:
	var c: Dictionary = e.combat
	c["move"] = int(c.get("move", 0)) + int(defs.config.combat.round_seconds)
	var run := _charge(defs, e, world)
	if float(c.move) < _pace(defs, e) / run:
		return false  # not yet: no point planning a route this round
	var stepped := false
	for i in MAX_STEPS:
		if dist(e.pos, to) <= within and not (melee and Cover.melee_blocked(world, defs, e.pos, to)):
			break
		var goal := to
		var closed: Array = Cover.closed_to(world, defs, e.pos)
		if not world._gate_at.is_empty() and Lazy.l("res://sim/systems/doors.gd").hostile_walker(e):   # 0.95: a gate is wall to a hostile
			closed = closed.duplicate()
			for gp in world._gate_at:
				if absi(gp.x - e.pos.x) <= 30 and absi(gp.y - e.pos.y) <= 30 and not closed.has(gp):
					closed.append(gp)
		if melee:
			goal = Cover.strike_spot(world, defs, e, to)
		var path: Array
		if closed.is_empty():
			path = Pathing.find(world.map, e.pos, goal)
		else:
			path = Pathing.find_avoiding(world.map, e.pos, goal, closed)
			if melee and e.kind == "person":   # 0.77: over the wall, when the way round is longer than the climb
				var over: Array = _over_wall(world, defs, e, goal, path, closed, run)
				if not over.is_empty():
					if closed.has(over[0]):
						c["climb"] = {"left": maxi(1, Cover.climb_rounds(world, defs, over[0])), "tile": [over[0].x, over[0].y]}
						world.record("climbing", [e.id], {"pos": [over[0].x, over[0].y]})
						return stepped
					path = over
		if path.is_empty():
			break
		# 0.44: no walking through a foe: round them when there's a way that still gets nearer.
		var next: Vector2i = Lazy.l(TEAM).past_foe(world, e, path[0], goal)
		if next.x < 0 or closed.has(next):
			break
		var cost := int(ceil(_step_cost(world, defs, e, e.pos, next) / run))
		if int(c.move) < cost:
			break
		c["move"] = int(c.move) - cost
		_stepped(world, defs, e, next)
		stepped = true
	return stepped


## The most steps a fighter takes in one round (a charge at 5x a boar's walk is two or three).
const MAX_STEPS := 4

# --- 0.77: climbing a wall ----------------------------------------------------------------------
# A palisade is a short climb, a stone wall a long one (`climb_rounds` in the data). Someone on a
# wall's outer side who means to strike inside goes round by the gate when that is quicker, and
# climbs when the way round (or no way at all) is longer than the climb. 0.92.1 (designer: "raiders
# should estimate the shortest path and do that, don't force arbitrary decisions"): an honest
# comparison, no slack: the way round is its steps at their pace in rounds, the way over is the
# climb's rounds plus the steps either side of the wall at the same pace; the cheaper is taken
# (a tie walks). While climbing (`combat.climb {left, tile}`) they neither strike nor shoot and are CLIMB_EASE
# easier to hit (no dodging, no shield, no cover); then they stand on the wall and step down inside.
# Animals never climb.
const CLIMB_EASE := 0.25

## The straight way to `goal` when climbing is the quicker (its first step a wall tile, or a step
## toward one), else [].
static func _over_wall(world, defs, e, goal: Vector2i, round_path: Array, closed: Array, run: float) -> Array:
	var straight: Array = Pathing.find_open(world.map, e.pos, goal, Pathing.walls_near(world.map, e.pos))   # 0.95: walls are shut in the grid: the straight way opens them for this one search
	var wall := Vector2i(-1, -1)
	for p in straight:
		if closed.has(p):
			wall = p
			break
	if wall.x < 0:
		return []
	var rounds := Cover.climb_rounds(world, defs, wall)
	if rounds <= 0:
		return []
	if not round_path.is_empty() and not climb_is_shorter(defs, e, round_path.size(), straight.size() + roundi(Lazy.l("res://sim/systems/trench.gd").drag(world, straight)), rounds, run):   # (1.6: a trench on the way counts)
		return []
	return straight


## 0.92.1: true when going over a wall (`over_steps` tiles, the wall's own among them, that one
## climbed in `rounds`) takes fewer rounds than walking round (`round_steps` tiles), both at the
## fighter's pace (`run` times their walk). Public for the checks. 0.94 (designer: walls should turn
## raiders unless the way round is long): a climb is weighed at no less than `CLIMB_TILES` tiles of
## that walking, whatever its rounds, so a palisade's three rounds count as four tiles round.
const CLIMB_TILES := 4.0
static func climb_is_shorter(defs, e, round_steps: int, over_steps: int, rounds: int, run: float) -> bool:
	var per_step := _pace(defs, e) / maxf(0.01, run) / float(defs.config.combat.round_seconds)
	var walk := float(round_steps) * per_step
	var over := maxf(float(rounds), CLIMB_TILES * per_step) + float(maxi(0, over_steps - 1)) * per_step
	return over < walk


static func climbing(e) -> bool:
	return e != null and e.combat is Dictionary and e.combat.has("climb")


## A round of the climb: on the wall when it is done.
static func _climb_round(world, defs, e) -> void:
	var cl: Dictionary = e.combat.climb
	cl["left"] = int(cl.left) - 1
	if int(cl.left) > 0:
		return
	e.combat.erase("climb")
	var tile := Vector2i(int(cl.tile[0]), int(cl.tile[1]))
	if not Cover._taken(world, tile, e):
		_stepped(world, defs, e, tile)
		world.record("climbed", [e.id], {"pos": [tile.x, tile.y]})


## A fight's step onto a neighbouring tile. 0.50.3 (playtest: "no teleporting" for every animal):
## an animal or one of the risen dead keeps where it stepped from and when (`ai.step_from`,
## `step_at`, `step_pace` a round), so the map draws the step rather than a jump.
static func _stepped(world, defs, e, next: Vector2i) -> void:
	if e.ai.has("raft") or e.ai.has("crew"):   # 0.62: a fight's step off a beached raft leaves it there (systems/rafts.gd; 0.77: and the crew's)
		Lazy.l("res://sim/systems/rafts.gd").land(world, defs, e)
	if e.kind == "animal" or e.ai.has("undead"):
		e.ai["step_from"] = [e.pos.x, e.pos.y]
		e.ai["step_at"] = world.time
		e.ai["step_pace"] = int(defs.config.combat.round_seconds)
	e.pos = next


## One step away from a position, paced by the bank unless `at_once` (breaking from
## melee: the step is the escape).
static func _step_away(world, defs, e, from: Vector2i, at_once := false) -> void:
	var c: Dictionary = e.combat
	if at_once:
		c["move"] = 0
	else:
		c["move"] = int(c.get("move", 0)) + int(defs.config.combat.round_seconds)
		if float(c.move) < _pace(defs, e) / _flight(defs, e):
			return
	var next := Vector2i(-1, -1)
	if e.kind == "person":
		next = Lazy.l(TEAM).fall_back_tile(world, defs, e, from)   # 0.44: running to their side, not just away
		if next.x < 0:
			next = refuge_step_tile(world, defs, e)
	if next.x < 0:
		next = flee_step_tile(world, e, from)
	if next.x < 0:
		return  # cornered
	if at_once:
		_stepped(world, defs, e, next)
		return
	var cost := int(ceil(_step_cost(world, defs, e, e.pos, next) / _flight(defs, e)))
	if int(c.move) >= cost:
		c["move"] = int(c.move) - cost
		_stepped(world, defs, e, next)


## How far around a runner looks for ground to run to.
const FLEE_LOOK := 6


## The next tile for something at e.pos running from `from`: the first step of the route to
## the tile within FLEE_LOOK that is furthest from the threat (so flight goes round a
## stream or a wall rather than freezing against it), or (-1, -1) when nowhere is further.
static func flee_step_tile(world, e, from: Vector2i) -> Vector2i:
	var here: Vector2i = e.pos
	var here_d: float = (Vector2(here) - Vector2(from)).length()
	var goal := Vector2i(-1, -1)
	var best := here_d
	for dy in range(-FLEE_LOOK, FLEE_LOOK + 1):
		for dx in range(-FLEE_LOOK, FLEE_LOOK + 1):
			var p := here + Vector2i(dx, dy)
			if p == here or not world.map.walkable(p) or world.structure_at(p) != null:
				continue
			var score: float = (Vector2(p) - Vector2(from)).length() - 0.05 * (Vector2(p) - Vector2(here)).length()
			if score > best:
				goal = p
				best = score
	if goal.x < 0:
		return goal
	var path := Pathing.find(world.map, here, goal)
	if path.is_empty():
		return Vector2i(-1, -1)
	# 0.91.1: four ways, a route to a goal off the straight line may set off sideways; of the
	# steps that bring the goal as near (an open run there: the route as long as across plus
	# down), the one that most widens the gap is taken.
	var to_goal := absi(goal.x - here.x) + absi(goal.y - here.y)
	var first: Vector2i = path[0]
	if path.size() == to_goal:
		var far := (Vector2(first) - Vector2(from)).length()
		for st in WAYS:
			var q: Vector2i = here + st
			if absi(goal.x - q.x) + absi(goal.y - q.y) != to_goal - 1 or not world.map.walkable(q) or world.structure_at(q) != null:
				continue
			var qd := (Vector2(q) - Vector2(from)).length()
			if qd > far + 0.001:
				first = q
				far = qd
	return first


## Running. Breaking from an adjacent enemy takes a Dexterity check (d20 at or under DEX):
## pass and the step away is made at once; fail and they're held this round, taking what
## comes. Clear of melee, it's a step away from the nearest enemy at their pace, and a
## faster pursuer closes again.
static func _flee_step(world, defs, e, enemies: Array) -> void:
	var nearest = _nearest(e, enemies)
	if nearest == null:
		return
	if e.action != null and e.kind == "person":
		return  # the player is running by hand
	if dist(nearest.pos, e.pos) <= 1:
		if world.rng.randi_range(1, 20) > attr(defs, e, "dexterity"):
			e.combat["move"] = 0
			return
		_step_away(world, defs, e, nearest.pos, true)
		return
	_step_away(world, defs, e, nearest.pos)


# --- blows --------------------------------------------------------------------------------

## One attack, resolved: a blow in hand always hits (Cairn); 0.54.2: a shot (bow, sling, bolt)
## rolls to hit first (hit_chance) and may miss (_missed). Damage = the weapon's roll + melee or ranged
## skill / 4, less the target's armour; off HP first, then Strength (never past Strength 1
## for a nonlethal intent). A hit into Strength is a critical and may injure a person
## (combat.injury_chance_on_critical). At Strength 0 the target dies.
static func attack(world, defs, attacker, target, riposte := false) -> Dictionary:
	var method := effective_method(world, defs, attacker) if attacker.kind == "person" else "melee"
	if attacker.combat.has("cm") and not riposte:
		method = blow_method(world, defs, attacker, String(attacker.combat.cm))[0]   # 0.75: the round's method by the player's card (Cards.blow), if it can still be used
	var weapon := weapon_of(defs, attacker, method)
	var skill := _skill_for(method)
	if attacker.kind == "person" and is_shot(weapon):
		# 0.54.2: a shot rolls to hit (one draw); a miss is the round's blow spent (missed).
		var chance := hit_chance(world, defs, attacker, target, -1, method)
		if world.rng.randf() >= chance:
			return _missed(world, defs, attacker, target, method, weapon, skill, chance)
		# 0.95: an arrow or a sling-stone that would land may be taken on a carried shield (shot_block_of)
		var bc := shot_block_of(world, defs, target, weapon)
		if bc > 0.0 and world.rng.randf() < bc:
			return _blocked(world, defs, attacker, target, method, weapon, skill)
	elif not riposte:
		# 0.95: a blow in hand at someone facing the striker with a weapon of their own may be parried
		var pc := parry_chance(world, defs, target, attacker, weapon)
		if pc > 0.0 and world.rng.randf() < pc:
			return _parried(world, defs, attacker, target, method, weapon, skill)
	var rolled := roll(world, String(weapon.get("damage", "d4"))) + int(weapon.get("bonus", 0))
	if attacker.kind == "person":
		rolled += _skill_bonus(defs, attacker, method, target)
	if weapon.get("kind", "") == "magic":
		if not Magic.pay(world, defs, attacker, String(weapon.spell), target.id, _bolt_payer(world, defs, attacker, target, String(weapon.spell))):  # every bolt costs its cast (slice 4; 0.99: or a foe's, by the hollow art)
			rolled = 0   # 0.50: strained land: the bolt went awry (paid for, it fizzles: armour takes the rest)
	var Poison = Lazy.l("res://sim/systems/poison.gd")
	var coated: bool = Poison.coated_blow(attacker, weapon)   # 0.46: a poisoned blade or sling-stone (systems/poison.gd)
	if coated:
		rolled += Poison.BLOW_DAMAGE
	var edge := roll(world, String(weapon.edge)) if weapon.has("edge") else 0   # 0.64: Flame edge (systems/enchant.gd): a burn with the blow, a spell's
	_riposting = riposte
	var out := _strike(world, defs, attacker, target, rolled, method, weapon, false, edge)
	_riposting = false
	_weapon_wear(world, defs, attacker, weapon)   # 1.2 (tools_wear): a blow landed wears the weapon
	if coated and int(out.damage) > 0:
		Poison.struck(world, defs, attacker, target)
	if attacker.kind == "person":
		Work.grow_skill(defs, attacker, skill, PRACTICE_HOURS)
	# 0.42 (Arms): a cleaving weapon carries the blow on into a second foe within reach, for half.
	if Arms.has_trait(weapon, "cleave") and attacker.alive and attacker.pos != null:
		var other = _cleave_target(world, defs, attacker, target, int(weapon.get("range", 1)))
		if other != null:
			out["cleaved"] = other.id
			_strike(world, defs, attacker, other, rolled / 2, method, weapon, true)
	return out


## 0.54.2: a shot that missed. A bolt was still cast (Magic.pay: its price, the land's strain);
## the shot still teaches (the skill's PRACTICE_HOURS, as a blow does); nothing else follows
## (no hurt, so a boar isn't angered by it; prey in a fight runs from whoever is after it as
## before). Recorded as an `attacked` event with `missed` and no damage, so the fight's record,
## its sides and its sounds see the shot loosed ("Missed" floats over the target).
static func _missed(world, defs, attacker, target, method: String, weapon: Dictionary, skill: String, chance: float) -> Dictionary:
	if String(weapon.get("kind", "")) == "magic":
		Magic.pay(world, defs, attacker, String(weapon.spell), target.id, _bolt_payer(world, defs, attacker, target, String(weapon.spell)))
	attacker.combat["fought"] = true
	if target.alive:   # 0.68: a shot loosed at one already dead (another's blow this round) puts nobody back in a fight
		target.combat["fought"] = true
	var ev := {"target": target.id, "damage": 0, "to_hp": 0, "to_str": 0, "critical": false, "injury": "",
			"method": method, "spell": String(weapon.get("spell", "")), "missed": true,
			"chance": int(round(chance * 100.0))}   # (the odds it had, in percent)
	if not world.arena.is_empty() and attacker.pos != null and target.pos != null:
		ev["cover"] = int(round(Cover.shot_cover(world, defs, attacker.pos, target.pos) * 100.0))   # 0.67.1: the Arena's record: the palisade's part in it
	if String(weapon.get("kind", "")) != "magic":
		var held := String(Arms.hand(defs, attacker, String(weapon.get("kind", "melee"))).get("item", ""))
		if held != "":
			ev["item"] = held
	world.record("attacked", [attacker.id, target.id], ev, attacker.id == world.pc or target.id == world.pc)
	Work.grow_skill(defs, attacker, skill, PRACTICE_HOURS)
	return {"damage": 0, "to_hp": 0, "to_str": 0, "critical": false, "injury": "", "killed": false, "stunned": false, "missed": true}


## 0.95: a blow in hand parried (parry_chance): no damage; the striker's blow is spent and both
## learn from it. Recorded as an `attacked` event with `missed` and `parried` (what counts landed
## blows passes it by; the fight's record and the screen tell it: "Parried" floats over the one who
## parried). Then, for one fighting Aggressive or bold (`ripostes`) with the striker within their
## reach, a free counter-blow: an attack of its own (`riposte`), which can't itself be parried.
static func _parried(world, defs, attacker, target, method: String, weapon: Dictionary, skill: String) -> Dictionary:
	attacker.combat["fought"] = true
	target.combat["fought"] = true
	target.combat["pa"] = world.time
	var ev := {"target": target.id, "damage": 0, "to_hp": 0, "to_str": 0, "critical": false, "injury": "",
			"method": method, "spell": "", "missed": true, "parried": true}
	var held := String(Arms.hand(defs, attacker, "melee").get("item", "")) if attacker.kind == "person" else ""
	if held != "":
		ev["item"] = held
	var by := String(Arms.hand(defs, target, "melee").get("item", ""))
	if by != "":
		ev["by"] = by   # (what turned it)
	world.record("attacked", [attacker.id, target.id], ev, attacker.id == world.pc or target.id == world.pc)
	Work.grow_skill(defs, attacker, skill, PRACTICE_HOURS)
	Work.grow_skill(defs, target, "melee", PRACTICE_HOURS)
	var out := {"damage": 0, "to_hp": 0, "to_str": 0, "critical": false, "injury": "", "killed": false, "stunned": false, "missed": true, "parried": true}
	if ripostes(defs, target) and attacker.alive and target.alive and attacker.pos != null and target.pos != null \
			and dist(attacker.pos, target.pos) <= reach(defs, target, "melee") and not walled(world, defs, target, attacker, "melee"):
		out["riposte"] = attack(world, defs, target, attacker, true)
	return out


## 0.95: a shot taken on the shield (shot_block_of): no damage, the shot spent; the shield may crack
## (`_shield_wear`). An `attacked` event with `missed` and `blocked` ("Blocked" floats over the one behind it).
static func _blocked(world, defs, attacker, target, method: String, weapon: Dictionary, skill: String) -> Dictionary:
	attacker.combat["fought"] = true
	if target.alive:
		target.combat["fought"] = true
	var sh := String(Arms.shield(defs, target).get("item", ""))
	var ev := {"target": target.id, "damage": 0, "to_hp": 0, "to_str": 0, "critical": false, "injury": "",
			"method": method, "spell": "", "missed": true, "blocked": true, "by": sh}
	var held := String(Arms.hand(defs, attacker, String(weapon.get("kind", "ranged"))).get("item", ""))
	if held != "":
		ev["item"] = held
	world.record("attacked", [attacker.id, target.id], ev, attacker.id == world.pc or target.id == world.pc)
	Work.grow_skill(defs, attacker, skill, PRACTICE_HOURS)
	_shield_wear(world, defs, target, sh)
	return {"damage": 0, "to_hp": 0, "to_str": 0, "critical": false, "injury": "", "killed": false, "stunned": false, "missed": true, "blocked": true}


## 0.95: a shot blocked wears the board, as a snare wears in use (Tools.wear_out's rule): a use of
## the shield's life (1.3: counted, Tools.wear; it was the chance this block cracked it). It leaves the pack and the ledger; event `tool_broke` (the player's: a red toast).
static func _shield_wear(world, defs, e, item: String) -> void:
	if item == "":
		return
	Lazy.l("res://sim/systems/tools.gd").wear(world, defs, e, item, 1, "", {"shot": 1})   # 1.3 (wear_on_card): worn through, counted, as a tool is


## 1.2 (tools_wear; the designer: "weapons wear out: stone soonest, then iron, steel last"): a blow
## landed wears the weapon in hand, as a round wears a tool (Tools.wear: its `breaks_in_use`, one draw,
## only for a weapon that wears; event `tool_broke`, the player's a red toast). Not in the Arena (a
## sandbox: its fights are tuning, not wear), and never a spell.
static func _weapon_wear(world, defs, e, weapon: Dictionary) -> void:
	if e.kind != "person" or not world.arena.is_empty() or String(weapon.get("kind", "")) == "magic":
		return
	var held := String(Arms.hand(defs, e, String(weapon.get("kind", "melee"))).get("item", ""))
	if held != "":
		Lazy.l("res://sim/systems/tools.gd").wear(world, defs, e, held)


## The armour someone has against a blow now: worn by slot, and a shield while the method
## they fight by leaves a hand free for it (0.42, Arms.armour); a ward is added in _strike.
static func armour_of(defs, e, world = null) -> int:
	if e.kind == "animal":
		return Needs.carried_armour(defs, e)
	var worn: int = Arms.armour(defs, e, effective_method(world, defs, e))
	if world != null and worn < Arms.ARMOUR_MAX:
		worn = mini(Arms.ARMOUR_MAX, worn + Magic.aura_armour(world, defs, e))   # 0.64: a Bulwark held near, to the cap
	return worn


## Who a cleave carries on into: the nearest other foe within the weapon's reach (one
## hostile to the attacker or going for them; under Subdue, not one already beaten).
static func _cleave_target(world, defs, attacker, target, range: int):
	var nonlethal: bool = bool(defs.get_def("intents", attacker.stance.get("intent", "defensive")).get("nonlethal", false))
	var near := hostiles_near(world, defs, attacker, maxi(1, range)).filter(func(x): return x != target and x.alive and not x.combat.is_empty() and not (nonlethal and _beaten(x)))
	return _nearest(attacker, near)


## 0.63: a blow of a spell (a bolt), which armour doesn't turn.
static func is_spell_blow(weapon: Dictionary) -> bool:
	return String(weapon.get("kind", "")) == "magic"


## A blow landed: `rolled` less the target's armour (and ward), off HP then Strength; a
## critical may injure, and (0.42) a stunning weapon's critical dazes; the kill, the subdual
## or a beast's first-blood nerve check follow. `cleave`: the carried-on half of a blow.
static func _strike(world, defs, attacker, target, rolled: int, method: String, weapon: Dictionary, cleave: bool, edge := 0) -> Dictionary:
	var warded := Magic.ward_armour(world, defs, target)  # magic2: a ward turns some of every blow
	# 0.63 (playtest: "spells ignore armor"): a bolt goes through armour, worn or held, a beast's
	# hide too; only a ward (magic against magic) turns any of it.
	# 0.64: a flame-edged weapon's burn (`edge`) is a spell's blow riding on the weapon's: armour
	# turns only the weapon's part; the ward turns some of the whole once.
	var armour := 0 if is_spell_blow(weapon) else armour_of(defs, target, world)
	if weapon.has("pierce"):
		armour = maxi(0, armour - int(weapon.pierce))   # 0.95 (tools/sim_combat095.gd's option); 0.97: crushing, the heartwood mace's and the maul's
	var through := maxi(0, rolled - armour)
	var dmg := maxi(0, through + edge - warded)
	var nonlethal: bool = attacker.kind == "person" and (bool(defs.get_def("intents", attacker.stance.get("intent", "defensive")).get("nonlethal", false)) \
			or (target.kind == "person" and Lazy.l("res://sim/systems/bent.gd").driving_out(world, attacker, target)))   # 0.99 (banished_driven_off; the designer: "a village should set on a banished person to drive them off, not fight to the death"): beaten and let go, they run
	var to_hp := mini(dmg, int(target.hp))
	target.hp = int(target.hp) - to_hp
	var str_now := int(target.attributes.get("strength", 10))
	var to_str := clampi(dmg - to_hp, 0, maxi(0, str_now - (1 if nonlethal else 0)))
	target.attributes["strength"] = str_now - to_str
	target.wounds = int(target.wounds) + to_str
	var critical := to_str > 0
	var injury := ""
	if critical and target.kind == "person" and str_now - to_str > 0 and world.rng.randf() < float(defs.config.combat.injury_chance_on_critical):
		injury = Injuries.random_new(world, defs, target)
		if injury != "":
			Injuries.inflict(world, defs, target, injury)
	var killed: bool = int(target.attributes.strength) <= 0
	attacker.combat["fought"] = true
	target.combat["fought"] = true
	if target.kind == "animal" and dmg > 0 and not killed:
		target.combat["hurt_by"] = attacker.id   # 0.50.3: who it charges (`charges_when_hurt`), while ANGER_SECONDS last
		target.combat["hurt_at"] = world.time
	var ev := {"target": target.id, "damage": dmg, "to_hp": to_hp, "to_str": to_str,
			"critical": critical, "injury": injury, "method": method, "spell": String(weapon.get("spell", ""))}
	if attacker.kind == "person" and String(weapon.get("kind", "melee")) != "magic":
		var held := String(Arms.hand(defs, attacker, String(weapon.get("kind", "melee"))).get("item", ""))
		if held != "":
			ev["item"] = held   # 0.43: what struck it, for the fight's record (systems/fights.gd)
	if warded > 0:
		ev["warded"] = warded
	if not world.arena.is_empty():   # 0.67.1: the Arena's record has the roll, the armour, and whose ward turned it
		ev["rolled"] = rolled
		ev["armour"] = armour
		if warded > 0:
			ev["ward_by"] = int(target.ai.get("ward", NONE).get("by", -1))
			ev["ward_turned"] = mini(warded, through + edge)   # 0.68: what the ward actually stopped (armour may have turned the rest)
	if edge > 0:
		ev["edge"] = edge   # 0.64: the flame's part of the blow
	if weapon.has("burn"):
		ev["burn"] = true   # 0.82: a modifier's burn, a round after the bolt
	if cleave:
		ev["cleave"] = true
	elif _riposting:
		ev["riposte"] = true   # 0.95: the free blow after a parry ("Riposte" floats; the fight's record tells it)
	# 0.42: a stunning weapon's critical dazes whoever lives through it: they lose their next round.
	# 0.43: not twice running: a dazed foe gets a round back before another daze can take one
	# (every club blow into a beaten foe's Strength stunned it, so it never struck again: a
	# slinger with a club beat a spearman 19 times in 20).
	var round_s := int(defs.config.combat.round_seconds)
	var strike_s := strike_seconds(defs, world)
	# 0.43.1 (playtest: "nerf the club stun, reduce the probability to be less OP"): a chance
	# (combat.stun_chance), drawn only when a stunning critical lands.
	if critical and not killed and Arms.has_trait(weapon, "stun") and world.time - int(target.combat.get("dazed_at", -(1 << 30))) > strike_s \
			and world.rng.randf() < float(defs.config.combat.get("stun_chance", 1.0)):
		target.combat["next"] = maxi(int(target.combat.get("next", world.time)), world.time) + round_s
		target.combat["strike_at"] = maxi(int(target.combat.get("strike_at", world.time)), world.time) + strike_s   # 0.43: and their next blow
		target.combat["dazed_at"] = world.time
		ev["stunned"] = true
	world.record("attacked", [attacker.id, target.id], ev, attacker.id == world.pc or target.id == world.pc)
	if attacker.ai.has("faith") and target.kind == "person" and target.combat.get("panic", false):
		Lazy.l("res://sim/systems/gods.gd").struck(world, defs, attacker, target)   # 0.81: the Shield's taboo, a blow at the yielded
	if killed:
		_kill(world, defs, attacker, target)
	elif nonlethal and int(target.hp) == 0 and int(target.attributes.strength) <= 1:
		_subdue(world, defs, attacker, target)
	elif target.kind == "animal" and int(target.hp) == 0 and not target.combat.get("bled", false):
		target.combat["bled"] = true  # first blood: an animal brought to 0 HP checks its nerve
		morale_check(world, defs, target)
	elif target.kind == "person" and int(target.hp) == 0 and to_hp > 0 and not target.combat.get("bled", false) \
			and bool(defs.config.combat.get("morale_at_no_hp", false)) and not target.combat.get("panic", false):
		# 0.66 (playtest: nerve checks don't get to matter): a person whose guard is gone (HP 0: the
		# next blows take Strength) checks their nerve once a fight, as a beast does at first blood
		target.combat["bled"] = true
		morale_check(world, defs, target)
	if weapon.get("kind", "") == "magic" and not killed and not weapon.has("burn"):
		Magic.struck(world, defs, attacker, target, String(weapon.spell))   # 0.42 (M): a bolt's after-effect (frost shard's chill)
	if dmg > 0 and not killed and target.ai.has(Magic.FYRE) and not is_spell_blow(weapon) and not is_shot(weapon):
		Magic.fyre_back(world, defs, target, attacker)   # 0.90: a blow in hand on someone burning with witchfyre burns its striker (by itself)
	return {"damage": dmg, "to_hp": to_hp, "to_str": to_str, "critical": critical, "injury": injury, "killed": killed, "stunned": bool(ev.get("stunned", false))}


## A killing's or a subduing's data. 0.83.2 (guard0832, playtest: a hunter's guard for Southdale, the
## Redbank band's two killed at their camp, and the pledge never kept: the dead have no `pos`, so
## Services read the deed as done nowhere): the player's deeds also say where they were done (x, y),
## whether the one beaten was hostile (`foe`), and the band they were of (`band`, the group's id), so
## a guard pledge (Services._done_since) is kept by where the deed was done. The player's only: only
## their pledges read it, and NPCs' fights record as they did.
static func _deed(world, attacker, target) -> Dictionary:
	var d := {"victim": target.id, "animal": target.animal}
	if attacker.id != world.pc:
		return d
	var at = target.pos if target.pos != null else attacker.pos
	if at != null:
		d["x"] = int(at.x)
		d["y"] = int(at.y)
	if target.hostile:
		d["foe"] = 1
	if target.kind == "person":
		var g = Lazy.l("res://sim/systems/groups.gd").group_of(world, target)
		if g != null and world._defs != null:
			var kd: Dictionary = world._defs.get_def("groups", String(g.ai.get("type", "")))
			if kd.get("camp", false) or kd.get("trip", false):
				d["band"] = int(g.id)
	return d


static func _kill(world, defs, attacker, target) -> void:
	world.record("killed", [attacker.id, target.id], _deed(world, attacker, target), attacker.id == world.pc or target.kind == "person")
	if target.kind == "animal" and int(target.owner) >= 0:  # livestock (slice 5): a loss to the place that kept it
		var place := ""
		for map_id in world.place_ids:
			if int(world.place_ids[map_id]) == int(target.owner):
				place = map_id
		world.record("livestock_killed", [attacker.id, target.id], {"animal": target.animal, "place": place},
				place != "" and place == Places.home_id(world, world.pc_entity()))
	if target.ai.has("restless"):   # 1.6: one of the restless brought down: no second death, and nothing off it
		Lazy.l(RESTLESS).felled(world, target, attacker)
		leave_combat(world, target)
		return
	if target.kind == "person":
		Lazy.l("res://sim/systems/raids.gd").stopped(world, defs, target, attacker, "killed")   # 0.83.2: a raid seen off, and the village's thanks
		Needs.die(world, defs, target, "restless_dead" if attacker.ai.has("restless") else "wounds")
		_note_slayer(world, attacker, target)
		if not attacker.ai.has("restless"):
			Lazy.l("res://sim/systems/grudges.gd").on_killed(world, defs, attacker, target)   # 0.50: the kin of the slain remember
	else:
		target.alive = false
		target.action = null
		target.died = world.time
		target.cause = "wounds"
	leave_combat(world, target)
	if target.kind == "animal" and attacker.kind == "person":
		drops(world, defs, target, attacker)
	if attacker.kind == "animal":
		attacker.needs["food"] = 100.0  # it feeds, and is satisfied for food_need_hours
		attacker.ai["fed_at"] = world.time
		leave_combat(world, attacker)
	if attacker.ai.has("restless"):
		Lazy.l(RESTLESS).killed(world, attacker, target)   # 1.6: its business may be done, and the night's


## 0.46 (playtest: "In the obituary 'died of wounds' isn't very exciting, let's do 'was slain by
## Wren's firebolt'"): who struck the last blow, and with what, kept on the obituary (blows
## leave the event log after World.KEEP_DAYS; obituaries are kept): by (id), by_name (a person),
## by_animal (a beast), with (an item, or "spell:<id>").
static func _note_slayer(world, attacker, target) -> void:
	if world.obituaries.is_empty() or int(world.obituaries[-1].get("id", -1)) != int(target.id):
		return
	var ob: Dictionary = world.obituaries[-1]
	ob["by"] = int(attacker.id)
	if attacker.kind == "person":
		ob["by_name"] = String(attacker.name)
	else:
		ob["by_animal"] = String(attacker.animal)
	for i in range(world.events.size() - 1, maxi(-1, world.events.size() - 60), -1):
		var ev = world.events[i]
		if ev.kind == "attacked" and ev.who.size() > 1 and int(ev.who[0]) == int(attacker.id) and int(ev.who[1]) == int(target.id):
			var spell := String(ev.data.get("spell", ""))
			var item := String(ev.data.get("item", ""))
			if spell != "":
				ob["with"] = "spell:" + spell
			elif item != "":
				ob["with"] = item
			break


## Beaten (0 HP, Strength 1): what a nonlethal intent leaves alone.
static func _beaten(x) -> bool:
	return int(x.hp) <= 0 and int(x.attributes.get("strength", 10)) <= 1


## 0.35 (the player's world: a wolf fought off twice at the homestead in an evening stayed about
## it for eleven hours and killed Tamsin at three in the morning): a hunter that is driven
## off (it gives up at walls or a fire, its nerve breaks, or it is beaten) is leaving. It
## hunts no more, keeps clear of people, and is gone once nobody is within its sight
## (Animals.ai_tick, Animals.purge). Whole number: free-form state round-trips.
static func driven_off(e) -> void:
	if e.kind == "animal" and e.hostile:
		e.ai["leaving"] = 1


## A beaten foe under a nonlethal intent is left alone: it drops out of the fight and runs
## (its attackers look elsewhere).
static func _subdue(world, _defs, attacker, target) -> void:
	if target.combat.get("subdued", false) or (target.combat.get("flight", false) and target.kind == "person"):
		return  # already beaten and running (0.43: a beast that broke and ran, caught at a charge and beaten, is subdued all the same)
	world.record("subdued", [attacker.id, target.id], _deed(world, attacker, target), attacker.id == world.pc or target.id == world.pc)
	if target.kind == "person":
		Lazy.l("res://sim/systems/raids.gd").stopped(world, _defs, target, attacker, "subdued")   # 0.83.2
	if target.kind == "person" and attacker.kind == "person" and world._defs != null:
		Lazy.l("res://sim/systems/grudges.gd").on_subdued(world, world._defs, attacker, target)   # 0.50: beaten by the one they hold it against
	var eb: Array = target.combat.get("engaged_by", NO_LIST).duplicate()
	leave_combat(world, target)
	if target.kind == "animal":
		target.ai["fled_until"] = world.time + 2 * Clock.HOUR
		driven_off(target)
	target.combat = {"next": world.time, "move": 0, "flight": true, "subdued": true}
	for x_id in eb:  # its attackers look elsewhere
		var x = world.entities.get(int(x_id))
		if x != null and x.combat.has("target") and int(x.combat.target) == target.id:
			x.combat.erase("target")
	if attacker.combat.has("target") and int(attacker.combat.target) == target.id:
		attacker.combat.erase("target")


## A killed animal's drops go into the killer's pack, as far as it has room; the rest is left on
## the ground in a pile where it fell (1.1, kill_meat_ground; the designer: "Not getting any raw meat
## from killing feral pigs": a fight drops the handcart first, so a full pack took nothing and the
## meat was lost). Each kill is an hour's practice of hunting.
static func drops(world, defs, victim, killer) -> void:
	var got := {}
	var ground := {}
	var left := []
	for s in defs.get_def("animals", victim.animal).get("drops", NO_LIST):
		var all := Work.dressed(world, defs, killer, int(s.qty))   # 0.43: a knife dresses the kill for more
		var n := mini(all, Inventory.room_for(defs, killer, s.item))
		if all - n > 0:
			world.ledger_change(s.item, all - n)
			left.append({"item": String(s.item), "qty": all - n, "spoil": 0.0})
			ground[String(s.item)] = all - n
		if n <= 0:
			continue
		Inventory.add(killer.inventory, s.item, n)
		world.ledger_change(s.item, n)
		got[s.item] = n
	if not left.is_empty():
		var at = victim.pos if victim.pos != null and world.map.walkable(victim.pos) else killer.pos
		if at != null:
			Lazy.l("res://sim/systems/wear.gd")._pile(world, defs, at, left)
		else:
			for st in left:
				world.ledger_change(String(st.item), -int(st.qty))
	Work.grow_skill(defs, killer, "hunting", 1.0)
	Lazy.l("res://sim/systems/wildlife.gd").killed(world, defs, victim, Places.home_id(world, killer), int(killer.id))   # 0.57: one fewer on the land
	var hd := {"animal": victim.animal, "drops": got}
	if not ground.is_empty():
		hd["ground"] = ground
	world.record("hunted", [killer.id, victim.id], hd, killer.id == world.pc)
	Lazy.l("res://sim/systems/kill_share.gd").on_kill(world, defs, victim, killer, got)   # 1.1 (hf_share_kill): big game, remembered for bringing home
	Lazy.l("res://sim/systems/animals.gd").mark_kill(world, defs, victim, killer)   # 0.91.1: a hunter who buries their kill


# --- morale -------------------------------------------------------------------------------

## 0.68 (playtest: one nerve roll swung whole Arena matches: a band broke 21 times in one, 2 in the
## next): nerve is 2d10, not a d20. The same 2 to 20, but bunched about 11, so the steady seldom
## break and the shaken usually do, and Steadfast's or Dread's 3 counts for most where most stand.
static func nerve_roll(world) -> int:
	return world.rng.randi_range(1, 10) + world.rng.randi_range(1, 10)


## A Willpower save: 2d10 (0.68; was d20) at or under WIL (+ (risk - 0.5) x 4 for a person's intent).
## Failing it, a person panics (intent flee until the fight is over) and an animal runs.
static func morale_check(world, defs, e) -> bool:
	if e.kind == "person" and Lazy.l(COVENANT).in_duel(world, e):
		return true   # 0.84: a fight to the death: neither may run
	if e.ai.has("restless"):
		return true   # 1.6: the dead have no nerve to lose
	var wil := attr(defs, e, "willpower") + Magic.aura_nerve(world, defs, e)   # 0.64: Steadfast near (+), a foe's Dread (-)
	if e.ai.has("blessed"):
		wil += Lazy.l("res://sim/systems/gods.gd").nerve(e)   # 0.81: the Shield answered a prayer
	if e.kind == "person":
		wil += int(round((float(defs.get_def("intents", e.stance.get("intent", "defensive")).get("risk", 0.5)) - 0.5) * 4.0))
	var roll: int = nerve_roll(world)
	if roll <= wil:
		if not world.arena.is_empty():
			world.record("morale_held", [e.id], {"roll": roll, "wil": wil}, false)   # 0.67.1: the Arena's record has every nerve check
		return true
	world.record("morale_broke", [e.id], {"animal": e.animal, "roll": roll, "wil": wil} if not world.arena.is_empty() else {"animal": e.animal}, e.id == world.pc)
	if e.kind == "person":
		Lazy.l(COVENANT).act(world, defs, e, "flee")   # 0.84: a covenant against running from a fight
	if e.kind == "person":
		Lazy.l("res://sim/systems/raids.gd").stopped(world, defs, e, world.entities.get(int(e.combat.get("target", -1))), "fled")   # 0.83.2: broken, a raider is seen off
		if not e.combat.has("was"):
			e.combat["was"] = e.stance.intent
		e.combat["panic"] = true
		e.combat["rally_at"] = world.time + RALLY_SECONDS
		e.stance.intent = "flee"
	else:
		e.ai["fled_until"] = world.time + 2 * Clock.HOUR
		_drop_target(world, e)
		e.combat["flight"] = true
		driven_off(e)
	world.record("fled", [e.id], {"animal": e.animal}, e.id == world.pc)
	return false


## 0.45 (playtest: "despite being armed with a spear I don't think I switched to it"): panic
## isn't for the rest of the fight. Every RALLY_SECONDS a panicked person makes the save again,
## at the nerve of the intent they had (risk as morale_check); passed, they steady: the panic
## is over and they fight by that intent again (`rallied`). Wren panicked when Cole fell and
## never struck again: held at arm's length by Idony, she failed to break away round after
## round for twenty-five minutes, her iron spear in hand. True if they rallied.
const RALLY_SECONDS := 60

static func rally(world, defs, e) -> bool:
	var c: Dictionary = e.combat
	if not c.get("panic", false) or e.kind != "person":
		return false
	c["rally_at"] = world.time + RALLY_SECONDS
	var back: String = String(c.get("was", "defensive"))
	if back == "flee":
		return false   # running by choice: there's nothing to steady for
	if not defs.has("intents", back):
		back = "defensive"
	var wil := attr(defs, e, "willpower") + int(round((float(defs.get_def("intents", back).get("risk", 0.5)) - 0.5) * 4.0)) + Magic.aura_nerve(world, defs, e)
	if nerve_roll(world) > wil:   # (0.68: 2d10, as the save)
		return false
	c.erase("panic")
	c.erase("rally_at")
	c.erase("flight")
	c.erase("was")
	e.stance.intent = back
	world.record("rallied", [e.id], {"intent": back}, e.id == world.pc)
	return true


## A side at or below combat.morale_check_losing_ratio of the most it has fielded in this
## fight checks morale, each member once. 0.66 (`combat.morale_first_loss`, Cairn's other
## morale save): and once at its first loss, when the first of it falls or breaks away.
static func _side_morale(world, defs, e) -> void:
	var c: Dictionary = e.combat
	if c.get("morale_checked", false) or c.get("panic", false) or c.get("flight", false):
		return
	var allies := _side(world, e)
	var start := maxi(int(c.get("side_start", 0)), allies.size())
	c["side_start"] = start
	if start <= 1:
		return
	if allies.size() < start and not c.get("first_loss", false) and bool(defs.config.combat.get("morale_first_loss", false)):
		c["first_loss"] = true
		# 0.68: and none while they are still as many as the foe (it was only while more): with nerve
		# 2d10 a household of four whose first man broke against three, three against three, went on
		# breaking one after another (tools: 60 fights a household of Defensive spears lost one a
		# fight, against three in four on a d20; with this, about four in five)
		if not (e.kind == "person" and Lazy.l(TEAM).outnumber(world, e, true)):
			if not morale_check(world, defs, e):
				return
	if float(allies.size()) / float(start) <= float(defs.config.combat.morale_check_losing_ratio) + 1e-9:
		if e.kind == "person" and Lazy.l(TEAM).outnumber(world, e):
			return   # 0.44: down to half, but still more of them than of the foe: no call to run yet
		c["morale_checked"] = true
		morale_check(world, defs, e)


## Those fighting on e's side within NEAR, e included: people with people, a pack with its kind.
static func _side(world, e) -> Array:
	var out := []
	for o in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if not o.alive or o.pos == null or o.tier != 1 or o.combat.is_empty() or o.kind != e.kind:
			continue
		if (e.kind == "person" and not same_side(world, o, e)) or (e.kind == "animal" and (o.hostile != e.hostile or o.animal != e.animal)):
			continue   # 0.62: a party is one side, flagged or not
		if o != e and (o.combat.get("panic", false) or o.combat.get("flight", false) or dist(o.pos, e.pos) > NEAR):
			continue
		if o != e and (int(o.combat.get("target", -1)) == e.id or int(e.combat.get("target", -1)) == o.id):
			continue   # 0.45: whoever they are fighting is not of their side (a raider not yet flagged hostile counted on Wren's)
		out.append(o)
	return out


# --- rest ---------------------------------------------------------------------------------

## HP comes back at combat.rest_hp_per_hour while asleep; Strength lost to wounds comes back
## by combat.strength_recover_per_day at midnight. Neither while in a fight.
static func rest_tick(world, defs, e, seconds: int) -> void:
	if not e.alive or not e.combat.is_empty():
		return
	if e.ai.has(ARM_AT) and int(e.ai[ARM_AT]) <= world.time:
		e.ai.erase(ARM_AT)   # 0.56: rested (nothing of it is kept in the save once it has passed)
	var cfg: Dictionary = defs.config.combat
	if int(e.hp) < int(e.hp_max) and e.action != null and e.action.type == "sleep":
		var since := int(e.action.since)
		var rate := float(cfg.rest_hp_per_hour)
		var before := int(floor(maxi(0, world.time - seconds - since) * rate / 3600.0))
		var now := int(floor(maxi(0, world.time - since) * rate / 3600.0))
		if now > before:
			e.hp = mini(int(e.hp_max), int(e.hp) + (now - before))
	if int(e.wounds) > 0 and world.time % Clock.DAY < seconds:
		var back := mini(int(e.wounds), maxi(1, roundi(float(cfg.strength_recover_per_day))))
		if float(cfg.strength_recover_per_day) > 0.0:
			e.attributes["strength"] = int(e.attributes.get("strength", 10)) + back
			e.wounds = int(e.wounds) - back
			world.record("recovered", [e.id], {"strength": back})
