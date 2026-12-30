extends SceneTree
## 1.5 (teeth_measure): how harsh the world is, over skipped years on a new world's own made map: hungry
## village-days, deaths by cause, raids and by whom, villages emptied, births. It uses only what 1.2.2 already
## had, so the same script measures an older build beside this one: give an older checkout's --path and this
## file's absolute path as --script. A line a year.
##   godot-4.8 --headless --path game --script res://tools/census_teeth150.gd -- SEED YEARS [LABEL]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Raids := preload("res://sim/systems/raids.gd")

const HUNGRY_UNDER := 2.0   # days of food a head


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var defs := Defs.new()
	if a.size() < 2 or not defs.load_dir("res://data"):
		print("give SEED YEARS [LABEL]\n" + "\n".join(defs.errors))
		quit(1)
		return
	var w := World.new()
	w.found(defs, int(a[0]), "2026-12-27T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	Skip.begin(w, defs)
	var per: float = Raids.per_day_food(defs)
	var tot := {"village_days": 0, "hungry": 0, "raids": 0, "bands": 0, "emptied": 0, "born": 0, "hurt": 0, "ill": 0}
	var by := {}
	var died := {}
	var lived := {}
	for y in int(a[1]):
		for d in Clock.year_days(defs.config.calendar):
			var last: int = w.events_purged + w.events.size()
			Chronicle.day(w, defs)
			for ev in w.events.slice(maxi(0, last - w.events_purged)):
				match String(ev.kind):
					"raided":
						tot.raids += 1
						var k := _who(ev.data)
						by[k] = int(by.get(k, 0)) + 1
					"band_formed":
						tot.bands += 1
					"born":
						tot.born += 1
					"injured":
						tot.hurt += 1
					"fell_ill":
						tot.ill += 1
					"died":
						var c := String(ev.data.get("cause", "?"))
						died[c] = int(died.get(c, 0)) + 1
			for p in w.map.places:
				var pid := String(p.id)
				if not Places.members(w, pid).is_empty():
					lived[pid] = true
					tot.village_days += 1
					if float(Places.food_days(w, defs, pid, per).days) < HUNGRY_UNDER:
						tot.hungry += 1
				elif lived.erase(pid):
					tot.emptied += 1
		print("YEAR %d %s seed %s: %d people in %d villages; %s; raids by %s; died of %s" % [y + 1, a[2] if a.size() > 2 else "",
				a[0], w.living_people().size(), lived.size(), tot, by, died])
	quit()


static func _who(d: Dictionary) -> String:
	if String(d.get("place", "")).begins_with("group"):
		return "bands"
	if bool(d.get("told", false)):
		return "a tale from afar"
	return "a village at war" if d.has("war") else ("a grudge" if d.has("grudge") else "a village")
