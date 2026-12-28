extends SceneTree
## 1.3 Mercantile, the traders' half: does trade carry a traders' village? A made map founded on
## --seed, skipped --years (the day step); every --every days a line per village followed: its
## people, food days a head, the food (nutrition) its own people gathered, harvested, and herded
## against the food that came by trade (its own rounds' buying, carries among them, and what other
## villages' carriers sold it there), the coin in its stores, its rounds by reason, its trading
## partners. Over the whole map, the 0.85 measure (tools/measure_econ085.gd): village-days anyone
## went short (under HUNGRY_DAYS a head) while a neighbour within NEAR had plenty (over GLUT_DAYS).
## --off runs the same world with every 1.3 traders' piece switched off (Mercantile.off): the before.
##   --place a,b   the villages followed (default: every village with a trade bent or a market stall)
##   godot-4.8 --headless --path game --script res://tools/census_trade130.gd -- --seed 5 --years 3 [--off]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Merc := preload("res://sim/systems/mercantile.gd")
const Args := preload("res://tools/args.gd")

const HUNGRY_DAYS := 2.0   # (as measure_econ085)
const GLUT_DAYS := 30.0
const NEAR := 200.0

var defs: Defs
var total := {}
var world_t := {}
var seen := 0


func _nut(item: String) -> float:
	return float(defs.get_def("items", item.get_slice("+", 0)).get("properties", {}).get("nutrition", 0.0))


func _food_of(made: Dictionary) -> float:
	var n := 0.0
	for it in made:
		n += _nut(String(it)) * int(made[it])
	return n


func _list(s: String) -> Array:
	return Array(s.split(",", false)) if s != "" else []


func _villages(w: World) -> Array:
	var out := []
	for pl in w.map.places:
		var pid := String(pl.id)
		if w.place_ids.has(pid) and not Places.members(w, pid).is_empty():
			out.append(pid)
	return out


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	Merc.off = args.has("off")
	if args.has("scan"):   # which seeds give a traders' village with neighbours in reach
		for sd in range(1, int(args.get("scan", "8")) + 1):
			var ws := World.new()
			ws.found(defs, sd, "2026-12-24T00:00:00Z", true, {"map": "made"})
			ws._defs = defs
			Skip.begin(ws, defs)
			Chronicle.day(ws, defs)
			var Rounds = load("res://sim/systems/rounds.gd")
			var ms: Array = Rounds.markets(ws, defs)
			var bits := []
			for m in ms:
				var st := float(Bent.strength(ws, defs, String(m.id), "mercantile"))
				if st <= 0.0 and Buildings.market(ws, defs, String(m.id)) == null:
					continue
				var near := 0
				for o in ms:
					if o.id != m.id and (o.mid as Vector2).distance_to(m.mid) <= Rounds.REACH:
						near += 1
				bits.append("%s %.2f%s n%d coin %d near %d" % [m.id, st, " stall" if Buildings.market(ws, defs, String(m.id)) != null else "", int(m.n), int(m.coin), near])
			print("SEED %d: %s" % [sd, bits])
		quit(0)
		return
	var w := World.new()
	w.found(defs, int(args.get("seed", "5")), "2026-12-24T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	var yd := Clock.year_days(defs.config.calendar)
	var days := int(args.get("days", str(int(args.get("years", "3")) * yd)))
	var every := int(args.get("every", "30"))
	Chronicle.tally = {}
	Skip.begin(w, defs)
	Chronicle.day(w, defs)   # (a day lived first: a village's bent is read from its people's settled views)
	var follow := _list(String(args.get("place", "")))
	if follow.is_empty():
		for pid in _villages(w):
			if float(Bent.strength(w, defs, pid, "mercantile")) > 0.0 or Buildings.market(w, defs, pid) != null:
				follow.append(pid)
	var bents := []
	for pid in _villages(w):
		bents.append("%s %.2f%s" % [pid, float(Bent.strength(w, defs, pid, "mercantile")), " stall" if Buildings.market(w, defs, pid) != null else ""])
	print("  trade bents: %s" % ", ".join(bents))
	if OS.get_environment("CENSUS_DEBUG") != "":
		var Rounds = load("res://sim/systems/rounds.gd")
		var ms: Array = Rounds.markets(w, defs)
		for m in ms:
			var near := []
			for o in ms:
				if o.id != m.id and (o.mid as Vector2).distance_to(m.mid) <= Rounds.REACH:
					near.append("%s %.0f" % [o.id, (o.mid as Vector2).distance_to(m.mid)])
			print("    %s (n %d, coin %d%s): in reach %s" % [m.id, int(m.n), int(m.coin), ", lone" if m.get("lone", false) else "", near])
	print("CENSUS %s: villages followed %s; %d days" % ["OFF (before)" if Merc.off else "ON", follow, days])
	for pid in follow:
		print("  %s at the start: %d people, trade bent %.2f, stall %s, storehouse %s" % [pid, Places.members(w, pid).size(), float(Bent.strength(w, defs, pid, "mercantile")),
				Buildings.market(w, defs, pid) != null, Merc.has_warehouse(w, defs, pid)])
	var t0 := Time.get_ticks_msec()
	Chronicle.tally = {}
	seen = w.events.size()
	var since := w.time
	for d in days:
		Chronicle.day(w, defs)
		_daily(w)
		if (d + 1) % every == 0 or d == days - 1:
			_report(w, follow, since, d + 1)
			since = w.time
	print("CENSUS SUM over %d days (%.0f s), %s:" % [days, (Time.get_ticks_msec() - t0) / 1000.0, "OFF" if Merc.off else "ON"])
	var per: float = Raids.per_day_food(defs)
	for pid in follow:
		var t: Dictionary = total.get(pid, {})
		var land := float(t.get("land", 0.0))
		var trade := float(t.get("trade", 0.0))
		var fd: Dictionary = Places.food_days(w, defs, pid, per)
		print("  %s: food from its own land %.0f, by trade %.0f (%.0f%%); coin at the end %d (least %d, most %d); rounds %s; %d people at the end, %.1f days a head; partners %s" % [pid,
				land, trade, 100.0 * trade / maxf(1.0, land + trade), Places.count_at(w, defs, Places.area(w, pid), "coin"), int(t.get("coin_lo", 0)), int(t.get("coin_hi", 0)),
				t.get("whys", {}), int(fd.people), float(fd.days), Merc.partners_of(w, pid)])
	print("  WORLD: short village-days %d, of them beside a neighbour's glut %d; hunger deaths %d; rounds %d (carries %d), far traders' deals %d; partnerships made %d, broken %d" % [
			int(world_t.get("short", 0)), int(world_t.get("glut", 0)), int(world_t.get("hunger", 0)), int(world_t.get("rounds", 0)), int(world_t.get("carry", 0)),
			int(world_t.get("far", 0)), int(world_t.get("made", 0)), int(world_t.get("broken", 0))])
	quit(0)


func _add(k: String, n: int) -> void:
	world_t[k] = int(world_t.get(k, 0)) + n


## measure_econ085's rule, a day at a time, over every village.
func _daily(w: World) -> void:
	var vs := _villages(w)
	var days := {}
	var mid := {}
	for pid in vs:
		days[pid] = float(Places.food_days(w, defs, pid, Raids.per_day_food(defs)).days)
		mid[pid] = Vector2(Places.area(w, pid).get_center())
	for pid in vs:
		if float(days[pid]) >= HUNGRY_DAYS:
			continue
		_add("short", 1)
		for o in vs:
			if o != pid and float(days[o]) > GLUT_DAYS and (mid[o] as Vector2).distance_to(mid[pid]) <= NEAR:
				_add("glut", 1)
				break
	for i in range(seen, w.events.size()):
		var ev: Dictionary = w.events[i]
		match String(ev.kind):
			"died":
				if String(ev.data.get("cause", "")) == "hunger":
					_add("hunger", 1)
			"round_set":
				_add("rounds", 1)
				if String(ev.data.get("why", "")) == Merc.CARRY:
					_add("carry", 1)
			"trader_dealt":
				_add("far", 1)
			"trader_came":
				_add("far", (ev.data.get("dealt", []) as Array).size())
			"partners_made":
				_add("made", 1)
			"partners_broken":
				_add("broken", 1)
	seen = w.events.size()


func _report(w: World, follow: Array, since: int, day: int) -> void:
	var per: float = Raids.per_day_food(defs)
	for pid in follow:
		var ids := {}
		for o in Places.members(w, pid):
			ids[int(o.id)] = true
		var land := 0.0
		var own := 0.0
		var inn := 0.0
		var whys := {}
		for ev in w.events:
			if int(ev.t) < since:
				continue
			var k := String(ev.kind)
			if k == "made" and not ev.who.is_empty() and ids.has(int(ev.who[0])):
				var pd: Dictionary = defs.get_def("processes", String(ev.data.get("process", "")))
				if not pd.is_empty() and (String(pd.get("kind", "")) == "gather" or pd.has("crop_work") or pd.has("animal_work")):
					land += _food_of(ev.data.get("made", {}))
			elif k == "round_dealt" and String(ev.data.get("from", "")) == pid:
				own += _food_of(ev.data.get("bought", {})) - _food_of(ev.data.get("sold", {}))   # (net: a carry of food sells some of what it bought)
			elif k == "round_dealt" and String(ev.data.get("to", "")) == pid:
				inn += _food_of(ev.data.get("sold", {})) - _food_of(ev.data.get("bought", {}))
			elif k == "round_set" and String(ev.data.get("from", "")) == pid:
				var why := String(ev.data.get("why", ""))
				whys[why] = int(whys.get(why, 0)) + 1
		land += float(Chronicle.tally.get(pid, 0.0))   # the day step's gathering rounds (not events)
		Chronicle.tally[pid] = 0.0
		var fd: Dictionary = Places.food_days(w, defs, pid, per)
		var coin: int = Places.count_at(w, defs, Places.area(w, pid), "coin")
		if OS.get_environment("CENSUS_DEBUG") != "":
			var Rounds = load("res://sim/systems/rounds.gd")
			var m: Dictionary = Rounds._market(w, defs, pid, per)
			print("    known prices %s; carry %s; least %.1f; purse %.1f; why %s; ties %s" % [Merc.known_prices(w, defs, pid), Merc.carry_plan(w, defs, m, Rounds.markets(w, defs)) if not m.is_empty() else "-", Merc.carry_least(w, defs, pid),
					Merc._purse(w, defs, pid, int(m.get("coin", 0))) if not m.is_empty() else 0.0, Rounds._why(w, defs, m) if not m.is_empty() else "-", w.entities.get(int(w.place_ids[pid])).ai.get("ties", {})])
		print("  day %d %s: %d people, %.1f days a head; land %.0f, trade %.0f (own rounds %.0f, carriers to it %.0f); coin %d; rounds %s; partners %s" % [day, pid,
				int(fd.people), float(fd.days), land, own + inn, own, inn, coin, whys, Merc.partners_of(w, pid)])
		var t: Dictionary = total.get(pid, {})
		t["land"] = float(t.get("land", 0.0)) + land
		t["trade"] = float(t.get("trade", 0.0)) + own + inn
		t["coin_lo"] = mini(int(t.get("coin_lo", coin)), coin)
		t["coin_hi"] = maxi(int(t.get("coin_hi", coin)), coin)
		var tw: Dictionary = t.get("whys", {})
		for why in whys:
			tw[why] = int(tw.get(why, 0)) + int(whys[why])
		t["whys"] = tw
		total[pid] = t
