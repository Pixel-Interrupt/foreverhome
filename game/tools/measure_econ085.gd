extends SceneTree
## 0.85 the world's economy (the designer: "now traders come from other villages that are real, as
## opposed to imaginary, make sure the world economy kind of works"). Runs a world forward in the
## day step (Chronicle.day, as a skip has it) and reports, a period at a time:
##   - coin: on the map in all, and by village (stores and its people's packs): the top and the
##     bottom village's, and the top one's share;
##   - starvation beside a glut: village-days with food under HUNGRY_DAYS a head while a village
##     within NEAR tiles has more than GLUT_DAYS a head; hunger deaths on such a day;
##   - trade: deals made by far traders, caravans and villages' own traders (systems/rounds.gd,
##     when present), the units moved and the coin paid where the event says;
##   - prices: each village's worth of one unit of a staple (Trade.value, to its first member):
##     the spread across villages (top / bottom) and each village's own swing over the run.
##   godot --headless --path game --script res://tools/measure_econ085.gd -- \
##       [--seed 5] [--map made] [--years 10] [--every 30] [--quiet]
## Runs on an older build too (rounds.gd is looked for, not assumed): the before and the after.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Args := preload("res://tools/args.gd")

const HUNGRY_DAYS := 2.0     # food a head under this: short
const GLUT_DAYS := 30.0      # food a head over this: a glut (trade.plenty_days)
const NEAR := 200.0          # tiles between villages' middles: a neighbour
const STAPLES := ["barley", "turnip", "dried_berries", "roots"]

var defs: Defs
var seen := 0
var tot := {}        # the run's sums
var per := {}        # the period's sums
var prices := {}     # place -> [least, most] worth of the staple
var staple := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	for s in STAPLES:
		if defs.has("items", s):
			staple = s
			break
	var seed := int(args.get("seed", "5"))
	var w := World.new()
	w.found(defs, seed, "2026-11-21T00:00:00Z", true, {"map": String(args.get("map", "made"))})
	w._defs = defs
	var years := float(args.get("years", "10"))
	var every := int(args.get("every", "30"))
	var days := int(years * Clock.year_days(defs.config.calendar))
	var quiet := args.has("quiet")
	print("ECON seed %d, %d days (%.1f years) in the day step; rounds %s; staple %s; %d places" % [seed, days, years,
			"on" if ResourceLoader.exists("res://sim/systems/rounds.gd") else "absent", staple, w.map.places.size()])
	w.pc_entity().action = null
	Chronicle.profiling = true
	Chronicle.PROF = {}
	Skip.begin(w, defs)
	seen = w.events.size()
	var coin0 := _coin_total(w)
	World.tapping = true   # 0.85: every change to coin's ledger, by where it was made
	World.tap_where = "coin"
	World.tapped_at = {}
	var t0 := Time.get_ticks_msec()
	var first := _snapshot(w)
	_line("start", w, first, quiet)
	for d in days:
		var c_was := _coin_total(w)
		far_today = false
		Chronicle.day(w, defs)
		_daily(w)
		# (coin made or lost: on a day a far trader dealt, theirs to answer for; else bands' buying, ruins...)
		_add("coin_far_days" if far_today else "coin_other_days", _coin_total(w) - c_was)
		if (d + 1) % every == 0:
			_line("day %d" % (d + 1), w, _snapshot(w), quiet)
			per = {}
	var end := _snapshot(w)
	var ms := Time.get_ticks_msec() - t0
	var swing := []
	for pid in prices:
		var r: Array = prices[pid]
		if float(r[0]) > 0.0:
			swing.append(float(r[1]) / float(r[0]))
	swing.sort()
	print("ECON END %.0f s (%.1f ms a day). coin %d -> %d (on days far traders dealt %+d, other days %+d; paid to bands as tribute %d). people %d -> %d." % [ms / 1000.0, float(ms) / maxi(1, days),
			coin0, _coin_total(w), int(tot.get("coin_far_days", 0)), int(tot.get("coin_other_days", 0)), int(tot.get("tribute_coin", 0)), first.people, end.people])
	var where: Array = World.tapped_at.keys()
	where.sort_custom(func(a, b): return int(World.tapped_at[a]) < int(World.tapped_at[b]))
	for k in where:
		print("  coin %+d  %s" % [int(World.tapped_at[k]), k])
	World.tapping = false
	print("  starving beside a glut: %d village-days (of %d short), %d hunger deaths beside a glut (of %d)" % [int(tot.get("glut_days", 0)),
			int(tot.get("short_days", 0)), int(tot.get("glut_deaths", 0)), int(tot.get("hunger_deaths", 0))])
	print("  trade: far %d deals (%d units), caravans %d, rounds %d deals (%d units, %d coin), rounds out %d" % [int(tot.get("far_deals", 0)),
			int(tot.get("far_units", 0)), int(tot.get("caravan_deals", 0)), int(tot.get("round_deals", 0)), int(tot.get("round_units", 0)),
			int(tot.get("round_coin", 0)), int(tot.get("rounds", 0))])
	print("  coin spread at the end: top %d, bottom %d, top share %.2f; mean over the run: top share %.2f, top/bottom %.1f" % [end.top, end.bottom,
			end.share, float(tot.get("share_sum", 0.0)) / maxf(1.0, float(tot.get("share_n", 0))),
			float(tot.get("ratio_sum", 0.0)) / maxf(1.0, float(tot.get("share_n", 0)))])
	print("  %s's worth: spread across villages (mean of top/bottom) %.2f; a village's own swing (most/least) median %.2f, worst %.2f" % [staple,
			float(tot.get("spread_sum", 0.0)) / maxf(1.0, float(tot.get("spread_n", 0))),
			swing[swing.size() / 2] if not swing.is_empty() else 0.0, swing[-1] if not swing.is_empty() else 0.0])
	var laps := []
	for k in Chronicle.PROF:
		laps.append([int(Chronicle.PROF[k]), String(k)])
	laps.sort()
	laps.reverse()
	var lt := PackedStringArray()
	for l in laps.slice(0, 8):
		lt.append("%s %.0f" % [l[1], l[0] / 1000.0 / maxi(1, days)])
	print("  ms a day by part: rounds %.1f, far %.1f; the biggest: %s" % [int(Chronicle.PROF.get("d.rounds", 0)) / 1000.0 / maxi(1, days),
			int(Chronicle.PROF.get("d.Far.day", 0)) / 1000.0 / maxi(1, days), ", ".join(lt)])
	print("ECON METRICS %s" % JSON.stringify({"days": days, "ms_day": snappedf(float(ms) / maxi(1, days), 0.1), "coin0": coin0, "coin1": _coin_total(w),
			"glut_days": int(tot.get("glut_days", 0)), "short_days": int(tot.get("short_days", 0)), "glut_deaths": int(tot.get("glut_deaths", 0)),
			"hunger_deaths": int(tot.get("hunger_deaths", 0)), "far_deals": int(tot.get("far_deals", 0)), "round_deals": int(tot.get("round_deals", 0)),
			"round_units": int(tot.get("round_units", 0)), "round_coin": int(tot.get("round_coin", 0)), "far_coin": int(tot.get("coin_far_days", 0)), "other_coin": int(tot.get("coin_other_days", 0)), "tribute": int(tot.get("tribute_coin", 0)),
			"share": snappedf(float(tot.get("share_sum", 0.0)) / maxf(1.0, float(tot.get("share_n", 0))), 0.01),
			"spread": snappedf(float(tot.get("spread_sum", 0.0)) / maxf(1.0, float(tot.get("spread_n", 0))), 0.01),
			"swing": snappedf(swing[swing.size() / 2] if not swing.is_empty() else 0.0, 0.01), "people0": first.people, "people1": end.people,
			"rounds_ms_day": snappedf(int(Chronicle.PROF.get("d.rounds", 0)) / 1000.0 / maxi(1, days), 0.1)}))
	quit(0)


func _villages(w) -> Array:
	var out := []
	for p in w.map.places:
		var pid := String(p.id)
		if Places.is_group_home(pid) or Raids.members(w, pid).size() < 1:
			continue
		out.append(pid)
	return out


func _coin_of(w, pid: String) -> int:
	var coin := "coin"
	var n := Places.count_at(w, defs, Places.area(w, pid), coin)
	for e in Raids.members(w, pid):
		for st in e.inventory:
			if st.item == coin:
				n += int(st.qty)
	return n


func _coin_total(w) -> int:
	return int(w.ledger.get("coin", 0))


func _snapshot(w) -> Dictionary:
	var top := -1
	var bottom := -1
	var all := 0
	var people := 0
	var rows := []
	var worths := []
	for pid in _villages(w):
		var m: Array = Raids.members(w, pid)
		people += m.size()
		var c := _coin_of(w, pid)
		var fd: Dictionary = Places.food_days(w, defs, pid, Raids.per_day_food(defs))
		var v := Trade.value(w, defs, m[0], staple) if staple != "" else 0.0
		if v > 0.0:
			worths.append(v)
			var r: Array = prices.get(pid, [v, v])
			prices[pid] = [minf(float(r[0]), v), maxf(float(r[1]), v)]
		rows.append("%s %d/%dc/%.0fd/%.2f" % [pid.substr(0, 10), m.size(), c, float(fd.days), v])
		if m.size() >= 2:
			top = c if top < 0 else maxi(top, c)
			bottom = c if bottom < 0 else mini(bottom, c)
			all += c
	var share := float(top) / float(all) if all > 0 else 0.0
	if all > 0:
		tot["share_sum"] = float(tot.get("share_sum", 0.0)) + share
		tot["ratio_sum"] = float(tot.get("ratio_sum", 0.0)) + float(top) / float(maxi(1, bottom))
		tot["share_n"] = int(tot.get("share_n", 0)) + 1
	if worths.size() >= 2:
		worths.sort()
		tot["spread_sum"] = float(tot.get("spread_sum", 0.0)) + float(worths[-1]) / maxf(0.01, float(worths[0]))
		tot["spread_n"] = int(tot.get("spread_n", 0)) + 1
	return {"top": top, "bottom": bottom, "share": share, "people": people, "rows": rows}


func _line(label: String, w, s: Dictionary, quiet: bool) -> void:
	print("%s: %s %d people, coin %d (top %d bottom %d share %.2f); short %d glut %d; far %d, rounds %d (%d units)" % [label,
			Clock.season(w.time, defs.config.calendar), s.people, _coin_total(w), s.top, s.bottom, s.share, int(per.get("short_days", 0)),
			int(per.get("glut_days", 0)), int(per.get("far_deals", 0)), int(per.get("round_deals", 0)), int(per.get("round_units", 0))])
	if not quiet:
		print("   " + "  ".join(s.rows))


func _add(k: String, n) -> void:
	tot[k] = tot.get(k, 0) + n
	per[k] = per.get(k, 0) + n


func _units(d: Dictionary) -> int:
	var n := 0
	for k in d:
		n += int(d[k])
	return n


var far_today := false


func _daily(w) -> void:
	var glut_today := {}
	var vs := _villages(w)
	var days := {}
	var mid := {}
	for pid in vs:
		days[pid] = float(Places.food_days(w, defs, pid, Raids.per_day_food(defs)).days)
		mid[pid] = Vector2(Places.area(w, pid).get_center())
	for pid in vs:
		if float(days[pid]) >= HUNGRY_DAYS:
			continue
		_add("short_days", 1)
		for o in vs:
			if o != pid and float(days[o]) > GLUT_DAYS and (mid[o] as Vector2).distance_to(mid[pid]) <= NEAR:
				_add("glut_days", 1)
				glut_today[pid] = true
				break
	for i in range(seen, w.events.size()):
		var ev: Dictionary = w.events[i]
		var k := String(ev.kind)
		var data: Dictionary = ev.get("data", {})
		match k:
			"died":
				if String(data.get("cause", "")) == "hunger":
					_add("hunger_deaths", 1)
					for id in ev.get("who", []):
						var e = w.entities.get(int(id))
						if e != null and glut_today.has(Places.home_id(w, e)):
							_add("glut_deaths", 1)
							break
			"band_demand":
				if String(data.get("choice", "")) == "paid":
					_add("tribute_coin", int((data.get("items", {}) as Dictionary).get("coin", 0)))
			"trader_came":
				far_today = far_today or not (data.get("dealt", []) as Array).is_empty()
				for dd in data.get("dealt", []):
					_add("far_deals", 1)
					_add("far_units", _units(dd.get("sold", {})) + _units(dd.get("bought", {})))
			"trader_dealt":
				far_today = true
				_add("far_deals", 1)
				_add("far_units", _units(data.get("sold", {})) + _units(data.get("bought", {})))
			"caravan_dealt":
				_add("caravan_deals", 1)
			"round_set":
				_add("rounds", 1)
			"round_dealt":
				_add("round_deals", 1)
				_add("round_units", _units(data.get("sold", {})) + _units(data.get("bought", {})))
				_add("round_coin", int(data.get("paid", 0)) + int(data.get("got", 0)))
	seen = w.events.size()
