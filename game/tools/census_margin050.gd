extends SceneTree
## 0.50 the margin: a census of how hard life is, a year (60 days) at a time, for tuning
## data/config/margin.json. Live days first (the player kept fed and, with --pc-works H, doing
## H hours of the household's work a day), then skipped days (the day step), on:
##   --world fresh (founded on --seed) | a path to an exported world (the player's)
##   godot --headless --path game --script res://tools/census_margin050.gd -- \
##       --world fresh --seed 5 --live-days 60 --skip-days 1200 [--every 60] [--pc-works 3]
## Per period and place: people, food days a head (at the end, and the least seen), hunger
## (person-days ending a day with food below 50), deaths by cause, moves and turnings-out, how
## often someone was asked to pull their weight; wild yield per gatherer-hour by process (from
## Land.STATS, food gathering only), and the season's z. Runs on an older build too (the 0.50
## systems are looked for, not assumed), so the same census can be taken before and after.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Store := preload("res://sim/save/store.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var Land = null
var Years = null
var Share = null
var seen := 0
var period := {}
var hunger := {}
var least := {}


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	if ResourceLoader.exists("res://sim/systems/land.gd"):
		Land = load("res://sim/systems/land.gd")
		Years = load("res://sim/systems/years.gd")
		Share = load("res://sim/systems/share.gd")
	var which := String(args.get("world", "fresh"))
	var w
	if which == "fresh":
		w = World.new()
		w.found(defs, int(args.get("seed", "5")), "2026-11-21T00:00:00Z", true, {"map": String(args.get("map", ""))})   # 0.60: --map made (a new world's own map, 12 villages)
	else:
		var r: Dictionary = Store.read_world_file(which, defs)
		w = r.world
		w._defs = defs
		var pc = w.pc_entity()
		pc.action = null
		if args.has("pc-at"):
			var bits := String(args["pc-at"]).split(",")
			pc.pos = Vector2i(int(bits[0]), int(bits[1]))
	if args.has("pc-join"):   # the player one of a place's household (the player's Garrick arrived as a newcomer)
		var pc = w.pc_entity()
		var place := String(args["pc-join"])
		if Places.home_id(w, pc) != place:
			load("res://sim/systems/social.gd").form(w, "home", pc.id, w.place_ids[place])
			var bed := Places.free_bed(w, defs, Places.area(w, place))
			pc.bed = bed if bed.x >= 0 else null
			pc.pos = Places.area(w, place).get_center()
	var live := int(args.get("live-days", "0"))
	var skip := int(args.get("skip-days", "0"))
	var every := int(args.get("every", "60"))
	var pc_works := float(args.get("pc-works", "3"))
	seen = w.events.size()
	print("CENSUS %s seed %s: live %d days, then %d skipped; margin %s; %s" % [which, args.get("seed", "-"), live, skip, "on" if Land != null else "absent", _people(w)])
	var t0 := Time.get_ticks_msec()
	var day := 0
	for d in live:
		var pc = w.pc_entity()
		for h in 24:
			Sim.run(w, defs, Clock.HOUR)
			if pc.alive:
				for n in defs.ids("needs"):
					pc.needs[n] = maxf(float(pc.needs[n]), 60.0)
				pc.health = 100.0
		if Share != null and pc.alive and pc_works > 0.0:
			Share.credit(w, defs, pc, pc_works)
		day += 1
		_daily(w)
		if day % every == 0:
			_report(w, day, "live", t0)
	if skip > 0:
		w.pc_entity().action = null
		Skip.begin(w, defs)
		var lean_from := int(args.get("lean-from", "-1"))   # --lean-from D --lean-days N --lean-z Z: a run of lean seasons held at Z
		var lean_days := int(args.get("lean-days", "180"))
		var lean_z := float(args.get("lean-z", "-1.5"))
		for d in skip:
			Chronicle.day(w, defs)
			if Years != null and lean_from >= 0 and day >= lean_from and day < lean_from + lean_days:
				w.entities[w.homestead].ai["years"] = {"s": Years.season_index(w, defs), "z": [roundi(lean_z * 1000.0), roundi(lean_z * 1000.0)]}
			elif Years != null and args.has("z-hold"):   # 0.60: --z-hold Z: the years held at Z outside the lean run (a before/after on the same years)
				var zh := float(args["z-hold"])
				w.entities[w.homestead].ai["years"] = {"s": Years.season_index(w, defs), "z": [roundi(zh * 1000.0), roundi(zh * 1000.0)]}
			day += 1
			_daily(w)
			if day % every == 0:
				_report(w, day, "skip", t0)
	if day % every != 0:
		_report(w, day, "end", t0)
	print("CENSUS END after %.0f s: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, _people(w)])
	quit(0)


func _people(w) -> String:
	var by := {}
	for e in w.living_people():
		if e.kind == "person" and e.alive:
			var h := Places.home_id(w, e)
			h = "none" if h == "" else ("band" if Places.is_group_home(h) else h)
			by[h] = int(by.get(h, 0)) + 1
	return str(by)


func _daily(w) -> void:
	for i in range(seen, w.events.size()):
		var ev: Dictionary = w.events[i]
		var k := String(ev.kind)
		if k == "died":
			var c := "died:" + String(ev.data.get("cause", "?"))
			period[c] = int(period.get(c, 0)) + 1
		elif k in ["moved", "left", "turned_out", "asked_share", "joined", "came_of_age", "raided", "alms"]:
			period[k] = int(period.get(k, 0)) + 1
	seen = w.events.size()
	var per_day := 12.5
	for p in w.map.places:
		var id := String(p.id)
		var people := 0
		for e in w.living_people():
			if e.kind == "person" and e.alive and Places.home_id(w, e) == id:
				people += 1
				if float(e.needs.get("food", 100.0)) < 50.0:
					hunger[id] = int(hunger.get(id, 0)) + 1
		if people > 0:
			var fd: float = Places.food_at(w, defs, p.area) / (per_day * people)
			least[id] = minf(float(least.get(id, 1e9)), fd)


func _report(w, day: int, mode: String, t0: int) -> void:
	var line := "Y%-3d day %5d %s %4.0fs |" % [day / 60, day, mode, (Time.get_ticks_msec() - t0) / 1000.0]
	if Years != null:
		line += " z %+.2f next %+.2f |" % [Years.z_now(w), Years.z_next(w)]
	for p in w.map.places:
		var id := String(p.id)
		var people := 0
		for e in w.living_people():
			if e.kind == "person" and e.alive and Places.home_id(w, e) == id:
				people += 1
		if people == 0:
			line += " %s 0 |" % id.left(5)
			continue
		var fd: float = Places.food_at(w, defs, p.area) / (12.5 * people)
		line += " %s %d: %.0fd (least %.0f) hungry %d |" % [id.left(5), people, fd, float(least.get(id, fd)), int(hunger.get(id, 0))]
	print(line)
	var ev := PackedStringArray()
	var keys: Array = period.keys()
	keys.sort()
	for k in keys:
		ev.append("%s %d" % [k, int(period[k])])
	print("      events: " + (", ".join(ev) if not ev.is_empty() else "none"))
	if Land != null:
		var ys := PackedStringArray()
		var sk: Array = Land.STATS.keys()
		sk.sort()
		for k in sk:
			var bits := String(k).split("|")
			var pid := bits[1]
			var d: Dictionary = defs.get_def("processes", pid)
			var s: Array = Land.STATS[k]
			if float(s[0]) <= 0.0:
				continue
			var hours: float = float(s[0]) * float(d.labour_minutes) / 60.0
			ys.append("%s/%s %.1f a h (x%.2f, %d rounds)" % [bits[0].left(4), pid, float(s[1]) / hours, float(s[2]) / float(s[0]), int(s[0])])
		print("      yields: " + ", ".join(ys))
		Land.STATS.clear()
	if Share != null:
		var sh := PackedStringArray()
		for e in w.living_people():
			if e.kind == "person" and e.alive and (e.id == w.pc or Places.home_id(w, e) == Places.home_id(w, w.pc_entity())):
				var st: Dictionary = Share.status(w, defs, e)
				sh.append("%s %.1fh %s%s" % [e.name, Share.figure(e), String(st.get("state", "")), "*" if e.id == w.pc else ""])
		print("      at the player's home: " + ", ".join(sh))
	# 0.60: the gathering skills, the mean and the best of each place's grown people
	var sks := PackedStringArray()
	for skn in ["foraging", "hunting", "construction"]:
		var sum := 0.0
		var n := 0
		var best := 0.0
		for e in w.living_people():
			if e.kind == "person" and e.alive and Places.home_id(w, e) != "":
				sum += float(e.skills.get(skn, 0.0))
				best = maxf(best, float(e.skills.get(skn, 0.0)))
				n += 1
		if n > 0:
			sks.append("%s mean %.1f best %.0f" % [skn, sum / n, best])
	print("      skills: " + ", ".join(sks))
	period = {}
	hunger = {}
	least = {}
