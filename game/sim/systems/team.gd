extends RefCounted
## Fighting together (0.44; playtest: in 0.43 a band of three cost an armed household of four
## a life every other fight: "the Aggressive axe-wielder charges out alone and gets
## surrounded, and the bow is useless once pressed"). A fighter with allies about them acts
## as one of a group, by their stance's intent and method and by their traits:
##
##  - **Aggressive** (`waits_for_ally` on the intent) doesn't close on more than one foe alone:
##    they hold until an ally is closing beside them or ahead of them, or one of their side is
##    already hand to hand; then they press, and keep pressing for the rest of the fight. The
##    bold need only an ally on the move (anywhere), wait half as long, and go in alone when
##    clearly stronger than the whole group (`alone_power`). Nobody waits for ever: after
##    `wait_rounds` they go in anyway (Aggressive is aggressive). With no ally about at all
##    there is nobody to wait for: they fight as before. 0.79: not in a formation (Loose or
##    none only): there the formation decides when they go in (Formations: `go`).
##  - **Protect** (`guards`) chooses a charge, the most exposed of their side (`exposure`: the
##    hurt, the frail, a shooter with a foe coming at them, anyone pressed by more than one) and
##    goes for whoever is on them; until someone is, they stand between the charge and the
##    nearest foe, and the first time they get there it's said ("Orrin stepped in front of
##    Hale": event `covered`, told in the fight's record). Nobody exposed, they stay with their
##    people: whoever is on a friend, else what comes within reach. They no longer run out to
##    meet a foe that's still coming.
##  - **Shooters** (a method with `screened`: ranged, magic) and the **timid** keep a friend
##    between themselves and the nearest foe: not pressed, with a foe closing (within
##    `screen_within`) and nobody between, they step behind an ally at a run, shooting as their
##    arm allows, rather than just away.
##  - **The hurt** giving ground (0.43's step_back) and anyone running fall back toward their
##    side, behind a friend when they can (`fall_back_tile`), not just away from the foe.
##    Defensive (`covers`) steps up to whoever presses a friend within `cover_within` who is
##    hurt or outnumbered (the caring two tiles further, and for anyone; the timid only for a
##    shooter beside them).
##  - **Focus** (the intent's `focus`, weighed by `focus_*` in the config): everyone of a side
##    leans toward the foe on the most exposed of them; `hurt` (Defensive), of the foes at hand
##    alike in that, strikes the one already hurt who still fights (`hurt_pull`); `shared` (Aggressive) toward the one their side is already
##    on (weight 0 as shipped: see the 0.44 measurements); `spread` (Subdue) each takes a
##    different foe to beat; `charge` (Protect) whoever threatens their charge. A current
##    target is kept unless another is clearly better (`focus_stick`).
##  - **No walking through a foe**: someone closing doesn't step onto a tile an opposing fighter
##    stands on; they go round, if there's a way round that still gets them closer.
##  - **Nerve**: a side down to half that still outnumbers the foe doesn't check its morale
##    (Combat._side_morale), and with friends about a fight is over once every foe left has
##    broken off.
##
## The same for everyone: villagers, the player's side and bands (a band's raiders are each
## other's allies). The player isn't driven by any of it (their stance is theirs), but counts as
## an ally to everyone of their side: covered, screened behind, their target focused on.
## A fighter with no ally about them fights exactly as before (one wolf, one villager: the same
## blows on the same dice). Every decision reads the world as it stands; what it keeps is in
## e.combat as whole numbers (`waited`, `pressing`, `guard`, `covered`), so a fight saved and
## loaded goes on the same.

const Combat := preload("res://sim/systems/combat.gd")
const Traits := preload("res://sim/systems/traits.gd")
const Stances := preload("res://sim/systems/stances.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const FORMATIONS := "res://sim/systems/formations.gd"

## Defaults for config combat.team (data/config/world.json).
const DEFAULTS := {
	"wait_rounds": 6,        # rounds an Aggressive waits for an ally before going in anyway (bold: half)
	"alone_power": 1.0,      # bold and (HP + Strength) x threat at least this times the whole group's: in alone
	"screen_within": 5,      # a shooter or the timid steps behind a friend while the nearest foe is this close
	"exposure_min": 0.75,    # a Protect's charge is someone at least this exposed
	"cover_within": 2,       # a caring fighter goes for whoever presses a hurt friend this close to them
	"focus_hurt": 4.0,       # focus: a foe's hurt (0..1 of their HP, + Strength lost / 10)
	"focus_on_exposed": 2.0, # focus: the foe going for the most exposed of their side
	"focus_shared": 1.5,     # focus: each of their side already on that foe (two at most)
	"focus_stick": 1.0,      # focus: the foe they're already on
}
const ALIGN := 0.6           # cosine: a friend "between" is within about 53 degrees of the line to the foe


static func conf(defs) -> Dictionary:
	var c: Dictionary = defs.config.combat.get("team", {})
	if c.size() == DEFAULTS.size():
		return c
	var out := DEFAULTS.duplicate()
	out.merge(c, true)
	return out


# --- who is with whom -----------------------------------------------------------------------

## Those of e's side about them (NEAR): people of one side (0.62: Combat.same_side: one party,
## else the same `hostile`), in the fight (or the player, fighting or not), not going for e.
## Sorted by id (entity_ids is).
static func allies(world, e) -> Array:
	var out := []
	if e.pos == null:
		return out
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o == e or o.kind != "person" or not o.alive or o.pos == null or o.tier != 1 or not Combat.same_side(world, o, e):
			continue
		if o.combat.is_empty() and o.id != world.pc:
			continue
		if int(o.combat.get("target", -1)) == e.id or int(e.combat.get("target", -1)) == o.id:
			continue
		if Combat.dist(o.pos, e.pos) > Combat.NEAR:
			continue
		out.append(o)
	return out


## Those against e's side about them who can still fight: anyone going for e or for one of
## `al`, anyone e's side is going for, and (for the peaceable) every hostile; for a band, the
## people fighting them. Not the running, the panicked or the beaten.
static func foes(world, e, al: Array) -> Array:
	var out := []
	if e.pos == null:
		return out
	var ours := {e.id: true}
	var aimed := {}
	for a in al:
		ours[a.id] = true
	for a in [e] + al:
		if a.combat.has("target"):
			aimed[int(a.combat.target)] = true
	for id in world.entity_ids():
		var o = world.entities[id]
		if ours.has(o.id) or not o.alive or o.pos == null or o.tier != 1 or Combat.dist(o.pos, e.pos) > Combat.NEAR:
			continue
		if Combat.one_party(world, e, o):
			continue   # 0.62: never one of their own party, flagged or not
		var against: bool = ours.has(int(o.combat.get("target", -1))) or aimed.has(o.id)
		if not against:
			if e.hostile:
				against = not o.hostile and o.kind == "person" and not o.combat.is_empty()
			else:
				against = o.hostile
		if not against or not able(o):
			continue
		out.append(o)
	return out


## Still in it: not running, panicked or beaten (0.80: nor collapsed in it: Combat._down_round).
static func able(o) -> bool:
	if o.combat.get("flight", false) or o.combat.get("panic", false):
		return false
	if down(o):
		return false
	return not (int(o.hp) <= 0 and int(o.attributes.get("strength", 10)) <= 1)


## 0.80: lying in the fight, asleep where they fell (a collapse), taking no turns.
static func down(o) -> bool:
	return o.kind == "person" and o.action != null and o.action.type == "sleep" and not o.combat.is_empty()


## More of e's side about than foes able to fight (a side down to half that still outnumbers
## the foe doesn't check its nerve: Combat._side_morale). 0.68: `or_even`, as many counts too
## (the first loss's check: a side still as many as its foe doesn't check its nerve at it).
static func outnumber(world, e, or_even := false) -> bool:
	var al := allies(world, e).filter(func(a): return able(a) and (a.id != world.pc or not a.combat.is_empty()))
	var n_foes := foes(world, e, al).size()
	return al.size() + 1 > n_foes or (or_even and al.size() + 1 >= n_foes)


## Hurt: 0 fresh, 1 at no HP, more with Strength lost (a tenth a point).
static func hurt(o) -> float:
	return clampf(1.0 - float(o.hp) / maxf(1.0, float(o.hp_max)) + float(o.wounds) / 10.0, 0.0, 2.0)


## Below their intent's retreat line (giving ground, or about to run).
static func low(defs, o) -> bool:
	if o.kind != "person":
		return false
	var intent: Dictionary = defs.get_def("intents", o.stance.get("intent", "defensive"))
	return float(o.hp) / maxf(1.0, float(o.hp_max)) < float(intent.get("retreat_below_hp", 0.0)) - 1e-9


## A body to stand behind: not running, not low, and fighting hand to hand (a shooter in front
## of you isn't a screen, unless they're pressed and fighting there anyway).
static func screen(world, defs, o) -> bool:
	if not able(o) or low(defs, o):
		return false
	if not _shoots(defs, o):
		return true
	return Combat.pressed(world, o)


## Their stance's method is one that keeps its distance (data: `screened`).
static func _shoots(defs, o) -> bool:
	var m := String(o.stance.get("method", "melee")) if o.stance is Dictionary else "melee"
	return bool(defs.get_def("methods", m).get("screened", false))


const DOWN_EXPOSED := 4.0   # 0.80: what lying collapsed in a fight adds (a friend at half HP is 1.5)

## How exposed someone is: hurt, frail, a shooter, pressed by more than one, the most for
## whoever is already giving ground. What a Protect weighs to choose a charge.
static func exposure(world, defs, o, fo: Array) -> float:
	var v := 3.0 * hurt(o)
	if low(defs, o):
		v += 1.0
	if down(o):
		v += DOWN_EXPOSED   # 0.80: collapsed in the fight, lying there: the side stands over them
	if int(o.attributes.get("strength", 10)) <= Stances.FRAIL:
		v += 1.5
	var on := 0
	var closing := false
	for f in fo:
		var d := Combat.dist(f.pos, o.pos)
		if d <= 1:
			on += 1
		if d <= 2:
			closing = true
	if _shoots(defs, o) and closing:
		v += 1.0 + (1.5 if on > 0 else 0.0)   # a shooter with a foe coming at them (one further off steps behind a friend)
	v += 0.75 * maxf(0.0, float(mini(on, 3) - 1))
	return v


## The most exposed of `al` (ties: nearer e, then id), with their exposure: [ally or null, v].
static func most_exposed(world, defs, e, al: Array, fo: Array) -> Array:
	var best = null
	var best_v := -1.0
	for a in al:
		var v := exposure(world, defs, a, fo)
		if int(e.combat.get("guard", -1)) == a.id:
			v += 0.5   # the charge they have: not dropped for a hair's difference
		if best == null or v > best_v + 1e-9 or (absf(v - best_v) <= 1e-9 and _closer(e, a, best)):
			best = a
			best_v = v
	return [best, best_v]


static func _closer(e, a, b) -> bool:
	var da := Combat.dist(a.pos, e.pos)
	var db := Combat.dist(b.pos, e.pos)
	return da < db or (da == db and a.id < b.id)


static func nearest(e_pos: Vector2i, list: Array):
	var best = null
	var best_d := 1 << 30
	for x in list:
		var dd := Combat.dist(x.pos, e_pos)
		if dd < best_d or (dd == best_d and x.id < best.id):
			best = x
			best_d = dd
	return best


## A friend stands between `at` and the foe at `foe`: nearer the foe than `at` is, within two
## tiles of it, and roughly on the line.
static func screened(world, defs, at: Vector2i, foe: Vector2i, al: Array) -> bool:
	for a in al:
		if _between(a.pos, at, foe) and screen(world, defs, a):
			return true
	return false


static func _between(a: Vector2i, at: Vector2i, foe: Vector2i) -> bool:
	if a == at or Combat.dist(a, at) > 2 or Combat.dist(a, foe) >= Combat.dist(at, foe):
		return false
	var to_a := Vector2(a - at).normalized()
	var to_f := Vector2(foe - at).normalized()
	return to_a.dot(to_f) >= ALIGN


static func _free(world, p: Vector2i, e) -> bool:
	if not world.map.in_bounds(p) or not world.map.walkable(p):
		return false
	var s = world.structure_at(p)
	if s != null:
		return false
	for id in world.entity_ids():
		var o = world.entities[id]
		if o != e and o.alive and o.pos == p and o.tier == 1:
			return false
	return true


# --- focus ----------------------------------------------------------------------------------

## What a fighter with allies weighs on top of their intent's own choosing: {} with nobody
## about (then nothing changes). {al, fo, exposed (id), on (id -> how many of the side are on it)}.
static func context(world, defs, e) -> Dictionary:
	if e.kind != "person" or e.id == world.pc:
		return {}
	var al := allies(world, e)
	if al.is_empty():
		return {}
	var fo := foes(world, e, al)
	var on := {}
	for a in al:
		var t := int(a.combat.get("target", -1))
		if t >= 0:
			on[t] = int(on.get(t, 0)) + 1
	var ex: Array = most_exposed(world, defs, e, al + [e], fo)
	return {"al": al, "fo": fo, "on": on, "exposed": ex[0].id if ex[0] != null else -1}


## A foe's draw for a fighter of the side (focus `shared`): hurt, on the most exposed of the
## side, already struck at by the side, already theirs.
static func focus_bonus(defs, e, x, ctx: Dictionary) -> float:
	if ctx.is_empty():
		return 0.0
	var cf := conf(defs)
	var b := 0.0
	if int(x.combat.get("target", -1)) == int(ctx.exposed) and int(ctx.exposed) >= 0:
		b += float(cf.focus_on_exposed)
	b += float(cf.focus_shared) * float(mini(2, int(ctx.on.get(x.id, 0))))
	if int(e.combat.get("target", -1)) == x.id:
		b += float(cf.focus_stick)
	return b


## The pull of a hurt foe (focus `hurt`: Defensive), weighed after the bonus and the distance:
## of the foes at hand, the one already hurt who still fights (one giving ground is out of it
## for now: let them go). Weighed after the bonus and the distance, a tie-break. Off as shipped
## (config focus_hurt 0): measured in 0.44 (band of three on four Defensive villagers, 240
## fights), the household lost 49 with it off, 66 with it as a tie-break and 75 weighed with
## the bonus (0.5): finishing the hurt rather than the foe at hand cost lives.
static func hurt_pull(defs, e, x, ctx: Dictionary) -> float:
	if ctx.is_empty() or low(defs, x) or focus_of(defs, e) != "hurt":
		return 0.0
	return float(conf(defs).focus_hurt) * hurt(x)


## The intent's way of sharing foes: "shared", "spread", "charge" or "".
static func focus_of(defs, e) -> String:
	return String(defs.get_def("intents", e.stance.get("intent", "defensive")).get("focus", ""))


## Of the foes in reach, the one to strike (a fighter with allies, focus `shared`/`charge`; for
## `spread`, the one fewest of the side are on). null: choose as before.
static func pick_in_reach(defs, e, in_reach: Array, ctx: Dictionary):
	if ctx.is_empty() or in_reach.size() < 2:
		return null
	var spread := focus_of(defs, e) == "spread"   # (hurt, shared and charge: by the bonus)
	var best = null
	var best_key := []
	for x in in_reach:
		var key := []
		if spread:
			key = [float(int(ctx.on.get(x.id, 0))), -float(int(e.combat.get("target", -1)) == x.id)]
		else:
			key = [-focus_bonus(defs, e, x, ctx)]
		key.append(float(Combat.dist(x.pos, e.pos)))
		if not spread:
			key.append(-hurt_pull(defs, e, x, ctx))
		key.append(float(x.id))
		if best == null or Combat._less(key, best_key):
			best = x
			best_key = key
	return best


# --- the round ------------------------------------------------------------------------------

## A person's round with allies about (Combat._person_round, after the method is settled and
## when nobody is walking them by hand). True: the round is done here. `stepping`: giving
## ground (Combat does that, toward the side: fall_back_tile).
static func round(world, defs, e, intent: Dictionary, candidates: Array, method: String, range: int, stepping: bool) -> bool:
	if e.kind != "person" or e.id == world.pc or stepping:
		return false
	var ctx := context(world, defs, e)
	if ctx.is_empty() or ctx.fo.is_empty():
		return false
	if _screen_round(world, defs, e, candidates, method, range, ctx):
		return true
	if bool(intent.get("guards", false)) and _guard_round(world, defs, e, candidates, method, range, ctx):
		return true
	# 0.79: in a formation the formation is the going in together (Formations: the attack role let
	# go, the wedge as one): the wait is for Loose and for no formation only
	if bool(intent.get("waits_for_ally", false)) and not Lazy.l(FORMATIONS).in_formation(world, defs, e) \
			and _wait_round(world, defs, e, method, range, ctx):
		return true
	if bool(intent.get("covers", false)) and _cover_round(world, defs, e, method, range, ctx):
		return true
	return false


## A shooter (or the timid) with a foe closing and nobody between steps behind a friend,
## shooting as they go.
static func _screen_round(world, defs, e, candidates: Array, method: String, range: int, ctx: Dictionary) -> bool:
	var own := String(e.stance.get("method", "melee"))
	var shoots := _shoots(defs, e) and method == own
	if not shoots and not Traits.has(defs, e, "timid"):
		return false
	if Combat.pressed(world, e):
		return false
	var f = nearest(e.pos, ctx.fo)
	var df := Combat.dist(f.pos, e.pos)
	if df <= 1 or df > int(conf(defs).screen_within):
		return false
	if screened(world, defs, e.pos, f.pos, ctx.al):
		return false   # a friend is between: shoot (the round as before)
	if Combat.Cover.shot_cover(world, defs, f.pos, e.pos) > 0.0:
		return false   # 0.66: a palisade is between: shoot from behind it
	var tile := _screen_tile(world, defs, e, f, ctx.al, range if shoots else 0)
	if tile.x < 0:
		return false
	_strike_in_reach(world, defs, e, candidates, method, range, ctx)
	e.combat.erase("hold")
	Combat._step_toward(world, defs, e, tile, 0)
	return true


## The tile beside e (or e's own) behind a friend from foe f, no nearer f; one that keeps f in
## a shot (`range` > 0) first, then the furthest from f. (-1, -1): none. 0.91.1: the step toward
## it (Team._via: one on the corner is two steps, along a side first).
static func _screen_tile(world, defs, e, f, al: Array, range: int) -> Vector2i:
	var here: Vector2i = e.pos
	var df := Combat.dist(here, f.pos)
	var best := Vector2i(-1, -1)
	var best_key := []
	var ok := func(q: Vector2i) -> bool: return Combat.dist(q, f.pos) >= df
	for st in Combat.STEPS:
		var p: Vector2i = here + st
		if not ok.call(p) or not _free(world, p, e) or not screened(world, defs, p, f.pos, al):
			continue
		var step := _via(world, e, p, f.pos, ok)   # 0.91.1: four ways: a tile on the corner is two steps
		if step.x < 0:
			continue
		var key := [0.0 if range <= 0 or Combat.dist(p, f.pos) <= range else 1.0, -(Vector2(p) - Vector2(f.pos)).length()]
		if best.x < 0 or Combat._less(key, best_key):
			best = step
			best_key = key
	return best


## Protect: the charge's attackers first; else stand between the charge and the nearest foe.
static func _guard_round(world, defs, e, candidates: Array, method: String, range: int, ctx: Dictionary) -> bool:
	var ex: Array = most_exposed(world, defs, e, ctx.al, ctx.fo)
	var charge = ex[0]
	var c: Dictionary = e.combat
	if charge == null or float(ex[1]) < float(conf(defs).exposure_min):
		# Nobody exposed: they stay with their people. Whoever is on a friend, the most hurt
		# friend's first; else what comes within reach; else they hold where they are.
		c.erase("guard")
		var best = null
		var best_key := []
		for f in ctx.fo:
			for a in ctx.al:
				if Combat.dist(f.pos, a.pos) <= 1:
					var key := [-hurt(a), float(Combat.dist(f.pos, e.pos)), float(f.id)]
					if best == null or Combat._less(key, best_key):
						best = f
						best_key = key
		if best != null:
			_go_for(world, defs, e, best, method, range)
			return true
		if _strike_in_reach(world, defs, e, candidates, method, range, ctx):
			c.erase("hold")
			return true
		var fought = _friends_foe(world, e, candidates)
		if fought != null:
			_go_for(world, defs, e, fought, method, range)   # 0.62: come to a friend's side, they join the friend's fight
			return true
		c["hold"] = true
		c["move"] = 0
		return true
	c["guard"] = charge.id
	var on := []
	for f in ctx.fo:
		var d := Combat.dist(f.pos, charge.pos)
		if d <= 1 or (d <= 2 and int(f.combat.get("target", -1)) == charge.id):   # further off, standing between does more
			on.append(f)
	if not on.is_empty():
		var t = nearest(e.pos, on)
		_cover(world, defs, e, charge, t)
		_go_for(world, defs, e, t, method, range)
		return true
	# Nobody on them yet: strike what's in reach, else stand in front.
	if _strike_in_reach(world, defs, e, candidates, method, range, ctx):
		return true
	var f = nearest(charge.pos, ctx.fo)
	if _between(e.pos, charge.pos, f.pos):
		_cover(world, defs, e, charge, f)
		c["hold"] = true
		return true
	var g := _guard_tile(world, e, charge, f)
	if g.x < 0:
		return false
	c.erase("hold")
	if Combat._step_toward(world, defs, e, g, 0) and _between(e.pos, charge.pos, f.pos):
		_cover(world, defs, e, charge, f)
	return true


## 0.62 (the player's raid: Hale and Tamsin, called to the player's side, stood guard ten tiles off
## while the player shot at the band): someone answering a call (Combat.answering) whose friend is
## fighting goes for the one the friend is on, if that one is still a foe that can fight; else null.
static func _friends_foe(world, e, candidates: Array):
	var f = Combat.answering(world, e)
	if f == null:
		return null
	var t = world.entities.get(int(f.combat.get("target", -1)))
	if t == null or not t.alive or t.pos == null or not candidates.has(t) or not able(t):
		return null
	return t


## A tile beside the charge on the foe's side of them, free, the most squarely between first,
## then the nearest e. (-1, -1): none.
static func _guard_tile(world, e, charge, f) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_key := []
	var to_f := Vector2(f.pos - charge.pos).normalized()
	for st in Combat.STEPS:
		var p: Vector2i = charge.pos + st
		if p != e.pos and not _free(world, p, e):
			continue
		if not _between(p, charge.pos, f.pos):
			continue
		var key := [-Vector2(st).normalized().dot(to_f), float(Combat.dist(p, e.pos))]
		if best.x < 0 or Combat._less(key, best_key):
			best = p
			best_key = key
	return best


## Said once a fight for each charge: "Orrin stepped in front of Hale".
static func _cover(world, _defs, e, charge, f) -> void:
	var done: Array = e.combat.get("covered", [])
	if charge == null or done.has(charge.id):
		return
	done.append(charge.id)
	e.combat["covered"] = done
	world.record("covered", [e.id, charge.id], {"for": charge.id, "from": f.id if f != null else -1},
			e.id == world.pc or charge.id == world.pc)


## Aggressive against a group: hold until an ally is with them or already hand to hand.
static func _wait_round(world, defs, e, method: String, range: int, ctx: Dictionary) -> bool:
	var c: Dictionary = e.combat
	if c.get("pressing", false) or ctx.fo.size() <= 1:
		return false
	for x in ctx.fo:
		if Combat.dist(x.pos, e.pos) <= Combat._reach_for(defs, e, method, x, range):
			c["pressing"] = true
			return false
	for a in ctx.al:
		if not able(a):
			continue
		for x in ctx.fo:
			if Combat.dist(x.pos, a.pos) <= 1:
				c["pressing"] = true   # one of theirs is hand to hand: in
				return false
	var bold := Traits.has(defs, e, "bold")
	var f = nearest(e.pos, ctx.fo)
	var df := Combat.dist(f.pos, e.pos)
	for a in ctx.al:
		if not _closing(defs, a):
			continue
		if bold:
			return false
		var fa = nearest(a.pos, ctx.fo)
		if Combat.dist(a.pos, e.pos) <= 2 and Combat.dist(fa.pos, a.pos) <= df + 1:
			return false   # going in together
	if bold:
		var mine := power(world, defs, e)
		var theirs := 0.0
		for x in ctx.fo:
			theirs += power(world, defs, x)
		if mine >= float(conf(defs).alone_power) * theirs:
			c["pressing"] = true
			return false
	var limit := int(conf(defs).wait_rounds)
	if bold:
		limit = maxi(1, limit / 2)
	var waited := int(c.get("waited", 0)) + 1
	c["waited"] = waited
	if waited > limit:
		c["pressing"] = true
		return false
	if waited == 1:
		world.record("held_back", [e.id], {"foes": ctx.fo.size()}, e.id == world.pc)
	c["hold"] = true
	c["move"] = 0
	return true


## Someone of the side on the way in: going for a foe, not holding, guarding or giving ground.
static func _closing(defs, a) -> bool:
	if not able(a) or low(defs, a) or not a.combat.has("target") or a.combat.get("hold", false) or a.combat.has("guard"):
		return false
	var word := String(defs.get_def("intents", a.stance.get("intent", "defensive")).get("target", "approaching"))
	return word != "approaching" and word != "none"


## (HP + Strength) x the blow they'd strike: what "clearly stronger" weighs.
static func power(world, defs, x) -> float:
	return float(int(x.hp) + int(x.attributes.get("strength", 10))) * Combat.threat_of(defs, x, world)


## A caring fighter goes for whoever presses a hurt friend close by.
static func _cover_round(world, defs, e, method: String, range: int, ctx: Dictionary) -> bool:
	var timid := Traits.has(defs, e, "timid")   # the timid hang back, with the shooters: only a shooter beside them is covered
	for x in ctx.fo:
		if Combat.dist(x.pos, e.pos) <= Combat._reach_for(defs, e, method, x, range):
			return false   # a foe in their own reach: the round as before
	var caring := Traits.has(defs, e, "caring")
	var within := int(conf(defs).cover_within) + (2 if caring and not timid else 0)
	var best = null
	var best_a = null
	var best_key := []
	for a in ctx.al:
		if Combat.dist(a.pos, e.pos) > within:
			continue
		if timid and (not _shoots(defs, a) or Combat.dist(a.pos, e.pos) > 1):
			continue
		var hurt_now: bool = low(defs, a) or hurt(a) >= 0.5
		if not hurt_now and not caring and not _shoots(defs, a):
			# a friend fighting hand to hand and unhurt is covered only when outnumbered
			var on := 0
			for f in ctx.fo:
				on += 1 if Combat.dist(f.pos, a.pos) <= 1 else 0
			if on < 2:
				continue
		for f in ctx.fo:
			if Combat.dist(f.pos, a.pos) > 1 or not (int(f.combat.get("target", -1)) == a.id or not Combat.same_side(world, f, e)):
				continue
			var key := [-hurt(a), float(Combat.dist(f.pos, e.pos)), float(f.id)]
			if best == null or Combat._less(key, best_key):
				best = f
				best_a = a
				best_key = key
	if best == null:
		return false
	_cover(world, defs, e, best_a, best)
	_go_for(world, defs, e, best, method, range)
	return true


## Strike a foe in reach if the arm is ready (the focus's choice): true if one was in reach.
static func _strike_in_reach(world, defs, e, candidates: Array, method: String, range: int, ctx: Dictionary) -> bool:
	var in_reach := []
	for x in candidates:
		if x.pos != null and Combat._in_reach(world, defs, e, x, method, Combat._reach_for(defs, e, method, x, range)):
			in_reach.append(x)
	if in_reach.is_empty():
		return false
	var t = pick_in_reach(defs, e, in_reach, ctx)
	if t == null:
		for x in in_reach:
			if int(e.combat.get("target", -1)) == x.id:
				t = x
	if t == null:
		t = Combat._nearest(e, in_reach)
	Combat._set_target(world, e, t)
	Combat._blow(world, defs, e, t, method)
	return true


## Close on t and strike when in reach (a step that brings them in reach is followed by the blow).
static func _go_for(world, defs, e, t, method: String, range: int) -> void:
	Combat._set_target(world, e, t)
	e.combat.erase("hold")
	var r := Combat._reach_for(defs, e, method, t, range)
	if Combat._in_reach(world, defs, e, t, method, r):
		e.combat["move"] = 0
		Combat._blow(world, defs, e, t, method)
		return
	if Combat._step_toward(world, defs, e, t.pos, r, not Combat.is_shot(Combat.weapon_of(defs, e, method))) and Combat._in_reach(world, defs, e, t, method, r):
		Combat._blow(world, defs, e, t, method)


# --- falling back and closing ---------------------------------------------------------------

## The hurt and the running fall back toward their side: a tile beside e no nearer the foe at
## `from`, behind a friend if one will do, else nearer the nearest friend who can stand. (-1, -1)
## with nobody to fall back on (the caller does as before).
static func fall_back_tile(world, defs, e, from: Vector2i) -> Vector2i:
	if e.kind != "person" or e.id == world.pc:   # the player's way back is theirs (as 0.43 had it)
		return Vector2i(-1, -1)
	var al := allies(world, e).filter(func(a): return screen(world, defs, a))
	if al.is_empty():
		return Vector2i(-1, -1)
	var here: Vector2i = e.pos
	var dfrom := Combat.dist(here, from)
	var buddy = nearest(here, al)
	var dbud := Combat.dist(buddy.pos, here)
	var best := Vector2i(-1, -1)
	var best_key := []
	var ok := func(q: Vector2i) -> bool:
		var dq := Combat.dist(q, from)
		return not (dq < dfrom or (dfrom <= 1 and dq <= dfrom))   # never nearer the foe, and out of arm's length when at it (else it's no step back)
	for st in Combat.STEPS:
		var p: Vector2i = here + st
		if not ok.call(p) or not _free(world, p, e):
			continue
		var behind := screened(world, defs, p, from, al)
		var db := Combat.dist(nearest(p, al).pos, p)
		if not behind and db >= dbud:
			continue   # neither behind a friend nor nearer one
		# 0.91.1: four ways: a tile on the corner is two steps. The first may stay at arm's length
		# (never nearer): a step straight across from a foe beside them is the only way round it,
		# and else the way back was only ever straight away, past the friend it was toward
		var step := _via(world, e, p, from, func(q: Vector2i) -> bool: return Combat.dist(q, from) >= dfrom, nearest(p, al).pos)
		if step.x < 0:
			continue
		var key := [0.0 if behind else 1.0, float(db), -(Vector2(p) - Vector2(from)).length()]
		if best.x < 0 or Combat._less(key, best_key):
			best = step
			best_key = key
	return best


## 0.91.1: walking is four ways, so a tile beside e on the corner (`p`) is reached by a step along
## one side first: of the two, a free one that `ok` allows, the further from `away` first (or, given
## `toward`, the nearer it). A tile square beside e is its own step. (-1, -1): neither will do.
static func _via(world, e, p: Vector2i, away: Vector2i, ok: Callable, toward := Vector2i(-1, -1)) -> Vector2i:
	var here: Vector2i = e.pos
	if p.x == here.x or p.y == here.y:
		return p
	var best := Vector2i(-1, -1)
	var best_d := -INF
	for q in [Vector2i(p.x, here.y), Vector2i(here.x, p.y)]:
		if not world.map.in_bounds(q) or not world.map.walkable(q) or not _free(world, q, e) or not ok.call(q):
			continue
		var dq := (Vector2(q) - Vector2(away)).length() if toward.x < 0 else -(Vector2(q) - Vector2(toward)).length()
		if dq > best_d:
			best = q
			best_d = dq
	return best


## No walking through a foe: `next` (the path's first step) is someone of the other side's
## tile; the step beside e that still gets nearer `to` and is free of them, else (-1, -1).
static func past_foe(world, e, next: Vector2i, to: Vector2i) -> Vector2i:
	if not _foe_on(world, e, next):
		return next
	var here: Vector2i = e.pos
	var best := Vector2i(-1, -1)
	var best_key := []
	for st in Combat.WAYS:   # 0.91.1: a step, so four ways
		var p: Vector2i = here + st
		if Combat.way_dist(p, to) >= Combat.way_dist(here, to) or not world.map.in_bounds(p) or not world.map.walkable(p) or _foe_on(world, e, p):
			continue
		var key := [float(Combat.way_dist(p, to)), (Vector2(p) - Vector2(to)).length()]
		if best.x < 0 or Combat._less(key, best_key):
			best = p
			best_key = key
	return best


static func _foe_on(world, e, p: Vector2i) -> bool:
	for id in world.entity_ids():
		var o = world.entities[id]
		if o == e or not o.alive or o.pos != p or o.tier != 1 or o.combat.is_empty() or not able(o):
			continue
		if o.kind == e.kind and (Combat.same_side(world, o, e) if o.kind == "person" else (o.hostile == e.hostile and o.animal == e.animal)):
			continue   # one of their own (0.62: a party is one side, flagged or not)
		return true
	return false


# --- 0.68: the side on the attack, under missile fire ---------------------------------------------
# (playtest: "I got my ass kicked twice by bandits, switched Yara to defensive magic and we
# dominated, but I don't know why. The enemy team basically did zero damage." The band, all hand to
# hand, came on a few at a time: its leader shot and running held the wedge where it stood, in bow
# range; with the leader dead, the Protect half stood in front of a hurt friend being shot, and the
# Aggressive half waited for someone to go in with: shot at for ten minutes, a first blow at 10:15.)
# A side that came to attack (Formations.choose's test: hostile, or out on a raid) and finds itself
# facing a line of shooters (`volley`: two or more bows, slings or bolts, a third or more of its foes)
# doesn't stand in range being shot one at a time. Those of it
# who fight hand to hand gather out of the shooters' reach (a spot kept on the side's keeper: its
# leader, else the first of it by id), and once gathered (or after GATHER_MOST) go in together, at the
# run, every one of them for their foe until they are hand to hand. A cautious side (a timid
# leader, or weaker than those it faces by Team.power) stands off out of reach instead, until the
# defenders come out (a foe in range of the spot, or at a friend) or STAND_OFF_MOST has passed: then
# in. Anyone of the side already hand to hand calls the rest in. Its own shooters shoot by their
# stance. Kept on e.combat as words and whole numbers (`assault`, the keeper's `as`), so a fight saved
# and loaded goes on the same. Nothing changes for a side with no shots against it, a defending side
# (villagers, the player's), or the player.

const GATHER_WITHIN := 3      # tiles from the gathering spot that count as gathered
const GATHER_MOST := 90       # game seconds a side gathers before it goes in all the same
const STAND_OFF_MOST := 180   # ...and a cautious one stands off out of reach before going in
const RANGE_MARGIN := 2       # tiles past the farthest shot against them that the spot stands


## The side came to attack: hostile, or out on a raid, or led by someone who is (a band's members).
static func on_attack(world, defs, e) -> bool:
	if e.hostile or e.ai.has("raid"):
		return true
	var lead = Lazy.l(FORMATIONS).leader_of(world, defs, e)
	return lead != null and (lead.hostile or lead.ai.has("raid"))


## How far the foes' shots reach (the farthest of them), when they are a line of shooters: two or
## more, and a third or more of them (VOLLEY_LEAST, VOLLEY_SHARE: one bow among a household's spears
## is just one of them); else 0.
const VOLLEY_LEAST := 2
const VOLLEY_SHARE := 3   # (a third)

static func volley(world, defs, fo: Array) -> int:
	var far := 0
	var n := 0
	var able_n := 0
	for f in fo:
		if f.kind != "person" or not able(f):
			continue
		able_n += 1
		var m := Combat.effective_method(world, defs, f)
		if Combat.is_shot(Combat.weapon_of(defs, f, m)):
			far = maxi(far, Combat.reach(defs, f, m))
			n += 1
	if n < VOLLEY_LEAST or n * VOLLEY_SHARE < able_n:
		return 0
	return far


## Inside the reach of a shooter of `fo`.
static func in_fire(world, defs, e, fo: Array) -> bool:
	for f in fo:
		if f.kind != "person" or not able(f) or f.pos == null:
			continue
		var m := Combat.effective_method(world, defs, f)
		if Combat.is_shot(Combat.weapon_of(defs, f, m)) and Combat.dist(f.pos, e.pos) <= Combat.reach(defs, f, m):
			return true
	return false


## Fights hand to hand now (the method in hand isn't a shot).
static func _hand_to_hand(defs, e, method: String) -> bool:
	return not Combat.is_shot(Combat.weapon_of(defs, e, method))


## A person's round on a side on the attack facing shots (Combat._person_round, before the
## formation's places and Team's ways). True: the round was taken here.
static func assault_round(world, defs, e, intent: Dictionary, candidates: Array, method: String, range: int, stepping: bool) -> bool:
	if e.kind != "person" or e.id == world.pc or stepping or String(intent.get("target", "")) == "none" or e.pos == null:
		return false
	if e.ai.has("undead") or not on_attack(world, defs, e):
		return false   # (the restless dead don't plan: they come on)
	var c: Dictionary = e.combat
	var al := allies(world, e)
	var fo := foes(world, e, al)
	if fo.is_empty():
		return false
	var far := volley(world, defs, fo)
	if far <= 0:
		c.erase("rush")
		return false   # nobody shooting at them: the side's ways as before
	if not _hand_to_hand(defs, e, method):
		return _shooter_waits(world, defs, e, al, fo)
	for x in candidates:
		if x.pos != null and Combat._in_reach(world, defs, e, x, method, Combat._reach_for(defs, e, method, x, range)):
			c["assault"] = "go"
			c.erase("rush")
			return false   # a foe in reach: strike it, as before
	if String(c.get("assault", "")) != "go":
		var side := [e]
		for a in al:
			if a.id != world.pc and able(a) and not low(defs, a) and on_attack(world, defs, a) and _hand_to_hand(defs, a, Combat.effective_method(world, defs, a)):
				side.append(a)
		var keeper = _keeper(world, defs, e, side)
		var phase := _phase(world, defs, keeper, side, fo, far)
		c["assault"] = phase
		if phase != "go":
			var st: Dictionary = keeper.combat.get("as", {})
			var spot := Vector2i(int(st.get("x", e.pos.x)), int(st.get("y", e.pos.y)))
			c.erase("rush")
			if Combat.dist(e.pos, spot) <= GATHER_WITHIN - 1 and not in_fire(world, defs, e, fo):
				c["hold"] = true
				c["move"] = 0
				return true
			c.erase("hold")
			Combat._step_toward(world, defs, e, spot, 0)
			return true
	# going in: at the run, for their foe (the one they have while it can still fight, else the
	# one their stance would pick), until it is in reach
	var t = world.entities.get(int(c.get("target", -1)))
	if t == null or not t.alive or t.pos == null or not candidates.has(t) or not able(t):
		var live := candidates.filter(func(x): return x.pos != null and x.alive and able(x))
		t = Combat._choose_target(world, defs, e, live)
		if t == null:
			t = Combat._nearest(e, live)
	if t == null:
		return false
	c["rush"] = true
	_go_for(world, defs, e, t, method, range)
	return true


## The side's own shooters while it gathers or stands off: they wait with it, out of reach (a
## band's bows trading shots with a line of longbows while its spears waited lost both). Going in,
## or with no plan on the side yet, they shoot by their stance (false).
static func _shooter_waits(world, defs, e, al: Array, fo: Array) -> bool:
	var keeper = null
	for a in [e] + al:
		if a.combat.has("as") and int(a.combat.as.get("at", -1)) >= int(world.time) - 2 * int(defs.config.combat.round_seconds):
			keeper = a
			break
	if keeper == null or String(keeper.combat.as.get("p", "go")) == "go":
		e.combat.erase("assault")
		return false
	var c: Dictionary = e.combat
	c["assault"] = String(keeper.combat.as.p)
	if not in_fire(world, defs, e, fo):
		c["hold"] = true
		c["move"] = 0
		return true
	c.erase("hold")
	Combat._step_toward(world, defs, e, Vector2i(int(keeper.combat.as.x), int(keeper.combat.as.y)), 0)
	return true


## Who keeps the side's gathering: its leader while they are with it, else the first of it by id.
static func _keeper(world, defs, e, side: Array):
	var lead = Lazy.l(FORMATIONS).leader_of(world, defs, e)
	if lead != null and side.has(lead):
		return lead
	var k = e
	for a in side:
		if a.id < k.id:
			k = a
	return k


## The side's plan this game time ("gather", "off" or "go"), worked out once a time on the keeper's
## `as` {p, x, y, since, at, off}.
static func _phase(world, defs, keeper, side: Array, fo: Array, far: int) -> String:
	var c: Dictionary = keeper.combat
	var st: Dictionary = c.get("as", {})
	if int(st.get("at", -1)) == int(world.time):
		return String(st.p)
	var p := String(st.get("p", ""))
	if side.size() < 2:
		p = "go"   # one alone has nobody to gather with or wait for: in
	if p != "go":
		for a in side:
			for f in fo:
				if Combat.dist(f.pos, a.pos) <= 1:
					p = "go"   # one of them is hand to hand: all in
		for a in side:
			if String(a.combat.get("assault", "")) == "go":
				p = "go"   # (a keeper who has just taken over keeps the side's word)
	if p == "":
		var spot := _gather_spot(world, side, fo, far)
		st = {"p": "gather", "x": spot.x, "y": spot.y, "since": int(world.time)}
		p = "gather"
	var spot := Vector2i(int(st.get("x", keeper.pos.x)), int(st.get("y", keeper.pos.y)))
	if p == "gather":
		var gathered := true
		for a in side:
			if Combat.dist(a.pos, spot) > GATHER_WITHIN:
				gathered = false
		if gathered or int(world.time) - int(st.since) >= GATHER_MOST:
			p = "off" if _cautious(world, defs, keeper, side, fo) else "go"
			st["off"] = int(world.time)
	if p == "off":
		var out := int(world.time) - int(st.get("off", world.time)) >= STAND_OFF_MOST
		for a in side:
			if in_fire(world, defs, a, fo) or fo.any(func(f): return Combat.dist(f.pos, a.pos) <= 2):
				out = true   # the defenders came out: in reach of them, or at them
		if out:
			p = "go"
	st["p"] = p
	st["at"] = int(world.time)
	c["as"] = st
	return p


## Out of reach of every shot: the side's middle, or (in reach there) the way back from the
## nearest shooter, `far` + RANGE_MARGIN tiles off it, on ground that can be stood on.
static func _gather_spot(world, side: Array, fo: Array, far: int) -> Vector2i:
	var sum := Vector2.ZERO
	for a in side:
		sum += Vector2(a.pos)
	var mid := Vector2i((sum / float(side.size())).round())
	var near = nearest(mid, fo)
	var want := far + RANGE_MARGIN
	var spot := mid
	if near != null and Combat.dist(near.pos, mid) < want:
		var away := Vector2(mid - near.pos)
		if away == Vector2.ZERO:
			away = Vector2(1, 0)
		away = away / maxf(absf(away.x), absf(away.y))   # a step of one, Chebyshev
		spot = near.pos + Vector2i((away * float(want)).round())
	spot = Vector2i(clampi(spot.x, 0, world.map.width - 1), clampi(spot.y, 0, world.map.height - 1))
	for rad in 6:
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var q := spot + Vector2i(dx, dy)
				if world.map.in_bounds(q) and world.map.walkable(q) and world.structure_at(q) == null:
					return q
	return mid


## A side that would rather wait for the defenders: a timid keeper, or weaker (all of it, its
## shooters too) than its foes.
static func _cautious(world, defs, keeper, side: Array, fo: Array) -> bool:
	if Traits.has(defs, keeper, "timid"):
		return true
	var ours := 0.0
	for a in [keeper] + allies(world, keeper):   # (its shooters too: the whole side weighs itself)
		if able(a):
			ours += power(world, defs, a)
	var theirs := 0.0
	for f in fo:
		theirs += power(world, defs, f)
	return ours < theirs
