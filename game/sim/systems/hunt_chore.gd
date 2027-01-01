extends RefCounted
## 0.86: game loose in a village is hunted (the designer, of a rabbit asleep in a village nobody
## went for: "otherwise shit gets eaten"). Since 0.48 villagers hunted only by the gathering
## (hunt_small_game): the spawned game (rabbits, deer, boar) was the player's alone, and the
## rabbits and deer ate the crops (systems/wildlife.gd).
##
## The want (`want`, from Priorities once a game hour a household): a wild beast that is game (no
## keeper, not a companion or a feral herd's, not hostile, with something to give: its `drops`) on
## the home's ground (the area and its outskirts), alive and in the bubble's list (world.bubble():
## wild beasts live only near the player), the nearest the home's middle first. Priorities `game`
## {u, target, animal}. The chore board lists it ("A rabbit loose at home, to hunt").
## The goal (AI `hunt_game`, `SCORE` by day, one hunter a household): someone with a weapon, fit to
## fight (Combat.fit_to_fight), who doesn't keep a covenant against hunting today. In the bubble they
## walk toward it and go for it as the player does (`Combat.engage` once within Combat.NEAR, as the
## player's Attack is), and the fight is Combat's (closing in, a sling's shots); it may get away (the want stands while it is
## still at home). Away (the hourly tier: a beast seldom lives there), the hour's hunt kills it
## (`Combat._kill`: the drops, the `hunted` event, one fewer on the land).
## Parity: the player hunts the same beasts by tapping them; the chore board names the want to them too.
##
## Ties and cost: needs & intents (a household want, an AI goal shared out like any), Combat (the
## player's own hunt), Wildlife (one fewer at the crops), Covenant (a spring-hunt covenant kept).
## Cost: a look over the bubble's list once a game hour a household (a handful of entities); nothing
## a minute. No saved state beyond the goal.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const COMBAT := "res://sim/systems/combat.gd"
const SCORE := 0.36       # by day: above the household's food and fuel at their mildest, below a pressing need
const WANT_U := 0.5
const GOAL := "hunt_game"
const NONE := {}


## Whether `a` is game a village would hunt: prey that runs (a beast that turns at bay, a boar, is
## left to whoever chooses to fight it: check_help072), and not one already being hunted (a beast
## in a fight is its hunter's: the player's rabbit in the yard is theirs, nobody joins in).
static func is_game(world, defs, a) -> bool:
	if a == null or a.kind != "animal" or not a.alive or a.pos == null or a.hostile or a.persistent or int(a.owner) >= 0:
		return false
	var d: Dictionary = defs.get_def("animals", String(a.animal))
	if d.is_empty() or d.has("livestock") or d.get("drops", []).is_empty() or bool(d.get("at_bay", false)):
		return false
	return not Lazy.l(COMBAT).in_combat(world, a)


## The household's want: {u, target, animal} for the game on the home's ground nearest its middle, or {}.
static func want(world, defs, home: Rect2i) -> Dictionary:
	if home.size == Vector2i.ZERO:
		return NONE
	var best = null
	var bd := 1 << 30
	var mid := home.get_center()
	for a in world.bubble():
		if a.kind != "animal" or not is_game(world, defs, a) or not Places.on_outskirts(world, home, a.pos):
			continue
		var d: int = maxi(absi(a.pos.x - mid.x), absi(a.pos.y - mid.y))
		if d < bd or (d == bd and int(a.id) < int(best.id)):
			best = a
			bd = d
	if best == null:
		return NONE
	return {"u": WANT_U, "target": int(best.id), "animal": String(best.animal)}


## Whether `e` would go hunting for the household: armed, fit to fight, and not keeping a covenant
## against it today ("" if so, else why not, for the chore board).
static func refusal(world, defs, e) -> String:
	var C = Lazy.l(COMBAT)
	if not C.armed(defs, e):
		return "%s has no weapon to hunt with." % e.name
	if not C.fit_to_fight(world, defs, e):
		return "%s isn't fit to go after it just now." % e.name
	if Lazy.l("res://sim/systems/covenant.gd").keeps(world, defs, e, "hunt"):
		return "%s keeps the village's covenant: no hunting now." % e.name
	return ""


## Whether `e` could go for it as things stand: a beast living minute by minute about the player is hunted
## by those who are there too, on foot and in sight. (1.5; the designer: "rabbit dropped dead next to me for
## no reason": somebody across the village, living by the hour, had taken it from where they were.)
static func within_reach(world, e, target_id: int) -> bool:
	var t = world.entities.get(target_id)
	return t != null and (int(e.tier) == 1 or int(t.tier) != 1)


## Whether it is there to be hunted yet. The household's want is worked out once an hour, and by then it may
## have been killed, or be off and away: nobody sets out for that (1.6.2: they stood by a dead rabbit, or
## where one had been, till the hour was up).
static func still(world, defs, e, home: Rect2i, target_id: int) -> bool:
	var t = world.entities.get(target_id)
	return within_reach(world, e, target_id) and is_game(world, defs, t) and Places.on_outskirts(world, home, t.pos)


## The bubble's turn: to the beast and at it.
static func act(world, defs, e, target_id: int) -> void:
	var t = world.entities.get(target_id)
	var home := Places.home_area(world, e)
	if t == null or not is_game(world, defs, t) or not Places.on_outskirts(world, home, t.pos) or e.pos == null:
		return
	var C = Lazy.l(COMBAT)
	if C.dist(e.pos, t.pos) <= C.NEAR:   # (as the player's Attack: within sight of it, and the fight closes in)
		C.engage(world, defs, e, t)
		return
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var to: Vector2i = AI._free_beside(world, Rect2i(t.pos, Vector2i.ONE), e.pos)
	if to.x >= 0:
		AI._walk(world, defs, e, to)


## The hourly tier's: the hour's hunt kills it, away from the player (`within_reach`).
static func hour(world, defs, e, target_id: int) -> void:
	var t = world.entities.get(target_id)
	if not within_reach(world, e, target_id) or not is_game(world, defs, t) or not Places.on_outskirts(world, Places.home_area(world, e), t.pos):
		return
	Lazy.l(COMBAT)._kill(world, defs, e, t)
