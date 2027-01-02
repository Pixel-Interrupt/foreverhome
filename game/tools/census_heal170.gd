extends SceneTree
## 1.7 (healers_go_to, healers_sent_out): what sickness does to a made world left alone, and who is healed where.
##   godot --headless --path game --script res://tools/census_heal170.gd -- --seed 3 --days 60
## Prints one line every 20 days and a table at the end: illnesses, treatments, journeys to be healed, trips of healers,
## deaths by what, and each village's healers and food.

const Args := preload("res://tools/args.gd")
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Rings := preload("res://sim/systems/rings.gd")
const KINDS := ["fell_ill", "injured", "treated", "went_to_heal", "came_to_heal", "healed_visitor", "went_home_well", "healer_wanted_pay", "healer_paid", "healer_unpaid", "knitted", "dosed", "died", "asked_help"]


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	defs.load_dir("res://data")
	var w := World.new()
	w.found(defs, int(args.get("seed", 1)), "2026-12-31T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	var n := {}
	var ill := {}
	var died := {}
	var why := {}
	var trips := {}
	var seen := w.events.size()
	var people0: int = w.living_people().size()
	for d in int(args.get("days", 60)):
		for h in 24:
			Sim.run(w, defs, Clock.HOUR)
			seen = mini(seen, w.events.size())
			for i in range(seen, w.events.size()):
				var ev: Dictionary = w.events[i]
				var k := String(ev.kind)
				if k in KINDS:
					n[k] = int(n.get(k, 0)) + 1
				if k == "fell_ill":
					ill[String(ev.data.disease)] = int(ill.get(String(ev.data.disease), 0)) + 1
				elif k == "died":
					died[String(ev.data.get("cause", "?"))] = int(died.get(String(ev.data.get("cause", "?")), 0)) + 1
				elif k == "went_to_heal":
					why[String(ev.data.why)] = int(why.get(String(ev.data.why), 0)) + 1
				elif k == "trip_over" and String(ev.data.get("k", "")) == "tend":
					trips[String(ev.data.outcome)] = int(trips.get(String(ev.data.outcome), 0)) + 1
				elif k == "asked_help" and String(ev.data.get("how", "")) == "treat":
					var a := "coming" if ev.data.has("coming") else ("could not" if ev.data.has("could") else ("yes" if int(ev.data.yes) == 1 else "no"))
					trips["asked: " + a] = int(trips.get("asked: " + a, 0)) + 1
			seen = w.events.size()
		if d % int(args.get("every", 20)) == int(args.get("every", 20)) - 1:
			print("day %d: %d people; %s" % [d + 1, w.living_people().size(), n])
	print("ILL %s" % ill)
	print("DIED %s (of %d at first, %d now)" % [died, people0, w.living_people().size()])
	print("WENT %s" % why)
	print("TRIPS %s" % trips)
	for p in w.map.places:
		var pid := String(p.id)
		var folk: Array = Places.members(w, pid)
		if folk.is_empty():
			continue
		var heal: Array = folk.filter(func(m): return m.spells.has("mend") or m.spells.has("knit"))
		var Covenant = load("res://sim/systems/covenant.gd")
		var mender: int = folk.filter(func(m): return load("res://sim/systems/gods.gd").of(m) == "mender").size()
		print("  %-14s %-10s %2d people, %d mend or knit, %d follow the Mender, keeps %s, medicine %s, food %.0f days" % [pid, Rings.kind_of(w, pid), folk.size(), heal.size(), mender, Covenant.of(w, pid), folk.filter(func(m): return float(m.skills.get("medicine", 0.0)) >= 1.0).map(func(m): return int(m.skills.medicine)),
				float(Places.food_days(w, defs, pid, load("res://sim/systems/raids.gd").per_day_food(defs)).days)])
	print("DONE")
	quit(0)
