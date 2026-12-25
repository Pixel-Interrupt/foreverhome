extends SceneTree
## 0.50: what trouble's own parts cost, on the player's day-6132 world (or a fresh one): every
## place's storyteller day (Story.day), its hour (Story.hour, with Trouble.hour), the grudges'
## day (Grudges.day), a clash at a village, a band's size and a decider, each timed over many
## calls. The live-play cost of the whole is tools/bench_snap047.gd's; this says how much of a
## game day's turn and hour is trouble's.
##   godot --headless --path game --script res://tools/bench_raids050.gd -- [--world playtest|fresh] [--n 50]

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Args := preload("res://tools/args.gd")
const Story := preload("res://sim/systems/story.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Grudges := preload("res://sim/systems/grudges.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Clock := preload("res://sim/core/clock.gd")


func _initialize() -> void:
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		quit(1)
		return
	var args := Args.parse()
	var w = Walk.world(defs, String(args.get("world", "playtest")), 5)
	if w == null:
		print("no world")
		quit(1)
		return
	var n := int(args.get("n", "50"))
	var rng_state: int = w.rng.state
	_time("Story.day (every place, a new hour each call so nothing is memoised)", n, func(i):
		w.time += Clock.HOUR
		Story.day(w, defs))
	_time("Story.hour (every place; Trouble.hour)", n, func(i):
		w.time += Clock.HOUR
		Story.hour(w, defs))
	_time("Grudges.day", n, func(i): Grudges.day(w, defs))
	_time("Prosperity.of, one place, worked out afresh", n, func(i):
		Prosperity._memo = {}
		Prosperity.of(w, defs, "brackenford"))
	_time("Trouble.band_size (Brackenford)", n, func(i):
		Prosperity._memo = {}
		Trouble.band_size(w, defs, "brackenford"))
	_time("Trouble.decider (Brackenford)", n, func(i): Trouble.decider(w, defs, "brackenford"))
	_time("Trouble.night_strength (Brackenford)", n, func(i): Trouble.night_strength(w, defs, "brackenford", true))
	w.rng.state = rng_state
	print("grudges in the world: %d; foes: %s" % [w.bonds.filter(func(b): return String(b.type) == "grudge").size(),
			w.map.places.map(func(p): return Story.state(w, String(p.id)).get("foes", []).size())])
	quit(0)


func _time(label: String, n: int, f: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	for i in n:
		f.call(i)
	print("%-70s %8.2f ms a call" % [label, (Time.get_ticks_usec() - t0) / 1000.0 / n])
