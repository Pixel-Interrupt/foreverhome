extends RefCounted
## 1.7 (battle_cries): a few of those who run into a clash shout for their village ("For Thornhill!"), over their heads.
## The view's own: it reads who went in and where they live, draws no random number, and changes nothing in the world.
##
##  - **How many**: of a village's people in the fight the third to go in, the seventh, and the eleventh (`EACH`), so a
##    handful has one, and a brawl between two or three none; MOST in the whole clash. Eight against four is two or three.
##  - **Who**: whoever goes in then, unless they're timid, or the player (who says what they like).
##  - **When**: as they go in, GAP_MS apart. Only against people: nobody shouts at a wolf.
##  - A village's people have said it, till it has been quiet for QUIET hours.
##
## Driven by: who goes into a fight for a village, as the fight's own record has it ("engaged", "ally_joined").
## Over-optimised: nothing to gain by it, nobody is braver for a shout.
## Ties and cost: Combat's record, Places. A count of one village's people when somebody goes into a fight.

const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")

const EACH := 4
const MOST := 3
const GAP_MS := 2200
const STALE_MS := 9000        # a shout that has waited this long isn't made
const QUIET := 3              # hours

var _said := {}               # village -> cries of this clash, made or to come
var _last := -1               # world.time somebody last went in
var _due: Array = []          # [ms, id, words]
var _next := 0


## Somebody went into a fight (an event of the world's record).
func heard(world, ev: Dictionary, now: int) -> void:
	if not ev.kind in ["engaged", "ally_joined"] or ev.who.is_empty():
		return
	var e = world.entities.get(int(ev.who[0]))
	if e == null or e.kind != "person" or not e.alive or e.tier != 1 or e.combat.is_empty() or e.ai.has("restless"):
		return
	var foe = world.entities.get(int(e.combat.get("target", -1)))
	if foe == null or foe.kind != "person":
		return
	if _last >= 0 and world.time - _last > QUIET * Clock.HOUR or world.time < _last:
		_said.clear()
		_due.clear()
	_last = world.time
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or Places.home_id(world, foe) == home:
		return
	var n := 0
	for m in Places.members(world, home):
		if m.alive and m.tier == 1 and not m.combat.is_empty():
			n += 1
	var all := 0
	for k in _said:
		all += int(_said[k])
	if int(_said.get(home, 0)) >= (n + 1) / EACH or all >= MOST or e.id == world.pc or "timid" in e.ai.get("traits", []) or _due.any(func(d): return d[1] == e.id):
		return
	_said[home] = int(_said.get(home, 0)) + 1
	_next = maxi(now, _next)
	_due.append([_next, int(e.id), "For %s!" % Places.mid(world, home)])
	_next += GAP_MS


## Those to shout now: [[id, words]].
func due(world, now: int) -> Array:
	var out := []
	while not _due.is_empty() and now >= int(_due[0][0]):
		var d: Array = _due.pop_front()
		var e = world.entities.get(int(d[1]))
		if e != null and e.alive and not e.combat.is_empty() and not e.combat.has("flight") and now - int(d[0]) < STALE_MS:
			out.append([d[1], d[2]])
	return out
