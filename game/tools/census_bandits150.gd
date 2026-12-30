extends SceneTree
## 1.5 (banditry_drivers): how many bands a made world has, with the new reasons to rob and without (--off).
## Founded on --seed, --years skipped by the day step; a line a year, and the totals.
##   godot-4.8 --headless --path game --script res://tools/census_bandits150.gd -- --seed 5 --years 4 [--off]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Bands := preload("res://sim/systems/bands.gd")
const Outlaws := preload("res://sim/systems/outlaws.gd")
const Args := preload("res://tools/args.gd")
const KINDS := ["band_formed", "far_band", "took_road", "joined_group", "raided", "raid_foiled", "resents", "alms", "disbanded", "expelled"]


## --why: who could take to the road, and what holds the rest.
func _why(w: World, defs: Defs) -> void:
	var places := []
	for p in w.map.places:
		if not Places.members(w, String(p.id)).is_empty() and not Places.is_group_home(String(p.id)):
			places.append(String(p.id))
	var bits := []
	for pid in places:
		var home: float = Outlaws.riches(w, defs, pid)
		var best := 0.0
		for q in places:
			best = maxf(best, Outlaws.riches(w, defs, q) if q != pid else 0.0)
		var folk := Places.members(w, pid).filter(func(o): return load("res://sim/systems/trouble.gd")._grown(w, defs, o))
		var who := []
		for e in folk:
			if Outlaws._free(w, defs, e, pid):
				who.append("%s g%.1f e%d b%d p%.2f" % [e.name, Outlaws.greed(defs, e), int(e.needs.get("esteem", -1)), int(e.needs.get("belonging", -1)), Outlaws.road_chance(w, defs, e, best if best > home else 0.0)])
		bits.append("%s %d rich %.2f free %s" % [pid, folk.size(), home, who])
	print("  WHY day %d\n    %s" % [w.time / Clock.DAY, "\n    ".join(bits)])


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	Outlaws.off = args.has("off")
	var w := World.new()
	w.found(defs, int(args.get("seed", "5")), "2026-12-24T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	var yd := Clock.year_days(defs.config.calendar)
	Skip.begin(w, defs)
	var all := {}
	var band_days := 0
	var t0 := Time.get_ticks_msec()
	for y in int(args.get("years", "4")):
		var n := {}
		for d in yd:
			var last: int = w.events_purged + w.events.size()
			Chronicle.day(w, defs)
			for ev in w.events.slice(maxi(0, last - w.events_purged)):
				var k := String(ev.kind)
				if k in KINDS:
					if k == "took_road":
						k += ":" + String(ev.data.why)
					elif k == "raided" and ev.data.has("war"):
						k = "war_party"
					n[k] = int(n.get(k, 0)) + 1
					all[k] = int(all.get(k, 0)) + 1
				elif k == "died" and String(ev.data.get("cause", "")) in ["violence", "wounds", "bled", "killed", "injury"]:
					all["killed"] = int(all.get("killed", 0)) + 1
			band_days += Bands.bands(w, defs).size()
			if args.has("why") and d % 15 == 0:
				_why(w, defs)
		var folk := 0
		var homes := 0
		for p in w.map.places:
			var m := Places.members(w, String(p.id)).size()
			folk += m
			homes += 1 if m > 0 else 0
		print("YEAR %d (%d s): %d folk in %d villages, %d bands; %s" % [y + 1, (Time.get_ticks_msec() - t0) / 1000, folk, homes, Bands.bands(w, defs).size(), n])
	print("TOTAL seed %s %s: bands standing %.2f a day; %s" % [args.get("seed", "5"), "OFF" if Outlaws.off else "on", float(band_days) / (yd * int(args.get("years", "4"))), all])
	quit(0)
