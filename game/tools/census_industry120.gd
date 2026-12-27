extends SceneTree
## 1.2 industry: a census of how villages eat over skipped years (sell_to_eat and village_caravans).
## A made map founded on --seed, skipped --years (the day step; or --days); every --every days (30,
## inside the event log's keeping) a line per village followed: its people, food days a head, the food
## (nutrition) its own people gathered, harvested, and herded, the food that came by trade (its own
## caravans' buying, round_dealt from it, and what other villages' carriers sold it there), the hours
## its people spent smithing and of them making to sell (Selling.tally), and its "make and sell"
## appraisal against the land's best. A sum at the end, and a line a year (the share by trade).
##   --place a,b   the villages followed (default: every village with a forge and two people or more)
##   --strip a,b   villages whose wild food ground is held worked out (each morning, every square of it
##                 within a day's reach drawn to --strip-r x what it bears: the stand-in for land thinned
##                 by numbers and wrecking; 2 is a fifth of untouched ground's yield), from day
##                 --strip-from, rising to it over --strip-ramp days (the land thinning as the years go)
##   godot --headless --path game --script res://tools/census_industry120.gd -- --seed 5 --years 3 [--place ardcarra,rowanhithe] [--strip ardcarra]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const Selling := preload("res://sim/systems/selling.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Land := preload("res://sim/systems/land.gd")
const AI := preload("res://sim/systems/ai.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var total := {}
var year_t := {}


func _nut(item: String) -> float:
	return float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0))


func _food_of(made: Dictionary) -> float:
	var n := 0.0
	for it in made:
		n += _nut(String(it)) * int(made[it])
	return n


func _list(s: String) -> Array:
	return Array(s.split(",", false)) if s != "" else []


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	var w := World.new()
	w.found(defs, int(args.get("seed", "5")), "2026-12-24T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	var yd := Clock.year_days(defs.config.calendar)
	var days := int(args.get("days", str(int(args.get("years", "4")) * yd)))
	var every := int(args.get("every", "30"))
	var follow := _list(String(args.get("place", "")))
	if follow.is_empty():
		for pl in w.map.places:
			if Smithing.forge_at(w, defs, Places.area(w, String(pl.id))) != null and Places.members(w, String(pl.id)).size() >= 2:
				follow.append(String(pl.id))
	var strip := _list(String(args.get("strip", "")))
	var strip_r := float(args.get("strip-r", "2"))
	var strip_from := int(args.get("strip-from", "0"))   # the day the thinning begins...
	var strip_ramp := maxi(1, int(args.get("strip-ramp", "1")))   # ...and the days it takes to reach --strip-r
	print("CENSUS villages: %s; stripped: %s (x%.1f from day %d over %d days); %d days" % [follow, strip, strip_r, strip_from, strip_ramp, days])
	for pid in follow:
		print("  %s at the start: %d people, forge %s" % [pid, Places.members(w, pid).size(), Smithing.forge_at(w, defs, Places.area(w, pid)) != null])
	var t0 := Time.get_ticks_msec()
	Chronicle.tally = {}
	Selling.tally = {}
	Tools.tally = {}
	Skip.begin(w, defs)
	var seen_t := w.time
	for d in days:
		for pid in strip:
			if d >= strip_from:
				_strip(w, pid, strip_r * clampf(float(d - strip_from + 1) / strip_ramp, 0.0, 1.0))
		Chronicle.day(w, defs)
		if (d + 1) % every == 0 or d == days - 1 or (d + 1) % yd == 0:
			_report(w, follow, seen_t, d + 1, (d + 1) % every == 0 or d == days - 1)
			seen_t = w.time
		if (d + 1) % yd == 0:
			for pid in follow:
				var y: Dictionary = year_t.get(pid, {})
				var land := float(y.get("land", 0.0))
				var trade := float(y.get("trade", 0.0))
				print("  YEAR %d %s: land %.0f, trade %.0f (%.0f%% by trade); smithing %.0f h, making to sell %.0f h; %d caravans" % [(d + 1) / yd, pid, land, trade,
						100.0 * trade / maxf(1.0, land + trade), float(y.get("smith_h", 0.0)), float(y.get("sell_h", 0.0)), int(y.get("rounds", 0))])
			year_t = {}
	print("CENSUS SUM over %d days (%.0f s):" % [days, (Time.get_ticks_msec() - t0) / 1000.0])
	var per: float = Raids.per_day_food(defs)
	for pid in follow:
		var t: Dictionary = total.get(pid, {})
		var land := float(t.get("land", 0.0))
		var trade := float(t.get("trade", 0.0))
		var fd: Dictionary = Places.food_days(w, defs, pid, per)
		print("  %s%s: food from its own land %.0f, by trade %.0f (%.0f%%; its caravans %.0f, carriers to it %.0f); smithing %.0f h, of it making to sell %.0f h; %d caravans out (%d bringing food); %d people at the end, %.1f days a head" % [pid,
				" (stripped)" if pid in strip else "", land, trade, 100.0 * trade / maxf(1.0, land + trade), float(t.get("own", 0.0)), float(t.get("in", 0.0)),
				float(t.get("smith_h", 0.0)), float(t.get("sell_h", 0.0)), int(t.get("rounds", 0)), int(t.get("fed_rounds", 0)), int(fd.people), float(fd.days)])
	quit(0)


## The wild food ground about `pid` held worked out: each square within a day's reach of it, for each
## wild food gathering, drawn up to `r` x what it bears (Land's pressure rule).
func _strip(w: World, pid: String, r: float) -> void:
	if not w.place_ids.has(pid):
		return
	var place = null
	for pl in w.map.places:
		if String(pl.id) == pid:
			place = pl
	if place == null:
		return
	for fp in AI.food_processes(w, defs):
		if not Land.wild(defs, String(fp)):
			continue
		var sp: Array = Land.spec(defs, String(fp))
		for z in Land.zone(w, defs, place, String(sp[0])):
			var cell := int(z[0])
			var want: float = r * Land.bears(w, defs, String(fp), cell) * float(sp[2]) / 24.0
			var have: float = Land.pressure(w, defs, String(fp), cell)
			if want > have:
				Land.draw(w, defs, String(fp), cell, want - have)


## The things that wear, by kind: "stone", "iron", "steel" (tools, an axe or a knife among them),
## "traps" (snares, fish traps), "arms" (weapons and shields that are no tool).
func _tier(item: String) -> String:
	if not Tools.takes_slot(defs, item):
		return "arms"
	if item in ["snare", "fish_trap"]:
		return "traps"
	return "stone" if item.begins_with("stone_") else ("steel" if item.begins_with("steel_") else "iron")


## The world's tools since `since`: uses worn and breaks by tier, those made, and those held (packs
## and stores); the households missing a tool their work can't be done without.
func _tools_line(w: World, since: int, day: int) -> void:
	var uses := {}
	var users := {}
	var per := {}
	var pu := {}
	for it in Tools.tally:
		if String(it).begins_with("u:"):
			var k2 := _tier(String(it).split(":")[1])
			users[k2] = int(users.get(k2, 0)) + 1
			pu[String(it).split(":")[1]] = int(pu.get(String(it).split(":")[1], 0)) + 1
			continue
		var k := _tier(String(it))
		uses[k] = int(uses.get(k, 0)) + int(Tools.tally[it])
		per[String(it)] = int(Tools.tally[it])
	Tools.tally = {}
	for it in per:
		per[it] = "%d/%d" % [int(per[it]), int(pu.get(it, 0))]
	var broke := {}
	var made := {}
	for ev in w.events:
		if int(ev.t) < since:
			continue
		if String(ev.kind) == "tool_broke":
			var k := _tier(String(ev.data.get("item", "")))
			broke[k] = int(broke.get(k, 0)) + 1
		elif String(ev.kind) == "made":
			for it in ev.data.get("made", {}):
				if float(defs.get_def("items", String(it)).get("breaks_in_use", 0.0)) > 0.0:
					made[String(it)] = int(made.get(String(it), 0)) + int(ev.data.made[it])
	var held := {}
	var lists := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive:
			lists.append(e.inventory)
	for s in w.structures:
		if s.has("storage"):
			lists.append(s.storage)
	for l in lists:
		for st in l:
			if float(defs.get_def("items", String(st.item)).get("breaks_in_use", 0.0)) > 0.0:
				var k := _tier(String(st.item))
				held[k] = int(held.get(k, 0)) + int(st.qty)
	var missing := 0
	var homes := 0
	for pl in w.map.places:
		var pid := String(pl.id)
		var mem: Array = Places.members(w, pid)
		if mem.is_empty():
			continue
		homes += 1
		for x in Tools.wants(w, defs, pid, mem):
			if String(x.kind) == "missing":
				missing += 1
				break
	print("  day %d TOOLS: uses %s by %s users (%s); broke %s; made %s; held %s; %d of %d households missing a tool" % [day, uses, users, per, broke, made, held, missing, homes])


func _picks(w: World, pid: String) -> int:
	var n := 0
	for it in ["stone_pickaxe", "pickaxe", "steel_pickaxe"]:
		n += Places.count_at(w, defs, Places.area(w, pid), it)
		for m in Places.members(w, pid):
			n += Inventory.count(m.inventory, it)
	return n


var _was := {}


func _report(w: World, follow: Array, since: int, day: int, say: bool) -> void:
	var per: float = Raids.per_day_food(defs)
	if say:
		_tools_line(w, since, day)
	for pid in follow:
		var ids := {}
		for o in Places.members(w, pid):
			ids[int(o.id)] = true
		var was: Dictionary = _was.get(pid, {})
		_was[pid] = ids.duplicate()
		for id in ids:
			was[id] = true   # (who lived there at either report: a death among them is the village's)
		var land := 0.0
		var own := 0.0
		var inn := 0.0
		var smith_h := 0.0
		var rounds := 0
		var fed_rounds := 0
		var parties := 0
		var left := []
		var deals := []
		var pe = w.entities.get(int(w.place_ids.get(pid, -1)))
		var sell_p := String(pe.ai.get("sell", {}).get("p", "")) if pe != null else ""
		for ev in w.events:
			if int(ev.t) < since:
				continue
			var k := String(ev.kind)
			if k == "made" and not ev.who.is_empty() and ids.has(int(ev.who[0])):
				var pd: Dictionary = defs.get_def("processes", String(ev.data.get("process", "")))
				if pd.is_empty():
					continue
				var made: Dictionary = ev.data.get("made", {})
				if String(pd.get("skill", "")) == "smithing":
					var h := float(pd.labour_minutes) / 60.0
					var rr := 1
					if String(pd.get("kind", "")) == "gather" and not pd.outputs.is_empty():
						rr = maxi(1, int(made.get(String(pd.outputs[0].item), 0)) / maxi(1, int(pd.outputs[0].qty)))
					smith_h += h * rr
				elif String(pd.get("kind", "")) == "gather" or pd.has("crop_work") or pd.has("animal_work"):
					land += _food_of(made)
			elif k == "round_dealt" and String(ev.data.get("from", "")) == pid:
				var f := _food_of(ev.data.get("bought", {}))
				deals.append("%s %s>%.0f" % [String(ev.data.get("to", "")), ev.data.get("sold", {}), f])
				own += f
				rounds += 1
				fed_rounds += 1 if f > 0.0 else 0
			elif k == "round_dealt" and String(ev.data.get("to", "")) == pid:
				inn += _food_of(ev.data.get("sold", {}))
			elif k == "trip_over" and String(ev.data.get("k", "")) == "quarry" and String(ev.data.get("place", "")) == pid:
				parties += 1
			elif k == "died" and not ev.who.is_empty() and was.has(int(ev.who[0])):
				left.append("died: %s" % String(ev.data.get("cause", "")))
			elif k == "moved" and String(ev.data.get("from", "")) == pid:
				left.append("%s (%s)" % [String(ev.data.get("why", "")), String(ev.data.get("to", ""))])
		land += float(Chronicle.tally.get(pid, 0.0))   # the day step's gathering rounds (not events)
		Chronicle.tally[pid] = 0.0
		var sell_h := float(Selling.tally.get(pid, 0.0))
		Selling.tally[pid] = 0.0
		var fd: Dictionary = Places.food_days(w, defs, pid, per)
		var a: Dictionary = pe.ai.get("sell", {}) if pe != null else {}
		var waiting := 0   # the craft's goods in the stores beyond the household's own, waiting for a caravan
		if sell_p != "":
			waiting = Selling.waiting(w, defs, Places.area(w, pid), String(defs.get_def("processes", sell_p).outputs[0].item), int(fd.people))
		if say:
			print("  day %d %s: %d people, %.1f days a head; land %.0f, trade %.0f (own %d rounds, %.0f; to it %.0f); smithing %.1f h (to sell %.1f h, %s, %d waiting); sell %.1f v land %.1f an hour; ore %d, iron %d, stone %d, pickaxes %d; %d work parties; left %s; deals %s" % [day, pid, int(fd.people), float(fd.days),
					land, own + inn, rounds, own, inn, smith_h, sell_h, sell_p if sell_p != "" else "-", waiting, float(a.get("r", 0)) / 1000.0, float(a.get("g", 0)) / 1000.0,
					Places.count_at(w, defs, Places.area(w, pid), "iron_ore"), Places.count_at(w, defs, Places.area(w, pid), "iron"), Places.count_at(w, defs, Places.area(w, pid), "stone"), _picks(w, pid), parties, left, deals])
		for book in [total, year_t]:
			var t: Dictionary = book.get(pid, {})
			t["land"] = float(t.get("land", 0.0)) + land
			t["trade"] = float(t.get("trade", 0.0)) + own + inn
			t["own"] = float(t.get("own", 0.0)) + own
			t["in"] = float(t.get("in", 0.0)) + inn
			t["smith_h"] = float(t.get("smith_h", 0.0)) + smith_h
			t["sell_h"] = float(t.get("sell_h", 0.0)) + sell_h
			t["rounds"] = int(t.get("rounds", 0)) + rounds
			t["fed_rounds"] = int(t.get("fed_rounds", 0)) + fed_rounds
			book[pid] = t
