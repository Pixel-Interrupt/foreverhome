extends RefCounted
## A village's project is chosen as a swarm chooses a home (1.6, projects_by_backing; the designer: "from ants
## and bees: simple rules each, complex together").
##
## - Each day everyone at home pushes for the one thing they want most of what could be taken up
##   (Undertakings.offers), as hard as they want it: what the village is short of and leans to, by whether it
##   is the work they live for or are drawn to, and whether it answers a need of their own (`likes`). What
##   others are behind already draws them a little (SWAY).
## - The push fades by FADE a day, so what nobody wants any more is forgotten.
## - It starts once there is ENOUGH behind it for every head in the village: something all want hard in a
##   day, something wanted by half of them in a few, and something nobody much wants never.
## - Between two as good (TIE), the head's own liking settles it; and the head may still refuse what they
##   care for far less than something else (REFUSE): it is put by for a while (Undertakings.REST_DAYS).
## - The player's word is one among them: in a village they don't head they back what they like
##   (`back_project`), and heading one they see how many want each, and choose.
##
## Driven by: Purpose (the work somebody lives for), Safety, Comfort, Belonging, and Esteem (what the project
## would bring them), and what the village is short of.
## Over-optimised: a village of one mind is quick to take up its trade, runs its ground dry, and floods its
## neighbours; one split down the middle takes days to agree, and does nothing meanwhile.
## Ties and cost: Undertakings' offers, Leanings, and Longing's measure of a need. Weighed for a village once a
## day while it has no project, and every LOOK_DAYS while it has. State on the village: `ai.proj_push`, hundredths
## behind each, and `ai.proj_push_d`, the day it was last weighed; on the player `ai.proj_back`, what they are behind.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const UNDERTAKINGS := "res://sim/systems/undertakings.gd"
const LONGING := "res://sim/systems/longing.gd"
const LEANINGS := "res://sim/systems/leanings.gd"
const PROJECTS := "res://sim/systems/projects.gd"

const PUSH := "proj_push"
const PUSH_DAY := "proj_push_d"
const BACK := "proj_back"
const FADE := 0.8          # what is left of a push, a day on
const ENOUGH := 100        # hundredths behind it for each of them before it starts
const MOST := 1.0          # the hardest one person pushes in a day
const SWAY := 0.5          # how much more what everyone is behind draws somebody
const LIVES := 1.5         # the work they live for
const TIE := 0.9           # this near the most pushed for, and the head settles it
const REFUSE := 0.5        # the head refuses what they like less than this much of what they like best
const SERVES := {"feast": "belonging", "pave": "comfort", "trees": "comfort", "mend": "comfort", "drill": "safety", "raise": "comfort", "wealth": "esteem", "build": "purpose", "store": "purpose"}
const WORK := {"build": "construction", "raise": "construction", "pave": "construction", "mend": "construction", "trees": "forestry", "plant": "farming", "food": "foraging", "feast": "cooking"}
const NONE := {}

static var off := false    # (for tools: the head picks alone)
static var _skill_of := {}   # process -> skill
static var _skill_defs = null


## How much more or less than its worth to the village `e` likes a project.
static func likes(world, defs, e, p: Dictionary) -> float:
	var L = Lazy.l(LONGING)
	var sk := _skill(defs, p)
	var out := 1.0
	if sk != "":
		out = float(Lazy.l(LEANINGS).mult(e, sk)) * (LIVES if L.goal_skill(defs, e) == sk else 1.0)
		if p.has("id"):
			for pid in Lazy.l(UNDERTAKINGS).works_at(defs, p):   # (success_catches: what they have seen come home)
				out *= Lazy.l("res://sim/systems/catching.gd").mult(world, e, String(pid))
	var need := String(SERVES.get(String(p.k), ""))
	return out * (1.0 + (float(L.short_of(defs, e, need)) if need != "" else 0.0))


static func _skill(defs, p: Dictionary) -> String:
	if WORK.has(String(p.k)):
		return WORK[String(p.k)]
	var by: Array = Lazy.l(UNDERTAKINGS).works_at(defs, p) if p.has("id") else []
	if by.is_empty():
		return ""
	if _skill_defs != defs:
		_skill_defs = defs
		_skill_of = {}
	var pid := String(by[0])
	if not _skill_of.has(pid):
		_skill_of[pid] = String(defs.get_def("processes", pid).get("skill", "")) if defs.has("processes", pid) else ""
	return _skill_of[pid]


## Those of `pid` whose wants count: grown, at home in their minds, and not the player.
static func _folk(world, pid: String) -> Array:
	return Places.members(world, pid).filter(func(m): return m.kind == "person" and m.alive and m.id != world.pc and not m.in_break and not Lazy.l("res://sim/systems/children.gd").is_child(m))


## Whom of `folk` wants each of `all` most: {id: how many}. (For the player's sheet.)
static func behind(world, defs, pid: String, all: Array) -> Dictionary:
	var out := {}
	for m in _folk(world, pid):
		var b := _best(world, defs, m, all, NONE, 0.0)
		if not b.is_empty():
			out[String(b[0].id)] = int(out.get(String(b[0].id), 0)) + 1
	return out


## [the offer `e` wants most, how much], or [].
static func _best(world, defs, e, all: Array, push: Dictionary, total: float) -> Array:
	var best := []
	for o in all:
		var w := float(o.score) * likes(world, defs, e, o.p)
		if total > 0.0:
			w *= 1.0 + SWAY * float(push.get(String(o.id), 0)) / total
		if best.is_empty() or w > float(best[1]):
			best = [o, w]
	return best


## Undertakings.pick's choice, by backing: the offer to begin, or {} while nothing has enough behind it, or
## what stands (`cur`) has as much.
static func choose(world, defs, pid: String, head, cur: Dictionary) -> Dictionary:
	var U = Lazy.l(UNDERTAKINGS)
	if off:
		return U.choose(world, defs, pid, head, cur)
	var all: Array = U.offers(world, defs, pid, head)
	if all.is_empty():
		return NONE
	var push := weigh(world, defs, pid, all)
	var n := _folk(world, pid).size()
	var most := 0
	for o in all:
		most = maxi(most, int(push.get(String(o.id), 0)))
	if most < ENOUGH * n or n == 0:
		return NONE
	var up: Array = all.filter(func(o): return float(push.get(String(o.id), 0)) >= most * TIE)
	var pick: Dictionary = _best(world, defs, head, up, NONE, 0.0)[0]
	if not cur.is_empty() and (U.same(pick.p, cur) or float(push.get(String(pick.id), 0)) < float(push.get(String(cur.get("id", cur.k)), 0)) * (1.0 + float(U.SWITCH))):
		return NONE
	if refuses(world, defs, head, pick, all):
		var ai: Dictionary = U._pe(world, pid).ai
		var no: Dictionary = ai.get(U.REST, {}).duplicate()
		no[String(pick.id)] = Clock.day(world.time) + int(U.REST_DAYS)
		ai[U.REST] = no
		ai[PUSH].erase(String(pick.id))
		return NONE
	return pick


## Whether the head won't have it: food is never refused, nor the thing they like best themselves.
static func refuses(world, defs, head, o: Dictionary, all: Array) -> bool:
	if String(o.p.k) in ["food", "plant"]:
		return false
	var best := _best(world, defs, head, all, NONE, 0.0)
	return float(o.score) * likes(world, defs, head, o.p) < REFUSE * float(best[1])


## The village's push brought up to today: {id: hundredths}.
static func weigh(world, defs, pid: String, all: Array) -> Dictionary:
	var ai: Dictionary = Lazy.l(UNDERTAKINGS)._pe(world, pid).ai
	var today: int = Clock.day(world.time)
	var since: int = maxi(0, today - int(ai.get(PUSH_DAY, today - 1)))
	if since == 0:
		return ai.get(PUSH, NONE)
	var left := pow(FADE, since)
	var gain := (1.0 - pow(FADE, mini(since, int(Lazy.l(UNDERTAKINGS).LOOK_DAYS)))) / (1.0 - FADE)
	var push := {}
	var total := 0.0
	for id in ai.get(PUSH, NONE):
		var v := int(float(ai[PUSH][id]) * left)
		if v > 0:
			push[id] = v
			total += float(v)
	var add := {}
	for m in _folk(world, pid):
		var b := _best(world, defs, m, all, push, total)
		add[String(b[0].id)] = float(add.get(String(b[0].id), 0.0)) + minf(MOST, float(b[1]))
	var pc = world.pc_entity()
	if pc != null and pc.alive and pc.ai.has(BACK) and Places.home_id(world, pc) == pid and all.any(func(o): return String(o.id) == String(pc.ai[BACK])):
		add[String(pc.ai[BACK])] = float(add.get(String(pc.ai[BACK]), 0.0)) + MOST
	for id in add:
		push[id] = int(push.get(id, 0)) + roundi(100.0 * float(add[id]) * gain)
	ai[PUSH] = push
	ai[PUSH_DAY] = today
	return push


# --- the player's word -----------------------------------------------------------------------------

## Why `e` can't back `k` in the village they live in, or "".
static func back_refusal(world, defs, e, k: String) -> String:
	var pid := Places.home_id(world, e)
	if off or pid == "" or not world.place_ids.has(pid) or Places.is_group_home(pid):
		return "You have no village of your own."
	var head = Lazy.l("res://sim/systems/culture.gd")._head(world, defs, pid)
	if head == null or head.id == e.id:
		return "You head the village: choose its project."
	if k == "":
		return "" if e.ai.has(BACK) else "You're behind nothing."
	return "" if Lazy.l(UNDERTAKINGS).offers(world, defs, pid, head).any(func(o): return String(o.id) == k) else "Not now."


## Command `back_project {k}`: the player gets behind `k` ("" for nothing).
static func back(world, defs, e, k: String) -> String:
	var why := back_refusal(world, defs, e, k)
	if why == "":
		if k == "":
			e.ai.erase(BACK)
		else:
			e.ai[BACK] = k
	return why
