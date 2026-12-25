extends RefCounted
## 0.56: partners from far away (playtest: "I partnered up with Brida the trader and she didn't
## stick around. Realistic I guess, but I didn't have the option of asking her to stay at the
## homestead. Maybe that should be an option but make it more difficult for people who come from
## distant villages as they don't know the area or something? ... Please also decide how to
## handle me having a partner that might never come back.")
##
## One rule for everyone, the player and villagers alike, and every part of it a continuous
## function of the world as it stands:
##
##  - **How far from home** (`strangeness`, 0..1): the days of road between where they live and
##    where they are asked to live. A far place's are its `days`; a map village's are the tiles
##    between the two areas over a day's walk (`walk_hours_a_day` at the clock's walking pace).
##    Within `known_days` of home is the country they know (nothing to it); past that it is
##    d / (d + `half_days`). A neighbour of Brackenford's is 0; a trader five days from home ~0.7.
##  - **Asking them to come and live with you** (Requests' `move_in`, now open to traders and
##    far folk): the regard needed is MOVE_IN_OPINION + `regard_far` x strangeness; the answer is
##    a roll on `chance`: their honour chance x (1 - `chance_far` x strangeness), plus `weigh` x
##    (what draws them here - what holds them there). Here: how the home would provide for one
##    more (Moving.provision) and the bond with the asker (`partner_pull`, `friend_pull`). There:
##    their home's provision and ties (Moving's), or for a far place its store (food days a head)
##    with a bed and hearth taken as read (`far_bed_fire`) and the ties of a life left behind
##    (`far_ties`). So a trader from a hungry place, asked by a partner with a bed and a full
##    store, is likely to say yes; a well-fed stranger rarely.
##  - **Settling in** (`ai.settling` {from, at, s, by}: whole numbers): for `settle_days` x
##    strangeness days, homesickness u = strangeness x (1 - the share of that time gone) drains
##    `homesick_belonging` x u of belonging a day and weighs on the mood; each day they may go
##    home with chance `leave_rate` x u x (1 - content)³, content being how belonging is met,
##    what they think of whoever asked them, and how home provides. Kept company, fed and warm,
##    they stay; neglected, a real share leave again. Far folk walk back to their gate.
##  - **Apart** (every partner bond): `state.met` is when they were last together (living under
##    one home counts every day; a chat, a call, a partner come back down the road). Past
##    `cool_days` apart regard cools (`cool_per_day` both ways, and the player is told once);
##    past `lapse_days` the partnership fades without blame (bond_ended "faded", told plainly).
##    A partner may also be let go without blame once they are apart (command `end_partner`).
##  - **A partner who lives beyond the map** (a trader who left with a partner on the map): kept
##    as an entity that is not alive, with `ai.left` {to: "far", far, home, t} (the exodus's
##    form: no position, nothing buries them, their pack gone home with them), their bonds and
##    regard kept. Their place sends its traders (1 + `abroad_trader_mult`) x as often, and its
##    next trader is them (`comes_back`): alive again at the gate, on a trader's round, the
##    meeting counted. A partner at another village on the map calls on the player oftener than
##    a friend does (Kindness.day: PARTNER_CALL_*); villagers apart see each other now and then
##    (`visit_chance`), and ask each other to come and live together (`ask_per_day`), by the
##    same chances as the player's asking.
##
## Live (Night's world-wide job "settling", Sim._day_turn) and in the day step (Chronicle.day).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")

const KEY := "settling"
const FAR := "far"          # ai.left.to for someone gone home beyond the map
const MOVE_IN_OPINION := 50.0   # (Requests.MOVE_IN_OPINION: the regard to consider moving at all)

const DEFAULTS := {
	"known_days": 0.5, "half_days": 2.0, "walk_hours_a_day": 8.0,
	"regard_far": 30.0, "chance_far": 0.6, "weigh": 0.5,
	"partner_pull": 0.3, "friend_pull": 0.15, "far_ties": 0.3, "far_bed_fire": 0.4,
	"settle_days": 40.0, "homesick_belonging": 20.0, "homesick_mood": 12.0, "leave_rate": 0.15,
	"cool_days": 28, "lapse_days": 56, "cool_per_day": 0.5,
	"visit_chance": 0.2, "ask_per_day": 0.25, "abroad_trader_mult": 1.0,
}


static func cfg(defs) -> Dictionary:
	var c: Dictionary = defs.config.get("partners", {})
	return c if not c.is_empty() else DEFAULTS


static func _f(defs, k: String) -> float:
	return float(cfg(defs).get(k, DEFAULTS[k]))


# --- distance -------------------------------------------------------------------------------

## Where `e` lives as far as this goes: {kind: "map", place} | {kind: "far", far, name, days} |
## {kind: "none"}. A trader's home is their far place; so is a partner gone home beyond the map.
static func home_of(world, e) -> Dictionary:
	var h := Places.home_id(world, e)
	if h != "" and world.place_ids.has(h):
		return {"kind": "map", "place": h}
	var far_id := -1
	if e.ai.has("trader"):
		far_id = int(e.ai.trader.get("from", -1))
	elif e.ai.has("left") and String(e.ai.left.get("to", "")) == FAR:
		far_id = int(e.ai.left.get("far", -1))
	if far_id >= 0:
		var p = Lazy.l("res://sim/systems/far.gd").place_by_id(world, far_id)
		if p != null:
			return {"kind": "far", "far": far_id, "name": String(p.name), "days": float(p.days)}
	return {"kind": "none"}


## Days of road from `e`'s home to the map place `to`.
static func days_from(world, defs, e, to: String) -> float:
	var h := home_of(world, e)
	match String(h.kind):
		"far":
			return float(h.days)
		"map":
			if String(h.place) == to:
				return 0.0
			var a: Vector2i = Places.area(world, String(h.place)).get_center()
			var b: Vector2i = Places.area(world, to).get_center()
			var tiles: float = Vector2(a).distance_to(Vector2(b))
			var a_day: float = _f(defs, "walk_hours_a_day") * 3600.0 / maxf(1.0, float(defs.config.clock.tile_walk_seconds))
			return tiles / maxf(1.0, a_day)
	return 0.0


## 0..1: how strange the country about `to` is to `e` (0 within the days they know).
static func strangeness(world, defs, e, to: String) -> float:
	var d := maxf(0.0, days_from(world, defs, e, to) - _f(defs, "known_days"))
	return d / (d + maxf(0.01, _f(defs, "half_days")))


## The regard `target` needs of `asker` to think of living at `to`.
static func regard_needed(world, defs, target, to: String) -> float:
	return MOVE_IN_OPINION + _f(defs, "regard_far") * strangeness(world, defs, target, to)


## Words for how far from home they'd be, for a refusal ("" when it doesn't come into it).
static func far_words(world, defs, target, to: String) -> String:
	var s := strangeness(world, defs, target, to)
	if s <= 0.0:
		return ""
	var h := home_of(world, target)
	var days := days_from(world, defs, target, to)
	var from := String(h.get("name", "")) if String(h.kind) == "far" else Places.label(world, String(h.get("place", "")))
	var road := ("%d days' road" % roundi(days)) if days >= 1.5 else ("a day's road" if days >= 0.75 else "half a day's walk")
	return "%s is %s from here and doesn't know these parts" % [from if from != "" else "home", road]


# --- the asking -------------------------------------------------------------------------------

## What draws `target` to `asker`'s home `to`: how it would provide for one more, and the bond.
static func pull_here(world, defs, asker, target, to: String) -> float:
	var Moving = Lazy.l("res://sim/systems/moving.gd")
	world._defs = defs
	var p: float = float(Moving.provision(world, defs, to, target, false).score)
	if not Social.bonds_between(world, asker.id, target.id, "partner").is_empty():
		p += _f(defs, "partner_pull")
	elif not Social.bonds_between(world, asker.id, target.id, "friend").is_empty():
		p += _f(defs, "friend_pull")
	return p


## What holds `target` where they live: Moving's provision and ties, or a far place's store and a
## life left behind there.
static func hold_there(world, defs, target) -> float:
	var h := home_of(world, target)
	match String(h.kind):
		"map":
			var Moving = Lazy.l("res://sim/systems/moving.gd")
			world._defs = defs
			return float(Moving.provision(world, defs, String(h.place), target, true).score) + float(Moving.ties(world, target, String(h.place)))
		"far":
			var Far = Lazy.l("res://sim/systems/far.gd")
			var Moving = Lazy.l("res://sim/systems/moving.gd")
			var p = Far.place_by_id(world, int(h.far))
			var food: float = Moving.W_FOOD * clampf(Far.food_days(p) / Moving.FOOD_DAYS_FULL, 0.0, 1.0) if p != null else 0.0
			return _f(defs, "far_bed_fire") + food + _f(defs, "far_ties")
	return 0.0


## The chance `target` says yes to coming to live at `asker`'s home now (the refusal aside).
static func chance(world, defs, asker, target) -> float:
	var to := Places.home_id(world, asker)
	var s := strangeness(world, defs, target, to)
	var c: float = Social.honour_chance(world, target.id, asker.id) * (1.0 - _f(defs, "chance_far") * s)
	c += _f(defs, "weigh") * (pull_here(world, defs, asker, target, to) - hold_there(world, defs, target))
	return clampf(c, 0.02, 0.95)


## `target` comes to live at `asker`'s home: the home bond, a bed, and (a trader) the round given
## up; homesick for a while if their home was far. The caller has rolled for it.
static func settle(world, defs, asker, target) -> void:
	var to := Places.home_id(world, asker)
	var h := home_of(world, target)
	var s := strangeness(world, defs, target, to)
	var from := String(h.place) if String(h.kind) == "map" else ("far:%d" % int(h.far) if String(h.kind) == "far" else "")
	for b in Social.bonds_of(world, target.id, "home"):
		Social.end(world, b, "moved")
	Social.form(world, "home", target.id, world.place_ids[to])
	var area := Places.area(world, to)
	var bed := Places.free_bed(world, defs, area, target)
	target.bed = bed if bed.x >= 0 else null
	for k in ["goal", "next_think", "idle_until", "visit"]:
		target.ai.erase(k)
	target.ai["moved_at"] = world.time
	if target.ai.has("trader"):
		_end_round(world, defs, target, h)
	if target.tier >= 2:
		target.pos = area.get_center()
		target.action = null
	if s > 0.0:
		target.ai[KEY] = {"from": from, "at": world.time, "s": roundi(s * 1000.0), "by": asker.id}
	var mi := {"from": from, "to": to, "far": String(h.get("name", "")), "s": roundi(s * 100.0)}
	if Lazy.l("res://sim/systems/bent.gd").banned_from(world, target, to):
		mi["banned"] = 1   # 0.99 (playtest: Fintan brought Caireann back to the village that drove her out): the screen says so
	world.record("moved_in", [target.id, asker.id], mi, true)


## A trader who stays: the round is over; they are of the map now (`from_far`, as a migrant is),
## and their place has one fewer.
static func _end_round(world, defs, e, h: Dictionary) -> void:
	var Far = Lazy.l("res://sim/systems/far.gd")
	e.ai.erase("trader")
	e.persistent = true
	if String(h.kind) == "far":
		e.ai["from_far"] = String(h.name)
		var p = Far.place_by_id(world, int(h.far))
		if p != null:
			p["people"] = maxi(0, int(p.people) - 1)
	if int(world.far.get("trader", {}).get("id", -1)) == e.id:
		world.far.trader = {}
	Lazy.l("res://sim/systems/combat.gd").leave_combat(world, e)
	e.action = null


# --- partners apart ---------------------------------------------------------------------------

## The partner of `e` who has gone home beyond the map (an entity, not alive), or null.
static func partner_away(world, e):
	for b in Social.bonds_of(world, e.id, "partner"):
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and abroad(o):
			return o
	return null


static func abroad(e) -> bool:
	return e != null and not e.alive and e.ai.has("left") and String(e.ai.left.get("to", "")) == FAR


## Whether the two partners of `b` share a home now (living together: nothing to be apart from).
static func together(world, b: Dictionary) -> bool:
	var x = world.entities.get(int(b.a))
	var y = world.entities.get(int(b.b))
	if x == null or y == null or not x.alive or not y.alive:
		return false
	var hx := Places.home_id(world, x)
	return hx != "" and hx == Places.home_id(world, y)


## When the partners of `b` were last together (game seconds).
static func last_met(b: Dictionary) -> int:
	return int(b.get("state", {}).get("met", b.get("since", 0)))


static func met(world, b: Dictionary) -> void:
	if not b.has("state") or not (b.state is Dictionary):
		b["state"] = {}
	b.state["met"] = world.time
	b.state.erase("cooled")


## A meeting of `a` and `b` (a chat, a call, a partner back): their partnership's clock is reset.
static func meeting(world, a: int, b: int) -> void:
	for bd in Social.bonds_between(world, a, b, "partner"):
		met(world, bd)


## Days the partners of `b` have been apart (0 while they live together).
static func days_apart(world, b: Dictionary) -> int:
	if together(world, b):
		return 0
	return maxi(0, (world.time - last_met(b)) / Clock.DAY)


## Why the player can't let `other` go now ("" if they can): only a partner who lives apart.
static func let_go_refusal(world, pc, other) -> String:
	if other == null:
		return "Let go of whom?"
	var bs := Social.bonds_between(world, pc.id, other.id, "partner")
	if bs.is_empty():
		return "%s isn't your partner." % other.name
	if together(world, bs[0]):
		return "You live together: there's nobody to let go."
	return ""


## Ends the partnership of `a` with `other`, without blame (no regard lost either way).
static func let_go(world, defs, a, other) -> String:
	var why := let_go_refusal(world, a, other)
	if why != "":
		return why
	for b in Social.bonds_between(world, a.id, other.id, "partner"):
		Social.end(world, b, "parted")
	_forget_if_gone(world, other)
	return ""


## Someone beyond the map with no partner left on it is let go by the map too: their other
## bonds and the regard of and about them (as the city's leavers are). The entity stays, so
## the stories still name them.
static func _forget_if_gone(world, e) -> void:
	if not abroad(e) or not Social.bonds_of(world, e.id, "partner").is_empty():
		return
	for b in Social.bonds_of(world, e.id).duplicate():
		world.bonds.erase(b)
	world.touch_bonds()
	world._home_cache = {}
	for k in world.opinions.keys():
		if k.x == e.id or k.y == e.id:
			world.opinions.erase(k)


# --- beyond the map ----------------------------------------------------------------------------

## Far._depart: a trader going home who leaves a partner on the map is kept, not forgotten.
static func keeps(world, e) -> bool:
	for b in Social.bonds_of(world, e.id, "partner"):
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and o.alive:
			return true
	return false


## The trader `e` has reached their gate and gone home to far place `p` (their pack has left the
## ledger already): kept beyond the map, their partner told.
static func go_abroad(world, defs, e, p: Dictionary) -> void:
	e.inventory = []
	e.ai.erase("trader")
	e.ai.erase(KEY)
	for k in ["goal", "next_think", "idle_until", "visit", "commit", "calling"]:
		e.ai.erase(k)
	e.ai["left"] = {"to": FAR, "far": int(p.id), "home": String(p.name), "t": world.time}
	e.persistent = true
	e.action = null
	e.bed = null
	e.pos = null
	e.tier = 2
	e.t2 = {}
	e.combat = {}
	e.died = world.time
	e.cause = "left"
	e.alive = false
	world._home_cache = {}
	world._ids_cache = []
	for b in Social.bonds_of(world, e.id, "partner"):
		met(world, b)   # (they were together until today)
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and o.alive:
			world.record("partner_away", [o.id, e.id], {"far": int(p.id), "home": String(p.name), "gate": String(p.gate), "days": int(p.days)}, true)


## Far._arrive: the partner of someone on the map who lives at `p` is the trader who comes (the
## first by id), or null.
static func comes_back(world, p: Dictionary):
	for id in world.entity_ids():
		var e = world.entities[id]
		if abroad(e) and int(e.ai.left.get("far", -1)) == int(p.id) and keeps(world, e):
			return e
	return null


## ...and is alive again at the gate (the caller makes them a trader on their round).
static func revive(world, defs, e, gate: Vector2i, p: Dictionary) -> void:
	e.ai.erase("left")
	e.died = 0
	e.cause = ""
	e.alive = true
	e.hp = e.hp_max
	e.combat = {}
	e.action = null
	e.injuries = []
	e.conditions = []
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	e.pos = gate
	world._home_cache = {}
	world._ids_cache = []
	for b in Social.bonds_of(world, e.id, "partner"):
		met(world, b)
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and o.alive:
			world.record("partner_back", [o.id, e.id], {"home": String(p.name), "gate": String(p.gate), "far": int(p.id)}, true)


## How much more often far place `p` sends its traders: someone's partner lives there.
static func trader_mult(world, defs, p: Dictionary) -> float:
	return 1.0 + _f(defs, "abroad_trader_mult") if comes_back(world, p) != null else 1.0


## The day step's abstract visit from `p` counts as the partner having come.
static func visited_abstract(world, p: Dictionary) -> void:
	var e = comes_back(world, p)
	if e == null:
		return
	for b in Social.bonds_of(world, e.id, "partner"):
		met(world, b)


# --- the day ------------------------------------------------------------------------------------

static func day(world, defs) -> void:
	world._defs = defs
	_settling_in(world, defs)
	_apart(world, defs)


## Those settling in: homesick a while, and some go home again.
static func _settling_in(world, defs) -> void:
	for e in world.living_people().duplicate():
		if not e.ai.has(KEY) or not e.alive:
			continue
		var st: Dictionary = e.ai[KEY]
		var s := float(st.get("s", 0)) / 1000.0
		var period: float = maxf(1.0, _f(defs, "settle_days") * s) * Clock.DAY
		var gone := float(world.time - int(st.get("at", world.time)))
		if gone >= period or s <= 0.0:
			e.ai.erase(KEY)
			world.record("settled_in", [e.id], {"to": Places.home_id(world, e)}, true)
			continue
		var u: float = s * (1.0 - gone / period)
		e.needs["belonging"] = clampf(float(e.needs.get("belonging", 100.0)) - _f(defs, "homesick_belonging") * u, 0.0, 100.0)
		Social.add_moodlet(world, e, -roundf(_f(defs, "homesick_mood") * u), 26.0, "homesick")
		var by = world.entities.get(int(st.get("by", -1)))
		var regard: float = clampf(Social.opinion(world, e.id, by.id) / 100.0, 0.0, 1.0) if by != null and by.alive else 0.0
		var home := Places.home_id(world, e)
		var prov: float = 0.0
		if home != "":
			prov = clampf(float(Lazy.l("res://sim/systems/moving.gd").provision(world, defs, home, e, true).score), 0.0, 1.0)
		var content: float = 0.4 * float(e.needs.get("belonging", 100.0)) / 100.0 + 0.3 * regard + 0.3 * prov
		var leave: float = _f(defs, "leave_rate") * u * pow(1.0 - clampf(content, 0.0, 1.0), 3.0)
		if world.rng.randf() < leave:
			go_home(world, defs, e)


## `e` couldn't settle: back where they came from (a map village, or their road home beyond the
## map: a trader's last leg, to their gate). Their bonds stay; they are apart now.
static func go_home(world, defs, e) -> void:
	var st: Dictionary = e.ai.get(KEY, {})
	e.ai.erase(KEY)
	var from := String(st.get("from", ""))
	var was := Places.home_id(world, e)
	if from.begins_with("far:"):
		var Far = Lazy.l("res://sim/systems/far.gd")
		var p = Far.place_by_id(world, int(from.trim_prefix("far:")))
		if p != null:
			for b in Social.bonds_of(world, e.id, "home"):
				Social.end(world, b, "moved")
			e.bed = null
			p["people"] = int(p.people) + 1
			var gate: Vector2i = Far.gate_pos(world, defs, String(p.gate))
			e.ai["trader"] = {"from": int(p.id), "home": String(p.name), "gate": String(p.gate), "stops": [], "at": 0, "stage": "leaving",
					"until": 0, "spot": [gate.x, gate.y], "kit": {}, "homeward": 1}
			for k in ["goal", "next_think", "idle_until"]:
				e.ai.erase(k)
			world.record("went_home", [e.id], {"from": was, "to": String(p.name), "far": int(p.id), "why": "homesick"}, true)
			return
	if from != "" and world.place_ids.has(from):
		Lazy.l("res://sim/systems/moving.gd").move(world, defs, e, from, "homesick")   # (event `moved`, why homesick)


## Every partnership: together, it is met today; apart, villagers see each other now and then
## and ask each other to come and live together; past cool_days it cools, past lapse_days it fades.
static func _apart(world, defs) -> void:
	var cool := int(_f(defs, "cool_days"))
	var lapse := int(_f(defs, "lapse_days"))
	for b in world.bonds.duplicate():
		if b.type != "partner" or not world.bonds.has(b):
			continue
		if not (b.get("state") is Dictionary):
			b["state"] = {}
		if together(world, b) or not b.state.has("met"):
			met(world, b)   # (0.56: a partnership from before has its clock started today, not from its forming)
			continue
		var x = world.entities.get(int(b.a))
		var y = world.entities.get(int(b.b))
		if x == null or y == null or (not x.alive and not abroad(x)) or (not y.alive and not abroad(y)):
			continue   # (one of them is dead: the bond's end is the death's business)
		if x.alive and y.alive and x.id != world.pc and y.id != world.pc:
			_villagers_apart(world, defs, b, x, y)
			if not world.bonds.has(b) or together(world, b):
				continue
		var days := days_apart(world, b)
		if days >= lapse:
			Social.end(world, b, "faded")
			for o in [x, y]:
				_forget_if_gone(world, o)
			continue
		if days >= cool:
			Social.shift(world, x.id, y.id, -_f(defs, "cool_per_day"))
			Social.shift(world, y.id, x.id, -_f(defs, "cool_per_day"))
			if not b.state.get("cooled", false):
				b.state["cooled"] = 1
				world.record("bond_cooling", [x.id, y.id], {"days": days, "lapse": lapse}, x.id == world.pc or y.id == world.pc)


## Two villagers who are partners and live apart: a visit now and then (counted, not walked:
## both are about their own lives), and one asks the other to come and live together, the
## direction the likelier yes, by the player's own rule (Requests.move_in_refusal, `chance`).
static func _villagers_apart(world, defs, b: Dictionary, x, y) -> void:
	var on_map := func(e): return e.ai.has("trader") or Places.home_id(world, e) != ""
	if not on_map.call(x) or not on_map.call(y) or x.in_break or y.in_break:
		return
	if world.rng.randf() < _f(defs, "visit_chance"):
		met(world, b)
		Social.chatted(world, defs, x.id, y.id)
	if world.rng.randf() >= _f(defs, "ask_per_day") * (2.0 if world.skipping else 1.0):
		return
	var Requests = Lazy.l("res://sim/systems/requests.gd")
	var best := []
	for pair in [[x, y], [y, x]]:
		var asker = pair[0]
		var target = pair[1]
		var to := Places.home_id(world, asker)
		if to == "" or not world.place_ids.has(to) or Places.is_group_home(to) or Places.home_id(world, target) == to:
			continue
		if Requests.move_in_refusal(world, defs, asker, target) != "":
			continue
		var c := chance(world, defs, asker, target)
		if best.is_empty() or c > float(best[2]):
			best = [asker, target, c]
	if best.is_empty():
		return
	if world.rng.randf() < float(best[2]):
		settle(world, defs, best[0], best[1])
	else:
		var asked: Dictionary = best[1].ai.get("asked_move", {})
		asked[str(best[0].id)] = world.time
		best[1].ai["asked_move"] = asked


# --- an older world ---------------------------------------------------------------------------

## 0.56, once on load: a partner who was a trader and went home before 0.56 was forgotten with
## their bonds (the player's Brida: partners with Yara on day 126, gone home to Marrowdale on day
## 127). From the record (`trader_came`, `bond_formed`, `trader_left`, and no `bond_ended`
## since), they are put back as a partner beyond the map: their name, their place, the regard
## partners have at least plus the kindnesses since, and the day they left as the day last met.
static func recover(world, defs) -> void:
	var hs = world.entities.get(world.homestead)
	if hs == null or int(hs.ai.get("partners_v", 0)) >= 1:
		return
	hs.ai["partners_v"] = 1
	var came := {}      # trader id -> trader_came event
	var paired := {}    # trader id -> [partner id, t]
	var left := {}      # name -> trader_left t (the last)
	var ended := {}     # Vector2i pair -> t
	var friends := {}   # Vector2i pair -> t
	var warmth := {}    # trader id -> regard to add (gifts and chats since partnering)
	var evs: Array = []
	var seen_ev := {}
	for ev in world.homestead_history + world.events:   # (a history-worthy event is in both lists)
		var k := "%d|%s|%s" % [int(ev.t), String(ev.kind), str(ev.who)]
		if not seen_ev.has(k):
			seen_ev[k] = true
			evs.append(ev)
	for ev in evs:
		match String(ev.kind):
			"trader_came":
				if not ev.who.is_empty():
					came[int(ev.who[0])] = ev
			"trader_left":
				left[String(ev.data.get("name", ""))] = int(ev.t)
			"bond_ended":
				if ev.who.size() > 1 and String(ev.data.get("type", "")) == "partner":
					ended[Vector2i(mini(int(ev.who[0]), int(ev.who[1])), maxi(int(ev.who[0]), int(ev.who[1])))] = int(ev.t)
	for ev in evs:
		if String(ev.kind) != "bond_formed" or ev.who.size() < 2:
			continue
		var a := int(ev.who[0])
		var b := int(ev.who[1])
		for pair in [[a, b], [b, a]]:
			if came.has(pair[0]) and not world.entities.has(pair[0]):
				var key := Vector2i(mini(a, b), maxi(a, b))
				if String(ev.data.get("type", "")) == "partner":
					paired[pair[0]] = [pair[1], int(ev.t)]
				elif String(ev.data.get("type", "")) == "friend":
					friends[key] = int(ev.t)
	var chat := float(defs.config.person.chat_opinion)
	for ev in evs:
		if String(ev.kind) in ["gift", "chatted"] and ev.who.size() > 1:
			for i in 2:
				var t := int(ev.who[i])
				if paired.has(t) and int(ev.t) >= int(paired[t][1]):
					warmth[t] = float(warmth.get(t, 0.0)) + (float(ev.data.get("warmth", 0.0)) if String(ev.kind) == "gift" else chat)
	var ids := paired.keys()
	ids.sort()
	var Far = Lazy.l("res://sim/systems/far.gd")
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	for tid in ids:
		var ev: Dictionary = came[tid]
		var partner = world.entities.get(int(paired[tid][0]))
		var name := String(ev.data.get("name", ""))
		var p = Far.place_by_id(world, int(ev.data.get("from", -1)))
		if partner == null or not partner.alive or partner.kind != "person" or p == null or not left.has(name):
			continue
		var key := Vector2i(mini(tid, partner.id), maxi(tid, partner.id))
		if ended.has(key) and int(ended[key]) > int(paired[tid][1]):
			continue
		if Fellowship.partner_of(world, partner) != null:
			continue   # (they have found someone since)
		var e = Lazy.l("res://sim/state/entity.gd").new()
		e.id = tid
		e.kind = "person"
		e.name = name
		e.persistent = true
		e.born = int(ev.t) - 35 * Clock.year_seconds(defs.config.calendar)
		e.colour = String(defs.config.far.trader.get("colour", ""))
		for n in defs.ids("needs"):
			e.needs[n] = 100.0
		for at in ["strength", "dexterity", "willpower"]:
			e.attributes[at] = 10
		for sk in defs.config.far.trader.skills:
			e.skills[sk] = float(defs.config.far.trader.skills[sk])
		world._defs = defs
		var folk := String(p.get("folk", ""))
		if folk != "":
			Lazy.l("res://sim/systems/peoples.gd").become(defs, e, folk)
		world.add(e)
		var t_left := int(left[name])
		e.ai["left"] = {"to": FAR, "far": int(p.id), "home": String(p.name), "t": t_left}
		e.alive = false
		e.died = t_left
		e.cause = "left"
		e.tier = 2
		if friends.has(key):
			var fb: Dictionary = Social.form(world, "friend", tid, partner.id, {}, true)
			fb["since"] = int(friends[key])
		var pb: Dictionary = Social.form(world, "partner", tid, partner.id, {"met": t_left}, true)
		pb["since"] = int(paired[tid][1])
		var regard := minf(100.0, Fellowship.PARTNER_AT + float(warmth.get(tid, 0.0)))
		world.opinions[Vector2i(tid, partner.id)] = regard
		if not world.opinions.has(Vector2i(partner.id, tid)) or float(world.opinions[Vector2i(partner.id, tid)]) < Fellowship.PARTNER_AT:
			world.opinions[Vector2i(partner.id, tid)] = Fellowship.PARTNER_AT
		world.record("partner_away", [partner.id, tid], {"far": int(p.id), "home": String(p.name), "gate": String(p.gate), "days": int(p.days), "recovered": 1}, true)
