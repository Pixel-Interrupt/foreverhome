extends RefCounted
## 0.84 (folk): war parties. The designer, on a new land where the only raiders were starving
## peasants walking up alone to be killed: "it's cosy with teeth, but there aren't many teeth if the
## only teeth are starving peasants... villages need to be prosperous to be a threat. they don't ALL
## need to be prosperous." So the teeth come from strength: once a day each village's head weighs
## sending its best fighters, armed from its stores, against a neighbour's stores. Nothing is a
## switch; the chance a day is a product of the village's state:
##
##   p = RATE x war x temper x (1 + lean) x value(best target), at most MOST_A_DAY
##
## - war: WAR_FLOOR + Bent's warlike strength (0..2): a warlike village raids several times as
##   often as a peaceable one (Bent: its people's skills, traits and buildings);
## - temper: the head's nature (bold, ambitious more; caring, steady, timid less);
## - lean: how short of food the village is (0 at LEAN_DAYS a head, 1 at none): hunger sharpens it,
##   but a party needs PARTY_LEAST fighters worth FIGHTER_LEAST, so only a strong village can;
## - value(T): (S²/(S²+D²))² (the odds by the square law, the party's worth S against T's night
##   strength D, as Trouble.clash will decide it) x the goods in T's stores (ln, to 1) x nearness
##   x the head's regard for T's head (a friend is not raided) x 2 for a grudge or a feud. Never a
##   village of a pact with them, their own quarter or the one they are a quarter of.
##
## The party: the household's fighters by worth, up to half of them (PARTY_SHARE, PARTY_MOST at
## most), never all of the village; each takes the gear its stores hold (Arms.take_from). Live,
## they set out as bold raiders (Raids.start with `war`: they travel as a party, fight rather than
## run, and meet the household by the numbers away from the player, Raids._away_at_store);
## skipping (the day step), the clash and plunder at once, as a grudge's raid is. A village rests
## REST_DAYS after a foray (`ai.foray` on its place entity: the day it last sent one).
## The player's own home never sends one (the player leads their own: Trip). The draw is a hash of
## the world's seed, the place and the day: no draw on world.rng (nothing else moves).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

const RATE := 0.15            # a day, for a warlike-at-1 village of even temper with an easy, rich target
const MOST_A_DAY := 0.25
const WAR_FLOOR := 0.15       # a village with no warlike bent at all still may, rarely
const LEAN_DAYS := 12.0       # food days a head below which hunger adds to it
const PARTY_LEAST := 3        # fighters a party needs (Groups.BOLD_AT: fewer is a thief, not a war party)
const PARTY_SHARE := 0.6      # of the village's fighters, at most
const PARTY_MOST := 8
const FIGHTER_LEAST := 0.9    # Threat.fighter worth to go (an armed grown person; unarmed is ~0.6)
const REACH := 260            # tiles between the villages' middles, at most
const NEAR := 120.0           # tiles: nearness halves the value here
const GOODS_FULL := 3.0       # ln(1 + goods / 300) at which the goods count in full
const REGARD_OFF := 60.0      # the head's regard of the other head at which raiding them is off
const REST_DAYS := 10
const KEY := "foray"

const TRAITS := {"bold": 1.6, "greedy": 1.5, "ambitious": 1.3, "caring": 0.5, "steady": 0.8, "timid": 0.3}


## Once a day (live from Night's grudges job and Sim's life day, the day step in Chronicle.day):
## every village weighs a foray. Returns how many set out (for checks).
static func day(world, defs) -> int:
	var n := 0
	var ids: Array = world.place_ids.keys()
	ids.sort()
	var pc = world.pc_entity()
	var mine := Places.home_id(world, pc) if pc != null and (pc.alive or Lazy.l("res://sim/systems/atlas.gd").is_stub(pc)) else ""   # 1.2 (head_kept_away): away on another land, the player's village still never sends one by itself
	for pid in ids:
		if String(pid) == mine or Places.is_group_home(String(pid)):
			continue
		var roll := _draw(world, String(pid))
		if roll >= MOST_A_DAY:
			continue   # 0.85 (speed): no chance can reach it (p is at most MOST_A_DAY), so the weighing is passed over
		var w := weigh(world, defs, String(pid))
		if w.is_empty() or float(w.p) <= 0.0:
			continue
		if roll < float(w.p):
			go(world, defs, String(pid), w)
			n += 1
	return n


## A number in [0, 1) from the world's seed, the place and the day: the day's chance, with no draw.
static func _draw(world, pid: String) -> float:
	return float(posmod(hash([int(world.world_seed), pid, Clock.day(world.time), KEY]), 1000003)) / 1000003.0


## Whether, and against whom: {p, to, store, party: [entities], s, odds} or {} when the village can't.
static func weigh(world, defs, pid: String) -> Dictionary:
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	if pe == null:
		return {}
	if pe.ai.has(KEY) and Clock.day(world.time) - int(pe.ai[KEY]) < REST_DAYS:
		return {}
	var Culture = Lazy.l("res://sim/systems/culture.gd")
	if Culture.quarter_of(world, pid) != "":
		return {}
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var head = Trouble.decider(world, defs, pid)
	if head == null or head.id == world.pc:
		return {}
	if Trouble.away_head(world, defs, pid, head) != null:
		return {}   # 1.2 (head_kept_away): a stand-in for a head away on another land sends no war party; 1.3 (band_standin_note): nor one minding home while the head is out with a band
	var party := party_of(world, defs, pid)
	if party.size() < PARTY_LEAST:
		return {}
	var Threat = Lazy.l("res://sim/systems/threat.gd")
	var s := 0.0
	for e in party:
		s += Threat.fighter(world, defs, e)
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var war: float = WAR_FLOOR + Bent.strength(world, defs, pid, "warlike")
	var temper := 1.0
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	for t in TRAITS:
		if Traits.has(defs, head, t):
			temper *= float(TRAITS[t])
	var per_day: float = Lazy.l("res://sim/systems/chronicle.gd")._per_person_day(defs)
	var fd: Dictionary = Places.food_days(world, defs, pid, per_day)
	var lean := clampf(1.0 - float(fd.days) / LEAN_DAYS, 0.0, 1.0)
	var best := {}
	var best_v := 0.0
	var Pacts = Lazy.l("res://sim/systems/pacts.gd")
	var here := Places.area(world, pid).get_center()
	var mine_q: String = Culture.quarter_of(world, pid)
	for p in world.map.places:
		var tid := String(p.id)
		if tid == pid or not world.place_ids.has(tid) or Places.is_group_home(tid) or Culture.quarter_of(world, tid) == pid or tid == mine_q:
			continue
		if not Pacts.between(world, pid, tid).is_empty():
			continue
		var d := (Places.area(world, tid).get_center() - here).length()
		if d > REACH:
			continue
		var goods: float = Trouble.store_goods(world, defs, tid)
		if goods <= 0.0:
			continue
		var store = Places.fullest_store(world, defs, Places.area(world, tid))
		if store == null:
			continue
		var dn: float = Trouble.night_strength(world, defs, tid, false)
		var odds := s * s / (s * s + dn * dn) if s > 0.0 else 0.0
		var th = Trouble.decider(world, defs, tid)
		var regard: float = Social.opinion(world, head.id, th.id) if th != null else 0.0
		var grudge := 2.0 if Culture.feuding(world, pid, tid) or _grudge_on(world, defs, party, tid) else 1.0
		var v: float = odds * odds * minf(1.0, log(1.0 + goods / 300.0) / GOODS_FULL) / (1.0 + d / NEAR) \
				* clampf(1.0 - regard / REGARD_OFF, 0.0, 1.5) * grudge * (1.0 + Lazy.l("res://sim/systems/outlaws.gd").envy(world, pid, tid))   # 1.5: jealous of a rich neighbour who shares nothing
		if v > best_v:
			best_v = v
			best = {"to": tid, "store": store, "odds": odds}
	if best.is_empty():
		return {}
	best["p"] = minf(MOST_A_DAY, RATE * war * temper * (1.0 + lean) * best_v)
	best["party"] = party
	best["s"] = s
	return best


## Who would go: the village's grown fighters worth FIGHTER_LEAST, the best first, up to
## PARTY_SHARE of them and PARTY_MOST; never everyone who lives there; nobody in a break, a fight,
## on a raid, a trip or a band, nor the player.
static func party_of(world, defs, pid: String) -> Array:
	var Threat = Lazy.l("res://sim/systems/threat.gd")
	var members: Array = Places.members(world, pid)
	var rows := []
	for m in members:
		if m.id == world.pc or m.in_break or not m.combat.is_empty() or m.ai.has("raid") or m.ai.has("trip") or m.ai.has("undead") or m.ai.has("trader"):
			continue
		var w: float = Threat.fighter(world, defs, m)
		if w >= FIGHTER_LEAST:
			rows.append([w, m])
	rows.sort_custom(func(a, b): return float(a[0]) > float(b[0]) if float(a[0]) != float(b[0]) else int(a[1].id) < int(b[1].id))
	var most: int = mini(PARTY_MOST, mini(members.size() - 1, maxi(PARTY_LEAST, floori(rows.size() * PARTY_SHARE))))
	var out := []
	for r in rows.slice(0, most):
		out.append(r[1])
	return out


static func _grudge_on(world, defs, party: Array, tid: String) -> bool:
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	var act: float = float(defs.config.trouble.grudge.act_at) * 0.5
	for e in party:
		for b in Grudges.held_by(world, e):
			if Grudges.heat(b) < act:
				break
			var t = world.entities.get(int(b.b))
			if t != null and t.alive and Places.home_id(world, t) == tid:
				return true
	return false


## The party sets out (or, skipping, the raid is decided at once). `w` from weigh.
static func go(world, defs, pid: String, w: Dictionary) -> void:
	var pe = world.entities.get(int(world.place_ids[pid]))
	pe.ai[KEY] = Clock.day(world.time)
	var party: Array = w.party
	var to := String(w.to)
	var store = Places.store(world, defs, party[0], Places.area(world, pid))
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	for e in party:
		Arms.take_from(world, defs, e, store)   # the village's spare arms and armour go with them
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	var mine: bool = Trouble._mine(world, to) or Trouble._mine(world, pid)
	world.record("war_party", party.map(func(e): return e.id), {"place": pid, "target": to, "n": party.size(), "odds": roundi(float(w.odds) * 100.0)}, mine)
	var Raids = Lazy.l("res://sim/systems/raids.gd")
	if not world.skipping:
		for e in party:
			Raids.start(world, defs, e, {"place": to, "store": w.store, "war": pid}, true)
		return
	# Skipping: at once, by the numbers (as a grudge's raid in a skip).
	var Threat = Lazy.l("res://sim/systems/threat.gd")
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var rows := party.map(func(e): return {"worth": maxf(0.5, Threat.fighter(world, defs, e)), "e": e})
	var res: Dictionary = Trouble.clash(world, defs, to, rows, {"by": Lazy.l("res://sim/systems/villages.gd").name_of(world, pid),
			"by_words": "a war party from %s" % Lazy.l("res://sim/systems/villages.gd").name_of(world, pid)})
	for r in rows:
		if r.has("dead"):
			Needs.die(world, defs, r.e, "wounds", String(r.get("by", "")))
	if bool(res.held):
		return
	var taken := {}
	for e in party:
		if not e.alive:
			continue
		var got: Dictionary = Trouble.plunder(world, defs, to, Raids.per_day_food(defs) * 3.0, e.inventory, e)
		for k in got:
			taken[k] = int(taken.get(k, 0)) + int(got[k])
	if taken.is_empty():
		return
	world.record("raided", [party[0].id], {"place": pid, "from": to, "taken": taken, "war": 1, "band": party.size()}, mine)
	Lazy.l("res://sim/systems/bands.gd").war_won(world, defs, pid, to)   # 0.87: a head's grudge may raze it (and salt it)
	if not Lazy.l("res://sim/systems/culture.gd").feuding(world, pid, to):
		for o in Places.members(world, to):
			for e in party:
				Social.shift(world, o.id, e.id, -Raids.RESENTMENT)
