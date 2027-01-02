extends RefCounted
## 1.6 (strangers_unease; the designer: "it affects the Safety need of the local villagers, and if safety gets low
## enough with... "unknowns?" around, they go and give you a warning to leave. If you ignore the warning,
## depending on what kind of village it is, they might attack you"): a stranger whose business people can't explain.
##
## What sets it off (`_at_it`, `cast`): somebody of another village, in a lived-in village, studying a building,
## working at a spell or casting one, or hanging about a store: beside the same one two hours running with
## nobody spoken to or traded with. Walking in, walking through, sleeping, and hunting never do. Those of the
## village awake within SEE tiles saw it, and each remembers it of that stranger (`ai.unease` {id: [tenths, when]},
## at most MOST), gone in FADE_DAYS.
##
## How uneasy it makes somebody (`of`) is what they saw x what they think of the stranger now: nothing from
## someone they like (LIKED), half again as much from someone they don't, and half again if they have heard that
## this one makes people uneasy (Repute's `prier`, the name). So trading, talking, and helping are the
## cover, with no rule for it. It is a part of the Safety need, "a stranger about", while the stranger is there.
##
## What people do (`hour`; the stranger's `ai.prying` {p, t, asked, why}):
##   1. the most uneasy of those who saw, at ASK_AT, comes over and asks their business (`asked_business`);
##   2. at it again after that, at TELL_AT: told to leave (Bent's UNWELCOME with `pry`, BARRED_DAYS; the player's to
##      say where they head the village: Expel's card);
##   3. still there GRACE after: a village with a bold head, or of fighting ways, sets on them (`sets_on`, Bent._set_on); any
##      other shuts its doors to them (Doors) and watches its stores (Theft.watchers).
## Never set on without 1 and 2 first.
##
## The same for the player's own village: a stranger who pries there, a band's scout among them (systems/scouts.gd).
##
## Driven by: Safety, the villagers'. Over-optimised: learning every building by staring at it gets one sent away,
## and known for it; a village that sends off all it doesn't know hears no news and gets no trade.
## Ties and cost: Standing.safety, Bent's bans, Expel, Repute, Theft, and Doors. Once an hour, near the player: a look at
## who is on the wrong village's ground, and only if somebody is, at who could see them. Nothing in the day step.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const BENT := "res://sim/systems/bent.gd"
const EXPEL := "res://sim/systems/expel.gd"

const KEY := "unease"            # on whoever saw: {stranger's id: [tenths (whole numbers save the same), when]}
const PRYING := "prying"         # on the stranger: {p, t: last seen at it, asked: when, why, s: the store stood by, sn: hours by it}
const SEE := 8                   # tiles, as a theft is seen
const NEAR_STORE := 3
const STORE_HOURS := 2           # hours running beside the same store before it is noticed
const WORTH := {"study": 7.0, "magic": 9.0, "store": 7.0, "scout": 9.0}   # an hour of it, seen
const MOST := 30.0
const FADE_DAYS := 3
const LIKED := 25.0              # thought this well of, a stranger may do as they like
const ILL := 1.5                 # the most dislike makes of it, and what a name for it does
const ASK_AT := 6.0
const TELL_AT := 12.0
const GRACE := Clock.HOUR        # told to go, the time they have to
const BARRED_DAYS := 5
const WARLIKE := 0.2             # a village this much given to fighting sets on them
const SPOKE := ["chatted", "traded", "gift", "asked_news", "round_dealt", "lent_a_hand"]
const NONE := {}


## How uneasy `x` makes `o` now, in points of Safety.
static func of(world, o, x_id: int) -> float:
	var u: Array = o.ai.get(KEY, NONE).get(str(x_id), [])
	if u.size() < 2:
		return 0.0
	var left := 1.0 - float(world.time - int(u[1])) / float(FADE_DAYS * Clock.DAY)
	if left <= 0.0:
		return 0.0
	var feel := clampf(1.0 - Social.opinion(world, o.id, x_id) / LIKED, 0.0, ILL)
	return float(u[0]) / 10.0 * left * feel


## What strangers about take from `o`'s Safety: those now on their village's ground.
static func on_mind(world, o) -> float:
	if not o.ai.has(KEY):
		return 0.0
	var home := Places.home_id(world, o)
	var v := 0.0
	for k in o.ai[KEY]:
		var x = world.entities.get(int(k))
		if x != null and x.alive and x.pos != null and String(world.map.place_at(x.pos).get("id", "")) == home:
			v += of(world, o, x.id)
	return minf(v, MOST)


## Those of `pid` who could see `x` now, the player left out.
static func _saw(world, pid: String, x) -> Array:
	return Lazy.l("res://sim/systems/theft.gd").watchers(world, pid, x.pos, x.id, null, SEE)[0].filter(func(o): return o.id != world.pc and o.kind == "person")


## The village whose ground `x` is a stranger on: "" for none.
static func _strange_ground(world, x) -> String:
	if x.pos == null or x.kind != "person" or x.hostile or x.ai.has("undead") or x.ai.has("raid"):
		return ""
	var pid := String(world.map.place_at(x.pos).get("id", ""))
	if pid == "" or not world.place_ids.has(pid) or pid == Places.home_id(world, x):
		return ""
	return pid


## What `x` is doing that nobody there could explain: a key of WORTH, or "".
static func _at_it(world, defs, x, pid: String) -> String:
	if x.ai.has("scout"):
		return "scout" if String(x.ai.scout.stage) == "looking" else ""
	if x.action != null and x.action.type == "study":
		return "study"
	if x.action != null and x.action.type == "experiment":
		return "magic"
	if _on_business(x) or (x.action != null and x.action.type == "sleep"):
		_leave_store(x)
		return ""
	var by := -1
	for s in Places.stores(world, defs, Places.area(world, pid)):
		if maxi(absi(int(s.pos[0]) - x.pos.x), absi(int(s.pos[1]) - x.pos.y)) <= NEAR_STORE:
			by = int(s.id)
			break
	if by < 0 or _spoke(world, x):
		_leave_store(x)
		return ""
	var p: Dictionary = x.ai.get(PRYING, NONE).duplicate()
	p["sn"] = int(p.get("sn", 0)) + 1 if int(p.get("s", -1)) == by else 1
	p["s"] = by
	x.ai[PRYING] = p
	return "store" if int(p.sn) >= STORE_HOURS else ""


static func _leave_store(x) -> void:
	if x.ai.has(PRYING) and x.ai[PRYING].has("s"):
		x.ai[PRYING].erase("s")
		x.ai[PRYING].erase("sn")
		if x.ai[PRYING].is_empty():
			x.ai.erase(PRYING)


## A villager there for a reason everybody can see: a trader, a carrier, a caller, one of a band.
static func _on_business(x) -> bool:
	for k in ["trader", "round", "escort", "cure", "calling", "commit", "follow", "sally", "tithe", "settling"]:
		if x.ai.has(k):
			return true
	return false


## Whether `x` has spoken to or traded with anybody in the last hour.
static func _spoke(world, x) -> bool:
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < world.time - Clock.HOUR:
			return false
		if String(ev.kind) in SPOKE and ev.who.any(func(id): return int(id) == x.id):
			return true
	return false


## A cast seen in a village not the caster's own (Magic, after it is paid).
static func cast(world, defs, x) -> void:
	if world.skipping or x == null or x.tier != 1:
		return
	var pid := _strange_ground(world, x)
	if pid != "":
		seen_at(world, defs, x, pid, "magic")


## Once a game hour (Sim, after Bent's).
static func hour(world, defs) -> void:
	if world.skipping:
		return
	for x in world.living_people():
		if x.tier != 1:
			continue
		var pid := _strange_ground(world, x)
		if pid == "":
			if x.ai.has(PRYING) and world.time - int(x.ai[PRYING].get("t", 0)) > FADE_DAYS * Clock.DAY:
				x.ai.erase(PRYING)
			continue
		var what := _at_it(world, defs, x, pid)
		if what != "":
			seen_at(world, defs, x, pid, what)


## `x` seen at `what` in `pid`: remembered by those who saw, and what comes of it.
static func seen_at(world, defs, x, pid: String, what: String) -> void:
	var saw := _saw(world, pid, x)
	if saw.is_empty():
		return
	var Repute = Lazy.l("res://sim/systems/repute.gd")
	var top = null
	var tv := 0.0
	for o in saw:
		var all: Dictionary = o.ai.get(KEY, NONE).duplicate()
		var was: Array = all.get(str(x.id), [0, world.time])
		var left := maxf(0.0, float(was[0]) / 10.0 * (1.0 - float(world.time - int(was[1])) / float(FADE_DAYS * Clock.DAY)))
		var add: float = float(WORTH[what]) * (ILL if Repute.heard_as(world, o, x.id, "prier") >= 5.0 else 1.0)
		all[str(x.id)] = [roundi(minf(MOST, left + add) * 10.0), int(world.time)]
		for k in all.keys():   # (what has faded, forgotten)
			if world.time - int(all[k][1]) > FADE_DAYS * Clock.DAY:
				all.erase(k)
		o.ai[KEY] = all
		var v := of(world, o, x.id)
		if v > tv:
			tv = v
			top = o
	var p: Dictionary = x.ai.get(PRYING, NONE).duplicate()
	if String(p.get("p", pid)) != pid or world.time - int(p.get("t", world.time)) > FADE_DAYS * Clock.DAY:
		p = {}
	p.merge({"p": pid, "t": world.time, "why": what}, true)
	x.ai[PRYING] = p
	if top == null or Lazy.l(BENT).banned_from(world, x, pid):
		return
	if not p.has("asked"):
		if tv >= ASK_AT:
			p["asked"] = world.time
			if x.id == world.pc:
				Lazy.l("res://sim/systems/asks.gd")._walk_over(world, top)
			world.record("asked_business", [top.id, x.id], {"place": pid, "why": what}, x.id == world.pc)
			if what == "scout":
				Lazy.l("res://sim/systems/scouts.gd").noticed(world, defs, x, top, pid)
		return
	if tv >= TELL_AT and world.time > int(p.asked):
		if Lazy.l(EXPEL).player_decides(world, defs, pid, x):
			Lazy.l(EXPEL).ask(world, defs, x, pid, {"pry": what, "lives": false})
		else:
			tell(world, defs, x, pid, what, top)


## `x` is told to leave `pid` (by `by`) for prying there: barred for BARRED_DAYS.
static func tell(world, _defs, x, pid: String, what: String, by) -> void:
	x.ai[Lazy.l(BENT).UNWELCOME] = {"p": pid, "n": 1, "t": world.time, "out": 1, "pry": 1, "until": world.time + BARRED_DAYS * Clock.DAY}
	x.ai.erase(PRYING)
	var pc = world.pc_entity()
	world.record("told_to_leave", [by.id if by != null else -1, x.id], {"place": pid, "pry": what, "lives": false},
			x.id == world.pc or (pc != null and Places.home_id(world, pc) == pid))


## Whether a village sets on somebody it told to go for prying (`u`, their ban): once they have had time to, and only a
## village with a bold head, or of fighting ways. True for any other ban.
static func sets_on(world, defs, pid: String, u: Dictionary) -> bool:
	if not u.has("pry"):
		return true
	if world.time < int(u.t) + GRACE:
		return false
	var head = Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, pid)
	return (head != null and head.id != world.pc and Lazy.l("res://sim/systems/traits.gd").has(defs, head, "bold")) \
			or Lazy.l(BENT).strength(world, defs, pid, "warlike") >= WARLIKE


## Whether `o` keeps an eye on the stores for `x` (Theft.watchers): uneasy enough about them to have asked.
static func wary(world, o, x_id: int) -> bool:
	return o.ai.has(KEY) and of(world, o, x_id) >= ASK_AT
