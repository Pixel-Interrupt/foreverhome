extends SceneTree
## 1.6 (ordinary_day_trade, long_to_be_rich, own_stall_sells, walls_when_unsafe; systems/setting_out.gd,
## systems/riches.gd, systems/wary.gd): a made world left alone, its skipped years and then a few days as played
## (the player idle at home): who sent traders and what for, how soon a village short of food did, what villagers
## sold at their own stalls, what was built for want of Safety, and what it cost: hungry village-days (under a
## day's food a head), deaths, villages emptied, and the time a day took. One JSON line, "TRADE {...}".
##   godot-4.8 --headless --path game --script res://tools/census_trade160.gd -- SEED DAYS LIVE_DAYS [on|off]
## ("off" is without what the rich and the wary do. The daily chance of a round is gone from the game: for a world with that,
## run this tool from the commit that added it, c05ab37b.)

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Consign := preload("res://sim/systems/consign.gd")
const Longing := preload("res://sim/systems/longing.gd")
const AI := preload("res://sim/systems/ai.gd")
const DAWN := "2026-12-31T00:00:00Z"
const PARTS := ["res://sim/systems/setting_out.gd", "res://sim/systems/riches.gd", "res://sim/systems/wary.gd"]
const SOON := 3   # days a village short of food has to send somebody

var defs: Defs
var who := {}       # source -> {person id: true}, over the skipped days
var hours := {}     # source -> hours
var live_who := {}  # ...and in the days played
var short := {}     # village -> the day it ran short of food, while it is
var row := {}       # village -> [days lived in, worth a head summed, rounds sent, Safety summed, Safety of its least safe, days with a stall]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	defs = Defs.new()
	if a.size() < 3 or not defs.load_dir("res://data"):
		print("give SEED DAYS LIVE_DAYS [on|off]\n" + "\n".join(defs.errors))
		quit(1)
		return
	if a.size() > 3 and a[3] == "off":
		for p in PARTS.slice(1):
			if ResourceLoader.exists(p):
				load(p).off = true
	var w := World.new()
	w.found(defs, int(a[0]), DAWN, true, {"map": "made"})
	w._defs = defs
	AI.why_on = true
	var lived := {}
	for p in w.map.places:
		if not Places.members(w, String(p.id)).is_empty():
			lived[String(p.id)] = true
	var out := {"seed": int(a[0]), "mode": a[3] if a.size() > 3 else "on", "people0": w.living_people().size(), "hungry": 0, "village_days": 0, "deaths": 0, "food_deaths": 0,
			"events": {}, "spells": 0, "could": 0, "soon": 0, "could_soon": 0, "stall_sales": 0, "stall_coin": 0, "wall_plans": {}, "wealthy": 0}
	var per: float = Raids.per_day_food(defs)
	Skip.begin(w, defs)
	var spent := 0
	var worst := 0
	var wealthy := {}
	for day in int(a[1]):
		var last: int = w.events_purged + w.events.size()
		_short(w, out)
		var plans := {}
		for pl in w.plans:
			plans[int(pl.id)] = true
		var t0 := Time.get_ticks_usec()
		Chronicle.day(w, defs)
		var took := Time.get_ticks_usec() - t0
		spent += took
		worst = maxi(worst, took)
		_far()
		_events(w, last, out)
		for e in w.living_people():
			if String(e.ai.get("aim", {}).get("id", "")) in ["trade", "trade_2", "trade_3", "land_rich"]:
				wealthy[e.id] = true
		for p in w.map.places:
			var pid := String(p.id)
			var folk: Array = Places.members(w, pid)
			if folk.is_empty():
				continue
			out.village_days += 1
			if float(Places.food_days(w, defs, pid, per).days) < 1.0:
				out.hungry += 1
			var r: Array = _row(pid)
			var low := 100.0
			var sum := 0.0
			for o in folk:
				sum += float(o.needs.get("safety", 100.0))
				low = minf(low, float(o.needs.get("safety", 100.0)))
			r[0] += 1
			r[3] += sum / folk.size()
			r[4] += low
			r[5] += int(Buildings.market(w, defs, pid) != null)
			if day % 5 == 0:
				r[1] += 5.0 * float(Prosperity.of(w, defs, pid).per_head)
	if ResourceLoader.exists(PARTS[2]):
		for t in load(PARTS[2]).laid:
			_add(out.events, "safety:" + String(t), int(load(PARTS[2]).laid[t]))
	out["ms_day"] = snappedf(float(spent) / 1000.0 / maxf(1.0, float(a[1])), 0.1)
	out["ms_worst"] = snappedf(float(worst) / 1000.0, 0.1)
	out["wealthy"] = wealthy.size()
	_state(w, out, lived)
	Skip.finish(w, defs, int(a[1]), Places.home_id(w, w.pc_entity()))
	if int(a[2]) > 0:
		var last: int = w.events_purged + w.events.size()
		var ev := {"events": {}, "deaths": 0, "food_deaths": 0, "stall_sales": 0, "stall_coin": 0}
		for h in int(a[2]) * 24:
			var pc = w.pc_entity()
			for k in pc.needs:
				pc.needs[k] = 90.0
			for q in 4:
				Sim.run(w, defs, Clock.HOUR / 4)
				for id in AI.why:
					var e = w.entities.get(id)
					var r: Array = AI.why[id]
					if e == null or not e.alive or String(r[0]) != String(e.ai.get("goal", "")) or not String(r[1]).begins_with("o:"):
						continue
					_mark(live_who, String(r[1]).substr(2).replace(":", "."), id)
		_far()
		_events(w, last, ev)
		out["live"] = _count(live_who)
		out["live_events"] = ev
	out["who"] = _count(who)
	var hs := {}
	for k in hours:
		hs[k] = snappedf(hours[k], 0.1)
	out["hours"] = hs
	var rows := {}
	for pid in row:
		var r: Array = row[pid]
		rows[pid] = [r[0], snappedf(r[1] / maxf(1.0, r[0]), 0.1), r[2], snappedf(r[3] / maxf(1.0, r[0]), 0.1), snappedf(r[4] / maxf(1.0, r[0]), 0.1), r[5]]
	out["rows"] = rows
	print("TRADE " + JSON.stringify(out))
	quit()


func _row(pid: String) -> Array:
	if not row.has(pid):
		row[pid] = [0, 0.0, 0, 0.0, 0.0, 0]
	return row[pid]


## Before the day: each village short of food as its own trader has it (Rounds.reason's "buy": under the food its
## season asks for, and not over SELL_DAYS, when it sells; and the land giving none worth the going). A spell of it is judged once: whether somebody set out within
## SOON days (`_events`), or it ended or was over them; and apart, whether they could have (the land about home
## gives no living, somebody is able to go, and somebody in reach has food to spare and would give a day's for one, or more, for what they have to take).
func _short(w: World, out: Dictionary) -> void:
	var ms: Array = Rounds.markets(w, defs)
	var today: int = Clock.day(w.time)
	var now := {}
	for m in ms:
		var pid := String(m.id)
		if float(m.days) >= maxf(Rounds.SHORT_DAYS, float(m.target)) or float(m.days) > Rounds.SELL_DAYS or Rounds.foraging(m):
			continue
		now[pid] = true
		if not short.has(pid):
			short[pid] = [today, _could(w, m, ms), false, false]   # [since, could, sent, judged]
		elif not short[pid][1]:
			short[pid][1] = _could(w, m, ms)
	for pid in short.keys():
		var s: Array = short[pid]
		if not s[3] and today - int(s[0]) >= SOON:   # (three mornings, and nobody has gone)
			_judge(out, s, false)
		if not now.has(pid):
			short.erase(pid)


func _judge(out: Dictionary, s: Array, sent: bool) -> void:
	s[3] = true
	out.spells += 1
	out.soon += int(sent)
	if s[1]:
		out.could += 1
		out.could_soon += int(sent)


func _could(w: World, m: Dictionary, ms: Array) -> bool:
	var c = Rounds.carrier(w, defs, String(m.id))
	if c == null or float(m.get("forage", 0.0)) >= Rounds.FORAGE_GOOD or Rounds.would_pack(w, defs, c, String(m.id)).is_empty():
		return false
	var near: Array = []
	for o in ms:
		near.append(o.duplicate())
	Rounds.aways(w, m, near)
	Rounds.pays(w, defs, m.duplicate(), near)
	return near.any(func(o): return o.id != m.id and not o.get("lone", false) and float(m.away.get(String(o.id), INF)) <= Rounds.REACH \
			and float(o.days) - float(o.keep) >= Rounds.SPARE_LEAST and float(o.get("pays", 0.0)) >= Raids.per_day_food(defs))


func _mark(d: Dictionary, k: String, id: int) -> void:
	if not d.has(k):
		d[k] = {}
	d[k][id] = true


func _count(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = d[k].size()
	return out


func _far() -> void:
	for id in AI.why_who:
		for want in AI.why_who[id]:
			if String(want).begins_with("own:"):
				_mark(who, String(want).substr(4).replace(":", "."), id)
	for pid in AI.why_far:
		for want in AI.why_far[pid]:
			var k := String(want).substr(4).replace(":", ".") if String(want).begins_with("own:") else "(all else)"
			hours[k] = float(hours.get(k, 0.0)) + float(AI.why_far[pid][want])
	AI.why_who = {}
	AI.why_far = {}


func _add(d: Dictionary, k: String, n := 1) -> void:
	d[k] = int(d.get(k, 0)) + n


func _events(w: World, last: int, out: Dictionary) -> void:
	for ev in w.events.slice(maxi(0, last - w.events_purged)):
		var k := String(ev.kind)
		var d: Dictionary = ev.data
		match k:
			"died":
				var e = w.entities.get(int(ev.who[0])) if not ev.who.is_empty() else null
				if e != null and e.kind == "person":
					out.deaths += 1
					if String(d.get("cause", "")) in ["food", "hunger", "starvation"]:
						out.food_deaths += 1
			"round_set":
				_add(out.events, "round")
				_add(out.events, "round:" + String(d.get("why", "")))
				_row(String(d.get("from", "")))[2] += 1
				if short.has(String(d.get("from", ""))) and not short[String(d.from)][3] and out.has("spells"):
					_judge(out, short[String(d.from)], true)
			"round_dealt":
				_add(out.events, "dealt")
				if Buildings.market(w, defs, String(d.get("to", ""))) != null:
					_add(out.events, "dealt_at_stall")
			"left_to_sell":
				_add(out.events, "left:own" if _own(w, ev) else "left:away")
			"left_sold":
				_add(out.events, "sold:own" if _own(w, ev) else "sold:away")
				if _own(w, ev):
					out.stall_sales += int(d.n)
					out.stall_coin += int(d.coin)
			"waylaid", "robbed", "caravan_robbed":
				_add(out.events, k)


## Whether goods at a stall are a villager's of that village (never the player's).
func _own(w: World, ev: Dictionary) -> bool:
	var e = w.entities.get(int(ev.who[0])) if not ev.who.is_empty() else null
	return e != null and e.id != w.pc and Places.home_id(w, e) == String(ev.data.get("place", ""))


func _state(w: World, out: Dictionary, lived: Dictionary) -> void:
	var gone := 0
	var stalls := 0
	for pid in lived:
		gone += int(Places.members(w, pid).is_empty())
		stalls += int(Buildings.market(w, defs, pid) != null)
	var stands := {"wall": 0, "tower": 0, "light": 0}
	for s in w.structures:
		if String(w.map.place_at(Vector2i(int(s.pos[0]), int(s.pos[1]))).get("id", "")) == "":
			continue
		var d: Dictionary = defs.get_def("structures", String(s.type))
		stands.wall += int(float(d.get("effects", {}).get("defence", 0.0)) > 0.0)
		stands.tower += int(float(d.get("effects", {}).get("watch", 0.0)) > 0.0)
		stands.light += int(bool(d.get("lamp", false)))
	var needs := {}
	var n := 0
	var uneasy := 0
	var coin := 0
	for e in w.living_people():
		if e.kind != "person" or e.id == w.pc:
			continue
		n += 1
		uneasy += int(float(e.needs.get("safety", 100.0)) <= 35.0)
		for k in Longing.NEEDS:
			needs[k] = float(needs.get(k, 0.0)) + float(e.needs.get(k, 0.0))
	for k in needs:
		needs[k] = snappedf(needs[k] / maxf(1.0, n), 0.1)
	out.merge({"people": n, "emptied": gone, "villages": lived.size(), "stalls": stalls, "stands": stands, "needs": needs, "uneasy": uneasy})
