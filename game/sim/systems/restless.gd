extends RefCounted
## 1.6 (dead_as_they_were, dead_unfinished, and dead_game; the designer: "I was thinking dead rabbits
## and deer that the village have killed rise again and take revenge"; "game feels a bit too cosy
## atm"): who walks on a sour night, as what, and after whom. Strain keeps the land and the night's
## one roll (`Strain._restless`: nothing here adds a chance of its own); this file is what comes of it.
##
## **As they were.** One of the buried comes back with the attributes and skills they died with, and
## the sort of weapon they fought with: at bare HP where the land has only just turned, half as
## tough again where it is sick (`hp_from` + severity, x their HP in life). The weapon goes into the
## ledger as they rise and out of it as they go (nothing to loot: it goes to dust with them). Brought
## down, or laid to rest by the spell, they are down for good (`ai.laid` on the dead); gone at dawn,
## they may walk again.
##
## **Unfinished business.** Each comes for one person, settled as they rise (`_business`): whoever
## they thought worst of in life, then whoever they loved (a partner, a parent or child, or someone
## held as dear as people hold one they would pair with: `loved_from`), then the nearest. What they thought is
## noted as they die (`note`: `ai.unfinished` {hated, loved, arm}, a few ids and an item's name),
## since regard fades and what they carried is inherited. Who comes in love stands at the door till
## dawn and lifts no hand unless struck: those inside lose sleep, heart, and their feeling of safety. That
## is the warning (dead_come_in; the designer, 2026-12-31): the place remembers who has stood there (`stood`, the dead's
## ids), and while its land stays sour the same one, risen on a later night, comes in for the one they loved, as any
## of them comes. Land that has mended forgets (`mended`, from Strain's nightly turn), and they would only stand again.
##
## **The game.** Each village keeps a tally of the game it takes past what breeds back (`took`, from
## Wildlife.take: `ai.game` on the place entity, {n: {kind: hundredths}, by: {hunter: hundredths}}). A
## beast counts by how far under half its numbers the ground stands once it is taken (at
## half, the wild breeds back fastest; above it, hunting costs nothing: the tally is exactly none), and
## it sours the land there, or the hunters' own where it was nobody's, as digging does (`sours`). It fades by half in `half_days`. On a
## sour night a share of it rises (`rising`: rabbits first, deer as the land worsens, boar last), and
## what rose is off the tally. They go for those who hunted them, by how much each took.
##
## **Doors and gates** (Doors' own rules: `door` answers for the restless). A gate
## and a shut door hold for as long as the building is sound (`hold_hours` a point of its security, at
## Strength 10), less for each that pushes and the stronger they are (`push`: rabbits never break one),
## and their beating on it wakes those inside. Then they are in.
##
## **When it ends.** A life pays for a life: one that has killed whoever it came for lies down again,
## and once the night has taken one in `one_in` of the village (at least one) every one of them does.
## At dawn they all go back.
##
## **Near the player** they are there in the flesh, a minute at a time (`minute`, from Undead.tick and
## Animals._think), and Combat has their fights. **Away** (`away`: other villages, skipped years, and
## a night the player walked away from) the same dead rise from the same graves, for the same people,
## by the same routes, gates, and doors, and the same blows are struck (Combat.attack), at once.
##
## Driven by: the land's balance (Strain), hunger (the hunting), how the living treated the dead
## (opinions and bonds as they died), and the life the dead led (their skills and weapon).
## Over-optimised: overhunting brings the game back at you; every skilled enemy buried on sour ground
## is a skilled enemy again; loved ones buried on sour land come to the door, and then in at it.
## Ties and cost: Strain's nightly turn and its roll, Wildlife's numbers, Doors, Combat, Rouse, News. A
## look at each place's entity a day and an hour; a route a minute for each that walks, by night only.
## State: whole numbers on `ai` (`game`, `stood`, and `sour_night` on the place, `unfinished` and `laid` on the dead,
## `restless` on what walks). No format change.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const STRAIN := "res://sim/systems/strain.gd"
const WILDLIFE := "res://sim/systems/wildlife.gd"
const COMBAT := "res://sim/systems/combat.gd"
const DOORS := "res://sim/systems/doors.gd"
const PLACES := "res://sim/systems/places.gd"
const ANIMALS := "res://sim/systems/animals.gd"
const NONE := {}
const NO_LIST := []
const GAME := "game"              # on the place entity: the tally
const NIGHT := "sour_night"       # ...and tonight's dead: {t, owed, paid, up: [ids], doors: {structure: pushed}, open: [structures]}
const STOOD := "stood"             # on a place's entity: [ids] of its dead who have stood at the door of one they loved, since the land soured
const UNFINISHED := "unfinished"  # on one of the dead: {hated: [ids], loved: [ids], arm: item}
const LAID := "laid"              # ...and that they are down for good
const DAWN := 6
const DUSK := 20
const NOTED := 3                  # how many of the hated and of the loved are noted
const SIGHT := 10                 # tiles: whom one with nobody left to go for sees (as Undead.SIGHT)
const WAYS_TRIED := 12            # ground looked at for a way, where game rises
const ENOUGH := 6.0               # of a kind on one square, to judge by it alone
const ROUNDS := 40                # of blows, at most, in a fight nobody sees
const FALLBACK_ARMS := {"melee": "club", "ranged": "sling"}   # for the dead of before 1.6, by what they were better at


static func cfg(defs) -> Dictionary:
	return defs.config.get("balance", NONE).get("dead", NONE)


# --- noted at death --------------------------------------------------------------------------

## Needs.die, as they die: what they would come back for, and with what in hand.
static func note(world, defs, e) -> void:
	if e.kind != "person" or cfg(defs).is_empty() or e.ai.has("undead"):
		return
	e.ai[UNFINISHED] = _reckon(world, defs, e, _arm_of(defs, e))


static func _reckon(world, defs, e, arm: String) -> Dictionary:
	var c := cfg(defs)
	var Social = Lazy.l("res://sim/systems/social.gd")
	var hated := []
	var loved := []
	for o in world.living_people():
		if o.id == e.id or o.ai.has("undead"):
			continue
		var r: float = Social.opinion(world, e.id, o.id)
		if r <= float(c.hated_from):
			hated.append([r, int(o.id)])
			continue
		var close := 0
		for b in Social.bonds_between(world, e.id, o.id):
			close = maxi(close, int({"partner": 2, "parent": 1}.get(String(b.type), 0)))   # (a friend, or one of the house, is no love by that alone)
		if close > 0 or r >= float(c.loved_from):
			loved.append([-close, -r, int(o.id)])
	hated.sort()
	loved.sort()
	return {"hated": hated.slice(0, NOTED).map(func(x): return x[1]), "loved": loved.slice(0, NOTED).map(func(x): return x[2]), "arm": arm}


## The item `e` fights with: the one their way of fighting takes up, else any weapon they carry.
static func _arm_of(defs, e) -> String:
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	var first := "ranged" if String(e.stance.get("method", "melee")) == "ranged" else "melee"
	for kind in [first, "melee", "ranged"]:
		var it := String(Arms.hand(defs, e, kind).get("item", ""))
		if it != "":
			return it
	return ""


# --- the game a village takes ------------------------------------------------------------------

## The share of a kind's full numbers left where it was taken: the square's, or for a kind too thin on the
## ground to judge by one square (under ENOUGH there at its fullest: deer, and boar), the country's round it.
static func about(world, defs, kind: String, cell: int) -> float:
	var W = Lazy.l(WILDLIFE)
	var here: float = W.carry(world, defs, kind, cell)
	if here >= ENOUGH:
		return W._number(world, defs, kind, cell, here) / here
	var L = W._Land()
	var at: Vector2i = L.cell_centre(world, defs, cell)
	var size: int = L.cell_size(defs)
	var full := 0.0
	var now := 0.0
	for dy in [-size, 0, size]:
		for dx in [-size, 0, size]:
			var p: Vector2i = at + Vector2i(dx, dy)
			if not world.map.in_bounds(p):
				continue
			var q: int = L.cell_of(world, defs, p)
			var kk: float = W.carry(world, defs, kind, q)
			if kk > 0.0:
				full += kk
				now += W._number(world, defs, kind, q, kk)
	return now / full if full > 0.0 else 1.0


## Wildlife.take: `n` of a kind taken from a square by a village (`home`), `who` hunting (-1: laid
## to them already, `hunted`). Only what is taken past what breeds back counts, and sours the land.
static func took(world, defs, home: String, kind: String, cell: int, n: float, who := -1) -> void:
	var k: Dictionary = cfg(defs).get("game", NONE).get(kind, NONE)
	var S = Lazy.l(STRAIN)
	var pe = S._pe(world, home)
	if k.is_empty() or pe == null or n <= 0.0:
		return
	var past := n * clampf(1.0 - about(world, defs, kind, cell) / maxf(0.01, float(cfg(defs).breeds_from)), 0.0, 1.0)
	if past > 0.0:
		var g := _tally(pe)
		g.n[kind] = int(g.n.get(kind, 0)) + roundi(past * 100.0)
		var land: String = S.place_at(world, defs, Lazy.l(WILDLIFE)._Land().cell_centre(world, defs, cell))
		S._add(world, land if land != "" else home, past * float(k.sours))   # (hunted out of the wilds between: the hunters' own land bears it)
	if who >= 0:
		_laid_to(pe, who, n)


## A day's rounds of hunting laid on the land later (Land.draw_abstract): who worked them.
static func hunted(world, defs, home: String, pid: String, who: int, rounds: float) -> void:
	var kinds: Dictionary = Lazy.l(WILDLIFE).cfg(defs).get("kinds", NONE)
	for kind in kinds:
		if pid in kinds[kind].get("hunted_by", NO_LIST):
			var pe = Lazy.l(STRAIN)._pe(world, home)
			if pe != null:
				_laid_to(pe, who, rounds * float(kinds[kind].get("per_round", 1.0)))


static func _laid_to(pe, who: int, n: float) -> void:
	var g := _tally(pe)
	g.by[str(who)] = int(g.by.get(str(who), 0)) + roundi(n * 100.0)


static func _tally(pe) -> Dictionary:
	if not pe.ai.has(GAME):
		pe.ai[GAME] = {"n": {}, "by": {}}
	return pe.ai[GAME]


## Once a day (Strain.day's start): the tallies fade as the wild breeds back. None left, and who
## hunted is forgotten with it.
static func day(world, defs) -> void:
	var kinds: Dictionary = cfg(defs).get("game", NONE)
	var slowest := 1.0
	for kind in kinds:
		slowest = maxf(slowest, float(kinds[kind].half_days))
	for pl in world.map.places:
		var pe = Lazy.l(STRAIN)._pe(world, String(pl.id))
		if pe == null or not pe.ai.has(GAME):
			continue
		var g: Dictionary = pe.ai[GAME]
		for kind in g.n.keys():
			_fade(g.n, kind, float(kinds.get(kind, NONE).get("half_days", 1.0)))
		if g.n.is_empty():
			pe.ai.erase(GAME)
			continue
		for id in g.by.keys():
			_fade(g.by, id, slowest)


static func _fade(d: Dictionary, k, half: float) -> void:
	var left := int(floor(float(d[k]) * pow(0.5, 1.0 / half)))
	if left < 10:
		d.erase(k)
	else:
		d[k] = left


## How much of a village's tally would rise tonight, by kind: {kind: how many}, none where none would.
static func rising(world, defs, place_id: String, sev: float) -> Dictionary:
	var out := {}
	var pe = Lazy.l(STRAIN)._pe(world, place_id)
	if pe == null or not pe.ai.has(GAME):
		return out
	var kinds: Dictionary = cfg(defs).get("game", NONE)
	for kind in kinds:
		var k: Dictionary = kinds[kind]
		var n := mini(int(k.most), int(floor(float(int(pe.ai[GAME].n.get(kind, 0))) / 100.0 * float(k.share) * _past(sev, float(k.from)) + 1e-6)))
		if n > 0:
			out[kind] = n
	return out


static func _past(sev: float, from: float) -> float:
	return clampf((sev - from) / maxf(0.001, 1.0 - from), 0.0, 1.0)


## The graves (of `graves`) whose dead could walk: not one brought down or laid to rest already.
static func unquiet(world, graves: Array) -> Array:
	return graves.filter(func(g):
		var d = world.entities.get(int(g.of))
		return d == null or not d.ai.has(LAID))


## Whether anything could rise on a village's land as it is: what "the dead are restless" may be said of.
static func can_rise(world, defs, place_id: String) -> bool:
	var S = Lazy.l(STRAIN)
	var sev: float = S.severity(world, defs, place_id)
	if sev < float(S.cfg(defs).get("restless_from", 1.0)):
		return false
	if not rising(world, defs, place_id, sev).is_empty():
		return true
	var Graves = Lazy.l("res://sim/systems/graves.gd")
	for s in world.structures:
		if s.has("of") and Graves.is_grave(defs, s) and S.place_at(world, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))) == place_id \
				and not unquiet(world, [s]).is_empty():
			return true
	return false


# --- the night -----------------------------------------------------------------------------------

## The night has come up (Strain._restless rolled it): `n` of the unquiet buried rise, and `game`.
static func rise(world, defs, place_id: String, sev: float, graves: Array, n: int, game: Dictionary) -> void:
	var c := cfg(defs)
	var Places = Lazy.l(PLACES)
	var pe = Lazy.l(STRAIN)._pe(world, place_id)
	var folk: Array = Places.members(world, place_id).filter(func(o): return o.kind == "person" and o.alive and not o.ai.has("undead"))
	if pe.ai.has(NIGHT):
		_all_go(world, pe)   # (last night's, still about)
	pe.ai[NIGHT] = {"t": world.time, "owed": maxi(1, ceili(float(folk.size()) / float(c.one_in))), "paid": 0, "up": [], "doors": {}, "open": []}
	var up := []
	var left := graves.duplicate()
	for i in mini(n, left.size()):
		var g: Dictionary = left[world.rng.randi_range(0, left.size() - 1)]
		left.erase(g)
		up.append(_person(world, defs, g, place_id, sev))
	var beasts := _beasts(world, defs, place_id, sev, game, folk)
	up.append_array(beasts)
	pe.ai[NIGHT].up = up.map(func(e): return int(e.id))
	if up.is_empty():
		pe.ai.erase(NIGHT)
		return
	var tell := {"place": place_id, "n": up.size(), "dead": up.size() - beasts.size(), "why": {}}
	for e in up:
		var why := String(e.ai.restless.why)
		tell.why[why] = int(tell.why.get(why, 0)) + 1
	if not beasts.is_empty():
		tell["game"] = _count(beasts)
	if not world.skipping and _player_near(world, defs, up):
		tell["risen"] = true
		world.record("restless_dead", up.map(func(e): return e.id), tell, true)
	else:
		for e in up:
			e.tier = 2
		var out := away(world, defs, pe, up, DAWN * 60)
		_all_go(world, pe)
		for k in ["hurt", "killed", "scared"]:
			tell[k] = out[k]
		var at_home: bool = place_id == String(Places.home_id(world, world.pc_entity()))
		world.record("restless_dead", out.hurt + out.killed + out.scared, tell, at_home or not out.killed.is_empty())
	Lazy.l(STRAIN)._word_of_night(world, defs, place_id, folk, up.size())


static func _count(beasts: Array) -> Dictionary:
	var out := {}
	for b in beasts:
		out[b.animal] = int(out.get(b.animal, 0)) + 1
	return out


## Whether the player is there to see it: near where any of them rose, or whoever they came for.
static func _player_near(world, defs, up: Array) -> bool:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null:
		return false
	var r := int(defs.config.tiers.bubble_radius)
	for e in up:
		var to = world.entities.get(int(e.ai.restless.to))
		if _dist(e.pos, pc.pos) <= r or (to != null and to.pos != null and (to == pc or _dist(to.pos, pc.pos) <= r)):
			return true
	return false


static func _dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## One of the buried, as they were, beside their grave.
static func _person(world, defs, grave: Dictionary, place_id: String, sev: float):
	var c := cfg(defs)
	var dead = world.entities.get(int(grave.of))
	var g = Lazy.l("res://sim/state/entity.gd").new()
	g.id = world.new_id()
	g.kind = "person"
	g.name = ("%s, risen" % dead.name) if dead != null else "The restless dead"
	g.born = int(dead.born) if dead != null else world.time
	for n in defs.ids("needs"):
		g.needs[n] = 100.0
	var life: int = int(Lazy.l(STRAIN).RISEN_HP)
	var arm := ""
	var why := {"to": -1, "why": "near"}
	var spot := _beside(world, Vector2i(int(grave.pos[0]), int(grave.pos[1])))
	for a in ["strength", "dexterity", "willpower"]:
		g.attributes[a] = 10
	if dead != null:
		for a in dead.attributes:
			g.attributes[a] = int(dead.attributes[a])
		g.attributes["strength"] = maxi(1, int(dead.attributes.get("strength", 10)) + int(dead.wounds))   # (what killed them is healed)
		g.skills = dead.skills.duplicate()
		g.people = dead.people
		g.colour = dead.colour
		life = maxi(1, int(dead.hp_max))
		var u: Dictionary = dead.ai.get(UNFINISHED, NONE)
		if u.is_empty():   # (dead since before 1.6: by what they still think, and what they were best at)
			u = _reckon(world, defs, dead, FALLBACK_ARMS["ranged" if float(dead.skills.get("ranged", 0.0)) > float(dead.skills.get("melee", 0.0)) else "melee"])
		arm = String(u.arm)
		why = _business(world, defs, u, spot)
	if String(why.why) == "loved" and dead != null and int(dead.id) in Lazy.l(STRAIN)._pe(world, place_id).ai.get(STOOD, NO_LIST):
		why["why"] = "missed"   # (they stood there before, and nobody mended the land: tonight they come in)
	if int(why.to) < 0:
		why = {"to": _nearest(world, spot, int(c.reach)), "why": "near"}
	g.hp_max = maxi(1, roundi(float(life) * (float(c.hp_from) + sev)))
	g.hp = g.hp_max
	g.stance = {"intent": "aggressive", "method": "melee"}
	if arm != "" and defs.has("items", arm):
		Lazy.l("res://sim/systems/inventory.gd").add(g.inventory, arm, 1)
		world.ledger_change(arm, 1)
		g.stance["method"] = "ranged" if String(defs.get_def("items", arm).get("weapon", NONE).get("kind", "melee")) == "ranged" else "melee"
	g.hostile = String(why.why) != "loved"   # (who comes in love lifts no hand unless struck)
	g.ai = {"undead": {"master": -1, "since": world.time, "spell": ""},
			"restless": {"place": place_id, "grave": int(grave.id), "of": int(grave.of), "to": int(why.to), "why": String(why.why), "sv": roundi(sev * 100.0)}}
	g.persistent = true
	g.pos = spot
	g.tier = 1
	world._defs = defs
	world.add(g)
	return g


static func _beside(world, at: Vector2i) -> Vector2i:
	for off in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		if world.map.walkable(at + off) and world.structure_at(at + off) == null:
			return at + off
	return at


## Whom the dead come for: the worst-hated still living within their reach, else the best loved.
static func _business(world, defs, u: Dictionary, from: Vector2i) -> Dictionary:
	for pair in [["hated", "hated"], ["loved", "loved"]]:
		for id in u.get(pair[0], NO_LIST):
			var o = world.entities.get(int(id))
			if _there(o) and _dist(o.pos, from) <= int(cfg(defs).reach):
				return {"to": int(o.id), "why": pair[1]}
	return {"to": -1, "why": "near"}


static func _there(o) -> bool:
	return o != null and o.kind == "person" and o.alive and o.pos != null and not o.ai.has("undead")


static func _nearest(world, from: Vector2i, within: int) -> int:
	var best := -1
	var best_d := within + 1
	for o in world.living_people():
		if _there(o) and _dist(o.pos, from) < best_d:
			best_d = _dist(o.pos, from)
			best = int(o.id)
	return best


## The game that rises, out of the woods about those it comes for, and off the tally.
static func _beasts(world, defs, place_id: String, sev: float, game: Dictionary, folk: Array) -> Array:
	var out := []
	if game.is_empty():
		return out
	var c := cfg(defs)
	var pe = Lazy.l(STRAIN)._pe(world, place_id)
	var g: Dictionary = pe.ai[GAME]
	var middle: Vector2i = Lazy.l(PLACES).area(world, place_id).get_center()
	var after := {}   # who hunted them, still living and in reach: {id: how much}
	for id in g.by:
		var o = world.entities.get(int(id))
		if _there(o) and _dist(o.pos, middle) <= int(c.reach):
			after[int(id)] = float(g.by[id])
	var why := "hunter"
	if after.is_empty():
		why = "folk"
		for o in folk:
			if _there(o):
				after[int(o.id)] = 1.0
	if after.is_empty():
		return out
	var given := {}
	var from := {}
	for kind in game:
		g.n[kind] = maxi(0, int(g.n.get(kind, 0)) - int(game[kind]) * 100)
		for i in int(game[kind]):
			var to := -1   # (shared out by how much each took: the largest claim still owed)
			for id in after:
				if to < 0 or float(after[id]) / float(1 + int(given.get(id, 0))) > float(after[to]) / float(1 + int(given.get(to, 0))):
					to = id
			given[to] = int(given.get(to, 0)) + 1
			if not from.has(to):
				from[to] = _woods(world, defs, world.entities[to].pos, int(c.from_tiles))
			var spots: Array = from[to]
			if spots.is_empty():
				continue
			out.append(_beast(world, defs, String(kind), spots[(int(given[to]) - 1) % spots.size()], place_id, to, why, sev))
	return out


static func _beast(world, defs, kind: String, at: Vector2i, place_id: String, to: int, why: String, sev: float):
	var e = Lazy.l(ANIMALS).spawn_at(world, defs, kind, at)
	e.name = "Dead %s" % String(defs.get_def("animals", kind).label).to_lower()
	e.hostile = true
	e.persistent = true   # (none of the wild's own: never counted, never purged; it goes with the night)
	e.hp_max = maxi(1, roundi(float(e.hp_max) * (float(cfg(defs).hp_from) + sev)))
	e.hp = e.hp_max
	e.ai["undead"] = {"master": -1, "since": world.time, "spell": ""}
	e.ai["restless"] = {"place": place_id, "grave": -1, "of": -1, "to": to, "why": why, "sv": roundi(sev * 100.0)}
	var bonus := int(cfg(defs).game[kind].get("bonus", 0))
	if bonus != 0:
		e.ai["fierce"] = bonus
	return e


## Open ground `n` tiles or so from `at` that a way leads from, among trees if there are any: up to
## nine tiles together. The side they come from is the world's draw.
static func _woods(world, defs, at: Vector2i, n: int) -> Array:
	var ring := []
	for r in [n, n + 2, n + 4]:
		for i in range(-r, r):
			ring.append_array([at + Vector2i(i, -r), at + Vector2i(r, i), at + Vector2i(-i, r), at + Vector2i(-r, -i)])
	var start: int = world.rng.randi_range(0, ring.size() - 1)
	var best := Vector2i(-1, -1)
	var tries := 0
	for i in ring.size():
		var p: Vector2i = ring[(start + i * 7) % ring.size()]   # (seven on at a time: soon all round it; the ring's length is no multiple of seven's)
		if not world.map.in_bounds(p) or not world.map.walkable(p) or world.structure_at(p) != null:
			continue
		if best.x >= 0 and not world.map.has_tag(p, "forest"):
			continue
		tries += 1
		if tries > WAYS_TRIED:
			break
		if Lazy.l("res://sim/systems/roads.gd").stage(world.map, p, at).is_empty():
			continue
		best = p
		if world.map.has_tag(p, "forest"):
			break
	if best.x < 0:
		return []
	var out := [best]
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var p := best + Vector2i(dx, dy)
			if p != best and world.map.in_bounds(p) and world.map.walkable(p) and world.structure_at(p) == null:
				out.append(p)
	return out


# --- doors ---------------------------------------------------------------------------------------

static func night_of(world, e) -> Dictionary:
	var pe = Lazy.l(STRAIN)._pe(world, String(e.ai.restless.get("place", "")))
	return pe.ai.get(NIGHT, NONE) if pe != null else NONE


## Doors.door for the restless: shut while anyone lives there, until it gives.
static func door(world, defs, s: Dictionary, e) -> Dictionary:
	if int(s.id) in night_of(world, e).get("open", NO_LIST):
		return {"open": true, "why": "broken", "by": null}
	if Lazy.l(DOORS).household(world, defs, s) == "":
		return {"open": true, "why": "nobody", "by": null}
	return {"open": false, "why": "shut", "by": null}


## Whether a shut door stands between one of the restless and `o` (Combat: whom it can go for).
static func shut_off(world, defs, e, o) -> bool:
	if o.pos == null or e.pos == null:
		return true
	var s = world.dwelling_at(o.pos)
	return s != null and world.dwelling_at(e.pos) != s and not bool(door(world, defs, s, e).open)


## Combat's round, for one of the restless: whom it came for, before anyone about them, unless it is
## held off them by someone at arm's length who is at it. Null: fight as anyone does.
static func mark(world, defs, e, about: Array):
	var to = world.entities.get(int(e.ai.restless.get("to", -1)))
	if e.ai.restless.has("done") or String(e.ai.restless.get("why", "")) == "loved" or not _there(to) or to.tier != 1 or shut_off(world, defs, e, to) or _dist(to.pos, e.pos) > SIGHT:
		return null
	if _dist(to.pos, e.pos) > 1 and about.any(func(x): return x != to and x.pos != null and _dist(x.pos, e.pos) <= 1 and int(x.combat.get("target", -1)) == e.id):
		return null
	return to


## Whether a door shut to `o`, one of the restless, stands between it and `e`, who stays behind it:
## all but those whose stance goes out to a foe (Combat._closes). Nobody else fights, or runs, from it.
static func kept_out(world, defs, e, o) -> bool:
	return e.kind == "person" and not e.ai.has("restless") and world.dwelling_at(e.pos) != null and shut_off(world, defs, o, e) \
			and not Lazy.l(COMBAT)._closes(defs, e)


## The house `e` is in, while the dead stand at its shut door (AI.act: nobody goes out to them on an
## errand). An empty rect otherwise.
static func besieged(world, defs, e) -> Rect2i:
	var s = world.dwelling_at(e.pos) if e.pos != null else null
	if s == null:
		return Rect2i()
	for pl in world.map.places:
		var pe = Lazy.l(STRAIN)._pe(world, String(pl.id))
		if pe != null and pe.ai.has(NIGHT) and pe.ai[NIGHT].doors.has(str(int(s.id))) and not int(s.id) in pe.ai[NIGHT].open:
			return Lazy.l(DOORS).rect(defs, s)
	return Rect2i()


## How hard one pushes at a door, against a Strength of 10 on land just turned: by the square of its
## Strength (a boar is a ram; rabbits only scratch), and how sour the land is.
static func push(defs, e) -> float:
	var st := float(int(e.attributes.get("strength", 10)))
	return st * st / 100.0 * (float(cfg(defs).hp_from) + float(int(e.ai.restless.get("sv", 50))) / 100.0)


## The hours a door holds against a push of 1.
static func holds(defs, s: Dictionary) -> float:
	return float(cfg(defs).hold_hours) * maxf(1.0, float(defs.get_def("structures", String(s.type)).get("properties", NONE).get("security", 0.0)))


## `e` has stood by the one it loved: the next time, it comes in.
static func _stood(world, e) -> void:
	var pe = Lazy.l(STRAIN)._pe(world, String(e.ai.restless.place))
	var of := int(e.ai.restless.get("of", -1))
	if pe == null or of < 0 or of in pe.ai.get(STOOD, NO_LIST):
		return
	var list: Array = pe.ai.get(STOOD, [])
	list.append(of)
	pe.ai[STOOD] = list


## The land of a place no longer raises anybody (Strain's night): who stood at whose door is forgotten.
static func mended(pe) -> void:
	pe.ai.erase(STOOD)


## A night spent with one of them at the door: sleep, heart, and safety lost.
static func _scare(world, defs, o, loved: String) -> void:
	var c := cfg(defs)
	for need in ["rest", "safety"]:
		if o.needs.has(need):
			o.needs[need] = maxf(0.0, float(o.needs[need]) - float(c.scare))
	Lazy.l("res://sim/systems/social.gd").add_moodlet(world, o, float(c.scare_mood), 24.0, "%s stood at the door" % loved if loved != "" else "the dead were at the door")


static func _name_of(world, e) -> String:
	var d = world.entities.get(int(e.ai.restless.get("of", -1)))
	return String(d.name) if d != null else ""


# --- near the player: the minute --------------------------------------------------------------------

## A minute of one that walks near the player (Undead.tick, Animals._think; Animals.begin_moves is on).
static func minute(world, defs, e, tiles := 1) -> void:
	var r: Dictionary = e.ai.restless
	if r.has("done") or e.pos == null or not e.combat.is_empty():
		return
	var to = world.entities.get(int(r.get("to", -1)))
	if not _there(to):
		if String(r.get("why", "")) == "loved":
			r["done"] = 1
			return
		to = world.entities.get(_nearest(world, e.pos, SIGHT))
		if to == null:
			Lazy.l(ANIMALS)._wander(world, e, 1)
			return
		r["to"] = int(to.id)
		r["why"] = "near"
	var s = world.dwelling_at(to.pos)
	var loved: bool = String(r.get("why", "")) == "loved"
	if s != null and (loved or shut_off(world, defs, e, to)):
		if not _to_door(world, defs, e, s, tiles):
			return
		_at_door(world, defs, e, s, loved)
	elif loved:
		if _dist(e.pos, to.pos) > 2:
			_step(world, defs, e, to.pos, tiles)
		else:
			_stood(world, e)
	elif _dist(e.pos, to.pos) <= 1:
		Lazy.l(COMBAT).engage(world, defs, e, to)
	else:
		_step(world, defs, e, to.pos, tiles)


## Along the way to `to`, as far as a gate or a wall lets it.
static func _step(world, defs, e, to: Vector2i, tiles: int) -> void:
	var D = Lazy.l(DOORS)
	var path: Array = D.route(world, defs, e, e.pos, to)
	if not path.is_empty() and world.gate_at(path[0]) != null and String(e.ai.restless.why) != "loved" and D.wall_refusal(world, defs, e, e.pos, path[0]) != "":
		_beat(world, defs, e, world.gate_at(path[0]))
		return
	for i in mini(tiles, path.size()):
		if D.step_refusal(world, defs, e, e.pos, path[i]) != "":
			return
		Lazy.l(ANIMALS).go(e, path[i])


## To the outside of a dwelling: true once there.
static func _to_door(world, defs, e, s: Dictionary, tiles: int) -> bool:
	var rect: Rect2i = Lazy.l(DOORS).rect(defs, s)
	if rect.grow(1).has_point(e.pos):
		return true
	var by: Vector2i = _doorstep(world, defs, rect, e.pos)
	if by.x >= 0:
		_step(world, defs, e, by, tiles)
	return rect.grow(1).has_point(e.pos)


## The free tile beside a dwelling nearest `from` that has a way to it.
static func _doorstep(world, _defs, rect: Rect2i, from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	var out := rect.grow(1)
	for y in range(out.position.y, out.end.y):
		for x in range(out.position.x, out.end.x):
			var p := Vector2i(x, y)
			if rect.has_point(p) or not world.map.in_bounds(p) or not world.map.walkable(p) or world.map.walled(p) or world.structure_at(p) != null:
				continue
			var d := absi(p.x - from.x) + absi(p.y - from.y)
			if d < best_d:
				best_d = d
				best = p
	return best


static func _at_door(world, defs, e, s: Dictionary, loved: bool) -> void:
	var night := night_of(world, e)
	if night.is_empty():
		return
	var key := str(int(s.id))
	if not night.doors.has(key):
		night.doors[key] = 0
		var inside: Array = _inside(world, defs, s)
		for o in inside:
			_scare(world, defs, o, _name_of(world, e) if loved else "")
			Lazy.l("res://sim/systems/rouse.gd").wake(world, defs, o, null, true)
		world.record("dead_at_door", [e.id] + inside.map(func(o): return o.id), {"place": String(e.ai.restless.place), "x": int(s.pos[0]), "y": int(s.pos[1]), "loved": loved, "beast": String(e.animal)},
				inside.any(func(o): return o.id == world.pc))
	if loved:
		_stood(world, e)
	else:
		_beat(world, defs, e, s)


## A minute's beating on a shut door or gate, toward the hour it gives.
static func _beat(world, defs, e, s: Dictionary) -> void:
	var night := night_of(world, e)
	if night.is_empty() or int(s.id) in night.open:
		return
	var key := str(int(s.id))
	night.doors[key] = int(night.doors.get(key, 0)) + roundi(push(defs, e) * 1000.0 / 60.0)
	if int(night.doors[key]) >= roundi(holds(defs, s) * 1000.0):
		night.open.append(int(s.id))
		world.record("door_broken", [e.id], {"place": String(e.ai.restless.place), "x": int(s.pos[0]), "y": int(s.pos[1]), "gate": 1 if world.gate_at(Vector2i(int(s.pos[0]), int(s.pos[1]))) != null else 0, "beast": String(e.animal)}, false)


## Whether a gate has given to them tonight.
static func gave(world, e, gate: Dictionary) -> bool:
	return int(gate.id) in night_of(world, e).get("open", NO_LIST)


## Who is in a dwelling now, near the player; who beds there, away.
static func _inside(world, defs, s: Dictionary) -> Array:
	var rect: Rect2i = Lazy.l(DOORS).rect(defs, s)
	return world.living_people().filter(func(o): return _there(o) and rect.has_point(o.pos))


# --- how it ends --------------------------------------------------------------------------------------

## Combat._kill, one of the restless having killed `victim`: its business is done if that is whom
## it came for (or it came for nobody more), and the night's once enough are dead.
static func killed(world, e, victim) -> void:
	var r: Dictionary = e.ai.restless
	if int(r.get("to", -1)) == int(victim.id) or String(r.get("why", "near")) == "near":
		r["done"] = 1
	var night := night_of(world, e)
	if not night.is_empty() and victim.kind == "person":
		night.paid = int(night.paid) + 1
	var over: bool = not night.is_empty() and int(night.paid) >= int(night.owed)
	for id in night.get("up", NO_LIST):
		var o = world.entities.get(int(id))
		if o == null or not o.alive:
			continue
		if over or int(o.ai.restless.get("to", -1)) == int(victim.id):
			o.ai.restless["done"] = 1
	for id in [int(e.id)] + night.get("up", NO_LIST):
		var o = world.entities.get(int(id))
		if o != null and o.alive and o.ai.restless.has("done"):
			Lazy.l(COMBAT).leave_combat(world, o)
			o.hostile = false


## Combat._kill, one of the restless brought down: no second death (no obituary, no grave), and one of
## the buried is down for good. What it held goes to dust with it.
static func felled(world, e, by) -> void:
	lay(world, e)
	e.alive = false
	e.action = null
	e.died = world.time
	e.cause = "laid_to_rest"
	_dust(world, e)
	if e.kind == "person":
		world.record("restless_felled", [by.id, e.id], {"place": String(e.ai.restless.get("place", ""))}, by.id == world.pc)


## Down for good (felled, or laid to rest by the spell).
static func lay(world, e) -> void:
	var r: Dictionary = e.ai.restless
	var of := int(r.get("of", -1))
	if of < 0:   # (one that rose before 1.6: by its grave)
		for s in world.structures:
			if int(s.id) == int(r.get("grave", -2)):
				of = int(s.get("of", -1))
	var d = world.entities.get(of)
	if d != null and not d.alive:
		d.ai[LAID] = 1


static func _dust(world, e) -> void:
	for st in e.inventory:
		world.ledger_change(st.item, -int(st.qty))
	e.inventory = []


static func _go(world, e) -> void:
	if e.alive:
		world.record("restless_gone", [e.id], {"place": String(e.ai.restless.get("place", ""))}, false)
	Lazy.l(ANIMALS).remove(world, e)


static func _all_go(world, pe) -> void:
	for id in pe.ai.get(NIGHT, NONE).get("up", NO_LIST):
		var e = world.entities.get(int(id))
		if e != null:
			_go(world, e)
	pe.ai.erase(NIGHT)


## Every night under way is over (Skip.begin).
static func settle_all(world) -> void:
	for pl in world.map.places:
		var pe = Lazy.l(STRAIN)._pe(world, String(pl.id))
		if pe != null and pe.ai.has(NIGHT):
			_all_go(world, pe)


## Hourly, live (Strain.hour): the fallen are dust, those whose business is done lie down, at dawn
## they all do (one in a fight when it is over), and a night the player has walked away from is
## settled as any other they don't see.
static func hour(world, defs) -> void:
	var h: int = Clock.hour(world.time)
	var light := h >= DAWN and h < DUSK
	for pl in world.map.places:
		var pe = Lazy.l(STRAIN)._pe(world, String(pl.id))
		if pe == null or not pe.ai.has(NIGHT):
			continue
		var night: Dictionary = pe.ai[NIGHT]
		var keep := []
		var unseen := []
		for id in night.up:
			var e = world.entities.get(int(id))
			if e == null:
				continue
			if not e.alive or ((light or e.ai.restless.has("done")) and e.combat.is_empty()):
				_go(world, e)
				continue
			keep.append(int(id))
			if e.tier != 1 and e.combat.is_empty():
				unseen.append(e)
		night.up = keep
		if not unseen.is_empty():
			var out := away(world, defs, pe, unseen, ((DAWN - h + 24) % 24) * 60)
			for e in unseen:
				night.up.erase(int(e.id))
				_go(world, e)
			if not (out.hurt + out.killed).is_empty():
				world.record("restless_dead", out.hurt + out.killed + out.scared, {"place": String(pl.id), "n": unseen.size(), "dead": 0, "hurt": out.hurt, "killed": out.killed, "scared": out.scared}, true)
		if night.up.is_empty():
			pe.ai.erase(NIGHT)


# --- away from the player ------------------------------------------------------------------------------

## The night of `up` where nobody sees it, `minutes` of it left: {hurt, killed, scared: ids}.
static func away(world, defs, pe, up: Array, minutes: int) -> Dictionary:
	var D = Lazy.l(DOORS)
	var out := {"hurt": [], "killed": [], "scared": []}
	var night: Dictionary = pe.ai[NIGHT]
	var parties := {}   # by whom or whose door: {s, to, foes: [[entity, minutes on the way]]}
	var ways := []      # [entity, whom, the shut dwelling they are in or null, minutes to the end of the way, the gate on it or null, minutes to that]
	var at_gate := {}   # a gate's id: who beats on it, [[entity, minutes to it]]
	for e in up:
		if not e.alive or e.ai.restless.has("done"):
			continue
		var to = world.entities.get(int(e.ai.restless.to))
		if not _there(to) or _seen(world, defs, to):
			continue
		var abed: bool = to.bed != null and world.time >= int(to.ai.get("watch", 0))
		var at: Vector2i = to.bed if abed else to.pos
		var s = world.dwelling_at(at)
		var goal := at
		if s != null and not bool(door(world, defs, s, e).open):
			goal = _doorstep(world, defs, D.rect(defs, s), e.pos)
			if goal.x < 0:
				continue
		else:
			s = null
		var path: Array = D.route(world, defs, e, e.pos, goal)
		if path.is_empty() and e.pos != goal:
			continue
		var pace: int = Lazy.l(ANIMALS).tiles_a_minute(defs.get_def("animals", e.animal), e) if e.kind == "animal" else 1
		var prev: Vector2i = e.pos
		var gate = null
		var to_gate := 0
		var walled := false
		for i in path.size():
			if gate == null and D.wall_refusal(world, defs, e, prev, path[i]) != "":
				gate = world.gate_at(path[i])
				to_gate = i / pace
				walled = gate == null
				if walled:
					break
			prev = path[i]
		if walled or (gate != null and String(e.ai.restless.why) == "loved"):
			continue   # (no way in; and who comes in love breaks nothing)
		if gate != null:
			if not at_gate.has(int(gate.id)):
				at_gate[int(gate.id)] = []
			at_gate[int(gate.id)].append([e, to_gate])
		ways.append([e, to, s, maxi(path.size(), _dist(e.pos, goal)) / pace, gate, to_gate])
	for one in ways:
		var e = one[0]
		var to = one[1]
		var s = one[2]
		var way: int = one[3]
		if one[4] != null:   # held at the gate till it gives to all who beat on it
			way += maxi(0, _gives_at(defs, at_gate[int(one[4].id)], one[4], minutes) - int(one[5]))
		if way >= minutes:
			continue   # (it is dawn before they come)
		if String(e.ai.restless.why) == "loved":
			_stood(world, e)
			for o in (_abed(world, defs, s) if s != null else [to]):
				_scare(world, defs, o, _name_of(world, e))
				_mark(out.scared, o)
			continue
		var key := ("s%d" % int(s.id)) if s != null else ("p%d" % int(to.id))
		if not parties.has(key):
			parties[key] = {"s": s, "to": to, "foes": []}
		parties[key].foes.append([e, way])
	for key in parties:
		if int(night.paid) >= int(night.owed):
			break
		var p: Dictionary = parties[key]
		var foes: Array = p.foes.map(func(f): return f[0])
		if p.s == null:
			_scare(world, defs, p.to, "")
			_mark(out.scared, p.to)
			_fight(world, defs, foes, [p.to], false, out)
			continue
		var inside := _abed(world, defs, p.s)
		for o in inside:
			_scare(world, defs, o, "")
			_mark(out.scared, o)
		var C = Lazy.l(COMBAT)
		_fight(world, defs, foes, inside.filter(func(o): return C._closes(defs, o) and C.fit_to_fight(world, defs, o)), false, out)   # (who goes out to them)
		if _gives_at(defs, p.foes.filter(func(f): return _up(f[0])), p.s, minutes) < minutes:
			night.open.append(int(p.s.id))
			_fight(world, defs, foes, inside, true, out)
	for id in out.killed:
		out.hurt.erase(id)
		out.scared.erase(id)
	for id in out.hurt:
		out.scared.erase(id)
	return out


## The minute a door or gate gives to those who beat on it ([[entity, the minute it got there]]), `most` at most.
static func _gives_at(defs, foes: Array, s: Dictionary, most: int) -> int:
	var want := holds(defs, s) * 60.0
	var got := 0.0
	for m in most:
		for f in foes:
			if m >= int(f[1]):
				got += push(defs, f[0])
		if got >= want:
			return m
	return most


static func _abed(world, defs, s: Dictionary) -> Array:
	return Lazy.l(DOORS).sleepers(world, defs, s).filter(func(o): return _there(o) and not _seen(world, defs, o) and world.time >= int(o.ai.get("watch", 0)))


## One the player is near: theirs is no fight unseen.
static func _seen(world, defs, o) -> bool:
	var pc = world.pc_entity()
	return not world.skipping and pc != null and pc.alive and pc.pos != null and (o == pc or _dist(o.pos, pc.pos) <= int(defs.config.tiers.bubble_radius))


static func _mark(list: Array, o) -> void:
	if not int(o.id) in list:
		list.append(int(o.id))


static func _up(e) -> bool:
	return e.alive and not e.ai.restless.has("done")


## A fight nobody sees, blow by blow as Combat strikes them, both sides at arm's length. Out in the open
## whoever won't fight, or whose nerve goes, gets away; with the door in (`cornered`) nobody does.
static func _fight(world, defs, foes: Array, side: Array, cornered: bool, out: Dictionary) -> void:
	var C = Lazy.l(COMBAT)
	var was := {}
	for o in side:
		was[o.id] = int(o.hp) + int(o.attributes.get("strength", 10))
		Lazy.l("res://sim/systems/clothes.gd").arm_up(world, defs, o)
	var stands := func(o): return o.alive and (cornered or (not o.combat.get("panic", false) and String(o.stance.get("intent", "")) != "flee"))
	for i in ROUNDS:
		var up: Array = foes.filter(_up)
		var on: Array = side.filter(stands)
		if up.is_empty() or on.is_empty():
			break
		for o in on:
			if not o.alive or o.combat.get("panic", false):
				continue
			var foe = null
			for f in up:
				if _up(f) and (foe == null or int(f.combat.get("target", -1)) == int(o.id)):
					foe = f
			if foe == null:
				break
			C._set_target(world, o, foe)
			C.attack(world, defs, o, foe)
		for f in up:
			if not _up(f):
				continue
			var to = world.entities.get(int(f.ai.restless.to))
			if to == null or not to in on or not to.alive:
				to = null
				for o in on:
					if o.alive:
						to = o
						break
			if to == null:
				break
			C._set_target(world, f, to)
			C.attack(world, defs, f, to)
	for o in foes + side:
		C.leave_combat(world, o)
	for o in side:
		if not o.alive:
			_mark(out.killed, o)
		elif int(o.hp) + int(o.attributes.get("strength", 10)) < int(was[o.id]):
			_mark(out.hurt, o)
