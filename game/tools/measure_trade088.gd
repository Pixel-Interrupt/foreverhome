extends SceneTree
## 0.88: neighbours' trade on a world, live (or in the day step): rounds set out by reason and by
## village, deals between which pairs, calls at the player's home, and the player's village's asks
## and how they were answered. The player is kept fed (as census_margin050 does) and answers each
## of their village's asks (`--answer yes|no`); other petitions are left to lapse.
##   godot --headless --path game --script res://tools/measure_trade088.gd -- \
##       [--world <world.json> | --seed 5] [--days 25] [--step] [--answer yes] [--every 5]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Store := preload("res://sim/save/store.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Args := preload("res://tools/args.gd")
const EventText := preload("res://view/event_text.gd")

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	var w
	if args.has("world"):
		w = Store.read_world_file(String(args.world), defs).world
	else:
		w = World.new()
		w.found(defs, int(args.get("seed", "5")), "2026-11-21T00:00:00Z", true, {"map": String(args.get("map", "made"))})
	w._defs = defs
	var pc = w.pc_entity()
	pc.action = null
	var days := int(args.get("days", "25"))
	var every := int(args.get("every", "5"))
	var step := args.has("step")
	var answer := String(args.get("answer", "yes"))
	var home := Places.home_id(w, pc)
	var per: float = Raids.per_day_food(defs)
	print("TRADE %s: %d days %s; the player's home %s (%s); answer %s; season %s day %d" % [String(args.get("world", "seed " + String(args.get("seed", "5")))),
			days, "in the day step" if step else "live", home, Places.label(w, home) if home != "" else "-", answer,
			Clock.season(w.time, defs.config.calendar), Clock.day_of_season(w.time, defs.config.calendar)])
	_places(w, per)
	var got: Array = []  # the run's events, taken as they come: the day's purge shifts the log
	var t0 := Time.get_ticks_msec()
	if step:
		Skip.begin(w, defs)
	var asks := 0
	for d in days:
		if step:
			var last = w.events.back() if not w.events.is_empty() else null
			Chronicle.day(w, defs)
			_take(w, last, got)
		else:
			for h in 24:
				var last = w.events.back() if not w.events.is_empty() else null
				Sim.run(w, defs, Clock.HOUR)
				if pc.alive:
					for n in defs.ids("needs"):
						pc.needs[n] = maxf(float(pc.needs[n]), 60.0)
					pc.health = 100.0
				var p: Dictionary = Petitions.pending(w)
				if String(p.get("kind", "")) == Rounds.KIND:
					asks += 1
					print("  day %d %02d:00 ASK %s -> %s" % [Clock.day(w.time), Clock.hour(w.time), Petitions.words(w, defs, p), answer])
					var why: String = Petitions.answer(w, defs, "send" if answer == "yes" else "no")
					if why != "":
						print("    refused: %s" % why)
				_take(w, last, got)
		if (d + 1) % every == 0 or d + 1 == days:
			print("  day %d (%d s): %s" % [d + 1, (Time.get_ticks_msec() - t0) / 1000, _food(w, per)])
	var by_why := {}
	var by_from := {}
	var pairs := {}
	var called := 0
	var other_petitions := {}
	for ev in got:
		match String(ev.kind):
			"round_set":
				by_why[String(ev.data.why)] = int(by_why.get(String(ev.data.why), 0)) + 1
				var k := "%s->%s" % [String(ev.data.from), String(ev.data.to)]
				by_from[k] = int(by_from.get(k, 0)) + 1
				print("  %s" % EventText.told(ev, w, defs))
			"round_dealt":
				var k := "%s->%s" % [String(ev.data.from), String(ev.data.to)]
				pairs[k] = int(pairs.get(k, 0)) + 1
				print("  %s" % EventText.told(ev, w, defs))
			"round_called":
				called += 1
				print("  %s" % EventText.told(ev, w, defs))
			"round_back":
				if int(ev.data.get("asked", 0)) == 1:
					print("  %s" % EventText.told(ev, w, defs))
			"petitioned":
				var kk := String(ev.data.get("kind", ""))
				other_petitions[kk] = int(other_petitions.get(kk, 0)) + 1
	print("ROUNDS by reason %s" % str(by_why))
	print("ROUNDS by route %s" % str(by_from))
	print("DEALT by route %s" % str(pairs))
	print("CALLS at the player's home %d; the player's village asked %d times (answered %s); petitions by kind %s" % [called, asks, answer, str(other_petitions)])
	print("END after %d s: %s" % [(Time.get_ticks_msec() - t0) / 1000, _food(w, per)])
	quit(0)


# what came after `last` (the log's end before the step); `last` outlives the purge, which keeps the recent
func _take(w, last, out: Array) -> void:
	var i: int = w.events.size() - 1
	while i >= 0 and not is_same(w.events[i], last):
		i -= 1
	for j in range(i + 1, w.events.size()):
		out.append(w.events[j])


func _places(w, per: float) -> void:
	var ms: Array = Rounds.markets(w, defs)
	var hm: Dictionary = Rounds.home_market(w, defs)
	if not hm.is_empty():
		ms.append(hm)
	for m in ms:
		print("  market %s: %d people, %.1f days a head (target %.1f, keeps %.1f), %d coin%s" % [String(m.id), int(m.n), float(m.days),
				float(m.target), float(m.keep), int(m.coin), " (the player's)" if m.has("pc") else ""])


func _food(w, per: float) -> String:
	var out := []
	var ms: Array = Rounds.markets(w, defs)
	var hm: Dictionary = Rounds.home_market(w, defs)
	if not hm.is_empty():
		ms.append(hm)
	for m in ms:
		out.append("%s %.1f" % [String(m.id), float(m.days)])
	return ", ".join(out)
