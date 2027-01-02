extends RefCounted
## 1.6 (the designer, 2026-12-29: "trade caravans... need to be able to hire mercenaries to protect them from
## bandits"; docs/ROAD_160_PLAN.md): guards for hire.
##
##  - **Who sends for them** (`hire`, from Rounds._set_out). A village whose load would go down a road it has heard ill of
##    (Waylay.danger) reckons what it stands to lose there, the goods out or home (Waylay.at_stake) and the carrier, and what each guard more would save of it, by whether robbers would still think it worth their while. While that is
##    more than the guard asks, they hire. A quiet road goes unguarded.
##  - **Who goes** (`offers`). Grown fighters of a mercenary village, or a good fighter (`GOOD`) of any other they aren't
##    feuding with, at home, fit, and on nothing else; at least half its fighters stay. They go for the pay (their stores are short), the esteem (nobody thinks much of them), or the
##    practice (fighting is their purpose): `want`. Who wants none of the three won't; who wants it badly asks less.
##  - **The pay** (`asks`): the going rate for the hours of the trip, times what they're worth in a fight, more for a road known to be dangerous. Half
##    comes out of the village's stores before, in what the guard needs most (Requests.wage_offer), and half is owed
##    (`ai.escort.owed`) and paid when the carrier is home. What can't be paid is held against them, and said.
##  - **The player** hires the same people for a trading band while it gathers (`for_hire`, `take_on`): they join it, and are
##    paid the rest when the trip is over. And a player who fights well is asked, by a village that would hire, to guard
##    its load for the same pay (`_ask_player`): half when they meet the carrier, half when the carrier is home.
##  - **From far off** (1.7, guards_say_why; the designer: "1.7 should explain why, and let far-off warlike villages send
##    guards for more pay"). Nearer than `REACH` any village may send them; a mercenary one from as far as `FAR_REACH`, asked
##    after those near, and for the hours of the walk beyond `REACH`, there and back, at the same rate (`walk_hours`). With
##    nobody for hire, the band's sheet says why in a few words (`why_none`).
##  - **On the road** they come to the carrier's village first (the carrier waits for them, `waiting`), walk with the load,
##    and count beside it when a band weighs it (Waylay.beside). Set upon, they fight. Then they go home.
##
## Driven by: Safety for the goods (who hires); hunger, Esteem, and Purpose (who goes). Over-optimised: guards'
## pay eats what a load earns (the further they come from, the more of it), the load waits for them while the goods keep no
## better, and a mercenary village with its best away is weaker at home. Ties and cost: Rounds,
## Waylay, Requests' wages, Places' stores, Social. Asked only when a load sets out down a road heard ill of.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")

const WAYLAY := "res://sim/systems/waylay.gd"
const THREAT := "res://sim/systems/threat.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const ROUNDS := "res://sim/systems/rounds.gd"
const REQUESTS := "res://sim/systems/requests.gd"
const RAIDS := "res://sim/systems/raids.gd"
const SALLY := "res://sim/systems/sally.gd"
const WAYS := "res://sim/systems/ways.gd"

const CULTURE := "res://sim/systems/culture.gd"

const KEY := "escort"          # on a guard: {e, by, from, owed: {item: n}, stage "join"|"with"|"home", t}
const KIND := "guards"         # the village kind (Rings.kind_of)
const RATE := 6.0              # worth an hour, where no work on the map sets a rate (Requests.work_rate)
const RISKY := 0.5             # x(1 + this x the road's danger)
const WARLIKE := 0.6           # the hold war has on a village's ways (Bent.strengths), to hire itself out
const WANT_LEAST := 0.25       # how much they want pay, esteem, or practice, to go at all
const GOOD := 1.0              # as a fighter: from this somebody of any village is worth sending for (somebody grown and unarmed is 0.7, a mercenary armed 1.3)
const ASK_MOST := 1.3          # x the rate from one who hardly cares to go
const ASK_LESS := 0.6          # ...less this, x how much they want it
const REACH := 320.0           # tiles from the carrier's village: near enough to send for (most of a day's walk; the load waits for them)
const FAR_REACH := 640.0       # 1.7: ...for a mercenary village, paid for the walk beyond REACH (a long day's walk)
const PLAYER_REACH := 200.0    # ...and to ask the player
const LOST := 0.6              # the share of a load robbers get away with
const MOST := 3                # guards to a load
const STAY := 0.5              # the share of its fighters a village keeps at home
const NEAR := 2                # tiles: with them
const LOST_AT := 120           # tiles behind: they've lost the carrier, and go home
const SCORE := 1.0
const UNPAID := 15.0           # what being left unpaid does to a guard's regard for the carrier
const THANKS := 6.0            # ...and seeing robbers off, to the carrier's for the guard
const GIVE_UP := 3 * Clock.DAY

const NONE := {}

static var off := false        # (tools: nobody hires)
static var tally = null        # (tools: {why: n}, how each load down a road heard ill of came to go guarded or not)


static func _count(why: String) -> void:
	if tally != null:
		tally[why] = int(tally.get(why, 0)) + 1


const TRIPS := "res://sim/systems/trip.gd"
const PETITIONS := "res://sim/systems/petitions.gd"
const PETITION := "guard"      # the petition's kind: a village asks the player to guard its load
const KNOWN := 1.2             # as a fighter (Threat.fighter; a mercenary armed is 1.3): from this the player is somebody to ask
const ASK_REST := 5            # days between asking them
const ASK_HOURS := 6           # their answer is waited for so long
const PC_NEAR := 20            # tiles: the player counts as with the load
const PC_LEFT := 60            # ...and has left it
const LEFT := 8.0              # what walking off from a load does to the carrier's regard
const ASKED := "guard_asked"

# --- who would go ---------------------------------------------------------------------------------------------

## Whether `pid` hires out its fighters: a mercenary village as the map was made, or one whose ways have turned to war.
static func mercenary(world, defs, pid: String) -> bool:
	if Places.members(world, pid).is_empty() or Places.is_group_home(pid) or pid == Places.home_id(world, world.pc_entity()):
		return false
	var kind: String = Lazy.l("res://sim/systems/rings.gd").kind_of(world, pid)
	return kind == KIND or float(Lazy.l("res://sim/systems/bent.gd").strengths(world, defs, pid).get("warlike", 0.0)) >= WARLIKE


## Where `pid` could send for guards: [[tiles, village]], the mercenary villages first, then any other whose people it isn't
## feuding with, each nearest first, then the mercenary villages further off. (The designer, 2026-12-31, on good fighters
## from any village: "Go with A".)
static func villages(world, defs, pid: String) -> Array:
	var out := []
	var mine := Places.home_id(world, world.pc_entity())   # (the player goes when they're asked: `_ask_player`)
	for p in world.map.places:
		var m := String(p.id)
		if m == pid or not world.place_ids.has(m) or m == mine or Places.members(world, m).is_empty() or Places.is_group_home(m) or Lazy.l(CULTURE).feuding(world, m, pid):
			continue
		var d: float = Lazy.l(WAYS).between(world, m, pid)
		if d <= REACH:
			out.append([d, m, 0 if mercenary(world, defs, m) else 1])
		elif d <= FAR_REACH and mercenary(world, defs, m):
			out.append([d, m, 2])
	out.sort_custom(func(a, b): return a[2] < b[2] or (a[2] == b[2] and (a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))))
	return out


## The hours a guard from `tiles` off is paid for on top of the trip's: their walk beyond REACH, there and back.
static func walk_hours(defs, tiles: float) -> float:
	return 2.0 * Lazy.l(WAYS).hours(defs, maxf(0.0, tiles - REACH))


## How much `m` wants to go, 0..1, and what for: ["pay" | "esteem" | "practice", how much].
static func want(world, defs, m) -> Array:
	var home := Places.home_id(world, m)
	var days := float(Places.food_days(world, defs, home, Lazy.l(RAIDS).per_day_food(defs)).days)
	var best := ["pay", clampf(1.0 - days / maxf(1.0, Lazy.l(ROUNDS).food_target(world, defs, home)), 0.0, 1.0)]
	var esteem := clampf(1.0 - float(m.needs.get("esteem", 60.0)) / 100.0, 0.0, 1.0)
	if esteem > float(best[1]):
		best = ["esteem", esteem]
	if String(Lazy.l("res://sim/systems/purpose.gd").goal_of(m).get("skill", "")) == "melee" and float(best[1]) < 0.8:
		best = ["practice", 0.8]
	return best


## Those of the village `merc` who would go for `hours`; from one that doesn't live by it, only the good fighters: [{m, worth (as a fighter), asks (in worth), why}], the best value first.
## `tell` counts the rest by why not: "weak" (no fighter to send for), "busy" (away, laid up, or kept at home), "content" (wants for nothing it would bring).
static func offers(world, defs, merc: String, hours: float, danger: float, tell := {}) -> Array:
	var all: Array = Lazy.l(TROUBLE).fighters(world, defs, merc)
	var out := []
	var away := 0
	var trade := mercenary(world, defs, merc)
	for row in all:
		var m = row[1]
		if m.ai.has(KEY) or m.ai.has("follow"):
			away += 1
			tell["busy"] = int(tell.get("busy", 0)) + 1
			continue
		if not trade and float(row[0]) < GOOD:
			tell["weak"] = int(tell.get("weak", 0)) + 1
			continue
		if not Lazy.l(ROUNDS).able(world, defs, m) or (m.tier == 1 and not Places.area(world, merc).grow(NEAR).has_point(m.pos)):
			tell["busy"] = int(tell.get("busy", 0)) + 1
			continue
		var w := want(world, defs, m)
		if float(w[1]) < WANT_LEAST:
			tell["content"] = int(tell.get("content", 0)) + 1
			continue
		out.append({"m": m, "worth": float(row[0]), "asks": rate(world, defs) * float(row[0]) * hours * (1.0 + RISKY * danger) * (ASK_MOST - ASK_LESS * float(w[1])), "why": String(w[0])})
	out.sort_custom(func(a, b):
		var x: float = a.worth / a.asks
		var y: float = b.worth / b.asks
		return x > y or (x == y and a.m.id < b.m.id))
	var go := maxi(0, int(all.size() * (1.0 - STAY)) - away)
	if out.size() > go:
		tell["busy"] = int(tell.get("busy", 0)) + out.size() - go
	return out.slice(0, go)


## The going rate, in worth an hour.
static func rate(world, defs) -> float:
	var r: Dictionary = Lazy.l(REQUESTS).work_rate(world, defs)
	return RATE if r.is_empty() else float(r.per_hour) * float(Lazy.l("res://sim/systems/trade.gd").base_worth(defs, String(r.item)))


# --- hiring ---------------------------------------------------------------------------------------------------

## `c` sets out from `from` to `to` with `goods`: guards sent for if they would save more than they ask. How many came.
static func hire(world, defs, c, from: String, to: String, goods: Dictionary) -> int:
	if off or not c.ai.has("round"):
		return 0
	var danger: float = Lazy.l(WAYLAY).danger(world, from, to)
	var stake: float = Lazy.l(WAYLAY).at_stake(world, defs, from, goods) + float(Lazy.l("res://sim/systems/rustle.gd").at_risk(world, defs, from, c))   # (1.7: and the animal on the rope)
	var loss: float = danger * (LOST * stake + float(Lazy.l(WAYLAY).FEAR))   # (the goods, and whoever carries them)
	if danger > 0.05:
		_count("known")
	if loss < rate(world, defs):
		if danger > 0.05:
			_count("little_to_lose")
		return 0
	var Ways = Lazy.l(WAYS)
	var theirs: float = Lazy.l(WAYLAY).robbers(world, from, to) * float(Lazy.l(TROUBLE).RAIDER_WORTH)
	if _ask_player(world, defs, c, from, to, stake, loss, theirs, danger):
		return 0
	var near: Array = villages(world, defs, from)
	if near.is_empty():
		_count("nobody_near")
	for v in near:
		var come: float = Ways.hours(defs, float(v[0]))
		var hours: float = 2.0 * Ways.hours(defs, Ways.between(world, from, to))
		var ours: float = Lazy.l(THREAT).fighter(world, defs, c)
		var would: float = loss * _set_upon(world, defs, stake, theirs, ours, true)   # (what they'd lose with nobody along)
		var all := offers(world, defs, String(v[1]), hours + walk_hours(defs, float(v[0])), danger).slice(0, MOST)
		var best := 0.0
		var n := 0
		var asks := 0.0
		for i in all.size():   # (two are worth more than twice one: so many of them, or none)
			ours += float(all[i].worth)
			asks += float(all[i].asks)
			var saves: float = would - loss * _set_upon(world, defs, stake, theirs, ours) - asks
			if saves > best:
				best = saves
				n = i + 1
		if tally != null:
			tally.get_or_add("rows", []).append([snappedf(danger, 0.01), roundi(stake), snappedf(theirs, 0.1), snappedf(hours, 0.1), roundi(would),
					all.map(func(o): return [snappedf(o.worth, 0.1), roundi(o.asks), String(o.why)]), n])
		_count("nobody_free" if all.is_empty() else "not_worth_it" if n == 0 else "worth_it")
		var took := []
		for o in all.slice(0, n):
			var pay := _pay_for(world, defs, c, from, o.m, float(o.asks))
			if pay.is_empty():
				_count("cant_pay")
				break
			_take_on(world, defs, c, o.m, from, pay)
			took.append(o.m)
		if not took.is_empty():
			_send(world, defs, c, String(v[1]), to, took, come)
			return took.size()
	return 0


## How likely robbers of strength `theirs` are to have goods worth `stake` off somebody with `ours` beside them, as robbers reckon it
## (Waylay.weigh): not at all where the load isn't worth the hurt, which is most of what a guard is for. `alone`: nobody along.
static func _set_upon(world, defs, stake: float, theirs: float, ours: float, alone := false) -> float:
	var W = Lazy.l(WAYLAY)
	var odds: float = Lazy.l(SALLY).odds(theirs, ours)
	var n: float = theirs / float(Lazy.l(TROUBLE).RAIDER_WORTH)
	return odds if LOST * stake * odds > n * (W.BY_THE_ROAD + W.FEAR * (W.ALONE if alone else 1.0) * (1.0 - odds)) else 0.0


## What the village has to pay `m` to the worth of `asks`: [{item, qty}], [] when it hasn't it. A village short of food
## pays in no food.
static func _pay_for(world, defs, c, from: String, m, asks: float) -> Array:
	var area := Places.area(world, from)
	var T = Lazy.l("res://sim/systems/trade.gd")
	var short: bool = float(Places.food_days(world, defs, from, Lazy.l(RAIDS).per_day_food(defs)).days) < Lazy.l(ROUNDS).food_target(world, defs, from)
	var no := []   # (coin or food: nobody walks a road with a stack of firewood on their back)
	for item in defs.ids("items"):
		var food: bool = float(defs.get_def("items", item).get("properties", NONE).get("nutrition", 0.0)) > 0.0
		if (food and short) or (not food and not T.COIN_TAG in defs.get_def("items", item).get("tags", [])):
			no.append(item)
	var coin: String = Lazy.l(ROUNDS)._coin(defs)
	var nominal := [{"item": coin, "qty": maxi(1, ceili(asks / maxf(0.01, T.base_worth(defs, coin))))}]
	var wage: Array = Lazy.l(REQUESTS).wage_offer(world, defs, c, m, nominal, no)
	for w in wage:
		if Places.count_at(world, defs, area, String(w.item)) + (Inventory.count(c.inventory, String(w.item)) if c.id == world.pc else 0) < int(w.qty):
			return []
	return wage


## Half the pay handed over, the other half owed.
static func _take_on(world, defs, c, m, from: String, pay: Array) -> void:
	var owed := {}
	for w in pay:
		var now := int(w.qty) - int(w.qty) / 2
		var got := _pay(world, defs, c, from, String(w.item), now, m)
		if int(w.qty) - got > 0:
			owed[String(w.item)] = int(w.qty) - got
	if m.tier == 3 and not world.skipping:
		Lazy.l("res://sim/systems/tier3.gd").lift_one(world, defs, m)
	if m.action != null:
		m.action = null
	m.ai[KEY] = {"e": int(c.id), "by": from, "from": Places.home_id(world, m), "owed": owed, "stage": "join", "t": world.time}
	m.ai["next_think"] = 0


## `n` of `item` to `m` out of `by`'s stores (and the player's own pack, when they are the one paying). How many.
static func _pay(world, defs, payer, by: String, item: String, n: int, m) -> int:
	var got: int = Places.fetch_at(world, defs, Places.area(world, by), item, n, m.inventory) if by != "" else 0
	if got < n and payer != null and payer.id == world.pc:
		var more := Inventory.take(payer.inventory, item, n - got)
		if int(more.get("qty", 0)) > 0:
			Inventory.give(m.inventory, item, more)
			got += int(more.qty)
	return got


static func _send(world, defs, c, merc: String, to: String, who: Array, come: float) -> void:
	var r: Dictionary = c.ai.round
	r["guards"] = who.map(func(m): return int(m.id))
	if not world.skipping:
		r["meet"] = world.time + int((come + 1.0) * Clock.HOUR)
		r["until"] = int(r.until) + int((come + 1.0) * Clock.HOUR)
	var ids := [c.id]
	ids.append_array(r.guards)
	world.record("hired_guards", ids, {"from": String(r.from), "to": to, "place": merc, "n": who.size()}, Places.home_id(world, world.pc_entity()) in [String(r.from), merc])


# --- the road -------------------------------------------------------------------------------------------------

## The guards of `e`'s load: those with it, or, `all`, on their way to it too.
static func of(world, e, all := false) -> Array:
	var out := []
	for id in e.ai.get("round", NONE).get("guards", []):
		var m = world.entities.get(int(id))
		if m != null and m.alive and m.pos != null and int(m.ai.get(KEY, NONE).get("e", -1)) == e.id and (all or String(m.ai[KEY].stage) == "with") \
				and (all or m.id != world.pc or _off(m.pos, e.pos) <= PC_NEAR):
			out.append(m)
	return out


## The rest of the round lived at once (Rounds._finish): they are all with it.
static func gather(world, e) -> void:
	for m in of(world, e, true):
		if m.id != world.pc:
			m.ai[KEY]["stage"] = "with"
	e.ai.get("round", NONE).erase("meet")


## Whether the carrier is still waiting at home for them.
static func waiting(world, e) -> bool:
	var r: Dictionary = e.ai.get("round", NONE)
	if not r.has("meet"):
		return false
	var all := of(world, e, true)
	if all.is_empty() and r.has("asks"):
		return world.time < int(r.meet)   # (the player hasn't said yet)
	_meet_player(world, e)
	if world.time >= int(r.meet) or all.all(func(m): return String(m.ai[KEY].stage) == "with"):
		r.erase("meet")
		return false
	return true


## Whether `e` and `f` are together on it (Combat.friendly): the carrier and the guards.
static func together(world, e, f) -> bool:
	if not e.ai.has(KEY) and not f.ai.has(KEY):
		return false
	var a: int = int(e.ai[KEY].e) if e.ai.has(KEY) else e.id
	var b: int = int(f.ai[KEY].e) if f.ai.has(KEY) else f.id
	return a == b


## The AI's option for a guard (AI._choose).
static func option(world, e) -> Dictionary:
	if e.in_break or _on_trip(world, e):
		return NONE
	var with = _carrier(world, e)
	if with != null and with.action != null and with.action.type == "sleep":
		return {"name": KEY, "score": 0.3}   # (they sleep when the carrier does)
	return {"name": KEY, "score": SCORE}


static func act(world, defs, m) -> void:
	var to = _mind(world, defs, m)
	if to == null:
		m.ai["next_think"] = world.time + 5 * 60
		return
	var spot: Vector2i = Places.free_beside(world, Rect2i(to, Vector2i.ONE), m.pos)
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var kept: bool = AI.kept_from(world, defs, spot if spot.x >= 0 else to)   # (asked first: the walk refused forgets it)
	if not AI._walk(world, defs, m, spot if spot.x >= 0 else to) and m.ai.has(KEY) and String(m.ai[KEY].stage) == "home" and not kept:
		m.ai.erase(KEY)   # (no way there: their own days bring them home)
	m.ai["next_think"] = world.time + 3 * 60


## An hour of it away from the player's eyes (Tiers.step). True when the hour went on it.
static func hour_away(world, defs, m) -> bool:
	if not m.ai.has(KEY) or m.pos == null or m.id == world.pc or _on_trip(world, m):
		return false
	var to = _mind(world, defs, m)
	if not m.ai.has(KEY):
		return false
	if to != null:
		m.pos = Lazy.l(RAIDS)._toward(world, m.pos, to, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, m), defs)
		if String(m.ai[KEY].stage) != "home" and _off(m.pos, to) <= NEAR:
			m.ai[KEY]["stage"] = "with"
	m.t2["activity"] = "travel"
	return true


static func _off(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func _carrier(world, m):
	var e = world.entities.get(int(m.ai[KEY].e))
	return e if e != null and e.alive and e.pos != null and e.ai.has("round") and m.id in e.ai.round.get("guards", []) else null


## Where one of them goes now, or null to stay.
static func _mind(world, defs, m) -> Variant:
	var s: Dictionary = m.ai[KEY]
	var e = _carrier(world, m)
	if String(s.stage) != "home" and (e == null or world.time - int(s.t) > GIVE_UP or (String(s.stage) == "with" and _off(e.pos, m.pos) > LOST_AT)):
		s["stage"] = "home"   # (the load's carrier dead, or lost)
	if String(s.stage) == "home":
		var home := Places.area(world, String(s.from))
		if home.size == Vector2i.ZERO or home.grow(NEAR).has_point(m.pos):
			m.ai.erase(KEY)
			return null
		var at := Places.free_beside(world, home, home.get_center())
		return at if at.x >= 0 else home.get_center()
	if _off(e.pos, m.pos) <= NEAR:
		s["stage"] = "with"
		return null
	return e.pos


# --- the end of it --------------------------------------------------------------------------------------------

## The carrier is home (Rounds._home): the other half paid, and the guards go home.
static func home(world, defs, e, r: Dictionary) -> void:
	for id in r.get("guards", []):
		var m = world.entities.get(int(id))
		if m == null or int(m.ai.get(KEY, NONE).get("e", -1)) != e.id:
			continue
		if m.id == world.pc:
			_player_done(world, defs, e, m)
			continue
		if m.alive:
			_settle_up(world, defs, e, m, String(m.ai[KEY].by))
		if not m.alive or world.skipping or m.tier == 3:
			m.ai.erase(KEY)
		else:
			m.ai[KEY]["stage"] = "home"
			m.ai["next_think"] = 0


static func _settle_up(world, defs, e, m, by: String) -> void:
	var short := {}
	var owed: Dictionary = m.ai[KEY].owed
	for item in owed:
		var got := _pay(world, defs, e, by, String(item), int(owed[item]), m)
		if got < int(owed[item]):
			short[item] = int(owed[item]) - got
	if not short.is_empty():   # 1.7 (guard_paid_in_kind)
		short = _in_kind(world, defs, e, m, by, short)
	m.ai[KEY]["owed"] = {}
	if not short.is_empty():
		Social.shift(world, m.id, e.id, -UNPAID)
		world.record("guards_unpaid", [m.id, e.id], {"place": by, "items": short}, world.pc in [m.id, e.id])


## 1.7 (guard_paid_in_kind; the designer: "Pay in equivalent - if the goods no longer exist, pay in coin, then pay in
## equivalent other goods prioritised by what the guard needs. Our fault we ate all the pottage"): what was promised and is
## gone ({item: qty}), paid to the same worth in coin, then in what the guard wants most of what there is (half of a thing at
## most, no food from a village short of it, no fuel: nobody walks home under firewood). What is still short, if anything.
## Driven by: the guard's own wants (Trade.value). Over-optimised: promising what you mean to eat saves nothing.
static func _in_kind(world, defs, e, m, by: String, short: Dictionary) -> Dictionary:
	var T = Lazy.l("res://sim/systems/trade.gd")
	var coin: String = Lazy.l(ROUNDS)._coin(defs)
	var hungry: bool = by != "" and float(Places.food_days(world, defs, by, Lazy.l(RAIDS).per_day_food(defs)).days) < Lazy.l(ROUNDS).food_target(world, defs, by)
	var have := {}
	for list in [Places.stock_from(world, defs, Places.area(world, by)) if by != "" else [], e.inventory if e.id == world.pc else []]:
		for st in list:
			if not st.has("en") and not st.has("plan"):   # (nothing enchanted, and no writings)
				have[String(st.item)] = int(have.get(String(st.item), 0)) + int(st.qty)
	var order := []
	for item in have:
		var d: Dictionary = defs.get_def("items", item)
		var props: Dictionary = d.get("properties", NONE)
		var food: bool = float(props.get("nutrition", 0.0)) > 0.0
		var base: float = T.base_worth(defs, item)
		if item == coin or short.has(item) or base <= 0.0 or (food and hungry) or (not food and float(props.get("fuel", 0.0)) > 0.0):
			continue
		order.append([snappedf(T.value(world, defs, m, item) / base, 0.01), item, base, int(have[item]) / 2])
	order.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	order.push_front([0.0, coin, T.base_worth(defs, coin), int(have.get(coin, 0))])
	var paid := {}
	var still := {}
	for item in short:
		var one: float = maxf(0.01, T.base_worth(defs, item))
		var left: float = one * int(short[item])
		for o in order:
			if left < one * 0.5:
				break
			var n := mini(int(o[3]), roundi(left / float(o[2])))
			if n > 0 and o[1] != coin:
				n = mini(n, Inventory.room_for(defs, m, String(o[1])))
			if n <= 0:
				continue
			var got := _pay(world, defs, e, by, String(o[1]), n, m)
			o[3] = int(o[3]) - got
			left -= got * float(o[2])
			if got > 0:
				paid[o[1]] = int(paid.get(o[1], 0)) + got
		if left >= one * 0.5:
			still[item] = mini(int(short[item]), ceili(left / one))
	if not paid.is_empty():
		world.record("guards_paid_kind", [m.id, e.id], {"place": by, "items": paid, "gone": short}, world.pc in [m.id, e.id])
	return still


## Robbers seen off with nothing (Waylay.settle): whoever had the load thinks the better of those who guarded it.
static func thank(world, e) -> void:
	for m in of(world, e):
		Social.shift(world, e.id, m.id, THANKS)


# --- the player hires -----------------------------------------------------------------------------------------

## Whether `m` is one of the player's trading band for pay; let go from it, they turn for home.
static func _on_trip(world, m) -> bool:
	var s: Dictionary = m.ai[KEY]
	if String(s.stage) != "trip":
		return false
	if Lazy.l(TRIPS).band_of(world, m) != null:
		return true
	s["stage"] = "home"
	return false


## Those the player could hire for the trading band they are gathering: [{m, worth, asks, pay, come (hours till they are
## here), why (what they go for), merc}], from the villages whose way they know. `tell`: why the rest aren't (`offers`), and
## "unknown", the villages near whose way they don't know.
static func for_hire(world, defs, tell := {}) -> Array:
	var pc = world.pc_entity()
	var T = Lazy.l(TRIPS)
	var g = T.band_of(world, pc)
	if off or g == null or T.leader(world, g) != pc:
		return []
	var tr: Dictionary = T.state(g)
	var to := String(tr.get("to", ""))
	var home := Places.home_id(world, pc)
	if String(tr.get("k", "")) != "trade" or String(tr.get("stage", "")) != "set" or home == "" or not world.place_ids.has(to):
		return []
	var Ways = Lazy.l(WAYS)
	var hours: float = 2.0 * Ways.hours(defs, Ways.between(world, home, to))
	var knows: Dictionary = Lazy.l("res://sim/systems/whereabouts.gd").reachable(world, defs, pc)
	var out := []
	for v in villages(world, defs, home):
		if not knows.has(String(v[1])):
			tell["unknown"] = int(tell.get("unknown", 0)) + 1
			continue
		for o in offers(world, defs, String(v[1]), hours + walk_hours(defs, float(v[0])), Lazy.l(WAYLAY).danger(world, home, to), tell):
			if T.band_of(world, o.m) != null:
				continue
			o["pay"] = _pay_for(world, defs, pc, home, o.m, float(o.asks))
			o["come"] = Ways.hours(defs, float(v[0]))
			o["merc"] = String(v[1])
			out.append(o)
	return out


## 1.7: nobody for hire for the player's trading band: why, in a few words ("" when somebody is, or there's no band to guard).
static func why_none(world, defs) -> String:
	var pc = world.pc_entity()
	var T = Lazy.l(TRIPS)
	var g = T.band_of(world, pc)
	if off or g == null or T.leader(world, g) != pc or String(T.state(g).get("k", "")) != "trade" or String(T.state(g).get("stage", "")) != "set":
		return ""
	if T.state(g).has("far"):
		return "guards don't go beyond the gate"
	var home := Places.home_id(world, pc)
	var tell := {}
	if home == "" or Places.is_group_home(home) or not for_hire(world, defs, tell).is_empty():
		return ""
	var near: String = {"content": "nobody near needs the work", "busy": "nobody near can be spared", "weak": "nobody near fights well enough",
			"unknown": "you don't know the way to who would"}.get(["content", "busy", "weak", "unknown", ""].filter(func(k): return k == "" or tell.has(k))[0], "")
	var far := _too_far(world, defs, pc, home)
	if near == "":
		return "%s is too far" % far if far != "" else "every village is too far"
	return near if far == "" else "%s, and %s is too far" % [near, far]


## The nearest mercenary village the player knows the way to that is past FAR_REACH of `home`, by name; "" for none.
static func _too_far(world, defs, pc, home: String) -> String:
	var best := ""
	var bd := INF
	for pid in Lazy.l("res://sim/systems/whereabouts.gd").reachable(world, defs, pc):
		if String(pid) == home or not world.place_ids.has(pid) or not mercenary(world, defs, String(pid)):
			continue
		var d: float = Lazy.l(WAYS).between(world, String(pid), home)
		if d > FAR_REACH and d < bd:
			bd = d
			best = String(pid)
	return Places.label(world, best) if best != "" else ""


## Command `hire_guard {of}`: half the pay now, and they set off to join the band. "" or why not.
static func take_on(world, defs, id: int) -> String:
	for o in for_hire(world, defs):
		if o.m.id != id:
			continue
		if o.pay.is_empty():
			return "You haven't the coin or the food to pay %s." % o.m.name
		var pc = world.pc_entity()
		var T = Lazy.l(TRIPS)
		_take_on(world, defs, pc, o.m, Places.home_id(world, pc), o.pay)
		o.m.ai[KEY]["stage"] = "trip"
		T.add_member(world, defs, T.band_of(world, pc), o.m)
		world.record("hired_guards", [pc.id, o.m.id], {"from": Places.home_id(world, pc), "to": String(T.state(T.band_of(world, pc)).to), "place": String(o.merc), "n": 1, "h": maxi(1, ceili(float(o.come)))}, true)
		return ""
	return "They aren't for hire."


## Trip.on_end, before the band's bonds go: the rest of the pay, if they ever set out, and home.
static func trip_over(world, defs, l, m, went: bool) -> void:
	if not m.ai.has(KEY) or String(m.ai[KEY].stage) != "trip":
		return
	if went and m.alive and l != null:
		_settle_up(world, defs, l, m, String(m.ai[KEY].by))
	m.ai[KEY]["stage"] = "home"
	if m.tier == 3 or world.skipping:
		m.ai.erase(KEY)


# --- the player is the guard ----------------------------------------------------------------------------------

## A village with a load to guard asks the player, if they fight well, live near, and would save it more than their pay.
static func _ask_player(world, defs, c, from: String, to: String, stake: float, loss: float, theirs: float, danger: float) -> bool:
	var pc = world.pc_entity()
	var today := Clock.day(world.time)
	if world.skipping or pc == null or not pc.alive or pc.pos == null or today < int(pc.ai.get(ASKED, 0)) or not Lazy.l(PETITIONS).pending(world).is_empty():
		return false
	if ["sally", "follow", "abroad", "raft", KEY].any(func(k): return pc.ai.has(k)) or Lazy.l(TRIPS).band_of(world, pc) != null or not world.arena.is_empty():
		return false
	var home := Places.home_id(world, pc)
	var worth: float = Lazy.l(THREAT).fighter(world, defs, pc)
	var Ways = Lazy.l(WAYS)
	if home == "" or home == from or worth < KNOWN or Ways.between(world, home, from) > PLAYER_REACH:
		return false
	var ours: float = Lazy.l(THREAT).fighter(world, defs, c)
	var asks: float = rate(world, defs) * worth * 2.0 * Ways.hours(defs, Ways.between(world, from, to)) * (1.0 + RISKY * danger)
	if loss * (_set_upon(world, defs, stake, theirs, ours, true) - _set_upon(world, defs, stake, theirs, ours + worth)) <= asks:
		return false
	var pay := _pay_for(world, defs, c, from, pc, asks)
	if pay.is_empty():
		return false
	var come := int((Ways.hours(defs, Ways.between(world, home, from)) + ASK_HOURS + 2.0) * Clock.HOUR)
	c.ai.round["meet"] = world.time + come
	c.ai.round["until"] = int(c.ai.round.until) + come
	c.ai.round["asks"] = 1
	pc.ai[ASKED] = today + ASK_REST
	if not Lazy.l(PETITIONS).arrive(world, defs, {"kind": PETITION, "from": int(c.id), "nm": String(c.name), "e": int(c.id), "place": from, "to": to, "pay": pay, "hours": ASK_HOURS}):
		c.ai.round.erase("meet")
		c.ai.round.erase("asks")
		return false
	return true


## The player has come up to the carrier: the first half in hand, and off they go.
static func _meet_player(world, e) -> void:
	var pc = world.pc_entity()
	if pc == null or pc.pos == null or int(pc.ai.get(KEY, NONE).get("e", -1)) != e.id or String(pc.ai[KEY].stage) != "join" or _off(pc.pos, e.pos) > NEAR * 2:
		return
	var s: Dictionary = pc.ai[KEY]
	s["stage"] = "with"
	var got := {}
	for item in s.owed.keys():
		var n: int = _pay(world, world._defs, e, String(s.by), String(item), int(s.owed[item]) - int(s.owed[item]) / 2, pc)
		s.owed[item] = int(s.owed[item]) - n
		if n > 0:
			got[item] = n
	world.record("guard_paid", [pc.id, e.id], {"items": got, "half": 1, "to": String(e.ai.round.to)}, true)


## Once an hour (Waylay.hour): a player who never came, or walked off, is no guard any more.
static func player_hour(world) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.ai.has(KEY):
		return
	var s: Dictionary = pc.ai[KEY]
	var e = world.entities.get(int(s.e))
	if e == null or not e.alive or e.pos == null or not e.ai.has("round"):
		pc.ai.erase(KEY)
		return
	if (String(s.stage) == "join" and not e.ai.round.has("meet")) or (String(s.stage) == "with" and _off(pc.pos, e.pos) > PC_LEFT):
		pc.ai.erase(KEY)
		Social.shift(world, e.id, pc.id, -LEFT)
		world.record("guard_left", [pc.id, e.id], {"came": 1 if String(s.stage) == "with" else 0}, true)


static func _player_done(world, defs, e, pc) -> void:
	var s: Dictionary = pc.ai[KEY]
	var near: bool = pc.pos != null and e.pos != null and _off(pc.pos, e.pos) <= PC_NEAR
	if String(s.stage) == "with" and near:
		var had: Dictionary = s.owed.duplicate()
		_settle_up(world, defs, e, pc, String(s.by))
		Social.shift(world, e.id, pc.id, THANKS)
		world.record("guard_paid", [pc.id, e.id], {"items": had, "half": 0, "to": String(s.by)}, true)
	pc.ai.erase(KEY)


static func owns(kind: String) -> bool:
	return kind == PETITION


static func stale(world, _defs, p: Dictionary) -> String:
	var e = world.entities.get(int(p.get("e", -1)))
	return "" if e != null and e.alive and e.ai.has("round") and e.ai.round.has("meet") else "They set out without you."


static func options(world, defs, p: Dictionary) -> Array:
	var Ways = Lazy.l(WAYS)
	var walk: float = Ways.hours(defs, Ways.between(world, Places.home_id(world, world.pc_entity()), String(p.place)))
	var pay := {}
	for w in p.pay:
		pay[String(w.item)] = int(w.qty)
	return [{"id": "yes", "label": "Guard it", "pic": "intent_aggressive", "items": pay, "chips": [{"id": "time", "text": "%dh" % maxi(1, roundi(walk))}],
				"sub": "Meet at %s. Half then, half after." % Places.label(world, String(p.place)), "can": true},
			{"id": "no", "label": "Not this time", "pic": "safety", "sub": "They go without you.", "can": true}]


static func words(world, _defs, p: Dictionary) -> String:
	return "%s of %s has a load for %s, and people are robbed on that road. Will you guard it?" % [p.nm, Places.label(world, String(p.place)), Places.label(world, String(p.to))]


static func lapse_words(_p: Dictionary) -> String:
	return "Unanswered, they go without you."


static func answered(world, _defs, p: Dictionary, choice: String) -> void:
	var e = world.entities.get(int(p.get("e", -1)))
	if e == null or not e.ai.has("round"):
		return
	e.ai.round.erase("asks")
	if choice != "yes":
		e.ai.round.erase("meet")
		return
	var pc = world.pc_entity()
	var owed := {}
	for w in p.pay:
		owed[String(w.item)] = int(w.qty)
	pc.ai[KEY] = {"e": int(e.id), "by": String(p.place), "from": Places.home_id(world, pc), "owed": owed, "stage": "join", "t": world.time}
	e.ai.round["guards"] = [int(pc.id)]
