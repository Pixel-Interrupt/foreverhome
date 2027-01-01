extends SceneTree
## 1.6 (docs/ROAD_160_PLAN.md): the road, in made worlds left alone: loads sent, robbed, and guarded, rounds that
## came home, hungry village-days, deaths, and emptied villages. One line of JSON a world, for scripts to compare.
##   godot --headless --path game --script res://tools/census_road160.gd -- --seeds 1,2,3 [--days 120] [--before]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Waylay := preload("res://sim/systems/waylay.gd")
const Bands := preload("res://sim/systems/bands.gd")
const Raids := preload("res://sim/systems/raids.gd")


func _initialize() -> void:
	var args := {}
	var raw := OS.get_cmdline_user_args()
	for i in raw.size():
		if raw[i].begins_with("--"):
			args[raw[i].trim_prefix("--")] = raw[i + 1] if i + 1 < raw.size() and not raw[i + 1].begins_with("--") else "1"
	Waylay.off = args.has("before")
	var defs := Defs.new()
	defs.load_dir("res://data")
	for s in String(args.get("seeds", "1")).split(","):
		print("ROAD ", JSON.stringify(_one(defs, int(s), int(args.get("days", "120")))))
	quit()


func _one(defs, p_seed: int, days: int) -> Dictionary:
	var w := World.new()
	w.found(defs, p_seed, "2026-12-31T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	w.pc_entity().action = null
	Skip.begin(w, defs)
	var out := {"seed": p_seed, "sent": 0, "home": 0, "robbed": 0, "how": {}, "worth": 0.0, "guarded": 0, "hired": 0, "hungry": 0, "died": 0, "slain": 0,
			"emptied": 0, "raided": 0, "band_days": 0, "roads": {}}
	var before := _lived(w)
	var loads := []
	Waylay.book = []
	var Escort = load("res://sim/systems/escort.gd")
	Escort.tally = {}
	var seen: int = w.time
	for d in days:
		Chronicle.day(w, defs)
		out.band_days += Bands.bands(w, defs).size()
		var i: int = w.events.size() - 1
		while i >= 0 and int(w.events[i].t) > seen:
			var ev: Dictionary = w.events[i]
			i -= 1
			match String(ev.kind):
				"round_set":
					out.sent += 1
					loads.append(Waylay.worth_of(defs, ev.data.get("items", {})))
					out.guarded += int(ev.data.has("guards"))
				"round_back":
					out.home += 1
				"hired_guards":
					out.hired += 1
				"took_road":
					out.took_road = int(out.get("took_road", 0)) + 1
				"raided":
					out.raided += 1
				"died":
					out.died += 1
					out.slain += int(String(ev.data.get("cause", "")) == "wounds")
					out["died_band"] = int(out.get("died_band", 0)) + int(ev.data.has("band"))   # (of a band, not of a village)
				"waylaid":
					out.how[String(ev.data.how)] = int(out.how.get(String(ev.data.how), 0)) + 1
					if not ev.data.taken.is_empty():
						out.robbed += 1
						out.worth += Waylay.worth_of(defs, ev.data.taken)
						var k := "%s>%s" % [ev.data.from, ev.data.to]
						out.roads[k] = int(out.roads.get(k, 0)) + 1
		seen = w.time
		for pid in _lived(w):
			var n: int = Places.members(w, pid).size()
			if Places.food_at(w, defs, Places.area(w, pid)) < n * Raids.per_day_food(defs):
				out.hungry += 1
	var after := _lived(w)
	out.emptied = before.filter(func(p): return not p in after).size()
	loads.sort()
	out["load_mid"] = snappedf(loads[loads.size() / 2], 1.0) if not loads.is_empty() else 0
	out["load_top"] = snappedf(loads[loads.size() * 9 / 10], 1.0) if not loads.is_empty() else 0
	out["weighed"] = Waylay.book.size()
	out["book"] = Waylay.book.slice(0, 40)
	out.worth = snappedf(out.worth, 1.0)
	out.why = Escort.tally
	return out


func _lived(w) -> Array:
	return w.map.places.filter(func(p): return not Places.members(w, String(p.id)).is_empty()).map(func(p): return String(p.id))
