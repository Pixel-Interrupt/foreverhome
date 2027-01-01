extends RefCounted
## Trouble that keeps pace (0.50; the player, a century on, 63 villagers in three villages: "after
## the 100 year skip, I'm not really challenged or pressured anymore... make sure it scales
## nicely. let's not build things that fit certain parts of the game; build things that fit the
## game generally as it scales"). And, on the balance: "more teeth".
##
## The general rules every place lives by (the numbers are data: `trouble` in
## data/config/trouble.json):
##
##  - **What a place is known to hold** (`known`): the goods it could lose (its stores and its
##    people's packs: `Prosperity.of(...).goods`), as word of them spreads: a running average
##    over `known_days`. A band paid off spreads word that the place pays (`paid_known`); a band
##    beaten off spreads word that it fights (`feared`).
##  - **How often trouble comes**: the place's own storyteller budget (story.gd) accrues daily by
##    `accrual`: a base, + the square root of what it's known to hold (in thousands), x a little
##    more for every doubling of its people, / (1 + what its walls and towers deter), + the
##    world's age. No caps that a growing world outruns.
##  - **How big a band**: `band_size`: the place's fighters (Threat.strength, which counts a
##    caster's bolt now) x a share that grows with goods per head (greed), never fewer than
##    `band.least`.
##  - **Who answers**: the place's decider (`decider`): its head, whoever has lived there longest (the
##    head can be overthrown by one far better thought of). The player answers a
##    petition only when they are that; anyone else answers by their nature, the odds, the cost
##    and their grudges (`choose`), with the player's very options and consequences.
##  - **How a clash goes where nobody sees it** (a band's raid on a village away from the
##    player, every raid in a skip): `clash`, by the same numbers: fighters awake (guards on
##    watch at full, the rest roused from sleep, or forewarned), walls, wards, the decider
##    leading, help from neighbours who were asked. A clash in front of the player is the
##    combat simulation's own.
##  - **Guards on watch** (`hour`): a place that knows a band is near keeps a watch at night:
##    its best fighters in turn, awake by the stores (AI goal `keep_watch`; away from the player
##    they count as awake). Anyone of the place awake there turns a thief back (Raids).
##  - **Stout stores** (`kept_share`): a store's `security` keeps part of what's in it from a
##    raider in a hurry.
##
## State: the place entity's `ai.story` (story.gd's, per place; whole numbers): `known`,
## `watch` (time), `asked` (time: help sent for). Entities: `ai.watch` (until) on a guard.
## Marks other systems can read: the place entity's `ai.trouble` {k, t, until, n, band} while a
## band is camped against it or a raid is under way ("a village under attack": sight050's
## asking machinery reads it).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")

const NONE := {}
const RAIDER_WORTH := 1.1   # a stranger with a club and a cloak, in fighters (Threat.fighter)


static func cfg(defs) -> Dictionary:
	return defs.config.trouble


static func place_entity(world, place: String):
	return world.entities.get(int(world.place_ids.get(place, -1)))


# --- what a place has, and can put up ----------------------------------------------------------

## What could be carried off from a place (its stores and its people's packs).
static func goods(world, defs, place: String) -> float:
	return float(Prosperity.of(world, defs, place).get("goods", 0.0))


## Its people of fighting age (Threat.fighter > 0), best first (ties by id).
static func fighters(world, defs, place: String) -> Array:
	var out := []
	for m in Places.members(world, place):
		var f: float = Threat.fighter(world, defs, m)
		if f > 0.0:
			out.append([f, m])
	out.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1].id < b[1].id)
	return out


## What the walls at home add to its fighters (sum of `defence` effects, to `wall_most`).
static func walls(world, defs, place: String) -> float:
	return minf(float(cfg(defs).clash.wall_most), _effects(world, defs, place, "defence") + _ditch(world, defs, place))


## 1.6: ...and a ditch before them, never more than half of what they add (nothing with no walls behind it).
static func _ditch(world, defs, place: String) -> float:
	return minf(0.5 * _effects(world, defs, place, "defence"), _effects(world, defs, place, "trench"))


## What keeps trouble off before it starts (towers, walls).
static func deterrence(world, defs, place: String) -> float:
	return _effects(world, defs, place, "deter")


static func _effects(world, defs, place: String, key: String) -> float:
	var B = Lazy.l("res://sim/systems/buildings.gd")
	var t := 0.0
	for s in B.at_home(world, defs, Places.area(world, place), key):
		t += B.effect(defs, s.type, key)
	return t


## Known goods, updated once a day (Story.day): a running average of what it holds.
static func note_day(world, defs, place: String, s: Dictionary) -> void:
	var g := goods(world, defs, place)
	Lazy.l("res://sim/systems/culture.gd").note_wealth(world, place, float(Prosperity.of(world, defs, place).wealth))   # 0.78: the draw's wealth, from the same hour's reading
	if not s.has("known"):
		s["known"] = roundi(g)   # (a place that has been rich for years is known to be)
		return
	var k := float(s.known)
	s["known"] = maxi(0, roundi(k + (g - k) / float(cfg(defs).known_days)))


## Points a day of trouble for a place (see the header).
static func accrual(world, defs, place: String, s: Dictionary) -> float:
	var b: Dictionary = cfg(defs).budget
	var n: int = Places.members(world, place).size()
	var k := maxf(0.0, float(s.get("known", 0)))
	var a := (float(b.base) + float(b.per_sqrt_thousand) * sqrt(k / 1000.0)) * (1.0 + float(b.people) * log(1.0 + n))
	a /= 1.0 + deterrence(world, defs, place)
	var years := float(Clock.day(world.time)) / float(Clock.year_days(defs.config.calendar))
	return a + minf(float(b.years_most), float(b.per_year) * years)


## How many come in a band against a place: its fighters x a share that grows with its
## goods per head, at least `band.least`.
static func band_size(world, defs, place: String) -> int:
	var bc: Dictionary = cfg(defs).band
	var f := Threat.strength(world, defs, place)
	var n: int = maxi(1, Places.members(world, place).size())
	var g := goods(world, defs, place) / float(n) / float(bc.greed_per_head)
	var share := clampf(float(bc.share) + float(bc.greed) * log(1.0 + g), 0.0, float(bc.share_most))
	return clampi(ceili(f * share / RAIDER_WORTH), int(bc.least), int(bc.most))


## What a band asks: a share of what the place's stores hold (what could be handed over: no
## seed, nothing worthless), at least `demand_least`.
static func demand(world, defs, place: String) -> int:
	return maxi(int(cfg(defs).demand_least), roundi(store_goods(world, defs, place) * float(cfg(defs).demand_share)))


## The worth in a place's stores that could be handed over (Story.goods_for's rule).
static func store_goods(world, defs, place: String) -> float:
	var t := 0.0
	for st in Places.stores(world, defs, Places.area(world, place)):
		for sk in st.storage:
			var item := String(sk.item)
			if "seed" in defs.get_def("items", item).get("tags", []) or item.ends_with("_seed"):
				continue
			var w := Prosperity.worth(defs, item)
			if w >= 1.0:
				t += w * int(sk.qty)
	return t


## Whether raiders against this place carry spears too: its own fighters are, on average,
## better armed than a club.
static func spears_against(world, defs, place: String) -> bool:
	var fs := fighters(world, defs, place)
	if fs.is_empty():
		return false
	var t := 0.0
	for p in fs:
		t += float(p[0])
	return t / fs.size() >= float(cfg(defs).band.spears_from)


## 0.64 (trouble that keeps pace): what a band sent against this place brings of magic. Where its
## people throw bolts or ward, one of the band knows magic and a bolt ("bolt"); where one of them
## can unweave, that one can too ("unweave"). No draw: the place's people decide it.
static func casters_against(world, defs, place: String) -> Dictionary:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var out := {}
	for p in fighters(world, defs, place):
		var e = p[1]
		if not Magic.best_bolt(defs, e).is_empty() or Magic.spell_with(defs, e, "ward") != "":
			out["bolt"] = true
		if Magic.spell_with(defs, e, "unweave") != "":
			out["unweave"] = true
	return out


# --- who answers -----------------------------------------------------------------------------

## The place's decider, its head: whoever founded it (or settled it empty) while they live
## there, else whoever has called it home longest among its grown people
## (by their home bond: the earliest, and of two the same day the first made), kept on the place
## entity (`ai.head`) while they live there; unless another's standing among them (their mean
## regard: Groups.standing) is `decide.overthrow` above the head's while the head's is below 0:
## then that one is (event `new_head`). Null if nobody lives there.
## 1.0 (designer: "Temporary leadership should be able to make decisions but not adjust things like
## covenants or whether guests can stay in huts. Decisions, not settings"): the head away with a
## band whom `e` stands in for at `place`, or null when `e` decides there in their own right (or
## doesn't decide at all). A stand-in decides (a fight, a welcome, a foray) but changes no setting:
## the covenant (Covenant), who may stay, eat, or draw water (Hospitality), what the village says
## it is about (Bent.declare), nor tilts its bent while the head is out.
static func away_head(world, defs, place: String, e):
	if e == null or not world.place_ids.has(place):
		return null
	var lh = land_away_head(world, place)   # 1.2 (head_kept_away): the head away on another land, someone standing in
	if lh != null and decider(world, defs, place) == e:
		return lh
	var pe = place_entity(world, place)
	if pe == null or not pe.ai.has("stand_in") or decider(world, defs, place) != e:
		return null
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	if Trip.stand_in_of(world, pe) != e:
		return null
	return world.entities.get(int(pe.ai.stand_in.get("by", -1)))


## The words for a stand-in asked to change a setting ("" when `e` may).
static func setting_refusal(world, defs, place: String, e, what: String) -> String:
	var h = away_head(world, defs, place, e)
	if h == null:
		return ""
	return "%s waits for %s to come back: %s standing in." % [what, h.name, "you're only" if e.id == world.pc else "%s is only" % e.name]


## 1.2 (head_kept_away; the designer's world: "the catch-up on coming back handed Isolation to Mabel (the
## longest settled), who sent a war party and died, and Hulda kept it"): the place's head when they are
## away on another land (Atlas.is_stub: not dead, their home bond kept), else null. While they are,
## the longest settled stands in (decider), changing no setting and sending no war party (away_head,
## Forays.weigh), and the head is theirs again the moment they come back: `ai.head` is never written.
static func land_away_head(world, place: String):
	if String(world.cell) == "":
		return null
	var pe = place_entity(world, place)
	if pe == null:
		return null
	var h = world.entities.get(int(pe.ai.get("head", -1)))
	if h == null or h.alive or not Lazy.l("res://sim/systems/atlas.gd").is_stub(h) or Places.home_id(world, h) != place:
		return null
	return h


static func decider(world, defs, place: String, _depth := 0):
	var spe = place_entity(world, place)
	if spe != null and _depth < 4 and spe.ai.has("cw") and String(spe.ai.cw.get("of", "")) != "":   # 0.78: a quarter is led by the head of the village that took it in (systems/culture.gd)
		return decider(world, defs, String(spe.ai.cw.of), _depth + 1)
	if spe != null and spe.ai.has("stand_in"):   # 0.67: the head out with a band left someone in charge (systems/trip.gd)
		var si = Lazy.l("res://sim/systems/trip.gd").stand_in_of(world, spe)
		if si != null:
			return si
	var people: Array = Places.members(world, place).filter(func(m): return m.kind == "person" and m.alive and not m.ai.has("undead") and not m.ai.has("trader"))
	if people.is_empty():
		return null
	var grown: Array = people.filter(func(m): return _grown(world, defs, m))
	if grown.is_empty():
		grown = people
	var pe = place_entity(world, place)
	var head = world.entities.get(int(pe.ai.get("head", -1))) if pe != null else null
	if head != null and not head.alive and land_away_head(world, place) == head:   # 1.2 (head_kept_away): away on another land, not dead: the longest settled stands in
		return _longest(world, place, grown, null)
	if head == null or not head in people:   # (a head stays head while they live there; a founder heads it at any age)
		var dead = head if head != null and not head.alive else null
		head = _founder(world, place, pe)
		if head != null and head in people:
			pe.ai["head"] = head.id
			return head
		head = _longest(world, place, grown, null)
		# 0.94 (designer): a head who dies with the player next in line asks the player first (the
		# headship card); meanwhile the next after them stands in. An NPC successor takes it at once.
		if dead != null and pe != null and head.id == world.pc and not world.skipping:
			var others := grown.filter(func(m): return m.id != world.pc)
			var standin = _longest(world, place, others, null) if not others.is_empty() else null
			if standin != null:
				pe.ai["head"] = standin.id
				pe.ai["head_wait"] = 1
				_hold_headship(world, defs, standin, place, "died", dead)
				return standin
		if pe != null:
			pe.ai["head"] = head.id
			pe.ai.erase("head_wait")
		return head
	if grown.size() > 2:
		var Groups = Lazy.l("res://sim/systems/groups.gd")
		var hs: float = Groups.standing(world, head.id, grown)
		if hs < 0.0:
			var rival = null
			var best_s := hs + float(cfg(defs).decide.overthrow)
			for m in grown:
				var ms: float = Groups.standing(world, m.id, grown)
				if m != head and ms > best_s:
					best_s = ms
					rival = m
			if rival != null:
				world.record("new_head", [rival.id, head.id], {"place": place}, _mine(world, place))
				pe.ai["head"] = rival.id
				return rival
	return head


# --- 0.85: stepping down -----------------------------------------------------------------------------
# The designer: "make sure there's a way for village leaders to relinquish their position voluntarily".
# The player as head: Realm → "Step down as head" (the command `step_down`). Anyone else: rarely, by
# how they stand (`step_down_why`): old, failing, the village's draw falling away under them, or a
# housemate thought clearly better of. A cheap daily chance (a hash, no world.rng), from Covenant.day,
# which already asks each village's head once a day. The new head is chosen the usual way among the
# rest: the grown, by their standing with the others (`successor`), never the one stepping down.

const STEP_DOWN_CHANCE := 0.01   # a day, for a head with a reason: about once in a hundred days
const STEP_DOWN_BETTER := 15.0   # a housemate's standing past the head's by this much
const STEP_DOWN_FALLING := 0.8   # the village's draw today under this share of its running figure
static var heads_stay := false   # (checks only: a scenario that sets its heads holds them in place)


## Who would head `place` if `head` stood down: the grown (else everyone) of it but them, by standing.
## 0.93: `but`, one more passed over (the player, who let someone else take it).
static func successor(world, defs, place: String, head, but = null):
	var people: Array = Places.members(world, place).filter(func(m): return m.kind == "person" and m.alive and m != head and m != but and not m.ai.has("undead") and not m.ai.has("trader"))
	var grown := people.filter(func(m): return _grown(world, defs, m))
	if grown.is_empty():
		grown = people
	if grown.is_empty():
		return null
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var best = null
	var best_s := -INF
	for m in grown:
		var sc: float = Groups.standing(world, m.id, grown)
		if best == null or sc > best_s + 0.0000001:
			best = m
			best_s = sc
	return best


## Why `e` can't step down as head of their village now ("" if they can).
static func step_down_refusal(world, defs, e) -> String:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return "You'd need a village to head."
	var pe = place_entity(world, home)
	if pe != null and pe.ai.has("cw") and String(pe.ai.cw.get("of", "")) != "":
		return "%s is led by the head of the village that took it in." % Places.mid(world, home)
	if pe != null and pe.ai.has("stand_in"):
		return "Not while you're away with a band and someone stands in for you."
	if decider(world, defs, home) != e:
		return "You don't head %s." % Places.mid(world, home)
	if successor(world, defs, home, e) == null:
		return "There's nobody else at %s to take it on." % Places.mid(world, home)
	return ""


## `e` stands down as head; the village chooses again. Records `stepped_down` [e, new] {place, why}.
static func step_down(world, defs, e, why := "chose") -> String:
	var no := step_down_refusal(world, defs, e)
	if no != "":
		return no
	var home := Places.home_id(world, e)
	var nxt = successor(world, defs, home, e)
	if nxt.id == world.pc and e.id != world.pc:   # 0.93: the player is asked first (the headship card)
		_hold_headship(world, defs, e, home, why)
		return ""
	place_entity(world, home).ai["head"] = nxt.id
	world.record("stepped_down", [e.id, nxt.id], {"place": home, "why": why}, true)
	return ""


# --- 0.93: the headship card ------------------------------------------------------------------------
# The designer: an NPC head stepping down whose successor would be the player doesn't make them head:
# they are asked first, by a petition (kind "headship", Petitions' sheet at the top of Talk): "Caerwyn
# would hand you the headship of Ithevael", Take it or Let someone else; leaving it unanswered lets
# someone else. Let go, the next by standing heads it (`successor`, the player passed over). The old
# head heads it while the answer waits. Only the player is asked: an NPC successor just takes it, as
# join-or-stay asks only the player. Held on the player's `ai.head_ask` {p, h, why} while another
# petition waits (asked from Petitions.hour once the slot is free, as Strike Out's join is). Ties and
# cost: Petitions (the ask, the lapse, the sheet), the step-down's successor; nothing a tick.

const HEAD_ASK := "head_ask"


## The grown (`among`) longest settled at `place` (the decider's rule when no founder heads it).
static func _longest(world, place: String, among: Array, _none):
	var best: Array = []
	for m in among:
		var k := _settled(world, m, place)
		if best.is_empty() or k[0] < best[0] or (k[0] == best[0] and k[1] < best[1]):
			best = [k[0], k[1], m]
	return best[2] if not best.is_empty() else null


static func _hold_headship(world, defs, head, place: String, why: String, dead = null) -> void:
	var pc = world.pc_entity()
	if pc == null:
		return
	var waiting: Dictionary = pc.ai.get("petition", {})
	if owns_headship(String(waiting.get("kind", ""))) and String(waiting.get("place", "")) == place:
		return   # (already asked: the answer waits)
	pc.ai[HEAD_ASK] = {"p": place, "h": int(head.id), "why": why}
	if dead != null:
		pc.ai[HEAD_ASK]["d"] = int(dead.id)
	ask_headship(world, defs)


## The headship petition, when one waits to be asked and nothing else is being asked.
static func ask_headship(world, defs) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.ai.has(HEAD_ASK):
		return
	var j: Dictionary = pc.ai[HEAD_ASK]
	var Petitions = Lazy.l("res://sim/systems/petitions.gd")
	var p := {"kind": "headship", "place": String(j.get("p", "")), "from": int(j.get("h", -1)), "why": String(j.get("why", ""))}
	if j.has("d"):
		var dd = world.entities.get(int(j.d))
		p["dead"] = int(j.d)
		p["dnm"] = String(dd.name) if dd != null else "The head"
	if not pc.alive or headship_stale(world, defs, p) != "":
		pc.ai.erase(HEAD_ASK)
		return
	if world.skipping or not Petitions.pending(world).is_empty():
		return   # (asked once the player's hands are free)
	pc.ai.erase(HEAD_ASK)
	var h = world.entities.get(int(j.get("h", -1)))
	p["nm"] = String(h.name) if h != null else "Someone"
	p["far_name"] = Places.label(world, String(p.place))
	Petitions.arrive(world, defs, p)


static func owns_headship(kind: String) -> bool:
	return kind == "headship"


## The ask gone stale ("" while it stands): the head no longer heads it, or the player no longer lives there.
static func headship_stale(world, defs, p: Dictionary) -> String:
	var place := String(p.get("place", ""))
	if not world.place_ids.has(place):
		return "%s is no more." % String(p.get("far_name", "The village"))
	var pc = world.pc_entity()
	if pc == null or Places.home_id(world, pc) != place:
		return "You no longer live there."
	var h = world.entities.get(int(p.get("from", -1)))
	if h == null or not h.alive or decider(world, defs, place) != h:
		return "%s no longer heads it." % (String(h.name) if h != null else "They")
	return ""


static func headship_options(world, defs, p: Dictionary) -> Array:
	var place := String(p.get("place", ""))
	var ok: bool = headship_stale(world, defs, p) == ""
	var h = world.entities.get(int(p.get("from", -1)))
	var other = successor(world, defs, place, h, world.pc_entity()) if ok else null
	return [{"id": "take", "label": "Take it", "can": ok,
			"sub": "You head %s: its choices are yours to make." % Places.label(world, place)},
			{"id": "other", "label": "Let someone else", "can": true,
			"sub": ("%s heads it." % _other_name(other, h, p)) if (other != null or p.has("dead")) else "%s goes on heading it, for want of anyone else." % (String(h.name) if h != null else "the head")}]


static func _other_name(other, h, p: Dictionary) -> String:
	if p.has("dead") and h != null:
		return String(h.name)   # (a death: the one standing in is next in line, and keeps it)
	return String(other.name) if other != null else "Someone"


static func headship_words(world, _defs, p: Dictionary) -> String:
	var where := String(p.get("far_name", Places.label(world, String(p.get("place", "")))))
	if p.has("dead"):
		return "%s is dead, and the headship of %s falls to you. %s stands in until you say." % [String(p.get("dnm", "The head")), where, String(p.get("nm", "Someone"))]
	return "%s would hand you the headship of %s." % [String(p.get("nm", "Someone")), where]


static func headship_lapse_words(_p: Dictionary) -> String:
	return "Leave it unanswered and someone else takes it."


## Take it: the player heads the place; anything else (Let someone else, a lapse): the next by
## standing does, the player passed over (no one else: the old head stays on).
static func headship_answered(world, defs, p: Dictionary, choice: String) -> void:
	if headship_stale(world, defs, p) != "":
		return
	var place := String(p.get("place", ""))
	var h = world.entities.get(int(p.get("from", -1)))
	var pc = world.pc_entity()
	if p.has("dead"):   # 0.94: a head's death: take it, or the one standing in keeps it
		var who = pc if choice == "take" else h
		var spe = place_entity(world, place)
		spe.ai["head"] = who.id
		spe.ai.erase("head_wait")
		world.record("new_head", [who.id, int(p.dead)], {"place": place, "asked": 1, "died": 1}, true)
		return
	var nxt = pc if choice == "take" else successor(world, defs, place, h, pc)
	if nxt == null:
		return
	place_entity(world, place).ai["head"] = nxt.id
	world.record("stepped_down", [h.id, nxt.id], {"place": place, "why": String(p.get("why", "chose")), "asked": 1}, true)


## Why an NPC head might stand down today ("" for no reason): old, failing, hard times, or a better.
static func step_down_why(world, defs, place: String, head) -> String:
	var oa: Array = defs.config.chronicle.get("old_age", [60, 95])
	var years := float(world.time - int(head.born)) / float(Clock.year_seconds(defs.config.calendar))
	if years >= float(oa[0]):
		return "old"
	if Needs.capacity(defs, head) < 0.6 or not head.injuries.filter(func(i): return not bool(i.get("treated", false))).is_empty() and Needs.capacity(defs, head) < 0.8:
		return "frail"
	var Culture = Lazy.l("res://sim/systems/culture.gd")
	var cs: Dictionary = Culture.state(world, place)
	if int(cs.get("w", 0)) > 0 and float(cs.get("d", 0)) < STEP_DOWN_FALLING * float(cs.get("w", 0)):
		return "losing"
	var people: Array = Places.members(world, place).filter(func(m): return m.kind == "person" and m.alive and _grown(world, defs, m))
	if people.size() > 2:
		var Groups = Lazy.l("res://sim/systems/groups.gd")
		var hs: float = Groups.standing(world, head.id, people)
		var nxt = successor(world, defs, place, head)
		if nxt != null and Groups.standing(world, nxt.id, people) > hs + STEP_DOWN_BETTER:
			return "better"
	return ""


## Once a day for each village's NPC head (Covenant.day): rarely, with a reason, they stand down.
static func maybe_step_down(world, defs, place: String, head) -> bool:
	if head == null or head.id == world.pc or heads_stay:
		return false
	if absi(hash([int(world.world_seed), place, Clock.day(world.time), "sd"])) % 10000 >= roundi(STEP_DOWN_CHANCE * 10000.0):
		return false   # (the reason is looked for only on the rare day: the cost stays a hash a village a day)
	var why := step_down_why(world, defs, place, head)
	if why == "":
		return false
	return step_down(world, defs, head, why) == ""


## Whoever founded the place (the `founded` event: the player's homestead) or last settled it
## empty (`settled {empty}`), if alive; else null. Looked up only when a head is chosen.
## 0.72.1 (speed: the log's 21,000 events read from the end, 100+ ms, the first time a head is
## chosen after a load): the last such event of each place, kept up as the log grows (a log
## rewritten, World.purge_events or a load, is a new array: read again from its start). Who, kept
## with the index: Fights._insert puts a fight's record in among the log, shifting what follows
## (in order: so the later of the two is still the later).
static func _founder(world, place: String, pe):
	if pe == null:
		return null
	if not is_same(_found_log, world.events) or _found_n > world.events.size():
		_found_log = world.events
		_found_n = 0
		_found_by = {}
		_settled_at = {}
	for i in range(_found_n, world.events.size()):
		var ev: Dictionary = world.events[i]
		var k := String(ev.kind)
		if k == "founded" and ev.who.size() > 1:
			_found_by[int(ev.who[1])] = [i, int(ev.who[0])]
		elif k == "settled" and bool(ev.data.get("empty", false)) and not ev.who.is_empty():
			_settled_at[String(ev.data.get("place", ""))] = [i, int(ev.who[0])]
	_found_n = world.events.size()
	var a: Array = _found_by.get(int(pe.id), NO_FOUNDER)
	var b: Array = _settled_at.get(place, NO_FOUNDER)
	var last: Array = a if a[0] > b[0] else b
	if last[0] < 0:
		return null
	var f = world.entities.get(last[1])
	return f if f != null and f.alive else null

const NO_FOUNDER := [-1, -1]

static var _found_log = null
static var _found_n := 0
static var _found_by := {}     # place entity id -> [the index of its last `founded`, who founded it]
static var _settled_at := {}   # place id -> [the index of its last `settled {empty}`, who settled it]


## When `e` settled at the place: [since, bond id] of their home bond there.
static func _settled(world, e, place: String) -> Array:
	var pid: int = int(world.place_ids.get(place, -1))
	for b in Social.bonds_of(world, e.id, "home"):
		if int(b.b) == pid:
			return [int(b.get("since", 0)), int(b.get("id", 0))]
	return [world.time, 1 << 30]


static func _grown(world, defs, m) -> bool:
	var years := float(world.time - int(m.born)) / float(Clock.year_seconds(defs.config.calendar))
	return years >= float(defs.config.chronicle.get("come_of_age_years", 18))


## Years `e` has called the place home (from their home bond).
static func years_at(world, defs, e, place: String) -> float:
	var pid: int = int(world.place_ids.get(place, -1))
	for b in Social.bonds_of(world, e.id, "home"):
		if int(b.b) == pid:
			return float(world.time - int(b.get("since", world.time))) / float(Clock.year_seconds(defs.config.calendar))
	return 0.0


## Whether the player answers for this place.
static func player_decides(world, defs, place: String) -> bool:
	var d = decider(world, defs, place)
	return d != null and d.id == world.pc


## What an NPC decider answers a petition with: the same options the player would have
## (Petitions.options), weighed by the odds, the cost, their nature and their grudges. One
## draw on world.rng (the noise), only when there's a choice to make.
static func choose(world, defs, place: String, p: Dictionary, who) -> String:
	var Petitions = Lazy.l("res://sim/systems/petitions.gd")
	var opts: Array = Petitions.options(world, defs, p)
	var can := {}
	for o in opts:
		if bool(o.can):
			can[String(o.id)] = true
	if can.is_empty():
		return "lapse"
	var d: Dictionary = cfg(defs).decide
	var nature := 0.0
	if who != null:
		var Traits = Lazy.l("res://sim/systems/traits.gd")
		for t in ["bold", "timid", "caring", "ambitious"]:
			if Traits.has(defs, who, t):
				nature += float(d.get(t, 0.0))
		if Lazy.l("res://sim/systems/trip.gd").stands_in(world, place, who):
			nature *= Lazy.l("res://sim/systems/trip.gd").STAND_IN_NATURE   # 0.67: minding it for another, they lean on their own nature
	var noise: float = (world.rng.randf() * 2.0 - 1.0) * float(d.noise)
	var kind := String(p.kind)
	match kind:
		"greedy", "pursuers", "revenge":
			var band := float(p.get("str", float(p.get("n", 2)) * RAIDER_WORTH))   # 0.77: a band of the map's at its own strength
			var odds := night_strength(world, defs, place, true) / maxf(0.5, band)
			var cost := float(p.get("want", 0)) / maxf(1.0, store_goods(world, defs, place))
			var grudge := float(d.grudge) if kind == "revenge" or int(p.get("foe", -1)) >= 0 else 0.0
			var fight := float(d.odds) * log(maxf(0.05, odds)) + nature + float(d.cost) * (cost - float(d.cost_at)) + grudge + noise
			if p.has("rb"):
				fight -= Lazy.l("res://sim/systems/bands.gd").sway(world, defs, p, who)   # 0.77: regard of its leader, the leader's renown
			if can.has("hand_over"):
				var f = world.entities.get(int(p.get("fid", -1)))
				var kin: bool = f != null and who != null and (not Social.bonds_between(world, who.id, f.id, "partner").is_empty() or not Social.bonds_between(world, who.id, f.id, "parent").is_empty())
				if f != null and who != null and not kin and (Social.opinion(world, who.id, f.id) < -10.0 or fight < -0.5):
					return "hand_over"
			if fight > 0.0 or not can.has("pay"):
				return "refuse"
			return "pay"
		"tribute":
			# (the men sent for refused dues would be a band of the usual size; and dues are the price
			# of being let be: `decide.tribute` leans toward paying them)
			var cost := float(p.get("want", 0)) / maxf(1.0, store_goods(world, defs, place))
			var odds := night_strength(world, defs, place, true) / maxf(0.5, float(band_size(world, defs, place)) * RAIDER_WORTH)
			var refuse := float(d.odds) * log(maxf(0.05, odds)) * 0.5 + nature + float(d.cost) * (cost - float(d.cost_at)) + float(d.get("tribute", 0.0)) + noise
			return "refuse" if refuse > 0.0 or not can.has("pay") else "pay"
		"plea":
			var fd: float = float(Places.food_days(world, defs, place, Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)).days)
			var give := (fd - 25.0) / 10.0 - nature * 0.5 + noise   # (from plenty only: a month a head and more)
			if who != null and Lazy.l("res://sim/systems/traits.gd").has(defs, who, "caring"):
				give += 0.8
			if give > 0.5 and can.has("give"):
				return "give"
			if give > -0.5 and can.has("little"):
				return "little"
			return "refuse"
		"fugitive":   # (taking someone in brings their hunters: the caring and the strong do it)
			var take := 0.5 * (nature + noise) + (0.6 if who != null and Lazy.l("res://sim/systems/traits.gd").has(defs, who, "caring") else 0.0) \
					+ 0.8 * log(maxf(0.05, night_strength(world, defs, place, true) / (float(band_size(world, defs, place)) * 0.6 * RAIDER_WORTH)))
			return "take_in" if take > 0.8 and can.has("take_in") and Places.free_bed(world, defs, Places.area(world, place)).x >= 0 else "refuse"
	return "refuse" if can.has("refuse") else String(can.keys()[0])


# --- a clash where nobody sees it ----------------------------------------------------------------

## The defenders of a place who'd be there at night: members away from the player's eyes (any
## tier but the bubble, or anyone in a skip), of fighting age. [[worth, e], ...] best first.
static func defenders(world, defs, place: String) -> Array:
	return fighters(world, defs, place).filter(func(p): return world.skipping or (p[1].tier != 1 and p[1].id != world.pc))


## What a place can put up at night: guards at full, the rest roused (or forewarned: a tower
## at home, a watch kept, word of the band), each x what a yard or butts at home that serves
## their way of fighting musters (0.53: Training.muster_mult), x walls, + wards, x the decider
## leading.
## `warned`: they know a band is coming (a demand refused).
## 0.67 (systems/strike.gd): `by_day`, a band struck in daylight: everyone of the place awake and near
## home (they keep near while it's expected), so each counts at full, as a guard does at night.
static func night_strength(world, defs, place: String, warned: bool, people = null, by_day := false) -> float:
	var c: Dictionary = cfg(defs).clash
	var ds: Array = people if people != null else fighters(world, defs, place)
	var fore: bool = warned or keeps_watch(world, place) or not Lazy.l("res://sim/systems/buildings.gd").at_home(world, defs, Places.area(world, place), "sight").is_empty()
	var t := 0.0
	var wards := 0
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var Training = Lazy.l("res://sim/systems/training.gd")
	var m: Dictionary = Training.musters(world, defs, place)   # 0.53: a training yard (melee) or butts (ranged) at home
	for p in ds:
		var e = p[1]
		var on_watch: bool = world.time < int(e.ai.get("watch", 0))
		t += float(p[0]) * (1.0 if on_watch or by_day else (float(c.forewarned) if fore else float(c.roused))) * Training.muster_mult(defs, m, e)
		if Magic.spell_with(defs, e, "ward") != "":
			wards += 1
	t += float(c.ward_armour) * minf(float(ds.size()), float(wards * int(c.ward_covers)))
	t = _with_auras(world, defs, ds, t)
	t *= 1.0 + walls(world, defs, place)
	var d = decider(world, defs, place)
	if d != null and ds.any(func(p): return p[1] == d):
		t *= 1.0 + float(c.lead)
	return t


## 0.64: the auras the defenders could hold, counted roughly: a Bulwark is `aura_armour` (an armour
## point's worth) for each it would cover (`aura_covers` a holder, to all of them); a Steadfast, or a
## Dread on the raiders, x(1 + `aura_nerve`) once each. Only one an affordable holder could raise.
static func _with_auras(world, defs, ds: Array, t: float) -> float:
	var c: Dictionary = cfg(defs).clash
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var bulwarks := 0
	var kinds := {}
	for p in ds:
		var e = p[1]
		for sp in Magic.known(e):
			var eff: Dictionary = defs.get_def("spells", sp).get("effect", NONE)
			if String(eff.get("type", "")) == "aura" and Magic.affordable(defs, e, sp):
				kinds[String(eff.aura)] = true
				if String(eff.aura) == "bulwark":
					bulwarks += 1
	if kinds.is_empty():
		return t
	t += float(c.get("aura_armour", 0.2)) * minf(float(ds.size()), float(bulwarks * int(c.get("aura_covers", 4))))
	for k in ["steadfast", "dread"]:
		if kinds.has(k):
			t *= 1.0 + float(c.get("aura_nerve", 0.06))
	return t


## Raiders against a place's stores, decided by the numbers. `raiders`: [{"worth": w, "e":
## entity or null, "nm": name}]. Defenders killed die of wounds, the hurt take an injury; the
## raiders' fallen are marked `dead` in their rows (a raider entity dies). Returns {held, x,
## def_dead: [ids], def_hurt: [ids], raid_dead: n, help: n}. `opts`: warned (they knew it was
## coming), by (who they are, for the obituaries and the record), day (0.67: struck in daylight).
static func clash(world, defs, place: String, raiders: Array, opts := {}) -> Dictionary:
	Lazy.l("res://sim/systems/training.gd").note_raided(world, place)   # 0.52: a band came against it: it wants a training yard
	var c: Dictionary = cfg(defs).clash
	var ds := defenders(world, defs, place)
	var dn := night_strength(world, defs, place, bool(opts.get("warned", false)), ds, bool(opts.get("day", false)))
	var helped := _help(world, defs, place)
	dn += float(helped.worth)
	var sent: Array = Lazy.l("res://sim/systems/defend.gd").helpers(world, defs, place)   # 0.69: fighters sent by pact, there by the stores: awake, at their worth, and they can fall
	for q in sent:
		dn += float(q[0])
	var br := 0.0
	for r in raiders:
		br += float(r.worth)
	var out := {"held": true, "x": 0.0, "def_dead": [], "def_hurt": [], "raid_dead": 0, "help": int(helped.n) + sent.size(), "sent": sent.size()}
	if br <= 0.0:
		return out
	if ds.is_empty() and int(helped.n) == 0 and sent.is_empty():
		out.held = false
		out.x = 1.0
		_record(world, place, raiders, out, opts, 0)
		return out
	var x := br / (dn + br)
	out.x = x
	out.held = world.rng.randf() < dn * dn / (dn * dn + br * br)
	var Injuries = Lazy.l("res://sim/systems/injuries.gd")
	# Losses go by the size of the fight, not of the village: each raider may cut down a defender
	# (`def_death` x their share, halved when the place holds) or wound one (`def_hurt`), the one
	# struck drawn from those standing; each raider may fall (`raid_death` x the defenders' share).
	var standing: Array = ds.map(func(q): return q[1])
	standing.append_array(sent.map(func(q): return q[1]))
	for r in raiders:
		if standing.is_empty():
			break
		var roll: float = world.rng.randf()
		var hit_dead: bool = roll < float(c.def_death) * x * (0.5 if out.held else 1.0)
		var hit_hurt: bool = not hit_dead and roll < (float(c.def_death) + float(c.def_hurt)) * x
		if not hit_dead and not hit_hurt:
			continue
		var v = standing[world.rng.randi_range(0, standing.size() - 1)]
		if hit_dead:
			standing.erase(v)
			out.def_hurt.erase(v.id)
			out.def_dead.append(v.id)
		elif not out.def_hurt.has(v.id):
			out.def_hurt.append(v.id)
	for r in raiders:
		if world.rng.randf() < float(c.raid_death) * (1.0 - x) * (1.4 if out.held else 0.6):
			r["dead"] = true
			r["by"] = "%s's defenders" % Places.mid(world, place)   # 1.2 (wounds_by): for the raider's obituary (the caller's Needs.die)
			out.raid_dead += 1
	var blows := int(c.get("blows", 0))   # 1.2 (tools_wear): the fight wears the arms of those who stood in it
	if blows > 0:
		var T = Lazy.l("res://sim/systems/tools.gd")
		for v in standing:
			T.wear_in_fight(world, defs, v, blows)
		for r in raiders:
			if r.get("e") != null and not r.get("dead", false):
				T.wear_in_fight(world, defs, r.e, blows)
	for id in out.def_hurt:
		var e = world.entities[id]
		var inj: String = Injuries.random_new(world, defs, e)
		if inj != "":
			Injuries.inflict(world, defs, e, inj)
		e.hp = mini(int(e.hp), 1)
	var by := String(opts.get("by_words", opts.get("by", "")))   # 1.2: `by_words` when the name alone reads badly ("a war party from Isolation")
	for id in out.def_dead:
		var e = world.entities[id]
		Lazy.l("res://sim/systems/combat.gd").leave_combat(world, e)
		Needs.die(world, defs, e, "wounds", by)
	_record(world, place, raiders, out, opts, ds.size() + sent.size())
	return out


static func _record(world, place: String, raiders: Array, out: Dictionary, opts: Dictionary, n_def: int) -> void:
	var who := []
	for r in raiders:
		if r.get("e") != null:
			who.append(int(r.e.id))
	world.record("clash", who, {"place": place, "raiders": raiders.size(), "defenders": n_def, "held": bool(out.held),
			"def_dead": out.def_dead.size(), "def_hurt": out.def_hurt.size(), "raid_dead": int(out.raid_dead), "help": int(out.help),
			"by": String(opts.get("by", ""))}, _mine(world, place))


static func _mine(world, place: String) -> bool:
	var pc = world.pc_entity()
	return pc != null and Places.home_id(world, pc) == place


## Help from neighbours a place sent for (`asked` within a day): each village within reach whose
## decider thinks at least `help.regard` of this place's sends a share of its fighters.
static func _help(world, defs, place: String) -> Dictionary:
	var h: Dictionary = cfg(defs).help
	var pe = place_entity(world, place)
	var s: Dictionary = pe.ai.get("story", NONE) if pe != null else NONE
	if s.is_empty() or world.time - int(s.get("asked", -(1 << 40))) > 2 * Clock.DAY:
		return {"n": 0, "worth": 0.0}
	var here: Vector2i = Places.area(world, place).get_center()
	var mine = decider(world, defs, place)
	var n := 0
	var worth := 0.0
	for p in world.map.places:
		var pid := String(p.id)
		if pid == place:
			continue
		var c: Vector2i = p.area.get_center()
		if absi(c.x - here.x) + absi(c.y - here.y) > int(h.reach):
			continue
		var d = decider(world, defs, pid)
		if d == null or d.id == world.pc:
			continue   # (the player sends themselves, or not)
		if Lazy.l("res://sim/systems/defend.gd").called_from(world, place, pid):
			continue   # 0.69: a pact partner called on sends by its answer (systems/defend.gd), not by this
		if mine != null and Social.opinion(world, d.id, mine.id) < float(h.regard):
			continue
		var fs := fighters(world, defs, pid).filter(func(q): return q[1].tier != 1)
		var k: int = floori(fs.size() * float(h.share))
		for i in k:
			worth += float(fs[i][0])
		if k > 0:
			n += k
			world.record("help_sent", [d.id], {"place": pid, "to": place, "n": k}, _mine(world, place) or _mine(world, pid))
	return {"n": n, "worth": worth}


## A place sends for help: its neighbours will come at the raid (`_help`), and the mark says
## it is under threat (`ai.trouble` on the place entity, read by whoever asks help of the player).
static func ask_help(world, defs, place: String, k: String, n: int, band := -1, hours := 48) -> void:
	var pe = place_entity(world, place)
	if pe == null:
		return
	var s: Dictionary = pe.ai.get("story", {})
	if not pe.ai.has("story"):
		pe.ai["story"] = s
	s["asked"] = world.time
	pe.ai["trouble"] = {"k": k, "t": world.time, "until": world.time + hours * Clock.HOUR, "n": n, "band": band}
	world.record("help_asked", [], {"place": place, "k": k, "n": n}, _mine(world, place))


## The mark is lifted (the band gone, the raid over).
static func all_clear(world, place: String) -> void:
	var pe = place_entity(world, place)
	if pe != null:
		pe.ai.erase("trouble")


# --- plunder -----------------------------------------------------------------------------------

## The share of a stack a store's security keeps from a raider in a hurry.
static func kept_share(defs, s: Dictionary) -> float:
	var sc: Dictionary = cfg(defs).secure
	var sec := float(defs.get_def("structures", s.type).get("properties", NONE).get("security", 0.0))
	return clampf((sec - float(sc.from)) / float(sc.span), 0.0, float(sc.most))


## Raiders carry off up to `worth` from a place's stores: food first, then coin, then other
## goods by worth, never seed; each store keeps its `kept_share`. Into `pack` (a move) or out of
## the world (null: the ledger). {item: qty}.
static func plunder(world, defs, place: String, worth: float, pack = null, e = null) -> Dictionary:
	var rows := []
	for st in Places.stores(world, defs, Places.area(world, place)):
		var keep := kept_share(defs, st)
		for sk in st.storage:
			var item := String(sk.item)
			var d: Dictionary = defs.get_def("items", item)
			if "seed" in d.get("tags", []) or item.ends_with("_seed") or int(sk.qty) <= 0:
				continue
			var w := Prosperity.worth(defs, item)
			if w <= 0.0:
				continue
			var food: bool = float(d.get("properties", NONE).get("nutrition", 0.0)) > 0.0
			var coin: bool = "coin" in d.get("tags", [])
			var can: int = int(sk.qty) - ceili(float(sk.qty) * keep)
			if can > 0:
				rows.append([0 if food else (1 if coin else 2), -w, item, st, can])
	rows.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else (a[1] < b[1] if a[1] != b[1] else (a[2] < b[2] if a[2] != b[2] else int(a[3].id) < int(b[3].id))))
	var left := worth
	var got := {}
	for r in rows:
		if left <= 0.0:
			break
		var w: float = -float(r[1])
		var n: int = mini(int(r[4]), ceili(left / w))
		if e != null:
			n = mini(n, Inventory.room_for(defs, e, String(r[2])))
		if n <= 0:
			continue
		var t := Inventory.take(r[3].storage, String(r[2]), n)
		if pack != null:
			Inventory.give(pack, String(r[2]), t)
		else:
			world.ledger_change(String(r[2]), -int(t.qty))
		got[String(r[2])] = int(got.get(String(r[2]), 0)) + int(t.qty)
		left -= int(t.qty) * w
	return got


static func worth_of(defs, got: Dictionary) -> int:
	var w := 0.0
	for item in got:
		w += Prosperity.worth(defs, item) * int(got[item])
	return roundi(w)


# --- guards on watch -----------------------------------------------------------------------------

static func keeps_watch(world, place: String) -> bool:
	var pe = place_entity(world, place)
	return pe != null and world.time < int(pe.ai.get("story", NONE).get("watch", 0))


## The place keeps a watch at night for `days` (a band near, a demand refused, foes about).
static func set_watch(world, defs, place: String, days := -1) -> void:
	var pe = place_entity(world, place)
	if pe == null:
		return
	if not pe.ai.has("story"):
		pe.ai["story"] = {}
	var d: int = days if days > 0 else int(cfg(defs).watch.days)
	pe.ai.story["watch"] = maxi(int(pe.ai.story.get("watch", 0)), world.time + d * Clock.DAY)


## How many keep the watch: `least` + one per `per_people`, to `most`.
static func watch_count(defs, people: int) -> int:
	var w: Dictionary = cfg(defs).watch
	return mini(int(w.most), int(w.least) + people / int(w.per_people))


## Once a game hour (Sim.step, live; Chronicle's day step at its night): at nightfall each
## place keeping a watch sets its guards for the night, its best fighters in turn (not the
## player: they keep watch by standing there).
static func hour(world, defs) -> void:
	var w: Dictionary = cfg(defs).watch
	if Clock.hour(world.time) == (int(w.until_hour) + 1) % 24:
		for e in world.living_people():   # the night's guards stand down (the key goes: nothing stale in the save)
			if e.ai.has("watch") and world.time >= int(e.ai.watch):
				e.ai.erase("watch")
		return
	if Clock.hour(world.time) != int(w.from_hour):
		return
	var until: int = (Clock.day(world.time) + 1) * Clock.DAY + int(w.until_hour) * Clock.HOUR
	for p in world.map.places:
		var pid := String(p.id)
		if not keeps_watch(world, pid):
			continue
		post_guards(world, defs, pid, until)


## A place's guards for a turn on watch until `until`: its best fighters in turn (the day's turn of
## the rota), not the player. 0.67 (systems/strike.gd): also by day while a band is expected.
static func post_guards(world, defs, pid: String, until: int) -> Array:
	var fs: Array = fighters(world, defs, pid).filter(func(q): return q[1].id != world.pc and not q[1].in_break and q[1].combat.is_empty())
	if fs.is_empty():
		return []
	var n: int = mini(fs.size(), watch_count(defs, Places.members(world, pid).size()))
	var off: int = Clock.day(world.time) % fs.size()
	var set := []
	for i in n:
		var e = fs[(off + i) % fs.size()][1]
		e.ai["watch"] = maxi(int(e.ai.get("watch", 0)), until)
		if e.tier == 1 and e.action != null and e.action.type == "sleep":
			e.action = null   # (roused for their turn on watch)
			e.ai["next_think"] = 0
		set.append(e.id)
	world.record("watch_kept", set, {"place": pid}, _mine(world, pid))
	return set


## Whether `e` is on watch now (AI: the `keep_watch` goal).
static func on_watch(world, e) -> bool:
	return world.time < int(e.ai.get("watch", 0))
